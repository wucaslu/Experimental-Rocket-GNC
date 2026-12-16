# Attitude control: rules, vehicle dynamics and implementation options

Written 2026-12-14 as the starting study for attitude control. Nothing is built yet. This page sets out the evidence and the options; the decisions at the end are yours. Related ledger items: NAV-07 and NAV-13 (roll angle and gyro scale factor), ENV-21 (roll dynamics and roll–pitch resonance), SEN-16 (sampling and coning), ACT-01…16 (actuator modelling, reused for the new actuator), CTL-12 (safety interlocks).

## 1. Summary

> **Closed 2026-12-15 with no build (your decision 41, ledger CTL-15).** Sections 9 and 10 hold the evidence. Section 10 lists the options left open, should attitude control be reopened.
>
> **Added after closure (section 11): ideal attitude hold.** An ideal hold towards vertical cuts the horizontal distance at apogee from 598 to 107 m (sd 180 → 39 m) with about 2.6° of fin deflection. It gains +14 m of apogee. The result uses truth attitude, and the Navigation tilt error would return part of the gain. The rules question (IREC §7.1.2/§7.2.2) is open. Kept closed (decision 43).

> **Update 2026-12-15 (Phase 0, section 9):** a paired 60-run Monte Carlo shows that removing the 0.5° cant roughly *doubles* the Navigation attitude error at apogee (+5.0°, 95 % CI [2.6, 7.3]). The spin averages out transverse sensor errors, so a roll damper that drives roll to zero would hurt. Doubling the cant is also worse (+4.6°) and puts every run through p = ωn. The recommendation below is superseded: if roll is controlled, regulate it to a target spin, not to zero. The plant also cannot show roll lock-in.
>
> **Update 2026-12-15 (Phase 2 bound, section 10):** an ideal, unlimited pitch/yaw rate damper leaves the apogee and drift dispersions unchanged. Its +3.5 to +6.8 m of apogee come from resisting the gravity turn, which raises the coast angle of attack. For this vehicle, neither damping case pays for an actuator; the options are listed at the end of section 10.

- **The competition rules decide the architecture.** IREC 2026 §7 and EuRoC v05 §5 allow active control only for pitch/roll *stability augmentation* (and braking). Guidance towards a target is banned, the vehicle must be stable with the surfaces inert, the surfaces must go neutral beyond 30° from the launch elevation (IREC), and they must stay neutral through boost. That rules out TVC on the solid motor and confines the control window to coast.
- **The IREC vehicle has a large, cheap target: roll.** The 0.5° fin cant spins it to 9.8 rad/s (563 °/s) at burnout, and it rolls about 6600° by apogee (18 revolutions). Most of the NAV-07 attitude error comes from this roll times the gyro scale-factor error. The roll rate also stays at 0.44–0.61 of the pitch natural frequency, the regime ENV-21 asks about.
- **The pitch/yaw weathercock mode is lightly damped**, at ζ ≈ 0.06–0.07 and 0.4–3.6 Hz. A rate damper could raise that, but its benefit to apogee or drift is a hypothesis this study did not measure.
- **Recommended path (for your decision):**
  1. Phase 0: run passive baselines (cant 0 vs 0.5°) to put a number on the value of active roll control.
  2. Phase 1: a roll-rate damper on the tail fins (tabs or all-moving fins), using a PI law scheduled on dynamic pressure, with a fast inner loop of at least 100 Hz, plus the rule-driven state machine.
  3. Phase 2: optionally, pitch/yaw rate damping with the same surfaces. Canards are not recommended for roll (control reversal, section 5).
- **The model needs infrastructure first.** It needs a deflection input into the plant's roll and fin forces, a control rate faster than the current 50 Hz, and a new Attitude Control and actuator block.

## 2. What the rules allow

| Requirement | IREC DTEG 2026 V1.1 (23 Feb 2026), §7 | EuRoC DTEG v05 (25 Mar 2024), §5 |
|---|---|---|
| Purpose | §7.1.1: "strictly for pitch and/or roll stability augmentation, or for aerodynamic braking" | §5.1: pitch/roll stability augmentation, braking, guided recovery, precision landing, guided deployable loads |
| Guidance | §7.1.2: never "actively guided towards a designated spatial target or GPS location" | §5.5 recommends holding the nominal ballistic trajectory down the corridor centreline (133°, rail azimuth); crosswind compensation allowed |
| Natural stability | §7.2.1: stable with the CAS removed or "inert and mechanically neutral"; §7.2.2: ACS "only mitigate small perturbations" | §5.2: same, "mechanically locked" |
| Fail-safe | §7.3.1: neutral on abort, primary power loss, or attitude more than 30° from launch elevation; §7.3.2: neutral = no moment | §5.3: neutral on any abnormal condition or abort |
| Dormancy | §7.4: neutral until burnout, **or** past max Q, **or** 2000 m AGL (10k category) | §5.4: 1500 m AGL by default (500 m with limited flight history). Roll-only special case: spin *induction* from rail exit; de-spin or roll-angle control only from 1500 m |
| Electronics, energetics | §7.5: safety-critical wiring (§6.12), no COTS redundancy needed; §7.6: energetics per §6.14 | §5.6, §5.7: similar |

