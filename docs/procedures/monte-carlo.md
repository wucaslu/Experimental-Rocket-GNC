# Monte Carlo studies

```matlab
setupRocketGNC;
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

Random streams (review item INT-09). Run *r* draws its fixed parameters and
its sensor noise seeds from substream *r* of the campaign's Threefry stream.
Each optional effect draws from its own substream, (*effect* + 16 × (*replicate* − 1)) × 2^40 + *r*
(*replicate* = `SobolReplicate` in Sobol mode, 1 otherwise):
1 sensor systematic errors, 2 simulated onboard calibration seed, 3 thrust
misalignment, 4 thrust offset, 5 turbulence seed, 6 magnetic field anomaly,
7 sensor temperature. Switching one effect on or off therefore leaves every
other draw of the run unchanged, so on/off and profile comparisons are paired
run by run (`checkRocketDispersionOptions`, `monteCarloEffectStreams`). The
turbulence seed, like the sensor noise seeds, is renewed only when
`RandomizeNoiseSeeds` is true (INT-08). Campaigns made before 2026-12-13 drew
everything from one substream in that order; reproduce them from git history.
`runRocketMonteCarloAnalysis` and the script `rocketMonteCarloAnalysis.m` add
distribution plots.

## Uncertainty and validation records

[rocketUncertaintyDatabase](../../config/simulation/rocketUncertaintyDatabase.m)
owns all 45 default scales. Edit that list once to change project assumptions.
Use `options.Uncertainty` for individual campaigns. The runner merges partial
overrides before writing `uncertainty-register.csv` and `validation-matrix.csv`
and saves the two tables in `manifest.mat`, including for draw-only runs.
For `runRocketMonteCarloAnalysis(n,[],options)`, the empty second argument
keeps uncertainty settings from `options`. An explicit uncertainty argument
takes precedence.

```matlab
setupRocketGNC;
o = rocketMonteCarloSettings();
[scales, register] = rocketUncertaintyDatabase(o);
evidence = rocketValidationMatrix(register);
[~,~,s] = runRocketMonteCarlo(2,struct('RunSimulations',false));
m = load(fullfile(s.OutputDirectory,'manifest.mat'));
m.uncertaintyRegister(m.uncertaintyRegister.ValidationID=="THERMAL",:)
```

The register has a row per scalar component in MATLAB index order. Draw
nominals and support are in the sampler's coordinates before clipping,
normalization or other physical transformations. See `m.nominal` for the
initialized physical parameters and `m.cases` for realizations. A zero scale
leaves the corresponding nominal setting in place. Model switches can also
make a draw inactive, for example when initial attitude comes from alignment.

- An offset uses the underlying standard deviation in the listed units.
  A positive multiplier uses a relative standard deviation before truncation.
  The normal family truncates the underlying normal variable at
  `TruncationSigma`. Uniform support extends √3 times the scale on each side.
  Gust amplitudes take the absolute value of the draw.
- `SensorSystematicRelative` scales the absolute values of the selected sensor
  profile. The IMU shares a board rotation. See `m.nominal.Sensor` for the
  individual profile values. The register describes dependencies without
  estimating correlations from absent data.
- The second argument to `rocketUncertaintyDatabase(o,m.nominal)` adds the
  initialized gyro, accelerometer and pressure thermal coefficients. With
  thermal dispersion on, treating a typical magnitude as a standard deviation
  remains an assumption. With zero thermal dispersion the signed nominal
  coefficients stay fixed. The nominal thermal model may still be enabled.
- [NIST TN 1297 §4](https://www.nist.gov/pml/nist-technical-note-1297/nist-tn-1297-4-type-b-evaluation-standard-uncertainty)
  explains why a specified limit, a confidence interval and a typical value
  require different treatment. Record the source, revision, applicable range
  and conversion before changing a scale.

The [experimental validation matrix](../../data/validation/experimental-validation.csv)
links each `ValidationID` to ledger issues, measurement conditions, metrics and
uncertainty sources. The exported matrix also lists related parameters.
Blank evidence columns mean the claim lacks a linked record. Keep the hardware
identifier, dataset and evidence paths alongside the measurement, including
units and coverage factor in `MeasuredUncertainty`. Enter globally unique
session IDs separated by spaces. The loader checks for disjoint fit and
validation sets within each row. Mark a claim `Partial` while evidence is
incomplete. `Validated` requires a validation session, dataset, evidence path,
measured uncertainty and range. The loader checks metadata only. A reviewer
must inspect the measurements. Simulation checks alone cannot validate hardware.

## Confidence and convergence

For a saved campaign, use its sampling settings. A CSV loses table metadata.
The following example writes to a new directory without changing the campaign.

```matlab
d = load(fullfile(folder,'campaign.mat'),'results','options','nominal');
o = d.options;
o.MakePlots = false;
o.OutputDirectory = tempname(fullfile(pwd,'results'));
o.CdMaximumMach = max(d.nominal.CdLookup.MachBreakpoints);
o.MeanPrecision = struct('ApogeeAGL',2); % illustrative 2 m half-width
a = rocketMonteCarloAnalyze(d.results,o);
a.Convergence(a.Convergence.Metric=="ApogeeAGL",:)
```

Both `runRocketMonteCarlo` and `runRocketMonteCarloAnalysis` write statistics
automatically after simulations. The latter also returns the analysis structure.
`analysis-metrics.csv`, `analysis-events.csv`, `analysis-convergence.csv` and
`analysis-landing-ellipses.csv` are also available through `analysis.mat` and
`analysis.json`.

- Prefixes contain 1, 2, 4, … attempts plus the full campaign, sorted by
  `RunId` when available. `N` counts usable observations for each metric.
  `Missing` includes failed, ineligible and unobserved values. Censored runs
  can contribute an observed peak without contributing a landing.
  Phase consistency and coverage use one summary per flight. Physical,
  estimated and logger peaks have separate rows. Absent channels in older
  tables yield zero usable observations for those metrics.
- For independent pseudorandom trials the mean uses a two-sided Student t
  interval. For P05, median and P95 the analysis inverts the
  [binomial sign test](https://people.stat.sc.edu/Hitchcock/notes518fall13sec3132.pdf)
  using order statistics. An unavailable endpoint remains NaN. For example,
  100 ordered values give median bounds at ranks 40 and 61.
- Event `KnownFraction` and [Wilson intervals](https://itl.nist.gov/div898/handbook/prc/section2/prc241.htm)
  use only known outcomes. `FractionOfDenominator` retains the historical
  denominator. Min/max possible fractions allow every missing case to be
  either false or true. These bounds describe missingness, not sampling error.
- All intervals are pointwise 95% estimates conditional on the input model
  and the observation rules. Selective failures can bias observed outcomes.
  `PrecisionStatus` compares the mean half-width with the requested precision
  in that metric's units. With no requested precision the status is
  `unspecified`. These checks do not authorize sequential stopping or certify
  compliance. Choose a sample size independently of the final evaluation.

### Run count for tail statistics

Choose the run count for the statistic the campaign must deliver. The counts
below follow from the order-statistic ranks above. The measured widths come
from 100-run IREC campaigns at the defaults of 2026-12-14 (issue ledger, PA-09,
"Tail run count", decision 40).

- The 10-run baselines of `checkNavigationMonteCarlo` are regression checks.
  They compare means of fixed draws and bound P95 only from below, so they do
  not estimate tails.
- The P05 and P95 intervals get both ends from 72 runs. Up to 109 runs the
  upper end of the P95 interval is the largest run. It moves inward from
  110 runs and is no longer among the three largest from 173.
- From about 150 runs the P95 half-width, half of
  `P95CI95Upper - P95CI95Lower` in `analysis-metrics.csv`, falls roughly as
  1/√N. Runs needed ≈ N × (current half-width / target half-width)². This is
  a rough estimate. For the metrics measured, the half-width it predicts was
  20 % too small to 30 % too large when starting from 150 runs, and 10 % too
  small to 25 % too large from 300 runs. A single campaign's own interval adds
  sampling noise on top of that, so allow a margin. For a normal
  metric the half-width is about 4.3σ/√N between 500 and 2000 runs, against
  1.96σ/√N for the mean, so P95 needs about 5 times the runs of the mean for
  the same half-width.
- Measured at the IREC defaults, the P95 half-width falls to 25 % of
  P95 − median at about 120–150 runs for apogee, landing range, Navigation
  height error and `calibrated` coast attitude. It needs about 240–330 runs
  for attitude errors over the flight, 330–630 for coast NEES, and 460–650 for
  `stressed` attitude at apogee and coast velocity. The apogee P95 half-width is about
  39 m at 100 runs, 23 m at 300 and 13 m at 1000.
- For a one-sided threshold check, if none of N runs exceeds the threshold,
  P95 is below it with 95 % confidence from 59 runs. With one or two runs
  above the threshold, it needs 93 or 124 runs. P99 needs 299 runs with none
  above or 473 with one ([Hanson and Beard, 2010](https://ntrs.nasa.gov/citations/20100035661),
  section III). Thresholds come from requirements (PA-10), not from this guide.
- A full flight to landing takes about 14 s per run, and a
  `checkNavigationMonteCarlo` run takes about 5 s. For example, 300 full
  flights take 70–90 min.

### Landing dispersion ellipses

`analysis.LandingDispersion` and `analysis-landing-ellipses.csv` describe the
observed landings with finite coordinates (North and East of the launch point).
Censored, failed and unlanded runs are left out and counted in `Missing`.

- Each ellipse is centred on the mean landing point. Its axes follow the
  eigenvectors of the sample covariance (N−1). The semi-axes are k·√λ for each k in
  `LandingEllipseSigma` (default `[1 2 3]`). This matches RocketPy's
  `calculate_confidence_ellipse`. `MajorAxisAzimuthDeg` is measured from North
  toward East, between 0 and 180°. It is NaN when both axes are equal.
- `GaussianProbability` = 1 − exp(−k²/2) is the share of a bivariate normal
  population inside the k-σ ellipse when its mean and covariance are known:
  39.3 %, 86.5 % and 98.9 % for 1σ, 2σ and 3σ. For 95 %, use k = 2.4477.
  `InsideFraction` counts the campaign's own landings inside each ellipse.
  Those landings also define the ellipse, so `InsideFraction` checks the
  Gaussian shape but does not estimate coverage. It is NaN when the
  landings lie on one line.
- For independent pseudorandom runs (N ≥ 3), `PredictionScale` enlarges each
  ellipse so that, for normal landings, a new landing falls inside it with
  probability `GaussianProbability`. The enlargement accounts for the
  estimated mean and covariance. It uses the bivariate prediction region
  2(N+1)(N−1)/(N(N−2))·F(2, N−2; p)
  ([SAS/INSIGHT, prediction ellipses](https://support.sas.com/documentation/cdl/en/sgug/59902/HTML/default/fit_sect40.htm)).
  With 10 runs the 3σ ellipse holds a new landing 92.5 % of the time
  instead of 98.9 %, and the prediction ellipse is 1.51 times wider. With 30 runs the
  figures are 97.5 % and 1.12 times. These are exact F-distribution values,
  confirmed by simulating 20 000 campaigns per run count. A single Sobol
  scramble reports no prediction ellipse.
- The landing panel of `monte-carlo-navigation-flight` draws the ellipses, the
  mean, the launch point and the largest prediction ellipse (dashed).
- These are statistics of the sampled uncertainty model, conditional on its
  assumed distributions (VAL-03). They are not a range-safety footprint.

### Comparing saved campaigns

```matlab
paired = rocketMonteCarloCompare([string(folderA) string(folderB)],"paired");
sobol = rocketMonteCarloCompare(replicateFolders,"sobol");
```

Use a string array of campaign directories. The paired pseudorandom comparison
computes **B minus A** for each common observed pair, after matching unique
run IDs and checking the seed and saved sample structures. For an intentional
change, list the changed top-level sample fields as a third argument, for
example `"NavCalibrationSeed"`. Inspect the nominal settings and keep every
other design choice fixed. Unmatched draws raise an error. The reported
percentiles describe within-pair differences.

A single Sobol scramble only supplies descriptive statistics. Use equal
power-of-two campaign sizes, identical nominal inputs and settings, and
at least two distinct randomizations. Different campaign seeds with randomized
noise are appropriate for averaging over noise. At one fixed seed, distinct
`SobolReplicate` values share the sensor noise seeds across campaigns.
The report flags that conditional interpretation. It rejects duplicate or
partially repeated seed designs. Each complete replicate contributes one mean
to the [replicate t interval](https://www.gerad.ca/en/papers/G-2023-67).
An incomplete metric has no interval. In this report the convergence axis
counts replicates and `ObservedPerReplicate` records usable runs. The interval
does not extend to pooled Sobol percentiles or event frequencies.

Run `assertSuccess(runtests('tests/unit/testRocketMonteCarloConfidence.m'))`
after setup to check the statistics and record links without flying the model.

### Comparing magnetometer calibrations

The [NAV-07 thermal-off study](../reviews/review-issues.md#nav-07-thermal-off-study)
removed known errors from simulated sensors. It did not estimate calibration
parameters. The [proposed T10 study](imu-calibration.md#proposed-t10-comparison-with-kok-and-schön)
compares the existing procedure with the method of Kok and Schön.

1. Use the same `stressed` sensor draws, thermal settings, noise seeds and
   environmental inputs for each pair. Keep the IMU corrections and MEKF
   settings fixed when isolating the magnetometer correction. Compare raw
   magnetometer data, the existing T10 fit and the proposed refinement.
   Include ideal removal of the fixed magnetic errors as a diagnostic control.
2. Keep calibration and evaluation data separate. For each sensor draw, fit
   both methods to the same simulated bench session, with the time history
   available for the refinement. [`imuSimulatedBenchCalibration`](../../src/navigation/calibration/imuSimulatedBenchCalibration.m)
   currently implements the static T10 fit. Switching `NavCalibrationSource`
   from `'none'` to `'simulated'` also changes inertial corrections and the
   [MEKF error budget](../../scripts/initialization/rocketPlantMain.m). That
   comparison measures the combined effect of the calibration pipeline.
3. Report paired changes in attitude RMSE, NEES/3 and 95% coverage for boost
   and coast, with intervals across independent flight pairs. The standard
   `AttitudeRMSEDeg` covers ignition to landing. Phase RMSE and the
   [field-direction checks](../theory/mekf-explained.md#10-limits-of-the-design)
   require synchronized truth, attitude and covariance histories. Project
   both the error and its covariance and normalize by the dimension of each
   subspace. Keep the full three-axis statistic as a separate check.

Use independent bench measurements to assess the assumed residuals in
the [validation matrix](../../data/validation/experimental-validation.csv)
(`SENSOR` and `FIELD`). Simulation results alone leave their experimental
evidence status unchanged.
