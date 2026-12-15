# Guided parafoil recovery: rules, reach and landing accuracy

Written 2026-12-15 as a study only. Nothing is built: the repository, the model and the settings are unchanged. This page sets out the evidence and the options; the decisions at the end are yours. Ledger item: CTL-16 (decision 42). Related ledger items: ENV-12 and ENV-17 (descent and touchdown), ENV-18 (real wind days), ENV-22 (opening loads), PA-09 (landing ellipses), CTL-15 (attitude-control study, same rule documents).

## 1. Summary

> **Kept as an open EuRoC option, 2026-12-15 (your decision 42, ledger CTL-16).** Nothing is built. Items 2–4 of section 8 (concept, guidance, model fidelity) stay open until a EuRoC entry is planned. Section 7 lists the data needed first.

- **IREC forbids it.** The 2026 and 2027 IREC guides forbid guiding any portion of the rocket or payload during recovery (§6.1.7, D&T-6.1.7), and forbid gliders in deployable payloads (D&T-9.1.3). Unguided parafoils are allowed but bring no landing benefit. The IREC preset therefore cannot fly a guided parafoil.
- **EuRoC allows it.** The 2025 System Requirements Document lists "guided recovery systems, precision landing or guided deployable loads" as permitted control functions (RQT-0650). The main event must stay at or below 450 m AGL with a descent rate under 9 m/s (RQT-0370, 0380). Landing zones come from the Logistics & Launch Operations Guide.
- **From 450 m a parafoil cannot bring the vehicle back to the pad on most days.** On 60 real-wind hours of the 2024 Cup week, the round main lands a median 1.6 km from the pad (P90 2.2 km). At 450 m the vehicle is already 1.3 km out (median), and a parafoil with a glide ratio of 3 reaches about 1.2 km in still air, less against the wind. The pad is reachable in 8–9 of 60 hours, depending on the canopy draw. A EuRoC-legal faster drogue (46 m/s) raises that only to 20 of 60.
- **Where the target is within reach, the landing is good to tens of metres.** With more than 100 m of reach to spare, the scratch T-approach-style guidance lands a median 25–44 m from the target (P90 about 105 m). Plain homing does about 1.5 times worse (median 63 m from 1500 m). That matches the roughly 50 m reported for flight-tested systems. Where the pad is out of reach, the parafoil still lands about 0.75 km closer than the round main from 450 m.
- **The real choices are where to put the target and how high to open the canopy.** A landing zone placed at the day's predicted landing point is reachable from 450 m in 51 of 60 hours. On those hours the round main lands a median 390 m from it (P90 859 m). Returning to the pad needs an opening at 1500 m or higher (45 of 60 hours; 55 from 3000 m). The dual-deployment rule allows that only for a deployable payload (§9.2, case-by-case approval).
- **Recommendation given: record and stop here.** The presets fly IREC, where this is banned. Revisit if a EuRoC entry is planned, with a designated zone as the target (section 8). You chose to keep it open as a EuRoC option.

## 2. What the rules allow

| Requirement | IREC DTEG 2026 V1.1 / 2027 rev. P1 | EuRoC SRD issue 1.0 (7 Mar 2025) |
|---|---|---|
| Guided recovery | §6.1.7 / D&T-6.1.7: no portion of the rocket or payload can be "guided" during recovery, including by GPS or other external sensor input | RQT-0650: allowed ("guided recovery systems, precision landing or guided deployable loads"); described in the Technical Report |
| Active control in general | §7.1.2: never guided towards a designated spatial target or GPS location | RQT-0650: also pitch/roll stability augmentation and braking |
| Parafoils | §6.1 title "Dual-event parachute and parafoil recovery": parafoils allowed, unguided | §5.2 same title: allowed |
| Initial event | Drogue (or reefed main) at or near apogee; 20–40 m/s at main deployment (D&T-6.3.3, 2027) | RQT-0350/0360: at or near apogee, 23–46 m/s |
| Main event | D&T-6.1.1: at or below 457 m (1500 ft) AGL | RQT-0370/0380: at or below 450 m AGL, under 9 m/s |
| Payloads | D&T-9.1.3: no gliders, drones, balloons or other UAS | §9.2: deployable payloads may use a single 8–9 m/s system from apogee, case-by-case; RQT-0920 own recovery system |
| Landing zones | — | §7 preamble: designated landing zones, corridors and loitering zones in the Logistics & Launch Operations Guide |

Consequences:

