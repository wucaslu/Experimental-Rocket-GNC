function report = checkRocketDispersionOptions(outputDirectory)
%CHECKROCKETDISPERSIONOPTIONS Dryden turbulence (ENV-13), thrust misalignment (ENV-15), the magnetic anomaly (ENV-08) and the sensor temperature (SEN-21).
% report = checkRocketDispersionOptions() runs the checks without the model;
% report = checkRocketDispersionOptions(outputDirectory) also writes a JSON
% report there. It initializes the default (IREC) variables once with
% rocketPlantMain in this function's workspace; no model is opened or saved.
% Checks:
%   turbulenceOff        light by default; W20 = 0 gives the placeholder and the exact previous wind
%   turbulenceFormulas   scale lengths and intensities against MIL-F-8785C (MathWorks)
%   turbulenceStatistics a long field: sigma and the correlation at one scale length
%   turbulenceSeedAxes   same seed reproduces, another differs; u follows the mean wind
%   turbulenceLookup     direct-index lookup equals linear interpolation; wind sums
%   monteCarloEffectStreams  each optional effect has its own random stream (INT-09):
%                        switching any one changes no other draw; the turbulence
%                        seed is renewed only with RandomizeNoiseSeeds (INT-08)
%   misalignmentGeometry tilt angle and lateral offset as drawn; mode-1 guard and skip
%   magneticAnomaly      own stream, per-axis sigma, reaches Environment.IGRF; zero = off
%   sensorThermal        on by default; offset and coefficients from their own stream, routed to Sensor
%   campaignSummary      summary.json describes what the campaign sampled and agrees with
%                        the manifest's draws (INT-12)
if nargin<1, outputDirectory=''; end
navigationDirectory=fileparts(fileparts(fileparts(mfilename('fullpath'))));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath)); %#ok<NASGU>
nominal=nominalSnapshot(navigationDirectory);
names={'turbulenceOff','turbulenceFormulas','turbulenceStatistics','turbulenceSeedAxes', ...
    'turbulenceLookup','monteCarloEffectStreams','misalignmentGeometry','magneticAnomaly','sensorThermal', ...
    'campaignSummary'};
checks={@() checkOff(nominal),@() checkFormulas(nominal),@() checkStatistics(nominal), ...
    @() checkSeedAxes(nominal),@() checkLookup(nominal),@() checkEffectStreams(nominal), ...
    @() checkGeometry(nominal),@() checkMagneticAnomaly(nominal),@() checkSensorThermal(nominal), ...
    @() checkCampaignSummary(nominal)};
results=repmat(struct('Name','','Passed',false,'ElapsedSeconds',0,'Metrics',struct(),'Message',''),numel(checks),1);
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
    fid=fopen(fullfile(outputDirectory,'rocket-dispersion-options-checks.json'),'w');
    fwrite(fid,jsonencode(report,'PrettyPrint',true)); fclose(fid);
end
assert(report.Passed,'DispersionCheck:Failed','Dispersion option checks failed: %s.', ...
    strjoin({results(~[results.Passed]).Name},', '));
end

function vars=nominalSnapshot(navigationDirectory)
required={'Rocket','RocketInitialState','Weather','Airbrake','AirbrakeInitialState', ...
    'CdLookup','Sensor','MEKF','Environment','GNSSConfig','GNSSInitialState', ...
    'GNSSReceiverStateBus','LLA0','stationaryTime','marginTime','P0','q0','p0', ...
    'v0','ba0','bg0','pressure0','g0','NavCalibration'};
evalc('run(fullfile(navigationDirectory,''scripts'',''initialization'',''rocketPlantMain.m''))');

vars=struct();
for k=1:numel(required), vars.(required{k})=eval(required{k}); end
end

function W=withTurbulence(W,w20,seed)
W.TurbulenceW20=w20;
W.TurbulenceSeed=seed;
W=rocketWeatherTurbulence(W);
end

function metrics=checkOff(nominal)
% Light turbulence is on by default since 2026-12-11; W20 = 0 must still
% give the placeholder and exactly the wind before ENV-13.
W=nominal.Weather;
assert(abs(W.TurbulenceW20-15*1852/3600)<1e-12 && ...
    size(W.TurbulenceNED,1)==numel(0:W.TurbulenceStepM:W.TurbulenceTopAGL), ...
    'DispersionCheck:Default','The default weather must carry light turbulence (W20 = 15 kt) and its field.');
