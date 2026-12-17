%% Sensor Parameters
% Deterministic sensor model for experimental rocket simulation / post-flight analysis.
%
% Datasheets used:
%   [1] Bosch Sensortec, "BMI088 Data Sheet", Rev. 1.9, 2024.
%       Used for gyroscope and accelerometer parameters. Table values were
%       checked against Rev. 1.3 (BST-BMI088-DS001-13), Tables 4 and 5.
%
%   [2] Analog Devices, "ADXL375: 3-Axis, +/-200 g Digital MEMS
%       Accelerometer Data Sheet".
%       No longer modeled: the BMI088 accelerometer flies (review item SEN-14).
%
%   [3] STMicroelectronics, "LIS3MDL: Digital Output Magnetic Sensor
%       Datasheet", 2023.
%       Used for magnetometer parameters.
%
%   [4] TE Connectivity / Measurement Specialties,
%       "MS5611-01BA03: Barometric Pressure Sensor, with Stainless Steel Cap".
%       Used for barometer parameters.
%
% Notes:
%   - No random parameters are used in this script. Monte Carlo disperses the
%     systematic errors around these values (rocketMonteCarloSample).
%   - Systematic errors come from SensorErrorProfile (below), with fixed signs.
%   - Geometry: OR = (I + N)*R (sensorBuildErrors), a symmetric
%     non-orthogonality N times an exact mounting rotation R. MisalignmentAngle
%     is the rotation angle |MountingRotation|.
%   - Brown and pink noise terms are arbitrary when not available from datasheets.
%   - Each IMU/baro block chain is: OR*u -> Delay -> u + SF.*u + (NL*u).^2 +
%     |Assymetry*u| -> + bias + Brown + white + pink (+ G*f for the gyro) ->
%     sample (Ts) -> quantize -> saturate. Truth is point-sampled at Ts: no
%     internal sensor rate, anti-alias filter or decimation is modeled (SEN-16).
%   - Latency: DelayTime is in seconds; Delay is the derived Delay-block
%     length in samples. Sensor.GPS.Delay is in seconds (receiver queue).
%   - For a higher-fidelity model, replace the deterministic values with
%     calibration and Allan-variance results from real sensor logs.

%% Constants
if ~exist('g0','var')
    g0 = 9.80665;    % [m/s^2] standard gravity
end

gauss_to_T = 1e-4;   % [T/gauss]

%% Error profile and scenario selectors
% SensorErrorProfile chooses the deterministic systematic errors (biases,
% scale factors, non-orthogonality, mounting rotations, magnetometer iron):
%   'stressed'   (default) uncalibrated, datasheet-level values with fixed
%                signs; documented assumptions where a datasheet is silent.
%   'calibrated' placeholder residuals after a multi-position IMU calibration
%                and a magnetometer ellipsoid fit; replace them with real
%                calibration results (review item VAL-01).
% SensorScenario chooses optional sensor event scenarios:
%   'nominal'             (default) no extra events.
%   'gnss-dynamics-limit' enforces the GNSS receiver's operational limits
%                         (4 g, 500 m/s, 80 km): fixes are invalid while exceeded.
% Like RocketParameterSet, both are read from the calling workspace when they
% exist, so clear them to return to the defaults. The active values are
% stored in Sensor.ErrorProfile and Sensor.Scenario and printed.
if exist('SensorErrorProfile','var')
    Sensor.ErrorProfile = char(SensorErrorProfile);
else
    Sensor.ErrorProfile = 'stressed';
end
if exist('SensorScenario','var')
    Sensor.Scenario = char(SensorScenario);
else
    Sensor.Scenario = 'nominal';
end
assert(any(strcmp(Sensor.ErrorProfile,{'stressed','calibrated'})), ...
    'SensorSettings:ErrorProfile', ...
    'SensorErrorProfile must be ''stressed'' or ''calibrated''.');
assert(any(strcmp(Sensor.Scenario,{'nominal','gnss-dynamics-limit'})), ...
    'SensorSettings:Scenario', ...
    'SensorScenario must be ''nominal'' or ''gnss-dynamics-limit''.');
fprintf('Sensor settings: error profile ''%s'', scenario ''%s''.\n', ...
    Sensor.ErrorProfile,Sensor.Scenario);
sensorCalibrated = strcmp(Sensor.ErrorProfile,'calibrated');

%% General
Sensor.Ts = 1/50;    % [s] 50 Hz common sensor sampling frequency
% Fixed, distinct seeds make every sensor/axis/noise stream reproducible.
% Brown.Variance is the variance of one bias increment: Sigma^2 * Ts.
% Brown increments are accumulated once per sample, with no extra Ts factor.
sec_per_hour = 3600;
sec_per_year = 365.25*24*3600;

%% Deterministic error configuration
% Fixed sign and direction patterns of the deterministic profiles.
sgn3 = [1; -1; 0.5];        % per-axis pattern for biases and scale factors
sgnNonOrth = [1; -1; 1];    % signs of the [xy; xz; yz] non-orthogonality terms
unitAxis = @(v) v/norm(v);
% The gyroscope and accelerometer share the BMI088 package, so they share the
% board mounting rotation; each triad adds its own package rotation.
if sensorCalibrated
    Sensor.ImuBoardRotation = zeros(3,1);   % [rad] common part removed by calibration
