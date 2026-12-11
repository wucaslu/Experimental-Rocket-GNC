function report = checkNavigationObservability(outputDirectory)
%CHECKNAVIGATIONOBSERVABILITY Checks of the NAV-27 observability tool.
% report = checkNavigationObservability() checks the functions in
% functions/aux_Observability and runNavObservability:
%   S  synthetic cases, no simulation:
%      S1 a level stationary pad with zero-velocity, zero-rate, accelerometer
%         and zero-position updates cannot tell a tilt from a horizontal
%         accelerometer bias (the Gramian is zero along that direction); a
%         direction measurement of the nose removes it; with scale-factor
%         states, the axial scale factor and the axial bias alias on one pose;
%      S2 navObsCovariance with every gain row open equals a textbook
%         Kalman filter on random records;
%      S3 closed gain rows (frozen biases and s) leave their own covariance
%         block unchanged by an update (the Joseph form with zero rows);
%   F  one nominal IREC flight ('stressed', ignition + 30 s):
%      F1 the replay of the MEKF block code reproduces the logged covariance;
%      F2 the as-built covariance rebuilt from the records equals the log;
%      F3 s has no information on the pad (dp/ds = 0 at the pad height);
%      INFO rows: the per-phase results the review item NAV-27 rests on.
% report = checkNavigationObservability(outputDirectory) also writes
% navigation-observability-checks.json. The model is loaded but never
% modified or saved. Rows marked INFO are reported but never fail.
% Runtime: about 3-6 min (one model build and one flight).

if nargin < 1, outputDirectory = ''; end
navigationDirectory = fileparts(fileparts(mfilename('fullpath')));
previousPath = path;
cleanup = onCleanup(@() path(previousPath)); %#ok<NASGU>
addpath(fullfile(navigationDirectory,'functions','aux_Observability'), ...
    fullfile(navigationDirectory,'functions','aux_math'), navigationDirectory);
rows = struct('Id',{},'Name',{},'Value',{},'Expected',{},'Tolerance',{}, ...
    'Result',{},'Source',{});

%% S1 stationary pad
g = 9.80665; dt = 0.02; f = [0; 0; -g];          % level, body = NED, at rest
F = zeros(19); F(1:3,10:12) = -eye(3); F(4:6,1:3) = -skew3(f); F(4:6,13:15) = -eye(3);
F(7:9,4:6) = eye(3);
Phi16 = eye(16) + F(1:16,1:16)*dt;
padUpdates = {upd('zupt',sel(4:6),1e-4), upd('zaru',sel(10:12),9e-6), ...
    upd('acc',[skew3(f), zeros(3,9), eye(3), zeros(3,1)],0.16), upd('zp',sel(7:9),1e-4)};
recs = repmat({rec(Phi16, zeros(16), eye(3), f, true, padUpdates, dt)},100,1);
W16 = navObsGramian(recs, 1, 100, struct('ScaleFactor',false));
d = zeros(16,1); d(1) = 1; d(13:15) = -skew3(f)*d(1:3);   % tilt about x with the bias that hides it
nullRatio = (d'*W16*d)/(d'*d*max(eig(W16)));
add('S1a','stationary pad: tilt/horizontal-bias direction unobservable',nullRatio,0,'< 1e-12', ...
    nullRatio < 1e-12,'d = [e_x; 0; 0; 0; -skew(f)*e_x; 0]');
railRecs = recs;
for k = 1:100
    railRecs{k}.Updates{end+1} = upd('rail',[-skew3([0;0;1]), zeros(3,13)],deg2rad(0.5)^2);
end
W16r = navObsGramian(railRecs, 1, 100, struct('ScaleFactor',false));
railRatio = (d'*W16r*d)/(d'*d*max(eig(W16r)));
add('S1b','with a nose-direction update the direction is observed',railRatio,0,'> 1e-6', ...
    railRatio > 1e-6,'rail-like update, 0.5 deg');
W19 = navObsGramian(recs, 1, 100, struct('ScaleFactor',true));
d19 = zeros(19,1); d19(19) = 1; d19(15) = -f(3);          % sf_z with the axial bias that hides it
sfRatio = (d19'*W19*d19)/(d19'*d19*max(eig(W19)));
add('S1c','one pose: axial scale factor aliases with the axial bias',sfRatio,0,'< 1e-12', ...
    sfRatio < 1e-12,'d = sf_z 1, ba_z -f_z');

