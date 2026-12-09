classdef checkRocketAirbrakesCd < matlab.unittest.TestCase
    %CHECKROCKETAIRBRAKESCD Native airbrake data and physical drag checks.
    % Run with results=runtests('checkRocketAirbrakesCd'); assertSuccess(results).
    % The native oracle is produced by installed RocketPy 1.13.0, independently
    % of the MATLAB evaluator. Analytic force differences verify additive Cd
    % without relying on another trajectory integration.
    properties (TestParameter)
        invalidSoundSpeed = struct('zero',0,'negative',-1,'nan',NaN, ...
            'infinity',Inf,'vector',[1 2],'complex',1+1i,'text','340');
    end
    methods (TestClassSetup)
        function sourcePaths(testCase)
            directory=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(directory,'functions','aux_Rocket')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(directory,'functions','aux_Motor')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(directory,'settings')));
        end
    end
    methods (Test)
        function legacySchemaUnchanged(testCase)
            lookup=rocketPlantLoadCdLookupCsv(asset('cd_lookup.csv'));
            testCase.verifyEqual(fieldnames(lookup), ...
                {'VelocityBreakpoints';'ControlBreakpoints';'Table'});
            testCase.verifyEqual(lookup.ControlBreakpoints,0:0.1:1,AbsTol=1e-14);
            testCase.verifySize(lookup.Table,[numel(lookup.VelocityBreakpoints),11]);
        end
        function scatteredSchemaAndAllSourceNodes(testCase)
            lookup=rocketPlantLoadCdLookupCsv(asset('air_brakes_cd.csv'));
            [actual,expected]=sourceNodes(lookup);
            testCase.verifyEqual(fieldnames(lookup),{'Mode';'Samples'});
            testCase.verifyEqual(lookup.Mode,1,AbsTol=0);
            testCase.verifySize(lookup.Samples,[133 3]);
            testCase.verifyEqual(actual,expected,AbsTol=2e-14);
        end
        function nativeOracleInsideAndOutsideDataRange(testCase)
            lookup=rocketPlantLoadCdLookupCsv(asset('air_brakes_cd.csv'));
            % Tracked RocketPy oracle and its generator (ENV-03).
            source=readtable(fullfile(navigationDirectory(),'tests', ...
                'references','calisto-airbrakes-cd-oracle.csv'));
            actual=evaluateQueries(lookup,source.level,source.mach,340);
            expected=source.raw_added_cd.*double(source.level>0);
            testCase.verifyEqual(actual,expected,AbsTol=2e-14);
            testCase.verifyGreaterThan(max(source.mach),max(lookup.Samples(:,2)));
        end
        function independentShepardCounterexample(testCase)
            lookup=struct('Mode',1,'Samples',[0 0 0;0 1 0;1 0 0.2;1 1 0.4]);
            [actual,query]=rocketPlantCdLookup(0.3,0.2,lookup,1);
            testCase.verifyEqual(actual,0.024795385639712498,AbsTol=2e-15);
            testCase.verifyEqual(query,[0.3;0.2],AbsTol=1e-15);
            testCase.verifyGreaterThan(abs(actual-0.052),0.02);
        end
        function exactRetractionAndDeploymentBounds(testCase)
            lookup=rocketPlantLoadCdLookupCsv(asset('air_brakes_cd.csv'));
            [retracted,retractedQuery]=rocketPlantCdLookup(71.4,-0.2,lookup);
            [saturated,saturatedQuery]=rocketPlantCdLookup(71.4,1.2,lookup);
            maximum=rocketPlantCdLookup(71.4,1,lookup);
            testCase.verifyEqual(retracted,0,AbsTol=0);
            testCase.verifyEqual(retractedQuery,[71.4;0],AbsTol=1e-14);
            testCase.verifyEqual(saturated,maximum,AbsTol=1e-14);
            testCase.verifyEqual(saturatedQuery,[71.4;1],AbsTol=1e-14);
        end
        function environmentSoundSpeedChangesLookup(testCase)
            lookup=rocketPlantLoadCdLookupCsv(asset('air_brakes_cd.csv'));
            slow=evaluateQueries(lookup,0.75,170/300,300);
            fast=evaluateQueries(lookup,0.75,170/360,360);
            expectedSlow=rocketPlantCdLookup(170/300,0.75,lookup,1);
            expectedFast=rocketPlantCdLookup(170/360,0.75,lookup,1);
            testCase.verifyEqual(slow,expectedSlow,AbsTol=1e-14);
            testCase.verifyEqual(fast,expectedFast,AbsTol=1e-14);
            testCase.verifyGreaterThan(abs(slow-fast),1e-4);
        end
        function additiveDragAndLegacyAbsoluteSource(testCase)
            [nominal,added,absolute,expectedDifference]=aeroFixture();
            testCase.verifyEqual(added.Force-nominal.Force,expectedDifference,AbsTol=1e-12);
            testCase.verifyEqual(added.Moment,nominal.Moment,AbsTol=1e-12);
            testCase.verifyEqual(added.Cd,nominal.Cd+0.2,AbsTol=1e-14);
            testCase.verifyEqual(absolute.Cd,0.2,AbsTol=1e-14);
        end
        function invalidSoundSpeedRejected(testCase,invalidSoundSpeed)
            lookup=rocketPlantLoadCdLookupCsv(asset('air_brakes_cd.csv'));
            testCase.verifyError(@() rocketPlantCdLookup(100,0.5,lookup,invalidSoundSpeed), ...
                'RocketPlant:InvalidCdLookupInput');
        end
        function malformedScatteredSourceRejected(testCase)
            lookup=struct('Mode',1,'Samples',[0 0 0;1 -0.1 0.2]);
            testCase.verifyError(@() rocketPlantValidateCdLookup(lookup), ...
                'RocketPlant:InvalidCdLookupTable');
        end
        function duplicateScatteredCsvRejected(testCase)
            filename=[tempname '.csv'];
            testCase.addTeardown(@() delete(filename));
            writelines(["deployment_level,mach,cd";"0.1,0.2,0.1";"0.1,0.2,0.2"],filename);
            testCase.verifyError(@() rocketPlantLoadCdLookupCsv(filename), ...
                'RocketPlant:InvalidCdLookupCsv');
        end
        function negativeDeploymentCsvRejected(testCase)
            filename=[tempname '.csv'];
            testCase.addTeardown(@() delete(filename));
            writelines(["deployment_level,mach,cd";"0,0,0";"-0.1,0.2,0.1"],filename);
            testCase.verifyError(@() rocketPlantLoadCdLookupCsv(filename), ...
                'RocketPlant:InvalidCdLookupCsv');
        end
        function legacyForecastRejectsMissingNominalCurve(testCase)
            lookup=rocketPlantLoadCdLookupCsv(asset('air_brakes_cd.csv'));
            parameters=forecastParameters();
            testCase.verifyError(@() rocketAirbrakePredictApogee(1500,100,lookup,parameters), ...
                'Airbrake:MissingNominalDrag');
        end
        function nominalForecastIndependentOfAddedDrag(testCase)
            [first,second,valid]=forecastFixture();
            testCase.verifyTrue(valid);
            testCase.verifyEqual(first,second,AbsTol=1e-12);
        end
    end
