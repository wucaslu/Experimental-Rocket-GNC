function info = saveRocketWeatherSnapshot(name,firstHourUTC,lastHourUTC,options)
%SAVEROCKETWEATHERSNAPSHOT Freeze an Open-Meteo upper-air forecast as a named file.
% info = saveRocketWeatherSnapshot(NAME,FIRSTHOURUTC,LASTHOURUTC,OPTIONS)
% downloads hourly GFS weather (the variables of rocketWeatherForecastFields)
% for the launch site between two whole UTC hours, checks that it converts
% to a valid profile, and writes settings/weather_snapshots/NAME.json. Fly it
% with RocketWeatherSource='snapshot' and RocketWeatherSnapshot=NAME (review
% item ENV-18); RocketWeatherForecastDateTimeUTC picks a time inside the hours.
% Inputs:
%   NAME: lowercase letters, digits and hyphens.
%   FIRSTHOURUTC, LASTHOURUTC: 'YYYY-MM-DDTHH:00' UTC, at least one hour apart.
%   OPTIONS (optional struct):
%     Endpoint: 'auto' (default: 'historical-forecast' when the last hour is
%       more than two days old, otherwise 'forecast'), 'forecast' or
%       'historical-forecast'.
%     DefaultTimeUTC: time used when none is given (default: the hour nearest
%       the middle of the window).
%     Site: struct LatitudeDeg, LongitudeDeg, ElevationMSL (default: the IREC
%       preset launch site of settings/rocketPlantSettings.m).
%     Model ('gfs_seamless'), Description (''), TimeoutSeconds (120),
%     Overwrite (false).
% Output: info, the written metadata (without the response).
% The data are Open-Meteo's (CC BY 4.0, https://open-meteo.com/en/licence);
% the file records the attribution. Network access happens only here.
if nargin<4, options=struct(); end
navigationDirectory=fileparts(mfilename('fullpath'));
addpath(fullfile(navigationDirectory,'functions'), ...
    fullfile(navigationDirectory,'functions','aux_Rocket'), ...
    fullfile(navigationDirectory,'functions','aux_Motor'), ...
    fullfile(navigationDirectory,'settings'));
o=struct('Endpoint','auto','DefaultTimeUTC','','Site',[],'Model','gfs_seamless', ...
    'Description','','TimeoutSeconds',120,'Overwrite',false);
for f=fieldnames(options).'
    o.(f{1})=options.(f{1});
end
assert(~isempty(regexp(char(name),'^[a-z0-9][a-z0-9-]*$','once')), ...
    'RocketWeatherSnapshot:InvalidName','Snapshot names use lowercase letters, digits and hyphens.');
first=hourTime(firstHourUTC);
last=hourTime(lastHourUTC);
assert(last>first,'RocketWeatherSnapshot:InvalidTime','The last hour must follow the first.');
if isempty(o.DefaultTimeUTC)
    defaultTime=first+hours(round(hours(last-first)/2));
else
    defaultTime=hourTime(o.DefaultTimeUTC);
end
assert(defaultTime>=first && defaultTime<=last,'RocketWeatherSnapshot:InvalidTime', ...
    'DefaultTimeUTC must lie inside the snapshot hours.');
endpoint=char(o.Endpoint);
if strcmp(endpoint,'auto')
    if last<datetime('now','TimeZone','UTC')-days(2)
        endpoint='historical-forecast';
    else
        endpoint='forecast';
    end
end
% Launch site and weather defaults, as initialization would build them.
[Rocket,Weather]=siteConfiguration(navigationDirectory);
if ~isempty(o.Site)
    Rocket.Latitude=deg2rad(o.Site.LatitudeDeg);
    Rocket.Longitude=deg2rad(o.Site.LongitudeDeg);
    Rocket.AltitudeMSL=o.Site.ElevationMSL;
    Weather.StationAltitudeMSL=Rocket.AltitudeMSL;
