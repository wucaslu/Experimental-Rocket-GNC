function [Phi, Qd] = navObsStep(record, nx, MEKF, scaleFactor)
%NAVOBSSTEP Transition and process noise of one recorded MEKF step (NAV-27).
% nx = 16 returns the recorded Phi and Qd. nx = 19 appends three body-axis
% accelerometer scale-factor states sf (constant): the velocity error gains
% -C_nb*diag(f_b)*sf, first order in dt like the block. With scaleFactor
% true the k*|f| share of the thrust-scaled accelerometer noise (NAV-22),
% which stands for the unmodelled scale factor, mounting and
% non-orthogonality, is removed; sigma_a and the nonlinearity term stay.
Phi = record.Phi; Qd = record.Qd;
if nx == 16, return; end
F = zeros(nx); F(4:6,17:19) = -record.C*diag(record.f);
Phi = blkdiag(Phi, eye(3)) + F*record.Dt;
if scaleFactor
    fn = norm(record.f);
    ad = MEKF.sigma_a^2;
    if MEKF.acc_force_noise_enabled
        ad = ad + (MEKF.acc_force_noise_nl*fn^2)^2*MEKF.acc_force_noise_tau;
    end
    Qd(4:6,4:6) = record.C*(ad*eye(3))*record.C'*record.Dt;
end
Qd = blkdiag(Qd, zeros(3));
end
