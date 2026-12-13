function [records, Preplay, info] = navObsRecord(flight)
%NAVOBSRECORD Replay the MEKF block code on a logged flight and record its
% linear model (review item NAV-27).
% [records, Preplay, info] = navObsRecord(flight) takes a navObsFlight
% result, writes patched copies of the current MEKF block code and of
% updateVector3, updateScalar and injectError to a temporary folder, and runs
% them closed-loop on the logged inputs (feedback through the block's own
% delays, from their initial conditions). The patches only add calls to
% navObsRecorder:
%   - after the covariance prediction: Phi, Qd and the propagated C_nb, f_b,
%     omega_b, the stationary and bias-learning flags and dt;
%   - before every measurement update call: a tag naming the measurement;
%   - in the update functions: H, R, and the gain rows left open after the
%     bias masks and the scale-step bound;
%   - in injectError: the attitude correction of the reset transform.
% So the records are the matrices the flight code itself used, with no
% second copy of its Jacobians. Each patch anchors on an exact line and
% fails with an error if the code has changed.
% records{k}: see navObsRecorder. Preplay [16 x 16 x n]: the replayed
% covariance. info.WorstCovarianceError: the largest |P_replay - P_log|
% over all steps and elements, each divided by sqrt(P_ii*P_jj) of the log.

n = numel(flight.Time);
w = flight.Wiring;
folder = tempname; mkdir(folder);
previousPath = path;
cleanup = onCleanup(@() cleanUp(folder, previousPath)); %#ok<NASGU>
writePatched(w.Script, folder);
addpath(folder);

% Closed-loop replay
nOut = numel(w.OutputNames);
covIndex = find(strcmp(w.OutputNames, w.CovarianceOutput));
args = flight.Args;
isSignal = strcmp({w.Args.Kind},'signal');
feedback = find(strcmp({w.Args.Kind},'feedback'));
feedbackOut = cellfun(@(o) find(strcmp(w.OutputNames,o)), {w.Args(feedback).Output});
signal = find(isSignal);
call = args;
Preplay = zeros(16,16,n);
navObsRecorder('reset', n);
outputs = cell(1,nOut);
for k = 1:n
    navObsRecorder('step', k);
    for i = signal, call{i} = args{i}(:,k); end
    [outputs{:}] = navobs_mekf(call{:});
    for j = 1:numel(feedback), call{feedback(j)} = outputs{feedbackOut(j)}; end
    Preplay(:,:,k) = outputs{covIndex};
end
records = navObsRecorder('get');
navObsRecorder('clear');
info = struct('WorstCovarianceError', navObsCovarianceError(Preplay, flight.Plog), ...
    'Steps', n, 'Patches', 'predict, tags, update gains, attitude reset');
end

function writePatched(script, folder)
% MEKF block code
code = splitlines(script);
code = renameFunction(code, 'navobs_mekf');
anchor = find(strcmp(strtrim(code),'P = Phi * P * Phi'' + Qd;'));
assert(numel(anchor) == 1 && strcmp(strtrim(code{anchor+1}),'P = 0.5 * (P + P'');'), ...
    'NavObservability:Patch','MEKF covariance prediction line not found: update navObsRecord.');
code = [code(1:anchor+1); {['    navObsRecorder(''predict'', Phi, Qd, C_nb, f_b, omega_b, ' ...
    'zeroUpdate, estimate_bias, dt);']}; code(anchor+2:end)];
tags = struct('z_zupt','zupt','z_zaru','zaru','z_acc','acc','z_zp','zp','u_rail','rail', ...
    'r_heading','mag','y_mag','mag','pressure_observation','baro','z_gps','gnss');
