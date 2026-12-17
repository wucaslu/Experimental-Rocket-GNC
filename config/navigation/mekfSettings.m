%% Active MEKF settings
% Loaded by rocketPlantMain.m and legacy/main.m; MEKF is a chart Parameter.
% These values describe filter uncertainty, not sensor calibration constants.

% Continuous diffusion amplitudes: Qd = G*diag(sigma.^2)*G'*dt.
% Units are state units / sqrt(s), e.g. gyro rad/sqrt(s),
% accelerometer (m/s)/sqrt(s), gyro bias (rad/s)/sqrt(s).
% Sensor one-sided white PSD uses variance = density^2/(2*Ts),
% so its equivalent diffusion amplitude is density/sqrt(2).
% Conservative process uncertainty for the uncalibrated gain/alignment and
% colored-noise residuals; these margins are not identified sensor white PSDs.
% sigma_g = 0.1 since NAV-07 (2026-12-01), with the rate-scaled gyro term
% below. It was 0.2: the attitude then followed the magnetometer almost
% directly (coast 1-sigma ~24 deg). 10-run Monte Carlo (0.2/0.1/0.05/0.02):
% calibrated apogee attitude 3.05 -> 1.61 deg (worst run 8.3 -> 3.1), coast
% RMS 2.17 -> 1.55 deg; stressed apogee 3.82 -> 3.45 deg, coast RMS 4.67 ->
% 4.84 deg, attitude NEES/3 0.9 -> 1.3. Lower values degrade the boost: the
% end-of-step strapdown leaves several degrees of roll error during the
% spin-up (NAV-13), which the magnetometer must still absorb.
% sigma_g is the value for uncalibrated sensors. With the trapezoidal step
% (gyro_trapezoid_enabled, below), calibrated sensors (the 'calibrated'
% profile or any onboard calibration, NAV-18) take sigma_g_calibrated, set by
% rocketPlantMain.m (review item NAV-07 follow-up, 2026-12-02; 10-run Monte
% Carlo): apogee attitude 1.61 -> 0.62 deg (calibrated profile) and 1.78 ->
% 0.62 deg (stressed + simulated calibration), coast attitude RMS 1.55 -> 0.92
% and 1.63 -> 0.90 deg; position, velocity and apogee altitude unchanged. 0.02
% with sigma_mag from the magnetometer budget (0.0106) made the attitude NEES
% consistent (NEES/3 0.6-0.9) but cost accuracy (apogee 1.2 deg, worst run
% 3.9-4.4 deg); review decision 2026-12-02: 0.05. The attitude covariance stays pessimistic (NEES/3
% about 0.04-0.1): sigma_g and sigma_mag are margins for correlated errors
% the filter does not model. Uncalibrated (stressed) sensors keep 0.1:
% trapezoidal step alone gives apogee 3.45 -> 3.19 deg, NEES/3 1.28/1.29.
MEKF.sigma_g  = 1.0e-1;
MEKF.sigma_g_calibrated = 5.0e-2;
% sigma_a = 0.3 since NAV-12 (2026-12-01). With the thrust-scaled term (below)
% it no longer covers the boost, and with the correlated GNSS inflation it no
% longer has to absorb the GNSS slow error. 10-run Monte Carlo (both
% profiles): apogee attitude 6.5/5.0 -> 3.8/3.1 deg (stressed/calibrated);
% 0.1 made vertical position overconfident (NEES 2.0). It was 1.0 before.
MEKF.sigma_a  = 0.3;
% Match the sensor gyro Brown diffusion (no extra Ts attenuation). Interim
% 3e-6 rad/s/sqrt(s) assumption in sensorSettings.m until Allan data exist.
MEKF.sigma_bg = 3.0e-6;
MEKF.sigma_ba = 8.2e-4;

