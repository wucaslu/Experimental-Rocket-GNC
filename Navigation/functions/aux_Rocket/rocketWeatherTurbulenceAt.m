function turbulenceNED = rocketWeatherTurbulenceAt(heightAGL,Weather)
%ROCKETWEATHERTURBULENCEAT Frozen turbulence at a height above the site [m/s].
% Direct-index linear interpolation in Weather.TurbulenceNED, whose rows lie
% on the uniform grid 0:Weather.TurbulenceStepM:top (rocketWeatherTurbulence).
% Heights below 0 or above the top use the end rows. No state, no search.
n=size(Weather.TurbulenceNED,1);
position=heightAGL/Weather.TurbulenceStepM;
if ~(position>0)
    turbulenceNED=Weather.TurbulenceNED(1,:).';
    return
end
k=floor(position)+1;
if k>=n
    turbulenceNED=Weather.TurbulenceNED(n,:).';
    return
end
fraction=position-(k-1);
turbulenceNED=(Weather.TurbulenceNED(k,:)+ ...
    (Weather.TurbulenceNED(k+1,:)-Weather.TurbulenceNED(k,:))*fraction).';
end
