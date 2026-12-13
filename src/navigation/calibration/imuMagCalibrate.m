function cal = imuMagCalibrate(yMean,options)
%IMUMAGCALIBRATE Magnetometer calibration: ellipsoid fit and IMU alignment.
% cal = imuMagCalibrate(yMean,options) estimates the magnetometer model
%   y = b + K*B + noise
% from the outputs yMean (3xP, T) in P orientations at one site, where B is
% the local field in the reference frame, b the hard-iron offset (sensor
% offset included) and K the 3x3 soft-iron, scale-factor and misalignment
% matrix, the same convention as the accelerometer (K = diag(1 + ScaleFactor)
% *(I + N)*expm(skew(MountingRotation)), see imuCalibrationDecompose).
%
% Step 1, ellipsoid fit (always). Only |B| = options.FieldMagnitude is used:
% nonlinear least squares on B = L*(y - b), L lower triangular
% (Levenberg-Marquardt), the same estimator as the accelerometer hand tumble
% (imuAccelCalibrate 'unknown'). It fixes b and the soft iron up to a
% rotation: the frame has its x axis on the sensor x axis and the sensor y
% axis in its xy-plane.
%
% Step 2, alignment (when options.Up is given). options.Up (3xP) holds the
% unit specific-force ("up" at rest) directions measured in the same
% positions by the calibrated accelerometer. At a fixed site the angle
% between gravity and the field is the same in every orientation (the
% dot-product invariant), so u_p'*R*h_p = c for every position, with h_p
% the unit field from step 1, R the rotation from the step-1 frame to the
% accelerometer frame and c = -sin(inclination). [vec(R); c] is the null
% vector of a linear system (SVD), projected to the nearest rotation and
% refined by Levenberg-Marquardt over a rotation vector and c. The heading
% of each position need not be known. Then K = inv(R*L), so the corrected
% field B = K\(y - b) is in the accelerometer frame, the frame the
% navigation filter uses.
%
% options.FieldMagnitude  local field magnitude [T] (IGRF/WMM at the site), required
% options.Up              3xP unit up directions in the accelerometer frame (optional)
% options.Sigma           standard uncertainty of each mean (3xP or 1xP, T), optional
% options.Solver          Levenberg-Marquardt options (calLevenbergMarquardt)
% Positions: at least 9 for step 1 (18 or more recommended), spread over
% the sphere of field directions, so vary the heading as well as the tilt;
% at least 10 for step 2.
%
% cal fields: Bias (3x1, T), K (3x3), L (3x3, step 1), Alignment (3x3, R;
%   identity without Up), Aligned (logical), DipDot (c), Inclination (rad),
%   FieldMagnitude (T), Frame, CovarianceBias (3x3), Std.Bias (3x1, T),
%   Std.Alignment (3x1, rad, rotation vector), Std.DipDot, Std.Inclination
%   (rad), CovarianceK (9x9, vec(K) column-major, from the step-1 shape and
%   the step-2 rotation taken as independent; for imuCalibrationDecompose),
%   Residual (1xP,
%   field-magnitude residual, T), RmsResidual (T), DipResidual (1xP, rad,
%   angle residual of step 2), Dof, ChiSquarePerDof, Iterations, Converged.
if nargin<2
    options = struct();
end
assert(isfield(options,'FieldMagnitude') && isscalar(options.FieldMagnitude) && ...
    options.FieldMagnitude > 0,'imuMagCalibrate:FieldMagnitude', ...
    'options.FieldMagnitude (local field magnitude, T) is required.');
P = size(yMean,2);
assert(size(yMean,1)==3,'imuMagCalibrate:Size','yMean must be 3xP.');
assert(P >= 9,'imuMagCalibrate:Positions', ...
    'The ellipsoid fit needs at least 9 orientations (18+ recommended).');
toMicro = 1e6;                                % work in uT for conditioning
y = yMean*toMicro;
Bref = options.FieldMagnitude*toMicro;
sigma = opt(options,'Sigma',[]);
if isempty(sigma)
    w = ones(1,P);
else
    sigma = (sigma.*ones(3,P))*toMicro;
    w = 1./sqrt(mean(sigma.^2,1));            % radial uncertainty of each mean
end

% ---- Step 1: ellipsoid (radial) fit
lowerIndex = [1 2 5 3 6 9];               % L(1,1) L(2,1) L(2,2) L(3,1) L(3,2) L(3,3)
center = mean(y,2);
scale = Bref/mean(sqrt(sum((y - center).^2,1)));
x0 = [center; scale; 0; scale; 0; 0; scale];
lmOptions = struct('AnalyticJacobian',true,'MaxIterations',200);
if isfield(options,'Solver')
    lmOptions = mergeStruct(lmOptions,options.Solver);
end
[x,info] = calLevenbergMarquardt(@(x) radialResidual(x,y,Bref,w,lowerIndex),x0,lmOptions);
b = x(1:3);
L = zeros(3);
L(lowerIndex) = x(4:9);
if det(L) < 0                              % keep a right-handed frame
    L = -L;
end
dof = P - 9;
covariance = info.Covariance;
if isempty(sigma)
    covariance = covariance*info.Cost/max(dof,1);
    chi2PerDof = NaN;
