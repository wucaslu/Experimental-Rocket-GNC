# NavigationRocketPlant review: issues to treat later

Backlog from the gated subsystem review of `Navigation/RocketPlant/NavigationRocketPlant.slx`.

- Revision reviewed: git `c53eced`, ModelVersion 1.488 (R2025b), model SHA-256 `8513642d6c2516e239a4279f153f3e6d41588a31e5f77584b041e7a9ffcf35c6`.
- Active configuration: `irec` / `irec-baseline` / `irec-nominal` Cd, `rocketpy-airbrakes` standard weather, `MomentumModel=1`, `IncludeCoriolis=1`.
- Reference: RocketPy 1.13.0 (installed in `.rp-env`).
- Review status: Enviroment report delivered 2026-11-29; manual gate pending. Later subsystems not yet inspected.
- Nothing below has been fixed. No model, settings, calibration, tuning or test file was changed.

Types: **Defect** = confirmed by a check; **Suspected** = plausible, not yet confirmed; **Gap** = missing evidence or requirement; **Approx** = known modeling approximation, quantified; **Cleanup** = maintainability. Every acceptance threshold here is a *proposal*; no requirements document exists in the repository.

## Overview

| ID | Priority | Type | Issue | Treat during |
|---|---|---|---|---|
| ENV-01 | High | Defect (replicated) | IREC truth plant uses RocketPy's reversed CM vector sign (`MomentumModel=1`) | Enviroment fix → integration comparison |
| ENV-02 | Medium | Defect (test) | Tracked `checkRocketCdControl` fails on a stale fixture | Enviroment |
| ENV-03 | Medium | Gap | `RocketPlant/validation/` evidence missing; `checkIrecConfiguration` fails | Enviroment |
| ENV-04 | Medium | Defect (init) | PostLoadFcn depends on current folder; base-workspace selectors change the vehicle silently | Enviroment / model level |
| ENV-05 | Low | Gap (doc) | Known deviations from RocketPy are undocumented, so future comparisons will re-flag them | Enviroment |
| ENV-06 | Low | Suspected | Weather table covers 1200–7400 m MSL; an assert aborts the run outside it | Enviroment / Monte Carlo |
| ENV-07 | Low | Gap | IREC uses placeholder site, attitude, IMU station, recovery inflation/attachments and a Calisto weather file | Enviroment |
| ENV-08 | Low | Approx | Magnetic field: spherical-Earth evaluation of IGRF-13 at epoch 2020.0, no secular variation | Enviroment (and Navigation) |
| ENV-09 | Low | Approx | `NEU to LLA` small-area mapping: metre-level error at km ranges | Enviroment (and Sensors) |
| ENV-10 | Low | Approx | Rail exit not localized within the RK4 substep | Enviroment |
| ENV-11 | Low | Cleanup | Plant code duplicated in model blocks; dead or unconnected blocks; unconnected inputs not reported | Enviroment |
| ENV-12 | Low | Gap | Descent, recovery and landing not verified; recovery model differs from RocketPy | Integration review |
| SEN-01 | — | Carry-over | Static pressure taken at body origin O | Sensors |
| SEN-02 | — | Carry-over | `IMUOffset=[0;0;0]` placeholder | Sensors |
| SEN-03 | — | Carry-over | Truth body rate excludes Earth rotation | Sensors |
| NAV-01 | — | Carry-over | Quaternion convention handoff | Navigation |
| NAV-02 | — | Carry-over | Truth atmosphere is RocketPy's coarse ISA table | Navigation / Sensors |
| NAV-03 | — | Carry-over | IGRF degree 3 onboard vs degree 13 truth | Navigation |
| NAV-04 | — | Carry-over | LLA mapping must be the exact inverse of the GNSS conversion | Sensors / Navigation |
| CTL-01 | — | Carry-over | Actuator position has no effect on the IREC plant | Control / Actuator |
| PA-01 | — | Carry-over | Truth/estimate port order differs between pairs | Performance Analysis |
| INT-01 | — | Deferred | Full-flight RocketPy comparison | Integration review |

---

## A. Enviroment issues

### ENV-01 (High): truth plant reproduces RocketPy's reversed CM vector sign

- **Where:** `Navigation/settings/rocketIrecParameters.m:125` (`RocketParameters.MomentumModel=1`); sign flip in `Navigation/functions/aux_Rocket/rocketPlantMomentum.m:29-35`.
- **What:** RocketPy 1.13.0 `rocket.py:1013` builds `com_to_cdm_function` as the vector from the CM to the dry CM. `flight.py:2509`, `:2683` and `:2695` then use it as `r_CM`, which the generalized equations need as the vector from the dry CM to the CM. Mode 1 copies this; mode 0 is the physical form.
- **Evidence:**
  - Mode 1 matches RocketPy `u_dot_generalized` angular acceleration to ≈1e-6 relative.
  - Mode 0 vs mode 1, pitch/yaw angular acceleration: 77% different at τ=0.8 s, 44% at 1.955 s, 1.8% at 3.5 s, 0 after burnout.
  - Effect: the restoring lever arm grows by 2|c|, about 1.7 calibers at τ=0.8 s.
  - The RocketPy docs page does not state the vector's reference point. Whether RocketPy has acknowledged this was not checked.