W=withTurbulence(W,0,W.TurbulenceSeed);
assert(isequal(W.TurbulenceNED,zeros(2,3)), ...
    'DispersionCheck:Off','W20 = 0 must give the 2x3 placeholder.');
bare=rmfield(W,{'TurbulenceW20','TurbulenceSeed','TurbulenceStepM','TurbulenceTopAGL','TurbulenceNED'});
heights=(-10:7.3:5000).';
gust=[0.3;-0.2;0.05];
worst=0;
for k=1:numel(heights)
    h=nominal.Rocket.AltitudeMSL+heights(k);
    a=rocketWeatherWind(h,nominal.Rocket,W,gust);
    b=rocketWeatherWind(h,nominal.Rocket,bare,gust);
    worst=max(worst,max(abs(a-b)));
end
assert(worst==0,'DispersionCheck:Off','W20 = 0 changed the wind by %.3g m/s.',worst);
metrics=struct('HeightsCompared',numel(heights),'WorstDifferenceMps',worst);
end

function metrics=checkFormulas(nominal)
w20=15*0.514444;                                % light turbulence, 15 kt
[~,info]=rocketWeatherTurbulence(withTurbulence(nominal.Weather,w20,3));
ft=0.3048; sw=0.1*w20;
cases=[6.0 150 457.2 609.6 2000];               % [m]: 19.7 ft, 492 ft, 1500 ft, 2000 ft, 6562 ft
worst=0;
for h=cases
    k=find(abs(info.HeightAGL-h)<1e-9,1);
    if isempty(k), k=find(info.HeightAGL>=h,1); h=info.HeightAGL(k); end
    hf=max(h/ft,10);
    if hf<=1000
        s=0.177+0.000823*hf;
        L=[hf/s^1.2, hf/s^1.2, hf]*ft; sig=[sw/s^0.4, sw/s^0.4, sw];
    elseif hf>=2000
        L=1750*ft*[1 1 1]; sig=sw*[1 1 1];
    else
        b=(hf-1000)/1000; s=0.177+0.000823*1000;
        L=((1-b)*[1000/s^1.2, 1000/s^1.2, 1000]+b*1750)*ft;
        sig=(1-b)*[sw/s^0.4, sw/s^0.4, sw]+b*sw;
    end
    worst=max(worst,max(abs([info.ScaleM(k,:)-L, info.SigmaMps(k,:)-sig]./[L sig])));
end
assert(worst<1e-12,'DispersionCheck:Formulas','Scale/intensity relative error %.3g.',worst);
k=find(info.HeightAGL>=6,1);
metrics=struct('RelativeError',worst,'SigmaAt6mMps',info.SigmaMps(k,:),'ScaleAt6mM',info.ScaleM(k,:), ...
    'SigmaAbove2000ftMps',info.SigmaMps(end,:),'ScaleAbove2000ftM',info.ScaleM(end,:));
end

function metrics=checkStatistics(nominal)
w20=15*0.514444; sw=0.1*w20;
W=nominal.Weather; W.TurbulenceTopAGL=200000;  % 400k rows; constant L above 610 m
[W,info]=rocketWeatherTurbulence(withTurbulence(W,w20,11));
keep=info.HeightAGL>=1000;
F=W.TurbulenceNED(keep,:);
L=info.ScaleM(end,1);
lag=round(L/W.TurbulenceStepM);
sigma=std(F,1,1);
corr=zeros(1,3);
for a=1:3
    x=F(:,a)-mean(F(:,a));
    corr(a)=sum(x(1:end-lag).*x(1+lag:end))/sum(x.^2);
end
expected=[exp(-1), 0.5*exp(-1), 0.5*exp(-1)];   % Dryden u; v and w
assert(all(abs(sigma/sw-1)<0.08),'DispersionCheck:Sigma', ...
    'Field sigma %s against %.3f m/s.',mat2str(sigma,3),sw);
assert(all(abs(corr-expected)<0.12),'DispersionCheck:Correlation', ...
    'Correlation at one scale length %s against %s.',mat2str(corr,3),mat2str(expected,3));
metrics=struct('SigmaMps',sigma,'ExpectedSigmaMps',sw,'CorrelationAtL',corr, ...
    'ExpectedCorrelation',expected,'ScaleLengthM',L,'ScaleLengths',sum(keep)*W.TurbulenceStepM/L);
end

