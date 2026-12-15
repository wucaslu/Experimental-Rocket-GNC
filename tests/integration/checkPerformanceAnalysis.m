function report = checkPerformanceAnalysis(outputDirectory)
%CHECKPERFORMANCEANALYSIS Performance Analysis error signals (PA-01, PA-02, PA-03, PA-07).
% The block reports every error as estimate minus truth, with units in the
% output names: 1 att_error_deg = 2*vec(q_true^-1 (x) q_nav) in degrees and
% body axes (the rotation from the true to the estimated body, minus the
% MEKF error state), 2 att_angle_deg, 3 v_error_NED_mps, 4 p_error_NED_m
% (NED, the covariance frame), 5-6 bg_error_radps and ba_error_mps2 (bias
% estimate minus the 1 s trailing mean of the effective IMU error the MEKF
% integrates before its bias correction: calibrated measurement, gyro also
% minus the MEKF's g-sensitivity compensation G*(f - ba), minus the true rate
% or specific force), 7-8 the same against the sensor model's additive bias
% (diagnostic).
% Block code, extracted from the saved model (no simulation):
%   B1 outputs unchanged when either or both quaternions change sign;
%   B2 known rotations of 1, 30 and 179 deg: angle and (360/pi) sin(theta/2) axis;
%   B3 q_true = q_nav (x) deltaQuat(dtheta), the MEKF error injection:
%      attitude error = minus the error state (exactly minus vec of the
%      injected quaternion; minus dtheta to first order);
%   B4 velocity and position: Navigation minus truth, Up sign flipped;
%   B5 effective IMU error: raw minus truth with the calibration and the
%      g-sensitivity compensation off; navCalibrationCorrect minus truth with
%      a non-identity calibration; minus G*(f - ba) with the compensation on;
%   B6 both trailing means: round(1/Sensor.Ts) equal taps summing to 1, per
%      channel, inherited sample time.
% One nominal IREC flight (rocketPlantMain defaults, pad to ignition + 40 s)
% with the block's inputs and outputs logged:
%   S1 attitude angle = 2 acos|q_true . q_nav|, the Monte Carlo metric;
%   S2 attitude vector = 2 vec(q_true^-1 (x) q_nav) from the logged quaternions;
%   S3 velocity and position = (Navigation - truth) .* [1 1 -1];
%   S4 bias errors = estimate - filter(1 s mean, effective error) with the
%      default settings (calibration disabled, g-sensitivity compensation on
%      with MEKF.gyro_gsens_matrix), diagnostics = estimate - additive bias;
%   S5 the model file is not modified.
% INFO: pad and coast RMS per axis of the bias errors against the effective
% error and against the additive bias (the PA-02 comparison), and of the
% effective error's 1 s mean itself.
% report = checkPerformanceAnalysis(outputDirectory) also writes
% performance-analysis-checks.json there. Runtime: about 2 min.

if nargin < 1, outputDirectory = ''; end
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
modelName = 'NavigationRocketPlant';
modelFile = fullfile(root,'models',[modelName '.slx']);
pa = [modelName '/Performance Analysis'];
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

%% Block code
codeFolder = fullfile(workFolder,'code'); mkdir(codeFolder);
charts = {'Navigation Errors','NavigationErrors';'IMU Effective Error','ImuEffectiveError'};
for k = 1:size(charts,1)
    chart = sfroot().find('-isa','Stateflow.EMChart','Path',[pa '/' charts{k,1}]);
    assert(numel(chart) == 1,'PACheck:Block','Block %s not found.',charts{k,1});
    fid = fopen(fullfile(codeFolder,[charts{k,2} '.m']),'w'); fwrite(fid,chart.Script); fclose(fid);
end
addpath(codeFolder);
rngBefore = rng; rng(7);
unitQ = @() unitVector(randn(4,1));

% B1 sign invariance
d1 = 0;
for trial = 1:20
    qt = unitQ(); qn = unitQ();
    ref = cell(1,4); [ref{:}] = NavigationErrors(qt,qn,randn(3,1),randn(3,1),randn(3,1),randn(3,1));
    for s = [1 -1; -1 1; -1 -1].'
        [a,g] = NavigationErrors(s(1)*qt,s(2)*qn,zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1));
        d1 = max([d1; abs(a - ref{1}); abs(g - ref{2})]);
    end
end
add('B1','attitude error and angle with either or both quaternions negated [deg]',d1,0,'<= 1e-12', ...
    d1 <= 1e-12,'20 random pairs');

% B2 known rotations
d2 = 0;
for theta = [1 30 179]
    qt = unitQ(); ax = unitVector(randn(3,1));
    dq = [ax*sind(theta/2); cosd(theta/2)];
    qn = quatMultiply(qt,dq);
    [a,g] = NavigationErrors(qt,qn,zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1));
    d2 = max([d2; abs(g - theta); abs(a - (360/pi)*sind(theta/2)*ax)]);
