defmodule NetLab.Solvers.Tsp do
  @moduledoc """
  Travelling salesman problem lower bounds, greedy construction, 2-opt local search,
  and small-instance exact enumeration:

    * `one_tree/2` — minimum 1-tree for vertex `s` (MST on `V \\ {s}` + 2 cheapest edges at `s`)
    * `best_one_tree/1` — evaluates `one_tree/2` over every vertex and takes the maximum bound
    * `nearest_neighbor/2` — greedy nearest-neighbour tour from `start` (ties: smallest index)
    * `two_opt/2` — evaluates all non-adjacent 2-opt moves on a tour and applies the best strictly positive gain
    * `two_opt_search/2` — iterates `two_opt/2` until a 2-opt local optimum is reached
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
  Evaluates every non-adjacent 2-opt move on symmetric graph `graph_like` for `tour`
  (closed or open vertex list) and applies the move with the largest strictly positive gain.

  Ties in gain are broken by smallest edge index `i`, then smallest `j`.
  If no move has a strictly positive gain, returns `gain: 0`, `new_tour: closed_tour`,
  and `local_optimum?: true` while still reporting `best_raw_gain` (which may be `<= 0`).
  """
  @spec two_opt(Graph.t() | term(), [String.t() | integer()]) :: map()
  def two_opt(graph_like, tour) when is_list(tour) and tour != [] do
    g = Graph.from_content(graph_like)
    closed = normalize_closed_tour!(g, tour)
    n = length(closed) - 1
    old_length = tour_cost(g, closed, 0)

    if old_length == :inf do
      raise ArgumentError, "tour contains missing edge: #{inspect(closed)}"
    end

    all_moves =
      if n >= 4 do
        for i <- 0..(n - 3),
            j <- (i + 2)..(n - 1),
            not (i == 0 and j == n - 1),
            a = Enum.at(closed, i),
            b = Enum.at(closed, i + 1),
            c = Enum.at(closed, j),
            d = Enum.at(closed, j + 1),
            dab = Graph.edge_weight(g, a, b),
            dcd = Graph.edge_weight(g, c, d),
            dac = Graph.edge_weight(g, a, c),
            dbd = Graph.edge_weight(g, b, d),
            is_number(dab) and is_number(dcd) and is_number(dac) and is_number(dbd) do
          gain = dab + dcd - dac - dbd

          new_tour =
            Enum.slice(closed, 0..i) ++
              Enum.reverse(Enum.slice(closed, (i + 1)..j)) ++
              Enum.slice(closed, (j + 1)..n)

          %{
            i: i,
            j: j,
            a: a,
            b: b,
            c: c,
            d: d,
            dab: dab,
            dcd: dcd,
            dac: dac,
            dbd: dbd,
            gain: gain,
            removed_edges:
              Enum.sort([Graph.format_undirected_pair(a, b), Graph.format_undirected_pair(c, d)]),
            added_edges:
              Enum.sort([Graph.format_undirected_pair(a, c), Graph.format_undirected_pair(b, d)]),
            reversed_segment: Enum.slice(closed, (i + 1)..j),
            new_tour: new_tour,
            new_length: old_length - gain
          }
        end
        |> Enum.sort_by(fn m -> {-m.gain, m.i, m.j} end)
      else
        []
      end

    best_raw_move = List.first(all_moves)
    best_raw_gain = if best_raw_move, do: best_raw_move.gain, else: nil
    pos_moves = Enum.filter(all_moves, &(&1.gain > 0))

    case pos_moves do
      [] ->
        %{
          tour: closed,
          old_length: old_length,
          gain: 0,
          best_raw_gain: best_raw_gain,
          new_tour: closed,
          new_length: old_length,
          removed_edges: [],
          added_edges: [],
          improved?: false,
          local_optimum?: true,
          unique_best?: true,
          best_move: nil,
          moves: all_moves
        }

      [best | _] ->
        unique_best? = Enum.count(pos_moves, &(&1.gain == best.gain)) == 1

        %{
          tour: closed,
          old_length: old_length,
          gain: best.gain,
          best_raw_gain: best_raw_gain,
          new_tour: best.new_tour,
          new_length: best.new_length,
          removed_edges: best.removed_edges,
          added_edges: best.added_edges,
          improved?: true,
          local_optimum?: false,
          unique_best?: unique_best?,
          best_move: best,
          moves: all_moves
        }
    end
  end

  @doc """
  Iterates `two_opt/2` from `tour` until no strictly positive 2-opt move remains.
  """
  @spec two_opt_search(Graph.t() | term(), [String.t() | integer()]) :: map()
  def two_opt_search(graph_like, tour) do
    g = Graph.from_content(graph_like)
    do_two_opt_search(g, tour, [])
  end

  defp do_two_opt_search(g, tour, steps_rev) do
    step = two_opt(g, tour)

    if step.improved? do
      do_two_opt_search(g, step.new_tour, [step | steps_rev])
    else
      %{
        tour: step.tour,
        length: step.old_length,
        best_raw_gain: step.best_raw_gain,
        steps: Enum.reverse(steps_rev)
      }
    end
  end

  defp normalize_closed_tour!(%Graph{} = g, tour) do
    raw = Enum.map(tour, &to_string/1)

    closed =
      if length(raw) >= 2 and hd(raw) == List.last(raw) do
        raw
      else
        raw ++ [hd(raw)]
      end

    inner = Enum.drop(closed, -1)

    if length(inner) < 3 or length(Enum.uniq(inner)) != length(inner) do
      raise ArgumentError, "invalid TSP tour: #{inspect(tour)}"
    end

    Enum.each(inner, fn v ->
      if v not in g.vertices do
        raise ArgumentError, "tour vertex #{inspect(v)} is not in graph"
      end
    end)

    closed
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
