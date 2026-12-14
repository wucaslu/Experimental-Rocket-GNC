# Sensor parameters and alternative parts

Status: desk survey, 2026-12-14. Nothing here was simulated or bench-measured.
It records (1) the parameters the model uses for the fitted sensors, (2) what
their data sheets say about sampling rate, and (3) other parts that could fly
in the same role. It complements the *Sensor additions survey (2026-12-09)* in
the [issue ledger](../reviews/review-issues.md), which ranks sensor *types*
(GNSS velocity, second barometer, ...) rather than parts.

**Source column.** `DS` = read in the data sheet table for this note;
`model` = value in `config/sensors/sensorSettings.m`; `vendor` = vendor product
page or flyer; `2nd` = third-party copy, distributor listing or forum, still to
be checked against the current data sheet. Data-sheet revisions differ (noted
where seen): check the revision you buy.

## Mission envelope that drives the choice

| Quantity | Value | Consequence |
|---|---|---|
| Boost specific force | about 17 g (IREC) | Accelerometer range must exceed ±16 g: ±24 g or ±32 g parts only |
| Roll by burnout | 1000–1400° (SEN-21 study) | Gyro scale-factor error and its temperature coefficient dominate attitude error |
| Peak speed | about Mach 0.94 | Static-port error on the barometer (SEN-06); below GNSS 500 m/s limits |
| GNSS dynamics limit | ≤ 4 g (u-blox airborne) | Fix lost during the boost, recovered in the coast (SEN-05) |
| Sampling in the model | IMU, magnetometer, barometer 50 Hz; GNSS 10 Hz | See the rate notes below |

## 1. Fitted sensors: model parameters

### Gyroscope — Bosch BMI088 (gyro die)

| Parameter | Model value | Source |
|---|---|---|
| Range | ±2000 °/s | model, DS |
| Sensitivity | 16.384 LSB/(°/s) | model, DS |
| White noise density | 0.014 °/s/√Hz | model, DS (rev 1.3 Table 5) |
| Rate random walk (Brown) | 3e-6 rad/s/√s | model; interim, no DS figure (SEN-02) |
| Pink (flicker) | 2 °/h | model; assumption |
| g-sensitivity | 0.1 °/s/g max | model, DS |
| Nonlinearity | 0.05 % FS | model, DS |
| Bias temperature coefficient | 0.015 °/s/K | model, DS rev 1.9 |
| Scale-factor temperature coefficient | 0.03 %/K | model, DS rev 1.9 |
| Output latency | 0 | model |
| Sample period | 0.02 s (50 Hz) | model |

**Data-sheet rates** (register 0x10 `GYRO_BANDWIDTH`, rev 1.3 p. 29), DS:

| ODR [Hz] | 2000 | 2000 | 1000 | 400 | 200 | 200 | 100 | 100 |
|---|---|---|---|---|---|---|---|---|
| Filter bandwidth [Hz] | 532 | 230 | 116 | 47 | 64 | 23 | 32 | 12 |

No 50 Hz setting: a 50 Hz gyro in flight is a decimated ≥ 100 Hz stream. Read at
50 Hz, the 32 Hz filter lets content above 25 Hz alias; the 12 Hz filter does not
but adds delay. Bosch AN006 gives a synchronized-data latency of 1.5 ms at
2 kHz, 2.5 ms at 1 kHz and 7 ms at 400 Hz (vendor). The model's white variance
PSD²/(2·Ts) assumes a 25 Hz noise bandwidth; the real one is the filter's
(SEN-16).

### Accelerometer — Bosch BMI088 (accel die)

| Parameter | Model value | Source |
|---|---|---|
| Range | ±24 g | model, DS |
| Sensitivity | 1365 LSB/g | model, DS |
| White noise density | 160 / 160 / 190 µg/√Hz (X/Y/Z) at ±3 g | model, DS (rev 1.3 Table 4) |
| Pink | 0.1 mg | model; assumption |
| Nonlinearity | 0.5 % FS | model, DS |
| Bias temperature coefficient | 0.2 mg/K | model, DS rev 1.9 |
| Scale-factor temperature coefficient | 0.002 %/K | model, DS rev 1.9 |
| Sample period | 0.02 s (50 Hz) | model |

**Data-sheet rates** (`ACC_CONF`, rev 1.3 Table 8), DS — 3 dB cut-off:

| ODR [Hz] | 12.5 | 25 | 50 | 100 (reset) | 200 | 400 | 800 | 1600 |
|---|---|---|---|---|---|---|---|---|
| Normal | 5 | 10 | 20 | 40 | 80 | 145 | 230 (z 200) | 280 (z 245) |
| OSR2 | 2 | 5 | 9 | 19 | 38 | 75 | 140 | 234 (z 215) |
| OSR4 | 1 | 3 | 5 | 10 | 20 | 40 | 80 | 145 |

