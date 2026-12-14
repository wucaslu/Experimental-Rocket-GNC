function report = checkDocumentedPresets(outputDirectory)
%CHECKDOCUMENTEDPRESETS Documented presets and defaults against the initialized settings (INT-10).
% report = checkDocumentedPresets() initializes every preset that the guides
% describe and compares the settings it produces with what the guides say;
% report = checkDocumentedPresets(outputDirectory) also writes a JSON report.
% Each claim pairs a passage of a guide with the setting it describes. The
% passage must still be in the guide (compared after collapsing white space)
% and the setting must have the documented value, so a change on either side
% fails here: change the other side, or the claim, in the same commit.
% Presets, each initialized by rocketPlantMain.m in a private function
% workspace with only its selectors defined (the base workspace, the model
% and the tracked files are not touched):
%   irecDefault        no selector: the default vehicle
%   irecExplicit       the IREC selection in data/vehicles/mandioca_2024/README.md
%   calistoAirbrakes   the Calisto airbrake example in docs/procedures/simulation.md
%   calistoDefault     RocketParameterSet = 'calisto' only
%   calistoNotebook    the notebook restore in data/vehicles/rocketpy_calisto/README.md
%   calistoScenarioCd  the RocketPy incremental airbrake table (RocketCdLookupSource = 'scenario')
%   irecCalibrated     SensorErrorProfile = 'calibrated' (docs/procedures/imu-calibration.md, 4.4)
% The generic vehicle defaults to a live forecast, so only its weather source
% settings are evaluated; rocketMonteCarloSettings() supplies the campaign
% defaults. No flight is simulated: flight results quoted in the guides are
% outside this check.
if nargin<1, outputDirectory=''; end
root=fileparts(fileparts(fileparts(mfilename('fullpath'))));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath)); %#ok<NASGU>

presets=presetDefinitions();
S=struct('root',root);
initializationErrors=struct();
for k=1:numel(presets)
    started=tic;
    try
        S.(presets(k).Name)=initializePreset(root,presets(k).Selectors);
        fprintf('Initialized %s in %.1f s\n',presets(k).Name,toc(started));
    catch exception
        initializationErrors.(presets(k).Name)=exception.message;
        fprintf('FAIL initialize %s: %s\n',presets(k).Name,exception.message);
    end
end
S.genericWeatherSource=weatherSourceDefault(root,'generic');
S.monteCarlo=rocketMonteCarloSettings();

claims=documentedClaims();
guides=containers.Map();
results=repmat(struct('Name','','Guide','','Passage','','Preset','','Expected','', ...
    'Actual','','Passed',false,'Message',''),numel(claims),1);
for k=1:numel(claims)
    c=claims(k);
    results(k).Name=c.Name;
    results(k).Guide=c.Guide;
    results(k).Passage=c.Passage;
    results(k).Preset=c.Preset;
    results(k).Expected=describeValue(c.Expected);
    try
        if ~isKey(guides,c.Guide)
            guides(c.Guide)=collapseSpace(fileread(fullfile(root,c.Guide),'Encoding','UTF-8'));
        end
        assert(contains(guides(c.Guide),collapseSpace(c.Passage)),'DocumentedPresets:Passage', ...
            'the guide no longer contains "%s": update this claim with the guide', c.Passage);
        if isempty(c.Preset)
            actual=c.Actual(S);
        else
            if isfield(initializationErrors,c.Preset)
                error('DocumentedPresets:Initialization','preset %s did not initialize: %s', ...
                    c.Preset,initializationErrors.(c.Preset));
            end
            actual=c.Actual(S.(c.Preset));
        end
        results(k).Actual=describeValue(actual);
        assert(valuesMatch(actual,c.Expected,c.Tolerance),'DocumentedPresets:Value', ...
            'the guide says %s, initialization gives %s',results(k).Expected,results(k).Actual);
        results(k).Passed=true;
        fprintf('PASS %s: %s\n',c.Guide,c.Name);
    catch exception
        results(k).Message=exception.message;
        fprintf('FAIL %s: %s: %s\n',c.Guide,c.Name,exception.message);
    end
end
passedCount=nnz([results.Passed]);
fprintf('%d of %d documented claims match the initialized settings.\n',passedCount,numel(results));
report=struct('Passed',passedCount==numel(results), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'Presets',{{presets.Name}},'InitializationErrors',initializationErrors, ...
    'SimulationPerformed',false,'BaseWorkspaceWritten',false,'Checks',results);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    writelines(string(jsonencode(report,PrettyPrint=true)), ...
        fullfile(outputDirectory,'documented-presets-checks.json'));
end
assert(report.Passed,'DocumentedPresets:Failed', ...
    '%d documented claims differ from the initialized settings: %s.', ...
    numel(results)-passedCount,strjoin({results(~[results.Passed]).Name},'; '));
end

function presets=presetDefinitions()
presets=struct('Name',{},'Selectors',{});
presets(end+1)=struct('Name','irecDefault','Selectors',struct());
presets(end+1)=struct('Name','irecExplicit','Selectors',struct( ...
    'RocketParameterSet','irec','RocketScenario','irec-baseline', ...
    'RocketCdLookupSource','irec-nominal','RocketWeatherSource','rocketpy-airbrakes'));
presets(end+1)=struct('Name','calistoAirbrakes','Selectors',struct( ...
    'RocketParameterSet','calisto','RocketScenario','rocketpy-airbrakes', ...
    'RocketCdLookupSource','canario'));