end
add('B2','known rotations 1/30/179 deg: angle and 2 sin(theta/2) axis [deg]',d2,0,'<= 1e-9', ...
    d2 <= 1e-9,'q_nav = q_true (x) dq');

% B3 minus the MEKF error state
qn = unitQ(); dtheta = [1e-3; -2e-3; 5e-4];
dqInj = deltaQuat(dtheta); dqInj = dqInj/norm(dqInj);
qt = quatNormalize(quatMultiply(qn,dqInj));
a = NavigationErrors(qt,qn,zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1));
d3a = max(abs(a + (360/pi)*sign(dqInj(4))*dqInj(1:3)));
d3b = max(abs(a + rad2deg(dtheta)))/max(abs(rad2deg(dtheta)));
add('B3a','q_true = q_nav (x) deltaQuat(dtheta): error + (360/pi) vec(dq) [deg]',d3a,0,'<= 1e-10', ...
    d3a <= 1e-10,'injectError convention');
add('B3b','same: |error + dtheta| / |dtheta| (first order)',d3b,0,'<= 1e-5',d3b <= 1e-5,'dtheta 2e-3 rad');

% B4 NEU to NED
vt = randn(3,1); vn = randn(3,1); pt = 1e3*randn(3,1); pn = pt + randn(3,1);
[~,~,ve,pe] = NavigationErrors(unitQ(),unitQ(),vt,vn,pt,pn);
d4 = max(abs([ve - (vn - vt).*[1;1;-1]; pe - (pn - pt).*[1;1;-1]]));
add('B4','velocity and position: (Navigation - truth) .* [1 1 -1]',d4,0,'<= 1e-12',d4 <= 1e-12,'random');

% B5 effective IMU error
yg = 0.1*randn(3,1); ya = 9.8*randn(3,1); wt = yg + 1e-3*randn(3,1); ft = ya + 0.1*randn(3,1);
ban = 0.05*randn(3,1);
C0 = navCalibrationIdentity();
M0 = struct('gyro_gsens_compensation',false,'gyro_gsens_matrix',zeros(3));
M1 = struct('gyro_gsens_compensation',true,'gyro_gsens_matrix',2e-4*randn(3));
[ge,ae] = ImuEffectiveError(yg,ya,wt,ft,ban,C0,M0);
d5a = max(abs([ge - (yg - wt); ae - (ya - ft)]));
C1 = C0; C1.Enabled = true;
C1.Gyro.Bias = [1e-3; -2e-3; 5e-4]; C1.Acc.Bias = [0.05; -0.02; 0.1];
C1.Acc.K = diag([1.01 0.99 1.002]); C1.Gyro.K = diag([0.998 1.003 1.001]);
C1.Rotation = expm(skew(deg2rad([0.5; -0.3; 0.2])));
[ge1,ae1] = ImuEffectiveError(yg,ya,wt,ft,ban,C1,M0);
[wc,fc] = navCalibrationCorrect(yg,ya,zeros(3,1),C1);
d5b = max(abs([ge1 - (wc - wt); ae1 - (fc - ft)]));
moved = max(abs([ge1 - ge; ae1 - ae]));
[ge2,ae2] = ImuEffectiveError(yg,ya,wt,ft,ban,C1,M1);
d5c = max(abs([ge2 - (wc - M1.gyro_gsens_matrix*(fc - ban) - wt); ae2 - (fc - ft)]));
add('B5a','effective error, calibration and compensation off: raw - truth',d5a,0,'== 0',d5a == 0,'navCalibrationIdentity');
add('B5b','effective error, calibration on: navCalibrationCorrect - truth (and differs from raw)', ...
    [d5b moved],[0 NaN],'<= 1e-12, > 1e-6',d5b <= 1e-12 && moved > 1e-6,'biases, scale, 0.6 deg rotation');
add('B5c','effective error, compensation on: gyro also minus G*(f - ba_nav)',d5c,0,'<= 1e-12',d5c <= 1e-12, ...
    'MEKF g-sensitivity compensation (NAV-30)');

% B6 the trailing means
taps = round(1/nominal.Sensor.Ts); d6 = 0; ok6 = true;
Sensor = nominal.Sensor; %#ok<NASGU> evaluated in the coefficient expressions
for b = {'Gyro 1 s Mean','Accel 1 s Mean'}
    blk = [pa '/' b{1}];
    h = eval(get_param(blk,'Coefficients'));
    d6 = max([d6, abs(sum(h) - 1), max(h) - min(h)]);
    ok6 = ok6 && numel(h) == taps && strcmp(get_param(blk,'InputProcessing'),'Elements as channels (sample based)') && ...
        strcmp(get_param(blk,'SampleTime'),'-1');
