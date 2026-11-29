function [command,diagnostics,nextWarmStart] = rocketAirbrakeMPC( ...
    hAGL,vUp,previousLevel,targetAGL,warmStart,CdLookup,Airbrake,MPC)
%ROCKETAIRBRAKEMPC Constrained Navigation-driven receding-horizon guidance.
% Inputs:
%   hAGL [m], vUp [m/s]: Navigation height ABOVE LAUNCH and ground upward
%     velocity. No GNSS velocity, truth state, wind or motor-status is read.
%   previousLevel [-]: explicit onboard actuator-position proxy in [0,1],
%     propagated externally from commands and nominal actuator dynamics.
%     This is not a measurement of the truth actuator position.
%   targetAGL [m]: editable positive apogee target ABOVE LAUNCH.
%   warmStart [6x1, 1/s]: previous six blocked deployment rates. Store the
%     returned vector in an external Unit Delay. Zero initializes the plan.
%   CdLookup: independently configured absolute Cd grid, including the
%     zero-deployment Cd, or Mode=1 incremental airbrake calibration.
%   Airbrake: nominal DryMass [kg], ReferenceArea [m^2], surveyed
%     LaunchAltitudeMSL [m], and nominal coast Cd for incremental tables.
%   MPC: scalar configuration returned by airbrakeMPCSettings().
% Outputs:
%   command [-]: continuous actuator target in [0,1], at most
%     MaxDeploymentRate*ControllerPeriod from previousLevel. Apply it to
%     the separate actuator block. The upstream enable block retains the
%     inferred-burnout, upward-speed and downward-stop decisions.
%   diagnostics [24x1]: [valid; status; minimum predicted peak; maximum
%     predicted peak; held-position peak; target; held peak minus target;
%     first planned rate; applied rate; command; first-rate constraint
%     active; nominal rollout nodes; nominal rollout seconds; total QP
%     iterations; maximum relative QP KKT residual; maximum physical rate/
%     position constraint violation; QP exit flag; instantly retracted
%     peak; allowed minimum first rate; allowed maximum first rate;
%     hAGL; vUp; previousLevel; target inside predicted peak envelope].
%     Heights are AGL metres; rates are 1/s. Slot 15 assesses the last
%     convex subproblems, not global nonlinear optimality.
%   nextWarmStart [6x1, 1/s]: finite feasible plan for this initial proxy.
%     The next call reprojects it if the proxy has changed. No persistent
%     variables, dynamic-size arrays or matrix inverse are used. The QP
%     uses the code-generating MPC Toolbox solver. Prediction, gradients,
%     constraints and QP work arrays use SINGLE arithmetic for ESP32-S3;
%     double outputs preserve the existing Simulink port interface.
%
% Status: -2 prediction/QP failure (hold current position and zero plan),
% -1 invalid feedback, 0 nonascending (rate-limited retraction), 1 MPC,
% 2 target above predicted envelope (retract), 3 below envelope (deploy).
% The terminal height objective is SOFT: an unreachable target never makes
% the hard actuator constraints infeasible. A bounded active-set QP
% enforces rate AND future position limits before a command is selected.
%
% Prediction uses 32 midpoint intervals and six constant-rate blocks.
% After the fixed horizon, an ascending state coasts at frozen terminal
% density, gravity and Cd: h_peak=h+log(1+beta*v^2/g)/(2*beta).
% This is a deliberate onboard-model approximation; weather, lateral drag,
% attitude and changing terminal Cd are not identified by this controller.
% Reachability is an approximate nominal envelope, not a flight guarantee.
%#codegen
mpcValidateSettings(Airbrake,MPC,CdLookup);
[commandFloat,diagnosticsFloat,warmFloat]=mpcCompute(single(hAGL), ...
    single(vUp),single(previousLevel),single(targetAGL),single(warmStart), ...
    mpcSingleLookup(CdLookup),mpcSingleOnboardModel(Airbrake), ...
    mpcSingleSettings(MPC));
