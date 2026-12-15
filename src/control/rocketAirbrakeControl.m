function [level,lookupEnabled,nextState,info] = rocketAirbrakeControl( ...
    positionNEU,velocityNEU,qNB,accMeasuredBody,accBiasBody, ...
    globalEnable,targetAGL,state,CdLookup,Airbrake)
%ROCKETAIRBRAKECONTROL Explicit-state Navigation/IMU airbrake reference.
% Inputs: positionNEU [3x1] m = estimated local North/East and absolute MSL
% Up; velocityNEU [3x1] m/s = estimated ground North/East/Up; qNB [4x1] is
% scalar-last active Hamilton body-to-NED attitude. accMeasuredBody and
% accBiasBody [3x1] m/s^2 are measured specific force and estimated bias.
% globalEnable is the overall scalar switch; targetAGL [m] is the positive
% apogee target used by modes 0, 3 and 4.
% ControlLawMode=1 implements the RocketPy documentation's intended velocity
% law using the previous CONTROLLER sample's upward velocity. Deployment is
% continuous and held between 10 Hz updates, with no second actuator slew,
% speed gate or descent-stop latch. Its scheduled 1500 m altitude decision
% and velocity gains do not explicitly regulate targetAGL. Mode 2 retains the
% earlier constrained implementation: 200 m/s gate, descent stop, quantized
% commands and separate physical actuator slew. Mode 3 is the finite-horizon
% LQR and mode 4 is constrained MPC. Both use Navigation feedback, the
% inferred-burnout / 200 m/s upward gate, the 5 m/s downward stop, continuous
% commands and a separate physical actuator. They hold their last command
% below 1 m/s upward speed until the descent-stop gate closes. The published
% Python example's time-prefixed history indexing differs from this intent.
% CdLookup and Airbrake contain only independent onboard calibration/settings.
% Explicit state for modes 0..2 [10x1] = [actual level; ascentSeen;
% boostSeen; coastLatched; stopLatched; global sample counter; held forecast
% AGL; commanded deployment; continuous request; previous controller-sample
% upward velocity]. For modes 3/4 the explicit state is [16x1] = [physical
% level; ascentSeen; boostSeen; coastLatched; stopLatched; controller phase;
% held forecast AGL; held command; own actuator-position proxy; held solver
% status; six MPC warm-start rates]. Eight-, ten- and sixteen-element states
% are accepted. An eight-element state initializes the own proxy from its
% physical level and the remaining added states to zero. Reset the state
% when changing controller modes because their final fields differ.
% Outputs: level is physical deployment (equal to the command in mode 1,
% independently rate limited in modes 0/2/3/4); nextState has ten elements
% for modes 0..2 and sixteen for modes 3/4. lookupEnabled is always true.
% info [12x1] =
% [height AGL; upward speed; coast; ascent; stop; gate; held forecast AGL;
% target AGL; forecast error; commanded deployment; actual level; table active].
% In modes 1 and 2 the forecast is retained without an apogee prediction.
% In modes 3/4 the optimizer reads only the own position proxy, never the
% reference plant's physical level. The two positions advance independently
% at Ts toward the command using the nominal MaxLevelRate. The own proxy
% needs explicit stored state even though this reference actuator normally
% follows the same configured dynamics. Airbrake.LQR or Airbrake.MPC supplies
% the independent onboard optimizer settings and CdLookup its calibration.
% Native Simulink stores flight flags, guidance state and root Actuator state
% in separate Unit Delays. This numerical reference combines their behavior.
% In modes 1 and 2 the counter advances even while disabled; velocity memory is
% updated only on scheduled controller samples. Mode 0 retains its descending
% forecast counter, reset on disable. No persistent variables or timers
% decide launch, burnout or descent permission. No truth/wind/GNSS velocity.
assert((numel(state)==8 || numel(state)==10 || numel(state)==16) && ...
    all(isfinite(state)) && ...
    isfinite(targetAGL) && targetAGL>0, ...
    'Airbrake:InvalidState','Finite explicit state and positive AGL target required.');
