%% Pre-Launch Flight Simulation & Dispersion Analysis
% Final simulation before launch: flies one full nominal trajectory with all
% subsystem logs and plots (10 figures + PDF + summary.json), then optionally
% runs a dispersed Monte Carlo campaign on the exact same launch-day setup
% (apogee/drift distributions and 1-sigma/2-sigma/3-sigma landing ellipses).
%
% Usage (from the repository root):
%   setupRocketGNC;
%   runPreLaunchSimulation
%
% Edit the Launch-Day Configuration section below before launch. All outputs
% are saved under results/pre-launch/<Vehicle>-<UTC>/ and a structured report
% is returned in the workspace variable `preLaunchReport`.
%
% Tip: to override fields from a caller without editing this file, define a
% struct named `preLaunchConfig` in the workspace before running this script.

%% Launch-Day Configuration (edit before launch)
cfg = struct();

% --- Vehicle & aerodynamics ---
cfg.Vehicle              = 'irec';             % 'irec' | 'calisto' | 'generic'
cfg.Scenario             = '';                 % '' = vehicle default ('irec-baseline' or 'rocketpy-airbrakes')
cfg.CdLookupSource       = '';                 % '' = vehicle default ('irec-nominal', 'canario', or 'scenario')

% --- Launch weather ---
% 'rocketpy-airbrakes' : standard atmosphere reference (offline)
% 'snapshot'           : frozen real day in data/weather/snapshots/ (offline)
% 'forecast'           : live Open-Meteo GFS forecast for LaunchDateTimeUTC (requires internet)
cfg.WeatherSource        = 'rocketpy-airbrakes';
cfg.WeatherSnapshot      = 'spaceport-america-2024-06-20'; % used only when WeatherSource = 'snapshot'
cfg.LaunchDateTimeUTC    = '';                 % ISO UTC e.g. '2026-06-20T16:00:00Z' ('' = source default)
cfg.TurbulenceW20Mps     = [];                 % [] = default (15 kt = 7.72 m/s light), 0 = off

% --- Launch site & rail overrides ([] keeps the vehicle preset value) ---
cfg.LatitudeDeg          = [];                 % [deg] North positive
cfg.LongitudeDeg         = [];                 % [deg] East positive
cfg.AltitudeMSL          = [];                 % [m] pad elevation above mean sea level
cfg.RailLengthM          = [];                 % [m] effective rail travel
cfg.LaunchInclinationDeg = [];                 % [deg] above horizontal (e.g. 85)
cfg.LaunchHeadingDeg     = [];                 % [deg] clockwise from North (0 = N, 90 = E)
cfg.LaunchRollDeg        = [];                 % [deg] initial roll about body +Z

% --- Avionics, sensors & calibration ---
cfg.SensorErrorProfile   = 'stressed';         % 'stressed' | 'calibrated'
cfg.SensorScenario       = 'nominal';          % 'nominal' | 'gnss-dynamics-limit'
cfg.NavCalibrationSource = 'none';             % 'none' | 'file' | 'simulated'
cfg.NavCalibrationFile   = '';                 % path to .mat file when NavCalibrationSource = 'file'
cfg.SensorThermalEnabled = [];                 % [] = default (0, off), 1 = enable thermal drift model
cfg.SensorThermalOffsetK = [];                 % [] = default (10 K die-above-calibration when enabled)

% --- Airbrake & target ([] keeps the vehicle preset value) ---
cfg.AirbrakeEnabled      = [];                 % [] = preset default (0 for IREC, 1 for Calisto airbrakes)
cfg.TargetApogeeAGLM     = [];                 % [] = preset default (e.g. 3048 for 10,000 ft AGL)

% --- Simulation & Monte Carlo dispersion ---
cfg.FlightSeconds        = 350;                % [s] after ignition (must cover landing)
cfg.MonteCarloRuns       = 20;                 % 0 = nominal flight only; >= 30 recommended for landing ellipses
cfg.MonteCarloSeed       = 20261014;           % reproducible campaign seed
cfg.TargetToleranceM     = 10;                 % [m] apogee tolerance for MC success metric
cfg.LandingEllipseSigma  = [1 2 3];            % [sigma] landing dispersion ellipse levels

