function g = imuLocalGravity(latitudeDeg,heightM)
%IMULOCALGRAVITY WGS-84 normal gravity magnitude at latitude and height.
% g = imuLocalGravity(latitudeDeg,heightM) returns the normal gravity
% [m/s^2] from the Somigliana closed formula on the WGS-84 ellipsoid, with
% the second-order free-air height correction of NIMA TR8350.2 (3rd ed.,
% eq. 4-1 and 4-3). heightM is the ellipsoidal height [m] (default 0).
%
% Use the local value as the reference input of a gravity tumble test
% (IEEE Std 1293): the standard gravity 9.80665 m/s^2 differs from the local
% value by up to 0.5 %, which goes straight into the estimated scale factor.
% Normal gravity can differ from the true local gravity by about 1e-4
% relative (gravity anomaly); use a surveyed value when the scale-factor
% target is tighter than that.
if nargin<2
    heightM = 0;
end
gammaEquator = 9.7803253359;      % [m/s^2]
k = 0.00193185265241;             % Somigliana constant [-]
e2 = 0.00669437999013;            % first eccentricity squared [-]
a = 6378137.0;                    % semi-major axis [m]
f = 1/298.257223563;              % flattening [-]
m = 0.00344978650684;             % omega^2 a^2 b / GM [-]
s2 = sind(latitudeDeg).^2;
gamma0 = gammaEquator*(1 + k*s2)./sqrt(1 - e2*s2);
g = gamma0.*(1 - 2/a*(1 + f + m - 2*f*s2).*heightM + 3/a^2*heightM.^2);
end
