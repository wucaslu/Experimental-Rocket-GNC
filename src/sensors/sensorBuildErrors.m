function X = sensorBuildErrors(X)
%SENSORBUILDERRORS Sensors-block error parameters from a physical error set.
% X = sensorBuildErrors(X) reads X.Error and writes the fields that the
% Sensors blocks use. The block chain applies y = diag(1 + ScaleFactor)*OR*u
% (+ nonlinearity, bias and noise), so the geometry is
%   OR = (I + N) * R,  R = expm(skew(MountingRotation)),
% where N is symmetric with zero diagonal (non-orthogonality / cross-axis
% coupling, or soft-iron coupling for a magnetometer) and R is an exact
% (orthonormal) mounting rotation. Because N is symmetric and R orthonormal,
% (I + N) and R are exactly the polar factors of OR.
% INPUT X.Error fields:
%   Bias [3x1] (sensor units), ScaleFactor [3x1] (-),
%   NonOrthogonality [3x1] (-), the [xy; xz; yz] entries of N,
%   MountingRotation [3x1] (rad), rotation vector from body to sensor axes,
%   GSensitivity [3x3] (rad/s per m/s^2), optional, gyroscope only.
% OUTPUT X with Bias, ScaleFactor, OR, MisalignmentAngle (rad, = |rotation|)
% and, when given, GSensitivity.
e = X.Error;
assert(isequal(size(e.Bias),[3 1]) && isequal(size(e.ScaleFactor),[3 1]) && ...
    isequal(size(e.NonOrthogonality),[3 1]) && isequal(size(e.MountingRotation),[3 1]), ...
    'SensorBuildErrors:Size','Bias, ScaleFactor, NonOrthogonality and MountingRotation must be 3x1.');
n = e.NonOrthogonality;
N = [0 n(1) n(2); n(1) 0 n(3); n(2) n(3) 0];
r = e.MountingRotation;
R = expm([0 -r(3) r(2); r(3) 0 -r(1); -r(2) r(1) 0]);
X.Bias = e.Bias;
X.ScaleFactor = e.ScaleFactor;
X.OR = (eye(3) + N)*R;
X.MisalignmentAngle = norm(r);
if isfield(e,'GSensitivity')
    assert(isequal(size(e.GSensitivity),[3 3]),'SensorBuildErrors:GSensitivity', ...
        'GSensitivity must be 3x3.');
    X.GSensitivity = e.GSensitivity;
end
end