% --- Outputs & plotting ---
cfg.ShowPlots            = true;               % true = display figures on screen; false = export PNG/PDF only
cfg.SaveNominalMat       = true;               % save full nominal SimulationOutput to nominal-flight.mat
cfg.SaveMonteCarloMat    = false;              % save each MC run's SimulationOutput (large disk usage)
cfg.OutputDirectory      = '';                 % '' = results/pre-launch/<Vehicle>-<UTC>

%% Optional caller overrides (for automated or scripted invocation)
if exist('preLaunchConfig','var') && isstruct(preLaunchConfig)
    overrideNames = fieldnames(preLaunchConfig);
    for idx = 1:numel(overrideNames)
        fieldName = overrideNames{idx};
        assert(isfield(cfg,fieldName),'PreLaunch:UnknownOption', ...
            'Unknown preLaunchConfig field: %s.',fieldName);
        cfg.(fieldName) = preLaunchConfig.(fieldName);
    end
    clear overrideNames idx fieldName
end

%% Execute pre-launch simulation
preLaunchReport = executePreLaunchSimulation(cfg);
clear cfg

%% ========================================================================
%  Local helper functions
%  ========================================================================

function report = executePreLaunchSimulation(cfg)
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
if isempty(which('postFlightData'))
    run(fullfile(root,'setupRocketGNC.m'));
end

modelName = 'NavigationRocketPlant';
stamp = char(datetime('now','TimeZone','UTC','Format','yyyyMMdd_HHmmss'));
if isempty(cfg.OutputDirectory)
    outDir = fullfile(root,'results','pre-launch',sprintf('%s-%s',cfg.Vehicle,stamp));
else
    outDir = char(cfg.OutputDirectory);
end
nominalDir = fullfile(outDir,'nominal');
mcDir = fullfile(outDir,'monte-carlo');
if ~isfolder(outDir), mkdir(outDir); end
if ~isfolder(nominalDir), mkdir(nominalDir); end

% Preserve session state so this script leaves no leftover selectors or dirty model.
restore = struct( ...
    'ModelName',modelName, ...
    'ModelWasLoaded',bdIsLoaded(modelName), ...
    'PreviousFolder',pwd, ...
    'PreviousPath',path, ...
    'BaseBefore',{evalin('base','who')});
cleanup = onCleanup(@() restoreSession(restore));
cd(root);

started = tic;
fprintf('\n====================================================================\n');
fprintf('  PRE-LAUNCH SIMULATION  (%s UTC)\n',stamp);
fprintf('====================================================================\n');

% 1. Build nominal launch-day configuration in an isolated workspace
fprintf('[1/3] Initializing launch-day configuration...\n');
[vars, weatherInfo] = buildLaunchNominal(root, cfg);

% Load the Simulink model (never modified or saved)
if ~bdIsLoaded(modelName)
    load_system(fullfile(root,'models',[modelName '.slx']));
end

% 2. Run nominal full flight with full subsystem logging and post-flight plots
fprintf('[2/3] Simulating nominal flight (%.0f s after ignition)...\n', cfg.FlightSeconds);
nomTimer = tic;
stopTime = vars.Rocket.IgnitionTime + cfg.FlightSeconds;
nomOut = simulateNominalFlight(modelName, vars, stopTime);
nomData = postFlightData(nomOut, vars, modelName);
nomFiles = postFlightFigures(nomData, nominalDir, struct('Visible', logical(cfg.ShowPlots)));
if cfg.SaveNominalMat
    save(fullfile(nominalDir,'nominal-flight.mat'),'nomOut','vars','weatherInfo','-v7.3');
end
nomElapsed = toc(nomTimer);
fprintf('      Nominal flight complete in %.1f s (%d files in %s)\n', ...
    nomElapsed, numel(nomFiles), nominalDir);

