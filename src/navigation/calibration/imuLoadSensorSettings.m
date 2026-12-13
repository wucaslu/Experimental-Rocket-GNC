function [Sensor,pinkFilter] = imuLoadSensorSettings(profile,scenario)
%IMULOADSENSORSETTINGS Sensor settings without touching the base workspace.
% [Sensor,pinkFilter] = imuLoadSensorSettings(profile,scenario) runs
% config/sensors/sensorSettings.m in this function's own workspace with
% SensorErrorProfile = profile ('stressed' default, or 'calibrated') and
% SensorScenario = scenario ('nominal' default) and returns the Sensor
% struct and the pink-noise filter {numerator, denominator}. The MATLAB path
% is restored on exit; the settings' console output is suppressed.
if nargin<1 || isempty(profile)
    profile = 'stressed';
end
if nargin<2 || isempty(scenario)
    scenario = 'nominal';
end
navigationDirectory = fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
settingsDirectory = fullfile(navigationDirectory,'config','sensors');
previousPath = path;
restorePath = onCleanup(@() path(previousPath)); %#ok<NASGU>
SensorErrorProfile = char(profile); %#ok<NASGU>
SensorScenario = char(scenario); %#ok<NASGU>
evalc('run(fullfile(settingsDirectory,''sensorSettings.m''))');
pinkFilter = {pinkFilterNumerator,pinkFilterDenominator};
end
