function [C,info] = imuSimulatedBenchCalibration(Sensor,options)
%IMUSIMULATEDBENCHCALIBRATION Onboard calibration from a simulated bench session.
% [C,info] = imuSimulatedBenchCalibration(Sensor) calibrates the sensors
% described by Sensor (after sensorBuildErrors: a profile, or one Monte
% Carlo draw) the way docs/procedures/imu-calibration.md does on the bench,
% with simulated data, and returns the parameters of the Navigation
% 'Calibration Correction' block (review item NAV-18):
%   1. Tests T2/T3/T4: runImuCalibration('simulate') with this Sensor
%      (twenty-six positions, forward and reverse, 30 s dwell; the fixture is
%      taken as the airframe interface, so the result is in the body frame).
%   2. Test T10: the magnetometer in options.MagPositions random
%      orientations (options.MagDwell each) in the bench field, with the
%      up direction from the accelerometer means corrected by step 1, so
%      the magnetometer is aligned to the calibrated accelerometer frame
%      (imuMagCalibrate).
% C (imuNavigationCalibration) has Mode 2 (simulated), the corrections, and
% the standard uncertainties of both steps in C.Uncertainty.
% options (defaults): Seed (1), MagPositions (24), MagDwell (10 s),
%   FieldMagnitude (23.5e-6 T), Inclination (-38 deg), Declination (-21 deg),
%   Gravity (imuLocalGravity(-22, 850)): the example bench of the procedure.
% info: Report (runImuCalibration), CalMag (imuMagCalibrate), Seconds,
%   Description (text for NavCalibrationInfo).
% The procedure's acceptance rows are not applied: the stressed profile
% sits at the datasheet limits by construction.
if nargin<2, options = struct(); end
o = struct('Seed',1,'MagPositions',24,'MagDwell',10,'FieldMagnitude',23.5e-6, ...
    'Inclination',-38,'Declination',-21,'Gravity',[]);
names = fieldnames(options);
for i = 1:numel(names), o.(names{i}) = options.(names{i}); end
if isempty(o.Gravity), o.Gravity = imuLocalGravity(-22,850); end
timer = tic;
% 1. Accelerometer and gyro (T2, T3, T4).
report = runImuCalibration('simulate',struct('Simulation',struct('Sensor',Sensor,'Seed',o.Seed), ...
    'Verbose',false,'Plot',false));
cal = report.Calibration;
% 2. Magnetometer (T10) in the bench field.
inc = deg2rad(o.Inclination); dec = deg2rad(o.Declination);
fieldNED = o.FieldMagnitude*[cos(inc)*cos(dec); cos(inc)*sin(dec); sin(inc)];
stream = RandStream('mt19937ar','Seed',mod(o.Seed + 1000,2^32));
P = o.MagPositions;
n = round(o.MagDwell/Sensor.Mag.Ts);
magMean = zeros(3,P); magStd = zeros(3,P); accMean = zeros(3,P);
whiteOnly = struct('Noise',{{'White'}});
for p = 1:P
    Cbn = randomRotation(stream);                     % body -> NED
    whiteOnly.Seed = mod(o.Seed*1000 + p,2^32);       % generator seeds must be < 2^32
    yM = imuCalibrationSimulate(Sensor.Mag,(Cbn.'*fieldNED).*ones(1,n),whiteOnly);
    yA = imuCalibrationSimulate(Sensor.Acc,(o.Gravity*Cbn.'*[0;0;-1]).*ones(1,n),whiteOnly);
    magMean(:,p) = mean(yM,2); magStd(:,p) = std(yM,0,2); accMean(:,p) = mean(yA,2);
end
fUp = imuCalibrationApply(struct('Acc',cal.Acc),accMean);   % calibrated accelerometer
calMag = imuMagCalibrate(magMean,struct('FieldMagnitude',o.FieldMagnitude, ...
    'Up',fUp./sqrt(sum(fUp.^2,1)),'Sigma',magStd/sqrt(n)));
[C,description] = imuNavigationCalibration(cal,calMag,eye(3), ...
    sprintf('simulated bench calibration (seed %d)',o.Seed),report,'simulated');
info = struct('Report',report,'CalMag',calMag,'Seconds',toc(timer),'Description',description);
end

function C = randomRotation(stream)
% Uniformly distributed rotation matrix (random unit quaternion).
q = randn(stream,4,1); q = q/norm(q);
x = q(1); y = q(2); z = q(3); w = q(4);
C = [1-2*(y^2+z^2) 2*(x*y-z*w) 2*(x*z+y*w); ...
     2*(x*y+z*w) 1-2*(x^2+z^2) 2*(y*z-x*w); ...
     2*(x*z-y*w) 2*(y*z+x*w) 1-2*(x^2+y^2)];
end