% 3. Run optional Monte Carlo dispersion campaign on the exact same nominal snapshot
mcResult = struct('Enabled', cfg.MonteCarloRuns > 0, 'Runs', cfg.MonteCarloRuns);
if cfg.MonteCarloRuns > 0
    fprintf('[3/3] Running %d Monte Carlo dispersion flights...\n', cfg.MonteCarloRuns);
    mcTimer = tic;
    mcOpts = buildMonteCarloOptions(cfg, vars, mcDir);
    [mcTable, mcAnalysis, mcCases, mcFigs] = runRocketMonteCarloAnalysis( ...
        cfg.MonteCarloRuns, [], mcOpts);
    mcResult.Folder = mcDir;
    mcResult.Results = mcTable;
    mcResult.Cases = mcCases;
    mcResult.Analysis = mcAnalysis;
    mcResult.Figures = mcFigs;
    mcResult.Seconds = toc(mcTimer);
    fprintf('      Monte Carlo complete in %.1f s (%s)\n', mcResult.Seconds, mcDir);
else
    fprintf('[3/3] Monte Carlo skipped (cfg.MonteCarloRuns = 0).\n');
end

totalElapsed = toc(started);

% 4. Assemble and save unified pre-launch briefing JSON
briefing = buildBriefingStruct(cfg, vars, weatherInfo, nomData, mcResult, totalElapsed, stamp);
briefingFile = fullfile(outDir,'pre-launch-summary.json');
writelines(jsonencode(briefing, 'PrettyPrint', true), briefingFile);

% 5. Print readable pre-launch briefing to Command Window
printPreLaunchBriefing(briefing, outDir, nominalDir, mcResult);

report = struct( ...
    'OutputDirectory', outDir, ...
    'BriefingFile', briefingFile, ...
    'Briefing', briefing, ...
    'NominalFolder', nominalDir, ...
    'NominalFiles', {nomFiles}, ...
    'NominalSummary', nomData.Summary, ...
    'NominalData', nomData, ...
    'Variables', vars, ...
    'WeatherInfo', weatherInfo, ...
    'MonteCarlo', mcResult, ...
    'Seconds', totalElapsed);
end

function [vars, weatherInfo] = buildLaunchNominal(root, cfg)
% Run rocketPlantMain.m inside this private function workspace so no selector
% leaks to the base workspace, then apply any launch-day overrides cleanly.
RocketParameterSet = char(cfg.Vehicle); %#ok<NASGU>
if ~isempty(cfg.Scenario)
    RocketScenario = char(cfg.Scenario); %#ok<NASGU>
end
if ~isempty(cfg.CdLookupSource)
    RocketCdLookupSource = char(cfg.CdLookupSource); %#ok<NASGU>
end
RocketWeatherSource = char(cfg.WeatherSource);
if strcmp(RocketWeatherSource, 'snapshot')
    RocketWeatherSnapshot = char(cfg.WeatherSnapshot); %#ok<NASGU>
end
if ~isempty(cfg.LaunchDateTimeUTC)
    RocketWeatherForecastDateTimeUTC = char(cfg.LaunchDateTimeUTC); %#ok<NASGU>
end
SensorErrorProfile = char(cfg.SensorErrorProfile); %#ok<NASGU>
SensorScenario = char(cfg.SensorScenario); %#ok<NASGU>
NavCalibrationSource = char(cfg.NavCalibrationSource);
if strcmpi(NavCalibrationSource, 'file')
    NavCalibrationFile = char(cfg.NavCalibrationFile); %#ok<NASGU>
end

run(fullfile(root,'scripts','initialization','rocketPlantMain.m'));

% --- Apply launch site overrides (must recompute datum, gravity, weather, pressure0) ---
siteChanged = false;
if ~isempty(cfg.LatitudeDeg)
    Rocket.Latitude = deg2rad(cfg.LatitudeDeg);
    siteChanged = true;
end
if ~isempty(cfg.LongitudeDeg)
    Rocket.Longitude = deg2rad(cfg.LongitudeDeg);
    siteChanged = true;
end
if ~isempty(cfg.AltitudeMSL)
    Rocket.AltitudeMSL = double(cfg.AltitudeMSL);
    siteChanged = true;
end

% --- Apply rail overrides ---
railChanged = false;
if ~isempty(cfg.RailLengthM)
    Rocket.RailLength = double(cfg.RailLengthM);
    railChanged = true;
end
if ~isempty(cfg.LaunchInclinationDeg)
    Rocket.LaunchInclination = deg2rad(cfg.LaunchInclinationDeg);
    railChanged = true;