Consequences for the design:

- **TVC is excluded in practice.** The surfaces must stay neutral through boost, and on a solid motor thrust exists only in boost.
- **IREC 10k window:** the controller may act from max Q (3.26 s) or burnout (3.99 s), whichever comes first, until the tilt exceeds launch elevation ± 30° (23.6 s on the nominal flight, 3460 m). That gives about 20 s.
- **EuRoC window:** for de-spin, from 1500 m AGL (≈ 8.5 s here), not from max Q. A roll damper's benefit is therefore smaller at EuRoC.
- **The tilt cut-off needs an onboard tilt estimate.** The MEKF attitude becomes a safety input: its error and its validity flag (CTL-12) matter.
- **Rate dampers fit the wording best.** A pure rate damper (target rate 0) is plainly "stability augmentation". Holding a roll angle is allowed but delayed at EuRoC. An attitude hold towards vertical is arguable at IREC ("small perturbations") and explicitly invited at EuRoC (§5.5). Ask the organisers before relying on it.

## 3. What the vehicle does today

One nominal flight of `NavigationRocketPlant`:
- Settings: IREC defaults, sensor error profile `stressed`, scenario `nominal`, realism defaults on (decision 34).
- Revision: e7df3f9.
- Session: an existing MATLAB session, not a fresh one.
- Derivatives: finite-differenced on `rocketPlantAerodynamics` along the truth trajectory, about the instantaneous CM.
- Roll control effectiveness Lδ: a 1° change of the cant of all four fins. This is the authority of all-moving fins; a tab gives a fraction of it.
- Scratch script: `attitudeStudy.m` (not in the repo).

| t [s] | Mach | q̄ [kPa] | Lp [N·m·s/rad] | roll τ = Izz/−Lp [s] | Lδ [N·m/°] | Mα [N·m/rad] | Mq [N·m·s/rad] | pitch fn [Hz] | ζ | static margin [cal] |
|---|---|---|---|---|---|---|---|---|---|---|
| 2.0 | 0.54 | 17.3 | −1.26 | 0.10 | 14.7 | −2315 | −25.3 | 1.98 | 0.07 | 2.17 |
| 3.99 (burnout) | 0.92 | 46.1 | −2.14 | 0.05 | 42.1 | −6816 | −42.2 | 3.55 | 0.07 | 2.78 |
| 8 | 0.67 | 21.4 | −1.33 | 0.09 | 18.7 | −2958 | −26.4 | 2.34 | 0.07 | 2.69 |
| 12 | 0.48 | 10.3 | −0.85 | 0.14 | 8.65 | −1336 | −17.1 | 1.57 | 0.06 | 2.59 |
| 16 | 0.34 | 4.7 | −0.55 | 0.21 | 3.84 | −585 | −11.0 | 1.04 | 0.06 | 2.54 |
| 20 | 0.21 | 1.7 | −0.32 | 0.37 | 1.35 | −204 | −6.4 | 0.61 | 0.06 | 2.51 |
| 22 | 0.15 | 0.8 | −0.22 | 0.52 | 0.67 | −102 | −4.5 | 0.43 | 0.06 | 2.50 |

> **Caveat (2026-12-16).** The Mα column is high. The TVC design basis (`tvc-design.md`, section 4, note on Mα) re-derived Mα on the same plant code and checked it against CNα × q̄ × S × static margin × d: −1508 N·m/rad at 2.0 s (this table: 54 % high) and −5538 at 3.9 s (about 23 % high near burnout). The pitch frequencies here, and c = Mα/q̄ = 0.14 m³ used in section 10, inherit the error. The conclusions of this study do not change. The table is kept as measured (ledger CTL-15, CTL-17).

Izz (roll) = 0.116 kg·m², Ixx = Iyy = 13.7 kg·m² after burnout.

Nominal flight events:
- **Times:** burnout 3.99 s; max Q 49.6 kPa at 3.26 s (Mach 0.94); apogee 3498 m at 26.4 s.
- **Tilt:** 5° on the rail, 6.0° at burnout, launch + 30° at 23.6 s.

| t [s] | 3 | 4 | 8 | 12 | 16 | 20 | 24 |
|---|---|---|---|---|---|---|---|
| roll rate p [rad/s] | 9.7 | 9.8 | 7.1 | 5.1 | 3.6 | 2.2 | 1.2 |
| p / ωn (pitch) | 0.43 | 0.44 | 0.48 | 0.52 | 0.55 | 0.58 | — |

What these numbers say:

1. **The derivatives are consistent with the simulated roll.** The steady roll rate −Lδ·δcant/Lp = 42.1 × 0.5 / 2.14 = 9.8 rad/s equals the simulated 9.84 rad/s at burnout.
2. **Roll is fast and its gain varies widely.** The open-loop roll time constant is 0.05–0.5 s, and the control effectiveness falls 60:1 across the window, roughly with q̄. A fixed-gain law cannot serve the whole window: it needs scheduling on q̄, or an inversion that normalises it.
3. **The current 50 Hz model rate is too slow for a roll loop.** At burnout the roll pole sits at 20 rad/s (3.2 Hz). A useful rate loop needs a crossover of a few hertz, and with 50 Hz sampling, a servo lag and a one-sample delay, the phase margin would be poor. Plan for a 100–250 Hz inner loop on raw gyro rate, like the flight computer would run.
4. **Roll damping helps Navigation directly.** The ledger (NAV-07, line "Mechanism") ties the 5800–7500° of roll by apogee, times the gyro scale-factor error, to the roll part of the attitude error. Under IREC rules the damper can act only from 3.3 s, after about 1000–1400° of roll in the burn. Even so, it would remove most of the coast roll. How much attitude error that saves has to be measured, not assumed.
5. **The roll–pitch ratio rises through the coast.** p/ωn grows from 0.44 to about 0.6. Roll lock-in and resonance (NASA Aerobee and Nike-Apache studies, Hoult & Tran 2015, Georgia Tech Darcy II thesis) occur when p approaches ωn. The nominal flight stays below that, but a Monte Carlo with misalignment and cant dispersions (ENV-15) has not been checked (ENV-21). A roll-rate limiter keeps p far from ωn by construction.
6. **Pitch/yaw is lightly damped but statically very stable.** With a static margin of 2.5–2.8 cal and ζ ≈ 0.06–0.07, the weathercock oscillation rings for several cycles after gusts and the tip-off. Stability augmentation here means adding pitch damping (Mq). Whether that changes apogee dispersion or drift is open (Phase 2).

## 4. What attitude control could improve

| Effect | Mechanism | Evidence so far | How to measure |
|---|---|---|---|
| Navigation attitude error (NAV-07) | less accumulated roll times scale-factor error | strong (ledger NAV-07, NAV-13, SEN-21) | MC attitude error at apogee and at the 30° cut, damper on/off, paired seeds |
| Roll–pitch resonance margin (ENV-21) | p held well below ωn | nominal ratio 0.44–0.6; dispersions unknown | MC of max p/ωn with misalignment and cant dispersions |
| Airbrake effectiveness and prediction (CTL-05) | less coning and fewer AoA oscillations, so cleaner drag | weak, untested | MC apogee error with the airbrake on |
| Apogee and drift dispersion | pitch damping against gust response | hypothesis | Phase 2 MC |
| Camera footage, payload | low roll rate | qualitative | — |

A passive alternative exists: fly with zero cant. Roll then comes only from misalignment and asymmetry, and that is not a free choice. Some spin averages thrust misalignment and fin asymmetry, which is why many teams cant on purpose (Nike-Apache recommendation: cross ωn early or stay below it). That trade is Phase 0.

## 5. Actuators

| Option | Roll | Pitch/yaw | Main risk | Verdict |
|---|---|---|---|---|
| **Tabs on the tail fins** (trailing-edge ailerons) | yes, no reversal from upstream surfaces | yes with 4 independent tabs | small authority, hinge loads; the MIT Xanthus team's tab CLα prediction was wrong (CFD on an isolated fin) | **recommended for roll** |
| **All-moving tail fins** (differential cant) | yes, large authority; maps directly onto the plant's existing cant term | yes | big servos, fin flutter (ACT-15), natural-stability rule needs mechanical neutral lock | strong alternative |
| **Canards** (forward) | roll reversal: their vortices hit the tail fins and induce the opposite roll | yes, but forward lift reduces the static margin while deflected | PSAS LV2.3 2010 flight showed full control reversal; missile literature (DeSpirito et al., ARL; NASA canard studies) documents adverse induced roll | not recommended for roll; possible for pitch only |
| Cold-gas RCS | yes | yes | mass, energetics rules (§7.6), little authority at high q̄ | no |
| TVC | — | — | not allowed during boost; no thrust after | excluded |
| Free-rolling tail ("spin can", PSAS Oct 2010) | decouples the airframe from the fin roll | — | bearing loads, hysteresis | passive alternative to Phase 1 |

Fin or tab deflection is the same physical input as the plant's fin cant, `rollMoment = q̄·S·d·(kForce·CNα,fin·δ − kDamp·…·p)` in `rocketPlantAerodynamics`. A collective deflection therefore needs only a time-varying cant input. Independent per-fin deflections (for pitch/yaw) need the fin set split into four surfaces with their own normal force.

## 6. Control laws

All candidates share the same plant structure, `Izz·ṗ = Lp(q̄,V)·p + Lδ(q̄)·δ + Ldist`. They also share three needs:
- a schedule or normalisation on q̄ (from the MEKF velocity and the onboard atmosphere, or from the baro);
- slew and position limits;
- anti-windup.

