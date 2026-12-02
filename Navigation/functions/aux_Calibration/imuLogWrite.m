function imuLogWrite(log,file)
%IMULOGWRITE Write an IMU log in the bench-log format of the procedure.
% imuLogWrite(log,file) writes the log struct of imuLogRead or
% imuCalibrationSimulateLog (Time 1xN s, Acc 3xN m/s^2, Gyro 3xN rad/s,
% optional Mag 3xN T, Temperature 1xN degC and Label 1xN string) to file:
%   .csv  columns t, ax, ay, az, gx, gy, gz [, mx, my, mz] [, temp] [, label]
%         (procedure Appendix B), full double precision; NaN magnetometer
%         values (rows without a reading) are written as NaN
%   .mat  the struct itself, as variable "log"
% A simulated log written this way is read back by imuLogRead exactly like
% a real one, which is how the real-data path is verified.
[~,~,extension] = fileparts(file);
switch lower(extension)
    case '.mat'
        save(file,'log');
    case {'.csv','.txt'}
        T = table(log.Time(:),log.Acc(1,:).',log.Acc(2,:).',log.Acc(3,:).', ...
            log.Gyro(1,:).',log.Gyro(2,:).',log.Gyro(3,:).', ...
            'VariableNames',{'t','ax','ay','az','gx','gy','gz'});
        if isfield(log,'Mag') && ~isempty(log.Mag)
            T.mx = log.Mag(1,:).';
            T.my = log.Mag(2,:).';
            T.mz = log.Mag(3,:).';
        end
        if isfield(log,'Temperature') && ~isempty(log.Temperature)
            T.temp = log.Temperature(:);
        end
        if isfield(log,'Label') && ~isempty(log.Label)
            T.label = string(log.Label(:));
        end
        % writetable rounds to 15 significant digits; write full precision.
        fid = fopen(file,'w');
        assert(fid >= 0,'imuLogWrite:File','Cannot open %s for writing.',file);
        closeFile = onCleanup(@() fclose(fid));
        names = T.Properties.VariableNames;
        fprintf(fid,'%s\n',strjoin(names,','));
        hasLabel = any(strcmp(names,'label'));
        numeric = T{:,~strcmp(names,'label')};   % the label is always the last column
        format = strjoin(repmat({'%.17g'},1,size(numeric,2)),',');
        if hasLabel
            labels = T.label;
            labels(ismissing(labels)) = "";
            lines = compose(format,numeric) + "," + labels;
            fprintf(fid,'%s\n',lines);
        else
            fprintf(fid,[format '\n'],numeric.');
        end
    otherwise
        error('imuLogWrite:Format','Unsupported file type ''%s'' (use .csv or .mat).', ...
            extension);
end
end
