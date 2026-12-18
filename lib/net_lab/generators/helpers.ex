defmodule NetLab.Generators.Helpers do
  @moduledoc """
  Shared pure helpers for seeded problem generators: parameter validation,
  deterministic PRNG utilities, random graph/matrix builders, coordinate layouts,
  and LaTeX formatting.
  """

  alias NetLab.Content.{Graph, Instance}
  alias NetLab.Solvers.Graph, as: SGraph

  @default_max_attempts 120

  @spec default_max_attempts() :: pos_integer()
  def default_max_attempts, do: @default_max_attempts

  # ---------- Parameter Validation & PRNG Helpers ----------

  @spec search_valid(:rand.state(), non_neg_integer(), (:rand.state() ->
                                                          {:ok, map(), :rand.state()}
                                                          | {:retry, :rand.state()})) :: map()
  def search_valid(_rng, 0, _fun) do
    raise RuntimeError, "generator failed to find a valid instance within retry budget"
  end

  def search_valid(rng, attempts_left, fun) do
    case fun.(rng) do
      {:ok, payload, _rng_next} -> payload
      {:retry, rng_next} -> search_valid(rng_next, attempts_left - 1, fun)
    end
  end

  @spec parse_int_pair!(map(), String.t(), {integer(), integer()}, integer(), integer()) ::
          {integer(), integer()}
  def parse_int_pair!(params, key, {def_lo, def_hi}, min_allowed, max_allowed) do
    case Map.get(params, key) do
      nil ->
        {def_lo, def_hi}

      [lo, hi]
      when is_integer(lo) and is_integer(hi) and lo <= hi and lo >= min_allowed and
             hi <= max_allowed ->
        {lo, hi}

      n when is_integer(n) and n >= min_allowed and n <= max_allowed ->
        {n, n}

      other ->
        raise ArgumentError, "invalid generator parameter #{inspect(key)}: #{inspect(other)}"
    end
  end

  @spec parse_density!(map(), String.t(), number()) :: float()
  def parse_density!(params, key, default) do
    case Map.get(params, key, default) do
      d when is_number(d) and d > 0 and d <= 1.0 -> d * 1.0
      other -> raise ArgumentError, "invalid density parameter #{inspect(key)}: #{inspect(other)}"
    end
  end

  @spec rand_between(integer(), integer(), :rand.state()) :: {integer(), :rand.state()}
  def rand_between(lo, lo, rng), do: {lo, rng}

  def rand_between(lo, hi, rng) when lo < hi do
    {k, rng_next} = :rand.uniform_s(hi - lo + 1, rng)
    {lo + k - 1, rng_next}
  end

  @spec shuffle_s([term()], :rand.state()) :: {[term()], :rand.state()}
  def shuffle_s([], rng), do: {[], rng}

  def shuffle_s(list, rng) do
    {tagged, rng_out} =
      Enum.reduce(list, {[], rng}, fn item, {acc, r0} ->
        {x, r1} = :rand.uniform_s(r0)
        {[{x, item} | acc], r1}
      end)

    sorted = tagged |> Enum.sort_by(&elem(&1, 0)) |> Enum.map(&elem(&1, 1))
    {sorted, rng_out}
  end

  # ---------- Random Graph & Metric Builders ----------

  def build_reachable_network(vertices, directed, extra_count, {w_lo, w_hi}, rng) do
    [root | rest] = vertices

    {tree_edges, _reached, rng} =
      Enum.reduce(rest, {[], [root], rng}, fn v, {es, vis, r0} ->
        {idx, r1} = :rand.uniform_s(length(vis), r0)
        u = Enum.at(vis, idx - 1)
        {w, r2} = rand_between(w_lo, w_hi, r1)
        {[%{u: u, v: v, w: w} | es], vis ++ [v], r2}
      end)

    existing =
      MapSet.new(tree_edges, fn e ->
        if directed, do: {e.u, e.v}, else: SGraph.format_undirected_pair(e.u, e.v)
      end)

    candidates =
      if directed do
        for u <- vertices,
            v <- vertices,
            u != v,
            not MapSet.member?(existing, {u, v}),
            not MapSet.member?(existing, {v, u}),
            do: {u, v}
      else
        for {u, i} <- Enum.with_index(vertices),
            {v, j} <- Enum.with_index(vertices),
            i < j,
            not MapSet.member?(existing, SGraph.format_undirected_pair(u, v)),
            do: {u, v}
      end

    {shuffled, rng} = shuffle_s(candidates, rng)

    {extras, rng} =
      shuffled
      |> Enum.take(extra_count)
      |> Enum.reduce({[], rng}, fn {u, v}, {acc, r0} ->
        {w, r1} = rand_between(w_lo, w_hi, r0)
        {[%{u: u, v: v, w: w} | acc], r1}
      end)

    {Enum.reverse(tree_edges) ++ Enum.reverse(extras), rng}
  end

  def build_undirected_connected_edges(vertices, extra, {w_lo, w_hi}, distinct?, rng) do
    n = length(vertices)
    total_m = n - 1 + extra

    {weight_pool, rng} =
      if distinct? do
        {shuffled_ws, rx} = Enum.to_list(w_lo..w_hi) |> shuffle_s(rng)
        {Enum.take(shuffled_ws, total_m), rx}
      else
        Enum.reduce(1..total_m, {[], rng}, fn _, {acc, r0} ->
          {w, r1} = rand_between(w_lo, w_hi, r0)
          {[w | acc], r1}
        end)
      end

    {[first | rest], rng} = shuffle_s(vertices, rng)

    {tree_pairs, _vis, rng} =
      Enum.reduce(rest, {[], [first], rng}, fn v, {ps, vis, r0} ->
        {idx, r1} = :rand.uniform_s(length(vis), r0)
        u = Enum.at(vis, idx - 1)
        {a, b} = if SGraph.natural_lte?(u, v), do: {u, v}, else: {v, u}
        {[{a, b} | ps], [v | vis], r1}
      end)

    existing = MapSet.new(tree_pairs)

    rem_pairs =
      for {u, i} <- Enum.with_index(vertices),
          {v, j} <- Enum.with_index(vertices),
          i < j,
          not MapSet.member?(existing, {u, v}),
          do: {u, v}

    {shuffled_rem, rng} = shuffle_s(rem_pairs, rng)
    chosen_pairs = Enum.reverse(tree_pairs) ++ Enum.take(shuffled_rem, extra)
    {shuffled_weights, rng} = shuffle_s(weight_pool, rng)

    edges =
      Enum.zip(chosen_pairs, shuffled_weights)
      |> Enum.map(fn {{u, v}, w} -> %{u: u, v: v, w: w} end)
      |> Enum.sort_by(fn e -> {SGraph.natural_key(e.u), SGraph.natural_key(e.v)} end)

    {edges, rng}
  end

  def build_complete_graph_edges(vertices, {w_lo, w_hi}, distinct?, rng) do
    pairs =
      for {u, i} <- Enum.with_index(vertices),
          {v, j} <- Enum.with_index(vertices),
          i < j,
          do: {u, v}

    m = length(pairs)

    {weights, rng} =
      if distinct? do
        {ws, rx} = Enum.to_list(w_lo..w_hi) |> shuffle_s(rng)
        {Enum.take(ws, m), rx}
      else
        Enum.reduce(1..m, {[], rng}, fn _, {acc, r0} ->
          {w, r1} = rand_between(w_lo, w_hi, r0)
          {[w | acc], r1}
        end)
      end

    edges =
      Enum.zip(pairs, weights)
      |> Enum.map(fn {{u, v}, w} -> %{u: u, v: v, w: w} end)

    {edges, rng}
  end

  def random_distinct_points(count, lo, hi, rng) do
    do_random_points(count, lo, hi, MapSet.new(), [], rng)
  end

  def random_distinct_points_excluding(count, lo, hi, excluded_pt, rng) do
    do_random_points(count, lo, hi, MapSet.new([excluded_pt]), [], rng)
  end

  defp do_random_points(0, _lo, _hi, _seen, acc, rng), do: {Enum.reverse(acc), rng}

  defp do_random_points(left, lo, hi, seen, acc, rng) do
    {x, r1} = rand_between(lo, hi, rng)
    {y, r2} = rand_between(lo, hi, r1)
    pt = {x, y}

    if MapSet.member?(seen, pt) do
      do_random_points(left, lo, hi, seen, acc, r2)
    else
      do_random_points(left - 1, lo, hi, MapSet.put(seen, pt), [pt | acc], r2)
    end
  end

  def build_metric_distance_matrix(coords, metric) do
    indexed = Enum.with_index(coords)

    for {{x1, y1}, i} <- indexed do
      for {{x2, y2}, j} <- indexed do
        if i == j do
          nil
        else
          dx = abs(x1 - x2)
          dy = abs(y1 - y2)

          case metric do
            "manhattan" -> max(1, dx + dy)
            "euclidean" -> max(1, round(:math.sqrt(dx * dx + dy * dy)))
          end
        end
      end
    end
  end

  def edges_to_upper_cost_matrix(vertices, edges) do
    weight_map =
      Map.new(edges, fn e ->
        {SGraph.format_undirected_pair(e.u, e.v), e.w}
      end)

    cells =
      for {u, i} <- Enum.with_index(vertices) do
        for {v, j} <- Enum.with_index(vertices) do
          if j <= i do
            nil
          else
            Map.get(weight_map, SGraph.format_undirected_pair(u, v), "inf")
          end
        end
      end

    %Instance{
      kind: :matrix,
      rows: vertices,
      cols: vertices,
      cells: cells,
      caption: %{
        en: "Symmetric cost matrix (upper triangle; $\\infty$ = no direct link)",
        es: "Matriz de costos simétrica (triángulo superior; $\\infty$ = sin enlace directo)"
      }
    }
  end

  # ---------- Coordinate Layouts ----------

  def build_layered_content_graph(directed, vertices, edges) do
    coords = layered_coords(length(vertices))

    v_structs =
      Enum.zip(vertices, coords)
      |> Enum.map(fn {id, {x, y}} -> %{id: id, label: nil, x: x, y: y} end)

    e_structs =
      Enum.map(edges, fn e ->
        %{
          u: e.u,
          v: e.v,
          w: Map.get(e, :w),
          l: Map.get(e, :l),
          c: Map.get(e, :c),
          x: Map.get(e, :x)
        }
      end)

    %Graph{directed: directed, vertices: v_structs, edges: e_structs}
  end

  def build_flow_content_graph(vertices, edges) do
    coords = layered_coords(length(vertices))

    v_structs =
      Enum.zip(vertices, coords)
      |> Enum.map(fn {id, {x, y}} -> %{id: id, label: nil, x: x, y: y} end)

    e_structs =
      Enum.map(edges, fn e ->
        %{u: e.u, v: e.v, w: nil, l: e.l, c: e.c, x: nil}
      end)

    %Graph{directed: true, vertices: v_structs, edges: e_structs}
  end

  def build_polygon_content_graph(directed, vertices, edges) do
    n = length(vertices)

    v_structs =
      vertices
      |> Enum.with_index()
      |> Enum.map(fn {id, idx} ->
        angle = :math.pi() - 2.0 * :math.pi() * idx / max(n, 1)
        x = Float.round(3.0 + 2.6 * :math.cos(angle), 3)
        y = Float.round(2.6 + 2.4 * :math.sin(angle), 3)
        %{id: id, label: nil, x: x, y: y}
      end)

    e_structs =
      Enum.map(edges, fn e ->
        %{
          u: e.u,
          v: e.v,
          w: Map.get(e, :w),
          l: nil,
          c: nil,
          x: nil
        }
      end)

    %Graph{directed: directed, vertices: v_structs, edges: e_structs}
  end

  defp layered_coords(5), do: [{0, 1.2}, {2.2, 2.4}, {2.2, 0.0}, {4.4, 2.1}, {6.2, 1.0}]

  defp layered_coords(6),
    do: [{0, 1.2}, {2.1, 2.4}, {2.1, 0.0}, {4.3, 2.4}, {4.3, 0.0}, {6.4, 1.2}]

  defp layered_coords(7),
    do: [{0, 1.2}, {2.0, 2.5}, {2.0, -0.1}, {4.0, 1.2}, {6.0, 2.5}, {6.0, -0.1}, {8.0, 1.2}]

  defp layered_coords(n) do
    Enum.map(0..(n - 1), fn idx ->
      angle = :math.pi() - 2.0 * :math.pi() * idx / max(n, 1)
      {Float.round(3.0 + 2.8 * :math.cos(angle), 3), Float.round(2.5 + 2.2 * :math.sin(angle), 3)}
    end)
  end

  # ---------- LaTeX Formatters ----------

  def format_latex_set([]), do: "\\emptyset"
  def format_latex_set(list), do: "\\{" <> Enum.join(list, ", ") <> "\\}"

  def format_tour_tex(vertices), do: Enum.join(vertices, "\\text{-}")
end