(The bandwidth column is shifted one row in the text extracted from the PDF;
this order matches the 5–280 Hz range in the specification table.) 50 Hz is a
native accelerometer rate.

### Magnetometer — ST LIS3MDL

| Parameter | Model value | Source |
|---|---|---|
| Range | ±16 gauss | model, DS |
| Sensitivity | 1711 LSB/gauss (±16 G) | model, DS |
| RMS noise | 3.2 / 3.2 / 4.1 mgauss (X/Y/Z), ±12 G, ultra-high-performance | model, DS (rev 6) |
| Nonlinearity | 0.12 % FS | model, DS |
| Hard/soft iron | per profile (SEN-22, test T10) | model |
| Sample period | 0.02 s (50 Hz) | model |

**Data-sheet rates** (rev 6 Tables 20 and 22), DS: 0.625, 1.25, 2.5, 5, 10, 20,
40, 80 Hz; with `FAST_ODR` the maximum is 155 Hz (ultra-high performance),
300 Hz (high), 560 Hz (medium), 1000 Hz (low power). No 50 Hz: at 50 Hz reads a
40 Hz stream repeats about every fifth sample, an 80 Hz stream skips samples.
The noise table does not state its ODR. **ST lists the LIS3MDL as obsolete**
and recommends the LIS2MDL (vendor).

### Barometer — TE MS5611-01BA03

| Parameter | Model value | Source |
|---|---|---|
| Range | 10–1200 mbar | model, DS |
| White noise | 1.2 Pa RMS (0.012 mbar, OSR 4096) | model, DS (older revision) |
| Pink | 5 Pa | model; assumption |
| Bias | 50 Pa | model |
| Thermal residual | 250/105 Pa/K | model; assumption from DS error band |
| Output quantization | 1 Pa (0.01 mbar) | model, DS |
| Delay | 0 (pneumatic lag open: SEN-19) | model |
| Sample period | 0.02 s (50 Hz) | model |

**Data-sheet conversion time**: OSR 4096 = 7.40 / 8.22 / 9.04 ms
(min/typ/max), DS (2017 revision). Pressure (D1) and temperature (D2) are
separate conversions, so a full pair at OSR 4096 takes about 16–18 ms: about
50 Hz at most, more only if temperature is read less often. Lower OSR is faster
and noisier (for the sibling MS5607: 0.024 / 0.036 / 0.130 mbar RMS at OSR
4096 / 2048 / 256, DS search excerpt).

### GNSS — u-blox MAX-M10S

| Parameter | Model value | Source |
|---|---|---|
| Update rate | 10 Hz | model |
| Horizontal accuracy | 1.5 m CEP | model, DS |
| White position noise | 0.75 / 0.75 / 1.50 m (N/E/D) | model |
| Correlated error | Gauss–Markov, τ = 60 s | model (NAV-12) |
| Multipath | 0.5 / 0.5 / 1.0 m, τ = 5 s, decays over 50 m | model |
| Velocity noise | 0.05 m/s | model, DS (static) |
| Limits | 4 g, 80 000 m, 500 m/s | model, DS |
| Max age / reacquisition | 0.30 s / 1 s | model |

**Data-sheet rates** (R06, maximum navigation update rate), vendor/DS search:

| Constellations | Default [Hz] | High-performance [Hz] |
|---|---|---|
| GPS + Galileo | 10 | 20 |
| GPS + Galileo + GLONASS | 6 | 16 |
| GPS + Galileo + BeiDou B1I (factory default) | 3 | 12 |
| GPS + Galileo + BeiDou B1C | 8 | 16 |
| GPS + Galileo + BeiDou B1C + GLONASS | 4 | 10 |
| Single constellation | 18 | 25 |

The model's 10 Hz needs the receiver set to GPS + Galileo; the factory set gives
3 Hz. Older revisions (R02) list 10 Hz for every multi-constellation mode.

## 2. Alternative parts

### IMU (gyro + accelerometer)

