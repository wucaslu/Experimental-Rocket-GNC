# The MEKF navigation filter, explained

This note explains how the rocket's onboard navigation filter works: what it
estimates, how it predicts, which measurements correct it and why each one is
used the way it is. It describes the method, not its implementation.

**Contents**

1. [What the filter does](#1-what-the-filter-does)
2. [Why "multiplicative"](#2-why-multiplicative)
3. [States and conventions](#3-states-and-conventions)
4. [Prediction: strapdown navigation](#4-prediction-strapdown-navigation)
5. [How the uncertainty grows](#5-how-the-uncertainty-grows)
6. [How a measurement is fused](#6-how-a-measurement-is-fused)
7. [The measurements](#7-the-measurements)
8. [What is observable, and when](#8-what-is-observable-and-when)
9. [A flight, phase by phase](#9-a-flight-phase-by-phase)
10. [Limits of the design](#10-limits-of-the-design)

---

## 1. What the filter does

The filter answers one question, about fifty times per second: *given
everything the sensors have said so far, where is the rocket, how fast is it
moving, which way is it pointing, and how wrong could each of those answers
be?*

It does so by combining two kinds of information that fail in opposite ways:

| Source | Strength | Weakness |
|---|---|---|
| Inertial sensors (gyroscopes, accelerometers) | Fast, smooth, always available | Biased; integrating a small bias gives a drift that grows without bound |
| Reference sensors (magnetometer, barometer, GNSS) | Tied to the outside world, so they do not drift | Noisy, slow, sometimes wrong, and each sees only part of the state |

The inertial data **propagate** the estimate between reference measurements.
Each reference measurement then **corrects** it, by an amount that depends on
how uncertain the prediction is compared with how noisy the measurement is.
That weighing is what a Kalman filter computes. It is also why the filter
carries a covariance matrix: it is the filter's own statement of how much to
trust itself.

```mermaid
flowchart LR
    IMU["Gyroscope and accelerometer<br/>every sample"] --> P["Predict<br/>attitude, velocity, position,<br/>and the covariance"]
    P --> Z["Pad only:<br/>stationary updates"]
    Z --> M["Magnetometer<br/>update"]
    M --> B["Barometer<br/>update"]
    B --> G["GNSS position<br/>update"]
    G --> OUT["Estimate and covariance<br/>for the next step"]
    OUT --> P
```

The sensors run at 50 Hz (every 0.02 s) except GNSS, which delivers a position
fix at 10 Hz. The filter predicts on every inertial sample and applies each
correction whenever its sensor delivers a usable value.

## 2. Why "multiplicative"

An attitude is stored as a **unit quaternion**: four numbers that must satisfy
one constraint (their squared sum is 1), so they carry only three degrees of
freedom. A standard Kalman filter corrects its state by *adding* a small
vector. Adding a correction to a quaternion breaks the unit-length
constraint, and a four-element covariance for a three-degree-of-freedom
quantity is singular.

The multiplicative approach splits the attitude into two parts:

* a **nominal attitude**, the quaternion `q`, which is propagated by
  integrating the gyroscopes and is always kept at unit length;
* a **small error rotation** `δθ`, a three-element vector (radians) that the
  filter estimates statistically.

Because the error is small, three numbers describe it well and the usual
linear Kalman machinery applies to it. When a correction arrives, it is
applied by **multiplying** the nominal quaternion by the quaternion of the
small rotation:

```
q ← q ⊗ δq(δθ)          δq(δθ) ≈ [ ½·δθ ,  1 ]   (normalised)
```

Once the correction has been moved into `q`, the error is, by definition, zero
again. The covariance is updated to match this "reset" (section 6). The filter
is *extended* in the usual sense: the dynamics and measurement models are
non-linear and are linearised around the current estimate at every step.

All the other states (velocity, position, biases) are ordinary vectors and are
corrected additively.

## 3. States and conventions

**Frames.**

* **Body frame**: fixed to the rocket. The nose points along the body z axis.
* **Navigation frame**: a local North-East-Down (NED) frame whose origin is
  the launch pad. *Down is positive*, so a climbing rocket has a negative Down
  position. The pad's altitude above sea level is known and is used wherever
  absolute altitude matters (gravity, atmosphere).
* `C` denotes the rotation matrix taking body-frame vectors into the
  navigation frame; it is built from `q`. `[a×]` denotes the skew-symmetric
  matrix of a vector `a`, so that `[a×]b = a × b`.

**Nominal state** (what the filter reports):

| Symbol | Meaning | Unit |
|---|---|---|
| `q` | attitude, body to NED | unit quaternion |
| `v` | velocity in NED | m/s |
| `p` | position in NED relative to the pad | m |
| `b_g` | gyroscope bias, in body axes | rad/s |
| `b_a` | accelerometer bias, in body axes | m/s² |
| `s` | atmospheric pressure-profile scale (section 7.4) | dimensionless |

**Error state** (what the covariance describes). It has **16** elements:

| Indices | Error | Unit |
|---|---|---|
| 1–3 | attitude, `δθ` (small rotation, body axes) | rad |
| 4–6 | velocity, `δv` | m/s |
| 7–9 | position, `δp` | m |
| 10–12 | gyroscope bias, `δb_g` | rad/s |
| 13–15 | accelerometer bias, `δb_a` | m/s² |
| 16 | pressure-profile scale, `δs` | – |

The covariance `P` is the 16 × 16 matrix of variances and cross-correlations
of these errors. The off-diagonal terms matter as much as the diagonal: they
are how a measurement of one quantity (say, position) can correct another that
it does not measure directly (say, an accelerometer bias).

## 4. Prediction: strapdown navigation

Between corrections the filter dead-reckons from the inertial sensors.

**Remove the known errors first.** The measured angular rate and specific
force are corrected with the current bias estimates:

```
ω = ω_measured − b_g − (false rate caused by acceleration)
f = f_measured − b_a
```

The last term in `ω` compensates the gyroscope's sensitivity to acceleration
(a "g-sensitivity" false rate proportional to the specific force). It matters
during the burn, when the specific force reaches many g.

**Attitude.** The rotation over one step is the integral of the body rate.
Gyroscope samples are the rate at the *end* of the step, so using that value
alone over-rotates when the rate is changing quickly, which happens during the
spin-up of the burn. The filter therefore integrates with the **average of the
previous and current rates** (trapezoidal rule), which is exact for a rate that
changes linearly:

```
q ← q ⊗ δq( ½(ω_prev + ω) · Δt )
```

**Velocity and position.** The accelerometer measures *specific force*, which
is the acceleration minus gravity. To get the acceleration in the navigation
frame, rotate the specific force with the attitude and add gravity back:

```
a = C·f + g          (g points Down)
p ← p + v·Δt + ½·a·Δt²
v ← v + a·Δt
```

Gravity is not a constant: the filter evaluates the standard ellipsoidal
(WGS-84) normal gravity at the site latitude and at the *currently estimated*
height, which is the same law the simulated truth uses.

**Biases and scale.** These have no known dynamics, so they are held constant
and allowed to wander slowly (a random walk, section 5).

The propagation treats the local frame as inertial: it carries no Earth-rate
or Coriolis terms. Earth rotation is about 7.3 × 10⁻⁵ rad/s, which is roughly
0.4° over 100 s; the pad bias estimate absorbs part of it and the later
corrections bound the rest.

## 5. How the uncertainty grows

The covariance is propagated with a **linearised error model**. Writing the
error state as `δx`, its dynamics are `δẋ = F·δx + G·n`, where `n` is the
sensor and process noise. The non-zero blocks of `F` are:

```
δθ̇ = −[ω×]·δθ − δb_g                  an attitude error rotates with the vehicle,
                                       and a gyro bias slowly tilts it
δv̇ = −C·[f×]·δθ − C·δb_a              a tilt error points the measured thrust
                                       the wrong way; an accelerometer bias adds
                                       directly to the acceleration
δṗ = δv                               a velocity error integrates into position
```

Everything else (biases, scale) has zero dynamics. Discretised over a step Δt:

```
P ← Φ·P·Φᵀ + Qd          Φ ≈ I + F·Δt          Qd = G·Qc·Gᵀ·Δt
```

`Qd` is the **process noise**: how much uncertainty is injected each step to
account for everything the model leaves out. Four contributions are modelled:

1. **Gyroscope noise** feeds the attitude error.
2. **Accelerometer noise** feeds the velocity error.
3. **Gyroscope-bias random walk** and **accelerometer-bias random walk** let
   the bias estimates keep moving instead of freezing.
4. **Scale diffusion** lets the pressure-profile scale drift in flight.

Two of these are deliberately *inflated* in proportion to the dynamics:

* **With the rotation rate.** A gyroscope's residual scale-factor and
  cross-axis errors produce a rate error proportional to the rate itself. The
  rocket spins at several hundred degrees per second, so the gyroscope noise
  term is increased by an amount that scales with `|ω|`.
* **With the specific force.** Residual accelerometer scale-factor,
  misalignment and non-linearity errors grow with the load. The accelerometer
  noise term is increased with `|f|`, so the boost (up to about 17 g) is
  covered without making the quiet coast phase pessimistic.

In both cases a slowly varying error is represented as white noise acting over
a correlation time of about one second. These terms are *margins*: they are
not identified sensor properties, but a way of telling the filter honestly
that its model is imperfect where the vehicle is moving fastest.

## 6. How a measurement is fused

Every correction in the filter has the same shape. A sensor delivers a
measurement `z`. The filter predicts what that measurement should be, `ẑ`, from
its current state, and linearises the relationship: `H` is the matrix of
derivatives of `ẑ` with respect to the error state. Then:

```
r = z − ẑ                       the innovation (the surprise)
S = H·P·Hᵀ + R                  its predicted covariance (R = measurement noise)
K = P·Hᵀ·S⁻¹                    the Kalman gain
δx = K·r                        the correction to the error state
```

The gain is large when the prediction is uncertain (`P` large) and the
measurement is precise (`R` small), and near zero in the opposite case.

**Applying the correction.** The attitude part of `δx` is applied
multiplicatively, `q ← q ⊗ δq(δθ)`. Velocity, position and, when learning is
enabled, the biases and scale are corrected additively.

**Updating the covariance.** The filter uses the *Joseph form*,

```
P ← (I − K·H)·P·(I − K·H)ᵀ + K·R·Kᵀ
```

which keeps `P` symmetric and positive semi-definite even with rounding error
or a bounded or zeroed gain. After the attitude error has been moved into the
quaternion, the attitude block is reset with the small transformation
`I − ½[δθ×]`, which accounts for the fact that the error frame has just
rotated.

**Gates.** Before trusting a measurement the filter asks whether it is
statistically plausible. The *normalised innovation squared*,

```
NIS = rᵀ·S⁻¹·r
```

follows a chi-square distribution if the filter and the sensor both behave. A
value far in the tail means the measurement is an outlier (an interference
spike, a pressure transient, a GNSS multipath), and that sample is skipped.
Gates are applied to the magnetometer, the barometer and GNSS.

**Selective learning.** A gain can also be forced to zero for particular
states. This is how the biases are *frozen* in flight: their rows of the gain
are zeroed, so they are not corrected, but their covariance is not collapsed
either. A frozen bias keeps honest uncertainty. The same mechanism bounds how
fast the accelerometer bias and the pressure scale may change per correction.

## 7. The measurements

### 7.1 Initial alignment

At power-up the attitude is unknown. A single stationary sample is enough to
construct it with the **TRIAD** method:

* the accelerometer, at rest, measures the reaction to gravity, which gives the
  *down* direction in the body frame and therefore the roll and pitch (tilt);
* the magnetometer gives the horizontal direction of the magnetic field, and,
  compared with the geomagnetic reference, the heading.

Gravity is treated as the primary vector and the magnetic field as the
secondary one, so a magnetic disturbance corrupts only the heading and never
tilts the result.

### 7.2 Stationary updates on the pad

Before launch the rocket is standing still on the rail, and that is a lot of
information. While it holds, four "measurements" are fused, each with a very
small noise because the physical statement is nearly exact:

| Update | Statement | Corrects |
|---|---|---|
| Zero velocity | `v = 0` | velocity; through correlation, attitude and accelerometer bias |
| Zero angular rate | the gyroscope reads only its bias, `ω_measured = b_g` | **gyroscope bias** |
| Gravity | the accelerometer reads only the reaction to gravity plus its bias, `f_measured = −Cᵀg + b_a` | **tilt** and **accelerometer bias** |
| Zero position | `p = 0` (the pad is the origin) | position |

The gravity update is the only place where the accelerometer informs the
attitude, and the reason is physical. In flight the accelerometer also feels
thrust and drag. During the coast, drag decelerates the rocket along the tail
direction, and the specific force passes through 1 g pointing toward the tail,
so interpreting it as a gravity reference would be wrong by roughly 170°. The
filter therefore never uses the accelerometer as a tilt reference once the
rocket moves.

At rest, however, the accelerometer cannot distinguish a *tilt error* from a
*horizontal bias*: both tilt the measured gravity vector by the same angle. An
optional **rail direction update** resolves this: the surveyed direction of the
launch rail is the direction of the nose, so fusing it as a measurement tells
the filter the true tilt and lets the horizontal accelerometer bias be
separated from it. It leaves the roll about the nose unobserved, and it is
switched off in the default configuration.

**Launch detection.** The pad updates are valid only while the rocket is
stationary. The filter watches the measured specific force; when it stays above
1.5 g for five consecutive samples (0.1 s) the filter declares launch. The
stationary updates pause from the first sample above the threshold, and after
launch they stop for good. The bias estimates learned on the pad are then
frozen and carried through the flight.

### 7.3 Magnetometer

The magnetometer measures the Earth's field in the body frame. Only its
*direction* is used, because the magnitude is affected by hard-iron and
soft-iron distortion. The filter predicts the direction by rotating the
geomagnetic reference (from the onboard IGRF model, evaluated at the filter's
position estimate of the previous step) into the body frame:

```
ẑ = Cᵀ · m_ref          z = B_measured / |B_measured|
```

and `H` is the skew-symmetric matrix of `ẑ` acting on the attitude error. A
measured direction pins down the attitude *except for rotation about the field
itself*, so one magnetometer constrains two of the three attitude angles. The
third, rotation about the local field direction, must be carried by the
gyroscopes. This matters during the burn: the rocket spins up quickly, and the
attitude error that builds up during that spin-up lies mostly about the field
direction, which is exactly the part the magnetometer cannot see.

**Interference protection.** Pyrotechnic and servo currents disturb the field.
A sample is skipped if its magnitude departs from the reference magnitude by
more than 10 %, a check that does not depend on the attitude estimate, or if
its NIS exceeds the 99.9 % chi-square limit for three degrees of freedom. A
skipped sample is simply not used; there is no timeout and no covariance reset.

The noise assigned to the magnetometer is larger than the sensor's own noise.
Magnetometer errors from soft-iron, hard-iron and mounting are *correlated* in
time, but the filter fuses them as if they were white. The extra variance is
an approximate allowance. Repeated observations of a biased direction can
reduce the reported uncertainty while the directional error persists.
The [T10 calibration procedure](../procedures/imu-calibration.md#proposed-t10-comparison-with-kok-and-schön)
addresses the fixed offset, distortion and relative alignment. Residual
uncertainty still needs an independent check.

### 7.4 Barometer

The barometer measures absolute static pressure, which falls with altitude.
The filter does not convert pressure to altitude. It predicts the pressure it
should read from its own position state and corrects the position from the
difference, so the barometer constrains `δp` in the Down direction and, through
the covariance, the vertical velocity.

*The pressure model.* The standard atmosphere gives pressure as a function of
height. Two refinements make it match the real day:

1. **Pad zeroing.** While stationary on the pad, the filter averages the
   difference between the measured pressure and the standard-atmosphere value
   at the pad altitude. That offset absorbs the day's weather and the sensor's
   fixed bias. It is frozen at launch. It cannot correct anything that varies
   with height.
2. **A scale state.** The real pressure profile deviates from the standard
   one in a way that depends on the day's temperature structure. A single
   dimensionless exponent `s` is added to the model:

   ```
   p̂(h) = p_pad · ( p_ISA(h) / p_ISA(pad) ) ^ s
   ```

   With `s = 1` the profile is the standard atmosphere, referenced to the
   measured pad pressure; `s < 1` represents a slower fall of pressure with
   height. `s` is the sixteenth state and has its own variance.

*How it is estimated.* The pressure alone cannot separate "the rocket is higher
than I think" from "the atmosphere is thinner than I think", so `s` is learned
only against an **independent altitude anchor, GNSS**. The pressure update
creates a correlation between position and `s`, and a GNSS position fix then
corrects `s` through that correlation. Learning is allowed only when all of the
following hold: the rocket is off the pad and above 100 m, a pad pressure
average of at least 100 samples exists, and a fresh GNSS fix is available
whose age and reported vertical uncertainty are small. The scale is also
bounded (0.7–1.3) and its rate of change per correction is capped.

*Noise.* The pressure measurement noise combines the sensor noise with an
allowance for the error of the one-parameter profile (about 0.8 m of height).
The pressure gate is a one-dimensional five-sigma test.

When the scale state is disabled the filter falls back to the fixed
standard-atmosphere model with the offset removed from the measurement.

### 7.5 GNSS

GNSS supplies a position fix in the local NED frame, about ten times per
second. It is the only measurement of absolute position, and the only anchor
that does not depend on the atmosphere or the magnetic field. The receiver also
reports its Doppler velocity; the filter fuses it only when
`MEKF.gnss_vel_enabled` is set (off by default, see *Velocity* below).

**Latency.** A fix describes where the rocket was when the receiver sampled it,
which is a short time before it arrives. The filter predicts the position *at
the acquisition time* by stepping its current estimate back along its own
velocity and acceleration:

```
ẑ = p − v·τ + ½·a·τ²          (τ = age of the fix)
```

`H` carries the dependence of that prediction on the attitude, velocity,
position and accelerometer bias errors. The latency itself adds a small amount
of uncertainty that grows with `τ²`. This is an approximation, not a replay of
the filter at the acquisition time, so it is good for short latencies only.

**Freshness.** A receiver that holds its last position between solutions would
repeat the same fix. The filter uses the fix's acquisition timestamp to
recognise a stale fix and never fuses the same epoch twice.

**Correlated error.** A receiver's slow error is not independent from one fix
to the next. Averaging a hundred fixes does not reduce it by a factor of ten.
If the filter treated fixes as independent, it would become overconfident. It
therefore inflates the variance of the slowly varying share of each fix by the
factor that makes a short window of fixes carry the variance of their true
average, so the covariance does not collapse.

**Fault protection.** If a fix's NIS exceeds the configured limit, the whole
correction is rejected, which protects position and every state coupled to it.

**Velocity (review item NAV-20, optional).** With `MEKF.gnss_vel_enabled`
each fresh, valid fix also fuses the receiver velocity. The receiver reports
the velocity a little late (its tracking loop and filter), so the filter
treats it as the velocity at the acquisition time minus `MEKF.gnss_vel_lag`
and predicts it back with its own acceleration, `ẑ = v − a·(τ + lag)`. The
velocity update has its own gate. It shares the position update's per-epoch
budget for accelerometer-bias and pressure-scale steps. Because a precise
velocity ties consecutive fixes together, the slow GNSS error is then averaged
over a longer time, and the correlated-error inflation uses
`MEKF.gnss_vel_correlated_window` (20 s) instead of 3 s. The velocity update
also leaves the position alone (`MEKF.gnss_vel_correct_position = 0`: its gain
rows for position are zeroed, and the Joseph form keeps the covariance
consistent). After the boost outage of the 4 g limit, the filter's
position–velocity correlation would otherwise turn a precise velocity into an
overconfident position. In simulation the
update cut the coast vertical-speed error by a factor of 5–14. An unmodelled
velocity delay of a few hundredths of a second, however, made it worse than no
update. It therefore stays off until the receiver's delay is measured
(procedure T12 in `docs/procedures/imu-calibration.md`).

**What GNSS corrects.** Directly, the position. Through the covariance built up
during prediction, also the velocity, the attitude tilt, and the pressure
scale. Optionally, in flight, a position residual can drive accelerometer-bias
learning, with a bounded rate, a force limit and a gate. That option is off by
default, and the biases are held from the pad.

## 8. What is observable, and when

A state is *observable* in a phase if some combination of the active
measurements and the dynamics lets the filter tell its error apart from the
others. The table below summarises what the filter can and cannot resolve.

| State | Pad | Boost and coast |
|---|---|---|
| Tilt (roll, pitch) | Gravity (accelerometer); magnetometer | Magnetometer; gyro integration; GNSS through the coupling of tilt and velocity during the burn |
| Heading | Magnetometer | Magnetometer; gyro integration |
| Rotation about the magnetic field | Gravity, since it is not along the field | **Gyroscopes only**: the magnetometer cannot see it |
| Velocity, position | Zero-velocity and zero-position updates | GNSS position, barometer pressure |
| Gyroscope bias | Zero-rate update | Frozen from the pad value |
| Accelerometer bias | Gravity update (a single orientation cannot separate bias from gain and alignment errors, so it is an *effective* offset) | Frozen from the pad value |
| Pressure scale | Not estimated | GNSS anchor, above 100 m |

Two consequences follow from this table.

* **The pad phase decides a great deal.** The biases and the starting attitude
  are set there, and they are carried through the flight with only the
  magnetometer and GNSS to help. A better pad calibration directly improves the
  flight.
* **Some errors are structural.** An attitude error about the field direction,
  or an accelerometer bias that is really a gain or alignment error, cannot be
  removed by any of the available sensors. They can only be bounded by good
  calibration and by honest process noise.

## 9. A flight, phase by phase

| Phase | What is running |
|---|---|
| **Power-up** | TRIAD alignment from the first sample sets the attitude (in the default configuration). The barometer starts averaging its pad offset. |
| **Pad** | Prediction plus the stationary updates (zero velocity, zero rate, gravity, zero position, and optionally the rail direction), magnetometer, barometer, GNSS. Biases are learned. Scale is not. |
| **Launch detection** | Specific force above 1.5 g for 0.1 s. The stationary updates pause immediately and stop for good. Biases freeze. |
| **Boost** | Prediction with the process noise inflated by the rotation rate and specific force. Magnetometer, barometer, GNSS. The attitude relies on the gyroscopes to carry the roll about the field. |
| **Coast** | The same updates, with the uncertainty no longer inflated by thrust. The scale state learns the day's pressure profile against GNSS. |
| **Apogee and descent** | The same updates continue. |

## 10. Limits of the design

These are properties of the method and its current tuning, not hidden faults,
but a user of the estimate should know them.

* **Attitude uncertainty depends on direction and calibration.** In the
  [ten thermal-off replays](../reviews/review-issues.md#nav-07-thermal-off-study)
  with uncorrected `stressed` sensors, normalized attitude NEES in coast
  averaged 2.18 perpendicular to the magnetic field and 0.18 along it.
  Relative to the reference of 1, the filter understated the uncertainty in
  the two directions constrained by the magnetometer and overstated it about
  the field axis. A single three-axis mean can hide this difference. Removing
  the simulated magnetic offsets and distortions, including mounting error,
  brought the three-axis mean far below 1. Better accuracy alone does not
  establish that the covariance describes the remaining errors.
* **Correlated errors are fused as white.** Magnetometer errors and, partly,
  GNSS errors are correlated in time. The filter handles them by inflating
  variances, which is an approximation.
* **No accelerometer attitude aiding in flight.** This is deliberate (section
  7.2) and means tilt in flight rests on the gyroscopes, the magnetometer and
  GNSS coupling.
* **Biases are frozen in flight.** Drift of a bias during the flight is
  covered only by the noise margins.
* **The pressure profile has one parameter.** A single exponent approximates
  the real profile. The model allows for the residual with extra noise, and the
  barometer sees ideal static pressure at a point, with no port, dynamic or
  transonic effects, so near Mach 1 the pressure measurement is less trustworthy
  than the model assumes.
* **The covariance transition is first order** by default (`Φ ≈ I + F·Δt`),
  which neglects some cross-coupling terms, notably those between position and
  attitude, over a step.
* **The local frame is treated as inertial** (section 4), and the position
  latency compensation is approximate (section 7.5).
* **GNSS outages.** Without fresh fixes the scale and the position covariance
  grow, and the estimate degrades gracefully but steadily; nothing else in the
  filter anchors absolute position.