end
rng(rngBefore);
add('B6','both 1 s means: taps, |sum - 1|, tap spread',[taps d6],[1/nominal.Sensor.Ts 0], ...
    'taps = 1/Ts, <= 1e-12',ok6 && d6 <= 1e-12,'Discrete FIR, elements as channels');

%% One flight with the block's signals logged
stop = nominal.Rocket.IgnitionTime + 40;
in = Simulink.SimulationInput(modelName);
in = in.setModelParameter('InitFcn','','FastRestart','off','LoadExternalInput','off', ...
    'CaptureErrors','on','ReturnWorkspaceOutputs','on','StartTime','0','StopTime',num2str(stop,17));
wsInfo = whos(get_param(modelName,'ModelWorkspace')); wsNames = {wsInfo.name};
for name = fieldnames(nominal).'
    if ismember(name{1},wsNames), in = in.setVariable(name{1},nominal.(name{1}),'Workspace',modelName);
    else, in = in.setVariable(name{1},nominal.(name{1})); end
end
ls = Simulink.Simulation.LoggingSpecification;
ports = {'Performance Analysis',1:8; 'Enviroment',[1 2 3 5 6]; 'Sensors',[1 2 7 8]; 'GNC/Navigation',1:5};
for b = 1:size(ports,1)
    for p = ports{b,2}, addSignalsToLog(ls,[modelName '/' ports{b,1}],p); end
end
in = in.setLoggingSpecification(ls);
out = sim(in);
assert(isempty(out.ErrorMessage),'PACheck:Simulation','%s',out.ErrorMessage);
[t,state] = rowsOf(out.RocketPlantState);
L = logged(out.logsout,modelName,t);
qt = L('Enviroment',1); qn = L('GNC/Navigation',1);
qt = qt./vecnorm(qt,2,2); qn = qn./vecnorm(qn,2,2);
n = numel(t);

% S1 angle against the Monte Carlo metric
angleRef = rad2deg(2*acos(min(1,abs(sum(qt.*qn,2)))));
s1 = max(abs(L('Performance Analysis',2) - angleRef));
add('S1','attitude angle vs 2 acos|q_true . q_nav| [deg]',s1,0,'<= 1e-6',s1 <= 1e-6,'rocketMonteCarloMetrics form');

