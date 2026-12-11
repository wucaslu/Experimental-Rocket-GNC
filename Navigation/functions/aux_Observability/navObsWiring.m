function w = navObsWiring(modelName, mekfBlock)
%NAVOBSWIRING Where every input of the MEKF block comes from (NAV-27).
% w = navObsWiring(modelName, mekfBlock) reads the MATLAB Function block
% mekfBlock of the loaded model modelName and traces each input of its
% function signature back through subsystem Inports and Goto/From pairs:
%   'signal'    a block output to log (Block, Port);
%   'constant'  a Constant block (Value: its parameter text);
%   'feedback'  a one-step Delay, Unit Delay or Memory whose input is an
%               output of the MEKF itself, possibly through Zero-Order Holds
%               and Signal Specifications (Initial: its initial-condition
%               text; Output: the MEKF output name);
%   'parameter' a chart parameter (taken from the model variables by name).
% w has FunctionName, Script, InputNames and OutputNames (signature order),
% Args (one struct per input) and CovarianceOutput (the name of the 16x16
% covariance output, 'P_out'). Nothing in the model is changed.

chart = sfroot().find('-isa','Stateflow.EMChart','Path',mekfBlock);
assert(numel(chart) == 1,'NavObservability:Block','MEKF block not found: %s',mekfBlock);
script = strrep(chart.Script,sprintf('\r\n'),newline);
sig = regexp(script,'function\s*\[([^\]]*)\]\s*=\s*(\w+)\s*\(([^)]*)\)','tokens','once');
assert(~isempty(sig),'NavObservability:Signature','Cannot parse the MEKF function signature.');
clean = @(s) strtrim(strsplit(regexprep(strrep(s,'...',''),'\s+',''),','));
w = struct('FunctionName',sig{2},'Script',script,'OutputNames',{clean(sig{1})}, ...
    'InputNames',{clean(sig{3})},'Args',[],'CovarianceOutput','P_out');
assert(ismember(w.CovarianceOutput,w.OutputNames),'NavObservability:Covariance', ...
    'The MEKF has no output named %s.',w.CovarianceOutput);

inputs = chart.find('-isa','Stateflow.Data','Scope','Input');
outputs = chart.find('-isa','Stateflow.Data','Scope','Output');
params = chart.find('-isa','Stateflow.Data','Scope','Parameter');
mekfHandle = get_param(mekfBlock,'Handle');
args = repmat(struct('Name','','Kind','','Block','','Port',0,'Value','', ...
    'Initial','','Output',''),1,numel(w.InputNames));
for i = 1:numel(w.InputNames)
    name = w.InputNames{i};
    args(i).Name = name;
    data = inputs(strcmp({inputs.Name},name));
    if isempty(data)
        assert(any(strcmp({params.Name},name)),'NavObservability:Input', ...
            'Signature input %s is neither a port nor a parameter.',name);
        args(i).Kind = 'parameter';
        continue
    end
    [src, srcPort] = traceSource(modelName, mekfBlock, data.Port);
    type = get_param(src,'BlockType');
    switch type
        case 'Constant'
            args(i).Kind = 'constant';
            args(i).Value = get_param(src,'Value');
        case {'Delay','UnitDelay','Memory'}
            if strcmp(type,'Delay')
                assert(strcmp(get_param(src,'DelayLength'),'1') && ...
                    strcmp(get_param(src,'InitialConditionSource'),'Dialog'), ...
                    'NavObservability:Delay','Delay %s must be one step with a dialog initial condition.',src);
            end
            [fbBlock, fbPort] = traceSource(modelName, src, 1, true);
            assert(get_param(fbBlock,'Handle') == mekfHandle,'NavObservability:Feedback', ...
                'Delay %s is not fed by the MEKF.',src);
            out = outputs([outputs.Port] == fbPort);
            args(i).Kind = 'feedback';
            args(i).Block = src;
            args(i).Initial = get_param(src,'InitialCondition');
            args(i).Output = out.Name;
        otherwise
            args(i).Kind = 'signal';
            args(i).Block = src;
            args(i).Port = srcPort;
    end
end
w.Args = args;
end

function [src, port] = traceSource(modelName, block, portIndex, passThrough)
% Source block and output port of an input port, through virtual Inports
% and Goto/From pairs; with passThrough also through Zero-Order Holds and
% Signal Specifications (identities at the MEKF rate, used on the feedback
% paths; the replay-equals-log check would show any other behaviour).
if nargin < 4, passThrough = false; end
ph = get_param(block,'PortHandles');
line = get_param(ph.Inport(portIndex),'Line');
assert(line ~= -1,'NavObservability:Unconnected','Input %d of %s is not connected.',portIndex,block);
[src, port] = lineSource(line);
while true
    type = get_param(src,'BlockType');
    if strcmp(type,'Inport')
        parent = get_param(src,'Parent');
        assert(~strcmp(parent,modelName),'NavObservability:RootInport', ...
            'A MEKF input comes from a root-level Inport (%s).',src);
        n = str2double(get_param(src,'Port'));
        pph = get_param(parent,'PortHandles');
        [src, port] = lineSource(get_param(pph.Inport(n),'Line'));
    elseif passThrough && any(strcmp(type,{'ZeroOrderHold','SignalSpecification'}))
        pph = get_param(src,'PortHandles');
        [src, port] = lineSource(get_param(pph.Inport(1),'Line'));
    elseif strcmp(type,'From')
        gotoBlock = find_system(modelName,'FollowLinks','on','LookUnderMasks','all', ...
            'BlockType','Goto','GotoTag',get_param(src,'GotoTag'));
        assert(numel(gotoBlock) == 1,'NavObservability:Goto','Goto for %s not unique.',src);
        gph = get_param(gotoBlock{1},'PortHandles');
        [src, port] = lineSource(get_param(gph.Inport(1),'Line'));
    else
        src = getfullname(src);
        return
    end
end
end

function [src, port] = lineSource(line)
src = get_param(line,'SrcBlockHandle');
port = get_param(get_param(line,'SrcPortHandle'),'PortNumber');
end
