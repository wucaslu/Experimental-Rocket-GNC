function [aN,alphaB,dbg,cdInfo] = rocketPlantLoads(x,t,g,Rocket,Weather,gustNED,cdCommand,cdOverrideEnabled)
%ROCKETPLANTLOADS Translational and rotational truth, including constraints.
% States translate a fixed body reference O; the instantaneous CM changes
% with propellant depletion. Coupled fixed-origin variable-mass equations
% include CM velocity/acceleration, parallel-axis inertia and exhaust flux.
% NozzleGyration is the existing approximate tensor about fixed O [m^2].
% Nose, fins and tail supply separate Barrowman forces and moments.
% AngularDamping is optional residual dimensional damping [Nm s].
% Chute forces use attachment air velocity and smooth finite inflation;
% their deployment changes force continuously and never resets velocity.
% Optional MainReplacesDrogue and GroundImpactDecel are described below.
% MomentumModel selects the physical derivation or native RocketPy 1.13
% compatibility. IncludeCoriolis enables its local Earth-rotation term.
% Canopy swing is omitted. Centers are constrained to +Z.
% Reference: RocketPy generalized equations and their fixed dry-CM state.
% https://docs.rocketpy.org/en/latest/technical/equations_of_motion_v1.html
% Weather is an explicit
% configuration and gust signal, held during each major integration step.
% Optional absolute body-Cd override is forwarded to the aerodynamic model.
% cdInfo = [nominal;command;enable;effective;bodyScale]; dbg stays 18 elements.
if nargin<5, Weather=[]; end
if nargin<6, gustNED=rocketWeatherGust(t,Weather); end
if nargin<7, cdCommand=0; end
if nargin<8, cdOverrideEnabled=false; end
R=rocketPlantRotation(x(7:10));
w=x(11:13);
hAGL=-x(3);
[windN,rho,pressure,soundSpeed]=rocketWeatherConditions(Rocket.AltitudeMSL+hAGL,Rocket,Weather,gustNED);
[thrust,mass,~,~,~,MassProperties]=rocketPlantProperties(t,Rocket);
vAirB=R.'*(x(4:6)-windN);
[fAero,mAero,aero]=rocketPlantAerodynamics(x,t,Rocket,Weather,gustNED, ...
    cdCommand,cdOverrideEnabled,MassProperties);
mach=norm(vAirB)/soundSpeed;
thrustDirection=Rocket.ThrustDirection/max(norm(Rocket.ThrustDirection),eps);
fThrust=thrust*thrustDirection;
drogueCdS=inflatedCdS(t,x(16),Rocket.DrogueInflationTime,Rocket.DrogueCdS);
mainCdS=inflatedCdS(t,x(17),Rocket.MainInflationTime,Rocket.MainCdS);
% RocketPy switches to parachute descent dynamics. This plant retains 6DOF
% and smoothly removes the small-angle body law as a canopy inflates.
recoveryFraction=0;
if Rocket.DrogueCdS>0
    recoveryFraction=max(recoveryFraction,drogueCdS/Rocket.DrogueCdS);
end
if Rocket.MainCdS>0
    recoveryFraction=max(recoveryFraction,mainCdS/Rocket.MainCdS);
