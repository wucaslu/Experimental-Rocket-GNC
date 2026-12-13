# Installation and dependencies

- **MATLAB R2025b** with **Simulink**. The project was developed and verified
  on R2025b under Windows 11; other releases are untested.
- **MPC Toolbox**, only for `Airbrake.ControlLawMode = 4` (the MPC law uses
  its code-generating QP solver). Other toolboxes have not been audited, so a
  missing-function error elsewhere is worth reporting.
- No Parallel Computing Toolbox is needed. The Monte Carlo runner is serial.
- Network access is needed only for live forecast weather
  (`RocketWeatherSource = 'forecast'`, Open-Meteo) and to freeze new weather
  snapshots. The default weather and the frozen real days
  (`RocketWeatherSource = 'snapshot'`) are archived locally.
- **Optional:** a Python 3.12 virtual environment with RocketPy 1.13.0 and
  SciPy, used only to build independent reference results and to read `.mat`
  files from Python. It is git-ignored, so create it yourself:

```powershell
python -m venv .rp-env
.rp-env\Scripts\python.exe -m pip install rocketpy==1.13.0 scipy
```

Run `setupRocketGNC` from the repository root once per MATLAB session, including batch sessions. It sets up the MATLAB path and directs Simulink output to `build/`. Use a fresh MATLAB session to avoid carrying over configuration variables.
