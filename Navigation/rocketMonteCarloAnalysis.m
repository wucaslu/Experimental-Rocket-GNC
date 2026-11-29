%% Configure the number of flights and uncertainty distribution.
% Open NavigationRocketPlant before running this script. Model files and
% Sensor/MEKF/LQR calibration are preserved by temporary SimulationInputs.
mcNavigationDirectory=fileparts(mfilename('fullpath'));
addpath(mcNavigationDirectory,fullfile(mcNavigationDirectory,'settings'));
n=10; % positive integer; edit for the desired number of simulations
mcDefaults=rocketMonteCarloSettings();
u=struct('Distribution','normal-lognormal', ...
    'Scales',mcDefaults.Uncertainty,'TruncationSigma',3);
% Alternative: u.Distribution='uniform'; scales remain standard deviations.
% Edit individual uncertainties (SI units; angles in radians):
u.Scales.DryMassRelative=0.02;
u.Scales.DragAreaRelative=0.05;
u.Scales.TemperatureK=3;
u.Scales.WindOffsetNED=[2;2;0.25];
% Fields not edited above retain the documented example uncertainty scales.

%% Select the nominal flight and outputs.
% Match the controlled IREC/Canario setup of the preceding Monte Carlo study.
% Forecast is loaded once at initialization, then frozen across all n draws.
options=struct('Seed',20261014,'ParameterSet','irec', ...
    'Scenario','irec-canario-total','CdLookupSource','canario', ...
    'WeatherSource','forecast','ControlEnabled',1,'TargetApogeeAGL',3000, ...
    'FlightDurationS',60,'TargetToleranceM',10,'SimulationMode','accelerator', ...
    'RandomizeNoiseSeeds',true,'SaveSimulations',false, ...
    'MakePlots',true,'FigureVisible','on');
% 60 s observes typical apogees but censors landing. Use 350 for recovery.
% To repeat an archived weather/configuration exactly instead of importing a
% forecast, load its complete vars snapshot and set options.NominalVariables.
% OutputDirectory defaults to a new folder under RocketPlant/validation.

%% Simulate and show statistical/plot analysis.
[results,analysis,cases,figures]=runRocketMonteCarloAnalysis(n,u,options);
disp(analysis.Apogee);
disp(analysis.EventFrequencies);
