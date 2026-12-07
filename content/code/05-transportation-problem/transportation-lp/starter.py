import numpy as np
from scipy.optimize import linprog


def solve_transportation(a: list, b: list, c: list):
    """Optimal transport plan (dummy demander for excess supply). Returns (plan, cost)."""
    if sum(b) > sum(a):
        raise ValueError("demand exceeds supply")
    # TODO: add a dummy demander if needed, build A_eq and b_eq, solve with linprog
    plan = [[0] * len(b) for _ in a]
    return plan, 0
