# Verification

Start in a fresh MATLAB session at the repository root.

```matlab
setupRocketGNC;
checkIrecConfiguration();
checkNavigation();
assertSuccess(runtests("tests/unit/checkAirbrakeMPCState.m"));
assertSuccess(runtests("tests/regression/checkRocketAirbrakesCd.m"));
```

The two classes above use MATLAB's unit test framework. Other checks return report structures. Run `checkBaroScaleIntegration` through `checkNavigation`, which supplies the embedded source and its configuration. Load `NavigationRocketPlant` before calling `checkRocketAirbrakeSimulation` or `checkRocketMonteCarlo`.

| Check | Covers | Approx. runtime |
|---|---|---|
| `checkNavigation` | The embedded MEKF and helpers extracted from the model: conventions, Jacobians against finite differences, covariance transition, trapezoidal attitude step, gravity and magnetic references, gyro g-sensitivity, thrust-scaled noise, GNSS inflation, the optional GNSS velocity update (NAV-20: applied R, age and lag prediction, attitude Jacobian and sign, gate, shared bias budget, velocity-mode inflation), launch detection and alignment, calibration correction, barometric scale | 1–2 min |
| `checkNavigationMonteCarlo` | Statistical consistency (mean NEES per degree of freedom by flight phase), launch detection, flight-phase transition times against the truth, and regression against the JSON baselines in `tests/baselines/`. Options: `Profiles`, `Runs`, `Calibration`, `GnssVelocity` (the NAV-20 velocity update on; `-gnssvel` baselines), `UpdateBaseline` | about 3 min for 10 runs on both profiles |
| `checkFlightPhase` | The onboard flight phase block (PAD, BOOST, COAST, DESCENT) and the airbrake permission that reads it: phase logic on synthetic signals, equivalence with the logic that preceded the block, wiring, one nominal flight | 1–2 min |
| `checkSensors` | The Sensors subsystem in a temporary harness: error law, saturation, quantization, noise statistics, GNSS faults, the GNSS Doppler velocity output (noise, invalid fixes, its own random stream, lag), temperature-dependent errors | about 1 min |
| `checkImuCalibration` | Recovery of injected errors by the calibration tools, including the real-data input paths | about 70 s |
| `checkGnssVelocityDelay` | The GNSS velocity delay estimator of procedure T12 (`gnssVelocityDelayEstimate`, NAV-20) on synthetic logs: a pure delay with accelerometer bias, the receiver model's first-order lag, no delay, a delay outside the search range, a one-axis ground test | seconds |
| `checkRocketPlant`, `checkRocketAerodynamics`, `checkRocketMotor`, `checkRocketCenterOfMass`, `checkRocketWeather*`, `checkRocketDispersionOptions`, `checkMagneticField` | Plant physics against closed-form mechanics and invariants; the turbulence field, thrust-misalignment, field-anomaly and sensor-temperature draws; the IGRF-14 field against `igrfmagm` | seconds to minutes |
| `checkRocketAirbrake*`, `checkAirbrakeLQR`, `checkAirbrakeMPCState`, `checkRocketCd*` | Control laws, actuator and drag lookup | seconds to minutes |
| `checkAirbrakeActuator` | The physical airbrake servo (`Rocket.AirbrakeMaxLevelRate`) set apart from Control's assumption (`Airbrake.MaxLevelRate`): 0 equals Control's rate sample for sample, a slower servo is honoured in modes 5 and 4 (no `InconsistentActuatorSettings`), and changing Control's assumption leaves the servo unchanged (ACT-05); the servo dynamics (`Rocket.AirbrakeServoDelay`, `AirbrakeServoResolution`, `AirbrakeServoTimeConstant`, `AirbrakeBacklash`): the logged target replayed through a plain-loop servo model reproduces the flap position with the dynamics off and on in modes 5 and 4, the flaps still reach full open with backlash (trimmed servo end points), the first flap movement lags the command by the closed-form delay plus the play, a delay that is not a whole number of samples is refused, and the block's servo state starts afresh in every simulation (ACT-06). Ten Calisto airbrake flights to ignition + 35 s | about 3–5 min |
| `checkPostFlightAnalysis` | The post-flight figure set and summary (PA-15), the apogee reported four ways (PA-16) and the consistency summary by phase (PA-04), on the nominal IREC flight | about 5–8 min |
| `checkPerformanceAnalysis` | The model's Performance Analysis error signals (PA-01, PA-02, PA-03, PA-07): the block code extracted from the model against sign flips, known rotations, the MEKF error injection and the calibration correction, then one nominal IREC flight to ignition + 40 s against independent computations from the logged truth, sensor and Navigation signals | about 2 min |
| `testRocketFlightMetrics` (unit test class) | Apogee reporting against a closed-form warm-day atmosphere (logger reading) and the NEES and coverage metrics against Gaussian draws with known covariance (PA-16, PA-04). No flight is simulated | seconds |
| `checkAirbrakeCurvesExport` | Mode 5 C++ export: tables and CRC read back from the generated header, float32 rounding, compiles and runs the C++ self-test in `cpp/` with g++ (INFO without g++) | about 30 s |
| `checkRocketPy*`, `checkMandiocaMotorData`, `checkIrecConfiguration` | Comparison with RocketPy 1.13.0 and the supplied vehicle data | varies |
| `checkDocumentedPresets` | Documented presets and defaults (README, guides, vehicle READMEs, agent guides) against the settings their initialization produces; each claim also requires its passage, so a change to the guide or to the setting fails until the other follows (INT-10). No flight is simulated | about 30 s |

