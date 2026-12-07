import numpy as np
from scipy.optimize import Bounds, LinearConstraint, milp


def solve_ufl(f: list, c: list, p=None):
    """Facility location with fixed costs. Returns (open_sites, assignment, cost)."""
    n, m = len(f), len(c)          # sites, customers
    nvar = n + m * n
    # TODO: objective vector, assignment rows, linking rows, optional limit row
    # TODO: solve with milp (all variables binary) and decode the solution
    return [], [0] * m, 0.0
