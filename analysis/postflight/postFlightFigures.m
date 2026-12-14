function files = postFlightFigures(D, folder, options)
%POSTFLIGHTFIGURES Standard post-flight analysis figures of one flight (PA-15).
% files = postFlightFigures(D, folder) draws the figure set from a
% postFlightData result and writes, in folder:
%   01-trajectory, 02-flight-condition, 03-navigation-errors,
%   03b-navigation-errors-full-flight, 04-bias-and-scale-states,
%   05-consistency, 06-sensors, 07-airbrake, 08-flight-phase, 09-recovery
% as PNG, all of them in post-flight-figures.pdf, and summary.json
% (D.Summary). Times are seconds since ignition; dotted lines mark rail exit,
% burnout, apogee, drogue, main and landing (truth). A figure or panel whose
% logs are missing says so instead of failing.
% options (struct, optional): Visible (false), Resolution (110 dpi),
% Pdf (true). files: cell array of the written paths.

if nargin < 3, options = struct(); end
o = struct('Visible',false,'Resolution',110,'Pdf',true);
for name = fieldnames(options).', o.(name{1}) = options.(name{1}); end
if ~isfolder(folder), mkdir(folder); end
pdf = fullfile(folder,'post-flight-figures.pdf');
if isfile(pdf), delete(pdf); end
files = {};

c.Truth = [0 0 0]; c.Nav = [0 0.447 0.741]; c.Baro = [0.85 0.325 0.098];
c.Gnss = [0.466 0.674 0.188]; c.Rej = [0.85 0 0]; c.Sig = [0.5 0.5 0.5]; c.Eff = [0.6 0.6 0.6];
V = D.Vars; R = V.Rocket; T = D.T; t = D.t; ev = D.Ev; tr = D.Truth; dv = D.Derived;
er = D.Err; lg = D.Logs; sm = D.Summary; H = D.Has; tIgn = R.IgnitionTime;
evNames = {'rail exit','burnout','apogee','drogue','main','landing'};
evTimes = [ev.RailExit ev.Burnout ev.Apogee ev.Drogue ev.Main ev.Landing];
landing = ev.Landing; if ~isfinite(landing), landing = T(end); end
apogee = ev.Apogee; if ~isfinite(apogee), apogee = sm.ApogeeTimeS; end
win = [-5, landing + 5]; asc = [-2, apogee + 15];
fin = @(ax,xl) finish(ax,xl,evNames,evTimes);
[~,kApo] = max(tr.HeightAGL); hT = tr.HeightAGL;
lab = {'x','y','z'}; labN = {'North','East','Down'};

%% 1 Trajectory
f = newFig('01-trajectory',[1500 900],o); tl = tiledlayout(f,2,3,'TileSpacing','compact','Padding','compact');
title(tl,sprintf('1. Trajectory — apogee %.1f m AGL at T+%.2f s, landing %.0f m from the pad at T+%.1f s', ...
    sm.ApogeeHeightAGLM,sm.ApogeeTimeS,sm.LandingRangeM,ev.Landing));
ax = nexttile(tl,[1 2]); hold(ax,'on'); leg = {};
if H.Sensors
    g = dv.GnssNew; plot(ax,T(g),dv.GnssNEU(g,3),'.','Color',c.Gnss,'MarkerSize',3);
    plot(ax,T,dv.HeightBaro,'.','Color',c.Baro,'MarkerSize',1); leg = [leg {'GNSS fixes','barometer (ISA, pad-referenced)'}];
end
plot(ax,T,hT,'Color',c.Truth,'LineWidth',1.6); leg{end+1} = 'truth';
if H.Navigation, plot(ax,T,dv.HeightNav,'--','Color',c.Nav,'LineWidth',1.2); leg{end+1} = 'Navigation'; end
legend(ax,leg,'Location','northeast'); ylabel(ax,'height AGL [m]'); fin(ax,win);
ax = nexttile(tl); hold(ax,'on'); k1 = abs(T - apogee) <= 6;
plot(ax,T(k1),hT(k1),'Color',c.Truth);
if H.Navigation, plot(ax,T(k1),dv.HeightNav(k1),'Color',c.Nav); end
if H.Sensors
    plot(ax,T(k1),dv.HeightBaro(k1),'.','Color',c.Baro,'MarkerSize',4);
    g = k1 & dv.GnssNew; plot(ax,T(g),dv.GnssNEU(g,3),'o','Color',c.Gnss,'MarkerSize',3);
