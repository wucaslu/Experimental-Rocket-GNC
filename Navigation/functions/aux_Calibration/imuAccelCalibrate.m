function cal = imuAccelCalibrate(yMean,options)
%IMUACCELCALIBRATE Accelerometer triad calibration from static positions.
% cal = imuAccelCalibrate(yMean,options) estimates the accelerometer model
%   y = b + K*f + K2.*(K*f).^2 + noise
% from the per-position mean outputs yMean (3xP, m/s^2), where f is the
% specific force in the reference frame, b the bias, K the 3x3 scale-factor
% and misalignment matrix (diag(K) = 1 + scale factor; off-diagonal =
% misalignment / cross-axis sensitivity) and K2 the own-axis second-order
% coefficient (IEEE Std 1293 model-equation K2/K1 per axis).
%
% options.Method:
%  'known'   (default) the specific-force direction of each position is known
%            in the fixture frame (options.Up, 3xP unit vectors, e.g.
%            imuCalibrationDesign). Weighted linear least squares row by row;
%            K is relative to the fixture frame, so it includes the sensor
%            mounting misalignment. options.Model 'linear' (b, K) or
%            'quadratic' (b, K, K2; needs positions where each axis sees
%            +g, -g and 0 g, which 'six' already provides).
%            options.SpecificForce (3xP, m/s^2) replaces g*Up for inputs
%            other than gravity, e.g. a centrifuge or rate-table spin arm
%            (IEEE Std 836): K2 matters at boost g-levels and a 1 g
%            tumble resolves it poorly.
%  'unknown' the orientations are not known (hand tumble). Only |f| = g is
%            used: nonlinear least squares on f = L*(y - b), L lower
%            triangular (Levenberg-Marquardt). K = inv(L) is relative to a
%            frame whose x axis is the sensor x axis and whose xy-plane
%            contains the sensor y axis; the rotation to the body frame is
%            not observable and must be measured separately
%            (imuBodyAlignment). Needs at least 9 well spread positions
%            (18 or more recommended). K2 is not estimated.
% options.Gravity  local gravity magnitude [m/s^2] (imuLocalGravity), required
% options.Sigma    standard uncertainty of each mean (3xP or 1xP), optional.
%                  With Sigma the formal covariance is used and the
%                  chi-square per degree of freedom is reported; without it
%                  the covariance is scaled by the residual variance.
%
% cal fields: Method, Model, Gravity, Bias (3x1), K (3x3), K2 (3x1),
%   CovarianceBias (3x3), CovarianceK (9x9, column-major vec(K)),
%   Std.Bias, Std.K, Std.K2, Residual (3xP for 'known', 1xP norm residual
%   for 'unknown', m/s^2), RmsResidual, ChiSquarePerDof, Dof.
if nargin<2
    options = struct();
end
assert(isfield(options,'Gravity') && isscalar(options.Gravity), ...
    'imuAccelCalibrate:Gravity', ...
    'options.Gravity (local gravity, see imuLocalGravity) is required.');
method = lower(opt(options,'Method','known'));
P = size(yMean,2);
assert(size(yMean,1)==3,'imuAccelCalibrate:Size','yMean must be 3xP.');
sigma = opt(options,'Sigma',[]);
if ~isempty(sigma)
    sigma = sigma.*ones(3,P);
end
g = options.Gravity;
cal.Method = method;
cal.Gravity = g;
switch method
    case 'known'
        cal = calibrateKnown(cal,yMean,options,sigma,g,P);
    case 'unknown'
        cal = calibrateUnknown(cal,yMean,options,sigma,g,P);
    otherwise
        error('imuAccelCalibrate:Method','Unknown method ''%s''.',method);
end
end

function cal = calibrateKnown(cal,yMean,options,sigma,g,P)
if isfield(options,'SpecificForce') && ~isempty(options.SpecificForce)
    F = options.SpecificForce;
    assert(isequal(size(F),[3 P]),'imuAccelCalibrate:SpecificForce', ...
        'options.SpecificForce must be 3xP.');
else
    assert(isfield(options,'Up') && isequal(size(options.Up),[3 P]), ...
        'imuAccelCalibrate:Up','options.Up must be 3xP for the known method.');
    F = g*options.Up;
end
model = lower(opt(options,'Model','linear'));
quadratic = strcmp(model,'quadratic');
nParameters = 4 + quadratic;
assert(P > nParameters,'imuAccelCalibrate:Positions', ...
    'At least %d positions are needed.',nParameters + 1);
