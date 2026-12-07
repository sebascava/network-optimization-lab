def vogel(a: list, b: list, c: list):
    """Vogel's approximation method for a balanced instance. Returns (plan, cost)."""
    a, b = list(a), list(b)
    n, m = len(a), len(b)
    plan = [[0] * m for _ in range(n)]
    open_rows, open_cols = set(range(n)), set(range(m))

    def regret(costs):
        s = sorted(costs)
        return s[1] - s[0] if len(s) >= 2 else None

    while open_rows and open_cols:
        # TODO: compute regrets, choose the line and its cheapest open cell (tie rules!)
        # TODO: allocate min(a[k], b[i]) and close rows/columns that reach 0
        break

    cost = sum(c[k][i] * plan[k][i] for k in range(n) for i in range(m))
    return plan, cost