end
if ~isempty(cfg.LaunchHeadingDeg)
    Rocket.LaunchHeading = deg2rad(cfg.LaunchHeadingDeg);
    railChanged = true;
end
if ~isempty(cfg.LaunchRollDeg)
    Rocket.LaunchRoll = deg2rad(cfg.LaunchRollDeg);
    railChanged = true;
end

if siteChanged
    LLA0 = [Rocket.Latitude; Rocket.Longitude; Rocket.AltitudeMSL];
    MEKF.gravity_latitude_rad = LLA0(1);
    run(fullfile(root,'config','navigation','gnssDatumSettings.m'));
    [pressure0,~] = ISA_model(0, LLA0(3)); %#ok<ASGLU>
    switch WeatherSource.Type
        case {'rocketpy-notebook','rocketpy-airbrakes'}
            [Weather, WeatherForecastInfo] = rocketWeatherLoadNotebook(Rocket, Weather, WeatherSource); %#ok<NODEF>
        case 'forecast'
            [Weather, WeatherForecastInfo] = rocketWeatherLoadForecast(Rocket, Weather, WeatherForecast);
        case 'snapshot'
            [Weather, WeatherForecastInfo] = rocketWeatherLoadSnapshot(Rocket, Weather, ...
                WeatherForecast, char(cfg.WeatherSnapshot));
    end
    Weather = rocketWeatherTurbulence(Weather);
    rocketWeatherValidateConfig(Weather, true);
end

if siteChanged || railChanged
    rocketPlantValidateConfig(Rocket);
    RocketInitialState = rocketPlantInitialize(Rocket);
    MEKF.rail_inclination = Rocket.LaunchInclination;
    MEKF.rail_heading = Rocket.LaunchHeading;
    if ~MEKF.init_attitude_from_sensors
        q0 = RocketInitialState(7:10); %#ok<NASGU>
    end
end

% --- Apply turbulence override ---
if ~isempty(cfg.TurbulenceW20Mps)
    Weather.TurbulenceW20 = double(cfg.TurbulenceW20Mps);
    Weather = rocketWeatherTurbulence(Weather);
    rocketWeatherValidateConfig(Weather, true);
end

% --- Apply sensor thermal override ---
if ~isempty(cfg.SensorThermalEnabled)
    Sensor.Thermal.Enabled = double(logical(cfg.SensorThermalEnabled));
end
if ~isempty(cfg.SensorThermalOffsetK)
    Sensor.Thermal.OffsetK = double(cfg.SensorThermalOffsetK); %#ok<STRNU>
end

% --- Apply airbrake & target apogee overrides ---
if ~isempty(cfg.AirbrakeEnabled)
    Airbrake.Enabled = double(logical(cfg.AirbrakeEnabled));
end
if ~isempty(cfg.TargetApogeeAGLM)
    Airbrake.TargetApogeeAGL = double(cfg.TargetApogeeAGLM);
    Airbrake.Curves = rocketAirbrakeReferenceCurves(Airbrake, CdLookup, Airbrake.TargetApogeeAGL); %#ok<STRNU>
end

% Collect the complete initialized snapshot
required = {'Rocket','RocketInitialState','Weather','Airbrake','AirbrakeInitialState', ...
    'CdLookup','Sensor','MEKF','Environment','GNSSConfig','GNSSInitialState', ...
    'GNSSReceiverStateBus','LLA0','stationaryTime','marginTime','P0','q0','p0', ...
    'v0','ba0','bg0','pressure0','g0','NavCalibration'};
vars = struct();
for k = 1:numel(required)
    vars.(required{k}) = eval(required{k});
end
weatherInfo = WeatherForecastInfo;
end

function out = simulateNominalFlight(modelName, vars, stopTime)
% Same subsystem port logging as postFlightSimulate, plus binding block :1649
% to Airbrake.TargetApogeeAGL so target overrides take effect consistently.
wsInfo = whos(get_param(modelName,'ModelWorkspace'));
wsNames = {wsInfo.name};
in = Simulink.SimulationInput(modelName);
in = in.setModelParameter('InitFcn','','FastRestart','off','LoadExternalInput','off', ...
    'CaptureErrors','on','ReturnWorkspaceOutputs','on','StartTime','0', ...
    'StopTime',num2str(stopTime,17),'SimulationMode','normal');
