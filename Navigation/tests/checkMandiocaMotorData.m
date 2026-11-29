function report = checkMandiocaMotorData(outputDirectory)
%CHECKMANDIOCAMOTORDATA Check raw Mandioca thrust import and abrupt cutoff.
% Inputs: optional outputDirectory for a JSON report. The checked CSV is the
%   repository copy at settings/mandioca_2024/mandioca_2024.csv; confirmed units
%   are seconds and newtons, with abrupt cutoff at the final sample.
% Output: report containing independent impulse, replay, mass conservation
%   and selector checks. Failed checks raise an assertion after reporting.
% IMPORTANT: Calisto/M1670 properties are a UNIT TEST FIXTURE ONLY. They are
%   not Mandioca properties, and this check makes no Mandioca flight claim.
% This function does not load/simulate a model or write the base workspace.
% Settings scripts run in private function workspaces; MATLAB path changes
% are restored on return, including when a check fails.

if nargin<1 || isempty(outputDirectory), outputDirectory=''; end
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath));
addpath(fullfile(navigationDirectory,'functions','aux_Motor'));
addpath(fullfile(navigationDirectory,'functions','aux_Rocket'));
addpath(fullfile(navigationDirectory,'settings'));
sourcePath=fullfile(navigationDirectory,'settings','mandioca_2024', ...
    'mandioca_2024.csv');
assert(isfile(sourcePath),'MandiocaMotorCheck:MissingFixture', ...
    'Repository Mandioca CSV does not exist: %s.',sourcePath);
raw=readtable(sourcePath,'VariableNamingRule','preserve');
properties=fixtureProperties();
importOptions=struct('TimeColumn','burn_time', ...
    'ThrustColumn','thrust_corrected','EndpointMode','abrupt');

names={'rawSamplePreservationAndImpulse','abruptBurnEndpoints', ...
    'constantExhaustVelocityMassConservation','strictDefaultCompatibility', ...
    'customColumnMapping','invalidImportOptions','explicitBurnoutClipping', ...
    'namedDatasetRequiresNewProperties','namedDatasetWithUnitTestFixture'};
checks={@() checkRaw(sourcePath,raw,properties,importOptions), ...
    @() checkEndpoints(raw,properties,importOptions), ...
    @() checkConservation(raw,properties,importOptions), ...
    @() checkDefault(raw,properties,importOptions), ...
    @() checkMapping(raw,properties,importOptions), ...
    @() checkInvalid(raw,properties,importOptions), ...
    @() checkClipping(raw,properties,importOptions), ...
    @() checkSelectorRejections(navigationDirectory,properties), ...
    @() checkSelector(navigationDirectory,raw,properties,importOptions)};
results=repmat(struct('Name','','Passed',false,'ElapsedSeconds',0, ...
    'Metrics',struct(),'Message',''),numel(checks),1);
for k=1:numel(checks)
    results(k).Name=names{k};
    started=tic;
    try
        results(k).Metrics=checks{k}();
        results(k).Passed=true;
        fprintf('PASS %s\n',names{k});
    catch exception
        results(k).Message=exception.message;
        fprintf('FAIL %s: %s\n',names{k},exception.message);
    end
    results(k).ElapsedSeconds=toc(started);
end
report=struct('Passed',all([results.Passed]), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'Source',sourcePath,'ConfirmedUnits','seconds and newtons', ...
    'MotorPropertiesFixture','Calisto/M1670 unit test fixture; not Mandioca properties', ...
    'SimulationPerformed',false,'Checks',results);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    writelines(string(jsonencode(report,PrettyPrint=true)), ...
        fullfile(outputDirectory,'mandioca-motor-data-checks.json'));
end
assert(report.Passed,'MandiocaMotorCheck:Failed', ...
    'Mandioca motor data checks failed: %s.', ...
    strjoin({results(~[results.Passed]).Name},', '));
end

function properties=fixtureProperties()
% Existing Calisto geometry is ONLY an importer/runtime unit test fixture.
[~,properties]=rocketPyCalistoParameters();
end

function metrics=checkRaw(sourcePath,raw,properties,options)
assert(isequal(raw.Properties.VariableNames,{'burn_time','thrust_corrected'}) && ...
    height(raw)==166,'MandiocaMotorCheck:RawSchema', ...
    'Raw CSV headers or the 166-sample record changed.');
