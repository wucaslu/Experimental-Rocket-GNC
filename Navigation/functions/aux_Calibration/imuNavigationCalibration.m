function [C,description] = imuNavigationCalibration(cal,calMag,rotation,source,report,mode)
%IMUNAVIGATIONCALIBRATION Onboard calibration parameters from calibration results.
% C = imuNavigationCalibration(cal) builds the parameter struct of the
% Navigation 'Calibration Correction' block (review item NAV-18,
% navCalibrationCorrect) from the result of runImuCalibration (cal.Acc with
% Bias, K, K2; cal.Gyro with Bias, K, K2, G).
% C = imuNavigationCalibration(cal,calMag) adds the magnetometer result of
% imuMagCalibrate (Bias, K; aligned to the accelerometer frame when it was
% given Up). Without calMag, or with calMag = [], the magnetometer is left
% uncorrected.
% C = imuNavigationCalibration(cal,calMag,rotation) adds the calibration-
% frame -> body rotation of imuBodyAlignment (test T8); identity by default
% (an accelerometer calibration already referenced to the body frame, e.g.
% T2 in a fixture that is the airframe interface).
% [C,description] = imuNavigationCalibration(cal,calMag,rotation,source,
% report,mode) also returns the text source (for NavCalibrationInfo; the
% block parameter itself holds no text), copies the standard uncertainties
% of the runImuCalibration report (report.Accelerometer / report.Gyroscope)
% and of calMag into C.Uncertainty, and sets C.Mode from mode ('file' -> 1,
% the default; 'simulated' -> 2). Missing optional fields (K2, G) are set to
% zero. C.Enabled is true.
if nargin<2, calMag = []; end
if nargin<3 || isempty(rotation), rotation = eye(3); end
if nargin<4 || isempty(source), source = 'calibration result'; end
if nargin<5, report = []; end
if nargin<6 || isempty(mode), mode = 'file'; end
C = navCalibrationIdentity();
C.Enabled = true;
switch lower(char(mode))
    case 'file', C.Mode = 1;
    case 'simulated', C.Mode = 2;
    otherwise, error('imuNavigationCalibration:Mode','mode must be ''file'' or ''simulated''.');
end
description = char(source);
C.Acc.Bias = cal.Acc.Bias(:);
C.Acc.K = cal.Acc.K;
C.Acc.K2 = getField(cal.Acc,'K2',zeros(3,1));
C.Gyro.Bias = cal.Gyro.Bias(:);
C.Gyro.K = cal.Gyro.K;
C.Gyro.K2 = getField(cal.Gyro,'K2',zeros(3,1));
C.Gyro.G = getField(cal.Gyro,'G',zeros(3));
if ~isempty(calMag)
    C.Mag.Bias = calMag.Bias(:);
    C.Mag.K = calMag.K;
    C.Uncertainty.Mag.Bias = calMag.Std.Bias(:);
    C.Uncertainty.Mag.Alignment = calMag.Std.Alignment(:);
end
assert(isequal(size(rotation),[3 3]) && norm(rotation.'*rotation - eye(3)) < 1e-9 && ...
    det(rotation) > 0,'imuNavigationCalibration:Rotation','rotation must be a 3x3 rotation matrix.');
C.Rotation = rotation;
if ~isempty(report)
    C.Uncertainty.Acc = sensorUncertainty(report.Accelerometer,C.Uncertainty.Acc);
    C.Uncertainty.Gyro = sensorUncertainty(report.Gyroscope,C.Uncertainty.Gyro);
    if isfield(report.Gyroscope,'StdG')
        C.Uncertainty.Gyro.G = report.Gyroscope.StdG;
    end
end
end

function u = sensorUncertainty(s,u)
u.Bias = s.StdBias(:);
u.ScaleFactor = s.StdScaleFactor(:);
u.NonOrthogonality = s.StdNonOrthogonality(:);
u.MountingRotation = s.StdMountingRotation(:);
end

function value = getField(s,name,default)
if isfield(s,name) && ~isempty(s.(name))
    value = s.(name);
    value = reshape(value,size(default));
else
    value = default;
end
end
