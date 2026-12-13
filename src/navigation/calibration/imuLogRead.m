function log = imuLogRead(source,options)
%IMULOGREAD Read a real (or simulated) IMU log into the calibration format.
% log = imuLogRead(source) reads a bench log and returns
%   log.Time         1xN [s], strictly increasing
%   log.Acc          3xN [m/s^2]
%   log.Gyro         3xN [rad/s]
%   log.Temperature  1xN [degC] or []
%   log.Label        1xN string ("" where unlabeled) or []
%   log.Mag          3xN [T] or [] (magnetometer, test T10); NaN where a row
%                    has no magnetometer sample
%   log.Info         source, sample period, jitter, gaps, conversions
% source is a .csv/.txt file (header row with column names), a .mat file
% (a variable "log" in this format, or a table), a table, or a log struct
% (returned after the same checks).
%
% log = imuLogRead(source,options) adapts it to the logger output:
%   Columns      struct of column names (defaults in brackets):
%                Time ['t'], Acc [{'ax','ay','az'}], Gyro [{'gx','gy','gz'}],
%                Temperature ['temp'], Label ['label'], GyroTime [''] (a
%                separate gyro time column: the accelerometer and
%                temperature are then interpolated onto the gyro times,
%                since the BMI088 accel and gyro are separate dies),
%                Mag [{'mx','my','mz'}] (read when all three exist; an
%                error if set explicitly and missing), MagTime [''] (a
%                separate magnetometer time column: its valid samples are
%                interpolated linearly onto the log time base, NaN outside
%                their span). Without MagTime the magnetometer columns are
%                taken row by row; empty cells (no fresh reading) stay NaN.
%   TimeUnit     's' (default), 'ms', 'us' or 'ns'
%   AccUnit      'm/s^2' (default), 'g' (x 9.80665) or 'counts'
%   GyroUnit     'rad/s' (default), 'deg/s' or 'counts'
%   AccRange     BMI088 accel range [g] for counts: 3, 6, 12, 24 (default
%                24, 1365 LSB/g); or AccSensitivity [LSB/g] directly
%   GyroRange    BMI088 gyro range [deg/s] for counts: 125 ... 2000 (default
%                2000, 16.384 LSB/(deg/s)); or GyroSensitivity [LSB/(deg/s)]
%   MagUnit      'T' (default), 'uT', 'nT', 'gauss', 'mgauss' or 'counts'
%   MagRange     LIS3MDL range [gauss] for counts: 4, 8, 12, 16 (default 16,
%                1711 LSB/gauss, as Sensor.Mag.Sensitivity in
%                sensorSettings.m); or MagSensitivity [LSB/gauss] directly
%   AxisMap      3x3 signed permutation applied to both BMI088 triads (chip
%                axes -> board/body axes), or AccAxisMap / GyroAxisMap
%                separately
%   MagAxisMap   the same for the magnetometer, a separate chip: it does NOT
%                follow AxisMap (default identity). T10 estimates the rotation
%                to the accelerometer frame anyway; a wrong map shows up as a
%                large rotation in the calibration report.
%   TimeRange    [t0 t1] keep only this window, in seconds from the first
%                sample (e.g. [600 inf] drops a 10 min warm-up)
% Duplicate timestamps are removed. Backward time steps are an error (an
% unwrapped counter is needed). Gaps longer than 1.5 sample periods are
% reported in Info.Gaps (indices of the sample before each gap); the
% calibration and Allan tools exclude them.
if nargin<2
    options = struct();
end
g0 = 9.80665;
columns = struct('Time','t','Acc',{{'ax','ay','az'}},'Gyro',{{'gx','gy','gz'}}, ...
    'Temperature','temp','Label','label','GyroTime','','Mag',{{'mx','my','mz'}},'MagTime','');
magColumnsGiven = false;
if isfield(options,'Columns')
    names = fieldnames(options.Columns);
    for i = 1:numel(names)
        columns.(names{i}) = options.Columns.(names{i});
    end
    magColumnsGiven = isfield(options.Columns,'Mag') && ~isempty(options.Columns.Mag);
end

info = struct('Source','','Conversion','');
if isstruct(source) && isfield(source,'Acc')
    log = source;
    info.Source = 'struct';
    if isfield(source,'Info') && isfield(source.Info,'Source')
        info.Source = source.Info.Source;
    end
    t = log.Time(:).';
    acc = log.Acc;
    gyro = log.Gyro;
    temperature = getField(log,'Temperature');
    label = getField(log,'Label');
    mag = getField(log,'Mag');
    tGyro = [];
    tMag = [];
