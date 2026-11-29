function report = checkRocketWeatherForecast(outputDirectory)
%CHECKROCKETWEATHERFORECAST Independent forecast conversion/consumer checks.
% Input: optional output directory for rocket-weather-forecast-checks.json.
% Output: aggregate report with named results, metrics and UTC creation time.
% Uses synthetic Open-Meteo responses with independently prescribed geometric
% heights, exponential pressure and meteorological winds. No network, model
% edits or Simulink simulation is needed; existing weather consumers are used.
if nargin<1, outputDirectory=''; end
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath));
addpath(fullfile(navigationDirectory,'functions','aux_Rocket'));
names={'stationUnitsAndTimeInterpolation','geopotentialGeometryAndLogPressure', ...
    'cardinalAndCircularWind','lowerHydrostaticSupport','existingWeatherConsumers', ...
    'forecastFailures','belowSiteNullsAndRequiredUnits','hourSelectionAndInputContract'};
checks={@checkStation,@checkGeometry,@checkWind,@checkLowerSupport, ...
    @checkConsumers,@checkFailures,@checkBelowSite,@checkHourSelection};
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
    'CreatedUTC',char(datetime('now','TimeZone','UTC')),'Checks',results);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    filename=fullfile(outputDirectory,'rocket-weather-forecast-checks.json');
    file=fopen(filename,'w');
    assert(file>=0,'RocketWeatherForecastCheck:ReportFile','Cannot write %s.',filename);
    fileCleanup=onCleanup(@() fclose(file));
    fprintf(file,'%s\n',jsonencode(report,PrettyPrint=true));
end
assert(report.Passed,'RocketWeatherForecastCheck:Failed','Forecast checks failed: %s.', ...
    strjoin({results(~[results.Passed]).Name},', '));
end

function [response,time,R,W,levels,z]=fixture()
R=struct('Latitude',39*pi/180,'Longitude',-8*pi/180,'AltitudeMSL',901, ...
    'WindAltitude',[0;1000],'WindNED',zeros(2,3));
% Deliberately independent configuration: neither weatherSettings nor an
% initialization callback can fetch or overwrite this synthetic profile.
W=struct('UseProfile',0,'StationAltitudeMSL',901,'StationTemperatureK',280, ...
    'StationPressurePa',90000,'StationRelativeHumidity',0.5, ...
    'LapseRateOffset',0,'HumidityScaleHeight',1500, ...
    'ProfileMinAltitudeMSL',0,'ProfileMaxAltitudeMSL',20000,'ProfileStepAltitude',25, ...
    'WindAltitudeAGL',[0;1000],'WindNED',zeros(2,3), ...
    'GustEnabled',1,'GustRmsNED',[1;2;3],'GustFrequenciesHz',[0.1;0.2], ...
    'GustWeights',[1;0.5],'GustPhases',zeros(2,3),'GustStartTime',0,'GustRampTime',5, ...
    'DiscreteGustStartTime',10,'DiscreteGustDuration',20,'DiscreteGustPeakNED',[2;0;0]);
levels=[1000 975 950 925 900 850 800 700 600 500 400 300 250 200 150 100 70 50 30].';
% Prescribe pressure versus geometric altitude directly. This makes the
% log-pressure resampling oracle independent of the converter's knots.
z=-8000*log(levels/1013.25);
radius=6356766;
H=radius*z./(radius+z);
time=datetime(2026,10,11,12,30,0,'TimeZone','UTC');
response=struct('utc_offset_seconds',0,'elevation',R.AltitudeMSL, ...
    'hourly',struct(),'hourly_units',struct());
response.hourly.time={'2026-10-11T12:00','2026-10-11T13:00'};
response.hourly_units.time='iso8601';
siteP=1013.25*exp(-R.AltitudeMSL/8000);
siteC=285-0.002*R.AltitudeMSL-273.15;
response=addSeries(response,'surface_pressure',[siteP siteP+2],'hPa');
response=addSeries(response,'temperature_2m',[siteC siteC+4],'°C');
response=addSeries(response,'relative_humidity_2m',[40 60],'%');
response=addSeries(response,'wind_speed_10m',[10 10],'m/s');
response=addSeries(response,'wind_direction_10m',[350 10],'°');
for k=1:numel(levels)
    suffix=sprintf('_%dhPa',levels(k));
    tc=285-0.002*z(k)-273.15;
    response=addSeries(response,['geopotential_height' suffix],[H(k) H(k)],'m');
    response=addSeries(response,['temperature' suffix],[tc tc+4],'°C');
    response=addSeries(response,['relative_humidity' suffix],[40 60],'%');
    response=addSeries(response,['wind_speed' suffix],[10 10],'m/s');
    response=addSeries(response,['wind_direction' suffix],[350 10],'°');
