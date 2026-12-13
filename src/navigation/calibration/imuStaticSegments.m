function seg = imuStaticSegments(t,acc,gyro,options)
%IMUSTATICSEGMENTS Detect static intervals in an IMU calibration log.
% seg = imuStaticSegments(t,acc,gyro) finds the intervals in which the IMU
% is at rest, from raw accelerometer acc (3xN, m/s^2) and gyroscope gyro
% (3xN, rad/s) samples at times t (1xN, s). A sample is static when, over a
% centered window,
%   - the summed accelerometer variance is below Multiplier times its value
%     in the initial static period,
%   - the summed gyroscope variance is below Multiplier times its value in
%     the initial static period, and
%   - the windowed mean rate differs from the initial-period mean (the
%     uncalibrated bias) by less than RateThreshold.
% The log must therefore start with InitialTime seconds at rest (warm-up
% tail; the procedure asks for at least 60 s).
% options (struct, all optional):
%   Window        variance window [s] (1)
%   InitialTime   initial static period [s] (30)
%   Multiplier    variance threshold factor [-] (3)
%   RateThreshold mean-rate threshold [rad/s] (deg2rad(1))
%   MinDuration   shortest static interval kept [s] (5)
%   Trim          samples removed at each interval end [s] (0.5)
%   Temperature   1xN sensor temperature [degC], averaged per interval
% seg fields: Index (2xS first/last sample), Time (2xS), Count (1xS),
%   Acc.Mean / Acc.Std / Gyro.Mean / Gyro.Std (3xS), Temperature (1xS, when
%   given), Static (1xN logical mask after trimming), Motion (2x(S-1) first
%   and last sample between consecutive intervals, for rotation tests).
% Acc.Std and Gyro.Std are per-sample standard deviations; the standard
% uncertainty of a mean is Std/sqrt(Count) for white noise only.
if nargin<4
    options = struct();
end
t = t(:).';
N = numel(t);
assert(isequal(size(acc),[3 N]) && isequal(size(gyro),[3 N]), ...
    'imuStaticSegments:Size','acc and gyro must be 3xN with N = numel(t).');
Ts = median(diff(t));
window = max(3,round(opt(options,'Window',1)/Ts));
n0 = min(N,max(window,round(opt(options,'InitialTime',30)/Ts)));
multiplier = opt(options,'Multiplier',3);
rateThreshold = opt(options,'RateThreshold',deg2rad(1));
minCount = round(opt(options,'MinDuration',5)/Ts);
trim = round(opt(options,'Trim',0.5)/Ts);

accVariance = sum(movvar(acc,window,0,2),1);
gyroVariance = sum(movvar(gyro,window,0,2),1);
accThreshold = multiplier*sum(var(acc(:,1:n0),0,2));
gyroThreshold = multiplier*sum(var(gyro(:,1:n0),0,2));
initialRate = mean(gyro(:,1:n0),2);
rateDeviation = sqrt(sum((movmean(gyro,window,2) - initialRate).^2,1));
candidate = accVariance < accThreshold & gyroVariance < gyroThreshold & ...
    rateDeviation < rateThreshold;

edges = diff([false candidate false]);
first = find(edges==1);
last = find(edges==-1) - 1;
first = first + trim;
last = last - trim;
keep = (last - first + 1) >= minCount;
first = first(keep);
last = last(keep);

S = numel(first);
seg.Index = [first; last];
seg.Time = [t(first); t(last)];
seg.Count = last - first + 1;
seg.Acc.Mean = zeros(3,S);
seg.Acc.Std = zeros(3,S);
seg.Gyro.Mean = zeros(3,S);
seg.Gyro.Std = zeros(3,S);
seg.Static = false(1,N);
hasTemperature = isfield(options,'Temperature') && ~isempty(options.Temperature);
if hasTemperature
    seg.Temperature = zeros(1,S);
end
for s = 1:S
    k = first(s):last(s);
    seg.Static(k) = true;
    seg.Acc.Mean(:,s) = mean(acc(:,k),2);
    seg.Acc.Std(:,s) = std(acc(:,k),0,2);
    seg.Gyro.Mean(:,s) = mean(gyro(:,k),2);
    seg.Gyro.Std(:,s) = std(gyro(:,k),0,2);
    if hasTemperature
        seg.Temperature(s) = mean(options.Temperature(k));
    end
end
seg.Motion = [last(1:end-1); first(2:end)];
end

function value = opt(options,name,default)
if isfield(options,name) && ~isempty(options.(name))
    value = options.(name);
else
    value = default;
end
end
