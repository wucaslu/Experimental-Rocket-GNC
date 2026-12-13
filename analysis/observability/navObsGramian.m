function W = navObsGramian(records, ka, kb, options)
%NAVOBSGRAMIAN Observability (information) Gramian of a window of recorded
% MEKF steps (review item NAV-27).
% W = navObsGramian(records, ka, kb, options) returns
%   W = sum_k Phi(k,ka-1)' * H_k' * inv(R_k) * H_k * Phi(k,ka-1)
% over every recorded update of steps ka..kb, with Phi(k,ka-1) the product
% of the recorded transitions: the Fisher information that the window's
% measurements carry about the error state at the start of the window,
% without process noise and without a prior. A direction d with d'*W*d = 0
% is unobservable in the window.
% options fields (defaults):
%   ScaleFactor  true: 19 states, with three accelerometer scale factors
%                (navObsStep); false: the 16 filter states
%   ExcludeTags  {}: measurement tags to leave out, e.g. {'gnss'}
% The gain policy of the block plays no part: W is what the measurements
% could teach, whether or not the filter learns from them.
if nargin < 4, options = struct(); end
if ~isfield(options,'ScaleFactor'), options.ScaleFactor = true; end
if ~isfield(options,'ExcludeTags'), options.ExcludeTags = {}; end
nx = 16 + 3*options.ScaleFactor;
W = zeros(nx);
Phi = eye(nx);
noMekf = struct();   % the transition needs no settings without noise changes
for k = ka:kb
    r = records{k};
    Phi = navObsStep(r, nx, noMekf, false)*Phi;
    for u = 1:numel(r.Updates)
        up = r.Updates{u};
        if any(strcmp(up.Tag, options.ExcludeTags)), continue; end
        HPhi = navObsMeasurement(up, nx)*Phi;
        W = W + HPhi'*(up.R\HPhi);
    end
end
W = 0.5*(W + W');
end