[fire,code,prepared]=rocketMotorPrepare(sourcePath,'solid',properties,options);
[tableFire,tableCode,tableProperties]=rocketMotorPrepare(raw,'solid',properties,options);
assert(code==1 && tableCode==1 && isequal(fire,tableFire) && ...
    isequal(prepared,tableProperties),'MandiocaMotorCheck:SourceForms', ...
    'Raw CSV and table imports do not produce identical numeric inputs.');
assert(isequal(fire.Time,raw.burn_time) && ...
    isequal(fire.Thrust,raw.thrust_corrected), ...
    'MandiocaMotorCheck:SamplePreservation', ...
    'The importer changed, padded or removed measured samples.');
assert(isfield(fire,'AbruptEndpoints') && fire.AbruptEndpoints==1, ...
    'MandiocaMotorCheck:AbruptPolicy','Abrupt endpoint policy is not explicit.');
assert(abs(fire.Thrust(1)-22.905536984754537)<1e-12 && ...
    abs(fire.Thrust(end)-124.04847639336559)<1e-12 && ...
    abs(fire.Time(end)-4.301)<1e-12, ...
    'MandiocaMotorCheck:RawEndpoints','Measured nonzero endpoints were changed.');
[~,impulse]=linearReference(fire.Time(end),raw);
assert(abs(impulse-10709.936297799222)<1e-8 && ...
    abs(fire.TotalImpulse-impulse)<1e-8, ...
    'MandiocaMotorCheck:Impulse','Imported impulse differs from independent trapezoids.');
maximumCumulativeError=0;
for k=1:height(raw)
    [~,partialImpulse]=linearReference(raw.burn_time(k),raw);
    maximumCumulativeError=max(maximumCumulativeError, ...
        abs(fire.CumulativeImpulse(k)-partialImpulse));
end
assert(maximumCumulativeError<1e-8,'MandiocaMotorCheck:ImpulseKnots', ...
    'Cumulative impulse does not preserve the independent segment integrals.');
metrics=struct('SampleCount',height(raw),'BurnDurationS',fire.Time(end), ...
    'InitialThrustN',fire.Thrust(1),'FinalMeasuredThrustN',fire.Thrust(end), ...
    'PeakThrustN',max(fire.Thrust),'IndependentImpulseNs',impulse, ...
    'MaximumCumulativeImpulseErrorNs',maximumCumulativeError, ...
    'AllMeasuredSamplesPreserved',true);
end

function metrics=checkEndpoints(raw,properties,options)
[fire,code,prepared]=rocketMotorPrepare(raw,'solid',properties,options);
cutoff=raw.burn_time(end); % Preserve original floating-point timestamp.
epsilon=1e-8;
[preForce,preMass,~,preRate]=rocketMotorModel(-epsilon,fire,code,prepared);
[startForce,startMass,~,startRate]=rocketMotorModel(0,fire,code,prepared);
[leftForce,~,~,leftRate]=rocketMotorModel(cutoff-epsilon,fire,code,prepared);
[cutoffForce,dryMass,~,cutoffRate,cutoffIRate,remaining]= ...
    rocketMotorModel(cutoff,fire,code,prepared);
[postForce,postMass,~,postRate]=rocketMotorModel(cutoff+epsilon,fire,code,prepared);
[expectedLeftForce,~]=linearReference(cutoff-epsilon,raw);
wetMass=prepared.DryMass+prepared.FuelInitialMass;
expectedDryMass=prepared.DryMass+prepared.FuelResidualMass;
assert(preForce==0 && preRate==0 && abs(preMass-wetMass)<1e-12 && ...
    startForce==raw.thrust_corrected(1) && abs(startMass-wetMass)<1e-12 && ...
    startRate<0,'MandiocaMotorCheck:Ignition', ...
    'Abrupt ignition must preserve the first measured thrust and wet mass.');
assert(abs(leftForce-expectedLeftForce)<1e-8 && leftForce>120 && leftRate<0 && ...
    cutoffForce==0 && cutoffRate==0 && all(cutoffIRate==0) && ...
    postForce==0 && postRate==0 && abs(dryMass-expectedDryMass)<1e-12 && ...
    abs(postMass-expectedDryMass)<1e-12 && ...
    isequal(remaining,[prepared.FuelResidualMass;0]), ...
    'MandiocaMotorCheck:Cutoff', ...
    'Thrust/mass flow must cut off at the final timestamp without a synthetic tail.');
metrics=struct('CutoffTimestampS',cutoff,'BeforeCutoffThrustN',leftForce, ...
    'AtCutoffThrustN',cutoffForce,'AfterCutoffThrustN',postForce, ...
    'WetMotorMassKg',wetMass,'DryMotorMassKg',dryMass, ...
    'AbruptIgnitionAndCutoffChecked',true);
