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

> This is a research simulation. Some inputs are placeholders. The model has no flight qualification. See the [issue ledger](docs/reviews/review-issues.md) for limitations and open findings.

## Quick start

Use MATLAB R2025b with Simulink. Start in the repository root with a fresh workspace.

```matlab
setupRocketGNC;
runRocketPlant
```

The main model is [NavigationRocketPlant.slx](models/NavigationRocketPlant.slx).
The run writes its summary, trajectory and simulation output to `results/`.
Run `setupRocketGNC` once per session to configure the MATLAB path and Simulink build folders.
The [legacy replay model](models/legacy/Navigation.slx) still uses the older estimator.

## Project guide

| Task | Guide |
|---|---|
| Set up MATLAB and optional Python dependencies | [Installation](docs/procedures/installation.md) |
| Understand the model and code | [System overview](docs/architecture/system-overview.md) · [Repository layout and migration](docs/architecture/repository-structure.md) |
| Select a vehicle, configure sensors or run examples | [Simulation and configuration](docs/procedures/simulation.md) |
| Run a repeatable campaign | [Monte Carlo studies](docs/procedures/monte-carlo.md) |
| Review the estimator or calibrate sensors | [MEKF theory](docs/theory/mekf-explained.md) · [IMU calibration](docs/procedures/imu-calibration.md) |
| Run checks and interpret failures | [Verification](docs/procedures/verification.md) · [Test references](tests/references/README.md) |
| Change the project | [Contributing](CONTRIBUTING.md) · [C++ module](cpp/README.md) |

## Important conventions

- **Stale base-workspace selectors change results silently.** Start from a
  fresh MATLAB session for any measurement.
- **The Sensors subsystem exists twice**, in `NavigationRocketPlant.slx` and in
  the legacy `Navigation.slx`. Edit both if a change must apply to both.
- `build/` and `results/` are local. Keep tracked test baselines and reference data in `tests/`.
- Archived inputs live in `data/`. Configuration scripts live in `config/`.
- **The plant is realistic by default (since 2026-12-11).** The nominal flight
  carries light Dryden turbulence and a 10 g touchdown crush; the Monte Carlo
  adds a 0.1° thrust misalignment. Comparisons with RocketPy or exact laws
  switch them off (`Weather.TurbulenceW20 = 0`, `Rocket.GroundImpactDecel = 0`).
  The sensor temperature model is off by default since 2026-12-14
  (`Sensor.Thermal.Enabled = 1` and `u.SensorThermalOffsetK = 10` switch it on).
- **Results are not flight predictions.** The truth plant matches RocketPy
  1.13.0 on the IREC ascent to within 0.2 m in altitude with those effects
  off (ledger section F, 2026-11-30),
  but the vehicle inputs are partly placeholders, the descent model differs
  from RocketPy's, and no flight data validates the sensor models.

## Project agents

The [agent guide](docs/procedures/agents.md) lists 16 specialists for Codex
and Claude Code. The [Codex project instructions](AGENTS.md#choosing-a-specialist)
keep routine tasks single-agent and allow automatic delegation for substantial
work. Say “stay single-agent” to opt out or request a role directly.

- “Use `matlab_check_runner` to run `checkNavigation` and report failing assertions.”
- “Use `validation_engineer` to identify which sensor model claims have independent measurements.”
- “Use `requirements_engineer` to map section D of the issue ledger to tests. Return a draft matrix in chat.”

In Claude Code, use the hyphenated names in the guide, such as
`validation-engineer`.

## License

MIT. See [LICENSE](LICENSE). The RocketPy Calisto data under
`data/vehicles/rocketpy_calisto/` keeps its upstream MIT notice in
`RocketPy-LICENSE.txt`.
