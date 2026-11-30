function files = makeImuCalibrationFigures(outputDirectory)
%MAKEIMUCALIBRATIONFIGURES Figures of docs/imu-calibration-procedure.md.
% files = makeImuCalibrationFigures() regenerates the PNG figures of the
% procedure in docs/figures from seeded simulations of the BMI088 model of
% sensorSettings.m ('stressed' profile), using the same tools the procedure
% prescribes (runImuCalibration, runImuAllan, imuCalibrationDesign). The
% results are deterministic. files = makeImuCalibrationFigures(folder)
% writes them elsewhere. Runtime is about a minute.
%
% Figures: positions, dwell-time uncertainty, bench session, residuals,
% estimation errors, Allan deviation, accelerometer nonlinearity, and the
% guarded acceptance decision.
docsDirectory = fileparts(mfilename('fullpath'));
navigationDirectory = fileparts(docsDirectory);
if nargin<1 || isempty(outputDirectory)
    outputDirectory = fullfile(docsDirectory,'figures');
end
if ~isfolder(outputDirectory)
    mkdir(outputDirectory);
end
previousPath = path;
restorePath = onCleanup(@() path(previousPath));
addpath(navigationDirectory,fullfile(navigationDirectory,'functions','aux_Calibration'));
work = tempname;
mkdir(work);
removeWork = onCleanup(@() rmdir(work,'s'));

S = imuLoadSensorSettings('stressed');
latitude = -22;
height = 850;
g0 = 9.80665;
axisLabel = {'x axis','y axis','z axis'};

% Data: one simulated bench session and one 6 h static record.
cal = runImuCalibration('simulate',struct('Verbose',false,'OutputDirectory',work, ...
    'Name','figure','Plot',false,'Latitude',latitude,'Height',height));
benchLog = imuLogRead(cal.Files.SimulatedLog);
allan = runImuAllan('simulate',struct('Verbose',false));