% S2 attitude vector
ref = zeros(n,3);
for k = 1:n
    dq = quatMultiply([-qt(k,1:3).'; qt(k,4)],qn(k,:).');
    if dq(4) < 0, dq = -dq; end
    ref(k,:) = (360/pi)*dq(1:3).';
end
s2 = max(abs(L('Performance Analysis',1) - ref),[],'all');
add('S2','attitude vector vs 2 vec(q_true^-1 (x) q_nav) [deg]',s2,0,'<= 1e-9',s2 <= 1e-9,'logged quaternions');

% S3 velocity and position
D = [1 1 -1];
s3 = max(abs([L('Performance Analysis',3) - (L('GNC/Navigation',2) - L('Enviroment',6)).*D, ...
    L('Performance Analysis',4) - (L('GNC/Navigation',3) - L('Enviroment',5)).*D]),[],'all');
add('S3','velocity and position vs (Navigation - truth) .* [1 1 -1]',s3,0,'<= 1e-12',s3 <= 1e-12,'logged NEU signals');

% S4 bias errors
assert(~nominal.NavCalibration.Enabled,'PACheck:Calibration','Expected the default (disabled) calibration.');
h = ones(1,taps)/taps;
bg = L('GNC/Navigation',4); ba = L('GNC/Navigation',5);
gyroSeen = L('Sensors',1);
if nominal.MEKF.gyro_gsens_compensation
    gyroSeen = gyroSeen - (L('Sensors',2) - ba)*nominal.MEKF.gyro_gsens_matrix.';
end
gyroEff = filter(h,1,gyroSeen - L('Enviroment',2));
accEff = filter(h,1,L('Sensors',2) - L('Enviroment',3));
s4 = max(abs([L('Performance Analysis',5) - (bg - gyroEff), L('Performance Analysis',6) - (ba - accEff), ...
    L('Performance Analysis',7) - (bg - L('Sensors',7)), L('Performance Analysis',8) - (ba - L('Sensors',8))]),[],'all');
add('S4','bias errors vs estimate - 1 s mean(effective error); diagnostics vs estimate - additive bias',s4,0, ...
    '<= 1e-12',s4 <= 1e-12,'logged sensor, truth and Navigation signals');

% S5 model untouched
shaAfter = fileSha256(modelFile);
ok5 = strcmp(shaBefore,shaAfter) && strcmp(get_param(modelName,'Dirty'),'off');
add('S5','model file unchanged and not dirty',double(~ok5),0,'== 0',ok5,shaAfter(1:12));

%% INFO: the PA-02 comparison
ignition = nominal.Rocket.IgnitionTime;
burnout = ignition + nominal.Rocket.Motor.StaticFire.Time(end);
[~,kApogee] = max(-state(:,3));
windows = {'pad',t > ignition - 10 & t < ignition - 1; 'coast',t >= burnout & t <= t(kApogee)};
rms3 = @(x,m) sqrt(mean(x(m,:).^2,1));
for w = 1:size(windows,1)
    m = windows{w,2};
    add(sprintf('I%d',2*w-1),sprintf('%s RMS per axis: gyro bias error vs effective, vs additive, effective 1 s mean [deg/h]',windows{w,1}), ...
        rad2deg([rms3(L('Performance Analysis',5),m), rms3(L('Performance Analysis',7),m), rms3(gyroEff,m)])*3600, ...
        NaN,'info',[],'body x y z for each');
    add(sprintf('I%d',2*w),sprintf('%s RMS per axis: accel bias error vs effective, vs additive, effective 1 s mean [m/s^2]',windows{w,1}), ...
        [rms3(L('Performance Analysis',6),m), rms3(L('Performance Analysis',8),m), rms3(accEff,m)], ...
        NaN,'info',[],'body x y z for each');
end
att = L('Performance Analysis',2);
add('I5','attitude angle at ignition, max in coast, at apogee [deg]', ...
    [att(find(t >= ignition,1)) max(att(windows{2,2})) att(kApogee)],NaN,'info',[],'truth apogee');

%% Report
resultList = {rows.Result}; failed = strcmp(resultList,'FAIL');
report = struct('Passed',~any(failed),'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'PassCount',nnz(strcmp(resultList,'PASS')),'FailCount',nnz(failed), ...
    'InfoCount',nnz(strcmp(resultList,'INFO')),'Checks',rows);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    fid = fopen(fullfile(outputDirectory,'performance-analysis-checks.json'),'w');
    assert(fid >= 0,'PACheck:Output','Cannot write the JSON report.');
    fwrite(fid,jsonencode(report,'PrettyPrint',true)); fclose(fid);
end
fprintf('Performance Analysis checks: %d PASS, %d FAIL, %d INFO\n', ...
    report.PassCount,report.FailCount,report.InfoCount);
assert(report.Passed,'PACheck:Failed','Performance Analysis checks failed: %s.', ...
    strjoin(unique({rows(failed).Id},'stable'),', '));

    function add(id,name,value,expected,tolerance,passed,source)
        if isempty(passed), result = 'INFO'; elseif passed, result = 'PASS'; else, result = 'FAIL'; end
        rows(end+1) = struct('Id',id,'Name',name,'Value',value,'Expected',expected, ...
            'Tolerance',tolerance,'Result',result,'Source',source);
        fprintf('%s %s %s: value %s, expected %s (%s)\n',result,id,name, ...
            mat2str(value,6),mat2str(expected,6),tolerance);
    end
end

function L = logged(ds,modelName,t)
% Accessor L(block,port) for the logged output ports, on the plant time base.
keys = cell(ds.numElements,1);
for k = 1:ds.numElements
    e = ds.getElement(k); keys{k} = sprintf('%s:%d',e.BlockPath.getBlock(1),e.PortIndex);
end
L = @portValues;
    function v = portValues(block,p)
        k = find(strcmp(keys,sprintf('%s/%s:%d',modelName,block,p)),1);
        assert(~isempty(k),'PACheck:Log','%s port %d was not logged.',block,p);
        [tt,v] = rowsOf(ds.getElement(k).Values);
        assert(numel(tt) == numel(t) && max(abs(tt - t)) < 1e-9,'PACheck:TimeBase', ...
            '%s port %d is not on the plant time base.',block,p);
    end
end

function [t,X] = rowsOf(ts)
% Time and samples [n x width] of a timeseries.
t = double(ts.Time(:)); raw = double(ts.Data);
if ts.IsTimeFirst
    X = reshape(raw,numel(t),[]);
else
    X = reshape(permute(raw,[ndims(raw),1:ndims(raw)-1]),numel(t),[]);
end
end

function v = unitVector(v)
v = v/norm(v);
end

function S = skew(w)
S = [0 -w(3) w(2); w(3) 0 -w(1); -w(2) w(1) 0];
end

function vars = buildNominal(root) %#ok<INUSD> used inside evalc
% Initialized default (IREC) snapshot in this workspace, as checkAirbrakeActuator.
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