command=double(commandFloat);
diagnostics=double(diagnosticsFloat);
nextWarmStart=double(warmFloat);
% Preserve exact public-interface actuator bounds across float conversion.
if isnumeric(previousLevel) && isreal(previousLevel) && ...
        isscalar(previousLevel) && isfinite(previousLevel) && ...
        previousLevel>=0 && previousLevel<=1
    if diagnostics(2)<0,command=previousLevel;end
    change=MPC.MaxDeploymentRate*MPC.ControllerPeriod;
    command=min(1,max(0,min(previousLevel+change, ...
        max(previousLevel-change,command))));
    diagnostics(9)=(command-previousLevel)/MPC.ControllerPeriod;
    diagnostics(10)=command;
    diagnostics(23)=previousLevel;
end
end

function [command,diagnostics,nextWarmStart]=mpcCompute( ...
    hAGL,vUp,previousLevel,targetAGL,warmStart,CdLookup,Airbrake,MPC)
diagnostics=zeros(24,1,'single');
nextWarmStart=zeros(6,1,'single');
command=single(0);
levelValid=isnumeric(previousLevel) && isscalar(previousLevel) && ...
    isreal(previousLevel) && isfinite(previousLevel) && ...
    previousLevel>=0 && previousLevel<=1;
if levelValid,command=previousLevel;end
diagnostics(2)=-1;
diagnostics(10)=command;
feedbackValid=isnumeric(hAGL) && isscalar(hAGL) && isreal(hAGL) && ...
    isnumeric(vUp) && isscalar(vUp) && isreal(vUp) && ...
    isnumeric(targetAGL) && isscalar(targetAGL) && isreal(targetAGL) && ...
    isfinite(hAGL) && isfinite(vUp) && isfinite(targetAGL) && ...
    hAGL>=0 && targetAGL>0 && levelValid;
if ~feedbackValid,return;end
dt=MPC.ControllerPeriod;
maxRate=MPC.MaxDeploymentRate;
minimumRate=max(-maxRate,-previousLevel/dt);
maximumRate=min(maxRate,(1-previousLevel)/dt);
diagnostics(6)=targetAGL;
diagnostics(19:23)=[minimumRate;maximumRate;hAGL;vUp;previousLevel];
if vUp<=0
    command=max(0,previousLevel-maxRate*dt);
    diagnostics(1)=1;
    diagnostics(2)=0;
    diagnostics(3:5)=hAGL;
    diagnostics(7)=hAGL-targetAGL;
    diagnostics(8:10)=[(command-previousLevel)/dt; ...
        (command-previousLevel)/dt;command];
    diagnostics(11)=double(command==0);
    diagnostics(18)=hAGL;
    nextWarmStart=mpcFeasiblePlan(-maxRate*ones(6,1,'single'), ...
        previousLevel,MPC);
    return
end
x0=[hAGL;vUp;previousLevel];
zeroPlan=zeros(6,1,'single');
[minimumPeak,minValid,~,~]=mpcPrediction(x0,zeroPlan,1, ...
    CdLookup,Airbrake,MPC);
[maximumPeak,maxValid,~,~]=mpcPrediction(x0,zeroPlan,-1, ...
    CdLookup,Airbrake,MPC);
[heldPeak,heldValid,nodes,seconds]=mpcPrediction(x0,zeroPlan,0, ...
    CdLookup,Airbrake,MPC);
[retractedPeak,retractedValid,~,~]=mpcPrediction( ...
    [hAGL;vUp;0],zeroPlan,0,CdLookup,Airbrake,MPC);
diagnostics(3:5)=[minimumPeak;maximumPeak;heldPeak];
diagnostics(7)=heldPeak-targetAGL;
diagnostics(12:13)=[nodes;seconds];
diagnostics(18)=retractedPeak;
if ~(minValid && maxValid && heldValid && retractedValid) || ...
        minimumPeak>maximumPeak+MPC.ReachabilityTolerance
    diagnostics(2)=-2;
    diagnostics(17)=-2;
    return
end
diagnostics(1)=1;
diagnostics(24)=double(targetAGL>=minimumPeak-MPC.ReachabilityTolerance && ...
    targetAGL<=maximumPeak+MPC.ReachabilityTolerance);
if targetAGL>=maximumPeak-MPC.ReachabilityTolerance
    nextWarmStart=mpcFeasiblePlan(-maxRate*ones(6,1,'single'),previousLevel,MPC);
    rawRate=-maxRate;
    diagnostics(2)=2;
