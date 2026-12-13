function D = imuCalibrationDesign(name,options)
%IMUCALIBRATIONDESIGN Static positions of a multi-position IMU calibration.
% D = imuCalibrationDesign(name) returns the static orientations of a
% gravity tumble test (IEEE Std 1293 multipoint tumble; IEEE Std 1431 and
% IEEE Std 952 static positions for gyro bias and g-sensitivity):
%   'six'        the six faces of a calibration cube (+x, -x, +y, -y, +z,
%                -z up). Minimum set: bias, the full 3x3 scale-factor /
%                misalignment matrix and the own-axis quadratic term are all
%                observable (each axis sees +1 g, -1 g and 0 g).
%   'twentysix'  faces, edges (45 deg) and corners (54.7 deg) of a
%                rhombicuboctahedron fixture: each axis sees 0, +/-0.577,
%                +/-0.707 and +/-1 g, which separates the quadratic term from
%                bias and scale factor and adds redundancy for verification.
%   'custom'     the up vectors given in options.Up (3xP), e.g. parsed from
%                the position labels of a real log (imuParsePositionLabel).
% options.Heading [deg] (default 0) is the azimuth, clockwise from north,
% of the fixture direction that the default attitudes point north: every
% Rotation is turned by it about the vertical.
% Fields:
%   Name, Label (1xP cellstr), Up (3xP): unit vector of the fixture axis
%   pointing up, which is also the direction of the specific force at rest
%   (f = g*Up, in the fixture frame); Rotation (3x3xP): fixture -> local NED
%   attitude of each position (used for the full Earth-rate compensation
%   and for known-rotation gyro calibration; it is only valid if the operator
%   sets each position with that heading, e.g. against a fence on the plate).
% Positions are ordered so that opposite faces are adjacent: a slow bias
% drift then changes the scale-factor estimate least (see the procedure).
%
% D = imuCalibrationDesign(name,options) also predicts the standard
% uncertainty of the static estimates for white noise only, from
%   options.Gravity  local gravity [m/s^2] (imuLocalGravity)
%   options.Dwell    averaging time per position [s]
%   options.Acc, options.Gyro  Sensor.Acc / Sensor.Gyro (Noise.White.PSD,
%                    the one-sided noise density of sensorSettings.m)
%   options.Model    accelerometer model, 'linear' (default) or 'quadratic'
%                    (the quadratic term leaves the bias to the 0 g
%                    positions only, so its uncertainty grows)
% in D.Predicted.Acc (Bias [m/s^2], K [-] 3x3, K2 [1/(m/s^2)]) and
% D.Predicted.Gyro (Bias [rad/s], G [rad/s per m/s^2] 3x3). The mean of T
% seconds of one-sided density PSD has standard deviation PSD/sqrt(2*T).
% Colored noise (bias instability, random walk) makes the real uncertainty
% larger: compare with the Allan deviation at tau = Dwell.
if nargin<1 || isempty(name)
    name = 'six';
end
if nargin<2
    options = struct();
end
switch lower(name)
    case 'six'
        up = [1 -1 0 0 0 0; 0 0 1 -1 0 0; 0 0 0 0 1 -1];
    case 'twentysix'
        [i,j,k] = ndgrid(-1:1,-1:1,-1:1);
        v = [i(:) j(:) k(:)].';
        v = v(:,any(v,1));
        % Order: faces, then edges, then corners; each followed by its opposite.
        order = sum(abs(v),1);
        up = zeros(3,0);
        for n = 1:3
            group = v(:,order==n);
            used = false(1,size(group,2));
            for c = 1:size(group,2)
                if used(c), continue, end
                opposite = find(all(group == -group(:,c),1),1);
                up = [up group(:,c) group(:,opposite)]; %#ok<AGROW>
                used([c opposite]) = true;
            end
        end
        up = up./sqrt(sum(up.^2,1));
    case 'custom'
        assert(isfield(options,'Up') && size(options.Up,1)==3, ...
            'imuCalibrationDesign:Up','The custom design needs options.Up (3xP).');
        up = options.Up./sqrt(sum(options.Up.^2,1));
    otherwise
        error('imuCalibrationDesign:Name','Unknown design ''%s''.',name);
end
heading = 0;
if isfield(options,'Heading') && ~isempty(options.Heading)
    heading = options.Heading;
end
Rz = [cosd(heading) -sind(heading) 0; sind(heading) cosd(heading) 0; 0 0 1];
P = size(up,2);
D.Name = lower(name);
D.Up = up;
D.Label = cell(1,P);
D.Rotation = zeros(3,3,P);
axisNames = 'xyz';
for p = 1:P
    nonzero = abs(up(:,p)) > 1e-9;
    onLattice = max(abs(abs(up(nonzero,p)) - 1/sqrt(nnz(nonzero)))) < 1e-9;
    if onLattice
        label = '';
        for a = 1:3
            if up(a,p) > 1e-9
                label = [label '+' axisNames(a)]; %#ok<AGROW>
            elseif up(a,p) < -1e-9
                label = [label '-' axisNames(a)]; %#ok<AGROW>
            end
        end
        D.Label{p} = [label ' up'];
    else
        D.Label{p} = sprintf('[%.3f %.3f %.3f] up',up(:,p));
    end
    D.Rotation(:,:,p) = Rz*attitudeFromUp(up(:,p));
end

if isfield(options,'Dwell') && isfield(options,'Gravity')
    g = options.Gravity;
    F = g*up;
    if isfield(options,'Acc')
        sigma = options.Acc.Noise.White.PSD(:)/sqrt(2*options.Dwell);
        sigma = sigma.*ones(3,1);
        D.Predicted.Acc.Bias = zeros(3,1);
        D.Predicted.Acc.K = zeros(3,3);
        D.Predicted.Acc.K2 = zeros(3,1);
        quadratic = isfield(options,'Model') && strcmpi(options.Model,'quadratic');
        D.Predicted.Acc.Model = 'linear';
        if quadratic, D.Predicted.Acc.Model = 'quadratic'; end
        for row = 1:3
            A = [F.' ones(P,1)];
            if quadratic
                A = [A (F(row,:).^2).']; %#ok<AGROW>
            end
            C = sigma(row)^2*inv(A.'*A); %#ok<MINV>
            s = sqrt(diag(C));
            D.Predicted.Acc.K(row,:) = s(1:3).';
            D.Predicted.Acc.Bias(row) = s(4);
            if quadratic
                D.Predicted.Acc.K2(row) = s(5);
            end
        end
    end
    if isfield(options,'Gyro')
        sigma = options.Gyro.Noise.White.PSD(:)/sqrt(2*options.Dwell);
        sigma = sigma.*ones(3,1);
        D.Predicted.Gyro.Bias = zeros(3,1);
        D.Predicted.Gyro.G = zeros(3,3);
        A = [ones(P,1) F.'];
        for row = 1:3
            C = sigma(row)^2*inv(A.'*A); %#ok<MINV>
            s = sqrt(diag(C));
            D.Predicted.Gyro.Bias(row) = s(1);
            D.Predicted.Gyro.G(row,:) = s(2:4).';
        end
    end
end
end

function R = attitudeFromUp(up)
% Fixture -> NED rotation with the fixture vector "up" pointing up (-D) and
% the most horizontal fixture axis projected onto north.
down = -up/norm(up);
[~,i] = min(abs(down));
h = zeros(3,1);
h(i) = 1;
north = h - (h.'*down)*down;
north = north/norm(north);
east = cross(down,north);
R = [north.'; east.'; down.'];   % rows: NED axes in fixture coordinates
end
