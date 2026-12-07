import numpy as np
from scipy.optimize import Bounds, LinearConstraint, milp


def solve_production(profit: list, usage: list, capacity: list):
    """Integer production model: max profit . x  s.t.  usage x <= capacity, x in N."""
    n = len(profit)
    # TODO: build c (minimisation!), the LinearConstraint and the integrality vector
    # TODO: call milp and convert the result
    x = [0] * n
    value = 0
    return x, value
