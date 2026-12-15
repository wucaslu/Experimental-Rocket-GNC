# Guidance for apogee regulation

**Design proposal** for [NavigationRocketPlant](../../models/NavigationRocketPlant.slx),
based on revision `fd5c983`. The model currently contains a connected Guidance
placeholder. The changes below are proposed work.

## First milestone

Give `GNC/Guidance` ownership of the apogee reference. Start with one scalar
output, `guidance_ref`, equal to `Airbrake.TargetApogeeAGL` in metres above
the launch site. Keep it constant throughout each simulation, including when
the airbrakes are disabled.

The first milestone is complete when the reference reaches both the control
law and its diagnostics, a target override reaches both through the same
signal, and the simulated commands and flight histories match the original
model for identical inputs.

## Proposed signal flow

```mermaid
flowchart LR
    S[Sensors] --> N
    S --> P
    M[Configured apogee above launch] --> R
    subgraph GNC
        N[Navigation] --> P[Flight Phase]
        N --> C[Control]
        P --> C
        subgraph Guidance
            G[Guidance Manager] --> D[Guidance Diagnostics]
            R[Reference Generator] --> O[Output Manager]
            R --> D
            G -. future mode selection .-> R
        end
        P -->|flight_flags| G
        N -->|estimates| D
        O -->|guidance_ref| C
    end
    C --> A[Actuator]
    D --> L[Simulation logs]
```

In the first version, the Reference Generator can be a Constant block
connected directly to the existing Outport. Add the other blocks as their
responsibilities become necessary.

| Component | Responsibility |
|---|---|
| Flight Phase | Infer flight events once and publish the existing flags. |
| Guidance Manager | Interpret those flags as mission progress and report the active objective. |
| Reference Generator | Publish the configured altitude target. Keep the parameter in [airbrakeSettings.m](../../config/control/airbrakeSettings.m) so existing scenarios can override it. |
| Guidance Diagnostics | Log the objective, reference, validity and estimated progress. |
| Output Manager | Package the reference for Control when the interface grows beyond one scalar. |
| Control | Retain `Flight_enable`, the existing laws, update schedules, delays and controller state. |
| Actuator | Retain the physical servo dynamics and deployment limits. |

## 1. Connect the existing target

At `fd5c983`, `GNC/Guidance/Reference_placeholder` emits zero. Guidance
output 1 already reaches Control input 4, where `Unused_guidance_ref`
terminates it. The active target comes from a separate Constant block at
`GNC/Control/Control Law/Target_apogee_AGL`.

1. Move the existing target Constant into Guidance in place of
   `Reference_placeholder`. Keep its value expression
   `Airbrake.TargetApogeeAGL` and connect it to `guidance_ref`.
2. Replace `Unused_guidance_ref` with a connection to a new Inport on
   `Control Law`. Keep the four external Control inputs in their current order.
3. Route that Inport to both former destinations of the Constant,
   `Guidance_enabled` input 3 and `Guidance_diagnostics` input 5.
4. Verify that the target is finite and positive during initialization.
   Keep the same value available in every phase. Use separate signals for
   permission and validity so a disabled controller never receives a zero
   target as a status code.

**Check the block ID after the move.** Four callers use the Simulink ID
`NavigationRocketPlant:1649` to locate the target. Preserve that ID if
possible. If it changes, update all four callers together and verify that
the simulation restores the original parameter value.

- [Pre-launch simulation](../../scripts/simulation/runPreLaunchSimulation.m)
- [Monte Carlo runner](../../scripts/simulation/runRocketMonteCarlo.m)
- [Airbrake example](../../scripts/examples/runRocketAirbrakeExample.m)
- [Airbrake integration check](../../tests/integration/checkRocketAirbrakeSimulation.m)

### Compatibility with the six control modes

| Mode | Existing law | What the reference means |
|---|---|---|
| 0 | Apogee predictor | Target for the predicted apogee error. |
| 1 | RocketPy | The scheduled velocity law does not regulate the target directly. Preserve its timing. |
| 2 | Legacy constrained | Preserve the comparison law and its existing command behavior. |
| 3 | Finite-horizon LQR | Target supplied to the optimizer. |
| 4 | Constrained MPC | Target supplied to the optimizer. Preserve the warm-start state. |
| 5 | Reference curves | Target used to generate the curves before the run. |

