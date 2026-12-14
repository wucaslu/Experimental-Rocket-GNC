function [analysis,figures,observations]=rocketMonteCarloAnalyze(results,options)
%ROCKETMONTECARLOANALYZE Summarize and plot scalar Monte Carlo flight results.
% [ANALYSIS,FIGURES] = rocketMonteCarloAnalyze(RESULTS,OPTIONS) accepts the
% results table returned by runRocketMonteCarlo. It never runs simulations
% or changes the model, base workspace, random stream or sensor settings.
% OPTIONS is an optional scalar struct. Supported fields:
%   OutputDirectory   Export directory; empty disables file exports.
%   TargetToleranceM  Absolute target tolerance [m], default 10.
%   FigureVisible     'on' (default) or 'off'.
%   MakePlots         true (default); false exports statistics without plots.
%   CdMaximumMach     Optional Cd table upper Mach limit; default NaN.
%   Sampling          pseudorandom (default) or sobol, as in manifest.options.
%   MeanPrecision     Optional struct of metric names and desired 95% half-widths.
%   LandingEllipseSigma  Landing ellipse sizes in standard deviations,
%                     default [1 2 3] (RocketPy's convention).
% ANALYSIS includes convergence by run prefix. ANALYSIS.LandingDispersion
% holds the landing ellipses of the observed landings with finite
% coordinates (see private/rocketLandingEllipses): centre, axes, azimuth,
% Gaussian probability, the share of landings inside, and for pseudorandom
% campaigns the small-sample prediction ellipse. OBSERVATIONS gives the
% eligible values by row for paired and independent-replicate comparisons.
% FIGURES contains the two
% figure handles. Exports include PNG/PDF/FIG charts and CSV/MAT/JSON data.
% Apogee statistics include only observed finite peaks from completed or
% censored flights. Landing statistics require an observed landing. Failed
% flights and missing metrics are never replaced with zero. Sample variance
% uses N-1, empirical variance N; both describe the sampled population.
% Mean confidence limits use Student's t and are undefined for N < 2.
% Quantiles use linear interpolation at 1+(N-1)*p (including the endpoints).
% Event frequencies are nonexclusive: attempted runs are the denominator,
% except target events, which use observed finite apogees. Missing counts
% are reported separately. Illustrative uncertainty assumptions determine
% these frequencies; they are not established operational probabilities.
% MPC solver statistics use MaxMPCIterations, MaxMPCKKTResidual and
% MaxMPCConstraintViolation when available. MPC update/failure events use
% MPCUpdates and MPCFailures; historical tables without these fields retain
% unknown event counts and empty solver statistics, rather than false zeros.
if nargin<2,options=struct();end
assert(istable(results),'RocketMonteCarlo:Results','Results must be a table.');
assert(isstruct(options) && isscalar(options),'RocketMonteCarlo:Options', ...
    'Options must be a scalar struct.');
directory=option(options,'OutputDirectory','');
visible=validatestring(option(options,'FigureVisible','on'),{'on','off'});
makePlots=option(options,'MakePlots',true);
assert((islogical(makePlots) || isnumeric(makePlots)) && isscalar(makePlots) ...
    && isreal(makePlots) && isfinite(makePlots) && ismember(makePlots,[0 1]), ...
    'RocketMonteCarlo:MakePlots','MakePlots must be a scalar logical flag.');
tolerance=option(options,'TargetToleranceM',10);
machLimit=option(options,'CdMaximumMach',NaN);
validateattributes(tolerance,{'numeric'},{'scalar','real','finite','nonnegative'});
ellipseSigma=option(options,'LandingEllipseSigma',[1 2 3]);
validateattributes(ellipseSigma,{'numeric'},{'vector','real','finite','positive'});
ellipseSigma=unique(double(ellipseSigma(:)));
validateattributes(machLimit,{'numeric'},{'scalar','real'});
assert(isnan(machLimit) || (isfinite(machLimit) && machLimit>0), ...
    'RocketMonteCarlo:MachLimit','CdMaximumMach must be positive or NaN.');
assert((ischar(directory) && (isrow(directory) || isempty(directory))) || ...
    (isstring(directory) && isscalar(directory)), ...
    'RocketMonteCarlo:Directory','OutputDirectory must be a text scalar.');
directory=char(directory); n=height(results);
metadata=results.Properties.UserData;
sampling=string(option(options,'Sampling','pseudorandom'));
if isstruct(metadata) && isscalar(metadata) && isfield(metadata,'Sampling')
    assert(~isfield(options,'Sampling') || isequal(sampling,string(metadata.Sampling)), ...
        'RocketMC:Sampling','Sampling disagrees with campaign metadata.');
    sampling=string(metadata.Sampling);
end
assert(isscalar(sampling) && ismember(sampling,["pseudorandom","sobol"]), ...
    'RocketMC:Sampling','Unknown sampling design.');
iid=sampling=="pseudorandom";
order=(1:n)';
if ismember('RunId',results.Properties.VariableNames)
    ids=column(results,'RunId');
    assert(all(isfinite(ids) & ids>0 & ids==fix(ids)) && numel(unique(ids))==n, ...
        'RocketMC:RunIds','RunId must contain distinct positive integers.');
    [~,order]=sort(ids);
end
status=repmat("unknown",n,1);
if ismember('Status',results.Properties.VariableNames)
    status=lower(string(results.Status)); status=status(:);
end
completed=status=="completed"; censored=status=="censored";
simulationFailed=status=="failed"; sampleFailed=status=="sample_failed";
failed=simulationFailed | sampleFailed; planned=status=="planned";
successful=completed | censored;
apogee=column(results,'ApogeeAGL');
observedFlag=column(results,'ApogeeObserved');
observed=successful & observedFlag==1 & isfinite(apogee);
target=column(results,'TargetAGL'); error=apogee-target;
error(~observed)=NaN;
landedFlag=column(results,'FlightLanded');
landed=successful & landedFlag==1;
north=column(results,'LandingNorthM'); east=column(results,'LandingEastM');
landingCoordinates=landed & isfinite(north) & isfinite(east);

spec={ 'ApogeeAGL','m',observed; 'ApogeeErrorM','m',observed; ...
    'ApogeeTimeS','model s',observed; 'MaxSpeedMps','m/s',successful; ...
    'MaxMach','1',successful; 'MaxBodyRateRadps','rad/s',successful; ...
    'MaxActuatorPosition','1',successful; 'MaxActuatorRate','1/s',successful; ...
    'PositionRMSEM','m',successful; 'MaxPositionErrorM','m',successful; ...
    'AttitudeRMSEDeg','deg',successful; 'MaxAttitudeErrorDeg','deg',successful; ...
    'PeakNavigationHeightErrorM','m',observed; ...
    'MaxMPCIterations','iterations',successful; ...
    'MaxMPCKKTResidual','1',successful; ...
    'MaxMPCConstraintViolation','1',successful; ...
    'LandingTimeS','model s',landed; 'LandingRangeM','m',landingCoordinates; ...
    'NavigationPeakAGL','m',observed; 'NavigationPeakTimeS','model s',observed; ...
    'ApogeeDetectionTimeS','model s',observed; 'ApogeeDetectionLatencyS','s',observed; ...
    'LoggerApogeeAGL','m',observed; 'LoggerMinusApogeeM','m',observed};
% These are already reduced to one observation per run and phase. Do not
% count individual time samples as independent Monte Carlo realizations.
for phase={'Boost','Coast'}
    for block={'Attitude','Velocity','Position'}
        spec(end+1,:)={[block{1} 'NEES' phase{1}],'1',successful}; %#ok<AGROW>
        spec(end+1,:)={[block{1} 'Coverage95' phase{1}],'1',successful}; %#ok<AGROW>
    end
end
observations=table();
for k=1:size(spec,1)
    values=column(results,spec{k,1});
    if strcmp(spec{k,1},'ApogeeErrorM'),values=error;end
    if strcmp(spec{k,1},'LandingRangeM'),values=hypot(north,east);end
    values(~spec{k,3} | ~isfinite(values))=NaN;
    observations.(spec{k,1})=values;
end
[metrics,convergence]=rocketMetricStatistics(observations(order,:),string(spec(:,2)),iid, ...
    option(options,'MeanPrecision',struct()));

events=eventRow("Completed flights",double(completed),n,"attempted runs");
events(end+1)=eventRow("Censored flights",double(censored),n,"attempted runs");
events(end+1)=eventRow("Failed simulations",double(simulationFailed),n,"attempted runs");
events(end+1)=eventRow("Failed uncertainty draws",double(sampleFailed),n,"attempted runs");
events(end+1)=eventRow("Planned / unrun cases",double(planned),n,"attempted runs");
events(end+1)=eventRow("Other / unknown status",double(~successful & ~failed & ~planned),n,"attempted runs");
apogeeEvent=observedFlag;
apogeeEvent(successful & isfinite(observedFlag) & ~observed)=0;
apogeeEvent(~successful)=NaN;
events(end+1)=eventRow("Observed finite apogee",apogeeEvent,n,"attempted runs");
landingEvent=landedFlag; landingEvent(~successful)=NaN;
events(end+1)=eventRow("Observed landing",landingEvent,n,"attempted runs");
eventSpecs={'Guidance active','GuidanceUpdates',0; ...
    'Full deployment','MaxActuatorPosition',1-1e-6; ...
    'Riccati updates used','RiccatiUpdates',0; ...
    'MPC updates used','MPCUpdates',0; ...
    'MPC QP failures','MPCFailures',0; ...
    'Target below predicted envelope','LowTargetUpdates',0; ...
    'Target above predicted envelope','HighTargetUpdates',0; ...
    'Simulation warnings','Warnings',0};
for k=1:size(eventSpecs,1)
    value=column(results,eventSpecs{k,2});
    flag=double(value>eventSpecs{k,3});
    if strcmp(eventSpecs{k,2},'MaxActuatorPosition')
        flag=double(value>=eventSpecs{k,3});
    end
    flag(~successful | ~isfinite(value))=NaN;
    events(end+1)=eventRow(string(eventSpecs{k,1}),flag,n,"attempted runs"); %#ok<AGROW>
end
mach=column(results,'MaxMach'); flag=NaN(n,1);
if isfinite(machLimit)
    usable=successful & isfinite(mach); flag(usable)=double(mach(usable)>machLimit);
end
events(end+1)=eventRow("Exceeded Cd Mach limit",flag,n,"attempted runs");
targetError=error(observed); targetKnown=isfinite(targetError);
flag=double(abs(targetError)<=tolerance); flag(~targetKnown)=NaN;
events(end+1)=eventRow("Target within tolerance",flag,nnz(observed),"observed finite apogees");
flag=double(targetError>tolerance); flag(~targetKnown)=NaN;
events(end+1)=eventRow("Target overshoot beyond tolerance",flag,nnz(observed),"observed finite apogees");
flag=double(targetError < -tolerance); flag(~targetKnown)=NaN;
events(end+1)=eventRow("Target undershoot beyond tolerance",flag,nnz(observed),"observed finite apogees");
events=struct2table(events);
events.KnownFraction=events.Count./events.Known;
events.KnownCI95Lower=NaN(height(events),1);
events.KnownCI95Upper=NaN(height(events),1);
if iid
    valid=events.Known>0;
    m=events.Known(valid); p=events.KnownFraction(valid);
    z=sqrt(2)*erfinv(.95);
    center=(m.*p+z^2/2)./(m+z^2);
    radius=z*sqrt(m.*p.*(1-p)+z^2/4)./(m+z^2);
    events.KnownCI95Lower(valid)=max(0,center-radius);
    events.KnownCI95Upper(valid)=min(1,center+radius);
    events.KnownCI95Lower(events.Count==0 & valid)=0;
    events.KnownCI95Upper(events.Count==events.Known & valid)=1;
end
events.MinPossibleFraction=events.Count./events.Denominator;
events.MaxPossibleFraction=(events.Count+events.Missing)./events.Denominator;
interpretation="Conditional on the chosen uncertainty model; small samples have broad uncertainty. Censored flights have unobserved later events. Event categories overlap.";
if ~iid
    interpretation=interpretation+" One Sobol scramble. Use rocketMonteCarloCompare on independent replicates for mean intervals.";
else
    interpretation=interpretation+" Pointwise 95% intervals use Student t for means, order statistics for quantiles and Wilson scores for known events. Missing outcomes can bias estimates.";
end
summary=struct('AttemptedRuns',n,'CompletedFlights',nnz(completed), ...
    'CensoredFlights',nnz(censored),'FailedFlights',nnz(failed), ...
    'SampleFailures',nnz(sampleFailed),'SimulationFailures',nnz(simulationFailed), ...
    'PlannedRuns',nnz(planned),'OtherStatusRuns',nnz(~successful & ~failed & ~planned), ...
    'ObservedFiniteApogees',nnz(observed),'ObservedLandings',nnz(landed), ...
    'LandingsWithFiniteCoordinates',nnz(landingCoordinates), ...
    'TargetToleranceM',tolerance,'CdMaximumMach',machLimit, ...
    'Sampling',sampling,'Apogee',table2struct(removevars(metrics(1,:),{'Metric','Units'})), ...
    'Interpretation',interpretation);
apogeeSummary=summary.Apogee;
apogeeSummary.Std=apogeeSummary.StandardDeviation;
apogeeSummary.MeanCI95=[apogeeSummary.MeanCI95Lower apogeeSummary.MeanCI95Upper];
[landingSummary,landingEllipses,landingOutline]=rocketLandingEllipses( ...
    north(landingCoordinates),east(landingCoordinates),ellipseSigma,iid);
landingSummary.Missing=n-landingSummary.N;
landing=struct('Summary',landingSummary,'Ellipses',landingEllipses);
analysis=struct('Summary',summary,'Apogee',apogeeSummary, ...
    'RequestedRuns',n,'ObservedApogees',nnz(observed), ...
    'MetricStatistics',metrics,'EventFrequencies',events,'Convergence',convergence, ...
    'LandingDispersion',landing);

figures=gobjects(0,1);
if makePlots
figures=gobjects(2,1);
figures(1)=figure('Name','Monte Carlo apogee and events','Visible',visible, ...
    'Color','w','Position',[100 100 1200 850]);
layout=tiledlayout(figures(1),2,2,'TileSpacing','compact','Padding','compact');
title(layout,sprintf('Monte Carlo: %d attempted runs, %d observed finite apogees',n,nnz(observed)));
ax=nexttile(layout); showHistogram(ax,apogee(observed),'Apogee (m AGL)','Apogee distribution');
if any(observed),xline(ax,mean(apogee(observed)),'--','Mean');end
ax=nexttile(layout); peaks=sort(apogee(observed));
if isempty(peaks),emptyAxes(ax,'No observed finite apogees');
else,stairs(ax,peaks,(1:numel(peaks))/numel(peaks),'LineWidth',1.5);end
xlabel(ax,'Apogee (m AGL)'); ylabel(ax,'Empirical cumulative fraction');
title(ax,'Empirical distribution'); grid(ax,'on'); ylim(ax,[0 1]);
ax=nexttile(layout); showHistogram(ax,error(isfinite(error)),'Apogee minus target (m)','Target error');
if any(isfinite(error)),xline(ax,-tolerance,'--');xline(ax,tolerance,'--');end
ax=nexttile(layout); barh(ax,events.Count);
yticks(ax,1:height(events));
labels=events.Event+" ("+string(events.Count)+"/"+string(events.Denominator)+")";
missing=events.Missing>0;
labels(missing)=labels(missing)+"; unknown "+string(events.Missing(missing));
yticklabels(ax,labels); set(ax,'YDir','reverse','TickLabelInterpreter','none');
xlabel(ax,'Number of runs'); title(ax,'Nonexclusive events; unknown values excluded from counts');
grid(ax,'on'); xlim(ax,[0 max(1,n)*1.1]);

figures(2)=figure('Name','Monte Carlo Navigation and flight overview','Visible',visible, ...
    'Color','w','Position',[140 140 1200 850]);
layout=tiledlayout(figures(2),2,2,'TileSpacing','compact','Padding','compact');
title(layout,'Navigation errors, air-relative Mach and observed landing positions');
ax=nexttile(layout); position=column(results,'PositionRMSEM');
showHistogram(ax,position(successful & isfinite(position)),'Position RMSE (m)','Navigation position');
ax=nexttile(layout); attitude=column(results,'AttitudeRMSEDeg');
showHistogram(ax,attitude(successful & isfinite(attitude)),'Attitude RMSE (deg)','Navigation attitude');
ax=nexttile(layout); showHistogram(ax,mach(successful & isfinite(mach)),'Maximum physical Mach','Flight speed');
if isfinite(machLimit),xline(ax,machLimit,'--','Cd table limit');end
ax=nexttile(layout);
if any(landingCoordinates)
    showLandingEllipses(ax,east(landingCoordinates),north(landingCoordinates), ...
        landingEllipses,landingOutline);
else
    emptyAxes(ax,'No observed landing with finite coordinates');
end
xlabel(ax,'East from launch (m)'); ylabel(ax,'North from launch (m)');
title(ax,sprintf('Observed landings: %d/%d attempts',nnz(landingCoordinates),n)); grid(ax,'on');
end
if ~isempty(directory)
    if ~isfolder(directory),mkdir(directory);end
    names={'monte-carlo-apogee-events','monte-carlo-navigation-flight'};
    for k=1:numel(figures)
        exportgraphics(figures(k),fullfile(directory,[names{k} '.png']),'Resolution',180);
        exportgraphics(figures(k),fullfile(directory,[names{k} '.pdf']),'ContentType','vector');
        savefig(figures(k),fullfile(directory,[names{k} '.fig']));
    end
    writetable(metrics,fullfile(directory,'analysis-metrics.csv'));
    writetable(events,fullfile(directory,'analysis-events.csv'));
    writetable(convergence,fullfile(directory,'analysis-convergence.csv'));
    writetable(landingEllipses,fullfile(directory,'analysis-landing-ellipses.csv'));
    save(fullfile(directory,'analysis.mat'),'analysis');
    serializable=struct('Summary',summary,'Apogee',apogeeSummary, ...
        'RequestedRuns',n,'ObservedApogees',nnz(observed), ...
        'MetricStatistics',table2struct(metrics),'EventFrequencies',table2struct(events), ...
        'Convergence',table2struct(convergence), ...
        'LandingDispersion',struct('Summary',landingSummary, ...
        'Ellipses',{num2cell(table2struct(landingEllipses))}));
    file=fopen(fullfile(directory,'analysis.json'),'w');
    assert(file>=0,'RocketMonteCarlo:Export','Cannot open analysis.json for writing.');
    cleanup=onCleanup(@() fclose(file));
    fprintf(file,'%s\n',jsonencode(serializable,'PrettyPrint',true));
end
end

function value=option(options,name,default)
value=default; if isfield(options,name),value=options.(name);end
end

function value=column(results,name)
value=NaN(height(results),1);
if ismember(name,results.Properties.VariableNames)
    raw=results.(name);
    assert((isnumeric(raw) || islogical(raw)) && isreal(raw) && size(raw,2)==1, ...
        'RocketMonteCarlo:MetricColumn','%s must be a real scalar numeric column.',name);
    value=double(raw);
end
end

function row=eventRow(name,flags,denominator,basis)
known=isfinite(flags); count=nnz(flags(known)>0); fraction=NaN;
if denominator>0 && any(known),fraction=count/denominator;end
row=struct('Event',name,'Count',count,'Denominator',denominator, ...
    'Known',nnz(known),'Missing',denominator-nnz(known), ...
    'FractionOfDenominator',fraction,'DenominatorBasis',basis);
end

function showHistogram(ax,values,label,heading)
if isempty(values),emptyAxes(ax,'No finite observations');
else,histogram(ax,values);end
xlabel(ax,label); ylabel(ax,'Number of runs'); title(ax,heading); grid(ax,'on');
end

function showLandingEllipses(ax,east,north,ellipses,outline)
% Landing points, mean, launch point and the k-sigma ellipses; the
% prediction ellipse of the largest level is dashed when available.
hold(ax,'on');
handles=gobjects(0);
handles(end+1)=scatter(ax,east,north,30,[.25 .25 .25],'filled','MarkerFaceAlpha',.6, ...
    'DisplayName',sprintf('Landings (%d)',numel(east)));
handles(end+1)=plot(ax,0,0,'k^','MarkerFaceColor','k','DisplayName','Launch');
if isfinite(ellipses.CenterEastM(1))
    handles(end+1)=plot(ax,ellipses.CenterEastM(1),ellipses.CenterNorthM(1),'k+', ...
        'MarkerSize',12,'LineWidth',1.5,'DisplayName','Mean');
end
colors=lines(height(ellipses));
for k=1:height(ellipses)
    if isempty(outline{k,1}), continue; end
    label=string(sprintf('%gσ: %.1f %% Gaussian',ellipses.Sigma(k),100*ellipses.GaussianProbability(k)));
    if isfinite(ellipses.InsideCount(k))
        label=label+sprintf(', %d/%d inside',ellipses.InsideCount(k),ellipses.N(k));
    end
    handles(end+1)=plot(ax,outline{k,1}(:,2),outline{k,1}(:,1),'-', ...
        'Color',colors(k,:),'LineWidth',1.4,'DisplayName',label); %#ok<AGROW>
end
last=height(ellipses);
if last>0 && ~isempty(outline{last,2})
    handles(end+1)=plot(ax,outline{last,2}(:,2),outline{last,2}(:,1),'--', ...
        'Color',colors(last,:),'LineWidth',1.2,'DisplayName', ...
        sprintf('%gσ prediction, N = %d',ellipses.Sigma(last),ellipses.N(last)));
end
hold(ax,'off'); axis(ax,'equal');
ax.XLimitMethod='padded'; ax.YLimitMethod='padded';
legend(ax,handles,'Location','southoutside','NumColumns',2,'FontSize',7,'Interpreter','none');
end

function emptyAxes(ax,message)
text(ax,.5,.5,message,'Units','normalized','HorizontalAlignment','center');
end