% Accelerometer attitude information (review item NAV-10): the RocketPlant
% MEKF uses the accelerometer for attitude only on the pad, through the
% stationary update (sigma_acc_b below). In flight it measures thrust and drag
% as well as gravity (in coast the drag passes through 1 g pointing toward the
% tail). sigma_acc_tilt and acc_gate are read only by the older MEKF of the
% legacy Navigation.slx (NAV-31).
MEKF.sigma_acc_tilt = 5.0e-2; % Normalized direction [-]; legacy Navigation.slx only.
% Magnetic weight retained after bounded trials on the current spinning case.
% The onboard field model is IGRF degree 13 since review item NAV-03.
% Correlated magnetometer errors (hard and soft iron, mounting), fused here as
% white, and first-order covariance propagation (NAV-13) still limit
% statistical accuracy; see NAV-07 in docs/reviews/review-issues.md.
MEKF.sigma_mag      = 3.0e-2; % Normalized magnetic direction uncertainty [-] (vector mode).
% Magnetometer update (review item NAV-32). false (default): full-vector
% update with sigma_mag, which corrects heading and tilt. true: heading-only
% update, which cannot tilt the attitude but leaves tilt unreferenced after
% liftoff (the accelerometer no longer sees gravity): full flights diverged to
% 33-46 deg at apogee for sigma_mag_heading 0.03-0.10 rad, so it is not used.
MEKF.mag_heading_only   = false;
MEKF.sigma_mag_heading  = 3.0e-2; % Heading measurement noise [rad] (heading mode).
MEKF.mag_min_horizontal = 0.1;    % Minimum normalized horizontal field [-].
% Magnetometer fault detection (review item NAV-24, review decision
% 2026-12-02). A sample is skipped when its field magnitude differs from the
% onboard model by more than mag_norm_tol (both modes; independent of the
% attitude estimate) or, in vector mode, when the normalized innovation
% squared exceeds mag_nis_limit (chi-square, 3 dof, 99.9 %). There is no
% timeout or covariance reset. Scratch study (calibrated profile, injected
% interference): a 20 uT, 50 ms pyro-like spike is removed (apogee attitude
% 10.3 -> 3.8 deg); a 10 uT bias for 8 s gives 29 deg instead of 114 deg; a
% 3 uT bias is absorbed as attitude error (15.6 deg) without being detected.
% In 20 nominal Monte Carlo runs no sample was rejected (largest NIS 1.16;
% magnitude within 4.0 % calibrated and 7.2 % stressed). false disables both.
MEKF.mag_gate_enabled = true;
MEKF.mag_nis_limit    = 16.27;    % Vector-update NIS limit [-].
MEKF.mag_norm_tol     = 0.10;     % Maximum |(|B|/|B_ref|) - 1| [-].

% Gyro g-sensitivity compensation (review item NAV-30). When true, the MEKF
% subtracts gyro_gsens_matrix*(acc_b - ba) from the measured rate before the
% propagation and the stationary update. false keeps the raw rate (the pad
% bias estimate then absorbs the 1 g value, and the burn adds up to ~1 deg/s).
% rocketPlantMain.m sets the matrix from the sensor profile; replace it with
% the matrix measured by calibration test T3 (docs/procedures/imu-calibration.md).
MEKF.gyro_gsens_compensation = true;
MEKF.gyro_gsens_matrix = zeros(3);  % [rad/s per m/s^2], set by rocketPlantMain.m

% Rate-scaled gyro process noise (review item NAV-07, the gyro analogue of
% NAV-22). When true, the gyro diffusion becomes
%   sigma_g^2 + (k*|omega|)^2*tau,
% so the rate error that grows with the rotation rate (residual scale factor
% and cross-axis error k) is covered while the vehicle rolls (up to ~580 deg/s
% in the IREC burn, ~245 deg/s mean in coast). tau converts that slowly
% varying error into white noise. false keeps the constant sigma_g.
MEKF.gyro_rate_noise_enabled = true;
MEKF.gyro_rate_noise_tau = 1.0;     % [s]
MEKF.gyro_rate_noise_k = 0;         % [-], set from the sensor profile by rocketPlantMain.m

