function [Weather,metadata] = rocketWeatherLoadSnapshot(Rocket,Weather,Forecast,snapshot)
%ROCKETWEATHERLOADSNAPSHOT Weather profile from a frozen Open-Meteo snapshot.
% Inputs: Rocket, numeric vehicle configuration with launch latitude/longitude
%   [rad] and AltitudeMSL [m]; Weather, existing numeric weather configuration;
%   Forecast, the weatherForecastSettings struct (only DateTimeUTC is read:
%   empty selects the snapshot's DefaultTimeUTC, otherwise ISO UTC text or a
%   timezone-aware datetime inside the snapshot's hours); snapshot, a name in
%   data/weather/snapshots (without .json) or a path to a snapshot file.
% Outputs: Weather and metadata exactly as rocketWeatherLoadForecast builds
%   them from a live response (rocketWeatherForecastProfile), plus snapshot
%   provenance. No network access; the snapshot's site must equal the launch
%   site (review item ENV-18). Snapshots are written by
%   saveRocketWeatherSnapshot.m and hold the provider's decoded response.
file=snapshotFile(snapshot);
document=jsondecode(fileread(file));
required={'SchemaVersion','Name','Site','Endpoint','Model','DefaultTimeUTC', ...
    'FetchedUTC','Attribution','Response'};
assert(isstruct(document) && isscalar(document) && all(isfield(document,required)) && ...
    document.SchemaVersion==1 && isstruct(document.Response), ...
    'RocketWeatherSnapshot:InvalidFile','Weather snapshot %s is incomplete.',file);
site=document.Site;
assert(abs(rad2deg(Rocket.Latitude)-site.LatitudeDeg)<1e-8 && ...
    abs(rad2deg(Rocket.Longitude)-site.LongitudeDeg)<1e-8 && ...
    abs(Rocket.AltitudeMSL-site.ElevationMSL)<1e-6, ...
    'RocketWeatherSnapshot:SiteMismatch', ...
    'Snapshot %s was taken for %.6f, %.6f deg, %.1f m; the launch site differs.', ...
    document.Name,site.LatitudeDeg,site.LongitudeDeg,site.ElevationMSL);
value=document.DefaultTimeUTC;
if isfield(Forecast,'DateTimeUTC') && ~(ischar(Forecast.DateTimeUTC) && isempty(Forecast.DateTimeUTC)) ...
        && ~(isstring(Forecast.DateTimeUTC) && strlength(Forecast.DateTimeUTC)==0)
    value=Forecast.DateTimeUTC;
end
requestedTime=snapshotTime(value);
[Weather,metadata]=rocketWeatherForecastProfile(document.Response,requestedTime,Rocket,Weather);
metadata.Source='Open-Meteo snapshot';
metadata.Enabled=true;
metadata.SnapshotName=document.Name;
metadata.SnapshotFile=file;
metadata.Endpoint=document.Endpoint;
metadata.Model=document.Model;
metadata.RequestedLatitudeDeg=site.LatitudeDeg;
metadata.RequestedLongitudeDeg=site.LongitudeDeg;
metadata.FetchedUTC=document.FetchedUTC;
metadata.Attribution=document.Attribution;
metadata.FromCache=true;
end

function file=snapshotFile(snapshot)
assert((ischar(snapshot) && isrow(snapshot)) || (isstring(snapshot) && isscalar(snapshot)), ...
    'RocketWeatherSnapshot:InvalidName','Give a snapshot name or file path.');
snapshot=char(snapshot);
if isfile(snapshot)
    file=snapshot;
    return
end
assert(~isempty(regexp(snapshot,'^[a-z0-9][a-z0-9-]*$','once')), ...
    'RocketWeatherSnapshot:InvalidName','Snapshot names use lowercase letters, digits and hyphens.');
navigationDirectory=fileparts(fileparts(fileparts(fileparts(mfilename('fullpath')))));
file=fullfile(navigationDirectory,'data','weather','snapshots',[snapshot '.json']);
assert(isfile(file),'RocketWeatherSnapshot:Missing','No weather snapshot %s.',file);
end

function t=snapshotTime(value)
if isa(value,'datetime')
    assert(isscalar(value) && ~isnat(value) && ~isempty(value.TimeZone), ...
        'RocketWeatherSnapshot:InvalidTime','The datetime must have an explicit timezone.');
    t=value;
    t.TimeZone='UTC';
    return
end
value=erase(string(value),'Z');
assert(isscalar(value) && ~isempty(regexp(value,'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?$','once')), ...
    'RocketWeatherSnapshot:InvalidTime','Use YYYY-MM-DDTHH:MM:SSZ in UTC.');
if strlength(value)==16, format='yyyy-MM-dd''T''HH:mm';
else, format='yyyy-MM-dd''T''HH:mm:ss'; end
t=datetime(value,'InputFormat',format,'TimeZone','UTC');
end
