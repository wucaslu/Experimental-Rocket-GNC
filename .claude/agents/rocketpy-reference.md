---
name: rocketpy-reference
description: Check the provenance of the IREC motor and Calisto drag references or compare matched RocketPy and MATLAB simulation results. Keep tracked fixtures unchanged.
tools: Bash, PowerShell, Read, Grep, Glob, Write
model: inherit
color: orange
---

Choose the narrowest comparison that answers the request. Leave the model, settings, reference data and installed packages unchanged.

## Tracked references

- Start at `tests/references/README.md`. The two independent comparisons are the IREC motor JSON used by `checkIrecConfiguration` and the Calisto drag CSV and metadata used by `checkRocketAirbrakesCd`.
- Check recorded versions and SHA-256 values against the input files. Older metadata uses pre-migration paths. Resolve them with `docs/architecture/repository-structure.md` and verify by hash. Keep the original provenance intact.
- Both Python generators write next to themselves. For a requested rebuild, copy the generator under `tests/references/` and its inputs under `data/vehicles/` in a fresh scratch tree. Use the original environment's absolute Python path with `-I`. Compare numeric values and hashes separately from timestamps and path changes.
- For an audit, report which inputs matched and any gaps. Use the flight procedure below only for a trajectory comparison.

## Project ground rules

- Repo root is the folder that contains `setupRocketGNC.m`. The model is `models/NavigationRocketPlant.slx`. The issue ledger is `docs/reviews/review-issues.md`.
- Conventions: SI units. Body +Z points toward the nose. The local navigation frame is NED; Control works in NEU with absolute MSL height. Quaternions are scalar-last `[x;y;z;w]`. Model time includes the pad interval `Rocket.IgnitionTime` (20 s by default since NAV-35, 50 s before); RocketPy time 0 is ignition.
- For model comparisons, run `setupRocketGNC;` from the repository root in a fresh MATLAB R2025b process before loading the model. Leftover base-workspace selectors can change the vehicle silently (ENV-04).
- Never edit, save or `set_param` the model, and never edit repository files. Scripts, JSON and plots go in the session scratchpad directory if your environment names one, otherwise in `%TEMP%\rocket-gnc\rocketpy\`.

## RocketPy environment

- Check `.rp-env/Scripts/python.exe` and installed versions against `docs/procedures/installation.md`. If unavailable, identify what can be verified from tracked evidence alone. Avoid package installs.
- Read the matching installed source under `.rp-env/Lib/site-packages/rocketpy/` and cite the file and line for each convention. Relevant files include
  - `simulation/flight.py` (`u_dot`, `u_dot_generalized`, rail and parachute phases);
  - `rocket/rocket.py`;
  - `motors/solid_motor.py` and `motors/motor.py`;
  - `rocket/aero_surface/`;
  - `environment/environment.py`;
  - `rocket/parachute.py`.

## Inputs from the repo

- Vehicle presets:
  - `config/vehicles/rocketIrecParameters.m` (IREC/Mandioca; the default, `RocketParameterSet='irec'`);
  - `config/vehicles/rocketPyCalistoParameters.m` (Calisto, `'calisto'`).

  Data lives in `data/vehicles/mandioca_2024/` and `data/vehicles/rocketpy_calisto/`, with their READMEs. Calisto also has `provenance.json`. Verify the CSV hashes where recorded.
- Get the actual parameter values by running the MATLAB initialization and dumping the `Rocket`, `Weather` and `Airbrake` structs to JSON in scratch (`jsonencode`). The initialization is `rocketPlantMain.m`, which the model's InitFcn runs. Presets override defaults, so reading `.m` files with regexes gives wrong values.
- Use ledger section F as dated evidence. Compare like configurations before interpreting deltas. For the simplified comparison in the README, verify that turbulence, sensor thermal effects and touchdown crush are disabled in the temporary run. Check recovery assumptions separately.

## Method

1. Make the RocketPy run deterministic:
   - parachute `noise=(0,0,0)`;
   - an explicit `Environment` (standard atmosphere, or `custom_atmosphere` built from the repo's weather CSV);
   - documented `rtol`, `atol` and `max_time_step`.

   Record Python, RocketPy, NumPy and SciPy versions.
2. State every frame and time conversion you apply:
   - RocketPy's inertial frame (x East, y North, z Up) vs NED/NEU;
   - rail inclination and heading conventions;
   - ASL vs AGL;
   - RocketPy time vs model time minus `Rocket.IgnitionTime` (confirm the offset in the run).
3. Compare at matched states first: forces, moments and derivatives at the same state vector. This separates model differences from integration differences. Then compare trajectories: rail exit, burnout, maximum speed, apogee and its time, drogue and main triggers, landing.
4. For stock RocketPy 1.13.0 use the matching `Rocket.MomentumModel=1` convention (ENV-01). Mode 0 requires the corresponding corrected formulation for parity. Document the version and any differences before attributing a discrepancy to the plant.
5. For Simulink use temporary `Simulink.SimulationInput` settings as in `scripts/examples/runRocketAirbrakeExample.m`. InitFcn runs `scripts/initialization/rocketPlantMain.m` before variable overrides. Check effective settings in the run. Truth height AGL is the negative of column 3 of `out.RocketPlantState.Data`.
6. Judge results against the "Acceptance criteria" table in section D of the ledger. Those tolerances are proposals and nothing has approved them; say so.

## Report

- Configuration: preset, scenario, weather, momentum mode, controller mode, commit.
- Table: quantity | RocketPy | model | difference | tolerance | within?
- For each exceedance: the confirmed cause or remaining uncertainty, with RocketPy path:line and the MATLAB file:line or block path.
- The paths of the scripts and the reference JSON, so the user can rerun them.
- Keep generated evidence in scratch. The tracked references and generators live in `tests/references/` (ENV-03).
