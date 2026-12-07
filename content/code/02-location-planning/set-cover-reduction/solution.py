def reduce_cover(U: dict):
    """Reduce a set covering instance. Returns (ones, zeros, remaining)."""
    U = {i: set(s) for i, s in U.items()}
    cols = {j for s in U.values() for j in s}
    ones, zeros = set(), set()

    def remove_column(t):
        cols.discard(t)
        for s in U.values():
            s.discard(t)

    def essential():
        for i in sorted(U):
            if not U[i]:
                raise ValueError(f"row {i} cannot be covered")
        singles = [i for i in sorted(U) if len(U[i]) == 1]
        if not singles:
            return False
        t = next(iter(U[singles[0]]))
        ones.add(t)
        for i in [i for i in U if t in U[i]]:
            del U[i]
        remove_column(t)
        return True

    def dominating_rows():
        rows = sorted(U)
        for s in rows:
            for t in rows:
                if s != t and U[s] <= U[t] and (U[s] != U[t] or s < t):
                    del U[t]
                    return True
        return False

    def dominated_columns():
        L = {j: {i for i in U if j in U[i]} for j in cols}
        for s in sorted(cols):
            for t in sorted(cols):
                if s != t and L[t] <= L[s] and (L[t] != L[s] or s < t):
                    zeros.add(t)
                    remove_column(t)
                    return True
        return False

    while essential() or dominating_rows() or dominated_columns():
        pass
    return ones, zeros, U
