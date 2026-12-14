function report = checkPostFlightAnalysis(outputDirectory)
%CHECKPOSTFLIGHTANALYSIS Checks of the PA-15 post-flight analysis tool.
% report = checkPostFlightAnalysis() runs runPostFlightAnalysis on the
% nominal IREC flight (pad to landing) and checks:
%   P1 every figure (10 PNG), the PDF and summary.json are written;
%   P2 every log group the figures use is present in a default run;
%   P3 truth events are found and ordered (rail exit < burnout < apogee <
%      drogue < main < landing) and the apogee event equals the height peak;
%   P4 the added signal logging does not change the flight: a plain run
%      (no logging specification) gives the same RocketPlantState;
%   P5 error conventions, estimate minus truth: |attitude error| equals
%      2 sin(angle/2) of the DCM difference; the Down error equals minus the
%      Navigation height error from the independent RocketPlantState truth;
%   P6 with every optional log group marked missing the figures are still
%      written (panels say "not available");
%   P7 the model is not modified (file SHA-256 and dirty flag);
%   P8 apogee reported four ways (PA-16): the physical apogee equals the
%      height peak, the Navigation peak, the onboard detection and the
%      logger reading are present, the detection follows the apogee and the
%      logger peaks at it;
%   P9 consistency by phase (PA-04): the summary's coast attitude NEES/3
%      equals the mean of the per-sample NEES the figures plot;
%   INFO rows: the flight numbers of summary.json.
% report = checkPostFlightAnalysis(outputDirectory) also writes
% post-flight-analysis-checks.json and keeps the figures there.
% Runtime: about 5-8 min (model build, one flight to landing, one 30 s flight).

if nargin < 1, outputDirectory = ''; end
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
modelName = 'NavigationRocketPlant';
modelFile = fullfile(root,'models',[modelName '.slx']);
previousPath = path; baseBefore = evalin('base','who');
fileGen = Simulink.fileGenControl('getConfig');
workFolder = tempname; mkdir(workFolder);
wasLoaded = bdIsLoaded(modelName);
cleanup = onCleanup(@() restoreState(previousPath,baseBefore,fileGen,workFolder,wasLoaded,modelName)); %#ok<NASGU>
Simulink.fileGenControl('set','CacheFolder',fullfile(workFolder,'cache'), ...
    'CodeGenFolder',fullfile(workFolder,'cache'),'createDir',true);
rows = struct('Id',{},'Name',{},'Value',{},'Expected',{},'Tolerance',{},'Result',{},'Source',{});
shaBefore = fileSha256(modelFile);
load_system(modelFile);

figureFolder = outputDirectory;
if isempty(figureFolder), figureFolder = fullfile(workFolder,'figures'); end
figureFolder = fullfile(figureFolder,'irec');
r = runPostFlightAnalysis(struct('OutputDirectory',figureFolder,'KeepOutput',true));
D = r.Data; sm = r.Summary; ev = sm.Events;

%% P1 files
names = {'01-trajectory','02-flight-condition','03-navigation-errors','03b-navigation-errors-full-flight', ...
    '04-bias-and-scale-states','05-consistency','06-sensors','07-airbrake','08-flight-phase','09-recovery'};
pngs = fullfile(figureFolder,strcat(names,'.png'));
sizes = cellfun(@(p) fileSize(p),pngs);
ok1 = all(sizes > 20e3) && isfile(fullfile(figureFolder,'post-flight-figures.pdf')) && ...
    isfile(fullfile(figureFolder,'summary.json'));
add('P1','10 PNG figures (> 20 kB each), the PDF and summary.json written',min(sizes),20e3,'> 20 kB',ok1,figureFolder);

