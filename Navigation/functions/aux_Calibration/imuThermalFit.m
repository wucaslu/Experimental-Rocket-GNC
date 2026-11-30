function model = imuThermalFit(temperature,values,order,referenceTemperature)
%IMUTHERMALFIT Polynomial temperature model of calibration parameters.
% model = imuThermalFit(temperature,values,order,referenceTemperature) fits
%   v_i(T) = c_i0 + c_i1*(T - Tref) + ... + c_in*(T - Tref)^order
% to calibration parameters measured at M temperatures: temperature (1xM,
% degC) and values (PxM, one row per parameter, e.g. the three biases of a
% multi-position test repeated at each soak temperature). Use at least
% order + 2 temperatures so that the residual checks the model; IEEE Std
% 1293 / 1431 call the slopes the bias (or scale-factor) temperature
% sensitivity. referenceTemperature defaults to the mean temperature.
% model fields: Order, ReferenceTemperature, Coefficients (Px(order+1),
%   ascending powers), Std (Px(order+1), scaled by the residual variance
%   when there are spare temperatures), Residual (PxM), RmsResidual (Px1).
% Evaluate with imuThermalEvaluate(model,T).
if nargin<3 || isempty(order)
    order = 1;
end
temperature = temperature(:).';
M = numel(temperature);
assert(size(values,2)==M,'imuThermalFit:Size','values must be PxM.');
assert(M > order,'imuThermalFit:Temperatures', ...
    'Need more temperatures than the polynomial order.');
if nargin<4 || isempty(referenceTemperature)
    referenceTemperature = mean(temperature);
end
dT = temperature - referenceTemperature;
A = dT.'.^(0:order);
coefficients = (A\values.').';
residual = values - coefficients*A.';
dof = M - (order + 1);
C = inv(A.'*A);
if dof > 0
    s2 = sum(residual.^2,2)/dof;
else
    s2 = NaN(size(values,1),1);
end
model.Order = order;
model.ReferenceTemperature = referenceTemperature;
model.Coefficients = coefficients;
model.Std = sqrt(s2*diag(C).');
model.Residual = residual;
model.RmsResidual = sqrt(mean(residual.^2,2));
end
