function g = mekfNormalGravity(latitudeRad, heightM)
%MEKFNORMALGRAVITY WGS-84 normal gravity magnitude for the onboard filter.
% g = mekfNormalGravity(latitudeRad, heightM) returns the normal gravity
% [m/s^2] at geodetic latitude latitudeRad [rad] and height heightM [m]:
% Somigliana surface gravity with the second-order height law of NIMA
% TR8350.2 (3rd ed., eq. 4-1 and 4-3). It is the same law as the truth plant's
% gravity block, so Navigation and truth agree exactly at equal height; the
% filter passes its own estimated absolute height (h0_m - p_n(3)).
% Code-generation compatible: scalar arithmetic only.
a = 6378137.0;                      % WGS-84 semi-major axis [m]
f = 1.0/298.257223563;              % flattening [-]
e2 = f*(2.0 - f);                   % first eccentricity squared [-]
gammaEquator = 9.7803253359;        % normal gravity at the equator [m/s^2]
k = 0.00193185265241;               % Somigliana constant [-]
omegaE = 7.292115e-5;               % Earth rotation rate [rad/s]
GM = 3.986004418e14;                % geocentric gravitational constant [m^3/s^2]
b = a*(1.0 - f);                    % semi-minor axis [m]
m = (omegaE*a)^2*b/GM;              % [-]
s2 = sin(latitudeRad)^2;
gamma0 = gammaEquator*(1.0 + k*s2)/sqrt(1.0 - e2*s2);
g = gamma0*(1.0 - (2.0*heightM/a)*(1.0 + f + m - 2.0*f*s2) + 3.0*(heightM/a)^2);
end
