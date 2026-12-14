classdef testRocketFlightMetrics < matlab.unittest.TestCase
    % Apogee reporting (review item PA-16) and Navigation consistency
    % metrics (PA-04) on synthetic flights with known answers.
    methods (Test)
        function loggerReadsLowOnWarmDays(t)
            % Hydrostatic atmosphere a constant offset above standard, pad
            % 870 m MSL, true apogee 3048 m AGL. Expected: the closed form
            % of a constant-lapse atmosphere, p ~ T^(g/(R L)), converted
            % with the standard atmosphere: 3048 m on a standard day and
            % 2943.8 / 2894.3 / 2846.5 m at +10 / +15 / +20 K (the PA-16
            % table in the ledger).
            offsets = [0 10 15 20];
            for k = 1:numel(offsets)
                f = syntheticFlight(offsets(k));
                A = rocketApogeeReport(f.time,f.height,[],f.pressure,f.pad,f.flight,[],[]);
                t.verifyEqual(A.Physical.HeightM,3048,AbsTol=1e-9)
                t.verifyEqual(A.Logger.PeakM,closedFormLogger(offsets(k)), ...
                    sprintf('logger at +%d K',offsets(k)),AbsTol=0.05)
                t.verifyEqual(A.Logger.MinusPhysicalM,A.Logger.PeakM - 3048,AbsTol=1e-9)
                t.verifyEqual(A.Logger.PeakTimeS,A.Physical.TimeS,AbsTol=1e-9)
            end
        end

        function fourApogeesStayApart(t)
            f = syntheticFlight(10);
            % Navigation: +3 m bias and 0.4 s late; onboard DESCENT at 25.7 s.
            nav = interp1(f.time,f.height,f.time - 0.4,'linear','extrap') + 3;
            kDetect = find(f.time >= 25.7 - 1e-9,1); kApogee = find(abs(f.time - 25) < 1e-9);
            phaseTime = f.time; phaseLevel = 2*(f.time >= 0); phaseLevel(kDetect:end) = 3;
            A = rocketApogeeReport(f.time,f.height,nav,f.pressure,f.pad,f.flight,phaseTime,phaseLevel);
            t.verifyEqual(A.Physical.TimeS,25,AbsTol=1e-9)
            t.verifyEqual(A.Estimated.PeakM,3051,AbsTol=1e-3)
            t.verifyEqual(A.Estimated.PeakTimeS,25.4,AbsTol=1e-9)
            t.verifyEqual(A.Estimated.AtPhysicalApogeeM,nav(kApogee),AbsTol=1e-12)
            t.verifyEqual(A.Detection.TimeS,f.time(kDetect),AbsTol=1e-12)
            t.verifyEqual(A.Detection.LatencyS,0.7,AbsTol=1e-6)
            t.verifyEqual(A.Detection.NavigationHeightM,nav(kDetect),AbsTol=1e-12)
            t.verifyLessThan(A.Logger.PeakM,A.Physical.HeightM - 100)
            t.verifyEqual(sort(fieldnames(A.Datum)),sort({'Physical';'Estimated';'Detection';'Logger'}))
        end

        function absentInputsGiveNaN(t)
            f = syntheticFlight(0);
            A = rocketApogeeReport(f.time,f.height,[],[],f.pad,f.flight,[],[]);
            t.verifyTrue(isnan(A.Estimated.PeakM) && isnan(A.Detection.TimeS) && isnan(A.Logger.PeakM))
            t.verifyEqual(A.Physical.HeightM,3048,AbsTol=1e-9)
        end

        function consistentFilterScoresOne(t)
            rng(7,'twister');
            n = 20000; time = (0:n-1).'*0.01;
            L = [1 0 0; 0.5 2 0; -0.3 0.2 0.7];
            S = L*L.'; P = blkdiag(S,4*S,9*S);
            e = [randn(n,3)*L.', 2*randn(n,3)*L.', 3*randn(n,3)*L.'];
            C = rocketNavigationConsistency(time,e,repmat(P,1,1,n), ...
                struct('First',[0 100],'Second',[100 200],'Empty',[NaN 50]));
            for b = {'Attitude','Velocity','Position'}
                r = C.First.(b{1});
                t.verifyEqual(r.Samples,10000)
                t.verifyEqual(r.ANEES,1,AbsTol=0.05)
                t.verifyEqual(r.Coverage95,0.95,AbsTol=0.01)
                t.verifyEqual(C.Empty.(b{1}).Samples,0)
                t.verifyTrue(isnan(C.Empty.(b{1}).ANEES))
            end
            % An overconfident filter: errors twice the claimed sigma.
            C2 = rocketNavigationConsistency(time,2*e,repmat(P,1,1,n),struct('All',[0 Inf]));
            t.verifyEqual(C2.All.Velocity.ANEES,4,AbsTol=0.15)
            t.verifyLessThan(C2.All.Velocity.Coverage95,0.6)
        end
    end
end

function h = closedFormLogger(offsetK)
% Standard-atmosphere pressure altitude gained between the pad (870 m MSL)
% and 3048 m above it, in a constant-lapse atmosphere offsetK warmer.
g0 = 9.80665; R = 287.05287; L = 0.0065; n = g0/(R*L);
T = @(z) 288.15 + offsetK - L*z;
pPad = 101325*(1 - L*870/288.15)^n;
pTop = pPad*(T(870 + 3048)/T(870))^n;
hp = @(p) 288.15/L*(1 - (p/101325)^(1/n));
h = hp(pTop) - hp(pPad);
end

function f = syntheticFlight(offsetK)
% Pad 870 m MSL, parabolic ascent to 3048 m AGL at t = 25 s, 1 s descent
% scale after it; pressure from hydrostatic integration of
% T = T_ISA(h) + offsetK with constant g (dry air, R = 287.05287).
dt = 0.01; time = (-15:dt:40).';
h = 3048 - 3048/25^2*(time - 25).^2; h(time < 0) = 0;
g0 = 9.80665; R = 287.05287; padMSL = 870;
grid = (0:0.5:4000).'; T = 288.15 - 0.0065*(padMSL + grid) + offsetK;
pPad = 101325*(1 - 0.0065*padMSL/288.15)^(g0/(R*0.0065));
lnp = log(pPad) - cumtrapz(grid,g0./(R*T));
f.time = time; f.height = h;
f.pressure = exp(interp1(grid,lnp,h));
f.pad = time > -11 & time < -1;
f.flight = time >= 0;
end
