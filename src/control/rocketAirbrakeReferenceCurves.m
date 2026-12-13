function Curves = rocketAirbrakeReferenceCurves(Airbrake,CdLookup,targetAGL)
%ROCKETAIRBRAKEREFERENCECURVES Reference curves of the mode 5 airbrake law.
% Curves = rocketAirbrakeReferenceCurves(Airbrake,CdLookup,targetAGL)
% returns, on a fixed grid of 401 heights from 0 to targetAGL [m above
% launch], the upward speed from which a vertical coast with the airbrakes
% held CLOSED (SpeedClosed) or fully OPEN (SpeedOpen) peaks exactly at
% targetAGL. Mode 5 interpolates the estimated upward speed between the two
% curves at the current height (rocketAirbrakeCurveCommand).
% The curves use the same onboard model as rocketAirbrakePredictApogee: dry
% standard atmosphere (rocketPlantAtmosphere), gravity falling with height,
% nominal Airbrake.DryMass and ReferenceArea, Cd from CdLookup at the
% deployment level, plus Airbrake.NominalMach/NominalCdCoast for incremental
% (Mode=1) tables. Each curve is integrated backward in time from
% (targetAGL, 0 m/s) with the midpoint rule (0.02 s step) and resampled on
% the grid. Build them at initialization (airbrakeSettings.m) and rebuild
% them whenever targetAGL, LaunchAltitudeMSL, DryMass, ReferenceArea or
% CdLookup change: mode 5 refuses curves built for another target or launch
% altitude. Fields: TargetAGL, LaunchAltitudeMSL [m], Height, SpeedClosed,
% SpeedOpen [401x1, m and m/s]. All numeric (a Simulink parameter).
% Method: a 2025 EuRoC technical report, section 3.7.5.2 (review item
% CTL-04 study, 2026-12-08). Unlike that report the curves are not selected
% by an in-flight mass estimate: one set for the nominal post-burn mass.
assert(isscalar(targetAGL) && isfinite(targetAGL) && targetAGL>0, ...
    'Airbrake:InvalidTarget','The reference-curve target must be a positive height above launch.');
n=401;
Curves.TargetAGL=targetAGL;
Curves.LaunchAltitudeMSL=Airbrake.LaunchAltitudeMSL;
Curves.Height=linspace(0,targetAGL,n)';
Curves.SpeedClosed=backward(0,targetAGL,Curves.Height,Airbrake,CdLookup);
Curves.SpeedOpen=backward(1,targetAGL,Curves.Height,Airbrake,CdLookup);
assert(all(isfinite([Curves.SpeedClosed;Curves.SpeedOpen])) && ...
    all(Curves.SpeedOpen>=Curves.SpeedClosed-1e-9), ...
    'Airbrake:InvalidReferenceCurves', ...
    'Reference curves must be finite and the open curve must not lie below the closed one.');
end

function speed=backward(level,targetAGL,height,Airbrake,CdLookup)
dt=0.02;
maxSteps=200000;
hs=zeros(maxSteps,1); vs=zeros(maxSteps,1);
h=targetAGL; v=0; k=1; hs(1)=h; vs(1)=v;
while h>0
    assert(k<maxSteps,'Airbrake:ReferenceCurveSteps', ...
        'Reference curve did not reach the launch height.');
    % backward in time: dh = -v dt, dv = -a dt (a < 0 while ascending)
    a1=acceleration(h,v,level,Airbrake,CdLookup);
    hm=h-0.5*dt*v; vm=v-0.5*dt*a1;
    am=acceleration(hm,vm,level,Airbrake,CdLookup);
    h=h-dt*vm; v=v-dt*am;
    k=k+1; hs(k)=h; vs(k)=v;
end
speed=interp1(flipud(hs(1:k)),flipud(vs(1:k)),height,'linear');
speed(end)=0;
end

function a=acceleration(h,v,level,Airbrake,CdLookup)
altitudeMSL=Airbrake.LaunchAltitudeMSL+h;
[rho,~,soundSpeed]=rocketPlantAtmosphere(altitudeMSL);
g=9.80665*(6371000/(6371000+altitudeMSL))^2;
if isfield(CdLookup,'Mode') && isfield(CdLookup,'Samples')
    % Incremental airbrake data: nominal coast drag plus the deployment increment.
    cd=rocketPlantInterpolate(Airbrake.NominalMach,Airbrake.NominalCdCoast,abs(v)/soundSpeed) ...
        +rocketPlantCdLookup(abs(v),level,CdLookup,soundSpeed);
else
    % Absolute grids already contain the level-zero drag.
    cd=rocketPlantCdLookup(abs(v),level,CdLookup,soundSpeed);
end
a=-g-0.5*rho*cd*Airbrake.ReferenceArea/Airbrake.DryMass*v*abs(v);
end
