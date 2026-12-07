defmodule NetLab.Solvers.Graph do
  @moduledoc """
  Pure functional graph representation and helpers shared by `NetLab.Solvers.*`.
  Converts `%NetLab.Content.Graph{}` and `%NetLab.Content.Instance{}` (`:graph` or
  cost `:matrix`) into a normalised graph preserving declared vertex order.
  """

  alias NetLab.Content

  @enforce_keys [:directed, :vertices, :vertex_rank, :edges]
  defstruct [:directed, :vertices, :vertex_rank, :edges]

  @type edge :: %{
          id: non_neg_integer(),
          u: String.t(),
          v: String.t(),
          w: number(),
          l: number(),
          c: number(),
          x: number()
        }

  @type t :: %__MODULE__{
          directed: boolean(),
          vertices: [String.t()],
          vertex_rank: %{String.t() => non_neg_integer()},
          edges: [edge()]
        }

  @doc """
  Builds a `%NetLab.Solvers.Graph{}` from a `%NetLab.Content.Graph{}`,
  `%NetLab.Content.Instance{}`, or plain map `%{directed: bool, vertices: [...], edges: [...]}`.
  """
  @spec from_content(t() | Content.Graph.t() | Content.Instance.t() | map()) :: t()
  def from_content(%__MODULE__{} = g), do: g

  def from_content(%Content.Instance{kind: :graph, graph: %Content.Graph{} = g}) do
    from_content(g)
  end

  def from_content(%Content.Instance{kind: kind, rows: rows, cols: cols, cells: cells})
      when kind in [:matrix, :table] and is_list(rows) and is_list(cols) and is_list(cells) do
    from_cost_matrix(rows, cols, cells)
  end

  def from_content(%Content.Graph{directed: directed, vertices: raw_vs, edges: raw_es}) do
    vertices = Enum.map(raw_vs, &to_string(&1.id))
    build(directed, vertices, raw_es)
  end

  def from_content(%{directed: directed, vertices: raw_vs, edges: raw_es}) do
    vertices =
      Enum.map(raw_vs, fn
        %{id: id} -> to_string(id)
        %{"id" => id} -> to_string(id)
        v -> to_string(v)
      end)

    build(directed, vertices, raw_es)
  end

  @doc """
  Constructs a solver graph directly from `directed`, `vertices` (list of string IDs),
  and `raw_edges` (maps or `{u, v, w}` tuples).
  """
  @spec build(boolean(), [String.t()], [map() | tuple()]) :: t()
  def build(directed, vertices, raw_edges) when is_boolean(directed) and is_list(vertices) do
    vs = Enum.map(vertices, &to_string/1)
    rank = vs |> Enum.with_index() |> Map.new()

    edges =
      raw_edges
      |> Enum.with_index()
      |> Enum.map(fn {e, idx} -> normalize_edge(e, idx) end)

    %__MODULE__{
      directed: directed,
      vertices: vs,
      vertex_rank: rank,
      edges: edges
    }
  end

  defp normalize_edge({u, v}, idx) do
    %{id: idx, u: to_string(u), v: to_string(v), w: 1, l: 0, c: 1, x: 0}
  end

  defp normalize_edge({u, v, w}, idx) when is_number(w) do
    %{id: idx, u: to_string(u), v: to_string(v), w: w, l: 0, c: w, x: 0}
  end

  defp normalize_edge(e, idx) when is_map(e) do
    u = (Map.get(e, :u) || Map.get(e, "u")) |> to_string()
    v = (Map.get(e, :v) || Map.get(e, "v")) |> to_string()
    w = Map.get(e, :w) || Map.get(e, "w")
    l = Map.get(e, :l) || Map.get(e, "l") || 0
    c = Map.get(e, :c) || Map.get(e, "c")
    x = Map.get(e, :x) || Map.get(e, "x") || 0

    eff_w = if is_number(w), do: w, else: if(is_number(c), do: c, else: 1)
    eff_c = if is_number(c), do: c, else: eff_w

    %{id: idx, u: u, v: v, w: eff_w, l: l, c: eff_c, x: x}
  end

  @doc """
  Builds a graph from a square cost matrix (`nil` or `"inf"` = no edge).
  Upper-triangular matrices (all `nil` below the diagonal) and symmetric matrices
  produce an undirected graph; asymmetric full matrices produce a directed graph.
  """
  @spec from_cost_matrix([String.t()], [String.t()], [[term()]]) :: t()
  def from_cost_matrix(rows, cols, cells) do
    if rows != cols do
      raise ArgumentError, "cost matrix must have matching row and column vertex lists"
    end

    n = length(rows)

    upper_triangular? =
      Enum.all?(0..max(n - 1, 0)//1, fn r ->
        Enum.all?(0..max(r - 1, 0)//1, fn c ->
          c >= r or is_nil(cell_at(cells, r, c))
        end)
      end)

    symmetric? =
      upper_triangular? or
        Enum.all?(0..max(n - 1, 0)//1, fn r ->
          Enum.all?(0..max(n - 1, 0)//1, fn c ->
            cell_at(cells, r, c) == cell_at(cells, c, r)
          end)
        end)

    if symmetric? do
      raw_edges =
        for r <- 0..max(n - 1, 0)//1,
            c <- (r + 1)..(n - 1)//1,
            w =
              parse_matrix_weight(cell_at(cells, r, c)) ||
                parse_matrix_weight(cell_at(cells, c, r)),
            is_number(w) do
          %{u: Enum.at(rows, r), v: Enum.at(cols, c), w: w}
        end

      build(false, rows, raw_edges)
    else
      raw_edges =
        for r <- 0..max(n - 1, 0)//1,
            c <- 0..max(n - 1, 0)//1,
            r != c,
            w = parse_matrix_weight(cell_at(cells, r, c)),
            is_number(w) do
          %{u: Enum.at(rows, r), v: Enum.at(cols, c), w: w}
        end

      build(true, rows, raw_edges)
    end
  end

  defp cell_at(cells, r, c) do
    cells |> Enum.at(r, []) |> Enum.at(c)
  end

  defp parse_matrix_weight(nil), do: nil
  defp parse_matrix_weight(w) when is_number(w), do: w

  defp parse_matrix_weight(s) when is_binary(s) do
    trimmed = s |> String.trim() |> String.downcase()

    if trimmed in ["", "-", "inf", "∞", "+inf", "infinity"] do
      nil
    else
      case Float.parse(trimmed) do
        {num, ""} -> if trunc(num) == num, do: trunc(num), else: num
        _ -> nil
      end
    end
  end

  @doc """
  Returns outgoing neighbours `[{neighbor_id, min_weight}]` from `u`, ordered by `vertex_rank`.
  For undirected graphs, edges are traversable in both directions.
  """
  @spec outgoing(t(), String.t()) :: [{String.t(), number()}]
  def outgoing(%__MODULE__{directed: directed} = g, u) do
    g.edges
    |> Enum.reduce(%{}, fn e, acc ->
      cond do
        e.u == u ->
          Map.update(acc, e.v, e.w, &min(&1, e.w))

        not directed and e.v == u ->
          Map.update(acc, e.u, e.w, &min(&1, e.w))

        true ->
          acc
      end
    end)
    |> Enum.sort_by(fn {v, _w} -> rank(g, v) end)
  end

  @doc """
  Returns incoming neighbours `[{predecessor_id, min_weight}]` into `v`, ordered by `vertex_rank`.
  Used by backward search in bidirectional Dijkstra.
  """
  @spec incoming(t(), String.t()) :: [{String.t(), number()}]
  def incoming(%__MODULE__{directed: false} = g, v), do: outgoing(g, v)

  def incoming(%__MODULE__{directed: true} = g, v) do
    g.edges
    |> Enum.reduce(%{}, fn e, acc ->
      if e.v == v do
        Map.update(acc, e.u, e.w, &min(&1, e.w))
      else
        acc
      end
    end)
    |> Enum.sort_by(fn {u, _w} -> rank(g, u) end)
  end

  @doc """
  Returns the minimum edge weight from `u` to `v` (respecting `directed`), or `:inf` if none exists.
  """
  @spec edge_weight(t(), String.t(), String.t()) :: number() | :inf
  def edge_weight(%__MODULE__{directed: directed, edges: edges}, u, v) do
    weights =
      for e <- edges,
          (e.u == u and e.v == v) or (not directed and e.u == v and e.v == u) do
        e.w
      end

    case weights do
      [] -> :inf
      list -> Enum.min(list)
    end
  end

  @doc """
  Returns the 0-based declaration rank of `v` in `g.vertices`.
  """
  @spec rank(t(), String.t()) :: non_neg_integer()
  def rank(%__MODULE__{vertex_rank: rank_map}, v) do
    Map.get(rank_map, v, 999_999)
  end

  @doc """
  Induced subgraph keeping only vertices in `keep_vertices` (preserving order).
  """
  @spec induced_subgraph(t(), [String.t()]) :: t()
  def induced_subgraph(%__MODULE__{} = g, keep_vertices) do
    keep_set = MapSet.new(keep_vertices)
    vs = Enum.filter(g.vertices, &MapSet.member?(keep_set, &1))

    es =
      g.edges
      |> Enum.filter(&(MapSet.member?(keep_set, &1.u) and MapSet.member?(keep_set, &1.v)))
      |> Enum.with_index()
      |> Enum.map(fn {e, idx} -> %{e | id: idx} end)

    %__MODULE__{
      directed: g.directed,
      vertices: vs,
      vertex_rank: vs |> Enum.with_index() |> Map.new(),
      edges: es
    }
  end

  @doc """
  Computes undirected degrees `%{vertex_id => non_neg_integer()}` (loops count twice).
  """
  @spec degrees(t()) :: %{String.t() => non_neg_integer()}
  def degrees(%__MODULE__{vertices: vs, edges: es}) do
    init = Map.new(vs, &{&1, 0})

    Enum.reduce(es, init, fn e, acc ->
      acc
      |> Map.update!(e.u, &(&1 + 1))
      |> Map.update!(e.v, &(&1 + 1))
    end)
  end

  @doc """
  Returns connected components (ignoring arc direction) as a list of vertex lists.
  """
  @spec components(t()) :: [[String.t()]]
  def components(%__MODULE__{vertices: vs, edges: es} = g) do
    adj =
      Enum.reduce(es, Map.new(vs, &{&1, []}), fn e, acc ->
        acc
        |> Map.update!(e.u, &[e.v | &1])
        |> Map.update!(e.v, &[e.u | &1])
      end)

    {comps_rev, _visited} =
      Enum.reduce(vs, {[], MapSet.new()}, fn v, {acc_comps, visited} ->
        if MapSet.member?(visited, v) do
          {acc_comps, visited}
        else
          comp_set = bfs_component(adj, [v], MapSet.new([v]))
          comp = Enum.sort_by(comp_set, &rank(g, &1))
          {[comp | acc_comps], MapSet.union(visited, comp_set)}
        end
      end)

    Enum.reverse(comps_rev)
  end

  defp bfs_component(_adj, [], visited), do: visited

  defp bfs_component(adj, [u | rest], visited) do
    nbrs =
      adj
      |> Map.get(u, [])
      |> Enum.reject(&MapSet.member?(visited, &1))
      |> Enum.uniq()

    new_visited = Enum.reduce(nbrs, visited, &MapSet.put(&2, &1))
    bfs_component(adj, rest ++ nbrs, new_visited)
  end

  @doc """
  Returns `true` if all vertices in the graph belong to a single connected component.
  """
  @spec connected?(t()) :: boolean()
  def connected?(%__MODULE__{vertices: []}), do: true
  def connected?(%__MODULE__{} = g), do: length(components(g)) == 1

  @doc """
  Natural ordering key so numeric vertex IDs sort numerically (`"2"` before `"10"`)
  before non-numeric IDs.
  """
  @spec natural_key(String.t()) :: {0, integer()} | {1, String.t()}
  def natural_key(s) when is_binary(s) do
    case Integer.parse(s) do
      {n, ""} -> {0, n}
      _ -> {1, s}
    end
  end

  @doc """
  Returns `true` if `a <= b` under natural ordering.
  """
  @spec natural_lte?(String.t(), String.t()) :: boolean()
  def natural_lte?(a, b), do: natural_key(a) <= natural_key(b)

  @doc """
  Formats an undirected vertex pair `(a,b)` with `a <= b` under natural ordering.
  """
  @spec format_undirected_pair(String.t(), String.t()) :: String.t()
  def format_undirected_pair(u, v) do
    if natural_lte?(u, v), do: "(#{u},#{v})", else: "(#{v},#{u})"
  end

  @doc """
  Formats a set cell string `"{1,2,3}"` or `"{}"` preserving the given list order.
  """
  @spec format_set([String.t()]) :: String.t()
  def format_set([]), do: "{}"
  def format_set(list), do: "{" <> Enum.join(list, ",") <> "}"
end
