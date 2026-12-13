# Experimental Rocket GNC

A MATLAB/Simulink closed-loop simulation of the guidance, navigation and
control (GNC) system of an experimental sounding rocket (Projeto Jupiter). A
6-DOF truth plant flies the rocket, a sensor model turns the truth into
BMI088 / LIS3MDL / MS5611 / MAX-M10S measurements, a 16-state multiplicative
extended Kalman filter (MEKF) estimates the state onboard, and an airbrake
controller acts on the estimate.

The default vehicle is the IREC rocket with the Mandioca solid motor. The
RocketPy "Calisto" example and a generic demonstration rocket are also
available.

> **Status.** The model is a research and analysis tool, not a flight-qualified
> design. Many inputs are placeholders (see ENV-07 in the ledger), and no real
> flight or bench logs have been used to tune it (VAL-01). Navigation review
> fixes are done; Control, Actuator, Performance Analysis and Enviroment fixes
> are reviewed but not started. Two tracked checks still fail (see
> [Verification](#verification)). `Navigation/RocketPlant/review-issues.md` is
> the record of every open and closed finding.

## Contents

- [How the model is organised](#how-the-model-is-organised)
- [Requirements](#requirements)
- [Quick start](#quick-start)
- [Configuration](#configuration)
- [Monte Carlo studies](#monte-carlo-studies)
- [IMU calibration tools](#imu-calibration-tools)
- [Verification](#verification)
- [Repository layout](#repository-layout)
- [Documentation and the issue ledger](#documentation-and-the-issue-ledger)
- [Things that will surprise you](#things-that-will-surprise-you)
- [License](#license)

## How the model is organised

The main model is `Navigation/RocketPlant/NavigationRocketPlant.slx`. Its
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
| Enviroment | RK4 6-DOF dynamics with a time-varying centre of mass and inertia, solid-motor model (BATES grain regression), Mach/Cd aerodynamics, wind, gusts and optional Dryden turbulence, Earth rotation, IGRF-14 magnetic field at the flight date, parachutes | `functions/aux_Rocket`, `functions/aux_Motor` |
| Sensors | Datasheet-based error models: bias, scale factor, non-orthogonality, mounting rotation, gyro g-sensitivity, nonlinearity, quantization, latency, white/pink/Brown noise, GNSS errors and faults; optional temperature-dependent IMU and barometer errors (off by default, review item SEN-21) | `settings/sensorSettings.m`, `settings/sensorBuildErrors.m` |
| Navigation | Onboard calibration correction, launch detector, coarse alignment, and a 16-state MEKF: attitude error, velocity, position, gyro bias, accelerometer bias and a barometric atmosphere-scale state | `functions/aux_MEKF`, `functions/aux_GNSS`, `settings/mekfSettings.m` |
| Control | Airbrake guidance laws, selected by `Airbrake.ControlLawMode`: 0 apogee predictor, 1 RocketPy's documented law, 2 legacy constrained law, 3 finite-horizon LQR, 4 constrained MPC, 5 reference curves; deployment only below `Airbrake.MaxMach` | `functions/aux_Rocket/rocketAirbrake*.m`, `settings/airbrake*.m`; C++ of mode 5 in `cpp/` |
| Actuator | Command rate limit and physical deployment, which feeds the drag lookup | model blocks |
| Performance Analysis | Estimate-minus-truth error signals for attitude, velocity, position and biases, feeding scopes and the Monte Carlo metrics (`rocketMonteCarloMetrics.m`) | model blocks |

Loop latency from a measurement to the resulting commanded deployment is about
0.12 s, plus actuator slew (ledger section F). The plant output and the IMU,
magnetometer and barometer run on a 0.02 s grid (50 Hz), GNSS at 10 Hz, and
the controller updates at 10 Hz.

`Navigation/Navigation.slx` is a **legacy replay model**. It replays
`flight_data_corrected.csv` (a RocketPy trajectory) through its own copy of the
Sensors subsystem and an older 15-state MEKF. The review fixes were not ported
to it (NAV-31). Use `NavigationRocketPlant` for any GNC analysis.

## Requirements

- **MATLAB R2025b** with **Simulink**. The project was developed and verified
  on R2025b under Windows 11; other releases are untested.
- **MPC Toolbox**, only for `Airbrake.ControlLawMode = 4` (the MPC law uses
  its code-generating QP solver). Other toolboxes have not been audited, so a
  missing-function error elsewhere is worth reporting.
- No Parallel Computing Toolbox is needed. The Monte Carlo runner is serial.
- Network access is needed only for live forecast weather
  (`RocketWeatherSource = 'forecast'`, Open-Meteo) and to freeze new weather
  snapshots. The default weather and the frozen real days
  (`RocketWeatherSource = 'snapshot'`) are archived locally.
- **Optional:** a Python 3.12 virtual environment with RocketPy 1.13.0 and
  SciPy, used only to build independent reference results and to read `.mat`
  files from Python. It is git-ignored, so create it yourself:

```powershell
python -m venv .rp-env
.rp-env\Scripts\python.exe -m pip install rocketpy==1.13.0 scipy
```

## Quick start

Run everything from the `Navigation/` folder. The model's `PostLoadFcn` adds
`settings/` to the path relative to the current folder, and loading the model
from anywhere else prints path warnings.

```matlab
cd Navigation
runRocketPlant
```

`runRocketPlant` adds `RocketPlant/` to the path, simulates
`NavigationRocketPlant` once and prints a summary structure (apogee height and
time, drogue, main and landing times, peak speed, masses, navigation position
error). It writes the summary and the truth trajectory, plus
`rocket-full-simulation.mat`, under `Navigation/RocketPlant/validation/`. The
run must reach landing, otherwise the summary asserts. That folder is not
tracked and `*.mat` files are no longer git-ignored, so check `git status`
before committing.

Loading the model runs its `InitFcn`, which executes
[`rocketPlantMain.m`](Navigation/rocketPlantMain.m). That script loads every
settings file, selects the vehicle, builds the weather profile, derives the
MEKF error budget from the active sensor profile and puts the results in the
base workspace as `Rocket`, `Weather`, `Sensor`, `MEKF`, `Airbrake`,
`NavCalibration` and so on. To work interactively:

```matlab
cd Navigation
addpath RocketPlant
open_system('NavigationRocketPlant')
```

Other entry points:

| Script | Purpose |
|---|---|
| `runRocketPlant.m` | One full flight and summary |
| `runRocketAirbrakeExample.m` | Airbrake guidance toward an editable AGL target (default 3000 m) |
| `runRocketCdExample.m`, `runRocketCdLookupExample.m` | Constant-Cd override and the editable Cd lookup table with automatic airbrakes |
| `runRocketForecastExample.m`, `refreshRocketWeatherForecast.m` | Fly or cache a live forecast for a given UTC time |
| `saveRocketWeatherSnapshot.m` | Freeze a past or forecast day at the launch site as a named weather snapshot (`settings/weather_snapshots/`) |
| `plotTrajectory.m` | 3-D estimated versus true trajectory from an `out` variable |
| `main.m` | Initializes the legacy `Navigation.slx` (its first lines point at a toolkit folder on the author's machine and need editing or removing elsewhere) |

## Configuration

Settings are plain MATLAB scripts in `Navigation/settings/`. To change a
choice, set a selector variable in the **base workspace before the model is
initialized**:

| Selector | Values (default first) | Effect |
|---|---|---|
| `RocketParameterSet` | `'irec'`, `'calisto'`, `'generic'` | Vehicle and motor |
| `RocketScenario` | `'irec-baseline'` (irec), `'rocketpy-airbrakes'`, `'notebook'` | Launch site, atmosphere, cant |
| `RocketCdLookupSource` | `'irec-nominal'`, `'canario'`, `'scenario'` | Drag table |
| `RocketWeatherSource` | `'rocketpy-airbrakes'`, `'rocketpy-notebook'`, `'forecast'`, `'snapshot'` | Atmosphere and wind |
| `RocketWeatherSnapshot` | a name in `settings/weather_snapshots/` | Frozen real day for `'snapshot'`; `RocketWeatherForecastDateTimeUTC` picks the hour |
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
[`settings/mandioca_2024`](Navigation/settings/mandioca_2024/README.md) and
[`settings/rocketpy_calisto`](Navigation/settings/rocketpy_calisto/README.md)
document the data, coordinates and the clearing steps for each vehicle.

Where the main knobs live:

| File | Contents |
|---|---|
| `rocketPlantSettings.m`, `rocketIrecParameters.m`, `rocketPyCalistoParameters.m` | Vehicle mass, inertia, geometry, rail, launch attitude; touchdown crush (`Rocket.GroundImpactDecel`, 10 g by default, 0 = velocity reset) |
| `rocketMotorSettings.m`, `mandioca_2024/`, `rocketpy_calisto/` | Thrust curves and grain data |
| `weatherSettings.m`, `weatherForecastSettings.m`, `weatherSourceSettings.m` | Atmosphere, wind, gusts, Dryden turbulence (`Weather.TurbulenceW20`, light 15 kt by default, 0 = off), forecast source |
| `environment/magneticFieldSettings.m`, `environment/IGRF14.m` | Magnetic field: IGRF-14 at the flight date (`Environment.IGRF.DecimalYear`), used by the truth and the onboard field blocks |
| `sensorSettings.m` | Sensor error models and profiles; the sensor temperature model (`Sensor.Thermal`, on by default: die 20 K above the calibration temperature, 5 K warm-up, -1 K/km in flight; `Enabled = 0` turns it off) |
| `mekfSettings.m` | MEKF process and measurement noise, gates and options |
| `navCalibrationSettings.m` | Onboard calibration source |
| `airbrakeSettings.m`, `airbrakeLQRSettings.m`, `airbrakeMPCSettings.m` | Control law and its settings |
| `rocketMonteCarloSettings.m` | Monte Carlo seed, distributions and uncertainty scales; on by default: thrust misalignment (`u.ThrustMisalignmentRad`, 0.1°; skipped with a warning for a `MomentumModel` 1 vehicle), the magnetic field anomaly (`u.MagneticAnomalyNT`, WMM2025 error model) and the sensor temperature spread (`u.SensorThermalOffsetK`, 10 K); off: the thrust-line offset (`u.ThrustOffsetM`) and the sinusoid gusts (`u.AdditionalGustRmsNED`, replaced by the Dryden field); `TurbulenceW20` = [] keeps the nominal light turbulence |

In the IREC configuration the airbrakes are disabled (`Airbrake.Enabled = 0`)
because the supplied vehicle has only a nominal drag curve, so there is no
deployment authority by default (CTL-01). Enable them and provide a drag table
with a deployment dependence before judging any controller.

## Monte Carlo studies

```matlab
cd Navigation
addpath RocketPlant
open_system('NavigationRocketPlant')            % the runner needs the model open
[results, cases, summary] = runRocketMonteCarlo(100);
```

`runRocketMonteCarlo` samples rocket and motor properties, drag area, recovery,
weather, rail and launch conditions, sensor systematic errors and the initial
navigation estimate, then runs the model once per case through temporary
`SimulationInput` overrides. The saved model and the base workspace are not
modified. Seeds are fixed (`rocketMonteCarloSettings().Seed`), so a campaign is
reproducible. The uncertainty scales are illustrative examples, not measured
distributions; do not read the output as operational probabilities.
`runRocketMonteCarloAnalysis` and the script `rocketMonteCarloAnalysis.m` add
distribution plots.

## IMU calibration tools

The BMI088 calibration procedure (multi-position tumble, rate table, Allan
variance, thermal model, magnetometer ellipsoid fit, body alignment and
uncertainty budget) is written up in
[`Navigation/docs/imu-calibration-procedure.md`](Navigation/docs/imu-calibration-procedure.md).
The data-reduction code is in `Navigation/functions/aux_Calibration/`:

```matlab
report = runImuCalibration();                 % simulate the bench session, calibrate, compare with injected errors
report = runImuCalibration('bench_log.csv');  % calibrate a real bench log
report = runImuAllan();                       % simulated 6 h static record, Allan fit
```

A calibration can be fed back to the simulation with
`NavCalibrationSource = 'file'` or `'simulated'`, which applies it before the
MEKF (NAV-18).

## Verification

Checks live in `Navigation/tests/` and are plain MATLAB functions that return a
report structure. Run them from a fresh MATLAB session, from `Navigation/`:

```powershell
matlab -batch "cd('Navigation'); addpath('tests'); report = checkNavigation();"
```

| Check | Covers | Approx. runtime |
|---|---|---|
| `checkNavigation` | The embedded MEKF and helpers extracted from the model: conventions, Jacobians against finite differences, covariance transition, trapezoidal attitude step, gravity and magnetic references, gyro g-sensitivity, thrust-scaled noise, GNSS inflation, launch detection and alignment, calibration correction, barometric scale | 1–2 min |
| `checkNavigationMonteCarlo` | Statistical consistency (mean NEES per degree of freedom by flight phase), launch detection, flight-phase transition times against the truth, and regression against the JSON baselines in `tests/baselines/`. Options: `Profiles`, `Runs`, `Calibration`, `UpdateBaseline` | about 3 min for 10 runs on both profiles |
| `checkFlightPhase` | The onboard flight phase block (PAD, BOOST, COAST, DESCENT) and the airbrake permission that reads it: phase logic on synthetic signals, equivalence with the logic that preceded the block, wiring, one nominal flight | 1–2 min |
| `checkSensors` | The Sensors subsystem in a temporary harness: error law, saturation, quantization, noise statistics, GNSS faults, temperature-dependent errors | about 1 min |
| `checkImuCalibration` | Recovery of injected errors by the calibration tools, including the real-data input paths | about 70 s |
| `checkRocketPlant`, `checkRocketAerodynamics`, `checkRocketMotor`, `checkRocketCenterOfMass`, `checkRocketWeather*`, `checkRocketDispersionOptions`, `checkMagneticField` | Plant physics against closed-form mechanics and invariants; the turbulence field, thrust-misalignment, field-anomaly and sensor-temperature draws; the IGRF-14 field against `igrfmagm` | seconds to minutes |
| `checkRocketAirbrake*`, `checkAirbrakeLQR`, `checkAirbrakeMPCState`, `checkRocketCd*` | Control laws, actuator and drag lookup | seconds to minutes |
| `checkAirbrakeCurvesExport` | Mode 5 C++ export: tables and CRC read back from the generated header, float32 rounding, compiles and runs the C++ self-test in `cpp/` with g++ (INFO without g++) | about 30 s |
| `checkRocketPy*`, `checkMandiocaMotorData`, `checkIrecConfiguration` | Comparison with RocketPy 1.13.0 and the supplied vehicle data | varies |

The checks load the model but never save it, and they restore the path, the
current folder and the base workspace on exit. Rows marked INFO are reported
but never fail.

**Known failing checks** (both tracked in the ledger and deferred):
`checkRocketCdControl` fails on a stale fixture (ENV-02) and
`checkRocketMonteCarlo` fails its golden apogee value (INT-07).
`checkIrecConfiguration` needs reference files that are not in the repository
(ENV-03).

After an intended change to the Navigation filter, regenerate the Monte Carlo
baselines with `checkNavigationMonteCarlo(struct('UpdateBaseline',true))`,
review the JSON diff and commit it. Never keep a baseline written by a run that
failed.

## Repository layout

```text
.
├── Navigation/
│   ├── RocketPlant/
│   │   ├── NavigationRocketPlant.slx     main closed-loop model
│   │   └── review-issues.md              issue ledger (see below)
│   ├── Navigation.slx                    legacy replay model (NAV-31)
│   ├── rocketPlantMain.m                 model initialization (InitFcn)
│   ├── run*.m, refresh*.m, plotTrajectory.m   entry points and examples
│   ├── functions/
│   │   ├── aux_Rocket/                   plant, aerodynamics, weather, airbrake control laws
│   │   ├── aux_Motor/                    solid-grain motor model
│   │   ├── aux_MEKF/                     MEKF helpers, calibration correction
│   │   ├── aux_GNSS/                     GNSS packet and position-state helpers
│   │   ├── aux_Calibration/              IMU calibration and Allan-variance tools
│   │   ├── aux_MonteCarlo/               sampling, metrics and analysis
│   │   └── aux_math/                     quaternion and frame utilities
│   ├── settings/                         all parameters, including vehicle data sets
│   ├── tests/                            check*.m and baselines/
│   ├── docs/                             IMU calibration procedure and its figures
│   ├── cpp/                              C++17 flight code checked against MATLAB (mode 5 airbrake law)
│   └── flight_data*.csv                  RocketPy trajectory used by the legacy model
├── .claude/agents/                       Claude Code subagents for review and analysis tasks
└── LICENSE
```

Block code inside the model's MATLAB Function blocks has `.m` counterparts in
`functions/`. The checks extract the embedded code from the model, so edit the
block and keep the `.m` copy in step. The truth plant's `Rocket_step` and
`Rocket_force_truth` blocks are the exception: they call `rocketPlantStep.m`
and `rocketPlantForces.m` directly (review item ENV-11), so edit those files.

## Documentation and the issue ledger

- [`Navigation/RocketPlant/review-issues.md`](Navigation/RocketPlant/review-issues.md)
  is the working record: an overview table of every finding (ENV, SEN, NAV,
  CTL, ACT, PA, VAL and INT IDs), a section per subsystem with fix history and
  evidence, an integration review against RocketPy 1.13.0, and the pending
  decisions. Read it before changing anything; it also holds decisions already
  made, such as the two sensor error profiles and why the accelerometer
  attitude update is limited to the pad.
- [`Navigation/docs/imu-calibration-procedure.md`](Navigation/docs/imu-calibration-procedure.md)
  is the bench calibration procedure, with figures from a simulated session.
- The two preset READMEs under `Navigation/settings/` describe the vehicle
  data. They link to a `RocketPlant/validation/` evidence folder that is
  git-ignored and absent from a fresh clone (ENV-03), so those links are dead
  until the evidence is regenerated.

## Things that will surprise you

- **Run from `Navigation/`.** Loading the model elsewhere breaks the relative
  `settings/` path.
- **Stale base-workspace selectors change results silently.** Start from a
  fresh MATLAB session for any measurement.
- **The Sensors subsystem exists twice**, in `NavigationRocketPlant.slx` and in
  the legacy `Navigation.slx`. Edit both if a change must apply to both.
- **Some values are coupled**: `MEKF.sigma_bg` is matched to the gyro Brown
  noise in `Sensor.Gyro`, and `settings/sensorBuildErrors.m` must stay in
  `settings/` because the model's `PostLoadFcn` puts only that folder on the
  path.
- **Generated files are ignored**: `slprj/`, `*.slxc`, `*.png` (except
  `Navigation/docs/figures/`), `*.pdf`, `*.log` and `.rp-env/`.
- **The plant is realistic by default (since 2026-12-11).** The nominal flight
  carries light Dryden turbulence, sensor temperature errors and a 10 g
  touchdown crush; the Monte Carlo adds a 0.1° thrust misalignment and a
  10 K temperature spread. Comparisons with RocketPy or exact laws switch
  them off (`Weather.TurbulenceW20 = 0`, `Sensor.Thermal.Enabled = 0`,
  `Rocket.GroundImpactDecel = 0`).
- **Results are not flight predictions.** The truth plant matches RocketPy
  1.13.0 on the IREC ascent to within 0.2 m in altitude with those effects
  off (ledger section F, 2026-11-30),
  but the vehicle inputs are partly placeholders, the descent model differs
  from RocketPy's, and no flight data validates the sensor models.

## License

MIT. See [LICENSE](LICENSE). The RocketPy Calisto data under
`Navigation/settings/rocketpy_calisto/` keeps its upstream MIT notice in
`RocketPy-LICENSE.txt`.
