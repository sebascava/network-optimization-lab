def reduce_cover(U: dict):
    """Reduce a set covering instance. Returns (ones, zeros, remaining)."""
    U = {i: set(s) for i, s in U.items()}
    cols = {j for s in U.values() for j in s}
    ones, zeros = set(), set()

    def essential():
        # TODO: raise ValueError on an empty row; fix the location of the smallest single-location row
        return False

    def dominating_rows():
        # TODO: remove a row t with U[s] <= U[t]
        return False

    def dominated_columns():
        # TODO: remove a column t with L[t] <= L[s] and put it into zeros
        return False

    while essential() or dominating_rows() or dominated_columns():
        pass
    return ones, zeros, U
