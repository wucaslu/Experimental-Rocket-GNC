%% Initialization of Navigation.slx: LEGACY replay model (review item NAV-31)
% Navigation.slx replays flight_data_corrected.csv (a RocketPy trajectory)
% through its own copy of the Sensors subsystem and an OLDER 15-state MEKF
% (GNSS velocity input, no barometric scale state). The Navigation review
% fixes since 2026-12 (onboard IGRF degree, local gravity, gyro g-sensitivity
% compensation, thrust-scaled accelerometer noise, correlated GNSS inflation,
% launch detection, coarse alignment) exist only in
% RocketPlant/NavigationRocketPlant.slx and are not ported here; use that
% model for GNC analysis. This model still reads the shared settings
% (sensorSettings.m through its PostLoadFcn, mekfSettings.m below), so their
% retuned values (e.g. sigma_a, sigma_baro_p, sigma_bg) reach this older
% filter too. Silence the notice with warning('off','Navigation:LegacyModel').
clc
close all
warning('Navigation:LegacyModel', ['Navigation.slx is a legacy replay model ' ...
    'with an older MEKF; review fixes live in RocketPlant/NavigationRocketPlant.slx.']);

addpath("C:\Users\wujia\.matlab\agentic-toolkits\simulink")
satk_initialize
shareMATLABSession()

addpath('functions/')
addpath('functions/aux_math/')
addpath('functions/aux_MEKF/')
addpath('functions/aux_GNSS/')
addpath('settings/')
addpath('settings/environment/')

run mekfSettings.m

Environment.IGRF13.order = 3;
[Environment.IGRF13.g, Environment.IGRF13.h] = IGRF13;

stationaryTime = 50; 
marginTime = 5;
run csv_extract.m
run gnssDatumSettings.m

P0 = zeros(15, 15);
g0 = 9.80665;   % gravity [m/s^2]

p0 = [0; 0; 0];
v0 = [0;0;0];
ba0 = [1;1;1]*0;
bg0 = [1;1;1]*0;
P0(1:3,1:3)     = (5*pi/180)^2 * eye(3);
P0(4:6,4:6)     = 5.0^2 * eye(3);
P0(7:9,7:9)     = 5.0^2 * eye(3);
P0(10:12,10:12) = 0.1^2 * eye(3);
P0(13:15,13:15) = 3^2 * eye(3);
[pressure0, ~] = ISA_model(0, LLA0(3));
