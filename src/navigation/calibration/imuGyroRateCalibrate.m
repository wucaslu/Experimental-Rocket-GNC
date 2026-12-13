function cal = imuGyroRateCalibrate(yMean,rateReference,options)
%IMUGYRORATECALIBRATE Gyro scale factor and misalignment from a rate table.
% cal = imuGyroRateCalibrate(yMean,rateReference,options) fits
%   y = b + K*w + K2.*(K*w).^2 + G*f + noise
% to the mean gyro outputs yMean (3xM, rad/s) of M constant-rate segments,
% with rateReference (3xM, rad/s) the inertial angular rate of the fixture
% in each segment (table rate along the table axis plus the Earth rate, in
% the fixture frame). This is the rate-transfer / scale-factor test of
% IEEE Std 1431 (Coriolis vibratory gyros) and IEEE Std 952: each gyro
% axis in turn is put on the table axis and driven at a set of rates in
% both directions that spans the full-scale range.
% options:
%   Model          'linear' (default) or 'quadratic' (own-axis K2)
%   SpecificForce  3xM specific force per segment and GSensitivity (3x3,
%                  from imuGyroStaticCalibrate): G*f is removed first
%   Sigma          3xM or 1xM standard uncertainty of each mean
%   FullScale      gyro full-scale range [rad/s], for the nonlinearity in
%                  percent of full scale (BMI088 datasheet form)
%   AxisTolerance  a segment belongs to axis j when |w_j| >= this fraction
%                  of |w| (0.9)
% cal fields: Bias, K, K2, CovarianceBias, CovarianceK (9x9, vec(K)),
%   Std.*, Residual (3xM), RmsResidual, ChiSquarePerDof, Dof and, per axis
%   (3x1): Nonlinearity (largest best-fit-straight-line residual of the
%   axis' own segments over its input range, fraction of FullScale),
%   NonlinearityRelative (same, fraction of the largest input), and
%   Asymmetry ((SF+ - SF-)/mean(SF+, SF-) from separate positive- and
%   negative-rate fits through the common bias; IEEE Std 1431 definition).
% Note: the bias from a rate table run also absorbs the even part of any
% nonlinearity; the static test (imuGyroStaticCalibrate) gives the bias.
if nargin<3
    options = struct();
end
M = size(yMean,2);
assert(size(yMean,1)==3 && isequal(size(rateReference),[3 M]), ...
    'imuGyroRateCalibrate:Size','yMean and rateReference must be 3xM.');
if isfield(options,'SpecificForce') && ~isempty(options.SpecificForce)
    yMean = yMean - options.GSensitivity*options.SpecificForce;
end
model = 'linear';
if isfield(options,'Model') && ~isempty(options.Model)
    model = lower(options.Model);
end
quadratic = strcmp(model,'quadratic');
sigma = [];
if isfield(options,'Sigma') && ~isempty(options.Sigma)
    sigma = options.Sigma.*ones(3,M);
end
axisTolerance = 0.9;
if isfield(options,'AxisTolerance'), axisTolerance = options.AxisTolerance; end
fullScale = NaN;
if isfield(options,'FullScale'), fullScale = options.FullScale; end

W = rateReference;
nParameters = 4 + quadratic;
assert(M > nParameters,'imuGyroRateCalibrate:Segments', ...
    'At least %d segments are needed.',nParameters + 1);
dof = M - nParameters;
K = zeros(3);
b = zeros(3,1);
K2 = zeros(3,1);
stdK2 = zeros(3,1);
covarianceK = zeros(9);
covarianceBias = zeros(3);
residual = zeros(3,M);
chi2 = 0;
Kpass = eye(3);
for pass = 1:(1 + quadratic)
    chi2 = 0;
    for row = 1:3
        A = [W.' ones(M,1)];
        if quadratic
            A = [A ((Kpass(row,:)*W).^2).']; %#ok<AGROW>
        end
        if isempty(sigma)
            w = ones(M,1);
        else
            w = 1./sigma(row,:).';
        end
        Aw = A.*w;
        y = yMean(row,:).';
        x = Aw\(y.*w);
        r = y - A*x;
        C = inv(Aw.'*Aw);
        if isempty(sigma)
            C = C*sum(r.^2)/dof;
        else
            chi2 = chi2 + sum((r.*w).^2);
        end
        K(row,:) = x(1:3).';
        b(row) = x(4);
        if quadratic
            K2(row) = x(5);
            stdK2(row) = sqrt(C(5,5));
        end
        residual(row,:) = r.';
        covarianceBias(row,row) = C(4,4);
        index = row + [0 3 6];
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
cal.Dof = 3*dof;
if isempty(sigma)
    cal.ChiSquarePerDof = NaN;
else
    cal.ChiSquarePerDof = chi2/cal.Dof;
end

% Nonlinearity and asymmetry per axis, from the axis' own segments.
cal.Nonlinearity = NaN(3,1);
cal.NonlinearityRelative = NaN(3,1);
cal.Asymmetry = NaN(3,1);
rateNorm = sqrt(sum(W.^2,1));
for j = 1:3
    own = abs(W(j,:)) >= axisTolerance*rateNorm & rateNorm > 0;
    if nnz(own) < 2
        continue
    end
    % Linear fit residual (straight line through all own-axis segments).
    others = setdiff(1:3,j);
    yj = yMean(j,own) - K(j,others)*W(others,own);
    A = [W(j,own).' ones(nnz(own),1)];
    x = A\yj.';
    r = yj.' - A*x;
    maxInput = max(abs(W(j,own)));
    cal.NonlinearityRelative(j) = max(abs(r))/abs(x(1))/maxInput;
    cal.Nonlinearity(j) = max(abs(r))/abs(x(1))/fullScale;
    % Asymmetry: separate slopes through the common intercept x(2).
    positive = W(j,own) > 0;
    negative = W(j,own) < 0;
    if any(positive) && any(negative)
        wj = W(j,own);
        dy = yj - x(2);
        sPositive = (wj(positive)*dy(positive).')/(wj(positive)*wj(positive).');
        sNegative = (wj(negative)*dy(negative).')/(wj(negative)*wj(negative).');
        cal.Asymmetry(j) = (sPositive - sNegative)/((sPositive + sNegative)/2);
    end
end
end
