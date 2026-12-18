def savings(D, q, Q) -> tuple:
    n = len(D)
    route_of = {i: [i] for i in range(1, n)}
    pairs = [(i, j) for i in range(1, n) for j in range(i + 1, n)]
    # TODO: sort the pairs by decreasing saving D[0][i] + D[0][j] - D[i][j] and merge
    # the routes of i and j when they differ, i and j are endpoints and the load fits
    routes = []
    for r in route_of.values():
        if not any(r is x for x in routes):
            routes.append(r)
    routes = [r if r[0] <= r[-1] else r[::-1] for r in routes]
    routes.sort(key=lambda r: r[0])
    length = 0.0
    for r in routes:
        path = [0] + r + [0]
        length += sum(D[path[k]][path[k + 1]] for k in range(len(path) - 1))
    return routes, float(length)