K = zeros(3,3);
b = zeros(3,1);
K2 = zeros(3,1);
covarianceK = zeros(9,9);
covarianceBias = zeros(3,3);
stdK2 = zeros(3,1);
residual = zeros(3,P);
chi2 = 0;
% Two passes: the quadratic regressor is (K*f)_j^2, which needs K.
passes = 1 + quadratic;
Kpass = eye(3);
for pass = 1:passes
    for row = 1:3
        A = [F.' ones(P,1)];
        if quadratic
            A = [A ((Kpass(row,:)*F).^2).']; %#ok<AGROW>
        end
        y = yMean(row,:).';
        if isempty(sigma)
            w = ones(P,1);
        else
            w = 1./sigma(row,:).';
        end
        Aw = A.*w;
        x = Aw\(y.*w);
        r = y - A*x;
        C = inv(Aw.'*Aw);
        dof = P - nParameters;
        if isempty(sigma)
            C = C*sum(r.^2)/dof;
        else
            chi2 = chi2 + sum((r.*w).^2)*(pass==passes);
        end
        K(row,:) = x(1:3).';
        b(row) = x(4);
        if quadratic
            K2(row) = x(5);
            stdK2(row) = sqrt(C(5,5));
        end
        residual(row,:) = r.';
        covarianceBias(row,row) = C(4,4);
        index = row + [0 3 6];            % vec(K) positions of row
        covarianceK(index,index) = C(1:3,1:3);
    end
    Kpass = K;
end
cal.Model = model;
cal.Bias = b;
cal.K = K;
cal.K2 = K2;
cal.CovarianceBias = covarianceBias;
cal.CovarianceK = covarianceK;
cal.Std.Bias = sqrt(diag(covarianceBias));
cal.Std.K = reshape(sqrt(diag(covarianceK)),3,3);
cal.Std.K2 = stdK2;
cal.Residual = residual;
cal.RmsResidual = sqrt(mean(residual.^2,2));
cal.Dof = 3*(P - nParameters);
if isempty(sigma)
    cal.ChiSquarePerDof = NaN;
else
    cal.ChiSquarePerDof = chi2/cal.Dof;
end
end

function cal = calibrateUnknown(cal,yMean,options,sigma,g,P)
assert(P >= 9,'imuAccelCalibrate:Positions', ...
    'The unknown-orientation method needs at least 9 positions (18+ recommended).');
if isempty(sigma)
    w = ones(1,P);
else
    % Radial uncertainty of each mean.
    w = 1./sqrt(mean(sigma.^2,1));
end
lowerIndex = [1 2 5 3 6 9];               % L(1,1) L(2,1) L(2,2) L(3,1) L(3,2) L(3,3)
scale = g/mean(sqrt(sum(yMean.^2,1)));
x0 = [zeros(3,1); scale; 0; scale; 0; 0; scale];
residualFunction = @(x) radialResidual(x,yMean,g,w,lowerIndex);
lmOptions = struct('AnalyticJacobian',true,'MaxIterations',200);
if isfield(options,'Solver')
    lmOptions = mergeStruct(lmOptions,options.Solver);
end
[x,info] = calLevenbergMarquardt(residualFunction,x0,lmOptions);
b = x(1:3);
L = zeros(3);
L(lowerIndex) = x(4:9);
K = inv(L);
dof = P - 9;
covariance = info.Covariance;
if isempty(sigma)
    covariance = covariance*info.Cost/max(dof,1);
    chi2PerDof = NaN;
else
    chi2PerDof = info.Cost/max(dof,1);
end
% Propagate cov(l) to cov(vec(K)): dK = -K*dL*K.
JK = zeros(9,6);
for n = 1:6
    E = zeros(3);
    E(lowerIndex(n)) = 1;
    dK = -K*E*K;
    JK(:,n) = dK(:);
end
cal.Model = 'linear';
cal.Bias = b;
cal.K = K;
cal.K2 = zeros(3,1);
cal.CovarianceBias = covariance(1:3,1:3);
cal.CovarianceK = JK*covariance(4:9,4:9)*JK.';
cal.Std.Bias = sqrt(diag(cal.CovarianceBias));
cal.Std.K = reshape(sqrt(diag(cal.CovarianceK)),3,3);
cal.Std.K2 = zeros(3,1);
cal.Residual = info.Residual.'./w;
cal.RmsResidual = sqrt(mean(cal.Residual.^2));
cal.Dof = dof;
cal.ChiSquarePerDof = chi2PerDof;
cal.Frame = 'sensor x axis; sensor y axis in the xy-plane (K lower triangular)';
cal.Iterations = info.Iterations;
cal.Converged = info.Converged;
end

function [r,J] = radialResidual(x,y,g,w,lowerIndex)
b = x(1:3);
L = zeros(3);
L(lowerIndex) = x(4:9);
z = y - b;
f = L*z;
n = sqrt(sum(f.^2,1));
r = ((n - g).*w).';
h = f./n;                                  % unit specific force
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
