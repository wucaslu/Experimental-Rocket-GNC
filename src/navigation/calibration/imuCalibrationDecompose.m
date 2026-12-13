function e = imuCalibrationDecompose(K,covarianceK)
%IMUCALIBRATIONDECOMPOSE Split a 3x3 sensor matrix into the Sensors error set.
% e = imuCalibrationDecompose(K) writes K in the convention of
% src/sensors/sensorBuildErrors.m and the Sensors blocks,
%   K = diag(1 + ScaleFactor) * (I + N) * expm(skew(MountingRotation)),
% with N symmetric and zero-diagonal (NonOrthogonality = [Nxy; Nxz; Nyz]).
% The 9 parameters match the 9 entries of K. D = diag(1 + ScaleFactor) is
% the fixed point that makes sqrtm(inv(D)*K*K'*inv(D)) = I + N have a unit
% diagonal; then R = inv(I + N)*inv(D)*K is exactly orthonormal.
% e fields: ScaleFactor, NonOrthogonality, MountingRotation (3x1, rad),
%   MisalignmentAngle (rad), Rotation (3x3), Iterations.
% e = imuCalibrationDecompose(K,covarianceK) also propagates the 9x9
% covariance of vec(K) (column-major) to e.Std.ScaleFactor,
% e.Std.NonOrthogonality, e.Std.MountingRotation and e.Covariance (9x9 of
% [ScaleFactor; NonOrthogonality; MountingRotation]) by a numerical
% Jacobian. These standard uncertainties are the values for the
% 'calibrated' SensorErrorProfile (see the calibration procedure).
[p,iterations,R] = decompose(K);
e.ScaleFactor = p(1:3);
e.NonOrthogonality = p(4:6);
e.MountingRotation = p(7:9);
e.MisalignmentAngle = norm(p(7:9));
e.Rotation = R;
e.Iterations = iterations;
if nargin>1 && ~isempty(covarianceK)
    J = zeros(9);
    h = 1e-7;
    for n = 1:9
        Kp = K;
        Kp(n) = Kp(n) + h;
        Km = K;
        Km(n) = Km(n) - h;
        J(:,n) = (decompose(Kp) - decompose(Km))/(2*h);
    end
    C = J*covarianceK*J.';
    e.Covariance = C;
    s = sqrt(diag(C));
    e.Std.ScaleFactor = s(1:3);
    e.Std.NonOrthogonality = s(4:6);
    e.Std.MountingRotation = s(7:9);
end
end

function [p,iterations,R] = decompose(K)
S = K*K.';
d = sqrt(diag(S));
for iterations = 1:100
    M = sqrtm(S./(d*d.'));
    M = real(M + M.')/2;
    m = diag(M);
    d = d.*m;
    if max(abs(m - 1)) < 1e-15
        break
    end
end
M = sqrtm(S./(d*d.'));
M = real(M + M.')/2;
N = M - diag(diag(M));
R = M\(K./d);
[U,~,V] = svd(R);                    % remove round-off from R
R = U*V.';
p = [d - 1; N(1,2); N(1,3); N(2,3); calLogSO3(R)];
end