else
    % Assumption: 1 deg board/airframe mounting error (no drawing tolerance yet).
    Sensor.ImuBoardRotation = deg2rad(1.0)*unitAxis([1; -1; 0.5]);   % [rad]
end

%% Sensor temperature (review item SEN-21)
% Temperature-dependent errors of the gyroscope, accelerometer and barometer.
% Off by default since 2026-12-14 (review-issues.md decision 38; on from
% 2026-12-11, decision 34); Enabled = 1 switches them on with the profile
% below. The
% block Sensors/Sensor_temperature computes the die temperature minus the
% calibration temperature,
%   dT(t) = OffsetK + WarmupK*(1 - exp(-(t - PowerOnTime)/WarmupTauS))
%           + FlightKPerKm*h/1000,
% with the warm-up term only after power-on and h the truth height above the
% launch site (LLA0(3)), clipped at 0. Each sensor adds BiasPerK*dT and
% ScaleFactorPerK.*dT times its (aligned) input; the coefficients are in the
% sensor sections below. The temperature profile is an assumption: there is
% no avionics-bay temperature data yet. The 2026-12-10 study (review-issues.md,
% SEN-21) used offsets of +10/+25/-15 K, a 10 K warm-up with time constants
% of 120-600 s, and -3 to -10 K at apogee (about -0.9 to -2.9 K/km for the
% 3.5 km IREC apogee). The 'calibrated' profile's 2 mg accelerometer bias
% already stands for about 10 K of drift after calibration.
% Default profile (an assumption until the bay temperature is logged): the
% IMU is calibrated in a lab at about 25 degC and flown from a sunny IREC
% pad in June, so the die starts 10 K above the calibration temperature at
% power-on (20 K from 2026-12-11; 10 K since 2026-12-13, review-issues.md
% SEN-21), warms 5 K more after power-on and cools 1 K per km in flight
% (-3.5 K at the IREC apogee). Monte Carlo spreads the offset by
% u.SensorThermalOffsetK and draws the coefficient signs.
Sensor.Thermal.Enabled = 0;                   % 1 = add the temperature errors, 0 = off (default)
Sensor.Thermal.OffsetK = 10;                  % [K] die minus calibration temperature at power-on
Sensor.Thermal.WarmupK = 5;                   % [K] self-heating rise after power-on
Sensor.Thermal.WarmupTauS = 300;              % [s] self-heating time constant
Sensor.Thermal.PowerOnBeforeIgnitionS = 600;  % [s] avionics power-on before ignition
% Model time of power-on; rocketPlantMain.m sets it from Rocket.IgnitionTime.
Sensor.Thermal.PowerOnTime = -Sensor.Thermal.PowerOnBeforeIgnitionS;   % [s]
Sensor.Thermal.FlightKPerKm = -1;             % [K/km] die change per km above the site (cooling < 0)
Sensor.Thermal.CalibrationTempC = 25;         % [degC] calibration temperature; the die is at this + dT
% Per-axis signs of the temperature coefficients (the data sheet gives
% typical magnitudes, no signs); Monte Carlo draws them (u.SensorThermalOffsetK).
sgnThermal = [1; -1; 1];

%% Finite-band colored-noise normalization
% Pink.Sigma specifies the requested steady-state OUTPUT RMS, in sensor units.
% Pink.Variance is the driving WHITE sample variance for the existing IIR
% blocks in Navigation.slx and NavigationRocketPlant.slx. Their common transfer
% function approximates a 1/f power spectrum over about 0.5--20 Hz at 50 Hz;
% it is flat at very low frequency, not a measured bias-instability spectrum.
% For unit-variance white input, output variance is sum(h.^2), approximately
% 2.275809721574655. Divide the driving variance by that gain so the filter's
% requested RMS is preserved. A 4096-sample impulse makes the remaining tail
% negligible for these stable poles. Update these coefficients together with
% the four model filters if their shape changes. Physical corners scale with
% sample frequency; zero-state filters retain their normal startup transient.
pinkFilterNumerator = [1 -1.894 0.9586 -0.06213];
pinkFilterDenominator = [1 -2.479 1.985 -0.5056];
pinkFilterImpulse = filter(pinkFilterNumerator,pinkFilterDenominator, ...
    [1; zeros(4095,1)]);
pinkFilterVarianceGain = sum(pinkFilterImpulse.^2);
clear pinkFilterImpulse;

%% Gyroscope
% Datasheet: Bosch Sensortec BMI088 [1], gyroscope (Rev. 1.3 Table 5).
%   - Full-scale range +/-2000 deg/s, 16-bit, 16.384 LSB/(deg/s)
%   - Noise density 0.014 deg/s/sqrt(Hz)
%   - Zero-rate offset +/-1 deg/s, TCO +/-0.015 deg/s/K
%   - Sensitivity tolerance +/-1 %, cross-axis sensitivity +/-1 %
%   - Nonlinearity +/-0.05 %FS (best-fit straight line)
%   - g-sensitivity 0.1 deg/s/g (max)
%   - No bias-stability or rate-random-walk figure is given.

Sensor.Gyro.Ts = Sensor.Ts;