- **No guided recovery at IREC, for the vehicle or a payload.** This study only applies to EuRoC or another competition that allows it. I could not check the Latin American Space Challenge rules: its rules documents did not come up in the search.
- **At EuRoC the parafoil is the main and opens at 450 m at the latest.** A parafoil as the initial event is impractical: it would have to descend at 23–46 m/s.
- **The IREC preset's drogue is outside the EuRoC range.** It descends at 19.6 m/s (20.8 m/s at 1000 m AGL on the real-wind days); EuRoC needs 23–46 m/s. A EuRoC entry needs a smaller drogue whatever the main is.
- **Swivels change the heading reference.** Both rule sets ask for swivel links in the rigging "as the specific design demands" (IREC §6.6 / D&T-6.6, EuRoC RQT-0400). The rocket body, and its IMU, can then turn freely under the canopy. The ENV-17 study found the body keeps spinning at 43–66 °/s under the round canopies. Guidance needs the *canopy* heading, so a heading sensor would have to sit above the swivel, in the steering unit, or heading would have to come from GNSS course and the wind estimate.

## 3. What the vehicle does today on real wind days

Setup:
- 60 whole flights of `NavigationRocketPlant` at `1178aa8`, in a detached worktree (another editor had uncommitted changes in the main checkout).
- IREC defaults, one Monte Carlo draw per flight (seeds 20261215 + k).
- Each flight uses one hour, 08:00–17:00 MDT, of the six Spaceport America snapshots of the 2024 Cup week (ENV-18).
- The plant wind is the snapshot forecast plus the Monte Carlo offset and shear plus the light Dryden field. 0 of 60 flights failed.

| Quantity | Median | P10 – P90 | Max |
|---|---|---|---|
| Apogee AGL [m] | 3636 | 3417 – 3887 (range) | — |
| Apogee horizontal distance from the pad [m] | 499 | — | P90 785 |
| Distance from the pad at 450 m AGL (drogue) [m] | 1319 | P90 1858 | 2168 |
| Round-main landing distance from the pad [m] | 1611 | 1029 – 2209 | 2469 |
| Mean wind at the ground [m/s] | 5.6 | P90 9.8 | 13.1 |
| Largest mean wind below 450 m [m/s] | 6.8 | P90 11.5 | 14.6 |

The mean landing point is 1424 m north and 222 m east of the pad (standard deviations 452 m and 677 m). On the six days the median landing distance ranges from 943 to 1863 m. These real days scatter landings much further than the calm-air PA-09 campaign (σ 363 × 226 m around a point 682 m north), because the drogue descent lasts about 160 s in winds of several metres per second.

## 4. What a parafoil changes

**Sizing (assumed, not a selected canopy).** Mass under the canopy 25.2 kg: the preset's 24.16 kg (airframe and motor hardware) plus about 1 kg net for a parafoil, steering unit and cutter in place of the round main. A 6 m² canopy (4.2 kg/m²) with lift-to-drag 3.0 at the site density (1.04 kg/m³) flies at 11.5 m/s: 10.9 m/s horizontal, 3.6 m/s sink. That meets the EuRoC 9 m/s limit with margin, against the round main's 7.55 m/s.

| Canopy | Area [m²] | Airspeed [m/s] | Horizontal [m/s] | Sink [m/s] |
|---|---|---|---|---|
| small | 4.5 | 13.2 | 12.6 | 4.2 |
| nominal | 6.0 | 11.5 | 10.9 | 3.6 |
| large | 9.0 | 9.4 | 8.9 | 3.0 |

**Reach.** With a constant glide ratio the reachable ground is a disk: its radius is the glide ratio times the height, and its centre drifts with the wind integrated over the descent (Jann 2006, the "reachability cone"). From 450 m, after about 45 m lost while the canopy opens and settles, the radius is about 1.2 km in still air for any canopy with L/D 3. Wind moves the disk downwind by the descent time times the wind: about 110 s × 5.6 m/s ≈ 0.6 km on a median day. A faster canopy (higher wing loading) shortens the descent time, so it is pushed back less by the wind. It reaches the same distance in calm air, further on windy days.

**Touchdown.** The round main lands at 7.55 m/s vertical plus the full wind horizontally. A parafoil landing into the wind touches down at 3.6 m/s vertical and about (10.9 − wind) m/s horizontal, before any flare.

## 5. Guidance, navigation and wind estimation in the literature

