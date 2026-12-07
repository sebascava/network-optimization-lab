defmodule NetLab.Solvers.MaxFlow do
  @moduledoc """
  Ford-Fulkerson labelling algorithm with lower and upper arc bounds `(l_{ij}, u_{ij})`
  and minimum `q-s` cut evaluation (`sum u_{ij} - sum l_{ji}`).

  Follows the exact scanning conventions of the course:
    * First labelled, first scanned (FIFO queue)
    * When scanning `i`, candidate vertices `j` are examined in `opts[:order]` (defaulting
      to `graph.vertices`)
    * For each candidate `j`, the forward arc `[i, j]` is checked before the backward arc `[j, i]`
  """

  alias NetLab.Solvers.Graph

  @doc """
  Runs Ford-Fulkerson labelling from `source` (`q`) to `sink` (`s`).

  ## Options
    * `:order` — vertex scanning order list (defaults to `graph.vertices`)
    * `:start_flow` — `false` (default, zero flow), `true` (uses `edge.x` from graph), or
      a map `%{{u, v} => flow}`
  """
  @spec ford_fulkerson(Graph.t() | term(), String.t(), String.t(), keyword()) :: map()
  def ford_fulkerson(graph_like, source, sink, opts \\ []) do
    g = Graph.from_content(graph_like)
    q = to_string(source)
    s = to_string(sink)

    if q not in g.vertices or s not in g.vertices or q == s do
      raise ArgumentError, "source and sink must be distinct vertices in graph"
    end

    order =
      case Keyword.get(opts, :order) do
        nil -> g.vertices
        list when is_list(list) -> Enum.map(list, &to_string/1)
      end

    arcs =
      Map.new(g.edges, fn e ->
        {{e.u, e.v}, %{u: e.u, v: e.v, l: e.l || 0, c: e.c || e.w || 0, x: e.x || 0}}
      end)

    init_flow =
      case Keyword.get(opts, :start_flow, false) do
        true ->
          Map.new(arcs, fn {pair, a} -> {pair, a.x} end)

        flow_map when is_map(flow_map) ->
          Map.new(arcs, fn {pair, _a} ->
            {pair, Map.get(flow_map, pair, 0)}
          end)

        _ ->
          Map.new(arcs, fn {pair, _a} -> {pair, 0} end)
      end

    validate_feasible_flow!(arcs, init_flow, g.vertices, q, s)

    {final_flow, final_labels, trace_rev} =
      do_ff_loop(arcs, init_flow, q, s, order, 1, [])

    trace = Enum.reverse(trace_rev)
    value = flow_value(final_flow, q)
    cut_s = Enum.filter(order, &Map.has_key?(final_labels, &1))
    cut_cap = cut_capacity_arcs(arcs, cut_s)

    table_rows =
      Enum.map(trace, fn r ->
        [r.iteration, r.semi_path, r.epsilon, r.value]
      end)

    %{
      value: value,
      flow: final_flow,
      cut: cut_s,
      cut_capacity: cut_cap,
      final_labels: final_labels,
      trace: trace,
      columns: ["iteration", "semi-path", "epsilon", "value"],
      column_types: [:number, :token, :number, :number],
      table_rows: table_rows
    }
  end

  defp do_ff_loop(arcs, flow, q, s, order, iter, trace_rev) do
    init_labels = %{q => %{pred: s, arc: nil, sign: :plus, eps: :inf}}
    queue = :queue.from_list([q])
    labels = scan_queue(queue, init_labels, arcs, flow, s, order)

    if Map.has_key?(labels, s) do
      eps = Map.fetch!(labels, s).eps
      {semi_path_vs, new_flow} = augment_along_labels(labels, flow, q, s, eps)
      val = flow_value(new_flow, q)

      entry = %{
        iteration: iter,
        semi_path_vertices: semi_path_vs,
        semi_path: Enum.join(semi_path_vs, "-"),
        epsilon: eps,
        value: val,
        labels: labels
      }

      do_ff_loop(arcs, new_flow, q, s, order, iter + 1, [entry | trace_rev])
    else
      {flow, labels, trace_rev}
    end
  end

  defp scan_queue(queue, labels, arcs, flow, sink, order) do
    if Map.has_key?(labels, sink) do
      labels
    else
      case :queue.out(queue) do
        {:empty, _} ->
          labels

        {{:value, i}, rest_q} ->
          eps_i = Map.fetch!(labels, i).eps

          {next_labels, next_q} =
            Enum.reduce_while(order, {labels, rest_q}, fn j, {lbl_acc, q_acc} ->
              if Map.has_key?(lbl_acc, j) do
                {:cont, {lbl_acc, q_acc}}
              else
                case try_label_neighbor(arcs, flow, i, j, eps_i) do
                  nil ->
                    {:cont, {lbl_acc, q_acc}}

                  lbl ->
                    updated_lbls = Map.put(lbl_acc, j, lbl)
                    updated_q = :queue.in(j, q_acc)

                    if j == sink do
                      {:halt, {updated_lbls, updated_q}}
                    else
                      {:cont, {updated_lbls, updated_q}}
                    end
                end
              end
            end)

          scan_queue(next_q, next_labels, arcs, flow, sink, order)
      end
    end
  end

  defp try_label_neighbor(arcs, flow, i, j, eps_i) do
    fwd = Map.get(arcs, {i, j})
    bwd = Map.get(arcs, {j, i})

    cond do
      not is_nil(fwd) and Map.fetch!(flow, {i, j}) < fwd.c ->
        slack = fwd.c - Map.fetch!(flow, {i, j})
        %{pred: i, arc: {i, j}, sign: :plus, eps: min_eps(eps_i, slack)}

      not is_nil(bwd) and Map.fetch!(flow, {j, i}) > bwd.l ->
        slack = Map.fetch!(flow, {j, i}) - bwd.l
        %{pred: i, arc: {j, i}, sign: :minus, eps: min_eps(eps_i, slack)}

      true ->
        nil
    end
  end

  defp augment_along_labels(labels, flow, q, s, eps) do
    do_augment_back(labels, flow, q, s, eps, [s])
  end

  defp do_augment_back(_labels, flow, q, q, _eps, path_acc), do: {path_acc, flow}

  defp do_augment_back(labels, flow, q, curr, eps, path_acc) do
    %{pred: pred, arc: arc, sign: sign} = Map.fetch!(labels, curr)
    delta = if sign == :plus, do: eps, else: -eps
    updated_flow = Map.update!(flow, arc, &(&1 + delta))
    do_augment_back(labels, updated_flow, q, pred, eps, [pred | path_acc])
  end

  @doc """
  Computes the capacity `c(S, S_bar) = sum_{i in S, j not in S} u_{ij} - sum_{i not in S, j in S} l_{ij}`
  of a cut `S`.
  """
  @spec cut_capacity(Graph.t() | term(), [String.t()]) :: number()
  def cut_capacity(graph_like, s_vertices) do
    g = Graph.from_content(graph_like)

    arcs =
      Map.new(g.edges, fn e ->
        {{e.u, e.v}, %{u: e.u, v: e.v, l: e.l || 0, c: e.c || e.w || 0}}
      end)

    cut_capacity_arcs(arcs, Enum.map(s_vertices, &to_string/1))
  end

  defp cut_capacity_arcs(arcs, s_vertices) do
    s_set = MapSet.new(s_vertices)

    Enum.reduce(arcs, 0, fn {{u, v}, a}, acc ->
      u_in? = MapSet.member?(s_set, u)
      v_in? = MapSet.member?(s_set, v)

      cond do
        u_in? and not v_in? -> acc + a.c
        not u_in? and v_in? -> acc - a.l
        true -> acc
      end
    end)
  end

  @doc """
  Enumerates all `2^(|V|-2)` `q-s` cuts on small networks (`|V| <= 12`) and returns
  `%{capacity: min_cap, cut: best_s}` as a brute-force oracle for ExUnit tests.
  """
  @spec brute_force_min_cut(Graph.t() | term(), String.t(), String.t()) :: %{
          capacity: number(),
          cut: [String.t()]
        }
  def brute_force_min_cut(graph_like, source, sink) do
    g = Graph.from_content(graph_like)
    q = to_string(source)
    s = to_string(sink)
    middle = Enum.reject(g.vertices, &(&1 in [q, s]))

    middle
    |> power_set()
    |> Enum.map(fn subset ->
      cut = [q | subset]
      %{cut: cut, capacity: cut_capacity(g, cut)}
    end)
    |> Enum.min_by(& &1.capacity)
  end

  defp power_set([]), do: [[]]

  defp power_set([h | t]) do
    rest = power_set(t)
    rest ++ Enum.map(rest, &[h | &1])
  end

  defp flow_value(flow, q) do
    Enum.reduce(flow, 0, fn {{u, v}, f}, acc ->
      cond do
        u == q -> acc + f
        v == q -> acc - f
        true -> acc
      end
    end)
  end

  defp validate_feasible_flow!(arcs, flow, vertices, q, s) do
    Enum.each(arcs, fn {pair, a} ->
      f = Map.fetch!(flow, pair)

      if f < a.l or f > a.c do
        raise ArgumentError,
              "initial flow #{f} on arc #{inspect(pair)} violates bounds (#{a.l}, #{a.c})"
      end
    end)

    Enum.each(vertices, fn v ->
      if v not in [q, s] do
        inflow =
          Enum.reduce(flow, 0, fn {{_u, to}, f}, acc -> if to == v, do: acc + f, else: acc end)

        outflow =
          Enum.reduce(flow, 0, fn {{from, _to}, f}, acc ->
            if from == v, do: acc + f, else: acc
          end)

        if inflow != outflow do
          raise ArgumentError,
                "initial flow violates conservation at vertex #{inspect(v)}: in=#{inflow}, out=#{outflow}"
        end
      end
    end)
  end

  defp min_eps(:inf, b), do: b
  defp min_eps(a, b), do: min(a, b)
end
