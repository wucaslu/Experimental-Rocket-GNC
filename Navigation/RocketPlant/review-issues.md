# NavigationRocketPlant review: issues to treat later

Backlog from the gated subsystem review of `Navigation/RocketPlant/NavigationRocketPlant.slx`.

- Revision reviewed: git `c53eced`, ModelVersion 1.488 (R2025b), model SHA-256 `8513642d6c2516e239a4279f153f3e6d41588a31e5f77584b041e7a9ffcf35c6`.
- Active configuration: `irec` / `irec-baseline` / `irec-nominal` Cd, `rocketpy-airbrakes` standard weather, `MomentumModel=1`, `IncludeCoriolis=1`.
- Reference: RocketPy 1.13.0 (installed in `.rp-env`).
- Nothing below has been fixed. No model, settings, calibration, tuning or test file was changed.

| Subsystem | Review status |
|---|---|
| Enviroment | Manually approved 2026-11-29; issues below remain open |
| Sensors | Report delivered 2026-11-29; manual gate pending |
| Navigation, Control, Actuator, ISA Pressure to Altitude2, Performance Analysis | Not inspected |

Types: **Defect** = confirmed by a check; **Suspected** = plausible, not yet confirmed; **Gap** = missing evidence, data or requirement; **Approx** = known modeling approximation, quantified; **Provenance** = parameter not traceable to its stated source; **Cleanup** = maintainability. Every acceptance threshold here is a *proposal*; no requirements document exists in the repository.

## Overview

