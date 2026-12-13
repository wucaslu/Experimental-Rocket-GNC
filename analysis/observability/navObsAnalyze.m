function result = navObsAnalyze(records, flight, options)
%NAVOBSANALYZE Per-phase observability of the MEKF states (review item NAV-27).
% result = navObsAnalyze(records, flight, options) uses navObsRecord's
% records and the navObsFlight it came from.
%
% Windows (truth events): pad (start to the last stationary update), boost
% (to burnout), coast pieces split at ignition + CoastSplits, the whole
% coast (burnout to apogee) and, when the flight goes on past apogee by at
% least 1 s, descent.
%
% 1. Information per window (navObsGramian, 19 states: the 16 filter states
%    plus three accelerometer scale factors). Each state is scaled by its
%    1-sigma at the window start (the logged covariance; ScaleFactorSigma
%    for the scale factors) and Ratio = sqrt(diag(inv(I + Wn))): the 1-sigma
%    the window's measurements alone would leave, over the 1-sigma already
%    held (a diagonal prior; correlations ignored). 1 = the window teaches
%    nothing; 0.1 = it shrinks the sigma tenfold. Rows: all measurements,
%    without GNSS, and the 16 filter states alone. Weakest: the two least
%    observable directions (eigenvectors of Wn) with their three largest
%    components. No process noise: a deterministic upper bound.
% 2. Covariance what-ifs (navObsCovariance, with process noise): 'as built'
%    (must equal the log), 'estimated in flight' (every gain row open) and
%    '+ scale factor' (open, with the three scale-factor states), 1-sigma at
%    the marks pad end, burnout, ignition + CoastSplits, apogee, stop.
% 3. GNSS lost at ignition + GnssLossAfterIgnition: as built (s frozen by the
%    block's gate) against s still learned from the barometer and IMU.
%
% options fields (defaults): CoastSplits [8 14 20] (s after ignition),
% GnssLossAfterIgnition 8 (s), ScaleFactorSigma [] (= MEKF.acc_force_noise_k,
% the RSS of the profile's scale factor, mounting and non-orthogonality).
defaults = struct('CoastSplits',[8 14 20],'GnssLossAfterIgnition',8,'ScaleFactorSigma',[]);
if nargin < 3, options = struct(); end
names = fieldnames(defaults);
for i = 1:numel(names)
    if ~isfield(options,names{i}), options.(names{i}) = defaults.(names{i}); end
end
MEKF = flight.MEKF;
sfSigma = options.ScaleFactorSigma;
if isempty(sfSigma), sfSigma = MEKF.acc_force_noise_k; end
t = flight.Time; n = numel(t); ev = flight.Events; Plog = flight.Plog;
stepAt = @(time) min(n, find(t >= time - 1e-6*flight.Ts, 1));
kPadEnd = stepAt(ev.PadEnd); kBo = stepAt(ev.Burnout); kApo = stepAt(ev.Apogee);
splits = options.CoastSplits(:).';
splits = splits(ev.Ignition + splits > t(kBo) & ev.Ignition + splits < t(kApo));
kSplit = arrayfun(@(s) stepAt(ev.Ignition + s), splits);
stateNames = {'th_x','th_y','th_z','v_N','v_E','v_D','p_N','p_E','p_D', ...
    'bg_x','bg_y','bg_z','ba_x','ba_y','ba_z','s','sf_x','sf_y','sf_z'};

%% Windows
win = {'pad', 2, kPadEnd; 'boost', kPadEnd + 1, kBo};
edges = [kBo, kSplit, kApo];
for j = 1:numel(edges) - 1
    a = 'burnout'; if j > 1, a = sprintf('ign+%g s',splits(j-1)); end
    b = 'apogee'; if j < numel(edges) - 1, b = sprintf('ign+%g s',splits(j)); end
    win(end+1,:) = {sprintf('coast %s..%s',a,b), edges(j) + 1, edges(j+1)}; %#ok<AGROW>
end
win(end+1,:) = {'whole coast', kBo + 1, kApo};
if t(n) - t(kApo) >= 1, win(end+1,:) = {'descent', kApo + 1, n}; end
windows = repmat(struct('Name','','StartTime',0,'EndTime',0,'Ratio',[], ...
    'RatioNoGnss',[],'Ratio16',[],'Weakest',[]),1,size(win,1));
for w = 1:size(win,1)
    ka = win{w,2}; kb = win{w,3};
    sig0 = [sqrt(max(diag(Plog(:,:,ka-1)),0)); sfSigma*ones(3,1)];
    sig0 = max(sig0, 1e-12);
    W = navObsGramian(records, ka, kb, struct('ScaleFactor',true));
    Wg = navObsGramian(records, ka, kb, struct('ScaleFactor',true,'ExcludeTags',{{'gnss'}}));
    Wn = diag(sig0)*W*diag(sig0);
    windows(w).Name = win{w,1};
    windows(w).StartTime = t(ka); windows(w).EndTime = t(kb);
    windows(w).Ratio = sqrt(diag(inv(eye(19) + Wn))).';
    windows(w).RatioNoGnss = sqrt(diag(inv(eye(19) + diag(sig0)*Wg*diag(sig0)))).';
    windows(w).Ratio16 = sqrt(diag(inv(eye(16) + Wn(1:16,1:16)))).';
    [V, D] = eig(0.5*(Wn + Wn'));
    [lambda, order] = sort(diag(D)); V = V(:,order);
    weakest = repmat(struct('Eigenvalue',0,'States',{{}},'Weights',[]),1,2);
    for e = 1:2
        [~, big] = sort(abs(V(:,e)),'descend');
        weakest(e) = struct('Eigenvalue',lambda(e),'States',{stateNames(big(1:3))}, ...
            'Weights',V(big(1:3),e).');
    end
    windows(w).Weakest = weakest;
end

%% Covariance what-ifs
marks = [kPadEnd, kBo, kSplit, kApo, n];
markNames = [{'pad end','burnout'}, arrayfun(@(s) sprintf('ign+%g s',s),splits,'UniformOutput',false), ...
    {'apogee','stop'}];
modes = {struct('Gains','asbuilt'), struct('Gains','open'), ...
    struct('Gains','open','ScaleFactor',true,'ScaleFactorSigma',sfSigma)};
modeNames = {'as built','estimated in flight','+ scale factor'};
sigma = nan(numel(modes), numel(marks), 19);
for m = 1:numel(modes)
    Pm = navObsCovariance(records, Plog(:,:,1), 2, MEKF, modes{m});
    nxm = size(Pm,1);
    for j = 1:numel(marks)
        sigma(m,j,1:nxm) = sqrt(diag(Pm(:,:,marks(j))));
    end
    if m == 1
        rebuild = navObsCovarianceError(Pm(:,:,2:end), Plog(:,:,2:end));
    end
end
Pnr = navObsCovariance(records, Plog(:,:,1), 2, MEKF, struct('Reset',false));
resetEffect = sqrt(diag(Plog(1:3,1:3,kApo)))./sqrt(diag(Pnr(1:3,1:3,kApo)));

%% GNSS loss
kCut = stepAt(ev.Ignition + options.GnssLossAfterIgnition);
lossMarks = marks(marks >= kCut & marks <= kApo);
lossNames = markNames(marks >= kCut & marks <= kApo);
loss = struct('Time',t(kCut),'Marks',{lossNames},'SigmaS',[],'SigmaDown',[],'SigmaVDown',[]);
for m = 1:2
    Pc = navObsCovariance(records, Plog(:,:,1), 2, MEKF, ...
        struct('GnssCutStep',kCut,'LearnScaleWithoutGnss',m == 2));
    loss.SigmaS(m,:) = arrayfun(@(k) sqrt(Pc(16,16,k)), lossMarks);
    loss.SigmaDown(m,:) = arrayfun(@(k) sqrt(Pc(9,9,k)), lossMarks);
    loss.SigmaVDown(m,:) = arrayfun(@(k) sqrt(Pc(6,6,k)), lossMarks);
end
loss.Cases = {'s frozen (as built)','s learned from barometer + IMU'};

result = struct('StateNames',{stateNames},'ScaleFactorSigma',sfSigma, ...
    'Events',ev,'ApogeeHeightAGL',flight.ApogeeHeightAGL,'Windows',windows, ...
    'WhatIf',struct('Modes',{modeNames},'Marks',{markNames},'MarkTimes',t(marks).', ...
    'Sigma',sigma),'RebuildError',rebuild, ...
    'ResetEffectAttitudeApogee',resetEffect.','GnssLoss',loss);
end
