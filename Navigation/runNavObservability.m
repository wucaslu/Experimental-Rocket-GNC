function report = runNavObservability(options)
%RUNNAVOBSERVABILITY Per-phase observability of the MEKF states (review item NAV-27).
% report = runNavObservability() flies one nominal IREC flight (ignition +
% 30 s, 'stressed' sensors), replays the MEKF block code on its logged
% inputs while recording the linear model the filter used (navObsRecord), and
% reports which states each flight phase can observe and what estimating
% the frozen ones would change (navObsAnalyze):
%   - the replay must reproduce the logged covariance (ReplayError ~1e-8);
%   - per window (pad, boost, coast pieces, whole coast, descent if flown):
%     sigma_post/sigma_prior of every state from that window's measurements
%     alone, with and without GNSS, for the 16 filter states plus three
%     accelerometer scale factors (NAV-19), and the least observable
%     directions;
%   - covariance what-ifs: as built (equals the log), biases and s estimated
%     in flight, plus scale-factor states;
%   - GNSS lost at ignition + 8 s: s frozen (as built) or learned from the
%     barometer and IMU.
% Offline analysis only: the model, the settings and the flight code are not
% changed, and normal simulations and Monte Carlo runs do not use it.
%
% report = runNavObservability(options), options fields (defaults):
%   Profiles        {'stressed'} sensor error profiles (or 'calibrated')
%   Calibration     'none' (NavCalibrationSource)
%   Runs            0: the nominal flight; N: the first N cases of the
%                   rocketMonteCarloSettings campaign (dispersed, fixed seed)
%   FlightSeconds   30 (s after ignition; apogee is near 26.4 s for IREC)
%   CoastSplits     [8 14 20] (s after ignition): coast window edges
%   GnssLossAfterIgnition  8 (s)
%   ScaleFactorSigma  [] = MEKF.acc_force_noise_k of the profile
%   OutputDirectory '' or a folder for nav-observability.json
%   Verbose         true: print the tables
% report.Results(p,r): navObsAnalyze result of profile p, run r, plus
% Profile, Run and ReplayError. Runtime: about 3 min for the first flight
% of a MATLAB session (model build), then about 10-40 s per flight.

if nargin < 1, options = struct(); end
o = struct('Profiles',{{'stressed'}},'Calibration','none','Runs',0,'FlightSeconds',30, ...
    'CoastSplits',[8 14 20],'GnssLossAfterIgnition',8,'ScaleFactorSigma',[], ...
    'OutputDirectory','','Verbose',true);
names = fieldnames(options);
for i = 1:numel(names)
    assert(isfield(o,names{i}),'NavObservability:Option','Unknown option %s.',names{i});
    o.(names{i}) = options.(names{i});
end
if ischar(o.Profiles) || isstring(o.Profiles), o.Profiles = cellstr(o.Profiles); end
navigationDirectory = fileparts(mfilename('fullpath'));
modelName = 'NavigationRocketPlant';
workFolder = tempname; mkdir(workFolder);
restore = struct('ModelName',modelName,'ModelWasLoaded',bdIsLoaded(modelName), ...
    'PreviousFolder',pwd,'PreviousPath',path,'WorkFolder',workFolder, ...
    'BaseBefore',{evalin('base','who')},'FileGen',Simulink.fileGenControl('getConfig'));
cleanup = onCleanup(@() restoreState(restore)); %#ok<NASGU>
cd(navigationDirectory);
addpath(navigationDirectory, fullfile(navigationDirectory,'functions','aux_MonteCarlo'), ...
    fullfile(navigationDirectory,'functions','aux_Observability'));
Simulink.fileGenControl('set','CacheFolder',fullfile(workFolder,'cache'), ...
    'CodeGenFolder',fullfile(workFolder,'cache'),'createDir',true);
analysis = struct('CoastSplits',o.CoastSplits,'GnssLossAfterIgnition',o.GnssLossAfterIgnition, ...
    'ScaleFactorSigma',o.ScaleFactorSigma);

