function report = checkNavigationMonteCarlo(options)
%CHECKNAVIGATIONMONTECARLO Monte Carlo consistency and regression check of Navigation.
% report = checkNavigationMonteCarlo() flies N dispersed IREC runs per sensor
% profile (default 10 each for 'stressed' and 'calibrated', ignition + 30 s:
% boost and coast to apogee) and checks the MEKF statistically (review item
% NAV-17):
%   N  every run completes;
%   C  consistency: the mean NEES per degree of freedom over the runs, by
%      phase and state, must not exceed 2 (the filter would be overconfident;
%      proposed criterion of review-issues.md section D, item 11). Values
%      below 0.5 (pessimistic) are listed in an INFO row;
%   L  launch detection: no run latches before liftoff;
%   G  fault detection (review item NAV-24): no magnetometer, GNSS position,
%      GNSS velocity (with GnssVelocity) or barometer update is rejected by
%      its gate in nominal flight;
%   P  flight phase (review item NAV-34): the logged phase of the Flight Phase
%      block never decreases, BOOST never starts before liftoff, COAST starts
%      before the true apogee and DESCENT after it (hard checks); the
%      transition times against the truth (liftoff, burnout, apogee) are
%      INFO rows;
%   A  accuracy (attitude, velocity, position, apogee), INFO: no
%      requirement exists yet;
%   R  regression: every metric mean matches the stored baseline
%      tests/baselines/navigation-montecarlo-<profile>.json within
%      |delta| <= 0.01 + 0.02*|baseline| (units of the metric).
% The dispersions (weather, airframe, motor, sensor errors) come from
% runRocketMonteCarlo with rocketMonteCarloSettings (fixed seed) and the
% profile's nominal snapshot, so every call flies the same draws.
%
% report = checkNavigationMonteCarlo(options), options fields (defaults):
%   Profiles        {'stressed','calibrated'}
%   Runs            10
%   UpdateBaseline  false. true writes the baselines from this run; use it
%                   only after an intended change, and review the diff.
%   OutputDirectory '' or a folder for navigation-montecarlo-checks.json
%   Verbose         true (one line per run)
%   Calibration     'none' (default) or another NavCalibrationSource, e.g.
%                   'simulated' (onboard calibration of each run's sensors,
%                   review item NAV-18; about 10 s more per run). Its
%                   baselines are navigation-montecarlo-<profile>-<calibration>.json.
%   GnssVelocity    false (default) or true: fly with the GNSS Doppler
%                   velocity update on (MEKF.gnss_vel_enabled, review item
%                   NAV-20, decision 45). Its baselines add the suffix
%                   '-gnssvel', e.g. navigation-montecarlo-stressed-gnssvel.json.
% Runtime: about 3 min for both profiles at 10 runs: about 3 s per run, plus
% 30-80 s for the first run of a MATLAB session, which builds the model
% (review item NAV-35; every chart parameter that changes between runs is
% tunable, so new draws do not rebuild charts).
%
% The model is loaded but never modified or saved, and closed again if it
% was not loaded before. The Simulink cache goes to a temporary folder; the
% MATLAB path, current folder and base workspace are restored on exit.
if nargin<1
    options = struct();
end
o = struct('Profiles',{{'stressed','calibrated'}},'Runs',10,'UpdateBaseline',false, ...
    'OutputDirectory','','Verbose',true,'Calibration','none','GnssVelocity',false);
names = fieldnames(options);
for i = 1:numel(names)
    o.(names{i}) = options.(names{i});
end
if ischar(o.Profiles) || isstring(o.Profiles)
    o.Profiles = cellstr(o.Profiles);
end
testsDirectory = fileparts(fileparts(mfilename('fullpath')));
navigationDirectory = fileparts(testsDirectory);
baselineDirectory = fullfile(testsDirectory,'baselines');
modelName = 'NavigationRocketPlant';
workFolder = tempname;
mkdir(workFolder);
restore = struct('ModelName',modelName,'ModelWasLoaded',bdIsLoaded(modelName), ...
    'PreviousFolder',pwd,'PreviousPath',path,'WorkFolder',workFolder, ...
    'BaseBefore',{evalin('base','who')},'FileGen',Simulink.fileGenControl('getConfig'));