names = fieldnames(vars);
for j = 1:numel(names)
    if ismember(names{j}, wsNames)
        in = in.setVariable(names{j}, vars.(names{j}), 'Workspace', modelName);
    else
        in = in.setVariable(names{j}, vars.(names{j}));
    end
end
in = in.setBlockParameter(Simulink.ID.getFullName([modelName ':1649']), ...
    'Value', 'Airbrake.TargetApogeeAGL');
ls = Simulink.Simulation.LoggingSpecification;
ports = {'Enviroment',1:7; 'Sensors',1:8; 'GNC/Navigation',1:6; 'GNC/Control',1:2; 'Actuator',1};
for b = 1:size(ports,1)
    for p = ports{b,2}
        addSignalsToLog(ls, [modelName '/' ports{b,1}], p);
    end
end
in = in.setLoggingSpecification(ls);
out = sim(in);
assert(isempty(out.ErrorMessage), 'PreLaunch:NominalSimulation', '%s', out.ErrorMessage);
end

function mcOpts = buildMonteCarloOptions(cfg, vars, mcDir)
mcOpts = rocketMonteCarloSettings();
mcOpts.Seed = cfg.MonteCarloSeed;
mcOpts.ParameterSet = char(cfg.Vehicle);
if ~isempty(cfg.Scenario), mcOpts.Scenario = char(cfg.Scenario); end
if ~isempty(cfg.CdLookupSource), mcOpts.CdLookupSource = char(cfg.CdLookupSource); end
mcOpts.WeatherSource = char(cfg.WeatherSource);
if strcmp(mcOpts.WeatherSource,'snapshot')
    mcOpts.WeatherSnapshot = char(cfg.WeatherSnapshot);
end
mcOpts.WeatherDateTimeUTC = char(cfg.LaunchDateTimeUTC);
mcOpts.FlightDurationS = cfg.FlightSeconds;
mcOpts.OutputDirectory = mcDir;
mcOpts.NominalVariables = vars;
mcOpts.TargetToleranceM = cfg.TargetToleranceM;
mcOpts.LandingEllipseSigma = cfg.LandingEllipseSigma;
mcOpts.SaveSimulations = logical(cfg.SaveMonteCarloMat);
mcOpts.MakePlots = true;
if cfg.ShowPlots
    mcOpts.FigureVisible = 'on';
else
    mcOpts.FigureVisible = 'off';
end
if ~isempty(cfg.AirbrakeEnabled), mcOpts.ControlEnabled = double(logical(cfg.AirbrakeEnabled)); end
if ~isempty(cfg.TargetApogeeAGLM), mcOpts.TargetApogeeAGL = double(cfg.TargetApogeeAGLM); end
if ~isempty(cfg.TurbulenceW20Mps), mcOpts.TurbulenceW20 = double(cfg.TurbulenceW20Mps); end
if vars.Sensor.Thermal.Enabled && mcOpts.Uncertainty.SensorThermalOffsetK == 0
    mcOpts.Uncertainty.SensorThermalOffsetK = 10; % standard 10 K dispersion when thermal model is enabled
end
end

function b = buildBriefingStruct(cfg, vars, weatherInfo, nomData, mcResult, totalElapsed, stamp)
R = vars.Rocket;
sm = nomData.Summary;
b = struct();
b.TimestampUTC = stamp;
b.ElapsedSeconds = totalElapsed;
b.Configuration = struct( ...
    'Vehicle', cfg.Vehicle, ...
    'WeatherSource', cfg.WeatherSource, ...
    'WeatherInfo', weatherInfo, ...
    'TurbulenceW20Mps', vars.Weather.TurbulenceW20, ...
    'SiteLatitudeDeg', rad2deg(R.Latitude), ...
    'SiteLongitudeDeg', rad2deg(R.Longitude), ...
    'SiteAltitudeMSLM', R.AltitudeMSL, ...
    'RailLengthM', R.RailLength, ...
    'LaunchInclinationDeg', rad2deg(R.LaunchInclination), ...
    'LaunchHeadingDeg', rad2deg(R.LaunchHeading), ...
    'LaunchRollDeg', rad2deg(R.LaunchRoll), ...
    'SensorErrorProfile', vars.Sensor.ErrorProfile, ...
    'NavCalibrationEnabled', logical(vars.NavCalibration.Enabled), ...
    'SensorThermalEnabled', logical(vars.Sensor.Thermal.Enabled), ...
    'AirbrakeEnabled', logical(vars.Airbrake.Enabled), ...
    'ControlLawMode', vars.Airbrake.ControlLawMode, ...
    'TargetApogeeAGLM', vars.Airbrake.TargetApogeeAGL, ...
    'MonteCarloRuns', cfg.MonteCarloRuns);
