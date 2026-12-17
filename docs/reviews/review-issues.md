# NavigationRocketPlant review: issues to treat later

> This ledger records paths and model hashes at the time of each review. See the [migration guide](../architecture/repository-structure.md) for current locations.

Backlog from the gated subsystem review of `Navigation/RocketPlant/NavigationRocketPlant.slx`.

- Revision reviewed: git `c53eced`, ModelVersion 1.488 (R2025b), model SHA-256 `8513642d6c2516e239a4279f153f3e6d41588a31e5f77584b041e7a9ffcf35c6`.
- Active configuration: `irec` / `irec-baseline` / `irec-nominal` Cd, `rocketpy-airbrakes` standard weather, `MomentumModel=1`, `IncludeCoriolis=1`. Since 2026-12-02 the IREC preset uses `MomentumModel=0` (ENV-01).
- Reference: RocketPy 1.13.0 (installed in `.rp-env`).
- The review itself changed nothing. A fix phase started 2026-11-30, one subsystem at a time, each change approved first. Fixed items say so in the overview and in their section.
- Fix phase, Sensors batch A (2026-11-30): SEN-01, SEN-07, SEN-08 (relabel), SEN-09, SEN-10 (units), SEN-11 (documented), SEN-13. Models after it: NavigationRocketPlant ModelVersion 1.489, SHA-256 `657d033089b3c4df402153642690a09a4952c5c11e6b6c2c472b91a234f73959`; Navigation.slx 1.408, SHA-256 `ca4ddbb8744f1b28079d1f70a767e09717db2d1875664792e1911783ade26b47`.
- Fix phase, Sensors batch B (2026-11-30): SEN-02, SEN-03, SEN-04, SEN-05, SEN-14 (BMI088 accelerometer), SEN-15, SEN-18 phase 1, SEN-20 (also completes SEN-08), SEN-22 settings part. Models after it: NavigationRocketPlant 1.490, SHA-256 `5e71505d7e81697cdbd585ed5ae70de91b856b07ee5a0f8961fbefa9918e8188`; Navigation.slx 1.409, SHA-256 `ca6fa2b9fcd40a50eb60330dd468f889e35fbd2860b198028e4c1d343114ef7a`. **All earlier Navigation/Control numbers in this file were produced with the ADXL375 stressed IMU and are superseded for the default configuration.**
- External review summary (`review-summary.md`, 2026-12-13, evidence from `0455261`): incorporated the same day: new INT-08 to INT-12, VAL-02 to VAL-05 and PA-16; dated additions on the 44 existing entries it named ("Review summary (2026-12-13), proposed addition"); priority changes in decisions 35 and 36; the topics on which the analysis had disagreed or added something decided one by one (decision 36); references in section H.

| Subsystem | Review status |
|---|---|
| Enviroment | Manually approved 2026-11-29; issues remain open |
| Sensors | Manually approved 2026-11-30; issues remain open |
| Navigation | Manually approved 2026-11-30; issues remain open |
| Control | Manually approved 2026-11-30; issues remain open |
| Actuator | Manually approved 2026-11-30; issues remain open |
| ISA Pressure to Altitude2 | Reallocated to Enviroment and reviewed as an addendum (2026-11-30; ENV-24, ENV-25); the Enviroment manual approval predates this addendum |
| Performance Analysis | Manually approved 2026-11-30; issues remain open |
| Final integration review | Delivered 2026-11-30 (section F) |

Types: **Defect** = confirmed by a check; **Suspected** = plausible, not yet confirmed; **Gap** = missing evidence, data or requirement; **Approx** = known modeling approximation, quantified; **Provenance** = parameter not traceable to its stated source; **Cleanup** = maintainability; **Configuration** = documentation differs from the effective settings. Every acceptance threshold here is a *proposal*; no requirements document exists in the repository.

## Overview

| ID | Priority | Type | Issue | Treat during |
|---|---|---|---|---|
| ENV-01 | High | Defect (replicated) | IREC truth plant uses RocketPy's reversed CM vector sign (`MomentumModel=1`) — **study 2026-12-02**: RocketPy fixed it on `develop` (issue #1186, PR #1196, not released yet); mode 0 matches the corrected RocketPy (≤0.33 m apogee in 8 m/s wind); Navigation metrics barely change — **fixed 2026-12-02** (your decision): IREC uses mode 0; Calisto keeps mode 1 for the RocketPy 1.13.0 comparisons; Navigation baselines rewritten | Enviroment fix → integration |
| ENV-02 | Medium | Defect (test) | Tracked `checkRocketCdControl` fails on a stale fixture — **fixed 2026-12-09** (two fixture lines; 8 of 8 pass) | Enviroment |
| ENV-03 | Medium | Gap | `RocketPlant/validation/` evidence missing; `checkIrecConfiguration` fails — **re-checked 2026-12-09**: `checkRocketAirbrakesCd` fails too (its RocketPy Cd oracle is missing); neither reference was ever committed, and `runIrecValidation`, cited by the Mandioca README, is not in the repository's history (decision 3) — **fixed 2026-12-09 (your decision: option 1)**: both references regenerated with RocketPy 1.13.0 into a tracked `tests/references/` with their generators; two stale assertions behind the missing file corrected; `checkIrecConfiguration` 8 of 8, `checkRocketAirbrakesCd` 19 of 19 | Enviroment |
| ENV-04 | Medium | Defect (init) | PostLoadFcn depends on the current folder; base-workspace selectors change the vehicle silently — **path part fixed 2026-12-09 (your decision: path fix only)**: the PostLoadFcn finds `settings/` from the model file, loads cleanly from any folder; the 24 selectors are unchanged (options B1/B3 not chosen) | Model level |
| ENV-05 | Low | Gap (doc) | Known deviations from RocketPy are undocumented — **done 2026-12-09**: a "Known differences from RocketPy 1.13.0" table in the Mandioca README, items re-measured with RocketPy 1.13.0 | Enviroment |
| ENV-06 | Low | Suspected | Weather table covers 1200–7400 m MSL; an assert aborts the run outside it — **measured 2026-12-09**: 100 dispersed IREC runs, highest apogee 3666 m AGL (5066 m MSL), 2334 m below the top (28.6 σ); the bottom is guarded at initialization — **closed 2026-12-09 (your decision 23: record and close)**; a taller RocketPy table if a vehicle above about 6000 m AGL is configured | Enviroment / Monte Carlo |
| ENV-07 | High | Gap | IREC placeholder site, attitude, IMU station, recovery inputs; Calisto weather file | Enviroment |
| ENV-08 | Low | Approx | Magnetic field: spherical-Earth IGRF-13 at 2020.0, no secular variation — **measured 2026-12-08**: the table is 0.63° and +1.9 % off WMM2025 and IGRF-14 at the IREC pad, which agree with each other to 0.013° — **fixed 2026-12-10 (your decision 31: option 3)**: the truth and onboard field blocks evaluate IGRF-14 at the flight date in geodetic coordinates (shared `magneticFieldIgrf.m`, equal to `igrfmagm` within 0.0001 nT); each Monte Carlo run adds a truth-only field anomaly from the WMM2025 error model (σ 137 / 89 / 141 nT North / East / Down); Navigation Monte Carlo baselines rewritten | Enviroment / Navigation |
| ENV-09 | Low | Approx | `NEU to LLA` small-area mapping (metre-level vs exact geodesy) — **fixed on the truth side 2026-12-10 (your decision 30: option 4)**: the Enviroment block and the GNSS receiver model convert exactly on WGS-84 (`neuToLlaExact.m`); the flight code's small-area inverse is unchanged, so Navigation now sees its real error (0.3 m at an IREC apogee); Navigation Monte Carlo baselines rewritten | Enviroment |
| ENV-10 | Low | Approx | Rail exit not localized within the RK4 substep — **fixed 2026-12-10 (your decision 29: option 3)**: the plant splits the substep at the exit time, found on a cubic Hermite of the along-rail distance as RocketPy does; the release had been 0–2 ms late (up to 0.19 m/s fast and 48 mm past the rail end), worth at most 0.36 m of apogee and 1.6 m of apogee position in a 10 m/s crosswind; Navigation Monte Carlo baselines rewritten | Enviroment |
| ENV-11 | Low | Cleanup | Duplicated plant code in blocks; dead and commented-out blocks; unconnected inputs not reported — **fixed 2026-12-09**: the step and force blocks call `rocketPlantStep.m`/`rocketPlantForces.m`; commented, dead and stray content removed; unused inputs grounded; connection diagnostics at warning; flights bit-identical | Enviroment |
| ENV-12 | Low | Gap | Descent, recovery and landing not verified — **verified 2026-12-09/10**: steady descent equals the analytic terminal velocity and RocketPy's parachute equations within 0.15 %; the main now replaces the drogue, as on the vehicle (`Rocket.MainReplacesDrogue`, default 1, 2026-12-10); the remaining differences (finite inflation, 6-DOF canopies) are documented | Integration |
| SEN-01 | Medium | Defect | IMU nonlinearity term `(k·u)²` is dimensionally inconsistent — **fixed 2026-11-30** | Sensors |
| SEN-02 | Medium | Provenance | Gyro rate random walk 1e-3 rad/s/√s is orders of magnitude above typical MEMS — **interim 3e-6 set 2026-11-30**; Allan data open (VAL-01) | Sensors |
| SEN-03 | Medium | Provenance | Accel bias value (0.1 mg) contradicts its comment (±400 mg) — **fixed 2026-11-30** (per profile: 20 mg / 2 mg, BMI088) | Sensors |
| SEN-04 | Medium | Decision | "Stressed" uncalibrated IMU errors: 10.2% accel scale factor, multi-degree misalignment — **fixed 2026-11-30** (`SensorErrorProfile`, default stressed) | Sensors / Navigation |
| SEN-05 | Medium | Suspected | GNSS dynamics limit (4 g) not enforced; fix stays valid through the ≈17 g boost — **scenario added 2026-11-30**; nominal unchanged by decision | Sensors |
| SEN-06 | Medium | Gap | Barometer sees ideal static pressure at O: no port position, dynamic, transonic or thermal effects — **measured 2026-12-08**: a port error Cp·q leaves the apogee altitude intact while GNSS is healthy but corrupts the coast velocity and apogee prediction (tens of metres, up to 184 m at |Cp| = 0.01) and locks the barometer out above about 450–900 Pa; freezing the `s` learning above about 100 m/s removes it (decision 21) | Sensors |
| SEN-07 | Low | Defect | Barometer saturation block is commented through (no 10–1200 mbar clamp) — **fixed 2026-11-30** | Sensors |
| SEN-08 | Low | Defect (doc) | Misalignment angles mislabelled: real rotation is √3 × the setting, plus a first-order scale distortion — **labels fixed, then geometry replaced by SEN-20, 2026-11-30** | Sensors |
| SEN-09 | Low | Approx | Baro LSB 0.007 Pa vs MS5611 output resolution 1 Pa — **fixed 2026-11-30** | Sensors |
| SEN-10 | Low | Gap | No dropout, invalid flag or timestamp for IMU, baro or mag; `Delay` units differ (samples vs seconds) — **units fixed 2026-11-30**; dropout open (NAV-24) | Sensors |
| SEN-11 | Low | Approx | IMU point-samples truth (no anti-alias averaging); mag/baro white noise fixed per sample; pink noise flat below 0.05 Hz — **documented 2026-11-30**; modeling open (SEN-16, SEN-18) | Sensors |
| SEN-12 | Low | Approx | Gyro truth has no Earth rate; IMU at O (no lever arm) | Sensors |
| SEN-13 | Medium | Gap | No tracked or local checks cover Sensors/GNSS; `gnssPositionStep.m` duplicates block code (without geoid) — **fixed 2026-11-30** (`tests/checkSensors.m`) | Sensors |
| SEN-14 | Low | Question | Accelerometer choice ADXL375 (49 mg/LSB) vs BMI088's ±24 g accelerometer — **answered 2026-11-30: BMI088 only; model switched** | Sensors / design |
| SEN-15 | High | Enhancement | Gyro sensitivity to acceleration (g-sensitivity) not modeled — **implemented 2026-11-30** (0.1 °/s/g max, BMI088 rev 1.3) | Sensors |
| SEN-16 | Medium | Enhancement | IMU sampling chain: internal rate, digital filter delay, aliasing; output angle/velocity increments | Sensors |
| SEN-17 | Medium | Enhancement | No motor-vibration environment (accel vibration offset, gyro/accel vibration noise) | Enviroment / Sensors |
| SEN-18 | Medium | Enhancement | Split bias into per-run turn-on draw + Allan-fitted in-run instability — **phase 1 (per-run draws) done 2026-11-30**; phase 2 (Gauss–Markov) open | Sensors / Monte Carlo |
| SEN-19 | Medium | Enhancement | Barometer pneumatic lag (port tube/cavity time constant) | Sensors |
| SEN-20 | Low | Enhancement | Full IMU geometry calibration model (per-axis SF, non-orthogonality, orthonormal mounting) — **implemented 2026-11-30**; tumble-calibration recovery test **covered by `tests/checkImuCalibration.m`** (rerun 2026-12-01: 40 PASS, 0 FAIL) | Sensors |
| SEN-21 | High | Enhancement | Temperature effects on IMU bias/scale factor and baro compensation residuals — **studied 2026-12-10** (offline replay, datasheet coefficients): only the gyro scale-factor temperature coefficient matters: a gyro calibration 10–25 K away from the flight temperature raises the calibrated attitude error at burnout from 0.9° to 3.0–7.7° and at apogee from 1.0° to 3.6–8.8° (the vehicle rolls 1000–1400° by burnout); bias, accelerometer, barometer and warm-up terms are small; the 20 s and 50 s pads give the same results — **built 2026-12-11 (your decision 32: option 2)**: temperature-dependent gyroscope, accelerometer and barometer errors in the Sensors subsystem (`Sensor.Thermal`, off by default, bit-identical) and a Monte Carlo temperature draw (`u.SensorThermalOffsetK`, off by default) — **on by default since 2026-12-11 (your decision 34)**: die 20 K above the calibration temperature, 5 K warm-up, −1 K/km, Monte Carlo spread 10 K; nominal `calibrated` attitude error at burnout 0.62° → 7.76° — **offset 10 K since 2026-12-13 (your decision)**: the value set in `0455261`; Monte Carlo baselines rewritten at 10 K (calibrated coast attitude RMS 4.85° → 2.92°; section A, "Temperature offset 10 K") — **off by default since 2026-12-14 (your decision 38)**: `Sensor.Thermal.Enabled = 0` and `u.SensorThermalOffsetK = 0`; the model, its profile (10 K, 5 K warm-up, −1 K/km) and the Monte Carlo draw stay as settings; baselines rewritten (section A, "Sensor temperature off by default") | Sensors |
| SEN-22 | Low | Enhancement | Magnetometer hard iron, soft iron and current-induced fields — **hard/soft iron per profile 2026-11-30**; **calibration test T10 with ellipsoid fit, IMU alignment and recovery test added 2026-12-01** (`imuMagCalibrate`, `checkImuCalibration` H); **real bench logs through `runImuCalibration` 2026-12-02** (magnetometer columns, T10 acceptance rows, `calMag` saved for `NavCalibrationSource 'file'`; `checkImuCalibration` I); current-induced fields: bench survey T11 added to the procedure 2026-12-02 (NAV-24), not measured yet | Sensors |
| SEN-23 | Low | Enhancement | GNSS flight dynamics: tracking-loop lag, roll/attitude-driven fades, antenna lever arm | Sensors |
| SEN-24 | Low | Enhancement | Timing: sample jitter, inter-sensor timestamp skew | Sensors |
| SEN-25 | Low | Enhancement | Quantize raw ADC counts before calibration, not after | Sensors |
| SEN-26 | Medium | Enhancement | Pressure transients (ignition plume, ejection charge) as false-apogee scenarios — **NAV-24 study 2026-12-02**: a 5 kPa, 0.3 s spike at apogee and a −400 Pa, 8 s step in coast, injected in a scratch model, are rejected by the existing barometer gate (no effect on the estimate); not yet scenarios of the sensor model | Sensors |
| SEN-27 | Low | Enhancement | Accelerometer shock saturation and recovery (parachute opening, landing) | Sensors |
| SEN-28 | Low | Enhancement | Low-g / high-g accelerometer pair with range switching | Sensors |
| SEN-29 | Low | Enhancement | MCU and sensor clock drift, timestamp quantization | Sensors |
| SEN-30 | Medium | Enhancement | Second (or third) barometer: redundancy for the apogee flag, whose 2-of-3 vote (decision 20) needs three barometers; the model has one — **added 2026-12-09 (sensor additions survey, section G)**, not measured | Sensors / Navigation |
| SEN-31 | Low | Enhancement | Second IMU: redundancy and fault detection; lower white noise if averaged — **added 2026-12-09 (sensor additions survey)**, not measured | Sensors / Navigation |
| SEN-32 | Low | Enhancement | Air-data probe (pitot, differential pressure) to measure airspeed for the guidance (CTL-10) — **added 2026-12-09 (sensor additions survey)**; hard to fly (nose probe, Mach 0.94); a wind profile uploaded before launch (ENV-18) addresses the same error without hardware | Sensors / Control |
| VAL-01 | High | Gap | No real sensor logs; adopt Allan/PSD from static logs, tumble calibration, filter error-model table | Sensors / Navigation |
| VAL-02 | High | Gap | No experimental validation matrix linking each modeled quantity to a measurement, test conditions, metric, uncertainty and evidence — **added 2026-12-13 (review summary)** — **matrix built in `4c8a5f0` (2026-12-14), no evidence yet**: `data/validation/experimental-validation.csv` lists 20 validation IDs, each with its ledger issues, reference measurement, conditions, metric, uncertainty sources and evidence columns; `rocketValidationMatrix` loads and checks it, and every Monte Carlo campaign exports it; 19 IDs are `Missing` and `MC` is `Software checks only`, with no evidence column filled, so the gap stays open until hardware data exist (VAL-01) | Sensors / Enviroment / integration |
| VAL-03 | High | Provenance | The temperature model treats typical data-sheet magnitudes as population standard deviations; which distributions are assumed, measured or manufacturer-specified is not documented — **added 2026-12-13 (review summary)** — **basis recorded in `4c8a5f0` (2026-12-14), none measured**: `rocketUncertaintyDatabase` holds the 45 Monte Carlo scales with a source and an evidence status per component (59 of 63 `Assumed`, 3 `Model proxy` for the WMM2025 field anomaly, 1 `Literature proxy` for thrust misalignment); the temperature coefficients are listed against their BMI088 and MS5611 tables, with the data-sheet magnitude used as σ marked as an assumption; the temperature draw is off by default since decision 38 | Sensors / Monte Carlo |
| VAL-04 | High | Gap | The validated range and assumptions of each model are undefined; results that rely on extrapolation are not flagged — **added 2026-12-13 (review summary)** — **column added in `4c8a5f0` (2026-12-14), no range defined**: each validation ID has a `ValidatedRange`, all 20 `Unestablished`, and `rocketValidationMatrix` refuses `Validated` without one; the only range flag in the campaign analysis is still the Cd-table Mach limit event | All subsystems |
| VAL-05 | Medium | Gap | No rule reserving independent recordings for validation (sensor, session and run IDs) — **added 2026-12-13 (review summary)** — **rule built in `4c8a5f0` (2026-12-14), no recording yet**: the validation matrix carries hardware, fit-session and validation-session IDs, and `rocketValidationMatrix` rejects a session used both to fit and to validate one claim (`testRocketMonteCarloConfidence`) | Sensors |
| ENV-13 | Medium | Enhancement | Stochastic altitude-dependent turbulence (Dryden or von Kármán) — **built 2026-12-10 (your decision 28: option 2)**: a frozen Dryden field along height, `Weather.TurbulenceW20` (0 = off); light turbulence adds 6 m of apogee and 40 m of drift spread (IREC) and +2° of angle of attack after rail exit; the sinusoid gusts add almost nothing; Navigation unaffected — **light turbulence on by default since 2026-12-11 (your decision 34)**, replacing the Monte Carlo sinusoid gust draws | Enviroment |
| ENV-14 | Low | Enhancement | Rail-button tip-off at rail exit | Enviroment |
| ENV-15 | Low | Enhancement | Thrust misalignment/offset with Monte Carlo dispersion — **built 2026-12-10 (your decision 27: option 2)**: `u.ThrustMisalignmentRad`, `u.ThrustOffsetM` (0 = off); 0.1° adds 189 m of drift and 2° of burnout-tilt spread (IREC; today's whole drift spread is 90 m); Navigation unaffected — **0.1° on by default since 2026-12-11 (your decision 34)**; skipped for a `MomentumModel` 1 vehicle | Enviroment / Monte Carlo |
| ENV-16 | Low | Enhancement | Pitch damping and nonlinear body lift at high angle of attack | Enviroment |
| ENV-18 | Medium | Enhancement | Wind scenario library (mean wind, shear profiles, archived soundings) — **study 2026-12-09** (section G): a 10 m/s headwind costs IREC 243 m of apogee and leaves the Calisto airbrake 32 m short (12 m of it over-braking, CTL-10); strong wind degrades the `stressed` attitude estimate; options in decision 24 — **option 2 built 2026-12-09 (your decision)**: historical-forecast endpoint and frozen real days (`RocketWeatherSource='snapshot'`), six 2024 Cup-week days; on them the IREC apogee is 144–212 m above the standard-atmosphere baseline and the Calisto airbrake ends +5.8 ± 2.1 m | Enviroment |
| ENV-19 | Low | Enhancement | Nozzle pressure-thrust correction (≈25 N at burnout altitude) | Enviroment |
| ENV-20 | Medium | Enhancement | Distinct power-on drag curve | Enviroment |
| ENV-21 | Medium | Enhancement | Roll dynamics check against flight data; roll–pitch resonance — **Phase 0 of the attitude-control study (2026-12-15, CTL-15)**: with the 0.5° cant the max roll-to-pitch frequency ratio while q̄ ≥ 2 kPa is 0.64 mean, 0.77 P95 (0 of 60 runs ≥ 1); with 1.0° all 60 cross, without any AoA growth, because the plant has no lock-in coupling (induced roll from AoA, lateral CM offset, Magnus); resonance margins are kinematic only | Enviroment |
| ENV-22 | Medium | Enhancement | Parachute opening loads | Enviroment |
| ENV-23 | Low | Enhancement | Rail friction and rail-button drag | Enviroment |
| NAV-01 | — | Closed | Quaternion and datum conventions consistent with truth (checks C1–C4) | — |
| NAV-02 | Low | Approx | Baro profile model vs truth atmosphere: ≤6.6 m at s=1; the scale state absorbs it (0.9 m residual); on a real forecast day the single-exponent residual is 11 m (NAV-33, 2026-12-05) | Navigation |
| NAV-03 | Medium | Approx | Onboard IGRF degree 3 vs truth degree 13: 2.4° reference-direction error — **fixed 2026-12-01** (onboard degree 13) | Navigation |
| NAV-04 | — | Closed | LLA mapping round trip | — |
| NAV-05 | — | Closed | GNSS R uses the per-fix reported sigma (incl. multipath) plus a latency term | — |
| NAV-06 | — | Closed | Geoid separation removed in `LLA to NED`; fresh/valid/age flags honoured | — |
| NAV-07 | High | Consistency | Attitude error 3–14° with NEES/3 ≈ 1.5–5 (filter overconfident) — **re-measured 2026-12-01**: stressed pad 4.8° (NEES/3 2.5), calibrated 0.4–4.5° (NEES/3 ≈ 0.06–0.1, now pessimistic); the cause is the uncalibrated magnetometer acting through the full-vector update (NAV-32 trial), not the update structure — **improved 2026-12-01 (your choice B, C, D)**: rate-scaled gyro noise, `sigma_g` 0.2 → 0.1 (calibrated apogee attitude 3.05° → 1.61°, 10-run Monte Carlo), magnetometer calibration test T10; open: calibration applied on board (NAV-18), calibrated attitude still pessimistic (NEES/3 ≈ 0.1) — **follow-up study 2026-12-02**: the excess covariance lies along the magnetic-field axis (set by `sigma_g`) and in the perpendicular plane (`sigma_mag` 0.03 vs budget 0.0106); without the trapezoidal step (NAV-13) consistency costs accuracy, with it `sigma_g` 0.05 halves the calibrated apogee attitude error (1.61° → 0.62°) and 0.02 + budget `sigma_mag` gives NEES/3 0.6–0.9 — **option 2 implemented 2026-12-02 (your decision)**: trapezoidal attitude step, `sigma_g` 0.05 for calibrated sensors (0.1 uncalibrated); apogee attitude 1.61° → 0.62° (calibrated), 1.78° → 0.62° (stressed + simulated calibration), 3.45° → 3.19° (stressed); attitude covariance still pessimistic in calibrated configurations — **re-measured 2026-12-14 (defaults of 2026-12-13, temperature on)**: no longer pessimistic everywhere: the gyro scale-factor temperature term (SEN-21), which the filter does not model, gives 3 of 10 `calibrated` runs 13–20° coast attitude RMS with coast NEES/3 1.3–3.2 (roll NEES up to 9.2) and coast velocity RMS 2–3.8 m/s; with that coefficient at 0 the profile is back to 1.05° and NEES/3 0.13; apogee altitude unaffected; decision 37 on standby (your decision 2026-12-14); the temperature model is off by default since the same day (decision 38), so the default flights are back to the temperature-off figures (section B3, "NAV-07 re-measurement"). **Open (2026-12-14)**. The [thermal-off study](#nav-07-thermal-off-study) isolates fixed magnetometer errors in the stressed profile. A comparison of T10 with Kok and Schön is proposed | Navigation |
| NAV-08 | High | Consistency | Boost velocity/position overconfident (velocity NEES/3 = 58; ≈15 m/s, ≈16 m peaks) — **re-measured 2026-12-01**: 4.2 / 3.3 m/s, NEES/3 3.8 / 2.3 (stressed / calibrated); driven by pad tilt, not the accelerometer — **boost velocity consistent after NAV-22 (2026-12-01)**: 3.75 / 3.19 m/s, NEES/3 0.73 / 1.55 | Navigation / Sensors |
| NAV-09 | Medium | Separation | Mode switch and initial attitude come from truth (ignition time, `RocketInitialState`) — **fixed 2026-12-01**: Launch Detector (1.5 g) and TRIAD alignment, both switchable | Navigation / init |
| NAV-10 | Medium | Defect (dead code) | Accelerometer-tilt update can never execute (its two gates now come from the Launch Detector output; still identical) — **fixed 2026-12-01: branch and `use_acc_tilt` input removed**; the accelerometer is used for attitude only on the pad (your decision); flights bit-identical; the pad phase keeps ending at the 1.5 g launch threshold (1.1 g tested in Monte Carlo, not adopted) | Navigation |
| NAV-11 | Medium | Tuning | Baro NIS 0.035: pressure variance overstated ≈30× — **retuned 2026-12-01** (5/8 Pa, neutral); NIS is not a valid check for this slow noise | Navigation |
| NAV-12 | Low | Consistency | GNSS correlated errors fused as white; position NEES/3 ≈ 6 in coast — **fixed 2026-12-01** (`MEKF.gnss_correlated_enabled`, 3 s window): vertical NEES 5.2 → 1.05–1.16 | Navigation |
| NAV-13 | Low | Approx | First-order Phi and strapdown (end-of-interval DCM, no coning/sculling) — **2026-12-01: the end-of-step rate leaves several degrees of roll error during the spin-up (NAV-07 study); a trapezoidal step was prototyped, not adopted** — **trapezoidal attitude step adopted 2026-12-02** (NAV-07 follow-up, your decision); second-order Phi and coning/sculling open — **2026-12-02: transition order is a setting** (`MEKF.phi_order`, default 1, bit-identical); order 2 measured: burnout attitude −20 to −24 %, coast attitude RMS −5 to −15 %, consistency unchanged; **default kept at 1 (your decision 2026-12-02)**; coning/sculling open | Navigation |
| NAV-14 | Low | Approx | Constant g0 (0.0153 m/s² off) and no Coriolis/Earth rate in the filter — **gravity fixed 2026-12-01** (WGS-84 at the estimated height); Coriolis/Earth rate open | Navigation |
| NAV-15 | Low | Approx | Gyro bias frozen in flight (≈1.5 °/s error at landing with current random walk) — **closed 2026-12-01**: resolved by SEN-02; the residual is g-sensitivity (NAV-30) | Navigation / Sensors |
| NAV-16 | Low | Gap | No touchdown or stationary re-detection after landing — **measured 2026-12-09** (ENV-17): the touchdown transient lasts about 10 s; no lasting attitude drift | Navigation |
| NAV-17 | Medium | Gap | No tracked Navigation checks; `checkBaroScaleIntegration` needs arguments — **fixed 2026-12-01** (`tests/checkNavigation.m`); **Monte Carlo consistency and regression check added 2026-12-01** (`tests/checkNavigationMonteCarlo.m`, baselines in `tests/baselines/`) | Navigation |
| NAV-18 | High | Enhancement | Pre-flight accelerometer calibration (6-position/tumble, temperature) applied before the filter — **procedure and offline tools added 2026-11-30** (`docs/imu-calibration-procedure.md`, `functions/aux_Calibration`); no real-IMU calibration yet; magnetometer added 2026-12-01 (T10); **onboard correction block added 2026-12-02** (`Calibration Correction` before the MEKF, `NavCalibrationSource` none / file / simulated): stressed sensors with a simulated calibration fly at `calibrated`-profile accuracy; **magnetometer (T10) from real bench logs through `runImuCalibration` 2026-12-02** (`calMag` reaches `'file'` mode) | Sensors / Navigation |
| NAV-19 | High | Enhancement | Accelerometer scale-factor and misalignment filter states (or consider parameters) | Navigation |
| NAV-20 | Medium | Enhancement | GNSS Doppler velocity measurement and update — **ranked first in the sensor additions survey 2026-12-09** (no new hardware; the 4 g limit drops the fix only in the boost, so it covers the coast, the airbrake phase); **scratch prototype measured 2026-12-16**: coast vertical-speed error ÷5–14, Calisto mode 5 apogee miss RMS 12.9 → 4.1 m and 3.9 → 0.4 m; an unmodelled receiver velocity delay makes it worse than no update; **built 2026-12-17 as a setting, off (your decision 45: option 4)**: receiver velocity output, MEKF update with assumed delay, procedure T12 and `gnssVelocityDelayEstimate` to measure the delay; switch on after T12 | Sensors / Navigation |
| NAV-21 | Medium | Enhancement | Resolve pad tilt-vs-bias ambiguity: rail attitude measurement, calibrated bias prior — **bias prior from the sensor profile 2026-12-01**; **rail attitude update added 2026-12-02 as a setting, off by default (your decision)**: pad-end attitude 0.92° → 0.43° (calibrated) and 3.47° → 1.72° (stressed), bias made observable; flight metrics barely change | Navigation / init |
| NAV-22 | Medium | Enhancement | Accelerometer process noise scaled with specific force during the burn — **implemented 2026-12-01** (`MEKF.acc_force_noise_enabled`, default on); `sigma_a` lowered 1.0 → 0.3 with NAV-12 | Navigation |
| NAV-23 | Low | Enhancement | Local (Somigliana) gravity in the stationary accelerometer update — **fixed 2026-12-01** (with NAV-14) | Navigation |
| NAV-24 | Medium | Enhancement | Fault detection and recovery: GNSS gate off (`NISLimit = inf`), no magnetometer gate, barometer gate only with the scale state; no reset logic — **study 2026-12-02** (scratch model, injected faults): magnetometer interference is the risk (10 µT for 8 s: 114° attitude error, not recovered by apogee); the barometer gate already rejects an ejection spike and a port step; timeout recovery and soft gating made faults worse — **gates added 2026-12-02 (your decision)**: magnetometer NIS gate 16.27 + field-magnitude check ±10 %, GNSS gate 16.27, no timeout; nominal flights unchanged; open: slow magnetometer interference (3 µT) passes undetected, event masking of known sources, bench survey T11 | Navigation |
| NAV-25 | Medium | Enhancement | Phase-scheduled noise (only the thrust-scaled accelerometer term of NAV-22 exists) | Navigation |
| NAV-26 | Medium | Enhancement | Target numerics: float32 behaviour, or a square-root/UD covariance form | Navigation / target |
| NAV-27 | Low | Enhancement | Observability Gramian by phase to justify estimated vs frozen states — **built 2026-12-11 (your decision 33: option 1)**: offline tool `runNavObservability` (replays the MEKF block code and records the Φ, Qd, H, R and gain masks it used; no model change) and `checkNavigationObservability` (8 PASS); nominal IREC flight, both profiles, filter covariance only: estimating the gyro and accelerometer biases in flight, or dropping the 100 m gate on `s`, changes the attitude, velocity and altitude σ by under 1.5 %; learning `s` without GNSS would lower the apogee altitude σ by 2 m (15.3 → 13.3 m); only the axial accelerometer scale factor is observable (NAV-19) | Navigation |
| NAV-28 | Low | Enhancement | Process each sensor at its own rate, with out-of-sequence handling | Navigation |
| NAV-29 | Low | Enhancement | Post-flight Rauch–Tung–Striebel smoother | Navigation |
| NAV-30 | Medium | Gap | Gyro g-sensitivity (SEN-15) is not compensated: the pad bias absorbs its 1 g value (0.058 °/s); up to ≈1 °/s in the burn — **compensation added 2026-12-01** (`MEKF.gyro_gsens_compensation`, default on) | Navigation |
| NAV-31 | Low | Decision | `Navigation.slx` carries an older, diverged MEKF (15 states, GNSS velocity input, no barometer scale) — **decided 2026-12-01: legacy replay model**, documented in `main.m`; fixes not ported | Navigation / model level |
| NAV-32 | High | Decision | Full-vector magnetometer update corrects tilt, so field-model and magnetometer errors tilt the attitude — **heading-only update tried 2026-12-01 and rejected for flight** (attitude diverged to 33–46° at apogee); full-vector update kept, heading-only option kept off (your decision 2026-12-01); the remaining remedy (magnetometer calibration or error states) is tracked in NAV-07 | Navigation |
| NAV-33 | Medium | Approx | Vertical channel after GNSS loss: the barometer scale `s` freezes at its last value; apogee error −24 m (GNSS lost at 8 s), −12 m (14 s), −2.6 m (20 s), −0.4 m (never) on one forecast day, mean of 6 GNSS seeds; the additive legacy path had −186 m on a +15 K day — **measured 2026-12-05**, nothing changed | Navigation / Monte Carlo |
| NAV-34 | Low | Gap | No flight-phase state machine: pad/launch (Launch Detector), ascent/boost/coast/stop (Control `Flight_enable`) and the truth plant's phase are inferred separately, and apogee and landing are not states. Per-phase MEKF tuning measured with the **true** phase: no better than one global setting out of sample (score 0.998 against 0.973, lower is better) — **measured 2026-12-07**; **step 1 built 2026-12-07** (root-level Flight Phase block read by Control; 11 flights bit-identical; decision 16, section D), **step 2 built 2026-12-07** (transition times against the truth in the Monte Carlo: BOOST +0.16 s after liftoff, COAST 22.7 s before apogee, DESCENT +0.53 s after it, 30 of 30 runs per profile), **step 3 designed 2026-12-08, not built** (apogee flag and altitude from the barometer: boxcar 0.25 s with a 2 m drop flags 0.74 s after apogee, 0 early in 20 flights; recommendation: three independent paths; decision 20, section D) | Navigation / Control / integration |
| NAV-35 | Low | Approx | Prelaunch pad interval: 50 s (`Rocket.IgnitionTime`) is longer than the estimator needs; 20 s is indistinguishable from 50 s over 30 paired runs per profile (attitude at ignition, in-flight errors, consistency) and cuts the simulated time per run by 37 % but the wall time by only about 3 % (a run spends about 31 s initializing and 3 s executing) — **measured 2026-12-07**; **default pad now 20 s (decision 18, 2026-12-07)**; **cause of the 31 s found** (six charts with non-tunable `Rocket`, `Weather`, `GNSSConfig` parameters) **and fixed in the model** (ten chart parameters made tunable; bit-identical, about 3 s per run instead of 35 s; uncommitted when written), decisions 18 and 19 (section D) done | Navigation / Environment |
| ENV-17 | Low | Approx | Ground impact resets velocity with no specific-force impulse, so the IMU never sees touchdown — **measured 2026-12-09**: about 10 s of Navigation transient after touchdown (vertical-velocity error equal to the descent rate, attitude error up to 16°), no gate rejections — **option 2 built 2026-12-10 (your decision 26)**: `Rocket.GroundImpactDecel` (0 = the reset, default; > 0 = a constant-deceleration crush the IMU sees, about 10 g at most at Ts = 0.02 s) — **10 g by default since 2026-12-11 (your decision 34)** | Enviroment / integration |
| CTL-01 | High | Gap | IREC has no airbrake drag data: controller disabled and plant ignores deployment, so the active closed loop is untestable | Control / Actuator / Enviroment |
| CTL-02 | — | Closed | Raw `f_meas` only drives burnout inference; thresholds have wide margin (checks F1–F6) | — |
| CTL-03 | Low | Approx | Navigation errors dominate apogee prediction early in coast (up to 22 m vs 5.5 m from the model) | Control / Navigation |
| CTL-04 | Medium | Design | 200 m/s deployment gate makes the 3000 m target unreachable in the Calisto airbrake case; MPC degenerates to full-open (+50.65 m) — **2026-12-08: replaced by a Mach 0.8 gate (your decision)**; control-law study and **new mode 5 (reference curves, your choice)**; whole model, Calisto, 20 runs: mode 4 +4.6 ± 9.0 m, mode 5 +1.9 ± 2.9 m (decision 22) — **mode 5 the default law (decision 22, your decision 2026-12-13)**: the Calisto airbrake scenario since `56f2931`, IREC (airbrake disabled) since 2026-12-13, flights unchanged | Control |
| CTL-05 | Low | Approx | Guidance prediction is 1-D vertical (no horizontal velocity in drag or Mach) | Control |
| CTL-06 | Low | Behaviour | Mode 1 (RocketPy law) redeploys and stays fully open during descent | Control |
| CTL-07 | Medium | Gap | MPC QP path not exercised in closed loop; target-processor timing unverified | Control |
| CTL-08 | Low | Doc / Cleanup | Comment/code mismatches; unused onboard Cd estimate; one-sample input delay undocumented | Control |
| CTL-09 | Medium | Gap | No tracked Control checks; integrated airbrake check is local-only and needs the model loaded — **`checkRocketAirbrakeSimulation` fixed 2026-12-10 (your choice: option 2)**: stale since it entered the repository (same failure at `c19c87f`), not a regression; now pinned to Calisto with the Canario Mach table and checked against an independent Mach-axis lookup; 3 of 3 flights pass | Control |
| CTL-10 | Medium | Enhancement | Wind and air data: guidance uses ground speed as airspeed — **measured 2026-12-09 (ENV-18 study)**: Calisto over-brakes by 11.6 ± 11.2 m (mode 5) and 14.2 ± 12.6 m (mode 4) in a 10 m/s headwind, 4.3 / 7.8 m in a 10 m/s crosswind | Control |
| CTL-11 | Medium | Enhancement | In-flight drag scale-factor estimate before committing to deployment — **2026-12-08 study (B4)**: a continuous estimate made a shooting law robust to a 30 % airbrake-drag error (1.75 m RMS with a 1 s actuator); not built (decision 22) | Control |
| CTL-12 | Medium | Enhancement | Safety interlocks: Mach 1, dynamic-pressure limit, retract before drogue or when Navigation is invalid | Control |
| CTL-13 | Low | Enhancement | Use the Navigation covariance in guidance aggressiveness | Control / Navigation |
| CTL-14 | Low | Enhancement | Code-generation equivalence (float32 vs MATLAB) for all modes | Control |
| CTL-15 | — | Closed | Active attitude control (roll and pitch/yaw stability augmentation) — **studied 2026-12-14/15, closed with no build (your decision 41)**: the competition rules allow only rate/stability augmentation after boost and neutral past 30° from launch elevation (TVC excluded); removing the 0.5° cant spin *doubles* the Navigation attitude error at apogee (+5.0°, rotation modulation); an ideal, unlimited pitch/yaw damper leaves the dispersions unchanged and raises the coast AoA; an ideal attitude hold towards vertical (added 2026-12-15, your decision 43: still closed) cuts the drift at apogee from 598 to 107 m with about 2.6° of fin deflection, but it was simulated on truth attitude and the IREC reading of it is open. Study: `docs/theory/attitude-control-study.md` | Control / Actuator |
| CTL-16 | Low | Enhancement | Guided parafoil recovery (EuRoC only) — **studied 2026-12-15, kept as an open EuRoC option (your decision 42), nothing built**: IREC forbids guided recovery (2026 §6.1.7, 2027 D&T-6.1.7) and gliders in payloads (D&T-9.1.3); EuRoC allows it (SRD 2025 RQT-0650) with the main at ≤ 450 m AGL. On 60 real-wind hours (2024 Cup week) the round main lands a median 1611 m from the pad; a parafoil opened at 450 m can reach the pad in 9 of 60 hours, a designated zone at the day's predicted landing point in 51; with reach to spare a scratch T-approach-style guidance lands a median 25–44 m from the target. Study: `docs/theory/parafoil-recovery-study.md` | Control / Enviroment / Actuator / Navigation |
| CTL-17 | Low | Enhancement | Thrust vector control (TVC) project, non-competition — **design basis written 2026-12-15 on your request, nothing built (decision 44 open)**. IREC and EuRoC keep control neutral through boost, so TVC is a separate project. On the IREC vehicle TVC is the stronger actuator only from rail exit (0.9 s) to about 2.2 s (59–90 N·m per degree). The regressive tail-off leaves 22 N·m per degree at max Q, where holding against a 5 m/s crosswind takes 4.2° of gimbal. Drift at apogee grows about 97 m per degree of burnout tilt along the rail heading, and the 5° rail tilt makes almost all of the nominal 575 m. A cascaded P/PI law, inverted by the control effectiveness T·l/I, reaches a 1.6–1.9 Hz crossover with ≥ 11.6 dB and ≥ 50° (linear check, 10 Hz servo). Recommended: simulation, then a bench, then a subscale demonstrator; not full scale. Study: `docs/theory/tvc-design.md` | Control / Actuator / Enviroment |
| ACT-01 | Medium | Gap | Ideal actuator identical to Control's own model: no lag, backlash, load-dependent rate or quantization; robustness to mismatch untested — **partly addressed 2026-12-14 (ACT-05, ACT-06)**: the servo's slew rate, delay, resolution, lag and backlash are now plant settings apart from Control's assumptions (off by default); load-dependent speed (ACT-07) and the mismatch campaign (ACT-11) open | Actuator / Control |
| ACT-02 | Medium | Gap | No failure modes (stuck, slow, partial, power loss); a non-finite command stops the simulation instead of a fail-safe | Actuator |
| ACT-03 | Low | Behaviour | Mode 1 applies 0.02 steps and the below-1500 m reset instantaneously (RocketPy semantics, not physical) | Actuator |
| ACT-04 | Low | Doc | Block comment says only modes 0/2 are rate-limited; modes 3/4 are too — **fixed 2026-12-14 with ACT-05**: the block header says every mode except 1 slews (kept in the ACT-06 code) | Actuator |
| ACT-05 | High | Enhancement | Separate truth-actuator settings from Control's assumptions (mismatch currently blocked by an assertion) — **fixed 2026-12-14 (your request)**: the Actuator block slews at the physical servo rate `Rocket.AirbrakeMaxLevelRate` (0 = Control's `Airbrake.MaxLevelRate`, the default; flights bit-identical); Control keeps its own assumption; a servo at half Control's rate flies in modes 5 and 4 without the assertion (`checkAirbrakeActuator`, 8 PASS) | Actuator / Control |
| ACT-06 | Medium | Enhancement | Servo dynamics: lag/bandwidth, transport delay, resolution, backlash — **built 2026-12-14 (your request)**: transport delay, target resolution, first-order lag inside the slew limit and linkage backlash (servo end points trimmed so the flaps reach their stops) as `Rocket.Airbrake*` settings, all 0 by default (flights bit-identical); `checkAirbrakeActuator` 17 PASS; Calisto: at a reachable target every combination within ACT-11's ranges moves the apogee by at most 0.08 m (modes 5 and 4), but with the brake saturated the apogee rises about 84 m per second of dead time (+1.7 m for a 20 ms delay, +8.4 m for 0.02 backlash); off by default until bench step tests of the flight servo (your decision 39) | Actuator |
| ACT-07 | Medium | Enhancement | Aerodynamic hinge-moment load: torque-speed slowdown and stall | Actuator / Enviroment |
| ACT-08 | Medium | Enhancement | Position sensor model and use of measured position in Control — **sensor additions survey 2026-12-09**: adds nothing in simulation until the truth actuator can differ from Control's proxy (ACT-05, then ACT-06) | Actuator / Control |
| ACT-09 | Medium | Enhancement | Failure injection (stuck, slow, runaway, brownout, asymmetric flap) and fail-safe policy | Actuator / Enviroment / Control |
| ACT-10 | Low | Enhancement | Explicit level → servo angle → flap angle → Cd mapping | Actuator / Enviroment |
| ACT-11 | Medium | Enhancement | Actuator robustness Monte Carlo against an apogee requirement | Integration |
| ACT-12 | Low | Enhancement | Control-side counterparts: plan from measured position, model delay, avoid infeasible plans, health monitoring | Control |
| ACT-13 | Low | Enhancement | Restrict mode 1 to comparison runs, or route it through the physical actuator model | Actuator / Control |
| ACT-14 | Low | Enhancement | Servo power and thermal limits (current draw, voltage sag, duty cycle) | Actuator |
| ACT-15 | Low | Enhancement | Flap structural limits: flutter, vibration, asymmetry tolerance | Actuator |
| ACT-16 | Low | Enhancement | Zero/end-point calibration and homing; effect of a position offset | Actuator |
| ENV-24 | Low | Cleanup | `ISA Pressure to Altitude2` (now Enviroment scope) is a closed round trip: it rebuilds the surveyed 1400 m from a pressure computed from it — **fixed 2026-12-09**: a Constant `LLA0(3)` feeds `h0_m`; flights change at round-off level (R1 worst 1.8e-11) | Enviroment |
| ENV-25 | Low | Robustness | `ISA Pressure to Altitude2` has no input validation (p ≤ 0, NaN) and is troposphere-only — **closed 2026-12-09**: the block was removed (ENV-24) | Enviroment |
| ENV-26 | Low | Approx | Monte Carlo vertical wind: each draw carries a height-independent vertical wind (σ 0.25 m/s) plus shear and gusts; a 0.43 m/s draw makes the main descent 6–8 % faster over the ground; RocketPy has none — **recorded 2026-12-09** | Enviroment / Monte Carlo |
| PA-01 | Medium | Defect | Error sign convention differs: truth − estimate for q/v/p, estimate − truth for biases — **fixed 2026-12-14 (your request)**: estimate − truth on every output, attitude included (the rotation from the true to the estimated body, minus the MEKF error state); the post-flight tool and the Monte Carlo consistency code use the same attitude sign; flight bit-identical (`checkPerformanceAnalysis`, 14 PASS) | Performance Analysis |
| PA-02 | Medium | Defect (misleading) | Bias errors use the additive bias as reference; accelerometer ranking inverted vs the effective error — **fixed 2026-12-14 (your request)**: the bias estimates are compared with the 1 s mean of the effective error the MEKF sees (calibration correction and gyro g-sensitivity compensation applied, minus truth); the additive-bias difference stays as a labelled diagnostic. In the coast the effective gyro error is scale factor and cross-axis terms on the 245 deg/s roll rate, which no bias state follows | Performance Analysis |
| PA-03 | Medium | Defect (misleading) | `q_error` is a component-wise quaternion difference (≈ half the angle in radians, no physical frame, sign-ambiguous) — **fixed 2026-12-14 (your request)**: attitude error vector [deg, body axes] and its angle [deg], independent of the quaternion signs | Performance Analysis |
| PA-04 | High | Gap | No consistency metrics (±σ, NEES/NIS); covariance is not routed to PA or the Monte Carlo metrics — **built 2026-12-14 (your request)**: NEES/3 and 95 % covariance coverage per block (attitude, velocity, position) and truth phase in the post-flight summary (boost, coast, descent, plus mean NIS per dof) and in the Monte Carlo row (boost, coast; 12 columns); nominal IREC `stressed` flight: attitude overconfident (coast NEES/3 1.79, coverage 0.76), velocity pessimistic (0.24, 1.00); the 12 columns are in the campaign statistics since `4c8a5f0` (PA-09); residual distributions and autocorrelation open | Performance Analysis |
| PA-05 | Low | Gap | No phase/event windows in PA; scope outputs include post-landing artifacts | Performance Analysis |
| PA-06 | Low | Gap | Error outputs feed scopes only (no named log with units); quantitative results depend on external scripts | Performance Analysis |
| PA-07 | Low | Cleanup | Redundant ZOHs; NEU errors vs NED covariance; units not labelled — **fixed 2026-12-14 (your request)**: ZOHs removed, velocity and position errors in NED, units in the output names | Performance Analysis |
| PA-08 | Low | Suspected | Position truth is the body origin O while Navigation estimates the IMU position; equal only while `IMUOffset = 0` | Performance Analysis / integration |
| PA-09 | High | Enhancement | Monte Carlo statistics: percentiles, dispersion ellipses, confidence intervals, run-count adequacy — **mostly built in `4c8a5f0` (2026-12-14)**: Student t intervals for means, order-statistic intervals for P05, median and P95, Wilson intervals for events with bounds for missing outcomes, convergence by run prefix with a requested-precision status, and paired or Sobol-replicate campaign comparison (`rocketMonteCarloCompare`); a single Sobol scramble no longer gets independent-sample intervals; the PA-04 and PA-16 columns are in the statistics; `testRocketMonteCarloConfidence` 19 of 19 (rerun 2026-12-14) — **landing dispersion ellipses built 2026-12-14 (your request)**: 1σ, 2σ and 3σ ellipses about the mean landing point from the sample covariance (RocketPy's convention; `LandingEllipseSigma`), each with its Gaussian probability, the landings inside, its axes and azimuth, and for pseudorandom campaigns the prediction ellipse that holds a new landing at that probability (F distribution; the 3σ ellipse holds 92.5 % at 10 runs, 97.5 % at 30); drawn on the landing panel and exported (`analysis-landing-ellipses.csv`); 32-run IREC campaign: σ 363 m along 176° and 226 m across, mean landing 682 m North and 79 m East, 12 / 26 / 31 of 32 inside 1σ / 2σ / 3σ; tests 23 of 23 — **tail run count sized 2026-12-14 (your request; measurement only)**: the P05 and P95 intervals get both ends from 72 runs, and the upper end of the P95 interval stops being the largest run from 110; from 100-run campaigns at the current defaults, the P95 interval narrows to ±25 % of its distance from the median at about 120–150 runs for apogee, landing range, Navigation height error and the `calibrated` coast attitude, 240–330 for the flight attitude errors, 330–630 for the coast NEES, and 460–650 for the `stressed` apogee attitude and coast velocity; ±10 % needs 400–2000 (apogee P95 ±39 m at 100 runs, ±23 m at 300, ±13 m at 1000); with the temperature model off the `calibrated` coast attitude is no longer heavy-tailed (P95 1.9°, largest of 100 runs 2.2°); decision 40: option 1, the rule is in `docs/procedures/monte-carlo.md`, "Run count for tail statistics" (your decision); a tail-precision report in the analysis is future work | Performance Analysis |
| PA-10 | High | Enhancement | Requirements traceability and automatic pass/fail | Performance Analysis |
| PA-11 | Medium | Enhancement | Golden per-configuration regression baselines with tolerances | Performance Analysis / tests |
| PA-12 | Medium | Enhancement | Truth-feedback ("oracle") run to split Navigation-induced from control-law apogee error | Performance Analysis |
| PA-13 | Low | Enhancement | Control-effort metrics (travel, time saturated, duty) | Performance Analysis |
| PA-14 | Low | Enhancement | Same metrics on replayed flight data (`Navigation.slx`) | Performance Analysis |
| PA-15 | Medium | Enhancement | Standard post-flight analysis plots for one flight (simulated or replayed): event markers, ±3σ bounds, consistency, airbrake, phase — **added 2026-12-11** (today's plots are scattered and use none of the covariance, innovation or phase logs) — **built 2026-12-13** (your request): `runPostFlightAnalysis` + `analysis/postflight`, IREC or Calisto airbrake flight, 10 figures + PDF + summary.json; `checkPostFlightAnalysis` 9 PASS, 0 FAIL, 7 INFO; flight-data replay still open (PA-14) | Performance Analysis |
| PA-16 | High | Gap | Physical apogee, estimated peak, detection time and the official logger reading are not reported separately with their datum and timestamp; IREC scores the COTS barometric logger, which under-reads true height by about 100–200 m on a hot day — **added 2026-12-13 (review summary, with the scoring evidence)** — **built 2026-12-14 (your request)**: the four are reported apart, each with its datum and time, in the post-flight summary and the Monte Carlo row (`rocketApogeeReport`); nominal IREC flight: physical 3498.3 m, Navigation peak 3500.9 m, detection 0.6 s after apogee, ideal ISA logger 3494.3 m; the warm-day table corrected by 2–3.5 m (40 / 59 / 77 points, not 39 / 58 / 76) | Performance Analysis / Control |
| INT-01 | — | Done | Full-flight RocketPy comparisons (IREC both momentum modes, calm and 8 m/s wind; Calisto with and without airbrakes) | Section F |
| INT-02 | Medium | Separation | Parachute deployment is triggered from truth apogee/height inside Enviroment, not by onboard logic | Integration |
| INT-03 | Medium | Gap | No step-size convergence study (Ts 0.02 s, RK4 MaxStep 2 ms) for truth or closed loop | Integration |
| INT-04 | Medium | Enhancement | Subsystem architecture: interface bus objects, data dictionary with units, per-subsystem harnesses | Integration |
| INT-05 | Medium | Enhancement | Continuous integration: tracked checks plus golden full-flight references with hashes | Integration |
| INT-06 | Medium | Enhancement | Processor-in-the-loop for Navigation + Control on the target (float32, timing) | Integration |
| INT-07 | Medium | Defect (test) | `checkRocketMonteCarlo` golden nominal apogee fails: 1.9e-5 m off before this fix phase; +4.49 m after Sensors batch B; 3250.68 m on 2026-12-11 with the decision-34 effects off (stale by about 254 m since an earlier change) | Monte Carlo / tests |
| INT-08 | Medium | Defect | The zero-uncertainty Monte Carlo run renews the Dryden turbulence seed (66,229,865 instead of the nominal 1), so it is not the nominal flight — **added 2026-12-13 (review summary; Medium, your decision)** — **fixed 2026-12-13 (your decision)**: the seed is renewed only with `RandomizeNoiseSeeds`; the zero-uncertainty run keeps seed 1 and exactly the nominal field (`checkRocketDispersionOptions`); `checkRocketMonteCarlo` still fails on its stale golden value (INT-07) | Monte Carlo / tests |
| INT-09 | High | Defect | Simulated calibration shifts the later Monte Carlo draws, so the `stressed` + simulated-calibration runs are not paired with the other profiles — **added 2026-12-13 (review summary)**; measured: with the calibration seed on its own stream the profile's coast attitude RMS is 2.94° against 7.11°, equal to `calibrated` (2.92°) — **fixed 2026-12-13 (your decision: one random stream per effect)**: sensor systematic errors, simulated calibration, thrust misalignment, thrust offset, turbulence seed, field anomaly and temperature each draw from their own substream, so switching any one changes no other draw (new pairing check, which fails on the old sampler); the three Navigation baselines rewritten (R1 = 0 on rerun); `calibrated` and simulated calibration now have the same high runs (coast attitude RMS 6.54° and 6.28°) | Monte Carlo / tests |
| INT-10 | Medium | Configuration | Documentation and ledger differ from the effective defaults — **added 2026-12-13 (review summary)**; the temperature-offset and overview parts fixed the same day; decision 22 still says Calisto uses mode 4 (the code selects mode 5) — **decision 22 fixed 2026-12-13** (mode 5 decided as the default law, IREC switched) — **preset check built 2026-12-14 (your request), closed**: `checkDocumentedPresets` initializes seven presets and checks 102 documented claims, each on its passage and its value; it found five stale passages and a sweep of the other guides three more, all fixed in the guides (code unchanged) | Integration / docs |
| INT-11 | High | Gap | No assessment of simulation credibility for each intended decision (NASA-STD-7009B): supporting verification, validation, uncertainty and limitations — **added 2026-12-13 (review summary)** | Integration |
| INT-12 | Medium | Defect | The Monte Carlo campaign summary writes fixed calibration and gust descriptions whatever the configuration — **added 2026-12-13 (review summary)**, confirmed in the code — **fixed 2026-12-14 (your request)**: `summary.Configuration` is derived from the campaign's options, nominal settings and cases (onboard models, IMU calibration correction, sensor errors and seeds, turbulence, gusts, temperature, thrust, field anomaly, random streams); the fixed fields are gone; checked against the manifest's draws | Monte Carlo |

---

## A. Enviroment issues (subsystem approved; issues open)

**Realism defaults switched on (2026-12-11, your decision 34).** Four plant effects that existed as options are now on by default. The flight code (MEKF, control, onboard calibration correction) is unchanged.

| Effect | Setting | Before | Now |
|---|---|---|---|
| Sensor temperature (SEN-21) | `Sensor.Thermal` (`sensorSettings.m`), `u.SensorThermalOffsetK` | off; σ 0 | on: die 20 K (10 K since 2026-12-13, see below) above the calibration temperature at power-on, 5 K warm-up (τ 300 s, power-on 600 s before ignition), −1 K/km in flight; Monte Carlo offset σ 10 K, coefficient signs drawn; **off again since 2026-12-14 (decision 38)** |
| Dryden turbulence (ENV-13) | `Weather.TurbulenceW20` (`weatherSettings.m`) | 0 | 15 kt (7.72 m/s, light); field seed 1 in the nominal flight, one seed per Monte Carlo draw |
| Sinusoid gusts (Monte Carlo) | `u.AdditionalGustRmsNED` | [0.6; 0.6; 0.1] m/s | 0: the Dryden field replaces them; the stream still consumes these draws |
| Thrust misalignment (ENV-15) | `u.ThrustMisalignmentRad` | 0 | 0.1° (Le et al. 2021); the lateral offset `u.ThrustOffsetM` stays 0 (no published value) |
| Touchdown crush (ENV-17) | `Rocket.GroundImpactDecel` (`rocketPlantSettings.m`) | 0 (velocity reset) | 10 g |

- *Assumptions.* The temperature profile stands until the avionics-bay temperature is logged: an IMU calibrated in a lab at about 25 °C and flown from a sunny IREC pad in June. W20 and the misalignment are the values of the ENV-13/15 study.
- *Code changes besides the settings.*
  - `weatherSettings.m` builds the Dryden field once on the synthetic wind: `rocketWeatherValidateConfig` refuses W20 > 0 without a complete table, and the weather loaders validate before `rocketPlantMain` rebuilds the field on the loaded wind.
  - Thrust misalignment in RocketPy replay mode (`Rocket.MomentumModel` 1, the Calisto vehicle): `rocketMonteCarloSample.m` now skips it without drawing (it refused it before), and `runRocketMonteCarlo.m` warns once per campaign (`RocketMC:MisalignmentSkipped`) and records 0 in the campaign options.
  - Checks against exact laws or RocketPy keep the effects off in their own fixtures: `checkRocketWeather` and `checkRocketCdControl` set W20 = 0; `checkRocketWeatherSnapshots` compares `rocketPlantMain` with the loader followed by the turbulence build; `checkSensors` switches the temperature model off for its other groups (group T checks the default and the model on and off); the full flight of `checkRocketPlant` accepts the crush depth (0.18 m, bounded by v²/2a + v·Ts) instead of exactly 0; `checkRocketDispersionOptions` checks the new defaults, the draw order with the later draws held off, and the mode-1 skip.
- *Nominal IREC flight* (pad 20 s, flown to landing; "off" sets the four effects to their previous values, which reproduces the previous flights by construction):

  | Quantity | stressed off | stressed on | calibrated off | calibrated on |
  |---|---|---|---|---|
  | Apogee AGL [m] | 3488.5 | 3498.3 | 3488.5 | 3498.3 |
  | Landing time after ignition [s] | 220.96 | 225.72 | 220.96 | 225.72 |
  | Landing drift [m] | 656.3 | 515.0 | 656.3 | 515.0 |
  | Attitude error at burnout / apogee [°] | 2.48 / 2.22 | 6.47 / 4.63 | 0.62 / 0.46 | 7.76 / 6.65 |
  | Coast attitude RMS [°] | 3.15 | 7.71 | 0.73 | 10.89 |
  | Coast attitude NEES/3 | 1.81 | 1.81 | 0.12 | 0.93 |
  | Coast velocity RMS [m/s] | 0.76 | 1.18 | 0.63 | 2.09 |
  | Navigation apogee altitude error [m] | 2.73 | 2.55 | 2.79 | 2.71 |
  | Touchdown peak specific force, truth / IMU [g] | 1.00 / 1.02 | 10.99 / 11.05 | 1.00 / 1.01 | 10.99 / 11.03 |

  One effect at a time: the temperature alone gives the attitude and velocity changes (burnout / apogee 6.52° / 4.83° `stressed`, 7.75° / 6.87° `calibrated`); the turbulence alone gives +9.8 m of apogee, +4.7 s of descent and the drift change (one field realization), attitude within 0.2°; the crush alone changes only the touchdown (11 g at the IMU; landing position error 0.30 / 0.64 m against 0.38 / 0.69 m). No magnetometer, GNSS or barometer update is rejected in any case.
- *Monte Carlo baselines* (`checkNavigationMonteCarlo`, 10 runs per profile, seed 20261014; means, before → after; rewritten 2026-12-11):

  | Mean | stressed | calibrated | stressed, simulated calibration |
  |---|---|---|---|
  | Attitude at burnout [°] | 4.56 → 4.83 | 0.88 → 3.31 | 0.57 → 7.23 |
  | Attitude at apogee [°] | 3.35 → 4.30 | 0.95 → 3.26 | 1.02 → 8.05 |
  | Coast attitude RMS [°] | 4.65 → 5.71 | 1.02 → 4.85 | 1.04 → 10.97 |
  | Coast velocity RMS [m/s] | 0.58 → 0.80 | 0.30 → 0.90 | 0.28 → 1.75 |
  | Coast attitude NEES/3 | 1.36 → 1.35 | 0.12 → 0.35 | 0.06 → 1.45 |
  | Coast velocity NEES/3 | 0.13 → 0.19 | 0.05 → 0.35 | 0.05 → 1.65 |
  | Pad-end attitude [°] | 3.45 → 3.50 | 0.95 → 1.02 | 0.52 → 0.73 |
  | Apogee altitude error [m] | 0.73 → 0.58 | 0.79 → 0.72 | 0.81 → 0.80 |

  Every NEES/dof stays below the limit of 2, no gated update is rejected in nominal flight and no launch latch is early. The simulated onboard calibration removes every systematic error except the temperature one, so it loses the most.
- *Calisto airbrake flight* (the zero-uncertainty flight of `checkRocketMonteCarlo`: `stressed`, airbrake on, target 3000 m, 40 s):

  | Case | Apogee AGL [m] | Max / RMS attitude error [°] | Max position error [m] |
  |---|---|---|---|
  | off | 3250.68 | 27.9 / 9.2 | 7.0 |
  | temperature only | 3250.68 | 84.1 / 49.1 | 643.3 |
  | turbulence only | 3255.85 | 27.8 / 9.2 | 7.0 |
  | all on | 3255.85 | 82.8 / 40.3 | 531.9 |

  Calisto spins at up to 20.4 rad/s in this scenario (0.5° fin cant), so the gyro scale-factor temperature term alone takes the attitude error from 28° to 84°; the airbrake still reaches the same apogee. This is a Navigation result under realistic conditions, not a check failure; SEN-21 options 3 (onboard thermal correction after T6) and 4 (gyro scale-factor states) address it.
- *Checks* (headless, fresh MATLAB sessions):
  - `checkNavigationMonteCarlo`: baselines rewritten (34 PASS, 0 FAIL, 40 INFO; simulated calibration 17 / 0 / 20), then R1 = 0 on two reruns, the second after the sampler change (36 / 0 / 38; 18 / 0 / 19).
  - `checkSensors` 90 PASS, 0 FAIL, 7 INFO; `checkNavigation` 69 / 0 / 13 (it runs `checkBaroScaleIntegration`); `checkImuCalibration` 56 / 0 / 28; `checkFlightPhase` 28 / 0 / 2; `checkNavigationObservability` 8 / 0 / 7; `checkAirbrakeCurvesExport` 5 / 0 / 1; `checkRocketDispersionOptions` 9 of 9.
  - PASS: `checkRocketPlant`, `checkRocketWeather`, `checkRocketWeatherSnapshots`, `checkRocketCdControl` (after the fixture changes above), `checkRocketAirbrakeSimulation`, `checkIrecConfiguration`, `checkRocketWeatherForecast`, `checkMagneticField`, `checkMandiocaMotorData`, `checkRocketMotor`, `checkRocketCenterOfMass`, `checkRocketAerodynamics`, `checkCanarioCd`, `checkRocketCdLookup`, `checkRocketCdLookupCsv`, `checkRocketAirbrake`, `checkAirbrakeLQR`, `checkAirbrakeMPCState`, `checkRocketAirbrakesCd`, `checkRocketPyAirbrake`, `checkRocketPyExactAirbrake`, `checkBaroScaleEstimator`.
  - `checkRocketMonteCarlo` fails at its golden apogee (line 52, INT-07), as before; with the misalignment skip it reaches that line again.
- *Not changed:* the MEKF has no temperature model (SEN-21: widening its rate-scaled gyro noise recovers consistency, not accuracy); the IREC airbrake stays disabled; the Calisto vehicle has the same defaults, with the misalignment skipped in its RocketPy replay mode. Evidence in section E.

**Temperature offset 10 K (2026-12-13, your decision).** Commit `0455261` set `Sensor.Thermal.OffsetK = 10`, while this ledger, the settings comment, `checkSensors` T1, `checkRocketDispersionOptions` and the three Monte Carlo baselines had 20 K. `checkNavigationMonteCarlo` failed its regression row (R1 worst 5.70, 18.08 and 24.11 tolerances for stressed, calibrated and simulated calibration) and passed with the offset forced to 20 K, so the baselines were the 20 K flights. You chose 10 K, the value in the code. The numbers of the block above stay as measured at 20 K.
- *Changed:* the comment in `config/sensors/sensorSettings.m` (the setting itself was already 10 K); the expected default in `checkSensors` T1 and in `checkRocketDispersionOptions`; `docs/architecture/system-overview.md` (the temperature model was described as optional); the three baselines, rewritten with `UpdateBaseline` (10 runs per profile, seed 20261014, model SHA-256 `9aa1c4f9...f6b0`; the reorganized tree, committed as `52a18c6` while the job ran, so the files record `702ab95`, the HEAD when they were written).
- *Monte Carlo baselines* (means, 20 K → 10 K):

  | Mean | stressed | calibrated | stressed, simulated calibration |
  |---|---|---|---|
  | Attitude at burnout [°] | 4.83 → 4.46 | 3.31 → 2.11 | 7.23 → 4.39 |
  | Attitude at apogee [°] | 4.30 → 3.90 | 3.26 → 2.04 | 8.05 → 5.36 |
  | Coast attitude RMS [°] | 5.71 → 5.00 | 4.85 → 2.92 | 10.97 → 7.11 |
  | Coast velocity RMS [m/s] | 0.80 → 0.68 | 0.90 → 0.59 | 1.75 → 1.11 |
  | Coast attitude NEES/3 | 1.35 → 1.34 | 0.35 → 0.19 | 1.45 → 0.64 |
  | Coast velocity NEES/3 | 0.19 → 0.15 | 0.35 → 0.16 | 1.65 → 0.62 |
  | Pad-end attitude [°] | 3.50 → 3.43 | 1.02 → 0.88 | 0.73 → 0.64 |
  | Apogee altitude error [m] | 0.58 → 0.60 | 0.72 → 0.74 | 0.80 → 0.80 |

- *Checks* (headless, one fresh MATLAB session): baselines written (34 PASS, 0 FAIL, 40 INFO; simulated calibration 17 / 0 / 20), then R1 = 0 on a rerun (36 / 0 / 38; 18 / 0 / 19); `checkSensors` 90 PASS, 0 FAIL; `checkRocketDispersionOptions` passes. The model and the flight code are unchanged, so no other check is affected.
- *Not a paired comparison:* the simulated-calibration column still gets different late draws from the other two (thrust misalignment, turbulence seed, field anomaly and temperature come after its calibration seed in the stream). With the calibration seed taken from its own stream (scratch probe, 10 K, same 10 runs) its coast attitude RMS is 2.94° (max 8.6°) against 2.92° (max 7.5°) for `calibrated`, with the same runs high in both: the gap in the table comes from the draws, not from the calibration. Recorded as INT-09 (section G, integration); not fixed. Evidence in section E. **Fixed later the same day (INT-09, one random stream per effect):** the three baselines were rewritten again; the table above is from the earlier draws (section G, INT-09, "Implemented").

**Sensor temperature off by default (2026-12-14, your decision 38).** With NAV-07 on standby (decision 37), the sensor temperature model is switched off by default; the model, its profile and the Monte Carlo draw stay available as settings. Dryden turbulence, thrust misalignment and the touchdown crush stay on (decision 34). The flight code is unchanged.
- *Changed:* `config/sensors/sensorSettings.m` (`Sensor.Thermal.Enabled = 0`; the profile stays 10 K offset, 5 K warm-up, −1 K/km for `Enabled = 1`); `config/simulation/rocketMonteCarloSettings.m` (`u.SensorThermalOffsetK = 0`; 10 K is the spread to use with the model on); `README.md`, `docs/procedures/simulation.md` and `docs/architecture/system-overview.md` (the documented defaults); `checkSensors` T1, `checkRocketDispersionOptions` (the defaults row expects no temperature draw; the effect-pairing toggle, the Sobol replicate row and the temperature statistics switch the spread on at 10 K explicitly; the campaign-summary row expects "off" for the defaults and keeps the nominal-model text with `Enabled = 1` in the other campaign) and `checkDocumentedPresets` (the same 102 claims, rewritten for the new passages); the three Monte Carlo baselines.
- *Working tree:* another editor's uncommitted refactor moves the Monte Carlo scales from `rocketMonteCarloSettings.m` into a new untracked `config/simulation/rocketUncertaintyDatabase.m`; its `SensorThermalOffsetK` entry was set to 0 as well, so the working tree runs with the same defaults. The committed change is verified on `e524c64` without that refactor (branch `thermal-off`).
- *Monte Carlo baselines* (`checkNavigationMonteCarlo`, `UpdateBaseline = true`, 10 runs each; model `ab972215…`, recorded commit `e524c64`; means, 10 K on → off; they equal the temperature-off cases of the NAV-07 re-measurement):

  | Mean | `stressed` | `calibrated` | `stressed` + `'simulated'` |
  |---|---|---|---|
  | Coast attitude RMS [°] | 6.89 → 4.87 | 6.54 → 1.10 | 6.28 → 0.95 |
  | Attitude at apogee [°] | 4.82 → 4.19 | 4.44 → 0.99 | 4.02 → 0.66 |
  | Attitude at burnout [°] | 6.26 → 4.41 | 4.33 → 1.02 | 4.36 → 0.83 |
  | Attitude at ignition [°] | 4.60 → 4.56 | 1.10 → 1.03 | 0.81 → 0.72 |
  | Attitude NEES/3, boost; coast | 1.77; 1.48 → 1.76; 1.44 | 0.31; 0.77 → 0.21; 0.13 | 0.22; 0.67 → 0.08; 0.06 |
  | Boost velocity RMS [m/s] | 2.94 → 2.91 | 2.00 → 1.84 | 1.90 → 1.59 |
  | Coast velocity RMS [m/s]; NEES/3 | 0.95; 0.32 → 0.72; 0.22 | 1.19; 0.98 → 0.33; 0.06 | 1.14; 0.91 → 0.29; 0.05 |
  | Coast position NEES/3 | 0.60 → 0.54 | 0.99 → 0.52 | 0.94 → 0.50 |
  | Apogee altitude error RMS [m] | 2.10 → 2.07 | 1.94 → 1.89 | 1.88 → 1.84 |
  | GNSS NIS | 0.090 → 0.081 | 0.148 → 0.070 | 0.141 → 0.068 |

  Barometer NIS and launch latency (0.136–0.138 s) are unchanged. The `stressed` attitude stays overconfident (coast NEES/3 1.44, three runs at 2.3–4.5), as before the temperature model (NAV-07).
- *Checks (worktree at `e524c64` plus this change, one MATLAB session):* `checkSensors` 90 PASS, 0 FAIL, 7 INFO; `checkRocketDispersionOptions` passes; `checkDocumentedPresets` 102 of 102; `testRocketFlightMetrics` passes; `checkNavigation` 69 PASS, 0 FAIL, 13 INFO; `checkNavigationMonteCarlo` rewrite 34 PASS / 17 PASS, then against the new baselines `stressed` + `calibrated` 36 PASS, 0 FAIL, 38 INFO and `stressed` + `'simulated'` 18 PASS, 0 FAIL, 19 INFO, worst |Δ|/tolerance 0 for all three; `checkFlightPhase` 28 PASS, 0 FAIL, 2 INFO; `checkPerformanceAnalysis` 14 PASS, 0 FAIL, 5 INFO; `checkPostFlightAnalysis` 13 PASS, 0 FAIL, 11 INFO; `checkAirbrakeActuator` 8 PASS, 0 FAIL, 3 INFO; `checkRocketAirbrakeSimulation` passes. Not run: `checkRocketPlant` and the RocketPy comparisons (the truth plant does not read the sensor temperature while the IREC airbrakes are disabled), `checkRocketMonteCarlo` (fails at INT-07).

**Re-check of the Enviroment checks (2026-12-09, main `56f2931`).** The 16 tracked checks that need no model, run headless with reports written to a scratch folder:

| Result | Checks |
|---|---|
| PASS | `checkRocketPlant` (172 s), `checkRocketWeather`, `checkRocketCenterOfMass`, `checkRocketAerodynamics`, `checkRocketMotor`, `checkRocketCdLookup`, `checkRocketCdLookupCsv`, `checkMandiocaMotorData`, `checkRocketWeatherForecast`, `checkCanarioCd`, `checkRocketAirbrake`, `checkRocketPyAirbrake`, `checkRocketPyExactAirbrake` (each under 4 s) |
| FAIL → fixed | `checkRocketCdControl`: the ENV-02 fixture; 8 of 8 after the fix |
| FAIL → fixed | `checkIrecConfiguration` and `checkRocketAirbrakesCd` (1 of 19 tests): missing RocketPy references (ENV-03); 8 of 8 and 19 of 19 after the fix |

Not run: `checkRocketAirbrakeSimulation` and `checkRocketMonteCarlo` (they need the model; INT-07 is known). Still present on this revision, by reading the model and code: the relative paths of the PostLoadFcn and the base-workspace selectors (ENV-04), and the round-trip block `ISA Pressure to Altitude2` with `Constant8` (ENV-24). Weather-table margin (ENV-06): the nominal IREC apogee is 4888 m MSL against the 7400 m top of the table (2.5 km); Calisto's notebook table spans 1271–7471 m MSL; the dispersed maximum was not measured.

### ENV-01 (High): truth plant reproduces RocketPy's reversed CM vector sign

- **Where:** `Navigation/settings/rocketIrecParameters.m:125` (`RocketParameters.MomentumModel=1`); sign flip in `functions/aux_Rocket/rocketPlantMomentum.m:29-35`.
- **What:** RocketPy 1.13.0 `rocket.py:1013` builds `com_to_cdm_function` as the vector from the CM to the dry CM. `flight.py:2509`, `:2683` and `:2695` use it as `r_CM`, which the generalized equations need as the vector from the dry CM to the CM. Mode 1 copies this; mode 0 is the physical form.
- **Evidence:**
  - Mode 1 matches RocketPy angular acceleration to ≈1e-6 relative.
  - Mode 0 vs mode 1, pitch/yaw angular acceleration: 77% different at τ=0.8 s, 44% at 1.955 s, 1.8% at 3.5 s, 0 after burnout.
  - Effect: the restoring lever arm grows by 2|c| (about 1.7 calibers at τ=0.8 s).
  - RocketPy's docs page does not state the vector's reference point; `master` has the same formula. Whether RocketPy has acknowledged this was not checked.
- **Proposed action:** use `MomentumModel=0` for GNC truth; select mode 1 only for RocketPy replay through a `SimulationInput` variable.
- **Tradeoff:** the burn phase no longer matches RocketPy exactly.
- **Verify:** rerun the derivative comparison and `checkRocketCenterOfMass`; then compare full flights in both modes (INT-01).
- **Needs:** your decision.
- **Integration evidence (section F):**
  - Calm air: mode 1 matches RocketPy apogee to −0.15 m; mode 0 differs by +0.31 m, with 0.37° maximum nose-direction difference.
  - 8 m/s wind toward East: mode 1 matches RocketPy to −0.03 m apogee and 0.02°; mode 0 gives +24.7 m apogee, 150 m less upwind weathercock drift at apogee (549 vs 699 m), and up to 6.2° attitude difference (3.6° in the burn).
  - Severity stays High: the choice matters in wind, which is exactly where GNC is exercised.
- **Study (2026-12-02).** Evidence in section E.
  - *Upstream status.* RocketPy confirmed the defect. [Issue #1186](https://github.com/RocketPy-Team/RocketPy/issues/1186) (opened 2026-08-25) makes the same diagnosis: `com_to_cdm_function` and `nozzle_to_cdm` point toward the dry CM, while `u_dot_generalized` reads them as vectors from it. [PR #1196](https://github.com/RocketPy-Team/RocketPy/pull/1196) was merged into `develop` on 2026-11-16 (merge commit `aee512f8`). It negates both vectors where they are read and flips the sign of the `r_CM ^ w_dot` term in `v_dot`. No release carries it yet: the latest is v1.13.0 (2026-07-22), and `master` is 109 commits behind `aee512f8`. The PR states that every result of the generalized equations moves; on the measured 2024 Defiance flight its apogee error goes from 0.693 % to 0.648 %. With these changes the RocketPy equations are, term by term, the mode-0 equations of `rocketPlantMomentum.m` (O at the combined dry CM). The rail law (`udot_rail1`) is unchanged.
  - *Closed-form checks of `rocketPlantMomentum`.* Rigid body, constant mass, no gravity; m = 40 kg, I_CM = [60 60 2] kg·m², CM 0.3 m from O along +z, F = 100 N along x.

    | Case | Expected | Mode 0 | Mode 1 |
    |---|---|---|---|
    | Force through the CM: angular acceleration about y [rad/s²] | 0 | 0 | +1.0 |
    | Force at O, the dry CM (the issue #1186 case): angular acceleration about y [rad/s²] | −0.5 | −0.5 | +0.5 |
    | Torque-free spin, 1 rad/s about x: acceleration of O along z [m/s²] | +0.3 (toward the CM) | +0.3 | −0.3 |
    | Force 0.8 m aft of O, the same body described about the CM: angular acceleration about y [rad/s²] | −1.833 | −1.833 | −0.833 |

    Mode 0 is exact in all four cases. Mode 1 rotates the body under a force through its CM, and its answer depends on which reference point describes the same body.
  - *Full ascents against RocketPy.* Two RocketPy references: stock 1.13.0 (`.rp-env`), and 1.13.0 with the PR #1196 lines applied to a scratch copy of the package. RocketPy apogees, stock → patched: IREC calm 3488.12 → 3488.23 m; 8 m/s crosswind toward East 3410.91 → 3435.37 m (East at apogee −698.7 → −549.3 m); 8 m/s headwind toward South 3319.43 → 3359.40 m (North at apogee 1229.7 → 1087.2 m); Calisto calm 3305.48 → 3304.68 m. The Simulink runs use the repository model with InitFcn overrides; the table gives Simulink minus RocketPy.

    | Case | Mode | vs stock 1.13.0: apogee / horizontal at apogee / max nose-direction difference | vs 1.13.0 + PR #1196: same |
    |---|---|---|---|
    | IREC calm | 1 | −0.15 m / 0.0 m / 0.02° | −0.26 m / 5.5 m / 0.37° |
    | IREC calm | 0 | +0.31 m / 5.4 m / 0.38° | +0.20 m / 0.1 m / 0.01° |
    | IREC 8 m/s crosswind | 1 | +0.03 m / 0.6 m / 0.02° | −24.43 m / 148.9 m / 6.13° |
    | IREC 8 m/s crosswind | 0 | +24.78 m / 149.7 m / 6.17° | +0.32 m / 0.3 m / 0.03° |
    | IREC 8 m/s headwind | 1 | +0.05 m / 0.8 m / 0.01° | −39.92 m / 141.7 m / 4.22° |
    | IREC 8 m/s headwind | 0 | +40.29 m / 143.0 m / 4.25° | +0.33 m / 0.4 m / 0.02° |
    | Calisto calm | 1 | −0.44 m / 0.2 m / 0.09° | +0.36 m / 5.0 m / 0.42° |
    | Calisto calm | 0 | −0.22 m / 5.3 m / 0.27° | +0.58 m / 0.0 m / 0.08° |

    Each mode matches its own RocketPy: mode 1 against stock within 0.44 m of apogee and 0.8 m of position, mode 0 against the patched copy within 0.58 m and 0.4 m (IREC within 0.33 m; the cause of the slightly larger mode-0 apogee residual was not isolated). The cross pairs differ by 24–40 m of apogee and 142–150 m of position at apogee in 8 m/s of wind. The rail-exit time differs by +0.009 s in every row, which is the 0.02 s state log, not the model. The earlier tradeoff above ("the burn phase no longer matches RocketPy exactly") no longer holds: mode 0 matches the corrected RocketPy.
  - *Navigation Monte Carlo.* Scratch copy of `checkNavigationMonteCarlo` that overrides `Rocket.MomentumModel` in the nominal snapshot and adds truth-trajectory metrics. It flies the tracked draws, 10 runs per profile, whose dispersed weather includes the wind offset and shear of `rocketMonteCarloSettings`. Mode 1 reproduces both committed baselines (R1 worst deviation 0). Mode 0: every C1, L1 and G1 row passes. R1 passes for stressed (worst 0.63) and fails for calibrated (worst 1.50), on one metric: attitude error at burnout, 0.687° → 0.651°. Largest changes of the Navigation means, mode 1 → 0: stressed coast attitude RMS 4.68 → 4.70°, attitude at apogee 3.19 → 3.24°, apogee altitude error 0.503 → 0.507 m; calibrated attitude at apogee 0.616 → 0.630°, coast attitude RMS 0.915 → 0.924°. Every NEES mean moves by less than 0.01. Truth (the same draws in both profiles), mean over runs, mode 1 → 0, with the largest single-run change in brackets: apogee 3512.31 → 3514.00 m (9.1 m); horizontal distance at apogee 575.5 → 567.1 m (53.7 m); maximum pitch/yaw rate 23.9 → 24.3 °/s (1.2 °/s); nose tilt at burnout 5.93 → 5.81° (0.58°); rail-exit speed 25.208 → 25.248 m/s (on the rail, mode 1 uses RocketPy's axial law and mode 0 the full equations; why this offset appears in the dispersed runs and not in the nominal flight of section F was not isolated). Navigation is driven by the IMU and does not model the plant's rotational dynamics, so it hardly notices the mode. The truth trajectory, which Control and the landing dispersion will be judged against, does.
  - *What a switch to mode 0 touches.* `settings/rocketIrecParameters.m:125`; the three Navigation Monte Carlo baselines (the calibrated one fails R1 otherwise; the stressed `'simulated'` one was not run in this study); `settings/mandioca_2024/README.md:119` and `:131` (the stated mode and the 3487.96 m baseline apogee); the reference numbers in `.claude/agents/flight-sim-analyst.md:66`; the active-configuration line at the top of this file. No other tracked check reads the IREC mode: `checkSensors` drives a harness, and the Calisto checks (`checkRocketPy*`, `checkRocketMonteCarlo`) keep mode 1.
  - *Options (section D item 1).* (1) IREC to mode 0 now; Calisto keeps mode 1 as the RocketPy 1.13.0 replay convention; rewrite the three baselines and the documents above. (2) Keep mode 1 until a RocketPy release carries PR #1196, then move IREC and Calisto together and regenerate the RocketPy references from that release.
- **Implemented (2026-12-02/03; your decision: option 1).** Evidence in section E.
  - *Changes.* `settings/rocketIrecParameters.m`: `MomentumModel=0`, with a comment citing this item and RocketPy #1186/#1196. Documentation only: the `rocketPlantMomentum.m` header (mode 1 = RocketPy ≤ 1.13.0 with the reversed vectors; mode 0 = RocketPy with PR #1196); `settings/mandioca_2024/README.md` (the mode, and the new baseline flight next to the archived mode-1 one); `settings/rocketpy_calisto/README.md` (the upstream fix; Calisto stays in mode 1); the reference numbers in `.claude/agents/flight-sim-analyst.md` and `rocketpy-reference.md`. The model is unchanged (SHA-256 `9e571afd…`). Calisto and every Calisto check keep mode 1.
  - *Nominal IREC flight* (default initialization, StopTime 300 s): mode 0 reaches 3488.425845 m AGL at 26.36 s after ignition, Mach 0.937753, landing 225.04 s after ignition (N 656.2 m, E −6.5 m), 0 warnings, no airbrake commands. The same script with a mode-1 override reproduces the earlier README values exactly (3487.962907 m, Mach 0.937856, 225.02 s).
  - *Baselines rewritten* (`checkNavigationMonteCarlo`, `UpdateBaseline = true`, 10 runs each; model `9e571afd…`, recorded commit `1dc1234`, uncommitted change): stressed + calibrated 26 PASS, 0 FAIL, 30 INFO; stressed + `'simulated'` 13 PASS, 0 FAIL, 15 INFO. All C1, L1 and G1 rows pass. The new stressed and calibrated baselines equal the study's mode-0 campaign on all 240 per-run values each (worst difference 0). Largest mean changes, old → new, in units of the R1 tolerance: calibrated attitude at burnout 0.687 → 0.651° (1.50), attitude at apogee 0.616 → 0.630° (0.63); stressed attitude at apogee 3.19 → 3.24° (0.63), boost velocity NEES/3 0.416 → 0.422 (0.33); stressed `'simulated'` attitude at burnout 0.455 → 0.431° (1.26), attitude at apogee 0.621 → 0.629° (0.35). Every other mean moves by at most 0.33 of the tolerance.
  - *Verification against the new baselines* (`checkNavigationMonteCarlo`, default options and `'simulated'`): stressed + calibrated 28 PASS, 0 FAIL, 28 INFO; stressed + `'simulated'` 14 PASS, 0 FAIL, 14 INFO; R1 worst deviation 0 against all three. Not rerun: `checkNavigation` (isolated MEKF code, independent of the plant), `checkSensors` (harness), and the Calisto and plant unit checks, which set their own momentum mode.
  - *Still open:* Calisto moves to mode 0 with regenerated RocketPy references once a RocketPy release carries PR #1196 (section D item 1). Section F's IREC numbers are mode 1 and stay as the record of that review.

### ENV-02 (Medium): tracked `checkRocketCdControl` fails on a stale fixture

- **Where:** `Navigation/tests/checkRocketCdControl.m:207` (`oneDimensionalRocket`).
- **What:** the fixture inherits `IncludeCoriolis=1` from the Calisto preset, which its analytic oracle doesn't account for. A second error is hidden behind the first: it zeroes propellant mass while `GrainInertiaEnabled=1`.
- **Evidence:** a scratch copy with `R.IncludeCoriolis=0` and `R.Motor.Properties.GrainInertiaEnabled=0` passes 8 of 8 cases (errors ≈3e-14).
- **Proposed action:** add those two lines.
- **Verify:** `matlab -wait -batch "addpath('Navigation/tests'); checkRocketCdControl();"`
- **Needs:** authorization to edit the test.
- **Fixed (2026-12-09).** On main `56f2931` the check still failed the same two cases (`analyticCoastAndPoweredTrajectories`, `majorStepCommandAndContinuity`). `oneDimensionalRocket` now sets `R.IncludeCoriolis=0` (the oracles are non-rotating) and `R.Motor.Properties.GrainInertiaEnabled=0` (with the propellant zeroed, `rocketMotorPrepare` asserts `RocketMotor:GrainInitialMass`, because the BATES geometry still implies 8 kg of grain). Result: 8 PASS, 0 FAIL; largest analytic errors 1.8e-13 m (coast position), 2.4e-13 m/s (velocity continuity at the command onset). Only the test changed; no plant code, setting or model.

### ENV-03 (Medium): archived validation evidence is missing

- **Where:** `Navigation/RocketPlant/validation/` (git-ignored; absent). It is cited by both dataset READMEs. `functions/aux_Motor/README.md` is also cited but absent.
- **What:** `checkIrecConfiguration` (local-only) fails because `motor-reference.json` is missing. Historical claims (3487.96 m AGL apogee, etc.) cannot be checked.
- **Proposed action:** regenerate references reproducibly and version or hash them. New files under `Navigation/tests` need `git add -f`.
- **Re-checked (2026-12-09, main `56f2931`).** Nothing tracked changed.
  - *Tracked checks that read the folder:* `checkIrecConfiguration` (`mandioca-static-fire-v1/rocketpy-reference/motor-reference.json`: RocketPy wet and dry mass, CM, inertias about the current and the dry CM, start thrust and mass flow, impulse, for a 3.99 s variant) and `checkRocketAirbrakesCd`, test `nativeOracleInsideAndOutsideDataRange` (`rocketpy-airbrakes-v1/native-cd-oracle.csv`, columns `level`, `mach`, `raw_added_cd`, with Mach queries beyond the table); its other 18 tests pass. `checkRocketMonteCarlo`, `checkRocketAirbrakeSimulation`, `runRocketMonteCarlo`, `runRocketPlant` and the `runRocket*Example` scripts only write below it.
  - *History:* the folder was tracked once (`c4826a6`, `de9bb9c`) and deleted on 2026-10-10 (`41b2eb7`: 29 files, 68 MB: aerodynamics v1/v2, Cd-control, Cd-lookup and weather comparisons with PDFs and traces). It held neither of the two references. `/Navigation/RocketPlant/validation` was git-ignored from `c53eced` and is no longer (removed in `c19c87f`), so a run's outputs there now show as untracked files.
  - *Cited but absent:* `runIrecValidation` (Mandioca README; in no commit), the two `Analysis.md` and `inputs.png` (Mandioca and Calisto READMEs), `rocketpy-reference/ReadMe.md`, `functions/aux_Motor/README.md`, `airbrake-lqr-tuning-canario-v1` and `lqr-model-integration-v1` (`settings/airbrakeLQRSettings.m:15-16`).
  - *No generator* for either reference is in the repository (no tracked Python file). Both can be rebuilt with RocketPy 1.13.0 in `.rp-env` from tracked inputs: `settings/mandioca_2024/` (thrust curve, grain geometry, dry mass and inertia, stations) and `settings/rocketpy_calisto/air_brakes_cd.csv`.
  - *Options (section D item 3):* (1) a tracked `Navigation/tests/references/` folder holding the generator scripts and their small outputs (a few kB, with the RocketPy version and input hashes inside), the two checks pointed there, `RocketPlant/validation/` git-ignored again as an output-only folder, and the README links to absent files replaced by the command that regenerates them; (2) the same generated files tracked at the paths the checks and READMEs already cite, inside `RocketPlant/validation/` (no code edits; tracked references then share a folder with campaign outputs, which reached 68 MB before); (3) the checks report the missing reference as INFO instead of failing (hides the gap; not recommended).
- **Implemented (2026-12-09; your decision: option 1).**
  - *References.* New tracked folder `Navigation/tests/references/` with a README, two generators run in `.rp-env` (RocketPy 1.13.0, NumPy 2.5.4, SciPy 1.18.1) and their outputs, which record the software versions and the SHA-256 of every input. `generate_irec_motor_reference.py` builds the RocketPy `SolidMotor` and `Rocket` from `settings/mandioca_2024/` and the component values of `rocketIrecParameters.m` and writes `irec-mandioca-motor-reference.json` (variants: 3.99 s burn and the whole 4.301 s record). It reproduces the Mandioca README: impulse 10637.620958 N·s (whole record 10709.936298), wet mass 32.303448836 kg, wet CM −0.152231987 m, thrust before cutoff 330.115333 N, RocketPy's final propellant residue 7.2e-9 kg. `generate_airbrakes_cd_oracle.py` evaluates RocketPy's `AirBrakes.drag_coefficient` (Shepard, natural extrapolation) as `Flight` does, on a 9 × 11 level × Mach grid plus 40 seeded random points, Mach up to 2.0 (the table ends at 1.1): `calisto-airbrakes-cd-oracle.csv`, 139 rows.
  - *Checks repointed:* `checkIrecConfiguration.m` and `checkRocketAirbrakesCd.m` read the new files.
  - *Two stale assertions behind the missing reference*, both test-only: (a) `standardWeatherAndLaunchConditions` read Navigation's `q0` as the truth launch attitude; since NAV-09 it is the zero quaternion (the MEKF aligns from its sensors), so the check now reads `RocketInitialState(7:10)` (nose axis error 2.9e-17); (b) `invalidSourcesAndPhysicalInvariants` expected a dry-CM offset and a tilted thrust direction to be rejected; `rocketPlantValidateConfig` requires O at the dry CM and an axial thrust line only for `MomentumModel=1` (RocketPy's equations), so since ENV-01 put IREC in mode 0 both were accepted; the two cases now set mode 1, and all 11 invalid inputs are rejected. The ENV-01 note "no other tracked check reads the IREC mode" missed (b), which this failure hid.
  - *Results:* `checkIrecConfiguration` 8 PASS, 0 FAIL (largest RocketPy difference 3.6e-15 against the 1e-8 limit; dry 0); `checkRocketAirbrakesCd` 19 PASS, 0 FAIL.
  - *Output folder:* `/Navigation/RocketPlant/validation/` is git-ignored again (it stays the output folder of Monte Carlo campaigns, examples and comparisons).
  - *Documents:* links to absent files replaced in `settings/mandioca_2024/README.md` (the RocketPy reference now points to `tests/references`; `runIrecValidation`, the flight analysis and the input plot are stated as never committed), `settings/rocketpy_calisto/README.md` (the two airbrake comparisons and the Calisto full-flight outputs stated as untracked outputs; the motor equations point to the headers of `rocketMotorPrepare.m` and `rocketMotorSolidGrainInertia.m`) and the comment of `settings/airbrakeLQRSettings.m`. No plant code, setting value or model changed.
  - *Not regenerated:* the full IREC and Calisto flight comparisons and analyses, the airbrake comparisons and the LQR tuning reports (no runner in the repository for the IREC flight; the numbers quoted in the READMEs stay as recorded).

### ENV-04 (Medium): initialization fragility

- **Where:** the model's PostLoadFcn (`addpath('settings/')`, `run sensorSettings.m`); `rocketPlantMain.m` run by InitFcn in the base workspace.
- **What:**
  - Loading from any folder other than `Navigation/` gives path warnings and a failed PostLoadFcn.
  - Leftover base-workspace selectors (`RocketParameterSet`, `RocketScenario`, `RocketMotor*`, `RocketWeather*`, `RocketCdLookupSource`, `RocketIrec*`) silently change the vehicle.
- **Proposed action:** resolve PostLoadFcn paths relative to the model file; pass selectors as `SimulationInput` variables or clear them first.
- **Re-checked (2026-12-09, main `fa3d22c`).**
  - *Paths:* loading the model with the repository root as the current folder gives "Error evaluating 'PostLoadFcn'" and "sensorSettings.m not found", and `Sensor` is not created. The InitFcn is not affected: it runs `rocketPlantMain.m` by a path built from the model file, and `rocketPlantMain` runs `sensorSettings.m` again by its full path.
  - *Selectors:* 24 variables are read with `exist(...,'var')` by `rocketPlantMain.m` and the settings scripts: `RocketParameterSet`, `RocketScenario`, `RocketWeatherSource`, `RocketWeatherForecastDateTimeUTC`, `RocketWeatherForecastCacheMode`, `RocketCdLookupSource`, nine `RocketMotor*` and `RocketPhysicalRailLength`, three `RocketIrec*`, `IrecRocketParameters`, `Rocket`, `SensorErrorProfile`, `SensorScenario`, `NavCalibrationSource`/`File`/`Seed`, `g0`. None is cleared, and the vehicle, scenario, weather, motor and Cd source are never printed (only the sensor profile and calibration lines are). The InitFcn runs in the base workspace, so a leftover selector changes an interactive run silently. `runRocketMonteCarlo` and `checkNavigationMonteCarlo` are not exposed: they run `rocketPlantMain` in their own function workspace, switch the InitFcn off and pass every variable through `SimulationInput`.
  - *Options:* paths: (A1) build them from the model file's location, (A2) remove the PostLoadFcn (the InitFcn does everything; untested at load). Selectors: (B1) print the active configuration on every initialization and warn about non-default values that came from the base workspace, (B2) clear them after use (rejected: the next run silently returns to the defaults), (B3) one configuration struct with defaults (larger; with INT-04).
- **Implemented (2026-12-09; your decision: A1, path fix only).** Model `NavigationRocketPlant.slx`, PostLoadFcn only (scripted edit; the model files differ from `fa3d22c` only in that callback, the ModelVersion counter and the save date; every subsystem and chart file is byte-identical). The callback takes the Navigation folder from `fileparts(fileparts(get_param(bdroot,'FileName')))`; when `settings/sensorSettings.m` exists there it adds `settings` and `settings/environment` by absolute path and runs `sensorSettings.m` by its full path; otherwise (a copy of the model saved elsewhere, as the study harnesses make) it keeps the former current-folder commands. Its helper variable `rocketPlantLoadDir` is cleared on both branches. Load test, clean base workspace each time: current folder = repository root, `Navigation`, `Navigation/RocketPlant`, an unrelated folder, and the repository root with another model current: `Sensor` created, `Navigation/settings` on the path, no warning, nothing left in the base workspace. A copy in a scratch folder loads as before (from `Navigation`: works; from a folder without `settings`: the former "sensorSettings.m not found"). The selectors are unchanged (B1/B3 not chosen); `Navigation.slx` (legacy, NAV-31) keeps its own current-folder callback. Verification: a 25 s simulation started from the repository root with the InitFcn active (default IREC configuration) runs; `checkNavigationMonteCarlo` (default options, 10 runs per profile) 36 PASS, 0 FAIL, 38 INFO, R1 worst deviation 0 for both profiles (bit-identical). Model SHA-256 after the edit: `e77c5d58c53489a16ad916ce808b1707808aed125245de1a9b6c8c8f6f121d4f`.

### ENV-05 (Low): known deviations from RocketPy are undocumented

- **Where:** `settings/mandioca_2024/README.md`.
- **What:**
  1. RocketPy's CM-acceleration term is exactly 0 (`flight.py:2513`), giving up to 0.073 m/s² (0.09%) powered-flight difference. With it removed, the residual is ≤1.6e-4 m/s².
  2. At τ=3.99 s, RocketPy's `motor.thrust` is 330.115 N and the plant's is 0 N; both equations of motion give 0 N.
  3. RocketPy samples ISA pressure at 100 points over 0–80 km (`environment.py:2558`), giving up to 9.43 Pa from exact ISA.
  4. RocketPy's mass integral has ≤8e-5 kg noise.
- **Proposed action:** document these, with the tolerances in section D.
- **Done (2026-12-09).** Items 2 to 4 and the source of item 1 re-measured with the `.rp-env` RocketPy 1.13.0 on the tracked IREC inputs (scratch `env05_check.py`, which builds the rocket with `tests/references/generate_irec_motor_reference.py`): (1) `r_CM_ddot` at `flight.py:2513` is `com_to_cdm_function.differentiate(t, order=2)` of a linearly interpolated function (2674 nodes), so it is exactly 0 (40 of 40 burn samples); the 0.073 m/s² and 1.6e-4 m/s² figures are the review's matched-state measurement; (2) thrust 330.115333 N at 3.99 s, 0 at 3.99 s + 1e-9 s; (3) the spline through 100 samples over 0–80 km (`environment.py:2558`) is up to 9.605 Pa (1.10e-4) from the closed-form ISA over the table's 1200–7400 m MSL (at 1200 m), 36.87 Pa over 0–11 km (near 307 m); the standard table stores these RocketPy values, so the plant replays them; (4) propellant mass up to 8.003e-5 kg from the exact piecewise-linear integral (at 0.46 s), 7.16e-9 kg left at burnout. Written as the section "Known differences from RocketPy 1.13.0" of `settings/mandioca_2024/README.md`, together with the momentum model (ENV-01), the recovery model (ENV-12) and the axial-only rail (ENV-14), each with its size and check tolerance.

### ENV-06 (Low): weather table altitude limit

- **Where:** `settings/rocketpy_calisto/weather_airbrakes_standard.csv` (1200–7400 m MSL); assert at `functions/aux_Rocket/rocketWeatherConditions.m:23`.
- **What:** runs above about 6000 m AGL abort. Monte Carlo margin was not checked.
- **Measured (2026-12-09, main `d3f2fd5`).** Nothing tracked changed; evidence in section E.
  - *Sources and guards:* the IREC standard table (`weather_airbrakes_standard.csv`, RocketPy 1.13.0 standard atmosphere) holds 301 samples from −200 to +6000 m about the 1400 m launch site, 1200–7400 m MSL; Calisto's notebook table spans 1271–7471 m MSL; the forecast source builds its profile up to `Weather.ProfileMaxAltitudeMSL` = 20000 m. The bottom is guarded at initialization: `rocketWeatherLoadNotebook` stops with `RocketWeatherNotebook:SiteMismatch` unless the launch site and elevation equal the table's, so a table cannot be used at a lower site by mistake. Above the top, `rocketWeatherConditions` asserts `RocketWeather:AltitudeOutsideProfile` during the run; `runRocketMonteCarlo` catches that per run and records it as a failed row with the message, so a campaign continues.
  - *Dispersed apogees:* `runRocketMonteCarlo`, default IREC settings and uncertainties, 100 pseudorandom runs (seed 20261014), stopped 35 s after ignition (every run observed its apogee, 25.3–27.1 s after ignition): 100 completed to apogee, 0 failed, 0 warnings. Apogee AGL mean 3467.1 m, standard deviation 88.6 m, minimum 3158.2 m, maximum 3666.3 m (99th percentile 3654.8 m). Highest altitude 5066.3 m MSL against the 7400 m top: 2333.7 m of margin, 64 % of the highest apogee, 28.6 standard deviations above the mean. Calisto (not run): nominal apogee 3305 m AGL, 2766 m below its notebook table's top. Wall time 1230 s (median 10.8 s per run in accelerator mode, first run 116 s).
  - *Reading:* not a risk for either vehicle. A run would abort only for an apogee above 6000 m AGL, i.e. a different motor or vehicle (for example a 30,000 ft competition class), not dispersions of these ones.
  - *Options (section D item 23):* (1) record and close, keeping the loud failure (the Monte Carlo already isolates a failed run); (2) an initialization check that the table reaches a configurable height above the launch site (for example twice the target apogee), so a too-short table is caught before flying; (3) above the table, continue the atmosphere with the ISA lapse from its last sample and count the samples so extrapolated (no change inside the table, bit-identical today); (4) regenerate the standard table with RocketPy over a taller range when a higher-flying vehicle is configured.
- **Closed (2026-12-09; your decision: option 1, record and close).** No code or setting changed; option 4 stays the remedy if a vehicle with an apogee above about 6000 m AGL is configured.

### ENV-07 (High): IREC uses placeholder inputs

- **Where:** `settings/rocketPlantSettings.m:110-123` (site, heading, inclination, roll); `:79-98` (recovery inflation/attachments, `IMUOffset`); `settings/weatherSourceSettings.m:18-24` (Calisto weather file).
- **Recovery convention (2026-12-10):** the main parachute replaces the drogue (your statement); now the default, `Rocket.MainReplacesDrogue = 1` (ENV-12). Inflation times and attachments remain assumptions.
- **Note (2026-12-09):** the IREC preset keeps the Spaceport America site, where the competition ran until 2024; the 2025 edition moved to Midland, Texas (June 9–14, 2025; source in section G, ENV-18). The weather snapshots of ENV-18 are tied to their site, so real days at a new site need the site set here first.
- **Review summary (2026-12-13), proposed addition:** Keep the Spaceport America reference case separate from IREC 2027. ESRA lists Midland, Texas. Confirm the actual launch location and elevation before using site-dependent results. *Checked 2026-12-13:* the ESRA 2027 IREC page gives Midland, Texas, June 14–19, 2027, with the launch-site directions still "TBD"; the 2027 DTEG (revision P1, D&T-6.3.2 and its footnote 9) bases descent-rate calculations on the launch-site elevation and says the site was not known when it was published. The IREC preset still uses the Spaceport America pad (1400 m MSL). priority change Low → High approved 2026-12-13 (decision 35).

### ENV-08 (Low): magnetic field approximation

- **Where:** `Enviroment/Magnetic Field Model/Magnetic Field Model`; `settings/environment/IGRF13.m`.
- **What:**
  - Geodetic latitude is used as geocentric, with r = 6371 km + h and reference radius 6371 km instead of 6371.2 km.
  - Against `igrfmagm` (IGRF-13, 2020.0) at the IREC pad: total intensity +0.25 % (+117 nT), inclination +0.33°, declination +0.065°, direction 0.335°. The 0.58 % written here until 2026-12-08 matches the difference of the vertical component (+239 nT of 41.3 µT), not of the total intensity.
  - Against IGRF-14 at 2026.9: 0.63° direction, about 2% magnitude.
  - The `t` and `alpha_G_0` inputs are unconnected.
- **Comparison with WMM2025 and IGRF-14 (2026-12-08).** Nothing tracked changed; evidence in section E.
  - *Method.* MATLAB R2025b `wrldmagm(h,lat,lon,t,'2025')` and `igrfmagm(h,lat,lon,t,14)`. "Table" is the code of the onboard `Navigation/Magnetic Field Model` block with the `IGRF13.m` coefficients at degree 13 (`checkNavigation` R1 holds it equal to the truth block). Date 2026-12-08 (2026.934); MSL heights used as geodetic heights.
  - *Field at the IREC pad* (32.990254° N, 106.974998° W, 1400 m):

    | Field | X (N) [nT] | Y (E) [nT] | Z (D) [nT] | F [nT] | Declination | Inclination |
    |---|---|---|---|---|---|---|
    | WMM2025 | 23337.8 | 3162.4 | 40586.4 | 46924.5 | 7.717° | 59.875° |
    | IGRF-14 | 23333.4 | 3150.8 | 40576.4 | 46912.9 | 7.690° | 59.875° |
    | Table (IGRF-13 coefficients at 2020.0) | 23352.7 | 3420.7 | 41584.4 | 47815.4 | 8.334° | 60.422° |

  - *Differences*, also at the generic-block pad (31.044839° N, 103.536106° W, 901 m):

    | Pair, site | Direction | F | Declination | Inclination |
    |---|---|---|---|---|
    | WMM2025 − IGRF-14, IREC pad | 0.013° | +11.6 nT (+0.025 %) | +0.027° | −0.0001° |
    | WMM2025 − IGRF-14, generic pad | 0.012° | +15.4 nT (+0.033 %) | +0.019° | +0.006° |
    | Table − IGRF-14, IREC pad | 0.634° | +902.5 nT (+1.92 %) | +0.643° | +0.547° |
    | Table − IGRF-14, generic pad | 0.647° | +925.9 nT (+2.01 %) | +0.630° | +0.559° |
    | Table − WMM2025, IREC pad | 0.628° | +890.9 nT (+1.90 %) | +0.617° | +0.548° |

  - *Height and date.* At pad + 3.5 km (near apogee) every difference is within 0.1 nT and 0.001° of its pad value. Over the WMM2025 interval at the IREC pad, WMM2025 − IGRF-14 grows from 0.008° (2025.0) to 0.022° (2030.0): the two secular-variation forecasts differ mainly in declination (−4.55 vs −4.89 arcmin/yr). Table − IGRF-14: 0.540° / +1.43 % (2025.0), 0.637° / +1.94 % (2027.0), 0.789° / +2.72 % (2030.0), about +0.05° per year (the field changes by −119 nT/yr in F, −4.9 arcmin/yr in declination, −2.0 arcmin/yr in inclination).
  - *Split of the table error at the IREC pad.* The approximations above give 0.335° (same coefficients, against `igrfmagm` IGRF-13 at 2020.0); the field's change since 2020.0 gives 0.360° (`igrfmagm` IGRF-13 at 2020.0 against IGRF-14 at 2026.934). Together 0.634°.
  - *Reading.* The choice between WMM2025 and IGRF-14 is negligible: their heading references differ by 0.027°. The table's error is about 50 times larger. In simulation the truth and onboard blocks share the table, so the MEKF sees none of it; on a real flight the onboard reference would be off by about 0.6°. For T10 the bench field must come from WMM2025 or IGRF-14 at the session date, not from the table: its inclination error (+0.55°) exceeds the 0.5° acceptance check, and its magnitude error (+1.9 %) would scale the fitted soft-iron matrix (`imuMagCalibrate` fixes |B| to `FieldMagnitude`) by ten times the 0.2 % requirement.
- **Options (2026-12-10).** Nothing tracked changed before the decision.
  - *What remains with a correct model.* A model cannot know the local crustal and external fields. The WMM2025 error model gives one-standard-deviation differences between a measurement and the model of X 137 nT, Y 89 nT, Z 141 nT, H 133 nT, F 138 nT, I 0.20°, and D = √(0.26² + (5417/H)²)° with H in nT (NOAA NCEI, "World Magnetic Model: accuracy, limitations and error model", Table 3; read from that page, the 21 MB technical report, doi 10.25923/prbc-s316, could not be opened). At the IREC pad (H ≈ 23,550 nT) that is 0.35° of declination, 0.20° of inclination and 0.3 % of magnitude, about 0.27° of field direction: the table's 0.63° is 2.4 σ.
  - *Options (section D item 31).* (1) record and close; (2) realistic truth only (IGRF-14 at the flight date, geodetic), the flight code unchanged; (3) realistic truth and corrected flight code (the same IGRF-14 code in both blocks) plus a Monte Carlo anomaly from the WMM2025 error model; (4) option 3 without the anomaly.
- **Implemented (2026-12-10; your decision 31: option 3).**
  - *Coefficients.* New `settings/environment/IGRF14.m`, generated by script from the official IAGA V-MOD/NOAA table `igrf14coeffs.txt` (values copied as printed; SHA-256 `8f8d88403028fc4ee92c4f38d97b46e0a87e2cfc496045b43c9e26c1d6b0903c` in the header): DGRF 2020.0, IGRF 2025.0 and the 2025–30 secular variation; `IGRF14(decimalYear)` interpolates linearly from 2020.0 to 2025.0 and extrapolates with the secular variation to 2030.0, the official procedure, and refuses other dates. `IGRF13.m` stays for `main.m` (the flight-data replay model `Navigation.slx`, unchanged).
  - *Field code.* New `functions/aux_math/magneticFieldIgrf.m`: the existing Legendre recursion and field sums, with the geodetic position converted to geocentric radius and latitude, the IGRF reference radius 6371.2 km, and the field rotated from Earth-fixed axes to the geodetic North-East-Down frame. Both charts call it (scripted edit): `Enviroment/Magnetic Field Model` (`truthMagneticField`; its unused `alpha_G_0` input became `anomalyNED` [3x1], fed by a Constant `Magnetic_anomaly` = `Environment.IGRF.AnomalyNED` in place of `Ground_in6`, added to `B_NED`) and `Navigation/Magnetic Field Model` (`onboardMagneticField`). The g, h and order Constants read `Environment.IGRF`. Comparison with `HEAD`: code differs in those two charts only, 632 blocks either way (`Ground_in6` → `Magnetic_anomaly`, the chart port `alpha_G_0` → `anomalyNED`), 5 dialog-parameter differences (the Constant values). Model SHA-256 `998207e05a4584bbab4951f4dd4403311a839d85db2c93387ec07c4f10a5ab02`.
  - *Settings.* New `settings/environment/magneticFieldSettings.m`, run by `rocketPlantMain.m`: `Environment.IGRF.DecimalYear = 2027.45` (about 2027-06-14, the flight date; your confirmation 2026-12-10; IGRF-14 holds 2020.0–2030.0), `order = 13`, the coefficients at that date, `AnomalyNED = zeros(3,1)`. `rocketMonteCarloSettings.m`: `u.MagneticAnomalyNT = [137;89;141]` (on by default; `zeros(3,1)` turns it off). `rocketMonteCarloSample.m` draws one constant North-East-Down anomaly per run after everything else (after the ENV-15 and ENV-13 draws), so every earlier draw is unchanged.
  - *Checks.* New `tests/checkMagneticField.m`, 4 PASS: `magneticFieldIgrf` with `IGRF14` equals the Aerospace Toolbox `igrfmagm` (IGRF-14) within 0.0001 nT at 7 sites (IREC pad and apogee, the generic pad, 70° N, 40° S, the equator at 30 km, 80° S) and 6 dates from 2020.0 to 2030.0, and with `IGRF13.m` it equals `igrfmagm` IGRF-13 at 2020.0 (so the old 0.335° came from the geometry, now fixed); continuous at 2025.0; dates outside 2020.0–2030.0 refused; the settings load IGRF-14 at their date. `checkRocketDispersionOptions` 8 PASS (new `magneticAnomaly`: 120 draws give spreads within 25 % of σ, the draw reaches `Environment.IGRF.AnomalyNED`, nominal zero, zero σ changes no other draw). `checkNavigation` 69 PASS, 0 FAIL, 13 INFO (R1: onboard and truth reference directions identical with no anomaly); `checkSensors` 79/0/7; `checkFlightPhase` 28/0/2; `checkRocketAirbrakeSimulation` passes; `checkRocketMonteCarlo` stops at its INT-07 golden apogee, as before.
  - *Monte Carlo baselines.* `checkNavigationMonteCarlo` with `UpdateBaseline` (10 runs per profile): 34 PASS, 0 FAIL, 40 INFO and 17 PASS, 0 FAIL, 20 INFO; rerun against the new baselines 36/0/38 and 18/0/19, R1 0 for all three. Against the ENV-09 baselines the attitude metrics grow, driven by the anomaly the onboard reference does not know: `calibrated` pad-end attitude error 0.81° → 0.95° (|delta|/tolerance 5.2), burnout 0.82° → 0.88°, apogee 0.90° → 0.95°, attitude NEES in boost 0.14 → 0.18 (limit 2); `stressed` pad-end 3.38° → 3.45°, boost attitude NEES 1.29 → 1.36; simulated calibration boost attitude NEES 0.044 → 0.067. With the anomaly off (a scratch rerun) the new field model alone stays within tolerance of the ENV-09 baselines (worst ratio 0.57 `stressed`, 0.46 `calibrated`; attitude changes ≤ 0.04°).
  - *Assumptions.* The anomaly is constant over a flight (the crustal field varies over kilometres and the external field over hours); MSL heights are used as ellipsoid heights in the field (about 0.02 nT per metre).
- **Status:** fixed (option 3); flight date 2027.45 (your confirmation 2026-12-10). Open: `Navigation.slx` (flight-data replay) keeps IGRF-13 at degree 3.

### ENV-09 (Low): `NEU to LLA` small-area mapping

- **What:** compared with an exact flat-NED→geodetic conversion: up to 1.96 / 3.56 / 5.65 m (N/E/height) at 8.5 km range.
- **Study (2026-12-10).** Nothing tracked changed; evidence in section E.
  - *The formula.* lat = lat₀ + N/(R_M + h₀), lon = lon₀ + E/((R_N + h₀)·cos lat₀), altitude passed through: the WGS-84 radii at the pad's latitude and altitude. It is in the Enviroment block `NEU to LLA` (which feeds only the gravity and magnetic field models), in the receiver model's `gnssNeuToLla.m`, and inverted by the flight code (`gnssLlaToNed.m`, Navigation's `LLA to NED` and `NED to LLA`), so the simulated round trip was exact.
  - *Three approximations,* against the exact tangent-plane → ECEF → WGS-84 conversion: the radii ignore the rocket's height (horizontal error ≈ distance × height / R); the tangent plane rises above the ellipsoid by d²/(2R); east motion drifts north in latitude by E²·tan(lat)/(2R).
  - *Size* (approximation − exact; north / east / height):

    | Position | Plant formula | RocketPy 1.13.0 |
    |---|---|---|
    | IREC apogee, no wind (575 m N, 3484 m up) | 0.32 / 0.00 / −0.03 m | −1.14 / −0.02 m (no height) |
    | IREC apogee, 10 m/s crosswind (561 m N, 681 m W) | 0.32 / −0.32 / −0.06 m | −1.12 / −1.86 m |
    | IREC landing, no wind | 0.00 / 0.00 / −0.03 m | −1.66 / −0.01 m |
    | 2 km downrange, on the ground | 0.20 / 0.00 / −0.31 m | 0.00 / +4.41 m |
    | 6 km N, 6 km E, on the ground (8.5 km out) | 1.86 / −3.66 / −5.65 m | — |

    RocketPy flies a flat frame too and converts with a spherical inverted haversine of the drift distance and bearing, on one radius (its Earth radius at the pad latitude, 6371.8 km) and without height (`flight.py:3916`, `tools.py:395`): its latitude and longitude are less accurate than the plant's formula.
  - *Effects.* Gravity moves by about 1e-7 m/s² and the magnetic field by a few nT per km: negligible. In simulation Navigation saw none of it (exact round trip). On a real flight the receiver is exact and the flight code is not: the estimator would see the table's errors, about 0.3 m at apogee, below the GNSS noise (CEP50 1.5 m). The plant's flat-Earth dynamics (gravity along the pad vertical; the real vertical tilts by distance/R) move the apogee by an estimated 0.1 m (not simulated), a floor for any conversion.
  - *Options (section D item 30).* (1) record and close; (2) the exact conversion everywhere, flight code included; (3) the rocket's height in the radii, everywhere; (4) the exact conversion on the truth side only (Enviroment block and receiver model), the flight code unchanged, so the simulation shows the flight code's real error.
- **Implemented (2026-12-10; your decision 30: option 4).** New `functions/aux_math/neuToLlaExact.m`: the tangent-plane point in ECEF from the reference point and its north, east and ellipsoid-normal axes, back to geodetic by five fixed-point passes on latitude (height from the well-conditioned p·cos φ + z·sin φ − a·√(1 − e²sin²φ)); the altitude keeps the reference datum and equals the input along the pad vertical. `gnssNeuToLla.m` (the receiver model's call, `Sensors/GNSS/GNSS Receiver`) now returns it in degrees; the Enviroment chart `NEU to LLA` calls it (scripted edit; only that chart's code differs from `HEAD`: 632 blocks either way, 0 dialog-parameter differences; model SHA-256 `86ed1be20312a4adb56b12851645e46752038303494aaf0ad75f3b7aa84c1dd9`). Unchanged: `gnssLlaToNed.m` (comment updated) and Navigation's `LLA to NED` and `NED to LLA`.
  - *Checks.* Against the Aerospace Toolbox `ecef2lla` at eight points (pad to 30 km up, 8.5 km out): latitude and longitude within 1.4e-14°, height within 2.8e-9 m; the ECEF round trip within 2.6e-9 m; exact along the pad vertical. `checkSensors` G10 now tests the receiver conversion (ECEF of the fix against the tangent-plane point at four points, < 1e-6 m: 2.6e-9 m) and new G13 the flight code's small-area error 581 m out and 2500 m up (0.215 m, < 0.5 m); `checkSensors` 79 PASS, 0 FAIL, 7 INFO. `checkNavigation` C4 builds its fix with the onboard forward conversion (it tests the geoid term only); `checkNavigation` 69 PASS, 0 FAIL, 13 INFO. `checkFlightPhase` 28 PASS, 0 FAIL, 2 INFO; `checkRocketAirbrakeSimulation` passes.
  - *Monte Carlo baselines.* `checkNavigationMonteCarlo` with `UpdateBaseline` (10 runs per profile, default seed): 34 PASS, 0 FAIL, 40 INFO and 17 PASS, 0 FAIL, 20 INFO. Against the ENV-10 baselines of the same day 18 of 29 metrics change. The apogee altitude error grows by 0.025 m in all three (`stressed` 0.699 → 0.724 m, |delta|/tolerance 1.03, just outside the check's tolerance; `calibrated` 0.98; simulated calibration 0.97): the exact fix reports the apogee 0.026 m higher than the flat frame (the curvature term above), and the flight code passes it through. The coast horizontal NEES falls by 0.011–0.013 and the coast position RMS by about 0.01 m. Rerun against the new baselines: 36 PASS, 0 FAIL, 38 INFO and 18 PASS, 0 FAIL, 19 INFO, R1 0 for all three (bit-identical).
- **Status:** fixed on the truth side; the flight code keeps its small-area conversion (option 2 not chosen).
- **Note:** the GNSS conversions (`gnssNeuToLla` / `gnssLlaToNed`) use the same formula and round-trip to 4e-10 m (Sensors check G10), so truth and GNSS are mutually consistent. This only matters for absolute geodesy.

### ENV-10 (Low): rail exit not localized

- **Where:** `functions/aux_Rocket/rocketPlantStep.m:52` and the `Rocket_step` block.
- **What:** up to about 0.05 m of extra rail travel; the constraint releases up to 2 ms late.
- **Study (2026-12-10).** The study changed nothing tracked; evidence in section E.
  - *How RocketPy does it.* After every accepted LSODA step, RocketPy 1.13.0 compares the distance from the launch point with `effective_1rl`, the rail length minus the nozzle-to-upper-button distance (`flight.py:1035-1041`, `1716-1730`; the plant uses the same definition, `rocketIrecParameters.m:140`). On a crossing it fits a cubic Hermite to |r|² − L² from its values and slopes 2 r·v at both ends of the step and takes the Cardano root inside the step (`flight.py:1076-1099`, `tools.py:122,156`; the cubic coefficient gets `+1e-5`, marked "TODO: why??", which moves the root by about 1e-12 s at millisecond steps). It interpolates the state there with the solver's dense output (`flight.py:1112`) and starts the free-flight phase at that time (`flight.py:1119-1124`). The rail phase `udot_rail1` (`flight.py:1800`) is the plant's `MomentumModel` 1 rail equation; it holds the rocket inside the derivative while thrust does not exceed the axial weight, so RocketPy has no liftoff event. Its 3-DOF rail phase `udot_rail2` (`flight.py:1881`) is "Still not implemented": RocketPy has no tip-off either (ENV-14).
  - *The plant before the fix.* The rail constraint was tested at the end of each 2 ms RK4 substep, and the release took the projected end state, past the rail end.
  - *Method.* File-level flights (`rocketPlantStep` in a loop, g = 9.80665 m/s², ignition to apogee + 0.2 s) of IREC (momentum mode 0) and Calisto (mode 1), standard atmosphere, crosswind 0, 5 and 10 m/s perpendicular to the launch heading. The rail was lengthened by k/6 of one substep of travel (k = 0…5) to move the exit through the substep. Each case was flown with the repository release and with a prototype that splits the substep at the exit; references at a 0.5 ms (and 0.1 ms) substep. 78 flights.
  - *Results* (repository release minus split; worst over the six exit positions):

    | Crosswind | Exit delay | Exit speed | Past the rail end | Apogee, IREC / Calisto | Apogee position, IREC / Calisto | Burnout tilt, IREC / Calisto |
    |---|---|---|---|---|---|---|
    | 0 | 1.9 ms | +0.19 m/s | 49 mm | +0.017 / +0.020 m | 0.15 / 0.18 m | 0.002° / 0.002° |
    | 5 m/s | 1.9 ms | +0.19 m/s | 48 mm | +0.079 / +0.105 m | 0.71 / 0.85 m | 0.006° / 0.008° |
    | 10 m/s | 1.8 ms | +0.18 m/s | 48 mm | +0.26 / +0.36 m | 1.35 / 1.63 m | 0.013° / 0.017° |

    The late release is a bias: the exit is always late (1.0 ms on average), the rocket leaves faster and turns less into the wind, so the apogee is higher and closer to the pad (mean +0.14 m IREC and +0.20 m Calisto at 10 m/s). The angle of attack after the exit changes by at most 0.004°. At 2 ms the split equals the 0.5 ms reference within 0.005 ms and 0.0001 m/s at the exit; its apogee residual against the reference (0.04 m IREC, 0.006 m Calisto) is the integration error of the rest of the flight. The IREC Monte Carlo spreads (apogee 87 m, drift 90 m) are about 250 times the worst case.
  - *Against RocketPy* (IREC in mode 1, standard atmosphere at 1400 m, g = 9.80665 m/s², rail phase only; rocket and motor from `tests/references/generate_irec_motor_reference.py`, no surfaces or buttons, so `effective_1rl` = 4.1783 m = `Rocket.RailLength`). RocketPy at rtol 1e-9: exit 0.891275 s, 24.4700 m/s; thrust exceeds the axial weight at 0.32525 s.

    | Plant | Exit time − RocketPy | Exit speed − RocketPy | Past the rail end |
    |---|---|---|---|
    | Repository release, 2 ms substep | +0.725 ms | +0.066 m/s | 13.2 mm |
    | Repository release, 0.1 ms | +0.225 ms | +0.018 m/s | 1.0 mm |
    | Split, 2 ms and 0.1 ms | +0.185 ms | +0.014 m/s | 0 |

    The remaining 0.185 ms is the same at both substeps: it comes from the rail equation's inputs, not from the exit (not investigated). RocketPy's own tolerance moves its exit by 0.04 ms (rtol 1e-6: 0.891317 s). The plant's liftoff latch, tested at the start of each substep (0.326 s at 2 ms, 0.3253 s at 0.1 ms), changes nothing measurable: the split gives the same exit at both substeps, because thrust barely exceeds weight while the latch waits.
  - *Options (section D item 29).* (1) record and close; (2) the split as a setting, off by default (bit-identical); (3) the split always, baselines rewritten.
- **Implemented (2026-12-10; your decision 29: option 3).** `rocketPlantStep.m:48-82`: when a substep ends past `RailLength`, `railExitFraction` finds the exit on the cubic Hermite of the along-rail distance from both ends of the substep (bisection, 60 halvings); `rk4Step` flies the constrained part to it; the state is released there (on the rail line, rail attitude, zero rates, phase 2) and the rest of the substep is flown free. The output grid is unchanged, and no apogee, deployment or ground event is tested in that substep. The `Rocket_step` block calls the file (ENV-11), so the model changed with no edit (model SHA-256 unchanged). Cost: one extra substep of derivatives per flight.
  - *Checks.* The repository code equals the prototype bit for bit (whole flights to apogee, IREC and Calisto, crosswind 0 and 10 m/s: difference 0). New `checkRocketPlant` test `railExit`: constant thrust and mass, no aerodynamics, inclination 85°, heading 30°, 5 m/s on the rail, a 1 m rail end crossed at 0.567 of a substep; the motion is quadratic on and off the rail, so RK4 and the exit search reproduce the closed form: error 2.5e-15 m and 2.4e-14 m/s (tolerance 1e-9). The previous release misses it by 2.6e-5 m and 7.4e-4 m/s and fails; the other nine tests pass with either file. `checkRocketPlant` 10 of 10 (285 s). Also pass: `checkRocketCdLookup`, `checkRocketWeather`, `checkRocketDispersionOptions`, `checkRocketWeatherSnapshots`, `checkIrecConfiguration`, `checkRocketAirbrakesCd`; `checkNavigation` 69 PASS, 0 FAIL, 13 INFO; `checkFlightPhase` 28 PASS, 0 FAIL, 2 INFO; `checkSensors` 78 PASS, 0 FAIL, 7 INFO; `checkRocketAirbrakeSimulation` passes (188 s). `checkRocketMonteCarlo` stops at its golden Calisto apogee (`RocketMC:NominalEquivalence`, line 52), the known INT-07 failure. `checkRocketCdControl` failed its `parachuteIndependence` test, as it had since `c1858df` (stale fixture, fixed the same day; see ENV-12).
  - *Monte Carlo baselines.* `checkNavigationMonteCarlo` with `UpdateBaseline` (10 runs per profile, default seed): `stressed` and `calibrated` 34 PASS, 0 FAIL, 40 INFO (400 s); `stressed` with simulated calibration 17 PASS, 0 FAIL, 20 INFO (150 s). Against the previous baselines (`54d04fe`) the worst |delta|/tolerance would have been 0.37 (`stressed`), 0.066 (`calibrated`) and 0.29 (simulated calibration), within the check's tolerance: 19 of 29 metrics change; the largest are the `stressed` apogee attitude error, +0.028° (3.329° → 3.357°), and the burnout attitude error, −0.011°; the apogee altitude error changes by under 1 mm. Rerun against the new baselines: 36 PASS, 0 FAIL, 38 INFO and 18 PASS, 0 FAIL, 19 INFO, R1 0 for all three (bit-identical).
- **Status:** fixed.

### ENV-11 (Low): duplicated code, dead and commented-out blocks

- **Duplicated code:** `Rocket_step` and `Rocket_force_truth` duplicate `rocketPlantStep.m` and `rocketPlantForces.m`. They match today (0 difference at 10 states; 4.4e-10 over a 60 s re-step).
- **Dead blocks:** `Gravity Model/MATLAB Function` (spherical gravity, Scope only) and the magnetic `order` constant.
- **Commented-out blocks** (found after the gate; my earlier search excluded commented blocks by default):
  - `Enviroment/From Workspace` (on)
  - `Enviroment/Magnetic Field Model/MATLAB Function1` (on)
  - `Enviroment/System` (on), with `Gain` (through), `Integrator2` (on) and `MATLAB Function1` (on) inside it
  - They do not execute.
- **Diagnostics:** `UnconnectedInputMsg=none`.
- **Proposed action:** call the file functions from the blocks; remove legacy and commented content; set unconnected-input diagnostics to warning.
- **Re-checked (2026-12-09, main `e5d6eda`).** Read-only inspection of the model: the five commented blocks above (`From Workspace`; `Magnetic Field Model/MATLAB Function1`, a 168-line older field function; `System` with `Integrator2` and `MATLAB Function1`, a 398-line legacy RocketPy equations-of-motion block, plus three ISA converters and an RRC3 altimeter conversion) and the commented-through `System/Gain`; the dead `Gravity Model/MATLAB Function` (inverse-square gravity feeding only a comparison `Scope` with the WGS-84 block) and the unconnected `Magnetic Field Model/order` constant. Unconnected: magnetic inputs 5 and 6 (`t`, `alpha_G_0`: in the function signature only, never used; the field is evaluated in Earth-fixed axes, so no Earth-rotation angle is needed), the root-level `Flight Phase` output 1 (`phase`, logged inside the block), and a stray wire with neither source nor destination in `Magnetic Field Model`. `UnconnectedInputMsg`, `UnconnectedOutputMsg` and `UnconnectedLineMsg` were `none`. `Rocket_step` is `rocketPlantStep.m` plus a private copy of `rocketPlantDerivative.m`, and `Rocket_force_truth` is `rocketPlantForces.m`; the only difference is the Cd-override enable, fixed at true in the blocks. No tracked check compares them, so the plant checks tested the files, not the code that flies.
- **Implemented (2026-12-09; your decision: build as recommended).** Scripted edit of `NavigationRocketPlant.slx`, saved after asserting that no port or wire is left unconnected:
  - (a, b) deleted the commented blocks, the dead gravity block with its comparison `Scope`, the `order` constant and the stray wire (155 blocks with their contents);
  - (c) `Ground_in5` and `Ground_in6` drive the unused magnetic inputs (the block code is unchanged, so `checkNavigation` R1, onboard against truth code, still holds);
  - (d) `Flight_phase_terminator` on `Flight Phase` output 1;
  - (e) the three connection diagnostics set to `warning`;
  - (f) `Rocket_step` keeps its header and calls `rocketPlantStep(x,t,g,Rocket,Weather,gustNED,cdCommand,true)`; `Rocket_force_truth` calls `rocketPlantForces(x,t,g,BNED,Rocket,Weather,gustNED,cdCommand,true)`; block ports, data sizes and tunability unchanged.
  - *Comparison with `e5d6eda`:* chart code differs only in those two blocks; 155 blocks removed, 3 added (`Ground_in5`, `Ground_in6`, `Flight_phase_terminator`); every live input keeps its source except the two grounded magnetic inputs; 0 dialog-parameter differences; callbacks unchanged.
  - *Checks:* a 25 s simulation with the InitFcn: 0 warnings (none about connections); `checkNavigation` 69 PASS, 0 FAIL, 13 INFO; `checkFlightPhase` 28 PASS, 0 FAIL, 2 INFO; `checkNavigationMonteCarlo` 36 PASS, 0 FAIL, 38 INFO, R1 worst deviation 0 for both profiles: the flights are bit-identical. The `.m` files are unchanged (`checkRocketPlant` passed on them earlier the same day). Model SHA-256 after this stage: `ae9f3a55f944d07fdb3920d6ece8c0e6a7ac85b53f4b61e0b3e76c60874ec63c` (ENV-24 followed; see there for the final hash).
  - *Not done:* other duplicated helpers (e.g. `NEU to LLA` and the GNSS conversions, ENV-09) were not in this item. The deleted content stays in git history (`e5d6eda` and earlier).

### ENV-12 (Low): descent and recovery unverified

- **What:** the recovery model differs from RocketPy (documented). Descent, recovery and landing were not exercised. Treat in INT-01.
- **Study (2026-12-09).** Nothing tracked changed; evidence in section E.
  - *Method.* Whole flights to ignition + 420 s through the model with run-time overrides only: IREC and Calisto (RocketPy airbrake table, `RocketCdLookupSource='scenario'`), the nominal flight plus 5 Monte Carlo draws, `stressed` and `calibrated` sensors, 24 flights. Reference: RocketPy 1.13.0's own `Flight.u_dot_parachute` (`flight.py:2710`), integrated with SciPy LSODA from the plant's state at drogue deployment, with RocketPy's `Environment` gravity and Earth rotation at the site and the plant's logged density and wind. Three variants: as RocketPy (the main replaces the drogue's CdS, `flight.py:743`; instant inflation; added mass from the default porosity), additive canopies, and additive without added mass. The mass under the canopies is the airframe plus the motor's dry mass (RocketPy's `rocket.dry_mass`; Calisto 16.24 kg, not `Rocket.DryMass` 14.43 kg). The reference reproduces section F's full RocketPy flight: IREC calm landing 222.33 s against 222.16 s after ignition.
  - *Steady descent.* The plant's rates equal the analytic terminal velocity √(2mg/(ρ·CdS)) (IREC drogue 19.56 m/s and main 7.55 m/s; Calisto 18.01 and 5.20 m/s; additive canopies) and the RocketPy-equation rates at matched heights within 0.15 % (IREC at 3000 / 1000 / 100 m AGL: 22.282 / 20.088 / 7.577 m/s against 22.251 / 20.072 / 7.571 m/s, additive).
  - *Differences, calm air* (times after ignition):

    | Quantity | IREC | Calisto |
    |---|---|---|
    | Main descent rate: plant (additive) / RocketPy (main replaces drogue) | 7.55 / 8.20 m/s (+8.7 %) | 5.20 / 5.45 m/s (+4.8 %) |
    | Landing: plant / additive point mass / RocketPy | 225.04 / 226.53 / 222.33 s | 285.86 / 287.79 / 281.02 s |
    | Main trigger: plant / point mass | 173.15 / 173.43 s | 140.75 / 141.02 s |

    The canopy convention accounts for 4.2 s (IREC) and 6.8 s (Calisto). Finite inflation (drogue 0.8 s, main 2 s) makes the plant land 1.5–1.9 s before the instant-inflation point mass; added mass, 0.1 s. Landing points agree within 5 m in calm air.
  - *Wind.* In the dispersed draws the plant lands 0–13 s earlier than the point mass and 5–42 m from it. The cause is the vertical wind of the Monte Carlo weather (ENV-26): air-relative rates equal the point mass's (IREC draw 2: 8.21 m/s over the ground = 7.77 m/s through the air + a 0.43 m/s downdraft; point mass 7.78 m/s), and the mean vertical canopy force is 0.998 mg.
  - *Other observations (no action).* In calm air the canopies hang the body exactly nose-up (tilt 0.01°); in wind the tilt is 4–11° on average with 2–6° of swing. The ascent roll survives under the canopies (IREC 43–66 °/s, Calisto 100–146 °/s): the body aerodynamics, roll damping included, fade out as a canopy inflates, and no line or swivel torque is modeled. Opening loads are gentle: peak specific force 1.1–1.7 g at the drogue and 1.9–2.4 g at the main, below typical opening shocks (ENV-22); the drogue's opening turns the body at up to 330–414 °/s. No accelerometer sample clips during descent.
- **Implemented (2026-12-10; you stated that the main parachute replaces the drogue).** `Rocket.MainReplacesDrogue` in `settings/rocketPlantSettings.m`, 1 by default for every preset; 0 restores the additive canopies. In `rocketPlantLoads.m` the drogue's CdS is scaled by (1 − the main's inflation fraction): the force stays continuous and the main has replaced the drogue once inflated; the body-aero fade keeps the drogue's own inflation state. Validation in `rocketPlantValidateConfig.m`; `checkRocketPlant` `finiteDeployment` asserts the fade (1 → 0.84 → 0.5 → 0.16 → 0 of the drogue's CdS across the main's inflation) or, with 0, an unchanged drogue.
  - *Effect.* Flights are bit-identical until the main deploys (6 IREC flights compared). New calm-air descent: IREC main rate 8.216 m/s (analytic 8.221, RocketPy 8.20), landing 220.96 s after ignition (was 225.04 s) at 656.2 m N, 6.4 m W; Calisto 5.460 m/s, landing 279.16 s (was 285.86 s). Against the RocketPy-equation reference the plant now lands 1.37 s (IREC) and 1.86 s (Calisto) earlier, the finite-inflation effect alone; IREC main opening peak 1.79–1.96 g. The Navigation Monte Carlo baselines end 30 s after ignition and do not change. Documents: `settings/mandioca_2024/README.md` (recovery paragraph, baseline landing, the recovery row of the RocketPy differences) and `.claude/agents/flight-sim-analyst.md`.
- **Found 2026-12-10 (ENV-10 checks): stale test fixture.** `checkRocketCdControl` has failed its `parachuteIndependence` test since `c1858df`: the test expects a drogue CdS above 0 with the main fully inflated, which `MainReplacesDrogue = 1` makes 0 by design. It passes at `75c6f48`, and on the current code with `MainReplacesDrogue = 0` (8 of 8). **Fixed 2026-12-10 (your request), test-only:** the test now runs both conventions and expects the drogue CdS to be 0 with the main inflated when the main replaces the drogue, above 0 with additive canopies, and the canopy CdS and descent loads unchanged by the body-Cd command in both; 8 of 8.
- **Status:** verified; the remaining differences from RocketPy are documented. Open elsewhere: opening loads (ENV-22), deployment from onboard logic (INT-02), the Monte Carlo vertical wind (ENV-26).

### ENV-13 to ENV-16 (Low): optional plant enhancements

These are modeling additions, not defects. None of them changes the RocketPy-matching baseline unless enabled. Since 2026-12-11 (decision 34) ENV-13 (light turbulence) and ENV-15 (0.1° misalignment in the Monte Carlo) are on by default; the RocketPy comparisons switch them off (section A, "Realism defaults switched on").

- **ENV-13, turbulence:** replace or supplement the deterministic gusts (`functions/aux_Rocket/rocketWeatherGust.m`) with stochastic, altitude-dependent turbulence (Dryden or von Kármán, MIL-HDBK-1797 scale lengths and intensities). *Verify:* PSD and variance of the generated wind against the target spectrum.
  - *Review summary (2026-12-13), proposed addition:* Compare simulated turbulence statistics with reference spectra and observations. Document the limitations of a frozen field indexed by altitude. priority change Low → Medium approved 2026-12-13 (decision 35).
- **ENV-14, rail tip-off:** the rail is currently a single axial constraint on travel (`rocketPlantStep.m:48-82`). Modeling the upper and lower buttons separately would let the rocket pitch about the lower button as the upper one leaves the rail. *Verify:* tip-off rate vs closed-form pivot estimate; RocketPy has no equivalent, so this is a deliberate departure.
- **ENV-15, thrust misalignment:** angular and lateral thrust offsets (RocketPy has `thrust_eccentricity`), dispersed in Monte Carlo. *Verify:* induced moment = offset × thrust; dispersion in landing point and attitude.
- **ENV-16, high-AoA aerodynamics:** pitch-damping (Cmq) terms beyond the implicit local-velocity damping, and nonlinear body lift (∝ α²) for large angles of attack (e.g. after main deployment or in strong wind). *Verify:* against a reference aero code or wind-tunnel data, which are not available today.
- **ENV-15 and ENV-13 study (2026-12-10).** The study changed nothing tracked; evidence in section E.
  - *Starting point.* The plant already supports a tilted `Rocket.ThrustDirection` and a lateral `Rocket.ThrustOffset` (moment `ThrustOffset × F`, the same as RocketPy's `thrust_eccentricity`, `flight.py:1959`); the Monte Carlo disperses neither. Gusts are four sinusoids (0.05–0.47 Hz) in time only: off in the nominal flight, |N(0, [0.6 0.6 0.1])| m/s RMS in the Monte Carlo. The wind enters as a table along height.
  - *Literature.* Le et al. 2021 (International Journal of Aeronautical and Space Sciences, [doi 10.1007/s42405-021-00383-x](https://doi.org/10.1007/s42405-021-00383-x)) disperse the misalignment angle as N(0, 0.1°) toward a uniform azimuth, citing Knauber (most fixed-nozzle solid motors stay below 0.25°), and find the low-speed misalignment dominant and spin (fin cant) effective against it. No published value was found for a lateral thrust-line offset. Dryden turbulence: the MIL-F-8785C forms on the MathWorks page "Dryden Wind Turbulence Model (Continuous)" (h in ft: below 1000 ft L_w = h, L_u = L_v = h/(0.177+0.000823h)^1.2, σ_w = 0.1·W20, σ_u = σ_v = σ_w/(0.177+0.000823h)^0.4; above 2000 ft L = 1750 ft; typical W20 15 / 30 / 45 kt for light / moderate / severe). Above 2000 ft the specification's intensity table is only an image there; σ = 0.1·W20 is kept (an assumption).
  - *Method.* Paired cases on the same draws: IREC and Calisto (mode-5 airbrake, RocketPy table; every case in momentum mode 0, since mode 1 requires an axial thrust line), the nominal flight plus 9 Monte Carlo draws, calibrated sensors, to ignition + 32 s (just after apogee); 160 flights. Cases: as drawn; a misalignment of 0.1°, 0.25° and 0.5°, and a 1 mm offset, toward a random azimuth per draw; sinusoid gusts off; a frozen Dryden field along height (light, moderate) instead of the sinusoids, added to the wind table.
  - *Thrust misalignment, IREC* (change against the same draw; standard deviation over 10 draws):

    | Case | Burnout tilt | Drift at apogee | Apogee | Navigation coast attitude RMS |
    |---|---|---|---|---|
    | 0.1° | 1.95° | 189 m | 20 m | 0.04° |
    | 0.25° | 4.6° | 441 m | 50 m | 0.09° |
    | 0.5° | 5.8° (mean +4.8°) | 524 m (mean +461 m) | 100 m (mean −99 m) | 0.18° (mean +0.08°) |
    | 1 mm offset | 1.2° | 113 m | 12 m | 0.02° |

    The burnout tilt grows by about 18° per degree of misalignment (nominal draw: 1.7° / 4.6° / 9.6° for 0.1° / 0.25° / 0.5°): the moment acts from the 25 m/s rail exit, before the aerodynamic restoring moment and the fin-cant spin grow. The whole current Monte Carlo has a drift spread of 90 m and an apogee spread of 87 m. Calisto: the mode-5 airbrake absorbs the apogee change up to 0.25° (apogee-error spread 2–3 m, as without misalignment); at 0.5° two draws end 104 m and 31 m low (burnout tilt 21° and 16°: the target is out of reach). Drift spread 96 m at 0.1°, 190 m at 0.25°.
  - *Turbulence, IREC* (change against the same draw with the gusts off; standard deviation over 10 draws):

    | Case | Horizontal wind fluctuation in boost | Max AoA, rail exit + 2 s | Apogee | Drift |
    |---|---|---|---|---|
    | Sinusoid gusts (as drawn) | 0.30 m/s | +0.0° | 1.1 m | 4.9 m |
    | Dryden light (W20 15 kt) | 0.86 m/s | +2.2° (σ 3.4°, max +8.6°) | 6.3 m | 40 m |
    | Dryden moderate (30 kt) | 1.69 m/s | +5.5° (σ 5.8°, max +17.6°) | 11.9 m | 82 m |

    Calisto alike, with the apogee absorbed by the airbrake. Navigation changes by at most 0.04 m at apogee and 0.1° of coast attitude. The prototype added 1671 rows to the wind table, which `rocketPlantInterpolate` searches linearly: runs took three times as long.
  - *Options (section D items 27 and 28).* ENV-15: (1) record only; (2) Monte Carlo dispersion settings, 0 by default, drawn last; (3) the same on by default at σ = 0.1°, baselines rewritten. ENV-13: (1) record only; (2) a Dryden option, off by default, with a direct-index lookup and a seed per draw; (3) Dryden light in place of the Monte Carlo sinusoid gusts, baselines rewritten.
- **Implemented (2026-12-10; your decisions 27 and 28: option 2 for both).**
  - *ENV-13.* `functions/aux_Rocket/rocketWeatherTurbulence.m` builds the frozen Dryden field along height into `Weather.TurbulenceNED`: `Weather.TurbulenceW20` [m/s] (0 = off), `TurbulenceSeed` (a private Threefry stream), a uniform grid of `TurbulenceStepM` (0.5 m) up to `TurbulenceTopAGL` (8000 m); u along the mean wind at 20 ft, v to its right, w down; shaping filters discretized exactly per grid step. `rocketWeatherTurbulenceAt.m` looks it up by direct index, and `rocketWeatherWind.m` adds it when W20 > 0. `settings/weatherSettings.m` holds the fields (W20 = 0); `rocketPlantMain.m` builds the field after loading the weather source; `rocketWeatherValidateConfig.m` checks them. Monte Carlo: `options.TurbulenceW20` in `rocketMonteCarloSettings.m` ([] keeps the nominal value), applied by `runRocketMonteCarlo.m`; `rocketMonteCarloSample.m` gives each draw its own seed, drawn last and only when W20 > 0.
  - *ENV-15.* `u.ThrustMisalignmentRad` and `u.ThrustOffsetM` in `rocketMonteCarloSettings.m`, 0 by default. `rocketMonteCarloSample.m` draws a signed angle (and offset) with that standard deviation toward a uniform azimuth in [0, π) about the nominal thrust axis, as in Le et al. 2021, after every other draw and only when enabled; with `MomentumModel` 1 it stops with `RocketMC:MisalignmentMode`. The plant needed no change.
  - *Checks.* New `tests/checkRocketDispersionOptions.m`, 7 PASS: with W20 = 0 the wind equals the previous code at 687 heights (difference 0); scale lengths and intensities equal the formulas above (relative error 0); a 373-scale-length field has σ 0.81 / 0.78 / 0.73 m/s against 0.77 m/s and a correlation at one scale length of 0.369 / 0.175 / 0.176 against 0.368 / 0.184 / 0.184; one seed reproduces its field and u follows the mean wind; the lookup equals linear interpolation (9e-16 m/s); enabling both options leaves every other draw of the sampler unchanged; tilt and offset equal their draws (1.7e-18 rad, 4e-19 m), and mode 1 is refused. `checkRocketWeather`, `checkRocketWeatherForecast`, `checkRocketWeatherSnapshots`, `checkRocketPlant` and `checkIrecConfiguration` pass; `checkNavigation` 69 PASS, 0 FAIL, 13 INFO; `checkNavigationMonteCarlo` 36 PASS, 0 FAIL, 38 INFO, R1 1.2642e-11 / 1.8022e-11 (unchanged).
  - *Option on, through the repository code* (IREC, 6 draws): light turbulence gives +0.78 m/s of fluctuation in boost and +2.1° of AoA after rail exit (prototype 0.77 m/s, +2.2°), at 9 s per 32 s flight against 6 s without it (the prototype table took 17–18 s); misalignment σ = 0.1° drew 0.21°, 0.03°, −0.06°, −0.02° and 0.05°, giving a 0.8° burnout-tilt and a 92 m drift spread, with every other draw unchanged. Documents: the root `README.md` (three settings rows and the checks table).

---

### ENV-17 (Low): touchdown has no specific-force impulse

- **Where:** ground contact in `functions/aux_Rocket/rocketPlantStep.m:73-81` and the `Rocket_step` block.
- **What:** at ground contact the plant sets velocity to zero within one substep. The accelerometer truth (`f_B`) never sees the corresponding deceleration impulse, so Navigation cannot sense touchdown. The full-flight run shows an ≈8 m/s Down velocity error spike at 275 s and attitude drift afterwards (see NAV-16).
- **Proposed action:** a finite-duration impact model (spring-damper or prescribed deceleration pulse), or exclude the post-landing interval from Navigation metrics.
- **Default 10 g since 2026-12-11 (your decision 34):** the nominal IREC touchdown peaks at 11.0 g at the IMU (section A, "Realism defaults switched on").
- **Study (2026-12-09).** The flights of ENV-12; evidence in section E.
  - *At the IMU.* In all 24 flights the specific force is 0.997–1.009 g just before contact and 0.998 g after (largest step 0.038 g). Only the gyro sees touchdown: the roll rate under the main (43–146 °/s) steps to zero.
  - *Navigation after touchdown* (IREC, 6 flights per profile; Calisto alike, scaled by its 5 m/s descent):

    | Quantity | Stressed | Calibrated |
    |---|---|---|
    | Vertical-velocity error at contact | 7.65–8.64 m/s | 7.65–8.57 m/s |
    | Estimated vertical velocity 1 s / 5 s after contact | −3.0 (mean) / within ±0.3 m/s | −3.5 (mean) / within ±0.3 m/s |
    | Altitude overshoot below the ground (peak 0.6–0.8 s after contact) | 2.0–2.9 m | 2.2–3.1 m |
    | Largest attitude error after contact | 4.5–15.6° | 2.0–9.9° |
    | Attitude error 10 s after contact (pre-landing RMS) | 1.8–4.2° (2.1–3.5°) | 0.4–1.2° (0.64–0.79°) |
    | Velocity NEES/3 peak | 178–232 | 225–287 |

    In 8 of the 12 flights the attitude peak comes 3.6–5.2 s after contact. No GNSS, barometer or magnetometer update is rejected (barometer NIS at most 15 against a gate of 25); the flight phase stays DESCENT and the launch detector stays latched. No lasting drift: −0.7 to +0.4 °/min over the 3 minutes after landing (IREC). The spike reported above (from the 2026-11-30 filter) is confirmed; the attitude drift is not.
  - *Prototype impact.* Scratch copies of `rocketPlantLoads.m` and `rocketPlantStep.m`: from contact, a constant deceleration along the velocity until the body stops, with its rotation stopping too, then LANDED. IREC, 6 flights per profile, means (stressed / calibrated):

    | After touchdown | Reset (before) | Crush 10 g | Crush 30 g |
    |---|---|---|---|
    | Peak measured specific force | 1.0 g | 11 g | 25.4 g (1–2 samples clipped at 24 g) |
    | Largest vertical-velocity error within 10 s | 8.1 / 8.1 m/s | 1.2 / 1.1 m/s | 3.7 / 3.7 m/s |
    | Altitude overshoot | 2.4 / 2.6 m | 1.1 / 1.1 m | 1.1 / 1.1 m |
    | Attitude error 5 s after contact | 6.2 / 3.8° | 3.8 / 1.0° | 3.8 / 1.1° |
    | Velocity NEES/3 peak | 202 / 254 | 4 / 7 | 8 / 32 |

    From 10 s after contact the three are identical. Truth is point-sampled at the plant's Ts = 0.02 s with no anti-alias filter (SEN-16): a 10 g stop of 7.5 m/s lasts 0.08 s (4 samples) and is seen almost whole; a 30 g stop lasts 0.026 s (1–2 samples) and loses part of its velocity change to sampling and clipping.
  - *Options (section D item 26):* (1) record only; (2) the crush as a setting, 0 by default (bit-identical); (3) the same, on by default at 10 g; (4) option 2 plus a prescribed tip-over after the stop.
- **Implemented (2026-12-10; your decision 26: option 2).** `Rocket.GroundImpactDecel` [m/s²] in `settings/rocketPlantSettings.m`, 0 by default. In `rocketPlantLoads.m`, while the body is at or below the ground and moving down, the acceleration is −GroundImpactDecel along the velocity and the angular acceleration −ω·GroundImpactDecel/|v|. `rocketPlantStep.m` latches LANDED when the downward velocity reaches zero or the body would stop within the next substep (|v| ≤ GroundImpactDecel·dt), which ends the crush without the RK4 overshoot the prototype showed in its last substep. With 0 the velocity reset is unchanged. The settings comment keeps the pulse at about 0.1 s or longer (about 10 g at Ts = 0.02 s) until SEN-16. New `checkRocketPlant` case `groundImpact` (inert body, 1 ms samples, oblique 7.64 m/s touchdown): the reset misses 7.65 m/s of the velocity change at the IMU; a 10 g crush lasts 0.0780 s (expected 0.0779 s), peaks at 107.777 m/s² (as expected), and its sampled specific force carries the velocity change to within 0.10 m/s; the landed state then holds.
  - *Checks.* `checkRocketPlant` 9 PASS, 0 FAIL; `checkNavigationMonteCarlo` 36 PASS, 0 FAIL, 38 INFO, R1 worst 1.26e-11 (stressed) and 1.80e-11 (calibrated), the round-off recorded at ENV-24. Whole IREC flights (6 draws) with `MainReplacesDrogue = 0` and `GroundImpactDecel = 0` equal the flights before the change in every logged array (worst difference 0); with a 10 g crush they equal the prototype except at the last sample of the crush (draw 0, flown before the latch change, identical throughout). The model file is unchanged: its truth blocks call these `.m` files (ENV-11). `checkRocketAirbrakeSimulation` (it flies to landing) fails with "Cd table must be selected on every sample" (`AirbrakeCheck:ContinuousTable`) both with this change and on the committed tree `75c6f48`: a failure that predates it, not investigated here.

### Addendum (2026-11-30): `ISA Pressure to Altitude2` reallocated to Enviroment

Originally a separate top-level block that was skipped. At your request it is now treated as part of Enviroment and analysed. The Enviroment manual approval (2026-11-29) predates this addendum.

**Scope and interface:**
- `NavigationRocketPlant/ISA Pressure to Altitude2`: MATLAB Function `ISA_pressure_to_altitude(p)`, inherited sample time (runs every 0.02 s).
- Input: `Constant8` = `pressure0` (constant, Ts = inf), set at `rocketPlantMain.m:79` as `ISA_model(0, LLA0(3))`.
- Output: `h` → `Navigation` inport 8 `h0_m`, used by the MEKF's ISA and baro-scale models.
- Formula: h = (T0/L)·(1 − (p/p0)^(R·L/g0)), with T0 = 288.15 K, L = 0.0065 K/m, R = 287.05, g0 = 9.80665, p0 = 101325 Pa. This is the exact inverse of `functions/ISA_model.m`, with the same constants.
- It carries no truth signal; its output is an onboard configuration constant (the surveyed launch altitude).

**Evidence (`isa_block_check.m`, extracted block code, read-only):**

| Check | Result |
|---|---|
| Output for the configured input | h0 = 1400.000000000 m = `LLA0(3)` (difference 1.1e-12 m) |
| Round trip h → `ISA_model` → block, −500 to 15000 m | max error 3.1e-12 m |
| Pad pressure: truth (RocketPy table) / exact geopotential ISA / `ISA_model` | 85596.73 / 85602.00 / 85598.63 Pa |
| Block altitude from truth pad pressure / with +50 Pa barometer bias / from exact ISA | 1400.18 / 1395.41 / 1399.68 m |
| Navigation baro-altitude error from an h0 error (pad-zeroed, s = 1), ±10 m | ∓0.12 / ∓0.35 / ∓0.58 / ∓0.82 m at 500 / 1500 / 2500 / 3500 m AGL |
| Same, ±50 m | ∓0.58 / ∓1.75 / ∓2.91 / ∓4.08 m |
| Invalid inputs | p = 0 → 44331 m; p < 0 → complex result; NaN → NaN; Inf → −Inf; p > p0 → negative (valid below sea level) |

Interpretation: the Navigation baro model is pad-zeroed, so h0 only shapes the profile. Realistic h0 errors (a few metres) cost well under 1 m at apogee, and the baro scale state absorbs more in flight. The previously unverified Navigation input `h0_m` is now verified (exactly 1400 m).

### ENV-24 (Low): round-trip block adds no information

- **Where:** `NavigationRocketPlant/ISA Pressure to Altitude2`, `Constant8`, `rocketPlantMain.m:79`.
- **What:** it converts the surveyed altitude to pressure and back, so its output is always `LLA0(3)`. The "2" suffix suggests a leftover copy; it is also evaluated every 0.02 s for a constant.
- **Proposed action:** feed `LLA0(3)` (or `Airbrake.LaunchAltitudeMSL`) directly to `h0_m`, or make the intent explicit if a pressure-derived pad altitude is wanted, e.g. from the measured pad-average pressure. In that case document that the +50 Pa barometer bias would move h0 by −4.6 m (negligible per the sensitivity table).
- **Verify:** the Navigation outputs are unchanged (h0 identical).
- **Re-checked (2026-12-09, main `e5d6eda`).** Unchanged since the review: `Constant8` (`pressure0`, constant sample time) → the block → `Navigation` input 8 `h0_m`, its only reader; nothing else in the model reads `pressure0`. Inside Navigation, `h0_m` sets the MEKF's ISA reference altitude and its gravity height (`h0_m - p_n(3)`); `NED to LLA` uses `LLA0(3)` directly. Options: (1) a Constant `LLA0(3)` in place of both blocks (the surveyed altitude, as the flight computer would be configured; ENV-25 goes with the block); (2) feed the block the measured pad-average pressure (a new Navigation feature: a +50 Pa bias moves h0 by −4.6 m, under 1 m at apogee); (3) keep the block and add the ENV-25 checks.
- **Implemented (2026-12-09; your decision: option 1).** Scripted edit after the ENV-11 stage: `ISA Pressure to Altitude2` deleted; `Constant8` renamed `Launch altitude h0`, value `LLA0(3)` (sample time still constant), wired to `Navigation` input 8, with a block description citing this item. Comparison with the ENV-11 stage: only that block removed and the constant renamed; no chart code or dialog parameter otherwise changed. `h0_m` is now exactly 1400 m instead of 1400 + 1.1e-12 m. Checks: a 25 s simulation with the InitFcn, 0 warnings; `checkNavigation` 69 PASS, 0 FAIL; `checkFlightPhase` 28 PASS, 0 FAIL; `checkNavigationMonteCarlo` 36 PASS, 0 FAIL, R1 worst deviation 1.26e-11 (stressed) and 1.80e-11 (calibrated) of the tolerance, round-off from the 1.1e-12 m step; baselines not rewritten. `pressure0` is still computed by `rocketPlantMain.m` and `rocketMonteCarloSample.m` and passed by the runners, but no block reads it now. Final model SHA-256 (ENV-11 + ENV-24): `8c7ceff44f63c8191fb595accf83de402d1aaa907eb8875fe2f242ed315d9737` (file 996,935 → 803,527 bytes). Documents updated with ENV-11: the root `README.md` (where `h0_m` comes from; the two truth blocks that call their `.m` files) and the subsystem lists of `.claude/agents/gnc-physics-reviewer.md` and `simulink-model-inspector.md`.

### ENV-25 (Low): no input validation

- **What:** p ≤ 0 or non-finite p gives meaningless, complex or infinite altitudes with no error. The formula is troposphere-only (< 11 km).
- **Impact:** only reachable through misconfiguration, since the input is a constant from initialization.
- **Proposed action:** assert 0 < p and finite p, and document the range. This disappears if ENV-24 removes the block.
- **Closed (2026-12-09):** the block was removed by ENV-24 option 1.

### ENV-26 (Low): height-independent vertical wind in the Monte Carlo

- **Where:** `settings/rocketMonteCarloSettings.m:86-88` (`WindOffsetNED` σ = [2; 2; 0.25] m/s, `WindShearNED` [0.4; 0.4; 0.05] m/s per km, `AdditionalGustRmsNED` [0.6; 0.6; 0.1] m/s); `functions/aux_MonteCarlo/rocketMonteCarloWeather.m`.
- **What (found 2026-12-09 in the ENV-12 study):** every draw carries a constant vertical wind through the whole column. Draw 2 of the tracked campaign has a 0.43 m/s downdraft: the main descent is 5.6 % (IREC) and 8 % (Calisto) faster over the ground than through the air, and Calisto lands 13.4 s before the point mass without vertical wind (1.9 s of it from finite inflation). Near the ground the mean vertical wind tends to zero; RocketPy models none. The effect on the ascent was not measured.
- **Possible actions (none decided):** keep; taper the vertical offset to zero near the ground; or set its σ to 0 and keep the vertical gusts. A change moves the Navigation Monte Carlo baselines.
- **Review summary (2026-12-13), proposed addition:** Document the evidence for vertical-wind variability and quantify how the assumed height correlation affects reported descent statistics.

## B. Sensors issues (subsystem approved; fix phase started 2026-11-30)

Verification for every Sensors fix: tracked check `Navigation/tests/checkSensors.m` (65 PASS, 0 FAIL, 7 INFO after batch A; before it, the same check failed S5, S10, S11, S12, S15, S18, S21). Full-flight effect of batch A (IREC, to 100 s): attitude error at burnout 9.13° → 9.21°, burnout velocity error 5.20 → 5.16 m/s, boost velocity RMS 14.20 → 14.11 m/s, apogee altitude error +3.00 → +3.00 m. Raw-signal changes: accelerometer 1-LSB flips on the axial axis only (mean −0.06 m/s² in the boost), gyro 1-LSB flips, barometer 0.29 Pa RMS (new 1 Pa step).

After batch B: `checkSensors` 78 PASS, 0 FAIL, 7 INFO (about 2 min; adds profile P1–P5, geometry S23–S24 and GNSS dynamics-limit F11–F14 checks). Full-flight effect of batch B is in the SEN-04 and SEN-05 status lines.

### SEN-01 (Medium): IMU nonlinearity term is dimensionally inconsistent

- **Where:** `Sensors/{Gyroscope,Accelerometer,Magnetometer,Barometer}`: `SF2` gain → `Square` → `Add1`. Settings `NLScaleFactor` at `settings/sensorSettings.m:105`, `:162`, `:217`.
- **What:** the block computes `(k·u)²`, which has units of u², so its size depends on the unit system. A "±k of full scale" nonlinearity is `k·FS·(u/FS)² = k·u²/FS`.
- **Evidence (check S5/S6):**
  - Accel at full scale (200 g): model 24.04 m/s², spec 4.90 m/s² (4.9× too large).
  - At about 17 g boost: model ≈0.18 m/s² vs 0.037 m/s² (always positive, on every axis).
  - Gyro at full scale: model 3.0e-4 rad/s, spec 0.0175 rad/s (57× too small).
- **Proposed action:** change the term to `k·u.^2/FS` (or `k·FS·(u/FS).^2`), and document the sign/shape assumption.
- **Tradeoff:** changes the error model (calibration/tuning area), so authorization is needed.
- **Verify:** harness check S5/S6 at full scale and mid-scale.
- **Status: fixed 2026-11-30 (settings only, both models).** New field `NonLinearity` (fraction of FS) per sensor; `NLScaleFactor = sqrt(NonLinearity/UpperLim)`, so the unchanged `SF2 → Square` blocks compute `NonLinearity·u²/FS`. Full-scale error now equals the datasheet bound (accel 4.90 m/s², gyro 0.0175 rad/s). Shape: one-sided quadratic bow with a fixed worst-case sign. Evidence: `checkSensors` S1–S3 (block law) and S5 (bound, all three IMU sensors).

### SEN-02 (Medium): gyro rate random walk not traceable

- **Where:** `settings/sensorSettings.m:87` (`Sensor.Gyro.Noise.Brown.Sigma = 1e-3` rad/s/√s, i.e. 3.44 °/s/√h or 1.24e4 °/h/√h).
- **What:** the comment says Brown/pink values are "arbitrary when not available". This value is orders of magnitude above typical MEMS rate random walk (BMI088 bias stability is a few °/h).
- **Evidence (N11, N14):** increment variance matches the setting (ratio 0.997–1.000). Bias after 2000 s: 1.1–2.0e4 °/h in one realization; 1σ is 1.0 °/s after 300 s.
- **Proposed action:** derive from Allan-variance data of the actual unit, or a justified datasheet value.
- **Verify:** check N11 plus Allan deviation at long τ.
- **Status: interim value set 2026-11-30 (your decision).** `Sensor.Gyro.Noise.Brown.Sigma = 3e-6` rad/s/√s (≈37 °/h/√h), labelled as an assumption; `MEKF.sigma_bg` set to the same value (Navigation tuning edit, authorized). The BMI088 datasheet (rev 1.3) gives no bias-stability or random-walk figure, so the 2 °/h pink value is not datasheet-sourced either. Evidence: `checkSensors` N11 (increment variance) and N14 (drift after 2000 s ≈ 33–60 °/h vs 1σ 28 °/h). Open: an Allan fit from bench data (VAL-01).

### SEN-03 (Medium): accelerometer bias value contradicts its comment

- **Where:** `settings/sensorSettings.m:159` (`Sensor.Acc.Bias = 0.001*sgn3`, i.e. 0.1 mg, with comment "±400 mg").
- **What:** the comment matches ADXL375's zero-g offset; the value is 4000× smaller. Navigation's initial accel bias σ is 3 m/s² (`rocketPlantMain.m:73`), consistent with the comment, not the value.
- **Proposed action:** decide the intended post-calibration bias and fix the value or the comment.
- **Status: fixed 2026-11-30 (your decision: per profile).** Because the accelerometer is now the BMI088 (SEN-14), the rule "stressed = datasheet offset, calibrated = small residual" gives 20 mg (BMI088 zero-g offset, typ) and 2 mg (TCO < 0.2 mg/K over about 10 K) instead of the ADXL375's 400 mg / 49 mg. Evidence: `checkSensors` P2, S17.

### SEN-04 (Medium): "stressed" uncalibrated IMU configuration

- **Where:** `settings/sensorSettings.m:104`, `:161`, `:118`, `:175`, `:230` (`ScaleFactor`, `MisalignmentAngle`).
- **What:**
  - Accel scale factor `5/49` = 10.2% (the datasheet's worst-case sensitivity spread), same sign on every axis: about 17 m/s² error at 17 g.
  - Gyro scale factor 1%.
  - Misalignment as stated in SEN-08.
  - Biases, scale factors and misalignment are fixed, and are not dispersed by Monte Carlo (`rocketMonteCarloSample.m:10`).
  - The GNSS comments call this the "current stressed IMU configuration".
- **Proposed action:** decide whether the nominal case represents a calibrated or uncalibrated IMU; add calibrated and stressed presets, and Monte Carlo dispersion if wanted.
- **Needs:** your decision (calibration area).
- **Status: fixed 2026-11-30 (your decision: both profiles, default stressed).** Selector `SensorErrorProfile = 'stressed' | 'calibrated'` read from the calling workspace like `RocketParameterSet` (same ENV-04 caveat: clear it to return to the default); the active value is stored in `Sensor.ErrorProfile` and printed at every initialization. Systematic errors are defined as physical error sets (`Sensor.X.Error`) and turned into block parameters by `settings/sensorBuildErrors.m` (it lives in `settings/` because the models' PostLoadFcn runs `sensorSettings.m` with only `settings/` on the path).

  | Term | Stressed | Calibrated (placeholder) | Source |
  |---|---|---|---|
  | Gyro scale factor | ±1 % (per-axis signs) | 0.1 % | BMI088 tolerance ±1 % |
  | Gyro non-orthogonality | 1 % | 0.1 % | BMI088 cross-axis ±1 % |
  | Gyro bias | 0.1 °/s (unchanged) | 0.1 °/s | datasheet ±1 °/s is pad-estimated |
  | Accel scale factor | 1 % | 0.3 % | assumption (no BMI088 figure) |
  | Accel non-orthogonality | 0.5 % | 0.1 % | BMI088 cross-axis 0.5 % |
  | Accel bias | 20 mg | 2 mg | SEN-03 |
  | IMU board rotation (shared) | 1.0° | 0 | assumption |
  | Package rotation | accel 0.5°, gyro 0 | 0.2° each | BMI088 alignment 0.5° |
  | Mag hard iron / soft iron / mounting | 1 µT / 1 % / 2.0° | 0.2 µT / 0.2 % / 0.2° | assumptions (SEN-22) |

  Full-flight effect (IREC to 100 s, stressed default, batch A → batch B): attitude error at burnout 9.21° → 2.92°, at apogee 14.48° → 2.96°; burnout velocity error 5.16 → 0.95 m/s; boost velocity RMS 14.11 → 5.30 m/s; apogee altitude error +3.00 → +3.05 m. Calibrated profile: 2.95° / 3.87°, 0.54 m/s, 5.35 m/s, +3.22 m. The MEKF noise (`sigma_a`, `sigma_g`) is still sized for the old ADXL375 errors and is now conservative (NAV follow-up). Evidence: `checkSensors` P1–P5, S18, S24.

### SEN-05 (Medium): GNSS dynamics limit not enforced

- **Where:** `settings/sensorSettings.m:432` (`EnforceDynamicsLimits = false`); `MaxAcceleration = 4*g0` (`:371`).
- **What:** the MAX-M10S operational limit is ≤4 g, but IREC boost specific force reaches about 17 g. The simulated fix stays valid and fresh throughout the boost, which flatters Navigation during the most dynamic phase. The code comment says a strict gate made Navigation lose GNSS aiding.
- **Proposed action:** run an enforced-limit scenario as a required case, or document why the nominal case keeps the fix.
- **Verify:** reason bit 4 is set during the boost; Navigation still behaves.
- **Status: scenario added 2026-11-30 (your decision: nominal unchanged).** `SensorScenario = 'gnss-dynamics-limit'` sets `Sensor.GPS.EnforceDynamicsLimits = true`; `'nominal'` (default) keeps it false. `checkSensors` F11–F14: no trip at 3 g, every fix invalid with bit 4 at 5 g, first valid fix at window end + Ts + ReacquisitionTime (53.1 s), never tripped in the nominal scenario. Full-flight run (stressed profile): GNSS invalid 50.70–54.18 s (3.5 s), burnout velocity error 23.2 m/s (vs 0.95), maximum position error during the outage 56 m, apogee altitude error unchanged (+3.05 m) because the fix returns before apogee.
- **Review summary (2026-12-13), proposed addition:** Document the receiver configuration and conditions attached to manufacturer limits. Compare simulated availability with time-tagged receiver records (VAL-01).

### SEN-06 (Medium): barometer measures ideal static pressure at O

- **Where:** `Enviroment/Rocket_dynamics/pressure` → `Sensors/Barometer` (no port model).
- **What:** no static-port position, dynamic-pressure, compressibility or transonic error (IREC reaches Mach 0.94), no thermal lag and no sensor delay. Real barometric errors are largest exactly in the transonic phase.
- **Proposed action:** add a port-error model (Cp(Mach, α) or a transonic error band) and conversion delay (~9 ms at OSR 4096), or document the limitation.
- **Physics (research 2026-12-08, your question: does a real barometer sense the dynamic pressure?).** Not directly. A flush side port reads the local static pressure on the skin, p∞ + Cp·q∞. Cp depends on the port's station along the body, the Mach number and the angle of attack; aircraft call this the static-source "position error" (references below). Only a hole facing the flow, like a pitot, would read the full q. The altitude error is Δh = −Cp·V²/(2g), independent of density. At the IREC top speed (310 m/s, Mach 0.94) every 0.001 of Cp is about 4.9 m, reading high for suction (Cp < 0). The error grows with V², so it peaks near burnout and is almost gone at apogee.
- **Cp estimate for the IREC vehicle (my calculation, not wind-tunnel data).** Linearized slender-body theory: the nose is a line of sources of strength U·S′(ξ) (S the cross-section area), with the Prandtl–Glauert factor β = √(1 − M²) in the kernel; on the cylinder Cp = −2u/U. Von Kármán nose, length 3.56 D, D = 0.1716 m; Cp on the cylinder aft of the nose–body joint (`cp\slender_cp.py`, section E):

  | Station aft of the joint | 0.5 D | 1 D | 2 D | 3 D | 4 D | 6 D | 8 D |
  |---|---|---|---|---|---|---|---|
  | Cp, Mach 0 | −0.035 | −0.021 | −0.010 | −0.0060 | −0.0040 | −0.0021 | −0.0013 |
  | Cp, Mach 0.94 | −0.045 | −0.024 | −0.011 | −0.0061 | −0.0040 | −0.0021 | −0.0013 |

  - **Limits of the estimate.** Near the joint at Mach 0.94 the minimum Cp (about −0.16) is below the sonic value (−0.107), so a small supersonic pocket and a shock are likely there; linear theory cannot represent them. The theory also leaves out the boattail, the fins and the airbrake. Hole size, burrs, flush fit and leak paths of the bay add their own offsets.
  - **Mach dependence.** On this body Cp 1 D aft grows only about 10 % from Mach 0 to 0.94, so scaling Cp by 1/√(1 − M²) (the "Mach growth" case below) is pessimistic.
  - **Angle of attack.** With three or more ports around the body the average is Cp ≈ −sin²α; a single port spans +sin²α to −3·sin²α.
  - **First estimate.** An earlier inline version gave −0.0034 to −0.0048 at 4–8 D; the table is the scripted recomputation of the nose alone.
- **Related time errors (estimates).** Cavity lag of a 3 L bay vented by orifices, as altitude error at top speed: 4 × 3 mm holes about 1 m, 4 × 2 mm about 6 m, 1 × 2 mm about 89 m; it scales as 1/(hole area)² (SEN-19). MS5611 conversion at OSR 4096: 7.40 / 8.22 / 9.04 ms (min / typ / max, datasheet below), 1.4–2.7 m at 300 m/s depending on how the firmware timestamps samples.
- **Study 1: the port error in the current MEKF (2026-12-08, on your go-ahead; scratch copy, the repository model was never saved, SHA-256 checked).**
  - **Set-up.** `NRP06.slx` adds a MATLAB Function `SEN06_port` between `Enviroment/Rocket_dynamics/weather_pressure` and the `pressure` outport, which feeds only `Sensors/Barometer`: p_port = p + q·(Cp0·K(M) + Cα·sin²α), with K = 1, or 1/√(1 − M²) capped at Mach 0.98, and an optional first-order cavity lag τ. q, Mach and α come from the plant's own weather and body-frame airspeed (wind included). With neutral settings it reproduces the repository model exactly (19 metrics, 2 runs, worst difference 0).
  - **Runs.** 16 configurations × 10 paired flights per IMU profile (seed 20261014), airbrake off as in the IREC preset, so Navigation runs open loop and the flights pair exactly; ignition + 34 s (apogee + about 8 s); 320 flights, 0 failures.
  - **Apogee-prediction metric.** A drag-ballistic predictor A(h, v) = h + ln(1 + c·v²/g)/(2c), with c fitted from the truth deceleration, applied to the truth and to Navigation. It is a proxy, not the Control law.
  - **GNSS healthy** (paired difference from no port error, mean over 10 flights; run-to-run sd of the reference 3.6 / 3.4 / 2.5 m):

    | Case | Δp at burnout | Apogee prediction error at burnout + 2 / 5 / 10 s, calibrated | Same, stressed | Barometer lock-out |
    |---|---|---|---|---|
    | Cp −0.003 | −140 Pa | −36 / −27 / −8 m | −60 / −34 / −9 m | none |
    | Cp −0.005 | −233 Pa | −58 / −44 / −14 m | −104 / −58 / −15 m | none |
    | Cp −0.010 | −465 Pa | −44 / −35 / −11 m (by flight −89 to −8 m at + 2 s) | −184 / −105 / −27 m | calibrated 6 of 10 flights |
    | Cp −0.020 | −931 Pa | −13 / −8 / −2 m | −36 / −16 / −2 m | every flight |
    | Cp −0.005, K = 1/√(1 − M²) | up to −581 Pa | −11 / −7 / −2 m | −32 / −15 / −2 m | every flight |
    | Cp +0.005 | +233 Pa | +61 / +40 / +11 m | +113 / +62 / +15 m | none |
    | Cp +0.010 | +465 Pa | +12 / +7 / +2 m | +183 / +102 / +25 m | calibrated 9 of 10 flights |
    | Lag τ = 50 ms | +122 to +130 Pa | +33 / +22 / +7 m | +56 / +31 / +8 m | none |
    | Cp −0.005 and τ = 50 ms | | −20 / −18 / −5 m | −41 / −25 / −6 m | none |

  - **Finding 1: the apogee altitude is safe while GNSS is healthy.** Its paired change is at most 0.35 m in every case.
  - **Finding 2: the scale `s` absorbs the error and moves it into velocity.** During the boost `s` (MEKF state 16) takes up the port error at its rate limit (0.05/s), reaching 1.02–1.07 at burnout for Cp −0.005 to −0.010. After burnout q collapses faster than `s` may unlearn, and the leftover pressure mismatch goes into the vertical velocity: −9.8 m/s at burnout for Cp −0.005, stressed. The error decays over about 10 s. A suction port makes Navigation under-predict the apogee in the airbrake's decision window.
  - **Finding 3: past a threshold the barometer locks out.** When Δp near burnout exceeds roughly 450–900 Pa, the NIS gate (25) rejects the barometer 3.7–4.6 s after ignition, and nothing re-admits it (NAV-24, no timeout). 1070–1170 of about 1300 ascent samples are rejected, with `s` frozen at 1.06–1.12 (0.92–0.93 for Cp > 0). The coast prediction is then better (GNSS and IMU), but the barometer is lost for the rest of the flight (descent not simulated).
  - **Finding 4: an early GNSS loss freezes `s` contaminated.** GNSS was lost from ignition + 8 s (receiver and `GNSSConfig` windows). Apogee altitude error, paired against no port error (which itself gives −0.9 / −1.7 m):

    | Case | Calibrated | Stressed |
    |---|---|---|
    | Cp −0.005 | −39 m | −46 m |
    | Cp −0.010 | −41 m (−12 to −74 m by flight) | −87 m |
    | Cp +0.010 | +9.5 m | +90 m |

  - **Finding 5: with `baro_scale_enabled = false` (fixed ISA, no gate) the error goes into altitude.** Cp −0.010 puts +52 / +50 m into the altitude at burnout, and rejected GNSS fixes rise from 65 to 98 (calibrated). With `s` on, no GNSS fix was rejected in any case.
  - **Finding 6: small effects.** The angle-of-attack term stays below 10 Pa in these flights. A 50 ms lag acts like Cp ≈ +0.0026 and partly cancels a suction port.
- **Study 2: MEKF mitigations (2026-12-08, your choice "Test mitigations"; scratch only).**
  - **Prototype.** `NRP06M.slx` is `NRP06.slx` plus three `MEKF` fields whose defaults reproduce the model (NRP06M against study 1: worst difference 0, no error and Cp −0.005, 2 flights):
    - `mit_k`: barometer variance + (k·q̂)², q̂ = ½·ρ_ISA(ĥ)·|v̂|², from the filter's own speed and the onboard ISA density;
    - `mit_vmax`: skip the barometer update while |v̂| exceeds the threshold;
    - `mit_sfreeze_v`: no scale learning (barometer and GNSS updates) while |v̂| exceeds the threshold; the barometer update itself stays.
  - **Method: offline replay.** The MEKF's exogenous inputs were captured at 50 Hz on 40 Simulink flights (10 per profile, GNSS healthy and lost from ignition + 8 s). The block code (`mekf06m.m`) was then re-run in MATLAB, with the port error added to the captured barometer samples from the plant's truth q, Mach and p.
  - **Checks.**
    - Replay against Simulink, no port error: 2e-12.
    - Offline injection against Simulink's injection: within the 1 Pa sensor quantization. Metrics agree within 0.5 m on the pilot and within 0.9 m across the campaign, except at the lock-out threshold, where one borderline flight in ten can flip (calibrated Cp +0.010, so its no-mitigation outage value differs from study 1).
    - Mitigations against Simulink: within 0.03 m.
    - Branching every mitigation from the pad state at ignition − 1 s: identical metrics.
  - **Size.** 14 port cases × 13 mitigations × 10 flights × 2 profiles = 3640 replays, in 22 min.
  - **GNSS healthy.** RMS of the apogee-prediction error over flights and the 8 port cases with |Cp| ≤ 0.01 (Cp −0.003, −0.005, −0.010, +0.005, +0.010, −0.005 with Mach growth, 50 ms lag, Cp −0.005 with lag). The last column counts flights with gate rejections, out of 90 per profile including Cp −0.020:

    | Mitigation | Burnout + 2 / 5 / 10 s, calibrated | Same, stressed | Flights with gate rejections, cal. / str. |
    |---|---|---|---|
    | none | 42.7 / 31.5 / 9.6 m | 112 / 63 / 16 m | 34 / 20 |
    | noise, k = 0.005 | 10.3 / 18.7 / 9.4 m | 22.9 / 31.5 / 11.7 m | 0 / 0 |
    | noise, k = 0.010 | 8.9 / 10.6 / 7.6 m | 12.7 / 16.0 / 9.2 m | 0 / 0 |
    | noise, k = 0.020 | 8.7 / 7.9 / 5.4 m | 10.5 / 8.9 / 6.6 m | 0 / 0 |
    | skip baro above 100 m/s | 8.6 / 7.2 / 2.6 m | 9.8 / 6.8 / 3.7 m | 0 / 0 |
    | skip baro above 150 m/s | 8.6 / 7.2 / 2.9 m | 9.8 / 6.8 / 3.9 m | 0 / 0 |
    | skip baro above 200 m/s | 8.6 / 7.3 / 5.4 m | 9.8 / 6.9 / 6.1 m | 4 / 0 |
    | freeze `s` above 100 m/s | 8.6 / 7.2 / 2.6 m | 9.7 / 6.8 / 3.7 m | 0 / 0 |
    | freeze `s` above 200 m/s | 8.5 / 7.2 / 5.3 m | 9.3 / 6.6 / 6.1 m | 3 / 0 |
    | k = 0.010 and freeze `s` above 200 m/s | 8.6 / 7.2 / 4.1 m | 9.6 / 6.8 / 4.9 m | 0 / 0 |

    Also run: k = 0.0025 and 0.040, and skip above 250 m/s (lock-outs return: 9 of 90 calibrated flights).
  - **GNSS lost from ignition + 8 s** (mean apogee altitude error at Cp −0.010 / −0.005 / 0 / +0.010):

    | Mitigation | Calibrated | Stressed |
    |---|---|---|
    | none | −41 / −40 / −0.9 / +16 m | −89 / −48 / −1.7 / +89 m |
    | noise, k = 0.010 | −78 / −41 / −1.0 / +78 m | −79 / −42 / −2.0 / +78 m |
    | skip baro above 100 m/s | −11 / −11 / −11 / −11 m | −4.0 / −3.7 / −3.4 / −2.8 m |
    | freeze `s` above 100 m/s | −11 / −11 / −11 / −11 m | −2.7 / −3.0 / −3.3 / −3.9 m |
    | freeze `s` above 200 m/s | −11 / −11 / −3.9 / −11 m | −2.8 / −3.3 / −1.2 / −3.8 m |

  - **Cost with a perfect port** (Cp = 0, paired against no mitigation), common to every mitigation:
    - apogee prediction −8.5 to −9.5 m (calibrated) and −7.6 to −11.2 m (stressed) at burnout + 2 s, −2 to −6 m at + 5 s and about −1 m at + 10 s (sd about 2 m);
    - vertical velocity at burnout −0.5 m/s (calibrated) and −1.1 m/s (stressed);
    - apogee altitude +0.03 m.

    Without the barometer's help in the boost, the IMU + GNSS vertical velocity carries that bias at burnout (cause not investigated). Without mitigation the error grows by about 11 m (calibrated) or 20 m (stressed) per 0.001 of |Cp| at + 2 s, so a mitigation wins once |Cp| exceeds about 0.001.
  - **Reading 1: noise scaled with q protects the velocity but not `s`.** This is the fix of the TinkerRocket and AltOS references. With k = 0.010 at Cp −0.010 (calibrated), `s` at burnout is 1.073, against 1.069 without mitigation. A port error is a slowly varying bias, not white noise: with GNSS holding the altitude, the filter can only explain the persistent mismatch through `s`, and averaging many samples gets it there anyway. After an early GNSS loss `s` stays contaminated, so the apogee error is as large as without mitigation or larger (calibrated Cp −0.010: −78 m against −41 m). The filters of those references have no atmosphere-scale state, which is why the same fix is enough for them.
  - **Reading 2: speed gates at 100–150 m/s remove the damage.** Skipping the barometer, or freezing only the `s` learning, removes the port damage in healthy flight and every lock-out, and makes the outage error independent of Cp. Their cost is that `s` learns only after the speed falls below the threshold (about 17 s after ignition in stressed flight 1). After an early GNSS loss the real atmosphere's departure from ISA is then never learned: −11 m (calibrated) and −3 m (stressed) at apogee with a perfect port, against −0.9 / −1.7 m without the gate. This atmosphere is close to ISA (`s` ≈ 0.9945); on a forecast day further from ISA (NAV-33) the cost would be larger.
  - **Reading 3: the threshold is a trade.** At 200 m/s `s` learns earlier: the perfect-port outage error is −3.3 to −3.9 m (calibrated). But port error leaks back in: the RMS at + 10 s is 5.3–5.4 m instead of 2.6 m, and 3–4 of 90 calibrated flights see a few gate rejections. At 250 m/s the lock-outs return.
  - **Reading 4: skip and freeze behave the same here.** Freezing `s` keeps the barometer for altitude, which would matter if GNSS failed during the boost (not tested).
- **Limits of both studies:**
  - airbrake off (open loop) and descent not simulated;
  - one atmosphere family (the standard IREC weather with its Monte Carlo dispersions, `s` ≈ 0.9945);
  - constant Cp with no shock model (one Prandtl–Glauert growth case only);
  - GNSS outage only from ignition + 8 s; thresholds only at 100 / 150 / 200 / 250 m/s;
  - a drag-ballistic predictor as proxy for the Control law; 10 flights per cell;
  - the offline injection omits the 1 Pa requantization.
- **Proposed action (2026-12-08), decision 21 in section D:**
  1. Add the port error and the cavity lag to the plant as `Sensor.Baro` settings (Cp0, Cα, Mach factor, τ; default 0, bit-identical), with a Monte Carlo dispersion of Cp.
  2. Add the `s`-learning speed gate to the MEKF as an option (default off, bit-identical). Tune the threshold on a forecast atmosphere further from ISA (NAV-33) and with outages at several times.
  3. Hardware guidance (my estimates): port 3–4 D aft of the nose–body joint and at least 2 D ahead of the boattail, fins and airbrake; 3–4 flush, deburred holes around the body; cavity τ below 10 ms.
  4. Fit the real Cp and τ from the first flight's logs: Δp = p_baro − p_ref(h_GNSS) against q from the GNSS velocity, with the descent under parachute (q ≈ 200 Pa) as the pressure–altitude reference. A GNSS height good to ±3–5 m gives Cp to about ±0.001 at q ≈ 50 kPa.
- **References** (checked 2026-12-08; what each one supports):
  - W. Gracey, *Measurement of Static Pressure on Aircraft*, NACA Report 1364, 1958 (NTRS 19930092348; same title as NACA TN 4184, 1957). Errors of static-pressure sources due to their position in the aircraft's flow field (ahead of the nose, wing tip and fin), static-tube and vent errors at angle of attack, flight calibration. Abstract read; full text not read.
  - W. Gracey, *Measurement of Aircraft Speed and Altitude*, NASA RP-1046, May 1980 (NTRS 19800015804). Calibrations of static-pressure installations (fuselage nose, wing tip, fin, fuselage vent); lag and leak error equations. Abstract read.
  - W. Gracey, *The Measurement of Pressure Altitude on Aircraft*, NACA TN 4127, October 1957 (NTRS 19930084876). Record only; the scan could not be read.
  - Wikipedia, "Position error" (revision 1339321393, 19 February 2026). Secondary summary: no point on an aircraft reads free-stream static pressure at every angle of attack, and the residual error is corrected with a calibration across the speed range. It cites Gracey's NACA Report 1364 and FAR 23.1325(e), the static-system error limit.
  - TinkerRocket flight computer (Tinkerbug-Robotics), GitHub issue #1579 and pull request #1582, 7 October 2026.
    - Data: flight logs of five amateur airframes, replayed against an IMU-integrated height.
    - Error law: the static-port error is fitted as c·q, with c from −0.015 to +0.012 m/Pa depending on the airframe (sign set by the installation), giving −102 to +64 m at burnout at 84–133 m/s.
    - Fix: barometer variance (2 m)² + (0.0075 m/Pa · q)², with q from the filter's own speed.
    - Caveats: one team's numbers, harness private, logs not published. By my conversion (ρ ≈ 1.1 kg/m³), c corresponds to |Cp| up to about 0.16, far above the slender-body values above, which suggests ports near a shoulder or not flush.
  - Altus Metrum mailing list, "Re: High speed ejection - strange pressure data", 29 May 2022 (B. Duke, quoting K. Packard on the AltOS firmware).
    - Earlier firmware ignored barometric data above Mach 1, which caused trouble with accelerometer offsets in sustained supersonic flight.
    - The barometer was then re-introduced above Mach 1 with a larger error margin.
    - On the flight discussed, a large barometric offset slowly pulled the filter's vertical speed off, giving an early apogee estimate and a false drogue transition: the same mechanism as finding 2 of study 1.
  - TE Connectivity, MS5611-01BA03 datasheet (06/2017). ADC conversion time at OSR 4096 7.40 / 8.22 / 9.04 ms (min / typ / max); resolution 0.012 mbar.
  - Not used, could not be verified: the DTIC report on T-38C pressure-error corrections (ADA614715, access refused), a Raven3 wiring note (no Mach statement readable) and D. W. Schultz's Kalman-filter apogee-detection paper (PDF unreadable).
- **Linked:** SEN-19 (lag, measured here as a port-error case), SEN-21 (thermal), SEN-26 (pressure transients), NAV-24 (no re-admission after a rejection), NAV-25 (barometer R near Mach 1), NAV-33 (`s` after GNSS loss), NAV-34 (apogee flag uses the barometer), CTL-03.
- **Status: measured 2026-12-08** (research, effect study, mitigation study). No model, setting or baseline changed. Decision 21 pending.
- **Review summary (2026-12-13), proposed addition:** Use NASA airdata guidance to distinguish static-pressure error, pneumatic lag and instrument error. Cross-reference SEN-19 for lag. (The review cites NASA airdata calibration, NTRS 19990063780, in its proposed section H; not checked.)

### SEN-07 (Low): barometer saturation commented through

- **Where:** `Sensors/Barometer/Saturation` (`Commented='through'`; limits 1000–120000 Pa).
- **Evidence (S10/S11):** inputs of 500 Pa and 130000 Pa come out as 550 Pa and 130050 Pa.
- **Impact:** none in the IREC nominal envelope (≈55–86 kPa).
- **Proposed action:** uncomment the block, or remove it and the limit settings.
- **Status: fixed 2026-11-30.** `Sensors/Barometer/Saturation` un-commented in both `NavigationRocketPlant.slx` and `Navigation.slx` (XML diff: only the `Commented` line, the version bump and an editor "Open" flag). Evidence: `checkSensors` S10–S12.

### SEN-08 (Low): misalignment angle labels

- **Where:** `settings/sensorSettings.m:118-121`, `:175-178`, `:230-233`; `E_cross` at `:47-50`.
- **What:** `OR = I + ε·E_cross`, where `E_cross` is skew([-1,-1,-1]). The actual rotation is ε√3: 4.33° for accel (labelled 2.5°), 1.73° for gyro (1°), 3.46° for mag (2°). The first-order matrix also adds a scale distortion (det−1 = 0.57% for accel).
- **Proposed action:** normalize the axis (ε/√3) or relabel; use an orthonormal rotation plus a separate non-orthogonality term.
- **Status: labels fixed 2026-11-30 (option "relabel"; matrices bit-identical, no result change).** The per-axis coefficient is now `eps_*` and `MisalignmentAngle = √3·eps_*` (1.73°, 4.33°, 3.46°); the `E_cross` convention and det−1 = 3ε² are documented. Evidence: `checkSensors` S18. Open: the rotation magnitude itself (SEN-04) and a proper geometry model (SEN-20).
- **Status update 2026-11-30 (batch B):** superseded by SEN-20. `OR` is now an exact rotation times a symmetric non-orthogonality, and `MisalignmentAngle` is the rotation angle by construction (S18 checks it through the polar decomposition).

### SEN-09 (Low): barometer quantization

- **Where:** `settings/sensorSettings.m:282` (0.0071 Pa from 24 bits over range).
- **What:** the MS5611 compensated output resolution is 0.01 mbar = 1 Pa. Impact is minor; noise is 1.2 Pa RMS.
- **Status: fixed 2026-11-30.** `Sensor.Baro.Quant = 1` Pa; `ADC_Bits` is kept as information only. Evidence: `checkSensors` S15.

### SEN-10 (Low): no dropout or validity model for IMU, baro, mag

- **What:** no dropout, invalid flag or timestamp. `Sensor.{Gyro,Acc,Mag,Baro}.Delay` is a Delay-block length in **samples**, while `Sensor.GPS.Delay` is in **seconds**.
- **Proposed action:** document units; add optional dropout/latency scenarios if Navigation's fault handling is to be tested.
- **Status: units fixed 2026-11-30.** New `DelayTime` [s] per sensor; `Delay` [samples] is derived from it, and `sensorSettings.m` asserts a whole number of samples. `Sensor.Baro.DelayTime` must stay 0 because the barometer chain has no Delay block (asserted). Evidence: `checkSensors` S21 (settings) and S22 (a 2-sample gyro delay appears at +0.04 s). Open: dropout and validity flags (with NAV-24).
- **Review summary (2026-12-13), proposed addition:** Give every sensor record an acquisition time, delivery time, sequence number, validity flag and data age. (The GNSS record already carries fresh, valid and age flags: NAV-06.)

### SEN-11 (Low): sampling and noise-shape approximations

- **What:**
  - The IMU point-samples truth at 50 Hz; there is no anti-alias averaging or vibration.
  - Mag and baro white noise are a fixed RMS per sample, so the implied noise density changes if `Ts` changes (check N16).
  - Pink noise is about 1/f between 0.5 and 20 Hz (slope −1.03) but flat below 0.05 Hz (slope −0.16), so it does not represent bias instability. This is documented in settings.
  - The gyro/accel white-noise convention (variance = ND²/(2Ts), Nyquist bandwidth) is verified: Allan deviation at 1 s = ND/√2 and is independent of Ts. The sensor's real filter bandwidth is not modeled.
- **Status: documented 2026-11-30.** `sensorSettings.m` now states the block chain, that truth is point-sampled (SEN-16), and that mag/baro white noise is a per-sample RMS for the configured ODR/OSR that must be re-set if Ts changes. Modeling remains open in SEN-16 and SEN-18.

### SEN-12 (Low): no Earth rate; IMU at O

- **What:** `w_B` excludes Earth rotation (15 °/h), which is negligible against the configured bias and random walk. `IMUOffset=[0;0;0]` means no lever arm; with 2 rad/s roll and a 5 cm offset that would be about 0.2 m/s².
- **Proposed action:** set the real IMU station when known (ENV-07).

### SEN-13 (Medium): no tests for Sensors or GNSS

- **What:** no tracked or local check references the sensor blocks or the `aux_GNSS` functions. `functions/aux_GNSS/gnssPositionStep.m` duplicates the receiver block code but without the geoid-separation output, and nothing uses it.
- **Proposed action:** make the scratch harness (`sens_harness.m`, see section E) a tracked check; delete `gnssPositionStep.m` or make the block call it.
- **Status: fixed 2026-11-30.** Tracked `Navigation/tests/checkSensors.m` (about 1 min): builds a temporary harness from the model's Sensors subsystem (never saves the model), runs the S/N/G/F checks with settings-derived expectations, and fixes the old harness's barometer pink-noise check (truth now subtracted). The SEN-03 comment-vs-value check was left out while that decision is open. `functions/aux_GNSS/gnssPositionStep.m` deleted (unused; git keeps the history). Note: `Navigation.slx` carries its own copy of the Sensors subsystem; the check covers only NavigationRocketPlant's copy.

### SEN-14 (Low): accelerometer selection (question)

- **What:** the ADXL375 (±200 g, 48.8 mg/LSB, 5 mg/√Hz) is modeled, but IREC peak specific force is about 17 g, within BMI088's own accelerometer range (±24 g, roughly 0.7 mg/LSB). Confirm which accelerometer flies.
- **Status: answered and implemented 2026-11-30: the BMI088 accelerometer flies.** Values from BMI088 rev 1.3 Table 4: ±24 g, 1365 LSB/g (0.73 mg/LSB), 160/160/190 µg/√Hz, 0.5 %FS nonlinearity (specified at ±3 g, applied to ±24 g: conservative), 0.5 % cross-axis, 0.5° alignment, 20 mg offset. Pink noise reduced from the ADXL375-era 10 mg to an assumed 0.1 mg; Brown kept at 5 mg/√h because `MEKF.sigma_ba` matches it. Peak specific force in the flight is 17.6 g (25 % margin to ±24 g). Evidence: `checkSensors` S8, S14, N1, N3. Open: parachute/landing shock clipping (SEN-27).

### SEN-15 to SEN-25: sensor modeling enhancements (theory)

Added 2026-11-30 at your request. These are missing modeling effects, not defects in the current implementation. Datasheet values marked "to confirm" are recalled, not checked.

- **SEN-15 (High, pending datasheet): gyro g-sensitivity.**
  - *What:* MEMS gyros output a false rate proportional to specific force. If BMI088's figure is about 0.1 °/s/g (to confirm), the ≈17 g boost adds about 1.7 °/s, likely the largest gyro error in the burn.
  - *Where:* a 3×3 gain from `f_real` into the gyro chain in `Sensors/Gyroscope` (needs a new input from the accelerometer path).
  - *Verify:* constant-acceleration input in the harness; output offset = G·f.
  - **Status: implemented 2026-11-30.** BMI088 rev 1.3 confirms 0.1 °/s/g (max). Both models: `Sensors/f_real` now also feeds a new `Gyroscope/f_real` inport → Delay (same `Sensor.Gyro.Delay`) → `Sensor.Gyro.GSensitivity·f` → the gyro noise sum (`Add` now four inputs). The 3×3 matrix has each row at the datasheet maximum, same in both profiles. Evidence: `checkSensors` S1 (block law with G·f) and S23 (row norms 0.1 °/s/g); XML diff limited to the new blocks and lines.
- **SEN-16 (Medium): IMU sampling chain.**
  - *What:* real sensors sample internally at 400–2000 Hz, low-pass filter, then output at 50 Hz. The model point-samples truth every 0.02 s, so it has no filter group delay (a few ms), no aliasing of vibration, and no coning/sculling effects from integrating sampled rates while rolling and wobbling.
  - *Proposed:* run the sensor front end at the internal rate with the datasheet filter, and output angle and velocity increments over each 0.02 s step.
  - *Tradeoff:* needs a faster plant output rate or sub-step truth; Navigation must accept increments.
  - *Verify:* coning test (circular wobble) against the analytic coning rate; delay from a step input.
  - *Review summary (2026-12-13), proposed addition:* Characterize the complete sampling chain against recorded measurements, including filtering, delay and aliasing (VAL-01).
- **SEN-17 (Medium): motor vibration.**
  - *What:* combustion and structural vibration during the burn cause a steady accelerometer offset (vibration rectification) and extra gyro/accel noise. The plant has no vibration environment.
  - *Where:* a burn-phase vibration source in Enviroment (or at the Sensors input) with a specified PSD, plus a rectification coefficient in the accelerometer.
  - *Needs:* a vibration PSD (motor test data or literature).
- **SEN-18 (Medium): two-part bias model.**
  - *What:* a turn-on bias drawn randomly per run (repeatability), plus an in-run instability fitted from Allan variance, using Gauss–Markov processes with physical corner frequencies instead of the fixed-coefficient "pink" filter that goes flat below 0.05 Hz.
  - *Benefit:* replaces the fixed worst-case signs, gives SEN-02 a traceable source, and lets Monte Carlo disperse sensor errors.
  - *Verify:* Allan deviation of simulated static output matches the fitted curve over 0.1–1000 s.
  - **Status: phase 1 done 2026-11-30.** `rocketMonteCarloSample.m` draws every systematic term (bias, scale factor, non-orthogonality, package and shared board rotation, gyro g-sensitivity, barometer bias) as a zero-mean draw with σ = `u.SensorSystematicRelative` (default 1) × the active profile's magnitude, using the campaign's distribution family. The draws are appended after all existing draws, so earlier samples are unchanged; 0 keeps the deterministic profile. `checkRocketMonteCarlo` asserts dispersion and consistent rebuilding (passes; its later golden-apogee assertion fails for the separate reason in INT-07), and dispersed coupled flights complete without warnings. Open: phase 2 (Gauss–Markov in-run instability from Allan data).
  - *Review summary (2026-12-13), proposed addition:* Compare Allan deviation and power spectral density against independent stationary recordings (VAL-01).
- **SEN-19 (Medium): barometer pneumatic lag.**
  - *What:* air in the port tube and cavity responds with a time constant τ. Altitude error ≈ vertical speed × τ; at about 300 m/s, τ = 50 ms already gives about 15 m. This adds to the port/transonic error in SEN-06.
  - *Proposed:* first-order (or Helmholtz second-order) filter on pressure, with τ from the port geometry.
  - *Verify:* step and ramp response in the harness.
  - *Measured 2026-12-08 (SEN-06 study):* a 50 ms first-order lag gives +122 to +130 Pa at burnout and acts like Cp ≈ +0.0026 (apogee prediction +33 / +56 m at burnout + 2 s, calibrated / stressed). An orifice estimate for a 3 L bay gives about 1 m of altitude error with 4 × 3 mm holes and about 89 m with a single 2 mm hole.
- **SEN-20 (Low): full IMU geometry calibration model.** Separate scale factor per axis, a 3-parameter non-orthogonality term, and a separate orthonormal mounting rotation (e.g. from a rotation vector). Replaces `I + ε·E_cross` and fixes SEN-08 properly. *Verify:* recover the injected parameters with a simulated tumble calibration.
  - **Status: implemented 2026-11-30 (settings only).** `OR = (I + N)·expm(skew(θ))` with symmetric zero-diagonal N, per-axis `ScaleFactor` vectors, `MisalignmentAngle = |θ|`; `E_cross`/`eps_*` removed. Evidence: `checkSensors` S18 and S24 (polar factors equal I + N and the exact rotation to 1e-12). ~~Open: the tumble-calibration recovery test.~~
  - **Recovery test covered (recorded 2026-12-01).** `tests/checkImuCalibration.m` (commit 9364908, tools ad6a8a2) builds synthetic calibration data with this error law and the stressed profile and recovers the injected parameters: B1–B2 six/26-position tumble (bias, scale factor, non-orthogonality, quadratic term) within 4σ; B3 covariance consistency over 200 runs (0.976); B4 hand tumble with 24 unknown orientations within 4σ; B5 body alignment, residual rotation 0.001°; B6 centrifuge; C4–C5 gyro rotation methods. Rerun 2026-12-01: 40 PASS, 0 FAIL, 25 INFO (≈70 s). It tests the data reduction on simulated data, not a real IMU (VAL-01).
- **SEN-21 (High): temperature effects.** Bias and scale-factor drift with temperature (electronics self-heating, ascent cooling); MS5611 second-order compensation residuals. *Needs:* a temperature profile and thermal coefficients. **Link (2026-12-07):** the default prelaunch pad is 20 s (NAV-35) on your instruction until temperature effects are modelled; a pad soak and warm-up model is the moment to revisit the pad length. The plant has no sensor temperature input (the Sensors subsystem has none and no block, parameter or code under it mentions temperature); only the offline `imuThermalFit`/`imuThermalEvaluate` calibration tools do.
  - **Status: studied 2026-12-10 (offline replay); option 2 of decision 32 built 2026-12-11 (your decision), off by default; switched on by default the same day (your decision 34: die 20 K above the calibration temperature, 5 K warm-up, −1 K/km, Monte Carlo spread 10 K; baselines rewritten; section A, "Realism defaults switched on", with the nominal, Monte Carlo and Calisto numbers).** **Offset 10 K since 2026-12-13 (your decision; section A, "Temperature offset 10 K"), baselines rewritten.**
  - **Study (2026-12-10, asked by you).**
    - *Question:* how much do the datasheet temperature coefficients corrupt Navigation, which term matters, and does the 20 s pad (decision 18) hide a warm-up effect that a 50 s pad would show?
    - *Coefficients (read from the datasheets 2026-12-10).* BMI088 data sheet BST-BMI088-DS000-19, revision 1.9 (01/2024): Table 5, gyroscope zero-rate offset change over temperature ±0.015 °/s per K and sensitivity change over temperature ±0.03 %/K (−40 to +85 °C); Table 4, accelerometer zero-g offset temperature drift < 0.2 mg/K and sensitivity temperature drift 0.002 %/K; all four are typical values (no maximum is given); Table 6, temperature sensor 0.125 K/LSB with a ±1 K offset error at 25 °C. MS5611-01BA03 data sheet (06/2017): accuracy ±1.5 mbar at 25 °C and 750 mbar; error band ±2.5 mbar over −20 to +85 °C and 450 to 1100 mbar, with autozero at one pressure point; temperature accuracy ±0.8 °C; the second-order temperature compensation (Figure 3) applies below 20 °C. The barometer coefficient used here, 250 Pa / 105 K = 2.4 Pa/K, spreads the error band linearly over its temperature range: an assumption, not a datasheet value.
    - *Method.* The offline replay of the SEN-06 study, rebuilt on today's model (SHA-256 998207e0…): a scratch copy records every exogenous MEKF input at Sensor.Ts. 40 captures: the draws of `checkNavigationMonteCarlo` (seed 20261014, runs 1–10), `stressed` and `calibrated`, pad 20 s and 50 s, ignition + 30 s. Validation: the captured pad-20 flights reproduce the baseline JSON per-run metrics exactly (worst |Δ|/tolerance 0), and the replay with no injection reproduces Simulink to 3.6e-12 m (position), 1.5e-12 m/s (velocity) and 2.7e-14 (quaternion). The thermal errors are added to the calibration-corrected IMU and barometer samples: bias k_b·ΔT and scale factor (1 + k_s·ΔT) per axis, with a random sign per axis and run (seed 20261210 + run), the same signs in every case. ΔT(t) = offset of the die from the calibration temperature + warm-up after power-on, ΔT_w·(1 − e^(−t/τ)) + a change in flight proportional to the height above the pad. 580 replays, 24 min.
    - *Cases.* Offset +10 / +25 / −15 K (a lab calibration against a hot pad in the sun or a cold morning). Warm-up 10 K with τ = 600 / 120 / 300 s and liftoff 120 / 30 / 600 s after power-on. Change in flight −3 / −10 K at apogee. "Worst" = +25 K, the fast warm-up and −10 K together; "worst ×3" = the same with three times the datasheet coefficients. Attribution at ×3, one term at a time. The MS5611 second-order compensation omitted by the firmware, with the die at 10 °C or 0 °C on the pad and −10 K in flight (error computed from the datasheet's flow charts and example calibration words; at a 10 °C pad it grows from 75 Pa on the pad to 185 Pa at apogee, about +110 Pa).
    - *Results, `calibrated`, pad 20 s* (paired change against the replay without injection: mean over 10 runs, worst run in brackets; the pad-tilt, altitude and prediction columns give the worst |change|):

      | Case | attitude at burnout [°] | attitude at apogee [°] | coast attitude RMS [°] | pad-end tilt [°] | apogee altitude [m] | apogee prediction at burnout + 5 s [m] | coast attitude NEES/3 |
      |---|---|---|---|---|---|---|---|
      | no injection (values) | 0.88 | 0.95 | 1.02 | 0.52 | 1.40 (mean \|error\|) | 2.78 (mean \|error\|) | 0.12 |
      | offset +10 K | +2.08 (3.70) | +2.60 (3.67) | +3.93 (5.05) | 0.16 | 0.08 | 2.1 | 0.28 |
      | offset +25 K | +6.78 (9.52) | +7.83 (9.74) | +11.3 (13.8) | 0.37 | 0.21 | 8.9 | 1.17 |
      | offset −15 K | +4.16 (5.45) | +4.25 (5.88) | +6.68 (8.78) | 0.24 | 0.10 | 4.5 | 0.54 |
      | warm-up τ 600 s, liftoff +120 s | +0.06 (0.67) | +0.26 (0.73) | +0.30 (0.69) | 0.03 | 0.02 | 0.4 | 0.12 |
      | warm-up τ 120 s, liftoff +30 s | +0.12 (0.90) | +0.52 (1.32) | +0.59 (1.11) | 0.03 | 0.05 | 0.8 | 0.13 |
      | warm-up τ 300 s, liftoff +600 s (8.6 K) | +1.67 (3.18) | +2.16 (3.19) | +3.29 (4.29) | 0.14 | 0.07 | 1.8 | 0.24 |
      | flight −3 K | +0.01 (0.14) | +0.19 (0.96) | +0.27 (0.93) | 0 | 0.07 | 0.3 | 0.12 |
      | flight −10 K | +0.09 (0.46) | +2.05 (3.84) | +1.96 (3.59) | 0 | 0.23 | 1.0 | 0.16 |
      | worst | +7.15 (9.90) | +5.96 (8.26) | +10.3 (12.4) | 0.41 | 0.21 | 8.7 | 1.06 |
      | worst ×3 | +23.3 (29.7) | +25.4 (63.6) | +37.0 (67.4) | 1.29 | 12.3 | 73.7 | 9.96 |

      In "worst ×3", 21 GNSS fixes per run are rejected on average (208 in one run). No case at the datasheet values (×1) rejects a magnetometer, GNSS or barometer update, in either profile or pad length.
    - *`stressed`, pad 20 s:* the same cases cost less. Without injection the errors are 4.56° (burnout), 3.35° (apogee) and 4.65° (coast RMS). Offset +25 K adds +2.21° (7.65), +3.04° (6.09) and +4.05° (7.86); "worst" adds +2.38°, +2.15° and +3.49°; "worst ×3" adds +13.7°, +9.9° and +15.8°. Coast attitude NEES/3 goes 1.36 → 1.43 (+25 K) and 1.88 (×3).
    - *Attribution (worst ×3, `calibrated`, pad 20 s).*
      - Gyro scale factor alone reproduces the whole "worst ×3" result: +23.3° at burnout, +25.5° at apogee, 21 GNSS rejections per run.
      - Gyro bias: +1.47° at apogee (2.62°), +0.72° coast RMS, nothing at burnout. This is the change in flight: the pad zero-rate updates track the bias. Left untracked at the pad end: ≤ 0.001 °/s of the 0.26–0.65 °/s constant offsets, 0.018 °/s in the fast warm-up.
      - Accelerometer bias: only the pad tilt, worst +1.28° (×3); the unestimated part is about 27 % of the offset (2.4 of 8.7 mg at +25 K, ×1). It changes the apogee attitude by at most 0.16° and the apogee altitude by at most 0.39 m.
      - Accelerometer scale factor: +0.12 m (0.16) of apogee altitude and +0.8 m (1.1) on the +5 s prediction.
      - Barometer at 7.1 Pa/K: ≤ 0.02 m of apogee altitude, ≤ 1.3 m on the prediction.
      - The omitted MS5611 second-order compensation: apogee altitude −0.01 m, +5 s prediction −0.6 to −0.9 m mean (worst 1.0 m), both profiles. While GNSS is healthy, the scale `s` absorbs it; it was not tested with a GNSS loss (NAV-33).
    - *Mechanism.* The IREC vehicle rolls about its nose (body z): a peak of 510–660 °/s in the burn and 220–280 °/s mean in the coast, so 1000–1380° of roll by burnout and 5800–7500° by apogee (`calibrated` runs 1–10). A scale-factor change δ on that axis gives δ × the roll angle of roll error: 0.75 % (+25 K) is 7.5–10° by burnout, before the magnetometer corrects it. At burnout the error is mostly about the nose axis; by apogee it has moved into the transverse axes (body-frame error components, `probe21.txt`). The `calibrated` profile is the exposed one: it assumes a 0.1 % residual scale factor (`gyro_rate_noise_k` 0.0014) and σ_g 0.05, so the filter trusts the gyro. The `stressed` profile already carries 1 % (k 0.014). The consistency criterion does not flag it: coast attitude NEES/3 goes 0.12 → 1.17 at +25 K, below the limit of 2.
    - *Filter-side probe.* Widening `gyro_rate_noise_k` to cover the thermal scale factor, √(k² + (0.0003·ΔT)²) = 0.0033 (10 K) or 0.0076 (25 K), fixes the consistency (NEES/3 1.17 → 0.48 at +25 K) but hardly the accuracy: apogee 8.78° → 8.05°, burnout 7.66° → 6.38°, coast RMS 12.4° → 10.4°. It costs +0.15° at burnout when there is no thermal error. The error has to be removed at the sensor (calibration or a thermal model), not absorbed by the filter.
    - *Pad length (decision 18).* No thermal case changes between the 20 s and the 50 s pad. Mean |change|, 20 s → 50 s: `calibrated` +25 K burnout attitude 6.78° → 6.98°, pad tilt 0.090° → 0.078°, prediction 3.94 → 4.17 m; fast warm-up apogee attitude 0.91° → 0.68°; `stressed` alike. The zero-rate updates track a constant bias offset within 20 s. A warm-up ramp is tracked slightly worse after a 50 s pad (0.039 against 0.018 °/s untracked, from the smaller bias covariance). Temperature gives no reason for a longer pad. One `calibrated` "worst ×3" run broke down at 50 s (apogee altitude 231 m off, 866 barometer rejections), outside the datasheet values.
    - *Limits.* The temperature profiles are assumptions (there is no avionics-bay temperature data). The coefficients are typical datasheet values: the real parts can be better or worse, and test T6 measures them. Other limits: one sign draw per run, 10 runs per cell, airbrake off, no GNSS outage. The Launch Detector sees the accelerometer without the thermal error (captured input). Magnetometer temperature effects are not included.
  - **Proposed action (2026-12-10), decision 32 in section D.** Whatever the option:
    - log the BMI088 temperature register and the MS5611 temperature on the pad and in flight;
    - calibrate the gyro scale factor near the expected flight temperature, or run T6 at five or more temperatures (`imuThermalFit`);
    - confirm the flight firmware applies the MS5611 second-order compensation.

    Options: (1) record only; (2) temperature-dependent IMU and barometer errors in the Sensors subsystem as settings (temperature profile and coefficients, default off and bit-identical) with a Monte Carlo dispersion of the temperature offset; (3) option 2 plus an onboard thermal correction of the gyro scale factor and bias from the BMI088 temperature in the Calibration Correction block (T6 model, default off); (4) gyro scale-factor states in the MEKF (at least the roll axis), default off. Recommendation: (2) now and (3) once T6 data exist; (4) only if T6 shows a residual the calibration cannot remove.
  - **Implemented (2026-12-11; your decision 32: option 2).**
    - *Settings* (`settings/sensorSettings.m`).
      - `Sensor.Thermal`: `Enabled` (0), `OffsetK` (die minus calibration temperature, 0), `WarmupK` (0), `WarmupTauS` (300 s), `PowerOnBeforeIgnitionS` (600 s), `FlightKPerKm` (0), `CalibrationTempC` (25 °C).
      - `rocketPlantMain.m` sets `Sensor.Thermal.PowerOnTime = Rocket.IgnitionTime − PowerOnBeforeIgnitionS`.
      - Coefficients, at the data-sheet values with per-axis signs [+, −, +]: `Sensor.Gyro.Thermal.BiasPerK` (0.015 °/s/K) and `.ScaleFactorPerK` (0.03 %/K); `Sensor.Acc.Thermal.BiasPerK` (0.2 mg/K) and `.ScaleFactorPerK` (0.002 %/K); `Sensor.Baro.Thermal.PressurePerK` (250/105 Pa/K) and `.OmitSecondOrder` (0).
    - *Model* (`NavigationRocketPlant.slx`, SHA-256 5d5406de…).
      - `Sensors/Sensor_temperature` (MATLAB Function) computes dT(t) = OffsetK + FlightKPerKm·max(h − LLA0(3), 0)/1000 + WarmupK·(1 − e^(−(t − PowerOnTime)/WarmupTauS)), the warm-up only after power-on. Its inputs are a Digital Clock, the truth `GNSS_real` (h = p_NEU(3)) and a `Thermal_parameters` Constant. It is logged as `sensor_temperature`.
      - Gyroscope and Accelerometer: a new `dT` inport. `Thermal Scale Factor` (gain) times dT on the aligned, delayed input goes to `Add1` (fifth input); `Thermal Bias` (gain on dT) goes to `Add2` (third input), so the truth bias outputs carry it.
      - Barometer: a new `dT` inport. `Thermal_pressure_error` (MATLAB Function: PressurePerK·dT plus, with `OmitSecondOrder`, the MS5611 second-order term from data sheet Figures 2–3 with the example words, die at `CalibrationTempC` + dT) goes to `Add` (fifth input).
      - With `Enabled` = 0 every new term is exactly 0.
      - Model comparison against `e5a189a`: only these blocks are added and only the five sums gain an input; no block code changed. `Navigation.slx` (its own Sensors copy) is unchanged.
    - *Monte Carlo* (`rocketMonteCarloSample.m`, `rocketMonteCarloSettings.m`). `u.SensorThermalOffsetK` (0 = off) is drawn after everything else. With a standard deviation set, each draw switches the model on, draws the offset around `OffsetK` and every coefficient as a zero-mean normal with its nominal magnitude, and records them as `sample.SensorThermalOffsetK` and `sample.SensorThermal`.
    - *Checks.*
      - Bit-identity with the defaults: `checkNavigationMonteCarlo` against the existing baselines, worst |Δ|/tolerance 0 for `stressed` and `calibrated` (36 PASS, 0 FAIL, 38 INFO) and for `stressed` with simulated calibration (18 PASS, 0 FAIL, 19 INFO).
      - `checkNavigation` 69 PASS, 0 FAIL, 13 INFO.
      - `checkSensors` 90 PASS, 0 FAIL, 7 INFO (was 79), with the new group T (11 rows): off by default with dT exactly 0; the data-sheet coefficients; the dT law within 2e-15 K; gyro, accelerometer and barometer changes equal the error law within 1e-15 rad/s, 5e-15 m/s² and 5e-10 Pa; the truth bias outputs carry BiasPerK·dT; the MS5611 second-order term within 1e-9 Pa, and 88.97 Pa at 10 °C and 1000.09 mbar.
      - `checkRocketDispersionOptions` 9 of 9, with the new `sensorThermal` check: off by default; 120 draws at σ = 10 K give spreads within 25 % of the offset and coefficient sigmas; the draws reach `vars.Sensor`; every other draw is unchanged.
    - *Option on against the study.* The repository model with the option on, for the study's draws and per-run signs (`calibrated`, pad 20 s, runs 1–10), reproduces the offline replay. +25 K offset: burnout attitude 7.657° against 7.659° (worst run difference 0.012°), apogee 8.787° against 8.782° (0.025°), coast attitude RMS 12.359° against 12.358°. Fast warm-up: every metric within 0.02°. No injection: identical. The small differences come from where the error enters (before quantization and the Launch Detector in the plant, after them in the replay).
  - *Review summary (2026-12-13), proposed addition:* Validate temperature coefficients across physical units, power cycles and independent sessions (test T6, VAL-01). Preserve the existing thermal model implementation record. priority change Low → High, for the experimental validation, approved 2026-12-13 (decision 35).
  - **Off by default since 2026-12-14 (your decision 38)**, with NAV-07 on standby (decision 37): `Sensor.Thermal.Enabled = 0` and `u.SensorThermalOffsetK = 0`; `Enabled = 1` with the 10 K profile and a 10 K spread restore the 2026-12-13 configuration. Baselines and checks in section A, "Sensor temperature off by default".
- **SEN-22 (Low): magnetometer hard and soft iron.**
  - *What:* a constant hard-iron offset, a 3×3 soft-iron matrix, and avionics/pyro current fields.
  - *Size:* the site's horizontal field is about 23.6 µT, so each 1 µT of uncompensated offset is about 2.4° of heading. The current 1 µT bias already gives that.
  - *Verify:* ellipsoid-fit calibration on simulated rotations recovers the injected parameters.
  - **Status: hard and soft iron added per profile 2026-11-30 (settings only).** Hard iron = `Mag.Error.Bias`; soft iron = per-axis `ScaleFactor` plus symmetric `NonOrthogonality`; chip mounting = its own rotation (not the IMU board's). Values are installation-specific assumptions (see the SEN-04 table). Open: current-induced fields ~~and the ellipsoid-fit recovery test~~.
  - **Calibration added 2026-12-01 (NAV-07 option D).** Test T10 in `docs/imu-calibration-procedure.md` and `functions/aux_Calibration/imuMagCalibrate.m`: an ellipsoid fit with \|B\| equal to the local field (hard iron and soft iron up to a rotation), then the rotation to the calibrated accelerometer frame from the dot-product invariant (u·(R h) = −sin(inclination) in every orientation), so no fixture heading is needed. `checkImuCalibration` H (stressed profile, 24 random orientations, 10 s each): hard iron within 1.3σ (residual 0.007 µT), residual soft iron 0.03 %, alignment residual 0.02°, inclination error 0.008°, corrected field direction within 0.06° over 500 new orientations (5.6° raw). `checkImuCalibration` 45 PASS, 0 FAIL, 28 INFO (was 40 / 0 / 25). These bench results are well inside the `calibrated` profile values (0.2 µT, 0.2 %, 0.2°), which remain placeholders until the installed avionics are calibrated. `runImuCalibration` does not read magnetometer columns yet.
  - **2026-12-14.** The [NAV-07 thermal-off study](#nav-07-thermal-off-study) motivates a [proposed T10 comparison with Kok and Schön](../procedures/imu-calibration.md#proposed-t10-comparison-with-kok-and-schön). The existing log path supports T10 (NAV-18). The proposed maximum-likelihood refinement needs time histories through the rotations. T11 remains a separate measurement of switched-current interference.
- **SEN-23 (Low): GNSS flight dynamics.**
  - *What:* tracking-loop lag that grows with acceleration and jerk; fades as the rolling rocket points its antenna away (outages tied to roll and attitude); antenna offset from the IMU (at 2 rad/s and 0.5 m: about 1 m/s apparent velocity, 0.5 m position).
  - *Where:* `Sensors/GNSS/GNSS Receiver`, which already supports outage and quality windows; these would become state-driven.
- **SEN-24 (Low): timing.** Sample-time jitter and fixed timestamp skew between IMU, baro and GNSS. At 17 g, a few milliseconds of skew is visible in Navigation. *Verify:* a skew-injection scenario.
  - *Review summary (2026-12-13), proposed addition:* Quantify clock offset, drift, jitter and timestamp consistency. Link clock drift to SEN-29.
- **SEN-25 (Low): quantization order.** A real sensor rounds raw ADC counts first and applies scale/bias calibration in software afterwards. The model applies the errors first and rounds the corrected value. This matters for the coarse ADXL375 (48.8 mg/LSB).

### VAL-01 (High): validation evidence for sensor parameters

- **What:** the repository has no raw sensor logs. `Navigation/flight_data_corrected.csv` is a RocketPy trajectory export (position, velocity, attitude, pressure as truth), not sensor data.
- **Proposed:**
  1. Record static bench data and the pad period of a real flight from the actual avionics; fit Allan deviation and PSD per axis (feeds SEN-02, SEN-18).
  2. Do a multi-orientation tumble calibration to get the realistic residual scale factor and misalignment (feeds SEN-04, SEN-20).
  3. Write a table of which sensor errors the navigation filter models and which it deliberately ignores (for the Navigation review).
- **State (2026-12-01):** the procedure and data-reduction tools for steps 1 and 2 now exist: `docs/imu-calibration-procedure.md` (tests T1–T9; magnetometer and barometer not covered), `functions/aux_Calibration`, `runImuCalibration.m` and `runImuAllan.m` (simulated or real `.csv`/`.mat` logs), checked by `tests/checkImuCalibration.m`. The magnetometer (T10, `imuMagCalibrate`) was added 2026-12-01. No real log has been recorded or reduced yet, so the gap itself is open. Step 3 is not done.
- **Review summary (2026-12-13), proposed addition:** Organize the hardware characterization campaign. Record instrument references, test conditions, raw logs and repeatability for use in the validation matrix (proposed VAL-02, decision 36). priority change Medium → High approved 2026-12-13 (decision 35).

### VAL-02 (High): no experimental validation matrix (added 2026-12-13, review summary)

- **What:** create an experimental validation matrix. Link each modeled quantity to a physical measurement, test conditions, comparison metric, uncertainty and evidence location. Mark missing evidence explicitly.
- **Linked:** VAL-01 (the hardware campaign that fills it), VAL-04, VAL-05, INT-11.
- **Status (2026-12-14): matrix built in `4c8a5f0`; no evidence recorded, so the gap stays open.**
  - *File:* `data/validation/experimental-validation.csv`, one row per validation ID (MASS, GEOMETRY, AERO, MOTOR, SITE, RECOVERY, ATM, WIND, INIT, GYRO, ACCEL, SENSOR, AXIS, FIELD, THERMAL, BARO, GNSS, APOGEE, ACTUATOR, MC). Columns: linked ledger issues, quantity, reference measurement, test conditions, comparison metric, uncertainty sources, status (`Missing`, `Software checks only`, `Partial`, `Validated`), validated range, hardware ID, fit and validation session IDs, dataset, evidence path, measured uncertainty.
  - *Loader:* `config/simulation/rocketValidationMatrix.m` checks that the IDs are unique and cover every row of the uncertainty register (VAL-03), that each status is known, that no session is used both to fit and to validate one claim (VAL-05), and that a `Validated` row names its validation sessions, dataset, evidence path, measured uncertainty and range (VAL-04). It checks the metadata only, not the measurements. `runRocketMonteCarlo` writes `validation-matrix.csv` and saves it in `manifest.mat`. How to fill it: `docs/procedures/monte-carlo.md`, "Uncertainty and validation records".
  - *Contents at `41458d8`:* 19 IDs `Missing`, `MC` `Software checks only`; no hardware ID, session, dataset or evidence path anywhere.
  - *Checked 2026-12-14:* `testRocketMonteCarloConfidence` 19 of 19 (its `databaseCoversAllScales`, `evidenceCannotReuseFitSessions` and `validationNeedsEvidence` tests cover the loader); the tracked matrix loads against the default register.

### VAL-03 (High): temperature-error distributions are assumed (added 2026-12-13, review summary)

- **What:** the temperature model treats typical data-sheet magnitudes as population standard deviations. Each Monte Carlo draw takes every temperature coefficient (gyroscope and accelerometer bias and scale factor per axis, barometer) as a zero-mean normal with its `sensorSettings.m` magnitude as standard deviation (`config/simulation/rocketMonteCarloSettings.m`, `u.SensorThermalOffsetK`); the BMI088 data sheet (revision 1.9, Tables 4 and 5) gives typical values with no sign and no maximum.
- **Proposed action (review summary):** identify which distributions are assumed, measured or manufacturer-specified and document the basis for each.
- **Why it matters:** the assumed temperature profile alone moves the results: the default offset of 10 K instead of 20 K takes the `calibrated` coast attitude RMS from 4.85° to 2.92° (section A, "Temperature offset 10 K").
- **Linked:** SEN-21, VAL-01 (test T6).
- **Status (2026-12-14): basis recorded in `4c8a5f0`; no distribution is measured.**
  - *Register:* `config/simulation/rocketUncertaintyDatabase.m` holds the 45 default Monte Carlo scales (the one place to change them) and, with the campaign options, returns a register with one row per scalar component: units, draw type, distribution and support, dependence, source, evidence status and validation ID. Default register: 63 rows, 59 `Assumed` (source "Project assumption"), 3 `Model proxy` (field anomaly, NOAA WMM2025 error model), 1 `Literature proxy` (thrust misalignment, Le et al. 2021); a campaign override is marked "Overridden, unverified".
  - *Temperature:* with the initialized settings as second input, the register adds the gyroscope and accelerometer bias and scale-factor coefficients (BMI088 revision 1.9, Tables 5 and 4) and the barometer coefficient (an approximation of the MS5611 error band), each marked "magnitude as sigma assumed"; with no temperature dispersion they stay fixed at their signed nominal values. The documentation cites NIST TN 1297 §4 for the different treatment of a limit, an interval and a typical value.
  - *Still open:* which distribution each coefficient really has (test T6, VAL-01). Since decision 38 the temperature model and its draw are off by default, so the default flights do not depend on this assumption.

### VAL-04 (High): validated ranges undefined (added 2026-12-13, review summary)

- **What:** define each model's validated range and assumptions. Flag results that depend on extrapolation or on unvalidated operating conditions.
- **Linked:** VAL-02, INT-11, ENV-06 (weather-table range).
- **Status (2026-12-14): column added in `4c8a5f0`; no range defined.** Each validation ID has a `ValidatedRange` (all 20 `Unestablished` at `41458d8`), and `rocketValidationMatrix` refuses `Validated` without a range. Results are not yet flagged as extrapolated: the only range flag in `rocketMonteCarloAnalyze` is the "Exceeded Cd Mach limit" event, which predates this item; the weather-table limit is an assertion at initialization (ENV-06).

### VAL-05 (Medium): independent validation recordings (added 2026-12-13, review summary)

- **What:** reserve independent recordings for validation. Record sensor, session and run IDs so the team can verify that fitting and validation data do not overlap.
- **Linked:** VAL-01, VAL-02, SEN-18, SEN-21.
- **Status (2026-12-14): rule built in `4c8a5f0`; no recording exists yet.** The validation matrix (VAL-02) has `HardwareID`, `FitSessionIDs` and `ValidationSessionIDs` columns (globally unique session IDs separated by spaces), and `rocketValidationMatrix` rejects a session listed both for fitting and for validating one claim (`testRocketMonteCarloConfidence`, `evidenceCannotReuseFitSessions`). It does not check overlap across rows; the procedure asks for unique session IDs.

---

## B3. Navigation issues (subsystem approved; fix phase in progress)

**Fix phase, Navigation batch A (2026-12-01).** NAV-03, NAV-14/23 (gravity), NAV-17, NAV-21 (bias prior); NAV-15 closed. NavigationRocketPlant after it: ModelVersion 1.492, SHA-256 `6e95fd7f27b96d963b3de10dd63564c05bb797916ef9f6618a7bff44fef12e22` (only the MEKF `g0` line changed in the model).

*Re-baseline before batch A (BMI088 sensors, one fixed-seed run each, `nav_fullsim2.m`).* Stressed / calibrated: pad alignment 2.15° / 2.23°; attitude RMS boost 5.1° / 4.2°, coast 5.8° / 5.0°; boost velocity RMS 5.30 / 5.35 m/s with velocity NEES/3 6.7 / 7.7; coast velocity NEES/3 0.17 (σ_a now too large); barometer NIS 0.028; GNSS NIS 1.92. *Diagnosis (`pad_diag.m`):* the onboard degree-3 field points 2.41° away from the truth degree-13 field; the full-vector magnetometer update turns that into 2.2° of **tilt** (heading −0.1°), and the loose 3 m/s² bias prior absorbs the tilt (bias estimate ≈0.23 m/s² wrong per horizontal axis). In the boost, 17 g projected through that tilt is the 5 m/s velocity error, which is why the calibrated sensors did not help. The truth field block takes its degree from its own constant (13); its `order` constant is unconnected (ENV-11).

*After batch A.* `checkNavigation` 16 PASS, 0 FAIL, 10 INFO (22 s). Stressed / calibrated: pad alignment 4.83° / 0.44°; attitude at burnout 3.06° / 1.13°, at apogee 2.06° / 0.92°; attitude RMS boost 4.7° / 2.8°, coast 5.2° / 4.5°; boost velocity RMS 4.16 / 3.27 m/s with NEES/3 3.8 / 2.3; apogee altitude error +3.23 / +3.27 m (unchanged). The stressed pad alignment got worse: with the correct reference, the stressed magnetometer's own 3.1° direction error now tilts the attitude, and the tighter bias prior moves that into attitude rather than bias (degree 13 alone gave 3.05°). The calibrated attitude NEES/3 ≈ 0.1 shows the filter is now too pessimistic in attitude. Both point to NAV-32 (heading-only magnetometer update) as the next fix.

**NAV-32 trial (2026-12-01): heading-only magnetometer update, rejected for flight.**
- *Implemented* behind `MEKF.mag_heading_only` in the MEKF block: the measured field is rotated into NED and only the horizontal angle to the reference is fused (scalar update, H = e3ᵀ·C_nb). `checkNavigation` M1–M3: a 2° heading error is removed (residual 7e-11°), a reference tilted 2° changes the tilt by 2e-15° (vector mode: 1.48°), and tilt leaks into heading by 1.75° per degree (tan 60.4° = 1.76, deliberately not in H).
- *Full flights* (heading noise 0.03 / 0.06 / 0.10 rad): attitude at burnout 32 / 14 / 11° and at apogee 46 / 38 / 33° (stressed), 33 / 16 / 11° and 45 / 40 / 36° (calibrated), against 1–3° with the vector update. Pad alignment: calibrated 0.56 / 0.46 / 0.36° (vector 0.44°), stressed 5.8 / 5.7 / 5.6° (vector 4.8°).
- *Why:* after liftoff the accelerometer measures thrust and drag, not gravity, so the full-vector magnetometer is the only absolute tilt reference in flight. Without it, gyro errors (including the uncompensated g-sensitivity, NAV-30) drift the tilt, the drift leaks into the heading residual, and the heading update amplifies it. Heading-only suits aircraft, where the accelerometer provides tilt; not a rocket in free flight.
- *Consequence for the stressed pad error (4.8°):* it is the uncompensated magnetometer itself (1 µT hard iron ≈ 2.4° of heading, 1 % soft iron, 2° mounting), not the update structure: heading-only moved it into heading (5.6°) instead of removing it. Remedies: magnetometer calibration (the calibrated profile gives 0.44°; SEN-22 ellipsoid fit) or magnetometer bias/misalignment states or consider covariance (NAV-07).
- *State:* default `MEKF.mag_heading_only = false`; the default flights are bit-identical to batch A. The heading-only branch is kept, switched off (your decision 2026-12-01), with its tests M1–M3.

**NAV-30 (2026-12-01): gyro g-sensitivity compensation.** NavigationRocketPlant after it: SHA-256 `feb3f08233bdfabb62b64926dc9c634f2cf5e32e03cc55b3083fc9415103f9d1`.
- *Implemented:* the MEKF block subtracts `MEKF.gyro_gsens_matrix·(acc_b − ba)` from the measured rate once per step (`gyro_c`), so the propagation and the pad zero-rate update both use the compensated rate. Switch: `MEKF.gyro_gsens_compensation` in `mekfSettings.m` (default `true`); the block reads it directly, so an InitFcn override after `rocketPlantMain.m` also works. The matrix is set in `rocketPlantMain.m` from the active sensor profile (a stand-in for calibration test T3); in Monte Carlo the true matrix is drawn per run while the onboard copy stays nominal, so campaigns include the unit-to-unit residual.
- *Checks:* `checkNavigation` 20 PASS, 0 FAIL, 13 INFO. K1: at 15 g with a gyro that reads only G·f, attitude drift in 2 s is 0 with compensation and 3.06° without (|G·f|·2 s = 3.06°). K2: onboard matrix = profile matrix. The ideal-sensor tests (M, P, S, G2) run with compensation off.
- *Full flights:* with compensation off, both profiles are bit-identical to batch A. With it on, the pad gyro-bias estimate error drops from ≈0.06 °/s (the absorbed G·1 g) to 0.002 °/s, and 0.006 °/s at landing. Flight attitude barely changes: stressed burnout / apogee / coast RMS 3.06° / 2.06° / 5.15° → 3.10° / 2.14° / 5.06°; calibrated 1.13° / 0.92° / 4.48° → 1.13° / 1.29° / 4.35°; apogee altitude unchanged. The full-vector magnetometer already corrects the ≈1 °/s burn drift at 50 Hz, so the compensation is physically right but not a lever on attitude accuracy in this configuration.

**NAV-22 (2026-12-01): thrust-scaled accelerometer process noise.** NavigationRocketPlant after it: SHA-256 `7e0e2b81770a27ccccb33fa9a2ff35212fc1ba555b3d0e124efc276c85d0aab8`.
- *Implemented:* the accelerometer diffusion in the MEKF block is `sigma_a² + ((k·|f|)² + (c·|f|²)²)·tau` when `MEKF.acc_force_noise_enabled` (default `true`; the block reads it directly). `rocketPlantMain.m` sets k from the active profile (RSS of scale factor, mounting rotation and non-orthogonality: 0.0192 stressed, 0.0047 calibrated) and c = NonLinearity/FS (2.12e-5 per m/s²; ≈0.6 m/s² at 17 g, matching the measured calibrated axial boost error of 0.52 m/s²).
- *Checks:* `checkNavigation` 23 PASS, 0 FAIL, 13 INFO. Q1: one step from zero covariance gives exactly the expected isotropic velocity diffusion with the option on (9.56 (m/s)²/s at 150 m/s², stressed) and σ_a² with it off. Q2: k and c equal the profile formulas. The ideal-sensor tests run with the option off.
- *Tuning sweep* (both profiles; σ_a 1.0 / 0.3 / 0.1 with τ = 1 s, plus σ_a 0.1 with τ = 3 s; off = the NAV-30 runs):

  | | Off | σ_a 1.0, τ 1 s (default) | σ_a 0.3, τ 1 s | σ_a 0.1, τ 1 s |
  |---|---|---|---|---|
  | Stressed boost velocity RMS / NEES/3 | 4.17 / 3.76 | 3.75 / 0.73 | 3.78 / 0.84 | 3.79 / 0.87 |
  | Stressed boost position NEES/3 | 9.1 | 4.9 | 4.9 | 5.0 |
  | Stressed coast position NEES/3; apogee attitude | 7.5; 2.1° | 7.4; 2.1° | 11.8; 3.9° | 16.4; 3.0° |
  | Calibrated boost velocity RMS / NEES/3 | 3.26 / 2.27 | 3.19 / 1.55 | 3.04 / 2.81 | 3.04 / 3.59 |
  | Calibrated coast position NEES/3; apogee attitude | 7.5; 1.3° | 7.5; 1.3° | 12.2; 5.2° | 18.4; 4.2° |

  τ = 3 s with σ_a = 0.1 was no better (boost velocity NEES/3 0.44 / 1.63, coast position 15 / 18). Default kept: on, σ_a = 1.0, τ = 1 s; coast and apogee results are unchanged from NAV-30.
- *Open:* coast velocity stays pessimistic (NEES/3 0.15). Lowering σ_a fixes that but makes coast position overconfident, because σ_a currently also absorbs the correlated GNSS error fused as white (NAV-12). Revisit σ_a after NAV-12. **Revisited with NAV-12 below: σ_a = 0.3.**

**NAV-12, NAV-11 and σ_a (2026-12-01): correlated GNSS error, barometer noise, base accelerometer noise.** NavigationRocketPlant after it: SHA-256 `d5146afa34eeb053e994594d974722ee4d0d94120a9af922634aaca7a3bd2e96`.
- *NAV-12 implemented:* in the GNSS update the correlated share ρ of each reported fix variance is multiplied by M = 1 + 2Σ_{k<N}(1 − k/N)φ^k (φ = e^(−Ts/τ), N = window/Ts) when `MEKF.gnss_correlated_enabled` (default `true`; the block reads it directly). M is the exact factor that makes N fused fixes carry the true variance of an N-fix average of the receiver's Gauss–Markov error; `rocketPlantMain.m` computes M and ρ (0.65 per axis) from `GNSSConfig` and `MEKF.gnss_correlated_window` (default 3 s → M = 29.5). The reported sigma keeps scaling the result, so receiver quality windows still work. Error-state augmentation (3 Gauss–Markov states) was not chosen: the 16-state layout is hard-coded in the block, helpers, model ports, logs and tests.
- *NAV-11 retuned:* `sigma_baro_p` 10 → 5 Pa (sensor per-sample noise: 1.2 Pa white with 5 Pa pink) and `baro_scale_pressure_model_sigma` 30 → 8 Pa (profile residual ≈0.8 m). Neutral for accuracy and vertical NEES. The pressure NIS stays ≈0.13–0.2 because the pink noise is slow and the filter follows it, so NIS is not a valid consistency check for this measurement; the vertical position NEES is.
- *σ_a* 1.0 → 0.3 (enabled by NAV-12).
- *Tuning method:* a scratch Monte Carlo NEES harness (`mc_nees.m`): 10 dispersed runs (weather, airframe, motor and sensor errors drawn by `rocketMonteCarloSample`, the same draws for every configuration), ignition + 30 s, per-run NEES/3 by phase with vertical (1 dof) and horizontal (2 dof) position NEES. Calibrated-profile campaigns pass the snapshot through `options.NominalVariables`, because the runner has no sensor-profile option.
- *Results (10-run means; stressed / calibrated):*

  | | Before (white GNSS, baro 10/30, σ_a 1) | After (3 s window, baro 5/8, σ_a 0.3) |
  |---|---|---|
  | Coast vertical position NEES (1 dof) | 5.19 / 5.25 | 1.05 / 1.16 |
  | Coast horizontal position NEES/2 | 2.55 / 2.57 | 0.38 / 0.42 (pessimistic) |
  | Boost position NEES/3 | 1.34 / 1.84 | 0.31 / 1.26 |
  | Apogee attitude error, RMS over runs | 9.8° / 6.8° | 4.8° / 3.8° |
  | Coast attitude RMS | 6.0° / 3.9° | 4.7° / 2.2° |
  | Apogee altitude error, RMS of absolute values | 1.88 / 1.88 m | 1.91 / 1.87 m (unchanged) |
  | Coast position RMS | 2.27 / 2.27 m | 2.37 / 2.42 m (+4–7 %) |
  | Coast velocity NEES/3 | 0.14 / 0.13 | 0.13 / 0.08 (still pessimistic) |

  Sweep (stressed): windows 1 / 2 / 5 s gave vertical NEES 1.41 / 0.91 / 0.50; σ_a 0.1 made vertical NEES 2.0. Apogee altitude accuracy is set by the per-run GNSS slow error (two of ten runs at +3–4 m), which no tuning removes. The nominal single-seed flights move the same way for consistency (coast position NEES/3 7.4 → 1.6–1.8) but this seed's coast position RMS rose 4.1 → 4.8 m.
- *Checks:* `checkNavigation` 26 PASS, 0 FAIL, 13 INFO. W1: M equals the brute-force variance ratio of an N-fix Gauss–Markov average (29.507). W2: one GNSS update applies exactly the inflated R per axis with the option on (33.2 / 33.2 / 132.7 m² for reported 1.3 / 1.3 / 2.6 m) and the reported variance with it off.
- *Open:* attitude is still pessimistic in the calibrated profile (NEES/3 ≈ 0.06; `sigma_mag`/`sigma_g`, NAV-07); coast velocity pessimistic; the Monte Carlo NEES harness is a scratch tool (making it a tracked check would close the rest of NAV-17); the Monte Carlo runner has no sensor-profile option.

**NAV-09 (2026-12-01): launch detection and initial attitude from sensors.** NavigationRocketPlant after it: SHA-256 `8a07fc7fcf108a95010006724335cc321f938f381a6d1fdb6e014272121cc06b`.
- *Launch detection:* a new `Navigation/State Estimation/Launch Detector` MATLAB Function block (state [launched; consecutive count; detection time] fed back through the `Launch Detector State` Unit Delay) replaces `Compare To Constant` on the MEKF's `use_acc_tilt`, `estimate_bias` and `zeroUpdate` inputs. The pad updates pause from the first step with |f| above `MEKF.launch_detect_threshold` (1.5 g), resume if the excursion ends before `launch_detect_samples` (5) steps, and launch latches after them; nothing is detected before `launch_detect_min_time` (5 s). At rest the measured specific force stays at 1 g until the vehicle moves, so the pad updates stay valid until motion. `MEKF.launch_detect_enabled = false` restores the truth-time switch (`t < stationaryTime`) inside the same block.
- *Threshold choice (IREC, nominal seed):* the measured force exceeds 2 g only about 0.1 s after liftoff. With 2 g and latch-only switching, the zero-velocity update held the moving rocket until 50.52 s (true liftoff 50.34 s) and boost velocity NEES/3 reached 91–95; pausing at the first step above 2 g gave 4.9–5.2; 1.5 g with the pause gives 1.05 (stressed) and 1.87 (calibrated), with the latch at 50.46–50.48 s.
- *Initial attitude:* with `MEKF.init_attitude_from_sensors = true` (default) `rocketPlantMain.m` sets `q0` to the zero quaternion, and the MEKF then does a TRIAD coarse alignment from its first accelerometer (tilt) and magnetometer (heading) samples (`functions/aux_MEKF/mekfCoarseAlignment.m`, Shepperd inverse of `quatToDcm`). `false` restores the true initial attitude. `rocketMonteCarloSample.m` keeps the zero quaternion instead of perturbing it.
- *Checks:* `checkNavigation` 32 PASS, 0 FAIL, 13 INFO. L1: TRIAD recovers 50 random attitudes to 3e-14°. L2: the MEKF's first step from the zero quaternion lands on the true attitude (7e-16°). L3: launch latched at 10.08 s for a sustained 3 g from 10.00 s, pad updates paused from 10.00 s; a 3-sample spike pauses and resumes; a spike before the minimum time is ignored; with detection off the output equals `t < stationaryTime`. L4: `q0` is the zero quaternion.
- *10-run Monte Carlo, legacy (truth switch, true q0) → B4, stressed / calibrated:* pad-end attitude error 2.99° → 3.46° / 0.93° → 0.93° (the honest cost of starting from sensors); boost velocity NEES/3 0.25 → 0.40 / 0.96 → 1.15; boost position NEES/3 0.31 → 0.34 / 1.26 → 1.61; coast vertical NEES 1.05 → 1.04 / 1.16 → 1.17; apogee altitude error RMS 1.91 → 1.92 m / 1.87 → 1.86 m; apogee attitude RMS 4.83° → 4.90° / 3.84° → 3.82°. The realism costs nothing measurable in flight.
- *Note:* `use_acc_tilt` is still driven by the same signal as `zeroUpdate`, so the tilt branch stays unreachable (NAV-10).

**NAV-31 (2026-12-01): `Navigation.slx` is a legacy replay model (your decision).**
- *What it is:* it replays `flight_data_corrected.csv` (a RocketPy trajectory) through its own copy of the Sensors subsystem and an older 15-state MEKF (GNSS velocity input, no barometric scale state, onboard IGRF degree 3, constant gravity, truth-time switch at `stationaryTime = 50`, true initial attitude from the CSV). Its init script is `main.m`.
- *Decision:* the Navigation fixes (NAV-03, -09, -14/23, -22, -30, -32 option, -12, -11) are not ported; GNC analysis uses `RocketPlant/NavigationRocketPlant.slx`. `main.m` now carries a header note and prints the warning `Navigation:LegacyModel` at every initialization.
- *Shared settings:* it still reads `sensorSettings.m` (PostLoadFcn) and `mekfSettings.m` (`main.m`), so retuned values (`sigma_a` 0.3, `sigma_baro_p` 5 Pa, `sigma_bg` 3e-6, BMI088 sensors) reach its older filter, which was never tuned with them. Its Sensors copy received the SEN-07 and SEN-15 block fixes (applied to both models), so only its MEKF lags.
- *State checked:* it still simulates. A 120 s run (model StopTime is 300 s) with a scratch copy of `main.m` completed with finite Navigation outputs in 99 s. The scratch copy dropped `main.m`'s first lines, which call `satk_initialize` and `shareMATLABSession` from a personal toolkit folder; on another machine those lines fail, so `main.m` only initializes on the author's setup.

**NAV-10 (2026-12-01): accelerometer attitude only on the launch pad (your decision).** NavigationRocketPlant after it: SHA-256 `2212dc2aa56e590cd64884b8836ad77d0065a0ac0ca9dadae2f83bbe27621fe7`.
- *Study first (scratch `nav10_tilt.m`, one fixed-seed IREC flight per profile).* For each step after launch: does the old gate (|f − ba| within 25 % of g) open, and how far is the measured force from the true "up" direction, i.e. the tilt error a gravity-direction update would inject?

  | Phase | Gate open | Injected error, median / 95 % (stressed; calibrated) | Current tilt RMS (stressed / calibrated) |
  |---|---|---|---|
  | Boost | 1 % | 7.7° / 7.7°; 6.2° / 6.3° | 3.3° / 0.9° |
  | Coast | 12 % (136 steps, 1.6–4.3 s after burnout) | 172° / 176°; 173° / 174° | 3.2° / 1.4° |
  | Drogue descent | 99.7 % | 2.6° / 4.1°; 0.5° / 2.5° (max 43–45° at opening) | 3.6° / 1.0° |
  | Main descent | 97 % | 2.6° / 2.7°; 0.4° / 0.5° | 3.2° / 0.8° |

  In coast the drag deceleration passes through 1 g while pointing toward the tail, so any wiring that opened the branch after launch would have tried to flip the attitude by ≈ 170°. Under parachute a steady-descent update would gain under 1°, limited by the accelerometer's own error, and nothing downstream uses descent attitude.
- *Implemented:* the flight branch, its `sigma_acc_tilt`/`acc_gate` reads and the `use_acc_tilt` input are removed from the MEKF block (24 inputs, from 25). The Launch Detector's `stationary` output still drives `estimate_bias` and `zeroUpdate`. The stationary update (`ZeroUpdateKalmanFilter`, accelerometer tilt and bias with `sigma_acc_b`) is unchanged and is now the only use of the accelerometer for attitude. Edit by script (`edit_nav10.m`): only the lines into MEKF inputs 16–25 were removed and re-added by name, and each kept its source. Model contents: only the MEKF code changed among the 28 code blocks; `State Estimation` has one line fewer. `mekfSettings.m` keeps `sigma_acc_tilt` and `acc_gate`, labelled as read only by the legacy `Navigation.slx` (NAV-31).
- *Checks:* `checkNavigation` 35 PASS, 0 FAIL, 12 INFO. The D1 info row is replaced by A1 (no `use_acc_tilt` input), A2 (flight mode: an accelerometer reading tilted 10° moves the attitude by 0°) and A3 (pad mode: the same reading moves it 9.37°). The positional MEKF calls in `checkNavigation` and `checkBaroScaleIntegration` drop the argument.
- *Full flights:* both profiles are bit-identical to before (17,501 steps of attitude and bias, 0 warnings), as expected for a branch that never ran.
- *Pad-phase end: decided 2026-12-01, keep 1.5 g (your decision, after the study and Monte Carlo below).* The pad updates, including this accelerometer attitude update, stop at the first step above the 1.5 g launch threshold; the last pad update is at 50.36 s (stressed) / 50.38 s (calibrated). Ignition is at 50.00 s and truth liftoff at 50.34 s, so they continue 0.34 s into the motor burn with the rocket still held, plus 2–3 steps of actual motion.
- *Pad-end study (scratch `nav_padend.m`, one fixed-seed run per profile to 90 s; run-time overrides).* A = current (1.5 g); B = pad updates stop at ignition (`launch_detect_enabled = false`, i.e. an ignition signal); C = 1.1 g threshold. Tilt error, stressed / calibrated:

  | Instant | A (1.5 g) | B (ignition) | C (1.1 g) |
  |---|---|---|---|
  | Last pad update | 50.36 / 50.38 s | 49.98 s | 50.32 s (just before liftoff) |
  | 50.32 s (rocket held, motor burning) | 2.94° / 0.71° | 3.07° / 0.83° | 2.94° / 0.71° |
  | 50.36 s / 50.38 s (A still updating while moving) | 2.55° / 0.93° | 2.29° / 0.25° | 2.27° / 0.26° |
  | 50.46 s | 2.62° / 0.52° | 2.58° / 0.40° | 2.57° / 0.35° |
  | Burnout | 2.54° / 0.63° | 2.52° / 0.61° | 2.53° / 0.61° |
  | Apogee | 3.74° / 2.42° | 3.73° / 2.43° | 3.73° / 2.43° |

  Between ignition and liftoff the true specific force stays at 1.00 g and exactly vertical (no motor vibration in the plant, SEN-17), so continuing the pad updates through the hold is valid: A and C are identical there and B, which stops early, differs only within the estimate's step-to-step jitter (0.2–0.4° from the 50 Hz magnetometer update). The only harmful part is A's 2–3 updates after liftoff: the measured force is already 1.1–1.5 g and 0.5–1.6° off vertical, the stationary update treats it as gravity, and the calibrated tilt jumps 0.25° → 0.93° with the velocity forced to zero (0.12 m/s error). The magnetometer removes it within about 0.1 s; at burnout the cases agree within 0.03° and at apogee within 0.01°. Boost attitude RMS (4.36–4.48° / 1.50°), apogee altitude error (+2.94–2.95 / +3.01–3.05 m) and boost velocity NEES/3 (1.00–1.12 / 1.77–2.07) differ within single-seed variation. C ends the pad phase at liftoff without an ignition signal; its risk is a false latch from a pad disturbance above 1.1 g for 0.1 s (a bump, wind, ignition vibration), which would end the pad alignment early.
- *Pad-end Monte Carlo (scratch `mc_padend.m`/`run_padmc.m`, a copy of `mc_nees.m` with pad-end metrics; 10 dispersed runs per profile, the same draws for A, B and C, ignition + 30 s; no failures).* Means over runs, stressed / calibrated:

  | Metric | A: 1.5 g (current) | B: stop at ignition | C: 1.1 g |
  |---|---|---|---|
  | Last pad update minus liftoff | +0.04 s (2 steps) | −0.36 s | −0.02 to 0 s |
  | Launch latched minus liftoff | +0.14 s | — | +0.10 s; no early latch in 20 runs |
  | Velocity error at the last pad update | 0.09 / 0.09 m/s | 0 | 0.002 / 0.002 m/s |
  | Tilt at the last pad update | 1.83° / 0.59° | 1.94° / 0.49° | 1.90° / 0.44° |
  | Peak attitude error, liftoff to +0.2 s | 3.65° / 1.19° | 3.77° / 1.26° | 3.71° / 1.20° |
  | Attitude at burnout | 4.50° / 1.40° | 4.52° / 1.38° | 4.50° / 1.44° |
  | Attitude at apogee | 3.79° / 3.05° | 3.80° / 3.06° | 3.79° / 3.06° |
  | Apogee altitude error | +0.50 / +0.55 m | +0.53 / +0.58 m | +0.53 / +0.58 m |
  | Boost velocity RMS | 2.40 / 1.96 m/s | 2.43 / 1.97 m/s | 2.44 / 2.01 m/s |
  | Boost velocity NEES/3 | 0.40 / 1.15 | 0.25 / 0.96 | 0.27 / 1.17 |
  | Boost position NEES/3 | 0.34 / 1.61 | 0.31 / 1.26 | 0.40 / 2.00 |

  Flight attitude and apogee are the same in all three cases (burnout within 0.05°, apogee within 0.01° and 0.03 m; the run-to-run spread of apogee attitude is 0.4–11.9°). C does what it is meant to: the pad updates end at or one step before liftoff in all 20 runs, the 0.09 m/s velocity error that A's moving-step updates create disappears, and the calibrated pad-end tilt is lower (0.44° vs 0.59°, lower in 7 of 10 runs). Its costs are small but systematic: calibrated boost velocity RMS +0.055 m/s (higher in all 10 runs) and boost position NEES/3 1.61 → 2.00 (stressed 0.34 → 0.40); the cause was not isolated. B's lower boost NEES is not a better estimate: 0.36 s of unaided propagation on the pad grows the covariance while the rocket is still. The plant has no pad disturbances or motor vibration, so C's false-latch risk is untested; the latch only stops the pad updates from resuming (they already pause at the first step above the threshold), so raising `launch_detect_samples` would reduce that risk without moving the end of the pad updates.

**NAV-18 (2026-12-01/02): onboard calibration correction before the MEKF.** NavigationRocketPlant after it: SHA-256 `cb85ff6bb792666b9243acde3584de859621a8cceaf69eca077188f11c3990ce`.
- *Block:* a `Calibration Correction` MATLAB Function block in `Navigation/State Estimation` between the inports `gyro_b`, `acc_b`, `mag_b` and their consumers (MEKF inputs 2, 3, 5 and the Launch Detector's force input), inserted and rewired by script (`edit_nav18.m`, each connection verified). It calls `functions/aux_MEKF/navCalibrationCorrect.m`, the per-sample form of `imuCalibrationApply`: accelerometer f = K\(y − b) with the quadratic term inverted per axis, gyro w = K\(y − b − G·f), magnetometer B = K\(y − b), then a rotation into the body frame (T8). No temperature model.
- *Parameter* `NavCalibration` (`navCalibrationIdentity`: Enabled, Mode 0/1/2, Acc, Gyro, Mag, Rotation, Uncertainty). It must be numeric or logical only: a text field cannot be a run-time block parameter ("Unable to map parameter ... to a run-time parameter"), so the text description is the separate variable `NavCalibrationInfo`.
- *Source,* `settings/navCalibrationSettings.m` run by `rocketPlantMain.m`, chosen with `NavCalibrationSource`: `'none'` (default: Enabled false, raw samples pass through unchanged), `'file'` (`NavCalibrationFile`: a ready `NavCalibration`, or `cal` + `report` from `runImuCalibration`, optional `calMag` and `bodyRotation`, through `imuNavigationCalibration`), `'simulated'` (`imuSimulatedBenchCalibration`: simulated T2/T3/T4 session of the active sensors with `runImuCalibration`, then T10 with the up direction from the calibrated accelerometer; about 12 s). In Monte Carlo (`rocketMonteCarloSample`) every dispersed sensor set gets its own simulated calibration; the seed is drawn after all other draws, and nothing is drawn in the other modes. `runRocketMonteCarlo` passes `NavCalibration` (archived snapshots without it get the disabled default); `checkNavigationMonteCarlo` has a `Calibration` option.
- *Interplay:* with the correction on and a non-zero G, `rocketPlantMain.m` switches off the MEKF's own g-sensitivity compensation (NAV-30). The MEKF error budget (k of NAV-22, k of NAV-07 B, the accelerometer-bias prior of NAV-21) comes from the calibration's standard uncertainties, **each floored at the `calibrated` profile value** (your decision): a bench (Type A) uncertainty covers noise only. With the uncertainties alone (k_acc 0.00042 instead of 0.0047) the boost was overconfident: velocity NEES/3 2.25, position 3.25 (10 runs). The thrust-scaled term had also been covering tilt-induced boost errors (1° of tilt projects 17 g into about 3 m/s²).
- *Checks:* `checkNavigation` 45 PASS, 0 FAIL, 12 INFO: N1 the correction inverts the models to 5e-16; N2 equals `imuCalibrationApply` to 7e-17; N3 disabled = raw samples, bit for bit; N4 wiring; N5 default off with the MEKF compensation on, a file calibration loads and switches it off; N6 tiny calibration uncertainties give exactly the profile floor (k_acc 0.00471, k_gyro 0.00141, prior 0.0502 m/s²). With the correction off, `checkNavigationMonteCarlo` matches both existing baselines exactly (worst deviation 0).
- *End to end (`checkNavigationMonteCarlo`, stressed profile + `'simulated'`, 10 runs, each IMU calibrated on its own simulated bench):* 10 PASS, 0 FAIL; new baseline `tests/baselines/navigation-montecarlo-stressed-simulated.json`. Means over runs:

  | | Stressed, no correction | Stressed + simulated calibration | `calibrated` profile |
  |---|---|---|---|
  | Attitude at ignition / burnout / apogee | 3.46° / 4.58° / 3.45° | 0.60° / 1.16° / 1.78° | 0.93° / 1.36° / 1.61° |
  | Coast attitude RMS | 4.84° | 1.63° | 1.55° |
  | Boost velocity RMS | 2.51 m/s | 1.91 m/s | 1.92 m/s |
  | Apogee altitude error RMS | 1.92 m | 1.85 m | 1.86 m |
  | Boost velocity / position NEES/3 | 0.42 / 0.35 | 1.09 / 1.50 | 1.16 / 1.61 |

  A simulated calibration of these sensors delivers what the `calibrated` profile assumes, so its placeholders are realistic for attitude and navigation accuracy (not for every individual term: the bench residuals are 10–100× below them, see SEN-20/F rows). The attitude covariance stays pessimistic in every calibrated configuration (NEES/3 ≈ 0.04–0.10): `sigma_g` and `sigma_mag` were tuned for uncalibrated sensors (NAV-07 follow-up).
- *Open:* ~~magnetometer columns in `runImuCalibration`~~ (done 2026-12-02, below); a temperature input for the thermal model; a measured Type B budget to replace the floor; ~~retuning the attitude noise for calibrated sensors~~ (NAV-07 follow-up, 2026-12-02).

**NAV-18 / SEN-22 (2026-12-02): the magnetometer calibration (T10) from a real bench log.** Before, `imuMagCalibrate` was tested (`checkImuCalibration` H), but the log reader had no magnetometer columns, so a real T10 log could not reach it and `'file'` mode never received a magnetometer correction from the tool. Tool change only: the model, the MEKF and the default simulated calibration are untouched.
- *Log format:* `imuLogRead`/`imuLogWrite` read and write optional `mx, my, mz` [T]; `MagUnit` `'T'`/`'uT'`/`'nT'`/`'gauss'`/`'mgauss'`/`'counts'` (LIS3MDL ranges 4–16 gauss, default 16 = 1711 LSB/gauss as `Sensor.Mag.Sensitivity`, or `MagSensitivity`); `MagAxisMap` for the magnetometer chip (it does not follow the BMI088 `AxisMap`); rows without a reading stay NaN; `Columns.MagTime` interpolates a separate magnetometer time base onto the log times. Duplicates, time windows and the gyro time base carry the magnetometer along.
- *Simulation:* `imuCalibrationSimulateLog` option `MagField` (NED, T) simulates `Sensor.Mag` through the same positions and turns with its own seed; `runImuCalibration` passes `Simulation.MagField` (default none).
- *Reduction (`runImuCalibration`):* when the log, or a separate T10 log in `config.Mag.Log`, has magnetometer data, the mean field of each static interval and the calibrated accelerometer's up direction go to `imuMagCalibrate`; `config.Mag.FieldMagnitude` is required (the tool stops rather than assume a field), `config.Mag.Inclination` enables the 0.5° check. Ten acceptance rows: intervals, field-direction coverage and one-sidedness (project heuristics: 3 λ_min ≥ 0.3, |mean| ≤ 0.5), inclination, χ²/dof (a-posteriori refit above 2), |B| residual, rotation to the accelerometer frame (INFO), and the offset / soft iron / alignment expanded uncertainties against 0.2 µT / 0.2 % / 0.2°. Outputs: `report.Magnetometer`, suggested `calibrated`-profile magnitudes and correction parameters, `calMag` in `<Name>.mat`, which `navCalibrationSettings.m` already loads. `imuMagCalibrate` now also returns `CovarianceK` (9×9, for the soft-iron uncertainty) and `Std.Inclination`.
- *Checks:* `checkImuCalibration` 56 PASS, 0 FAIL, 28 INFO (from 45/0/28). New group I: adding the magnetometer leaves T2–T4 bit-identical (I1); simulated session T10 within 2.9σ, residual soft iron 0.07 %, rotation 0.03°, inclination 0.03° (I2, I2a); the saved `calMag` corrects 500 new orientations to 0.10° (I3); ten acceptance rows, no FAIL (positions 51, coverage 0.79, one-sidedness 0.46, χ²/dof 3.99 FLAG from the 100 nT pink noise; U offset 0.023 µT, soft iron 0.11 %, alignment 0.051°) (I4); CSV round trip to 1e-11 (I5); no field magnitude → stop, `Enabled = false` → skipped (I6); raw counts with a chip axis map, a reading every 5th row, empty cells or a separate time column, read to the LSB (I7) and calibrated within 1.8σ of full rate (I7a); separate T10 log within 1.6σ, rotation 0.10° (I8); `NavCalibrationSource 'file'` loads the saved magnetometer K and offset (I9). The NAV-18 `'simulated'` calibration (`imuSimulatedBenchCalibration`, seed 3) is bit-identical between the committed and the new tools, so the Monte Carlo baselines stand; `checkNavigation` 52 PASS, 0 FAIL, 13 INFO (unchanged).
- *Open:* a real T10 session; the bench field from IGRF/WMM at the bench is the user's input (no onboard IGRF call in the tool); `imuSimulatedBenchCalibration` still builds its T10 means directly (unchanged on purpose).

**NAV-17 (2026-12-01): tracked Monte Carlo consistency and regression check.** `tests/checkNavigationMonteCarlo.m`, the tracked form of the scratch harness behind the NAV-12, NAV-11, `sigma_a`, NAV-09, NAV-10 and NAV-07 tuning.
- *What it does:* builds each profile's nominal snapshot (`rocketPlantMain.m` in a function workspace), lets `runRocketMonteCarlo` draw N dispersed cases (fixed seed 20261014: weather, airframe, motor, sensor errors), flies each to ignition + 30 s in normal mode through `SimulationInput` (the model is never saved; Simulink cache in a temporary folder; path, folder and base workspace restored), and computes per run: NEES per dof by phase (boost and coast attitude, velocity and position; coast vertical and horizontal position), accuracy (boost velocity RMS; coast attitude, velocity, position and vertical RMS; apogee altitude and attitude error; attitude at burnout and ignition), GNSS and barometer NIS, launch-detection latency.
- *Checks:* N1 all runs complete; C1 mean NEES per dof ≤ 2 for each phase and state (the proposed criterion of section D, item 11), with C2 listing pessimistic values (< 0.5) as INFO; L1 no launch latched before liftoff (L2 latency, INFO); A1 accuracy and NIS (INFO, no requirement yet); R1 every metric mean within 0.01 + 2 % of the baseline `tests/baselines/navigation-montecarlo-<profile>.json` (JSON because `*.mat` is git-ignored). `UpdateBaseline = true` rewrites the baselines after an intended change; each baseline records the commit, model SHA-256, seed and MATLAB version.
- *Verification:* a 2-run smoke test reproduced the first two runs of the NAV-07 `sigma_g` 0.1 campaign exactly (zero difference on every common metric, both profiles). Baselines written from 10 runs per profile (commit `2d68f1b`, model `6d4998fb…`); a second full run against them: R1 worst deviation 0, **11 PASS, 0 FAIL, 14 INFO per profile**, about 14 min with the two profiles in parallel MATLAB sessions.
- *Current values (10 runs, stressed / calibrated):* NEES per dof boost attitude 1.27 / 0.10, velocity 0.42 / 1.16, position 0.35 / 1.61; coast attitude 1.29 / 0.07, velocity 0.15 / 0.08, position 0.61 / 0.68, vertical 1.04 / 1.17, horizontal 0.40 / 0.43. Pessimistic (< 0.5): 4 per profile (stressed: boost velocity and position, coast velocity, horizontal position; calibrated: attitude in both phases, coast velocity, horizontal position). Launch latched 0.14 s after liftoff, never before.
- *Scope:* boost and coast only (descent and landing are not flown, NAV-16); one vehicle configuration (IREC); 10 runs give an indicative mean, not a tight confidence interval (PA-09). This covers the Navigation part of PA-11 (golden regression baselines).

**NAV-07 study (2026-12-01): what drives the attitude error.** Single fixed-seed IREC runs to ignition + 30 s per profile (scratch `nav07_probe.m`), with run-time overrides; the prototypes are scratch copies of the model (`NRP07.slx`, `NRP07b.slx`), and the repository model was not changed (SHA-256 checked). Attitude error in degrees, stressed / calibrated; RMS over the boost and coast; coast NEES/3:

| Case | Pad end | Burnout | Apogee | Boost RMS | Coast RMS | Coast NEES/3 |
|---|---|---|---|---|---|---|
| Current (`sigma_g` 0.2 rad/√s) | 5.93 / 0.44 | 2.79 / 1.38 | 4.53 / 4.39 | 4.57 / 1.44 | 3.81 / 2.61 | 1.36 / 0.074 |
| Ideal magnetometer (no hard/soft iron, no mounting) | 1.27 / 0.25 | 5.20 / 1.49 | 7.35 / 4.76 | 2.75 / 1.43 | 4.17 / 2.52 | 0.046 / 0.036 |
| Ideal gyro (no scale factor, cross-axis, package rotation) | 5.93 / 0.44 | 5.96 / 1.22 | 2.73 / 4.25 | 4.38 / 1.38 | 6.14 / 2.70 | 1.43 / 0.074 |
| No IMU board rotation | 4.29 / 0.44 | 2.92 / 1.38 | 3.92 / 4.39 | 4.02 / 1.44 | 4.01 / 2.61 | 1.40 / 0.074 |
| All three ideal | 0.69 / 0.25 | 1.06 / 1.20 | 4.54 / 4.60 | 1.68 / 1.36 | 2.56 / 2.59 | 0.036 / 0.036 |
| `sigma_g` 0.05 | 5.92 / 0.42 | 2.31 / 1.72 | 2.55 / 0.99 | 4.62 / 2.33 | 4.69 / 1.58 | 2.88 / 0.14 |
| `sigma_g` 0.01 | 6.03 / 0.47 | 11.4 / 4.69 | 14.3 / 1.16 | 6.39 / 3.31 | 19.9 / 2.47 | 40 / 1.17 |
| Prototype: rate-scaled gyro noise, `sigma_g` 0.05 | 5.92 / 0.42 | 2.64 / 1.67 | 1.92 / 0.98 | 4.66 / 2.31 | 3.66 / 1.57 | 2.38 / 0.14 |
| Prototype: rate-scaled noise + trapezoidal step, `sigma_g` 0.05 | 5.92 / 0.42 | 2.72 / 0.72 | 2.41 / 1.09 | 4.60 / 0.59 | 3.28 / 0.93 | 2.36 / 0.13 |
| Prototype: rate-scaled noise + trapezoidal step, `sigma_g` 0.01 | 6.03 / 0.47 | 2.67 / 0.52 | 3.34 / 1.51 | 4.69 / 0.51 | 4.25 / 1.85 | 3.27 / 0.37 |
| All three ideal + rate-scaled noise + trapezoidal step, `sigma_g` 0.01 | 0.65 / 0.15 | 0.28 / 0.22 | 0.63 / 0.42 | 0.55 / 0.22 | 0.72 / 0.49 | 0.083 / 0.058 |

- *`sigma_g` is the main lever.* 0.2 rad/√s is about 800× the BMI088 white noise, so the attitude uncertainty grows ≈ 1.6° per 0.02 s step and the full-vector magnetometer sets the attitude almost directly each step (pad step-to-step jitter 0.37–0.38°). The covariance in coast is ≈ 24° (1σ, all axes), which is why the calibrated NEES/3 is 0.07. Lowering `sigma_g` alone diverges the stressed profile (14° at apogee with 0.01).
- *Why it had to be large.* The vehicle spins up to 577°/s in the burn (245°/s mean in coast). (1) The strapdown rotates by the end-of-step rate (NAV-13): over a spin-up to 10 rad/s that leaves ≈ ½·dt·Δω ≈ 5.7° of roll error, most of it about an axis close to the field direction (inclination 60°), which the magnetometer cannot see. (2) Gyro scale factor and cross-axis error times the roll rate: 1 % × 245°/s ≈ 2.5°/s (stressed), 0.25°/s (calibrated). Only a large `sigma_g` lets the magnetometer absorb both; even with ideal sensors the current filter is 4.5–4.6° off at apogee.
- *Prototypes.* A trapezoidal step (mean of the previous and current corrected rate) removes (1): calibrated boost RMS 2.3–3.4° → 0.5–0.6° at low `sigma_g`. A rate-scaled term `sigma_g² + (k·|ω|)²·τ` (k = RSS of the profile's gyro scale factor and cross-axis error, τ = 1 s, the gyro analogue of NAV-22) covers (2); it matters for the stressed profile (apogee 2.55° → 1.92° at 0.05). Together, calibrated: apogee 4.39° → 1.09°, coast RMS 2.61° → 0.93°, boost RMS 1.44° → 0.59° at 0.05; with ideal sensors 0.4–0.7° everywhere.
- *The stressed profile is limited by its sensors, not the filter.* The magnetometer causes the pad error (5.9° → 1.3° when ideal), the IMU board rotation adds 1.6° (a fixed IMU-to-body offset that only body alignment, calibration test T8, removes), and the boost error stays ≈ 4.6° whatever the tuning. Its remedies are calibration: magnetometer ellipsoid fit (SEN-22, not in the calibration procedure yet), body alignment applied to the estimate, gyro scale factor (T4).
- *Caveats.* One seed per case; the profile signs are fixed, so error contributions partly cancel or add (e.g. "ideal magnetometer" is worse at apogee). The NEES stays pessimistic in the calibrated profile (0.13 at 0.05, 0.37 at 0.01). A 10-run Monte Carlo would be needed to choose `sigma_g`.
- *Options (for your decision):* (A) trapezoidal rate integration in the MEKF, needing the previous corrected rate as an explicit Unit Delay state; (B) rate-scaled gyro process noise with k from the profile; (C) retune `sigma_g` (≈ 0.01–0.05) after A and B by Monte Carlo; (D) calibration side for the stressed profile (magnetometer ellipsoid fit, body alignment, gyro scale factor). **Your decision: B, C and D; A not adopted.**

**NAV-07 B, C, D (2026-12-01).** NavigationRocketPlant after it: SHA-256 `6d4998fb4fe6c440fb4e7c5c7030e653edf92ed124fe4d7bfbe38bfa705c762f`.
- *B, rate-scaled gyro process noise.* The MEKF block's gyro diffusion is `sigma_g² + (k·|ω|)²·τ` when `MEKF.gyro_rate_noise_enabled` (default `true`; the block reads it directly), with `MEKF.gyro_rate_noise_tau` = 1 s and k set in `rocketPlantMain.m` from the profile (RSS of the gyro scale factor and non-orthogonality: 0.0141 stressed, 0.0014 calibrated; Monte Carlo keeps it nominal). Code-only edit by script (`edit_nav07b.m`), no port change. `checkNavigation` 38 PASS, 0 FAIL, 12 INFO: Y1 (one step at |ω| ≈ 10 rad/s gives exactly the expected isotropic diffusion with the option on, `sigma_g²` off), Y2 (k from the profile); the ideal-sensor checks run with the option off. With the option off both profiles are bit-identical to before (single seed to ignition + 30 s).
- *C, `sigma_g` retuned by Monte Carlo (10 dispersed runs per profile, B on, the same draws for every value; scratch `run_sgmc.m` with the `mc_padend.m` harness).* Means over runs, stressed / calibrated:

  | `sigma_g` [rad/√s] | 0.2 (old) | **0.1 (new)** | 0.05 | 0.02 |
  |---|---|---|---|---|
  | Coast attitude RMS | 4.67° / 2.17° | 4.84° / **1.55°** | 5.41° / 1.77° | 6.18° / 2.46° |
  | Apogee attitude (worst run) | 3.82° (11.9°) / 3.05° (8.3°) | **3.45° (7.2°) / 1.61° (3.1°)** | 4.20° / 2.04° | 5.82° / 3.32° |
  | Burnout attitude | 4.38° / 1.40° | 4.58° / 1.36° | 4.70° / 2.08° | 4.76° / 2.97° |
  | Attitude NEES/3, boost; coast | 0.90; 0.89 / 0.06; 0.06 | 1.27; 1.29 / 0.10; 0.07 | 1.85; 1.86 / 0.21; 0.10 | 3.12; 2.67 / 0.82; 0.28 |
  | Boost velocity RMS | 2.39 / 1.96 m/s | 2.51 / 1.92 m/s | 2.67 / 2.06 m/s | 2.80 / 2.32 m/s |
  | Apogee altitude error RMS | 1.91 / 1.86 m | 1.92 / 1.86 m | 1.92 / 1.87 m | 1.91 / 1.87 m |

  0.1 is the best value in both profiles. Below it the boost degrades: without the trapezoidal step (A) the spin-up roll error still has to be absorbed through the magnetometer. The single-seed probe had suggested 0.05; the Monte Carlo does not confirm it. Position, velocity and apogee altitude are unchanged. The calibrated attitude covariance stays pessimistic (NEES/3 ≈ 0.1).
- *Control: B's own effect at `sigma_g` 0.1 (scratch `run_sgctrl.m`, option off).* Stressed: attitude NEES/3 1.46 → 1.27 (boost) and 1.50 → 1.29 (coast), closer to 1 in all 10 runs; coast attitude RMS 5.34° → 4.84° (worst run 15.3° → 12.1°); burnout 4.88° → 4.58°; apogee 3.61° → 3.45°. Calibrated: no effect (k = 0.0014). So `sigma_g` carries most of the gain, and B keeps the uncalibrated gyro consistent at the lower value.
- *D, calibration side.* Magnetometer calibration test T10 (`imuMagCalibrate`, `checkImuCalibration` H; see SEN-22). Body alignment (T8) and gyro scale factor (T4) were already in the procedure. In the simulation the `calibrated` profile stands for the calibrated sensors; applying a calibration on board in the model (a correction block before the MEKF) is still open (NAV-18).
- *Shared settings:* `mekfSettings.m` also feeds the legacy `Navigation.slx` (NAV-31), so its older MEKF now runs with `sigma_g` 0.1 too; it was not retuned.

**NAV-07 follow-up study (2026-12-02): why the calibrated attitude covariance is pessimistic.** Scratch harness `mc_att.m` (a copy of `checkNavigationMonteCarlo` with MEKF overrides and the attitude NEES split along the magnetic-field direction and the plane perpendicular to it); 10 dispersed runs per case, `calibrated` profile, the same draws as the tracked baseline (the current case reproduces `navigation-montecarlo-calibrated.json` exactly, worst deviation 0). The trapezoidal cases use a scratch model copy (`NRP07r.slx`: the strapdown rotates by the mean of the previous and current corrected rate, behind `MEKF.proto_trap`); the repository model was not changed (SHA-256 checked).
- *Where the pessimism is.* The largest axis of the attitude covariance lies within 0.3° of the field direction, the one rotation the magnetometer cannot see. In coast its 1σ is 14.3° against an actual error of 1.48° (NEES 0.012); it grows with `sigma_g²·t`, reduced only by what GNSS recovers through thrust and drag. In the perpendicular plane 1σ is 1.06° against 0.32° (NEES per dof 0.094), set by `sigma_mag` = 0.03, while the magnetometer budget (white, pink, hard and soft iron, mounting; |B| 48.4 µT) gives 0.0106 for the `calibrated` profile and 0.0438 for `stressed`.
- *Results (means over 10 runs; field and perpendicular values are coast RMS):*

  | Case | Trapezoid | `sigma_g` | `sigma_mag` | Rate-noise τ | Attitude NEES/3 boost; coast (worst run) | Field axis 1σ / error | Perpendicular 1σ / error | Coast attitude RMS | Apogee attitude (worst run) | Burnout attitude | Boost velocity RMS |
  |---|---|---|---|---|---|---|---|---|---|---|---|
  | c0 current | no | 0.1 | 0.03 | 1 s | 0.097; 0.067 (0.17; 0.10) | 14.3° / 1.48° | 1.06° / 0.32° | 1.55° | 1.61° (3.09°) | 1.36° | 1.92 m/s |
  | c1 | no | 0.1 | 0.0106 | 1 s | 0.44; 0.44 (0.70; 0.57) | 12.7° / 3.68° | 0.52° / 0.40° | 3.73° | 6.04° (19.5°) | 1.39° | 1.89 m/s |
  | c7 | no | 0.02 | 0.0106 | 10 s | 0.89; 0.63 (1.55; 1.03) | 5.57° / 2.42° | 0.34° / 0.31° | 2.46° | 2.90° (6.73°) | 2.28° | 2.21 m/s |
  | c2 | yes | 0.05 | 0.03 | 1 s | 0.14; 0.09 (0.25; 0.16) | 8.43° / 0.81° | 0.80° / 0.28° | **0.92°** | **0.62° (1.50°)** | 0.69° | 1.80 m/s |
  | c3 | yes | 0.02 | 0.03 | 1 s | 0.38; 0.18 (0.98; 0.39) | 4.30° / 1.13° | 0.54° / 0.25° | 1.20° | 1.04° (2.72°) | 0.66° | 2.00 m/s |
  | c4 | yes | 0.01 | 0.03 | 1 s | 0.88; 0.38 (2.36; 0.90) | 2.75° / 1.69° | 0.43° / 0.23° | 1.73° | 1.92° (4.68°) | 0.82° | 2.17 m/s |
  | c5 | yes | 0.02 | 0.0106 | 1 s | 0.86; 0.69 (1.36; 1.26) | 4.22° / 1.20° | 0.30° / 0.29° | 1.29° | 1.21° (4.40°) | 0.74° | 2.02 m/s |
  | c6 | yes | 0.02 | 0.0106 | 10 s | 0.74; 0.59 (1.11; 0.91) | 5.57° / 1.18° | 0.34° / 0.31° | 1.27° | 1.24° (3.94°) | 0.64° | 1.95 m/s |

  In every case the apogee altitude error RMS is 1.86–1.88 m and the coast vertical position NEES 1.17–1.19; velocity and position NEES move by at most 0.15. Pad-end attitude 0.87–0.99°.
- *Findings.* (1) `sigma_mag` from the budget alone (c1) makes the perpendicular plane consistent but the field-axis error grows 1.5° → 3.7° (one run 19.5° at apogee): ruled out. (2) Without the trapezoid, consistency costs accuracy (c7: apogee 1.61° → 2.90°, worst run 6.7°), as in the NAV-07 C sweep; its boost field-axis error is twice the trapezoidal cases' (2.13° vs 1.06–1.17°), the spin-up roll error of NAV-13. (3) With the trapezoid, lowering `sigma_g` trades accuracy for consistency: 0.05 is the most accurate configuration measured (apogee attitude 0.62°, worst run 1.50°) but stays pessimistic; 0.02 with the budget `sigma_mag` brings NEES/3 to 0.6–0.9 with accuracy still better than today on the mean, but a worse worst run (3.9–4.4° vs 3.1°). (4) τ = 10 s for the rate-scaled gyro term (c6) lowered the worst-run NEES and apogee attitude slightly but did not recover the accuracy (field-axis error 1.18° vs 1.20°): the residual gyro scale factor times the roll rate is not what limits `sigma_g` 0.02; the cause was not isolated. (5) Even in c5/c6 the field axis stays pessimistic (σ 4.2–5.6° vs 1.2°); the overall NEES/3 reaches the band because the perpendicular plane becomes consistent.
- *Not tested:* the gyro-bias prior P0(10:12) (flat 0.1 rad/s): about 2,500 pad zero-rate updates at `sigma_zaru_g` 3e-3 rad/s bring it to the order of 1e-4 rad/s whatever the prior (estimate, not measured), so it is not a lever on flight attitude NEES. The `stressed` profile and `stressed` + `'simulated'` calibration. The NAV-07 C sweep and the single-seed prototypes suggest the uncalibrated sensors still need `sigma_g` ≈ 0.1, so any change implies values that depend on the calibration state (as the k coefficients already do). The trapezoid's benefit depends on the gyro samples being near-instantaneous, as in the plant (SEN-11); on hardware it depends on the configured BMI088 output data rate and filter bandwidth (SEN-16).
- *Options (for your decision):* (1) no change, document the pessimism (it is on the safe side; nothing reads the attitude covariance yet); (2) trapezoidal step + `sigma_g` 0.05 for calibrated sensors (accuracy); (3) trapezoidal step + `sigma_g` 0.02 + `sigma_mag` from the magnetometer budget, τ 10 s (consistency); (4) retune without the trapezoid (c7): consistent but less accurate than today. Options 2 and 3 also need the `stressed` and `simulated` Monte Carlo campaigns, the block change (previous rate as an explicit state), `checkNavigation` tests and new baselines. **Your decision (2026-12-02): option 2.**

**NAV-07 follow-up, option 2 implemented (2026-12-02): trapezoidal attitude step, `sigma_g` 0.05 for calibrated sensors.** NavigationRocketPlant after it: SHA-256 `50f2c265aa32601ed1751d5421ffa47872b28bd97142bf3834da7f0cc114e974`.
- *Block:* the MEKF strapdown rotates by `deltaQuat(omega_int*dt)` with `omega_int` = ½(previous + current corrected rate) when `MEKF.gyro_trapezoid_enabled` (default `true`; the block reads it directly) and the memory is valid; the first step uses the current rate. The previous rate is explicit memory: new last input `gyro_rate_in` (25) and output `gyro_rate_out` (12) = [corrected rate; valid flag], looped through a new Unit Delay `Gyro_Rate_State` (IC `zeros(4,1)`, `Sensor.Ts`), as `Baro_Calibration_State`. Inputs 1–24 and outputs 1–11 keep their numbers and sources. The covariance transition keeps the current rate (second-order difference). Edit by script (`edit_trap.m`): only the MEKF code changed among the code blocks; the model compiles with the default settings.
- *Settings:* `mekfSettings.m`: `gyro_trapezoid_enabled = true`; `sigma_g` = 0.1 stays the value for uncalibrated sensors, new `sigma_g_calibrated` = 0.05. `rocketPlantMain.m` selects `sigma_g_calibrated` when the profile is `calibrated` or an onboard calibration is enabled (NAV-18). The legacy `Navigation.slx` (NAV-31) reads neither field and keeps `sigma_g` 0.1.
- *Why 0.1 stays for the `stressed` profile (10-run Monte Carlo, prototype):* trapezoid with 0.1: coast attitude RMS 4.84° → 4.68°, apogee 3.45° → 3.19°, burnout 4.58° → 4.41°, attitude NEES/3 1.28 / 1.29 (unchanged); with 0.05: coast 5.05°, apogee 3.64°, NEES/3 1.85 / 1.85 with the perpendicular plane at 2.65 (two runs above 3). The uncalibrated magnetometer and gyro errors need the larger margin.
- *Stressed sensors with the simulated onboard calibration (10 runs, against the previous baseline):* coast attitude RMS 1.63° → 0.90°, apogee 1.78° → 0.62°, burnout 1.16° → 0.46°, boost velocity RMS 1.91 → 1.51 m/s; attitude NEES/3 0.060 / 0.038 → 0.044 / 0.041 (still pessimistic); apogee altitude error, position and velocity NEES unchanged.
- *Checks:* `checkNavigation` 52 PASS, 0 FAIL, 13 INFO (from 45/0/12). New group T: T1 a spin-up 0 → 10 rad/s in 4 s about a fixed axis is integrated exactly by the trapezoidal step (1.9e-15 rad) and over-rotated by exactly dt/2 × rate change = 0.1 rad by the end-point rule; T2 the memory output is [gyro − bg; 1]; T3 with invalid memory (first step) the option equals the end-point rule bit for bit; T4 (info) the 2 Hz coning case of group S: 4 s attitude error 0.051° → 0.0064°; T5 default on; T6 wiring through the zero-initialized Unit Delay; T7 `sigma_g` 0.1 by default and 0.05 with a file calibration. Every positional MEKF call in `checkNavigation` and `checkBaroScaleIntegration` passes an invalid memory, so the earlier checks run the end-point rule and are unchanged.
- *Bit-identity (`run_bitid.m`, 2 runs per case):* option off with `sigma_g` 0.1 reproduces runs 1–2 of both committed baselines (21 metrics each, worst deviation 0); option on with 0.05 reproduces runs 1–2 of the prototype campaign c2 (39 metrics, worst deviation 0), so the repository block is the prototype exactly.
- *Baselines rewritten* (`checkNavigationMonteCarlo`, `UpdateBaseline = true`, 10 runs each; model `50f2c265…`, recorded commit `6f160a2`): stressed + calibrated 20 PASS, 0 FAIL, 30 INFO; stressed + `'simulated'` 10 PASS, 0 FAIL, 15 INFO. Each new baseline equals the matching prototype campaign (d1, c2, d3) on all 21 metrics of all 10 runs (worst deviation 0). Means, old → new:

  | Metric | `stressed` | `calibrated` | `stressed` + `'simulated'` |
  |---|---|---|---|
  | Attitude NEES/3, boost | 1.27 → 1.28 | 0.097 → 0.138 | 0.060 → 0.044 |
  | Attitude NEES/3, coast | 1.29 → 1.29 | 0.067 → 0.092 | 0.038 → 0.041 |
  | Coast attitude RMS | 4.84° → 4.68° | 1.55° → 0.92° | 1.63° → 0.90° |
  | Apogee attitude (worst run) | 3.45° (7.17°) → 3.19° (7.60°) | 1.61° (3.09°) → 0.62° (1.50°) | 1.78° (3.48°) → 0.62° (1.45°) |
  | Burnout attitude | 4.58° → 4.41° | 1.36° → 0.69° | 1.16° → 0.46° |
  | Boost velocity RMS | 2.51 → 2.54 m/s | 1.92 → 1.80 m/s | 1.91 → 1.51 m/s |
  | Boost velocity / position NEES/3 | 0.42 / 0.35 → 0.42 / 0.36 | 1.16 / 1.61 → 1.16 / 1.64 | 1.09 / 1.50 → 1.05 / 1.50 |
  | Coast vertical position NEES | 1.04 → 1.04 | 1.17 → 1.18 | 1.17 → 1.18 |
  | Apogee altitude error RMS | 1.92 → 1.92 m | 1.87 → 1.87 m | 1.85 → 1.85 m |

  GNSS and barometer NIS, pad-end attitude and launch latency (0.138 s) are unchanged.
- *Open:* the attitude covariance stays pessimistic in the calibrated configurations (NEES/3 ≈ 0.04–0.14): `sigma_g` 0.05 and `sigma_mag` 0.03 are margins for correlated errors the filter does not model (the field-axis drift was not identified; the magnetometer's correlated residual fused as white is a candidate, cf. the decorrelation remedy of the original NAV-07 proposal). The trapezoid assumes near-instantaneous gyro samples, as in the plant; check the BMI088 output data rate and filter group delay against dt/2 before flight (SEN-16).

**NAV-24 study (2026-12-02): fault detection.** Scratch model copy `NRP24.slx` (MEKF with barometer and magnetometer fault injection, magnetometer NIS and field-magnitude diagnostics, and optional gates with timeout, soft and mask variants behind extra `MEKF` fields); with them off it reproduces run 1 of the committed `stressed` baseline to 12 digits. Harness `mc24.m`: the draws of `checkNavigationMonteCarlo`, flights to ignition + 40 s (apogee ≈ 26.5 s, 4.9 km, 311 m/s). GNSS faults use the receiver's existing outage and outlier windows. The fault sizes are assumptions, not measurements (a 5 A pyro current 5 cm from the chip is 20 µT).
- *State before:* the magnetometer had no gate, GNSS `NISLimit = inf`, and the barometer was gated at 25 (the scale state is on by default). All sensor-valid inputs of the MEKF are constants (1), and Navigation exports no health signal.
- *Nominal flights (10 runs per profile, pad to apogee + 14 s):* no update would be rejected by any candidate gate. The filter is pessimistic, so a fault must be large to trip a χ² gate.

  | | Stressed | Calibrated | Gate |
  |---|---|---|---|
  | Magnetometer NIS (3-vector), flight max | 1.16 | 1.08 | 16.27 (χ², 3 dof, 99.9 %) |
  | \|B\|/\|B_ref\| − 1, flight max | 7.2 % | 4.0 % | 10 % |
  | Barometer NIS, max pad / flight | 4.4 / 2.3 | 4.4 / 2.6 | 25 |
  | GNSS NIS, max | 0.95 | 0.95 | 16.27 |

- *Injected faults (calibrated profile, runs 1 and 9; window max from the fault to the end, nominal in brackets).* Configurations: off (as before), gated with a 2 s rejection timeout and covariance rescaling (2 s), gated without timeout, soft gate (R × NIS/limit):

  | Fault | Off | Gate, 2 s timeout | Gate, no timeout | Soft |
  |---|---|---|---|---|
  | Barometer +5 kPa, 0.3 s at apogee | no effect (15 samples rejected by the existing gate) | same | same | no effect |
  | Barometer −400 Pa, 8 s in coast | altitude 4.9 m [4.9] (all rejected) | **44.8 m, 9.8 m/s** | 4.9 m | 11.3 m, 3.9 m/s |
  | Magnetometer 20 µT, 50 ms at apogee | attitude **10.3°** [3.8°] | 3.8° | 3.8° | 4.1° |
  | Magnetometer 3 µT (body y), 8 s in coast | **15.6°** | 15.6° | 15.6° | 15.6° |
  | Magnetometer 10 µT, 8 s in coast | **114°**, 113° at apogee; altitude 15 m, 10.9 m/s | 28.6° | 28.6° | 114° |
  | GNSS +30 m Down, 1 s | altitude 9.1 m [4.7] (NIS 6–7, accepted) | same | same | same |
  | GNSS outage 5 s in coast | 7.4 m [4.9]; fixes re-accepted | same | same | same |

- *Magnetometer detectors (10 µT case, calibrated):* NIS gate alone 112°, magnitude check alone 111°, both 28.6° (72 % of the fault samples rejected), both with a 6 % magnitude limit 20.2°; stressed profile, both: 73° (65° off). Neither detects the 3 µT bias: the filter rotates the attitude to absorb it and the NIS stays below 2.2. Skipping the magnetometer while the fault lasts (a stand-in for event masking) removes all three magnetometer faults (3.85° vs 3.83°). Skipping it for the whole coast (22 s, no fault): apogee attitude 0.67° / 3.56° calibrated (runs 1 / 9; nominal 0.48° / 0.47°) and 15.7° / 18.9° stressed.
- *GNSS gate and the `gnss-dynamics-limit` scenario (gates on, 10 runs per profile):* fixes stop for 3.5–3.7 s in the boost; every fix after burnout was accepted (largest NIS 4.2), so the gate without a timeout did not lock out.
- *Options (for your decision):* (1) gates now; (2) gates plus a skip input for known events (servo, pyro); (3) the skip input only; (4) record and defer. **Your decision (2026-12-02): option 1.**

**NAV-24, option 1 implemented (2026-12-02): magnetometer and GNSS gates.** NavigationRocketPlant after it: SHA-256 `c708afcbfc925722391cfb069f6123496ea16d8daab3cf9bd3d89059860a9fb6`.
- *Block:* in the MEKF, a magnetometer sample is skipped when \|(\|B\|/\|B_ref\|) − 1\| > `MEKF.mag_norm_tol` (both modes) or, in vector mode, when the NIS of the 3-component direction residual exceeds `MEKF.mag_nis_limit`; `MEKF.mag_gate_enabled = false` disables both. No timeout or covariance reset. New last output `mag_diagnostic_out` (13) = [NIS; accepted; field ratio], logged through `Mag_diagnostic_dimensions` (3) into the To Workspace `Mag_Update_Log` (`mag_updates`). Inputs 1–25 and outputs 1–12 keep their numbers and sources. Edit by script (`edit_nav24.m`); against the committed model only the MEKF code changed among the 29 code blocks, three blocks were added and no dialog parameter changed.
- *Settings:* `mekfSettings.m`: `mag_gate_enabled = true`, `mag_nis_limit = 16.27`, `mag_norm_tol = 0.10`. `sensorSettings.m`: `Sensor.GPS.Navigation.NISLimit` inf → 16.27. Barometer unchanged. The legacy `Navigation.slx` reads none of them.
- *Procedure:* `docs/imu-calibration-procedure.md` T11, a bench survey of the field changes from the airbrake servo (moving and holding), the pyro channels (into dummy loads) and other switched loads, with a proposed limit of 0.2 µT sustained (section 10).
- *Checks:* `checkNavigation` 60 PASS, 0 FAIL, 13 INFO (from 52/0/13). New group F: F1 a 5° residual is accepted and the reported NIS equals r'S⁻¹r (relative difference 0); F2 a 60° residual (NIS 302) is rejected and leaves the attitude; F3 \|B\| 15 % high rejected, 5 % accepted, ratio reported; F4 the magnitude check in heading-only mode; F5 disabled, the same samples are fused (42.7°); F6 the GNSS gate accepts a fix 5 m off and rejects one 50 m off from a 10 m prior; F7 the defaults (16.27 = χ² 3 dof 99.9 %, 16.266) and the log wiring. `checkNavigationMonteCarlo` (new G1 rows: rejected magnetometer, GNSS and barometer updates in flight must be 0): stressed + calibrated 28 PASS, 0 FAIL, 28 INFO; stressed + `'simulated'` 14 PASS, 0 FAIL, 14 INFO; every G1 = 0 and R1 worst deviation 0 against all three baselines, so nominal flights are bit-identical and the baselines stand.
- *Open:* slowly varying magnetometer interference of a few µT is absorbed as attitude error without detection; skipping the magnetometer during known events (options 2/3) once T11 shows which matter; sensor dropout and validity flags (SEN-10); a Navigation health output for Control (CTL-12).

**NAV-24, sensor-rate and fault-detection suitability review (2026-12-14).** Static inspection of `sensorSettings.m`, `mekfSettings.m`, `EKF_ISA.m` and this ledger; no check, simulation or model run, nothing changed.
- *Sensor rates: suitable for the current scope.* IMU, magnetometer and barometer at 50 Hz (`Sensor.Ts = 1/50`), GNSS at 10 Hz (`Sensor.GPS.Ts = 1/10`, independent of `Sensor.Ts`, faster fixes use the latest delivered one). Each sensor has a `DelayTime` [s] asserted to be a whole number of samples (the barometer must stay 0); GNSS has `Delay` and `MaxAge = 0.30 s` (bounded kinematic latency compensation). Gaps: the sensors are polled at one common rate with a latest-sample hold, with no per-sensor timing or out-of-sequence handling (NAV-28) and no timestamp or validity flag on the IMU, barometer or magnetometer (SEN-10). The magnetometer and barometer white noise is a fixed value per sample and does not follow `Ts` (stated in `sensorSettings.m`). Whether a different rate changes the filter's consistency was not measured.
- *Fault detection: statistical outlier gating only.* Existing gates: magnetometer NIS 16.27 plus the field-magnitude check (`MEKF.mag_nis_limit`, `mag_norm_tol`, no timeout or reset); GNSS NIS 16.27 (`Sensor.GPS.Navigation.NISLimit`); barometer scalar NIS 25 (`MEKF.baro_scale_nis_limit`) and the same gate with range checks in `EKF_ISA.m`; the receiver model marks fixes invalid above 4 g, 500 m/s or 80 km. (`MEKF.acc_bias_nis_max` is a separate position-innovation limit for the optional flight bias learning, off by default; it is not the GNSS gate.)
- *Missing:* (1) re-admission after a rejection, so a rejected sensor can stay rejected for the rest of the flight; measured for the barometer in SEN-06 (finding 3: lock-out 3.7–4.6 s after ignition for a large static-port error, 1070–1170 of about 1300 ascent samples rejected, `s` frozen); (2) injected sensor faults (dropout, stuck value, spike) in the Sensors subsystem (SEN-10, SEN-26 for pressure transients), so the gates and fallbacks have only met nominal and Monte Carlo noise (no run with an injected sensor fault since the 2026-12-02 scratch study); (3) a second IMU for cross-checking (SEN-31, not measured); (4) actuator failure modes and a fail-safe for a non-finite command (ACT-02, ACT-09); (5) a Navigation health output for Control (CTL-12).
- *Options (for your decision):* (1) record only; (2) a gate timeout with covariance inflation as `MEKF` settings, off by default (bit-identical); the 2026-12-02 study measured accepting after a rejection timeout with covariance rescaling and did not recommend it, so this needs a fresh measurement against the barometer lock-out case of SEN-06; (3) dropout, stuck-value and spike injection as `Sensor` settings, off by default (SEN-10, SEN-26), plus a fault-injection check of the gates; (4) options 2 and 3 together, 3 first so that 2 has a test. Not proposed now: NAV-28 (Low) and SEN-31 until a measurement shows a need. **Decided 2026-12-14 (your decision): option 1, record only**; nothing built or changed. Revisit options 2 and 3 when fault scenarios are wanted (SEN-10, SEN-26).
- *Linked:* SEN-06, SEN-10, SEN-26, SEN-31, NAV-28, NAV-33, CTL-12, ACT-02, ACT-09.

**NAV-13 (2026-12-02): order of the covariance transition as a setting.** NavigationRocketPlant after it: SHA-256 `5810aef3bcff93c8e33b0fabecc0b86196ef64d8801dd9979ff5d995816eee7e`.
- *Block:* `Phi` is the Taylor series of expm(F·dt) up to `MEKF.phi_order` terms (a loop over k = 2…order adding (F·dt)^k/k!). Order 1 is the former I + F·dt; order 2 adds (F·dt)²/2, which brings in the position←attitude block −½·C_nb·skew(f)·dt², the position←accelerometer-bias block −½·C_nb·dt² and the rotation terms of the attitude and velocity rows. Qd stays first order. Edit by script (`edit_nav13.m`): only the MEKF code changed (29 code blocks compared, no block added, no dialog parameter changed).
- *Settings:* `mekfSettings.m`: `phi_order = 1` (default, the former transition), asserted to be a positive integer. The legacy `Navigation.slx` does not read it.
- *Checks:* `checkNavigation` 64 PASS, 0 FAIL, 13 INFO (from 60/0/13). P1/P2 now set order 1 explicitly; new P3 compares orders 1 / 2 / 3 on the boost step of P1 (|f| = 150 m/s², |ω| = 3 rad/s, dt = 0.02 s) against finite differences of the code's own propagation: velocity←attitude 6.0 / 3.0 / 3.0 %, position←attitude 100 / 6.0 / 4.0 %, position←accelerometer bias 100 / 0.011 / 0.011 % (the remaining 3 % comes from the nonlinear strapdown, not the series); P4 records the default. `checkNavigationMonteCarlo` at the default: stressed + calibrated 28 PASS, 0 FAIL, 28 INFO; stressed + `'simulated'` 14 PASS, 0 FAIL, 14 INFO; R1 worst deviation 0 against all three baselines (bit-identical).
- *Order 2 by Monte Carlo* (scratch `mc_att.m` with `phi_order = 2`, the same 10 draws per configuration; means, order 1 → order 2):

  | Metric | `stressed` | `calibrated` | `stressed` + `'simulated'` |
  |---|---|---|---|
  | Burnout attitude | 4.41° → 3.54° | 0.69° → 0.54° | 0.46° → 0.34° (worst run 0.66° → 0.83°) |
  | Coast attitude RMS | 4.68° → 4.44° | 0.92° → 0.77° | 0.90° → 0.77° |
  | Apogee attitude | 3.19° → 3.28° | 0.616° → 0.625° | 0.621° → 0.623° |
  | Coast velocity RMS | 0.66 → 0.62 m/s | 0.35 → 0.33 m/s | 0.33 → 0.32 m/s |
  | Attitude NEES/3, boost / coast | 1.28 / 1.29 → 1.28 / 1.30 | 0.138 / 0.092 → 0.141 / 0.092 | 0.044 / 0.041 → 0.045 / 0.041 |
  | Coast velocity NEES/3 | 0.145 → 0.141 | 0.080 → 0.077 | 0.077 → 0.075 |

  Position, vertical position, boost velocity, apogee altitude (RMS 1.92 / 1.87 / 1.85 m), GNSS and barometer NIS and pad-end attitude change by less than 1.2 %. Consistency is unchanged; the gain is in the boost-to-coast attitude, where the rates and the specific force are large.
- *Cost of order 2:* one dense 16×16 product per step (4,096 multiply-adds; one in-flight step has about 37,000 by count, so ≈ 11 %). Compiled C on the development PC (MEX of the block code, 25 interleaved rounds of 4,000 steps): 36.96 → 37.51 µs per step, median paired difference +0.6 µs (interquartile range −0.8 to +1.3 µs, within noise); Simulink run time not measurably different. On the target the cost depends on float32 vs software double (NAV-26). F has 30 and F² 51 nonzero entries: hand-coding the second-order blocks would take about 100 operations instead of 4,096 (scratch `time_phi.m`, `time_mex2.m`).
- *Options (for your decision):* (1) keep the default at 1; (2) set the default to 2 and rewrite the three baselines. Coning and sculling corrections remain separate open items. **Your decision (2026-12-02): option 1, default 1**; order 2 stays available through `MEKF.phi_order`; baselines unchanged.

**NAV-21 study (2026-12-02): rail attitude update on the pad.** Scratch model copy `NRP21.slx` (the update below behind `MEKF.proto_rail`; with it off the copy reproduces run 1 of the committed `calibrated` baseline to 12 digits). Harness `mc21.m`: the draws and metrics of `checkNavigationMonteCarlo` plus pad-end metrics at the last step before ignition: the nose-axis (body +z) direction error, which the rail measures; the roll error about the nose; and the horizontal accelerometer-bias estimate against the effective error the MEKF sees on the pad (its accelerometer input minus −C_bn·g, mean over the last 10 s). The onboard rail values are the nominal launch inclination (85°) and heading; Monte Carlo disperses the true rail by 0.25° and 1°, which acts as the survey error (0.26° on the nose direction of a rail 5° off vertical).
- *Measurement:* the surveyed rail direction is the measured NED direction of the nose; H = −C_nb·skew(e_z), σ per axis; every pad step, after the stationary updates. Roll about the nose is not observed.
- *Results (10 runs per case, σ 0.5°; means, off → on):*

  | | `calibrated` | `stressed` | `stressed` + `'simulated'` |
  |---|---|---|---|
  | Pad: nose-axis error | 0.51° → 0.20° | 2.05° → 0.21° | 0.30° → 0.21° |
  | Pad: roll about the nose | 0.71° → 0.36° | 2.60° → 1.70° | 0.44° → 0.23° |
  | Pad: total attitude error | 0.92° → 0.43° | 3.47° → 1.72° | 0.56° → 0.33° |
  | Pad: horizontal bias error (effective error) | 0.070 → 0.032 m/s² (0.036) | 0.32 → 0.04 m/s² (0.30) | 0.038 → 0.033 m/s² (0.032) |
  | Peak attitude error, liftoff to +0.2 s | 0.99° → 0.61° | 3.62° → 2.64° | 0.70° → 0.43° |
  | Burnout attitude | 0.69° → 0.72° | 4.41° → 4.42° | 0.46° → 0.48° |
  | Apogee attitude | 0.62° → 0.61° | 3.19° → 2.84° | 0.62° → 0.61° |
  | Coast attitude RMS | 0.92° → 0.92° | 4.68° → 4.65° | 0.90° → 0.91° |
  | Boost velocity RMS | 1.80 → 1.78 m/s | 2.54 → 2.57 m/s | 1.51 → 1.47 m/s |
  | Apogee altitude error RMS | 1.87 → 1.86 m | 1.92 → 1.76 m | 1.85 → 1.86 m |

  Without the rail the calibrated horizontal bias estimate is worse than no estimate (error 0.070 m/s² against an effective error of 0.036): the pad cannot separate tilt from horizontal bias. σ 0.25° gives the same means as 0.5° (calibrated pad nose-axis NEES/2 0.60 vs 0.21); 0.5° is kept. In flight the full-vector magnetometer sets the attitude within a fraction of a second, so the pad gain does not reach burnout, apogee or the apogee altitude. Uncalibrated (`stressed`) the IMU is 1–1.1° off the airframe (board 1.0° + package 0.5°): the rail then pulls against that misalignment and the bias absorbs misalignment × g, right at 1 g but not at 17 g (boost velocity RMS 2.54 → 2.57 m/s). The simulated bench calibration removes the board rotation (the fixture is the airframe).
- *Literature:* stationary self-alignment is not completely observable (Bar-Itzhack & Berman, J. Guidance 11, 1988, pp. 237–245; Jiang & Lin, IEEE TAES 28(1), 1992, pp. 92–97); the textbook bounds are level error ≈ horizontal accelerometer bias / g and gyrocompassing heading ≈ east gyro bias / (Ω·cos L) (Titterton & Weston ch. 10; Groves ch. 5). MEMS gyros cannot gyrocompass (0.1°/s bias vs 0.004°/s Earth rate), so heading comes from the magnetometer (TRIAD/QUEST). The remedies are an external reference (launcher geometry, transfer alignment) or motion (multi-position alignment, Goshen-Meskin & Bar-Itzhack, IEEE TAES 28(4), 1992; manoeuvres with GNSS, Rhee, Abdel-Hafez & Speyer, IEEE TAES 40(2), 2004). A rocket sways on the pad; "An improved initial alignment method for rocket navigation systems" (J. Navigation, 2013) uses inertial freezing alignment for it. The plant has no pad sway or vibration, so the pad updates here are optimistic.
- *Options (for your decision):* (1) the update as a setting, off by default; (2) on by default, baselines rewritten; (3) record only. Not studied: the full launcher attitude (roll from the rail buttons), a magnetometer-loss case, alignment while the rail is raised, pad sway. **Your decision (2026-12-02): option 1.**

**NAV-21, option 1 implemented (2026-12-02): rail attitude update, off by default.** NavigationRocketPlant after it: SHA-256 `9e571afde8b703967dc53eef1b6134c3b61aba3379ea250b1c039071a947f5d6`.
- *Block:* in the pad branch of the MEKF, after `ZeroUpdateKalmanFilter`, `if MEKF.rail_update_enabled` the update of the study (the prototype code, renamed). Edit by script (`edit_nav21.m`): only the MEKF code changed (29 code blocks compared, no block added, no dialog parameter changed).
- *Settings:* `mekfSettings.m`: `rail_update_enabled = false`, `sigma_rail` = 0.5°, `rail_inclination` and `rail_heading` NaN placeholders; `rocketPlantMain.m` sets them from `Rocket.LaunchInclination` and `Rocket.LaunchHeading` (the surveyed values; the Monte Carlo cases keep the nominal values while the true rail is dispersed). The legacy `Navigation.slx` reads none of them.
- *Checks:* `checkNavigation` 69 PASS, 0 FAIL, 13 INFO (from 64/0/13). J6: H = −C_nb·skew(e_z) against finite differences (7e-8). New group H: H1 one pad step from the true attitude with the rail surveyed 1° steeper: the nose stays 1° off with the update off and ends 0.046° off with it on; H2 the roll about the nose does not change (6e-15°); H3 no update in flight mode; H4 the defaults. `checkNavigationMonteCarlo` (default, off): stressed + calibrated 28 PASS, 0 FAIL, 28 INFO; stressed + `'simulated'` 14 PASS, 0 FAIL, 14 INFO; R1 worst deviation 0 against all three baselines. With the update on, the repository block reproduces runs 1–2 of the prototype campaign (29 metrics, worst difference 0).
- *To use it for flight:* survey the rail inclination and heading at the pad (they enter through the rocket settings) and, for an uncalibrated IMU, its alignment to the airframe (T8). Open: the full launcher attitude, a magnetometer-loss case, alignment during rail raising, pad sway.

**Redundant normalisation removed from `deltaQuat` (2026-12-04).** Helper change only: `NavigationRocketPlant.slx`, the settings and every default are untouched.
- *Change:* `functions/aux_math/deltaQuat.m` no longer ends with `quatNormalize`. Every caller (the MEKF block, `injectError`, the legacy `Navigation.slx` (NAV-31) and the tests) renormalises the product with the attitude, so the quaternion was normalised twice per propagation and per update.
- *Numbers:* old against new on 200 000 random rotation vectors (1e-15 to 3 rad): worst component difference 3.3e-16, new |dq| − 1 at most 2.2e-16. The 38 616 vectors below the 1e-12 rad branch are bit-identical (|q| is exactly 1 in double there). The normalised product q ⊗ dq differs by at most 2.2e-16.
- *Checks:* `checkNavigation` 69 PASS, 0 FAIL, 13 INFO. `checkNavigationMonteCarlo`, stressed and calibrated, 10 runs each: 14 PASS, 0 FAIL, 14 INFO each; R1 worst |delta|/tolerance 1.4e-11 (stressed) and 1.3e-11 (calibrated). It is no longer 0: the flights agree to roundoff, not bit for bit.
- *Found, not changed:* (1) `quatToDcm` normalises its input. That is redundant in the MEKF (q is unit after the propagation and after every reset) but the airbrake gate chart relies on it: it calls `quatToDcm(qNB)` with no normalisation of its own, while `rocketAirbrakeControl.m` divides by the norm itself and `checkRocketAirbrake` tests a scaled quaternion. (2) In the MEKF block, `C_nb = quatToDcm(q_nb)` after the GPS update is never used, and the one after the magnetometer section is recomputed even when the update was rejected. The last `q_nb_out = quatNormalize(q_nb)` gives the gate and the logs a unit quaternion and is kept. The saving of changing them is a few dozen operations per step against about 8 000 multiply-adds for the covariance product. **Your decision (2026-12-04): skip them; only the `deltaQuat` change is kept.**

**NAV-27 (2026-12-11): per-phase observability of the MEKF states, offline tool (your decision 33: option 1).** Nothing in the model, the settings or the flight code changed (`NavigationRocketPlant.slx` SHA-256 `5d5406decbd93dfd5e207faca3b4dd4fce60087fc8127b8db991965c8e31c620`, unchanged).
- *Question:* which states each flight phase can observe, to justify what the filter estimates and what it freezes. Today the gyro bias `bg` and the accelerometer bias `ba` are learned on the pad and frozen in flight: their gain rows are zeroed and the Joseph form keeps the covariance consistent (a Schmidt or "consider" treatment). `s` is learned only off the pad, above 100 m and with a fresh GNSS fix. There are no scale-factor states (NAV-19); the thrust-scaled noise stands for them (NAV-22).
- *Method:* `runNavObservability` flies one IREC flight (nominal, or Monte Carlo cases), ignition + 30 s, and logs every MEKF input. The sources are traced from the block's ports through the model; the feedback goes through the block's own delays. It then runs patched copies of the current MEKF block code and of `updateVector3`, `updateScalar` and `injectError` closed-loop on those inputs. The patches only record what the filter used at every step: Φ, Qd, each update's H and R, the gain rows left open, and the attitude correction of each reset. From these records it computes:
  1. the information Gramian of each window (pad, boost, coast split at ignition + 8, 14 and 20 s, whole coast, descent), scaled by the filter's σ at the window start, reported as σ_post/σ_prior per state (1 = the window teaches nothing), with and without GNSS, for the 16 states plus three accelerometer scale factors;
  2. covariance what-ifs with process noise: as built, biases and `s` estimated in flight, and with scale-factor states added;
  3. GNSS lost at ignition + 8 s, with `s` frozen or learned from the barometer and IMU.
- *Why a recording, not a second copy of the equations.* A scratch re-derivation of F, H and Q from the documented equations was 10–19 % low on the flight attitude σ. The difference was the attitude-reset transform in `injectError` (P ← G·P·Gᵀ, G = I − ½[δθ×]; corrections up to 0.036 rad per update, stressed) plus the linearization point (the propagated attitude). The recorded replay reproduces the logged covariance to 1.2e-14 (stressed) and 7.4e-15 (calibrated). A block change that moves a patch anchor makes the tool stop with an error.
- *Results, nominal flight.* σ_post/σ_prior from each window alone, stressed / calibrated. The bias and `s` columns use the 16 filter states, the scale factors the 19-state model:

  | State | Pad | Boost | Whole coast | Estimating it in flight (covariance what-if) |
  |---|---|---|---|---|
  | Gyro bias (x and y; z) | 0.001; 0.030 / 0.002; 0.030 | 1.000 | 0.99–1.00 | σ unchanged: 0.00547 °/s at apogee either way; attitude σ identical |
  | Accelerometer bias, axial (z) | 0.003 / 0.017 | 1.000 | 0.45 / 0.31 | apogee σ 0.0134 → 0.0132 m/s² (stressed), 0.0129 → 0.0127 (calibrated) |
  | Accelerometer bias, horizontal (x, y) | 0.19, 0.18 / 0.62, 0.49 | 0.96 / 1.00 | 0.89, 0.75 / 0.99, 0.99 | apogee σ(ba_x) 0.172 → 0.152 m/s² stressed, 0.041 → 0.040 calibrated; apogee velocity σ within 1.4 %, altitude σ 2.22 m both |
  | Scale factor, axial (z) | 0.73 / 0.73 | 0.28 / 0.77 | 0.10 / 0.36 | burnout σ(v_N) 1.65 → 0.92 m/s stressed, 0.99 → 0.87 calibrated; no improvement from ignition + 14 s on |
  | Scale factor, lateral (x, y) | 0.85, 0.76 / 0.97, 0.96 | 1.000 | 1.000 | unobservable in flight |
  | Barometer scale `s` | 1.000 | 0.003 / 0.003 | 0.047 / 0.074 | without the 100 m gate: burnout σ 0.00576 → 0.00573 (calibrated 0.00363 both); within 1 % from ignition + 8 s on |

  Without GNSS the boost ratio of the axial scale factor is 0.79 (stressed) and 0.99 (calibrated). After a GNSS loss at ignition + 8 s the apogee σ of Down is 15.3 m with `s` frozen (as built) and 13.3 m with `s` learned from the barometer and IMU (calibrated 15.3 and 12.9 m).
- *What the last column measures.* "Estimating it in flight" opens the state's gain rows on the same recorded flight and compares the filter covariance with the as-built run. An unchanged σ means the flight measurements carry no information that the pad has not already given, under the filter's own noise model. It says nothing about:
  - errors the model does not contain: a bias shift at ignition, the gyro scale factor × rate, g-sensitivity, the force-proportional accelerometer errors;
  - the actual error: this is covariance only, on one nominal flight and two dispersed runs;
  - the risk that an estimated state absorbs unmodelled errors, which freezing avoids.
- *Reading:*
  - *Gyro bias.* The pad's zero-rate update pins it at 0.0054 °/s: 0.14° of attitude over the 26 s ascent, against a flight attitude σ of several degrees. No flight window adds information (ratio ≥ 0.99), so estimating it in flight would leave its σ and the attitude σ unchanged (consistent with the NAV-15 closure). Inverting the rounded whole-coast ratios (correlations ignored) gives roughly what the coast alone could resolve: about 0.04 °/s about the roll axis and 0.1–0.2 °/s about the others, 8–30 times coarser than the pad. A bias shift at ignition smaller than that would go unseen whether the state is estimated or frozen; larger shifts are outside this analysis.
  - *Accelerometer bias.* The axial component is pinned on the pad. The horizontal components are only partly pinned: on one pose a tilt and a horizontal bias look the same (the magnetometer and, when enabled, the rail update separate them, NAV-21). The flight adds little: estimating it would lower σ(ba_x) at apogee from 0.172 to 0.152 m/s² (stressed) but change the velocity σ by under 1.5 % and the altitude σ not at all. The real error also follows specific force (NAV-08: in-flight learning gave no benefit), which a bias state would chase. On this evidence freezing it is the better choice.
  - *Scale factor (NAV-19).* Only the axial scale factor is observable: in the boost, and only with GNSS. The lateral ones are never observable, because the vehicle has almost no lateral specific force. On the pad the axial one aliases with the axial bias. As a state it improves the boost velocity but not the coast or apogee covariance, and even that is optimistic: the k·|f| noise it replaces also covers misalignment and non-orthogonality. If NAV-19 is built, it supports at most one axial state; the lateral ones only as consider states, or not at all.
  - *Barometer scale `s`.* It has no information on the pad (dp/ds = 0 at the pad height; exact) and becomes strongly observable in the boost with GNSS. Dropping the 100 m gate changes σ_s by 0.5 % at burnout and by under 1 % afterwards. Without GNSS, `s` and the altitude barely separate: learning `s` from the barometer and IMU after a GNSS loss at ignition + 8 s would lower the apogee altitude σ from 15.3 to 13.3 m. That is a small gain, not zero. Freezing stays the default on this evidence; the NAV-33 early-loss error is a bias (about −24 m), not a σ, and needs a prior on `s`, not a looser gate. The deterministic Gramian alone overstates this case (no-GNSS whole-coast ratio 0.24 stressed) because it ignores the accelerometer process noise; the covariance what-if is the tool for that question.
  - *Attitude.* Observable in every window through the magnetometer.
- *Side finding:* the attitude-reset term raises the apogee attitude σ by 14 % (stressed) and 3 % (calibrated). It is the standard reset Jacobian, not a bug; a replica of the filter equations that leaves it out understates the attitude covariance by that much.
- *Monte Carlo:* two dispersed calibrated runs (`rocketMonteCarloSettings` seed): the window ratios stay within about 0.1 of the nominal flight. The largest changes are the pad horizontal accelerometer bias (0.53–0.65 against 0.63) and the attitude from ignition + 20 s to apogee (0.40–0.42 against 0.34); no conclusion changes.
- *Files:* `runNavObservability.m`; `functions/aux_Observability/`: `navObsWiring.m` (input sources), `navObsFlight.m` (the flight and its logs), `navObsRecord.m` (patched replay), `navObsRecorder.m`, `navObsCovariance.m` (what-ifs), `navObsGramian.m`, `navObsAnalyze.m` (windows and tables), and `private/` (`navObsStep.m`, `navObsMeasurement.m`, `navObsCovarianceError.m`); `tests/checkNavigationObservability.m`.
- *Checks:* `checkNavigationObservability` 8 PASS, 0 FAIL, 7 INFO (276 s):
  - S1: on a level pad the tilt/horizontal-bias direction has zero information (7e-18 relative); a nose-direction update observes it (4.3e-5); the axial scale factor aliases with the axial bias (7e-18).
  - S2: open gains equal a textbook Kalman filter (8e-16).
  - S3: closed gain rows leave their own covariance block unchanged (0).
  - F1: the replay of the block code matches the logged covariance (1.2e-14); F2: the as-built covariance rebuilt from the records matches it (1.2e-14); F3: the pad `s` ratio is 1.000.
  - `runNavObservability` was also run on the stressed and calibrated nominal flights and on two calibrated Monte Carlo runs. No existing file changed, so no other check is affected.
- *Cost:* offline only; normal simulations and Monte Carlo runs do not use it. The first flight in a MATLAB session takes about 4–5 min (model build), later flights about 8–30 s each, replay and analysis included.
- *Limits:*
  - Ascent plus 3.6 s of descent (ignition + 30 s).
  - White-noise measurement models: the magnetometer iron errors, the 60 s GNSS error and the barometer pink noise are correlated, so their information is overstated.
  - The nominal scenario keeps GNSS in the boost (SEN-05: the 4 g limit is off).
  - The prior is the diagonal of the filter covariance (correlations ignored).
  - The scale-factor what-if neglects the GNSS latency term in the scale factor.
  - The what-ifs reuse the attitude corrections of the as-built flight.
  - No literature was reviewed for this entry.

**NAV-07 re-measurement (2026-12-14): attitude under the defaults of 2026-12-13 (temperature on).** Nothing tracked changed. Scratch harness `mc07.m`: the draws and metrics of `checkNavigationMonteCarlo`, plus overrides (nominal settings before sampling, Monte Carlo uncertainty fields, MEKF fields per drawn case) and a roll/tilt split of the attitude error. The error is in body axes and body z is the nose, so component 3 is roll and components 1–2 are tilt; the split NEES uses the matching covariance blocks (roll 1 dof, tilt 2 dof). Run on `HEAD` `e524c64` exported to scratch (model `ab972215…`, so the uncommitted Monte Carlo files in the working tree did not enter), seed 20261014, 10 runs per case, ignition + 30 s (apogee ≈ ignition + 26 s; only boost and coast are scored). Effects were switched one at a time; each has its own random stream (INT-09), so every other draw stays paired.
- *Reproduction:* the default cases reproduce the three committed baselines (`navigation-montecarlo-{calibrated,stressed-simulated,stressed}.json`, written at `141d2e6`) on all 29 metrics of all 10 runs (R1 = 0): ACT-05 and the PA-01/02/03/07 block left the flights unchanged.
- *Attribution (means over 10 runs; worst run in brackets; tail = runs 4 / 8 / 9):*

  | Profile, case | Coast attitude RMS | Tail runs | Coast roll / tilt RMS | Apogee attitude | Coast attitude NEES/3 | Coast roll NEES (1 dof) worst | 95 % coverage, worst run | Coast velocity RMS (tail) |
  |---|---|---|---|---|---|---|---|---|
  | `calibrated`, defaults | 6.54° (20.4°) | 20.4 / 13.3 / 16.8° | 5.06° / 4.13° | 4.44° (13.1°) | 0.77 (3.21) | 9.17 | 0.67 | 1.19 m/s (3.8 / 2.0 / 2.6) |
  | temperature off | 1.10° (1.91°) | 1.2 / 0.9 / 0.5° | 0.70° / 0.84° | 0.99° (1.64°) | 0.13 (0.36) | 0.07 | 1.00 | 0.33 m/s |
  | gyro scale-factor temperature coefficient 0 | 1.05° (1.76°) | 1.0 / 0.8 / 0.5° | 0.66° / 0.81° | 0.92° (1.46°) | 0.13 (0.36) | 0.06 | 1.00 | 0.33 m/s |
  | Dryden off | 6.50° (20.1°) | 20.1 / 13.2 / 16.7° | 5.00° / 4.13° | 4.30° (12.3°) | 0.76 (3.14) | 8.97 | 0.68 | 1.20 m/s |
  | misalignment off | 6.49° (20.5°) | 20.5 / 13.1 / 16.4° | 5.00° / 4.12° | 4.24° (13.7°) | 0.76 (3.21) | 9.19 | 0.66 | 1.18 m/s |
  | all three off | 1.11° (1.92°) | 1.2 / 0.9 / 0.6° | 0.71° / 0.84° | 0.96° (1.88°) | 0.13 (0.37) | 0.07 | 1.00 | 0.32 m/s |
  | `stressed` + `'simulated'`, defaults | 6.28° (18.9°) | 18.9 / 14.4 / 16.3° | 4.89° / 3.92° | 4.02° (11.8°) | 0.67 (2.73) | 7.94 | 0.69 | 1.14 m/s (3.5 / 2.2 / 2.5) |
  | temperature off | 0.95° (1.42°) | 1.1 / 1.1 / 0.6° | 0.66° / 0.66° | 0.66° (1.02°) | 0.06 (0.13) | 0.04 | 1.00 | 0.29 m/s |
  | gyro scale-factor temperature coefficient 0 | 0.98° (1.39°) | 1.2 / 1.1 / 0.6° | 0.67° / 0.69° | 0.72° (0.94°) | 0.06 (0.13) | 0.04 | 1.00 | 0.29 m/s |
  | `stressed`, defaults | 6.89° (15.5°) | 15.5 / 3.5 / 10.3° | 4.82° / 4.82° | 4.82° (10.2°) | 1.48 (4.51) | 0.94 | 0.22 | 0.95 m/s |
  | temperature off | 4.87° (9.15°) | 4.5 / 5.9 / 2.2° | 3.18° / 3.59° | 4.19° (8.21°) | 1.44 (4.51) | 0.41 | 0.22 | 0.72 m/s |
  | gyro scale-factor temperature coefficient 0 | 4.85° (9.24°) | 4.3 / 5.8 / 2.2° | 3.16° / 3.57° | 4.16° (8.13°) | 1.44 (4.51) | 0.41 | 0.22 | 0.73 m/s |

  Apogee altitude error RMS 1.84–2.10 m in every case (barometer and GNSS hold the altitude).
- *Findings:*
  1. The gyro scale-factor temperature term alone carries the excess. With its coefficient at 0 (the rest of the temperature model on), `calibrated` returns to 1.05° coast RMS and NEES/3 0.13, the 2026-12-02 picture (pessimistic). Paired per-run differences for Dryden turbulence and thrust misalignment stay below 0.5°.
  2. The three tail runs drew a roll-axis thermal scale factor of −1.08 %, +0.96 % and +0.98 % (offsets 23.7, 17.0 and 23.0 K). The vehicle rolls 246 deg/s on average in coast (about 6700° by apogee), and the coast roll error grows by about 11–14° RMS per 1 % of roll-axis scale factor. The tilt follows (8–13° RMS in those runs), and so does the coast velocity.
  3. The filter is overconfident exactly there: coast roll NEES 3.5–9.2, attitude NEES/3 1.3–3.2, coverage 0.67–0.83, coast velocity NEES/3 up to 4.7. The other runs stay pessimistic (NEES/3 0.07–0.46). The MEKF's rate-scaled coefficient `gyro_rate_noise_k` is 0.0014 for calibrated sensors (`rocketPlantMain.m`: profile scale factor and non-orthogonality) and has no temperature term. The plant's thermal scale factor is TC × ΔT, with TC ~ N(0, 0.03 %/K) per axis and ΔT ≈ the drawn offset (10 ± 10 K) + 4.3 K of warm-up at ignition.
  4. How often, under the plant's own assumptions (2 million draws of the same truncated normals, not simulations): the roll-axis thermal scale factor exceeds 0.14 % (today's k) in 64 % of flights, 0.5 % in 25 % and 0.9 % in 9 % (median 0.23 %, 90th percentile 0.85 %). The 10 committed draws hold 3 runs above 0.9 %, so their means are tail-dominated (PA-09).
  5. `stressed`: the temperature term adds 2.0° to the mean coast RMS (4.85° → 6.89°), but not the overconfidence. Coast NEES/3 is 1.44–1.48 with or without it, carried by runs 2, 6 and 7 (NEES/3 2.3–4.5, coverage down to 0.22), mostly in tilt. Not attributed here; on 2026-12-01 the uncalibrated magnetometer through the full-vector update was the explanation (NAV-32), not re-tested. Since 2026-12-02 the `stressed` attitude NEES/3 went from 1.28 / 1.29 (boost / coast) to 1.77 / 1.48.
- *Option preview (run-time override of `MEKF.gyro_rate_noise_k` only; model and settings unchanged):*

  | k | Profile | Coast attitude RMS (worst) | Tail runs | Coast NEES/3 (worst) | Coast roll NEES worst | Coverage worst | Coast velocity RMS (tail); velocity NEES/3 worst |
  |---|---|---|---|---|---|---|---|
  | 0.0014 (today) | `calibrated` | 6.54° (20.4°) | 20.4 / 13.3 / 16.8° | 0.77 (3.21) | 9.17 | 0.67 | 1.19 m/s (3.8 / 2.0 / 2.6); 4.72 |
  | 0.0045 (nominal ΔT) | `calibrated` | 6.06° (18.5°) | 18.5 / 12.5 / 15.4° | 0.51 (1.85) | 5.18 | 0.76 | 1.05 m/s (3.2 / 1.8 / 2.3); 2.76 |
  | 0.0106 (2σ of TC × ΔT) | `calibrated` | 5.11° (14.7°) | 14.7 / 10.5 / 12.4° | 0.24 (0.61) | 1.56 | 1.00 | 0.78 m/s (2.0 / 1.3 / 1.6); 0.81 |
  | 0.0141 (the `stressed` value) | `calibrated` | 4.74° (13.2°) | 13.2 / 9.6 / 11.1° | 0.19 (0.39) | 0.93 | 1.00 | 0.69 m/s (1.6 / 1.1 / 1.3); 0.54 |
  | 0.0106, scale-factor coefficient 0 | `calibrated` | 1.20° (1.83°) | 1.0 / 1.0 / 0.7° | 0.11 (0.31) | 0.03 | 1.00 | 0.32 m/s; 0.13 |
  | 0.0045 | `stressed` + `'simulated'` | 5.80° (17.1°) | 17.1 / 13.5 / 14.9° | 0.43 (1.54) | 4.42 | 0.78 | 1.01 m/s; 2.20 |
  | 0.0106 | `stressed` + `'simulated'` | 4.86° (13.5°) | 13.5 / 11.3 / 12.0° | 0.18 (0.48) | 1.29 | 1.00 | 0.74 m/s; 0.74 |
  | 0.0141 | `stressed` + `'simulated'` | 4.49° (12.1°) | 12.1 / 10.3 / 10.7° | 0.13 (0.30) | 0.76 | 1.00 | 0.65 m/s; 0.54 |

  A k sized to the thermal scale factor makes the covariance cover the tail (no run above coast NEES/3 0.61, coverage 1.00) and trims the tail error by about a quarter to a third, but the tail stays at 10–15° coast RMS: white rate noise lets the magnetometer pull harder, but cannot remove a constant scale-factor error. Without a thermal scale factor, k = 0.0106 raises the mean coast RMS from 1.05° to 1.20° (NEES/3 0.13 → 0.11). Apogee altitude error RMS is 1.87–1.94 m in every case.
- *Options (decision 37):* (1) record only; (2) a temperature term in `gyro_rate_noise_k` (RSS of the profile value and TC × expected ΔT at a chosen σ) as an `MEKF` setting, default unchanged until decided; (3) a roll-axis gyro scale-factor state (SEN-21 option 4), checked first with the NAV-27 observability tool and a scratch model copy; (4) the onboard thermal correction (SEN-21 option 3), which needs test T6 (VAL-01), and/or a calibration closer to the flight die temperature (the 10 ± 10 K offset is an assumption, VAL-03).
- *Not tested:* the roll-axis state; the closed-loop airbrake (Calisto, where the 2026-12-11 run reached 84° under temperature); more than 10 runs per case; the cause of the `stressed` tilt overconfidence; other TC distributions (VAL-03).
- *Linked:* SEN-21, VAL-01, VAL-03, NAV-19, NAV-27, NAV-32, PA-04, PA-09.

Evidence comes from isolated checks of the model's embedded filter code (`nav_isolated.m`) and one full-flight whole-model run (`nav_fullsim.m`: default IREC configuration, fixed seeds, a single noise realization). Statistical conclusions from one realization are indicative, not proof.

**NAV-20 study (2026-12-16): GNSS Doppler velocity update, scratch prototype (decision 25, option 1, your request).** Nothing tracked changed. The repository model's SHA-256 was checked unchanged at `0b1ab35` (`a9afcfeb…`).

- *Prototype (scratch copy of the checkout from `git archive HEAD`):*
  - *Receiver.* The receiver packet `fix_info` is widened from 8 to 12: the four new entries are the NED velocity at the acquisition time and the reported speed sigma, or −1 when there is no velocity.
  - *Velocity error model.* White noise per axis, `Sensor.GPS.VelocityOutput.Sigma`, 0.10 m/s, twice the MAX-M10S static figure. Two further terms, both 0 by default: an optional first-order lag (`LagTau`) and a constant bias.
  - *Random stream.* The velocity noise draws from its own random stream, derived from the GNSS seeds, so every position error is unchanged.
  - *MEKF update.* After the position update, at the same fresh, valid epoch, the MEKF fuses z = v_meas against zhat = v − a·(age + `gnss_vel_lag`), with a = C_nb·(f − b_a) + g.
  - *Jacobian.* H = [age·C_nb·[f×], I, 0, 0, age·C_nb, 0].
  - *Noise and gate.* R = (reported sigma)² + (`LatencyAccelerationSigma`·age)², with its own 3-dof gate at 16.27.
  - *Bias and `s` learning.* Bias and `s` learning follow the position update's rules. In-flight `b_a` learning is off by default.
  - *Model edits.* GNSS Consume packet 11 → 15. New MEKF output 14 (attempted, accepted, NIS, residual norm), logged as `gnss_vel_updates`.
- *Off equals the model:* with `MEKF.gnss_vel_enabled = false`, `checkNavigationMonteCarlo` on the prototype gives R1 = 0 for both baselines (10 runs each; 36 PASS, 0 FAIL, 38 INFO).
- *Independent review* (`gnc-physics-reviewer`, static). No high-severity finding: frames, signs and Jacobian consistent with `injectError`; no truth in the filter; the velocity stream does not overlap the position streams (offset about 1.5e9 draws).
  - Medium: an unmodelled receiver lag is not in zhat (measured below).
  - Medium: the per-step `b_a` and `s` step limits are spent once by the position update and again by the velocity update.
  - Low: the velocity is fused even when the same epoch's position was rejected.
- *Campaign.* 30 paired flights per case, seed 20261014, so run k has the same draws in every case.
  - IREC: `stressed` and `calibrated`, airbrake disabled (CTL-01), ignition + 32 s.
  - Calisto: `rocketpy-airbrakes`, mode 5 closed loop, ignition + 36 s.
  - The 4 g limit (`SensorScenario = 'gnss-dynamics-limit'`) is off and on throughout.
  - Burnout is the sampled motor's last static-fire time.
  - Paired differences of |x| with 95 % t intervals.
- *Navigation, IREC (no velocity update → velocity update; RMS over runs unless noted):*

  | Case | Coast speed error RMS [m/s] | Vertical speed error, burnout + 1 s / + 3 s [m/s] | Coast velocity NEES/3 | Apogee altitude error RMS [m] | Coast attitude RMS [°] |
  |---|---|---|---|---|---|
  | stressed, 4 g off | 0.88 → 0.13 | 1.06 → 0.08 / 0.63 → 0.09 | 0.23 → 0.55 | 2.40 → 0.20 | 6.2 → 4.8 |
  | stressed, 4 g on | 1.69 → 1.20 | 0.81 → 0.08 / 0.48 → 0.09 | 0.25 → 0.55 | 2.41 → 2.01 (n.s.) | 7.1 → 4.9 |
  | calibrated, 4 g off | 0.41 → 0.12 | 0.75 → 0.07 / 0.53 → 0.08 | 0.11 → 0.50 | 2.44 → 0.19 | 1.24 → 1.02 |
  | calibrated, 4 g on | 0.64 → 0.51 | 0.44 → 0.07 / 0.48 → 0.08 | 0.10 → 0.49 | 2.45 → 2.08 (n.s.) | 1.32 → 1.07 |

  - With the 4 g limit on, the coast speed RMS stays above 1 m/s: the fix is invalid 0.7–4.2 s after ignition (SEN-05), so the coast window starts with the boost's velocity error until the fix returns. From the first fix on, the vertical speed error is the same as with the limit off.
  - No velocity fix was rejected (0 to 0.03 per flight). The mean velocity NIS was 1.8–1.9, below the 3 expected.
  - *Regressions.*
    - With the 4 g limit on, coast position NEES/3 rises from 0.77 to 3.3 (stressed) and from 0.80 to 5.1 (calibrated). After the outage, the velocity update shrinks the position covariance faster than the position error recovers.
    - Stressed attitude error at apogee: +2.2° [0.4, 4.1] (5.1 → 7.3°). The calibrated profile is unchanged (1.16 → 1.19°).
- *Calisto mode 5 closed loop (stressed).*
  - *Default target.* With the default 3000 m AGL target the dispersion decides: the natural apogee (brakes retracted) is 3701 ± 142 m. 27 of 30 flights end 60–500 m high whatever Navigation does, so the miss cannot be compared.
  - *Per-flight targets.* Each flight was therefore given a target 40 m or 300 m below its own natural apogee, with the mode 5 curves rebuilt for that target. This is a test design: the target is onboard configuration, not truth used in flight.

  | Target below natural apogee | 4 g limit | Apogee miss RMS, no velocity update → with [m] | Paired change of \|miss\| [m] |
  |---|---|---|---|
  | 40 m | off | 12.9 → 4.1 (max 34.7 → 13.8) | −6.5 [−9.8, −3.2] |
  | 40 m | on | 18.0 → 4.4 (max 45.8 → 14.0) | −8.6 [−13.6, −3.6] |
  | 300 m | off | 3.9 → 0.39 (max 11.3 → 1.2) | −2.7 [−3.6, −1.7] |
  | 300 m | on | 4.5 → 1.75 (max 11.2 → 3.6) | −2.1 [−3.2, −0.9] |

  - Calisto navigation, 4 g off (no update → update):
    - coast speed RMS 2.8 → 0.13 m/s;
    - coast velocity NEES/3 4.1 → 0.53;
    - coast attitude RMS 17.7 → 5.4°.
  - The baseline overconfidence and attitude error during brake deployment are not studied here.
- *Sensitivity (IREC stressed).*
  - *Noise.* With 0.5 m/s noise (reported 0.5) the gain stays, at about half: coast speed RMS 0.33 m/s, vertical speed error at + 1 s 0.20 m/s, apogee altitude error RMS 1.15 m. 0.13–0.17 velocity fixes were rejected per flight.
  - *Receiver velocity delay.* The receiver applies a first-order lag of τ = 0.1 s, updated at the 10 Hz epochs. Its effective delay on a ramp is Ts·(1−α)/α ≈ 0.058 s, with α = 1 − e^(−Ts/τ). `gnss_vel_lag` is the delay assumed by the MEKF.

    | 4 g limit | Assumed delay [s] | Coast vertical speed RMS [m/s] | Vertical speed error, + 1 s RMS [m/s] | Coast velocity NEES/3 | Coast position NEES/3 | Apogee altitude error RMS [m] | Velocity fixes rejected per flight |
    |---|---|---|---|---|---|---|---|
    | off | no update | 0.43 | 1.06 | 0.23 | 0.81 | 2.40 | — |
    | off | (no receiver lag) | 0.07 | 0.08 | 0.55 | 0.80 | 0.20 | 0 |
    | off | 0 | 2.11 | 5.89 | 19.6 | 97 | 2.83 | 50.5 |
    | off | 0, R + 1 m/s | 0.96 | 2.36 | 2.4 | 23 | 5.11 | 5.3 |
    | off | 0.05 | 0.14 | 0.17 | 0.24 | 3.9 | 1.15 | 0 |
    | off | 0.10 | 0.53 | 0.46 | 1.05 | 10.7 | 2.73 | 0 |
    | off | 0.15 | 1.06 | 0.62 | 2.6 | 7.3 | 5.89 | 10.4 |
    | on | no update | 0.40 | 0.81 | 0.25 | 0.77 | 2.41 | — |
    | on | 0 | 0.85 | 1.42 | 23.4 | 30 | 10.3 | 0.1 |
    | on | 0.05 | 0.19 | 0.24 | 0.23 | 3.5 | 2.87 | 0 |

  - *Reading.* A velocity delay of a few hundredths of a second, if not modelled, makes the update worse than no update. Compensating the effective delay recovers most of the gain. An error of about 0.05 s in the assumed delay gives most of it back.
  - This prototype's lag is an assumption, not receiver data.
- *Not tested:* in-flight `b_a` learning from the velocity update (`acc_bias_flight_enabled` stays off); the shared step limits (reviewer M2); the 2-of-3 apogee logic (decision 20); wind scenarios; Delay > 0; packet loss; a correlated velocity error; the IREC closed loop (CTL-01).
- *Decision:* section D item 45. Evidence in section E.

**NAV-20, decision 45 option 4 implemented (2026-12-17): GNSS velocity update as a setting, off; receiver delay test T12.** Branch `nav20-gnss-velocity`, uncommitted when written. NavigationRocketPlant after it: SHA-256 `07869030a95f214921f6f6b64cf99d76643bf1b42b17694d7561d3aa92b0f20a`. The model diff is the code of `Sensors/GNSS/GNSS Receiver`, `GNSS Consume` and `GNC/Navigation/State Estimation/MEKF`, plus two new blocks (`GNSS_vel_dimensions`, `GNSS_Vel_Log` → `gnss_vel_updates`). No other block parameter changed (scripted comparison of every chart and block parameter).
- *Receiver (plant).*
  - The packet `fix_info` grows from 8 to 12: the NED velocity at the acquisition time and the reported speed sigma, which is −1 when no velocity is delivered. GNSS Consume (packet 11 → 15) and `gnssPacketRead` follow.
  - `Sensor.GPS.VelocityOutput` sets the velocity error model:
    - `Enabled = 1`.
    - `Sigma = 0.10` m/s per NED axis, twice the MAX-M10S static figure.
    - `ReportedSigma = 0.10` m/s.
    - `LagTau = 0` s until T12 measures it.
    - `Bias = 0`.
  - The velocity noise draws from its own stream (`rngVel` in the receiver state), so every position error is unchanged. `gnssPositionInitialize` validates the new fields.
- *MEKF (flight code), off by default (`MEKF.gnss_vel_enabled = false`).*
  - *Prediction and noise.*
    - The prediction is zhat = v − a·(age + `gnss_vel_lag`).
    - R = (reported sigma · `gnss_vel_sigma_scale`)² + `gnss_vel_sigma_add`² + latency term.
    - Gate `gnss_vel_nis_limit` = 16.27.
  - *Fixes since the prototype.*
    - (a) One accelerometer-bias step budget per epoch shared with the position update, and one `s` budget per step shared with the barometer and position updates (reviewer M2).
    - (b) With the velocity update on, the position update's correlated-error inflation uses `gnss_vel_correlated_window` = 20 s instead of 3 s. Precise velocity ties the fixes together, so the slow error is averaged longer.
    - (c) The velocity update does not correct the position: `gnss_vel_correct_position = 0` zeroes its position gain rows through a new optional `frozen_states` mask in `updateVector3`, and the Joseph form keeps P consistent.
  - *Why (b) and (c).* A time-history diagnostic showed two separate causes of the post-outage position overconfidence:
    - Stressed: the position sigma kept shrinking (1.9 → 0.4 m) while the error stayed at the 1–2 m of the GNSS slow error.
    - Calibrated: a 3 m vertical error from the boost met a Down sigma that collapsed from 3 m to 0.95 m at reacquisition, through the position–velocity correlation.
  - *Selection (IREC, 30 paired runs, 4 g limit on, coast position NEES/3, stressed / calibrated):*

    | Variant | Stressed | Calibrated |
    |---|---|---|
    | Prototype (3 s window, position corrected) | 3.32 | 5.1 |
    | 20 s window | 0.79 | 3.36 |
    | 60 s window | 0.60 | 3.30 |
    | `s` correction off | 0.80 | 3.36 |
    | Position frozen, 3 s window | 3.16 | 3.26 |
    | **Position frozen, 20 s window (built)** | **0.51** | **0.69** |

- *Results of the built defaults with the update switched on.* 30 paired runs, seed 20261014, against the update off, which is bit-identical to the model before.

  | Case | Coast vertical speed RMS [m/s] | Vertical speed error, burnout + 1 s [m/s] | Coast position NEES/3 | Apogee altitude error RMS [m] |
  |---|---|---|---|---|
  | IREC stressed, 4 g off | 0.43 → 0.07 | 1.06 → 0.08 | 0.81 → 0.60 | 2.40 → 0.24 |
  | IREC stressed, 4 g on | 0.40 → 0.14 | 0.81 → 0.08 | 0.77 → 0.51 | 2.41 → 1.53 |
  | IREC calibrated, 4 g off | 0.29 → 0.07 | 0.75 → 0.07 | 0.86 → 0.53 | 2.43 → 0.18 |
  | IREC calibrated, 4 g on | 0.26 → 0.08 | 0.44 → 0.07 | 0.80 → 0.69 | 2.44 → 1.71 |

  | Calisto mode 5, target below the flight's natural apogee | 4 g limit | Apogee miss RMS [m] | Paired change of \|miss\| [m] |
  |---|---|---|---|
  | 40 m | off | 12.9 → 4.1 (max 34.7 → 13.8) | −6.5 [−9.8, −3.2] |
  | 40 m | on | 18.0 → 4.2 (max 45.8 → 13.4) | −9.0 [−14.1, −4.0] |
  | 300 m | off | 3.9 → 0.48 (max 11.3 → 1.5) | −2.6 [−3.6, −1.6] |
  | 300 m | on | 4.5 → 1.3 (max 11.2 → 3.4) | −2.5 [−3.6, −1.4] |

  - No velocity fix was rejected in any nominal flight (0–0.03 per flight).
  - Calisto coast attitude RMS 28 → 9° (4 g off).
- *Open.*
  - Stressed attitude error at apogee +2.2° [0.4, 4.1] (5.1 → 7.3°) with the update on, while coast attitude RMS improves (6.2 → 4.8°). The calibrated profile is unchanged (1.16 → 1.19°). Cause not studied.
  - The receiver's real velocity delay is unknown. An unmodelled delay of a few hundredths of a second reverses the gains (NAV-20 study block).
- *Delay measurement (T12, `docs/procedures/imu-calibration.md`).*
  - New tool `src/navigation/calibration/gnssVelocityDelayEstimate.m`. It compares each GNSS velocity change between fixes with the IMU's kinematic acceleration integrated over the same interval shifted by a trial delay, fits a constant acceleration bias, and refines the cost minimum with a parabola.
  - It reports `Delay`, `DelaySigma` and `EquivalentLagTau`; the latter sets `Sensor.GPS.VelocityOutput.LagTau` from the measured delay.
  - A filter-type lag has a frequency-dependent delay (0.1 s at 10 Hz: 58 ms on a ramp, 44 ms at 1–1.5 Hz), so T12 asks for slow, sustained accelerations like the coast.
- *Checks (2026-12-17).*
  - `checkNavigation` 80 PASS, 0 FAIL, 13 INFO. New group V:
    - V1 off equals the position-only fix.
    - V2 applied R.
    - V3 zero residual for the age-plus-delay prediction in coast deceleration.
    - V4 attitude posterior covariance against (P⁻¹ + HᵀR⁻¹H)⁻¹ to 8e-9.
    - V5 sign: a 2° attitude error is reduced to 0.17°.
    - V6 gate.
    - V7 one bias budget per epoch.
    - V8 20 s inflation factor and applied R.
    - V10 position frozen.
    - V9 defaults and logging.
  - `checkSensors` 97 PASS, 0 FAIL, 7 INFO. New group V:
    - velocity noise 0.0999 m/s;
    - −1 sigma on invalid fixes;
    - position stream unchanged with the velocity output off;
    - a 0.1 s lag on a 2 m/s² ramp gives exactly Ts(1−a)/a·2 = 0.1164 m/s.
  - `checkGnssVelocityDelay` (new, 5 PASS):
    - an 80 ms delay recovered as 79.3 ± 1.1 ms;
    - the receiver's 0.1 s lag gives 57.9 ms against 58.2 ms, with τ 0.0997 s;
    - no delay;
    - a delay outside the search range;
    - a one-axis ground test.
  - `checkNavigationMonteCarlo` (new option `GnssVelocity`, new gate metric `gnssVelRejected`, diagnostic `gnssVelNis`):
    - update off: R1 = 0 against the existing baselines for both profiles;
    - update on: new baselines `navigation-montecarlo-{stressed,calibrated}-gnssvel.json`, then R1 = 0 on rerun;
    - every NEES/dof at or below 1.78; G1 no velocity fix rejected.
  - `checkBaroScaleEstimator` passes (changed `updateVector3`). `checkDocumentedPresets` 104 of 104.
  - Not run: `checkFlightPhase`, `checkPerformanceAnalysis`, `checkPostFlightAnalysis`, `checkAirbrakeActuator`. With the update off the flights are bit-identical, as the Monte Carlo R1 = 0 on both profiles shows.
- *Docs:*
  - `docs/procedures/imu-calibration.md` (scope, T12, section 14);
  - `docs/procedures/verification.md` (check table);
  - `docs/theory/mekf-explained.md` (section 7.5);
  - comments in `sensorSettings.m`, `mekfSettings.m` and `rocketPlantMain.m` (the 20 s inflation factor).
- *Next:* run T12 on the flight receiver, set `MEKF.gnss_vel_lag` and `Sensor.GPS.VelocityOutput.LagTau` from it, rerun the paired comparison, then decide the default (section D item 45).

### NAV-07 (High): attitude estimate inaccurate and overconfident

- **Where:** `Navigation/State Estimation/MEKF` (magnetometer and ZUPT updates); `settings/mekfSettings.m:12`, `:22`.
- **Evidence:**
  - Attitude RMS error: 3.4° on the pad, 7.9° boost, 11.2° coast, 7.2–7.6° under parachute.
  - Error at the end of pad alignment 4.06°; at apogee 14.4°.
  - Mean attitude NEES/3: 1.45 (pad), 3.7 (boost), 4.7–5.0 (coast and descent). The covariance understates the error by a factor of about 2.2 in σ.
- **Likely contributors (quantified separately):**
  - Accelerometer misalignment of 4.33° that a single pad pose cannot separate from tilt (SEN-08).
  - IGRF degree 3 vs 13 reference: 2.4° (NAV-03).
  - 1 µT magnetometer bias ≈ 2.4° of heading; magnetometer misalignment 3.46°.
  - Gyro bias frozen in flight while truth drifts (NAV-15); 1% gyro scale factor at high roll rate.
  - None of these correlated errors is modeled; magnetometer updates at 50 Hz treat them as white.
- **Proposed action:** decide the IMU calibration intent first (SEN-04). Then add states or consider-covariance for magnetometer bias/misalignment and the reference-model error, lower the magnetometer update rate or decorrelate its noise, and tune Q/R against NEES across a Monte Carlo set.
- **Verify:** mean NEES/3 within the χ² band across ≥ 50 Monte Carlo runs; attitude RMS against a requirement still to be defined.
- **Update (2026-12-01, later): improved, see the "NAV-07 study" and "NAV-07 B, C, D" blocks at the top of this section.** The main driver was `sigma_g` = 0.2 (attitude magnetometer-driven, covariance ≈ 24°); with the rate-scaled gyro noise and `sigma_g` 0.1 the 10-run Monte Carlo gives apogee attitude 3.45° / 1.61° (stressed / calibrated, from 3.82° / 3.05°) and stressed attitude NEES/3 ≈ 1.3. Magnetometer calibration is now a procedure (T10). Still open: onboard application of calibration (NAV-18), the spin-up integration error (NAV-13, trapezoidal step not adopted), pessimistic calibrated covariance.
- **Status (2026-12-01): open.** Contributors addressed so far: SEN-04 (error profiles), NAV-03 (onboard degree 13), NAV-15 (via SEN-02) and NAV-30. Latest 10-run Monte Carlo (after NAV-09), stressed / calibrated: pad-end attitude error 3.46° / 0.93°, apogee attitude RMS 4.90° / 3.82°; the calibrated attitude NEES/3 is ≈ 0.06, so the filter is now pessimistic there. The NAV-32 trial showed that the remaining stressed error is the uncalibrated magnetometer (hard iron, soft iron, mounting) entering through the full-vector update, which has to stay because it is the only tilt reference after liftoff. Remaining options: magnetometer calibration (SEN-22 ellipsoid fit; not covered by `docs/imu-calibration-procedure.md`), magnetometer bias/misalignment states or consider covariance, a lower magnetometer update rate, and retuning `sigma_mag`/`sigma_g` against Monte Carlo NEES. The MEKF still fuses the magnetometer at 50 Hz with no innovation gate (NAV-24; gate added 2026-12-02).
- **Review summary (2026-12-13), proposed addition:** Define separate acceptance criteria for physical attitude accuracy and covariance consistency.
- **Status (2026-12-14): open, re-measured under the defaults of 2026-12-13 (temperature on)** (block "NAV-07 re-measurement" above, after NAV-27). The committed baselines reproduce at `e524c64`. The 2026-12-02 status (calibrated attitude pessimistic) holds only without the gyro scale-factor temperature term: with it, 3 of 10 `calibrated` runs reach 13–20° coast attitude RMS and are overconfident (coast NEES/3 1.3–3.2), because `gyro_rate_noise_k` has no temperature term. Raising k makes the covariance cover them but leaves 10–15°; a roll-axis scale-factor state or the onboard thermal correction are the remedies that can remove it. **Decision 37 on standby (your decision 2026-12-14)**; the temperature model is off by default since the same day (decision 38), so the default flights no longer carry the term.

#### NAV-07 thermal-off study

**2026-12-14 · Open · SEN-22, NAV-18, PA-04, VAL-05.** Fixed magnetometer
errors were the main source of excess attitude NEES in the tested `stressed`
configuration. Decisions 37 and 38 stand. This study used raw sensor outputs
with thermal errors disabled.

**All 100 flights.** Mean attitude NEES/3 was 1.476 in boost and 1.527 in
coast. Mean coverage of the nominal 95% ellipsoid was 83.68% and 82.30%.
For each sampled magnetometer, a separate calculation swept the field through
one full roll at the initial inclination and computed the RMS direction error
from the sensor parameters alone. Its Spearman correlation with NEES/3 was
0.952 in boost and 0.959 in coast. This predictor uses only simulated inputs.

**Matched controls.** Ten flights spanning the original NEES distribution
were each replayed with the baseline and eight individual changes. The table
gives means over those same ten flights. Each change starts from the baseline.

| Simulated condition | Boost NEES/3 | Coast NEES/3 |
|---|---:|---:|
| Original thermal-off cases | 1.436 | 1.540 |
| Remove magnetometer mounting rotation | 0.565 | 0.574 |
| Remove hard-iron bias | 0.727 | 0.810 |
| Remove magnetometer scale and cross-axis errors | 1.513 | 1.497 |
| Remove all three magnetometer error groups | 0.092 | 0.085 |
| Match gyro g-sensitivity to the onboard value | 1.429 | 1.541 |
| Remove gyro scale and geometric errors | 1.423 | 1.485 |
| Remove accelerometer bias, scale and geometric errors | 1.419 | 1.540 |
| Remove the environmental magnetic anomaly | 1.406 | 1.526 |

Removing the three magnetometer error groups together lowered NEES in
both phases for all ten pairs. Coverage reached 100% in both phases and
NEES/3 fell well below 1, indicating conservative covariance. The individual
effects interact. Removing gyro scale and geometric errors reduced mean
coast attitude RMSE from 5.80° to 3.89° despite the small change in NEES/3.

**Direction matters.** Projecting the attitude error and covariance onto
the field axis and its perpendicular plane gave the following normalized
NEES for the ten baseline replays. The reference is 1 in each column.

| Window | Along field (1 degree of freedom) | Perpendicular (2 degrees of freedom) |
|---|---:|---:|
| Final second before liftoff | 1.017 | 3.091 |
| Boost | 0.204 | 2.043 |
| Coast | 0.177 | 2.176 |

The discrepancy perpendicular to the field was already present before
liftoff. See [MEKF limits](../theory/mekf-explained.md#10-limits-of-the-design).
These selected replays isolate simulated error sources. They cannot establish
the performance of a calibration algorithm or the installed hardware.

**Proposed follow-up.** Compare the existing T10 ellipsoid fit and
accelerometer alignment with the [offline refinement of Kok and Schön](https://arxiv.org/abs/1601.05257)
using [independent bench data](../procedures/imu-calibration.md#proposed-t10-comparison-with-kok-and-schön).
Evaluate [accuracy and consistency separately](../procedures/monte-carlo.md#comparing-magnetometer-calibrations).
Neither method was fitted in these replays. See [local evidence](#nav-07-thermal-off-evidence).

### NAV-08 (High): boost-phase velocity and position overconfident

- **Where:** `mekfSettings.m:13` (`sigma_a`), `:64` (`acc_bias_flight_enabled = false`); MEKF propagation.
- **Evidence:** during the 50–54 s boost, velocity RMS error is 14.2 m/s (≈15 m/s peak) and position RMS 10.9 m (≈16 m peak). Mean NEES/3 is 58 (velocity) and 49 (position). GNSS NIS spikes to ≈30. GNSS recovers the errors within ≈10 s of burnout.
- **Root cause:** the 10.2% accelerometer scale factor and misalignment produce errors proportional to specific force (≈17 m/s² at 17 g). The pad-estimated `ba` only absorbs their 1 g value and is frozen in flight; `sigma_a = 1 (m/s)/√s` cannot represent errors of that size.
- **Proposed action:** after SEN-04, either add accelerometer scale-factor/misalignment states or inflate Q in proportion to |f| during the burn.
- **Verify:** boost NEES within the band; velocity error at burnout against a requirement.
- **Status (2026-12-01): boost covariance consistent; the error itself stays open in NAV-18/NAV-19.** The evidence above predates the BMI088 sensors (Sensors batch B). Boost velocity RMS fell to 4.2 / 3.3 m/s (stressed / calibrated) after Navigation batch A, and 3.75 / 3.19 m/s with NEES/3 0.73 / 1.55 after NAV-22 (single seed). After NAV-12 and NAV-09 the 10-run Monte Carlo gives boost velocity NEES/3 0.40 / 1.15 and boost position NEES/3 0.34 / 1.61. Scale-factor/misalignment states (the other half of the proposed action) remain open as NAV-19.
- **Review summary (2026-12-13), proposed addition:** Compare predicted uncertainty bounds with observed velocity and position error coverage by flight phase. Folded into PA-04 (your decision).

### NAV-09 (Medium): truth leaks into mode switching and initialization

- **Where:**
  - `Navigation/State Estimation/Compare To Constant` (clock < `stationaryTime`) drives `zeroUpdate`, `estimate_bias` and `use_acc_tilt`.
  - `rocketPlantMain.m:57` sets `stationaryTime = Rocket.IgnitionTime` (truth).
  - `rocketPlantMain.m:61` sets `q0 = RocketInitialState(7:10)` (the true initial attitude).
- **What:** the filter stops its zero-velocity/position updates exactly at the true ignition time (truth liftoff is 50.34 s). If ignition happened earlier than configured, the zero-position update would fight real motion. A real system needs launch detection from sensors. Starting from the true attitude hides initial-alignment errors, although the 50 s pad alignment then moves the estimate anyway (4.06° at t = 50 s).
- **Proposed action:** detect launch from measured specific force; initialize attitude from accelerometer/magnetometer leveling or a perturbed truth.
- **Verify:** scenarios with ignition-time offsets of ±1 s and perturbed initial attitude.
- **Status: fixed 2026-12-01** (see the NAV-09 block above; the line numbers above are the original ones). `Compare To Constant` is replaced by the `Launch Detector` block (1.5 g, 5 consecutive samples, 5 s minimum time; `MEKF.launch_detect_enabled`), and `q0` is the zero quaternion, so the MEKF aligns by TRIAD from its first accelerometer and magnetometer samples (`MEKF.init_attitude_from_sensors`). Checked with synthetic force steps (`checkNavigation` L1–L4), the nominal flight and a 10-run Monte Carlo; the ±1 s ignition-offset scenario of *Verify* is not recorded.

### NAV-10 (Medium): accelerometer-tilt update can never execute

- **Where:** MEKF code (`if use_acc_tilt && ~zeroUpdate ...`); since NAV-09 both inputs came from the same `Launch Detector` output `stationary` (before, the same `Compare To Constant` output, t < `stationaryTime`).
- **What:** the condition is never true, so `MEKF.sigma_acc_tilt` and `MEKF.acc_gate` have no effect. Under parachute in steady descent, specific force ≈ −gravity, so a gated tilt update could help attitude.
- **Proposed action:** decide whether a flight-phase tilt update is wanted (with a proper gate), or remove the branch and its settings.
- **Status: fixed 2026-12-01** (see the NAV-10 block at the top of this section). Your decision: the accelerometer is used for attitude only on the launch pad. The branch and the `use_acc_tilt` input are removed; the stationary accelerometer update (tilt and bias, `sigma_acc_b`) is unchanged. The settings `sigma_acc_tilt` and `acc_gate` stay, because the legacy `Navigation.slx` MEKF still reads them.

### NAV-11 (Medium): barometer measurement variance overstated

- **Where:** `mekfSettings.m:23`, `:58` (σ_baro_p = 10 Pa plus `baro_scale_pressure_model_sigma` = 30 Pa, i.e. 31.6 Pa).
- **Evidence:** mean pressure NIS in flight is 0.035 (expected ≈1 if consistent): the variance is ≈30× larger than the actual innovations. The barometer therefore contributes little, and the vertical channel leans on GNSS.
- **Risk:** during a GNSS outage (not exercised in the run) the vertical channel would be weakly constrained.
- **Proposed action:** retune using an outage scenario; consider a correlated-error state for the profile mismatch instead of large white noise.
- **Status: retuned 2026-12-01** (see the NAV-12/NAV-11 block above): `sigma_baro_p` 10 → 5 Pa and `baro_scale_pressure_model_sigma` 30 → 8 Pa. Neutral for accuracy and vertical NEES in a 10-run Monte Carlo. The pressure NIS stays ≈ 0.13–0.2 because the pink noise is slow and the filter follows it, so the vertical position NEES, not the NIS, is the consistency check. The GNSS-outage scenario was not run, so the vertical channel without GNSS is still unchecked. *Update 2026-12-05:* the outage scenario has now been run for one forecast day (apogee error −24 m for a loss at 8 s, −2.6 m at 20 s); see NAV-33.

### NAV-12 (Low): GNSS correlated error fused as white

- **What:** the receiver's slow error (τ = 60 s) is fused at 10 Hz as independent. Coast position NEES/3 is 6.0. Mean GNSS NIS in flight is 2.06 (expected 3); 5.1% of fixes exceed the 95% bound. Pad NIS (≈7) is raised by the simultaneous 1 cm zero-position update and one realization of the slow error.
- **Proposed action:** a first-order Gauss–Markov GNSS error state, or a decimated GNSS update rate.
- **Status: fixed 2026-12-01** by neither option: the correlated share of each reported fix variance is inflated by the N-fix factor M (`MEKF.gnss_correlated_enabled`, 3 s window, M = 29.5; see the block above). 10-run Monte Carlo coast vertical NEES 5.2 → 1.05 / 1.16 (stressed / calibrated); horizontal NEES/2 is now pessimistic (0.38–0.42). The error-state option was set aside because the 16-state layout is hard-coded in the block, helpers, ports, logs and tests.

### NAV-13 (Low): first-order discretization

- **Evidence (P1–P3, S1–S3):**
  - `Phi = I + F·dt`: the velocity←attitude block is 6.0% off at boost (|f| = 150 m/s², |ω| = 3 rad/s); position←attitude (0.03 m/rad) and position←accel-bias terms are missing.
  - The strapdown step uses the end-of-interval rotation with point samples: 0.25 m/s and 0.53 m error after 4 s at constant rates, 0.99 m/s and 1.96 m under 2 Hz coning.
- **Proposed action:** second-order Phi or Van Loan; midpoint/trapezoidal rotation; coning/sculling with increment sensors (SEN-16).
- **State (2026-12-01):** unchanged (`Phi = eye(16) + F*dt`, no position←attitude or position←accelerometer-bias block, end-of-interval rotation). `checkNavigation` P1 guards the velocity←attitude error at < 10 % (currently 6.0 %).
- **State (2026-12-02):** the attitude step is trapezoidal (`MEKF.gyro_trapezoid_enabled`, NAV-07 follow-up; `checkNavigation` T1–T6). Still open: second-order Phi, the position←attitude and position←accelerometer-bias blocks, the coning correction (1/12)(ω_prev × ω)dt² and sculling (T4: 0.0064° after 4 s of 2 Hz coning).
- **State (2026-12-02, later):** the transition order is `MEKF.phi_order` (Taylor series of expm(F·dt); order 2 includes the position←attitude and position←accelerometer-bias blocks; `checkNavigation` P3/P4). Default 1 (your decision 2026-12-02; block "NAV-13 (2026-12-02)" at the top of this section). Still open: Van Loan Qd, the coning correction and sculling.

### NAV-14 (Low): simplified gravity and Earth rotation

- **What:** the filter uses g0 = 9.80665 m/s², while truth at the pad is 9.79133 m/s² (0.0153 m/s² difference, ≈0.77 m over 10 s unaided; partly absorbed by `ba` on the pad). Coriolis is ignored by the filter but included in truth (≈0.04 m/s² at 300 m/s).
- **Proposed action:** Somigliana gravity at the estimated altitude; optional Coriolis term.
- **Status:** gravity fixed 2026-12-01 (WGS-84 normal gravity at the site latitude and the estimated height, `functions/aux_MEKF/mekfNormalGravity.m`, also in the stationary update; `checkNavigation` G1–G2). Coriolis and Earth rate are still not in the filter.

### NAV-15 (Low): gyro bias frozen in flight

- **What:** `estimate_bias` is false after `stationaryTime`. With the current truth gyro random walk (SEN-02), the bias error at landing is ≈[−1.5, 0.8, −1.4] °/s. The covariance grows with `sigma_bg`, so this is partly accounted for. The impact shrinks if SEN-02 is corrected.
- **Status: closed 2026-12-01.** With the interim 3e-6 rad/s/√s random walk (SEN-02) and `MEKF.sigma_bg` matched to it, the frozen bias is no longer a significant error. The residual was gyro g-sensitivity, now compensated (NAV-30: pad gyro-bias error 0.002 °/s, 0.006 °/s at landing).
- *Observability (2026-12-11, NAV-27):* no flight window adds gyro-bias information beyond the pad (σ_post/σ_prior ≥ 0.99, both profiles). Estimating it in flight would leave its σ (0.0054 °/s) and the attitude σ unchanged in the filter covariance. A bias shift at ignition smaller than about 0.1 °/s would go unseen either way (NAV-27 block in section B3).

### NAV-16 (Low): no post-landing handling

- **What:** the filter stays in flight mode after touchdown. Together with ENV-17 this gives an ≈8 m/s velocity error spike and attitude drift after 275 s. Treat the landed phase as out of scope for metrics, or add stationary re-detection.
- **State (2026-12-01):** unchanged; the `Launch Detector` (NAV-09) latches at launch and never returns to the stationary mode.
- **Linked (2026-12-07):** NAV-34 proposes a LANDED phase; the stationary re-detection itself would sit in Navigation next to the Launch Detector, so that the MEKF needs no phase input.
- **Measured (2026-12-09, ENV-17).** The touchdown transient lasts about 10 s: vertical-velocity error equal to the descent rate, altitude 2–3 m below the ground, attitude error up to 16° at 4–5 s; no gate rejections and no lasting attitude drift. An impact the IMU sees (`Rocket.GroundImpactDecel`, ENV-17, 0 by default) removes most of it. The re-detection itself is still missing.

### NAV-17 (Medium): Navigation test coverage

- **What:** no tracked check covers Navigation. Local-only checks: `checkBaroScaleEstimator` passes 7 of 7 cases; `checkBaroScaleIntegration` passes but needs arguments (the embedded source file, `MEKF`, `GNSSConfig` and an output folder), so it can't be called directly.
- **Proposed action:** turn `nav_isolated.m` (conventions, Jacobians by finite differences, Phi, strapdown) and a NEES Monte Carlo into tracked checks, plus a no-argument wrapper for `checkBaroScaleIntegration`.
- **Status: fixed 2026-12-01 (except the NEES Monte Carlo).** `Navigation/tests/checkNavigation.m` extracts the embedded MEKF, LLA/NED, field-model and truth-gravity code into a temporary folder (the model is never saved) and checks conventions (C1–C4), Jacobians (J1–J5), Phi (P1 regression guard < 10 %, currently 6.0 %), strapdown (S, information), onboard gravity vs truth (G1, and G2: no drift at rest), the magnetic reference (R1), the bias prior (I1), the NAV-10 wiring (D1, information; replaced 2026-12-01 by checks A1–A3), and runs `checkBaroScaleEstimator` and `checkBaroScaleIntegration` on the embedded MEKF (B1–B2). The full-flight NEES statistics stay a scratch script (`nav_fullsim2.m`) until a Monte Carlo NEES check is designed.
- **Monte Carlo check added 2026-12-01 (rest of NAV-17).** `tests/checkNavigationMonteCarlo.m`, the tracked form of the scratch harness (`mc_nees.m`/`mc_padend.m`) used for NAV-12, NAV-11, `sigma_a`, NAV-09, NAV-10 and NAV-07; see the NAV-17 block at the top of this section.
- **Review summary (2026-12-13), proposed addition:** Retain fixed-seed regression campaigns and evaluate performance on independent runs.

### NAV-18 to NAV-23: accelerometer bias estimation

Added 2026-11-30 at your request, from `acc_bias_study.m`.

**What the estimate absorbs (deterministic error budget from `sensorSettings.m`, m/s²):**

| Flight condition | Additive bias | Scale factor (10.2%) | Misalignment (4.33°) | Total error |
|---|---|---|---|---|
| Pad (1 g) | 0.001 | 1.00 axial | 0.45 / 0.40 lateral | [−0.44, 0.38, 1.05] |
| Boost (≈17 g) | 0.001 | 17.3 | 7.4 / 7.4 | [−8.2, 8.2, 17.5] |
| Coast (−1.7 g drag) | 0.001 | −1.7 | 0.74 | [0.82, −0.82, −1.73] |

**Evidence:**
- **Pad estimate at t = 50 s:** [0.049, 0.425, 1.015] vs effective error [−0.441, 0.307, 1.127]. The axial component is captured (scale factor × 1 g plus 0.015 m/s² from using g0). The x-axis 0.49 m/s² went into attitude, because 1 m/s² of horizontal bias equals 5.8° of tilt on a single pose. This explains much of the ≈4° alignment error (NAV-07).
- **After freezing:** 19.8 m/s² of error is left unmodeled during boost (NAV-08).
- **Existing in-flight learning experiment** (`MEKF.acc_bias_flight_enabled = true` via a temporary InitFcn override): coast velocity RMS 1.94 → 1.91 m/s, boost velocity NEES/3 58 → 57, coast RMS of |ba − effective error| 1.60 → 1.59 m/s². No meaningful benefit: the error follows specific force, and learning is gated off above 2 g and rate-limited to 0.1 m/s² per second.

**Items:**

- **NAV-18 (High): pre-flight calibration.** A 6-position or tumble calibration of the actual IMU (ideally at several temperatures); correct scale factor, misalignment and bias before the filter, leaving the bias state only the residual. This is the largest single improvement: with a residual scale factor of 0.1–0.5% instead of 10.2%, the boost error drops roughly 20–100×. *Linked:* SEN-04, SEN-20, VAL-01. *Verify:* boost NEES and burnout velocity error with calibrated sensor settings.
  - *Status (2026-12-01): procedure and offline tools in place; calibration not done.* `docs/imu-calibration-procedure.md`, `functions/aux_Calibration`, `runImuCalibration.m`/`runImuAllan.m` and `tests/checkImuCalibration.m` (see SEN-20) are on main. The `calibrated` sensor profile stands in for the result, with placeholder residuals. Open: calibrate the real IMU, replace the placeholders with measured residuals (a calibration edit that needs your approval), and decide whether the correction runs on board (the model has no correction block; the MEKF only takes `MEKF.gyro_gsens_matrix`, NAV-30). The procedure does not cover the magnetometer, which NAV-07 now needs most.
  - *Status (2026-12-02): onboard correction in place* (see the NAV-18 block at the top of this section). The magnetometer is covered by T10 since 2026-12-01. Still open: a real IMU calibration, a measured systematic (Type B) uncertainty budget to replace the profile floor, magnetometer columns in `runImuCalibration`.
- **NAV-19 (High): scale-factor/misalignment states.**
  - *What:* add 3 accelerometer scale-factor states, plus 3–6 misalignment states, with priors from datasheet or calibration. Velocity error dynamics gain `−C·diag(f)·δSF` and the misalignment terms.
  - *Observability:* the boost's specific-force swing (1 g → 17 g → −1.7 g) with GNSS and barometer makes the axial scale factor observable. If observability is weak, carry them as consider (Schmidt–Kalman) parameters instead, which keeps the covariance consistent.
  - *Verify:* observability Gramian or covariance reduction over the boost; NEES over a Monte Carlo set.
  - *Observability (2026-12-11, NAV-27):* only the axial scale factor is observable: boost σ_post/σ_prior 0.28 (stressed) and 0.77 (calibrated) with GNSS, 0.79 and 0.99 without. The lateral ones are not (1.000 in every flight window), and on the pad the axial one aliases with the axial bias. A state would improve the burnout velocity (σ(v_N) 1.65 → 0.92 m/s, stressed) but not the coast or apogee covariance.
  - *Status (2026-12-01):* not implemented; the filter has 16 states. NAV-22 covers the effect in the covariance only.
- **NAV-20 (Medium): GNSS Doppler velocity.** The MAX-M10S provides velocity (about 0.05 m/s), but the Sensors model does not output it (`sensorSettings.m` keeps velocity settings as legacy). A velocity update sees accelerometer errors after one integration instead of two, so bias/scale learning is much faster. Requires a Sensors output plus an MEKF update; check the receiver's dynamics limits (SEN-05). *Status (2026-12-01):* open; the `GNSS Receiver` block still states that no velocity measurement is generated.
  - *Sensor additions survey (2026-12-09, section G):* ranked first. With the 4 g limit enforced the fix is invalid only 0.7–4.2 s after ignition (SEN-05: 50.70–54.18 s with the 50 s pad, the 1 s reacquisition included), so velocity would be available through the coast, when the airbrake acts. Velocity needs the age correction more than position does: at the coast deceleration (below 4 g, since the limit does not trip after burnout), 0.1 s of uncorrected age is up to about 4 m/s (estimate). The 0.05 m/s datasheet figure is a static value, so it is optimistic in flight (tracking-loop stress, SEN-23). The receiver block already reads the truth velocity for its envelope check. Gain not measured.
  - *Status (2026-12-16): scratch prototype measured* (decision 25, option 1). Large coast-velocity and closed-loop apogee gains. An unmodelled receiver velocity delay reverses them, so the receiver's effective delay must be measured or modelled. See the NAV-20 study block at the end of the dated blocks in this section.
  - *Status (2026-12-17): built as a setting, off (your decision 45: option 4).* Receiver velocity output on; MEKF update `MEKF.gnss_vel_enabled = false` until the receiver's velocity delay is measured with procedure T12. See the NAV-20 implementation block in this section.
- **NAV-21 (Medium): pad tilt-vs-bias ambiguity.**
  - Use the surveyed rail elevation and heading as an attitude measurement on the pad, which makes horizontal bias observable.
  - Replace the 3 m/s² initial bias σ (`rocketPlantMain.m:73`) with a calibration-based value (e.g. ≈0.05 m/s² after calibration).
  - *Verify:* alignment error at t = 50 s and bias estimate vs effective error.
  - *Status:* bias prior done 2026-12-01 (P0 accelerometer-bias σ = the active profile's 1 g error budget in `rocketPlantMain.m`; `checkNavigation` I1). ~~The rail-attitude measurement is open.~~ Rail attitude update added 2026-12-02, off by default (`MEKF.rail_update_enabled`; block "NAV-21 study (2026-12-02)" in section B3). Open: the full launcher attitude (roll from the rail buttons), alignment while the rail is raised, pad sway.
- **NAV-22 (Medium): honest covariance with unmodeled errors.** Scale accelerometer process noise with |f| during the burn, e.g. σ² ∝ (k·|f|)², with k equal to the residual scale-factor uncertainty. This fixes the overconfident boost NEES even when errors are not estimated. *Where:* MEKF `Qc(4:6,4:6)`; settings `sigma_a`. *Verify:* boost NEES within the χ² band. *Status: implemented 2026-12-01* (see the NAV-22 block above; `MEKF.acc_force_noise_enabled`, k and c from the profile).
- **NAV-23 (Low): local gravity in the stationary update.** Use Somigliana gravity at the pad instead of g0 = 9.80665 in `ZeroUpdateKalmanFilter`, removing the 0.015 m/s² absorbed into the vertical bias. Together with NAV-14. *Status: fixed 2026-12-01* with NAV-14 (the stationary update receives the same local `g0`).
- **Also relevant:** bias process modeling (per-run turn-on draw, Allan-fitted Gauss–Markov instability, temperature) in SEN-18/SEN-21; the evaluation reference in PA-02.

### NAV-30 to NAV-32: items found in the fix phase

The full records are the dated blocks at the top of this section; these entries only index them.

- **NAV-30 (Medium): gyro g-sensitivity not compensated.** *Where:* MEKF block (`gyro_c`), `mekfSettings.m` (`MEKF.gyro_gsens_compensation`, `MEKF.gyro_gsens_matrix`), `rocketPlantMain.m`. *Status: compensation added 2026-12-01*, default on; pad gyro-bias error 0.06 → 0.002 °/s, flight attitude about unchanged. Open: replace the profile matrix with the one measured by calibration test T3.
- **NAV-31 (Low): `Navigation.slx` carries an older MEKF.** *Status: decided 2026-12-01* (legacy replay model; fixes not ported; `main.m` header and warning `Navigation:LegacyModel`). Remaining facts: it shares `sensorSettings.m` and `mekfSettings.m` with the RocketPlant model, and `main.m` calls a personal toolkit (`satk_initialize`, `shareMATLABSession`), so it only initializes on the author's setup.
- **NAV-32 (High): the full-vector magnetometer update tilts the attitude.** *Status: decided 2026-12-01.* The heading-only update (`MEKF.mag_heading_only`) diverged in flight and is kept off; the full-vector update stays because it is the only tilt reference after liftoff. The remaining remedy (magnetometer calibration or error states) is tracked in NAV-07.

### NAV-33 (Medium): vertical channel after GNSS loss; the scale `s` freezes early

- **What:** the barometric profile `P(D,s) = Ppad·(P_ISA(h0−D)/P_ISA(h0))^s` (`baroScalePressure.m`, MEKF state 16) is learned only while a fresh GNSS fix is available (gates: |Down| ≥ 100 m, fix age ≤ 0.5 s, GNSS σ ≤ 20 m, rate cap 0.05/s, bounds 0.7–1.3, initial σ 0.10). When GNSS is lost, `s` freezes. The vertical channel then relies on the barometer with that value, so the apogee error depends on *when* GNSS is lost. This closes the open point of NAV-11 ("vertical channel without GNSS unchecked") for one atmosphere and one scenario family.
- **Set-up (2026-12-05, all run-time overrides; model and settings unchanged):** truth atmosphere = Open-Meteo GFS forecast for the IREC site valid 2026-12-06 20:00 UTC (pad +603 Pa and +3.4 K versus the standard atmosphere; temperature difference +0.5 to +5.8 K up to 3.5 km AGL), `stressed` sensor profile, 30 s flights, GNSS outage `[t 60]` s after ignition, weather dispersions off. Error = Navigation vertical position minus truth at apogee (truth apogee 4845.5 m MSL).
- **Evidence 1: freeze error versus outage start** (nominal flight, 6 random GNSS seeds):

  | GNSS lost at | `s` when frozen (sd) | apogee error mean (sd) | worst |
  |---|---|---|---|
  | 8 s | 0.9986 (0.0016) | −24.3 m (5.3) | −30.0 m |
  | 14 s | 0.9949 (0.0010) | −11.8 m (3.3) | −15.6 m |
  | 20 s | 0.9922 (0.0007) | −2.6 m (2.2) | −5.4 m |
  | never | 0.9914 (0.0004) | −0.4 m (1.4) | −1.7 m |

  The error comes from stopping early (low altitude: small log pressure ratio, `s` near 1 and noisy), not from the single-exponent profile model: by 20 s it is within 2–3 m of the healthy flight. Best single exponent over the whole forecast profile is 0.9949 (max residual 11 m; NAV-02 gave 0.9 m on the standard atmosphere); on a +15 K day it is 0.9414 (residual 11 m).
- **Evidence 2: `s` on versus off** (4-run Monte Carlo per case, `stressed`, forecast atmosphere): healthy GNSS coast RMS 1.6 m (`s` on) vs 7.5 m (off); apogee +0.2 vs +1.6 m. GNSS lost at 8 s: `s` on −24.9 m (forecast), −28.2 m (+15 K); `s` off (legacy additive ISA plus pad offset) +1.6 m on the forecast day (the additive fit happens to suit it) but **−186 m on the +15 K day**. So `s` bounds the error whatever the day; the additive path does not.
- **Evidence 3: why one nominal flight and the Monte Carlo mean differ** (GNSS lost at 8 s): the deterministic nominal seeds give −12 m and s(8 s) = 0.9947; the Monte Carlo means are −25 m and 0.9993. A seed sweep attributes it to the **GNSS noise seeds**: six random GNSS seed sets alone give s(8 s) 0.9965–1.0004 and apogee −17 to −30 m; Monte Carlo draws with the GNSS seeds reset to nominal give 0.9954–0.9967 and −10 to −15 m (all other dispersions together: sd 0.0006 in `s`, ≈ 1 m); barometer seeds alone give 0.9944–0.9953, ≈ 1 m. Over the six seeds s(8 s) correlates −1.00 with the GNSS height error in 3–8 s (−0.0009 in `s` and +2.9 m of apogee error per metre); across all 18 runs the apogee error is −3.2 m per +0.001 in s(8 s) (corr −0.93). The nominal seeds are a favourable draw (fresh-fix height error ≈ +3.4 m versus an *estimated* ≈ −0.6 m for the random seeds). **A single nominal flight understates the early-outage error by about a factor of two.**
- **Measurement pitfall (fixed in my analysis, worth keeping):** the logged held GNSS output (Sensors output 5) is a 10 Hz sample-and-hold, so comparing it with the truth at the poll time shows an apparent −9 m "GNSS low in boost" (up to 0.1 s × 300 m/s). The MEKF uses fresh fixes only, at age 0 (`Sensor.GPS.Delay = 0`), and the receiver model has no speed-dependent error. Compared with the truth at the acquisition epoch (`fix_info` row 3), the GNSS height error is +2.9 to +4.2 m (sd 1.3–1.9 m) from the pad to 20 s. Always compare at the acquisition epoch.
- **Risk:** an early GNSS loss (first ≈ 15 s) leaves a −10 to −30 m apogee-prediction error that the airbrake law cannot see; it adds to CTL-03. Not covered: dynamic, port and transonic barometer errors (SEN-06, which `s` would partly absorb in a real flight; confirmed 2026-12-08, see SEN-06: `s` absorbs the port error during the boost and freezes contaminated after an early GNSS loss), other outage lengths or windows, reacquisition, other forecast days, calibrated sensors, N larger than 4–6.
- **Proposed action:** (1) set a requirement for the apogee error after GNSS loss (no requirements document exists); (2) test options that could cut the 8 s case, none tried yet: a prior on `s` from the launch-time forecast (the pad-temperature prior, `s ≈ T_ISA/T_pad`, was judged too coarse for the healthy case, 0.003–0.007 against what is learned by 8 s, but was not tried for an outage), or a two-parameter profile (`s` plus an additive offset); (3) have Control widen its apogee uncertainty or hold deployment after GNSS loss (CTL-03); (4) repeat with calibrated sensors, larger N and a second forecast day. Delaying the learning gate cannot help an outage (`s` would never be learned), so that option is dropped.
- **Decision recorded:** `s` stays in the MEKF as state 16 (recommendation of 2026-12-05; a separate filter would either loop through the MEKF altitude or double-use GNSS). No code, setting or baseline was changed.
- *Observability (2026-12-11, NAV-27):* after a GNSS loss at ignition + 8 s, learning `s` from the barometer and IMU would only lower the apogee σ of Down from 15.3 to 13.3 m (stressed; 15.3 to 12.9 m calibrated): without GNSS, `s` and the altitude barely separate. That is a small gain (2 m of σ), not zero, and it does not address the early-loss error: that error is a bias (about −24 m) and needs a prior on `s` (proposed action 2), not a looser gate.
- **Also noted:** MATLAB `webread` of the Open-Meteo API timed out after 30 s on this machine while `curl` returned in 0.28 s, so `refreshRocketWeatherForecast` may fail on some networks (cause not identified). The tracked cache `RocketPlant/weather/open-meteo-forecast.mat` is a Calisto-site file and was not overwritten; the IREC forecast cache and the harnesses (`seed_test.m`, `seed_late.m`, `mc_s.m`, `fly_cases.m`, `irecForecastWeather.m`) were scratch files outside the repository.
- **Linked:** NAV-02 (profile model), NAV-11 (baro variance), NAV-12 (GNSS correlated error), NAV-21, CTL-03, SEN-06, ENV-06/ENV-07 (weather table and inputs).
- **Status: measured 2026-12-05**, one forecast day, no change made.

### NAV-34 (Low): no flight-phase state machine; per-phase MEKF tuning measured

- **What:** the flight phase is inferred separately in three places and is never one signal. (1) The truth plant keeps an explicit phase in its state, `x(14)` (`rocketPlantStep.m`: 0 pad, 1 launch rail, 2 free flight, 3 drogue, 4 main, 5 landed). Burnout is not a phase (thrust and mass follow the motor curve) and apogee is only a timestamp (`x(15)`, recorded when the vertical velocity first changes from up to down); nothing onboard can read it. (2) Navigation's `Launch Detector` (NAV-09) latches pad to flight when the measured force exceeds 1.5 g for 5 consecutive samples after 5 s (`mekfSettings.m`); it returns the `stationary` flag that gates the MEKF's pad updates and never returns to stationary (NAV-16). (3) Control's `Flight_enable` keeps four latches from Navigation estimates and the IMU: ascent seen (≥ 20 m AGL and ≥ 5 m/s), boost seen (specific force up ≥ 30 m/s²), coast inferred (after boost, force ≤ −3 m/s² at ≥ 5 m/s: the inferred burnout) and stop (descending at ≥ 5 m/s: the only apogee detection, never set in mode 1, CTL-06); thresholds in `airbrakeSettings.m`. There are no timers. The models have no Stateflow state chart; every block is a MATLAB Function block with its state fed back explicitly. Not modeled onboard: drogue and main logic (ENV-12) and landing (NAV-16, ENV-17).
- **Why it matters:** the same facts are derived in more than one block, apogee and landing are not states, and anything that needs the phase (recovery logic, post-landing re-detection, per-phase metrics, PA-05) has to re-derive it. No defect was found; this is a structural gap.
- **Proposal (2026-12-07; step 1 built the same day, see Implementation below):** a `Flight Phase` subsystem at the model root, next to Navigation and Control, with states PAD, BOOST, COAST, DESCENT (LANDED later), written as a MATLAB Function block with explicit state in a Unit Delay, the pattern of the two existing flag blocks (a Stateflow chart would sit outside `checkNavigation`'s code extraction and `cmp_models`). Inputs: the Navigation outputs and IMU acceleration that Control already receives, plus the Launch Detector's latch, exported as a new last output of Navigation. The Launch Detector itself stays in Navigation, because the MEKF needs pad versus flight before any estimate exists. Control reads the flags from the new block; the airbrake policy (200 m/s ceiling, 1500 m gate in mode 2, mode 1's missing stop, global enable) stays in Control. Roll-out: **step 1**, a bit-identical refactor in two stages (block added and logged with no reader, then Control rewired), checked with `cmp_models`, `checkNavigation` plus synthetic-signal checks (spike rejected, phase never goes backward, invalid feedback never advances it), the Monte Carlo baselines (worst deviation 0) and airbrake-on flights in modes 1, 2 and 4; **step 2**, estimated-versus-truth transition times in the Monte Carlo (the launch latch is already tracked: +0.14 s after liftoff); **step 3**, optional behaviour as settings off by default (stationary re-detection inside Navigation, apogee at v ≤ 0, recovery commands). A phase input to the MEKF is not part of the proposal (evidence below).
- **Evidence: per-phase MEKF tuning with the true phase (oracle study 2026-12-07; offline replay only, model, settings and baselines unchanged).** *Question:* would feeding the phase to the MEKF pay? *Method:* for 20 runs per profile (`stressed`, `calibrated`; the plan of `checkNavigationMonteCarlo`, seed 20261014, runs 1–10 are the baseline campaign; ignition + 30 s) the 25 MEKF inputs and the truth were logged, and the extracted MEKF block code was replayed offline with sigma multipliers per phase on seven terms: gyro, accelerometer, gyro-bias and accelerometer-bias process noise; magnetometer, barometer and GNSS measurement noise (the rate- and force-scaled terms scale with their σ). Phases come from truth: boost = ignition to burnout (`tIgn + 3.99·BurnTimeScale`, as the metrics), coast = burnout to apogee; the pad is untouched. *Replay check:* attitude equals the logged Simulink run to 2e-14, covariance to 1.6e-14 (relative), velocity and position to 3e-12, and run 1's metrics equal the committed baseline to 2.4e-11 (relative); about 0.4 s per flight against 53 s in Simulink. *Score:* geometric mean of eight accuracy ratios against the unchanged filter (boost attitude, velocity and position RMS; coast attitude, velocity and position RMS; apogee altitude error; apogee attitude error), equal weights (an arbitrary choice made for this study), lower is better; a case whose mean NEES/dof exceeds 2 is rejected in the descent.
  - **One term at a time** (all 20 runs per profile; multipliers on σ; score = mean of the two profiles):

    | Change | Score | Stressed | Calibrated | Max NEES/dof |
    |---|---|---|---|---|
    | GNSS R ×0.5, both phases | 0.9753 | 0.9517 | 0.9989 | 2.76 |
    | GNSS R ×0.5, coast only | 0.9815 | 0.9586 | 1.0044 | 2.60 |
    | magnetometer R ×4, both phases | 0.9836 | 0.9867 | 0.9805 | 1.70 |
    | magnetometer R ×4, coast only | 0.9899 | 0.9981 | 0.9817 | 1.73 |
    | accelerometer Q ×2, boost only | 0.9926 | 0.9946 | 0.9906 | 1.17 |
    | accelerometer Q ×0.5, both phases | 1.0325 | 1.0277 | 1.0374 | 7.30 |

    The unchanged filter has max NEES/dof 1.17 (stressed) and 1.73 (calibrated). Gyro Q: no setting better than 1.0052. Gyro-bias and accelerometer-bias Q: 1.0000 for every factor and phase (no measurable effect in flight). Barometer R: best 0.9959 (barometer ignored in coast). Ignoring a sensor (R ×100): magnetometer 1.09–1.21, GNSS 1.35 (boost), 3.01 (coast), 5.12 (both). For the two terms with a gain, applying it in both phases beats either phase alone (magnetometer: boost 0.9986, coast 0.9899, both 0.9836; GNSS: 0.9984, 0.9815, 0.9753), so the gain is not phase-specific. Accelerometer Q ×2 in boost alone (0.9926) is the only phase-dependent case and is small.
  - **Coordinate descent with two-fold cross-validation** (14 per-phase multipliers against 7 global ones; grid 0.25–4, then ×/÷1.41; objective = score plus 10 × any NEES/dof excess over 2; tuned on 10 runs per profile and scored on the other 10, then swapped):

    | Solution | Tuned runs | Held-out runs |
    |---|---|---|
    | Global, tuned on runs 1–10, scored on 11–20 | 0.9515 | 0.9826 |
    | Per-phase, tuned on 1–10, scored on 11–20 | 0.9425 | 1.0100 |
    | Global, tuned on runs 11–20, scored on 1–10 | 0.9672 | 0.9634 |
    | Per-phase, tuned on 11–20, scored on 1–10 | 0.9723 | 0.9817 |

    Pooled out of sample (every run flown with a solution tuned on the other 10): stressed global 0.9549, per-phase 0.9696; calibrated 0.9895, 1.0239; both profiles global **0.9727** (95 % interval 0.9470–0.9990), per-phase **0.9975** (0.9680–1.0275); per-phase minus global +0.0248 (interval +0.0135 to +0.0359; paired bootstrap over runs, B = 4000, seed 11; per-phase better in 0 of 4000 draws). The per-phase solutions differ between the folds (boost multipliers [1 2 1 1 4 5.64 0.5] against [1.41 1 1 1 1 4 1]); the global ones agree on σ_g ×1.41 and σ_mag ×5.64 ([1.41 1.41 1 1 5.64 1 0.71] and [1.41 1 1 1 5.64 5.64 1]; order gyro, accelerometer, gyro-bias, accelerometer-bias, magnetometer, barometer, GNSS). Pooled global ratios to the unchanged filter (stressed / calibrated): boost attitude 0.946 / 1.030, boost velocity 0.967 / 1.017, boost position 1.013 / 1.027, coast attitude 0.898 / 0.996, coast velocity 0.852 / 0.997, coast position 0.965 / 0.966, apogee altitude 1.026 / 1.029, apogee attitude 0.985 / 0.867; max NEES/dof 1.18 / 1.37. Baseline accuracy over the 20 runs: coast attitude RMS 5.19° / 1.03°, coast velocity RMS 0.73 / 0.37 m/s, apogee altitude RMS 1.71 / 1.67 m.
- **Reading:** with the true phase as input, per-phase multipliers did not beat one global setting out of sample (the per-phase fits mostly overfit 10 runs), so the MEKF has no reason to take a phase input, and a detector with delay can only do worse. The existing rate- and force-scaled process noise (NAV-07, NAV-22) already separates boost from coast by signal. A global retune is a possibility, not a recommendation: magnetometer σ ×4 to ×5.6 and σ_g ×1.41 give 2.7 % (interval 0.1–5.3 %) on this set, with coast attitude and velocity better, apogee altitude 3 % worse and calibrated boost metrics 2–3 % worse.
- **Limits:** the score weights eight metrics equally (the per-metric ratios are above). Descent and parachute are not covered (runs end 30 s after ignition); airbrake off (IREC default); two sensor profiles and the standard Monte Carlo dispersions only; 20 runs per profile. `B_ref` (the magnetic reference) was replayed as logged and may depend weakly on the estimated position. GNSS R ×0.5 gains accuracy only by breaking the NEES ≤ 2 criterion.
- **Implementation, step 1 (2026-12-07, built on your request; option 1 of decision 16; uncommitted when written).** Tracked: `Navigation/RocketPlant/NavigationRocketPlant.slx`, `tests/checkFlightPhase.m` (new), README check table. Model SHA-256 after: `16c0d76b1efadd5797aac1eae1fbb9dbf95fd89ce74e95e7601aa926ba342486`.
  - **`Flight Phase` subsystem** at the model root (below Control). Inputs, from the sources Control used to read: Navigation outputs 3 (position), 2 (velocity), 1 (quaternion), Sensors output 2 (specific force), Navigation output 5 (accelerometer bias), and the **Launch Detector state**, a new last output of Navigation (output 6, from State Estimation output 6, from `Launch Detector` output 2). Copies of Control's five input Unit Delays (Ts `Airbrake.Ts`, same initial conditions) plus `Launch_state_delay` (initial condition `[0;0;-1]`). MATLAB Function `Flight_phase` with its latches in the Unit Delay `Flight_phase_state` (initial condition `[0;AirbrakeInitialState(2:5)]`). Outputs: `phase` (0 PAD, 1 BOOST, 2 COAST, 3 DESCENT) and `flags` `[launched; ascent seen; boost seen; coast inferred; descent seen; feedback valid]`, logged as `FlightPhase` and `FlightPhaseFlags`.
  - **Logic.** Every latch only sets, so the phase never goes backward. The ascent, boost and coast latches and their thresholds are those of the previous `Flight_enable` (`ArmHeightAGL`, `ArmUpVelocity`, `BoostSpecificForceUp`, `CoastSpecificForceUp`); the descent latch (`v <= -StopDownSpeed` after an observed ascent) is now computed in every control mode. PAD ends at the Launch Detector latch or at the observed ascent, whichever comes first (with the detector disabled, the second). Invalid feedback holds the estimate-based latches. The thresholds are read from the `Airbrake` struct, not from a new settings struct: Monte Carlo overrides `vars.Airbrake.LaunchAltitudeMSL` per case (`rocketMonteCarloSample.m:137`), so a copy would drift. A `FlightPhase` settings struct is a step-3 item.
  - **Control.** Three inputs (position, velocity, flags). The quaternion, force and bias inputs, their three delays and `Flight_enable_state` are gone. `Flight_enable` applies the airbrake policy only (global enable, valid feedback, coast, the speed ceiling and descent stop in modes other than 1, the 1500 m gate in mode 2) and reports the same `info` vector. Mode 1 ignores the descent latch, as before.
  - **One behaviour difference:** in control mode 1 the previous code kept inferring coast after its (mode-gated) stop latch would have set; the phase block freezes the coast latch once the descent latch has set. It needs a rise back to +5 m/s after a descent to -5 m/s; no flight does this.
  - **Verification** (all with the previous model from git HEAD as the reference):

    | Check | Result |
    |---|---|
    | Offline equivalence of the previous `Flight_enable` against the phase block plus the new `Flight_enable`, 4000 flight-like sequences of 700 steps in modes 0-4 (dropouts, null quaternions) | 0 mismatches of permission and `info` |
    | Same, 1.2 million unstructured steps | 0 mismatches in modes 0, 2, 3, 4; mode 1: 34415 steps, all after the descent latch |
    | Flights, previous model against new, every logged signal (14 timeseries), IREC (130 s): airbrake off, and on in modes 0-4 | 0 mismatches in all 6; apogee 3488.426 m; the commanded deployment reaches 1.0 but the IREC plant ignores it (CTL-01), so these test the wiring only |
    | Flights, Calisto (150 s): `rocketpy-airbrakes` (mode 4) and modes 0-3 | 0 mismatches in all 5; apogee 3509.300, 3508.408, 3388.349 (mode 1), 3518.036, 3509.300 m: the airbrake acts |
    | `cmp_models` (chart code, blocks, dialog parameters against HEAD) | code differs only in `Control/Flight_enable`; added `Flight Phase`, `launch_state_out` (twice), `flight_flags`, `Flight_enable/flags`; removed the Control blocks listed above; dialog parameters differ only in two port numbers of `Flight_enable` data |
    | `checkFlightPhase` | 27 PASS, 0 FAIL, 2 INFO |
    | `checkNavigation` | 69 PASS, 0 FAIL, 13 INFO (unchanged) |
    | `checkNavigationMonteCarlo`, both profiles, 10 runs | 28 PASS, 0 FAIL, 28 INFO; R1 worst 1.35e-11 (stressed) and 1.30e-11 (calibrated), the roundoff level left by the `deltaQuat` change (a544209); baselines not rewritten |

  - **Phase timing, nominal flights.** IREC: liftoff (truth) 50.34 s, BOOST 50.48 s (+0.14 s), COAST 53.64 s (0.35 s before the nominal burnout at 53.99 s), apogee 76.36 s, DESCENT 76.94 s (+0.58 s). Calisto: BOOST 50.16 s, COAST 53.78 s, DESCENT 76.68 s (mode 4), 75.98 s (mode 1, which opens fully in descent, CTL-06).
- **Implementation, step 2 (2026-12-07, built on your request; uncommitted when written).** Tracked: `tests/checkNavigationMonteCarlo.m` only (model, settings and baselines unchanged).
  - **What it does.** The check now logs `Flight Phase/Flight_phase_log` and compares the first sample of each phase with the truth of the same run: BOOST against the true liftoff, COAST against the nominal burnout (`tIgn + 3.99·BurnTimeScale`, as the other metrics) and against the true apogee, DESCENT against the true apogee. Group P: **P1** the logged phase never decreases and stays in 0..3, **P2** BOOST not before the true liftoff, **P3** COAST before the true apogee (the airbrake permission needs it), **P4** DESCENT not before the true apogee (all four hard, per profile); **P5** runs that reach DESCENT before the run ends (INFO); **P6** mean, standard deviation, minimum and maximum of the four timings (INFO). A phase not reached counts as NaN and is allowed in those four metrics only.
  - **Result, 30 runs per profile** (the plan of `checkNavigationMonteCarlo`, seed 20261014, runs 1-10 are the baseline campaign; ignition + 30 s; `Runs` set to 30; 17 PASS, 0 FAIL, 20 INFO in each; every other row as in the 10-run campaign):

    | Transition against the truth [s] | Profile | Mean | Std | Min | Max |
    |---|---|---|---|---|---|
    | BOOST after true liftoff | stressed | +0.157 | 0.008 | +0.14 | +0.16 |
    | | calibrated | +0.156 | 0.008 | +0.14 | +0.16 |
    | COAST after nominal burnout | stressed | -0.363 | 0.158 | -0.709 | -0.036 |
    | | calibrated | -0.363 | 0.157 | -0.689 | -0.036 |
    | COAST after true apogee | stressed | -22.73 | 0.43 | -23.48 | -21.86 |
    | | calibrated | -22.73 | 0.43 | -23.48 | -21.86 |
    | DESCENT after true apogee | stressed | +0.532 | 0.033 | +0.48 | +0.60 |
    | | calibrated | +0.547 | 0.013 | +0.52 | +0.58 |

    All 60 runs reach DESCENT before the run ends and none violates P1-P4. Both profiles use the same seed, so they fly the same motor and aerodynamic draws; the timings differ between the profiles by at most 0.02 s (the means of COAST against burnout and against apogee are equal), so the dispersion comes from the flight draws, not from the sensor errors. BOOST is the Launch Detector's latch (phase 1 starts when it sets), +0.14 to +0.16 s after the true liftoff, as the launch-latch metric already showed. COAST is always before the nominal burnout: the rule fires once the measured specific force up is at or below -3 m/s², which drag at burnout speed reaches while the thrust tail-off is still ending (nominal IREC: 0.35 s early). That follows from the definition of the latch; it is not an estimation error.
  - **Default campaign (10 runs per profile):** 36 PASS, 0 FAIL, 38 INFO; the P rows give the same statistics within the sample (BOOST +0.158 s, COAST -0.35 s against burnout and -22.8 s against apogee, DESCENT +0.53 s and +0.55 s); R1 worst deviation 1.35e-11 (stressed) and 1.30e-11 (calibrated), the roundoff level left by the `deltaQuat` change (a544209), as in step 1. The baseline JSONs were **not** rewritten: R1 skips metrics the stored baseline does not have, so the new metrics are compared from the next `UpdateBaseline` (which would also reset the roundoff-level differences to zero). Not decided.
  - **Cost, and whether the whole flight is needed (2026-12-07, asked by you; corrected the same day).** The run already stops 2.7 to 4.6 s after apogee: from the 60 runs, apogee comes 21.6 to 23.1 s after burnout (`coastMinusBurnout - coastMinusApogee`), and burnout 3.99 s x `BurnTimeScale` (2 % sigma, so at most 0.24 s either way) after ignition, so apogee is at ignition + 25.4 to 27.3 s. That tail is only there for the DESCENT latch (0.48 to 0.60 s after apogee, P4) and the apogee metrics. A stop at apogee (a Stop Simulation block, a model edit) or a fixed stop at ignition + 29 s would save 1 to 4 s of 80 s of simulated time. A timing probe the same day (NAV-35, "Where the run time goes") showed that this hardly matters for the wall time: a run executes the flight in 2.4 s (50 s of simulated time) to 3.2 s (80 s), about 0.04 s per simulated second, and spends about 31 s in initialization (72 s for the first run of a session), which does not depend on the flight length. The earlier statement here that a run takes about 53 s alone and that two campaigns in parallel are 2.5 times slower per run was not supported: that 53 s came from another harness, the campaigns of this step took 33-36 s (controlled probes), 113 s (default 10 runs) and 130 s per run (two at once) for reasons not identified, and no parallel penalty was measured. The 50 s pad is 62 % of the simulated time but about 3 % of the wall time. For campaigns that only need the apogee (airbrake apogee control, Sobol sampling), `runRocketMonteCarlo` takes `FlightDurationS` (default 350 s, which flies to landing); about 35 s after ignition ends them just after apogee and avoids executing the descent (about 0.04 s per simulated second, so about 11 s of 14 s of execution per run; extrapolated, not measured).
  - **Not done:** step 3 (stationary re-detection in Navigation, apogee at v <= 0, LANDED, recovery commands, a `FlightPhase` settings struct); Performance Analysis does not read the phase yet (PA-05); `Navigation.slx` (legacy replay model, NAV-31) unchanged. Not covered by the campaigns: airbrake on, other weather or scenarios, a launch on a degraded GNSS or with a magnetometer fault (NAV-24), the detector under dropped samples; DESCENT is the last phase, so nothing is checked after apogee + 30 s.
- **Fresh-seed, descent and magnetometer-interference test of the global retune (2026-12-08, asked by you as option 2 of decision 17; scratch only, model, settings and baselines unchanged).** *Question:* does the retune (`sigma_mag` ×5.64, `sigma_g` ×1.41) hold on other seeds, in the descent, and against the NAV-24 interference scenarios? *Method:* a scratch copy of the model (`NRP17.slx`) multiplies `sigma_mag`, `sigma_g` (with its rate-scaled term `gyro_rate_noise_k`) and the magnetometer NIS limit by factors that can differ between pad and flight, and injects a magnetometer bias (body axes) inside a time window; with all factors 1 it equals the repository model (pilot runs, worst difference 0). Draws are the plan of `checkNavigationMonteCarlo` with **another seed (20261208)**, so no run is one of the campaign that selected the retune; pad 20 s (NAV-35 default), airbrake off; the paired score is the one of the oracle study above (eight ratios against the unchanged filter A, geometric mean, lower is better; paired bootstrap over runs, B = 4000, seed 11). Configurations: **Bfl** (σ_mag ×5.64 and σ_g ×1.41 in flight only), **Ball** (the same on the pad as well), **Cfl** (σ_mag ×4 alone, flight), and for interference **BallG** (Ball with the NIS limit divided by 31.8, the square of the σ_mag factor, so the gate keeps its former sensitivity: S = H P Hᵀ + σ_mag² I grows with σ_mag, which loosens the gate when σ_mag alone is raised).
  - **Stage 1a, nominal flights, 30 runs per profile, to ignition + 40 s** (apogee at ignition + 26.1 s on average):

    | Candidate | Calibrated | Stressed | Pooled |
    |---|---|---|---|
    | Bfl | 1.010 [0.988, 1.030] | 0.933 [0.911, 0.955] | 0.9715 [0.954, 0.988] |
    | Ball | 1.010 [0.990, 1.029] | 0.932 [0.911, 0.953] | 0.9707 [0.953, 0.987] |
    | Cfl (σ_mag ×4 only) | 0.992 [0.973, 1.011] | 1.006 [0.985, 1.028] | 0.999 [0.983, 1.016] |

    The pooled gain reproduces the oracle result (0.9727), but all of it is the **stressed** profile; calibrated shows none (the interval contains 1). Bfl ratios, stressed / calibrated: boost attitude 0.928 / 0.978, boost velocity 0.926 / 1.013, boost position 0.935 / 1.025, coast attitude 0.902 / 1.019, coast velocity 0.854 / 1.029, coast position 0.980 / 0.992, **apogee altitude 0.999 / 1.000**, apogee attitude 0.946 / 1.027 (intervals 0.82–1.08 and 0.88–1.17). The oracle study's apogee altitude 3 % worse and calibrated apogee attitude 13 % better did not replicate. Baseline (A) accuracy over the 30 runs, stressed / calibrated: coast attitude RMS 5.87° / 1.12°, coast velocity RMS 0.90 / 0.38 m/s, apogee altitude RMS 1.94 / 1.83 m. Pad inclusion changes nothing (Ball ≈ Bfl), so a plain settings change would equal what was measured. σ_mag ×4 alone does not reproduce the stressed gain; the gain needs the larger σ_mag together with the gyro increase (the two were not separated). NEES/dof, A → Bfl: calibrated coast attitude 0.10 → 0.01, stressed boost attitude 1.44 → 0.36 and coast attitude 1.43 → 0.14; maximum 1.78 → 1.73 (calibrated) and 1.44 → 0.63 (stressed): the filter becomes pessimistic in attitude. No magnetometer, GNSS or barometer update is rejected in any nominal flight (magnetometer NIS maximum 1.39 → 0.64 calibrated, 1.63 → 0.57 stressed).
  - **Stage 1b, descent, 10 runs per profile (the first 10 of the same campaign), A against Ball, to ignition + 120 s;** window apogee + 5 s to the end of the run (no run reached touchdown, so the "landing" values are end-of-run values at ignition + 120 s, still airborne):

    | Metric (A → Ball) | Calibrated | Stressed |
    |---|---|---|
    | Descent attitude RMS | 0.776° → 0.848° (ratio 1.093 [1.059, 1.126], worse in 9/10) | 3.490° → 3.736° (1.071 [1.038, 1.106], worse in 10/10) |
    | Descent velocity RMS | 0.282 → 0.302 m/s (1.074 [1.055, 1.097], worse in 10/10) | 0.828 → 0.818 m/s (0.988 [0.969, 1.005]) |
    | Descent position RMS | 2.550 → 2.553 m (1.001) | 2.671 → 2.657 m (0.995) |
    | End-of-run attitude / horizontal error | 0.688° → 0.684° / 1.134 → 1.117 m | 3.186° → 3.217° / 1.112 → 1.122 m |
    | Attitude NEES/dof, mean (worst run) | 0.14 → 0.02 (1.85 → 1.80 over all three terms) | 2.11 → 0.23 (6.19 → 1.57 over all three terms) |

    No gate rejects anything. The retune does not help in the descent: attitude and (calibrated) velocity are 7–9 % worse, position and the end-of-run position are unchanged. Separate observation: the **unchanged** filter on stressed sensors has a descent attitude NEES/dof of 2.11 on average (worst run 6.19), above the criterion of 2 used in the oracle study; the Monte Carlo checks end 30 s after ignition and do not see it, and the retune brings it to 0.23.
  - **Stage 2, magnetometer interference, 8 runs per cell (runs 1-8), to ignition + 40 s.** Fault: a bias of 3, 5, 10 or 20 µT on one body axis of the magnetometer for 8 s (8 to 16 s after ignition; "servo"), and a 20 µT bias for 0.05 s at apogee (the apogee time of the same run under A; "pyro"). *Max after* is the largest attitude error after the fault starts (mean over runs / worst run); *rejected* is the fraction of samples inside the fault window rejected by the gates; attitude errors in degrees. Calibrated:

    | Fault | Filter | Attitude at apogee | Max after (mean / worst) | Rejected |
    |---|---|---|---|---|
    | none | A / Ball / BallG | 0.97 / 1.07 / 1.07 | | |
    | 3 µT | A | 2.94 | 15.2 / 20.0 | 0.00 |
    | | Ball (= BallG) | 1.16 | 5.7 / 6.4 | 0.00 |
    | 5 µT | A | 12.00 | 38.0 / 50.7 | 0.00 |
    | | Ball (= BallG) | 1.50 | 12.8 / 15.4 | 0.00 |
    | 10 µT | A | 3.71 | 26.3 / 34.0 | 0.72 |
    | | Ball | 2.60 | 25.2 / 31.3 | 0.42 |
    | | BallG | 10.15 | 16.6 / 19.5 | 0.82 |
    | 20 µT | A | 23.43 | 31.8 / 38.6 | 0.91 |
    | | Ball | 3.20 | 27.8 / 33.2 | 0.73 |
    | | BallG | 1.18 | 3.7 / 5.2 | 1.00 |
    | pyro 20 µT | A / Ball / BallG | 0.96 / 1.22 / 1.07 | 2.7 / 3.3 / 3.0 (worst 3.9 / 5.1 / 4.1) | 1.00 / 0.75 / 1.00 |

    Stressed:

    | Fault | Filter | Attitude at apogee | Max after (mean / worst) | Rejected |
    |---|---|---|---|---|
    | none | A / Ball / BallG | 4.32 / 4.47 / 4.47 | | |
    | 3 µT | A | 4.29 | 12.1 / 18.9 | 0.00 |
    | | Ball (= BallG) | 4.53 | 11.7 / 16.6 | 0.00 |
    | 5 µT | A | 4.37 | 19.3 / 29.1 | 0.02 |
    | | Ball | 4.57 | 18.1 / 26.6 | 0.02 |
    | | BallG | 4.65 | 18.1 / 26.6 | 0.03 |
    | 10 µT | A | 10.77 | 44.3 / 74.3 | 0.54 |
    | | Ball | 4.81 | 39.2 / 54.0 | 0.42 |
    | | BallG | 4.86 | 20.0 / 29.4 | 0.74 |
    | 20 µT | A | 17.29 | 44.7 / 55.9 | 0.87 |
    | | Ball | 4.88 | 56.6 / 72.8 | 0.73 |
    | | BallG | 12.74 | 21.3 / 49.6 | 0.97 |
    | pyro 20 µT | A / Ball / BallG | 4.32 / 4.43 / 4.48 | 9.0 / 9.1 / 9.2 (worst 13.2 / 14.3 / 14.3) | 1.00 / 0.88 / 1.00 |

    No cell moves the altitude or vertical-velocity estimate beyond the nominal level (largest altitude error after the fault start 1.9-3.7 m, vertical velocity at most 0.9 m/s), so in these airbrake-off flights the interference stays in the attitude. The nominal campaign (no fault) rejects no magnetometer sample in any filter (0 of 16,008 per cell).
  - **Reading.** (1) The retune's accuracy gain is for the uncalibrated sensors; calibrated sensors, which are the intended configuration (NAV-18), gain nothing, apogee altitude is unchanged in both, and the descent attitude is 7-9 % worse. (2) Interference below the gate (3-5 µT, which the NAV-24 study already found undetected) moves the attitude 2-3 times less with the larger σ_mag (calibrated worst run 20.0° → 6.4° and 50.7° → 15.4°); that is the retune's one clear benefit in this test, and it is the open item of NAV-24. Note the 5 µT case is worse for the unchanged filter than 10 µT, because the gate catches the larger fault and does not see the smaller one. (3) Where the gate does act (10-20 µT) the retune alone is not an improvement: it is neutral calibrated (worst runs 34.0° → 31.3° and 38.6° → 33.2°) and **worse in the stressed 20 µT case** (worst run 55.9° → 72.8°), because the NIS gate is looser. It does recover better afterwards (attitude at apogee 23.4° → 3.2° calibrated and 17.3° → 4.9° stressed at 20 µT), consistent with the unchanged gate rejecting the true field once the attitude is off. (4) Scaling the limit with σ_mag² (BallG) gives the best protection while the fault lasts (calibrated 20 µT worst run 5.2°, stressed 10 µT 29.4° against 74.3°) and no false rejection in nominal flight, but it adds a second parameter, and at 10 µT calibrated it ends worse at apogee (10.2° against 3.7° for the unchanged filter, 82 % of the fault samples rejected; a rejection lock-out is a likely cause, not examined) and at 20 µT stressed (12.7° against 4.9° for Ball). (5) The 20 µT pyro spike (0.05 s) does nothing in any filter.
  - **Limits:** airbrake on was not tested, so whether these attitude errors matter to the controller is open; `stressed` with `'simulated'` calibration (NavCalibrationSource) not run; the descent runs end at ignition + 120 s, before touchdown and any parachute event; interference cells have 8 runs and no intervals; the fault sizes, the axis, the 8 s duration and the pyro timing are assumptions (T11 would give real values); one seed; only the two settings were varied (σ_mag and σ_g were not separated for the interference or the descent).
- **Step 3 design: apogee flag and apogee altitude (2026-12-08, discussed on your request, nothing built; scratch only, model, settings and baselines unchanged; decision 20, section D).**
  - **Your requirements.** (1) The apogee is a **flag**, not a phase state: the phases stay PAD, BOOST, COAST, DESCENT. (2) Its purpose is to know the **altitude of the apogee** during the flight. (3) It should be detectable with one or more barometers. (4) It says the rocket should be descending, so the existing DESCENT latch (v ≤ -5 m/s after an observed ascent) is the redundancy; that latch stays Control's airbrake stop and is not replaced.
  - **Proposed split of step 3** (every part is an added output; flights stay bit-identical unless a later decision wires an output into something):
    - **3a**, a `FlightPhase` settings struct plus the apogee flag and the held apogee altitude. The barometer enters from `Sensors` output 3 (`Press_meas`) as a vector, so more barometers can be added. The struct holds the new parameters only; the existing thresholds are still read from `Airbrake`, because the Monte Carlo overrides `Airbrake.LaunchAltitudeMSL` per case and a copy would drift.
    - **3b**, a LANDED output. It needs a Monte Carlo that flies the whole descent and false-positive tests during drogue and main descent (the IMU alone cannot separate a parachute descent from rest, and the truth plant freezes at ground contact, ENV-17).
    - **3c**, recovery commands (drogue at apogee, main at an altitude) as outputs, compared with the truth events of the plant. Wiring them into the plant (which today deploys from the truth, INT-02) is a separate decision.
    - **3d**, stationary re-detection in Navigation next to the Launch Detector (NAV-16); it needs a lockout so that the detector does not re-arm in flight. Lowest value.
  - **Barometer-only detector measured on the model's own barometer.** *Method:* 20 nominal IREC flights, airbrake off, pad 20 s (ignition 20 s, ignition + 40 s), differing only in the barometer noise seeds (`Sensor.Baro.Noise.Brown/White/Pink.Seed` = 7000 + 10k + 1..3); `Sensors` output 3 logged. Altitude = ISA formula of the pressure (the constants of the model) minus the same formula of the mean pad pressure (ignition - 8 s to ignition - 1 s; pad noise 4.4 Pa = 0.42 m, run 1). *Detector:* a causal boxcar of W seconds over the altitude (at 50 Hz, W = 0.25 s is 13 samples), a running peak from arming, and the flag when peak minus filtered altitude ≥ D. Latency is measured against the truth apogee, so a negative value is an early flag. *Truth (all 20 runs, same flight):* apogee 46.36 s, 3488.5 m AGL; COAST latch 23.64 s (22.7 s before apogee); the DESCENT latch fires 0.58 s after apogee (std 0.01 s).

    | Window W [s] | Drop D [m] | Latency mean [s] | std | min / max | Early |
    |---|---|---|---|---|---|
    | 0.10 | 0.5 | -0.21 | 0.32 | -0.78 / +0.30 | **14 / 20** |
    | 0.10 | 1 | 0.37 | 0.16 | 0.00 / 0.64 | 0 / 20 |
    | 0.25 | 0.5 | 0.39 | 0.18 | 0.00 / 0.74 | 0 / 20 |
    | 0.25 | 1 | 0.56 | 0.13 | 0.38 / 0.82 | 0 / 20 |
    | 0.25 | 2 | 0.74 | 0.12 | 0.48 / 0.96 | 0 / 20 |
    | 0.25 | 5 | 1.12 | 0.07 | 0.98 / 1.26 | 0 / 20 |
    | 0.50 | 1 | 0.71 | 0.11 | 0.56 / 0.92 | 0 / 20 |
    | 1.00 | 1 | 0.97 | 0.09 | 0.78 / 1.14 | 0 / 20 |

    A drop of D below the peak takes at least √(2D/g) after the apogee even with no noise (0.45 s for 1 m, 0.64 s for 2 m, 1.01 s for 5 m), so the 0.56 s and 0.74 s above are close to the floor; a short window with a small drop is faster only by firing on the noise at the flat top (0.1 s and 0.5 m: 14 of 20 flags before the apogee). The DESCENT latch (0.58 s) and the barometer detector with 1 m (0.56 s) are about equally late; 2 m is 0.16 s later than the latch.
  - **Apogee altitude to report.** The barometer peak reads **5.2 m low** (unfiltered peak minus truth: mean -5.2 m, std 0.5 m, range -6.2 to -3.9 m; -5.9 m with the 0.25 s boxcar). That is the atmosphere mismatch between the ISA conversion and the truth atmosphere (NAV-02), not noise. It scales with the weather: a day 15 K warmer than ISA would give about ΔT/T × h = 15/288 × 3490 ≈ 180 m (estimated, not simulated). So the event comes from the barometer and the **altitude is the peak of the Navigation estimate** (GNSS-fused; its altitude error at the apogee is 1.7 m RMS in the baseline of the oracle study above, the error of the peak itself was not measured), held from COAST until the flag; the barometer peak is a second output. A third output, the estimated vertical speed at the flag, is recorded as the disagreement diagnostic and not acted on.
  - **How the detector works** (the answer given when asked): each 50 Hz sample is converted to altitude and pushed into a buffer of W/Ts samples (external state); the boxcar mean of the buffer is compared with the running maximum of that mean since COAST was inferred; the flag latches when the maximum exceeds the mean by D. Arming at the COAST latch gave the same numbers as arming at 100 m of barometer altitude. The cost is a handful of operations per step.
  - **Would a barometer-only Kalman filter be better?** Tested offline on the same 20 flights (`kf_analyse.m`). A 2-state filter [h v] with known gravity and white acceleration noise (σ_a 1, 3, 10 m/s²; R = 0.5 m) initialised at COAST: flag at v ≤ -2 m/s (5 consecutive samples) 0.26, 0.27, 0.29 s after the apogee, 0 early; at v ≤ 0 about 0.05 s but 1, 4, 7 of 20 early. A 3-state filter [h v a] (jerk random walk, q = 0.3, 1, 3): v ≤ -2 m/s 0.27 to 0.30 s with 0 to 1 early, v ≤ 0 early in 7 to 9 of 20. The peak-altitude error is the same as the boxcar (-6.0 to -6.2 m), so the filter buys latency (about 0.3 s earlier) and not accuracy, and it adds R, σ_a and the threshold to tune.
  - **Pressure spike (assumed fault: +5 kPa for 0.3 s, 10 s before the apogee, added offline to the logged pressure; not a scenario of the sensor model, SEN-26).** The MEKF's own barometer gate (NAV-24) rejected a 5 kPa, 0.3 s spike at the apogee in the scratch model of that study, so the Navigation estimate that feeds the plausibility gate below is not moved by such a spike. The boxcar (1 m and 2 m) and every ungated filter flag **early in 20 of 20 runs**, 9.8 to 10 s before the apogee, with the held peak 503 to 517 m low. A filter with an innovation gate (NIS ≤ 10.83) rejects the spike but then **locks out**, because its model has no drag and the coast innovations soon exceed the gate: the 2-state flags 8.5 to 8.8 s **after** the apogee with the peak 1820 to 1850 m high, and the 3-state never flags (0 of 20). A speed plausibility gate was proposed instead: the barometer vote counts only while the Navigation vertical speed is below about +10 to +20 m/s (a spike far from the apogee would be refused). **Untested.**
  - **A published apogee detector (ADA) on the same flights (2026-12-08, later; on your request; scratch only, nothing tracked changed).** *Source:* a 2025 EuRoC technical report, §3.7.3 and Appendix O.3: a linear Kalman filter on the pressure, state [P, Ṗ, P̈], constant-acceleration transition, measurement C = [1 0 0], Q = diag(30, 10, 2.5), R = 4000 (Pa², σ ≈ 63 Pa); apogee when the estimated Ṗ turns positive; three instances on three barometers with a 2-of-3 vote; a "shadow mode" blocks detection early in the flight; no innovation gate is described. The report gives no sample rate, so Q is applied per 0.02 s step here. *Method:* the 20 flights above re-run with the same seeds (the boxcar rows reproduce the table above exactly: 0.56 and 0.74 s, peak -5.9 m, the spike 20 of 20 early); the filter run offline on `PressMeas`, initialised on the first pad sample (P₀ = diag(R, 10³, 10²)), armed at the COAST latch as the stand-in for the shadow mode. The vote takes three seeds of the same flight as three barometers (triples k, k+1, k+2; they share the 50 Pa bias); the spike hits barometer 1 only. Latency against the truth apogee (46.36 s); a negative value is a flag before it.

    | Detector | Spike | Latency mean [s] | std | min / max | Before apogee | Peak error [m] |
    |---|---|---|---|---|---|---|
    | Boxcar 0.25 s, 2 m (reference) | no | 0.74 | 0.12 | 0.48 / 0.96 | 0 / 20 | -5.9 |
    | Boxcar 0.25 s, 2 m (reference) | yes | -10.00 | 0.00 | -10.00 / -10.00 | 20 / 20 | -517 |
    | ADA as printed (R 4000, flag on 1 sample) | no | -0.12 | 0.04 | -0.20 / -0.04 | 20 / 20 | -6.4 |
    | ADA as printed | yes | -9.98 | 0.00 | -9.98 / -9.98 | 20 / 20 | -505 |
    | ADA, flag after 5 consecutive samples | no | -0.04 | 0.04 | -0.12 / +0.04 | 15 / 20 | -6.3 |
    | ADA, flag after 5 consecutive samples | yes | -9.90 | 0.00 | -9.90 / -9.90 | 20 / 20 | -505 |
    | ADA, printed Q, R 400 | no | -0.10 | 0.06 | -0.20 / +0.02 | 19 / 20 | -6.1 |
    | ADA, printed Q, R 25 (our 5 Pa noise) | no | -0.11 | 0.07 | -0.22 / +0.04 | 19 / 20 | -5.8 |
    | 2-of-3 vote, ADA as printed | no | -0.12 | 0.02 | -0.18 / -0.08 | 20 / 20 | – |
    | 2-of-3 vote, ADA as printed | on one barometer | -0.14 | 0.03 | -0.20 / -0.10 | 20 / 20 | – |
    | 2-of-3 vote, 5 consecutive samples | no | -0.04 | 0.02 | -0.10 / 0.00 | 18 / 20 | – |
    | 2-of-3 vote, 5 consecutive samples | on one barometer | -0.06 | 0.03 | -0.12 / -0.02 | 20 / 20 | – |

    *Findings.* (1) The flag before the apogee is a bias of the constant-acceleration model, not noise: on noise-free pressure (ISA of the truth altitude) it comes 0.10 s before the apogee with R 4000 and 0.08 s with R 25, and with noise the spread is small (std 0.04 s). The truth upward speed at the flag is 1.07 m/s on average and 1.85 m/s at most. So these flags are bounded at about 0.2 s, unlike the noise-driven early flags of the boxcar table (up to 0.78 s before the apogee, at random times). The printed R hardly matters (-0.12 s with 4000, -0.11 s with 25). (2) It is the fastest barometer path measured: 0.86 s ahead of the boxcar with 2 m and 0.70 s ahead of the DESCENT latch. (3) The peak altitude is no better: -6.4 m, the ISA mismatch again (NAV-02), so the altitude-source conclusion above stands. (4) The shadow mode is necessary: armed at liftoff (truth altitude > 0.1 m, 20.52 s) instead of COAST, 12 of 20 runs flag on the first armed sample, because the filter's Ṗ still carries the pad noise; after liftoff + 1 s the first positive Ṗ comes 0.20 s before the apogee at the earliest. Arming at the COAST latch plays that role here. (5) A single instance has no gate and flags on the spike like every other ungated detector (20 of 20, 10 s early, held peak about 505 m low). The 2-of-3 vote rejects a spike on one barometer (-0.14 s, as without the spike), but it needs three barometers; the model has one (`Sensors` output 3), so with one barometer the protections remain the plausibility gate and the independent paths below. *Limits:* those of the study above (ideal static pressure, SEN-06 and SEN-19; one flight; no drogue transient), plus: the three barometers of the vote share the sensor model and its bias, the report's sample rate is unknown, and its Q and R were tuned for that team's sensors and flights, not ours.
  - **Recommendation for the embedded target, apogee detection high priority (2026-12-08).** A boxcar detector as one of three independent paths, not a Kalman filter: (1) the barometer path (boxcar 0.25 s, drop 2 m, armed after COAST is inferred, counted only while the plausibility gate holds); (2) the existing MEKF DESCENT latch, v ≤ -5 m/s; (3) a backup timer, the flag sets after a configured time in COAST (the 60 Monte Carlo runs of step 2 give 21.9 to 23.5 s from the COAST latch to the apogee, so a limit of about 30 s is plausible; to be derived from the dispersions when built). CPU is not what separates the detectors (13 samples against two states, both negligible next to the MEKF) and single precision is enough (the altitude resolution at 5 km is about 0.5 mm; recompute the 13-sample sum each step instead of updating it, so rounding does not accumulate). The boxcar has two parameters that can be tested exhaustively and no state that can lock out; the MEKF already is the Kalman filter, so a second one adds code but no independent information. An invalid barometer sample holds only the barometer path; the other two continue. The flag logs which path fired first and when. While the flag is informational (3a) any path may set it; if it ever triggers a deployment (3c), early firing at high speed is much worse than late firing, so that would call for a 2-of-3 vote or one path plus the gates. Firmware requirements (not modeled): the flag and the held peak must survive a watchdog reset, and a restart in flight must re-arm. The window, drop, gate and timer limit should be settings.
  - **Limits.** The model's barometer is ideal static pressure (SEN-06: no port, dynamic or transonic effect; SEN-19: no pneumatic lag) and has no spike or dropout scenario (SEN-26), so the window, drop and gate are placeholders until flight, chamber or bench logs exist; the real validation is a recorded or simulated pressure profile played into the flight computer (INT-06). One nominal flight, 20 noise seeds, airbrake off; the Calisto vehicle, other weather days and a drogue-deployment transient on the pressure port were not tried; the detectors were run offline on the logged pressure, not in the model; the spike is the only fault.
  - **Not decided:** the detector (boxcar, Kalman filter, both), W and D, the plausibility gate, the backup timer and its limit, OR of the paths against a vote, the source of the reported altitude, whether 3a is built now (decision 20).
- **Linked:** NAV-07, NAV-09, NAV-16, NAV-22, NAV-24, CTL-04, CTL-06, ENV-12, ENV-17, PA-05, SEN-06, SEN-19, SEN-26, INT-02, INT-06.
- **Status: measured 2026-12-07; step 1 built 2026-12-07** (Flight Phase block, Control rewired, flights bit-identical; pushed as f4cb63f); **step 2 built 2026-12-07** (transition times against the truth in `checkNavigationMonteCarlo`, 30 runs per profile; uncommitted when written). Step 3 is open and was **designed on 2026-12-08** (apogee flag and altitude, split 3a-3d, barometer study; nothing built; decision 20); the published apogee detector (ADA) measured on the same flights on 2026-12-08 (later; scratch only); the global retune was tested on a fresh seed, in the descent and against magnetometer interference on 2026-12-08 (above); **decision 17: no change** (your decision, 2026-12-08); the replay harness and the 2026-12-08 test are scratch (section E).
- **Review summary (2026-12-13), proposed addition:** Record physical and estimated transitions on a common time base. Apply the apogee reporting of the proposed PA-16 (decision 36).

### NAV-35 (Low): the 50 s prelaunch pad is longer than the estimator needs

- **What:** `Rocket.IgnitionTime = 50` s (`settings/rocketPlantSettings.m`, "prelaunch sensor calibration interval") is both the pad time of every simulation and, through `rocketPlantMain.m` (`stationaryTime = Rocket.IgnitionTime`), the onboard stationary interval of the legacy switch (used only when launch detection is disabled; the default detector ends the pad by the measured force, NAV-09). On the pad the MEKF runs its zero-velocity, zero-rate, accelerometer and position updates, estimates the sensor biases and averages the barometer pressure, then freezes them at launch. The weather gust times follow `IgnitionTime` (`weatherSettings.m`). The pad is 62 % of the simulated time of a flight run (50 s of 80 s in `checkNavigationMonteCarlo`).
- **Question (2026-12-07, yours):** can the prelaunch calibration take less time?
- **Method.** A scratch copy of `checkNavigationMonteCarlo` with an option `PadS` that sets `Rocket.IgnitionTime` and `stationaryTime` of the nominal and moves both gust start times by the same amount (the weather profile is not rebuilt: a rebuild changed the runs by up to 13 %). At `PadS = 50` it reproduces the committed runs with difference 0 (2 stressed runs, every metric). Runs use the same flight draws as the committed campaign (seed 20261014, runs 1-10 first, then 1-30), so every comparison is paired per run; each pad length also draws a different sensor-noise realization, so part of every difference is noise. Everything else is as in the committed check (ignition + 30 s, both sensor profiles, airbrake off); nothing tracked changed.
- **Result, 10 runs per profile at pads 30, 20 and 10 s** (paired difference, pad minus 50 s; mean and paired t; 50 s reference: calibrated attitude at ignition 0.92°, coast attitude RMS 0.92°, apogee attitude 0.63°; stressed 3.47°, 4.70°, 3.24°):

    | Metric | Profile | 30 s | 20 s | 10 s |
    |---|---|---|---|---|
    | Attitude error at ignition [deg] | stressed | +0.01 (0.1) | -0.09 (-1.2) | -0.05 (-0.6) |
    | | calibrated | -0.02 (-0.3) | -0.10 (-1.9) | -0.11 (-1.6) |
    | Coast attitude RMS [deg] | stressed | +0.14 (1.1) | -0.04 (-0.3) | -0.07 (-0.7) |
    | | calibrated | +0.08 (1.3) | +0.09 (2.5) | +0.12 (2.6) |
    | Apogee attitude error [deg] | stressed | +0.60 (0.8) | +0.09 (0.1) | +0.16 (0.2) |
    | | calibrated | +0.39 (1.8) | +0.28 (1.2) | +0.24 (1.1) |

  The other paired metrics (burnout attitude, boost and coast velocity and position RMS, apogee altitude error) have |t| ≤ 1.4 at every pad on both profiles (the NEES and NIS means were compared at 20 s over 30 runs, below). The attitude at ignition does not get worse with a shorter pad, so the alignment converges in under 10 s.
- **Confirmation, 30 runs per profile at 20 s** (against the 30-run campaign at 50 s, paired; 34 PASS, 0 FAIL, 40 INFO in the hard checks of the copy):

    | Metric (mean over 30 runs) | Profile | 50 s | 20 s | Difference (t) | Runs worse |
    |---|---|---|---|---|---|
    | Attitude error at ignition [deg] | stressed | 3.846 | 3.790 | -0.055 (-1.1) | 11 of 30 |
    | | calibrated | 0.751 | 0.745 | -0.007 (-0.2) | 12 of 30 |
    | Coast attitude RMS [deg] | stressed | 5.449 | 5.516 | +0.067 (0.9) | 15 of 30 |
    | | calibrated | 1.096 | 1.164 | +0.068 (1.7) | 19 of 30 |
    | Apogee attitude error [deg] | stressed | 4.307 | 4.170 | -0.138 (-0.4) | 15 of 30 |
    | | calibrated | 1.063 | 1.117 | +0.054 (0.4) | 14 of 30 |
    | Coast velocity RMS [m/s] | stressed | 0.765 | 0.781 | +0.017 (0.5) | 16 of 30 |
    | | calibrated | 0.385 | 0.395 | +0.011 (0.4) | 17 of 30 |
    | Coast position RMS [m] | stressed | 2.597 | 2.886 | +0.289 (1.2) | 17 of 30 |
    | | calibrated | 2.612 | 2.892 | +0.280 (1.2) | 18 of 30 |
    | Mean apogee altitude error [m] | stressed | 0.570 | 0.951 | +0.380 (1.0) | 18 of 30 |
    | | calibrated | 0.673 | 1.061 | +0.388 (1.0) | 18 of 30 |

  No metric differs significantly (largest |t| = 1.7, calibrated coast attitude RMS: +0.068° or 6 %, 95 % interval about -0.01 to +0.15°, 19 of 30 runs worse). The NEES, GNSS NIS and barometer NIS means are unchanged (coast attitude NEES/3 1.352 → 1.350 and 0.0986 → 0.0983; barometer NIS 0.134 → 0.132 and 0.140 → 0.138).
- **Reading:** the 10-run hint that the calibrated coast attitude gets a little worse with a short pad (about 0.1°, consistent with a less converged gyro bias that is frozen at launch) is at most a 6 % effect over 30 runs and not distinguishable from noise. A 20 s pad is enough for every measured metric; 30 s has the same 10-run result as 20 s.
- **Saving in simulated time, and (not) in wall time:** simulated time per run of `checkNavigationMonteCarlo` 80 s → 60 s (30 s pad, -25 %), 50 s (20 s, -37 %), 40 s (10 s, -50 %). The wall time hardly follows: a timing probe found that a run spends about 31 s in initialization and only about 3 s executing the flight, and the initialization does not depend on the pad (see "Where the run time goes" below). Alone, in the same session position: pad 50 s 34.9 s per run (init 31.4 s, execution 3.2 s), pad 20 s 33.8 s per run (init 31.3 s, execution 2.4 s): a 20 s pad saves about 1 s per run, 3 %. **After the decision 19 fix (measured later the same day, `padStudy.m` on the repository model, calibrated profile, runs 2-6 of each pad):** at pad 50 s init 4.2 s + execution 5.5 s = 10.1 s per run, at pad 20 s 3.6 s + 4.5 s = 8.5 s per run, so the shorter pad saves about 16 % of the wall time (execution 18 %: it falls less than the simulated time, 37 %, because part of it is fixed). That session was about 3 times slower than the 3.1 s per run of the controlled probe (free memory was 2.6 GB; the cause was not checked), so read the ratio, not the seconds; at 3 s per run the saving is about 0.5 s per run (`padtime.log` in the scratch folder `pad`).
- **Where the run time goes (measured 2026-12-07; `SimulationMetadata.TimingInfo` of every run).** (1) The first run of a MATLAB session spends 72 s in initialization, every later run of the first profile in the same call about 31 s, whatever the pad; the flight itself executes in 2.4 s (50 s of simulated time) to 3.2 s (80 s). (2) The second profile of the same call initializes in 2.5 to 5 s: calibrated after stressed, and stressed after calibrated, so it is the position in the call, not the sensor profile (the 30 runs at a 20 s pad: stressed 33-36 s per run, calibrated 5-6 s per run). A second *call* in the same session with a model already loaded is 25 s, not 2.5 s. (3) MATLAB's profiler on three runs: 120 of the 141 s spent inside `sim` are in Stateflow's `sf` gateway (34 228 calls, 104 s of it self time), and 24 s of that is code generation (`autobuild_local`, `generate_code_for_charts_and_machine`, `eml_gen_inference_report`: three builds per `sim`, about 8 s per run); so the MATLAB Function blocks are rebuilt or re-instantiated for every case, with their large struct parameters. (4) Between consecutive cases these workspace variables differ: `Rocket`, `RocketInitialState`, `Weather`, `Sensor`, `GNSSConfig`, `GNSSInitialState`, `p0`, `v0`, `ba0`, `bg0`; the second profile reuses the same draws as the first. (5) Accelerator mode changes nothing (init 34 s, execution 2.3 s). The model's `DefaultParameterBehavior` is already `Tunable`, and setting it per run changed nothing (init 31 s). **Cause found in a second round of probes (same day):** the Simulink cache of the built charts is keyed by the values of the chart parameters that are not tunable. Flying case 1, case 1 again, case 2, case 1, case 2 in one session gave 150.8 s (first build, 111 new cache files), 1.5 s, **30.8 s (24 new files, 6 code builds)**, 2.4 s and 2.6 s (no new files): a case whose values were flown before in the session initializes in 1.5 to 2.6 s (so the second profile, which reuses the draws of the first, is fast: (2) above), a case with new values pays one build per chart that reads them. Swapping one variable at a time from case 2 into case 1 (init, new cache files): `Rocket` 17.3 s, 18 files; `Weather` 17.2 s, 15 files; `GNSSConfig` 14.9 s, 9 files; `RocketInitialState`, `Sensor`, `GNSSInitialState`, `p0`, `v0`, `ba0`, `bg0` 1.1 to 2.2 s, no files. The model has 30 charts; the parameter data with Tunable = false are `Rocket` and `Weather` in `Enviroment/Rocket_dynamics/Rocket_force_truth`, `Rocket_kinematics`, `Rocket_step` and `Enviroment/Weather Model/Weather_truth` (4 charts), `GNSSConfig` in `Navigation/State Estimation/MEKF` and `Sensors/GNSS/GNSS Consume` (2 charts), and `CdLookup` in `Control/Cd LookUp Table/Cd Selection` (not varied by the Monte Carlo); every other parameter data of every chart is tunable. A case with new `Rocket`, `Weather` and `GNSSConfig` values therefore rebuilds 6 charts, about 31 s. The wall time per run varied between campaigns (33-36 s, 77-91 s, 113 s median, 130 s with two sessions open) with the same check on the same machine; the controlled probes above reproduce 34-35 s, and the cause of the slower campaigns is not known (machine load is possible; nothing else of mine was running).
- **The fix: tested on a scratch copy, then applied to the repository model (2026-12-07, on your go-ahead; uncommitted when written).** First a copy of the model saved under another name (`NRPtun`) with `Tunable` set to true, by script (`Stateflow.Data.Tunable`), on the ten parameter data above: `Rocket` and `Weather` in the four truth charts, `GNSSConfig` in `MEKF` and `GNSS Consume`. No block code and no wiring changed. Results:
  - **Initialization:** cases 1-3 of the plan in one session, repository model 80.6, 35.0, 31.1 s (execution 3.3-3.5 s); copy 30.4 s (first build of the copy), 1.3, 1.2 s (execution 1.8-1.9 s), case 1 again 1.2 s. The flight also executes faster on the copy (1.8 s instead of 3.3 s); the reason was not investigated.
  - **Bit-identity:** the 22 logged signals of cases 1-3 identical; the 11 flights of the earlier bit-identity runs (IREC default and modes 0-4, Calisto mode 4 and modes 0-3, variables from the model `InitFcn`, 16 logged elements each) 0 mismatches in all 11; the Monte Carlo check at 30 runs per profile on the copy (34 PASS, 0 FAIL, 40 INFO) gives all 870 per-run values of each profile identical to the earlier 30-run campaigns of the repository model (largest difference 0).
  - **Time:** after the first build of the session (73 s), the 59 remaining runs of the two profiles averaged 1.2 s initialization plus 1.9 s execution, about 3.1 s per run instead of about 35 s in the controlled probes; the 30-run campaign took 183 s (stressed, including the 73 s build) and 103 s (calibrated) against 3934 s and 3992 s for the earlier campaigns of the repository model (two sessions in parallel; their per-run times were not explained, see above).
  - **Applied to the repository model:** the same ten parameter data, by script (`applyTunable.m`), then `save_system`; model SHA-256 `16c0d76b...2486` -> `a8986ab294cd512a6b24a4a0621dd715380ed798eca0d7f9eee0867d76a04b46`. Against the committed model (`cmpHead.m`): chart code differences 0, blocks 786 and 786 (none added or removed), dialog parameter differences 0, lines 760 and 760, and exactly the ten `Tunable` flags differ. `checkFlightPhase` 27 PASS, 0 FAIL, 2 INFO; `checkNavigation` 69 PASS, 0 FAIL, 13 INFO; the 11 flights, repository model against the committed one: 16 logged elements each, 0 mismatches in all 11; `checkNavigationMonteCarlo` at its default (10 runs per profile) 36 PASS, 0 FAIL, 38 INFO with R1 worst 1.35e-11 (stressed) and 1.30e-11 (calibrated), the roundoff level of before the edit (the baselines are unchanged). That campaign ran while another MATLAB session was running (stressed 223 s including the first build, calibrated 97 s), so its times are not the 3 s per run of the controlled measurement above. The first build of a session (30-80 s) stays. `Cd Selection` keeps `CdLookup` non-tunable (the Monte Carlo does not vary it). If you have the model open in your own MATLAB, reload it before editing.
- **What changing the default would touch:** `Rocket.IgnitionTime` in `rocketPlantSettings.m` (the gust times follow); the hard-coded 50 in `main.m` and `csv_extract.m` belong to the legacy replay of recorded data (NAV-31) and stay; the three Monte Carlo baselines (`UpdateBaseline`), the nominal event times quoted in this ledger (liftoff 50.34 s, BOOST 50.48 s, COAST 53.64 s, apogee 76.36 s, DESCENT 76.94 s), and `checkFlightPhase` (nominal flight to ignition + 40 s) and `checkNavigation` have to be re-run. The Launch Detector only starts after `launch_detect_min_time` = 5 s (`mekfSettings.m`), so the pad cannot be shorter than that; 10 s is the shortest flown.
- **Implementation (2026-12-07, your instruction: "Change for 20 s until the temperature effects are modelled"; uncommitted when written).** `Rocket.IgnitionTime = 20` in `settings/rocketPlantSettings.m` (one line; the gust start times follow through `weatherSettings.m`; `main.m` and `csv_extract.m` keep their 50 s). The three Monte Carlo baselines were rewritten with `UpdateBaseline` (10 runs, seed 20261014, model SHA-256 a8986ab2...4b46): `navigation-montecarlo-stressed.json`, `-calibrated.json`, `-stressed-simulated.json`; the stressed and calibrated per-run values equal the 20 s study of this entry exactly (290 values per profile, 0 differing), so the setting and the run-time override give the same flights. Checks at 20 s: `checkFlightPhase`, `checkNavigation`, `checkSensors`, `checkBaroScaleEstimator`, `checkCanarioCd`, `checkRocketPlant`, `checkRocketWeather`, `checkRocketAerodynamics`, `checkRocketMotor`, `checkRocketAirbrake`, `checkRocketAirbrakesCd`, `checkRocketCdLookup`, `checkRocketCdLookupCsv`, `checkRocketCenterOfMass`, `checkMandiocaMotorData`, `checkAirbrakeLQR`, `checkAirbrakeMPCState`, `checkRocketWeatherForecast` pass; the Monte Carlo check (written baselines) 34 PASS, 0 FAIL, 40 INFO for stressed and calibrated and 17 PASS, 0 FAIL, 20 INFO for stressed-simulated. Four checks fail, with the same message at 20 s and at the committed 50 s (the committed tree run from a scratch copy): `checkRocketAirbrakeSimulation` ("Cd table must be selected on every sample"), `checkRocketMonteCarlo` ("Zero-uncertainty campaign changed the current nominal flight", INT-07), `checkRocketCdControl` (analyticCoastAndPoweredTrajectories, majorStepCommandAndContinuity; ENV-02), `checkIrecConfiguration` (the independent RocketPy motor reference `validation\mandioca-static-fire-v1\rocketpy-reference\motor-reference.json` is not in the repository). Nominal event times at 20 s (IREC, airbrake off): liftoff 20.34 s, BOOST 20.48 s, COAST 23.64 s, apogee 46.36 s (3488.5 m), DESCENT 46.94 s, each exactly 30 s earlier than the values quoted at 50 s elsewhere in this ledger (those dated measurements stay as written). **To revisit** when the temperature effects of SEN-21 are modelled (a pad soak and warm-up model is the case for a longer pad).
- **Limits:** airbrake off, IREC parameters, nominal weather and the standard dispersions only; two sensor profiles; the detector is not stressed (a real pad has disturbances the plant does not model, NAV-09); the real prelaunch interval also depends on launch operations and on the IMU's real warm-up and bias instability, which the sensor model only partly captures, so the result says what the estimator needs, not what a flight line allows. Pads shorter than 10 s, and pads of 30 and 10 s at 30 runs, were not flown.
- **Linked:** NAV-07, NAV-09, NAV-21, NAV-31, NAV-34 (step 2 cost analysis).
- **Status: measured 2026-12-07; the initialization time is fixed in the model 2026-12-07** (ten chart parameters made tunable, bit-identical, uncommitted when written; decision 19); the default pad is 20 s since 2026-12-07 (decision 18, to be revisited when SEN-21 temperature effects are modelled; baselines refreshed; uncommitted when written); the harnesses are scratch (section E).

---

## B4. Control issues (subsystem approved; issues open)

Evidence comes from isolated checks of the model's embedded Control code (`ctl_isolated.m`) and closed-loop whole-model runs (`ctl_closedloop.m`: active IREC default; Calisto `rocketpy-airbrakes` with brakes disabled, mode 4 MPC, and mode 1 RocketPy law; 120 s each; fixed seeds).

- **Control-law study and mode 5 (2026-12-08, on your request "analyse the best way to do this control logic"; model, settings and code changed, uncommitted).**
  - **Harness (scratch, MATLAB only).** Truth plant `rocketPlantStep` with `MaxStep = Ts` (apogee changes 0.09 m, 9 times faster); Calisto `rocketpy-airbrakes` with the RocketPy airbrake table (`RocketCdLookupSource='scenario'`); dispersed truth from `rocketMonteCarloSample`, onboard `Airbrake` and `CdLookup` nominal; paired runs (one boost per run, every law branched at burnout); controller at 10 Hz on inputs one step old; ideal actuator. Navigation errors are a stand-in, not the MEKF: vertical velocity N(0, 1 m/s) bias decaying with 5 s plus Gauss-Markov 0.25 m/s, 10 s; altitude Gauss-Markov 1.6 m, 10 s (IREC Monte Carlo coast RMS 0.29 m/s and 1.6 m; early-coast errors of CTL-03); accelerometer bias N(0, 0.05 m/s²). The harness predictor equals `rocketAirbrakePredictApogee` (3309.76, 2889.10, 2673.83 m on three states); unbraked nominal apogee 3300 m (whole model 3305 m).
  - **Laws.** Mode 0; mode 4 (MPC); the reference-curve law of a 2025 EuRoC technical report (closed and open curves, speed interpolated between them); A0/A100 interpolation ("bracket"); rate-aware shooting (9 deployment levels predicted with the actuator ramp, the level that hits the target interpolated); and drag-scale variants from the axial accelerometer: `+k` (closed brakes, first 1 s of coast) and `+k cont.` (continuous, 2 s forgetting, at the current deployment).
  - **Results.** Controller error = apogee minus the target clamped into each run's reachable interval [full open from the gate, brakes off]; RMS in metres. 30 runs unless noted.

    | Case | Mode 0 | MPC | Curves | Bracket | Shoot | Shoot + k | Shoot + k cont. | MPC + k |
    |---|---|---|---|---|---|---|---|---|
    | 200 m/s gate, target 3100 m, actuator 0.2/s | 9.6 | 1.5 | 1.5 | 1.6 | 1.6 | 1.5 | – | 1.4 |
    | No gate, 3000 m, 0.2/s | 83 | 8.3 | 3.1 | 3.8 | 5.2 | 2.2 | 1.8 (15 runs) | 2.6 |
    | No gate, 3000 m, 1.0/s | 65 | 6.2 | 3.1 | 4.1 | 5.7 | 2.5 | 1.8 (15 runs) | 2.4 |
    | Brakes 30 % weaker than the onboard table, 0.2/s (15 runs) | – | – | 30.5 | 18.8 | – | 22.6 | 20.4 | 54.5 |
    | Brakes 30 % weaker, 1.0/s (15 runs) | – | – | 28.9 | 14.8 | – | 4.1 | 1.75 | 40.3 |
    | Brakes 30 % stronger, 0.2/s (15 runs) | – | – | 1.9 | 3.3 | – | 2.5 | 1.8 | 3.4 |
    | Brakes 30 % stronger, 1.0/s (15 runs) | – | – | 1.9 | 3.6 | – | 2.7 | 1.8 | 2.6 |

    - With the 200 m/s gate the unbraked apogee is 3305 ± 118 m and full opening from the gate gives 3060 ± 121 m, so 3100 m was reachable in 16 of 30 runs; every law but mode 0 stays within about 1.5 m RMS of the reachable value and the total error is +28 to +31 m mean, 57–58 m RMS: the gate, not the law, sets the accuracy.
    - Mode 0 over-brakes without the gate (−81 m mean at 0.2/s): its fixed gain and level-zero forecast ignore the braking already commanded and the slow retraction.
    - Weak brakes with the slow actuator: every law overshoots; the two highest flights (3458 and 3479 m unbraked) reach +46 and +63 m even for the shooting law (actuator-limited; with 1.0/s the same flights are within 4.3 m).
    - The curve law cannot learn the brakes' real strength (+23 to +24 m mean with brakes 30 % weaker); stronger brakes are harmless for every law.
    - MATLAB time per call: curves 0.07–0.1 ms, shooting 6–8 ms, MPC 32–39 ms.
  - **Decisions (your choices, 2026-12-08; decision 22).** Recommended: shooting with the continuous drag estimate. Chosen: the reference-curve law, built as mode 5; the 200 m/s gate replaced by a Mach 0.8 gate; actuator rate kept at 0.2/s (the actuator will be modelled later).
  - **Implementation.**
    - `settings/airbrakeSettings.m`: `Airbrake.MaxMach = 0.8` (new: every mode except 1 deploys only below this onboard Mach number, Navigation ground speed over the onboard ISA sound speed, strict <) and `Airbrake.MaxUpVelocity = Inf` (was 200; a finite value adds the upward-speed gate back); mode 5 documented; `Airbrake.Curves` built at initialization (0.64 s).
    - New `functions/aux_Rocket/rocketAirbrakeReferenceCurves.m`: 401 heights from 0 to the target; closed- and open-brake curves by backward midpoint integration (0.02 s) of the onboard model of `rocketAirbrakePredictApogee` (dry ISA, g(h), nominal mass and area, Cd from `CdLookup` at the level plus the nominal coast Cd for incremental tables).
    - New `functions/aux_Rocket/rocketAirbrakeCurveCommand.m`: the mode 5 command (interpolation fraction clamped to [0, 1]; status inside / below the closed curve / above the open curve); refuses curves built for another target or launch altitude (`Airbrake:StaleReferenceCurves`).
    - Model, two charts only (SHA-256 `dfaa2f35ccda90eb25f3d953ed2393b7df224c6e2091fe0bb52cde67a49ad0b5`): `Control/Flight_enable` adds the Mach gate; `Control/Control Law/Guidance_enabled/Airbrake_guidance` adds the mode 5 branch (10 Hz; the command is held in the modes 0–2 memory; `rawRequest` is the unclamped fraction; `guidanceInfo(1:4)` = [valid; status; vClosed; vOpen]; no apogee forecast). `Guidance_diagnostics` and the actuator need no change: mode 5 takes the modes 1/2 memory path and the rate-limited actuator.
    - `runRocketMonteCarlo.m` rebuilds the curves after a target override and `rocketMonteCarloSample.m` after a launch-altitude change; `rocketAirbrakeControl.m` (the `.m` reference of modes 0–4) gets the same Mach gate (structs without `MaxMach` unchanged) and does not implement mode 5; `runRocketAirbrakeExample.m` reports `MaxMach` and skips the infinite speed line; `checkFlightPhase` tests the Mach gate (G1 updated, new G4) and its reference policy includes it.
    - Defaults: the IREC airbrake stays disabled (CTL-01) and the Calisto airbrake scenario stays mode 4 (decision 22, open); the gate change alters only Calisto airbrake flights. *Later:* the Calisto airbrake scenario uses mode 5 since `56f2931` (2026-12-09), and IREC since 2026-12-13 (decision 22).
  - **Checks.** `checkFlightPhase` 28 PASS, 0 FAIL, 2 INFO (new G4); `checkNavigation` 69/0/13; `checkNavigationMonteCarlo` both profiles 36/0/38 with R1 worst deviation 0 (IREC flights bit-identical); `checkRocketAirbrake`, `checkAirbrakeMPCState`, `checkAirbrakeLQR`, `checkRocketPyAirbrake`, `checkRocketPyExactAirbrake` without failures. Model against HEAD: code differs only in the two charts; 787 blocks in both; no dialog-parameter difference.
  - **Whole model, real MEKF** (Calisto `rocketpy-airbrakes`, Mach 0.8 gate, target 3000 m, `runRocketMonteCarlo` 20 runs, seed 20261014, 32 s after ignition, stressed sensor profile):

    | Case | Apogee error mean ± std | RMS | Min / max | Within ±10 m |
    |---|---|---|---|---|
    | Brakes off | +290.6 ± 117.8 m | 312.5 m | +77.5 / +484.9 m | 0 / 20 |
    | Mode 4 (MPC) | +4.6 ± 9.0 m | 9.9 m | −6.8 / +34.5 m | 16 / 20 |
    | Mode 5 (reference curves) | +1.9 ± 2.9 m | 3.4 m | −2.3 / +7.4 m | 20 / 20 |

    Paired mode 5 minus mode 4: −2.8 ± 7.4 m. Before the gate change the nominal mode 4 flight was +50.65 m (CTL-04).
  - **C++ export (2026-12-08, on your request).** New folder `Navigation/cpp/` (C++17; no heap, exceptions or global state):
    - `include/airbrake/curve_command.hpp`, hand-written: the table type, the compile-time check `curvesValid`, CRC-32 and `curveCommand`, the same arithmetic as `rocketAirbrakeCurveCommand.m` in float32; non-finite inputs return level 0 (brakes closed) instead of an assertion.
    - `include/airbrake/reference_curves.hpp`, generated by the new `functions/aux_Rocket/rocketAirbrakeExportCurves.m`: float32 tables printed exactly, target, pad altitude, CRC-32, a `static_assert` on the tables and 144 test cases with the MATLAB command. The checked-in file is the Calisto airbrake example.
    - `tests/test_reference_curves.cpp` (self-test) and `README.md` (how to regenerate for a launch and build).
    - The curves are constant in flight: regenerate them for the launch-day target, surveyed pad altitude, measured post-burn mass, reference area and drag tables.
    - Grid size: 401 points (7.5 m, 3.2 KB) change the command by at most 1.4e-4 against MATLAB. 101 points change it by up to 0.5 % below 90 % of the target but flip it completely near the top, where the curves converge (201 points: up to 27 % between 2700 and 2950 m), so 401 stays the default.
    - New check `tests/checkAirbrakeCurvesExport.m`: 5 PASS, 0 FAIL, 1 INFO (tables and CRC read back, float32 rounding, compiles with g++ 15.1 `-std=c++17 -Wall -Wextra -Werror` and runs the self-test: worst level difference 4.4e-7 over 144 cases, CRC equal in MATLAB and C++).
  - **Limits.** The onboard airbrake table must be right: mode 5 has no in-flight correction, and the harness gives 29–30 m RMS overshoot with brakes 30 % weaker than the table (for IREC this makes CTL-01's data decisive). The curves assume the nominal post-burn mass, the standard atmosphere and a vertical coast (CTL-05, CTL-10); the actuator rate is not part of the law and the command has no low-pass filter (the rate limit plays that role); every run used an ideal actuator (ACT-01). Calisto only; the harness used a navigation-error stand-in, the whole-model check used the real MEKF but only the nominal airbrake table.

### CTL-01 (High): no airbrake authority in the active IREC configuration

- **Where:**
  - `settings/airbrakeSettings.m:24` (`Airbrake.Enabled=0` for IREC).
  - `settings/rocketCdLookupSettings.m:127-142` (`irec-nominal`: a level-independent Cd table, and `Rocket.UseCdLookup=0`).
  - `rocketPlantAerodynamics.m:29-31` (the plant ignores Cd commands when `UseCdLookup=0`).
- **Evidence:**
  - IREC default run: command and actuator are 0 throughout; apogee 3487.96 m AGL (the 3000 m target is not pursued).
  - Isolated check M8: the IREC table gives identical minimum and maximum reachable apogees (2984 m from the test state), so the MPC has no authority and would only saturate.
- **Proposed action:** obtain IREC airbrake drag data (CFD, wind tunnel or flight), add an IREC incremental Cd table, then enable and tune. Until then the IREC closed loop cannot be verified.
- **Review summary (2026-12-13), proposed addition:** Limit Calisto conclusions to the tested configuration: they do not transfer to IREC (your decision: the scope rule only; the IREC part stands above).

### CTL-03 (Low): Navigation errors dominate apogee prediction early in coast

- **Evidence (check P1–P3, IREC truth apogee 3487.96 m):**

  | t [s] | flight-path angle | 1-D onboard model, truth input | same, Navigation input | 2-D model, truth input |
  |---|---|---|---|---|
  | 55 | 83.8° | +5.5 m | +10.3 m | −3.2 m |
  | 58 | 83.1° | +2.6 m | −22.1 m | −2.8 m |
  | 66 | 78.5° | −0.2 m | −14.9 m | −1.6 m |
  | 74 | 49.1° | −0.3 m | −0.2 m | −0.4 m |

  In the Calisto closed loop, the minimum-peak prediction at gate opening was 3043.3 m vs 3050.65 m realized (−7.4 m).
- **Linked:** NAV-08 (boost/early-coast velocity error); NAV-33 (after a GNSS loss the apogee-prediction error is −24 m for a loss at 8 s and −2.6 m at 20 s on one forecast day).

### CTL-04 (Medium): deployment gate makes the target unreachable

- **Where:** `Control/Flight_enable` (gate requires `v_up < Airbrake.MaxUpVelocity` for every mode except 1); `settings/airbrakeSettings.m:34` (200 m/s; the comment says "modes 0/2/3" but the gate also applies to mode 4).
- **Evidence (Calisto `rocketpy-airbrakes`, target 3000 m AGL):**

  | Variant | Apogee AGL | Error | First deployment |
  |---|---|---|---|
  | Brakes disabled | 3305.04 m | +305.04 m | — |
  | Mode 4 MPC (scenario default) | 3050.65 m | +50.65 m | 58.10 s (v_up = 200 m/s, 1652 m AGL) |
  | Mode 1 RocketPy law | 2999.69 m | −0.31 m | 57.40 s (1500 m AGL, v ≈ 212 m/s) |

  All 154 MPC updates returned status 3 ("target below envelope → open at the maximum rate"); no QP was solved in flight. Mode 1 is not target-seeking, so its near-zero error is coincidental for this vehicle.
- **Proposed action:** confirm whether 200 m/s is a real structural/aerodynamic limit. If it is, set the target to what is reachable (≥ ≈3050 m for Calisto) or include the gate in the MPC's reachability. If not, lower or remove the gate for mode 4. Fix the settings comment either way.
- **Verify:** closed-loop apogee error and the MPC status histogram (status 1 should appear).
- **Status (2026-12-08):** the 200 m/s gate is replaced by a Mach 0.8 gate (your decision; `Airbrake.MaxMach`, `MaxUpVelocity = Inf`) and the settings comment is fixed. Whole model, 20 runs, target 3000 m: mode 4 +4.6 ± 9.0 m, the new mode 5 +1.9 ± 2.9 m (dated block above). Open: whether Mach 0.8 is inside the airbrake's real load limit (team) and the target per vehicle (decision 9). ~~The default law (decision 22).~~ Default law decided 2026-12-13: mode 5 (decision 22).
- **Review summary (2026-12-13), proposed addition:** Identify the applicable category before selecting the competition reference. For SRAD Solid 10K, 10,000 ft AGL equals 3,048 m, 48 m above the 3,000 m example (checked: 2027 Rules and Requirements, revision P1, Table 3-1). Link the mode decision to INT-10. *Added (your decision):* the score uses the official COTS barometric logger (R&R-3.6.2, §6.6), so define the airbrake target in the logger's measure, not true height: on a day 10–20 K above standard they differ by about 100–200 m at 3048 m (PA-16).

### CTL-05 (Low): 1-D vertical guidance model

- **Where:** `Airbrake_guidance` (`coastAcceleration`, `mpcAcceleration`, `mpcCd`): drag ∝ v_up·|v_up| and Mach = |v_up|/a, with no horizontal velocity.
- **Evidence:** ≤ 5.5 m apogee error with truth inputs on the IREC coast (CTL-03 table). A 2-D model with the same parameters gives ≤ 3.2 m. The float32 MPC prediction matches a double-precision ODE of the same model to 0.004 m (M9).
- **Proposed action:** include horizontal speed (or the flight-path angle) in drag and Mach; small cost.

### CTL-06 (Low): mode 1 stays deployed during descent

- **What:** the RocketPy law (`0.1·v + 0.01·v_prev²`) has no post-apogee stop. In the model it retracts briefly at apogee and then reopens fully for the rest of the descent (55 s at full deployment). RocketPy's example terminates at apogee, so it never shows this.
- **Proposed action:** if mode 1 is kept for comparison only, document this; for flight use, add the stop latch the other modes have.
- **Linked (2026-12-07):** the descent latch is now computed by the `Flight Phase` block in every mode (NAV-34); `Flight_enable` still ignores it in mode 1, so this behaviour is unchanged.

### CTL-07 (Medium): MPC solver path and timing not verified in flight conditions

- **Evidence:**
  - Grid check (36 coast states, Calisto table): commands within [0, 1]; |Δ| ≤ 0.02 per 0.1 s; exit flag 1 on every solve; ≤ 8 QP iterations (budget 80); KKT ≤ 5.9e-5; violation ≤ 2.4e-6.
  - Only 2 of 36 states used the QP (status 1); the rest were saturated (16 deploy, 18 retract).
  - MATLAB call time: median 5.7 ms, maximum 250 ms (includes first-call overhead). Timing on the ESP32-S3 target is not verified.
- **Proposed action:** a reachable-target scenario that exercises status 1 in closed loop; processor-in-the-loop timing.
- **Review summary (2026-12-13), proposed addition:** Record execution times, deadline misses and which computational paths the tests exercised.

### CTL-08 (Low): documentation and cleanup

- **What:**
  - The `MaxUpVelocity` comment says modes 0/2/3 but the gate also applies to mode 4 (CTL-04).
  - The `inlineMPC` header says it uses "the code-generating MPC Toolbox solver", but the code uses its own active-set QP (`mpcActiveSetQP`).
  - `Control/Cd LookUp Table` output is terminated (`Onboard_Cd_estimate`), so its result is unused.
  - All Control inputs pass through one-sample Unit Delays (0.02 s), adding latency on top of the 10 Hz update; this isn't documented.

### CTL-09 (Medium): Control test coverage

- **What:** no tracked check covers Control logic.
  - Local-only results this session: `checkAirbrakeLQR`, `checkAirbrakeMPCState`, `checkRocketAirbrake`, `checkRocketAirbrakesCd`, `checkRocketPyAirbrake`, `checkRocketPyExactAirbrake` and `checkCanarioCd` PASS.
  - `checkRocketAirbrakeSimulation` refuses to run unless the model is already loaded. Run that way, it FAILS: "Cd table must be selected on every sample" (`checkRocketAirbrakeSimulation.m:108-110`). The check runs the current default configuration (IREC), where `Rocket.UseCdLookup=0`, so the plant's table-active flag (`cdInfo(3)`) is 0. The check predates the IREC default, as with ENV-02; it should select the Calisto airbrake configuration explicitly.
- **`checkRocketAirbrakeSimulation` diagnosed and fixed (2026-12-10, your choice: option 2; only the check changed, uncommitted when written).**
  - **Which flag fails.** Only `RocketCdControl(:,3)`, the plant's "Cd table applied" flag (`cdOverrideEnabled && Rocket.UseCdLookup>0.5`, `rocketPlantAerodynamics.m:29-31`, logged by `Enviroment/Rocket_dynamics/Cd_control_log`). It is 0 on every sample of all three flights (4251 of 4251, 17501 of 17501, 4251 of 4251), from t = 0 on the pad to the end of the flight. The other flags in the same assertion are constants: `RocketCdLookup(:,6:7)` is fixed at 1 in `Enviroment/Physical_Cd_lookup/True_airspeed_Cd`, and `AirbrakeControl(:,12)` in `Control/Control Law/Guidance_diagnostics`. They cannot fail.
  - **Cause.** The check flew the default vehicle. IREC (`irec-nominal`) has no airbrake drag data and sets `Rocket.UseCdLookup=0` (`settings/rocketCdLookupSettings.m:41`), so the plant uses its Mach curves. In the IREC target flights the brakes open fully and the applied Cd still equals the nominal Cd (difference 0), consistent with CTL-01. The check was written for the generic demonstration vehicle with the legacy speed table: its lookup reference read `CdLookup.VelocityBreakpoints`. With `RocketParameterSet='generic'` and `RocketCdLookupSource='scenario'` the unchanged check passes (163 s).
  - **Not a regression.** The check file is identical at `c19c87f` (2026-11-29, the commit that added it, when IREC was already the default), at `2eafa52` (before `707bc6b`, `b201600`, `56f2931` and `d3f2fd5`) and at `75c6f48`. It fails the same way on all three.
  - **Second fault, behind the first.** On Calisto (Canario, total Cd on a Mach × deployment grid, `Mode=2`) every flag passes, but the lookup reference stops at line 114 ("Unrecognized field name VelocityBreakpoints"). A Mach table must be read with Mach = airspeed / local sound speed; the speed of sound in these flights runs from 321 to 335 m/s.
  - **Options given.** (1) Pin the generic vehicle (passes as is). (2) Port the check to Calisto with a Mach-axis reference (chosen). (3) Follow whatever configuration is loaded (vacuous for IREC). (4) Retire it in favour of a tracked Control check.
  - **Fix (`tests/checkRocketAirbrakeSimulation.m`).**
    - The check pins `RocketParameterSet='calisto'`, `RocketScenario='rocketpy-airbrakes'` and `RocketCdLookupSource='canario'`, both in its own workspace and in the InitFcn. It asserts that the Mach grid and the plant table are active.
    - It saves seven base-workspace selectors (the three above plus the four weather ones), hides them during the flights and restores them at the end. Previously a selector left by an earlier run changed the check's flights, and a pinned selector left behind would have made the next ordinary run fly Calisto (ENV-04's selector issue).
    - New lookup reference: Mach = logged true airspeed / Environment sound speed (`WeatherTruth(:,6)`; columns 4:8 are [rho; p; a; T; humidity]). Mach and deployment are clamped to the table as in the plant, then interpolated with `interp2`. A new assertion `AirbrakeCheck:LookupQuery` compares the plant's logged query coordinates with these values.
    - The plot window is now ignition to ignition + 35 s; it was 50–85 s, which has shown only descent since the 20 s pad (NAV-35). The line for the former 200 m/s gate is removed. Law mode 0 and the 3000/2900 m targets are kept.
  - **Verification.**
    - The check passes all three flights in 206 s. Query error 0; Cd against the reference ≤ 2.2e-16; brakes-retracted Cd against the level-0 column 1.1e-16; airspeed against truth 5.7e-14.
    - Apogees: brakes off 3697.1 m (stop latch 48.20 s); 3245.6 m for both targets (45.36 s).
    - The reference catches a wrong axis. Against the 1e-12 limit: a constant 340 m/s speed of sound gives a Cd error of 4.0e-3, the launch-site speed of sound throughout gives 2.9e-3, and speed read as Mach gives 1.35.
    - Restore: an IREC selector and forecast weather planted in the base workspace came back after the check, and the other selectors stayed absent.
    - `checkNavigationMonteCarlo`: 36 PASS, 0 FAIL, 38 INFO; R1 1.26e-11 (stressed) and 1.80e-11 (calibrated), unchanged.
  - **Left as is.** With the Canario table, 3000 m and 2900 m are both unreachable: the brakes open fully from Mach 0.8, so the two target flights are identical and partial deployment is not exercised. Targets between about 3250 and 3700 m (for example 3500 and 3400 m) would exercise it; the target is decision 9. The check still needs the model loaded.
- **Proposed action:** make `ctl_isolated.m` (RocketPy-law equivalence, gate sequence, MPC constraints) a tracked check.

---

## B5. Actuator issues (subsystem approved; issues open)

The Actuator is one MATLAB Function (`Actuator/Airbrake_deployment`) with a Unit Delay (`Actuator_deployment_state`, X0 = `AirbrakeInitialState(1)` = 0, retracted), at `Airbrake.Ts` = 0.02 s.
- Mode 1: position = clamp(command, 0, 1).
- All other modes: position moves toward the command at `MaxLevelRate` (0.2 /s for IREC and the Calisto airbrake scenario, i.e. 0.004 per tick), clamped to [0, 1]. *Since 2026-12-14 (ACT-05):* at the physical servo rate `Rocket.AirbrakeMaxLevelRate`, which is Control's `Airbrake.MaxLevelRate` when 0 (the default). *Since 2026-12-14 (ACT-06):* optionally behind a transport delay, a target resolution, a first-order lag and a linkage backlash (`Rocket.AirbrakeServoDelay`, `AirbrakeServoResolution`, `AirbrakeServoTimeConstant`, `AirbrakeBacklash`, all 0 by default).

Evidence comes from `act_checks.m` (isolated block code plus the closed-loop logs from the Control review): 14 PASS.
- 0→1 takes exactly 5 s.
- Mode 1 position equals the command exactly.
- In the mode-4 run, the logged position equals the rate-limit law applied to the logged command (difference 0).
- The IREC actuator is identically zero.
- RocketPy's `AirBrakes.deployment_level` setter (`air_brakes.py:121-137`) also clamps to [0, 1] instantaneously, so mode 1 matches RocketPy's semantics.
- Control's `Guidance_enabled/desired` output resets to 0 when the gate closes, so the brakes retract after the descent stop.

### ACT-01 (Medium): ideal actuator, identical to Control's own model

- **Where:** `Actuator/Airbrake_deployment`; `Control/Control Law/Guidance_diagnostics` (proxy law); both use `Airbrake.MaxLevelRate` and `Airbrake.Ts`.
- **What:** the truth actuator is a pure rate limit with the same rate and initial value as the controller's internal proxy, so the proxy equals the true position exactly. There is no servo lag or bandwidth, deadband/backlash, position quantization (servo steps), aerodynamic hinge-moment dependence of speed, or position feedback. Controller robustness to any actuator mismatch is therefore untested. Mean |command − position| in the mode-4 run was 0.021.
- **Proposed action:** give the truth actuator its own parameters (rate, first-order lag, backlash, load-dependent rate), separate from Control's assumptions; run mismatch cases (e.g. ±30% rate, 50 ms lag).
- **Verify:** apogee error and MPC status with mismatched actuators.
- **Review summary (2026-12-13), proposed addition:** Compare actuator behavior against independent hardware measurements and document residual errors and validity limits.
- **Status (2026-12-14): partly addressed.** ACT-05 gave the truth servo its own slew rate and ACT-06 its delay, resolution, first-order lag and backlash, all plant settings in `Rocket` apart from Control's assumptions (off by default, flights bit-identical). First mismatch numbers are in ACT-06 (a reachable target absorbs them; a saturated brake does not). Open: load-dependent speed (ACT-07), the dispersed mismatch campaign (ACT-11), the comparison with hardware (VAL-02 row `ACTUATOR`).

### ACT-02 (Medium): no failure behaviour

- **What:** no stuck-at, slow-slew, partial-deployment or power-loss modes. A non-finite command triggers `assert` and stops the simulation (check A6) instead of a fail-safe (hold or retract).
- **Proposed action:** failure-injection parameters (stuck at level x after time t; rate scale) and a defined fail-safe for invalid commands.
- **Verify:** closed-loop runs with each failure; apogee and recovery safety.

### ACT-03 (Low): mode 1 is instantaneous

- **What:** mode 1 jumps 0.02 at each 10 Hz update and resets to zero instantly below 1500 m AGL. This matches RocketPy's direct deployment semantics and is fine for comparison, but it is not physically realizable.

### ACT-04 (Low): comment mismatch

- **What:** the block header says only "retained modes 0/2" use the slew; modes 3 and 4 also take that branch.
- **Status: fixed 2026-12-14 with ACT-05.** The ACT-05 header says "The other modes slew at the physical rate"; the ACT-06 header lists what the command meets "in the other modes" and that mode 1 applies it directly.

### ACT-05 to ACT-13: actuator modeling enhancements

Added 2026-11-30 at your request. These are enhancements, not defects. Suggested order: ACT-05 → ACT-06 (with ACT-10) → ACT-08 → ACT-09 → ACT-07 (once hinge-moment data exists) → ACT-11.

- **ACT-05 (High): separate truth-actuator settings.**
  - *What:* `Actuator/Airbrake_deployment` and Control's proxy both use `Airbrake.MaxLevelRate`. `Control/Control Law/Guidance_diagnostics` asserts the rate equals the MPC rate (`Airbrake:InconsistentActuatorSettings`), so a mismatched actuator can't be configured without editing the model.
  - *Proposed:* a separate `Actuator` settings struct (rate, lag, backlash, failure parameters) read only by the Actuator block; `Airbrake.*` remains the controller's nominal assumption.
  - *Verify:* a mismatched run completes without tripping the assertion.
  - *Review summary (2026-12-13), proposed addition:* Separate physical actuator parameters from onboard assumptions. Verify that changing one set leaves the other unchanged.
  - *Status: fixed 2026-12-14 (your request).*
    - *Change:* a new truth setting `Rocket.AirbrakeMaxLevelRate` [1/s] in `config/vehicles/rocketPlantSettings.m` (validated in `rocketPlantValidateConfig`: scalar, ≥ 0). The `Actuator/Airbrake_deployment` block now takes `Rocket` as a parameter (tunable) and slews at that rate; 0 or an absent field uses Control's `Airbrake.MaxLevelRate`, so every existing configuration, test fixture and archived snapshot flies as before. Mode 1 still applies its command directly (ACT-13). It sits in `Rocket` rather than in a new workspace struct so that the Monte Carlo, the post-flight tool and every runner that passes an explicit variable list carry it unchanged, and ACT-11 can disperse it like the other vehicle properties.
    - *Control side unchanged:* `Airbrake.MaxLevelRate` stays Control's assumption (the mode 3/4 actuator proxy). The `Airbrake:InconsistentActuatorSettings` assertion in `Guidance_diagnostics` and in `rocketAirbrakeControl.m` still requires that proxy rate to equal the optimizer's `MaxDeploymentRate`; it no longer constrains the physical servo. `rocketAirbrakeControl.m`, the numerical reference, models the matched servo.
    - *Model:* only the `Actuator/Airbrake_deployment` code and its parameter list changed (scripted edit, compared block by block with `HEAD`: 24 charts, 661 blocks, one dialog parameter). SHA-256 `108c2abdaad15f61b07d083f0f8ba7756c42c19e3d9e3e1716054449b4721515`.
    - *Bit-identity:* the Calisto airbrake flight (mode 5, Canario table, brake fully used), pad to ignition + 35 s, from a `git archive` of `HEAD` and from the working tree: `RocketPlantState` and `AirbrakeControl` differ by 0 (2751 samples; realized slew 0.200 /s).
    - *Check* `checkAirbrakeActuator` (new, `tests/integration`, 8 PASS, 0 FAIL, 3 INFO, about 60 s after the model build): five Calisto airbrake flights to ignition + 35 s. S1: servo set explicitly to Control's 0.2 /s equals the default 0 sample for sample. S2: servo at 0.1 /s in mode 5 completes, its realized slew is 0.100 /s and its deployment differs from the default by up to 0.57. S3: mode 4 (MPC, own proxy at 0.2 /s) with the 0.1 /s servo completes without the assertion and stays within 0.1 /s. S4: Control's assumed rate halved with the servo explicit at 0.2 /s equals the default (mode 5 does not read it). S5: the two mismatched runs differ from the nominal settings only in the servo field (and the law mode). S6: the model file is not modified.
    - *Numbers (INFO):* apogee 3256.0 m above the pad with the 0.2 /s servo, 3393.2 m with 0.1 /s (modes 5 and 4 alike: both laws command full open behind the Mach gate and the servo is the limit). The Canario table cannot reach the 3000 m target in either case, as the ENV-18 study and the PA-15 demonstration found.
    - *Open:* lag, backlash, resolution and failures (ACT-06, ACT-09) go into the same `Rocket.Airbrake*` group; Control-side use of a measured position (ACT-08, ACT-12).
- **ACT-06 (Medium): servo dynamics.**
  - *What:* speed limit plus first- or second-order response (bandwidth, damping) identified from bench step tests; command transport delay (servo PWM refresh ≈ 50 Hz plus bus latency); position resolution (PWM or encoder steps); linkage backlash/deadband.
  - *Verify:* step and ramp responses vs bench data; closed-loop apogee sensitivity.
  - *Status: built 2026-12-14 (your request); off by default until bench step tests of the flight servo (your decision 39, 2026-12-14).*
    - *Model.* In every mode but 1 the command meets, in order: (1) `Rocket.AirbrakeServoDelay` [s], a transport delay of a whole number of `Airbrake.Ts` samples, at most 50 (block assertion `Airbrake:InvalidServoDelay`), the servo holding its initial position until the first delayed command; (2) `AirbrakeServoResolution` [-], the target rounded to this step, which must divide 1; (3) the slew limit (`AirbrakeMaxLevelRate`, ACT-05) with `AirbrakeServoTimeConstant` [s]: the servo moves at min(rate, |error|/τ), a position loop with a saturated speed, exact in each regime over a sample (factor 1 − e^(−Ts/τ)), not in the sample that crosses between them; (4) `AirbrakeBacklash` [-], the total play b, a play operator between servo and flaps. The servo end points are trimmed b/2 beyond each flap stop (servo target = level·(1 + b) − b/2, servo within [−b/2, 1 + b/2], flaps within [0, 1]), so the flaps still close and open fully; the servo starts at the trimmed position of the initial level, so for a retracted brake the play is taken up on the closing side and the first opening crosses the whole play. All four are 0 by default, which leaves the pure slew limit. Mode 1 bypasses them (ACT-13). Not modeled: a second-order response (overshoot; needs a bench step that shows it), the speed under load (ACT-07), a play preloaded to one side by the air load, and the level → servo angle → flap angle mapping (ACT-10).
    - *Trimmed end points (second version the same day).* The first version clamped the servo to [0, 1], so with play the flaps stopped b/2 short of full open and b/2 short of closed; an independent review (gnc-physics-reviewer) pointed out that the end points are trimmed at integration so the flaps sit on their stops. On the saturated Calisto flight below, b = 0.02 then gave +5.8 m, part of it from the lost travel; with the trimmed end points it gives +8.4 m, all of it from the time the servo needs to cross the play.
    - *Code.* `config/vehicles/rocketPlantSettings.m` (the four settings), `rocketPlantValidateConfig` (delay and τ from 0 to 1 s, resolution and backlash from 0 to 0.5, resolution dividing 1), the Actuator block (persistent command buffer of 51 samples and servo position; the flap position still comes from the Unit Delay). Scripted edit compared with `HEAD` block by block: only the `Actuator/Airbrake_deployment` code differs (26 charts, 691 blocks, no dialog parameter). SHA-256 `64833bb7de7fd658b473ad66f45ffffa72dc71248e14c02a50f2ec980b382fcd`.
    - *Bit-identity.* The Calisto airbrake flight (mode 5, Canario table), pad to ignition + 35 s, from a `git archive` of `4c8a5f0` and from the working tree: `RocketPlantState` and `AirbrakeControl` differ by 0 (2751 samples). IREC (airbrake disabled): `checkNavigationMonteCarlo` `stressed` R1 = 0.
    - *Other checks* (working tree, second version): `checkDocumentedPresets` 103 of 103 (one new claim: the system overview's "all off by default" against the initialized `Rocket`), `checkIrecConfiguration`, `checkRocketDispersionOptions`, `checkNavigationMonteCarlo` `stressed` (18 PASS, R1 = 0), `checkRocketAirbrakeSimulation` and `checkRocketPlant`, all passing.
    - *Check* `checkAirbrakeActuator` (extended: S7 to S12, ten flights, 17 PASS, 0 FAIL, 5 INFO, about 2 min after the build). S7: the logged target (`AirbrakeControl` column 10) replayed through a plain-loop servo model reproduces the flap position (column 11) exactly with the defaults. S8: the same with delay 2 samples, resolution 0.01, τ 0.05 s and backlash 0.015 in mode 5 (difference 0); the flaps stay within b/2 of the servo, never move faster than the servo rate and reach full open. S9: the first flap movement comes 5 samples after the first rise of the command, the closed form delay + floor(b/(rate·Ts)) (0 in the default flight). S10: mode 4 with the same dynamics (difference 0). S11: a delay of 1.5 samples is refused. S12: the block's persistent state starts afresh in every simulation (the dynamics flight flown again right after one stopped mid-deployment at level 0.40: difference 0). The first run of S8d required the maximum level to equal 1 exactly and failed by one rounding unit ((1 + b/2) − b/2); it now requires ≥ 1 − 1e-12.
    - *Sensitivity (Calisto airbrake, Canario table, standard atmosphere; one nominal flight per case with the same noise seeds, so paired; run-time overrides only).* At a reachable target of 3480 m (unbraked 3701.5 m, brake fully used 3256.0 m), apogee error, mean |command − flap| from the first deployment to the end of the run and the time integral of the flap level:

      | Servo | Mode 5: apogee error [m] | mean \|cmd − flap\| | ∫ level [s] | Mode 4: apogee error [m] | mean \|cmd − flap\| | ∫ level [s] |
      |---|---|---|---|---|---|---|
      | defaults | −0.12 | 0.126 | 9.89 | +0.01 | 0.073 | 12.85 |
      | delay 20 ms | −0.10 | 0.128 | 9.89 | −0.04 | 0.075 | 13.36 |
      | delay 40 ms | −0.11 | 0.130 | 9.98 | −0.03 | 0.076 | 13.72 |
      | delay 100 ms | −0.13 | 0.133 | 9.97 | −0.03 | 0.080 | 13.19 |
      | τ 50 ms | −0.11 | 0.126 | 9.85 | −0.03 | 0.075 | 13.47 |
      | τ 100 ms | −0.12 | 0.127 | 9.91 | −0.06 | 0.076 | 14.01 |
      | resolution 0.01 | −0.09 | 0.126 | 9.75 | −0.03 | 0.075 | 13.03 |
      | backlash 0.01 | −0.12 | 0.128 | 9.92 | −0.06 | 0.078 | 13.89 |
      | backlash 0.02 | −0.13 | 0.132 | 10.17 | −0.06 | 0.082 | 13.89 |
      | typical: 20 ms, 0.002, 50 ms, 0.01 | −0.13 | 0.130 | 9.98 | −0.07 | 0.080 | 13.92 |
      | pessimistic: 40 ms, 0.01, 100 ms, 0.02 | −0.14 | 0.136 | 10.34 | −0.04 | 0.087 | 14.38 |
      | slew −30 % (0.14 /s) | −0.18 | 0.135 | 10.06 | −0.02 | 0.112 | 14.28 |
      | pessimistic, slew −30 % | −0.20 | 0.150 | 10.80 | −0.06 | 0.122 | 15.36 |

      At the default target (3000 m, out of reach: the brake opens fully at the Mach gate and stays open to apogee), mode 5, apogee change against 3255.99 m: delay 20 / 40 / 100 ms +1.69 / +3.37 / +8.38 m; τ 50 / 100 ms +0.02 / +0.05 m; resolution 0.01 0.00 m; backlash 0.01 / 0.02 +4.21 / +8.38 m; typical +5.89 m; pessimistic +11.74 m; the check's case (2 samples, 0.01, 50 ms, 0.015) +9.63 m.
    - *Findings.* (1) With a reachable target both laws absorb the servo: every case within ACT-11's ranges (delay and τ up to 100 ms, backlash up to 2 %, slew −30 %) moves the apogee by at most 0.08 m, paid for in brake use (∫ level up to +9 % in mode 5 and +20 % in mode 4) and in tracking. The slew limit, not these terms, sets most of the gap between command and flaps. (2) With the brake saturated nothing compensates: the apogee rises about 84 m per second of dead time at the start of the deployment, whether it is a delay or the play crossed at the slew rate (b = 0.02 at 0.2 /s is 0.1 s, +8.38 m, the same as a 0.1 s delay); τ and the resolution cost less than 0.1 m. (3) Observation for Control, unchanged here: between the gate and apogee mode 5's command reverses direction 61–75 times, mode 4's 5–9 times.
    - *Not covered:* more than one flight per case, wind and turbulence dispersion, IREC (no airbrake drag data, CTL-01), the MPC proxy's own model of the actuator, which has no delay (ACT-12), values from the team's servo (none identified yet).
    - *Open:* bench step and ramp tests of the flight servo to identify the four values (VAL-02 row `ACTUATOR`); ACT-08 (position sensor) now has a servo that can differ from Control's proxy; ACT-11 can disperse these settings.
- **ACT-07 (Medium): aerodynamic load, slowdown and stall.**
  - *What:* deployment happens near maximum dynamic pressure (≈25–30 kPa after the gate opens). Hinge moment ≈ q × flap area × chord × C_h(deflection, Mach). Use the servo torque-speed curve: speed ≈ no-load speed × (1 − load/stall torque), with stall when load exceeds stall torque. A servo that can't open early in coast gives a higher real apogee than simulated.
  - *Needs:* hinge-moment coefficients (CFD or wind tunnel) and the servo datasheet.
- **ACT-08 (Medium): position sensing and feedback.**
  - *What:* model a position sensor (potentiometer or encoder, with noise and resolution). Control uses the measured position, or compares it with its proxy and flags divergence as a fault.
  - *Benefit:* stall and failure detection; the MPC plans from the true starting position.
  - *Order (sensor additions survey 2026-12-09, section G):* today the truth actuator equals Control's proxy, so a position sensor adds nothing in simulation. It becomes meaningful after ACT-05 (separate truth settings) and ACT-06 (servo dynamics).
- **ACT-09 (Medium): failure injection and fail-safe.**
  - *Failures:* stuck at a level from time t; slow (rate scaled); runaway to full open; brownout or reset (position unknown, possibly back-driven closed by aero load); one of several flaps failing (asymmetric). The asymmetric case also needs an Enviroment pitch/yaw moment from airbrake forces, which is currently axial drag only.
  - *Fail-safe:* defined policy (retract or hold on invalid command, watchdog, loss of Navigation), replacing the `assert` with that behaviour plus a fault flag.
  - *Verify:* one closed-loop run per failure; apogee and recovery safety (e.g. brakes jammed open under parachute).
  - *Review summary (2026-12-13), proposed addition:* Document failure consequences, supporting evidence and unresolved risks in a failure modes and effects table (mode, cause, effect on apogee and safety, detection, fail-safe action, evidence, open risk), modelled on ECSS-Q-ST-30-02C but not followed in full (your decision; the review proposed an ECSS-style FMECA).
- **ACT-10 (Low): explicit deployment mapping.** Make level → servo angle → flap angle → Cd table explicit, so linkage nonlinearity, resolution and backlash enter where they physically occur.
- **ACT-11 (Medium): robustness Monte Carlo.** Disperse actuator rate ±30%, lag 0–100 ms, backlash 0–2%, stall threshold and failure timing, together with Sensors and Navigation dispersions. Report the apogee error distribution against a requirement still to be defined (e.g. |error| ≤ 25 m at 95%).
- **ACT-12 (Low): Control-side counterparts.** Plan from the measured position and include a known actuator delay in the MPC prediction; prevent the optimizer from planning moves the actuator can't make when saturated or stalled; monitor actuator health (commanded vs measured). Treat with the Control backlog (CTL-04, CTL-07).
- **ACT-13 (Low): mode 1 labelling.** Mode 1's instant jumps are correct for RocketPy comparison but non-physical. Restrict it to comparison runs, or route it through the physical actuator model when used as a candidate flight law.

---

## B6. Performance Analysis issues (subsystem approved; issues open)

`Performance Analysis` has no MATLAB Function blocks: five `Sum` blocks, three ZOHs (truth q/v/p), and a Mux/Demux that writes `AirbrakeControl` (12 columns: Control diagnostics 1–10, actuator position 11, Cd-active flag 12; consistent with `rocketMonteCarloMetrics.m:53` and the example scripts). The five error outputs feed top-level scopes only. The quantitative pipeline is external: `rocketMonteCarloMetrics.m` turns on scope logging (`MC_Attitude` etc.) through `SimulationInput` and computes its own metrics.

Evidence from `pa_check.m` (whole-model default run, 350 s, temporary logging only): 13 checks; outputs equal the stated subtractions exactly and truth/estimate samples share identical time vectors.

**Fix of PA-01, PA-02, PA-03 and PA-07 (2026-12-14, your request).** The block was rebuilt by a scripted edit; the flight is bit-identical. The paragraph above describes the block as reviewed on 2026-11-30.

- *Block now:* the three ZOHs and the five component-wise `Sum` blocks are gone. Every input was already on the 0.02 s grid of the fixed-step solver (ode5): the compiled sample time of all twelve inputs and of the three ZOHs was 0.02 s. Two MATLAB Function blocks replace them:
  - `Navigation Errors`: attitude, velocity and position errors.
  - `IMU Effective Error`: what the MEKF integrates before its bias correction, minus the true body rate and specific force (Enviroment outputs 2 and 3). The raw IMU outputs pass through `navCalibrationCorrect` with `NavCalibration`, as in `Navigation/State Estimation/Calibration Correction`. The gyro also loses the MEKF's g-sensitivity compensation `MEKF.gyro_gsens_matrix·(f − b̂a)` when `MEKF.gyro_gsens_compensation` is on (NAV-30), with the MEKF's accelerometer-bias estimate.
  - Two Discrete FIR filters take its 1 s trailing mean (`round(1/Sensor.Ts)` = 50 equal taps, per channel).
  - Four new inputs: Sensors 1–2 and Enviroment 2–3. The existing accelerometer-bias input also feeds the effective-error block. The airbrake log (`AirbrakeControl`) is unchanged.
- *Outputs, estimate minus truth, units in the names:*

  | Port | Name | Definition |
  |---|---|---|
  | 1 | `att_error_deg` | 2·vec(q⁻¹ ⊗ q̂), sign-aligned (scalar part ≥ 0), in degrees and body axes: the rotation from the true to the estimated body. It is minus the MEKF error state δθ (q = q̂ ⊗ δq(δθ)), whose covariance is `MekfCovariance(1:3,1:3)` |
  | 2 | `att_angle_deg` | the angle of that rotation, 2·atan2(‖vec‖, scalar), 0–180°, independent of the quaternion signs |
  | 3, 4 | `v_error_NED_mps`, `p_error_NED_m` | Navigation − truth in NED, the covariance frame |
  | 5, 6 | `bg_error_radps`, `ba_error_mps2` | bias estimate − 1 s mean of the effective IMU error |
  | 7, 8 | `bg_additive_error_radps`, `ba_additive_error_mps2` | bias estimate − the sensor model's additive bias (the former outputs 4 and 5, now a labelled diagnostic) |

  The five top-level error scopes are renamed after the outputs; the attitude and bias scopes take two inputs each. Each outport states its definition in its Description. No Simulink unit attributes were set: a unit mismatch would add warnings, which the Monte Carlo row counts.
- *Sign convention (PA-01):* estimate minus truth everywhere, attitude included. This is the opposite of the MEKF error-state sign and of the PA-03 proposal's 2·vec(q̂⁻¹ ⊗ q). The post-flight tool (`postFlightData`, PA-15) and the consistency code (`rocketMonteCarloMetrics`, the `rocketNavigationConsistency` help, PA-04) had used the MEKF sign for the attitude; they now use the block's. NEES and coverage are quadratic in the error and do not change. Using the MEKF sign instead would be a one-line change in each of the three places.
- *Model:* SHA-256 `ab972215eaa20a7fe22d8f5edb73b38982905490cdd8f9ff62473f7d6f41dc28`. Compared block by block with `HEAD` (`108c2abd…`): 26 charts (2 new), 691 blocks (661). Only `Performance Analysis` and the five renamed scopes differ, and no dialog parameter of a common block changed. The block IDs that `runRocketMonteCarlo` addresses (scopes 1006, 1007, 1015–1017; target constant 1649) are unchanged. The legacy replay `models/legacy/Navigation.slx` keeps its own copy of the old block (PA-14).
- *Bit-identity:* the nominal IREC flight, pad to ignition + 40 s, on the `HEAD` model and on the new one: all 16 To Workspace logs (`RocketPlantState`, `MekfCovariance`, `AirbrakeControl`, `FlightPhase`, …) differ by 0, with no warnings in either.
- *Check* `checkPerformanceAnalysis` (new, `tests/integration`): **14 PASS, 0 FAIL, 5 INFO**, about 30 s after the model build.
  - Block code extracted from the model: B1 sign flips of either quaternion change nothing (0); B2 rotations of 1, 30 and 179° are recovered to 3e-14°; B3 the MEKF injection q = q̂ ⊗ `deltaQuat(δθ)` gives exactly −(360/π)·vec(δq) (4e-15°) and −δθ to first order (2e-7 relative at 2e-3 rad); B4 NEU to NED; B5 the calibration correction and the g-sensitivity compensation; B6 the 1 s means.
  - One nominal IREC flight against independent computations from the logged truth, sensor and Navigation signals: S1 the angle equals the Monte Carlo metric 2·acos|q·q̂| to 4e-12°; S2 the vector to 2e-14°; S3 velocity and position to 0; S4 the bias errors to 1e-15; S5 the model is not modified.
- *Other checks run:*
  - `checkNavigationMonteCarlo` `stressed`, 10 runs: 18 PASS, R1 = 0. This ran on the first edit, before the g-sensitivity term; the second edit changed only the `IMU Effective Error` code, and the flight was again bit-identical.
  - After both edits: `checkPostFlightAnalysis` 13 PASS, 0 FAIL, 11 INFO.
  - `testRocketFlightMetrics` 4 of 4; `checkDocumentedPresets` 102 of 102 claims.
- *PA-02 numbers,* nominal IREC flight, `stressed`, no calibration (probe `probe_pa02.m`). Pad = ignition − 10 to − 1 s; coast = burnout to apogee.

  | Gyro [deg/h] | x | y | z |
  |---|---|---|---|
  | Pad mean: effective error | 1136.6 | −1116.7 | 923.4 |
  | Pad mean: additive bias | 1132.8 | −1133.5 | 949.5 |
  | Pad mean: estimate | 1128.1 | −1134.3 | 942.3 |
  | Pad: noise RMS of a 1 s mean | 31.4 | 34.4 | 26.3 |
  | Coast RMS: effective error, 1 s mean | 22688 | 2856 | 10117 |
  | Coast RMS: output 5 (estimate − effective) | 23660 | 1831 | 9312 |
  | Coast RMS: output 7 (estimate − additive) | 141.5 | 137.4 | 133.5 |

  | Accelerometer [m/s²] | x | y | z |
  |---|---|---|---|
  | Pad mean: effective / additive / estimate | 0.117 / 0.221 / 0.497 | −0.305 / −0.223 / −0.538 | 0.173 / 0.133 / 0.143 |
  | Coast mean: effective / additive / estimate | 0.258 / 0.217 / 0.494 | −0.182 / −0.217 / −0.539 | 0.113 / 0.132 / 0.148 |
  | Coast RMS: output 6 / output 8 | 0.241 / 0.277 | 0.359 / 0.322 | 0.040 / 0.016 |

  - *Gyro, pad:* the estimate is 8–19 deg/h from the effective error and 1–7 deg/h from the additive bias. The two references differ by less than the noise of a 1 s mean, so output 5 on the pad shows that noise (RMS 31/38/30 deg/h).
  - *Gyro, coast:* the effective error is almost all rate-dependent. A fit e = M·ω + c leaves 256–306 deg/h RMS. M holds scale-factor and cross-axis terms of 0.2–2.5 %; the sensor model has scale factor 1/−1/0.5 %, non-orthogonality 1 % and mounting rotation 0.67/−0.67/0.33°. They act on the roll rate about body z: 245 deg/s mean, 564 deg/s at most. With no scale-factor states (NAV-19), no bias state can follow this, so output 5 in the coast is the rate error the MEKF integrates, not a bias-estimation fault. The additive comparison (output 7, about 140 deg/h) hides it.
  - *Attitude angle on this flight:* 6.10° at ignition, 14.10° at most in the coast, 2.95° at apogee.
  - *Accelerometer, pad:* the horizontal estimates (x, y) are 0.38/0.23 m/s² from the effective error. The horizontal accelerometer bias cannot be separated from tilt on the pad, and with in-flight bias learning off the coast keeps those values. The effective error itself differs from the additive bias by 0.10/0.08 m/s²: cross-axis terms times gravity, which lies along the nose axis z.
  - *Accelerometer, coast:* a fit e = M·f + c leaves 0.008–0.009 m/s² RMS (scale-factor and cross-axis terms of 0.2–1.8 % on the 3.8 m/s² drag deceleration). On this flight the axes rank the same with either reference (y > x > z); the inversion reported on 2026-11-30 came from the defaults of that time. Along z the coast error is 0.040 m/s² RMS against the effective error and 0.016 against the additive bias.
- *Open:* PA-05 (phase windows), PA-06 (logged outputs; the scopes still do not log by default), PA-08 (IMU lever arm) and the legacy replay's copy (PA-14).

### PA-01 (Medium): inconsistent sign convention

- **Where:** `Performance Analysis/Subtract`, `Subtract1`, `Subtract2` (truth − estimate) vs `Subtract3`, `Subtract4` (estimate − truth); top-level wiring ports 1/2, 3/4, 5/6 vs 7/8, 9/10.
- **Evidence:** E1–E5, all differences exactly 0.
- **Proposed action:** one convention (e.g. estimate − truth everywhere), stated in output names and units.
- **Review summary (2026-12-13), proposed addition:** Use a consistent signed error convention across Simulink, MATLAB and recorded-data replay.
- **Status: fixed 2026-12-14 (your request).** Every output is estimate minus truth, attitude included (the rotation from the true to the estimated body, minus the MEKF error state). The post-flight tool and the Monte Carlo consistency code use the same attitude sign. Recorded-data replay keeps the old block until PA-14. See the fix block at the top of this section.

### PA-02 (Medium): bias errors use an incomplete reference

- **Where:** `Subtract3`/`Subtract4` with Sensors `gyro_bias`/`acc_bias` (constant bias plus random walk only).
- **Evidence:** at t = 50 s, `ba_error` = [0.047, 0.415, 1.002] m/s². Against the effective accelerometer error (measured − true specific force, 1 s mean), the estimate is off by [0.467, 0.134, 0.007] m/s², so the ranking across axes is inverted. Coast RMS: 1.09 (PA) vs 1.61 m/s² (effective).
- **Proposed action:** compare the bias estimate with the effective error (or with total error states once NAV-19 exists); keep the additive-bias plot only as a labelled diagnostic.
- **Review summary (2026-12-13), proposed addition:** Distinguish additive bias, effective measurement error and residual error after calibration.
- **Status: fixed 2026-12-14 (your request).** Outputs 5–6 compare the bias estimates with the 1 s trailing mean of the effective error the MEKF sees: after the calibration correction (the residual error after calibration, when a calibration is on) and, for the gyro, after its g-sensitivity compensation. Outputs 7–8 keep the additive-bias difference as a labelled diagnostic. The post-flight figure 4 uses the same reference, with a centred mean. Numbers and their reading are in the fix block.

### PA-03 (Medium): attitude error is not an angle

- **Where:** `Subtract` (q_truth − q_nav, component-wise).
- **Evidence:**
  - |q_error| / true error angle (rad) = 0.4999 (A3); maximum flight error angle 22.6° vs max |q_error| 0.197.
  - The components are not in body or NED axes.
  - A sign flip of either quaternion would show |q_error| ≈ 2 at zero error. It didn't occur in this run (min q·q = 0.98), but nothing prevents it.
  - The external Monte Carlo metric (`rocketMonteCarloMetrics.m:152-153`) uses the sign-invariant angle correctly.
- **Proposed action:** δθ = 2·vec(q_nav⁻¹ ⊗ q_true), sign-aligned, in degrees and body axes (the filter's error definition), plus its magnitude.
- **Review summary (2026-12-13), proposed addition:** Report a sign-invariant attitude angle. Keep the estimator's small-angle error vector separately for covariance analysis. (The reported metrics already use the sign-aligned angle, in `checkNavigationMonteCarlo` and `rocketMonteCarloMetrics`; only the PA subsystem's scopes use the component difference. Priority stays Medium, your decision; the review proposed High.)
- **Status: fixed 2026-12-14 (your request).** `att_error_deg` = 2·vec(q_true⁻¹ ⊗ q_nav), sign-aligned, in degrees and body axes. This is the proposal above with the sign reversed for PA-01, and equal to minus the MEKF error state. `att_angle_deg` is its exact angle, equal to the Monte Carlo metric's angle to 4e-12°. Both are unchanged by a sign flip of either quaternion.

### PA-04 (High): no consistency metrics

- **What:** the MEKF covariance is logged (`MekfCovariance`) but not used by PA or the Monte Carlo metrics. There are no ±σ bounds, NEES or NIS anywhere in the standard pipeline; the Navigation review had to compute them separately (`nav_fullsim.m`).
- **Proposed action:** NEES per block and phase, GNSS/baro NIS, and ±3σ bounds in the summary and the Monte Carlo row.
- **Review summary (2026-12-13), proposed addition:** Add empirical covariance coverage, residual distributions and autocorrelation to consistency reporting, including the velocity and position coverage by flight phase proposed for NAV-08. priority change Medium → High approved 2026-12-13 (decision 35).
- **Status: built 2026-12-14 (your request); analysis only, the model and the flights unchanged.**
  - *Metric* (`analysis/metrics/rocketNavigationConsistency.m`, new folder registered in `setupRocketGNC`): for attitude (body axes, 2·vec(q̂⁻¹⊗q), the MEKF error; reversed on 2026-12-14 to estimate minus truth for PA-01, NEES and coverage unchanged), velocity and position (NED), estimate minus truth, against `MekfCovariance` rows 1–9, per truth-phase window: `ANEES` = mean NEES/3 (1 when consistent) and `Coverage95` = fraction of samples with NEES ≤ χ²₃(0.95) = 7.815 (0.95 when consistent). Samples of one flight are correlated, so one flight is indicative; the spread over a campaign is the test (PA-09).
  - *Post-flight* (`postFlightData`, `summary.json`): `Consistency.Boost/Coast/Descent` (liftoff–burnout, burnout–apogee, apogee–landing) and `InnovationNisPerDof` (mean NIS per degree of freedom of the accepted GNSS, magnetometer and barometer updates after ignition). The ±3σ bounds and per-sample NEES were already in figures 3 and 5 (PA-15).
  - *Monte Carlo row* (`rocketMonteCarloMetrics`): `AttitudeNEESBoost` … `PositionCoverage95Coast`, 12 columns, from the `MekfCovariance` log when present (NaN otherwise). In the campaign statistics of `rocketMonteCarloAnalyze` since `4c8a5f0` (2026-12-14, PA-09): one value per flight and phase, so samples within a flight are not counted as independent runs.
  - *Nominal IREC flight* (`stressed`, no calibration, realism defaults, `checkPostFlightAnalysis` I9–I11):

    | | Attitude | Velocity | Position |
    |---|---|---|---|
    | Boost NEES/3 | 2.16 | 0.90 | 1.07 |
    | Boost 95 % coverage | 0.62 | 0.99 | 1.00 |
    | Coast NEES/3 | 1.79 | 0.24 | 1.78 |
    | Coast 95 % coverage | 0.76 | 1.00 | 0.87 |

    Mean NIS per dof after ignition: GNSS 0.029, magnetometer 0.033, barometer 0.18 (the conservative R seen in the PA-15 figures). The attitude is overconfident on this flight (the temperature finding of decision 34, NAV-07); velocity is pessimistic in the coast. Nothing was retuned.
  - *Monte Carlo trial* (3 IREC runs to ignition + 40 s, default dispersions): coast NEES/3 attitude 0.67 / 2.30 / 0.81, velocity 0.20 / 0.28 / 0.16, position 0.48 / 0.60 / 0.27; coast attitude coverage 1.00 / 0.58 / 0.99.
  - *Checks:* `testRocketFlightMetrics` (new unit test class, 4 of 4): Gaussian errors drawn with a known covariance give NEES/3 1 ± 0.05 and coverage 0.95 ± 0.01; errors twice the claimed σ give NEES/3 4. `checkPostFlightAnalysis` P9: the summary's coast attitude NEES/3 equals the mean of the per-sample NEES the figures plot (difference 4e-16); 13 PASS, 0 FAIL, 11 INFO.
  - *Open:* residual distributions and autocorrelation (the review's addition). ~~Campaign statistics of the new columns (PA-09).~~ Done in `4c8a5f0` (2026-12-14).

### PA-05 (Low): no phase windows

- **What:** PA outputs cover the whole run, including the pad and post-landing artifacts (ENV-17/NAV-16). The Monte Carlo metrics use ignition → first landing, with no per-phase breakdown.
- **Proposed action:** phase-segmented metrics (pad, boost, coast, drogue, main) from `RocketPlantState(14)`.
- **Review summary (2026-12-13), proposed addition:** Standardize phase windows and event definitions. Exclude post-landing samples from in-flight statistics.

### PA-06 (Low): outputs not logged

- **What:** the error outputs feed only scopes; any quantitative use requires enabling scope logging externally.
- **Proposed action:** named logged outputs with units, plus a summary function (like `summarizeRocketPlant`) that writes the metrics.
- **Review summary (2026-12-13), proposed addition:** Use one results structure with units, coordinate frames, reference points, timestamps and provenance.

### PA-07 (Low): cleanup

- **What:** ZOHs on truth are redundant (all at 0.02 s). The v/p errors are in NEU while the filter covariance is NED, so ±σ overlays need the Down sign flip. Units are not labelled (q unitless, bg rad/s, ba m/s²).
- **Status: fixed 2026-12-14 (your request).** The ZOHs are removed; the compiled sample time of every input was already 0.02 s. Velocity and position errors are in NED. Units are in the output names and descriptions.

### PA-08 (Low, suspected): position reference point

- **What:** truth `p_NEU` is the body origin O (dry CM); Navigation propagates the IMU's position. They coincide only while `IMUOffset = [0;0;0]` (SEN-12). With a real IMU station, `p_error`/`v_error` would include lever-arm terms.
- **Proposed action:** compare at the same point (truth transported to the IMU), or include the lever arm in Navigation.

---

## F. Final integration review (2026-11-30)

RocketPy 1.13.0 objects were built from the repository parameters (`rp_ref\rp_full_flights.py`, `rp_ref\rp_irec_wind.py`). Simulink runs use the unmodified model with temporary InitFcn overrides (`int_compare.m`, `int_wind.m`). Times are seconds since ignition. RocketPy parachute noise was disabled for determinism.

**IREC/Mandioca, standard atmosphere, no wind:**

| Quantity | RocketPy | Sim mode 1 (default) | Sim mode 0 |
|---|---|---|---|
| Rail exit time / speed | 0.8913 s / 24.4767 m/s | 0.8912 / 24.4714 | 0.8908 / 24.4714 |
| Altitude / speed at burnout (3.99 s) | 665.87 m / 304.280 m/s | 665.91 / 304.266 | 666.07 / 304.245 |
| Max speed | 312.011 m/s | 311.991 | 311.956 |
| Apogee / time | 3488.12 m / 26.3532 s | 3487.96 / 26.3525 | 3488.43 / 26.3539 |
| Max \|altitude diff\| on ascent | — | 0.153 m | 0.310 m |
| Max \|speed diff\| on ascent | — | 0.036 m/s | 0.187 m/s |
| Max nose-direction diff (burn / ascent) | — | 0.002° / 0.015° | 0.135° / 0.370° |
| Drogue trigger / main trigger | 26.36 / 173.3 s | 26.35 / 173.13 | 26.35 / 173.15 |
| Landing time | 222.16 s | 225.02 | 225.04 |
| Landing N, E | 657.2, −6.0 m | 662.2, −6.1 | 656.2, −6.5 |

Ascent agreement in mode 1 is at the level of integration tolerances. Descent differs by +2.86 s to landing and 5 m horizontally, consistent with the documented recovery-model differences (6-DOF additive canopies with 0.8 s / 2 s inflation vs RocketPy's 3-DOF parachute phase; ENV-12). *Since 2026-12-10 the main replaces the drogue, as in RocketPy; the plant then lands 1.37 s before RocketPy's parachute equations started from its own drogue state (ENV-12).*

**IREC with 8 m/s wind toward East:** see ENV-01 (mode 1 −0.03 m; mode 0 +24.7 m and 150 m drift difference).

**Calisto airbrake-example configuration** (1400 m, 0.5° cant, standard atmosphere):

| Case | RocketPy apogee / time | Simulink apogee / time | Difference |
|---|---|---|---|
| No brakes | 3305.48 m / 25.886 s | 3305.04 m / 25.880 s | −0.44 m |
| RocketPy airbrake law (Simulink mode 1 with Navigation feedback and IMU burnout inference) | 3000.42 m / 23.360 s | 2999.69 m / 23.360 s | −0.73 m |

First deployment occurs at 7.40 s in both. In this case Navigation feedback adds less than 1 m of apogee difference.

**Interfaces confirmed across the chain:**
- Enviroment → Sensors: specific force (+g on the pad), body rate relative to NED, static pressure at O, field in body axes; all at the same tick.
- Sensors → Navigation: noise scaling; GNSS geoid offset and LLA round trip (4e-10 m); fix flags honoured.
- Navigation → Control: NEU position with absolute MSL height; NEU velocity; one-sample delay.
- Control → Actuator → Enviroment: command → rate limit → physical Cd lookup.
- Performance Analysis: time-aligned. No algebraic loops and 0 warnings in all runs.
- **Loop latency:** sensors at t_k → Navigation at t_k → Control uses t_(k−1) and updates at 10 Hz → Actuator at t_k → plant step to t_(k+1). Worst case from measurement to commanded deployment ≈ 0.12 s, plus actuator slew.

**Review summary (2026-12-13), proposed addition, INT-01:** Supplement the completed RocketPy comparisons with applicable independent NASA NESC benchmark cases. (The review cites the NESC 6-DOF check cases, NTRS 20150001263, in its proposed section H; not checked.)

---

## G. Additional improvements by section (2026-11-30)

Requested after the integration review. These are not repeats of the items above.

### Enviroment

- **ENV-18 (Medium): wind scenario library.** IREC runs with zero wind. Add standard mean-wind and shear profiles (e.g. 0/5/10 m/s surface wind with a power-law profile) and archived soundings as named scenarios. The ENV-01 result shows wind is where models diverge.
  - *State (2026-12-09, main `b3ee421`).* The IREC and Calisto standard tables carry zero wind; the forecast source carries the forecast's wind. The only other wind is the Monte Carlo dispersion (`rocketMonteCarloSettings`: additive offset σ 2/2/0.25 m/s N/E/D, shear σ 0.4/0.4/0.05 m/s per km, extra gust RMS σ 0.6/0.6/0.1 m/s, normal draws truncated at 3σ), about 2.8 m/s at apogee on average. No named or deterministic wind case exists. Real-profile sources checked: RocketPy 1.13.0 reads University of Wyoming soundings (`wyoming_sounding`), ERA5 reanalysis files and forecasts (`environment.py:1198-1214`); the nearest radiosonde is Santa Teresa, NM ([EPZ, WMO 72364](https://www.weather.gov/epz/upperair), 1252 m, about 120 km south of the pad, 00Z and 12Z); the [Open-Meteo Historical Forecast API](https://open-meteo.com/en/docs/historical-forecast-api) archives forecasts with pressure levels from about 2021, in the format the existing forecast loader reads.
  - *Wind study (2026-12-09).* Nothing tracked changed; evidence in section E. Scratch harness `wind18.m`: the first 10 draws of the default Monte Carlo (seed 20261014, `stressed` sensors, no calibration) flown under five wind cases ADDED to each draw's own wind, so the cases are paired per draw: none; 5 and 10 m/s toward East (cross); 10 m/s toward South (head: the rail leans North); 10 m/s toward North (tail). Profile: 1/7 power law referenced to 10 m, held below 2 m and above 1000 m AGL (19 m/s at apogee for 10 m/s). Runs end 32 s after ignition (every apogee observed). Calisto uses `rocketpy-airbrakes` with the RocketPy airbrake table (`RocketCdLookupSource='scenario'`, as in the CTL-04 study). Changes below are paired means ± standard deviation over the 10 draws, against "none".

    | Vehicle, case | Apogee change [m] | Drift at apogee [m] | Max angle of attack [°] | MEKF attitude error at apogee [°] | Coast attitude RMS change [°] |
    |---|---|---|---|---|---|
    | IREC, none | 3514.0 (mean) | 567 | 8.3 | 3.3 | — |
    | IREC, cross 5 | −35 ± 17 | +121 | +3.0 | +0.2 ± 0.4 | +0.0 |
    | IREC, cross 10 | −136 ± 34 | +365 | +12.1 | −0.0 ± 1.4 | −0.0 |
    | IREC, head 10 | −243 ± 25 | +670 | +11.0 | −0.9 ± 2.0 | −0.6 |
    | IREC, tail 10 | −15 ± 29 | −315 | +13.0 | +4.0 ± 4.2 (worst run 19.4) | +1.7 |
    | Calisto airbrake off, none / cross 10 / head 10 | 3326.9 / −172 / −284 | — | — | — | — |

    The MEKF apogee altitude error does not depend on the wind: 1.76–1.89 m RMS for IREC in every case (the barometer sees ideal static pressure, SEN-06).
  - *Airbrake (Calisto, target 3000 m AGL), apogee minus target, mean ± standard deviation (RMS):*

    | Case | Mode 5 | Mode 4 | Unavoidable part (unbraked apogee below 3000 m) |
    |---|---|---|---|
    | none | +1.7 ± 3.0 (3.5) | +5.9 ± 10.4 (12.0) | 0 |
    | cross 5 | +0.2 ± 2.8 (2.8) | +0.8 ± 2.8 (2.9) | 0 |
    | cross 10 | −4.3 ± 6.0 (7.4) | −7.8 ± 8.0 (11.2) | 0 |
    | head 10 | −32.1 ± 38.9 (50.5) | −34.7 ± 38.0 (51.5) | −20.5 on average; 4 of 10 draws below the target unbraked (worst −136.8) |
    | tail 10 | −0.9 ± 1.8 (2.1) | −0.9 ± 2.2 (2.4) | 0 |

    Removing the unavoidable part, the laws over-brake in the 10 m/s headwind by −11.6 ± 11.2 m (mode 5) and −14.2 ± 12.6 m (mode 4), and by −4.3 and −7.8 m in the 10 m/s crosswind: the guidance treats ground speed as airspeed (CTL-10), and in a headwind the true airspeed, hence drag, is higher than predicted. Mode 5 with no added wind reproduces the CTL-04 result (+1.9 ± 2.9 m).
  - *Also found:* (1) with strong wind the `stressed`-sensor attitude estimate degrades: MEKF attitude error at apogee +4.0° (IREC, tail 10), +12.0 ± 15.3° (Calisto mode 5, tail 10) and +5.3° (Calisto, head 10); coast RMS +1.7 to +3.0°. The `calibrated` profile was not run; cause not investigated (NAV follow-up). (2) The Calisto `rocketpy-airbrakes` scenario with the default Cd source (`canario`, when `RocketCdLookupSource` is not set) cannot reach the target behind the Mach 0.8 gate: modes 4 and 5 both saturate and end at +270.9 ± 100.1 m (no added wind, same draws); the CTL-04 numbers hold only with `RocketCdLookupSource='scenario'`.
  - *Options (section D item 24):* (1) **named wind cases as a setting** (`RocketWindScenario`, default `none`, bit-identical): a `settings/windScenarioSettings.m` table of cases (10 m speed, direction relative to the launch heading, power-law exponent, boundary-layer top, optional veer and a discrete gust at a chosen event), added to the weather source's wind in `rocketPlantMain`, so the nominal flight, `runRocketMonteCarlo` (through its nominal snapshot) and a `WindScenario` option of `checkNavigationMonteCarlo` all use it; a profile check in `checkRocketWeather`; no model edit; (2) **archived real profiles**: tracked snapshots of real days at the site (Open-Meteo Historical Forecast pressure levels, or EPZ soundings through RocketPy), selectable as weather sources with provenance, once the launch dates are chosen; (3) **climatological dispersion**: the Monte Carlo draws whole archived profiles instead of today's illustrative offset and shear (an option; needs 2); (4) record only. Recommendation: (1) now; (2) when the team gives the launch window; (3) after (2).
  - *Forecast wind (2026-12-09, a question):* the existing forecast source (`RocketWeatherSource='forecast'`, Open-Meteo GFS, 10 m wind plus 19 pressure levels) already gives real wind profiles; on 2026-12-09 at 11:00 local it forecast 7.5 m/s from 346° at 10 m and 13–18 m/s from 10–28° between 0.7 and 3 km above the pad, close to the "head 10" case above. The live endpoint covers only the days around now, and the full request took more than the loader's 30 s timeout that day.
  - *Implemented (2026-12-09; your decision: option 2, frozen real days from forecasts).*
    - *Loader:* `rocketWeatherLoadForecast` takes `WeatherForecast.Endpoint`, `'forecast'` (default) or `'historical-forecast'` ([Open-Meteo Historical Forecast API](https://open-meteo.com/en/docs/historical-forecast-api): the same request and response, archive from about 2021; checked on 2024 and 2025 dates, 4.8 s for the full request); a live-forecast request keeps its old cache key, so caches saved before the option still match (checked offline). `WeatherForecast.TimeoutSeconds` 30 → 120 s. The variable list moved to `rocketWeatherForecastFields.m` and the URLs to `rocketWeatherForecastUrl.m`.
    - *Snapshots:* `saveRocketWeatherSnapshot.m` writes `settings/weather_snapshots/<name>.json` (request, fetch time, default time, attribution "Weather data by Open-Meteo.com", [CC BY 4.0](https://open-meteo.com/en/licence), and the provider's decoded response) only after checking that the file rebuilds exactly the live profile at its default time and at both ends of its window. `RocketWeatherSource='snapshot'` with `RocketWeatherSnapshot=<name>` flies it through `rocketWeatherLoadSnapshot.m` (no network; the snapshot's site must equal the launch site, `RocketWeatherSnapshot:SiteMismatch`); `RocketWeatherForecastDateTimeUTC` picks a time inside its hours. `rocketMonteCarloSettings` gains `WeatherSnapshot` and `WeatherDateTimeUTC` (default empty). README in the snapshot folder; root README rows.
    - *First set:* six days, 2024-06-17 to 2024-06-22, 14:00–23:00 UTC (08:00–17:00 MDT), at the IREC preset site: the week of the 2024 Spaceport America Cup ([June 17–22, 2024](https://prnewswire.com/news-releases/2024-spaceport-america-cup-set-for-june-17-22-2024-302168723.html)), from the historical-forecast endpoint, about 11 kB each. Afternoon winds are mostly from 140–210° (toward the North: the "tail" direction of the study), 0.8–9.3 m/s at 10 m, up to 12.8 m/s near 1.8 km AGL; 24–34 °C at 2 m at 12:00 MDT.
    - *Checks:* new `tests/checkRocketWeatherSnapshots.m`, 6 PASS, 0 FAIL (provenance and site of every file; profile valid over each window and up to 18.6 km AGL; ground wind equal to the 10 m wind turned into NED velocity, difference 0; `rocketPlantMain` selects the snapshot exactly as the loader builds it; a half-hour time interpolated, a time outside the window, a moved site and a missing name rejected; the Endpoint cache keys). `checkRocketWeatherForecast` 8 PASS, `checkRocketWeather` 11 PASS. `checkNavigationMonteCarlo` 36 PASS, 0 FAIL, R1 worst 1.26e-11 / 1.80e-11 (unchanged from `b3ee421`: the default weather source is untouched).
    - *Flights on the frozen days* (nominal, `stressed` sensors, one sensor-noise seed; 09:00, 12:00 and 15:00 MDT of each day, 18 flights per vehicle; scratch `snap18.m`), against the same nominal flight on the standard atmosphere:

      | | Standard atmosphere | Six June 2024 days |
      |---|---|---|
      | IREC apogee [m AGL] | 3488.5 | 3632.4–3700.3 (mean 3658.7) |
      | IREC MEKF apogee altitude error [m] | 2.70 | 2.69–3.10 |
      | IREC max angle of attack [°] | 10.2 | 3.9–20.3 |
      | Calisto mode 5 apogee minus target [m] | −0.7 | +5.8 ± 2.1 (+2.8 to +10.3; all 18 high) |

      The hot days (24–34 °C at 2 m against about 6 °C in the standard atmosphere at the pad) lift the IREC apogee by 144–212 m: the standard-atmosphere baseline understates a June apogee at this site by about 5 %. The airbrake overshoots by about 6 m on every real day while wind alone (study above) centred near zero; the cause (for example an onboard atmosphere or drag assumption) was not investigated. The vertical channel of the MEKF is unaffected while GNSS is healthy.
    - *Also found:* IREC left Spaceport America after 2024: the 2025 competition ran June 9–14 at Midland, Texas ([Liberty University, 2025](https://www.liberty.edu/news/2025/07/18/liberty-rocketry-successfully-launches-trinity-its-third-entry-at-international-engineering-competition-in-texas)). Days there need that site in the vehicle settings first (ENV-07).
    - *Not done:* options 1 (synthetic named cases) and 3 (climatological dispersion); more days or years; EPZ radiosondes.
  - *Review summary (2026-12-13), proposed addition:* Compare archived forecasts with NOAA radiosondes. Record station, observation time, forecast issue time and vertical datum. *Added (your decision):* the archive (IGRA 2.2) has a station at the 2027 site: USM00072265, Midland Regional Air Terminal, TX (31.94 N, 102.19 W, 874.9 m), records 1930–2026 (station list checked 2026-12-13).
- **ENV-19 (Low): nozzle pressure-thrust correction.** Static-fire thrust is measured at ground pressure; at altitude thrust rises by (p_ground − p)·A_exit. With A_exit = π·0.0325² m² and burnout near 670 m AGL this is ≈25 N (≈0.5% of mean thrust). RocketPy supports it through `reference_pressure`.
- **ENV-20 (Medium): distinct power-on drag.** IREC uses the same RASAero curve powered and coasting. The motor plume normally reduces base drag during the burn; RASAero can supply both.
- **ENV-21 (Medium): roll dynamics check.** With a 0.5° fin cant, the matched-state checks gave roll accelerations of ≈125 rad/s² at late-burn dynamic pressure (`derivative_comparison.csv`, τ = 3.5 s). Check the predicted roll rate against flight data and look for roll–pitch resonance.
- **ENV-22 (Medium): parachute opening loads.** Model opening shock (and canopy dynamics if structural sizing needs it); it also stresses the accelerometers (SEN-27).
  - *Review summary (2026-12-13), proposed addition:* Validate recovery behavior against independent records. The ledger reports 19.56 m/s in steady drogue descent. IREC DTEG §6.3.3 specifies 20–40 m/s at main deployment (checked: D&T-6.3.3, revision P1, a "shall"). Measure the rate at that event before drawing a compliance conclusion. Priority Low → Medium (your decision 2026-12-13).
- **ENV-23 (Low): rail friction and rail-button drag.** Currently omitted; small effect on rail-exit speed.

### Sensors

- **SEN-26 (Medium): pressure transients.** Ignition plume and ejection-charge pressure spikes in the avionics bay are known causes of false barometric apogee detection. Add them as scenarios.
- **SEN-27 (Low): shock saturation and recovery.** Accelerometer clipping and recovery under parachute opening shocks and landing impact.
- **SEN-28 (Low): sensor fusion across ranges.** Model a low-g / high-g accelerometer pair (BMI088 accelerometer plus ADXL375) with range switching (relates to SEN-14).
  - *Survey (2026-12-09):* not needed for the ascent: the BMI088 covers the 17.6 g boost peak with 25 % margin (SEN-14). Useful for the shocks of SEN-27, or if a bigger motor flies.
- **SEN-29 (Low): clock drift.** MCU and sensor clock drift (ppm) and timestamp quantization, in addition to the jitter in SEN-24.
- **SEN-30 (Medium): second (or third) barometer.** Added 2026-12-09 (survey below).
  - *What:* the apogee flag must be detectable with one or more barometers (decision 20), and its 2-of-3 vote before it ever triggers a deployment needs three barometers; the model has one (`Sensors` output 3). Two barometers give a disagreement check only.
  - *Limit:* barometers in the same bay share the port, the cavity lag and the pressure transients (SEN-06, SEN-19, SEN-26), so they protect against a sensor failure, not a port effect. Separate ports at different stations would also expose the port error, since their difference grows with ΔCp·q.
  - *Where:* a second `Sensors/Barometer` chain with its own seeds and systematic errors; a Navigation choice between averaging, sequential updates or voting; the apogee-flag paths of NAV-34 step 3.
- **SEN-31 (Low): second IMU.** Added 2026-12-09 (survey below). Redundancy and fault detection (a disagreement check between two units). Averaging two IMUs lowers the white noise by √2, but not the biases unless they are independent. Low value for the airbrake mission.
- **SEN-32 (Low): air-data probe.** Added 2026-12-09 (survey below).
  - *What:* a pitot (total minus static pressure) would measure airspeed, which the guidance now replaces with ground speed (CTL-10: a 10 m/s headwind makes Calisto over-brake by 11.6 ± 11.2 m in mode 5).
  - *Size (estimates, ISA at about 2 km above sea level near burnout):* dynamic pressure about 49 kPa at Mach 0.94; a pitot reads total minus static, about 61 kPa there, so the transducer range and the compressible (subsonic) pitot equation matter.
  - *Cost:* a nose probe on a transonic rocket is hard to fly. A wind profile uploaded before launch (ENV-18, decision 24) removes the same error without hardware, so this stays Low.

#### Sensor additions survey (2026-12-09)

Your question: which other sensors could be added? A desk survey from this ledger and the datasheets already cited in `sensorSettings.m`; nothing was simulated and no gain was measured.

- *Fitted today:* BMI088 gyroscope (±2000 °/s) and accelerometer (±24 g), LIS3MDL magnetometer and MS5611 barometer at 50 Hz; MAX-M10S GNSS at 10 Hz, position only.
- *GNSS output format (question of the same day: would latitude and longitude be more realistic?).* The receiver already outputs [latitude °; longitude °; ellipsoid height m], rounded to UBX units (1e-7°, 1 mm), with the EGM96 geoid separation at the pad added to the MSL truth altitude (`gnssDatumSettings.m`). Its errors are generated in local NED metres before the conversion, which fits the horizontal CEP specification. Navigation removes the geoid and converts back with `gnssLlaToNed` (`checkNavigation` C4, `checkSensors` G10); the filter stays in local NED. The remaining GNSS realism gaps are SEN-05 (the 4 g limit is off in the nominal scenario), SEN-23 and ENV-09.
- *Ranking, by the error addressed for this airbrake mission (the priority column also weighs cost and alternatives):*

  | # | Addition | Item | What it would fix | Cost and caveats |
  |---|---|---|---|---|
  | 1 | GNSS velocity | NAV-20 | Direct velocity in the coast, which the apogee prediction depends on; faster accelerometer bias and scale learning | No new hardware: the MAX-M10S outputs velocity. With the 4 g limit enforced the fix is invalid only 0.7–4.2 s after ignition (SEN-05), so the coast is covered. Needs the same age correction as the position update; the 0.05 m/s figure is static (SEN-23) |
  | 2 | Airbrake position sensor | ACT-08 | Control plans from the measured flap position; stall and stuck-servo detection (air load near 25–30 kPa of dynamic pressure, ACT-07) | Cheap hardware; adds nothing in simulation until the truth actuator can differ from Control's proxy (ACT-05, ACT-06) |
  | 3 | Air-data probe (pitot) | SEN-32 | Airspeed for the guidance (CTL-10) | Hard to fly; wind upload (ENV-18) is the hardware-free alternative |
  | 4 | Second barometer | SEN-30 | Redundancy for the apogee flag; the 2-of-3 vote of decision 20 needs three | Low hardware cost; shares the port effects unless ported separately |
  | 5 | High-g accelerometer | SEN-28 | Parachute and landing shocks (SEN-27) | Not needed for the ascent |
  | 6 | Second IMU | SEN-31 | Redundancy; √2 less white noise | Low value for the airbrake mission |

- *Considered, not recommended:* an outside air temperature probe (aerodynamic heating and lag make it unreliable, and the barometer scale state `s` already learns the day's pressure profile against GNSS, NAV-33); a sun sensor or camera for attitude (it would answer the magnetometer-interference risk of NAV-24, but it is research-level work for this vehicle, and the airbrake depends mainly on the vertical channel).
- *Decision:* section D item 25.

### Navigation

- **NAV-24 (Medium): fault detection and recovery.** The innovation gate is currently disabled (`NISLimit = inf`). Add gated updates with recovery for barometer spikes (SEN-26), magnetometer interference, GNSS outages and the boost, plus filter reset or reinitialization logic.
  - *State (2026-12-01, from the block code):* GNSS: NIS gate present but `Sensor.GPS.Navigation.NISLimit = inf` (`sensorSettings.m:579`). Magnetometer: no gate at all. Barometer: gate at `MEKF.baro_scale_nis_limit` = 25, applied only while `MEKF.baro_scale_enabled`. No reset or reinitialization logic.
  - *Status (2026-12-02): gates added* (your decision, option 1 of the study in section B3). Magnetometer: NIS gate 16.27 on the vector update and a field-magnitude check (±10 %, both modes), no timeout. GNSS: `NISLimit` 16.27. Barometer unchanged (25 while the scale state is on, the default). No reset logic: no lockout occurred in the study. Open: slowly varying magnetometer interference (absorbed as attitude error, undetected), skipping the magnetometer during known events (servo, pyro) once the T11 bench survey shows which matter, sensor dropout and validity flags (SEN-10).
  - *Review summary (2026-12-13), proposed addition:* Report attempted, accepted and rejected measurements. Identify innovation statistics calculated only on accepted samples. *What exists (noted at your decision):* the GNSS, magnetometer and barometer update logs carry an accepted flag; `checkNavigationMonteCarlo` counts the rejections in flight (`gnssRejected`, `magRejected`, `baroRejected`, check G1) and computes its GNSS and barometer NIS on accepted samples only. The per-flight report of the counts is missing.
- **NAV-25 (Medium): phase-scheduled noise.** Different process and measurement noise for pad, boost, coast and descent: e.g. a larger Q in the boost, a larger barometer R near Mach 1, and reduced magnetometer trust during the burn.
  - *State (2026-12-01):* only the thrust-scaled accelerometer noise of NAV-22 depends on the flight condition; the barometer and magnetometer R are constant.
- **NAV-26 (Medium): target numerics.** The MEKF runs in double in Simulink; on an ESP32 it may run in float32. Its covariance spans about 1e-12 to 1e2 (minimum eigenvalue 1.7e-7 in the run). Assess float32 behaviour, or use a square-root/UD form.
  - *Review summary (2026-12-13), proposed addition:* Compare reference and target precision, numerical conditioning and target-processor results from identical recordings (INT-06).
- **NAV-27 (Low): observability by phase.** Compute the observability Gramian per phase to justify which states are estimated or frozen (biases, scale factor, barometric scale).
  - *Status: built 2026-12-11 (your decision 33: option 1).* Offline tool `runNavObservability` and check `checkNavigationObservability`; method, results and checks in the NAV-27 block of section B3.
  - *Review summary (2026-12-13), proposed addition:* Use the existing observability analysis to justify any new estimator states before introducing additional complexity.
- **NAV-28 (Low): true sensor rates.** Process the magnetometer, barometer and GNSS at their own rates with out-of-sequence handling, instead of everything at 50 Hz.
- **NAV-29 (Low): post-flight smoother.** A forward–backward (Rauch–Tung–Striebel) smoother for flight-data reconstruction.

### Control

- **CTL-10 (Medium): wind and air data.** The guidance uses ground speed as airspeed (zero-wind assumption in `Cd Selection` and the prediction). Add a wind estimate (GNSS + barometer + attitude), or at least quantify the error in the wind scenarios (ENV-18).
  - *Sensor option (2026-12-09):* an air-data probe (SEN-32) would measure airspeed directly; a wind profile uploaded before launch (ENV-18, decision 24) needs no hardware.
- **CTL-11 (Medium): in-flight drag calibration.** Estimate a drag scale factor online from the measured deceleration, to remove model bias (nominal dry mass, Cd table) before committing to deployment.
- **CTL-12 (Medium): safety interlocks.** Inhibit deployment near Mach 1 (flutter) and above a dynamic-pressure limit; retract before drogue ejection; retract when Navigation is invalid.
- **CTL-13 (Low): use the estimate's uncertainty.** Feed the Navigation covariance into guidance aggressiveness (e.g. a margin on the predicted apogee).
- **CTL-14 (Low): code-generation equivalence.** Check that generated float32 code matches MATLAB for all modes (beyond CTL-07 timing).
- **CTL-15 (closed 2026-12-15, your decision 41): active attitude control.** Full study, numbers and references in `docs/theory/attitude-control-study.md`.
  - *Rules.* IREC DTEG 2026 V1.1 §7 and EuRoC DTEG v05 §5: pitch/roll stability augmentation (or braking) only, no guidance to a target, naturally stable with the surfaces inert, neutral on abort, power loss or (IREC) attitude beyond launch elevation ± 30°, dormant through boost (IREC 10k: until max Q, burnout or 2000 m AGL; EuRoC: 1500 m AGL, roll de-spin included). TVC on the solid motor is excluded in practice. On the nominal IREC flight the window is 3.26 s (max Q) to 23.6 s (30° cut).
  - *Dynamics (nominal IREC flight, e7df3f9).* Roll τ 0.05–0.5 s; full-fin roll effectiveness 42 → 0.67 N·m/° across the window (q̄ 46 → 0.8 kPa); pitch fn 3.55 → 0.43 Hz with ζ ≈ 0.07; static margin 2.5–2.8 cal. The 50 Hz model rate would be too slow for a roll loop. *Caveat (2026-12-16):* the study's Mα column is high (54 % at 2.0 s, about 23 % near burnout), and the pitch fn and the damper's c = 0.14 m³ inherit it; conclusions unchanged; see CTL-17 (side finding) and `docs/theory/tvc-design.md` section 4.
  - *Phase 0, passive cant (paired 3 × 60 runs).* Cant 0° against 0.5°: attitude error at apogee +5.0° [2.6, 7.3], mostly tilt; cant 1.0°: +4.6° [3.2, 6.0] and every run crosses p = ωn while q̄ ≥ 2 kPa. Apogee within ±2 m. The spin acts as rotation modulation of the transverse gyro errors (hypothesis consistent with the data, error terms not isolated). A roll damper to zero would hurt Navigation; any roll control should regulate to a target spin.
  - *Phase 2 bound, ideal pitch/yaw rate damper (paired 3 × 60 runs, ζ added 0 / 0.3 / 0.7, burnout to the 30° cut, no authority limit).* Dispersion sd ratios 0.94–1.00; mean apogee +3.5 / +6.8 m and distance at apogee −14 / −29 m, from resisting the gravity turn rather than from damping; coast AoA RMS +0.9° / +2.7° (13 of 60 runs above 45° at ζ 0.7; a washout filter would be needed); equivalent full-fin deflection P90 6° / 22°; Navigation −0.2° / −0.4°.
  - *Vertical hold bound (2026-12-15, after closure, study section 11; paired 60 runs, ideal hold on truth attitude, burnout to the 30° cut).*
    - Hold towards vertical:
      - horizontal distance at apogee 598 → 107 m, −491 m [−535, −447];
      - North/East sd ratio 0.26 / 0.19;
      - apogee +13.6 m [11.3, 15.8];
      - max AoA +1.3° while q̄ ≥ 1 kPa;
      - equivalent all-moving-fin deflection max 2.6° (P95 4.1°);
      - Navigation error at apogee +1.65° [1.10, 2.20].
    - Hold of the rail direction: −231 m, apogee +22 m, Navigation −0.58°.
    - Open: the Navigation tilt error (first-order estimate: about 50 m of drift per degree) and the IREC §7.1.2/§7.2.2 reading. Your decision 43: kept closed, no build.
  - *Thrust vector control survey (2026-12-15, your request "Search for TVC applications").* A web search only; summaries were read, not the full texts. Nothing changed.
    - *Methods in use:*
      - gimbaled engine or flexible-seal movable nozzle (large liquid and solid boosters; NASA's 1970 solid-booster TVC study shortlisted movable nozzles and liquid injection, NTRS 19700027043);
      - jet vanes (refractory graphite or W–Mo; give roll control with one motor, at the cost of thrust loss and erosion; AIM-9X);
      - jet tabs, jetavators (Polaris) and liquid injection (older missile solutions).
    - *Student and hobby work:*
      - University of Calgary 2024 capstone: servo-driven graphite jet vanes, validated on a test stand.
      - Chalmers bachelor's thesis 2026: jet vanes for vertical landing, in simulation; limited authority, because the vanes deflect only part of the exhaust.
      - IST Lisbon (RED team) thesis: TVC attitude control for a future solid-motor sounding rocket; *Aerotecnica Missili & Spazio*, 2023.
      - CTU Prague bachelor's thesis 2023: TVC model rocket.
      - arXiv 2509.00061 (2025): 3D-printed servo gimbal, ±5°, model rockets.
      - BPS.space: Scout F propulsive landing on a solid motor (2022); Signal R2 kit (holds the rocket upright during the burn, locks the mount at burnout; sales to US citizens and residents only).
    - *Fit to this vehicle.* Every example acts during the burn. On a solid motor, thrust exists only in boost (burnout 3.99 s, IREC preset), and IREC §7.4 (neutral until burnout, max Q or 2000 m) and EuRoC §5.4 (1500 m) keep any control system dormant then. No clause allowing TVC was found. At IREC, active control in practice means airbrakes. TVC remains excluded for competition flights (the *Rules* bullet above); it could only be a separate test-stand or demonstrator project. Continued as CTL-17 (TVC design basis, decision 44).
  - *Not done (options left open):* robustness of the passive spin to as-built cant and misalignment; a roll-spin regulator as a technology demonstrator; a washout pitch damper for loads; a lock-in coupling model (ENV-21).
- **CTL-16 (Low, open EuRoC option since 2026-12-15, your decision 42): guided parafoil recovery.** Study only, on your request; nothing built ("Don't need to implement it yet"). Full study, numbers and references in `docs/theory/parafoil-recovery-study.md`.
  - *Rules.*
    - IREC DTEG 2026 V1.1 §6.1.7 and 2027 rev. P1 D&T-6.1.7: no portion of the rocket or payload may be guided during recovery, GPS input included. D&T-9.1.3: no gliders in deployable payloads. Unguided parafoils are allowed.
    - EuRoC SRD issue 1.0 (7 Mar 2025, replaces DTEG v05): guided recovery, precision landing and guided deployable loads allowed (RQT-0650). Drogue at apogee with 23–46 m/s (RQT-0360). Main at ≤ 450 m AGL with < 9 m/s (RQT-0370, 0380). Deployable payloads may use a single 8–9 m/s system from apogee, case-by-case (§9.2). Landing zones are set in the Logistics & Launch Operations Guide.
    - The IREC preset's drogue (19.6 m/s; 20.8 m/s at 1000 m AGL on the real-wind days) is below the EuRoC range.
    - Swivels (IREC §6.6, EuRoC RQT-0400) let the body and its IMU turn under the canopy, so guidance needs a canopy heading.
  - *Real-wind baseline.* 60 whole flights at `1178aa8`: six Spaceport America snapshots × 10 hours (ENV-18), one Monte Carlo draw each, 0 failed.
    - Apogee 3636 m median, 499 m from the pad horizontally.
    - 1319 m from the pad at 450 m AGL on the drogue.
    - Round-main landing 1611 m from the pad (P10 1029, P90 2209, max 2469 m), against the calm-air PA-09 campaign's σ 363 × 226 m around a point 682 m north.
    - Mean wind at the ground 5.6 m/s median, P90 9.8 m/s.
  - *Reach* (straight glide, L/D 3, 6 m² for 25.2 kg, 10.9 m/s horizontal and 3.6 m/s sink at 1.04 kg/m³, density-dependent drift, 45 m lost while opening).
    - Pad reachable in 9 / 22 / 45 / 55 of 60 hours from 450 / 800 / 1500 / 3000 m AGL.
    - From 450 m with a EuRoC-legal faster drogue: 9 / 14 / 20 of 60 at 23 / 30 / 46 m/s.
    - A designated zone at the same-day predicted landing point (leave-one-out median of that day's round-main landings) is reachable from 450 m in 51 of 60 hours (median margin 657 m). The round main lands a median 390 m from it (P90 859 m).
  - *Landing accuracy* (scratch 4-DOF kinematic parafoil from the plant's drogue state, the plant's wind with its Dryden field; canopy, actuator and navigation errors dispersed; 720 descents).
    - With more than 100 m of reach to spare, the T-approach style (energy management, upwind final) lands a median 25–44 m from the target, P90 about 105 m. Homing alone: 63 m from 1500 m.
    - Out of reach from 450 m (51 of 60 hours), the parafoil still lands about 0.75 km closer to the pad than the round main.
    - Literature for comparison: DLR ALEX about 50 m (Jann 2006); Sener HALER 1σ 46 m along the wind (EuroGNC 2026).
  - *Data needed before a build:* the canopy (area, glide ratio, turn-rate gain, line travel), the EuRoC landing zones (Logistics & Launch Operations Guide), Ponte de Sor wind snapshots, the competition's drogue (23–46 m/s), and drop tests.
  - *Open sub-decisions (decision 42, items 2–4):* the concept (vehicle main to a designated zone, or a deployable payload back to the pad), the guidance, and the model fidelity.

- **CTL-17 (Low, design only since 2026-12-15, decision 44 open): thrust vector control project (non-competition).** Design basis on your request ("begin a TVC project design, write down the model, controller and assumptions before implementing ... report the best way"). Nothing built. Full text: `docs/theory/tvc-design.md`.
  - *Method.*
    - One nominal IREC flight in plain MATLAB (`rocketPlantStep`; revision 0cdefd3, whose plant files are unchanged since e7df3f9; preset weather; no Monte Carlo draws). Finite-difference derivatives about the instantaneous CM.
    - A linear pitch-plane model with a second-order servo, delays and Padé(2).
    - Three flights to apogee at different launch elevations.
    - All in fresh `matlab -batch` sessions.
  - *Authority.*
    - Motor: 4882 N peak, 2667 N mean, 10.6 kN·s, burnout 3.99 s. Rail exit at 0.9 s, 25.6 m/s.
    - T·l per degree: 59 (rail exit) → 90 (2 s) → 44 (3 s) → 22 (max Q, 3.26 s) → 7 N·m (3.9 s).
    - All-moving fins at 0.9 / 1.5 / 2 / 3 s: 1.0 → 16 → 54 → 168 N·m per degree, about the moving CM. The two cross at about 2.2 s.
    - Gimbal to hold against a 5 m/s crosswind: 0.1–0.5° up to 2 s, 2.1° at 3 s, 4.2° at max Q, 12.7° at 3.9 s.
  - *Drift proxy.*
    - Launch elevation 85 / 87.5 / 90°: burnout tilt North 6.00 / 3.03 / 0.07° and East 0.63 / 0.62 / 0.62°; distance at apogee 575 / 289 / 29 m (North 574 / 287 / −2 m, East 29 m); apogee 3494 / 3518 / 3526 m.
    - North drift is 97 m per degree of North burnout tilt. The 5° rail tilt accounts for about 576 m of North drift.
    - The 29 m East, from a 0.6° East tilt picked up in the burn, adds under 1 m to the total.
    - A rail-direction hold during the burn can remove only what the tilt grows in boost: about 100 m North and 29 m East.
  - *Linear check of the recommended law.*
    - Law: cascaded attitude-P / rate-PI, inverted by b̂ = T̂·l̂/Î. Gains Kq 2π·1.5, Kθ 2π·0.4, Ki/Kq 2π·0.15 rad/s.
    - Servo 10 Hz, ζ 0.7, 10 ms dead time; 200 Hz loop.
    - Up to 1.5 s: crossover 1.6–1.9 Hz, gain margin ≥ 11.6 dB, phase margin ≥ 50°.
    - Stable at every point and for effectiveness errors from × 0.7 to × 1.5. From 2 s the aerodynamic stiffness dominates (lowest closed-loop ζ 0.2).
    - With a 5 Hz, 20 ms servo, the same gains go unstable from 3.26 s.
  - *Whole-motor gimbal at full scale.* Assumed 4 kg case plus the remaining propellant: 11.4 kg at rail exit, 4.3 kg at max Q. Includes the steady CM-shift term m_n·l_n·a_x.
    - Pivot at the nozzle end: effectiveness −19 % at rail exit; a right-half-plane zero at 6.1 → 8.7 → 5.5 Hz (rail exit, 2 s, max Q); unstable from 3.6 s.
    - Pivot at the motor CG: T·l halves; a tail-wags-dog notch at 6.5 → 10.2 → 6.8 Hz; stable throughout (gain margin ≥ 7.6 dB).
    - Servo torque at ±1°, 5 Hz: 16 → 6 N·m with the CG pivot; 72 N·m with the nozzle-end pivot, plus an 11–14 N·m per degree steady hinge load.
  - *Side finding.* Here Mα at 3.9 s is −5538 N·m/rad, equal to CNα (10.75 /rad) × q̄ × S × 2.78 cal × d (the review confirmed it within 0.1 % at four times). The attitude study's section 3 table is high by different amounts: 54 % at 2.0 s (same q̄), about 23 % at burnout. Its derived pitch frequencies and the damper constant c = 0.14 m³ inherit the error. Its conclusions do not change. The table is kept as measured; a caveat was added below it and in CTL-15 (2026-12-16).
  - *Recommendation (for decision 44).*
    - P1 simulation: a plant gimbal option, bit-identical when off; the cascaded law first, then INDI.
    - Then P3, a bench; then P4, a subscale demonstrator. Not P2, full scale.
    - First step: an ideal-TVC bound (Step 0, a paired 60-run Monte Carlo).
  - *Independent review (2026-12-15).* Four corrections applied to the note before recording:
    - the attitude-feedback sign (ω_c = −Kθ·e) and the INDI sign mapping;
    - the whole-motor numbers recomputed with the burning motor;
    - the steady CM-shift term added;
    - the 200 Hz loop made to reach the plant (5 ms frame, servo states inside the plant step).

    The margin tables were unaffected.

### Actuator

- **ACT-14 (Low): power and thermal.** Servo current draw, battery voltage sag affecting speed and torque, and duty-cycle thermal limits.
- **ACT-15 (Low): structural limits.** Flap flutter and vibration, and the asymmetry tolerance (links to ACT-07 and ACT-09).
- **ACT-16 (Low): calibration and homing.** Zero/end-point calibration at power-up and the effect of a position offset.

### Performance Analysis

- **PA-09 (High): Monte Carlo statistics.** Distributions and percentiles of apogee error, landing dispersion ellipses and Navigation errors, with confidence intervals and a run-count adequacy check.
  - *Review summary (2026-12-13), proposed addition:* Separate natural variability from uncertainty in model assumptions. Justify run counts and confidence levels. For randomized Sobol studies, estimate uncertainty across independent scrambles and suppress single-scramble independent-sample confidence limits. *Added (your decision):* `rocketMonteCarloAnalyze` still writes Student-t limits (`MeanCI95`) for Sobol runs, with only a warning text; at 10 runs the `calibrated` coast attitude RMS has a standard error of about 0.7° (per run 0.9–7.5°), so comparisons between profiles need paired runs that share every draw (INT-09). Priority Medium → High (your decision 2026-12-13).
  - *Measured 2026-12-13 (INT-09 baseline rewrite):* with new draws of the same distributions the 10-run mean of the `calibrated` coast attitude RMS moved from 2.92° to 6.54° (median 2.00° → 3.13°): three runs in ten draw a gyro scale-factor error above 0.7 % from the temperature model and reach 13–20°, the others stay below 4.7°. The distribution is heavy-tailed, so a 10-run mean is a regression reference, not an estimate; percentiles and a run count sized to the tail belong here.
  - *Status (2026-12-14): mostly built in `4c8a5f0`; landing ellipses built; tail run count sized and its rule in the guide (decision 40), a tail-precision report future work; separating natural variability from model-assumption uncertainty open (needs VAL-03).*
    - *Statistics* (`analysis/montecarlo/private/rocketMetricStatistics.m`, called by `rocketMonteCarloAnalyze`): for each metric, `N` usable values and `Missing` (failed, ineligible and unobserved runs are never counted as zero); mean with a two-sided Student t 95 % interval; sample and empirical variance; percentiles P2.5 to P97.5; 95 % intervals for P05, median and P95 from order statistics (sign-test inversion; an end that the run count cannot bound is NaN). Events: `KnownFraction` with Wilson 95 % intervals over the known outcomes, plus the lowest and highest fractions if every missing outcome were false or true.
    - *Run-count adequacy:* the same statistics on run prefixes of 1, 2, 4, … runs and the whole campaign (`analysis-convergence.csv`); `MeanPrecision` sets a requested half-width per metric, and `PrecisionStatus` reports `met`, `insufficient`, `unavailable` or `unspecified`. The guide states that this is not a stopping rule and does not certify compliance (PA-10). Measured 2026-12-14 on synthetic tables: the P05 and P95 intervals get both ends only from 72 runs (0.95ⁿ ≤ 0.025); with 10 runs P05 has only an upper end and P95 only a lower end, while the median has both ends from 6 runs.
    - *Metrics covered:* apogee and apogee error, apogee time, speed, Mach, body rate, actuator, Navigation position and attitude errors, the peak Navigation height error, MPC solver figures, landing time and range, the PA-16 apogee report (Navigation peak and its time, detection time and latency, logger apogee and logger minus apogee) and the 12 PA-04 consistency columns (one value per flight and phase).
    - *Sobol (the review's addition):* a single scramble now reports no mean interval (`singleScrambleHasNoIndependentIntervals`), replacing the Student t limits with a warning noted above. `rocketMonteCarloCompare(folders,"sobol")` forms a replicate t interval over independent scrambles of equal power-of-two size and rejects duplicate or partly repeated seed designs; it does not extend to pooled Sobol percentiles or event frequencies.
    - *Paired runs:* `rocketMonteCarloCompare(folders,"paired")` matches runs by unique run ID, checks the seed and the saved samples (unmatched draws are an error; intentional changes are named, for example `"NavCalibrationSeed"`), and reports B minus A per pair. This gives the profile comparison the paired form noted above (INT-09).
    - *Open:* ~~landing dispersion ellipses~~ (built 2026-12-14, next block); ~~a run count chosen for the tail metrics (the 10-run Navigation baselines cannot bound P95 from above)~~ (sized 2026-12-14, block "Tail run count" below; decision 40); future work (decision 40, option 2): a tail-precision report in `rocketMonteCarloAnalyze`, with the PA-10 thresholds; separating natural variability from uncertainty in the model assumptions, which needs the measured distributions of VAL-03.
    - *Checked 2026-12-14 at `41458d8`:* `testRocketMonteCarloConfidence` 19 of 19 (ranks and convergence, events with missing outcomes, empty and single-run tables, pairing by ID, Sobol replicates, the PA-04/PA-16 columns, exports). The runner was not flown for this entry. Guide: `docs/procedures/monte-carlo.md`, "Confidence and convergence".
  - *Landing dispersion ellipses: built 2026-12-14 (your request); analysis only, the model and the flights unchanged.*
    - *Method* (`analysis/montecarlo/private/rocketLandingEllipses.m`, called by `rocketMonteCarloAnalyze`): the observed landings with finite coordinates (censored, failed and unlanded runs counted in `Missing`); mean, sample covariance (N − 1), its eigenvectors as axes, semi-axes k·√λ for k in `LandingEllipseSigma` (new campaign option, default `[1 2 3]`, analysis only and ignored when replicate designs are compared). This is RocketPy's `calculate_confidence_ellipse` (1.13.0, `rocketpy/tools.py`: `np.cov`, n_std 1, 2, 3). Reported per level: centre, semi-axes, major-axis azimuth from North toward East (0–180°, NaN for equal axes), area, `GaussianProbability` = 1 − exp(−k²/2) (39.3 / 86.5 / 98.9 %), and the landings inside (NaN for collinear landings). The landings define the ellipse, so the count inside checks the Gaussian shape and is not a coverage estimate.
    - *Prediction ellipse* (pseudorandom campaigns, N ≥ 3): the axes scaled so that a new landing falls inside with probability `GaussianProbability` when landings are normal, allowing for the estimated mean and covariance: squared radius 2(N+1)(N−1)/(N(N−2))·F(2, N−2; p), with the F(2, m) quantile in closed form, (m/2)(exp(k²/m) − 1) (bivariate prediction ellipse as in the SAS/INSIGHT documentation, "Prediction ellipses"). Scale at 10 runs 1.15 / 1.27 / 1.51 for 1σ / 2σ / 3σ; at 32 runs 1.04 / 1.07 / 1.11. Checked by simulation (20 000 Gaussian campaigns per N, scratch `coverage_pa09.m`): the prediction ellipse held the new landing at the stated probability for N = 3 to 100 (for example 3σ: 0.9893, 0.9885, 0.9881, 0.9885, 0.9896 for N = 3, 5, 10, 30, 100), whereas the k-σ ellipse alone held it less often: 3σ 0.518 at N = 3, 0.925 at 10, 0.974 at 30 (exact 0.9247 and 0.9747). A single Sobol scramble reports no prediction ellipse.
    - *Outputs:* `analysis.LandingDispersion` (`Summary`: N, missing, mean, standard deviations, correlation, covariance, σ along the axes, azimuth, singular flag; `Ellipses`: one row per level), `analysis-landing-ellipses.csv`, `analysis.json` (always an array of levels). The landing panel of `monte-carlo-navigation-flight` draws the landings, launch point, mean, the k-σ ellipses (legend with the probability and the count inside) and the largest prediction ellipse dashed.
    - *32-run IREC campaign* (`runRocketMonteCarlo(32)`, default options: seed 20261014, pseudorandom, noise seeds randomized, 350 s after ignition, `irec` / `irec-baseline` / `irec-nominal` Cd, `rocketpy-airbrakes` weather; code at `b6ef4ef` plus this change, simulation code unchanged; 17.7 s per run): all 32 completed and landed (mean apogee 3480.6 m AGL, mean landing time 237.6 s). Mean landing 682.4 m North, 79.3 m East of the launch point; σ 363.1 m along azimuth 176.3° and 225.7 m across (σ North 362.7 m, σ East 226.4 m, correlation −0.06).

      | Level | Semi-major × semi-minor (m) | Gaussian | Inside | Prediction semi-major × semi-minor (m) |
      |---|---|---|---|---|
      | 1σ | 363 × 226 | 39.3 % | 12 / 32 | 378 × 235 |
      | 2σ | 726 × 451 | 86.5 % | 26 / 32 | 775 × 482 |
      | 3σ | 1089 × 677 | 98.9 % | 31 / 32 | 1215 × 755 |

      These figures follow from the illustrative uncertainty scales of `rocketUncertaintyDatabase` (VAL-03); they are not a range-safety footprint.
    - *Checks:* `testRocketMonteCarloConfidence` 23 of 23 (four new tests: exact geometry from four points on rotated axes, the large-run limit, options and edge cases including Sobol, collinear, equal-axis, one and no landing, and k up to 12, export and plot); `checkcode` clean on the three changed MATLAB files; `checkDocumentedPresets` 104 of 104 (new claim: the guide's `LandingEllipseSigma` default `[1 2 3]` against `rocketMonteCarloSettings`). An independent code review (subagent) found no correctness bug; its four minor findings (prediction scale infinite for k ≥ 9 through 1 − (1 − p), a one-level JSON object instead of an array, an azimuth for equal axes, one rounded figure in the guide) were fixed and are covered by the tests. Guide: `docs/procedures/monte-carlo.md`, "Landing dispersion ellipses".
  - *Tail run count: sized 2026-12-14 (your request); the rule written into the Monte Carlo guide (decision 40, option 1); code, campaigns and baselines unchanged.*
    - *Question:* how many runs the P05 and P95 intervals of `rocketMetricStatistics` need to exist, to stop resting on the most extreme runs, and to reach a useful width for each metric.
    - *Distribution-free counts* (binomial ranks, the same equal-tail sign-test inversion as `rocketMetricStatistics`): both ends of the 95 % interval need 36 runs for P10/P90, 72 for P05/P95, 146 for P2.5/P97.5 and 368 for P01/P99. The upper end of the P95 interval is the largest run up to 109 runs; it moves below the largest from 110, below the second largest from 142 and below the third from 173. For a one-sided requirement check (PA-10, once thresholds exist) the k-th largest run bounds P95 from above with 95 % confidence from 59 runs (none above the bound), 93 (one) and 124 (two), with 90 % confidence from 45, 77 and 105; P99 at 95 % from 299 and 473; 99.73 % at 90 % from 852, 1440, 1970 and 2473 (Wilks 1941; reproduces Table 1 of Hanson and Beard 2010, section H).
    - *Data:* (a) full flights: the two 100-run IREC campaigns saved in `results/monte-carlo` on 2026-12-14, `irec-100-thermal-off-20261214-134228` (temperature model off, as now by default) and `irec-100-20261214-123023` (on), otherwise default options (seed 20261014, pseudorandom, 350 s). Runs 1–32 of the temperature-off campaign equal the 32-run campaign of the landing-ellipse block (`b6ef4ef`) in all 50 numeric columns (difference 0), so it stands for the current defaults. The default campaign flies the `stressed` sensor profile (its Navigation height error equals the `stressed` check's to 5·10⁻¹³ m). (b) Navigation: `checkNavigationMonteCarlo` with `Runs` 100 at `a225bac` (fresh MATLAB, ignition + 30 s, both profiles): 34 PASS, 0 FAIL, 40 INFO (R1 not compared, the baselines are 10 runs); runs 1–10 of each profile equal the stored baselines (difference 0); 468 s and 519 s per profile including the model build.
    - *Widths:* for each metric the 100 values define a smoothed quantile function (Harrell–Davis estimator on a 0.001 grid, not extended beyond the observed extremes); 4000 synthetic campaigns per run count draw from it and get the P95 interval with the ranks above; the table gives the median half-width and the run count at which it falls to 25 % and 10 % of P95 − P50. Below 173 runs the upper end is one of the three largest runs, so those widths are lower bounds wherever the true tail is heavier than 100 runs show; the 10 % counts above 2000 are extrapolated. Check against the realized 100-run intervals: their half-widths sit near the 90th percentile of the predicted spread (apogee 46 m, predicted median 39 m and 90th percentile 48 m; landing range 162 m: 139 and 170 m; flight attitude RMS 0.99°: 0.96 and 1.14°). Normal reference: 0.57σ at 72 runs, 0.61σ at 100 (the upper end is then the largest run), 0.38σ at 150, 0.26σ at 300, 0.14σ at 1000, that is 4.5σ/√N at 300 runs and 4.3σ/√N from 500 to 2000 (4.1σ/√N in the limit), about 2.2 times the mean's 1.96σ/√N, so P95 needs about 5 times the runs of the mean for the same half-width.

      | Metric | P95 − P50 | P95 half-width at 100 / 300 / 1000 runs | Runs for ±25 % / ±10 % |
      |---|---|---|---|
      | Apogee AGL (full flight) | 152 m | 39 / 23 / 13 m | 120 / 730 |
      | Landing range | 541 m | 139 / 71 / 37 m | 120 / 475 |
      | Landing time | 21.6 s | 8.4 / 4.1 / 2.1 s | 196 / 930 |
      | Attitude RMS over the flight | 2.71° | 0.96 / 0.61 / 0.35° | 241 / 1790 |
      | Largest attitude error in flight | 13.3° | 7.4 / 3.4 / 1.6° | 312 / 1400 |
      | Navigation peak height error | 4.44 m | 1.5 / 0.81 / 0.43 m | 145 / 950 |
      | Apogee detection latency | 0.085 s | 0.019 / 0.011 / 0.006 s | 72 / 510 |
      | Logger minus apogee | 76 m | 21.5 / 11.7 / 6.2 m | 120 / 680 |
      | Coast attitude NEES/3 (full flight) | 2.93 | 1.30 / 0.77 / 0.41 | 326 / 2030 |
      | `calibrated` coast attitude RMS | 0.74° | 0.19 / 0.089 / 0.041° | 120 / 390 |
      | `calibrated` attitude at apogee | 1.45° | 0.60 / 0.31 / 0.16° | 238 / 1240 |
      | `calibrated` coast velocity RMS | 0.245 m/s | 0.100 / 0.053 / 0.027 m/s | 240 / 1230 |
      | `calibrated` coast position RMS | 2.71 m | 0.75 / 0.43 / 0.22 m | 120 / 700 |
      | `calibrated` coast attitude NEES/3 | 0.126 | 0.072 / 0.039 / 0.020 | 413 / 2520 |
      | `stressed` coast attitude RMS | 7.07° | 3.6 / 1.65 / 0.83° | 277 / 1360 |
      | `stressed` attitude at apogee | 4.88° | 2.9 / 1.56 / 0.82° | 459 / 2960 |
      | `stressed` coast velocity RMS | 0.76 m/s | 0.51 / 0.29 / 0.15 m/s | 648 / ≈ 4100 |
      | `stressed` coast velocity NEES/3 | 0.40 | 0.28 / 0.15 / 0.079 | 629 / ≈ 4400 |
      | Normal distribution (reference) | 1.65σ | 0.61 / 0.26 / 0.14σ | 133 / 700 |

    - *Findings:* (1) with the temperature model off (decision 38) the `calibrated` coast attitude RMS is no longer heavy-tailed: mean 1.21°, σ 0.36°, P95 1.91°, largest 2.18° in 100 runs (skewness 0.55), against the 10-run temperature-on mean of 6.54° with runs at 13–20° (2026-12-13 block above). (2) The heavy tails now are the `stressed` profile (coast attitude RMS P95 12.3°, largest 18.5°, skewness 1.35; coast velocity RMS skewness 1.53, kurtosis 6.9) and the largest attitude error over the flight (skewness 1.27). (3) No single count fits every metric: about 120–150 runs resolve P95 to ±25 % for apogee, landing range, Navigation height error and the `calibrated` coast attitude; 300 runs do it for every metric above except the largest attitude error over the flight (312), the coast NEES (326–629) and the `stressed` attitude at apogee (459) and coast velocity RMS (648). (4) The 10-run regression baselines bound P95 only from below (ranks 8 and none); they compare means of fixed draws and are not tail estimates. (5) Cost: a full flight takes about 14 s (median of the 32-run campaign; 17.7 s per run with the build and analysis), so 300 runs take 70–90 min; a Navigation check run to ignition + 30 s takes about 5 s, so 300 runs per profile take about 25 min.
    - *Decision 40 (2026-12-14, your decision): option 1.* `docs/procedures/monte-carlo.md`, "Run count for tail statistics": the 10-run baselines are regression checks; P05 and P95 get both ends from 72 runs and the P95 upper end moves inward from 110; runs needed ≈ N × (current half-width / target half-width)² from about 150 runs (P95 half-width = half of `P95CI95Upper − P95CI95Lower` in `analysis-metrics.csv`; checked against the synthetic campaigns above for every metric of the table, extrapolating to 500, 1000 and 2000 runs: the predicted half-width is 0.80 to 1.29 times the simulated one from 150 runs (median 0.99; worst the `calibrated` attitude at burnout, 150 → 2000) and 0.91 to 1.24 from 300 runs, before the sampling noise of a single campaign's interval; for the apogee P95 at 1000 runs 11.6 m from 150 runs and 12.7 m from 300 against 12.9 m); the measured counts of the table; the one-sided plans for threshold checks (59 / 93 / 124 runs for P95, 299 / 473 for P99); the run times. Future work (option 2): a tail-precision report in `rocketMonteCarloAnalyze` (`PercentilePrecision` like `MeanPrecision`, its status, a flag while the P95 upper end is the largest run, a runs-needed estimate), best built when PA-10 gives the metrics thresholds.
- **PA-10 (High): requirements traceability.** Map each metric to a requirement and produce automatic pass/fail once requirements exist.
  - *Review summary (2026-12-13), proposed addition:* Link each requirement to its source, configuration, metric, threshold, verification method and result. Flag unapproved thresholds and include applicable IREC requirements. priority change Medium → High approved 2026-12-13 (decision 35).
- **PA-11 (Medium): golden regression baselines.** Store per-configuration metrics (IREC, Calisto) with tolerances and compare on every change; this would have caught ENV-02 and the stale `checkRocketAirbrakeSimulation`.
  - *Review summary (2026-12-13), proposed addition:* Record hashes and versions for the model, settings, dependencies, datasets and code used to generate each baseline.
- **PA-12 (Medium): separate Navigation-induced from control-law error.** An analysis-only truth-feedback ("oracle") run, to split apogee error into Navigation-induced and control-law parts.
- **PA-13 (Low): control-effort metrics.** Total deployment travel, time saturated, actuator duty.
- **PA-14 (Low): flight-data comparison.** Apply the same metrics to replayed flight data (`Navigation.slx` with `flight_data_corrected.csv`).
  - *Review summary (2026-12-13), proposed addition:* Run independent experimental replay through the same analysis pipeline and identify quantities without reference measurements.
- **PA-15 (Medium): post-flight analysis plots.** Added 2026-12-11 at your request.
  - *What:* one function that takes one flight, simulated or replayed (PA-14), and writes a fixed, numbered set of figures, so every flight and every model change is looked at through the same plots. Monte Carlo figures stay with PA-09.
  - *State (2026-12-11, main `733f95a`):* the existing plots are scattered and cover few quantities. None uses the MEKF covariance, the innovation logs or the Flight Phase log, none marks the flight events, and all use simulation time rather than time since ignition.

    | Where | What it plots |
    |---|---|
    | `summarizeRocketPlant.m` | One 3×2 figure: height (plant and Navigation), ground speed, thrust, canopy CdS, inertial acceleration, position error norm |
    | `runRocketAirbrakeExample.m`, `tests/checkRocketAirbrakeSimulation.m` | Height, airbrake level, upward velocity |
    | `rocketMonteCarloAnalyze.m`, `runRocketMonteCarlo.m` | Monte Carlo distributions only (PA-09) |
    | `plotTrajectory.m` | 3-D track, estimate and truth, from the base-workspace `out`; axes labelled "East(t)" etc., no units |
    | `repair_flight_data.m` | Repair diagnostics of the recorded flight data |
    | `Performance Analysis` block | Error outputs feed scopes only (PA-06) |

  - *Proposed figures* (time since ignition; vertical lines at rail exit, burnout, apogee, drogue, main and landing; truth and estimate overlaid where both exist):

    | # | Figure | Panels | Depends on |
    |---|---|---|---|
    | 1 | Trajectory | Height AGL (truth, Navigation, barometer, GNSS); ground track North–East with the landing point; 3-D view | — |
    | 2 | Flight condition | Speed, vertical velocity, Mach, dynamic pressure, acceleration; angle of attack and Euler angles from truth (wind from `WeatherTruth`) | — |
    | 3 | Navigation errors | Attitude error angle in body axes, velocity and position error in NED, each with ±3σ from `MekfCovariance` | PA-01, PA-03, PA-07 conventions |
    | 4 | Bias and scale states | Gyro and accelerometer bias estimates against the effective sensor error; barometer scale `s` | PA-02 reference |
    | 5 | Consistency | NEES by block; GNSS, barometer and magnetometer NIS with the gate limits and rejected updates marked; skipped GNSS epochs | PA-04, NAV-24 |
    | 6 | Sensors | IMU outputs against the ±24 g and ±2000 °/s ranges; barometer and magnetometer outputs; sensor temperature (SEN-21) | New sensor logs (PA-06) |
    | 7 | Airbrake | Commanded and actuator level, predicted apogee against the target, guidance diagnostics, control effort; apogee error split once PA-12 exists | PA-13, PA-12 |
    | 8 | Flight phase | `FlightPhase` and the six `FlightPhaseFlags` against the truth events, with the detection latency of each | — |
    | 9 | Recovery | Descent rate under drogue and main against the terminal velocity; landing point | ENV-12 |

  - *Inputs:* the logs the model already writes (`RocketPlantState`, `RocketPlantDebug`, `WeatherTruth`, `MekfCovariance`, `gnss_updates`, `gnss_skipped_epochs`, `BaroScaleDiagnostics`, `mag_updates`, `FlightPhase`, `FlightPhaseFlags`, `AirbrakeControl`, `AirbrakeGuidanceDiagnostics`, `sensor_temperature`) plus the estimate scopes. Raw IMU, barometer and magnetometer outputs are not logged today (figure 6). On flight data only the onboard panels remain; the truth reference becomes the post-flight smoother (NAV-29) or GNSS.
  - *Output:* PNG and vector PDF per figure, one folder per flight, next to the JSON summary `summarizeRocketPlant` writes. A panel whose log is missing says so on the panel instead of failing, as `summarizeRocketPlant` already does for Navigation.
  - *Verify:* run on the nominal IREC flight and on a replayed flight; every figure is written with non-empty axes; flight results are unchanged (plotting only).
  - *Linked:* PA-01 to PA-07, PA-09, PA-12, PA-13, PA-14, NAV-24, NAV-29, ENV-12, SEN-21.
  - *Review summary (2026-12-13), proposed addition:* Produce a standard post-flight report with event markers, uncertainty bounds, rejection counts, missing data, timing and requirement outcomes.
  - *Built (2026-12-13, your request; after a scratch demonstration on 2026-12-11).* Analysis only: the model, the settings and the flight code are unchanged.
    - `scripts/analysis/runPostFlightAnalysis.m`: flies one flight from the pad to landing (`Vehicle` `'irec'` default, or `'calisto-airbrakes'`: Calisto, RocketPy airbrake scenario, Canario table, law mode 5; `Profile`, `Calibration`, `FlightSeconds` 320) and writes the figures to `results/post-flight/<vehicle>-<UTC time>` (ignored by git).
    - `analysis/postflight/postFlightSimulate.m`: adds signal logging for the run only (Enviroment 1–7, Sensors 1–8, Navigation 1–6, Control 1–2, Actuator 1) through a `Simulink.SimulationInput`; this covers the raw sensor outputs that figure 6 needed.
    - `analysis/postflight/postFlightData.m`: events since ignition, errors as estimate − truth with the attitude error 2·vec(q_nav⁻¹ ⊗ q_true) in body axes and velocity/position in NED (the conventions proposed in PA-01, PA-03, PA-07, applied here only; the `Performance Analysis` block is unchanged). *2026-12-14:* the block now uses the same conventions. Here the attitude vector is reversed to 2·vec(q_true⁻¹ ⊗ q_nav), estimate relative to truth (PA-01). The effective sensor error includes the calibration correction and the MEKF's g-sensitivity compensation (PA-02), ±σ and NEES per block from `MekfCovariance`, the effective sensor error (measured − true, 1 s mean, PA-02), and `summary.json`.
    - `analysis/postflight/postFlightFigures.m`: the nine proposed figures plus 3b (error magnitudes over the whole flight, log scale); PNG, one PDF; a figure or panel whose log is missing says so. Not drawn yet: Euler angles (nose elevation and angle of attack instead), skipped GNSS epochs, guidance diagnostics beyond `AirbrakeControl`, the PA-12 apogee split.
    - `tests/integration/checkPostFlightAnalysis.m` (about 7 min; 408 s for the run): P1 files written, P2 every log group present, P3 events ordered and apogee event = height peak (8.5 ms, one step), P4 the added logging leaves `RocketPlantState` bit-identical (first 30 s), P5 |attitude error| = 2 sin(θ/2) of the DCM difference (7e-14) and Down error = −(Navigation − truth height) from the independent plant state (5e-13), P6 all figures written with every optional log missing, P7 model file and dirty flag unchanged. **9 PASS, 0 FAIL, 7 INFO.**
    - Nominal IREC flight, `stressed`, realism defaults of decision 34 (INFO rows): apogee 3498.3 m AGL at T+26.40 s; rail exit 25.4 m/s; 312 m/s, Mach 0.94; Navigation at apogee 2.95° / 0.52 m/s / 3.51 m; phase latencies BOOST +0.14 s, COAST −0.33 s (the thrust tail is below the coast threshold), DESCENT +0.59 s; drogue 20.3 m/s (analytic 21.0), main 8.34 m/s (8.29); landing T+225.7 s, 515 m from the pad; no GNSS or magnetometer update rejected.
    - What the figures showed in the 2026-12-11 demonstrations: the attitude 3σ about body z grows from about 7° on the pad to about 40° in flight while the real error stays near 2° (IREC); GNSS and magnetometer NIS average about 0.05–0.1 against 3 degrees of freedom (conservative R); on the Calisto airbrake flight (realism defaults on) the brake was fully open from T+5.3 s to apogee and the apogee was still 256 m above the 3000 m target, and the attitude error reached about 40° in the coast with velocity NEES/3 near 70 at T+10 s (the temperature finding of decision 34).
    - Open: flight-data replay (PA-14; truth panels need the NAV-29 smoother or GNSS), Monte Carlo figures stay with PA-09.
- **PA-16 (High): apogee reporting (added 2026-12-13, review summary).**
  - *What (review summary):* report physical apogee, estimated peak, detection time and the official logger reading separately. Define the altitude datum and timestamp for each, then check a replay where the events differ.
  - *Why it matters (added, your decision):* IREC 2027 scores the official COTS barometric logger (R&R-3.6.2; §6.6: 350 × [1 − |target − actual| / (0.3 × target)], 0.38 points per metre at 3048 m). An altimeter that converts pressure with the standard atmosphere relative to the pad (an assumption, to be checked on the unit flown) under-reads true height on a warm day. Hydrostatic integration with a constant offset from the standard atmosphere, pad at 870 m MSL:

    | Day above standard | Logger reading at a true 3048 m AGL | Points lost of 350 |
    |---|---|---|
    | +10 K | 2943.8 m | 40 |
    | +15 K | 2894.3 m | 59 |
    | +20 K | 2846.5 m | 77 |

    *Corrected 2026-12-14:* the first version of this table (2946 / 2897 / 2850 m, 39 / 58 / 76 points) was 2–3.5 m high. The values above are the closed form of a constant-lapse atmosphere, p ∝ T^(g/(RL)), converted with the standard atmosphere, and agree with a numerical hydrostatic integration to 0.05 m (`testRocketFlightMetrics`).

    So the airbrake target should be defined in the logger's measure (CTL-04).
  - *Linked:* CTL-04, NAV-33 (barometer scale), NAV-34 (apogee flag, decision 20), PA-10.
  - *Status: built 2026-12-14 (your request); analysis only, the model and the flights unchanged.*
    - *Report* (`analysis/metrics/rocketApogeeReport.m`), heights above the pad, each with its datum: **physical** = peak true height (truth); **estimated** = peak Navigation height (MSL estimate minus the onboard pad altitude) and its value at the physical apogee; **detection** = first onboard Flight Phase DESCENT sample, its latency after the physical apogee and the Navigation height then; **logger** = an ideal COTS barometric altimeter: standard-atmosphere pressure altitude of the true static pressure at the vehicle (WeatherTruth column 5) minus that of the mean pad pressure over the 10 s before ignition − 1 s; no port error, lag or filtering. The conversion is the assumption stated above, to be checked on the unit flown.
    - *Where:* `summary.json` of the post-flight tool (`Apogee`, with a `Datum` text per measure) and six Monte Carlo columns (`NavigationPeakAGL`, `NavigationPeakTimeS`, `ApogeeDetectionTimeS`, `ApogeeDetectionLatencyS`, `LoggerApogeeAGL`, `LoggerMinusApogeeM`; times absolute, as the other event columns; NaN until apogee is observed).
    - *Nominal IREC flight* (`checkPostFlightAnalysis` I8): physical 3498.3 m at T+26.4 s; Navigation peak 3500.9 m; Navigation height at the detection 3499.3 m, 0.6 s after apogee; logger 3494.3 m (−4.0 m: the default weather is the standard atmosphere within 0.05 K, and the ISA conversion works in geopotential height).
    - *Monte Carlo trial* (3 IREC runs to ignition + 40 s): detection latency 0.46 / 0.54 / 0.54 s; Navigation peak −1.2 / +4.1 / +0.5 m from the physical apogee; logger +38.3 / +38.2 / +48.0 m. The three weather draws were 2.8, 3.1 and 3.8 K colder than standard (with their lapse-rate and humidity draws), and on a cold day the ISA logger reads high by about 10 m per kelvin, the mirror of the table above.
    - *Checks:* `testRocketFlightMetrics` (4 of 4): the logger on a synthetic warm-day flight equals the closed form at 0, +10, +15 and +20 K within 0.05 m; the four measures stay apart on a flight with a biased, late Navigation height and a late detection; absent inputs give NaN. `checkPostFlightAnalysis` P8a–P8c: all four reported and the physical apogee equals the height peak; detection after the apogee (0.6 s); the logger peaks at the physical apogee (0 s).
    - *Open:* a replay where the events differ on recorded data (PA-14); the logger's own lag, port error and filtering; scoring and the airbrake target in the logger's measure (CTL-04, PA-10).

### Integration and model level

- **INT-02 (Medium): onboard recovery triggers.** Drogue and main deployment are decided from truth (apogee and height events inside `Rocket_step`). Real avionics trigger from the barometer or Navigation. Move the decision into an onboard recovery-logic block fed by Sensors/Navigation, with the plant only applying the canopy.
  - *Review summary (2026-12-13), proposed addition:* Assess recovery-system evidence against applicable IREC requirements. Document the limits of simulation results based on truth-triggered events. *Added (your decision):* the 2027 DTEG (revision P1) requires a COTS flight computer in at least one redundant recovery system (D&T-6.10.1) that fires the primary or the redundant energetics (D&T-6.10.3), so an onboard SRAD apogee trigger can be one of the two at most (decision 20, NAV-34).
- **INT-03 (Medium): step-size convergence.** Halve `Rocket.MaxStep` and the fundamental step and confirm apogee, rail exit and Navigation metrics change by less than an agreed tolerance. *Rail exit (2026-12-10, ENV-10):* the exit is now found inside its substep; at 2 ms it matches a 0.5 ms run within 0.005 ms and 0.0001 m/s.
  - *Review summary (2026-12-13), proposed addition:* Refine the integration step while holding physical inputs and sampling clocks fixed. Compare key outputs and event times against agreed numerical tolerances. Priority stays Medium (your decision 2026-12-13; the review proposed High); the half-step comparison is to be run as its own task.
- **INT-04 (Medium): interfaces.** Bus objects and a data dictionary with units and frames on every subsystem boundary; subsystem references with test harnesses, which make per-subsystem checks easier.
  - *Review summary (2026-12-13), proposed addition:* Use typed interfaces, a configuration dictionary and independent component harnesses. (The review also proposed NASA GLASS, Trick and ECSS-E-ST-40-07 as models; not adopted, your decision.)
- **INT-05 (Medium): continuous integration.** Run the tracked checks plus the golden RocketPy comparisons (references stored with hashes) on every commit.
  - *Review summary (2026-12-13), proposed addition:* Run static checks, unit tests and deterministic regressions routinely. Schedule larger campaigns separately and archive their evidence.
- **INT-07 (Medium): stale Monte Carlo golden value (found 2026-11-30).**
  - *What:* `tests/checkRocketMonteCarlo.m:52` asserts the zero-uncertainty Calisto nominal apogee equals 3504.80886738915 m within 1e-5 m.
  - *Evidence:* clean worktrees of `0eef666` (before the fix phase) and `4b06fe2` (Sensors batch A) both give 3504.80888609 m, so the check already failed by 1.9e-5 m and batch A changed nothing. With Sensors batch B the value is 3509.2996326895 m (+4.49 m): the Calisto airbrake loop runs on Navigation estimates, which now see the BMI088 sensors.
  - *Also:* in a fresh MATLAB the check needs `rocketPlantMain.m` run first (it calls `rocketMotorPrepare` from `functions/aux_Motor`, which it does not add to the path).
  - *Proposed action:* preferred: make the check fly the plain nominal model itself and require the zero-uncertainty Monte Carlo run to match it (tests the wrapper's equivalence without a hard-coded number; about 40 s more). Alternative: update the golden value to the batch B result with a looser tolerance (e.g. 1 mm). Keep a separate provenance-tracked regression baseline for unintended model changes (PA-11, INT-05).
  - *Status:* deferred 2026-11-30 at your request; the check still fails at line 52. The later stages of the check were verified separately with a scratch copy that only reports the golden value: two dispersed campaigns (apogees 3471.7 and 3685.4 m), the pre-apogee censoring case and a full recovery flight (landing range 710.2 m), all with zero warnings or failures; the nominal value 3509.2996326895 m reproduces exactly.
  - *Measured 2026-12-11:* the zero-uncertainty apogee is 3250.68 m with the decision-34 effects off (the values before) and 3255.85 m with them on, so the golden value has been stale by about 254 m since an earlier change (not identified here); the check still fails at line 52.
  - *Review summary (2026-12-13), proposed addition:* Preserve the nominal test failure evidence. It expected 3,504.81 m and the saved Calisto run reached 3,255.85 m. Investigate the historical change separately from the turbulence-seed finding (proposed INT-08, decision 36) before replacing the regression value.
- **INT-06 (Medium): processor-in-the-loop.** Navigation + Control on the ESP32 with recorded sensor streams, for float32 and timing verification.
  - *Review summary (2026-12-13), proposed addition:* Compare identical recorded inputs across model-, software-, processor- and hardware-in-the-loop tests. Record numerical differences and timing.
- **INT-08 (Medium): the zero-uncertainty run renews the turbulence seed (added 2026-12-13, review summary).**
  - *What:* `analysis/montecarlo/rocketMonteCarloSample.m` draws a new Dryden seed whenever `Weather.TurbulenceW20 > 0` (light turbulence, on by default since decision 34), even when every uncertainty is zero, so the zero-uncertainty run of `checkRocketMonteCarlo` is not the nominal flight.
  - *Evidence:* the saved Calisto manifest (`results/monte-carlo-check-v1/20261211_100222_372/nominal`) records turbulence seed 66,229,865; the nominal flight uses seed 1 (`weatherSettings.m`). Turbulence alone moves that flight's apogee from 3250.68 to 3255.85 m (section A, "Realism defaults switched on").
  - *Proposed action (review summary):* compare the input snapshots and require identical turbulence fields before checking wrapper equivalence; track the stale expected altitude under INT-07.
  - *Proposed fix (your decision 2026-12-13):* renew the turbulence seed only when `RandomizeNoiseSeeds` is on, like the sensor noise seeds (the check sets it false).
  - *Priority:* Medium (your decision; the review proposed High): it breaks only the zero-uncertainty equivalence check, which already fails under INT-07.
  - *Status: fixed 2026-12-13* (together with INT-09). `rocketMonteCarloSample` draws a turbulence seed (from its own substream, INT-09) only when `RandomizeNoiseSeeds` is true; otherwise the nominal seed stays and the field is rebuilt from it, so it still follows the sampled mean wind at 20 ft. `TurbulenceSeed` in the sample records the seed drawn (NaN = none). Checked in `checkRocketDispersionOptions` (`monteCarloEffectStreams`): with every uncertainty zero and `RandomizeNoiseSeeds` false, the run keeps seed 1 and its field equals the nominal field exactly (difference 0). The default campaigns renew it as before. `checkRocketMonteCarlo` was not rerun: it still stops at its stale golden value (INT-07).
- **INT-09 (High): simulated calibration shifts the later Monte Carlo draws (added 2026-12-13, review summary).**
  - *What:* with `NavCalibration.Mode` 2 (simulated), `analysis/montecarlo/rocketMonteCarloSample.m` draws the calibration seed from the case's stream before the thrust misalignment, the Dryden turbulence seed, the magnetic field anomaly and the sensor temperature. Every later draw of a `stressed` + simulated-calibration run therefore differs from the same run of the other profiles, so differences between profiles cannot be attributed to the calibration alone.
  - *Evidence (2026-12-13, scratch probe, 10 runs, seed 20261014, 10 K):* `stressed` and `calibrated` share every draw; the simulated-calibration runs differ in misalignment, turbulence seed, anomaly and temperature in all 10 runs. With the calibration seed taken from its own Threefry substream (scratch copy of the sampler), the profile's coast attitude RMS is 2.94° (max 8.6°) instead of 7.11° (max 20.0°), against 2.92° (max 7.5°) for `calibrated`, with the same runs high in both; the apogee altitude RMSE is 1.86–1.91 m in every case. Section E, "Temperature offset 10 K and the review-summary probes".
  - *Proposed action (your decision 2026-12-13):* draw the calibration seed from its own Threefry substream, as the probe did; only the simulated-calibration baseline changes, `stressed` and `calibrated` stay bit-identical. Then verify that paired cases share all inputs except the intended difference (review summary). The review's independent streams per uncertainty family were not chosen.
  - *Status:* ~~open; the simulated-calibration baseline rewritten on 2026-12-13 keeps the current draws~~ **fixed 2026-12-13 (your decision: one random stream per effect; revises the calibration-only fix of decision 36).**
  - *Analysis (2026-12-13, before the decision):* every late draw of the sampler was conditional (sensor systematic errors, simulated calibration, thrust misalignment, thrust offset, turbulence seed, field anomaly, temperature), so switching any one of them shifted every draw after it, not only the calibration. On/off comparisons of an effect were therefore unpaired run by run for every effect except the last (temperature).
  - *Implemented:* run *r* keeps substream *r* of the campaign's Threefry stream for the fixed draws and the sensor noise seeds (unchanged); each optional effect draws from substream (*effect* + 16 × (*replicate* − 1)) × 2^40 + *r* of the same seed (*replicate* = `SobolReplicate` in Sobol mode, 1 otherwise): 1 sensor systematic errors, 2 simulated calibration seed, 3 thrust misalignment, 4 thrust offset, 5 turbulence seed (INT-08), 6 field anomaly, 7 sensor temperature; a new effect takes the next number. Within each effect the draws and their order are as before. Sobol mode keeps the fixed draws on the Sobol point (71 dimensions for the IREC defaults, about 120 before) and takes the effects from their Threefry substreams, new in each replicate (the integer noise seeds, as before, are the same in every replicate). Files: `analysis/montecarlo/rocketMonteCarloSample.m`, comments in `rocketMonteCarloUniforms.m` and `config/simulation/rocketMonteCarloSettings.m`, `docs/procedures/monte-carlo.md` ("Random streams"), `tests/integration/checkRocketDispersionOptions.m`.
  - *Pairing check* (`checkRocketDispersionOptions`, `monteCarloEffectStreams`, replaces `monteCarloDrawsLast`): on run 3, switching each of the seven effects and `RandomizeNoiseSeeds` changes only that effect's own sample fields; the simulated calibration also on runs 1 and 2; the anomaly check now runs with the temperature dispersion on; in Sobol mode a second replicate draws new effects. All 9 checks pass. Against the HEAD sampler the new check fails (`monteCarloEffectStreams`: switching the systematic errors changed another draw; `magneticAnomaly`), so it detects the old layout.
  - *Baselines* (`checkNavigationMonteCarlo`, 10 runs per profile, seed 20261014; written 34 PASS / 0 FAIL / 40 INFO and 17 / 0 / 20, rerun 36 / 0 / 38 and 18 / 0 / 19 with R1 = 0; 1361 s in all; rerun again after the Sobol-replicate term was added to the substream index, R1 = 0 on all three). Every effect has new draws from the same distributions, so all three baselines changed. Means, earlier draws → stream per effect:

    | Mean | stressed | calibrated | stressed, simulated calibration |
    |---|---|---|---|
    | Attitude at burnout [°] | 4.46 → 6.26 | 2.11 → 4.33 | 4.39 → 4.36 |
    | Attitude at apogee [°] | 3.90 → 4.82 | 2.04 → 4.44 | 5.36 → 4.02 |
    | Coast attitude RMS [°] | 5.00 → 6.89 | 2.92 → 6.54 | 7.11 → 6.28 |
    | Coast velocity RMS [m/s] | 0.68 → 0.95 | 0.59 → 1.19 | 1.11 → 1.14 |
    | Coast attitude NEES/3 | 1.34 → 1.48 | 0.19 → 0.77 | 0.64 → 0.67 |
    | Coast velocity NEES/3 | 0.15 → 0.32 | 0.16 → 0.98 | 0.62 → 0.91 |
    | Pad-end attitude [°] | 3.43 → 4.60 | 0.88 → 1.10 | 0.64 → 0.81 |
    | Apogee altitude error [m] | 0.60 → 0.64 | 0.74 → 0.78 | 0.80 → 0.79 |

  - *Pairing seen in the flights:* coast attitude RMS per run, `calibrated` / simulated calibration: runs 4, 8 and 9 are 20.39 / 18.88°, 13.34 / 14.44° and 16.80 / 16.29°, every other run is at most 4.65° in both. With the earlier draws the high runs differed between the two profiles (`calibrated`: runs 4 and 9, 7.5° and 6.4°; simulated: runs 6, 8 and 9, 15.9°, 11.6° and 20.0°).
  - *What sets the high runs:* the temperature draw (SEN-21). Runs 4, 8 and 9 draw a die-minus-calibration offset of 23.7, 17.0 and 23.0 K and a roll-axis gyro scale-factor coefficient of −386, +449 and +357 ppm/K: offset × coefficient = 0.92, 0.76 and 0.82 %; every other run is at most 0.15 %. Three runs in ten carry most of the 10-run mean, so the mean moved from 2.92° to 6.54° (`calibrated`) with new draws of the same distributions (PA-09). The earlier profile comparisons were paired between `stressed` and `calibrated` and remain valid as comparisons.
  - *Not done:* the review summary's per-family streams for the fixed draws (not needed: they are unconditional); INT-12 (the campaign summary text) is separate.
- **INT-10 (Medium): documentation and ledger differ from the effective defaults (added 2026-12-13, review summary).**
  - *What (review summary):* reconcile the README and ledger with effective defaults: Calisto selects mode 5 (`config/control/airbrakeSettings.m`), thermal effects are enabled (`config/sensors/sensorSettings.m`), and the last recorded suite passed `checkRocketCdControl`. Check each documented preset against its initialized settings.
  - *Evidence (2026-12-13):* decision 22 says the Calisto airbrake scenario uses mode 4, but `airbrakeSettings.m` selects mode 5 for it since `56f2931` (2026-12-09); `docs/procedures/verification.md` listed `checkRocketCdControl` as failing (fixed 2026-12-09; the note was removed from the reorganized docs on 2026-12-13); `docs/architecture/system-overview.md` called the temperature model optional; the temperature offset was 10 K in the code and 20 K in the ledger, the settings comment, two checks and the baselines.
  - *Status:* the temperature-offset and system-overview parts fixed 2026-12-13 (section A, "Temperature offset 10 K"); decision 22 fixed the same day (mode 5 decided as the default law; section D, decision 22). **The preset check was built on 2026-12-14 (your request); INT-10 is closed.**
  - *Check* (`tests/integration/checkDocumentedPresets.m`, about 30 s with the MATLAB start): seven presets are initialized by `rocketPlantMain.m` in a private function workspace, each with only its selectors: the default (no selector), the explicit IREC selection of the IREC README, the Calisto airbrake example of `simulation.md`, `RocketParameterSet = 'calisto'` alone, the Calisto notebook restore, the RocketPy incremental table (`RocketCdLookupSource = 'scenario'`) and `SensorErrorProfile = 'calibrated'`. The generic vehicle's weather source settings are evaluated alone (its default is a live forecast), and `rocketMonteCarloSettings()` supplies the campaign defaults. There are 102 claims. Each pairs a passage of a guide (README, simulation guide, system overview, both vehicle READMEs, the MEKF and IMU calibration guides, the airbrake drag note, two agent guides) with the setting it states. The passage must still be in the guide (white space collapsed) and the value must match, so a change to either side fails until the other follows. Two further claims check that the explicit IREC selection initializes exactly the default variables and that the documented entry points exist. No flight is simulated.
  - *Found and fixed in the guides (code unchanged):* the first run passed 79 of 84 claims.
    - IREC README: the selection snippet ran `Navigation/rocketPlantMain.m`, a path from before the reorganization; it now runs `scripts/initialization/rocketPlantMain.m`.
    - IREC README: "Ground contact resets the velocity by default"; the default has been the 10 g crush since decision 34. The baseline-flight numbers are now dated as measured on 2026-12-10, before the realism defaults.
    - Calisto README: "The default controller mode 1"; the default is mode 5 at 10 Hz and 0.2 /s (decision 22). The README now also names the scenario's default drag table (Canario, total Cd).
    - Calisto README: "additive canopies"; the main has replaced the drogue since 2026-12-10.
    - Calisto README: the notebook restore (`RocketScenario = 'notebook'`, `RocketWeatherSource = 'rocketpy-notebook'`) gave `Rocket.UseCdLookup = 1`, not 0, because Calisto's default drag source (Canario) switches the table on. The restore now also sets `RocketCdLookupSource = 'scenario'`, as does the comment in `rocketPlantMain.m`; the code default is unchanged. Not done: making the notebook scenario select the Mach curves by itself, which would change behaviour.
    - Calisto README: it no longer calls Calisto "the selected default vehicle".
    - A static sweep of the remaining guides (documentation-keeper) found three more, verified and fixed. Figure 8 of the IMU calibration guide said that the `stressed` profile places every error at its datasheet limit (the gyro bias is at a tenth of it). Section 11 of the same guide said that the MEKF error budget is taken from the calibration uncertainties (each is floored at its `calibrated` profile value, and `MEKF.sigma_g_calibrated` is used). The airbrake drag note said that the Canario full-open ΔCd is 0.457 at every Mach (0.456–0.457 up to Mach 0.90, 0.587 at Mach 1.0).
  - *Result:* 102 of 102 claims pass; the base workspace, the path and the tracked files are unchanged. A mutation test on a scratch copy (README "light" changed to "moderate" turbulence, `Sensor.Thermal.OffsetK` changed from 10 to 20) failed 7 claims: 5 on the passage, 2 on the value.
  - *Not covered:* flight results quoted in the guides (for example the IREC baseline apogee), the ledger's own text, the legacy `Navigation.slx`, and the forecast and snapshot weather sources (covered by `checkRocketWeatherForecast` and `checkRocketWeatherSnapshots`).
- **INT-11 (High): simulation credibility for each intended decision (added 2026-12-13, review summary).**
  - *What:* assess simulation credibility for each intended decision using NASA-STD-7009B. Record the supporting verification, validation, uncertainty and unresolved limitations. Identify which claims the evidence supports.
  - *References:* NASA-STD-7009B and NASA-HDBK-7009B (section H).
  - *Linked:* VAL-02, VAL-04, PA-10.
- **INT-12 (Medium): fixed calibration and gust descriptions in the campaign summary (added 2026-12-13, review summary).**
  - *What:* `scripts/simulation/runRocketMonteCarlo.m` writes `OnboardCalibrationFixed = true`, `SensorCalibrationFixed = true` and a `GustModel` text describing the finite Fourier gust ensemble into every `summary.json`, and its header says calibration is fixed. Since 2026-11-30 the sensor systematic errors are dispersed (SEN-18), the simulated calibration recalibrates every run (NAV-18), and since 2026-12-11 the Dryden field replaces the sinusoid gusts (decision 34).
  - *Evidence:* confirmed by reading the code on 2026-12-13.
  - *Proposed action (review summary):* derive the descriptions from the actual settings and compare the exported metadata against the manifest.
  - *Status: fixed 2026-12-14 (your request).* `runRocketMonteCarlo` passes the nominal snapshot and the cases to `summarize`, which writes `summary.Configuration` (local function `campaignConfiguration`) in place of `OnboardCalibrationFixed`, `SensorCalibrationFixed` and `GustModel` (no code read them):
    - `OnboardModels`: whether every case kept the nominal MEKF tuning, Cd table and airbrake constants (apart from a sampled site altitude), computed from the cases. This is what `OnboardCalibrationFixed` meant before the onboard IMU calibration existed;
    - `ImuCalibrationCorrection`: none, a calibration file (the same in every run) or the simulated bench calibration (new per run);
    - `SensorSystematicErrors` (dispersed with sigma = factor × profile, or fixed at the profile), `SensorNoiseSeeds`;
    - `Turbulence` (Dryden with W20, new field per run or the nominal field), `SinusoidGusts`, `DiscreteGust`;
    - `SensorTemperature`, `ThrustMisalignment`, `ThrustOffset` (off for a `MomentumModel` 1 vehicle), `MagneticAnomaly`, `RandomStreams` (INT-09).
    The header of `runRocketMonteCarlo.m` no longer says that calibration is fixed; `DragModel` says "onboard Cd table" instead of "onboard calibration".
  - *Check* (`checkRocketDispersionOptions`, new `campaignSummary`; 10 of 10 pass): two planned campaigns without flights, the defaults and a variant (simulated calibration, fixed sensor errors, nominal seeds, sinusoid gusts, turbulence, misalignment, anomaly and temperature dispersion off). Each summary must describe its settings, contain none of the three fixed fields, report the onboard models nominal, and agree with every case's draws in `manifest.mat` (sensor errors, calibration seed, turbulence seed, anomaly, temperature, misalignment, noise seeds, gusts). `misalignmentGeometry` also checks the text of a `MomentumModel` 1 campaign. A summary of the defaults reads, for example: Dryden W20 = 7.72 m/s (15.0 kt), new field per run; sensor errors dispersed at 1 × the `stressed` profile; temperature 10 K above calibration, sigma 10 K per run; IMU calibration correction none.

---

## C. Carry-over concerns for later reviews (not investigated yet)

- **NAV-01 to NAV-06:** resolved or quantified in the Navigation review (section B3 and the overview table).
- **CTL-01 to CTL-03:** resolved or quantified in the Control review (section B4).
- **ACT-01:** resolved into Actuator findings ACT-01 to ACT-04 (section B5).
- **PA-01, PA-02:** confirmed in the Performance Analysis review (section B6). Original notes follow.
- **PA-01 (original note):** input pairs are truth-first for q, v, p (ports 1/2, 3/4, 5/6) but estimate-first for the biases (7/8, 9/10). The output→scope mapping (q, v, p, bg, ba) is consistent.
- **PA-02 (original note):** `gyro_bias`/`acc_bias` outputs equal the constant bias plus random walk only (checks N13, S16/S17). The filter's bias states will also absorb scale factor, misalignment, nonlinearity and pink noise, so bias-error plots use an incomplete reference. For the accelerometer, the meaningful reference is the effective error (measured − true specific force, time-averaged); at t = 50 s that was [−0.441, 0.307, 1.127] m/s² vs an additive bias of ≈0.001 m/s² (NAV-18 to NAV-23).
- **INT-01 (integration):** full-flight RocketPy comparison in both momentum modes; descent and recovery.

## D. Decisions and approvals pending

1. **Momentum model** for GNC truth (ENV-01). Options of the 2026-12-02 study (section A, ENV-01): (1) IREC to mode 0 now, Calisto keeps mode 1 as the RocketPy 1.13.0 replay; (2) keep mode 1 until a RocketPy release carries the upstream fix (PR #1196), then switch IREC and Calisto together. ~~Pending~~ **Decided 2026-12-02 (your decision): option 1**, implemented the same day. Open: move Calisto to mode 0 and regenerate its RocketPy references once a RocketPy release carries PR #1196.
2. ~~**Test fixture edit** (ENV-02).~~ Done 2026-12-09 (section A, ENV-02).
3. **Where to persist** evidence and scripts in the repo (ENV-03). SEN-13 resolved 2026-11-30: Sensors checks live in `Navigation/tests/checkSensors.m`. Options of the 2026-12-09 re-check (section A, ENV-03): (1) tracked `tests/references/` with generators, checks repointed, `RocketPlant/validation/` ignored as output-only (recommended); (2) the regenerated files tracked at the cited paths; (3) missing reference as INFO. ~~Pending~~ **Decided 2026-12-09 (your decision): option 1**, implemented the same day (section A, ENV-03).
4. ~~**Sensor error intent:** calibrated vs stressed IMU (SEN-04); intended accel bias (SEN-03); gyro random walk source (SEN-02); GNSS dynamics gate (SEN-05).~~ Decided and implemented 2026-11-30 (Sensors batch B). Still open: real calibration and Allan data (VAL-01).
5. ~~**Authorization** to correct the nonlinearity law (SEN-01) and the barometer saturation (SEN-07).~~ Granted and done 2026-11-30 (Sensors batch A).
6. **Which enhancements to pursue** (SEN-15 to SEN-25, ENV-13 to ENV-16), and whether real sensor logs can be recorded (VAL-01).
7. **Navigation consistency strategy (NAV-07 to NAV-12).** Decided and implemented 2026-12-01: ~~launch detection instead of the truth ignition time~~ (NAV-09), ~~barometer noise retuning~~ (NAV-11), ~~GNSS correlated error~~ by variance inflation rather than a Gauss–Markov state (NAV-12), ~~heading-only magnetometer update~~ tried and rejected (NAV-32). ~~The intent of the accelerometer-tilt branch~~ (NAV-10): accelerometer attitude only on the pad, branch removed 2026-12-01. NAV-07 (2026-12-01, your choice of options B, C and D): rate-scaled gyro noise, `sigma_g` 0.2 → 0.1, magnetometer calibration T10; not chosen: the trapezoidal step (A) and magnetometer error states. Still open: whether calibration is applied on board in the model (NAV-18). **Pending (2026-12-02), calibrated attitude consistency (NAV-07 follow-up study, section B3):** (1) no change; (2) trapezoidal step + `sigma_g` 0.05 for calibrated sensors; (3) trapezoidal step + `sigma_g` 0.02 + `sigma_mag` from the magnetometer budget; (4) retune without the trapezoid. ~~Pending~~ **Decided 2026-12-02 (your decision): option 2**, implemented the same day.
8. **Accelerometer error handling (NAV-18 to NAV-22).** Done 2026-12-01: ~~|f|-scaled process noise~~ (NAV-22), the calibration-based bias prior (part of NAV-21), and the calibration procedure and tools (NAV-18, offline). Done 2026-12-02: the onboard correction (NAV-18), with the MEKF error budget floored at the `calibrated` profile (your decision). Still open: calibrating the real IMU (NAV-18), scale-factor/misalignment states (NAV-19), GNSS Doppler velocity (NAV-20) and the rail-attitude pad measurement (NAV-21).
9. **Airbrake data and target** (CTL-01, CTL-04): source of IREC airbrake drag data; whether the 200 m/s deployment gate is a real limit; the apogee target per vehicle. **Gate decided 2026-12-08: a Mach 0.8 limit instead of 200 m/s (your decision)**; whether Mach 0.8 is within the airbrake's load limit, the IREC drag data and the target per vehicle remain open.
10. **Actuator realism** (ACT-05 to ACT-13): which servo and linkage fly; bench identification data; hinge-moment data; fail-safe policy; apogee-error requirement for the robustness campaign.
11. **Navigation accuracy requirements:** none exist. Proposed for discussion: apogee altitude error ≤ 10 m and apogee timing ≤ 0.1 s for airbrake control; attitude ≤ 5° (1σ) in coast; mean NEES/dof ≤ 2 per phase over a Monte Carlo set. The review run (before the fix phase, ADXL375 stressed IMU) gave 3.0 m, 8 ms, 11.2° RMS and NEES/dof up to 58. After Navigation batch A to NAV-09 (10-run Monte Carlo, stressed / calibrated): apogee altitude error RMS 1.92 / 1.86 m, apogee attitude RMS 4.90° / 3.82°, boost velocity NEES/3 0.40 / 1.15, coast vertical position NEES 1.04 / 1.17; coast velocity and calibrated attitude are pessimistic (NEES/dof ≈ 0.1). Apogee timing was not re-measured.
12. **Acceptance criteria** (proposed, not approved):

| Comparison | Proposed tolerance | Observed |
|---|---|---|
| Enviroment vs RocketPy: thrust, impulse, burnout, mass flow | 1e-6 N or N·s | ≤ 5e-12 |
| Enviroment: propellant/total mass | 2e-4 kg | 8.0e-5 kg |
| Enviroment: CM position | 1e-5 m | 1.6e-6 m |
| Enviroment: inertia about the dry CM | 1e-4 kg·m² + 1e-6 relative | 3.4e-5 kg·m² |
| Enviroment: aero coefficients, CP, static margin | 1e-10 relative / 1e-6 cal | ≤ 1e-14 / 8.6e-8 cal |
| Enviroment: gravity | 1e-7 m/s² | 1.2e-8 m/s² |
| Enviroment: atmosphere replay | 2e-5 relative | ≤ 5.8e-7 |
| Enviroment: accelerations at matched states | 1e-3 m/s² + 1e-4·\|a\| | ≤ 1.6e-4 m/s² |
| Sensors: white-noise std vs datasheet-derived σ (1e5 samples) | 2% relative | ≤ 0.4% |
| Sensors: Allan deviation at 1 s vs ND/√2; Ts invariance | 5% relative | ≤ 2.8% |
| Sensors: pink RMS vs `Pink.Sigma` (after a 50 s transient) | 10% relative | ≤ 1.3% |
| Sensors: random-walk increment variance | 2% relative | ≤ 0.4% |
| Sensors: GNSS NED error std (12,000 s, AR τ = 60 s) | 15% relative | ≤ 6.3% |
| Sensors: GNSS CEP50 at altitude | 1.5 m ± 15% | 1.48 m |
| Sensors: nonlinearity at full scale vs datasheet bound | ratio 1 ± 10% | 4.9 (accel), 0.017 (gyro) before SEN-01; 1.000 (all) after |
| Magnetic field / `NEU to LLA` absolute accuracy | needs a requirement | IGRF-14 exact since ENV-08 (the real field differs by about 0.27°, 1σ, WMM2025 error model; drawn in the Monte Carlo) / exact since ENV-09 (the flight code's inverse: 0.3 m at an IREC apogee) |

13. **Navigation fault detection (NAV-24).** Options of the 2026-12-02 study (section B3): (1) gates now (magnetometer NIS gate + field-magnitude check, GNSS gate, barometer unchanged, bench interference survey added to the procedure); (2) gates plus an input that skips the magnetometer during known events (servo, pyro); (3) that input only; (4) record and defer. **Decided 2026-12-02 (your decision): option 1**, implemented the same day. Measured and not recommended: accepting after a rejection timeout with covariance rescaling, and soft gating (R scaled by NIS). Open: options 2/3 after the T11 survey.
14. **Default transition order (NAV-13).** (1) keep `MEKF.phi_order` = 1; (2) set 2 and rewrite the three Monte Carlo baselines (section B3, block "NAV-13 (2026-12-02)"). ~~Pending~~ **Decided 2026-12-02 (your decision): option 1, keep 1.**
15. **Rail attitude update (NAV-21).** (1) setting, off by default; (2) on by default; (3) record only (section B3, block "NAV-21 study (2026-12-02)"). **Decided 2026-12-02 (your decision): option 1**, implemented the same day.
16. **Flight-phase state machine (NAV-34).** Options of the 2026-12-07 discussion: (1) step 1 of the proposal: a root-level `Flight Phase` block (PAD, BOOST, COAST, DESCENT) fed by Navigation and the IMU, the Launch Detector staying in Navigation, `Flight_enable`'s flags read from the new block, bit-identical to the current model; (2) the same logic as a single block inside `Navigation/State Estimation`, replacing the Launch Detector, with a one-sample delay on its input from the MEKF; (3) record only. **Built 2026-12-07 on your request: option 1** (root-level block, Launch Detector state exported from Navigation, `Flight_enable` reads the flags; flights bit-identical, section B3 NAV-34 "Implementation"). **Step 2 built 2026-12-07 on your request** (the Monte Carlo records the phase times and checks their order against the truth; section B3 NAV-34 "Implementation, step 2"). Step 3 of the proposal is open; its apogee part was designed 2026-12-08 (decision 20). Measured and not recommended: a phase input to the MEKF (section B3, NAV-34).
17. **Global retune of the MEKF magnetometer and gyro noise (NAV-34 evidence).** (1) no change; (2) test `sigma_mag` ×4 to ×5.6 and `sigma_g` ×1.41 on a fresh campaign (other seeds, descent included, airbrake on) before deciding. Measured on 20 runs per profile: accuracy score 2.7 % better (95 % interval 0.1–5.3 %), apogee altitude error 3 % worse. **Tested 2026-12-08 on your request** (fresh seed, 30 runs per profile; descent; magnetometer interference; airbrake off; section B3 NAV-34 "Fresh-seed, descent and magnetometer-interference test"): pooled score 0.9715 (0.954–0.988) but only for the `stressed` profile (0.933; `calibrated` 1.010, no gain), apogee altitude error unchanged (ratio 1.000), descent attitude 7–9 % worse; interference of 3–5 µT 2–3 times smaller in attitude, 10–20 µT neutral to worse (stressed 20 µT worst run 55.9° → 72.8°) unless the magnetometer NIS limit is also divided by 31.8, which protects best but adds a second parameter and a lock-out at 10 µT calibrated. Not tested: airbrake on, `stressed` with simulated calibration, touchdown. Options now: (1) no change (the retune is recorded as measured and not adopted; the few-µT interference stays the open item of NAV-24, which T11 and options 2/3 of decision 13 address directly); (2) adopt the retune as settings, with or without the gate limit scaled (one settings change, three baselines to rewrite; airbrake-on flights first); (3) a further, cheaper test of what the interference benefit needs (σ_mag alone, σ_mag with the gate scaled, airbrake on). **Decided 2026-12-08 (your decision): option 1, no change**; `sigma_mag`, `sigma_g` and the magnetometer gate keep their values, nothing was edited. The few-µT interference stays the open item of NAV-24; the descent attitude NEES of the unchanged filter on `stressed` sensors (2.11 on average) is recorded in NAV-34 and not acted on.
18. **Prelaunch pad length (NAV-35).** (1) keep 50 s; (2) default 30 s: 25 % less simulated time, 10-run result the same as 20 s; (3) default 20 s: 37 % less simulated time, 30-run result indistinguishable from 50 s (wall time per run only about 3 % shorter while a run spent 31 s initializing; about 16 % shorter since the decision 19 fix: 10.1 s against 8.5 s per run at pad 50 s and 20 s, 5 runs each, in one slow session); (4) keep 50 s as the default and let exploratory campaigns (apogee-only, Sobol, airbrake studies) set a shorter pad as a run-time option, which changes no baseline. Changing the default means refreshing the three baselines and the nominal times quoted in this ledger (section B3 NAV-35). **Decided 2026-12-07: (3) default 20 s**, on your instruction "Change for 20 s until the temperature effects are modelled"; implemented and checked (NAV-35 "Implementation"), revisit with SEN-21; uncommitted when written. **SEN-21 study (2026-12-10, section B2):** with datasheet thermal coefficients, no thermal case differs between the 20 s and 50 s pads (the zero-rate updates track a constant bias offset within 20 s); temperature gives no reason for a longer pad. Recommendation: keep 20 s (your call; nothing changed).
19. **Monte Carlo initialization time (NAV-35, "Where the run time goes").** Each case spends about 31 s in initialization against 3 s of flight; cause found (section B3, NAV-35, "Where the run time goes"): six charts read `Rocket`, `Weather` and `GNSSConfig` as non-tunable parameters, so every new value set rebuilds them. (1) leave as is; (2) set `Tunable` on those ten parameter data (four truth charts and the two GNSS charts, by script; no block code or wiring changes): tested on a scratch copy, 11 flights and the 30-run campaigns of both profiles bit-identical, about 3 s per run instead of about 35 s; it edits the model (done, see the checks in the NAV-35 bullet); (3) only a persistent code-generation folder (repeated campaigns with the same draws reuse the builds; a new campaign still pays 31 s per run; untested). **Decided 2026-12-07: (2), applied on your go-ahead** (model SHA-256 a8986ab2...4b46); uncommitted when written.
20. **Apogee flag and altitude (NAV-34 step 3a).** Your requirements of 2026-12-08: a flag, not a phase state; its purpose is the altitude of the apogee during the flight; detectable with one or more barometers; the DESCENT latch (v ≤ -5 m/s) as redundancy. Evidence and the recommendation are in section B3, NAV-34 "Step 3 design". Open questions: (a) **detector**: (1) boxcar over the barometer altitude, 0.25 s window, drop below the running peak (recommended: two parameters, no lockout; 0.56 s after apogee with 1 m, 0.74 s with 2 m, 0 early in 20 flights), (2) a 2-state Kalman filter on the barometer (about 0.3 s after apogee at v ≤ -2 m/s, the same altitude error, more to tune, locks out when gated), (3) both; Measured 2026-12-08 (later), section B3 NAV-34: the published 3-state pressure filter (EuRoC 2025 report), as printed, flags 0.12 s **before** the apogee in every run (a bias of its model; at most 1.85 m/s upward), is spike-prone alone and spike-proof only with a 2-of-3 vote over three barometers; (b) **drop D** 1 m or 2 m (2 m recommended; the DESCENT latch fires 0.58 s after apogee); (c) a **plausibility gate** on the Navigation vertical speed (barometer vote only below about +10 to +20 m/s; untested, to be measured with the spike and dropout scenarios of SEN-26); (d) a **backup timer** after the COAST latch (limit about 30 s, from the Monte Carlo coast-to-apogee 21.9 to 23.5 s); (e) the flag as the **OR of the paths** while it is informational, and a 2-of-3 vote before it ever triggers a deployment (3c); (f) the **reported altitude**: the peak of the Navigation estimate, with the barometer peak as a second output (the barometer peak is 5 m low on the model's atmosphere and about 180 m low on a day 15 K warm; estimated); (g) build **3a** now (settings struct, flag, held altitude, per-path log, checks in `checkFlightPhase` and the Monte Carlo phase group, flights bit-identical), or later, and 3b-3d afterwards. **Open (your decision)**; nothing built.
21. **Static-port error of the barometer (SEN-06).** Options of the 2026-12-08 studies (section B, SEN-06): (1) record only; (2) plant port-error and lag settings with a Monte Carlo dispersion of Cp (default 0, bit-identical); (3) option 2 plus an MEKF option that freezes the `s` learning above a speed threshold (default off, bit-identical), after a threshold study on a forecast atmosphere further from ISA and with GNSS outages at several times; (4) barometer noise scaled with the dynamic pressure (not recommended: `s` still absorbs the port error, and the error after an early GNSS loss stays as large). Every option includes the hardware guidance to the team and a Cp fit from the first flight's logs. Recommendation: (3). Pending.
22. **Airbrake control law (CTL-04 study, 2026-12-08).** Options compared in section B4 (dated block): mode 0, MPC (mode 4), the reference curves of a 2025 EuRoC technical report, A0/A100 interpolation and rate-aware shooting, each with or without an in-flight drag-scale estimate. Recommended: shooting with the continuous drag estimate (the only law robust to a 30 % airbrake-drag error, 1.75 m RMS with a 1 s actuator). **Your choices 2026-12-08:** the reference curves, built as mode 5 (an option); the Mach 0.8 gate (now the default); the actuator rate kept at 0.2/s, with the actuator to be modelled later. ~~**Open:** mode 5 as the default of the Calisto airbrake scenario (now mode 4), and of IREC once its airbrake data exist (CTL-01).~~ **Decided 2026-12-13 (your decision): mode 5 is the default law.** The Calisto `rocketpy-airbrakes` scenario already used it (`config/control/airbrakeSettings.m`, your commit `56f2931`, 2026-12-09); the IREC preset was switched from mode 4 to mode 5 the same day, with its airbrake still disabled until its drag data exist (CTL-01). Checked: the nominal IREC flight in mode 5 and in mode 4 is bit-identical in all 41 logged outputs (truth, Sensors, Navigation, Control, Actuator, to 240 s after ignition); `checkNavigationMonteCarlo` `stressed` R1 = 0; `checkIrecConfiguration` 8 of 8 (its preset assertion now expects mode 5). Plain Calisto (airbrake retracted) and the generic example keep mode 0, which this decision did not cover.
23. **Weather-table limit (ENV-06).** Options of the 2026-12-09 measurement (section A, ENV-06): (1) record and close, keeping the loud failure; (2) an initialization check of the table height above the site; (3) ISA-lapse continuation above the table, with a count of extrapolated samples; (4) a taller RocketPy table when a higher-flying vehicle is configured. Recommendation: (1), with (4) when such a vehicle appears. ~~Pending~~ **Decided 2026-12-09 (your decision): option 1, record and close**; nothing changed. Revisit with option 4 if a vehicle with an apogee above about 6000 m AGL is configured.
24. **Wind scenario library (ENV-18).** Options of the 2026-12-09 study (section G, ENV-18): (1) named wind cases as a setting, default `none` (bit-identical), used by the nominal flight and both Monte Carlo runners; (2) archived real profiles at the site as weather sources; (3) climatological Monte Carlo dispersion from (2); (4) record only. Recommendation: (1) now, (2) with the launch window, (3) after (2). ~~Pending~~ **Decided 2026-12-09 (your decision): option 2**, built the same day from Open-Meteo's historical forecasts (section G, ENV-18, "Implemented"); options 1 and 3 not built.
25. **Sensor additions (survey 2026-12-09, section G "Sensor additions survey").** (1) prototype the GNSS velocity update (NAV-20) in a scratch model and measure its gain on the coast velocity and the airbrake apogee, with the 4 g limit on and off; (2) the actuator chain ACT-05 → ACT-06 → ACT-08 (position sensor); (3) a second or third barometer (SEN-30) together with the apogee-flag decision 20; (4) record only. Recommendation: (1). **Option 1 done 2026-12-16 (your request "Prototype the NAV-20 GNSS velocity update")**: NAV-20 study block in section B3; follow-up in item 45.
26. **Touchdown impact (ENV-17).** Options of the 2026-12-09 study (section A, ENV-17): (1) record only; (2) a constant-deceleration crush as a setting, 0 by default (bit-identical); (3) the same, on by default at 10 g; (4) option 2 plus a prescribed tip-over. Recommendation: (2). **Decided 2026-12-10 (your decision): option 2**, implemented the same day. Also on 2026-12-10 you stated that the main parachute replaces the drogue; implemented as `Rocket.MainReplacesDrogue = 1` by default (section A, ENV-12). **Revised 2026-12-11 by decision 34: 10 g by default.**
27. **Thrust misalignment in the Monte Carlo (ENV-15).** Options of the 2026-12-10 study (section A, ENV-13 to ENV-16): (1) record only; (2) dispersion settings, 0 by default, drawn last; (3) on by default at σ = 0.1°, baselines rewritten. Recommendation: (2), with 0.1° switched on for drift and landing-area studies. **Decided 2026-12-10 (your decision): option 2**, implemented the same day. **Revised 2026-12-11 by decision 34: 0.1° by default** (option 3), baselines rewritten.
28. **Turbulence model (ENV-13).** Options of the same study: (1) record only; (2) a Dryden option, off by default, with a direct-index lookup and a seed per draw; (3) Dryden light in place of the Monte Carlo sinusoid gusts, baselines rewritten. Recommendation: (2). **Decided 2026-12-10 (your decision): option 2**, implemented the same day. **Revised 2026-12-11 by decision 34: light turbulence (15 kt) by default in place of the Monte Carlo sinusoid gusts** (option 3), baselines rewritten.
29. **Rail exit (ENV-10).** Options of the 2026-12-10 study (section A, ENV-10): (1) record and close; (2) split the substep at the exit as a setting, off by default (bit-identical); (3) the split always, baselines rewritten. Recommendation: (1). **Decided 2026-12-10 (your decision): option 3**, implemented the same day.
30. **Latitude/longitude conversion (ENV-09).** Options of the 2026-12-10 study (section A, ENV-09): (1) record and close; (2) the exact conversion everywhere, flight code included; (3) the rocket's height in the radii; (4) the exact conversion on the truth side only, the flight code unchanged. Recommendation: (1); asked which is more realistic, (4) for the simulation, (2) if the flight code should change too. **Decided 2026-12-10 (your decision): option 4**, implemented the same day.
31. **Magnetic field model (ENV-08).** Options of the 2026-12-10 discussion (section A, ENV-08): (1) record and close; (2) realistic truth only, the flight code unchanged; (3) realistic truth and corrected flight code (IGRF-14 at the flight date in both blocks) plus a Monte Carlo field anomaly from the WMM2025 error model; (4) option 3 without the anomaly. Recommendation: (3). **Decided 2026-12-10 (your decision): option 3**, implemented the same day; flight date 2027.45 (your confirmation the same day).
32. **Temperature effects (SEN-21).** Options of the 2026-12-10 study (section B2, SEN-21): (1) record only; (2) temperature-dependent IMU and barometer errors in the Sensors subsystem as settings, default off (bit-identical), with a Monte Carlo dispersion of the temperature offset; (3) option 2 plus an onboard thermal correction of the gyro scale factor and bias from the BMI088 temperature register (T6 model), default off; (4) gyro scale-factor states in the MEKF, default off. The gyro scale factor is the only term that matters (0.03 %/K; the vehicle rolls 1000–1400° by burnout), and widening the filter's rate-scaled gyro noise does not recover the accuracy. Every option includes the hardware guidance (log the IMU and barometer temperatures, calibrate the gyro scale factor near the flight temperature or run T6, confirm the MS5611 second-order compensation in the firmware). Recommendation: (2) now, (3) once T6 data exist. ~~Pending~~ **Decided 2026-12-11 (your decision): option 2**, implemented the same day (section B2, SEN-21, "Implemented"); off by default. Option 3 waits for T6 data. **Revised 2026-12-11 by decision 34: on by default** (20 K, 5 K warm-up, −1 K/km; Monte Carlo spread 10 K), baselines rewritten.
33. **Observability analysis (NAV-27).** Options of 2026-12-11 (section B3, NAV-27): (1) an offline tool that records the MEKF block's own linear model on a logged flight, with a check; (2) a ledger entry with the scratch results only. Considered and not proposed: a second copy of the Jacobians in an analysis script (measured 10–19 % off on the attitude σ, and it would drift with the block), an empirical nonlinear Gramian (not needed at these error sizes), an onboard metric (no flight use). Recommendation: (1). **Decided 2026-12-11 (your decision): option 1**, built the same day (section B3, NAV-27); offline only, nothing in the flight code changed.
34. **Plant realism defaults (2026-12-11).** Your statement: "The main purpose of the ENV block is to replicate what should occour in real world, and analyse if the GNC system can or cannot perform in that conditions." Proposed the same day: switch the four plant effects built off by default on, with realistic values (sensor temperature 20 K above the calibration temperature, 5 K warm-up, −1 K/km and a 10 K Monte Carlo spread; light Dryden turbulence, 15 kt, replacing the Monte Carlo sinusoid gusts; 0.1° thrust misalignment in the Monte Carlo; 10 g touchdown crush), or only the temperature. **Decided 2026-12-11 (your decision): all four**, implemented the same day (section A, "Realism defaults switched on"); the three Monte Carlo baselines were rewritten. Revises decisions 26, 27, 28 and 32. **Revised 2026-12-13 (your decision): temperature offset 10 K**, the value committed in `0455261` (the ledger, the settings comment, two checks and the baselines had 20 K); baselines rewritten at 10 K (section A, "Temperature offset 10 K"). **Revised 2026-12-14 (decision 38): the temperature model is off by default again**; the other three effects stay on.
35. **Priority changes proposed by the review summary (2026-12-13), agreed in the analysis.** ENV-07 Low → High (site assumptions affect several models and the competition assessment); ENV-13 Low → Medium (the default turbulence needs a statistical check); SEN-21 Low → High (for the experimental validation, test T6); VAL-01 Medium → High (several uncertainty models depend on the missing records); PA-04 Medium → High (accuracy and covariance coverage can disagree); PA-10 Medium → High (a passing regression is not compliance). **Approved 2026-12-13 (your decision): all six**; the overview and the entries carry them.
36. **Review-summary topics decided one by one (2026-12-13, your decisions).** The analysis had disagreed or wanted to add something; each went into its entry as decided:
    - *New IDs:* INT-08 Medium with the seed fix (review: High); INT-11 separate, High; VAL-02 and VAL-04 separate, High; VAL-05 separate, Medium; PA-16 High with the logger-scoring evidence.
    - *Additions:* ENV-18 with the Midland radiosonde station (checked); ENV-22 as the review wrote, priority Low → Medium; NAV-08 folded into PA-04; NAV-24 with what exists noted; NAV-27 as the review wrote; CTL-01 the scope rule only; CTL-04 with the logger-target point; ACT-09 a simple failure-modes table instead of a full ECSS FMECA; PA-03 noted, priority stays Medium (review: High); PA-09 with the Sobol-limits and paired-runs notes, priority Medium → High; PA-11 as the review wrote; INT-02 with D&T-6.10.1/6.10.3; INT-04 without GLASS, Trick and ECSS-E-ST-40-07.
    - *INT-03:* priority stays Medium (review: High); the half-step comparison is to be run as its own task.
    - *INT-09 fix:* the calibration seed on its own stream (not the per-family streams). **Revised 2026-12-13 (your decision): one random stream per optional effect** (seven effects, the calibration seed among them; the fixed draws stay on the run's stream), built the same day (section G, INT-09).
    - *Section H:* every reference checked, then added; two only partly confirmed.
    - *Section 4 of the review (evidence):* its table is the 20 K baselines; superseded by section A, "Temperature offset 10 K".
37. **Attitude under the gyro scale-factor temperature term (NAV-07, SEN-21).** Options of the 2026-12-14 re-measurement (section B3, "NAV-07 re-measurement"): (1) record only (altitude, the airbrake's input, is unaffected); (2) a temperature term in the rate-scaled gyro noise `gyro_rate_noise_k` as an `MEKF` setting (measured at run time: covariance covers every run, tail error −25 to −35 %, +0.15° mean without thermal error); (3) a roll-axis gyro scale-factor state (SEN-21 option 4), observability checked first; (4) the onboard thermal correction from test T6 (SEN-21 option 3, needs VAL-01) and/or calibration closer to the flight temperature. **On standby (your decision 2026-12-14).** The same day the temperature model was switched off by default (decision 38).
38. **Sensor temperature model default (SEN-21, NAV-07).** Your instruction (2026-12-14): put NAV-07 on standby and disable the thermal effects. **Decided and implemented 2026-12-14**: `Sensor.Thermal.Enabled = 0` and `u.SensorThermalOffsetK = 0` by default, the model and its draw kept as settings, baselines rewritten (section A, "Sensor temperature off by default"). Revises decision 34 for the temperature effect only.
39. **Servo dynamics defaults (ACT-06).** Built off by default (flights bit-identical). The plant realism rule of decision 34 would put realistic values on, but no flight servo has been identified or bench-tested. Options: (1) keep 0 until bench step tests of the flight servo exist; (2) on with typical values (delay 20 ms, resolution 0.002, τ 50 ms, backlash 0.01): measured +5.9 m on the saturated Calisto flight and at most 0.08 m at a reachable target; IREC is unchanged while its airbrake is disabled, the Calisto airbrake checks would take the new values. **Decided 2026-12-14 (your decision): option 1**, the four settings stay 0 until bench step tests of the flight servo exist; nothing changed in code.
40. **Monte Carlo run count for the tails (PA-09).** Options of the 2026-12-14 sizing (section B6, PA-09, "Tail run count"): (1) record the rule in `docs/procedures/monte-carlo.md` only: the 10-run baselines stay regression references; tail statistics need at least 110 runs (the P95 upper end then no longer rests on the largest run) and 300 to resolve P95 to ±25 % of P95 − P50 for every metric measured except the largest flight attitude error (312), the coast NEES (326–629) and the `stressed` apogee attitude and coast velocity (459–648); requirement checks use the one-sided plans (59 runs for P95 at 95 % confidence, 299 for P99); (2) option 1 plus a tail precision report in `rocketMonteCarloAnalyze`: `PercentilePrecision` (requested P05 and P95 half-widths per metric, like `MeanPrecision`), its status, a flag while the P95 upper end is the largest run, and the runs needed estimated from the campaign's own spread; analysis only, campaigns without the option give the same numbers as now; (3) option 2 plus 300-run tail reference campaigns now (IREC full flight about 80 min, Navigation 300 runs per profile about 50 min), saved in `results/` and recorded here; (4) raise `checkNavigationMonteCarlo` to 100 runs per profile: the check takes about 16 min instead of 3 and the baselines are rewritten. Recommended first option 2, then option 1: the intervals are already in `analysis-metrics.csv`, and the report would automate that comparison and the runs-needed arithmetic. **Decided 2026-12-14 (your decision): option 1, with option 2 as future work**; the rule is in `docs/procedures/monte-carlo.md`, "Run count for tail statistics" (section B6, PA-09).
41. **Attitude control (CTL-15).** Options of the 2026-12-15 study (`docs/theory/attitude-control-study.md`, section 10): (a) close the study with no build and record it; (b) test the passive spin against as-built cant and misalignment; (c) build a roll-spin regulator as a technology demonstrator; (d) test a washout pitch damper. Phase 0 was run at your request ("Yes, run Phase 0") and the pitch bound instead of a finer cant sweep (your choice "Pitch damping instead"). **Your decision (2026-12-15): (a), close the study and log it.** No model, settings or baseline changed.
42. **Guided parafoil recovery (CTL-16).** Study of 2026-12-15 on your request ("Study a parafoil landing control recuperation"; then "Don't need to implement it yet"), `docs/theory/parafoil-recovery-study.md`, section 8.
    - Item 1, what to do with the study: (a) record it as closed with no build, as for CTL-15 (recommended, since the presets fly IREC, where guided recovery is banned); (b) record it as an open EuRoC option, with the data still needed; (c) document only. **Your decision (2026-12-15): (b), keep it as a EuRoC option.** No model, settings or baseline changed.
    - Items 2–4, open until a EuRoC entry is planned:
      - Concept: the vehicle's main as a parafoil at ≤ 450 m steering to a designated zone (recommended), or a guided deployable payload from near apogee back to the pad (case-by-case approval; its 3–4 m/s sink is below the 8–9 m/s of §9.2).
      - Guidance: T-approach style (recommended) or homing.
      - Model fidelity: 4-DOF kinematic first as a plant option off by default (recommended), or a 9-DOF model with a swivel.
43. **Vertical attitude hold (CTL-15, after decision 41).** Bound of 2026-12-15 on your request ("Study an attitude control for a vertical flight"), `docs/theory/attitude-control-study.md`, section 11. Options: (a) record it and keep CTL-15 closed; (b) simulate the hold on the MEKF attitude, which needs the plant deflection input; (c) ask the organisers first; (d) find the cause of the Navigation penalty first. **Your decision (2026-12-15): (a), close for now ("Close by now").** No model, settings or baseline changed.
44. **TVC project (CTL-17).** Design basis of 2026-12-15 on your request, `docs/theory/tvc-design.md`, section 10. **Open.**
    - Item 1, purpose and platform: (a) simulation, then bench, then subscale demonstrator (recommended); (b) simulation study only; (c) full scale on the IREC motor.
    - Item 2, actuator to model first: (a) two-axis servo gimbal, with the pivot as a setting (recommended); (b) jet vanes.
    - Item 3, reference: (a) rail-direction hold (recommended); (b) vertical; (c) lateral-velocity nulling.
    - Item 4, law: (a) cascaded P/PI with effectiveness inversion, then INDI (recommended); (b) LQI.
    - Item 5, simulation rate: (a) 5 ms frame for TVC runs, with controller and gyro path at 200 Hz, Navigation at 50 Hz and servo states inside the plant step; 20 ms kept when off (recommended); (b) the controller inside the plant's sub-steps.
    - Item 6, first step: (a) the Step 0 ideal-TVC bound (recommended); (b) the plant option.
45. **GNSS velocity update (NAV-20).** Options of the 2026-12-16 prototype study (section B3, "NAV-20 study"). **Decided 2026-12-17 (your decision): option 4; built the same day, off** (section B3, "NAV-20, decision 45 option 4 implemented"). Open: the T12 delay measurement on the flight receiver, then the default.
    - (1) Record only. The gain is shown, but the real receiver's velocity delay is unknown.
    - (2) Build it as a setting. The receiver gets a velocity output: a plant effect, on with 0.10 m/s noise and no lag until measured. The MEKF gets `gnss_vel_enabled` (off, bit-identical) and `gnss_vel_lag`.
      - Fix the reviewer's M2: one shared bias and `s` step budget per epoch, or no `s` correction from velocity.
      - Fix the post-outage position NEES.
      - Add checks: Jacobian and lag-prediction unit tests, and a Monte Carlo case with the update on.
    - (3) As (2), on by default, with the baselines rewritten.
    - (4) As (2), plus a receiver-delay measurement first. Before switching it on, log the MAX-M10S velocity against an IMU on a moving test (car or drone), estimate the effective velocity delay, and set the plant lag and `gnss_vel_lag` from it.
    - Recommendation: (4). Build (2) now; switch on after the delay is measured, because a few hundredths of a second of unmodelled delay make the update worse than none.

## E. Evidence and reproduction

The evidence currently lives in a temporary scratchpad and may be deleted:
`C:\Users\wujia\AppData\Local\Temp\claude\811161cc45e77424\361814e3-29f3-4444-91df-5008761ff182\scratchpad`

**Enviroment:**
- `rp_ref\rp_irec_reference.py`, `rp_ref\rp_irec_internals.py` (+ `.json`): RocketPy 1.13.0 references.
- `cmp_env_rocketpy.m`, `diag_env.m`, `diag_cd.m`, `sim_env.m`, `run_existing_checks.m`.
- `evidence\enviroment_rocketpy_checks.csv`, `evidence\derivative_comparison.csv`, `evidence\enviroment_vs_rocketpy.png`, `evidence\enviroment_sim60.png`, `evidence\sim_env_60s.mat`.

**Sensors:**
- Tracked since 2026-11-30: `Navigation/tests/checkSensors.m` supersedes the scratch harness below. Batch A before/after runs (`checkSensors` baseline JSON, `flight_metrics.m` with `before.mat`/`after.mat`) are in the session scratchpad `C:\Users\wujia\AppData\Local\Temp\claude\1d31a65c17dd3683\26bb5f33-98ae-496f-afa3-590a8e2e045e\scratchpad\sensors` (temporary).
- `sens_harness.m`: builds `harness\sensHarness.slx` (a scratch copy of the Sensors subsystem driven by From Workspace truth) and runs the checks.
- `sens_followup.m`: commented-block scan; corrected baro pink-noise check (5.06 Pa vs 5 Pa, PASS).
- `evidence\sensors_checks.txt`, `evidence\sensors_checks.mat`, `evidence\sensors_checks.png`, `evidence\sensors_gnss_stats.mat`.
- Fixed seeds as configured in `sensorSettings.m` (IMU 1101–4301 by sensor/axis/kind; GNSS 5101–5401).

**Navigation:**
- `nav_isolated.m`: extracts the embedded MEKF, LLA/NED and magnetic block code into `blockcode_nav\` and runs convention, finite-difference Jacobian, Phi, strapdown and reference-model checks (results in `evidence\nav_isolated.mat`).
- `nav_fullsim.m`: whole-model run, StopTime 350 s, via `SimulationInput` and `LoggingSpecification`; NEES/NIS by phase (results in `evidence\nav_fullsim.mat`, `evidence\nav_fullsim.png`).
- `run_baro_integration.m`: runs the local-only `checkBaroScaleIntegration` on the embedded MEKF source.
**Control:**
- `ctl_isolated.m`: extracts the Control block code into `blockcode_ctl\`; RocketPy v1.13.0 law equivalence, apogee prediction vs truth, MPC grid, flight-enable sequence (results in `evidence\ctl_isolated.mat`).
- `ctl_closedloop.m` and `ctl_analyze.m`: closed-loop runs via temporary InitFcn overrides (results in `evidence\ctl_*.mat`, `evidence\ctl_closedloop.png`).
- `run_ctl_existing.m`, `run_ab_sim_check.m`: local-only Control checks.

**Enviroment addendum (`ISA Pressure to Altitude2`):**
- `isa_block_check.m`: extracts the block code into `blockcode_isa\`; round trip, truth pad pressure, h0 sensitivity and invalid-input checks (console log in `isa_out.txt`).

**Integration:**
- `rp_ref\rp_full_flights.py` (IREC full flight; Calisto with and without airbrakes, using the v1.13.0 docs controller) and `rp_ref\rp_irec_wind.py` (IREC, 8 m/s wind) → `rp_ref\rp_full_flights.json`, `rp_ref\rp_irec_wind.json`.
- `int_compare.m`, `int_wind.m`: Simulink runs in momentum modes 1 and 0 and the comparisons (results in `evidence\int_compare.mat`, `evidence\int_compare.png`, `evidence\int_wind.mat`).

**Performance Analysis:**
- `pa_check.m`: whole-model run with temporary logging; checks output definitions, the attitude metric, the bias reference and time alignment (results in `evidence\pa_check.mat`).

**Actuator:**
- `act_checks.m`: extracts the Actuator block code into `blockcode_act\`; isolated step/clamp/non-finite tests and checks against the Control closed-loop logs (results in `evidence\act_checks.mat`).

**Navigation (accelerometer study):**
- `acc_bias_study.m` with `nav_variant.m`: accelerometer error budget, plus baseline vs in-flight-learning full-flight runs via a temporary InitFcn override (results in `evidence\acc_bias_study.png`, `evidence\nav_variant_baseline.mat`, `evidence\nav_variant_flightlearn.mat`).

**Navigation fix phase (2026-11-30 to 2026-12-01; batch A, NAV-32, -30, -22, -12/-11, -09, -31).** Temporary scratchpad, not in the repository (where to keep it is pending decision 3 in section D):
`C:\Users\wujia\AppData\Local\Temp\claude\ef3eaf5a5464b4c7\26bb5f33-98ae-496f-afa3-590a8e2e045e\scratchpad\nav`
- `nav_fullsim2.m`: single-seed whole-model run (StopTime 350 s) with NEES/NIS by phase; driven per batch by `run_nav.m`, `run_nav13.m`, `run_navA.m`, `run_navB1.m`, `run_navB1v.m`, `run_navB2.m`, `run_navB3.m`, `run_navB4.m`, `run_navB4b.m`, `run_navB56.m` (console logs in the matching `.txt`; results in `evidence\`).
- `mc_nees.m`: the 10-run Monte Carlo NEES harness used to tune NAV-12/-11 and σ_a and to assess NAV-09 (driven by `run_b56.m`, `run_b56c.m`, `run_b4mc.m`; results `b56*_*.mat`, `b4mc_*.mat` and `.txt`). It is the scratch tool that NAV-17 would turn into a tracked check.
- `pad_diag.m` (+ `pad_diag.txt`): the pad-alignment diagnosis (onboard field degree 3 vs 13, tilt vs heading).
- `edit_mekf_*.m`, `edit_launch_*.m`: the scripted block-code edits of each batch; `mekf_*.m`: snapshots of the MEKF block code; `checks*\`: `checkNavigation` outputs per batch.
- `legacy_init.m`, `run_legacy.m`: the NAV-31 check of `Navigation.slx` without the personal-toolkit lines.

**NAV-10 (2026-12-01).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\ef3eaf5a5464b4c7\36920189-1f13-4772-b703-f0daacb3de2e\scratchpad\nav10`
- `nav10_tilt.m`: the gate/injected-error study (results `nav10_*.mat`, pre-edit copies `nav10_*_before.mat`, log `nav10.txt`); `compare_nav10.m`: the bit-identity comparison (`compare.txt`).
- `edit_nav10.m`: the block edit; `mekf_nav10.m`: the MEKF code after it; `checks\navigation-checks.json`: the `checkNavigation` result.
- `nav_padend.m`: the pad-end study (results `padend_<profile>_<case>.mat`, log `padend.txt`).
- `mc_padend.m` (copy of `mc_nees.m` plus pad-end metrics) and `run_padmc.m`: the pad-end Monte Carlo (results `padmc_stressed.mat`, `padmc_calibrated.mat`, logs `padmc_*.txt`; campaign plans in `mc_plan\`).

**NAV-18 (2026-12-01/02).** Tracked: `functions/aux_MEKF/navCalibrationCorrect.m`, `navCalibrationIdentity.m`, `functions/aux_Calibration/imuNavigationCalibration.m`, `imuSimulatedBenchCalibration.m`, `settings/navCalibrationSettings.m`, `tests/baselines/navigation-montecarlo-stressed-simulated.json`. Scratch (temporary) `...\scratchpad\nav18\`: `edit_nav18.m` (block insertion), `map_routing.m`, `repro_case.m` (the seed-overflow reproduction), logs `checknav*.txt`, `mc2_*.txt` (default path vs baselines), `mc3_simulated.txt` (uncertainties alone: boost overconfident), `mc4_simulated.txt` (floored budget, baseline run); the unvalidated first baseline is kept there as `navigation-montecarlo-stressed-simulated.json`.

**NAV-18 / SEN-22 magnetometer log path (2026-12-02).** Tracked: the tools and `tests/checkImuCalibration.m` group I. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\ef3eaf5a5464b4c7\e5962196-a56c-401e-a7c1-e0519fee8214\scratchpad\t10`: `checkimu1.txt`, `checkimu2.txt`, `checks2\imu-calibration-checks.json`; `simcal_bitid.m` with the committed tools extracted to `old\` (the `'simulated'` calibration comparison); `checknav.txt`.

**NAV-34 phase-tuning oracle study (2026-12-07).** Nothing tracked changed. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\230337080447\scratchpad\oracle`:
- `extract_mekf.m` → `oracle_mekf.m` (the MEKF block code, read-only); `capture_oracle.m` (flies the Monte Carlo plan of `checkNavigationMonteCarlo`, logs the 25 MEKF inputs found from the model, the truth and the logged estimates), `run_cap_stressed.m`, `run_cap_calibrated.m`, `launch_caps.sh` → `cap_stressed\`, `cap_calibrated\` (20 runs each, 53 s per run); `smoke\run_01.mat` (one run with the feedback signals kept).
- `prep_run.m`, `hold_to.m`, `replay_core.m` (per-phase multipliers, checkpoint at ignition), `oracle_metrics.m` (the `checkNavigationMonteCarlo` metrics plus boost RMS); `validate_replay.m`, `validate2.m` (logs `validate.log`, `validate2.log`: the replay checks and the MEX build, which is 10× slower than plain MATLAB because of struct marshaling).
- `sweep_job.m` with `run_job_*.m`, `launch_jobs.sh`, `launch_jobs2.sh` → `res_stage1a.mat`, `res_stage1b.mat`, `res_stage1c.mat`, `res_global.mat`, `res_phase.mat`, `res_global2.mat`, `res_phase2.mat` (logs `job_*.log`); `combine_stage1.m`, `combine_descent.m` → `combine_all.log`, `combine_descent.mat` (the tables above and the bootstrap). `sweep_oracle.m` (a `parfor` version) was abandoned: the Parallel Computing Toolbox is licensed but not installed (`gcp` undefined).

**NAV-34 flight phase block, step 1 (2026-12-07).** Tracked: the model, `tests/checkFlightPhase.m`, README. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\514443374435\scratchpad\fsm`:
- `flight_phase_code.m`, `flight_enable_code.m` (the two block scripts as inserted); `oldFlightEnable.m`, `newFlightPhase.m`, `newFlightEnable.m`, `equiv_offline.m`, `equiv_random.m` (offline equivalence; the previous code is from `charts\Control_Flight_enable.m`).
- `build_stage1.m` (adds the Flight Phase block and the Navigation output), `build_stage2.m` (rewires Control), `stage1.slx` (the model after stage 1), `old.slx` (HEAD), `cmp_models.m`.
- `bitid.m` with `bitid_stage1.log`, `bitid_stage2.log`, `bitid_stage1.mat`, `bitid_stage2.mat` (previous against new model, 11 configurations, every logged signal); `probe_ab.m` (deployment and apogee per mode), `probe_block.m`, `list_pos.m`.
- `chk1.log`, `chk2.log` (`checkFlightPhase`), `chk_nav.log` (`checkNavigation`), `mc.log` and `mc_out\navigation-montecarlo-checks.json` (`checkNavigationMonteCarlo`).
Pitfall: base-workspace selectors persist between runs in one MATLAB session; the Calisto cases need `clear RocketScenario RocketCdLookupSource` before `RocketParameterSet='calisto'` (otherwise `rocketCdLookupSettings` asserts that IREC is selected).

**NAV-34 phase times in the Monte Carlo, step 2 (2026-12-07).** Tracked: `tests/checkNavigationMonteCarlo.m`. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\514443374435\scratchpad\fsm`: `edit_mc.py` (the edit of the check), `mc_test.log` (2 runs, stressed), `mc30_stressed.log`, `mc30_calibrated.log` with `mc30\stressed\` and `mc30\calibrated\` (`navigation-montecarlo-checks.json`, 30 runs each), `mc10.log` with `mc10\` (the default campaign, both profiles).

**NAV-35 prelaunch pad length (2026-12-07).** Nothing tracked changed. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\514443374435\scratchpad\pad`: `padStudy.m` (copy of `checkNavigationMonteCarlo` with the `PadS` option and fixed paths), `val.log` and `val2.log` (pad 50 reproduction: with the weather rebuild up to 13 % off, without it 0), `p30\`, `p20\`, `p10\` (10 runs per profile, `navigation-montecarlo-checks.json`), `pads.log`, `p20n30\` and `p20n30.log` (30 runs per profile at 20 s); the timing probes `tim.log`, `tim2.log`, `tim3.log`, `tim4.log` (with the MATLAB profile), `acc.log` (accelerator mode), `tun.log` (tunable parameters), `t50.log` and `diff.log` (variables that differ between cases; `padStudy.m` prints `timing` and `DIFF` lines and takes the options `Mode` and `Tunable`); the 50 s reference is `fsm\mc30\*\navigation-montecarlo-checks.json`. The R1 rows of these logs fail against the pad-50 baselines by design. Second round (initialization time), scratch `C:\Users\wujia\AppData\Local\Temp\claude\s\514443374435\scratchpad\init`: `initProbe.m` (timing and new cache files per case, with variable swaps between cases; `s1.log`, `s2.log`), `inspectCharts.m` (parameter data of the 30 charts; `charts.log`), `protoTunable.m` (builds `proto\NRPtun.slx`, flies cases 1-3 on both models and compares every logged signal; `proto1.log`), `bitidTun.m` (the 11 flights; `bitid.log`), `tunStudy.m` (the Monte Carlo check on the copy; `tun30.log`, `tun30\navigation-montecarlo-checks.json`), `edit_ledger4.py` (the ledger edit of the findings); then `applyTunable.m` (the edit of the repository model), `cmpHead.m` (structure against the committed model), `bitidHead.m` (the 11 flights), `launch_verify.sh`, the logs `apply.log`, `verifyA.log`, `verifyB.log` and `mcdefault\`, `head\headModel.slx` (the committed model, abbba4b), `edit_ledger5.py`; then for the 20 s default `runChecks.m` and `runPadCompare.m` (the check runners), `launch_pad20.sh`, `launch_cmp.sh`, the logs `padA.log`, `padB.log`, `cmp20.log` and `cmp50.log` (the four failing checks at 20 s and at the committed 50 s; `headnav\` is the committed tree), `nominalTimes.m` and `nom20.log`, `mc20\` and `mc20sim\` (the baseline-writing campaigns), `scanTemp.m` and `scantemp.log` (no temperature in the Sensors subsystem), `edit_ledger6.py` and `edit_ledger7.py` (these edits).

**NAV-34 global retune, fresh-seed, descent and interference test (2026-12-08).** Nothing tracked changed. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\241008023044\scratchpad\d17`: `make_proto17.m` → `NRP17.slx` (the scratch model: multipliers on σ_mag, σ_g and the NIS limit for pad and flight, and a magnetometer fault window; the repository model is never saved), `mkcfg.m` (configurations), `mc17.m` (the Monte Carlo harness, written from the metric definitions of `checkNavigationMonteCarlo`; a draw's noise seeds all come from `options.Seed`, here 20261208), `pilot17.m` with `pilot_repo.*`, `pilot_proto.*` and `pilotF_*` (bit-identity and fault sanity), `job1.m` (stage 1a → `p1a_calibrated.*`, `p1a_stressed.*`), `job2.m` (stage 2 → `p2_<profile>_<fault>.*`; it stalled once, in the stressed 20 µT cell, with MATLAB idle for 50 min and about 0.5 GB of free RAM, and was stopped; `job23.m` reran the two missing cells and then stage 1b), `job3.m` (the stage 1b settings, run through `job23.m` → `p1b_<profile>.*`), the analyses `analyze17.py` → `analysis_1a.txt`, `analyze_p2.py` → `analysis_p2.txt`, `analyze_1b.py` → `analysis_1b.txt`, logs `job1.log`, `job2.log`, `job23.log`, and `mekf_current.m` (the MEKF code at f5c2b06 used as the reference). Python with the `.rp-env` interpreter, `-I`.

**NAV-34 step 3 design, barometer apogee detectors (2026-12-08).** Nothing tracked changed. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\203333752605\scratchpad\baro_apogee`: `run_flights.m` (20 flights, seeds 7000 + 10k + 1..3 for `Sensor.Baro.Noise.Brown/White/Pink`, passed with `setVariable('Sensor',S)`; logs `Sensors` output 3 as `PressMeas`, the truth and the flight phase; the model is loaded and never saved; `Simulink.fileGenControl` keeps `slprj` in `cache\`) → `flights.mat`, `run_flights.log`; `analyse.m` (boxcar sweep, windows 0.1, 0.25, 0.5, 1 s, drops 0.5 to 5 m; ISA altitude referenced to the mean pad pressure) → `analyse.log`; `kf_analyse.m` (2-state and 3-state Kalman detectors against the boxcar, with and without the 5 kPa, 0.3 s spike 10 s before apogee, with and without an innovation gate) → `kf_analyse.log`.

**NAV-34 step 3, the published apogee detector (2026-12-08, later).** Nothing tracked changed. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\606042229952\scratchpad\ada`: `ada_flights.m` (the 20 flights of the entry above, same seeds and logging; checks the model SHA-256 before and after) → `ada_flights.mat`, `ada_flights.log`; `ada_analyse.m` (boxcar reference, ADA as printed and variants, 2-of-3 vote, 5 kPa spike) → the table in section B3 NAV-34; `ada_check.m` (noise-free input, arming at liftoff, truth speed at the flag). Source report: the GNC appendix of the 2025 EuRoC report (Appendix O.3, image-only PDF), kept outside the repository.

**ENV-08 field-model comparison (2026-12-08).** Nothing tracked changed. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\158802564070\scratchpad\magcmp`: `magcmp.m` (loads the model without saving it, writes the `Navigation/Magnetic Field Model` block code to `magcmp_onboard.m`, evaluates it with `IGRF13.m` against `wrldmagm` WMM2025 and `igrfmagm` IGRF-14 at both pads and pad + 3.5 km, on 2026-12-08 and from 2025.0 to 2030.0, and checks the model's SHA-256 is unchanged); `env08split.m` (the table against `igrfmagm` IGRF-13 at 2020.0, per component, at both pads and at height 0) → `magcmp.log`.

**SEN-06 static-port study (2026-12-08).** Nothing tracked changed. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\340134229406\scratchpad\sen06`:
- Study 1: `make_proto06.m` → `NRP06.slx` (the `SEN06_port` block; the repository model is loaded, never saved, and its SHA-256 is checked), `mkcfg06.m`, `mc06.m` (paired Monte Carlo harness and metrics), `pilot06.m` (`pilot06.log`: bit-identity and injection checks), `job06.m` (`job06.log`) → `c06_calibrated.mat/.csv`, `c06_stressed.mat/.csv`; `analyze06.py`; `plot06.m` → `sen06_series_calibrated_run1.png`, `sen06_series_stressed_run1.png`; `inspect1.m`, `inspect2.m`, `inspect3.m` (model wiring).
- Study 2: `make_proto06m.m` → `NRP06M.slx` and `mekf06m.m` (the MEKF block code with the mitigation fields, renamed for the replay), `mkcfg06m.m`, `mc06m.m` (adds the input capture), `pilot06m.m` (`pilot06m.log`, `pilot06m_rep.log`), `check_branch06.m`, `job06m_cap.m` → `caps\` (40 capture files), `replay06.m`, `job06m_rep.m` → `rep06_calibrated.mat/.csv`, `rep06_stressed.mat/.csv` (logs `job06m_cap.log`, `job06m_rep_cal.log`, `job06m_rep_str.log`), `run06m.sh`; `xcheck06m.py` (replay against study 1), `analyze06m.py` → `analysis06m.txt`, `peek06m.py`; `plot06m.m` → `sen06_mitigations_summary.png`, `sen06_mitigations_series_stressed_run1.png`.
- Cp estimate: `..\cp\slender_cp.py` (run with `.rp-env\Scripts\python.exe -I`). Ledger edit: `ledger\apply_ledger.py`, `ledger\sen06_section.md`, `ledger\sen06_evidence.md`, `ledger\ledger_before.md`.
Pitfall: the logged Navigation altitude (Navigation output 3) is `h0 - Down`, not `-Down`; a replay must add `h0`.

**CTL-04 control-law study and mode 5 (2026-12-08).** Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\606042229952\scratchpad\ctl`: harness `ctl_nominal.m`, `ctl_onboard.m`, `ctl_accel.m`, `ctl_predict.m`, `ctl_curves.m`, `ctl_boost.m`, `ctl_plantstep.m`, `ctl_nav.m`, `ctl_coast.m`, `ctl_campaign.m`, `ctl_analyse.m`; campaigns `ctl_job.m` → `resA.mat`, `resB.mat` (30 runs, 3 configurations, 9 laws), `ctl_job2.m` → `resW.mat`, `resS.mat` (airbrake drag ×0.7 and ×1.3), `ctl_job3.m` → `resN.mat`; model edit `edit_ctl04.m` (code after it: `Flight_enable_new.m`, `Airbrake_guidance_new.m`), comparison with HEAD `cmp_ctl04.m`, checks `run_checks.m` → `checks.log`, whole-model Monte Carlo `run_calisto_mc.m` → `calisto_mc.log`, `calisto_mc.mat`, `mc_off/`, `mc_mode4/`, `mc_mode5/`. Source of the law: section 3.7.5.2 of the 2025 EuRoC report (a PDF kept outside the repository). The C++ export is tracked (`Navigation/cpp/`, `tests/checkAirbrakeCurvesExport.m`); its grid-size comparison was run interactively (401, 201, 101 points).

**Enviroment re-check, ENV-02 and ENV-03 (2026-12-09).** Tracked: `tests/checkRocketCdControl.m`, `tests/checkIrecConfiguration.m`, `tests/checkRocketAirbrakesCd.m`, `tests/references/` (README, two generators, three outputs), `.gitignore`, the two dataset READMEs, the comment of `settings/airbrakeLQRSettings.m`. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\376400657869\scratchpad\env`: `run_env_checks.m` (the 16 checks without the model, reports in `out1\`, `summary.txt`, `log.txt`), `env02\` (the probe copy of `checkRocketCdControl` and the repository run `out-repo\`), `probe_irec.m` (truth attitude against `q0`, and the 11 invalid inputs one by one), `out2\` and `out3\` (`checkIrecConfiguration` before and after the two assertion fixes), `slx\` (the model's XML, read for the callbacks). ENV-04 (same folder): `probe_env04.m` (the failing load from the repository root), `edit_env04.m` and `edit_env04b.m` (the scripted PostLoadFcn edits; final text in `postload_new.txt`), `cmp\` (the unzipped committed and edited models, diffed), `probe_env04_load.m` with `probe_env04_load2.log` (seven load cases), `verify_env04.m` with `verify_env04.log` and `mc_env04\` (the root simulation and the Monte Carlo check). ENV-11 and ENV-24 (same folder): `probe_env11.m`, `probe_env11b.m` and `probe_env11.log` (read-only inventory), `blocks\` (the Enviroment block code before the edit), `edit_env11.m` with `edit_env11.log`, `Rocket_step_before.m`/`_after.m` and `Rocket_force_truth_before.m`/`_after.m`, `NRPhead.slx` (the model at `e5d6eda`) and `NRPstage1.slx` (after ENV-11), `cmp_env11.m` with `cmp_env11.log` and `cmp_env24.log`, `edit_env24.m` with `edit_env24.log`, `verify_env11.m` with `verify_env11.log`, `verify_env24.log`, `mc_env11\` and `mc_env24\`. ENV-05 and ENV-06 (same folder): `env05_check.py` (the four RocketPy measurements), `mc_env06.m` with `mc_env06.log`, `mc_env06_results.csv` and the campaign folder `mc_env06_campaign\` (manifest, samples, results, summary). ENV-18 (same folder): `wind18.m` (the paired wind-case harness; `Modes` −1 = airbrake off), `analyze18.py`, results `wind18_irec.csv`, `wind18_calisto.csv` (RocketPy airbrake table), `wind18_calisto_off.csv`, `wind18_calisto_canario.csv` (the default `canario` table, saturated), logs `wind18.log`, `wind18_calisto2.log`, `wind18_calisto_off.log`, and `probe_calisto.m` (one InitFcn flight per Cd source). ENV-18 option 2 (same folder): `forecast\now.json` and `forecast\hist.json` (the live and historical endpoint probes), `freeze18.m` (froze the six snapshots), `out18\` (snapshot, forecast and weather check reports), `snap18.m` and `snap18ref.m` with `run_snap_calisto.m` and `run_snap_ref.m` (flights on the snapshots and on the standard atmosphere), results `snap18_irec.csv`, `snap18_calisto.csv`, `snap18_ref_irec.csv`, `snap18_ref_calisto.csv`, logs `snap18.log`, `snap18_calisto.log`, `mc_env18\` (the Monte Carlo regression), `readme_env18.py` (the root README edit).

**ENV-12 and ENV-17, descent and touchdown (2026-12-09/10).** Tracked (2026-12-10): `functions/aux_Rocket/rocketPlantLoads.m`, `rocketPlantStep.m`, `rocketPlantValidateConfig.m`, `settings/rocketPlantSettings.m`, `tests/checkRocketPlant.m` (`finiteDeployment`, new `groundImpact`), `settings/mandioca_2024/README.md`, `.claude/agents/flight-sim-analyst.md`. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\555855260137\scratchpad\env17`:
- Study: `land17.m` (whole flights to ignition + 420 s, model loaded and never saved; options `RocketOverride` and `ShadowPath`; per-run MAT logs of truth, IMU, Navigation, NEES, flight phase and gate logs), `run_batch.m` → `land17_<vehicle>_<profile>.mat` (logs `batch_irec.log`, `batch_calisto.log`); `analyze17.m`, `run_an.m`, `run_an_vehicle.m` → `an_irec.csv`, `an_calisto.csv`, log `an_both.log`; `export17.m` and `rp_descent17.py` (RocketPy's `u_dot_parachute` from the plant's drogue state; `.rp-env` Python with `-I`) → `rp_irec.json`, `rp_calisto.json`; `probe_mainrate.m` (the vertical-wind decomposition); `plot17.m`, `plotcmp17.m` → `fig_irec_*.png`, `fig_calisto_stressed_d0.png`, `fig_touchdown_cmp_*.png`.
- Prototype: `shadow10\`, `shadow30\` (the two plant files), `unit_shadow.m`, `run_shadow.m` → `land17s10_irec_*.mat`, `land17s30_irec_*.mat`; `cmp17.m` → `cmp17.log`.
- Implementation checks: `run_checks.m` → `run_checks.log` and `check_out\` (`checkRocketPlant`, `checkNavigationMonteCarlo`); `run_verify_land.m` → `land17v_*.mat`, `run_verify_land.log`; `cmp_identity.m` (exact comparison of the logged arrays); `rp_vdef_irec.json`, `rp_vdef_calisto.json`, `an_vdef.csv` (the new defaults); `debug_impact.m` (the last-substep overshoot).
Pitfall: `rocketPlantMain.m` re-adds the repository folders on top of the path, so a shadow folder must be added after it.

**ENV-15 and ENV-13, thrust misalignment and turbulence (2026-12-10).** Tracked: `functions/aux_Rocket/rocketWeatherTurbulence.m`, `rocketWeatherTurbulenceAt.m`, `rocketWeatherWind.m`, `rocketWeatherValidateConfig.m`, `functions/aux_MonteCarlo/rocketMonteCarloSample.m`, `runRocketMonteCarlo.m`, `rocketPlantMain.m`, `settings/weatherSettings.m`, `settings/rocketMonteCarloSettings.m`, `tests/checkRocketDispersionOptions.m`, the root `README.md`. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\555855260137\scratchpad\env1513`: `dryden13.m` and `test_dryden.m` (the prototype field and its statistics), `env1513.m` (paired cases per draw, run-time overrides; also the cases `repoDryL` and `mcMis010` through the repository code), `run1513.m` → `e1513_irec.csv`, `e1513_calisto.csv` (logs `e1513_irec.log`, `e1513_calisto.log`), `analyze1513.py`; implementation checks `run_checksA.m` → `checksA.log`, `checksA\`, `checksA2\` (the rerun of the new check), `run_checksB.m` → `checksB.log`, `checksB\`; `run_verify1513.m` → `v1513_irec.csv`, `v1513.log`. Source: Le et al. 2021, read from the publisher's PDF; the MathWorks Dryden page.

**CTL-09, `checkRocketAirbrakeSimulation` (2026-12-10).** Tracked: `tests/checkRocketAirbrakeSimulation.m`. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\950167380297\scratchpad\ab`: `run_probe.m` with `probe.log` (the check as is, the flag probe `probe_flags.m` on IREC, generic and Calisto, and the scratch copies `chkGeneric.m` and `chkCalisto.m` written by `make_copies.py`; the passing generic report in `outC\`); `run_bisect.m` with `bisect_c19c87f.log` and `bisect_2eafa52.log` (the check on `git archive` copies `tree_c19c87f\` and `tree_2eafa52\`); `run_verify.m` with `verify.log` (the ported check, the selector restore and the reference sensitivity; report, MAT file and figure in `outV\`); `run_mc.m` with `mc.log` and `mc_out\` (`checkNavigationMonteCarlo`). These runs rewrote the tracked `RocketPlant/weather/open-meteo-forecast.mat` (2858 → 2860 bytes; which run and why was not traced); it was restored with `git checkout`.

**ENV-08, magnetic field model (2026-12-10).** Tracked: `settings/environment/IGRF14.m` (new, generated), `settings/environment/magneticFieldSettings.m` (new), `functions/aux_math/magneticFieldIgrf.m` (new), `rocketPlantMain.m`, `settings/rocketMonteCarloSettings.m`, `functions/aux_MonteCarlo/rocketMonteCarloSample.m`, `RocketPlant/NavigationRocketPlant.slx` (both field charts, five Constants, `Magnetic_anomaly`), `tests/checkMagneticField.m` (new), `tests/checkRocketDispersionOptions.m`, `tests/checkNavigation.m` (R1, M), `tests/baselines/navigation-montecarlo-{stressed,calibrated,stressed-simulated}.json`, the root `README.md`. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\144500092762\scratchpad\env08`: `download\igrf14coeffs.txt` (the official table, SHA-256 above), `make_igrf14.py` (the generator), `validate08.m` (against `igrfmagm`), `edit_env08.m` (the model edit; `truth_chart_before.m`, `onboard_chart_before.m`, `*_after.m`), `old.slx`, `checks.log`, `mc_seq.log`, `mc_*.mat`, `mc_noanom.m` (anomaly-off rerun, `noanom\`), `oldbase\` (the ENV-09 baselines), `readme_env08.py`. Source of the anomaly σ: NOAA NCEI, https://www.ncei.noaa.gov/products/world-magnetic-model/accuracy-limitations-error-model (Table 3).

**ENV-09, latitude/longitude conversion (2026-12-10).** Tracked: `functions/aux_math/neuToLlaExact.m` (new), `gnssNeuToLla.m`, `gnssLlaToNed.m` (comment), `RocketPlant/NavigationRocketPlant.slx` (chart `Enviroment/NEU to LLA`), `tests/checkSensors.m` (G10, G13), `tests/checkNavigation.m` (C4), `tests/baselines/navigation-montecarlo-{stressed,calibrated,stressed-simulated}.json`. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\144500092762\scratchpad\env09`: `validate09.m` (against `ecef2lla`), `edit_env09.m` (the model edit; `neu2lla_old.m`, `neu2lla_new.m`), `cmp_models.m`, `old.slx` (the model at `HEAD`), `env10_baselines\` (the ENV-10 baselines, before this rewrite), `checks.log`, `mc_seq.log`, `mc_*.mat`; the size table and the RocketPy comparison were computed inline (exact ECEF conversion in Python; RocketPy `inverted_haversine`).

**ENV-10, rail exit (2026-12-10).** Tracked: `functions/aux_Rocket/rocketPlantStep.m`, `tests/checkRocketPlant.m`, `tests/baselines/navigation-montecarlo-{stressed,calibrated,stressed-simulated}.json`. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\s\144500092762\scratchpad\env10`: `rocketPlantStepLoc.m` (the prototype; with `RailExitLocalize` absent it is the previous code), `env10fly.m`, `env10setup.m`, `env10smoke.m`, `env10campaign.m` → `e10_irec.csv`, `e10_calisto.csv` (logs `irec.log`, `calisto.log`), `analyze10.py`; `rp_rail.py` → `rp_rail.json` (RocketPy 1.13.0) and `env10rp.m` → `e10_rp_matlab.csv`; `env10repo.m` (repository code against the prototype); `oldstep\rocketPlantStep.m` (the previous file, for the negative test) and `railexit_fixture.m`; `arch_75c6f48`, `arch_c1858df`, `arch_HEAD` (`git archive` copies used to date the `checkRocketCdControl` failure; `arch_HEAD` has `MainReplacesDrogue = 0`); `run_checks.m` → `checksA.log`, `checksB.log`; `run_checks2.m` → `checksB2.log`; `mc_seq.m` → `mc_seq.log`, `mc_*.mat`; `mc_compare.m`.

**NAV-24 fault detection (2026-12-02).** Tracked: the MEKF block, `settings/mekfSettings.m`, `settings/sensorSettings.m`, `tests/checkNavigation.m` group F, `tests/checkNavigationMonteCarlo.m` G1, `docs/imu-calibration-procedure.md` T11. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\ef3eaf5a5464b4c7\e5962196-a56c-401e-a7c1-e0519fee8214\scratchpad\nav24`:
- `make_proto24.m` → `NRP24.slx` (scratch copy: barometer and magnetometer fault injection, magnetometer NIS and magnitude diagnostics, gates with timeout, soft and mask options behind extra `MEKF` fields; defaults reproduce the repository model, `smoke24.m`); `mc24.m`: the harness (same draws as `checkNavigationMonteCarlo`, per-run time series).
- Nominal statistics: `run_nom_*.m` → `nom_stressed.mat`, `nom_calibrated.mat` (logs `nom_*.txt`), `ana_nom.m` → `ana_nom.txt`.
- Fault matrix: `run_faults.m`, `run_faults2.m` → `faults\*.mat` (logs `faults_A.txt` … `faults_D.txt`), `ana_faults.m` → `ana_faults_cal.txt`, `ana_faults_mag.txt`; `dig24.m` (time series of selected cases).
- GNSS dynamics-limit scenario: `run_dyn.m` → `dyn_stressed.mat`, `dyn_calibrated.mat` (logs `dyn_*.txt`).
- Repository edit: `edit_nav24.m` (MEKF code before/after `mekf_before_nav24.m`, `mekf_after_nav24.m`), `cmp_models.m` (chart code, blocks and parameters against the committed model); `checknav.txt` (`checkNavigation`); `mc_none.txt`, `mc_sim.txt` and `mc_none\`, `mc_sim\` (`checkNavigationMonteCarlo` against the baselines).

**ENV-01 momentum model study and switch (2026-12-02/03).** The study changed nothing tracked; the switch's tracked files are listed in section A (ENV-01, "Implemented"). Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\ef3eaf5a5464b4c7\36d4b215-ecb1-4f39-9cdf-bb1ef0628fe0\scratchpad\env01`:
- Upstream: `pr1196.json`, `pr1196files.json`, `issue1186.json` (GitHub API responses, with the PR patch).
- RocketPy: `patch1196.py` applies the PR #1196 lines to `rp_patched\rocketpy` (a copy of the installed 1.13.0 package); `rp_env01.py` flies IREC calm, 8 m/s crosswind, 8 m/s headwind and Calisto calm in both variants → `rp_stock.json`, `rp_patched.json` (`rp_stock.log`).
- `int_env01.m`: the closed-form checks of `rocketPlantMomentum` and the Simulink ascents in modes 1 and 0 against both references → `int_env01.mat`, log `log_int.txt`.
- `mc_env01.m` (a copy of `checkNavigationMonteCarlo` with a `RocketOverride` option and truth-trajectory metrics; it never writes baselines) and `run_env01.m` → `out_m0\`, `out_m1\` (`navigation-montecarlo-checks.json`), logs `log_m0.txt`, `log_m1.txt`; `paired.py`: per-run comparison of the two campaigns. `find_mm.m`: the model blocks that call `rocketPlantLoads`.
- Implementation (`impl\`): `base_none.txt`, `base_sim.txt` and `base_none\`, `base_sim\` (the baseline rewrite); `nominal_flight.m` → `nominal.txt` (the README numbers, both modes); `old_*.json` (the previous baselines, from `HEAD`); `ver_none.txt`, `ver_sim.txt` and `ver_none\`, `ver_sim\` (the verification against the new baselines).

**NAV-21 rail attitude update (2026-12-02).** Tracked: the MEKF block, `settings/mekfSettings.m`, `rocketPlantMain.m`, `tests/checkNavigation.m` J6 and group H. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\ef3eaf5a5464b4c7\e5962196-a56c-401e-a7c1-e0519fee8214\scratchpad\nav21`: `make_proto21.m` → `NRP21.slx` (`smoke21.m`); `mc21.m` (harness with the pad-end metrics); `run21.m` → `cal_off.mat`, `cal_r050.mat`, `cal_r025.mat`, `str_off.mat`, `str_r050.mat`, `sim_off.mat`, `sim_r050.mat` (logs `run_A.txt`, `run_B.txt`), `sum21.m` → `sum21.txt`; `edit_nav21.m` (MEKF code before/after `mekf_before_nav21.m`, `mekf_after_nav21.m`), `cmp_models.m`; `checknav.txt`; `bitid21.m` → `repo_on.mat` (repository vs prototype); `mc_none.txt`, `mc_sim.txt` and `mc_none\`, `mc_sim\` (default against the baselines).

**NAV-13 transition order (2026-12-02).** Tracked: the MEKF block, `settings/mekfSettings.m`, `tests/checkNavigation.m` P3/P4. Scratch (temporary) `C:\Users\wujia\AppData\Local\Temp\claude\ef3eaf5a5464b4c7\e5962196-a56c-401e-a7c1-e0519fee8214\scratchpad\nav13`: `edit_nav13.m` (MEKF code before/after `mekf_before_nav13.m`, `mekf_after_nav13.m`), `cmp_models.m`; `checknav.txt`; `run_o2.m` → `o2_stressed.mat`, `o2_calibrated.mat`, `o2_stressedsim.mat` (harness `..\nav07r\mc_att.m`, log `o2.txt`), `cmp_o2.m` → `cmp_o2.txt`; `mc_none.txt`, `mc_sim.txt` and `mc_none\`, `mc_sim\` (order 1 against the baselines).

**NAV-17 (2026-12-01).** Tracked: `Navigation/tests/checkNavigationMonteCarlo.m` and `Navigation/tests/baselines/navigation-montecarlo-{stressed,calibrated}.json`; it supersedes the scratch harnesses `mc_nees.m` and `mc_padend.m` for regression. Verification logs (temporary): `...\scratchpad\nav17\` (`smoke.txt`, `base_*.txt`, `cmp_*.txt`).

**NAV-07 follow-up study (2026-12-02).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\ef3eaf5a5464b4c7\e5962196-a56c-401e-a7c1-e0519fee8214\scratchpad\nav07r`
- `mc_att.m`: the Monte Carlo harness with MEKF overrides and the field-axis / perpendicular NEES split; `magBudget.m`: the magnetometer direction budget; `make_proto.m` → `NRP07r.slx` (trapezoidal step behind `MEKF.proto_trap`).
- Drivers `run_s*.m`, `run_c*.m`; results `c0_base.mat` … `c7_g02_mag0106_tau10.mat`; logs `s1.txt` … `s8.txt`, `smoke.txt`; tables `summary_all.txt`, `summary_round2.txt` (`summarize.m`).
- Option 2: `run_d*.m` → `d1_stressed_trap_g10.mat`, `d2_stressed_trap_g05.mat` (log `sA.txt`), `d3_stressedsim_trap_g05.mat` (`sB.txt`); `edit_trap.m` (the repository edit, log `edit_trap.txt`; MEKF code before/after `mekf_before_trap.m`, `mekf_trap.m`); `checknav1.txt`, `checknav2.txt` and `checks1\`, `checks2\` (`checkNavigation`); `run_bitid.m`, `bitid_fix.m`, `bitid.txt` (bit-identity); `mcbase_none.txt`, `mcbase_sim.txt` and `mcbase_*\` (the baseline runs).

**NAV-07 study (2026-12-01).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\ef3eaf5a5464b4c7\36920189-1f13-4772-b703-f0daacb3de2e\scratchpad\nav07`
- `nav07_probe.m`: the probe (cases base, idealMag, idealGyro, noBoard, allIdeal, sigma_g sweep, prototype cases; results `probe_<profile>_<case>.mat`; logs `probe_*.txt`, `proto_*.txt`, `trap_*.txt`).
- `make_proto.m` → `NRP07.slx` (rate-scaled gyro diffusion) and `make_proto2.m` → `NRP07b.slx` (plus trapezoidal step, persistent memory): scratch model copies; the repository model is never saved.
- `edit_nav07b.m`: the option-B block edit (`mekf_nav07b.m`: the code after it); `verify_b.m` (`verify_b.txt`): `checkNavigation` and the bit-identity check with the option off; `run_checknav_c.m` (`checknav_c.txt`): `checkNavigation` with `sigma_g` 0.1.
- In the `nav10` folder: `run_sgmc.m` (results `sgmc_<profile>.mat`, logs `sgmc_*.txt`) and `run_sgctrl.m` (`sgctrl_*`): the `sigma_g` Monte Carlo sweep and its control.

**SEN-21 study (2026-12-10).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\016536511134\scratchpad\sen21`
- `make_nrp21.m` → `NRP21.slx` (the repository model plus To Workspace captures of the MEKF inputs; the repository model is never saved, SHA checked) and `mekf21m.m` (the MEKF block code, function renamed).
- `mc21.m`: capture runs (draws of `checkNavigationMonteCarlo`, seed 20261014; pad 20 s or 50 s through `Rocket.IgnitionTime`, `stationaryTime` and the gust start times), one `caps\cap_<profile>_p<pad>_r<run>.mat` per flight with the 29 baseline metrics.
- `replay21.m`: offline replay with the thermal injection and the MS5611 second-order term; `pilot21.m` (`pilot21.log`): validation against the baseline JSON and Simulink.
- `job21.m` (`job21.log`) → `rep21.mat`, `rep21.csv` (580 replays); `analyze21.m` → `analysis21.txt`; `probe21.m` → `probe21.txt` (body-frame error components and the `gyro_rate_noise_k` probe); `roll21.m` → `roll21.txt` (nose axis, roll flown).
- Datasheets read 2026-12-10: Bosch Sensortec BMI088 (bosch-sensortec.com, `bst-bmi088-ds001.pdf`, revision 1.9) and TE MS5611-01BA03 (te.com, `ENG_DS_MS5611-01BA03_B3.pdf`).
- Implementation (2026-12-11), folder `build`: `edit_files.py` (settings, `rocketPlantMain.m`, Monte Carlo), `edit_sen21.m` (the model edit; log `edit_sen21.log`), `cmp_sen21.m` (comparison with `e5a189a` and compile; `cmp_sen21.log`), `edit_tests.py` (the new checks), `run_bitid.m` (`bitid.log`: the Monte Carlo baselines, `checkNavigation`, `checkRocketDispersionOptions`), `run_cs.m` and `run_on.m` (`on.log`: `checkSensors`), `mc21b.m` and `cmp_on.m` (option on against the study), `readme_sen21.py` (the README rows; `--stage` stages HEAD plus these edits only).

**NAV-27 study and tool (2026-12-11).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\865323718269\scratchpad\nav27`
- `fly27.m`, `analyze27.m`, `diag27.m`: the first prototype (a re-derived linear model; its 10–19 % attitude gap led to the recorded replay).
- `fly27b.m`, `replay27.m`, `mekf27.m`, `shadow\`: the recorded-replay prototype; tables `out_stressed.txt`, `out_calibrated.txt`.
- `tool\run1.log`, `tool\check.log`, `tool\calibrated.log`, `tool\nav-observability.json`, `tool\navigation-observability-checks.json`: runs of the tracked tool and check; `tool\edit_ledger.py`: this ledger edit.

**Realism defaults (2026-12-11, decision 34).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\874530706130\scratchpad\realism`
- `edit_settings.py`, `edit_comments.py`, `edit_tests.py`, `edit_tests2.py`, `edit_tests3.py`, `edit_sampler.py`, `edit_readme.py`, `edit_ledger.py`: every tracked edit.
- `nominal_compare.m` (`nominal_after.log`, `nominal_after.mat`): the nominal IREC flight to landing, both profiles, effects off / one at a time / on.
- `run_mc.m` (`mc_update.log`, `mc_check.log`, `mc_check2.log`): the baseline rewrite and the two reruns; `basediff.py`: means before and after.
- `run_suite.m` (`suite_full.log`, `suite_disp.log`, `suite_rerun.log`): every tracked check.
- `calisto_compare.m` (`calisto.log`, folder `calisto`): the Calisto airbrake flight, effects off / one at a time / on.

**Temperature offset 10 K and the review-summary probes (2026-12-13).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\407961355082\scratchpad\rs`
- `job_rs.m` (`job_rs.log`, folder `out`): the late Monte Carlo draws of the three profiles (`draws.json`: stressed and calibrated share every draw; simulated calibration differs in misalignment, turbulence seed, field anomaly and temperature in all 10 runs); `checkNavigationMonteCarlo` at 10 K (R1 fails) and, through `checkNavMC20.m`, at 20 K (passes); simulated calibration with the current sampler and with the calibration seed on its own Threefry substream (`shadow/rocketMonteCarloSample.m`, run ID + 1000000).
- `job_baselines10.m` (`job_baselines10.log`, folder `out10`): the baseline rewrite at 10 K, the rerun and the two checks; the 20 K baselines are kept there as `navigation-montecarlo-*.json`.
- `pdf/rr.txt`, `pdf/dteg.txt`: text of the IREC 2027 Rules and Requirements and Design, Test and Evaluation Guide, revision P1.

**INT-08 and INT-09: one random stream per effect (2026-12-13).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\245958748112\scratchpad\int09`
- `job1.m` (`job1.log`): `checkRocketDispersionOptions` (9 PASS) and the Sobol dimensions used (71).
- `job3.m` (`job3.log`, folder `old` = the HEAD sampler): the new check against the old sampler (fails as expected).
- `job2.m` (`job2.log`): the three baselines rewritten and rerun; `compare.py`: means and per-run values, earlier draws against the new ones (the earlier baselines are in git at `141d2e6`).
- `job7.m` (`job7.log`): INT-12, `checkRocketDispersionOptions` with `campaignSummary` (10 PASS) and the two derived configurations.
- `job5.m` (`job5.log`) and `job6.m` (`job6.log`): decision 22, IREC in mode 5: `checkIrecConfiguration`, `checkNavigationMonteCarlo` `stressed` (R1 = 0) and the nominal flight in mode 5 against mode 4 (41 of 41 outputs identical).
- `job4.m` (`job4.log`) and `job1b.log`: the baselines and `checkRocketDispersionOptions` rerun on the final sampler (Sobol replicate in the substream index): R1 = 0, 9 PASS.

**INT-10: documented presets against the initialized settings (2026-12-14).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\703262051549\scratchpad\int10`
- `run1.log`: the first run of `checkDocumentedPresets` before the guide fixes (79 of 84 claims).
- `run2.log`, `run3.log` and `documented-presets-checks.json`: the runs after the fixes (102 of 102); `run3.log` also confirms that the base workspace and the path are unchanged.
- folder `mut`: the scratch copy used for the mutation test (README passage and `Sensor.Thermal.OffsetK` changed; 7 claims fail).

**ACT-05, PA-16, PA-04 (2026-12-14).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\058716692345\scratchpad\act05`
- `edit_act05.m` with `actuator_block_old.m` and `actuator_block_new.m`: the scripted model edit; `cmp_models.m` and `old.slx` (the `HEAD` model): the block-by-block comparison.
- `job_act05.m` (`job_act05.log`, `flight_once.m`, folder `head` = a `git archive` of `HEAD`): the Calisto airbrake flight from `HEAD` and from the working tree (difference 0) and `checkAirbrakeActuator` (8 PASS; `report/airbrake-actuator-checks.json`).
- `job_mc.m` (`job_mc.log`, folder `mc2`): the 3-run Monte Carlo trial with the new columns (`results.csv`, `samples.csv` for the weather draws).
- `job_checks.m` (`job_checks.log`): `checkDocumentedPresets`, `checkIrecConfiguration`, `checkRocketDispersionOptions`, `checkPostFlightAnalysis` (13 PASS, 0 FAIL, 11 INFO; folder `postflight`), `checkNavigationMonteCarlo` `stressed` (18 PASS, R1 = 0) and `checkRocketPlant`, all passing.
- `weather_probe.m`: the default IREC weather against the standard atmosphere (within 0.05 K).
- `ledger`: the ledger before these edits and the edit scripts.

**PA-01, PA-02, PA-03, PA-07 (2026-12-14).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\262014697324\scratchpad\pa`
- `inspect_pa.m` and `probe_rates.m`: the block and its wiring in both models, and the compiled sample times.
- `edit_pa.m` (with `NavigationErrors.m` and `ImuEffectiveError.m`) and `edit_pa2.m` (the g-sensitivity term): the scripted edits. `NRP_before.slx` is the `HEAD` model and `NRP_edit1.slx` the model after the first edit.
- `bitid_pa.m` (`bitid.log` for the first edit, `jobC.log` for the final model): the block-by-block comparison with `HEAD` and the same flight on both (16 logs, difference 0).
- Folder `run1` (`jobA.m`, `jobB.m`, first edit): `checkPerformanceAnalysis` 13 PASS, `testRocketFlightMetrics` 4 of 4, `checkDocumentedPresets` 102 of 102, `checkNavigationMonteCarlo` `stressed` R1 = 0 and `checkPostFlightAnalysis` 13 PASS.
- `jobC.m` and `jobB.m` (`jobC.log`, `jobB.log`, folder `reports`), final model: `checkPerformanceAnalysis` 14 PASS and `checkPostFlightAnalysis` 13 PASS.
- `probe_pa02.m` (`probe_pa02.log`): the PA-02 decomposition (pad means, coast fits).
- `ledger`: the ledger before these edits and the edit script.

**Sensor temperature off by default (2026-12-14, decision 38).** Temporary scratchpad `C:\Users\wujia\AppData\Local\Temp\claude\s\117764271361\scratchpad\nav07\thermal`:
- `wt`: the git worktree of branch `thermal-off` at `e524c64` with the change (the checks ran there); `edit_thermal.py`: the scripted edits; `mcsettings.patch`: the `rocketMonteCarloSettings.m` change against `HEAD` (the working-tree copy carries another editor's refactor).
- `run_checks.m` (log `run_checks.log`, reports in `reports`): the checks and the baseline rewrite; `edit_ledger38.py` and `review-issues.before38.md`: this ledger edit.

**NAV-07 re-measurement (2026-12-14).** Nothing tracked changed. Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\117764271361\scratchpad\nav07`
- `head`: `git archive` of `e524c64` (the runs used it, not the working tree).
- `mc07.m`: the harness (draws and metrics of `checkNavigationMonteCarlo`, overrides, roll/tilt split, truth roll rate, draw records, 10 Hz series).
- `run_nav07.m` (log `run_nav07.log`): batch 1, 12 attribution cases; `run_nav07b.m` (`run_nav07b.log`): batch 2, 7 cases with `gyro_rate_noise_k` overrides.
- `res\*.mat`: one file per case (metrics `M`, names, draws, series); `ana_nav07.m` → `ana1.txt`, `ana2.txt` (R1 against the baselines, case tables, per-run draws, paired differences).
- `ledger`: the ledger before these edits and the edit script.

**ACT-06 servo dynamics (2026-12-14).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\224257744748\scratchpad\act06`
- `edit_act06.m` (`actuator_block_old.m` → `actuator_block_new_v1.m`) and `edit_act06b.m` (→ `actuator_block_new.m`, trimmed end points): the scripted model edits; `cmp_models.m` and `old.slx` (the `HEAD` model): the block-by-block comparison.
- `job_act06c.m` (`job_act06c.log`, `flight_once.m`, folder `head` = a `git archive` of `4c8a5f0`): the bit-identical Calisto flight, `checkAirbrakeActuator`, `study_act06.m` (`study.mat`: reachable target, modes 5 and 4) and `attribution_act06.m` (`attribution.mat`: saturated brake); `job_check_only.m` (`job_check_only.log`, `report/airbrake-actuator-checks.json`): the check after the S8d tolerance.
- `job_checks.m` (`job_checks.log`): `checkDocumentedPresets`, `checkIrecConfiguration`, `checkRocketDispersionOptions`, `checkNavigationMonteCarlo` `stressed`, `checkRocketAirbrakeSimulation`, `checkRocketPlant`.
- folder `v1`: the same runs on the first version (servo clamped to [0, 1]).
- `ledger`: the ledger before these edits and the edit script.

**PA-09, VAL-02 to VAL-05 and PA-04 rows brought up to `4c8a5f0` (2026-12-14).** Only this ledger changed. Run at `41458d8` in one MATLAB session after `setupRocketGNC;`:
- `runtests('tests/unit/testRocketMonteCarloConfidence.m')`: 19 passed, 0 failed.
- `[~,register] = rocketUncertaintyDatabase(); m = rocketValidationMatrix(register);`: 63 register rows for 45 scales (59 `Assumed`, 3 `Model proxy`, 1 `Literature proxy`); 20 validation IDs (19 `Missing`, `MC` `Software checks only`), every `ValidatedRange` `Unestablished`, no hardware ID, dataset or evidence path filled.
- `rocketMonteCarloAnalyze` on synthetic tables of 10, 71 and 72 completed runs (`MakePlots` false, no export): both ends of the P05 and P95 intervals appear first at 72 runs.
- Static inspection: `rocketMetricStatistics`, `rocketMonteCarloAnalyze`, `rocketMonteCarloCompare`, `rocketUncertaintyDatabase`, `rocketValidationMatrix`, `runRocketMonteCarlo` and `docs/procedures/monte-carlo.md`. The ledger before this edit is in the temporary scratchpad `C:\Users\wujia\AppData\Local\Temp\claude\s\652754429263\scratchpad\ledger`.

**PA-09 landing dispersion ellipses (2026-12-14).** Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\652754429263\scratchpad\pa09`
- `coverage_pa09.m` (with a copy of `rocketLandingEllipses.m` in `fn`): 20 000 Gaussian campaigns per N = 3, 5, 10, 30, 100; coverage of a new landing by the k-σ and prediction ellipses (about 2.5 min in the MCP MATLAB session).
- `job_campaign.m` (`job_campaign.log`, run as `matlab -batch` from a fresh session at `b6ef4ef` plus the uncommitted change, Simulink caches in `cache`): `runRocketMonteCarlo(32)` with default options into `campaign32` (results, manifest, summary), then `rocketMonteCarloAnalyze` with plots into `analysis32`; `analysis32b`: the same analysis after the legend and padded-limits change (ellipse figures identical).
- The independent review's probes: `ell` in the same scratchpad.
- `testRocketMonteCarloConfidence` (23 of 23), `checkcode` and `checkDocumentedPresets` (104 of 104) were run in the MCP MATLAB session after `setupRocketGNC;`.

**PA-09 tail run count (2026-12-14).** This ledger and `docs/procedures/monte-carlo.md` ("Run count for tail statistics", decision 40) changed; `checkDocumentedPresets` 104 of 104 after the guide edit (MCP MATLAB session). The 1/√N check of the runs-needed rule uses `widths.mat` below. Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\652754429263\scratchpad\pa09tail`
- `job_nav100.m` (`job_nav100.log`, `matlab -batch` from a fresh session at `a225bac` after `setupRocketGNC;`): `checkNavigationMonteCarlo` with `Runs` 100, report in `nav100` (`report.mat`, `navigation-montecarlo-checks.json`); 999 s.
- `ranks_pa09.m`: the distribution-free counts, with assertions against Wilks's 59 and 93 runs and Hanson and Beard's Table 1 (852, 1440, 1970, 2473).
- `width_pa09.m` and `sizing_pa09.m` (MCP MATLAB session after `setupRocketGNC;`, about 1 min): Harrell–Davis smoothed quantile functions of the two 100-run full-flight campaigns in `results/monte-carlo` and of `nav100`, 4000 synthetic campaigns per run count from 72 to 2000, widths in `widths.mat`.
- The comparison of runs 1–32 with `scratchpad\pa09\campaign32` (all numeric columns) and of runs 1–10 per profile with `tests/baselines/navigation-montecarlo-*.json` was run in the MCP session. The ledger before this edit: `review-issues.before.md` in the same scratchpad.

### NAV-07 thermal-off evidence

Local artifacts from 2026-12-14 under `results/monte-carlo/` are outside
version control. See the [study and its limits](#nav-07-thermal-off-study).

- `irec-100-thermal-off-20261214-134228/` contains the 100 IREC baseline cases,
  Threefry seed `20261014`, sensor thermal model and spread off, airbrakes off,
  `NavCalibrationSource='none'`. The model changed on disk during the campaign.
  Simulink reported that it could not reload the root model on runs 33–100.
- The archived `NavigationRocketPlant.slx` used for the controls matches
  `4c8a5f0` and the campaign's initial SHA-256
  `ab972215eaa20a7fe22d8f5edb73b38982905490cdd8f9ff62473f7d6f41dc28`.
  `thermal-off-attribution-20261214/` contains `diagnoseAttitude.m`,
  `paired.csv`, `fieldCheck.m` and `magnetic/diagnostics.csv` (column
  `SweepSensorOnly`).
- Rank flights by the average of boost and coast NEES/3. Ranks 5, 15, …, 95
  correspond to IDs 49, 72, 83, 25, 28, 67, 58, 84, 6 and 75. Each run ended
  55 s after ignition, past apogee. All ten baseline replays reproduced both
  NEES and coverage in both phases. All 90 replays had matching attitude and
  covariance timestamps and zero simulation warnings. The directional check
  used the initial local IGRF field expressed in the estimated body frame.

**CTL-15 attitude-control study (2026-12-14/15).** Only this ledger and `docs/theory/attitude-control-study.md` changed. Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\189434521015\scratchpad`
- `attitudeStudy.m`: one nominal IREC flight and finite-difference roll/pitch derivatives along it (MCP MATLAB session, not fresh, at `e7df3f9`). Check: −Lδ·δcant/Lp = 9.8 rad/s against the simulated 9.84 rad/s at burnout.
- `rules`: text extracted with `pdftotext` from the IREC DTEG 2026 V1.1 and EuRoC DTEG v05 PDFs.
- `wt-phase0` (removed after the study): a detached worktree at `e7df3f9`, used because another editor changed `models/NavigationRocketPlant.slx` and ten other files in the main checkout while the first Phase 0 campaign ran (all 180 of its runs failed and were discarded; `phase0-invalid.log`).
- `phase0Run.m` (`phase0.log`, `matlab -batch` from a fresh session in the worktree): `runRocketMonteCarlo(60)` three times with `NominalVariables` differing only in `Rocket.FinCant` (0, 0.5, 1.0°, aero rebuilt), seed 20261014, `FlightDurationS` 32, run files saved; 0 of 180 failed. `phase0Analyze.m` (`phase0analyze2.log`): the metrics and paired differences of the study, section 9.
- `dampRun.m` (`damp.log`, fresh `matlab -batch` in the same worktree): a scratch ideal damper added to the worktree's `rocketPlantLoads.m` only (fields `IdealDampZeta`, `IdealDampC` 0.14, `IdealDampMaxNm` 1e9), three 60-run campaigns at ζ 0, 0.3, 0.7; 0 of 180 failed. `dampAnalyze.m` (`dampanalyze.log`): section 10 of the study.
- Outputs, moved out before the worktree was removed: `attitude-results\attitude-phase0` and `attitude-results\attitude-damp` (run files, `phase0-metrics.csv`, `damp-metrics.csv`, 2.7 GB); the scratch damper as `attitude-results\ideal-damper-scratch.diff`. The ledger before this edit: `review-issues.before.md`.

**CTL-16 guided parafoil study (2026-12-15).** Only this ledger and `docs/theory/parafoil-recovery-study.md` changed. Temporary scratchpad:
`C:\Users\wujia\AppData\Local\Temp\claude\s\525799441203\scratchpad`
- `wt-para`: a detached worktree at `1178aa8`. It was used because another editor had uncommitted changes to `models/NavigationRocketPlant.slx` and ten other files in the main checkout.
- `parafoil\job_descent.m` (`parafoil\descent.log`, `matlab -batch` from a fresh session in the worktree): `runRocketMonteCarlo(1)` per hour with `WeatherSource='snapshot'`, the six `spaceport-america-2024-06-17…22` snapshots at 14–23 UTC, seed 20261215 + k, `FlightDurationS` 380. The run file was reduced to a 10 Hz descent record `parafoil\out\desc-kk.mat` and then deleted. 0 of 60 failed; 12–13 s per run.
- Parafoil model and guidance (MATLAB only):
  - `parafoil\pf_sim.m`: 4-DOF kinematic model and guidance.
  - `pf_dubins.m`: checked by `pf_dubins_test.m`, end pose of 5000 random paths to 1e-12 m.
  - `pf_params.m`, `pf_draw.m`, `pf_guid.m`.
  - `pf_windtables.m`: the plant's `rocketWeatherWind` on a 1 m grid, truth, mean and forecast.
- `parafoil\job_pf.m` (`parafoil\pf.log`, `pf_results.mat`): 60 flights × opening at 450 / 800 / 1500 / 3000 m × three guidance variants.
- `parafoil\pf_reach.m` (`reach2.mat`) and `pf_analyze.m` (`pf_table.mat`): the tables of the study, section 6.
- `parafoil\fig_parafoil_study.png`: the summary figure.
- `lit`: text extracted with `pdftotext` from the EuRoC SRD 2025, Jann (ICAS 2006), the HALER paper (EuroGNC 2026) and the Aerospace Team Graz thesis (first pages only). The IREC 2026 and 2027 texts are those of the CTL-15 and review-summary scratchpads above.

**CTL-17 TVC design basis (2026-12-15).**

Only this ledger and `docs/theory/tvc-design.md` changed. During the runs, the main checkout held another editor's uncommitted changes to the model and ten other files, none of them in `src/environment` or `config/vehicles`; they have since been committed as `fd5c983`. The runs used only the plant functions, in plain MATLAB; the model file was not loaded. The plant files are unchanged at `0b1ab35`.

Temporary scratchpad: `C:\Users\wujia\AppData\Local\Temp\claude\s\407915212797\scratchpad`
- `tvcSizing.m` (`tvcSizing.mat`):
  - nominal IREC flight to 10 s after ignition with `rocketPlantStep`;
  - thrust-curve statistics;
  - finite-difference Mα, Nα and Mq about the CM at eight times;
  - jet damping;
  - crosswind gimbal.

  Checks:
  - Mα does not depend on the step size (1e-4 to 3e-2 rad), nor on whether the attitude or the air velocity is rotated.
  - It equals CNα·q̄·S·SM·d from the plant's own outputs.
  - A fresh batch session reproduces the table exactly.
- `tvcLinear.m` and `tvcDriver.m` (`tvcDriver.log`); `tvcDriver2.m` (`tvcDriver2.log`, `tvcLinear2.mat`): linear margins (`allmargin`, `isstable`, `damp`, `stepinfo`) for the law, its robustness cases and the tail-wags-dog cases. The final print loop of `tvcDriver2.m` failed after all tables had printed.
- `tvcTiltProxy.m` (`tvcTiltProxy.log`, and `tvcTiltProxy2.log` with the North/East split): flights to apogee at launch elevations of 85°, 87.5° and 90°.
- `tvcTwd.m` (`tvcTwd.log`): whole-motor gimbal with the burning motor and the steady term; fin Mα/q̄ about the moving CM.
- `review\tvcReviewCheck.m`, `review\finArm.m`: the independent review's checks, in fresh `matlab -batch` sessions.
- A second call in the shared MCP MATLAB session returned no response and was stopped. Nothing from it is used.

**Navigation (NAV-20 GNSS velocity, 2026-12-16):**

Temporary scratchpad: `C:\Users\wujia\AppData\Local\Temp\claude\s\886137273268\scratchpad\nav20`
- `wt20\`: scratch copy of `0b1ab35` (`git archive HEAD`) with the prototype.
  - Model edits by `make_proto20.m`, then `make_proto20b.m` for `gnss_vel_lag`; chart code in `code\` (`receiver.m`, `consume.m`, `mekf.m`, `mekf_lag.m`), generated by `make_code.py` from the dumped block code in `charts\`.
  - Settings edits by `edit_settings.py`.
- `bitid.log`: `checkNavigationMonteCarlo` on the prototype with the update off. R1 0, both profiles.
- `mc20.m`: the campaign harness (case sets `irec`, `irec-sens`, `calisto`, `calisto-natural`, `calisto-target`, `calisto-target300`, `irec-lag0`, `irec-lag1`).
  - One CSV per case in `res\`.
  - Logs `runA.log` to `runE.log`.
  - `irec_stressed_lim0_vel1_recheck` reproduces `irec_stressed_lim0_vel1` exactly after the `gnss_vel_lag` code change.
- `analyze20.py` (`analysis.txt`) and `analyze20b.py` (`analysis_b.txt`): paired statistics.
**Navigation (NAV-20 build, 2026-12-17):** same scratchpad (`C:\Users\wujia\AppData\Local\Temp\claude\s\886137273268\scratchpad\nav20`).
- `repo_edit_sources.py`, `make_repo_code.py` (chart code `code\receiver_repo.m`, `code\mekf_repo.m`, `code\consume.m`), `make_repo20.m` and `rebuild_mekf.m` (model edits on the branch), `cmp\cmp_models.m` (chart and parameter comparison against `HEAD`).
- `diag_nees.m`, `diag_nees2.m` (`diag.log`, `diag_cal.log`): post-outage position error against sigma, stressed and calibrated.
- `mc20.m` sets `irec-win0/1`, `final-a/b`, `calwin-a/b`, `calscale`, `freeze-a/b`, `final2-calisto` (CSV in `res\`). The update-off cases of the study pair with them because the off build is bit-identical.
- `repo_mc_off.log`, `repo_mc_final.log` (`checkNavigationMonteCarlo` off and on), `checknav.log`, `checksens.log`, `final_checks.log`.

## H. Aerospace standards and modeling references (review summary, 2026-12-13)

Proposed by the review summary; every link was opened on 2026-12-13 and its title, identifier and date read from the document or its record. "Partly" means the source exists but its support for the cited issue was not fully confirmed. Competition requirements depend on the category and the document revision; the NASA and ECSS documents are engineering guidance for this project, not requirements.

| Applicable issues | Reference | Checked |
|---|---|---|
| INT-11, VAL-02 to VAL-05 | [NASA-STD-7009B, *Standard for Models and Simulations*](https://standards.nasa.gov/standard/NASA/NASA-STD-7009), 2024-03-05, active | yes |
| INT-11, VAL-02 to VAL-05 | [NASA-HDBK-7009B, *NASA Handbook for Models and Simulations: An Implementation Guide for NASA-STD-7009B*](https://standards.nasa.gov/system/files/tmp/NASA-HDBK-7009B_Final%2002-03-2026.pdf), approved 2026-02-03 | yes |
| NAV-07, NAV-08, NAV-24, NAV-26, CTL-07 | [Dennehy, *Best Practices for the Design, Development, and Operation of Robust and Reliable Space Vehicle Guidance, Navigation, and Control Systems*](https://ntrs.nasa.gov/citations/20230005922), NASA/TP-20230005922 (NESC-RP-22-01762), April 2023 | yes (general GN&C practice; its verification content was not read) |
| NAV-07, NAV-08, NAV-24, NAV-26 | [Carpenter and D'Souza, *Navigation Filter Best Practices*](https://ntrs.nasa.gov/citations/20250002787), NASA Technical Publication, March 2025 | yes |
| INT-01 | [Murri, Jackson and Shelton, *Check-Cases for Verification of 6-Degree-of-Freedom Flight Vehicle Simulations*](https://ntrs.nasa.gov/citations/20150001263), NASA/TM-2015-218675 Vol. I (NESC-RP-12-00770) | yes |
| INT-01 | [Olson et al., *Verification of the Generalized Aerospace Simulation in Simulink*](https://ntrs.nasa.gov/citations/20230017902) (GLASS against the NESC check cases), AAS GN&C Conference, 2024 | yes (a verification paper, not a framework description) |
| INT-04 (not adopted, decision 36) | [NASA Simulation Tools](https://www.nasa.gov/general/simulation-tools/) (Trick Simulation Environment) | yes; not used |
| INT-08, INT-09, PA-09 | [Hanson and Beard, *Applying Monte Carlo Simulation to Launch Vehicle Design and Requirements Analysis*](https://ntrs.nasa.gov/citations/20100038453), NASA/TP-2010-216447, September 2010 | yes |
| INT-08, INT-09, PA-09 | [Hanson, *Applying Monte Carlo Simulation to Launch Vehicle Design and Requirements Verification*](https://ntrs.nasa.gov/citations/20230015373), NESC presentation, 2023 | partly (slides; content not read) |
| PA-09 | [Hanson and Beard, *Applying Monte Carlo Simulation to Launch Vehicle Design and Requirements Verification*](https://ntrs.nasa.gov/citations/20100035661), AIAA Guidance, Navigation, and Control Conference, August 2010: section III, consumer risk, binomial sampling plans (Table 1) and order statistics (eq. 8–11) | yes (read 2026-12-14, pages 6–14) |
| PA-09 | Wilks, *Determination of sample sizes for setting tolerance limits*, Annals of Mathematical Statistics 12 (1941) 91–96: the 59-run one-sided 95/95 bound | partly (citation and the 59-run rule confirmed by secondary sources, for example the R package [mistral, `WilksFormula`](https://search.r-project.org/CRAN/refmans/mistral/html/WilksFormula.html); the paper was not read) |
| PA-09 | Harrell and Davis, *A new distribution-free quantile estimator*, Biometrika 69 (1982) 635–640 (implemented as `hdquantile` in the R package [Hmisc](https://search.r-project.org/CRAN/refmans/Hmisc/html/hdquantile.html)) | partly (abstract and implementation; used only to smooth the sizing data) |
| PA-09 | [SciPy, *Quasi-Monte Carlo submodule (scipy.stats.qmc)*](https://docs.scipy.org/doc/scipy/reference/stats.qmc.html), v1.18.0 manual: independent randomized-QMC replications for confidence intervals | yes |
| PA-10 | [ECSS-E-ST-10-02C Rev.1, *Space engineering: Verification*](https://ecss.nl/wp-content/uploads/2018/02/ECSS-E-ST-10-02C-Rev.1%281February2018%29.pdf), 1 February 2018 | yes |
| INT-04 (not adopted, decision 36) | [ECSS-E-ST-40-07C Rev.1, *Simulation modelling platform, Level 1*](https://ecss.nl/standard/ecss-e-st-40-07c-rev-1-simulation-modelling-platform-level-1-5-august-2025/), 5 August 2025 | yes; not used |
| ACT-09 | [ECSS-Q-ST-30-02C, *Failure modes, effects (and criticality) analysis (FMEA/FMECA)*](https://ecss.nl/wp-content/uploads/standards/ecss-q/ECSS-Q-ST-30-02C6March2009.pdf), 6 March 2009 | yes (model for the simple table) |
| ENV-07, ENV-22, CTL-04, INT-02, PA-16 | [ESRA, 2027 IREC event page](https://www.esrarocket.org/2027irec): Midland, Texas, June 14–19, 2027; launch site "TBD" | yes |
| ENV-07, CTL-04, PA-10, PA-16 | [*2027 IREC Rules and Requirements*, revision P1](https://static1.squarespace.com/static/687d3841f7d71450d1ba824d/t/6ad8124c0c5dd20e2a0bddc0/1792545356387/2027%2BIREC%2BR%26R%2BREV%2BP1.pdf#page=7), effective 2026-10-15: Table 3-1, §3.6, §6.6 | yes |
| ENV-07, ENV-22, INT-02, PA-10 | [*2027 IREC Design, Test and Evaluation Guide*, revision P1](https://static1.squarespace.com/static/687d3841f7d71450d1ba824d/t/6ad64a9f7bca727e90f32d2a/1792428703896/2027%2BIREC%2BDTEG%2BREV%2BP1.pdf#page=27), effective 2026-10-15: §6 (D&T-6.3.2, 6.3.3, 6.4.1, 6.4.3, 6.10) | yes (D&T-6.10.2 cites R&R "Section 2.5"; the rule is §3.6 in revision P1) |
| SEN-05 | [u-blox, *MAX-M10S Data sheet*](https://content.u-blox.com/sites/default/files/MAX-M10S_DataSheet_UBX-20035208.pdf), UBX-20035208 R08, 30 January 2026 | yes |
| SEN-18, SEN-21, VAL-03 | [Bosch Sensortec, *BMI088 Data sheet*](https://www.bosch-sensortec.com/media/boschsensortec/downloads/datasheets/bst-bmi088-ds001.pdf), revision 1.9, BST-BMI088-DS000-19, January 2024 | yes |
| SEN-06 | [Haering, *Airdata Measurement and Calibration*](https://ntrs.nasa.gov/citations/19990063780), NASA-TM-104316, December 1995 | yes |
| SEN-18 | [MathWorks, *Inertial Sensor Noise Analysis Using Allan Variance*](https://www.mathworks.com/help/nav/ug/inertial-sensor-noise-analysis-using-allan-variance.html), Navigation Toolbox example, R2026b | yes (gyroscope only) |
| ENV-18 | [NOAA NCEI, *Integrated Global Radiosonde Archive*](https://www.ncei.noaa.gov/products/weather-balloon/integrated-global-radiosonde-archive), IGRA 2.2; station USM00072265, Midland, TX, 1930–2026 | yes (data access was being migrated on 2026-12-13) |
| ENV-22 | [Ray, *Reconstruction of Orion Engineering Development Unit (EDU) Parachute Inflation Loads*](https://ntrs.nasa.gov/citations/20130010409), AIAA Aerodynamic Decelerator Systems Conference, 2013 (JSC-CN-28034) | partly: inflation-load reconstruction from test data; the review also cited it for ENV-18 and ACT-01 |
| ACT-01 | [Scott et al., *Aeroservoelastic Testing of Free Flying Wind Tunnel Models Part 2*](https://ntrs.nasa.gov/citations/20140011919), NASA/TP-2014-218170, February 2014 | partly: a wind-tunnel test report; whether its Appendix A (page 41) covers actuator bench tests was not checked (the PDF exceeds the fetch limit) |
