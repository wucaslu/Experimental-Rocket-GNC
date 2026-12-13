function out = navObsRecorder(command, varargin)
%NAVOBSRECORDER Store of the MEKF's own linear model during a replay (NAV-27).
% Called only by the patched copies of the MEKF block code and of
% updateVector3/updateScalar/injectError that navObsRecord writes to a
% temporary folder; flight code never calls it.
%   navObsRecorder('reset', n)            start a record of n steps
%   navObsRecorder('step', k)             the following calls belong to step k
%   navObsRecorder('predict', Phi, Qd, C_nb, f_b, omega_b, zeroUpdate, estimate_bias, dt)
%   navObsRecorder('tag', name)           name of the next measurement update
%   navObsRecorder('update', H, R, eg, ea, es, K16pre, K16post, nx)
%   navObsRecorder('attitude_reset', dtheta)
%   records = navObsRecorder('get');      navObsRecorder('clear')
% records{k} is a struct: Phi, Qd, C, f, w, Pad, Estimate, Dt and Updates, a
% cell of structs in filter order with Tag, H, R, Eg, Ea, Es (the gain rows
% the block left open for the gyro bias, accelerometer bias and scale s),
% C16 (factor the scale-step bound applied to the s gain row, 1 = none) and
% DTheta (the attitude correction injected after the update).
persistent records step tag
out = [];
switch command
    case 'reset'
        records = cell(varargin{1},1); step = 0; tag = '';
    case 'step'
        step = varargin{1};
        records{step} = struct('Phi',[],'Qd',[],'C',[],'f',[],'w',[],'Pad',false, ...
            'Estimate',false,'Dt',0,'Updates',{{}});
    case 'predict'
        if isempty(step) || step == 0, return; end
        r = records{step};
        [r.Phi, r.Qd, r.C, r.f, r.w] = varargin{1:5};
        r.Pad = logical(varargin{6}); r.Estimate = logical(varargin{7}); r.Dt = varargin{8};
        records{step} = r;
    case 'tag'
        tag = varargin{1};
    case 'update'
        if isempty(step) || step == 0, return; end
        [H, R, eg, ea, es, k16pre, k16post, nx] = varargin{:};
        if isscalar(R), R = R*eye(size(H,1)); end
        c16 = 1;
        if nx > 15
            if ~es
                c16 = 0;
            else
                nz = find(abs(k16pre) > 0, 1);
                if ~isempty(nz), c16 = k16post(nz)/k16pre(nz); end
            end
        end
        assert(~isempty(tag),'NavObservability:Tag', ...
            'A measurement update without a tag: the MEKF patch missed a call site.');
        records{step}.Updates{end+1} = struct('Tag',tag,'H',H,'R',R,'Eg',logical(eg), ...
            'Ea',logical(ea),'Es',logical(es),'C16',c16,'DTheta',zeros(3,1));
        tag = '';
    case 'attitude_reset'
        if isempty(step) || step == 0 || isempty(records{step}.Updates), return; end
        records{step}.Updates{end}.DTheta = varargin{1};
    case 'get'
        out = records;
    case 'clear'
        records = {}; step = 0; tag = '';
    otherwise
        error('NavObservability:Recorder','Unknown recorder command %s.',command);
end
end
