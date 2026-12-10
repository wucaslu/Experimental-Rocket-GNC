function [B_ECEF, B_NED, B_sph] = magneticFieldIgrf(LLA, g, h, Nmax)
%MAGNETICFIELDIGRF Spherical-harmonic main field at a geodetic position.
% INPUTS
%   LLA [3x1]: [geodetic latitude (rad); longitude (rad); height (m)] on the
%       WGS-84 ellipsoid (MSL height is used as ellipsoid height; the geoid
%       separation moves the field by about 0.02 nT per metre).
%   g, h [at least (Nmax+1) x Nmax] (T): Schmidt semi-normalised Gauss
%       coefficients; row m+1, column degree n (IGRF14.m at the flight date).
%   Nmax [1x1] (-): maximum harmonic degree, 1 to 13.
% OUTPUTS
%   B_ECEF [3x1] (T): field in Earth-fixed Cartesian [X; Y; Z] axes.
%   B_NED [3x1] (T): field along the local geodetic [North; East; Down].
%   B_sph [3x1] (T): [radial outward; co-latitude southward; longitude
%       eastward] at the geocentric position.
% The geodetic position is converted to geocentric radius and latitude, the
% IGRF reference radius is 6371.2 km, and the field is rotated to the
% geodetic local frame (review item ENV-08). The truth and the onboard
% field blocks both call this function.

    a = 6378.137;               % WGS-84 semi-major axis [km]
    e2 = 6.69437999014e-3;      % WGS-84 first eccentricity squared
    Re = 6371.2;                % IGRF reference radius [km]

    lat = LLA(1,1);             % geodetic latitude [rad]
    lon = LLA(2,1);
    alt = LLA(3,1) * 1e-3;      % height [km]

%% Pre-settings

    S_nm   = zeros(Nmax+1, Nmax);
    P_nm   = zeros(Nmax+1, Nmax);
    d_P_nm = zeros(Nmax+1, Nmax);
    K_nm   = zeros(Nmax+1, Nmax);

    g_nm = zeros(Nmax+1, Nmax);
    h_nm = zeros(Nmax+1, Nmax);

    S_00   = 1;
    P_00   = 1;
    d_P_00 = 0;

%% Geocentric position of the geodetic point

    sinLat = sin(lat);
    cosLat = cos(lat);
    primeVertical = a / sqrt(1 - e2*sinLat^2);
    axisDistance = (primeVertical + alt) * cosLat;   % from the polar axis [km]
    zAxis = (primeVertical*(1 - e2) + alt) * sinLat;  % along the polar axis [km]

    % Radius from Earth's center [km]
    r = sqrt(axisDistance^2 + zAxis^2);

    % Geocentric latitude
    delta = atan2(zAxis, axisDistance);

    % Co-latitude
    theta = pi/2 - delta;

    % Longitude from Greenwich
    phi = lon;

%% Gauss normalization

    % Coefficients S_n,m
    for j = 1:Nmax
        if j == 1
            S_nm(1,j) = S_00 * ((2*j - 1)/j);
        else
            S_nm(1,j) = S_nm(1,j-1) * ((2*j - 1)/j);
        end
    end

    for j = 1:Nmax
        for i = 2:j+1
            m = i - 1;
            S_nm(i,j) = S_nm(i-1,j) * sqrt( ...
                ((kronDel(1,m) + 1) * (j - m + 1)) / (j + m) );
        end
    end

    % Coefficients K_n,m
    for j = 1:Nmax
        for i = 1:j+1
            m = i - 1;

            if j == 1
                K_nm(i,j) = 0;
            else
                K_nm(i,j) = ((j - 1)^2 - m^2) / ...
                            ((2*j - 1) * (2*j - 3));
            end
        end
    end