% Trapezoidal attitude step (review item NAV-07 follow-up, 2026-12-02). The
% strapdown rotates the attitude by the integral of the body rate over each
% step. The gyro sample is the rate at the end of the step, so the end-point
% rule omega_k*dt over-rotates by dt^2/2 times the angular acceleration: in
% total dt/2 times the rate change of a spin-up (about 5.7 deg of roll for
% the IREC 0 -> 577 deg/s burn, mostly about the magnetic-field direction,
% which the magnetometer cannot see). When true, the step uses the mean of
% the previous and current corrected rates (exact for a linearly varying
% rate); the previous rate is explicit memory (Gyro_Rate_State Unit Delay).
% This assumes near-instantaneous gyro samples, as in the plant; with a
% sensor filter group delay close to dt/2 the end-point rule is the right one
% (SEN-16). false restores the end-point rule.
MEKF.gyro_trapezoid_enabled = true;

% Order of the covariance transition (review item NAV-13). Phi is the Taylor
% series of expm(F*dt) up to (F*dt)^phi_order/phi_order!. 1 is I + F*dt.
% 2 adds (F*dt)^2/2, which brings in the position<-attitude block
% -0.5*C_nb*skew(f)*dt^2, the position<-accelerometer-bias block
% -0.5*C_nb*dt^2 and the rotation terms of the attitude and velocity rows.
% The process noise Qd stays first order. Positive integer.
MEKF.phi_order = 1;
assert(MEKF.phi_order >= 1 && MEKF.phi_order == round(MEKF.phi_order), ...
    'MEKFSettings:PhiOrder','MEKF.phi_order must be a positive integer.');

% Thrust-scaled accelerometer process noise (review items NAV-22/NAV-08).
% When true, the accelerometer diffusion becomes
%   sigma_a^2 + ((k*|f|)^2 + (c*|f|^2)^2)*tau,
% so the systematic error that grows with specific force |f| (residual scale
% factor, misalignment and non-orthogonality k; nonlinearity c) is covered in
% the boost without inflating the coast. tau converts that slowly varying
% error into white noise. false keeps the constant sigma_a.
MEKF.acc_force_noise_enabled = true;
% Tuned 2026-12-01 (sweep sigma_a 1.0/0.3/0.1, tau 1/3 s, both profiles):
% tau = 1 s. With sigma_a = 1.0 the term took single-seed boost velocity
% NEES/3 from 3.8/2.3 to 0.73/1.55 (stressed/calibrated). With the current
% sigma_a = 0.3 (NAV-12) and launch detection (NAV-09), a 10-run Monte Carlo
% gives 0.40/1.15.
MEKF.acc_force_noise_tau = 1.0;     % [s]
MEKF.acc_force_noise_k = 0;         % [-], set from the sensor profile by rocketPlantMain.m
MEKF.acc_force_noise_nl = 0;        % [1/(m/s^2)], set by rocketPlantMain.m

% Correlated GNSS error (review item NAV-12). The receiver's slow solution
% error (Gauss-Markov, GNSSConfig.Correlated.Tau = 60 s) does not average out
% between 10 Hz fixes. When true, its share rho of each reported fix variance
% is inflated by M = 1 + 2*sum((1-k/N)*phi^k), N = window/Ts, phi =
% exp(-Ts/tau): the factor that makes N fused fixes carry the true variance of
% an N-fix average. false fuses the reported variance as white (as before).
% rocketPlantMain.m computes M and rho from GNSSConfig.
MEKF.gnss_correlated_enabled = true;
% Tuned 2026-12-01 by 10-run Monte Carlo (windows 1/2/3/5 s, both profiles):
% 3 s gives vertical position NEES 1.05 (stressed) and 1.16 (calibrated), from
% 5.2 with white fusion; horizontal becomes pessimistic (0.38-0.42).
MEKF.gnss_correlated_window = 3.0;          % [s]
MEKF.gnss_correlated_inflation = 1;         % [-], set by rocketPlantMain.m

