%% Sensor Parameters
% Deterministic sensor model for experimental rocket simulation / post-flight analysis.
%
% Datasheets used:
%   [1] Bosch Sensortec, "BMI088 Data Sheet", Rev. 1.9, 2024.
%       Used for gyroscope parameters.
%
%   [2] Analog Devices, "ADXL375: 3-Axis, +/-200 g Digital MEMS
%       Accelerometer Data Sheet".
%       Used for high-dynamic accelerometer parameters.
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
%   - No random parameters are used in this script.
%   - Biases are deterministic worst-case values with fixed signs.
%   - Misalignment matrices are deterministic first-order (small-angle)
%     approximations; MisalignmentAngle is the actual rotation they apply.
%   - Brown and pink noise terms are arbitrary when not available from datasheets.
%   - Each IMU/baro block chain is: OR*u -> Delay -> u + SF*u + (NL*u).^2 +
%     |Assymetry*u| -> + bias + Brown + white + pink -> sample (Ts) ->
%     quantize -> saturate. Truth is point-sampled at Ts: no internal sensor
%     rate, anti-alias filter or decimation is modeled (review item SEN-16).
%   - Latency: DelayTime is in seconds; Delay is the derived Delay-block
%     length in samples. Sensor.GPS.Delay is in seconds (receiver queue).
%   - For a higher-fidelity model, replace the deterministic values with
%     calibration and Allan-variance results from real sensor logs.

%% Constants
if ~exist('g0','var')
    g0 = 9.80665;    % [m/s^2] standard gravity
end

gauss_to_T = 1e-4;   % [T/gauss]

%% General
Sensor.Ts = 1/50;    % [s] 50 Hz common sensor sampling frequency
% Fixed, distinct seeds make every sensor/axis/noise stream reproducible.
% Brown.Variance is the variance of one bias increment: Sigma^2 * Ts.
% Brown increments are accumulated once per sample, with no extra Ts factor.
sec_per_hour = 3600;
sec_per_year = 365.25*24*3600;
%% Deterministic error configuration
% Fixed sign pattern deterministic bias assignment.
sgn3 = [1; -1; 0.5];

% Generic small-angle cross-axis pattern: E_cross = skew([-1; -1; -1]).
% OR = I + eps*E_cross is a first-order rotation by sqrt(3)*eps about
% -[1; 1; 1]/sqrt(3), with a scale distortion det(OR) - 1 = 3*eps^2.
E_cross = [ ...
     0   1  -1; ...
    -1   0   1; ...
     1  -1   0  ];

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
% Datasheet used:
%   Bosch Sensortec BMI088 Data Sheet, Rev. 1.9.
%
% Selected configuration:
%   - Full-scale range: +/- 2000 deg/s
%   - Digital resolution: 16-bit
%   - Noise density: 0.014 deg/s/sqrt(Hz)
%   - Zero-rate offset: approximately +/- 1 deg/s
%   - Sensitivity tolerance: approximately +/- 1%
%   - Sensitivity at +/-2000 deg/s: 16.384 LSB/(deg/s)

Sensor.Gyro.Ts = Sensor.Ts;

% Stochastic noise
Sensor.Gyro.Noise.Brown.Mean = zeros(3,1);
Sensor.Gyro.Noise.Brown.Sigma = 1e-3*ones(3,1);  % [rad/s/sqrt(s)]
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

% Systematic errors
Sensor.Gyro.Bias = deg2rad(0.1)*sgn3;    % fixed bias [rad/s]
Sensor.Gyro.DelayTime = 0;               % [s] output latency
Sensor.Gyro.Delay = round(Sensor.Gyro.DelayTime/Sensor.Gyro.Ts); % [samples]
Sensor.Gyro.ScaleFactor = 1.0/100;       % 1% scale-factor error
Sensor.Gyro.NonLinearity = 0.05/100;     % 0.05% FS, best-fit straight line
Sensor.Gyro.Assymetry = 0;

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

% Non-orthogonality / alignment error (see E_cross above)
eps_g = deg2rad(1.0);                             % [rad] per-axis coefficient
Sensor.Gyro.MisalignmentAngle = sqrt(3)*eps_g;    % [rad] actual rotation, 1.73 deg

Sensor.Gyro.OR = eye(3) + eps_g*E_cross;

%% Accelerometer
% Datasheet used:
%   Analog Devices ADXL375 Data Sheet.
%
% Selected configuration:
%   - Full-scale range: +/- 200 g
%   - Digital output: 16-bit two's complement
%   - Sensitivity: approximately 20.5 LSB/g
%   - Noise density: approximately 5 mg/sqrt(Hz)
%   - Zero-g offset: approximately +/- 400 mg
%   - Nonlinearity: approximately +/- 0.25% FS

Sensor.Acc.Ts = Sensor.Ts;

% Stochastic noise
Sensor.Acc.Noise.Brown.Mean = zeros(3,1);
Sensor.Acc.Noise.Brown.Sigma = ...
    (5e-3*g0/sqrt(sec_per_hour))*ones(3,1);        % [m/s^2/sqrt(s)], 5 mg/sqrt(h)
Sensor.Acc.Noise.Brown.Variance = ...
    (Sensor.Acc.Noise.Brown.Sigma).^2 * Sensor.Acc.Ts;