cleanup = onCleanup(@() restoreState(restore)); %#ok<NASGU>
cd(navigationDirectory);

Simulink.fileGenControl('set','CacheFolder',fullfile(workFolder,'cache'), ...
    'CodeGenFolder',fullfile(workFolder,'cache'),'createDir',true);
rows = struct('Id',{},'Name',{},'Value',{},'Expected',{},'Tolerance',{}, ...
    'Result',{},'Source',{});
metricInfo = metricDefinitions();
results = struct();

for ip = 1:numel(o.Profiles)
    profile = char(o.Profiles{ip});
    tProfile = tic;
    nominal = buildNominal(navigationDirectory,profile,char(o.Calibration));
    if o.GnssVelocity
        nominal.MEKF.gnss_vel_enabled = true;   % review item NAV-20
    end
    mc = rocketMonteCarloSettings();
    mc.NominalVariables = nominal;
    mc.RunSimulations = false;
    mc.MakePlots = false;
    mc.OutputDirectory = fullfile(workFolder,['plan-' profile]);
    [~,cases] = runRocketMonteCarlo(o.Runs,mc);
    load_system(fullfile(navigationDirectory,'models',[modelName '.slx']));
    logNames = struct( ...
        'Covariance',blockVariable(modelName,'GNC/Navigation/State Estimation/MEKF_Covariance_Log'), ...
        'Gnss',blockVariable(modelName,'GNC/Navigation/State Estimation/GNSS_Update_Log'), ...
        'Baro',blockVariable(modelName,'GNC/Navigation/State Estimation/Baro_Scale_Diagnostics'), ...
        'Mag',blockVariable(modelName,'GNC/Navigation/State Estimation/Mag_Update_Log'), ...
        'Vel',blockVariable(modelName,'GNC/Navigation/State Estimation/GNSS_Vel_Log'), ...
        'State',blockVariable(modelName,'Enviroment/Rocket_dynamics/Log_rocket_state'), ...
        'Phase',blockVariable(modelName,'GNC/Flight Phase/Flight_phase_log'));
    workspaceInfo = whos(get_param(modelName,'ModelWorkspace'));
    modelWorkspaceNames = {workspaceInfo.name};
    M = nan(o.Runs,numel(metricInfo));
    failures = {};
    for k = 1:o.Runs
        if strlength(cases(k).SampleError) > 0
            failures{end+1} = sprintf('run %d: case preparation: %s',k,cases(k).SampleError); %#ok<AGROW>
            continue
        end
        vars = cases(k).Variables;
        in = Simulink.SimulationInput(modelName);
        in = in.setModelParameter('InitFcn','','FastRestart','off','LoadExternalInput','off', ...
            'CaptureErrors','on','ReturnWorkspaceOutputs','on','StartTime','0', ...
            'StopTime',num2str(vars.Rocket.IgnitionTime + 30,17),'SimulationMode','normal');
        varNames = fieldnames(vars);
        for j = 1:numel(varNames)
            if ismember(varNames{j},modelWorkspaceNames)
                in = in.setVariable(varNames{j},vars.(varNames{j}),'Workspace',modelName);
            else
                in = in.setVariable(varNames{j},vars.(varNames{j}));
            end
        end
        ls = Simulink.Simulation.LoggingSpecification;
        for p = [1 5 6], addSignalsToLog(ls,[modelName '/Enviroment'],p); end
        for p = 1:3, addSignalsToLog(ls,[modelName '/GNC/Navigation'],p); end
        for p = 1:2, addSignalsToLog(ls,[modelName '/GNC/Navigation/State Estimation/Launch Detector'],p); end
        in = in.setLoggingSpecification(ls);
        tRun = tic;
        out = sim(in);
        if ~isempty(out.ErrorMessage)
            failures{end+1} = sprintf('run %d: %s',k,out.ErrorMessage); %#ok<AGROW>
            continue
        end
        M(k,:) = runMetrics(out,modelName,logNames,vars,cases(k).Sample,metricInfo);
        if o.Verbose
            fprintf('  %s run %2d/%d: %.0f s\n',profile,k,o.Runs,toc(tRun));
        end
    end
    results.(profile).PerRun = M;
    results.(profile).Failures = failures;
    results.(profile).Seed = mc.Seed;
    results.(profile).Duration = toc(tProfile);
    checkProfile(profile,M,failures,mc.Seed);
