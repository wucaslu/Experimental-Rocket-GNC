function [scales,register] = rocketUncertaintyDatabase(options,snapshot)
%ROCKETUNCERTAINTYDATABASE Default scales and traceable sampling inputs.
% With no arguments the first output is the structure used by the settings.
% With merged campaign options the second output reports effective scales.
% Pass manifest.nominal as the second input for sensor coefficient detail.
% Nominals and support refer to the draw before nonlinear model transforms.
% The initialized physical values live in manifest.nominal. Scale is sigma
% (CV for a multiplier) before truncation, not an observed standard deviation.
% Name, scale, unit, draw type, validation ID, dependencies / applicability.
definitions = {
    'DryMassRelative', .02, "1", "multiplier", "MASS", "Also scales dry inertia";
    'DryInertiaRelative', .05, "1", "multiplier", "MASS", "Additional to dry mass factor";
    'AirframeCenterOfMassM', .005, "m", "offset", "MASS", "Separate draw";
    'BodyRadiusRelative', .003, "1", "multiplier", "GEOMETRY", "Shared by body, nose and tail radii";
    'FinDimensionsRelative', .005, "1", "multiplier", "GEOMETRY", "One factor for four fin dimensions";
    'FinCantRad', deg2rad(.05), "rad", "offset", "GEOMETRY", "Separate draw";
    'FinLiftSlopeRelative', .03, "1", "multiplier", "AERO", "Separate draw";
    'DragAreaRelative', .05, "1", "multiplier", "AERO", "Axial drag only";
    'MotorDryMassRelative', .02, "1", "multiplier", "MASS", "Also scales dry motor inertia";
    'MotorInertiaRelative', .05, "1", "multiplier", "MASS", "Additional to dry motor mass factor";
    'MotorPositionM', .003, "m", "offset", "MASS", "Separate draw";
    'MotorDryCenterOfMassM', .003, "m", "offset", "MASS", "Separate draw";
    'GrainDensityRelative', .01, "1", "multiplier", "MOTOR", "Separate draw";
    'GrainDimensionsRelative', .003, "1", "multiplier", "MOTOR", "Shared geometry factor, also changes derived mass";
    'FuelMassRelative', .02, "1", "multiplier", "MOTOR", "Inactive with grain geometry";
    'OxidizerMassRelative', .02, "1", "multiplier", "MOTOR", "Requires positive oxidizer mass";
    'ExhaustVelocityRelative', .02, "1", "multiplier", "MOTOR", "Separate draw";
    'BurnTimeRelative', .02, "1", "multiplier", "MOTOR", "Separate draw";
    'RailLengthRelative', .01, "1", "multiplier", "SITE", "Separate draw";
    'LaunchInclinationRad', deg2rad(.25), "rad", "offset", "SITE", "Separate draw";
    'LaunchHeadingRad', deg2rad(1), "rad", "offset", "SITE", "Separate draw";
    'LaunchRollRad', deg2rad(1), "rad", "offset", "SITE", "Separate draw";
    'LaunchAltitudeM', 0, "m", "offset", "SITE", "Separate draw";
    'IgnitionTimeS', 0, "s", "offset", "SITE", "Separate draw";
    'CanopyCdSRelative', .10, "1", "multiplier", "RECOVERY", "Separate main and drogue draws";
    'CanopyInflationRelative', .10, "1", "multiplier", "RECOVERY", "Separate main and drogue draws";
    'RecoveryLagS', .10, "s", "offset", "RECOVERY", "Separate draws, lags clipped at zero";
    'MainTriggerAltitudeM', 10, "m", "offset", "RECOVERY", "Height clipped at zero";
    'TemperatureK', 3, "K", "offset", "ATM", "Separate draw";
    'PressureRelative', .01, "1", "multiplier", "ATM", "Separate draw";
    'LapseRateKpm', .0002, "K/m", "offset", "ATM", "Separate draw";
    'RelativeHumidity', .10, "1", "offset", "ATM", "Separate draw";
    'WindOffsetNED', [2;2;.25], "m/s", "offset", "WIND", "Separate draw";
    'WindShearNED', [.4;.4;.05], "m/s/km", "offset", "WIND", "Separate draw";
    'AdditionalGustRmsNED', [0;0;0], "m/s", "absolute", "WIND", "Absolute amplitude, random phases";
    'NavPositionNEDM', [.5;.5;1], "m", "offset", "INIT", "Separate draw";
    'NavVelocityNEDMps', [.1;.1;.1], "m/s", "offset", "INIT", "Separate draw";
    'NavAttitudeRad', deg2rad([1;1;2]), "rad", "offset", "INIT", "Unused for self-alignment";
    'NavGyroBiasRadps', .005*ones(3,1), "rad/s", "offset", "GYRO", "Separate draw";
    'NavAccelBiasMps2', .05*ones(3,1), "m/s^2", "offset", "ACCEL", "Separate draw";
    'SensorSystematicRelative', 1, "1", "profile", "SENSOR", "Shared IMU board rotation, profile-specific magnitudes";
    'ThrustMisalignmentRad', deg2rad(.1), "rad", "offset", "AXIS", "Uniform azimuth, disabled in replay mode";
    'ThrustOffsetM', 0, "m", "offset", "AXIS", "Uniform azimuth, disabled in replay mode";
    'MagneticAnomalyNT', [137;89;141], "nT", "offset", "FIELD", "One vector per flight";
    'SensorThermalOffsetK', 0, "K", "offset", "THERMAL", "Shared temperature offset, separate coefficient draws";
};
scales = cell2struct(definitions(:,2),definitions(:,1),1);
if nargout<2, return; end
if nargin==0, options=rocketMonteCarloSettings(); end
assert(isequal(sort(fieldnames(scales)),sort(fieldnames(options.Uncertainty))), ...
    'RocketMC:DatabaseFields','Supply merged campaign options including all scales.');
