# Thrust vector control (TVC): design basis

Written 2026-12-15 as the starting design for a TVC project. **Nothing is built.** This page fixes the model, the controller and the assumptions before any MATLAB/Simulink work. It compares the project choices and recommends one; the decisions in section 10 are yours.

Related ledger items:
- CTL-15: attitude control study, closed, and the TVC survey of 2026-12-15.
- ENV-15: thrust misalignment.
- ENV-21: roll–pitch resonance.
- ACT-05/06: actuator slew and servo dynamics, reused here.
- CTL-07: controller timing.
- NAV-07: attitude error.

Earlier study: `docs/theory/attitude-control-study.md`.

The equations and numbers were checked by an independent review on 2026-12-15. It led to four corrections, now applied:
- the sign of the attitude feedback;
- the whole-motor gimbal numbers, which now use the burning motor;
- the steady CM-shift term of a swung motor;
- how the 200 Hz loop reaches the plant.

It also checked and confirmed the gimbal kinematics, the moment transfer to the CM, the linear model and the margin tables.

## 1. Summary

- **Competition status.** TVC cannot fly at IREC or EuRoC. Those rules keep any control system neutral through boost, and a solid motor has thrust only in boost (CTL-15). Any TVC flight is a separate, non-competition project under the launch site's own rules.
- **What TVC can do on the IREC vehicle.** The numbers below come from one nominal flight in plain MATLAB.
  - *Authority.* Measured at the nozzle, one degree of deflection gives 59–90 N·m from rail exit (0.9 s) to 2 s, against 1–54 N·m for all-moving tail fins. Through about 2.2 s TVC is the stronger actuator.
  - *Where it ends.* The motor's thrust is regressive (it falls steadily) through the last 1.5 s of the burn, and maximum dynamic pressure comes at 3.26 s. To hold attitude against a 5 m/s crosswind takes 0.1–0.5° of gimbal up to 2 s, 2.1° at 3 s, 4.2° at max Q and 12.7° at 3.9 s.
  - *Useful window.* About 0.9 s to 2–2.5 s after ignition, roughly 1.3–1.6 s long. Over the whole burn the tilt changes only about 1° (5.0° at rail exit, 6.1° at burnout).
- **The vehicle limits what a full-scale TVC would buy.**
  - At burnout the airframe is aerodynamically very stiff: 2.8 calibres of static margin, weathercock frequency 3.2 Hz.
  - Drift at apogee grows by about 97 m per degree of burnout tilt along the rail heading (section 4.1).
  - In the nominal weather, the deliberate 5° rail tilt causes almost all of the 575 m. Launching at 90° removes it without any control.
  - A rail-direction hold during the burn could remove only the ~1° the tilt grows in boost (~100 m). The disturbance-driven part needs a Monte Carlo (Step 0).
- **Recommended project:**
  - simulation first, in this repository, with the IREC vehicle as the reference case (P1);
  - then a ground test bench (P3);
  - then a small dedicated TVC demonstrator (P4).
  - Not a full-scale TVC on the IREC motor (P2).
- **Recommended model.** Add a two-axis gimbal input to the existing 6-DOF variable-mass plant, with:
  - exact gimbal kinematics;
  - the gimballed mass's CM shift and inertial reaction ("tail-wags-dog");
  - an ACT-06-style servo integrated inside the plant step;
  - a 5 ms frame for TVC runs.

  Keep a linear pitch-plane model for design.
- **Recommended controller.** Baseline: a cascaded attitude-P / rate-PI law, inverted by the estimated control effectiveness T·l/I and run at 200 Hz. INDI follows as a second mode for robustness, and an LQI design serves as an offline cross-check.
  - The baseline tuning gives a 1.6–1.9 Hz crossover, ≥ 11.6 dB of gain margin over the useful window, and ≥ 50° of phase margin up to 1.5 s.
  - It stays stable for effectiveness errors from × 0.7 to × 1.5.

## 2. Purpose and constraints

Possible purposes (the choice changes the platform, section 3):

| Goal | What it needs | Notes |
|---|---|---|
| G1. Demonstrate TVC guidance and control (attitude hold during the burn) | any vehicle with a burn long enough to see closed-loop behaviour | technology demonstrator; the classic student project |
| G2. Cut the drift or dispersion of a non-competition flight | full-scale vehicle, burn long relative to the flight | weak on this vehicle: the burn is short and the coast dominates (section 4) |
| G3. Allow low-margin or finless vehicles, or longer-burn propulsion later | control authority at low speed, where fins are useless | the real long-term case for TVC; it needs hardware experience first (G1) |

Rules (from CTL-15 and the attitude-control study, section 2):
- IREC DTEG 2026 §7.4 and EuRoC DTEG v05 §5.4 keep active control neutral through boost.
- §7.1.2 bans guidance towards a target.

This design therefore assumes non-competition flights only (assumption A14). A TVC flight also needs a range that accepts an actively steered vehicle. Check the local rules before any flight plan.

## 3. Project choices

