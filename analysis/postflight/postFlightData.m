function D = postFlightData(out, vars, modelName)
%POSTFLIGHTDATA Gather and derive the post-flight quantities of one flight (PA-15).
% D = postFlightData(out, vars) reads a Simulink.SimulationOutput of
% NavigationRocketPlant (postFlightSimulate, or any run with the same logs)
% and the run's settings snapshot vars (Rocket, Airbrake, Sensor, MEKF).
% modelName defaults to 'NavigationRocketPlant' (the logged block paths).
%
% Conventions (PA-01, PA-03, PA-07; the same as the model's Performance
% Analysis block):
%   - every error is estimate minus truth;
%   - attitude error = 2*vec(q_true^-1 (x) q_nav), sign-aligned, in body
%     axes: the rotation from the true body to the estimated one, minus the
%     MEKF error state, so its covariance block is P(1:3,1:3);
%   - velocity and position errors are in NED (the covariance frame);
%   - times are seconds since ignition (D.T).
% Truth is required (simulated flights). Every other group is optional:
% D.Has.<group> is false when its logs are missing and the figures say so.
%
% D fields: T, t (model time), Ev (event times since ignition: Liftoff,
% RailExit, Burnout, Apogee, Drogue, Main, Landing), Truth, Sensors, Nav,
% Err (Att, Vel, Pos, Sigma [n x 16], Nees [n x 3] per dof), Logs
% (innovations, phase, airbrake, temperature), Derived (heights, GNSS in
% local metres, flight condition, effective sensor errors), Summary.

if nargin < 3, modelName = 'NavigationRocketPlant'; end
R = vars.Rocket;
D = struct(); D.Vars = vars; D.Has = struct();

%% Truth (RocketPlantState: NED, quaternion scalar-last, phase, event times)
assert(ismember('RocketPlantState',out.who),'PostFlight:NoTruth', ...
    'RocketPlantState is required; flight-data replays are not supported yet (PA-14).');
[t,x] = rowsOf(out.RocketPlantState);
D.t = t; D.T = t - R.IgnitionTime; n = numel(t);
tr.PosNED = x(:,1:3); tr.VelNED = x(:,4:6); tr.Quat = x(:,7:10); tr.Rate = x(:,11:13);
tr.Phase = x(:,14); tr.HeightAGL = -x(:,3);
[~,dbg] = rowsOf(out.RocketPlantDebug); tr.Debug = dbg;
[~,wx] = rowsOf(out.WeatherTruth); tr.Weather = wx;
D.Truth = tr;

%% Events (truth), seconds since ignition
phase = tr.Phase; T = D.T;
ev.Liftoff = firstOf(T(phase >= 1 & T >= 0));
ev.RailExit = firstOf(T(phase >= 2));
ev.Burnout = R.Motor.StaticFire.Time(end);
ev.Apogee = eventTime(x(end,15),R); ev.Drogue = eventTime(x(end,16),R); ev.Main = eventTime(x(end,17),R);
ev.Landing = firstOf(T(phase == 5));
D.Ev = ev;

%% Port logs
ds = []; keys = {};
if ismember('logsout',out.who) && ~isempty(out.logsout)
    ds = out.logsout; keys = cell(ds.numElements,1);
    for k = 1:ds.numElements
        e = ds.getElement(k); keys{k} = sprintf('%s:%d',e.BlockPath.getBlock(1),e.PortIndex);
    end
end
    function v = port(block,p)
        v = [];
        if isempty(ds), return; end
        k = find(strcmp(keys,sprintf('%s/%s:%d',modelName,block,p)),1);
        % Saved flights from before the GNC grouping used root-level paths.
        if isempty(k) && startsWith(block,'GNC/')
            k = find(strcmp(keys,sprintf('%s/%s:%d',modelName,block(5:end),p)),1);
        end
        if isempty(k), return; end
        [tt,v] = rowsOf(ds.getElement(k).Values);
        assert(numel(tt) == n && max(abs(tt - t)) < 1e-9,'PostFlight:TimeBase', ...
            '%s port %d is not on the plant time base.',block,p);
    end
% Truth sensor inputs (Enviroment outputs that feed Sensors in 1, 2, 3, 5)
tr.QuatEnv = port('Enviroment',1); tr.Gyro = port('Enviroment',2); tr.SpecificForce = port('Enviroment',3);
tr.Pressure = port('Enviroment',4); tr.PosNEU = port('Enviroment',5); tr.VelNEU = port('Enviroment',6);
tr.Mag = port('Enviroment',7);
D.Truth = tr;
D.Has.TruthSensors = ~isempty(tr.Gyro) && ~isempty(tr.SpecificForce) && ~isempty(tr.Pressure) && ~isempty(tr.Mag);

