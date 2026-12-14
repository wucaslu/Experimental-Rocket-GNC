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
    end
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
