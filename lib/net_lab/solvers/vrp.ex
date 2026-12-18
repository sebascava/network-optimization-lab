defmodule NetLab.Solvers.Vrp do
  @moduledoc """
  Capacitated vehicle routing problem (CVRP) heuristics:

    * `savings/3` / `savings/4` — Clarke–Wright parallel savings algorithm
  """

  alias NetLab.Solvers.Graph

  @doc """
  Runs the parallel Clarke–Wright savings algorithm on a symmetric distance graph or cost matrix.

  ## Parameters

    * `graph_like` — `%Graph{}`, `%Content.Graph{}`, `%Content.Instance{}`, or plain map
    * `demands` — map `%{customer_id => demand}` (string or integer keys) or list of demands
      (either `n + 1` values aligned with `g.vertices` including the depot, or `n` values
      aligned with non-depot customers)
    * `capacity` — vehicle capacity `Q` (positive number)
    * `opts` — optional keyword list:
      * `:depot` — depot vertex id (default `"0"`)

  Merges routes in order of decreasing positive saving `s_ij = c_0i + c_0j - c_ij`
  (ties broken by natural order of `{i, j}`) whenever `i` and `j` are in different routes,
  both are endpoints (adjacent to the depot), and the combined load is `<= capacity`.
  """
  @spec savings(Graph.t() | term(), map() | [number()], number(), keyword()) :: map()
  def savings(graph_like, demands, capacity, opts \\ [])

  def savings(graph_like, demands, capacity, opts) when is_number(capacity) and capacity > 0 do
    g = Graph.from_content(graph_like)
    depot = Keyword.get(opts, :depot, "0") |> to_string()

    if depot not in g.vertices do
      raise ArgumentError, "depot vertex #{inspect(depot)} is not in graph"
    end

    customers =
      g.vertices
      |> Enum.reject(&(&1 == depot))
      |> Enum.sort_by(&Graph.natural_key/1)

    demand_map = normalize_demands(demands, g.vertices, customers, depot)

    Enum.each(customers, fn c ->
      q = Map.fetch!(demand_map, c)

      if not is_number(q) or q < 0 or q > capacity do
        raise ArgumentError,
              "invalid demand #{inspect(q)} for customer #{c} with capacity #{capacity}"
      end
    end)

    all_savings =
      for {i, idx_i} <- Enum.with_index(customers),
          {j, idx_j} <- Enum.with_index(customers),
          idx_i < idx_j do
        c0i = fetch_weight!(g, depot, i)
        c0j = fetch_weight!(g, depot, j)
        cij = fetch_weight!(g, i, j)
        s_val = c0i + c0j - cij

        %{
          i: i,
          j: j,
          token: Graph.format_undirected_pair(i, j),
          saving: s_val,
          c0i: c0i,
          c0j: c0j,
          cij: cij
        }
      end
      |> Enum.sort_by(fn entry ->
        {-entry.saving, Graph.natural_key(entry.i), Graph.natural_key(entry.j)}
      end)

    positive_savings = Enum.filter(all_savings, &(&1.saving > 0))

    unique_positive_savings? =
      positive_savings
      |> Enum.map(& &1.saving)
      |> then(&(length(Enum.uniq(&1)) == length(&1)))

    initial_routes =
      Enum.map(customers, fn c ->
        %{customers: [c], load: Map.fetch!(demand_map, c)}
      end)

    {final_routes_raw, merges_rev, trace_rev} =
      Enum.reduce(positive_savings, {initial_routes, [], []}, fn entry,
                                                                 {routes, merges_acc, trace_acc} ->
        %{i: i, j: j, saving: s_val, token: token} = entry
        ri = Enum.find(routes, &(i in &1.customers))
        rj = Enum.find(routes, &(j in &1.customers))

        cond do
          ri == rj ->
            step =
              Map.merge(entry, %{action: :reject, reason: :same_route, route: nil, load: nil})

            {routes, merges_acc, [step | trace_acc]}

          not endpoint?(ri.customers, i) or not endpoint?(rj.customers, j) ->
            step =
              Map.merge(entry, %{action: :reject, reason: :not_endpoint, route: nil, load: nil})

            {routes, merges_acc, [step | trace_acc]}

          ri.load + rj.load > capacity ->
            step =
              Map.merge(entry, %{
                action: :reject,
                reason: :capacity,
                route: nil,
                load: ri.load + rj.load
              })

            {routes, merges_acc, [step | trace_acc]}

          true ->
            left =
              if List.last(ri.customers) == i,
                do: ri.customers,
                else: Enum.reverse(ri.customers)

            right =
              if hd(rj.customers) == j,
                do: rj.customers,
                else: Enum.reverse(rj.customers)

            merged = %{customers: left ++ right, load: ri.load + rj.load}
            remaining = Enum.reject(routes, &(&1 == ri or &1 == rj))

            merge_entry = %{
              pair: {i, j},
              token: token,
              saving: s_val,
              route: merged.customers,
              load: merged.load
            }

            step =
              Map.merge(entry, %{
                action: :merge,
                reason: nil,
                route: merged.customers,
                load: merged.load
              })

            {[merged | remaining], [merge_entry | merges_acc], [step | trace_acc]}
        end
      end)

    route_details =
      final_routes_raw
      |> Enum.map(fn %{customers: custs, load: load} ->
        oriented =
          if Graph.natural_lte?(hd(custs), List.last(custs)),
            do: custs,
            else: Enum.reverse(custs)

        path = [depot | oriented] ++ [depot]
        dist = path_length(g, path)
        cluster_members = Enum.sort_by(oriented, &Graph.natural_key/1)

        %{
          customers: oriented,
          path: path,
          cluster: Graph.format_set(cluster_members),
          cluster_members: cluster_members,
          load: load,
          length: dist
        }
      end)
      |> Enum.sort_by(fn rd -> Graph.natural_key(hd(rd.cluster_members)) end)

    total_length = Enum.reduce(route_details, 0, &(&1.length + &2))
    merges = Enum.reverse(merges_rev)

    %{
      depot: depot,
      capacity: capacity,
      demands: demand_map,
      savings: all_savings,
      savings_map: Map.new(all_savings, &{&1.token, &1.saving}),
      merges: merges,
      merged_pairs: Enum.map(merges, & &1.token),
      trace: Enum.reverse(trace_rev),
      routes: Enum.map(route_details, & &1.customers),
      route_details: route_details,
      clusters: Enum.map(route_details, & &1.cluster),
      length: total_length,
      unique_positive_savings?: unique_positive_savings?
    }
  end

  def savings(_graph_like, _demands, capacity, _opts) do
    raise ArgumentError, "capacity must be a positive number, got: #{inspect(capacity)}"
  end

  defp normalize_demands(demands, _vertices, customers, _depot) when is_map(demands) do
    str_map = Map.new(demands, fn {k, v} -> {to_string(k), v} end)

    Map.new(customers, fn c ->
      case Map.fetch(str_map, c) do
        {:ok, q} -> {c, q}
        :error -> raise ArgumentError, "missing demand for customer #{inspect(c)}"
      end
    end)
  end

  defp normalize_demands(demands, vertices, customers, depot) when is_list(demands) do
    cond do
      length(demands) == length(vertices) ->
        vertices
        |> Enum.zip(demands)
        |> Enum.reject(fn {v, _q} -> v == depot end)
        |> Map.new()

      length(demands) == length(customers) ->
        customers
        |> Enum.zip(demands)
        |> Map.new()

      true ->
        raise ArgumentError,
              "demands list length #{length(demands)} does not match #{length(customers)} customers or #{length(vertices)} vertices"
    end
  end

  defp endpoint?(customers, v) do
    hd(customers) == v or List.last(customers) == v
  end

  defp fetch_weight!(g, u, v) do
    case Graph.edge_weight(g, u, v) do
      :inf -> raise ArgumentError, "missing distance between #{u} and #{v}"
      w -> w
    end
  end

  defp path_length(_g, [_last]), do: 0

  defp path_length(g, [u, v | rest]) do
    fetch_weight!(g, u, v) + path_length(g, [v | rest])
  end
end