| Law | Idea | For | Against | References |
|---|---|---|---|---|
| **PI on roll rate, gains scheduled on q̄** (δ = (Kp·e + Ki∫e) / q̄ normalised) | classic missile/sounding-rocket roll autopilot | simple, transparent, easy to code (C++ like mode 5), robust margins analysable per operating point | needs an Lδ model; tuning per point | Blakelock, *Automatic Control of Aircraft and Missiles*; Siouris, *Missile Guidance and Control Systems*; student IREC PID papers (SAE 2025-36-0105) |
| **LQR / LPV with integral action** | linear model at each q̄, gain table | optimal trade of rate error vs deflection; extends naturally to the coupled pitch/yaw/roll MIMO case | same model dependence; more tuning knobs; little gain for a 1-state roll loop | IST theses on gain-scheduled TVC sounding rockets; Zipfel, *Modeling and Simulation of Aerospace Vehicle Dynamics* |
| **INDI** (incremental nonlinear dynamic inversion) | δ = δ₀ + (ν − ṗ_meas)·Izz/Lδ | needs only Lδ, not Lp or the disturbance; robust to aero error; self-normalises with q̄ | needs ṗ (differentiated gyro, filtered and synchronised with δ), sensitive to actuator delay; stability proofs harder | Acquatella (DLR/TU Delft 2020); launcher INDI, arXiv 2307.00372; *Aerospace* 12(4):296 (2025) |
| MPC | constrained optimisation | handles limits explicitly | overkill for a 1-state loop; timing risk (CTL-07 already open for the airbrake MPC) | — |

**Suggested order:** build the q̄-scheduled PI rate damper first as the reference law. Then prototype INDI against it in the same Monte Carlo, because the main uncertainty is the tab effectiveness (MIT Xanthus lesson) and INDI is the law that tolerates it best. Keep both behind a selector, like `Airbrake.ControlLawMode`.

Rate feedback should use the calibrated raw gyro, not the MEKF. A bias error only shifts the damped rate by a few °/s, and the MEKF runs too slowly. The MEKF is still needed for the tilt cut-off, for q̄ and for the dormancy logic (max Q or burnout detection, which the Flight Phase block already infers).

## 7. What the model needs

1. **Plant input:** a deflection vector δ(t) (collective for Phase 1, four fins for Phase 2) into `rocketPlantAerodynamics`, held over each step, with exactly bit-identical results when δ ≡ 0 (your options-as-settings rule).
2. **Rates:** either a faster controller and gyro path (100–250 Hz) inside the 50 Hz frame (sub-stepped inside the plant step, like the RK4 sub-steps), or a lower `Rocket.Ts` for runs with attitude control. Sensor timing (SEN-16) matters at these rates.
3. **Actuator model:** reuse the ACT-05/06 structure (slew limit, delay, lag, backlash, resolution) as separate truth settings for the roll servos. Add hinge-moment load later (ACT-07 analogue).
4. **Attitude Control block:** state machine (dormant → armed at max Q or burnout, plus altitude per competition → active → neutral on |tilt − launch elevation| > 30°, power loss, invalid Navigation or abort), the law, limits, logging.
5. **Truth-side uncertainty for Monte Carlo:** tab effectiveness scale (±30 %), fin cant and misalignment dispersions (ENV-15), servo parameters.
6. **Checks:** a unit test of the law against the linear model (step response, margins per q̄ point); an integrated check (damper off is bit-identical; damper on holds |p| below a threshold after arming; surfaces neutral past 30°); and a paired Monte Carlo against Navigation attitude error.

## 8. Decisions for you

1. **Scope.** (a) Roll-rate damping only [recommended first]; (b) roll + pitch/yaw rate damping; (c) also attitude hold towards the nominal trajectory (EuRoC §5.5 only; ask ESRA before relying on it at IREC).
2. **Actuator to model.** (a) Trailing-edge tabs on the four tail fins [recommended]; (b) all-moving tail fins; (c) canards (pitch only, not roll).
3. **Phase 0 first?** Run the passive baselines (cant 0 vs 0.5°, with the misalignment Monte Carlo) before building, to put a number on the benefit. [Recommended: yes, ~1 h of runs.]
4. **Control rate in simulation.** (a) Sub-stepped controller inside the 50 Hz frame [recommended: bit-identical when off]; (b) lower `Rocket.Ts` for attitude-control runs.
5. **Law.** (a) PI scheduled on q̄, then INDI as a second mode [recommended]; (b) LQR/LPV from the start.
6. **Competition.** Which dormancy rules to implement as defaults: IREC 10k (max Q or burnout) or EuRoC (1500 m)? Both as a setting, IREC default?

## 9. Phase 0 results: passive fin cant (2026-12-15)

**Setup:**
- Model: `NavigationRocketPlant` at e7df3f9. The runs used a clean detached worktree, because another editor was changing the model in the main checkout during the first attempt; those 180 runs failed and were discarded.
- Defaults: IREC, sensor profile `stressed`, realism defaults on, Monte Carlo seed 20261014.
- Campaigns: three, 60 runs each, with identical draws. Only the nominal `Rocket.FinCant` differs (0°, 0.5°, 1.0°). The per-run cant dispersion (σ 0.05°) and the 0.1° thrust misalignment come on top.
- Run length: 32 s after ignition.
- Window metrics run from arming (max Q or burnout) to the 30° tilt cut (23.4 s mean).
- Scripts: `phase0Run.m` and `phase0Analyze.m` (scratch, not in the repo).

