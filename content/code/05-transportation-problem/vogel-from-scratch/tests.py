import random

from submission import vogel


def check_feasible(a, b, plan):
    for k in range(len(a)):
        assert sum(plan[k]) == a[k], f"supply {k} not shipped exactly"
    for i in range(len(b)):
        assert sum(plan[k][i] for k in range(len(a))) == b[i], f"demand {i} not met"
    positive = sum(1 for r in plan for v in r if v > 0)
    assert positive <= len(a) + len(b) - 1, "more than |S| + |T| - 1 positive cells"


def test_solar_panels():
    a, b, c = [20, 50, 40], [35, 40, 35], [[26, 5, 11], [21, 16, 14], [8, 28, 19]]
    plan, cost = vogel(a, b, c)
    assert plan == [[0, 20, 0], [0, 20, 30], [35, 0, 5]], plan
    assert cost == 1215


def test_four_columns():
    a, b = [50, 70, 30], [40, 35, 45, 30]
    c = [[12, 7, 15, 10], [9, 14, 6, 13], [11, 8, 16, 5]]
    plan, cost = vogel(a, b, c)
    check_feasible(a, b, plan)
    assert cost == 1070, cost


def test_input_not_modified():
    a, b = [10, 10], [5, 15]
    vogel(a, b, [[1, 2], [3, 4]])
    assert a == [10, 10] and b == [5, 15], "vogel must not modify a and b"


def test_random_feasible():
    rng = random.Random(5)
    for _ in range(30):
        n, m = rng.randint(2, 4), rng.randint(2, 5)
        a = [rng.randint(5, 40) for _ in range(n)]
        b = [rng.randint(5, 40) for _ in range(m - 1)]
        rest = sum(a) - sum(b)
        if rest <= 0:
            continue
        b.append(rest)
        c = [[rng.randint(1, 30) for _ in range(m)] for _ in range(n)]
        plan, cost = vogel(a, b, c)
        check_feasible(a, b, plan)