% Stochastic noise
% Rate random walk: no datasheet figure. Interim assumption 3e-6 rad/s/sqrt(s)
% (about 37 deg/h/sqrt(h)) until an Allan-variance fit exists (VAL-01).
% MEKF.sigma_bg in mekfSettings.m is set to the same value.
Sensor.Gyro.Noise.Brown.Mean = zeros(3,1);
Sensor.Gyro.Noise.Brown.Sigma = 3e-6*ones(3,1);  % [rad/s/sqrt(s)]
Sensor.Gyro.Noise.Brown.Variance = (Sensor.Gyro.Noise.Brown.Sigma).^2 * Sensor.Gyro.Ts;
Sensor.Gyro.Noise.Brown.Seed = [1101;1102;1103];

Sensor.Gyro.Noise.White.Mean = zeros(3,1);
Sensor.Gyro.Noise.White.PSD = deg2rad(0.014);    % [rad/s/sqrt(Hz)]
Sensor.Gyro.Noise.White.Variance = (Sensor.Gyro.Noise.White.PSD)^2 * 1/(2*Sensor.Gyro.Ts);
Sensor.Gyro.Noise.White.Seed = [1201;1202;1203];

Sensor.Gyro.Noise.Pink.Mean = zeros(3,1);
Sensor.Gyro.Noise.Pink.Sigma = deg2rad(2/3600)*ones(3,1);     % [rad/s], 2 deg/h
Sensor.Gyro.Noise.Pink.Variance = Sensor.Gyro.Noise.Pink.Sigma.^2 / pinkFilterVarianceGain;
Sensor.Gyro.Noise.Pink.Seed = [1301;1302;1303];

% Systematic errors (SensorErrorProfile)
if sensorCalibrated
    Sensor.Gyro.Error.Bias = deg2rad(0.1)*sgn3;              % [rad/s] residual
    Sensor.Gyro.Error.ScaleFactor = 0.1/100*sgn3;            % [-] placeholder
    Sensor.Gyro.Error.NonOrthogonality = 0.1/100*sgnNonOrth; % [-] placeholder
    Sensor.Gyro.Error.PackageRotation = ...
        deg2rad(0.2)*unitAxis([1; 1; -0.5]);                 % [rad] placeholder
else
    % The +/-1 deg/s datasheet offset is estimated on the pad by Navigation;
    % the stressed value stays at the previous 0.1 deg/s.
    Sensor.Gyro.Error.Bias = deg2rad(0.1)*sgn3;              % [rad/s]
    Sensor.Gyro.Error.ScaleFactor = 1/100*sgn3;              % [-] +/-1 % tolerance
    Sensor.Gyro.Error.NonOrthogonality = 1/100*sgnNonOrth;   % [-] +/-1 % cross-axis
    Sensor.Gyro.Error.PackageRotation = zeros(3,1);          % [rad] not specified
end
Sensor.Gyro.Error.MountingRotation = ...
    Sensor.ImuBoardRotation + Sensor.Gyro.Error.PackageRotation;   % [rad]
% g-sensitivity: false rate G*f from the specific force f [m/s^2] at the
% IMU. Each row has the datasheet maximum 0.1 deg/s/g. A 1 g calibration does
% not remove it, so both profiles keep it.
Sensor.Gyro.Error.GSensitivity = deg2rad(0.1)/g0/sqrt(3)* ...
    [1 -1 1; 1 1 -1; -1 1 1];                                % [rad/s per m/s^2]
Sensor.Gyro = sensorBuildErrors(Sensor.Gyro);  % Bias, ScaleFactor, OR, GSensitivity
Sensor.Gyro.DelayTime = 0;               % [s] output latency
Sensor.Gyro.Delay = round(Sensor.Gyro.DelayTime/Sensor.Gyro.Ts); % [samples]
Sensor.Gyro.NonLinearity = 0.05/100;     % 0.05% FS, best-fit straight line
Sensor.Gyro.Assymetry = 0;
% Temperature coefficients (review item SEN-21; used only with
% Sensor.Thermal.Enabled): BMI088 data sheet rev. 1.9, Table 5, zero-rate
% offset change +/-0.015 deg/s per K and sensitivity change +/-0.03 %/K
% (-40 to +85 degC, typical values; no maximum is given). A calibration
% removes them only if it models temperature (test T6, imuThermalFit).
Sensor.Gyro.Thermal.BiasPerK = deg2rad(0.015)*sgnThermal;    % [rad/s/K]
Sensor.Gyro.Thermal.ScaleFactorPerK = 0.03/100*sgnThermal;   % [1/K]

% Saturation
Sensor.Gyro.UpperLim = deg2rad(2000);    % [rad/s]
Sensor.Gyro.LowerLim = -deg2rad(2000);   % [rad/s]

% Nonlinearity: the block adds (NLScaleFactor*u).^2 on each axis. This gain
% makes that NonLinearity*u.^2/FS: zero at rest and NonLinearity*FS at full
% scale (a one-sided quadratic bow with a fixed worst-case sign).
Sensor.Gyro.NLScaleFactor = ...
    sqrt(Sensor.Gyro.NonLinearity/Sensor.Gyro.UpperLim); % [1/sqrt(rad/s)]

% Sensitivity / quantization
Sensor.Gyro.ADC_Bits = 16;
Sensor.Gyro.Sensitivity = 16.384/deg2rad(1);      % [LSB/(rad/s)]
Sensor.Gyro.Quant = 1/Sensor.Gyro.Sensitivity;    % [rad/s/LSB]

