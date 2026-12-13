function report = checkRocketWeatherSnapshots(outputDirectory)
%CHECKROCKETWEATHERSNAPSHOTS Frozen real-day weather snapshots and loader options.
% Input: optional output directory for rocket-weather-snapshot-checks.json.
% Output: aggregate report with named results, metrics and UTC creation time.
% Checks every file in settings/weather_snapshots (review item ENV-18): its
% provenance fields, that its site is the default launch site, that it
% converts to a valid profile over its whole window, that the ground wind is
% the provider's 10 m wind turned from FROM-direction into NED velocity, that
% initialization selects it through RocketWeatherSource='snapshot', and the
% loader's time and site guards. Also checks rocketWeatherLoadForecast's
% Endpoint option: a cache saved before the option still matches live
% forecast requests, and historical requests use their own cache key.
% No network, model or Simulink simulation; the base workspace is not written.
if nargin<1, outputDirectory=''; end
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath)); %#ok<NASGU>
addpath(navigationDirectory, fullfile(navigationDirectory,'functions'), ...
    fullfile(navigationDirectory,'functions','aux_Rocket'), ...
    fullfile(navigationDirectory,'functions','aux_Motor'), ...
    fullfile(navigationDirectory,'settings'));
folder=fullfile(navigationDirectory,'settings','weather_snapshots');
files=dir(fullfile(folder,'*.json'));
assert(~isempty(files),'WeatherSnapshotCheck:NoSnapshots','No snapshots in %s.',folder);
[Rocket,Weather,Forecast]=defaultConfiguration(navigationDirectory);
names={'provenanceAndSite','profileOverTheWindow','groundWindIsTenMetreWind', ...
    'initializationSelectsSnapshot','timeAndSiteGuards','forecastEndpointCacheKeys'};
checks={@() checkProvenance(files,Rocket), ...
    @() checkProfiles(files,Rocket,Weather), ...
    @() checkGroundWind(files,Rocket,Weather), ...
    @() checkInitialization(files(1),navigationDirectory,Rocket,Weather,Forecast), ...
    @() checkGuards(files(1),Rocket,Weather,Forecast), ...
    @() checkEndpointCache(files(1),Rocket,Weather,Forecast)};
results=repmat(struct('Name','','Passed',false,'ElapsedSeconds',0, ...
    'Metrics',struct(),'Message',''),numel(checks),1);
for k=1:numel(checks)
    results(k).Name=names{k};
    started=tic;
    try
        results(k).Metrics=checks{k}();
        results(k).Passed=true;
        fprintf('PASS %s\n',names{k});
    catch exception
        results(k).Message=exception.message;
        fprintf('FAIL %s: %s\n',names{k},exception.message);
    end
    results(k).ElapsedSeconds=toc(started);
end
report=struct('Passed',all([results.Passed]), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'Snapshots',{{files.name}},'Checks',results);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    writelines(string(jsonencode(report,PrettyPrint=true)), ...
        fullfile(outputDirectory,'rocket-weather-snapshot-checks.json'));
end
assert(report.Passed,'WeatherSnapshotCheck:Failed', ...
    'Weather snapshot checks failed: %s.',strjoin({results(~[results.Passed]).Name},', '));
end

function [Rocket,Weather,Forecast]=defaultConfiguration(navigationDirectory)
% Default launch site, weather and forecast settings, in this workspace.
Rocket=struct(); Weather=struct(); WeatherForecast=struct(); %#ok<NASGU>
RocketParameterSet='irec'; %#ok<NASGU> consumed by the settings scripts
RocketScenario='irec-baseline'; %#ok<NASGU>
evalc('run(fullfile(navigationDirectory,''settings'',''rocketPlantSettings.m''))');
evalc('run(fullfile(navigationDirectory,''settings'',''weatherSettings.m''))');
evalc('run(fullfile(navigationDirectory,''settings'',''weatherForecastSettings.m''))');
Forecast=WeatherForecast;
end

function d=readSnapshot(file)
d=jsondecode(fileread(fullfile(file.folder,file.name)));
end

