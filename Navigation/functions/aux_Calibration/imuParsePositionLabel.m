function up = imuParsePositionLabel(label)
%IMUPARSEPOSITIONLABEL Up vector of a calibration position label.
% up = imuParsePositionLabel(label) converts labels such as "+x up",
% "-y+z up", "+x+y-z" or "[0.577 -0.577 0.577] up" (the forms produced by
% imuCalibrationDesign) into the unit up vector in the fixture frame.
% label may be a string array; up is then 3xP. Case and spaces are
% ignored; an unparsable label is an error.
label = string(label);
up = zeros(3,numel(label));
for p = 1:numel(label)
    text = lower(regexprep(label(p),'\s|up',''));
    numeric = regexp(text,'^\[(.*)\]$','tokens','once');
    if ~isempty(numeric)
        v = sscanf(strrep(numeric{1},',',' '),'%f');
    else
        tokens = regexp(text,'([+-])([xyz])','tokens');
        v = zeros(3,1);
        if ~isempty(tokens) && strlength(regexprep(text,'([+-])([xyz])','')) == 0
            for k = 1:numel(tokens)
                v(tokens{k}{2} - 'w') = v(tokens{k}{2} - 'w') + ...
                    (2*(tokens{k}{1} == '+') - 1);
            end
        end
    end
    assert(numel(v)==3 && norm(v) > 0,'imuParsePositionLabel:Label', ...
        'Cannot parse position label "%s".',label(p));
    up(:,p) = v/norm(v);
end
end
