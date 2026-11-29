function report = checkBaroScaleEstimator(outputDirectory)
%CHECKBAROSCALEESTIMATOR Validate augmented MEKF pressure-scale helpers.
% Input: optional outputDirectory saves a JSON check report.
% Output: report with independent derivative, gain, covariance and legacy API
% checks. No model is opened, no settings are changed, and no sensors are
% edited. The caller's MATLAB path is restored on exit.
if nargin < 1, outputDirectory = ''; end
navigationDirectory = fileparts(fileparts(mfilename('fullpath')));
previousPath = path;
pathCleanup = onCleanup(@() path(previousPath)); %#ok<NASGU>
addpath(fullfile(navigationDirectory,'functions'));
addpath(fullfile(navigationDirectory,'functions','aux_math'));
addpath(fullfile(navigationDirectory,'functions','aux_MEKF'));
names = {'pressureJacobians','knownHeightScaleDirection', ...
    'boundedGainJosephCovariance','legacy15StateAPI', ...
    'frozenIMUBiasesWithScaleLearning','frozenScaleWithCrossCovariance', ...
    'noRetainedState'};
checks = {@checkJacobians,@checkScaleDirection,@checkBoundedJoseph, ...
    @checkLegacy,@checkFrozenIMU,@checkFrozenScale, ...
    @() checkNoRetainedState(navigationDirectory)};
results = repmat(struct('Name','','Passed',false,'ElapsedSeconds',0, ...
    'Metrics',struct(),'Message',''),numel(checks),1);
for k = 1:numel(checks)
    results(k).Name = names{k};
    started = tic;
    try
        results(k).Metrics = checks{k}();
        results(k).Passed = true;
        fprintf('PASS %s\n',names{k});
    catch exception
        results(k).Message = exception.message;
        fprintf('FAIL %s: %s\n',names{k},exception.message);
    end
    results(k).ElapsedSeconds = toc(started);