end
if isfield(V,'Airbrake') && V.Airbrake.Enabled, yline(ax,V.Airbrake.TargetApogeeAGL,'--','target','Color',c.Sig); end
ylabel(ax,'height AGL [m]'); title(ax,'around apogee'); fin(ax,apogee + [-6 6]);
ax = nexttile(tl); hold(ax,'on');
if H.Sensors, g = dv.GnssNew; plot(ax,dv.GnssNEU(g,2),dv.GnssNEU(g,1),'.','Color',c.Gnss,'MarkerSize',3); end
plot(ax,tr.PosNED(:,2),tr.PosNED(:,1),'Color',c.Truth,'LineWidth',1.6);
if H.Navigation, plot(ax,D.Nav.PosNEU(:,2),D.Nav.PosNEU(:,1),'--','Color',c.Nav); end
plot(ax,0,0,'k^','MarkerFaceColor','k'); plot(ax,tr.PosNED(end,2),tr.PosNED(end,1),'kv','MarkerFaceColor','y');
plot(ax,tr.PosNED(kApo,2),tr.PosNED(kApo,1),'kp','MarkerFaceColor','w','MarkerSize',9);
axis(ax,'equal'); grid(ax,'on'); xlabel(ax,'East [m]'); ylabel(ax,'North [m]');
title(ax,'ground track (pad ▲, apogee ★, landing ▼)');
ax = nexttile(tl); hold(ax,'on'); inF = T >= -1 & T <= landing + 1;
plot3(ax,tr.PosNED(inF,2),tr.PosNED(inF,1),hT(inF),'Color',c.Truth);
if H.Navigation, plot3(ax,D.Nav.PosNEU(inF,2),D.Nav.PosNEU(inF,1),dv.HeightNav(inF),'Color',c.Nav); end
grid(ax,'on'); view(ax,-35,20); xlabel(ax,'East [m]'); ylabel(ax,'North [m]'); zlabel(ax,'height AGL [m]'); title(ax,'3-D');
ax = nexttile(tl); hold(ax,'on'); leg = {}; lim = [];
if H.Sensors
    g = dv.GnssNew; plot(ax,T(g),dv.GnssNEU(g,3) - hT(g),'.','Color',c.Gnss,'MarkerSize',3);
    plot(ax,T,dv.HeightBaro - hT,'Color',c.Baro); leg = [leg {'GNSS','barometer'}];
    lim = [lim; dv.HeightBaro(T > -2) - hT(T > -2)];
end
if H.Navigation
    plot(ax,T,dv.HeightNav - hT,'Color',c.Nav,'LineWidth',1.4); leg{end+1} = 'Navigation';
    lim = [lim; dv.HeightNav - hT];
end
if isempty(leg), note(ax,'Navigation and sensor logs not available');
else
    ylabel(ax,'height − truth [m]'); legend(ax,leg,'Location','best'); fin(ax,win); ylim(ax,clipLim(lim,99));
end
files = save1(f,folder,o,files);

%% 2 Flight condition (truth)
f = newFig('02-flight-condition',[1500 900],o); tl = tiledlayout(f,3,2,'TileSpacing','compact','Padding','compact');
title(tl,sprintf(['2. Flight condition (truth) — rail exit %.1f m/s at T+%.3f s, max %.0f m/s (Mach %.2f) ' ...
    'at T+%.2f s, max q %.1f kPa'],sm.RailExitSpeedMps,ev.RailExit,sm.MaxSpeedMps,sm.MaxMach, ...
    sm.MaxSpeedTimeS,sm.MaxDynamicPressurePa/1e3));
