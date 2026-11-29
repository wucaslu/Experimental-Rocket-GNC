function report = checkRocketAirbrake(outputDirectory)
%CHECKROCKETAIRBRAKE Independent Navigation/IMU airbrake checks.
% Checks observed boost/coast flight gates, upward/downward velocity limits,
% invalid-feedback inhibition, quaternion/bias handling, quantized guidance,
% continuous actuator rates, always-active nominal Cd and the coast forecast
% against a vacuum energy oracle. Does not open or modify a Simulink model.
if nargin<1, outputDirectory=''; end
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath));
addpath(fullfile(navigationDirectory,'functions','aux_Rocket'));
addpath(fullfile(navigationDirectory,'functions','aux_math'));
[CdLookup,Airbrake]=loadSettings(navigationDirectory);
Airbrake.MaxUpVelocity=200;
Airbrake.StopDownSpeed=5;
Airbrake.MaxLevelRate=0.5;
Airbrake.CommandStep=0.1;
Airbrake.BoostSpecificForceUp=30;
Airbrake.CoastSpecificForceUp=-3;
names={'observedBoostAndCoast','upwardVelocityBoundary', ...
    'downwardVelocityStopLatch','globalEnableAndInvalidFeedback', ...
    'quaternionAndBiasCorrection','quantizedGuidanceTargets', ...
    'boundedRateAndPhysicalRetraction','alwaysActiveNominalCdTable', ...
    'coastPredictorAndVacuumOracle','enableTransitionForecastReset', ...
    'deterministicIsolatedState'};
checks={@() checkBoostAndCoast(CdLookup,Airbrake), ...
    @() checkUpwardBoundary(CdLookup,Airbrake), ...
    @() checkStopLatch(CdLookup,Airbrake), ...
    @() checkEnables(CdLookup,Airbrake), ...
    @() checkFrame(CdLookup,Airbrake), ...
    @() checkCommands(CdLookup,Airbrake), ...
    @() checkActuator(CdLookup,Airbrake), ...
    @() checkNominalTable(CdLookup,Airbrake), ...
    @() checkPredictor(CdLookup,Airbrake), ...
    @() checkEnableTransition(CdLookup,Airbrake), ...
    @() checkExplicitState(CdLookup,Airbrake,navigationDirectory)};
results=repmat(struct('Name','','Passed',false,'ElapsedSeconds',0, ...
    'Metrics',struct(),'Message',''),numel(checks),1);
for k=1:numel(checks)
    results(k).Name=names{k}; started=tic;
    try
        results(k).Metrics=checks{k}(); results(k).Passed=true;
        fprintf('PASS %s\n',names{k});
    catch exception
        results(k).Message=exception.message;
        fprintf('FAIL %s: %s\n',names{k},exception.message);
    end
    results(k).ElapsedSeconds=toc(started);
end
report=struct('Passed',all([results.Passed]), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'CommandStep',Airbrake.CommandStep,'Checks',results);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    filename=fullfile(outputDirectory,'rocket-airbrake-checks.json');
    file=fopen(filename,'w');
    assert(file>=0,'AirbrakeCheck:ReportFile','Cannot write %s.',filename);
    fileCleanup=onCleanup(@() fclose(file));
    fprintf(file,'%s\n',jsonencode(report,PrettyPrint=true));
end
assert(report.Passed,'AirbrakeCheck:Failed','Airbrake checks failed: %s.', ...
    strjoin({results(~[results.Passed]).Name},', '));
end

function [C,A]=loadSettings(directory)
C=struct(); CdLookup=struct(); Airbrake=struct();
RocketCdLookupSource='scenario'; % Preserve the independent legacy velocity-grid oracle.
run(fullfile(directory,'settings','rocketCdLookupSettings.m'));
run(fullfile(directory,'settings','airbrakeSettings.m'));
C=CdLookup; A=Airbrake;
end

function [level,lookup,state,info]=command(h,v,fUp,enabled,state,C,A,target)
if nargin<8, target=A.TargetApogeeAGL; end
position=[12;-7;A.LaunchAltitudeMSL+h]; velocity=[8;-3;v];
[level,lookup,state,info]=rocketAirbrakeControl(position,velocity,[0;0;0;1], ...
    [0;0;-fUp],zeros(3,1),enabled,target,state,C,A);
