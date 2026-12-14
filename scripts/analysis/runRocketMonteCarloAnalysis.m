function [results,analysis,cases,figures] = runRocketMonteCarloAnalysis(n,u,options)
%RUNROCKETMONTECARLOANALYSIS Run N coupled flights and plot their distributions.
% [RESULTS,ANALYSIS,CASES,FIGURES] = RUNROCKETMONTECARLOANALYSIS(N,U,OPTIONS)
% runs the open NavigationRocketPlant model with temporary SimulationInputs.
% N is a positive integer number of sampled flights.
% U is a scalar uncertainty structure:
%   U.Distribution = 'normal-lognormal' (default) or 'uniform'.
%   U.Scales = per-parameter numeric uncertainty scales, with names/units
%              matching rocketMonteCarloSettings().Uncertainty. Missing scale
%              fields retain the defaults; zero a scale to freeze that input.
%   U.TruncationSigma = underlying normal cutoff, default 3. This cutoff is
%                       ignored for uniform draws.
% A plain structure of scale fields is also accepted for existing workflows.
% With U empty, uncertainty overrides in OPTIONS are preserved.
% Normal/lognormal scales are additive sigma or relative coefficient of
% variation before truncation. Uniform scales are standard deviations: errors
% are +/-sqrt(3)*sigma and multipliers 1 +/-sqrt(3)*relativeSigma. Uniform
% relative scales must be below 1/sqrt(3) to retain positive properties.
% OPTIONS overrides rocketMonteCarloSettings: seed, rocket/motor/weather/Cd
% sources, target, control, duration, output directory and figure visibility.
% Set NominalVariables to a frozen initialized snapshot to avoid a new weather
% import. RunSimulations=false prepares draws only; it creates no flight plots.
% Noise realizations vary unless OPTIONS.RandomizeNoiseSeeds=false; calibration
% and MEKF/LQR tuning stay fixed. No persistent variables are used.
% RESULTS records every requested flight including sample/simulation failures.
% ANALYSIS contains observed-apogee moments, event counts and Navigation/landing
% statistics. CASES preserves sampled properties/seeds; FIGURES are chart handles.
% Files are exported to a unique campaign directory. Ctrl+C stops the serial
% loop; earlier results.csv rows and manifest.mat remain available for analysis.
%
% Example (open model first):
%   s=rocketMonteCarloSettings();
%   u=struct('Distribution','uniform','Scales',s.Uncertainty);
%   o=struct('FlightDurationS',60,'ControlEnabled',1, ...
%       'Scenario','irec-canario-total','CdLookupSource','canario');
%   [results,analysis]=runRocketMonteCarloAnalysis(10,u,o);

if nargin<1,n=10;end
validateattributes(n,{'numeric'},{'real','finite','scalar','integer','positive'});
previousPath=path;pathCleanup=onCleanup(@() path(previousPath));

defaults=rocketMonteCarloSettings();
if nargin<3,options=struct();end
assert(isstruct(options) && isscalar(options),'RocketMC:Options', ...
    'options must be a scalar structure.');
if nargin<2 || isempty(u)
    u=struct('Distribution',defaults.UncertaintyDistribution, ...
        'Scales',defaults.Uncertainty,'TruncationSigma',defaults.TruncationSigma);
    if isfield(options,'Uncertainty'),u.Scales=options.Uncertainty;end
    if isfield(options,'UncertaintyDistribution'),u.Distribution=options.UncertaintyDistribution;end
    if isfield(options,'TruncationSigma'),u.TruncationSigma=options.TruncationSigma;end
end
assert(isstruct(u) && isscalar(u),'RocketMC:Uncertainty', ...
    'u must be a scalar structure of Distribution, Scales and TruncationSigma.');
if any(isfield(u,{'Distribution','Scales','TruncationSigma'}))
    allowed={'Distribution','Scales','TruncationSigma'};
    assert(all(ismember(fieldnames(u),allowed)),'RocketMC:UncertaintyField', ...
        'Put parameter uncertainty fields inside u.Scales.');
    options.Uncertainty=defaults.Uncertainty;
    if isfield(u,'Scales'),options.Uncertainty=u.Scales;end
    options.UncertaintyDistribution=defaults.UncertaintyDistribution;
    if isfield(u,'Distribution'),options.UncertaintyDistribution=u.Distribution;end
    options.TruncationSigma=defaults.TruncationSigma;
    if isfield(u,'TruncationSigma'),options.TruncationSigma=u.TruncationSigma;end
else
    options.Uncertainty=u;
end
makePlots=defaults.MakePlots;
if isfield(options,'MakePlots'),makePlots=options.MakePlots;end
validateattributes(makePlots,{'logical'},{'scalar'});
options.MakePlots=false; % this wrapper creates the richer analysis charts
[results,cases,runSummary]=runRocketMonteCarlo(n,options);
saved=load(fullfile(runSummary.OutputDirectory,'manifest.mat'),'options','nominal');
analysisOptions=saved.options;
analysisOptions.MakePlots=makePlots && analysisOptions.RunSimulations;
analysisOptions.CdMaximumMach=max(saved.nominal.CdLookup.MachBreakpoints);
if analysisOptions.RunSimulations
    if analysisOptions.MakePlots
        [analysis,figures]=rocketMonteCarloAnalyze(results,analysisOptions);
    else
        savedAnalysis=load(fullfile(runSummary.OutputDirectory,'analysis.mat'),'analysis');
        analysis=savedAnalysis.analysis;
        figures=gobjects(0,1);
    end
    analysis.RunSummary=runSummary;
    analysis.Uncertainty=saved.options.Uncertainty;
    analysis.UncertaintyDistribution=saved.options.UncertaintyDistribution;
    analysis.TruncationSigma=saved.options.TruncationSigma;
else
    analysis=struct('RunSummary',runSummary,'Note', ...
        'Draws prepared only. No simulations, apogee estimates or plots.');
    figures=gobjects(0);
end
save(fullfile(runSummary.OutputDirectory,'analysis.mat'),'analysis','u','runSummary');
writelines(jsonencode(analysis,PrettyPrint=true), ...
    fullfile(runSummary.OutputDirectory,'analysis.json'));
fprintf('Analysis saved: %s\n',runSummary.OutputDirectory);
end