| ID | Priority | Type | Issue | Treat during |
|---|---|---|---|---|
| ENV-01 | High | Defect (replicated) | IREC truth plant uses RocketPy's reversed CM vector sign (`MomentumModel=1`) | Enviroment fix → integration |
| ENV-02 | Medium | Defect (test) | Tracked `checkRocketCdControl` fails on a stale fixture | Enviroment |
| ENV-03 | Medium | Gap | `RocketPlant/validation/` evidence missing; `checkIrecConfiguration` fails | Enviroment |
| ENV-04 | Medium | Defect (init) | PostLoadFcn depends on the current folder; base-workspace selectors change the vehicle silently | Model level |
| ENV-05 | Low | Gap (doc) | Known deviations from RocketPy are undocumented | Enviroment |
| ENV-06 | Low | Suspected | Weather table covers 1200–7400 m MSL; an assert aborts the run outside it | Enviroment / Monte Carlo |
| ENV-07 | Low | Gap | IREC placeholder site, attitude, IMU station, recovery inputs; Calisto weather file | Enviroment |
| ENV-08 | Low | Approx | Magnetic field: spherical-Earth IGRF-13 at 2020.0, no secular variation | Enviroment / Navigation |
| ENV-09 | Low | Approx | `NEU to LLA` small-area mapping (metre-level vs exact geodesy) | Enviroment |
| ENV-10 | Low | Approx | Rail exit not localized within the RK4 substep | Enviroment |
| ENV-11 | Low | Cleanup | Duplicated plant code in blocks; dead and commented-out blocks; unconnected inputs not reported | Enviroment |
| ENV-12 | Low | Gap | Descent, recovery and landing not verified | Integration |
| SEN-01 | Medium | Defect | IMU nonlinearity term `(k·u)²` is dimensionally inconsistent | Sensors |
| SEN-02 | Medium | Provenance | Gyro rate random walk 1e-3 rad/s/√s is orders of magnitude above typical MEMS | Sensors |
| SEN-03 | Medium | Provenance | Accel bias value (0.1 mg) contradicts its comment (±400 mg) | Sensors |
| SEN-04 | Medium | Decision | "Stressed" uncalibrated IMU errors: 10.2% accel scale factor, multi-degree misalignment | Sensors / Navigation |
| SEN-05 | Medium | Suspected | GNSS dynamics limit (4 g) not enforced; fix stays valid through the ≈17 g boost | Sensors |
| SEN-06 | Medium | Gap | Barometer sees ideal static pressure at O: no port position, dynamic, transonic or thermal effects | Sensors |
| SEN-07 | Low | Defect | Barometer saturation block is commented through (no 10–1200 mbar clamp) | Sensors |
| SEN-08 | Low | Defect (doc) | Misalignment angles mislabelled: real rotation is √3 × the setting, plus a first-order scale distortion | Sensors |
| SEN-09 | Low | Approx | Baro LSB 0.007 Pa vs MS5611 output resolution 1 Pa | Sensors |
| SEN-10 | Low | Gap | No dropout, invalid flag or timestamp for IMU, baro or mag; `Delay` units differ (samples vs seconds) | Sensors |
| SEN-11 | Low | Approx | IMU point-samples truth (no anti-alias averaging); mag/baro white noise fixed per sample; pink noise flat below 0.05 Hz | Sensors |
| SEN-12 | Low | Approx | Gyro truth has no Earth rate; IMU at O (no lever arm) | Sensors |
| SEN-13 | Medium | Gap | No tracked or local checks cover Sensors/GNSS; `gnssPositionStep.m` duplicates block code (without geoid) | Sensors |
| SEN-14 | Low | Question | Accelerometer choice ADXL375 (49 mg/LSB) vs BMI088's ±24 g accelerometer | Sensors / design |
| NAV-01 | — | Carry-over | Quaternion and datum conventions at the Navigation input | Navigation |
| NAV-02 | — | Carry-over | Truth atmosphere (RocketPy's coarse ISA) vs onboard `ISA_model` | Navigation |
| NAV-03 | — | Carry-over | IGRF degree 3 onboard vs 13 truth | Navigation |
| NAV-04 | — | Closed | LLA mapping round trip | — |
| NAV-05 | — | Carry-over | GNSS R matrix vs reported sigma (ground multipath) | Navigation |
| NAV-06 | — | Carry-over | Geoid separation removal and use of fix validity/fresh flags | Navigation |
| CTL-01 | — | Carry-over | Actuator position has no effect on the IREC plant | Control / Actuator |
| CTL-02 | — | Carry-over | Control consumes raw `f_meas` (10% scale factor, 49 mg LSB) | Control |
| PA-01 | — | Carry-over | Truth/estimate port order differs between pairs | Performance Analysis |
| PA-02 | — | Carry-over | "True bias" outputs exclude scale factor, misalignment, nonlinearity, pink noise | Performance Analysis |
| INT-01 | — | Deferred | Full-flight RocketPy comparison (both momentum modes) | Integration |

---

## A. Enviroment issues (subsystem approved; issues open)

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

### ENV-02 (Medium): tracked `checkRocketCdControl` fails on a stale fixture

- **Where:** `Navigation/tests/checkRocketCdControl.m:207` (`oneDimensionalRocket`).
- **What:** the fixture inherits `IncludeCoriolis=1` from the Calisto preset, which its analytic oracle doesn't account for. A second error is hidden behind the first: it zeroes propellant mass while `GrainInertiaEnabled=1`.
- **Evidence:** a scratch copy with `R.IncludeCoriolis=0` and `R.Motor.Properties.GrainInertiaEnabled=0` passes 8 of 8 cases (errors ≈3e-14).
- **Proposed action:** add those two lines.
- **Verify:** `matlab -wait -batch "addpath('Navigation/tests'); checkRocketCdControl();"`
- **Needs:** authorization to edit the test.

### ENV-03 (Medium): archived validation evidence is missing

- **Where:** `Navigation/RocketPlant/validation/` (git-ignored; absent). It is cited by both dataset READMEs. `functions/aux_Motor/README.md` is also cited but absent.
- **What:** `checkIrecConfiguration` (local-only) fails because `motor-reference.json` is missing. Historical claims (3487.96 m AGL apogee, etc.) cannot be checked.
- **Proposed action:** regenerate references reproducibly and version or hash them. New files under `Navigation/tests` need `git add -f`.

### ENV-04 (Medium): initialization fragility

- **Where:** the model's PostLoadFcn (`addpath('settings/')`, `run sensorSettings.m`); `rocketPlantMain.m` run by InitFcn in the base workspace.
- **What:**
  - Loading from any folder other than `Navigation/` gives path warnings and a failed PostLoadFcn.
  - Leftover base-workspace selectors (`RocketParameterSet`, `RocketScenario`, `RocketMotor*`, `RocketWeather*`, `RocketCdLookupSource`, `RocketIrec*`) silently change the vehicle.
- **Proposed action:** resolve PostLoadFcn paths relative to the model file; pass selectors as `SimulationInput` variables or clear them first.

### ENV-05 (Low): known deviations from RocketPy are undocumented

- **Where:** `settings/mandioca_2024/README.md`.
- **What:**
  1. RocketPy's CM-acceleration term is exactly 0 (`flight.py:2513`), giving up to 0.073 m/s² (0.09%) powered-flight difference. With it removed, the residual is ≤1.6e-4 m/s².
  2. At τ=3.99 s, RocketPy's `motor.thrust` is 330.115 N and the plant's is 0 N; both equations of motion give 0 N.
  3. RocketPy samples ISA pressure at 100 points over 0–80 km (`environment.py:2558`), giving up to 9.43 Pa from exact ISA.
  4. RocketPy's mass integral has ≤8e-5 kg noise.
- **Proposed action:** document these, with the tolerances in section D.

### ENV-06 (Low): weather table altitude limit

- **Where:** `settings/rocketpy_calisto/weather_airbrakes_standard.csv` (1200–7400 m MSL); assert at `functions/aux_Rocket/rocketWeatherConditions.m:23`.
- **What:** runs above about 6000 m AGL abort. Monte Carlo margin was not checked.

### ENV-07 (Low): IREC uses placeholder inputs

- **Where:** `settings/rocketPlantSettings.m:101-114` (site, heading, inclination, roll); `:80-89` (recovery inflation/attachments, `IMUOffset`); `settings/weatherSourceSettings.m:18-24` (Calisto weather file).

### ENV-08 (Low): magnetic field approximation

- **Where:** `Enviroment/Magnetic Field Model/Magnetic Field Model`; `settings/environment/IGRF13.m`.
- **What:**
  - Geodetic latitude is used as geocentric, with r = 6371 km + h and reference radius 6371 km instead of 6371.2 km.
  - Against `igrfmagm` (IGRF-13, 2020.0): 0.58% magnitude, inclination +0.33°, declination +0.065°.
  - Against IGRF-14 at 2026.9: 0.63° direction, about 2% magnitude.
  - The `t` and `alpha_G_0` inputs are unconnected.

### ENV-09 (Low): `NEU to LLA` small-area mapping

- **What:** compared with an exact flat-NED→geodetic conversion: up to 1.96 / 3.56 / 5.65 m (N/E/height) at 8.5 km range.
- **Note:** the GNSS conversions (`gnssNeuToLla` / `gnssLlaToNed`) use the same formula and round-trip to 4e-10 m (Sensors check G10), so truth and GNSS are mutually consistent. This only matters for absolute geodesy.

### ENV-10 (Low): rail exit not localized

- **Where:** `functions/aux_Rocket/rocketPlantStep.m:52` and the `Rocket_step` block.
- **What:** up to about 0.05 m of extra rail travel; the constraint releases up to 2 ms late.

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

### ENV-12 (Low): descent and recovery unverified

- **What:** the recovery model differs from RocketPy (documented). Descent, recovery and landing were not exercised. Treat in INT-01.

---

## B. Sensors issues (current subsystem; gate pending)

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

### SEN-02 (Medium): gyro rate random walk not traceable

- **Where:** `settings/sensorSettings.m:87` (`Sensor.Gyro.Noise.Brown.Sigma = 1e-3` rad/s/√s, i.e. 3.44 °/s/√h or 1.24e4 °/h/√h).
- **What:** the comment says Brown/pink values are "arbitrary when not available". This value is orders of magnitude above typical MEMS rate random walk (BMI088 bias stability is a few °/h).
- **Evidence (N11, N14):** increment variance matches the setting (ratio 0.997–1.000). Bias after 2000 s: 1.1–2.0e4 °/h in one realization; 1σ is 1.0 °/s after 300 s.
- **Proposed action:** derive from Allan-variance data of the actual unit, or a justified datasheet value.
- **Verify:** check N11 plus Allan deviation at long τ.

### SEN-03 (Medium): accelerometer bias value contradicts its comment

- **Where:** `settings/sensorSettings.m:159` (`Sensor.Acc.Bias = 0.001*sgn3`, i.e. 0.1 mg, with comment "±400 mg").
- **What:** the comment matches ADXL375's zero-g offset; the value is 4000× smaller. Navigation's initial accel bias σ is 3 m/s² (`rocketPlantMain.m:73`), consistent with the comment, not the value.
- **Proposed action:** decide the intended post-calibration bias and fix the value or the comment.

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

### SEN-05 (Medium): GNSS dynamics limit not enforced

- **Where:** `settings/sensorSettings.m:432` (`EnforceDynamicsLimits = false`); `MaxAcceleration = 4*g0` (`:371`).
- **What:** the MAX-M10S operational limit is ≤4 g, but IREC boost specific force reaches about 17 g. The simulated fix stays valid and fresh throughout the boost, which flatters Navigation during the most dynamic phase. The code comment says a strict gate made Navigation lose GNSS aiding.
- **Proposed action:** run an enforced-limit scenario as a required case, or document why the nominal case keeps the fix.
- **Verify:** reason bit 4 is set during the boost; Navigation still behaves.

### SEN-06 (Medium): barometer measures ideal static pressure at O

- **Where:** `Enviroment/Rocket_dynamics/pressure` → `Sensors/Barometer` (no port model).
- **What:** no static-port position, dynamic-pressure, compressibility or transonic error (IREC reaches Mach 0.94), no thermal lag and no sensor delay. Real barometric errors are largest exactly in the transonic phase.
- **Proposed action:** add a port-error model (Cp(Mach, α) or a transonic error band) and conversion delay (~9 ms at OSR 4096), or document the limitation.

### SEN-07 (Low): barometer saturation commented through

- **Where:** `Sensors/Barometer/Saturation` (`Commented='through'`; limits 1000–120000 Pa).
- **Evidence (S10/S11):** inputs of 500 Pa and 130000 Pa come out as 550 Pa and 130050 Pa.
- **Impact:** none in the IREC nominal envelope (≈55–86 kPa).
- **Proposed action:** uncomment the block, or remove it and the limit settings.

### SEN-08 (Low): misalignment angle labels

- **Where:** `settings/sensorSettings.m:118-121`, `:175-178`, `:230-233`; `E_cross` at `:47-50`.
- **What:** `OR = I + ε·E_cross`, where `E_cross` is skew([-1,-1,-1]). The actual rotation is ε√3: 4.33° for accel (labelled 2.5°), 1.73° for gyro (1°), 3.46° for mag (2°). The first-order matrix also adds a scale distortion (det−1 = 0.57% for accel).
- **Proposed action:** normalize the axis (ε/√3) or relabel; use an orthonormal rotation plus a separate non-orthogonality term.

### SEN-09 (Low): barometer quantization

- **Where:** `settings/sensorSettings.m:282` (0.0071 Pa from 24 bits over range).
- **What:** the MS5611 compensated output resolution is 0.01 mbar = 1 Pa. Impact is minor; noise is 1.2 Pa RMS.

### SEN-10 (Low): no dropout or validity model for IMU, baro, mag

- **What:** no dropout, invalid flag or timestamp. `Sensor.{Gyro,Acc,Mag,Baro}.Delay` is a Delay-block length in **samples**, while `Sensor.GPS.Delay` is in **seconds**.
- **Proposed action:** document units; add optional dropout/latency scenarios if Navigation's fault handling is to be tested.

### SEN-11 (Low): sampling and noise-shape approximations

- **What:**
  - The IMU point-samples truth at 50 Hz; there is no anti-alias averaging or vibration.
  - Mag and baro white noise are a fixed RMS per sample, so the implied noise density changes if `Ts` changes (check N16).
  - Pink noise is about 1/f between 0.5 and 20 Hz (slope −1.03) but flat below 0.05 Hz (slope −0.16), so it does not represent bias instability. This is documented in settings.
  - The gyro/accel white-noise convention (variance = ND²/(2Ts), Nyquist bandwidth) is verified: Allan deviation at 1 s = ND/√2 and is independent of Ts. The sensor's real filter bandwidth is not modeled.

### SEN-12 (Low): no Earth rate; IMU at O

- **What:** `w_B` excludes Earth rotation (15 °/h), which is negligible against the configured bias and random walk. `IMUOffset=[0;0;0]` means no lever arm; with 2 rad/s roll and a 5 cm offset that would be about 0.2 m/s².
- **Proposed action:** set the real IMU station when known (ENV-07).

### SEN-13 (Medium): no tests for Sensors or GNSS

- **What:** no tracked or local check references the sensor blocks or the `aux_GNSS` functions. `functions/aux_GNSS/gnssPositionStep.m` duplicates the receiver block code but without the geoid-separation output, and nothing uses it.
- **Proposed action:** make the scratch harness (`sens_harness.m`, see section E) a tracked check; delete `gnssPositionStep.m` or make the block call it.

### SEN-14 (Low): accelerometer selection (question)

- **What:** the ADXL375 (±200 g, 48.8 mg/LSB, 5 mg/√Hz) is modeled, but IREC peak specific force is about 17 g, within BMI088's own accelerometer range (±24 g, roughly 0.7 mg/LSB). Confirm which accelerometer flies.

---

## C. Carry-over concerns for later reviews (not investigated yet)

- **NAV-01 (Navigation):** truth `q` is Hamilton, scalar-last `[x y z w]`, body→NED; `p_NEU(3)` is absolute MSL. Confirm consumers.
- **NAV-02 (Navigation):** truth atmosphere replays RocketPy's coarse ISA (up to 9.43 Pa from exact ISA). Compare with the onboard `ISA_model` for barometric altitude bias. The Sensors baro adds a +50 Pa bias on top.
- **NAV-03 (Navigation):** onboard IGRF degree 3 (`rocketPlantMain.m:54`) vs truth degree 13, same 2020.0 coefficients.
- **NAV-04 (closed):** `gnssNeuToLla`/`gnssLlaToNed` match the truth mapping and round-trip to 4e-10 m (G10).
- **NAV-05 (Navigation):** the receiver reports sigma including ground multipath (1.369 / 1.369 / 2.737 m at the pad; check G9), while `Sensor.GPS.Position.R = diag(TotalSigma²)` (1.274 / 1.274 / 2.548 m). Check which one the filter uses.
- **NAV-06 (Navigation):** GNSS height = MSL + EGM96 N (N = −23.96 m at the site, G11). Navigation must subtract the same N and honour `fix_info` fresh/valid/age/reason flags.
- **CTL-01 (Control/Actuator):** with `UseCdLookup=0`, `actuatorPosition` has no effect on the plant.
- **CTL-02 (Control):** Control consumes raw `f_meas` (Sensors port 2), including the 10% scale factor, 48.8 mg quantization and nonlinearity. Check the burnout-inference thresholds.
- **PA-01 (Performance Analysis):** input pairs are truth-first for q, v, p (ports 1/2, 3/4, 5/6) but estimate-first for the biases (7/8, 9/10). Check the error sign convention. The output→scope mapping (q, v, p, bg, ba) is consistent.
- **PA-02 (Performance Analysis):** `gyro_bias`/`acc_bias` outputs equal the constant bias plus random walk only (checks N13, S16/S17). The filter's bias states will also absorb scale factor, misalignment, nonlinearity and pink noise, so bias-error plots use an incomplete reference.
- **INT-01 (integration):** full-flight RocketPy comparison in both momentum modes; descent and recovery.

## D. Decisions and approvals pending

1. **Momentum model** for GNC truth (ENV-01).
2. **Test fixture edit** (ENV-02).
3. **Where to persist** evidence and scripts in the repo (ENV-03, SEN-13).
4. **Sensor error intent:** calibrated vs stressed IMU (SEN-04); intended accel bias (SEN-03); gyro random walk source (SEN-02); GNSS dynamics gate (SEN-05).
5. **Authorization** to correct the nonlinearity law (SEN-01) and the barometer saturation (SEN-07).
6. **Acceptance criteria** (proposed, not approved):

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
| Sensors: nonlinearity at full scale vs datasheet bound | ratio 1 ± 10% | 4.9 (accel), 0.017 (gyro) |
| Magnetic field / `NEU to LLA` absolute accuracy | needs a requirement | 0.58%, 0.33° / up to 5.65 m |

## E. Evidence and reproduction

The evidence currently lives in a temporary scratchpad and may be deleted:
`C:\Users\wujia\AppData\Local\Temp\claude\811161cc45e77424\361814e3-29f3-4444-91df-5008761ff182\scratchpad`

**Enviroment:**
- `rp_ref\rp_irec_reference.py`, `rp_ref\rp_irec_internals.py` (+ `.json`): RocketPy 1.13.0 references.
- `cmp_env_rocketpy.m`, `diag_env.m`, `diag_cd.m`, `sim_env.m`, `run_existing_checks.m`.
- `evidence\enviroment_rocketpy_checks.csv`, `evidence\derivative_comparison.csv`, `evidence\enviroment_vs_rocketpy.png`, `evidence\enviroment_sim60.png`, `evidence\sim_env_60s.mat`.

**Sensors:**
- `sens_harness.m`: builds `harness\sensHarness.slx` (a scratch copy of the Sensors subsystem driven by From Workspace truth) and runs the checks.
- `sens_followup.m`: commented-block scan; corrected baro pink-noise check (5.06 Pa vs 5 Pa, PASS).
- `evidence\sensors_checks.txt`, `evidence\sensors_checks.mat`, `evidence\sensors_checks.png`, `evidence\sensors_gnss_stats.mat`.
- Fixed seeds as configured in `sensorSettings.m` (IMU 1101–4301 by sensor/axis/kind; GNSS 5101–5401).
