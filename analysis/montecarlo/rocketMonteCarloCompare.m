function report=rocketMonteCarloCompare(folders,mode,changedDraws)
%ROCKETMONTECARLOCOMPARE Compare saved campaign.mat files without simulation.
% rocketMonteCarloCompare([folderA folderB],"paired") gives B minus A.
% The optional third input names deliberately varied top-level Sample fields.
% rocketMonteCarloCompare(folders,"sobol") uses one mean per scramble.
% Require common complete RunId grids. Incomplete metrics are excluded from
% replicate inference rather than changing the integration domain.
if nargin<3, changedDraws=strings(0,1); end
folders=string(folders(:));
mode=string(mode);
changedDraws=string(changedDraws(:));
paired=mode=="paired";
r=numel(folders);
assert(isscalar(mode) && ((paired && r==2) || (mode=="sobol" && r>=2)), ...
    'RocketMC:Design','Use two paired campaigns or at least two Sobol replicates.');
assert(~any(ismember(changedDraws,["RunId","NoiseSeeds","GustPhases"])) && ...
    (paired || isempty(changedDraws)),'RocketMC:ChangedDraws','Invalid draw exceptions.');
seeds=zeros(r,1); replicate=zeros(r,1);
for j=1:r
    path=fullfile(folders(j),'campaign.mat');
    data=load(path,'results','options','nominal');
    o=data.options;
    assert(o.RunSimulations && ((paired && strcmp(o.Sampling,'pseudorandom')) || ...
        (~paired && strcmp(o.Sampling,'sobol'))),'RocketMC:Design', ...
        'Expected simulated campaigns with the requested sampling design.');
    seeds(j)=o.Seed; replicate(j)=o.SobolReplicate;
    results=sortrows(data.results,'RunId');
    if j==1
        n=height(results);
        assert(n>0 && (paired || 2^floor(log2(n))==n),'RocketMC:RunCount', ...
            'Sobol replicates require a positive power of two runs.');
        reference=data;
    end
    assert(isequal(results.RunId,(1:n)'),'RocketMC:RunIds', ...
        'Campaigns must share the complete run grid 1:N.');
    if paired
        saved=load(path,'cases');
        [ids,index]=sort([saved.cases.RunId]);
        assert(isequal(ids,1:n),'RocketMC:RunIds','Manifest run IDs differ from results.');
        samples={saved.cases(index).Sample};
        if j==1
            base=samples;
        else
            assert(seeds(1)==seeds(2),'RocketMC:PairSeed','Different campaign seeds.');
            checkPairs(base,samples,changedDraws,results,reference.results);
        end
    else
        assert(isequaln(design(o),design(reference.options)) && ...
            isequaln(data.nominal,reference.nominal),'RocketMC:ReplicateDesign', ...
            'Replicates need identical nominal variables and sampling settings.');
    end
    [a,~,x]=rocketMonteCarloAnalyze(results,struct('MakePlots',false,'Sampling',o.Sampling));
    if j==1
        units=a.MetricStatistics.Units;
        means=NaN(r,width(x));
        observed=zeros(r,width(x));
        first=x;
    end
    means(j,:)=a.MetricStatistics.Mean';
    observed(j,:)=a.MetricStatistics.N';
end
report=struct('Mode',mode,'Campaigns',folders,'Seeds',seeds,'SobolReplicates',replicate, ...
    'RunsPerCampaign',n,'ChangedDraws',changedDraws);
if paired
    differences=array2table(x{:,:}-first{:,:},'VariableNames',x.Properties.VariableNames);
    [report.Statistics,report.Convergence]=rocketMetricStatistics(differences,units,true);
    report.Interpretation="Second minus first, conditional on both outcomes being observed.";
else
    assert(size(unique([seeds replicate],'rows'),1)==r && ...
        (numel(unique(seeds))==r || all(seeds==seeds(1))), ...
        'RocketMC:ReplicateSeeds','Use unique seeds or a single seed with distinct scrambles.');
    conditional=all(seeds==seeds(1)) || ~o.RandomizeNoiseSeeds;
    report.ConditionalOnNoise=conditional;
    report.Interpretation="Student t across complete replicate means. No inference for incomplete metrics.";
    if conditional
        report.Interpretation=report.Interpretation+" Conditional on shared sensor noise seeds.";
    end
    report.ObservedPerReplicate=array2table(observed,'VariableNames',x.Properties.VariableNames);
    means(:,any(observed~=n,1))=NaN;
    report.ReplicateMeans=array2table(means,'VariableNames',x.Properties.VariableNames);
    precision=struct();
    if isfield(o,'MeanPrecision'), precision=o.MeanPrecision; end
    [stats,trace]=rocketMetricStatistics(report.ReplicateMeans,units,true,precision);
    report.Statistics=stats(:,{'Metric','Units','N','Mean','SEM','MeanHalfWidth95', ...
        'MeanCI95Lower','MeanCI95Upper','RequestedHalfWidth','PrecisionStatus'});
    report.Convergence=removevars(trace,{'P05','Median','P95'});
end
end

function out=design(o)
ignore={'Seed','SobolReplicate','OutputDirectory','FigureVisible','MakePlots','SaveSimulations','NominalVariables', ...
    'LandingEllipseSigma'};
out=rmfield(o,intersect(ignore,fieldnames(o)));
end

function checkPairs(left,right,changed,current,original)
original=sortrows(original,'RunId');
matched=0;
for k=1:numel(left)
    if string(original.Status(k))=="sample_failed" || string(current.Status(k))=="sample_failed"
        continue
    end
    a=left{k}; b=right{k};
    assert(all(isfield(a,{'RunId','NoiseSeeds','GustPhases'})) && ...
        all(isfield(b,{'RunId','NoiseSeeds','GustPhases'})) && a.RunId==k && b.RunId==k && ...
        all(ismember(changed,fieldnames(a))) && all(ismember(changed,fieldnames(b))), ...
        'RocketMC:PairEvidence','Missing or invalid sample evidence at RunId %d.',k);
    if ~isempty(changed)
        a=rmfield(a,cellstr(changed)); b=rmfield(b,cellstr(changed));
    end
    assert(isequaln(a,b),'RocketMC:DrawMismatch','Different common draws at RunId %d.',k);
    matched=matched+1;
end
assert(matched>0,'RocketMC:PairEvidence','No shared sample evidence.');
end