results = {};
for ip = 1:numel(o.Profiles)
    profile = char(o.Profiles{ip});
    nominal = buildNominal(navigationDirectory, profile, char(o.Calibration));
    if o.Runs > 0
        mc = rocketMonteCarloSettings();
        mc.NominalVariables = nominal; mc.RunSimulations = false; mc.MakePlots = false;
        mc.OutputDirectory = fullfile(workFolder,['plan-' profile]);
        [~, cases] = runRocketMonteCarlo(o.Runs, mc);
        bad = arrayfun(@(c) strlength(c.SampleError) > 0, cases);
        assert(~any(bad),'NavObservability:Case','Monte Carlo case preparation failed.');
        runVars = {cases.Variables};
    else
        runVars = {nominal};
    end
    load_system(fullfile(navigationDirectory,'RocketPlant',[modelName '.slx']));
    for r = 1:numel(runVars)
        tRun = tic;
        flight = navObsFlight(modelName, runVars{r}, o.FlightSeconds);
        [records, ~, info] = navObsRecord(flight);
        res = navObsAnalyze(records, flight, analysis);
        res.Profile = profile; res.Run = r - (o.Runs == 0); res.ReplayError = info.WorstCovarianceError;
        res.Seconds = toc(tRun);
        results{ip,r} = res; %#ok<AGROW>
        if o.Verbose && o.Runs <= 1, printResult(res); end
        if o.Verbose && o.Runs > 1
            fprintf('%s run %d/%d: %.0f s, replay error %.1e\n',profile,r,numel(runVars),res.Seconds,res.ReplayError);
        end
    end
    if o.Verbose && o.Runs > 1, printSpread([results{ip,:}]); end
