function llaRadM = neuToLlaExact(positionNEU, referenceLLArad)
%NEUTOLLAEXACT Exact WGS-84 latitude, longitude and height of a local point.
%   positionNEU is [north_m; east_m; absolute_altitude_m], a 3-by-1 vector:
%   north and east along the tangent plane at the reference point, and the
%   third component the absolute altitude, so local Up = altitude - h0.
%   referenceLLArad is [latitude_rad; longitude_rad; altitude_m], 3-by-1.
%   llaRadM is [latitude_rad; longitude_rad; altitude_m], 3-by-1.
%
%   The point is placed in Earth-centred, Earth-fixed coordinates from the
%   reference point and its north, east and up (ellipsoid normal) axes, and
%   converted back to geodetic coordinates on the WGS-84 ellipsoid. The
%   altitude is in the datum of the reference altitude (no geoid conversion);
%   along the reference vertical it equals the input altitude. This is the
%   truth-side conversion (review item ENV-09): it replaces the small-area
%   approximation that the onboard inverse, gnssLlaToNed, still uses.

    assert(isequal(size(positionNEU), [3, 1]));
    assert(isequal(size(referenceLLArad), [3, 1]));

    semimajorAxis_m = 6378137.0;
    eccentricitySquared = 6.69437999014e-3;
    latitude0_rad = referenceLLArad(1);
    longitude0_rad = referenceLLArad(2);
    altitude0_m = referenceLLArad(3);
    sinLatitude0 = sin(latitude0_rad);
    cosLatitude0 = cos(latitude0_rad);
    sinLongitude0 = sin(longitude0_rad);
    cosLongitude0 = cos(longitude0_rad);
    primeVertical0_m = semimajorAxis_m / ...
        sqrt(1.0 - eccentricitySquared * sinLatitude0^2);

    % Reference point and its local axes in ECEF.
    reference_m = [(primeVertical0_m + altitude0_m) * cosLatitude0 * cosLongitude0; ...
        (primeVertical0_m + altitude0_m) * cosLatitude0 * sinLongitude0; ...
        (primeVertical0_m * (1.0 - eccentricitySquared) + altitude0_m) * sinLatitude0];
    northAxis = [-sinLatitude0 * cosLongitude0; -sinLatitude0 * sinLongitude0; cosLatitude0];
    eastAxis = [-sinLongitude0; cosLongitude0; 0.0];
    upAxis = [cosLatitude0 * cosLongitude0; cosLatitude0 * sinLongitude0; sinLatitude0];
    point_m = reference_m + positionNEU(1) * northAxis + ...
        positionNEU(2) * eastAxis + (positionNEU(3) - altitude0_m) * upAxis;

    % ECEF to geodetic: fixed-point iteration on latitude. Started from the
    % surface solution, each pass shrinks the error by about e^2*h/a, so five
    % passes reach round-off for any altitude a rocket flies.
    longitude_rad = atan2(point_m(2), point_m(1));
    axisDistance_m = sqrt(point_m(1)^2 + point_m(2)^2);
    latitude_rad = atan2(point_m(3), axisDistance_m * (1.0 - eccentricitySquared));
    for iteration = 1:5
        sinLatitude = sin(latitude_rad);
        primeVertical_m = semimajorAxis_m / ...
            sqrt(1.0 - eccentricitySquared * sinLatitude^2);
        altitude_m = axisDistance_m * cos(latitude_rad) + point_m(3) * sinLatitude - ...
            semimajorAxis_m^2 / primeVertical_m;
        latitude_rad = atan2(point_m(3), axisDistance_m * ...
            (1.0 - eccentricitySquared * primeVertical_m / (primeVertical_m + altitude_m)));
    end
    sinLatitude = sin(latitude_rad);
    altitude_m = axisDistance_m * cos(latitude_rad) + point_m(3) * sinLatitude - ...
        semimajorAxis_m * sqrt(1.0 - eccentricitySquared * sinLatitude^2);

    llaRadM = [latitude_rad; longitude_rad; altitude_m];
end
