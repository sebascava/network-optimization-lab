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
        cands = []
        for k in open_rows:
            r = regret([c[k][i] for i in open_cols])
            if r is not None:
                cands.append((-r, 0, k))
        for i in open_cols:
            r = regret([c[k][i] for k in open_rows])
            if r is not None:
                cands.append((-r, 1, i))
        if cands:
            _, kind, idx = min(cands)
            if kind == 0:
                k = idx
                i = min(open_cols, key=lambda j: (c[k][j], j))
            else:
                i = idx
                k = min(open_rows, key=lambda r: (c[r][i], r))
        else:
            k, i = min(open_rows), min(open_cols)
        q = min(a[k], b[i])
        plan[k][i] += q
        a[k] -= q
        b[i] -= q
        if a[k] == 0:
            open_rows.discard(k)
        if b[i] == 0:
            open_cols.discard(i)

    cost = sum(c[k][i] * plan[k][i] for k in range(n) for i in range(m))
    return plan, cost