end

%% Report
resultList = {rows.Result};
failed = strcmp(resultList,'FAIL');
report = struct('Passed',~any(failed), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'PassCount',nnz(strcmp(resultList,'PASS')),'FailCount',nnz(failed), ...
    'InfoCount',nnz(strcmp(resultList,'INFO')),'Checks',rows,'Runs',o.Runs, ...
    'MetricNames',{{metricInfo.Name}},'Results',results);
if ~isempty(o.OutputDirectory)
    if ~isfolder(o.OutputDirectory), mkdir(o.OutputDirectory); end
    fid = fopen(fullfile(o.OutputDirectory,'navigation-montecarlo-checks.json'),'w');
    assert(fid>=0,'NavigationMonteCarlo:OutputFile','Cannot write the JSON report.');
    fwrite(fid,jsonencode(report,'PrettyPrint',true));
    fclose(fid);
end
fprintf('Navigation Monte Carlo checks: %d PASS, %d FAIL, %d INFO\n', ...
    report.PassCount,report.FailCount,report.InfoCount);
failedIds = unique({rows(failed).Id},'stable');
assert(report.Passed,'NavigationMonteCarlo:Failed','Navigation Monte Carlo checks failed: %s.', ...
    strjoin(failedIds,', '));

    function checkProfile(profile,M,failures,seed)
        calibration = char(o.Calibration);
        if strcmp(calibration,'none')
            key = profile;
        else
            key = [profile '-' calibration];
        end
        if o.GnssVelocity
            key = [key '-gnssvel'];
        end
        tag = sprintf('[%s, %d runs]',key,size(M,1));
        complete = all(isfinite(M(:,~[metricInfo.MayBeNaN])),2);
        add('N1',sprintf('%s runs completed',tag),nnz(complete),size(M,1),'all', ...
            isempty(failures) && all(complete),strjoin([{'runRocketMonteCarlo draws'} failures],'; '));
        mean_ = mean(M(complete,:),1,'omitnan');
        % Consistency
        pessimistic = {};
        for m = find(strcmp({metricInfo.Kind},'nees'))
            add('C1',sprintf('%s mean %s',tag,metricInfo(m).Label),mean_(m),1,'<= 2', ...
                mean_(m) <= 2,'NEES per dof; section D item 11');
            if mean_(m) < 0.5
                pessimistic{end+1} = sprintf('%s %.2f',metricInfo(m).Name,mean_(m)); %#ok<AGROW>
            end
        end
        add('C2',sprintf('%s pessimistic (mean NEES per dof < 0.5)',tag),numel(pessimistic),0, ...
            'info',[],strjoin(pessimistic,', '));
        % Launch detection
        early = M(complete,strcmp({metricInfo.Name},'earlyLatch'));
        add('L1',sprintf('%s runs with launch latched before liftoff',tag),sum(early),0,'== 0', ...
            sum(early)==0,'Launch Detector');
        latency = M(complete,strcmp({metricInfo.Name},'latchMinusLift'));
        add('L2',sprintf('%s launch latched after liftoff, mean [s]',tag),mean(latency,'omitnan'), ...
            NaN,'info',[],sprintf('min %.3g, max %.3g',min(latency),max(latency)));
        % Flight phase (NAV-34): hard checks on the ordering, times as information
        col = @(name) M(complete,strcmp({metricInfo.Name},name));
        invalid = col('phaseInvalid'); bm = col('boostMinusLift');
        cma = col('coastMinusApogee'); dma = col('descentMinusApogee');
        add('P1',sprintf('%s runs whose logged phase decreases or leaves 0..3',tag),sum(invalid),0, ...
            '== 0',sum(invalid)==0,'Flight Phase block');
        add('P2',sprintf('%s runs with BOOST before the true liftoff',tag),nnz(bm < 0),0, ...
            '== 0',nnz(bm < 0)==0,'Flight Phase block; truth state 14');
        add('P3',sprintf('%s runs where COAST does not start before the true apogee',tag),nnz(~(cma < 0)),0, ...
            '== 0',nnz(~(cma < 0))==0,'airbrake permission needs COAST before apogee');
        add('P4',sprintf('%s runs with DESCENT before the true apogee',tag),nnz(dma < 0),0, ...
            '== 0',nnz(dma < 0)==0,'Flight Phase block');
        add('P5',sprintf('%s runs that reach DESCENT before the run ends (ignition + 30 s)',tag), ...
            nnz(isfinite(dma)),size(M,1),'info',[],'');
        for m = find(strcmp({metricInfo.Kind},'phase') & ~strcmp({metricInfo.Name},'phaseInvalid'))
            x = M(complete,m);
            add('P6',sprintf('%s %s: mean, std, min, max',tag,metricInfo(m).Label), ...
                [mean(x,'omitnan') std(x,'omitnan') min(x) max(x)],NaN,'info',[],'');
        end
        % Fault detection: nominal flights must not trip any gate
        for m = find(strcmp({metricInfo.Kind},'gate'))
            rejected = M(complete,m);
            add('G1',sprintf('%s %s, sum over runs',tag,metricInfo(m).Label),sum(rejected),0, ...
                '== 0',sum(rejected)==0,'NAV-24 gates (mekfSettings, sensorSettings)');
        end
        % Accuracy and diagnostics (information)
        for m = find(ismember({metricInfo.Kind},{'accuracy','diagnostic'}))
            add('A1',sprintf('%s mean %s',tag,metricInfo(m).Label),mean_(m),NaN,'info',[], ...
                sprintf('min %.3g, max %.3g',min(M(complete,m)),max(M(complete,m))));
        end
        apogee = M(complete,strcmp({metricInfo.Name},'apogeeAltErr'));
        add('A1',sprintf('%s RMS apogee altitude error over runs [m]',tag), ...
            sqrt(mean(apogee.^2)),NaN,'info',[],'estimate minus truth at the true apogee');
        % Regression against the baseline
        file = fullfile(baselineDirectory,sprintf('navigation-montecarlo-%s.json',key));
        if o.UpdateBaseline
            writeBaseline(file,profile,M,seed,metricInfo,navigationDirectory,modelName);
            add('R1',sprintf('%s baseline written',tag),1,1,'info',[],file);
            return
        end
        if ~isfile(file)
            add('R1',sprintf('%s no baseline yet',tag),0,1,'info',[], ...
                'run with UpdateBaseline = true to create it');
            return
        end
        base = jsondecode(fileread(file));
        if base.Runs ~= size(M,1) || base.Seed ~= seed
            add('R1',sprintf('%s baseline is for %d runs, seed %d: not compared',tag, ...
                base.Runs,base.Seed),0,1,'info',[],file);
            return
        end
        worst = 0; exceeded = {};
        for m = 1:numel(metricInfo)
            name = metricInfo(m).Name;
            if ~isfield(base.Mean,name) || ~isfinite(base.Mean.(name)), continue; end
            ref = base.Mean.(name);
            ratio = abs(mean_(m) - ref)/(0.01 + 0.02*abs(ref));
            worst = max(worst,ratio);
            if ratio > 1
                exceeded{end+1} = sprintf('%s %.4g (baseline %.4g)',name,mean_(m),ref); %#ok<AGROW>
            end
        end
        add('R1',sprintf('%s metrics vs baseline: worst |delta|/tolerance',tag),worst,0,'<= 1', ...
            worst <= 1,sprintf('baseline %s (%s); %s',base.CreatedUTC,base.GitCommit, ...
            strjoin([{'exceeded:'} exceeded],' ')));
    end

    function add(id,name,value,expected,tolerance,passed,source)
        if isempty(passed)
            result = 'INFO';
        elseif passed
            result = 'PASS';
        else
            result = 'FAIL';
        end
        rows(end+1) = struct('Id',id,'Name',name,'Value',value,'Expected',expected, ...
            'Tolerance',tolerance,'Result',result,'Source',source);
        fprintf('%s %s %s: value %s, expected %s (%s)\n',result,id,name, ...
            mat2str(value,5),mat2str(expected,5),tolerance);
    end
