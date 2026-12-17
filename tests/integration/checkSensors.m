function report = checkSensors(outputDirectory)
%CHECKSENSORS Isolated checks of the NavigationRocketPlant Sensors subsystem.
% report = checkSensors() copies NavigationRocketPlant/Sensors into a
% temporary harness model, drives it with From Workspace truth and checks it
% against sensorSettings.m: deterministic error law (with gyro g-sensitivity),
% nonlinearity bound, saturation, quantization, IMU geometry, latency, error
% profiles and scenarios, white/pink/Brown noise statistics, GNSS error
% statistics, GNSS fault/latency flags, the GNSS dynamics limit, the GNSS
% Doppler velocity output (review item NAV-20) and the optional
% temperature-dependent errors (review item SEN-21).
% report = checkSensors(outputDirectory) also writes sensors-checks.json.
%
% The production model is loaded but never modified or saved; it is closed
% again if it was not loaded before. The harness, its cache and generated
% code live in a temporary folder that is removed on exit. Settings come from
% rocketPlantMain.m run in the base workspace (the GNSS state bus object must
% live there); base variables that did not exist before are cleared on exit.
% Noise seeds are fixed, so results are deterministic. Rows marked INFO are
% reported but never fail. Runtime is about a minute (about 18,000 s of
% simulated sensor time). Navigation.slx carries its own copy of the Sensors
% subsystem; only NavigationRocketPlant's copy is exercised here.

if nargin<1
    outputDirectory = '';
end
navigationDirectory = fileparts(fileparts(fileparts(mfilename('fullpath'))));
modelName = 'NavigationRocketPlant';
harnessName = 'checkSensorsHarness';
previousPath = path;
previousFolder = pwd;
baseBefore = evalin('base','who');
fileGenConfig = Simulink.fileGenControl('getConfig');
modelWasLoaded = bdIsLoaded(modelName);
workFolder = tempname;
mkdir(workFolder);
% Capture the state to restore now: an exiting function's variables are
% already destroyed when onCleanup runs.
restore = struct('HarnessName',harnessName,'ModelName',modelName, ...
    'ModelWasLoaded',modelWasLoaded,'FileGenConfig',fileGenConfig, ...
    'PreviousFolder',previousFolder,'WorkFolder',workFolder, ...
    'BaseBefore',{baseBefore},'PreviousPath',previousPath);
cleanup = onCleanup(@() restoreState(restore)); %#ok<NASGU>
rows = struct('Id',{},'Name',{},'Value',{},'Expected',{},'Tolerance',{}, ...
    'Result',{},'Source',{});

% Initialization; the model's PostLoadFcn expects the Navigation folder.
cd(navigationDirectory);
Simulink.fileGenControl('set','CacheFolder',workFolder, ...
    'CodeGenFolder',workFolder,'createDir',true);
