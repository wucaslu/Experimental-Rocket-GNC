classdef rocketMonteCarloUniforms < handle
%ROCKETMONTECARLOUNIFORMS Source of the uniform draws of rocketMonteCarloSample.
% U = rocketMonteCarloUniforms(STREAM) forwards rand and randi to the RandStream
% STREAM, so every draw is the one the sampler made before this class existed.
% U = rocketMonteCarloUniforms(STREAM,POINT) serves the continuous draws
% (rand) from the row vector POINT, one Sobol point in (0,1), in the order they
% are requested; randi (the integer noise seeds) always comes from STREAM. The
% optional effects draw from their own Threefry substreams, not through this
% class (rocketMonteCarloSample, review item INT-09). The sampler's draws are inverse-CDF transforms of uniforms, so a
% quasi-random point maps to the same distributions as pseudo-random numbers.
% rand(U,SIZE) takes a size vector, as the sampler always calls it. A request
% beyond the length of POINT raises RocketMC:SobolDimensions.
    properties (SetAccess = private)
        Stream
        Point = []
        Used = 0
    end
    methods
        function obj = rocketMonteCarloUniforms(stream,point)
            obj.Stream = stream;
            if nargin > 1 && ~isempty(point)
                obj.Point = reshape(double(point),1,[]);
            end
        end
        function u = rand(obj,varargin)
            if isempty(obj.Point)
                u = rand(obj.Stream,varargin{:});
                return
            end
            sz = [varargin{:}];
            if isscalar(sz),sz = [sz sz];end
            n = prod(sz);
            assert(obj.Used + n <= numel(obj.Point),'RocketMC:SobolDimensions', ...
                ['The sampler needs more than %d Sobol dimensions; raise ' ...
                'options.SobolDimensions.'],numel(obj.Point));
            u = reshape(obj.Point(obj.Used + (1:n)),sz);
            obj.Used = obj.Used + n;
        end
        function r = randi(obj,varargin)
            r = randi(obj.Stream,varargin{:});
        end
    end
end
