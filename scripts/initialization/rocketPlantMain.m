%% Initialize the physics-driven Navigation model without trajectory files.
rocketNavigationDir = fileparts(fileparts(fileparts(mfilename('fullpath'))));

run(fullfile(rocketNavigationDir,'config','sensors','sensorSettings.m'));
run(fullfile(rocketNavigationDir,'config','navigation','mekfSettings.m'));
run(fullfile(rocketNavigationDir,'config','navigation','navCalibrationSettings.m'));
% Default analysis is the supplied IREC/Mandioca vehicle with its RASAero Cd
% and retracted airbrakes. RocketParameterSet='calisto' restores the previous
% published airbrake example and Canario table. Set RocketCdLookupSource='scenario'
% for the previous drag calibration. RocketScenario='notebook',
% RocketWeatherSource='rocketpy-notebook' and RocketCdLookupSource='scenario'
% restore the GFS comparison case (Mach-Cd curves, no table).
if ~exist('RocketParameterSet','var'),RocketParameterSet='irec';end
if ~exist('RocketScenario','var')
    if strcmp(RocketParameterSet,'irec'),RocketScenario='irec-baseline';
    else,RocketScenario='rocketpy-airbrakes';end
end
run(fullfile(rocketNavigationDir,'config','vehicles','rocketPlantSettings.m'));
run(fullfile(rocketNavigationDir,'config','vehicles','rocketCdLookupSettings.m'));
run(fullfile(rocketNavigationDir,'config','environment','weatherSettings.m'));
run(fullfile(rocketNavigationDir,'config','environment','weatherForecastSettings.m'));
run(fullfile(rocketNavigationDir,'config','environment','weatherSourceSettings.m'));
% Optional explicit inputs supplied before initialization by the forecast
% callback helper. It restores these temporary inputs on completion or error.
if exist('RocketWeatherForecastDateTimeUTC','var')
    WeatherForecast.DateTimeUTC = RocketWeatherForecastDateTimeUTC;
end
if exist('RocketWeatherForecastCacheMode','var')
    WeatherForecast.CacheMode = RocketWeatherForecastCacheMode;
end
if exist('RocketWeatherSource','var')
    WeatherSource.Type=char(RocketWeatherSource);
elseif exist('RocketWeatherForecastDateTimeUTC','var') || ...
        exist('RocketWeatherForecastCacheMode','var')
    WeatherSource.Type='forecast';
end
switch WeatherSource.Type
    case {'rocketpy-notebook','rocketpy-airbrakes'}
        [Weather,WeatherForecastInfo]=rocketWeatherLoadNotebook(Rocket,Weather,WeatherSource);
    case 'forecast'
        [Weather,WeatherForecastInfo]=rocketWeatherLoadForecast(Rocket,Weather,WeatherForecast);
    case 'snapshot'
        % A frozen real day, data/weather/snapshots/<RocketWeatherSnapshot>.json
        % (review item ENV-18); RocketWeatherForecastDateTimeUTC picks the hour.
        assert(exist('RocketWeatherSnapshot','var')==1,'RocketWeather:MissingSnapshot', ...
            'Set RocketWeatherSnapshot to a name in data/weather/snapshots.');
        [Weather,WeatherForecastInfo]=rocketWeatherLoadSnapshot(Rocket,Weather, ...
            WeatherForecast,RocketWeatherSnapshot);
    otherwise
        error('RocketWeather:InvalidSource', ...
            'RocketWeatherSource must be rocketpy-notebook, rocketpy-airbrakes, forecast or snapshot.');
end
% Optional frozen Dryden turbulence on the loaded mean wind (ENV-13); with
% Weather.TurbulenceW20 = 0 it only sets the placeholder table.
Weather=rocketWeatherTurbulence(Weather);
rocketWeatherValidateConfig(Weather,true);
run(fullfile(rocketNavigationDir,'config','control','airbrakeSettings.m'));
% Earth magnetic field: IGRF-14 at the flight date in the truth and onboard
% field blocks, onboard degree 13 (NAV-03), truth-only anomaly (ENV-08).
run(fullfile(rocketNavigationDir,'config','environment','magneticFieldSettings.m'));

