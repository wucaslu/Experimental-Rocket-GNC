function [summary,ellipses,outline]=rocketLandingEllipses(north,east,sigmas,iid)
%ROCKETLANDINGELLIPSES Landing dispersion ellipses from observed landing points.
% [SUMMARY,ELLIPSES,OUTLINE] = rocketLandingEllipses(NORTH,EAST,SIGMAS,IID)
% takes the finite landing coordinates [m from launch], one point per landed
% run. Each ellipse is centred on the sample mean, with axes along the
% eigenvectors of the sample covariance (N-1 divisor) and semi-axes
% k*sqrt(eigenvalue) for k in SIGMAS: RocketPy's convention
% (calculate_confidence_ellipse, n_std 1, 2, 3).
% GaussianProbability = 1-exp(-k^2/2) is the share of a bivariate normal
% population inside the k-sigma ellipse when the mean and covariance are
% known. InsideFraction counts the campaign's own landings inside it; the
% points also define the ellipse, so it is a consistency check of the
% Gaussian shape, not a coverage estimate.
% For independent pseudorandom runs (IID true, N >= 3) the prediction
% ellipse at the same probability scales the axes for the estimated mean and
% covariance: a new landing falls inside it with that probability when the
% landings are normal (bivariate prediction region, 2(N+1)(N-1)/(N(N-2)) times
% the F(2,N-2) quantile; F(2,m) has the closed-form quantile
% (m/2)((1-p)^(-2/m)-1), which is (m/2)(exp(k^2/m)-1) at p = 1-exp(-k^2/2)).
% It is NaN for Sobol campaigns and fewer than 3 runs.
% Azimuths are degrees from North toward East, in [0,180); NaN when the
% two axes are equal (no preferred direction).
% OUTLINE{k} holds [north east] points of ellipse k (plug-in, then
% prediction) for plots; it is empty when the ellipse is undefined.
sigmas=sigmas(:);
north=north(:); east=east(:);
assert(numel(north)==numel(east),'RocketMC:LandingPoints', ...
    'Landing North and East coordinates need the same length.');
usable=isfinite(north) & isfinite(east);
points=[north(usable) east(usable)];
n=size(points,1);

summary=struct('N',n,'MeanNorthM',NaN,'MeanEastM',NaN, ...
    'StdNorthM',NaN,'StdEastM',NaN,'CorrelationNorthEast',NaN, ...
    'CovarianceNorthEastM2',NaN(2),'SigmaMajorM',NaN,'SigmaMinorM',NaN, ...
    'MajorAxisAzimuthDeg',NaN,'Singular',false,'PredictionAvailable',false);
levels=numel(sigmas);
probability=1-exp(-sigmas.^2/2);
ellipses=table(sigmas,probability,repmat(n,levels,1),NaN(levels,1), ...
    NaN(levels,1),NaN(levels,1),NaN(levels,1),NaN(levels,1), ...
    NaN(levels,1),NaN(levels,1),NaN(levels,1),NaN(levels,1), ...
    NaN(levels,1),NaN(levels,1),'VariableNames',{'Sigma','GaussianProbability', ...
    'N','CenterNorthM','CenterEastM','SemiMajorM','SemiMinorM', ...
    'MajorAxisAzimuthDeg','AreaM2','InsideCount','InsideFraction', ...
    'PredictionScale','PredictionSemiMajorM','PredictionSemiMinorM'});
outline=cell(levels,2);
if n==0, return; end
center=mean(points,1);
summary.MeanNorthM=center(1); summary.MeanEastM=center(2);
ellipses.CenterNorthM(:)=center(1); ellipses.CenterEastM(:)=center(2);
if n<2, return; end

covariance=cov(points);
covariance=(covariance+covariance.')/2;
[vectors,values]=eig(covariance,'vector');
[values,order]=sort(max(values,0),'descend');
vectors=vectors(:,order);
if vectors(1,1)<0 || (vectors(1,1)==0 && vectors(2,1)<0), vectors(:,1)=-vectors(:,1); end
vectors(:,2)=[-vectors(2,1); vectors(1,1)];
azimuth=mod(atan2d(vectors(2,1),vectors(1,1)),180);
if values(1)-values(2)<=1e-12*values(1) || values(1)==0, azimuth=NaN; end
deviation=sqrt(diag(covariance));
summary.StdNorthM=deviation(1); summary.StdEastM=deviation(2);
if all(deviation>0)
    summary.CorrelationNorthEast=covariance(1,2)/prod(deviation);
end
summary.CovarianceNorthEastM2=covariance;
summary.SigmaMajorM=sqrt(values(1)); summary.SigmaMinorM=sqrt(values(2));
summary.MajorAxisAzimuthDeg=azimuth;
% A covariance of rank < 2 (collinear or identical landings) has no area,
% so membership is undefined; the axes are still reported.
singular=values(2)<=1e-12*max(values(1),realmin);
summary.Singular=singular;

ellipses.SemiMajorM=sigmas*sqrt(values(1));
ellipses.SemiMinorM=sigmas*sqrt(values(2));
ellipses.MajorAxisAzimuthDeg(:)=azimuth;
ellipses.AreaM2=pi*ellipses.SemiMajorM.*ellipses.SemiMinorM;
if ~singular
    whitened=((points-center)*vectors)./sqrt(values.');
    distance=sum(whitened.^2,2);
    ellipses.InsideCount=sum(distance<=(sigmas.^2).',1).';
    ellipses.InsideFraction=ellipses.InsideCount/n;
end
if iid && n>=3
    m=n-2;
    % (1-p)^(-2/m) = exp(k^2/m); expm1 avoids 1-(1-exp(-k^2/2)) = 0 for large k.
    quantile=(m/2)*expm1(sigmas.^2/m);
    radius2=2*(n+1)*(n-1)/(n*m)*quantile;
    ellipses.PredictionScale=sqrt(radius2)./sigmas;
    ellipses.PredictionSemiMajorM=ellipses.PredictionScale.*ellipses.SemiMajorM;
    ellipses.PredictionSemiMinorM=ellipses.PredictionScale.*ellipses.SemiMinorM;
    summary.PredictionAvailable=true;
end
angle=linspace(0,2*pi,181);
unit=[cos(angle); sin(angle)];
for k=1:levels
    semi=[ellipses.SemiMajorM(k) ellipses.SemiMinorM(k)];
    outline{k,1}=center+(vectors*(semi.'.*unit)).';
    if isfinite(ellipses.PredictionScale(k))
        outline{k,2}=center+(vectors*((ellipses.PredictionScale(k)*semi).'.*unit)).';
    end
end
end