elseif targetAGL<=minimumPeak+MPC.ReachabilityTolerance
    nextWarmStart=mpcFeasiblePlan(maxRate*ones(6,1,'single'),previousLevel,MPC);
    rawRate=maxRate;
    diagnostics(2)=3;
else
    nominal=zeros(6,1,'single');
    if isnumeric(warmStart) && isreal(warmStart) && ...
            isequal(size(warmStart),[6,1]) && all(isfinite(warmStart))
        nominal=mpcFeasiblePlan(warmStart,previousLevel,MPC);
    end
    previousRate=nominal(1);
    [A,b,blockDuration]=mpcConstraints(previousLevel,MPC);
    [nominalCost,costValid]=mpcCost(x0,nominal,previousRate, ...
        targetAGL,blockDuration,CdLookup,Airbrake,MPC);
    if ~costValid
        diagnostics(1)=0;diagnostics(2)=-2;diagnostics(17)=-2;return
    end
    totalIterations=single(0);
    largestResidual=single(0);
    largestViolation=single(0);
    for outer=1:MPC.SequentialIterations
        [H,f,modelValid]=mpcLocalQP(x0,nominal,previousRate, ...
            targetAGL,blockDuration,CdLookup,Airbrake,MPC);
        if ~modelValid
            diagnostics(1)=0;diagnostics(2)=-2;diagnostics(17)=-2;return
        end
        [candidate,flag,iterations,residual]=mpcActiveSetQP( ...
            H,f,A,b,nominal,MPC);
        totalIterations=totalIterations+iterations;
        largestResidual=max(largestResidual,residual);
        largestViolation=max(largestViolation, ...
            mpcPhysicalViolation(candidate,previousLevel,blockDuration,maxRate));
        diagnostics(14:17)=[totalIterations;largestResidual; ...
            largestViolation;flag];
        if flag~=1
            % A nonconverged QP is diagnosed, not silently applied.
            diagnostics(1)=0;diagnostics(2)=-2;return
        end
        accepted=false;
        alpha=1;
        for trial=1:MPC.BacktrackingSteps
            % Remove only finite-precision feasibility drift before nonlinear
            % acceptance; actuator bounds were already part of the QP.
            proposed=mpcFeasiblePlan(nominal+alpha*(candidate-nominal), ...
                previousLevel,MPC);
            [proposedCost,valid]=mpcCost(x0,proposed,previousRate, ...
                targetAGL,blockDuration,CdLookup,Airbrake,MPC);
            if valid && proposedCost<=nominalCost+1e-10*max(1,nominalCost)
                nominal=proposed;
                nominalCost=proposedCost;
                accepted=true;
                break
            end
            alpha=0.5*alpha;
        end
        if ~accepted,break;end
    end
    nextWarmStart=mpcFeasiblePlan(nominal,previousLevel,MPC);
    rawRate=nextWarmStart(1);
    diagnostics(2)=1;
end
appliedRate=min(maximumRate,max(minimumRate,rawRate));
command=min(1,max(0,previousLevel+dt*appliedRate));
diagnostics(8:10)=[rawRate;(command-previousLevel)/dt;command];
diagnostics(11)=double(abs(appliedRate-minimumRate)<=1e-9 || ...
    abs(appliedRate-maximumRate)<=1e-9);
end

function [A,b,duration]=mpcConstraints(level,MPC)
% Constant rate within each block makes endpoint position bounds sufficient
% for ALL intermediate nodes. Normalize rows only for numerical conditioning.
duration=zeros(6,1,'single');
for j=1:6
    duration(j)=single(MPC.BlockLengths(j))*MPC.PredictionStep;
end
duration(1)=MPC.ControllerPeriod;
A=zeros(24,6,'single');b=zeros(24,1,'single');
for j=1:6
    A(j,j)=1;A(6+j,j)=-1;
    b(j)=MPC.MaxDeploymentRate;b(6+j)=MPC.MaxDeploymentRate;
    row=zeros(1,6,'single');
    for k=1:j,row(k)=duration(k);end
    scale=sqrt(sum(row.^2));
    A(12+j,:)=row/scale;A(18+j,:)=-row/scale;
    b(12+j)=(1-level)/scale;b(18+j)=level/scale;
end
end

