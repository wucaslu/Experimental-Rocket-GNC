function report = checkMagneticField(outputDirectory)
%CHECKMAGNETICFIELD IGRF-14 field of the truth and onboard blocks (review item ENV-08).
% report = checkMagneticField() runs the checks without the model;
% report = checkMagneticField(outputDirectory) also writes a JSON report.
% Both field blocks call magneticFieldIgrf.m with IGRF14.m coefficients.
% Checks:
%   igrf14VsToolbox   magneticFieldIgrf with IGRF14 equals the Aerospace Toolbox
%                     igrfmagm (IGRF-14) at 7 sites (pad to 30 km, polar to
%                     equatorial) and 6 dates from 2020.0 to 2030.0
%   igrf13VsToolbox   the same code with the IGRF13.m table equals igrfmagm
%                     (IGRF-13) at 2020.0: the geodetic handling, not the table
%   dateRules         continuous at 2025.0; dates outside 2020.0-2030.0 refused
%   settings          magneticFieldSettings: IGRF-14 at its date, degree 13,
%                     zero anomaly
% The toolbox comparisons report INFO (not FAIL) when igrfmagm is unavailable.
if nargin<1, outputDirectory=''; end
navigationDirectory=fileparts(fileparts(mfilename('fullpath')));
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath)); %#ok<NASGU>
addpath(fullfile(navigationDirectory,'functions','aux_math'), ...
    fullfile(navigationDirectory,'settings','environment'));
names={'igrf14VsToolbox','igrf13VsToolbox','dateRules','settings'};
checks={@() checkToolbox(14),@() checkToolbox(13),@() checkDates(), ...
    @() checkSettings(navigationDirectory)};
results=repmat(struct('Name','','Passed',false,'ElapsedSeconds',0,'Metrics',struct(),'Message',''),numel(checks),1);
for k=1:numel(checks)
    results(k).Name=names{k};
    started=tic;
    try
        results(k).Metrics=checks{k}();
        results(k).Passed=true;
        if isfield(results(k).Metrics,'Skipped') && results(k).Metrics.Skipped
            fprintf('INFO %s: igrfmagm unavailable, not compared\n',names{k});
        else
            fprintf('PASS %s\n',names{k});
        end
    catch exception
        results(k).Message=exception.message;
        fprintf('FAIL %s: %s\n',names{k},exception.message);
    end
    results(k).ElapsedSeconds=toc(started);
end
report=struct('Passed',all([results.Passed]), ...
    'CreatedUTC',char(datetime('now','TimeZone','UTC')),'Checks',results);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    fid=fopen(fullfile(outputDirectory,'magnetic-field-checks.json'),'w');
    fwrite(fid,jsonencode(report,'PrettyPrint',true)); fclose(fid);
end
assert(report.Passed,'MagneticFieldCheck:Failed','Magnetic field checks failed: %s.', ...
    strjoin({results(~[results.Passed]).Name},', '));
end

function metrics=checkToolbox(generation)
metrics=struct('Skipped',exist('igrfmagm','file')~=2);
if metrics.Skipped, return; end
% [geodetic latitude deg, longitude deg, height m]: IREC pad and apogee, the
% generic pad, then polar, southern, equatorial (30 km) and Antarctic points.
sites=[32.990254 -106.974998 1400; 32.990254 -106.974998 4900; ...
    31.044839 -103.536106 901; 70 25 0; -40 150 200; 1 -60 30000; -80 -100 5000];
if generation==14
    dates=[2020.0 2022.5 2025.0 2027.45 2028.9 2030.0];
else
    dates=2020.0;
end
worst=0;
for d=dates
    if generation==14, [g,h]=IGRF14(d); else, [g,h]=IGRF13; end
    for k=1:size(sites,1)
        [~,B]=magneticFieldIgrf([sites(k,1:2)'*pi/180; sites(k,3)],g,h,13);
        reference=igrfmagm(sites(k,3),sites(k,1),sites(k,2),d,generation);
        worst=max(worst,norm(B*1e9-reference(:)));
    end
end
assert(worst<0.01,'MagneticFieldCheck:Toolbox', ...
    'IGRF-%d differs from igrfmagm by %.3g nT.',generation,worst);
metrics.WorstDifferenceNT=worst;
metrics.Dates=dates;
end

function metrics=checkDates()
[g1,h1]=IGRF14(2025.0);
[ga,ha]=IGRF14(2025.0-1e-9);
[gb,hb]=IGRF14(2025.0+1e-9);
jump=max(abs([ga(:)-g1(:); gb(:)-g1(:); ha(:)-h1(:); hb(:)-h1(:)]))*1e9;
assert(jump<1e-6,'MagneticFieldCheck:Continuity','IGRF14 jumps %.3g nT at 2025.0.',jump);
refused=0;
for d=[2019.99 2030.01]
    try
        IGRF14(d);
    catch exception
        refused=refused+strcmp(exception.identifier,'IGRF14:DecimalYear');
    end
end
assert(refused==2,'MagneticFieldCheck:Range','Dates outside 2020.0-2030.0 must be refused.');
metrics=struct('JumpAt2025NT',jump);
end

function metrics=checkSettings(navigationDirectory)
run(fullfile(navigationDirectory,'settings','environment','magneticFieldSettings.m'));
[g,h]=IGRF14(Environment.IGRF.DecimalYear);
assert(isequal(Environment.IGRF.g,g) && isequal(Environment.IGRF.h,h) && ...
    Environment.IGRF.order==13 && isequal(Environment.IGRF.AnomalyNED,zeros(3,1)), ...
    'MagneticFieldCheck:Settings','Settings must load IGRF-14 at their date, degree 13, zero anomaly.');
metrics=struct('DecimalYear',Environment.IGRF.DecimalYear);
end
