%% Initialize the physics-driven Navigation model without trajectory files.
rocketNavigationDir = fileparts(mfilename('fullpath'));
addpath(rocketNavigationDir);
addpath(fullfile(rocketNavigationDir,'functions'));
addpath(fullfile(rocketNavigationDir,'functions','aux_math'));
addpath(fullfile(rocketNavigationDir,'functions','aux_MEKF'));
addpath(fullfile(rocketNavigationDir,'functions','aux_GNSS'));
addpath(fullfile(rocketNavigationDir,'functions','aux_Rocket'));
addpath(fullfile(rocketNavigationDir,'functions','aux_Motor'));
addpath(fullfile(rocketNavigationDir,'settings'));
addpath(fullfile(rocketNavigationDir,'settings','environment'));

run(fullfile(rocketNavigationDir,'settings','sensorSettings.m'));
run(fullfile(rocketNavigationDir,'settings','mekfSettings.m'));
% Default analysis is the supplied IREC/Mandioca vehicle with its RASAero Cd
% and retracted airbrakes. RocketParameterSet='calisto' restores the previous
% published airbrake example and Canario table. Set RocketCdLookupSource='scenario'
% for the previous drag calibration. RocketScenario='notebook' and
% RocketWeatherSource='rocketpy-notebook' restore the GFS comparison case.
if ~exist('RocketParameterSet','var'),RocketParameterSet='irec';end
if ~exist('RocketScenario','var')
    if strcmp(RocketParameterSet,'irec'),RocketScenario='irec-baseline';
    else,RocketScenario='rocketpy-airbrakes';end
end
run(fullfile(rocketNavigationDir,'settings','rocketPlantSettings.m'));
run(fullfile(rocketNavigationDir,'settings','rocketCdLookupSettings.m'));
run(fullfile(rocketNavigationDir,'settings','weatherSettings.m'));
run(fullfile(rocketNavigationDir,'settings','weatherForecastSettings.m'));
run(fullfile(rocketNavigationDir,'settings','weatherSourceSettings.m'));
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
    otherwise
        error('RocketWeather:InvalidSource', ...
            'RocketWeatherSource must be rocketpy-notebook, rocketpy-airbrakes or forecast.');
end
run(fullfile(rocketNavigationDir,'settings','airbrakeSettings.m'));
% Onboard Navigation magnetic reference degree. The truth field block in
% Enviroment takes its degree from its own constant (13); its 'order' block
% is unconnected. Degree 3 left a 2.4 deg reference error that tilted the pad
% alignment through the magnetometer update (review item NAV-03).
Environment.IGRF13.order = 13;
[Environment.IGRF13.g, Environment.IGRF13.h] = IGRF13;

stationaryTime = Rocket.IgnitionTime;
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
run(fullfile(rocketNavigationDir,'settings','gnssDatumSettings.m'));
% Onboard gyro g-sensitivity matrix (review item NAV-30). Stand-in for the
% calibration result: the nominal matrix of the active sensor profile. Monte
% Carlo draws the true matrix per run while this onboard copy stays nominal.
% Replace with the matrix measured by calibration test T3 when available.
MEKF.gyro_gsens_matrix = Sensor.Gyro.Error.GSensitivity;
% Thrust-scaled accelerometer noise coefficients from the active sensor
% profile (review item NAV-22): linear error per unit specific force (RSS of
% scale factor, mounting rotation and non-orthogonality) and nonlinearity/FS.
MEKF.acc_force_noise_k = sqrt(max(abs(Sensor.Acc.Error.ScaleFactor))^2 + ...
    norm(Sensor.Acc.Error.MountingRotation)^2 + ...
    max(abs(Sensor.Acc.Error.NonOrthogonality))^2);
MEKF.acc_force_noise_nl = Sensor.Acc.NonLinearity/Sensor.Acc.UpperLim;
% Rate-scaled gyro noise coefficient from the active sensor profile (review
% item NAV-07): rate error per unit rotation rate, RSS of the gyro scale factor
% and non-orthogonality. Monte Carlo keeps this nominal value.
MEKF.gyro_rate_noise_k = sqrt(max(abs(Sensor.Gyro.Error.ScaleFactor))^2 + ...
    max(abs(Sensor.Gyro.Error.NonOrthogonality))^2);
% Correlated GNSS error inflation (review item NAV-12): the correlated share
% of the receiver's variance per NED axis and the N-fix averaging factor.
gnssCorrelatedVariance = GNSSConfig.Correlated.Sigma.^2;
MEKF.gnss_correlated_fraction = gnssCorrelatedVariance./ ...
    (gnssCorrelatedVariance + GNSSConfig.Noise.White.Position.Sigma.^2);
gnssPhi = exp(-GNSSConfig.Ts/GNSSConfig.Correlated.Tau);
gnssFixes = max(1,round(MEKF.gnss_correlated_window/GNSSConfig.Ts));
gnssLags = 1:gnssFixes-1;
MEKF.gnss_correlated_inflation = 1 + 2*sum((1-gnssLags/gnssFixes).*gnssPhi.^gnssLags);
clear gnssCorrelatedVariance gnssPhi gnssFixes gnssLags
% Onboard gravity uses the surveyed site latitude (review items NAV-14/23).
MEKF.gravity_latitude_rad = LLA0(1);
assert(isfinite(MEKF.gravity_latitude_rad) && abs(MEKF.gravity_latitude_rad) <= pi/2, ...
    'RocketPlantMain:GravityLatitude','MEKF.gravity_latitude_rad must be a latitude in radians.');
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
% Accelerometer-bias prior from the active sensor profile (review item NAV-21).
% The pad estimate absorbs the whole 1 g error, so the prior is the RSS of the
% profile's offset and its scale-factor, mounting-rotation and
% non-orthogonality terms at 1 g (stressed 0.27, calibrated 0.05 m/s^2). The
% former 3 m/s^2 let a magnetometer-driven tilt be absorbed as bias.
accErrorAtOneG = [max(abs(Sensor.Acc.Error.Bias)), ...
    g0*max(abs(Sensor.Acc.Error.ScaleFactor)), ...
    g0*norm(Sensor.Acc.Error.MountingRotation), ...
    g0*max(abs(Sensor.Acc.Error.NonOrthogonality))];
P0(13:15,13:15) = sum(accErrorAtOneG.^2)*eye(3);
clear accErrorAtOneG
P0(16,16) = MEKF.baro_scale_initial_sigma^2;
assert(MEKF.baro_scale_min > 0 && ...
    MEKF.baro_scale_initial >= MEKF.baro_scale_min && ...
    MEKF.baro_scale_initial <= MEKF.baro_scale_max, ...
    'Atmospheric scale must start inside its positive bounds.');
[pressure0,~] = ISA_model(0,LLA0(3));
