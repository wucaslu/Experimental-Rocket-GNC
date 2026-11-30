function R = calExpSO3(r)
%CALEXPSO3 Rotation matrix of the rotation vector r (Rodrigues formula).
theta = sqrt(r(1)^2 + r(2)^2 + r(3)^2);
S = [0 -r(3) r(2); r(3) 0 -r(1); -r(2) r(1) 0];
if theta < 1e-8
    R = eye(3) + S + 0.5*(S*S);
else
    R = eye(3) + (sin(theta)/theta)*S + ((1 - cos(theta))/theta^2)*(S*S);
end
end
