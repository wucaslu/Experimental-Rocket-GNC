# System overview

The main model is `models/NavigationRocketPlant.slx`. Its
top level has one subsystem per role:

```mermaid
flowchart LR
    ENV["Enviroment<br/>6-DOF truth plant, motor,<br/>aerodynamics, weather, atmosphere"]
    SEN["Sensors<br/>IMU, magnetometer,<br/>barometer, GNSS"]
    NAV["Navigation<br/>calibration correction,<br/>launch detection, MEKF"]
    CTL["Control<br/>airbrake guidance laws"]
    ACT["Actuator<br/>rate limit, deployment"]
    PA["Performance Analysis"]

    ENV -- "specific force, body rate,<br/>pressure, field, position" --> SEN
    SEN -- "noisy measurements" --> NAV
    NAV -- "position, velocity, attitude,<br/>accelerometer bias" --> CTL
    CTL -- "deployment command" --> ACT
    ACT -- "actual deployment sets Cd" --> ENV
    ENV -. "truth" .-> PA
    NAV -. "estimate" .-> PA
```

(The subsystem is spelled `Enviroment` in the model; searches for the correct
spelling will miss it.) Navigation's launch altitude `h0_m` comes from the
root-level constant `Launch altitude h0` (`LLA0(3)`); the former
`ISA Pressure to Altitude2` round trip was removed (review item ENV-24).

| Subsystem | What it does | Code |
|---|---|---|
| Enviroment | RK4 6-DOF dynamics with a time-varying centre of mass and inertia, solid-motor model (BATES grain regression), Mach/Cd aerodynamics, wind, gusts and optional Dryden turbulence, Earth rotation, IGRF-14 magnetic field at the flight date, parachutes | `src/environment`, `src/environment/motor` |
| Sensors | Datasheet-based error models: bias, scale factor, non-orthogonality, mounting rotation, gyro g-sensitivity, nonlinearity, quantization, latency, white/pink/Brown noise, GNSS errors and faults; temperature-dependent IMU and barometer errors, off by default since 2026-12-14 (when on, die 10 K above the calibration temperature; review item SEN-21) | `config/sensors/sensorSettings.m`, `src/sensors/sensorBuildErrors.m` |
| Navigation | Onboard calibration correction, launch detector, coarse alignment, and a 16-state MEKF: attitude error, velocity, position, gyro bias, accelerometer bias and a barometric atmosphere-scale state | `src/navigation/mekf`, `src/navigation/gnss`, `config/navigation/mekfSettings.m` |
| Control | Airbrake guidance laws, selected by `Airbrake.ControlLawMode`: 0 apogee predictor, 1 RocketPy's documented law, 2 legacy constrained law, 3 finite-horizon LQR, 4 constrained MPC, 5 reference curves; deployment only below `Airbrake.MaxMach` | `src/control/rocketAirbrake*.m`, `config/control/airbrake*.m`; C++ of mode 5 in `cpp/` |
| Actuator | The physical airbrake servo, set in `Rocket` apart from Control's assumptions: slew limit (`AirbrakeMaxLevelRate`, ACT-05), and optional transport delay, target resolution, first-order lag and linkage backlash (`AirbrakeServo*`, `AirbrakeBacklash`, ACT-06, all off by default); its flap position feeds the drag lookup. Mode 1 applies its command directly | model blocks, `config/vehicles/rocketPlantSettings.m` |
| Performance Analysis | Estimate-minus-truth error signals with units for the scopes: attitude error vector and angle (degrees, body axes, sign-invariant), velocity and position in NED (the covariance frame), and gyro and accelerometer bias errors against the effective IMU error the MEKF sees (1 s mean), with the additive-bias difference kept as a diagnostic; writes the `AirbrakeControl` log. The Monte Carlo metrics (`rocketMonteCarloMetrics.m`) and the post-flight tool compute their own errors from the logged truth and Navigation signals with the same conventions | model blocks |

Loop latency from a measurement to the resulting commanded deployment is about
0.12 s, plus actuator slew (ledger section F). The plant output and the IMU,
magnetometer and barometer run on a 0.02 s grid (50 Hz), GNSS at 10 Hz, and
the controller updates at 10 Hz.

`models/legacy/Navigation.slx` is a **legacy replay model**. It replays
`flight_data_corrected.csv` (a RocketPy trajectory) through its own copy of the
Sensors subsystem and an older 15-state MEKF. The review fixes were not ported
to it (NAV-31). Use `NavigationRocketPlant` for any GNC analysis.

Block code inside the model's MATLAB Function blocks has `.m` counterparts in
`src/`. The checks extract the embedded code from the model, so edit the
block and keep the `.m` copy in step. The truth plant's `Rocket_step` and
`Rocket_force_truth` blocks are the exception: they call `rocketPlantStep.m`
and `rocketPlantForces.m` directly (review item ENV-11), so edit those files.
