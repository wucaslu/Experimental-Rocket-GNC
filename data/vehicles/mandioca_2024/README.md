# IREC rocket and Mandioca solid motor

This preset combines the user-supplied RocketPy component parameters and
three unmodified CSV assets. The files are copied byte-for-byte from Downloads:

| File | Columns / units | SHA-256 |
| --- | --- | --- |
| mandioca_2024.csv | burn_time [s], thrust_corrected [N], 166 rows | 5f79d62834ace73145003dc2ba9fc3c1d030d33c383cdd825291860156ba20bd |
| CD_Superatualizado.csv | Mach, total axial Cd, 164 rows | e2e479148392b93188fdf2f3a766f74662c959e3c88cb1f5f8844a14add534ea |
| NACA0012-radians.csv | angle [rad], CL, 59 rows | dbc821ebc8191b027df640e7c1fb7b8a50dc958a7339bfde9cbcf8399e2f9be7 |

## Selection

Main and Monte Carlo initialization default to this configuration. To select
it explicitly from the project root in an existing session:

```matlab
clear RocketMotorStaticFireData RocketMotorImportOptions RocketMotorDataset
clear RocketMotorType RocketMotorProperties
clear RocketMotorBurnOutTime RocketPhysicalRailLength
RocketParameterSet = 'irec';
RocketScenario = 'irec-baseline';
RocketCdLookupSource = 'irec-nominal';
RocketWeatherSource = 'rocketpy-airbrakes';
run(fullfile('scripts','initialization','rocketPlantMain.m'));
```

These optional overrides are cleared to avoid carrying another motor's
properties or curve into the new vehicle. To restore the previous controlled
Calisto case, use `RocketParameterSet='calisto'`,
`RocketScenario='rocketpy-airbrakes'`, `RocketCdLookupSource='canario'` and the
same standard weather source. Do not leave an IREC Cd selector active when
switching to Calisto.

`rocketIrecParameters` returns the numeric vehicle overrides, motor properties,
source path, provenance and import options. It accepts explicit paired drag
and airfoil sources, physical rail length, burnout time and airfoil angle unit.
The preset reads the supplied airfoil as radians; the earlier Python snippet
declared degrees, so a direct RocketPy replay of this particular file must use
`airfoil=(file,'radians')`. Fin slope is 6.30253557309 per radian.

## Motor and burn interval

The user confirmed a **3.99 s** burn to match the supplied RocketPy configuration.
The file extends to 4.301 s. Initialization retains measured samples before
3.99 s and adds a linearly interpolated sample at 3.99 s; it does not stretch
time, rescale force or manufacture a tail. Force drops abruptly to zero at the
cutoff as requested. The measured first force remains 22.90554 N.

| Quantity | Value |
| --- | ---: |
| Raw full-record impulse | 10709.936298 N s |
| Selected 3.99 s impulse | 10637.620958 N s |
| Excluded recorded tail impulse | 72.315340 N s |
| Peak thrust at 1.955 s | 4882.472644 N |
| Thrust immediately before 3.99 s cutoff | 330.115333 N |
| Grain count / density | 5 / 1750.54 kg/m³ |
| Outer / initial inner radius | 0.047 / 0.015875 m |
| Initial height / separation | 0.15135 / 0.009 m |
| Initial propellant / wet rocket mass | 8.144448836 / 32.303448836 kg |
| Dry motor / rocket mass | 0 / 24.159 kg |
| Nozzle / throat radius | 0.0325 / 0.011 m |

Zero dry motor mass/inertia match the supplied definition; retained hardware
must therefore already be represented in the rocket's dry mass/inertia.
No measured mass history was provided, so propellant consumption follows
integrated thrust with constant effective exhaust velocity. Grain geometry
and inertia evolve using the existing symmetric BATES regression model.
Throat radius is recorded as provenance; combustion/nozzle flow is not solved.