function plan=mpcFeasiblePlan(request,initialLevel,MPC)
% Deterministic feasible warm start; no optimization or persistent memory.
[~,~,duration]=mpcConstraints(initialLevel,MPC);
plan=zeros(6,1,'single');level=initialLevel;
for j=1:6
    low=max(-MPC.MaxDeploymentRate,-level/duration(j));
    high=min(MPC.MaxDeploymentRate,(1-level)/duration(j));
    plan(j)=min(high,max(low,request(j)));
    level=min(1,max(0,level+duration(j)*plan(j)));
end
end

function violation=mpcPhysicalViolation(plan,level,duration,maxRate)
violation=single(0);
for j=1:6
    level=level+duration(j)*plan(j);
    violation=max([violation,-level,level-1,abs(plan(j))-maxRate]);
end
end

function [H,f,valid]=mpcLocalQP(x,nominal,previousRate,target,duration, ...
    CdLookup,Airbrake,MPC)
% Central differences use a smooth level extension outside zero/one. Only
% the derivative probes use that extension; accepted plans obey exact bounds.
[peak,valid,~,~]=mpcPrediction(x,nominal,0,CdLookup,Airbrake,MPC);
gradient=zeros(6,1,'single');
for j=1:6
    plus=nominal;minus=nominal;
    plus(j)=plus(j)+MPC.RateJacobianStep;
    minus(j)=minus(j)-MPC.RateJacobianStep;
    [p,okp,~,~]=mpcPrediction(x,plus,2,CdLookup,Airbrake,MPC);
    [m,okm,~,~]=mpcPrediction(x,minus,2,CdLookup,Airbrake,MPC);
    gradient(j)=(p-m)/(2*MPC.RateJacobianStep);
    valid=valid && okp && okm;