end
end

function response=addSeries(response,name,values,unit)
response.hourly.(name)=values;
response.hourly_units.(name)=unit;
end

function metrics=checkStation()
[response,time,R,W]=fixture();
initial=W;
[W,metadata]=rocketWeatherForecastProfile(response,time,R,W);
expected=[101325*exp(-901/8000)+100;285-0.002*901+2;0.5];
actual=[W.StationPressurePa;W.StationTemperatureK;W.StationRelativeHumidity];
assert(max(abs(actual-expected))<1e-9, ...
    'RocketWeatherForecastCheck:Station','UTC interpolation or hPa/degC/percent conversion is wrong.');
station=find(W.ProfileAltitudeMSL==901);
assert(isscalar(station) && isequal([W.ProfilePressurePa(station); ...
    W.ProfileTemperatureK(station);W.ProfileRelativeHumidity(station)],actual), ...
    'RocketWeatherForecastCheck:Anchor','The surveyed site must be an exact atmospheric knot.');
assert(W.UseProfile==1 && W.StationAltitudeMSL==901 && ...
    strcmp(metadata.RequestedTimeUTC,'2026-10-11T12:30:00Z') && ...
    metadata.TimeInterpolationFraction==0.5 && abs(metadata.LatitudeDegrees-39)<1e-12 && ...
    abs(metadata.LongitudeDegrees+8)<1e-12 && ...
    isequal(W.GustRmsNED,initial.GustRmsNED) && ...
    isequal(W.DiscreteGustPeakNED,initial.DiscreteGustPeakNED), ...
    'RocketWeatherForecastCheck:Metadata','Source metadata, station datum or independent gust configuration changed.');
fields=fieldnames(W);
assert(all(cellfun(@(name) isnumeric(W.(name)) || islogical(W.(name)),fields)), ...
    'RocketWeatherForecastCheck:NumericWeather','Forecast metadata leaked into the numeric Weather configuration.');
metrics=struct('StationPressurePa',actual(1),'StationTemperatureK',actual(2), ...
    'StationRH',actual(3),'InterpolationFraction',metadata.TimeInterpolationFraction);
end

function metrics=checkGeometry()
[response,time,R,W,levels,z]=fixture();
[W,metadata]=rocketWeatherForecastProfile(response,time,R,W);
expectedZ=z(z>R.AltitudeMSL);
heightError=max(abs(W.WindAltitudeAGL(2:end)+R.AltitudeMSL-expectedZ));
pressureOracle=101325*exp(-W.ProfileMaxAltitudeMSL/8000);
pressureError=abs(W.ProfilePressurePa(end)-pressureOracle);
assert(heightError<1e-8 && pressureError<1e-8 && ...
    abs(W.ProfileTemperatureK(end)-(285-0.002*20000+2))<1e-10 && ...
    all(diff(W.ProfilePressurePa)<0) && all(diff(W.ProfileAltitudeMSL)>0) && ...
    W.ProfileAltitudeMSL(1)==896 && W.ProfileAltitudeMSL(end)==20000 && ...
    W.ProfileStepAltitude==25 && metadata.SourceMaxAltitudeMSL>20000 && ...
    isequal(metadata.PressureLevelsUsedHpa,levels(z>901)) && ...
    isequal(metadata.PressureLevelsIgnoredBelowSiteHpa,levels(z<=901)), ...
    'RocketWeatherForecastCheck:Geometry','Geopotential conversion, log-pressure interpolation, bounds or monotonicity is wrong.');
