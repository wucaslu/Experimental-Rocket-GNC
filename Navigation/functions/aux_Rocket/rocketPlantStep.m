function xNext = rocketPlantStep(x,t,g,Rocket,Weather,gustNED,cdCommand,cdOverrideEnabled)
%ROCKETPLANTSTEP Explicit-state RK4 rocket dynamics and deterministic events.
% Advances Rocket.Ts from time t; substeps do not exceed Rocket.MaxStep.
% Optional absolute cdCommand and cdOverrideEnabled default to (0,false).
% Apogee, main-altitude and ground crossings are localized by linear
% interpolation within a substep. The rail exit splits its substep at the
% exit time, found on a cubic Hermite of the along-rail distance, as
% RocketPy restarts its free-flight phase there (review item ENV-10).
% Phase: 0 pad, 1 launch rail, 2 free, 3 drogue, 4 main, 5 landed.
% No persistent variables, randomness, file input or hidden object state.
% Parachutes apply forces with finite inflation; velocity remains continuous
% at deployment. With Rocket.GroundImpactDecel absent or 0, ground impact is
% the only velocity reset; with it >0, rocketPlantLoads decelerates the body
% from contact and LANDED latches when the downward velocity reaches zero.
if nargin<5, Weather=[]; end
% Match the Environment driver: sample once per Rocket.Ts, then hold during
% the RK4 substeps. Altitude-dependent weather is still evaluated locally.
if nargin<6, gustNED=rocketWeatherGust(t,Weather); end
if nargin<7, cdCommand=0; end
if nargin<8, cdOverrideEnabled=false; end
% Both control inputs are sampled at this major time and held for all stages.
[cdCommand,cdOverrideEnabled]=rocketPlantValidateCdControl(cdCommand,cdOverrideEnabled);
xNext=x;
initial=rocketPlantInitialize(Rocket);
launchR=rocketPlantRotation(initial(7:10));
rail=launchR(:,3);
impactEnabled=isfield(Rocket,'GroundImpactDecel') && Rocket.GroundImpactDecel>0;
n=max(1,ceil(Rocket.Ts/max(Rocket.MaxStep,eps)));
dt=Rocket.Ts/n;
for step=1:n
    time=t+(step-1)*dt;
    if xNext(14)<0.5
        [thrust,mass]=rocketPlantProperties(time,Rocket);
        direction=launchR*(Rocket.ThrustDirection/max(norm(Rocket.ThrustDirection),eps));
        if time>=Rocket.IgnitionTime && thrust*dot(direction,rail)+mass*g*rail(3)>0
            xNext(14)=1;
        end
    end
    xNext=activateDeployments(xNext,time);
    before=xNext;
    k1=rocketPlantDerivative(before,time,g,Rocket,Weather,gustNED,cdCommand,cdOverrideEnabled);
    k2=rocketPlantDerivative(before+0.5*dt*k1,time+0.5*dt,g,Rocket,Weather,gustNED,cdCommand,cdOverrideEnabled);
    k3=rocketPlantDerivative(before+0.5*dt*k2,time+0.5*dt,g,Rocket,Weather,gustNED,cdCommand,cdOverrideEnabled);
    k4=rocketPlantDerivative(before+dt*k3,time+dt,g,Rocket,Weather,gustNED,cdCommand,cdOverrideEnabled);
    xNext=before+dt*(k1+2*k2+2*k3+k4)/6;
    xNext(7:10)=xNext(7:10)/max(norm(xNext(7:10)),eps);
    endTime=time+dt;
    if xNext(14)>0.5 && xNext(14)<1.5
        distance=max(0,dot(xNext(1:3),rail));
        alongSpeed=dot(xNext(4:6),rail);
        if distance<=0
            alongSpeed=max(0,alongSpeed);
        end
        if distance>=Rocket.RailLength
            % Rail exit inside this substep (ENV-10): fly the constrained
            % part to the exit time, release there with the rail attitude
            % and zero rates, and fly the rest of the substep free. No
            % apogee, deployment or ground event falls in this substep.
            tau=dt*railExitFraction(dot(before(1:3),rail),dot(before(4:6),rail), ...
                distance,alongSpeed,dt,Rocket.RailLength);
            exitState=before;
            if tau>0
                exitState=rk4Step(before,time,tau,g,Rocket,Weather, ...
                    gustNED,cdCommand,cdOverrideEnabled);
            end
            exitState(1:3)=rail*max(0,dot(exitState(1:3),rail));
            exitState(4:6)=rail*dot(exitState(4:6),rail);
            exitState(7:10)=initial(7:10);
            exitState(11:13)=zeros(3,1);
            exitState(14)=2;
            xNext=exitState;
            if dt-tau>0
                xNext=rk4Step(exitState,time+tau,dt-tau,g,Rocket, ...
                    Weather,gustNED,cdCommand,cdOverrideEnabled);
            end
            continue
        end
        xNext(1:3)=rail*distance;
        xNext(4:6)=rail*alongSpeed;
        xNext(7:10)=initial(7:10);
        xNext(11:13)=zeros(3,1);
    end
    if xNext(14)>1.5 && xNext(14)<4.5
        % Record apogee when vertical NED velocity first crosses zero.
        if xNext(15)<0 && before(6)<0 && xNext(6)>=0
            fraction=max(0,min(1,-before(6)/max(xNext(6)-before(6),eps)));
            xNext(15)=time+fraction*dt;
            xNext(16)=xNext(15)+Rocket.DrogueLag;
        end
        % Main threshold only while descending, with independent latency.
        if xNext(15)>=0 && xNext(17)<0 && xNext(6)>0 && -xNext(3)<=Rocket.MainAltitudeAGL
            fraction=1;
            if -before(3)>Rocket.MainAltitudeAGL
                fraction=max(0,min(1,(-before(3)-Rocket.MainAltitudeAGL)/ ...
                    max(xNext(3)-before(3),eps)));
            end
            xNext(17)=time+fraction*dt+Rocket.MainLag;
        end
        xNext=activateDeployments(xNext,endTime);
        if impactEnabled
            % Crush (rocketPlantLoads) while at/below ground and moving down;
            % LANDED latches once the downward velocity has reached zero or
            % the body would stop within the next substep (no RK4 overshoot).
            if xNext(3)>=0 && before(3)>=0 && (xNext(6)<=0 || ...
                    norm(xNext(4:6))<=Rocket.GroundImpactDecel*dt)
                xNext(4:6)=zeros(3,1);
                xNext(11:13)=zeros(3,1);
                xNext(14)=5;
            end
        % Plane ground contact; retain horizontal impact point and attitude.
        elseif xNext(3)>=0 && xNext(6)>0
            fraction=max(0,min(1,-before(3)/max(xNext(3)-before(3),eps)));
            xNext(1:2)=before(1:2)+fraction*(xNext(1:2)-before(1:2));
            xNext(3)=0;
            xNext(4:6)=zeros(3,1);
            xNext(11:13)=zeros(3,1);
            xNext(14)=5;
        end
    end
