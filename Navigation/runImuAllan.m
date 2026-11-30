function report = runImuAllan(source,config)
%RUNIMUALLAN Allan-variance noise characterization from a simulated or real log.
% report = runImuAllan() simulates a 6 h static record of the BMI088 with
% the noise of sensorSettings.m (procedure test T1) and fits the IEEE noise
% terms, comparing them with the injected values.
% report = runImuAllan(file,config) analyses a REAL static log (.csv or
% .mat, read by imuLogRead; format in procedure Appendix B).
% report = runImuAllan(logStruct,config) uses an imuLogRead struct.
%
% Per sensor and axis: overlapping Allan deviation with 1-sigma error bars
% (imuAllanDeviation) and a fit of quantization Q, white noise N, bias
% instability B, random walk K and ramp R (imuAllanFit), in SI and in the
% usual units (ARW, VRW, bias instability, RRW). The record is checked
% first: gaps (Allan needs uniform sampling), timing jitter, motion and
% temperature drift.
%
% config fields (defaults):
%   Sensors     {'Gyro','Acc'}
%   Terms       {'Q','N','B','K','R'} fitted terms
%   Decimate    1: block-average this many samples first (long fast logs)
%   GapPolicy   'longest' (analyse the longest gap-free stretch) | 'error'
%   TimeRange   [t0 t1] window in seconds from the first sample ([600 inf]
%               drops a 10 min warm-up)
%   Read        options for imuLogRead (units, columns, axis map)
%   OutputDirectory  '' or a folder for <Name>-report.json,
%               <Name>-gyro.png / <Name>-acc.png and
%               <Name>-suggested-settings.txt
%   Name        'imu-allan';  Plot: true when OutputDirectory is set
%   Simulation  struct: Hours (6), Profile ('stressed'), Seed (1), Noise
%               (all), Ts (Sensor.Ts), WriteLog (false: a 6 h CSV is large)
%   Verbose     true
% report: Sensors.<Gyro|Acc> with Tau, Adev, RelativeError, Fit (imuAllanFit
%   output incl. Conventional), Settings (sensorSettings values for
%   comparison); Checks (PASS/FLAG/INFO rows); Notes; Files; Truth when
%   simulated. Suggested Noise settings are written as text only.
if nargin<1 || isempty(source)
    source = 'simulate';
end
if nargin<2
    config = struct();
end
navigationDirectory = fileparts(mfilename('fullpath'));
addpath(fullfile(navigationDirectory,'functions','aux_Calibration'));
c = applyDefaults(config);
notes = {};
files = struct();
output = char(c.OutputDirectory);
if ~isempty(output) && ~isfolder(output)
    mkdir(output);
end
[settings,pinkFilter] = imuLoadSensorSettings(c.Simulation.Profile);

%% Log
simulated = (ischar(source) || isstring(source)) && strcmpi(source,'simulate');
if simulated
    simulation = struct('Mode','static','Duration',c.Simulation.Hours*3600, ...
        'Seed',c.Simulation.Seed,'Labels',false);
    if isfield(c.Simulation,'Noise'), simulation.Noise = c.Simulation.Noise; end
    if isfield(c.Simulation,'Ts'), simulation.Ts = c.Simulation.Ts; end
    simulatedLog = imuCalibrationSimulateLog(settings,pinkFilter,simulation);
    if c.Simulation.WriteLog && ~isempty(output)
        files.SimulatedLog = fullfile(output,[c.Name '-simulated-log.csv']);
        imuLogWrite(simulatedLog,files.SimulatedLog);
    end
    log = imuLogRead(simulatedLog);
    log.Info.Source = 'simulated';
else
    readOptions = c.Read;
    if ~isempty(c.TimeRange), readOptions.TimeRange = c.TimeRange; end
    log = imuLogRead(source,readOptions);
end

%% Record checks
checks = struct('Check',{},'Value',{},'Limit',{},'Result',{});
if ~isempty(log.Info.Gaps)
    switch c.GapPolicy
        case 'error'
            error('runImuAllan:Gaps','The record has %d time gaps.',numel(log.Info.Gaps));
        case 'longest'
            edges = [0 log.Info.Gaps numel(log.Time)];
            [~,longest] = max(diff(edges));
            keep = edges(longest)+1:edges(longest+1);
            notes{end+1} = sprintf(['%d time gaps: analysing the longest gap-free stretch, ' ...
                '%.2f of %.2f h.'],numel(log.Info.Gaps),(log.Time(keep(end)) - ...
                log.Time(keep(1)))/3600,log.Info.Duration/3600);
            log.Time = log.Time(keep);
            log.Acc = log.Acc(:,keep);
            log.Gyro = log.Gyro(:,keep);
            if ~isempty(log.Temperature), log.Temperature = log.Temperature(keep); end
    end
