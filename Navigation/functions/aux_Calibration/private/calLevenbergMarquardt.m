function [x,info] = calLevenbergMarquardt(fun,x0,options)
%CALLEVENBERGMARQUARDT Small Levenberg-Marquardt least-squares solver.
% [x,info] = calLevenbergMarquardt(fun,x0,options) minimizes sum(r.^2) with
% [r,J] = fun(x). When fun returns only r (nargout 1, or J empty), the
% Jacobian is formed by forward differences. options fields (all optional):
%   MaxIterations (100), FunctionTolerance (1e-12), StepTolerance (1e-12),
%   FiniteDifferenceStep (1e-6, relative to max(1,|x|)), AnalyticJacobian.
% info: Residual, Jacobian, Cost, Iterations, Converged, and Covariance =
% inv(J'*J) (the parameter covariance for unit-variance residuals).
% No toolbox is required.
if nargin<3
    options = struct();
end
maxIterations = getOption(options,'MaxIterations',100);
functionTolerance = getOption(options,'FunctionTolerance',1e-12);
stepTolerance = getOption(options,'StepTolerance',1e-12);
fdStep = getOption(options,'FiniteDifferenceStep',1e-6);
analytic = getOption(options,'AnalyticJacobian',false);

x = x0(:);
[r,J] = evaluate(x);
cost = r.'*r;
lambda = 1e-3;
converged = false;
iteration = 0;
while iteration < maxIterations
    iteration = iteration + 1;
    A = J.'*J;
    gradient = J.'*r;
    stepAccepted = false;
    while ~stepAccepted
        damping = lambda*diag(max(diag(A),1e-12));
        dx = -(A + damping)\gradient;
        xNew = x + dx;
        rNew = residualOnly(xNew);
        costNew = rNew.'*rNew;
        if isfinite(costNew) && costNew <= cost
            stepAccepted = true;
        else
            lambda = lambda*10;
            if lambda > 1e16
                break
            end
        end
    end
    if ~stepAccepted
        converged = true;   % no descent direction left: at the minimum
        break
    end
    smallChange = (cost - costNew) <= functionTolerance*max(cost,eps) || ...
        norm(dx) <= stepTolerance*(norm(x) + stepTolerance);
    x = xNew;
    cost = costNew;
    lambda = max(lambda/10,1e-15);
    [r,J] = evaluate(x);
    if smallChange
        converged = true;
        break
    end
end
info.Residual = r;
info.Jacobian = J;
info.Cost = cost;
info.Iterations = iteration;
info.Converged = converged;
info.Covariance = inv(J.'*J);

    function [rr,JJ] = evaluate(p)
        if analytic
            [rr,JJ] = fun(p);
        else
            rr = residualOnly(p);
            JJ = zeros(numel(rr),numel(p));
            for i = 1:numel(p)
                h = fdStep*max(1,abs(p(i)));
                q = p;
                q(i) = q(i) + h;
                JJ(:,i) = (residualOnly(q) - rr)/h;
            end
        end
    end

    function rr = residualOnly(p)
        if analytic
            [rr,~] = fun(p);
        else
            rr = fun(p);
        end
        rr = rr(:);
    end
end

function value = getOption(options,name,default)
if isfield(options,name) && ~isempty(options.(name))
    value = options.(name);
else
    value = default;
end
end
