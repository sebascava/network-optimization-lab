defmodule NetLab.Solvers.Mst do
  @moduledoc """
  Minimum spanning tree solvers (pure Elixir, with step-by-step traces):

    * `kruskal/2` — sorted edge scan with union-find, recording `"take"` / `"skip"` rows
      until `n - 1` edges are accepted
    * `prim/3` — grows one tree from `start`, recording `(tree_vertex, new_vertex)` per step
    * `all_spanning_trees/1` — enumerates all spanning trees on small graphs (`n <= 7`)
  """

  alias NetLab.Solvers.Graph

  @doc """
  Runs Kruskal's algorithm on an undirected graph or cost matrix instance.
  Each undirected edge is canonicalised with the smaller vertex first (`"(u,v)"`).
  """
  @spec kruskal(Graph.t() | term(), keyword()) :: map()
  def kruskal(graph_like, _opts \\ []) do
    g = Graph.from_content(graph_like)
    n = length(g.vertices)
    target_edges = max(n - 1, 0)

    sorted_edges =
      g.edges
      |> Enum.reject(&(&1.u == &1.v))
      |> Enum.map(fn e ->
        {a, b} =
          if Graph.natural_lte?(e.u, e.v) do
            {e.u, e.v}
          else
            {e.v, e.u}
          end

        %{id: e.id, u: a, v: b, w: e.w, token: "(#{a},#{b})"}
      end)
      |> Enum.sort_by(fn e -> {e.w, Graph.natural_key(e.u), Graph.natural_key(e.v), e.id} end)

    uf_init = Map.new(g.vertices, &{&1, &1})

    {taken_rev, trace_rev, _uf, taken_count} =
      Enum.reduce_while(sorted_edges, {[], [], uf_init, 0}, fn e, {taken, trace, uf, count} ->
        if count >= target_edges do
          {:halt, {taken, trace, uf, count}}
        else
          {root_u, uf} = uf_find(uf, e.u)
          {root_v, uf} = uf_find(uf, e.v)

          if root_u != root_v do
            uf_next = Map.put(uf, root_u, root_v)
            row = %{edge: e.token, u: e.u, v: e.v, weight: e.w, choice: "take"}
            next_count = count + 1
            next_acc = {[e | taken], [row | trace], uf_next, next_count}

            if next_count >= target_edges do
              {:halt, next_acc}
            else
              {:cont, next_acc}
            end
          else
            row = %{edge: e.token, u: e.u, v: e.v, weight: e.w, choice: "skip"}
            {:cont, {taken, [row | trace], uf, count}}
          end
        end
      end)

    taken = Enum.reverse(taken_rev)
    trace = Enum.reverse(trace_rev)
    total_weight = Enum.reduce(taken, 0, &(&1.w + &2))

    table_rows =
      Enum.map(trace, fn r ->
        [r.edge, r.weight, r.choice]
      end)

    %{
      edges: Enum.map(taken, & &1.token),
      edge_pairs: Enum.map(taken, &{&1.u, &1.v, &1.w}),
      weight: total_weight,
      connected?: taken_count == target_edges,
      trace: trace,
      columns: ["edge", "weight", "choice"],
      column_types: [:token, :number, :token],
      table_rows: table_rows
    }
  end

  @doc """
  Runs Prim's algorithm starting at `start` on an undirected graph or cost matrix instance.
  Each chosen edge is formatted as `"(tree_vertex,new_vertex)"`.
  """
  @spec prim(Graph.t() | term(), String.t(), keyword()) :: map()
  def prim(graph_like, start, _opts \\ []) do
    g = Graph.from_content(graph_like)
    s = to_string(start)

    if s not in g.vertices do
      raise ArgumentError, "start vertex #{inspect(s)} is not in graph"
    end

    target_steps = max(length(g.vertices) - 1, 0)
    t_set = MapSet.new([s])

    {trace_rev, final_set} = do_prim_loop(g, t_set, 1, target_steps, [])
    trace = Enum.reverse(trace_rev)
    total_weight = Enum.reduce(trace, 0, &(&1.weight + &2))

    table_rows =
      Enum.map(trace, fn r ->
        [r.step, r.edge, r.weight]
      end)

    %{
      edges: Enum.map(trace, & &1.edge),
      canonical_edges:
        Enum.map(trace, fn r -> Graph.format_undirected_pair(r.tree_vertex, r.new_vertex) end),
      weight: total_weight,
      connected?: MapSet.size(final_set) == length(g.vertices),
      trace: trace,
      columns: ["step", "edge", "weight"],
      column_types: [:number, :token, :number],
      table_rows: table_rows
    }
  end

  defp do_prim_loop(_g, t_set, step, target_steps, trace_rev) when step > target_steps do
    {trace_rev, t_set}
  end

  defp do_prim_loop(g, t_set, step, target_steps, trace_rev) do
    candidates =
      Enum.flat_map(g.edges, fn e ->
        u_in? = MapSet.member?(t_set, e.u)
        v_in? = MapSet.member?(t_set, e.v)

        cond do
          u_in? and not v_in? -> [%{tree_v: e.u, new_v: e.v, w: e.w}]
          v_in? and not u_in? -> [%{tree_v: e.v, new_v: e.u, w: e.w}]
          true -> []
        end
      end)

    case candidates do
      [] ->
        {trace_rev, t_set}

      list ->
        best =
          Enum.min_by(list, fn c ->
            {c.w, Graph.natural_key(c.tree_v), Graph.natural_key(c.new_v)}
          end)

        row = %{
          step: step,
          edge: "(#{best.tree_v},#{best.new_v})",
          tree_vertex: best.tree_v,
          new_vertex: best.new_v,
          weight: best.w
        }

        do_prim_loop(g, MapSet.put(t_set, best.new_v), step + 1, target_steps, [row | trace_rev])
    end
  end

  @doc """
  Enumerates all spanning trees of a small undirected graph (`n <= 7`), sorted by total weight.
  """
  @spec all_spanning_trees(Graph.t() | term()) :: [%{edges: [String.t()], weight: number()}]
  def all_spanning_trees(graph_like) do
    g = Graph.from_content(graph_like)
    n = length(g.vertices)

    if n <= 1 do
      [%{edges: [], weight: 0}]
    else
      edges = Enum.reject(g.edges, &(&1.u == &1.v))

      edges
      |> combinations(n - 1)
      |> Enum.filter(&forms_spanning_tree?(g.vertices, &1))
      |> Enum.map(fn chosen ->
        tokens =
          chosen
          |> Enum.map(&Graph.format_undirected_pair(&1.u, &1.v))
          |> Enum.sort()

        weight = Enum.reduce(chosen, 0, &(&1.w + &2))
        %{edges: tokens, weight: weight}
      end)
      |> Enum.sort_by(&{&1.weight, &1.edges})
    end
  end

  defp forms_spanning_tree?(vertices, edges) do
    uf = Map.new(vertices, &{&1, &1})

    case Enum.reduce_while(edges, uf, fn e, acc ->
           {ru, acc} = uf_find(acc, e.u)
           {rv, acc} = uf_find(acc, e.v)

           if ru == rv do
             {:halt, :cycle}
           else
             {:cont, Map.put(acc, ru, rv)}
           end
         end) do
      :cycle -> false
      _uf_done -> length(edges) == length(vertices) - 1
    end
  end

  defp combinations(_list, 0), do: [[]]
  defp combinations([], _k), do: []

  defp combinations([h | t], k) when k > 0 do
    with_h = for rest <- combinations(t, k - 1), do: [h | rest]
    without_h = combinations(t, k)
    with_h ++ without_h
  end

  defp uf_find(uf, x) do
    parent = Map.fetch!(uf, x)

    if parent == x do
      {x, uf}
    else
      {root, uf_compressed} = uf_find(uf, parent)
      {root, Map.put(uf_compressed, x, root)}
    end
  end
end
