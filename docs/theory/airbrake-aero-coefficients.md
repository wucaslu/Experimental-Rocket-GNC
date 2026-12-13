# Getting the airbrake aerodynamic coefficients: suggestions

Written 2026-12-09 for review item CTL-01 (no IREC airbrake drag data, so the IREC closed loop cannot be tested). Related items: ACT-07 (hinge moments), ACT-09 (asymmetric flap), ACT-10 (level → servo angle → flap angle → Cd), decision 9 (airbrake data and target) and decision 22 (default law) in `review-issues.md`.

## 1. What the simulation needs

| Item | Where it is used | Format |
|---|---|---|
| Cd as a function of deployment level and Mach | truth plant (`rocketPlantAerodynamics`) and the onboard model: apogee predictor, mode 4 MPC, mode 5 reference curves | CSV `level, mach, cd`; level 0–1, Mach grid; loaded by `rocketPlantLoadCdLookupCsv` |
| Table type | `Rocket.CdLookupIsIncremental` | **incremental** (Mode 1, added to the nominal Mach curves, like `rocketpy_calisto/air_brakes_cd.csv`) or **total** (Mode 2, replaces them, like `ABCanario.csv`) |
| Reference area | both | the rocket reference area; for IREC S = π·0.0858² = 0.02313 m². Coefficients on any other area must be rescaled. |
| Truth-side uncertainty | `Rocket.AxialDragScale` | a positive factor applied to the truth Cd only, for Monte Carlo dispersion |

The model has no other airbrake aerodynamics. Normal force, pitching moment, centre-of-pressure shift, fin shadowing by the flap wake, hinge moments and asymmetric deployment are all missing. Collect them in the same campaign (section 3), even if only the axial table is used at first.

Recommendations on the format:

- **Deliver an incremental table for IREC.** The IREC rocket already has vetted powered and coast curves (`mandioca_2024/CD_Superatualizado.csv`). An increment keeps them. It is also the quantity that CFD and flight tests measure best, because errors common to the closed and open cases cancel in the difference. If a total table is delivered anyway, its level-0 row must reproduce the coast curve, or the brakes-closed apogee will change.
- **Define "level" as the variable the actuator commands** (servo angle or linkage stroke), not as the flap angle or the exposed area. The level-to-flap map is generally nonlinear (ACT-10), and the table must be indexed by the variable the controller outputs.
- **Level 0 is not free drag.** With the brakes closed, slots, hinges and gaps add drag over the whole flight, up to the maximum Mach (0.94 for IREC). Measure it, and compare it against the nominal curve.

## 2. How much drag is needed, and how accurately

This is a 1-D vertical-coast calculation in the onboard model's physics: dry ISA atmosphere, launch at 1400 m MSL, post-burn mass 24.159 kg, the IREC coast Cd curve, g(h). The coast starts on the nominal unbraked trajectory (apogee 3488.4 m AGL) at the Mach 0.8 gate, which this calculation places at 1099 m AGL, 264.5 m/s and q = 33.5 kPa. Brakes open from closed at the gate, at the given rate, and hold full open. The target is 3000 m AGL. A vertical path is an approximation, because the flight-path angle in this part of the coast is about 84°. Scratch script: `ab_sizing.m` (not in the repo).

| Actuator rate | Full-open ΔCd needed (on S_ref) | ΔCd·S | Apogee error if ΔCd is 10 % high / 10 % low / 30 % low |
|---|---|---|---|
| Instant | 0.33 | 0.0077 m² | −36 m / +38 m / +120 m |
| 1.0 /s | 0.38 | 0.0087 m² | −36 m / +38 m / +118 m |
| 0.2 /s (current setting) | 0.61 | 0.0141 m² | −33 m / +35 m / +113 m |

For comparison: the Canario table in the repo has ΔCd = 0.456–0.457 at full open up to Mach 0.90, rising to 0.587 at Mach 1.0. The RocketPy Calisto example, which is illustrative and not measured, has 0.80–0.93.

What follows from this:

- **The brake has to be large.** At the current 0.2 /s rate, the rocket needs ΔCd ≈ 0.6 just to reach the target from the nominal flight. High-side dispersions need margin on top of that (the Calisto Monte Carlo spread is ±118 m unbraked). For a flap that acts roughly like a plate normal to the flow (Cd ≈ 1.2 in free stream, less inside the body boundary layer), ΔCd·S = 0.014 m² means about 0.012–0.014 m² of projected flap area. That is half of the body frontal area or more. A faster actuator roughly halves the area needed, so settle the actuator rate before the brake size.
- **Accuracy matters as much as size.** When the brakes are used near full open, each 1 % error in ΔCd moves the apogee by about 3.5 m. Mode 5 (reference curves) has no in-flight correction. The 2026-12-08 harness gave 29–30 m RMS with brakes 30 % weaker than the onboard table. A ±3 % table would keep this term near 10 m. CFD alone will not reach ±3 %, so plan for a flight calibration (method D below), an in-flight drag estimate (method E), or both.
- **The Mach range to cover is 0.1 to 0.8 for the deployed levels** (the gate), **and 0 to 0.95 for level 0.** Use a level grid of at least 0, 0.25, 0.5, 0.75 and 1, with more points where the level-to-flap map is steep.

