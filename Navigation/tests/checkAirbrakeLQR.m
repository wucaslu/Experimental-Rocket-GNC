function report = checkAirbrakeLQR(outputDirectory)
%CHECKAIRBRAKELQR Check coast guidance against an independent ODE oracle.
% INPUT: optional outputDirectory [char/string] for the JSON check report.
% OUTPUT: report containing independent physical forecasts, command behavior,
% bounds/rate checks and invalid-input/settings results. Throws if any fail.
% This check opens no model and changes no production setting. Its monotone
% absolute-Cd fixture has Cd = 0.35 + 0.7*deployment, independent of speed.
% The oracle uses ode45, analytic troposphere density and exact bounded slew;
% it does not call the controller's atmosphere, Cd or prediction helpers.
if nargin<1, outputDirectory=''; end
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath)); %#ok<NASGU>
addpath(fullfile(navigationDirectory,'functions','aux_Rocket'));
addpath(fullfile(navigationDirectory,'settings'));
names={'independentCoastForecast','targetResponseAndNeutralCommand', ...
    'boundsAndSlewAtDeploymentEdges','invalidFeedbackHolds', ...
    'nonascendingRetracts','numericalSettingsGuards','closedLoopTargetResponse'};
checks={@checkForecast,@checkTargets,@checkBounds,@checkInvalid, ...
    @checkNonascending,@checkSettings,@checkClosedLoop};
results=repmat(struct('Name','','Passed',false,'ElapsedSeconds',0, ...
    'Metrics',struct(),'Message',''),numel(checks),1);
for k=1:numel(checks)
    results(k).Name=names{k};
    started=tic;
    try
        results(k).Metrics=checks{k}();
        results(k).Passed=true;
        fprintf('PASS %s\n',names{k});
    catch exception
        results(k).Message=exception.message;
        fprintf('FAIL %s: %s\n',names{k},exception.message);
    end
    results(k).ElapsedSeconds=toc(started);
