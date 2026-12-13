function [tau,adev,relativeError] = imuAllanDeviation(x,Ts,options)
%IMUALLANDEVIATION Overlapping Allan deviation of rate samples.
% [tau,adev,relativeError] = imuAllanDeviation(x,Ts) computes the
% overlapping Allan deviation (IEEE Std 952 / IEEE Std 1431 Allan variance
% annex; IEEE Std 1554) of the rate samples x (CxN: C channels, N samples
% at period Ts) for cluster times tau = m*Ts, m log-spaced from 1 to
% floor((N-1)/2). Units of adev are those of x (rad/s or m/s^2).
% relativeError (1xT) is the approximate 1-sigma fractional uncertainty of
% each adev point, 1/sqrt(2*(N/m - 1)) (El-Sheimy et al., IEEE Trans.
% Instrum. Meas. 57(1), 2008).
% options.PointsPerDecade (10), options.Tau (explicit cluster times [s]).
if nargin<3
    options = struct();
end
if isvector(x)
    x = x(:).';
end
N = size(x,2);
if isfield(options,'Tau') && ~isempty(options.Tau)
    m = unique(max(1,round(options.Tau/Ts)));
else
    pointsPerDecade = 10;
    if isfield(options,'PointsPerDecade'), pointsPerDecade = options.PointsPerDecade; end
    mMax = floor((N - 1)/2);
    m = unique(round(logspace(0,log10(mMax),ceil(pointsPerDecade*log10(mMax)) + 1)));
end
m = m(m >= 1 & m <= floor((N - 1)/2));
theta = [zeros(size(x,1),1) cumsum(x,2)*Ts];   % integrated signal, N+1 points
adev = zeros(size(x,1),numel(m));
for i = 1:numel(m)
    mi = m(i);
    d = theta(:,1+2*mi:N+1) - 2*theta(:,1+mi:N+1-mi) + theta(:,1:N+1-2*mi);
    adev(:,i) = sqrt(sum(d.^2,2)/(2*(mi*Ts)^2*size(d,2)));
end
tau = m*Ts;
relativeError = 1./sqrt(2*(N./m - 1));
end
