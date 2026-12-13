function [fields,levels] = rocketWeatherForecastFields()
%ROCKETWEATHERFORECASTFIELDS Hourly Open-Meteo variables the weather loaders request.
% Outputs: fields, cell row of variable names (surface pressure, 2 m
% temperature and humidity, 10 m wind, and temperature, humidity, wind
% speed/direction and geopotential height on each pressure level); levels,
% the pressure levels [hPa]. rocketWeatherForecastProfile reads the same
% variables. Shared by rocketWeatherLoadForecast and saveRocketWeatherSnapshot
% so a frozen snapshot holds exactly what a live request returns.
fields={'surface_pressure','temperature_2m','relative_humidity_2m', ...
    'wind_speed_10m','wind_direction_10m'};
levels=[1000 975 950 925 900 850 800 700 600 500 400 300 250 200 150 100 70 50 30];
for k=1:numel(levels)
    for stem={'temperature','relative_humidity','wind_speed', ...
            'wind_direction','geopotential_height'}
        fields{end+1}=sprintf('%s_%dhPa',stem{1},levels(k)); %#ok<AGROW>
    end
end
end