presets(end+1)=struct('Name','calistoDefault','Selectors',struct('RocketParameterSet','calisto'));
presets(end+1)=struct('Name','calistoNotebook','Selectors',struct( ...
    'RocketParameterSet','calisto','RocketScenario','notebook', ...
    'RocketWeatherSource','rocketpy-notebook','RocketCdLookupSource','scenario'));
presets(end+1)=struct('Name','calistoScenarioCd','Selectors',struct( ...
    'RocketParameterSet','calisto','RocketScenario','rocketpy-airbrakes', ...
    'RocketCdLookupSource','scenario'));
presets(end+1)=struct('Name','irecCalibrated','Selectors',struct('SensorErrorProfile','calibrated'));
end

function claims=documentedClaims()
readme='README.md';
simulation='docs/procedures/simulation.md';
overview='docs/architecture/system-overview.md';
irec='data/vehicles/mandioca_2024/README.md';
calisto='data/vehicles/rocketpy_calisto/README.md';
analyst='.claude/agents/flight-sim-analyst.md';
rocketpy='.claude/agents/rocketpy-reference.md';
g0=9.80665;
lightW20=15*1852/3600;
c={};

% Default vehicle and the selector table (docs/procedures/simulation.md).
c{end+1}=claim(readme,'The default vehicle is the IREC rocket with the Mandioca solid motor.', ...
    'default vehicle','irecDefault',@(s) s.Effective.RocketParameterSet,'irec');
c{end+1}=claim(simulation,"| `RocketParameterSet` | `'irec'`, `'calisto'`, `'generic'` |", ...
    'RocketParameterSet default','irecDefault',@(s) s.Effective.RocketParameterSet,'irec');
c{end+1}=claim(simulation,"| `RocketScenario` | `'irec-baseline'` (irec),", ...
    'RocketScenario default for irec','irecDefault',@(s) s.Effective.RocketScenario,'irec-baseline');
c{end+1}=claim(simulation,"| `RocketCdLookupSource` | `'irec-nominal'`,", ...
    'RocketCdLookupSource default','irecDefault',@(s) s.Effective.RocketCdLookupSource,'irec-nominal');
c{end+1}=claim(simulation,"| `RocketWeatherSource` | `'rocketpy-airbrakes'`,", ...
    'RocketWeatherSource default','irecDefault',@(s) s.Effective.RocketWeatherSource,'rocketpy-airbrakes');
c{end+1}=claim(simulation,"| `SensorErrorProfile` | `'stressed'`,", ...
    'SensorErrorProfile default','irecDefault',@(s) s.Sensor.ErrorProfile,'stressed');
c{end+1}=claim(simulation,"| `SensorScenario` | `'nominal'`,", ...
    'SensorScenario default','irecDefault',@(s) s.Sensor.Scenario,'nominal');
c{end+1}=claim(simulation,"| `NavCalibrationSource` | `'none'`,", ...
    'NavCalibrationSource default: no correction','irecDefault',@(s) logical(s.NavCalibration.Enabled),false);

% Defaults named in the settings table and the realism note.
c{end+1}=claim(simulation,'touchdown crush (`Rocket.GroundImpactDecel`, 10 g by default, 0 = velocity reset)', ...
    'touchdown crush 10 g','irecDefault',@(s) s.Rocket.GroundImpactDecel,10*g0,1e-12);
c{end+1}=claim(simulation,'Dryden turbulence (`Weather.TurbulenceW20`, light 15 kt by default, 0 = off)', ...
    'Dryden W20 light 15 kt','irecDefault',@(s) s.Weather.TurbulenceW20,lightW20,1e-12);
thermal=['the sensor temperature model (`Sensor.Thermal`, off by default since 2026-12-14; ' ...
    '`Enabled = 1` turns it on: die 10 K above the calibration temperature, 5 K warm-up, -1 K/km in flight)'];
c{end+1}=claim(simulation,thermal,'sensor temperature model off','irecDefault',@(s) s.Sensor.Thermal.Enabled,0);
c{end+1}=claim(simulation,thermal,'sensor temperature offset 10 K','irecDefault',@(s) s.Sensor.Thermal.OffsetK,10);
c{end+1}=claim(simulation,thermal,'sensor warm-up 5 K','irecDefault',@(s) s.Sensor.Thermal.WarmupK,5);
c{end+1}=claim(simulation,thermal,'sensor change in flight -1 K/km','irecDefault',@(s) s.Sensor.Thermal.FlightKPerKm,-1);
c{end+1}=claim(simulation,'IGRF-14 at the flight date (`Environment.IGRF.DecimalYear`)', ...
    'field coefficients are IGRF-14 at Environment.IGRF.DecimalYear','irecDefault',@igrfAtFlightDate,true);
c{end+1}=claim(simulation,'In the IREC configuration the airbrakes are disabled (`Airbrake.Enabled = 0`)', ...
    'IREC airbrakes disabled','irecDefault',@(s) s.Airbrake.Enabled,0);
realism=['The nominal flight carries light Dryden turbulence and a 10 g touchdown crush; ' ...
    'the Monte Carlo adds a 0.1° thrust misalignment.'];