b.Nominal = sm;
b.Nominal.LandingNorthM = nomData.Truth.PosNED(end,1);
b.Nominal.LandingEastM = nomData.Truth.PosNED(end,2);

if mcResult.Enabled && isfield(mcResult,'Analysis') && isstruct(mcResult.Analysis)
    A = mcResult.Analysis;
    mcSummary = struct('Runs', cfg.MonteCarloRuns);
    if isfield(A,'Summary')
        mcSummary.Summary = A.Summary;
    end
    if isfield(A,'MetricStatistics') && istable(A.MetricStatistics)
        mcSummary.MetricStatistics = A.MetricStatistics;
    end
    if isfield(A,'LandingDispersion')
        mcSummary.LandingDispersion = A.LandingDispersion;
    end
    b.MonteCarlo = mcSummary;
end
end

function printPreLaunchBriefing(b, outDir, nominalDir, mcResult)
c = b.Configuration;
sm = b.Nominal;
fprintf('\n====================================================================\n');
fprintf('  PRE-LAUNCH BRIEFING\n');
fprintf('====================================================================\n');
fprintf('Vehicle        : %s  (Airbrake: %s, Mode %d, Target %.1f m AGL)\n', ...
    c.Vehicle, onOff(c.AirbrakeEnabled), c.ControlLawMode, c.TargetApogeeAGLM);
fprintf('Site & Rail    : %.5f deg N, %.5f deg E, %.1f m MSL | Rail %.1f m, inc %.1f deg, hdg %.1f deg\n', ...
    c.SiteLatitudeDeg, c.SiteLongitudeDeg, c.SiteAltitudeMSLM, ...
    c.RailLengthM, c.LaunchInclinationDeg, c.LaunchHeadingDeg);
fprintf('Weather        : %s  (Dryden W20 = %.2f m/s)\n', c.WeatherSource, c.TurbulenceW20Mps);
fprintf('Avionics       : %s sensors | Onboard Cal: %s | Thermal: %s\n', ...
    c.SensorErrorProfile, onOff(c.NavCalibrationEnabled), onOff(c.SensorThermalEnabled));

fprintf('\n--- Nominal Flight ---\n');
if isfield(sm,'Apogee')
    ap = sm.Apogee;
    fprintf('Physical Apogee    : %8.1f m AGL  at T+%5.2f s\n', ap.Physical.HeightM, ap.Physical.TimeS);
    fprintf('Navigation Peak    : %8.1f m AGL  at T+%5.2f s  (at apogee: %.1f m)\n', ...
        ap.Estimated.PeakM, ap.Estimated.PeakTimeS, ap.Estimated.AtPhysicalApogeeM);
    fprintf('Apogee Detection   : T+%5.2f s  (latency %+.2f s, Nav height %.1f m)\n', ...
        ap.Detection.TimeS, ap.Detection.LatencyS, ap.Detection.NavigationHeightM);
    fprintf('Ideal COTS Logger  : %8.1f m AGL  (%+.1f m vs physical)\n', ...
        ap.Logger.PeakM, ap.Logger.MinusPhysicalM);
else
    fprintf('Physical Apogee    : %8.1f m AGL  at T+%5.2f s\n', sm.ApogeeHeightAGLM, sm.ApogeeTimeS);
end
fprintf('Kinematics         : Rail exit %.1f m/s | Max speed %.1f m/s (Mach %.2f) | Max q %.1f kPa\n', ...
    sm.RailExitSpeedMps, sm.MaxSpeedMps, sm.MaxMach, sm.MaxDynamicPressurePa/1e3);
