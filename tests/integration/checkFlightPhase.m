function report = checkFlightPhase(outputDirectory)
%CHECKFLIGHTPHASE Checks of the onboard flight phase block (review item NAV-34).
% report = checkFlightPhase() extracts the embedded Flight Phase and
% GNC/Control/Flight_enable MATLAB Function code from NavigationRocketPlant into a
% temporary folder and checks:
%   P  the phase logic on synthetic signals: PAD until the Launch Detector
%      latch, BOOST, COAST at the inferred burnout, DESCENT at the downward
%      speed threshold; a latch spike does not advance it; the phase never
%      goes backward; invalid feedback holds every estimate-based latch;
%   E  equivalence with the Flight_enable logic that preceded the block (a
%      reference copy sits at the end of this file): the airbrake permission
%      and info are identical in control modes 0-4 on random flight-like and
%      unstructured signals. Mode 1 after the descent latch is excluded: the
%      old code kept inferring coast there, the phase block does not (it
%      would need a rise to +5 m/s after a descent to -5 m/s);
%   G  the airbrake policy left in Flight_enable (global enable, mode 1 has no
%      descent stop or speed ceiling, mode 2 altitude gate, invalid feedback);
%   W  wiring: the Flight Phase block sees the sources Control used to see
%      plus the Launch Detector state, with the same delays and initial
%      conditions. Control receives the phase flags and Guidance reference;
%   F  one nominal flight (ignition + 40 s, airbrake off): the logged phase
%      is monotone and its transitions follow liftoff, burnout and apogee.
% report = checkFlightPhase(outputDirectory) also writes flight-phase-checks.json.
%
% The model is loaded but never modified or saved; it is closed again if it
% was not loaded before. Base variables that did not exist before are cleared
% on exit. Rows marked INFO are reported but never fail. Runtime: about 1-2 min.

if nargin<1
    outputDirectory = '';
end
navigationDirectory = fileparts(fileparts(fileparts(mfilename('fullpath'))));
modelName = 'NavigationRocketPlant';
modelWasLoaded = bdIsLoaded(modelName);
workFolder = tempname;
mkdir(workFolder);
restore = struct('ModelName',modelName,'ModelWasLoaded',modelWasLoaded, ...
    'PreviousFolder',pwd,'WorkFolder',workFolder, ...
    'BaseBefore',{evalin('base','who')},'PreviousPath',path);
cleanup = onCleanup(@() restoreState(restore)); %#ok<NASGU>
rows = struct('Id',{},'Name',{},'Value',{},'Expected',{},'Tolerance',{}, ...
    'Result',{},'Source',{});