%% Accelerometer
% Datasheet: Bosch Sensortec BMI088 [1], accelerometer (Rev. 1.3 Table 4).
%   - Range +/-24 g, 16-bit, 1365 LSB/g
%   - Noise density 160 ug/sqrt(Hz) (X, Y) and 190 ug/sqrt(Hz) (Z), at +/-3 g
%   - Zero-g offset 20 mg (typ), TCO < 0.2 mg/K
%   - Nonlinearity 0.5 %FS (best-fit straight line, specified at +/-3 g)
%   - Cross-axis sensitivity 0.5 %, alignment error 0.5 deg to the package
%   - No sensitivity-tolerance figure is given.
% The IREC peak specific force is about 19 g, so +/-24 g leaves about 25 %
% margin; parachute-opening and landing shocks can clip (review item SEN-27).

Sensor.Acc.Ts = Sensor.Ts;

% Stochastic noise
% Brown: arbitrary 5 mg/sqrt(h); MEKF.sigma_ba is matched to it.
Sensor.Acc.Noise.Brown.Mean = zeros(3,1);
Sensor.Acc.Noise.Brown.Sigma = ...
    (5e-3*g0/sqrt(sec_per_hour))*ones(3,1);        % [m/s^2/sqrt(s)], 5 mg/sqrt(h)
Sensor.Acc.Noise.Brown.Variance = ...
    (Sensor.Acc.Noise.Brown.Sigma).^2 * Sensor.Acc.Ts;
Sensor.Acc.Noise.Brown.Seed = [2101;2102;2103];

Sensor.Acc.Noise.White.Mean = zeros(3,1);
Sensor.Acc.Noise.White.PSD = [160; 160; 190]*1e-6*g0;   % [m/s^2/sqrt(Hz)]
Sensor.Acc.Noise.White.Variance = ...
    (Sensor.Acc.Noise.White.PSD).^2 * 1/(2*Sensor.Acc.Ts);
Sensor.Acc.Noise.White.Seed = [2201;2202;2203];

% Pink: no datasheet figure. 0.1 mg is an assumption sized for this part (the
% previous 10 mg suited the ADXL375); replace it with an Allan fit (VAL-01).
Sensor.Acc.Noise.Pink.Mean = zeros(3,1);
Sensor.Acc.Noise.Pink.Sigma = ...
    0.1e-3*g0*ones(3,1);  % [m/s^2], 0.1 mg
Sensor.Acc.Noise.Pink.Variance = ...
    Sensor.Acc.Noise.Pink.Sigma.^2 / pinkFilterVarianceGain;
Sensor.Acc.Noise.Pink.Seed = [2301;2302;2303];

% Systematic errors (SensorErrorProfile)
if sensorCalibrated
    % 2 mg: the TCO (< 0.2 mg/K) over about 10 K after calibration.
    Sensor.Acc.Error.Bias = 2e-3*g0*sgn3;                    % [m/s^2]
    Sensor.Acc.Error.ScaleFactor = 0.3/100*sgn3;             % [-] placeholder
    Sensor.Acc.Error.NonOrthogonality = 0.1/100*sgnNonOrth;  % [-] placeholder
    Sensor.Acc.Error.PackageRotation = ...
        deg2rad(0.2)*unitAxis([0.5; 1; -1]);                 % [rad] placeholder
else
    Sensor.Acc.Error.Bias = 20e-3*g0*sgn3;                   % [m/s^2] 20 mg offset
    % Assumption: the datasheet gives no tolerance; 1 % as for the gyroscope.
    Sensor.Acc.Error.ScaleFactor = 1/100*sgn3;               % [-]
    Sensor.Acc.Error.NonOrthogonality = 0.5/100*sgnNonOrth;  % [-] 0.5 % cross-axis
    Sensor.Acc.Error.PackageRotation = ...
        deg2rad(0.5)*unitAxis([0.5; 1; -1]);                 % [rad] 0.5 deg alignment
end
Sensor.Acc.Error.MountingRotation = ...
    Sensor.ImuBoardRotation + Sensor.Acc.Error.PackageRotation;    % [rad]
Sensor.Acc = sensorBuildErrors(Sensor.Acc);   % Bias, ScaleFactor, OR
Sensor.Acc.DelayTime = 0;            % [s] output latency
Sensor.Acc.Delay = round(Sensor.Acc.DelayTime/Sensor.Acc.Ts); % [samples]
Sensor.Acc.NonLinearity = 0.5/100;   % 0.5% FS, best-fit straight line
Sensor.Acc.Assymetry = 0;
% Temperature coefficients (review item SEN-21; used only with
% Sensor.Thermal.Enabled): BMI088 data sheet rev. 1.9, Table 4, zero-g
% offset temperature drift < 0.2 mg/K and sensitivity temperature drift
% 0.002 %/K (typical values).
Sensor.Acc.Thermal.BiasPerK = 0.2e-3*g0*sgnThermal;          % [m/s^2/K]
Sensor.Acc.Thermal.ScaleFactorPerK = 0.002/100*sgnThermal;   % [1/K]

% Saturation
Sensor.Acc.UpperLim = 24*g0;         % [m/s^2]
Sensor.Acc.LowerLim = -24*g0;        % [m/s^2]

% Nonlinearity gain, same convention as the gyroscope.
Sensor.Acc.NLScaleFactor = ...
    sqrt(Sensor.Acc.NonLinearity/Sensor.Acc.UpperLim);   % [1/sqrt(m/s^2)]

