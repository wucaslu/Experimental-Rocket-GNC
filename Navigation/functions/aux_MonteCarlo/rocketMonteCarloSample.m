function [vars,sample] = rocketMonteCarloSample(nominal,options,runId)
%ROCKETMONTECARLOSAMPLE Reproducible, physically consistent flight parameters.
% INPUTS: nominal initialized model variables, runner OPTIONS, positive RUNID.
% OUTPUTS: VARS supplies temporary SimulationInput values; SAMPLE records every
% draw and motor-derived factors. Private Threefry substreams avoid changing
% MATLAB's global rng. No persistent state or saved-model changes are used.
% Airbrake/CdLookup/MEKF calibration remain nominal. AxialDragScale represents
% unknown axial Cd*A error while ReferenceArea remains geometric; fin/body
% surface geometry is rebuilt separately. Sensor noise amplitudes remain
% fixed and their seeds are optionally renewed. Sensor systematic errors
% (bias, scale factor, non-orthogonality, mounting rotation, gyro
% g-sensitivity, barometer bias) are drawn around the active
% SensorErrorProfile when u.SensorSystematicRelative > 0.
% options.Sampling='sobol' (default 'pseudorandom') serves every continuous
% draw from run RUNID of an Owen-scrambled Sobol sequence instead of the
% Threefry stream, in the order of the calls below (the draw order is the Sobol
% dimension order unless options.SobolOrder permutes it). The integer noise and
% calibration seeds still come from the Threefry stream. The default path makes
% exactly the draws of earlier versions. Thrust misalignment (u.Thrust*,
% ENV-15), the per-draw Dryden turbulence seed (Weather.TurbulenceW20 > 0,
% ENV-13), the magnetic field anomaly (u.MagneticAnomalyNT, ENV-08) and the
% sensor temperature (u.SensorThermalOffsetK, SEN-21) are drawn after
% everything else, in that order, and only when enabled.
rawStream=RandStream('Threefry','Seed',options.Seed);
rawStream.Substream=runId;
sobol=isfield(options,'Sampling') && strcmp(char(options.Sampling),'sobol');
point=[];
if sobol
    point=rocketMonteCarloSobolPoint(options.Seed,options.SobolReplicate,runId, ...
        options.SobolDimensions,options.SobolOrder);
end
stream=rocketMonteCarloUniforms(rawStream,point);
u=options.Uncertainty;
distribution=struct('Family','normal-lognormal','Bound',options.TruncationSigma);
if isfield(options,'UncertaintyDistribution')
    distribution.Family=char(options.UncertaintyDistribution);
end
assert(ismember(string(distribution.Family),["normal-lognormal","uniform"]), ...
    'RocketMC:Distribution','Unknown uncertainty distribution.');
