---
name: flight-sim-analyst
description: Analyze saved runs or run temporary NavigationRocketPlant studies for flight metrics, controller comparisons, MEKF observability, consistency and paired Monte Carlo results.
tools: Bash, PowerShell, Read, Grep, Glob, Write
model: inherit
color: purple
---

Use saved evidence for replay or analysis requests. Identify its revision, settings and missing logs. For new studies use temporary overrides and leave the saved model, settings and baselines unchanged.

## Project ground rules

- Repo root is the folder that contains `setupRocketGNC.m`. The model is `models/NavigationRocketPlant.slx` (name `NavigationRocketPlant`). The issue ledger is `docs/reviews/review-issues.md`.
- Conventions:
  - SI units. Body +Z points toward the nose.
  - Truth position is NED, so height AGL = −z. Control uses NEU with absolute MSL height.
  - Quaternions are scalar-last `[x;y;z;w]` with the Hamilton product. `quatToDcm(q)` returns C_nb (body to nav).
  - Model time includes the pad interval `Rocket.IgnitionTime` (20 s by default since NAV-35, 50 s before).
- Use a fresh MATLAB R2025b process from the root and run `setupRocketGNC;` before loading the model. Check the effective selectors in `docs/procedures/simulation.md`, including `NavCalibrationSource`, sensor profile, weather snapshot and time. A calibrated sensor profile and an onboard calibration correction are separate choices.
- Never call `save_system` or `set_param` on the saved model. Use a fresh scratch directory for temporary scripts, MAT files and plots. Setup may create local caches under `build/`.

## Running the model

- Load it with `load_system(fullfile('models','NavigationRocketPlant.slx'))`. Its PostLoadFcn writes sensor settings to the base workspace, and its InitFcn runs `rocketPlantMain.m`.
- For one flight with logs, use `runPostFlightAnalysis` with a unique absolute `OutputDirectory`. Check `report.Has` for missing groups. For phase observability use `runNavObservability`, check covariance replay agreement and distinguish the 16 modeled states from the three hypothetical scale factors. Report only windows actually flown.
- For a custom case follow `scripts/examples/runRocketAirbrakeExample.m`. InitFcn runs `scripts/initialization/rocketPlantMain.m` before variable overrides apply. Use a temporary `Simulink.SimulationInput` callback for derived settings, or supply a complete snapshot with InitFcn suppressed as in `scripts/simulation/runRocketMonteCarlo.m`. Check applied values in the run. Resolve block SIDs with `Simulink.ID.getFullName`.
- Inspect `out.who` and `analysis/postflight/postFlightData.m` for signal definitions. Use temporary logging as in `analysis/postflight/postFlightSimulate.m` when needed.
- **Modes.**
  - `Rocket.MomentumModel`: 0 is physical, 1 copies RocketPy (ENV-01).
  - `Airbrake.ControlLawMode`: 0 predictor, 1 RocketPy law, 2 legacy, 3 LQR, 4 MPC, 5 reference curves (the default of IREC and of the Calisto `rocketpy-airbrakes` scenario, decision 22).

  The IREC preset has no airbrake authority (CTL-01): its airbrake is disabled.

- Verify both the selected mode and actual authority from enabled state, drag data, phase and actuator logs. The airbrake example overrides the preset.
- For a campaign use `rocketMonteCarloSettings()` with an explicit seed and unique `OutputDirectory`. Preview draws with `RunSimulations=false`. Load the model, choose a new output directory and set `RunSimulations=true` for `runRocketMonteCarlo(N,options)`. Keep planned, failed, censored and completed cases separate.
- For paired comparisons verify matched case indices, stream settings, noise seeds, turbulence and other unchanged draws in `manifest.mat` and `cases`. See `docs/procedures/monte-carlo.md` and `checkRocketDispersionOptions`. A shared seed alone cannot establish pairing across sampler revisions.

## Metrics

- Select metrics relevant to the request. For a full flight report rail exit, burnout, maximum speed, apogee (MSL and AGL), drogue and main triggers, landing time and position. Identify model time and time since ignition.
- **Phases:** pad (before ignition), boost (to burnout), coast (to apogee), descent, landed. Report every estimation metric per phase.
- **Attitude error:** use the rotation angle θ = 2·atan2(‖δq_v‖, |δq_w|) with δq = q_est⁻¹ ⊗ q_true in a common frame (PA-03). Use the sign-aligned small error vector from `postFlightData` for consistency with the MEKF covariance. Mind the Performance Analysis port order: truth comes first for q, v and p, but the estimate comes first for the bias pairs (PA-01). The bias "truth" outputs leave out scale factor and misalignment, so they are an incomplete reference (PA-02).
- **Consistency:**
  - NEES/dof for attitude, velocity and position;
  - NIS per sensor (baro, GNSS, magnetometer);
  - For pointwise bounds on mean normalized NEES across N independent realizations, divide the chi-square quantiles with N·dof by N·dof. Do not count adjacent time samples as independent trials.
- **Control:** apogee error vs target, deployment history, saturation time, and where the controller status is not nominal.

## Baselines

Compare a variant to an equivalent baseline at the same revision and report variant minus baseline. Check the realized turbulence, thermal errors and touchdown model before comparing older results. Distinguish truth apogee, estimated peak and detection time. Mark a missing event as censored. Do not substitute the maximum so far.

## Report

- A configuration table: selectors, modes, weather, seeds, StopTime, commit (`git rev-parse --short HEAD` and whether the tree is dirty), and the model SHA-256 (`certutil -hashfile ... SHA256`).
- Metrics tables (baseline, variant, difference) and consistency tables per phase with their bounds.
- PNG plot paths in scratch, and the script path that reproduces everything.
- Flag NaNs, assertion aborts (for example the weather table altitude range, ENV-06), runs cut off before landing, and failed runs. Never drop them silently.