% Legacy pad switch, used only when MEKF.launch_detect_enabled is false: the
% nominal ignition time (Monte Carlo ignition offsets are not applied here).
stationaryTime = Rocket.IgnitionTime;
% Avionics power-on time for the sensor warm-up (review item SEN-21).
Sensor.Thermal.PowerOnTime = Rocket.IgnitionTime - Sensor.Thermal.PowerOnBeforeIgnitionS;
marginTime = 5;
RocketInitialState = rocketPlantInitialize(Rocket);
LLA0 = [Rocket.Latitude; Rocket.Longitude; Rocket.AltitudeMSL];
% Initial attitude for Navigation (review item NAV-09): the zero quaternion
% asks the MEKF to align from its first accelerometer and magnetometer
% samples; otherwise the true initial attitude is used (legacy).
if MEKF.init_attitude_from_sensors
    q0 = zeros(4,1);
else
    q0 = RocketInitialState(7:10); % body -> NED, scalar-last
end
run(fullfile(rocketNavigationDir,'config','navigation','gnssDatumSettings.m'));
% Onboard gyro g-sensitivity matrix (review item NAV-30). Stand-in for the
% calibration result: the nominal matrix of the active sensor profile. Monte
% Carlo draws the true matrix per run while this onboard copy stays nominal.
% Replace with the matrix measured by calibration test T3 when available.
MEKF.gyro_gsens_matrix = Sensor.Gyro.Error.GSensitivity;
% Onboard calibration (review item NAV-18): when the correction before the
% MEKF already removes the gyro g-sensitivity, the MEKF's own compensation is
% switched off so that it is not applied twice.
if NavCalibration.Enabled && any(NavCalibration.Gyro.G(:))
    MEKF.gyro_gsens_compensation = false;
end
% Error budget behind the MEKF coefficients below and the accelerometer-bias
% prior: the systematic errors the MEKF receives. Without onboard calibration
% these are the active profile's sensor errors. With the correction on and
% its standard uncertainties known (review item NAV-18), they are the 1-sigma
% residuals of the calibration, each floored at the 'calibrated' profile
% value: a bench (Type A) uncertainty covers noise only, not fixture angles,
% repeatability or temperature, and with it alone the boost was overconfident
% (velocity NEES/3 2.25, position 3.25 in a 10-run Monte Carlo). Replace the
% floor with a measured Type B budget when one exists (procedure section 9).
mekfAccError = Sensor.Acc.Error;
mekfGyroError = Sensor.Gyro.Error;
if NavCalibration.Enabled
    navU = NavCalibration.Uncertainty;

    navFloor = imuLoadSensorSettings('calibrated');
    if all(isfinite([navU.Acc.Bias; navU.Acc.ScaleFactor; navU.Acc.NonOrthogonality; ...
            navU.Acc.MountingRotation]))
        navFloorError = navFloor.Acc.Error;
        mekfAccError = struct('Bias',max(abs(navU.Acc.Bias),abs(navFloorError.Bias)), ...
            'ScaleFactor',max(abs(navU.Acc.ScaleFactor),abs(navFloorError.ScaleFactor)), ...
            'NonOrthogonality',max(abs(navU.Acc.NonOrthogonality),abs(navFloorError.NonOrthogonality)), ...
            'MountingRotation',max(abs(navU.Acc.MountingRotation),abs(navFloorError.MountingRotation)));
    end
    if all(isfinite([navU.Gyro.ScaleFactor; navU.Gyro.NonOrthogonality]))
        navFloorError = navFloor.Gyro.Error;
        mekfGyroError = struct( ...
            'ScaleFactor',max(abs(navU.Gyro.ScaleFactor),abs(navFloorError.ScaleFactor)), ...
            'NonOrthogonality',max(abs(navU.Gyro.NonOrthogonality),abs(navFloorError.NonOrthogonality)));
    end
    clear navU navFloor navFloorError
end
% Thrust-scaled accelerometer noise coefficients (review item NAV-22): linear
% error per unit specific force (RSS of scale factor, mounting rotation and
% non-orthogonality) and nonlinearity/FS (not calibrated: a 1 g tumble does
% not resolve it, so it always comes from the sensor model).
MEKF.acc_force_noise_k = sqrt(max(abs(mekfAccError.ScaleFactor))^2 + ...
    norm(mekfAccError.MountingRotation)^2 + ...
    max(abs(mekfAccError.NonOrthogonality))^2);