% Launch detection (review item NAV-09). true: the pad phase (zero-velocity
% and zero-position updates, bias learning) ends when the measured specific
% force stays above launch_detect_threshold for launch_detect_samples
% consecutive steps, after launch_detect_min_time. At rest the measured force
% stays at 1 g until the vehicle moves, so the pad updates stay valid until
% motion. false: legacy switch at the configured ignition time stationaryTime
% (nominal Rocket.IgnitionTime; equals the truth ignition only without the
% Monte Carlo ignition-time offset). Implemented by the Launch Detector block
% in GNC/Navigation/State Estimation.
% The pad updates pause from the first step above the threshold (a short
% excursion resumes them) and launch latches after launch_detect_samples steps.
% 1.5 g (not 2 g): the measured force only exceeds 2 g about 0.1 s after the
% vehicle starts moving, and a 2 g threshold left boost velocity NEES/3 at 5
% (91 without the pause) against 1.05 with 1.5 g (IREC, 2026-12-01).
% With 1.5 g the pad updates (including the accelerometer attitude update,
% NAV-10) still run 2-3 steps after liftoff. 1.1 g ends them at liftoff; a
% 10-run Monte Carlo showed no flight difference (attitude at burnout within
% 0.05 deg, apogee within 0.01 deg and 0.03 m); 1.5 g was kept (review
% decision 2026-12-01). A lower threshold is also more exposed to a false
% launch detection from pad disturbances, which the plant does not model.
MEKF.launch_detect_enabled = true;
MEKF.launch_detect_threshold = 1.5*9.80665; % [m/s^2]
MEKF.launch_detect_samples = 5;            % [-] consecutive steps (0.1 s at 50 Hz)
MEKF.launch_detect_min_time = 5.0;         % [s] ignore start-up transients
% Initial attitude (review item NAV-09). true: TRIAD coarse alignment from the
% first accelerometer and magnetometer samples (gravity sets the tilt, the
% field the heading); rocketPlantMain.m then sets q0 to the zero quaternion,
% which asks the MEKF to align. false: the true initial attitude (legacy).
% q0 is computed in rocketPlantMain.m, so change this here, not after it.
MEKF.init_attitude_from_sensors = true;
MEKF.gnss_correlated_fraction = zeros(3,1); % [-] per NED axis, set by rocketPlantMain.m
% Barometer noise (review item NAV-11, 2026-12-01): 5 Pa is the sensor model's
% per-sample noise (1.2 Pa white with 5 Pa pink) and 8 Pa below the profile
% residual (about 0.8 m); they were 10 and 30 Pa. The retune is neutral for
% accuracy and vertical NEES in a 10-run Monte Carlo. The pressure NIS stays
% well below 1 (0.13) because the pink noise is slow and the filter follows it,
% so NIS is not a valid consistency check for this measurement.
MEKF.sigma_baro_p   = 5.0;    % Pressure noise [Pa], after startup zeroing.
MEKF.sigma_gps_p    = [1; 1; 5]; % Legacy position [m]; active R uses GNSS fix metadata.
MEKF.acc_gate      = 0.25;    % Fractional gravity-norm gate; legacy Navigation.slx only.
% Geodetic latitude for the onboard WGS-84 normal gravity (mekfNormalGravity).
% rocketPlantMain.m sets it from the launch site; NaN here forces that step.
MEKF.gravity_latitude_rad = NaN; % [rad]

MEKF.sigma_zupt_v = 1.0e-2; % Stationary velocity [m/s].
MEKF.sigma_zaru_g = 3.0e-3; % Stationary angular rate [rad/s]; bias held after launch.
MEKF.sigma_acc_b  = 4.0e-1; % Stationary raw accelerometer [m/s^2]; tilt and bias on the pad.
MEKF.sigma_zp_p   = 1.0e-2; % Stationary local position [m].