end

%% Local functions
function info = metricDefinitions()
% Name, label with unit, kind ('nees', 'accuracy', 'launch', 'diagnostic', 'gate').
d = { ...
    'boostAttNees',   'boost attitude NEES/3',                 'nees'
    'boostVelNees',   'boost velocity NEES/3',                 'nees'
    'boostPosNees',   'boost position NEES/3',                 'nees'
    'coastAttNees',   'coast attitude NEES/3',                 'nees'
    'coastVelNees',   'coast velocity NEES/3',                 'nees'
    'coastPosNees',   'coast position NEES/3',                 'nees'
    'coastDownNees',  'coast vertical position NEES (1 dof)',  'nees'
    'coastHorizNees', 'coast horizontal position NEES/2',      'nees'
    'boostVelRms',    'boost velocity RMS [m/s]',              'accuracy'
    'coastAttRmsDeg', 'coast attitude RMS [deg]',              'accuracy'
    'coastVelRms',    'coast velocity RMS [m/s]',              'accuracy'
    'coastPosRms',    'coast position RMS [m]',                'accuracy'
    'coastDownRms',   'coast vertical position RMS [m]',       'accuracy'
    'apogeeAltErr',   'apogee altitude error [m]',             'accuracy'
    'apogeeAttDeg',   'attitude error at apogee [deg]',        'accuracy'
    'burnoutAttDeg',  'attitude error at burnout [deg]',       'accuracy'
    'padEndAttDeg',   'attitude error at ignition [deg]',      'accuracy'
    'gnssNis',        'GNSS NIS (accepted fixes, 3 dof)',      'diagnostic'
    'gnssVelNis',     'GNSS velocity NIS (accepted fixes, 3 dof)', 'diagnostic'
    'baroNis',        'barometer NIS (slow noise: not a consistency test)', 'diagnostic'
    'latchMinusLift', 'launch latched after liftoff [s]',      'launch'
    'earlyLatch',     'launch latched before liftoff',         'launch'
    'boostMinusLift', 'BOOST started after the true liftoff [s]', 'phase'
    'coastMinusBurnout', 'COAST started after the nominal burnout [s]', 'phase'
    'coastMinusApogee', 'COAST started after the true apogee [s]', 'phase'
    'descentMinusApogee', 'DESCENT started after the true apogee [s]', 'phase'
    'phaseInvalid',   'logged phase decreases or leaves 0..3', 'phase'
    'magRejected',    'magnetometer updates rejected in flight', 'gate'
    'gnssRejected',   'GNSS fixes rejected in flight',         'gate'
    'gnssVelRejected','GNSS velocity fixes rejected in flight', 'gate'
    'baroRejected',   'barometer updates rejected in flight',  'gate'};