memory=zeros(16,1);
memory(1:numel(state))=state(:);
mode=0;
if isfield(Airbrake,'ControlLawMode'), mode=Airbrake.ControlLawMode; end
assert(isscalar(mode) && isfinite(mode) && ...
    (mode==0 || mode==1 || mode==2 || mode==3 || mode==4), ...
    'Airbrake:InvalidControlLawMode','ControlLawMode must be numeric zero through four (mode 5 lives in the Control block and rocketAirbrakeCurveCommand).');
if numel(state)<9 && (mode==3 || mode==4),memory(9)=memory(1);end
period=Airbrake.Ts*Airbrake.PredictionEvery;
if mode~=0 && isfield(Airbrake,'ControllerPeriod'), period=Airbrake.ControllerPeriod; end
samples=round(period/Airbrake.Ts);
assert(Airbrake.Ts>0 && isfinite(period) && samples>=1 && ...
    abs(samples*Airbrake.Ts-period)<=1e-10*max(1,period), ...
    'Airbrake:InvalidControllerPeriod','Controller period must be an integer sample multiple.');
counter=memory(6);
assert(counter==round(counter) && counter>=0 && counter<samples, ...
    'Airbrake:InvalidCounter','Controller counter must be on the explicit sample grid.');
sampleNow=counter==0;
nextCounter=mod(counter+1,samples);
h=positionNEU(3)-Airbrake.LaunchAltitudeMSL;
v=velocityNEU(3);
qNorm=norm(qNB);
feedbackValid=all(isfinite([positionNEU(:);velocityNEU(:);qNB(:); ...
    accMeasuredBody(:);accBiasBody(:)])) && qNorm>1e-12;
ascentSeen=memory(2)>0.5 || (feedbackValid && ...
    h>=Airbrake.ArmHeightAGL && v>=Airbrake.ArmUpVelocity);
stopped=memory(5)>0.5 || (feedbackValid && ascentSeen && v<=-Airbrake.StopDownSpeed);
if mode==1, stopped=false; end
forceProjectionNeeded=feedbackValid && ascentSeen && memory(4)<=0.5 && ~stopped;
fUp=0;
if forceProjectionNeeded
    specificForceNED=quatToDcm(qNB(:)/qNorm)*(accMeasuredBody(:)-accBiasBody(:));
    fUp=-specificForceNED(3);
end
boostSeen=memory(3)>0.5 || (forceProjectionNeeded && ...
    fUp>=Airbrake.BoostSpecificForceUp);
coastLatched=memory(4)>0.5 || (forceProjectionNeeded && boostSeen && ...
    v>=Airbrake.ArmUpVelocity && fUp<=Airbrake.CoastSpecificForceUp);
% Mach gate (review item CTL-04, 2026-12-08), as GNC/Control/Flight_enable:
% Navigation ground speed over the onboard ISA sound speed. Structs without
% MaxMach keep the upward-speed gate alone.
belowMach=true;
if isfield(Airbrake,'MaxMach')
    [~,~,soundSpeed]=rocketPlantAtmosphere(positionNEU(3));
    belowMach=norm(velocityNEU)/soundSpeed<Airbrake.MaxMach;
end
gate=isfinite(globalEnable) && globalEnable~=0 && feedbackValid && ...
    ascentSeen && coastLatched && v<Airbrake.MaxUpVelocity && belowMach && ~stopped;
if mode==1
    gate=isfinite(globalEnable) && globalEnable~=0 && feedbackValid && coastLatched;
elseif mode==2
    gate=gate && h>=Airbrake.DeploymentAltitudeAGL;
