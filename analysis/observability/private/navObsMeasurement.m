function H = navObsMeasurement(update, nx)
%NAVOBSMEASUREMENT Jacobian of a recorded update for nx states (NAV-27).
% The 16 recorded columns plus, for nx = 19, the scale-factor columns of the
% stationary accelerometer update (acc = (I + diag(sf))*f + ba: diag(f) with
% f the predicted gravity reaction, recovered from H(:,1:3) = skew(f)). The
% GNSS update's latency terms in sf (0.5*age^2*C*diag(f)) are neglected.
H = [update.H, zeros(size(update.H,1), nx - 16)];
if nx > 16 && strcmp(update.Tag,'acc')
    f = [update.H(3,2); update.H(1,3); update.H(2,1)];
    H(:,17:19) = diag(f);
end
end
