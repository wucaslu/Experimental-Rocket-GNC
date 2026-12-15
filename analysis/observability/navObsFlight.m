function flight = navObsFlight(modelName, vars, flightSeconds)
%NAVOBSFLIGHT Fly NavigationRocketPlant and log every MEKF input (NAV-27).
% flight = navObsFlight(modelName, vars, flightSeconds) simulates the loaded
% model from 0 to vars.Rocket.IgnitionTime + flightSeconds with the
% variables in vars (an initialized snapshot such as rocketPlantMain's or a
% runRocketMonteCarlo case), set through a Simulink.SimulationInput. The
% model is not modified. Signal logging is added for this run only: the
% source of every MEKF input that is a signal (navObsWiring) and the MEKF
% covariance output.
% flight fields:
%   Time [n x 1] (s), Ts (s): the MEKF steps (the covariance log);
%   Wiring: navObsWiring result; Args: one value per MEKF signature input,
%       [m x n] for a signal, the evaluated value for a constant, the
%       initial condition for feedback, the variable for a parameter;
%   Plog [16 x 16 x n]: the logged MEKF covariance after each step;
%   Events (s): Ignition, Liftoff, PadEnd (last step of the stationary
%       updates), Burnout (last positive truth thrust), Apogee (truth
%       maximum height), Stop; ApogeeHeightAGL (m);
%   MEKF: the filter settings of the run.

mekfBlock = [modelName '/GNC/Navigation/State Estimation/MEKF'];
w = navObsWiring(modelName, mekfBlock);
stopTime = vars.Rocket.IgnitionTime + flightSeconds;

wsInfo = whos(get_param(modelName,'ModelWorkspace'));
wsNames = {wsInfo.name};
in = Simulink.SimulationInput(modelName);
in = in.setModelParameter('InitFcn','','FastRestart','off','LoadExternalInput','off', ...
    'CaptureErrors','on','ReturnWorkspaceOutputs','on','StartTime','0', ...
    'StopTime',num2str(stopTime,17),'SimulationMode','normal');
names = fieldnames(vars);
for j = 1:numel(names)
    if ismember(names{j},wsNames)
        in = in.setVariable(names{j},vars.(names{j}),'Workspace',modelName);
    else
        in = in.setVariable(names{j},vars.(names{j}));
    end
end
ls = Simulink.Simulation.LoggingSpecification;
isSignal = strcmp({w.Args.Kind},'signal');
keys = arrayfun(@(a) sprintf('%s:%d',a.Block,a.Port),w.Args(isSignal),'UniformOutput',false);
[~, first] = unique(keys,'stable');
signalArgs = w.Args(isSignal); signalArgs = signalArgs(first);
for j = 1:numel(signalArgs)
    addSignalsToLog(ls,signalArgs(j).Block,signalArgs(j).Port);
end
chart = sfroot().find('-isa','Stateflow.EMChart','Path',mekfBlock);
covPort = chart.find('-isa','Stateflow.Data','Scope','Output','Name',w.CovarianceOutput).Port;
addSignalsToLog(ls,mekfBlock,covPort);
in = in.setLoggingSpecification(ls);
out = sim(in);
assert(isempty(out.ErrorMessage),'NavObservability:Simulation','%s',out.ErrorMessage);

% Logged signals by source block and port
ds = out.logsout;
logged = containers.Map();
for k = 1:ds.numElements
    e = ds.getElement(k);
    logged(sprintf('%s:%d',e.BlockPath.getBlock(1),e.PortIndex)) = e.Values;
end
covLog = logged(sprintf('%s:%d',mekfBlock,covPort));
t = covLog.Time(:);
Plog = covLog.Data;
if size(Plog,3) ~= numel(t), Plog = permute(Plog,[2 3 1]); end
assert(isequal(size(Plog),[16 16 numel(t)]),'NavObservability:Covariance', ...
    'Unexpected covariance log size %s.',mat2str(size(Plog)));
Ts = median(diff(t));

args = cell(1,numel(w.Args));
for i = 1:numel(w.Args)
    a = w.Args(i);
    switch a.Kind
        case 'signal'
            key = sprintf('%s:%d',a.Block,a.Port);
            assert(isKey(logged,key),'NavObservability:Log','Signal %s was not logged.',key);
            args{i} = onGrid(logged(key), t, Ts);
        case 'constant'
            args{i} = evalIn(a.Value, vars);
        case 'feedback'
            args{i} = evalIn(a.Initial, vars);
        case 'parameter'
            args{i} = vars.(a.Name);
    end
end

% Truth events
state = out.RocketPlantState; debug = out.RocketPlantDebug;
x = state.Data; tx = state.Time(:); dbg = debug.Data; td = debug.Time(:);
[apogeeHeight, kApo] = max(-x(:,3));
liftoff = tx(find(x(:,14) >= 1,1));
burnout = td(find(dbg(:,3) > 0 & td >= vars.Rocket.IgnitionTime,1,'last'));
zeroUpdate = args{strcmp(w.InputNames,'zeroUpdate')};
assert(~isempty(zeroUpdate),'NavObservability:ZeroUpdate','The MEKF has no zeroUpdate input.');
padEnd = t(find(zeroUpdate(1,:) > 0.5,1,'last'));
flight = struct('Time',t,'Ts',Ts,'Wiring',w,'Args',{args},'Plog',Plog, ...
    'Events',struct('Ignition',vars.Rocket.IgnitionTime,'Liftoff',liftoff,'PadEnd',padEnd, ...
    'Burnout',burnout,'Apogee',tx(kApo),'Stop',t(end)), ...
    'ApogeeHeightAGL',apogeeHeight,'MEKF',vars.MEKF);
end

function M = onGrid(ts, t, Ts)
% Value of a logged signal at each MEKF step (the sample of that step).
d = ts.Data; tt = ts.Time(:);
if ndims(d) == 3
    if size(d,3) ~= numel(tt), d = permute(d,[2 3 1]); end
    d = reshape(d,[],numel(tt));
elseif size(d,1) == numel(tt) && size(d,2) ~= numel(tt)
    d = d.';
elseif numel(tt) == 1
    d = d(:);
end
[tt, iu] = unique(tt,'last'); d = double(d(:,iu));
if numel(tt) == 1
    M = repmat(d,1,numel(t));
else
    M = interp1(tt, d.', t + 1e-6*Ts, 'previous', 'extrap').';
end
end

function value = evalIn(expression, vars)
% Evaluate a block parameter text with the run's variables in scope.
names__ = fieldnames(vars);
for i__ = 1:numel(names__)
    eval([names__{i__} ' = vars.(names__{i__});']);
end
value = eval(expression);
end
