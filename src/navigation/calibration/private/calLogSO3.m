function r = calLogSO3(R)
%CALLOGSO3 Rotation vector of the rotation matrix R (inverse of calExpSO3).
c = min(1,max(-1,(trace(R) - 1)/2));
theta = acos(c);
w = [R(3,2) - R(2,3); R(1,3) - R(3,1); R(2,1) - R(1,2)];
if theta < 1e-6
    r = 0.5*w;
elseif pi - theta < 1e-6
    % Near pi the antisymmetric part vanishes: take the axis from R + R'.
    [V,D] = eig((R + R.')/2);
    [~,i] = max(diag(D));
    axis = V(:,i);
    if axis.'*w < 0
        axis = -axis;
    end
    r = theta*axis;
else
    r = theta/(2*sin(theta))*w;
end
end