% A changing geopotential-height forecast must be interpolated before the
% nonlinear conversion. Using its two geometric endpoints gives another z.
response.hourly.geopotential_height_900hPa=[1000 1200];
[changed,~]=rocketWeatherForecastProfile(response,time,R,W);
expected900=6356766*1100/(6356766-1100);
geometryInterpolationError=abs(changed.WindAltitudeAGL(2)+901-expected900);
assert(geometryInterpolationError<1e-9, ...
    'RocketWeatherForecastCheck:HeightTime','Geopotential height must interpolate in UTC before geometric conversion.');
metrics=struct('GeometricHeightErrorM',heightError,'TopLogPressureErrorPa',pressureError, ...
    'HeightTimeInterpolationErrorM',geometryInterpolationError,'ProfileRows',numel(W.ProfileAltitudeMSL));
end

function metrics=checkWind()
[response,time,R,W,levels]=fixture();
directions=[0 90 180 270];
oracles=[-4 0 0;0 -4 0;4 0 0;0 4 0];
maximumError=0;
for k=1:numel(directions)
    data=response;
    data.hourly.wind_speed_10m=[4 4];
    data.hourly.wind_direction_10m=[directions(k) directions(k)];
    for j=1:numel(levels)
        data.hourly.(sprintf('wind_speed_%dhPa',levels(j)))=[4 4];
        data.hourly.(sprintf('wind_direction_%dhPa',levels(j)))=[directions(k) directions(k)];
    end
    converted=rocketWeatherForecastProfile(data,time,R,W);
    error=max(abs(converted.WindNED-oracles(k,:)),[],'all');
    maximumError=max(maximumError,error);
    assert(error<1e-12,'RocketWeatherForecastCheck:WindCardinal', ...
        'Meteorological FROM direction %g is not a NED velocity toward the correct cardinal direction.',directions(k));
