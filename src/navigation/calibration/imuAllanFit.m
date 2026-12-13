function fit = imuAllanFit(tau,adev,relativeError,options)
%IMUALLANFIT Fit the IEEE inertial-sensor noise terms to an Allan deviation.
% fit = imuAllanFit(tau,adev,relativeError) fits, per channel (row of adev),
%   sigma^2(tau) = 3*Q^2/tau^2 + N^2/tau + (2*log(2)/pi)*B^2
%                  + K^2*tau/3 + R^2*tau^2/2
% (IEEE Std 952 / IEEE Std 1431 Allan-variance annex) by nonnegative least
% squares on sigma^2, weighted with the fractional error of each point.
% Terms, for a gyro (rate in rad/s) / accelerometer (m/s^2):
%   Q  quantization noise            rad        / m/s
%   N  angle / velocity random walk  rad/s/sqrt(s) / m/s^2/sqrt(s)
%   B  bias instability (flicker)    rad/s      / m/s^2
%   K  rate / acceleration random walk  rad/s/sqrt(s) / m/s^2/sqrt(s)
%   R  rate / acceleration ramp      rad/s^2    / m/s^3
% options.Terms (cellstr, default {'Q','N','B','K','R'}) restricts the model;
% options.Kind 'gyro' or 'accel' adds fit.Conventional in the usual units
% (gyro: ARW deg/sqrt(h), BI deg/h, RRW deg/h/sqrt(h); accel: VRW
% m/s/sqrt(h), BI mg, bias random walk mg/sqrt(h)).
% fit fields: Q, N, B, K, R (Cx1, zero for terms not fitted), Model (CxT
% fitted adev), Minimum (Cx1 smallest adev), TauMinimum (Cx1), and
% EquivalentPSD (Cx1) = sqrt(2)*N, the one-sided white-noise density that
% sensorSettings.m calls Noise.White.PSD (for the same samples, adev(1 s) =
% PSD/sqrt(2)). The random-walk coefficient K equals
% sensorSettings Noise.Brown.Sigma.
if nargin<3 || isempty(relativeError)
    relativeError = ones(size(tau));
end
if nargin<4
    options = struct();
end
terms = {'Q','N','B','K','R'};
if isfield(options,'Terms') && ~isempty(options.Terms)
    terms = options.Terms;
end
tau = tau(:);
allTerms = {'Q','N','B','K','R'};
basis = [3./tau.^2, 1./tau, (2*log(2)/pi)*ones(size(tau)), tau/3, tau.^2/2];
use = ismember(allTerms,terms);
A = basis(:,use);
C = size(adev,1);
coefficients = zeros(C,5);
for c = 1:C
    s2 = adev(c,:).'.^2;
    % Weight: the fractional error of sigma^2 is about twice that of sigma.
    % Iteratively reweighted: the weights use the fitted model, not the
    % measured points, which would favour points that scattered low and
    % bias the long-tau terms (random walk, ramp) downwards.
    reference = s2;
    for iteration = 1:10
        w = 1./(2*relativeError(:).*reference);
        Aw = A.*w;
        % The columns span many decades: scale them to unit norm (a positive
        % scaling keeps the nonnegativity constraint) before lsqnonneg.
        columnScale = sqrt(sum(Aw.^2,1));
        x = lsqnonneg(Aw./columnScale,s2.*w)./columnScale.';
        model = A*x;
        if max(abs(model./reference - 1)) < 1e-6
            break
        end
        reference = max(model,1e-3*s2);
    end
    coefficients(c,use) = sqrt(x).';
end
fit.Terms = terms;
fit.Q = coefficients(:,1);
fit.N = coefficients(:,2);
fit.B = coefficients(:,3);
fit.K = coefficients(:,4);
fit.R = coefficients(:,5);
fit.Model = sqrt(basis*(coefficients.^2).').';
[fit.Minimum,iMin] = min(adev,[],2);
fit.TauMinimum = tau(iMin);
fit.EquivalentPSD = sqrt(2)*fit.N;
if isfield(options,'Kind')
    switch lower(options.Kind)
        case 'gyro'
            r2d = 180/pi;
            fit.Conventional.ARW_deg_per_sqrth = fit.N*r2d*60;
            fit.Conventional.BiasInstability_deg_per_h = fit.B*r2d*3600;
            fit.Conventional.RRW_deg_per_h_per_sqrth = fit.K*r2d*3600*60;
            fit.Conventional.NoiseDensity_deg_per_s_per_sqrtHz = fit.EquivalentPSD*r2d;
        case 'accel'
            g0 = 9.80665;
            fit.Conventional.VRW_m_per_s_per_sqrth = fit.N*60;
            fit.Conventional.BiasInstability_mg = fit.B/g0*1e3;
            fit.Conventional.BiasRandomWalk_mg_per_sqrth = fit.K/g0*1e3*60;
            fit.Conventional.NoiseDensity_ug_per_sqrtHz = fit.EquivalentPSD/g0*1e6;
    end
end
end
