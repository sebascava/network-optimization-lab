import itertools

from submission import solve_production


def brute_force(profit, usage, capacity, upper=25):
    best = None
    for x in itertools.product(range(upper + 1), repeat=len(profit)):
        if all(sum(row[i] * x[i] for i in range(len(x))) <= cap for row, cap in zip(usage, capacity)):
            val = sum(p * xi for p, xi in zip(profit, x))
            if best is None or val > best:
                best = val
    return best


def check(profit, usage, capacity):
    x, value = solve_production(profit, usage, capacity)
    assert all(isinstance(v, int) and v >= 0 for v in x), f"x must be non-negative ints, got {x}"
    for row, cap in zip(usage, capacity):
        assert sum(r * xi for r, xi in zip(row, x)) <= cap + 1e-9, f"x = {x} violates a capacity"
    assert abs(value - sum(p * xi for p, xi in zip(profit, x))) < 1e-6, "value must equal profit . x"
    assert abs(value - brute_force(profit, usage, capacity)) < 1e-6, f"{value} is not optimal"


def test_two_products():
    check([25, 15], [[3, 1], [1, 2]], [21, 12])


def test_lp_optimum_not_integer():
    # the LP optimum is fractional here; integrality matters
    check([5, 4], [[6, 4], [1, 2]], [24, 6])


def test_three_products():
    check([4, 3, 5], [[2, 1, 3], [1, 2, 2]], [14, 12])