assert(ismember(string(options.UncertaintyDistribution),["uniform","normal-lognormal"]), ...
    'RocketMC:Distribution','Unknown distribution.');
uniform=strcmp(options.UncertaintyDistribution,'uniform');
if nargin>=2 && isfield(snapshot.Sensor,'Thermal')
    s=snapshot.Sensor;
    definitions=[definitions; {
        'Gyro.BiasPerK',s.Gyro.Thermal.BiasPerK,"rad/s/K","coefficient","THERMAL","BMI088 rev 1.9 Table 5";
        'Gyro.ScaleFactorPerK',s.Gyro.Thermal.ScaleFactorPerK,"1/K","coefficient","THERMAL","BMI088 rev 1.9 Table 5";
        'Acc.BiasPerK',s.Acc.Thermal.BiasPerK,"m/s^2/K","coefficient","THERMAL","BMI088 rev 1.9 Table 4";
        'Acc.ScaleFactorPerK',s.Acc.Thermal.ScaleFactorPerK,"1/K","coefficient","THERMAL","BMI088 rev 1.9 Table 4";
        'Baro.PressurePerK',s.Baro.Thermal.PressurePerK,"Pa/K","coefficient","BARO","MS5611 error band approximation"
    }];
end
rows=cell(size(definitions,1),1);
for i=1:numel(rows)
    [name,base,unit,kind,id,dependency]=definitions{i,:};
    if kind=="coefficient"
        value=abs(base(:))*double(options.Uncertainty.SensorThermalOffsetK>0);
    else
        value=options.Uncertainty.(name);
    end
    base=base(:);
    validateattributes(value,{'numeric'},{'size',size(base),'real','finite','nonnegative'});
    value=double(value);
    nominal=repmat(double(kind=="multiplier"),numel(value),1);
    if kind=="coefficient" && options.Uncertainty.SensorThermalOffsetK==0
        nominal=base;
    end
    if uniform
        law="uniform";
        lo=nominal-sqrt(3)*value;
        hi=nominal+sqrt(3)*value;
    elseif kind=="multiplier"
        law="truncated lognormal";
        s=sqrt(log1p(value.^2));
        lo=exp(-s.^2/2-options.TruncationSigma*s);
        hi=exp(-s.^2/2+options.TruncationSigma*s);
    else
        law="truncated normal";
        lo=nominal-options.TruncationSigma*value;
        hi=nominal+options.TruncationSigma*value;
    end
    if kind=="absolute", lo(:)=0; law="folded "+law; end
    if kind=="profile", law=law+" per unit profile magnitude"; end
    source="Project assumption (e244208 settings)";
    evidence="Assumed";
    if name=="ThrustMisalignmentRad"
        source="Le et al. 2021, doi:10.1007/s42405-021-00383-x";
        evidence="Literature proxy";
    elseif name=="MagneticAnomalyNT"
        source="NOAA WMM2025 error model, Table 3";
        evidence="Model proxy";
    elseif id=="THERMAL"
        source="SEN-21 decision 34, assumed offset and coefficient distributions";
    end
    if kind=="coefficient"
        source="Initialized sensor settings, default basis "+dependency;
        dependency="Shares temperature history, magnitude as sigma assumed";
        base=abs(base);
    elseif ~isequal(value,base)
        source="Campaign override of "+source;
        evidence="Overridden, unverified";
    end
    count=numel(value);
    expand=@(x) repmat(x,count,1);
    distribution=expand(law);
    distribution(value==0)="fixed";
    rows{i}=table(expand(string(name)),(1:count)',expand(unit),expand(kind), ...
        nominal,base,value,distribution,lo,hi,expand(dependency), ...
        expand(source),expand(evidence),expand(id),'VariableNames', ...
        {'Parameter','Component','Units','DrawType','NominalDraw','DefaultScale', ...
        'Scale','Distribution','LowerSupport','UpperSupport','Dependence', ...
        'Source','EvidenceStatus','ValidationID'});
end
register=vertcat(rows{:});
end
