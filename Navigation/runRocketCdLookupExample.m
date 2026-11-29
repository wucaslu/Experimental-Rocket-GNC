%% Use the editable CSV Cd table with automatic Navigation-based airbrakes.
rocketNavigationDir = fileparts(mfilename('fullpath'));
addpath(fullfile(rocketNavigationDir,'RocketPlant'));
run(fullfile(rocketNavigationDir,'rocketPlantMain.m'));
if ~bdIsLoaded('NavigationRocketPlant'), open_system('NavigationRocketPlant'); end

% rocketPlantMain loads CdLookupFile: by default headerless Level/Mach/total-Cd
% from ABCanario.csv. RocketCdLookupSource='scenario' restores legacy velocity
% or RocketPy incremental calibration. Flight_enable
% infers coast from measured IMU and Navigation estimates. Environment queries
% physical Cd from actual actuator deployment and true velocity minus total
% wind. The separate onboard lookup uses estimated ground speed; it is logged
% as ControlCdLookup and does not drive rocket dynamics. Both tables stay
% active. Zero deployment retains nominal drag; the published lookup adds
% zero incremental Cd, while legacy sources return their absolute Cd column.
in = Simulink.SimulationInput('NavigationRocketPlant');
enabledPath = Simulink.ID.getFullName('NavigationRocketPlant:1675');
in = in.setBlockParameter(enabledPath,'Value','1');
in = in.setModelParameter('LoadExternalInput','off','StopTime','350');
out = sim(in);

cdLookupResultsDirectory = fullfile(rocketNavigationDir,'RocketPlant','validation', ...
    'cd-lookup-v3','automatic-control');
if ~isfolder(cdLookupResultsDirectory), mkdir(cdLookupResultsDirectory); end
[cdLookupApogee,cdLookupApogeeIndex] = max(-out.RocketPlantState.Data(:,3));
rocketSummary = struct('ControlLawMode',Airbrake.ControlLawMode, ...
    'CdLookupSource',CdLookupFile, ...
    'LookupSpeed','Environment CM air-relative speed from truth velocity minus total wind', ...
    'ControlLookupSpeed','Navigation ground speed; onboard zero-wind estimate', ...
    'TargetApogeeAGLM',Airbrake.TargetApogeeAGL, ...
    'ApogeeHeightAGLM',cdLookupApogee, ...
    'ApogeeSampleTimeS',out.RocketPlantState.Time(cdLookupApogeeIndex), ...
    'MaximumDeploymentLevel',max(out.AirbrakeControl.Data(:,11)), ...
    'StopDownSpeedMps',Airbrake.StopDownSpeed);
save(fullfile(cdLookupResultsDirectory,'rocket-full-simulation.mat'), ...
    'out','Rocket','Weather','CdLookup','CdLookupFile','Airbrake','rocketSummary');
cdLookupSummaryFile = fopen(fullfile(cdLookupResultsDirectory,'summary.json'),'w');
assert(cdLookupSummaryFile>=0,'Could not open the lookup example summary.');
fprintf(cdLookupSummaryFile,'%s\n',jsonencode(rocketSummary,'PrettyPrint',true));
fclose(cdLookupSummaryFile);
disp(rocketSummary);
