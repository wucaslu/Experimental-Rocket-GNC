function metadata=refreshRocketWeatherForecast(dateTimeUTC)
%REFRESHROCKETWEATHERFORECAST Download the latest weather or a specified UTC time.
% Input: optional ISO UTC text or a timezone-aware datetime; omitted/empty uses
% the current UTC hour. Output: metadata describing the validated saved forecast.
% Example: refreshRocketWeatherForecast('2026-10-12T15:30:00Z').
% The saved cache is consumed when rocketPlantMain selects forecast weather
% (RocketWeatherSource='forecast'); Calisto otherwise replays its notebook.
if nargin<1, dateTimeUTC=''; end
navigationDirectory=fileparts(fileparts(fileparts(mfilename('fullpath'))));

Rocket=struct(); Weather=struct(); WeatherForecast=struct();
run(fullfile(navigationDirectory,'config','vehicles','rocketPlantSettings.m'));
run(fullfile(navigationDirectory,'config','environment','weatherSettings.m'));
run(fullfile(navigationDirectory,'config','environment','weatherForecastSettings.m'));
WeatherForecast.Enabled=1;
WeatherForecast.CacheMode='refresh';
WeatherForecast.DateTimeUTC=dateTimeUTC;
[~,metadata]=rocketWeatherLoadForecast(Rocket,Weather,WeatherForecast);
disp(metadata);
end