c{end+1}=claim(readme,realism,'nominal light Dryden turbulence','irecDefault',@(s) s.Weather.TurbulenceW20,lightW20,1e-12);
c{end+1}=claim(readme,realism,'nominal 10 g touchdown crush','irecDefault',@(s) s.Rocket.GroundImpactDecel,10*g0,1e-12);
c{end+1}=claim(readme,realism,'Monte Carlo 0.1 deg thrust misalignment','',@(S) S.monteCarlo.Uncertainty.ThrustMisalignmentRad,deg2rad(0.1),1e-15);
c{end+1}=claim(readme,'(`Weather.TurbulenceW20 = 0`, `Rocket.GroundImpactDecel = 0`)', ...
    'the documented switches exist','irecDefault',@(s) isfield(s.Weather,'TurbulenceW20') && ...
    isfield(s.Rocket,'GroundImpactDecel'),true);
thermalReadme=['The sensor temperature model is off by default since 2026-12-14 ' ...
    '(`Sensor.Thermal.Enabled = 1` and `u.SensorThermalOffsetK = 10` switch it on).'];
c{end+1}=claim(readme,thermalReadme,'nominal sensor temperature errors off','irecDefault',@(s) s.Sensor.Thermal.Enabled,0);
c{end+1}=claim(readme,thermalReadme,'Monte Carlo temperature spread off','',@(S) S.monteCarlo.Uncertainty.SensorThermalOffsetK,0);

% Monte Carlo defaults (simulation.md settings table, IREC preset README).
c{end+1}=claim(simulation,'thrust misalignment (`u.ThrustMisalignmentRad`, 0.1°;', ...
    'Monte Carlo thrust misalignment 0.1 deg','',@(S) S.monteCarlo.Uncertainty.ThrustMisalignmentRad,deg2rad(0.1),1e-15);
c{end+1}=claim(simulation,'the magnetic field anomaly (`u.MagneticAnomalyNT`, WMM2025 error model)', ...
    'Monte Carlo field anomaly on','',@(S) all(S.monteCarlo.Uncertainty.MagneticAnomalyNT>0),true);
c{end+1}=claim(simulation,'off: the sensor temperature spread (`u.SensorThermalOffsetK`, 0 since 2026-12-14;', ...
    'Monte Carlo temperature spread off','',@(S) S.monteCarlo.Uncertainty.SensorThermalOffsetK,0);
offs='the thrust-line offset (`u.ThrustOffsetM`) and the sinusoid gusts (`u.AdditionalGustRmsNED`, replaced by the Dryden field)';
c{end+1}=claim(simulation,offs,'Monte Carlo thrust-line offset off','',@(S) S.monteCarlo.Uncertainty.ThrustOffsetM,0);
c{end+1}=claim(simulation,offs,'Monte Carlo sinusoid gusts off','',@(S) S.monteCarlo.Uncertainty.AdditionalGustRmsNED,zeros(3,1));
c{end+1}=claim(simulation,'`TurbulenceW20` = [] keeps the nominal light turbulence', ...
    'Monte Carlo keeps the nominal turbulence','',@(S) isempty(S.monteCarlo.TurbulenceW20),true);
mcDefault='Main and Monte Carlo initialization default to this configuration.';
c{end+1}=claim(irec,mcDefault,'Monte Carlo vehicle irec','',@(S) S.monteCarlo.ParameterSet,'irec');
c{end+1}=claim(irec,mcDefault,'Monte Carlo scenario irec-baseline','',@(S) S.monteCarlo.Scenario,'irec-baseline');
c{end+1}=claim(irec,mcDefault,'Monte Carlo drag table irec-nominal','',@(S) S.monteCarlo.CdLookupSource,'irec-nominal');
c{end+1}=claim(irec,mcDefault,'Monte Carlo weather rocketpy-airbrakes','',@(S) S.monteCarlo.WeatherSource,'rocketpy-airbrakes');
c{end+1}=claim('docs/procedures/monte-carlo.md','`LandingEllipseSigma` (default `[1 2 3]`)', ...
    'Monte Carlo landing ellipses 1, 2 and 3 sigma','',@(S) S.monteCarlo.LandingEllipseSigma,[1 2 3]);

% Rates and laws (system overview, agent guides).
rates='The plant output and the IMU, magnetometer and barometer run on a 0.02 s grid (50 Hz), GNSS at 10 Hz, and the controller updates at 10 Hz.';
c{end+1}=claim(overview,rates,'plant output 0.02 s','irecDefault',@(s) s.Rocket.Ts,0.02,1e-15);
c{end+1}=claim(overview,rates,'IMU, magnetometer and barometer 0.02 s','irecDefault', ...
    @(s) [s.Sensor.Gyro.Ts s.Sensor.Acc.Ts s.Sensor.Mag.Ts s.Sensor.Baro.Ts],0.02*ones(1,4),1e-15);
c{end+1}=claim(overview,rates,'GNSS 0.1 s','irecDefault',@(s) s.Sensor.GPS.Ts,0.1,1e-15);
c{end+1}=claim(overview,rates,'controller 0.1 s','irecDefault',@(s) s.Airbrake.ControllerPeriod,0.1,1e-15);
c{end+1}=claim(overview,'temperature-dependent IMU and barometer errors, off by default since 2026-12-14 (when on, die 10 K above the calibration temperature; review item SEN-21)', ...
    'overview: temperature errors off, 10 K when on','irecDefault',@(s) [s.Sensor.Thermal.Enabled s.Sensor.Thermal.OffsetK],[0 10]);
