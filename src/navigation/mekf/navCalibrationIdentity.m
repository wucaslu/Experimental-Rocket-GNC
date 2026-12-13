function C = navCalibrationIdentity()
%NAVCALIBRATIONIDENTITY Default (disabled) onboard calibration (review item NAV-18).
% C = navCalibrationIdentity() returns the parameter struct of the
% 'Calibration Correction' block (navCalibrationCorrect) with Enabled =
% false and identity values: zero biases and second-order terms, identity
% matrices, zero g-sensitivity. With Enabled = false the block passes the
% raw sensor outputs through unchanged. Every field is always present and
% numeric or logical (a run-time block parameter cannot hold text), so the
% block's parameter type does not depend on the calibration source.
% Mode: 0 none, 1 file, 2 simulated (config/navigation/navCalibrationSettings.m; the
% description of the source is the separate variable NavCalibrationInfo).
% Uncertainty holds the calibration's standard uncertainties (k = 1; NaN when
% unknown), which rocketPlantMain.m uses for the MEKF error budget when the
% correction is on.
C.Enabled = false;
C.Mode = 0;
C.Acc = struct('Bias',zeros(3,1),'K',eye(3),'K2',zeros(3,1));
C.Gyro = struct('Bias',zeros(3,1),'K',eye(3),'K2',zeros(3,1),'G',zeros(3));
C.Mag = struct('Bias',zeros(3,1),'K',eye(3));
C.Rotation = eye(3);
unknown = NaN(3,1);
C.Uncertainty.Acc = struct('Bias',unknown,'ScaleFactor',unknown, ...
    'NonOrthogonality',unknown,'MountingRotation',unknown);
C.Uncertainty.Gyro = struct('Bias',unknown,'ScaleFactor',unknown, ...
    'NonOrthogonality',unknown,'MountingRotation',unknown,'G',NaN(3));
C.Uncertainty.Mag = struct('Bias',unknown,'Alignment',unknown);
end
