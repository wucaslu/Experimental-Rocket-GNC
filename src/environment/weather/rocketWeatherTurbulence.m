function [Weather,info] = rocketWeatherTurbulence(Weather)
%ROCKETWEATHERTURBULENCE Frozen Dryden turbulence field along height (ENV-13).
% Weather = rocketWeatherTurbulence(Weather) fills Weather.TurbulenceNED,
% which rocketWeatherWind adds to the mean wind at the vehicle's height.
% Optional info: HeightAGL [m], ScaleM and SigmaMps (n-by-3, axes u v w),
% HeadingRad (direction of u, clockwise from North).
% Inputs (flat numeric Weather fields):
%   TurbulenceW20 [m/s]: mean wind speed at 20 ft (6.1 m) that sets the
%       intensity; 0 = off (then TurbulenceNED is a 2x3 zero placeholder).
%       Typical values (MathWorks): light 15 kt = 7.72 m/s, moderate 30 kt,
%       severe 45 kt.
%   TurbulenceSeed: integer seed of a private Threefry stream (the global
%       RNG is not touched).
%   TurbulenceStepM, TurbulenceTopAGL [m]: uniform grid 0:step:top above
%       the launch site; heights outside it use the end rows.
%   WindAltitudeAGL, WindNED: mean wind; the field's longitudinal axis u
%       lies along the mean wind at 20 ft (North when calm), v to its right,
%       w down.
% Output: TurbulenceNED, n-by-3 air velocity toward N/E/D [m/s].
%
% Model: MIL-F-8785C Dryden forms as given on the MathWorks page "Dryden
% Wind Turbulence Model (Continuous)" (Aerospace Blockset), h in feet,
% clamped at 10 ft below:
%   h <= 1000 ft: L_w = h, L_u = L_v = h/(0.177+0.000823h)^1.2,
%                 sigma_w = 0.1 W20, sigma_u = sigma_v = sigma_w/(0.177+0.000823h)^0.4
%   h >= 2000 ft: L_u = L_v = L_w = 1750 ft and sigma_u = sigma_v = sigma_w =
%                 0.1 W20. The specification takes sigma from an exceedance
%                 table there; continuing the 1000-ft value is an assumption.
%   in between:   L and sigma blend linearly.
% The field is frozen (Taylor's hypothesis): sampled at the vehicle's
% height, its temporal spectrum scales with the vertical speed through it.
% Spatial shaping filters (unit-sigma states, then scaled by the local sigma):
%   H_u = sqrt(2L/pi)/(1+Ls),  H_v = H_w = sqrt(L/pi)(1+sqrt(3)Ls)/(1+Ls)^2,
% driven by white noise of intensity pi (unit one-sided PSD in rad/m) and
% discretized exactly per grid step (Van Loan), with L updated per step.
info=struct('HeightAGL',zeros(0,1),'ScaleM',zeros(0,3),'SigmaMps',zeros(0,3),'HeadingRad',0);
if ~isfield(Weather,'TurbulenceW20') || Weather.TurbulenceW20<=0
    Weather.TurbulenceNED=zeros(2,3);
    return
end
step=Weather.TurbulenceStepM;
height=(0:step:Weather.TurbulenceTopAGL).';
n=numel(height);
footToMetre=0.3048;
feet=max(height/footToMetre,10);
lowFeet=min(feet,1000);
shape=0.177+0.000823*lowFeet;
lowScale=[lowFeet./shape.^1.2, lowFeet./shape.^1.2, lowFeet];          % [ft]
sigmaW=0.1*Weather.TurbulenceW20;
lowSigma=[sigmaW./shape.^0.4, sigmaW./shape.^0.4, sigmaW*ones(n,1)];
blend=min(max((feet-1000)/1000,0),1);
scale=((1-blend).*lowScale+blend*1750)*footToMetre;                    % [m]
sigma=(1-blend).*lowSigma+blend*sigmaW;                               % [m/s]
stream=RandStream('Threefry','Seed',Weather.TurbulenceSeed);
noise={randn(stream,n,1),randn(stream,n,2),randn(stream,n,2)};
field=zeros(n,3);
intensity=pi;
for axis=1:3
    lastScale=NaN;
    for k=1:n
        L=scale(k,axis);
        [A,B,C]=shapingFilter(L,axis==1);
        if k==1
            P=steadyCovariance(A,intensity*(B*B.'));
            x=cholesky(P)*noise{axis}(1,:).';
        else
            if L~=lastScale
                m=size(A,1);
                M=expm([-A,intensity*(B*B.');zeros(m),A.']*step);
                Ad=M(m+1:end,m+1:end).';
                Qd=Ad*M(1:m,m+1:end);
                G=cholesky(0.5*(Qd+Qd.'));
                lastScale=L;
            end
            x=Ad*x+G*noise{axis}(k,:).';
        end
        field(k,axis)=sigma(k,axis)*(C*x);
    end
end
% Rotate (u,v) from the mean-wind axes at 20 ft into North/East.
reference=6.096;
northEast=zeros(1,2);
for k=1:2
    northEast(k)=rocketPlantInterpolate(Weather.WindAltitudeAGL,Weather.WindNED(:,k),reference);
end
heading=0;
if norm(northEast)>0.1, heading=atan2(northEast(2),northEast(1)); end
Weather.TurbulenceNED=[field(:,1)*cos(heading)-field(:,2)*sin(heading), ...
    field(:,1)*sin(heading)+field(:,2)*cos(heading),field(:,3)];
info=struct('HeightAGL',height,'ScaleM',scale,'SigmaMps',sigma,'HeadingRad',heading);
end

function [A,B,C]=shapingFilter(L,longitudinal)
if longitudinal
    A=-1/L; B=1; C=sqrt(2*L/pi)/L;
else
    K=sqrt(L/pi);
    A=[0 1;-1/L^2 -2/L]; B=[0;1]; C=[K/L^2,K*sqrt(3)/L];
end
end

function P=steadyCovariance(A,Q)
% Solve A*P + P*A' + Q = 0 without the Control System Toolbox.
m=size(A,1);
P=reshape(-(kron(eye(m),A)+kron(A,eye(m)))\Q(:),m,m);
P=0.5*(P+P.');
end

function G=cholesky(P)
G=chol(P+1e-15*eye(size(P,1)),'lower');
end