| Metric (mean / P95) | cant 0° | cant 0.5° (current) | cant 1.0° |
|---|---|---|---|
| Peak roll rate [rad/s] | 0.87 / 1.95 | 10.1 / 12.0 | 20.1 / 22.1 |
| Roll from arming to the 30° cut [°] | 490 / 1160 | 5690 / 7000 | 11380 / 12780 |
| Max p/ωn, arming to cut | 0.08 / 0.17 | 0.78 / 0.99 | 1.55 / 1.96 |
| Max p/ωn while q̄ ≥ 2 kPa | 0.06 / 0.13 (0/60 ≥ 1) | 0.64 / 0.77 (0/60 ≥ 1) | 1.28 / 1.41 (60/60 ≥ 1) |
| Navigation attitude error at apogee [°] | 9.3 / 27.2 | 4.3 / 8.4 | 8.9 / 21.7 |
| — tilt part / roll part [°] | 8.6 / 3.0 | 3.9 / 1.3 | 8.4 / 2.4 |
| Navigation attitude error, coast RMS [°] | 6.5 / 15.1 | 5.9 / 11.6 | 15.6 / 31.2 |
| Apogee [m AGL] | 3466 | 3467 | 3468 |

Paired differences against 0.5°, mean and 95 % CI:

| | 0° minus 0.5° | 1.0° minus 0.5° |
|---|---|---|
| Attitude error at apogee | +5.0° [2.6, 7.3] | +4.6° [3.2, 6.0] |
| Tilt part of that error | +4.6° [2.4, 6.9] | +4.4° [3.1, 5.8] |
| Coast RMS attitude error | +0.6° [−0.8, 2.0], no difference | +9.7° [8.1, 11.3] |
| Apogee | −1.7 m [−3.0, −0.4] | no difference |
| Burnout tilt, max coast AoA | no difference | no difference |

**What this changes:**

1. **Less roll is not better for Navigation.** Removing the spin roughly doubles the attitude error at apogee, mostly in tilt. This matches rotation modulation in inertial navigation: spinning about one axis turns constant errors on the transverse gyro axes into oscillations that average out. Errors on the spin axis are not modulated and grow with the roll angle, which matches the 1.0° case getting worse again. In this vehicle the spin acts as free carouseling. *This explanation is a hypothesis consistent with the data; the error terms have not been isolated run by run.* See the rotation-modulation literature in section 12.
2. **The current 0.5° cant is already a good passive point.** Its coast-window resonance ratio has P95 0.77 above 2 kPa, and its Navigation error is the lowest of the three. Doubling the cant puts every run through p = ωn at significant dynamic pressure.
3. **The plant cannot show roll lock-in.** Every 1.0° run crosses p = ωn with no growth in angle of attack. That is expected: the plant has none of the couplings that cause lock-in (induced roll from angle of attack and fin interference, lateral CM or mass asymmetry, Magnus terms). Its resonance margins are kinematic only; whether a crossing is dangerous cannot be judged in this model (ENV-21).
4. **Revised objective for active roll control.** A damper that drives p to zero would make Navigation worse. If roll control is pursued, it should regulate p to a target spin. The target should be high enough to modulate the transverse errors and low enough to limit the spin-axis roll error and keep p/ωn below about 0.7 while q̄ matters. Its value over a well-chosen passive cant is then robustness to as-built cant and misalignment errors (σ 0.05° here; real builds may be worse). That benefit has not been measured yet.
5. **Apogee is insensitive** to roll (±2 m).

**Next options (for your decision):**
- (a) A finer passive sweep (0.25°, 0.35°, 0.75°) to locate the best spin for Navigation, about 45 min. This also tells a controller its target rate.
- (b) Widen the cant and misalignment dispersions to as-built values, to see whether the passive spin stays inside the good band. This is the case for an active spin regulator.
- (c) Model the lock-in couplings before trusting any resonance margin.
- (d) Move the attitude-control effort to pitch/yaw damping (Phase 2), since roll is adequate passively.

## 10. Phase 2 bound: ideal pitch/yaw damper (2026-12-15)

**Question.** What is the most an ideal pitch/yaw rate damper could buy, within the rules' window, before any actuator or law is designed?

**Setup:**
- Same worktree (e7df3f9), seed and defaults as section 9. Fin cant 0.5°.
- Three paired campaigns of 60 runs, 32 s each.
- A scratch term in `rocketPlantLoads` (worktree only, not in the repo) adds the moment −D·[ωx; ωy; 0], with D = 2ζa·√(Iyy·c·q̄) and c = Mα/q̄ = 0.14 m³ (section 3; high, see the caveat there). This raises the weathercock damping ratio by ζa at every q̄.
- The damper is active from burnout until the elevation leaves launch elevation ± 30° (IREC §7.3, §7.4). There is no authority limit, no delay, and no sensor or actuator error.
- Cases: ζa = 0 (as today), 0.3 and 0.7. The plant already gives ζ ≈ 0.07.
- Scripts: `dampRun.m` and `dampAnalyze.m` (scratch).

