# Weather snapshots

Frozen real days at the launch site, each a NOAA GFS forecast served by
Open-Meteo and saved with its provenance (review item ENV-18). A snapshot
gives the plant a real wind and atmosphere profile without network access,
and the same day can be flown again at any time.

| Snapshot | Valid hours (UTC) | 10 m wind at 09:00 / 12:00 / 15:00 MDT [m/s, from] | 700 hPa wind at 12:00 MDT |
| --- | --- | --- | --- |
| `spaceport-america-2024-06-17` | 14:00–23:00 | 1.3 from 201° / 4.0 from 206° / 9.3 from 209° | 7.0 m/s, 1720 m AGL |
| `spaceport-america-2024-06-18` | 14:00–23:00 | 1.9 from 165° / 4.2 from 198° / 7.2 from 200° | 5.5 m/s, 1720 m AGL |
| `spaceport-america-2024-06-19` | 14:00–23:00 | 2.1 from 360° / 1.7 from 171° / 5.3 from 207° | 4.8 m/s, 1780 m AGL |
| `spaceport-america-2024-06-20` | 14:00–23:00 | 7.6 from 147° / 9.0 from 142° / 8.4 from 138° | 10.9 m/s, 1808 m AGL |
| `spaceport-america-2024-06-21` | 14:00–23:00 | 4.9 from 163° / 6.6 from 151° / 4.0 from 141° | 9.6 m/s, 1798 m AGL |
| `spaceport-america-2024-06-22` | 14:00–23:00 | 2.2 from 148° / 0.8 from 285° / 0.8 from 195° | 1.2 m/s, 1810 m AGL |

All six are the week of the 2024 Spaceport America Cup (June 17–22, 2024),
at the IREC preset launch site (32.990254° N, 106.974998° W, 1400 m). The
competition moved to Midland, Texas, in 2025; days there need that site in
the vehicle settings first (review item ENV-07). The default time of each
snapshot is 18:00 UTC (12:00 MDT).

## Use

Before initialization (or in `rocketMonteCarloSettings`: `WeatherSource`,
`WeatherSnapshot`, `WeatherDateTimeUTC`):

```matlab
RocketWeatherSource = 'snapshot';
RocketWeatherSnapshot = 'spaceport-america-2024-06-20';
RocketWeatherForecastDateTimeUTC = '2024-06-20T21:00:00Z';   % optional, inside the valid hours
```

Clear these variables afterwards: they persist in the base workspace (ENV-04).
The snapshot's site must equal the launch site, otherwise initialization stops
with `RocketWeatherSnapshot:SiteMismatch`. A time between two hours is
interpolated as for a live forecast (`rocketWeatherForecastProfile`).

## Add a day

```matlab
saveRocketWeatherSnapshot('spaceport-america-2024-06-23', '2024-06-23T14:00', '2024-06-23T23:00', ...
    struct('Description','...', 'DefaultTimeUTC','2024-06-23T18:00'));
```

Past days come from Open-Meteo's
[Historical Forecast API](https://open-meteo.com/en/docs/historical-forecast-api)
(archive from about 2021), the next days from its
[forecast API](https://open-meteo.com/en/docs/gfs-api). The tool requests
exactly the variables of a live forecast (`rocketWeatherForecastFields`) and
writes the file only if it rebuilds the live profile exactly at its default
time and at both ends of the window. `tests/integration/checkRocketWeatherSnapshots.m`
checks every file here.

## File contents and licence

Each JSON file holds the request (site, endpoint, model, hours), the fetch
time, the default time, an attribution line and the provider's decoded
response. The data are from [Open-Meteo](https://open-meteo.com/en/licence),
licensed CC BY 4.0: "Weather data by Open-Meteo.com". Open-Meteo's terms limit
the free API to non-commercial use.

Limits of the data: about six pressure levels lie inside a 4 km flight (the
lowest few hundred metres rest on the 10 m wind and the 850 hPa level), a
global model grid does not resolve local terrain or gusts, and a forecast,
even a short-range archived one, is not a measured sounding.
