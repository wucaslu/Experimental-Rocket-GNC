%% Onboard sensor calibration (review item NAV-18)
% NavCalibration parameterizes the 'Calibration Correction' block in
% Navigation/State Estimation. It corrects the raw gyro, accelerometer and
% magnetometer samples, then rotates them into the body frame, before the
% MEKF and the Launch Detector (functions/aux_MEKF/navCalibrationCorrect.m).
% Choose the source with NavCalibrationSource in the calling workspace, like
% SensorErrorProfile (clear it to return to the default):
%   'none' (default)  no correction: the MEKF receives the raw sensor outputs,
%                     exactly as before NAV-18. With SensorErrorProfile =
%                     'calibrated' the sensors already stand for calibrated
%                     ones, so 'none' is the consistent choice there.
%   'file'            a bench calibration. NavCalibrationFile names a .mat
%                     file holding either a ready struct NavCalibration, or
%                     cal and report (as saved by runImuCalibration),
%                     optionally calMag (imuMagCalibrate) and bodyRotation
%                     (imuBodyAlignment, calibration frame -> body).
%   'simulated'       calibrate the active simulated sensors (Sensor, e.g. the
%                     'stressed' profile) with a simulated bench session of
%                     tests T2/T3/T4 and T10 (imuSimulatedBenchCalibration,
%                     about 10 s; NavCalibrationSeed, default 1). Monte Carlo
%                     recalibrates every dispersed sensor set.
% When the correction is on, rocketPlantMain.m switches off the MEKF's own
% g-sensitivity compensation if the correction already removes it (NAV-30),
% and takes the MEKF error budget from NavCalibration.Uncertainty when known.
% Run by rocketPlantMain.m after sensorSettings.m (needs rocketNavigationDir
% and Sensor).
if exist('NavCalibrationSource','var')
    navCalibrationSourceName = lower(char(NavCalibrationSource));
else
    navCalibrationSourceName = 'none';
end
NavCalibrationInfo = 'none (raw sensor outputs)';   % text description (not a block parameter)
switch navCalibrationSourceName
    case 'none'
        NavCalibration = navCalibrationIdentity();
    case 'file'
        assert(exist('NavCalibrationFile','var') && isfile(NavCalibrationFile), ...
            'NavCalibration:File', ...
            'NavCalibrationSource = ''file'' needs NavCalibrationFile, an existing .mat file.');
        navCalibrationData = load(NavCalibrationFile);
        NavCalibrationInfo = NavCalibrationFile;
        if isfield(navCalibrationData,'NavCalibration')
            NavCalibration = navCalibrationData.NavCalibration;
        else
            assert(isfield(navCalibrationData,'cal'),'NavCalibration:FileContent', ...
                '%s holds neither NavCalibration nor cal.',NavCalibrationFile);
            addpath(fullfile(rocketNavigationDir,'functions','aux_Calibration'));
            navCalibrationParts = {[],eye(3),[]};
            if isfield(navCalibrationData,'calMag'), navCalibrationParts{1} = navCalibrationData.calMag; end
            if isfield(navCalibrationData,'bodyRotation'), navCalibrationParts{2} = navCalibrationData.bodyRotation; end
            if isfield(navCalibrationData,'report'), navCalibrationParts{3} = navCalibrationData.report; end
            NavCalibration = imuNavigationCalibration(navCalibrationData.cal,navCalibrationParts{1}, ...
                navCalibrationParts{2},NavCalibrationFile,navCalibrationParts{3},'file');
        end
    case 'simulated'
        addpath(fullfile(rocketNavigationDir,'functions','aux_Calibration'));
        if ~exist('NavCalibrationSeed','var'), NavCalibrationSeed = 1; end
        [NavCalibration,navCalibrationRun] = imuSimulatedBenchCalibration(Sensor, ...
            struct('Seed',NavCalibrationSeed));
        NavCalibrationInfo = navCalibrationRun.Description;
    otherwise
        error('NavCalibration:Source', ...
            'Unknown NavCalibrationSource ''%s'' (use ''none'', ''file'' or ''simulated'').', ...
            navCalibrationSourceName);
end
fprintf('Navigation calibration: %s.\n',NavCalibrationInfo);
clear navCalibrationSourceName navCalibrationData navCalibrationParts navCalibrationRun