%% Initialization and code extraction
cd(navigationDirectory);
evalin('base',sprintf('run(''%s'');', ...
    strrep(fullfile(navigationDirectory,'scripts','initialization','rocketPlantMain.m'),'''','''''')));
Airbrake = evalin('base','Airbrake'); Rocket = evalin('base','Rocket');
AirbrakeInitialState = evalin('base','AirbrakeInitialState');
load_system(fullfile(navigationDirectory,'models',[modelName '.slx']));
root = sfroot;
gncPath = @(name) [modelName '/GNC/' name];
fpName = gncPath('Flight Phase');
phaseBlock = [fpName '/Flight_phase'];
enableBlock = gncPath('Control/Flight_enable');
phaseChart = root.find('-isa','Stateflow.EMChart','Path',phaseBlock);
enableChart = root.find('-isa','Stateflow.EMChart','Path',enableBlock);
assert(numel(phaseChart)==1 && numel(enableChart)==1, ...
    'FlightPhaseCheck:Block','Flight Phase or Flight_enable block not found.');
phaseFn = writeRenamed(phaseChart.Script,'fpchk_phase',workFolder);
enableFn = writeRenamed(enableChart.Script,'fpchk_enable',workFolder);
writeReference(workFolder);
addpath(workFolder);

A = Airbrake;
if ~isfield(A,'ControlLawMode'), A.ControlLawMode = 0; end
qUp = [1;0;0;0];  % 180 deg about x: body +z points up, so a specific force of
                  % +f along the body z axis is an upward specific force f.

%% P. Phase logic on synthetic signals
% Scenario: 50 pad samples, boost 3 s, coast to apogee, descent.
dt = 0.02; nPad = 100; nBoost = 150; nCoast = 800; nDesc = 300; N = nPad+nBoost+nCoast+nDesc;
sc = scenario(A,dt,nPad,nBoost,nCoast,nDesc,qUp);
state = zeros(5,1); phase = zeros(1,N); flagsLog = zeros(6,N);
launchAt = nPad+1;
for k = 1:N
    ls = [double(k>=launchAt);0;-1];
    [phase(k),state,flagsLog(:,k)] = feval(phaseFn,sc.pos(:,k),sc.vel(:,k),qUp,sc.acc(:,k),zeros(3,1),ls,state,A);
end
padOk = all(phase(1:nPad)==0);
add('P1','Pad: 1 g at rest, no launch latch: phase stays PAD',double(padOk),1,'== 1',padOk,'Flight Phase block');
firstBoost = find(phase>=1,1);
add('P2','Launch Detector latch moves PAD to BOOST on that sample',firstBoost,launchAt,'== ', ...
    firstBoost==launchAt,'Flight Phase block');
firstCoast = find(phase>=2,1); firstDescent = find(phase>=3,1);
add('P3','BOOST ends at the inferred burnout (first sample after thrust ends with force <= -3 m/s^2 while rising)', ...
    firstCoast,sc.expectCoast,'== ',firstCoast==sc.expectCoast,'Flight Phase block');
add('P4','DESCENT starts when the vertical speed first reaches -StopDownSpeed after the ascent', ...
    firstDescent,sc.expectDescent,'== ',firstDescent==sc.expectDescent,'Flight Phase block');
add('P5','Phase sequence 0,1,2,3 and monotone',double(isequal(unique(phase,'stable'),0:3) && all(diff(phase)>=0)), ...
    1,'== 1',isequal(unique(phase,'stable'),0:3) && all(diff(phase)>=0),'Flight Phase block');
% P6: only the first element of the Launch Detector state counts.
state = zeros(5,1); ph6 = zeros(1,50);
for k = 1:50
    [ph6(k),state] = feval(phaseFn,[0;0;A.LaunchAltitudeMSL],zeros(3,1),qUp,[0;0;9.81],zeros(3,1),[0;k;k],state,A);
end
add('P6','Counter and time fields of the Launch Detector state do not advance the phase',max(ph6),0,'== 0', ...
    max(ph6)==0,'Flight Phase block');
% P7: a launch latch that returns to 0 stays latched.
state = zeros(5,1); ph7 = zeros(1,10);
for k = 1:10
    [ph7(k),state] = feval(phaseFn,[0;0;A.LaunchAltitudeMSL],zeros(3,1),qUp,[0;0;9.81],zeros(3,1),[double(k==3);0;-1],state,A);
end
add('P7','The launch latch is held after the detector output drops',ph7(3:end),ones(1,8),'== ', ...
    all(ph7(3:end)==1),'Flight Phase block');
% P8: invalid feedback does not advance an estimate-based latch.
bad = {@(p,v,q,a) deal([NaN;0;p(3)],v,q,a), @(p,v,q,a) deal(p,[0;0;NaN],q,a), ...
       @(p,v,q,a) deal(p,v,zeros(4,1),a), @(p,v,q,a) deal(p,v,q,[NaN;0;0])};
heldOk = true;
for b = 1:numel(bad)
    state = zeros(5,1); advanced = false;
    for k = nPad+1:nPad+nBoost+nCoast+nDesc
        [p,v,q,a] = bad{b}(sc.pos(:,k),sc.vel(:,k),qUp,sc.acc(:,k));
        [~,state,fl] = feval(phaseFn,p,v,q,a,zeros(3,1),[0;0;-1],state,A);
        advanced = advanced || any(state(2:5)>0.5) || fl(6)>0.5;
    end
    heldOk = heldOk && ~advanced;
end
add('P8','Invalid feedback (NaN position, NaN velocity, null quaternion, NaN force) never advances a latch', ...
    double(heldOk),1,'== 1',heldOk,'Flight Phase block');
% P9: random and unstructured inputs: phase never goes backward, equals the latch function.
rng(20261207); backward = 0; inconsistent = 0; steps = 0;
for s = 1:200
    state = zeros(5,1); last = 0;
    for k = 1:300
        v = 80*randn; h = 3000*rand; q = randn(4,1); if rand<0.5, q = qUp; end
        pos = [0;0;A.LaunchAltitudeMSL+h]; if rand<0.01, pos(1) = NaN; end
        [ph,state,fl] = feval(phaseFn,pos,[0;0;v],q,[0;0;80*randn],[0;0;0.1*randn], ...
            [double(rand<0.01);0;-1],state,A);
        expected = 3*(fl(5)>0.5) + 2*(fl(5)<0.5 && fl(4)>0.5) + (fl(5)<0.5 && fl(4)<0.5 && any(fl(1:3)>0.5));
        backward = backward + (ph<last); last = ph; steps = steps+1;
        inconsistent = inconsistent + (ph~=expected);
    end
end
add('P9','Random inputs: phase never decreases and equals the function of the latches', ...
    [backward inconsistent],[0 0],'== 0',backward==0 && inconsistent==0,'Flight Phase block');
% P10: stop latch is independent of the control mode.
s10 = zeros(5,1); A10 = A; A10.ControlLawMode = 1;
[~,s10,f10] = feval(phaseFn,[0;0;A10.LaunchAltitudeMSL+100],[0;0;50],qUp,[0;0;-5],zeros(3,1),[0;0;-1],s10,A10);
[~,s10,f10] = feval(phaseFn,[0;0;A10.LaunchAltitudeMSL+100],[0;0;-50],qUp,[0;0;0],zeros(3,1),[0;0;-1],s10,A10);
add('P10','The descent latch sets in control mode 1 as well (the policy belongs to Flight_enable)', ...
    f10(5),1,'== 1',f10(5)==1,'Flight Phase block');

%% E. Equivalence with the logic that preceded the block
rng(20261207);
modes = 0:4; mism = zeros(1,5); mismInfo = zeros(1,5); compared = zeros(1,5);
for s = 1:600
    mode = modes(1+mod(s-1,5)); Am = A; Am.ControlLawMode = mode;
    Am.LaunchAltitudeMSL = 1000+500*rand; gEn = double(rand>0.15);
    shape = mod(s,3);          % 0: flight-like, 1, 2: unstructured
    nS = 500; stateOld = zeros(4,1); stateNew = zeros(5,1);
    tb = 20+randi(60); tc = tb+randi(200); vz = 0; hh = 0; seenDescent = false;
    for k = 1:nS
        if shape==0
            if k<10, a = 0; f = 9.81; elseif k<tb, a = 60; f = 70+5*randn; ...
            elseif k<tc, a = -15; f = -6*rand-1+0.5*randn; else, a = -9.81; f = 0.5*randn; end
            vz = vz + a*0.02 + 0.2*randn; hh = max(0,hh + vz*0.02);
        else
            vz = vz + 20*randn; hh = max(0,hh + vz*0.1); f = 60*randn;
        end
        pos = [0;0;Am.LaunchAltitudeMSL+hh]; vel = [0;0;vz]; q = qUp; bias = [0;0;0.1*randn];
        if rand<0.003, pos(2) = NaN; end
        if rand<0.002, q = zeros(4,1); end
        acc = [0;0;f];
        [e0,stateOld,i0] = fpchk_reference(pos,vel,q,acc,bias,gEn,stateOld,Am);
        [~,stateNew,fl] = feval(phaseFn,pos,vel,q,acc,bias,[0;0;-1],stateNew,Am);
        [e1,i1] = feval(enableFn,pos,vel,fl,gEn,Am);
        seenDescent = seenDescent || stateNew(5)>0.5;
        if mode==1 && seenDescent, continue; end
        compared(mode+1) = compared(mode+1)+1;
        mism(mode+1) = mism(mode+1) + ~isequal(e0,e1);
        mismInfo(mode+1) = mismInfo(mode+1) + ~isequaln(i0,i1);
    end
end
add('E1','Airbrake permission equals the reference policy (previous Flight_enable plus the Mach gate, CTL-04), control modes 0-4 (mismatches per mode)', ...
    mism,zeros(1,5),'== 0',all(mism==0),'reference copy of the previous code');
add('E2','Flight_enable info vector equals the reference policy, control modes 0-4 (mismatches per mode)', ...
    mismInfo,zeros(1,5),'== 0',all(mismInfo==0),'reference copy of the previous code');
add('E3','Samples compared per mode (mode 1 only before the descent latch)',compared,compared,'info',[], ...
    'reference copy of the previous code');

%% G. Airbrake policy in Flight_enable
Ag = A; flagsCoast = [1;1;1;1;0;1];
posG = [0;0;Ag.LaunchAltitudeMSL+2000]; velG = [0;0;100];
Ag.ControlLawMode = 4;
g1 = feval(enableFn,posG,velG,flagsCoast,1,Ag);
g2 = feval(enableFn,posG,velG,flagsCoast,0,Ag);
g3 = feval(enableFn,posG,velG,[1;1;1;1;0;0],1,Ag);
[~,~,aG] = rocketPlantAtmosphere(posG(3));
g4 = feval(enableFn,posG,[0;0;(Ag.MaxMach+0.02)*aG],flagsCoast,1,Ag);
g5 = feval(enableFn,posG,velG,[1;1;1;1;1;1],1,Ag);
g6 = feval(enableFn,posG,velG,[1;1;1;0;0;1],1,Ag);
add('G1','Mode 4 permission: coast, enabled, valid feedback opens; global enable 0, invalid feedback, Mach over MaxMach, descent latch or no coast close it', ...
    [g1 g2 g3 g4 g5 g6],[1 0 0 0 0 0],'== ',isequal([g1 g2 g3 g4 g5 g6],[1 0 0 0 0 0]),'Flight_enable block');
Ag.ControlLawMode = 1;
g7 = feval(enableFn,posG,[0;0;1.5*aG],[1;1;1;1;1;1],1,Ag);
[g8,i8] = feval(enableFn,posG,[0;0;-50],[1;1;1;1;1;1],1,Ag);
add('G2','Mode 1: no speed or Mach ceiling and no descent stop (permission stays open, stop reported 0)', ...
    [g7 g8 i8(5)],[1 1 0],'== ',isequal([g7 g8 i8(5)],[1 1 0]),'Flight_enable block');
Ag.ControlLawMode = 2;
lowPos = [0;0;Ag.LaunchAltitudeMSL+Ag.DeploymentAltitudeAGL-1];
highPos = [0;0;Ag.LaunchAltitudeMSL+Ag.DeploymentAltitudeAGL+1];
g9 = feval(enableFn,lowPos,velG,flagsCoast,1,Ag); g10 = feval(enableFn,highPos,velG,flagsCoast,1,Ag);
add('G3','Mode 2 keeps its altitude gate (closed below, open above DeploymentAltitudeAGL)', ...
    [g9 g10],[0 1],'== ',isequal([g9 g10],[0 1]),'Flight_enable block');
% Mach gate (CTL-04, 2026-12-08) in modes 4 and 5: open just below MaxMach,
% closed just above it, and a finite MaxUpVelocity still closes it.
Am5 = Ag; Am5.ControlLawMode = 5;
Ag.ControlLawMode = 4;
g11 = feval(enableFn,posG,[0;0;(Ag.MaxMach-0.02)*aG],flagsCoast,1,Ag);
g12 = feval(enableFn,posG,[0;0;(Am5.MaxMach-0.02)*aG],flagsCoast,1,Am5);
g13 = feval(enableFn,posG,[0;0;(Am5.MaxMach+0.02)*aG],flagsCoast,1,Am5);
Av = Ag; Av.MaxUpVelocity = 0.5*(Ag.MaxMach-0.02)*aG;
g14 = feval(enableFn,posG,[0;0;(Ag.MaxMach-0.02)*aG],flagsCoast,1,Av);
add('G4','Mach gate: below MaxMach opens (modes 4, 5), above closes (mode 5), a finite MaxUpVelocity still closes', ...
    [g11 g12 g13 g14],[1 1 0 0],'== ',isequal([g11 g12 g13 g14],[1 1 0 0]),'Flight_enable block');

%% W. Wiring
srcs = cell(1,6);
for k = 1:6, srcs{k} = sourceOf(fpName,k); end
expectedSrcs = {'Navigation:3','Navigation:2','Navigation:1','Sensors:2','Navigation:5','Navigation:6'};
add('W1','Flight Phase inputs: p, v, q, specific force, accelerometer bias, Launch Detector state', ...
    numel(find(strcmp(srcs,expectedSrcs))),6,'== 6',isequal(srcs,expectedSrcs),['sources ' strjoin(srcs,' ')]);
seSource = sourceOf(gncPath('Navigation'),[],'launch_state_out');
ldSource = sourceOf(gncPath('Navigation/State Estimation'),[],'launch_state_out');
add('W2','Navigation output 6 = State Estimation output 6 = Launch Detector output 2 (state)', ...
    double(strcmp(seSource,'State Estimation:6') && strcmp(ldSource,'Launch Detector:2')),1,'== 1', ...
    strcmp(seSource,'State Estimation:6') && strcmp(ldSource,'Launch Detector:2'),['sources ' seSource ', ' ldSource]);
delays = {'Navigation_position_delay','Navigation_velocity_delay','Navigation_quaternion_delay', ...
          'IMU_specific_force_delay','Navigation_accel_bias_delay'};
tsOk = true;
for k = 1:5
    b = [fpName '/' delays{k}];
    tsOk = tsOk && strcmp(get_param(b,'SampleTime'),'Airbrake.Ts');
end
icOk = strcmp(get_param([fpName '/Navigation_position_delay'],'InitialCondition'),'[0;0;Airbrake.LaunchAltitudeMSL]') && ...
    strcmp(get_param([fpName '/Navigation_velocity_delay'],'InitialCondition'),'zeros(3,1)') && ...
    strcmp(get_param([fpName '/Navigation_quaternion_delay'],'InitialCondition'),'[0;0;0;1]') && ...
    strcmp(get_param([fpName '/IMU_specific_force_delay'],'InitialCondition'),'zeros(3,1)') && ...
    strcmp(get_param([fpName '/Navigation_accel_bias_delay'],'InitialCondition'),'zeros(3,1)') && ...
    strcmp(get_param([fpName '/Launch_state_delay'],'InitialCondition'),'[0;0;-1]');
tsOk = tsOk && strcmp(get_param([fpName '/Launch_state_delay'],'SampleTime'),'Airbrake.Ts');
add('W3','Flight Phase input delays: Ts = Airbrake.Ts and the initial conditions Control used (launch state [0;0;-1])', ...
    double(tsOk && icOk),1,'== 1',tsOk && icOk,'Unit Delay parameters');
stateDelay = [fpName '/Flight_phase_state'];
nextOut = phaseChart.find('-isa','Stateflow.Data','Name','nextState');
stateData = phaseChart.find('-isa','Stateflow.Data','Name','state');
phPhase = get_param(phaseBlock,'PortHandles');
loopDst = get_param(get_param(phPhase.Outport(nextOut.Port),'Line'),'DstBlockHandle');
loopSrc = get_param(get_param(phPhase.Inport(stateData.Port),'Line'),'SrcBlockHandle');
memoryOk = isscalar(loopDst) && isscalar(loopSrc) && loopDst==loopSrc && ...
    strcmp(get_param(loopSrc,'BlockType'),'UnitDelay') && ...
    strcmp(get_param(stateDelay,'InitialCondition'),'[0;AirbrakeInitialState(2:5)]') && ...
    strcmp(get_param(stateDelay,'SampleTime'),'Airbrake.Ts');
add('W4','Latch memory: nextState -> Unit Delay (IC [0;AirbrakeInitialState(2:5)], Ts = Airbrake.Ts) -> state', ...
    double(memoryOk),1,'== 1',memoryOk,'Flight Phase subsystem');
flagsData = enableChart.find('-isa','Stateflow.Data','Name','flags');
phEn = get_param(enableBlock,'PortHandles');
flagsSource = get_param(get_param(get_param(phEn.Inport(flagsData.Port),'Line'),'SrcBlockHandle'),'Name');
control = gncPath('Control');
ctPh = get_param(control,'PortHandles');
expectedInputs = {'Navigation:3','Navigation:2','Flight Phase:2','Guidance:1'};
controlSources = arrayfun(@(k) sourceOf(control,k),1:numel(ctPh.Inport),'UniformOutput',false);
controlOk = isequal(controlSources,expectedInputs) && strcmp(flagsSource,'flight_flags');
add('W5','Control receives position, velocity, phase flags and Guidance reference. Flight_enable reads flight_flags', ...
    double(controlOk),1,'== 1',controlOk,['sources ' strjoin(controlSources,', ') ', ' flagsSource]);
logNames = {get_param([fpName '/Flight_phase_log'],'VariableName'),get_param([fpName '/Flight_phase_flags_log'],'VariableName')};
add('W6','Flight Phase is logged as FlightPhase (phase) and FlightPhaseFlags (6 flags)', ...
    double(isequal(logNames,{'FlightPhase','FlightPhaseFlags'})),1,'== 1',isequal(logNames,{'FlightPhase','FlightPhaseFlags'}), ...
    strjoin(logNames,', '));

%% F. One nominal flight
tIgn = Rocket.IgnitionTime; tStop = tIgn+40;
in = Simulink.SimulationInput(modelName);
in = in.setModelParameter('StopTime',num2str(tStop,17));
out = sim(in);
fp = out.get('FlightPhase'); ff = out.get('FlightPhaseFlags');
tt = fp.Time(:); pp = fp.Data(:); ffd = squeeze(ff.Data);
if size(ffd,1)~=6, ffd = ffd.'; end
truth = out.get('RocketPlantState'); X = truth.Data; tTruth = truth.Time(:);
tLift = tTruth(find(X(:,14)>=1,1)); [~,kApo] = max(-X(:,3)); tApo = tTruth(kApo);
tBurnout = tIgn+3.99;   % the nominal motor burn time of the IREC setup
tIdx = @(level) tt(find(pp>=level,1));
tBoost = tIdx(1); tCoast = tIdx(2); tDescent = tIdx(3);
add('F1','Logged phase is an integer 0..3 and never decreases',double(all(pp==round(pp)) && all(pp>=0 & pp<=3) && all(diff(pp)>=0)), ...
    1,'== 1',all(pp==round(pp)) && all(pp>=0 & pp<=3) && all(diff(pp)>=0),'FlightPhase log');
add('F2','Phase consistent with the flags (descent > coast > launched/ascent/boost)', ...
    double(all(pp(:).' == 3*(ffd(5,:)>0.5)+2*(ffd(5,:)<0.5 & ffd(4,:)>0.5)+(ffd(5,:)<0.5 & ffd(4,:)<0.5 & any(ffd(1:3,:)>0.5,1)))), ...
    1,'== 1',all(pp(:).' == 3*(ffd(5,:)>0.5)+2*(ffd(5,:)<0.5 & ffd(4,:)>0.5)+(ffd(5,:)<0.5 & ffd(4,:)<0.5 & any(ffd(1:3,:)>0.5,1))), ...
    'FlightPhase and FlightPhaseFlags logs');
add('F3','PAD until liftoff: BOOST starts within 1 s after the truth liftoff, never before it', ...
    tBoost-tLift,[0 1],'in [0, 1] s',tBoost>=tLift && tBoost-tLift<=1,'logs; truth state 14');
add('F4','Order: BOOST < COAST < truth apogee < DESCENT, all four phases occur', ...
    [tBoost tCoast tApo tDescent],[tBoost tCoast tApo tDescent],'ordered', ...
    ~isempty(tBoost) && ~isempty(tCoast) && ~isempty(tDescent) && tBoost<tCoast && tCoast<tApo && tApo<tDescent, ...
    'logs; truth');
add('F5','Inferred burnout (COAST start) relative to the nominal burnout time [s]',tCoast-tBurnout,[-1 3], ...
    'in [-1, 3] s',tCoast-tBurnout>=-1 && tCoast-tBurnout<=3,'logs; motor burn time 3.99 s');
add('F6','DESCENT start after the truth apogee [s]',tDescent-tApo,[0 5],'in [0, 5] s', ...
    tDescent>=tApo && tDescent-tApo<=5,'logs; truth');
add('F7','Transition times: liftoff, BOOST, COAST, truth apogee, DESCENT [s]',[tLift tBoost tCoast tApo tDescent], ...
    [tLift tBoost tCoast tApo tDescent],'info',[],'logs; truth');

%% Report
results = {rows.Result};
failed = strcmp(results,'FAIL');
report = struct('Passed',~any(failed), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'PassCount',nnz(strcmp(results,'PASS')),'FailCount',nnz(failed), ...
    'InfoCount',nnz(strcmp(results,'INFO')),'Checks',rows);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    fid = fopen(fullfile(outputDirectory,'flight-phase-checks.json'),'w');
    assert(fid>=0,'FlightPhaseCheck:OutputFile','Cannot write the JSON report.');
    fwrite(fid,jsonencode(report,'PrettyPrint',true));
    fclose(fid);
end
fprintf('Flight phase checks: %d PASS, %d FAIL, %d INFO\n', ...
    report.PassCount,report.FailCount,report.InfoCount);
failedIds = unique({rows(failed).Id},'stable');
assert(report.Passed,'FlightPhaseCheck:Failed','Flight phase checks failed: %s.', ...
    strjoin(failedIds,', '));

    function add(id,name,value,expected,tolerance,passed,source)
        if isempty(passed)
            result = 'INFO';
        elseif passed
            result = 'PASS';
        else
            result = 'FAIL';
        end
        rows(end+1) = struct('Id',id,'Name',name,'Value',value,'Expected',expected, ...
            'Tolerance',tolerance,'Result',result,'Source',source);
        fprintf('%s %s %s: value %s, expected %s (%s)\n',result,id,name, ...
            mat2str(value,5),mat2str(expected,5),tolerance);
    end
end

function sc = scenario(A,dt,nPad,nBoost,nCoast,nDesc,qUp)
% Pad, boost (thrust), coast (drag, gravity) and descent samples of one flight.
N = nPad+nBoost+nCoast+nDesc;
sc.pos = zeros(3,N); sc.vel = zeros(3,N); sc.acc = zeros(3,N);
h = 0; v = 0;
for k = 1:N
    if k<=nPad
        a = 0; f = 9.81;
    elseif k<=nPad+nBoost
        f = 80; a = f-9.81;          % thrust acceleration (specific force up)
    elseif k<=nPad+nBoost+nCoast
        f = -0.0005*abs(v)*v;        % drag: specific force opposes the velocity
        a = f-9.81;
    else
        f = 0.0005*v^2*sign(-v);     % descent, drag opposes the (downward) velocity
        a = f-9.81;
    end
    v = v + a*dt; h = max(0,h + v*dt);
    sc.pos(:,k) = [0;0;A.LaunchAltitudeMSL+h]; sc.vel(:,k) = [0;0;v]; sc.acc(:,k) = [0;0;f];
end
% expected indices from the same thresholds as the block
h = sc.pos(3,:)-A.LaunchAltitudeMSL; v = sc.vel(3,:);
ascent = false; boost = false; coast = false; desc = false;
sc.expectCoast = NaN; sc.expectDescent = NaN;
for k = 1:N
    f = sc.acc(3,k);
    ascent = ascent || (h(k)>=A.ArmHeightAGL && v(k)>=A.ArmUpVelocity);
    desc = desc || (ascent && v(k)<=-A.StopDownSpeed);
    if ascent && ~coast && ~desc
        boost = boost || f>=A.BoostSpecificForceUp;
        coast = coast || (boost && v(k)>=A.ArmUpVelocity && f<=A.CoastSpecificForceUp);
    end
    if coast && isnan(sc.expectCoast), sc.expectCoast = k; end
    if desc && isnan(sc.expectDescent), sc.expectDescent = k; end
end
assert(~isnan(sc.expectCoast) && ~isnan(sc.expectDescent),'FlightPhaseCheck:Scenario','Scenario never reaches coast or descent.');
end

function name = sourceOf(blk,portNum,portBlock)
% Name and number of the output port that feeds an input port of a block, or
% of an Outport block inside a subsystem (portBlock) by its name.
if nargin>=3
    b = [blk '/' portBlock];
    ph = get_param(b,'PortHandles');
else
    ph = get_param(blk,'PortHandles');
    ph.Inport = ph.Inport(portNum);
end
line = get_param(ph.Inport(1),'Line');
sp = get_param(line,'SrcPortHandle');
src = get_param(sp,'Parent');
% Follow the GNC boundary to check the actual sensor and port, even when
% multiple GNC Inports carry the same accelerometer measurement.
if strcmp(get_param(src,'BlockType'),'Inport')
    name = sourceOf(get_param(src,'Parent'),str2double(get_param(src,'Port')));
else
    name = sprintf('%s:%d',get_param(src,'Name'),get_param(sp,'PortNumber'));
end
end

function name = writeRenamed(script,newName,folder)
% Save block code as a function file under a unique name.
token = regexp(script,'function\s+[^=]*=\s*(\w+)\s*\(','tokens','once');
assert(~isempty(token),'FlightPhaseCheck:Script','Cannot find the block function name.');
script = regexprep(script,['(function\s+[^=]*=\s*)' token{1} '(\s*\()'], ...
    ['$1' newName '$2'],'once');
fid = fopen(fullfile(folder,[newName '.m']),'w');
fwrite(fid,script);
fclose(fid);
name = newName;
end

function writeReference(folder)
% The Control/Flight_enable code that preceded the Flight Phase block (review
% item NAV-34), kept as the reference of the equivalence check E.
lines = { ...
'function [enable_flag,nextState,info] = fpchk_reference(positionNEU,velocityNEU,qNB,accMeasuredBody,accBiasBody,globalEnable,state,Airbrake)', ...
'h=positionNEU(3)-Airbrake.LaunchAltitudeMSL;', ...
'v=velocityNEU(3);', ...
'feedbackValid=all(isfinite([positionNEU(:);velocityNEU(:);qNB(:);accMeasuredBody(:);accBiasBody(:)])) && norm(qNB)>1e-12;', ...
'ascentSeen=state(1)>0.5;', ...
'boostSeen=state(2)>0.5;', ...
'coastInferred=state(3)>0.5;', ...
'stopped=state(4)>0.5 && Airbrake.ControlLawMode~=1;', ...
'if feedbackValid', ...
'    ascentSeen=ascentSeen || (h>=Airbrake.ArmHeightAGL && v>=Airbrake.ArmUpVelocity);', ...
'    if Airbrake.ControlLawMode~=1', ...
'        stopped=stopped || (ascentSeen && v<=-Airbrake.StopDownSpeed);', ...
'    end', ...
'    if ascentSeen && ~coastInferred && ~stopped', ...
'        forceNED=quatToDcm(qNB)*(accMeasuredBody-accBiasBody);', ...
'        forceUp=-forceNED(3);', ...
'        boostSeen=boostSeen || (forceUp>=Airbrake.BoostSpecificForceUp);', ...
'        coastInferred=coastInferred || (boostSeen && v>=Airbrake.ArmUpVelocity && forceUp<=Airbrake.CoastSpecificForceUp);', ...
'    end', ...
'end', ...
'gate=isfinite(globalEnable) && globalEnable~=0 && feedbackValid && coastInferred;', ...
'if Airbrake.ControlLawMode~=1', ...
'    [~,~,soundSpeed]=rocketPlantAtmosphere(positionNEU(3));', ...
'    gate=gate && ascentSeen && v<Airbrake.MaxUpVelocity && norm(velocityNEU)/soundSpeed<Airbrake.MaxMach && ~stopped;', ...
'end', ...
'if Airbrake.ControlLawMode==2', ...
'    gate=gate && h>=Airbrake.DeploymentAltitudeAGL;', ...
'end', ...
'nextState=[double(ascentSeen);double(boostSeen);double(coastInferred);double(stopped)];', ...
'enable_flag=double(gate);', ...
'info=[h;v;double(coastInferred);double(ascentSeen);double(stopped);double(gate)];', ...
'end'};
fid = fopen(fullfile(folder,'fpchk_reference.m'),'w');
fprintf(fid,'%s\n',lines{:});
fclose(fid);
end

function restoreState(restore)
if ~restore.ModelWasLoaded && bdIsLoaded(restore.ModelName)
    close_system(restore.ModelName,0);
end
cd(restore.PreviousFolder);
path(restore.PreviousPath);
try
    rmdir(restore.WorkFolder,'s');
catch
end
added = setdiff(evalin('base','who'),restore.BaseBefore);
if ~isempty(added)
    evalin('base',['clear ' strjoin(added(:).',' ')]);
end
end