Sensor.Acc.Noise.Brown.Seed = [2101;2102;2103];

Sensor.Acc.Noise.White.Mean = zeros(3,1);
Sensor.Acc.Noise.White.PSD = 5e-3*g0;     % [m/s^2/sqrt(Hz)] 5 mg/sqrt(Hz)
Sensor.Acc.Noise.White.Variance = ...
    (Sensor.Acc.Noise.White.PSD)^2 * 1/(2*Sensor.Acc.Ts);
Sensor.Acc.Noise.White.Seed = [2201;2202;2203];

Sensor.Acc.Noise.Pink.Mean = zeros(3,1);
Sensor.Acc.Noise.Pink.Sigma = ...
    10e-3*g0*ones(3,1);   % [m/s^2], 10 mg
Sensor.Acc.Noise.Pink.Variance = ...
    Sensor.Acc.Noise.Pink.Sigma.^2 / pinkFilterVarianceGain;
Sensor.Acc.Noise.Pink.Seed = [2301;2302;2303];

% Systematic errors
Sensor.Acc.Bias = 0.001*sgn3;       % fixed bias [m/s^2], +/-400 mg
Sensor.Acc.DelayTime = 0;            % [s] output latency
Sensor.Acc.Delay = round(Sensor.Acc.DelayTime/Sensor.Acc.Ts); % [samples]
Sensor.Acc.ScaleFactor = 5/49;       % sensitivity spread approximation
Sensor.Acc.NonLinearity = 0.25/100;  % 0.25% FS nonlinearity
Sensor.Acc.Assymetry = 0;

% Saturation
Sensor.Acc.UpperLim = 200*g0;        % [m/s^2]
Sensor.Acc.LowerLim = -200*g0;       % [m/s^2]

% Nonlinearity gain, same convention as the gyroscope.
Sensor.Acc.NLScaleFactor = ...
    sqrt(Sensor.Acc.NonLinearity/Sensor.Acc.UpperLim);   % [1/sqrt(m/s^2)]

% Sensitivity / quantization
Sensor.Acc.ADC_Bits = 16;
Sensor.Acc.Sensitivity = 20.5/g0;             % [LSB/(m/s^2)]
Sensor.Acc.Quant = 1/Sensor.Acc.Sensitivity;  % [m/s^2/LSB]

% Non-orthogonality / alignment error (see E_cross above)
eps_a = deg2rad(2.5);                         % [rad] per-axis coefficient
Sensor.Acc.MisalignmentAngle = sqrt(3)*eps_a; % [rad] actual rotation, 4.33 deg

Sensor.Acc.OR = eye(3) + eps_a*E_cross;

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

% Systematic errors
Sensor.Mag.Bias = 0.01*gauss_to_T*sgn3;   % fixed bias [T], +/-0.01 gauss
Sensor.Mag.DelayTime = 0;                % [s] output latency
Sensor.Mag.Delay = round(Sensor.Mag.DelayTime/Sensor.Mag.Ts); % [samples]
Sensor.Mag.ScaleFactor = 0;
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

% Non-orthogonality / alignment error (see E_cross above)
eps_m = deg2rad(2.0);                         % [rad] per-axis coefficient
Sensor.Mag.MisalignmentAngle = sqrt(3)*eps_m; % [rad] actual rotation, 3.46 deg

Sensor.Mag.OR = eye(3) + eps_m*E_cross;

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
% poorly through high-jerk events with the current stressed IMU configuration.
Sensor.GPS.Delay = 0; % [s], configurable acquisition-to-delivery latency
Sensor.GPS.MaxAge = 0.30; % [s], bounded kinematic latency compensation
Sensor.GPS.StartupTime = 0; % [s], pre-acquired fix; cold/hot start configurable
Sensor.GPS.ReacquisitionTime = 1; % [s], conservative recovery scenario
Sensor.GPS.PacketLossProbability = 0; % Optional receiver/transport loss
Sensor.GPS.OutageWindows = [inf inf]; % Rows: [start_s end_s], disabled
Sensor.GPS.QualityWindows = [inf inf 1]; % Rows: [start_s end_s sigma_scale]
Sensor.GPS.OutlierWindows = [inf inf 0 0 0]; % [start end N E D] in s/m
Sensor.GPS.EnforceDynamicsLimits = false; % Conservative validity scenario
% RocketPy exports z using its documented sea-level elevation convention.
% Select false only for a source explicitly supplied as ellipsoid height.
Sensor.GPS.SourceAltitudeIsMSL = true;
Sensor.GPS.GeoidSeparation = NaN; % [m], configured after LLA0 is imported
% A finite innovation gate requires consistent IMU/filter covariance and a
% recovery policy. The current stressed IMU makes a strict nominal gate lose
% GNSS aiding after launch, so enable it explicitly in an outlier scenario.
Sensor.GPS.Navigation.NISLimit = inf; % Optional gate; e.g. 25 in stress tests
Sensor.GPS.Navigation.LatencyAccelerationSigma = 10; % [m/s^2]
Sensor.GPS.Position.R = diag(Sensor.GPS.Noise.TotalSigma.^2);
GNSSConfig = Sensor.GPS; % Parameter of the GNSS and LLA conversion charts