dbg = tr.Debug;
ax = nexttile(tl); hold(ax,'on'); plot(ax,T,vecnorm(tr.VelNED,2,2),'Color',c.Truth);
plot(ax,T,dv.Airspeed,'--','Color',c.Nav); plot(ax,T,-tr.VelNED(:,3),'Color',c.Baro);
ylabel(ax,'[m/s]'); legend(ax,{'ground speed','airspeed','vertical velocity (up)'},'Location','best'); fin(ax,win);
ax = nexttile(tl); yyaxis(ax,'left'); plot(ax,T,dv.Mach); ylabel(ax,'Mach [-]');
yyaxis(ax,'right'); plot(ax,T,dv.DynamicPressure/1e3); ylabel(ax,'dynamic pressure [kPa]'); fin(ax,asc);
ax = nexttile(tl); hold(ax,'on'); plot(ax,T,dbg(:,3),'Color',c.Truth); ylabel(ax,'thrust [N]');
yyaxis(ax,'right'); plot(ax,T,dbg(:,2)); ylabel(ax,'mass [kg]'); fin(ax,[-1 ev.Burnout + 2]);
ax = nexttile(tl); hold(ax,'on'); leg = {};
if H.TruthSensors, plot(ax,T,tr.SpecificForce(:,3)/9.80665,'Color',c.Truth); leg{end+1} = 'axial specific force (body z)'; end
plot(ax,T,vecnorm(dbg(:,15:17),2,2)/9.80665,'Color',c.Baro); leg{end+1} = 'inertial acceleration |a|';
ylabel(ax,'[g]'); legend(ax,leg,'Location','best'); fin(ax,win);
ax = nexttile(tl); hold(ax,'on'); plot(ax,T,dv.NoseElevation,'Color',c.Truth); plot(ax,T,dv.AngleOfAttack,'Color',c.Baro);
ylabel(ax,'[deg]'); legend(ax,{'nose elevation above horizon','total angle of attack (to apogee)'},'Location','best');
fin(ax,asc); ylim(ax,[0 95]);
ax = nexttile(tl); plot(ax,T,rad2deg(tr.Rate)); ylabel(ax,'body rate [deg/s]');
legend(ax,{'x','y','z (roll)'},'Location','best'); fin(ax,win);
files = save1(f,folder,o,files);

%% 3 Navigation errors with 3-sigma
f = newFig('03-navigation-errors',[1500 950],o); tl = tiledlayout(f,3,3,'TileSpacing','compact','Padding','compact');
if H.Navigation
    title(tl,sprintf(['3. Navigation errors, estimate − truth (attitude in body axes, velocity and position NED), ' ...
        '±3σ from MekfCovariance — at apogee: attitude %.2f°, velocity %.2f m/s, position %.2f m (Down %+.2f m)'], ...
        sm.ApogeeAttitudeErrorDeg,sm.ApogeeVelocityErrorMps,sm.ApogeePositionErrorM,sm.ApogeeDownErrorM));
    blocks = {rad2deg(er.Att),'attitude %s [deg]',lab,180/pi,0; er.Vel,'velocity %s [m/s]',labN,1,3; ...
        er.Pos,'position %s [m]',labN,1,6};
    for b = 1:3
        for i = 1:3
            ax = nexttile(tl,3*(b-1)+i); hold(ax,'on');
            if H.Covariance
                s3 = 3*blocks{b,4}*er.Sigma(:,blocks{b,5}+i);
                fill(ax,[T; flipud(T)],[s3; -flipud(s3)],c.Sig,'FaceAlpha',0.18,'EdgeColor','none');
            end
            plot(ax,T,blocks{b,1}(:,i),'Color',c.Nav);
            ylabel(ax,sprintf(blocks{b,2},blocks{b,3}{i})); fin(ax,asc);
        end
    end
else
    title(tl,'3. Navigation errors'); note(nexttile(tl,[3 3]),'Navigation and truth port logs not available');
end
files = save1(f,folder,o,files);

%% 3b Error magnitudes over the whole flight
f = newFig('03b-navigation-errors-full-flight',[1500 520],o); tl = tiledlayout(f,1,3,'TileSpacing','compact','Padding','compact');
title(tl,'3b. Navigation error magnitudes over the whole flight, with the 3σ radius');
if H.Navigation
    mags = {rad2deg(vecnorm(er.Att,2,2)),'|attitude error| [deg]',1:3,180/pi,[0.1 200]; ...
        vecnorm(er.Vel,2,2),'|velocity error| [m/s]',4:6,1,[1e-2 100]; vecnorm(er.Pos,2,2),'|position error| [m]',7:9,1,[1e-2 100]};
    for b = 1:3
        ax = nexttile(tl); semilogy(ax,T,mags{b,1},'Color',c.Nav); hold(ax,'on'); leg = {'error'};
        if H.Covariance
            semilogy(ax,T,3*mags{b,4}*vecnorm(er.Sigma(:,mags{b,3}),2,2),'--','Color',c.Sig); leg{end+1} = '3σ'; %#ok<AGROW>
        end
        ylabel(ax,mags{b,2}); fin(ax,win); ylim(ax,mags{b,5});
        if b == 3, legend(ax,leg,'Location','best'); end
    end