| | Project | What it is | For | Against | Verdict |
|---|---|---|---|---|---|
| **P1** | Simulation study on the IREC vehicle model | TVC as an option in `NavigationRocketPlant`, off by default | reuses the plant, Navigation and Monte Carlo; measures the benefit; builds the control law and the fast-loop infrastructure once | no hardware; the IREC vehicle is not a good TVC vehicle | **do first** |
| **P2** | Full-scale TVC on the IREC motor (non-competition flight) | gimbal the 10.6 kN·s motor, or add jet vanes | real flight data on the real vehicle | useful window only about 1.5 s; a 12 kg whole-motor gimbal needs a pivot near the motor's CG (half the arm) to avoid a right-half-plane zero, and 16–72 N·m of servo torque (section 5.3); ±5° does not fit inside the airframe (assumption A18); no competition use | **not recommended** |
| **P3** | Ground test bench | gimbal on a thrust stand (static fire), plus a swing rig (one- or two-axis pendulum with a propeller or EDF thrust source) | identifies the real servo (delay, slew, backlash, ACT-06), gimbal zero and misalignment, and the loop timing; hardware-in-the-loop | does not fly | **needed for any hardware path** |
| **P4** | Subscale TVC demonstrator | small solid motor, two-axis servo gimbal of ±5–8°, the same avionics and Navigation code | low speed during the whole burn, so TVC dominates throughout, like the published student examples (section 11) | new vehicle preset; separate flight approvals; motor not chosen yet | **recommended flight vehicle** |
| P5 | Longer-burn propulsion (hybrid or liquid) | TVC on a future engine | where TVC pays for itself (G3) | no such engine in this project | out of scope; the model is written to allow it |

## 4. The IREC vehicle during the burn

The numbers come from one nominal flight:
- Revision 0cdefd3, whose plant files are unchanged since e7df3f9 and still unchanged at 0b1ab35 (the GNC grouping).
- Run in plain MATLAB with `rocketPlantStep`, not the Simulink model.
- IREC preset and the preset's default weather (the `rocketpy-airbrakes` profile, light Dryden turbulence on).
- No Monte Carlo draws, so no thrust misalignment.
- Derivatives finite-differenced on `rocketPlantAerodynamics` about the instantaneous CM.
- Scratch scripts `tvcSizing.m` and `tvcLinear.m`, not in the repository.

Motor (IREC preset):
- peak thrust 4882 N;
- mean thrust 2667 N over 3.99 s;
- total impulse 10.6 kN·s.

Rail exit is at 0.9 s, at 25.6 m/s. Times below are from ignition.

| t [s] | thrust T [N] | mass [kg] | l, nozzle aft of CM [m] | Iyy [kg·m²] | T·l [N·m/°] | b = T·l/Iyy [rad/s² per rad] | q̄ [kPa] | V [m/s] | Mach | height [m AGL] | \|Mα\| [N·m/rad] | \|Mα\| / T·l | gimbal to hold against 5 m/s crosswind [°] | roll rate p [rad/s] |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0.9 (rail exit) | 3406 | 31.5 | 0.995 | 16.2 | 59.1 | 210 | 0.35 | 25.6 | 0.08 | 4 | 24 | 0.007 | 0.08 | 0.0 |
| 1.0 | 3795 | 31.2 | 0.999 | 16.1 | 66.2 | 236 | 0.68 | 35.7 | 0.11 | 7 | 47 | 0.012 | 0.10 | 0.2 |
| 1.5 | 4738 | 29.6 | 1.026 | 15.6 | 84.8 | 312 | 5.7 | 103 | 0.31 | 41 | 415 | 0.085 | 0.24 | 2.3 |
| 2.0 | 4876 | 27.7 | 1.059 | 15.0 | 90.1 | 344 | 17.3 | 181 | 0.54 | 112 | 1508 | 0.29 | 0.46 | 5.3 |
| 3.0 | 2225 | 24.8 | 1.120 | 14.0 | 43.5 | 178 | 47.2 | 303 | 0.91 | 362 | 5424 | 2.18 | 2.06 | 9.7 |
| 3.26 (max Q) | 1122 | 24.5 | 1.128 | 13.8 | 22.1 | 91 | 49.6 | 312 | 0.94 | 441 | 5802 | 4.59 | 4.22 | 10.1 |
| 3.6 | 579 | 24.3 | 1.133 | 13.8 | 11.4 | 48 | 48.6 | 310 | 0.93 | 547 | 5737 | 8.75 | 8.09 | 10.0 |
| 3.9 | 360 | 24.2 | 1.135 | 13.7 | 7.1 | 30 | 46.7 | 305 | 0.92 | 639 | 5538 | 13.5 | 12.7 | 9.9 |

How the columns were computed:
- The gimbal to hold is |Mα|·atan(5/V) / (T·l). It is the deflection that cancels the weathercock moment of a 5 m/s crosswind.
- The tilt is 5.0° at rail exit, 5.3° at 1.5 s, 5.9° at 3 s and 6.1° at 3.9 s.
- Damping:
  - aerodynamic Mq: −3 to −42 N·m·s/rad;
  - jet damping ṁ·l²: 0.4 to 4.2 N·m·s/rad, already in `rocketPlantMomentum`.

  Both are small next to the control terms.

> **Note on Mα.** The attitude-control study (section 3) lists Mα = −6816 N·m/rad at burnout. Here it is −5538 N·m/rad at 3.9 s.
>
> - **Why the new value is trusted.**
>   - It equals the plant's own CNα (10.75 /rad: nose 2.00, fins 9.59, boattail −0.84) × q̄ × S × 2.78 calibres of static margin × d.
>   - It does not change with step size or with how α is perturbed.
>   - The independent review confirmed it within 0.1 % at 2.0, 3.0, 3.26 and 3.9 s.
> - **The earlier table is off by different amounts at different times.** The plant code has not changed since that study.
>   - At 2.0 s, at the same q̄ of 17.3 kPa, it gives −2315 against −1508 here: 54 % high.
>   - At burnout it is about 23 % high.
>   - Its derived pitch frequencies are high too, and so is the damper constant c = 0.14 m³ of its section 10.
>   - Its conclusions do not depend on these values.
> - **Kept as measured there,** with a caveat under its section 3 table and in ledger CTL-15 (2026-12-16).

The fins' moment per degree below uses the fins' Mα/q̄ about the moving CM, computed with the plant's fin CNα and fin CP: 0.156 m³ at rail exit, 0.177 at 2 s, 0.205 at max Q. The attitude study's 0.194 m³ is the coast value about the dry CM.

