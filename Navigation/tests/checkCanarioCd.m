function report=checkCanarioCd(outputDirectory)
%CHECKCANARIOCD Verify supplied total-Cd import, interpolation and consumers.
% Input: optional outputDirectory for the JSON validation report and owned
% temporary CSV fixtures. Output: report; any failed physical/data contract
% raises an assertion. No model or existing tuning parameters are changed.
if nargin<1,outputDirectory=tempdir;end
if ~isfolder(outputDirectory),mkdir(outputDirectory);end
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(navigationDirectory,'functions','aux_Rocket'), ...
    fullfile(navigationDirectory,'functions','aux_Motor'), ...
    fullfile(navigationDirectory,'settings'));
filename=fullfile(navigationDirectory,'settings','ABCanario.csv');
source=readmatrix(filename,'Delimiter',',','NumHeaderLines',0);
lookup=rocketPlantLoadCdLookupCsv(filename,'level-mach-cd');
assert(isequal(size(source),[1100 3]) && all(isfinite(source(:))));
assert(lookup.Mode==2 && isequal(size(lookup.Table),[100 11]));
assert(max(abs(lookup.MachBreakpoints-(.01:.01:1).'))<1e-12);
assert(isequal(lookup.ControlBreakpoints,0:.1:1));
assert(all(diff(lookup.Table,1,2)>0,'all'));
% Every original row, including row 1, must survive the numeric import.
nodeError=0;
for k=1:size(source,1)
    actual=rocketPlantCdLookup(source(k,2)*327,source(k,1),lookup,327);
    nodeError=max(nodeError,abs(actual-source(k,3)));
end
assert(nodeError<1e-12 && abs(lookup.Table(1,1)-.526)<1e-14);
% An independent built-in gridded interpolant supplies off-node expectations.
oracle=griddedInterpolant({lookup.MachBreakpoints,lookup.ControlBreakpoints}, ...
    lookup.Table,'linear','nearest');
queryMach=[0 .005 .01 .105 .437 .995 1 1.4];
queryLevel=[-.3 0 .035 .35 .87 1 1.2];
soundSpeeds=[280 327 360];interpolationError=0;queryError=0;
for a=soundSpeeds
    for mach=queryMach
        for level=queryLevel
            [actual,used]=rocketPlantCdLookup(mach*a,level,lookup,a);
            expectedMach=min(1,max(.01,mach));expectedLevel=min(1,max(0,level));
            expected=oracle(expectedMach,expectedLevel);
            interpolationError=max(interpolationError,abs(actual-expected));
            queryError=max(queryError,max(abs(used-[expectedMach*a;expectedLevel])));
        end
    end
end
assert(interpolationError<1e-12 && queryError<1e-12);
assert(abs(rocketPlantCdLookup(34,0,lookup,340)-.35)<1e-14);
assert(abs(rocketPlantCdLookup(170,0,lookup,340)-.283)<1e-14);
% Named and headerless schemas agree; malformed data fails before simulation.
temporary=[tempname(outputDirectory),'.csv'];
cleanup=onCleanup(@() removeOwnedFile(temporary)); %#ok<NASGU>
named=array2table(source,'VariableNames',{'Level','Mach','Cd'});
writetable(named,temporary);
headered=rocketPlantLoadCdLookupCsv(temporary);
assert(isequal(headered,lookup));
expectCsvError(@() rocketPlantLoadCdLookupCsv(filename));
bad=source;bad(end+1,:)=source(1,:);writematrix(bad,temporary);
expectCsvError(@() rocketPlantLoadCdLookupCsv(temporary,'level-mach-cd'));
writematrix(source(2:end,:),temporary);
expectCsvError(@() rocketPlantLoadCdLookupCsv(temporary,'level-mach-cd'));
bad=source;bad(100,3)=NaN;writematrix(bad,temporary);
expectCsvError(@() rocketPlantLoadCdLookupCsv(temporary,'level-mach-cd'));
% Settings must select the supplied table and replace total axial Cd once.
Rocket=struct();RocketParameterSet='calisto';RocketScenario='rocketpy-airbrakes';
run(fullfile(navigationDirectory,'settings','rocketPlantSettings.m'));
run(fullfile(navigationDirectory,'settings','rocketCdLookupSettings.m'));
assert(strcmp(RocketCdLookupSource,'canario') && isequal(CdLookup,lookup));
assert(Rocket.UseCdLookup==1 && Rocket.CdLookupIsIncremental==0);
Rocket.WindAltitude=[0;10000];Rocket.WindNED=zeros(2,3);
x=rocketPlantInitialize(Rocket);x(3)=-1500;x(4:6)=[0;0;170];
x(7:10)=[0;0;0;1];x(11:13)=0;
t=Rocket.IgnitionTime+10;
[~,~,~,a]=rocketWeatherConditions(Rocket.AltitudeMSL+1500,Rocket,[],zeros(3,1));
totalCd=rocketPlantCdLookup(170,0,lookup,a);
[force,~,aero]=rocketPlantAerodynamics(x,t,Rocket,[],zeros(3,1),totalCd,true);
expectedForce=-aero.dynamicPressureCM*Rocket.ReferenceArea*totalCd;
assert(abs(aero.cd-totalCd)<1e-14 && abs(force(3)-expectedForce)<1e-10);
% Both predictors must work with no separate nominal drag curve for Mode=2.
onboard=struct('LaunchAltitudeMSL',1400,'DryMass',16.241, ...
    'ReferenceArea',pi*.0635^2,'PredictionStep',.1,'PredictionMaxSteps',600);
[peak,valid]=rocketAirbrakePredictApogee(1700,150,lookup,onboard);
assert(valid && isfinite(peak) && peak>1700);
settings=airbrakeLQRSettings();
[~,diagnostics]=rocketAirbrakeLQR(1700,150,.3,3000,lookup,onboard,settings);
target=.5*(diagnostics(3)+diagnostics(4));
[command,regulated,gain]=rocketAirbrakeLQR(1700,150,.3,target,lookup,onboard,settings);
assert(regulated(1)==1 && regulated(2)==1 && regulated(24)==1);
assert(all(isfinite([command;regulated;gain])) && abs(command-.3)<=.02+1e-12);
report=struct('Passed',true,'SourceRows',1100,'MachNodes',100,'ControlNodes',11, ...
    'MachRange',[.01 1],'CdRange',[min(source(:,3)) max(source(:,3))], ...
    'MaximumNodeError',nodeError,'MaximumBilinearOracleError',interpolationError, ...
    'MaximumQueryError',queryError,'HeaderlessFirstRowPreserved',true, ...
    'NamedSchemaEquivalent',true,'InvalidCsvCasesRejected',4, ...
    'TotalCdAppliedOnce',true,'PredictorsAcceptNoNominalCurve',true, ...
    'LqrRiccatiBranchExercised',true,'LqrDefaultRate',settings.MaxDeploymentRate);
writelines(jsonencode(report,PrettyPrint=true),fullfile(outputDirectory,'canario-cd-checks.json'));
fprintf('PASS Canario Cd: all 1100 nodes, bilinear oracle %.3g, total drag and predictors.\n',interpolationError);
end

function expectCsvError(action)
try
    action();
catch exception
    assert(strcmp(exception.identifier,'RocketPlant:InvalidCdLookupCsv'), ...
        'CanarioCd:UnexpectedError','%s: %s',exception.identifier,exception.message);
    return
end
error('CanarioCd:MissingError','Malformed or unspecified headerless schema was accepted.');
end

function removeOwnedFile(filename)
if isfile(filename),delete(filename);end
end
