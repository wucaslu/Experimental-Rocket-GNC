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
`runRocketMonteCarloAnalysis` and the script `rocketMonteCarloAnalysis.m` add
distribution plots.