se.Gyro = port('Sensors',1); se.Accel = port('Sensors',2); se.Pressure = port('Sensors',3);
se.Mag = port('Sensors',4); se.GnssLla = port('Sensors',5); se.GnssFix = port('Sensors',6);
se.GyroBias = port('Sensors',7); se.AccelBias = port('Sensors',8);
D.Sensors = se;
D.Has.Sensors = ~any(structfun(@isempty,se));

nv.Quat = port('GNC/Navigation',1); nv.VelNEU = port('GNC/Navigation',2); nv.PosNEU = port('GNC/Navigation',3);
nv.GyroBias = port('GNC/Navigation',4); nv.AccelBias = port('GNC/Navigation',5); nv.Launch = port('GNC/Navigation',6);
D.Nav = nv;
D.Has.Navigation = ~any(structfun(@isempty,nv)) && ~isempty(tr.PosNEU) && ~isempty(tr.VelNEU) && ~isempty(tr.QuatEnv);

ct.Command = port('GNC/Control',1); ct.Diagnostics = port('GNC/Control',2); ct.Actuator = port('Actuator',1);
D.Control = ct;

%% To Workspace logs
lg = struct();
lg.Covariance = [];
if ismember('MekfCovariance',out.who)
    Pv = out.get('MekfCovariance'); P = double(Pv.Data);
    if size(P,3) ~= numel(Pv.Time), P = permute(P,[2 3 1]); end
    if numel(Pv.Time) == n && max(abs(double(Pv.Time(:)) - t)) < 1e-9, lg.Covariance = P; end
end
[lg.Gnss.t,lg.Gnss.X] = optionalLog(out,'gnss_updates');          % [request accepted NIS age]
[lg.Baro.t,lg.Baro.X] = optionalLog(out,'BaroScaleDiagnostics');  % 12 rows, see the MEKF block
[lg.Mag.t,lg.Mag.X] = optionalLog(out,'mag_updates');             % [NIS accepted ratio]
[lg.Phase.t,lg.Phase.X] = optionalLog(out,'FlightPhase');
[lg.PhaseFlags.t,lg.PhaseFlags.X] = optionalLog(out,'FlightPhaseFlags');
[lg.Airbrake.t,lg.Airbrake.X] = optionalLog(out,'AirbrakeControl'); % [gates 6; forecast; target; error; command; actuator; Cd flag]
[lg.Temperature.t,lg.Temperature.X] = optionalLog(out,'sensor_temperature');
D.Logs = lg;
D.Has.Covariance = ~isempty(lg.Covariance) && D.Has.Navigation;
D.Has.Innovations = ~isempty(lg.Gnss.X) && ~isempty(lg.Baro.X) && ~isempty(lg.Mag.X);
D.Has.Phase = ~isempty(lg.Phase.X) && ~isempty(lg.PhaseFlags.X);
D.Has.Airbrake = ~isempty(lg.Airbrake.X) && ~isempty(ct.Command) && ~isempty(ct.Actuator);
D.Has.Temperature = ~isempty(lg.Temperature.X);

