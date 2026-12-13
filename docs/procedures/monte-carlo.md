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
