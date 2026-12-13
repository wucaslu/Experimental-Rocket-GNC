function point = rocketMonteCarloSobolPoint(seed,replicate,runId,dimensions,order)
%ROCKETMONTECARLOSOBOLPOINT One point of an Owen-scrambled Sobol sequence.
% POINT = rocketMonteCarloSobolPoint(SEED,REPLICATE,RUNID,DIMENSIONS,ORDER)
% returns the RUNID-th point (1-based, so run 1 is the first point of the
% sequence) of the randomized Sobol sequence number REPLICATE, as a 1-by-
% DIMENSIONS row of numbers in (0,1). The scrambling (random linear matrix
% scramble plus digital shift, 'MatousekAffineOwen') is drawn from a private
% Threefry stream seeded by SEED and REPLICATE, so it is the same in every call
% and in every run of a campaign; each point alone is uniform on the unit cube.
% Independent REPLICATE values give independent randomizations, which is what
% a confidence interval needs. The first 2^m points of one replicate form a
% balanced net: use run counts that are powers of two.
% ORDER ([] = identity) is a permutation of 1:DIMENSIONS: the sampler's i-th
% request is served from Sobol dimension ORDER(i), so the most influential
% draws can take the best-distributed dimensions.
% The global random stream is left as found. Needs the Statistics and Machine
% Learning Toolbox (sobolset, scramble).
validateattributes(replicate,{'numeric'},{'scalar','integer','positive'});
validateattributes(runId,{'numeric'},{'scalar','integer','positive'});
validateattributes(dimensions,{'numeric'},{'scalar','integer','positive','<=',1111});
if nargin<5,order=[];end
assert(isempty(order) || (isvector(order) && numel(order)==dimensions && ...
    isequal(sort(order(:)).',1:dimensions)),'RocketMC:SobolOrder', ...
    'SobolOrder must be empty or a permutation of 1:SobolDimensions.');
scrambleStream=RandStream('Threefry','Seed',mod(double(seed)+1000003,2^32));
scrambleStream.Substream=replicate;
previous=RandStream.getGlobalStream;
restore=onCleanup(@() RandStream.setGlobalStream(previous));
RandStream.setGlobalStream(scrambleStream);
scrambled=scramble(sobolset(dimensions),'MatousekAffineOwen');
point=scrambled(runId,:);
if ~isempty(order),point=point(order(:).');end
end
