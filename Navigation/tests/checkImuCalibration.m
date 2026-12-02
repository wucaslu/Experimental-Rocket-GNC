function report = checkImuCalibration(outputDirectory)
%CHECKIMUCALIBRATION Recovery tests of the IMU calibration procedure.
% report = checkImuCalibration() runs the data-reduction functions of
% docs/imu-calibration-procedure.md (functions/aux_Calibration) on synthetic
% calibration data made with the Sensors error law of sensorSettings.m
% (BMI088 'stressed' profile: biases, scale factors, non-orthogonality,
% mounting rotations, gyro g-sensitivity, nonlinearity, noise,
% quantization) and checks that the injected parameters are recovered
% within the uncertainty that the functions report:
%   A  utilities: normal gravity, error-set decomposition, correction
%   B  accelerometer: six/twenty-six position tumble, quadratic term,
%      covariance consistency (Monte Carlo), hand tumble + body alignment
%   C  gyroscope: static bias/g-sensitivity with Earth rate, rate table,
%      rotation method (indexed fixture and gravity-referenced hand tumble)
%   D  Allan deviation noise fit
%   E  thermal model
%   F  full-noise end-to-end run of the recommended bench sequence; INFO
%      rows compare the residuals with the 'calibrated' profile placeholders.
%   H  magnetometer (test T10): ellipsoid fit (hard and soft iron), alignment
%      to the accelerometer frame by the dot-product invariant, end-to-end
%      field-direction error (review items SEN-22, NAV-07).
%   G  the tools runImuCalibration and runImuAllan: simulated sessions
%      against the injected errors, and the real-data path (CSV read back,
%      raw counts with renamed columns, microsecond time and chip axes, a
%      skipped position with and without labels, a logging gap).
%   I  the magnetometer (T10) through runImuCalibration and the log path:
%      simulated session with the magnetometer, CSV read back, raw counts
%      with a chip axis map and a slower magnetometer (rows without a reading,
%      or its own time column), a separate T10 log, the required field
%      magnitude, and the hand-off to NavCalibrationSource = 'file'.
% report = checkImuCalibration(outputDirectory) also writes
% imu-calibration-checks.json. Synthetic noise uses fixed seeds, so results
% are deterministic. Runtime is about 70 s. The simulator reproduces
% the block law verified by tests/checkSensors.m (S1-S3); the Simulink
% model is not run.
if nargin<1
    outputDirectory = '';
end
navigationDirectory = fileparts(fileparts(mfilename('fullpath')));
previousPath = path;
cleanup = onCleanup(@() path(previousPath)); 
addpath(navigationDirectory,fullfile(navigationDirectory,'settings'), ...
    fullfile(navigationDirectory,'functions','aux_Calibration'));
rows = struct('Id',{},'Name',{},'Value',{},'Expected',{},'Tolerance',{}, ...
    'Result',{},'Source',{});

[S,pinkFilter] = imuLoadSensorSettings('stressed');
Scal = imuLoadSensorSettings('calibrated');
% Example laboratory location: replace with your own bench.
labLatitude = -22.0;     % [deg]
labHeight = 850;         % [m] ellipsoidal
g = imuLocalGravity(labLatitude,labHeight);
earthNED = imuEarthRate(labLatitude);
Ts = S.Acc.Ts;
whiteOnly = struct('Noise',{{'White'}});
zLimit = 4;              % normalized-error limit for single recoveries

%% A. Utilities
add('A1','WGS-84 normal gravity at equator / pole [m/s^2]', ...
    [imuLocalGravity(0,0) imuLocalGravity(90,0)],[9.7803253359 9.8321849378], ...
    'abs 1e-9',all(abs([imuLocalGravity(0,0) imuLocalGravity(90,0)] - ...
    [9.7803253359 9.8321849378]) < 1e-9),'NIMA TR8350.2 eq. 4-1');
add('A2','Lab gravity vs standard gravity [%]',100*(g/9.80665 - 1),NaN,'info',[], ...
    'scale-factor error if g0 were used');
for name = {'Gyro','Acc'}
    for profile = {S,Scal}
        X = profile{1}.(name{1});
        e = imuCalibrationDecompose(diag(1 + X.ScaleFactor)*X.OR);
        err = max(abs([e.ScaleFactor - X.Error.ScaleFactor; ...
            e.NonOrthogonality - X.Error.NonOrthogonality; ...
            e.MountingRotation - X.Error.MountingRotation]));
        add('A3',sprintf('%s %s: decompose(diag(1+SF)*OR) == error set', ...
            name{1},profile{1}.ErrorProfile),err,0,'abs 1e-10',err < 1e-10, ...
            'sensorBuildErrors convention');
    end
end
% Exact inversion of the full deterministic law (noise and quantization off).
stream = RandStream('mt19937ar','Seed',7);
fTrue = 10*g*(2*rand(stream,3,500) - 1);
wTrue = deg2rad(1000)*(2*rand(stream,3,500) - 1);
noNoise = struct('Noise',{{}},'Quantize',false);
yA = imuCalibrationSimulate(S.Acc,fTrue,noNoise);
yG = imuCalibrationSimulate(S.Gyro,wTrue,setfield(noNoise,'SpecificForce',fTrue)); %#ok<SFLD>
calTrue = trueCalibration(S);
[fHat,wHat] = imuCalibrationApply(calTrue,yA,yG);
add('A4','Correction inverts the error law: max |f err| / |f| and |w err| / |w|', ...
    [max(abs(fHat - fTrue),[],'all')/max(abs(fTrue),[],'all') ...
    max(abs(wHat - wTrue),[],'all')/max(abs(wTrue),[],'all')],[0 0],'1e-12', ...
    max(abs(fHat - fTrue),[],'all')/max(abs(fTrue),[],'all') < 1e-12 && ...
    max(abs(wHat - wTrue),[],'all')/max(abs(wTrue),[],'all') < 1e-12, ...
    'imuCalibrationApply incl. K2 and G');

%% B. Accelerometer static tests (white noise + quantization)
dwell = 60;
six = imuCalibrationDesign('six',struct('Gravity',g,'Dwell',dwell,'Acc',S.Acc,'Gyro',S.Gyro));
X = S.Acc;
X.NLScaleFactor = 0*X.NLScaleFactor;
Ktrue = diag(1 + X.ScaleFactor)*X.OR;
m = positionMeans(X,g*six.Up,dwell,Ts,whiteOnly,100);
cal = imuAccelCalibrate(m.Mean,struct('Method','known','Up',six.Up,'Gravity',g, ...
    'Sigma',m.Std./sqrt(m.Count)));
z = [(cal.Bias - X.Bias)./cal.Std.Bias; (cal.K(:) - Ktrue(:))./cal.Std.K(:)];
add('B1','Accel six-position, linear: max |error|/sigma over b, K',max(abs(z)),0, ...
    sprintf('< %g',zLimit),max(abs(z)) < zLimit,'IEEE 1293 tumble, known orientations');
add('B1a','Accel six-position: reported / predicted sigma (bias, SF)', ...
    [mean(cal.Std.Bias./six.Predicted.Acc.Bias) ...
    mean(diag(cal.Std.K)./diag(six.Predicted.Acc.K))],[1 1],'rel 10%', ...
    all(abs([mean(cal.Std.Bias./six.Predicted.Acc.Bias) ...
    mean(diag(cal.Std.K)./diag(six.Predicted.Acc.K))] - 1) < 0.10), ...
    'imuCalibrationDesign prediction');
add('B1b','Accel six-position chi-square per dof',cal.ChiSquarePerDof,1,'info',[], ...
    'residual consistent with noise');

