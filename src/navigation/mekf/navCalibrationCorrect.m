function [w,f,B] = navCalibrationCorrect(yGyro,yAcc,yMag,C)
%NAVCALIBRATIONCORRECT Onboard sensor calibration before the MEKF (review item NAV-18).
% [w,f,B] = navCalibrationCorrect(yGyro,yAcc,yMag,C) corrects one sample of
% raw gyro (rad/s), accelerometer (m/s^2) and magnetometer (T) outputs
% (3x1 each) by inverting the calibration models of
% docs/procedures/imu-calibration.md:
%   yAcc  = bA + KA*f + K2A.*(KA*f).^2            (tests T2, T5)
%   yGyro = bG + KG*w + K2G.*(KG*w).^2 + G*f      (tests T3, T4)
%   yMag  = bM + KM*B                             (test T10)
% and then rotates the three into the body frame with C.Rotation (T8,
% calibration frame -> body). The accelerometer is corrected first: its f,
% in the calibration frame, feeds the gyro g-sensitivity term. This is the
% per-sample, code-generation form of imuCalibrationApply (without the
% temperature model) plus the magnetometer and the rotation.
% C fields (navCalibrationIdentity gives the defaults):
%   Enabled (logical): false returns the inputs unchanged.
%   Acc.Bias (3x1), Acc.K (3x3), Acc.K2 (3x1);
%   Gyro.Bias (3x1), Gyro.K (3x3), Gyro.K2 (3x1), Gyro.G (3x3, rad/s per m/s^2);
%   Mag.Bias (3x1, T), Mag.K (3x3);
%   Rotation (3x3).
if ~C.Enabled
    w = yGyro;
    f = yAcc;
    B = yMag;
    return
end
fCal = invertAxis(C.Acc.K,C.Acc.K2,yAcc - C.Acc.Bias);
wCal = invertAxis(C.Gyro.K,C.Gyro.K2,yGyro - C.Gyro.Bias - C.Gyro.G*fCal);
BCal = C.Mag.K\(yMag - C.Mag.Bias);
w = C.Rotation*wCal;
f = C.Rotation*fCal;
B = C.Rotation*BCal;
end

function u = invertAxis(K,K2,z)
% z = v + K2.*v.^2 with v = K*u, inverted per axis in the stable form
% v = 2z/(1 + sqrt(1 + 4*K2*z)), then u = K\v.
v = z;
for i = 1:3
    if K2(i) ~= 0
        v(i) = 2*z(i)/(1 + sqrt(max(1 + 4*K2(i)*z(i),0)));
    end
end
u = K\v;
end
