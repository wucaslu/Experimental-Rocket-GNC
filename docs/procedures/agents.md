# Project agents

See the [Codex delegation policy](../../AGENTS.md#choosing-a-specialist).
You can name a specialist directly or ask for a single-agent response.

For example, a request to explain one MEKF setting stays with the main agent.
For a review of a filter change across several subsystems, the main agent
can trace the changed code while `estimation_reviewer` independently checks
the covariance equations. If a separate test run is warranted, assign it
once to `matlab_check_runner` and share the results.

## Model and code review

| Codex | Claude Code | Question |
|---|---|---|
| `simulink_model_inspector` | `simulink-model-inspector` | Which callback, block or signal supplies this value? |
| `gnc_physics_reviewer` | `gnc-physics-reviewer` | Does this change preserve units, frames and physical consistency across subsystems? |
| `estimation_reviewer` | `estimation-reviewer` | Do the MEKF equations, covariance and observed innovations support this conclusion? |
| `matlab_code_reviewer` | `matlab-code-reviewer` | Could this MATLAB diff break a caller, change an output shape or leak workspace state? |

## Verification and validation

| Codex | Claude Code | Question |
|---|---|---|
| `matlab_check_runner` | `matlab-check-runner` | Which checks passed, failed or could not run? |
| `test_coverage_reviewer` | `test-coverage-reviewer` | Which defects could the current assertions miss? |
| `rocketpy_reference` | `rocketpy-reference` | Can RocketPy reproduce this result under matched assumptions? |
| `data_provenance_auditor` | `data-provenance-auditor` | Which source, units and transformations produced this input? |
| `validation_engineer` | `validation-engineer` | Which independent measurements support this claim, and over what range? |

## Simulation and analysis

| Codex | Claude Code | Question |
|---|---|---|
| `flight_sim_analyst` | `flight-sim-analyst` | What do existing or newly simulated flights show by phase? |
| `monte_carlo_auditor` | `monte-carlo-auditor` | Do pairing, sample counts and uncertainty estimates justify the reported difference? |
| `performance_profiler` | `performance-profiler` | Where does runtime go, and does a measured speedup preserve results? |

## Requirements, documentation and releases

| Codex | Claude Code | Question |
|---|---|---|
| `requirements_engineer` | `requirements-engineer` | Which acceptance criteria are approved, implemented and verified? |
| `review_backlog_keeper` | `review-backlog-keeper` | Which ledger entries need evidence or an agreed update? |
| `documentation_keeper` | `documentation-keeper` | Do the guides, examples and figures match the current checkout? |
| `release_auditor` | `release-auditor` | Can another contributor reproduce the candidate revision from tracked files? |

## Scope and maintenance

Audits return findings by default. For requested edits, give the requirements
engineer the target matrix, the documentation keeper the guides to change,
or the backlog keeper the issue IDs. Keep writers on separate files.
For a saved campaign audit, provide the run folder and the claim to check.
Use the flight analyst for a new campaign.

The Codex definitions in `.codex/agents/` use the procedure below the YAML
header of the corresponding file in `.claude/agents/`. Keep procedural detail
there so the two clients use the same checks. Keep examples under `templates/`
separate from active roles.
