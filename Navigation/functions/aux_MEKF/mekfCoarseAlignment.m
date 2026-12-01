function q_nb = mekfCoarseAlignment(acc_b, mag_b, mag_ref_n)
%MEKFCOARSEALIGNMENT TRIAD coarse alignment from one stationary sample.
% q_nb = mekfCoarseAlignment(acc_b, mag_b, mag_ref_n) returns the body-to-NED
% quaternion [qx; qy; qz; qw] (scalar last, Hamilton, consistent with
% quatToDcm) from the measured specific force acc_b [m/s^2] and magnetic field
% mag_b (any unit) in body axes and the reference field mag_ref_n in NED.
% At rest the specific force is -g, so the down direction in body axes is
% -acc_b/|acc_b|. Gravity is the primary vector (tilt), the magnetic field
% the secondary one (heading only), so magnetic errors do not tilt the result.
% Review item NAV-09. Returns the identity quaternion if an input is degenerate.
% Code-generation compatible.
q_nb = [0.0; 0.0; 0.0; 1.0];
accNorm = sqrt(acc_b(1)^2 + acc_b(2)^2 + acc_b(3)^2);
magNorm = sqrt(mag_b(1)^2 + mag_b(2)^2 + mag_b(3)^2);
refNorm = sqrt(mag_ref_n(1)^2 + mag_ref_n(2)^2 + mag_ref_n(3)^2);
if accNorm < 1.0e-6 || magNorm < 1.0e-12 || refNorm < 1.0e-12
    return
end
down_b = -acc_b / accNorm;
down_n = [0.0; 0.0; 1.0];
east_b = cross(down_b, mag_b / magNorm);
east_n = cross(down_n, mag_ref_n / refNorm);
eastNormB = sqrt(east_b(1)^2 + east_b(2)^2 + east_b(3)^2);
eastNormN = sqrt(east_n(1)^2 + east_n(2)^2 + east_n(3)^2);
if eastNormB < 1.0e-6 || eastNormN < 1.0e-6
    return
end
east_b = east_b / eastNormB;
east_n = east_n / eastNormN;
C_nb = [down_n, east_n, cross(down_n, east_n)] * ...
       [down_b, east_b, cross(down_b, east_b)]';
q_nb = dcmToQuat(C_nb);
end

function q = dcmToQuat(C)
% Shepperd's method; inverse of quatToDcm (C = C_nb), scalar last.
tr = C(1,1) + C(2,2) + C(3,3);
if tr > 0.0
    w = 0.5*sqrt(1.0 + tr);
    q = [(C(3,2)-C(2,3))/(4.0*w); (C(1,3)-C(3,1))/(4.0*w); (C(2,1)-C(1,2))/(4.0*w); w];
elseif C(1,1) >= C(2,2) && C(1,1) >= C(3,3)
    x = 0.5*sqrt(1.0 + C(1,1) - C(2,2) - C(3,3));
    q = [x; (C(1,2)+C(2,1))/(4.0*x); (C(1,3)+C(3,1))/(4.0*x); (C(3,2)-C(2,3))/(4.0*x)];
elseif C(2,2) >= C(3,3)
    y = 0.5*sqrt(1.0 + C(2,2) - C(1,1) - C(3,3));
    q = [(C(1,2)+C(2,1))/(4.0*y); y; (C(2,3)+C(3,2))/(4.0*y); (C(1,3)-C(3,1))/(4.0*y)];
else
    z = 0.5*sqrt(1.0 + C(3,3) - C(1,1) - C(2,2));
    q = [(C(1,3)+C(3,1))/(4.0*z); (C(2,3)+C(3,2))/(4.0*z); z; (C(2,1)-C(1,2))/(4.0*z)];
end
q = q / sqrt(q(1)^2 + q(2)^2 + q(3)^2 + q(4)^2);
if q(4) < 0.0
    q = -q;
end
end
