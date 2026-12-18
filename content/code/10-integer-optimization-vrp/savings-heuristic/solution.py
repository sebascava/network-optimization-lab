def savings(D, q, Q) -> tuple:
    n = len(D)
    route_of = {i: [i] for i in range(1, n)}
    pairs = [(i, j) for i in range(1, n) for j in range(i + 1, n)]
    s = {p: D[0][p[0]] + D[0][p[1]] - D[p[0]][p[1]] for p in pairs}
    for i, j in sorted(pairs, key=lambda p: (-s[p], p)):
        if s[(i, j)] <= 0:
            break
        ri, rj = route_of[i], route_of[j]
        if ri is rj:
            continue
        if sum(q[c] for c in ri) + sum(q[c] for c in rj) > Q:
            continue
        if i not in (ri[0], ri[-1]) or j not in (rj[0], rj[-1]):
            continue
        a = ri if ri[-1] == i else ri[::-1]
        b = rj if rj[0] == j else rj[::-1]
        merged = a + b
        for c in merged:
            route_of[c] = merged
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
