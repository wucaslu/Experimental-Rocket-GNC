function report = checkNavigation(outputDirectory)
%CHECKNAVIGATION Isolated checks of the NavigationRocketPlant Navigation code.
% report = checkNavigation() extracts the embedded MEKF, LLA/NED and magnetic
% field MATLAB Function code (and the truth gravity and field blocks) from
% NavigationRocketPlant into a temporary folder and checks:
%   C  conventions (quaternion, Hamilton product, LLA/NED round trips, geoid);
%   J  measurement and reset Jacobians against finite differences;
%   P  the covariance transition of the code against finite differences,
%      including the Taylor order MEKF.phi_order (NAV-13);
%   S  strapdown accuracy against a high-accuracy integration (information);
%   T  trapezoidal attitude step and its rate memory (NAV-07 follow-up);
%   G  onboard gravity against the truth plant's WGS-84 law (NAV-14/23);
%   R  onboard magnetic and barometric reference models against truth;
%   M  magnetometer update modes (NAV-32);
%   K  gyro g-sensitivity compensation (NAV-30);
%   Q  thrust-scaled accelerometer process noise (NAV-22);
%   Y  rate-scaled gyro process noise (NAV-07);
%   W  correlated GNSS error inflation (NAV-12);
%   V  GNSS Doppler velocity update and its velocity-mode inflation (NAV-20);
%   F  fault detection: magnetometer and GNSS update gates (NAV-24);
%   L  launch detection and coarse alignment (NAV-09);
%   I  initialization (accelerometer-bias prior from the sensor profile);
%   A  accelerometer attitude information only on the pad (NAV-10);
%   H  rail attitude update on the pad (NAV-21);
%   N  onboard calibration correction before the MEKF (NAV-18);
%   B  the barometer-scale estimator and its integration in the MEKF.
% report = checkNavigation(outputDirectory) also writes navigation-checks.json.
%
% The model is loaded but never modified or saved; it is closed again if it
% was not loaded before. Settings come from rocketPlantMain.m in the base
% workspace; base variables that did not exist before are cleared on exit.
% Rows marked INFO are reported but never fail. Runtime is well under a minute.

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
Rocket = evalin('base','Rocket'); Weather = evalin('base','Weather');
MEKF = evalin('base','MEKF'); GNSSConfig = evalin('base','GNSSConfig');
LLA0 = evalin('base','LLA0'); Environment = evalin('base','Environment');
Sensor = evalin('base','Sensor'); P0 = evalin('base','P0');
q0Base = evalin('base','q0'); stationaryTime = evalin('base','stationaryTime');
load_system(fullfile(navigationDirectory,'models',[modelName '.slx']));
blocks = struct('mekf','GNC/Navigation/State Estimation/MEKF', ...
    'lla2ned','GNC/Navigation/LLA to NED','ned2lla','GNC/Navigation/NED to LLA', ...
    'magnav','GNC/Navigation/Magnetic Field Model/Magnetic Field Model', ...
    'magenv','Enviroment/Magnetic Field Model/Magnetic Field Model', ...
    'launch','GNC/Navigation/State Estimation/Launch Detector');
root = sfroot;
names = fieldnames(blocks); fn = struct();
for k=1:numel(names)
    chart = root.find('-isa','Stateflow.EMChart','Path',[modelName '/' blocks.(names{k})]);
    assert(numel(chart)==1,'NavigationCheck:Block','Block not found: %s',blocks.(names{k}));
    fn.(names{k}) = writeRenamed(chart.Script,['navchk_' names{k}],workFolder);
    if strcmp(names{k},'mekf'), mekfSource = chart.Script; end
end
% The truth gravity block is the Enviroment chart that implements NIMA eq. 4-3.
charts = root.find('-isa','Stateflow.EMChart');
truthGravity = '';
for k=1:numel(charts)
    if startsWith(charts(k).Path,[modelName '/Enviroment']) && ...
            contains(charts(k).Script,'NIMA TR8350.2') && contains(charts(k).Script,'g_n')
        truthGravity = writeRenamed(charts(k).Script,'navchk_truthgravity',workFolder);
    end
end
assert(~isempty(truthGravity),'NavigationCheck:Gravity','Truth gravity block not found.');
% Accelerometer attitude information only on the pad (NAV-10): the MEKF block
% has no in-flight accelerometer-tilt input.
mekfBlock = [modelName '/' blocks.mekf];
mekfChart = root.find('-isa','Stateflow.EMChart','Path',mekfBlock);
mekfInputs = mekfChart.find('-isa','Stateflow.Data','Scope','Input');
hasTiltInput = any(strcmp({mekfInputs.Name},'use_acc_tilt'));
% Onboard calibration correction (NAV-18): which block feeds the MEKF's gyro,
% accelerometer and magnetometer inputs and the Launch Detector's force input.
navCalibration = evalin('base','NavCalibration');
correctionBlock = [modelName '/GNC/Navigation/State Estimation/Calibration Correction'];
correctionChart = root.find('-isa','Stateflow.EMChart','Path',correctionBlock);
correctionScript = '';
if ~isempty(correctionChart), correctionScript = correctionChart.Script; end
feeds = {mekfBlock,'gyro_b'; mekfBlock,'acc_b'; mekfBlock,'mag_b'; ...
    [modelName '/' blocks.launch],'acc_b'};
feedSource = cell(size(feeds,1),1);
for k = 1:size(feeds,1)
    chartK = root.find('-isa','Stateflow.EMChart','Path',feeds{k,1});
    port = chartK.find('-isa','Stateflow.Data','Scope','Input','Name',feeds{k,2}).Port;
    ph = get_param(feeds{k,1},'PortHandles');
    feedSource{k} = get_param(get_param(get_param(ph.Inport(port),'Line'),'SrcBlockHandle'),'Name');
end
% Trapezoidal attitude step (NAV-07 follow-up): the previous corrected rate is
% explicit memory, MEKF output gyro_rate_out -> Gyro_Rate_State -> gyro_rate_in.
rateIn = mekfChart.find('-isa','Stateflow.Data','Scope','Input','Name','gyro_rate_in');
rateOut = mekfChart.find('-isa','Stateflow.Data','Scope','Output','Name','gyro_rate_out');
rateMemoryOk = false; rateMemoryInfo = 'gyro_rate_in/gyro_rate_out not found';
if numel(rateIn)==1 && numel(rateOut)==1
    phM = get_param(mekfBlock,'PortHandles');
    memorySource = get_param(get_param(phM.Inport(rateIn.Port),'Line'),'SrcBlockHandle');
    memoryTarget = get_param(get_param(phM.Outport(rateOut.Port),'Line'),'DstBlockHandle');
    rateMemoryOk = isscalar(memoryTarget) && memorySource == memoryTarget && ...
        strcmp(get_param(memorySource,'BlockType'),'UnitDelay') && ...
        strcmp(get_param(memorySource,'InitialCondition'),'zeros(4,1)');
    rateMemoryInfo = sprintf('input %d <- %s (IC %s) <- output %d',rateIn.Port, ...
        get_param(memorySource,'Name'),get_param(memorySource,'InitialCondition'),rateOut.Port);
end
% Magnetometer gate diagnostics (NAV-24): MEKF output mag_diagnostic_out is
% logged through a 3-element dimension block into the To Workspace mag_updates.
magOut = mekfChart.find('-isa','Stateflow.Data','Scope','Output','Name','mag_diagnostic_out');
magLogOk = false; magLogInfo = 'mag_diagnostic_out not found';
if numel(magOut)==1
    phM = get_param(mekfBlock,'PortHandles');
    dimensionBlock = get_param(get_param(phM.Outport(magOut.Port),'Line'),'DstBlockHandle');
    if isscalar(dimensionBlock)
        phDim = get_param(dimensionBlock,'PortHandles');
        logBlock = get_param(get_param(phDim.Outport(1),'Line'),'DstBlockHandle');
        magLogOk = isscalar(logBlock) && strcmp(get_param(logBlock,'BlockType'),'ToWorkspace') && ...
            strcmp(get_param(logBlock,'VariableName'),'mag_updates') && ...
            strcmp(get_param(dimensionBlock,'Dimensions'),'3');
        magLogInfo = sprintf('output %d -> %s -> %s',magOut.Port, ...
            get_param(dimensionBlock,'Name'),get_param(logBlock(1),'Name'));
    end
end
% GNSS velocity diagnostics (NAV-20): MEKF output gps_vel_diagnostic_out is
% logged through a 4-element dimension block into the To Workspace gnss_vel_updates.
velOut = mekfChart.find('-isa','Stateflow.Data','Scope','Output','Name','gps_vel_diagnostic_out');
velLogOk = false; velLogInfo = 'gps_vel_diagnostic_out not found';
if numel(velOut)==1
    phM = get_param(mekfBlock,'PortHandles');
    dimensionBlock = get_param(get_param(phM.Outport(velOut.Port),'Line'),'DstBlockHandle');
    if isscalar(dimensionBlock)
        phDim = get_param(dimensionBlock,'PortHandles');
        logBlock = get_param(get_param(phDim.Outport(1),'Line'),'DstBlockHandle');
        velLogOk = isscalar(logBlock) && strcmp(get_param(logBlock,'BlockType'),'ToWorkspace') && ...
            strcmp(get_param(logBlock,'VariableName'),'gnss_vel_updates') && ...
            strcmp(get_param(dimensionBlock,'Dimensions'),'4');
        velLogInfo = sprintf('output %d -> %s -> %s',velOut.Port, ...
            get_param(dimensionBlock,'Name'),get_param(logBlock(1),'Name'));
    end
end
if ~modelWasLoaded, close_system(modelName,0); end
addpath(workFolder);
rehash;

%% C. Conventions
rng(7); e = 0;
for k=1:2000
    q = randn(4,1); q = q/norm(q);
    e = max(e,norm(quatToDcm(q)-rocketPlantRotation(q),'fro'));
end
add('C1','Navigation quatToDcm == Enviroment rocketPlantRotation (body->NED, xyzw)',e,0, ...
    '1e-14',e<1e-14,'NAV-01');
q1 = randn(4,1); q1 = q1/norm(q1); q2 = randn(4,1); q2 = q2/norm(q2);
e2 = norm(quatToDcm(quatMultiply(q1,q2))-quatToDcm(q1)*quatToDcm(q2),'fro');
add('C2','quatMultiply is Hamilton: C(q1*q2) = C(q1)C(q2)',e2,0,'1e-14',e2<1e-14,'convention');
p = [321; -654; -2500];
L = feval(fn.ned2lla,p,LLA0); back = gnssLlaToNed([rad2deg(L(1:2)); L(3)],LLA0);
add('C3','Navigation NED -> LLA -> NED round trip [m]',max(abs(back-p)),0,'1e-6', ...
    max(abs(back-p))<1e-6,'consistency');
% The onboard forward conversion builds the fix, so only the geoid term is
% tested: the receiver model converts exactly since ENV-09 (checkSensors
% G10 and G13 cover the receiver conversion and the onboard small-area error).
lla = [rad2deg(L(1:2)); L(3)+GNSSConfig.GeoidSeparation];
pn = feval(fn.lla2ned,lla,LLA0,GNSSConfig);
add('C4','GNSS LLA (ellipsoid) -> Navigation NED removes the geoid separation [m]', ...
    max(abs(pn-p)),0,'1e-6',max(abs(pn-p))<1e-6,'NAV-06');