% Quadratic term (the block nonlinearity) on six and twenty-six positions.
X = S.Acc;
Ktrue = diag(1 + X.ScaleFactor)*X.OR;
K2true = X.NLScaleFactor.^2./(1 + X.ScaleFactor).^2;
twentysix = imuCalibrationDesign('twentysix',struct('Gravity',g,'Dwell',dwell,'Acc',S.Acc));
designs = {six,twentysix};
for d = 1:2
    D = designs{d};
    m = positionMeans(X,g*D.Up,dwell,Ts,whiteOnly,200 + 50*d);
    cal = imuAccelCalibrate(m.Mean,struct('Method','known','Up',D.Up,'Gravity',g, ...
        'Model','quadratic','Sigma',m.Std./sqrt(m.Count)));
    z = [(cal.Bias - X.Bias)./cal.Std.Bias; (cal.K(:) - Ktrue(:))./cal.Std.K(:); ...
        (cal.K2 - K2true)./cal.Std.K2];
    add('B2',sprintf('Accel %s, quadratic: max |error|/sigma over b, K, K2',D.Name), ...
        max(abs(z)),0,sprintf('< %g',zLimit),max(abs(z)) < zLimit, ...
        'IEEE 1293 K2 from 0/+1/-1 g per axis');
    add('B2a',sprintf('Accel %s: K2 estimate / truth',D.Name),(cal.K2./K2true).',[1 1 1], ...
        'info',[],'0.5 %FS bow of the BMI088 model');
    k2RelativeSigmaTumble = 100*max(cal.Std.K2./K2true);
end

% Covariance consistency: normalized squared error over repeated runs.
trials = 200;
z2 = zeros(12,trials);
X = S.Acc;
X.NLScaleFactor = 0*X.NLScaleFactor;
Ktrue = diag(1 + X.ScaleFactor)*X.OR;
for k = 1:trials
    m = positionMeans(X,g*six.Up,10,Ts,whiteOnly,1000 + 10*k);
    cal = imuAccelCalibrate(m.Mean,struct('Method','known','Up',six.Up,'Gravity',g, ...
        'Sigma',m.Std./sqrt(m.Count)));
    z2(:,k) = [(cal.Bias - X.Bias)./cal.Std.Bias; (cal.K(:) - Ktrue(:))./cal.Std.K(:)].^2;
end
add('B3','Accel covariance consistency: mean normalized squared error (200 runs)', ...
    mean(z2,'all'),1,'0.85-1.15',abs(mean(z2,'all') - 1) < 0.15, ...
    'GUM Type A uncertainty is realistic');

% Hand tumble with unknown orientations, then body alignment.
stream = RandStream('mt19937ar','Seed',11);
upRandom = randn(stream,3,24);
upRandom = upRandom./sqrt(sum(upRandom.^2,1));
m = positionMeans(X,g*upRandom,30,Ts,whiteOnly,300);
cal = imuAccelCalibrate(m.Mean,struct('Method','unknown','Gravity',g, ...
    'Sigma',m.Std./sqrt(m.Count)));
Q = cal.K\Ktrue;                         % residual geometry: orthogonal if perfect
eResidual = imuCalibrationDecompose(Q);
eEstimate = imuCalibrationDecompose(cal.K,cal.CovarianceK);
z = [(cal.Bias - X.Bias)./cal.Std.Bias; ...
    eResidual.ScaleFactor./eEstimate.Std.ScaleFactor; ...
    eResidual.NonOrthogonality./eEstimate.Std.NonOrthogonality];
add('B4','Accel hand tumble (24 unknown orientations): max |error|/sigma over b, SF, N', ...
    max(abs(z)),0,sprintf('< %g',zLimit),cal.Converged && max(abs(z)) < zLimit, ...
    'autocalibration |f| = g');
upBody = [0 1 0; 0 0 1; -1 0 0];        % columns: level (-z up), nose up (+x), +y up
mBody = positionMeans(X,g*upBody,30,Ts,whiteOnly,400);
fCal = cal.K\(mBody.Mean - cal.Bias);
[C,alignment] = imuBodyAlignment(fCal(:,1:2),g*upBody(:,1:2));
Kbody = cal.K*C.';
eBody = imuCalibrationDecompose(Kbody\Ktrue);
add('B5','Accel hand tumble + 2-attitude body alignment: residual rotation [deg]', ...
    rad2deg(eBody.MisalignmentAngle),0,'< 0.01',rad2deg(eBody.MisalignmentAngle) < 0.01, ...
    'Wahba / SVD (imuBodyAlignment)');
