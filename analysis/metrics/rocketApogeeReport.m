function A = rocketApogeeReport(time,heightTruth,heightNav,pressure,padMask,flightMask,phaseTime,phaseLevel)
%ROCKETAPOGEEREPORT Physical, estimated, detected and logger apogee, apart (review item PA-16).
% A = rocketApogeeReport(time,heightTruth,heightNav,pressure,padMask,flightMask,phaseTime,phaseLevel)
% Inputs, columns on one time base:
%   time        [s] sample times; every output time is on this base
%   heightTruth [m] true geometric height above the pad origin (RocketPlantState -Down)
%   heightNav   [m] Navigation MSL Up minus the onboard pad altitude; [] if absent
%   pressure    [Pa] true static pressure at the vehicle (WeatherTruth column 5); [] if absent
%   padMask     logical, the pad samples that set the logger's ground reference
%   flightMask  logical, the samples searched for peaks (ignition to landing or log end)
%   phaseTime, phaseLevel: onboard Flight Phase log (level 3 = DESCENT); [] if absent
% Output A, heights [m] above the pad, times on the base of time; NaN when the
% input is absent or the event is not reached:
%   Physical:  HeightM, TimeS             peak true height (the physical apogee)
%   Estimated: PeakM, PeakTimeS           peak Navigation height (estimated peak)
%              AtPhysicalApogeeM          Navigation height at the physical apogee time
%   Detection: TimeS, LatencyS            first onboard DESCENT sample, minus the physical apogee time
%              NavigationHeightM          Navigation height at the detection
%   Logger:    PeakM, PeakTimeS           ideal COTS barometric altimeter, see below
%              MinusPhysicalM             logger peak minus the physical apogee
%   Datum:     text of each datum
% The logger converts the true static pressure to altitude with the standard
% atmosphere (troposphere, 101325 Pa, 288.15 K, 6.5 K/km) and subtracts the
% same conversion of the mean pad pressure: no port error, lag or filtering.
% IREC scores this kind of reading (2027 R&R 3.6.2); whether the unit flown
% converts this way is an assumption to check on that unit. On a day warmer
% than standard it reads below the true height (PA-16).
time = time(:); heightTruth = heightTruth(:); flightMask = flightMask(:) & isfinite(heightTruth);
nanPair = @() deal(NaN,NaN);
A = struct();
A.Datum = struct( ...
    'Physical','true geometric height above the pad origin (truth)', ...
    'Estimated','Navigation MSL height minus the onboard pad altitude', ...
    'Detection','first onboard Flight Phase DESCENT sample; height = Navigation height then', ...
    'Logger',['standard-atmosphere pressure altitude of the true static pressure minus that of ' ...
    'the mean pad pressure (ideal COTS barometric altimeter, an assumption)']);

[A.Physical.HeightM,A.Physical.TimeS] = nanPair();
kApogee = [];
if any(flightMask)
    idx = find(flightMask); [A.Physical.HeightM,j] = max(heightTruth(idx));
    kApogee = idx(j); A.Physical.TimeS = time(kApogee);
end

[A.Estimated.PeakM,A.Estimated.PeakTimeS] = nanPair(); A.Estimated.AtPhysicalApogeeM = NaN;
if ~isempty(heightNav) && any(flightMask)
    heightNav = heightNav(:); idx = find(flightMask & isfinite(heightNav));
    if ~isempty(idx)
        [A.Estimated.PeakM,j] = max(heightNav(idx)); A.Estimated.PeakTimeS = time(idx(j));
    end
    if ~isempty(kApogee), A.Estimated.AtPhysicalApogeeM = heightNav(kApogee); end
end

[A.Detection.TimeS,A.Detection.LatencyS] = nanPair(); A.Detection.NavigationHeightM = NaN;
if ~isempty(phaseTime) && ~isempty(phaseLevel)
    phaseTime = phaseTime(:); phaseLevel = phaseLevel(:,1);
    k = find(phaseLevel >= 3,1);
    if ~isempty(k)
        A.Detection.TimeS = phaseTime(k);
        A.Detection.LatencyS = A.Detection.TimeS - A.Physical.TimeS;
        if ~isempty(heightNav)
            j = find(time <= A.Detection.TimeS + 1e-9,1,'last');
            if ~isempty(j), A.Detection.NavigationHeightM = heightNav(j); end
        end
    end
end

[A.Logger.PeakM,A.Logger.PeakTimeS] = nanPair(); A.Logger.MinusPhysicalM = NaN;
if ~isempty(pressure) && any(padMask(:)) && any(flightMask)
    pressure = pressure(:);
    isaHeight = @(p) 44330.77*(1 - (p/101325).^0.190263);
    logger = isaHeight(pressure) - isaHeight(mean(pressure(padMask(:))));
    idx = find(flightMask & isfinite(logger));
    if ~isempty(idx)
        [A.Logger.PeakM,j] = max(logger(idx)); A.Logger.PeakTimeS = time(idx(j));
        A.Logger.MinusPhysicalM = A.Logger.PeakM - A.Physical.HeightM;
    end
end
end