%% J. Jacobians by finite differences
q = [0.1; -0.3; 0.2; 0.9]; q = q/norm(q); C = quatToDcm(q); h = 1e-7;
perturb = @(dth) quatNormalize(quatMultiply(q,deltaQuat(dth)));
m = [0.48; 0.07; 0.87]; m = m/norm(m);
yhat = C.'*m; Hfd = zeros(3);
for i=1:3, d = zeros(3,1); d(i) = h; Hfd(:,i) = (quatToDcm(perturb(d)).'*m-yhat)/h; end
add('J1','Magnetometer direction H = skew(yhat)',norm(Hfd-skew3(yhat)),0,'1e-6', ...
    norm(Hfd-skew3(yhat))<1e-6,'MEKF code');
gPad = mekfNormalGravity(MEKF.gravity_latitude_rad,LLA0(3));
fz = -C.'*[0; 0; gPad]; Hfd = zeros(3);
for i=1:3, d = zeros(3,1); d(i) = h; Hfd(:,i) = (-quatToDcm(perturb(d)).'*[0; 0; gPad]-fz)/h; end
add('J2','Stationary accelerometer H_theta = skew(-C_bn g)',norm(Hfd-skew3(fz)),0,'1e-5', ...
    norm(Hfd-skew3(fz))<1e-5,'MEKF stationary update');
age = 0.08; acc = [1; -0.5; 150]; ba = [0.02; -0.01; 0.03]; v = [10; 5; -150]; pp = [5; 3; -500];
zf = @(qq,vv,bb) pp-vv*age+0.5*(quatToDcm(qq)*(acc-bb)+[0; 0; gPad])*age^2;
z0 = zf(q,v,ba); H = zeros(3,9);
Hc = [-0.5*age^2*C*skew3(acc-ba), -age*eye(3), -0.5*age^2*C];
for i=1:3
    d = zeros(3,1); d(i) = h;
    H(:,i) = (zf(perturb(d),v,ba)-z0)/h; H(:,3+i) = (zf(q,v+d,ba)-z0)/h; H(:,6+i) = (zf(q,v,ba+d)-z0)/h;
end
add('J3','GNSS latency-compensated H (theta, v, ba)',norm(H-Hc)/norm(Hc),0,'rel 1e-5', ...
    norm(H-Hc)/norm(Hc)<1e-5,'MEKF code');
[pressure,dD,ds] = baroScalePressure(-2000,1400,85600,1.05);
dDfd = (baroScalePressure(-2000+1e-4,1400,85600,1.05)-pressure)/1e-4;
dsfd = (baroScalePressure(-2000,1400,85600,1.05+1e-7)-pressure)/1e-7;
add('J4','Barometer H: dP/dD and dP/ds (relative)',max(abs([dD/dDfd-1, ds/dsfd-1])),0, ...
    'rel 1e-5',abs(dD/dDfd-1)<1e-5 && abs(ds/dsfd-1)<1e-5,'baroScalePressure');
dth = [0.01; -0.02; 0.015]; Gr = eye(3)-0.5*skew3(dth); Gfd = zeros(3); qplus = perturb(dth);
for i=1:3
    d = zeros(3,1); d(i) = h; qtrue = perturb(dth+d);
    dq = quatMultiply([-qplus(1:3); qplus(4)],qtrue); Gfd(:,i) = 2*dq(1:3)*sign(dq(4))/h;
end
add('J5','Attitude reset G = I - 0.5 skew(dtheta) (first order)',norm(Gfd-Gr),0, ...
    'O(|dth|^2) = 1e-3',norm(Gfd-Gr)<1e-3,'injectError');
eNose = [0;0;1]; noseHat = C*eNose; Hfd = zeros(3);
for i=1:3, d = zeros(3,1); d(i) = h; Hfd(:,i) = (quatToDcm(perturb(d))*eNose-noseHat)/h; end
add('J6','Rail update: nose direction H = -C_nb skew(e_z)',norm(Hfd+C*skew3(eNose)),0,'1e-6', ...
    norm(Hfd+C*skew3(eNose))<1e-6,'MEKF rail update (NAV-21)');

%% M. Magnetometer update (NAV-32): one MEKF step with only the magnetometer
[~,fieldPad] = feval(fn.magenv,[Rocket.Latitude;Rocket.Longitude;LLA0(3)], ...
    Environment.IGRF.g,Environment.IGRF.h,13,0,zeros(3,1),0);
mTrue = fieldPad/norm(fieldPad);
inclination = atand(mTrue(3)/hypot(mTrue(1),mTrue(2)));
qTrue = rocketPlantInitialize(Rocket); qTrue = qTrue(7:10);
Cn = quatToDcm(qTrue);
SM = MEKF; SM.sigma_g = 0; SM.sigma_a = 0; SM.sigma_bg = 0; SM.sigma_ba = 0;
SM.gyro_gsens_compensation = false;   % ideal gyro inputs: no g-sensitivity
SM.acc_force_noise_enabled = false;   % no process noise in these checks
SM.gyro_rate_noise_enabled = false;
SM.baro_scale_enabled = false; SM.sigma_mag_heading = 1e-6;
gravityVector = [0;0;mekfNormalGravity(MEKF.gravity_latitude_rad,LLA0(3))];
magStep = @(qIn,mRef,mode) mekfMagStep(fn.mekf,qIn,Cn.'*mTrue,mRef,-Cn.'*gravityVector, ...
    LLA0(3),SM,mode,GNSSConfig);
navRotation = @(qa,qb) vee(quatToDcm(qb)*quatToDcm(qa).');   % rotation from qa to qb, NED
% M1: a 2 deg heading error with an exact measurement is removed.
headingError = deg2rad(2);
qHeading = quatNormalize(quatMultiply(qTrue,deltaQuat(-Cn.'*[0;0;headingError])));
qOut = magStep(qHeading,mTrue,true);
residual = navRotation(qOut,qTrue);
add('M1','Heading-only update removes a 2 deg heading error: remaining error [deg]', ...
    rad2deg(norm(residual)),0,'< 0.002',rad2deg(norm(residual))<0.002,'NAV-32 sign and H');
% M2: a reference tilted by 2 deg about North must not tilt the attitude.
tilted = [1 0 0; 0 cosd(2) -sind(2); 0 sind(2) cosd(2)]*mTrue;
change = navRotation(qTrue,magStep(qTrue,tilted,true));
add('M2','Heading-only: tilt change from a 2 deg tilted reference [deg]', ...
    rad2deg(norm(change(1:2))),0,'< 1e-9',rad2deg(norm(change(1:2)))<1e-9,'NAV-32 tilt immunity');
changeVector = navRotation(qTrue,magStep(qTrue,tilted,false));
add('M2','Vector mode (legacy): tilt change from the same reference [deg]', ...
    rad2deg(norm(changeVector(1:2))),NaN,'info',[],'why NAV-32 was needed');
% M3: a 1 deg tilt error leaks into heading by about tan(inclination).
qTilt = quatNormalize(quatMultiply(qTrue,deltaQuat(Cn.'*[deg2rad(1);0;0])));
leak = navRotation(qTilt,magStep(qTilt,mTrue,true));
add('M3',sprintf('Heading change per 1 deg of tilt error (inclination %.1f deg) [deg]', ...
    inclination),rad2deg(abs(leak(3))),tand(inclination),'info',[], ...
    'tilt leak, deliberately not in H');

%% K. Gyro g-sensitivity compensation (NAV-30)
% No rotation; the gyro reads only the false rate G*f under a constant
% specific force. With compensation the attitude must not move in 2 s.
fBoost = [0.5; -0.3; 150];
G = MEKF.gyro_gsens_matrix;
SK = MEKF; SK.sigma_g = 0; SK.sigma_a = 0; SK.sigma_bg = 0; SK.sigma_ba = 0;
SK.baro_scale_enabled = false; SK.acc_force_noise_enabled = false;
SK.gyro_rate_noise_enabled = false;
drift = zeros(1,2); modes = [true false];
for j=1:2
    SK.gyro_gsens_compensation = modes(j);
    qe = qTrue; ve = zeros(3,1); pe = zeros(3,1);
    for k=1:100
        a = {0.02,G*fBoost,fBoost,85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0], ...
            qe,ve,pe,zeros(3,1),zeros(3,1),zeros(16),false,false,false,10,-1, ...
            false,false,SK,[0;0],GNSSConfig,[1;-1],zeros(4,1)};
        [qe,ve,pe] = feval(fn.mekf,a{:});
    end
    drift(j) = rad2deg(norm(navRotation(qTrue,qe)));
end
add('K1','Compensation on: attitude drift in 2 s at 15 g with gyro = G*f [deg]',drift(1),0, ...
    '< 1e-9',drift(1)<1e-9,'MEKF.gyro_gsens_compensation');
add('K1','Compensation off: same case [deg]',drift(2),rad2deg(norm(G*fBoost))*2,'info',[], ...
    'expected |G f| * 2 s');
add('K2',sprintf('Onboard g-sensitivity matrix = %s profile matrix (compensation %s)', ...
    Sensor.ErrorProfile,mat2str(MEKF.gyro_gsens_compensation)), ...
    max(abs(G-Sensor.Gyro.Error.GSensitivity),[],'all'),0,'== 0', ...
    isequal(G,Sensor.Gyro.Error.GSensitivity),'rocketPlantMain');

%% Q. Thrust-scaled accelerometer process noise (NAV-22)
% One step from zero covariance: the velocity block must equal the
% accelerometer diffusion times dt, isotropically.
SQ = MEKF; SQ.sigma_g = 0; SQ.sigma_bg = 0; SQ.sigma_ba = 0; SQ.baro_scale_enabled = false;
SQ.gyro_gsens_compensation = false; SQ.gyro_rate_noise_enabled = false;
fn3 = norm(fBoost);
expectedOn = MEKF.sigma_a^2 + ((MEKF.acc_force_noise_k*fn3)^2 + ...
    (MEKF.acc_force_noise_nl*fn3^2)^2)*MEKF.acc_force_noise_tau;
expectedOff = MEKF.sigma_a^2;
velocityDiffusion = zeros(1,2); isotropy = zeros(1,2);
for j=1:2
    SQ.acc_force_noise_enabled = j==1;
    a = {0.02,zeros(3,1),fBoost,85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0], ...
        qTrue,zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1),zeros(16),false,false,false, ...
        10,-1,false,false,SQ,[0;0],GNSSConfig,[1;-1],zeros(4,1)};
    [~,~,~,~,~,Pq] = feval(fn.mekf,a{:});
    Pv = Pq(4:6,4:6)/0.02;
    velocityDiffusion(j) = trace(Pv)/3;
    isotropy(j) = max(abs(Pv-velocityDiffusion(j)*eye(3)),[],'all');
end
add('Q1','Option on: velocity diffusion at |f| = 150 m/s^2 [(m/s)^2/s]',velocityDiffusion(1), ...
    expectedOn,'rel 1e-9, isotropic',abs(velocityDiffusion(1)/expectedOn-1)<1e-9 && ...
    isotropy(1)<1e-9*expectedOn,'MEKF.acc_force_noise_enabled');
add('Q1','Option off: velocity diffusion = sigma_a^2 [(m/s)^2/s]',velocityDiffusion(2), ...
    expectedOff,'rel 1e-9',abs(velocityDiffusion(2)/expectedOff-1)<1e-9,'constant sigma_a');
e = Sensor.Acc.Error;
kExpected = sqrt(max(abs(e.ScaleFactor))^2+norm(e.MountingRotation)^2+max(abs(e.NonOrthogonality))^2);
add('Q2',sprintf('Coefficients from the %s profile: k [-], c [1/(m/s^2)]',Sensor.ErrorProfile), ...
    [MEKF.acc_force_noise_k MEKF.acc_force_noise_nl], ...
    [kExpected Sensor.Acc.NonLinearity/Sensor.Acc.UpperLim],'rel 1e-12', ...
    abs(MEKF.acc_force_noise_k/kExpected-1)<1e-12 && ...
    abs(MEKF.acc_force_noise_nl*Sensor.Acc.UpperLim/Sensor.Acc.NonLinearity-1)<1e-12, ...
    'rocketPlantMain');

%% Y. Rate-scaled gyro process noise (NAV-07)
% One step from zero covariance while rolling at about 10 rad/s: the attitude
% block must equal the gyro diffusion times dt, isotropically.
SY = MEKF; SY.sigma_a = 0; SY.sigma_bg = 0; SY.sigma_ba = 0; SY.baro_scale_enabled = false;
SY.gyro_gsens_compensation = false; SY.acc_force_noise_enabled = false;
wRoll = [10; 0.5; -0.3];
expectedOnY = MEKF.sigma_g^2 + (MEKF.gyro_rate_noise_k*norm(wRoll))^2*MEKF.gyro_rate_noise_tau;
expectedOffY = MEKF.sigma_g^2;
attitudeDiffusion = zeros(1,2); isotropyY = zeros(1,2);
for j=1:2
    SY.gyro_rate_noise_enabled = j==1;
    a = {0.02,wRoll,fBoost,85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0], ...
        qTrue,zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1),zeros(16),false,false,false, ...
        10,-1,false,false,SY,[0;0],GNSSConfig,[1;-1],zeros(4,1)};
    [~,~,~,~,~,Py] = feval(fn.mekf,a{:});
    Pa = Py(1:3,1:3)/0.02;
    attitudeDiffusion(j) = trace(Pa)/3;
    isotropyY(j) = max(abs(Pa-attitudeDiffusion(j)*eye(3)),[],'all');
end
add('Y1','Option on: attitude diffusion at |omega| = 10 rad/s [rad^2/s]',attitudeDiffusion(1), ...
    expectedOnY,'rel 1e-9, isotropic',abs(attitudeDiffusion(1)/expectedOnY-1)<1e-9 && ...
    isotropyY(1)<1e-9*expectedOnY,'MEKF.gyro_rate_noise_enabled');
add('Y1','Option off: attitude diffusion = sigma_g^2 [rad^2/s]',attitudeDiffusion(2), ...
    expectedOffY,'rel 1e-9',abs(attitudeDiffusion(2)/expectedOffY-1)<1e-9,'constant sigma_g');
eg = Sensor.Gyro.Error;
kGyroExpected = sqrt(max(abs(eg.ScaleFactor))^2+max(abs(eg.NonOrthogonality))^2);
add('Y2',sprintf('Gyro rate-noise coefficient from the %s profile: k [-]',Sensor.ErrorProfile), ...
    MEKF.gyro_rate_noise_k,kGyroExpected,'rel 1e-12', ...
    abs(MEKF.gyro_rate_noise_k/kGyroExpected-1)<1e-12,'rocketPlantMain');

%% W. Correlated GNSS error inflation (NAV-12)
% W1: the factor equals the exact variance of an N-fix average of a
% Gauss-Markov sequence, relative to treating the fixes as independent.
phi = exp(-GNSSConfig.Ts/GNSSConfig.Correlated.Tau);
nFix = max(1,round(MEKF.gnss_correlated_window/GNSSConfig.Ts));
correlation = phi.^abs((1:nFix)'-(1:nFix));
exactRatio = sum(correlation,'all')/nFix;          % var(mean)*N/sigma^2
add('W1',sprintf('Inflation factor for a %.1f s window (%d fixes) vs brute-force average', ...
    MEKF.gnss_correlated_window,nFix),MEKF.gnss_correlated_inflation,exactRatio,'rel 1e-12', ...
    abs(MEKF.gnss_correlated_inflation/exactRatio-1)<1e-12,'rocketPlantMain');
% W2: one GNSS update from an isotropic 10 m position prior; the posterior
% variance reveals the R that the filter applied on each axis.
SW = MEKF; SW.sigma_g = 0; SW.sigma_a = 0; SW.sigma_bg = 0; SW.sigma_ba = 0;
SW.baro_scale_enabled = false; SW.gyro_gsens_compensation = false;
SW.acc_force_noise_enabled = false; SW.gyro_rate_noise_enabled = false;
reported = [1.3; 1.3; 2.6];
fixInfo = [1; 1; 0; 0; reported; 0];
priorVariance = 100;
appliedR = zeros(3,2);
for j=1:2
    SW.gnss_correlated_enabled = j==1;
    P = zeros(16); P(7:9,7:9) = priorVariance*eye(3);
    a = {1e-6,zeros(3,1),-quatToDcm(qTrue).'*gravityVector,85000,[1;0;0],LLA0(3), ...
        [1;1;1],fixInfo,[1;0;0],qTrue,zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1),P, ...
        false,false,true,10,-1,false,false,SW,[0;0],GNSSConfig,[1;-1],zeros(4,1)};
    [~,~,~,~,~,Pw] = feval(fn.mekf,a{:});
    appliedR(:,j) = 1./(1./diag(Pw(7:9,7:9))-1/priorVariance);
end
expectedR = reported.^2.*(1+(MEKF.gnss_correlated_inflation-1)*MEKF.gnss_correlated_fraction);
add('W2','Option on: applied GNSS R per NED axis [m^2]',appliedR(:,1).',expectedR.', ...
    'rel 1e-6',max(abs(appliedR(:,1)./expectedR-1))<1e-6,'MEKF.gnss_correlated_enabled');
add('W2','Option off: applied GNSS R = reported variance [m^2]',appliedR(:,2).', ...
    (reported.^2).','rel 1e-6',max(abs(appliedR(:,2)./reported.^2-1))<1e-6,'white GNSS');

%% V. GNSS Doppler velocity update (NAV-20)
% One MEKF step (dt = 1 microsecond, zero rate) with the group W settings
% (no process noise, no barometer scale), GNSS valid and a 10 Hz fix carrying
% the NED velocity [fixInfo(9:11)] and the reported speed sigma [fixInfo(12)].
SV = SW; SV.gnss_correlated_enabled = false; SV.gnss_vel_enabled = true;
SV.gnss_vel_correct_position = 1;   % V2-V8: the full gain; V10 the default
% A non-finite position skips the position update, which isolates the
% velocity update (V3-V5); GV has no latency term, for exact covariances.
sigmaV = 0.1; noPosition = nan(3,1);
GV = GNSSConfig; GV.Navigation.LatencyAccelerationSigma = 0;
chi2Limit3 = 2*gammaincinv(0.999,1.5);   % chi-square, 3 dof, 99.9 %
velocityArgs = @(S,fix,gnssPos,q,v,ba,P,acc,G) {1e-6,zeros(3,1),acc,85000,[1;0;0],LLA0(3), ...
    gnssPos,fix,[1;0;0],q,v,zeros(3,1),zeros(3,1),ba,P,false,false,true,10,-1, ...
    false,false,S,[0;0],G,[1;-1],zeros(4,1)};
accPad = -quatToDcm(qTrue).'*gravityVector;
g0V = mekfNormalGravity(SV.gravity_latitude_rad,LLA0(3));
% V1: off is the model without velocity: same outputs as the 8-element fix.
SVoff = SV; SVoff.gnss_vel_enabled = false;
P = zeros(16); P(4:9,4:9) = 100*eye(6);
fixVelocity = [1;1;0;0;1.3;1.3;2.6;0;5;-3;2;sigmaV];
oOff = cell(1,14); oLegacy = cell(1,14);
[oOff{:}] = mekfCall(fn.mekf,velocityArgs(SVoff,fixVelocity,zeros(3,1),qTrue,zeros(3,1),zeros(3,1),P,accPad,GNSSConfig));
[oLegacy{:}] = mekfCall(fn.mekf,velocityArgs(SVoff,fixVelocity(1:8),zeros(3,1),qTrue,zeros(3,1),zeros(3,1),P,accPad,GNSSConfig));
sameOff = isequal(oOff(1:13),oLegacy(1:13)) && isequal(oOff{14},zeros(4,1));
add('V1','Option off: outputs equal to the position-only fix, velocity diagnostics zero', ...
    double(sameOff),1,'== 1',sameOff,'MEKF.gnss_vel_enabled');
% V2: applied R from the posterior variance of a 10 m/s isotropic prior with
% the position fix at the prior mean (position residual zero).
P = zeros(16); P(4:6,4:6) = 100*eye(3);
[~,vV2,~,~,~,PV2,~,~,~,~,~,~,~,dV2] = mekfCall(fn.mekf, ...
    velocityArgs(SV,fixVelocity,noPosition,qTrue,zeros(3,1),zeros(3,1),P,accPad,GNSSConfig));
appliedRv = 1./(1./diag(PV2(4:6,4:6)) - 1/100);
vPrior = (quatToDcm(qTrue)*accPad + [0;0;g0V])*1e-6;   % one 1 us propagation
vExpected = (100*fixVelocity(9:11) + sigmaV^2*vPrior)/(100 + sigmaV^2);
add('V2','Applied velocity R per axis [(m/s)^2] and posterior velocity error [m/s]', ...
    [appliedRv.' norm(vV2 - vExpected)],[sigmaV^2*[1 1 1] 0],'rel 1e-6, 1e-9', ...
    max(abs(appliedRv/sigmaV^2 - 1)) < 1e-6 && norm(vV2 - vExpected) < 1e-9 && ...
    dV2(1) == 1 && dV2(2) == 1,'reported speed sigma');
% V3: age and assumed lag. The vehicle decelerates at a (drag along the nose
% plus gravity). A receiver velocity from age + lag before the current time
% is v - a*(age + lag): the residual must vanish.
SV3 = SV; SV3.gnss_vel_lag = 0.06; age = 0.02;
accCoast = [0;0;-25];                        % body specific force [m/s^2]
aNav = quatToDcm(qTrue)*accCoast + [0;0;g0V];
vNow = [10;-5;-150];
vPropagated = vNow + aNav*1e-6;
fixLag = fixVelocity; fixLag(4) = age;
fixLag(9:11) = vPropagated - aNav*(age + SV3.gnss_vel_lag);
P = zeros(16); P(4:6,4:6) = 4*eye(3);
[~,~,~,~,~,~,~,~,~,~,~,~,~,dV3] = mekfCall(fn.mekf, ...
    velocityArgs(SV3,fixLag,noPosition,qTrue,vNow,zeros(3,1),P,accCoast,GNSSConfig));
add('V3','Coast deceleration, age 0.02 s, lag 0.06 s: residual norm [m/s]',dV3(4),0,'< 1e-9', ...
    dV3(4) < 1e-9 && dV3(2) == 1,'zhat = v - a*(age + gnss_vel_lag)');
% V4: attitude Jacobian through the covariance. Attitude-only prior (10 deg),
% age + lag = 0.5 s, |f| = 25 m/s^2: the posterior attitude covariance must be
% (P^-1 + H'R^-1 H)^-1 with H = (age + lag) C_nb [f x].
SV4 = SV; SV4.gnss_vel_lag = 0.48;
fix4 = fixLag; fix4(9:11) = vPropagated - aNav*0.5;
Pa = deg2rad(10)^2*eye(3);
P = zeros(16); P(1:3,1:3) = Pa;
[~,~,~,~,~,PV4] = mekfCall(fn.mekf,velocityArgs(SV4,fix4,noPosition,qTrue,vNow,zeros(3,1),P,accCoast,GV));
H4 = 0.5*quatToDcm(qTrue)*skew3(accCoast);
Rv4 = sigmaV^2;
PaExpected = inv(inv(Pa) + H4.'*H4/Rv4);
add('V4','Attitude posterior covariance vs (P^-1 + H''R^-1H)^-1 (rel, max entry)', ...
    max(abs(PV4(1:3,1:3) - PaExpected),[],'all')/max(abs(PaExpected),[],'all'),0,'< 1e-4', ...
    max(abs(PV4(1:3,1:3) - PaExpected),[],'all') < 1e-4*max(abs(PaExpected),[],'all'), ...
    'H(:,1:3) = (age + lag) C_nb skew(f)');
% V5: attitude sign. The estimate is rotated 2 deg about North; the measured
% velocity is the truth's (true attitude). The update must reduce the error.
SV5 = SV4; SV5.sigma_g = 0;
qWrong = quatNormalize(quatMultiply(qTrue,deltaQuat(quatToDcm(qTrue).'*[deg2rad(2);0;0])));
fix5 = fix4;   % generated with the true attitude
P = zeros(16); P(1:3,1:3) = Pa;
qV5 = mekfCall(fn.mekf,velocityArgs(SV5,fix5,noPosition,qWrong,vNow,zeros(3,1),P,accCoast,GV));
errorBefore = rad2deg(norm(navRotation(qTrue,qWrong)));
errorAfter = rad2deg(norm(navRotation(qTrue,qV5)));
add('V5','Attitude 2 deg off, true velocity measured: attitude error before / after [deg]', ...
    [errorBefore errorAfter],[2 NaN],'after < 0.5*before',errorAfter < 0.5*errorBefore, ...
    'sign of H(:,1:3)');
% V6: gate. A 5 m/s residual against sigma 0.1 m/s and a 0.1 m/s prior.
P = zeros(16); P(4:6,4:6) = 0.01*eye(3);
fix6 = fixVelocity; fix6(9:11) = vPrior + [5;0;0];
[~,vV6,~,~,~,~,~,~,~,~,~,~,~,dV6] = mekfCall(fn.mekf, ...
    velocityArgs(SV,fix6,noPosition,qTrue,zeros(3,1),zeros(3,1),P,accPad,GNSSConfig));
add('V6',sprintf('5 m/s residual: NIS %.0f > %.2f rejected, velocity change [m/s]',dV6(3), ...
    SV.gnss_vel_nis_limit),norm(vV6 - vPrior),0,'< 1e-9 and flag 0', ...
    dV6(1) == 1 && dV6(2) == 0 && norm(vV6 - vPrior) < 1e-9,'MEKF.gnss_vel_nis_limit');
% V7: one accelerometer-bias budget per epoch. In flight (no pad), with flight
% bias learning on and both residuals pushing the bias, the total bias step
% stays within acc_bias_max_rate*max(dt, 1/f).
SV7 = SV; SV7.acc_bias_flight_enabled = true; SV7.acc_bias_nis_max = inf;
P = zeros(16); P(4:9,4:9) = eye(6); P(13:15,13:15) = 1*eye(3);
P(4:6,13:15) = 0.5*eye(3); P(13:15,4:6) = 0.5*eye(3);
P(7:9,13:15) = 0.5*eye(3); P(13:15,7:9) = 0.5*eye(3);
fix7 = fixVelocity; fix7(9:11) = vPrior + [1;1;1];
budget = SV7.acc_bias_max_rate*max(1e-6,1/10);
baStep = zeros(1,2);
for j = 1:2
    S7 = SV7; S7.gnss_vel_enabled = j == 2;
    [~,~,~,~,ba7] = mekfCall(fn.mekf,velocityArgs(S7,fix7,[1;1;1],qTrue,zeros(3,1),zeros(3,1),P,accPad,GNSSConfig));
    baStep(j) = norm(ba7);
end
add('V7','Bias step per epoch: position only / position + velocity, budget [m/s^2]', ...
    [baStep budget],[budget budget budget],'<= budget (1e-12)', ...
    all(baStep <= budget + 1e-12) && baStep(1) > 0.5*budget,'MEKF.acc_bias_max_rate');
% V8: velocity-mode inflation of the correlated GNSS error (group W method).
nFixV = max(1,round(MEKF.gnss_vel_correlated_window/GNSSConfig.Ts));
correlationV = phi.^abs((1:nFixV)'-(1:nFixV));
exactRatioV = sum(correlationV,'all')/nFixV;
SV8 = SW; SV8.gnss_vel_enabled = true; SV8.gnss_correlated_enabled = true;
P = zeros(16); P(7:9,7:9) = priorVariance*eye(3);
fix8 = fixInfo; fix8(9:12) = [0;0;0;-1];   % position only in this packet
a = {1e-6,zeros(3,1),accPad,85000,[1;0;0],LLA0(3),[1;1;1],fix8,[1;0;0],qTrue,zeros(3,1), ...
    zeros(3,1),zeros(3,1),zeros(3,1),P,false,false,true,10,-1,false,false,SV8,[0;0], ...
    GNSSConfig,[1;-1],zeros(4,1)};
[~,~,~,~,~,Pw8] = feval(fn.mekf,a{:});
appliedR8 = 1./(1./diag(Pw8(7:9,7:9))-1/priorVariance);
expectedR8 = reported.^2.*(1+(MEKF.gnss_vel_correlated_inflation-1)*MEKF.gnss_correlated_fraction);
add('V8',sprintf('Velocity on: %.0f s inflation factor vs brute force; applied position R (rel)', ...
    MEKF.gnss_vel_correlated_window),[MEKF.gnss_vel_correlated_inflation ...
    max(abs(appliedR8./expectedR8-1))],[exactRatioV 0],'rel 1e-12, 1e-6', ...
    abs(MEKF.gnss_vel_correlated_inflation/exactRatioV-1) < 1e-12 && ...
    max(abs(appliedR8./expectedR8-1)) < 1e-6,'MEKF.gnss_vel_correlated_window');
% V10: with gnss_vel_correct_position = 0 the velocity update does not move
% the position, even with a strong position-velocity correlation, and the
% posterior covariance is the Joseph form of the restricted gain.
SV10 = SV; P = zeros(16); P(4:9,4:9) = [eye(3) 0.9*eye(3); 0.9*eye(3) eye(3)];
fix10 = fixVelocity; fix10(9:11) = vPrior + [0.5;-0.5;0.5];
moved = zeros(1,2); P10 = cell(1,2);
for j = 1:2
    SV10.gnss_vel_correct_position = j == 1;
    [~,~,p10,~,~,P10{j}] = mekfCall(fn.mekf, ...
        velocityArgs(SV10,fix10,noPosition,qTrue,zeros(3,1),zeros(3,1),P,accPad,GNSSConfig));
    moved(j) = norm(p10);
end
% H has no position columns, so with the position rows of K zeroed the
% Joseph form leaves Ppp unchanged except for the 1 us propagation, 2*Ppv*dt = 1.8e-6.
add('V10','Position change, full gain / position frozen [m]; frozen Ppp change (max)', ...
    [moved max(abs(P10{2}(7:9,7:9) - P(7:9,7:9)),[],'all')],[NaN 0 1.8e-6],'> 0.1, < 1e-9, < 2e-6 (propagation)', ...
    moved(1) > 0.1 && moved(2) < 1e-9 && max(abs(P10{2}(7:9,7:9) - P(7:9,7:9)),[],'all') < 2e-6, ...
    'MEKF.gnss_vel_correct_position');
% V9: defaults and model wiring.
velocityDefaults = ~MEKF.gnss_vel_enabled && MEKF.gnss_vel_lag == 0 && ...
    MEKF.gnss_vel_correlated_window == 20 && MEKF.gnss_vel_correct_position == 0 && ...
    GNSSConfig.VelocityOutput.Enabled == 1 && ...
    GNSSConfig.VelocityOutput.LagTau == 0 && abs(MEKF.gnss_vel_nis_limit - chi2Limit3) < 0.01;
add('V9',['Defaults: velocity update off, assumed lag 0, 20 s window, no position correction, receiver velocity ' ...
    'output on with no lag, gate chi-square 3 dof 99.9 %'],double(velocityDefaults),1,'== 1', ...
    velocityDefaults,'mekfSettings, sensorSettings (decision 45)');
add('V9','Velocity diagnostics logged (MEKF -> 4 -> gnss_vel_updates)',double(velLogOk),1, ...
    '== 1',velLogOk,velLogInfo);

%% F. Fault detection: magnetometer and GNSS update gates (NAV-24)
% One MEKF step (dt = 1 microsecond, zero rate) with only the magnetometer, a
% 10 deg isotropic attitude covariance and the ideal-sensor settings of group M.
% The measurement is the true field rotated by an angle alpha about a body
% axis perpendicular to it. The NIS is sin(alpha)^2/(sigma^2 + sigma_mag^2) +
% (1 - cos(alpha))^2/sigma_mag^2 (the radial part of the residual is weighted
% by sigma_mag alone), so the vector gate opens near 25 deg here.
SF = SM; SF.mag_gate_enabled = true;
SF.mag_nis_limit = MEKF.mag_nis_limit; SF.mag_norm_tol = MEKF.mag_norm_tol;
mBody = Cn.'*mTrue;
perpendicular = cross(mBody,[0;0;1]); perpendicular = perpendicular/norm(perpendicular);
rotatedField = @(angleDeg,scale) scale*(cosd(angleDeg)*mBody + sind(angleDeg)*cross(perpendicular,mBody));
% F1: 5 deg residual accepted; the reported NIS equals r'S^-1 r computed here.
[q5,d5] = mekfMagDiag(fn.mekf,qTrue,rotatedField(5,1),mTrue,-Cn.'*gravityVector,LLA0(3),SF,false,GNSSConfig);
r5 = rotatedField(5,1) - mBody; H5 = skew3(mBody);
nisExpected = r5.'*((H5*deg2rad(10)^2*H5.' + SF.sigma_mag^2*eye(3))\r5);
add('F1','Vector update, 5 deg residual: accepted flag; NIS vs r''S^-1r (rel)', ...
    [d5(2) abs(d5(1)/nisExpected-1)],[1 0],'== 1, < 1e-9', ...
    d5(2)==1 && abs(d5(1)/nisExpected-1)<1e-9 && rad2deg(norm(navRotation(qTrue,q5)))>1,'NAV-24 gate');
% F2: 60 deg residual rejected: attitude unchanged.
[q60,d60] = mekfMagDiag(fn.mekf,qTrue,rotatedField(60,1),mTrue,-Cn.'*gravityVector,LLA0(3),SF,false,GNSSConfig);
add('F2',sprintf('Vector update, 60 deg residual (NIS %.1f > %.2f): rejected, attitude change [deg]', ...
    d60(1),SF.mag_nis_limit),rad2deg(norm(navRotation(qTrue,q60))),0,'< 1e-9 and flag 0', ...
    d60(2)==0 && rad2deg(norm(navRotation(qTrue,q60)))<1e-9,'MEKF.mag_nis_limit');
% F3: the field-magnitude check, true direction: 15 % high rejected, 5 % accepted.
[~,dHigh] = mekfMagDiag(fn.mekf,qTrue,rotatedField(0,1.15),mTrue,-Cn.'*gravityVector,LLA0(3),SF,false,GNSSConfig);
[~,dLow] = mekfMagDiag(fn.mekf,qTrue,rotatedField(0,1.05),mTrue,-Cn.'*gravityVector,LLA0(3),SF,false,GNSSConfig);
add('F3','Vector update, |B| 15 % / 5 % above the model: accepted flags (ratio reported)', ...
    [dHigh(2) dLow(2) dHigh(3) dLow(3)],[0 1 1.15 1.05],'flags exact, ratio 1e-12', ...
    dHigh(2)==0 && dLow(2)==1 && abs(dHigh(3)-1.15)<1e-12 && abs(dLow(3)-1.05)<1e-12, ...
    'MEKF.mag_norm_tol');
% F4: the field-magnitude check also applies to the heading-only mode.
[qH15,dH15] = mekfMagDiag(fn.mekf,qTrue,rotatedField(0,1.15),mTrue,-Cn.'*gravityVector,LLA0(3),SF,true,GNSSConfig);
[~,dH1] = mekfMagDiag(fn.mekf,qTrue,rotatedField(0,1),mTrue,-Cn.'*gravityVector,LLA0(3),SF,true,GNSSConfig);
add('F4','Heading-only mode, |B| 15 % high / exact: accepted flags',[dH15(2) dH1(2)],[0 1], ...
    'flags exact, attitude unchanged', ...
    dH15(2)==0 && dH1(2)==1 && rad2deg(norm(navRotation(qTrue,qH15)))<1e-9,'MEKF.mag_norm_tol');
% F5: gate disabled: the 60 deg residual and the 15 % magnitude are fused.
SFoff = SF; SFoff.mag_gate_enabled = false;
[q60off,d60off] = mekfMagDiag(fn.mekf,qTrue,rotatedField(60,1),mTrue,-Cn.'*gravityVector,LLA0(3),SFoff,false,GNSSConfig);
[~,dHighOff] = mekfMagDiag(fn.mekf,qTrue,rotatedField(0,1.15),mTrue,-Cn.'*gravityVector,LLA0(3),SFoff,false,GNSSConfig);
add('F5','Gate disabled: 60 deg residual and 15 % magnitude accepted; attitude change [deg]', ...
    rad2deg(norm(navRotation(qTrue,q60off))),NaN,'flags 1, change > 10', ...
    d60off(2)==1 && dHighOff(2)==1 && rad2deg(norm(navRotation(qTrue,q60off)))>10, ...
    'MEKF.mag_gate_enabled');
% F6: GNSS gate. One update from an isotropic 10 m prior (group W settings):
% 5 m off in Down is accepted, 50 m off is rejected and leaves the position.
SG = SW; SG.gnss_correlated_enabled = false;
gateGnss = GNSSConfig;
gnssAccepted = zeros(1,2); gnssMoved = zeros(1,2); offsets = [5 50];
for j=1:2
    P = zeros(16); P(7:9,7:9) = priorVariance*eye(3);
    a = {1e-6,zeros(3,1),-quatToDcm(qTrue).'*gravityVector,85000,[1;0;0],LLA0(3), ...
        [0;0;offsets(j)],fixInfo,[1;0;0],qTrue,zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1),P, ...
        false,false,true,10,-1,false,false,SG,[0;0],gateGnss,[1;-1],zeros(4,1)};
    [~,~,pG,~,~,~,~,gnssDiag] = feval(fn.mekf,a{:});
    gnssAccepted(j) = gnssDiag(2); gnssMoved(j) = norm(pG);
end
add('F6',sprintf('GNSS gate %.2f: fix 5 m / 50 m off accepted flags; position change at 50 m [m]', ...
    gateGnss.Navigation.NISLimit),[gnssAccepted gnssMoved(2)],[1 0 0],'flags exact, change < 1e-9', ...
    isequal(gnssAccepted,[1 0]) && gnssMoved(2)<1e-9 && gnssMoved(1)>1,'GNSSConfig.Navigation.NISLimit');
% F7: defaults and model wiring.
chi2Limit = 2*gammaincinv(0.999,1.5);   % chi-square, 3 dof, 99.9 %
defaultsOk = MEKF.mag_gate_enabled && abs(MEKF.mag_nis_limit-chi2Limit)<0.01 && ...
    MEKF.mag_norm_tol==0.10 && abs(GNSSConfig.Navigation.NISLimit-chi2Limit)<0.01;
add('F7',sprintf(['Defaults: magnetometer gate on, NIS limit %.2f and GNSS NIS limit %.2f ' ...
    '(chi-square 3 dof 99.9 %% = %.3f), |B| tolerance %.2f'],MEKF.mag_nis_limit, ...
    GNSSConfig.Navigation.NISLimit,chi2Limit,MEKF.mag_norm_tol),double(defaultsOk),1,'== 1', ...
    defaultsOk,'mekfSettings, sensorSettings');
add('F7','Magnetometer diagnostics logged (MEKF -> 3 -> mag_updates)',double(magLogOk),1, ...
    '== 1',magLogOk,magLogInfo);

%% L. Launch detection and coarse alignment (NAV-09)
% L1: TRIAD recovers the attitude exactly from noise-free gravity and field.
worst = 0; rng(11);
for k=1:50
    qk = randn(4,1); qk = qk/norm(qk);
    Ck = quatToDcm(qk);
    qa = mekfCoarseAlignment(-Ck.'*gravityVector,Ck.'*fieldPad,fieldPad);
    worst = max(worst,rad2deg(norm(navRotation(qa,qk))));
end
add('L1','TRIAD alignment, 50 random attitudes, exact inputs: worst error [deg]',worst,0, ...
    '< 1e-9',worst<1e-9,'mekfCoarseAlignment');
% L2: a zero initial quaternion makes the MEKF align at its first step.
SL = SM; SL.acc_force_noise_enabled = false;
a = {1e-6,zeros(3,1),-Cn.'*gravityVector,85000,Cn.'*fieldPad,LLA0(3),zeros(3,1),zeros(8,1), ...
    fieldPad,zeros(4,1),zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1),zeros(16),false,false, ...
    false,10,-1,false,false,SL,[0;0],GNSSConfig,[1;-1],zeros(4,1)};
qAligned = feval(fn.mekf,a{:});
alignError = rad2deg(norm(navRotation(qAligned,qTrue)));
add('L2','MEKF first step from the zero quaternion: error to true attitude [deg]', ...
    alignError,0,'< 1e-6',alignError<1e-6,'coarse alignment in MEKF');
% L3: detector sequence: 1 g, a 3-sample spike at 6 s, an early spike at 2 s
% (before the minimum time), then 3 g from 10 s; detection on the N-th step.
tt = (0:0.02:12).';
force = 9.80665*ones(numel(tt),1);
force(tt>=2 & tt<2.2) = 40;                % 10 samples before min time: ignored
force(tt>5.99 & tt<6.05) = 40;             % 3 samples (6.00, 6.02, 6.04) < N
force(tt>9.99) = 30;                       % sustained from 10.00 s
SD = MEKF; SD.launch_detect_enabled = true;
stationaryOut = false(numel(tt),1); state = [0;0;-1];
for k=1:numel(tt)
    [stationaryOut(k),state] = feval(fn.launch,tt(k),[0;0;-force(k)],state,SD,stationaryTime);
end
expectedLaunch = 10+(MEKF.launch_detect_samples-1)*0.02;
spike = tt>5.99 & tt<6.05;
pauseOk = all(~stationaryOut(spike)) && all(stationaryOut(tt>=6.05 & tt<9.99)) && ...
    all(stationaryOut(tt<5.99));
add('L3','Launch latched at [s]; pad updates pause from the first step above threshold', ...
    [tt(find(~stationaryOut & tt>9.99,1)) state(3)],[10 expectedLaunch],'1e-9', ...
    abs(state(3)-expectedLaunch)<1e-9 && all(~stationaryOut(tt>9.99)) && pauseOk, ...
    'Launch Detector');
add('L3','3-sample spike at 6 s pauses then resumes the pad; spike before min time ignored', ...
    double(pauseOk),1,'== 1',pauseOk,'Launch Detector');
SD.launch_detect_enabled = false; legacyOk = true; state = [0;0;-1];
for k=1:numel(tt)
    [s1,state] = feval(fn.launch,tt(k),[0;0;-force(k)],state,SD,7.5);
    legacyOk = legacyOk && (s1 == (tt(k) < 7.5));
end
add('L3','Detection disabled: stationary == t < stationaryTime (legacy)',double(legacyOk),1, ...
    '== 1',legacyOk,'Launch Detector');
add('L4',sprintf('Initial quaternion q0 with init_attitude_from_sensors = %d', ...
    MEKF.init_attitude_from_sensors),q0Base.',NaN,'zero if from sensors', ...
    (MEKF.init_attitude_from_sensors && all(q0Base==0)) || ...
    (~MEKF.init_attitude_from_sensors && abs(norm(q0Base)-1)<1e-12),'rocketPlantMain');

%% P. Covariance transition of the code vs finite differences of its propagation
S = MEKF; S.sigma_g = 0; S.sigma_a = 0; S.sigma_bg = 0; S.sigma_ba = 0;
S.gyro_gsens_compensation = false;    % ideal gyro inputs: no g-sensitivity
S.acc_force_noise_enabled = false;    % Phi is read from P after one step
S.gyro_rate_noise_enabled = false;
S.baro_scale_enabled = false;
S.phi_order = 1;                      % P1/P2: the first-order transition
dt = 0.02; gyro = [0.2; -0.1; 3]; bg = [1e-3; -2e-3; 5e-4];
args = @(qq,vv,ppp,bgg,baa,P) {dt,gyro,acc,85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0], ...
    qq,vv,ppp,bgg,baa,P,false,false,false,10,-1,false,false,S,[0;0],GNSSConfig,[1;-1],zeros(4,1)};
PhiCode = mekfTransition(fn.mekf,args,q,v,pp,bg,ba);
a = args(q,v,pp,bg,ba,zeros(16)); [qn,vn,pnn] = feval(fn.mekf,a{:});
PhiFd = zeros(15); hh = 1e-6;
for i=1:15
    d = zeros(15,1); d(i) = hh;
    a = args(perturb(d(1:3)),v+d(4:6),pp+d(7:9),bg+d(10:12),ba+d(13:15),zeros(16));
    [qq,vv,ppp] = feval(fn.mekf,a{:});
    dq = quatMultiply([-qn(1:3); qn(4)],qq);
    PhiFd(:,i) = [2*dq(1:3)*sign(dq(4)); vv-vn; ppp-pnn; d(10:12); d(13:15)]/hh;
end
velAtt = norm(PhiCode(4:6,1:3)-PhiFd(4:6,1:3))/norm(PhiFd(4:6,1:3));
add('P1','Phi velocity<-attitude at boost (|f| = 150, |w| = 3): code vs FD (rel)',velAtt,0, ...
    '< 10% (first-order Phi, NAV-13)',velAtt<0.10,'regression guard');
add('P2','Phi position<-attitude: code vs FD (abs) [m/rad]', ...
    norm(PhiCode(7:9,1:3)-PhiFd(7:9,1:3)),norm(PhiFd(7:9,1:3)),'info',[], ...
    '0.5 C skew(f) dt^2 omitted at phi_order 1 (NAV-13)');
% P3: MEKF.phi_order (NAV-13). The same boost step with the Taylor series of
% expm(F*dt) to orders 1-3; relative error of three blocks against the finite
% differences of the code's own propagation. Order 2 must improve each block.
phiBlocks = {'velocity<-attitude',4:6,1:3; 'position<-attitude',7:9,1:3; ...
    'position<-accelerometer bias',7:9,13:15};
orderError = zeros(size(phiBlocks,1),3);
for order = 1:3
    SO = S; SO.phi_order = order;
    argsOrder = @(qq,vv,ppp,bgg,baa,P) {dt,gyro,acc,85000,[1;0;0],LLA0(3),zeros(3,1), ...
        zeros(8,1),[1;0;0],qq,vv,ppp,bgg,baa,P,false,false,false,10,-1,false,false,SO, ...
        [0;0],GNSSConfig,[1;-1],zeros(4,1)};
    PhiOrder = mekfTransition(fn.mekf,argsOrder,q,v,pp,bg,ba);
    for ib = 1:size(phiBlocks,1)
        rr = phiBlocks{ib,2}; cc = phiBlocks{ib,3};
        orderError(ib,order) = norm(PhiOrder(rr,cc)-PhiFd(rr,cc))/norm(PhiFd(rr,cc));
    end
end
for ib = 1:size(phiBlocks,1)
    add('P3',sprintf('Phi %s vs FD (rel), phi_order 1 / 2 / 3',phiBlocks{ib,1}),orderError(ib,:), ...
        NaN,'order 2 < order 1',orderError(ib,2) < orderError(ib,1),'MEKF.phi_order');
end
add('P4','Default MEKF.phi_order',MEKF.phi_order,1,'== 1',MEKF.phi_order==1,'mekfSettings');

%% S. Strapdown accuracy (noise-free point samples, information)
cases = {'constant rate and force (boost)',@(t)[0.3;-0.2;4],@(t)[0.5;-0.3;150]; ...
    'coning 2 Hz, 0.2 rad/s, axial 150 m/s^2',@(t)[0.2*cos(4*pi*t);0.2*sin(4*pi*t);3],@(t)[0;0;150]};
x0 = rocketPlantInitialize(Rocket); qStart = x0(7:10);
gravityAt = @(downM) mekfNormalGravity(MEKF.gravity_latitude_rad,LLA0(3)-downM);
for c=1:size(cases,1)
    wf = cases{c,2}; ff = cases{c,3}; T = 4;
    ode = @(t,y) [0.5*[y(4)*wf(t)+cross(y(1:3),wf(t)); -dot(y(1:3),wf(t))]; ...
        rocketPlantRotation(y(1:4))*ff(t)+[0;0;gravityAt(y(10))]; y(5:7)];
    [~,Y] = ode45(ode,0:dt:T,[qStart;0;0;0;0;0;0],odeset('RelTol',1e-12,'AbsTol',1e-12));
    qe = qStart; ve = zeros(3,1); pe = zeros(3,1);
    for k=2:size(Y,1)
        tk = (k-1)*dt;
        a = {dt,wf(tk),ff(tk),85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0],qe,ve,pe, ...
            zeros(3,1),zeros(3,1),zeros(16),false,false,false,10,-1,false,false,S, ...
            [0;0],GNSSConfig,[1;-1],zeros(4,1)};
        [qe,ve,pe] = feval(fn.mekf,a{:});
    end
    qt = Y(end,1:4).'; qt = qt/norm(qt); dq = quatMultiply([-qe(1:3); qe(4)],qt);
    add('S1',sprintf('Strapdown after 4 s, %s: attitude error [deg]',cases{c,1}), ...
        rad2deg(2*norm(dq(1:3))),0,'info',[],'first-order strapdown (NAV-13)');
    add('S2',sprintf('Strapdown after 4 s, %s: velocity error [m/s]',cases{c,1}), ...
        norm(ve-Y(end,5:7).'),0,'info',[],'end-interval DCM, point samples');
    add('S3',sprintf('Strapdown after 4 s, %s: position error [m]',cases{c,1}), ...
        norm(pe-Y(end,8:10).'),0,'info',[],'');
end

%% T. Trapezoidal attitude step (NAV-07 follow-up)
% T1: a spin-up about a fixed axis with the rate rising linearly from 0 to
% 10 rad/s in 4 s (about the IREC burn), from a stationary start with the rate
% memory fed back. The rotation is exactly alpha*T^2/2 = 20 rad. The
% trapezoidal step is exact for a linear rate; the end-point rule over-rotates
% by dt/2 times the rate change, exactly 0.1 rad.
ST = S;   % noise-free, ideal-sensor settings of group P
axisT = [0.3; -0.2; 1]/norm([0.3; -0.2; 1]); alphaT = 2.5; TT = 4;
angleT = 0.5*alphaT*TT^2;
qTrueT = quatMultiply(qStart,[sin(angleT/2)*axisT; cos(angleT/2)]);
spinError = zeros(1,2); spinMemory = zeros(4,2);
for j=1:2
    ST.gyro_trapezoid_enabled = j==1;
    qe = qStart; ve = zeros(3,1); pe = zeros(3,1); memory = [zeros(3,1); 1];
    for k=1:round(TT/dt)
        a = {dt,alphaT*k*dt*axisT,[0;0;0],85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0], ...
            qe,ve,pe,zeros(3,1),zeros(3,1),zeros(16),false,false,false,10,-1,false,false,ST, ...
            [0;0],GNSSConfig,[1;-1],memory};
        [qe,ve,pe,~,~,~,~,~,~,~,~,memory] = feval(fn.mekf,a{:});
    end
    dq = quatMultiply([-qe(1:3); qe(4)],qTrueT);
    spinError(j) = 2*asin(min(1,norm(dq(1:3))));
    spinMemory(:,j) = memory;
end
add('T1','Spin-up 0 -> 10 rad/s in 4 s, trapezoidal step: attitude error [rad]',spinError(1),0, ...
    '< 1e-9',spinError(1)<1e-9,'MEKF.gyro_trapezoid_enabled');
add('T1','Same spin-up, end-point rule: attitude error = dt/2 x rate change [rad]',spinError(2), ...
    0.5*dt*alphaT*TT,'rel 1e-9',abs(spinError(2)/(0.5*dt*alphaT*TT)-1)<1e-9,'NAV-13');
% T2: the memory output is the corrected rate of the step and a valid flag.
bgT = [1e-3; -2e-3; 5e-4]; wT = [0.2; -0.1; 3];
a = {dt,wT,[0;0;0],85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0],qStart,zeros(3,1), ...
    zeros(3,1),bgT,zeros(3,1),zeros(16),false,false,false,10,-1,false,false,S,[0;0], ...
    GNSSConfig,[1;-1],zeros(4,1)};
[~,~,~,~,~,~,~,~,~,~,~,memoryT] = feval(fn.mekf,a{:});
add('T2','Rate memory output = [gyro - bg; 1]',norm(memoryT-[wT-bgT; 1]),0,'== 0', ...
    isequal(memoryT,[wT-bgT; 1]),'gyro_rate_out');
% T3: with no valid previous rate (first step) the trapezoidal option takes
% the current rate, so the step equals the end-point rule bit for bit.
qOn = zeros(4,2);
for j=1:2
    ST.gyro_trapezoid_enabled = j==1;
    a = {dt,wT,[0;0;0],85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0],qStart,zeros(3,1), ...
        zeros(3,1),zeros(3,1),zeros(3,1),zeros(16),false,false,false,10,-1,false,false,ST,[0;0], ...
        GNSSConfig,[1;-1],zeros(4,1)};
    qOn(:,j) = feval(fn.mekf,a{:});
end
add('T3','First step (memory invalid): trapezoidal option = end-point rule',norm(qOn(:,1)-qOn(:,2)), ...
    0,'== 0',isequal(qOn(:,1),qOn(:,2)),'gyro_rate_in(4) = 0');
% T4 (information): the coning case of group S with both rules. The step has
% no coning correction (1/12)(w_prev x w)dt^2, so a fast-precessing axis keeps
% a residual error.
wf = cases{2,2}; ff = cases{2,3};
ode = @(t,y) [0.5*[y(4)*wf(t)+cross(y(1:3),wf(t)); -dot(y(1:3),wf(t))]; ...
    rocketPlantRotation(y(1:4))*ff(t)+[0;0;gravityAt(y(10))]; y(5:7)];
[~,Y] = ode45(ode,0:dt:TT,[qStart;0;0;0;0;0;0],odeset('RelTol',1e-12,'AbsTol',1e-12));
qt = Y(end,1:4).'; qt = qt/norm(qt); coningError = zeros(1,2);
for j=1:2
    ST.gyro_trapezoid_enabled = j==1;
    qe = qStart; ve = zeros(3,1); pe = zeros(3,1); memory = [wf(0); 1];
    for k=2:size(Y,1)
        a = {dt,wf((k-1)*dt),ff((k-1)*dt),85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0], ...
            qe,ve,pe,zeros(3,1),zeros(3,1),zeros(16),false,false,false,10,-1,false,false,ST, ...
            [0;0],GNSSConfig,[1;-1],memory};
        [qe,ve,pe,~,~,~,~,~,~,~,~,memory] = feval(fn.mekf,a{:});
    end
    dq = quatMultiply([-qe(1:3); qe(4)],qt); coningError(j) = rad2deg(2*norm(dq(1:3)));
end
add('T4',sprintf('Strapdown after 4 s, %s: attitude error, trapezoidal / end-point [deg]',cases{2,1}), ...
    coningError,0,'info',[],'no coning correction');
% T5: default and model wiring.
add('T5','Default: trapezoidal attitude step on',double(MEKF.gyro_trapezoid_enabled),1,'== 1', ...
    logical(MEKF.gyro_trapezoid_enabled),'mekfSettings');
add('T6','Rate memory wired through a Unit Delay with zero initial state',double(rateMemoryOk),1, ...
    '== 1',rateMemoryOk,rateMemoryInfo);

%% G. Onboard gravity vs the truth plant (NAV-14/23)
heights = [LLA0(3), LLA0(3)+3500];
gravityError = 0;
for k=1:numel(heights)
    gTruth = feval(truthGravity,[0;0;heights(k)],LLA0);
    gravityError = max(gravityError,abs(mekfNormalGravity(MEKF.gravity_latitude_rad,heights(k))-gTruth(3)));
end
add('G1','Onboard normal gravity vs truth WGS-84 block, pad and +3.5 km [m/s^2]', ...
    gravityError,0,'1e-12',gravityError<1e-12,'mekfNormalGravity');
% End to end: at rest with the truth specific force and no aiding, the filter
% must not accelerate (the old constant 9.80665 gave 0.15 m/s after 10 s).
gTruth = feval(truthGravity,[0;0;LLA0(3)],LLA0);
qe = qStart; ve = zeros(3,1); pe = zeros(3,1);
fRest = -quatToDcm(qStart).'*gTruth;
for k=1:500
    a = {dt,zeros(3,1),fRest,85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0],qe,ve,pe, ...
        zeros(3,1),zeros(3,1),zeros(16),false,false,false,10,-1,false,false,S, ...
        [0;0],GNSSConfig,[1;-1],zeros(4,1)};
    [qe,ve,pe] = feval(fn.mekf,a{:});
end
add('G2','Unaided MEKF at rest for 10 s with truth gravity: velocity [m/s]',norm(ve),0, ...
    '< 1e-6',norm(ve)<1e-6,'MEKF uses local gravity');

%% R. Reference models vs truth
[~,Bt] = feval(fn.magenv,[Rocket.Latitude;Rocket.Longitude;LLA0(3)], ...
    Environment.IGRF.g,Environment.IGRF.h,13,0,zeros(3,1),0);
[~,Bn] = feval(fn.magnav,[Rocket.Latitude;Rocket.Longitude;LLA0(3)], ...
    Environment.IGRF.g,Environment.IGRF.h,Environment.IGRF.order,0);
anglePad = acosd(min(1,dot(Bt,Bn)/norm(Bt)/norm(Bn)));
add('R1','Magnetic reference direction, onboard vs truth (degree 13) at the pad [deg]', ...
    anglePad,0,'< 1e-6',anglePad<1e-6,sprintf('NAV-03, onboard degree %d',Environment.IGRF.order));
horizontal = hypot(Bt(1),Bt(2));
add('R2',sprintf('Heading error per 1 uT across the horizontal field (%.1f uT) [deg]', ...
    horizontal*1e6),atand(1e-6/horizontal),0,'info',[],'SEN-22');
hs = (0:250:5000).'; truthPressure = zeros(size(hs)); modelPressure = truthPressure;
[~,~,padPressure] = rocketWeatherConditions(LLA0(3),Rocket,Weather,zeros(3,1));
for i=1:numel(hs)
    [~,~,truthPressure(i)] = rocketWeatherConditions(LLA0(3)+hs(i),Rocket,Weather,zeros(3,1));
    modelPressure(i) = baroScalePressure(-hs(i),LLA0(3),padPressure,1.0);
end
dpdh = zeros(size(hs));
for i=1:numel(hs), [~,dd] = ISA_model(-hs(i),LLA0(3)); dpdh(i) = -dd; end
add('R3','Barometric model (s = 1, pad-zeroed) altitude error vs truth, max 0-5 km [m]', ...
    max(abs((modelPressure-truthPressure)./dpdh)),0,'info',[],'NAV-02');

%% I. Initialization (NAV-21)
e = Sensor.Acc.Error; g0 = 9.80665;
budget = sqrt(max(abs(e.Bias))^2+(g0*max(abs(e.ScaleFactor)))^2+ ...
    (g0*norm(e.MountingRotation))^2+(g0*max(abs(e.NonOrthogonality)))^2);
priorSigma = sqrt(diag(P0(13:15,13:15))).';
add('I1',sprintf('Accelerometer-bias prior sigma = 1 g error budget of the %s profile [m/s^2]', ...
    Sensor.ErrorProfile),priorSigma,budget*[1 1 1],'rel 1e-12', ...
    max(abs(priorSigma/budget-1))<1e-12,'rocketPlantMain P0');

%% A. Accelerometer attitude information only on the pad (NAV-10)
add('A1','MEKF block has no in-flight accelerometer-tilt input (use_acc_tilt)', ...
    double(hasTiltInput),0,'== 0',~hasTiltInput,'NAV-10 decision');
% One MEKF step (dt = 1 microsecond, zero rate) with only the accelerometer:
% its reading is the gravity direction of an attitude tilted 10 deg from the
% estimate. Flight mode must leave the attitude alone; the pad (stationary)
% update must move it toward the reading.
SA = MEKF; SA.gyro_gsens_compensation = false; SA.acc_force_noise_enabled = false;
SA.gyro_rate_noise_enabled = false;
SA.baro_scale_enabled = false; SA.baro_zero_enabled = false;
qSeen = quatNormalize(quatMultiply(qTrue,deltaQuat(deg2rad([10;0;0]))));
fSeen = -quatToDcm(qSeen).'*gravityVector;
PA = zeros(16); PA(1:3,1:3) = deg2rad(10)^2*eye(3); PA(13:15,13:15) = 1e-8*eye(3);
moved = zeros(1,2);
for j=1:2
    onPad = j==2;
    a = {1e-6,zeros(3,1),fSeen,85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0], ...
        qTrue,zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1),PA,false,false,false,10,-1, ...
        onPad,onPad,SA,[0;0],GNSSConfig,[1;-1],zeros(4,1)};
    qA = feval(fn.mekf,a{:});
    moved(j) = rad2deg(norm(navRotation(qTrue,qA)));
end
add('A2','Flight mode: attitude change from an accelerometer reading tilted 10 deg [deg]', ...
    moved(1),0,'< 1e-9',moved(1)<1e-9,'NAV-10: no accelerometer attitude update in flight');
add('A3','Pad mode: attitude change toward the same reading [deg]',moved(2),10,'> 5', ...
    moved(2)>5,'stationary accelerometer update (zeroUpdate)');

%% H. Rail attitude update on the pad (NAV-21)
% One step (dt = 1 microsecond, zero rate) from the true attitude, with the
% accelerometer reading exactly its gravity, so the stationary updates leave
% the attitude alone; the rail is surveyed 1 deg steeper than the true nose.
% 10 deg attitude covariance, no magnetometer, settings of group A.
SH = SA; SH.sigma_rail = deg2rad(0.5);
CTrueH = quatToDcm(qTrue); noseTrue = CTrueH(:,3);
SH.rail_inclination = asin(-noseTrue(3)) + deg2rad(1);
SH.rail_heading = atan2(noseTrue(2),noseTrue(1));
railDirection = [cos(SH.rail_inclination)*cos(SH.rail_heading); ...
    cos(SH.rail_inclination)*sin(SH.rail_heading); -sin(SH.rail_inclination)];
fRest = -CTrueH.'*gravityVector;
PH = zeros(16); PH(1:3,1:3) = deg2rad(10)^2*eye(3); PH(13:15,13:15) = 1e-8*eye(3);
railCases = [false true; true true; true false];   % [enabled, on the pad]
railNose = zeros(1,3); railRoll = zeros(1,3); railMoved = zeros(1,3);
for j = 1:3
    SH.rail_update_enabled = railCases(j,1); onPad = railCases(j,2);
    a = {1e-6,zeros(3,1),fRest,85000,[1;0;0],LLA0(3),zeros(3,1),zeros(8,1),[1;0;0], ...
        qTrue,zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1),PH,false,false,false,10,-1, ...
        onPad,onPad,SH,[0;0],GNSSConfig,[1;-1],zeros(4,1)};
    qH = feval(fn.mekf,a{:}); CH = quatToDcm(qH);
    railNose(j) = acosd(min(1,dot(CH(:,3),railDirection)));
    change = navRotation(qTrue,qH);
    railMoved(j) = rad2deg(norm(change)); railRoll(j) = rad2deg(abs(dot(change,noseTrue)));
end
add('H1','Pad, rail 1 deg off the nose: nose-to-rail angle after one step, off / on [deg]', ...
    railNose(1:2),[1 0],'off 1, on < 0.1',abs(railNose(1)-1)<1e-6 && railNose(2)<0.1, ...
    'MEKF.rail_update_enabled');
add('H2','Pad, update on: roll change about the nose (not observed) [deg]',railRoll(2),0, ...
    '< 1e-6',railRoll(2)<1e-6,'H = -C_nb skew(e_z)');
add('H3','Flight mode (no pad): attitude change with the update on [deg]',railMoved(3),0, ...
    '< 1e-9',railMoved(3)<1e-9,'pad only (zeroUpdate)');
railDefaultsOk = ~MEKF.rail_update_enabled && MEKF.sigma_rail==deg2rad(0.5) && ...
    MEKF.rail_inclination==Rocket.LaunchInclination && MEKF.rail_heading==Rocket.LaunchHeading;
add('H4','Defaults: rail update off, sigma 0.5 deg, rail angles = Rocket launch inclination/heading', ...
    double(railDefaultsOk),1,'== 1',railDefaultsOk,'mekfSettings, rocketPlantMain');

%% N. Onboard calibration correction (NAV-18)
% N1: the correction inverts the calibration models exactly. Random
% parameters (bias, 3x3 K, second-order term, g-sensitivity, magnetometer,
% body rotation); body-frame truth -> calibration frame -> raw outputs.
rng(18);
Cn = navCalibrationIdentity(); Cn.Enabled = true;
Cn.Acc.Bias = 0.2*randn(3,1); Cn.Acc.K = eye(3) + 0.02*randn(3); Cn.Acc.K2 = 1e-5*randn(3,1);
Cn.Gyro.Bias = 0.01*randn(3,1); Cn.Gyro.K = eye(3) + 0.02*randn(3); Cn.Gyro.K2 = 1e-5*randn(3,1);
Cn.Gyro.G = 1e-4*randn(3);
Cn.Mag.Bias = 2e-6*randn(3,1); Cn.Mag.K = eye(3) + 0.02*randn(3);
Cn.Rotation = quatToDcm(quatNormalize(randn(4,1)));
forwardRaw = @(C,fB,wB,BB) deal( ...
    C.Gyro.Bias + C.Gyro.K*(C.Rotation.'*wB) + C.Gyro.K2.*(C.Gyro.K*(C.Rotation.'*wB)).^2 + ...
        C.Gyro.G*(C.Rotation.'*fB), ...
    C.Acc.Bias + C.Acc.K*(C.Rotation.'*fB) + C.Acc.K2.*(C.Acc.K*(C.Rotation.'*fB)).^2, ...
    C.Mag.Bias + C.Mag.K*(C.Rotation.'*BB));
worstN1 = 0;
for k = 1:200
    fB = 150*randn(3,1); wB = 10*randn(3,1); BB = 50e-6*randn(3,1);
    [yG,yA,yM] = forwardRaw(Cn,fB,wB,BB);
    [wH,fH,BH] = navCalibrationCorrect(yG,yA,yM,Cn);
    worstN1 = max([worstN1, norm(fH-fB)/norm(fB), norm(wH-wB)/norm(wB), norm(BH-BB)/norm(BB)]);
end
add('N1','Correction inverts the calibration models (200 random samples): max relative error', ...
    worstN1,0,'< 1e-10',worstN1 < 1e-10,'navCalibrationCorrect');
% N2: same result as the offline tool imuCalibrationApply (calibration frame).

Cr = Cn; Cr.Rotation = eye(3);
YA = zeros(3,50); YG = zeros(3,50); fOn = zeros(3,50); wOn = zeros(3,50);
for k = 1:50
    [YG(:,k),YA(:,k),~] = forwardRaw(Cr,150*randn(3,1),10*randn(3,1),zeros(3,1));
    [wOn(:,k),fOn(:,k)] = navCalibrationCorrect(YG(:,k),YA(:,k),zeros(3,1),Cr);
end
calApply = struct('Acc',Cr.Acc,'Gyro',Cr.Gyro);
[fOff,wOff] = imuCalibrationApply(calApply,YA,YG);
differenceN2 = max([max(abs(fOn - fOff),[],'all')/max(abs(fOff),[],'all'), ...
    max(abs(wOn - wOff),[],'all')/max(abs(wOff),[],'all')]);
add('N2','Onboard correction vs imuCalibrationApply (50 samples): max relative difference', ...
    differenceN2,0,'< 1e-12',differenceN2 < 1e-12,'same calibration law offline and on board');
% N3: disabled (the default) passes the samples through bit-identically.
yIn = {10*randn(3,1),150*randn(3,1),50e-6*randn(3,1)};
[wP,fP,BP] = navCalibrationCorrect(yIn{:},navCalibrationIdentity());
add('N3','Disabled correction returns the raw samples unchanged',double(isequal({wP,fP,BP},yIn)), ...
    1,'== 1',isequal({wP,fP,BP},yIn),'navCalibrationIdentity');
% N4: model wiring.
wired = all(strcmp(feedSource,'Calibration Correction')) && ...
    contains(correctionScript,'navCalibrationCorrect(gyro_raw, acc_raw, mag_raw, NavCalibration)');
add('N4','MEKF gyro/acc/mag and Launch Detector acc are fed by the Calibration Correction block', ...
    double(wired),1,'== 1',wired,strjoin(feedSource.',', '));
% N5: default settings, and a calibration loaded from a file.
defaultOk = ~navCalibration.Enabled && MEKF.gyro_gsens_compensation;
add('N5','Default: correction disabled, MEKF g-sensitivity compensation on', ...
    double(defaultOk),1,'== 1',defaultOk,'navCalibrationSettings ''none''');
calibrationFile = fullfile(workFolder,'navcal-test.mat');
Cf = Cn;                                   % with tiny bench uncertainties
for name = {'Bias','ScaleFactor','NonOrthogonality','MountingRotation'}
    Cf.Uncertainty.Acc.(name{1}) = 1e-9*ones(3,1);
    Cf.Uncertainty.Gyro.(name{1}) = 1e-9*ones(3,1);
end
fileContent = struct('NavCalibration',Cf); save(calibrationFile,'-struct','fileContent');
[navFromFile,mekfFromFile,P0FromFile] = initWithCalibrationFile(navigationDirectory,calibrationFile);
fileOk = navFromFile.Enabled && isequal(navFromFile.Gyro.G,Cn.Gyro.G) && ...
    isequal(navFromFile.Rotation,Cn.Rotation) && ~mekfFromFile.gyro_gsens_compensation;
add('N5','File source: calibration loaded, MEKF g-sensitivity compensation switched off', ...
    double(fileOk),1,'== 1',fileOk,'NavCalibrationSource ''file''; rocketPlantMain');
% N6: with tiny calibration uncertainties the MEKF error budget is floored at
% the 'calibrated' profile: the same k coefficients and bias prior as that profile.
floorProfile = imuLoadSensorSettings('calibrated');
ea = floorProfile.Acc.Error; eg = floorProfile.Gyro.Error;
kAccFloor = sqrt(max(abs(ea.ScaleFactor))^2 + norm(ea.MountingRotation)^2 + max(abs(ea.NonOrthogonality))^2);
kGyroFloor = sqrt(max(abs(eg.ScaleFactor))^2 + max(abs(eg.NonOrthogonality))^2);
priorFloor = sqrt(max(abs(ea.Bias))^2 + (9.80665*max(abs(ea.ScaleFactor)))^2 + ...
    (9.80665*norm(ea.MountingRotation))^2 + (9.80665*max(abs(ea.NonOrthogonality)))^2);
floorValues = [mekfFromFile.acc_force_noise_k mekfFromFile.gyro_rate_noise_k sqrt(P0FromFile(13,13))];
floorExpected = [kAccFloor kGyroFloor priorFloor];
add('N6','Calibration on, tiny uncertainties: k_acc, k_gyro, bias prior [m/s^2] = calibrated-profile floor', ...
    floorValues,floorExpected,'rel 1e-12',max(abs(floorValues./floorExpected - 1)) < 1e-12, ...
    'rocketPlantMain error budget');
% T7: gyro process noise by calibration state (NAV-07 follow-up): uncalibrated
% sensors keep sigma_g; a loaded calibration selects sigma_g_calibrated.
rawMekf = rawMekfSettings(navigationDirectory);
expectedDefault = rawMekf.sigma_g;
if strcmp(Sensor.ErrorProfile,'calibrated') || navCalibration.Enabled
    expectedDefault = rawMekf.sigma_g_calibrated;
end
sigmaGValues = [MEKF.sigma_g mekfFromFile.sigma_g];
sigmaGExpected = [expectedDefault rawMekf.sigma_g_calibrated];
add('T7',sprintf('sigma_g: default (%s profile, calibration %d), file calibration [rad/sqrt(s)]', ...
    Sensor.ErrorProfile,navCalibration.Enabled),sigmaGValues,sigmaGExpected,'== ', ...
    isequal(sigmaGValues,sigmaGExpected),'rocketPlantMain, mekfSettings');

%% B. Barometer-scale estimator and its MEKF integration
try
    checkBaroScaleEstimator();
    estimatorPassed = true; estimatorMessage = '';
catch exception
    estimatorPassed = false; estimatorMessage = exception.message;
end
add('B1',['checkBaroScaleEstimator ' estimatorMessage],double(estimatorPassed),1,'passes', ...
    estimatorPassed,'tracked check');
integrationFolder = fullfile(workFolder,'baroIntegration'); mkdir(integrationFolder);
sourceFile = fullfile(workFolder,'mekfSource.txt');
fid = fopen(sourceFile,'w'); fwrite(fid,mekfSource); fclose(fid);
try
    checkBaroScaleIntegration(sourceFile,MEKF,GNSSConfig,integrationFolder);
    integrationPassed = true; integrationMessage = '';
catch exception
    integrationPassed = false; integrationMessage = exception.message;
end
add('B2',['checkBaroScaleIntegration on the embedded MEKF ' integrationMessage], ...
    double(integrationPassed),1,'passes',integrationPassed,'NAV-17 wrapper');

%% Report
results = {rows.Result};
failed = strcmp(results,'FAIL');
report = struct('Passed',~any(failed), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'PassCount',nnz(strcmp(results,'PASS')),'FailCount',nnz(failed), ...
    'InfoCount',nnz(strcmp(results,'INFO')),'Checks',rows);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    fid = fopen(fullfile(outputDirectory,'navigation-checks.json'),'w');
    assert(fid>=0,'NavigationCheck:OutputFile','Cannot write the JSON report.');
    fwrite(fid,jsonencode(report,'PrettyPrint',true));
    fclose(fid);
end
fprintf('Navigation checks: %d PASS, %d FAIL, %d INFO\n', ...
    report.PassCount,report.FailCount,report.InfoCount);
failedIds = unique({rows(failed).Id},'stable');
assert(report.Passed,'NavigationCheck:Failed','Navigation checks failed: %s.', ...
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

function [navCal,mekf,P0] = initWithCalibrationFile(navigationDirectory,file)
% rocketPlantMain.m in this function's workspace with a calibration file.
NavCalibrationSource = 'file'; %#ok<NASGU> consumed by navCalibrationSettings.m
NavCalibrationFile = file; %#ok<NASGU>
evalc('run(fullfile(navigationDirectory,''scripts'',''initialization'',''rocketPlantMain.m''))');
navCal = eval('NavCalibration');
mekf = eval('MEKF');
P0 = eval('P0');
end

function MEKF = rawMekfSettings(navigationDirectory)
% mekfSettings.m alone, before rocketPlantMain.m adapts it.
run(fullfile(navigationDirectory,'config','navigation','mekfSettings.m'));
end

function qOut = mekfMagStep(mekfName,qIn,magBody,magRef,accBody,h0,S,headingOnly,GNSSConfig)
% One MEKF step (dt = 1 microsecond) with only the magnetometer update active,
% an isotropic 10 deg attitude covariance and no other uncertainty.
S.mag_heading_only = headingOnly;
P = zeros(16); P(1:3,1:3) = deg2rad(10)^2*eye(3);
a = {1e-6,zeros(3,1),accBody,85000,magBody,h0,zeros(3,1),zeros(8,1),magRef, ...
    qIn,zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1),P,true,false,false,10,-1, ...
    false,false,S,[0;0],GNSSConfig,[1;-1],zeros(4,1)};
qOut = feval(mekfName,a{:});
end

function PhiCode = mekfTransition(mekfName,args,q,v,p,bg,ba)
% Columns 1-15 of the code's transition matrix, read from one step of the
% covariance with a single nonzero diagonal entry (no process noise).
PhiCode = zeros(15);
for i=1:15
    P = zeros(16); P(i,i) = 1e-6; a = args(q,v,p,bg,ba,P);
    [~,~,~,~,~,Po] = feval(mekfName,a{:});
    PhiCode(:,i) = Po(1:15,i)/sqrt(Po(i,i)*1e-6);
end
end

function [qOut,magDiag] = mekfMagDiag(mekfName,qIn,magBody,magRef,accBody,h0,S,headingOnly,GNSSConfig)
% As mekfMagStep, also returning the magnetometer diagnostics
% [NIS; accepted; |B|/|B_ref|] (NAV-24).
S.mag_heading_only = headingOnly;
P = zeros(16); P(1:3,1:3) = deg2rad(10)^2*eye(3);
a = {1e-6,zeros(3,1),accBody,85000,magBody,h0,zeros(3,1),zeros(8,1),magRef, ...
    qIn,zeros(3,1),zeros(3,1),zeros(3,1),zeros(3,1),P,true,false,false,10,-1, ...
    false,false,S,[0;0],GNSSConfig,[1;-1],zeros(4,1)};
[qOut,~,~,~,~,~,~,~,~,~,~,~,magDiag] = feval(mekfName,a{:});
end

function w = vee(R)
% Small-angle rotation vector of R = I + skew(w).
w = [R(3,2)-R(2,3); R(1,3)-R(3,1); R(2,1)-R(1,2)]/2;
end

function name = writeRenamed(script,newName,folder)
% Save block code as a function file under a unique name.
token = regexp(script,'function\s+[^=]*=\s*(\w+)\s*\(','tokens','once');
assert(~isempty(token),'NavigationCheck:Script','Cannot find the block function name.');
script = regexprep(script,['(function\s+[^=]*=\s*)' token{1} '(\s*\()'], ...
    ['$1' newName '$2'],'once');
fid = fopen(fullfile(folder,[newName '.m']),'w');
fwrite(fid,script);
fclose(fid);
name = newName;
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

function varargout = mekfCall(mekfName,args)
% Call the extracted MEKF with a cell array of its positional inputs.
[varargout{1:nargout}] = feval(mekfName,args{:});
end