files = struct();
files.Positions = figurePositions();
files.Dwell = figureDwell();
files.Session = figureSession();
files.Residuals = figureResiduals();
files.Errors = figureErrors();
files.Allan = figureAllan();
files.Nonlinearity = figureNonlinearity();
files.Decision = figureDecision();
fprintf('Figures written to %s\n',outputDirectory);

    % ---------------------------------------------------------------------
    function file = figurePositions()
        D = imuCalibrationDesign('twentysix');
        order = sum(abs(round(D.Up*sqrt(3))) > 0,1);      % 1 face, 2 edge, 3 corner
        [fig,c] = newFigure(1100,520);
        t = tiledlayout(fig,3,2,'TileSpacing','compact','Padding','compact');
        ax = nexttile(t,1,[3 1]);
        hold(ax,'on');
        theta = linspace(0,2*pi,181);
        circles = {[cos(theta); sin(theta); 0*theta],[cos(theta); 0*theta; sin(theta)], ...
            [0*theta; cos(theta); sin(theta)]};
        for k = 1:3
            plot3(ax,circles{k}(1,:),circles{k}(2,:),circles{k}(3,:),'Color',c.grid, ...
                'LineWidth',1,'HandleVisibility','off');
        end
        axisNames = {'x','y','z'};
        for k = 1:3
            e = zeros(3,1);
            e(k) = 1;
            for sgn = [-1 1]
                plot3(ax,sgn*[1.08 1.35]*e(1),sgn*[1.08 1.35]*e(2),sgn*[1.08 1.35]*e(3), ...
                    'Color',c.axis,'LineWidth',0.75,'HandleVisibility','off');
            end
            e(k) = 1.35;
            text(ax,e(1)*1.06,e(2)*1.06,e(3)*1.06,['+' axisNames{k}],'Color',c.secondary, ...
                'FontSize',10,'HorizontalAlignment','center');
        end
        names = {'6 faces: 1 g on one axis','12 edges: 0.707 g on two axes', ...
            '8 corners: 0.577 g on three axes'};
        for k = 1:3
            u = D.Up(:,order==k);
            scatter3(ax,u(1,:),u(2,:),u(3,:),70,c.series(k,:),'filled', ...
                'MarkerEdgeColor',c.surface,'LineWidth',1.5,'DisplayName',names{k});
        end
        axis(ax,'equal');
        axis(ax,'off');
        view(ax,128,22);
        ax.SortMethod = 'childorder';                     % markers over the circles
        lg = legend(ax,'Location','south','Box','off','TextColor',c.secondary);
        lg.ItemTokenSize = [12 12];
        title(ax,'Twenty-six positions: specific-force direction (up) in the fixture frame', ...
            'Color',c.primary,'FontWeight','normal','FontSize',11);
        % Small multiples: what each sensor axis sees over the A-B-B-A sequence.
        P = numel(D.Label);
        sequence = [1:P P-1:-1:1];
        F = D.Up(:,sequence);
        for k = 1:3
            ax = nexttile(t,2*k);
            styleAxes(ax,c);
            hold(ax,'on');
            xline(ax,P + 0.5,'Color',c.axis,'LineWidth',0.75,'HandleVisibility','off');
            plot(ax,1:numel(sequence),F(k,:),'-o','Color',c.series(k,:),'LineWidth',1, ...
                'MarkerSize',3.5,'MarkerFaceColor',c.series(k,:),'MarkerEdgeColor',c.surface);
            ylim(ax,[-1.15 1.15]);
            xlim(ax,[0.5 numel(sequence) + 0.5]);
            yticks(ax,[-1 -0.577 0 0.577 1]);
            yticklabels(ax,{'-1','-0.58','0','0.58','1'});
            ylabel(ax,sprintf('%s axis [g]',axisNames{k}),'Color',c.secondary);
            if k == 1
                title(ax,'Input on each axis along the forward + reverse sequence', ...
                    'Color',c.primary,'FontWeight','normal','FontSize',11);
                text(ax,P + 1.5,1.08,'reverse pass','Color',c.muted,'FontSize',9, ...
                    'VerticalAlignment','top');
            end
            if k < 3
                xticklabels(ax,{});
            else
                xlabel(ax,'position in sequence','Color',c.secondary);
            end
        end
        file = saveFigure(fig,'imu-cal-positions.png');
    end

    function file = figureDwell()
        [fig,c] = newFigure(1100,430);
        t = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
        T = logspace(0,3,61);
        sensors = {'Acc','Gyro'};
        scale = [1e6/g0, 180/pi*3600];
        units = {'[\mug]','[deg/h]'};
        unitNames = {'\mug','deg/h'};
        titles = {'Accelerometer x: uncertainty of one dwell mean', ...
            'Gyroscope x: uncertainty of one dwell mean'};
        for k = 1:2
            ax = nexttile(t);
            styleAxes(ax,c);
            hold(ax,'on');
            X = S.(sensors{k});
            white = X.Noise.White.PSD(1)./sqrt(2*T)*scale(k);
            entry = allan.Sensors.(sensors{k});
            plot(ax,T,white,'-','Color',c.series(1,:),'LineWidth',1.5, ...
                'DisplayName','white noise only, PSD/\surd(2T)');
            keep = entry.Tau >= 1 & entry.Tau <= 1000;
            plot(ax,entry.Tau(keep),entry.Adev(1,keep)*scale(k),'-o','Color',c.series(2,:), ...
                'LineWidth',1,'MarkerSize',3.5,'MarkerFaceColor',c.series(2,:), ...
                'MarkerEdgeColor',c.surface,'DisplayName','full noise model, Allan deviation at \tau = T');
            set(ax,'XScale','log','YScale','log');
            xline(ax,30,'Color',c.axis,'LineWidth',0.75,'HandleVisibility','off');
            yl = ylim(ax);
            text(ax,32,yl(2),'30 s dwell','Color',c.muted,'FontSize',9,'VerticalAlignment','top');
            [floorValue,i] = min(entry.Adev(1,keep));
            tauKeep = entry.Tau(keep);
            plot(ax,tauKeep(i),floorValue*scale(k),'o','MarkerSize',6,'MarkerFaceColor', ...
                c.series(2,:),'MarkerEdgeColor',c.surface,'LineWidth',1.5,'HandleVisibility','off');
            text(ax,tauKeep(i)*1.35,floorValue*scale(k)*0.8,sprintf('floor %.3g %s at %.3g s', ...
                floorValue*scale(k),unitNames{k},tauKeep(i)),'Color',c.secondary,'FontSize',9, ...
                'HorizontalAlignment','left','VerticalAlignment','middle', ...
                'BackgroundColor',c.surface,'Margin',1);
            xlabel(ax,'dwell time T [s]','Color',c.secondary);
            ylabel(ax,['standard uncertainty ' units{k}],'Color',c.secondary);
            title(ax,titles{k},'Color',c.primary,'FontWeight','normal','FontSize',11);
            lg = legend(ax,'Location','southwest','Box','off','TextColor',c.secondary);
            lg.ItemTokenSize = [18 12];
        end
        file = saveFigure(fig,'imu-cal-dwell.png');
    end

    function file = figureSession()
        [fig,c] = newFigure(1100,520);
        t = tiledlayout(fig,2,1,'TileSpacing','compact','Padding','compact');
        k = 1:4:numel(benchLog.Time);
        minutes = (benchLog.Time(k) - benchLog.Time(1))/60;
        data = {benchLog.Acc(:,k)/g0, rad2deg(benchLog.Gyro(:,k))};
        names = {'accelerometer [g]','gyroscope [deg/s]'};
        windows = (cal.Positions.Time - benchLog.Time(1))/60;
        for a = 1:2
            ax = nexttile(t);
            styleAxes(ax,c);
            hold(ax,'on');
            y = data{a};
            yl = [min(y,[],'all') max(y,[],'all')];
            yl = yl + [-0.08 0.08]*diff(yl);
            S0 = size(windows,2);
            vertices = [windows(1,:) windows(2,:) windows(2,:) windows(1,:); ...
                yl(1)*ones(1,2*S0) yl(2)*ones(1,2*S0)].';
            patch(ax,'Vertices',vertices,'Faces',reshape(1:4*S0,S0,4),'FaceColor',c.wash, ...
                'EdgeColor','none','DisplayName','detected static interval');
            for j = 1:3
                plot(ax,minutes,y(j,:),'-','Color',c.series(j,:),'LineWidth',0.9, ...
                    'DisplayName',axisLabel{j});
            end
            ylim(ax,yl);
            xlim(ax,[0 minutes(end)]);
            ylabel(ax,names{a},'Color',c.secondary);
            if a == 1
                title(ax,sprintf(['Simulated bench session: 26 positions forward and reverse, ' ...
                    '%d static intervals detected'],cal.Positions.Count),'Color',c.primary, ...
                    'FontWeight','normal','FontSize',11);
                lg = legend(ax,'Box','off','TextColor',c.secondary);
                lg.Layout.Tile = 'east';
                lg.ItemTokenSize = [18 12];
            else
                xlabel(ax,'time [min]','Color',c.secondary);
            end
        end
        file = saveFigure(fig,'imu-cal-session.png');
    end

    function file = figureResiduals()
        [fig,c] = newFigure(1100,620);
        t = tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');
        P = cal.Positions.Count;
        reverseStart = 26.5;
        panels = {cal.Accelerometer.ResidualMg, cal.Gyroscope.StaticResidualDegPerHour};
        names = {'accelerometer [mg]','gyro, static [deg/h]'};
        for a = 1:2
            ax = nexttile(t);
            styleAxes(ax,c);
            hold(ax,'on');
            yline(ax,0,'Color',c.axis,'LineWidth',0.75,'HandleVisibility','off');
            xline(ax,reverseStart,'Color',c.axis,'LineWidth',0.75,'HandleVisibility','off');
            for j = 1:3
                plot(ax,1:P,panels{a}(j,:),'-o','Color',c.series(j,:),'LineWidth',1, ...
                    'MarkerSize',3.5,'MarkerFaceColor',c.series(j,:),'MarkerEdgeColor',c.surface, ...
                    'DisplayName',axisLabel{j});
            end
            xlim(ax,[0.5 P + 0.5]);
            xticklabels(ax,{});
            ylabel(ax,names{a},'Color',c.secondary);
            if a == 1
                lg = legend(ax,'Box','off','TextColor',c.secondary);
                lg.Layout.Tile = 'east';
                lg.ItemTokenSize = [18 12];
            end
            if a == 1
                title(ax,['Fit residuals per static interval: the slow trend is the bias ' ...
                    'random walk during the session'],'Color',c.primary,'FontWeight','normal', ...
                    'FontSize',11);
                yl = ylim(ax);
                text(ax,reverseStart + 0.5,yl(2),'reverse pass','Color',c.muted,'FontSize',9, ...
                    'VerticalAlignment','top');
            end
        end
        ax = nexttile(t);
        styleAxes(ax,c);
        hold(ax,'on');
        turnResidual = cal.Gyroscope.TurnResidualDeg;
        bar(ax,1.5:1:numel(turnResidual) + 0.5,turnResidual,0.55,'FaceColor',c.series(1,:), ...
            'EdgeColor','none','DisplayName','gyro turn residual');
        xline(ax,reverseStart,'Color',c.axis,'LineWidth',0.75,'HandleVisibility','off');
        xlim(ax,[0.5 P + 0.5]);
        ylabel(ax,'gyro, per turn [deg]','Color',c.secondary);
        xlabel(ax,'static interval (turns between consecutive intervals)','Color',c.secondary);
        file = saveFigure(fig,'imu-cal-residuals.png');
    end

    function file = figureErrors()
        [fig,c] = newFigure(1100,520);
        t = tiledlayout(fig,2,4,'TileSpacing','compact','Padding','compact');
        sensors = {'Accelerometer','Gyroscope'};
        settings = {S.Acc,S.Gyro};
        biasScale = [1/9.80665e-3, 180/pi*3600];
        biasUnit = {'mg','deg/h'};
        for s = 1:2
            r = cal.(sensors{s});
            X = settings{s};
            truthName = {'Acc','Gyro'};
            truth = cal.Truth.(truthName{s});
            quantities = {
                'bias',-truth.BiasError*biasScale(s),2*r.StdBias*biasScale(s),biasUnit{s},{'x','y','z'}
                'scale factor',100*(r.ScaleFactor - X.Error.ScaleFactor),200*r.StdScaleFactor,'%',{'x','y','z'}
                'non-orthogonality',100*(r.NonOrthogonality - X.Error.NonOrthogonality),200*r.StdNonOrthogonality,'%',{'xy','xz','yz'}
                'mounting rotation',rad2deg(r.MountingRotation - X.Error.MountingRotation),2*rad2deg(r.StdMountingRotation),'deg',{'x','y','z'}};
            for q = 1:4
                ax = nexttile(t);
                styleAxes(ax,c);
                hold(ax,'on');
                yline(ax,0,'Color',c.axis,'LineWidth',0.75);
                e = quantities{q,2};
                U = quantities{q,3};
                errorbar(ax,1:3,e,U,'o','Color',c.series(1,:),'LineWidth',1,'CapSize',6, ...
                    'MarkerSize',5,'MarkerFaceColor',c.series(1,:),'MarkerEdgeColor',c.surface);
                limit = max(abs([e(:) + U(:); e(:) - U(:)]))*1.25;
                ylim(ax,[-limit limit]);
                xlim(ax,[0.4 3.6]);
                xticks(ax,1:3);
                xticklabels(ax,quantities{q,5});
                ylabel(ax,sprintf('error [%s]',quantities{q,4}),'Color',c.secondary);
                title(ax,sprintf('%s %s',sensors{s},quantities{q,1}),'Color',c.primary, ...
                    'FontWeight','normal','FontSize',10);
            end
        end
        title(t,['Estimate minus injected error, with the expanded uncertainty U = 2\sigma ' ...
            'that the tools report'],'Color',c.primary,'FontSize',11);
        file = saveFigure(fig,'imu-cal-errors.png');
    end

    function file = figureAllan()
        [fig,c] = newFigure(1100,470);
        t = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
        sensors = {'Gyro','Acc'};
        scale = [180/pi*3600, 1e3/g0];
        units = {'[deg/h]','[mg]'};
        titles = {'Gyroscope Allan deviation (6 h static record)', ...
            'Accelerometer Allan deviation (6 h static record)'};
        for k = 1:2
            ax = nexttile(t);
            styleAxes(ax,c);
            hold(ax,'on');
            entry = allan.Sensors.(sensors{k});
            for j = 1:3
                y = entry.Adev(j,:)*scale(k);
                errorbar(ax,entry.Tau,y,entry.RelativeError.*y,'o','Color',c.series(j,:), ...
                    'LineWidth',0.75,'CapSize',0,'MarkerSize',3.5,'MarkerFaceColor',c.series(j,:), ...
                    'MarkerEdgeColor',c.surface,'DisplayName',axisLabel{j});
                plot(ax,entry.Tau,entry.Fit.Model(j,:)*scale(k),'-','Color',c.series(j,:), ...
                    'LineWidth',1,'HandleVisibility','off');
            end
            datasheet = mean(entry.Settings.AllanN)./sqrt(entry.Tau)*scale(k);
            plot(ax,entry.Tau,datasheet,'-','Color',c.muted,'LineWidth',1, ...
                'DisplayName','datasheet white noise (slope -1/2)');
            set(ax,'XScale','log','YScale','log');
            xlabel(ax,'cluster time \tau [s]','Color',c.secondary);
            ylabel(ax,['Allan deviation ' units{k}],'Color',c.secondary);
            title(ax,titles{k},'Color',c.primary,'FontWeight','normal','FontSize',11);
            f = entry.Fit.Conventional;
            if k == 1
                note = sprintf('ARW %.2f deg/\\surdh   BI %.1f deg/h   RRW %.0f deg/h/\\surdh (x)', ...
                    f.ARW_deg_per_sqrth(1),f.BiasInstability_deg_per_h(1),f.RRW_deg_per_h_per_sqrth(1));
            else
                note = sprintf('VRW %.3f m/s/\\surdh   BI %.2f mg   RW %.1f mg/\\surdh (x)', ...
                    f.VRW_m_per_s_per_sqrth(1),f.BiasInstability_mg(1),f.BiasRandomWalk_mg_per_sqrth(1));
            end
            text(ax,0.03,0.04,note,'Units','normalized','Color',c.secondary,'FontSize',9, ...
                'BackgroundColor',c.surface,'Margin',2);
            if k == 1
                lg = legend(ax,'Box','off','TextColor',c.secondary);
                lg.Layout.Tile = 'south';
                lg.Orientation = 'horizontal';
                lg.ItemTokenSize = [14 12];
            end
        end
        file = saveFigure(fig,'imu-cal-allan.png');
    end

    function file = figureNonlinearity()
        [fig,c] = newFigure(1100,430);
        ax = axes(fig);
        styleAxes(ax,c);
        hold(ax,'on');
        a = linspace(0,24,241);
        bowMg = S.Acc.NLScaleFactor^2*(a*g0).^2/g0*1e3;
        patch(ax,[0 1 1 0],[0 0 1 1]*max(bowMg)*1.12,c.wash,'EdgeColor','none');
        patch(ax,[17 19 19 17],[0 0 1 1]*max(bowMg)*1.12,c.wash,'EdgeColor','none');
        plot(ax,a,bowMg,'-','Color',c.series(1,:),'LineWidth',1.5);
        marks = [1 17];
        values = S.Acc.NLScaleFactor^2*(marks*g0).^2/g0*1e3;
        plot(ax,marks,values,'o','MarkerSize',5,'MarkerFaceColor',c.series(1,:), ...
            'MarkerEdgeColor',c.surface,'LineWidth',1.5);
        text(ax,1.4,values(1) + 6,sprintf('%.2f mg at 1 g',values(1)),'Color',c.primary,'FontSize',9);
        text(ax,16.6,values(2),sprintf('%.0f mg at 17 g',values(2)),'Color',c.primary,'FontSize',9, ...
            'HorizontalAlignment','right');
        top = max(bowMg)*1.12;
        text(ax,1.25,top*0.97,'gravity tumble (\pm1 g)','Color',c.secondary,'FontSize',9, ...
            'HorizontalAlignment','left','VerticalAlignment','top');
        text(ax,18,top*0.97,{'IREC boost','17-19 g'},'Color',c.secondary,'FontSize',9, ...
            'HorizontalAlignment','center','VerticalAlignment','top');
        text(ax,2.5,top*0.62,{'K2 standard uncertainty (simulation, white noise):', ...
            '  1 g tumble, twenty-six positions: 6 %', ...
            '  spin arm 2-20 g + six positions: 0.02 %'},'Color',c.secondary,'FontSize',9);
        xlim(ax,[0 24]);
        ylim(ax,[0 top]);
        xlabel(ax,'specific force on the axis [g]','Color',c.secondary);
        ylabel(ax,'second-order error [mg]','Color',c.secondary);
        title(ax,['Accelerometer second-order error of the BMI088 model (0.5 %FS bow): ' ...
            'invisible at 1 g, large in the boost'],'Color',c.primary,'FontWeight','normal', ...
            'FontSize',11);
        file = saveFigure(fig,'imu-cal-nonlinearity.png');
    end

    function file = figureDecision()
        rows = cal.Acceptance;
        isLimit = ~isnan([rows.U]);
        rows = rows(isLimit);
        limits = zeros(1,numel(rows));
        for r = 1:numel(rows)
            token = regexp(rows(r).Limit,'([\d.]+)','tokens','once');
            limits(r) = str2double(token{1});
        end
        ratio = [rows.Value]./limits;
        u = [rows.U]./limits;
        [fig,c] = newFigure(1100,80 + 52*numel(rows));
        ax = axes(fig);
        styleAxes(ax,c);
        hold(ax,'on');
        n = numel(rows);
        y = n:-1:1;
        xline(ax,1,'Color',c.secondary,'LineWidth',1);
        statusColor = struct('PASS',c.good,'FLAG',c.warning,'FAIL',c.critical);
        for r = 1:n
            color = statusColor.(rows(r).Result);
            plot(ax,ratio(r) + [-1 1]*u(r),[y(r) y(r)],'-','Color',color,'LineWidth',2);
            plot(ax,ratio(r),y(r),'o','MarkerSize',6,'MarkerFaceColor',color, ...
                'MarkerEdgeColor',c.surface,'LineWidth',1.5);
            text(ax,1.17,y(r),sprintf('%s   %s \\pm %s (limit %s)',rows(r).Result, ...
                num2str(rows(r).Value,3),num2str(rows(r).U,2),rows(r).Limit),'Color',c.primary, ...
                'FontSize',9,'VerticalAlignment','middle','BackgroundColor',c.surface,'Margin',1);
        end
        text(ax,1.01,n + 0.7,'limit','Color',c.secondary,'FontSize',9,'HorizontalAlignment','left');
        yticks(ax,1:n);
        yticklabels(ax,fliplr({rows.Check}));
        ylim(ax,[0.4 n + 1]);
        xlim(ax,[0 1.6]);
        xticks(ax,0:0.25:1.25);
        xlabel(ax,'measured value / limit (bar: \pm U, k = 2)','Color',c.secondary);
        ax.YAxis.TickLength = [0 0];
        title(ax,['Guarded acceptance (JCGM 106): PASS if value + U is within the limit, ' ...
            'FAIL if value - U is beyond it, FLAG otherwise'],'Color',c.primary, ...
            'FontWeight','normal','FontSize',11);
        file = saveFigure(fig,'imu-cal-decision.png');
    end

    function file = saveFigure(fig,name)
        file = fullfile(outputDirectory,name);
        exportgraphics(fig,file,'Resolution',150,'BackgroundColor',fig.Color);
        close(fig);
    end
