function report = checkRocketAirbrakeSimulation(outputDirectory)
%CHECKROCKETAIRBRAKESIMULATION Automatic estimated-feedback airbrake checkup.
% Transient SimulationInput overrides preserve the editable saved defaults.
% Truth is used here to assess flight performance, motor burnout and physical
% Environment airspeed/Cd; Control inputs remain Navigation/IMU estimates.
% Performance analysis combines controller diagnostics and actual actuator
% position externally, without feeding truth velocity, wind or position to Control.
% This target-based check explicitly selects controller law mode 0; the
% current exact RocketPy law is checked by the exact-v2 comparison runner.
% Vehicle and drag table are pinned: Calisto with the Canario total-Cd grid
% (Mach x deployment). The default IREC vehicle has no airbrake drag data and
% flies its Mach curves (Rocket.UseCdLookup=0), so the table chain checked
% here is inactive there. The selectors are set in the base workspace for
% the InitFcn and restored afterwards. Mach for the independent lookup uses
% the logged true airspeed and Environment sound speed.
% Input: outputDirectory, optional directory for the MAT, JSON and PNG results.
% Output: report, scenario metrics and gate/table/actuator check results.
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath)); %#ok<NASGU>
addpath(fullfile(navigationDirectory,'functions','aux_Motor'));
if nargin<1
    outputDirectory=fullfile(navigationDirectory,'RocketPlant','validation','estimated-airbrake-v1');
end
if ~isfolder(outputDirectory), mkdir(outputDirectory); end
[directoryExists,directoryAttributes]=fileattrib(outputDirectory);
assert(directoryExists,'AirbrakeCheck:OutputDirectory','Cannot resolve output directory.');
% InitFcn changes pwd: resolve the directory before entering the simulations.
outputDirectory=directoryAttributes.Name;
Rocket=struct(); Weather=struct(); CdLookup=struct(); Airbrake=struct();
RocketParameterSet='calisto'; RocketScenario='rocketpy-airbrakes'; RocketCdLookupSource='canario'; %#ok<NASGU>
run(fullfile(navigationDirectory,'rocketPlantMain.m'));
assert(Rocket.UseCdLookup==1 && Rocket.CdLookupIsIncremental==0 && ...
    isfield(CdLookup,'Mode') && CdLookup.Mode==2 && isfield(CdLookup,'MachBreakpoints'), ...
    'AirbrakeCheck:Configuration', ...
    'Expected the Calisto Canario total-Cd Mach grid with the plant table active.');
assert(bdIsLoaded('NavigationRocketPlant'),'AirbrakeCheck:ModelClosed', ...
    'Open NavigationRocketPlant before running this integrated check.');
assert(strcmp(get_param('NavigationRocketPlant','FastRestart'),'off'), ...
    'AirbrakeCheck:FastRestartOn', ...
    'Run this check with FastRestart off so each scenario receives full initialization.');
% The InitFcn reads these selectors from the base workspace. Hide any left
% there by earlier runs and restore them when the check ends, so the next
% ordinary simulation keeps its own configuration.
baseNames={'RocketParameterSet','RocketScenario','RocketCdLookupSource', ...
    'RocketWeatherSource','RocketWeatherSnapshot', ...
    'RocketWeatherForecastDateTimeUTC','RocketWeatherForecastCacheMode'};
basePresent=false(size(baseNames)); basePrevious=cell(size(baseNames));
for n=1:numel(baseNames)
    basePresent(n)=evalin('base',sprintf('exist(''%s'',''var'')==1',baseNames{n}));
    if basePresent(n), basePrevious{n}=evalin('base',baseNames{n}); end