else
    T = toTable(source,columns.Label);
    if ischar(source) || isstring(source)
        info.Source = char(source);
    else
        info.Source = 'table';
    end
    t = column(T,columns.Time).';
    acc = [column(T,columns.Acc{1}) column(T,columns.Acc{2}) column(T,columns.Acc{3})].';
    gyro = [column(T,columns.Gyro{1}) column(T,columns.Gyro{2}) column(T,columns.Gyro{3})].';
    temperature = [];
    if ~isempty(columns.Temperature) && any(strcmp(T.Properties.VariableNames,columns.Temperature))
        temperature = column(T,columns.Temperature).';
    end
    label = [];
    if ~isempty(columns.Label) && any(strcmp(T.Properties.VariableNames,columns.Label))
        label = string(T.(columns.Label)).';
        label(ismissing(label)) = "";
        label = strtrim(label);
    end
    tGyro = [];
    if ~isempty(columns.GyroTime)
        tGyro = column(T,columns.GyroTime).';
    end
    mag = [];
    tMag = [];
    if magColumnsGiven || all(ismember(columns.Mag,T.Properties.VariableNames))
        mag = [column(T,columns.Mag{1}) column(T,columns.Mag{2}) column(T,columns.Mag{3})].';
        if ~isempty(columns.MagTime)
            tMag = column(T,columns.MagTime).';
        end
    end
end

% Units.
timeScale = struct('s',1,'ms',1e-3,'us',1e-6,'ns',1e-9);
timeUnit = opt(options,'TimeUnit','s');
assert(isfield(timeScale,timeUnit),'imuLogRead:TimeUnit','Unknown TimeUnit ''%s''.',timeUnit);
t = t*timeScale.(timeUnit);
tGyro = tGyro*timeScale.(timeUnit);
tMag = tMag*timeScale.(timeUnit);
conversion = {};
switch lower(opt(options,'AccUnit','m/s^2'))
    case {'m/s^2','m/s2','si'}
    case 'g'
        acc = acc*g0;
        conversion{end+1} = 'acc g -> m/s^2';
    case 'counts'
        accRanges = [3 6 12 24; 10920 5460 2730 1365];
        sensitivity = opt(options,'AccSensitivity',[]);
        if isempty(sensitivity)
            range = opt(options,'AccRange',24);
            assert(any(accRanges(1,:)==range),'imuLogRead:AccRange', ...
                'AccRange must be 3, 6, 12 or 24 g.');
            sensitivity = accRanges(2,accRanges(1,:)==range);
        end
        acc = acc/sensitivity*g0;
        conversion{end+1} = sprintf('acc counts / %g LSB/g',sensitivity);
    otherwise
        error('imuLogRead:AccUnit','Unknown AccUnit ''%s''.',options.AccUnit);
end
switch lower(opt(options,'GyroUnit','rad/s'))
    case {'rad/s','si'}
    case 'deg/s'
        gyro = deg2rad(gyro);
        conversion{end+1} = 'gyro deg/s -> rad/s';
    case 'counts'
        gyroRanges = [125 250 500 1000 2000; 262.144 131.072 65.536 32.768 16.384];
        sensitivity = opt(options,'GyroSensitivity',[]);
        if isempty(sensitivity)
            range = opt(options,'GyroRange',2000);
            assert(any(gyroRanges(1,:)==range),'imuLogRead:GyroRange', ...
                'GyroRange must be 125, 250, 500, 1000 or 2000 deg/s.');
            sensitivity = gyroRanges(2,gyroRanges(1,:)==range);
        end
        gyro = deg2rad(gyro/sensitivity);
        conversion{end+1} = sprintf('gyro counts / %g LSB/(deg/s)',sensitivity);
    otherwise
        error('imuLogRead:GyroUnit','Unknown GyroUnit ''%s''.',options.GyroUnit);
end
accMap = opt(options,'AccAxisMap',opt(options,'AxisMap',eye(3)));
gyroMap = opt(options,'GyroAxisMap',opt(options,'AxisMap',eye(3)));
checkAxisMap(accMap,'AccAxisMap');
checkAxisMap(gyroMap,'GyroAxisMap');
acc = accMap*acc;
gyro = gyroMap*gyro;
if ~isequal(accMap,eye(3)) || ~isequal(gyroMap,eye(3))
    conversion{end+1} = 'axis map applied';