| Metric (mean / P95) | ζa = 0 | ζa = 0.3 | ζa = 0.7 |
|---|---|---|---|
| Apogee [m AGL] (sd) | 3467 (86.9) | 3471 (86.5) | 3474 (86.2) |
| Horizontal distance at apogee [m] (sd) | 598 (180) | 584 (176) | 569 (172) |
| Coast transverse body rate, RMS [°/s] | 2.77 | 2.37 | 2.25 |
| Coast flight-path AoA, RMS [°] | 2.6 / 4.8 | 3.4 / 6.8 | 5.3 / 13.8 |
| Coast flight-path AoA, max [°] (median; runs > 20°; runs > 45°) | 5.4; 2/60; 1/60 | 5.9; 14/60; 2/60 | 11.8; 22/60; 13/60 |
| Damper moment, max [N·m] | — | 5.7 / 9.6 | 10.2 / 21.3 |
| Equivalent all-moving-fin deflection, max [°] (median / P90) | — | 1.8 / 6.4 | 5.1 / 22.1 |
| Navigation attitude error at apogee [°] | 4.34 | 4.13 | 3.94 |

AoA here is measured against the ground velocity, not the air velocity. Fin deflection is the damper moment divided by the fins' own Mα at that instant; tabs would need several times more.

Paired differences against ζa = 0, mean and 95 % CI:

| | ζa = 0.3 | ζa = 0.7 |
|---|---|---|
| Apogee | +3.5 m [3.0, 3.9] | +6.8 m [5.9, 7.8] |
| Horizontal distance at apogee | −13.9 m [−14.9, −12.9] | −29.3 m [−31.6, −27.1] |
| Coast AoA RMS | +0.9° [0.4, 1.3] | +2.7° [1.8, 3.7] |
| Navigation attitude error at apogee | −0.20° [−0.29, −0.12] | −0.40° [−0.55, −0.25] |
| Dispersion (sd ratio, apogee / North / East) | 1.00 / 0.98 / 0.97 | 0.99 / 0.96 / 0.94 |

**What this says:**

1. **The weathercock oscillation is not a significant error source for this vehicle.** Even ideal, unlimited damping leaves the apogee dispersion unchanged (sd ratio 0.99) and the drift-at-apogee dispersion within 2–6 %. Wind, thrust and launch errors dominate the dispersions, not the lightly damped mode.
2. **The small mean gains come from resisting the gravity turn, not from damping.** A damper on inertial body rate opposes every rotation, including the slow pitch-over of the velocity vector. The vehicle therefore turns less (+1–2° of elevation over 15 s), climbs slightly higher (+3–7 m) and drifts less before apogee (−14 to −29 m). That is attitude hold by another name, the grey zone of IREC §7.2.2 (section 2).
3. **The same effect drives the angle of attack up.** The vehicle lags its own flight path: with ζa = 0.7 one run in five exceeds 45° before the 30° cut, as q̄ falls and the flight path turns faster. Aircraft yaw dampers avoid exactly this by passing the rate through a washout (high-pass) filter, so that steady turns are not opposed. A washout damper would remove the AoA penalty, and with it the apogee and drift gains of point 2.
4. **The authority cost is high late in the coast.** The moments are small (10 N·m at most), but the tail fins lose effectiveness with q̄, and the equivalent full-fin deflection reaches 22° at P90 for ζa = 0.7. Tabs would saturate.
5. **The Navigation benefit is marginal:** −0.2 to −0.4°, against the +5° that removing the spin costs (section 9).

**Conclusion of Phases 0 and 2.** For this vehicle under these rules, neither roll damping nor pitch/yaw damping pays for an actuator. Roll is best left spinning (the passive 0.5° cant is the best of the cants tested), and the pitch mode is not what limits dispersion. The remaining case for attitude control is robustness. An active spin regulator would hold a good spin rate whatever the as-built cant and misalignment (section 9, option b, not measured). Beyond that, it would serve as a technology demonstrator.

**Options (for your decision):**
- (a) Close the attitude-control study for now. Record it in the ledger as studied, no build, and return to the open High items (for example CTL-01 airbrake data, NAV-07).
- (b) Test the robustness case: widen the as-built cant and misalignment dispersions and check whether the passive spin leaves the good band (≈ 45 min of runs).
- (c) Build a roll-spin regulator as a technology demonstrator anyway: tabs, a PI law scheduled on q̄, a target spin around 10 rad/s.
- (d) Test a washout pitch damper, if the purpose is load and AoA reduction rather than apogee.

## 11. Vertical hold bound (2026-12-15, after closure)

**Question.** Sections 9 and 10 tested damping only. What does an ideal attitude hold buy, either towards vertical or towards the launch-rail direction (scope option 1c), and how much authority does it need?

**Setup:**
- Revision 1178aa8, which has the same code as e7df3f9. A detached scratch worktree.
- Seed, defaults and the 60 draws are the same as sections 9 and 10. The baseline is the saved ζa = 0 campaign of section 10, paired by run ID. Fin cant is 0.5°. Each run lasts 32 s.
- A scratch term in `rocketPlantLoads` (worktree only, not in the repo) applies a pure couple to the transverse axes, made of two parts:
  - it cancels the aerodynamic transverse moment about the CM;
  - it adds `Ixx·(ωc²·e − 2ζc·ωc·ω)`, where `e` is the rotation from the body axis to the target direction, ωc = 2π·1 Hz and ζc = 0.7.
