def two_opt(D, tour: list) -> tuple:
    tour = list(tour)
    n = len(tour) - 1
    while True:
        best_gain, best = 0, None
        for i in range(n - 1):
            for j in range(i + 2, n):
                if i == 0 and j == n - 1:
                    continue
                a, b, c, d = tour[i], tour[i + 1], tour[j], tour[j + 1]
                gain = D[a][b] + D[c][d] - D[a][c] - D[b][d]
                if gain > best_gain:
                    best_gain, best = gain, (i, j)
        if best is None:
            break
        i, j = best
        tour = tour[:i + 1] + tour[i + 1:j + 1][::-1] + tour[j + 1:]
    length = sum(D[tour[k]][tour[k + 1]] for k in range(n))
    return tour, float(length)
