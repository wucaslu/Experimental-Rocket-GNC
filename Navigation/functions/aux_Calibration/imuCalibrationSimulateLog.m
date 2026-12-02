function [log,truth] = imuCalibrationSimulateLog(Sensor,pinkFilter,options)
%IMUCALIBRATIONSIMULATELOG Synthetic bench log with the Sensors error law.
% [log,truth] = imuCalibrationSimulateLog(Sensor,pinkFilter,options)
% simulates a calibration session of the IMU described by Sensor
% (imuLoadSensorSettings) and returns it in the imuLogRead format, so it
% goes through exactly the same tools as a real log.
% options.Mode:
%   'tumble' (default)  multi-position test T2/T3/T4b: static positions of
%            options.Design joined by single-axis turns with a raised-cosine
%            rate profile (IMU at the turn centre). Labels mark the static
%            samples with the position label ("" during turns).
%   'static' one static record (test T1) of options.Duration seconds with
%            the fixture axis options.StaticUp pointing up (default -z).
% Other options (defaults):
%   Design 'twentysix', Sequence 'forward-reverse' (A-B-B-A) or 'forward',
%   InitialDwell 120 s (warm-up tail, first position), Dwell 30 s,
%   TurnTime 4 s, Duration 3600 s, StaticUp [0;0;-1],
%   Latitude -22 deg, Height 850 m, Heading 0 deg (see imuCalibrationDesign),
%   Seed 1, Noise {'White','Pink','Brown'}, Temperature 25 degC (constant),
%   Labels true, Ts Sensor.Acc.Ts,
%   MagField [] or the local field in NED [T] (3x1): when given, the
%   magnetometer Sensor.Mag is simulated in the same positions and turns
%   (log.Mag, test T10), with its own seed (Seed + 2), so the accelerometer
%   and gyro data are the same as without it.
% truth: Sensor, Gravity, Latitude, Up (3xP), Rotation (3x3xP), Label
%   (1xP), Rate and SpecificForce (3xN true inputs), AccBias / GyroBias (3xN,
%   Bias + Brown), StaticMask (1xN); with MagField also MagField (3x1 NED),
%   MagBody (3xN true field in the fixture frame) and MagBias (3xN).
% Earth rate is included in the true angular rate. Noise uses MATLAB's
% generator (imuCalibrationSimulate), statistically equivalent to the blocks.
if nargin<3
    options = struct();
end
mode = lower(opt(options,'Mode','tumble'));
latitude = opt(options,'Latitude',-22);
height = opt(options,'Height',850);
heading = opt(options,'Heading',0);
seed = opt(options,'Seed',1);
Ts = opt(options,'Ts',Sensor.Acc.Ts);
g = imuLocalGravity(latitude,height);
earthNED = imuEarthRate(latitude);
fieldNED = opt(options,'MagField',[]);
fieldNED = fieldNED(:);
assert(isempty(fieldNED) || numel(fieldNED)==3,'imuCalibrationSimulateLog:MagField', ...
    'MagField must be a 3x1 NED field [T].');

