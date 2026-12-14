function C = rocketNavigationConsistency(time,errors,covariance,windows)
%ROCKETNAVIGATIONCONSISTENCY NEES and covariance coverage per block and phase (review item PA-04).
% C = rocketNavigationConsistency(time,errors,covariance,windows)
% Inputs:
%   time        [n x 1] s
%   errors      [n x 9] estimate minus truth: attitude (body axes, rad,
%               2*vec(q_true^-1 (x) q_nav), minus the MEKF error state;
%               NEES does not depend on the sign), velocity NED [m/s],
%               position NED [m]
%   covariance  [m x m x n], m >= 9, MEKF covariance on the same samples;
%               rows 1:9 are attitude, velocity and position (MEKF order)
%   windows     struct; each field is a [t0 t1] interval on the time base
%               (samples with t0 <= t < t1; NaN = empty), e.g. Boost, Coast
% Output: C.(window).(Attitude|Velocity|Position) with fields
%   ANEES       mean over the window of NEES/3 (1 for a consistent filter)
%   Coverage95  fraction of samples with NEES <= chi-square(3) 95 % point
%               (7.8147; 0.95 for a consistent filter)
%   Samples     samples in the window
% Samples of one run are correlated, so a single run's numbers are
% indicative; the Monte Carlo spread of them is the test (PA-09).
chi2Point95 = 7.814727903251178;   % chi2inv(0.95,3)
n = numel(time); time = time(:);
assert(size(errors,1) == n && size(errors,2) == 9 && size(covariance,3) == n && ...
    size(covariance,1) >= 9 && size(covariance,2) >= 9, ...
    'Consistency:Size','errors must be n x 9 and covariance m x m x n (m >= 9).');
nees = nan(n,3);
for k = 1:n
    P = covariance(1:9,1:9,k); P = 0.5*(P + P.');
    for b = 1:3
        idx = 3*b-2:3*b; e = errors(k,idx);
        if all(isfinite(e)) && all(isfinite(P(idx,idx)),'all')
            nees(k,b) = e/P(idx,idx)*e.';
        end
    end
end
blocks = {'Attitude','Velocity','Position'};
C = struct();
for name = fieldnames(windows).'
    w = windows.(name{1});
    in = ~isnan(w(1)) & ~isnan(w(2)) & time >= w(1) & time < w(2);
    for b = 1:3
        v = nees(in,b); v = v(isfinite(v));
        r = struct('ANEES',NaN,'Coverage95',NaN,'Samples',numel(v));
        if ~isempty(v)
            r.ANEES = mean(v)/3; r.Coverage95 = mean(v <= chi2Point95);
        end
        C.(name{1}).(blocks{b}) = r;
    end
end
end