function metrics=checkSeedAxes(nominal)
w20=15*0.514444;
calm=nominal.Weather;
a=withTurbulence(calm,w20,5); b=withTurbulence(calm,w20,5); c=withTurbulence(calm,w20,6);
assert(isequal(a.TurbulenceNED,b.TurbulenceNED) && max(abs(a.TurbulenceNED(:)-c.TurbulenceNED(:)))>0, ...
    'DispersionCheck:Seed','The same seed must reproduce the field and another seed must change it.');
east=calm; east.WindNED(:,1)=0; east.WindNED(:,2)=5; east.WindNED(:,3)=0;
calmZero=calm; calmZero.WindNED(:)=0;
[e,infoE]=rocketWeatherTurbulence(withTurbulence(east,w20,5));
z=withTurbulence(calmZero,w20,5);
% Heading 90 deg: u (North when calm) turns East, v (East) turns South.
d=max(abs([e.TurbulenceNED(:,2)-z.TurbulenceNED(:,1); ...
    e.TurbulenceNED(:,1)+z.TurbulenceNED(:,2); e.TurbulenceNED(:,3)-z.TurbulenceNED(:,3)]));
assert(abs(infoE.HeadingRad-pi/2)<1e-12 && d<1e-12, ...
    'DispersionCheck:Axes','The longitudinal axis does not follow the mean wind at 20 ft (%.3g).',d);
metrics=struct('RotationErrorMps',d,'HeadingEastRad',infoE.HeadingRad);
end

function metrics=checkLookup(nominal)
w20=30*0.514444;
W=withTurbulence(nominal.Weather,w20,7);
grid=(0:W.TurbulenceStepM:W.TurbulenceTopAGL).';
stream=RandStream('Threefry','Seed',1);
heights=[-5; 0; W.TurbulenceTopAGL+3; 13.37; 1e4*rand(stream,200,1)];
worst=0; worstWind=0; gust=[0.2;0.1;-0.05];
for k=1:numel(heights)
    h=heights(k);
    expected=interp1(grid,W.TurbulenceNED,min(max(h,0),grid(end)),'linear').';
    worst=max(worst,max(abs(rocketWeatherTurbulenceAt(h,W)-expected)));
    mean3=zeros(3,1);
    for a=1:3, mean3(a)=rocketPlantInterpolate(W.WindAltitudeAGL,W.WindNED(:,a),h); end
    total=rocketWeatherWind(nominal.Rocket.AltitudeMSL+h,nominal.Rocket,W,gust);
    worstWind=max(worstWind,max(abs(total-(mean3+expected+gust))));
end
assert(worst<1e-12 && worstWind<1e-12,'DispersionCheck:Lookup', ...
    'Lookup error %.3g m/s, wind sum error %.3g m/s.',worst,worstWind);
metrics=struct('HeightsChecked',numel(heights),'LookupErrorMps',worst,'WindSumErrorMps',worstWind);
end

function metrics=checkEffectStreams(nominal)
% Review item INT-09 (2026-12-13): every optional effect draws from its own
% substream of the campaign seed, so switching any one of them on or off
% leaves every other draw of the run unchanged (paired on/off comparisons).
% Review item INT-08: the turbulence seed is renewed only with
% RandomizeNoiseSeeds, so a zero-uncertainty run flies the nominal field.
base=rocketMonteCarloSettings();
run=3;
[vd,sd]=rocketMonteCarloSample(nominal,base,run);
assert(~isempty(fieldnames(sd.SensorErrors)) && abs(sd.ThrustMisalignmentRad)>0 && ...
    sd.ThrustOffsetM==0 && isfinite(sd.TurbulenceSeed) && any(sd.MagneticAnomalyNED~=0) && ...
    isnan(sd.SensorThermalOffsetK) && numel(sd.NoiseSeeds)==40 && isnan(sd.NavCalibrationSeed), ...
    'DispersionCheck:DefaultsOn', ...
    ['The defaults must draw every effect except the thrust offset, the sensor temperature ' ...
    '(off since 2026-12-14) and the simulated calibration.']);
