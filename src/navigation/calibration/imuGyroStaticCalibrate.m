function cal = imuGyroStaticCalibrate(yMean,fMean,options)
%IMUGYROSTATICCALIBRATE Gyro bias and g-sensitivity from static positions.
% cal = imuGyroStaticCalibrate(yMean,fMean,options) fits, per gyro axis,
%   y_p = b + G*f_p + Omega_p + noise
% to the static mean outputs yMean (3xP, rad/s), where f_p (fMean, 3xP,
% m/s^2) is the specific force at each position (known fixture value g*Up,
% or the calibrated accelerometer mean), b the bias and G the 3x3
% g-sensitivity (IEEE Std 1431 "g-sensitive drift" / acceleration
% sensitivity; IEEE Std 952 "acceleration-sensitive drift").
% Omega_p is the Earth rate seen by the gyro in each position: pass it in
% options.EarthRate (3xP, rad/s, gyro/fixture frame; see imuEarthRate) to
% remove it. Without it, Earth rate (7.29e-5 rad/s = 15.04 deg/h) is
% aliased into b and G.
% options.EstimateGSensitivity (true) false fits b only (one position is
%   then enough, but G*f stays in b).
% options.Sigma (3xP or 1xP) standard uncertainty of each mean, optional;
%   without it the covariance is scaled by the residual variance.
% cal fields: Bias (3x1), G (3x3), CovarianceBias, CovarianceG (9x9,
%   column-major vec(G)), Std.Bias, Std.G, Residual (3xP), RmsResidual,
%   ChiSquarePerDof, Dof.
% Needs at least 5 positions with non-coplanar f for G (4 unknowns per axis
% plus one redundant position; 6 recommended: each column of G then follows
% from opposite faces).
if nargin<3
    options = struct();
end
P = size(yMean,2);
assert(size(yMean,1)==3 && isequal(size(fMean),[3 P]), ...
    'imuGyroStaticCalibrate:Size','yMean and fMean must be 3xP.');
if isfield(options,'EarthRate') && ~isempty(options.EarthRate)
    yMean = yMean - options.EarthRate.*ones(3,P);
end
estimateG = ~isfield(options,'EstimateGSensitivity') || options.EstimateGSensitivity;
sigma = [];
if isfield(options,'Sigma') && ~isempty(options.Sigma)
    sigma = options.Sigma.*ones(3,P);
end
if estimateG
    A = [ones(P,1) fMean.'];
    assert(P >= 5 && rank(A) == 4,'imuGyroStaticCalibrate:Positions', ...
        'G needs at least 5 positions with non-coplanar specific force.');
else
    A = ones(P,1);
end
nParameters = size(A,2);
dof = P - nParameters;
cal.Bias = zeros(3,1);
cal.G = zeros(3,3);
cal.CovarianceBias = zeros(3,3);
cal.CovarianceG = zeros(9,9);
cal.Residual = zeros(3,P);
chi2 = 0;
for row = 1:3
    if isempty(sigma)
        w = ones(P,1);
    else
        w = 1./sigma(row,:).';
    end
    Aw = A.*w;
    y = yMean(row,:).';
    x = Aw\(y.*w);
    r = y - A*x;
    C = inv(Aw.'*Aw);
    if isempty(sigma)
        C = C*sum(r.^2)/max(dof,1);
    else
        chi2 = chi2 + sum((r.*w).^2);
    end
    cal.Bias(row) = x(1);
    cal.CovarianceBias(row,row) = C(1,1);
    if estimateG
        cal.G(row,:) = x(2:4).';
        index = row + [0 3 6];
        cal.CovarianceG(index,index) = C(2:4,2:4);
    end
    cal.Residual(row,:) = r.';
end
cal.Std.Bias = sqrt(diag(cal.CovarianceBias));
cal.Std.G = reshape(sqrt(diag(cal.CovarianceG)),3,3);
cal.RmsResidual = sqrt(mean(cal.Residual.^2,2));
cal.Dof = 3*dof;
if isempty(sigma)
    cal.ChiSquarePerDof = NaN;
else
    cal.ChiSquarePerDof = chi2/max(cal.Dof,1);
end
end