c{end+1}=claim(overview,'selected by `Airbrake.ControlLawMode`: 0 apogee predictor, 1 RocketPy''s documented law, 2 legacy constrained law, 3 finite-horizon LQR, 4 constrained MPC, 5 reference curves; deployment only below `Airbrake.MaxMach`', ...
    'Airbrake.ControlLawMode and Airbrake.MaxMach exist','irecDefault', ...
    @(s) isfield(s.Airbrake,'ControlLawMode') && isfield(s.Airbrake,'MaxMach'),true);
c{end+1}=claim(overview,'optional transport delay, target resolution, first-order lag and linkage backlash (`AirbrakeServo*`, `AirbrakeBacklash`, ACT-06, all off by default)', ...
    'overview: servo slew = Control''s rate, servo dynamics off','irecDefault', ...
    @(s) [s.Rocket.AirbrakeMaxLevelRate s.Rocket.AirbrakeServoDelay s.Rocket.AirbrakeServoResolution ...
    s.Rocket.AirbrakeServoTimeConstant s.Rocket.AirbrakeBacklash],[0 0 0 0 0]);
modeDefault='5 reference curves (the default of IREC and of the Calisto `rocketpy-airbrakes` scenario, decision 22)';
c{end+1}=claim(analyst,modeDefault,'IREC control law mode 5','irecDefault',@(s) s.Airbrake.ControlLawMode,5);
c{end+1}=claim(analyst,modeDefault,'Calisto airbrake control law mode 5','calistoAirbrakes',@(s) s.Airbrake.ControlLawMode,5);
c{end+1}=claim(analyst,'Model time includes the pad interval `Rocket.IgnitionTime` (20 s by default since NAV-35, 50 s before).', ...
    'pad interval 20 s (flight analyst guide)','irecDefault',@(s) s.Rocket.IgnitionTime,20);
c{end+1}=claim(rocketpy,'Model time includes the pad interval `Rocket.IgnitionTime` (20 s by default since NAV-35, 50 s before)', ...
    'pad interval 20 s (RocketPy reference guide)','irecDefault',@(s) s.Rocket.IgnitionTime,20);

% IREC preset README.
c{end+1}=claim(irec,"RocketParameterSet = 'irec'; RocketScenario = 'irec-baseline'; RocketCdLookupSource = 'irec-nominal'; RocketWeatherSource = 'rocketpy-airbrakes';", ...
    'explicit IREC selection equals the default','',@(S) firstDifference(S.irecDefault,S.irecExplicit),'');
c{end+1}=claim(irec,"run(fullfile('scripts','initialization','rocketPlantMain.m'));", ...
    'the selection snippet runs an existing initialization file','',@(S) isfile(fullfile(S.root,'scripts','initialization','rocketPlantMain.m')),true);
c{end+1}=claim(irec,'Fin slope is 6.30253557309 per radian.', ...
    'IREC fin lift slope','irecDefault',@(s) s.Rocket.FinLiftSlope2D,6.30253557309,5e-12);
c{end+1}=claim(irec,'The 5.2 m physical rail gives 4.1783 m effective upper-button exit travel.', ...
    'IREC effective rail travel','irecDefault',@(s) s.Rocket.RailLength,4.1783,5e-5);
c{end+1}=claim(irec,'The von Karman nose, four trapezoidal fins with 0.5° cant, and tail use the supplied dimensions.', ...
    'IREC four fins, 0.5 deg cant','irecDefault',@(s) [s.Rocket.FinNumber rad2deg(s.Rocket.FinCant)],[4 0.5],1e-12);
recovery='Drogue uses CdS=1.215 m² and a 1.5 s lag after apogee; Main uses CdS=6.575 m², a descending 426 m AGL trigger and a 1.5 s lag.';
c{end+1}=claim(irec,recovery,'IREC drogue CdS and lag','irecDefault',@(s) [s.Rocket.DrogueCdS s.Rocket.DrogueLag],[1.215 1.5]);
c{end+1}=claim(irec,recovery,'IREC main CdS, trigger and lag','irecDefault', ...
    @(s) [s.Rocket.MainCdS s.Rocket.MainAltitudeAGL s.Rocket.MainLag],[6.575 426 1.5]);
c{end+1}=claim(irec,'(`Rocket.MainReplacesDrogue = 1` since 2026-12-10)', ...
    'IREC main replaces drogue','irecDefault',@(s) s.Rocket.MainReplacesDrogue,1);
c{end+1}=claim(irec,'Ground contact decelerates the rocket at a constant 10 g by default (`Rocket.GroundImpactDecel`, since 2026-12-11, decision 34)', ...
    'IREC touchdown crush 10 g','irecDefault',@(s) s.Rocket.GroundImpactDecel,10*g0,1e-12);
site=['The analysis retains standard atmosphere at 1400 m MSL, latitude 32.990254°, longitude ' ...
    '-106.974998°, heading 0°, inclination 85° and the prior launch roll.'];
c{end+1}=claim(irec,site,'IREC standard atmosphere','irecDefault',@(s) s.WeatherSource.Type,'rocketpy-airbrakes');
c{end+1}=claim(irec,site,'IREC site altitude 1400 m MSL','irecDefault',@(s) s.Rocket.AltitudeMSL,1400);
c{end+1}=claim(irec,site,'IREC site latitude and longitude','irecDefault', ...
    @(s) rad2deg([s.Rocket.Latitude s.Rocket.Longitude]),[32.990254 -106.974998],5e-7);