% Sensitivity / quantization
Sensor.Acc.ADC_Bits = 16;
Sensor.Acc.Sensitivity = 1365/g0;             % [LSB/(m/s^2)]
Sensor.Acc.Quant = 1/Sensor.Acc.Sensitivity;  % [m/s^2/LSB]

%% Magnetometer
% Datasheet used:
%   STMicroelectronics LIS3MDL Data Sheet.
%
% Selected configuration:
%   - Full-scale range: +/- 16 gauss
%   - Digital output: 16-bit
%   - Sensitivity: 1711 LSB/gauss
%   - RMS noise: approximately 3.2 mgauss for X/Y and 4.1 mgauss for Z
%   - Nonlinearity: approximately +/- 0.12% FS

Sensor.Mag.Ts = Sensor.Ts;

% Stochastic noise
Sensor.Mag.Noise.Brown.Mean = zeros(3,1);
Sensor.Mag.Noise.Brown.Sigma = ...
    (50e-9/sqrt(sec_per_hour))*ones(3,1);          % [T/sqrt(s)], 50 nT/sqrt(h)
Sensor.Mag.Noise.Brown.Variance = ...
    (Sensor.Mag.Noise.Brown.Sigma).^2 * Sensor.Mag.Ts;
Sensor.Mag.Noise.Brown.Seed = [3101;3102;3103];

% White noise is a fixed RMS per sample, as the datasheet specifies it for a
% configured ODR/mode. It is not rescaled with Ts: if Sensor.Mag.Ts changes,
% set Sigma to the datasheet RMS of the matching sensor configuration.
Sensor.Mag.Noise.White.Mean = zeros(3,1);
Sensor.Mag.Noise.White.Sigma = [3.2; 3.2; 4.1]*1e-3*gauss_to_T;   % [T RMS]
Sensor.Mag.Noise.White.Variance = (Sensor.Mag.Noise.White.Sigma).^2;
Sensor.Mag.Noise.White.Seed = [3201;3202;3203];

Sensor.Mag.Noise.Pink.Mean = zeros(3,1);
Sensor.Mag.Noise.Pink.Sigma = ...
    100e-9*ones(3,1);                             % [T], 100 nT
Sensor.Mag.Noise.Pink.Variance = ...
    Sensor.Mag.Noise.Pink.Sigma.^2 / pinkFilterVarianceGain;
Sensor.Mag.Noise.Pink.Seed = [3301;3302;3303];

% Systematic errors (SensorErrorProfile). Hard iron (a constant field offset)
% enters as Bias; soft iron as the per-axis ScaleFactor plus the symmetric
% NonOrthogonality coupling; the chip mounting as MountingRotation. These are
% installation-specific assumptions, not datasheet values: replace them with the
% result of calibration test T10 on the installed avionics (imuMagCalibrate:
% ellipsoid fit plus alignment to the accelerometer frame; review items SEN-22,
% NAV-07). Each 1 uT of uncompensated hard iron is about 2.4 deg of heading at
% the IREC site.
if sensorCalibrated
    Sensor.Mag.Error.Bias = 0.2e-6*sgn3;                     % [T] residual
    Sensor.Mag.Error.ScaleFactor = 0.2/100*sgn3;             % [-] residual
    Sensor.Mag.Error.NonOrthogonality = 0.2/100*sgnNonOrth;  % [-] residual
    Sensor.Mag.Error.PackageRotation = ...
        deg2rad(0.2)*unitAxis([-1; 0.5; 1]);                 % [rad] residual
else
    Sensor.Mag.Error.Bias = 1e-6*sgn3;                       % [T] 0.01 gauss, as before
    Sensor.Mag.Error.ScaleFactor = 1/100*sgn3;               % [-] soft iron
    Sensor.Mag.Error.NonOrthogonality = 1/100*sgnNonOrth;    % [-] soft iron
    Sensor.Mag.Error.PackageRotation = ...
        deg2rad(2.0)*unitAxis([-1; 0.5; 1]);                 % [rad] chip mounting
end
% Separate chip: no shared IMU board rotation.
Sensor.Mag.Error.MountingRotation = Sensor.Mag.Error.PackageRotation;   % [rad]
Sensor.Mag = sensorBuildErrors(Sensor.Mag);   % Bias, ScaleFactor, OR
Sensor.Mag.DelayTime = 0;                % [s] output latency
Sensor.Mag.Delay = round(Sensor.Mag.DelayTime/Sensor.Mag.Ts); % [samples]
Sensor.Mag.NonLinearity = 0.12/100;      % 0.12% FS nonlinearity
Sensor.Mag.Assymetry = 0;

% Saturation
Sensor.Mag.UpperLim = 16*gauss_to_T;     % [T]
Sensor.Mag.LowerLim = -16*gauss_to_T;    % [T]

% Nonlinearity gain, same convention as the gyroscope.
Sensor.Mag.NLScaleFactor = ...
    sqrt(Sensor.Mag.NonLinearity/Sensor.Mag.UpperLim);   % [1/sqrt(T)]

% Sensitivity / quantization
Sensor.Mag.ADC_Bits = 16;
Sensor.Mag.Sensitivity = 1711/gauss_to_T;     % [LSB/T]
Sensor.Mag.Quant = 1/Sensor.Mag.Sensitivity;  % [T/LSB]
clear sensorCalibrated unitAxis sgnThermal