RocketPy's [motor implementation](https://docs.rocketpy.org/en/latest/_modules/rocketpy/motors/motor.html)
clips a source curve at burn-time boundaries; its
[solid-motor implementation](https://docs.rocketpy.org/en/latest/_modules/rocketpy/motors/solid_motor.html)
uses grain geometry and thrust-based mass flow. The independent RocketPy
reference values (impulse, wet and dry mass, CM, inertias about the current
and the dry CM, ignition thrust and mass flow) are tracked with their
generator in [tests/references](../../../tests/references/README.md).
At the exact final timestamp RocketPy returns its retained endpoint force,
whereas this replay returns zero; both are zero immediately after it.

## Coordinates, aerodynamics and recovery

The rocket's source axis is nose-to-tail; the motor's source axis is
nozzle-to-combustion-chamber. With installation at 2.8777 m and dry CM at
1.7419 m, the conversion is `bodyZ = 1.7419 - rocketSourcePosition` and
`rocketSourcePosition = 2.8777 - motorLocalPosition`. Body +Z is noseward.

| Station | Body Z [m] |
| --- | ---: |
| Dry CM | 0 |
| Initial whole-rocket CM | -0.152231987 |
| Propellant center | -0.6038 |
| Nozzle | -1.1358 |
| Nose tip | 1.7419 |
| Fin leading edge | -0.8784 |
| Tail top | -1.0948 |
| Upper / lower rail button | -0.1141 / -1.0696 |

The 5.2 m physical rail gives 4.1783 m effective upper-button exit travel.
The current plant constrains axial travel only; separate button constraints
and their 45° angular position are recorded but not dynamically reproduced.
The von Karman nose, four trapezoidal fins with 0.5° cant, and tail use the
supplied dimensions. Powered and coast Cd both use the supplied RASAero curve,
covering Mach 0.01–1.64. Mach zero holds its first Cd; out-of-range lookup holds
the nearest endpoint. A level-independent nominal table keeps the existing
Cd interfaces valid. Airbrakes stay retracted; this file contains no
deployment-dependent calibration for IREC.

Drogue uses CdS=1.215 m² and a 1.5 s lag after apogee; Main uses
CdS=6.575 m², a descending 426 m AGL trigger and a 1.5 s lag. The current
deterministic plant does not reproduce RocketPy's requested 50 Hz pressure
trigger with noise `(0,8.3,0.5)`. Those values are retained in metadata;
existing canopy inflation and attachment assumptions remain. This is a
documented recovery-model difference, not an exact RocketPy flight replay.
The main replaces the drogue, as on the vehicle and in RocketPy
(`Rocket.MainReplacesDrogue = 1` since 2026-12-10): the drogue's drag fades
out while the main inflates. Ground contact decelerates the rocket at a
constant 10 g by default (`Rocket.GroundImpactDecel`, since 2026-12-11,
decision 34), which the IMU sees; `Rocket.GroundImpactDecel = 0` restores the
earlier velocity reset (review item ENV-17).

No new launch conditions were supplied. The analysis retains standard
atmosphere at 1400 m MSL, latitude 32.990254°, longitude -106.974998°, heading
0°, inclination 85° and the prior launch roll. Navigation feedback, sensor
calibration and MEKF tuning remain unchanged. The plant uses the physical
momentum equations (`MomentumModel=0`, since review item ENV-01 on
2026-12-02) and RocketPy's Earth-rotation treatment. Mode 0 matches RocketPy
with the CM-vector sign fix of
[PR #1196](https://github.com/RocketPy-Team/RocketPy/pull/1196) (on `develop`,
not in 1.13.0). Mode 1 replays RocketPy 1.13.0 and remains selectable.

## Validation

`checkMandiocaMotorData` covers the raw/selected curves, cutoff, impulse,
mass conservation, import policy and compatibility. `checkIrecConfiguration`
checks actual aerodynamic assets, opposite-axis conversion, RocketPy
mass/inertia values, initialization, onboard independence and sampled motor
re-preparation. The full coupled baseline flight below was run with the
default initialization; its runner (`runIrecValidation`), reports and input
plots were never committed (review item ENV-03).

With momentum mode 0 (the default since 2026-12-02) the coupled baseline,
measured on 2026-12-10 before the realism defaults of 2026-12-11 (decision 34:
light Dryden turbulence, sensor temperature errors, touchdown crush), reaches **3488.425845 m AGL** at 26.36 s after ignition, Mach **0.937753**,
and lands **220.96 s after ignition** (656.2 m North, 6.4 m West), with zero
execution warnings and no airbrake commands. Until 2026-12-10 the two canopies
added their drag and the flight landed 225.04 s after ignition. The archived
run below used mode 1 and those additive canopies and reached 3487.962907 m
AGL, Mach 0.937856, landing 225.02 s after ignition. With
`MainReplacesDrogue = 0` the plant takes its earlier code path (whole mode-0
flights verified bit-identical on 2026-12-10). The archived
flight analysis and input plot are not in the repository (review item ENV-03).

## Known differences from RocketPy 1.13.0

The plant matches RocketPy at matched states except for the points below
(review item ENV-05; rows 2 to 5 re-measured on 2026-12-09 with the
`.rp-env` RocketPy 1.13.0 and the tracked IREC inputs). Tolerances are the
proposed acceptance criteria of the review ledger (section D item 12), not
approved requirements.

| Difference | Size | Where it shows | Check tolerance |
| --- | --- | --- | --- |
| Momentum equations. Mode 0 (default) is RocketPy with the CM/nozzle sign fix of PR #1196; stock 1.13.0 has the reversed vectors, which mode 1 replays (review item ENV-01) | IREC apogee +0.31 m in calm air; +24.8 m (crosswind) and +40.3 m (headwind) with 150 m and 143 m less drift at apogee in 8 m/s wind | ascent attitude and trajectory in wind | none; each mode matches its own RocketPy within 0.58 m of apogee |
| CM acceleration. RocketPy's `r_CM_ddot` (`flight.py:2513`) is exactly 0: it differentiates the linearly interpolated CM offset twice. The plant keeps the term | up to 0.073 m/s² (0.09 %) in powered flight; 1.6e-4 m/s² with the term removed | burn only | 1e-3 m/s² + 1e-4·\|a\| at matched states |
| Thrust exactly at the cutoff. RocketPy returns its retained endpoint at 3.99 s; the plant returns 0 | 330.115333 N at one instant; both 0 just after | none on the impulse | `checkIrecConfiguration`, boundary convention |
| Standard atmosphere. RocketPy samples the ISA pressure at 100 heights over 0–80 km (`environment.py:2558`) and interpolates with a spline. The standard weather table holds those RocketPy values, so the plant replays them | the table is up to 9.6 Pa (1.1e-4) from the closed-form ISA over its 1200–7400 m MSL range (36.9 Pa near 300 m MSL, outside it) | truth pressure against a closed-form ISA, e.g. the barometer model | atmosphere replay 2e-5 relative |
| Propellant mass. RocketPy integrates the mass flow numerically; the plant integrates the piecewise-linear thrust exactly | up to 8.0e-5 kg (at 0.46 s); 7.2e-9 kg left at burnout | mass, CM and inertia during the burn | 2e-4 kg; 1e-7 kg at burnout in `checkIrecConfiguration` |
| Recovery. 6-DOF canopies with finite inflation (drogue 0.8 s, main 2 s) and deterministic triggers, against RocketPy's 3-DOF parachute phase with instant inflation and a noisy 50 Hz pressure trigger. Both let the main replace the drogue (since 2026-12-10) | steady descent rates within 0.1 %; lands 1.37 s earlier and 5 m apart, integrating RocketPy's `u_dot_parachute` from the plant's state at drogue deployment (review item ENV-12) | descent and landing only | none (review item ENV-12) |
| Launch rail. The plant constrains axial travel only; the two rail buttons and their 45° position are not modelled separately | not measured | rail exit | none (review item ENV-14) |
