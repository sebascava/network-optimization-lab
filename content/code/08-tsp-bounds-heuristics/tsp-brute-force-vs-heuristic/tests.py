from itertools import permutations
from random import Random

from submission import heuristic_gap


def matrix(n, seed):
    r = Random(seed)
    D = [[0] * n for _ in range(n)]
    for i in range(n):
        for j in range(i + 1, n):
            D[i][j] = D[j][i] = r.randint(1, 50)
    return D


def length(D, order):
    return sum(D[a][b] for a, b in zip(order, order[1:] + order[:1]))


def test_optimum_matches_enumeration():
    D = matrix(7, 5)
    best, optimum, gap = heuristic_gap(D)
    assert optimum == min(length(D, [0, *p]) for p in permutations(range(1, 7)))
    assert best >= optimum > 0
    assert abs(gap - (best - optimum) / optimum) < 1e-12


def test_square():
    D = [[0, 1, 5, 1], [1, 0, 1, 5], [5, 1, 0, 1], [1, 5, 1, 0]]
    assert heuristic_gap(D) == (4, 4, 0.0)