## 3. Methods

These are ordered from cheapest to most valuable. The suggested plan in section 4 uses several of them together.

### A. Hand estimate (hours; ±30–50 %)

Treat each flap as a plate inclined to the flow. Its projected area is about A_flap·sin δ, and an isolated plate normal to the flow has Cd ≈ 1.17–1.28. Reduce it for the part of the flap inside the body boundary layer, and for interference with the base and fins. Hoerner's *Fluid-Dynamic Drag* (1965) covers plates, spoilers and protuberances on bodies. Use this to size the hardware and to sanity-check CFD; it is not good enough for the table.

The common rocket design tools have no airbrake component, so treat any workaround there (for example flaps drawn as thick fins) as another rough estimate.

### B. CFD (days to weeks; ±10–20 % without validation)

- **Model the whole rocket** (body, fins, flaps), not the flaps alone. The increment is dominated by interference: flap wake on the fins and base, and blockage of the boundary layer.
- **Solver:** steady compressible RANS (for example OpenFOAM `rhoSimpleFoam`, SU2, Fluent or STAR-CCM+) with k-ω SST. The flow is compressible above Mach 0.3, and the gate is at 0.8. Deployed flaps shed vortices, so run at least one point with URANS or DES and compare its time-averaged drag with the steady result.
- **Run matrix:**
  - levels {0, 0.25, 0.5, 0.75, 1} × Mach {0.3, 0.5, 0.6, 0.7, 0.8} at α = 0;
  - level 0 also at Mach 0.9 and 0.95;
  - one or two levels at α = 2–5° for normal force and moment (stability and ACT-09);
  - one-flap-failed cases for ACT-09.

  That is about 30–40 runs.
- **Mesh credibility:** three systematically refined grids with refinement ratio > 1.3, and the Grid Convergence Index per Celik et al. (2008). Report the GCI with every coefficient.
- **Outputs:**
  - axial force split by component (body, fins, flaps);
  - **hinge moment per flap** (ACT-07: the servo must open against 30 kPa of dynamic pressure);
  - normal force and moment;
  - the level-0 Cd, to compare against `CD_Superatualizado.csv`.
- **Validation:** first reproduce the closed-brake rocket against the RASAero curve and a past flight. If CFD does not match the baseline, do not trust its increment.
- **Known bias in practice:** at least one student airbrake report found the CFD drag above the drag estimated from its flight. Treat the CFD table as a prior to be corrected by flight.

### C. Wind tunnel (if a facility is available)