What the table says:

1. **TVC owns low speed; fins own high dynamic pressure.** All-moving fins give 1.0 N·m per degree at rail exit, 16 N·m at 1.5 s, 54 N·m at 2 s and 168 N·m at 3 s. TVC gives 59, 85, 90 and 44 N·m at the same times. They cross at about 2.2 s.
2. **The motor's regressive tail-off and max Q coincide.** Thrust falls from 4.9 kN at 2 s to 1.1 kN at max Q, while q̄ rises to its peak. After about 3 s the gimbal needed to hold attitude exceeds 2°; after 3.6 s it exceeds 8°. The useful window ends where |Mα|/(T·l) passes about 0.5, between 2 and 3 s on this flight. Section 6.5 shows the same limit from the control-loop side.
3. **The vehicle hardly turns during the burn.** The tilt grows by about 1° between rail exit and burnout. A rail-direction hold during the burn can remove only that degree. Steering towards vertical (5°) would remove more, but it turns a range-safety choice (the 85° rail) into guidance. Section 4.1 bounds both.
4. **The cant spin is low while TVC is useful.** The 0.5° cant gives p ≤ 5.3 rad/s up to 2 s, rising to 10 rad/s by max Q. Section 6.4 covers the cross-axis coupling.

### 4.1 First-order value of a tilt change during the burn

Setup:
- The same plant, preset and weather as section 4, flown to apogee at three launch elevations.
- Scratch script `tvcTiltProxy.m`.
- This is a proxy for a TVC that changes the burnout tilt. It is not a TVC simulation.

| Launch elevation | Burnout tilt, total [°] | Burnout tilt North / East [°] | Apogee [m AGL] | Horizontal distance at apogee [m] (North / East) |
|---|---|---|---|---|
| 85° (preset) | 6.03 | 6.00 / 0.63 | 3494 | 575 (574 / 29) |
| 87.5° | 3.10 | 3.03 / 0.62 | 3518 | 289 (287 / 29) |
| 90° | 0.62 | 0.07 / 0.62 | 3526 | 29 (−2 / 29) |

The rail points North.

What this says:

1. **North drift is linear in the North tilt at burnout:** 97 m per degree (96.6 and 97.6 m/° between the pairs of runs).
2. **The rail tilt causes almost all of it.** The 5° rail tilt accounts for about 576 m of North drift, which is the gravity turn that follows it.
3. **The 29 m East is a separate, crosswise part.** It comes from a 0.6° East tilt picked up during the burn, the same in all three runs. It adds less than 1 m to the 575 m total.
4. **This matches the attitude study.** Most of its ideal coast vertical hold's gain (598 → 107 m mean) was undoing the rail tilt.
5. **R1 (rail-direction hold during the burn) can remove at most what the tilt grows in boost.** That is about 1° North and 0.6° East: roughly 100 m North and 29 m East in this weather.
6. **R2 (vertical) removes about 575 m, but launching at 90° gives the same result.** That drift comes from the chosen rail elevation, not from a disturbance.
7. **TVC earns its keep only against disturbances:** wind, tip-off and misalignment. Their size needs the Monte Carlo (Step 0, section 8). For scale, the attitude study's 60-run baseline had a 180 m standard deviation in the distance at apogee.

## 5. Plant model (what to implement)

### 5.1 Frames and existing dynamics

The plant's conventions are kept:
- Body +Z points to the nose.
- The fixed body origin O is the combined dry CM.
- The navigation frame is NED.
- The attitude quaternion is scalar-last, body to NED (`rocketPlantRotation`).
- Translation and rotation come from the coupled variable-mass equations about O in `rocketPlantMomentum`: the moving CM, parallel-axis inertia, and exhaust (jet-damping) flux through `Rocket.NozzleGyration`.

TVC enters only through the thrust force and moment in `rocketPlantLoads`, which today are

```
fThrust = T·d0,   d0 = Rocket.ThrustDirection / |Rocket.ThrustDirection|   (includes the ENV-15 misalignment draw)
momentB = cross(Rocket.ThrustOffset, fThrust) + aero + recovery
```

### 5.2 Gimbal kinematics

Two-axis cardan gimbal. The outer axis is body X (angle δ1). The inner axis is the gimbal-ring Y axis (angle δ2). The gimballed thrust direction is

```
d = Rx(δ1)·Ry(δ2)·d0
for d0 = e_z:  d = [ sin δ2 ;  −sin δ1·cos δ2 ;  cos δ1·cos δ2 ]
```

- **Force on the body:** `F = T·d`.
- **Moment:** the thrust line passes through the gimbal pivot `r_p = Rocket.ThrustOffset + [0; 0; Δz_p]`, so `M_O = r_p × T·d`. Using `ThrustOffset` keeps any lateral thrust offset. The plant then moves the moment to the CM.
- **Moment about the CM**, with the pivot a distance `l_p = z_cm − z_p > 0` aft of the CM:

```
M_cm = [ −T·l_p·sin δ1·cos δ2 ;  −T·l_p·sin δ2 ;  0 ]        ≈  −T·l_p·[δ1; δ2; 0] for small angles
```

- **Inverse used by the controller** (allocation): `δ2 = asin(−M_y,c / (T̂·l̂_p))` and `δ1 = asin(−M_x,c / (T̂·l̂_p·cos δ2))`, each limited to ±δ_max. A circular limit is also possible.
- **Axial thrust loss** is `1 − cos δ`: 0.4 % at 5°, kept in the plant, ignored in the controller.
- **Pivot station** `z_p`:
  - for a nozzle-only gimbal, the nozzle throat (≈ `Rocket.ThrustOffset`);
  - for a whole-motor gimbal, wherever the ring is. This choice sets `l_p` (section 5.3).
