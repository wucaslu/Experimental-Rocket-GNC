"""Generate the RocketPy mass-property reference for the IREC rocket with the
Mandioca motor, read by Navigation/tests/checkIrecConfiguration.m.

Run from the repository root with the project's RocketPy environment:

    .rp-env\\Scripts\\python.exe -I Navigation\\tests\\references\\generate_irec_motor_reference.py

Inputs are the tracked files in Navigation/settings/mandioca_2024 and the
component values that Navigation/settings/rocketIrecParameters.m declares.
The output, irec-mandioca-motor-reference.json, records the RocketPy, NumPy
and SciPy versions and the SHA-256 of every input file.

Quantities (RocketPy 1.13.0 definitions):
- Rocket.I_11/I_22/I_33 are about the rocket's center of dry mass
  (rocket/rocket.py, evaluate_inertias); the values about the current center
  of mass follow from the parallel-axis theorem with the total mass.
- Positions use RocketPy's nose-to-tail rocket axis; the output gives them as
  body Z, noseward from the dry center of mass, as the MATLAB plant does.
"""

import hashlib
import importlib.metadata as metadata
import json
import platform
from datetime import datetime, timezone
from pathlib import Path

from rocketpy import Rocket, SolidMotor

HERE = Path(__file__).resolve().parent
NAVIGATION = HERE.parent.parent
ASSETS = NAVIGATION / "settings" / "mandioca_2024"
THRUST_FILE = ASSETS / "mandioca_2024.csv"
DRAG_FILE = ASSETS / "CD_Superatualizado.csv"
OUTPUT = HERE / "irec-mandioca-motor-reference.json"

# Component values, written as in rocketIrecParameters.m.
AIRFRAME_MASS = 24.159
AIRFRAME_INERTIA = (13.7013, 13.7016, 0.1159)
DRY_CENTER_SOURCE = 1.7419  # nose-to-tail rocket axis [m]
MOTOR_POSITION_SOURCE = 2.8777
BODY_RADIUS = 0.0858
MOTOR = dict(
    dry_mass=0,
    dry_inertia=(0, 0, 0),
    nozzle_radius=65 / 2000,
    grain_number=5,
    grain_density=1750.54,
    grain_outer_radius=94 / 2000,
    grain_initial_inner_radius=31.75 / 2000,
    grain_initial_height=15.135 / 100,
    grain_separation=0.009,
    grains_center_of_mass_position=0.532,
    center_of_dry_mass_position=0,
    nozzle_position=0,
    throat_radius=0.011,
    interpolation_method="linear",
    coordinate_system_orientation="nozzle_to_combustion_chamber",
)
# burn_time None keeps the whole record (to 4.301 s); 3.99 s is the burn the
# MATLAB preset uses (RocketPy clips the curve and adds a sample at 3.99 s).
VARIANTS = {"burn_3_99_s": 3.99, "full_record": None}


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build(burn_time):
    motor = SolidMotor(thrust_source=str(THRUST_FILE), burn_time=burn_time, **MOTOR)
    rocket = Rocket(
        radius=BODY_RADIUS,
        mass=AIRFRAME_MASS,
        inertia=AIRFRAME_INERTIA,
        power_off_drag=str(DRAG_FILE),
        power_on_drag=str(DRAG_FILE),
        center_of_mass_without_motor=DRY_CENTER_SOURCE,
        coordinate_system_orientation="nose_to_tail",
    )
    rocket.add_motor(motor, position=MOTOR_POSITION_SOURCE)
    return motor, rocket


def state(motor, rocket, t):
    dry_center = rocket.center_of_dry_mass_position
    cm = rocket.center_of_mass(t)
    mass = rocket.total_mass(t)
    offset = cm - dry_center
    about_dry = [rocket.I_11(t), rocket.I_22(t), rocket.I_33(t)]
    about_current = [
        about_dry[0] - mass * offset**2,
        about_dry[1] - mass * offset**2,
        about_dry[2],
    ]
    return {
        "time_s": t,
        "total_mass_kg": mass,
        "propellant_mass_kg": motor.propellant_mass(t),
        "rocket_cm_source_m": cm,
        "rocket_cm_z_noseward_from_dry_cm_m": dry_center - cm,
        "rocket_I11_about_dry_cm_kg_m2": about_dry[0],
        "rocket_I22_about_dry_cm_kg_m2": about_dry[1],
        "rocket_I33_about_dry_cm_kg_m2": about_dry[2],
        "rocket_I11_about_current_cm_kg_m2": about_current[0],
        "rocket_I22_about_current_cm_kg_m2": about_current[1],
        "rocket_I33_about_current_cm_kg_m2": about_current[2],
        "thrust_n": motor.thrust(t),
        "motor_mass_flow_kg_s": motor.total_mass_flow_rate(t),
    }


def main():
    variants = {}
    for name, burn_time in VARIANTS.items():
        motor, rocket = build(burn_time)
        start, end = motor.burn_time
        variants[name] = {
            "burn_time_s": [start, end],
            "impulse_ns": motor.total_impulse,
            "propellant_initial_mass_kg": motor.propellant_initial_mass,
            "exhaust_velocity_mps": motor.exhaust_velocity(start),
            "rocket_center_of_dry_mass_source_m": rocket.center_of_dry_mass_position,
            "initial": state(motor, rocket, start),
            "final": state(motor, rocket, end),
        }
    document = {
        "description": (
            "RocketPy mass properties of the IREC rocket with the Mandioca "
            "solid motor; read by Navigation/tests/checkIrecConfiguration.m."
        ),
        "generator": "Navigation/tests/references/generate_irec_motor_reference.py",
        "created_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "software": {
            "python": platform.python_version(),
            "rocketpy": metadata.version("rocketpy"),
            "numpy": metadata.version("numpy"),
            "scipy": metadata.version("scipy"),
        },
        "inputs": {
            str(p.relative_to(NAVIGATION)).replace("\\", "/"): sha256(p)
            for p in (THRUST_FILE, DRAG_FILE)
        },
        "configuration": {
            "airframe_mass_kg": AIRFRAME_MASS,
            "airframe_inertia_about_its_cm_kg_m2": list(AIRFRAME_INERTIA),
            "airframe_cm_source_m": DRY_CENTER_SOURCE,
            "motor_position_source_m": MOTOR_POSITION_SOURCE,
            "rocket_radius_m": BODY_RADIUS,
            "rocket_axis": "nose_to_tail",
            "motor": {k: (list(v) if isinstance(v, tuple) else v) for k, v in MOTOR.items()},
            "inertia_note": "about_dry_cm = RocketPy Rocket.I_ii; about_current_cm = about_dry_cm - M*(cm - dry_cm)^2 for I11 and I22",
        },
        "variants": variants,
    }
    OUTPUT.write_text(json.dumps(document, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUTPUT}")
    for name, v in variants.items():
        i = v["initial"]
        print(
            f"{name}: burn {v['burn_time_s']}, impulse {v['impulse_ns']:.9f} N s, "
            f"wet {i['total_mass_kg']:.12f} kg, final {v['final']['total_mass_kg']:.12f} kg"
        )


if __name__ == "__main__":
    main()
