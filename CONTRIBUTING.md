# Contributing

Run `setupRocketGNC` from the repository root.

- Use lowercase directory names, lower camel case for MATLAB functions and Pascal case for classes and Simulink models. Keep existing public entry points stable.
- Start user-facing runners with `run` and name parameter scripts with the `Settings` suffix. Put reusable functions under `src/` or `analysis/` and small workflow scripts under `scripts/`.
- List each new MATLAB source folder in `setupRocketGNC.m`. Keep private helpers in `private/`. Exclude generated output and local environments from the MATLAB path.
- Keep input data, licenses and provenance together under `data/`. Write generated reports to `results/` and builds to `build/`. Check that generated files do not appear in `git status`.
- Put focused tests in `tests/unit/`, cross-component checks in `tests/integration/` and comparisons against saved results in `tests/regression/`. Use `test` for new MATLAB unit tests and retain the existing `check` entry points.
- Follow the [verification guide](docs/procedures/verification.md). For a move, compare results against the original checkout and keep reference values unchanged. Review [the issue ledger](docs/reviews/review-issues.md) before changing model behavior.