- **Phases.** Published systems split the descent into homing, energy management and final approach. Homing flies towards the target area. Energy management loses surplus height in a loiter: S-patterns or circles. The final approach is a short leg into the wind, then a flare. Jann (2006) describes DLR's "T-Approach" for ALEX, a 104 kg system: waypoints along a T-shaped pattern, planned in a wind-fixed frame shifted by the predicted wind drift, updated every second. Hernández Palacios et al. (2026, Sener/ESA HALER) use the same phases, with a spiral loiter and an optimisation-based final approach.
- **Accuracy.** ALEX:
  - Simulation: within about ±50 m with perfectly known wind.
  - Monte Carlo: about 50 m with sensor, wind and parameter errors.
  - Flight tests: seven autonomous landings, one about 30 m from the target.

  HALER, a 6 t parafoil onto a stationary platform in winds up to 10 m/s, simulation only: 1σ along-wind 46 m, cross-wind 15 m.
- **What dominates the error.** Jann's simulations: wind misprediction matters more than parameter or sensor errors, but position, height and especially heading must be right. HALER: along-wind errors dominate, because errors in glide angle and wind accumulate into errors in time-to-land.
- **Wind estimation.** The classical onboard method subtracts the assumed airspeed vector (heading from a compass with a gyro complementary filter, constant airspeed) from the GNSS ground velocity. A wrong airspeed parameter biases the drift prediction (Jann 2006).
- **Along-wind control.** Ward and Costello add glide-slope control by changing the canopy incidence angle together with brake deflection. In simulation and flight tests this roughly halved the landing error, more in strong winds (2013, abstract).
- **Steering model.** Slegers and Costello (2003) show that brake deflection can steer in two modes ("roll" and "skid" steering) that turn in opposite directions. A 4-DOF turn-rate model like the one below does not capture this; a 6- or 9-DOF model does.
- **Deployment is the main practical risk.** Three of ALEX's last twelve drops had malfunctions in the deployment phase. A student team, Aerospace Team Graz, built a guided-parafoil nosecone demonstrator for its EuRoC 2025 rocket (Reinisch 2025). Only the thesis's first pages were readable to me.

## 6. Scratch study: parafoil descents on the real-wind flights

### 6.1 Method

- **Start states.** The plant's drogue state on each of the 60 flights of section 3, taken where it passes 450 m (the EuRoC limit), 800, 1500 and 3000 m AGL. The target is the pad.
- **Parafoil model (scratch, not in the repository).**
  - 4-DOF kinematic: position, height and heading. Airspeed and sink come from CL, CD, mass and density.
  - Banked turns raise the speed by 1/√cos φ and the sink by 1/cos^1.5 φ.
  - Yaw rate follows the asymmetric brake deflection through a gain, a dead zone and a 1 s lag; the servo is slew-limited.
  - Opening transient: a 1.5 s approach from the drogue state, with steering from 6 s (about 45 m of height).
  - Wind: the plant's own field for that flight, Dryden included, frozen along height.
- **Dispersions (1σ), per flight.**
  - Canopy: airspeed 5 %, L/D 8 %, turn-rate gain 20 %, turn time constant 30 %, dead zone 0.05–0.20.
  - Navigation: GNSS horizontal bias 1.5 m per axis, height bias 3 m, heading bias 3°, plus noise.
  - Random heading at opening.
- **Guidance.** Guidance runs at 2 Hz and control at 20 Hz. Neither was tuned beyond the bugs found while building them. Variants:
  - *Homing:* crab towards the target; circle over it.
  - *T-approach style* (Jann 2006; HALER):
    - Plan in the air frame towards a virtual target, the target shifted by the predicted wind drift.
    - Path: a Dubins turn–straight–turn to a final-turn point, then an upwind final from 40–120 m.
    - Loiter while there is surplus height, above 100 m.
    - Crab homing below 50 m; no steering below 8 m.
  - *Wind estimate*, either:
    - *current:* GNSS ground velocity minus the assumed airspeed vector, 8 s filter, held constant below;
    - *forecast:* the snapshot profile plus the bias measured in flight.
- **Reach bound.** A straight glide with each flight's true canopy and true mean wind. Sink depends on density; 45 m are lost while opening. A run is "reachable" when the pad lies inside the disk.
- **Checks.**
  - The Dubins closed forms reproduce the end pose of 5000 random paths to 1e-12 m.
  - With constant wind and no errors, the T-approach lands 1–10 m from the target in 0, 4 and 8 m/s.

### 6.2 Reach