A wind tunnel is useful for the increment at low Mach, for validating the CFD, and for hinge moments on a full-scale flap section. Its limits are that the Mach and Reynolds numbers are usually too low, and that a bluff model needs a blockage correction (Maskell 1963; Cooper's AGARD-AG-336 chapter 6 covers its later forms). Use it to check CFD trends, not as the table source.

### D. Flight calibration (most valuable; ±3–5 % achievable on the increment)

The accelerometer measures aerodynamic force over mass directly. During coast:

  Cd(t) = −m · f_axial(t) / (q(t) · S),  with q = ½ ρ v²

- **Fly a scheduled, open-loop deployment profile** with the controller disabled. For example: closed for 2 s after the gate, then 50 %, 100 % and 25 %, each held 2–3 s. Each hold gives Cd at one level over a range of Mach numbers. Two or three such flights cover the table.
  - The calibration flight lands low, because it does not pursue the target.
  - The model has no scheduled-deployment law yet. Adding one (level as a function of time since the gate) is a small change, and it would let the profile be planned and checked in simulation before the flight.
  - A subscale or lower-energy flight with the same brakes also works, but it covers a lower Mach range.
- **Measure the increment within one flight.** Compare Cd at a level with the closed-brake Cd at the same Mach, a few seconds apart. Mass, reference area and most of the density error cancel in the difference.
- **Error budget to plan for:**
  - velocity: 1 % in v gives 2 % in q. Use the MEKF, and GNSS Doppler if available (NAV-20);
  - density: use a local sounding or launch-day forecast instead of ISA (NAV-33 forecast work);
  - post-burn mass: weigh the rocket and the spent motor;
  - accelerometer bias and scale factor: calibration procedure T1–T11;
  - vibration and flap buffeting (SEN-17);
  - angle of attack: keep the profile in the near-vertical part of the coast.
- **Reduction:** use a batch least-squares fit of Cd(level, Mach) over the whole coast, either by integrating the 1-D equation of motion or with output-error fitting, rather than point-by-point division (which amplifies accelerometer noise). Also log the servo position, so Cd is indexed by the actual position and not the command.
- **Use the result twice:** it corrects the table, and the residual spread sets `Rocket.AxialDragScale` for the Monte Carlo.

### E. In-flight drag estimation (complements the table, does not replace it)

The 2026-12-08 control-law study (Calisto harness, ledger section B4) tested a continuous drag-scale estimate with a shooting law. With brakes 30 % weaker than the table, it held 1.75 m RMS at 1.0 /s, where mode 5 had 28.9 m. At 0.2 /s it had 20.4 m, against 30.5 m for mode 5: there the actuator, not the table, was the limit. With an in-flight correction, the table error mostly costs authority margin rather than apogee accuracy, so a CFD-quality table (±10–20 %) could be enough. This belongs to decision 22, but it changes how much the data campaign has to deliver.

## 4. Suggested plan

1. **Fix the geometry and the actuator first:** number of flaps, hinge position, maximum flap angle, servo and rate, and the level-to-flap map (ACT-10). The sizing in section 2 depends strongly on the rate.
2. **Hand estimate (A)** to confirm that the design can reach ΔCd ≈ 0.4–0.6 on S_ref with dispersion margin.
3. **CFD matrix (B)** with GCI and a validated baseline. Deliver `level, mach, cd` as an incremental CSV plus hinge moments and normal-force data. Also do a static load test of the flap mechanism at the CFD hinge loads.
4. **Integrate into the model as a new `RocketCdLookupSource`** (for example `irec-airbrake`):
   - set `Rocket.UseCdLookup = 1` and `Rocket.CdLookupIsIncremental = 1`;
   - add a provenance JSON: source, date, method, geometry revision, uncertainty;
   - set the truth dispersion with `AxialDragScale` from the CFD uncertainty;
   - enable the IREC airbrake and run the closed-loop Monte Carlo.

   This unblocks CTL-01 in simulation before any flight.
5. **Calibration flight (D)** with a scheduled deployment profile. Update the table and shrink the dispersion.
6. **Decide on in-flight correction (E)** together with decision 22, based on the measured table uncertainty.

## 5. References

Only references that were checked are listed. The student reports are examples of practice, not validated data.

- RocketPy AirBrakes (level × Mach Cd table, reference area, added or replacing drag): <https://docs.rocketpy.org/en/latest/user/airbrakes.html>
- Celik, Ghia, Roache, Freitas, Coleman, Raad, "Procedure for Estimation and Reporting of Uncertainty Due to Discretization in CFD Applications", J. Fluids Eng. 130(7), 2008: <https://doi.org/10.1115/1.2960953>
- Hoerner, *Fluid-Dynamic Drag*, 1965 (plates, spoilers, surface irregularities): <https://openlibrary.org/works/OL10414729W>
- Flat plate normal to the flow, Cd ≈ 1.28: NASA Glenn, "Drag equation of the 1900s": <https://www1.grc.nasa.gov/beginners-guide-to-aeronautics/drag-equation-of-the-1900s/>
- Maskell, bluff-body blockage in closed wind tunnels, ARC R&M 3400 (1963): <https://apps.dtic.mil/sti/pdfs/ADA955243.pdf>; Cooper, AGARD-AG-336 chapter 6 (bluff-body blockage corrections): <https://www.sto.nato.int/publications/AGARD/AGARD-AG-336/08chap06.pdf>
- Cd from post-boost flight data (1-D equation of motion, least-squares fit): Harvey Mudd College course note: <https://pages.hmc.edu/spjut/AdvRoc/PDF/CDfromPostBoost.pdf>
- Examples of practice:
  - airbrake CFD sweep every 5° of deflection with OpenFOAM `rhoSimpleFoam` (Project RADARS, AIAA 2024): <https://arc.aiaa.org/doi/pdf/10.2514/6.2024-85882>
  - multi-plate airbrake CFD at 267 m/s plus static load tests (IREC 2025 podium abstracts): <https://www.soundingrocket.org/uploads/9/0/6/4/9064598/irec2025_podium_abstracts__1_.pdf>
  - CFD drag above the drag estimated from flight (student airbrake design report): <https://siddhant-tandon.com/files/Design1Report.pdf>