function metrics=checkProvenance(files,Rocket)
for k=1:numel(files)
    d=readSnapshot(files(k));
    [~,stem]=fileparts(files(k).name);
    assert(d.SchemaVersion==1 && strcmp(d.Name,stem) && ...
        any(strcmp(d.Endpoint,{'forecast','historical-forecast'})) && ...
        contains(d.Attribution,'Open-Meteo') && contains(d.Attribution,'CC BY 4.0') && ...
        strcmp(d.Generator,'Navigation/saveRocketWeatherSnapshot.m') && ...
        ~isempty(d.FetchedUTC) && isstruct(d.Response) && isfield(d.Response,'hourly'), ...
        'WeatherSnapshotCheck:Provenance','%s: incomplete provenance.',files(k).name);
    assert(abs(d.Site.LatitudeDeg-rad2deg(Rocket.Latitude))<1e-8 && ...
        abs(d.Site.LongitudeDeg-rad2deg(Rocket.Longitude))<1e-8 && ...
        abs(d.Site.ElevationMSL-Rocket.AltitudeMSL)<1e-6, ...
        'WeatherSnapshotCheck:Site','%s: not taken at the default launch site.',files(k).name);
end
metrics=struct('Snapshots',numel(files));
end

function metrics=checkProfiles(files,Rocket,Weather)
minTop=inf;
for k=1:numel(files)
    d=readSnapshot(files(k));
    times=datetime(string(d.Response.hourly.time),'InputFormat','yyyy-MM-dd''T''HH:mm','TimeZone','UTC');
    for t=[times(1) utc(d.DefaultTimeUTC) times(end) times(1)+(times(end)-times(1))/3]
        W=rocketWeatherForecastProfile(d.Response,t,Rocket,Weather);
        rocketWeatherValidateConfig(W,true);
        minTop=min(minTop,W.ProfileAltitudeMSL(end)-Rocket.AltitudeMSL);
        assert(W.WindAltitudeAGL(1)==0 && numel(W.WindAltitudeAGL)>=6, ...
            'WeatherSnapshotCheck:Profile','%s: too few wind knots.',files(k).name);
    end
end
% The highest dispersed IREC apogee is about 3700 m AGL (ENV-06).
assert(minTop>=6000,'WeatherSnapshotCheck:Profile', ...
    'A snapshot profile ends %.0f m above the site, below 6000 m.',minTop);
metrics=struct('LowestProfileTopAGL_M',minTop);
end

function metrics=checkGroundWind(files,Rocket,Weather)
worst=0;
for k=1:numel(files)
    d=readSnapshot(files(k));
    t=utc(d.DefaultTimeUTC);
    W=rocketWeatherForecastProfile(d.Response,t,Rocket,Weather);
    times=datetime(string(d.Response.hourly.time),'InputFormat','yyyy-MM-dd''T''HH:mm','TimeZone','UTC');
    i=find(times==t,1);
    speed=d.Response.hourly.wind_speed_10m(i);
    from=d.Response.hourly.wind_direction_10m(i);
    expected=-speed*[cosd(from) sind(from) 0];   % air moving TOWARD North/East/Down
    worst=max(worst,norm(W.WindNED(1,:)-expected));
end
assert(worst<1e-9,'WeatherSnapshotCheck:GroundWind', ...
    'Ground wind differs from the 10 m wind by %.3g m/s.',worst);
metrics=struct('WorstDifferenceMps',worst);
end

function metrics=checkInitialization(file,navigationDirectory,Rocket,Weather,Forecast)
[~,name]=fileparts(file.name);
% rocketPlantMain then builds the Dryden field on the loaded wind (ENV-13;
% light turbulence by default since 2026-12-11).
direct=rocketWeatherTurbulence(rocketWeatherLoadSnapshot(Rocket,Weather,Forecast,name));
[Weather2,info]=initialize(navigationDirectory,name);
assert(isequaln(direct,Weather2) && strcmp(info.SnapshotName,name) && ...
    strcmp(info.Source,'Open-Meteo snapshot'), ...
    'WeatherSnapshotCheck:Initialization','rocketPlantMain did not load snapshot %s as the loader does.',name);
metrics=struct('Snapshot',name,'WindKnots',numel(Weather2.WindAltitudeAGL));
end

function [Weather,WeatherForecastInfo]=initialize(navigationDirectory,name)
RocketWeatherSource='snapshot'; %#ok<NASGU> consumed by rocketPlantMain
RocketWeatherSnapshot=name; %#ok<NASGU>
evalc('run(fullfile(navigationDirectory,''rocketPlantMain.m''))');
end