- **Proposed action:** use `MomentumModel=0` for the GNC truth plant; select mode 1 only for RocketPy replay runs through a `SimulationInput` variable.
- **Tradeoff:** the burn phase no longer matches RocketPy exactly.
- **Verify:** rerun the derivative comparison and `checkRocketCenterOfMass`; then compare full flights in both modes for angle of attack, attitude and apogee (INT-01).
- **Needs:** your decision. This changes the plant's dynamics configuration.

### ENV-02 (Medium): tracked `checkRocketCdControl` fails on a stale fixture

- **Where:** `Navigation/tests/checkRocketCdControl.m:207` (`oneDimensionalRocket`).
- **What:**
  - The fixture inherits `IncludeCoriolis=1` from the Calisto preset, but its analytic oracle assumes no Coriolis. Cases `analyticCoastAndPoweredTrajectories` and `majorStepCommandAndContinuity` fail (velocity errors 5.0e-8 and 2.8e-8 m/s against a 1e-8 limit; 6.3e-4 m lateral drift).
  - A second error is hidden behind the first: the fixture zeroes propellant mass while `GrainInertiaEnabled=1`, so `rocketMotorPrepare` rejects it.
- **Evidence:** a scratch copy with `R.IncludeCoriolis=0` and `R.Motor.Properties.GrainInertiaEnabled=0` passes 8 of 8 cases (errors ≈3e-14). The plant itself is not at fault.
- **Proposed action:** add those two lines to the fixture.
- **Verify:** `matlab -wait -batch "addpath('Navigation/tests'); checkRocketCdControl();"`
- **Needs:** authorization to edit the test.

### ENV-03 (Medium): archived validation evidence is missing

- **Where:** `Navigation/RocketPlant/validation/` (git-ignored; absent locally). It is cited by `settings/mandioca_2024/README.md` and `settings/rocketpy_calisto/README.md`. `functions/aux_Motor/README.md` is also cited but absent.
- **What:** `checkIrecConfiguration` (local-only) fails because `validation/mandioca-static-fire-v1/rocketpy-reference/motor-reference.json` is missing. Historical claims, such as the 3487.96 m AGL apogee, cannot be checked.
- **Proposed action:** regenerate references reproducibly (the scripts used in this review can become a tracked check) and store them where they are versioned or hashed. New files under `Navigation/tests` need `git add -f` because the folder is ignored.
- **Verify:** `checkIrecConfiguration` passes; the reference hashes are recorded.

### ENV-04 (Medium): initialization fragility

- **Where:** the model's PostLoadFcn (`addpath('settings/')`, `run sensorSettings.m`); `Navigation/rocketPlantMain.m` run by InitFcn in the base workspace.
- **What:**
  - Loading the model from any folder other than `Navigation/` gives path warnings and a failed PostLoadFcn (seen in this review).
  - Leftover base-workspace selectors (`RocketParameterSet`, `RocketScenario`, `RocketMotor*`, `RocketWeather*`, `RocketCdLookupSource`, `RocketIrec*`) silently change the vehicle used by the next simulation.
- **Proposed action:** resolve PostLoadFcn paths relative to the model file (as InitFcn already does); pass selectors as `SimulationInput` variables, or clear them before initializing.
- **Verify:** load and compile from the repository root and from another folder; run twice with and without leftover selectors and compare `Rocket`.

### ENV-05 (Low): known deviations from RocketPy are undocumented

- **Where:** `Navigation/settings/mandioca_2024/README.md`.
- **What:**
  1. RocketPy's CM-acceleration term is exactly 0 (`flight.py:2513`, second derivative of a piecewise-linear function), while the plant computes it. Powered-flight linear acceleration therefore differs by up to 0.073 m/s² (0.09%); with that term removed the residual is ≤1.6e-4 m/s².
  2. At the cutoff instant τ=3.99 s, RocketPy's `motor.thrust` returns 330.115 N and the plant 0 N. Both equations of motion give 0 N there.
  3. RocketPy samples ISA pressure at 100 points over 0–80 km (`environment.py:2558`). Its table differs from exact ISA by up to 9.43 Pa (1.5e-4 in density) at the sampled altitudes.
  4. RocketPy's propellant-mass integral has ≤8e-5 kg numerical noise.
- **Proposed action:** document these, with the tolerances in section C, so future comparisons don't re-flag them.