else
    note(nexttile(tl,[1 3]),'Navigation and truth port logs not available');
end
files = save1(f,folder,o,files);

%% 4 Bias and scale states
f = newFig('04-bias-and-scale-states',[1500 900],o); tl = tiledlayout(f,3,3,'TileSpacing','compact','Padding','compact');
title(tl,['4. Bias and scale states — estimate (±3σ) vs effective sensor error (what the MEKF integrates before its bias, − true, 1 s mean) ' ...
    'and the additive bias alone (PA-02)']);
if H.Navigation && H.Sensors && H.TruthSensors && H.Covariance
    se = D.Sensors; nv = D.Nav; inAsc = T > -2 & T < asc(2);
    for i = 1:3
        ax = nexttile(tl,i); hold(ax,'on');
        plot(ax,T,rad2deg(dv.GyroEffective(:,i)),'Color',c.Eff); plot(ax,T,rad2deg(se.GyroBias(:,i)),':','Color',c.Truth,'LineWidth',1.5);
        plot(ax,T,rad2deg(nv.GyroBias(:,i)),'Color',c.Nav); band(ax,T,rad2deg(nv.GyroBias(:,i)),3*rad2deg(er.Sigma(:,9+i)),c.Nav);
        ylabel(ax,sprintf('gyro bias %s [deg/s]',lab{i})); fin(ax,asc);
        ylim(ax,clipLim(rad2deg([dv.GyroEffective(inAsc,i); nv.GyroBias(:,i)]),99));
        if i == 1, legend(ax,{'effective error','additive bias (truth)','estimate','±3σ'},'Location','best'); end
        ax = nexttile(tl,3+i); hold(ax,'on');
        plot(ax,T,dv.AccelEffective(:,i),'Color',c.Eff); plot(ax,T,se.AccelBias(:,i),':','Color',c.Truth,'LineWidth',1.5);
        plot(ax,T,nv.AccelBias(:,i),'Color',c.Nav); band(ax,T,nv.AccelBias(:,i),3*er.Sigma(:,12+i),c.Nav);
        ylabel(ax,sprintf('accel bias %s [m/s^2]',lab{i})); fin(ax,asc);
        ylim(ax,clipLim([dv.AccelEffective(inAsc,i); nv.AccelBias(:,i)],98));
    end
else
    for i = 1:6, note(nexttile(tl,i),'bias estimates, sensor or covariance logs not available'); end
end
if ~isempty(lg.Baro.X)
    b = lg.Baro.X; TB = lg.Baro.t - tIgn;
    ax = nexttile(tl,7,[1 2]); hold(ax,'on'); s = b(:,1);
    plot(ax,TB,s,'Color',c.Nav); band(ax,TB,s,3*sqrt(max(b(:,2),0)),c.Nav); yline(ax,1,':','ISA');
    ylabel(ax,'barometer scale s [-]'); fin(ax,win); legend(ax,{'s','±3σ'},'Location','best');
    ax = nexttile(tl,9); stairs(ax,TB,b(:,6),'Color',c.Nav); hold(ax,'on'); stairs(ax,TB,b(:,9) + 0.02,'Color',c.Gnss);
    ylim(ax,[-0.1 1.2]); yticks(ax,[0 1]); legend(ax,{'s adapting','GNSS reference fresh'},'Location','best'); fin(ax,win);
else
    note(nexttile(tl,7,[1 3]),'BaroScaleDiagnostics not logged');
end
files = save1(f,folder,o,files);

%% 5 Consistency
f = newFig('05-consistency',[1500 900],o); tl = tiledlayout(f,2,3,'TileSpacing','compact','Padding','compact');
title(tl,['5. Consistency — NEES/dof per block (single-run 95 % band of χ²(3)/3) and innovation NIS ' ...
    'with the gate; rejected updates as red crosses']);