%% P2 log groups
groups = fieldnames(D.Has); present = cellfun(@(g) D.Has.(g),groups);
add('P2','every log group present in a default run',nnz(present),numel(groups),'all', ...
    all(present),strjoin(groups(~present).',', '));

%% P3 events
order = [ev.RailExit ev.Burnout ev.Apogee ev.Drogue ev.Main ev.Landing];
dt = median(diff(D.t));
add('P3a','events found and ordered: rail exit < burnout < apogee < drogue < main < landing',order,NaN, ...
    'increasing',all(isfinite(order)) && all(diff(order) > 0),'seconds since ignition');
add('P3b','apogee event vs height-peak sample',abs(ev.Apogee - sm.ApogeeTimeS),0,'<= 1 step', ...
    abs(ev.Apogee - sm.ApogeeTimeS) <= dt + 1e-9,'s');

%% P4 logging does not change the flight
vars = D.Vars; stop = vars.Rocket.IgnitionTime + 30;
in = Simulink.SimulationInput(modelName);
in = in.setModelParameter('InitFcn','','FastRestart','off','LoadExternalInput','off', ...
    'CaptureErrors','on','ReturnWorkspaceOutputs','on','StartTime','0','StopTime',num2str(stop,17));
wsInfo = whos(get_param(modelName,'ModelWorkspace')); wsNames = {wsInfo.name};
for name = fieldnames(vars).'
    if ismember(name{1},wsNames), in = in.setVariable(name{1},vars.(name{1}),'Workspace',modelName);
    else, in = in.setVariable(name{1},vars.(name{1})); end
end
plain = sim(in);
assert(isempty(plain.ErrorMessage),'PostFlightCheck:Simulation','%s',plain.ErrorMessage);
xp = squeezeRows(plain.RocketPlantState); np = size(xp,1);
xl = squeezeRows(r.Out.RocketPlantState);
diff4 = max(abs(xp - xl(1:np,:)),[],'all');
add('P4','RocketPlantState with vs without the added logging (first 30 s of flight)',diff4,0,'== 0', ...
    diff4 == 0,sprintf('%d samples',np));

%% P5 error conventions
n = numel(D.T); angleErr = zeros(n,1);
for k = 1:n
    C = quatToDcm(D.Nav.Quat(k,:).').'*quatToDcm(D.Truth.QuatEnv(k,:).');
    angleErr(k) = acos(min(1,max(-1,(trace(C) - 1)/2)));
end
e5a = max(abs(vecnorm(D.Err.Att,2,2) - 2*sin(angleErr/2)));
add('P5a','|attitude error| = 2 sin(angle/2) of the DCM difference',e5a,0,'<= 1e-9',e5a <= 1e-9,'rad');
heightError = D.Derived.HeightNav - D.Truth.HeightAGL;   % RocketPlantState truth, independent of Enviroment port 5
e5b = max(abs(D.Err.Pos(:,3) + heightError));
add('P5b','Down error = -(Navigation height - truth height), estimate minus truth',e5b,0,'<= 1e-6',e5b <= 1e-6,'m');

%% P6 missing logs
D6 = D;
for g = {'TruthSensors','Sensors','Navigation','Covariance','Innovations','Phase','Airbrake','Temperature'}
    D6.Has.(g{1}) = false;
end
D6.Logs.Baro.X = [];
folder6 = fullfile(workFolder,'missing');
try
    files6 = postFlightFigures(D6,folder6,struct('Pdf',false));
    ok6 = numel(files6) == 11 && all(cellfun(@isfile,files6)); msg6 = '';
catch e
    ok6 = false; files6 = {}; msg6 = e.message;
end
add('P6','figures written with every optional log group missing',numel(files6),11,'== 11 files',ok6,msg6);

%% P7 model untouched
shaAfter = fileSha256(modelFile);
add('P7','model file unchanged and not dirty',double(~strcmp(shaBefore,shaAfter)) + ...
    double(strcmp(get_param(modelName,'Dirty'),'on')),0,'== 0', ...
    strcmp(shaBefore,shaAfter) && strcmp(get_param(modelName,'Dirty'),'off'),shaAfter(1:12));

%% P8 apogee reported four ways (PA-16)
ap = sm.Apogee;
ok8a = abs(ap.Physical.HeightM - sm.ApogeeHeightAGLM) <= 1e-9 && ...
    all(isfinite([ap.Estimated.PeakM ap.Estimated.PeakTimeS ap.Detection.TimeS ap.Logger.PeakM ap.Logger.PeakTimeS]));
add('P8a','apogee four ways: physical = the height peak; Navigation peak, detection and logger reported', ...
    [ap.Physical.HeightM ap.Estimated.PeakM ap.Logger.PeakM],NaN,'all finite',ok8a,'summary.Apogee');
add('P8b','onboard detection (DESCENT) after the physical apogee',ap.Detection.LatencyS,NaN, ...
    '0 <= latency < 3 s',ap.Detection.LatencyS >= 0 && ap.Detection.LatencyS < 3,'FlightPhase');
add('P8c','logger peak (lowest static pressure) at the physical apogee',ap.Logger.PeakTimeS - ap.Physical.TimeS,0, ...
    '|dt| <= 0.1 s',abs(ap.Logger.PeakTimeS - ap.Physical.TimeS) <= 0.1,'WeatherTruth pressure');

%% P9 consistency by phase (PA-04)
okFields = isfield(sm,'Consistency') && all(isfield(sm.Consistency,{'Boost','Coast','Descent'}));
coast = D.T >= ev.Burnout & D.T < ev.Apogee;
e9 = Inf;
if okFields
    e9 = abs(sm.Consistency.Coast.Attitude.ANEES - mean(D.Err.Nees(coast,1)));
    okFields = okFields && sm.Consistency.Boost.Velocity.Samples > 0 && sm.Consistency.Coast.Position.Samples == nnz(coast);
end
add('P9','summary coast attitude NEES/3 equals the figure''s per-sample NEES over the coast window',e9,0, ...
    '<= 1e-9',okFields && e9 <= 1e-9,'summary.Consistency vs D.Err.Nees');

%% INFO
add('I1','apogee [m AGL] / time [s]',[sm.ApogeeHeightAGLM sm.ApogeeTimeS],NaN,'info',[],'truth');
add('I2','rail exit speed / max speed [m/s] / max Mach',[sm.RailExitSpeedMps sm.MaxSpeedMps sm.MaxMach],NaN,'info',[],'truth');
add('I3','Navigation at apogee: attitude [deg], velocity [m/s], position [m]', ...
    [sm.ApogeeAttitudeErrorDeg sm.ApogeeVelocityErrorMps sm.ApogeePositionErrorM],NaN,'info',[],'estimate - truth');
L = sm.PhaseLatencyS;
add('I4','phase latency: BOOST-liftoff, COAST-burnout, DESCENT-apogee [s]', ...
    [L.BoostMinusLiftoff L.CoastMinusBurnout L.DescentMinusApogee],NaN,'info',[],'FlightPhase');
add('I5','descent drogue / main [m/s], analytic',[sm.DrogueDescentMps sm.DrogueTerminalMps sm.MainDescentMps sm.MainTerminalMps], ...
    NaN,'info',[],'truth');
add('I6','landing time [s] / range [m]',[ev.Landing sm.LandingRangeM],NaN,'info',[],'truth');
add('I7','GNSS / magnetometer updates rejected',[sm.GnssRejected sm.MagRejected],NaN,'info',[],'innovation logs');
add('I8','apogee [m]: physical, Navigation peak, Navigation at detection, logger; detection latency [s]', ...
    [ap.Physical.HeightM ap.Estimated.PeakM ap.Detection.NavigationHeightM ap.Logger.PeakM ap.Detection.LatencyS], ...
    NaN,'info',[],'summary.Apogee');
cs = sm.Consistency;
add('I9','NEES/3 boost, coast (attitude, velocity, position)',[cs.Boost.Attitude.ANEES cs.Boost.Velocity.ANEES ...
    cs.Boost.Position.ANEES cs.Coast.Attitude.ANEES cs.Coast.Velocity.ANEES cs.Coast.Position.ANEES],NaN,'info',[], ...
    '1 = consistent');
add('I10','95 % coverage boost, coast (attitude, velocity, position)',[cs.Boost.Attitude.Coverage95 ...
    cs.Boost.Velocity.Coverage95 cs.Boost.Position.Coverage95 cs.Coast.Attitude.Coverage95 ...
    cs.Coast.Velocity.Coverage95 cs.Coast.Position.Coverage95],NaN,'info',[],'0.95 = consistent');
nis = sm.InnovationNisPerDof;
add('I11','mean NIS per dof after ignition: GNSS, magnetometer, barometer',[nis.Gnss nis.Magnetometer nis.Barometer], ...
    NaN,'info',[],'accepted updates');

%% Report
resultList = {rows.Result}; failed = strcmp(resultList,'FAIL');
report = struct('Passed',~any(failed),'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'PassCount',nnz(strcmp(resultList,'PASS')),'FailCount',nnz(failed), ...
    'InfoCount',nnz(strcmp(resultList,'INFO')),'Checks',rows,'Summary',sm);
if ~isempty(outputDirectory)
    fid = fopen(fullfile(outputDirectory,'post-flight-analysis-checks.json'),'w');
    assert(fid >= 0,'PostFlightCheck:Output','Cannot write the JSON report.');
    fwrite(fid,jsonencode(report,'PrettyPrint',true)); fclose(fid);
end
fprintf('Post-flight analysis checks: %d PASS, %d FAIL, %d INFO\n', ...
    report.PassCount,report.FailCount,report.InfoCount);
assert(report.Passed,'PostFlightCheck:Failed','Post-flight analysis checks failed: %s.', ...
    strjoin(unique({rows(failed).Id},'stable'),', '));

    function add(id,name,value,expected,tolerance,passed,source)
        if isempty(passed), result = 'INFO'; elseif passed, result = 'PASS'; else, result = 'FAIL'; end
        rows(end+1) = struct('Id',id,'Name',name,'Value',value,'Expected',expected, ...
            'Tolerance',tolerance,'Result',result,'Source',source);
        fprintf('%s %s %s: value %s, expected %s (%s)\n',result,id,name, ...
            mat2str(value,6),mat2str(expected,6),tolerance);
    end
end

function X = squeezeRows(ts)
d = double(ts.Data); n = numel(ts.Time);
if ndims(d) == 3, d = reshape(d,[],size(d,3)).'; end
if size(d,1) ~= n, d = d.'; end
X = d;
end

function s = fileSize(p)
if isfile(p), info = dir(p); s = info.bytes; else, s = 0; end
end

function h = fileSha256(file)
fid = fopen(file,'r'); bytes = fread(fid,inf,'*uint8'); fclose(fid);
md = java.security.MessageDigest.getInstance('SHA-256'); md.update(bytes);
h = sprintf('%02x',typecast(md.digest(),'uint8'));
end

function restoreState(previousPath,baseBefore,fileGen,workFolder,wasLoaded,modelName)
if ~wasLoaded && bdIsLoaded(modelName), close_system(modelName,0); end
Simulink.fileGenControl('setConfig','config',fileGen);
path(previousPath);
added = setdiff(evalin('base','who'),baseBefore);
if ~isempty(added), evalin('base',['clear ' strjoin(added(:).',' ')]); end
if isfolder(workFolder), try, rmdir(workFolder,'s'); catch, end, end
end