### ENV-06 (Low): weather table altitude limit

- **Where:** `settings/rocketpy_calisto/weather_airbrakes_standard.csv` (1200–7400 m MSL, i.e. −200 to +6000 m AGL); assert at `functions/aux_Rocket/rocketWeatherConditions.m:23`.
- **What:** any trajectory, Monte Carlo sample, or CP/attachment station query above about 6000 m AGL aborts the simulation. The IREC nominal apogee leaves about 2.5 km margin, but dispersions were not checked.
- **Proposed action:** extend the table, or check predicted apogee margin before simulating; record the supported envelope.

### ENV-07 (Low): IREC uses placeholder inputs

- **Where:** `settings/rocketPlantSettings.m:101-114` (site, heading 0°, inclination 85°, roll −135°); `:80-89` (inflation times 0.8 s / 2 s, attachment points `[0;0;0.5]`, `IMUOffset=[0;0;0]`); `settings/weatherSourceSettings.m:18-24` (Calisto benchmark weather file used for the active vehicle).
- **What:** these come from Calisto or generic values, not IREC data. This goes against keeping benchmark fixtures separate from the active vehicle.
- **Proposed action:** obtain IREC values, or explicitly mark and own these assumptions in an IREC weather/launch file.

### ENV-08 (Low): magnetic field approximation

- **Where:** `Enviroment/Magnetic Field Model/Magnetic Field Model` (MATLAB Function); `settings/environment/IGRF13.m`.
- **What:**
  - Geodetic latitude is used as geocentric, with r = 6371 km + h and reference radius 6371 km instead of 6371.2 km.
  - Against MATLAB `igrfmagm` (same IGRF-13 coefficients, 2020.0): 0.58% magnitude, inclination +0.33°, declination +0.065°.
  - Against IGRF-14 at 2026.9: 0.63° in direction, about 2% in magnitude.
  - The `t` and `alpha_G_0` inputs are unconnected and unused.
- **Proposed action:** only if magnetometer accuracy matters: convert geodetic to geocentric coordinates, use 6371.2 km, and move to IGRF-14 with secular variation.

### ENV-09 (Low): `NEU to LLA` small-area mapping

- **Where:** `Enviroment/NEU to LLA` (MATLAB Function).
- **What:** compared with an exact flat-NED→geodetic conversion: 0.33 / 0.11 / 0.10 m (N/E/height) at (1 km N, 0.5 km E, 2 km up), up to 1.96 / 3.56 / 5.65 m at (6 km, 6 km). Gravity and magnetic inputs are insensitive to this. No requirement exists, so it is NOT VERIFIED.
- **Proposed action:** use an exact conversion, or confirm the GNSS side uses the exact inverse (see NAV-04).

### ENV-10 (Low): rail exit not localized

- **Where:** `functions/aux_Rocket/rocketPlantStep.m:52` and the matching code in the `Rocket_step` block.
- **What:** apogee, main deployment and ground contact are interpolated within a substep; rail exit is not. The error is at most v·0.002 s (about 0.05 m at 25 m/s), and the rail constraint releases up to 2 ms late.
- **Proposed action:** interpolate the exit within the substep.

### ENV-11 (Low): duplicated code and dead blocks

- **Where:**
  - `Enviroment/Rocket_dynamics/Rocket_step` embeds copies of `rocketPlantStep` and `rocketPlantDerivative`; `Rocket_force_truth` duplicates `rocketPlantForces`.
  - `Enviroment/Gravity Model/MATLAB Function` (spherical gravity) feeds only a Scope.
  - The `order` constant in the Magnetic Field Model is unconnected.
  - Configuration `UnconnectedInputMsg=none`.
- **What:** the existing checks test the `.m` files, not the block copies. They match today: 0 difference at 10 states, and 4.4e-10 over a 60 s re-step.
- **Proposed action:** have the blocks call the file functions (or keep a check that extracts and compares the block code); remove the dead blocks; set unconnected-input diagnostics to warning.

### ENV-12 (Low): descent and recovery unverified

