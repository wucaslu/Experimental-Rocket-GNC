# Simulation and configuration

Run these commands from the repository root.

```matlab
setupRocketGNC;
runRocketPlant
```

`runRocketPlant` simulates `NavigationRocketPlant` once and prints a summary structure (apogee height and
time, drogue, main and landing times, peak speed, masses, navigation position
error). It writes the summary and the truth trajectory, plus
`rocket-full-simulation.mat`, under `results/`. The
run must reach landing, otherwise the summary asserts. That folder is not
tracked and `*.mat` files are no longer git-ignored, so check `git status`
before committing.

Initializing the model runs its `InitFcn`, which executes
[`rocketPlantMain.m`](../../scripts/initialization/rocketPlantMain.m). That script loads every
settings file, selects the vehicle, builds the weather profile, derives the
MEKF error budget from the active sensor profile and puts the results in the
base workspace as `Rocket`, `Weather`, `Sensor`, `MEKF`, `Airbrake`,
`NavCalibration` and so on. To work interactively:

```matlab
open_system('NavigationRocketPlant')
```

Other entry points:

| Script | Purpose |
|---|---|
| `runRocketPlant.m` | One full flight and summary |
| `runRocketAirbrakeExample.m` | Airbrake guidance toward an editable AGL target (default 3000 m) |
| `runRocketCdExample.m`, `runRocketCdLookupExample.m` | Constant-Cd override and the editable Cd lookup table with automatic airbrakes |
| `runRocketForecastExample.m`, `refreshRocketWeatherForecast.m` | Fly or cache a live forecast for a given UTC time |
| `saveRocketWeatherSnapshot.m` | Freeze a past or forecast day at the launch site as a named weather snapshot (`data/weather/snapshots/`) |
| `plotTrajectory.m` | 3-D estimated versus true trajectory from an `out` variable |
| `main.m` | Initializes the legacy `Navigation.slx` |

## Configuration

Settings are plain MATLAB scripts in `config/`. To change a
choice, set a selector variable in the **base workspace before the model is
initialized**:

| Selector | Values (default first) | Effect |
|---|---|---|
| `RocketParameterSet` | `'irec'`, `'calisto'`, `'generic'` | Vehicle and motor |
| `RocketScenario` | `'irec-baseline'` (irec), `'rocketpy-airbrakes'`, `'notebook'` | Launch site, atmosphere, cant |
| `RocketCdLookupSource` | `'irec-nominal'`, `'canario'`, `'scenario'` | Drag table |
| `RocketWeatherSource` | `'rocketpy-airbrakes'`, `'rocketpy-notebook'`, `'forecast'`, `'snapshot'` | Atmosphere and wind |
| `RocketWeatherSnapshot` | a name in `data/weather/snapshots/` | Frozen real day for `'snapshot'`; `RocketWeatherForecastDateTimeUTC` picks the hour |
| `SensorErrorProfile` | `'stressed'`, `'calibrated'` | Systematic IMU, magnetometer and barometer errors |
| `SensorScenario` | `'nominal'`, `'gnss-dynamics-limit'` | Optional sensor event |
| `NavCalibrationSource` | `'none'`, `'file'`, `'simulated'` | Onboard calibration correction before the MEKF |

To switch to the Calisto airbrake example:

```matlab
RocketParameterSet = 'calisto';
RocketScenario = 'rocketpy-airbrakes';
RocketCdLookupSource = 'canario';
```

**Clear selectors when you are done** (`clear RocketParameterSet ...`).
Leftovers in the base workspace silently change the vehicle or the sensors in
later runs (ENV-04). The preset READMEs in
[`data/vehicles/mandioca_2024`](../../data/vehicles/mandioca_2024/README.md) and
[`data/vehicles/rocketpy_calisto`](../../data/vehicles/rocketpy_calisto/README.md)
document the data, coordinates and the clearing steps for each vehicle.

Where the main knobs live:

| File | Contents |
|---|---|
| `rocketPlantSettings.m`, `rocketIrecParameters.m`, `rocketPyCalistoParameters.m` | Vehicle mass, inertia, geometry, rail, launch attitude; touchdown crush (`Rocket.GroundImpactDecel`, 10 g by default, 0 = velocity reset) |
| `rocketMotorSettings.m`, `mandioca_2024/`, `rocketpy_calisto/` | Thrust curves and grain data |
| `weatherSettings.m`, `weatherForecastSettings.m`, `weatherSourceSettings.m` | Atmosphere, wind, gusts, Dryden turbulence (`Weather.TurbulenceW20`, light 15 kt by default, 0 = off), forecast source |
| `config/environment/magneticFieldSettings.m`, `config/environment/IGRF14.m` | Magnetic field: IGRF-14 at the flight date (`Environment.IGRF.DecimalYear`), used by the truth and the onboard field blocks |
| `sensorSettings.m` | Sensor error models and profiles; the sensor temperature model (`Sensor.Thermal`, off by default since 2026-12-14; `Enabled = 1` turns it on: die 10 K above the calibration temperature, 5 K warm-up, -1 K/km in flight) |
| `mekfSettings.m` | MEKF process and measurement noise, gates and options |
| `navCalibrationSettings.m` | Onboard calibration source |
| `airbrakeSettings.m`, `airbrakeLQRSettings.m`, `airbrakeMPCSettings.m` | Control law and its settings |
| `rocketMonteCarloSettings.m` | Monte Carlo seed, distributions and uncertainty scales; on by default: thrust misalignment (`u.ThrustMisalignmentRad`, 0.1°; skipped with a warning for a `MomentumModel` 1 vehicle), the magnetic field anomaly (`u.MagneticAnomalyNT`, WMM2025 error model); off: the sensor temperature spread (`u.SensorThermalOffsetK`, 0 since 2026-12-14; 10 K with the temperature model on), the thrust-line offset (`u.ThrustOffsetM`) and the sinusoid gusts (`u.AdditionalGustRmsNED`, replaced by the Dryden field); `TurbulenceW20` = [] keeps the nominal light turbulence |

In the IREC configuration the airbrakes are disabled (`Airbrake.Enabled = 0`)
because the supplied vehicle has only a nominal drag curve, so there is no
deployment authority by default (CTL-01). Enable them and provide a drag table
with a deployment dependence before judging any controller.

## IMU calibration tools

The BMI088 calibration procedure (multi-position tumble, rate table, Allan
variance, thermal model, magnetometer ellipsoid fit, body alignment and
uncertainty budget) is written up in
[`docs/procedures/imu-calibration.md`](../../docs/procedures/imu-calibration.md).
The data-reduction code is in `src/navigation/calibration/`:

```matlab
report = runImuCalibration();                 % simulate the bench session, calibrate, compare with injected errors
report = runImuCalibration('bench_log.csv');  % calibrate a real bench log
report = runImuAllan();                       % simulated 6 h static record, Allan fit
```

A calibration can be fed back to the simulation with
`NavCalibrationSource = 'file'` or `'simulated'`, which applies it before the
MEKF (NAV-18).