sample.RunId=runId;
sample.DryMassScale=positive(stream,u.DryMassRelative,distribution);
sample.DryInertiaScale=positive(stream,u.DryInertiaRelative,distribution);
sample.AirframeCenterOffsetM=normal(stream,u.AirframeCenterOfMassM,distribution);
sample.BodyRadiusScale=positive(stream,u.BodyRadiusRelative,distribution);
sample.FinDimensionScale=positive(stream,u.FinDimensionsRelative,distribution);
sample.FinCantOffsetRad=normal(stream,u.FinCantRad,distribution);
sample.FinLiftSlopeScale=positive(stream,u.FinLiftSlopeRelative,distribution);
sample.DragAreaScale=positive(stream,u.DragAreaRelative,distribution);
sample.MotorDryMassScale=positive(stream,u.MotorDryMassRelative,distribution);
sample.MotorInertiaScale=positive(stream,u.MotorInertiaRelative,distribution);
sample.MotorPositionOffsetM=normal(stream,u.MotorPositionM,distribution);
sample.MotorDryCenterOffsetM=normal(stream,u.MotorDryCenterOfMassM,distribution);
sample.GrainDensityScale=positive(stream,u.GrainDensityRelative,distribution);
sample.GrainDimensionScale=positive(stream,u.GrainDimensionsRelative,distribution);
sample.FuelMassScale=positive(stream,u.FuelMassRelative,distribution);
sample.OxidizerMassScale=positive(stream,u.OxidizerMassRelative,distribution);
sample.ExhaustVelocityScale=positive(stream,u.ExhaustVelocityRelative,distribution);
sample.BurnTimeScale=positive(stream,u.BurnTimeRelative,distribution);
sample.RailLengthScale=positive(stream,u.RailLengthRelative,distribution);
sample.LaunchInclinationOffsetRad=normal(stream,u.LaunchInclinationRad,distribution);
sample.LaunchHeadingOffsetRad=normal(stream,u.LaunchHeadingRad,distribution);
sample.LaunchRollOffsetRad=normal(stream,u.LaunchRollRad,distribution);
sample.LaunchAltitudeOffsetM=normal(stream,u.LaunchAltitudeM,distribution);
sample.IgnitionTimeOffsetS=normal(stream,u.IgnitionTimeS,distribution);
sample.DrogueCdSScale=positive(stream,u.CanopyCdSRelative,distribution);
sample.MainCdSScale=positive(stream,u.CanopyCdSRelative,distribution);
sample.DrogueInflationScale=positive(stream,u.CanopyInflationRelative,distribution);
sample.MainInflationScale=positive(stream,u.CanopyInflationRelative,distribution);
sample.DrogueLagOffsetS=normal(stream,u.RecoveryLagS,distribution);
sample.MainLagOffsetS=normal(stream,u.RecoveryLagS,distribution);
sample.MainTriggerOffsetM=normal(stream,u.MainTriggerAltitudeM,distribution);
sample.TemperatureOffsetK=normal(stream,u.TemperatureK,distribution);
sample.PressureScale=positive(stream,u.PressureRelative,distribution);
sample.LapseRateOffsetKpm=normal(stream,u.LapseRateKpm,distribution);
sample.RelativeHumidityOffset=normal(stream,u.RelativeHumidity,distribution);
sample.WindOffsetNED=normal(stream,u.WindOffsetNED,distribution);
sample.WindShearNED=normal(stream,u.WindShearNED,distribution);
sample.GustRmsNED=abs(normal(stream,u.AdditionalGustRmsNED,distribution));
sample.GustPhases=2*pi*rand(stream,size(nominal.Weather.GustPhases));
if all(u.AdditionalGustRmsNED==0),sample.GustPhases=nominal.Weather.GustPhases;end
sample.NavPositionErrorNEDM=normal(stream,u.NavPositionNEDM,distribution);
sample.NavVelocityErrorNEDMps=normal(stream,u.NavVelocityNEDMps,distribution);
sample.NavAttitudeErrorRad=normal(stream,u.NavAttitudeRad,distribution);
sample.NavGyroBiasErrorRadps=normal(stream,u.NavGyroBiasRadps,distribution);
sample.NavAccelBiasErrorMps2=normal(stream,u.NavAccelBiasMps2,distribution);
vars=nominal;
R=nominal.Rocket;
R.DryMass=R.DryMass*sample.DryMassScale;
R.DryInertia=R.DryInertia*sample.DryMassScale*sample.DryInertiaScale;
R.DryCenterOfMassZ=R.DryCenterOfMassZ+sample.AirframeCenterOffsetM;
R.BodyRadius=R.BodyRadius*sample.BodyRadiusScale;
R.ReferenceArea=pi*R.BodyRadius^2;
R.NoseBaseRadius=R.NoseBaseRadius*sample.BodyRadiusScale;
R.TailTopRadius=R.TailTopRadius*sample.BodyRadiusScale;
R.TailBottomRadius=R.TailBottomRadius*sample.BodyRadiusScale;
finNames={'FinRootChord','FinTipChord','FinSpan','FinSweepLength'};
for k=1:numel(finNames),R.(finNames{k})=R.(finNames{k})*sample.FinDimensionScale;end
R.FinCant=R.FinCant+sample.FinCantOffsetRad;
R.FinLiftSlope2D=R.FinLiftSlope2D*sample.FinLiftSlopeScale;
R.RailLength=R.RailLength*sample.RailLengthScale;
R.LaunchInclination=R.LaunchInclination+sample.LaunchInclinationOffsetRad;
assert(R.LaunchInclination>0 && R.LaunchInclination<=pi/2, ...
    'RocketMC:Inclination','Sampled rail inclination must be in (0,pi/2].');