end

function metrics=checkConservation(raw,properties,options)
[fire,code,prepared]=rocketMotorPrepare(raw,'solid',properties,options);
consumed=prepared.FuelInitialMass-prepared.FuelResidualMass;
effectiveVelocity=fire.TotalImpulse/consumed;
integratedConsumption=0;
maximumFlowError=0;
maximumMassError=0;
for k=1:height(raw)-1
    duration=raw.burn_time(k+1)-raw.burn_time(k);
    tau=raw.burn_time(k)+duration/2;
    [expectedForce,partialImpulse]=linearReference(tau,raw);
    [force,mass,~,rate,~,remaining]=rocketMotorModel(tau,fire,code,prepared);
    expectedFuel=prepared.FuelInitialMass-consumed*partialImpulse/fire.TotalImpulse;
    integratedConsumption=integratedConsumption-rate*duration;
    maximumFlowError=max(maximumFlowError,abs(rate+expectedForce/effectiveVelocity));
    maximumMassError=max(maximumMassError, ...
        max(abs([mass-prepared.DryMass-expectedFuel; ...
        remaining-[expectedFuel;0];force-expectedForce])));
end
% Midpoint integration is exact for linear thrust/mass flow within each
% original interval. Evaluating the cutoff as a zero-force trapezoid endpoint
% would spuriously omit a small impulse from this abrupt record.
assert(abs(integratedConsumption-consumed)<1e-11 && ...
    maximumFlowError<1e-11 && maximumMassError<1e-8, ...
    'MandiocaMotorCheck:MassConservation', ...
    'Thrust-proportional mass flow does not consume exactly the fixture propellant.');
metrics=struct('FixtureConsumedMassKg',consumed, ...
    'IntegratedConsumedMassKg',integratedConsumption, ...
    'FixtureEffectiveExhaustVelocityMps',effectiveVelocity, ...
    'MaximumMassFlowErrorKgps',maximumFlowError, ...
    'MaximumReplayError',maximumMassError, ...
    'PropertiesAreUnitTestFixtureOnly',true);
end

function metrics=checkDefault(raw,properties,options)
% Both unmapped headers and mapped-but-nonzero endpoints must be rejected
% unless the caller explicitly authorizes abrupt endpoints.
expectError(@() rocketMotorPrepare(raw,'solid',properties));
mappedOnly=rmfield(options,'EndpointMode');
expectError(@() rocketMotorPrepare(raw,'solid',properties,mappedOnly));
numeric=[raw.burn_time,raw.thrust_corrected];
expectError(@() rocketMotorPrepare(numeric,'solid',properties));
numericAbrupt=rocketMotorPrepare(numeric,'solid',properties, ...
    struct('EndpointMode','abrupt'));
assert(isequal(numericAbrupt.Time,raw.burn_time) && ...
    isequal(numericAbrupt.Thrust,raw.thrust_corrected), ...
    'MandiocaMotorCheck:NumericAbrupt','Explicit numeric abrupt import changed samples.');
legacy=[0,0;1,100;2,0];
[defaultFire,defaultCode,defaultProperties]=rocketMotorPrepare(legacy,'solid',properties);
[explicitFire,explicitCode,explicitProperties]=rocketMotorPrepare(legacy,'solid', ...
    properties,struct('EndpointMode','zero'));
assert(isequal(defaultFire,explicitFire) && defaultCode==explicitCode && ...
    isequal(defaultProperties,explicitProperties) && ...
    ~isfield(defaultFire,'AbruptEndpoints'),'MandiocaMotorCheck:LegacySchema', ...
    'Default zero-endpoint schema or numerical preparation changed.');
metrics=struct('DefaultRejectsUnmappedRawHeaders',true, ...
    'DefaultRejectsNonzeroEndpoints',true,'ExplicitNumericAbruptChecked',true, ...
    'LegacyNumericSchemaPreserved',true);
end

function metrics=checkMapping(raw,properties,options)
renamed=table(raw.thrust_corrected,raw.burn_time, ...
    'VariableNames',{'MeasuredForce','ElapsedSeconds'});
custom=struct('TimeColumn','ElapsedSeconds','ThrustColumn','MeasuredForce', ...
    'EndpointMode','abrupt');
[fire,code,prepared]=rocketMotorPrepare(renamed,'solid',properties,custom);
[expected,expectedCode,expectedProperties]=rocketMotorPrepare(raw,'solid',properties,options);
assert(isequal(fire,expected) && code==expectedCode && ...
    isequal(prepared,expectedProperties),'MandiocaMotorCheck:ColumnMapping', ...
    'Explicit column names must select labels rather than their positions.');
