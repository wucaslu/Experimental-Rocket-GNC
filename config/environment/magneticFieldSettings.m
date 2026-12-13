%% Earth magnetic field for the truth and onboard field blocks (review item ENV-08).
% Both blocks evaluate IGRF-14 (IGRF14.m) at the flight date through the
% shared magneticFieldIgrf.m, with geodetic coordinates and the 6371.2 km
% reference radius. The onboard degree is 13 (NAV-03: degree 3 left a 2.4 deg
% reference error that tilted the pad alignment through the magnetometer
% update); the truth block takes degree 13 from its own constant.
% AnomalyNED is the truth-only local field the model does not know (crustal
% and external fields), constant over a flight [T, North-East-Down]: zero in
% the nominal flight, drawn per Monte Carlo run from the WMM2025 error model
% (rocketMonteCarloSettings.m, u.MagneticAnomalyNT).

Environment.IGRF.DecimalYear = 2027.45;    % flight date (about 2027-06-14); IGRF14.m holds 2020.0-2030.0
Environment.IGRF.order = 13;
[Environment.IGRF.g, Environment.IGRF.h] = IGRF14(Environment.IGRF.DecimalYear);
Environment.IGRF.AnomalyNED = zeros(3,1);  % [T]
