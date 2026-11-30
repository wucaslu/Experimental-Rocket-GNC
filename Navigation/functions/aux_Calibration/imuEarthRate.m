function omega = imuEarthRate(latitudeDeg,attitude,mode)
%IMUEARTHRATE Earth rotation rate seen by a stationary gyro.
% omega = imuEarthRate(latitudeDeg) is the Earth rate in local NED axes
% [rad/s]: OmegaE*[cos(lat); 0; -sin(lat)], OmegaE = 7.292115e-5 rad/s
% (WGS-84).
% omega = imuEarthRate(latitudeDeg,attitude), attitude 3x3xP fixture -> NED
% rotations (e.g. imuCalibrationDesign(...).Rotation, with the real
% heading), returns the 3xP Earth rate in the fixture frame of each
% position: attitude(:,:,p).' * omegaNED.
% omega = imuEarthRate(latitudeDeg,up,'vertical'), up 3xP up directions in
% the fixture frame (or measured gravity directions, f/|f|), returns only
% the vertical component, OmegaE*sin(lat)*up. It needs no heading, so it
% suits hand-set positions; the horizontal part (OmegaE*cos(lat), 13.9
% deg/h at 22 deg latitude) is then left in the data.
OmegaE = 7.292115e-5;
omegaNED = OmegaE*[cosd(latitudeDeg); 0; -sind(latitudeDeg)];
if nargin<2
    omega = omegaNED;
    return
end
if nargin>=3 && strcmpi(mode,'vertical')
    up = attitude./sqrt(sum(attitude.^2,1));
    omega = OmegaE*sind(latitudeDeg)*up;
    return
end
P = size(attitude,3);
omega = zeros(3,P);
for p = 1:P
    omega(:,p) = attitude(:,:,p).'*omegaNED;
end
end
