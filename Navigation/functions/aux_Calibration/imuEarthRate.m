function omega = imuEarthRate(latitudeDeg,attitude)
%IMUEARTHRATE Earth rotation rate seen by a stationary gyro.
% omega = imuEarthRate(latitudeDeg) is the Earth rate in local NED axes
% [rad/s]: OmegaE*[cos(lat); 0; -sin(lat)], OmegaE = 7.292115e-5 rad/s
% (WGS-84).
% omega = imuEarthRate(latitudeDeg,attitude), attitude 3x3xP fixture -> NED
% rotations (e.g. imuCalibrationDesign(...).Rotation, with the real
% heading), returns the 3xP Earth rate in the fixture frame of each
% position: attitude(:,:,p).' * omegaNED.
OmegaE = 7.292115e-5;
omegaNED = OmegaE*[cosd(latitudeDeg); 0; -sind(latitudeDeg)];
if nargin<2
    omega = omegaNED;
    return
end
P = size(attitude,3);
omega = zeros(3,P);
for p = 1:P
    omega(:,p) = attitude(:,:,p).'*omegaNED;
end
end
