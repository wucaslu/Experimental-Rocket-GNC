function llaDegM = gnssNeuToLla(positionNEU, referenceLLArad)
%GNSSNEUTOLLA Convert local trajectory position to GNSS latitude/longitude.
%   positionNEU is [north_m; east_m; absolute_altitude_m], a 3-by-1 vector.
%   referenceLLArad is [latitude_rad; longitude_rad; altitude_m], 3-by-1.
%   llaDegM is [latitude_deg; longitude_deg; absolute_altitude_m], 3-by-1.
%
%   The receiver model's conversion: exact on the WGS-84 ellipsoid, as a
%   real receiver reports its position (neuToLlaExact, review item ENV-09),
%   and the same conversion as the Environment truth. The onboard inverse,
%   gnssLlaToNed, keeps the flight code's small-area approximation, so the
%   round trip carries its error (about 0.3 m at an IREC apogee). The third
%   position component is absolute source altitude, not local Up. The source
%   altitude datum is unspecified; no geoid conversion is made.

    assert(isequal(size(positionNEU), [3, 1]));
    assert(isequal(size(referenceLLArad), [3, 1]));
    % Longitude is undefined at a reference pole in the local frame.
    assert(abs(cos(referenceLLArad(1))) > 1.0e-12);

    llaRadM = neuToLlaExact(positionNEU, referenceLLArad);
    llaDegM = [llaRadM(1) * (180.0 / pi); ...
               llaRadM(2) * (180.0 / pi); llaRadM(3)];
end