c{end+1}=claim(irec,site,'IREC heading 0, inclination 85, launch roll -135 deg (generic value)','irecDefault', ...
    @(s) rad2deg([s.Rocket.LaunchHeading s.Rocket.LaunchInclination s.Rocket.LaunchRoll]),[0 85 -135],1e-12);
c{end+1}=claim(irec,'(`MomentumModel=0`, since review item ENV-01 on 2026-12-02)', ...
    'IREC momentum model 0','irecDefault',@(s) s.Rocket.MomentumModel,0);
c{end+1}=claim(irec,'| Dry motor / rocket mass | 0 / 24.159 kg |', ...
    'IREC rocket dry mass','irecDefault',@(s) s.Rocket.DryMass,24.159,1e-12);
c{end+1}=claim(irec,'Airbrakes stay retracted;','IREC airbrakes retracted','irecDefault',@(s) s.Airbrake.Enabled,0);
c{end+1}=claim(irec,"To restore the previous controlled Calisto case, use `RocketParameterSet='calisto'`, `RocketScenario='rocketpy-airbrakes'`, `RocketCdLookupSource='canario'` and the same standard weather source.", ...
    'controlled Calisto case uses the standard weather','calistoAirbrakes',@(s) s.WeatherSource.Type,'rocketpy-airbrakes');

% Calisto airbrake example (simulation.md, Calisto README).
c{end+1}=claim(simulation,"To switch to the Calisto airbrake example: ```matlab RocketParameterSet = 'calisto'; RocketScenario = 'rocketpy-airbrakes'; RocketCdLookupSource = 'canario'; ```", ...
    'Calisto airbrake example: airbrakes enabled','calistoAirbrakes',@(s) s.Airbrake.Enabled,1);
c{end+1}=claim(simulation,"RocketCdLookupSource = 'canario';", ...
    'Calisto airbrake example: total Canario table','calistoAirbrakes',@(s) [s.Rocket.UseCdLookup s.Rocket.CdLookupIsIncremental],[1 0]);
c{end+1}=claim(calisto,"The integrated initializer currently selects `RocketScenario='rocketpy-airbrakes'`", ...
    'Calisto default scenario','calistoDefault',@(s) s.Effective.RocketScenario,'rocketpy-airbrakes');
airbrakeScenario="changes this vehicle's site elevation to 1400 m MSL, fin cant to 0.5° and atmosphere to standard dry ISA with zero wind.";
c{end+1}=claim(calisto,airbrakeScenario,'Calisto airbrake site 1400 m MSL','calistoAirbrakes',@(s) s.Rocket.AltitudeMSL,1400);
c{end+1}=claim(calisto,airbrakeScenario,'Calisto airbrake fin cant 0.5 deg','calistoAirbrakes',@(s) rad2deg(s.Rocket.FinCant),0.5,1e-12);
c{end+1}=claim(calisto,airbrakeScenario,'Calisto airbrake standard dry atmosphere, zero mean wind','calistoAirbrakes', ...
    @(s) strcmp(s.WeatherSource.Type,'rocketpy-airbrakes') && all(s.Weather.WindNED(:)==0) && ...
    all(s.Weather.ProfileRelativeHumidity==0),true);
calistoTable="By default the scenario flies the Canario total-Cd table (`RocketCdLookupSource='canario'`); `RocketCdLookupSource='scenario'` selects `air_brakes_cd.csv`.";
c{end+1}=claim(calisto,calistoTable,'Calisto default drag table source canario','calistoDefault', ...
    @(s) s.Effective.RocketCdLookupSource,'canario');
c{end+1}=claim(calisto,calistoTable,'Calisto default drag table applied as total Cd','calistoDefault', ...
    @(s) [s.Rocket.UseCdLookup s.Rocket.CdLookupIsIncremental],[1 0]);
c{end+1}=claim(calisto,'The default controller is mode 5, the reference-curve law (decision 22), at 10 Hz with the 0.2 /s actuator rate of `airbrakeMPCSettings.m`.', ...
    'Calisto airbrake mode 5, 0.1 s, 0.2 /s','calistoAirbrakes', ...
    @(s) [s.Airbrake.ControlLawMode s.Airbrake.ControllerPeriod s.Airbrake.MaxLevelRate],[5 0.1 0.2],1e-15);
c{end+1}=claim('docs/theory/airbrake-aero-coefficients.md','the Canario table in the repo has ΔCd = 0.456–0.457 at full open up to Mach 0.90, rising to 0.587 at Mach 1.0.', ...
    'Canario full-open increment by Mach','calistoAirbrakes',@canarioIncrement,[0.456 0.457 0.587],5e-4);
c{end+1}=claim(calisto,'`air_brakes_cd.csv` contains the versioned RocketPy 1.13.0 deployment/Mach **incremental** Cd data', ...
    'RocketPy airbrake table is incremental','calistoScenarioCd',@(s) [s.Rocket.UseCdLookup s.Rocket.CdLookupIsIncremental],[1 1]);
c{end+1}=claim(calisto,'The IREC vehicle uses mode 0 (review item ENV-01); Calisto keeps mode 1 until a RocketPy release carries the fix.', ...
    'Calisto momentum model 1','calistoDefault',@(s) s.Rocket.MomentumModel,1);