end
report = struct('CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'GitCommit',gitCommit(navigationDirectory),'Options',o,'Results',[results{:}]);
if ~isempty(o.OutputDirectory)
    if ~isfolder(o.OutputDirectory), mkdir(o.OutputDirectory); end
    fid = fopen(fullfile(o.OutputDirectory,'nav-observability.json'),'w');
    assert(fid >= 0,'NavObservability:Output','Cannot write the JSON report.');
    fwrite(fid,jsonencode(report,'PrettyPrint',true)); fclose(fid);
end
end

%% Printing
function printResult(r)
ev = r.Events;
fprintf('\n=== NAV-27 observability: %s, run %d (0 = nominal), %.0f s ===\n',r.Profile,r.Run,r.Seconds);
fprintf('Ignition %.2f s, pad updates end %.2f s, burnout %.2f s, apogee %.2f s (%.0f m AGL), stop %.2f s\n', ...
    ev.Ignition,ev.PadEnd,ev.Burnout,ev.Apogee,r.ApogeeHeightAGL,ev.Stop);
fprintf('Replay of the block code vs logged covariance: %.1e; as built rebuilt from the records: %.1e\n', ...
    r.ReplayError,r.RebuildError);
fprintf('Attitude reset term: apogee attitude sigma with / without it = %s\n',num(r.ResetEffectAttitudeApogee,'%.3f'));
sn = r.StateNames;
fprintf('\n1. Information per window: sigma_post/sigma_prior (1 = nothing learned; prior = filter sigma at the window start, scale factors %.3g)\n',r.ScaleFactorSigma);
fprintf('   %-26s%s\n','window',sprintf('%7s',sn{:}));
for w = r.Windows
    fprintf('   %-26s%s\n',w.Name,sprintf('%7.3f',w.Ratio));
    fprintf('   %-26s%s\n','   without GNSS',sprintf('%7.3f',w.RatioNoGnss));
    fprintf('   %-26s%s\n','   16 filter states',sprintf('%7.3f',w.Ratio16));
    for e = w.Weakest
        parts = arrayfun(@(i) sprintf('%s %+.2f',e.States{i},e.Weights(i)),1:3,'UniformOutput',false);
        fprintf('      weakest: eigenvalue %.1e: %s\n',e.Eigenvalue,strjoin(parts,', '));
    end
end
fprintf('\n2. 1-sigma at the marks: %s\n',strjoin(r.WhatIf.Modes,' | '));
groups = {10:12,'gyro bias [deg/s]',180/pi; 13:15,'acc bias [m/s^2]',1; 17:19,'acc scale factor [-]',1; ...
    16,'baro scale s [-]',1; 9,'Down [m]',1; 4:6,'velocity NED [m/s]',1; ...
    -1,'attitude, total sqrt(trace) [deg] (body axes swap at the roll rate)',180/pi};
S = r.WhatIf.Sigma;
for g = 1:size(groups,1)
    fprintf('   %s\n',groups{g,2});
    for j = 1:numel(r.WhatIf.Marks)
        if groups{g,1} < 0
            pick = @(m) sqrt(sum(squeeze(S(m,j,1:3)).^2));
        else
            pick = @(m) squeeze(S(m,j,groups{g,1}));
        end
        cells = arrayfun(@(m) num(groups{g,3}*pick(m),'%9.3g'),1:size(S,1),'UniformOutput',false);
        fprintf('     %-10s %s\n',r.WhatIf.Marks{j},strjoin(cells,' | '));
    end
end
L = r.GnssLoss;
fprintf('\n3. GNSS lost at %.2f s: %s | %s\n',L.Time,L.Cases{:});
for j = 1:numel(L.Marks)
    fprintf('   %-10s sigma_s %.2e | %.2e   sigma_Down %6.2f | %6.2f m   sigma_vD %5.2f | %5.2f m/s\n', ...
        L.Marks{j},L.SigmaS(:,j),L.SigmaDown(:,j),L.SigmaVDown(:,j));
end
end

function printSpread(results)
% Mean and range over runs of the window ratios (windows present in every run).
names = arrayfun(@(r) {r.Windows.Name},results,'UniformOutput',false);
common = names{1};
for k = 2:numel(names), common = intersect(common,names{k},'stable'); end
sn = results(1).StateNames;
fprintf('\n%s, %d runs: sigma_post/sigma_prior per window, mean (max over runs)\n',results(1).Profile,numel(results));
fprintf('   %-26s%s\n','window',sprintf('%13s',sn{:}));
for c = 1:numel(common)
    R = cell2mat(arrayfun(@(r) r.Windows(strcmp({r.Windows.Name},common{c})).Ratio,results(:),'UniformOutput',false));
    cells = arrayfun(@(j) sprintf('%6.3f(%5.3f)',mean(R(:,j)),max(R(:,j))),1:size(R,2),'UniformOutput',false);
    fprintf('   %-26s %s\n',common{c},strjoin(cells,''));
end
end

function s = num(v,f)
v = v(:).';
if all(isnan(v)), s = repmat(' ',1,10*numel(v)-1); s(end) = '-'; return; end
s = strjoin(arrayfun(@(x) sprintf(f,x),v,'UniformOutput',false),' ');
end

%% Set-up
function vars = buildNominal(navigationDirectory, profile, calibration) %#ok<INUSA> used inside evalc
% Initialized variable snapshot of one sensor profile, in this workspace.
SensorErrorProfile = profile; %#ok<NASGU> consumed by sensorSettings.m
NavCalibrationSource = calibration; %#ok<NASGU> consumed by navCalibrationSettings.m
required = {'Rocket','RocketInitialState','Weather','Airbrake','AirbrakeInitialState', ...
    'CdLookup','Sensor','MEKF','Environment','GNSSConfig','GNSSInitialState', ...
    'GNSSReceiverStateBus','LLA0','stationaryTime','marginTime','P0','q0','p0', ...
    'v0','ba0','bg0','pressure0','g0','NavCalibration'};
evalc('run(fullfile(navigationDirectory,''rocketPlantMain.m''))');
vars = struct();
for k = 1:numel(required)
    vars.(required{k}) = eval(required{k});
end
end

function commit = gitCommit(folder)
[status,text] = system(sprintf('git -C "%s" rev-parse --short HEAD',folder));
if status == 0, commit = strtrim(text); else, commit = 'unknown'; end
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
    try
        rmdir(restore.WorkFolder,'s');
    catch
        % The cache may still be locked; it is in tempdir.
    end
end
end
