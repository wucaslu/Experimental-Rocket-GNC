function [y,truth] = imuCalibrationSimulate(X,u,options)
%IMUCALIBRATIONSIMULATE Synthetic calibration data with the Sensors error law.
% [y,truth] = imuCalibrationSimulate(X,u,options) applies the IMU chain of
% sensorSettings.m / the Sensors blocks to the true input u (3xN, body
% frame; rad/s for a gyro, m/s^2 for an accelerometer) sampled at X.Ts:
%   v = OR*u
%   y = v + ScaleFactor.*v + (NLScaleFactor*v).^2 + |Assymetry*v|
%       + Bias + Brown + White + Pink (+ GSensitivity*f for the gyro)
%   y = saturate(round(y/Quant)*Quant)
% X is Sensor.Gyro or Sensor.Acc after sensorBuildErrors (sensorSettings.m).
% The law is the one checked against the blocks by tests/integration/checkSensors.m
% (S1-S3). Noise is drawn from MATLAB's generator, not the blocks' seeds:
% statistically equivalent, not bit-identical. Latency (Delay) is ignored.
% options:
%   SpecificForce 3xN specific force at the IMU [m/s^2] (gyro g-sensitivity)
%   Noise         cellstr subset of {'White','Pink','Brown'} (all)
%   PinkFilter    {numerator, denominator} of the pink-noise filter
%                 (pinkFilterNumerator/Denominator of sensorSettings.m),
%                 required when 'Pink' is in Noise
%   Quantize      (true), Saturate (true)
%   Seed          random seed (1)
% truth fields: Deterministic (3xN, before noise and quantization), Bias
%   (3xN, Bias + Brown: the slowly varying bias), Noise (3xN, the
%   White + Pink part).
if nargin<3
    options = struct();
end
N = size(u,2);
noiseKinds = {'White','Pink','Brown'};
if isfield(options,'Noise'), noiseKinds = options.Noise; end
seed = 1;
if isfield(options,'Seed'), seed = options.Seed; end
stream = RandStream('mt19937ar','Seed',seed);

v = X.OR*u;
y = v + X.ScaleFactor.*v + (X.NLScaleFactor.*v).^2 + abs(X.Assymetry.*v) + X.Bias(:);
if isfield(X,'GSensitivity') && isfield(options,'SpecificForce') && ...
        ~isempty(options.SpecificForce)
    y = y + X.GSensitivity*options.SpecificForce;
end
truth.Deterministic = y;
brown = zeros(3,N);
noise = zeros(3,N);
% Fixed draw order (White, Pink, Brown) so a subset keeps the other streams.
white = randn(stream,3,N);
pink = randn(stream,3,N);
walk = randn(stream,3,N);
if any(strcmp(noiseKinds,'White'))
    noise = noise + X.Noise.White.Mean(:) + sqrt(X.Noise.White.Variance(:)).*white;
end
if any(strcmp(noiseKinds,'Pink'))
    assert(isfield(options,'PinkFilter'),'imuCalibrationSimulate:PinkFilter', ...
        'options.PinkFilter = {numerator, denominator} is required for pink noise.');
    pinkDrive = sqrt(X.Noise.Pink.Variance(:)).*pink;
    noise = noise + X.Noise.Pink.Mean(:) + ...
        filter(options.PinkFilter{1},options.PinkFilter{2},pinkDrive,[],2);
end
if any(strcmp(noiseKinds,'Brown'))
    brown = X.Noise.Brown.Mean(:) + cumsum(sqrt(X.Noise.Brown.Variance(:)).*walk,2);
end
y = y + brown + noise;
truth.Bias = X.Bias(:) + brown;
truth.Noise = noise;
if ~isfield(options,'Quantize') || options.Quantize
    y = round(y/X.Quant)*X.Quant;
end
if ~isfield(options,'Saturate') || options.Saturate
    y = min(max(y,X.LowerLim),X.UpperLim);
end
end
