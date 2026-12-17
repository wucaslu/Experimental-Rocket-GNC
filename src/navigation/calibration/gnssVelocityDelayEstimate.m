function result = gnssVelocityDelayEstimate(imuTime, acceleration, gnssTime, gnssVelocity, options)
%GNSSVELOCITYDELAYESTIMATE Effective delay of a receiver's velocity output (T12).
%   result = gnssVelocityDelayEstimate(imuTime, acceleration, gnssTime,
%   gnssVelocity, options) estimates the delay d of the GNSS velocity relative
%   to its timestamps, the quantity MEKF.gnss_vel_lag stands for (review item
%   NAV-20, procedure T12 in docs/procedures/imu-calibration.md).
%
%   Model: between consecutive fixes k-1 and k the receiver velocity changes by
%   the integral of the kinematic acceleration over [t(k-1)-d, t(k)-d], plus a
%   constant acceleration bias b times the interval. For each candidate d the
%   bias is fitted by least squares and the residual cost J(d) is evaluated;
%   the minimum is refined with a parabola through its neighbours. Velocity
%   differences need no initial velocity and do not drift.
%
%   A filter-type lag has a delay that falls with frequency (a first-order lag
%   of 0.1 s at 10 Hz: 58 ms for a ramp, 44 ms for 1-1.5 Hz manoeuvres). The
%   estimate is the delay over the test's acceleration spectrum, so the test
%   should use slow, sustained accelerations like the rocket's coast.
%
%   INPUTS
%     imuTime       [N x 1] (s): increasing IMU sample times, same clock as gnssTime.
%     acceleration  [N x A] (m/s^2): kinematic acceleration in the frame of the
%                   GNSS velocity (A = 3 for NED, e.g. C_nb*f + g from a logged
%                   attitude; A = 1 for the along-track axis of a straight-line
%                   ground test).
%     gnssTime      [M x 1] (s): acquisition timestamps of the velocity fixes.
%     gnssVelocity  [M x A] (m/s): receiver velocity, same axes as acceleration.
%     options       struct, optional fields:
%       DelayRange   [1 x 2] (s), default [0 0.3]: search interval.
%       DelayStep    (s), default 1e-3: grid step before refinement.
%       EstimateBias logical, default true: fit a constant acceleration bias.
%       Valid        [M x 1] logical, default all true: usable fixes.
%       MaxGap       (s), default 1.5 x median fix interval: longer gaps skipped.
%       Ts           (s), default median fix interval: for EquivalentLagTau.
%   OUTPUT result struct:
%     Delay [s], DelaySigma [s] (from the cost curvature and residual variance),
%     Bias [1 x A] (m/s^2), ResidualRms [m/s] per velocity difference,
%     Pairs (used differences), AtRangeEdge (minimum on the search boundary:
%     widen DelayRange), EquivalentLagTau [s] (the first-order lag applied at
%     the fix epochs, Sensor.GPS.VelocityOutput.LagTau, whose ramp delay
%     Ts*(1-a)/a with a = 1-exp(-Ts/tau) equals Delay), and Cost [K x 2] =
%     [candidate delay, J].

    if nargin < 5, options = struct(); end
    defaults = struct('DelayRange',[0 0.3],'DelayStep',1e-3,'EstimateBias',true, ...
        'Valid',[],'MaxGap',[],'Ts',[]);
    names = fieldnames(options);
    for k = 1:numel(names)
        assert(isfield(defaults,names{k}),'GnssDelay:Option','Unknown option %s.',names{k});
        defaults.(names{k}) = options.(names{k});
    end
    o = defaults;
    imuTime = imuTime(:); gnssTime = gnssTime(:);
    if isrow(acceleration) && numel(acceleration) == numel(imuTime), acceleration = acceleration(:); end
    if isrow(gnssVelocity) && numel(gnssVelocity) == numel(gnssTime), gnssVelocity = gnssVelocity(:); end
    nAxes = size(acceleration,2);
    assert(size(acceleration,1) == numel(imuTime),'GnssDelay:Size','acceleration needs one row per IMU sample.');
    assert(isequal(size(gnssVelocity),[numel(gnssTime) nAxes]),'GnssDelay:Size', ...
        'gnssVelocity needs one row per fix and the axes of acceleration.');
    assert(all(diff(imuTime) > 0) && all(diff(gnssTime) > 0),'GnssDelay:Time', ...
        'Times must increase.');
    assert(numel(o.DelayRange) == 2 && o.DelayRange(2) > o.DelayRange(1) && o.DelayStep > 0, ...
        'GnssDelay:Range','DelayRange must be [low high] with low < high.');
    if isempty(o.Valid), o.Valid = true(numel(gnssTime),1); end
    interval = diff(gnssTime);
    if isempty(o.MaxGap), o.MaxGap = 1.5*median(interval); end
    if isempty(o.Ts), o.Ts = median(interval); end

    % Velocity differences between consecutive usable fixes, inside the IMU
    % span for every candidate delay.
    use = o.Valid(1:end-1) & o.Valid(2:end) & interval <= o.MaxGap & ...
        all(isfinite(gnssVelocity(1:end-1,:)),2) & all(isfinite(gnssVelocity(2:end,:)),2) & ...
        gnssTime(1:end-1) - o.DelayRange(2) >= imuTime(1) & ...
        gnssTime(2:end) - o.DelayRange(1) <= imuTime(end);
    k1 = find(use); k2 = k1 + 1;
    pairs = numel(k1);
    assert(pairs > 10*nAxes,'GnssDelay:Data','Too few usable velocity differences (%d).',pairs);
    dv = gnssVelocity(k2,:) - gnssVelocity(k1,:);
    dt = gnssTime(k2) - gnssTime(k1);
    integral = cumtrapz(imuTime, acceleration);

    delays = (o.DelayRange(1):o.DelayStep:o.DelayRange(2)).';
    cost = zeros(numel(delays),1);
    for i = 1:numel(delays)
        cost(i) = residualCost(delays(i));
    end
    [~,best] = min(cost);
    atEdge = best == 1 || best == numel(delays);
    delay = delays(best); curvature = NaN;
    if ~atEdge
        % Parabola through the minimum and its neighbours.
        y = cost(best-1:best+1); h = o.DelayStep;
        curvature = (y(1) - 2*y(2) + y(3))/h^2;
        if curvature > 0
            delay = delays(best) + h*(y(1) - y(3))/(2*(y(1) - 2*y(2) + y(3)));
        end
    end
    [J,bias,residual] = residualCost(delay);
    parameters = 1 + nAxes*o.EstimateBias;
    variance = J/max(1,numel(residual) - parameters);
    % J(d) ~ J0 + (d-dHat)^2 * J''/2 with J'' = 2*sum(dr/dd)^2 for a least-
    % squares cost, so var(dHat) = variance / (J''/2) = 2*variance/J''.
    delaySigma = sqrt(2*variance/curvature);
    if ~(curvature > 0), delaySigma = NaN; end

    alpha = o.Ts/(max(delay,0) + o.Ts);
    if delay <= 0
        lagTau = 0;
    else
        lagTau = -o.Ts/log(1 - alpha);
    end
    result = struct('Delay',delay,'DelaySigma',delaySigma,'Bias',bias, ...
        'ResidualRms',sqrt(mean(residual.^2)),'Pairs',pairs,'AtRangeEdge',atEdge, ...
        'EquivalentLagTau',lagTau,'Cost',[delays cost]);

    function [J,b,r] = residualCost(d)
        predicted = interp1(imuTime,integral,gnssTime(k2) - d,'linear') - ...
            interp1(imuTime,integral,gnssTime(k1) - d,'linear');
        r0 = dv - predicted;
        b = zeros(1,nAxes);
        if o.EstimateBias
            b = (dt.'*r0)/(dt.'*dt);   % least-squares constant bias per axis
        end
        r = r0 - dt*b;
        J = sum(r(:).^2);
        r = r(:);
    end
end
