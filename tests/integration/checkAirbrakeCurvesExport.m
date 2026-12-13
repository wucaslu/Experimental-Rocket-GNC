function report = checkAirbrakeCurvesExport(options)
%CHECKAIRBRAKECURVESEXPORT Checks of the mode 5 C++ export (review item CTL-04).
% report = checkAirbrakeCurvesExport() initializes the Calisto
% rocketpy-airbrakes vehicle in a function workspace, exports its mode 5
% reference curves with rocketAirbrakeExportCurves to a temporary folder and
% checks:
%   X1 the float32 tables read back from the header equal the exported ones,
%   X2 the header CRC-32 equals the CRC of the tables read back,
%   X3 float32 rounding changes the command by at most 1e-3 (401 points),
%   X4 the header compiles with the hand-written algorithm
%      (cpp/include/airbrake/curve_command.hpp) under
%      g++ -std=c++17 -Wall -Wextra -Werror, including its static_asserts,
%   X5 the C++ self-test (cpp/tests/test_reference_curves.cpp)
%      passes: checksum, MATLAB test cases, non-finite inputs,
%   X6 (info) command change of a 101-point table, below 2700 m and above.
% X4 and X5 are INFO when no g++ is found. options.Compiler sets the g++
% path. Writes only to a temporary folder. Runtime: about 30 s.
if nargin<1, options=struct(); end
navigationDirectory=fileparts(fileparts(fileparts(mfilename('fullpath'))));
rows=struct('Id',{},'Name',{},'Value',{},'Expected',{},'Tolerance',{},'Result',{},'Source',{});
work=tempname; mkdir(fullfile(work,'airbrake'));
cleaner=onCleanup(@() rmdir(work,'s')); %#ok<NASGU>

%% Vehicle (function workspace; base-workspace selectors untouched)
[Airbrake,CdLookup]=calistoAirbrake(navigationDirectory);
headerFile=fullfile(work,'airbrake','reference_curves.hpp');
info=rocketAirbrakeExportCurves(headerFile,Airbrake,CdLookup,struct('Source','checkAirbrakeCurvesExport'));
text=fileread(headerFile);

%% X1, X2: read back
blocks=regexp(text,'\{\{\s*//\s*(speedClosedMps|speedOpenMps)(.*?)\}\}','tokens');
names=cellfun(@(c) c{1},blocks,'UniformOutput',false);
readValues=@(name) single(str2double(regexp(blocks{strcmp(names,name)}{2}, ...
    '-?[\d.]+(?:[eE][-+]?\d+)?(?=f)','match')))';
closed=readValues('speedClosedMps'); open=readValues('speedOpenMps');
same=isequal(closed,single(info.Curves.SpeedClosed)) && isequal(open,single(info.Curves.SpeedOpen));
add('X1','Float32 tables read back from the header equal the exported tables (bitwise)', ...
    [numel(closed) numel(open)],[info.Points info.Points],'equal',same,'header text');
crcText=regexp(text,'0x([0-9A-F]{8})u\s*//\s*crc32','tokens','once');
targetF=single(info.Curves.TargetAGL); padF=single(info.Curves.LaunchAltitudeMSL);
crcBack=crcFloats([targetF;padF;closed;open]);
add('X2','Header CRC-32 equals the CRC of the tables read back', ...
    double(hex2dec(crcText{1})),double(crcBack),'equal',hex2dec(crcText{1})==double(crcBack),'header text');

%% X3: float32 rounding
add('X3','Command change from float32 rounding, 401 points (max over a dense grid)', ...
    info.MaxLevelDifference,0,'<= 1e-3',info.MaxLevelDifference<=1e-3,'rocketAirbrakeExportCurves');

%% X4, X5: compile and run the C++ self-test
compiler=findCompiler(options);
if isempty(compiler)
    add('X4','C++17 header compiles with the algorithm (g++ not found)',NaN,1,'info',[],'g++');
    add('X5','C++ self-test passes (g++ not found)',NaN,1,'info',[],'g++');
else
    exe=fullfile(work,'test_reference_curves.exe');
    cpp=fullfile(navigationDirectory,'cpp');
    cmd=sprintf('"%s" -std=c++17 -Wall -Wextra -Werror -O2 -static -I"%s" -I"%s" "%s" -o "%s"', ...
        compiler,work,fullfile(cpp,'include'),fullfile(cpp,'tests','test_reference_curves.cpp'),exe);
    [status,out]=system(cmd);
    add('X4','C++17 header compiles with the algorithm (-Wall -Wextra -Werror, static_asserts)', ...
        status,0,'== 0',status==0,strtrim(out));
    if status==0
        [status,out]=system(['"' exe '"']);
        fprintf('%s',out);
        add('X5','C++ self-test passes (checksum, MATLAB test cases, non-finite inputs)', ...
            status,0,'== 0',status==0 && contains(out,'ALL PASS'),strtrim(out));
    else
        add('X5','C++ self-test passes (not run: compile failed)',NaN,0,'== 0',false,'');
    end