%% S2 open gains equal a textbook Kalman filter
rng(7);
n = 30; recs = cell(n,1);
for k = 1:n
    A = 0.01*randn(16);
    u = {upd('mag',randn(3,16),diag(0.1 + rand(3,1))), upd('baro',randn(1,16),0.2 + rand)};
    recs{k} = rec(eye(16) + 0.02*randn(16), A*A', eye(3), f, false, u, dt);
end
P0 = diag(0.5 + rand(16,1));
Pw = navObsCovariance(recs, P0, 1, struct(), struct('Gains','open'));
P = P0;
for k = 1:n
    P = recs{k}.Phi*P*recs{k}.Phi' + recs{k}.Qd;
    for u = 1:numel(recs{k}.Updates)
        H = recs{k}.Updates{u}.H; R = recs{k}.Updates{u}.R;
        K = P*H'/(H*P*H' + R); P = (eye(16) - K*H)*P; P = 0.5*(P + P');
    end
end
kfError = max(max(abs(Pw(:,:,n) - P)))/max(abs(diag(P)));
add('S2','open gains equal a textbook Kalman filter',kfError,0,'< 1e-9',kfError < 1e-9, ...
    '30 random steps, 16 states');

%% S3 closed gain rows
u = upd('gnss',[zeros(3,6), eye(3), zeros(3,7)],1); u.Eg = false; u.Ea = false; u.Es = false;
r1 = {rec(eye(16), zeros(16), eye(3), f, false, {u}, dt)};
B = randn(16); P0 = B*B' + eye(16);
P1 = navObsCovariance(r1, P0, 1, struct(), struct('Gains','asbuilt'));
frozenChange = max(max(abs(P1(10:16,10:16,1) - P0(10:16,10:16))))/max(abs(diag(P0)));
add('S3','closed gain rows leave their covariance unchanged',frozenChange,0,'< 1e-12', ...
    frozenChange < 1e-12 && P1(7,7,1) < P0(7,7),'one position update, bias and s rows closed');

%% F flight
fr = runNavObservability(struct('Profiles',{{'stressed'}},'Verbose',true));
r = fr.Results(1);
add('F1','replay of the MEKF block code vs logged covariance',r.ReplayError,0,'<= 1e-6', ...
    r.ReplayError <= 1e-6,'max |dP|/sqrt(P_ii P_jj) over all steps');
add('F2','as built rebuilt from the records vs logged covariance',r.RebuildError,0,'<= 1e-9', ...
    r.RebuildError <= 1e-9,'navObsCovariance, Gains asbuilt');
win = @(name) r.Windows(strcmp({r.Windows.Name},name));
pad = win('pad'); boost = win('boost'); coast = win('whole coast');
add('F3','pad: no information on s',pad.Ratio(16),1,'>= 0.999',pad.Ratio(16) >= 0.999, ...
    'sigma_post/sigma_prior of s, pad window');
add('I1','whole coast: gyro bias ratio (1 = no information beyond the pad)',coast.Ratio16(10:12),1,'info',[], ...
    'freezing bg in flight loses nothing when close to 1');
add('I2','whole coast: accelerometer bias ratio',coast.Ratio16(13:15),1,'info',[],'16 filter states');
add('I3','boost / whole coast: scale factor ratio [x y z]',[boost.Ratio(17:19) coast.Ratio(17:19)],1,'info',[], ...
    'lateral scale factors have no specific force to act on');
add('I4','boost: s ratio',boost.Ratio(16),1,'info',[],'with GNSS');
S = r.WhatIf.Sigma; kApo = find(strcmp(r.WhatIf.Marks,'apogee'));
add('I5','apogee sigma ba_x: as built / estimated in flight',[S(1,kApo,13) S(2,kApo,13)],NaN,'info',[],'m/s^2');
add('I6','GNSS lost: apogee sigma Down, s frozen / s learned',r.GnssLoss.SigmaDown(:,end).',NaN,'info',[], ...
    sprintf('GNSS lost at %.2f s',r.GnssLoss.Time));
add('I7','attitude reset term: apogee attitude sigma with / without',r.ResetEffectAttitudeApogee,NaN,'info',[], ...
    'P <- G*P*G'', G = I - 0.5*skew(dtheta)');

%% Report
resultList = {rows.Result};
failed = strcmp(resultList,'FAIL');
report = struct('Passed',~any(failed),'CreatedUTC',char(datetime('now','TimeZone','UTC')), ...
    'PassCount',nnz(strcmp(resultList,'PASS')),'FailCount',nnz(failed), ...
    'InfoCount',nnz(strcmp(resultList,'INFO')),'Checks',rows);
if ~isempty(outputDirectory)
    if ~isfolder(outputDirectory), mkdir(outputDirectory); end
    fid = fopen(fullfile(outputDirectory,'navigation-observability-checks.json'),'w');
    assert(fid >= 0,'NavObservabilityCheck:Output','Cannot write the JSON report.');
    fwrite(fid,jsonencode(report,'PrettyPrint',true)); fclose(fid);
end
fprintf('Navigation observability checks: %d PASS, %d FAIL, %d INFO\n', ...
    report.PassCount,report.FailCount,report.InfoCount);
assert(report.Passed,'NavObservabilityCheck:Failed','Navigation observability checks failed: %s.', ...
    strjoin(unique({rows(failed).Id},'stable'),', '));

    function add(id,name,value,expected,tolerance,passed,source)
        if isempty(passed), result = 'INFO'; elseif passed, result = 'PASS'; else, result = 'FAIL'; end
        rows(end+1) = struct('Id',id,'Name',name,'Value',value,'Expected',expected, ...
            'Tolerance',tolerance,'Result',result,'Source',source);
        fprintf('%s %s %s: value %s, expected %s (%s)\n',result,id,name, ...
            mat2str(value,4),mat2str(expected,4),tolerance);
    end
end

function H = sel(idx)
H = zeros(numel(idx),16); H(:,idx) = eye(numel(idx));
end

function u = upd(tag, H, R)
if isscalar(R), R = R*eye(size(H,1)); end
u = struct('Tag',tag,'H',H,'R',R,'Eg',true,'Ea',true,'Es',false,'C16',1,'DTheta',zeros(3,1));
end

function r = rec(Phi, Qd, C, f, pad, updates, dt)
r = struct('Phi',Phi,'Qd',Qd,'C',C,'f',f,'w',zeros(3,1),'Pad',pad,'Estimate',pad, ...
    'Dt',dt,'Updates',{updates});
end