assert(isfinite(level) && level>=0 && level<=1 && numel(state)==10 && ...
    all(isfinite(state)) && numel(info)==12 && all(isfinite(info)), ...
    'AirbrakeCheck:OutputShape','Nonfinite or invalid controller outputs.');
assert(lookup && info(12)==1,'AirbrakeCheck:ContinuousLookup', ...
    'The Cd table must remain active regardless of the guidance gate.');
assert(abs(info(1)-h)<1e-10 && info(2)==v,'AirbrakeCheck:Frame', ...
    'Absolute MSL NEU feedback was not converted to AGL/Up.');
targets=[info(10);state(8)];
assert(all(targets>=0 & targets<=1) && ...
    all(abs(targets/A.CommandStep-round(targets/A.CommandStep))<1e-10) && ...
    abs(info(10)-state(8))<1e-12,'AirbrakeCheck:CommandGrid', ...
    'Actuator target must be bounded and on the allowed command grid.');
end

function state=coastState()
state=zeros(8,1); state(2:4)=1;
end

function metrics=checkBoostAndCoast(C,A)
[~,~,state,info]=command(0,10,100,1,zeros(8,1),C,A);
assert(all(state(2:5)==0) && info(6)==0,'AirbrakeCheck:Pad', ...
    'Specific-force or velocity noise armed the controller at pad height.');
[~,~,state,info]=command(1000,150,-10,1,zeros(8,1),C,A);
assert(state(2)==1 && state(3)==0 && state(4)==0 && info(6)==0, ...
    'AirbrakeCheck:UnobservedBoost','Coast was accepted without observed boost.');
[~,~,state,~]=command(1000,150,29.99,1,state,C,A);
assert(state(3)==0,'AirbrakeCheck:BoostBoundary','Boost latched below its threshold.');
[~,~,state,info]=command(1000,150,30,1,state,C,A);
assert(state(3)==1 && state(4)==0 && info(6)==0,'AirbrakeCheck:Powered', ...
    'Observed boost did not latch or permitted powered deployment.');
[~,~,state,info]=command(1000,150,-2.99,1,state,C,A);
assert(state(4)==0 && info(6)==0,'AirbrakeCheck:CoastBoundary', ...
    'Coast was accepted above the drag threshold.');
[~,~,slow,~]=command(1000,4.99,-3,1,state,C,A);
assert(slow(4)==0,'AirbrakeCheck:CoastAscent','Coast latched below the ascent speed.');
[~,~,state,info]=command(1000,150,-3,1,state,C,A);
assert(state(4)==1 && info(3)==1 && info(6)==1, ...
    'AirbrakeCheck:Coast','Observed drag-dominated ascent did not permit guidance.');
[~,~,state,info]=command(1000,150,40,1,state,C,A);
assert(state(4)==1 && info(6)==1,'AirbrakeCheck:CoastMemory', ...
    'The explicit coast latch was lost on force rebound.');
metrics=struct('PadUnarmed',true,'BoostRequired',true, ...
    'BoostThresholdMps2',A.BoostSpecificForceUp,'CoastThresholdMps2',A.CoastSpecificForceUp);
end

function metrics=checkUpwardBoundary(C,A)
speeds=[200.01;200;199.99]; gates=false(size(speeds));
for k=1:numel(speeds)
    [u,on,~,info]=command(2000,speeds(k),-10,1,coastState(),C,A,100);
    gates(k)=info(6)~=0;
    assert(on && (k==3 || u==0),'AirbrakeCheck:HighSpeed', ...
        'Actuator deployed at or above the upward-speed threshold.');
end
assert(isequal(gates,[false;false;true]),'AirbrakeCheck:SpeedBoundary', ...
    'Upward-velocity gate must use a strict less-than comparison.');
metrics=struct('UpwardSpeedsMps',speeds,'GateEnabled',gates);
end

function metrics=checkStopLatch(C,A)
state=coastState();
[~,on,state,info]=command(3000,-4.99,0,1,state,C,A);
assert(on && state(5)==0 && info(6)==1,'AirbrakeCheck:PrematureStop', ...
    'Control stopped before the downward-velocity threshold.');
[~,~,state,info]=command(3000,-5,0,1,state,C,A);
assert(state(5)==1 && info(5)==1 && info(6)==0 && info(10)==0, ...
    'AirbrakeCheck:StopBoundary','Control did not stop at exactly 5 m/s downward.');
