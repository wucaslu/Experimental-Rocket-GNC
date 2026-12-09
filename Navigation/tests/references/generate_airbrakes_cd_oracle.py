"""Generate the RocketPy oracle of the Calisto airbrake drag increment, read by
Navigation/tests/checkRocketAirbrakesCd.m (nativeOracleInsideAndOutsideDataRange).

Run from the repository root with the project's RocketPy environment:

    .rp-env\\Scripts\\python.exe -I Navigation\\tests\\references\\generate_airbrakes_cd_oracle.py

RocketPy 1.13.0 builds AirBrakes.drag_coefficient as a 2-D Function of
(deployment level, Mach) from the CSV (rocket/aero_surface/air_brakes.py);
for scattered 2-D data its default is Shepard interpolation with natural
extrapolation. Flight adds that value only while the deployment level is
above zero (simulation/flight.py, `if air_brakes.deployment_level > 0`), so
the column raw_added_cd is the Function value and the check multiplies it by
(level > 0). The queries cover source nodes, points between them, and Mach
numbers beyond the table (it ends at Mach 1.1). Levels stay within [0, 1],
the range that both RocketPy (clamp=True) and the MATLAB lookup allow.

Outputs: calisto-airbrakes-cd-oracle.csv (level, mach, raw_added_cd) and
calisto-airbrakes-cd-oracle.meta.json (versions, input SHA-256, query design).
"""

import hashlib
import importlib.metadata as metadata
import json
import platform
from datetime import datetime, timezone
from pathlib import Path

import numpy as np
from rocketpy import Function

HERE = Path(__file__).resolve().parent
NAVIGATION = HERE.parent.parent
SOURCE = NAVIGATION / "settings" / "rocketpy_calisto" / "air_brakes_cd.csv"
OUTPUT = HERE / "calisto-airbrakes-cd-oracle.csv"
META = HERE / "calisto-airbrakes-cd-oracle.meta.json"

LEVELS = [0.0, 0.05, 0.1, 0.25, 0.37, 0.5, 0.73, 0.9, 1.0]
MACH = [0.0, 0.05, 0.3, 0.43, 0.77, 0.95, 1.1, 1.2, 1.35, 1.5, 2.0]
RANDOM_SEED = 20261209
RANDOM_COUNT = 40  # level uniform on [0, 1], Mach uniform on [0, 1.6]


def main():
    # Same construction as AirBrakes.__init__ in RocketPy 1.13.0.
    cd = Function(
        str(SOURCE), inputs=["Deployment Level", "Mach"], outputs="Drag Coefficient"
    )
    grid = [(level, mach) for level in LEVELS for mach in MACH]
    rng = np.random.default_rng(RANDOM_SEED)
    scattered = [
        (float(level), float(mach))
        for level, mach in zip(
            rng.uniform(0.0, 1.0, RANDOM_COUNT), rng.uniform(0.0, 1.6, RANDOM_COUNT)
        )
    ]
    rows = []
    for level, mach in grid + scattered:
        # Flight calls get_value_opt(deployment_level, free_stream_mach).
        rows.append((level, mach, float(cd.get_value_opt(level, mach))))
    with OUTPUT.open("w", encoding="utf-8", newline="\n") as handle:
        handle.write("level,mach,raw_added_cd\n")
        for level, mach, value in rows:
            handle.write(f"{level!r},{mach!r},{value!r}\n")
    meta = {
        "description": (
            "RocketPy AirBrakes drag-coefficient oracle for the Calisto "
            "air_brakes_cd.csv; read by Navigation/tests/checkRocketAirbrakesCd.m."
        ),
        "generator": "Navigation/tests/references/generate_airbrakes_cd_oracle.py",
        "created_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "software": {
            "python": platform.python_version(),
            "rocketpy": metadata.version("rocketpy"),
            "numpy": metadata.version("numpy"),
        },
        "inputs": {
            str(SOURCE.relative_to(NAVIGATION)).replace("\\", "/"): hashlib.sha256(
                SOURCE.read_bytes()
            ).hexdigest()
        },
        "rocketpy_function": {
            "interpolation": cd.__interpolation__,
            "extrapolation": cd.__extrapolation__,
        },
        "queries": {
            "grid_levels": LEVELS,
            "grid_mach": MACH,
            "random_seed": RANDOM_SEED,
            "random_count": RANDOM_COUNT,
            "random_ranges": {"level": [0.0, 1.0], "mach": [0.0, 1.6]},
            "rows": len(rows),
        },
        "output_sha256": hashlib.sha256(OUTPUT.read_bytes()).hexdigest(),
    }
    META.write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {OUTPUT} ({len(rows)} rows) and {META.name}")
    print(f"interpolation {cd.__interpolation__}, extrapolation {cd.__extrapolation__}")


if __name__ == "__main__":
    main()
