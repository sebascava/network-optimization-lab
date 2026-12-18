import itertools
import random

from submission import knapsack_bb

V8 = [84, 47, 24, 31, 75, 73, 28, 50]
W8 = [7, 15, 4, 5, 20, 6, 14, 4]
CAP8 = 37

V12 = [50, 89, 36, 67, 80, 28, 21, 80, 53, 90, 49, 44]
W12 = [18, 20, 20, 18, 15, 7, 10, 7, 19, 15, 3, 5]
CAP12 = 78


def brute_force(values, weights, cap):
    n = len(values)
    best = 0
    for mask in range(1 << n):
        w = sum(weights[i] for i in range(n) if mask >> i & 1)
        if w <= cap:
            best = max(best, sum(values[i] for i in range(n) if mask >> i & 1))
    return best


def test_small_instance():
    value, chosen, visited = knapsack_bb([30, 14, 16, 9], [6, 3, 4, 3], 10)
    assert value == 46
    assert chosen == [0, 2]
    assert visited == 9


def test_eight_items_value_and_set():
    value, chosen, _ = knapsack_bb(V8, W8, CAP8)
    assert value == 285
    assert chosen == [0, 1, 3, 5, 7]


def test_eight_items_visited_nodes():
    _, _, visited = knapsack_bb(V8, W8, CAP8)
    assert visited == 20


def test_pruning_beats_enumeration():
    value, chosen, visited = knapsack_bb(V12, W12, CAP12)
    assert value == 460
    assert chosen == [1, 4, 5, 7, 9, 10, 11]
    assert visited == 29
    assert visited < 2 ** 13 - 1


def test_everything_fits():
    value, chosen, _ = knapsack_bb(V8, W8, sum(W8))
    assert value == sum(V8)
    assert chosen == list(range(8))


def test_matches_brute_force_on_random_instances():
    rng = random.Random(11)
    for _ in range(40):
        n = rng.randint(4, 9)
        weights = [rng.randint(2, 15) for _ in range(n)]
        values = [rng.randint(10, 80) for _ in range(n)]
        cap = max(1, sum(weights) // 2)
        value, chosen, _ = knapsack_bb(values, weights, cap)
        assert value == brute_force(values, weights, cap)
        assert sum(weights[i] for i in chosen) <= cap
        assert sum(values[i] for i in chosen) == value
