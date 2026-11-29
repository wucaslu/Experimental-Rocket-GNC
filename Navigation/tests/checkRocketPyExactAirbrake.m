function report = checkRocketPyExactAirbrake(outputDirectory)
%CHECKROCKETPYEXACTAIRBRAKE Verify exact intended RocketPy deployment logic.
% Input: optional outputDirectory for a JSON result file.
% Output: report with independent numeric checks for continuous, sampled
% deployment driven solely by Navigation and IMU feedback. These checks do
% not open or modify Simulink, Sensors or Navigation blocks.
if nargin<1, outputDirectory=''; end
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath)); %#ok<NASGU>
addpath(fullfile(navigationDirectory,'functions','aux_Rocket'));
addpath(fullfile(navigationDirectory,'functions','aux_math'));
[C,A]=configuration();
names={'continuousDeploymentWithoutSecondSlew','independentSampledLawOracle', ...
    'unsaturatedVelocityLawAndPreviousSample','above200MpsPermission', ...
    'descentContinuesWithoutStopLatch','scheduledAltitudeRetraction', ...
    'globalTenHzCadence','observedBoostAndImuCoast', ...
    'globalDisableAndInvalidFeedback','deploymentBoundsAndTargetIndependence', ...
    'alternateControllerPeriod','legacyModesRetained','explicitStateIsolation'};
checks={@() continuous(C,A),@() sampledOracle(C,A),@() unsaturated(C,A), ...
    @() highSpeed(C,A),@() descent(C,A),@() altitude(C,A), ...
    @() cadence(C,A),@() boostCoast(C,A),@() inhibition(C,A), ...
    @() bounds(C,A),@() alternatePeriod(C,A),@() legacy(C,A), ...
    @() isolation(C,A,navigationDirectory)};
results=repmat(struct('Name','','Passed',false,'Metrics',struct(),'Message',''),numel(checks),1);
for k=1:numel(checks)
    results(k).Name=names{k};
    try
        results(k).Metrics=checks{k}();
        results(k).Passed=true;
        fprintf('PASS %s\n',names{k});
    catch exception
        results(k).Message=exception.message;
        fprintf('FAIL %s: %s\n',names{k},exception.message);
    end
end
report=struct('Passed',all([results.Passed]),'ControllerHz',1/A.ControllerPeriod, ...
    'Guidance','Mode 1: continuous intended RocketPy velocity law using Navigation/IMU', ...
    'Actuator','Direct sampled deployment, no second motion-rate limit','Checks',results);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    file=fopen(fullfile(outputDirectory,'rocketpy-exact-airbrake-checks.json'),'w');
    assert(file>=0,'RocketPyExactAirbrakeCheck:ReportFile','Cannot create result file.');
    fileCleanup=onCleanup(@() fclose(file)); %#ok<NASGU>
    fprintf(file,'%s\n',jsonencode(report,PrettyPrint=true));
end
assert(report.Passed,'RocketPyExactAirbrakeCheck:Failed','Controller checks failed: %s.', ...
    strjoin({results(~[results.Passed]).Name},', '));
end

function [C,A]=configuration()
C=struct('VelocityBreakpoints',[0;400], ...
    'ControlBreakpoints',0:0.1:1,'Table',repmat(0.4+0.5*(0:0.1:1),2,1));
A=struct('TargetApogeeAGL',3000,'Ts',0.02,'LaunchAltitudeMSL',1400, ...
    'DryMass',16.241,'ReferenceArea',pi*0.0635^2, ...
    'BoostSpecificForceUp',30,'CoastSpecificForceUp',-3, ...
    'MaxUpVelocity',200,'StopDownSpeed',5,'ArmHeightAGL',20,'ArmUpVelocity',5, ...
    'ApogeeGain',1/50,'CommandStep',0.1,'MaxLevelRate',0.2, ...
    'PredictionEvery',5,'PredictionStep',0.1,'PredictionMaxSteps',600, ...
    'ControlLawMode',1,'ControllerPeriod',0.1, ...
    'DeploymentAltitudeAGL',1500,'DeploymentRate',0.2);
end