%% Barometer
% Datasheet used:
%   TE Connectivity / Measurement Specialties MS5611-01BA03 Data Sheet.
%
% Selected configuration:
%   - Pressure range: 10 to 1200 mbar
%   - Digital pressure output: 24-bit ADC
%   - Pressure resolution (RMS) at OSR = 4096: approximately 0.012 mbar
%   - Compensated pressure output step: 0.01 mbar (1 Pa)
%   - Typical use: altimeters and variometers

Sensor.Baro.Ts = Sensor.Ts;

% Stochastic noise
Sensor.Baro.Noise.Brown.Mean = 0;
Sensor.Baro.Noise.Brown.Sigma = ...
    100/sqrt(sec_per_year);                       % [Pa/sqrt(s)]

Sensor.Baro.Noise.Brown.Variance = ...
    Sensor.Baro.Noise.Brown.Sigma^2 * Sensor.Baro.Ts;
Sensor.Baro.Noise.Brown.Seed = 4101;

% Fixed RMS per sample, as specified for the configured OSR; not rescaled
% with Ts (set Sigma for the OSR that matches a new Sensor.Baro.Ts).
Sensor.Baro.Noise.White.Mean = 0;
Sensor.Baro.Noise.White.Sigma = 1.2;      % [Pa RMS] = 0.012 mbar
Sensor.Baro.Noise.White.Variance = Sensor.Baro.Noise.White.Sigma^2;
Sensor.Baro.Noise.White.Seed = 4201;

Sensor.Baro.Noise.Pink.Mean = 0;
Sensor.Baro.Noise.Pink.Sigma = 5;                 % [Pa]
Sensor.Baro.Noise.Pink.Variance = ...
    Sensor.Baro.Noise.Pink.Sigma^2 / pinkFilterVarianceGain;
Sensor.Baro.Noise.Pink.Seed = 4301;

% Systematic errors
% With one-point calibration, a representative fixed bias of +50 Pa is assumed.
% For the opposite deterministic case, change this value to -50.
Sensor.Baro.Bias = 50;          % [Pa]
% The barometer chain has no Delay block, so DelayTime must stay 0 until a
% conversion/pneumatic delay is modeled (review items SEN-06, SEN-19).
Sensor.Baro.DelayTime = 0;      % [s]
Sensor.Baro.Delay = 0;          % [samples], not read by the model
Sensor.Baro.ScaleFactor = 0;
Sensor.Baro.NonLinearity = 0;   % fraction of FS
Sensor.Baro.Assymetry = 0;
% Temperature errors (review item SEN-21; used only with
% Sensor.Thermal.Enabled). The data sheet gives an error band, +/-2.5 mbar
% over -20 to +85 degC and 450 to 1100 mbar with autozero at one pressure
% point, not a coefficient; spreading it linearly over those 105 K gives
% 2.4 Pa/K (an assumption). OmitSecondOrder = 1 models flight firmware that
% skips the second-order temperature compensation below 20 degC (data sheet
% Figure 3); the die is then at Sensor.Thermal.CalibrationTempC + dT.
Sensor.Baro.Thermal.PressurePerK = 250/105;   % [Pa/K]
Sensor.Baro.Thermal.OmitSecondOrder = 0;      % 0/1

% Saturation
Sensor.Baro.UpperLim = 120000;  % [Pa] = 1200 mbar
Sensor.Baro.LowerLim = 1000;    % [Pa] = 10 mbar

% Nonlinearity gain, same convention as the gyroscope.
Sensor.Baro.NLScaleFactor = ...
    sqrt(Sensor.Baro.NonLinearity/Sensor.Baro.UpperLim);  % [1/sqrt(Pa)]

% Sensitivity / quantization
% The compensated MS5611 pressure P is an integer number of 0.01 mbar, so the
% output step is 1 Pa. The 24-bit raw ADC word is compensated on the MCU and
% is not what Navigation receives.
Sensor.Baro.ADC_Bits = 24;      % raw ADC word length (informative)
Sensor.Baro.Quant = 1;          % [Pa/LSB] compensated output resolution

%% Latency consistency
for sensorSettingsName = {'Gyro','Acc','Mag'}
    sensorSettingsEntry = Sensor.(sensorSettingsName{1});
    assert(sensorSettingsEntry.Delay >= 0 && ...
        abs(sensorSettingsEntry.Delay*sensorSettingsEntry.Ts - ...
        sensorSettingsEntry.DelayTime) < 1e-12, 'SensorSettings:DelayTime', ...
        '%s.DelayTime must be a nonnegative whole number of samples.', ...
        sensorSettingsName{1});
end
assert(Sensor.Baro.DelayTime == 0, 'SensorSettings:BaroDelay', ...
    'The barometer chain has no Delay block; Sensor.Baro.DelayTime must be 0.');
clear sensorSettingsName sensorSettingsEntry


%% GPS / GNSS
% Datasheet used:
%   u-blox, "MAX-M10S Data Sheet", UBX-20035208, Rev. R08.
%
% Selected configuration:
%   - GNSS receiver: u-blox MAX-M10S
%   - Constellation mode assumed: GPS + Galileo
%   - Navigation update rate: 10 Hz
%   - Position accuracy: 1.5 m CEP
%   - Velocity accuracy: 0.05 m/s
%   - Operational dynamics limit: <= 4 g
%   - Operational altitude limit: 80000 m
%   - Operational velocity limit: 500 m/s
%
% Notes:
%   - The active GNSS model is position-only: [latitude_deg; longitude_deg;
%     ellipsoid_height_m], with fresh/valid/time/metric-error metadata.
%   - Error processes use local NED metres before conversion to LLA.
%   - Velocity settings below are legacy parameters; no GNSS velocity is
%     produced or supplied to Navigation.
%   - The vertical position accuracy is not explicitly specified in the
%     datasheet, so it is conservatively assumed as 2 times the horizontal
%     1-sigma value.
%   - No random bias or random alignment term is used.