function metrics=checkGuards(file,Rocket,Weather,Forecast)
[~,name]=fileparts(file.name);
d=readSnapshot(file);
times=datetime(string(d.Response.hourly.time),'InputFormat','yyyy-MM-dd''T''HH:mm','TimeZone','UTC');
inside=times(1)+minutes(150);
inside.Format='yyyy-MM-dd''T''HH:mm:ss''Z''';
Forecast.DateTimeUTC=char(inside);
[W,info]=rocketWeatherLoadSnapshot(Rocket,Weather,Forecast,name);
assert(info.TimeInterpolationFraction==0.5 && strcmp(info.RequestedTimeUTC,char(inside)), ...
    'WeatherSnapshotCheck:Time','Half-hour request was not interpolated between hours.');
rocketWeatherValidateConfig(W,true);
outside=times(end)+hours(1);
outside.Format='yyyy-MM-dd''T''HH:mm:ss''Z''';
Forecast.DateTimeUTC=char(outside);
expectFailure(@() rocketWeatherLoadSnapshot(Rocket,Weather,Forecast,name));
Forecast.DateTimeUTC='';
moved=Rocket; moved.AltitudeMSL=Rocket.AltitudeMSL+100;
expectFailure(@() rocketWeatherLoadSnapshot(moved,Weather,Forecast,name), ...
    'RocketWeatherSnapshot:SiteMismatch');
expectFailure(@() rocketWeatherLoadSnapshot(Rocket,Weather,Forecast,'no-such-day'), ...
    'RocketWeatherSnapshot:Missing');
metrics=struct('InterpolatedTimeUTC',char(inside));
end

function metrics=checkEndpointCache(file,Rocket,Weather,Forecast)
% A cache written before the Endpoint option (no Endpoint in its request)
% must still serve live-forecast requests offline; a historical request
% must not reuse it.
d=readSnapshot(file);
cacheFile=[tempname '.mat'];
cleanup=onCleanup(@() deleteIfPresent(cacheFile)); %#ok<NASGU>
request=struct('SchemaVersion',1,'LatitudeDeg',rad2deg(Rocket.Latitude), ...
    'LongitudeDeg',rad2deg(Rocket.Longitude),'ElevationMSL',Rocket.AltitudeMSL, ...
    'Model',char(Forecast.Model));
ForecastCache=struct('Request',request,'Response',d.Response, ...
    'FetchedUTC',datetime('now','TimeZone','UTC')); %#ok<NASGU>
save(cacheFile,'ForecastCache');
Forecast.CacheFile=cacheFile;
Forecast.CacheMode='cache';
Forecast.DateTimeUTC=d.DefaultTimeUTC;
Forecast.Endpoint='forecast';
[fromCache,info]=rocketWeatherLoadForecast(Rocket,Weather,Forecast);
frozen=rocketWeatherForecastProfile(d.Response,utc(d.DefaultTimeUTC),Rocket,Weather);
assert(info.FromCache && strcmp(info.Endpoint,'forecast') && isequaln(fromCache,frozen), ...
    'WeatherSnapshotCheck:CacheKey','An Endpoint-less cache no longer serves forecast requests.');
noEndpoint=rmfield(Forecast,'Endpoint');
assert(isequaln(rocketWeatherLoadForecast(Rocket,Weather,noEndpoint),frozen), ...
    'WeatherSnapshotCheck:CacheKey','Settings without Endpoint behave differently.');
Forecast.Endpoint='historical-forecast';
expectFailure(@() rocketWeatherLoadForecast(Rocket,Weather,Forecast), ...
    'RocketWeatherForecast:UnavailableCache');
Forecast.Endpoint='archive';
expectFailure(@() rocketWeatherLoadForecast(Rocket,Weather,Forecast), ...
    'RocketWeatherForecast:InvalidOptions');
metrics=struct('EndpointlessCacheReused',true);
end

function t=utc(text)
t=datetime(erase(string(text),'Z'),'InputFormat','yyyy-MM-dd''T''HH:mm:ss','TimeZone','UTC');
end

function expectFailure(action,identifier)
failed=false;
try
    action();
catch exception
    failed=true;
    if nargin>1
        assert(strcmp(exception.identifier,identifier),'WeatherSnapshotCheck:WrongError', ...
            'Expected %s, got %s: %s',identifier,exception.identifier,exception.message);
    end
end
assert(failed,'WeatherSnapshotCheck:ExpectedFailure','An invalid request was accepted.');
end

function deleteIfPresent(file)
if isfile(file), delete(file); end
end
