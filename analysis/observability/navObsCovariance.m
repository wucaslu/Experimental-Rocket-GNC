function P = navObsCovariance(records, P0, k0, MEKF, mode)
%NAVOBSCOVARIANCE Covariance of the MEKF under a what-if gain policy (NAV-27).
% P = navObsCovariance(records, P0, k0, MEKF, mode) propagates P0 (the
% covariance after step k0-1) through recorded steps k0..n of navObsRecord:
% the recorded Phi and Qd, then every recorded update in filter order with
% the Joseph form, then the recorded attitude reset P <- G*P*G',
% G = I - 0.5*skew(dtheta). P is [nx x nx x n], zero before k0.
% mode fields (defaults):
%   Gains          'asbuilt': the gain rows the block left open (bias rows
%                  closed in flight, s row by its gates, with the s step
%                  bound); 'open': every gain row open in every step except
%                  the s row on the pad (no s information there, and the
%                  block adds no s diffusion before launch)
%   ScaleFactor    false; true adds three accelerometer scale-factor states
%                  (prior ScaleFactorSigma, learned with the 'open' policy,
%                  closed with 'asbuilt' in flight) and drops the k*|f|
%                  process noise that stands for them (navObsStep)
%   ScaleFactorSigma  prior 1-sigma of each scale factor [-]
%   Reset          true: apply the recorded attitude reset
%   GnssCutStep    []: from this step on, GNSS updates are skipped
%   LearnScaleWithoutGnss  false: after the cut the s row stays closed, as
%                  the block's gate does without a fresh fix; true opens it
% The attitude reset uses the corrections of the recorded flight, so under
% another policy it is an approximation (the corrections would differ).
defaults = struct('Gains','asbuilt','ScaleFactor',false,'ScaleFactorSigma',0, ...
    'Reset',true,'GnssCutStep',[],'LearnScaleWithoutGnss',false);
names = fieldnames(defaults);
for i = 1:numel(names)
    if ~isfield(mode,names{i}), mode.(names{i}) = defaults.(names{i}); end
end
nx = 16 + 3*mode.ScaleFactor;
n = numel(records);
if size(P0,1) < nx
    P0 = blkdiag(P0, mode.ScaleFactorSigma^2*eye(nx - size(P0,1)));
end
open = strcmp(mode.Gains,'open');
assert(open || strcmp(mode.Gains,'asbuilt'),'NavObservability:Gains','Unknown gain policy %s.',mode.Gains);
P = zeros(nx,nx,n);
Pk = P0;
I = eye(nx);
for k = k0:n
    r = records{k};
    [Phi, Qd] = navObsStep(r, nx, MEKF, mode.ScaleFactor);
    Pk = Phi*Pk*Phi' + Qd; Pk = 0.5*(Pk + Pk');
    cut = ~isempty(mode.GnssCutStep) && k >= mode.GnssCutStep;
    for u = 1:numel(r.Updates)
        up = r.Updates{u};
        if cut && strcmp(up.Tag,'gnss'), continue; end
        H = navObsMeasurement(up, nx);
        if open
            eg = true; ea = true; es = ~r.Pad; c16 = 1;
        else
            eg = up.Eg; ea = up.Ea; es = up.Es; c16 = up.C16;
            if cut, es = mode.LearnScaleWithoutGnss && ~r.Pad; c16 = 1; end
        end
        K = (Pk*H')/(H*Pk*H' + up.R);
        if ~eg, K(10:12,:) = 0; end
        if ~ea
            K(13:15,:) = 0;
            if nx > 16, K(17:19,:) = 0; end
        end
        if es, K(16,:) = c16*K(16,:); else, K(16,:) = 0; end
        IKH = I - K*H;
        Pk = IKH*Pk*IKH' + K*up.R*K'; Pk = 0.5*(Pk + Pk');
        if mode.Reset
            G = I; G(1:3,1:3) = eye(3) - 0.5*skew3(up.DTheta);
            Pk = G*Pk*G'; Pk = 0.5*(Pk + Pk');
        end
    end
    P(:,:,k) = Pk;
end
end
