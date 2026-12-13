%% Explicit weather configuration for the rocket truth plant (SI units).
% Run after rocketPlantSettings. Defaults preserve the existing dry ISA and
% mean wind exactly. Set UseProfile=1 and rebuild after station/profile edits.
% These settings supply the synthetic fallback/base profile and explicit gusts.
% rocketPlantMain then imports the selected notebook snapshot or forecast
% from weatherSourceSettings.m. Rebuilding afterward replaces imported data.
% The deterministic gusts are separate from forecast mean wind and are not
% a measured turbulence record or validated Dryden turbulence model; the
% Dryden field (TurbulenceW20 below, light turbulence by default) is.
Weather = struct();
Weather.UseProfile = 0;
Weather.UseTabulatedThermodynamics = 0;             % 1: replay supplied rho/a
Weather.StationAltitudeMSL = Rocket.AltitudeMSL;      % geometric MSL [m]
[~,weatherStationPressure,~,weatherStationTemperature] = ...
    rocketPlantAtmosphere(Weather.StationAltitudeMSL);
Weather.StationTemperatureK = weatherStationTemperature;
Weather.StationPressurePa = weatherStationPressure;
Weather.StationRelativeHumidity = 0;                % fraction [0,1]
Weather.LapseRateOffset = 0;                        % ISA troposphere + [K/m]
Weather.HumidityScaleHeight = 1500;                 % RH decay above site [m]
Weather.ProfileMinAltitudeMSL = 0;                  % geometric MSL [m]
Weather.ProfileMaxAltitudeMSL = 20000;              % geometric MSL [m]
Weather.ProfileStepAltitude = 25;                   % initialization grid [m]

% Wind is air velocity toward North/East/Down, not meteorological FROM angle.
Weather.WindAltitudeAGL = Rocket.WindAltitude(:);   % above launch site [m]
Weather.WindNED = Rocket.WindNED;                   % knot rows [N E D], [m/s]
Weather.GustEnabled = 1;
Weather.GustRmsNED = zeros(3,1);                    % stationary series RMS [m/s]
Weather.GustFrequenciesHz = [0.05; 0.11; 0.23; 0.47];
Weather.GustWeights = [1; 0.7; 0.5; 0.3];           % L2-normalized at evaluation
Weather.GustPhases = [0 0.7 1.4; 1.1 2.0 0.3; ...   % deterministic radians
                     2.3 0.4 1.8; 0.8 2.7 2.1];
Weather.GustStartTime = Rocket.IgnitionTime;         % absolute model time [s]
Weather.GustRampTime = 5;                           % smooth series onset [s]
Weather.DiscreteGustStartTime = Rocket.IgnitionTime+30;
Weather.DiscreteGustDuration = 20;                  % finite full-cosine pulse [s]
Weather.DiscreteGustPeakNED = zeros(3,1);            % signed peak [m/s]
% Dryden turbulence (review item ENV-13): a frozen field along height, added
% to the mean wind and sampled at the vehicle's height; 0 = off. W20 is the
% mean wind at 20 ft that sets the intensity (light 15 kt = 7.72 m/s,
% moderate 30 kt, severe 45 kt). rocketPlantMain builds the field after the
% weather source is loaded; the Monte Carlo gives each draw its own seed.
% Light turbulence is on by default since 2026-12-11 (decision 34); 0
% restores the earlier flights.
Weather.TurbulenceW20 = 15*1852/3600;               % [m/s], light (15 kt); 0 = off
Weather.TurbulenceSeed = 1;                         % private Threefry seed
Weather.TurbulenceStepM = 0.5;                      % field grid step [m]
Weather.TurbulenceTopAGL = 8000;                    % field top above the site [m]
Weather.TurbulenceNED = zeros(2,3);                 % filled by rocketWeatherTurbulence
% Built here on the synthetic wind so that every weather check sees a complete
% table; rocketPlantMain rebuilds it on the loaded weather source's wind.
Weather = rocketWeatherTurbulence(Weather);
Weather = rocketWeatherBuildProfile(Weather);
clear weatherStationPressure weatherStationTemperature

% Example weather study (rebuild the profile after editing):
% Weather.UseProfile=1; Weather.StationTemperatureK=Weather.StationTemperatureK+8;
% Weather.StationPressurePa=Weather.StationPressurePa-1200;
% Weather.StationRelativeHumidity=0.45; Weather.LapseRateOffset=0.0005;
% Weather.GustRmsNED=[1.2;0.8;0.15];
% Weather.DiscreteGustPeakNED=[4;-2;0.5];
