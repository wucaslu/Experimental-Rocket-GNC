function options = rocketMonteCarloSettings()
%ROCKETMONTECARLOSETTINGS Editable example uncertainties for coupled flights.
% OPTIONS = ROCKETMONTECARLOSETTINGS() returns runner options and uncertainty
% scales. These illustrative values are not measured manufacturing/weather
% distributions. Replace them with static-fire, survey, calibration and flight
% evidence before interpreting probabilities as operational predictions.
% UncertaintyDistribution='normal-lognormal' bounds underlying normal draws
% at +/-TruncationSigma. 'uniform' uses additive +/-sqrt(3)*sigma and positive
% multipliers 1 +/-sqrt(3)*relativeSigma, preserving the specified untruncated
% standard deviation. Angles are radians, lengths metres, SI otherwise.
options.Seed=20261014;
options.Model='NavigationRocketPlant';
options.ParameterSet='irec';
options.Scenario='irec-baseline';
options.WeatherSource='rocketpy-airbrakes';
options.WeatherSnapshot=''; % with WeatherSource='snapshot': a name in data/weather/snapshots (ENV-18)
options.WeatherDateTimeUTC=''; % forecast/snapshot valid time, ISO UTC; '' = source default
options.CdLookupSource='irec-nominal';
options.FlightDurationS=350; % after nominal ignition; short runs censor landing
options.OutputDirectory=''; % unique folder below results/monte-carlo
options.RunSimulations=true;
options.SaveSimulations=false; % full SimulationOutput is large; manifest always saved
options.MakePlots=true;
options.FigureVisible='on'; % analysis wrapper: visible charts or 'off' for batch export
options.SimulationMode='accelerator'; % use 'normal' to debug; fast restart stays off
options.RandomizeNoiseSeeds=true; % noise levels stay fixed; see u.SensorSystematicRelative
options.TargetToleranceM=10;
options.MeanPrecision=struct(); % optional metric-specific CI half-widths
options.LandingEllipseSigma=[1 2 3]; % landing ellipses in standard deviations (PA-09; analysis only)
options.ControlEnabled=[]; % [] retains nominal initialization setting
options.TargetApogeeAGL=[];
% Dryden turbulence (review item ENV-13): [] keeps the nominal
% Weather.TurbulenceW20 (light, 15 kt, by default; 0 = off); a value [m/s]
% sets W20 for the campaign.
% Each draw gets its own field seed from its own random stream when
% RandomizeNoiseSeeds is true; otherwise the nominal field seed stays.
options.TurbulenceW20=[];
options.TruncationSigma=3;
options.UncertaintyDistribution='normal-lognormal'; % alternative: 'uniform'
options.NominalVariables=[]; % optional complete initialized variables snapshot
options.MotorStaticFireData=[]; % optional measured file/table/time-thrust matrix
options.MotorDataset='';       % optional guarded dataset, e.g. mandioca-2024
options.MotorImportOptions=struct(); % explicit column mapping/endpoint policy
options.MotorType=[];
options.MotorProperties=[];
% Sampling: 'pseudorandom' (default, the Threefry draws of every earlier
% campaign) or 'sobol' (quasi Monte Carlo: runs 1..N are the first N points of
% an Owen-scrambled Sobol sequence mapped through the same inverse CDFs).
% Use N = 2^m runs. The scrambling is drawn from Seed and SobolReplicate:
% at fixed Seed, sensor noise seeds are shared across scrambles. Use distinct
% seeds to include noise uncertainty and rocketMonteCarloCompare to estimate
% mean intervals across replicates. SobolDimensions bounds the
% number of continuous draws per run (71 are used by the IREC defaults: the
% fixed draws; the optional effects come from their own Threefry streams
% since INT-09; needs the Statistics and Machine Learning Toolbox). SobolOrder ([] = call order of the sampler) is
% a permutation of 1:SobolDimensions that moves the most influential draws to
% the best-distributed Sobol dimensions.
options.Sampling='pseudorandom';
options.SobolReplicate=1;
options.SobolDimensions=256;
options.SobolOrder=[];

% All default scale values and provenance live in rocketUncertaintyDatabase.
% Use [~,register]=rocketUncertaintyDatabase(options) after overrides.
options.Uncertainty=rocketUncertaintyDatabase();
end
