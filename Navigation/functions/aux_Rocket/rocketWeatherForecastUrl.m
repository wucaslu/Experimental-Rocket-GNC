function url = rocketWeatherForecastUrl(endpoint)
%ROCKETWEATHERFORECASTURL Open-Meteo base URL of a forecast endpoint.
% endpoint: 'forecast' (live forecast) or 'historical-forecast' (archived
% past forecasts, same parameters and response; about 2021 onward).
% https://open-meteo.com/en/docs/gfs-api
% https://open-meteo.com/en/docs/historical-forecast-api
switch char(endpoint)
    case 'forecast'
        url='https://api.open-meteo.com/v1/forecast';
    case 'historical-forecast'
        url='https://historical-forecast-api.open-meteo.com/v1/forecast';
    otherwise
        error('RocketWeatherForecast:InvalidOptions', ...
            'Endpoint must be forecast or historical-forecast.');
end
end
