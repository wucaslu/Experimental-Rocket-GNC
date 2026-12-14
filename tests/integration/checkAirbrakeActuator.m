function report = checkAirbrakeActuator(outputDirectory)
%CHECKAIRBRAKEACTUATOR Physical airbrake servo set apart from Control (ACT-05)
% and its dynamics (ACT-06).
% The Actuator block slews at Rocket.AirbrakeMaxLevelRate, the physical
% servo; Control keeps its own assumption in Airbrake.MaxLevelRate (0 for
% the servo = Control's value, the default). Rocket.AirbrakeServoDelay,
% AirbrakeServoResolution, AirbrakeServoTimeConstant and AirbrakeBacklash add
% the servo dynamics (all 0 by default). Eight flights of the Calisto
% airbrake scenario (Canario Mach x deployment table), pad to ignition + 35 s
% (past apogee, which is all the airbrake acts on), plus two for S12:
%   A  defaults: mode 5, servo 0 (= Control's 0.2 /s);
%   B  servo set explicitly to Control's rate;
%   C  mode 5, servo at half Control's rate;
%   D  mode 4 (MPC, whose own actuator proxy runs at Control's rate), servo at
%      half Control's rate: the mismatch the Guidance_diagnostics assertion
%      used to make impossible to configure;
%   E  mode 5, servo explicit at 0.2 /s, Control's assumed rate halved;
%   F  mode 5 with the servo dynamics on: delay 2 samples (0.04 s),
%      resolution 0.01, time constant 0.05 s, backlash 0.015;
%   G  mode 4 with the same servo dynamics;
%   H  mode 5 with a delay of 1.5 samples (0.03 s), which must be refused.
% Checks:
%   S1 B equals A sample for sample (0 means Control's rate);
%   S2 C completes, its realized slew reaches the servo rate and never
%      exceeds it, and its deployment differs from A;
%   S3 D completes without Airbrake:InconsistentActuatorSettings, deploys,
%      and its realized slew stays within the servo rate;
%   S4 E equals A: changing Control's assumption leaves the physical servo
%      (and mode 5, which does not read it) unchanged;
%   S5 the Control settings of C, D, F and G are the nominal ones apart from
%      the law mode: the servo settings live only in Rocket;
%   S6 the model file is not modified;
%   S7 the logged actuator target (AirbrakeControl column 10) replayed
%      through servoReference (below, the documented servo model written as
%      a plain loop) reproduces A's flap position (column 11) exactly: the
%      replay sees what the block sees;
%   S8 the same replay with F's settings reproduces F's flaps (1e-12), F
%      differs from A, its flaps never move faster than the servo rate, stay
%      within half the play of the servo, and reach full open (trimmed servo
%      end points);
%   S9 F's flaps first move D + floor(backlash/(rate*Ts)) samples after the
%      first rise of the command, against 0 samples in A (closed form: the
%      delay, then the servo, homed with the play taken up on the closing
%      side, slews across the whole play). It holds while the servo is
%      rate-saturated, so only for a first rise of at least 0.05 (INFO
%      otherwise), and for a play that is not a whole number of slew steps;
%   S10 G completes and its replay reproduces its flaps (1e-12);
%   S11 H stops with the AirbrakeServoDelay whole-sample message;
%   S12 F flown again right after an F stopped 2 s into the deployment equals
%      F: the block's persistent command buffer and servo position start
%      afresh in every simulation.
% report = checkAirbrakeActuator(outputDirectory) also writes
% airbrake-actuator-checks.json there. Runtime: about 3-5 min.

if nargin < 1, outputDirectory = ''; end
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
modelName = 'NavigationRocketPlant';
modelFile = fullfile(root,'models',[modelName '.slx']);
previousPath = path; baseBefore = evalin('base','who');
fileGen = Simulink.fileGenControl('getConfig');
workFolder = tempname; mkdir(workFolder);
wasLoaded = bdIsLoaded(modelName);
cleanup = onCleanup(@() restoreState(previousPath,baseBefore,fileGen,workFolder,wasLoaded,modelName)); %#ok<NASGU>
Simulink.fileGenControl('set','CacheFolder',fullfile(workFolder,'cache'), ...
    'CodeGenFolder',fullfile(workFolder,'cache'),'createDir',true);
rows = struct('Id',{},'Name',{},'Value',{},'Expected',{},'Tolerance',{},'Result',{},'Source',{});
shaBefore = fileSha256(modelFile);
load_system(modelFile);

nominal = buildNominal(root);
dynamicsNames = {'AirbrakeServoDelay','AirbrakeServoResolution','AirbrakeServoTimeConstant','AirbrakeBacklash'};
assert(nominal.Airbrake.Enabled == 1 && nominal.Airbrake.ControlLawMode == 5 && ...
    nominal.Rocket.AirbrakeMaxLevelRate == 0 && nominal.Rocket.UseCdLookup == 1 && ...
    all(cellfun(@(n) nominal.Rocket.(n) == 0,dynamicsNames)), ...
    'ActuatorCheck:Configuration','Expected the Calisto airbrake scenario with mode 5 and the default servo.');
controlRate = nominal.Airbrake.MaxLevelRate;
servoRate = controlRate/2;
stop = nominal.Rocket.IgnitionTime + 35;
Ts = nominal.Airbrake.Ts;
initialLevel = nominal.AirbrakeInitialState(1);
dynamicsOn = [2*Ts 0.01 0.05 0.015];       % delay [s], resolution, tau [s], backlash
dynamicsBad = [1.5*Ts 0 0 0];              % not a whole number of samples

cases = struct('Id',{'A','B','C','D','E','F','G','H'},'Mode',{5,5,5,4,5,5,4,5}, ...
    'Servo',{0,controlRate,servoRate,servoRate,controlRate,0,0,0}, ...
    'ControlRate',{controlRate,controlRate,controlRate,controlRate,controlRate/2, ...
    controlRate,controlRate,controlRate}, ...
    'Dynamics',{zeros(1,4),zeros(1,4),zeros(1,4),zeros(1,4),zeros(1,4),dynamicsOn,dynamicsOn,dynamicsBad});
flights = struct();
for k = 1:numel(cases)
    c = cases(k); vars = nominal;
    vars.Airbrake.ControlLawMode = c.Mode;
    vars.Airbrake.MaxLevelRate = c.ControlRate;
    vars.Rocket.AirbrakeMaxLevelRate = c.Servo;
    for j = 1:numel(dynamicsNames), vars.Rocket.(dynamicsNames{j}) = c.Dynamics(j); end
    [flights.(c.Id), message] = fly(modelName,vars,stop);
    flights.(c.Id).Message = message;
    flights.(c.Id).Vars = vars;
    fprintf('Case %s (mode %d, servo %.3g /s, Control %.3g /s, dynamics %s): %s\n',c.Id,c.Mode,c.Servo, ...
        c.ControlRate,mat2str(c.Dynamics,4),ternary(isempty(message),'completed',message));
end

A = flights.A;
slew = @(r) max(abs(diff(r.Level)))/Ts;

%% S1 explicit servo rate equal to Control's = the default 0
d1 = maxDifference(flights.B,A);
add('S1','B (servo = Control''s rate) vs A (servo 0): state and airbrake log',d1,0,'== 0', ...
    isempty(flights.B.Message) && d1 == 0,'RocketPlantState, AirbrakeControl');

%% S2 slower servo, mode 5
C = flights.C; ok2 = isempty(C.Message);
if ok2
    sC = slew(C); dC = max(abs(C.Level - A.Level));
    add('S2a','C completes; realized slew [1/s] reaches the servo rate',sC,servoRate,'== within 1e-9', ...
        abs(sC - servoRate) <= 1e-9,'max |diff(level)|/Ts');
    add('S2b','C deployment differs from A',dC,NaN,'> 0.01',dC > 0.01,'max |level C - level A|');
else
    add('S2a','C completes',NaN,NaN,'no error',false,C.Message);
end

%% S3 slower servo, mode 4 (the former assertion)
D = flights.D; ok3 = isempty(D.Message);
if ok3
    sD = slew(D);
    add('S3a','D (MPC, servo half Control''s rate) completes without InconsistentActuatorSettings', ...
        0,0,'no error',true,'mode 4');
    add('S3b','D deploys; realized slew [1/s] within the servo rate',[max(D.Level) sD],[NaN servoRate], ...
        'level > 0, slew <= rate + 1e-9',max(D.Level) > 0 && sD <= servoRate + 1e-9,'mode 4');
else
    add('S3a','D completes without InconsistentActuatorSettings',NaN,NaN,'no error',false,D.Message);
end

%% S4 Control's assumption changed, servo explicit
d4 = maxDifference(flights.E,A);
add('S4','E (Control''s rate halved, servo 0.2 /s explicit) vs A',d4,0,'== 0', ...
    isempty(flights.E.Message) && d4 == 0,'RocketPlantState, AirbrakeControl');

%% S5 the servo settings live only in Rocket
servoNames = [{'AirbrakeMaxLevelRate'} dynamicsNames];
same = @(r) isequal(rmfield(r.Vars.Airbrake,'ControlLawMode'),rmfield(nominal.Airbrake,'ControlLawMode')) && ...
    isequal(rmfield(r.Vars.Rocket,servoNames),rmfield(nominal.Rocket,servoNames));
nSame = sum(cellfun(@(id) same(flights.(id)),{'C','D','F','G'}));
add('S5','C, D, F, G: Control settings nominal apart from the mode; Rocket nominal apart from the servo', ...
    nSame,4,'== 4',nSame == 4,'settings snapshots');

%% S6 model untouched
shaAfter = fileSha256(modelFile);
ok6 = strcmp(shaBefore,shaAfter) && strcmp(get_param(modelName,'Dirty'),'off');
add('S6','model file unchanged and not dirty',double(~ok6),0,'== 0',ok6,shaAfter(1:12));

%% S7 the replay sees what the block sees (defaults)
replay = @(r,rate,dynamics) servoReference(r.Command,initialLevel,Ts,rate,dynamics);
d7 = max(abs(replay(A,controlRate,zeros(1,4)) - A.Level));
add('S7','A: replayed logged target vs flap position (defaults)',d7,0,'== 0',d7 == 0, ...
    'AirbrakeControl columns 10 and 11, servoReference');

%% S8 servo dynamics on, mode 5
F = flights.F;
if isempty(F.Message)
    [flapF,servoF] = replay(F,controlRate,dynamicsOn);
    d8 = max(abs(flapF - F.Level));
    add('S8a','F (delay 2 samples, resolution 0.01, tau 0.05 s, backlash 0.015): replay vs flap position', ...
        d8,0,'<= 1e-12',d8 <= 1e-12,'servoReference');
    dF = max(abs(F.Level - A.Level)); sF = slew(F);
    add('S8b','F deployment differs from A; flap slew [1/s] within the servo rate',[dF sF],[NaN controlRate], ...
        'difference > 0.01, slew <= rate + 1e-9',dF > 0.01 && sF <= controlRate + 1e-9,'max |level F - level A|, max |diff(level)|/Ts');
    play = max(abs(flapF - servoF));
    add('S8c','F replay: |flap - servo| within half the play',play,dynamicsOn(4)/2,'<= backlash/2 + 1e-12', ...
        play <= dynamicsOn(4)/2 + 1e-12,'servoReference');
    add('S8d','F flaps reach full open (servo end points trimmed for the play)',max(F.Level),1, ...
        '>= 1 - 1e-12 ((1 + b/2) - b/2 rounds)',max(F.Level) >= 1 - 1e-12,'AirbrakeControl column 11');
    %% S9 closed-form lag of the first flap movement
    lagA = firstMoveLag(A); lagF = firstMoveLag(F);
    expectedLag = round(dynamicsOn(1)/Ts) + floor(dynamicsOn(4)/(controlRate*Ts));
    kRise = find(F.Command > F.Command(1),1);
    firstRise = F.Command(kRise) - F.Command(1);
    if firstRise >= 0.05
        passed9 = lagA == 0 && lagF == expectedLag;
    else
        passed9 = [];
    end
    add('S9','first flap movement after the first command rise [samples]: A, F',[lagA lagF],[0 expectedLag], ...
        '== [0 delay + floor(backlash/(rate Ts))]',passed9,sprintf('first command rise %.3g',firstRise));
else
    add('S8a','F completes',NaN,NaN,'no error',false,F.Message);
end

%% S10 servo dynamics on, mode 4
G = flights.G;
if isempty(G.Message)
    d10 = max(abs(replay(G,controlRate,dynamicsOn) - G.Level));
    add('S10','G (mode 4, same dynamics) completes; replay vs flap position',d10,0,'<= 1e-12', ...
        d10 <= 1e-12,'servoReference');
else
    add('S10','G completes',NaN,NaN,'no error',false,G.Message);
end

%% S11 a delay that is not a whole number of samples is refused
ok11 = contains(flights.H.Message,'AirbrakeServoDelay must be 0 to 50 whole samples');
add('S11','H (delay 1.5 samples) stops with the whole-sample message',double(~ok11),0,'== 0',ok11, ...
    'Airbrake:InvalidServoDelay');

%% S12 the servo state starts afresh in every simulation
% F stopped 2 s into the deployment leaves a full command buffer and a moving
% servo; F flown again right after must equal F.
if isempty(F.Message) && ~isnan(firstMoveLag(F))
    kMove = find(F.Level > F.Level(1),1);
    tPart = (kMove - 1)*Ts + 2;
    [part,messagePart] = fly(modelName,F.Vars,tPart);
    [again,messageAgain] = fly(modelName,F.Vars,stop);
    again.Message = messageAgain;
    leftover = ternary(isempty(messagePart),part.Level(end),NaN);
    d12 = maxDifference(again,F);
    add('S12','F again right after F stopped mid-deployment: difference; level left by the stopped run', ...
        [d12 leftover],[0 NaN],'difference == 0, leftover level > 0',d12 == 0 && leftover > 0, ...
        'persistent command buffer and servo position');
else
    add('S12','F again after a stopped F',NaN,NaN,'F completes and deploys',false,F.Message);
end

%% INFO
apogee = @(r) max(-r.State(:,3));
for id = {'A','C','D','F','G'}
    r = flights.(id{1});
    if isempty(r.Message)
        add(['I' id{1}],sprintf('case %s: apogee AGL [m], max level, realized slew [1/s]',id{1}), ...
            [apogee(r) max(r.Level) slew(r)],NaN,'info',[],'truth (height above the pad)');
    end
end

%% Report
resultList = {rows.Result}; failed = strcmp(resultList,'FAIL');
report = struct('Passed',~any(failed),'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'PassCount',nnz(strcmp(resultList,'PASS')),'FailCount',nnz(failed), ...
    'InfoCount',nnz(strcmp(resultList,'INFO')),'Checks',rows);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    fid = fopen(fullfile(outputDirectory,'airbrake-actuator-checks.json'),'w');
    assert(fid >= 0,'ActuatorCheck:Output','Cannot write the JSON report.');
    fwrite(fid,jsonencode(report,'PrettyPrint',true)); fclose(fid);
end
fprintf('Airbrake actuator checks: %d PASS, %d FAIL, %d INFO\n', ...
    report.PassCount,report.FailCount,report.InfoCount);
assert(report.Passed,'ActuatorCheck:Failed','Airbrake actuator checks failed: %s.', ...
    strjoin(unique({rows(failed).Id},'stable'),', '));

    function add(id,name,value,expected,tolerance,passed,source)
        if isempty(passed), result = 'INFO'; elseif passed, result = 'PASS'; else, result = 'FAIL'; end
        rows(end+1) = struct('Id',id,'Name',name,'Value',value,'Expected',expected, ...
            'Tolerance',tolerance,'Result',result,'Source',source);
        fprintf('%s %s %s: value %s, expected %s (%s)\n',result,id,name, ...
            mat2str(value,6),mat2str(expected,6),tolerance);
    end
end

function [r,message] = fly(modelName,vars,stop)
% One flight with the snapshot passed explicitly (no InitFcn).
in = Simulink.SimulationInput(modelName);
in = in.setModelParameter('InitFcn','','FastRestart','off','LoadExternalInput','off', ...
    'CaptureErrors','on','ReturnWorkspaceOutputs','on','StartTime','0','StopTime',num2str(stop,17));
wsInfo = whos(get_param(modelName,'ModelWorkspace')); wsNames = {wsInfo.name};
for name = fieldnames(vars).'
    if ismember(name{1},wsNames), in = in.setVariable(name{1},vars.(name{1}),'Workspace',modelName);
    else, in = in.setVariable(name{1},vars.(name{1})); end
end
out = sim(in);
message = out.ErrorMessage;
r = struct('State',[],'Control',[],'Level',[],'Command',[]);
if isempty(message)
    r.State = squeezeRows(out.RocketPlantState);
    r.Control = squeezeRows(out.AirbrakeControl);
    r.Level = r.Control(:,11);
    r.Command = r.Control(:,10);
end
end

function [flap,servo] = servoReference(command,initialLevel,Ts,rate,dynamics)
% The documented servo model as a plain loop over the logged samples:
% delay (whole samples; the initial level until the first delayed command),
% rounding to the resolution, servo end points trimmed by half the play
% beyond each flap stop, a first-order approach limited to the slew rate,
% then a play operator of total width backlash between servo and flaps,
% which stay within their stops [0, 1].
delaySamples = round(dynamics(1)/Ts); resolution = dynamics(2);
tau = dynamics(3); backlash = dynamics(4);
trim = @(level) level*(1 + backlash) - backlash/2;   % servo position for a level
n = numel(command); flap = zeros(n,1); servo = zeros(n,1);
s = trim(initialLevel); y = initialLevel; maxStep = rate*Ts;
for k = 1:n
    if k > delaySamples, target = command(k - delaySamples); else, target = initialLevel; end
    if resolution > 0, target = min(1,max(0,resolution*round(target/resolution))); end
    if backlash > 0, target = trim(target); end
    move = target - s;
    if tau > 0, move = (1 - exp(-Ts/tau))*move; end
    s = min(1 + backlash/2,max(-backlash/2,s + min(maxStep,max(-maxStep,move))));
    if backlash > 0, y = min(1,max(0,min(s + backlash/2,max(s - backlash/2,y)))); else, y = s; end
    servo(k) = s; flap(k) = y;
end
end

function lag = firstMoveLag(r)
% Samples from the first rise of the command to the first flap movement.
kCommand = find(r.Command > r.Command(1),1);
kFlap = find(r.Level > r.Level(1),1);
if isempty(kCommand) || isempty(kFlap), lag = NaN; else, lag = kFlap - kCommand; end
end

function d = maxDifference(a,b)
if ~isempty(a.Message) || ~isempty(b.Message) || ~isequal(size(a.State),size(b.State)) || ...
        ~isequal(size(a.Control),size(b.Control))
    d = Inf; return
end
d = max([abs(a.State(:) - b.State(:)); abs(a.Control(:) - b.Control(:))]);
end

function vars = buildNominal(root) %#ok<INUSD> used inside evalc
% Initialized Calisto airbrake snapshot in this workspace, as runPostFlightAnalysis.
RocketParameterSet = 'calisto'; RocketScenario = 'rocketpy-airbrakes'; %#ok<NASGU>
RocketCdLookupSource = 'canario'; %#ok<NASGU>
required = {'Rocket','RocketInitialState','Weather','Airbrake','AirbrakeInitialState', ...
    'CdLookup','Sensor','MEKF','Environment','GNSSConfig','GNSSInitialState', ...
    'GNSSReceiverStateBus','LLA0','stationaryTime','marginTime','P0','q0','p0', ...
    'v0','ba0','bg0','pressure0','g0','NavCalibration'};
evalc('run(fullfile(root,''scripts'',''initialization'',''rocketPlantMain.m''))');
vars = struct();
for k = 1:numel(required)
    vars.(required{k}) = eval(required{k});
end
end

function X = squeezeRows(ts)
d = double(ts.Data); n = numel(ts.Time);
if ndims(d) == 3, d = reshape(d,[],size(d,3)).'; end
if size(d,1) ~= n, d = d.'; end
X = d;
end

function s = ternary(c,a,b)
if c, s = a; else, s = b; end
end

function h = fileSha256(file)
fid = fopen(file,'r'); bytes = fread(fid,inf,'*uint8'); fclose(fid);
md = java.security.MessageDigest.getInstance('SHA-256'); md.update(bytes);
h = sprintf('%02x',typecast(md.digest(),'uint8'));
end

function restoreState(previousPath,baseBefore,fileGen,workFolder,wasLoaded,modelName)
if ~wasLoaded && bdIsLoaded(modelName), close_system(modelName,0); end
Simulink.fileGenControl('setConfig','config',fileGen);
path(previousPath);
added = setdiff(evalin('base','who'),baseBefore);
if ~isempty(added), evalin('base',['clear ' strjoin(added(:).',' ')]); end
if isfolder(workFolder), try, rmdir(workFolder,'s'); catch, end, end
end
