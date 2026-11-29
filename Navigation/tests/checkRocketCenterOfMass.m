function report = checkRocketCenterOfMass(outputDirectory)
%CHECKROCKETCENTEROFMASS Check burn-dependent geometry and body-reference dynamics.
% Input: optional outputDirectory for the JSON report.
% Output: report with independent analytic and finite-difference checks.
% Tests do not open, edit or simulate a Simulink model. Mass-weighted centers,
% parallel-axis inertia and closed rigid-body equations supply the references;
% the moving-center implementation is not used to construct expected values.
if nargin<1 || isempty(outputDirectory), outputDirectory=''; end
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath));
addpath(fullfile(navigationDirectory,'functions','aux_Rocket'));
addpath(fullfile(navigationDirectory,'functions','aux_Motor'));
addpath(fullfile(navigationDirectory,'settings'));
Rocket=loadSettings(navigationDirectory);
names={'componentAndAssembledGeometry','centerAndInertiaDerivatives', ...
    'wetAndDryCenters','constantMassEccentricReferenceDynamics', ...
    'thrustLeverArmAtChangingCenter','axialVariableMassMomentumBalance', ...
    'fixedSurfacePositionsAndStaticMargin', ...
    'zeroOffsetLegacyReduction','invalidCenterPositions'};
checks={@() checkGeometry(Rocket),@() checkDerivatives(Rocket), ...
    @() checkEndpoints(Rocket),@() checkRigidBody(Rocket), ...
    @() checkThrustLever(Rocket),@() checkAxialMomentum(Rocket), ...
    @() checkAerodynamics(Rocket), ...
    @() checkZeroOffset(Rocket),@() checkValidation(Rocket)};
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
    writelines(string(jsonencode(report,PrettyPrint=true)), ...
        fullfile(outputDirectory,'rocket-center-of-mass-checks.json'));
end
assert(report.Passed,'RocketCenterCheck:Failed', ...
    'Center-of-mass checks failed: %s.', ...
    strjoin({results(~[results.Passed]).Name},', '));
end

function Rocket=loadSettings(navigationDirectory)
Rocket=struct();
run(fullfile(navigationDirectory,'settings','rocketPlantSettings.m'));
% Preserve independent physical-conservation expectations. Native RocketPy
% compatibility is checked separately against its executable equations.
Rocket.MomentumModel=0;
Rocket.IncludeCoriolis=0;
end

function [source,P]=motorFixture()
source=[0,0;0.3,100;1.1,80;2,0];
P=struct('DryMass',2,'DryInertia',[0.12;0.12;0.015], ...
    'FuelInitialMass',1.2,'FuelResidualMass',0.2, ...
    'OxidizerInitialMass',2.5,'OxidizerResidualMass',0.3, ...
    'FuelInitialInertia',[0.04;0.04;0.005], ...
    'FuelResidualInertia',[0.006;0.006;0.0008], ...
    'OxidizerInitialInertia',[0.09;0.09;0.009], ...
    'OxidizerResidualInertia',[0.01;0.01;0.001], ...
    'DryCenterOfMassZ',-0.6,'FuelInitialCenterOfMassZ',-0.4, ...
    'FuelResidualCenterOfMassZ',-0.25, ...
    'OxidizerInitialCenterOfMassZ',-0.05, ...
    'OxidizerResidualCenterOfMassZ',0.12);
end

function [R,source,P]=plantFixture(R,measured)
if nargin<2, measured=false; end
[source,P]=motorFixture();
if measured
    source=table(source(:,1),source(:,2),[1.2;1.0;0.4;0.2], ...
        [2.5;1.7;0.8;0.3], ...
        'VariableNames',{'time_s','thrust_N','fuel_mass_kg','oxidizer_mass_kg'});
end
[curve,type,prepared]=rocketMotorPrepare(source,'hybrid',P);
R.Motor=struct('StaticFire',curve,'Type',type,'Properties',prepared);
R.DryMass=5;
R.DryInertia=[1.7;1.8;0.07];
R.DryCenterOfMassZ=0.3;
R.IgnitionTime=0;
R.AeroEnabled=0;
R.AngularDamping=zeros(3,1);
R.WindNED=zeros(size(R.WindNED));
R.DrogueCdS=0;
R.MainCdS=0;
end