R.LaunchHeading=mod(R.LaunchHeading+sample.LaunchHeadingOffsetRad,2*pi);
R.LaunchRoll=R.LaunchRoll+sample.LaunchRollOffsetRad;
R.AltitudeMSL=R.AltitudeMSL+sample.LaunchAltitudeOffsetM;
R.IgnitionTime=R.IgnitionTime+sample.IgnitionTimeOffsetS;
assert(R.IgnitionTime>=0,'RocketMC:Ignition','Sampled ignition cannot precede model time zero.');
R.DrogueCdS=R.DrogueCdS*sample.DrogueCdSScale;
R.MainCdS=R.MainCdS*sample.MainCdSScale;
R.DrogueInflationTime=R.DrogueInflationTime*sample.DrogueInflationScale;
R.MainInflationTime=R.MainInflationTime*sample.MainInflationScale;
R.DrogueLag=max(0,R.DrogueLag+sample.DrogueLagOffsetS);
R.MainLag=max(0,R.MainLag+sample.MainLagOffsetS);
R.MainAltitudeAGL=max(0,R.MainAltitudeAGL+sample.MainTriggerOffsetM);
[R,motorInfo]=rocketMonteCarloMotor(nominal.Rocket,R,sample);
R.AxialDragScale=sample.DragAreaScale;
if isfield(nominal.Rocket,'AxialDragScale')
    R.AxialDragScale=nominal.Rocket.AxialDragScale*sample.DragAreaScale;
end
rocketPlantValidateConfig(R);
vars.Rocket=R;
vars.Weather=rocketMonteCarloWeather(nominal.Weather,nominal.Rocket,R,sample);
vars.Rocket.WindAltitude=vars.Weather.WindAltitudeAGL;
vars.Rocket.WindNED=vars.Weather.WindNED;
vars.RocketInitialState=rocketPlantInitialize(vars.Rocket);
vars.LLA0=[R.Latitude;R.Longitude;R.AltitudeMSL];
% Rail uncertainty is true geometry; onboard initial attitude retains its
% nominal surveyed value plus a separate initial-estimate error.
if norm(nominal.q0)<0.5
    % Zero quaternion: the MEKF aligns from its own sensors (NAV-09), so
    % there is no initial-estimate error to apply.
    vars.q0=nominal.q0;
else
    vars.q0=attitudeError(nominal.q0,sample.NavAttitudeErrorRad);
end
vars.p0=nominal.p0+sample.NavPositionErrorNEDM;
vars.v0=nominal.v0+sample.NavVelocityErrorNEDMps;
vars.bg0=nominal.bg0+sample.NavGyroBiasErrorRadps;
vars.ba0=nominal.ba0+sample.NavAccelBiasErrorMps2;
vars.Airbrake.LaunchAltitudeMSL=R.AltitudeMSL; % known surveyed site per case
if isfield(vars.Airbrake,'Curves') && vars.Airbrake.Curves.LaunchAltitudeMSL~=R.AltitudeMSL
    % Mode 5 reference curves use the onboard atmosphere at the launch site.
    vars.Airbrake.Curves=rocketAirbrakeReferenceCurves(vars.Airbrake,vars.CdLookup, ...
        vars.Airbrake.Curves.TargetAGL);
