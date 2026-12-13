%% Test constant body Cd through a temporary lookup-table override.
% SimulationInput overrides apply only to this run and preserve the saved
% model and source CSV. Table Cd is sampled at Rocket.Ts and held during RK4.
rocketNavigationDir = fileparts(fileparts(fileparts(mfilename('fullpath'))));

run(fullfile(rocketNavigationDir,'scripts','initialization','rocketPlantMain.m'));
if ~bdIsLoaded('NavigationRocketPlant'), open_system('NavigationRocketPlant'); end

% Use Cd=0.9 at every speed and deployment node for this experiment. Guidance
% is disabled, so the actuator stays retracted and the always-active table
% supplies its level-zero column. Normal-force and parachute models remain
% governed by their own coefficients.
exampleCdLookup = struct('VelocityBreakpoints',[0;1500], ...
    'ControlBreakpoints',0:0.1:1,'Table',0.9*ones(2,11));
airbrakeEnablePath = Simulink.ID.getFullName('NavigationRocketPlant:1675');
in = Simulink.SimulationInput('NavigationRocketPlant');
in = in.setBlockParameter(airbrakeEnablePath,'Value','0');
cdExampleInitialize=sprintf(['run(''%s''); Rocket.UseCdLookup=1; ' ...
    'Rocket.CdLookupIsIncremental=0; CdLookup=struct(''VelocityBreakpoints'',[0;1500], ' ...
    '''ControlBreakpoints'',0:0.1:1,''Table'',0.9*ones(2,11));'], ...
    strrep(fullfile(rocketNavigationDir,'scripts','initialization','rocketPlantMain.m'),'''',''''''));
in = in.setModelParameter('LoadExternalInput','off','InitFcn',cdExampleInitialize);
out = sim(in);

cdExampleDirectory = fullfile(rocketNavigationDir,'results', ...
    'cd-control-v1','constant-table');
rocketSummary = summarizeRocketPlant(out,Rocket,cdExampleDirectory);
save(fullfile(cdExampleDirectory,'rocket-full-simulation.mat'), ...
    'out','Rocket','Weather','exampleCdLookup','rocketSummary');
disp(rocketSummary);