end
if ~isempty(mag)
    assert(size(mag,1)==3,'imuLogRead:Mag','log.Mag must be 3xN.');
    gaussToT = 1e-4;
    switch lower(opt(options,'MagUnit','T'))
        case {'t','si'}
        case {'ut','microtesla'}
            mag = mag*1e-6;
            conversion{end+1} = 'mag uT -> T';
        case 'nt'
            mag = mag*1e-9;
            conversion{end+1} = 'mag nT -> T';
        case 'gauss'
            mag = mag*gaussToT;
            conversion{end+1} = 'mag gauss -> T';
        case 'mgauss'
            mag = mag*1e-3*gaussToT;
            conversion{end+1} = 'mag mgauss -> T';
        case 'counts'
            magRanges = [4 8 12 16; 6842 3421 2281 1711];   % LIS3MDL [gauss; LSB/gauss]
            sensitivity = opt(options,'MagSensitivity',[]);
            if isempty(sensitivity)
                range = opt(options,'MagRange',16);
                assert(any(magRanges(1,:)==range),'imuLogRead:MagRange', ...
                    'MagRange must be 4, 8, 12 or 16 gauss.');
                sensitivity = magRanges(2,magRanges(1,:)==range);
            end
            mag = mag/sensitivity*gaussToT;
            conversion{end+1} = sprintf('mag counts / %g LSB/gauss',sensitivity);
        otherwise
            error('imuLogRead:MagUnit','Unknown MagUnit ''%s''.',options.MagUnit);
    end
    magMap = opt(options,'MagAxisMap',eye(3));
    checkAxisMap(magMap,'MagAxisMap');
    mag = magMap*mag;
    if ~isequal(magMap,eye(3))
        conversion{end+1} = 'magnetometer axis map applied';
    end
end

