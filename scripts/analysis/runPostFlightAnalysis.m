function report = runPostFlightAnalysis(options)
%RUNPOSTFLIGHTANALYSIS Fly one flight and write the post-flight figure set (review item PA-15).
% report = runPostFlightAnalysis() flies the default vehicle (IREC, 'stressed'
% sensors, no calibration) from the pad to landing with every subsystem
% interface logged (postFlightSimulate), derives the analysis quantities
% (postFlightData) and writes the standard figures (postFlightFigures):
%   1 trajectory, 2 flight condition, 3 Navigation errors with ±3σ,
%   3b error magnitudes over the whole flight, 4 bias and scale states,
%   5 consistency (NEES, NIS, rejected updates), 6 sensors, 7 airbrake,
%   8 onboard flight phase vs truth, 9 recovery,
% as PNG files, one PDF and summary.json in OutputDirectory.
% Analysis only: the model and the settings are not changed; logging does
% not change the flight (checkPostFlightAnalysis P4).
%
% report = runPostFlightAnalysis(options), options fields (defaults):
%   Vehicle          'irec' | 'calisto-airbrakes' (Calisto, RocketPy airbrake
%                    scenario, Canario Cd table, airbrake on, law mode 5)
%   Profile          'stressed' (SensorErrorProfile) or 'calibrated'
%   Calibration      'none' (NavCalibrationSource)
%   FlightSeconds    320 (s after ignition; IREC lands near 226 s, Calisto
%                    near 305 s)
%   OutputDirectory  '' = results/post-flight/<Vehicle>-<UTC time>
%   Visible          false (true leaves the figures open)
%   KeepOutput       false (true returns the SimulationOutput in report.Out)
% report fields: Folder, Files, Summary, Has (which log groups were
% present), Vehicle, Seconds, and Out when KeepOutput is true.
% Runtime: about 3-5 min for the first flight of a MATLAB session (model
% build), then the flight (about 2-4 min to landing) and ~30 s of plotting.

if nargin < 1, options = struct(); end
o = struct('Vehicle','irec','Profile','stressed','Calibration','none','FlightSeconds',320, ...
    'OutputDirectory','','Visible',false,'KeepOutput',false);
for name = fieldnames(options).'
    assert(isfield(o,name{1}),'PostFlight:Option','Unknown option %s.',name{1});
    o.(name{1}) = options.(name{1});
end
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
modelName = 'NavigationRocketPlant';
if isempty(o.OutputDirectory)
    o.OutputDirectory = fullfile(root,'results','post-flight', ...
        sprintf('%s-%s',o.Vehicle,char(datetime('now','TimeZone','UTC','Format','yyyyMMdd_HHmmss'))));
end
workFolder = tempname; mkdir(workFolder);
restore = struct('ModelName',modelName,'ModelWasLoaded',bdIsLoaded(modelName), ...
    'PreviousFolder',pwd,'PreviousPath',path,'WorkFolder',workFolder, ...
    'BaseBefore',{evalin('base','who')},'FileGen',Simulink.fileGenControl('getConfig'));
cleanup = onCleanup(@() restoreState(restore)); %#ok<NASGU>
cd(root);
Simulink.fileGenControl('set','CacheFolder',fullfile(workFolder,'cache'), ...
    'CodeGenFolder',fullfile(workFolder,'cache'),'createDir',true);

started = tic;
vars = buildNominal(root,o.Vehicle,char(o.Profile),char(o.Calibration));
load_system(fullfile(root,'models',[modelName '.slx']));
out = postFlightSimulate(modelName,vars,vars.Rocket.IgnitionTime + o.FlightSeconds);
D = postFlightData(out,vars,modelName);
files = postFlightFigures(D,o.OutputDirectory,struct('Visible',o.Visible));
report = struct('Vehicle',o.Vehicle,'Folder',o.OutputDirectory,'Files',{files}, ...
    'Summary',D.Summary,'Has',D.Has,'Seconds',toc(started));
if o.KeepOutput, report.Out = out; report.Data = D; end
fprintf('Post-flight analysis (%s): %d files in %s (%.0f s)\n',o.Vehicle,numel(files),o.OutputDirectory,report.Seconds);
end

function vars = buildNominal(root, vehicle, profile, calibration) %#ok<INUSD> used inside evalc
% Initialized variable snapshot in this workspace; selectors are read by rocketPlantMain.
SensorErrorProfile = profile; %#ok<NASGU>
NavCalibrationSource = calibration; %#ok<NASGU>
switch vehicle
    case 'irec'
        RocketParameterSet = 'irec'; %#ok<NASGU>
    case 'calisto-airbrakes'
        RocketParameterSet = 'calisto'; RocketScenario = 'rocketpy-airbrakes'; %#ok<NASGU>
        RocketCdLookupSource = 'canario'; %#ok<NASGU>
    otherwise
        error('PostFlight:Vehicle','Vehicle must be ''irec'' or ''calisto-airbrakes''.');
end
required = {'Rocket','RocketInitialState','Weather','Airbrake','AirbrakeInitialState', ...
    'CdLookup','Sensor','MEKF','Environment','GNSSConfig','GNSSInitialState', ...
    'GNSSReceiverStateBus','LLA0','stationaryTime','marginTime','P0','q0','p0', ...
    'v0','ba0','bg0','pressure0','g0','NavCalibration'};
evalc('run(fullfile(root,''scripts'',''initialization'',''rocketPlantMain.m''))');
vars = struct();
for k = 1:numel(required)
    vars.(required{k}) = eval(required{k});
end
end

function restoreState(restore)
if ~restore.ModelWasLoaded && bdIsLoaded(restore.ModelName)
    close_system(restore.ModelName,0);
end
Simulink.fileGenControl('setConfig','config',restore.FileGen);
cd(restore.PreviousFolder);
path(restore.PreviousPath);
added = setdiff(evalin('base','who'),restore.BaseBefore);
if ~isempty(added)
    evalin('base',['clear ' strjoin(added(:).',' ')]);
end
if isfolder(restore.WorkFolder)
    try, rmdir(restore.WorkFolder,'s'); catch, end
end
end