calm=nominal; calm.Weather=withTurbulence(calm.Weather,0,calm.Weather.TurbulenceSeed);
simulated=nominal;
simulated.NavCalibration=imuSimulatedBenchCalibration(nominal.Sensor,struct('Seed',1));
% Name, sampler options, nominal variables, the sample fields of that effect,
% and what the switched sample must show.
toggles={ ...
    'systematic',withU(base,'SensorSystematicRelative',0),nominal,{'SensorErrors'}, ...
        @(v,s) isequal(s.SensorErrors,struct()) && isequaln(v.Sensor.Gyro.Error,nominal.Sensor.Gyro.Error); ...
    'misalignment',withU(base,'ThrustMisalignmentRad',0),nominal, ...
        {'ThrustMisalignmentRad','ThrustMisalignmentAzimuthRad'}, ...
        @(v,s) s.ThrustMisalignmentRad==0 && isequal(v.Rocket.ThrustDirection,nominal.Rocket.ThrustDirection) && ...
        isequal(v.Rocket.ThrustOffset(1:2),nominal.Rocket.ThrustOffset(1:2)); ...
    'offset',withU(base,'ThrustOffsetM',1e-3),nominal,{'ThrustOffsetM','ThrustOffsetAzimuthRad'}, ...
        @(v,s) s.ThrustOffsetM~=0; ...
    'turbulence',base,calm,{'TurbulenceSeed'}, ...
        @(v,s) isnan(s.TurbulenceSeed) && isequal(v.Weather.TurbulenceNED,zeros(2,3)); ...
    'anomaly',withU(base,'MagneticAnomalyNT',zeros(3,1)),nominal,{'MagneticAnomalyNED'}, ...
        @(v,s) isequal(v.Environment.IGRF.AnomalyNED,zeros(3,1)); ...
    'thermal',withU(base,'SensorThermalOffsetK',10),nominal,{'SensorThermalOffsetK','SensorThermal'}, ...
        @(v,s) isfinite(s.SensorThermalOffsetK) && v.Sensor.Thermal.Enabled==1; ...
    'noiseSeeds',withOption(base,'RandomizeNoiseSeeds',false),nominal,{'NoiseSeeds','TurbulenceSeed'}, ...
        @(v,s) isempty(s.NoiseSeeds) && isnan(s.TurbulenceSeed) && ...
        v.Weather.TurbulenceSeed==nominal.Weather.TurbulenceSeed; ...
    'calibration',base,simulated,{'NavCalibrationSeed'}, ...
        @(v,s) isfinite(s.NavCalibrationSeed) && v.NavCalibration.Mode==2};
for k=1:size(toggles,1)
    [v,s]=rocketMonteCarloSample(toggles{k,3},toggles{k,2},run);
    own=toggles{k,4};
    assert(toggles{k,5}(v,s),'DispersionCheck:EffectSwitch', ...
        'Switching the %s effect did not change its own draws as expected.',toggles{k,1});
    assert(isequaln(rmfield(s,own),rmfield(sd,own)),'DispersionCheck:EffectStreams', ...
        'Switching the %s effect changed another draw.',toggles{k,1});
end
% The pairing must hold on every run, not only on run 3: the simulated
% calibration against the default on runs 1 and 2 as well (the profile
% comparison of checkNavigationMonteCarlo).
for k=1:2
    [~,a]=rocketMonteCarloSample(nominal,base,k);
    [~,b]=rocketMonteCarloSample(simulated,base,k);
    assert(isequaln(rmfield(a,'NavCalibrationSeed'),rmfield(b,'NavCalibrationSeed')), ...
        'DispersionCheck:CalibrationPairing','Run %d: the simulated calibration changed another draw.',k);
end
% Each run builds its own field.
[v4,s4]=rocketMonteCarloSample(nominal,base,run+1);
assert(sd.TurbulenceSeed==fix(sd.TurbulenceSeed) && s4.TurbulenceSeed~=sd.TurbulenceSeed && ...
    max(abs(vd.Weather.TurbulenceNED(:)-nominal.Weather.TurbulenceNED(:)))>0 && ...
    max(abs(v4.Weather.TurbulenceNED(:)-vd.Weather.TurbulenceNED(:)))>0, ...
    'DispersionCheck:TurbulenceSeed','Each draw must build its own turbulence field.');
% Sobol mode: the effects are new draws in each replicate (independent
% randomizations); the fixed draws come from the scrambled point.
sobol=withU(withOption(base,'Sampling','sobol'),'SensorThermalOffsetK',10);
[~,q1]=rocketMonteCarloSample(nominal,sobol,run);
[~,q2]=rocketMonteCarloSample(nominal,withOption(sobol,'SobolReplicate',2),run);
assert(q1.ThrustMisalignmentRad~=q2.ThrustMisalignmentRad && ...
    q1.TurbulenceSeed~=q2.TurbulenceSeed && any(q1.MagneticAnomalyNED~=q2.MagneticAnomalyNED) && ...
    q1.SensorThermalOffsetK~=q2.SensorThermalOffsetK && q1.DryMassScale~=q2.DryMassScale, ...
    'DispersionCheck:SobolReplicates','Sobol replicates must draw new effects.');
