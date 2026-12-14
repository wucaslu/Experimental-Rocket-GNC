%% First-approach airbrake guidance; target is height above launch [m].
Airbrake = struct(); % Rebuild onboard settings; remove obsolete mode fields.
Airbrake.TargetApogeeAGL = 3000;
Airbrake.Enabled = 1;
% Independent onboard configuration, rather than access to truth plant or
% weather parameters. Update these nominal values for the flight vehicle.
Airbrake.Ts = 0.02;              % controller/IMU sample period [s]
Airbrake.LaunchAltitudeMSL = 901; % surveyed launch-site MSL altitude [m]
Airbrake.DryMass = 18;           % nominal post-burn mass [kg]
Airbrake.ReferenceArea = pi*0.075^2; % reference frontal area [m^2]
if ~exist('RocketParameterSet','var'), RocketParameterSet='calisto'; end
if strcmp(RocketParameterSet,'calisto')
    % Independent onboard constants from the same published vehicle example.
    % No runtime plant-state or wind access is introduced.
    Airbrake.DryMass = 16.241;
    Airbrake.ReferenceArea = pi*0.0635^2;
    Airbrake.Enabled = 0; % current Calisto analysis: retracted airbrakes
    Airbrake.LaunchAltitudeMSL = 1471.4659423828125; % notebook surveyed MSL
end
if strcmp(RocketParameterSet,'irec')
    Airbrake.DryMass=24.159; % supplied rocket dry properties include motor hardware
    Airbrake.ReferenceArea=pi*0.0858^2;
    Airbrake.LaunchAltitudeMSL=1400;
    Airbrake.Enabled=0; % supplied IREC setup has nominal drag only
end
Airbrake.ControlLawMode = 0;     % 0 predictor; 1 RocketPy; 2 legacy; 3 LQR; 4 MPC; 5 reference curves
Airbrake.LQR = airbrakeLQRSettings(); % independent onboard LQR configuration
Airbrake.MPC = airbrakeMPCSettings(); % fixed-size float32 constrained guidance
Airbrake.ControllerPeriod = 0.1; % 10 Hz example command updates [s]
Airbrake.DeploymentAltitudeAGL = 1500;
Airbrake.DeploymentRate = 0.2;   % example continuous-request limit [level/s]
Airbrake.BoostSpecificForceUp = 30; % observed boost threshold [m/s^2]
Airbrake.CoastSpecificForceUp = -3; % drag-dominated coast threshold [m/s^2]
% Deployment speed gate (review item CTL-04, your decision 2026-12-08): every
% mode except 1 may deploy only below MaxMach, the onboard Mach number of the
% Navigation ground speed (zero-wind estimate) at the onboard ISA sound speed,
% strict <. It replaces the 200 m/s upward-speed gate, kept as MaxUpVelocity
% (Inf disables it; 200 restores the earlier gate in combination with MaxMach).
Airbrake.MaxMach = 0.8;          % all modes except 1: onboard Mach, strict <
Airbrake.MaxUpVelocity = Inf;    % all modes except 1: upward speed [m/s], strict <
Airbrake.StopDownSpeed = 5;      % modes 0/2/3: downward stop threshold [m/s]
Airbrake.ArmHeightAGL = 20;      % reject stationary/pad velocity noise [m]
Airbrake.ArmUpVelocity = 5;      % require observed ascent [m/s]
Airbrake.ApogeeGain = 1/50;      % deployment per metre of predicted excess
Airbrake.CommandStep = 0.1;     % modes 0/2 only: eleven actuator targets
Airbrake.MaxLevelRate = 0.5;     % all modes but 1: actuator slew Control assumes [1/s]; the physical servo is Rocket.AirbrakeMaxLevelRate (ACT-05)
Airbrake.PredictionEvery = 5;    % update forecast every N IMU samples
Airbrake.PredictionStep = 0.1;   % coast integration step [s]
Airbrake.PredictionMaxSteps = 600;
% Nominal onboard drag supports the apogee predictor with either table type.
% These fixed published curves are configuration, not runtime truth access.
if strcmp(RocketParameterSet,'calisto')
    nominalDrag=readmatrix(fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))), ...
        'data','vehicles','rocketpy_calisto','powerOffDragCurve.csv'));
    Airbrake.NominalMach=nominalDrag(:,1);
    Airbrake.NominalCdCoast=nominalDrag(:,2);
