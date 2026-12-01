%% Active MEKF settings
% Loaded by main.m and rocketPlantMain.m; MEKF is a chart Parameter.
% These values describe filter uncertainty, not sensor calibration constants.

% Continuous diffusion amplitudes: Qd = G*diag(sigma.^2)*G'*dt.
% Units are state units / sqrt(s), e.g. gyro rad/sqrt(s),
% accelerometer (m/s)/sqrt(s), gyro bias (rad/s)/sqrt(s).
% Sensor one-sided white PSD uses variance = density^2/(2*Ts),
% so its equivalent diffusion amplitude is density/sqrt(2).
% Conservative process uncertainty for the uncalibrated gain/alignment and
% colored-noise residuals; these margins are not identified sensor white PSDs.
MEKF.sigma_g  = 2.0e-1;
% sigma_a stays 1.0: with the thrust-scaled term (below) it no longer has to
% cover the boost, but lowering it to 0.3/0.1 made coast position overconfident
% (NEES/3 7.5 -> 12-18) because it currently also absorbs the correlated GNSS
% error fused as white (review item NAV-12). Revisit after NAV-12.
MEKF.sigma_a  = 1.0;
% Match the sensor gyro Brown diffusion (no extra Ts attenuation). Interim
% 3e-6 rad/s/sqrt(s) assumption in sensorSettings.m until Allan data exist.
MEKF.sigma_bg = 3.0e-6;
MEKF.sigma_ba = 8.2e-4;

MEKF.sigma_acc_tilt = 5.0e-2; % Normalized direction [-].
% Magnetic weight retained after bounded trials on the current spinning case.
% Correlated errors, the order-3 reference and first-order covariance
% propagation still limit statistical accuracy; see mekf-tuning-v2 evidence.
MEKF.sigma_mag      = 3.0e-2; % Normalized magnetic direction uncertainty [-] (vector mode).
% Magnetometer update (review item NAV-32). false (default): full-vector
% update with sigma_mag, which corrects heading and tilt. true: heading-only
% update, which cannot tilt the attitude but leaves tilt unreferenced after
% liftoff (the accelerometer no longer sees gravity): full flights diverged to
% 33-46 deg at apogee for sigma_mag_heading 0.03-0.10 rad, so it is not used.
MEKF.mag_heading_only   = false;
MEKF.sigma_mag_heading  = 3.0e-2; % Heading measurement noise [rad] (heading mode).
MEKF.mag_min_horizontal = 0.1;    % Minimum normalized horizontal field [-].

% Gyro g-sensitivity compensation (review item NAV-30). When true, the MEKF
% subtracts gyro_gsens_matrix*(acc_b - ba) from the measured rate before the
% propagation and the stationary update. false keeps the raw rate (the pad
% bias estimate then absorbs the 1 g value, and the burn adds up to ~1 deg/s).
% rocketPlantMain.m sets the matrix from the sensor profile; replace it with
% the matrix measured by calibration test T3 (docs/imu-calibration-procedure.md).
MEKF.gyro_gsens_compensation = true;
MEKF.gyro_gsens_matrix = zeros(3);  % [rad/s per m/s^2], set by rocketPlantMain.m