end

%% X6: coarse grid (information)
fine=rocketAirbrakeReferenceCurves(Airbrake,CdLookup,Airbrake.TargetApogeeAGL);
target=Airbrake.TargetApogeeAGL;
coarse=fine; coarse.Height=linspace(0,target,101)';
coarse.SpeedClosed=interp1(fine.Height,fine.SpeedClosed,coarse.Height);
coarse.SpeedOpen=interp1(fine.Height,fine.SpeedOpen,coarse.Height);
Af=Airbrake; Af.Curves=fine; Ac=Airbrake; Ac.Curves=coarse;
low=0; high=0;
for h=linspace(0,target,301)
    vC=interp1(fine.Height,fine.SpeedClosed,h); vO=interp1(fine.Height,fine.SpeedOpen,h);
    for s=-0.2:0.1:1.2
        v=vC+s*(vO-vC);
        d=abs(rocketAirbrakeCurveCommand(h,v,target,Af)-rocketAirbrakeCurveCommand(h,v,target,Ac));
        if h<=0.9*target, low=max(low,d); else, high=max(high,d); end
    end
end
add('X6','Command change of a 101-point table: below 90 % of the target, above it (the band narrows near the top)', ...
    [low high],[0 0],'info',[],'rocketAirbrakeCurveCommand');

%% Report
results={rows.Result};
failed=strcmp(results,'FAIL');
report=struct('Passed',~any(failed),'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'PassCount',nnz(strcmp(results,'PASS')),'FailCount',nnz(failed), ...
    'InfoCount',nnz(strcmp(results,'INFO')),'Checks',rows);
fprintf('checkAirbrakeCurvesExport: %d PASS, %d FAIL, %d INFO\n',report.PassCount,report.FailCount,report.InfoCount);
assert(report.Passed,'AirbrakeCurvesExport:Failed','Mode 5 export checks failed.');

    function add(id,name,value,expected,tolerance,passed,source)
        if isempty(passed)
            result='INFO';
        elseif passed
            result='PASS';
        else
            result='FAIL';
        end
        rows(end+1)=struct('Id',id,'Name',name,'Value',value,'Expected',expected, ...
            'Tolerance',tolerance,'Result',result,'Source',source);
        fprintf('%s %s %s: value %s, expected %s (%s)\n',result,id,name, ...
            mat2str(value,5),mat2str(expected,5),tolerance);
    end
end

function [Airbrake,CdLookup]=calistoAirbrake(navigationDirectory)
here=pwd; back=onCleanup(@() cd(here)); %#ok<NASGU>
cd(navigationDirectory);
RocketParameterSet='calisto'; %#ok<NASGU>
RocketScenario='rocketpy-airbrakes'; %#ok<NASGU>
RocketWeatherSource='rocketpy-airbrakes'; %#ok<NASGU>
RocketCdLookupSource='scenario'; %#ok<NASGU>
run(fullfile(navigationDirectory,'scripts','initialization','rocketPlantMain.m'));
end

function compiler=findCompiler(options)
compiler='';
if isfield(options,'Compiler') && ~isempty(options.Compiler)
    compiler=char(options.Compiler); return
end
[status,out]=system('where g++');
if status==0
    lines=strtrim(splitlines(strtrim(out)));
    compiler=lines{1}; return
end
candidates={'C:\msys64\mingw64\bin\g++.exe','C:\msys64\ucrt64\bin\g++.exe','C:\mingw64\bin\g++.exe'};
for k=1:numel(candidates)
    if isfile(candidates{k}), compiler=candidates{k}; return, end
end
end

function crc=crcFloats(values)
bytes=typecast(single(values(:)),'uint8');
crc=uint32(hex2dec('FFFFFFFF'));
poly=uint32(hex2dec('EDB88320'));
for k=1:numel(bytes)
    crc=bitxor(crc,uint32(bytes(k)));
    for b=1:8
        if bitand(crc,1), crc=bitxor(bitshift(crc,-1),poly); else, crc=bitshift(crc,-1); end
    end
end
crc=bitxor(crc,uint32(hex2dec('FFFFFFFF')));
end
