function report = checkRocketMonteCarlo()
%CHECKROCKETMONTECARLO Validate sampling and a small coupled smoke campaign.
% INPUT: open NavigationRocketPlant and current settings. OUTPUT: validation
% campaigns/reports below RocketPlant/validation/monte-carlo-check-v1. Checks
% substream repeatability, motor/cache identities, fixed onboard calibration,
% thermodynamic limits, nominal equivalence, apogee/landing censorship and one
% complete recovery flight. It does not run the default 100-flight campaign.
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
addpath(navigationDirectory,fullfile(navigationDirectory,'settings'), ...
    fullfile(navigationDirectory,'functions','aux_MonteCarlo'));
root=fullfile(navigationDirectory,'RocketPlant','validation','monte-carlo-check-v1', ...
    char(datetime('now','TimeZone','UTC','Format','yyyyMMdd_HHmmss_SSS')));
options=rocketMonteCarloSettings();options.MakePlots=false;
% Preserve this established coupled Calisto regression after the analysis
% default moved to IREC. checkIrecConfiguration covers the new inputs.
options.ParameterSet='calisto';options.Scenario='rocketpy-airbrakes';
options.CdLookupSource='canario';
options.OutputDirectory=fullfile(root,'plan');options.RunSimulations=false;
[planned,cases,planSummary]=runRocketMonteCarlo(3,options);
assert(all(planned.Status=="planned") && planSummary.SampleFailures==0);
loaded=load(fullfile(options.OutputDirectory,'manifest.mat'),'nominal');
nominal=loaded.nominal;
for k=1:3
    [repeatVars,repeatSample]=rocketMonteCarloSample(nominal,options,k);
    assert(isequaln(repeatSample,cases(k).Sample) && ...
        isequaln(repeatVars.Rocket,cases(k).Variables.Rocket) && ...
        isequaln(repeatVars.Weather,cases(k).Variables.Weather));
    assert(numel(unique(repeatSample.NoiseSeeds))==40);
    assert(isequaln(repeatVars.Airbrake,nominal.Airbrake) && ...
        isequaln(repeatVars.CdLookup,nominal.CdLookup) && ...
        isequaln(repeatVars.MEKF,nominal.MEKF));
    rocketPlantValidateConfig(repeatVars.Rocket);
    rocketWeatherValidateConfig(repeatVars.Weather,true);
    assert(all(diff(repeatVars.Weather.ProfilePressurePa)<0) && ...
        repeatVars.GNSSConfig.Ts==nominal.GNSSConfig.Ts && ...
        repeatVars.Sensor.Ts==nominal.Sensor.Ts);
    % Sensor systematic errors are dispersed (SEN-18) and their block
    % parameters are rebuilt from the drawn error set.
    assert(~isequal(repeatVars.Sensor.Acc.OR,nominal.Sensor.Acc.OR) && ...
        isequaln(repeatVars.Sensor.Acc,sensorBuildErrors(repeatVars.Sensor.Acc)) && ...
        isequaln(repeatVars.Sensor.Gyro.Error.MountingRotation, ...
        repeatVars.Sensor.ImuBoardRotation+repeatVars.Sensor.Gyro.Error.PackageRotation));
end
assert(~isequaln(cases(1).Sample,cases(2).Sample));
zero=options;names=fieldnames(zero.Uncertainty);
for k=1:numel(names),zero.Uncertainty.(names{k})=zeros(size(zero.Uncertainty.(names{k})));end
zero.RandomizeNoiseSeeds=false;zero.RunSimulations=true;
zero.FlightDurationS=40;zero.OutputDirectory=fullfile(root,'nominal');
[baseline,~,baselineSummary]=runRocketMonteCarlo(1,zero);
assert(baseline.ApogeeObserved && ~baseline.FlightLanded && ...
    baselineSummary.LandingCensored==1 && baselineSummary.Statistics.LandingRangeM.Count==0);
assert(abs(baseline.ApogeeAGL-3504.80886738915)<1e-5, ...
    'RocketMC:NominalEquivalence','Zero-uncertainty campaign changed the current nominal flight.');
varied=options;varied.RunSimulations=true;varied.FlightDurationS=40;
varied.OutputDirectory=fullfile(root,'varied');varied.MakePlots=true;
[results,~,summary]=runRocketMonteCarlo(2,varied);
assert(all(results.ApogeeObserved) && summary.SampleFailures==0 && ...
    summary.SimulationFailures==0 && all(results.Warnings==0));
% A deliberately short run has only a maximum height so far, not an apogee.
short=zero;short.FlightDurationS=3;short.OutputDirectory=fullfile(root,'pre-apogee');
[partial,~,partialSummary]=runRocketMonteCarlo(1,short);
assert(~partial.ApogeeObserved && partialSummary.Statistics.ApogeeAGL.Count==0 && ...
    partialSummary.ObservedApogees==0);
% Recovery uncertainties need a completed-flight check, not only coast data.
complete=varied;complete.MakePlots=false;complete.FlightDurationS=350;
complete.OutputDirectory=fullfile(root,'recovery');
[landed,~,landedSummary]=runRocketMonteCarlo(1,complete);
assert(landed.FlightLanded && isfinite(landed.LandingRangeM) && ...
    landedSummary.Statistics.LandingRangeM.Count==1);
report=struct('Passed',true,'SamplingCases',3,'CoupledSimulations',5, ...
    'RepeatableSubstreams',true,'FixedOnboardCalibration',true, ...
    'NominalApogeeAGL',baseline.ApogeeAGL,'VariedApogeesAGL',results.ApogeeAGL, ...
    'LandingRangeM',landed.LandingRangeM,'LandingTimeModelS',landed.LandingTimeS, ...
    'CensorshipVerified',true,'OutputDirectory',root);
writelines(jsonencode(report,PrettyPrint=true),fullfile(root,'validation.json'));
fprintf('PASS Monte Carlo: sampling, nominal/varied flights, censorship and complete recovery.\n');
end
