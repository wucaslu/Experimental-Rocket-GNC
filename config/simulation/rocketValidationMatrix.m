function matrix = rocketValidationMatrix(register,file)
%ROCKETVALIDATIONMATRIX Load the tracked evidence inventory and check links.
% Optionally check a candidate CSV before replacing the tracked inventory.
% Session IDs are globally unique tokens separated by spaces. The same
% recording cannot be used for both fitting and validation of one claim.
if nargin==0, [~,register]=rocketUncertaintyDatabase(); end
if nargin<2
    root=fileparts(fileparts(fileparts(mfilename('fullpath'))));
    file=fullfile(root,'data','validation','experimental-validation.csv');
end
opts=detectImportOptions(file,'Delimiter',',');
opts=setvartype(opts,opts.VariableNames,'string');
matrix=readtable(file,opts);
matrix=fillmissing(matrix,'constant',"");
assert(all(strlength(strtrim(matrix.ValidationID))>0) && ...
    numel(unique(matrix.ValidationID))==height(matrix) && ...
    all(ismember(register.ValidationID,matrix.ValidationID)), ...
    'RocketMC:EvidenceLinks','Expected unique validation IDs covering every input.');
assert(all(ismember(matrix.Status,["Missing","Software checks only","Partial","Validated"])), ...
    'RocketMC:EvidenceStatus','Unknown validation status.');
matrix.Parameters=strings(height(matrix),1);
for i=1:height(matrix)
    row=matrix(i,:);
    names=unique(register.Parameter(register.ValidationID==row.ValidationID),'stable');
    matrix.Parameters(i)=strjoin(names,", ");
    fit=split(strtrim(row.FitSessionIDs));
    validation=split(strtrim(row.ValidationSessionIDs));
    assert(isempty(intersect(fit(fit~=""),validation)), ...
        'RocketMC:EvidenceOverlap','Shared fit and validation sessions for %s.',row.ValidationID);
    if row.Status=="Validated"
        assert(all(strlength(strtrim([row.ValidationSessionIDs row.Dataset row.EvidencePath ...
            row.MeasuredUncertainty row.ValidatedRange]))>0) && row.ValidatedRange~="Unestablished", ...
            'RocketMC:MissingEvidence','Incomplete validation record for %s.',row.ValidationID);
    end
end
end
