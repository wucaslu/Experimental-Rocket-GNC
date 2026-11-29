classdef checkAirbrakeMPCState < matlab.unittest.TestCase
    %CHECKAIRBRAKEMPCSTATE Behavioral checks for the explicit MPC interface.
    % Run with runtests('Navigation/tests/checkAirbrakeMPCState.m'). Tests
    % use the public standalone controller without opening a Simulink model.
    % Its optimizer's numerical accuracy is checked separately by the MPC
    % validation runner. Here invalid lookup data proves that closed gates
    % and held controller samples do not call that optimizer at all.

    properties (TestParameter)
        gateCase = struct( ...
            'globalDisabled',struct('Enable',0,'Up',100, ...
                'Quaternion',[0;0;0;1],'ObservedCoast',1), ...
            'upwardBoundary',struct('Enable',1,'Up',200, ...
                'Quaternion',[0;0;0;1],'ObservedCoast',1), ...
            'downwardStop',struct('Enable',1,'Up',-5, ...
                'Quaternion',[0;0;0;1],'ObservedCoast',1), ...
            'invalidAttitude',struct('Enable',1,'Up',100, ...
                'Quaternion',zeros(4,1),'ObservedCoast',1), ...
            'boostUnobserved',struct('Enable',1,'Up',100, ...
                'Quaternion',[0;0;0;1],'ObservedCoast',0));
    end

    methods (TestClassSetup)
        function addControllerPaths(testCase)
            navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(navigationDirectory,'functions','aux_Rocket')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(navigationDirectory,'functions','aux_math')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(navigationDirectory,'settings')));
        end
    end

    methods (Test)
        function closedGateSkipsOptimizerAndRetracts(testCase,gateCase)
            [~,A,state]=checkAirbrakeMPCState.fixture();
            state(3:4)=gateCase.ObservedCoast;
            state(11:16)=0.01*(1:6).';
            invalidLookup=struct();
            [level,lookup,next,info]=rocketAirbrakeControl( ...
                [0;0;A.LaunchAltitudeMSL+2000],[0;0;gateCase.Up], ...
                gateCase.Quaternion,[0;0;10],zeros(3,1), ...
                gateCase.Enable,3000,state,invalidLookup,A);

            testCase.verifySize(next,[16,1]);
            testCase.verifyTrue(lookup);
            testCase.verifyEqual(info(6),0,'AbsTol',1e-12);
            testCase.verifyEqual(info(10),0,'AbsTol',1e-12);
            testCase.verifyEqual(next(10:16),zeros(7,1),'AbsTol',1e-12);
            testCase.verifyEqual(next(7),state(7),'AbsTol',1e-12);
            testCase.verifyEqual(level,state(1)-A.MaxLevelRate*A.Ts,'AbsTol',1e-12);
            testCase.verifyEqual(next(9),state(9)-A.MaxLevelRate*A.Ts,'AbsTol',1e-12);
        end

        function heldSampleSkipsOptimizerAndAdvancesProxy(testCase)
            [~,A,state]=checkAirbrakeMPCState.fixture();
            state(6)=1;
            invalidLookup=struct();
            [level,lookup,next,info]=checkAirbrakeMPCState.invoke( ...
                2000,100,1,3000,state,invalidLookup,A);

            testCase.verifyTrue(lookup);
            testCase.verifyEqual(info(6),1,'AbsTol',1e-12);
            testCase.verifyEqual(info(10),state(8),'AbsTol',1e-12);
            testCase.verifyEqual(next(7),state(7),'AbsTol',1e-12);
            testCase.verifyEqual(next(11:16),state(11:16),'AbsTol',1e-12);
            testCase.verifyEqual(level,state(1)+A.MaxLevelRate*A.Ts,'AbsTol',1e-12);
            testCase.verifyEqual(next(9),state(9)+A.MaxLevelRate*A.Ts,'AbsTol',1e-12);
        end

        function forecastUpdatesAtTenHzWhileActuatorMovesAtImuRate(testCase)
            [C,A,state]=checkAirbrakeMPCState.fixture();
            trace=checkAirbrakeMPCState.sampleTrace(C,A,state);

            testCase.verifyEqual(find(abs(diff(trace.Forecast))>1e-3)+1, ...
                [6;11]);
            testCase.verifyNotEqual(trace.Forecast(1),state(7));
            testCase.verifyEqual(trace.TimeS([1,6,11]),[0;0.1;0.2],'AbsTol',1e-12);
            testCase.verifyEqual(trace.Gate,ones(11,1),'AbsTol',1e-12);
            testCase.verifyLessThanOrEqual(max(abs(diff(trace.Level))), ...
                A.MaxLevelRate*A.Ts+1e-12);
            testCase.verifyGreaterThan(nnz(abs(diff(trace.Level))>1e-12),3);
        end

        function optimizerUsesOwnProxyRatherThanPhysicalPosition(testCase)
            [C,A,low]=checkAirbrakeMPCState.fixture();
            high=low;
            low(1)=0.05;
            high(1)=0.95;
            [lowLevel,~,lowNext,lowInfo]=checkAirbrakeMPCState.invoke( ...
                2000,100,1,1,low,C,A);
            [highLevel,~,highNext,highInfo]=checkAirbrakeMPCState.invoke( ...
                2000,100,1,1,high,C,A);

            testCase.verifyNotEqual(lowLevel,highLevel);
            testCase.verifyEqual(lowNext(2:end),highNext(2:end),'AbsTol',1e-12);
            testCase.verifyEqual(lowInfo([1:10,12]),highInfo([1:10,12]),'AbsTol',1e-12);
            testCase.verifyGreaterThan(lowInfo(10),low(9));
        end

        function explicitStateIsIndependentOfInterleavedCalls(testCase)
            [C,A,state]=checkAirbrakeMPCState.fixture();
            first=checkAirbrakeMPCState.packedCall(2000,100,1,1,state,C,A);
            unrelated=checkAirbrakeMPCState.packedCall(0,-10,0,3000,zeros(16,1),struct(),A);
            repeated=checkAirbrakeMPCState.packedCall(2000,100,1,1,state,C,A);

            testCase.verifyTrue(all(isfinite(unrelated)));
            testCase.verifyEqual(repeated,first,'AbsTol',1e-12);
        end

        function legacyInitialStatePromotesToExplicitSixteenState(testCase)
            [~,A,state]=checkAirbrakeMPCState.fixture();
            legacy=state(1:8);
            [level,~,next,~]=checkAirbrakeMPCState.invoke( ...
                2000,100,0,3000,legacy,struct(),A);

            testCase.verifySize(next,[16,1]);
            testCase.verifyEqual(next(9),level,'AbsTol',1e-12);
            testCase.verifyEqual(next(11:16),zeros(6,1),'AbsTol',1e-12);
        end

        function malformedStateIsRejected(testCase)
            [C,A,state]=checkAirbrakeMPCState.fixture();
            testCase.verifyError(@() checkAirbrakeMPCState.invoke( ...
                2000,100,1,3000,state(1:15),C,A),'Airbrake:InvalidState');
        end
    end

    methods (Static,Access=private)
        function [C,A,state]=fixture()
            C=struct('VelocityBreakpoints',[0;100;250], ...
                'ControlBreakpoints',0:0.1:1, ...
                'Table',repmat(0.35+0.7*(0:0.1:1),3,1));
            M=airbrakeMPCSettings();
            A=struct('Ts',0.02,'ControlLawMode',4,'PredictionEvery',5, ...
                'ControllerPeriod',M.ControllerPeriod, ...
                'MaxLevelRate',M.MaxDeploymentRate, ...
                'LaunchAltitudeMSL',1400,'DryMass',24.159, ...
                'ReferenceArea',pi*0.0858^2,'ArmHeightAGL',20, ...
                'ArmUpVelocity',5,'BoostSpecificForceUp',30, ...
                'CoastSpecificForceUp',-3,'MaxUpVelocity',200, ...
                'StopDownSpeed',5,'MPC',M);
            state=zeros(16,1);
            state(1)=0.6;
            state(2:4)=1;
            state(7)=4000;
            state(8)=0.7;
            state(9)=0.35;
            state(10)=1;
        end

        function [level,lookup,next,info]=invoke(h,v,enabled,target,state,C,A)
            [level,lookup,next,info]=rocketAirbrakeControl( ...
                [0;0;A.LaunchAltitudeMSL+h],[0;0;v],[0;0;0;1], ...
                [0;0;10],zeros(3,1),enabled,target,state,C,A);
        end

        function packed=packedCall(h,v,enabled,target,state,C,A)
            [level,lookup,next,info]=checkAirbrakeMPCState.invoke( ...
                h,v,enabled,target,state,C,A);
            packed=[level;double(lookup);next;info];
        end

        function trace=sampleTrace(C,A,state)
            forecast=zeros(11,1);
            gate=zeros(11,1);
            level=zeros(11,1);
            for k=1:11
                [level(k),~,state,info]=checkAirbrakeMPCState.invoke( ...
                    1500+10*k,100,1,1,state,C,A);
                forecast(k)=info(7);
                gate(k)=info(6);
            end
            trace=struct('Forecast',forecast,'Gate',gate,'Level',level, ...
                'TimeS',(0:10).'*A.Ts);
        end
    end
end
