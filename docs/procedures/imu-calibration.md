# IMU calibration procedure: BMI088 accelerometer and gyroscope

| | |
|---|---|
| Document | `docs/procedures/imu-calibration.md` |
| Revision | A, 2026-11-30 (first issue) |
| Applies to | BMI088 IMU on the flight avionics, configured as in `config/sensors/sensorSettings.m` (gyro ±2000 °/s, accelerometer ±24 g) |
| Software | `src/navigation/calibration/` (data reduction), `tests/integration/checkImuCalibration.m` (verification) |
| Backlog items | VAL-01, SEN-02, SEN-04, SEN-18, SEN-20, SEN-21, SEN-22, NAV-07, NAV-18, NAV-21, NAV-24 ([review ledger](../reviews/review-issues.md)) |

"Shall" marks a step required before the calibration can be used for flight. "Should" marks a recommended step.

---

## 1. Purpose and scope

This procedure defines how to calibrate and characterize the gyroscope and accelerometer triads of the flight IMU, how to reduce the data, how to state the uncertainty, and how the results feed the simulation and the flight software.

**Covered:** bias, scale factor, misalignment and non-orthogonality, the accelerometer second-order (quadratic) coefficient, gyro g-sensitivity, noise coefficients (Allan variance), temperature sensitivity, repeatability, the alignment of the IMU to the airframe, and the magnetometer's hard iron, soft iron and alignment to the IMU (T10, added 2026-12-01), and a survey of the magnetic interference from the avionics' own servo, pyro and other switched currents (T11, added 2026-12-02), and the effective delay of the GNSS receiver's velocity output against the IMU (T12, added 2026-12-17).

**Not covered:** magnetic fields from sources that cannot be run on the bench (the motor, eddy currents in a spinning airframe), the barometer, environmental qualification (vibration, shock, thermal cycling: MIL-STD-810H, RTCA DO-160G or ECSS-E-ST-10-03C type tests), and in-flight estimation by the MEKF.

The procedure tailors the inertial-sensor test standards of section 2 to a university rocketry project. There is no accredited laboratory: traceability and records follow ISO/IEC 17025 as guidance only.

---

## 2. Applicable and reference documents

The IEEE standards are paywalled. This procedure applies their methods; it does not reproduce their text or cite clause numbers. Edition status was checked online on 2026-11-30 where marked ✓. Check the current edition before citing any of them in a formal review.