end
if strcmp(RocketParameterSet,'irec')
    Airbrake.NominalMach=IrecRocketParameters.AeroMach;
    Airbrake.NominalCdCoast=IrecRocketParameters.AeroCdCoast;
    % Mode 5, the default law since 2026-12-13 (decision 22, your decision);
    % mode 4 before. The airbrake stays disabled until IREC airbrake drag data
    % exist (CTL-01).
    Airbrake.ControlLawMode=5;
    Airbrake.ControllerPeriod=Airbrake.MPC.ControllerPeriod;
    Airbrake.MaxLevelRate=Airbrake.MPC.MaxDeploymentRate;
end
if strcmp(RocketParameterSet,'calisto') && exist('RocketScenario','var') && ...
        strcmp(RocketScenario,'rocketpy-airbrakes')
    Airbrake.Enabled=1;
    Airbrake.ControlLawMode=5;
    Airbrake.ControllerPeriod=Airbrake.MPC.ControllerPeriod;
    Airbrake.LaunchAltitudeMSL=1400;
    Airbrake.MaxLevelRate=Airbrake.MPC.MaxDeploymentRate;
end
% Reference memory: [level; ascentSeen; boostSeen; coastLatched; stopLatched;
% counter; forecastAGL; quantizedTarget; continuousRequest; previousVUp].
% Simulink stores flags (2:5), guidance (6:10) and root Actuator memory (1)
% in separate Unit Delays. Mode 1 keeps a global 10 Hz sample phase.
% Mode 1 uses continuous commands and applies deployment directly, with
% +/-0.02 changes at 10 Hz above 1500 m AGL. Burnout is inferred from IMU.
% It has no speed or Mach gate, command bins or downward stop. Mode 2 retains the
% previous constrained comparison for reproducibility.
% Mode 3 uses continuous Navigation-driven finite-horizon LQR. Its guidance
% memory (6:10) is [phase; held peak; held command; actuator proxy; status].
% MaxMach, MaxUpVelocity and StopDownSpeed apply after inferred burnout. The
% actuator remains separate; the own proxy is driven only by command.
% Mode 4 replaces the active LQR with constrained, move-blocked MPC. The
% same first five guidance states are followed by six explicit warm-start
% rate states in the Simulink Guidance_state Unit Delay. Mode 3 remains a
% selectable comparison. Runtime MPC uses float32 prediction/QP arithmetic.
% Mode 5 is the reference-curve law of a 2025 EuRoC technical report (review
% item CTL-04 study, your decision 2026-12-08): every ControllerPeriod the
% Navigation upward speed is interpolated between two precomputed curves, the
% speed from which a coast with closed or fully open brakes peaks exactly at
% the target (rocketAirbrakeCurveCommand). It uses the modes 0-2 guidance
% memory (command held between updates) and the rate-limited actuator.
% There are no flight timers.
AirbrakeInitialState = zeros(10,1);
rocketPlantValidateCdLookup(CdLookup);
% Mode 5 reference curves for the onboard model and target above. Rebuild them
% (rocketAirbrakeReferenceCurves) after changing TargetApogeeAGL,
% LaunchAltitudeMSL, DryMass, ReferenceArea or CdLookup; mode 5 refuses curves
% built for another target or launch altitude. Built for every vehicle so the
% Airbrake parameter keeps the same fields; only mode 5 reads them.
Airbrake.Curves = rocketAirbrakeReferenceCurves(Airbrake,CdLookup,Airbrake.TargetApogeeAGL);
