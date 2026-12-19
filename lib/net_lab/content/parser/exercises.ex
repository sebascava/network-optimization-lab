defmodule NetLab.Content.Parser.Exercises do
  @moduledoc """
  Parses and validates static `exercises` (parts, answers, solutions, why, verify)
  and `generators` specifications inside `topic.yml`.
  """

  import NetLab.Content.Parser.Instances
  import NetLab.Content.Parser.Primitives

  alias NetLab.Content.{Answer, Exercise, GeneratorSpec, Markdown, Part}

  def parse_exercise!(item, file, idx, ready?) do
    field = "exercises[#{idx}]"
    expect_map!(item, file, field)

    allowed = [
      "id",
      "type",
      "level",
      "minutes",
      "title",
      "statement",
      "instance",
      "rules",
      "parts",
      "why",
      "verify"
    ]

    check_allowed_keys!(item, allowed, file, field)

    id = require_regex_string!(item, "id", id_rx(), file, "#{field}.id")
    type = parse_exercise_type!(Map.get(item, "type"), file, "#{field}.type")
    level = parse_level!(Map.get(item, "level"), file, "#{field}.level")
    minutes = parse_int_range!(Map.get(item, "minutes"), 1, 20, file, "#{field}.minutes")
    title = parse_localized!(Map.get(item, "title"), file, "#{field}.title", ready?)
    statement = parse_localized!(Map.get(item, "statement"), file, "#{field}.statement", ready?)

    instance =
      parse_optional_instance!(Map.get(item, "instance"), file, "#{field}.instance", ready?)

    rules = parse_optional_localized!(Map.get(item, "rules"), file, "#{field}.rules", ready?)

    raw_parts = require_non_empty_list!(item, "parts", file, "#{field}.parts")
    parts = parse_items!(raw_parts, &parse_part!(&1, file, "#{field}.parts[#{&2}]", ready?))

    ensure_unique!(
      parts,
      & &1.id,
      file,
      "#{field}.parts.id",
      "duplicate part id in exercise '#{id}'"
    )

    why = parse_why!(Map.get(item, "why"), file, "#{field}.why", ready?)
    verify = parse_optional_verify!(Map.get(item, "verify"), file, "#{field}.verify")

    %Exercise{
      id: id,
      type: type,
      level: level,
      minutes: minutes,
      title: title,
      statement: statement,
      statement_html: Markdown.localized_to_html(statement),
      instance: instance,
      rules: rules,
      rules_html: Markdown.localized_to_html(rules),
      parts: parts,
      why: why,
      why_html: %{
        prompt: Markdown.localized_to_html(why.prompt),
        answer: Markdown.localized_to_html(why.answer)
      },
      verify: verify
    }
  end

  defp parse_part!(item, file, field, ready?) do
    expect_map!(item, file, field)
    check_allowed_keys!(item, ["id", "prompt", "answer", "hints", "solution"], file, field)

    id = require_regex_string!(item, "id", part_id_rx(), file, "#{field}.id")
    prompt = parse_localized!(Map.get(item, "prompt"), file, "#{field}.prompt", ready?)
    answer = parse_answer!(Map.get(item, "answer"), file, "#{field}.answer", ready?)

    raw_hints = Map.get(item, "hints") || []

    if is_list(raw_hints) and length(raw_hints) > 3 do
      fail!(file, "#{field}.hints", "at most 3 hints are allowed per part")
    end

    hints = parse_localized_list!(raw_hints, file, "#{field}.hints", ready?)
    solution = parse_solution!(Map.get(item, "solution"), file, "#{field}.solution", ready?)

    %Part{
      id: id,
      prompt: prompt,
      prompt_html: Markdown.localized_to_html(prompt),
      answer: answer,
      hints: hints,
      hints_html: Enum.map(hints, &Markdown.localized_to_html/1),
      solution: solution,
      solution_html: %{
        key: Markdown.localized_to_html(solution.key),
        full: Markdown.localized_to_html(solution.full)
      }
    }
  end

  defp parse_solution!(sol, file, field, ready?) when is_map(sol) do
    check_allowed_keys!(sol, ["key", "full"], file, field)
    key = parse_localized!(Map.get(sol, "key"), file, "#{field}.key", ready?)
    full = parse_localized!(Map.get(sol, "full"), file, "#{field}.full", ready?)
    %{key: key, full: full}
  end

  defp parse_solution!(_other, file, field, _ready?),
    do: fail!(file, field, "expected solution mapping with 'key' and 'full'")

  defp parse_why!(why, file, field, ready?) when is_map(why) do
    check_allowed_keys!(why, ["prompt", "answer"], file, field)
    prompt = parse_localized!(Map.get(why, "prompt"), file, "#{field}.prompt", ready?)
    answer = parse_localized!(Map.get(why, "answer"), file, "#{field}.answer", ready?)
    %{prompt: prompt, answer: answer}
  end

  defp parse_why!(_other, file, field, _ready?),
    do: fail!(file, field, "expected why mapping with 'prompt' and 'answer'")

  defp parse_optional_verify!(nil, _file, _field), do: nil

  defp parse_optional_verify!(verify, file, field) when is_map(verify) do
    check_allowed_keys!(verify, ["solver", "args", "parts"], file, field)
    solver = require_non_empty_string!(verify, "solver", file, "#{field}.solver")

    args =
      case Map.get(verify, "args") || %{} do
        m when is_map(m) -> m
        _ -> fail!(file, "#{field}.args", "expected a mapping")
      end

    parts = parse_string_list!(Map.get(verify, "parts") || [], file, "#{field}.parts")
    %{solver: solver, args: args, parts: parts}
  end

  defp parse_optional_verify!(_other, file, field),
    do: fail!(file, field, "expected a mapping for verify")

  defp parse_answer!(ans, file, field, ready?) when is_map(ans) do
    allowed = [
      "kind",
      "value",
      "tolerance",
      "options",
      "accept_reversed",
      "undirected_pairs",
      "columns",
      "column_types",
      "rubric"
    ]

    check_allowed_keys!(ans, allowed, file, field)
    kind = parse_answer_kind!(Map.get(ans, "kind"), file, "#{field}.kind")

    value =
      if kind == :self_check do
        Map.get(ans, "value")
      else
        if not Map.has_key?(ans, "value") do
          fail!(file, "#{field}.value", "missing required answer value for kind '#{kind}'")
        end

        Map.get(ans, "value")
      end

    options =
      if kind in [:choice, :multi_choice] do
        raw_opts = require_non_empty_list!(ans, "options", file, "#{field}.options")
        parsed_opts = parse_localized_list!(raw_opts, file, "#{field}.options", ready?)
        validate_choice_value!(kind, value, length(parsed_opts), file, "#{field}.value")
        parsed_opts
      else
        nil
      end

    {columns, column_types} =
      if kind == :table do
        cols =
          ans
          |> require_non_empty_list!("columns", file, "#{field}.columns")
          |> parse_string_list!(file, "#{field}.columns")

        types =
          ans
          |> require_non_empty_list!("column_types", file, "#{field}.column_types")
          |> parse_column_types!(file, "#{field}.column_types")

        if length(cols) != length(types) do
          fail!(file, "#{field}.column_types", "columns and column_types must have equal length")
        end

        validate_table_rows!(value, cols, types, file, "#{field}.value")
        {cols, types}
      else
        {nil, nil}
      end

    rubric =
      if kind == :self_check do
        raw_rubric = require_non_empty_list!(ans, "rubric", file, "#{field}.rubric")
        parse_localized_list!(raw_rubric, file, "#{field}.rubric", ready?)
      else
        nil
      end

    tolerance =
      case Map.get(ans, "tolerance") do
        nil -> nil
        n when is_number(n) and n >= 0 -> n
        _ -> fail!(file, "#{field}.tolerance", "expected a non-negative number")
      end

    %Answer{
      kind: kind,
      value: value,
      tolerance: tolerance,
      options: options,
      options_html: if(options, do: Enum.map(options, &Markdown.localized_to_html/1), else: nil),
      accept_reversed:
        parse_optional_bool!(Map.get(ans, "accept_reversed"), file, "#{field}.accept_reversed"),
      undirected_pairs:
        parse_optional_bool!(Map.get(ans, "undirected_pairs"), file, "#{field}.undirected_pairs"),
      columns: columns,
      column_types: column_types,
      rubric: rubric,
      rubric_html: if(rubric, do: Enum.map(rubric, &Markdown.localized_to_html/1), else: nil)
    }
  end

  defp parse_answer!(_other, file, field, _ready?),
    do: fail!(file, field, "expected an answer mapping")

  defp validate_choice_value!(:choice, val, n, file, field) do
    if not (is_integer(val) and val >= 0 and val < n) do
      fail!(file, field, "choice value must be an integer index in 0..#{n - 1}")
    end
  end

  defp validate_choice_value!(:multi_choice, vals, n, file, field) when is_list(vals) do
    if Enum.any?(vals, fn v -> not (is_integer(v) and v >= 0 and v < n) end) do
      fail!(file, field, "multi_choice values must be integer indices in 0..#{n - 1}")
    end
  end

  defp validate_choice_value!(:multi_choice, _vals, _n, file, field),
    do: fail!(file, field, "multi_choice value must be a list of option indices")

  defp validate_table_rows!(rows, cols, types, file, field) when is_list(rows) do
    expected_len = length(cols)

    rows
    |> Enum.with_index()
    |> Enum.each(fn
      {row, r_idx} when is_list(row) ->
        if length(row) != expected_len do
          fail!(
            file,
            "#{field}[#{r_idx}]",
            "row has #{length(row)} cells, expected #{expected_len}"
          )
        end

        row
        |> Enum.zip(Enum.zip(cols, types))
        |> Enum.each(fn {cell, {col_name, col_type}} ->
          validate_table_cell!(cell, col_type, col_name, r_idx, file, field)
        end)

      {_, r_idx} ->
        fail!(file, "#{field}[#{r_idx}]", "expected a list of cells")
    end)
  end

  defp validate_table_rows!(_other, _cols, _types, file, field),
    do: fail!(file, field, "expected table value to be a list of rows")

  defp validate_table_cell!(cell, :number, col_name, r_idx, file, field) do
    if not (is_number(cell) or cell in ["inf", "-"]) do
      fail!(
        file,
        "#{field}[#{r_idx}].#{col_name}",
        "expected a number, 'inf', or '-', got #{inspect(cell)}"
      )
    end
  end

  defp validate_table_cell!(cell, :set, col_name, r_idx, file, field) do
    if not (is_binary(cell) and String.starts_with?(cell, "{") and String.ends_with?(cell, "}")) do
      fail!(
        file,
        "#{field}[#{r_idx}].#{col_name}",
        "set cells must be written like '{1,2}' or '{}', got #{inspect(cell)}"
      )
    end
  end

  defp validate_table_cell!(cell, :token, col_name, r_idx, file, field) do
    if not (is_binary(cell) or is_number(cell)) do
      fail!(
        file,
        "#{field}[#{r_idx}].#{col_name}",
        "expected a token string or number, got #{inspect(cell)}"
      )
    end
  end

  def parse_generator!(item, file, idx, ready?) do
    field = "generators[#{idx}]"
    expect_map!(item, file, field)

    allowed = [
      "id",
      "generator",
      "type",
      "level",
      "minutes",
      "title",
      "params",
      "statement",
      "rules",
      "parts",
      "why"
    ]

    check_allowed_keys!(item, allowed, file, field)

    id = require_regex_string!(item, "id", id_rx(), file, "#{field}.id")
    generator = require_non_empty_string!(item, "generator", file, "#{field}.generator")
    type = parse_exercise_type!(Map.get(item, "type"), file, "#{field}.type")
    level = parse_level!(Map.get(item, "level"), file, "#{field}.level")
    minutes = parse_int_range!(Map.get(item, "minutes"), 1, 20, file, "#{field}.minutes")
    title = parse_localized!(Map.get(item, "title"), file, "#{field}.title", ready?)

    params =
      case Map.get(item, "params") || %{} do
        m when is_map(m) -> m
        _ -> fail!(file, "#{field}.params", "expected a mapping")
      end

    statement = parse_localized!(Map.get(item, "statement"), file, "#{field}.statement", ready?)
    rules = parse_optional_localized!(Map.get(item, "rules"), file, "#{field}.rules", ready?)

    raw_parts = require_non_empty_list!(item, "parts", file, "#{field}.parts")

    parts =
      raw_parts
      |> Enum.with_index()
      |> Enum.map(fn {p, p_idx} ->
        p_field = "#{field}.parts[#{p_idx}]"
        expect_map!(p, file, p_field)

        check_allowed_keys!(
          p,
          [
            "id",
            "prompt",
            "answer_from",
            "kind",
            "columns",
            "column_types",
            "accept_reversed",
            "undirected_pairs"
          ],
          file,
          p_field
        )

        kind = parse_generator_part_kind!(Map.get(p, "kind"), file, "#{p_field}.kind")

        columns =
          if Map.has_key?(p, "columns") do
            parse_string_list!(Map.get(p, "columns"), file, "#{p_field}.columns")
          else
            nil
          end

        column_types =
          if Map.has_key?(p, "column_types") do
            parse_column_types!(Map.get(p, "column_types"), file, "#{p_field}.column_types")
          else
            nil
          end

        if columns && column_types && length(columns) != length(column_types) do
          fail!(
            file,
            "#{p_field}.column_types",
            "columns and column_types must have equal length"
          )
        end

        %{
          id: require_regex_string!(p, "id", part_id_rx(), file, "#{p_field}.id"),
          prompt: parse_localized!(Map.get(p, "prompt"), file, "#{p_field}.prompt", ready?),
          answer_from:
            require_non_empty_string!(p, "answer_from", file, "#{p_field}.answer_from"),
          kind: kind,
          columns: columns,
          column_types: column_types,
          accept_reversed:
            parse_optional_bool!(
              Map.get(p, "accept_reversed"),
              file,
              "#{p_field}.accept_reversed"
            ),
          undirected_pairs:
            parse_optional_bool!(
              Map.get(p, "undirected_pairs"),
              file,
              "#{p_field}.undirected_pairs"
            )
        }
      end)

    ensure_unique!(
      parts,
      & &1.id,
      file,
      "#{field}.parts.id",
      "duplicate part id in generator '#{id}'"
    )

    why =
      if Map.has_key?(item, "why") and Map.get(item, "why") != nil do
        parse_why!(Map.get(item, "why"), file, "#{field}.why", ready?)
      else
        nil
      end

    %GeneratorSpec{
      id: id,
      generator: generator,
      type: type,
      level: level,
      minutes: minutes,
      title: title,
      params: params,
      statement: statement,
      rules: rules,
      rules_html: Markdown.localized_to_html(rules),
      parts: parts,
      why: why,
      why_html:
        if(why,
          do: %{
            prompt: Markdown.localized_to_html(why.prompt),
            answer: Markdown.localized_to_html(why.answer)
          },
          else: nil
        )
    }
  end
end