| Ref | Document | Used for |
|---|---|---|
| R1 | IEEE Std 528-2019, *Standard for Inertial Sensor Terminology* ✓ | Terms (section 3) |
| R2 | IEEE Std 1293-2018, *Specification Format Guide and Test Procedure for Linear Single-Axis, Nongyroscopic Accelerometers* ✓ (covers micromechanical accelerometers) | Accelerometer model equation, multipoint tumble test (T2) |
| R3 | IEEE Std 1431-2004, *Specification Format Guide and Test Procedure for Coriolis Vibratory Gyros* (IEEE lists a 2026 revision as superseding it ✓) | MEMS gyro model, static drift, g-sensitivity, scale-factor tests (T3, T4) |
| R4 | IEEE Std 952-2020, *Standard for Specifying and Testing Single-Axis Interferometric Fiber Optic Gyros* ✓ | Allan-variance noise model, rate tests (T1, T4). Written for FOGs; its methods apply here by analogy |
| R5 | IEEE Std 1554-2005, *Recommended Practice for Inertial Sensor Test Equipment, Instrumentation, Data Acquisition, and Analysis* (listed inactive-reserved by IEEE since 2022 ✓) | Fixtures, dividing heads, rate tables, chambers; least-squares, PSD and Allan analysis |
| R6 | IEEE Std 836-2009, *Recommended Practice for Precision Centrifuge Testing of Linear Accelerometers* | High-g scale factor and second-order coefficient (T5) |
| R7 | ECSS-E-ST-60-21C (15 Feb 2017), *Gyro terminology and performance specification* ✓ (free from ecss.nl; excludes launcher gyros) | Performance metrics and their statistical interpretation |
| R8 | JCGM 100:2008 (GUM), *Guide to the expression of uncertainty in measurement*; JCGM 101:2008 (Monte Carlo supplement) | Uncertainty evaluation (section 9) |
| R9 | ISO/IEC 17025:2017, *General requirements for the competence of testing and calibration laboratories* | Records, traceability, reporting (section 13) |
| R10 | NIMA TR8350.2, 3rd ed., *Department of Defense World Geodetic System 1984* | WGS-84 normal gravity (`imuLocalGravity`) |
| R11 | Bosch Sensortec, *BMI088 Data Sheet* (BST-BMI088-DS001, rev. 1.3 tables; rev. 1.9) | Acceptance limits (section 10) |
| R12 | N. El-Sheimy, H. Hou, X. Niu, "Analysis and Modeling of Inertial Sensors Using Allan Variance", *IEEE Trans. Instrum. Meas.* 57(1), 2008 | Allan confidence intervals |
| R13 | D. Tedaldi, A. Pretto, E. Menegatti, "A robust and easy to implement method for IMU calibration without external equipments", IEEE ICRA 2014 | Field (hand-tumble) method (T2-U, T4c) |
| R14 | D. Titterton, J. Weston, *Strapdown Inertial Navigation Technology*, 2nd ed., IET, 2004; P. Groves, *Principles of GNSS, Inertial, and Multisensor Integrated Navigation Systems*, 2nd ed., Artech House, 2013 | Background on testing and error models |
| R15 | JCGM 106:2012, *Evaluation of measurement data — The role of measurement uncertainty in conformity assessment*; ISO 14253-1:2017, *Decision rules for verifying conformity or nonconformity with specifications* | Guarded acceptance decisions (section 10) |
| R16 | M. Kok and T. B. Schön, [*Magnetometer Calibration Using Inertial Sensors*](https://doi.org/10.1109/JSEN.2016.2569160), IEEE Sensors Journal 16(14), 5679–5689, 2016 ([open paper](https://arxiv.org/abs/1601.05257)) | Proposed offline comparison with T10 (NAV-07, SEN-22) |

---

## 3. Terms

Terms follow IEEE 528 (R1) and ECSS-E-ST-60-21C (R7).

| Term | Meaning here |
|---|---|
| Bias | Output with zero input (zero-rate output, zero-g offset). |
| Bias repeatability | Spread of the bias between power cycles (turn-on to turn-on) or between days. |
| Bias instability | The flat minimum of the Allan deviation, reported as the coefficient B (`0.664·B` = Allan floor). |
| Scale factor (SF), SF error | Ratio of output change to input change; SF error is its deviation from nominal, as a fraction. |
| SF nonlinearity | Largest deviation from the best-fit straight line (BFSL) over the input range, as a fraction of full scale (%FS) or of the input. |
| SF asymmetry | Difference between the SF for positive and negative inputs, divided by their mean. |
| Misalignment | Angle between a sensor's input axis and the corresponding reference (fixture or body) axis. |
| Non-orthogonality | The part of the misalignment that makes the three input axes non-perpendicular. It is symmetric, independent of the mounting rotation. |
| Cross-axis sensitivity | The off-diagonal entries of K: output on one axis per unit input on another. |
| g-sensitivity | False gyro rate per unit specific force (IEEE 1431 "g-sensitive drift"). |
| ARW / VRW | Angle / velocity random walk: white rate / acceleration noise, Allan coefficient N. |
| RRW / bias random walk | Rate / acceleration random walk of the bias, Allan coefficient K. |
| Frames | S: sensor (the IMU's input axes); F: calibration fixture; B: rocket body (x along the axis, `sensorBuildErrors` convention); NED: local level. |

---

## 4. Sensor model and calibration parameters

### 4.1 Model used by the simulation

`sensorSettings.m` and the Sensors blocks apply, per triad:

```
v = OR·u,   OR = (I + N)·expm(skew(MountingRotation))
y = v + SF⊙v + (NLScaleFactor·v)² + |Assymetry·v| + Bias + Brown + White + Pink (+ G·f, gyro only)
y = saturate(quantize(y))
```

`u` is the true angular rate or specific force in the body frame. N is symmetric with zero diagonal.

### 4.2 Calibration model (what is estimated)

```
accelerometer:  y_a = b_a + K_a·f + K2_a ⊙ (K_a·f)²       + noise
gyroscope:      y_g = b_g + K_g·ω + K2_g ⊙ (K_g·ω)² + G·f + noise
```

- `K = diag(1 + SF)·(I + N)·R` is the full 3×3 scale-factor and misalignment matrix. Its diagonal is 1 + SF; its off-diagonal entries are the cross-axis terms. `imuCalibrationDecompose` splits an estimated K back into `ScaleFactor`, `NonOrthogonality` and `MountingRotation`, exactly in the `sensorBuildErrors` convention.
- `K2` is the own-axis second-order coefficient. For the simulation model, `K2 = NLScaleFactor²/(1 + SF)²`.
- In IEEE 1293 (R2) terms: b ↔ K0, diag(K) ↔ K1, K2 ↔ K2/K1, off-diagonal K ↔ the misalignments δ and cross-coupling. In IEEE 1431 (R3) terms: b_g ↔ bias drift, G ↔ g-sensitive drift.
- K is relative to the frame in which the reference input is known. With a fixture that frame is F, so K includes the mounting misalignment; with the field method it is a sensor-defined frame (T2-U).

### 4.3 Correction applied in software

`imuCalibrationApply` inverts the model:

```
z = y − b (− G·f̂ for the gyro)
v = 2z / (1 + sqrt(1 + 4·K2⊙z))      exact per-axis inverse of the quadratic term
û = K⁻¹·v
```

The accelerometer is corrected first; its output f̂ feeds the gyro's g-sensitivity term.

### 4.4 Parameters

| Parameter | Units | Test | BMI088 datasheet (R11) | `stressed` profile | `calibrated` placeholder |
|---|---|---|---|---|---|
| Accel bias b_a | m/s² | T2, T6, T7 | 20 mg offset (typ), TCO < 0.2 mg/K | 20 mg | 2 mg |
| Accel K_a: scale factor | – | T2 | not given | 1 % | 0.3 % |
| Accel K_a: non-orthogonality / cross-axis | – | T2 | 0.5 % | 0.5 % | 0.1 % |
| Accel mounting rotation | rad | T2 (fixture), T8 | 0.5° alignment to package | 1.0° board + 0.5° | 0.2° |
| Accel K2 | 1/(m/s²) | T5 | 0.5 %FS BFSL (at ±3 g) | 0.5 %FS bow | 0.5 %FS bow |
| Gyro bias b_g | rad/s | T3, T6, T7 | ±1 °/s, TCO ±0.015 °/s/K | 0.1 °/s | 0.1 °/s |
| Gyro K_g: scale factor | – | T4 | ±1 % | 1 % | 0.1 % |
| Gyro K_g: non-orthogonality / cross-axis | – | T4 | ±1 % | 1 % | 0.1 % |
| Gyro mounting rotation | rad | T4, T8 | not given | 1.0° board | 0.2° |
| Gyro G | rad/s per m/s² | T3 | 0.1 °/s/g (max) | 0.1 °/s/g per row | same |
| Gyro K2 | 1/(rad/s) | T4a | 0.05 %FS | 0.05 %FS bow | same |
| Noise N, B, K | see T1 | T1 | 0.014 °/s/√Hz; 160/190 µg/√Hz | datasheet / assumed | same |
| Mag offset b_m (hard iron) | T | T10 | installation-specific | 1 µT | 0.2 µT |
| Mag K_m: scale factor, soft iron | – | T10 | installation-specific | 1 % | 0.2 % |
| Mag rotation to the accelerometer frame | rad | T10 | chip mounting | 2.0° | 0.2° |

### 4.5 Noise-density convention

`Sensor.*.Noise.White.PSD` is a one-sided amplitude density: the per-sample variance is PSD²/(2·Ts). For these samples the Allan coefficient is **N = PSD/√2**. `tests/integration/checkSensors.m` (N2, N3) checks this.

| | Datasheet | Allan N | Conventional |
|---|---|---|---|
| Gyro | 0.014 °/s/√Hz | 1.728e-4 rad/s/√s | ARW 0.594 °/√h (not 0.014·60 = 0.84) |
| Accel x, y | 160 µg/√Hz | 1.109e-3 m/s²/√s | VRW 0.0666 m/s/√h |

When comparing a measured ARW with a datasheet, confirm which convention the datasheet uses. `imuAllanFit` returns `EquivalentPSD = √2·N` in the `sensorSettings` convention.

---

## 5. Test equipment and conditions

| Item | Requirement | Reason |
|---|---|---|
| Calibration fixture | Machined cube (6 faces, T2 minimum) or rhombicuboctahedron (26 faces, recommended). Face angles known to ≤ 0.02° (measured on a CMM or with a height gauge and sine bar). | Fixture angle errors go directly into the misalignment and into the T4b turn angles: 0.05° is 0.087 % cross-axis, comparable to the 0.1 % target. A 3D-printed fixture should have its actual angles measured and used, or its tolerance carried in the budget (section 9). |
| IMU mounting | Flight PCB (or the avionics sled) clamped to the fixture with the flight screws and torque, registered to a fixture datum. | Mounting stress shifts MEMS bias and SF. The calibration is valid only for the mounted state. |
| Reference surface | Granite surface plate or bench, levelled to ≤ 0.02° with a calibrated electronic level. | A tilt changes the reference gravity direction. |
| Local gravity | `imuLocalGravity(latitude, height)` at the **bench** location, or a surveyed value. | At latitude −22°, 850 m, g = 9.78495 m/s², 0.221 % below g0 = 9.80665 m/s². Using g0 would put a 0.22 % error in every accelerometer SF. Normal gravity is within about 1e-4 of true gravity; survey it if the SF target is tighter. |
| Fixture heading | Bench orientation known to ±5° (compass or site plan). | Earth-rate removal (T3). Earth rate is 15.04 °/h; a 5° heading error leaves ≤ 1.3 °/h. |
| Rate table (T4a, T5; optional) | Single axis, rate accuracy ≤ 0.01 %, up to ≥ 1600 °/s, slip ring or on-board logging; radial arm with r ≥ 0.25 m for 20 g. | IEEE 1431 / 952 rate tests and the spin (centrifuge) test. |
| Indexing / dividing head (T4b alternative) | 90° steps accurate to ≤ 0.01°. | Gives known turn angles without a rate table. |
| Thermal chamber (T6) | Covers the predicted avionics-bay range with margin: pad soak in the sun, ascent cooling. Example: −10 to +50 °C. | Temperature model (SEN-21). |
| Data acquisition | Raw register values, the same range/ODR/filter settings and firmware as flight, MCU timestamps, BMI088 temperature register. Rotations (T4b, T4c) logged at ≥ 200 Hz where possible. | The calibration is valid only for the flight configuration. The rotation integration assumes the rate varies linearly between samples. |
| Environment | 23 ± 3 °C, no draughts on the board, no vibration sources on the bench, stable supply (flight battery or a regulated supply). | Reference conditions. |
| Magnetic environment (T10) | No steel, magnets, motors or power cables within about 1.5 m (wooden or plastic table, not a granite plate with a steel frame). Local field magnitude from IGRF/WMM at the bench; confirm homogeneity by reading \|B\| at a few points over the working volume (spread ≤ 0.2 µT). | The fit assumes one constant field. A 1 µT disturbance is about 2.4° of heading at the IREC site. |
| Instrument records | Each instrument (level, thermometer, rate-table encoder, CMM) listed with its calibration status. | Traceability (R9). |

---

## 6. Preparation

1. **Configuration record.** Record the IMU and board serial numbers, board revision, firmware hash, BMI088 register configuration (range, ODR, bandwidth), fixture ID and operator.
2. **Sign check.** With +x up the accelerometer x output shall be about +1 g. A positive (right-hand) rotation about +z shall give a positive z rate; repeat for x and y. Sign and axis-mapping errors are the most common real calibration fault; no fit can absorb them silently because they give K entries near −1 or permutations.
3. **Self-test.** Run the BMI088 accelerometer self-test and gyroscope built-in self-test as described in the datasheet; record pass/fail.
4. **Warm-up.** Power the IMU on the fixture until the BMI088 temperature changes by less than 0.05 K/min. Record how long that takes and use it as the minimum warm-up for later sessions. Keep logging: the last ≥ 60 s of the warm-up are the "initial static period" that `imuStaticSegments` uses as its noise reference.

---

## 7. Test procedures

Each test lists its objective, set-up, steps, data reduction and outputs. Acceptance limits are in section 10.

### T1 Static noise characterization (Allan variance)

- **Objective:** N, B, K (and Q, R) per axis (R4, R5). These are the inputs that SEN-02 and VAL-01 lack.
- **Set-up:** IMU on the fixture, one position (+z down), on the isolated bench, constant temperature.
- **Steps:** after warm-up, record **≥ 6 h** static (3 h minimum). The record should be several times the longest cluster time of interest. With the current model the gyro white-noise and random-walk lines cross at about 100 s; in the simulation a 6 h record gives the random-walk coefficient K to within about ±30 %.
- **Reduction:** `runImuAllan(file, config)` (section 8.1) runs the record checks and these steps, and writes the plots and suggested settings: `imuAllanDeviation` (overlapping estimator, 1σ error bars from R12) → `imuAllanFit` (nonnegative least squares of the five IEEE terms on σ², iteratively reweighted with the fitted model so that points that scattered low do not bias K). Also inspect a PSD for spectral lines (fans, pumps, switching regulators).
- **Outputs:** `Noise.White.PSD = √2·N`, `Noise.Brown.Sigma = K`, and B (compare with `Noise.Pink.Sigma`; the pink-noise filter is flat below about 0.5 Hz, so this match is only approximate, SEN-11). `MEKF.sigma_bg` and `MEKF.sigma_ba` are matched to the Brown values and must change together with them.
- **Simulated reference (current `sensorSettings` noise, one 6 h realization, Figure 1):** gyro ARW 0.61 °/√h, BI 2.5 °/h, RRW 32 °/h/√h, Allan floor 5.0 °/h at 114 s. Accel VRW 0.069 m/s/√h, BI 0.08 mg, bias random walk 4.6 mg/√h, Allan floor 0.11 mg at 3 s. BI and RRW vary by about ±30 % between realizations. The accelerometer floor at 3 s comes from the arbitrary 5 mg/√h Brown term; T1 will replace it.

![Allan deviation of the simulated gyroscope (left) and accelerometer (right), three axes with error bars and fitted model, against the datasheet white-noise line](../figures/imu-cal-allan.png)

*Figure 1. Allan deviation of a simulated 6 h static record (`runImuAllan('simulate')`). Points are the three axes with 1σ error bars, lines the fitted IEEE model, grey the datasheet white noise (slope −1/2). Read N on the −1/2 slope at τ = 1 s, the bias instability at the flat floor, and the random walk on the +1/2 slope. Beyond about a tenth of the record length the points scatter widely, so fit them with their error bars, not by eye.*

### T2 Accelerometer multi-position static test (multipoint tumble)

- **Objective:** b_a and the full K_a (R2 multipoint tumble).
- **Set-up:** fixture on the surface plate; positions from `imuCalibrationDesign`:
  - `'six'` (minimum): +x, −x, +y, −y, +z, −z up.
  - `'twentysix'` (recommended): −z, +z, −y, +y, −x, +x, then the 12 edges (45°), then the 8 corners (54.7°), each followed by its opposite. Each axis then sees 0, ±0.577, ±0.707 and ±1 g, and the extra positions give redundancy for verification.

  ![Left: the 26 up directions on a unit sphere, coloured by faces, edges and corners. Right: the input on the x, y and z axes along the 51-position sequence](../figures/imu-cal-positions.png)

  *Figure 2. Left: the 26 positions as up directions in the fixture frame, 6 faces (1 g on one axis), 12 edges (0.707 g on two) and 8 corners (0.577 g on three). Right: the input each accelerometer axis sees along the recommended forward + reverse sequence of 51 dwells. Every axis gets 0, ±0.58, ±0.71 and ±1 g, and the reverse pass mirrors the forward pass.*
- **Steps:**
  1. Keep the warm-up tail (≥ 60 s static).
  2. Run the positions forward, then back in reverse order (A-B-B-A; the last position is not repeated). Opposite faces are measured consecutively, and the reverse pass cancels a linear bias drift.
  3. Dwell **30 s** per position (10 s minimum). Turn the fixture by hand in about 4 s, smoothly, keeping it on the plate.
  4. Log the position labels in order. The data reduction relies on the detected static intervals matching that list.
- **Dwell time:** white-noise-only standard uncertainty predicted by `imuCalibrationDesign`, BMI088 noise, linear model:

  | Design | Dwell | Accel bias | Accel SF / cross-axis | Gyro bias | Gyro G |
  |---|---|---|---|---|---|
  | six | 10 s | 17 µg | 0.0030 % | 4.6 °/h | 0.0022 °/s/g |
  | six | 30 s | 10 µg | 0.0017 % | 2.7 °/h | 0.0013 °/s/g |
  | six | 60 s | 7 µg | 0.0012 % | 1.9 °/h | 0.0009 °/s/g |
  | twentysix | 30 s | 5 µg | 0.0008 % | 1.3 °/h | 0.0006 °/s/g |

  Averaging longer than the Allan floor time (T1) does not help. In practice the bias random walk during the run and the Type B terms of section 9 dominate these numbers: in the full-noise simulation of the recommended sequence the accelerometer bias drifted 7.5 mg over 30 min.

  ![Standard uncertainty of one dwell mean against dwell time for the accelerometer and gyroscope: white-noise prediction against the full noise model](../figures/imu-cal-dwell.png)

  *Figure 3. Standard uncertainty of a single dwell mean against dwell time (x axes). Blue is the white-noise model the table is built from; orange is the full noise model, i.e. the Allan deviation at τ = T. Past the floor (accelerometer 113 µg at 3 s, set by the assumed 5 mg/√h bias random walk; gyro 5.0 °/h at 114 s), a longer dwell makes the mean worse. That is why the sequence uses short dwells repeated forward and reverse rather than long ones.*
- **Reduction:** `runImuCalibration(file, config)` (section 8.1) runs T2, T3 and T4b/T4c in one pass. The steps are `imuStaticSegments` → `imuAccelCalibrate` with `Method 'known'`, `Up` = the logged positions, `Gravity = imuLocalGravity(...)`, `Sigma = Std./sqrt(Count)`. Use the **linear** model: in a 1 g tumble the quadratic term is 0.2 mg at 1 g, below the bias random walk. In the full-noise simulation the quadratic fit returned K2 = [0.71, −0.17, 2.08] × truth. Take K2 from T5 instead.
- **Outputs:** b_a, K_a, their covariance, residuals, χ²/dof.

**T2-U (field variant, unknown orientations).** Without a fixture, hold the IMU still in **≥ 18** (9 minimum) well-spread orientations and use `Method 'unknown'`. It needs only |f| = g, but then K is lower-triangular in a sensor-defined frame (x along the sensor x axis, y in the sensor xy-plane), K2 is not estimated, and the rotation to the body is unobservable: do T8. In the simulation, 24 orientations recovered bias, SF and non-orthogonality within 2σ of their reported uncertainty.

### T3 Gyro static bias and g-sensitivity

- **Objective:** b_g and the 3×3 G (R3).
- **Set-up / steps:** same data as T2; no extra bench time.
- **Earth rate:** the gyro senses Earth rate, Ω_E = 7.292115e-5 rad/s (15.04 °/h). At latitude −22° that is 13.9 °/h horizontal and 5.6 °/h vertical, comparable to the bias uncertainty. Remove it with `imuEarthRate(latitude, attitude)`, where attitude is the fixture → NED rotation of each position. Use `imuCalibrationDesign(...).Rotation` only if the fixture's reference face points north; otherwise build the attitudes from the measured heading. Without removal, Earth rate aliases into G: in the simulation the G error grew to 2.5σ.
- **Reduction:** `imuGyroStaticCalibrate(gyroMeans, fHat, struct('EarthRate', ..., 'Sigma', ...))`, with fHat the T2-corrected accelerometer means.
- **Outputs:** b_g, G. The bench bias is not the flight bias: the MEKF re-estimates it on the pad. The bench value is used for screening, repeatability (T7) and the MEKF prior.

### T4 Gyro scale factor and misalignment

Three methods, in order of accuracy.

**T4a Rate table (preferred; R3, R4).**
- Mount each gyro axis in turn on the table axis, vertical. Use rates ±{10, 50, 100, 200, 500, 1000, 1500} °/s plus 0, with 10 s dwell after the rate settles.
- Reference rate = table rate + Earth rate in the fixture frame. The vertical component of Earth rate is constant. The horizontal component averages out over whole revolutions, so choose dwell times that give integer revolutions where possible.
- Remove G·f with the T3 G (f is 1 g along the table axis).
- **Reduction:** `imuGyroRateCalibrate` (linear, and quadratic for K2_g). It also reports the BFSL nonlinearity (%FS) and the asymmetry.
- In the simulation the fit recovered K and K2 within 2σ. The model's 0.05 %FS one-sided bow appears as a 0.022 %FS BFSL nonlinearity and, in the separate positive/negative fits, as a 0.04 % asymmetry.

**T4b Indexed rotations (angular displacement), no rate table.**
- The T2 sequence itself is the test: each turn between two known fixture attitudes is a known rotation `R_start'·R_end`.
- **Reduction:** `imuGyroRotationCalibrate(gyro, Ts, seg.Motion, struct('Rotation', ...), struct('Bias', b_g, 'GSensitivity', G, 'SpecificForce', fSamples, 'EarthRateNED', ..., 'StartAttitude', ...))`. It integrates the corrected rate over each turn and fits the 9 entries of K⁻¹ (Levenberg–Marquardt).
- Accuracy is set by the fixture face angles (a 0.05° error on a 90° turn is 0.056 % SF). The noise contribution is small: with 25 turns at 50 Hz the simulation gives σ_SF ≈ 0.008 % (white noise only), and 0.003–0.006 % with 50 turns and the full noise model.

**T4c Gravity-referenced turns (field method, R13).**
- Use the same turns, referenced to the accelerometer gravity directions before and after each turn (`struct('GravityStart', ..., 'GravityEnd', ...)`). It needs no fixture, only a calibrated accelerometer, and K comes out relative to the accelerometer frame.
- The turns must tilt the gravity vector (a turn about the vertical is invisible), about all three axes in both directions.
- Earth rate cannot be removed without the heading. It biases K by about Ω_E·t_turn/θ_turn ≈ 2e-4 for 4 s, 90° turns.

For all three methods, keep the IMU near the rotation centre. Centripetal acceleration does not affect the gyro fit, but it corrupts G·f if the turns are fast.

### T5 High-g accelerometer test (spin arm / centrifuge)

- **Objective:** K2_a and the scale factor at boost g-levels (R6). This test is specific to rockets: the IREC boost reaches about 17–19 g. There, the model's 0.5 %FS bow is **60 mg**, against 0.2 mg at 1 g. A 1 g tumble cannot determine it: with white noise only, the twenty-six-position tumble gives K2 with a 6 % (1σ) uncertainty, and with the bias random walk the estimate is meaningless (T2).
- **Set-up:** rate table with a radial arm, IMU at radius r. Each axis is radial in turn, both inward and outward (re-mount), at 2, 5, 10, 15 and 20 g, with another axis vertical. Add the six static positions.
- **Reference:** f = ω²·r toward the spin axis, plus 1 g up. r is measured to the sensing element. Its uncertainty gives an SF uncertainty δr/r; use two radii if the element position in the package is uncertain (IEEE 836 practice). For 20 g at r = 0.25 m the rate is about 1600 °/s, which also exercises the gyro on the spin axis.
- **Reduction:** `imuAccelCalibrate` with `SpecificForce` (3×P, m/s²) and `Model 'quadratic'`. In the simulation this gives K2 with a 0.02 % (1σ) uncertainty.
- **If T5 is not possible:** keep K2 = 0 in the correction and carry the datasheet nonlinearity (up to about 60 mg at 17 g) in the navigation error budget (NAV-08, NAV-19).

![Second-order accelerometer error against specific force from 0 to 24 g, 0.21 mg at 1 g and 60 mg at 17 g, with the tumble and boost ranges shaded](../figures/imu-cal-nonlinearity.png)

*Figure 4. Second-order error of the model's 0.5 %FS accelerometer nonlinearity (K2 = 2.1e-5 per m/s²): 0.21 mg at 1 g, 60 mg at 17 g. A gravity tumble only covers the narrow band on the left. In the simulation, the twenty-six-position tumble gives K2 with a 6 % standard uncertainty (white noise only), the 2–20 g spin arm with 0.02 %.*

### T6 Thermal test

- **Objective:** b(T) and SF(T) (SEN-21; R2/R3 temperature sensitivity).
- **Steps:** at ≥ 5 soak temperatures across the range (e.g. −10, 5, 20, 35, 50 °C), soak until the BMI088 temperature changes < 0.1 K in 10 min. Then repeat T2 + T3 (and T4b if the fixture can be turned without opening the chamber: rotary feed-through or a rate table in the chamber). If it cannot be turned, measure the bias in one orientation per soak and run the full T2 at 2–3 temperatures. Visit the temperatures both rising and falling to check for hysteresis.
- **Reduction:** `imuThermalFit(T, values, order)` (order 1 or 2; use at least order + 2 temperatures so the residual checks the model) → `imuThermalEvaluate`. `imuCalibrationApply` uses `Thermal.Bias` (absolute bias vs T) and `Thermal.ScaleFactor` (relative SF change vs T).

### T7 Repeatability

- **Turn-on to turn-on:** ≥ 5 power cycles (≥ 10 min off) on the same day, T2 + T3 each time.
- **Day to day:** T2 + T3 on ≥ 3 different days.
- **Integration and events:** repeat T2 + T3 after integration into the avionics bay (mounting stress), and after any shock event (drop, hard landing).
- **Outputs:** the standard deviation of b, SF, non-orthogonality and rotation between runs. These usually dominate the bench Type A uncertainty and set the `calibrated` profile values (section 11) and the MEKF bias priors (NAV-21).

### T8 Body alignment

- **Objective:** the IMU-to-airframe rotation, which a sensor-only calibration cannot observe.
- **Steps:** with the assembled airframe (or the avionics sled in a jig that reproduces the airframe interface), take 60 s static at two or three known attitudes. For example: level on V-blocks at a known roll index (specific force along body −z), and nose up against a square (along +x).
- **Reduction:** `imuBodyAlignment(fCal, fBody)` (Wahba's problem by SVD) → C; the body-frame matrix is `K·C'`. In the simulation the residual was 0.001° (noise-limited). The real limit is the airframe datum (V-block level, roll index): budget it (section 9).
- **Simpler alternative:** do T2 in a fixture that **is** the airframe interface. K then includes the mounting rotation directly.

### T9 Verification

- **Independent check:** on a different day, apply the calibration to a new set of positions (e.g. the twenty-six positions, or 45° positions not used in the fit) and to known turns. Check |f̂| − g, the gravity-direction errors and the integrated turn angles against 3× the combined standard uncertainty. A calibration that only fits its own data is not verified (R5, R9).
- **Pre-launch field check:** before each launch campaign, a short T2-U (≥ 12 orientations) with the flight-ready avionics. K and b shall agree with the bench calibration within the expanded uncertainty.

### T10 Magnetometer calibration (hard iron, soft iron, alignment to the IMU)

- **Objective:** the magnetometer offset b (sensor offset plus hard iron), the 3×3 matrix K (scale factor, soft iron, cross-axis) and the rotation of the magnetometer to the calibrated accelerometer frame, so that the corrected field `K\(y − b)` is in the frame the navigation filter uses. Uncalibrated, the stressed profile's 1 µT hard iron, 1 % soft iron and 2° chip mounting give a field-direction error of up to 5.6°, which the full-vector magnetometer update turns into attitude error (NAV-07, NAV-32).
- **Configuration:** the **installed** state. Hard and soft iron come from the batteries, screws, connectors and wiring around the chip, so calibrate the avionics bay (or the sled with its batteries and wiring) as it flies, powered as in flight. Repeat after any change near the magnetometer.
- **Steps:** in the magnetic environment of section 5, take ≥ 24 static orientations (10 s each) spread over the whole sphere of field directions. Vary the heading as well as the tilt: for example the twenty-six-position fixture at three headings about 120° apart, or a hand rotation with stops in random orientations. Log the magnetometer and the accelerometer together. A known fixture heading is **not** needed.
- **Reduction:** log the magnetometer as columns `mx, my, mz` next to the accelerometer and gyro (Appendix B) and run `runImuCalibration` with `config.Mag.FieldMagnitude` (and `config.Mag.Inclination` for the acceptance check), either on the T2 session itself or with a separate T10 log in `config.Mag.Log` (section 8.1). The tool takes the mean field of every static interval and the up direction of the **calibrated** accelerometer in it (T2, or T2 + T8 for the body frame) and calls `imuMagCalibrate(magMean, struct('FieldMagnitude', |B|, 'Up', up, 'Sigma', magStd))`. Step 1 is an ellipsoid fit with \|B\| equal to the local field (b and K up to a rotation). Step 2 finds the rotation to the accelerometer frame from the dot-product invariant: at one site the angle between gravity and the field is the same in every orientation, so u·(R h) = −sin(inclination) for every position.
- **Checks:** the estimated inclination shall agree with IGRF/WMM at the bench within 0.5° (a larger difference means a disturbed field or a wrong accelerometer frame), and the RMS \|B\| residual shall be consistent with the noise of the means.
- **Simulation result** (`checkImuCalibration` H, stressed profile, 24 random orientations): hard iron within 1.3σ (residual 0.007 µT), residual soft iron 0.03 %, alignment residual 0.02° (reported σ ≈ 0.01°), inclination error 0.008°; the corrected field direction is within 0.06° over 500 new orientations, against 5.6° raw. Through the log path (`checkImuCalibration` I: the simulated 26-position session with the magnetometer, one heading, white, pink and random-walk noise): every estimate within 2.9σ, residual soft iron 0.07 %, rotation 0.03°, inclination 0.03°, corrected direction within 0.10°. The 100 nT pink noise makes the interval means scatter more than their white noise (χ²/dof 4, FLAG), so the a-posteriori covariance is used. A real bench adds field inhomogeneity and the accelerometer's own residual misalignment, which the magnetometer inherits.

#### Proposed T10 comparison with Kok and Schön

**Research proposal, 2026-12-14.** The [thermal-off study](../reviews/review-issues.md#nav-07-thermal-off-study)
identified mounting misalignment and hard-iron bias as leading contributors to
attitude inconsistency in simulation. T10 remains the implemented procedure.
The project has yet to evaluate the maximum-likelihood refinement in R16.

An ellipsoid fit can recover the field magnitude while leaving a rotation
undetermined. [`imuMagCalibrate`](../../src/navigation/calibration/imuMagCalibrate.m)
already resolves that rotation when supplied with calibrated accelerometer
directions (`Up`). Kok and Schön use a related initialization, then refine the
parameters offline using the time history of gyroscope, accelerometer and
magnetometer measurements. Static interval means alone omit the motion
needed for that refinement.

For a comparison, retain synchronized samples through slow rotations and
stationary intervals in a spatially uniform, stable field. The method assumes
negligible translational acceleration and fixed sensor geometry. Boost and
coast logs violate the gravity-based calibration assumption. Reserve them for
evaluating the resulting estimates. Keep T11's time-varying interference
survey separate. See [R16, sections 5–7 and 9](https://arxiv.org/pdf/1601.05257).

Use the same bench sessions for both fits and reserve independent sessions
with known reference orientations for validation. Compare field **direction**
error as well as magnitude residuals, repeatability and computation time.
Report the reference frame and its uncertainty so that alignment to the IMU
can be distinguished from alignment to the airframe (T8). Then use the
[paired simulation comparison](monte-carlo.md#comparing-magnetometer-calibrations)
to assess attitude accuracy and covariance consistency separately.

### T11 Magnetic interference survey (servo, pyro and other switched loads)

- **Objective:** how much the avionics' own currents disturb the magnetometer: the airbrake servo moving and holding under load, the pyro channels firing, and any other switched load near the chip (radio transmit, camera, heaters). The navigation filter skips a magnetometer sample when the field magnitude differs from the onboard model by more than 10 % or the innovation exceeds its gate (NAV-24), but a disturbance that changes the field direction slowly is absorbed as attitude error before the innovation grows. In the scratch study of NAV-24 (calibrated profile, offset fixed in the body for 8 s of coast): 3 µT gave 15.6° of attitude error, undetected; 10 µT gave 29° with the gate (114° without); a 20 µT, 50 ms spike was rejected.
- **Configuration:** the installed state of T10, powered from the flight batteries, in the magnetic environment of section 5, bay static.
- **Steps:**
  1. 60 s static baseline.
  2. Airbrake servo: the flight deployment sequence (retracted → full → retracted) five times, then 30 s held at full deployment against a representative load (a spring or weight giving the expected hinge moment). Log the servo command and, if possible, its current.
  3. Pyro channels: fire each channel three times into a dummy load with the flight e-match resistance and firing current (no energetic material), with the bay closed as in flight. Log the channel command.
  4. Other switched loads: on and off three times each.
  5. 60 s static baseline at the end.
- **Reduction:** apply the T10 correction, subtract the static baseline, and for every event report the peak change of each component and of \|B\| [µT], its duration, the change while the servo holds, and the direction change `atan(|ΔB⊥| / |B|)` with ΔB⊥ the part perpendicular to the field. `imuLogRead` reads the log (`mx, my, mz`, Appendix B); there is no dedicated reduction tool yet.
- **Use of the results:** record them under NAV-24 in the review ledger. A source with a sustained change above the T10 offset target (0.2 µT) should be moved away from the magnetometer, or the magnetometer updates skipped while it is active (a NAV-24 option that is not implemented).

---

### T12 GNSS velocity delay (receiver against IMU)

- **Objective:** the effective delay of the MAX-M10S velocity relative to its fix timestamps. Navigation's optional GNSS velocity update (review item NAV-20, `MEKF.gnss_vel_enabled`) predicts the measured velocity back by `MEKF.gnss_vel_lag`. In the 2026-12-16 simulation study an unmodelled delay of a few hundredths of a second made the update worse than none. With the delay known to about 0.02 s, the update cut the coast vertical-speed error by a factor of 5–14. The update stays off until this test is done.
- **Configuration:** the flight receiver, antenna, firmware and settings: navigation rate 10 Hz, the dynamic model chosen for flight (for example *airborne < 4 g*), and the same UBX messages (NAV-PVT velocity and `sAcc`). Log the IMU at its flight rate and the receiver on the same clock. Use the receiver's time pulse or a timestamp taken at message reception, and record which one; a constant transport delay is part of the measured delay only if the flight software timestamps the same way.
- **Steps:** under open sky, on a vehicle that can hold long accelerations: a car, or a cart on a straight road.
  1. 60 s static, for the accelerometer bias and the GNSS fix.
  2. At least 20 runs of the cycle *accelerate hard for 3–6 s, cruise, brake hard for 3–6 s, stop*, with no gear changes during a push if possible.
  3. Optionally, the same with turns, for the horizontal axes.
  4. 60 s static at the end.

  Keep the accelerations slow and sustained, like the rocket's coast. A lag's delay falls with frequency: a 0.1 s first-order lag shows 58 ms on a ramp and 44 ms on 1–1.5 Hz manoeuvres, so vibration-like excitation underestimates it.
- **Reduction:** form the kinematic acceleration in the frame of the GNSS velocity.
  - For a straight-line test, the calibrated along-track accelerometer axis.
  - Otherwise, `C_nb·f + g` from an attitude solution, such as the post-flight Navigation replay.
  - Run `gnssVelocityDelayEstimate(imuTime, acceleration, gnssTime, gnssVelocity)`. It compares each GNSS velocity change between fixes with the IMU integral over the same interval shifted by a trial delay, and fits a constant acceleration bias.
  - It returns `Delay`, its `DelaySigma`, the residual RMS, and `EquivalentLagTau`: the first-order receiver lag of the Sensors model (`Sensor.GPS.VelocityOutput.LagTau`) with the same ramp delay. `AtRangeEdge` means the search range (default 0–0.3 s) must be widened.
  - `checkGnssVelocityDelay` verifies the tool on synthetic logs.
- **Checks:** `DelaySigma` ≤ 5 ms. Delays from separate sessions agree within 10 ms. The residual RMS of the velocity differences is consistent with the receiver's reported `sAcc` (about √2·sAcc).
- **Use of the results:** set `MEKF.gnss_vel_lag` to `Delay` and `Sensor.GPS.VelocityOutput.LagTau` to `EquivalentLagTau`. Record the session in the review ledger under NAV-20, then run the Monte Carlo comparison with the update on before switching its default (decision 45).

## 8. Data reduction (MATLAB)

### 8.1 Tools: `runImuCalibration` and `runImuAllan`

Both tools take a **simulated** session (no argument, or `'simulate'`) or a **real** log (a `.csv` or `.mat` file, or a log struct). Real and simulated data go through the same reader, `imuLogRead`. A simulated session is generated in the reader's format (`imuCalibrationSimulateLog`, with the Sensors error law of `sensorSettings.m`), and `runImuCalibration` writes it to CSV. A rehearsal therefore produces a file that the real-data path can be checked on.

```matlab
% Rehearsal with simulated data (BMI088 'stressed' errors), files in calibration/sim
report = runImuCalibration('simulate',struct('OutputDirectory','calibration/sim'));
noise  = runImuAllan('simulate',struct('OutputDirectory','calibration/sim'));

% Real bench session (T2, T3, T4c): labeled CSV in SI units (Appendix B)
report = runImuCalibration('logs/bench_2026-12-05.csv',struct( ...
    'Latitude',-22.0,'Height',850, ...                      % the bench, not the launch site
    'OutputDirectory','calibration/2026-12-05','Name','imu-SN123-2026-12-05'));

% Real static record (T1) from a logger that writes raw counts, microsecond
% timestamps, its own column names and the chip axes turned 90 deg on the board
noise = runImuAllan('logs/static_6h.csv',struct( ...
    'OutputDirectory','calibration/2026-12-05','TimeRange',[600 inf], ...   % drop 10 min
    'Read',struct('Columns',struct('Time','time_us','Acc',{{'acc_x','acc_y','acc_z'}}, ...
        'Gyro',{{'gyr_x','gyr_y','gyr_z'}},'Temperature','temperature'), ...
        'TimeUnit','us','AccUnit','counts','GyroUnit','counts', ...
        'AccRange',24,'GyroRange',2000,'AxisMap',[0 1 0; -1 0 0; 0 0 1])));

% Real bench session with the magnetometer (T2 + T10 in one log): the field at
% the bench from IGRF/WMM (example values), magnetometer columns in uT
report = runImuCalibration('logs/bench_2026-12-05.csv',struct( ...
    'Latitude',-22.0,'Height',850,'OutputDirectory','calibration/2026-12-05', ...
    'Name','imu-SN123-2026-12-05','Read',struct('MagUnit','uT'), ...
    'Mag',struct('FieldMagnitude',23.5e-6,'Inclination',-38.0)));   % [T], [deg] positive down

% T10 as a separate hand-rotation log (starts with 60 s at rest), with the
% accelerometer calibrated from the T2 session
report = runImuCalibration('logs/bench_2026-12-05.csv',struct( ...
    'Mag',struct('Log','logs/mag_2026-12-05.csv','FieldMagnitude',23.5e-6,'Inclination',-38.0)));

% Rehearsal of T10 with simulated data in the same field
report = runImuCalibration('simulate',struct('Simulation',struct('MagField', ...
    23.5e-6*[cosd(-38)*cosd(-21); cosd(-38)*sind(-21); sind(-38)])));
```

**`runImuCalibration`** (tests T2, T3, T4b/T4c):

| Step | Behaviour |
|---|---|
| Static intervals | `imuStaticSegments`; the log must start with ≥ 60 s at rest (its noise reference). |
| Positions | With a label column, each interval takes the most frequent label inside it, so skipped or repeated positions are handled. Unlabeled intervals are dropped with a note. Without labels, the intervals must match `Design`/`Sequence` one to one, otherwise the tool stops (`runImuCalibration:PositionCount`) rather than mis-assign positions. `Design 'unknown'` is the hand tumble (T2-U). |
| Accelerometer | `imuAccelCalibrate`, linear model by default. If χ²/dof > 2 (drift or colored noise, as with the current 5 mg/√h bias random walk), it refits with the a-posteriori covariance and says so. |
| Gyro bias, G | `imuGyroStaticCalibrate`. `EarthRate 'vertical'` (default for real logs) removes only the heading-free vertical Earth rate. `'full'` (default for simulations, which follow the design heading) needs every position set with the design heading. In the simulation, leaving the horizontal part in moved the gyro bias by 7.7 °/h. |
| Gyro K | `imuGyroRotationCalibrate`. `GyroMethod 'gravity'` (default, T4c) works for any heading. `'rotation'` (T4b) needs an indexed fixture. Turns smaller than 10° or across a time gap are not used. The real sample times are integrated, so jitter is handled. |
| Magnetometer (T10) | Runs when the log, or `config.Mag.Log`, has magnetometer data (`config.Mag.Enabled` `'auto'`/`true`/`false`), and then needs `config.Mag.FieldMagnitude` (it stops rather than assume a field). Per static interval with at least `MinSamples` (10) readings: the mean field and the calibrated accelerometer's up direction, then `imuMagCalibrate`; ≥ 10 intervals are needed, 18 or more recommended. If χ²/dof > 2 (pink noise, an inhomogeneous field, held readings of a slower magnetometer) it refits with the a-posteriori covariance and says so. A separate T10 log uses its own static intervals and the accelerometer calibration of the main log. |
| Acceptance | Section 10 checks with the guarded decision rule, plus the k = 2 Type A uncertainty against the `calibrated` targets. With T10: intervals used, field-direction coverage (3 × smallest eigenvalue of the scatter of the corrected directions ≥ 0.3, and the length of their mean ≤ 0.5: project heuristics for a well-conditioned ellipsoid fit; a single plane of rotation or one hemisphere fails them), inclination against `config.Mag.Inclination` (0.5°), χ²/dof, \|B\| residual, rotation to the accelerometer frame (INFO; tens of degrees means a wrong `MagAxisMap`), and the offset, soft-iron and alignment uncertainties. `report.Passed` is false if any row FAILs. |
| Outputs | `<Name>-report.json`, `<Name>.mat` (`cal` struct for `imuCalibrationApply`, `report`, and `calMag` when T10 ran: `NavCalibrationSource 'file'` loads it), `<Name>-suggested-settings.txt` (`calibrated` profile magnitudes and the correction parameters, **not applied**), `<Name>-segments.png`, `<Name>-residuals.png`; a simulated run adds `<Name>-simulated-log.csv` and `report.Truth` (errors against the injected parameters, including the magnetometer when `Simulation.MagField` is set). |

**`runImuAllan`** (test T1):

| Step | Behaviour |
|---|---|
| Record checks | Length (≥ 3 h, 6 h recommended), time gaps, timing jitter, steps between consecutive 10 s means (handling, bumps), temperature range. Slow drift is not flagged: it is what the analysis measures. |
| Gaps | `GapPolicy 'longest'` (default) analyses the longest gap-free stretch; `'error'` stops. |
| Analysis | Optional block averaging (`Decimate`), then `imuAllanDeviation` and `imuAllanFit` per axis. Results in SI and conventional units, compared with `sensorSettings.m`. |
| Outputs | `<Name>-report.json`, `<Name>-gyro.png`, `<Name>-acc.png` (Allan deviation with error bars, fitted model and the settings' white-noise line), `<Name>-suggested-settings.txt` (`Noise.White.PSD = √2·N`, `Noise.Brown.Sigma = K`, matched `MEKF.sigma_bg`/`sigma_ba`; **not applied**). |

Simulated session results (defaults, 2026-11-30): `runImuCalibration` takes about 30 s including figures (most of it MATLAB's graphics start-up and the turn integration). It recovers every injected parameter within 2.4σ: accelerometer SF [1.01, −0.99, 0.50] % for a true [1, −1, 0.5] %, gyro board rotation [0.666, −0.661, 0.340]° for a true [0.667, −0.667, 0.333]°. The `stressed` profile puts every error at its datasheet limit, so its limit checks come out FLAG or FAIL by construction; the tool notes this. `runImuAllan` on 6 h takes about 15 s with figures and recovers N to 0.2 %.

![Accelerometer and gyroscope time series of the simulated 30 min bench session, with the 51 detected static intervals shaded](../figures/imu-cal-session.png)

*Figure 5. The default simulated session that `runImuCalibration('simulate')` processes: 120 s warm-up, 26 positions forward and 25 back, 30 s dwells and 4 s turns, 30 min in total. The shaded bands are the 51 static intervals found by `imuStaticSegments`; the turns between them feed the gyro fit. A real log should look the same.*

![Accelerometer and gyro static residuals per position and gyro turn residuals of the simulated session](../figures/imu-cal-residuals.png)

*Figure 6. Residuals of the same session. The accelerometer residuals (±2 mg) and gyro static residuals (up to 40 °/h) wander slowly with the injected bias random walk, far above the white-noise level of a 30 s mean (10 µg, 2.7 °/h). That is why the tool switches to the a-posteriori covariance when χ²/dof > 2. The turn residuals stay below 0.21°. A position that moved during its dwell, or carries the wrong label, stands out as a single jump against this slow pattern.*

![Estimate minus injected value with expanded-uncertainty bars, for bias, scale factor, non-orthogonality and mounting rotation of both sensors](../figures/imu-cal-errors.png)

*Figure 7. Estimate minus injected value for every parameter of the simulated session, with the expanded uncertainty U = 2σ the tools report. 23 of the 24 intervals contain zero. The gyro y scale factor misses by 0.036 % against U = 0.030 % (2.4σ), which is about what 24 parameters at k = 2 should give: the reported uncertainties are realistic.*

### 8.2 Building blocks

| Function | Step |
|---|---|
| `imuLogRead`, `imuLogWrite` | Real or simulated log in and out (units, columns, axis map, gaps) |
| `imuCalibrationSimulateLog`, `imuLoadSensorSettings` | Simulated bench or static log from `sensorSettings.m` |
| `imuParsePositionLabel` | Position label → up vector |
| `imuLocalGravity` | WGS-84 normal gravity at the bench |
| `imuEarthRate` | Earth rate in NED or in each fixture position |
| `imuCalibrationDesign` | Positions, attitudes, predicted uncertainty |
| `imuStaticSegments` | Static interval detection, per-interval means, turn sample ranges |
| `imuAccelCalibrate` | T2 (known), T2-U (unknown), T5 (SpecificForce, quadratic) |
| `imuGyroStaticCalibrate` | T3 |
| `imuGyroRateCalibrate` | T4a |
| `imuGyroRotationCalibrate` | T4b (Rotation), T4c (Gravity) |
| `imuBodyAlignment` | T8 |
| `imuMagCalibrate` | T10 (ellipsoid fit; alignment to the accelerometer frame) |
| `imuAllanDeviation`, `imuAllanFit` | T1 |
| `imuThermalFit`, `imuThermalEvaluate` | T6 |
| `imuCalibrationApply` | Correction of raw samples |
| `imuNavigationCalibration` | Calibration results → parameters of the Navigation `Calibration Correction` block (NAV-18) |
| `imuSimulatedBenchCalibration` | Simulated T2/T3/T4 + T10 session of given sensors → block parameters with uncertainties |
| `imuCalibrationDecompose` | K → ScaleFactor, NonOrthogonality, MountingRotation, with standard uncertainties |
| `imuCalibrationSimulate` | Synthetic data with the Sensors error law (verification, rehearsal) |

Convert raw counts to SI with the **nominal** sensitivity (1365 LSB/g, 16.384 LSB/(°/s)) before reduction; K then absorbs the sensitivity error. `imuLogRead` does this with `AccUnit`/`GyroUnit 'counts'`. The pipeline below is what `runImuCalibration` does for a twenty-six-position bench log, written out for custom reductions:

```matlab
setupRocketGNC;
L = readtable('imu_bench_log.csv');
t = L.t.'; acc = [L.ax L.ay L.az].'; gyro = [L.gx L.gy L.gz].';
latitude = -22.0; height = 850;                   % bench location
g = imuLocalGravity(latitude,height);
D = imuCalibrationDesign('twentysix');
up = [D.Up D.Up(:,end-1:-1:1)];                    % forward + reverse pass
attitude = cat(3,D.Rotation,D.Rotation(:,:,end-1:-1:1));   % replace with measured headings
seg = imuStaticSegments(t,acc,gyro,struct('Temperature',L.temp.'));
assert(numel(seg.Count)==size(up,2),'Detected %d static intervals, expected %d.', ...
    numel(seg.Count),size(up,2));

calA = imuAccelCalibrate(seg.Acc.Mean,struct('Method','known','Up',up,'Gravity',g, ...
    'Sigma',seg.Acc.Std./sqrt(seg.Count)));                          % T2
fStatic = imuCalibrationApply(struct('Acc',calA),seg.Acc.Mean);
calG = imuGyroStaticCalibrate(seg.Gyro.Mean,fStatic,struct( ...
    'EarthRate',imuEarthRate(latitude,attitude), ...
    'Sigma',seg.Gyro.Std./sqrt(seg.Count)));                         % T3
turns = size(seg.Motion,2);
Rref = zeros(3,3,turns);
for s = 1:turns, Rref(:,:,s) = attitude(:,:,s).'*attitude(:,:,s+1); end
calK = imuGyroRotationCalibrate(gyro,median(diff(t)),seg.Motion, ...
    struct('Rotation',Rref),struct('Bias',calG.Bias,'GSensitivity',calG.G, ...
    'SpecificForce',imuCalibrationApply(struct('Acc',calA),acc), ...
    'EarthRateNED',imuEarthRate(latitude),'StartAttitude',attitude(:,:,1:turns)));   % T4b

cal.Acc = calA;
cal.Gyro = struct('Bias',calG.Bias,'K',calK.K,'K2',zeros(3,1),'G',calG.G);
eAcc = imuCalibrationDecompose(calA.K,calA.CovarianceK);           % SF, N, rotation + std
eGyro = imuCalibrationDecompose(calK.K,calK.CovarianceK);
```

**Notes:**
- `Sigma = Std/√Count` assumes white noise. If χ²/dof (`ChiSquarePerDof`) is well above 1 (> 2), colored noise or drift dominates. In that case omit `Sigma` so the covariance is scaled by the residual variance, or use the Allan deviation at τ = dwell as the uncertainty of each mean.
- Check the residuals per position: one bad position (moved during the dwell, wrong label) shows as an outlier. Re-measure it; do not delete it silently.

---

## 9. Uncertainty evaluation (GUM, R8)

For each parameter, combine in quadrature the independent standard uncertainties:

- **Type A:** the least-squares covariance from the reduction functions (`Std`, `CovarianceK` propagated by `imuCalibrationDecompose`); the repeatability from T7.
- **Type B:** fixture face angles, plate levelling, local gravity, rate-table rate accuracy, spin-arm radius, airframe datum (T8), and temperature difference between calibration and flight × temperature coefficient (T6).

Report the expanded uncertainty U = k·u_c with **k = 2** (about 95 %). Example budget, using the simulated Type A values from the full-noise run of the recommended sequence (twenty-six positions forward and reverse, 30 s dwell). The Type B entries are this procedure's proposed equipment requirements; replace them with the measured values.

| Contribution | Accel SF | Accel misalignment | Gyro SF (T4b) | Gyro misalignment |
|---|---|---|---|---|
| Type A, fit (simulation, a-posteriori σ) | 0.035–0.062 % | 0.013–0.020° | 0.003–0.006 % | 0.002–0.003° |
| Fixture face angles, 0.02° | – | 0.02° | 0.02°/90° = 0.022 % | 0.02° |
| Plate levelling, 0.02° | 0.6e-5 % (cosine) | 0.02° | – | – |
| Local gravity (normal vs true), 1e-4 | 0.01 % | – | – | – |
| Temperature, ΔT × coefficient (T6) | from T6 | from T6 | from T6 | from T6 |
| Repeatability (T7) | from T7 | from T7 | from T7 | from T7 |
| Airframe datum (T8), e.g. 0.05° | – | 0.05° | – | 0.05° |

The residuals of that run were accel SF 0.007 %, misalignment 0.004°; gyro SF 0.002 %, misalignment 0.004°. A second synthetic log with another seed (the section 8 pipeline) had a 0.06 % accelerometer z scale-factor error, i.e. 1σ. For the accelerometer the a-posteriori σ is the honest figure: it includes the bias random walk during the run, which the white-noise prediction of T2 does not. The noise-limited Type A terms are one to two orders of magnitude below the `calibrated` placeholders (0.3 % / 0.1 % SF, 0.2° rotation). The placeholders are therefore reachable, but only if the fixture, levelling, thermal and repeatability terms are controlled as above; those terms, not the noise, will set the real values.

The bias is different. The bench bias uncertainty is a few µg / °/h, but the bias random walk moves it by milligs and hundredths of °/s within 30 min (simulation: 7.5 mg, 0.010 °/s). The flight-relevant bias uncertainty is the T7 turn-on repeatability plus the thermal term. The pad estimate of the MEKF then reduces it.

---

## 10. Acceptance criteria (proposed project limits)

Limits are checked with the guarded decision rule of R15, with U = 2σ (Type A, k = 2). The result is PASS if value + U is within the limit, FAIL if value − U is beyond it, and FLAG (inconclusive: review it, or measure longer) otherwise. A value just over a limit by less than its uncertainty is therefore not a FAIL, and a value just under it is not a PASS. `runImuCalibration` applies the rule and reports U with each row.

| Check | Limit | Basis |
|---|---|---|
| Sign check, self-tests | pass | Section 6 |
| Gyro bias \|b_g\| | ≤ 1 °/s per axis | BMI088 zero-rate offset |
| Gyro g-sensitivity | ≤ 0.1 °/s/g per row | BMI088 maximum |
| Gyro SF error, cross-axis | ≤ 1 % | BMI088 tolerances |
| Accel bias \|b_a\| | flag > 20 mg, reject > 60 mg | 20 mg is the datasheet typical value; 3× typical is a project choice |
| Accel cross-axis / package misalignment | ≤ 0.5 % / 0.5° (+ the measured board rotation) | BMI088 |
| Fit quality | χ²/dof ≤ 2, no position residual > 4σ | Section 8 |
| Verification (T9) | residuals ≤ 3 u_c | Section 7 |
| Expanded uncertainty (k = 2) | accel SF ≤ 0.3 %, gyro SF ≤ 0.1 %, non-orthogonality ≤ 0.1 %, misalignment ≤ 0.2° | The `calibrated` profile with which Navigation was evaluated (SEN-04) |
| Noise (T1) | N within 1.2× datasheet; no spectral lines | Datasheet with margin |
| Magnetometer (T10) | inclination within 0.5° of IGRF/WMM; expanded uncertainty: offset ≤ 0.2 µT, soft iron ≤ 0.2 %, alignment ≤ 0.2° | The `calibrated` profile magnetometer values (SEN-22) |
| Magnetic interference (T11) | sustained change (servo holding, loads on) ≤ 0.2 µT per component; transients reported with their peak and duration | The T10 offset target; NAV-24 scratch study (a 3 µT sustained offset is not detected by the filter) |
| Repeatability (T7) | within the expanded uncertainty used in the profile | Section 11 |

A failed check stops the use of the calibration for flight until it is understood. Record the cause and the corrective action.

![Acceptance checks of the simulated session as value over limit with expanded-uncertainty bars, coloured and labelled PASS, FLAG or FAIL](../figures/imu-cal-decision.png)

*Figure 8. The section 10 checks of the simulated session under the guarded rule, each value divided by its limit, with bars of ± U. The `stressed` profile places most errors at their datasheet limits (section 4.4; the gyro bias is at a tenth of it), so most checks are FLAG (inconclusive). The gyro scale factor, 1.036 ± 0.030 % against 1 %, is a FAIL because even value − U is beyond the limit.*

---

## 11. Outputs and how they are used

1. **Calibration record** (section 13): the parameters with covariance, the uncertainty budget, the χ²/dof and verification results, and the hashes of the raw logs.
2. **Flight software (NAV-18):** apply `imuCalibrationApply` (K⁻¹, b, K2, G, thermal models) before the MEKF, and the magnetometer correction `K\(y − b)` of T10. Put the calibration ID in telemetry. The MEKF bias states then carry only the residual bias.
   **In the simulation** the same correction runs in the `Calibration Correction` block before the MEKF (`navCalibrationCorrect`, the per-sample form of `imuCalibrationApply` plus the magnetometer and the T8 rotation; no temperature model). Select it with `NavCalibrationSource` before `rocketPlantMain.m`:
   - `'file'` with `NavCalibrationFile`: a `.mat` holding `cal` and `report` as saved by `runImuCalibration`, with `calMag` (T10) when the log had magnetometer data, and optionally `bodyRotation` (T8). `imuNavigationCalibration` builds the block parameters and copies the uncertainties.
   - `'simulated'`: `imuSimulatedBenchCalibration` calibrates the simulated sensors themselves (T2/T3/T4 with `runImuCalibration`, then T10), about 10 s; Monte Carlo recalibrates every dispersed sensor set.
   - `'none'` (default): no correction, the raw outputs reach the MEKF.
   With a correction on, `rocketPlantMain.m` takes the MEKF error budget (accelerometer and gyro error coefficients, accelerometer-bias prior) from the calibration's standard uncertainties when they are known, each floored at its `calibrated` profile value; uses `MEKF.sigma_g_calibrated` for the gyro process noise; and switches off the MEKF's own g-sensitivity compensation when the correction already removes it (NAV-30).
3. **Simulation, `calibrated` SensorErrorProfile:** set each `Error.*` magnitude to the **standard uncertainty (k = 1)** of the residual: Type A from `imuCalibrationDecompose(K, CovarianceK).Std`, combined with the Type B and T7 terms. Keep the profile's fixed sign pattern. `rocketMonteCarloSample` then draws each term as N(0, profile value × `SensorSystematicRelative`), which is the correct dispersion for a calibrated sensor. For the bias, use the T7 turn-on repeatability plus the thermal term, not the bench Type A value.
4. **Noise and filter:** `Noise.White.PSD = √2·N`, `Noise.Brown.Sigma = K` (T1). `MEKF.sigma_bg` and `MEKF.sigma_ba` change with the Brown terms, and the P0 bias priors (`rocketPlantMain.m`) follow T7 (NAV-21).

Steps 3 and 4 change calibration and tuning values. They are decided per backlog item (VAL-01, SEN-02, SEN-04, SEN-18, NAV-21), not applied automatically by this procedure.

---

## 12. Validity and recalibration

A calibration is valid only for one IMU serial number, board, firmware configuration (range, ODR, filter) and mounting. Repeat T2 + T3 (and T8 when the mounting changed) after:

- board rework or reflow, or re-mounting of the board or sled;
- any shock beyond the handling environment (drop, hard landing);
- a change of range, ODR or filter settings;
- six months, and before each launch campaign.

Do the T9 field check before every launch.

---

## 13. Records

Each calibration shall produce a record with the content that ISO/IEC 17025 (R9) asks of a calibration certificate:

- unique calibration ID, date, operator, reviewer;
- item: IMU and board serial numbers, firmware hash, register configuration, mounting state;
- method: tests performed (T1–T9), positions and sequence, deviations from this procedure;
- equipment: fixture ID with its measured angles, level, rate table, chamber, thermometers, each with its calibration status;
- conditions: ambient and sensor temperatures, bench latitude, height and heading, local gravity value and source;
- results: every parameter with its expanded uncertainty and k, the χ²/dof, the residual plots and the verification (T9) results;
- statement of conformity against section 10;
- raw log file names and hashes, and the software version (git commit) used for the reduction.

Store the record and raw logs under version control or the team's archive, not only on a laptop.

---

## 14. Software verification

`tests/integration/checkImuCalibration.m` runs the reduction functions on synthetic data from `imuCalibrationSimulate`, which reproduces the Sensors block law (checked against the blocks by `tests/integration/checkSensors.m` S1–S3) with the `stressed` BMI088 profile. Result on 2026-12-02: **56 PASS, 0 FAIL, 28 INFO** in about 2 min.

| Area | What is shown |
|---|---|
| A | Normal gravity matches WGS-84 at the equator and pole. `imuCalibrationDecompose` inverts `sensorBuildErrors` to 1e-15. `imuCalibrationApply` inverts the full error law (including K2 and G) to 1e-15. |
| B | Six- and twenty-six-position tumbles recover b, K (and K2) within 4σ of their reported uncertainty. 200 repeated runs give a mean normalized squared error of 0.98, so the reported covariance is realistic. Hand tumble plus two-attitude body alignment recovers the full geometry to 0.001°. The spin-arm test recovers K2 within its 0.02 % (1σ) uncertainty. |
| C | Static bias and g-sensitivity with Earth-rate removal; rate table (linear and quadratic); indexed-rotation and gravity-referenced methods all recover K within 4σ. |
| D | The Allan fit recovers N to 0.2 % and the random walk K to within 35 % (6 h gyro, 2 h accel records). |
| E | Thermal polynomial recovery. |
| F | Full-noise end-to-end run of the recommended sequence: residuals far below the `calibrated` placeholders (section 9), and the 1 g tumble cannot resolve K2 (hence T5). |
| G | The tools. The simulated session recovers the injected errors within 2.4σ and writes all six outputs. The real-data path reproduces the in-memory result exactly: a CSV read back, and raw counts with renamed columns, µs time and a rotated chip agree to within 1e-12. A skipped position is assigned correctly from the labels and stops the tool without them. The hand-tumble design stays within 2.2σ. `runImuAllan` recovers N to 0.3 %, analyses the CSV identically, and uses the longest stretch around a 5 s gap. |
| H | Magnetometer (T10), stressed profile, 24 random orientations: the ellipsoid fit recovers the hard iron within 1.3σ and the soft iron to 0.03 %; the dot-product alignment recovers the rotation to the accelerometer frame to 0.02° and the inclination to 0.008°; the corrected field direction is within 0.06° over 500 new orientations (5.6° raw). |
| I | Magnetometer (T10) through `runImuCalibration` and the log path. Adding the magnetometer to the simulated session leaves the accelerometer and gyro results bit-identical. The session's T10 recovers every injected term within 2.9σ (residual soft iron 0.07 %, rotation 0.03°, inclination 0.03°), and the saved `calMag` corrects 500 new orientations to 0.10°. All ten acceptance rows are present with no FAIL. The CSV read back gives the same result to 1e-11. A field magnitude is required (the tool stops without one), and `Mag.Enabled = false` skips T10. Raw LIS3MDL counts with a chip axis map and a reading on every 5th row are read to the LSB, both as empty cells and with their own time column, and calibrate within 1.8σ of the full-rate result. A separate T10 log (another heading and noise draw) recovers the hard iron within 1.6σ and the rotation to 0.10°. `NavCalibrationSource = 'file'` loads the saved magnetometer correction. |

The simulator draws noise from MATLAB's generator, not the Simulink seeds: the data is statistically equivalent to the model's output, not bit-identical. Real logs remain the open item of VAL-01.

`tests/unit/checkGnssVelocityDelay.m` verifies the T12 reduction (`gnssVelocityDelayEstimate`) on synthetic logs: a pure 80 ms delay with accelerometer bias and noise is recovered as 79.3 ± 1.1 ms; the Sensors receiver's 0.1 s first-order lag gives 57.9 ms against its 58.2 ms ramp value, with an equivalent lag of 0.0997 s. No delay, a delay outside the search range and a one-axis ground test are also covered (2026-12-17: 5 PASS).

The figures of this procedure are generated by `tools/makeImuCalibrationFigures.m` from the same seeded simulations and tools (about 1.5 min). Rerun it after changing `sensorSettings.m` or the calibration tools, so the figures, captions and numbers stay consistent. Once real logs exist, replace Figures 1, 5 and 6 with the real T1 and T2 results.

---

## Appendix A. Estimation details

- **T2 known orientations:** for each sensor axis j, weighted linear least squares on `[f_1 f_2 f_3 1 ((K f)_j)²]` over the positions. The quadratic regressor uses K from a first pass (two passes in total). The parameter covariance is (AᵀWA)⁻¹ with W from `Sigma`, or scaled by RSS/dof without it. The six-position design already makes K2 observable, because each axis sees +g, −g and 0 g (the IEEE four-point tumble principle). The bias is then fixed by the 0 g positions alone, which raises its uncertainty by about √(6/4).
- **T2-U unknown orientations:** minimize Σ(|L(y_p − b)| − g)² over b and the lower-triangular L (9 parameters) with Levenberg–Marquardt and an analytic Jacobian; K = L⁻¹. The covariance is propagated through dK = −K·dL·K.
- **T3:** per axis, least squares on `[1 f_1 f_2 f_3]` after subtracting Earth rate.
- **T4b/T4c:** w = T(y − b − G f̂) is integrated over each turn with trapezoidal increments, R ← R·exp([w̄·Ts]×), with Earth rate removed in the current frame when given. Residual per turn: log(R_refᵀR) for known rotations, or ĝ_end − Rᵀĝ_start for gravity references (2 independent components per turn). T has 9 parameters; the covariance is scaled by the residual variance.
- **Decomposition:** find D = diag(1 + SF) such that M = sqrtm(D⁻¹KKᵀD⁻¹) has a unit diagonal (fixed-point iteration). Then I + N = M and R = M⁻¹D⁻¹K, which is exactly orthonormal.
- **Allan:** σ²(τ) = 3Q²/τ² + N²/τ + (2 ln 2/π)B² + K²τ/3 + R²τ²/2, fitted with nonnegative least squares on unit-norm scaled columns. The weights 1/(2·δ·σ²_model), with δ the fractional error 1/√(2(N/m − 1)) of each point, are iterated with the fitted model.

## Appendix B. Bench log format

One CSV per session (header row), one row per sample. This is the default that `imuLogRead` reads and `imuLogWrite` writes:

| Column | Unit | Content |
|---|---|---|
| `t` | s | MCU timestamp, monotonic |
| `ax, ay, az` | m/s² | Accelerometer |
| `gx, gy, gz` | rad/s | Gyroscope |
| `mx, my, mz` | T | Magnetometer (optional; T10). Leave a cell empty, or NaN, in rows without a fresh reading |
| `temp` | °C | BMI088 temperature register (optional) |
| `label` | text | Position label while static, empty during turns (optional, recommended) |

**Labels.** Use the labels of `imuCalibrationDesign`: `+x up`, `-y+z up`, `+x+y-z up` (case and spaces ignored). Alternatively use the index of the position in the expected sequence (1, 2, …). A label only has to be present somewhere inside each static dwell, so a logger button that tags the position while the IMU rests is enough. With labels, skipped, repeated or re-ordered positions are handled. Without them, the dwells must follow the sequence exactly.

**Other logger formats** are read with `imuLogRead` options (also `config.Read` of both tools):

| Option | Use |
|---|---|
| `Columns` | Other column names (`Time`, `Acc`, `Gyro`, `Temperature`, `Label`, `Mag`), `GyroTime` for a separate gyro time base (accelerometer interpolated onto it), and `MagTime` for a separate magnetometer time base (its valid readings interpolated onto the log times) |
| `TimeUnit` | `'s'`, `'ms'`, `'us'`, `'ns'` |
| `AccUnit`, `GyroUnit`, `MagUnit` | `'m/s^2'`/`'g'`/`'counts'`, `'rad/s'`/`'deg/s'`/`'counts'`, `'T'`/`'uT'`/`'nT'`/`'gauss'`/`'mgauss'`/`'counts'` |
| `AccRange`, `GyroRange`, `MagRange` | BMI088 ranges for counts (3–24 g → 10920–1365 LSB/g; 125–2000 °/s → 262.144–16.384 LSB/(°/s)); LIS3MDL (4–16 gauss → 6842–1711 LSB/gauss); or `AccSensitivity`/`GyroSensitivity`/`MagSensitivity` directly |
| `AxisMap`, `AccAxisMap`, `GyroAxisMap`, `MagAxisMap` | Signed permutation from chip axes to board/body axes; a left-handed map is warned about. `AxisMap` covers the BMI088 only; the magnetometer is a separate chip and has its own `MagAxisMap` |
| `TimeRange` | Window in seconds from the first sample |

The reader removes duplicate timestamps, rejects backward time steps (unwrap a wrapping counter first), and reports gaps longer than 1.5 samples and the timing jitter. A `.mat` file may hold a variable `log` in the reader's format, or a table with the columns above. Keep the raw counts, or the conversion constants, so the data can be reprocessed.

## Appendix C. Test record sheet (one per session)

| Field | Entry |
|---|---|
| Calibration ID / date / operator | |
| IMU S/N, board S/N, firmware hash, range/ODR/filter | |
| Fixture ID and measured face angles | |
| Bench latitude / height / heading of the reference face | |
| Local gravity value and source | |
| Ambient / sensor temperature at start and end | |
| Warm-up time and final drift [K/min] | |
| Self-test results | |
| Test(s) performed and sequence (positions, dwell, turn time) | |
| Deviations from the procedure | |
| Log file names and hashes | |
| Reduction software commit | |
| Results summary and conformity (section 10) | |
| Reviewer / date | |