end
data=response;
data.hourly.wind_speed_10m=[10 20];
data.hourly.wind_speed_700hPa=[10 20];
converted=rocketWeatherForecastProfile(data,time,R,W);
% Across 350/10 degrees, component interpolation points northward with a
% reduced speed. Unequal endpoint speeds give a small westward component.
expected=[-15*cosd(10);-5*sind(10);0];
groundError=norm(converted.WindNED(1,:).'-expected);
sourceHeight=-8000*log(700/1013.25)-901;
[~,level]=min(abs(converted.WindAltitudeAGL-sourceHeight));
levelError=norm(converted.WindNED(level,:).'-expected);
assert(groundError<1e-12 && levelError<1e-12 && ...
    converted.WindAltitudeAGL(1)==0 && all(converted.WindNED(:,3)==0), ...
    'RocketWeatherForecastCheck:WindCircular','Wind directions must interpolate as N/E vectors across north.');
metrics=struct('MaximumCardinalErrorMps',maximumError,'CircularGroundErrorMps',groundError, ...
    'CircularLevelErrorMps',levelError);
end

function metrics=checkLowerSupport()
[response,time,R,W,levels]=fixture();
response.hourly.relative_humidity_2m=[0 0];
for k=1:numel(levels)
    response.hourly.(sprintf('relative_humidity_%dhPa',levels(k)))=[0 0];
end
[W,metadata]=rocketWeatherForecastProfile(response,time,R,W);
radius=6356766;
deltaH=radius*901/(radius+901)-radius*896/(radius+896);
expected=W.StationPressurePa*exp(9.80665*deltaH/(287.05287*W.StationTemperatureK));
pressureError=abs(W.ProfilePressurePa(1)-expected);
[~,rho,p,~,T,RH]=rocketWeatherConditions(896,R,W,zeros(3,1));
assert(pressureError<1e-9 && p==W.ProfilePressurePa(1) && rho>0 && ...
    T==W.StationTemperatureK && RH==0 && ...
    metadata.LowerSupportExtensionM==5 && ...
    metadata.SurfaceWindReferenceHeightM==10 && metadata.SurfaceWindUsedAtGround && ...
    W.ProfileMinAltitudeMSL==896, ...
    'RocketWeatherForecastCheck:LowerSupport','The bounded lower hydrostatic support or ground-wind approximation is wrong.');
expectError(@() rocketWeatherConditions(895.999,R,W,zeros(3,1)), ...
    'RocketWeather:AltitudeOutsideProfile');
expectError(@() rocketWeatherConditions(20000.001,R,W,zeros(3,1)), ...
    'RocketWeather:AltitudeOutsideProfile');
metrics=struct('LowerHydrostaticErrorPa',pressureError,'SupportBelowSiteM',901-W.ProfileAltitudeMSL(1));
end

function metrics=checkConsumers()
[response,time,R,W]=fixture();
W=rocketWeatherForecastProfile(response,time,R,W);
gust=[1.2;-0.7;0.4];
[wind,rho,p,c,T,RH]=rocketWeatherConditions(20000,R,W,gust);
expectedP=101325*exp(-20000/8000);
expectedT=285-0.002*20000+2;
expectedRH=0.5;
e=expectedRH*611*10^(7.5*(expectedT-273.15)/(237.3+expectedT-273.15));
dry=(expectedP-e)/(287.05287*expectedT);
vapor=e/(461.5*expectedT);
expectedRho=dry+vapor;
waterMass=vapor/expectedRho;
Rmix=(1-waterMass)*287.05287+waterMass*461.5;
cp=(1-waterMass)*3.5*287.05287+waterMass*1850;
expectedSound=sqrt(cp/(cp-Rmix)*Rmix*expectedT);
windOracle=[-10*cosd(10);0;0]+gust;
errors=abs([rho;p;c;T;RH]-[expectedRho;expectedP;expectedSound;expectedT;expectedRH]);
assert(max(errors)<1e-8 && norm(wind-windOracle)<1e-12 && ...
    norm(rocketWeatherWind(901,R,W,gust)-windOracle)<1e-12, ...
    'RocketWeatherForecastCheck:Consumers','Existing weather interfaces disagree with converted physical units, moist-air mixture or explicit gust.');
metrics=struct('DensityErrorKgM3',errors(1),'PressureErrorPa',errors(2), ...
    'SoundSpeedErrorMps',errors(3),'WindErrorMps',norm(wind-windOracle));
end

function metrics=checkFailures()
[response,time,R,W]=fixture();
missing=response;
missing.hourly=rmfield(missing.hourly,'temperature_700hPa');
expectError(@() rocketWeatherForecastProfile(missing,time,R,W),'RocketWeatherForecast:MissingField');
badUnit=response;
badUnit.hourly_units.wind_speed_10m='km/h';
expectError(@() rocketWeatherForecastProfile(badUnit,time,R,W),'RocketWeatherForecast:InvalidUnits');
invalid=response;
invalid.hourly.temperature_700hPa=[NaN 0];
expectError(@() rocketWeatherForecastProfile(invalid,time,R,W),'RocketWeatherForecast:InvalidData');
malformed=response;
malformed.hourly.surface_pressure=[900 900 900];
expectError(@() rocketWeatherForecastProfile(malformed,time,R,W),'RocketWeatherForecast:InvalidData');
nonphysical=response;
nonphysical.hourly.geopotential_height_850hPa=response.hourly.geopotential_height_800hPa;
nonphysical.hourly.geopotential_height_800hPa=response.hourly.geopotential_height_850hPa;
expectError(@() rocketWeatherForecastProfile(nonphysical,time,R,W),'RocketWeatherForecast:InvalidProfile');
insufficient=response;
levels=[1000 975 950 925 900 850 800 700 600 500 400 300 250 200 150 100 70 50 30];
for k=1:numel(levels)
    z=-8000*log(levels(k)/1013.25)*0.6;
    H=6356766*z/(6356766+z);
    insufficient.hourly.(sprintf('geopotential_height_%dhPa',levels(k)))=[H H];
end
expectError(@() rocketWeatherForecastProfile(insufficient,time,R,W), ...
    'RocketWeatherForecast:InsufficientCoverage');
metrics=struct('RejectedCases',6);
end

function metrics=checkBelowSite()
[response,time,R,W,levels,z]=fixture();
below=levels(z<=901);
for k=1:numel(below)
    for prefix={'temperature','relative_humidity','wind_speed','wind_direction'}
        response.hourly.(sprintf('%s_%dhPa',prefix{1},below(k)))=[NaN NaN];
    end
end
[converted,metadata]=rocketWeatherForecastProfile(response,time,R,W);
assert(isequal(metadata.PressureLevelsIgnoredBelowSiteHpa,below) && ...
    all(isfinite(converted.ProfilePressurePa)) && ...
    all(converted.WindAltitudeAGL>=0) && all(diff(converted.WindAltitudeAGL)>0), ...
    'RocketWeatherForecastCheck:BelowSite','Terrain-buried null data must not enter above-site tables.');
missing=response;
missing.hourly_units=rmfield(missing.hourly_units,'temperature_1000hPa');
expectError(@() rocketWeatherForecastProfile(missing,time,R,W),'RocketWeatherForecast:MissingField');
badHeight=response;
badHeight.hourly.geopotential_height_1000hPa=[NaN NaN];
expectError(@() rocketWeatherForecastProfile(badHeight,time,R,W),'RocketWeatherForecast:InvalidData');
metrics=struct('IgnoredBelowSiteLevels',numel(below),'WindKnots',numel(converted.WindAltitudeAGL));
end

function metrics=checkHourSelection()
[response,time,R,W]=fixture();
first=datetime(2026,10,11,12,0,0,'TimeZone','UTC');
last=datetime(2026,10,11,13,0,0,'TimeZone','UTC');
response.hourly.time={'2026-10-11T12:00:00Z','2026-10-11T13:00:00Z'};
[atFirst,mFirst]=rocketWeatherForecastProfile(response,first,R,W);
[atLast,mLast]=rocketWeatherForecastProfile(response,last,R,W);
assert(atFirst.StationPressurePa==response.hourly.surface_pressure(1)*100 && ...
    atLast.StationPressurePa==response.hourly.surface_pressure(2)*100 && ...
    atFirst.StationTemperatureK==response.hourly.temperature_2m(1)+273.15 && ...
    atLast.StationTemperatureK==response.hourly.temperature_2m(2)+273.15 && ...
    mFirst.TimeInterpolationFraction==0 && mLast.TimeInterpolationFraction==0 && ...
    strcmp(mLast.BracketTimeUTC{1},mLast.BracketTimeUTC{2}), ...
    'RocketWeatherForecastCheck:Endpoints','Exact UTC hours must select their own sample, including the final hour.');
expectError(@() rocketWeatherForecastProfile(response,first-seconds(1),R,W), ...
    'RocketWeatherForecast:OutOfRange');
expectError(@() rocketWeatherForecastProfile(response,last+seconds(1),R,W), ...
    'RocketWeatherForecast:OutOfRange');
naive=datetime(2026,10,11,12,30,0);
expectError(@() rocketWeatherForecastProfile(response,naive,R,W), ...
    'RocketWeatherForecast:InvalidTime');
local=response;
local.utc_offset_seconds=3600;
expectError(@() rocketWeatherForecastProfile(local,time,R,W),'RocketWeatherForecast:InvalidTime');
duplicate=response;
duplicate.hourly.time={response.hourly.time{1},response.hourly.time{1}};
expectError(@() rocketWeatherForecastProfile(duplicate,time,R,W),'RocketWeatherForecast:InvalidTime');
nonNumeric=W;
nonNumeric.Source='forecast';
expectError(@() rocketWeatherForecastProfile(response,time,R,nonNumeric),'RocketWeatherForecast:InvalidInput');
% Missing values in a different, unselected hour cannot invalidate an exact
% available hour. They must still fail if used by temporal interpolation.
unselected=response;
unselected.hourly.temperature_700hPa(2)=NaN;
rocketWeatherForecastProfile(unselected,first,R,W);
expectError(@() rocketWeatherForecastProfile(unselected,time,R,W),'RocketWeatherForecast:InvalidData');
metrics=struct('EndpointSelections',2,'RejectedTimeOrInputCases',7);
end

function expectError(action,identifier)
try
    action();
catch exception
    assert(strcmp(exception.identifier,identifier), ...
        'RocketWeatherForecastCheck:UnexpectedError','Expected %s, received %s: %s', ...
        identifier,exception.identifier,exception.message);
    return
end
error('RocketWeatherForecastCheck:ExpectedError','Expected error %s was not raised.',identifier);
end
