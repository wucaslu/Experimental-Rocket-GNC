function report = checkAirbrakeActuator(outputDirectory)
%CHECKAIRBRAKEACTUATOR Physical airbrake servo set apart from Control (ACT-05).
% The Actuator block slews at Rocket.AirbrakeMaxLevelRate, the physical
% servo; Control keeps its own assumption in Airbrake.MaxLevelRate (0 for
% the servo = Control's value, the default). Five flights of the Calisto
% airbrake scenario (Canario Mach x deployment table), pad to ignition + 35 s
% (past apogee, which is all the airbrake acts on):
%   A  defaults: mode 5, servo 0 (= Control's 0.2 /s);
%   B  servo set explicitly to Control's rate;
%   C  mode 5, servo at half Control's rate;
%   D  mode 4 (MPC, whose own actuator proxy runs at Control's rate), servo at
%      half Control's rate: the mismatch the Guidance_diagnostics assertion
%      used to make impossible to configure;
%   E  mode 5, servo explicit at 0.2 /s, Control's assumed rate halved.
% Checks:
%   S1 B equals A sample for sample (0 means Control's rate);
%   S2 C completes, its realized slew reaches the servo rate and never
%      exceeds it, and its deployment differs from A;
%   S3 D completes without Airbrake:InconsistentActuatorSettings, deploys,
%      and its realized slew stays within the servo rate;
%   S4 E equals A: changing Control's assumption leaves the physical servo
%      (and mode 5, which does not read it) unchanged;
%   S5 the Control settings of C and D are the nominal ones apart from the
%      law mode: the servo setting lives only in Rocket;
%   S6 the model file is not modified.
% report = checkAirbrakeActuator(outputDirectory) also writes
% airbrake-actuator-checks.json there. Runtime: about 2-4 min.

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
assert(nominal.Airbrake.Enabled == 1 && nominal.Airbrake.ControlLawMode == 5 && ...
    nominal.Rocket.AirbrakeMaxLevelRate == 0 && nominal.Rocket.UseCdLookup == 1, ...
    'ActuatorCheck:Configuration','Expected the Calisto airbrake scenario with mode 5 and the default servo.');
controlRate = nominal.Airbrake.MaxLevelRate;
servoRate = controlRate/2;
stop = nominal.Rocket.IgnitionTime + 35;
Ts = nominal.Airbrake.Ts;

cases = struct('Id',{'A','B','C','D','E'},'Mode',{5,5,5,4,5}, ...
    'Servo',{0,controlRate,servoRate,servoRate,controlRate}, ...
    'ControlRate',{controlRate,controlRate,controlRate,controlRate,controlRate/2});
flights = struct();
for k = 1:numel(cases)
    c = cases(k); vars = nominal;
    vars.Airbrake.ControlLawMode = c.Mode;
    vars.Airbrake.MaxLevelRate = c.ControlRate;
    vars.Rocket.AirbrakeMaxLevelRate = c.Servo;
    [flights.(c.Id), message] = fly(modelName,vars,stop);
    flights.(c.Id).Message = message;
    flights.(c.Id).Vars = vars;
    fprintf('Case %s (mode %d, servo %.3g /s, Control %.3g /s): %s\n',c.Id,c.Mode,c.Servo, ...
        c.ControlRate,ternary(isempty(message),'completed',message));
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

%% S5 the servo setting lives only in Rocket
same = @(r) isequal(rmfield(r.Vars.Airbrake,'ControlLawMode'),rmfield(nominal.Airbrake,'ControlLawMode')) && ...
    isequal(rmfield(r.Vars.Rocket,'AirbrakeMaxLevelRate'),rmfield(nominal.Rocket,'AirbrakeMaxLevelRate'));
add('S5','C and D: Control settings nominal apart from the mode; Rocket nominal apart from the servo', ...
    double(same(C)) + double(same(D)),2,'== 2',same(C) && same(D),'settings snapshots');

%% S6 model untouched
shaAfter = fileSha256(modelFile);
ok6 = strcmp(shaBefore,shaAfter) && strcmp(get_param(modelName,'Dirty'),'off');
add('S6','model file unchanged and not dirty',double(~ok6),0,'== 0',ok6,shaAfter(1:12));

%% INFO
apogee = @(r) max(-r.State(:,3));
for id = {'A','C','D'}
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
r = struct('State',[],'Control',[],'Level',[]);
if isempty(message)
    r.State = squeezeRows(out.RocketPlantState);
    r.Control = squeezeRows(out.AirbrakeControl);
    r.Level = r.Control(:,11);
end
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
