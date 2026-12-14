function [metrics,trace]=rocketMetricStatistics(observations,units,iid,precision)
% Prefix sizes count attempts, N counts usable observations for each metric.
if nargin<4, precision=struct(); end
assert(isstruct(precision) && isscalar(precision) && ...
    all(ismember(fieldnames(precision),observations.Properties.VariableNames)), ...
    'RocketMC:Precision','MeanPrecision must contain only known metric names.');
target=NaN(width(observations),1);
for name=fieldnames(precision)'
    value=precision.(name{1});
    validateattributes(value,{'numeric'},{'real','finite','scalar','positive'});
    target(strcmp(observations.Properties.VariableNames,name{1}))=value;
end
n=height(observations);
prefixes=unique([2.^(0:floor(log2(max(1,n)))) n]);
if n==0, prefixes=0; end
blocks=cell(numel(prefixes),1);
for j=1:numel(prefixes)
    m=prefixes(j);
    rows=cell(width(observations),1);
    for k=1:width(observations)
        rows{k}=describe(observations{1:m,k},iid);
    end
    metrics=struct2table(vertcat(rows{:}));
    metrics.Metric=string(observations.Properties.VariableNames(:));
    metrics.Units=units;
    metrics.Attempted=repmat(m,height(metrics),1);
    metrics.Missing=m-metrics.N;
    metrics.MeanHalfWidth95=(metrics.MeanCI95Upper-metrics.MeanCI95Lower)/2;
    metrics.RequestedHalfWidth=target;
    metrics.PrecisionStatus=repmat("unspecified",height(metrics),1);
    check=isfinite(target) & isfinite(metrics.MeanHalfWidth95);
    metrics.PrecisionStatus(isfinite(target) & ~check)="unavailable";
    metrics.PrecisionStatus(check)="insufficient";
    metrics.PrecisionStatus(check & metrics.MeanHalfWidth95<=target)="met";
    metrics=movevars(metrics,{'Metric','Units','Attempted','Missing'},'Before',1);
    blocks{j}=metrics(:,{'Metric','Units','Attempted','N','Missing','Mean', ...
        'MeanHalfWidth95','MeanCI95Lower','MeanCI95Upper','RequestedHalfWidth', ...
        'PrecisionStatus','P05','Median','P95'});
end
trace=vertcat(blocks{:});
end

function row=describe(values,iid)
values=values(:); values=sort(values(isfinite(values))); count=numel(values);
row=struct('N',count,'Mean',NaN,'SampleVariance',NaN,'EmpiricalVariance',NaN, ...
    'StandardDeviation',NaN,'SEM',NaN,'MeanCI95Lower',NaN,'MeanCI95Upper',NaN, ...
    'Minimum',NaN,'P025',NaN,'P05',NaN,'P25',NaN,'Median',NaN, ...
    'P75',NaN,'P95',NaN,'P975',NaN,'Maximum',NaN);
row.P05CI95Lower=NaN; row.P05CI95Upper=NaN;
row.MedianCI95Lower=NaN; row.MedianCI95Upper=NaN;
row.P95CI95Lower=NaN; row.P95CI95Upper=NaN;
if count==0,return;end
row.Mean=mean(values); row.EmpiricalVariance=mean((values-row.Mean).^2);
row.Minimum=values(1); row.Maximum=values(end);
probabilities=[.025 .05 .25 .5 .75 .95 .975];
indices=1+(count-1)*probabilities; lower=floor(indices); upper=ceil(indices);
lowValues=reshape(values(lower),1,[]); highValues=reshape(values(upper),1,[]);
q=lowValues+(indices-lower).*(highValues-lowValues);
fields={'P025','P05','P25','Median','P75','P95','P975'};
for k=1:numel(fields),row.(fields{k})=q(k);end
if count<2,return;end
row.SampleVariance=sum((values-row.Mean).^2)/(count-1);
row.StandardDeviation=sqrt(row.SampleVariance);
if ~iid, return; end
% Equal-tail sign-test inversion. Rank 0 or n+1 has no finite bound.
lo=zeros(1,3); hi=(count+1)*ones(1,3);
p=[.05 .5 .95];
while any(hi-lo>1)
    k=floor((hi+lo)/2);
    % P(Binomial(count,p) <= k-1) <= .025 allows rank k.
    ok=betainc(1-p,count-max(1,k)+1,max(1,k))<=.025;
    lo(ok)=k(ok);
    hi(~ok)=k(~ok);
end
padded=[NaN;values;NaN];
row.P05CI95Lower=padded(lo(1)+1);
row.P05CI95Upper=padded(count+2-lo(3));
row.MedianCI95Lower=padded(lo(2)+1);
row.MedianCI95Upper=padded(count+2-lo(2));
row.P95CI95Lower=padded(lo(3)+1);
row.P95CI95Upper=padded(count+2-lo(1));
row.SEM=row.StandardDeviation/sqrt(count);
degrees=count-1; beta=betaincinv(.05,degrees/2,.5);
tCritical=sqrt(degrees*(1/beta-1));
row.MeanCI95Lower=row.Mean-tCritical*row.SEM;
row.MeanCI95Upper=row.Mean+tCritical*row.SEM;
end
