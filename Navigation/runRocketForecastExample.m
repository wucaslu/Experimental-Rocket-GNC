function out=runRocketForecastExample(dateTimeUTC)
%RUNROCKETFORECASTEXAMPLE Simulate using the latest or a specified UTC forecast.
% Input: optional ISO UTC date/time text or a timezone-aware datetime; omitted
% or empty uses the current UTC hour. Output: Simulink.SimulationOutput.
% Example: out=runRocketForecastExample('2026-10-12T15:30:00Z').
% The downloaded and validated snapshot is frozen for the complete run. A
% temporary SimulationInput initialization override preserves saved settings.
if nargin<1, dateTimeUTC=''; end
navigationDirectory=fileparts(mfilename('fullpath'));
addpath(fullfile(navigationDirectory,'RocketPlant'));
addpath(fullfile(navigationDirectory,'functions','aux_Rocket'));
Rocket=struct(); Weather=struct(); WeatherForecast=struct();
run(fullfile(navigationDirectory,'settings','rocketPlantSettings.m'));
run(fullfile(navigationDirectory,'settings','weatherSettings.m'));
run(fullfile(navigationDirectory,'settings','weatherForecastSettings.m'));
assert(WeatherForecast.Enabled,'RocketWeatherForecast:Disabled', ...
    'Enable forecasts in settings/weatherForecastSettings.m before running this example.');
WeatherForecast.DateTimeUTC=dateTimeUTC;
[Weather,WeatherForecastInfo]=rocketWeatherLoadForecast(Rocket,Weather,WeatherForecast);
% The parser records the resolved current hour as explicit UTC text. Reuse
% that value so a long compilation crossing an hour cannot change the input.
selectedUTC=WeatherForecastInfo.RequestedTimeUTC;
if ~bdIsLoaded('NavigationRocketPlant'), open_system('NavigationRocketPlant'); end
in=Simulink.SimulationInput('NavigationRocketPlant');
originalInitFcn=get_param('NavigationRocketPlant','InitFcn');
% Encode callback characters as numbers to preserve quotes and newlines.
% The resolved date has already passed the loader's strict UTC validation.
initCallback=sprintf('rocketWeatherForecastInitialize(char(%s),''%s'');', ...
    mat2str(double(originalInitFcn)),strrep(selectedUTC,'''',''''''));
in=in.setModelParameter('InitFcn',initCallback);
in=in.setModelParameter('FastRestart','off','LoadExternalInput','off');
out=sim(in);
resultsDirectory=fullfile(navigationDirectory,'RocketPlant','validation','forecast-example');
if ~isfolder(resultsDirectory), mkdir(resultsDirectory); end
save(fullfile(resultsDirectory,'simulation.mat'),'out','Rocket','Weather','WeatherForecastInfo');
end