band3 = [0.2158 9.3484]/3;   % chi-square 3 dof, 2.5 % and 97.5 % quantiles, divided by 3
nm = {'attitude','velocity','position'};
for i = 1:3
    ax = nexttile(tl,i);
    if H.Covariance
        semilogy(ax,T,er.Nees(:,i),'Color',c.Nav); hold(ax,'on'); yline(ax,band3,'--','Color',c.Sig); yline(ax,1,':');
        ylabel(ax,sprintf('%s NEES/3 [-]',nm{i})); fin(ax,asc); ylim(ax,[1e-3 1e3]);
    else
        note(ax,'MekfCovariance not logged');
    end
end
if H.Innovations
    g = lg.Gnss.X; att = g(:,1) > 0.5; ok = att & g(:,2) > 0.5; rej = att & ~ok;
    nisPanel(nexttile(tl,4),lg.Gnss.t(ok) - tIgn,g(ok,3),lg.Gnss.t(rej) - tIgn,g(rej,3), ...
        V.Sensor.GPS.Navigation.NISLimit,3,'GNSS NIS (3 dof)',c.Gnss,c.Rej,fin,win, ...
        sprintf('%d accepted, %d rejected',nnz(ok),nnz(rej)));
    b = lg.Baro.X; TB = lg.Baro.t - tIgn; ok = b(:,7) > 0.5; rej = ~ok & TB > -1 & b(:,10) > 0;
    nisPanel(nexttile(tl,5),TB(ok),b(ok,10),TB(rej),b(rej,10),V.MEKF.baro_scale_nis_limit,1, ...
        'barometer NIS (1 dof)',c.Baro,c.Rej,fin,win, ...
        sprintf('%d accepted, %d not accepted after T−1 s',nnz(ok & TB > -1),nnz(rej)));
    m = lg.Mag.X; att = m(:,3) > 0; ok = att & m(:,2) > 0.5; rej = att & ~ok;
    nisPanel(nexttile(tl,6),lg.Mag.t(ok) - tIgn,m(ok,1),lg.Mag.t(rej) - tIgn,m(rej,1),V.MEKF.mag_nis_limit,3, ...
        'magnetometer NIS (3 dof)',c.Nav,c.Rej,fin,win,sprintf('%d accepted, %d rejected',nnz(ok),nnz(rej)));
else
    note(nexttile(tl,4,[1 3]),'innovation logs (gnss_updates, BaroScaleDiagnostics, mag_updates) not available');
end
files = save1(f,folder,o,files);

%% 6 Sensors
f = newFig('06-sensors',[1500 950],o); tl = tiledlayout(f,3,2,'TileSpacing','compact','Padding','compact');
if H.Sensors
    se = D.Sensors;
    title(tl,sprintf('6. Sensor outputs — peak |gyro| %.0f of ±%.0f °/s, peak |accel| %.1f of ±%.0f g', ...
        max(abs(rad2deg(se.Gyro(:)))),rad2deg(V.Sensor.Gyro.UpperLim),max(abs(se.Accel(:)))/9.80665, ...
        V.Sensor.Acc.UpperLim/9.80665));
    ax = nexttile(tl); plot(ax,T,rad2deg(se.Gyro)); ylabel(ax,'gyro [deg/s]'); legend(ax,lab,'Location','best'); fin(ax,win);
    ax = nexttile(tl); plot(ax,T,se.Accel/9.80665); ylabel(ax,'accelerometer [g]'); legend(ax,lab,'Location','best'); fin(ax,win);
    ax = nexttile(tl); hold(ax,'on'); plot(ax,T,se.Pressure/100,'Color',c.Baro); leg = {'measured'};
    if H.TruthSensors
        plot(ax,T,tr.Pressure/100,'--','Color',c.Truth); ylabel(ax,'pressure [hPa]');
        yyaxis(ax,'right'); plot(ax,T,se.Pressure - tr.Pressure,'Color',c.Eff); ylabel(ax,'measured − true [Pa]');
        leg = [leg {'true static','error'}];
    else
        ylabel(ax,'pressure [hPa]');
    end
    legend(ax,leg,'Location','best'); fin(ax,win);
    ax = nexttile(tl); hold(ax,'on'); plot(ax,T,se.Mag*1e6); plot(ax,T,vecnorm(se.Mag,2,2)*1e6,'k'); leg = {'x','y','z','|B| measured'};
    if H.TruthSensors, plot(ax,T,vecnorm(tr.Mag,2,2)*1e6,'k--'); leg{end+1} = '|B| true'; end
    ylabel(ax,'magnetometer [µT]'); legend(ax,leg,'Location','best'); fin(ax,win);
    ax = nexttile(tl); hold(ax,'on'); fx = se.GnssFix;
    stairs(ax,T,fx(:,2),'Color',c.Gnss); stairs(ax,T,min(fx(:,8),63)/63,'Color',c.Rej);
    ylabel(ax,'GNSS valid / reason mask ÷ 63'); yyaxis(ax,'right'); plot(ax,T,fx(:,5:7)); ylabel(ax,'σ N/E/D [m]');
    legend(ax,{'valid','reason bits','σN','σE','σD'},'Location','best'); fin(ax,win);