end
end

function x=rk4Step(x,time,h,g,Rocket,Weather,gustNED,cdCommand,cdOverrideEnabled)
% One RK4 step of length h, the same formula as the substep loop.
k1=rocketPlantDerivative(x,time,g,Rocket,Weather,gustNED,cdCommand,cdOverrideEnabled);
k2=rocketPlantDerivative(x+0.5*h*k1,time+0.5*h,g,Rocket,Weather,gustNED,cdCommand,cdOverrideEnabled);
k3=rocketPlantDerivative(x+0.5*h*k2,time+0.5*h,g,Rocket,Weather,gustNED,cdCommand,cdOverrideEnabled);
k4=rocketPlantDerivative(x+h*k3,time+h,g,Rocket,Weather,gustNED,cdCommand,cdOverrideEnabled);
x=x+h*(k1+2*k2+2*k3+k4)/6;
x(7:10)=x(7:10)/max(norm(x(7:10)),eps);
end

function fraction=railExitFraction(d0,v0,d1,v1,dt,railLength)
% Fraction of the substep at which the cubic Hermite of the along-rail
% distance (d0,v0 at its start, d1,v1 at its end) reaches railLength. The
% distance does not decrease on the rail, so bisection keeps the root;
% 60 halvings resolve it to round-off.
lo=0;
hi=1;
for iteration=1:60
    m=0.5*(lo+hi);
    d=(2*m^3-3*m^2+1)*d0+(m^3-2*m^2+m)*dt*v0+(-2*m^3+3*m^2)*d1+(m^3-m^2)*dt*v1;
    if d>=railLength
        hi=m;
    else
        lo=m;
    end
end
fraction=hi;
end

function state=activateDeployments(state,time)
if state(14)>1.5 && state(14)<4.5
    if state(17)>=0 && time>=state(17)
        state(14)=4;
    elseif state(16)>=0 && time>=state(16)
        state(14)=3;
    end
end
end