- The hold is active from burnout until the elevation leaves launch elevation ± 30°.
- The hold uses truth attitude. There is no sensor, Navigation or actuator error.
- Equivalent all-moving-fin deflection = moment / (0.194 m³ · q̄). The 0.194 m³ is the fins' Mα/q̄, finite-differenced at 5–20 s; it varies by ±4 %. It is reported while q̄ ≥ 1 kPa.
- Cases:
  - `vert`: hold vertical.
  - `rail`: hold the true rail direction (85° elevation, rail azimuth).
  - `vertlim`: vertical, with the moment capped at 10° of equivalent fin deflection.
- Scripts: `holdRun.m` and `holdAnalyze.m` (scratch, not in the repo).

| Metric (mean / sd) | baseline | vertical hold | rail hold |
|---|---|---|---|
| Apogee [m AGL] | 3467 / 86.9 | 3481 / 85.0 | 3489 / 84.7 |
| Horizontal distance at apogee [m] | 598 / 180 (P95 953) | 107 / 39 (P95 172) | 367 / 52 (P95 439) |
| Flight-path elevation at 20 s [°] | 71.3 / 5.5 | 87.2 / 1.4 | 82.3 / 2.0 |
| AoA while q̄ ≥ 1 kPa, RMS / max [°] | 1.6 / 3.5 | 1.8 / 4.8 | 1.9 / 4.7 |
| Hold moment, max (P95) [N·m] | — | 368 (579) | 169 (344) |
| Equivalent fin deflection while q̄ ≥ 1 kPa, max mean (P95) / RMS [°] | — | 2.6 (4.1) / 0.55 | 1.8 (2.5) / 0.65 |
| Navigation attitude error at apogee [°] | 4.34 | 5.99 | 3.75 |

Paired differences against the baseline, mean and 95 % CI:

| | vertical hold | rail hold |
|---|---|---|
| Apogee | +13.6 m [11.3, 15.8] | +22.1 m [17.5, 26.7] |
| Horizontal distance at apogee | −491 m [−535, −447] | −231 m [−274, −188] |
| Dispersion sd ratio (apogee / North / East) | 0.98 / 0.26 / 0.19 | 0.98 / 0.28 / 0.20 |
| Max AoA while q̄ ≥ 1 kPa | +1.3° [0.9, 1.7] | +1.2° [0.8, 1.6] |
| Navigation attitude error at apogee | +1.65° [1.10, 2.20] | −0.58° [−1.02, −0.15] |

The 10° cap never binds while q̄ ≥ 1 kPa. Up to apogee, `vertlim` is identical to `vert`; the two differ only in when the 30° cut happens after apogee, once q̄ is near zero.

**What this says:**

1. **Holding attitude is what works; damping did not.** An ideal hold collapses the drift at apogee. For the vertical hold, the mean falls from 598 to 107 m and the scatter is about 4–5 times smaller, because the vehicle no longer weathercocks into the wind or follows the gravity turn. Apogee gains only 14–22 m, and its dispersion is unchanged. The first-order cause is clear: the 2.5–2.8 cal static margin turns the airframe into the relative wind, and that wind, not the lightly damped mode, sets the drift.
2. **The authority is small.** The peak moment comes from pulling the 6° burnout tilt back to vertical at high q̄. That takes about 2.6° of all-moving-fin deflection (P95 4.1°), and only 0.5° RMS afterwards. Tabs would need a few times more and are probably still feasible; this has not been sized.
3. **The angle of attack rises only slightly** (+1.3° at most while q̄ matters). Holding a fixed direction is not the same as the rate damper, which lagged the turning flight path (section 10).
4. **The ideal result overstates the real one.** A real hold would steer to the Navigation tilt, not the truth. A tilt error of ε gives a flight path about ε off target. That is roughly 2800 m of climb × ε, so about 50 m per degree. The coast tilt error is 4–6° RMS on average and much larger in the tail runs (NAV-07, section 9). It would therefore return a large part of the 490 m. *This estimate is first-order. The hold on the MEKF attitude has not been simulated.*
5. **Holding vertical makes the Navigation error at apogee worse (+1.7°).** The rail hold makes it slightly better (−0.6°). The cause has not been isolated. One candidate is a near-vertical apogee: the tilt reference to gravity is then weakest, and the vehicle tips over late at low q̄.
6. **The rules remain the deciding question.** At EuRoC, §5.5 invites the rail hold, and crosswind compensation is allowed. At IREC, a hold "towards vertical" removes about 490 m of downrange travel. That goes well beyond "mitigate small perturbations" (§7.2.2), and the organisers could read it as guidance (§7.1.2). Section 2 stands: ask before relying on either.

**Options (for your decision):**
- (a) Record the result and keep CTL-15 closed. The bound is now known: worthwhile for drift, not for apogee.
- (b) Simulate the hold on the MEKF attitude, with a sensor and servo model. This is the real test of point 4, and it needs the plant deflection input of section 7, item 1, so it means building that input.
- (c) Ask ESRA (EuRoC rail hold) and the IREC organisers (vertical hold) before any build.
- (d) Find the Navigation cause of point 5 first.

**Your decision (2026-12-15, ledger decision 43): (a), keep the study closed for now.**

## 12. References

