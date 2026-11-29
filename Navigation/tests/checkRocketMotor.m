function report = checkRocketMotor(outputDirectory)
%CHECKROCKETMOTOR Check static-fire import and the separated motor physics.
% Inputs: optional outputDirectory for the JSON report and temporary CSVs.
% Output: report with individual checks and numerical error metrics. Failed
% checks raise an assertion after the report is written. This function does
% not open, change, or simulate a Simulink model. Numerical references use
% piecewise-linear integration and mass conservation independently of the
% motor implementation. All path changes and owned CSVs are cleaned up.

if nargin<1 || isempty(outputDirectory), outputDirectory=''; end
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath));
addpath(fullfile(navigationDirectory,'functions','aux_Rocket'));
addpath(fullfile(navigationDirectory,'functions','aux_Motor'));
addpath(fullfile(navigationDirectory,'settings'));
fixtureDirectory=outputDirectory;
if isempty(fixtureDirectory), fixtureDirectory=tempdir; end
if ~isfolder(fixtureDirectory), mkdir(fixtureDirectory); end

names={'nonuniformImpulseAndConservation','burnEndpointsAndResiduals', ...
    'analyticRatesAndFiniteDifferences','independentTankProfiles', ...
    'motorTypeDispatchAndSolidAlias','invalidDataAndProperties', ...
    'csvImportAndFreshReload','demonstrationRegression','statelessQueries', ...
    'preparedConfigurationValidation','calistoExampleConfiguration', ...
    'calistoAnalysisSource'};
checks={@checkImpulse,@checkEndpoints,@checkRates,@checkProfiles, ...
    @checkTypes,@checkInvalid,@() checkCsv(fixtureDirectory), ...
    @checkDemonstration,@checkStateless,@checkPreparedValidation,@checkCalisto, ...
    @checkCalistoAnalysisSource};
results=repmat(struct('Name','','Passed',false,'ElapsedSeconds',0, ...
    'Metrics',struct(),'Message',''),numel(checks),1);
for k=1:numel(checks)
    results(k).Name=names{k};
    started=tic;
    try
        results(k).Metrics=checks{k}();
        results(k).Passed=true;
        fprintf('PASS %s\n',names{k});
    catch exception
        results(k).Message=exception.message;
        fprintf('FAIL %s: %s\n',names{k},exception.message);
    end
    results(k).ElapsedSeconds=toc(started);
