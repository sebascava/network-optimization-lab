defmodule NetLab.Solvers.Tsp do
  @moduledoc """
  Travelling salesman problem lower bounds, greedy construction, and small-instance
  exact enumeration:

    * `one_tree/2` — minimum 1-tree for vertex `s` (MST on `V \\ {s}` + 2 cheapest edges at `s`)
    * `best_one_tree/1` — evaluates `one_tree/2` over every vertex and takes the maximum bound
    * `nearest_neighbor/2` — greedy nearest-neighbour tour from `start` (ties: smallest index)
    * `optimal_tour/1` — brute-force Hamiltonian cycle oracle on small graphs (`n <= 8`)
  """

  alias NetLab.Solvers.{Graph, Mst}

  @doc """
  Computes the minimum 1-tree for special vertex `s`.
  """
  @spec one_tree(Graph.t() | term(), String.t()) :: map()
  def one_tree(graph_like, s_vertex) do
    g = Graph.from_content(graph_like)
    s = to_string(s_vertex)

    if s not in g.vertices do
      raise ArgumentError, "vertex #{inspect(s)} is not in graph"
    end

    rest_vertices = Enum.reject(g.vertices, &(&1 == s))
    sub = Graph.induced_subgraph(g, rest_vertices)
    mst = Mst.kruskal(sub)

    incident_s =
      g.edges
      |> Enum.flat_map(fn e ->
        cond do
          e.u == s and e.v != s ->
            [%{other: e.v, w: e.w, token: Graph.format_undirected_pair(s, e.v)}]

          e.v == s and e.u != s ->
            [%{other: e.u, w: e.w, token: Graph.format_undirected_pair(s, e.u)}]

          true ->
            []
        end
      end)
      |> Enum.sort_by(fn c -> {c.w, Graph.natural_key(c.other)} end)

    if not mst.connected? or length(incident_s) < 2 do
      raise ArgumentError, "1-tree undefined: V \\ {#{s}} disconnected or degree(#{s}) < 2"
    end

    two_s = Enum.take(incident_s, 2)
    two_weight = Enum.reduce(two_s, 0, &(&1.w + &2))
    all_edges = Enum.sort(mst.edges ++ Enum.map(two_s, & &1.token))
    bound = mst.weight + two_weight

    # Check if every vertex has degree 2 in the 1-tree (i.e. it is already a tour)
    deg_map =
      Enum.reduce(
        mst.edge_pairs ++ Enum.map(two_s, &{s, &1.other, &1.w}),
        Map.new(g.vertices, &{&1, 0}),
        fn {u, v, _w}, acc ->
          acc
          |> Map.update!(u, &(&1 + 1))
          |> Map.update!(v, &(&1 + 1))
        end
      )

    tour? = Enum.all?(deg_map, fn {_v, d} -> d == 2 end)

    %{
      vertex: s,
      edges: all_edges,
      mst_edges: mst.edges,
      mst_weight: mst.weight,
      incident_edges: Enum.map(two_s, & &1.token),
      incident_weight: two_weight,
      bound: bound,
      tour?: tour?
    }
  end

  @doc """
  Evaluates the minimum 1-tree bound for every vertex `s in V` and returns the best (maximum)
  lower bound along with `[s, bound]` table rows.
  """
  @spec best_one_tree(Graph.t() | term()) :: map()
  def best_one_tree(graph_like) do
    g = Graph.from_content(graph_like)

    results =
      Enum.map(g.vertices, fn s ->
        {s, one_tree(g, s)}
      end)

    {best_s, best_res} =
      Enum.max_by(results, fn {_s, res} -> res.bound end)

    table_rows = Enum.map(results, fn {s, res} -> [s, res.bound] end)

    %{
      best_vertex: best_s,
      best_bound: best_res.bound,
      best_edges: best_res.edges,
      by_vertex: Map.new(results),
      columns: ["s", "bound"],
      column_types: [:token, :number],
      table_rows: table_rows
    }
  end

  @doc """
  Constructs a greedy nearest-neighbour tour starting and ending at `start`.
  Ties go to the vertex with the smallest natural index.
  """
  @spec nearest_neighbor(Graph.t() | term(), String.t()) :: %{
          tour: [String.t()],
          length: number()
        }
  def nearest_neighbor(graph_like, start_vertex) do
    g = Graph.from_content(graph_like)
    start = to_string(start_vertex)

    if start not in g.vertices do
      raise ArgumentError, "start vertex #{inspect(start)} is not in graph"
    end

    unvisited = Enum.reject(g.vertices, &(&1 == start))
    {tour_without_close, path_len, last_v} = do_nn(g, start, unvisited, [start], 0)

    close_w = Graph.edge_weight(g, last_v, start)

    if close_w == :inf do
      raise ArgumentError, "cannot close nearest-neighbour tour from #{last_v} to #{start}"
    end

    %{
      tour: tour_without_close ++ [start],
      length: path_len + close_w
    }
  end

  defp do_nn(_g, curr, [], tour_rev, len), do: {Enum.reverse(tour_rev), len, curr}

  defp do_nn(g, curr, unvisited, tour_rev, len) do
    candidates =
      for v <- unvisited,
          w = Graph.edge_weight(g, curr, v),
          is_number(w) do
        {v, w}
      end

    if candidates == [] do
      raise ArgumentError,
            "nearest-neighbour stuck at #{curr} with unvisited #{inspect(unvisited)}"
    end

    {next_v, best_w} =
      Enum.min_by(candidates, fn {v, w} -> {w, Graph.natural_key(v)} end)

    do_nn(g, next_v, List.delete(unvisited, next_v), [next_v | tour_rev], len + best_w)
  end

  @doc """
  Brute-force minimum Hamiltonian cycle oracle on small graphs (`n <= 8`).
  Returns `%{tour: [...], length: min_len}` or `nil` if no Hamiltonian cycle exists.
  """
  @spec optimal_tour(Graph.t() | term()) :: %{tour: [String.t()], length: number()} | nil
  def optimal_tour(graph_like) do
    g = Graph.from_content(graph_like)

    case g.vertices do
      [] ->
        nil

      [single] ->
        %{tour: [single, single], length: 0}

      [first | rest] ->
        tours =
          rest
          |> permutations()
          |> Enum.flat_map(fn perm ->
            cycle = [first | perm] ++ [first]

            case tour_cost(g, cycle, 0) do
              :inf -> []
              cost -> [%{tour: cycle, length: cost}]
            end
          end)

        case tours do
          [] -> nil
          list -> Enum.min_by(list, & &1.length)
        end
    end
  end

  defp tour_cost(_g, [_last], acc), do: acc

  defp tour_cost(g, [u, v | rest], acc) do
    case Graph.edge_weight(g, u, v) do
      :inf -> :inf
      w -> tour_cost(g, [v | rest], acc + w)
    end
  end

  defp permutations([]), do: [[]]

  defp permutations(list) do
    for x <- list, rest <- permutations(List.delete(list, x)), do: [x | rest]
  end
end
