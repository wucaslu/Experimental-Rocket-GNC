function cal = imuGyroRotationCalibrate(gyro,Ts,motion,reference,options)
%IMUGYROROTATIONCALIBRATE Gyro scale factor/misalignment from rotations.
% cal = imuGyroRotationCalibrate(gyro,Ts,motion,reference,options) is the
% angular-displacement method for a test without a rate table: the IMU is
% turned between static positions and the integrated, corrected gyro output
% must reproduce each turn. The correction is
%   w = T*(y - b - G*f),   K = inv(T),
% with T (9 parameters) found by Levenberg-Marquardt least squares.
% Inputs:
%   gyro       3xN raw gyro samples [rad/s]
%   Ts         sample period [s], or the 1xN sample times [s] of a real log
%              (jitter is then integrated with the true intervals)
%   motion     2xS first and last sample of each turn (the Motion field of
%              imuStaticSegments: from the end of one static interval to the
%              start of the next)
%   reference  struct with either
%     .Rotation      3x3xS rotation of each turn (end -> start frame, i.e.
%                    R_start' * R_end of the fixture attitudes): indexed
%                    fixture or dividing head with known angles; K is then
%                    relative to the fixture frame
%     or .GravityStart, .GravityEnd  3xS calibrated accelerometer means of
%                    the static intervals before and after each turn: hand
%                    tumble; K is then relative to the accelerometer frame.
%                    Turns must tilt the IMU (a turn about the vertical
%                    is invisible to gravity).
% options:
%   Bias           3x1 gyro bias (imuGyroStaticCalibrate), required
%   GSensitivity   3x3 and SpecificForce 3xN (calibrated accelerometer
%                  samples) to remove G*f during the turns
%   EarthRateNED   3x1 (imuEarthRate) and StartAttitude 3x3xS (fixture ->
%                  NED at the start of each turn) to remove Earth rate
%   K0             initial K (eye(3))
% cal fields: K, T, CovarianceK (9x9 column-major vec(K), scaled by the
%   residual variance), Std.K, Residual (3xS, rad: rotation-vector error of
%   each turn, or the unit-gravity mismatch), RmsResidual, Dof,
%   Iterations, Converged, Reference ('rotation' or 'gravity').
% Log the turns at the highest output data rate available: the integration
% assumes the rate varies linearly between samples (trapezoidal increments).
if nargin<5
    options = struct();
end
assert(isfield(options,'Bias'),'imuGyroRotationCalibrate:Bias', ...
    'options.Bias (static gyro bias) is required.');
S = size(motion,2);
if isfield(reference,'Rotation')
    mode = 'rotation';
    nResidual = 3*S;
    dofPerTurn = 3;
else
    mode = 'gravity';
    assert(isfield(reference,'GravityStart') && isfield(reference,'GravityEnd'), ...
        'imuGyroRotationCalibrate:Reference', ...
        'reference needs Rotation or GravityStart/GravityEnd.');
    nResidual = 3*S;
    dofPerTurn = 2;
    gStart = reference.GravityStart./sqrt(sum(reference.GravityStart.^2,1));
    gEnd = reference.GravityEnd./sqrt(sum(reference.GravityEnd.^2,1));
end
assert(dofPerTurn*S > 9,'imuGyroRotationCalibrate:Turns', ...
    'Too few turns: need more than 9 residual degrees of freedom.');

% Pre-correct the samples of every turn: z = y - b - G*f.
Z = cell(1,S);
DT = cell(1,S);
for s = 1:S
    k = motion(1,s):motion(2,s);
    z = gyro(:,k) - options.Bias;
    if isfield(options,'GSensitivity') && isfield(options,'SpecificForce')
        z = z - options.GSensitivity*options.SpecificForce(:,k);
    end
    Z{s} = z;
    if isscalar(Ts)
        DT{s} = Ts*ones(1,numel(k) - 1);
    else
        DT{s} = diff(Ts(k));
    end
end
useEarthRate = isfield(options,'EarthRateNED') && isfield(options,'StartAttitude');

K0 = eye(3);
if isfield(options,'K0'), K0 = options.K0; end
T0 = inv(K0);
[x,info] = calLevenbergMarquardt(@residual,T0(:),struct('MaxIterations',50));
T = reshape(x,3,3);
K = inv(T);
r = reshape(info.Residual,3,S);
dof = dofPerTurn*S - 9;
covarianceT = info.Covariance*info.Cost/dof;
% Propagate cov(vec(T)) to cov(vec(K)): dK = -K*dT*K.
JK = zeros(9);
for n = 1:9
    E = zeros(3);
    E(n) = 1;
    dK = -K*E*K;
    JK(:,n) = dK(:);
end
cal.Reference = mode;
cal.K = K;
cal.T = T;
cal.CovarianceK = JK*covarianceT*JK.';
cal.Std.K = reshape(sqrt(diag(cal.CovarianceK)),3,3);
cal.Residual = r;
cal.RmsResidual = sqrt(mean(sum(r.^2,1)));
cal.Dof = dof;
cal.Iterations = info.Iterations;
cal.Converged = info.Converged;

    function rr = residual(p)
        Tp = reshape(p,3,3);
        rr = zeros(nResidual,1);
        for ss = 1:S
            w = Tp*Z{ss};
            R = eye(3);
            if useEarthRate
                C0 = options.StartAttitude(:,:,ss);
            end
            dt = DT{ss};
            for n = 1:size(w,2)-1
                increment = 0.5*(w(:,n) + w(:,n+1))*dt(n);
                if useEarthRate
                    % Earth rate in the current fixture frame.
                    increment = increment - (C0*R).'*options.EarthRateNED*dt(n);
                end
                R = R*calExpSO3(increment);
            end
            if strcmp(mode,'rotation')
                e = calLogSO3(reference.Rotation(:,:,ss).'*R);
            else
                e = gEnd(:,ss) - R.'*gStart(:,ss);
            end
            rr(3*ss-2:3*ss) = e;
        end
    end
end