Sensor.GPS.Ts = 1/10;     % [s] 10 Hz GNSS update rate

%% GPS stochastic noise

% Datasheet position accuracy is given as CEP.
% For an isotropic 2D Gaussian horizontal error:
%   CEP50 = sigma_xy * sqrt(2*log(2))
% therefore:
%   sigma_xy = CEP50 / sqrt(2*log(2))
Sensor.GPS.PositionAccuracyCEP = 1.5;   % [m]

sigma_xy_gps = Sensor.GPS.PositionAccuracyCEP / sqrt(2*log(2));
sigma_z_gps  = 2*sigma_xy_gps;          % conservative vertical assumption


% Brown noise is usually not used for baseline GNSS position/velocity.
Sensor.GPS.Noise.Brown.Position.Sigma = zeros(3,1);
Sensor.GPS.Noise.Brown.Position.Variance = zeros(3,1);

Sensor.GPS.Noise.Brown.Velocity.Sigma = zeros(3,1);
Sensor.GPS.Noise.Brown.Velocity.Variance = zeros(3,1);

Sensor.GPS.Noise.White.Position.Mean = zeros(3,1);
Sensor.GPS.Noise.White.Position.Sigma = [ ...
    sigma_xy_gps; ...
    sigma_xy_gps; ...
    sigma_z_gps  ];                     % [m]

Sensor.GPS.Noise.White.Position.Variance = ...
    Sensor.GPS.Noise.White.Position.Sigma.^2;

% Velocity accuracy from datasheet.
Sensor.GPS.Noise.White.Velocity.Mean = zeros(3,1);
Sensor.GPS.Noise.White.Velocity.Sigma = 0.05*[1;1;1];   % [m/s]
Sensor.GPS.Noise.White.Velocity.Variance = ...
    Sensor.GPS.Noise.White.Velocity.Sigma.^2;

Sensor.GPS.Noise.Pink.Position.Mean = zeros(3,1);
Sensor.GPS.Noise.Pink.Position.Variance = zeros(3,1);

Sensor.GPS.Noise.Pink.Velocity.Mean = zeros(3,1);
Sensor.GPS.Noise.Pink.Velocity.Variance = zeros(3,1);

% Systematic Errors
% No deterministic bias is introduced by default.
% The position accuracy already represents the dominant GNSS error source.
Sensor.GPS.Position.Bias = zeros(3,1);    % [m]
Sensor.GPS.Velocity.Bias = zeros(3,1);    % [m/s]

% Receiver latency depends on configuration and communication interface.
% It is set to zero here and should be handled by timestamping in the
% navigation architecture.
Sensor.GPS.Delay = 0;                     % [s]

% Scale-factor and nonlinearity are not modeled for GNSS position/velocity.
Sensor.GPS.ScaleFactor = 0;
Sensor.GPS.NLScaleFactor = 0;
Sensor.GPS.Assymetry = 0;

% Operational limits
Sensor.GPS.MaxAcceleration = 4*g0;        % [m/s^2]
Sensor.GPS.MaxAltitude = 80000;           % [m]
Sensor.GPS.MaxVelocity = 500;             % [m/s]

% Saturation / validity limits
% These are used as validity gates, not as hard physical sensor saturation.
Sensor.GPS.Position.UpperLim = [ inf;  inf;  inf];
Sensor.GPS.Position.LowerLim = [-inf; -inf; -inf];

Sensor.GPS.Velocity.UpperLim = Sensor.GPS.MaxVelocity*[1;1;1];
Sensor.GPS.Velocity.LowerLim = -Sensor.GPS.MaxVelocity*[1;1;1];

% Quantization
% GNSS quantization is usually much smaller than the positioning error
% when using binary receiver messages. It is neglected in this preliminary
% simulation model.
Sensor.GPS.Position.Quant = zeros(3,1);   % [m]
Sensor.GPS.Velocity.Quant = zeros(3,1);   % [m/s]

% Measurement covariance
% Measurement vector convention:
%   z_GPS = [p_N; p_E; p_D; v_N; v_E; v_D]
Sensor.GPS.R = diag([ ...
    Sensor.GPS.Noise.White.Position.Variance; ...
    Sensor.GPS.Noise.White.Velocity.Variance ...
]);