c{end+1}=claim(calisto,'The von Kármán nose uses a CP fraction of 0.5.', ...
    'Calisto nose CP fraction','calistoDefault',@(s) s.Rocket.NoseCPFraction,0.5);
c{end+1}=claim(calisto,'NACA0012 data supply the initial 2-D lift slope, 6.302535573 per rad.', ...
    'Calisto fin lift slope','calistoDefault',@(s) s.Rocket.FinLiftSlope2D,6.302535573,5e-10);
calistoRecovery='Notebook recovery values are imported: drogue/main CdS of 1/10 m², both trigger lags 1.5 s, and main trigger altitude 800 m AGL.';
c{end+1}=claim(calisto,calistoRecovery,'Calisto recovery CdS, lags and main trigger','calistoDefault', ...
    @(s) [s.Rocket.DrogueCdS s.Rocket.MainCdS s.Rocket.DrogueLag s.Rocket.MainLag s.Rocket.MainAltitudeAGL],[1 10 1.5 1.5 800]);
c{end+1}=claim(calisto,'The main replaces the drogue (`Rocket.MainReplacesDrogue = 1`, since 2026-12-10); the local plant retains its finite inflation', ...
    'Calisto main replaces drogue','calistoDefault',@(s) s.Rocket.MainReplacesDrogue,1);

% Calisto notebook restore (Calisto README).
c{end+1}=claim(calisto,"Set `RocketScenario='notebook'`, `RocketWeatherSource='rocketpy-notebook'` and `RocketCdLookupSource='scenario'` before initialization to restore the earlier notebook configuration below.", ...
    'notebook restore selects the notebook weather','calistoNotebook',@(s) s.WeatherSource.Type,'rocketpy-notebook');
notebookDrag="For the earlier notebook open-loop analysis (`RocketScenario='notebook'` with `RocketCdLookupSource='scenario'`), `Airbrake.Enabled=0` and `Rocket.UseCdLookup=0`.";
c{end+1}=claim(calisto,notebookDrag,'notebook airbrakes disabled','calistoNotebook',@(s) s.Airbrake.Enabled,0);
c{end+1}=claim(calisto,notebookDrag,'notebook uses the Mach-Cd curves, not a lookup table','calistoNotebook',@(s) s.Rocket.UseCdLookup,0);
c{end+1}=claim(calisto,'launch site (32.990254°, −106.974998°) and GFS elevation 1471.465942 m MSL.', ...
    'notebook site','calistoNotebook',@(s) [rad2deg([s.Rocket.Latitude s.Rocket.Longitude]) s.Rocket.AltitudeMSL], ...
    [32.990254 -106.974998 1471.465942],5e-7);
c{end+1}=claim(calisto,'Heading is 0°, rail inclination 85°, and the 5.2 m physical rail gives **3.8632 m effective travel**', ...
    'notebook heading, inclination and rail travel','calistoNotebook', ...
    @(s) [rad2deg([s.Rocket.LaunchHeading s.Rocket.LaunchInclination]) s.Rocket.RailLength],[0 85 3.8632],5e-5);
c{end+1}=claim(calisto,'RocketPy rail-button angle +45° maps to the local launch roll −45° after ENU→NED conversion.', ...
    'notebook launch roll -45 deg','calistoNotebook',@(s) rad2deg(s.Rocket.LaunchRoll),-45,1e-9);
c{end+1}=claim(calisto,'at 301 geometric MSL heights, approximately 20.67 m apart, from 1271.466 to 7471.466 m.', ...
    'notebook profile heights','calistoNotebook',@(s) [numel(s.Weather.ProfileAltitudeMSL) ...
    min(s.Weather.ProfileAltitudeMSL) max(s.Weather.ProfileAltitudeMSL)],[301 1271.466 7471.466],5e-4);
c{end+1}=claim(calisto,'RH and Down wind are zero', ...
    'notebook humidity and down wind zero','calistoNotebook', ...
    @(s) all(s.Weather.ProfileRelativeHumidity==0) && all(s.Weather.WindNED(:,3)==0),true);
c{end+1}=claim(calisto,'Gusts are disabled.','notebook sinusoid and discrete gusts disabled','calistoNotebook', ...
    @(s) s.Weather.GustEnabled==0 && all(s.Weather.DiscreteGustPeakNED==0),true);
c{end+1}=claim(calisto,'The previous generic vehicle still defaults to that forecast path.', ...
    'generic vehicle weather defaults to the forecast','',@(S) S.genericWeatherSource.Type,'forecast');

% MEKF defaults (docs/theory/mekf-explained.md, docs/procedures/imu-calibration.md).
mekf='docs/theory/mekf-explained.md';
imu='docs/procedures/imu-calibration.md';
c{end+1}=claim(mekf,'| **Power-up** | TRIAD alignment from the first sample sets the attitude (in the default configuration).', ...
    'MEKF aligns from its first samples (zero initial quaternion)','irecDefault', ...
    @(s) s.MEKF.init_attitude_from_sensors && all(s.q0==0),true);
c{end+1}=claim(mekf,'It leaves the roll about the nose unobserved, and it is switched off in the default configuration.', ...
    'MEKF rail direction update off','irecDefault',@(s) s.MEKF.rail_update_enabled,false);