metrics=struct('CustomHeadersChecked',true,'ReversedColumnOrderChecked',true);
end

function metrics=checkInvalid(raw,properties,options)
badOptions={42,{options},repmat(options,2,1)};
altered=options; altered.UnknownSetting=1; badOptions{end+1}=altered;
altered=options; altered.EndpointMode='pad'; badOptions{end+1}=altered;
altered=options; altered.EndpointMode=1; badOptions{end+1}=altered;
altered=options; altered.TimeColumn=''; badOptions{end+1}=altered;
altered=options; altered.TimeColumn={'burn_time'}; badOptions{end+1}=altered;
altered=options; altered.TimeColumn='missing'; badOptions{end+1}=altered;
altered=options; altered.ThrustColumn='missing'; badOptions{end+1}=altered;
altered=options; altered.ThrustColumn=altered.TimeColumn; badOptions{end+1}=altered;
for k=1:numel(badOptions)
    expectError(@() rocketMotorPrepare(raw,'solid',properties,badOptions{k}));
end
metrics=struct('InvalidOptionsRejected',numel(badOptions));
end

function metrics=checkSelectorRejections(navigationDirectory,properties)
expectError(@() loadSelector(navigationDirectory,'missing',properties));
expectError(@() loadSelector(navigationDirectory,'conflicting-data',properties));
expectError(@() loadSelector(navigationDirectory,'conflicting-options',properties));
expectError(@() loadSelector(navigationDirectory,'wrong-type',properties));
metrics=struct('MissingPropertiesRejected',true,'ConflictingDataRejected',true, ...
    'ConflictingImportOptionsRejected',true,'NonsolidMotorRejected',true);
end

function metrics=checkClipping(raw,properties,options)
% This is an import API test, not a selected Mandioca motor configuration.
cutoff=3.99;
croppedOptions=options;
croppedOptions.BurnOutTime=cutoff;
[fire,code,prepared,info]=rocketMotorPrepare(raw,'solid',properties,croppedOptions);
[boundaryForce,croppedImpulse]=linearReference(cutoff,raw);
[~,fullImpulse]=linearReference(raw.burn_time(end),raw);
excludedImpulse=intervalImpulse(cutoff,raw.burn_time(end),raw);
retained=raw.burn_time<cutoff;
expectedTime=[raw.burn_time(retained);cutoff];
expectedForce=[raw.thrust_corrected(retained);boundaryForce];
assert(isequal(fire.Time,expectedTime) && ...
    max(abs(fire.Thrust-expectedForce))<1e-8 && ...
    numel(fire.Time)==155 && abs(boundaryForce-330.1153329860118)<1e-8, ...
    'MandiocaMotorCheck:ClippedBoundary', ...
    'Explicit clipping must retain original samples and interpolate a cutoff sample.');
assert(abs(fire.TotalImpulse-croppedImpulse)<1e-8 && ...
    abs(croppedImpulse-10637.620958197835)<1e-8 && ...
    abs(info.ExcludedImpulseNs-excludedImpulse)<1e-8 && ...
    abs(info.SourceTotalImpulseNs-fullImpulse)<1e-8 && ...
    abs(fire.TotalImpulse+excludedImpulse-fullImpulse)<1e-8 && ...
    info.SourceSampleCount==height(raw) && info.SourceDurationS==raw.burn_time(end), ...
    'MandiocaMotorCheck:ClippedImpulse', ...
    'Cropped and excluded impulses must partition the original independent integral.');
epsilon=1e-8;
[leftForce,~,~,leftRate]=rocketMotorModel(cutoff-epsilon,fire,code,prepared);
[expectedLeftForce,~]=linearReference(cutoff-epsilon,raw);
[atForce,atMass,~,atRate]=rocketMotorModel(cutoff,fire,code,prepared);
[afterForce,afterMass,~,afterRate]=rocketMotorModel(cutoff+epsilon,fire,code,prepared);
beforeForce=rocketMotorModel(-epsilon,fire,code,prepared);
expectedDryMass=prepared.DryMass+prepared.FuelResidualMass;
assert(abs(leftForce-expectedLeftForce)<1e-8 && leftRate<0 && ...
    beforeForce==0 && atForce==0 && afterForce==0 && atRate==0 && afterRate==0 && ...
    abs(atMass-expectedDryMass)<1e-12 && abs(afterMass-expectedDryMass)<1e-12, ...
    'MandiocaMotorCheck:ClippedCutoff', ...
    'Explicit cropped burnout must cut thrust and mass flow exactly at the cutoff.');