function state=coastState(level)
if nargin<1, level=0; end
state=zeros(10,1); state(2:4)=1; state([1 8 9])=level;
end

function [u,state,info]=call(h,v,fUp,enabled,state,C,A,target)
if nargin<8, target=A.TargetApogeeAGL; end
[u,on,state,info]=rocketAirbrakeControl([0;0;A.LaunchAltitudeMSL+h], ...
    [0;0;v],[0;0;0;1],[0;0;-fUp],zeros(3,1), ...
    enabled,target,state,C,A);
assert(on && info(12)==1 && numel(state)==10 && numel(info)==12 && ...
    all(isfinite([u;state;info])),'RocketPyExactAirbrakeCheck:Output','Invalid outputs.');
assert(u>=0 && u<=1 && state(8)>=0 && state(8)<=1);
if A.ControlLawMode==1
    assert(u==state(8) && u==state(9) && u==info(10) && u==info(11), ...
        'RocketPyExactAirbrakeCheck:DirectActuator','Physical position differs from commanded deployment.');
end
end

function metrics=continuous(C,A)
state=coastState(); deployment=zeros(251,1);
for k=1:numel(deployment)
    [deployment(k),state,~]=call(2000,100,-10,1,state,C,A);
end
assert(abs(deployment(1)-0.02)<1e-12 && all(abs(deployment(1:5)-0.02)<1e-12));
assert(abs(deployment(6)-0.04)<1e-12 && abs(deployment(11)-0.06)<1e-12);
assert(deployment(end)==1 && max(diff(deployment))<=0.02+1e-12);
assert(abs(deployment(1)/A.CommandStep-round(deployment(1)/A.CommandStep))>0.1, ...
    'RocketPyExactAirbrakeCheck:Quantization','Continuous deployment was quantized.');
% MaxLevelRate belongs to the other actuator modes and must not slow mode 1.
A.MaxLevelRate=0;
[u,~,~]=call(2000,100,-10,1,coastState(),C,A);
assert(abs(u-0.02)<1e-12);
metrics=struct('FirstPhysicalDeployment',deployment(1), ...
    'IncrementPerControllerTick',0.02,'PhysicalEqualsCommand',true, ...
    'SeparateActuatorRateIgnored',true);
end

function metrics=sampledOracle(C,A)
% This oracle uses a 10 Hz clock and current physical position directly,
% rather than the implementation's ten-element state or internal branches.
count=301; state=coastState(); oracleLevel=0; previousUp=0;
maximumError=0;
for k=1:count
    h=2000; v=240-1.4*(k-1); enabled=1;
    if k>=41 && k<=44, enabled=0; end
    if k>=77 && k<=82, h=1499; end
    if k>=241, h=1500; end
    tick=mod(k-1,round(A.ControllerPeriod/A.Ts))==0;
    if ~enabled
        oracleLevel=0;
    elseif tick
        if h<1500
            oracleLevel=0;
        else
            raw=oracleLevel+0.1*v+0.01*previousUp^2;
            bounded=max(oracleLevel-0.02,min(oracleLevel+0.02,raw));
            oracleLevel=max(0,min(1,bounded));
        end
    end
    if tick, previousUp=v; end
    [u,state,~]=call(h,v,-10,enabled,state,C,A);
    maximumError=max(maximumError,abs(u-oracleLevel));
    assert(abs(u-oracleLevel)<1e-12 && abs(state(10)-previousUp)<1e-12);
end
metrics=struct('Samples',count,'MaximumIndependentOracleError',maximumError);
end

function metrics=unsaturated(C,A)
state=coastState(0.5); state(10)=1;
[u,state,~]=call(2000,0.05,-10,1,state,C,A);
assert(abs(u-0.515)<1e-12 && state(10)==0.05);
remembered=state(10);
[held,state,~]=call(2000,100,-10,1,state,C,A);
assert(held==u && state(10)==remembered);
zeroPrevious=coastState(0.5);
[negative,~,~]=call(2000,-1,-10,1,zeroPrevious,C,A);
nonzeroPrevious=zeroPrevious; nonzeroPrevious(10)=10;
[positive,~,~]=call(2000,-1,-10,1,nonzeroPrevious,C,A);
assert(abs(negative-0.48)<1e-12 && abs(positive-0.52)<1e-12);
metrics=struct('UnsaturatedDeployment',u,'NegativeIncrementDeployment',negative, ...
    'PreviousVelocitySquaredDeployment',positive,'VelocityMemoryHeldBetweenTicks',true);
