import numpy as np
from scipy.optimize import Bounds, LinearConstraint, milp


def solve_ufl(f: list, c: list, p=None):
    """Facility location with fixed costs. Returns (open_sites, assignment, cost)."""
    n, m = len(f), len(c)          # sites, customers
    nvar = n + m * n
    col = lambda i, j: n + i * n + j

    obj = np.zeros(nvar)
    obj[:n] = f
    for i in range(m):
        for j in range(n):
            obj[col(i, j)] = c[i][j]

    rows, lb, ub = [], [], []
    for i in range(m):                      # assignment: sum_j x_ij = 1
        r = np.zeros(nvar)
        r[[col(i, j) for j in range(n)]] = 1
        rows.append(r); lb.append(1); ub.append(1)
    for i in range(m):                      # linking: x_ij - y_j <= 0
        for j in range(n):
            r = np.zeros(nvar)
            r[col(i, j)], r[j] = 1, -1
            rows.append(r); lb.append(-np.inf); ub.append(0)
    if p is not None:                       # at most p sites
        r = np.zeros(nvar)
        r[:n] = 1
        rows.append(r); lb.append(-np.inf); ub.append(p)

    res = milp(c=obj, constraints=LinearConstraint(np.array(rows), lb, ub),
               integrality=np.ones(nvar), bounds=Bounds(0, 1))
    if not res.success:
        raise ValueError(res.message)
    x = np.round(res.x).astype(int)
    open_sites = [j for j in range(n) if x[j] == 1]
    assignment = [next(j for j in range(n) if x[col(i, j)] == 1) for i in range(m)]
    cost = sum(f[j] for j in open_sites) + sum(c[i][assignment[i]] for i in range(m))
    return open_sites, assignment, cost