| Part | Accel range | Gyro range | Accel noise | Gyro noise | Max ODR | Fit for this mission | Source |
|---|---|---|---|---|---|---|---|
| **BMI088** (fitted) | ±24 g | ±2000 °/s | 160–190 µg/√Hz | 0.014 °/s/√Hz | 1.6 kHz acc, 2 kHz gyro | Baseline | DS |
| TDK ICM-45686 | ±32 g | ±4000 °/s | 70–110 µg/√Hz (FSR dependent) | 3.8 mdps/√Hz | 6.4 kHz (driver docs); flyer claims 32 kHz | Range and noise both better than BMI088; ODR claim to check | vendor, 2nd |
| ST LSM6DSO32 | ±32 g | ±2000 °/s | not found | not found | 6.66 kHz (ST family, to check) | Range covers the boost; get noise from DS | vendor |
| TDK ICM-42688-P | ±16 g | ±2000 °/s | 65 (X/Y) / 70 (Z) µg/√Hz | 2.8 mdps/√Hz | 32 kHz | **Saturates in a 17 g boost**; good as low-g partner or second IMU | vendor, DS search |
| TDK MPU-9250 (EOL) | ±16 g | ±2000 °/s | 300 µg/√Hz (low-noise mode) | 0.01 °/s/√Hz | 8 kHz gyro, 4 kHz acc | **Saturates in a 17 g boost**; gyro ZRO ±30 °/s over −40…85 °C, scale factor ±4 % over temperature, zero-g ±60 mg and ±1.5 mg/°C (BMI088: 0.2 mg/K); AK8963 magnetometer 0.6 µT/LSB at 14 bit (0.15 µT at 16 bit), 8 Hz repetition in the PS current table; not for new designs | DS (PS-MPU-9250A-01 rev 1.1) |
| ADI ADIS16470 | ±40 g | ±2000 °/s | VRW 0.037 m/s/√h (2nd) | in-run bias 8 °/h; ARW 0.34 °/√h (2nd) | 2 kSPS (2nd) | Factory-calibrated over temperature: removes most of the SEN-21 gyro scale-factor problem; larger, costlier | DS search, 2nd |

### High-g accelerometer (SEN-27, SEN-28: shocks, landing)

| Part | Range | Noise | ODR | Source |
|---|---|---|---|---|
| ADI ADXL375 | ±200 g | 5 mg/√Hz | 0.1–3200 Hz | DS (Japanese copy) |
| ST H3LIS331DL | ±100 / 200 / 400 g | not found | 50, 100, 400, 1000 Hz (±10 % oscillator) | DS search |

Too coarse for navigation in the ascent; useful only paired with a low-g IMU.

### Magnetometer

| Part | Noise | Max ODR | Notes | Source |
|---|---|---|---|---|
| **LIS3MDL** (fitted) | 3.2–4.1 mgauss RMS (320–410 nT) | 80 Hz, 155 Hz with FAST_ODR (UHP) | Obsolete | DS |
| ST LIS2MDL | ≈1.5 mgauss resolution (2nd) | 100 Hz | ST's replacement for LIS3MDL | 2nd, vendor |
| memsic MMC5983MA | 0.4 mgauss RMS (≈40 nT) | 1000 Hz | 18-bit; set/reset degaussing | 2nd (SparkFun) |
| Bosch BMM350 | 190 nT RMS (X/Y), 450 nT (Z) | 400 Hz | 200 µA at 100 Hz | vendor |
| PNI RM3100 | 15 / 20 / 30 nT at cycle count 200 / 100 / 50 | 147 / 284 / 534 Hz (3-axis) | Magneto-inductive; low noise, larger | 2nd (manual copies) |

Every alternative is 8–25 times quieter than the LIS3MDL. Whether that helps
depends on hard/soft iron and current-induced fields (SEN-22, T11), which
usually dominate on a rocket avionics bay.

### Barometer

| Part | RMS noise | Rate | Notes | Source |
|---|---|---|---|---|
| **MS5611** (fitted) | 1.2 Pa (OSR 4096) | ≤ ~50 Hz P+T pairs | Flight heritage | DS |
| TE MS5607 | 2.4 Pa (OSR 4096) | same timing as MS5611 | Twice the noise; same family | DS search |
| Bosch BMP581 | 0.08 Pa (vendor) or 0.21 Pa (high-resolution OSR) | up to 480 Hz continuous | TCO ±0.5 Pa/K; FIFO | vendor |
| Bosch BMP390 | 0.02 Pa quoted on a forum, conflicts with Bosch's "BMP581 80 % lower" claim | — | FIFO | 2nd |
| Infineon DPS310 | ±0.2 Pa precision (0.002 hPa; one revision says 0.005 hPa) | 27.6 ms at standard 16× | FIFO | DS search |

Sensor noise is already small next to the static-port error (SEN-06) and the
atmosphere model; a second or third barometer for the apogee vote (SEN-30,
decision 20) adds more than a quieter one.

### GNSS receiver

| Part | Max update rate | Dynamics limits | Notes | Source |
|---|---|---|---|---|
| **MAX-M10S** (fitted) | 3–20 Hz multi-GNSS (see table above), 25 Hz single | 4 g, 500 m/s | Low power | DS |
| u-blox NEO-M9N | up to 25 Hz (4 concurrent GNSS) | not found | Higher rate with all constellations | vendor |
| u-blox ZED-F9P | 20 Hz RTK, up to 25 Hz PVT (2nd) | 4 g, 500 m/s, 50 000 m | Dual band L1/L2: less multipath and ionospheric error; RTK needs a base link | DS search |