%% Active position-only GNSS receiver simulation
% GNSS outputs [latitude_deg; longitude_deg; ellipsoid_height_m], plus fix
% metadata. Velocity truth is only used to check the receiver envelope.
% MAX-M10S: 10 Hz GPS+Galileo, 1.5 m CEP under the datasheet static test.
% Correlation, multipath, latency and recovery below are explicit simulation
% assumptions, not additional datasheet specifications or satellite synthesis.
% The white/slow variance split preserves the original open-sky CEP budget.
% Acquisition period Sensor.GPS.Ts is independent of the IMU Sensor.Ts.
% Receiver/transport ticks divide that period exactly. Output is buffered
% atomically for IMU-rate polling; faster GNSS uses the latest delivered fix.
Sensor.GPS.TransportSubsteps = 5;
Sensor.GPS.Noise.TotalSigma = [sigma_xy_gps; sigma_xy_gps; sigma_z_gps];
Sensor.GPS.Noise.White.Position.Sigma = [0.75; 0.75; 1.50]; % [m RMS]
Sensor.GPS.Noise.White.Position.Variance = ...
    Sensor.GPS.Noise.White.Position.Sigma.^2;
Sensor.GPS.Correlated.Sigma = sqrt(Sensor.GPS.Noise.TotalSigma.^2 - ...
    Sensor.GPS.Noise.White.Position.Sigma.^2); % [m RMS], stationary
Sensor.GPS.Correlated.Tau = 60; % [s], aggregate slow solution residuals
Sensor.GPS.Multipath.Sigma = [0.5; 0.5; 1.0]; % [m RMS] ground scenario
Sensor.GPS.Multipath.Tau = 5; % [s]
Sensor.GPS.Multipath.HeightScale = 50; % [m], exponential decay above pad
Sensor.GPS.Seed = [5101;5102;5103;5201;5202;5203;5301;5302;5303;5401];
Sensor.GPS.Position.QuantLLA = [1e-7;1e-7;1e-3]; % [deg; deg; m], UBX units
% Acquisition-aligned nominal replay; use 0.10 s for the latency stress case.
% The bounded kinematic compensation is not fixed-lag replay and performs
% poorly through high-jerk events with the former (ADXL375) stressed IMU.
Sensor.GPS.Delay = 0; % [s], configurable acquisition-to-delivery latency
Sensor.GPS.MaxAge = 0.30; % [s], bounded kinematic latency compensation
Sensor.GPS.StartupTime = 0; % [s], pre-acquired fix; cold/hot start configurable
Sensor.GPS.ReacquisitionTime = 1; % [s], conservative recovery scenario
Sensor.GPS.PacketLossProbability = 0; % Optional receiver/transport loss
Sensor.GPS.OutageWindows = [inf inf]; % Rows: [start_s end_s], disabled
Sensor.GPS.QualityWindows = [inf inf 1]; % Rows: [start_s end_s sigma_scale]
Sensor.GPS.OutlierWindows = [inf inf 0 0 0]; % [start end N E D] in s/m
% Operational limits (MaxAcceleration/MaxVelocity/MaxAltitude) invalidate the
% fix only in the 'gnss-dynamics-limit' scenario (review item SEN-05). The
% receiver checks kinematic acceleration from 10 Hz velocity differences.
Sensor.GPS.EnforceDynamicsLimits = strcmp(Sensor.Scenario,'gnss-dynamics-limit');
% RocketPy exports z using its documented sea-level elevation convention.
% Select false only for a source explicitly supplied as ellipsoid height.
Sensor.GPS.SourceAltitudeIsMSL = true;
Sensor.GPS.GeoidSeparation = NaN; % [m], configured after LLA0 is imported
% Innovation gate on the GNSS position update (review item NAV-24, review
% decision 2026-12-02): chi-square, 3 dof, 99.9 %. A rejected fix is not
% retried (no timeout or covariance reset). Scratch study, 10-run Monte Carlo
% per profile: no fix rejected in nominal flight (largest NIS 0.95) or in the
% 'gnss-dynamics-limit' scenario after the 3.5-3.7 s boost outage (largest NIS
% 4.2); fixes re-accepted after a 5 s coast outage. The inflated R (NAV-12)
% keeps a 30 m, 1 s jump below the gate (NIS 6-7). inf disables the gate; the
% former (ADXL375) stressed IMU made a finite gate lose GNSS after launch.
Sensor.GPS.Navigation.NISLimit = 16.27; % [-]
% Doppler velocity output (review item NAV-20, your decision 45). The receiver
% packet carries the NED velocity at the acquisition time and a reported speed
% sigma (sAcc); Navigation fuses it only with MEKF.gnss_vel_enabled. White
% noise per axis at twice the MAX-M10S static figure (0.05 m/s) for flight
% dynamics, from its own random stream (position errors are unchanged).
% LagTau is a first-order receiver lag applied at the acquisition epochs (its
% effective delay on a ramp is Ts*(1-a)/a, a = 1-exp(-Ts/LagTau)): 0 until the
% receiver's velocity delay is measured (procedure T12). The 2026-12-16 study
% showed that an unmodelled delay of a few hundredths of a second makes the
% velocity update worse than none.
Sensor.GPS.VelocityOutput.Enabled = 1;
Sensor.GPS.VelocityOutput.Sigma = 0.10*[1;1;1]; % [m/s] per NED axis
Sensor.GPS.VelocityOutput.ReportedSigma = 0.10; % [m/s] reported sAcc
Sensor.GPS.VelocityOutput.LagTau = 0; % [s]
Sensor.GPS.VelocityOutput.Bias = zeros(3,1); % [m/s] constant NED offset
Sensor.GPS.Navigation.LatencyAccelerationSigma = 10; % [m/s^2]
Sensor.GPS.Position.R = diag(Sensor.GPS.Noise.TotalSigma.^2);
GNSSConfig = Sensor.GPS; % Parameter of the GNSS and LLA conversion charts