end
if mode==3 || mode==4
    assert(memory(1)>=0 && memory(1)<=1 && memory(9)>=0 && memory(9)<=1, ...
        'Airbrake:InvalidActuatorMemory', ...
        'Physical deployment and the own actuator proxy must be in [0,1].');
    if mode==3
        optimizerPeriod=Airbrake.LQR.ControllerPeriod;
        optimizerRate=Airbrake.LQR.MaxDeploymentRate;
    else
        optimizerPeriod=Airbrake.MPC.ControllerPeriod;
        optimizerRate=Airbrake.MPC.MaxDeploymentRate;
    end
    assert(abs(optimizerPeriod-period)<=1e-10*max(1,period) && ...
        abs(optimizerRate-Airbrake.MaxLevelRate)<=1e-10, ...
        'Airbrake:InconsistentActuatorSettings', ...
        'Guidance period and deployment-rate limit must match the actuator proxy.');
    forecast=memory(7);
    desired=memory(8);
    status=memory(10);
    warm=memory(11:16);
    if ~gate
        desired=0;
        status=0;
        warm=zeros(6,1);
    elseif sampleNow && v>=1
        if mode==3
            [desired,diagnostics,~]=rocketAirbrakeLQR( ...
                max(0,h),v,memory(9),targetAGL,CdLookup,Airbrake,Airbrake.LQR);
            warm=zeros(6,1);
        else
            [desired,diagnostics,warm]=rocketAirbrakeMPC( ...
                max(0,h),v,memory(9),targetAGL,warm,CdLookup,Airbrake,Airbrake.MPC);
        end
        forecast=diagnostics(5);
        status=diagnostics(2);
    end
    step=Airbrake.MaxLevelRate*Airbrake.Ts;
    level=min(1,max(0,memory(1)+min(step,max(-step,desired-memory(1)))));
    ownProxy=min(1,max(0,memory(9)+min(step,max(-step,desired-memory(9)))));
    lookupEnabled=true;
    nextState=[level;double(ascentSeen);double(boostSeen);double(coastLatched); ...
        double(stopped);nextCounter;forecast;desired;ownProxy;status;warm];
    info=[h;v;double(coastLatched);double(ascentSeen);double(stopped);double(gate); ...
        forecast;targetAGL;forecast-targetAGL;desired;level;double(lookupEnabled)];
    return
end
forecast=memory(7);
desired=memory(8);
request=memory(9);
if mode==1, request=desired; end
previousUp=memory(10);
if ~gate
    desired=0;
    request=0;
    if mode==0, nextCounter=0; end
elseif sampleNow
    if mode==1 || mode==2
        % The example bounds deployment changes at controller ticks. Mode 2
        % accumulates these increments before its .1 command quantization.
        if mode==1 && h<Airbrake.DeploymentAltitudeAGL
            % The example sets zero at a controller tick below 1500 m AGL.
            % This bypasses its incremental rate limit, including on descent.
            request=0;
        else
            increment=0.1*v+0.01*previousUp^2;
            maxChange=Airbrake.DeploymentRate*period;
            request=min(1,max(0,request+min(maxChange,max(-maxChange,increment))));
        end
    else
        [forecast,predictionValid]=rocketAirbrakePredictApogee(max(0,h),v,CdLookup,Airbrake);
        request=0;
        if predictionValid
            request=min(1,max(0,Airbrake.ApogeeGain*(forecast-targetAGL)));
        end
    end
    if mode==1
        desired=request;
    else
        commandBins=round(1/Airbrake.CommandStep);
        desired=min(1,max(0,round(request*commandBins)/commandBins));
    end
    if mode==0
        nextCounter=samples-1;
        request=desired;
    end
elseif mode==0
    nextCounter=counter-1;
    request=desired;
end
if sampleNow && isfinite(v)
    previousUp=v;
end
if mode==1
    level=desired;
else
    step=Airbrake.MaxLevelRate*Airbrake.Ts;
    level=min(1,max(0,memory(1)+min(step,max(-step,desired-memory(1)))));
end
lookupEnabled=true;
nextState=[level;double(ascentSeen);double(boostSeen);double(coastLatched); ...
    double(stopped);nextCounter;forecast;desired;request;previousUp];
info=[h;v;double(coastLatched);double(ascentSeen);double(stopped);double(gate); ...
    forecast;targetAGL;forecast-targetAGL;desired;level;double(lookupEnabled)];
end
