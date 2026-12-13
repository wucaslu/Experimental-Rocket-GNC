function values = imuThermalEvaluate(model,temperature)
%IMUTHERMALEVALUATE Evaluate an imuThermalFit model at temperatures.
% values = imuThermalEvaluate(model,temperature) returns PxN parameter
% values at the temperatures (1xN, degC).
dT = temperature(:).' - model.ReferenceTemperature;
values = model.Coefficients*(dT.^((0:model.Order).'));
end