% Rail attitude update on the pad (review item NAV-21, review decision
% 2026-12-02: available, off by default). When true, every pad step also
% fuses the surveyed rail direction as the direction of the nose (body +z),
% with sigma_rail per axis. At rest the accelerometer cannot tell a tilt from
% a horizontal bias (both tilt the measured gravity, by b/g rad); the rail
% separates them. Roll about the nose is not observed. rocketPlantMain.m sets
% rail_inclination and rail_heading from Rocket.LaunchInclination and
% Rocket.LaunchHeading, the surveyed values; Monte Carlo disperses the true
% rail around them (0.25 deg, 1 deg). Scratch study, 10-run Monte Carlo with
% sigma 0.5 deg: pad-end attitude 0.92 -> 0.43 deg (calibrated) and 3.47 ->
% 1.72 deg (stressed), calibrated horizontal bias error 0.070 -> 0.032 m/s^2;
% burnout, apogee, boost velocity and apogee altitude barely change (the
% magnetometer takes over after liftoff). An uncalibrated IMU also needs its
% alignment to the airframe (T8), or the bias absorbs the misalignment.
MEKF.rail_update_enabled = false;
MEKF.sigma_rail = deg2rad(0.5);  % [rad] survey, rail-button play, IMU alignment
MEKF.rail_inclination = NaN;     % [rad] above horizontal, set by rocketPlantMain.m
MEKF.rail_heading = NaN;         % [rad] clockwise from North, set by rocketPlantMain.m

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
MEKF.baro_scale_pressure_model_sigma = 8.0;  % Profile residual allowance [Pa] (was 30, NAV-11).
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

% GNSS Doppler velocity update (review item NAV-20, your decision 45: built as
% a setting, off until the receiver's velocity delay is measured). With it on,
% each fresh valid fix also fuses the receiver's NED velocity, predicted back
% to (acquisition time - gnss_vel_lag). The accelerometer-bias and s steps of
% the position and velocity updates share one per-epoch budget.
MEKF.gnss_vel_enabled = false;
MEKF.gnss_vel_lag = 0.0;           % assumed receiver velocity delay [s]
MEKF.gnss_vel_sigma_scale = 1.0;   % multiplies the reported speed sigma [-]
MEKF.gnss_vel_sigma_add = 0.0;     % added model-error sigma [m/s]
MEKF.gnss_vel_nis_limit = 16.27;   % chi-square, 3 dof, 99.9 %
MEKF.gnss_vel_learn_bias = 1;      % same accelerometer-bias rules as the position update
MEKF.gnss_vel_adapt_scale = 1;     % s correction through the cross-covariance
% The velocity update does not correct the position (0): after the 4 g boost
% outage the filter's position-velocity correlation would otherwise turn a
% precise velocity into an overconfident position (2026-12-17, IREC, 30 paired
% runs, 4 g limit on, coast position NEES/3: calibrated 3.36 -> 0.69,
% stressed 0.79 -> 0.51; apogee altitude error RMS calibrated 2.47 -> 1.71 m).
% Cost with the limit off: stressed apogee altitude error RMS 0.18 -> 0.24 m.
MEKF.gnss_vel_correct_position = 0;
% Correlated GNSS error with the velocity update: precise velocity ties the
% fixes together, so the slow error is averaged over longer than the 3 s of
% gnss_correlated_window. 2026-12-17 study (IREC stressed, 30 paired runs,
% 4 g limit on): coast position NEES/3 3.32 / 1.19 / 0.79 / 0.60 for windows
% 3 / 10 / 20 / 60 s; with the limit off 0.80 / 0.58 / 0.56 / 0.55; velocity
% unchanged. With gnss_vel_correct_position = 0 the 20 s window is still
% needed (3 s: NEES/3 3.2-3.3). Used instead of gnss_correlated_window when
% gnss_vel_enabled.
MEKF.gnss_vel_correlated_window = 20.0;    % [s]
MEKF.gnss_vel_correlated_inflation = 1;    % [-], set by rocketPlantMain.m