function [q,qdot,qddot]=independentFractions(time,source,P)
if istable(source)
    times=source.time_s;
    masses=[source.fuel_mass_kg,source.oxidizer_mass_kg];
    initial=[P.FuelInitialMass,P.OxidizerInitialMass];
    residual=[P.FuelResidualMass,P.OxidizerResidualMass];
    if time<times(1)
        q=ones(2,1); qdot=zeros(2,1); qddot=zeros(2,1); return
    elseif time>=times(end)
        q=zeros(2,1); qdot=zeros(2,1); qddot=zeros(2,1); return
    end
    interval=find(times<=time,1,'last');
    slopes=(masses(interval+1,:)-masses(interval,:))/ ...
        (times(interval+1)-times(interval));
    remaining=masses(interval,:)+slopes*(time-times(interval));
    q=((remaining-residual)./(initial-residual)).';
    qdot=(slopes./(initial-residual)).';
    qddot=zeros(2,1);
else
    totalImpulse=sum(diff(source(:,1)).* ...
        (source(1:end-1,2)+source(2:end,2))/2);
    if time<source(1,1)
        q=ones(2,1); qdot=zeros(2,1); qddot=zeros(2,1); return
    elseif time>=source(end,1)
        q=zeros(2,1); qdot=zeros(2,1); qddot=zeros(2,1); return
    end
    impulse=0;
    force=0;
    slope=0;
    for k=1:size(source,1)-1
        duration=source(k+1,1)-source(k,1);
        clipped=min(duration,max(0,time-source(k,1)));
        segmentSlope=(source(k+1,2)-source(k,2))/duration;
        forceAtEnd=source(k,2)+segmentSlope*clipped;
        impulse=impulse+clipped*(source(k,2)+forceAtEnd)/2;
        if time>=source(k,1) && time<source(k+1,1)
            force=forceAtEnd;
            slope=segmentSlope;
        end
    end
    q=(1-impulse/totalImpulse)*ones(2,1);
    qdot=(-force/totalImpulse)*ones(2,1);
    qddot=(-slope/totalImpulse)*ones(2,1);
end
end