%% Associated Legendre functions

    P_nm(1,1) = cos(theta) * P_00;    % P_1,0
    P_nm(2,1) = sin(theta) * P_00;    % P_1,1

    for j = 2:Nmax
        for i = 1:j+1
            m = i - 1;

            if m == j
                P_nm(i,j) = sin(theta) * P_nm(j,j-1);
            else
                if j < 3
                    % Degree zero supplies the missing zonal recurrence term.
                    % For m=1, K_nm is zero at degree two.
                    P_nm(i,j) = cos(theta) * P_nm(i,j-1) ...
                              - K_nm(i,j) * P_00;
                else
                    P_nm(i,j) = cos(theta) * P_nm(i,j-1) ...
                              - K_nm(i,j) * P_nm(i,j-2);
                end
            end
        end
    end

%% Derivatives of associated Legendre functions wrt theta

    d_P_nm(1,1) = cos(theta) * d_P_00 - sin(theta) * P_00;
    d_P_nm(2,1) = sin(theta) * d_P_00 + cos(theta) * P_00;

    for j = 2:Nmax
        for i = 1:j+1
            m = i - 1;

            if m == j
                d_P_nm(i,j) = sin(theta) * d_P_nm(j,j-1) ...
                            + cos(theta) * P_nm(j,j-1);
            else
                if j < 3
                    d_P_nm(i,j) = cos(theta) * d_P_nm(i,j-1) ...
                                - sin(theta) * P_nm(i,j-1) ...
                                - K_nm(i,j) * d_P_00;
                else
                    d_P_nm(i,j) = cos(theta) * d_P_nm(i,j-1) ...
                                - sin(theta) * P_nm(i,j-1) ...
                                - K_nm(i,j) * d_P_nm(i,j-2);
                end
            end
        end
    end

%% Gaussian coefficient normalization

    for j = 1:Nmax
        for i = 1:j+1
            g_nm(i,j) = S_nm(i,j) * g(i,j);
            h_nm(i,j) = S_nm(i,j) * h(i,j);
        end
    end

%% Magnetic field components in spherical coordinates

    % Radial component
    pr = 0;

    for j = 1:Nmax
        dx = 0;
        sx = (Re/r)^(j+2) * (j + 1);

        for i = 1:j+1
            m = i - 1;

            dx = dx + ...
                (g_nm(i,j) * cos(m*phi) + h_nm(i,j) * sin(m*phi)) ...
                * P_nm(i,j);
        end

        pr = pr + sx * dx;
    end

    B_r = pr;

    % Co-latitude component
    pr = 0;

    for j = 1:Nmax
        dx = 0;
        sx = (Re/r)^(j+2);

        for i = 1:j+1
            m = i - 1;

            dx = dx + ...
                (g_nm(i,j) * cos(m*phi) + h_nm(i,j) * sin(m*phi)) ...
                * d_P_nm(i,j);
        end

        pr = pr + sx * dx;
    end

    B_theta = -pr;

    % Longitude / azimuth component
    pr = 0;

    for j = 1:Nmax
        dx = 0;
        sx = (Re/r)^(j+2);

        for i = 1:j+1
            m = i - 1;

            dx = dx + ...
                m * (-g_nm(i,j) * sin(m*phi) + h_nm(i,j) * cos(m*phi)) ...
                * P_nm(i,j);
        end

        pr = pr + sx * dx;
    end

    if abs(sin(theta)) < 1e-12
        B_phi = 0;
    else
        B_phi = -pr / sin(theta);
    end

    B_sph = [B_r; B_theta; B_phi];

%% Convert to Earth-fixed Cartesian frame (geocentric spherical components)

    B_1 = (B_r*cos(delta) + B_theta*sin(delta)) * cos(phi) ...
          - B_phi*sin(phi);

    B_2 = (B_r*cos(delta) + B_theta*sin(delta)) * sin(phi) ...
          + B_phi*cos(phi);

    B_3 = B_r*sin(delta) - B_theta*cos(delta);

    B_ECEF = [B_1; B_2; B_3];

%% Rotate to the local geodetic North-East-Down frame

    B_NED = [-sinLat*cos(phi)*B_1 - sinLat*sin(phi)*B_2 + cosLat*B_3;
             -sin(phi)*B_1 + cos(phi)*B_2;
             -cosLat*cos(phi)*B_1 - cosLat*sin(phi)*B_2 - sinLat*B_3];

end