end
[vars.pressure0,~]=ISA_model(0,vars.LLA0(3)); % nominal startup model, not true weather
if sample.LaunchAltitudeOffsetM~=0 && vars.Sensor.GPS.SourceAltitudeIsMSL
    vars.Sensor.GPS.GeoidSeparation=geoidheight(rad2deg(R.Latitude), ...
        mod(rad2deg(R.Longitude),360),'EGM96');
end
if options.RandomizeNoiseSeeds
    seeds=zeros(40,1);
    for seedIndex=1:40
        candidate=randi(stream,2147483646);
        while any(seeds(1:seedIndex-1)==candidate)
            candidate=randi(stream,2147483646);
        end
        seeds(seedIndex)=candidate;
    end
    sample.NoiseSeeds=seeds;
    names={'Gyro','Acc','Mag'}; kinds={'Brown','White','Pink'}; index=0;
    for k=1:numel(names)
        for j=1:numel(kinds)
            vars.Sensor.(names{k}).Noise.(kinds{j}).Seed=seeds(index+(1:3));
            index=index+3;
        end
    end
    for j=1:numel(kinds)
        index=index+1;vars.Sensor.Baro.Noise.(kinds{j}).Seed=seeds(index);
    end
    vars.Sensor.GPS.Seed=seeds(31:40);
else
    sample.NoiseSeeds=zeros(0,1);
end
% Sensor systematic errors (review item SEN-18, phase 1): zero-mean draws
% whose standard deviation is the profile's deterministic magnitude times
% u.SensorSystematicRelative. They come last in the stream, so every earlier
% draw is unchanged. Gyroscope and accelerometer share one board-rotation draw
% (one BMI088 package); the magnetometer is mounted separately.
sample.SensorErrors=struct();
if isfield(u,'SensorSystematicRelative') && u.SensorSystematicRelative>0 && ...
        isfield(nominal.Sensor,'ImuBoardRotation')
    scale=u.SensorSystematicRelative;
    draw=@(value) normal(stream,scale*abs(value),distribution);
    board=draw(nominal.Sensor.ImuBoardRotation);
    sensorNames={'Gyro','Acc','Mag'};
    for k=1:numel(sensorNames)
        e=nominal.Sensor.(sensorNames{k}).Error;
        e.Bias=draw(e.Bias);
        e.ScaleFactor=draw(e.ScaleFactor);
        e.NonOrthogonality=draw(e.NonOrthogonality);
        e.PackageRotation=draw(e.PackageRotation);
        if strcmp(sensorNames{k},'Mag')
            e.MountingRotation=e.PackageRotation;
        else
            e.MountingRotation=board+e.PackageRotation;
        end
        if isfield(e,'GSensitivity'),e.GSensitivity=draw(e.GSensitivity);end
        vars.Sensor.(sensorNames{k}).Error=e;
        vars.Sensor.(sensorNames{k})=sensorBuildErrors(vars.Sensor.(sensorNames{k}));
        sample.SensorErrors.(sensorNames{k})=e;
    end
    vars.Sensor.ImuBoardRotation=board;
    sample.SensorErrors.ImuBoardRotation=board;
    vars.Sensor.Baro.Bias=draw(nominal.Sensor.Baro.Bias);
    sample.SensorErrors.BaroBias=vars.Sensor.Baro.Bias;
end
% Onboard calibration of each dispersed sensor set (review item NAV-18). With
% NavCalibration.Mode 2 (simulated), every Monte Carlo IMU is calibrated on its
% own simulated bench session (imuSimulatedBenchCalibration, about 10 s). The
% seed is drawn last, so every earlier draw is unchanged, and nothing is
% drawn in the other modes. The MEKF tuning stays nominal.
sample.NavCalibrationSeed=NaN;
if isfield(vars,'NavCalibration') && vars.NavCalibration.Enabled && ...
        isfield(vars.NavCalibration,'Mode') && isequal(vars.NavCalibration.Mode,2)
    calibrationSeed=randi(stream,2^31-1);
    addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'aux_Calibration'));
    vars.NavCalibration=imuSimulatedBenchCalibration(vars.Sensor,struct('Seed',calibrationSeed));
    sample.NavCalibrationSeed=calibrationSeed;
