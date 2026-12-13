function [command,info] = rocketAirbrakeCurveCommand(hAGL,vUp,targetAGL,Airbrake)
%ROCKETAIRBRAKECURVECOMMAND Mode 5 airbrake command from the reference curves.
% [command,info] = rocketAirbrakeCurveCommand(hAGL,vUp,targetAGL,Airbrake)
% interpolates the estimated upward speed vUp [m/s] between the closed- and
% open-brake reference curves of Airbrake.Curves (rocketAirbrakeReferenceCurves)
% at the estimated height hAGL [m above launch]:
%   fraction = (vUp - vClosed(h)) / (vOpen(h) - vClosed(h)),
%   command  = fraction clamped to [0,1].
% Below the closed curve even closed brakes fall short (command 0); above
% the open curve even fully open brakes overshoot (command 1). Above the
% target height both curves are zero, so any upward speed opens fully.
% The command is re-evaluated every ControllerPeriod by the Control block,
% so the feedback corrects the nominal-model and linear-interpolation
% errors; the actuator's rate limit is not part of the law.
% info [4x1] = [vClosed; vOpen; unclamped fraction; status], status 1 inside
% the band, 2 below the closed curve, 3 above the open curve.
% Refuses curves built for another target or launch altitude.
% Code-generation compatible; no persistent state.
%#codegen
C=Airbrake.Curves;
assert(abs(C.TargetAGL-targetAGL)<=1e-6*max(1,abs(targetAGL)) && ...
    abs(C.LaunchAltitudeMSL-Airbrake.LaunchAltitudeMSL)<=1e-6, ...
    'Airbrake:StaleReferenceCurves', ...
    'Mode 5 reference curves were built for another target or launch altitude; rebuild them with rocketAirbrakeReferenceCurves.');
n=numel(C.Height);
top=C.Height(n);
vClosed=0;
vOpen=0;
if hAGL<top
    x=max(hAGL,0)/top*(n-1);
    i=min(n-1,floor(x)+1);
    f=x-(i-1);
    vClosed=(1-f)*C.SpeedClosed(i)+f*C.SpeedClosed(i+1);
    vOpen=(1-f)*C.SpeedOpen(i)+f*C.SpeedOpen(i+1);
end
band=vOpen-vClosed;
if band>1e-6
    fraction=(vUp-vClosed)/band;
elseif vUp>vClosed
    fraction=1;
else
    fraction=0;
end
command=min(1,max(0,fraction));
status=1;
if fraction<=0
    status=2;
elseif fraction>=1
    status=3;
end
info=[vClosed;vOpen;fraction;status];
end
