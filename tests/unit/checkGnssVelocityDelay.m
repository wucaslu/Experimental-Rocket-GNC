function report = checkGnssVelocityDelay(outputDirectory)
%CHECKGNSSVELOCITYDELAY Validate gnssVelocityDelayEstimate (procedure T12, NAV-20).
% Synthetic logs with a known receiver velocity delay: a pure delay, the
% first-order lag the Sensors GNSS receiver applies at its fix epochs
% (Sensor.GPS.VelocityOutput.LagTau), no delay, a delay outside the search
% range, and a one-axis ground test. No model is opened. Input: optional
% outputDirectory saves a JSON report. Output: report with one entry per check.
if nargin < 1, outputDirectory = ''; end
names = {'pureDelay3Axis','receiverFirstOrderLag','zeroDelay','delayOutsideRange', ...
    'alongTrackOneAxis'};
checks = {@checkPureDelay,@checkFirstOrderLag,@checkZeroDelay,@checkOutsideRange, ...
    @checkOneAxis};
results = repmat(struct('Name','','Passed',false,'Metrics',struct(),'Message',''), ...
    numel(checks),1);
for k = 1:numel(checks)
    results(k).Name = names{k};
    try
        results(k).Metrics = checks{k}();
        results(k).Passed = true;
        fprintf('PASS %s\n',names{k});
    catch exception
        results(k).Message = exception.message;
        fprintf('FAIL %s: %s\n',names{k},exception.message);
    end
end
report = struct('Passed',all([results.Passed]), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')),'Checks',results);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    file = fopen(fullfile(outputDirectory,'gnss-velocity-delay-checks.json'),'w');
    assert(file >= 0,'GnssDelayCheck:ReportFile','Cannot write the report.');
    fileCleanup = onCleanup(@() fclose(file)); %#ok<NASGU>
    fprintf(file,'%s\n',jsonencode(report,PrettyPrint=true));
end
assert(report.Passed,'GnssDelayCheck:Failed','GNSS velocity delay checks failed: %s.', ...
    strjoin({results(~[results.Passed]).Name},', '));
end

function m = checkPureDelay()
% 3-axis manoeuvres, 100 Hz IMU with noise and bias, 10 Hz GNSS delayed 80 ms.
[tImu,acc,vel,tTrue] = trajectory(3,1);
bias = [0.05 -0.03 0.02];
stream = RandStream('mt19937ar','Seed',12);
accMeasured = acc + bias + 0.02*randn(stream,size(acc));
tGnss = (2:0.1:118).';
delay = 0.080;
vGnss = interp1(tTrue,vel,tGnss - delay) + 0.05*randn(stream,numel(tGnss),3);
r = gnssVelocityDelayEstimate(tImu,accMeasured,tGnss,vGnss);
err = r.Delay - delay;
assert(abs(err) < 0.005,'delay error %.4f s',err);
assert(abs(err) < 4*r.DelaySigma,'delay error %.4f s against sigma %.4f s',err,r.DelaySigma);
% The fitted bias is the measured-minus-true acceleration offset.
assert(max(abs(r.Bias + bias)) < 0.01,'bias %s',mat2str(r.Bias,3));
assert(~r.AtRangeEdge,'minimum at the range edge');
m = struct('Delay',r.Delay,'DelaySigma',r.DelaySigma,'Bias',r.Bias,'ResidualRms',r.ResidualRms);
end

function m = checkFirstOrderLag()
% The receiver's lag law: at each 10 Hz epoch lag += a*(truth - lag),
% a = 1 - exp(-Ts/tau). Its ramp delay is Ts*(1-a)/a (58 ms for tau = 0.1 s);
% the estimate and the equivalent tau must come back from it. A lag's delay
% falls with frequency, so this case uses slow manoeuvres (0.03-0.15 Hz), as
% in the rocket's coast; faster ones give a shorter delay (44 ms at 1-1.5 Hz).
[tImu,acc,vel,tTrue] = trajectory(3,2,[0.03 0.06 0.1 0.15]);
Ts = 0.1; tau = 0.1; a = 1 - exp(-Ts/tau);
tGnss = (2:Ts:118).';
truth = interp1(tTrue,vel,tGnss);
lagged = zeros(size(truth)); lagged(1,:) = truth(1,:);
for k = 2:numel(tGnss)
    lagged(k,:) = lagged(k-1,:) + a*(truth(k,:) - lagged(k-1,:));
end
expected = Ts*(1 - a)/a;
r = gnssVelocityDelayEstimate(tImu,acc,tGnss,lagged);
assert(abs(r.Delay - expected) < 0.010,'delay %.4f s, ramp value %.4f s',r.Delay,expected);
assert(abs(r.EquivalentLagTau - tau) < 0.02,'equivalent tau %.4f s',r.EquivalentLagTau);
m = struct('Delay',r.Delay,'RampDelay',expected,'EquivalentLagTau',r.EquivalentLagTau);
end

function m = checkZeroDelay()
[tImu,acc,vel,tTrue] = trajectory(3,3);
tGnss = (2:0.1:118).';
r = gnssVelocityDelayEstimate(tImu,acc,tGnss,interp1(tTrue,vel,tGnss), ...
    struct('DelayRange',[-0.05 0.3]));
assert(abs(r.Delay) < 0.002,'delay %.4f s',r.Delay);
assert(r.EquivalentLagTau == 0 || r.Delay > 0,'equivalent tau for no delay');
m = struct('Delay',r.Delay);
end

function m = checkOutsideRange()
[tImu,acc,vel,tTrue] = trajectory(3,4);
tGnss = (2:0.1:118).';
r = gnssVelocityDelayEstimate(tImu,acc,tGnss,interp1(tTrue,vel,tGnss - 0.35));
assert(r.AtRangeEdge,'a 0.35 s delay must end on the 0.3 s range edge');
m = struct('Delay',r.Delay,'AtRangeEdge',r.AtRangeEdge);
end

function m = checkOneAxis()
% Straight-line ground test: along-track acceleration and speed only.
[tImu,acc,vel,tTrue] = trajectory(1,5);
stream = RandStream('mt19937ar','Seed',5);
tGnss = (2:0.1:118).';
vGnss = interp1(tTrue,vel,tGnss - 0.04) + 0.05*randn(stream,numel(tGnss),1);
r = gnssVelocityDelayEstimate(tImu,acc + 0.03 + 0.02*randn(stream,size(acc)),tGnss,vGnss);
assert(abs(r.Delay - 0.04) < 0.006,'delay %.4f s',r.Delay);
m = struct('Delay',r.Delay,'DelaySigma',r.DelaySigma);
end

function [tImu,acc,vel,tTrue] = trajectory(nAxes,seed,frequencies)
% Smooth manoeuvres (default 0.1-1.5 Hz, about 3 m/s^2) on a 1 kHz truth grid.
if nargin < 3, frequencies = [0.1 0.25 0.6 1.0 1.5]; end
stream = RandStream('mt19937ar','Seed',seed);
tTrue = (0:0.001:120).';
acc = zeros(numel(tTrue),nAxes);
for axis = 1:nAxes
    for f = frequencies
        acc(:,axis) = acc(:,axis) + (3/sqrt(numel(frequencies)))*sin(2*pi*f*tTrue + 2*pi*rand(stream));
    end
end
vel = cumtrapz(tTrue,acc);
tImu = (0:0.01:120).';
acc = interp1(tTrue,acc,tImu);
end