Rotation modulation, added 2026-12-15 (summaries read, full texts not reviewed):
- Overview of rotation-modulated INS (MDPI *Sensors* 24(15):5025, 2024, [link](https://www.mdpi.com/1424-8220/24/15/5025)).
- Velocity-based calibration in a rotational INS ([PMC4570330](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC4570330/)).
- Rotation modulation on a spinning projectile ([MDPI *Applied Sciences* 15(3):1667](https://www.mdpi.com/2076-3417/15/3/1667)).

Rules (read from the PDFs on 2026-12-14):
- ESRA, *International Rocket Engineering Competition Design, Test & Evaluation Guide*, Revision 2026 V1.1, effective 23 Feb 2026, §7 ([PDF](https://static1.squarespace.com/static/687d3841f7d71450d1ba824d/t/69a0d10868129127b9febed4/1772146953831/2026+IREC+DTEG+V1.1+-+REDLINES.pdf)).
- Portugal Space, *EuRoC Design, Test & Evaluation Guide*, PTS_EDU_EuRoC_ST_000455 v05, 25 Mar 2024, §5 ([PDF](https://euroc.pt/wp-content/uploads/2024/04/PTS_EDU_EuRoC_ST_000455_DTEG_v05.pdf)). Check against the 2025/2026 issue before use.

Flight experience with student roll control (summaries read, full texts not reviewed):
- PSAS, LV2.3 roll control and control reversal, 2010 ([reversal analysis](https://archive.psas.pdx.edu/lv2c_launchdata-2010-06-27/controlreversal/), [roll control](https://archive.psas.pdx.edu/rollcontrol/), [code](https://github.com/psas/roll-control)).
- MIT Rocket Team, *Xanthus Control Report II* (tab roll control, CLα misprediction) ([PDF](https://wikis.mit.edu/confluence/download/attachments/348694277/Xanthus_Control_Report_II.pdf?api=v2)).
- Oregon State trim-tab roll-control trade study ([PDF](https://obraitsch.github.io/assets/files/designproposal.pdf)).
- Kukla, CTU bachelor thesis 2024, active roll control for a student rocket ([PDF](https://wiki.control.fel.cvut.cz/mediawiki/images/f/f8/Bp_2024_kukla_ondrej.pdf)).
- *Development of a PID Attitude Control System for Sounding Rockets in the IREC*, SAE 2025-36-0105 ([abstract](https://saemobilus.sae.org/papers/development-a-pid-attitude-control-system-sounding-rockets-international-rocket-engineering-competition-2025-36-0105)).
- Sheffield, *Improved attitude stabilisation system augmented sounding rocket* (canards) ([PDF](https://eprints.whiterose.ac.uk/id/eprint/220529/7/Improved%20attitude%20stabilisation%20system%20augmented%20sounding%20rocket%20design%2C%20integration%2C%20Verification%20%26%20launch.pdf)).

Canard-induced roll and roll reversal:
- DeSpirito et al., CFD of canard–tail interaction and induced roll, ARL (DTIC [ADA422334](https://apps.dtic.mil/sti/pdfs/ADA422334.pdf)).
- NASA canard roll-control studies ([NTRS 19780024124](https://ntrs.nasa.gov/archive/nasa/casi.ntrs.nasa.gov/19780024124.pdf), [19830019688](https://ntrs.nasa.gov/api/citations/19830019688/downloads/19830019688.pdf)).

Roll–pitch resonance and lock-in:
- NASA sounding-rocket roll-resonance reports, 1965–1968 ([19650021461](https://ntrs.nasa.gov/api/citations/19650021461/downloads/19650021461.pdf), [19660023265](https://ntrs.nasa.gov/api/citations/19660023265/downloads/19660023265.pdf), [19680016252](https://ntrs.nasa.gov/api/citations/19680016252/downloads/19680016252.pdf)).
- Georgia Tech, Darcy II roll–yaw resonance thesis ([record](https://repository.gatech.edu/entities/publication/e1ae462d-03a6-4b91-9059-944b9948a093)).

Control laws:
- Acquatella, *Incremental Nonlinear Control for Aerospace Systems*, PhD thesis 2020 ([PDF](https://elib.dlr.de/140476/1/2020_11_30_Thesis_Paul_Acquatella.pdf)).
- Launcher attitude control with incremental nonlinear control, feasibility study, arXiv [2307.00372](https://arxiv.org/pdf/2307.00372v1.pdf).
- INDI for launch vehicles, *Aerospace* 12(4):296, 2025 ([DOAJ](https://doaj.org/article/cb56d99aed3b4b818abcbe28c0fa72f9)).
- Inner–outer TVC sounding-rocket control, arXiv [2501.05285](https://arxiv.org/pdf/2501.05285v2).
- IST, gain-scheduled sounding-rocket control (Santos, extended abstract) ([PDF](https://fenix.tecnico.ulisboa.pt/downloadFile/1970719973969932/ExtendedAbstract_Pedro_Santos_89704.pdf)).
- ARL, automated gain scheduling for a three-loop autopilot (DTIC [AD1181622](https://apps.dtic.mil/sti/trecms/pdf/AD1181622.pdf)).

Textbooks (standard references, not re-read for this study): Blakelock, *Automatic Control of Aircraft and Missiles*; Siouris, *Missile Guidance and Control Systems*; Zipfel, *Modeling and Simulation of Aerospace Vehicle Dynamics*; Fleeman, *Tactical Missile Design*.