invalid=[-1,0,NaN,Inf,raw.burn_time(end)+0.01];
for value=invalid
    invalidOptions=options;
    invalidOptions.BurnOutTime=value;
    expectError(@() rocketMotorPrepare(raw,'solid',properties,invalidOptions));
end
% Make the first force zero only in this rejection fixture, so the rejected
% zero-endpoint policy specifically exercises the positive cropped boundary.
zeroStart=raw;
zeroStart.thrust_corrected(1)=0;
zeroOptions=croppedOptions;
zeroOptions.EndpointMode='zero';
expectError(@() rocketMotorPrepare(zeroStart,'solid',properties,zeroOptions));
metrics=struct('TestCutoffS',cutoff,'BoundaryMeasuredThrustN',boundaryForce, ...
    'CroppedSampleCount',numel(fire.Time),'IndependentCroppedImpulseNs',croppedImpulse, ...
    'IndependentExcludedImpulseNs',excludedImpulse,'IndependentFullImpulseNs',fullImpulse, ...
    'OriginalSampleValuesRetained',true,'ZeroThrustOutsideCutoff',true, ...
    'InvalidBurnOutTimesRejected',numel(invalid), ...
    'ZeroEndpointModeRejectsPositiveClippedBoundary',true);
end

function metrics=checkSelector(navigationDirectory,raw,properties,options)
Motor=loadSelector(navigationDirectory,'fixture',properties);
[fire,code,prepared]=rocketMotorPrepare(raw,'solid',properties,options);
assert(Motor.Type==code && isequal(Motor.StaticFire,fire) && ...
    isequal(Motor.Properties,prepared),'MandiocaMotorCheck:DatasetSelector', ...
    'Named Mandioca dataset did not use the raw record and explicit supplied properties.');
metrics=struct('NamedDataset','mandioca-2024','RawCurveMatched',true, ...
    'SuppliedUnitTestPropertiesMatched',true,'LocalWorkspaceOnly',true);
end

function Motor=loadSelector(navigationDirectory,testCase,properties)
Motor=struct(); % Assigned by the settings script below.
RocketParameterSet='calisto'; %#ok<NASGU> settings script consumes selector
RocketMotorDataset='mandioca-2024'; %#ok<NASGU>
if ~strcmp(testCase,'missing')
    RocketMotorProperties=properties; %#ok<NASGU>
end
if strcmp(testCase,'conflicting-data')
    RocketMotorStaticFireData=[0,0;1,100;2,0]; %#ok<NASGU>
elseif strcmp(testCase,'conflicting-options')
    RocketMotorImportOptions=struct('EndpointMode','abrupt'); %#ok<NASGU>
elseif strcmp(testCase,'wrong-type')
    RocketMotorType='hybrid'; %#ok<NASGU>
end
run(fullfile(navigationDirectory,'settings','rocketMotorSettings.m'));
end

function [force,impulse]=linearReference(tau,raw)
% Independent interval clipping and trapezoids; no cumtrapz/interp1 calls.
times=raw.burn_time;
forces=raw.thrust_corrected;
force=0;
impulse=0;
for k=1:numel(times)-1
    duration=times(k+1)-times(k);
    elapsed=min(duration,max(0,tau-times(k)));
    endpointForce=forces(k)+(forces(k+1)-forces(k))*elapsed/duration;
    impulse=impulse+0.5*(forces(k)+endpointForce)*elapsed;
    if tau>=times(k) && tau<times(k+1), force=endpointForce; end
end
end

function impulse=intervalImpulse(lowerTime,upperTime,raw)
% Independent direct trapezoids over the excluded interval; no subtraction
% of importer-provided cumulative values or numerical quadrature is used.
times=raw.burn_time;
forces=raw.thrust_corrected;
impulse=0;
for k=1:numel(times)-1
    left=max(lowerTime,times(k));
    right=min(upperTime,times(k+1));
    if right<=left, continue; end
    slope=(forces(k+1)-forces(k))/(times(k+1)-times(k));
    leftForce=forces(k)+slope*(left-times(k));
    rightForce=forces(k)+slope*(right-times(k));
    impulse=impulse+0.5*(leftForce+rightForce)*(right-left);
end
end

function expectError(action)
rejected=false;
try
    action();
catch
    rejected=true;
end
assert(rejected,'MandiocaMotorCheck:ExpectedRejection', ...
    'Invalid or unconfirmed import configuration was accepted.');
end