% INT-08: the zero-uncertainty run (checkRocketMonteCarlo) keeps the nominal
% field and seed.
zero=withOption(base,'RandomizeNoiseSeeds',false);
names=fieldnames(zero.Uncertainty);
for k=1:numel(names), zero.Uncertainty.(names{k})=zeros(size(zero.Uncertainty.(names{k}))); end
[vz,sz]=rocketMonteCarloSample(nominal,zero,run);
fieldError=max(abs(vz.Weather.TurbulenceNED(:)-nominal.Weather.TurbulenceNED(:)));
assert(isnan(sz.TurbulenceSeed) && vz.Weather.TurbulenceSeed==nominal.Weather.TurbulenceSeed && ...
    fieldError<=1e-12,'DispersionCheck:ZeroUncertaintyTurbulence', ...
    'The zero-uncertainty run must keep the nominal turbulence seed and field (difference %.3g m/s).',fieldError);
metrics=struct('EffectsSwitched',{toggles(:,1)'},'Run',run, ...
    'Draw3Seed',sd.TurbulenceSeed,'Draw4Seed',s4.TurbulenceSeed, ...
    'Draw3MisalignmentDeg',rad2deg(sd.ThrustMisalignmentRad), ...
    'ZeroUncertaintyFieldDifferenceMps',fieldError);
end

function options=withU(options,name,value)
options.Uncertainty.(name)=value;
end

function options=withOption(options,name,value)
options.(name)=value;
end

function metrics=checkGeometry(nominal)
straight=rocketMonteCarloSettings();
straight.Uncertainty.ThrustMisalignmentRad=0;
straight.Uncertainty.ThrustOffsetM=0;
options=rocketMonteCarloSettings();
options.Uncertainty.ThrustMisalignmentRad=deg2rad(0.25);
options.Uncertainty.ThrustOffsetM=2e-3;
angleError=0; offsetError=0; angles=zeros(1,20);
axis=nominal.Rocket.ThrustDirection/norm(nominal.Rocket.ThrustDirection);
for run=1:20
    [v,s]=rocketMonteCarloSample(nominal,options,run);
    d=v.Rocket.ThrustDirection;
    angles(run)=atan2(norm(cross(d,axis)),dot(d,axis));   % accurate at small angles
    angleError=max(angleError,abs(angles(run)-abs(s.ThrustMisalignmentRad)));
    [v0,~]=rocketMonteCarloSample(nominal,straight,run);
    lateral=v.Rocket.ThrustOffset-v0.Rocket.ThrustOffset;
    offsetError=max(offsetError,abs(norm(lateral)-abs(s.ThrustOffsetM))+abs(dot(lateral,axis)));
end
assert(angleError<1e-12 && offsetError<1e-12,'DispersionCheck:Geometry', ...
    'Tilt error %.3g rad, offset error %.3g m.',angleError,offsetError);
% A vehicle in RocketPy replay mode (MomentumModel 1) keeps its axial thrust
% line: the sampler skips the misalignment and offset without drawing
% (2026-12-11; before the default was switched on it refused them).
replay=nominal; replay.Rocket.MomentumModel=1;
[vr,sr]=rocketMonteCarloSample(replay,options,1);
[vs,ss]=rocketMonteCarloSample(replay,straight,1);
assert(sr.ThrustMisalignmentRad==0 && sr.ThrustOffsetM==0 && isequaln(sr,ss) && ...
    isequaln(vr.Rocket,vs.Rocket),'DispersionCheck:ModeGuard', ...
    'A MomentumModel 1 vehicle must keep its thrust line, with every draw unchanged.');
% A campaign of a mode-1 vehicle (the RocketPy comparison) runs with the
% default misalignment skipped and a warning (2026-12-11).
plan=rocketMonteCarloSettings();
plan.NominalVariables=replay; plan.RunSimulations=false; plan.MakePlots=false;
plan.OutputDirectory=tempname;
planCleanup=onCleanup(@() rmdir(plan.OutputDirectory,'s')); %#ok<NASGU>
previousWarning=warning('off','RocketMC:MisalignmentSkipped');
warningCleanup=onCleanup(@() warning(previousWarning)); %#ok<NASGU>
lastwarn('');
[~,planned]=runRocketMonteCarlo(2,plan);
[~,warningId]=lastwarn;
saved=load(fullfile(plan.OutputDirectory,'manifest.mat'),'options');
planSummary=jsondecode(fileread(fullfile(plan.OutputDirectory,'summary.json')));
skipped=startsWith(planSummary.Configuration.ThrustMisalignment,'off: Rocket.MomentumModel 1') && ...
    all(arrayfun(@(c) strlength(c.SampleError)==0 && ...
    c.Sample.ThrustMisalignmentRad==0 && c.Sample.ThrustOffsetM==0,planned)) && ...
    saved.options.Uncertainty.ThrustMisalignmentRad==0 && ...
    strcmp(warningId,'RocketMC:MisalignmentSkipped');
assert(skipped,'DispersionCheck:ModeSkip', ...
    'A MomentumModel 1 campaign must skip the default misalignment with RocketMC:MisalignmentSkipped (last warning: %s).', ...
    warningId);
metrics=struct('TiltErrorRad',angleError,'OffsetErrorM',offsetError, ...
    'MeanTiltDeg',rad2deg(mean(angles)),'MaxTiltDeg',rad2deg(max(angles)));
end

function metrics=checkMagneticAnomaly(nominal)
% Review item ENV-08: one constant NED anomaly per draw, added by the truth
% field block only; nominal zero; zero sigma turns it off with every other
% draw unchanged.
assert(isequal(nominal.Environment.IGRF.AnomalyNED,zeros(3,1)), ...
    'DispersionCheck:AnomalyNominal','The nominal flight must have no field anomaly.');
% Every other effect stays at its default: the anomaly has its own random
% stream (INT-09), so switching it changes nothing else.
on=rocketMonteCarloSettings();
sigma=on.Uncertainty.MagneticAnomalyNT(:);
assert(isequal(sigma,[137;89;141]),'DispersionCheck:AnomalySigma', ...
    'Default sigma must be the WMM2025 error model X/Y/Z [137 89 141] nT.');
off=on; off.Uncertainty.MagneticAnomalyNT=zeros(3,1);
runs=120; draws=zeros(3,runs);
for run=1:runs
    [v1,s1]=rocketMonteCarloSample(nominal,on,run);
    draws(:,run)=s1.MagneticAnomalyNED*1e9;
    assert(isequal(v1.Environment.IGRF.AnomalyNED,s1.MagneticAnomalyNED), ...
        'DispersionCheck:AnomalyRouting','The draw must reach Environment.IGRF.AnomalyNED.');
    if run<=3
        [v0,s0]=rocketMonteCarloSample(nominal,off,run);
        assert(isequal(s0.MagneticAnomalyNED,zeros(3,1)) && ...
            isequal(v0.Environment.IGRF.AnomalyNED,zeros(3,1)) && ...
            isequaln(rmfield(s0,'MagneticAnomalyNED'),rmfield(s1,'MagneticAnomalyNED')) && ...
            isequaln(v0.Sensor,v1.Sensor) && isequaln(v0.Rocket,v1.Rocket) && ...
            isequaln(v0.Weather,v1.Weather), ...
            'DispersionCheck:AnomalyDrawOrder','The anomaly must have its own stream and be drawn only when enabled.');
    end
end
spread=std(draws,0,2);
center=mean(draws,2);
assert(all(abs(spread./sigma-1)<0.25) && all(abs(center)<4*sigma/sqrt(runs)), ...
    'DispersionCheck:AnomalyStatistics','Anomaly spread %s nT, mean %s nT (sigma %s).', ...
    mat2str(spread',3),mat2str(center',3),mat2str(sigma'));
metrics=struct('SigmaNT',sigma','SpreadNT',spread','MeanNT',center','Runs',runs);
end

function metrics=checkSensorThermal(nominal)
% Review item SEN-21: the temperature model is off by default since
% 2026-12-14 (on from 2026-12-11; its profile stays 10 K offset, 5 K
% warm-up, -1 K/km; the Monte Carlo spread is 0, 10 K when switched on).
% With u.SensorThermalOffsetK > 0 every draw switches it on, draws the offset
% around the nominal one and every coefficient as a zero-mean normal with its
% nominal magnitude, from its own random stream (INT-09).
T=nominal.Sensor.Thermal;
assert(isequal([T.Enabled T.OffsetK T.WarmupK T.FlightKPerKm],[0 10 5 -1]), ...
    'DispersionCheck:ThermalNominal', ...
    'The nominal flight must have the temperature model off (profile 10 K, 5 K warm-up, -1 K/km).');
on=rocketMonteCarloSettings();
assert(on.Uncertainty.SensorThermalOffsetK==0,'DispersionCheck:ThermalDefault', ...
    'The temperature dispersion must be off by default.');
on.Uncertainty.SensorThermalOffsetK=10;
off=on; off.Uncertainty.SensorThermalOffsetK=0;
runs=120; offsets=zeros(1,runs); gyroScale=zeros(3,runs); accBias=zeros(3,runs); baro=zeros(1,runs);
newFields={'SensorThermalOffsetK','SensorThermal'};
for run=1:runs
    [v1,s1]=rocketMonteCarloSample(nominal,on,run);
    assert(v1.Sensor.Thermal.Enabled==1 && v1.Sensor.Thermal.OffsetK==s1.SensorThermalOffsetK && ...
        isequal(v1.Sensor.Gyro.Thermal,s1.SensorThermal.Gyro) && ...
        isequal(v1.Sensor.Acc.Thermal,s1.SensorThermal.Acc) && ...
        v1.Sensor.Baro.Thermal.PressurePerK==s1.SensorThermal.BaroPressurePerK, ...
        'DispersionCheck:ThermalRouting','The temperature draws must reach vars.Sensor.');
    offsets(run)=s1.SensorThermalOffsetK; gyroScale(:,run)=s1.SensorThermal.Gyro.ScaleFactorPerK;
    accBias(:,run)=s1.SensorThermal.Acc.BiasPerK; baro(run)=s1.SensorThermal.BaroPressurePerK;
    if run<=3
        [v0,s0]=rocketMonteCarloSample(nominal,off,run);
        restored=v1.Sensor; restored.Thermal=v0.Sensor.Thermal;
        for name={'Gyro','Acc','Baro'}, restored.(name{1}).Thermal=v0.Sensor.(name{1}).Thermal; end
        assert(isnan(s0.SensorThermalOffsetK) && isequal(s0.SensorThermal,struct()) && ...
            isequaln(v0.Sensor.Thermal,nominal.Sensor.Thermal) && ...
            isequaln(rmfield(s0,newFields),rmfield(s1,newFields)) && isequaln(restored,v0.Sensor) && ...
            isequaln(v0.Rocket,v1.Rocket) && isequaln(v0.Weather,v1.Weather) && ...
            isequaln(v0.Environment,v1.Environment), ...
            'DispersionCheck:ThermalDrawOrder','The temperature must have its own stream and be drawn only when enabled.');
    end
end
check=@(x,sigma) all(abs(std(x,0,2)./sigma(:)-1)<0.25) && all(abs(mean(x,2))<4*sigma(:)/sqrt(runs));
sigmaScale=abs(nominal.Sensor.Gyro.Thermal.ScaleFactorPerK); sigmaBias=abs(nominal.Sensor.Acc.Thermal.BiasPerK);
assert(check(offsets-nominal.Sensor.Thermal.OffsetK,10) && check(gyroScale,sigmaScale) && ...
    check(accBias,sigmaBias) && check(baro,abs(nominal.Sensor.Baro.Thermal.PressurePerK)), ...
    'DispersionCheck:ThermalStatistics','Offset spread %.2f K (sigma 10), gyro scale %s, accel bias %s.', ...
    std(offsets),mat2str(std(gyroScale,0,2)',3),mat2str(std(accBias,0,2)',3));
metrics=struct('OffsetSpreadK',std(offsets),'OffsetMeanK',mean(offsets), ...
    'GyroScaleSpreadPerK',std(gyroScale,0,2)','AccelBiasSpreadPerK',std(accBias,0,2)', ...
    'BaroSpreadPaPerK',std(baro),'Runs',runs);
end

function metrics=checkCampaignSummary(nominal)
% Review item INT-12: summary.json describes what the campaign sampled,
% derived from its settings (it wrote fixed calibration and gust texts
% before), and agrees with the draws in the campaign's manifest. Two planned
% campaigns (no flights): the defaults, and a simulated onboard calibration
% with fixed sensor errors, nominal seeds, sinusoid gusts and the other
% effects off.
plan=rocketMonteCarloSettings();
plan.NominalVariables=nominal; plan.RunSimulations=false; plan.MakePlots=false;
other=plan;
other.NominalVariables.NavCalibration=imuSimulatedBenchCalibration(nominal.Sensor,struct('Seed',1));
other.RandomizeNoiseSeeds=false; other.TurbulenceW20=0;
other.Uncertainty.SensorSystematicRelative=0;
other.Uncertainty.ThrustMisalignmentRad=0;
other.Uncertainty.MagneticAnomalyNT=zeros(3,1);
other.Uncertainty.SensorThermalOffsetK=0;
other.NominalVariables.Sensor.Thermal.Enabled=1; % nominal temperature model, no dispersion
other.Uncertainty.AdditionalGustRmsNED=[.6;.6;.1];
configurations={plan,other};
expected={ ...
    @(c) startsWith(c.ImuCalibrationCorrection,'none') && ...
        startsWith(c.SensorSystematicErrors,'dispersed') && ...
        contains(c.SensorSystematicErrors,nominal.Sensor.ErrorProfile) && ...
        startsWith(c.SensorNoiseSeeds,'new seeds') && startsWith(c.Turbulence,'Dryden') && ...
        contains(c.Turbulence,'new field per run') && strcmp(c.SinusoidGusts,'off (zero RMS)') && ...
        strcmp(c.SensorTemperature,'off') && ...
        contains(c.ThrustMisalignment,'0.1 deg') && strcmp(c.ThrustOffset,'off') && ...
        contains(c.MagneticAnomaly,'137'), ...
    @(c) startsWith(c.ImuCalibrationCorrection,'simulated') && ...
        startsWith(c.SensorSystematicErrors,'fixed') && startsWith(c.SensorNoiseSeeds,'nominal') && ...
        strcmp(c.Turbulence,'off') && startsWith(c.SinusoidGusts,'finite Fourier') && ...
        contains(c.SensorTemperature,'in every run') && strcmp(c.ThrustMisalignment,'off') && ...
        strcmp(c.MagneticAnomaly,'off')};
found=cell(1,2);
for k=1:2
    options=configurations{k};
    options.OutputDirectory=tempname;
    folderCleanup=onCleanup(@() rmdir(options.OutputDirectory,'s')); %#ok<NASGU>
    runRocketMonteCarlo(2,options);
    summary=jsondecode(fileread(fullfile(options.OutputDirectory,'summary.json')));
    saved=load(fullfile(options.OutputDirectory,'manifest.mat'),'cases','options');
    c=summary.Configuration;
    assert(~any(isfield(summary,{'OnboardCalibrationFixed','SensorCalibrationFixed','GustModel'})), ...
        'DispersionCheck:SummaryFixedText','Campaign %d: the fixed calibration and gust texts are back.',k);
    assert(c.OnboardModels.CasesChecked==2 && c.OnboardModels.MekfTuningNominal && ...
        c.OnboardModels.CdLookupNominal && c.OnboardModels.AirbrakeConstantsNominal, ...
        'DispersionCheck:SummaryOnboard','Campaign %d: the onboard models must be reported nominal.',k);
    assert(expected{k}(c),'DispersionCheck:SummaryText', ...
        'Campaign %d: the configuration does not describe the settings: %s',k,jsonencode(c));
    % The descriptions must agree with what every case actually drew.
    S=[saved.cases.Sample];
    V=[saved.cases.Variables];
    agree=all(arrayfun(@(x) ~isempty(fieldnames(x.SensorErrors)),S)==startsWith(c.SensorSystematicErrors,'dispersed')) && ...
        all(isfinite([S.NavCalibrationSeed])==startsWith(c.ImuCalibrationCorrection,'simulated')) && ...
        all(isfinite([S.TurbulenceSeed])==contains(c.Turbulence,'new field per run')) && ...
        all(arrayfun(@(x) any(x.MagneticAnomalyNED~=0),S)==startsWith(c.MagneticAnomaly,'constant per run')) && ...
        all(isfinite([S.SensorThermalOffsetK])==contains(c.SensorTemperature,'per run')) && ...
        all(([S.ThrustMisalignmentRad]~=0)==startsWith(c.ThrustMisalignment,'sigma')) && ...
        all(arrayfun(@(x) ~isempty(x.NoiseSeeds),S)==startsWith(c.SensorNoiseSeeds,'new seeds')) && ...
        all(arrayfun(@(x) x.Weather.GustEnabled && any(x.Weather.GustRmsNED>0),V)== ...
            startsWith(c.SinusoidGusts,'finite Fourier')) && ...
        summary.NoiseSeedsRandomized==saved.options.RandomizeNoiseSeeds;
    assert(agree,'DispersionCheck:SummaryManifest', ...
        'Campaign %d: summary.json disagrees with the draws in manifest.mat.',k);
    found{k}=c;
end
metrics=struct('DefaultConfiguration',found{1},'OtherConfiguration',found{2});
end
