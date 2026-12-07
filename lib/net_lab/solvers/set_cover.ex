defmodule NetLab.Solvers.SetCover do
  @moduledoc """
  Set covering 0-1 matrix reduction and exact small-instance solver (`|J| <= 14`).

  Applies reduction tests in the strict textbook order, restarting from the top after
  every modification:
    1. Infeasible row (`U_s == empty`)
    2. Essential location (`U_s == {t}` -> `x_t = 1`, delete column `t` and all rows covered by `t`)
    3. Dominating rows (`U_s subseteq U_t` -> delete larger row `t`)
    4. Dominated columns (`L_t subseteq L_s` -> `x_t = 0`, delete smaller column `t`)
  """

  alias NetLab.Content.Instance
  alias NetLab.Solvers.Graph

  @doc """
  Normalises a set covering input (a row->columns map `U`, a `%Content.Instance{kind: :matrix}`,
  or a 2D 0-1 list) into `%{rows: [row_id], cols: [col_id], u_map: %{row_id => MapSet.t()}, cells: [[0 | 1]]}`.
  """
  @spec to_matrix(map() | Instance.t() | [[0 | 1]]) :: %{
          rows: [String.t()],
          cols: [String.t()],
          u_map: %{String.t() => MapSet.t(String.t())},
          cells: [[0 | 1]]
        }
  def to_matrix(%Instance{rows: rows, cols: cols, cells: cells}) do
    u_map =
      rows
      |> Enum.with_index()
      |> Map.new(fn {r_id, r_idx} ->
        row_cells = Enum.at(cells, r_idx)

        covered_by =
          cols
          |> Enum.with_index()
          |> Enum.filter(fn {_c_id, c_idx} -> Enum.at(row_cells, c_idx) == 1 end)
          |> Enum.map(&elem(&1, 0))
          |> MapSet.new()

        {to_string(r_id), covered_by}
      end)

    %{
      rows: Enum.map(rows, &to_string/1),
      cols: Enum.map(cols, &to_string/1),
      u_map: u_map,
      cells: cells
    }
  end

  def to_matrix(cells) when is_list(cells) do
    m = length(cells)
    n = cells |> List.first([]) |> length()
    rows = Enum.map(1..max(m, 1)//1, &Integer.to_string/1) |> Enum.take(m)
    cols = Enum.map(1..max(n, 1)//1, &Integer.to_string/1) |> Enum.take(n)
    to_matrix(%Instance{kind: :matrix, rows: rows, cols: cols, cells: cells})
  end

  def to_matrix(u_raw) when is_map(u_raw) do
    u_map =
      Map.new(u_raw, fn {r, list} ->
        set =
          case list do
            %MapSet{} = ms -> MapSet.new(ms, &to_string/1)
            enum -> MapSet.new(enum, &to_string/1)
          end

        {to_string(r), set}
      end)

    rows = u_map |> Map.keys() |> Enum.sort_by(&Graph.natural_key/1)

    cols =
      u_map
      |> Map.values()
      |> Enum.reduce(MapSet.new(), &MapSet.union/2)
      |> Enum.sort_by(&Graph.natural_key/1)

    cells =
      for r <- rows do
        u_r = Map.fetch!(u_map, r)
        for c <- cols, do: if(MapSet.member?(u_r, c), do: 1, else: 0)
      end

    %{rows: rows, cols: cols, u_map: u_map, cells: cells}
  end

  @doc """
  Reduces a set covering instance completely, returning `{:infeasible, row_id}` if an
  uncoverable row appears, or a summary map with `fixed_one`, `fixed_zero`, `remaining`,
  and `trace`.
  """
  @spec reduce(term()) :: map() | {:infeasible, String.t()}
  def reduce(input) do
    %{cols: cols, u_map: u_map} = to_matrix(input)

    state = %{
      u: u_map,
      cols: MapSet.new(cols),
      ones: MapSet.new(),
      zeros: MapSet.new(),
      trace_rev: []
    }

    case do_reduce_loop(state) do
      {:infeasible, row_id} ->
        {:infeasible, row_id}

      done ->
        fixed_one = Enum.sort_by(done.ones, &Graph.natural_key/1)
        fixed_zero = Enum.sort_by(done.zeros, &Graph.natural_key/1)
        rem_rows = done.u |> Map.keys() |> Enum.sort_by(&Graph.natural_key/1)
        rem_cols = Enum.sort_by(done.cols, &Graph.natural_key/1)

        %{
          fixed_one: fixed_one,
          fixed_zero: fixed_zero,
          remaining_u:
            Map.new(done.u, fn {r, set} ->
              {r, Enum.sort_by(set, &Graph.natural_key/1)}
            end),
          remaining_rows: rem_rows,
          remaining_cols: rem_cols,
          solved_by_reduction?: map_size(done.u) == 0,
          trace: Enum.reverse(done.trace_rev)
        }
    end
  end

  defp do_reduce_loop(state) do
    rows_sorted = state.u |> Map.keys() |> Enum.sort_by(&Graph.natural_key/1)

    case Enum.find(rows_sorted, fn r -> MapSet.size(Map.fetch!(state.u, r)) == 0 end) do
      infeasible_r when not is_nil(infeasible_r) ->
        {:infeasible, infeasible_r}

      nil ->
        with :none <- step_essential(state, rows_sorted),
             :none <- step_dominating_rows(state, rows_sorted),
             :none <- step_dominated_columns(state) do
          state
        else
          {:changed, next_state} -> do_reduce_loop(next_state)
        end
    end
  end

  defp step_essential(state, rows_sorted) do
    case Enum.find(rows_sorted, fn r -> MapSet.size(Map.fetch!(state.u, r)) == 1 end) do
      nil ->
        :none

      row_s ->
        [col_t] = MapSet.to_list(Map.fetch!(state.u, row_s))

        covered_rows =
          rows_sorted
          |> Enum.filter(fn r -> MapSet.member?(Map.fetch!(state.u, r), col_t) end)

        u_after =
          state.u
          |> Map.drop(covered_rows)
          |> Map.new(fn {r, set} -> {r, MapSet.delete(set, col_t)} end)

        entry = %{rule: :essential, row: row_s, column: col_t, covered_rows: covered_rows}

        {:changed,
         %{
           state
           | u: u_after,
             cols: MapSet.delete(state.cols, col_t),
             ones: MapSet.put(state.ones, col_t),
             trace_rev: [entry | state.trace_rev]
         }}
    end
  end

  defp step_dominating_rows(state, rows_sorted) do
    pair =
      Enum.find_value(rows_sorted, fn s ->
        u_s = Map.fetch!(state.u, s)

        Enum.find_value(rows_sorted, fn t ->
          u_t = Map.fetch!(state.u, t)

          if s != t and MapSet.subset?(u_s, u_t) and
               (not MapSet.equal?(u_s, u_t) or Graph.natural_lte?(s, t)) do
            {s, t}
          else
            nil
          end
        end)
      end)

    case pair do
      nil ->
        :none

      {s, t} ->
        entry = %{rule: :dominating_row, dominator: s, deleted_row: t}

        {:changed,
         %{
           state
           | u: Map.delete(state.u, t),
             trace_rev: [entry | state.trace_rev]
         }}
    end
  end

  defp step_dominated_columns(state) do
    if map_size(state.u) == 0 do
      :none
    else
      cols_sorted = Enum.sort_by(state.cols, &Graph.natural_key/1)

      l_map =
        Map.new(cols_sorted, fn j ->
          covered =
            state.u
            |> Enum.filter(fn {_r, set} -> MapSet.member?(set, j) end)
            |> Enum.map(&elem(&1, 0))
            |> MapSet.new()

          {j, covered}
        end)

      pair =
        Enum.find_value(cols_sorted, fn s ->
          l_s = Map.fetch!(l_map, s)

          Enum.find_value(cols_sorted, fn t ->
            l_t = Map.fetch!(l_map, t)

            if s != t and MapSet.subset?(l_t, l_s) and
                 (not MapSet.equal?(l_t, l_s) or Graph.natural_lte?(s, t)) do
              {s, t}
            else
              nil
            end
          end)
        end)

      case pair do
        nil ->
          :none

        {s, t} ->
          u_after = Map.new(state.u, fn {r, set} -> {r, MapSet.delete(set, t)} end)
          entry = %{rule: :dominated_column, dominator: s, deleted_col: t}

          {:changed,
           %{
             state
             | u: u_after,
               cols: MapSet.delete(state.cols, t),
               zeros: MapSet.put(state.zeros, t),
               trace_rev: [entry | state.trace_rev]
           }}
      end
    end
  end

  @doc """
  Solves a set covering instance exactly (`|remaining_cols| <= 14`) by reducing first and
  enumerating minimum-cardinality subsets on any cyclic core that remains.
  """
  @spec solve(term()) :: map() | {:infeasible, String.t()}
  def solve(input) do
    case reduce(input) do
      {:infeasible, row_id} ->
        {:infeasible, row_id}

      red ->
        if red.solved_by_reduction? do
          %{
            optimum: length(red.fixed_one),
            selected: red.fixed_one,
            reduction: red
          }
        else
          rem_u =
            Map.new(red.remaining_u, fn {r, list} -> {r, MapSet.new(list)} end)

          extra = enumerate_min_cover(rem_u, red.remaining_cols)

          case extra do
            nil ->
              {:infeasible, hd(red.remaining_rows)}

            chosen_extra ->
              selected =
                (red.fixed_one ++ chosen_extra)
                |> Enum.sort_by(&Graph.natural_key/1)

              %{
                optimum: length(selected),
                selected: selected,
                reduction: red
              }
          end
        end
    end
  end

  defp enumerate_min_cover(rem_u, rem_cols) do
    max_k = length(rem_cols)

    Enum.find_value(0..max_k//1, fn k ->
      rem_cols
      |> combinations(k)
      |> Enum.find(&covers_all?(rem_u, &1))
    end)
  end

  defp covers_all?(u_map, chosen_cols) do
    chosen_set = MapSet.new(chosen_cols)

    Enum.all?(u_map, fn {_r, u_r} ->
      not MapSet.disjoint?(u_r, chosen_set)
    end)
  end

  defp combinations(_list, 0), do: [[]]
  defp combinations([], _k), do: []

  defp combinations([h | t], k) when k > 0 do
    with_h = for rest <- combinations(t, k - 1), do: [h | rest]
    without_h = combinations(t, k)
    with_h ++ without_h
  end
end
