from collections import deque


def ford_fulkerson(arcs: dict, q, s):
    """Maximum flow from the zero flow with the labelling algorithm. Returns (value, flow)."""
    flow = {arc: 0 for arc in arcs}
    out, inc = {}, {}
    for (u, v) in arcs:
        out.setdefault(u, []).append((u, v))
        inc.setdefault(v, []).append((u, v))

    while True:
        label = {q: (None, None, 0, float("inf"))}
        queue = deque([q])
        # TODO: scan vertices; label via forward arcs (flow < capacity) and backward arcs (flow > 0)
        if s not in label:
            break
        # TODO: trace back from s, augment by label[s][3]
        break

    value = sum(f for (u, v), f in flow.items() if u == q) - sum(f for (u, v), f in flow.items() if v == q)
    return value, flow
