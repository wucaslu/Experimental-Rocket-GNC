function report = checkRocketPyAirbrake(outputDirectory)
%CHECKROCKETPYAIRBRAKE Verify constrained RocketPy guidance (mode 2).
% Input: optional outputDirectory for the JSON result file.
% Output: report containing ten independent controller/actuator checks.
% Pure numeric checks; no Simulink changes or sensor truth are needed.
if nargin<1, outputDirectory=''; end
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath)); %#ok<NASGU>
addpath(fullfile(navigationDirectory,'functions','aux_Rocket'));
addpath(fullfile(navigationDirectory,'functions','aux_math'));
[C,A]=configuration();
names={'deploymentAltitudeAndSpeedBoundaries','observedBoostAndCoast', ...
    'continuousAccumulatorAvoidsQuantizationFreeze','globalTenHzCadence', ...
    'previousControllerSampleVelocity','physicalActuatorSlewAndRetraction', ...
    'descentStopLatch','invalidFeedbackInhibitsGuidance', ...
    'legacyApogeeAndStateMigration','explicitStateIsolation'};
checks={@() boundaries(C,A),@() boostCoast(C,A),@() accumulation(C,A), ...
    @() cadence(C,A),@() previousVelocity(C,A),@() actuator(C,A), ...
    @() descent(C,A),@() invalidFeedback(C,A),@() legacy(C,A), ...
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
    'Guidance','Constrained mode 2: previous controller-sample upward velocity', ...
    'CommandStep',A.CommandStep,'Checks',results);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    file=fopen(fullfile(outputDirectory,'rocketpy-airbrake-controller-checks.json'),'w');
    assert(file>=0,'RocketPyAirbrakeCheck:ReportFile','Cannot create result file.');
    fileCleanup=onCleanup(@() fclose(file)); %#ok<NASGU>
    fprintf(file,'%s\n',jsonencode(report,PrettyPrint=true));
end
assert(report.Passed,'RocketPyAirbrakeCheck:Failed','Controller checks failed: %s.', ...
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
    'ControlLawMode',2,'ControllerPeriod',0.1, ...
    'DeploymentAltitudeAGL',1500,'DeploymentRate',0.2);
end

function state=coastState()
state=zeros(10,1); state(2:4)=1;
end

function [u,state,info]=call(h,v,fUp,enabled,state,C,A)
[u,on,state,info]=rocketAirbrakeControl([0;0;A.LaunchAltitudeMSL+h], ...
    [0;0;v],[0;0;0;1],[0;0;-fUp],zeros(3,1), ...
    enabled,A.TargetApogeeAGL,state,C,A);
assert(on && info(12)==1 && numel(state)==10 && numel(info)==12 && ...
    all(isfinite([u;state;info])),'RocketPyAirbrakeCheck:Output','Invalid outputs.');
assert(info(10)>=0 && info(10)<=1 && ...
    abs(info(10)/A.CommandStep-round(info(10)/A.CommandStep))<1e-10, ...
    'RocketPyAirbrakeCheck:Grid','Command is outside 0:0.1:1.');
end

function metrics=boundaries(C,A)
queries=[1499.99 100;1500 100;1500 200;1500 199.99;1500 -4.99;1500 -5];
expected=[0;1;0;1;1;0]; gates=zeros(6,1);
for k=1:6
    [~,~,info]=call(queries(k,1),queries(k,2),-10,1,coastState(),C,A);
    gates(k)=info(6);
end
assert(isequal(gates,expected),'RocketPyAirbrakeCheck:Boundaries','Flight gate boundaries differ.');
metrics=struct('QueriesHeightAndUpSpeed',queries,'ExpectedGates',expected);
end

function metrics=boostCoast(C,A)
[~,state,info]=call(1500,100,-10,1,zeros(10,1),C,A);
assert(state(2)==1 && state(3)==0 && state(4)==0 && info(6)==0);
[~,state,info]=call(1500,100,30,1,state,C,A);
assert(state(3)==1 && state(4)==0 && info(6)==0);
[~,state,info]=call(1500,100,-3,1,state,C,A);
assert(state(4)==1 && info(6)==1);
metrics=struct('ObservedBoostRequired',true,'ImuCoastPermission',true);
end

function metrics=accumulation(C,A)
state=coastState(); raw=zeros(251,1); commands=raw;
for k=1:numel(raw)
    [~,state,info]=call(2000,100,-10,1,state,C,A);
    raw(k)=state(9); commands(k)=info(10);
end
assert(abs(raw(1)-0.02)<1e-12 && all(abs(raw(1:5)-0.02)<1e-12));
assert(abs(raw(6)-0.04)<1e-12 && commands(6)==0);
assert(abs(raw(11)-0.06)<1e-12 && abs(commands(11)-0.1)<1e-12, ...
    'RocketPyAirbrakeCheck:Freeze','Sub-command increments rounded away.');
assert(raw(end)==1 && commands(end)==1 && all(diff(raw)>=-1e-12));
assert(max(diff(raw))<=A.DeploymentRate*A.ControllerPeriod+1e-12);
metrics=struct('FirstRawIncrement',raw(1),'FirstNonzeroCommandSample', ...
    find(commands>0,1),'FinalContinuousRequest',raw(end));
end