end
recordHours = (log.Time(end) - log.Time(1))/3600;
addCheck('Record length [h]',recordHours,'>= 3 (6 recommended)', ...
    flagIf(recordHours < 3 - 1e-3));         % (N-1)*Ts: one sample short of 3 h is 3 h
addCheck('Time gaps',numel(log.Info.Gaps),'0',flagIf(~isempty(log.Info.Gaps)));
addCheck('Timing jitter std(dt)/Ts',log.Info.Jitter,'<= 0.05',flagIf(log.Info.Jitter > 0.05));
Ts = median(diff(log.Time));
% Handling or bumps show as steps between consecutive 10 s block means; slow
% drift (random walk, temperature) does not, and is what the analysis measures.
window = max(1,round(10/Ts));
blocks = floor(size(log.Gyro,2)/window);
if blocks >= 2
    gyroBlocks = squeeze(mean(reshape(log.Gyro(:,1:blocks*window),3,window,blocks),2));
    accBlocks = squeeze(mean(reshape(log.Acc(:,1:blocks*window),3,window,blocks),2));
    rateStep = rad2deg(max(vecnorm(diff(gyroBlocks,1,2))));
    u = accBlocks./vecnorm(accBlocks);
    tiltStep = max(acosd(min(1,sum(u(:,1:end-1).*u(:,2:end),1))));
    addCheck('Largest step between 10 s means: rate [deg/s]',rateStep,'<= 0.05', ...
        flagIf(rateStep > 0.05));
    addCheck('Largest step between 10 s means: gravity direction [deg]',tiltStep,'<= 0.1', ...
        flagIf(tiltStep > 0.1));
    addCheck('Accelerometer mean drift over the record [mg]', ...
        max(max(accBlocks,[],2) - min(accBlocks,[],2))/9.80665e-3,'info','INFO');
end
if ~isempty(log.Temperature)
    temperatureRange = max(log.Temperature) - min(log.Temperature);
    addCheck('Temperature range [K]',temperatureRange,'<= 2', ...
        flagIf(temperatureRange > 2));
    if temperatureRange > 2
        notes{end+1} = ['Temperature drift shows up as random walk / ramp at long tau: ' ...
            'compare with the thermal test (T6).'];
    end
end

%% Decimation and Allan deviation
M = c.Decimate;
x = struct('Gyro',log.Gyro,'Acc',log.Acc);
if M > 1
    N = floor(size(log.Gyro,2)/M);
    for name = {'Gyro','Acc'}
        v = x.(name{1})(:,1:N*M);
        x.(name{1}) = squeeze(mean(reshape(v,3,M,N),2));
    end
    Ts = Ts*M;
    notes{end+1} = sprintf('Block-averaged by %d: shortest tau %.3g s.',M,Ts);
