def route_length(route: list, dist: dict):
    """Total length of `route`; dist[u][v] in either direction; None if a leg is missing."""
    total = 0
    for u, v in zip(route, route[1:]):
        if v in dist.get(u, {}):
            total += dist[u][v]
        elif u in dist.get(v, {}):
            total += dist[v][u]
        else:
            return None
    return total
