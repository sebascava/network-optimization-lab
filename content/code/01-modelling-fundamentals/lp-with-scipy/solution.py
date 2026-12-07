import numpy as np
from scipy.optimize import Bounds, LinearConstraint, milp


def solve_production(profit: list, usage: list, capacity: list):
    """Integer production model: max profit . x  s.t.  usage x <= capacity, x in N."""
    n = len(profit)
    c = -np.asarray(profit, dtype=float)
    constraint = LinearConstraint(np.asarray(usage, dtype=float), -np.inf, np.asarray(capacity, dtype=float))
    res = milp(c=c, constraints=constraint, integrality=np.ones(n), bounds=Bounds(0, np.inf))
    if not res.success:
        raise ValueError(res.message)
    x = [int(round(v)) for v in res.x]
    value = sum(p * xi for p, xi in zip(profit, x))
    return x, value
