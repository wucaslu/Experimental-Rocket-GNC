%% Test simple automatic airbrake guidance with an adjustable AGL target.
rocketNavigationDir = fileparts(mfilename('fullpath'));
addpath(fullfile(rocketNavigationDir,'RocketPlant'));
run(fullfile(rocketNavigationDir,'rocketPlantMain.m'));
if ~bdIsLoaded('NavigationRocketPlant'), open_system('NavigationRocketPlant'); end

% Edit this value for another target. SimulationInput preserves saved model
% settings. Airbrake settings define the velocity gates, gain and level rate.
airbrakeTargetAGLM = 3000;
targetPath = Simulink.ID.getFullName('NavigationRocketPlant:1649');
enabledPath = Simulink.ID.getFullName('NavigationRocketPlant:1675');
in = Simulink.SimulationInput('NavigationRocketPlant');
in = in.setBlockParameter(targetPath,'Value',num2str(airbrakeTargetAGLM,17));
in = in.setBlockParameter(enabledPath,'Value','1');
% This example tests adjustable target feedback, so select the retained
% predictor after InitFcn rebuilds the current benchmark configuration.
airbrakeInitialize=sprintf('run(''%s''); Airbrake.ControlLawMode=0;', ...
    strrep(fullfile(rocketNavigationDir,'rocketPlantMain.m'),'''',''''''));
in = in.setModelParameter('LoadExternalInput','off','StopTime','350', ...
    'InitFcn',airbrakeInitialize);
out = sim(in);

airbrakeResultsDirectory = fullfile(rocketNavigationDir,'RocketPlant', ...
    'validation','airbrake-example');
if ~isfolder(airbrakeResultsDirectory), mkdir(airbrakeResultsDirectory); end
airbrakeState = out.RocketPlantState.Data;
airbrakeTime = out.RocketPlantState.Time;
airbrakeLog = out.AirbrakeControl.Data;
[airbrakeApogeeAGLM,airbrakePeakIndex] = max(-airbrakeState(:,3));
airbrakeSummary = struct('ControlMode','Automatic proportional airbrake', ...
    'Feedback','Navigation estimates and measured IMU coast detection', ...
    'LookupSpeed','Environment CM air-relative speed from truth velocity minus total wind', ...
    'ControlLookupSpeed','Navigation ground speed; onboard zero-wind estimate', ...
    'TargetApogeeAGLM',airbrakeTargetAGLM, ...
    'ActualApogeeAGLM',airbrakeApogeeAGLM, ...
    'ApogeeErrorM',airbrakeApogeeAGLM-airbrakeTargetAGLM, ...
    'ApogeeSampleTimeS',airbrakeTime(airbrakePeakIndex), ...
    'MaximumDeploymentLevel',max(airbrakeLog(:,11)), ...
    'StartUpSpeedThresholdMps',Airbrake.MaxUpVelocity, ...
    'StartMachThreshold',Airbrake.MaxMach, ...
    'StopDownSpeedMps',Airbrake.StopDownSpeed);
save(fullfile(airbrakeResultsDirectory,'simulation.mat'), ...
    'out','Rocket','Weather','CdLookup','Airbrake','airbrakeSummary');
airbrakeSummaryFile = fopen(fullfile(airbrakeResultsDirectory,'summary.json'),'w');
assert(airbrakeSummaryFile>=0,'Could not open the airbrake example summary.');
fprintf(airbrakeSummaryFile,'%s\n',jsonencode(airbrakeSummary,'PrettyPrint',true));
fclose(airbrakeSummaryFile);

airbrakeFigure = figure('Color','white','Name','Simple airbrake guidance');
tiledlayout(airbrakeFigure,3,1,'TileSpacing','compact');
nexttile;
plot(airbrakeTime,-airbrakeState(:,3)); hold on;
yline(airbrakeTargetAGLM,'--'); grid on; ylabel('Height AGL (m)');
legend('Rocket truth','Target','Location','best');
nexttile;
plot(out.AirbrakeControl.Time,airbrakeLog(:,10:11));
grid on; ylabel('Deployment level'); ylim([0 1.05]);
legend('Actuator target','Actual','Location','best');
nexttile;
plot(out.AirbrakeControl.Time,airbrakeLog(:,2)); hold on;
if isfinite(Airbrake.MaxUpVelocity), yline(Airbrake.MaxUpVelocity,'--'); end
yline(-Airbrake.StopDownSpeed,'--');
grid on; ylabel('Upward velocity (m/s)'); xlabel('Simulation time (s)');
if isfinite(Airbrake.MaxUpVelocity)
    legend('Navigation','Start speed limit','Stop speed','Location','best');
else
    legend('Navigation','Stop speed','Location','best');
end
exportgraphics(airbrakeFigure,fullfile(airbrakeResultsDirectory,'airbrake.png'), ...
    'Resolution',160);
disp(airbrakeSummary);
