function report = runImuCalibration(source,config)
%RUNIMUCALIBRATION Multi-position IMU calibration from a simulated or real log.
% report = runImuCalibration() simulates the recommended bench session of
% docs/imu-calibration-procedure.md (twenty-six positions forward and
% reverse, 30 s dwell, 4 s turns, BMI088 'stressed' errors) and calibrates
% it, comparing the result with the injected errors.
% report = runImuCalibration(file,config) calibrates a REAL bench log
% (.csv or .mat, read by imuLogRead; format in procedure Appendix B).
% report = runImuCalibration(logStruct,config) uses an imuLogRead struct.
%
% Steps (procedure tests T2, T3, T4b/T4c): static intervals
% (imuStaticSegments) -> positions (labels or sequence) -> accelerometer
% bias and 3x3 K (imuAccelCalibrate) -> gyro bias and g-sensitivity with
% Earth rate (imuGyroStaticCalibrate) -> gyro 3x3 K from the turns
% (imuGyroRotationCalibrate) -> decomposition with standard uncertainties
% (imuCalibrationDecompose) -> acceptance checks (procedure section 10).
% Magnetometer (T10), when the log (or config.Mag.Log) has magnetometer
% columns: per static interval the mean field and the calibrated
% accelerometer's up direction -> imuMagCalibrate (ellipsoid fit with |B| =
% config.Mag.FieldMagnitude, then the rotation to the accelerometer frame;
% no headings needed) -> its acceptance rows; calMag is saved next to cal,
% so NavCalibrationSource = 'file' (navCalibrationSettings.m) uses it.
%
% Positions. If the log has a label column, each static interval takes the
% most frequent label inside it ("+x up", "-y+z up", ..., or a number = the
% index into the expected sequence). Unlabeled intervals are dropped with a
% warning. Without labels the intervals must match the expected sequence of
% config.Design / config.Sequence one to one; the first position includes
% the warm-up tail.
%
% config fields (defaults):
%   Design      'twentysix' | 'six' | 'unknown' (hand tumble: orientations
%               not known; accelerometer by |f| = g, frame sensor-defined)
%   Sequence    'forward-reverse' | 'forward' (only used without labels)
%   Latitude, Height  bench location [deg, m] (-22, 850): local gravity and
%               Earth rate. Gravity [m/s^2] overrides imuLocalGravity.
%   Heading     [deg] azimuth of the fixture reference (0), see
%               imuCalibrationDesign; only used with EarthRate 'full' or
%               GyroMethod 'rotation'
%   AccModel    'linear' | 'quadratic' (a 1 g tumble resolves K2 poorly)
%   EarthRate   'vertical' (needs no heading; default for real logs) |
%               'full' (positions set with the design heading; default for
%               simulated sessions, which follow it) | 'none'. It is removed
%               from the static means and inside the turn integration.
%   GyroMethod  'gravity' (turns referenced to the accelerometer, any
%               heading) | 'rotation' (indexed fixture: known attitudes) |
%               'none'
%   MinTurnAngle  turns smaller than this are not used for the gyro K [deg] (10)
%   Static      options for imuStaticSegments; Read: options for imuLogRead
%   OutputDirectory  '' (no files) or a folder for <Name>-report.json,
%               <Name>.mat (cal struct for imuCalibrationApply, report, and
%               calMag when T10 ran),
%               <Name>-suggested-settings.txt, <Name>-segments.png,
%               <Name>-residuals.png and, when simulating, the simulated
%               log <Name>-simulated-log.csv
%   Name        file prefix and calibration ID ('imu-calibration')
%   Plot        true when OutputDirectory is set
%   Simulation  struct: Profile ('stressed'), Seed (1), InitialDwell (120),
%               Dwell (30), TurnTime (4), Noise, Sensor (a Sensor struct to
%               use instead of the profile), MagField ([]: no magnetometer;
%               or the bench field in NED [T], 3x1, to simulate T10 in the
%               same positions; the accelerometer and gyro data are unchanged)
%   Mag         magnetometer (T10) options:
%               Enabled 'auto' (run when magnetometer data exist) | true | false
%               FieldMagnitude  local field magnitude at the bench [T]
%                    (IGRF/WMM); required when T10 runs (a simulated session
%                    takes it from Simulation.MagField)
%               Inclination  expected inclination at the bench [deg],
%                    positive down (IGRF/WMM): the 0.5 deg acceptance check;
%                    without it the estimate is reported as INFO
%               Log  [] (use the calibration log's static intervals) or a
%                    separate T10 log (file or imuLogRead struct, e.g. a
%                    hand rotation with stops; it must start at rest, as
%                    imuStaticSegments needs); Read: imuLogRead options for it
%                    (default config.Read); Static: imuStaticSegments options
%               MinSamples  magnetometer samples needed in an interval (10)
%   Verbose     true: print a summary
% report: Passed (no FAIL row), Acceptance (rows with PASS/FLAG/FAIL/INFO),
%   Calibration (cal struct), Accelerometer / Gyroscope (estimates with
%   standard uncertainties), Magnetometer ([] without T10), Positions,
%   LogInfo, Notes, Files and, for a simulated run, Truth (errors against
%   the injected parameters).
% Suggested settings are written as text only: changing sensorSettings.m
% is a calibration decision (procedure section 11).
if nargin<1 || isempty(source)
    source = 'simulate';
end
if nargin<2
    config = struct();
end
navigationDirectory = fileparts(mfilename('fullpath'));
addpath(fullfile(navigationDirectory,'functions','aux_Calibration'));
c = applyDefaults(config);
simulated = (ischar(source) || isstring(source)) && strcmpi(source,'simulate');
if isempty(c.EarthRate)
    if simulated && ~strcmp(c.Design,'unknown')
        c.EarthRate = 'full';
    else
        c.EarthRate = 'vertical';
    end
end
assert(any(strcmp(c.EarthRate,{'vertical','full','none'})),'runImuCalibration:EarthRate', ...
    'EarthRate must be ''vertical'', ''full'' or ''none''.');
notes = {};
calA = [];
calG = [];
calK = [];
files = struct();
output = c.OutputDirectory;
if ~isempty(output) && ~isfolder(output)
    mkdir(output);
end

%% Log
truth = [];
if simulated
    if isfield(c.Simulation,'Sensor') && ~isempty(c.Simulation.Sensor)
        Sensor = c.Simulation.Sensor;
        [~,pinkFilter] = imuLoadSensorSettings('stressed');
    else
        [Sensor,pinkFilter] = imuLoadSensorSettings(c.Simulation.Profile);
    end
    design = c.Design;
    if strcmp(design,'unknown')
        design = 'twentysix';
    end
    simulation = struct('Mode','tumble','Design',design,'Sequence',c.Sequence, ...
        'InitialDwell',c.Simulation.InitialDwell,'Dwell',c.Simulation.Dwell, ...
        'TurnTime',c.Simulation.TurnTime,'Latitude',c.Latitude,'Height',c.Height, ...
        'Heading',c.Heading,'Seed',c.Simulation.Seed,'Labels',~strcmp(c.Design,'unknown'));
    if isfield(c.Simulation,'Noise'), simulation.Noise = c.Simulation.Noise; end
    if ~isempty(c.Simulation.MagField), simulation.MagField = c.Simulation.MagField; end
    [simulatedLog,truth] = imuCalibrationSimulateLog(Sensor,pinkFilter,simulation);
    if ~isempty(output)
        files.SimulatedLog = fullfile(output,[c.Name '-simulated-log.csv']);
        imuLogWrite(simulatedLog,files.SimulatedLog);
    end
    log = imuLogRead(simulatedLog);
    log.Info.Source = 'simulated';
    if strcmp(c.Simulation.Profile,'stressed') && ...
            ~(isfield(c.Simulation,'Sensor') && ~isempty(c.Simulation.Sensor))
        notes{end+1} = ['The ''stressed'' profile puts each error at its datasheet limit, ' ...
            'so the limit checks are marginal (FLAG/FAIL) by construction.'];
    end
else
    log = imuLogRead(source,c.Read);
end
if isempty(c.Gravity)
    g = imuLocalGravity(c.Latitude,c.Height);
else
    g = c.Gravity;
end
if ~isempty(log.Info.Gaps)
    notes{end+1} = sprintf('%d time gaps (largest %.3g s); turns across gaps are not used.', ...
        numel(log.Info.Gaps),log.Info.MaxGap);
end

%% Static intervals and positions
staticOptions = c.Static;
if ~isempty(log.Temperature)
    staticOptions.Temperature = log.Temperature;
end
seg = imuStaticSegments(log.Time,log.Acc,log.Gyro,staticOptions);
[seg,positions,dropNotes] = assignPositions(seg,log,c);
notes = [notes dropNotes];
S = numel(seg.Count);
if positions.Known
    minimum = 6;
else
    minimum = 9;
end
if S < minimum
    savePlots();
    error('runImuCalibration:TooFewPositions', ...
        'Only %d usable static intervals (need %d or more).',S,minimum);
end

%% Accelerometer (T2)
sigmaA = seg.Acc.Std./sqrt(seg.Count);
if positions.Known
    accOptions = struct('Method','known','Up',positions.Up,'Gravity',g, ...
        'Model',c.AccModel,'Sigma',sigmaA);
else
    accOptions = struct('Method','unknown','Gravity',g,'Sigma',sigmaA);
end
calA = imuAccelCalibrate(seg.Acc.Mean,accOptions);
accChi2 = calA.ChiSquarePerDof;
if accChi2 > 2
    calA = imuAccelCalibrate(seg.Acc.Mean,rmfield(accOptions,'Sigma'));
    notes{end+1} = sprintf(['Accelerometer chi-square/dof %.1f > 2 (drift or colored ' ...
        'noise): a-posteriori covariance used.'],accChi2);
end
fStatic = imuCalibrationApply(struct('Acc',calA),seg.Acc.Mean);

%% Gyro bias and g-sensitivity (T3)
sigmaG = seg.Gyro.Std./sqrt(seg.Count);
earthStatic = [];
switch c.EarthRate
    case 'full'
        assert(positions.Known,'runImuCalibration:EarthRate', ...
            'EarthRate ''full'' needs known positions.');
        earthStatic = imuEarthRate(c.Latitude,positions.Attitude);
    case 'vertical'
        earthStatic = imuEarthRate(c.Latitude,fStatic,'vertical');
end
gyroOptions = struct('EarthRate',earthStatic,'Sigma',sigmaG);
calG = imuGyroStaticCalibrate(seg.Gyro.Mean,fStatic,gyroOptions);
gyroChi2 = calG.ChiSquarePerDof;
if gyroChi2 > 2
    calG = imuGyroStaticCalibrate(seg.Gyro.Mean,fStatic,rmfield(gyroOptions,'Sigma'));
    notes{end+1} = sprintf(['Gyro static chi-square/dof %.1f > 2 (drift or colored ' ...
        'noise): a-posteriori covariance used.'],gyroChi2);
end

%% Gyro scale factor and misalignment (T4b / T4c)
fSamples = imuCalibrationApply(struct('Acc',calA),log.Acc);
turnsUsed = 0;
motion = seg.Motion;
if ~strcmp(c.GyroMethod,'none') && ~isempty(motion)
    useTurn = true(1,size(motion,2));
    for s = 1:size(motion,2)
        if any(log.Info.Gaps >= motion(1,s) & log.Info.Gaps < motion(2,s))
            useTurn(s) = false;
        end
    end
    switch c.GyroMethod
        case 'gravity'
            a = fStatic(:,1:end-1)./vecnorm(fStatic(:,1:end-1));
            b = fStatic(:,2:end)./vecnorm(fStatic(:,2:end));
            turnAngle = acosd(min(1,sum(a.*b,1)));
            reference = struct('GravityStart',fStatic(:,1:end-1),'GravityEnd',fStatic(:,2:end));
        case 'rotation'
            assert(positions.Known,'runImuCalibration:GyroMethod', ...
                'GyroMethod ''rotation'' needs known positions and headings.');
            A = positions.Attitude;
            Rref = zeros(3,3,S-1);
            turnAngle = zeros(1,S-1);
            for s = 1:S-1
                Rref(:,:,s) = A(:,:,s).'*A(:,:,s+1);
                turnAngle(s) = acosd(min(1,max(-1,(trace(Rref(:,:,s)) - 1)/2)));
            end
            reference = struct('Rotation',Rref);
        otherwise
            error('runImuCalibration:GyroMethod','Unknown GyroMethod ''%s''.',c.GyroMethod);
    end
    % Earth rate inside the turns: full vector with known attitudes, or only
    % the vertical part (heading-free) from the measured gravity directions.
    rotationOptions = struct();
    switch c.EarthRate
        case 'full'
            rotationOptions.EarthRateNED = imuEarthRate(c.Latitude);
            rotationOptions.StartAttitude = positions.Attitude(:,:,1:end-1);
        case 'vertical'
            earthNED = imuEarthRate(c.Latitude);
            rotationOptions.EarthRateNED = [0; 0; earthNED(3)];
            measured = imuCalibrationDesign('custom',struct('Up',fStatic(:,1:end-1)));
            rotationOptions.StartAttitude = measured.Rotation;
    end
    useTurn = useTurn & turnAngle >= c.MinTurnAngle;
    turnsUsed = nnz(useTurn);
    if strcmp(c.GyroMethod,'gravity')
        reference.GravityStart = reference.GravityStart(:,useTurn);
        reference.GravityEnd = reference.GravityEnd(:,useTurn);
    else
        reference.Rotation = reference.Rotation(:,:,useTurn);
        if isfield(rotationOptions,'StartAttitude')
            rotationOptions.StartAttitude = rotationOptions.StartAttitude(:,:,useTurn);
        end
    end
    rotationOptions.Bias = calG.Bias;
    rotationOptions.GSensitivity = calG.G;
    rotationOptions.SpecificForce = fSamples;
    if turnsUsed*(2 + strcmp(c.GyroMethod,'rotation')) > 9
        calK = imuGyroRotationCalibrate(log.Gyro,log.Time,motion(:,useTurn), ...
            reference,rotationOptions);
    else
        notes{end+1} = sprintf('Only %d usable turns: gyro K not estimated.',turnsUsed);
    end
end
if isempty(calK)
    Kg = eye(3);
    covKg = [];
    notes{end+1} = 'Gyro K set to identity (not estimated).';
else
    Kg = calK.K;
    covKg = calK.CovarianceK;
end

%% Magnetometer (T10)
% Each static interval gives the mean magnetometer output and, from the
% calibrated accelerometer, the up direction in the frame the navigation
% filter uses. imuMagCalibrate needs no headings: the ellipsoid fit uses
% |B| = FieldMagnitude, the alignment the constant angle between gravity
% and the field at one site.
calMag = [];
eM = [];
magSummary = [];
magSource = '';
magChi2 = NaN;
magPositions = 0;
magCoverage = NaN;
magOneSided = NaN;
magLog = [];
if ~isempty(c.Mag.Log)
    magLog = imuLogRead(c.Mag.Log,c.Mag.Read);
    assert(~isempty(magLog.Mag) && magLog.Info.MagSamples > 0,'runImuCalibration:MagData', ...
        ['config.Mag.Log has no magnetometer data (columns mx, my, mz, or set ' ...
        'config.Mag.Read.Columns.Mag).']);
    magSource = 'separate T10 log';
elseif ~isempty(log.Mag) && log.Info.MagSamples > 0
    magSource = 'calibration log';
end
runMagnetometer = ~isempty(magSource) && ~isequal(c.Mag.Enabled,false);
if isequal(c.Mag.Enabled,true) && ~runMagnetometer
    error('runImuCalibration:MagData', ...
        'config.Mag.Enabled = true but the log has no magnetometer data.');
end
if runMagnetometer
    assert(isscalar(c.Mag.FieldMagnitude) && c.Mag.FieldMagnitude > 0, ...
        'runImuCalibration:MagFieldMagnitude', ['The log has magnetometer data: set ' ...
        'config.Mag.FieldMagnitude, the local field magnitude at the bench [T] (IGRF/WMM), ' ...
        'or config.Mag.Enabled = false.']);
    if isempty(magLog)
        magSegments = seg;
        magData = log;
    else
        magStatic = c.Mag.Static;
        if ~isempty(magLog.Temperature), magStatic.Temperature = magLog.Temperature; end
        magSegments = imuStaticSegments(magLog.Time,magLog.Acc,magLog.Gyro,magStatic);
        magData = magLog;
    end
    nSegments = numel(magSegments.Count);
    magMean = nan(3,nSegments);
    magStd = nan(3,nSegments);
    magCount = zeros(1,nSegments);
    for s = 1:nSegments
        Y = magData.Mag(:,magSegments.Index(1,s):magSegments.Index(2,s));
        Y = Y(:,all(isfinite(Y),1));
        magCount(s) = size(Y,2);
        if magCount(s) >= c.Mag.MinSamples
            magMean(:,s) = mean(Y,2);
            magStd(:,s) = std(Y,0,2);
        end
    end
    usable = magCount >= c.Mag.MinSamples;
    magPositions = nnz(usable);
    if magPositions < 10
        notes{end+1} = sprintf(['Magnetometer: only %d static intervals with %d or more ' ...
            'samples; T10 needs 10 (18 or more recommended): not done.'],magPositions, ...
            c.Mag.MinSamples);
    else
        up = imuCalibrationApply(struct('Acc',calA),magSegments.Acc.Mean(:,usable));
        up = up./vecnorm(up);
        magMean = magMean(:,usable);
        % A 1 nT floor on the sample spread: held (repeated) readings of a
        % slower magnetometer would otherwise give a zero spread.
        sigmaM = max(magStd(:,usable),1e-9)./sqrt(magCount(usable));
        magOptions = struct('FieldMagnitude',c.Mag.FieldMagnitude,'Up',up,'Sigma',sigmaM);
        calMag = imuMagCalibrate(magMean,magOptions);
        magChi2 = calMag.ChiSquarePerDof;
        if magChi2 > 2
            calMag = imuMagCalibrate(magMean,rmfield(magOptions,'Sigma'));
            notes{end+1} = sprintf(['Magnetometer chi-square/dof %.1f > 2 (field ' ...
                'inhomogeneity, drift or held readings): a-posteriori covariance used.'],magChi2);
        end
        eM = imuCalibrationDecompose(calMag.K,calMag.CovarianceK);
        % Coverage of the field directions in the corrected frame:
        % 3*smallest eigenvalue of their scatter (1 = all directions, 0 = one
        % plane) and the length of their mean (0 = balanced, 1 = one cluster).
        h = calMag.K\(magMean - calMag.Bias);
        h = h./vecnorm(h);
        magCoverage = 3*min(eig(h*h.'/magPositions));
        magOneSided = norm(mean(h,2));
        d = 180/pi;
        magSummary = struct('Source',magSource,'Positions',magPositions, ...
            'FieldMagnitude',c.Mag.FieldMagnitude,'Bias',calMag.Bias,'StdBias',calMag.Std.Bias, ...
            'K',calMag.K,'StdK',reshape(sqrt(diag(calMag.CovarianceK)),3,3), ...
            'ScaleFactor',eM.ScaleFactor,'StdScaleFactor',eM.Std.ScaleFactor, ...
            'NonOrthogonality',eM.NonOrthogonality,'StdNonOrthogonality',eM.Std.NonOrthogonality, ...
            'RotationToAccelerometer',eM.MountingRotation,'StdAlignment',calMag.Std.Alignment, ...
            'RotationDeg',d*eM.MisalignmentAngle,'InclinationDeg',d*calMag.Inclination, ...
            'StdInclinationDeg',d*calMag.Std.Inclination, ...
            'ExpectedInclinationDeg',c.Mag.Inclination,'ChiSquarePerDof',magChi2, ...
            'RmsResidualUT',1e6*calMag.RmsResidual,'Coverage',magCoverage, ...
            'OneSidedness',magOneSided);
    end
end

%% Results
cal.ID = c.Name;
cal.Created = char(datetime('now','TimeZone','UTC','Format','yyyy-MM-dd''T''HH:mm:ss''Z'''));
cal.Acc = struct('Bias',calA.Bias,'K',calA.K,'K2',calA.K2);
cal.Gyro = struct('Bias',calG.Bias,'K',Kg,'K2',zeros(3,1),'G',calG.G);
eA = imuCalibrationDecompose(calA.K,calA.CovarianceK);
if isempty(covKg)
    eG = imuCalibrationDecompose(Kg);
    eG.Std = struct('ScaleFactor',NaN(3,1),'NonOrthogonality',NaN(3,1), ...
        'MountingRotation',NaN(3,1));
else
    eG = imuCalibrationDecompose(Kg,covKg);
end
accelerometer = summarize(calA.Bias,calA.Std.Bias,eA);
accelerometer.K = calA.K;
accelerometer.StdK = calA.Std.K;
accelerometer.K2 = calA.K2;
accelerometer.ChiSquarePerDof = accChi2;
accelerometer.ResidualMg = calA.Residual/9.80665e-3;
accelerometer.Method = calA.Method;
gyroscope = summarize(calG.Bias,calG.Std.Bias,eG);
gyroscope.K = Kg;
gyroscope.StdK = NaN(3);
if ~isempty(calK)
    gyroscope.StdK = calK.Std.K;
    gyroscope.TurnResidualDeg = rad2deg(vecnorm(calK.Residual));
end
gyroscope.G = calG.G;
gyroscope.StdG = calG.Std.G;
gyroscope.ChiSquarePerDof = gyroChi2;
gyroscope.StaticResidualDegPerHour = rad2deg(calG.Residual)*3600;
gyroscope.Method = c.GyroMethod;
gyroscope.TurnsUsed = turnsUsed;

rows = acceptanceRows();
report.Name = c.Name;
report.Created = cal.Created;
report.Source = log.Info.Source;
report.Passed = ~any(strcmp({rows.Result},'FAIL'));
report.Acceptance = rows;
report.Calibration = cal;
report.Accelerometer = accelerometer;
report.Gyroscope = gyroscope;
report.Magnetometer = magSummary;
report.Gravity = g;
report.Positions = struct('Count',S,'Method',positions.Method, ...
    'Label',{cellstr(positions.Label)},'Up',positions.Up, ...
    'Time',seg.Time,'Samples',seg.Count,'Temperature',getField(seg,'Temperature'));
report.LogInfo = log.Info;
report.Config = c;
if isfield(report.Config.Simulation,'Sensor')
    report.Config.Simulation = rmfield(report.Config.Simulation,'Sensor');
end
if isstruct(report.Config.Mag.Log)
    report.Config.Mag.Log = 'log struct';   % not the data itself
end
if simulated
    report.Truth = truthComparison();
end
report.Notes = notes;

if ~isempty(output)
    files.Report = fullfile(output,[c.Name '-report.json']);
    files.Calibration = fullfile(output,[c.Name '.mat']);
    files.SuggestedSettings = fullfile(output,[c.Name '-suggested-settings.txt']);
    savePlots();
    report.Files = files;
    writeText(files.SuggestedSettings,suggestedSettings());
    if isempty(calMag)
        save(files.Calibration,'cal','report');
    else
        save(files.Calibration,'cal','report','calMag');   % read by navCalibrationSettings.m
    end
    writeText(files.Report,jsonencode(report,'PrettyPrint',true));
else
    report.Files = files;
end
report.SuggestedSettings = suggestedSettings();
if c.Verbose
    printSummary();
end

    % ---------------------------------------------------------------------
    function rows = acceptanceRows()
        % Limit checks use the guarded decision rule of JCGM 106:2012 /
        % ISO 14253-1 with U = 2 sigma (Type A): PASS if value + U is within
        % the limit, FAIL if value - U is beyond it, FLAG (inconclusive)
        % otherwise.
        rows = struct('Check',{},'Value',{},'U',{},'Limit',{},'Result',{});
        d = 180/pi;
        addRow('Static intervals used',S,NaN,sprintf('>= %d',minimum),'INFO');
        addRow('Gyro turns used',turnsUsed,NaN,'> 4 (gravity) / > 3 (rotation)','INFO');
        addRow('Log time gaps',numel(log.Info.Gaps),NaN,'0',passFlag(isempty(log.Info.Gaps)));
        [v,i] = max(abs(calG.Bias));
        limitRow('Gyro |bias| [deg/s]',v*d,2*calG.Std.Bias(i)*d,1);
        [v,i] = max(vecnorm(calG.G,2,2));
        limitRow('Gyro g-sensitivity, largest row [deg/s/g]',v*9.80665*d, ...
            2*norm(calG.Std.G(i,:))*9.80665*d,0.1);
        [v,i] = max(abs(calA.Bias));
        v = v/9.80665e-3;
        u = 2*calA.Std.Bias(i)/9.80665e-3;
        if v - u > 60
            result = 'FAIL';
        elseif v + u > 20
            result = 'FLAG';
        else
            result = 'PASS';
        end
        addRow('Accel |bias| [mg]',v,u,'flag > 20, fail > 60',result);
        [v,i] = max(abs(eA.ScaleFactor));
        u = 2*eA.Std.ScaleFactor(i);
        addRow('Accel |scale factor| [%]',100*v,100*u,'flag > 1',passFlag(v + u <= 0.01));
        [v,i] = max(abs(eA.NonOrthogonality));
        limitRow('Accel |non-orthogonality| [%]',100*v,200*eA.Std.NonOrthogonality(i),0.5);
        if ~isempty(calK)
            [v,i] = max(abs(eG.ScaleFactor));
            limitRow('Gyro |scale factor| [%]',100*v,200*eG.Std.ScaleFactor(i),1);
            [v,i] = max(abs(eG.NonOrthogonality));
            limitRow('Gyro |non-orthogonality| [%]',100*v,200*eG.Std.NonOrthogonality(i),1);
        end
        addRow('Accel fit chi-square/dof',accChi2,NaN,'<= 2',passFlag(~(accChi2 > 2)));
        addRow('Gyro static fit chi-square/dof',gyroChi2,NaN,'<= 2',passFlag(~(gyroChi2 > 2)));
        if positions.Known
            scale = max(1,sqrt(max(accChi2,1)));
            zPosition = max(abs(calA.Residual)./(sigmaA*scale),[],1);
            [zMax,iMax] = max(zPosition);
            addRow(sprintf('Largest normalized position residual (%s)',positions.Label(iMax)), ...
                zMax,NaN,'<= 4',passFlag(zMax <= 4));
        end
        % Expanded uncertainty (k = 2), Type A only, against the profile targets.
        U = @(x) 2*max(x);
        targetRow('Accel SF expanded uncertainty U (k=2, Type A) [%]', ...
            100*U(eA.Std.ScaleFactor),0.3);
        targetRow('Accel non-orthogonality U (k=2, Type A) [%]', ...
            100*U(eA.Std.NonOrthogonality),0.1);
        if positions.Known
            targetRow('Accel misalignment U (k=2, Type A) [deg]',d*U(eA.Std.MountingRotation),0.2);
        end
        if ~isempty(calK)
            targetRow('Gyro SF expanded uncertainty U (k=2, Type A) [%]', ...
                100*U(eG.Std.ScaleFactor),0.1);
            targetRow('Gyro non-orthogonality U (k=2, Type A) [%]', ...
                100*U(eG.Std.NonOrthogonality),0.1);
            targetRow('Gyro misalignment U (k=2, Type A) [deg]',d*U(eG.Std.MountingRotation),0.2);
        end
        % Magnetometer (T10). The coverage limits are project heuristics for
        % a well-conditioned ellipsoid fit, not procedure limits.
        if ~isempty(calMag)
            addRow(sprintf('Mag static intervals used (%s)',magSource),magPositions,NaN, ...
                '>= 10, 18 or more recommended',passFlag(magPositions >= 18));
            addRow('Mag field-direction coverage, 3 x smallest scatter eigenvalue', ...
                magCoverage,NaN,'>= 0.3 (1 = all directions, 0 = one plane)', ...
                passFlag(magCoverage >= 0.3));
            addRow('Mag field-direction one-sidedness |mean direction|',magOneSided,NaN, ...
                '<= 0.5',passFlag(magOneSided <= 0.5));
            if ~isempty(c.Mag.Inclination)
                limitRow('Mag |inclination - expected (IGRF/WMM)| [deg]', ...
                    abs(d*calMag.Inclination - c.Mag.Inclination),2*d*calMag.Std.Inclination,0.5);
            else
                addRow('Mag inclination [deg]: compare with IGRF/WMM at the bench', ...
                    d*calMag.Inclination,2*d*calMag.Std.Inclination, ...
                    'within 0.5 (set config.Mag.Inclination)','INFO');
            end
            addRow('Mag fit chi-square/dof',magChi2,NaN,'<= 2',passFlag(~(magChi2 > 2)));
            addRow('Mag |B| residual RMS [uT]',1e6*calMag.RmsResidual,NaN,'info','INFO');
            addRow('Mag rotation to the accelerometer frame [deg]',d*eM.MisalignmentAngle,NaN, ...
                'info (chip mounting; tens of degrees: check MagAxisMap)','INFO');
            targetRow('Mag offset U (k=2, Type A) [uT]',2e6*max(calMag.Std.Bias),0.2);
            targetRow('Mag soft iron U (k=2, Type A) [%]', ...
                100*U([eM.Std.ScaleFactor; eM.Std.NonOrthogonality]),0.2);
            targetRow('Mag alignment U (k=2, Type A) [deg]',d*U(calMag.Std.Alignment),0.2);
        end
        function addRow(check,value,uncertainty,limit,result)
            rows(end+1) = struct('Check',check,'Value',value,'U',uncertainty, ...
                'Limit',limit,'Result',result);
        end
        function limitRow(check,value,uncertainty,limit)
            if value + uncertainty <= limit
                result = 'PASS';
            elseif value - uncertainty > limit
                result = 'FAIL';
            else
                result = 'FLAG';
            end
            addRow(check,value,uncertainty,sprintf('<= %g',limit),result);
        end
        function targetRow(check,value,limit)
            addRow(check,value,NaN,sprintf('<= %g',limit),passFail(value <= limit));
        end
    end

    function t = truthComparison()
        X = truth.Sensor;
        KaTrue = diag(1 + X.Acc.ScaleFactor)*X.Acc.OR;
        KgTrue = diag(1 + X.Gyro.ScaleFactor)*X.Gyro.OR;
        static = seg.Static;
        t.Note = ['Errors of the estimates against the injected parameters; z = error/' ...
            'reported standard uncertainty.'];
        if positions.Known
            rA = imuCalibrationDecompose(calA.K\KaTrue);
            t.Acc = residualSet(rA,eA,calA.K\(mean(truth.AccBias(:,static),2) - calA.Bias), ...
                calA.Std.Bias);
        else
            % Hand tumble: only the symmetric part is observable.
            rA = imuCalibrationDecompose(calA.K\KaTrue);
            t.Acc = residualSet(rA,eA,calA.K\(mean(truth.AccBias(:,static),2) - calA.Bias), ...
                calA.Std.Bias);
            t.Acc.MountingRotationError = NaN(3,1);
            t.Acc.MaxZ = max(abs([t.Acc.ScaleFactorZ; t.Acc.NonOrthogonalityZ; t.Acc.BiasZ]));
        end
        gyroBiasTruth = mean(truth.GyroBias(:,static),2);
        rG = imuCalibrationDecompose(Kg\KgTrue);
        t.Gyro = residualSet(rG,eG,gyroBiasTruth - calG.Bias,calG.Std.Bias);
        if ~positions.Known
            % The gyro frame is the accelerometer's sensor-defined frame.
            t.Gyro.MountingRotationError = NaN(3,1);
            t.Gyro.MaxZ = max(abs([t.Gyro.ScaleFactorZ; t.Gyro.NonOrthogonalityZ; t.Gyro.BiasZ]));
        end
        t.Gyro.GSensitivityErrorDegPerSecPerG = max(abs(calG.G - X.Gyro.GSensitivity),[],'all')* ...
            9.80665*180/pi;
        t.Gyro.Note = ['Gyro bias truth = mean injected bias over the static samples. With ' ...
            'EarthRate ''vertical'' the horizontal Earth rate (<= 15 deg/h) is aliased into ' ...
            'the bias and g-sensitivity, so their z values grow.'];
        t.MaxNormalizedError = max([t.Acc.MaxZ t.Gyro.MaxZ]);
        if ~isempty(calMag) && isfield(truth,'MagField')
            XM = X.Mag;
            KmTrue = diag(1 + XM.ScaleFactor)*XM.OR;
            rM = imuCalibrationDecompose(calMag.K\KmTrue);
            magBiasTruth = mean(truth.MagBias(:,static),2);
            t.Mag = residualSet(rM,eM,calMag.K\(magBiasTruth - calMag.Bias),calMag.Std.Bias);
            if ~positions.Known
                % Aligned to the accelerometer's sensor-defined frame.
                t.Mag.MountingRotationError = NaN(3,1);
                t.Mag.MaxZ = max(abs([t.Mag.ScaleFactorZ; t.Mag.NonOrthogonalityZ; t.Mag.BiasZ]));
            end
            trueInclination = asin(truth.MagField(3)/norm(truth.MagField));
            t.Mag.InclinationErrorDeg = rad2deg(calMag.Inclination - trueInclination);
            t.Mag.InclinationZ = (calMag.Inclination - trueInclination)/calMag.Std.Inclination;
            t.Mag.MaxZ = max([t.Mag.MaxZ abs(t.Mag.InclinationZ)]);
            t.Mag.Note = ['Magnetometer truth: hard iron = mean injected bias over the static ' ...
                'samples; geometry against the injected soft iron and chip mounting in the ' ...
                'fixture frame, so the accelerometer calibration error is included.'];
            t.MaxNormalizedError = max([t.MaxNormalizedError t.Mag.MaxZ]);
        end
    end

    function savePlots()
        if ~c.Plot || isempty(output)
            return
        end
        files.SegmentsFigure = fullfile(output,[c.Name '-segments.png']);
        plotSegments(log,seg,files.SegmentsFigure);
        if ~isempty(calA) && ~isempty(calG)
            files.ResidualsFigure = fullfile(output,[c.Name '-residuals.png']);
            plotResiduals(files.ResidualsFigure);
        end
    end

    function plotResiduals(file)
        fig = figure('Visible','off','Position',[100 100 1000 800]);
        cleanupFigure = onCleanup(@() close(fig));
        tiledlayout(fig,3,1,'TileSpacing','compact');
        nexttile;
        if positions.Known
            bar(calA.Residual.'/9.80665e-3);
            ylabel('accel residual [mg]');
            legend('x','y','z','Location','best');
        else
            bar(calA.Residual/9.80665e-3);
            ylabel('|f| - g [mg]');
        end
        title(sprintf('%s: accelerometer static residuals (%s)',c.Name,calA.Method), ...
            'Interpreter','none');
        grid on;
        nexttile;
        bar(rad2deg(calG.Residual).'*3600);
        ylabel('gyro residual [deg/h]');
        title('Gyro static residuals (bias + g-sensitivity fit)');
        legend('x','y','z','Location','best');
        grid on;
        nexttile;
        if ~isempty(calK)
            bar(rad2deg(vecnorm(calK.Residual)));
            ylabel('turn residual [deg]');
            title(sprintf('Gyro turn residuals (%s method, %d turns)',c.GyroMethod,turnsUsed));
        else
            text(0.5,0.5,'gyro K not estimated','HorizontalAlignment','center');
            axis off;
        end
        grid on;
        xlabel('static interval / turn index');
        print(fig,file,'-dpng','-r110');
    end

    function content = suggestedSettings()
        d = 180/pi;
        lines = {
            sprintf('%% Suggested SensorErrorProfile ''calibrated'' magnitudes from calibration "%s" (%s).',c.Name,cal.Created)
            '% NOT APPLIED. Type A standard uncertainties (k = 1) of this calibration only:'
            '% combine them with the Type B, thermal and repeatability terms of'
            '% docs/imu-calibration-procedure.md section 9 before editing sensorSettings.m.'
            '% Each value is the largest over the three axes, used with the profile''s sign pattern.'
            ''
            '% Accelerometer'
            sprintf('Sensor.Acc.Error.ScaleFactor = %.3g*sgn3;            %% [-]',max(eA.Std.ScaleFactor))
            sprintf('Sensor.Acc.Error.NonOrthogonality = %.3g*sgnNonOrth; %% [-]',max(eA.Std.NonOrthogonality))
            sprintf('Sensor.Acc.Error.PackageRotation = %.3g*unitAxis([0.5; 1; -1]); %% [rad] (%.3g deg)', ...
                norm(eA.Std.MountingRotation),norm(eA.Std.MountingRotation)*d)
            sprintf('%% Bias: bench Type A %.3g mg; use the T7 turn-on repeatability plus the thermal term instead.', ...
                max(calA.Std.Bias)/9.80665e-3)
            ''
            '% Gyroscope'
            sprintf('Sensor.Gyro.Error.ScaleFactor = %.3g*sgn3;            %% [-]',max(eG.Std.ScaleFactor))
            sprintf('Sensor.Gyro.Error.NonOrthogonality = %.3g*sgnNonOrth; %% [-]',max(eG.Std.NonOrthogonality))
            sprintf('Sensor.Gyro.Error.PackageRotation = %.3g*unitAxis([1; 1; -0.5]); %% [rad] (%.3g deg)', ...
                norm(eG.Std.MountingRotation),norm(eG.Std.MountingRotation)*d)
            sprintf('%% Bias: bench Type A %.3g deg/s; use the T7 repeatability instead.', ...
                max(calG.Std.Bias)*d)
            sprintf('%% g-sensitivity is removed by the correction; residual Type A %.3g deg/s/g.', ...
                max(calG.Std.G,[],'all')*9.80665*d)
            ''
            '% Estimated parameters for the flight-software correction (imuCalibrationApply):'
            sprintf('%%   Acc.Bias = %s [m/s^2]',mat2str(calA.Bias.',6))
            sprintf('%%   Acc.K = %s',mat2str(calA.K,8))
            sprintf('%%   Gyro.Bias = %s [rad/s]',mat2str(calG.Bias.',6))
            sprintf('%%   Gyro.K = %s',mat2str(Kg,8))
            sprintf('%%   Gyro.G = %s [rad/s per m/s^2]',mat2str(calG.G,6))
            };
        if ~isempty(calMag)
            lines = [lines; {
                ''
                sprintf('%% Magnetometer (T10, %d intervals, %s)',magPositions,magSource)
                sprintf('Sensor.Mag.Error.Bias = %.3g*sgn3;                  %% [T] (%.3g uT)', ...
                    max(calMag.Std.Bias),1e6*max(calMag.Std.Bias))
                sprintf('Sensor.Mag.Error.ScaleFactor = %.3g*sgn3;           %% [-]',max(eM.Std.ScaleFactor))
                sprintf('Sensor.Mag.Error.NonOrthogonality = %.3g*sgnNonOrth; %% [-]', ...
                    max(eM.Std.NonOrthogonality))
                sprintf('Sensor.Mag.Error.PackageRotation = %.3g*unitAxis([-1; 0.5; 1]); %% [rad] (%.3g deg)', ...
                    norm(calMag.Std.Alignment),norm(calMag.Std.Alignment)*d)
                '% Correction parameters (navCalibrationCorrect: B = K\(y - b), accelerometer frame):'
                sprintf('%%   Mag.Bias = %s [T]',mat2str(calMag.Bias.',6))
                sprintf('%%   Mag.K = %s',mat2str(calMag.K,8))
                }];
        end
        content = strjoin(lines,newline);
    end

    function printSummary()
        d = 180/pi;
        fprintf('\nIMU calibration "%s" (%s): %d static intervals (%s), %d turns, g = %.6f m/s^2\n', ...
            c.Name,report.Source,S,positions.Method,turnsUsed,g);
        fprintf('  Accelerometer (%s): bias %s mg (sigma %s)\n',calA.Method, ...
            mat2str(calA.Bias.'/9.80665e-3,4),mat2str(calA.Std.Bias.'/9.80665e-3,2));
        fprintf('    SF %s %% (sigma %s), non-orth. %s %% (sigma %s), rotation %s deg\n', ...
            mat2str(100*eA.ScaleFactor.',4),mat2str(100*eA.Std.ScaleFactor.',2), ...
            mat2str(100*eA.NonOrthogonality.',4),mat2str(100*eA.Std.NonOrthogonality.',2), ...
            mat2str(d*eA.MountingRotation.',4));
        fprintf('  Gyroscope (%s): bias %s deg/s (sigma %s)\n',c.GyroMethod, ...
            mat2str(d*calG.Bias.',4),mat2str(d*calG.Std.Bias.',2));
        fprintf('    SF %s %% (sigma %s), non-orth. %s %% (sigma %s), rotation %s deg\n', ...
            mat2str(100*eG.ScaleFactor.',4),mat2str(100*eG.Std.ScaleFactor.',2), ...
            mat2str(100*eG.NonOrthogonality.',4),mat2str(100*eG.Std.NonOrthogonality.',2), ...
            mat2str(d*eG.MountingRotation.',4));
        if ~isempty(calMag)
            fprintf(['  Magnetometer (%s, %d intervals): offset %s uT (sigma %s), rotation to ' ...
                'the accelerometer frame %.3g deg, inclination %.3f deg\n'],magSource, ...
                magPositions,mat2str(1e6*calMag.Bias.',4),mat2str(1e6*calMag.Std.Bias.',2), ...
                d*eM.MisalignmentAngle,d*calMag.Inclination);
        end
        for r = 1:numel(rows)
            if ~strcmp(rows(r).Result,'INFO')
                if isnan(rows(r).U)
                    fprintf('  %-4s %s: %s (limit %s)\n',rows(r).Result,rows(r).Check, ...
                        num2str(rows(r).Value,4),rows(r).Limit);
                else
                    fprintf('  %-4s %s: %s +/- %s (limit %s)\n',rows(r).Result, ...
                        rows(r).Check,num2str(rows(r).Value,4),num2str(rows(r).U,2), ...
                        rows(r).Limit);
                end
            end
        end
        if simulated
            fprintf('  Truth: largest |error|/sigma = %.2f\n',report.Truth.MaxNormalizedError);
        end
        for n = 1:numel(notes)
            fprintf('  Note: %s\n',notes{n});
        end
        if ~isempty(output)
            fprintf('  Files in %s\n',output);
        end
    end
end

%% Local functions
function c = applyDefaults(config)
c = struct('Design','twentysix','Sequence','forward-reverse','Latitude',-22, ...
    'Height',850,'Heading',0,'Gravity',[],'AccModel','linear','EarthRate','', ...
    'GyroMethod','gravity','MinTurnAngle',10,'Static',struct(),'Read',struct(), ...
    'OutputDirectory','','Name','imu-calibration','Plot',[],'Verbose',true, ...
    'DropUnlabeled',true,'Simulation',struct(),'Mag',struct());
names = fieldnames(config);
for i = 1:numel(names)
    c.(names{i}) = config.(names{i});
end
simulationDefaults = struct('Profile','stressed','Seed',1,'InitialDwell',120,'Dwell',30, ...
    'TurnTime',4,'MagField',[]);
names = fieldnames(simulationDefaults);
for i = 1:numel(names)
    if ~isfield(c.Simulation,names{i}) || isempty(c.Simulation.(names{i}))
        c.Simulation.(names{i}) = simulationDefaults.(names{i});
    end
end
magDefaults = struct('Enabled','auto','FieldMagnitude',[],'Inclination',[],'Log',[], ...
    'Read',[],'Static',struct(),'MinSamples',10);
names = fieldnames(magDefaults);
for i = 1:numel(names)
    if ~isfield(c.Mag,names{i}) || (isempty(c.Mag.(names{i})) && ~isstruct(c.Mag.(names{i})))
        c.Mag.(names{i}) = magDefaults.(names{i});
    end
end
if isempty(c.Mag.Read)
    c.Mag.Read = c.Read;
end
field = c.Simulation.MagField;
if ~isempty(field)
    % A simulated T10 uses the simulated bench field unless set otherwise.
    if isempty(c.Mag.FieldMagnitude), c.Mag.FieldMagnitude = norm(field); end
    if isempty(c.Mag.Inclination), c.Mag.Inclination = asind(field(3)/norm(field)); end
end
if isempty(c.Plot)
    c.Plot = ~isempty(c.OutputDirectory);
end
c.Design = lower(c.Design);
c.EarthRate = lower(c.EarthRate);
c.GyroMethod = lower(c.GyroMethod);
c.OutputDirectory = char(c.OutputDirectory);
assert(any(strcmp(c.Design,{'six','twentysix','unknown'})),'runImuCalibration:Design', ...
    'Design must be ''six'', ''twentysix'' or ''unknown''.');
end

function [seg,positions,notes] = assignPositions(seg,log,c)
notes = {};
S = numel(seg.Count);
positions = struct('Known',~strcmp(c.Design,'unknown'),'Method','none', ...
    'Label',strings(1,S),'Up',zeros(3,0),'Attitude',zeros(3,3,0));
hasLabels = ~isempty(log.Label) && any(log.Label ~= "");
if hasLabels
    labels = strings(1,S);
    for s = 1:S
        inside = log.Label(seg.Index(1,s):seg.Index(2,s));
        inside = inside(inside ~= "");
        if ~isempty(inside)
            [values,~,index] = unique(inside);
            labels(s) = values(mode(index));
        end
    end
    unlabeled = labels == "";
    if any(unlabeled)
        assert(c.DropUnlabeled,'runImuCalibration:Unlabeled', ...
            '%d static intervals have no label.',nnz(unlabeled));
        notes{end+1} = sprintf('%d unlabeled static interval(s) dropped (at t = %s s).', ...
            nnz(unlabeled),mat2str(round(seg.Time(1,unlabeled)),6));
        seg = keepSegments(seg,~unlabeled);
        labels = labels(~unlabeled);
        S = numel(seg.Count);
    end
    numeric = str2double(labels);
    if all(isfinite(numeric))
        expected = expectedSequence(c);
        assert(all(numeric >= 1 & numeric <= numel(expected) & numeric==round(numeric)), ...
            'runImuCalibration:Label','Numeric labels must index the expected sequence.');
        labels = expected(numeric);
    end
    positions.Label = labels;
    positions.Method = 'labels';
    if positions.Known
        positions.Up = imuParsePositionLabel(labels);
    end
elseif positions.Known
    expected = expectedSequence(c);
    if S ~= numel(expected)
        error('runImuCalibration:PositionCount', ...
            ['Detected %d static intervals but the %s %s sequence has %d positions. ' ...
            'Add a label column to the log, or adjust config.Static ' ...
            '(MinDuration, Multiplier, Window).'],S,c.Design,c.Sequence,numel(expected));
    end
    positions.Label = expected;
    positions.Method = 'sequence';
    positions.Up = imuParsePositionLabel(expected);
end
if positions.Known
    D = imuCalibrationDesign('custom',struct('Up',positions.Up,'Heading',c.Heading));
    positions.Attitude = D.Rotation;
end
end

function labels = expectedSequence(c)
D = imuCalibrationDesign(c.Design);
P = numel(D.Label);
switch c.Sequence
    case 'forward-reverse'
        order = [1:P P-1:-1:1];
    case 'forward'
        order = 1:P;
    otherwise
        error('runImuCalibration:Sequence','Unknown sequence ''%s''.',c.Sequence);
end
labels = string(D.Label(order));
end

function seg = keepSegments(seg,keep)
seg.Index = seg.Index(:,keep);
seg.Time = seg.Time(:,keep);
seg.Count = seg.Count(keep);
seg.Acc.Mean = seg.Acc.Mean(:,keep);
seg.Acc.Std = seg.Acc.Std(:,keep);
seg.Gyro.Mean = seg.Gyro.Mean(:,keep);
seg.Gyro.Std = seg.Gyro.Std(:,keep);
if isfield(seg,'Temperature')
    seg.Temperature = seg.Temperature(keep);
end
seg.Static = false(size(seg.Static));
for s = 1:numel(seg.Count)
    seg.Static(seg.Index(1,s):seg.Index(2,s)) = true;
end
seg.Motion = [seg.Index(2,1:end-1); seg.Index(1,2:end)];
end

function s = summarize(bias,stdBias,e)
s.Bias = bias;
s.StdBias = stdBias;
s.ScaleFactor = e.ScaleFactor;
s.StdScaleFactor = e.Std.ScaleFactor;
s.NonOrthogonality = e.NonOrthogonality;
s.StdNonOrthogonality = e.Std.NonOrthogonality;
s.MountingRotation = e.MountingRotation;
s.StdMountingRotation = e.Std.MountingRotation;
s.MisalignmentAngleDeg = rad2deg(e.MisalignmentAngle);
end

function r = residualSet(residual,estimate,biasError,stdBias)
% The residual geometry K_est \ K_true: its parts are the estimation errors.
r.ScaleFactorError = residual.ScaleFactor;
r.NonOrthogonalityError = residual.NonOrthogonality;
r.MountingRotationError = residual.MountingRotation;
r.BiasError = biasError;
r.ScaleFactorZ = residual.ScaleFactor./estimate.Std.ScaleFactor;
r.NonOrthogonalityZ = residual.NonOrthogonality./estimate.Std.NonOrthogonality;
r.MountingRotationZ = residual.MountingRotation./estimate.Std.MountingRotation;
r.BiasZ = biasError./stdBias;
r.MaxZ = max(abs([r.ScaleFactorZ; r.NonOrthogonalityZ; r.MountingRotationZ; r.BiasZ]));
end

function plotSegments(log,seg,file)
fig = figure('Visible','off','Position',[100 100 1200 700]);
cleanupFigure = onCleanup(@() close(fig));
layout = tiledlayout(fig,2,1,'TileSpacing','compact');
% Plot at most about 20000 points per line (turns last hundreds of samples).
k = 1:max(1,ceil(numel(log.Time)/20000)):numel(log.Time);
minutes = (log.Time(k) - log.Time(1))/60;
data = {log.Acc(:,k)/9.80665, rad2deg(log.Gyro(:,k))};
names = {'accel [g]','gyro [deg/s]'};
S = numel(seg.Count);
x = (seg.Time - log.Time(1))/60;
faces = reshape(1:4*S,S,4);
for a = 1:2
    ax = nexttile(layout);
    y = data{a};
    span = max(y,[],'all') - min(y,[],'all') + eps;
    yl = [min(y,[],'all') - 0.05*span, max(y,[],'all') + 0.05*span];
    % One opaque patch with a face per static interval, drawn under the data.
    vertices = [x(1,:) x(2,:) x(2,:) x(1,:); yl(1)*ones(1,2*S) yl(2)*ones(1,2*S)].';
    patch(ax,'Vertices',vertices,'Faces',faces,'FaceColor',[0.86 0.95 0.86], ...
        'EdgeColor','none','HandleVisibility','off');
    hold(ax,'on');
    plot(ax,minutes,y.','LineWidth',0.5);
    hold(ax,'off');
    ylim(ax,yl);
    xlim(ax,[0 max(minutes(end),eps)]);
    ylabel(ax,names{a});
    grid(ax,'on');
    legend(ax,'x','y','z','Location','eastoutside');
    if a == 1
        title(ax,sprintf('Static intervals: %d detected (shaded)',S));
    end
end
xlabel(ax,'time [min]');
print(fig,file,'-dpng','-r110');
end

function writeText(file,text)
fid = fopen(file,'w');
assert(fid >= 0,'runImuCalibration:File','Cannot write %s.',file);
closeFile = onCleanup(@() fclose(fid));
fwrite(fid,text);
end

function r = passFail(ok)
if ok, r = 'PASS'; else, r = 'FAIL'; end
end

function r = passFlag(ok)
if ok, r = 'PASS'; else, r = 'FLAG'; end
end

function value = getField(s,name)
value = [];
if isfield(s,name)
    value = s.(name);
end
end