end

%% Local functions
function [fig,c] = newFigure(width,height)
c = colors();
fig = figure('Visible','off','Color',c.surface,'Position',[100 100 width height]);
font = 'Segoe UI';
if ~any(strcmpi(listfonts,font))
    font = 'Helvetica';
end
set(fig,'DefaultAxesFontName',font,'DefaultTextFontName',font,'DefaultLegendFontName',font, ...
    'DefaultAxesFontSize',9.5,'DefaultTextFontSize',9.5,'DefaultLegendFontSize',9);
end

function styleAxes(ax,c)
set(ax,'Color',c.surface,'XColor',c.muted,'YColor',c.muted,'GridColor',c.grid, ...
    'GridAlpha',1,'MinorGridColor',c.grid,'MinorGridAlpha',1,'GridLineStyle','-', ...
    'LineWidth',0.75,'Box','off','TickDir','out','TickLength',[0.006 0.006]);
grid(ax,'on');
ax.XMinorGrid = 'off';
ax.YMinorGrid = 'off';
end

function c = colors()
% Reference palette (dataviz skill, light mode): series slots 1-3 for x, y,
% z (validated: CVD dE 9.2, normal-vision dE 24.0 all pairs), fixed status
% colors, and the chart chrome inks.
hex = @(h) sscanf(h(2:end),'%2x%2x%2x').'/255;
c.series = [hex('#2a78d6'); hex('#eb6834'); hex('#1baf7a')];
c.surface = hex('#fcfcfb');
c.primary = hex('#0b0b0b');
c.secondary = hex('#52514e');
c.muted = hex('#898781');
c.grid = hex('#e1e0d9');
c.axis = hex('#c3c2b7');
c.wash = hex('#f0efec');
c.good = hex('#0ca30c');
c.warning = hex('#fab219');
c.critical = hex('#d03b3b');
end