end
report=struct('Passed',all([results.Passed]), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')),'Checks',results);
if ~isempty(outputDirectory)
    writelines(string(jsonencode(report,PrettyPrint=true)), ...
        fullfile(outputDirectory,'rocket-motor-checks.json'));
end
assert(report.Passed,'RocketMotorCheck:Failed','Rocket motor checks failed: %s.', ...
    strjoin({results(~[results.Passed]).Name},', '));
end

function [source,properties]=fixture()
source=[0,0;0.17,120;0.83,95;1.7,60;2.4,0];
properties=struct('DryMass',2.3,'DryInertia',[0.08;0.09;0.015], ...
    'FuelInitialMass',1.2,'FuelResidualMass',0.17, ...
    'OxidizerInitialMass',2.4,'OxidizerResidualMass',0.22, ...
    'FuelInitialInertia',[0.022;0.025;0.003], ...
    'FuelResidualInertia',[0.003;0.004;0.0004], ...
    'OxidizerInitialInertia',[0.05;0.055;0.005], ...
    'OxidizerResidualInertia',[0.004;0.005;0.0005]);
end

function properties=solidProperties(properties)
properties.OxidizerInitialMass=0;
properties.OxidizerResidualMass=0;
properties.OxidizerInitialInertia=zeros(3,1);
properties.OxidizerResidualInertia=zeros(3,1);
end

function [thrust,impulse]=linearReference(t,source)
% Integrate each clipped segment independently, using its endpoint forces.
times=source(:,1);
forces=source(:,2);
impulse=0;
thrust=0;
for k=1:numel(times)-1
    segmentDuration=times(k+1)-times(k);
    integratedDuration=min(segmentDuration,max(0,t-times(k)));
    forceAtEnd=forces(k)+(forces(k+1)-forces(k))* ...
        integratedDuration/segmentDuration;
    impulse=impulse+0.5*(forces(k)+forceAtEnd)*integratedDuration;
    if t>=times(k) && t<times(k+1)
        thrust=forceAtEnd;
    end
end
end

function [mass,inertia,massRate,inertiaRate,remaining]=propertyReference(properties,q,qdot)
initial=[properties.FuelInitialMass;properties.OxidizerInitialMass];
residual=[properties.FuelResidualMass;properties.OxidizerResidualMass];
initialInertia=[properties.FuelInitialInertia,properties.OxidizerInitialInertia];
residualInertia=[properties.FuelResidualInertia,properties.OxidizerResidualInertia];
remaining=residual+(initial-residual).*q;
mass=properties.DryMass+sum(remaining);
inertia=properties.DryInertia+sum(residualInertia+(initialInertia-residualInertia).*q.',2);
massRate=sum((initial-residual).*qdot);
inertiaRate=(initialInertia-residualInertia)*qdot;
end

function metrics=checkImpulse()
[source,properties]=fixture();
[staticFire,typeCode,prepared]=rocketMotorPrepare(source,'hybrid',properties);
[~,totalImpulse]=linearReference(source(end,1),source);
assert(typeCode==2 && abs(staticFire.TotalImpulse-totalImpulse)<1e-12, ...
    'RocketMotorCheck:Impulse','Static-fire total impulse is not physical N s.');
assert(~staticFire.HasFuelMassProfile && ~staticFire.HasOxidizerMassProfile, ...
    'RocketMotorCheck:Fallback','Thrust-only data unexpectedly has measured mass profiles.');
query=sort(unique([source(:,1);0.5*(source(1:end-1,1)+source(2:end,1)); ...
    0.031;0.451;1.231;2.019]));
maximumError=0;
for k=1:numel(query)
    [force,usedImpulse]=linearReference(query(k),source);
    q=max(0,min(1,1-usedImpulse/totalImpulse))*ones(2,1);
    qdot=-force/totalImpulse*ones(2,1);
    [expectedMass,expectedInertia,expectedRate,expectedIRate,expectedRemaining]= ...
        propertyReference(properties,q,qdot);
    [actualForce,mass,inertia,rate,iRate,remaining]= ...
        rocketMotorModel(query(k),staticFire,typeCode,prepared);
    error=max(abs([actualForce-force;mass-expectedMass;inertia-expectedInertia; ...
        rate-expectedRate;iRate-expectedIRate;remaining-expectedRemaining]));
    maximumError=max(maximumError,error);
    assert(error<2e-12,'RocketMotorCheck:ExactImpulse', ...
        'Nonuniform piecewise-linear impulse gives incorrect motor properties.');
end
grid=sort(unique([linspace(0,source(end,1),2001).';source(:,1)]));
rates=zeros(size(grid));
for k=1:numel(grid)
    [~,~,~,rates(k)]=rocketMotorModel(grid(k),staticFire,typeCode,prepared);
end
consumed=-trapz(grid,rates);
expectedConsumed=properties.FuelInitialMass-properties.FuelResidualMass+ ...
    properties.OxidizerInitialMass-properties.OxidizerResidualMass;
assert(abs(consumed-expectedConsumed)<1e-10,'RocketMotorCheck:Conservation', ...
    'Integrated motor mass flow does not equal consumed propellant.');
for k=1:size(source,1)
    [~,expected]=linearReference(source(k,1),source);
    assert(abs(staticFire.CumulativeImpulse(k)-expected)<1e-12, ...
        'RocketMotorCheck:KnotImpulse','Cumulative impulse knot has incorrect units or value.');
end
metrics=struct('TotalImpulseNs',totalImpulse,'ConsumedMassKg',consumed, ...
    'Queries',numel(query),'MaximumPropertyError',maximumError);
end

function metrics=checkEndpoints()
[source,properties]=fixture();
maximumError=0;
for code=1:3
    local=properties;
    if code==1, local=solidProperties(local); end
    [data,typeCode,prepared]=rocketMotorPrepare(source,code,local);
    for pair=[-0.5,source(end,1)+0.5;1,0]
        [force,mass,inertia,rate,iRate,remaining]= ...
            rocketMotorModel(pair(1),data,typeCode,prepared);
        [expectedMass,expectedI,~,~,expectedRemaining]= ...
            propertyReference(local,pair(2)*ones(2,1),zeros(2,1));
        error=max(abs([force;rate;iRate;mass-expectedMass; ...
            inertia-expectedI;remaining-expectedRemaining]));
        maximumError=max(maximumError,error);
        assert(error<1e-12,'RocketMotorCheck:Endpoints', ...
            'Before/after burn bounds, residual mass, or derivative is incorrect.');
    end
end
% Analytical constant-mass plant checks use a zero-mass solid motor while
% replaying thrust. It must contribute exactly zero inertia and mass flow.
constant=solidProperties(properties);
constant.DryMass=0;
constant.DryInertia=zeros(3,1);
constant.FuelInitialMass=0;
constant.FuelResidualMass=0;
constant.FuelInitialInertia=zeros(3,1);
constant.FuelResidualInertia=zeros(3,1);
[data,typeCode,prepared]=rocketMotorPrepare(source,'solid',constant);
[force,mass,inertia,rate,iRate,remaining]=rocketMotorModel(0.49,data,typeCode,prepared);
assert(force>0 && all([mass;inertia;rate;iRate;remaining]==0), ...
    'RocketMotorCheck:AnalyticalMass','Zero-mass motor contributes artificial mass or inertia.');
metrics=struct('MotorTypesChecked',3,'MaximumEndpointError',maximumError, ...
    'NonzeroFuelAndOxidizerResidualsChecked',true,'ZeroMassAnalyticalFixtureChecked',true);
end

function metrics=checkRates()
[source,properties]=fixture();
[data,typeCode,prepared]=rocketMotorPrepare(source,'liquid',properties);
query=[0.08,0.49,1.23,2.05];
step=1e-6;
maximumMassError=0;
maximumInertiaError=0;
for tau=query
    [~,~,~,rate,iRate]=rocketMotorModel(tau,data,typeCode,prepared);
    [~,massBefore,inertiaBefore]=rocketMotorModel(tau-step,data,typeCode,prepared);
    [~,massAfter,inertiaAfter]=rocketMotorModel(tau+step,data,typeCode,prepared);
    maximumMassError=max(maximumMassError,abs(rate-(massAfter-massBefore)/(2*step)));
    maximumInertiaError=max(maximumInertiaError, ...
        max(abs(iRate-(inertiaAfter-inertiaBefore)/(2*step))));
end
assert(maximumMassError<2e-8 && maximumInertiaError<2e-9, ...
    'RocketMotorCheck:Derivative','Mass or inertia derivative disagrees with finite differences.');
metrics=struct('Queries',numel(query),'DifferenceStepS',step, ...
    'MaximumMassRateErrorKgps',maximumMassError, ...
    'MaximumInertiaRateErrorKgm2ps',maximumInertiaError);
end

function [profile,properties,q]=profileFixture()
[source,properties]=fixture();
q=[1,1;0.94,0.72;0.63,0.57;0.31,0.12;0,0];
fuel=properties.FuelResidualMass+(properties.FuelInitialMass-properties.FuelResidualMass)*q(:,1);
oxidizer=properties.OxidizerResidualMass+ ...
    (properties.OxidizerInitialMass-properties.OxidizerResidualMass)*q(:,2);
profile=table(source(:,1),source(:,2),fuel,oxidizer, ...
    'VariableNames',{'time_s','thrust_N','fuel_mass_kg','oxidizer_mass_kg'});
end

function metrics=checkProfiles()
[profile,properties,q]=profileFixture();
maximumError=0;
ratios=zeros(height(profile)-1,1);
for code=2:3
    [data,typeCode,prepared]=rocketMotorPrepare(profile,code,properties);
    assert(data.HasFuelMassProfile && data.HasOxidizerMassProfile, ...
        'RocketMotorCheck:ProfileFlags','Measured tank profiles were not retained.');
    assert(max(abs(data.FuelFraction-q(:,1)))<1e-12 && ...
        max(abs(data.OxidizerFraction-q(:,2)))<1e-12, ...
        'RocketMotorCheck:ProfileFraction','Measured mass profiles were normalized incorrectly.');
    for k=1:height(profile)-1
        duration=profile.time_s(k+1)-profile.time_s(k);
        tau=profile.time_s(k)+0.37*duration;
        expectedQ=(q(k,:)+0.37*(q(k+1,:)-q(k,:))).';
        qdot=(q(k+1,:)-q(k,:)).'/duration;
        [expectedMass,expectedI,expectedRate,expectedIRate,expectedRemaining]= ...
            propertyReference(properties,expectedQ,qdot);
        [~,mass,inertia,rate,iRate,remaining]=rocketMotorModel(tau,data,typeCode,prepared);
        error=max(abs([mass-expectedMass;inertia-expectedI;rate-expectedRate; ...
            iRate-expectedIRate;remaining-expectedRemaining]));
        maximumError=max(maximumError,error);
        assert(error<2e-12,'RocketMotorCheck:ProfileInterpolation', ...
            'Independent fuel/oxidizer delivery profiles are not used.');
        fuelFlow=(properties.FuelInitialMass-properties.FuelResidualMass)*qdot(1);
        oxFlow=(properties.OxidizerInitialMass-properties.OxidizerResidualMass)*qdot(2);
        ratios(k)=oxFlow/fuelFlow;
        epsilon=1e-6;
        [~,mBefore,iBefore]=rocketMotorModel(tau-epsilon,data,typeCode,prepared);
        [~,mAfter,iAfter]=rocketMotorModel(tau+epsilon,data,typeCode,prepared);
        assert(abs(rate-(mAfter-mBefore)/(2*epsilon))<2e-8 && ...
            max(abs(iRate-(iAfter-iBefore)/(2*epsilon)))<2e-9, ...
            'RocketMotorCheck:ProfileDerivative','Measured-profile derivatives are incorrect.');
    end
end
assert(max(ratios)-min(ratios)>1,'RocketMotorCheck:MixtureRatioFixture', ...
    'Independent-profile fixture must exercise changing oxidizer/fuel ratio.');
% One tank can have measured delivery while the other retains the impulse
% approximation; neither channel should overwrite the other's history.
singleProfile=profile(:,{'time_s','thrust_N','fuel_mass_kg'});
[data,typeCode,prepared]=rocketMotorPrepare(singleProfile,'hybrid',properties);
tau=1.2;
fuelQ=interp1(profile.time_s,q(:,1),tau,'linear');
[~,impulse]=linearReference(tau,[profile.time_s,profile.thrust_N]);
[~,total]=linearReference(profile.time_s(end),[profile.time_s,profile.thrust_N]);
[~,~,~,~,expectedRemaining]=propertyReference(properties,[fuelQ;1-impulse/total],zeros(2,1));
[~,~,~,~,~,remaining]=rocketMotorModel(tau,data,typeCode,prepared);
assert(data.HasFuelMassProfile && ~data.HasOxidizerMassProfile && ...
    max(abs(remaining-expectedRemaining))<1e-12, ...
    'RocketMotorCheck:MixedProfile','Mixed measured/fallback tank histories are incorrect.');
metrics=struct('MaximumPropertyError',maximumError, ...
    'OxidizerFuelFlowRatios',ratios,'MixedProfileChecked',true);
end

function metrics=checkTypes()
[source,properties]=fixture();
typeNames={'solid','hybrid','liquid'};
for code=1:3
    local=properties;
    if code==1, local=solidProperties(local); end
    [namedData,namedCode,namedProperties]=rocketMotorPrepare(source,typeNames{code},local);
    [numericData,numericCode,numericProperties]=rocketMotorPrepare(source,code,local);
    assert(namedCode==code && numericCode==code && isequal(namedData,numericData) && ...
        isequal(namedProperties,numericProperties), ...
        'RocketMotorCheck:TypeCode','Named and numeric motor types disagree.');
end
[profile,properties]=profileFixture();
properties=solidProperties(properties);
solid=table(profile.time_s,profile.thrust_N,profile.fuel_mass_kg, ...
    'VariableNames',{'time_s','thrust_N','propellant_mass_kg'});
[aliasData,aliasCode,aliasProperties]=rocketMotorPrepare(solid,'solid',properties);
solid.Properties.VariableNames{3}='fuel_mass_kg';
[fuelData,fuelCode,fuelProperties]=rocketMotorPrepare(solid,'solid',properties);
assert(aliasCode==fuelCode && isequal(aliasData,fuelData) && ...
    isequal(aliasProperties,fuelProperties), ...
    'RocketMotorCheck:SolidAlias','Solid propellant_mass_kg does not match fuel_mass_kg.');
metrics=struct('NamedAndNumericCodesChecked',3,'SolidPropellantAliasChecked',true);
end

function metrics=checkInvalid()
[source,properties]=fixture();
count=0;
for bad={'electric',0,4,1.5,NaN,[1,2]}
    expectError(@() rocketMotorPrepare(source,bad{1},properties));
    count=count+1;
end
malformed={source([1,3,2,4,5],:),source([1,2,2,4,5],:), ...
    source(1,:),[source(:,1),zeros(size(source,1),1)]};
for k=1:numel(malformed)
    expectError(@() rocketMotorPrepare(malformed{k},'hybrid',properties));
    count=count+1;
end
for column=1:2
    for bad=[NaN,Inf,-1]
        altered=source;
        altered(2,column)=bad;
        expectError(@() rocketMotorPrepare(altered,'hybrid',properties));
        count=count+1;
    end
end
badProperties={rmfield(properties,'FuelInitialMass')};
altered=properties; altered.FuelResidualMass=altered.FuelInitialMass+0.01;
badProperties{end+1}=altered;
altered=properties; altered.OxidizerResidualMass=-0.1;
badProperties{end+1}=altered;
altered=properties; altered.DryMass=NaN;
badProperties{end+1}=altered;
altered=properties; altered.DryInertia=[1;2];
badProperties{end+1}=altered;
altered=properties; altered.FuelInitialInertia(1)=-1;
badProperties{end+1}=altered;
altered=properties; altered.DryMass=0;
badProperties{end+1}=altered;
altered=properties; altered.FuelResidualMass=0;
badProperties{end+1}=altered;
for k=1:numel(badProperties)
    expectError(@() rocketMotorPrepare(source,'hybrid',badProperties{k}));
    count=count+1;
end
[profile,properties]=profileFixture();
badProfiles={};
altered=profile; altered.fuel_mass_kg(3)=altered.fuel_mass_kg(2)+0.001;
badProfiles{end+1}=altered;
altered=profile; altered.oxidizer_mass_kg(2)=NaN;
badProfiles{end+1}=altered;
altered=profile; altered.fuel_mass_kg(end)=-0.1;
badProfiles{end+1}=altered;
altered=profile; altered.fuel_mass_kg(1)=altered.fuel_mass_kg(1)+0.01;
badProfiles{end+1}=altered;
altered=profile; altered.oxidizer_mass_kg(end)=altered.oxidizer_mass_kg(end)+0.01;
badProfiles{end+1}=altered;
for k=1:numel(badProfiles)
    expectError(@() rocketMotorPrepare(badProfiles{k},'liquid',properties));
    count=count+1;
end
solid=profile(:,{'time_s','thrust_N','fuel_mass_kg'});
solid.propellant_mass_kg=solid.fuel_mass_kg;
solidProps=solidProperties(properties);
expectError(@() rocketMotorPrepare(solid,'solid',solidProps));
count=count+1;
altered=solidProps; altered.OxidizerInitialInertia=ones(3,1);
expectError(@() rocketMotorPrepare(source,'solid',altered));
count=count+1;
altered=solidProps; altered.FuelResidualMass=altered.FuelInitialMass;
expectError(@() rocketMotorPrepare(source,'solid',altered));
count=count+1;
metrics=struct('InvalidInputsRejected',count, ...
    'IncludesNonmonotonicTimeAndMassGrowth',true,'IncludesNonfiniteAndResidualBounds',true);
end

function metrics=checkPreparedValidation()
% Decimal endpoints exercise roundoff in cache reconstruction independently.
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
Rocket=loadDemonstrationSettings(navigationDirectory);
properties=Rocket.Motor.Properties;
% This decimal-profile fixture has its own masses, without matching grains.
properties.GrainInertiaEnabled=0;
properties.FuelInitialMass=0.9;
properties.FuelResidualMass=0.2;
properties.FuelResidualInertia=properties.FuelInitialInertia/5;
source=table([0;1;2],[0;100;0],[0.9;0.6;0.2], ...
    'VariableNames',{'time_s','thrust_N','fuel_mass_kg'});
[data,code,properties]=rocketMotorPrepare(source,'solid',properties);
Rocket.Motor=struct('StaticFire',data,'Type',code,'Properties',properties);
rocketPlantValidateConfig(Rocket);
tiny=Rocket;
[tiny.Motor.StaticFire,tiny.Motor.Type,tiny.Motor.Properties]= ...
    rocketMotorPrepare([0,0;1,1e-12;2,0],'solid',properties);
rocketPlantValidateConfig(tiny);
bad=tiny; bad.Motor.StaticFire.TotalImpulse=0;
expectError(@() rocketPlantValidateConfig(bad));
bad=tiny; bad.Motor.StaticFire.TotalImpulse=2e-12;
expectError(@() rocketPlantValidateConfig(bad));
bad=tiny; bad.Motor.StaticFire.CumulativeImpulse(2)=0;
expectError(@() rocketPlantValidateConfig(bad));
bad=Rocket; bad.Motor.StaticFire.HasFuelMassProfile=1-1e-12;
expectError(@() rocketPlantValidateConfig(bad));
bad=Rocket; bad.Motor.StaticFire.FuelFraction(1)=0.99;
expectError(@() rocketPlantValidateConfig(bad));
metrics=struct('DecimalMassEndpointsAccepted',true, ...
    'TinyPositiveImpulseAccepted',true,'CorruptCachesAndFlagsRejected',true);
end

function expectError(action)
rejected=false;
try
    action();
catch
    rejected=true;
end
assert(rejected,'RocketMotorCheck:ExpectedRejection','Invalid motor input was accepted.');
end

function metrics=checkCsv(directory)
[profile,properties]=profileFixture();
filename=[tempname(directory),'.csv'];
fileCleanup=onCleanup(@() deleteOwnedFile(filename));
writetable(profile,filename);
[fromFile,code,prepared]=rocketMotorPrepare(filename,'liquid',properties);
[fromTable,tableCode,tableProps]=rocketMotorPrepare(profile,'liquid',properties);
assert(samePreparedData(fromFile,fromTable) && code==tableCode && isequal(prepared,tableProps), ...
    'RocketMotorCheck:CsvProfile','CSV and table static-fire imports disagree.');
simple=profile(:,{'time_s','thrust_N'});
writetable(simple,filename);
[fromFile,code]=rocketMotorPrepare(filename,'liquid',properties);
[fromNumeric,numericCode]=rocketMotorPrepare([simple.time_s,simple.thrust_N],'liquid',properties);
assert(samePreparedData(fromFile,fromNumeric) && code==numericCode, ...
    'RocketMotorCheck:CsvNumeric','Thrust-only CSV and numeric imports disagree.');
simple.thrust_N=2*simple.thrust_N;
writetable(simple,filename);
[reloaded,reloadedCode]=rocketMotorPrepare(filename,'liquid',properties);
assert(reloadedCode==code && abs(reloaded.TotalImpulse-2*fromFile.TotalImpulse)<1e-12 && ...
    max(abs(reloaded.Thrust-2*fromFile.Thrust))<1e-12, ...
    'RocketMotorCheck:FreshReload','Changed CSV was hidden by retained import state.');
metrics=struct('CsvMatchesNumericAndTable',true,'FileChangeReloaded',true, ...
    'TemporaryFixtureRemovedOnReturn',true);
end

function deleteOwnedFile(filename)
if isfile(filename), delete(filename); end
end

function equal=samePreparedData(first,second)
% CSV decimal serialization may change a double by a rounding bit.
names=fieldnames(first);
equal=isequal(names,fieldnames(second));
if ~equal, return; end
for k=1:numel(names)
    a=first.(names{k}); b=second.(names{k});
    if ~isequal(size(a),size(b)) || ...
            max(abs(a(:)-b(:)))>1e-12*max(1,max(abs(b(:))))
        equal=false;
        return;
    end
end
end

function metrics=checkDemonstration()
% Coincident component centers preserve the historical fixed-CM oracle.
source=[0,0;0.05,2800;0.2,3400;1.5,2800;2.7,2300;3,0];
[~,properties]=fixture();
properties=solidProperties(properties);
properties.DryMass=2;
properties.DryInertia=[1;1;0.006];
properties.FuelInitialMass=4.5;
properties.FuelResidualMass=0;
properties.FuelInitialInertia=[0.3;0.3;0.007];
properties.FuelResidualInertia=zeros(3,1);
airframeMass=16;
airframeInertia=[8.4;8.4;0.044];
[data,code,prepared]=rocketMotorPrepare(source,'solid',properties);
[~,total]=linearReference(3,source);
maximumError=0;
for tau=[-1,0,0.027,0.09,0.52,1,1.83,2.85,3,5]
    [expectedForce,impulse]=linearReference(tau,source);
    fraction=max(0,min(1,1-impulse/total));
    expectedMass=18+4.5*fraction;
    expectedInertia=[9.4;9.4;0.05]+[0.3;0.3;0.007]*fraction;
    expectedRate=-4.5*expectedForce/total;
    expectedIRate=-[0.3;0.3;0.007]*expectedForce/total;
    [force,motorMass,motorI,rate,iRate]=rocketMotorModel(tau,data,code,prepared);
    error=max(abs([force-expectedForce;airframeMass+motorMass-expectedMass; ...
        airframeInertia+motorI-expectedInertia;rate-expectedRate;iRate-expectedIRate]));
    maximumError=max(maximumError,error);
end
assert(maximumError<2e-11,'RocketMotorCheck:DemoRegression', ...
    'Separated motor and airframe disagree with the historical demonstration.');
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
Rocket=loadDemonstrationSettings(navigationDirectory,'generic');
actualDefaultError=0;
for tau=[-1,0,0.027,0.09,0.52,1,1.83,2.85,3,5]
    [expectedForce,impulse]=linearReference(tau,source);
    fraction=max(0,min(1,1-impulse/total));
    % The actual defaults retain the historical inertia about fixed origin O.
    % The CM is aft during burn and approaches O as propellant is consumed.
    expectedMass=18+4.5*fraction;
    expectedRate=-4.5*expectedForce/total;
    expectedCenter=-0.2*(4.5*fraction)/expectedMass;
    expectedCenterRate=expectedRate*(-0.2-expectedCenter)/expectedMass;
    expectedReferenceInertia=[9.4;9.4;0.05]+[0.3;0.3;0.007]*fraction;
    expectedReferenceIRate=-[0.3;0.3;0.007]*expectedForce/total;
    expectedInertia=expectedReferenceInertia- ...
        [expectedMass*expectedCenter^2;expectedMass*expectedCenter^2;0];
    shiftRate=expectedRate*expectedCenter^2+ ...
        2*expectedMass*expectedCenter*expectedCenterRate;
    expectedIRate=expectedReferenceIRate-[shiftRate;shiftRate;0];
    [force,mass,inertia,rate,iRate,massProperties]= ...
        rocketPlantProperties(Rocket.IgnitionTime+tau,Rocket);
    error=max(abs([force-expectedForce;mass-expectedMass; ...
        inertia-expectedInertia;rate-expectedRate;iRate-expectedIRate; ...
        massProperties.CenterOfMass-[0;0;expectedCenter]; ...
        massProperties.CenterOfMassRate-[0;0;expectedCenterRate]; ...
        massProperties.ReferenceInertia-expectedReferenceInertia]));
    actualDefaultError=max(actualDefaultError,error);
end
assert(actualDefaultError<2e-10,'RocketMotorCheck:DefaultRegression', ...
    'Actual default mass, moving CM or parallel-axis inertia disagrees with its independent reference.');
[~,~,wetInertia,~,~,wetProperties]=rocketPlantProperties(Rocket.IgnitionTime-1,Rocket);
[~,~,dryInertia,~,~,dryProperties]=rocketPlantProperties(Rocket.IgnitionTime+4,Rocket);
assert(abs(wetProperties.CenterOfMass(3)+0.04)<1e-12 && ...
    abs(dryProperties.CenterOfMass(3))<1e-12, ...
    'RocketMotorCheck:DefaultCenters','Generic rocket CM must shift from -0.04 m to zero during burn.');
metrics=struct('HistoricalWetMassKg',22.5,'HistoricalDryMassKg',18, ...
    'HistoricalBurnTimeS',3,'MaximumPropertyError',maximumError, ...
    'ActualDefaultMaximumPropertyError',actualDefaultError, ...
    'DefaultWetCenterOfMassZ_M',wetProperties.CenterOfMass(3), ...
    'DefaultDryCenterOfMassZ_M',dryProperties.CenterOfMass(3), ...
    'DefaultWetInertiaAtCM_Kgm2',wetInertia, ...
    'DefaultDryInertiaAtCM_Kgm2',dryInertia);
end

function Rocket=loadDemonstrationSettings(navigationDirectory,parameterSet)
Rocket=struct();
if nargin>1, RocketParameterSet=parameterSet; end %#ok<NASGU> settings script consumes selector
run(fullfile(navigationDirectory,'settings','rocketPlantSettings.m'));
end

function metrics=checkCalisto()
% Independent references transcribed from RocketPy's getting_started notebook
% and its Cesaroni_M1670.eng example, not derived from the loaded defaults.
% O is the combined dry center: shift every notebook body station together.
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
Rocket=loadDemonstrationSettings(navigationDirectory);
propellantMass=5*1815*pi*(0.033^2-0.015^2)*0.12;
expectedDryMass=14.426+1.815;
expectedWetMass=19.196911961392022;
originalDryCenter=-0.10482544178314143;
fuelCenter=-0.858-originalDryCenter;
hardwareCenter=-0.938-originalDryCenter;
expectedNozzle=-1.255-originalDryCenter;
expectedNozzleGyration=[(expectedNozzle^2+0.033^2)/4; ...
    (expectedNozzle^2+0.033^2)/4;0.033^2/2];
expectedWetCenter=-0.11597269863647003;
expectedWetInertia=[9.379958819666424;9.379958819666424;0.03794203415863456];
expectedDryInertia=[7.864454690127454;7.864454690127454;0.036];
expectedFuelInertia=[0.0968903602264884;0.0968903602264884;0.0019420341586345589];
source=[0,0;0.055,100;0.092,1500;0.1,2000;0.15,2200;0.2,1800; ...
    0.5,1950;1,2034;1.5,2000;2,1900;2.5,1760;2.9,1700; ...
    3,1650;3.3,530;3.4,350;3.9,0];
expectedImpulse=6026.35;
P=Rocket.Motor.Properties;
parameterError=max(abs([Rocket.DryMass-14.426;Rocket.DryCenterOfMassZ+originalDryCenter; ...
    Rocket.DryInertia-[6.321;6.321;0.034];Rocket.BodyRadius-0.0635; ...
    P.DryMass-1.815;P.DryInertia-[0.125;0.125;0.002]; ...
    P.DryCenterOfMassZ-hardwareCenter;P.FuelInitialMass-propellantMass; ...
    P.FuelResidualMass;P.FuelInitialInertia-expectedFuelInertia; ...
    P.FuelResidualInertia;P.FuelInitialCenterOfMassZ-fuelCenter; ...
    P.FuelResidualCenterOfMassZ-fuelCenter; ...
    P.OxidizerInitialMass;P.OxidizerResidualMass; ...
    Rocket.ThrustOffset-[0;0;expectedNozzle]; ...
    Rocket.NozzleGyration-expectedNozzleGyration]));
assert(Rocket.Motor.Type==1 && parameterError<2e-12, ...
    'RocketMotorCheck:CalistoParameters', ...
    'Selected defaults do not match the Calisto/Cesaroni notebook parameters in the fixed dry-CM frame.');
fire=Rocket.Motor.StaticFire;
assert(isequal(size(fire.Time),[size(source,1),1]) && ...
    max(abs(fire.Time-source(:,1)))<1e-12 && ...
    max(abs(fire.Thrust-source(:,2)))<1e-12 && ...
    abs(fire.TotalImpulse-expectedImpulse)<1e-9 && fire.Time(end)==3.9, ...
    'RocketMotorCheck:CalistoStaticFire', ...
    'Calisto must use the original example thrust samples, 3.9 s burn and 6026.35 N s impulse.');
maximumReplayError=0;
for tau=[-1,0,0.03,0.08,0.12,0.72,1.8,3.2,3.65,3.9,5]
    [expectedForce,impulse]=linearReference(tau,source);
    fraction=max(0,min(1,1-impulse/expectedImpulse));
    expectedMass=expectedDryMass+propellantMass*fraction;
    expectedRate=-propellantMass*expectedForce/expectedImpulse;
    expectedCenter=fuelCenter*propellantMass*fraction/expectedMass;
    expectedCenterRate=expectedRate*(fuelCenter-expectedCenter)/expectedMass;
    [force,mass,~,rate,~,A]=rocketPlantProperties(Rocket.IgnitionTime+tau,Rocket);
    maximumReplayError=max(maximumReplayError,max(abs([force-expectedForce; ...
        mass-expectedMass;rate-expectedRate;A.CenterOfMass-[0;0;expectedCenter]; ...
        A.CenterOfMassRate-[0;0;expectedCenterRate]])));
end
assert(maximumReplayError<2e-10,'RocketMotorCheck:CalistoReplay', ...
    'Calisto thrust, mass flow or center history disagrees with independent static-fire integration.');
[wetThrust,wetMass,wetInertia,wetRate,wetIRate,wetA]= ...
    rocketPlantProperties(Rocket.IgnitionTime-1,Rocket);
[dryThrust,dryMass,dryInertia,dryRate,dryIRate,dryA]= ...
    rocketPlantProperties(Rocket.IgnitionTime+5,Rocket);
endpointError=max(abs([wetMass-expectedWetMass;dryMass-expectedDryMass; ...
    wetInertia-expectedWetInertia;dryInertia-expectedDryInertia; ...
    wetA.CenterOfMass-[0;0;expectedWetCenter];dryA.CenterOfMass; ...
    wetThrust;dryThrust;wetRate;dryRate;wetIRate;dryIRate]));
assert(endpointError<2e-12,'RocketMotorCheck:CalistoEndpoints', ...
    'Calisto wet/dry mass, center or parallel-axis inertia disagrees with notebook geometry.');
expectedNoseTip=1.278-originalDryCenter;
expectedFinLeadingEdge=-1.04956-originalDryCenter;
expectedFinCP=expectedFinLeadingEdge-0.05;
expectedTailTop=-1.194656-originalDryCenter;
expectedTailCP=expectedTailTop-0.060*(1+0.0435/(0.0635+0.0435))/3;
geometryError=max(abs([Rocket.NoseLength-0.55829;Rocket.NoseTipZ-expectedNoseTip; ...
    Rocket.NoseCPFraction-0.5; ...
    Rocket.AeroSurfaceCP(1,3)-(expectedNoseTip-0.5*0.55829); ...
    Rocket.FinLeadingEdgeZ-expectedFinLeadingEdge; ...
    Rocket.FinRootChord-0.120;Rocket.FinTipChord-0.060;Rocket.FinSpan-0.110; ...
    Rocket.FinSweepLength-0.060;Rocket.AeroSurfaceCP(2,3)-expectedFinCP; ...
    Rocket.FinLiftSlope2D-0.11/0.017453293; ...
    Rocket.FinNumber-4;Rocket.FinCant;Rocket.TailTopZ-expectedTailTop; ...
    Rocket.TailLength-0.060;Rocket.TailTopRadius-0.0635;Rocket.TailBottomRadius-0.0435; ...
    Rocket.AeroSurfaceCP(3,3)-expectedTailCP]));
assert(geometryError<2e-12,'RocketMotorCheck:CalistoBodyStations', ...
    'Calisto surface stations or nose/tail CPs were not shifted consistently with the fixed dry-CM origin.');
assert(Rocket.AeroMach(1)==0 && Rocket.AeroMach(2)==0.01 && ...
    abs(Rocket.AeroCdPowered(1)-0.333865758)<1e-12 && ...
    abs(Rocket.AeroCdCoast(1)-0.333865758)<1e-12, ...
    'RocketMotorCheck:CalistoDragSource', ...
    'Calisto defaults must load the example drag curves and hold their initial Cd at Mach zero.');
rocketPlantValidateConfig(Rocket);
metrics=struct('ExpectedPropellantMassKg',propellantMass, ...
    'ExpectedWetMassKg',expectedWetMass,'ExpectedDryMassKg',expectedDryMass, ...
    'ExpectedImpulseNs',expectedImpulse,'BurnTimeS',3.9, ...
    'WetCenterOfMassZ_M',wetA.CenterOfMass(3), ...
    'DryCenterOfMassZ_M',dryA.CenterOfMass(3), ...
    'WetInertiaAtCM_Kgm2',wetInertia,'DryInertiaAtCM_Kgm2',dryInertia, ...
    'MaximumParameterError',parameterError,'MaximumReplayError',maximumReplayError, ...
    'MaximumEndpointError',endpointError,'MaximumStationError',geometryError);
end

function metrics=checkCalistoAnalysisSource()
% The open-loop analysis bypasses the deployment table at the actual force
% consumer, including legacy callers that still request an absolute Cd.
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
[Rocket,Airbrake]=loadAnalysisSettings(navigationDirectory);
[genericRocket,genericAirbrake]=loadAnalysisSettings(navigationDirectory,'generic');
assert(Rocket.UseCdLookup==0 && Airbrake.Enabled==0 && ...
    genericRocket.UseCdLookup==1 && genericAirbrake.Enabled==1, ...
    'RocketMotorCheck:CalistoAnalysisMode', ...
    'Calisto analysis must disable control/table selection while the retained generic preset remains enabled.');
assetDirectory=fullfile(navigationDirectory,'settings','rocketpy_calisto');
curves={readmatrix(fullfile(assetDirectory,'powerOnDragCurve.csv')), ...
    readmatrix(fullfile(assetDirectory,'powerOffDragCurve.csv'))};
Rocket.WindNED=zeros(size(Rocket.WindNED));
x=rocketPlantInitialize(Rocket);
x(1:3)=[0;0;-1000];
x(7:10)=[0;0;0;1];
x(11:13)=zeros(3,1);
x(14)=2;
gust=zeros(3,1);
[rho,~,soundSpeed]=rocketPlantAtmosphere(Rocket.AltitudeMSL+1000);
times=Rocket.IgnitionTime+[1,Rocket.Motor.StaticFire.Time(end)+1];
machQueries=[0,0.005,0.015,0.345,0.825,0.975,1.15,1.565,2,2.75];
requestedCd=1.8;
maximumCdError=0;
maximumRelativeForceError=0;
for mode=1:2
    source=curves{mode};
    assert(size(source,2)==2 && source(end,1)==2, ...
        'RocketMotorCheck:CalistoAnalysisCurve', ...
        'The independent notebook drag curve must end at Mach 2.');
    for mach=machQueries
        x(4:6)=[0;0;mach*soundSpeed];
        clippedMach=max(source(1,1),min(source(end,1),mach));
        expectedCd=interp1(source(:,1),source(:,2),clippedMach,'linear');
        expectedForce=[0;0;-0.5*rho*(mach*soundSpeed)^2*Rocket.ReferenceArea*expectedCd];
        [force,moment,aero]=rocketPlantAerodynamics(x,times(mode),Rocket,[],gust,requestedCd,true);
        [~,~,~,info]=rocketPlantLoads(x,times(mode),9.80665,Rocket,[],gust,requestedCd,true);
        maximumCdError=max(maximumCdError,max(abs([aero.cd-expectedCd; ...
            aero.cdNominal-expectedCd;info(1)-expectedCd;info(4)-expectedCd])));
        maximumRelativeForceError=max(maximumRelativeForceError, ...
            norm(force-expectedForce)/max(1,norm(expectedForce)));
        assert(~aero.cdOverrideEnabled && info(3)==0 && ...
            aero.cdCommand==requestedCd && info(2)==requestedCd && norm(moment)<1e-10, ...
            'RocketMotorCheck:CalistoAnalysisBypass', ...
            'The active force consumer applied a caller Cd command while the analysis table gate was disabled.');
        % The configuration switch must be reversible without altering the
        % nominal powered/coast curve, command or other rocket properties.
        enabledRocket=Rocket;
        enabledRocket.UseCdLookup=1;
        [enabledForce,~,enabledAero]=rocketPlantAerodynamics(x,times(mode), ...
            enabledRocket,[],gust,requestedCd,true);
        [~,~,~,enabledInfo]=rocketPlantLoads(x,times(mode),9.80665, ...
            enabledRocket,[],gust,requestedCd,true);
        expectedEnabledForce=[0;0;-0.5*rho*(mach*soundSpeed)^2* ...
            Rocket.ReferenceArea*requestedCd];
        assert(enabledAero.cdOverrideEnabled && enabledInfo(3)==1 && ...
            enabledAero.cd==requestedCd && enabledInfo(4)==requestedCd && ...
            abs(enabledAero.cdNominal-expectedCd)<2e-12 && ...
            norm(enabledForce-expectedEnabledForce)/max(1,norm(expectedEnabledForce))<2e-12, ...
            'RocketMotorCheck:CalistoAnalysisSwitch', ...
            'Enabling the configuration gate did not restore the requested absolute Cd at the force consumer.');
    end
end
assert(maximumCdError<2e-12 && maximumRelativeForceError<2e-12, ...
    'RocketMotorCheck:CalistoAnalysisDrag', ...
    'Powered/coast drag does not follow independent notebook interpolation with endpoint clamps.');
metrics=struct('CalistoTableDisabled',Rocket.UseCdLookup==0, ...
    'CalistoControlDisabled',Airbrake.Enabled==0, ...
    'GenericTableAndControlEnabled',genericRocket.UseCdLookup==1 && genericAirbrake.Enabled==1, ...
    'PoweredAndCoastCasesChecked',2*numel(machQueries), ...
    'MachQueries',machQueries,'RequestedCd',requestedCd, ...
    'MaximumCdInterpolationError',maximumCdError, ...
    'MaximumRelativeAxialForceError',maximumRelativeForceError, ...
    'ClampedAboveMachTwo',true,'ConfigurationSwitchRestoresOverride',true);
end

function [Rocket,Airbrake]=loadAnalysisSettings(navigationDirectory,parameterSet)
Rocket=struct(); Airbrake=struct(); CdLookup=struct(); %#ok<NASGU> settings scripts consume CdLookup
RocketCdLookupSource='scenario'; % Preserve this suite's published notebook-drag fixture.
if nargin>1, RocketParameterSet=parameterSet; end %#ok<NASGU> settings script consumes selector
run(fullfile(navigationDirectory,'settings','rocketPlantSettings.m'));
run(fullfile(navigationDirectory,'settings','rocketCdLookupSettings.m'));
run(fullfile(navigationDirectory,'settings','airbrakeSettings.m'));
end

function metrics=checkStateless()
[source,properties]=fixture();
[data,code,prepared]=rocketMotorPrepare(source,'hybrid',properties);
query=[0.49,2.05,-0.3,1.23,3.1,0.49];
results=zeros(11,numel(query));
for k=1:numel(query)
    [force,mass,inertia,rate,iRate,remaining]=rocketMotorModel(query(k),data,code,prepared);
    results(:,k)=[force;mass;inertia;rate;iRate;remaining];
end
assert(isequal(results(:,1),results(:,end)), ...
    'RocketMotorCheck:QueryOrder','Motor result depends on call order or retained state.');
other=source; other(:,2)=3*other(:,2);
[otherData,otherCode,otherProps]=rocketMotorPrepare(other,'liquid',properties);
rocketMotorModel(1.1,otherData,otherCode,otherProps);
[force,mass,inertia,rate,iRate,remaining]=rocketMotorModel(query(1),data,code,prepared);
assert(isequal([force;mass;inertia;rate;iRate;remaining],results(:,1)), ...
    'RocketMotorCheck:CrossMotorState','Preparing another motor changed the first motor.');
metrics=struct('ReverseTimeAndRepeatedQueriesChecked',true, ...
    'InterleavedMotorConfigurationsChecked',true);
end
