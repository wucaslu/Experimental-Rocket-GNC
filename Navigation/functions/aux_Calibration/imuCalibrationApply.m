function [f,w] = imuCalibrationApply(cal,yAcc,yGyro,temperature)
%IMUCALIBRATIONAPPLY Correct raw IMU samples with calibration parameters.
% [f,w] = imuCalibrationApply(cal,yAcc,yGyro) inverts the calibration models
%   yAcc  = bA + KA*f + K2A.*(KA*f).^2
%   yGyro = bG + KG*w + K2G.*(KG*w).^2 + G*f
% for raw accelerometer (3xN, m/s^2) and gyro (3xN, rad/s) samples and
% returns the specific force f and angular rate w in the calibration
% reference frame (fixture or body frame, see the procedure). The
% second-order term is inverted exactly per axis. Pass yGyro = [] to correct
% the accelerometer only.
% cal.Acc and cal.Gyro: Bias (3x1), K (3x3), optional K2 (3x1); cal.Gyro.G
% (3x3) optional. Optional temperature models (imuThermalFit):
%   cal.<sensor>.Thermal.Bias        absolute bias vs temperature (3 rows)
%   cal.<sensor>.Thermal.ScaleFactor relative change of the scale factors
%                                    (3 rows): K(T) = diag(1 + s(T))*K
% [f,w] = imuCalibrationApply(cal,yAcc,yGyro,temperature) evaluates them at
% the sample temperatures (scalar or 1xN, degC).
if nargin<4
    temperature = [];
end
f = correct(cal.Acc,yAcc,temperature,zeros(size(yAcc)));
w = [];
if nargin>=3 && ~isempty(yGyro)
    gf = zeros(size(yGyro));
    if isfield(cal.Gyro,'G') && ~isempty(cal.Gyro.G)
        gf = cal.Gyro.G*f;
    end
    w = correct(cal.Gyro,yGyro,temperature,gf);
end
end

function u = correct(X,y,temperature,additive)
N = size(y,2);
bias = X.Bias.*ones(3,N);
K = X.K;
scale = ones(3,N);
if isfield(X,'Thermal') && ~isempty(temperature)
    T = temperature.*ones(1,N);
    if isfield(X.Thermal,'Bias')
        bias = imuThermalEvaluate(X.Thermal.Bias,T);
    end
    if isfield(X.Thermal,'ScaleFactor')
        scale = 1 + imuThermalEvaluate(X.Thermal.ScaleFactor,T);
    end
end
z = y - bias - additive;
if isfield(X,'K2') && any(X.K2)
    % z = v + K2.*v.^2  ->  v = 2z/(1 + sqrt(1 + 4*K2.*z)) (stable form).
    z = 2*z./(1 + sqrt(1 + 4*X.K2.*z));
end
u = K\(z./scale);
end