else
    title(tl,'6. Sensor outputs'); for i = 1:5, note(nexttile(tl),'Sensors port logs not available'); end
end
ax = nexttile(tl,6);
if H.Temperature
    plot(ax,lg.Temperature.t - tIgn,lg.Temperature.X); ylabel(ax,'sensor_temperature log','Interpreter','none'); fin(ax,win);
    thermal = 'unknown';
    if isfield(V.Sensor,'Thermal') && isfield(V.Sensor.Thermal,'Enabled'), thermal = onOff(V.Sensor.Thermal.Enabled); end
    title(ax,sprintf('sensor temperature (Sensor.Thermal %s)',thermal));
else
    note(ax,'sensor_temperature not logged');
end
files = save1(f,folder,o,files);

%% 7 Airbrake
f = newFig('07-airbrake',[1500 800],o); tl = tiledlayout(f,2,2,'TileSpacing','compact','Padding','compact');
if H.Airbrake
    A = sm.Airbrake; ac = lg.Airbrake.X; TA = lg.Airbrake.t - tIgn; ct = D.Control;
    if A.Enabled, state = 'enabled'; else, state = 'DISABLED (Airbrake.Enabled = 0)'; end
    title(tl,sprintf(['7. Airbrake — %s, law mode %d, Rocket.UseCdLookup = %d — target %.0f m, apogee %.1f m (%+.1f m); ' ...
        'travel %.2f, %.1f s deployed, %.1f s fully open'],state,A.ControlLawMode,R.UseCdLookup,A.TargetAGLM, ...
        sm.ApogeeHeightAGLM,A.ApogeeMinusTargetM,A.Travel,A.DeployedS,A.FullOpenS));
    ax = nexttile(tl); hold(ax,'on'); stairs(ax,T,ct.Command,'Color',c.Baro); plot(ax,T,ct.Actuator,'--','Color',c.Nav);
    ylabel(ax,'level [0-1]'); legend(ax,{'command','actuator position'},'Location','best'); fin(ax,asc); ylim(ax,[-0.05 1.05]);
    ax = nexttile(tl); hold(ax,'on'); fc = ac(:,7); fc(fc <= 0 | ~isfinite(fc)) = NaN;
    if any(isfinite(fc))
        plot(ax,TA,fc,'Color',c.Nav); yline(ax,A.TargetAGLM,'--','target'); yline(ax,sm.ApogeeHeightAGLM,':','true apogee');
        ylabel(ax,'predicted apogee [m AGL]'); fin(ax,asc);
    elseif any(ac(:,6) > 0.5)
        note(ax,{'No apogee forecast logged:',sprintf('control law mode %d does not log one.',A.ControlLawMode)});
    else
        note(ax,{'No apogee forecast logged:','the guidance permission gate never opened.'});
    end
    ax = nexttile(tl); hold(ax,'on');
    for i = 1:4, stairs(ax,TA,ac(:,2+i)*0.8 + (i-1)); end
    yticks(ax,(0:3) + 0.4); yticklabels(ax,{'coast','ascent','stop','permission'});
    title(ax,'guidance gates (each 0/1)'); fin(ax,asc); ylim(ax,[-0.2 3.9]);
    ax = nexttile(tl); hold(ax,'on'); plot(ax,TA,ac(:,1),'Color',c.Nav); ylabel(ax,'gate height [m AGL]');
    yyaxis(ax,'right'); plot(ax,TA,ac(:,2)); ylabel(ax,'gate up velocity [m/s]');
    title(ax,'guidance inputs (Navigation estimates)'); fin(ax,asc);