c{end+1}=claim(mekf,'when it stays above 1.5 g for five consecutive samples (0.1 s) the filter declares launch.', ...
    'launch detection 1.5 g, 5 samples, 0.1 s','irecDefault', ...
    @(s) [s.MEKF.launch_detect_threshold/g0 s.MEKF.launch_detect_samples s.MEKF.launch_detect_samples*s.Sensor.Ts],[1.5 5 0.1],1e-12);
c{end+1}=claim(mekf,'That option is off by default, and the biases are held from the pad.', ...
    'MEKF in-flight accelerometer-bias learning off','irecDefault',@(s) s.MEKF.acc_bias_flight_enabled,false);
c{end+1}=claim(mekf,'**The covariance transition is first order** by default (`Φ ≈ I + F·Δt`)', ...
    'MEKF covariance transition order 1','irecDefault',@(s) s.MEKF.phi_order,1);
c{end+1}=claim(imu,"`'none'` (default): no correction, the raw outputs reach the MEKF.", ...
    'calibration correction off by default','irecDefault',@(s) logical(s.NavCalibration.Enabled),false);

% Sensor error profiles (docs/procedures/imu-calibration.md, section 4.4):
% [stressed calibrated], each the largest magnitude over the axes.
c{end+1}=claim(imu,'| Accel bias b_a | m/s² | T2, T6, T7 | 20 mg offset (typ), TCO < 0.2 mg/K | 20 mg | 2 mg |', ...
    'accelerometer bias [mg] by profile','',@(S) profilePair(S,@(e) 1000*max(abs(e.Acc.Error.Bias))/g0),[20 2],1e-9);
c{end+1}=claim(imu,'| Accel K_a: scale factor | – | T2 | not given | 1 % | 0.3 % |', ...
    'accelerometer scale factor [%] by profile','',@(S) profilePair(S,@(e) 100*max(abs(e.Acc.Error.ScaleFactor))),[1 0.3],1e-12);
c{end+1}=claim(imu,'| Accel K_a: non-orthogonality / cross-axis | – | T2 | 0.5 % | 0.5 % | 0.1 % |', ...
    'accelerometer non-orthogonality [%] by profile','',@(S) profilePair(S,@(e) 100*max(abs(e.Acc.Error.NonOrthogonality))),[0.5 0.1],1e-12);
c{end+1}=claim(imu,'| Gyro bias b_g | rad/s | T3, T6, T7 | ±1 °/s, TCO ±0.015 °/s/K | 0.1 °/s | 0.1 °/s |', ...
    'gyro bias [deg/s] by profile','',@(S) profilePair(S,@(e) rad2deg(max(abs(e.Gyro.Error.Bias)))),[0.1 0.1],1e-12);
c{end+1}=claim(imu,'| Gyro K_g: scale factor | – | T4 | ±1 % | 1 % | 0.1 % |', ...
    'gyro scale factor [%] by profile','',@(S) profilePair(S,@(e) 100*max(abs(e.Gyro.Error.ScaleFactor))),[1 0.1],1e-12);
c{end+1}=claim(imu,'| Gyro K_g: non-orthogonality / cross-axis | – | T4 | ±1 % | 1 % | 0.1 % |', ...
    'gyro non-orthogonality [%] by profile','',@(S) profilePair(S,@(e) 100*max(abs(e.Gyro.Error.NonOrthogonality))),[1 0.1],1e-12);
c{end+1}=claim(imu,'| Mag offset b_m (hard iron) | T | T10 | installation-specific | 1 µT | 0.2 µT |', ...
    'magnetometer offset [uT] by profile','',@(S) profilePair(S,@(e) 1e6*max(abs(e.Mag.Error.Bias))),[1 0.2],1e-9);
c{end+1}=claim(imu,'| Mag K_m: scale factor, soft iron | – | T10 | installation-specific | 1 % | 0.2 % |', ...
    'magnetometer scale factor [%] by profile','',@(S) profilePair(S,@(e) 100*max(abs(e.Mag.Error.ScaleFactor))),[1 0.2],1e-12);
c{end+1}=claim(imu,'| Mag rotation to the accelerometer frame | rad | T10 | chip mounting | 2.0° | 0.2° |', ...
    'magnetometer rotation [deg] by profile','',@(S) profilePair(S,@(e) rad2deg(norm(e.Mag.Error.PackageRotation))),[2 0.2],1e-12);

% Entry points and the airbrake example target (simulation.md).
c{end+1}=claim(simulation,'| `runRocketAirbrakeExample.m` | Airbrake guidance toward an editable AGL target (default 3000 m) |', ...
    'airbrake example target 3000 m','',@(S) exampleTarget(S.root),3000);
c{end+1}=claim(simulation,'| `plotTrajectory.m` | 3-D estimated versus true trajectory from an `out` variable |', ...
    'documented entry points exist','',@(S) missingFiles({'runRocketPlant','runRocketAirbrakeExample', ...
    'runRocketCdExample','runRocketCdLookupExample','runRocketForecastExample', ...
    'refreshRocketWeatherForecast','saveRocketWeatherSnapshot','plotTrajectory','main'}),'');
claims=[c{:}];
end

function c=claim(guide,passage,name,preset,actual,expected,tolerance)
if nargin<7, tolerance=0; end
c=struct('Guide',guide,'Passage',char(passage),'Name',name,'Preset',preset, ...
    'Actual',actual,'Expected',{expected},'Tolerance',tolerance);