% Thrust-scaled accelerometer process noise (review items NAV-22/NAV-08).
% When true, the accelerometer diffusion becomes
%   sigma_a^2 + ((k*|f|)^2 + (c*|f|^2)^2)*tau,
% so the systematic error that grows with specific force |f| (residual scale
% factor, misalignment and non-orthogonality k; nonlinearity c) is covered in
% the boost without inflating the coast. tau converts that slowly varying
% error into white noise. false keeps the constant sigma_a.
MEKF.acc_force_noise_enabled = true;
% Tuned 2026-12-01 (sweep sigma_a 1.0/0.3/0.1, tau 1/3 s, both profiles): tau =
% 1 s with sigma_a = 1.0 gives boost velocity NEES/3 0.73 (stressed) and 1.55
% (calibrated), from 3.8 and 2.3 without the term.
MEKF.acc_force_noise_tau = 1.0;     % [s]
MEKF.acc_force_noise_k = 0;         % [-], set from the sensor profile by rocketPlantMain.m
MEKF.acc_force_noise_nl = 0;        % [1/(m/s^2)], set by rocketPlantMain.m
MEKF.sigma_baro_p   = 10.0;   % Pressure noise [Pa], after startup zeroing.
MEKF.sigma_gps_p    = [1; 1; 5]; % Legacy position [m]; active R uses GNSS fix metadata.
MEKF.acc_gate      = 0.25;    % Fractional gravity-norm gate.
% Geodetic latitude for the onboard WGS-84 normal gravity (mekfNormalGravity).
% rocketPlantMain.m sets it from the launch site; NaN here forces that step.
MEKF.gravity_latitude_rad = NaN; % [rad]

MEKF.sigma_zupt_v = 1.0e-2; % Stationary velocity [m/s].
MEKF.sigma_zaru_g = 3.0e-3; % Stationary angular rate [rad/s]; bias held after launch.
MEKF.sigma_acc_b  = 4.0e-1; % Stationary raw accelerometer [m/s^2].
MEKF.sigma_zp_p   = 1.0e-2; % Stationary local position [m].

% Average measured pressure relative to ISA at the known stationary origin;
% hold the offset after launch. This removes the initial pressure offset;
% altitude-dependent weather/profile differences remain.
% Disable when the origin/ISA reference is not justified. This does not
% identify barometer gain or drift, or accelerometer/magnetometer calibration.
MEKF.baro_zero_enabled = true;

% GNSS-position-aided pressure-profile adaptation (no forecast inputs).
% P(D,s) = Ppad * (P_ISA(h0-D)/P_ISA(h0))^s. The RocketPlant MEKF
% carries s as error state 16 and explicit nominal state in a Unit Delay.
% Ppad is averaged on the stationary pad and held in flight. Its finite
% averaging uncertainty is not an independent fresh noise at every sample.
% The single scale approximates a profile; the model-noise term below allows
% residual structure, but covariance still requires statistical validation.
% Setting this flag false retains the original fixed-ISA correction for tests.
MEKF.baro_scale_enabled = true;
MEKF.baro_scale_initial = 1.0;         % Dimensionless profile exponent.
MEKF.baro_scale_initial_sigma = 0.10;  % Initial scale standard deviation [-].
MEKF.baro_scale_diffusion = 1.0e-3;    % Continuous diffusion [1/sqrt(s)].
MEKF.baro_scale_min = 0.70;
MEKF.baro_scale_max = 1.30;
MEKF.baro_scale_max_rate = 0.05;       % Bound per correction [1/s].
MEKF.baro_scale_min_height = 100.0;    % Minimum |local Down| for learning [m].
MEKF.baro_scale_max_gnss_gap = 0.50;   % Age of accepted GNSS reference [s].
MEKF.baro_scale_max_gnss_sigma = 20.0; % Maximum reported Down sigma [m].
MEKF.baro_scale_min_pad_samples = 100;
MEKF.baro_scale_pressure_model_sigma = 30.0; % Profile residual allowance [Pa].
MEKF.baro_scale_nis_limit = 25.0;      % One-dimensional pressure outlier gate.

% Estimate both bias groups on the stationary pad and freeze them in flight.
% A single stationary pose cannot separate additive bias from gain/alignment
% errors: ba remains an effective offset until an independent IMU calibration.
MEKF.acc_bias_flight_enabled = false;
% Optional position-only flight-learning limits are inactive with this flag.
MEKF.acc_bias_force_max = 2 * 9.80665; % Specific-force norm [m/s^2].
MEKF.acc_bias_nis_max = 16.3; % Three-dimensional GPS position innovation gate.
MEKF.acc_bias_max_rate = 0.10; % Maximum bias correction norm per second [m/s^3].
MEKF.acc_bias_variance_floor = 0.01; % Effective bias uncertainty [(m/s^2)^2].
