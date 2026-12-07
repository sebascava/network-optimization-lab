defmodule NetLab.Solvers.Euler do
  @moduledoc """
  Eulerian graph classification and deterministic smallest-index Eulerian circuit construction:

    * `classify/1` — returns `:euler_circuit`, `:euler_path`, `:neither`, or `:disconnected`
    * `circuit/3` — follows the exact hand-construction rule:
      1. `Z := [start]`
      2. Choose `v` in `Z` of smallest index with an unvisited incident edge
      3. Walk from `v` always choosing the unvisited edge to the smallest-index endpoint until
         back at `v` without unvisited edges (sub-circuit `K`)
      4. Replace the first occurrence of `v` in `Z` by `K`; repeat until all edges are visited
  """

  alias NetLab.Solvers.Graph

  @type classification :: :euler_circuit | :euler_path | :neither | :disconnected

  @doc """
  Classifies an undirected graph by connectivity and vertex degrees.
  """
  @spec classify(Graph.t() | term()) :: %{
          kind: classification(),
          connected?: boolean(),
          odd_vertices: [String.t()],
          degrees: %{String.t() => non_neg_integer()}
        }
  def classify(graph_like) do
    g = Graph.from_content(graph_like)
    degs = Graph.degrees(g)

    odd =
      g.vertices
      |> Enum.filter(&(rem(Map.fetch!(degs, &1), 2) == 1))
      |> Enum.sort_by(&Graph.natural_key/1)

    conn? = edges_connected?(g, degs)

    kind =
      cond do
        not conn? -> :disconnected
        odd == [] -> :euler_circuit
        length(odd) == 2 -> :euler_path
        true -> :neither
      end

    %{
      kind: kind,
      connected?: conn?,
      odd_vertices: odd,
      degrees: degs
    }
  end

  @doc """
  Constructs an Eulerian circuit starting at `start` using the smallest-index sub-circuit
  splicing procedure.
  """
  @spec circuit(Graph.t() | term(), String.t(), keyword()) :: map()
  def circuit(graph_like, start, _opts \\ []) do
    g = Graph.from_content(graph_like)
    s = to_string(start)

    if s not in g.vertices do
      raise ArgumentError, "start vertex #{inspect(s)} is not in graph"
    end

    info = classify(g)

    if info.kind != :euler_circuit do
      raise ArgumentError,
            "graph does not have an Eulerian circuit (classification: #{info.kind})"
    end

    unvisited = MapSet.new(g.edges, & &1.id)
    {z, subcircuits} = build_euler_circuit(g, [s], unvisited, [])

    %{
      circuit: z,
      first_subcircuit: List.first(subcircuits, [s]),
      subcircuits: subcircuits
    }
  end

  defp build_euler_circuit(g, z, unvisited, subcircuits_rev) do
    if MapSet.size(unvisited) == 0 do
      {z, Enum.reverse(subcircuits_rev)}
    else
      v =
        z
        |> Enum.uniq()
        |> Enum.filter(&has_unvisited_edge?(g, &1, unvisited))
        |> Enum.min_by(&Graph.natural_key/1)

      {k, rem_unvisited} = walk_subcircuit(g, v, unvisited, [v])
      new_z = splice_first(z, v, k)
      build_euler_circuit(g, new_z, rem_unvisited, [k | subcircuits_rev])
    end
  end

  defp walk_subcircuit(g, curr, unvisited, path_rev) do
    candidates =
      g.edges
      |> Enum.filter(&MapSet.member?(unvisited, &1.id))
      |> Enum.flat_map(fn e ->
        cond do
          e.u == curr -> [{e.v, e.id}]
          e.v == curr -> [{e.u, e.id}]
          true -> []
        end
      end)

    case candidates do
      [] ->
        {Enum.reverse(path_rev), unvisited}

      list ->
        {next_v, edge_id} =
          Enum.min_by(list, fn {nbr, eid} -> {Graph.natural_key(nbr), eid} end)

        walk_subcircuit(g, next_v, MapSet.delete(unvisited, edge_id), [next_v | path_rev])
    end
  end

  defp has_unvisited_edge?(g, v, unvisited) do
    Enum.any?(g.edges, fn e ->
      MapSet.member?(unvisited, e.id) and (e.u == v or e.v == v)
    end)
  end

  defp splice_first([], _v, _k), do: []
  defp splice_first([v | rest], v, k), do: k ++ rest
  defp splice_first([h | rest], v, k), do: [h | splice_first(rest, v, k)]

  defp edges_connected?(%Graph{edges: []}, _degs), do: true

  defp edges_connected?(%Graph{} = g, _degs) do
    Graph.connected?(g)
  end
end