Pad reachable (of 60 hours), by opening height and canopy (section 4):

| Opening height AGL | Distance from the pad at opening, median [m] | Dispersed nominal canopy | small 4.5 m² | nominal 6 m² | large 9 m² |
|---|---|---|---|---|---|
| 450 m (EuRoC limit) | 1319 | 9 | 8 | 8 | 7 |
| 800 m | 1253 | 22 | 25 | 21 | 18 |
| 1500 m | 971 | 45 | 50 | 43 | 32 |
| 3000 m | 630 | 55 | 59 | 54 | 46 |

From 450 m with a faster, EuRoC-legal drogue (drift under the drogue scaled by the descent rate): 9 of 60 at 23 m/s, 14 at 30 m/s, 20 at 46 m/s.

Higher wing loading helps once the opening is high. In calm air every canopy with L/D 3 reaches the same distance; in wind the faster one loses less to drift. The small canopy also lands at 4.2 m/s sink and 12.6 m/s airspeed, so the flare and touchdown loads grow.

### 6.3 Landing accuracy

Miss distance from the pad, by case (60 flights each):

| Guidance, wind | Opening [m] | Reachable runs | Miss when reachable: median / P90 / max [m] | Miss when out of reach, median [m] | Reach bound then, median [m] | Closer than the round main, median [m] |
|---|---|---|---|---|---|---|
| homing, current | 450 | 9 | 74 / 104 / 104 | 1001 | 820 | 746 |
| T-approach, current | 450 | 9 | 56 / 185 / 222 | 971 | 820 | 771 |
| T-approach, forecast | 450 | 9 | 66 / 232 / 249 | 971 | 820 | 755 |
| homing, current | 800 | 22 | 81 / 146 / 552 | 708 | 505 | 1043 |
| T-approach, current | 800 | 22 | 52 / 166 / 517 | 685 | 505 | 1062 |
| T-approach, forecast | 800 | 22 | 46 / 138 / 516 | 685 | 505 | 1078 |
| homing, current | 1500 | 45 | 68 / 116 / 480 | 831 | 648 | 1374 |
| T-approach, current | 1500 | 45 | 36 / 150 / 398 | 823 | 648 | 1411 |
| T-approach, forecast | 1500 | 45 | 44 / 117 / 395 | 808 | 648 | 1412 |
| homing, current | 3000 | 55 | 43 / 109 / 418 | 1708 | 348 | 1465 |
| T-approach, current | 3000 | 55 | 38 / 111 / 196 | 514 | 348 | 1511 |
| T-approach, forecast | 3000 | 55 | 25 / 103 / 218 | 464 | 348 | 1495 |

The "reach bound" column is how far outside the straight-glide disk the pad lies. The round main lands a median 1611 m from the pad.

With more than 100 m of reach to spare:

| Case | Runs | Median / P90 / max [m] | ≤ 50 m | ≤ 100 m |
|---|---|---|---|---|
| T-approach, forecast, 800 m | 20 | 41 / 105 / 145 | 13 | 18 |
| T-approach, forecast, 1500 m | 41 | 44 / 103 / 313 | 23 | 37 |
| T-approach, current, 1500 m | 41 | 36 / 125 / 315 | 24 | 35 |
| homing, current, 1500 m | 41 | 63 / 105 / 339 | 16 | 36 |
| T-approach, forecast, 3000 m | 55 | 25 / 103 / 218 | 38 | 48 |

What the numbers say:

1. **Reach, not guidance, decides the result from 450 m.** 51 of 60 hours are out of reach. In those hours the guidance spends most of its reach (median miss 971 m against a bound of 820 m) and saves about 0.75 km of walking compared with the round main.
2. **With margin, the T-approach beats homing by about 1.5×.** Homing circles over the target and lands wherever the last circle ends. From 1500 and 3000 m the T-approach also lands into the wind: the median heading is 10–19° off the wind against 21–48° for homing, and the median touchdown ground speed is 6.2–6.8 m/s against 8.2–8.4 m/s. From 450 and 800 m the two are similar (14–19° and 6.3–6.5 m/s for homing).
3. **The forecast profile helps only from high openings.** At 3000 m the median falls from 38 to 25 m. Below 1500 m the measured current wind is as good: the low-level wind is what matters, and the bias is measured there.
4. **The tails come partly from thin margins and partly from the scratch guidance.**
   - Several of the largest misses are on flights with margins of only 11–52 m, which a manoeuvring canopy cannot use.
   - The others (155–418 m with margins of 0.3–6 km) I did not diagnose. One of them landed downwind: flight 42 from 1500 m, 158° off the wind.

   A tuned planner, a final-approach heading taken from the measured low-level wind, and glide-slope control (Ward and Costello) are the known remedies.