end
D=eye(6,'single');
for j=2:6,D(j,j-1)=-1;end
rateScale=MPC.RateTolerance^2;
penalty=diag(MPC.RateWeight*duration/rateScale)+ ...
    MPC.RateChangeWeight/rateScale*(D.'*D)+MPC.Regularization*eye(6,'single');
offset=peak-target-gradient.'*nominal;
H=2*(gradient*gradient.'/MPC.TerminalHeightTolerance^2+penalty);
f=2*offset*gradient/MPC.TerminalHeightTolerance^2;
f(1)=f(1)-2*MPC.RateChangeWeight/rateScale*previousRate;
valid=valid && all(isfinite(H(:))) && all(isfinite(f));
end

function [cost,valid]=mpcCost(x,plan,previousRate,target,duration, ...
    CdLookup,Airbrake,MPC)
[peak,valid,~,~]=mpcPrediction(x,plan,0,CdLookup,Airbrake,MPC);
cost=((peak-target)/MPC.TerminalHeightTolerance)^2;
last=previousRate;
for j=1:6
    cost=cost+MPC.RateWeight*duration(j)*(plan(j)/MPC.RateTolerance)^2+ ...
        MPC.RateChangeWeight*((plan(j)-last)/MPC.RateTolerance)^2+ ...
        MPC.Regularization*plan(j)^2;
    last=plan(j);
end
valid=valid && isfinite(cost);
end

function [x,flag,iterations,residual]=mpcActiveSetQP(H,f,A,b,start,MPC)
% MathWorks KWIK active-set solver: single precision, fixed 6 variables,
% 24 inequalities and a strict iteration cap. A*x<=b in R2025b and later.
% Independent active normals from the explicit warm plan initialize the QP.
x=start;flag=single(-2);iterations=single(0);residual=single(Inf);
if max(A*start-b)>10*MPC.ConstraintTolerance,return;end
[L,valid]=mpcCholesky(H);
if ~valid,return;end
% Supply the inverse triangular factor, formed by forward solves, rather
% than an explicit matrix inverse or the solver's mixed-precision eye path.
Linv=zeros(6,6,'single');
for column=1:6
    for row=1:6
        entry=single(row==column);
        for j=1:row-1,entry=entry-L(row,j)*Linv(j,column);end
        Linv(row,column)=entry/L(row,row);
    end
end
initialActive=false(24,1);indices=zeros(6,1,'single');count=0;
for row=1:24
    if count<6 && abs(A(row,:)*start-b(row))<=MPC.ConstraintTolerance && ...
            mpcIndependentRow(A,indices,count,row)
        count=count+1;indices(count)=row;initialActive(row)=true;
    end
end
options=struct('DataType','single','MaxIterations',MPC.MaxQPIterations, ...
    'ConstraintTolerance',MPC.ConstraintTolerance,'IntegrityChecks',true, ...
    'UseHessianAsInput',false);
[candidate,exitflag,~,lambda]=mpcActiveSetSolver(Linv,f,A,b, ...
    zeros(0,6,'single'),zeros(0,1,'single'),initialActive,options);
iterations=single(max(0,exitflag));
if exitflag==0,iterations=single(MPC.MaxQPIterations);end
if exitflag<=0 || any(~isfinite(candidate)) || ...
        any(~isfinite(lambda.ineqlin))
    flag=single(exitflag);return
end
x=candidate;
scale=max(single(1),max(abs(f)));
slack=A*x-b;
stationarity=H*x+f+A.'*lambda.ineqlin;
residual=max([max(abs(stationarity))/scale; ...
    max(-lambda.ineqlin)/scale; ...
    max(abs(lambda.ineqlin.*slack))/scale; ...
    max(slack)]);
if max(slack)>10*MPC.ConstraintTolerance || ~isfinite(residual) || ...
        residual>5*MPC.OptimalityTolerance
    return
end
flag=single(1);
end

function independent=mpcIndependentRow(A,active,count,row)
% Modified Gram-Schmidt avoids adding redundant normals at a vertex.
Q=zeros(6,6,'single');
for j=1:count
    v=A(active(j),:).';
    for k=1:j-1,v=v-Q(:,k)*(Q(:,k).'*v);end
    magnitude=sqrt(sum(v.^2));
    if magnitude<1e-4,independent=false;return;end
    Q(:,j)=v/magnitude;
end
v=A(row,:).';
for j=1:count,v=v-Q(:,j)*(Q(:,j).'*v);end
independent=sqrt(sum(v.^2))>1e-4;
end

function [L,valid]=mpcCholesky(H)
% Fixed allocation / fixed maximum loop bounds, with a single-precision
% pivot check before the official solver is called.
L=zeros(6,6,'single');valid=false;
scale=max(1,max(abs(diag(H))));
for i=1:6
    for j=1:i
        entry=H(i,j);
        for k=1:j-1,entry=entry-L(i,k)*L(j,k);end
        if i==j
            if ~isfinite(entry) || entry<=1e-8*scale,return;end
            L(i,j)=sqrt(entry);
        else
            L(i,j)=entry/L(j,j);
        end
    end
end
valid=true;
end

function [peak,valid,nodes,seconds]=mpcPrediction(x,plan,mode, ...
    CdLookup,Airbrake,MPC)
% mode 0: feasible blocked plan; +/-1: full opening/retraction envelope;
% mode 2: smooth level extrapolation for finite-difference probes only.
peak=x(1);valid=false;nodes=single(0);seconds=single(0);
block=1;within=0;
for k=1:32
    interval=MPC.PredictionStep;
    if k==1,interval=MPC.ControllerPeriod;end
    rate=plan(block);
    if mode==1,rate=MPC.MaxDeploymentRate;end
    if mode==-1,rate=-MPC.MaxDeploymentRate;end
    bounded=mode==1 || mode==-1;
    [next,ok]=mpcMidpointStep(x,rate,interval,bounded,mode==2, ...
        CdLookup,Airbrake);
    nodes=single(k);
    if ~ok,return;end
    if next(2)<=0
        low=single(0);high=interval;
        for event=1:8
            middle=0.5*(low+high);
            [trial,ok]=mpcMidpointStep(x,rate,middle,bounded,mode==2, ...
                CdLookup,Airbrake);
            if ~ok,return;end
            if trial(2)>0,low=middle;else,high=middle;end
        end
        used=0.5*(low+high);
        [atPeak,ok]=mpcMidpointStep(x,rate,used,bounded,mode==2, ...
            CdLookup,Airbrake);
        peak=atPeak(1);seconds=seconds+used;
        valid=ok && isfinite(peak);return
    end
    x=next;seconds=seconds+interval;
    within=within+1;
    if within>=MPC.BlockLengths(block) && block<6
        block=block+1;within=0;
    end
end
[rho,soundSpeed]=mpcAtmosphere(Airbrake.LaunchAltitudeMSL+x(1));
cd=mpcCd(abs(x(2)),x(3),mode==2,CdLookup,Airbrake,soundSpeed);
g=9.80665*(6371000/(6371000+Airbrake.LaunchAltitudeMSL+x(1)))^2;
beta=0.5*rho*Airbrake.ReferenceArea/Airbrake.DryMass*cd;
if beta<1e-12
    peak=x(1)+x(2)^2/(2*g);
else
    peak=x(1)+log1p(beta*x(2)^2/g)/(2*beta);
end
valid=isfinite(peak) && peak>=x(1) && isfinite(beta) && beta>=0;
end

function [next,valid]=mpcMidpointStep(x,rate,dt,bounded,extend, ...
    CdLookup,Airbrake)
next=x;valid=false;
if dt<=0,valid=true;return;end
midLevel=x(3)+0.5*dt*rate;
endLevel=x(3)+dt*rate;
if bounded
    midLevel=min(1,max(0,midLevel));
    endLevel=min(1,max(0,endLevel));
end
a=mpcAcceleration(x(1),x(2),x(3),extend,CdLookup,Airbrake);
midH=x(1)+0.5*dt*x(2);midV=x(2)+0.5*dt*a;
next=[x(1)+dt*midV; ...
    x(2)+dt*mpcAcceleration(midH,midV,midLevel,extend,CdLookup,Airbrake); ...
    endLevel];
valid=all(isfinite(next));
end

function a=mpcAcceleration(h,v,level,extend,CdLookup,Airbrake)
altitude=Airbrake.LaunchAltitudeMSL+h;
[rho,soundSpeed]=mpcAtmosphere(altitude);
cd=mpcCd(abs(v),level,extend,CdLookup,Airbrake,soundSpeed);
g=9.80665*(6371000/(6371000+altitude))^2;
a=-g-0.5*rho*Airbrake.ReferenceArea/Airbrake.DryMass*cd*v*abs(v);
end

function [rho,soundSpeed]=mpcAtmosphere(altitudeMSL)
% Single-precision equivalent of the existing dry standard-atmosphere
% helper. Keep float constants/arrays here so its double initialization does
% not promote coast prediction into software double on the ESP32-S3.
radius=single(6356766);
altitudeMSL=max(single(-5000),altitudeMSL);
h=radius*altitudeMSL/(radius+altitudeMSL);
layerH=single([0;11000;20000;32000;47000;51000;71000;84852]);
lapse=single([-0.0065;0;0.001;0.0028;0;-0.0028;-0.002;0]);
gStd=single(9.80665);gasConstant=single(287.05287);
temperature=single(288.15);pressure=single(101325);baseH=single(0);
for i=1:8
    targetH=h;
    if i<8,targetH=min(h,layerH(i+1));end
    deltaH=targetH-baseH;
    newTemperature=temperature+lapse(i)*deltaH;
    if abs(lapse(i))<single(1e-12)
        pressure=pressure*exp(-gStd*deltaH/(gasConstant*temperature));
    else
        pressure=pressure*(newTemperature/temperature)^(-gStd/(gasConstant*lapse(i)));
    end
    temperature=newTemperature;
    if h<=targetH,break;end
    baseH=targetH;
end
rho=pressure/(gasConstant*temperature);
soundSpeed=sqrt(single(1.4)*gasConstant*temperature);
end

function cd=mpcCd(speed,level,extend,lookup,Airbrake,soundSpeed)
% Extension is used only by derivative probes. Central secants at bounds
% otherwise lose half their authority because physical Cd clamps the query.
boundedLevel=min(1,max(0,level));
cd=mpcCdAtLevel(speed,boundedLevel,lookup,Airbrake,soundSpeed);
if extend && level~=boundedLevel
    inward=0.01;
    other=min(1,max(0,boundedLevel+inward));
    if boundedLevel>=1,other=boundedLevel-inward;end
    cdOther=mpcCdAtLevel(speed,other,lookup,Airbrake,soundSpeed);
    slope=(cdOther-cd)/(other-boundedLevel);
    cd=max(0,cd+slope*(level-boundedLevel));
end
end

function cd=mpcCdAtLevel(speed,level,lookup,Airbrake,soundSpeed)
if isfield(lookup,'Mode') && isfield(lookup,'Samples')
    cd=single(0);
    if level~=0
        samples=single(lookup.Samples);
        distance=hypot(samples(:,1)-level,samples(:,2)-speed/soundSpeed);
        nearest=min(distance);match=find(distance==0,1);
        if ~isempty(match)
            cd=samples(match(1),3);
        else
            weights=(nearest./distance).^3;
            cd=sum(samples(:,3).*weights)/sum(weights);
        end
    end
    cd=cd+rocketPlantInterpolate(Airbrake.NominalMach, ...
        Airbrake.NominalCdCoast,speed/soundSpeed);
elseif isfield(lookup,'Mode') && isfield(lookup,'MachBreakpoints')
    cd=mpcGridCd(speed/soundSpeed,level,single(lookup.MachBreakpoints), ...
        single(lookup.ControlBreakpoints),single(lookup.Table));
else
    cd=mpcGridCd(speed,level,single(lookup.VelocityBreakpoints), ...
        single(lookup.ControlBreakpoints),single(lookup.Table));
end
end

function cd=mpcGridCd(coordinate,level,axis,control,table)
coordinate=min(axis(end),max(axis(1),coordinate));
level=min(control(end),max(control(1),level));
[i,a]=mpcLookupInterval(axis,coordinate);
[j,b]=mpcLookupInterval(control,level);
low=table(i,j)+b*(table(i,j+1)-table(i,j));
high=table(i+1,j)+b*(table(i+1,j+1)-table(i+1,j));
cd=low+a*(high-low);
end

function [index,fraction]=mpcLookupInterval(axis,value)
index=1;
for k=1:numel(axis)-1
    index=k;
    if value<=axis(k+1),break;end
end
fraction=(value-axis(index))/(axis(index+1)-axis(index));
end

function mpcValidateSettings(Airbrake,MPC,CdLookup)
rocketPlantValidateCdLookup(CdLookup);
assert(isstruct(Airbrake) && isscalar(Airbrake) && ...
    mpcPositive(Airbrake.DryMass) && mpcPositive(Airbrake.ReferenceArea) && ...
    mpcFinite(Airbrake.LaunchAltitudeMSL), ...
    'AirbrakeMPC:InvalidOnboardModel', ...
    'Finite nominal mass, reference area and surveyed elevation required.');
if isfield(CdLookup,'Mode') && isfield(CdLookup,'Samples')
    assert(isnumeric(Airbrake.NominalMach) && isreal(Airbrake.NominalMach) && ...
        isnumeric(Airbrake.NominalCdCoast) && isreal(Airbrake.NominalCdCoast) && ...
        isvector(Airbrake.NominalMach) && isvector(Airbrake.NominalCdCoast) && ...
        numel(Airbrake.NominalMach)>=2 && ...
        numel(Airbrake.NominalMach)==numel(Airbrake.NominalCdCoast) && ...
        all(isfinite(Airbrake.NominalMach(:))) && ...
        all(isfinite(Airbrake.NominalCdCoast(:))) && ...
        all(Airbrake.NominalMach(:)>=0) && ...
        all(diff(Airbrake.NominalMach(:))>0) && ...
        all(Airbrake.NominalCdCoast(:)>=0), ...
        'AirbrakeMPC:InvalidNominalDrag','Incremental Cd needs nominal coast drag.');
end
assert(isstruct(MPC) && isscalar(MPC) && MPC.PredictionNodes==32 && ...
    isnumeric(MPC.BlockLengths) && isreal(MPC.BlockLengths) && ...
    isequal(size(MPC.BlockLengths),[6,1]) && ...
    all(isfinite(MPC.BlockLengths)) && all(MPC.BlockLengths>=1) && ...
    all(MPC.BlockLengths==round(MPC.BlockLengths)) && ...
    MPC.BlockLengths(1)==1 && sum(MPC.BlockLengths)==32 && ...
    mpcPositive(MPC.ControllerPeriod) && mpcPositive(MPC.PredictionStep) && ...
    MPC.ControllerPeriod<=MPC.PredictionStep && ...
    mpcPositive(MPC.MaxDeploymentRate) && ...
    mpcPositive(MPC.TerminalHeightTolerance) && mpcPositive(MPC.RateTolerance) && ...
    mpcPositive(MPC.RateJacobianStep) && mpcPositive(MPC.Regularization) && ...
    mpcPositive(MPC.ConstraintTolerance) && mpcPositive(MPC.StepTolerance) && ...
    mpcPositive(MPC.OptimalityTolerance) && ...
    mpcFinite(MPC.RateWeight) && MPC.RateWeight>=0 && ...
    mpcFinite(MPC.RateChangeWeight) && MPC.RateChangeWeight>=0 && ...
    mpcFinite(MPC.ReachabilityTolerance) && MPC.ReachabilityTolerance>=0 && ...
    mpcInteger(MPC.SequentialIterations,2) && ...
    mpcInteger(MPC.MaxQPIterations,40) && ...
    mpcInteger(MPC.BacktrackingSteps,8), ...
    'AirbrakeMPC:InvalidSettings', ...
    'Finite positive scales and fixed 32-node/six-block bounded settings required.');
end

function valid=mpcFinite(value)
valid=isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value);
end

function valid=mpcPositive(value)
valid=mpcFinite(value) && value>0;
end

function valid=mpcInteger(value,maximum)
valid=mpcPositive(value) && value==round(value) && value<=maximum;
end

function A=mpcSingleOnboardModel(Airbrake)
% Only the independent onboard quantities used by this controller are cast.
A.DryMass=single(Airbrake.DryMass);
A.ReferenceArea=single(Airbrake.ReferenceArea);
A.LaunchAltitudeMSL=single(Airbrake.LaunchAltitudeMSL);
if isfield(Airbrake,'NominalMach') && isfield(Airbrake,'NominalCdCoast')
    A.NominalMach=single(Airbrake.NominalMach);
    A.NominalCdCoast=single(Airbrake.NominalCdCoast);
else
    A.NominalMach=single([0;1]);
    A.NominalCdCoast=single([0;0]);
end
end

function C=mpcSingleLookup(lookup)
% Cast each calibration array once per update, not in every coast RHS.
if isfield(lookup,'Mode') && isfield(lookup,'Samples')
    C.Mode=int32(lookup.Mode);
    C.Samples=single(lookup.Samples);
elseif isfield(lookup,'Mode') && isfield(lookup,'MachBreakpoints')
    C.Mode=int32(lookup.Mode);
    C.MachBreakpoints=single(lookup.MachBreakpoints);
    C.ControlBreakpoints=single(lookup.ControlBreakpoints);
    C.Table=single(lookup.Table);
else
    C.VelocityBreakpoints=single(lookup.VelocityBreakpoints);
    C.ControlBreakpoints=single(lookup.ControlBreakpoints);
    C.Table=single(lookup.Table);
end
end

function C=mpcSingleSettings(MPC)
% Explicit fields preserve fixed structure and prevent double QP work arrays.
C.ControllerPeriod=single(MPC.ControllerPeriod);
C.PredictionStep=single(MPC.PredictionStep);
C.PredictionNodes=int32(MPC.PredictionNodes);
C.BlockLengths=int32(MPC.BlockLengths);
C.MaxDeploymentRate=single(MPC.MaxDeploymentRate);
C.TerminalHeightTolerance=single(MPC.TerminalHeightTolerance);
C.RateTolerance=single(MPC.RateTolerance);
C.RateWeight=single(MPC.RateWeight);
C.RateChangeWeight=single(MPC.RateChangeWeight);
C.RateJacobianStep=single(MPC.RateJacobianStep);
C.SequentialIterations=int32(MPC.SequentialIterations);
C.MaxQPIterations=int32(MPC.MaxQPIterations);
C.BacktrackingSteps=int32(MPC.BacktrackingSteps);
C.ConstraintTolerance=single(MPC.ConstraintTolerance);
C.StepTolerance=single(MPC.StepTolerance);
C.OptimalityTolerance=single(MPC.OptimalityTolerance);
C.Regularization=single(MPC.Regularization);
C.ReachabilityTolerance=single(MPC.ReachabilityTolerance);
end