- **Exhaust flux terms** in `rocketPlantMomentum` keep the nozzle station. A gimbal of a few degrees changes the jet-damping tensor negligibly (assumption A6).
- **Bit-identity (your options-as-settings rule).**
  - `Rocket.Tvc.Enabled = 0` keeps today's code path, `cross(Rocket.ThrustOffset, fThrust)`, untouched.
  - With the option on and `δ ≡ 0`, the result equals today's only if the pivot is at `ThrustOffset` (`Δz_p = 0`). With a whole-motor pivot 0.532 m forward and the 0.1° Monte Carlo misalignment, the moment differs by about 3 N·m even at zero deflection.

### 5.3 Gimballed-mass reaction ("tail-wags-dog") and CM shift

Swinging the gimballed mass (nozzle, or the whole motor) reacts on the airframe. For a gimballed mass `m_n`:
- its CG sits `l_n` aft of the pivot (negative if forward);
- its inertia about its own CG is `J_n`;
- the actuator torque is a pure couple between airframe and gimbal.

Then, per axis:

```
M_cm = −( T·l_p + m_n·l_n·a_x + c·s² )·δ ,     c = m_n·l_n·l_p + J_n + m_n·l_n²
```

**The steady term `m_n·l_n·a_x`.** Here `a_x` is the axial specific force (the accelerometer's axial reading). Swinging the mass moves the composite CM sideways by `m_n·l_n·δ / m`, and the thrust minus drag then acts about the shifted CM.
- For a whole-motor gimbal pivoted at the nozzle end, it lowers the effectiveness by 19 % at rail exit.
- It is also a steady hinge load the servo must hold: 11–14 N·m per degree up to 2 s for the full motor.
- It vanishes for a pivot at the motor's CG.
- The plant (A5) models the lateral CM shift only through this term.

**The dynamic term `c·s²`:**

The response has two cases:
- **c > 0.** Imaginary zeros at ω_TWD = √(T·l_p / c). This is the classic tail-wags-dog notch: the moment vanishes there and reverses sign above it.
- **c < 0.** The pivot is aft and the motor CG well forward. The zeros are a real pair, one in the right half plane, so the response first goes the wrong way.
- **Nozzle-only gimbal.** `m_n` and `J_n` are small, the zero lies far above the loop bandwidth, and the term can be dropped.
- **Whole-motor gimbal.** Both terms must be modelled. Implement them in the plant as extra moments: `−m_n·l_n·a_x·δ`, and `−c·δ̈` with `δ̈` from the servo states integrated inside the plant step (section 5.5).

Full-scale numbers, under assumption **A18**:
- the gimballed mass is the motor: a 4 kg case plus the propellant left (12.1 kg at ignition, 11.4 kg at rail exit, 7.5 kg at 2 s, 4.3 kg at max Q);
- 1.0 m long, so `J_n = m_n·L²/12`;
- motor CG 0.532 m forward of the nozzle.

Closed-loop results use the section 6.5 gains, with the controller given the true effectiveness.

| Pivot | T·l_p + m_n·l_n·a_x at rail exit / 2 s / max Q [N·m/rad] | c [kg·m²] | Zeros: rail exit → 2 s → max Q → 3.9 s | Closed loop |
|---|---|---|---|---|
| nozzle end | 2736 / 4477 / 1227 (steady term −19 %, −13 %, −3 %) | −1.85 → −0.96 | real pair, one in the right half plane: 6.1 → 8.7 → 5.5 → 3.3 Hz | gain margin 6.5 dB at rail exit, 3.0 dB at max Q; **unstable from 3.6 s** |
| motor CG | 1576 / 2568 / 668 (T·l halved, no steady term) | +0.95 → +0.34 | notch: 6.5 → 10.2 → 6.8 → 4.1 Hz | stable at every point, gain margin ≥ 7.6 dB |
| forward closure | arm ≈ 0.05–0.18 m | — | — | useless arm |

Servo torque for a ±1°, 5 Hz motion, `(J_n + m_n·l_n²)·ω²·δ`:
- *Pivot at the motor CG:* 16 N·m at rail exit, falling to 6 N·m at max Q.
- *Pivot at the nozzle end:* 72 N·m, plus the steady hinge load of 11–14 N·m per degree.
- *Either pivot:* add `T·e` for a thrust-line offset `e` from the pivot (3 N·m per mm at 3 kN).

That is linear-actuator territory, not hobby servos. The whole-motor gimbal works only with a pivot near the motor's CG, which halves the arm. Even then, ±5° does not fit inside the airframe (A18).

These are the reasons against P2.

### 5.4 Actuator (truth side)

One channel per axis, in the order the command meets them. This reuses the ACT-05/06 structure of the airbrake servo:
1. Command quantisation (PWM or servo resolution).
2. Transport delay τ_d, a whole number of controller samples.
3. Slew-rate limit.
4. First-order response τ_s, or optionally second-order (ω_a, ζ_a).
5. Backlash (linkage play).
6. Position limit ±δ_max.
7. Torque check: needed torque `J_pivot·δ̈ + m_n·l_n·a_x·δ + T·e` against stall torque. Log it at first; saturate later.

Truth-only uncertainties for Monte Carlo:
- gimbal zero offset per axis (adds to the ENV-15 misalignment);
- servo gain;
- delay;
- backlash.

Design values until bench data exist (**A8**): ω_a = 2π·10 Hz, ζ_a = 0.7, τ_d = 10 ms. Pessimistic set: 5 Hz, 20 ms, with a 100 Hz loop.

### 5.5 Thrust, mass and sensors

- **Thrust curve and mass properties:** use the existing motor model. The TVC adds no new state.
- **Monte Carlo dispersions:**
  - thrust scale and burn-time scale (temperature);
  - pivot station and CM station;
  - transverse inertia;
  - gimbal zero.
- **Rates.** The controller needs gyro rate at or above its own rate (≥ 200 Hz). Today `Sensor.Ts` = 20 ms (50 Hz), and the plant step `Rocket.Ts` = 20 ms holds its inputs over the whole step.
  - A controller sub-stepped at 200 Hz *outside* the plant step would still reach the plant at 50 Hz. A held δ also gives no usable δ̈ for the tail-wags-dog term.
  - **The TVC runs therefore need:**
    - a 5 ms frame (`Rocket.Ts` = 5 ms) with the TVC controller and its gyro path at 200 Hz;
    - Navigation left at 50 Hz (multi-rate);
    - the servo dynamics integrated as plant states inside `rocketPlantStep`'s RK4 sub-steps, with the command held per 5 ms frame. These states supply δ, δ̇ and δ̈ at every stage.
  - The alternative is to run the controller itself inside the plant's sub-steps. It keeps the 20 ms frame but puts flight code inside the plant, so it is not recommended.
  - With TVC off, `Rocket.Ts` stays 20 ms and nothing changes.
  - The attitude study (section 7, item 2) has the same need, and sensor timing (SEN-16) matters at these rates.

### 5.6 Linear design model (pitch plane)

The model has three states (θ attitude, q pitch rate, γ flight-path angle), with α = θ − γ and small angles. It includes the actuator above and the controller's sample-and-hold and computation delays.

```
θ̇   = q
Iyy·q̇ = Mα·(θ − γ) + Mq·q + (T·l_p + m_n·l_n·a_x)·δ + c·δ̈   (Mα < 0: statically stable; Mq includes jet damping)
m·V·γ̇ = (Nα + T)·(θ − γ) − T·δ                                (gravity left out of the perturbation model)
```

- **Sign convention.** Here δ is the planar deflection that gives a positive pitching moment: δ = −δ2 for pitch, and δ = −δ1 for yaw, relative to the body-frame angles of 5.2.
- **The flight path follows the attitude** at the rate `(Nα + T)/(m·V)`: 4.3 rad/s at rail exit, 1.6–1.9 rad/s after 2 s. Holding attitude therefore also steers the velocity, fastest at low speed.
- **Leaving gravity out is acceptable.** g/V is 0.38 rad/s at rail exit (9 % of 4.3) and ≤ 0.05 rad/s after 2 s.
- Yaw is the same model.
- The coupling between the two axes comes from the roll rate p:
  - kinematic: `α̇ ∋ −p·β`, `β̇ ∋ p·α`;
  - gyroscopic: `(Iyy − Izz)·p·r`, with Izz/Iyy ≈ 0.01.

  Section 6.4 sizes it.

### 5.7 Neglected effects

| Effect | Why it is neglected | Check before relying on it |
|---|---|---|
| Airframe bending | rigid body assumed (A1) | first bending mode ≥ 5 × crossover (≥ 10 Hz), by FEM or tap test |
| Slosh | solid motor (A2) | — |
| Gimballed mass's lateral CM shift as a separate state | modelled through the steady moment `m_n·l_n·a_x·δ` and the term c (A5) | — |
| Plume–fin and base-pressure interaction | A7 | static-fire or CFD data, if any |
| Nozzle erosion moving the thrust line | covered by the gimbal-zero dispersion | static-fire measurement |
| Gimbal friction | inside the servo model | bench step tests |

## 6. Controller

### 6.1 Common structure

Every law below shares this chain:

```
mode logic → reference q_ref → attitude error e → law → moment command M_c → allocation (5.2) → δ_c
```

**Mode logic** (a state machine, like Flight Phase):

| Mode | Gimbal | Enters when |
|---|---|---|
| `SAFE` | locked at zero | power-up |
| `ARMED` | zero | on the pad, with Navigation valid |
| `ACTIVE` | controlled | rail exit (Flight Phase) and T̂ > T_min |
| `FADE` | command ramped to zero over 0.1–0.2 s, integrators frozen | T̂ < T_min, or \|M̂α\|/(T̂·l̂_p) > k_fade (≈ 0.5), or the burnout flag |
| `LOCKED` | zero for the rest of the flight | end of `FADE` |

Abort to `LOCKED` from any state on any of:
- tilt more than 30° from the rail;
- body rate above a limit;
- Navigation invalid;
- loss of thrust estimate;
- power fault (CTL-12 analogue).

On the rail the gimbal is locked (**A13**).

**Effectiveness estimate** `b̂ = T̂·l̂_p / Î`:
- `T̂ = m̂·f_z + D̂`, where `f_z` is the axial specific force from the accelerometer and `D̂` the onboard drag.
- `m̂`, `l̂_p` and `Î` come from the mass schedule against time since lift-off.

Measuring T̂ tracks burn-rate dispersion (temperature). An open-loop thrust curve would not. Section 6.5 checks the margins down to errors of × 0.7 and × 1.5 (**A10**).

**Attitude error.** With `q_e = q_ref* ⊗ q` (body frame), the error is `e = 2·sign(q_e,w)·q_e,vec`.
- `e` is the body's rotation away from the reference, so the feedback is `−Kθ·e`.
- Only e_x and e_y are used; roll is not controlled (6.4).

**Rate feedback** uses the calibrated raw gyro at the loop rate. Attitude comes from the MEKF, propagated at the loop rate. Navigation is still needed for the reference, the tilt abort and the thrust estimate.

### 6.2 Reference options (guidance)

| Reference | What it does | Rule status |
|---|---|---|
| R1. Hold the rail direction | removes the burn-time weathercock and tip-off; keeps the range-safety intent of the rail tilt | guidance in the strict sense; non-competition only |
| R2. Hold vertical | also removes the 5° rail tilt | changes the range-safety footprint; non-competition only |
| R3. Programmed pitch and heading profile | a planned gravity turn with wind weighting | needs a trajectory design |
| R4. Lateral-velocity nulling | outer loop on the Navigation velocity, steering towards zero cross-range drift | needs a good Navigation velocity early in the flight; highest gain, highest risk |

**R1 is recommended first.**

### 6.3 Control laws

| Law | Equations | For | Against | Per-step cost |
|---|---|---|---|---|
| **C1. Cascaded P / PI with effectiveness inversion** | `ω_c = −Kθ·e` (saturated) · `ν = Kq·(ω_c − ω) + Ki·∫(ω_c − ω)` · `M_c = Î·ν` · δ from the 5.2 allocation (small angles: `δ1 = −M_c,x/(T̂·l̂)`, `δ2 = −M_c,y/(T̂·l̂)`, with `l̂ = l̂_p + m̂_n·l̂_n·a_x/T̂` for a whole-motor gimbal); anti-windup by back-calculation from the saturated δ | transparent; one tuning holds for every operating point because b̂ normalises the plant; easy to port to C++ like mode 5; margins easy to check per operating point | needs b̂; holding attitude fights the aerodynamic stiffness at high q̄ (6.5) | ~50 flops |
| C2. Gain-scheduled LQI | LQR on [θ, q, γ, ∫θ] (and actuator states) per operating point, scheduled on t or b̂; Bryson weights (δ_max 5°, e_max 2°, q_max 20°/s) | trades error against deflection optimally; extends to the coupled pitch/yaw/roll case | more tuning and tables; little gain for a near-SISO loop | table lookup + ~60 flops |
| **C3. INDI** | moment increment `ΔM = Î·(ν − ω̇_f)`, with `ν` from the same outer loop; then `δ = δ_f + Δδ`, where Δδ is the 5.2 allocation of ΔM (small angles: `Δδ1 = −ΔM_x/(T̂·l̂)`, `Δδ2 = −ΔM_y/(T̂·l̂)`); `ω̇_f` is the filtered derivative of the gyro, `δ_f` the actuator position (measured or modelled), passed through the same filter | needs only the effectiveness, not Mα, Mq or the misalignment; tolerates b̂ errors well; suits a vehicle whose aerodynamics change fast | needs ω̇ (differentiated gyro at ≥ 200 Hz), a synchronised δ signal and a well-known delay; harder stability proofs | ~100 flops + filters |
| C4. MPC | constrained optimisation over the gimbal limits | handles saturation explicitly | heavy; the timing risk is already open for the airbrake MPC (CTL-07) | high |

**Recommended:** C1 as the reference law (`Tvc.ControlLawMode = 1`), then C3 INDI (`= 2`) in the same Monte Carlo. Use C2 offline to cross-check the C1 gains.

### 6.4 Roll

A single gimbal gives no roll control.
- **Options:** none (recommended), jet vanes, or a reaction wheel.
- **Cross-axis coupling.** A roll rate p turns a body-fixed command during the loop's effective lag. Near crossover that lag is τ_eff ≈ 40 ms (servo plus delays, ≈ 23° of phase at 1.6 Hz). The resulting coupling angle is p·τ_eff:

  | t [s] | p [rad/s] (0.5° cant) | coupling angle |
  |---|---|---|
  | 1.5 | 2.3 | 5° |
  | 2.0 | 5.3 | 12° |
  | 3.0 | 9.7 | 22° |

- **Compensation.** Rotate the command by −p·τ_eff about body Z.
- **Keep the cant.** Inside the useful window the coupling stays at 12° or less, so the 0.5° cant can stay. The attitude study, section 9, found that removing it doubles the Navigation attitude error at apogee.

### 6.5 Linear check of C1 on the IREC operating points

Setup:
- Plant: section 5.6 with the table values. Mq includes jet damping.
- Actuator: second order, 10 Hz, ζ 0.7, 10 ms dead time.
- Loop: 200 Hz, with a half-sample hold and a one-sample computation delay; Padé(2) for the delays.
- Loop broken at the actuator input.

The phase margin is shown only where the loop crosses 0 dB once. After 2 s it crosses near the aerodynamic mode, so the delay margin and the lowest closed-loop damping ratio are the better guides there.

Final gains (rad/s): Kq = 2π·1.5 Hz = 9.4, Kθ = 2π·0.4 Hz = 2.5, Ki = Kq·2π·0.15 Hz = 8.9.

| t [s] | crossover [Hz] | gain margin [dB] | phase margin [°] | delay margin [ms] | lowest closed-loop ζ | 1° step: settling [s] / overshoot [%] | peak gimbal per degree of step [°] |
|---|---|---|---|---|---|---|---|
| 0.9 | 1.57 | 11.9 | 50 | 89 | 0.86 | 1.25 / 0 | 0.12 |
| 1.0 | 1.59 | 11.9 | 51 | 89 | 0.86 | 1.28 / 0.4 | 0.10 |
| 1.5 | 1.87 | 11.9 | 56 | 83 | 0.73 | 6.0 / 8 | 0.08 |
| 2.0 | 2.48 | 11.6 | — | 65 | 0.49 | 15 / 22 | 0.07 |
| 3.0 | 3.86 | 10.2 | — | 39 | 0.21 | 54 / 43 | 0.27 |
| 3.26 | 3.98 | 10.0 | — | 36 | 0.20 | 59 / 45 | 0.55 |
| 3.9 | 3.94 | 10.1 | — | 36 | 0.20 | 62 / 44 | 1.69 |

Robustness (same gains; every case closed-loop stable unless stated):

| Case | Gain margin [dB] | Delay margin [ms] | Lowest ζ | Notes |
|---|---|---|---|---|
| true effectiveness × 0.7 | ≥ 13.1 | ≥ 54 | ≥ 0.19 | |
| × 1.3 | ≥ 7.7 | ≥ 26 | ≥ 0.18 | |
| × 1.5 | ≥ 6.5 | ≥ 21 | ≥ 0.17 | |
| slow servo (5 Hz, 20 ms, 100 Hz loop), same gains | 5.1 at rail exit | 48 at rail exit | — | phase margin 27° at rail exit; ζ 0.10 at 2 s; **unstable from 3.26 s** |
| slow servo, gains halved (Kq 0.8 Hz, Kθ 0.2 Hz) | ≥ 5.6 | — | 0.06 late | stable throughout; 2.5 s settling at rail exit |
| first trial (Kq 3 Hz, Kθ 0.8 Hz), nominal servo | 5.0 at rail exit | 23 at rail exit | — | phase margin 26° at rail exit: too aggressive, rejected |
| whole-motor gimbal | | | | see section 5.3 |

What this says:

1. **Up to about 2 s the plant is a clean double integrator.** C1 with b̂ inversion gives the same loop at every point: 1.6–1.9 Hz crossover, about 12 dB of gain margin and ≥ 50° of phase margin.
2. **From about 2 s the aerodynamic stiffness dominates** (|Mα|/(T·l) from 0.3 up to 13.5). The loop stays stable with the nominal servo. But its slowest mode falls to ζ ≈ 0.2 and attitude steps take about 1 minute to settle: the airframe weathercocks and the TVC no longer sets the dynamics. This is the control-side reason for the `FADE` criterion |M̂α|/(T̂·l̂_p) > 0.5.
3. **Servo bandwidth and delay are the sizing parameters.** A 5 Hz, 20 ms servo needs about half the bandwidth. Bench identification (P3) comes before any flight tuning.
4. **The servo, not the plant, limits the loop.** At about 0.1° of gimbal per degree of attitude error, the deflection limit never matters in the useful window. Rate limits and delay do.

## 7. Assumptions

| # | Assumption | How to check |
|---|---|---|
| A1 | Rigid airframe | first bending frequency ≥ 10 Hz (FEM or tap test) |
| A2 | Solid motor: no slosh; thrust along the motor or nozzle axis through the pivot; residual offset = misalignment dispersion (ENV-15, 0.1°) | static fire on the bench |
| A3 | Thrust magnitude independent of δ apart from cos δ | bench |
| A4 | Small angles in design; exact cardan kinematics in the plant | — |
| A5 | Lateral CM shift of the gimballed mass (17.8 mm at 5° for the full motor pivoted at the nozzle end, none for a pivot at its CG) modelled only through the steady moment `m_n·l_n·a_x·δ`; its inertial reaction modelled through c | — |
| A6 | Jet-damping tensor unchanged by the gimbal | — |
| A7 | Aerodynamics unaffected by the deflected jet | — |
| A8 | Servo 10 Hz, ζ 0.7, 10 ms dead time (design); 5 Hz, 20 ms (pessimistic) | bench step and sine tests (ACT-06 method) |
| A9 | Controller at 200 Hz, gyro at ≥ 200 Hz, one-sample computation delay; 5 ms plant frame for TVC runs, servo states inside the RK4 sub-steps (MaxStep 2 ms) | timing test on the flight computer (CTL-07 analogue) |
| A10 | Effectiveness estimate within × 0.7 to × 1.5 | Monte Carlo with thrust, mass and CM dispersions |
| A11 | MEKF attitude error small during the first 4 s | already logged; check in the paired Monte Carlo |
| A12 | Roll uncontrolled; p ≤ 5.3 rad/s in the useful window (0.5° cant) | Monte Carlo with cant dispersion |
| A13 | Gimbal locked on the rail; armed at rail exit | — |
| A14 | Non-competition flights only | — |
| A15 | Wind and turbulence as the plant defaults (Dryden light on) | — |
| A16 | Gimbal zero error is a Monte Carlo dispersion | bench calibration |
| A17 | Burn-rate and thrust dispersions as in the Monte Carlo uncertainty database | confirm the database has them before the Monte Carlo |
| A18 | Full-scale motor case 4 kg, about 1.0 m long, about 100 mm outer diameter; airframe wall 3 mm | team's motor drawings; this only affects P2 |

## 8. Implementation plan (for after your decisions)

1. **Step 0, bound (scratch, worktree, about 1 h).** An ideal TVC during the burn on truth attitude:
   - moment limited to T·l·sin 5°, from rail exit to `FADE`;
   - references R1 and R2;
   - paired 60-run Monte Carlo against the saved baseline, like the attitude study, section 11.

   It tells whether P1 is worth building for this vehicle. Predictions:
   - R1: about 100 m less mean drift (about 1° of North tilt at 97 m/°, plus 29 m East), plus some reduction of the disturbance spread, which is not yet estimated.
   - R2: about 575 m less, but almost all of it is what a 90° rail gives (section 4.1).
2. **Plant option `Rocket.Tvc`.**
   - Fields: `Enabled`, pivot offset `Δz_p`, `DeltaMax`, gimballed mass `m_n` (case plus remaining propellant), `l_n`, `J_n`, and actuator parameters (5.4).
   - A new input, the commanded deflection `tvcCommand`, to `rocketPlantStep` and `rocketPlantLoads`, held over each 5 ms frame like `cdCommand`.
   - The servo dynamics are integrated as plant states inside the RK4 sub-steps, giving δ, δ̇ and δ̈ at every stage (section 5.5).
   - Bit-identical when off: `Enabled = 0` keeps today's code path and the 20 ms frame.
   - Unit test `testTvcPlant`:
     - the off path is bit-identical;
     - static moment `−(T·l_p + m_n·l_n·a_x)·sin δ`;
     - force direction;
     - tail-wags-dog zero frequency against 5.3.
3. **Control block `TVC Control`.**
   - Placement in the GNC grouping of `fd5c983`:
     - the TVC law and mode logic go in `GNC/Control`;
     - the attitude reference (6.2) goes in `GNC/Guidance`'s Reference Generator (proposal in `docs/architecture/guidance.md`);
     - arming and fading use the Flight Phase flags;
     - the servo is truth, in the plant step.
   - Runs at 200 Hz in the 5 ms frame, with its gyro path at 200 Hz while Navigation stays at 50 Hz.
   - Contains the mode logic, b̂, C1, allocation, roll compensation and logging.
   - Settings `config/control/tvcSettings.m` (`Tvc.*`); register any new folder in `setupRocketGNC.m`.
   - Unit test `testTvcControlLaw`: margins per operating point against this page's table.
   - Integration check:
     - off is bit-identical;
     - hold error below a threshold in `ACTIVE`;
     - `FADE` and `LOCKED` timing;
     - tilt abort.
4. **INDI** as `Tvc.ControlLawMode = 2`. Paired Monte Carlo against C1, with thrust, CM, servo and gimbal-zero dispersions.
5. **Hardware path (P3, then P4).**
   - Bench identification of the servo and gimbal, then a hardware-in-the-loop run of the flight code against the plant.
   - Then a `tvc-demo` vehicle preset (motor, mass, inertia and geometry of the demonstrator) and its own Monte Carlo before any flight.

## 9. Best way, in one paragraph

Do the project as simulation first, then a bench, then a small demonstrator. Do not put TVC on the full-scale IREC rocket.
- **Why not full scale.**
  - On the IREC vehicle TVC is the stronger actuator for only about 1.5 s after rail exit.
  - The motor's regressive thrust leaves it powerless at max Q.
  - A whole-motor gimbal on a 12 kg motor brings servo-torque, clearance and tail-wags-dog problems.
  - The rail elevation already sets most of the drift at apogee (97 m per degree of burnout tilt). TVC could only add value against disturbances, which Step 0 would measure.
- **Model.** The existing 6-DOF variable-mass plant needs only a gimballed thrust direction, a pivot station, the gimballed mass's CM-shift and reaction terms, and an ACT-06-style servo integrated in a 5 ms frame. All of it is bit-identical when off. Pair it with the three-state linear model for design.
- **Controller.** A cascaded attitude-P / rate-PI law, normalised by a thrust-measured control effectiveness, with explicit mode logic (arm at rail exit, fade on low thrust or high aerodynamic stiffness, lock). INDI comes second, to tolerate thrust and CM uncertainty.
- **What decides the real gains.** The servo's bandwidth and delay set the achievable gains, so measure them on a bench before tuning for flight.

## 10. Decisions for you

1. **Purpose and platform.**
   - (a) P1 simulation, then P3 bench, then P4 demonstrator [recommended].
   - (b) P1 only, as a study.
   - (c) P2 full-scale on the IREC motor.
2. **Actuator to model first.**
   - (a) Two-axis servo gimbal, nozzle or whole-motor pivot as a setting [recommended].
   - (b) Jet vanes, which add roll control at the cost of thrust loss and erosion and need test data.
3. **Reference.**
   - (a) R1, rail-direction hold [recommended].
   - (b) R2, vertical.
   - (c) R4, lateral-velocity nulling.
4. **Law.**
   - (a) C1, then INDI [recommended].
   - (b) LQI from the start.
5. **Simulation rate.**
   - (a) 5 ms frame for TVC runs: controller and gyro path at 200 Hz, Navigation at 50 Hz, servo states inside the plant's RK4 sub-steps; the 20 ms frame is kept when TVC is off [recommended].
   - (b) Keep the 20 ms frame and run the controller inside the plant's sub-steps, which puts flight code inside the plant.
6. **First step.**
   - (a) Step 0 bound before building anything [recommended].
   - (b) Start with the plant option.

## 11. References

Summaries were read; the full texts were not reviewed unless stated.

TVC modelling and design:
- J. Orr et al., *TVC modeling* paper on the actuator model and the tail-wags-dog coupling for SLS, AAS 2023 ([NTRS 20230000427](https://ntrs.nasa.gov/api/citations/20230000427/downloads/AAS_2023_P3_Orr_TVC_Modeling_paper.pdf)).
- NASA SP-8114, *Solid Rocket Thrust Vector Control*, space vehicle design criteria, December 1974 (flexible joint and liquid injection; [NTRS 19760010106](https://ntrs.nasa.gov/citations/19760010106)).
- NASA solid-booster TVC study, 1970: movable nozzles and liquid injection shortlisted ([NTRS 19700027043](https://ntrs.nasa.gov/api/citations/19700027043/downloads/19700027043.pdf)).
- Inner–outer loop TVC control of a sounding rocket, arXiv [2501.05285](https://arxiv.org/pdf/2501.05285v2).
- 3D-printed servo gimbal, ±5°, for model rockets, arXiv 2509.00061 (2025).

Incremental nonlinear dynamic inversion (INDI):
- P. Acquatella, *Incremental Nonlinear Control for Aerospace Systems*, PhD thesis, 2020 ([PDF](https://elib.dlr.de/140476/1/2020_11_30_Thesis_Paul_Acquatella.pdf)).
- Launcher attitude control with incremental nonlinear control, arXiv [2307.00372](https://arxiv.org/pdf/2307.00372v1.pdf).
- INDI for launch vehicles, *Aerospace* 12(4):296, 2025 ([DOAJ](https://doaj.org/article/cb56d99aed3b4b818abcbe28c0fa72f9)).

Student and hobby TVC:
- Recorded in the ledger under CTL-15 (TVC survey): University of Calgary jet vanes, Chalmers 2026, IST Lisbon, CTU Prague 2023, BPS.space.

Rules: see the attitude-control study, section 12.