end
% Thrust misalignment (review item ENV-15) and the Dryden turbulence seed
% (ENV-13) are drawn last and only when enabled, so every earlier draw, and
% every campaign with both off, is unchanged. The tilt angle and the lateral
% offset each take a signed normal draw toward a uniform azimuth in [0,pi)
% about the nominal thrust axis (Le et al. 2021). A vehicle in RocketPy
% replay mode (Rocket.MomentumModel 1) keeps RocketPy's axial thrust line:
% both are skipped there without drawing (runRocketMonteCarlo warns once
% per campaign; since 2026-12-11 the misalignment is on by default).
replayMode=isfield(vars.Rocket,'MomentumModel') && vars.Rocket.MomentumModel==1;
sample.ThrustMisalignmentRad=0;
sample.ThrustMisalignmentAzimuthRad=0;
sample.ThrustOffsetM=0;
sample.ThrustOffsetAzimuthRad=0;
if ~replayMode && isfield(u,'ThrustMisalignmentRad') && u.ThrustMisalignmentRad>0
    sample.ThrustMisalignmentRad=normal(stream,u.ThrustMisalignmentRad,distribution);
    sample.ThrustMisalignmentAzimuthRad=pi*rand(stream,[1 1]);
end
if ~replayMode && isfield(u,'ThrustOffsetM') && u.ThrustOffsetM>0
    sample.ThrustOffsetM=normal(stream,u.ThrustOffsetM,distribution);
    sample.ThrustOffsetAzimuthRad=pi*rand(stream,[1 1]);
end
if sample.ThrustMisalignmentRad~=0 || sample.ThrustOffsetM~=0
    [vars.Rocket.ThrustDirection,vars.Rocket.ThrustOffset]=misalignThrust(vars.Rocket,sample);
    rocketPlantValidateConfig(vars.Rocket);
end
sample.TurbulenceSeed=NaN;
if isfield(vars.Weather,'TurbulenceW20') && vars.Weather.TurbulenceW20>0
    sample.TurbulenceSeed=randi(stream,2^31-1);
    vars.Weather.TurbulenceSeed=sample.TurbulenceSeed;
    vars.Weather=rocketWeatherTurbulence(vars.Weather);
    rocketWeatherValidateConfig(vars.Weather,true);
end
% Local magnetic field anomaly (review item ENV-08), drawn after everything
% else and only when enabled: one constant North-East-Down vector per flight
% with the u.MagneticAnomalyNT standard deviations, added by the truth field
% block only (the onboard IGRF reference does not know it).
sample.MagneticAnomalyNED=zeros(3,1);
if isfield(u,'MagneticAnomalyNT') && any(u.MagneticAnomalyNT(:)>0)
    sample.MagneticAnomalyNED=1e-9*normal(stream,u.MagneticAnomalyNT(:),distribution);
    vars.Environment.IGRF.AnomalyNED=sample.MagneticAnomalyNED;