evalin('base',sprintf('run(''%s'');', ...
    strrep(fullfile(navigationDirectory,'scripts','initialization','rocketPlantMain.m'),'''','''''')));
S0 = evalin('base','Sensor');
% The temperature model (SEN-21) is off by default since 2026-12-14 (on
% from 2026-12-11). The groups below test each error term alone, so it is
% switched off here in any case; group T checks the default and tests the
% model on and off.
thermalDefault = S0.Thermal;
S0.Thermal.Enabled = 0;
G0 = evalin('base','GNSSConfig');
LLA0 = evalin('base','LLA0');
pinkNumerator = evalin('base','pinkFilterNumerator');
pinkDenominator = evalin('base','pinkFilterDenominator');
buildHarness();
sensors = {'Gyro','Acc','Mag'};
allSensors = [sensors {'Baro'}];
outIndex = struct('Gyro',1,'Acc',2,'Mag',4,'Baro',3);

%% Deterministic transfer, nonlinearity, limits and geometry (3 s)
S = S0;
for k=1:numel(allSensors), S = zeroNoise(S,allSensors{k},{'White','Pink','Brown'}); end
t = (0:0.02:3).';
w = repmat([0.5 -1 3],numel(t),1);  w(t>=2,:) = repmat([40 -40 10],nnz(t>=2),1);
f = repmat([1 2 150],numel(t),1);   f(t>=2,:) = repmat([-2500 2500 0],nnz(t>=2),1);
B = repmat([2e-5 3e-6 4e-5],numel(t),1); B(t>=2,:) = repmat([2e-3 -2e-3 0],nnz(t>=2),1);
P = 85000*ones(numel(t),1); P(t>=1) = 500; P(t>=2) = 130000;
Gt = repmat([0 0 LLA0(3) 0 0 0],numel(t),1);
o = runHarness(S,G0,t,w,f,P,Gt,B,'3');
yw = o.y{1}; yf = o.y{2}; yP = o.y{3}; yB = o.y{4};
i1 = find(t>=0.5,1);
[ew,qw] = expectDeterministic(S.Gyro,w(i1,:).',f(i1,:).');
[ef,qf] = expectDeterministic(S.Acc,f(i1,:).');
[eB,qB] = expectDeterministic(S.Mag,B(i1,:).');
dw = max(abs(yw(:,i1)-ew)); df = max(abs(yf(:,i1)-ef)); dB = max(abs(yB(:,i1)-eB));
add('S1','Gyro output = Q(OR u + SF.*OR u + (NL OR u).^2 + b + G f) [rad/s]',dw,0,'<= q/2', ...
    dw<=qw/2+1e-12,'block law incl. g-sensitivity');
add('S2','Accel output, same law [m/s^2]',df,0,'<= q/2',df<=qf/2+1e-12,'block law');
add('S3','Mag output, same law [T]',dB,0,'<= q/2',dB<=qB/2+1e-15,'block law');
dP = abs(yP(i1)-(85000+S.Baro.Bias));
add('S4','Baro output = P + bias [Pa]',dP,0,'<= q/2',dP<=S.Baro.Quant/2+1e-9,'block law');
% The block squares (NLScaleFactor*u); settings must make that k*u^2/FS so
% the error at full scale equals the datasheet bound k*FS (SEN-01).
for k=1:numel(sensors)
    X = S0.(sensors{k});
    atFullScale = (X.NLScaleFactor*X.UpperLim)^2;
    bound = NaN;
    if isfield(X,'NonLinearity'), bound = X.NonLinearity*X.UpperLim; end
    add('S5',sprintf('%s nonlinearity error at full scale vs NonLinearity*FS',sensors{k}), ...
        atFullScale,bound,'rel 1e-9',abs(atFullScale-bound)<=1e-9*max(bound,eps), ...
        'datasheet %FS bound');
end
i3 = find(t>=2.5,1);
add('S7','Gyro saturates at UpperLim [rad/s]',max(abs(yw(:,i3))),S.Gyro.UpperLim,'<= limit', ...
    max(abs(yw(:,i3)))<=S.Gyro.UpperLim+1e-12 && max(abs(yw(:,i3)))>=S.Gyro.UpperLim-qw,'BMI088 range');
add('S8','Accel saturates at UpperLim [m/s^2]',max(abs(yf(:,i3))),S.Acc.UpperLim,'<= limit', ...
    max(abs(yf(:,i3)))<=S.Acc.UpperLim+1e-12 && max(abs(yf(:,i3)))>=S.Acc.UpperLim-qf, ...
    'BMI088 +/-24 g range');
add('S9','Mag saturates at UpperLim [T]',max(abs(yB(:,i3))),S.Mag.UpperLim,'<= limit', ...
    max(abs(yB(:,i3)))<=S.Mag.UpperLim+1e-15,'LIS3MDL range');
i2 = find(t>=1.5,1);
add('S10','Baro low limit with truth 500 Pa [Pa]',yP(i2),S.Baro.LowerLim,'== limit', ...
    abs(yP(i2)-S.Baro.LowerLim)<1e-9,'MS5611 10 mbar (SEN-07)');
add('S11','Baro high limit with truth 130000 Pa [Pa]',yP(i3),S.Baro.UpperLim,'== limit', ...
    abs(yP(i3)-S.Baro.UpperLim)<1e-9,'MS5611 1200 mbar (SEN-07)');
k1 = find(t>=1,1);
expectedStep = min(max(500+S.Baro.Bias,S.Baro.LowerLim),S.Baro.UpperLim);
add('S12','Baro responds in the same sample as a truth step [Pa]',yP(k1),expectedStep, ...
    'same tick',abs(yP(k1)-expectedStep)<1e-9 && yP(k1)~=yP(k1-1),'no baro delay block');
add('S13','Gyro LSB [deg/s]',rad2deg(S0.Gyro.Quant),1/16.384,'rel 1e-12', ...
    abs(rad2deg(S0.Gyro.Quant)*16.384-1)<1e-12,'BMI088 16.384 LSB/(deg/s)');
add('S14','Accel LSB [mg]',S0.Acc.Quant/9.80665*1000,1000/1365,'rel 1e-12', ...
    abs(S0.Acc.Quant/9.80665*1365-1)<1e-12,'BMI088 1365 LSB/g at +/-24 g');
add('S15','Baro LSB [Pa]',S0.Baro.Quant,1,'== 1',S0.Baro.Quant==1, ...
    'MS5611 compensated output 0.01 mbar (SEN-09)');
add('S16','gyro_bias output = Bias with Brown off [rad/s]',max(abs(o.y{7}(:,i1)-S.Gyro.Bias)),0, ...
    '1e-15',max(abs(o.y{7}(:,i1)-S.Gyro.Bias))<1e-15,'structure');
add('S17','acc_bias output = Bias with Brown off [m/s^2]',max(abs(o.y{8}(:,i1)-S.Acc.Bias)),0, ...
    '1e-15',max(abs(o.y{8}(:,i1)-S.Acc.Bias))<1e-15,'structure');
% Geometry (SEN-08, SEN-20): OR = (I+N)*R, so its polar factors must be the
% symmetric non-orthogonality I+N and the exact mounting rotation R.
for k=1:numel(sensors)
    X = S0.(sensors{k});
    [U,Psym] = polarFactors(X.OR);
    add('S18',sprintf('%s rotation angle of OR (polar) vs MisalignmentAngle [deg]',sensors{k}), ...
        rad2deg(rotationAngle(U)),rad2deg(X.MisalignmentAngle),'abs 1e-9 rad', ...
        abs(rotationAngle(U)-X.MisalignmentAngle)<1e-9,'settings label (SEN-08)');
    nonOrth = X.Error.NonOrthogonality; r = X.Error.MountingRotation;
    N = [0 nonOrth(1) nonOrth(2); nonOrth(1) 0 nonOrth(3); nonOrth(2) nonOrth(3) 0];
    geometryError = max([max(abs(Psym-eye(3)-N),[],'all'), ...
        max(abs(U-expm([0 -r(3) r(2); r(3) 0 -r(1); -r(2) r(1) 0])),[],'all')]);
    add('S24',sprintf('%s OR polar factors == (I+N), expm(skew(rotation))',sensors{k}), ...
        geometryError,0,'abs 1e-12',geometryError<1e-12,'sensorBuildErrors (SEN-20)');
end
add('S19','Gyro-accel relative triad rotation [deg]', ...
    rad2deg(rotationAngle(polarFactors(S0.Acc.OR)*polarFactors(S0.Gyro.OR).')), ...
    rad2deg(norm(S0.Acc.Error.PackageRotation-S0.Gyro.Error.PackageRotation)),'info',[], ...
    'shared BMI088 board rotation');
add('S20','Accel OR scale distortion |det(OR)-1|',abs(det(S0.Acc.OR)-1),NaN,'info',[],'derived');
gRowNorm = sqrt(sum(S0.Gyro.GSensitivity.^2,2));
add('S23','Gyro g-sensitivity row norms [deg/s/g] (block law in S1)', ...
    (rad2deg(gRowNorm)*9.80665).',[0.1 0.1 0.1],'rel 1e-12', ...
    max(abs(rad2deg(gRowNorm)*9.80665/0.1-1))<1e-12,'BMI088 0.1 deg/s/g max (SEN-15)');

%% Error profiles and scenario selectors (SEN-04, SEN-05)
add('P1','Default profile and scenario', ...
    double([strcmp(S0.ErrorProfile,'stressed') strcmp(S0.Scenario,'nominal') ...
    ~S0.GPS.EnforceDynamicsLimits]),[1 1 1],'== 1', ...
    strcmp(S0.ErrorProfile,'stressed') && strcmp(S0.Scenario,'nominal') && ...
    ~S0.GPS.EnforceDynamicsLimits,'sensorSettings defaults');
Sc = loadSensorSettings(navigationDirectory,'calibrated','nominal');
calibratedValues = [max(abs(Sc.Acc.ScaleFactor))*100, rad2deg(Sc.Acc.MisalignmentAngle), ...
    max(abs(Sc.Acc.Bias))/9.80665*1000, max(abs(Sc.Gyro.ScaleFactor))*100, ...
    max(abs(Sc.Mag.Bias))*1e6];
add('P2','Calibrated: acc SF %, acc rotation deg, acc bias mg, gyro SF %, mag bias uT', ...
    calibratedValues,[0.3 0.2 2 0.1 0.2],'rel 1e-9', ...
    max(abs(calibratedValues./[0.3 0.2 2 0.1 0.2]-1))<1e-9,'calibrated placeholders');
add('P3','Calibrated profile keeps noise, limits and LSBs', ...
    double(isequal(Sc.Acc.Noise,S0.Acc.Noise) && isequal(Sc.Gyro.Noise,S0.Gyro.Noise) && ...
    Sc.Acc.Quant==S0.Acc.Quant && Sc.Acc.UpperLim==S0.Acc.UpperLim),1,'== 1', ...
    isequal(Sc.Acc.Noise,S0.Acc.Noise) && isequal(Sc.Gyro.Noise,S0.Gyro.Noise) && ...
    Sc.Acc.Quant==S0.Acc.Quant && Sc.Acc.UpperLim==S0.Acc.UpperLim,'profile scope');
Sg = loadSensorSettings(navigationDirectory,'stressed','gnss-dynamics-limit');
add('P4','Scenario gnss-dynamics-limit enforces GNSS limits',double(Sg.GPS.EnforceDynamicsLimits), ...
    1,'== 1',Sg.GPS.EnforceDynamicsLimits,'SensorScenario');
rejected = '';
try
    loadSensorSettings(navigationDirectory,'bogus','nominal');
catch exception
    rejected = exception.identifier;
end
add('P5','Unknown profile is rejected',double(strcmp(rejected,'SensorSettings:ErrorProfile')),1, ...
    '== 1',strcmp(rejected,'SensorSettings:ErrorProfile'),'input validation');

%% Latency settings and Delay-block behaviour (SEN-10)
for k=1:numel(sensors)
    X = S0.(sensors{k});
    expectedSamples = NaN; ok = false;
    if isfield(X,'DelayTime')
        expectedSamples = X.DelayTime/X.Ts;
        ok = X.Delay==round(expectedSamples) && abs(X.Delay*X.Ts-X.DelayTime)<1e-12;
    end
    add('S21',sprintf('%s Delay [samples] = DelayTime/Ts',sensors{k}),X.Delay, ...
        expectedSamples,'integer, exact',ok,'settings units (SEN-10)');
end
baroDelayTime = NaN;
if isfield(S0.Baro,'DelayTime'), baroDelayTime = S0.Baro.DelayTime; end
add('S21','Baro DelayTime is zero (no baro delay block)',baroDelayTime,0,'== 0', ...
    baroDelayTime==0,'settings units (SEN-10)');
S = S0;
for k=1:numel(allSensors), S = zeroNoise(S,allSensors{k},{'White','Pink','Brown'}); end
S.Gyro.DelayTime = 2*S.Gyro.Ts;
S.Gyro.Delay = round(S.Gyro.DelayTime/S.Gyro.Ts);
t = (0:0.02:2).'; n = numel(t);
w = zeros(n,3); w(t>=1,1) = 1;
o = runHarness(S,G0,t,w,zeros(n,3),85000*ones(n,1), ...
    repmat([0 0 LLA0(3) 0 0 0],n,1),zeros(n,3),'2');
firstChange = t(find(abs(o.y{1}(1,:)-o.y{1}(1,1))>S.Gyro.Quant/2,1));
add('S22','Gyro step with DelayTime = 2 Ts appears at [s]',firstChange,1+S.Gyro.DelayTime, ...
    '1e-9',~isempty(firstChange) && abs(firstChange-1-S.Gyro.DelayTime)<1e-9,'Delay block');

%% White, pink and Brown noise (2000 s each, zero truth, quantization off)
T = 2000; t = (0:0.02:T).'; n = numel(t);
z3 = zeros(n,3); Pc = 85000*ones(n,1); Gt = repmat([0 0 LLA0(3) 0 0 0],n,1);
S = noQuantization(S0);
for k=1:numel(allSensors), S = zeroNoise(S,allSensors{k},{'Pink','Brown'}); end
o = runHarness(S,G0,t,z3,z3,Pc,Gt,z3,num2str(T));
whiteSigma = struct('Gyro',S0.Gyro.Noise.White.PSD/sqrt(2*S0.Gyro.Ts), ...
    'Acc',S0.Acc.Noise.White.PSD/sqrt(2*S0.Acc.Ts), ...
    'Mag',S0.Mag.Noise.White.Sigma,'Baro',S0.Baro.Noise.White.Sigma);
for k=1:numel(allSensors)
    name = allSensors{k};
    s = std(o.y{outIndex.(name)},0,2);
    e = whiteSigma.(name)(:).*ones(size(s));
    add('N1',sprintf('%s white std vs datasheet-derived sigma',name),s.',e.', ...
        'rel 2% (n=1e5)',max(abs(s./e-1))<0.02,'datasheet density/RMS');
end
gyroAdev = allanDeviation(o.y{1}(1,:)-S.Gyro.Bias(1),0.02,1);
accAdev = allanDeviation(o.y{2}(1,:)-S.Acc.Bias(1),0.02,1);
add('N2','Gyro Allan deviation at 1 s vs PSD/sqrt(2) [rad/s]',gyroAdev, ...
    S0.Gyro.Noise.White.PSD/sqrt(2),'rel 5%', ...
    abs(gyroAdev/(S0.Gyro.Noise.White.PSD/sqrt(2))-1)<0.05,'BMI088 0.014 deg/s/sqrt(Hz)');
add('N3','Accel x Allan deviation at 1 s vs PSD/sqrt(2) [m/s^2]',accAdev, ...
    S0.Acc.Noise.White.PSD(1)/sqrt(2),'rel 5%', ...
    abs(accAdev/(S0.Acc.Noise.White.PSD(1)/sqrt(2))-1)<0.05,'BMI088 160 ug/sqrt(Hz)');
gyroMean = max(abs(mean(o.y{1}-S.Gyro.Bias,2)));
add('N4','Gyro white mean [rad/s]',gyroMean,0,'< 4 sigma/sqrt(n)', ...
    gyroMean<4*whiteSigma.Gyro/sqrt(n),'zero mean');
C = corrcoef(o.y{2}.');
add('N5','Accel white cross-axis |correlation| max',max(abs(C(~eye(3)))),0,'< 0.02', ...
    max(abs(C(~eye(3))))<0.02,'distinct seeds');
whiteOutputs = o.y;
o2 = runHarness(S,G0,t(1:5001),z3(1:5001,:),z3(1:5001,:),Pc(1:5001),Gt(1:5001,:), ...
    z3(1:5001,:),'100');
add('N6','Re-run reproducibility (fixed seeds), max |diff|', ...
    max(abs(o2.y{2}-whiteOutputs{2}(:,1:size(o2.y{2},2))),[],'all'),0,'== 0', ...
    isequal(o2.y{2},whiteOutputs{2}(:,1:size(o2.y{2},2))),'Seed parameters');

S = noQuantization(S0);
for k=1:numel(allSensors), S = zeroNoise(S,allSensors{k},{'White','Brown'}); end
o = runHarness(S,G0,t,z3,z3,Pc,Gt,z3,num2str(T));
keep = t>=50;
truthOffset = struct('Gyro',0,'Acc',0,'Mag',0,'Baro',85000);
for k=1:numel(allSensors)
    name = allSensors{k};
    y = o.y{outIndex.(name)}(:,keep)-S.(name).Bias(:)-truthOffset.(name);
    s = sqrt(mean(y.^2,2));
    e = S0.(name).Noise.Pink.Sigma(:).*ones(size(s));
    add('N7',sprintf('%s pink RMS vs Pink.Sigma',name),s.',e.','rel 10%', ...
        max(abs(s./e-1))<0.10,'sensorSettings Pink.Sigma');
end
[frequency,psd] = averagedPsd(o.y{2}(1,keep)-S.Acc.Bias(1),0.02,4096);
band = frequency>=0.5 & frequency<=20;
slope = polyfit(log10(frequency(band)),log10(psd(band)),1);
add('N8','Pink PSD log-log slope 0.5-20 Hz (accel x)',slope(1),-1,'+/-0.3', ...
    abs(slope(1)+1)<0.3,'1/f claim in settings');
low = frequency>=0.002 & frequency<=0.05;
lowSlope = polyfit(log10(frequency(low)),log10(psd(low)),1);
add('N9','Pink PSD slope 0.002-0.05 Hz (flat by design)',lowSlope(1),NaN,'info',[], ...
    'settings: not bias instability');
blocks = {'Gyroscope','Accelerometer','Magnetometer','Barometer'};
coefficientError = 0;
for j=1:numel(blocks)
    b = [harnessName '/Sensors/' blocks{j} '/Discrete Transfer Fcn'];
    num = evalin('base',get_param(b,'Numerator'));
    den = evalin('base',get_param(b,'Denominator'));
    coefficientError = max([coefficientError, abs(num-pinkNumerator), abs(den-pinkDenominator)]);
end
add('N10','Model pink filters (4) == settings coefficients',coefficientError,0,'== 0', ...
    coefficientError==0,'sensorSettings pink filter');

S = noQuantization(S0);
for k=1:numel(allSensors), S = zeroNoise(S,allSensors{k},{'White','Pink'}); end
o = runHarness(S,G0,t,z3,z3,Pc,Gt,z3,num2str(T));
ratio = var(diff(o.y{7},1,2),0,2)./(S0.Gyro.Noise.Brown.Sigma.^2*S0.Gyro.Ts);
add('N11','Gyro Brown increment variance / (Sigma^2 Ts)',ratio.',[1 1 1],'rel 2%', ...
    max(abs(ratio-1))<0.02,'sensorSettings Brown');
ratio = var(diff(o.y{8},1,2),0,2)./(S0.Acc.Noise.Brown.Sigma.^2*S0.Acc.Ts);
add('N12','Accel Brown increment variance / (Sigma^2 Ts)',ratio.',[1 1 1],'rel 2%', ...
    max(abs(ratio-1))<0.02,'sensorSettings Brown');
add('N13','gyro_bias output == measured rate with only Brown + Bias', ...
    max(abs(o.y{1}-o.y{7}),[],'all'),0,'1e-12',max(abs(o.y{1}-o.y{7}),[],'all')<1e-12,'structure');
add('N14','Gyro bias drift after 2000 s, one realization [deg/h]', ...
    rad2deg(o.y{7}(:,end)-S.Gyro.Bias).'*3600, ...
    rad2deg(S0.Gyro.Noise.Brown.Sigma.'*sqrt(T))*3600,'info (1 sigma)',[],'settings');

%% White-noise scaling with the sample time (Ts = 0.01 s)
S = noQuantization(S0); S.Ts = 0.01;
for k=1:numel(allSensors)
    S = zeroNoise(S,allSensors{k},{'Pink','Brown'});
    S.(allSensors{k}).Ts = 0.01;
end
S.Gyro.Noise.White.Variance = S.Gyro.Noise.White.PSD.^2/(2*S.Gyro.Ts);
S.Acc.Noise.White.Variance = S.Acc.Noise.White.PSD.^2/(2*S.Acc.Ts);
t1 = (0:0.01:T).'; n1 = numel(t1);
o = runHarness(S,G0,t1,zeros(n1,3),zeros(n1,3),85000*ones(n1,1), ...
    repmat([0 0 LLA0(3) 0 0 0],n1,1),zeros(n1,3),num2str(T));
gyroAdevFast = allanDeviation(o.y{1}(1,:)-S.Gyro.Bias(1),0.01,1);
add('N15','Gyro Allan deviation at 1 s, Ts 0.01 vs 0.02 s',gyroAdevFast,gyroAdev,'rel 5%', ...
    abs(gyroAdevFast/gyroAdev-1)<0.05,'PSD-based white variance');
add('N16','Mag white: ADEV(1 s) ratio Ts 0.01/0.02 (fixed per-sample RMS)', ...
    allanDeviation(o.y{4}(1,:),0.01,1)/allanDeviation(whiteOutputs{4}(1,:),0.02,1), ...
    1/sqrt(2),'info',[],'datasheet RMS at configured ODR');

%% GNSS statistics: 6000 s on the pad, then 6000 s static at 3000 m AGL
T5 = 12000; t = (0:0.02:T5).'; n = numel(t);
Gt = repmat([0 0 LLA0(3) 0 0 0],n,1); Gt(t>=T5/2,3) = LLA0(3)+3000;
o = runHarness(S0,G0,t,zeros(n,3),zeros(n,3),85000*ones(n,1),Gt,zeros(n,3),num2str(T5));
lla = o.y{5}; info = o.y{6};
fresh = info(1,:)>0.5; nFresh = nnz(fresh);
add('G1','Fresh GNSS pulses per second',nFresh/T5,1/G0.Ts,'+/-0.1%', ...
    abs(nFresh/T5*G0.Ts-1)<1e-3,'MAX-M10S 10 Hz');
add('G2','Valid flag on all fresh epochs',mean(info(2,fresh)),1,'== 1', ...
    all(info(2,fresh)==1),'nominal configuration');
add('G3','Age at fresh pulse [s] (Delay = 0)',max(info(4,fresh)),0,'<= 1e-9', ...
    max(info(4,fresh))<=1e-9,'Delay = 0');
add('G4','Maximum age between fixes [s]',max(info(4,:)),G0.Ts-S0.Ts,'<= Ts(GNSS)-Ts(IMU)', ...
    max(info(4,:))<=G0.Ts-S0.Ts+1e-9,'10 Hz / 50 Hz');
geoid = G0.GeoidSeparation;
freshTimes = t(fresh); freshLla = lla(:,fresh);
ned = zeros(3,nFresh);
for k=1:nFresh
    ned(:,k) = gnssLlaToNed([freshLla(1:2,k); freshLla(3,k)-geoid],LLA0);
end
truth = zeros(3,nFresh); truth(3,freshTimes>=T5/2) = -3000;
err = ned-truth;
pad = freshTimes<T5/2; altitude = freshTimes>=T5/2+300;
padStd = std(err(:,pad),0,2); altitudeStd = std(err(:,altitude),0,2);
padExpected = sqrt(G0.Noise.TotalSigma.^2+G0.Multipath.Sigma.^2);
altitudeExpected = G0.Noise.TotalSigma;
add('G5','GNSS NED error std on pad vs sqrt(total^2+multipath^2) [m]',padStd.', ...
    padExpected.','rel 15% (AR tau 60 s)',max(abs(padStd./padExpected-1))<0.15,'sensorSettings GPS');
add('G6','GNSS NED error std at 3000 m AGL vs TotalSigma [m]',altitudeStd.', ...
    altitudeExpected.','rel 15%',max(abs(altitudeStd./altitudeExpected-1))<0.15,'MAX-M10S 1.5 m CEP');
cep = median(sqrt(sum(err(1:2,altitude).^2,1)));
add('G7','Horizontal CEP50 at altitude [m]',cep,G0.PositionAccuracyCEP,'rel 15%', ...
    abs(cep/G0.PositionAccuracyCEP-1)<0.15,'MAX-M10S 1.5 m CEP');
padMean = mean(err(:,pad),2);
add('G8','GNSS NED error mean on pad [m]',padMean.',[0 0 0],'|mean| < 3 std sqrt(2 tau/T)', ...
    all(abs(padMean)<3*padStd*sqrt(2*G0.Correlated.Tau/(T5/2))),'zero mean');
firstFresh = find(fresh,1);
add('G9','Reported sigma (fix_info 5:7) on pad vs model [m]',info(5:7,firstFresh).', ...
    padExpected.','abs 1e-9',max(abs(info(5:7,firstFresh)-padExpected))<1e-9,'structure');
% The receiver model converts exactly on WGS-84 (review item ENV-09): the
% ECEF position of its fix is the tangent-plane point. The onboard inverse
% keeps the flight code's small-area approximation, so the round trip
% carries that error, as it would against a real receiver.
p = [123.4; -567.8; LLA0(3)+2500];
points = [p, [6000; 6000; LLA0(3)], [0; 0; LLA0(3)+3000], [-3000; 8000; LLA0(3)+15000]];
ecefError = 0;
for k=1:size(points,2)
    ecefError = max(ecefError,norm(geodeticToEcef(gnssNeuToLla(points(:,k),LLA0))- ...
        tangentPointEcef(points(:,k),LLA0)));
end
add('G10','Receiver NEU -> LLA exact: ECEF of the fix vs the tangent-plane point [m]', ...
    ecefError,0,'< 1e-6',ecefError<1e-6,'WGS-84 (ENV-09)');
roundTrip = gnssLlaToNed(gnssNeuToLla(p,LLA0),LLA0)-[p(1); p(2); LLA0(3)-p(3)];
add('G13','Onboard LLA -> NED small-area error, 581 m out and 2500 m up [m]', ...
    max(abs(roundTrip)),NaN,'< 0.5',max(abs(roundTrip))<0.5,'flight code (ENV-09)');
add('G11','EGM96 geoid separation used at the site [m]',geoid,NaN,'info',[],'geoidheight');
lag = round(G0.Correlated.Tau/G0.Ts);
x = err(1,altitude)-mean(err(1,altitude));
correlation = sum(x(1+lag:end).*x(1:end-lag))/sum(x.^2);
expectedCorrelation = exp(-1)*G0.Correlated.Sigma(1)^2/G0.Noise.TotalSigma(1)^2;
add('G12','North error autocorrelation at lag tau (altitude)',correlation,expectedCorrelation, ...
    'abs 0.2',abs(correlation-expectedCorrelation)<0.2,'AR(1) tau');

%% GNSS fault and latency scenario (400 s at 500 m AGL)
G = G0; G.Delay = 0.1; G.OutageWindows = [100 110]; G.QualityWindows = [200 210 3];
G.OutlierWindows = [300 300.05 10 0 0]; G.PacketLossProbability = 0.1;
T7 = 400; t = (0:0.02:T7).'; n = numel(t);
Gt = repmat([0 0 LLA0(3)+500 0 0 0],n,1);
o = runHarness(S0,G,t,zeros(n,3),zeros(n,3),85000*ones(n,1),Gt,zeros(n,3),num2str(T7), ...
    gnssPositionInitialize(LLA0,G));
info = o.y{6}; lla = o.y{5}; fresh = info(1,:)>0.5; reason = round(info(8,:));
inWindow = @(a,b) (t>=a & t<b).';
epochs = unique(info(3,:));
observed = 0; lost = 0;
for e = epochs(epochs>20 & epochs<95)
    k = find(info(3,:)==e,1);
    observed = observed+1;
    lost = lost+(bitand(reason(k),16)>0);
end
add('F1','Packet-loss fraction among epochs 20-95 s (p = 0.1)',lost/max(observed,1), ...
    G.PacketLossProbability,'+/-0.05',abs(lost/max(observed,1)-G.PacketLossProbability)<0.05, ...
    'PacketLossProbability');
delivered = fresh & inWindow(20,95);
add('F2','Latency: age at fresh delivery [s]',median(info(4,delivered)),G.Delay,'1e-9', ...
    abs(median(info(4,delivered))-G.Delay)<1e-9,'Delay');
outage = inWindow(100.5,110);
add('F3','Outage: valid = 0 throughout the window',max(info(2,outage)),0,'== 0', ...
    all(info(2,outage)==0),'OutageWindows');
add('F4','Outage: reason bit 2 (or stale bit 32) set',mean(bitand(reason(outage),2)>0),1, ...
    '== 1',all(bitand(reason(outage),2)>0 | bitand(reason(outage),32)>0),'reason mask');
held = max(abs(diff(lla(:,outage),1,2)),[],'all');
add('F5','Outage: position held',held,0,'== 0',held==0,'hold policy');
reacquiring = inWindow(110.2,111.0);
add('F6','Reacquisition after outage: valid = 0 and bit 8 set',mean(info(2,reacquiring)),0, ...
    'valid == 0',all(info(2,reacquiring)==0) && any(bitand(reason(reacquiring),8)>0), ...
    'ReacquisitionTime');
recovered = find(t>=110 & info(2,:).'>0.5,1);
expectedRecovery = 110+G.ReacquisitionTime+G.Delay;
add('F7','First valid fix after the outage [s]',t(recovered),expectedRecovery,'+/-0.05', ...
    ~isempty(recovered) && abs(t(recovered)-expectedRecovery)<=0.05, ...
    'last outage epoch + Ts + ReacquisitionTime + Delay');
add('F8','Stale bit (32) fraction during the outage',mean(bitand(reason(inWindow(100.4,110)),32)>0), ...
    NaN,'info',[],'MaxAge');
degraded = info(5:7,find(fresh & inWindow(200.2,210),1));
nominal = info(5:7,find(fresh & inWindow(150,160),1));
add('F9','Quality window scales the reported sigma',degraded(1)/nominal(1),3,'1e-9', ...
    abs(degraded(1)/nominal(1)-3)<1e-9,'QualityWindows');
outlier = find(fresh.' & t>=300.1 & t<=300.3,1);
outlierNorth = NaN;
if ~isempty(outlier)
    outlierNed = gnssLlaToNed([lla(1:2,outlier); lla(3,outlier)-G.GeoidSeparation],LLA0);
    outlierNorth = outlierNed(1);
end
add('F10','Outlier window adds +10 m North [m]',outlierNorth,10,'+/-4 m (noise)', ...
    abs(outlierNorth-10)<4,'OutlierWindows');

%% GNSS dynamics limit (SEN-05): 3 g for 20-22 s, then 5 g for 50-52 s
T8 = 70; t = (0:0.02:T8).'; n = numel(t);
vUp = 3*9.80665*min(max(t-20,0),2) + 5*9.80665*min(max(t-50,0),2);
Gt = repmat([0 0 LLA0(3)+500 0 0 0],n,1); Gt(:,6) = vUp;
% Datum fields (geoid separation) come from initialization; take the
% scenario's switch from the gnss-dynamics-limit settings.
G = G0; G.EnforceDynamicsLimits = Sg.GPS.EnforceDynamicsLimits;
o = runHarness(S0,G,t,zeros(n,3),zeros(n,3),85000*ones(n,1),Gt,zeros(n,3),num2str(T8), ...
    gnssPositionInitialize(LLA0,G));
info = o.y{6}; reason = round(info(8,:)); epoch = info(3,:);
fresh = info(1,:)>0.5;
dynamicsBit = bitand(reason,4)>0;
belowLimit = fresh & epoch>=15 & epoch<49.95;
add('F11','Dynamics bit never set at 3 g (limit 4 g)',nnz(dynamicsBit(belowLimit)),0,'== 0', ...
    ~any(dynamicsBit(belowLimit)) && all(info(2,belowLimit)==1),'MaxAcceleration');
aboveLimit = fresh & epoch>50.05 & epoch<51.95;
add('F12','At 5 g: fixes invalid with reason bit 4',mean(dynamicsBit(aboveLimit)),1,'== 1', ...
    any(aboveLimit) && all(dynamicsBit(aboveLimit)) && all(info(2,aboveLimit)==0), ...
    'MaxAcceleration');
recovered = find(t>=52 & info(2,:).'>0.5,1);
expectedRecovery = 52+G.Ts+G.ReacquisitionTime;
add('F13','First valid fix after the 5 g window [s]',t(recovered),expectedRecovery,'+/-0.05', ...
    ~isempty(recovered) && abs(t(recovered)-expectedRecovery)<=0.05, ...
    'last tripped epoch + Ts + ReacquisitionTime');
o = runHarness(S0,G0,t,zeros(n,3),zeros(n,3),85000*ones(n,1),Gt,zeros(n,3),num2str(T8));
nominalReason = round(o.y{6}(8,:));
add('F14','Nominal scenario: dynamics bit never set at 5 g',nnz(bitand(nominalReason,4)>0),0, ...
    '== 0',~any(bitand(nominalReason,4)>0),'SensorScenario nominal');

%% GNSS Doppler velocity output (NAV-20): 200 s at 500 m AGL
% 0-100 s constant velocity [5 -3 20] m/s NEU, with an outage at 50-60 s;
% 100-200 s the upward speed ramps at 2 m/s^2. fix_info(9:11) is the NED
% velocity at the acquisition time, fix_info(12) the reported speed sigma
% (-1 when the fix is invalid).
T9 = 200; t = (0:0.02:T9).'; n = numel(t);
vUpTruth = @(tt) 20 + 2*max(tt-100,0);
Gt = repmat([0 0 LLA0(3)+500 5 -3 0],n,1); Gt(:,6) = vUpTruth(t);
G = G0; G.OutageWindows = [50 60];
o = runHarness(S0,G,t,zeros(n,3),zeros(n,3),85000*ones(n,1),Gt,zeros(n,3),num2str(T9), ...
    gnssPositionInitialize(LLA0,G));
info = o.y{6}; fresh = info(1,:)>0.5; epoch = info(3,:);
truthNed = @(tt) [5*ones(1,numel(tt)); -3*ones(1,numel(tt)); -vUpTruth(tt)];
steady = fresh & info(2,:)>0.5 & epoch>=2 & epoch<100;
velocityError = info(9:11,steady) - truthNed(epoch(steady));
velocitySigma = G0.VelocityOutput.Sigma;
add('V1','Velocity error std per NED axis, constant velocity [m/s]', ...
    std(velocityError,0,2).',velocitySigma.','rel 10%', ...
    max(abs(std(velocityError,0,2)./velocitySigma-1))<0.10,'VelocityOutput.Sigma');
add('V1','Velocity error mean per NED axis [m/s]',mean(velocityError,2).',[0 0 0], ...
    '|mean| < 4 sigma/sqrt(N)',all(abs(mean(velocityError,2)) < ...
    4*velocitySigma/sqrt(nnz(steady))),'zero mean, white');
add('V2','Reported speed sigma on valid fixes [m/s]',max(abs(info(12,steady) - ...
    G0.VelocityOutput.ReportedSigma)),0,'== 0',all(info(12,steady) == ...
    G0.VelocityOutput.ReportedSigma),'VelocityOutput.ReportedSigma');
outage = fresh & epoch>=50.05 & epoch<60;
add('V2','Outage: reported speed sigma -1 and velocity zero',double(all(info(12,outage) == -1) && ...
    all(info(9:11,outage) == 0,'all')),1,'== 1',any(outage) && all(info(12,outage) == -1) && ...
    all(info(9:11,outage) == 0,'all'),'invalid fix');
% V3: the velocity output has its own random stream: position is unchanged.
Goff = G; Goff.VelocityOutput.Enabled = 0;
oOff = runHarness(S0,Goff,t,zeros(n,3),zeros(n,3),85000*ones(n,1),Gt,zeros(n,3),num2str(T9), ...
    gnssPositionInitialize(LLA0,Goff));
add('V3','Velocity output off: largest change of the delivered position and fix_info(1:8)', ...
    max([max(abs(oOff.y{5} - o.y{5}),[],'all') max(abs(oOff.y{6}(1:8,:) - info(1:8,:)),[],'all')]), ...
    0,'== 0',isequal(oOff.y{5},o.y{5}) && isequal(oOff.y{6}(1:8,:),info(1:8,:)) && ...
    all(oOff.y{6}(12,fresh) == -1),'rngVel stream');
% V4: lag. Noise-free, LagTau 0 reproduces the truth; LagTau 0.1 s lags the
% 2 m/s^2 ramp by Ts*(1-a)/a, a = 1-exp(-Ts/tau) (58 ms, 0.116 m/s).
Gl = G0; Gl.VelocityOutput.Sigma = zeros(3,1);
oExact = runHarness(S0,Gl,t,zeros(n,3),zeros(n,3),85000*ones(n,1),Gt,zeros(n,3),num2str(T9), ...
    gnssPositionInitialize(LLA0,Gl));
Gl.VelocityOutput.LagTau = 0.1;
oLag = runHarness(S0,Gl,t,zeros(n,3),zeros(n,3),85000*ones(n,1),Gt,zeros(n,3),num2str(T9), ...
    gnssPositionInitialize(LLA0,Gl));
ramp = fresh & epoch>=150;
exactError = max(abs(oExact.y{6}(9:11,ramp) - truthNed(epoch(ramp))),[],'all');
alpha = 1 - exp(-G0.Ts/0.1); rampDelay = G0.Ts*(1-alpha)/alpha;
lagError = mean(oLag.y{6}(11,ramp) + vUpTruth(epoch(ramp)));
add('V4','No lag, no noise: largest velocity error on the ramp [m/s]',exactError,0,'< 1e-9', ...
    exactError < 1e-9,'LagTau = 0');
add('V4','LagTau 0.1 s on a 2 m/s^2 ramp: Down velocity error [m/s]',lagError,2*rampDelay, ...
    'rel 1e-6',abs(lagError/(2*rampDelay)-1) < 1e-6,'first-order lag at the fix epochs');

%% Sensor temperature (SEN-21): die-temperature law and error terms (3 x 8 s)
% Off by default (T1); with Enabled = 0 every new term is exactly 0. On: dT(t) = offset +
% warm-up after power-on + K/km times the height above the site; each IMU
% axis adds BiasPerK*dT + ScaleFactorPerK*dT*(OR u) (the bias also reaches
% the truth bias outputs), the barometer PressurePerK*dT and, with
% OmitSecondOrder, the MS5611 second-order term (data sheet Figure 3).
thermalProfile = [thermalDefault.Enabled thermalDefault.OffsetK thermalDefault.WarmupK ...
    thermalDefault.FlightKPerKm];
add('T1','Temperature model off by default [on, offset K, warm-up K, K/km]',thermalProfile, ...
    [0 10 5 -1],'==',isequal(thermalProfile,[0 10 5 -1]), ...
    'decision 38 (2026-12-14): off by default (on from 2026-12-11, decision 34); offset 10 K when on');
gyroCoefficients = [rad2deg(max(abs(S0.Gyro.Thermal.BiasPerK))) 100*max(abs(S0.Gyro.Thermal.ScaleFactorPerK))];
add('T2','Gyro temperature coefficients [deg/s/K, %/K]',gyroCoefficients,[0.015 0.03],'rel 1e-12', ...
    all(abs(gyroCoefficients./[0.015 0.03]-1)<1e-12),'BMI088 rev 1.9 Table 5 (TCO, TCS)');
accCoefficients = [max(abs(S0.Acc.Thermal.BiasPerK))/9.80665e-3 100*max(abs(S0.Acc.Thermal.ScaleFactorPerK))];
add('T3','Accel temperature coefficients [mg/K, %/K]',accCoefficients,[0.2 0.002],'rel 1e-12', ...
    all(abs(accCoefficients./[0.2 0.002]-1)<1e-12),'BMI088 rev 1.9 Table 4 (TCO, TCS)');
S = S0;
for k=1:numel(allSensors), S = zeroNoise(S,allSensors{k},{'White','Pink','Brown'}); end
S = noQuantization(S);
t = (0:0.02:8).'; n = numel(t);
w = repmat([0.5 -1 3],n,1); f = repmat([1 2 9.8],n,1); P = 85000*ones(n,1);
B = repmat([2e-5 3e-6 4e-5],n,1);
% A height step (0 m, then 1500 m from 3 s): the From Workspace input may land
% one sample late, so the law is checked away from the step and the error
% terms against the logged dT.
h = 1500*(t>=3);
Gt = [zeros(n,2) LLA0(3)+h zeros(n,3)];
oOff = runHarness(S,G0,t,w,f,P,Gt,B,'8');
Son = S;
Son.Thermal.Enabled = 1; Son.Thermal.OffsetK = 12; Son.Thermal.WarmupK = 6;
Son.Thermal.WarmupTauS = 3; Son.Thermal.PowerOnTime = 1; Son.Thermal.FlightKPerKm = -3;
oOn = runHarness(Son,G0,t,w,f,P,Gt,B,'8');
dTe = (12 - 3*h/1000 + 6*(1-exp(-max(t-1,0)/3))).';
logOff = oOff.out.get('sensor_temperature'); logOn = oOn.out.get('sensor_temperature');
dTlog = interp1(logOn.Time(:),logOn.Data(:),t,'nearest').';
awayFromStep = abs(t.'-3) > 0.05;
add('T4','Temperature model off: logged dT [K]',max(abs(logOff.Data(:))),0,'== 0', ...
    max(abs(logOff.Data(:)))==0,'Sensor.Thermal.Enabled = 0');
dLaw = max(abs(dTlog(awayFromStep)-dTe(awayFromStep)));
add('T5','dT law: offset + warm-up + K/km x height [K]',dLaw,0,'1e-12', ...
    dLaw<1e-12,'sensorSettings.m, Sensor.Thermal');
dTe = dTlog;   % the error terms below use the temperature the block produced
X = Son.Gyro; vw = X.OR*w(1,:).';
eGyro = X.Thermal.BiasPerK*dTe + X.Thermal.ScaleFactorPerK.*vw*dTe;
dGyro = max(abs(oOn.y{1}-oOff.y{1}-eGyro),[],'all');
add('T6','Gyro change = BiasPerK*dT + ScaleFactorPerK*dT*(OR w) [rad/s]',dGyro,0,'1e-12', ...
    dGyro<1e-12,'block law');
X = Son.Acc; vf = X.OR*f(1,:).';
eAcc = X.Thermal.BiasPerK*dTe + X.Thermal.ScaleFactorPerK.*vf*dTe;
dAcc = max(abs(oOn.y{2}-oOff.y{2}-eAcc),[],'all');
add('T7','Accel change, same law [m/s^2]',dAcc,0,'1e-11',dAcc<1e-11,'block law');
dBias = max([max(abs(oOn.y{7}-oOff.y{7}-Son.Gyro.Thermal.BiasPerK*dTe),[],'all')/1e-15 ...
    max(abs(oOn.y{8}-oOff.y{8}-Son.Acc.Thermal.BiasPerK*dTe),[],'all')/1e-13]);
add('T8','Truth bias outputs carry BiasPerK*dT (worst / tolerance)',dBias,0,'<= 1', ...
    dBias<=1,'gyro 1e-15 rad/s, accel 1e-13 m/s^2');
dBaro = max(abs(oOn.y{3}-oOff.y{3}-Son.Baro.Thermal.PressurePerK*dTe));
add('T9','Baro change = PressurePerK*dT [Pa]',dBaro,0,'1e-8',dBaro<1e-8,'block law');
Son2 = Son; Son2.Baro.Thermal.OmitSecondOrder = 1; Son2.Thermal.CalibrationTempC = -5;
oOn2 = runHarness(Son2,G0,t,w,f,P,Gt,B,'8');
e2 = ms5611SecondOrderError(-5+dTe,85000);
d2 = max(abs(oOn2.y{3}-oOn.y{3}-e2));
add('T10','Baro with OmitSecondOrder: + MS5611 second-order term [Pa]',d2,0,'1e-6', ...
    d2<1e-6 && min(e2)>50,'MS5611 data sheet Figures 2-3 (die 5.4-9.9 degC here)');
add('T11','Second-order term at 10 degC and 1000.09 mbar [Pa]', ...
    ms5611SecondOrderError(10,100009),88.97,'+/-0.01', ...
    abs(ms5611SecondOrderError(10,100009)-88.97)<0.01,'data sheet example words');

%% Report
results = {rows.Result};
failed = strcmp(results,'FAIL');
report = struct('Passed',~any(failed), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'PassCount',nnz(strcmp(results,'PASS')),'FailCount',nnz(failed), ...
    'InfoCount',nnz(strcmp(results,'INFO')),'Checks',rows);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    fid = fopen(fullfile(outputDirectory,'sensors-checks.json'),'w');
    assert(fid>=0,'SensorsCheck:OutputFile','Cannot write the JSON report.');
    fwrite(fid,jsonencode(report,'PrettyPrint',true));
    fclose(fid);
end
fprintf('Sensors checks: %d PASS, %d FAIL, %d INFO\n', ...
    report.PassCount,report.FailCount,report.InfoCount);
failedIds = unique({rows(failed).Id},'stable');
assert(report.Passed,'SensorsCheck:Failed','Sensors checks failed: %s.', ...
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

    function buildHarness()
        load_system(fullfile(navigationDirectory,'models',[modelName '.slx']));
        if bdIsLoaded(harnessName), close_system(harnessName,0); end
        new_system(harnessName);
        add_block([modelName '/Sensors'],[harnessName '/Sensors']);
        inputs = {'w','f','P','G','B'};
        for i=1:numel(inputs)
            add_block('simulink/Sources/From Workspace',[harnessName '/in_' inputs{i}], ...
                'VariableName',['harnessInput_' inputs{i}],'SampleTime','Sensor.Ts', ...
                'Interpolate','off','OutputAfterFinalValue','Holding final value');
            add_line(harnessName,['in_' inputs{i} '/1'],['Sensors/' num2str(i)]);
        end
        for j=1:8
            add_block('simulink/Sinks/Out1',[harnessName '/out' num2str(j)]);
            add_line(harnessName,['Sensors/' num2str(j)],['out' num2str(j) '/1']);
        end
        set_param(harnessName,'SolverType','Fixed-step','Solver','FixedStepDiscrete', ...
            'FixedStep','auto','SaveOutput','on','OutputSaveName','yout', ...
            'SaveFormat','Dataset','ReturnWorkspaceOutputs','on', ...
            'SignalLogging','off','SaveTime','on');
        save_system(harnessName,fullfile(workFolder,[harnessName '.slx']));
        if ~modelWasLoaded
            close_system(modelName,0);
        end
    end

    function o = runHarness(S,G,t,w,f,P,Gt,B,stopTime,initialState)
        if nargin<10
            initialState = gnssPositionInitialize(LLA0,G);
        end
        in = Simulink.SimulationInput(harnessName);
        in = in.setVariable('Sensor',S).setVariable('GNSSConfig',G) ...
            .setVariable('GNSSInitialState',initialState);
        in = in.setVariable('harnessInput_w',[t w]).setVariable('harnessInput_f',[t f]) ...
            .setVariable('harnessInput_P',[t P]).setVariable('harnessInput_G',[t Gt]) ...
            .setVariable('harnessInput_B',[t B]);
        in = in.setModelParameter('StopTime',stopTime);
        out = sim(in);
        o.y = cell(1,8);
        for j=1:8
            v = out.yout.getElement(j).Values;
            d = v.Data; nT = numel(v.Time);
            if ndims(d)==3
                d = reshape(d,[],nT);
            elseif size(d,1)==nT
                d = d.';
            end
            o.y{j} = d;
        end
        o.out = out;
    end

end

function restoreState(restore)
if bdIsLoaded(restore.HarnessName), close_system(restore.HarnessName,0); end
if ~restore.ModelWasLoaded && bdIsLoaded(restore.ModelName)
    close_system(restore.ModelName,0);
end
Simulink.fileGenControl('setConfig','config',restore.FileGenConfig);
cd(restore.PreviousFolder);
try
    rmdir(restore.WorkFolder,'s');
catch
end
added = setdiff(evalin('base','who'),restore.BaseBefore);
if ~isempty(added)
    evalin('base',['clear ' strjoin(added(:).',' ')]);
end
path(restore.PreviousPath);
end

function S = zeroNoise(S,name,kinds)
for k=1:numel(kinds)
    S.(name).Noise.(kinds{k}).Variance = 0*S.(name).Noise.(kinds{k}).Variance;
end
end

function e = ms5611SecondOrderError(temperatureC,p)
% Pressure error [Pa] of firmware that skips the MS5611 second-order
% compensation (data sheet 06/2017, Figures 2-3, example words SENS =
% 1315097036 and OFF = 2420281617): +(D1*SENS2/2^21 - OFF2)/2^15 below 20 degC.
TEMP = 100*temperatureC;
D1 = (p*2^15 + 2420281617)*2^21/1315097036;
OFF2 = 5*(TEMP-2000).^2/2; SENS2 = 5*(TEMP-2000).^2/4;
veryLow = TEMP < -1500;
OFF2(veryLow) = OFF2(veryLow) + 7*(TEMP(veryLow)+1500).^2;
SENS2(veryLow) = SENS2(veryLow) + 11*(TEMP(veryLow)+1500).^2/2;
e = (D1.*SENS2/2^21 - OFF2)/2^15;
e(TEMP >= 2000) = 0;
end

function S = noQuantization(S)
for name = {'Gyro','Acc','Mag'}
    S.(name{1}).Quant = 1e-15;
end
S.Baro.Quant = 1e-9;
end

function [y,q] = expectDeterministic(X,u,specificForce)
v = X.OR*u;
y = v+X.ScaleFactor.*v+(X.NLScaleFactor.*v).^2+abs(X.Assymetry.*v)+X.Bias(:);
if nargin>2
    y = y+X.GSensitivity*specificForce;
end
q = X.Quant;
y = round(y/q)*q;
y = min(max(y,X.LowerLim),X.UpperLim);
end

function [U,P] = polarFactors(A)
% Left polar decomposition A = P*U, P symmetric positive definite, U orthonormal.
P = sqrtm(A*A.');
P = (P+P.')/2;
U = P\A;
end

function angle = rotationAngle(R)
angle = acos(min(1,max(-1,(trace(R)-1)/2)));
end

function Sensor = loadSensorSettings(navigationDirectory,profile,scenario)
% Run sensorSettings.m in this function's own workspace with the selectors.
SensorErrorProfile = profile; %#ok<NASGU>
SensorScenario = scenario; %#ok<NASGU>
run(fullfile(navigationDirectory,'config','sensors','sensorSettings.m'));
end

function x = geodeticToEcef(llaDegM)
% WGS-84 geodetic [deg; deg; m] to Earth-centred, Earth-fixed [m].
a = 6378137.0; e2 = 6.69437999014e-3;
lat = llaDegM(1)*pi/180; lon = llaDegM(2)*pi/180; h = llaDegM(3);
N = a/sqrt(1-e2*sin(lat)^2);
x = [(N+h)*cos(lat)*cos(lon); (N+h)*cos(lat)*sin(lon); (N*(1-e2)+h)*sin(lat)];
end

function x = tangentPointEcef(positionNEU,LLA0)
% ECEF of [north; east; absolute altitude] on the tangent plane at LLA0.
lat = LLA0(1); lon = LLA0(2);
north = [-sin(lat)*cos(lon); -sin(lat)*sin(lon); cos(lat)];
east = [-sin(lon); cos(lon); 0];
up = [cos(lat)*cos(lon); cos(lat)*sin(lon); sin(lat)];
x = geodeticToEcef([LLA0(1:2)*180/pi; LLA0(3)])+positionNEU(1)*north+ ...
    positionNEU(2)*east+(positionNEU(3)-LLA0(3))*up;
end

function s = allanDeviation(x,Ts,tau)
x = x(:); m = round(tau/Ts); theta = cumsum(x)*Ts; N = numel(theta);
d = theta(1+2*m:N)-2*theta(1+m:N-m)+theta(1:N-2*m);
s = sqrt(sum(d.^2)/(2*(m*Ts)^2*numel(d)));
end

function [f,p] = averagedPsd(x,Ts,L)
x = x(:)-mean(x); segments = floor(numel(x)/L);
window = 0.5-0.5*cos(2*pi*(0:L-1).'/(L-1)); U = sum(window.^2);
p = zeros(L/2+1,1);
for k=1:segments
    X = fft(x((k-1)*L+(1:L)).*window);
    p = p+abs(X(1:L/2+1)).^2;
end
p = p/(segments*U)*Ts*2;
f = (0:L/2).'/(L*Ts);
f = f(2:end); p = p(2:end);
end