All civilian u-blox parts share the 4 g airborne limit, so none keeps the fix
through the boost. A faster GNSS update matters less than adding the GNSS
velocity update (NAV-20).

## 3. Reading

- **Rates.** No fitted sensor really samples at the model's common 50 Hz except
  the accelerometer: gyro ≥ 100 Hz, magnetometer 40/80 Hz, barometer ≤ ~50 Hz,
  GNSS 3–20 Hz depending on constellations. The filter needs per-sensor
  fresh flags (as GNSS already has) before rates are made realistic.
- **Biggest hardware lever.** Gyro scale-factor stability over temperature
  (SEN-21), not white noise. A temperature-calibrated IMU (ADIS16470 class) or a
  gyro calibration at the flight temperature addresses it; a quieter consumer
  IMU does not.
- **Range.** ±16 g IMUs (ICM-42688-P and similar) saturate in the IREC boost;
  keep ±24 g or ±32 g.
- **Obsolescence.** The LIS3MDL is obsolete; the LIS2MDL, MMC5983MA or BMM350
  are the drop-in candidates. A change of magnetometer needs a new T10
  calibration and new noise values in `sensorSettings.m`.

## Sources

- [Bosch Sensortec, BMI088 data sheet rev 1.3](https://cdn.sparkfun.com/assets/c/c/e/4/7/BMI088_Datasheet.pdf); [Bosch AN006](https://www.bosch-sensortec.com/media/boschsensortec/downloads/application_notes_1/bst-mis-an006.pdf)
- [ST, LIS3MDL data sheet rev 6](https://www.espruino.com/datasheets/LIS3MDL.pdf); [ST LIS3MDL product page](https://www.st.com/en/mems-and-sensors/lis3mdl.html)
- [TE, MS5611-01BA03 data sheet](https://www.zoro.com/static/cms/enhanced_pdf/Waldom%20Electronics_productxxMS561101BA03xx50.datasheetxxf0f6a4.pdf); [TE, MS5607-02BA03 data sheet](https://pages.hmc.edu/spjut/AdvRoc/PDF/MS5607-02BA03DataSheet.pdf)
- [u-blox, MAX-M10S data sheet](https://content.u-blox.com/sites/default/files/MAX-M10S_DataSheet_UBX-20035208.pdf); [u-blox PCN UBX-23006557](https://shop.richardsonrfpd.com/docs/rfpd/u-blox_PCN_UBX-23006557.pdf)
- [TDK, ICM-45686](https://www.invensense.tdk.com/en-us/products/6-axis/icm-45686); [Zephyr ICM-45686 driver](https://docs.zephyrproject.org/latest/doxygen/html/group__icm45686__interface.html); [TDK, ICM-42688-P](https://invensense.tdk.com/products/icm-42688-p/)
- [ST, LSM6DSO32](https://st.com/en/mems-and-sensors/lsm6dso32.html)
- [TDK, MPU-9250 Product Specification rev 1.1](https://xdevs.com/doc/TDK/MPU-9250_Rev_1.1.pdf); [TDK MPU-9250 status (EOL)](https://invensense.tdk.com/?p=6841)
- [ADI, ADIS16470](https://www.analog.com/en/products/adis16470.html); [ADI, ADXL375](https://www.analog.com/en/products/adxl375.html); [ST, H3LIS331DL](https://www.st.com/en/mems-and-sensors/h3lis331dl.html)
- [SparkFun, MMC5983MA](https://www.sparkfun.com/sparkfun-micro-magnetometer-mmc5983ma-qwiic.html); [Bosch, BMM350 flyer](https://www.bosch-sensortec.com/media/boschsensortec/downloads/product_flyer/bst-bmm350-fl000.pdf); [PNI RM3100 manual copy](https://www.manualsdir.com/manuals/373154/pni-rm3100-sensor-suite.html?page=6); [ST, AN5069 LIS2MDL](https://www.st.com/resource/en/application_note/an5069-lis2mdl-ultralowpower-highperformance-3axis-magnetometer-stmicroelectronics.pdf)
- [Bosch, BMP581 announcement](https://www.bosch-sensortec.com/news/bosch-barometic-sensor-bmp581.html); [Infineon, DPS310 data sheet](https://www.farnell.com/datasheets/2917211.pdf)
- [u-blox, NEO-M9N product summary](https://content.u-blox.com/sites/default/files/NEO-M9N_ProductSummary_UBX-19027207.pdf); [u-blox, ZED-F9P data sheet](https://www.mouser.com/datasheet/2/813/ZED_F9P_Data_Sheet-2489427.pdf)
