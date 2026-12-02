function report = checkBaroScaleIntegration(sourceFile,MEKF,GNSSConfig,outputDirectory)
%CHECKBAROSCALEINTEGRATION Check the embedded estimator's adaptation gates.
% Inputs: embedded sourceFile, MEKF/GNSS configuration structs and output path.
% Output: assertions on GNSS-loss freezing, reference collection and covariance.
% Synthetic inertial/pressure inputs exercise the same embedded function. No
% Simulink block, sensor calibration or persistent variable is modified.
source=fileread(sourceFile);
executable=fullfile(outputDirectory,'MEKF_Navigation.m');
fid=fopen(executable,'w'); assert(fid>=0); fwrite(fid,source); fclose(fid);
previousPath=path;
pathCleanup=onCleanup(@() path(previousPath)); %#ok<NASGU>
addpath(outputDirectory);
MEKF.baro_scale_enabled=true;
MEKF.baro_scale_min_height=100;
q=[0;0;0;1]; v=zeros(3,1); p=[0;0;-1000];
bg=zeros(3,1); ba=zeros(3,1); P=eye(16);
P(16,16)=0.01;
dt=0.02; h0=901; gyro=zeros(3,1); acc=[0;0;-9.80665];
mag=zeros(3,1); gpsPos=p; magRef=[1;0;0];
pOrigin=ISA_model(0,h0); pPad=91110;
cal=[pPad-pOrigin;2500]; profile=[0.94;0]; timer=-1;
pressure=baroScalePressure(p(3),h0,pPad,profile(1))+10;
initialVariance=P(16,16); initialPosition=p;
for k=1:500
    fix=[0;0;0;k*dt;2;2;5;0];
    [q,v,p,bg,ba,P,timer,~,cal,profile,diagnostics]=MEKF_Navigation( ...
        dt,gyro,acc,pressure,mag,h0,gpsPos,fix,magRef, ...
        q,v,p,bg,ba,P,false,true,false,10,timer,false,false, ...
        MEKF,cal,GNSSConfig,profile,zeros(4,1));
    assert(profile(1)==0.94 && diagnostics(6)==0 && diagnostics(9)==0);
    assert(isequal(bg,zeros(3,1)) && isequal(ba,zeros(3,1)));
end
assert(P(16,16)>initialVariance && norm(p-initialPosition)>0);
assert(max(abs(P-P'),[],'all')<1e-12 && min(eig(P))>=-1e-12);
lossVariance=P(16,16);

% A recent accepted position fix authorizes scale learning without velocity.
q=[0;0;0;1]; v=zeros(3,1); p=[0;0;-1000]; P=eye(16);
P(16,16)=0.01; profile=[0.94;5]; fix=[0;1;5;0.1;2;2;5;0];
[~,~,~,bg,ba,P,~,~,~,profile,diagnostics]=MEKF_Navigation( ...
    dt,gyro,acc,pressure,mag,h0,p,fix,magRef,q,v,p,bg,ba,P, ...
    false,true,true,10,-1,false,false,MEKF,cal,GNSSConfig,profile,zeros(4,1));
assert(profile(1)<0.94 && diagnostics(6)==1 && diagnostics(9)==1);
assert(isequal(bg,zeros(3,1)) && isequal(ba,zeros(3,1)));
assert(min(eig(P))>=-1e-12);

% Scale reference collection must work independently of legacy ISA zeroing.
MEKF.baro_zero_enabled=false;
q=[0;0;0;1]; p=zeros(3,1); profile=[1;-1]; cal=[0;0];
[~,~,~,~,~,~,~,~,cal,~,diagnostics]=MEKF_Navigation( ...
    dt,gyro,acc,pPad,mag,h0,p,fix,magRef,q,v,p,bg,ba,eye(16), ...
    false,true,false,10,-1,false,true,MEKF,cal,GNSSConfig,profile,zeros(4,1));
assert(cal(2)==1 && abs(diagnostics(8)-pPad)<1e-9 && diagnostics(6)==0);
oldCalibration=cal;
[~,~,~,~,~,~,~,~,cal]=MEKF_Navigation( ...
    dt,gyro,acc,-1,mag,h0,p,fix,magRef,q,v,p,bg,ba,eye(16), ...
    false,true,false,10,-1,false,true,MEKF,cal,GNSSConfig,profile,zeros(4,1));
assert(isequal(cal,oldCalibration));
report=struct('Passed',true,'GnssLossScaleFrozen',true, ...
    'GnssLossScaleVarianceIncreased',lossVariance>initialVariance, ...
    'PressureNavigationContinuesDuringGnssLoss',true, ...
    'PositionOnlyReferencePermitsLearning',true,'FlightImuBiasesFrozen',true, ...
    'ScaleReferenceIndependentOfLegacyZeroing',true,'NonpositivePadPressureRejected',true);
fid=fopen(fullfile(outputDirectory,'integration-checks.json'),'w'); assert(fid>=0);
fprintf(fid,'%s\n',jsonencode(report,'PrettyPrint',true)); fclose(fid);
end