end

function metrics=highSpeed(C,A)
speeds=[199.99;200;200.01;500]; levels=zeros(size(speeds));
for k=1:numel(speeds)
    [levels(k),~,info]=call(1500,speeds(k),-10,1,coastState(),C,A);
    assert(info(6)==1 && abs(levels(k)-0.02)<1e-12);
end
metrics=struct('UpwardSpeedsMps',speeds,'Deployments',levels,'NoUpwardSpeedGate',true);
end

function metrics=descent(C,A)
state=coastState(0.5); state(5)=1; state(10)=0;
[u,state,info]=call(2000,-5,-10,1,state,C,A);
assert(abs(u-0.48)<1e-12 && info(6)==1 && state(5)==0 && info(5)==0);
state(6)=0; state(10)=10;
[u,state,info]=call(2000,-20,-10,1,state,C,A);
assert(abs(u-0.46)<1e-12 && info(6)==1 && state(5)==0);
state(6)=0; state(10)=100;
[u,~,info]=call(2000,-20,-10,1,state,C,A);
assert(abs(u-0.48)<1e-12 && info(6)==1);
metrics=struct('NoDescentStopLatch',true,'ContinuesAfterApogee',true, ...
    'SquaredPreviousVelocityCanIncreaseDeploymentOnDescent',true);
end

function metrics=altitude(C,A)
state=coastState(0.5); state(6)=1;
[held,state,info]=call(1499.99,-10,-10,1,state,C,A);
assert(held==0.5 && info(6)==1 && state(9)==0.5);
for k=1:3
    [held,state,~]=call(1499.99,-10,-10,1,state,C,A);
    assert(held==0.5);
end
[zero,state,info]=call(1499.99,-10,-10,1,state,C,A);
assert(zero==0 && info(6)==1 && state(8)==0 && state(9)==0);
[atBoundary,~,info]=call(1500,100,-10,1,coastState(),C,A);
assert(abs(atBoundary-0.02)<1e-12 && info(6)==1);
metrics=struct('AltitudeDecisionAtControllerTicksOnly',true, ...
    'BelowThresholdCanRetractInstantly',true,'BoundaryAGLM',1500);
end

function metrics=cadence(C,A)
state=coastState(); counters=zeros(12,1); previousUp=0;
for k=1:numel(counters)
    [u,state,~]=call(2000,40+k,-10,double(k>=5),state,C,A);
    counters(k)=state(6);
    if mod(k-1,5)==0
        assert(state(10)==40+k);
    else
        assert(state(10)==previousUp);
    end
    if k==5, assert(u==0); end
    if k==6, assert(abs(u-0.02)<1e-12); end
    previousUp=state(10);