for v=[-10 0 100 199]
    [~,~,state,info]=command(3000,v,-10,1,state,C,A);
    assert(state(5)==1 && info(6)==0 && info(10)==0, ...
        'AirbrakeCheck:Restart','Velocity rebound restarted stopped guidance.');
end
[~,~,state,~]=command(0,-10,-10,1,zeros(8,1),C,A);
assert(state(5)==0,'AirbrakeCheck:PadStop','Pad velocity noise latched flight stop.');
metrics=struct('StopDownSpeedMps',A.StopDownSpeed,'StopLatchedAtBoundary',true, ...
    'VelocityReboundCannotRestart',true);
end

function metrics=checkEnables(C,A)
[u,on,~,info]=command(3200,100,-10,0,coastState(),C,A);
assert(u==0 && on && info(6)==0 && info(10)==0,'AirbrakeCheck:GlobalDisable', ...
    'Global disable failed to inhibit guidance.');
[~,~,observed,~]=command(1000,100,40,0,zeros(8,1),C,A);
[~,~,observed,info]=command(1200,100,-10,0,observed,C,A);
assert(all(observed(2:4)==1) && info(6)==0,'AirbrakeCheck:DisabledMemory', ...
    'The global switch should inhibit permission while flight observation continues.');
[u,~,~,info]=command(2000,50,-10,1,coastState(),C,A,5000);
assert(u==0 && info(10)==0,'AirbrakeCheck:HighTarget', ...
    'Airbrakes deployed when the unbraked apogee is below target.');
p=[0;0;A.LaunchAltitudeMSL+2000]; v=[0;0;100];
state=coastState(); state(1)=0.5;
invalidCases={{zeros(4,1),[0;0;10],zeros(3,1),1}, ...
    {[0;0;0;1],[NaN;0;10],zeros(3,1),1}, ...
    {[0;0;0;1],[0;0;10],[NaN;0;0],1}, ...
    {[0;0;0;1],[0;0;10],zeros(3,1),NaN}};
for k=1:numel(invalidCases)
    input=invalidCases{k};
    [level,on,next,info]=rocketAirbrakeControl(p,v,input{1},input{2}, ...
        input{3},input{4},A.TargetApogeeAGL,state,C,A);
    assert(on && info(6)==0 && info(10)==0 && level<state(1) && ...
        isequal(next(2:5),state(2:5)), 'AirbrakeCheck:InvalidFeedback', ...
        'Invalid feedback enabled guidance, advanced flags or prevented retraction.');
end
metrics=struct('GlobalDisableClosesGate',true,'DisabledFlightMemoryObserved',true, ...
    'HighTargetRetracts',true,'InvalidCasesInhibited',numel(invalidCases));
end

function metrics=checkFrame(C,A)
q=[sin(pi/8);0;0;cos(pi/8)]; bias=[0.2;-0.3;0.4];
forceBody=quatToDcm(q)'*[0;0;-40];
[~,~,state,info]=rocketAirbrakeControl([0;0;A.LaunchAltitudeMSL+1000], ...
    [0;0;100],3*q,forceBody+bias,bias,1,A.TargetApogeeAGL,zeros(8,1),C,A);
assert(state(2)==1 && state(3)==1 && state(4)==0 && info(6)==0, ...
    'AirbrakeCheck:QuaternionBias','Body force, estimated bias or normalized attitude was misinterpreted.');
forceBody=quatToDcm(q)'*[0;0;10];
[~,~,state,info]=rocketAirbrakeControl([0;0;A.LaunchAltitudeMSL+1000], ...
    [0;0;100],-q,forceBody+bias,bias,1,A.TargetApogeeAGL,state,C,A);
assert(state(4)==1 && info(6)==1,'AirbrakeCheck:UpSign', ...
    'NED Down specific force was not converted to upward coast force.');
metrics=struct('BiasSubtractedBeforeProjection',true,'ScaledQuaternionNormalized',true, ...
    'QuaternionSignInvariant',true,'NedToUpForceSignCorrect',true);
end