5. **Turbulence sets the floor.** On the flight I checked, the light Dryden field adds about 1 m/s rms to the mean wind in the lowest 150 m. No forecast can know that, and over a 30 s final it leaves tens of metres along the wind, as in HALER.

### 6.4 A designated zone instead of the pad

As a stand-in for a pre-launch prediction, I took the median of the other nine round-main landings of the same day (leave one out). It knows the day's weather, as a good forecast would, but not that flight's draw.
- The round main lands a median 390 m from that point (P90 859 m, max 1107 m).
- A parafoil opened at 450 m can reach it in 51 of 60 hours (median margin 657 m).

Where reachable, section 6.3 suggests a landing within about 50 m (median) of the zone. This is the realistic use at EuRoC.

### 6.5 Limits of this study

- The parafoil model is 4-DOF and kinematic. It has no pendulum motion, no apparent mass, no roll/skid steering reversal, no flare, flat ground, and the canopy always opens.
- The canopy is assumed. Its L/D, turn gain and dead zone need data.
- Wind is horizontally homogeneous, with turbulence frozen along height (section 7).
- The winds are Spaceport America's, not EuRoC's. The vehicle keeps the IREC drogue except in the drogue-speed estimate.
- Navigation errors are statistical, not the MEKF under a canopy (the swivel issue in section 2).
- The guidance laws are untuned scratch versions. One flight per hour, so the 60 runs mix weather and draw variability.

Scratch files (temporary scratchpad `C:\Users\wujia\AppData\Local\Temp\claude\s\525799441203\scratchpad\parafoil`):
- `job_descent.m` (`descent.log`, folder `out`): the 60 flights, from a detached worktree at `1178aa8`, `matlab -batch`.
- `pf_sim.m`, `pf_dubins.m` (`pf_dubins_test.m`), `pf_params.m`, `pf_draw.m`, `pf_guid.m`, `pf_windtables.m`: the parafoil model and guidance.
- `job_pf.m` (`pf.log`, `pf_results.mat`): the 720 descents.
- `pf_reach.m` (`reach2.mat`) and `pf_analyze.m` (`pf_table.mat`): the tables.

## 7. What the model would need, if built

- **Plant.** A parafoil option in `rocketPlantLoads`: lift and drag of the canopy, turn rate driven by asymmetric brake deflection, and a canopy heading separate from the body. Options: (a) the 4-DOF kinematic model of this study, (b) a 6-DOF rigid parafoil–payload (Slegers and Costello 2003), (c) a 9-DOF model with a relative yaw joint, which matches the swivel. Plus the opening transient, and a drogue cut-away at parafoil deployment.
- **Actuator.** Two brake-line servos or winches with travel, slew rate and dead band. ACT-01…16 already model the airbrake servo; ACT-06 adds dead time and slew.
- **Flight code.** Steps:
  - Wind estimator.
  - Sink-rate estimator.
  - Guidance phases: homing, energy management, final approach, flare.
  - Heading controller.
  - Mode logic: enable after the canopy has settled; neutral on faults.
  - As a C++ export like the airbrake's mode 5.
