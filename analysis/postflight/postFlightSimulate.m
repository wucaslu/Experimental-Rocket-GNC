function out = postFlightSimulate(modelName, vars, stopTime)
%POSTFLIGHTSIMULATE Fly NavigationRocketPlant with every interface logged (PA-15).
% out = postFlightSimulate(modelName, vars, stopTime) simulates the loaded
% model from 0 to stopTime (s, absolute model time) with the variables in
% vars (an initialized snapshot such as rocketPlantMain's), set through a
% Simulink.SimulationInput. The model is not modified or saved. Signal
% logging is added for this run only, on the output ports the post-flight
% figures need:
%   Enviroment 1..7 (q, w_B, f_B, pressure, p_NEU, v_NEU, B_B),
%   Sensors 1..8, GNC/Navigation 1..6, GNC/Control 1..2, Actuator 1.
% The model's own To Workspace logs (RocketPlantState, MekfCovariance,
% gnss_updates, FlightPhase, AirbrakeControl, ...) come with it.
% Logging does not change the flight (checkPostFlightAnalysis P4).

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
ports = {'Enviroment',1:7; 'Sensors',1:8; 'GNC/Navigation',1:6; 'GNC/Control',1:2; 'Actuator',1};
for b = 1:size(ports,1)
    for p = ports{b,2}
        addSignalsToLog(ls,[modelName '/' ports{b,1}],p);
    end
end
in = in.setLoggingSpecification(ls);
out = sim(in);
assert(isempty(out.ErrorMessage),'PostFlight:Simulation','%s',out.ErrorMessage);
end
