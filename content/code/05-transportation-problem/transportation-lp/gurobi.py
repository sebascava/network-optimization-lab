# Optional: the same model with Gurobi (requires a local installation: pip install gurobipy).
import gurobipy as gp
from gurobipy import GRB


def solve_transportation_gurobi(a, b, c):
    m = gp.Model("transportation")
    S, T = range(len(a)), range(len(b))
    x = m.addVars(S, T, lb=0, name="x")
    m.setObjective(gp.quicksum(c[k][i] * x[k, i] for k in S for i in T), GRB.MINIMIZE)
    m.addConstrs((x.sum(k, "*") <= a[k] for k in S), name="supply")
    m.addConstrs((x.sum("*", i) == b[i] for i in T), name="demand")
    m.optimize()
    return [[round(x[k, i].X) for i in T] for k in S], m.ObjVal


print(solve_transportation_gurobi([20, 50, 40], [35, 40, 35], [[26, 5, 11], [21, 16, 14], [8, 28, 19]]))