else
    chi2PerDof = info.Cost/max(dof,1);
end
Bm = L*(y - b);                            % corrected field, step-1 frame [uT]
cal.FieldMagnitude = options.FieldMagnitude;
cal.Bias = b/toMicro;
cal.L = L;
cal.CovarianceBias = covariance(1:3,1:3)/toMicro^2;
cal.Std.Bias = sqrt(diag(cal.CovarianceBias));
cal.Residual = (info.Residual.'./w)/toMicro;
cal.RmsResidual = sqrt(mean(cal.Residual.^2));
cal.Dof = dof;
cal.ChiSquarePerDof = chi2PerDof;
cal.Iterations = info.Iterations;
cal.Converged = info.Converged;

% ---- Step 2: alignment to the accelerometer frame (dot-product invariant)
R = eye(3);
R0 = eye(3);
qRotation = zeros(3,1);
covRotation = zeros(3);
c = NaN;
cal.Std.Alignment = NaN(3,1);
cal.Std.DipDot = NaN;
cal.DipResidual = NaN(1,P);
cal.Aligned = false;
cal.Frame = 'sensor x axis; sensor y axis in the xy-plane (step 1 only)';
if isfield(options,'Up') && ~isempty(options.Up)
    u = options.Up;
    assert(isequal(size(u),[3 P]),'imuMagCalibrate:Up','options.Up must be 3xP.');
    assert(P >= 10,'imuMagCalibrate:Positions','The alignment needs at least 10 orientations.');
    u = u./sqrt(sum(u.^2,1));
    h = Bm./sqrt(sum(Bm.^2,1));
    A = zeros(P,10);
    for p = 1:P
        A(p,:) = [kron(h(:,p),u(:,p)).' -1];   % u'*M*h = kron(h,u)'*vec(M)
    end
    [~,~,V] = svd(A,0);
    z = V(:,end);
    M = reshape(z(1:9),3,3);
    s = sum(svd(M))/3;
    if det(M) < 0
        s = -s;
    end
    M = M/s;
    c0 = z(10)/s;
    [U,~,W] = svd(M);
    R0 = U*diag([1 1 det(U*W.')])*W.';
    dip = @(q) (sum(u.*(R0*calExpSO3(q(1:3))*h),1) - q(4)).';
    [q,info2] = calLevenbergMarquardt(dip,[0;0;0;c0],struct('MaxIterations',100));
    R = R0*calExpSO3(q(1:3));
    c = q(4);
    dof2 = P - 4;
    cov2 = info2.Covariance*info2.Cost/max(dof2,1);
    cal.Std.Alignment = sqrt(diag(cov2(1:3,1:3)));
    cal.Std.DipDot = sqrt(cov2(4,4));
    qRotation = q(1:3);
    covRotation = cov2(1:3,1:3);
    cosine = sum(u.*(R*h),1);
    cal.DipResidual = acos(min(1,max(-1,cosine))) - acos(min(1,max(-1,c)));
    cal.Aligned = true;
    cal.Frame = 'accelerometer frame of options.Up';
end
cal.Alignment = R;
cal.DipDot = c;
cal.Inclination = asin(min(1,max(-1,-c)));
cal.Std.Inclination = cal.Std.DipDot/max(cos(cal.Inclination),eps);
cal.K = inv(R*L);
% Covariance of vec(K): numerical Jacobian of K = inv(R0*exp(q)*L) over the
% six L entries (step 1) and the rotation vector q (step 2, when aligned).
theta = [L(lowerIndex).'; qRotation];
Kof = @(th) inv(R0*calExpSO3(th(7:9))*lowerMatrix(th(1:6),lowerIndex));
J = zeros(9,9);
step = 1e-7;
for j = 1:9
    d = zeros(9,1);
    d(j) = step;
    J(:,j) = (reshape(Kof(theta + d),9,1) - reshape(Kof(theta - d),9,1))/(2*step);
end
covarianceTheta = blkdiag(covariance(4:9,4:9),covRotation);
cal.CovarianceK = J*covarianceTheta*J.';
end

function L = lowerMatrix(values,lowerIndex)
L = zeros(3);
L(lowerIndex) = values;
end

function [r,J] = radialResidual(x,y,Bref,w,lowerIndex)
b = x(1:3);
L = zeros(3);
L(lowerIndex) = x(4:9);
z = y - b;
B = L*z;
n = sqrt(sum(B.^2,1));
r = ((n - Bref).*w).';
h = B./n;
P = size(y,2);
J = zeros(P,9);
J(:,1:3) = -(L.'*h).';
rowsL = [1 2 2 3 3 3];
colsL = [1 1 2 1 2 3];
for k = 1:6
    J(:,3+k) = (h(rowsL(k),:).*z(colsL(k),:)).';
end
J = J.*w(:);
end

function s = mergeStruct(s,t)
names = fieldnames(t);
for i = 1:numel(names)
    s.(names{i}) = t.(names{i});
end
end

function value = opt(options,name,default)
if isfield(options,name) && ~isempty(options.(name))
    value = options.(name);
else
    value = default;
end
end
