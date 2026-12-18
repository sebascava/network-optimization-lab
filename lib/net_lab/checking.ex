defmodule NetLab.Checking do
  @moduledoc """
  Evaluates user answers against `%NetLab.Content.Answer{}` (or plain map)
  specifications across all supported answer kinds, delegating lexical parsing
  and canonicalisation to `NetLab.Checking.Normalizer`:

    * `:number` — exact or within `tolerance` (supports `"inf"` / `"∞"` and decimal comma)
    * `:choice` — single 0-based option index
    * `:multi_choice` — set of 0-based option indices with partial credit
    * `:sequence` — ordered list of tokens (optional `accept_reversed: true`)
    * `:set` — unordered set of tokens (optional `undirected_pairs: true`, VRP cluster sets)
    * `:table` — row-by-row grid with typed columns (`:number`, `:token`, `:set`), reporting
      every wrong cell and `first_wrong: %{row: r, col: c, ...}`
    * `:matrix` — fixed-dimension cell-by-cell grid (`"inf"` / `"∞"`, `"-"`, numbers), reporting
      `first_wrong: %{row: r, col: c, ...}`
    * `:self_check` — returns the rubric (and evaluates checked rubric items when provided)
  """

  alias NetLab.Checking.Normalizer
  alias NetLab.Content.Answer

  @type status :: :ok | :partial | :wrong | :self_check

  @type wrong_cell :: %{
          row: non_neg_integer(),
          col: non_neg_integer(),
          column: String.t() | nil,
          expected: term(),
          actual: term()
        }

  @type result :: {status(), map()}

  defdelegate normalize_token(raw, opts \\ []), to: Normalizer
  defdelegate split_tokens(input, opts \\ []), to: Normalizer

  @doc """
  Checks `user_input` against `answer_spec` (`%NetLab.Content.Answer{}` or map with `:kind`).
  Never raises on malformed user input.
  """
  @spec check(Answer.t() | map(), term()) :: result()
  def check(%Answer{} = spec, input), do: do_check(spec.kind, spec, input)

  def check(%{} = raw_spec, input) do
    spec = %Answer{
      kind: Map.fetch!(raw_spec, :kind),
      value: Map.get(raw_spec, :value),
      tolerance: Map.get(raw_spec, :tolerance),
      options: Map.get(raw_spec, :options),
      options_html: Map.get(raw_spec, :options_html),
      accept_reversed: Map.get(raw_spec, :accept_reversed),
      undirected_pairs: Map.get(raw_spec, :undirected_pairs),
      columns: Map.get(raw_spec, :columns),
      column_types: Map.get(raw_spec, :column_types),
      rubric: Map.get(raw_spec, :rubric),
      rubric_html: Map.get(raw_spec, :rubric_html)
    }

    do_check(spec.kind, spec, input)
  end

  # ---------- 1. Number ----------

  defp do_check(:number, %Answer{value: expected_raw, tolerance: tol}, input) do
    tol_val = if is_number(tol) and tol > 0, do: tol * 1.0, else: 0.0
    {:ok, expected} = Normalizer.parse_number_or_special(expected_raw)

    case Normalizer.parse_number_or_special(input) do
      {:ok, :empty} ->
        {:wrong, %{kind: :number, score: 0.0, reason: :empty, expected: expected_raw}}

      {:ok, actual} ->
        if Normalizer.numbers_match?(expected, actual, tol_val) do
          {:ok, %{kind: :number, score: 1.0, actual: actual, expected: expected_raw}}
        else
          {:wrong, %{kind: :number, score: 0.0, actual: actual, expected: expected_raw}}
        end

      :error ->
        {:wrong, %{kind: :number, score: 0.0, reason: :invalid_number, expected: expected_raw}}
    end
  end

  # ---------- 2. Choice ----------

  defp do_check(:choice, %Answer{value: expected}, input) when is_integer(expected) do
    case Normalizer.parse_index(input) do
      {:ok, ^expected} ->
        {:ok, %{kind: :choice, score: 1.0, actual: expected, expected: expected}}

      {:ok, actual} ->
        {:wrong, %{kind: :choice, score: 0.0, actual: actual, expected: expected}}

      :error ->
        {:wrong, %{kind: :choice, score: 0.0, reason: :empty, expected: expected}}
    end
  end

  # ---------- 3. Multi-choice ----------

  defp do_check(:multi_choice, %Answer{value: expected_list}, input)
       when is_list(expected_list) do
    expected_set = MapSet.new(expected_list)
    actual_set = Normalizer.parse_index_set(input)

    cond do
      MapSet.size(actual_set) == 0 and MapSet.size(expected_set) > 0 ->
        {:wrong,
         %{
           kind: :multi_choice,
           score: 0.0,
           reason: :empty,
           missing: Enum.sort(expected_set),
           extra: []
         }}

      MapSet.equal?(actual_set, expected_set) ->
        {:ok,
         %{
           kind: :multi_choice,
           score: 1.0,
           actual: Enum.sort(actual_set),
           missing: [],
           extra: []
         }}

      true ->
        tp = MapSet.intersection(actual_set, expected_set) |> MapSet.size()
        fp = MapSet.difference(actual_set, expected_set) |> MapSet.size()
        missing = MapSet.difference(expected_set, actual_set) |> Enum.sort()
        extra = MapSet.difference(actual_set, expected_set) |> Enum.sort()
        denom = max(MapSet.size(expected_set), 1)
        raw_score = max(0.0, (tp - fp) / denom)
        status = if tp > 0 and raw_score > 0.0, do: :partial, else: :wrong

        {status,
         %{
           kind: :multi_choice,
           score: Float.round(raw_score, 4),
           actual: Enum.sort(actual_set),
           missing: missing,
           extra: extra
         }}
    end
  end

  # ---------- 4. Sequence ----------

  defp do_check(:sequence, %Answer{value: expected_raw, accept_reversed: rev?} = spec, input)
       when is_list(expected_raw) do
    undirected? = spec.undirected_pairs == true
    allow_hyphen_split? = not Enum.any?(expected_raw, &Normalizer.token_has_hyphen?/1)
    expected = Enum.map(expected_raw, &Normalizer.normalize_token(&1, undirected: undirected?))

    actual =
      input
      |> Normalizer.split_tokens(strip_outer_braces: false, split_hyphens: allow_hyphen_split?)
      |> Enum.map(&Normalizer.normalize_token(&1, undirected: undirected?))

    cond do
      actual == [] and expected != [] ->
        {:wrong, %{kind: :sequence, score: 0.0, reason: :empty, actual: [], expected: expected}}

      actual == expected ->
        {:ok, %{kind: :sequence, score: 1.0, actual: actual, reversed?: false}}

      rev? == true and actual == Enum.reverse(expected) ->
        {:ok, %{kind: :sequence, score: 1.0, actual: actual, reversed?: true}}

      true ->
        first_wrong_idx = first_mismatch_index(expected, actual)

        {:wrong,
         %{
           kind: :sequence,
           score: 0.0,
           actual: actual,
           expected: expected,
           first_wrong_index: first_wrong_idx
         }}
    end
  end

  # ---------- 5. Set ----------

  defp do_check(:set, %Answer{value: expected_raw, undirected_pairs: undirected?}, input)
       when is_list(expected_raw) do
    undir = undirected? == true
    accept_square_pairs? = Enum.any?(expected_raw, &Normalizer.looks_like_paren_pair?/1)
    cluster_sets? = Enum.any?(expected_raw, &Normalizer.braced_set_token?/1)

    norm_opts = [
      undirected: undir,
      square_to_paren_pair: accept_square_pairs?,
      cluster_sets: cluster_sets?
    ]

    expected_set =
      expected_raw
      |> Enum.map(&Normalizer.normalize_token(&1, norm_opts))
      |> MapSet.new()

    actual_tokens =
      case Normalizer.parse_set_tokens(input, norm_opts) do
        {:empty_input, []} -> :empty_input
        {:explicit_empty, []} -> []
        {:tokens, list} -> list
      end

    case actual_tokens do
      :empty_input when expected_raw != [] ->
        {:wrong,
         %{
           kind: :set,
           score: 0.0,
           reason: :empty,
           missing: Enum.sort(expected_set),
           extra: []
         }}

      :empty_input ->
        {:wrong, %{kind: :set, score: 0.0, reason: :empty, missing: [], extra: []}}

      list ->
        actual_set = MapSet.new(list)

        if MapSet.equal?(actual_set, expected_set) do
          {:ok, %{kind: :set, score: 1.0, actual: Enum.sort(actual_set), missing: [], extra: []}}
        else
          tp = MapSet.intersection(actual_set, expected_set) |> MapSet.size()
          fp = MapSet.difference(actual_set, expected_set) |> MapSet.size()
          missing = MapSet.difference(expected_set, actual_set) |> Enum.sort()
          extra = MapSet.difference(actual_set, expected_set) |> Enum.sort()
          denom = max(MapSet.size(expected_set), 1)
          raw_score = max(0.0, (tp - fp) / denom)
          status = if tp > 0 and raw_score > 0.0, do: :partial, else: :wrong

          {status,
           %{
             kind: :set,
             score: Float.round(raw_score, 4),
             actual: Enum.sort(actual_set),
             missing: missing,
             extra: extra
           }}
        end
    end
  end

  # ---------- 6. Table ----------

  defp do_check(
         :table,
         %Answer{value: expected_rows, columns: columns, column_types: col_types},
         input
       )
       when is_list(expected_rows) and is_list(columns) and is_list(col_types) do
    actual_rows = Normalizer.normalize_grid_input(input, length(columns))
    exp_row_count = length(expected_rows)
    act_row_count = length(actual_rows)
    col_count = length(columns)
    total_expected_cells = max(exp_row_count * col_count, 1)
    max_rows = max(exp_row_count, act_row_count)

    {wrong_cells_rev, correct_count} =
      Enum.reduce(0..(max_rows - 1)//1, {[], 0}, fn r_idx, {acc_wrong, acc_ok} ->
        exp_row = Enum.at(expected_rows, r_idx)
        act_row = Enum.at(actual_rows, r_idx)

        cond do
          is_list(exp_row) and is_list(act_row) ->
            Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
              col_name = Enum.at(columns, c_idx)
              col_type = Enum.at(col_types, c_idx)
              exp_cell = Enum.at(exp_row, c_idx)
              act_cell = Enum.at(act_row, c_idx)

              if table_cell_matches?(col_type, exp_cell, act_cell) do
                {w_acc, ok_acc + 1}
              else
                entry = %{
                  row: r_idx,
                  col: c_idx,
                  column: col_name,
                  expected: exp_cell,
                  actual: act_cell
                }

                {[entry | w_acc], ok_acc}
              end
            end)

          is_list(exp_row) and is_nil(act_row) ->
            Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
              entry = %{
                row: r_idx,
                col: c_idx,
                column: Enum.at(columns, c_idx),
                expected: Enum.at(exp_row, c_idx),
                actual: nil
              }

              {[entry | w_acc], ok_acc}
            end)

          is_nil(exp_row) and is_list(act_row) ->
            Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
              entry = %{
                row: r_idx,
                col: c_idx,
                column: Enum.at(columns, c_idx),
                expected: nil,
                actual: Enum.at(act_row, c_idx)
              }

              {[entry | w_acc], ok_acc}
            end)

          true ->
            {acc_wrong, acc_ok}
        end
      end)

    wrong_cells = Enum.reverse(wrong_cells_rev)
    first_wrong = List.first(wrong_cells)
    extra_rows = max(0, act_row_count - exp_row_count)
    penalty_denom = total_expected_cells + extra_rows * col_count
    score = Float.round(correct_count / max(penalty_denom, 1), 4)

    status =
      cond do
        wrong_cells == [] and act_row_count == exp_row_count -> :ok
        correct_count > 0 -> :partial
        true -> :wrong
      end

    {status,
     %{
       kind: :table,
       score: if(status == :ok, do: 1.0, else: score),
       first_wrong: first_wrong,
       wrong_cells: wrong_cells,
       expected_rows: exp_row_count,
       actual_rows: act_row_count,
       row_count_match?: act_row_count == exp_row_count
     }}
  end

  # ---------- 7. Matrix ----------

  defp do_check(:matrix, %Answer{value: expected_rows}, input) when is_list(expected_rows) do
    exp_row_count = length(expected_rows)
    col_count = expected_rows |> List.first([]) |> length()
    actual_rows = Normalizer.normalize_grid_input(input, col_count)
    act_row_count = length(actual_rows)
    max_rows = max(exp_row_count, act_row_count)

    {wrong_cells_rev, correct_count} =
      if max_rows == 0 or col_count == 0 do
        {[], 0}
      else
        Enum.reduce(0..(max_rows - 1)//1, {[], 0}, fn r_idx, {acc_wrong, acc_ok} ->
          exp_row = Enum.at(expected_rows, r_idx)
          act_row = Enum.at(actual_rows, r_idx)

          cond do
            is_list(exp_row) and is_list(act_row) ->
              Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
                exp_cell = Enum.at(exp_row, c_idx)
                act_cell = Enum.at(act_row, c_idx)

                if matrix_cell_matches?(exp_cell, act_cell) do
                  {w_acc, ok_acc + 1}
                else
                  entry = %{
                    row: r_idx,
                    col: c_idx,
                    column: nil,
                    expected: exp_cell,
                    actual: act_cell
                  }

                  {[entry | w_acc], ok_acc}
                end
              end)

            is_list(exp_row) and is_nil(act_row) ->
              Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
                entry = %{
                  row: r_idx,
                  col: c_idx,
                  column: nil,
                  expected: Enum.at(exp_row, c_idx),
                  actual: nil
                }

                {[entry | w_acc], ok_acc}
              end)

            is_nil(exp_row) and is_list(act_row) ->
              Enum.reduce(0..(col_count - 1)//1, {acc_wrong, acc_ok}, fn c_idx, {w_acc, ok_acc} ->
                entry = %{
                  row: r_idx,
                  col: c_idx,
                  column: nil,
                  expected: nil,
                  actual: Enum.at(act_row, c_idx)
                }

                {[entry | w_acc], ok_acc}
              end)

            true ->
              {acc_wrong, acc_ok}
          end
        end)
      end

    wrong_cells = Enum.reverse(wrong_cells_rev)
    first_wrong = List.first(wrong_cells)
    total_cells = max(exp_row_count * col_count, 1)
    score = Float.round(correct_count / total_cells, 4)

    status =
      cond do
        wrong_cells == [] and act_row_count == exp_row_count -> :ok
        correct_count > 0 -> :partial
        true -> :wrong
      end

    {status,
     %{
       kind: :matrix,
       score: if(status == :ok, do: 1.0, else: score),
       first_wrong: first_wrong,
       wrong_cells: wrong_cells,
       expected_rows: exp_row_count,
       expected_cols: col_count,
       actual_rows: act_row_count
     }}
  end

  # ---------- 8. Self-check ----------

  defp do_check(:self_check, %Answer{rubric: rubric, rubric_html: rubric_html}, input) do
    items = rubric || []
    total = length(items)

    case Normalizer.extract_rubric_checked(input, total) do
      :ungraded ->
        {:self_check,
         %{
           kind: :self_check,
           rubric: items,
           rubric_html: rubric_html,
           checked: [],
           total: total,
           score: nil
         }}

      {:graded, checked_indices} ->
        count = length(checked_indices)
        score = if total > 0, do: Float.round(count / total, 4), else: 1.0

        status =
          cond do
            count == total -> :ok
            count > 0 -> :partial
            true -> :wrong
          end

        {status,
         %{
           kind: :self_check,
           rubric: items,
           rubric_html: rubric_html,
           checked: checked_indices,
           total: total,
           score: score
         }}
    end
  end

  # ---------- Cell Matchers ----------

  defp table_cell_matches?(:number, expected, actual) do
    with {:ok, exp_val} when exp_val != :empty <- Normalizer.parse_number_or_special(expected),
         {:ok, act_val} when act_val != :empty <- Normalizer.parse_number_or_special(actual) do
      Normalizer.numbers_match?(exp_val, act_val, 0.0)
    else
      _ -> false
    end
  end

  defp table_cell_matches?(:set, expected, actual) do
    {:ok, exp_set} = Normalizer.parse_cell_set(expected, allow_implicit_empty: true)

    case Normalizer.parse_cell_set(actual, allow_implicit_empty: false) do
      {:ok, act_set} -> MapSet.equal?(exp_set, act_set)
      :error -> false
    end
  end

  defp table_cell_matches?(:token, expected, actual) do
    if Normalizer.blank_cell?(actual) do
      false
    else
      exp_str = to_string(expected)
      accept_sq? = Normalizer.looks_like_paren_pair?(exp_str)
      opts = [undirected: false, square_to_paren_pair: accept_sq?]
      Normalizer.normalize_token(exp_str, opts) == Normalizer.normalize_token(actual, opts)
    end
  end

  defp matrix_cell_matches?(nil, actual) do
    case Normalizer.parse_number_or_special(actual) do
      {:ok, val} when val in [:empty, :dash] -> true
      _ -> false
    end
  end

  defp matrix_cell_matches?(expected, actual) do
    with {:ok, exp_val} when exp_val != :empty <- Normalizer.parse_number_or_special(expected),
         {:ok, act_val} when act_val != :empty <- Normalizer.parse_number_or_special(actual) do
      Normalizer.numbers_match?(exp_val, act_val, 0.0)
    else
      _ ->
        if not Normalizer.blank_cell?(actual) and is_binary(expected) do
          Normalizer.normalize_token(expected, []) == Normalizer.normalize_token(actual, [])
        else
          false
        end
    end
  end

  defp first_mismatch_index(expected, actual) do
    max_len = max(length(expected), length(actual))

    if max_len == 0 do
      0
    else
      Enum.find(0..(max_len - 1)//1, 0, fn idx ->
        Enum.at(expected, idx) != Enum.at(actual, idx)
      end)
    end
  end
end