else
    title(tl,'7. Airbrake'); note(nexttile(tl,[2 2]),'AirbrakeControl, Control or Actuator logs not available');
end
files = save1(f,folder,o,files);

%% 8 Flight phase
f = newFig('08-flight-phase',[1500 650],o); tl = tiledlayout(f,1,2,'TileSpacing','compact','Padding','compact');
if H.Phase
    L = sm.PhaseLatencyS; TP = lg.Phase.t - tIgn;
    title(tl,sprintf(['8. Onboard flight phase vs truth — BOOST %+.3f s after liftoff, COAST %+.3f s after burnout ' ...
        '(last thrust sample), DESCENT %+.3f s after apogee'],L.BoostMinusLiftoff,L.CoastMinusBurnout,L.DescentMinusApogee));
    ax = nexttile(tl); hold(ax,'on');
    truth = zeros(size(T)); truth(T >= ev.Liftoff) = 1; truth(T >= ev.Burnout) = 2; truth(T >= apogee) = 3;
    stairs(ax,T,truth,'Color',c.Truth,'LineWidth',2); stairs(ax,TP,lg.Phase.X(:,1),'Color',c.Nav,'LineWidth',1.2);
    yticks(ax,0:3); yticklabels(ax,{'PAD','BOOST','COAST','DESCENT'}); legend(ax,{'truth','FlightPhase'},'Location','southeast');
    fin(ax,[-2 apogee + 5]); ylim(ax,[-0.3 3.3]);
    ax = nexttile(tl); hold(ax,'on'); pf = lg.PhaseFlags.X;
    for i = 1:size(pf,2), stairs(ax,lg.PhaseFlags.t - tIgn,pf(:,i)*0.8 + (i-1)); end
    yticks(ax,(0:5) + 0.4); yticklabels(ax,{'launched','ascent seen','boost seen','coast inferred','descent seen','feedback valid'});
    title(ax,'FlightPhaseFlags (each 0/1)'); fin(ax,[-2 apogee + 5]); ylim(ax,[-0.2 5.9]);
else
    title(tl,'8. Onboard flight phase'); note(nexttile(tl,[1 2]),'FlightPhase logs not available');
end
files = save1(f,folder,o,files);

%% 9 Recovery
f = newFig('09-recovery',[1500 650],o); tl = tiledlayout(f,1,3,'TileSpacing','compact','Padding','compact');
title(tl,sprintf(['9. Recovery — descent %.1f m/s under drogue (analytic %.1f), %.1f m/s under main (analytic %.1f); ' ...
    'main at %.0f m AGL; drift %.0f m from apogee'],sm.DrogueDescentMps,sm.DrogueTerminalMps,sm.MainDescentMps, ...
    sm.MainTerminalMps,interpOrNaN(T,hT,ev.Main),hypot(tr.PosNED(end,1) - tr.PosNED(kApo,1),tr.PosNED(end,2) - tr.PosNED(kApo,2))));