fprintf('Recovery           : Drogue %.2f m/s | Main %.2f m/s | Landing T+%.1f s\n', ...
    sm.DrogueDescentMps, sm.MainDescentMps, sm.Events.Landing);
fprintf('Landing Point      : %.1f m range  (North %+.1f m, East %+.1f m)\n', ...
    sm.LandingRangeM, sm.LandingNorthM, sm.LandingEastM);
if isfield(sm,'ApogeeAttitudeErrorDeg')
    fprintf('Nav @ Apogee       : Attitude %.2f deg | Velocity %.2f m/s | Position %.2f m\n', ...
        sm.ApogeeAttitudeErrorDeg, sm.ApogeeVelocityErrorMps, sm.ApogeePositionErrorM);
end
if isfield(sm,'GnssRejected')
    fprintf('Filter Rejections  : GNSS %d/%d | Mag %d/%d\n', ...
        sm.GnssRejected, sm.GnssAccepted + sm.GnssRejected, ...
        sm.MagRejected, sm.MagAccepted + sm.MagRejected);
end

if mcResult.Enabled && isfield(b,'MonteCarlo')
    mc = b.MonteCarlo;
    fprintf('\n--- Monte Carlo Dispersion (%d runs) ---\n', mc.Runs);
    if isfield(mc,'Summary')
        fprintf('Completed / Landed : %d / %d  (Failed: %d)\n', ...
            mc.Summary.CompletedFlights, mc.Summary.ObservedLandings, mc.Summary.FailedFlights);
    end
    if isfield(mc,'MetricStatistics') && istable(mc.MetricStatistics)
        printMetricRow(mc.MetricStatistics, 'ApogeeAGL',       'Apogee AGL [m]    ');
        printMetricRow(mc.MetricStatistics, 'LoggerApogeeAGL', 'COTS Logger [m]   ');
        printMetricRow(mc.MetricStatistics, 'LandingRangeM',   'Landing Range [m] ');
    end
    if isfield(mc,'LandingDispersion') && isfield(mc.LandingDispersion,'Ellipses')
        ld = mc.LandingDispersion;
        fprintf('Mean Landing       : North %+.1f m, East %+.1f m  (N = %d)\n', ...
            ld.Summary.MeanNorthM, ld.Summary.MeanEastM, ld.Summary.N);
        E = ld.Ellipses;
        for k = 1:height(E)
            fprintf('  %g-sigma ellipse  : %.0f x %.0f m (az %.0f deg, inside %d/%d) | Prediction: %.0f x %.0f m\n', ...
                E.Sigma(k), E.SemiMajorM(k), E.SemiMinorM(k), E.MajorAxisAzimuthDeg(k), ...
                E.InsideCount(k), E.N(k), E.PredictionSemiMajorM(k), E.PredictionSemiMinorM(k));
        end
    end
end

fprintf('\nOutputs saved in:\n');
fprintf('  Summary JSON : %s\n', fullfile(outDir,'pre-launch-summary.json'));
fprintf('  Nominal plots: %s\n', nominalDir);
if mcResult.Enabled
    fprintf('  Monte Carlo  : %s\n', mcResult.Folder);
end
fprintf('Total time: %.1f s\n', b.ElapsedSeconds);
fprintf('====================================================================\n\n');
end

function printMetricRow(T, metricName, label)
idx = find(strcmp(string(T.Metric), metricName), 1);
if isempty(idx), return; end
fprintf('%s : mean %7.1f  (std %5.1f | P05 %7.1f | P50 %7.1f | P95 %7.1f)\n', ...
    label, T.Mean(idx), T.StandardDeviation(idx), T.P05(idx), T.Median(idx), T.P95(idx));
end

function s = onOff(flag)
if flag, s = 'ON'; else, s = 'OFF'; end
end

function restoreSession(restore)
if ~restore.ModelWasLoaded && bdIsLoaded(restore.ModelName)
    close_system(restore.ModelName, 0);
end
cd(restore.PreviousFolder);
path(restore.PreviousPath);
added = setdiff(evalin('base','who'), restore.BaseBefore);
added = setdiff(added, {'preLaunchReport'});
if ~isempty(added)
    evalin('base', ['clear ' strjoin(added(:).', ' ')]);
end
end
