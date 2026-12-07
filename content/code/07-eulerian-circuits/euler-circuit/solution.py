from collections import Counter, defaultdict


def euler_circuit(edges: list, start) -> list:
    """Eulerian circuit of an undirected multigraph, or ValueError."""
    deg = Counter(v for e in edges for v in e)
    if any(d % 2 for d in deg.values()):
        raise ValueError("a vertex has odd degree")
    adj = defaultdict(list)
    for eid, (u, v) in enumerate(edges):
        adj[u].append((v, eid))
        adj[v].append((u, eid))
    used = set()
    pointer = defaultdict(int)          # next position to inspect in adj[v]
    stack, circuit = [start], []
    while stack:
        v = stack[-1]
        while pointer[v] < len(adj[v]) and adj[v][pointer[v]][1] in used:
            pointer[v] += 1
        if pointer[v] < len(adj[v]):
            w, eid = adj[v][pointer[v]]
            used.add(eid)
            stack.append(w)
        else:
            circuit.append(stack.pop())
    if len(used) != len(edges):
        raise ValueError("the edges are not connected")
    return circuit[::-1]