% Separate gyro time base: interpolate the accelerometer onto it.
if ~isempty(tGyro)
    [t,keep] = uniqueIncreasing(t);
    acc = acc(:,keep);
    if ~isempty(temperature), temperature = temperature(keep); end
    if ~isempty(label), label = label(keep); end
    if ~isempty(mag) && isempty(tMag), mag = mag(:,keep); end
    [tGyro,keepGyro] = uniqueIncreasing(tGyro);
    gyro = gyro(:,keepGyro);
    inside = tGyro >= t(1) & tGyro <= t(end);
    tGyro = tGyro(inside);
    gyro = gyro(:,inside);
    acc = interp1(t,acc.',tGyro,'linear').';
    if ~isempty(temperature), temperature = interp1(t,temperature,tGyro,'linear'); end
    if ~isempty(label), label = label(interp1(t,1:numel(t),tGyro,'nearest')); end
    if ~isempty(mag) && isempty(tMag), mag = interp1(t,mag.',tGyro,'linear').'; end
    t = tGyro;
    conversion{end+1} = 'accelerometer interpolated onto gyro times';
end
% Separate magnetometer time base: interpolate its valid samples onto the
% log times (NaN outside their span).
if ~isempty(mag) && ~isempty(tMag)
    valid = isfinite(tMag) & all(isfinite(mag),1);
    [tValid,keepMag] = uniqueIncreasing(tMag(valid));
    magValid = mag(:,valid);
    magValid = magValid(:,keepMag);
    assert(numel(tValid) >= 2,'imuLogRead:Mag','Fewer than two valid magnetometer samples.');
    mag = interp1(tValid,magValid.',t,'linear',NaN).';
    conversion{end+1} = 'magnetometer interpolated onto the log times';
end

% Time checks: duplicates removed, backward steps rejected.
assert(all(isfinite(t)),'imuLogRead:Time','Non-finite timestamps.');
dt = diff(t);
assert(all(dt >= 0),'imuLogRead:TimeOrder', ...
    'Timestamps go backwards at %d place(s) (first at sample %d): unwrap the counter first.', ...
    nnz(dt < 0),find(dt < 0,1));
keep = [true dt > 0];
duplicates = nnz(~keep);
t = t(keep);
acc = acc(:,keep);
gyro = gyro(:,keep);
if ~isempty(temperature), temperature = temperature(keep); end
if ~isempty(label), label = label(keep); end
if ~isempty(mag), mag = mag(:,keep); end
if isfield(options,'TimeRange') && ~isempty(options.TimeRange)
    elapsed = t - t(1);
    inside = elapsed >= options.TimeRange(1) & elapsed <= options.TimeRange(2);
    t = t(inside);
    acc = acc(:,inside);
    gyro = gyro(:,inside);
    if ~isempty(temperature), temperature = temperature(inside); end
    if ~isempty(label), label = label(inside); end
    if ~isempty(mag), mag = mag(:,inside); end
end
if ~isempty(mag)
    assert(size(mag,2)==numel(t),'imuLogRead:Mag','log.Mag must have one column per sample.');
end
assert(numel(t) > 10 && all(isfinite(acc),'all') && all(isfinite(gyro),'all'), ...
    'imuLogRead:Data','Too few samples or non-finite IMU values.');
dt = diff(t);
Ts = median(dt);
gaps = find(dt > 1.5*Ts);

log = struct();
log.Time = t;
log.Acc = acc;
log.Gyro = gyro;
log.Temperature = temperature;
log.Label = label;
log.Mag = mag;
info.Samples = numel(t);
info.MagSamples = 0;
if ~isempty(mag)
    info.MagSamples = nnz(all(isfinite(mag),1));
end
info.Duration = t(end) - t(1);
info.Ts = Ts;
info.Jitter = std(dt)/Ts;
info.Gaps = gaps;
info.MaxGap = max([0 dt(gaps)]);
info.DuplicatesRemoved = duplicates;
info.Conversion = strjoin(conversion,'; ');
if Ts < 1e-4 || Ts > 1
    warning('imuLogRead:SamplePeriod', ...
        'Median sample period %.3g s looks wrong: check TimeUnit.',Ts);
end
log.Info = info;
end

function T = toTable(source,labelColumn)
if istable(source)
    T = source;
    return
end
file = char(source);
assert(isfile(file),'imuLogRead:File','File not found: %s',file);
[~,~,extension] = fileparts(file);
switch lower(extension)
    case {'.csv','.txt'}
        opts = detectImportOptions(file,'FileType','text');
        labelIndex = find(strcmpi(opts.VariableNames,labelColumn));
        if ~isempty(labelIndex)
            opts = setvartype(opts,opts.VariableNames(labelIndex),'string');
        end
        T = readtable(file,opts);
    case '.mat'
        S = load(file);
        names = fieldnames(S);
        if isfield(S,'log') && isstruct(S.log)
            L = S.log;
            T = table(L.Time(:),L.Acc(1,:).',L.Acc(2,:).',L.Acc(3,:).', ...
                L.Gyro(1,:).',L.Gyro(2,:).',L.Gyro(3,:).', ...
                'VariableNames',{'t','ax','ay','az','gx','gy','gz'});
            if isfield(L,'Temperature') && ~isempty(L.Temperature)
                T.temp = L.Temperature(:);
            end
            if isfield(L,'Label') && ~isempty(L.Label)
                T.label = string(L.Label(:));
            end
            if isfield(L,'Mag') && ~isempty(L.Mag)
                T.mx = L.Mag(1,:).';
                T.my = L.Mag(2,:).';
                T.mz = L.Mag(3,:).';
            end
        else
            tables = names(cellfun(@(n) istable(S.(n)),names));
            assert(~isempty(tables),'imuLogRead:Mat', ...
                'The MAT file needs a variable "log" or a table.');
            T = S.(tables{1});
        end
    otherwise
        error('imuLogRead:Format','Unsupported file type ''%s''.',extension);
end
end

function x = column(T,name)
assert(any(strcmp(T.Properties.VariableNames,name)),'imuLogRead:Column', ...
    'Column ''%s'' not found (columns: %s). Set options.Columns.',name, ...
    strjoin(T.Properties.VariableNames,', '));
x = double(T.(name));
end

function checkAxisMap(A,name)
assert(isequal(size(A),[3 3]) && all(ismember(A(:),[-1 0 1])) && ...
    isequal(abs(A)*ones(3,1),ones(3,1)) && isequal(ones(1,3)*abs(A),ones(1,3)), ...
    'imuLogRead:AxisMap','%s must be a 3x3 signed permutation matrix.',name);
if det(A) < 0
    warning('imuLogRead:AxisMapHandedness', ...
        '%s has determinant -1: the mapped axes are left-handed.',name);
end
end

function [t,keep] = uniqueIncreasing(t)
assert(all(diff(t) >= 0),'imuLogRead:TimeOrder','Timestamps go backwards.');
keep = [true diff(t) > 0];
t = t(keep);
end

function value = getField(s,name)
value = [];
if isfield(s,name)
    value = s.(name);
end
end

function value = opt(options,name,default)
if isfield(options,name) && ~isempty(options.(name))
    value = options.(name);
else
    value = default;
end
end