- **Navigation.** Under a swivel, the canopy heading is not the body heading. Either a second IMU and magnetometer in the steering unit (SEN-31) or heading from GNSS course plus the wind estimate. Height AGL comes from the barometer (NAV-33 scale s) and GNSS.
- **Environment.** The Dryden field is frozen along height (ENV-13). A gliding canopy crosses it horizontally, so the gusts it meets are correlated in a way the plant does not represent. Low-level wind shear from the snapshots matters most for the final approach.
- **Data.** Canopy area, glide ratio, turn-rate gain and line travel from the canopy chosen; drop tests to identify them (Jann's nonlinear control efficiency); the EuRoC site's wind climatology (the snapshots are Spaceport America).

## 8. Decisions for you

You asked not to implement anything yet; these are the choices for when, or whether, to continue.

1. **What to do with the study.**
   - (a) Record it in the ledger as a closed study with no build, as for CTL-15 (proposed CTL-16, decision 42) [recommended: the presets fly IREC, where guided recovery is banned].
   - (b) Record it as an open EuRoC option, with the data still needed: canopy, EuRoC landing zones, Ponte de Sor winds.
   - (c) Leave it as this document only, with no ledger entry.
   - **Your decision (2026-12-15): (b), keep it as a EuRoC option** (ledger CTL-16, decision 42).
2. **Concept, if a EuRoC entry is planned.**
   - (a) The vehicle's main is a parafoil opened at ≤ 450 m, steering to a designated zone near the predicted landing point [recommended: 51 of 60 hours reachable, legal as it stands].
   - (b) A guided deployable payload from near apogee, steering back to the pad (55 of 60 hours from 3000 m). It needs EuRoC case-by-case approval, and its 3–4 m/s sink is below the 8–9 m/s that §9.2 describes.
   - (c) Vehicle back to the pad from ≤ 450 m: not viable (9 of 60).
3. **Guidance, if built.**
   - (a) T-approach style with energy management and an upwind final [recommended].
   - (b) Homing only: simpler, about 1.5× larger miss.
   - Either way, glide-slope control could come later.
4. **Model fidelity, if built.**
   - (a) The 4-DOF kinematic model first, as a plant option off by default [recommended for guidance work].
   - (b) A 9-DOF parafoil–payload model with a swivel, for loads and heading-sensor questions.

## 9. References

- ESRA, *International Rocket Engineering Competition Design, Test & Evaluation Guide*, Revision 2026 V1.1, effective 23 Feb 2026, §6.1.7, §7.1.2 ([PDF](https://static1.squarespace.com/static/687d3841f7d71450d1ba824d/t/69a0d10868129127b9febed4/1772146953831/2026+IREC+DTEG+V1.1+-+REDLINES.pdf)).
- ESRA, *2027 IREC Design, Test and Evaluation Guide*, revision P1, effective 15 Oct 2026, D&T-6.1.1, 6.1.7, 6.3.3, 7.1.2, 9.1.3 ([PDF](https://static1.squarespace.com/static/687d3841f7d71450d1ba824d/t/6ad64a9f7bca727e90f32d2a/1792428703896/2027%2BIREC%2BDTEG%2BREV%2BP1.pdf)).
- Portuguese Space Agency, *EuRoC System Requirements Document*, PTS_EDU_EuRoC_ST_001928, issue 1.0, 7 Mar 2025, RQT-0340…0380, RQT-0650, §9.2, RQT-0920 ([PDF](https://euroc.pt/wp-content/uploads/2025/03/PTS_EDU_EuRoC_ST_001928_SRD_v01-1.pdf)). It replaces the DTEG v05 (25 Mar 2024, [PDF](https://euroc.pt/wp-content/uploads/2024/04/PTS_EDU_EuRoC_ST_000455_DTEG_v05.pdf)), whose §5.1 and §7.1 say the same.
- T. Jann, "Development and flight testing of an autonomous parafoil-load system demonstrator", 25th ICAS Congress, 2006 ([PDF](https://icas.org/ICAS_ARCHIVE/ICAS2006/PAPERS/504.PDF)).
- L. Hernández Palacios, J. Veenman et al., "Enabling reusability in space transportation using actively controlled parafoils for high-precision landings", CEAS EuroGNC 2026, CEAS-GNC-2026-003 ([PDF](https://eurognc.ceas.org/archive/EuroGNC2026/pdf/CEAS-GNC-2026-003.pdf)).
- N. Slegers, M. Costello, "Aspects of control for a parafoil and payload system", *Journal of Guidance, Control, and Dynamics* 26(6), 2003, pp. 898–905 ([PDF](https://www.camm.gatech.edu/images/7/73/Slegers_2003_AspectsControlPAPS.pdf)).
- M. Ward, M. Costello, "Adaptive glide slope control for parafoil and payload aircraft", *Journal of Guidance, Control, and Dynamics*, 2013; abstract only ([record](https://repository.gatech.edu/entities/publication/3eb1ed76-f3a4-4ae6-a0e0-86bef92895b4)).
- L. Reinisch, *Demonstrator for a Guided Recovery System*, bachelor thesis, Aerospace Team Graz, September 2025 ([PDF](https://astg.at/documents/20250930---Lukas-Reinisch---Demonstrator-for-a-Guided-Recovery-System.pdf)); first pages only.
- A. M. Shkel, V. J. Lumelsky, "Classification of the Dubins set", *Robotics and Autonomous Systems* 34(4), 2001, pp. 179–202 (cited for the six Dubins path types; the scratch planner's closed forms were checked numerically, not against the paper).
