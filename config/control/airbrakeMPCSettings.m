function MPC = airbrakeMPCSettings()
%AIRBRAKEMPCSETTINGS Fixed-size, constrained onboard airbrake MPC settings.
% MPC = AIRBRAKEMPCSETTINGS() returns numeric configuration; it does not
% change a workspace, a model or any persistent memory. Height targets are
% metres ABOVE LAUNCH and remain an independent controller input.
%
% The 32 prediction intervals are [ControllerPeriod, PredictionStep, ...].
% Six piecewise-constant deployment rates occupy BlockLengths intervals,
% giving a 15.6 s horizon at the defaults. The final ascending state uses a
% constant-density/constant-Cd analytical coast tail. The terminal forecast
% is an onboard approximation, not a truth or forecast-weather input.
% Rate and cumulative deployment bounds are hard constraints in a six-
% variable QP. Two successive linearizations and at most 40 active-set
% iterations per QP bound the numerical work. Convergence must be checked;
% this iteration budget does not guarantee a target-processor deadline.
MPC.DefaultTargetAGL = 3000;
MPC.ControllerPeriod = 0.1;       % command update period [s]
MPC.PredictionStep = 0.5;         % intervals 2..32 [s]
MPC.PredictionNodes = 32;         % fixed allocation; structural setting
MPC.BlockLengths = [1;3;4;6;8;10]; % six fixed rate blocks; sum = 32
MPC.MaxDeploymentRate = 0.2;      % actuator deployment/retraction [1/s]
MPC.TerminalHeightTolerance = 10; % terminal apogee error scale [m]
MPC.RateTolerance = 0.2;          % rate-effort scale [1/s]
MPC.RateWeight = 0.02;            % integral normalized rate penalty
MPC.RateChangeWeight = 0.005;     % normalized adjacent-block rate penalty
MPC.RateJacobianStep = 0.005;     % whole-forecast rate secant [1/s]
% A .005 secant reduces float32 derivative noise at kilometre altitudes;
% .002/.005/.01 MATLAB/C comparisons are retained in airbrake-mpc-v1.
MPC.SequentialIterations = 2;    % maximum sequential QP linearizations
MPC.MaxQPIterations = 40;         % maximum active-set iterations per QP
MPC.BacktrackingSteps = 4;        % finite nonlinear objective checks
MPC.ConstraintTolerance = 1e-5; % normalized linear constraint tolerance
MPC.StepTolerance = 1e-6;        % retained metadata; KWIK does not use this field
MPC.OptimalityTolerance = 1e-4;  % relative stationarity/dual tolerance
MPC.Regularization = 1e-6;       % strictly positive QP Hessian floor
MPC.ReachabilityTolerance = 0.1; % approximate peak-envelope tolerance [m]
end
