def two_opt(D, tour: list) -> tuple:
    tour = list(tour)
    n = len(tour) - 1
    while True:
        best_gain, best = 0, None
        # TODO: for i < j with j >= i + 2 (skip i = 0, j = n - 1) compute
        # gain = D[a][b] + D[c][d] - D[a][c] - D[b][d] and keep the largest positive one
        if best is None:
            break
        i, j = best
        tour = tour[:i + 1] + tour[i + 1:j + 1][::-1] + tour[j + 1:]
    length = sum(D[tour[k]][tour[k + 1]] for k in range(n))
    return tour, float(length)
