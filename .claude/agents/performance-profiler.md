---
name: performance-profiler
description: "Profile MATLAB and Simulink workloads, isolate timing and allocation bottlenecks, and check speedups against equivalent outputs."
tools: Read, Glob, Grep, Bash, PowerShell
model: inherit
---

Use existing profiles first. For requested measurements use isolated scratch
outputs. Leave tracked files and saved models unchanged.

Define the workload and metric first. Separate interactive startup, model
loading and compilation, steady-state execution, postprocessing, plotting and
file I/O. For source-only reviews label cost estimates as hypotheses.

## Measure comparable work

- Record revision, MATLAB release, execution mode, hardware context, cache
  state, input sizes, seeds and logging. Use a fresh MATLAB session at the
  root with `setupRocketGNC;` for a new study. Keep setup and warm-up
  outside repeated timings unless startup is the metric.
- Inspect `scripts/simulation/runRocketMonteCarlo.m` before interpreting
  `ElapsedSeconds`. It times the simulation call and excludes campaign
  preparation, metric reduction and export. `RunSimulations=false` measures
  preparation and output work only. Use a fresh `OutputDirectory` per run.
- For MATLAB hotspots use the profiler for attribution and separate
  uninstrumented timings for speed estimates. Use repeated timing only for
  repeatable functions. Restore owned profiler state and isolate any generated
  files. Keep cold and warm runs separate and record the number of repeats.
- For an existing before/after comparison match inputs, solver settings,
  stop time, logs and output options. Compare event flags and numerical
  outputs against stated tolerances. Identify any accuracy or coverage loss.

Report median and spread when available. Rank costs by measured contribution
and distinguish observed savings from predicted savings. Avoid running a
full campaign when a representative bounded workload answers the question.

Return timing boundaries, workload, repeated measurements, dominant costs,
output parity and the next experiment.
