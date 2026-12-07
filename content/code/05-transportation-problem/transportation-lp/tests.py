import itertools

from submission import solve_transportation


def check_feasible(a, b, plan):
    assert len(plan) == len(a) and all(len(r) == len(b) for r in plan), "plan has the wrong shape"
    assert all(isinstance(v, int) and v >= 0 for r in plan for v in r), "plan entries must be non-negative ints"
    for i in range(len(b)):
        assert sum(plan[k][i] for k in range(len(a))) == b[i], f"demand {i} not met"
    for k in range(len(a)):
        assert sum(plan[k]) <= a[k], f"supply {k} exceeded"


def test_solar_panels():
    a, b, c = [20, 50, 40], [35, 40, 35], [[26, 5, 11], [21, 16, 14], [8, 28, 19]]
    plan, cost = solve_transportation(a, b, c)
    check_feasible(a, b, plan)
    assert cost == 1215


def test_sand_pits():
    a, b = [50, 70, 30], [40, 35, 45, 30]
    c = [[12, 7, 15, 10], [9, 14, 6, 13], [11, 8, 16, 5]]
    plan, cost = solve_transportation(a, b, c)
    check_feasible(a, b, plan)
    assert cost == 1070


def test_excess_supply():
    a, b, c = [60, 40], [30, 45], [[4, 6], [5, 3]]
    plan, cost = solve_transportation(a, b, c)
    check_feasible(a, b, plan)
    assert cost == 4 * 30 + 3 * 40 + 6 * 5, f"cost {cost}"


def test_demand_exceeds_supply():
    try:
        solve_transportation([10], [5, 7], [[1, 1]])
    except ValueError:
        return
    raise AssertionError("demand larger than supply must raise ValueError")