Mode 5 makes a fixed reference especially useful. The
[curve command](../../src/control/rocketAirbrakeCurveCommand.m) checks the
target and launch altitude against the stored curves. When either changes,
[regenerate the curves](../../src/control/rocketAirbrakeReferenceCurves.m)
before simulation. A target that changes during flight would require a
separate design decision.

## 2. Add mission status and diagnostics

Use the existing `flight_flags` input for the manager. Keep the first
version observational so it can be checked against the Flight Phase log
without changing commands.

| Flight interval | Proposed Guidance behavior |
|---|---|
| Pre-launch | Publish the configured reference and report initialization status. |
| Powered ascent | Track estimated progress and wait for inferred coast. |
| Coast | Report apogee regulation as the active objective while feedback is valid. |
| Descent | Mark ascent guidance complete once Flight Phase reports descent. |
| Invalid feedback | Report invalid feedback separately from the last observed mission phase. |

Only add distinct apogee or landed states when the upstream signals support
those distinctions. Keep the existing permission logic in `Control/Flight_enable`.

Use the estimated position and velocity already connected to Guidance.
The third component of `p_est` is altitude above mean sea level. Subtract
`Airbrake.LaunchAltitudeMSL` once to obtain height above launch. The third
component of `v_est` is upward velocity in m/s. Leave `gyro_b`, `acc_b` and
`q_est` unused until a guidance objective needs them. Keep plant truth and
actual actuator state in the analysis path.

Log the distinction between **height remaining** and **predicted apogee
error** explicitly. Height remaining is the target minus estimated current
height. Predicted error requires a fresh forecast and is forecast minus
target. Mode 5 produces no new apogee forecast, so mark that metric
unavailable. Compute achieved apogee error after the run.

## 3. Expand the interface when needed

Keep the scalar output until Control needs more than the target. At that
point, define a typed `Simulink.Bus` and document the following fields.

| Field | Type | Meaning |
|---|---|---|
| `targetApogeeAGL` | `double` | Positive target in metres above launch. |
| `mode` | `uint8` | Mission objective, independent of `Airbrake.ControlLawMode`. |
| `valid` | `boolean` | Whether the reference is usable for the current objective. |
| `status` | `uint8` | Diagnostic reason for the current validity or completion state. |

Define the numeric codes and test the receiving block before using these
fields to change behavior. Keep the existing controller sample times and
Navigation delays during the interface change.

## 4. Verify each change

These are proposed acceptance checks. The passing tests for the placeholder
establish a baseline for comparison.

| Check | Evidence to collect |
|---|---|
| Wiring | Extend [checkFlightPhase](../../tests/integration/checkFlightPhase.m) W5 beyond the external port to verify both internal target consumers. A terminated reference currently passes W5. |
| Target override | Run the default target and a distinct positive override. Confirm that the logged target and the law input agree, including after resetting the override. Check that stale mode 5 curves are rejected. |
| Behavior preservation | Compare the original and revised models with the same configuration, seed and solver. Compare sample times, permission flags, commanded level, actual deployment and altitude histories sample by sample. |
| Enabled and disabled cases | Include an enabled Calisto airbrake scenario. The default IREC configuration has airbrakes disabled, so it cannot demonstrate that the target affects commands. |
| Coverage | Exercise modes 0–4 with the existing reference checks. Include a separate mode 5 run and [curve export check](../../tests/integration/checkAirbrakeCurvesExport.m). |
| Diagnostics | Check phase transitions, invalid feedback and missing forecasts. Verify that adding logging leaves commands unchanged. |

Follow the [verification guide](../procedures/verification.md) and preserve
the stored baselines. Once the interface is stable, compare alternative
guidance strategies with paired Monte Carlo runs using the same sampled
conditions. Report apogee error, deployment history and missing events
alongside the effective configuration, seed and revision.
