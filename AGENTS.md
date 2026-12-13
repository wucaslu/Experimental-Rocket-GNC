# Experimental Rocket GNC

Start at the directory containing `setupRocketGNC.m`. Follow [CONTRIBUTING.md](CONTRIBUTING.md)
for source layout, naming and test placement. The [migration guide](docs/architecture/repository-structure.md)
maps paths in older reviews to this checkout.

## Choosing a specialist

Follow explicit user preferences, including single-agent requests. Otherwise
handle routine work directly, including explanations, lookups, focused edits
and individual checks. When unsure, stay single-agent.

For substantial tasks, the main agent should automatically delegate one
bounded subtask when independent review materially improves confidence or
parallel work avoids a significant delay. For example, while analyzing a
campaign, ask `monte_carlo_auditor` to verify pairing. Use a second specialist
only for a separate, substantial question. Limit automatic delegation to two
specialists total per request. Subagents must not delegate further.

Consult the [role catalog](docs/procedures/agents.md) only if needed. Send
the specific question, relevant paths or IDs, and allowed actions. Request
brief findings with evidence. Avoid duplicate reads, checks and simulations.
Keep edits with the main agent by default.

## Working in this checkout

- Use `models/NavigationRocketPlant.slx` for current analysis. The replay in
  `models/legacy/Navigation.slx` has its own Sensors copy and an older filter.
  Check both only when the change concerns both. Check embedded MATLAB Function
  code against its helpers before assuming a source edit affects the model.
- Start measurements in a fresh MATLAB session at the root. Run
  `setupRocketGNC;` **without an output**. Assigning its return value only
  lists folders. Register new source directories in that function.
- Check [simulation settings](docs/procedures/simulation.md) and
  `scripts/initialization/rocketPlantMain.m` for selector precedence. Record
  effective settings, seed and revision with comparisons. Keep independent
  MATLAB jobs from sharing a live workspace or writing the same output folder.
- Use [verification](docs/procedures/verification.md) to select focused checks.
  Preserve `tests/baselines/` and `tests/references/` during verification.
  Keep local outputs in `results/` and caches in `build/`. Report checks
  actually run separately from historical results and static inspection.
- Consult the [issue ledger](docs/reviews/review-issues.md) before changing
  model behavior. Check the latest dated evidence against current code.
  Treat proposed thresholds as proposals and simulations as research results.