function metrics=checkCommands(C,A)
A.ApogeeGain=1/50; A.PredictionEvery=5;
allowed=0:0.1:1;
boundaries=[0.049 0.051 0.149 0.151 0.94 0.96 0.05 0.15 0.95];
expectedBoundary=[0 0.1 0.1 0.2 0.9 1 0.1 0.2 1];
demands=[allowed -1 2 boundaries]; expected=[allowed 0 1 expectedBoundary];
[forecast,valid]=rocketAirbrakePredictApogee(2000,100,C,A); assert(valid);
actual=zeros(size(demands));
for k=1:numel(demands)
    target=forecast-demands(k)/A.ApogeeGain;
    [level,~,state,info]=command(2000,100,-10,1,coastState(),C,A,target);
    actual(k)=info(10);
    assert(abs(actual(k)-expected(k))<1e-12 && ...
        level<=A.MaxLevelRate*A.Ts+1e-12,'AirbrakeCheck:QuantizedDemand', ...
        'Forecast error failed clipping/quantization or bypassed the physical rate limit.');
    previous=state;
    [level,~,state,held]=command(2100,80,-10,1,state,C,A,target);
    assert(held(7)==forecast && state(7)==forecast && ...
        abs(held(10)-expected(k))<1e-12 && state(6)==previous(6)-1 && ...
        abs(level-previous(1))<=A.MaxLevelRate*A.Ts+1e-12, ...
        'AirbrakeCheck:HeldCommand','Held forecast/command changed or bypassed the actuator rate.');
end
metrics=struct('CommandStep',A.CommandStep,'AllowedTargets',allowed, ...
    'RawProportionalDemand',demands,'QuantizedTargets',actual,'HeldForecastAndTarget',true);
end

function metrics=checkActuator(C,A)
state=coastState(); increment=A.MaxLevelRate*A.Ts;
levels=zeros(ceil(1/increment)+2,1); previous=0;
for k=1:numel(levels)
    [levels(k),on,state,info]=command(2000,100,-10,1,state,C,A,100);
    assert(on && info(10)==1 && abs(levels(k)-previous)<=increment+1e-12, ...
        'AirbrakeCheck:OpeningRate','Deployment exceeded its bounded rate.');
    previous=levels(k);
end
assert(abs(levels(1)-0.01)<1e-12 && abs(levels(end)-1)<1e-12, ...
    'AirbrakeCheck:PhysicalDeployment','Continuous physical motion failed to reach full deployment.');
retraction=levels;
for k=1:numel(retraction)
    [retraction(k),on,state,info]=command(2000,100,-10,0,state,C,A,100);
    assert(on && info(6)==0 && info(10)==0 && ...
        abs(retraction(k)-previous)<=increment+1e-12,'AirbrakeCheck:ClosingRate', ...
        'Disabled guidance failed to keep lookup active or retract at a bounded rate.');
    previous=retraction(k);
end
assert(retraction(end)==0,'AirbrakeCheck:FullyRetracted','Actuator did not return to zero.');
metrics=struct('MaximumLevelRatePerSecond',max(abs(diff([0;levels;retraction])))/A.Ts, ...
    'FirstPhysicalDeployment',levels(1),'FullDeployment',levels(end), ...
    'FinalDeployment',retraction(end),'LookupActiveDuringRetraction',true);
end

function metrics=checkNominalTable(C,A)
speeds=[0;50;200;400;800]; actual=zeros(size(speeds)); expected=actual;
for k=1:numel(speeds)
    [level,on,~,info]=command(2000,100,-10,0,coastState(),C,A);
    assert(level==0 && on && info(6)==0 && info(10)==0);
    actual(k)=rocketPlantCdLookup(speeds(k),level,C);
    speed=min(C.VelocityBreakpoints(end),max(C.VelocityBreakpoints(1),speeds(k)));
    expected(k)=interp1(C.VelocityBreakpoints,C.Table(:,1),speed,'linear');
end
assert(max(abs(actual-expected))<1e-12,'AirbrakeCheck:NominalColumn', ...
    'Disabled guidance does not select the nominal level-zero Cd column.');
metrics=struct('QuerySpeedsMps',speeds,'NominalCd',actual, ...
    'MaximumNominalColumnError',max(abs(actual-expected)));
end

function metrics=checkPredictor(C,A)
h=2000; v=100;
[predicted,valid]=rocketAirbrakePredictApogee(h,v,C,A);
assert(valid && isfinite(predicted) && predicted>h);
for velocity=[0 -1 -5 -100]
    [height,valid]=rocketAirbrakePredictApogee(h,velocity,C,A);
    assert(valid && height==h,'AirbrakeCheck:DescendingPredictor', ...
        'Zero/downward velocity should return current height.');