end
% Sensor temperature (review item SEN-21), drawn after everything else and
% only when enabled: the die-minus-calibration offset and every temperature
% coefficient (zero-mean, standard deviation = its nominal magnitude).
sample.SensorThermalOffsetK=NaN;
sample.SensorThermal=struct();
if isfield(u,'SensorThermalOffsetK') && u.SensorThermalOffsetK>0 && ...
        isfield(nominal.Sensor,'Thermal')
    draw=@(value) normal(stream,abs(value),distribution);
    vars.Sensor.Thermal.Enabled=1;
    vars.Sensor.Thermal.OffsetK=nominal.Sensor.Thermal.OffsetK+ ...
        normal(stream,u.SensorThermalOffsetK,distribution);
    for name={'Gyro','Acc'}
        coefficients=nominal.Sensor.(name{1}).Thermal;
        coefficients.BiasPerK=draw(coefficients.BiasPerK);
        coefficients.ScaleFactorPerK=draw(coefficients.ScaleFactorPerK);
        vars.Sensor.(name{1}).Thermal=coefficients;
        sample.SensorThermal.(name{1})=coefficients;
    end
    vars.Sensor.Baro.Thermal.PressurePerK=draw(nominal.Sensor.Baro.Thermal.PressurePerK);
    sample.SensorThermal.BaroPressurePerK=vars.Sensor.Baro.Thermal.PressurePerK;
    sample.SensorThermalOffsetK=vars.Sensor.Thermal.OffsetK;
end
vars.GNSSConfig=vars.Sensor.GPS;
vars.GNSSInitialState=gnssPositionInitialize(vars.LLA0,vars.GNSSConfig);
sample.Motor=motorInfo;
sample.PropellantGeometryEnabled=R.Motor.Properties.GrainInertiaEnabled>.5;
sample.FuelMassScaleActive=~sample.PropellantGeometryEnabled;
sample.OxidizerMassScaleActive=R.Motor.Properties.OxidizerInitialMass>0;
if sobol
    sample.SobolReplicate=options.SobolReplicate;
    sample.SobolDimensionsUsed=stream.Used;
end
end

function value=normal(stream,sigma,distribution)
if strcmp(distribution.Family,'uniform')
    value=sqrt(3)*sigma.*(2*rand(stream,size(sigma))-1);
    return
end
% Inverse-CDF draw needs no Statistics Toolbox and no rejection loop.
bound=distribution.Bound;
lower=.5*(1+erf(-bound/sqrt(2)));upper=1-lower;
z=sqrt(2)*erfinv(2*(lower+(upper-lower)*rand(stream,size(sigma)))-1);
value=sigma.*z;
end

function value=positive(stream,relativeSigma,distribution)
if strcmp(distribution.Family,'uniform')
    assert(all(relativeSigma(:)<1/sqrt(3)),'RocketMC:UniformSupport', ...
        'Uniform positive multipliers need relative uncertainty below 1/sqrt(3).');
    value=1+normal(stream,relativeSigma,distribution);
    return
end
logSigma=sqrt(log1p(relativeSigma.^2));
value=exp(-.5*logSigma.^2+normal(stream,logSigma,distribution));
end

function [direction,offset]=misalignThrust(R,sample)
% Tilt the thrust direction and offset the thrust line about the nominal axis.
axis=R.ThrustDirection/norm(R.ThrustDirection);
first=cross(axis,[1;0;0]);
if norm(first)<1e-6,first=cross(axis,[0;1;0]);end
first=first/norm(first);
second=cross(axis,first);
angle=sample.ThrustMisalignmentRad;
toward=sample.ThrustMisalignmentAzimuthRad;
direction=cos(angle)*axis+sin(angle)*(cos(toward)*first+sin(toward)*second);
toward=sample.ThrustOffsetAzimuthRad;
offset=R.ThrustOffset+sample.ThrustOffsetM*(cos(toward)*first+sin(toward)*second);
end

function q=attitudeError(nominal,error)
angle=norm(error);
delta=[zeros(3,1);1];
if angle>0,delta=[error*sin(angle/2)/angle;cos(angle/2)];end
nominal=nominal(:)/norm(nominal);
q=[delta(4)*nominal(1:3)+nominal(4)*delta(1:3)+cross(delta(1:3),nominal(1:3)); ...
    delta(4)*nominal(4)-dot(delta(1:3),nominal(1:3))];
q=q/norm(q);
end