end
kinds = struct('Gyro','gyro','Acc','accel');
sensors = struct();
for k = 1:numel(c.Sensors)
    name = c.Sensors{k};
    [tau,adev,relativeError] = imuAllanDeviation(x.(name),Ts);
    fit = imuAllanFit(tau,adev,relativeError,struct('Terms',{c.Terms},'Kind',kinds.(name)));
    X = settings.(name);
    entry = struct();
    entry.Tau = tau;
    entry.Adev = adev;
    entry.RelativeError = relativeError;
    entry.Fit = fit;
    entry.Settings = struct('WhitePSD',X.Noise.White.PSD(:).*ones(3,1), ...
        'AllanN',X.Noise.White.PSD(:).*ones(3,1)/sqrt(2), ...
        'BrownSigma',X.Noise.Brown.Sigma(:),'PinkSigma',X.Noise.Pink.Sigma(:));
    ratioN = fit.N./entry.Settings.AllanN;
    addCheck(sprintf('%s white noise N / sensorSettings PSD/sqrt(2) (max axis)',name), ...
        max(ratioN),'<= 1.2',flagIf(max(ratioN) > 1.2));
    unresolved = fit.K == 0;
    if any(unresolved)
        notes{end+1} = sprintf(['%s random walk K not resolved on axis %s: the record is ' ...
            'too short or the walk too small; keep the setting.'],name,mat2str(find(unresolved).'));
    end
    sensors.(name) = entry;
end

report.Name = c.Name;
report.Created = char(datetime('now','TimeZone','UTC','Format','yyyy-MM-dd''T''HH:mm:ss''Z'''));
report.Source = log.Info.Source;
report.Duration = log.Time(end) - log.Time(1);
report.Ts = Ts;
report.Sensors = sensors;
report.Checks = checks;
report.Passed = ~any(strcmp({checks.Result},'FAIL'));
report.LogInfo = log.Info;
report.Config = c;
if simulated
    report.Truth = truthComparison();
end
report.Notes = notes;
report.SuggestedSettings = suggestedSettings();
if ~isempty(output)
    files.Report = fullfile(output,[c.Name '-report.json']);
    files.SuggestedSettings = fullfile(output,[c.Name '-suggested-settings.txt']);
    if c.Plot
        for k = 1:numel(c.Sensors)
            name = c.Sensors{k};
            files.([name 'Figure']) = fullfile(output,sprintf('%s-%s.png',c.Name,lower(name)));
            plotAllan(name,sensors.(name),files.([name 'Figure']));
        end
    end
    report.Files = files;
    writeText(files.SuggestedSettings,report.SuggestedSettings);
    writeText(files.Report,jsonencode(report,'PrettyPrint',true));
else
    report.Files = files;
end
if c.Verbose
    printSummary();
end

    % ---------------------------------------------------------------------
    function addCheck(check,value,limit,result)
        checks(end+1) = struct('Check',check,'Value',value,'Limit',limit,'Result',result);
    end

    function t = truthComparison()
        t.Note = ['Expected N includes the quantization LSB^2/12 of the white noise; ' ...
            'expected K = Noise.Brown.Sigma. Pink noise is not a pure 1/f process (SEN-11).'];
        for kk = 1:numel(c.Sensors)
            nm = c.Sensors{kk};
            X = settings.(nm);
            if isfield(c.Simulation,'Ts') && ~isempty(c.Simulation.Ts)
                Tsim = c.Simulation.Ts;
            else
                Tsim = X.Ts;
            end
            variance = X.Noise.White.PSD(:).^2/(2*Tsim).*ones(3,1);
            expectedN = sqrt((variance + X.Quant^2/12)*Tsim);
            t.(nm).ExpectedN = expectedN;
            t.(nm).RatioN = sensors.(nm).Fit.N./expectedN;
            t.(nm).ExpectedK = X.Noise.Brown.Sigma(:);
            t.(nm).RatioK = sensors.(nm).Fit.K./X.Noise.Brown.Sigma(:);
        end
    end

    function content = suggestedSettings()
        lines = {
            sprintf('%% Suggested noise settings from Allan analysis "%s" (%s), %.2f h record.', ...
            c.Name,report.Created,report.Duration/3600)
            '% NOT APPLIED. sensorSettings.m uses a one-sided density: PSD = sqrt(2)*N.'
            '% MEKF.sigma_bg / sigma_ba (mekfSettings.m) are matched to the Brown terms.'
            ''};
        if isfield(sensors,'Gyro')
            f = sensors.Gyro.Fit;
            lines = [lines; {
                sprintf('Sensor.Gyro.Noise.White.PSD = %.4g;  %% [rad/s/sqrt(Hz)] mean of %s (%.4g deg/s/sqrt(Hz))', ...
                mean(f.EquivalentPSD),mat2str(f.EquivalentPSD.',4),rad2deg(mean(f.EquivalentPSD)))
                sprintf('Sensor.Gyro.Noise.Brown.Sigma = %s;  %% [rad/s/sqrt(s)]',mat2str(f.K,4))
                sprintf('MEKF.sigma_bg = %.4g;  %% largest axis',max(f.K))
                sprintf('%% Gyro bias instability B = %s rad/s (%s deg/h); Pink.Sigma is not the same quantity.', ...
                mat2str(f.B.',3),mat2str(rad2deg(f.B.')*3600,3))
                ''}];
        end
        if isfield(sensors,'Acc')
            f = sensors.Acc.Fit;
            lines = [lines; {
                sprintf('Sensor.Acc.Noise.White.PSD = %s;  %% [m/s^2/sqrt(Hz)] (%s ug/sqrt(Hz))', ...
                mat2str(f.EquivalentPSD,4),mat2str(f.EquivalentPSD.'/9.80665e-6,4))
                sprintf('Sensor.Acc.Noise.Brown.Sigma = %s;  %% [m/s^2/sqrt(s)]',mat2str(f.K,4))
                sprintf('MEKF.sigma_ba = %.4g;  %% largest axis',max(f.K))
                sprintf('%% Accel bias instability B = %s m/s^2 (%s mg).', ...
                mat2str(f.B.',3),mat2str(f.B.'/9.80665e-3,3))}];
        end
        content = strjoin(lines,newline);
    end

    function printSummary()
        fprintf('\nAllan analysis "%s" (%s): %.2f h at %.4g s\n',c.Name,report.Source, ...
            report.Duration/3600,Ts);
        for kk = 1:numel(c.Sensors)
            nm = c.Sensors{kk};
            f = sensors.(nm).Fit.Conventional;
            if strcmp(nm,'Gyro')
                fprintf(['  Gyro: ARW %s deg/sqrt(h), bias instability %s deg/h, ' ...
                    'RRW %s deg/h/sqrt(h)\n'],mat2str(f.ARW_deg_per_sqrth.',3), ...
                    mat2str(f.BiasInstability_deg_per_h.',3),mat2str(f.RRW_deg_per_h_per_sqrth.',3));
            else
                fprintf(['  Acc:  VRW %s m/s/sqrt(h), bias instability %s mg, ' ...
                    'bias random walk %s mg/sqrt(h)\n'],mat2str(f.VRW_m_per_s_per_sqrth.',3), ...
                    mat2str(f.BiasInstability_mg.',3),mat2str(f.BiasRandomWalk_mg_per_sqrth.',3));
            end
        end
        for r = 1:numel(checks)
            fprintf('  %-4s %s: %s (limit %s)\n',checks(r).Result,checks(r).Check, ...
                num2str(checks(r).Value,4),checks(r).Limit);
        end
        if simulated
            for kk = 1:numel(c.Sensors)
                nm = c.Sensors{kk};
                fprintf('  Truth %s: N/expected %s, K/expected %s\n',nm, ...
                    mat2str(report.Truth.(nm).RatioN.',3),mat2str(report.Truth.(nm).RatioK.',3));
            end
        end
        for n = 1:numel(notes)
            fprintf('  Note: %s\n',notes{n});
        end
    end
end

%% Local functions
function c = applyDefaults(config)
c = struct('Sensors',{{'Gyro','Acc'}},'Terms',{{'Q','N','B','K','R'}},'Decimate',1, ...
    'GapPolicy','longest','TimeRange',[],'Read',struct(),'OutputDirectory','', ...
    'Name','imu-allan','Plot',[],'Verbose',true,'Simulation',struct());
names = fieldnames(config);
for i = 1:numel(names)
    c.(names{i}) = config.(names{i});
end
simulationDefaults = struct('Hours',6,'Profile','stressed','Seed',1,'WriteLog',false);
names = fieldnames(simulationDefaults);
for i = 1:numel(names)
    if ~isfield(c.Simulation,names{i}) || isempty(c.Simulation.(names{i}))
        c.Simulation.(names{i}) = simulationDefaults.(names{i});
    end
end
if isempty(c.Plot)
    c.Plot = ~isempty(c.OutputDirectory);
end
if ischar(c.Sensors) || isstring(c.Sensors)
    c.Sensors = cellstr(c.Sensors);
end
c.GapPolicy = lower(c.GapPolicy);
end

function plotAllan(name,entry,file)
fig = figure('Visible','off','Position',[100 100 900 600]);
cleanupFigure = onCleanup(@() close(fig));
ax = axes(fig);
colors = lines(3);
axisNames = 'xyz';
hold(ax,'on');
for a = 1:3
    y = entry.Adev(a,:);
    e = entry.RelativeError.*y;
    errorbar(ax,entry.Tau,y,e,'o','Color',colors(a,:),'MarkerSize',3, ...
        'DisplayName',sprintf('%s measured',axisNames(a)));
    loglog(ax,entry.Tau,entry.Fit.Model(a,:),'-','Color',colors(a,:), ...
        'DisplayName',sprintf('%s fit',axisNames(a)));
end
loglog(ax,entry.Tau,mean(entry.Settings.AllanN)./sqrt(entry.Tau),'k:', ...
    'DisplayName','sensorSettings white noise');
set(ax,'XScale','log','YScale','log');
grid(ax,'on');
xlabel(ax,'\tau [s]');
if strcmp(name,'Gyro')
    ylabel(ax,'Allan deviation [rad/s]');
    f = entry.Fit.Conventional;
    title(ax,sprintf('Gyro: ARW %.3g deg/\\surdh, BI %.3g deg/h, RRW %.3g deg/h/\\surdh (x)', ...
        f.ARW_deg_per_sqrth(1),f.BiasInstability_deg_per_h(1),f.RRW_deg_per_h_per_sqrth(1)));
else
    ylabel(ax,'Allan deviation [m/s^2]');
    f = entry.Fit.Conventional;
    title(ax,sprintf('Accel: VRW %.3g m/s/\\surdh, BI %.3g mg, RW %.3g mg/\\surdh (x)', ...
        f.VRW_m_per_s_per_sqrth(1),f.BiasInstability_mg(1),f.BiasRandomWalk_mg_per_sqrth(1)));
end
legend(ax,'Location','southwest','NumColumns',2);
print(fig,file,'-dpng','-r110');
end

function r = flagIf(bad)
if bad, r = 'FLAG'; else, r = 'PASS'; end
end

function writeText(file,text)
fid = fopen(file,'w');
assert(fid >= 0,'runImuAllan:File','Cannot write %s.',file);
closeFile = onCleanup(@() fclose(fid));
fwrite(fid,text);
end