end
vacuum=A; vacuum.ReferenceArea=0;
[vacuumPeak,valid]=rocketAirbrakePredictApogee(h,v,C,vacuum);
radius=6371000; mu=9.80665*radius^2;
r0=radius+A.LaunchAltitudeMSL+h;
expectedPeak=1/(1/r0-v^2/(2*mu))-radius-A.LaunchAltitudeMSL;
error=abs(vacuumPeak-expectedPeak);
assert(valid && error<0.05 && predicted<vacuumPeak,'AirbrakeCheck:VacuumOracle', ...
    'Coast prediction disagrees with vacuum energy or drag increases apogee.');
short=A; short.PredictionMaxSteps=1;
[~,valid]=rocketAirbrakePredictApogee(h,v,C,short); assert(~valid);
[~,valid]=rocketAirbrakePredictApogee(-1,v,C,A); assert(~valid);
metrics=struct('UnbrakedPredictedAGLM',predicted,'VacuumPredictedAGLM',vacuumPeak, ...
    'VacuumEnergyOracleAGLM',expectedPeak,'VacuumOracleErrorM',error);
end

function metrics=checkEnableTransition(C,A)
A.PredictionEvery=5;
[~,~,state,~]=command(2000,100,-10,1,coastState(),C,A,2000);
assert(state(6)>0 && state(8)>0);
[~,~,state,~]=command(2100,80,-10,1,state,C,A,2000);
heldForecast=state(7); previousLevel=state(1);
[level,on,state,info]=command(2200,70,-10,0,state,C,A,2000);
assert(on && info(6)==0 && info(10)==0 && state(6)==0 && state(8)==0 && ...
    state(7)==heldForecast && level<previousLevel && ...
    abs(level-previousLevel)<=A.MaxLevelRate*A.Ts+1e-12, ...
    'AirbrakeCheck:DisableTransition', ...
    'Disable failed to zero command/cadence, retain forecast or retract continuously.');
[~,~,state,~]=command(2200,70,-10,0,state,C,A,2000);
assert(state(6)==0 && state(7)==heldForecast && state(8)==0);
[freshForecast,valid]=rocketAirbrakePredictApogee(2200,70,C,A);
assert(valid && abs(freshForecast-heldForecast)>1e-3);
previousLevel=state(1);
[level,on,state,info]=command(2200,70,-10,1,state,C,A,2000);
assert(on && info(6)==1 && abs(state(7)-freshForecast)<1e-12 && ...
    state(6)==A.PredictionEvery-1 && ...
    abs(level-previousLevel)<=A.MaxLevelRate*A.Ts+1e-12, ...
    'AirbrakeCheck:ReenableForecast', ...
    'Re-enable used a stale forecast/cadence or bypassed the actuator rate limit.');
metrics=struct('DisabledCommandAndCounterZero',true, ...
    'DisabledForecastRetained',true,'ContinuousRetraction',true, ...
    'FirstReenabledSampleForecastFresh',true);
end

function metrics=checkExplicitState(C,A,directory)
state=coastState();
[u1,on1,s1,info1]=command(3200,100,-10,1,state,C,A);
command(0,-10,100,0,zeros(8,1),C,A);
[u2,on2,s2,info2]=command(3200,100,-10,1,state,C,A);
assert(isequal([u1;on1;s1;info1],[u2;on2;s2;info2]), ...
    'AirbrakeCheck:HiddenState','Controller depends on hidden call history.');
sources={'rocketAirbrakeControl.m','rocketAirbrakePredictApogee.m'};
for k=1:numel(sources)
    source=fileread(fullfile(directory,'functions','aux_Rocket',sources{k}));
    assert(isempty(regexp(source,'(?m)^\s*persistent\b','once')) && ...
        isempty(regexp(source,'\b(Rocket|Weather)\.','once')) && ...
        ~contains(source,'rocketWeatherConditions') && ~contains(source,'requestedLevel') && ...
        ~contains(source,'requestedEnable'),'AirbrakeCheck:Isolation', ...
        '%s retains hidden state, truth weather/vehicle access or external manual signals.',sources{k});
end
metrics=struct('RepeatedCallExactlyEqual',true,'PersistentDeclarationsAbsent',true, ...
    'TruthParameterAccessAbsent',true,'ExplicitStateWidth',numel(s1));
end