end
site=struct('LatitudeDeg',rad2deg(Rocket.Latitude),'LongitudeDeg',rad2deg(Rocket.Longitude), ...
    'ElevationMSL',Rocket.AltitudeMSL);
file=fullfile(navigationDirectory,'settings','weather_snapshots',[char(name) '.json']);
assert(o.Overwrite || ~isfile(file),'RocketWeatherSnapshot:Exists', ...
    'Snapshot %s exists; set Overwrite to replace it.',file);
first.Format='yyyy-MM-dd''T''HH:mm';
last.Format=first.Format;
response=webread(rocketWeatherForecastUrl(endpoint), ...
    'latitude',site.LatitudeDeg,'longitude',site.LongitudeDeg, ...
    'elevation',site.ElevationMSL,'models',char(o.Model), ...
    'hourly',strjoin(rocketWeatherForecastFields(),','),'temperature_unit','celsius', ...
    'wind_speed_unit','ms','timezone','GMT','timeformat','iso8601', ...
    'start_hour',char(first),'end_hour',char(last), ...
    weboptions('Timeout',o.TimeoutSeconds));
fetched=datetime('now','TimeZone','UTC');
defaultTime.Format='yyyy-MM-dd''T''HH:mm:ss''Z''';
info=struct('SchemaVersion',1,'Name',char(name),'Description',char(o.Description), ...
    'Site',site,'Endpoint',endpoint,'Model',char(o.Model), ...
    'FirstHourUTC',char(first),'LastHourUTC',char(last), ...
    'DefaultTimeUTC',char(defaultTime), ...
    'FetchedUTC',char(string(fetched,'yyyy-MM-dd''T''HH:mm:ss''Z''')), ...
    'Generator','Navigation/saveRocketWeatherSnapshot.m', ...
    'Attribution',['Weather data by Open-Meteo.com (CC BY 4.0, https://open-meteo.com/en/licence), ' ...
        'NOAA GFS through the ' char(o.Model) ' model of the ' endpoint ' API']);
document=info;
document.Response=response;
text=jsonencode(document);
% The file must rebuild exactly the profile the live response gives, at
% the default time and at both ends of the window.
decoded=jsondecode(text);
for t=[defaultTime first last]
    t.TimeZone='UTC';
    live=rocketWeatherForecastProfile(response,t,Rocket,Weather);
    frozen=rocketWeatherForecastProfile(decoded.Response,t,Rocket,Weather);
    assert(isequaln(live,frozen),'RocketWeatherSnapshot:RoundTrip', ...
        'The encoded snapshot does not reproduce the live profile at %s.',char(t));
end
folder=fileparts(file);
if ~isfolder(folder), mkdir(folder); end
fid=fopen(file,'w');
assert(fid>=0,'RocketWeatherSnapshot:Write','Cannot write %s.',file);
fwrite(fid,text,'char');
fclose(fid);
fprintf('Saved %s (%s, %s to %s UTC, %d bytes).\n',file,endpoint,char(first),char(last),numel(text));
end

function t=hourTime(value)
t=datetime(erase(string(value),'Z'),'InputFormat','yyyy-MM-dd''T''HH:mm','TimeZone','UTC');
assert(isscalar(t) && ~isnat(t) && minute(t)==0, ...
    'RocketWeatherSnapshot:InvalidTime','Use whole UTC hours, YYYY-MM-DDTHH:00.');
end

function [Rocket,Weather]=siteConfiguration(navigationDirectory)
% The default (IREC) launch site and weather settings, in this workspace.
Rocket=struct(); Weather=struct(); %#ok<NASGU>
RocketParameterSet='irec'; %#ok<NASGU> consumed by the settings scripts
RocketScenario='irec-baseline'; %#ok<NASGU>
evalc('run(fullfile(navigationDirectory,''settings'',''rocketPlantSettings.m''))');
evalc('run(fullfile(navigationDirectory,''settings'',''weatherSettings.m''))');
end