end
report = struct('Passed',all([results.Passed]), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')),'Checks',results);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    filename = fullfile(outputDirectory,'baro-scale-estimator-checks.json');
    file = fopen(filename,'w');
    assert(file >= 0,'BaroScaleCheck:ReportFile','Cannot write %s.',filename);
    fileCleanup = onCleanup(@() fclose(file)); %#ok<NASGU>
    fprintf(file,'%s\n',jsonencode(report,PrettyPrint=true));
end
assert(report.Passed,'BaroScaleCheck:Failed','Pressure-scale checks failed: %s.', ...
    strjoin({results(~[results.Passed]).Name},', '));
end

function metrics = checkJacobians()
h0 = 901;
pPad = 91110;
maximumDownError = 0;
maximumScaleError = 0;
for Down = [0,-100,-1000,-3000]
    for scale = [0.85,1,1.15]
        [prediction,dDown,dScale,logRatio] = baroScalePressure(Down,h0,pPad,scale);
        deltaDown = 0.01;
        upper = baroScalePressure(Down+deltaDown,h0,pPad,scale);
        lower = baroScalePressure(Down-deltaDown,h0,pPad,scale);
        numericalDown = (upper-lower)/(2*deltaDown);
        deltaScale = 1e-6;
        upper = baroScalePressure(Down,h0,pPad,scale+deltaScale);
        lower = baroScalePressure(Down,h0,pPad,scale-deltaScale);
        numericalScale = (upper-lower)/(2*deltaScale);
        downError = abs(numericalDown-dDown)/max(1,abs(dDown));
        scaleError = abs(numericalScale-dScale)/max(1,abs(dScale));
        maximumDownError = max(maximumDownError,downError);
        maximumScaleError = max(maximumScaleError,scaleError);
        assert(downError < 1e-7 && scaleError < 1e-7, ...
            'BaroScaleCheck:Jacobian','Pressure finite differences disagree.');
        assert(prediction > 0 && dDown > 0,'BaroScaleCheck:PressureSign', ...
            'Pressure or its Down derivative has an invalid sign.');
        if Down == 0
            assert(prediction == pPad && dScale == 0 && logRatio == 0, ...
                'BaroScaleCheck:Pad','Pad pressure must be independent of scale.');
        else
            assert(dScale < 0 && logRatio < 0,'BaroScaleCheck:ScaleSign', ...
                'Ascending pressure must decrease with increasing scale.');
        end
    end
end
[standard,~] = ISA_model(-1500,h0);
[origin,~] = ISA_model(0,h0);
assert(abs(baroScalePressure(-1500,h0,pPad,1)-pPad*standard/origin) < 1e-9, ...
    'BaroScaleCheck:StandardProfile','Unit scale must recover the ISA pressure ratio.');
metrics = struct('MaximumRelativeDownDerivativeError',maximumDownError, ...
    'MaximumRelativeScaleDerivativeError',maximumScaleError, ...
    'PadScaleSensitivity',0);
end

function metrics = checkScaleDirection()
[q,v,p,bg,ba] = nominalState();
P = diag([ones(1,15)*1e-12,0.01]);
[predicted,dDown,dScale] = baroScalePressure(-1500,901,91110,1);
H = zeros(1,16);
H(9) = dDown;
H(16) = dScale;
residual = 150;
expectedStep = (P(16,16)*dScale)/(H*P*H'+100)*residual;
[~,~,~,~,~,updated,step] = updateScalar(predicted+residual,predicted,H,100, ...
    q,v,p,bg,ba,P,false,true,[-0.5;0.5]);
assert(step < 0 && abs(step-expectedStep) < 1e-12, ...
    'BaroScaleCheck:GainDirection','Higher pressure at known height must reduce scale.');
[pad,dDown,dScale] = baroScalePressure(0,901,91110,1);
H(9) = dDown;
H(16) = dScale;
[~,~,~,~,~,~,padStep] = updateScalar(pad+residual,pad,H,100, ...
    q,v,p,bg,ba,P,false,true,[-0.5;0.5]);
assert(padStep == 0,'BaroScaleCheck:PadObservability', ...
    'Pressure at launch must not identify the atmospheric slope.');
assertCovariance(updated);
metrics = struct('PositivePressureResidualPa',residual, ...
    'EstimatedScaleCorrection',step,'PadScaleCorrection',padStep);
end

function metrics = checkBoundedJoseph()
matrix = reshape(sin(1:256),16,16);
P = matrix*matrix'+eye(16);
H = reshape(cos(1:48),3,16);
R = 0.4*eye(3);
originalGain = (P*H')/(H*P*H'+R);
residual = 100*originalGain(16,:)';
assert(originalGain(16,:)*residual > 0.002,'BaroScaleCheck:Fixture', ...
    'The test correction must exceed its positive bound.');
limitedGain = mekfLimitScaleGain(originalGain,residual,true,[-0.003;0.002]);
negativeGain = mekfLimitScaleGain(originalGain,-residual,true,[-0.003;0.002]);
assert(abs(limitedGain(16,:)*residual-0.002) < 1e-12 && ...
    abs(negativeGain(16,:)*(-residual)+0.003) < 1e-12, ...
    'BaroScaleCheck:CorrectionBounds','Scale correction did not obey both bounds.');
assert(isequal(limitedGain(1:15,:),originalGain(1:15,:)), ...
    'BaroScaleCheck:IndependentGain','Scale bounds changed other gain rows.');
identity = eye(16);
expected = (identity-limitedGain*H)*P*(identity-limitedGain*H)' + ...
    limitedGain*R*limitedGain';
[q,v,p,bg,ba] = nominalState();
[qOut,~,~,~,~,actual,step] = updateVector3(residual,zeros(3,1),H,0.4, ...
    q,v,p,bg,ba,P,true,true,inf,inf,true,[-0.003;0.002]);
% Undo the independently evaluated attitude reset before comparing Joseph.
dx = limitedGain*residual;
reset = eye(16);
reset(1:3,1:3) = eye(3)-0.5*skew3(dx(1:3));
expected = reset*expected*reset';
expected = (expected+expected')/2;
assert(norm(actual-expected,'fro') < 1e-10*max(1,norm(expected,'fro')) && ...
    abs(step-0.002) < 1e-12 && abs(norm(qOut)-1) < 1e-12, ...
    'BaroScaleCheck:Joseph','State/reset covariance did not use the bounded gain.');
minimumEigenvalue = assertCovariance(actual);
metrics = struct('PositiveBound',0.002,'NegativeBound',-0.003, ...
    'MinimumPosteriorEigenvalue',minimumEigenvalue);
end

function metrics = checkLegacy()
[q,v,p,bg,ba] = nominalState();
P = diag(1:15);
measurementVariance = 2;
maximumError = 0;
for dimension = [1,3,6]
    if dimension == 1
        indices = 9;
        residual = 4;
        H = zeros(1,15); H(indices) = 1;
        [qa,va,pa,bga,baa,Pa,step] = updateScalar(residual,0,H, ...
            measurementVariance,q,v,p,bg,ba,P,false);
    elseif dimension == 3
        indices = 7:9;
        residual = [2;-3;4];
        H = zeros(3,15); H(:,indices) = eye(3);
        [qa,va,pa,bga,baa,Pa,step] = updateVector3(residual,zeros(3,1),H, ...
            measurementVariance,q,v,p,bg,ba,P,false);
    else
        indices = 4:9;
        residual = [1;-2;3;2;-3;4];
        H = zeros(6,15); H(:,indices) = eye(6);
        [qa,va,pa,bga,baa,Pa,step] = updateVector6(residual,zeros(6,1),H, ...
            measurementVariance*eye(6),q,v,p,bg,ba,P,false);
    end
    expectedCorrection = zeros(15,1);
    expectedCorrection(indices) = (indices(:)./(indices(:)+measurementVariance)).*residual;
    expectedDiagonal = (1:15)';
    expectedDiagonal(indices) = indices(:)*measurementVariance./ ...
        (indices(:)+measurementVariance);
    error = norm([va-v;pa-p]-expectedCorrection(4:9)) + ...
        norm(Pa-diag(expectedDiagonal),'fro');
    maximumError = max(maximumError,error);
    assert(error < 1e-12 && isequal(size(Pa),[15,15]) && step == 0 && ...
        isequal(qa,q) && isequal(bga,bg) && isequal(baa,ba), ...
        'BaroScaleCheck:Legacy','A legacy 15-state update changed behavior.');
end
metrics = struct('MeasurementDimensions',[1,3,6], ...
    'MaximumClosedFormError',maximumError);
end

function metrics = checkFrozenIMU()
[q,v,p,bg,ba] = nominalState();
P = correlatedCovariance();
minimumEigenvalue = inf;
corrections = zeros(3,1);
for test = 1:3
    [H,residual] = positionMeasurement(test);
    if test == 1
        [~,~,~,bgOut,baOut,updated,step] = updateScalar(residual,0,H,1, ...
            q,v,p,bg,ba,P,false,true,[-0.03;0.03]);
    elseif test == 2
        [~,~,~,bgOut,baOut,updated,step] = updateVector3(residual,zeros(3,1),H,1, ...
            q,v,p,bg,ba,P,false,false,inf,inf,true,[-0.03;0.03]);
    else
        [~,~,~,bgOut,baOut,updated,step] = updateVector6(residual,zeros(6,1),H,eye(6), ...
            q,v,p,bg,ba,P,false,true,[-0.03;0.03]);
    end
    assert(isequal(bgOut,bg) && isequal(baOut,ba) && ...
        abs(step-0.03) < 1e-12 && isequal(size(updated),[16,16]), ...
        'BaroScaleCheck:FrozenBias','Flight bias freeze suppressed scale learning or changed IMU biases.');
    corrections(test) = step;
    minimumEigenvalue = min(minimumEigenvalue,assertCovariance(updated));
end
metrics = struct('ScaleCorrections',corrections, ...
    'GyroBiasChange',0,'AccelerometerBiasChange',0, ...
    'MinimumPosteriorEigenvalue',minimumEigenvalue);
end

function metrics = checkFrozenScale()
[q,v,p,bg,ba] = nominalState();
P = correlatedCovariance();
minimumEigenvalue = inf;
for test = 1:3
    [H,residual] = positionMeasurement(test);
    assert(norm(P(16,:)*H') > 0,'BaroScaleCheck:Fixture', ...
        'The parameter-freeze test requires nonzero measurement cross-covariance.');
    if test == 1
        [~,~,~,~,~,updated,step] = updateScalar(residual,0,H,1, ...
            q,v,p,bg,ba,P,false);
    elseif test == 2
        [~,~,~,~,~,updated,step] = updateVector3(residual,zeros(3,1),H,1, ...
            q,v,p,bg,ba,P,false,false,inf,inf,false,[-0.03;0.03]);
    else
        [~,~,~,~,~,updated,step] = updateVector6(residual,zeros(6,1),H,eye(6), ...
            q,v,p,bg,ba,P,false);
    end
    assert(step == 0 && abs(updated(16,16)-P(16,16)) < 1e-12, ...
        'BaroScaleCheck:FrozenScale','A frozen parameter was corrected or lost uncertainty.');
    minimumEigenvalue = min(minimumEigenvalue,assertCovariance(updated));
end
metrics = struct('ScaleCorrection',0, ...
    'MinimumPosteriorEigenvalue',minimumEigenvalue);
end

function metrics = checkNoRetainedState(navigationDirectory)
helpers = {'injectError.m','updateScalar.m','updateVector3.m', ...
    'updateVector6.m','mekfLimitScaleGain.m','baroScalePressure.m'};
for k = 1:numel(helpers)
    source = fileread(fullfile(navigationDirectory,'functions','aux_MEKF',helpers{k}));
    assert(isempty(regexp(source,'(?m)^\s*persistent(?:\s|$)','once')), ...
        'BaroScaleCheck:RetainedState','Helper %s contains retained state.',helpers{k});
end
metrics = struct('CheckedFiles',{helpers},'RetainedStateDeclarations',0);
end

function [q,v,p,bg,ba] = nominalState()
q = [1;0;0;0];
v = [1;2;3];
p = [4;5;6];
bg = [0.01;-0.02;0.03];
ba = [-0.1;0.2;-0.3];
end

function P = correlatedCovariance()
P = eye(16);
P(9,9) = 4;
P(16,16) = 0.04;
P(9,16) = 0.2; P(16,9) = 0.2;
% Both frozen bias groups have nonzero measurement sensitivity before masking.
P(9,10:15) = 0.03;
P(10:15,9) = 0.03;
end

function [H,residual] = positionMeasurement(test)
if test == 1
    H = zeros(1,16); H(9) = 1;
    residual = 5;
elseif test == 2
    H = zeros(3,16); H(:,7:9) = eye(3);
    residual = [0;0;5];
else
    H = zeros(6,16); H(:,4:9) = eye(6);
    residual = [0;0;0;0;0;5];
end
end

function minimumEigenvalue = assertCovariance(P)
assert(all(isfinite(P(:))) && norm(P-P','fro') < 1e-10*max(1,norm(P,'fro')), ...
    'BaroScaleCheck:CovarianceSymmetry','Posterior covariance is not finite and symmetric.');
minimumEigenvalue = min(eig((P+P')/2));
assert(minimumEigenvalue >= -1e-10*max(1,norm(P,2)), ...
    'BaroScaleCheck:CovariancePSD','Posterior covariance is not positive semidefinite.');
end
