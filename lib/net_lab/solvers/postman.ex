defmodule NetLab.Solvers.Postman do
  @moduledoc """
  Chinese postman problem solver on connected, weighted, undirected graphs:

    1. Identifies odd-degree vertices `V_u`
    2. Computes all-pairs shortest distances and shortest paths between vertices in `V_u`
    3. Enumerates all `(2k - 1)!!` perfect matchings of `V_u` (for `|V_u| <= 10`)
    4. Selects the minimum-cost matching, duplicates the shortest-path edges of each
       matched pair, and constructs an Eulerian circuit on the extended multigraph
  """

  alias NetLab.Solvers.{Euler, Graph, ShortestPath}

  @doc """
  Solves the Chinese postman problem on `graph_like`.

  ## Options
    * `:start` — start vertex for the returned Eulerian tour (defaults to smallest-index vertex)
  """
  @spec solve(Graph.t() | term(), keyword()) :: map()
  def solve(graph_like, opts \\ []) do
    g = Graph.from_content(graph_like)

    if not Graph.connected?(g) do
      raise ArgumentError, "Chinese postman problem requires a connected graph"
    end

    start =
      case Keyword.get(opts, :start) do
        nil -> Enum.min_by(g.vertices, &Graph.natural_key/1)
        v -> to_string(v)
      end

    base_cost = Enum.reduce(g.edges, 0, &(&1.w + &2))
    info = Euler.classify(g)
    odd = info.odd_vertices

    if length(odd) > 10 do
      raise ArgumentError,
            "enumeration matching supports at most 10 odd vertices, got #{length(odd)}"
    end

    if odd == [] do
      euler_res = Euler.circuit(g, start)

      %{
        odd: [],
        base_cost: base_cost,
        matching_cost: 0,
        cost: base_cost,
        matchings: [],
        matchings_table: [],
        best_matching: [],
        duplicated_edges: [],
        tour: euler_res.circuit
      }
    else
      sp_by_odd =
        Map.new(odd, fn u ->
          {u, ShortestPath.dijkstra(g, u)}
        end)

      raw_matchings = enumerate_perfect_matchings(odd)

      evaluated_matchings =
        Enum.map(raw_matchings, fn pairs ->
          cost =
            Enum.reduce(pairs, 0, fn {u, v}, acc ->
              acc + Map.fetch!(sp_by_odd[u].dist, v)
            end)

          token =
            "{" <>
              (pairs
               |> Enum.map(fn {u, v} -> "(#{u},#{v})" end)
               |> Enum.join(",")) <> "}"

          %{pairs: pairs, token: token, cost: cost}
        end)

      best = Enum.min_by(evaluated_matchings, fn m -> {m.cost, m.token} end)

      duplicated_edge_structs =
        Enum.flat_map(best.pairs, fn {u, v} ->
          path = reconstruct_sp_path(sp_by_odd[u].pred, u, v)
          path_to_edges(g, path)
        end)

      dup_tokens =
        duplicated_edge_structs
        |> Enum.map(&Graph.format_undirected_pair(&1.u, &1.v))
        |> Enum.sort()

      next_id = length(g.edges)

      extra_edges =
        duplicated_edge_structs
        |> Enum.with_index(next_id)
        |> Enum.map(fn {e, idx} -> %{e | id: idx} end)

      extended_graph = %Graph{g | edges: g.edges ++ extra_edges}
      euler_res = Euler.circuit(extended_graph, start)

      matchings_table =
        Enum.map(evaluated_matchings, fn m -> [m.token, m.cost] end)

      %{
        odd: odd,
        base_cost: base_cost,
        matching_cost: best.cost,
        cost: base_cost + best.cost,
        matchings: evaluated_matchings,
        matchings_table: matchings_table,
        best_matching: best.pairs,
        duplicated_edges: dup_tokens,
        tour: euler_res.circuit
      }
    end
  end

  defp enumerate_perfect_matchings([]), do: [[]]

  defp enumerate_perfect_matchings([first | rest]) do
    Enum.flat_map(rest, fn partner ->
      remaining = List.delete(rest, partner)

      for sub <- enumerate_perfect_matchings(remaining) do
        [{first, partner} | sub]
      end
    end)
  end

  defp reconstruct_sp_path(pred_map, source, target) do
    do_backtrack(pred_map, source, target, [target])
  end

  defp do_backtrack(_pred_map, source, source, acc), do: acc

  defp do_backtrack(pred_map, source, curr, acc) do
    p = Map.fetch!(pred_map, curr)
    do_backtrack(pred_map, source, p, [p | acc])
  end

  defp path_to_edges(g, [u, v | rest]) do
    edge =
      g.edges
      |> Enum.filter(&((&1.u == u and &1.v == v) or (&1.u == v and &1.v == u)))
      |> Enum.min_by(&{&1.w, &1.id})

    [edge | path_to_edges(g, [v | rest])]
  end

  defp path_to_edges(_g, _), do: []
end