end
bodyAeroFraction=1-min(1,recoveryFraction);
% MainReplacesDrogue=1: the drogue's drag fades out as the main inflates, so
% the main replaces it (RocketPy sets the main's CdS at deployment). The
% body-aero fade above keeps the drogue's own inflation state.
if isfield(Rocket,'MainReplacesDrogue') && Rocket.MainReplacesDrogue==1 && Rocket.MainCdS>0
    drogueCdS=drogueCdS*(1-mainCdS/Rocket.MainCdS);
end
% [nominal Cd; absolute command; enable; effective Cd; active body scale].
% The recovery fade and AeroEnabled switch also scale the axial body drag.
cdInfo=[aero.cdNominal;aero.cdCommand;double(aero.cdOverrideEnabled); ...
    aero.cd;bodyAeroFraction*double(Rocket.AeroEnabled>=0.5)];
forceB=fThrust+bodyAeroFraction*fAero;
momentB=cross(Rocket.ThrustOffset,fThrust)+bodyAeroFraction*mAero- ...
    Rocket.AngularDamping.*w;
vDrogue=vAirB+cross(w,Rocket.DrogueAttachment);
fDrogue=-0.5*rho*drogueCdS*norm(vDrogue)*vDrogue;
vMain=vAirB+cross(w,Rocket.MainAttachment);
fMain=-0.5*rho*mainCdS*norm(vMain)*vMain;
forceB=forceB+fDrogue+fMain;
momentB=momentB+cross(Rocket.DrogueAttachment,fDrogue)+ ...
    cross(Rocket.MainAttachment,fMain);
% All load moments above use FIXED body stations. The coupled formulation
% subtracts the moving CM's force moment without moving those stations or
% using a CM-relative lever arm in their local wind/rotational velocities.
weightB=R.'*[0;0;mass*g];
[accelerationBody,alphaB]=rocketPlantMomentum(w,forceB,momentB,weightB,MassProperties,Rocket);
aN=R*accelerationBody;
phase=x(14);
if isfield(Rocket,'IncludeCoriolis') && Rocket.IncludeCoriolis==1 && ...
        phase>1.5 && phase<4.5
    % RocketPy uses a sidereal day of 86164.1 s. ENU -> local NED.
    earthRate=2*pi/86164.1;
    earthOmegaNED=earthRate*[cos(Rocket.Latitude);0;-sin(Rocket.Latitude)];
    aN=aN-2*cross(earthOmegaNED,x(4:6));
end
% GroundImpactDecel>0 [m/s^2]: from ground contact the body decelerates at
% this constant rate along its velocity until it stops (a rigid-plastic
% crush the IMU sees); its rotation stops with it. rocketPlantStep latches
% LANDED at the stop. 0 keeps the velocity reset at contact (no impulse).
if isfield(Rocket,'GroundImpactDecel') && Rocket.GroundImpactDecel>0 && ...
        phase>1.5 && phase<4.5 && x(3)>=0 && x(6)>0
    speed=norm(x(4:6));
    aN=-Rocket.GroundImpactDecel*x(4:6)/max(speed,eps);
    alphaB=-w*Rocket.GroundImpactDecel/max(speed,0.1);
end
if phase<0.5 || phase>4.5
    aN=zeros(3,1);
    alphaB=zeros(3,1);
elseif phase<1.5
    initial=rocketPlantInitialize(Rocket);
    launchR=rocketPlantRotation(initial(7:10));
    rail=launchR(:,3);
    if isfield(Rocket,'MomentumModel') && Rocket.MomentumModel==1
        % Native udot_rail1 uses axial thrust/drag/gravity, with no moving-CM
        % transport terms or Coriolis while the rail constrains the attitude.
        poweredRailCd=rocketPlantInterpolate(Rocket.AeroMach,Rocket.AeroCdPowered,mach);
        if isfield(Rocket,'AxialDragScale'),poweredRailCd=poweredRailCd*Rocket.AxialDragScale;end
        railDrag=-.5*rho*norm(vAirB)^2*Rocket.ReferenceArea*poweredRailCd*Rocket.AeroEnabled;
        alongAcceleration=max(0,(fThrust(3)+railDrag)/mass+g*rail(3));
    else
        alongAcceleration=dot(aN,rail);
    end
    if dot(x(1:3),rail)<=0 && dot(x(4:6),rail)<=0
        alongAcceleration=max(0,alongAcceleration);
    end
    aN=rail*alongAcceleration;
    alphaB=zeros(3,1);
end
% phase,mass,thrust,groundSpeed,airSpeed,Mach,rho,pressure,drogueCdS,
% mainCdS,AGL,apogeeTime,drogueTime,mainTime,aN(3),norm(alphaB).
dbg=[phase;mass;thrust;norm(x(4:6));norm(vAirB);mach;rho;pressure; ...
    drogueCdS;mainCdS;hAGL;x(15:17);aN;norm(alphaB)];
end

function cdS=inflatedCdS(t,deployTime,inflationTime,fullCdS)
cdS=0;
if deployTime>=0 && t>=deployTime
    s=max(0,min(1,(t-deployTime)/max(inflationTime,eps)));
    cdS=fullCdS*s*s*(3-2*s);
end
end