add('B5a','Third (check) attitude angle error [deg]', ...
    rad2deg(acos(min(1,(C*fCal(:,3)).'*upBody(:,3)/norm(fCal(:,3))))),0,'info',[], ...
    sprintf('alignment residuals %s deg',mat2str(rad2deg(alignment.AngleResidual),2)));

% Centrifuge / rate-table spin arm: each axis radial at 2..20 g, both signs,
% another axis vertical (1 g), plus the six static positions.
X = S.Acc;
Ktrue = diag(1 + X.ScaleFactor)*X.OR;
K2true = X.NLScaleFactor.^2./(1 + X.ScaleFactor).^2;
levels = [2 5 10 15 20]*g;
Fc = g*six.Up;
for j = 1:3
    k = mod(j,3) + 1;
    for s = [1 -1]
        for a = levels
            Fc(:,end+1) = s*a*((1:3).'==j) + g*((1:3).'==k); %#ok<AGROW>
        end
    end
end
m = positionMeans(X,Fc,20,Ts,whiteOnly,450);
cal = imuAccelCalibrate(m.Mean,struct('Method','known','SpecificForce',Fc,'Gravity',g, ...
    'Model','quadratic','Sigma',m.Std./sqrt(m.Count)));
z = [(cal.Bias - X.Bias)./cal.Std.Bias; (cal.K(:) - Ktrue(:))./cal.Std.K(:); ...
    (cal.K2 - K2true)./cal.Std.K2];
add('B6','Accel centrifuge 2-20 g + six positions, quadratic: max |error|/sigma', ...
    max(abs(z)),0,sprintf('< %g',zLimit),max(abs(z)) < zLimit,'IEEE 836 centrifuge test');
add('B6a','Accel K2 relative sigma [%]: centrifuge vs 1 g tumble (twenty-six)', ...
    [100*max(cal.Std.K2./K2true) k2RelativeSigmaTumble],NaN,'info',[], ...
    'white noise only; quadratic term needs high g');

%% C. Gyroscope static, rate-table and rotation tests (white noise + quantization)
X = S.Gyro;
X.NLScaleFactor = 0*X.NLScaleFactor;
KgTrue = diag(1 + X.ScaleFactor)*X.OR;
earthFixture = imuEarthRate(labLatitude,six.Rotation);
F = g*six.Up;
m = positionMeans(X,earthFixture,dwell,Ts,setfield(whiteOnly,'SpecificForce',F),500); %#ok<SFLD>
calG = imuGyroStaticCalibrate(m.Mean,F,struct('EarthRate',earthFixture, ...
    'Sigma',m.Std./sqrt(m.Count)));
z = [(calG.Bias - X.Bias)./calG.Std.Bias; (calG.G(:) - X.GSensitivity(:))./calG.Std.G(:)];
add('C1','Gyro six-position bias + g-sensitivity (Earth rate removed): max |error|/sigma', ...
    max(abs(z)),0,sprintf('< %g',zLimit),max(abs(z)) < zLimit,'IEEE 1431 static drift tests');
add('C1a','Gyro bias sigma: reported / predicted',mean(calG.Std.Bias./six.Predicted.Gyro.Bias), ...
    1,'rel 10%',abs(mean(calG.Std.Bias./six.Predicted.Gyro.Bias) - 1) < 0.10, ...
    'imuCalibrationDesign prediction');
calNoEarth = imuGyroStaticCalibrate(m.Mean,F,struct('Sigma',m.Std./sqrt(m.Count)));
add('C1b','Earth rate not removed: largest g-sensitivity error / sigma', ...
    max(abs((calNoEarth.G(:) - X.GSensitivity(:))./calNoEarth.Std.G(:))),NaN,'info',[], ...
    '15.04 deg/h aliased into G');

rates = deg2rad([10 50 100 200 500 1000 1500]);
for model = {'linear','quadratic'}
    X = S.Gyro;
    if strcmp(model{1},'linear')
        X.NLScaleFactor = 0*X.NLScaleFactor;
    end
    KgTrue = diag(1 + X.ScaleFactor)*X.OR;
    K2gTrue = X.NLScaleFactor.^2./(1 + X.ScaleFactor).^2;
    [yMean,yStd,count,reference,fSegment] = rateTable(X,rates,10,Ts,g,six,labLatitude);
    calR = imuGyroRateCalibrate(yMean,reference,struct('Model',model{1}, ...
        'SpecificForce',fSegment,'GSensitivity',calG.G,'Sigma',yStd./sqrt(count), ...
        'FullScale',S.Gyro.UpperLim));
    z = [(calR.K(:) - KgTrue(:))./calR.Std.K(:)];
    if strcmp(model{1},'quadratic')
        z = [z; (calR.K2 - K2gTrue)./calR.Std.K2]; %#ok<AGROW>
    end
    add('C2',sprintf('Gyro rate table (+/-10..1500 deg/s, 3 axes), %s: max |error|/sigma',model{1}), ...
        max(abs(z)),0,sprintf('< %g',zLimit),max(abs(z)) < zLimit, ...
        'IEEE 1431 / 952 scale-factor test');
    if strcmp(model{1},'quadratic')
        calLin = imuGyroRateCalibrate(yMean,reference,struct('SpecificForce',fSegment, ...
            'GSensitivity',calG.G,'Sigma',yStd./sqrt(count),'FullScale',S.Gyro.UpperLim));
        add('C2a','Gyro SF nonlinearity (best-fit line) [%FS], model bound 0.05 %FS', ...
            100*calLin.Nonlinearity.',0.05*[1 1 1],'info',[],'one-sided quadratic bow');
        add('C2b','Gyro SF asymmetry [%] (bow seen as asymmetry by the linear fits)', ...
            100*calLin.Asymmetry.',[0 0 0],'info',[],'IEEE 1431 definition');
    end
end

% Continuous bench sequence: 26 positions, turns between them.
Sl = S;
Sl.Acc.NLScaleFactor = 0*Sl.Acc.NLScaleFactor;
Sl.Gyro.NLScaleFactor = 0*Sl.Gyro.NLScaleFactor;
KgTrue = diag(1 + Sl.Gyro.ScaleFactor)*Sl.Gyro.OR;
benchLog = imuCalibrationSimulateLog(Sl,pinkFilter,struct('Design','twentysix', ...
    'Sequence','forward','InitialDwell',60,'Dwell',10,'TurnTime',4, ...
    'Latitude',labLatitude,'Height',labHeight,'Seed',600,'Noise',{{'White'}}));
yAcc = benchLog.Acc;
yGyro = benchLog.Gyro;
segments = imuStaticSegments(benchLog.Time,yAcc,yGyro);
add('C3','Static intervals detected in the 26-position sequence',numel(segments.Count), ...
    26,'== 26',numel(segments.Count)==26,'imuStaticSegments');
if numel(segments.Count)==26
    calA = imuAccelCalibrate(segments.Acc.Mean,struct('Method','known','Up',twentysix.Up, ...
        'Gravity',g,'Sigma',segments.Acc.Std./sqrt(segments.Count)));
    fStatic = imuCalibrationApply(struct('Acc',calA),segments.Acc.Mean);
    earth26 = imuEarthRate(labLatitude,twentysix.Rotation);
    calGs = imuGyroStaticCalibrate(segments.Gyro.Mean,fStatic,struct('EarthRate',earth26, ...
        'Sigma',segments.Gyro.Std./sqrt(segments.Count)));
    fSamples = imuCalibrationApply(struct('Acc',calA),yAcc);
    turns = size(segments.Motion,2);
    Rref = zeros(3,3,turns);
    for s = 1:turns
        Rref(:,:,s) = twentysix.Rotation(:,:,s).'*twentysix.Rotation(:,:,s+1);
    end
    startAttitude = twentysix.Rotation(:,:,1:turns);   % fixture -> NED
    calRot = imuGyroRotationCalibrate(yGyro,Ts,segments.Motion,struct('Rotation',Rref), ...
        struct('Bias',calGs.Bias,'GSensitivity',calGs.G,'SpecificForce',fSamples, ...
        'EarthRateNED',earthNED,'StartAttitude',startAttitude));
    z = (calRot.K(:) - KgTrue(:))./calRot.Std.K(:);
    add('C4','Gyro rotation method, indexed fixture (25 turns): max |error|/sigma over K', ...
        max(abs(z)),0,sprintf('< %g',zLimit),calRot.Converged && max(abs(z)) < zLimit, ...
        'angular-displacement method');
    add('C4a','Gyro rotation method: largest scale-factor sigma [%]', ...
        100*max(diag(calRot.Std.K)),NaN,'info',[],'per-turn integrated noise');
    % Hand tumble: gravity-referenced turns; Earth rate unknown (not removed).
    calGh = imuGyroStaticCalibrate(segments.Gyro.Mean,fStatic, ...
        struct('Sigma',segments.Gyro.Std./sqrt(segments.Count)));
    gravity = struct('GravityStart',fStatic(:,1:end-1),'GravityEnd',fStatic(:,2:end));
    calHand = imuGyroRotationCalibrate(yGyro,Ts,segments.Motion,gravity, ...
        struct('Bias',calGh.Bias,'GSensitivity',calGh.G,'SpecificForce',fSamples));
    earthAllowance = norm(earthNED)*4/(pi/2);    % Earth rate x turn time / turn angle
    excess = abs(calHand.K(:) - KgTrue(:)) - zLimit*calHand.Std.K(:);
    add('C5','Gyro gravity-referenced hand tumble: max |error| - 4 sigma (Earth rate allowance)', ...
        max(excess),earthAllowance,sprintf('< %.1e',earthAllowance), ...
        calHand.Converged && max(excess) < earthAllowance,'Tedaldi-type field method');
end

%% D. Allan deviation (white + random walk + quantization)
for name = {'Gyro','Acc'}
    X = S.(name{1});
    hours = 6;
    if strcmp(name{1},'Acc'), hours = 2; end
    n = round(hours*3600/Ts);
    y = imuCalibrationSimulate(X,zeros(3,n),struct('Noise',{{'White','Brown'}},'Seed',700));
    [tau,adev,relErr] = imuAllanDeviation(y,Ts);
    fit = imuAllanFit(tau,adev,relErr);
    Nexpected = sqrt((X.Noise.White.Variance(:) + X.Quant^2/12)*Ts);
    add('D1',sprintf('%s Allan white-noise coefficient N / expected',name{1}), ...
        (fit.N./Nexpected).',[1 1 1],'rel 3%',all(abs(fit.N./Nexpected - 1) < 0.03), ...
        'N = PSD/sqrt(2) incl. LSB^2/12');
    add('D2',sprintf('%s Allan random-walk coefficient K / Brown.Sigma',name{1}), ...
        (fit.K./X.Noise.Brown.Sigma(:)).',[1 1 1],'rel 35%', ...
        all(abs(fit.K./X.Noise.Brown.Sigma(:) - 1) < 0.35),sprintf('%g h record',hours));
end
X = S.Gyro;
n = round(6*3600/Ts);
y = imuCalibrationSimulate(X,zeros(3,n),struct('Seed',701,'PinkFilter',{pinkFilter}));
[tau,adev,relErr] = imuAllanDeviation(y,Ts);
fitG = imuAllanFit(tau,adev,relErr,struct('Kind','gyro'));
add('D3','Gyro full model: ARW [deg/sqrt(h)], BI [deg/h], RRW [deg/h/sqrt(h)] (x axis)', ...
    [fitG.Conventional.ARW_deg_per_sqrth(1) fitG.Conventional.BiasInstability_deg_per_h(1) ...
    fitG.Conventional.RRW_deg_per_h_per_sqrth(1)],NaN,'info',[],'sensorSettings values');
X = S.Acc;
n = round(2*3600/Ts);
y = imuCalibrationSimulate(X,zeros(3,n),struct('Seed',702,'PinkFilter',{pinkFilter}));
[tau,adev,relErr] = imuAllanDeviation(y,Ts);
fitA = imuAllanFit(tau,adev,relErr,struct('Kind','accel'));
add('D4','Accel full model: VRW [m/s/sqrt(h)], BI [mg], bias RW [mg/sqrt(h)] (x axis)', ...
    [fitA.Conventional.VRW_m_per_s_per_sqrth(1) fitA.Conventional.BiasInstability_mg(1) ...
    fitA.Conventional.BiasRandomWalk_mg_per_sqrth(1)],NaN,'info',[],'sensorSettings values');
add('D5','Allan minimum: gyro [deg/h] at tau [s], accel [mg] at tau [s] (x axes)', ...
    [rad2deg(fitG.Minimum(1))*3600 fitG.TauMinimum(1) fitA.Minimum(1)/9.80665e-3 ...
    fitA.TauMinimum(1)],NaN,'info',[],'longest useful averaging time');

%% E. Thermal model
temperature = [-10 5 20 35 50];
truthCoefficients = [0.02 -3e-4 4e-6; -0.01 2e-4 -2e-6; 0.05 1e-4 0];   % [m/s^2, /K, /K^2]
dT = temperature - 20;
stream = RandStream('mt19937ar','Seed',13);
values = truthCoefficients*(dT.^((0:2).')) + 2e-5*randn(stream,3,5);
model = imuThermalFit(temperature,values,2,20);
z = (model.Coefficients - truthCoefficients)./model.Std;
add('E1','Thermal fit (5 soaks, order 2): max |coefficient error|/sigma',max(abs(z),[],'all'), ...
    0,'< 5',max(abs(z),[],'all') < 5,'bias temperature sensitivity');
thermalError = max(abs(imuThermalEvaluate(model,27) - truthCoefficients*(7.^((0:2).'))));
add('E2','Thermal model at 27 degC: max |error| [m/s^2]',thermalError,0,'< 1e-4', ...
    thermalError < 1e-4,'imuThermalEvaluate');

%% F. End-to-end bench run with the full noise model (INFO vs placeholders)
% Recommended sequence: 120 s warm-up tail, 26 positions forward then back
% in reverse (A-B-B-A cancels linear drift), 30 s dwell, 4 s turns.
[benchLog,benchTruth] = imuCalibrationSimulateLog(S,pinkFilter,struct('Design','twentysix', ...
    'Sequence','forward-reverse','InitialDwell',120,'Dwell',30,'TurnTime',4, ...
    'Latitude',labLatitude,'Height',labHeight,'Seed',800));
rotations = benchTruth.Rotation;
upAll = benchTruth.Up;
yAcc = benchLog.Acc;
yGyro = benchLog.Gyro;
segments = imuStaticSegments(benchLog.Time,yAcc,yGyro);
P = size(rotations,3);
add('F1','Static intervals detected (full noise, 51 positions)',numel(segments.Count),P, ...
    sprintf('== %d',P),numel(segments.Count)==P,'imuStaticSegments');
if numel(segments.Count)==P
    % Linear model: in a 1 g tumble the quadratic term (0.2 mg at 1 g) is
    % below the bias random walk over the run (see F7); take K2 from a
    % centrifuge test instead (B6).
    calA = imuAccelCalibrate(segments.Acc.Mean,struct('Method','known','Up',upAll, ...
        'Gravity',g));
    calAq = imuAccelCalibrate(segments.Acc.Mean,struct('Method','known','Up',upAll, ...
        'Gravity',g,'Model','quadratic'));
    fStatic = imuCalibrationApply(struct('Acc',calA),segments.Acc.Mean);
    earthAll = imuEarthRate(labLatitude,rotations);
    calGs = imuGyroStaticCalibrate(segments.Gyro.Mean,fStatic,struct('EarthRate',earthAll));
    fSamples = imuCalibrationApply(struct('Acc',calA),yAcc);
    turns = P - 1;
    Rref = zeros(3,3,turns);
    for s = 1:turns
        Rref(:,:,s) = rotations(:,:,s).'*rotations(:,:,s+1);
    end
    calRot = imuGyroRotationCalibrate(yGyro,Ts,segments.Motion,struct('Rotation',Rref), ...
        struct('Bias',calGs.Bias,'GSensitivity',calGs.G,'SpecificForce',fSamples, ...
        'EarthRateNED',earthNED,'StartAttitude',rotations(:,:,1:turns)));
    staticMask = segments.Static;
    residualReport('Acc',calA.K,calA.Bias,calA.CovarianceK,calA.Std.Bias,S.Acc,Scal.Acc, ...
        mean(benchTruth.AccBias(:,staticMask),2),benchTruth.AccBias(:,staticMask),'mg',1e3/9.80665);
    residualReport('Gyro',calRot.K,calGs.Bias,calRot.CovarianceK,calGs.Std.Bias,S.Gyro, ...
        Scal.Gyro,mean(benchTruth.GyroBias(:,staticMask),2),benchTruth.GyroBias(:,staticMask), ...
        'deg/s',180/pi);
    gError = max(abs(calGs.G - S.Gyro.GSensitivity),[],'all')*9.80665*180/pi;
    add('F6','Gyro g-sensitivity residual [deg/s/g] (model 0.1 max per row)',gError,NaN, ...
        'info',[],'removed by the correction; not in the calibrated profile');
    add('F7','Accel K2 from the 1 g tumble (quadratic fit) / truth',(calAq.K2./ ...
        (S.Acc.NLScaleFactor.^2./(1 + S.Acc.ScaleFactor).^2)).',[1 1 1],'info',[], ...
        'not resolvable under the bias random walk');
    add('F8','Sequence duration [min]',benchLog.Time(end)/60,NaN,'info',[],'bench time');
end

%% G. Tools: simulated and real-data paths (runImuCalibration, runImuAllan)
toolFolder = tempname;
mkdir(toolFolder);
removeToolFolder = onCleanup(@() rmdir(toolFolder,'s')); 
bench = struct('Verbose',false,'Latitude',labLatitude,'Height',labHeight);
simConfig = bench;
simConfig.OutputDirectory = toolFolder;
simConfig.Name = 'sim';
calSim = runImuCalibration('simulate',simConfig);
add('G1','runImuCalibration simulate: largest |error|/sigma vs injected errors', ...
    calSim.Truth.MaxNormalizedError,0,sprintf('< %g',zLimit), ...
    calSim.Truth.MaxNormalizedError < zLimit,'default simulated bench session');
expectedFiles = {'Report','Calibration','SuggestedSettings','SegmentsFigure', ...
    'ResidualsFigure','SimulatedLog'};
present = cellfun(@(f) isfield(calSim.Files,f) && isfile(calSim.Files.(f)),expectedFiles);
add('G1a','runImuCalibration output files written',nnz(present),numel(expectedFiles), ...
    'all',all(present),'JSON report, MAT, settings text, 2 figures, log CSV');
% Real-data path: the CSV just written, processed as a real log.
fullEarth = bench;
fullEarth.EarthRate = 'full';
calCsv = runImuCalibration(calSim.Files.SimulatedLog,fullEarth);
dK = max([abs(calCsv.Calibration.Acc.K - calSim.Calibration.Acc.K) ...
    abs(calCsv.Calibration.Gyro.K - calSim.Calibration.Gyro.K)],[],'all');
dB = max(abs([calCsv.Calibration.Acc.Bias - calSim.Calibration.Acc.Bias; ...
    calCsv.Calibration.Gyro.Bias - calSim.Calibration.Gyro.Bias]));
add('G2','Real-data path (CSV log read back): max |K| and |bias| difference vs in-memory run', ...
    [dK dB],[0 0],'< 1e-9',dK < 1e-9 && dB < 1e-9,'imuLogWrite / imuLogRead round trip');
calVertical = runImuCalibration(calSim.Files.SimulatedLog,bench);
add('G2a','Real-log default EarthRate ''vertical'' vs ''full'': gyro bias change [deg/h], K change', ...
    [max(abs(calVertical.Calibration.Gyro.Bias - calSim.Calibration.Gyro.Bias))*180/pi*3600 ...
    max(abs(calVertical.Calibration.Gyro.K - calSim.Calibration.Gyro.K),[],'all')],NaN, ...
    'info',[],'horizontal Earth rate left in the data');
% Raw counts, microsecond time, chip axes and renamed columns.
L = imuLogRead(calSim.Files.SimulatedLog);
A = [0 1 0; -1 0 0; 0 0 1];                      % chip -> body axes
chipAcc = A.'*L.Acc;
chipGyro = A.'*L.Gyro;
T = table(round(L.Time*1e6).',round(chipAcc(1,:)/9.80665*1365).', ...
    round(chipAcc(2,:)/9.80665*1365).',round(chipAcc(3,:)/9.80665*1365).', ...
    round(rad2deg(chipGyro(1,:))*16.384).',round(rad2deg(chipGyro(2,:))*16.384).', ...
    round(rad2deg(chipGyro(3,:))*16.384).',L.Temperature.',L.Label.', ...
    'VariableNames',{'time_us','acc_x','acc_y','acc_z','gyr_x','gyr_y','gyr_z', ...
    'temperature','position'});
countsFile = fullfile(toolFolder,'counts.csv');
writetable(T,countsFile);
R = imuLogRead(countsFile,struct('Columns',struct('Time','time_us', ...
    'Acc',{{'acc_x','acc_y','acc_z'}},'Gyro',{{'gyr_x','gyr_y','gyr_z'}}, ...
    'Temperature','temperature','Label','position'),'TimeUnit','us', ...
    'AccUnit','counts','GyroUnit','counts','AccRange',24,'GyroRange',2000,'AxisMap',A));
countErrors = [max(abs(R.Acc - L.Acc),[],'all') max(abs(R.Gyro - L.Gyro),[],'all') ...
    max(abs(R.Time - L.Time)) nnz(R.Label ~= L.Label)];
add('G3','Raw-count log (us, chip axes, renamed columns): max |acc|, |gyro|, |t| error, label mismatches', ...
    countErrors,[0 0 0 0],'< 1e-9, 0',all(countErrors(1:3) < 1e-9) && countErrors(4)==0, ...
    'imuLogRead units / ranges / axis map');
% A skipped position: labels keep the assignment right; without labels the
% tool must stop instead of mis-assigning positions.
labeled = L.Label ~= "";
starts = find(diff([false labeled]) == 1);
stops = find(diff([labeled false]) == -1);
keep = true(1,numel(L.Time));
keep(starts(10):stops(10)) = false;
M = L;
M.Time = (0:nnz(keep)-1)*L.Info.Ts;
M.Acc = L.Acc(:,keep);
M.Gyro = L.Gyro(:,keep);
M.Temperature = L.Temperature(keep);
M.Label = L.Label(keep);
calMissing = runImuCalibration(M,fullEarth);
zMissing = max(abs(calMissing.Calibration.Gyro.K - calSim.Calibration.Gyro.K)./ ...
    calSim.Gyroscope.StdK,[],'all');
add('G4','Skipped position, labeled log: positions used, max |gyro K change|/sigma', ...
    [calMissing.Positions.Count zMissing],[50 0],'== 50, < 4', ...
    calMissing.Positions.Count==50 && zMissing < zLimit,'label-based assignment');
M.Label = [];
errorId = '';
try
    runImuCalibration(M,bench);
catch err
    errorId = err.identifier;
end
add('G4a','Skipped position, unlabeled log: stops with a position-count error', ...
    double(strcmp(errorId,'runImuCalibration:PositionCount')),1,'== 1', ...
    strcmp(errorId,'runImuCalibration:PositionCount'),'no silent mis-assignment');
% Hand tumble (orientations unknown).
handConfig = bench;
handConfig.Design = 'unknown';
calHandTool = runImuCalibration('simulate',handConfig);
zHand = max(abs([calHandTool.Truth.Acc.MaxZ; calHandTool.Truth.Gyro.ScaleFactorZ; ...
    calHandTool.Truth.Gyro.NonOrthogonalityZ]));
add('G5','runImuCalibration hand tumble: max |error|/sigma (accel; gyro SF, N)',zHand,0, ...
    sprintf('< %g',zLimit),zHand < zLimit,'Design ''unknown'', gravity-referenced gyro');
% Allan tool: simulated record, then the real-data path.
allanSim = runImuAllan('simulate',struct('Verbose',false,'OutputDirectory',toolFolder, ...
    'Simulation',struct('Hours',3,'Noise',{{'White','Brown'}})));
ratios = [allanSim.Truth.Gyro.RatioN.' allanSim.Truth.Acc.RatioN.'];
add('G6','runImuAllan simulate (3 h): N / expected, gyro and accel',ratios,ones(1,6), ...
    'rel 3%',all(abs(ratios - 1) < 0.03),'white noise incl. quantization');
add('G6a','runImuAllan simulate: accel K / Brown.Sigma',allanSim.Truth.Acc.RatioK.',[1 1 1], ...
    'rel 35%',all(abs(allanSim.Truth.Acc.RatioK - 1) < 0.35),'bias random walk');
flags = {allanSim.Checks(strcmp({allanSim.Checks.Result},'FLAG')).Check};
add('G6b','runImuAllan record checks on a clean static record: FLAG rows',numel(flags),0, ...
    '== 0',isempty(flags),strjoin([{'none'} flags],'; '));
staticLog = imuCalibrationSimulateLog(S,pinkFilter,struct('Mode','static', ...
    'Duration',1800,'Seed',710,'Labels',false));
staticFile = fullfile(toolFolder,'static.csv');
imuLogWrite(staticLog,staticFile);
a1 = runImuAllan(staticLog,struct('Verbose',false));
a2 = runImuAllan(staticFile,struct('Verbose',false));
dAllan = max(abs([a1.Sensors.Gyro.Adev./a2.Sensors.Gyro.Adev; ...
    a1.Sensors.Acc.Adev./a2.Sensors.Acc.Adev] - 1),[],'all');
add('G7','runImuAllan real-data path (CSV): max relative Allan deviation difference',dAllan,0, ...
    '< 1e-12',dAllan < 1e-12,'imuLogWrite / imuLogRead round trip');
gapLog = staticLog;
half = round(numel(gapLog.Time)/2);
gapLog.Time(half:end) = gapLog.Time(half:end) + 5;       % a 5 s logging gap
a3 = runImuAllan(gapLog,struct('Verbose',false));
add('G7a','Log with a 5 s gap: analysed duration [s] (longest gap-free stretch)',a3.Duration, ...
    900,'~900',abs(a3.Duration - 900) < 1,'GapPolicy longest');

%% H. Magnetometer: ellipsoid fit and alignment to the accelerometer frame
% A fixed site field (example bench values: replace with IGRF/WMM at your
% bench) seen in 24 random orientations, 10 s each, with the stressed
% magnetometer (hard iron, soft iron, 2 deg chip mounting), white noise and
% quantization. The accelerometer is taken as already calibrated into the
% body (fixture) frame, so the magnetometer is aligned to that frame.
fieldMagnitude = 23.5e-6;                % [T]
inclination = deg2rad(-38);              % [rad], positive down
declination = deg2rad(-21);              % [rad]
fieldNED = fieldMagnitude*[cos(inclination)*cos(declination); ...
    cos(inclination)*sin(declination); sin(inclination)];
X = S.Mag;
Ktrue = diag(1 + X.ScaleFactor)*X.OR;
stream = RandStream('mt19937ar','Seed',21);
P = 24;
upMag = zeros(3,P);
fieldBody = zeros(3,P);
for p = 1:P
    Cbn = randomRotation(stream);          % body -> NED
    upMag(:,p) = Cbn.'*[0; 0; -1];
    fieldBody(:,p) = Cbn.'*fieldNED;
end
m = positionMeans(X,fieldBody,10,Ts,whiteOnly,700);
sigmaMean = m.Std./sqrt(m.Count);
calE = imuMagCalibrate(m.Mean,struct('FieldMagnitude',fieldMagnitude,'Sigma',sigmaMean));
eShape = imuCalibrationDecompose(calE.K\Ktrue);       % orthogonal if the shape is right
zBias = (calE.Bias - X.Bias)./calE.Std.Bias;
add('H1','Mag ellipsoid fit (24 orientations): hard iron max |error|/sigma',max(abs(zBias)),0, ...
    sprintf('< %g',zLimit),calE.Converged && max(abs(zBias)) < zLimit,'|B| = local field');
placeholder = Scal.Mag.Error;
shape = 100*max(abs([eShape.ScaleFactor; eShape.NonOrthogonality]));
add('H1a','Mag ellipsoid fit: residual soft iron max(|SF|,|N|) [%] < calibrated placeholder', ...
    shape,100*max(abs([placeholder.ScaleFactor; placeholder.NonOrthogonality])), ...
    sprintf('< %.2f',100*max(abs(placeholder.ScaleFactor))), ...
    shape < 100*max(abs(placeholder.ScaleFactor)),'calibrated profile assumption');
calM = imuMagCalibrate(m.Mean,struct('FieldMagnitude',fieldMagnitude,'Sigma',sigmaMean, ...
    'Up',upMag));
eFull = imuCalibrationDecompose(calM.K\Ktrue);        % identity if fully calibrated
add('H2','Mag alignment (dot-product invariant): residual rotation [deg] < calibrated placeholder', ...
    rad2deg(eFull.MisalignmentAngle),rad2deg(norm(placeholder.MountingRotation)), ...
    sprintf('< %.2f',rad2deg(norm(placeholder.MountingRotation))), ...
    eFull.MisalignmentAngle < norm(placeholder.MountingRotation),'heading not needed');
add('H2a','Mag alignment: inclination estimate error [deg]', ...
    rad2deg(calM.Inclination - inclination),0,'< 0.05', ...
    abs(rad2deg(calM.Inclination - inclination)) < 0.05,'c = -sin(inclination)');
add('H2b','Mag alignment: reported rotation sigma [deg]',rad2deg(calM.Std.Alignment.'), ...
    NaN,'info',[],sprintf('residual rotation vector %s deg', ...
    mat2str(rad2deg(eFull.MountingRotation.'),2)));
% End to end on 500 new orientations (deterministic law: calibration error only).
noNoiseMag = struct('Noise',{{}},'Quantize',false);
angleRaw = zeros(1,500);
angleCal = zeros(1,500);
for k = 1:500
    Cbn = randomRotation(stream);
    Bb = Cbn.'*fieldNED;
    yk = imuCalibrationSimulate(X,Bb,noNoiseMag);
    angleRaw(k) = vectorAngle(yk,Bb);
    angleCal(k) = vectorAngle(calM.K\(yk - calM.Bias),Bb);
end
add('H3','Mag corrected field direction error, max over 500 orientations [deg]', ...
    rad2deg(max(angleCal)),0,'< 0.2',rad2deg(max(angleCal)) < 0.2,'imuMagCalibrate end to end');
add('H3a','Mag raw field direction error, max over the same orientations [deg]', ...
    rad2deg(max(angleRaw)),NaN,'info',[],'stressed: hard iron, soft iron, 2 deg mounting');
add('H4','Mag residual hard iron [uT] vs calibrated placeholder', ...
    1e6*max(abs(calM.K\(X.Bias - calM.Bias))),1e6*max(abs(placeholder.Bias)),'info',[], ...
    sprintf('reported sigma %s uT',mat2str(1e6*calM.Std.Bias.',2)));

%% I. Magnetometer (T10) through runImuCalibration and the log path
% The default simulated bench session with the magnetometer in the same
% positions and turns, in the bench field of group H.
magConfig = simConfig;
magConfig.Name = 'simmag';
magConfig.Simulation = struct('MagField',fieldNED);
calMagSim = runImuCalibration('simulate',magConfig);
dAccGyro = max(abs([calMagSim.Calibration.Acc.K(:) - calSim.Calibration.Acc.K(:); ...
    calMagSim.Calibration.Acc.Bias - calSim.Calibration.Acc.Bias; ...
    calMagSim.Calibration.Gyro.K(:) - calSim.Calibration.Gyro.K(:); ...
    calMagSim.Calibration.Gyro.Bias - calSim.Calibration.Gyro.Bias; ...
    calMagSim.Calibration.Gyro.G(:) - calSim.Calibration.Gyro.G(:)]));
add('I1','Magnetometer added to the simulated session: accelerometer and gyro results change by', ...
    dAccGyro,0,'== 0',dAccGyro == 0,'magnetometer simulated with its own seed');
tMag = calMagSim.Truth.Mag;
add('I2','runImuCalibration T10 (simulated session): max |error|/sigma (hard iron, soft iron, alignment, inclination)', ...
    tMag.MaxZ,0,sprintf('< %g',zLimit),tMag.MaxZ < zLimit,'imuMagCalibrate on the static intervals');
shapeLog = 100*max(abs([tMag.ScaleFactorError; tMag.NonOrthogonalityError]));
rotationLog = rad2deg(norm(tMag.MountingRotationError));
limits = [100*max(abs(placeholder.ScaleFactor)) rad2deg(norm(placeholder.MountingRotation))];
add('I2a','T10 residual soft iron [%] and rotation [deg] < calibrated placeholders', ...
    [shapeLog rotationLog],limits,'< placeholders',all([shapeLog rotationLog] < limits), ...
    sprintf('inclination error %.4f deg',tMag.InclinationErrorDeg));
saved = load(calMagSim.Files.Calibration);
hasCalMag = isfield(saved,'calMag');
angleLog = NaN(1,500);
if hasCalMag
    for k = 1:500
        Cbn = randomRotation(stream);
        Bb = Cbn.'*fieldNED;
        yk = imuCalibrationSimulate(X,Bb,noNoiseMag);
        angleLog(k) = vectorAngle(saved.calMag.K\(yk - saved.calMag.Bias),Bb);
    end
end
add('I3','Saved calMag: corrected field direction error, max over 500 orientations [deg]', ...
    rad2deg(max(angleLog)),0,'< 0.2',hasCalMag && rad2deg(max(angleLog)) < 0.2, ...
    '<Name>.mat holds cal, report and calMag');
magRows = calMagSim.Acceptance(startsWith({calMagSim.Acceptance.Check},'Mag'));
inclinationRow = magRows(contains({magRows.Check},'inclination'));
magFails = nnz(strcmp({magRows.Result},'FAIL'));
add('I4','T10 acceptance rows: number of rows, FAIL rows; inclination row passes', ...
    [numel(magRows) magFails],[10 0],'10 rows, 0 FAIL, inclination PASS', ...
    numel(magRows) == 10 && magFails == 0 && strcmp(inclinationRow.Result,'PASS'), ...
    strjoin(cellfun(@(r,v) sprintf('%s %s',r,v),{magRows.Result}, ...
    cellfun(@(x) num2str(x,3),{magRows.Value},'UniformOutput',false),'UniformOutput',false),'; '));
% Real-data path: the simulated CSV (with mx, my, mz) processed as a real log.
magCsv = fullEarth;
magCsv.Mag = struct('FieldMagnitude',fieldMagnitude,'Inclination',rad2deg(inclination));
calMagCsv = runImuCalibration(calMagSim.Files.SimulatedLog,magCsv);
dMagCsv = [max(abs(calMagCsv.Magnetometer.K - calMagSim.Magnetometer.K),[],'all') ...
    1e6*max(abs(calMagCsv.Magnetometer.Bias - calMagSim.Magnetometer.Bias))];
add('I5','T10 real-data path (CSV read back): max |K| and |offset| [uT] difference vs in-memory run', ...
    dMagCsv,[0 0],'< 1e-9',all(dMagCsv < 1e-9),'imuLogWrite / imuLogRead magnetometer columns');
errorId = '';
try
    runImuCalibration(calMagSim.Files.SimulatedLog,fullEarth);
catch err
    errorId = err.identifier;
end
withoutMag = fullEarth;
withoutMag.Mag = struct('Enabled',false);
calNoMag = runImuCalibration(calMagSim.Files.SimulatedLog,withoutMag);
fieldOk = strcmp(errorId,'runImuCalibration:MagFieldMagnitude') && isempty(calNoMag.Magnetometer);
add('I6','Log with magnetometer data and no field magnitude: stops; Mag.Enabled = false skips T10', ...
    double(fieldOk),1,'== 1',fieldOk,'no silent default field');
% Raw counts (LIS3MDL, 1711 LSB/gauss), the chip turned on the board, and a
% magnetometer read every 5th row: empty cells, or its own time column.
LM = imuLogRead(calMagSim.Files.SimulatedLog);
B = [0 -1 0; 1 0 0; 0 0 1];                     % magnetometer chip -> body axes
chipMag = B.'*LM.Mag;
lsb = 1e-4/1711;                                % [T]
fresh = mod(0:numel(LM.Time)-1,5) == 0;
magCounts = NaN(3,numel(LM.Time));
magCounts(:,fresh) = round(chipMag(:,fresh)/lsb);
magTime = NaN(1,numel(LM.Time));
magTime(fresh) = LM.Time(fresh);
TM = table(LM.Time.',LM.Acc(1,:).',LM.Acc(2,:).',LM.Acc(3,:).',LM.Gyro(1,:).', ...
    LM.Gyro(2,:).',LM.Gyro(3,:).',magCounts(1,:).',magCounts(2,:).',magCounts(3,:).', ...
    magTime.',LM.Label.','VariableNames',{'t','ax','ay','az','gx','gy','gz', ...
    'mag_x','mag_y','mag_z','mag_t','label'});
magCountsFile = fullfile(toolFolder,'mag-counts.csv');
writetable(TM,magCountsFile);
readMag = struct('Columns',struct('Mag',{{'mag_x','mag_y','mag_z'}}), ...
    'MagUnit','counts','MagRange',16,'MagAxisMap',B);
R1 = imuLogRead(magCountsFile,readMag);
readMagTime = readMag;
readMagTime.Columns.MagTime = 'mag_t';
R2 = imuLogRead(magCountsFile,readMagTime);
countError = max(abs(R1.Mag(:,fresh) - LM.Mag(:,fresh)),[],'all');
timeError = max(abs(R2.Mag(:,fresh) - LM.Mag(:,fresh)),[],'all');
readOk = countError <= 0.5*lsb*(1 + 1e-9) && timeError <= 0.5*lsb*(1 + 1e-9) && ...
    R1.Info.MagSamples == nnz(fresh) && R2.Info.MagSamples >= numel(LM.Time) - 5;
add('I7','Raw-count magnetometer (chip axes, every 5th row): max |error| [LSB] with empty cells / own time column; samples', ...
    [countError/lsb timeError/lsb R1.Info.MagSamples R2.Info.MagSamples], ...
    [0.5 0.5 nnz(fresh) numel(LM.Time)],'<= 0.5 LSB',readOk, ...
    'MagUnit counts, MagRange, MagAxisMap, Columns.Mag / MagTime');
countsConfig = magCsv;
countsConfig.Read = readMag;
calMagCounts = runImuCalibration(magCountsFile,countsConfig);
zCounts = max(abs(calMagCounts.Magnetometer.Bias - calMagCsv.Magnetometer.Bias)./ ...
    calMagCounts.Magnetometer.StdBias);
dRotation = rad2deg(norm(imuCalibrationDecompose(calMagCounts.Magnetometer.K\ ...
    calMagCsv.Magnetometer.K).MountingRotation));
add('I7a','T10 from the raw-count log (1/5 of the samples) vs full rate: offset |difference|/sigma; rotation difference [deg]', ...
    [zCounts dRotation],[0 0],sprintf('< %g, < 0.05',zLimit),zCounts < zLimit && dRotation < 0.05, ...
    'same calibration within its uncertainty');
% A separate T10 log (here the twenty-six positions at another heading, a
% different noise draw) with the accelerometer and gyro from the main log.
[sepLog,sepTruth] = imuCalibrationSimulateLog(S,pinkFilter,struct('Design','twentysix', ...
    'Sequence','forward','Heading',120,'Seed',91,'MagField',fieldNED, ...
    'Latitude',labLatitude,'Height',labHeight));
sepConfig = fullEarth;
sepConfig.Mag = struct('Log',sepLog,'FieldMagnitude',fieldMagnitude, ...
    'Inclination',rad2deg(inclination));
calSep = runImuCalibration(calSim.Files.SimulatedLog,sepConfig);
mSep = calSep.Magnetometer;
staticSep = sepTruth.StaticMask;
zSep = max(abs(mSep.K\(mean(sepTruth.MagBias(:,staticSep),2) - mSep.Bias)./mSep.StdBias));
rotSep = rad2deg(imuCalibrationDecompose(mSep.K\Ktrue).MisalignmentAngle);
add('I8','Separate T10 log: source; hard iron max |error|/sigma; residual rotation [deg]', ...
    [zSep rotSep],[0 0],sprintf('< %g, < %.2f',zLimit,limits(2)), ...
    strcmp(mSep.Source,'separate T10 log') && zSep < zLimit && rotSep < limits(2), ...
    sprintf('%d intervals',mSep.Positions));
% Hand-off: NavCalibrationSource = 'file' with the saved .mat.
Cfile = navCalibrationFromFile(navigationDirectory,calMagSim.Files.Calibration);
handOff = hasCalMag && isequal(Cfile.Mag.K,saved.calMag.K) && isequal(Cfile.Mag.Bias,saved.calMag.Bias(:));
add('I9','NavCalibrationSource ''file'' with the saved calibration: magnetometer K and offset loaded', ...
    double(handOff),1,'== 1',handOff,'navCalibrationSettings.m -> imuNavigationCalibration');

%% Report
results = {rows.Result};
failed = strcmp(results,'FAIL');
report = struct('Passed',~any(failed), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'PassCount',nnz(strcmp(results,'PASS')),'FailCount',nnz(failed), ...
    'InfoCount',nnz(strcmp(results,'INFO')),'Checks',rows);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    fid = fopen(fullfile(outputDirectory,'imu-calibration-checks.json'),'w');
    assert(fid>=0,'ImuCalibrationCheck:OutputFile','Cannot write the JSON report.');
    fwrite(fid,jsonencode(report,'PrettyPrint',true));
    fclose(fid);
end
fprintf('IMU calibration checks: %d PASS, %d FAIL, %d INFO\n', ...
    report.PassCount,report.FailCount,report.InfoCount);
failedIds = unique({rows(failed).Id},'stable');
assert(report.Passed,'ImuCalibrationCheck:Failed','IMU calibration checks failed: %s.', ...
    strjoin(failedIds,', '));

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

    function residualReport(name,Kest,bEst,covK,stdBias,X,Xcal,bTrue,bTrack,unit,toUnit)
        Ktrue_ = diag(1 + X.ScaleFactor)*X.OR;
        e = imuCalibrationDecompose(Kest\Ktrue_);
        u = imuCalibrationDecompose(Kest,covK);
        bResidual = Kest\(bTrue - bEst);
        placeholder = Xcal.Error;
        add('F2',sprintf('%s residual |SF| [%%] vs calibrated placeholder',name), ...
            100*max(abs(e.ScaleFactor)),100*max(abs(placeholder.ScaleFactor)),'info',[], ...
            sprintf('reported sigma %s %%',mat2str(100*u.Std.ScaleFactor.',2)));
        add('F3',sprintf('%s residual |non-orthogonality| [%%] vs placeholder',name), ...
            100*max(abs(e.NonOrthogonality)),100*max(abs(placeholder.NonOrthogonality)), ...
            'info',[],sprintf('reported sigma %s %%',mat2str(100*u.Std.NonOrthogonality.',2)));
        add('F4',sprintf('%s residual misalignment [deg] vs placeholder (fixture frame)',name), ...
            rad2deg(e.MisalignmentAngle),rad2deg(norm(placeholder.MountingRotation)),'info',[], ...
            sprintf('reported sigma %s deg',mat2str(rad2deg(u.Std.MountingRotation.'),2)));
        add('F5',sprintf('%s residual |bias| [%s] vs placeholder; drift over the run',name,unit), ...
            [max(abs(bResidual)) max(max(bTrack,[],2) - min(bTrack,[],2))]*toUnit, ...
            max(abs(placeholder.Bias))*toUnit,'info',[], ...
            sprintf('reported sigma %s %s',mat2str(stdBias.'*toUnit,2),unit));
    end
end

%% Local functions
function C = navCalibrationFromFile(navigationDirectory,file)
% navCalibrationSettings.m with NavCalibrationSource = 'file', in this workspace
% (rocketPlantMain.m puts aux_MEKF on the path; the caller restores the path).
addpath(fullfile(navigationDirectory,'functions','aux_MEKF'));
rocketNavigationDir = navigationDirectory; %#ok<NASGU> used by navCalibrationSettings.m
NavCalibrationSource = 'file'; %#ok<NASGU>
NavCalibrationFile = file; %#ok<NASGU>
evalc('run(fullfile(navigationDirectory,''settings'',''navCalibrationSettings.m''))');
C = eval('NavCalibration');
end

function cal = trueCalibration(S)
cal.Acc.Bias = S.Acc.Bias;
cal.Acc.K = diag(1 + S.Acc.ScaleFactor)*S.Acc.OR;
cal.Acc.K2 = S.Acc.NLScaleFactor.^2./(1 + S.Acc.ScaleFactor).^2;
cal.Gyro.Bias = S.Gyro.Bias;
cal.Gyro.K = diag(1 + S.Gyro.ScaleFactor)*S.Gyro.OR;
cal.Gyro.K2 = S.Gyro.NLScaleFactor.^2./(1 + S.Gyro.ScaleFactor).^2;
cal.Gyro.G = S.Gyro.GSensitivity;
end

function m = positionMeans(X,inputs,dwell,Ts,options,seed)
% Mean, std and count of constant-input dwells, one simulation per position.
P = size(inputs,2);
n = round(dwell/Ts);
m.Mean = zeros(3,P);
m.Std = zeros(3,P);
m.Count = n*ones(1,P);
for p = 1:P
    o = options;
    o.Seed = seed + p;
    if isfield(options,'SpecificForce')
        o.SpecificForce = options.SpecificForce(:,p).*ones(1,n);
    end
    y = imuCalibrationSimulate(X,inputs(:,p).*ones(1,n),o);
    m.Mean(:,p) = mean(y,2);
    m.Std(:,p) = std(y,0,2);
end
end

function [yMean,yStd,count,reference,fSegment] = rateTable(X,rates,dwell,Ts,g,design,latitude)
% Rate table with its spin axis vertical; fixture axis j up for gyro axis j.
% Reference = segment mean of the true inertial rate (table + Earth rate).
n = round(dwell/Ts);
t = (0:n-1)*Ts;
earthNED = imuEarthRate(latitude);
upIndex = [1 3 5];                       % +x, +y, +z up positions of 'six'
M = 3*(2*numel(rates) + 1);
yMean = zeros(3,M);
yStd = zeros(3,M);
reference = zeros(3,M);
fSegment = zeros(3,M);
count = n*ones(1,M);
k = 0;
for j = 1:3
    R0 = design.Rotation(:,:,upIndex(j));          % fixture -> NED
    axis = design.Up(:,upIndex(j));
    for rate = [0 rates -rates]
        k = k + 1;
        w = zeros(3,n);
        for i = 1:n
            % Fixture spins about its up axis (NED -D): fixture -> NED attitude.
            Rt = R0*expSO3(axis*rate*t(i));
            w(:,i) = axis*rate + Rt.'*earthNED;
        end
        f = g*axis.*ones(1,n);
        y = imuCalibrationSimulate(X,w,struct('Noise',{{'White'}},'Seed',900 + k, ...
            'SpecificForce',f));
        yMean(:,k) = mean(y,2);
        yStd(:,k) = std(y,0,2);
        reference(:,k) = mean(w,2);
        fSegment(:,k) = g*axis;
    end
end
end

function C = randomRotation(stream)
% Uniformly distributed rotation matrix (random unit quaternion).
q = randn(stream,4,1);
q = q/norm(q);
x = q(1); y = q(2); z = q(3); w = q(4);
C = [1-2*(y^2+z^2) 2*(x*y-z*w) 2*(x*z+y*w); ...
     2*(x*y+z*w) 1-2*(x^2+z^2) 2*(y*z-x*w); ...
     2*(x*z-y*w) 2*(y*z+x*w) 1-2*(x^2+y^2)];
end

function a = vectorAngle(u,v)
a = atan2(norm(cross(u,v)),dot(u,v));
end

function R = expSO3(r)
theta = norm(r);
Sx = [0 -r(3) r(2); r(3) 0 -r(1); -r(2) r(1) 0];
if theta < 1e-12
    R = eye(3) + Sx;
else
    R = eye(3) + sin(theta)/theta*Sx + (1 - cos(theta))/theta^2*(Sx*Sx);
end
end