function A=independentGeometry(time,source,P,R,includeAirframe)
[q,qd,qdd]=independentFractions(time,source,P);
initial=[P.FuelInitialMass;P.OxidizerInitialMass];
residual=[P.FuelResidualMass;P.OxidizerResidualMass];
initialZ=[P.FuelInitialCenterOfMassZ;P.OxidizerInitialCenterOfMassZ];
residualZ=[P.FuelResidualCenterOfMassZ;P.OxidizerResidualCenterOfMassZ];
initialI=[P.FuelInitialInertia,P.OxidizerInitialInertia];
residualI=[P.FuelResidualInertia,P.OxidizerResidualInertia];
m=[P.DryMass;residual+(initial-residual).*q];
md=[0;(initial-residual).*qd];
mdd=[0;(initial-residual).*qdd];
z=[P.DryCenterOfMassZ;residualZ+(initialZ-residualZ).*q];
zd=[0;(initialZ-residualZ).*qd];
zdd=[0;(initialZ-residualZ).*qdd];
intrinsic=[P.DryInertia,residualI+(initialI-residualI).*q.'];
intrinsicRate=[zeros(3,1),(initialI-residualI).*qd.'];
if includeAirframe
    m=[R.DryMass;m]; md=[0;md]; mdd=[0;mdd];
    z=[R.DryCenterOfMassZ;z]; zd=[0;zd]; zdd=[0;zdd];
    intrinsic=[R.DryInertia,intrinsic];
    intrinsicRate=[zeros(3,1),intrinsicRate];
end
mass=sum(m);
massRate=sum(md);
massAcceleration=sum(mdd);
firstMoment=dot(m,z);
firstMomentRate=dot(md,z)+dot(m,zd);
firstMomentAcceleration=dot(mdd,z)+2*dot(md,zd)+dot(m,zdd);
center=firstMoment/mass;
centerRate=firstMomentRate/mass-firstMoment*massRate/mass^2;
centerAcceleration=firstMomentAcceleration/mass- ...
    2*firstMomentRate*massRate/mass^2- ...
    firstMoment*massAcceleration/mass^2+2*firstMoment*massRate^2/mass^3;
% Compute inertia at O first, then translate once to the assembled center.
atReference=sum(intrinsic,2)+[dot(m,z.^2);dot(m,z.^2);0];
atReferenceRate=sum(intrinsicRate,2)+ ...
    [dot(md,z.^2)+2*dot(m,z.*zd);dot(md,z.^2)+2*dot(m,z.*zd);0];
centerShift=[mass*center^2;mass*center^2;0];
centerShiftRate=[massRate*center^2+2*mass*center*centerRate; ...
    massRate*center^2+2*mass*center*centerRate;0];
A=struct('Mass',mass,'MassRate',massRate,'MassAcceleration',massAcceleration, ...
    'Center',[0;0;center],'CenterRate',[0;0;centerRate], ...
    'CenterAcceleration',[0;0;centerAcceleration], ...
    'Inertia',atReference-centerShift,'InertiaRate',atReferenceRate-centerShiftRate, ...
    'ReferenceInertia',atReference,'ReferenceInertiaRate',atReferenceRate, ...
    'FirstMomentAcceleration',firstMomentAcceleration, ...
    'Masses',m,'MassRates',md,'MassAccelerations',mdd,'CentersZ',z, ...
    'CenterRatesZ',zd,'CenterAccelerationsZ',zdd, ...
    'IntrinsicInertias',intrinsic,'IntrinsicInertiaRates',intrinsicRate);
end

function metrics=checkGeometry(R)
maximumError=0;
for measured=[false,true]
    [R,source,P]=plantFixture(R,measured);
    for time=[-0.2,0.14,0.61,1.53,2.2]
        motorExpected=independentGeometry(time,source,P,R,false);
        [~,mass,I,md,Id,~,G]=rocketMotorModel(time,R.Motor.StaticFire, ...
            R.Motor.Type,R.Motor.Properties);
        motorErrors=[mass-motorExpected.Mass;I-motorExpected.Inertia; ...
            md-motorExpected.MassRate;Id-motorExpected.InertiaRate; ...
            G.CenterOfMass-motorExpected.Center; ...
            G.CenterOfMassRate-motorExpected.CenterRate; ...
            G.CenterOfMassAcceleration-motorExpected.CenterAcceleration; ...
            G.Masses-motorExpected.Masses;G.MassRates-motorExpected.MassRates; ...
            G.MassAccelerations-motorExpected.MassAccelerations; ...
            G.CentersZ-motorExpected.CentersZ; ...
            G.CenterRatesZ-motorExpected.CenterRatesZ; ...
            G.CenterAccelerationsZ-motorExpected.CenterAccelerationsZ; ...
            G.Inertias(:)-motorExpected.IntrinsicInertias(:); ...
            G.InertiaRates(:)-motorExpected.IntrinsicInertiaRates(:)];
        A=independentGeometry(time,source,P,R,true);
        [~,mass,I,md,Id,actual]=rocketPlantProperties(time,R);
        plantErrors=[mass-A.Mass;I-A.Inertia;md-A.MassRate;Id-A.InertiaRate; ...
            actual.CenterOfMass-A.Center;actual.CenterOfMassRate-A.CenterRate; ...
            actual.CenterOfMassAcceleration-A.CenterAcceleration; ...
            actual.MassAcceleration-A.MassAcceleration; ...
            actual.ReferenceInertia-A.ReferenceInertia; ...
            actual.ReferenceInertiaRate-A.ReferenceInertiaRate];
        maximumError=max(maximumError,max(abs([motorErrors;plantErrors])));
    end
end
assert(maximumError<2e-12,'RocketCenterCheck:AnalyticGeometry', ...
    'Mass-weighted centers or parallel-axis inertias disagree with independent references.');
metrics=struct('MaximumAnalyticError',maximumError,'DataModesChecked',2);
end

function metrics=checkDerivatives(R)
errors=zeros(4,1);
h=1e-5;
for measured=[false,true]
    [R,~,~]=plantFixture(R,measured);
    for time=[0.14,0.61,1.53]
        [~,mass,I,md,Id,A]=rocketPlantProperties(time,R);
        [~,massPlus,IPlus,mdPlus,~,plus]=rocketPlantProperties(time+h,R);
        [~,massMinus,IMinus,mdMinus,~,minus]=rocketPlantProperties(time-h,R);
        errors(1)=max(errors(1),abs((massPlus-massMinus)/(2*h)-md));
        errors(2)=max(errors(2),norm((IPlus-IMinus)/(2*h)-Id));
        errors(3)=max(errors(3),norm((plus.CenterOfMass-minus.CenterOfMass)/(2*h)-A.CenterOfMassRate));
        errors(4)=max(errors(4),norm((plus.CenterOfMassRate-minus.CenterOfMassRate)/(2*h)-A.CenterOfMassAcceleration));
        assert(abs((mdPlus-mdMinus)/(2*h)-A.MassAcceleration)<1e-8, ...
            'RocketCenterCheck:MassAcceleration','Mass acceleration disagrees with differentiated mass flow.');
        assert(mass>0 && all(I>0),'RocketCenterCheck:PositiveInertia', ...
            'The fixture has invalid assembled mass or inertia.');
    end
end
assert(max(errors)<2e-8,'RocketCenterCheck:Derivative', ...
    'Analytic mass, inertia or center derivatives fail finite differences away from curve knots.');
metrics=struct('MassRateErrorKgPerSecond',errors(1), ...
    'InertiaRateErrorKgM2PerSecond',errors(2),'CenterRateErrorMps',errors(3), ...
    'CenterAccelerationErrorMps2',errors(4),'DifferenceStepSeconds',h);
end

function metrics=checkEndpoints(R)
[R,source,P]=plantFixture(R);
wet=independentGeometry(-1,source,P,R,true);
dry=independentGeometry(3,source,P,R,true);
[~,~,~,wetMd,wetId,wetActual]=rocketPlantProperties(-1,R);
[~,~,~,dryMd,dryId,dryActual]=rocketPlantProperties(3,R);
assert(norm(wetActual.CenterOfMass-wet.Center)<1e-13 && ...
    norm(dryActual.CenterOfMass-dry.Center)<1e-13 && ...
    norm(wet.Center-dry.Center)>0.01,'RocketCenterCheck:Endpoints', ...
    'Wet/dry center evaluation does not include reservoir residuals and component locations.');
assert(wetMd==0 && dryMd==0 && all(wetId==0) && all(dryId==0) && ...
    all(wetActual.CenterOfMassRate==0) && all(dryActual.CenterOfMassRate==0) && ...
    all(wetActual.CenterOfMassAcceleration==0) && all(dryActual.CenterOfMassAcceleration==0), ...
    'RocketCenterCheck:EndpointRates','Nonburning center or inertia rates must be zero.');
metrics=struct('WetCenterZMetres',wet.Center(3), ...
    'ResidualCenterZMetres',dry.Center(3),'ShiftMetres',dry.Center(3)-wet.Center(3));
end

function x=freeState(R)
x=rocketPlantInitialize(R);
x(1:3)=[1;-2;-1200];
x(4:6)=[12;3;-60];
x(7:10)=[0.1;0.2;-0.3;0.8]/norm([0.1;0.2;-0.3;0.8]);
x(11:13)=zeros(3,1);
x(14)=2;
end

function metrics=checkRigidBody(R)
[R,source,P]=plantFixture(R);
% Evaluate after burnout: a closed rigid body with a nonzero reference-to-CG.
time=3;
A=independentGeometry(time,source,P,R,true);
x=freeState(R);
x(11:13)=[0.7;-0.4;0.3];
rotation=rocketPlantRotation(x(7:10));
g=9.80665;
expectedAlpha=-cross(x(11:13),A.Inertia.*x(11:13))./A.Inertia;
expectedReferenceAcceleration=[0;0;g]-rotation* ...
    (cross(expectedAlpha,A.Center)+cross(x(11:13),cross(x(11:13),A.Center)));
[acceleration,alpha]=rocketPlantLoads(x,time,g,R);
assert(norm(alpha-expectedAlpha)<1e-11 && ...
    norm(acceleration-expectedReferenceAcceleration)<1e-11, ...
    'RocketCenterCheck:EccentricFreefall', ...
    'Reference-origin acceleration or torque-free Euler dynamics are inconsistent with a closed rigid body.');
R.IMUOffset=[0.07;-0.02;0.11];
expectedSpecificForce=cross(expectedAlpha,R.IMUOffset-A.Center)+ ...
    cross(x(11:13),cross(x(11:13),R.IMUOffset-A.Center));
measuredForce=rocketPlantForces(x,time,g,zeros(3,1),R);
assert(norm(measuredForce-expectedSpecificForce)<1e-11, ...
    'RocketCenterCheck:FixedImuReference', ...
    'A fixed body IMU was incorrectly moved with the changing rocket center.');
R.IMUOffset=A.Center;
centerForce=rocketPlantForces(x,time,g,zeros(3,1),R);
assert(norm(centerForce)<1e-11,'RocketCenterCheck:CenterFreefallImu', ...
    'An accelerometer placed at the current center must measure zero in closed-body freefall.');
metrics=struct('ReferenceAccelerationErrorMps2',norm(acceleration-expectedReferenceAcceleration), ...
    'EulerRateErrorRadiansPerSecondSquared',norm(alpha-expectedAlpha), ...
    'ImuSpecificForceErrorMps2',norm(measuredForce-expectedSpecificForce));
end

function metrics=checkThrustLever(R)
[R,source,P]=plantFixture(R);
R.ThrustDirection=[0.16;-0.08;1];
% Axial nozzle position isolates the instantaneous thrust lever from the
% additional off-axis nozzle mass-acceleration angular momentum flux.
R.ThrustOffset=[0;0;-0.7];
x=freeState(R);
maximumError=0;
centers=zeros(2,1);
times=[0.14,1.53];
for k=1:numel(times)
    time=times(k);
    A=independentGeometry(time,source,P,R,true);
    thrust=interp1(source(:,1),source(:,2),time,'linear');
    force=thrust*R.ThrustDirection/norm(R.ThrustDirection);
    expectedAlpha=cross(R.ThrustOffset-A.Center,force)./A.Inertia;
    [~,alpha]=rocketPlantLoads(x,time,9.80665,R);
    maximumError=max(maximumError,norm(alpha-expectedAlpha));
    centers(k)=A.Center(3);
end
assert(maximumError<1e-11 && abs(diff(centers))>0.01, ...
    'RocketCenterCheck:ThrustLever', ...
    'Thrust torque does not use the application point relative to the instantaneous center.');
metrics=struct('MaximumAngularAccelerationError',maximumError,'CentersZMetres',centers);
end

function metrics=checkAxialMomentum(R)
maximumError=0;
maximumCorrection=0;
for measured=[false,true]
    [R,source,P]=plantFixture(R,measured);
    R.ThrustDirection=[0;0;1];
    R.ThrustOffset=[0;0;-0.7];
    x=freeState(R);
    x(7:10)=[0;0;0;1];
    for time=[0.14,0.61,1.53]
        A=independentGeometry(time,source,P,R,true);
        if istable(source)
            thrust=interp1(source.time_s,source.thrust_N,time,'linear');
        else
            thrust=interp1(source(:,1),source(:,2),time,'linear');
        end
        % Open-system axial momentum in fixed body coordinates uses the
        % second derivative of the first mass moment, evaluated directly
        % from individual components rather than the assembled CG rates.
        correction=(A.MassAcceleration*R.ThrustOffset(3)- ...
            A.FirstMomentAcceleration)/A.Mass;
        expectedAcceleration=[0;0;thrust/A.Mass+correction+9.80665];
        [acceleration,alpha]=rocketPlantLoads(x,time,9.80665,R);
        maximumError=max(maximumError,norm(acceleration-expectedAcceleration));
        maximumCorrection=max(maximumCorrection,abs(correction));
        assert(norm(alpha)<1e-12,'RocketCenterCheck:AxialAngularAcceleration', ...
            'Pure axial thrust and axial moving mass generated angular acceleration.');
    end
end
assert(maximumError<1e-11 && maximumCorrection>0.01, ...
    'RocketCenterCheck:AxialOpenSystemMomentum', ...
    'Reference-origin axial acceleration omits or mis-signs first-moment or nozzle mass-flux terms.');
metrics=struct('MaximumReferenceAccelerationErrorMps2',maximumError, ...
    'LargestVariableMassCorrectionMps2',maximumCorrection);
end

function metrics=checkAerodynamics(R)
[R,~,~]=plantFixture(R);
R.AeroEnabled=1;
time=0.61;
x=freeState(R);
x(4:6)=rocketPlantRotation(x(7:10))*[3;-2;80];
x(11:13)=[0.08;-0.02;0.01];
Rzero=zeroCenters(R);
[force,moment,aero]=rocketPlantAerodynamics(x,time,R);
[zeroForce,zeroMoment,zeroAero]=rocketPlantAerodynamics(x,time,Rzero);
[~,~,~,~,~,A]=rocketPlantProperties(time,R);
expectedMargin=(A.CenterOfMass(3)-aero.cpWeighted(3))/(2*R.BodyRadius);
assert(norm(force-zeroForce)<1e-10 && norm(moment-zeroMoment)<1e-10 && ...
    norm(aero.surfaceForce-zeroAero.surfaceForce,'fro')<1e-10 && ...
    norm(aero.surfaceMoment-zeroAero.surfaceMoment,'fro')<1e-10, ...
    'RocketCenterCheck:FixedSurfacePositions', ...
    'Moving mass changed fixed aerodynamic station positions or their velocities about the reference origin.');
assert(abs(aero.staticMargin-expectedMargin)<1e-12 && ...
    abs((aero.staticMargin-zeroAero.staticMargin)-A.CenterOfMass(3)/(2*R.BodyRadius))<1e-12, ...
    'RocketCenterCheck:StaticMargin','Static margin did not use the instantaneous center-to-CP distance.');
metrics=struct('StaticMarginCalibres',aero.staticMargin, ...
    'CenterZMetres',A.CenterOfMass(3),'FixedReferenceForceErrorN',norm(force-zeroForce));
end

function R=zeroCenters(R)
R.DryCenterOfMassZ=0;
names={'DryCenterOfMassZ','FuelInitialCenterOfMassZ','FuelResidualCenterOfMassZ', ...
    'OxidizerInitialCenterOfMassZ','OxidizerResidualCenterOfMassZ'};
for k=1:numel(names), R.Motor.Properties.(names{k})=0; end
end

function metrics=checkZeroOffset(R)
[R,source,~]=plantFixture(R);
R=zeroCenters(R);
% Constant mass isolates the old rigid-body reduction. Burn-dependent mass
% acceleration/exhaust translation terms are intentional in the full model.
P=solidProperties(R.Motor.Properties);
P.FuelInitialMass=0;
P.FuelResidualMass=0;
P.FuelInitialInertia=zeros(3,1);
P.FuelResidualInertia=zeros(3,1);
[curve,type,P]=rocketMotorPrepare(source,'solid',P);
R.Motor=struct('StaticFire',curve,'Type',type,'Properties',P);
time=0.61;
A=struct('Mass',R.DryMass+P.DryMass,'Inertia',R.DryInertia+P.DryInertia, ...
    'MassRate',0,'InertiaRate',zeros(3,1),'Center',zeros(3,1));
x=freeState(R);
x(11:13)=[0.21;-0.14;0.08];
R.ThrustDirection=[0.1;-0.03;1];
R.ThrustOffset=[0.04;0.03;-0.6];
thrust=interp1(source(:,1),source(:,2),time,'linear');
force=thrust*R.ThrustDirection/norm(R.ThrustDirection);
expectedAlpha=(cross(R.ThrustOffset,force)-cross(x(11:13),A.Inertia.*x(11:13))+ ...
    (A.MassRate*R.NozzleGyration-A.InertiaRate).*x(11:13))./A.Inertia;
expectedAcceleration=rocketPlantRotation(x(7:10))*force/A.Mass+[0;0;9.80665];
[acceleration,alpha]=rocketPlantLoads(x,time,9.80665,R);
assert(norm(acceleration-expectedAcceleration)<1e-11 && ...
    norm(alpha-expectedAlpha)<1e-11 && all(A.Center==0), ...
    'RocketCenterCheck:LegacyReduction', ...
    'Coincident centers do not reduce to the previous diagonal fixed-CM equations.');
metrics=struct('LegacyAccelerationErrorMps2',norm(acceleration-expectedAcceleration), ...
    'LegacyAngularAccelerationError',norm(alpha-expectedAlpha));
end

function metrics=checkValidation(R)
[source,P]=motorFixture();
fields={'DryCenterOfMassZ','FuelInitialCenterOfMassZ','FuelResidualCenterOfMassZ', ...
    'OxidizerInitialCenterOfMassZ','OxidizerResidualCenterOfMassZ'};
cases=0;
for k=1:numel(fields)
    for invalid={NaN,Inf,[0;1],1+1i,'-0.4'}
        bad=P;
        bad.(fields{k})=invalid{1};
        rejected=false;
        try
            rocketMotorPrepare(source,'hybrid',bad);
        catch exception
            rejected=strcmp(exception.identifier,'RocketMotor:CenterOfMassPosition');
        end
        assert(rejected,'RocketCenterCheck:InvalidPosition', ...
            'Invalid %s was accepted or failed for the wrong reason.',fields{k});
        cases=cases+1;
    end
end
omitted=rmfield(P,fields);
[~,~,prepared]=rocketMotorPrepare(source,'hybrid',omitted);
for k=1:numel(fields)
    assert(prepared.(fields{k})==0,'RocketCenterCheck:DefaultPosition', ...
        'Omitted motor center positions must default to zero.');
end
bad=P;
bad.FuelResidualMass=bad.FuelInitialMass;
bad.FuelResidualInertia=bad.FuelInitialInertia;
rejected=false;
try
    rocketMotorPrepare(source,'solid',solidProperties(bad));
catch exception
    rejected=strcmp(exception.identifier,'RocketMotor:UnconsumedCenter');
end
assert(rejected,'RocketCenterCheck:UnconsumedCenter', ...
    'An unconsumed reservoir was allowed to change its center during burn.');
badRocket=R;
badRocket.DryCenterOfMassZ=0.025+1i;
complexAirframeRejected=false;
try
    rocketPlantValidateConfig(badRocket);
catch exception
    complexAirframeRejected=strcmp(exception.identifier,'RocketPlant:InvalidParameter') && ...
        contains(exception.message,'DryCenterOfMassZ');
end
assert(complexAirframeRejected,'RocketCenterCheck:ComplexAirframeCenter', ...
    'A complex airframe center was accepted or rejected for an unrelated parameter.');
metrics=struct('InvalidPositionCasesRejected',cases, ...
    'DefaultPositionsChecked',numel(fields), ...
    'ComplexAirframeCenterRejected',complexAirframeRejected);
end

function P=solidProperties(P)
P.OxidizerInitialMass=0;
P.OxidizerResidualMass=0;
P.OxidizerInitialInertia=zeros(3,1);
P.OxidizerResidualInertia=zeros(3,1);
P.OxidizerInitialCenterOfMassZ=0;
P.OxidizerResidualCenterOfMassZ=0;
end
