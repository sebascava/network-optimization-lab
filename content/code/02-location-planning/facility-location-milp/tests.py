import itertools
import random

from submission import solve_ufl

F = [2, 6, 5]
C = [[4, 9, 7], [8, 3, 6], [10, 5, 4], [6, 8, 3]]


def brute_force(f, c, p=None):
    n = len(f)
    best = None
    for k in range(1, n + 1):
        if p is not None and k > p:
            break
        for S in itertools.combinations(range(n), k):
            cost = sum(f[j] for j in S) + sum(min(row[j] for j in S) for row in c)
            best = cost if best is None else min(best, cost)
    return best


def check_solution(f, c, p, result):
    open_sites, assignment, cost = result
    assert all(a in open_sites for a in assignment), "every customer must be assigned to an open site"
    if p is not None:
        assert len(open_sites) <= p, "too many open sites"
    real = sum(f[j] for j in open_sites) + sum(c[i][a] for i, a in enumerate(assignment))
    assert abs(real - cost) < 1e-6, "reported cost does not match the solution"
    assert abs(cost - brute_force(f, c, p)) < 1e-6, f"cost {cost} is not optimal"


def test_recycling_depots():
    open_sites, assignment, cost = solve_ufl(F, C, p=2)
    assert open_sites == [0, 2] and cost == 24, (open_sites, cost)
    assert assignment == [0, 2, 2, 2]


def test_single_site_limit():
    check_solution(F, C, 1, solve_ufl(F, C, p=1))


def test_random_instances():
    rng = random.Random(11)
    for _ in range(10):
        n, m = rng.randint(2, 4), rng.randint(3, 6)
        f = [rng.randint(1, 15) for _ in range(n)]
        c = [[rng.randint(1, 12) for _ in range(n)] for _ in range(m)]
        p = rng.choice([None, 1, 2])
        check_solution(f, c, p, solve_ufl(f, c, p))