end
assert(isequal(counters,mod((1:12)',5)));
metrics=struct('GlobalCounters',counters,'DisabledSamplesKeepCadence',true);
end

function metrics=boostCoast(C,A)
[~,state,info]=call(2000,250,-10,1,zeros(10,1),C,A);
assert(state(2)==1 && state(3)==0 && state(4)==0 && info(6)==0);
[~,state,info]=call(2000,250,30,1,state,C,A);
assert(state(3)==1 && state(4)==0 && info(6)==0);
[~,state,info]=call(2000,250,-3,1,state,C,A);
assert(state(4)==1 && info(6)==1);
% An established coast latch is sufficient even without a stored ascent flag.
state=coastState(); state(2)=0;
[~,~,info]=call(2000,-10,-10,1,state,C,A);
assert(info(6)==1);
metrics=struct('ObservedBoostRequired',true,'BurnoutFromImuAndNavigation',true, ...
    'CoastLatchSufficientForGuidance',true);
end

function metrics=inhibition(C,A)
state=coastState(0.5); state(6)=2;
[u,next,info]=call(2000,100,-10,0,state,C,A);
assert(u==0 && next(8)==0 && next(9)==0 && info(6)==0 && next(6)==3);
[u,on,next,info]=rocketAirbrakeControl([0;0;3400],[0;0;100],zeros(4,1), ...
    [0;0;10],zeros(3,1),1,3000,state,C,A);
assert(on && u==0 && info(6)==0 && next(8)==0 && next(9)==0 && next(6)==3);
state(10)=42; state(6)=0;
[u,on,next,info]=rocketAirbrakeControl([0;0;3400],[0;0;NaN],[0;0;0;1], ...
    [0;0;10],zeros(3,1),1,3000,state,C,A);
assert(on && u==0 && info(6)==0 && all(isfinite(next)) && next(10)==42);
metrics=struct('DisableRetractsImmediately',true,'InvalidAttitudeClosesGate',true, ...
    'InvalidVelocityDoesNotPoisonMemory',true);
end

function metrics=bounds(C,A)
state=coastState(0.995);
[full,~,~]=call(2000,100,-10,1,state,C,A);
assert(full==1);
state=coastState(0.005); state(10)=0;
[empty,~,~]=call(2000,-1,-10,1,state,C,A);
assert(empty==0);
state=coastState(0.5); state(10)=1;
[u1,s1,~]=call(2000,0.05,-10,1,state,C,A,100);
[u2,s2,~]=call(2000,0.05,-10,1,state,C,A,10000);
assert(isequal([u1;s1],[u2;s2]));
metrics=struct('MinimumDeployment',empty,'MaximumDeployment',full, ...
    'TargetApogeeIsNotUsedByExampleLaw',true);
end

function metrics=alternatePeriod(C,A)
A.ControllerPeriod=0.2;
state=coastState(); deployment=zeros(11,1);
for k=1:numel(deployment)
    [deployment(k),state,~]=call(2000,100,-10,1,state,C,A);
end
assert(all(abs(deployment(1:10)-0.04)<1e-12) && abs(deployment(11)-0.08)<1e-12);
metrics=struct('ControllerPeriodSeconds',A.ControllerPeriod, ...
    'SampleCountPerControllerTick',10,'Increment',deployment(1));
end

function metrics=legacy(C,A)
A.ControlLawMode=2;
[u,state,info]=call(2000,100,-10,1,coastState(),C,A);
assert(u==0 && abs(state(9)-0.02)<1e-12 && info(10)==0);
[u,~,info]=call(2000,200,-10,1,coastState(),C,A);
assert(u==0 && info(6)==0);
[~,state,info]=call(2000,-5,-10,1,coastState(0.5),C,A);
assert(state(5)==1 && info(6)==0 && info(10)==0);
A.ControlLawMode=0; A.MaxLevelRate=0.5;
oldState=zeros(8,1); oldState(2:4)=1;
[u,state,info]=call(2000,100,-10,1,oldState,C,A,100);
assert(numel(state)==10 && state(6)==4 && info(10)==1 && abs(u-0.01)<1e-12);
metrics=struct('ConstrainedMode2RetainsGateAndQuantization',true, ...
    'TargetApogeeMode0RetainsPredictorAndSlew',true,'EightStateMigrationSupported',true);
end

function metrics=isolation(C,A,directory)
state=coastState(0.5); state(10)=1;
[u1,s1,i1]=call(2000,0.05,-10,1,state,C,A);
call(0,-10,100,0,zeros(10,1),C,A);
[u2,s2,i2]=call(2000,0.05,-10,1,state,C,A);
assert(isequal([u1;s1;i1],[u2;s2;i2]));
source=fileread(fullfile(directory,'functions','aux_Rocket','rocketAirbrakeControl.m'));
assert(isempty(regexp(source,'(?m)^\s*persistent\b','once')) && ...
    isempty(regexp(source,'\b(Rocket|Weather)\.','once')));
metrics=struct('RepeatedCallsEqual',true,'NoPersistentVariables',true, ...
    'NoTruthOrWeatherParameterAccess',true);
end