The checks load the model but never save it, and they restore the path, the
current folder and the base workspace on exit. Rows marked INFO are reported
but never fail.

See the [migration results](#migration-results) below for the last comparison with the original checkout.
The [independent references](../../tests/references/README.md) for ENV-03 are tracked with their generators.

After an intended change to the Navigation filter, regenerate the Monte Carlo
baselines with `checkNavigationMonteCarlo(struct('UpdateBaseline',true))`,
review the JSON diff and commit it. Never keep a baseline written by a run that
failed.

## Migration results

On 13 December 2026, the pre-migration checkout at `702ab95` and the reorganized tree produced the same outcomes in MATLAB R2025b on Windows. Of 31 independently runnable checks, **27 passed and four failed** in both trees. The 32nd file, `checkBaroScaleIntegration`, is a helper exercised by `checkNavigation`. The two MATLAB test classes contributed 30 passing cases. The C++ self-test reported 144 cases and zero mismatches.

| Check | Result in both trees |
|---|---|
| `checkSensors` | T1 expected a 20 K offset. The configuration supplies 10 K. The other 89 assertions passed. |
| `checkRocketDispersionOptions` | The `sensorThermal` assertion expected the same 20 K default. |
| `checkNavigationMonteCarlo` | Both 10-run profiles exceeded the stored R1 tolerance. The worst ratios were 5.696 for stressed and 18.079 for calibrated. |
| `checkRocketMonteCarlo` | The nominal result differed from the stored expected value. The check stopped at that assertion. All 36 output fields apart from elapsed time matched between trees, as did the sampled inputs. |

The migration left the reference values, test tolerances and numerical settings unchanged. The two model archives differed only in their initialization and post-load callbacks. Both models loaded and initialized from outside their folders. The legacy replay was checked through CSV import and initialization only. Live forecast requests were outside this comparison.

### Phase checks

| Phase | Checks performed |
|---|---|
| Inventory | Preserved a separate checkout for comparison and accounted for all 264 originally tracked files. |
| Project setup | Resolved the main runner and model, and ran the barometric estimator and configuration checks. |
| Documentation and outputs | Checked eight linked figures and reran the estimator, configuration and weather snapshot checks. |
| Configuration and datasets | Repeated those checks and loaded the main model against its relocated inputs. |
| Source modules | Added aerodynamics and control checks, including tests that read MATLAB source files. |
| Models and scripts | Verified callback changes, loaded both models and ran their initializers from another directory. |
| Tests and C++ | Ran both MATLAB test classes, the C++ export and self-test, the configuration checks and the archived weather checks. |
| Final comparison | Compared the independent checks above, rebuilt both Python references in isolation, and validated local links. |