end

function directory=navigationDirectory()
directory=fileparts(fileparts(mfilename('fullpath')));
end

function filename=asset(name)
filename=fullfile(navigationDirectory(),'settings','rocketpy_calisto',name);
end

function actual=evaluateQueries(lookup,levels,mach,soundSpeed)
actual=zeros(size(levels));
for k=1:numel(levels)
    actual(k)=rocketPlantCdLookup(mach(k)*soundSpeed,levels(k),lookup,soundSpeed);
end
end

function [actual,expected]=sourceNodes(lookup)
physicalNodes=lookup.Samples(lookup.Samples(:,1)<=1,:);
actual=evaluateQueries(lookup,physicalNodes(:,1),physicalNodes(:,2),1);
expected=physicalNodes(:,3).*double(physicalNodes(:,1)>0);
end

function [nominal,added,absolute,difference]=aeroFixture()
Rocket=struct(); %#ok<NASGU>
RocketParameterSet='generic'; %#ok<NASGU>
run(fullfile(navigationDirectory(),'settings','rocketPlantSettings.m'));
Rocket.UseCdLookup=1;
Rocket.WindAltitude=[0;10000];
Rocket.WindNED=zeros(2,3);
Rocket.CdLookupIsIncremental=1;
x=rocketPlantInitialize(Rocket);
x(3)=-1500;
x(4:6)=[20;0;-100];
x(7:10)=[0;0;0;1];
x(11:13)=0;
[~,~,~,~,~,properties]=rocketPlantProperties(10+Rocket.IgnitionTime,Rocket);
[f0,m0,a0]=rocketPlantAerodynamics(x,10+Rocket.IgnitionTime,Rocket,[],zeros(3,1),0,false,properties);
[fa,ma,aa]=rocketPlantAerodynamics(x,10+Rocket.IgnitionTime,Rocket,[],zeros(3,1),0.2,true,properties);
Rocket.CdLookupIsIncremental=0;
[ff,mf,af]=rocketPlantAerodynamics(x,10+Rocket.IgnitionTime,Rocket,[],zeros(3,1),0.2,true,properties);
rho=rocketPlantAtmosphere(Rocket.AltitudeMSL+1500);
difference=[0;0;-0.5*rho*sum(x(4:6).^2)*Rocket.ReferenceArea*0.2];
nominal=struct('Force',f0,'Moment',m0,'Cd',a0.cd);
added=struct('Force',fa,'Moment',ma,'Cd',aa.cd);
absolute=struct('Force',ff,'Moment',mf,'Cd',af.cd);
end

function parameters=forecastParameters()
parameters=struct('LaunchAltitudeMSL',1400,'PredictionStep',0.1, ...
    'PredictionMaxSteps',600,'ReferenceArea',pi*0.0635^2,'DryMass',16.241);
end

function [first,second,valid]=forecastFixture()
parameters=forecastParameters();
rocket=rocketPyCalistoParameters();
parameters.NominalMach=rocket.AeroMach;
parameters.NominalCdCoast=rocket.AeroCdCoast;
lookup=rocketPlantLoadCdLookupCsv(asset('air_brakes_cd.csv'));
[first,valid]=rocketAirbrakePredictApogee(1500,100,lookup,parameters);
lookup.Samples(:,3)=10*lookup.Samples(:,3)+1;
second=rocketAirbrakePredictApogee(1500,100,lookup,parameters);
end
