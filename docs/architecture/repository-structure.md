# Repository structure and migration

The directory containing `setupRocketGNC.m` is the project root. Old review notes use paths from the revision they describe. The left column below is relative to the former `Navigation/` directory.

| Former location | Current location |
|---|---|
| `RocketPlant/NavigationRocketPlant.slx` | `models/NavigationRocketPlant.slx` |
| `Navigation.slx`, `main.m`, `csv_extract.m` | `models/legacy/Navigation.slx` and `legacy/` |
| `rocketPlantMain.m` | `scripts/initialization/` |
| `run*.m` | `scripts/simulation/`, `scripts/analysis/`, `scripts/calibration/` or `scripts/examples/` |
| `functions/aux_Rocket/` | `src/environment/`, `src/environment/weather/`, `src/control/` and `analysis/visualization/` |
| `functions/aux_Motor/` | `src/environment/motor/` |
| `functions/aux_MEKF/`, `aux_GNSS/`, `aux_Calibration/` | `src/navigation/mekf/`, `gnss/` and `calibration/` |
| `functions/aux_math/` | `src/common/math/` and `src/common/coordinates/` |
| `functions/aux_MonteCarlo/`, `aux_Observability/` | `analysis/montecarlo/` and `analysis/observability/` |
| `settings/` | `config/` by subsystem, `src/sensors/` for sensor helpers |
| Vehicle files, weather files and replay CSVs | `data/vehicles/`, `data/weather/` and `data/flight/` |
| `tests/check*.m` | `tests/unit/`, `tests/integration/` and `tests/regression/` |
| `tests/baselines/` and `tests/references/` | Same paths from the repository root |
| `cpp/` | `cpp/` at the root |
| `docs/` and review notes | `docs/procedures/`, `docs/theory/`, `docs/figures/` and `docs/reviews/` |
| Maintenance and figure generators | `tools/` |
| `RocketPlant/validation/` | `results/` |
| Simulink cache and generated code | `build/cache/` and `build/codegen/` |

## Updating local workflows

Replace `cd Navigation` and per-folder path commands with `setupRocketGNC` at the repository root. Call existing runners by name. Use `which runRocketPlant` to locate a script. Scripts outside MATLAB should use the current paths in the table.

`setupRocketGNC` configures the MATLAB path and directs caches and generated code to `build/`. The same command works in interactive and batch sessions. Model callbacks use the saved model location to locate the repository. The legacy initializer no longer starts a developer-specific MATLAB session sharing toolkit.

The migration changed the model file hashes because the initialization callbacks changed. Baseline hashes and archived weather provenance still identify the originals. Keep those records with their datasets.
