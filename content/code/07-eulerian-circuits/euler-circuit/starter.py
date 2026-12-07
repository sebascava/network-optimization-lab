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
    circuit = []
    # TODO: Hierholzer with a stack; then check that every edge was used (else: disconnected)
    return circuit