out = {}; calls = 0;
for i = 1:numel(code)
    line = code{i};
    if ~isComment(line) && ~isempty(regexp(line,'\<(updateVector3|updateScalar|updateVector6)\(','once'))
        assert(isempty(strfind(line,'updateVector6(')),'NavObservability:Patch', ...
            'The MEKF calls updateVector6: add it to navObsRecord.'); %#ok<STREMP>
        first = regexp(line,'(updateVector3|updateScalar)\(\s*(\w+)','tokens','once');
        if isempty(first) || isempty(first{2})
            first = regexp(code{i+1},'^\s*(\w+)','tokens','once');
            first = first{1};
        else
            first = first{2};
        end
        assert(isfield(tags,first),'NavObservability:Patch', ...
            'Unknown MEKF update (first argument %s): add its tag to navObsRecord.',first);
        indent = regexp(line,'^\s*','match','once');
        out{end+1,1} = sprintf('%snavObsRecorder(''tag'',''%s'');',indent,tags.(first)); %#ok<AGROW>
        line = regexprep(line,'\<(updateVector3|updateScalar)\(','navobs_$1(');
        calls = calls + 1;
    end
    out{end+1,1} = line; %#ok<AGROW>
end
assert(calls >= 6,'NavObservability:Patch','Only %d MEKF update calls found.',calls);
writeFile(folder,'navobs_mekf',out);

% Update functions and the attitude reset, patched from the files on the path
gainLine = 'K = mekfLimitScaleGain(K, r, estimate_scale, scale_step_bounds);';
specs = { ...
    'updateVector3', gainLine, 'H, R, estimate_bias, estimate_acc_bias, estimate_scale'
    'updateScalar',  gainLine, 'H, Rvar, estimate_bias, estimate_bias, estimate_scale'};
mekfFolder = fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))),'src','navigation','mekf');
for s = 1:size(specs,1)
    file = which(specs{s,1});
    assert(strcmp(fileparts(file),mekfFolder),'NavObservability:Path','%s is not the project MEKF version.',specs{s,1});
    code = splitlines(strrep(fileread(file),sprintf('\r\n'),newline));
    code = renameFunction(code, ['navobs_' specs{s,1}]);
    anchor = find(strcmp(strtrim(code),specs{s,2}));
    assert(numel(anchor) == 1,'NavObservability:Patch','Gain line not found in %s.',specs{s,1});
    indent = regexp(code{anchor},'^\s*','match','once');
    code = [code(1:anchor-1); {[indent 'K16pre = K(end,:);']}; code(anchor); ...
        {sprintf('%snavObsRecorder(''update'', %s, K16pre, K(end,:), size(P,1));',indent,specs{s,3})}; ...
        code(anchor+1:end)];
    hits = 0;
    for i = 1:numel(code)
        if ~isComment(code{i}) && contains(code{i},'injectError(')
            code{i} = strrep(code{i},'injectError(','navobs_injectError('); hits = hits + 1;
        end
    end
    assert(hits == 1,'NavObservability:Patch','injectError call not found in %s.',specs{s,1});
    writeFile(folder,['navobs_' specs{s,1}],code);
end
file = which('injectError');
assert(strcmp(fileparts(file),mekfFolder),'NavObservability:Path','injectError is not the project MEKF version.');
code = splitlines(strrep(fileread(file),sprintf('\r\n'),newline));
code = renameFunction(code, 'navobs_injectError');
anchor = find(strcmp(strtrim(code),'Greset = eye(size(P,1));'));
assert(numel(anchor) == 1,'NavObservability:Patch','Attitude reset not found in injectError.');
code = [code(1:anchor-1); {'    navObsRecorder(''attitude_reset'', dtheta);'}; code(anchor:end)];
writeFile(folder,'navobs_injectError',code);
end

function code = renameFunction(code, newName)
i = find(~cellfun(@isempty,regexp(code,'^\s*function\s','once')),1);
code{i} = regexprep(code{i},'(=\s*)\w+(\s*\()',['$1' newName '$2'],'once');
end

function tf = isComment(line)
tf = ~isempty(regexp(line,'^\s*%','once'));
end

function writeFile(folder, name, code)
fid = fopen(fullfile(folder,[name '.m']),'w');
assert(fid >= 0,'NavObservability:Write','Cannot write %s.',name);
fprintf(fid,'%s\n',code{:});
fclose(fid);
clear(name);
end

function cleanUp(folder, previousPath)
navObsRecorder('clear');
path(previousPath);
try
    rmdir(folder,'s');
catch
end
end