info = struct('Name',d(:,1),'Label',d(:,2),'Kind',d(:,3),'MayBeNaN',false);
info(strcmp({info.Name},'latchMinusLift')).MayBeNaN = true;   % detection disabled
info(strcmp({info.Name},'gnssVelNis')).MayBeNaN = true;       % velocity update off
for name = {'boostMinusLift','coastMinusBurnout','coastMinusApogee','descentMinusApogee'}
    info(strcmp({info.Name},name{1})).MayBeNaN = true;           % phase not reached in the run
end
end

function m = runMetrics(out,mdl,logNames,vars,sample,info)
ds = out.logsout; names = cell(ds.numElements,1);
for k = 1:ds.numElements
    e = ds.getElement(k);
    names{k} = sprintf('%s:%d',e.BlockPath.getBlock(1),e.PortIndex);
end
G = @(b,p) toMat(ds.getElement(find(strcmp(names,sprintf('%s/%s:%d',mdl,b,p)),1)).Values);
qT = G('Enviroment',1); pT = G('Enviroment',5); vT = G('Enviroment',6);
qE = G('GNC/Navigation',1); vE = G('GNC/Navigation',2); pE = G('GNC/Navigation',3);
detState = G('GNC/Navigation/State Estimation/Launch Detector',2);
t = ds.getElement(1).Values.Time; n = numel(t);
Pv = out.get(logNames.Covariance); Pd = Pv.Data;
if size(Pd,3) ~= numel(Pv.Time), Pd = permute(Pd,[2 3 1]); end
gl = toMat(out.get(logNames.Gnss)); bl = toMat(out.get(logNames.Baro)); X = toMat(out.get(logNames.State));
D = diag([1 1 -1]); eAtt = zeros(3,n); eV = eAtt; eP = eAtt; NE = nan(5,n);
for k = 1:n
    dq = qmul([-qE(1:3,k); qE(4,k)],qT(:,k)); if dq(4) < 0, dq = -dq; end
    eAtt(:,k) = 2*dq(1:3); eV(:,k) = D*(vT(:,k) - vE(:,k)); eP(:,k) = D*(pT(:,k) - pE(:,k));
    P = 0.5*(Pd(:,:,k) + Pd(:,:,k).');
    NE(1,k) = eAtt(:,k).'/P(1:3,1:3)*eAtt(:,k);
    NE(2,k) = eV(:,k).'/P(4:6,4:6)*eV(:,k);
    NE(3,k) = eP(:,k).'/P(7:9,7:9)*eP(:,k);
    NE(4,k) = eP(3,k)^2/P(9,9);
    NE(5,k) = eP(1:2,k).'/P(7:8,7:8)*eP(1:2,k);
end
tIgn = vars.Rocket.IgnitionTime; tBo = tIgn + 3.99*sample.BurnTimeScale;
[~,kApo] = max(pT(3,:)); tApo = t(kApo);
boost = t >= tIgn & t < tBo; coast = t >= tBo & t < tApo;
rmsn = @(E,mm) sqrt(mean(sum(E(:,mm).^2,1)));
flight = t.' >= tIgn;
baroOk = bl(7,:) > 0.5 & flight; gpsOk = gl(2,:) > 0.5 & flight;
tLift = t(find(X(14,:) >= 1,1));
tLatch = detState(3,end); if tLatch < 0, tLatch = NaN; end
v = struct();
v.boostAttNees = mean(NE(1,boost))/3; v.boostVelNees = mean(NE(2,boost))/3;
v.boostPosNees = mean(NE(3,boost))/3; v.coastAttNees = mean(NE(1,coast))/3;
v.coastVelNees = mean(NE(2,coast))/3; v.coastPosNees = mean(NE(3,coast))/3;
v.coastDownNees = mean(NE(4,coast)); v.coastHorizNees = mean(NE(5,coast))/2;
v.boostVelRms = rmsn(eV,boost); v.coastAttRmsDeg = rad2deg(rmsn(eAtt,coast));
v.coastVelRms = rmsn(eV,coast); v.coastPosRms = rmsn(eP,coast);
v.coastDownRms = sqrt(mean(eP(3,coast).^2)); v.apogeeAltErr = pE(3,kApo) - pT(3,kApo);
v.apogeeAttDeg = rad2deg(norm(eAtt(:,kApo)));
v.burnoutAttDeg = rad2deg(norm(eAtt(:,find(t >= tBo,1))));
v.padEndAttDeg = rad2deg(norm(eAtt(:,max(1,find(t >= tIgn,1) - 1))));
v.gnssNis = mean(gl(3,gpsOk)); v.baroNis = mean(bl(10,baroOk));
v.latchMinusLift = tLatch - tLift; v.earlyLatch = double(tLatch < tLift);
% Flight Phase block (NAV-34): first sample of each phase against the truth.
phaseLog = out.get(logNames.Phase); tPhase = phaseLog.Time(:).'; phaseValue = phaseLog.Data(:).';
firstTime = @(level) firstOrNaN(tPhase(phaseValue >= level));
v.boostMinusLift = firstTime(1) - tLift; v.coastMinusBurnout = firstTime(2) - tBo;
v.coastMinusApogee = firstTime(2) - tApo; v.descentMinusApogee = firstTime(3) - tApo;
v.phaseInvalid = double(any(phaseValue ~= round(phaseValue) | phaseValue < 0 | phaseValue > 3) ...
    || any(diff(phaseValue) < 0));
ml = toMat(out.get(logNames.Mag));   % [NIS; accepted; field ratio], ratio 0 = no attempt
v.magRejected = nnz(ml(3,:) > 0 & ml(2,:) < 0.5 & flight);
v.gnssRejected = nnz(gl(1,:) > 0.5 & gl(2,:) < 0.5 & flight);
vl = toMat(out.get(logNames.Vel));   % [attempted; accepted; NIS; residual] (NAV-20)
v.gnssVelRejected = nnz(vl(1,:) > 0.5 & vl(2,:) < 0.5 & flight);
v.gnssVelNis = mean(vl(3,vl(2,:) > 0.5 & flight));
v.baroRejected = nnz(bl(7,:) < 0.5 & flight);
m = cellfun(@(name) v.(name),{info.Name});
end

function vars = buildNominal(navigationDirectory,profile,calibration)
% Initialized variable snapshot of one sensor profile, in this workspace.
SensorErrorProfile = profile; %#ok<NASGU> consumed by sensorSettings.m
NavCalibrationSource = calibration; %#ok<NASGU> consumed by navCalibrationSettings.m
required = {'Rocket','RocketInitialState','Weather','Airbrake','AirbrakeInitialState', ...
    'CdLookup','Sensor','MEKF','Environment','GNSSConfig','GNSSInitialState', ...
    'GNSSReceiverStateBus','LLA0','stationaryTime','marginTime','P0','q0','p0', ...
    'v0','ba0','bg0','pressure0','g0','NavCalibration'};
evalc('run(fullfile(navigationDirectory,''scripts'',''initialization'',''rocketPlantMain.m''))');
vars = struct();
for k = 1:numel(required)
    vars.(required{k}) = eval(required{k});
end
end

function writeBaseline(file,profile,M,seed,info,navigationDirectory,modelName)
complete = all(isfinite(M(:,~[info.MayBeNaN])),2);
base = struct('Profile',profile,'Runs',size(M,1),'Seed',seed, ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'GitCommit',gitCommit(navigationDirectory), ...
    'ModelSha256',fileSha256(fullfile(navigationDirectory,'models',[modelName '.slx'])), ...
    'MatlabVersion',version,'Mean',struct(),'PerRun',struct());
for m = 1:numel(info)
    base.Mean.(info(m).Name) = mean(M(complete,m),'omitnan');
    base.PerRun.(info(m).Name) = M(:,m).';
end
folder = fileparts(file);
if ~isfolder(folder), mkdir(folder); end
fid = fopen(file,'w');
assert(fid>=0,'NavigationMonteCarlo:Baseline','Cannot write %s.',file);
fwrite(fid,jsonencode(base,'PrettyPrint',true));
fclose(fid);
end

function commit = gitCommit(folder)
[status,text] = system(sprintf('git -C "%s" rev-parse --short HEAD',folder));
if status == 0, commit = strtrim(text); else, commit = 'unknown'; end
end

function h = fileSha256(file)
fid = fopen(file,'r'); bytes = fread(fid,inf,'*uint8'); fclose(fid);
md = java.security.MessageDigest.getInstance('SHA-256'); md.update(bytes);
h = sprintf('%02x',typecast(md.digest(),'uint8'));
end

function name = blockVariable(mdl,block)
name = get_param([mdl '/' block],'VariableName');
end

function x = firstOrNaN(a)
if isempty(a), x = NaN; else, x = a(1); end
end

function M = toMat(ts)
d = ts.Data; nT = numel(ts.Time);
if ndims(d) == 3, M = reshape(d,[],nT);
elseif size(d,1) == nT && size(d,2) ~= nT, M = d.';
elseif size(d,2) == nT, M = d;
else, M = d.';
end
end

function q = qmul(a,b)
q = [a(4)*b(1:3) + b(4)*a(1:3) + cross(a(1:3),b(1:3)); a(4)*b(4) - dot(a(1:3),b(1:3))];
end

function restoreState(restore)
if ~restore.ModelWasLoaded && bdIsLoaded(restore.ModelName)
    close_system(restore.ModelName,0);
end
Simulink.fileGenControl('setConfig','config',restore.FileGen);
cd(restore.PreviousFolder);
path(restore.PreviousPath);
baseNow = evalin('base','who');
added = setdiff(baseNow,restore.BaseBefore);
if ~isempty(added)
    evalin('base',['clear ' strjoin(added.',' ')]);
end
if isfolder(restore.WorkFolder)
    try
        rmdir(restore.WorkFolder,'s');
    catch
        % The cache may still be locked; it is in tempdir.
    end
end
end