end
baseCleanup=onCleanup(@() restoreBaseSelectors(baseNames,basePresent,basePrevious)); %#ok<NASGU>
evalin('base',['clear ' strjoin(baseNames,' ')]);
targetPath=Simulink.ID.getFullName('NavigationRocketPlant:1649');
enablePath=Simulink.ID.getFullName('NavigationRocketPlant:1675');
scenarios={'disabled','target-3000','target-2900'};
targets=[3000 3000 2900];
stopTimes=[85 350 85];
metrics=cell(1,numel(scenarios));
flight=cell(1,numel(scenarios));
for k=1:numel(scenarios)
    fprintf('Starting %s\n',scenarios{k});
    in=Simulink.SimulationInput('NavigationRocketPlant');
    initialize=sprintf(['RocketParameterSet=''calisto''; RocketScenario=''rocketpy-airbrakes''; ' ...
        'RocketCdLookupSource=''canario''; run(''%s''); Airbrake.ControlLawMode=0;'], ...
        strrep(fullfile(navigationDirectory,'rocketPlantMain.m'),'''',''''''));
    in=in.setModelParameter('StopTime',num2str(stopTimes(k)), 'LoadExternalInput','off','InitFcn',initialize);
    in=in.setBlockParameter(targetPath,'Value',num2str(targets(k)));
    in=in.setBlockParameter(enablePath,'Value',num2str(k~=1));
    started=tic;
    out=sim(in);
    assert(isempty(out.SimulationMetadata.ExecutionInfo.ErrorDiagnostic), ...
        'AirbrakeCheck:SimulationError','Simulation returned an error diagnostic.');
    elapsed=toc(started);
    t=out.AirbrakeControl.Time;
    a=out.AirbrakeControl.Data;
    x=out.RocketPlantState.Data;
    debug=out.RocketPlantDebug.Data;
    assert(numel(t)==size(x,1) && size(a,2)==12 && all(isfinite([x(:);a(:)])));
    assert(size(debug,1)==numel(t) && all(isfinite(debug(:))));
    % Motor truth stays outside Control. A coast inference can precede zero
    % thrust during a declining thrust tail; check actual enable separately.
    actualBurnoutTime=Rocket.IgnitionTime+Rocket.Motor.StaticFire.Time(end);
    lastPoweredIndex=find(debug(:,3)>1e-9,1,'last');
    assert(~isempty(lastPoweredIndex),'AirbrakeCheck:NoThrust','No powered flight recorded.');
    gate=a(:,6)>0.5;
    stop=find(a(:,5)>0.5,1);
    active=find(gate);
    assert(~isempty(stop) && all(a(stop:end,5)==1) && ~any(gate(stop:end)), ...
        'AirbrakeCheck:DescentRestart','Stop latch failed during descent.');
    assert(a(stop,2)<=-Airbrake.StopDownSpeed && a(stop-1,2)>-Airbrake.StopDownSpeed);
    assert(all(a(gate,3)==1 & a(gate,4)==1 & a(gate,2)<Airbrake.MaxUpVelocity));
    assert(~any(gate(t<actualBurnoutTime-1e-9)) && all(debug(gate,3)<=1e-9), ...
        'AirbrakeCheck:EarlyEnable','Airbrakes enabled before actual motor burnout.');
    commands=a(:,10);
    commandGridDeviation=max(abs(commands/Airbrake.CommandStep- ...
        round(commands/Airbrake.CommandStep)));
    assert(all(commands>=0 & commands<=1) && commandGridDeviation<1e-10, ...
        'AirbrakeCheck:CommandGrid','Actuator targets are outside the allowed command grid.');
    assert(all(a(:,11)>=0 & a(:,11)<=1));
    actualRate=max(abs(diff(a(:,11)))/Airbrake.Ts);
    assert(actualRate<=Airbrake.MaxLevelRate+1e-9);
    assert(all(a(~gate,10)==0));
    lookup=out.RocketCdLookup.Data;
    cdControl=out.RocketCdControl.Data;
    % RocketCdLookup is Environment's physical table, after actuator dynamics.
    % WeatherTruth columns 1:3 already include mean wind and gust; do not add
    % its separately logged gust columns 9:11 again. State velocity is NED.
    weather=out.WeatherTruth.Data;
    assert(size(weather,2)==11 && size(weather,1)==numel(t) && ...
        all(isfinite(weather(:))) && ...
        max(abs(out.WeatherTruth.Time(:)-t(:)))<1e-9 && ...
        max(abs(out.RocketCdLookup.Time(:)-t(:)))<1e-9, ...
        'AirbrakeCheck:PhysicalLookupAlignment', ...
        'Physical lookup and total wind must be finite and aligned with flight data.');
    airspeedOracle=sqrt(sum((x(:,4:6)-weather(:,1:3)).^2,2));
    airspeedOracleError=max(abs(lookup(:,1)-airspeedOracle));
    airspeedDebugError=max(abs(lookup(:,1)-debug(:,5)));
    assert(airspeedOracleError<1e-10 && airspeedDebugError<1e-10, ...
        'AirbrakeCheck:PhysicalAirSpeed', ...
        'Environment Cd lookup must use true NED velocity minus total NED wind.');
    onboardLookup=out.ControlCdLookup.Data;
    assert(size(onboardLookup,1)==numel(t) && size(onboardLookup,2)==7 && ...
        all(isfinite(onboardLookup(:))) && ...
        max(abs(out.ControlCdLookup.Time(:)-t(:)))<1e-9 && ...
        all(onboardLookup(:,6)==1 & onboardLookup(:,7)==1), ...
        'AirbrakeCheck:OnboardLookup', ...
        'The separate onboard lookup must remain active and aligned every sample.');
    onboardCommandError=max(abs(onboardLookup(:,3)-a(:,10)));
    assert(onboardCommandError<1e-12,'AirbrakeCheck:OnboardCommand', ...
        'Onboard lookup must use commanded level without actuator-position feedback.');
    assert(size(lookup,1)==numel(t) && all(lookup(:,6)==1 & lookup(:,7)==1) && ...
        all(a(:,12)==1) && all(cdControl(:,3)==1), ...
        'AirbrakeCheck:ContinuousTable','Cd table must be selected on every sample.');
    assert(max(abs(lookup(:,3)-a(:,11)))<1e-12, ...
        'AirbrakeCheck:ActualDeployment','Cd lookup must follow actual actuator position.');
    % Independent interpolation checks every physical Mach/deployment query.
    % Mach is true airspeed over Environment sound speed (WeatherTruth column
    % 6; columns 4:8 are [rho;p;a;T;humidity]); both axes are clamped to the
    % table bounds, as in the plant. Column 2 logs the clamped Mach in m/s.
    soundSpeed=weather(:,6);
    machAxis=CdLookup.MachBreakpoints(:);
    expectedMach=min(machAxis(end),max(machAxis(1),lookup(:,1)./soundSpeed));
    expectedLevel=min(1,max(0,lookup(:,3)));
    queryError=max([abs(lookup(:,2)./soundSpeed-expectedMach); ...
        abs(lookup(:,4)-expectedLevel)]);
    assert(queryError<1e-12,'AirbrakeCheck:LookupQuery', ...
        'Plant lookup coordinates disagree with the clamped Mach and deployment.');
    expectedCd=interp2(CdLookup.ControlBreakpoints,machAxis, ...
        CdLookup.Table,expectedLevel,expectedMach,'linear');
    tableError=max(abs(expectedCd-lookup(:,5)));
    assert(tableError<1e-12 && max(abs(cdControl(:,4)-lookup(:,5)))<1e-12, ...
        'AirbrakeCheck:SelectedCd','Plant Cd disagrees with the continuous lookup.');
    nominal=a(:,11)==0;
    nominalCd=interp1(machAxis,CdLookup.Table(:,1),expectedMach(nominal),'linear');
    nominalError=max(abs(nominalCd-lookup(nominal,5)));
    assert(any(nominal) && nominalError<1e-12, ...
        'AirbrakeCheck:NominalColumn','Retracted airbrakes must use level-zero nominal Cd.');
    [peak,index]=max(-x(:,3));
    m=struct('Scenario',scenarios{k},'TargetAGLM',targets(k), ...
        'ActualApogeeAGLM',peak,'TargetErrorM',peak-targets(k), ...
        'ApogeeTimeS',t(index),'StopLatchTimeS',t(stop),'StopUpVelocityMps',a(stop,2), ...
        'CommandStep',Airbrake.CommandStep,'CommandTargets',unique(commands).', ...
        'MaximumCommandGridDeviation',commandGridDeviation, ...
        'MaxDeployment',max(a(:,11)),'MaxLevelRatePerSecond',actualRate, ...
        'SimulationStopTimeS',t(end),'WallTimeS',elapsed,'PassedGates',true, ...
        'ActualMotorBurnoutTimeS',actualBurnoutTime, ...
        'LastPoweredSampleTimeS',t(lastPoweredIndex), ...
        'EnableAfterActualBurnout',true, ...
        'TableActiveEverySample',true,'MaxLookupQueryError',queryError, ...
        'MaxTableInterpolationError',tableError, ...
        'MaxNominalColumnError',nominalError, ...
        'MaxAirSpeedWindOracleDifferenceMps',airspeedOracleError, ...
        'MaxAirSpeedDebugDifferenceMps',airspeedDebugError, ...
        'OnboardLookupActiveEverySample',true, ...
        'OnboardCommandDifference',onboardCommandError, ...
        'MaxOnboardPhysicalCdDifference',max(abs(onboardLookup(:,5)-lookup(:,5))));
    coastIndex=find(a(:,3)>0.5,1);
    assert(~isempty(coastIndex),'AirbrakeCheck:NoCoast','IMU coast event was not detected.');
    m.CoastDetectedTimeS=t(coastIndex);
    m.CoastDetectionRelativeToBurnoutS=t(coastIndex)-actualBurnoutTime;
    if k==1
        assert(all(a(:,11)==0) && all(a(:,12)==1));
        assert(~any(gate));
        m.NominalColumnEverySample=true;
    else
        assert(~isempty(active));
        m.FirstGateTimeS=t(active(1));
        m.FirstGateUpVelocityMps=a(active(1),2);
        m.FirstGateEstimatedHeightAGLM=a(active(1),1);
        m.FirstGatePredictedUnbrakedApogeeAGLM=a(active(1),7);
        % This is an initial approximation; record actual error for tuning.
        m.Within50M=abs(m.TargetErrorM)<=50;
        if k==2
            assert(x(end,14)==5,'AirbrakeCheck:Landing','Full flight did not land.');
            save(fullfile(outputDirectory,'simulation.mat'), ...
                'out','Rocket','Weather','CdLookup','Airbrake','m');
        end
    end
    metrics{k}=m;
    flight{k}=struct('Time',t,'Height',-x(:,3),'Control',a);
    fprintf('%s apogee %.3f m, error %+.3f m, stop %.3f s\n', ...
        scenarios{k},peak,peak-targets(k),t(stop));
end
report=struct('Controller','Simple proportional unbraked-apogee guidance', ...
    'Feedback','Navigation estimates and measured IMU coast detection', ...
    'Vehicle','calisto','CdTable','canario: total Cd on a Mach x deployment grid', ...
    'LookupSpeed','Environment CM air-relative speed from truth velocity minus total wind', ...
    'LookupMach','Lookup speed over Environment sound speed', ...
    'ControlLookupSpeed','Navigation ground speed; onboard zero-wind estimate', ...
    'NoElapsedTimeFlightGates',true, ...
    'CommandStep',Airbrake.CommandStep,'CommandTargets',0:Airbrake.CommandStep:1, ...
    'StopDownSpeedMps',Airbrake.StopDownSpeed,'MaxUpSpeedMps',Airbrake.MaxUpVelocity, ...
    'Scenarios',{metrics});
file=fopen(fullfile(outputDirectory,'simulation-checks.json'),'w');
assert(file>=0);
fileCleanup=onCleanup(@() fclose(file));
fprintf(file,'%s\n',jsonencode(report,'PrettyPrint',true));
figureHandle=figure('Color','white','Name','Airbrake first-approach validation');
% Ignition to ignition + 35 s: boost, coast, apogee and the stop latch.
plotWindow=Rocket.IgnitionTime+[0 35];
tiledlayout(figureHandle,3,1,'TileSpacing','compact');
nexttile;
for k=1:numel(flight), plot(flight{k}.Time,flight{k}.Height); hold on; end
yline(3000,'--'); yline(2900,':'); grid on; xlim(plotWindow); ylabel('Height AGL (m)');
legend('Disabled','3000 m target','2900 m target','Location','best');
nexttile;
deploymentLines=gobjects(1,numel(flight)-1);
for k=2:numel(flight)
    deploymentLines(k-1)=plot(flight{k}.Time,flight{k}.Control(:,11));
    hold on;
end
commandLine=stairs(flight{2}.Time,flight{2}.Control(:,10),'k--');
grid on; xlim(plotWindow); ylim([0 1.05]); ylabel('Airbrake level');
legend([deploymentLines commandLine], ...
    '3000 m physical deployment','2900 m physical deployment', ...
    '3000 m actuator target','Location','best');
nexttile;
plot(flight{2}.Time,flight{2}.Control(:,2)); hold on;
yline(-Airbrake.StopDownSpeed,':');
grid on; xlim(plotWindow); ylabel('Estimated upward speed (m/s)'); xlabel('Simulation time (s)');
figureAxes=findall(figureHandle,'Type','axes');
for axisIndex=1:numel(figureAxes), figureAxes(axisIndex).Toolbar.Visible='off'; end
exportgraphics(figureHandle,fullfile(outputDirectory,'airbrake-checkup.png'),'Resolution',160);
end

function restoreBaseSelectors(names,present,previous)
% Put back the base-workspace selectors that this check replaced.
for n=1:numel(names)
    if present(n), assignin('base',names{n},previous{n});
    else, evalin('base',['clear ' names{n}]); end
end
end