%% Errors and consistency
er = struct('Att',[],'Vel',[],'Pos',[],'Sigma',[],'Nees',[]);
if D.Has.Navigation
    Dn = [1 1 -1];
    er.Att = zeros(n,3);
    for k = 1:n
        dq = quatMultiply([-tr.QuatEnv(k,1:3).'; tr.QuatEnv(k,4)], nv.Quat(k,:).');
        if dq(4) < 0, dq = -dq; end
        er.Att(k,:) = 2*dq(1:3).';
    end
    er.Vel = (nv.VelNEU - tr.VelNEU).*Dn;
    er.Pos = (nv.PosNEU - tr.PosNEU).*Dn;
    if D.Has.Covariance
        er.Sigma = zeros(n,16); er.Nees = nan(n,3);
        E = [er.Att, er.Vel, er.Pos];
        for k = 1:n
            P = 0.5*(lg.Covariance(:,:,k) + lg.Covariance(:,:,k).');
            er.Sigma(k,:) = sqrt(max(diag(P),0)).';
            for b = 1:3
                idx = 3*b-2:3*b; e = E(k,idx);
                er.Nees(k,b) = e/P(idx,idx)*e.'/3;
            end
        end
    end
end
D.Err = er;

%% Derived quantities
dv = struct();
dv.HeightNav = [];
if D.Has.Navigation, dv.HeightNav = nv.PosNEU(:,3) - R.AltitudeMSL; end
pad = T < -1 & T > -11;
if ~any(pad), pad = T < 0; end
if D.Has.Sensors
    % Barometric height: ISA, referenced to the mean pad pressure.
    isaH = @(p) 44330.77*(1 - (p/101325).^0.190263);
    dv.HeightBaro = isaH(se.Pressure) - isaH(mean(se.Pressure(pad)));
    % GNSS fixes: new valid fixes only, in local metres from the median pad fix.
    valid = se.GnssFix(:,2) > 0.5;
    dv.GnssNew = valid & [true; any(diff(se.GnssLla) ~= 0,2)];
    ref = median(se.GnssLla(pad & valid,:),1);
    a = 6378137; f = 1/298.257223563; e2 = f*(2-f); s2 = sind(ref(1))^2;
    RM = a*(1-e2)/(1-e2*s2)^1.5; RN = a/sqrt(1-e2*s2);
    dv.GnssNEU = [deg2rad(se.GnssLla(:,1)-ref(1))*RM, ...
        deg2rad(se.GnssLla(:,2)-ref(2))*RN*cosd(ref(1)), se.GnssLla(:,3) - ref(3)];
end
if D.Has.TruthSensors && D.Has.Sensors
    % Effective sensor error (PA-02 reference, as in the model's Performance
    % Analysis block): what the MEKF integrates before its bias correction
    % (the onboard calibration correction, then for the gyro the
    % g-sensitivity compensation G*(f - ba) with the logged bias estimate)
    % minus truth, centred 1 s moving mean (the block's mean is trailing).
    gyroSeen = se.Gyro; accSeen = se.Accel;
    if isfield(vars,'NavCalibration') && vars.NavCalibration.Enabled
        for k = 1:n
            [wk,fk] = navCalibrationCorrect(se.Gyro(k,:).',se.Accel(k,:).',zeros(3,1),vars.NavCalibration);
            gyroSeen(k,:) = wk.'; accSeen(k,:) = fk.';
        end
    end
    if isfield(vars,'MEKF') && isfield(vars.MEKF,'gyro_gsens_compensation') && ...
            vars.MEKF.gyro_gsens_compensation && D.Has.Navigation
        gyroSeen = gyroSeen - (accSeen - nv.AccelBias)*vars.MEKF.gyro_gsens_matrix.';
    end
    w = max(1,round(1/median(diff(t))));
    dv.GyroEffective = movmean(gyroSeen - tr.Gyro,w,1);
    dv.AccelEffective = movmean(accSeen - tr.SpecificForce,w,1);
end
% Flight condition from truth: air-relative velocity, nose direction, angle of attack.
vAir = tr.VelNED - wx(:,1:3); dv.Airspeed = vecnorm(vAir,2,2);
dv.Mach = dbg(:,6); dv.Density = dbg(:,7); dv.DynamicPressure = 0.5*dv.Density.*dbg(:,5).^2;
nose = zeros(n,3);
for k = 1:n, nose(k,:) = (quatToDcm(tr.Quat(k,:).')*[0;0;1]).'; end
dv.NoseElevation = asind(-nose(:,3));
dv.AngleOfAttack = acosd(min(1,max(-1,sum(nose.*vAir,2)./max(dv.Airspeed,1e-6))));
dv.AngleOfAttack(dv.Airspeed < 5 | T >= ev.Apogee) = NaN;   % undefined at rest and under canopy
% Terminal velocity under the deployed canopies.
cds = dbg(:,9) + dbg(:,10);
dv.TerminalVelocity = sqrt(2*dbg(:,2)*9.80665./(dv.Density.*cds));
dv.TerminalVelocity(cds <= 0) = NaN;
D.Derived = dv;

%% Summary
[apogeeH,kApo] = max(tr.HeightAGL);
[vmax,kv] = max(vecnorm(tr.VelNED,2,2));
kExit = find(phase >= 2,1);
sm = struct('ApogeeHeightAGLM',apogeeH,'ApogeeTimeS',T(kApo),'Events',ev, ...
    'RailExitSpeedMps',norm(tr.VelNED(kExit,:)),'MaxSpeedMps',vmax,'MaxSpeedTimeS',T(kv), ...
    'MaxMach',max(dv.Mach),'MaxDynamicPressurePa',max(dv.DynamicPressure), ...
    'LandingRangeM',hypot(tr.PosNED(end,1),tr.PosNED(end,2)));
underD = T > ev.Drogue + 3 & T < ev.Main - 0.5; underM = T > ev.Main + 3 & T < ev.Landing - 0.5;
sm.DrogueDescentMps = median(tr.VelNED(underD,3)); sm.DrogueTerminalMps = median(dv.TerminalVelocity(underD));
sm.MainDescentMps = median(tr.VelNED(underM,3)); sm.MainTerminalMps = median(dv.TerminalVelocity(underM));
if D.Has.Navigation
    sm.ApogeeAttitudeErrorDeg = rad2deg(norm(er.Att(kApo,:)));
    sm.ApogeeVelocityErrorMps = norm(er.Vel(kApo,:));
    sm.ApogeePositionErrorM = norm(er.Pos(kApo,:));
    sm.ApogeeDownErrorM = er.Pos(kApo,3);
end
if D.Has.Phase
    tp = lg.Phase.X(:,1); TP = lg.Phase.t - R.IgnitionTime;
    first = @(lv) firstOf(TP(tp >= lv));
    sm.PhaseLatencyS = struct('BoostMinusLiftoff',first(1) - ev.Liftoff, ...
        'CoastMinusBurnout',first(2) - ev.Burnout,'DescentMinusApogee',first(3) - ev.Apogee);
end
if D.Has.Innovations
    g = lg.Gnss.X; m = lg.Mag.X;
    sm.GnssAccepted = nnz(g(:,1) > 0.5 & g(:,2) > 0.5); sm.GnssRejected = nnz(g(:,1) > 0.5 & g(:,2) < 0.5);
    sm.MagAccepted = nnz(m(:,3) > 0 & m(:,2) > 0.5); sm.MagRejected = nnz(m(:,3) > 0 & m(:,2) < 0.5);
    % Mean NIS per degree of freedom of the accepted updates after ignition
    % (1 for a consistent filter; PA-04). Barometer NIS is 1 dof.
    b = lg.Baro.X; flown = @(tt) tt - R.IgnitionTime >= 0;
    okG = g(:,1) > 0.5 & g(:,2) > 0.5 & flown(lg.Gnss.t);
    okM = m(:,3) > 0 & m(:,2) > 0.5 & flown(lg.Mag.t);
    okB = b(:,7) > 0.5 & flown(lg.Baro.t);
    sm.InnovationNisPerDof = struct('Gnss',meanOrNaN(g(okG,3))/3,'Magnetometer',meanOrNaN(m(okM,1))/3, ...
        'Barometer',meanOrNaN(b(okB,10)),'Updates',[nnz(okG) nnz(okM) nnz(okB)]);
end
% Apogee reported four ways, each with its datum and time (PA-16).
flightMask = T >= 0;
if isfinite(ev.Landing), flightMask = flightMask & T <= ev.Landing; end
phT = []; phL = [];
if D.Has.Phase, phT = lg.Phase.t - R.IgnitionTime; phL = lg.Phase.X(:,1); end
sm.Apogee = rocketApogeeReport(T,tr.HeightAGL,dv.HeightNav,wx(:,5),pad,flightMask,phT,phL);
% NEES and 95 % covariance coverage per block and truth phase (PA-04).
if D.Has.Covariance
    windows = struct('Boost',[ev.Liftoff ev.Burnout],'Coast',[ev.Burnout ev.Apogee], ...
        'Descent',[ev.Apogee ev.Landing]);
    sm.Consistency = rocketNavigationConsistency(T,[er.Att er.Vel er.Pos],lg.Covariance,windows);
end
if D.Has.Airbrake
    act = ct.Actuator; dt = median(diff(t));
    sm.Airbrake = struct('Enabled',vars.Airbrake.Enabled,'ControlLawMode',vars.Airbrake.ControlLawMode, ...
        'TargetAGLM',vars.Airbrake.TargetApogeeAGL,'ApogeeMinusTargetM',apogeeH - vars.Airbrake.TargetApogeeAGL, ...
        'Travel',sum(abs(diff(act))),'DeployedS',dt*nnz(act > 0.01),'FullOpenS',dt*nnz(act > 0.999));
end
D.Summary = sm;
end

%% Helpers
function [t,X] = rowsOf(ts)
t = double(ts.Time(:)); d = double(ts.Data); nT = numel(t);
if ndims(d) == 3
    d = reshape(d,[],size(d,3)).';
    if size(d,1) ~= nT, d = d.'; end
elseif size(d,1) ~= nT
    d = d.';
end
X = d;
end

function [t,X] = optionalLog(out,name)
t = []; X = [];
if ismember(name,out.who), [t,X] = rowsOf(out.get(name)); end
end

function v = firstOf(a)
if isempty(a), v = NaN; else, v = a(1); end
end

function v = meanOrNaN(a)
if isempty(a), v = NaN; else, v = mean(a); end
end

function v = eventTime(tAbs,R)
if tAbs < 0, v = NaN; else, v = tAbs - R.IgnitionTime; end
end
