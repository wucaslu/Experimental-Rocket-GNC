classdef testRocketMonteCarloConfidence < matlab.unittest.TestCase
    methods (Test)
        function phaseMetricsAndHistoricalColumns(t)
            r=flights([1 2 3]);
            r.Status(3)="failed";
            r.LoggerMinusApogeeM=[-1;-3;9];
            r.AttitudeNEESCoast=[.6;NaN;4];
            a=analyze(r);
            s=a.MetricStatistics;
            t.verifyEqual(s.Mean(s.Metric=="LoggerMinusApogeeM"),-2)
            t.verifyEqual(s.N(s.Metric=="AttitudeNEESCoast"),1)
            t.verifyEqual(s.N(s.Metric=="PositionCoverage95Boost"),0)
        end

        function precisionByPrefix(t)
            opts=struct('MakePlots',false,'MeanPrecision',struct('ApogeeAGL',1));
            a=rocketMonteCarloAnalyze(flights([0 1 1 1 1 1 1 1]),opts);
            trace=a.Convergence(a.Convergence.Metric=="ApogeeAGL",:);
            t.verifyEqual(trace.PrecisionStatus([1 2 end]),["unavailable";"insufficient";"met"])
            t.verifyEqual(a.MetricStatistics.PrecisionStatus(2),"unspecified")
        end

        function samplingMetadata(t)
            r=flights([1 2]);
            r.Properties.UserData=struct('Sampling',"sobol");
            a=analyze(r);
            t.verifyTrue(isnan(a.Apogee.SEM))
            t.verifyError(@() rocketMonteCarloAnalyze(r,struct('Sampling','pseudorandom')), ...
                'RocketMC:Sampling')
        end

        function varyingCampaignSeeds(t)
            f=temporaryFolders(t);
            campaign(f(1),flights([1 3]),"sobol",1,12)
            campaign(f(2),flights([3 5]),"sobol",1,24,20261015)
            report=rocketMonteCarloCompare(f,"sobol");
            t.verifyFalse(report.ConditionalOnNoise)
            t.verifyEqual(report.Statistics.Mean(1),3)
        end

        function exactRanksAndConvergence(t)
            r=flights(1:100);
            a=analyze(r(end:-1:1,:));
            t.verifyEqual(a.Apogee.Mean,50.5)
            t.verifyEqual(a.Apogee.MeanHalfWidth95,5.756546,AbsTol=1e-4)
            t.verifyEqual([a.Apogee.P05CI95Lower a.Apogee.P05CI95Upper ...
                a.Apogee.MedianCI95Lower a.Apogee.MedianCI95Upper ...
                a.Apogee.P95CI95Lower a.Apogee.P95CI95Upper],[1 11 40 61 90 100])
            trace=a.Convergence(a.Convergence.Metric=="ApogeeAGL",:);
            t.verifyEqual(trace.Attempted,[1 2 4 8 16 32 64 100]')
            t.verifyEqual(trace.Mean,(trace.Attempted+1)/2)
        end

        function knownEventsAndMissingBounds(t)
            r=flights([1 2 3 4]);
            r.Status=["completed";"censored";"failed";"sample_failed"];
            r.FlightLanded=[1;0;0;0];
            a=analyze(r);
            e=a.EventFrequencies(a.EventFrequencies.Event=="Observed landing",:);
            t.verifyEqual([e.Count e.Known e.Missing e.Denominator],[1 2 2 4])
            t.verifyEqual([e.MinPossibleFraction e.KnownFraction e.MaxPossibleFraction],[.25 .5 .75])
            t.verifyEqual([e.KnownCI95Lower e.KnownCI95Upper],[.0945312 .9054688],AbsTol=1e-6)
            t.verifyEqual(a.Apogee.N,2)
            t.verifyEqual(a.Apogee.Missing,2)
            t.verifyTrue(isnan(a.Apogee.MedianCI95Lower))
        end

        function emptyAndSingleton(t)
            a=analyze(flights([]));
            b=analyze(flights(4));
            t.verifyEqual(a.Apogee.N,0)
            t.verifyTrue(all(isnan(a.EventFrequencies.KnownCI95Upper)))
            t.verifyTrue(isnan(b.Apogee.SEM))
            t.verifyEqual(b.EventFrequencies.KnownCI95Upper(1),1)
            t.verifyEqual(b.EventFrequencies.KnownCI95Lower(2),0)
        end

        function singleScrambleHasNoIndependentIntervals(t)
            a=rocketMonteCarloAnalyze(flights(1:100),struct('MakePlots',false,'Sampling','sobol'));
            t.verifyEqual(a.Apogee.Mean,50.5)
            t.verifyTrue(all(isnan([a.Apogee.MeanCI95 a.Summary.Apogee.SEM a.Apogee.P95CI95Upper])))
            t.verifyTrue(all(isnan(a.Convergence.MeanHalfWidth95)))
            t.verifyTrue(all(isnan(a.EventFrequencies.KnownCI95Lower)))
        end

        function duplicateIds(t)
            r=flights([1 2]);
            r.RunId(:)=1;
            t.verifyError(@() analyze(r),'RocketMC:RunIds')
        end

        function pairsMatchByIdAndExcludeMissing(t)
            f=temporaryFolders(t);
            campaign(f(1),flights([1 2 3 4]),"pseudorandom",1,12)
            b=flights([2 4 6 80]);
            b.ApogeeObserved(4)=false;
            campaign(f(2),b(end:-1:1,:),"pseudorandom",1,12)
            d=rocketMonteCarloCompare(f,"paired");
            t.verifyEqual(d.Statistics.Mean(1),2)
            t.verifyEqual(d.Statistics.SEM(1),1/sqrt(3),AbsTol=1e-12)
            t.verifyEqual(d.Statistics.Missing(1),1)
        end

        function rejectUnmatchedSamples(t)
            f=temporaryFolders(t);
            campaign(f(1),flights([1 2]),"pseudorandom",1,12)
            campaign(f(2),flights([1 2]),"pseudorandom",1,99)
            t.verifyError(@() rocketMonteCarloCompare(f,"paired"),'RocketMC:DrawMismatch')
        end

        function independentScrambleMeans(t)
            f=temporaryFolders(t);
            campaign(f(1),flights([1 3]),"sobol",1,12)
            campaign(f(2),flights([3 5]),"sobol",2,12)
            report=rocketMonteCarloCompare(f,"sobol");
            t.verifyTrue(report.ConditionalOnNoise)
            t.verifyEqual(report.Statistics.Mean(1),3)
            t.verifyEqual(report.Statistics.SEM(1),1)
            t.verifyEqual(report.Statistics.MeanHalfWidth95(1),12.7062,AbsTol=1e-4)
        end

        function rejectDuplicateScrambles(t)
            f=temporaryFolders(t);
            campaign(f(1),flights([1 3]),"sobol",1,12)
            t.verifyError(@() rocketMonteCarloCompare([f(1) f(1)],"sobol"),'RocketMC:ReplicateSeeds')
        end

        function incompleteReplicates(t)
            f=temporaryFolders(t);
            campaign(f(1),flights([1 3]),"sobol",1,12)
            campaign(f(2),flights([3 NaN]),"sobol",2,12)
            report=rocketMonteCarloCompare(f,"sobol");
            t.verifyTrue(isnan(report.Statistics.MeanCI95Lower(1)))
            t.verifyEqual(report.ObservedPerReplicate.ApogeeAGL,[2;1])
        end

        function databaseCoversAllScales(t)
            [s,reg]=rocketUncertaintyDatabase();
            matrix=rocketValidationMatrix(reg);
            opts=rocketMonteCarloSettings();
            t.verifyEqual(s,opts.Uncertainty)
            t.verifyEqual(numel(fieldnames(s)),45)
            t.verifyEqual(unique(reg.Parameter,'stable'),string(fieldnames(s)))
            t.verifyTrue(all(ismember(reg.ValidationID,matrix.ValidationID)))
            t.verifyEqual(reg.Scale(reg.Parameter=="MagneticAnomalyNT"),[137;89;141])
            t.verifyTrue(all(reg.LowerSupport<=reg.UpperSupport))
        end

        function evidenceCannotReuseFitSessions(t)
            [~,reg]=rocketUncertaintyDatabase();
            m=rocketValidationMatrix(reg);
            m.FitSessionIDs(1)="A B";
            m.ValidationSessionIDs(1)="C B";
            f=temporaryFolders(t);
            file=fullfile(f(1),'candidate.csv');
            writetable(removevars(m,'Parameters'),file)
            t.verifyError(@() rocketValidationMatrix(reg,file),'RocketMC:EvidenceOverlap')
        end

        function validationNeedsEvidence(t)
            [~,reg]=rocketUncertaintyDatabase();
            m=rocketValidationMatrix(reg);
            m.Status(1)="Validated";
            f=temporaryFolders(t);
            file=fullfile(f(1),'candidate.csv');
            writetable(removevars(m,'Parameters'),file)
            t.verifyError(@() rocketValidationMatrix(reg,file),'RocketMC:MissingEvidence')
        end

        function overrideAndUniformSupport(t)
            o=rocketMonteCarloSettings();
            o.UncertaintyDistribution='uniform';
            o.Uncertainty.DryMassRelative=.1;
            [~,reg]=rocketUncertaintyDatabase(o);
            t.verifyEqual(reg.UpperSupport(1),1+sqrt(3)*.1,AbsTol=1e-12)
            t.verifyEqual(reg.EvidenceStatus(1),"Overridden, unverified")
            t.verifyEqual(reg.Distribution(reg.Parameter=="ThrustOffsetM"),"fixed")
        end

        function exportedStatistics(t)
            f=temporaryFolders(t);
            a=rocketMonteCarloAnalyze(flights([1 2 3]),struct('MakePlots',false,'OutputDirectory',f(1)));
            json=jsondecode(fileread(fullfile(f(1),'analysis.json')));
            t.verifyEqual(numel(json.Convergence),height(a.Convergence))
            t.verifyTrue(isfile(fullfile(f(1),'analysis-convergence.csv')))
        end

        function landingEllipseGeometry(t)
            % Four points on axes rotated 30 deg from North: the sample
            % covariance is diag(2a^2/3, 2b^2/3) in those axes, and every
            % point lies at squared Mahalanobis distance 1.5.
            a=30; b=10; azimuth=30; center=[100 -50];
            u=[cosd(azimuth) sind(azimuth)]; v=[-sind(azimuth) cosd(azimuth)];
            p=center+[a*u; -a*u; b*v; -b*v];
            s=rocketMonteCarloAnalyze(landings(p(:,1),p(:,2)),struct('MakePlots',false)).LandingDispersion;
            e=s.Ellipses;
            t.verifyEqual(e.Sigma,[1;2;3])
            t.verifyEqual(e.GaussianProbability,1-exp(-[1;4;9]/2),AbsTol=1e-15)
            t.verifyEqual([e.CenterNorthM(1) e.CenterEastM(1)],center,AbsTol=1e-12)
            t.verifyEqual(e.SemiMajorM,[1;2;3]*a*sqrt(2/3),RelTol=1e-12)
            t.verifyEqual(e.SemiMinorM,[1;2;3]*b*sqrt(2/3),RelTol=1e-12)
            t.verifyEqual(e.MajorAxisAzimuthDeg,azimuth*ones(3,1),AbsTol=1e-9)
            t.verifyEqual(e.AreaM2,pi*e.SemiMajorM.*e.SemiMinorM,RelTol=1e-12)
            t.verifyEqual(e.InsideCount,[0;4;4])
            t.verifyEqual(e.InsideFraction,[0;1;1])
            t.verifyEqual(s.Summary.CovarianceNorthEastM2,cov(p),AbsTol=1e-9)
            t.verifyEqual([s.Summary.N s.Summary.Missing],[4 0])
            % Prediction region 2(n+1)(n-1)/(n(n-2)) F(2,n-2;p), with the
            % F(2,m) quantile in closed form; here written as exp(k^2/m).
            n=4; k=[1;2;3];
            expected=sqrt((n+1)*(n-1)/n*(exp(k.^2/(n-2))-1))./k;
            t.verifyEqual(e.PredictionScale,expected,RelTol=1e-12)
            t.verifyEqual(e.PredictionSemiMajorM,expected.*e.SemiMajorM,RelTol=1e-12)
            % The same orientation from the opposite eigenvector sign.
            q=rocketMonteCarloAnalyze(landings(-p(:,1),p(:,2)),struct('MakePlots',false));
            t.verifyEqual(q.LandingDispersion.Ellipses.MajorAxisAzimuthDeg(1),180-azimuth,AbsTol=1e-9)
        end

        function landingPredictionApproachesGaussian(t)
            % With many runs the prediction ellipse tends to the k-sigma one.
            p=RandStream('threefry4x64_20','Seed',7);
            x=randn(p,4000,2)*[40 0; 15 20];
            s=rocketMonteCarloAnalyze(landings(x(:,1),x(:,2)),struct('MakePlots',false));
            e=s.LandingDispersion.Ellipses;
            t.verifyLessThan(abs(e.PredictionScale-1),2e-3)
            t.verifyLessThan(abs(e.InsideFraction-e.GaussianProbability),0.02)
        end

        function landingEllipseOptionsAndEdges(t)
            r=landings([0;3;-1;5;2],[1;-2;4;0;3]);
            r.Status(2)="censored"; r.FlightLanded(2)=false;
            r.Status(5)="failed";
            a=rocketMonteCarloAnalyze(r,struct('MakePlots',false,'LandingEllipseSigma',[2.4477 1]));
            s=a.LandingDispersion;
            t.verifyEqual([s.Summary.N s.Summary.Missing],[3 2])
            t.verifyEqual(s.Ellipses.Sigma,[1;2.4477])
            t.verifyEqual(s.Ellipses.GaussianProbability(2),.95,AbsTol=1e-4)
            t.verifyError(@() rocketMonteCarloAnalyze(r,struct('MakePlots',false, ...
                'LandingEllipseSigma',0)),'MATLAB:expectedPositive')
            % Sobol: no independent-sample prediction ellipse.
            b=rocketMonteCarloAnalyze(r,struct('MakePlots',false,'Sampling','sobol'));
            t.verifyFalse(b.LandingDispersion.Summary.PredictionAvailable)
            t.verifyTrue(all(isnan(b.LandingDispersion.Ellipses.PredictionScale)))
            t.verifyTrue(all(isfinite(b.LandingDispersion.Ellipses.SemiMajorM)))
            % Collinear landings: axes reported, membership undefined.
            c=rocketMonteCarloAnalyze(landings([0;1;2],[0;2;4]),struct('MakePlots',false)).LandingDispersion;
            t.verifyTrue(c.Summary.Singular)
            t.verifyEqual(c.Ellipses.SemiMinorM,zeros(3,1),AbsTol=1e-12)
            t.verifyTrue(all(isnan(c.Ellipses.InsideCount)))
            t.verifyEqual(c.Summary.MajorAxisAzimuthDeg,atan2d(2,1),AbsTol=1e-9)
            % Equal axes: no preferred direction.
            g=rocketMonteCarloAnalyze(landings([1;-1;0;0],[0;0;1;-1]),struct('MakePlots',false)).LandingDispersion;
            t.verifyFalse(g.Summary.Singular)
            t.verifyTrue(isnan(g.Summary.MajorAxisAzimuthDeg))
            % Large k: the prediction scale stays finite (no 1-(1-p) cancellation).
            p=RandStream('threefry4x64_20','Seed',5);
            x=randn(p,20,2)*[30 0; 5 12];
            h=rocketMonteCarloAnalyze(landings(x(:,1),x(:,2)),struct('MakePlots',false, ...
                'LandingEllipseSigma',[3 9 12])).LandingDispersion.Ellipses;
            n=20; k=[3;9;12];
            t.verifyEqual(h.PredictionScale,sqrt((n+1)*(n-1)/n*expm1(k.^2/(n-2)))./k,RelTol=1e-12)
            t.verifyEqual(h.PredictionScale(2),4.682,AbsTol=1e-3)
            % One landing: the mean only. No landing columns: nothing.
            d=rocketMonteCarloAnalyze(landings(5,6),struct('MakePlots',false)).LandingDispersion;
            t.verifyEqual([d.Ellipses.CenterNorthM(1) d.Ellipses.CenterEastM(1)],[5 6])
            t.verifyTrue(all(isnan(d.Ellipses.SemiMajorM)))
            z=analyze(flights([1 2 3])).LandingDispersion;
            t.verifyEqual([z.Summary.N z.Summary.Missing],[0 3])
        end

        function landingEllipseExportAndPlot(t)
            f=temporaryFolders(t);
            p=RandStream('threefry4x64_20','Seed',3);
            x=randn(p,12,2)*[60 0; 10 25];
            [a,figures]=rocketMonteCarloAnalyze(landings(x(:,1),x(:,2)),struct('MakePlots',true, ...
                'FigureVisible','off','OutputDirectory',f(1)));
            t.addTeardown(@() close(figures))
            csv=readtable(fullfile(f(1),'analysis-landing-ellipses.csv'));
            t.verifyEqual(csv.SemiMajorM,a.LandingDispersion.Ellipses.SemiMajorM,RelTol=1e-12)
            json=jsondecode(fileread(fullfile(f(1),'analysis.json')));
            t.verifyEqual(numel(json.LandingDispersion.Ellipses),3)
            t.verifyEqual(json.LandingDispersion.Summary.N,12)
            legendText=string(findall(figures(2),'Type','legend').String);
            t.verifyTrue(any(contains(legendText,"3σ prediction, N = 12")))
            t.verifyTrue(any(contains(legendText,"/12 inside")))
            % One ellipse level is still a JSON array.
            rocketMonteCarloAnalyze(landings(x(:,1),x(:,2)),struct('MakePlots',false, ...
                'LandingEllipseSigma',2.4477,'OutputDirectory',f(2)));
            text=fileread(fullfile(f(2),'analysis.json'));
            t.verifyTrue(~isempty(regexp(text,'"Ellipses":\s*\[','once')))
        end
    end
end

function r=landings(north,east)
n=numel(north);
r=table((1:n)',repmat("completed",n,1),true(n,1),ones(n,1),true(n,1), ...
    north(:),east(:),'VariableNames',{'RunId','Status','ApogeeObserved', ...
    'ApogeeAGL','FlightLanded','LandingNorthM','LandingEastM'});
end

function r=flights(values)
n=numel(values);
r=table((1:n)',repmat("completed",n,1),true(n,1),values(:), ...
    'VariableNames',{'RunId','Status','ApogeeObserved','ApogeeAGL'});
end

function a=analyze(r)
a=rocketMonteCarloAnalyze(r,struct('MakePlots',false));
end

function f=temporaryFolders(t)
folder=t.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
f=fullfile(string(folder.Folder),["a" "b"]);
mkdir(f(1))
mkdir(f(2))
end

function campaign(folder,results,method,index,noise,seed)
options=rocketMonteCarloSettings();
if nargin>=6, options.Seed=seed; end
options.Sampling=method;
options.SobolReplicate=index;
nominal=struct();
cases=repmat(struct('RunId',0,'Sample',struct()),height(results),1);
for k=1:height(results)
    cases(k).RunId=k;
    cases(k).Sample=struct('RunId',k,'NoiseSeeds',noise,'GustPhases',0);
end
save(fullfile(folder,'campaign.mat'),'results','cases','options','nominal')
end
