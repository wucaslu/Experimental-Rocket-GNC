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
% independent replicates give independent randomizations, and the spread of
% a statistic across replicates is its error (the iid Student-t limits of the
% analysis do not apply to one Sobol campaign). SobolDimensions bounds the
% number of continuous draws per run (71 are used by the IREC defaults: the
% fixed draws; the optional effects come from their own Threefry streams
% since INT-09; needs the Statistics and Machine Learning Toolbox). SobolOrder ([] = call order of the sampler) is
% a permutation of 1:SobolDimensions that moves the most influential draws to
% the best-distributed Sobol dimensions.
options.Sampling='pseudorandom';
options.SobolReplicate=1;
options.SobolDimensions=256;
options.SobolOrder=[];

u.DryMassRelative=.02;
u.DryInertiaRelative=.05;
u.AirframeCenterOfMassM=.005;
u.BodyRadiusRelative=.003;
u.FinDimensionsRelative=.005;
u.FinCantRad=deg2rad(.05);
u.FinLiftSlopeRelative=.03;
u.DragAreaRelative=.05; % effective axial Cd*A uncertainty, not a radius error
u.MotorDryMassRelative=.02;
u.MotorInertiaRelative=.05;
u.MotorPositionM=.003;
u.MotorDryCenterOfMassM=.003;
u.GrainDensityRelative=.01;
u.GrainDimensionsRelative=.003;
u.FuelMassRelative=.02; % only non-geometric motors; BATES mass follows geometry
u.OxidizerMassRelative=.02; % inactive for a solid without a separate oxidizer
u.ExhaustVelocityRelative=.02;
u.BurnTimeRelative=.02;
u.RailLengthRelative=.01;
u.LaunchInclinationRad=deg2rad(.25);
u.LaunchHeadingRad=deg2rad(1);
u.LaunchRollRad=deg2rad(1);
u.LaunchAltitudeM=0; % optional surveyed-site variation; datum rebuilt when changed
u.IgnitionTimeS=0; % onboard stationary interval stays nominal if this is varied
u.CanopyCdSRelative=.10;
u.CanopyInflationRelative=.10;
u.RecoveryLagS=.10;
u.MainTriggerAltitudeM=10;
u.TemperatureK=3;
u.PressureRelative=.01;
u.LapseRateKpm=.0002;
u.RelativeHumidity=.10;
u.WindOffsetNED=[2;2;.25]; % additive: a zero nominal wind still varies
u.WindShearNED=[.4;.4;.05]; % m/s per km AGL
% Sinusoid gusts: off since 2026-12-11, the Dryden field (Weather.TurbulenceW20)
% replaces them; [.6;.6;.1] restores the earlier campaigns. The stream still
% consumes these draws, so every other draw is unchanged.
u.AdditionalGustRmsNED=[0;0;0]; % magnitude of bounded normal draws
u.NavPositionNEDM=[.5;.5;1];
u.NavVelocityNEDMps=[.1;.1;.1];
u.NavAttitudeRad=deg2rad([1;1;2]);
u.NavGyroBiasRadps=.005*ones(3,1);
u.NavAccelBiasMps2=.05*ones(3,1);
% Sensor systematic errors: each bias, scale factor, non-orthogonality,
% mounting rotation and g-sensitivity term is drawn with sigma = this factor
% times its SensorErrorProfile magnitude (0 keeps the deterministic profile).
u.SensorSystematicRelative=1;
% Thrust misalignment (review item ENV-15), 0 = off; 0.1 deg by default since
% 2026-12-11 (decision 34).
% runRocketMonteCarlo skips it, with a warning, for a vehicle with
% Rocket.MomentumModel 1 (the RocketPy comparison mode). Each draw tilts the
% thrust direction by an angle drawn with this standard deviation toward a
% uniform azimuth, as in Le et al. 2021 (doi 10.1007/s42405-021-00383-x:
% 0.1 deg; most fixed-nozzle solid motors stay below 0.25 deg). ThrustOffsetM
% offsets the thrust line laterally the same way (no published value found).
% Each has its own random stream, so switching it changes no other draw. They
% need MomentumModel 0 (mode 1 replays RocketPy's axial thrust line).
u.ThrustMisalignmentRad=deg2rad(.1);
u.ThrustOffsetM=0;
% Local magnetic field anomaly (review item ENV-08): the crustal and external
% field that the onboard IGRF model does not know, constant over a flight and
% added to the truth field only. Standard deviations [nT] along North, East
% and Down: the WMM2025 error model, X 137, Y 89, Z 141 nT (NOAA NCEI, "WMM
% accuracy, limitations and error model", Table 3). Own random stream;
% zeros(3,1) turns it off.
u.MagneticAnomalyNT=[137;89;141];
% Sensor temperature (review item SEN-21), 0 = off; 10 K by default since
% 2026-12-11 (decision 34). A standard deviation [K]
% here switches the temperature model on in every draw
% (Sensor.Thermal.Enabled = 1): the die-minus-calibration offset is drawn
% around Sensor.Thermal.OffsetK with it, and every temperature coefficient
% (gyroscope and accelerometer bias and scale factor per axis, barometer) is
% a zero-mean normal draw with its sensorSettings.m magnitude as standard
% deviation (the data sheets give typical values and no sign). Warm-up and
% the change in flight stay as set in sensorSettings.m. Own random stream.
% The 2026-12-10 study (SEN-21) used offsets of 10 to 25 K.
u.SensorThermalOffsetK=10;
options.Uncertainty=u;
end
