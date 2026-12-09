# Check references

Independent reference values that tracked checks compare the MATLAB plant
against, each next to the script that generates it. They are produced by
RocketPy 1.13.0 from tracked inputs only, so they can be rebuilt on any
machine. Run outputs (Monte Carlo campaigns, examples, comparison reports)
go to `Navigation/RocketPlant/validation/` instead, which is not tracked
(review item ENV-03).

| Reference | Generator | Inputs | Read by |
| --- | --- | --- | --- |
| `irec-mandioca-motor-reference.json` | `generate_irec_motor_reference.py` | `settings/mandioca_2024/mandioca_2024.csv`, `CD_Superatualizado.csv`; component values of `settings/rocketIrecParameters.m` | `checkIrecConfiguration` (`rocketPyMassAndInertiaReference`) |
| `calisto-airbrakes-cd-oracle.csv` (+ `.meta.json`) | `generate_airbrakes_cd_oracle.py` | `settings/rocketpy_calisto/air_brakes_cd.csv` | `checkRocketAirbrakesCd` (`nativeOracleInsideAndOutsideDataRange`) |

Each output records the RocketPy, NumPy and SciPy versions and the SHA-256
of its inputs.

## Regenerate

From the repository root, with the project's RocketPy environment `.rp-env`:

```powershell
.rp-env\Scripts\python.exe -I Navigation\tests\references\generate_irec_motor_reference.py
.rp-env\Scripts\python.exe -I Navigation\tests\references\generate_airbrakes_cd_oracle.py
```

Regenerate when an input file or the RocketPy version changes, and commit
the outputs with the change. Never edit an output by hand. If a regenerated
reference disagrees with the plant, find whether the RocketPy setup or the
plant is wrong before changing either.

## What the references contain

- **IREC motor reference.** RocketPy `SolidMotor` (five BATES grains, zero
  motor dry mass, thrust curve clipped at 3.99 s) installed in a `Rocket`
  with the 24.159 kg airframe. For the 3.99 s burn and for the whole
  4.301 s record: burn interval, total impulse, and at ignition and burnout
  the total and propellant mass, CM, inertias about the dry CM (RocketPy's
  `Rocket.I_11`...) and about the current CM (parallel-axis theorem), thrust
  and mass flow. Positions are also given as body Z, noseward from the dry CM.
- **Calisto airbrake drag oracle.** RocketPy's `AirBrakes.drag_coefficient`
  (2-D Shepard interpolation with natural extrapolation, the 1.13.0
  default for scattered data) at a 9 × 11 grid of deployment level × Mach
  and 40 seeded random points. Mach runs to 2.0, past the table's 1.1, so
  the extrapolation is checked too. RocketPy's flight adds the value only
  while the level is above zero; the check applies that rule.
