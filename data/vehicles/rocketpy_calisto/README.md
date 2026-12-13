# RocketPy Calisto / Cesaroni M1670 example parameters

The Calisto preset (`RocketParameterSet='calisto'`) is extracted from the user-provided
`getting_started.ipynb`. Its initial configuration cells define Calisto and
the Cesaroni Pro75M1670 solid motor. Later notebook design sweeps do not
replace these defaults. Notebook cells are read as parameter data; their
forecast requests and Python code are not executed during model initialization.
The notebook was subsequently executed for comparison with RocketPy 1.13.0;
its first-flight GFS profile is archived as `weather_notebook_gfs.csv` with
source/site/date metadata in `weather_notebook_gfs.json`.

`config/vehicles/rocketPyCalistoParameters.m` derives the runtime parameters and separate
`RocketPyCalistoInfo` metadata during initialization. The previous generic
demonstration remains available with `RocketParameterSet='generic'`.

The integrated initializer currently selects `RocketScenario='rocketpy-airbrakes'`:
the official [airbrake example](https://docs.rocketpy.org/en/latest/user/airbrakes.html)
changes this vehicle's site elevation to 1400 m MSL, fin cant to 0.5° and
atmosphere to standard dry ISA with zero wind. `air_brakes_cd.csv` contains
the versioned RocketPy 1.13.0 deployment/Mach **incremental** Cd data; its
source, hash and MIT license provenance are in `air_brakes_cd.provenance.json`.
`weather_airbrakes_standard.csv` and its JSON replay the native atmosphere.
By default the scenario flies the Canario total-Cd table
(`RocketCdLookupSource='canario'`); `RocketCdLookupSource='scenario'` selects
`air_brakes_cd.csv`. The default controller is mode 5, the reference-curve law
(decision 22), at 10 Hz with the 0.2 /s actuator rate of `airbrakeMPCSettings.m`.
Mode 1 keeps Navigation feedback and IMU burnout
inference while using the intended RocketPy deployment logic: continuous
10 Hz position commands, at most 0.02 change per scheduled update at or above
1500 m AGL, and a direct zero reset on a scheduled update below that height.
The root Actuator applies that commanded position directly. There is no
200 m/s permission gate, 0.1 quantization or downward-speed stop in this mode.
Mode 2 retains those previous constraints and a separate actuator rate limit;
mode 0 retains the target-apogee predictor. `Airbrake.ControlLawMode` selects
these controller/actuator variants independently of `Rocket.MomentumModel`.
The exact-logic comparison (`rocketpy-airbrakes-exact-v2`) and the earlier
constrained mode-2 comparison (`rocketpy-airbrakes-v1`) were written to
`results/`, an untracked output folder; their reports are not
in the repository (review item ENV-03). The RocketPy airbrake drag oracle
that `checkRocketAirbrakesCd` compares against is tracked, with its
generator, in [tests/references](../../../tests/references/README.md).
Set `RocketScenario='notebook'`, `RocketWeatherSource='rocketpy-notebook'` and
`RocketCdLookupSource='scenario'` before initialization to restore the earlier
notebook configuration below. Without the third selector the Calisto default
Canario table replaces the notebook's Mach–Cd curves.

## Rocket and motor values

| Quantity | Notebook value |
| --- | ---: |
| Airframe mass, excluding motor | 14.426 kg |
| Airframe intrinsic inertia | [6.321, 6.321, 0.034] kg m² |
| Body radius | 0.0635 m |
| Motor hardware mass | 1.815 kg |
| Motor hardware intrinsic inertia | [0.125, 0.125, 0.002] kg m² |
| Burn duration / total impulse | 3.9 s / 6026.350 N s |
| Nozzle / throat radius | 0.033 / 0.011 m |
| Solid grain count / density | 5 / 1815 kg/m³ |
| Grain outer / initial inner radius | 0.033 / 0.015 m |
| Grain initial height / separation | 0.120 / 0.005 m |
| Propellant mass derived from grain geometry | 2.955911961 kg |
| Assembled wet / dry mass | 19.196911961 / 16.241 kg |

The `.eng` header lists a different propellant mass (3.101 kg). The notebook
constructs its motor from the supplied grain dimensions and density, giving
2.956 kg in its printed results; the local preset follows that same basis.
The static-fire CSV adds the explicit `(time,thrust)=(0,0)` endpoint before
the original first sample at 0.055 s. The integrated impulse then matches the
notebook's 6026.350 N s. No thrust amplitude or burn-time rescaling is applied.

## Coordinates, inertia and aerodynamics

Body +Z is noseward. The notebook rocket origin is its airframe CM. The local
plant uses the combined dry rocket CM as its fixed origin O, requiring a
uniform **+0.1048254418 m** shift to every imported body station. The nozzle
therefore lies at -1.1501745582 m, the motor hardware CM at -0.8331745582 m
and the propellant CM at -0.7531745582 m. The whole-rocket CM moves from
-0.1159726986 m at ignition to zero at burnout in this fixed frame.

Propellant inertia is derived from five annular cylinders and their fixed
initial stack spacing. `GrainInertiaEnabled=1` enables evolving solid BATES
geometry using the notebook's `GrainCount`, `GrainDensity`,
`GrainOuterRadius`, `GrainInitialInnerRadius`, `GrainInitialHeight` and
`GrainSeparation` values. The bore and both end faces regress equally while
the outer surface is inhibited. Each evaluation reconstructs burn depth from
the actual remaining mass using bounded, stateless inversion, then evaluates
intrinsic inertia and its analytic time derivative. The initial grain-center
pitch stays 0.125 m and the symmetric propellant centroid stays fixed.

Preparation derives the initial and residual fuel inertia and checks that
initial grain volume times density matches propellant mass. A nonzero residual
would retain partially burnt geometry and its inertia. Airframe, motor hardware
and propellant inertias are intrinsic about their own centroids; runtime
parallel-axis shifts assemble the motor and rocket inertias. Whole wet/dry
transverse inertias remain 9.379958820 / 7.864454690 kg m².

The static-fire curve still supplies thrust, and the existing measured-mass or
integrated-impulse history supplies depletion. The geometry calculation does
not predict combustion or thrust. The generic solid preset and hybrid/liquid
configurations retain endpoint interpolation. The motor interface and the
BATES equations are documented in the headers of
[rocketMotorPrepare.m](../../../src/environment/motor/rocketMotorPrepare.m) and
[rocketMotorSolidGrainInertia.m](../../../src/environment/motor/rocketMotorSolidGrainInertia.m).

The von Kármán nose uses a CP fraction of 0.5. The omitted fin sweep in the
notebook uses RocketPy's default, root chord minus tip chord: 0.060 m.
NACA0012 data supply the initial 2-D lift slope, 6.302535573 per rad. These
values reproduce the notebook's zero-Mach static margins of approximately
2.199 calibers at ignition and 3.112 calibers at burnout.

## Current analysis mode

For the earlier notebook open-loop analysis (`RocketScenario='notebook'` with
`RocketCdLookupSource='scenario'`), `Airbrake.Enabled=0` and `Rocket.UseCdLookup=0`. Commands and actual deployment
remain zero. The dynamics use the notebook's powered/coast **Mach–Cd curves**
directly, with Mach evaluated from local air-relative speed and atmospheric
sound speed at each integration stage. Curves cover Mach 0.01–2; the first Cd
is held down to Mach zero and queries outside the range are clamped.
The archived powered/coast curves happen to contain identical values.

The separate `cd_lookup.csv` is available for later controlled tests. It maps
the notebook's coast curve to velocity using an assumed 340 m/s sound speed
and adds the existing illustrative `0.5*level` deployment increment. It is
not calibrated airbrake data and is not the applied drag source in this
open-loop analysis.

Notebook recovery values are imported: drogue/main CdS of 1/10 m², both
trigger lags 1.5 s, and main trigger altitude 800 m AGL. The main replaces the
drogue (`Rocket.MainReplacesDrogue = 1`, since 2026-12-10); the local plant
retains its finite inflation and existing attachment assumptions.
The notebook does not specify IMU position, actuator dynamics, or complete
body length. Those existing assumptions and sensor/filter settings are retained.

## Notebook launch and weather replay

The notebook scenario replays the executed notebook's
launch site (32.990254°, −106.974998°) and GFS elevation 1471.465942 m MSL.
GFS replaced the notebook's initial 1400 m elevation. Heading is 0°, rail
inclination 85°, and the 5.2 m physical rail gives **3.8632 m effective travel**:
the upper rail button at +0.0818 m is 1.3368 m from the nozzle at −1.255 m.
Both stations use the original notebook origin; their separation is unchanged
by shifting to the local dry-CM origin. RocketPy rail-button angle +45° maps
to the local launch roll −45° after ENU→NED conversion.

With `RocketWeatherSource='rocketpy-notebook'`, `weatherSourceSettings.m`
selects the archived notebook weather.
Pressure, temperature, density, sound speed and North/East wind are sampled
from that executed GFS profile at 301 geometric MSL heights, approximately
20.67 m apart, from 1271.466 to 7471.466 m. Runtime interpolation preserves
those exported values; it may smooth native GFS slope breakpoints. RH and
Down wind are zero, matching the exported dry-atmosphere convention. Gusts
are disabled. Negative AGL wind knots retain below-pad support for loads at
fixed body stations. Out-of-range atmospheric queries fail explicitly.

This is the frozen forecast valid at **2026-10-13 12:00 UTC**, not a new live
download. No Python kernel or network request is needed for initialization.
Environment gravity remains the local gravity model at the selected site;
the gravity column in the archive is diagnostic. The existing forecast path
remains available via `RocketWeatherSource='forecast'`, or explicit forecast
date/cache inputs when no source override is present. The previous generic
vehicle still defaults to that forecast path.

## Sources and credits

The Calisto comparison uses `MomentumModel=1` to reproduce RocketPy 1.13.0's
executable momentum conventions. CM/nozzle distances and both CM derivative
signs are mapped together with translation/angular coupling, while fixed CP,
nozzle force-application and IMU stations remain physical body coordinates.
The axial rail law uses the powered drag curve. `IncludeCoriolis=1` adds
free-flight Earth rotation; accelerometer truth removes that coordinate term.
`MomentumModel=0` preserves the fixed-origin physical derivation and its
independent conservation checks. The native executable and published
derivation differ in some eccentric-reference limits; the selected native
mode is explicitly a comparison convention, not a physical-accuracy claim.
RocketPy confirmed the difference as a sign error
([issue #1186](https://github.com/RocketPy-Team/RocketPy/issues/1186)) and fixed
it on `develop` ([PR #1196](https://github.com/RocketPy-Team/RocketPy/pull/1196),
not in 1.13.0); mode 0 matches that fix. The IREC vehicle uses mode 0 (review
item ENV-01); Calisto keeps mode 1 until a RocketPy release carries the fix.

Credit belongs to the [RocketPy Team and contributors](https://github.com/RocketPy-Team/RocketPy).
`RocketPy-LICENSE.txt` preserves their upstream MIT copyright/license notice.
`provenance.json` records the notebook hash, retrieval date, source URLs and
SHA-256 hashes of the locally archived numerical assets. Whitespace was
normalized while preserving the numeric rows. The assets were retrieved from
the upstream `master` branch; the notebook does not identify a RocketPy version.

- [M1670 thrust source](https://github.com/RocketPy-Team/RocketPy/blob/master/data/motors/cesaroni/Cesaroni_M1670.eng)
- [Calisto drag data](https://github.com/RocketPy-Team/RocketPy/tree/master/data/rockets/calisto)
- [NACA0012 airfoil data](https://github.com/RocketPy-Team/RocketPy/blob/master/data/airfoils/NACA0012-radians.txt)
- [Solid motor implementation](https://docs.rocketpy.org/en/latest/_modules/rocketpy/motors/solid_motor.html)
- [Nose cone implementation](https://docs.rocketpy.org/en/latest/_modules/rocketpy/rocket/aero_surface/nose_cone.html)
- [Trapezoidal-fin implementation](https://docs.rocketpy.org/en/latest/_modules/rocketpy/rocket/aero_surface/fins/trapezoidal_fins.html)

Full-flight checks and plots were saved under
`results/rocketpy-calisto-v1`, an untracked output folder;
they are not in the repository (review item ENV-03).