MEKF.acc_force_noise_nl = Sensor.Acc.NonLinearity/Sensor.Acc.UpperLim;
% Rate-scaled gyro noise coefficient (review item NAV-07): rate error per unit
% rotation rate, RSS of the gyro scale factor and non-orthogonality. Monte
% Carlo keeps this nominal value.
MEKF.gyro_rate_noise_k = sqrt(max(abs(mekfGyroError.ScaleFactor))^2 + ...
    max(abs(mekfGyroError.NonOrthogonality))^2);
% Gyro process noise by calibration state (review item NAV-07 follow-up):
% calibrated sensors (the 'calibrated' profile or an onboard calibration) take
% MEKF.sigma_g_calibrated; uncalibrated sensors keep MEKF.sigma_g. The values
% and their Monte Carlo evidence are in mekfSettings.m.
if strcmp(Sensor.ErrorProfile,'calibrated') || NavCalibration.Enabled
    MEKF.sigma_g = MEKF.sigma_g_calibrated;
end
% Correlated GNSS error inflation (review item NAV-12): the correlated share
% of the receiver's variance per NED axis and the N-fix averaging factor.
gnssCorrelatedVariance = GNSSConfig.Correlated.Sigma.^2;
MEKF.gnss_correlated_fraction = gnssCorrelatedVariance./ ...
    (gnssCorrelatedVariance + GNSSConfig.Noise.White.Position.Sigma.^2);
gnssPhi = exp(-GNSSConfig.Ts/GNSSConfig.Correlated.Tau);
gnssFixes = max(1,round(MEKF.gnss_correlated_window/GNSSConfig.Ts));
gnssLags = 1:gnssFixes-1;
MEKF.gnss_correlated_inflation = 1 + 2*sum((1-gnssLags/gnssFixes).*gnssPhi.^gnssLags);
% The same factor over the longer window used with the GNSS velocity update (NAV-20).
gnssFixes = max(1,round(MEKF.gnss_vel_correlated_window/GNSSConfig.Ts));
gnssLags = 1:gnssFixes-1;
MEKF.gnss_vel_correlated_inflation = 1 + 2*sum((1-gnssLags/gnssFixes).*gnssPhi.^gnssLags);
clear gnssCorrelatedVariance gnssPhi gnssFixes gnssLags
% Onboard gravity uses the surveyed site latitude (review items NAV-14/23).
MEKF.gravity_latitude_rad = LLA0(1);
assert(isfinite(MEKF.gravity_latitude_rad) && abs(MEKF.gravity_latitude_rad) <= pi/2, ...
    'RocketPlantMain:GravityLatitude','MEKF.gravity_latitude_rad must be a latitude in radians.');
% Surveyed rail direction for the optional rail attitude update (NAV-21).
MEKF.rail_inclination = Rocket.LaunchInclination;
MEKF.rail_heading = Rocket.LaunchHeading;
g0 = 9.80665;
p0 = zeros(3,1);
v0 = zeros(3,1);
ba0 = zeros(3,1);
bg0 = zeros(3,1);
P0 = zeros(16,16); % [attitude; velocity; position; gyro bias; accel bias; s]
P0(1:3,1:3) = (5*pi/180)^2*eye(3);
P0(4:6,4:6) = 5^2*eye(3);
P0(7:9,7:9) = 5^2*eye(3);
P0(10:12,10:12) = 0.1^2*eye(3);
% Accelerometer-bias prior from the error budget above (review item NAV-21).
% The pad estimate absorbs the whole 1 g error, so the prior is the RSS of the
% offset and the scale-factor, mounting-rotation and non-orthogonality terms
% at 1 g (profiles: stressed 0.27, calibrated 0.05 m/s^2). The former 3 m/s^2
% let a magnetometer-driven tilt be absorbed as bias.
accErrorAtOneG = [max(abs(mekfAccError.Bias)), ...
    g0*max(abs(mekfAccError.ScaleFactor)), ...
    g0*norm(mekfAccError.MountingRotation), ...
    g0*max(abs(mekfAccError.NonOrthogonality))];
P0(13:15,13:15) = sum(accErrorAtOneG.^2)*eye(3);
clear accErrorAtOneG mekfAccError mekfGyroError
P0(16,16) = MEKF.baro_scale_initial_sigma^2;
assert(MEKF.baro_scale_min > 0 && ...
    MEKF.baro_scale_initial >= MEKF.baro_scale_min && ...
    MEKF.baro_scale_initial <= MEKF.baro_scale_max, ...
    'Atmospheric scale must start inside its positive bounds.');
[pressure0,~] = ISA_model(0,LLA0(3));
