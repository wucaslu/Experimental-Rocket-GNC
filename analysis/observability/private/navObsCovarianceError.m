function e = navObsCovarianceError(P, Pref)
%NAVOBSCOVARIANCEERROR Largest |P - Pref| over steps and elements, each
% divided by sqrt(Pref_ii*Pref_jj) (a correlation-scale error), NAV-27.
e = 0;
for k = 1:size(P,3)
    s = sqrt(max(diag(Pref(:,:,k)), realmin));
    e = max(e, max(max(abs(P(1:size(Pref,1),1:size(Pref,1),k) - Pref(:,:,k))./(s*s.'))));
end
end