end
report=struct('Passed',all([results.Passed]), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')),'Checks',results);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    filename=fullfile(outputDirectory,'airbrake-lqr-checks.json');
    file=fopen(filename,'w');
    assert(file>=0,'AirbrakeLQRCheck:ReportFile','Cannot write %s.',filename);
    fileCleanup=onCleanup(@() fclose(file)); %#ok<NASGU>
    fprintf(file,'%s\n',jsonencode(report,PrettyPrint=true));
end
assert(report.Passed,'AirbrakeLQRCheck:Failed','Airbrake LQR checks failed: %s.', ...
    strjoin({results(~[results.Passed]).Name},', '));
end

function [lookup,onboard,settings]=fixture()
lookup=struct('VelocityBreakpoints',[0;100;250;400], ...
    'ControlBreakpoints',0:0.1:1, ...
    'Table',repmat(0.35+0.7*(0:0.1:1),4,1));
onboard=struct('LaunchAltitudeMSL',1400,'DryMass',16.241, ...
    'ReferenceArea',pi*0.0635^2);
settings=airbrakeLQRSettings();
end

function metrics=checkForecast()
[lookup,onboard,settings]=fixture();
initial=[1700;170;0.35];
[~,diagnostics]=rocketAirbrakeLQR(initial(1),initial(2),initial(3), ...
    2600,lookup,onboard,settings);
rates=[settings.MaxDeploymentRate,-settings.MaxDeploymentRate,0];
expected=zeros(3,1);
for k=1:3
    expected(k)=oraclePeak(initial,rates(k),onboard);
end
actual=diagnostics(3:5);
error=max(abs(actual-expected));
assert(diagnostics(1)==1 && error<0.25, ...
    'AirbrakeLQRCheck:Forecast','Peak forecasts differ from independent ode45 by %.6g m.',error);
assert(actual(1)<actual(3) && actual(3)<actual(2), ...
    'AirbrakeLQRCheck:Reachability','Monotone Cd does not give ordered reachable peaks.');
retracted=oraclePeak([initial(1:2);0],0,onboard);
assert(abs(diagnostics(18)-retracted)<0.25, ...
    'AirbrakeLQRCheck:RetractedForecast','Instantaneous-retracted forecast disagrees with oracle.');
metrics=struct('InitialState',initial,'ControllerPeaksM',actual, ...
    'IndependentPeaksM',expected,'MaximumPredictionErrorM',error, ...
    'InstantaneousRetractedOracleM',retracted);
end

function metrics=checkTargets()
[lookup,onboard,settings]=fixture();
initial=[1700;170;0.35];
[~,baseline]=rocketAirbrakeLQR(initial(1),initial(2),initial(3), ...
    2600,lookup,onboard,settings);
held=baseline(5);
[neutral,neutralLog,neutralGain]=rocketAirbrakeLQR(initial(1),initial(2), ...
    initial(3),held,lookup,onboard,settings);
[lower,lowerLog]=rocketAirbrakeLQR(initial(1),initial(2),initial(3), ...
    held-2,lookup,onboard,settings);
[upper,upperLog]=rocketAirbrakeLQR(initial(1),initial(2),initial(3), ...
    held+2,lookup,onboard,settings);
assert(neutralLog(2)==1 && abs(neutral-initial(3))<1e-10 && ...
    abs(neutralGain(4))<1e-10, 'AirbrakeLQRCheck:Neutral', ...
    'Held-peak target should produce zero affine rate and hold position.');
assert(lowerLog(2)==1 && upperLog(2)==1 && lower>initial(3) && ...
    upper<initial(3), 'AirbrakeLQRCheck:TargetDirection', ...
    'Lowering the reachable target must deploy; raising it must retract.');
[tooLow,lowLog]=rocketAirbrakeLQR(initial(1),initial(2),initial(3), ...
    baseline(3)-50,lookup,onboard,settings);
[tooHigh,highLog]=rocketAirbrakeLQR(initial(1),initial(2),initial(3), ...
    baseline(4)+50,lookup,onboard,settings);
step=settings.MaxDeploymentRate*settings.ControllerPeriod;
assert(lowLog(2)==3 && highLog(2)==2 && abs(tooLow-initial(3)-step)<1e-12 && ...
    abs(tooHigh-initial(3)+step)<1e-12, 'AirbrakeLQRCheck:Unreachable', ...
    'Unreachable targets must choose bounded maximum opening/retraction.');
metrics=struct('HeldPeakM',held,'LowerTargetCommand',lower, ...
    'HeldTargetCommand',neutral,'UpperTargetCommand',upper, ...
    'BelowReachableCommand',tooLow,'AboveReachableCommand',tooHigh);
end

function metrics=checkBounds()
[lookup,onboard,settings]=fixture();
levels=[0,0.005,0.5,0.995,1];
targets=[1,2600,10000];
maximumChange=0;
for j=1:numel(levels)
    for k=1:numel(targets)
        [command,diagnostics,gain]=rocketAirbrakeLQR(1700,170,levels(j), ...
            targets(k),lookup,onboard,settings);
        change=abs(command-levels(j));
        maximumChange=max(maximumChange,change);
        assert(command>=0 && command<=1 && ...
            change<=settings.MaxDeploymentRate*settings.ControllerPeriod+1e-12 && ...
            all(isfinite([command;diagnostics;gain])) && diagnostics(1)==1, ...
            'AirbrakeLQRCheck:Bounds','Invalid command/gain or excessive slew at level %g.',levels(j));
    end
end
metrics=struct('PreviousLevels',levels,'TargetsM',targets, ...
    'MaximumCommandChange',maximumChange, ...
    'AllowedChange',settings.MaxDeploymentRate*settings.ControllerPeriod);
end

function metrics=checkInvalid()
[lookup,onboard,settings]=fixture();
cases=[NaN 170 .35 2600;1700 Inf .35 2600;1700 170 .35 NaN; ...
    -1 170 .35 2600;1700 170 .35 0;1700 170 NaN 2600; ...
    1700 170 -.1 2600;1700 170 1.1 2600];
expected=[.35;.35;.35;.35;.35;0;0;0];
for k=1:size(cases,1)
    [command,diagnostics,gain]=rocketAirbrakeLQR(cases(k,1),cases(k,2), ...
        cases(k,3),cases(k,4),lookup,onboard,settings);
    assert(command==expected(k) && diagnostics(1)==0 && diagnostics(2)==-1 && ...
        all(isfinite([command;diagnostics;gain])), 'AirbrakeLQRCheck:InvalidFeedback', ...
        'Invalid feedback case %d does not hold a finite previous command.',k);
end
short=settings;short.MaxSteps=1;
[command,diagnostics]=rocketAirbrakeLQR(1700,170,.35,2600,lookup,onboard,short);
assert(command==.35 && diagnostics(1)==0 && diagnostics(2)==-2, ...
    'AirbrakeLQRCheck:UnfinishedForecast','Incomplete prediction must hold rather than invent a peak.');
metrics=struct('InvalidCasesChecked',size(cases,1), ...
    'UnfinishedHorizonHolds',true);
end

function metrics=checkNonascending()
[lookup,onboard,settings]=fixture();
levels=[0,.005,.35,1];
velocities=[0,-5,-100];
for j=1:numel(levels)
    for k=1:numel(velocities)
        [command,diagnostics]=rocketAirbrakeLQR(1700,velocities(k),levels(j), ...
            2600,lookup,onboard,settings);
        expected=max(0,levels(j)-settings.MaxDeploymentRate*settings.ControllerPeriod);
        assert(abs(command-expected)<1e-12 && diagnostics(1)==1 && ...
            diagnostics(2)==0 && diagnostics(12)==0, ...
            'AirbrakeLQRCheck:Nonascending','Nonascending feedback must retract without a coast rollout.');
    end
end
metrics=struct('CasesChecked',numel(levels)*numel(velocities), ...
    'RolloutSkipped',true,'RateLimitedRetraction',true);
end

function metrics=checkSettings()
[lookup,onboard,settings]=fixture();
fields={'ControllerPeriod','PredictionStep','MaxSteps','MaxSteps', ...
    'MaxDeploymentRate','StateJacobianStep','RateJacobianStep','RunningWeight', ...
    'ReachabilityTolerance','MaxDeploymentRate','ControllerPeriod'};
values={0,0,601,1.5,NaN,[1;0;.02],0,-1,-1,[.1;.2],1i};
for k=1:numel(fields)
    invalid=settings;invalid.(fields{k})=values{k};
    requireError(@() rocketAirbrakeLQR(1700,170,.35,2600, ...
        lookup,onboard,invalid),'AirbrakeLQR:InvalidSettings');
end
invalidOnboard=onboard;invalidOnboard.DryMass=0;
requireError(@() rocketAirbrakeLQR(1700,170,.35,2600, ...
    lookup,invalidOnboard,settings),'AirbrakeLQR:InvalidOnboardModel');
metrics=struct('InvalidSettingsChecked',numel(fields),'InvalidMassChecked',true);
end

function metrics=checkClosedLoop()
[lookup,onboard,settings]=fixture();
initial=[1700;170;0.35];
minimum=oraclePeak(initial,settings.MaxDeploymentRate,onboard);
maximum=oraclePeak(initial,-settings.MaxDeploymentRate,onboard);
target=0.5*(minimum+maximum);
retracted=oraclePeak([initial(1:2);0],0,onboard);
state=initial(1:2);level=initial(3);reached=false;maxChange=0;
options=odeset('RelTol',1e-10,'AbsTol',[1e-8;1e-9], ...
    'MaxStep',0.01,'Events',@apogeeEvent);
for k=1:600
    [command,diagnostics]=rocketAirbrakeLQR(state(1),state(2),level, ...
        target,lookup,onboard,settings);
    assert(diagnostics(1)==1 && command>=0 && command<=1, ...
        'AirbrakeLQRCheck:ClosedLoopValid','Closed-loop fixture produced an invalid command.');
    maxChange=max(maxChange,abs(command-level));
    [~,states,eventTimes]=ode45(@(t,x) oracleDynamics(t,x,command,0,onboard), ...
        [0 settings.ControllerPeriod],state,options);
    state=states(end,:).';level=command;
    if ~isempty(eventTimes),reached=true;break;end
end
error=state(1)-target;
tolerance=max(10,0.05*(maximum-minimum));
assert(reached && abs(error)<tolerance && ...
    abs(error)<abs(retracted-target) && ...
    maxChange<=settings.MaxDeploymentRate*settings.ControllerPeriod+1e-12, ...
    'AirbrakeLQRCheck:ClosedLoopTarget', ...
    'Independent coast closed loop missed target by %.6g m (tolerance %.6g m).',error,tolerance);
metrics=struct('TargetAglM',target,'AchievedAglM',state(1), ...
    'TargetErrorM',error,'ToleranceM',tolerance, ...
    'ReachableRangeM',[minimum;maximum],'RetractedPeakM',retracted, ...
    'Updates',k,'MaximumCommandChange',maxChange, ...
    'PlantOracle','ode45; commanded deployment held over each update');
end

function peak=oraclePeak(initial,rate,onboard)
options=odeset('RelTol',1e-11,'AbsTol',[1e-9;1e-10], ...
    'MaxStep',0.01,'Events',@apogeeEvent);
[~,states,eventTimes]=ode45(@(t,x) oracleDynamics(t,x,initial(3),rate,onboard), ...
    [0 60],initial(1:2),options);
assert(~isempty(eventTimes),'AirbrakeLQRCheck:OracleHorizon','Oracle did not reach apogee.');
peak=states(end,1);
end

function derivative=oracleDynamics(t,x,initialLevel,rate,onboard)
% Independent closed-form lower-atmosphere density; fixture stays below 11 km.
altitude=onboard.LaunchAltitudeMSL+x(1);
geopotential=6356766*altitude/(6356766+altitude);
temperature=288.15-0.0065*geopotential;
density=101325/(287.05287*288.15)* ...
    (temperature/288.15)^(9.80665/(287.05287*0.0065)-1);
level=min(1,max(0,initialLevel+rate*t));
cd=0.35+0.7*level;
gravity=9.80665*(6371000/(6371000+altitude))^2;
derivative=[x(2);-gravity-0.5*density*onboard.ReferenceArea/onboard.DryMass*cd*x(2)*abs(x(2))];
end

function [value,terminal,direction]=apogeeEvent(~,state)
value=state(2);terminal=1;direction=-1;
end

function requireError(callback,identifier)
received='';
try
    callback();
catch exception
    received=exception.identifier;
end
assert(strcmp(received,identifier),'AirbrakeLQRCheck:ExpectedError', ...
    'Expected %s, received %s.',identifier,received);
end