ax = nexttile(tl); hold(ax,'on'); desc = tr.VelNED(:,3); leg = {'truth','analytic terminal velocity'};
plot(ax,T,desc,'Color',c.Truth); plot(ax,T,dv.TerminalVelocity,'--','Color',c.Baro);
if H.Navigation, plot(ax,T,-D.Nav.VelNEU(:,3),'Color',c.Nav); leg{end+1} = 'Navigation'; end
ylabel(ax,'descent rate (down) [m/s]'); legend(ax,leg,'Location','best'); fin(ax,[apogee - 5 landing + 5]);
top = max(desc(T > apogee & T < landing)); if isempty(top) || ~isfinite(top) || top <= 0, top = 10; end
ylim(ax,[-5 1.3*top]);
ax = nexttile(tl); hold(ax,'on'); leg = {};
if H.Sensors, plot(ax,T,dv.HeightBaro - hT,'Color',c.Baro); leg{end+1} = 'barometer'; end
if H.Navigation, plot(ax,T,dv.HeightNav - hT,'Color',c.Nav,'LineWidth',1.4); leg{end+1} = 'Navigation'; end
if isempty(leg), note(ax,'Navigation and sensor logs not available');
else, ylabel(ax,'height − truth [m]'); legend(ax,leg,'Location','best'); title(ax,'height error in descent'); fin(ax,[apogee - 5 landing + 5]); end
ax = nexttile(tl); hold(ax,'on'); kd = T >= apogee & T <= landing; leg = {'truth'};
plot(ax,tr.PosNED(kd,2),tr.PosNED(kd,1),'Color',c.Truth);
if H.Navigation, plot(ax,D.Nav.PosNEU(kd,2),D.Nav.PosNEU(kd,1),'Color',c.Nav); leg{end+1} = 'Navigation'; end
plot(ax,tr.PosNED(kApo,2),tr.PosNED(kApo,1),'kp','MarkerFaceColor','w','MarkerSize',9,'HandleVisibility','off');
plot(ax,tr.PosNED(end,2),tr.PosNED(end,1),'kv','MarkerFaceColor','y','HandleVisibility','off');
grid(ax,'on'); xlabel(ax,'East [m]'); ylabel(ax,'North [m]'); legend(ax,leg,'Location','best');
title(ax,'descent drift (apogee ★, landing ▼), axes not to scale');
files = save1(f,folder,o,files);

%% Summary
summaryFile = fullfile(folder,'summary.json');
writelines(jsonencode(sm,'PrettyPrint',true),summaryFile);
files{end+1} = summaryFile;
if o.Pdf, files{end+1} = pdf; end
end

%% Helpers
function f = newFig(name,sz,o)
f = figure('Visible',onOff(o.Visible),'Color','w','Position',[20 20 sz],'Name',name);
set(f,'defaultAxesFontSize',9,'defaultLineLineWidth',1.1);
end

function files = save1(f,folder,o,files)
png = fullfile(folder,[f.Name '.png']);
exportgraphics(f,png,'Resolution',o.Resolution);
if o.Pdf
    exportgraphics(f,fullfile(folder,'post-flight-figures.pdf'),'ContentType','image', ...
        'Resolution',o.Resolution,'Append',true);
end
files{end+1} = png;
if ~o.Visible, close(f); end
end

function finish(ax,xl,names,times)
grid(ax,'on'); xlim(ax,xl); xlabel(ax,'time since ignition [s]');
yl = ylim(ax);
for k = 1:numel(times)
    if isfinite(times(k)) && times(k) >= xl(1) && times(k) <= xl(2)
        xline(ax,times(k),':','Color',[0.55 0.55 0.55],'HandleVisibility','off', ...
            'Label',names{k},'LabelVerticalAlignment','bottom','FontSize',7);
    end
end
ylim(ax,yl);
end

function band(ax,T,y,b,c)
fill(ax,[T; flipud(T)],[y + b; flipud(y - b)],c,'FaceAlpha',0.15,'EdgeColor','none');
end

function nisPanel(ax,tOk,vOk,tRej,vRej,gate,dof,label,cOk,cRej,fin,win,heading)
hold(ax,'on');
plot(ax,tOk,max(vOk,1e-12),'.','Color',cOk,'MarkerSize',3);
plot(ax,tRej,max(vRej,1e-12),'x','Color',cRej);
yline(ax,gate,'--','gate'); yline(ax,dof,':','dof'); set(ax,'YScale','log');
ylabel(ax,label); fin(ax,win); title(ax,heading);
end

function note(ax,text_)
axis(ax,'off'); text(ax,0.5,0.5,text_,'HorizontalAlignment','center','FontSize',11,'Interpreter','none');
end

function yl = clipLim(v,pct)
% Percentile limits (pct and 100-pct) with a margin, ignoring outliers.
v = sort(v(isfinite(v)));
if isempty(v), yl = [-1 1]; return; end
q = @(p) v(max(1,min(numel(v),round(p/100*numel(v)))));
hi = q(pct); lo = q(100 - pct); m = 0.15*max(hi - lo,eps);
yl = [lo - m, hi + m];
if yl(1) == yl(2), yl = yl + [-1 1]; end
end

function v = interpOrNaN(T,y,t0)
if isfinite(t0), v = interp1(T,y,t0); else, v = NaN; end
end

function s = onOff(b)
if b, s = 'on'; else, s = 'off'; end
end