switch mode
    case 'tumble'
        D = imuCalibrationDesign(opt(options,'Design','twentysix'),struct('Heading',heading));
        P = numel(D.Label);
        switch lower(opt(options,'Sequence','forward-reverse'))
            case 'forward-reverse'
                order = [1:P P-1:-1:1];
            case 'forward'
                order = 1:P;
            otherwise
                error('imuCalibrationSimulateLog:Sequence','Unknown sequence.');
        end
        rotations = D.Rotation(:,:,order);
        up = D.Up(:,order);
        labels = string(D.Label(order));
        [w,f,staticMask,positionIndex,bBody] = tumble(rotations, ...
            opt(options,'InitialDwell',120),opt(options,'Dwell',30), ...
            opt(options,'TurnTime',4),Ts,g,earthNED,fieldNED);
    case 'static'
        upStatic = opt(options,'StaticUp',[0;0;-1]);
        D = imuCalibrationDesign('custom',struct('Up',upStatic(:),'Heading',heading));
        rotations = D.Rotation;
        up = D.Up;
        labels = string(D.Label);
        n = round(opt(options,'Duration',3600)/Ts);
        C = rotations(:,:,1);
        w = (C.'*earthNED).*ones(1,n);
        f = (C.'*[0; 0; -g]).*ones(1,n);
        staticMask = true(1,n);
        positionIndex = ones(1,n);
        bBody = [];
        if ~isempty(fieldNED)
            bBody = (C.'*fieldNED).*ones(1,n);
        end
    otherwise
        error('imuCalibrationSimulateLog:Mode','Unknown mode ''%s''.',mode);
end

simulation = struct('PinkFilter',{pinkFilter},'Seed',seed);
if isfield(options,'Noise')
    simulation.Noise = options.Noise;
end
XA = Sensor.Acc;
XG = Sensor.Gyro;
XA.Ts = Ts;
XG.Ts = Ts;
if abs(Ts - Sensor.Acc.Ts) > 1e-12
    % Keep the noise densities, not the per-sample variances, of the settings.
    XA.Noise.White.Variance = XA.Noise.White.PSD.^2/(2*Ts);
    XG.Noise.White.Variance = XG.Noise.White.PSD.^2/(2*Ts);
    XA.Noise.Brown.Variance = XA.Noise.Brown.Sigma.^2*Ts;
    XG.Noise.Brown.Variance = XG.Noise.Brown.Sigma.^2*Ts;
end
[yAcc,truthAcc] = imuCalibrationSimulate(XA,f,simulation);
magSimulation = simulation;
simulation.Seed = seed + 1;
simulation.SpecificForce = f;
[yGyro,truthGyro] = imuCalibrationSimulate(XG,w,simulation);
yMag = [];
if ~isempty(fieldNED)
    XM = Sensor.Mag;
    if abs(Ts - XM.Ts) > 1e-12
        % White noise is an RMS per sample (sensorSettings.m); the random walk
        % keeps its density.
        XM.Noise.Brown.Variance = XM.Noise.Brown.Sigma.^2*Ts;
    end
    XM.Ts = Ts;
    magSimulation.Seed = seed + 2;
    [yMag,truthMag] = imuCalibrationSimulate(XM,bBody,magSimulation);
end

N = size(w,2);
log.Time = (0:N-1)*Ts;
log.Acc = yAcc;
log.Gyro = yGyro;
log.Temperature = opt(options,'Temperature',25)*ones(1,N);
log.Mag = yMag;
log.Label = [];
if opt(options,'Labels',true)
    log.Label = strings(1,N);
    log.Label(staticMask) = labels(positionIndex(staticMask));
end
log.Info = struct('Source','simulated','Mode',mode,'Samples',N, ...
    'Duration',log.Time(end),'Ts',Ts,'Jitter',0,'Gaps',zeros(1,0),'MaxGap',0, ...
    'DuplicatesRemoved',0,'Conversion','');

truth.Sensor = Sensor;
truth.Gravity = g;
truth.Latitude = latitude;
truth.Height = height;
truth.Up = up;
truth.Rotation = rotations;
truth.Label = labels;
truth.Rate = w;
truth.SpecificForce = f;
truth.AccBias = truthAcc.Bias;
truth.GyroBias = truthGyro.Bias;
truth.StaticMask = staticMask;
if ~isempty(fieldNED)
    truth.MagField = fieldNED;
    truth.MagBody = bBody;
    truth.MagBias = truthMag.Bias;
end
end

function [w,f,staticMask,positionIndex,bBody] = tumble(rotations,initialDwell,dwell,turnTime,Ts,g,earthNED,fieldNED)
P = size(rotations,3);
nTurn = round(turnTime/Ts);
nStatic = round([initialDwell dwell*ones(1,P-1)]/Ts);
N = sum(nStatic) + (P-1)*nTurn;
w = zeros(3,N);
f = zeros(3,N);
withField = ~isempty(fieldNED);
bBody = [];
if withField
    bBody = zeros(3,N);
end
staticMask = false(1,N);
positionIndex = zeros(1,N);
k = 0;
for p = 1:P
    C = rotations(:,:,p);                          % fixture -> NED
    index = k + (1:nStatic(p));
    w(:,index) = (C.'*earthNED).*ones(1,nStatic(p));
    f(:,index) = (C.'*[0; 0; -g]).*ones(1,nStatic(p));
    if withField
        bBody(:,index) = (C.'*fieldNED).*ones(1,nStatic(p));
    end
    staticMask(index) = true;
    positionIndex(index) = p;
    k = k + nStatic(p);
    if p < P
        r = logSO3(C.'*rotations(:,:,p+1));        % turn, start frame
        angle = norm(r);
        assert(angle > 1e-9,'imuCalibrationSimulateLog:ZeroTurn', ...
            'Consecutive positions %d and %d are identical.',p,p+1);
        a = r/angle;
        for i = 1:nTurn
            s = (i - 1)/nTurn;
            theta = angle*(s - sin(2*pi*s)/(2*pi));
            thetaDot = angle/turnTime*(1 - cos(2*pi*s));
            Ct = C*expSO3(a*theta);
            w(:,k+i) = a*thetaDot + Ct.'*earthNED;
            f(:,k+i) = Ct.'*[0; 0; -g];
            if withField
                bBody(:,k+i) = Ct.'*fieldNED;
            end
        end
        k = k + nTurn;
    end
end
end

function R = expSO3(r)
theta = norm(r);
S = [0 -r(3) r(2); r(3) 0 -r(1); -r(2) r(1) 0];
if theta < 1e-12
    R = eye(3) + S;
else
    R = eye(3) + sin(theta)/theta*S + (1 - cos(theta))/theta^2*(S*S);
end
end

function r = logSO3(R)
c = min(1,max(-1,(trace(R) - 1)/2));
theta = acos(c);
v = [R(3,2) - R(2,3); R(1,3) - R(3,1); R(2,1) - R(1,2)];
if theta < 1e-9
    r = 0.5*v;
elseif pi - theta < 1e-6
    [V,E] = eig((R + R.')/2);
    [~,i] = max(diag(E));
    r = theta*V(:,i);
else
    r = theta/(2*sin(theta))*v;
end
end

function value = opt(options,name,default)
if isfield(options,name) && ~isempty(options.(name))
    value = options.(name);
else
    value = default;
end
end