end

function presetSnapshot=initializePreset(presetRoot,presetSelectors)
% Initialization as the model's InitFcn runs it, in this function's workspace,
% with only the preset's selectors defined. Local names start with "preset" so
% that the settings scripts see no other selector.
presetSelectorNames=fieldnames(presetSelectors);
assert(all(ismember(presetSelectorNames,{'RocketParameterSet','RocketScenario', ...
    'RocketCdLookupSource','RocketWeatherSource','SensorErrorProfile','SensorScenario', ...
    'NavCalibrationSource'})),'DocumentedPresets:Selector','Unknown selector in a preset.');
for presetIndex=1:numel(presetSelectorNames)
    eval([presetSelectorNames{presetIndex} '=presetSelectors.(presetSelectorNames{presetIndex});']);
end
clear presetIndex presetSelectorNames presetSelectors
evalc('run(fullfile(presetRoot,''scripts'',''initialization'',''rocketPlantMain.m''))');
presetSnapshot=struct('Rocket',Rocket,'Weather',Weather,'WeatherSource',WeatherSource, ...
    'Airbrake',Airbrake,'CdLookup',CdLookup,'Sensor',Sensor,'MEKF',MEKF, ...
    'NavCalibration',NavCalibration,'GNSSConfig',GNSSConfig,'Environment',Environment, ...
    'LLA0',LLA0,'q0',q0,'P0',P0);
presetSnapshot.Effective=struct('RocketParameterSet',RocketParameterSet, ...
    'RocketScenario',RocketScenario,'RocketCdLookupSource',RocketCdLookupSource, ...
    'RocketWeatherSource',WeatherSource.Type);
end

function WeatherSource=weatherSourceDefault(sourceRoot,RocketParameterSet) %#ok<INUSD> read by the script
% The weather source settings alone: the generic vehicle's default source is a
% live forecast, which a full initialization would download.
run(fullfile(sourceRoot,'config','environment','weatherSourceSettings.m'));
end

function matches=igrfAtFlightDate(s)
[g,h]=IGRF14(s.Environment.IGRF.DecimalYear);
matches=isequal(s.Environment.IGRF.g,g) && isequal(s.Environment.IGRF.h,h);
end

function values=profilePair(S,quantity)
% One sensor-error quantity for the 'stressed' (default) and 'calibrated' profiles.
assert(strcmp(S.irecDefault.Sensor.ErrorProfile,'stressed') && ...
    strcmp(S.irecCalibrated.Sensor.ErrorProfile,'calibrated'),'DocumentedPresets:Profiles', ...
    'The default and calibrated presets do not carry the stressed and calibrated profiles.');
values=[quantity(S.irecDefault.Sensor) quantity(S.irecCalibrated.Sensor)];
end

function increment=canarioIncrement(s)
% Full-open minus retracted Cd of the total-Cd table: [min max] up to Mach 0.90
% and the value at Mach 1.0.
assert(s.Rocket.UseCdLookup==1 && s.Rocket.CdLookupIsIncremental==0 && s.CdLookup.Mode==2, ...
    'DocumentedPresets:Canario','The preset does not apply a total-Cd Mach table.');
mach=s.CdLookup.MachBreakpoints(:);
levels=s.CdLookup.ControlBreakpoints(:);
delta=s.CdLookup.Table(:,abs(levels-1)<1e-9)-s.CdLookup.Table(:,abs(levels)<1e-9);
increment=[min(delta(mach<=0.9)) max(delta(mach<=0.9)) delta(abs(mach-1)<1e-9)];
end

function difference=firstDifference(a,b)
% Names of the initialized variables that differ between two presets.
names=fieldnames(a);
different=names(~cellfun(@(name) isequaln(a.(name),b.(name)),names));
difference=strjoin(different,', ');
end

function target=exampleTarget(root)
text=fileread(fullfile(root,'scripts','examples','runRocketAirbrakeExample.m'));
token=regexp(text,'airbrakeTargetAGLM\s*=\s*([0-9.eE+-]+)\s*;','tokens','once');
assert(~isempty(token),'DocumentedPresets:ExampleTarget','runRocketAirbrakeExample sets no airbrakeTargetAGLM.');
target=str2double(token{1});
end

function missing=missingFiles(names)
missing=strjoin(names(cellfun(@(name) exist(name,'file')~=2,names)),', ');
end

function text=collapseSpace(text)
text=regexprep(char(text),'\s+',' ');
end

function matches=valuesMatch(actual,expected,tolerance)
if ischar(expected) || isstring(expected)
    matches=(ischar(actual) || isstring(actual)) && strcmp(char(actual),char(expected));
elseif islogical(expected)
    matches=(islogical(actual) || isnumeric(actual)) && isequal(size(actual),size(expected)) && ...
        all(~isnan(double(actual(:)))) && all(logical(actual(:))==expected(:));
else
    matches=isnumeric(actual) && isequal(size(actual),size(expected)) && ...
        all(abs(double(actual(:))-double(expected(:)))<=tolerance);
end
end

function text=describeValue(value)
if ischar(value) || isstring(value)
    text=sprintf('''%s''',char(value));
elseif islogical(value) && isscalar(value)
    text=mat2str(value);
elseif isnumeric(value) || islogical(value)
    text=mat2str(double(value),12);
else
    text=sprintf('<%s>',class(value));
end
end
