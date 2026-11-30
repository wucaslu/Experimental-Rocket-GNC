function [C,info] = imuBodyAlignment(vSensor,vBody,weights)
%IMUBODYALIGNMENT Sensor-to-body rotation from paired reference directions.
% [C,info] = imuBodyAlignment(vSensor,vBody) solves Wahba's problem by SVD:
% the rotation C (sensor -> body) that minimizes sum(w_i*|vBody_i -
% C*vSensor_i|^2) for unit directions measured in the calibrated sensor
% frame (vSensor, 3xM) and the same directions known in the body frame
% (vBody, 3xM). Typical use: calibrated accelerometer means with the
% assembled airframe on its datum (level on V-blocks: gravity along body
% +z; vertical on the rail or a square: along body -x), giving the board
% mounting rotation that a sensor-only calibration cannot observe.
% At least two non-parallel directions are required; a third improves the
% estimate and allows a consistency check.
% info.AngleResidual (1xM, rad): angle between vBody_i and C*vSensor_i.
% The corrected body-frame input is then C*inv(K)*(y - b), i.e. the body
% frame matrix is K*C'.
M = size(vSensor,2);
assert(isequal(size(vBody),[3 M]) && M >= 2,'imuBodyAlignment:Size', ...
    'vSensor and vBody must be 3xM with M >= 2.');
if nargin<3 || isempty(weights)
    weights = ones(1,M);
end
a = vSensor./sqrt(sum(vSensor.^2,1));
b = vBody./sqrt(sum(vBody.^2,1));
B = (b.*weights)*a.';
[U,~,V] = svd(B);
C = U*diag([1 1 det(U)*det(V)])*V.';
info.AngleResidual = acos(min(1,max(-1,sum(b.*(C*a),1))));
end
