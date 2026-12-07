import copy
import itertools
import random

from submission import reduce_cover

FIRE = {1: {1, 2}, 2: {2, 3, 5}, 3: {4}, 4: {3, 5, 6}, 5: {1, 2, 6}, 6: {5, 6}, 7: {2, 3, 4, 5}}


def optimum(U):
    if not U:
        return 0
    cols = sorted({j for s in U.values() for j in s})
    for k in range(len(cols) + 1):
        for choice in itertools.combinations(cols, k):
            if all(set(choice) & s for s in U.values()):
                return k


def test_fire_stations():
    ones, zeros, remaining = reduce_cover(FIRE)
    assert ones == {2, 4, 5}, f"ones = {ones}"
    assert zeros == {1, 3, 6}, f"zeros = {zeros}"
    assert remaining == {}, f"the reduction solves this instance completely, remaining = {remaining}"


def test_ambulances():
    ones, zeros, remaining = reduce_cover({1: {1, 3}, 2: {2}, 3: {1, 3, 4}, 4: {3, 4}, 5: {2, 4}})
    assert ones == {2, 3} and remaining == {}


def test_infeasible_row():
    try:
        reduce_cover({1: {1}, 2: set()})
    except ValueError:
        return
    raise AssertionError("an empty row must raise ValueError")


def test_input_not_modified():
    original = copy.deepcopy(FIRE)
    reduce_cover(FIRE)
    assert FIRE == original, "reduce_cover must not modify its input"


def test_optimal_value_preserved_on_random_instances():
    rng = random.Random(7)
    for trial in range(40):
        rows, cols = rng.randint(4, 8), rng.randint(3, 6)
        U = {i: {j for j in range(1, cols + 1) if rng.random() < 0.4} for i in range(1, rows + 1)}
        for i in U:
            if not U[i]:
                U[i] = {rng.randint(1, cols)}
        ones, zeros, remaining = reduce_cover(U)
        assert not (ones & zeros), "a location cannot be fixed to 1 and 0"
        assert len(ones) + optimum(remaining) == optimum(U), f"trial {trial}: the reduction changed the optimal value for {U}"