- **What:** the 60 s wiring run covered pad, rail, burn and early coast only. The recovery model differs from RocketPy (6-DOF additive canopies with smooth inflation, versus RocketPy's 3-DOF parachute phase with a noisy 50 Hz pressure trigger). This is documented, but the descent, recovery and landing branches were not exercised in this review.
- **Treat during:** the integration review (INT-01).

---

## B. Carry-over concerns for later subsystem reviews

Not investigated yet. Do not act before the corresponding gate is released.

- **SEN-01 (Sensors):** Enviroment's `pressure` output is static pressure at the body origin O (dry CM). There is no port position offset and no dynamic or port error in the plant. Check what the Sensors block adds.
- **SEN-02 (Sensors):** `IMUOffset=[0;0;0]` places the IMU at the dry CM, a placeholder. Lever-arm terms are implemented but inactive.
- **SEN-03 (Sensors):** `w_B` is the body rate relative to local NED, so Earth rotation (7.3e-5 rad/s) is absent. Check whether the gyro model adds it. Also check that `f_B` removes gravity and the Coriolis term (it does in Enviroment).
- **NAV-01 (Navigation):** truth `q` is Hamilton, scalar-last `[x y z w]`, body→NED; `p_NEU(3)` is absolute MSL. Confirm every consumer uses the same convention and datum.
- **NAV-02 (Navigation / Sensors):** the truth atmosphere replays RocketPy's coarse ISA table, which differs from exact ISA by up to 9.43 Pa at the sampled altitudes. Compare with the onboard `ISA_model` (not yet inspected) to quantify barometric altitude bias.
- **NAV-03 (Navigation):** the onboard magnetic reference is IGRF-13 degree 3 (`rocketPlantMain.m:54`) against degree 13 in truth, same 2020.0 coefficients. This is a deliberate mismatch; check the consequences for the magnetometer update.
- **NAV-04 (Sensors / Navigation):** the truth LLA comes from the small-area `NEU to LLA`. Check consistency with the GNSS conversion back to NED (`gnssLlaToNed`) and with `gnssDatumSettings` (MSL to ellipsoid height).
- **CTL-01 (Control / Actuator):** the IREC setting `UseCdLookup=0` means `actuatorPosition` has no effect on the plant. `Physical_Cd_lookup` is computed but ignored. Any airbrake command is inert for IREC; confirm this is intended.
- **PA-01 (Performance Analysis):** input pairs are wired truth-first for q, v, p (ports 1/2, 3/4, 5/6) but estimate-first for the biases (gyro bias: 7 = estimate, 8 = truth; accelerometer bias: 9 = estimate, 10 = truth). Check the error sign convention. The output→scope mapping (q, v, p, bg, ba) is consistent; this corrects an earlier remark in the Enviroment report that it looked permuted.

## C. Decisions and approvals pending

1. **Momentum model for GNC truth** (ENV-01): mode 0 (physical) or mode 1 (RocketPy-compatible)?
2. **Test fixture edit** (ENV-02): authorize?
3. **Persist evidence and scripts in the repo** (ENV-03): where? The tests folder is ignored for new files.
4. **Acceptance criteria** (proposed, not approved):

| Comparison with RocketPy | Proposed tolerance | Observed |
|---|---|---|
| Thrust, impulse, burnout, mass flow (same piecewise-linear data) | 1e-6 N or N·s absolute | ≤ 5e-12 |
| Propellant/total mass | 2e-4 kg (initially 1e-5 kg) | 8.0e-5 kg |
| CM position | 1e-5 m (initially 1e-6 m) | 1.6e-6 m |
| Grain radius / height | 2e-6 m / 4e-6 m | 3.3e-7 m / 6.6e-7 m |
| Inertia about the dry CM | 1e-4 kg·m² + 1e-6 relative | 3.4e-5 kg·m² |
| Aero coefficients, CP, static margin | 1e-10 relative / 1e-6 cal | ≤ 1e-14 / 8.6e-8 cal |
| Gravity | 1e-7 m/s² (initially 1e-9) | 1.2e-8 m/s² |
| Atmosphere replay | 2e-5 relative | ≤ 5.8e-7 |
| Accelerations at matched states | 1e-3 m/s² + 1e-4·\|a\| (after the RocketPy CM-acceleration term is accounted for) | ≤ 1.6e-4 m/s² |
| Magnetic field vs exact IGRF | needs a requirement (0.5% proposed) | 0.58%, 0.33° |
| `NEU to LLA` | needs a requirement | up to 5.65 m at 8.5 km |

## D. Evidence and reproduction

The evidence currently lives in a temporary scratchpad and may be deleted (see ENV-03):
`C:\Users\wujia\AppData\Local\Temp\claude\811161cc45e77424\361814e3-29f3-4444-91df-5008761ff182\scratchpad`

- `rp_ref\rp_irec_reference.py`, `rp_ref\rp_irec_internals.py`: RocketPy 1.13.0 reference generation, plus the `.json` outputs.
- `cmp_env_rocketpy.m`: isolated comparison (results in `evidence\enviroment_rocketpy_checks.csv`, `evidence\derivative_comparison.csv`, `evidence\enviroment_vs_rocketpy.png`).
- `diag_env.m`, `diag_cd.m`: discrepancy attribution, momentum-mode comparison, LLA check, `checkRocketCdControl` diagnosis.
- `sim_env.m`: 60 s wiring run through a `SimulationInput` (results in `evidence\sim_env_60s.mat`, `evidence\enviroment_sim60.png`).
- `run_existing_checks.m`: the tracked and local-only checks.
