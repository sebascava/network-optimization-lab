import numpy as np
from scipy.optimize import linprog


def solve_transportation(a: list, b: list, c: list):
    """Optimal transport plan (dummy demander for excess supply). Returns (plan, cost)."""
    if sum(b) > sum(a):
        raise ValueError("demand exceeds supply")
    b2, c2 = list(b), [list(row) for row in c]
    dummy = sum(a) > sum(b)
    if dummy:
        b2.append(sum(a) - sum(b))
        for row in c2:
            row.append(0)
    n, m = len(a), len(b2)
    A_eq, b_eq = [], []
    for k in range(n):
        A_eq.append([1 if kk == k else 0 for kk in range(n) for i in range(m)]); b_eq.append(a[k])
    for i in range(m):
        A_eq.append([1 if ii == i else 0 for k in range(n) for ii in range(m)]); b_eq.append(b2[i])
    res = linprog(np.ravel(c2), A_eq=A_eq, b_eq=b_eq, bounds=(0, None), method="highs")
    if not res.success:
        raise ValueError(res.message)
    x = np.round(res.x).astype(int).reshape(n, m)
    plan = [[int(v) for v in row[: len(b)]] for row in x]
    cost = sum(c[k][i] * plan[k][i] for k in range(n) for i in range(len(b)))
    return plan, cost