function metrics=cadence(C,A)
state=coastState(); counters=zeros(12,1); previous=0;
for k=1:12
    enabled=k>=5;
    [~,state,info]=call(2000,40+k,-10,enabled,state,C,A);
    counters(k)=state(6);
    if k==1 || mod(k-1,5)==0
        assert(state(10)==40+k);
    else
        assert(state(10)==previous);
    end
    if k==5, assert(info(6)==1 && state(9)==0 && state(8)==0); end
    if k==6, assert(abs(state(9)-0.02)<1e-12); end
    previous=state(10);
end
assert(isequal(counters,mod((1:12)',5)), ...
    'RocketPyAirbrakeCheck:Cadence','Disabled guidance reset the global sample phase.');
metrics=struct('GlobalCounters',counters,'DisabledSamplesKeepCadence',true);
end

function metrics=previousVelocity(C,A)
state=coastState(); state(9)=0.5; state(10)=1;
[~,state,~]=call(2000,0.05,-10,1,state,C,A);
assert(abs(state(9)-0.515)<1e-12 && state(10)==0.05, ...
    'RocketPyAirbrakeCheck:PreviousVelocity','Previous sample was overwritten before evaluating the law.');
held=state(9); remembered=state(10);
[~,state,~]=call(2000,100,-10,1,state,C,A);
assert(state(9)==held && state(10)==remembered);
zeroPrevious=coastState(); zeroPrevious(9)=0.5;
[~,next,~]=call(2000,-1,-10,1,zeroPrevious,C,A);
assert(abs(next(9)-0.48)<1e-12);
nonzeroPrevious=zeroPrevious; nonzeroPrevious(10)=10;
[~,next,~]=call(2000,-1,-10,1,nonzeroPrevious,C,A);
assert(abs(next(9)-0.52)<1e-12);
metrics=struct('UnsaturatedFormulaRequest',0.515,'ControllerSampleMemoryHeld',true);
end

function metrics=actuator(C,A)
state=coastState(); previous=0; positions=zeros(550,1);
for k=1:numel(positions)
    [positions(k),state,~]=call(2000,100,-10,double(k<=275),state,C,A);
    assert(abs(positions(k)-previous)<=0.2*0.02+1e-12);
    previous=positions(k);
end
assert(max(positions)==1 && positions(end)==0);
metrics=struct('MaximumPhysicalRatePerSecond', ...
    max(abs(diff([0;positions])))/A.Ts,'RetractedAtEnd',true);
end

function metrics=descent(C,A)
state=coastState(); state(1)=0.5; state(8)=0.5; state(9)=0.5;
[u,state,info]=call(2000,-5,-10,1,state,C,A);
assert(state(5)==1 && info(6)==0 && state(8)==0 && state(9)==0 && u<0.5);
for v=[-20 0 100]
    [~,state,info]=call(2000,v,-10,1,state,C,A);
    assert(state(5)==1 && info(6)==0 && state(8)==0);
end
metrics=struct('StopUpVelocity',-5,'VelocityReboundCannotRestart',true);
end

function metrics=invalidFeedback(C,A)
state=coastState(); state(1)=0.5; state(8)=0.5; state(9)=0.5;
[u,on,next,info]=rocketAirbrakeControl([0;0;3400],[0;0;100], ...
    zeros(4,1),[0;0;10],zeros(3,1),1,3000,state,C,A);
assert(on && info(6)==0 && next(8)==0 && next(9)==0 && u<state(1) && ...
    isequal(next(2:5),state(2:5)));
assert(next(10)==100 && next(6)==1); % Valid velocity still updates at global sample.
state(10)=42;
[u,on,next,info]=rocketAirbrakeControl([0;0;3400],[0;0;NaN], ...
    [0;0;0;1],[0;0;10],zeros(3,1),1,3000,state,C,A);
assert(on && info(6)==0 && all(isfinite([u;next])) && next(10)==42);
metrics=struct('InvalidAttitudeClosesGate',true,'InvalidVelocityMemoryHeld',true);
end

function metrics=legacy(C,A)
A.ControlLawMode=0; A.MaxLevelRate=0.5;
oldState=zeros(8,1); oldState(2:4)=1;
[~,next,~]=call(2000,100,-10,1,oldState,C,A);
assert(numel(next)==10 && next(6)==4 && next(8)>=0);
forecast=next(7);
[~,next,~]=call(2100,80,-10,1,next,C,A);
assert(next(6)==3 && next(7)==forecast);
[~,next,info]=call(2200,70,-10,0,next,C,A);
assert(next(6)==0 && next(7)==forecast && next(8)==0 && info(6)==0);
[~,next,~]=call(2200,70,-10,1,next,C,A);
assert(next(6)==4 && abs(next(7)-forecast)>1e-3);
metrics=struct('EightStateInputAccepted',true,'LegacyCounterAndDisablePreserved',true);
end

function metrics=isolation(C,A,directory)
state=coastState();
[u1,s1,i1]=call(2000,100,-10,1,state,C,A);
call(0,-10,100,0,zeros(10,1),C,A);
[u2,s2,i2]=call(2000,100,-10,1,state,C,A);
assert(isequal([u1;s1;i1],[u2;s2;i2]));
source=fileread(fullfile(directory,'functions','aux_Rocket','rocketAirbrakeControl.m'));
assert(isempty(regexp(source,'(?m)^\s*persistent\b','once')) && ...
    isempty(regexp(source,'\b(Rocket|Weather)\.','once')));
metrics=struct('RepeatedCallsEqual',true,'NoPersistentVariables',true, ...
    'NoTruthOrWeatherParameterAccess',true);
end
