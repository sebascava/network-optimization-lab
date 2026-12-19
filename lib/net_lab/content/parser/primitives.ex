defmodule NetLab.Content.Parser.Primitives do
  @moduledoc """
  Shared primitive YAML/field validators, localised string checks, and error helpers
  for `NetLab.Content.Parser` submodules.
  """

  alias NetLab.Content.{Error, Markdown}

  @slug_rx ~r/^[a-z0-9]+(-[a-z0-9]+)*$/
  @id_rx ~r/^[a-z0-9]+([-_][a-z0-9]+)*$/
  @part_id_rx ~r/^[a-z]$/

  def slug_rx, do: @slug_rx
  def id_rx, do: @id_rx
  def part_id_rx, do: @part_id_rx

  # ---------- Primitive Validators ----------

  def read_yaml!(abs_path, rel_file) do
    case YamlElixir.read_from_file(abs_path) do
      {:ok, data} ->
        data

      {:error, exc} ->
        fail!(rel_file, "<yaml>", Exception.message(exc))
    end
  end

  def rel_path(abs_path, repo_root) do
    abs_path
    |> Path.relative_to(repo_root)
    |> String.replace("\\", "/")
  end

  def expect_map!(val, _file, _field) when is_map(val), do: :ok
  def expect_map!(_val, file, field), do: fail!(file, field, "expected a mapping")

  def check_allowed_keys!(map, allowed, file, field) do
    unknown = Map.keys(map) -- allowed

    if unknown != [] do
      fail!(file, field, "unexpected keys #{inspect(unknown)}")
    end
  end

  def require_list!(map, key, file, field) do
    case Map.get(map, key) do
      list when is_list(list) -> list
      nil -> fail!(file, field, "missing required list '#{key}'")
      _ -> fail!(file, field, "expected a list")
    end
  end

  def require_non_empty_list!(map, key, file, field) do
    case require_list!(map, key, file, field) do
      [] -> fail!(file, field, "list must not be empty")
      list -> list
    end
  end

  def require_non_empty_string!(map, key, file, field) do
    case Map.get(map, key) do
      s when is_binary(s) and byte_size(s) > 0 ->
        if String.trim(s) == "" do
          fail!(file, field, "must not be blank")
        else
          s
        end

      nil ->
        fail!(file, field, "missing required field")

      _ ->
        fail!(file, field, "expected a non-empty string")
    end
  end

  def require_regex_string!(map, key, rx, file, field) do
    s = require_non_empty_string!(map, key, file, field)

    if Regex.match?(rx, s) do
      s
    else
      fail!(file, field, "invalid identifier '#{s}'")
    end
  end

  def require_pos_integer!(map, key, file, field) do
    case Map.get(map, key) do
      n when is_integer(n) and n >= 1 -> n
      nil -> fail!(file, field, "missing required integer")
      other -> fail!(file, field, "expected a positive integer, got #{inspect(other)}")
    end
  end

  def parse_int_range!(val, min_v, max_v, _file, _field)
      when is_integer(val) and val >= min_v and val <= max_v,
      do: val

  def parse_int_range!(nil, min_v, max_v, file, field),
    do: fail!(file, field, "missing required integer (#{min_v}..#{max_v})")

  def parse_int_range!(other, min_v, max_v, file, field),
    do: fail!(file, field, "expected an integer in #{min_v}..#{max_v}, got #{inspect(other)}")

  def parse_optional_number!(nil, _file, _field), do: nil
  def parse_optional_number!(n, _file, _field) when is_number(n), do: n

  def parse_optional_number!(other, file, field),
    do: fail!(file, field, "expected a number, got #{inspect(other)}")

  def parse_optional_bool!(nil, _file, _field), do: nil
  def parse_optional_bool!(b, _file, _field) when is_boolean(b), do: b

  def parse_optional_bool!(other, file, field),
    do: fail!(file, field, "expected a boolean, got #{inspect(other)}")

  def parse_status!("ready", _file, _field), do: :ready
  def parse_status!("coming_soon", _file, _field), do: :coming_soon

  def parse_status!(other, file, field),
    do: fail!(file, field, "expected 'ready' or 'coming_soon', got #{inspect(other)}")

  def parse_exercise_type!("formulation", _file, _field), do: :formulation
  def parse_exercise_type!("trace", _file, _field), do: :trace
  def parse_exercise_type!("compute", _file, _field), do: :compute
  def parse_exercise_type!("concept", _file, _field), do: :concept

  def parse_exercise_type!(other, file, field),
    do: fail!(file, field, "invalid exercise type #{inspect(other)}")

  def parse_level!(lvl, _file, _field) when lvl in [1, 2, 3], do: lvl

  def parse_level!(other, file, field),
    do: fail!(file, field, "expected level in 1..3, got #{inspect(other)}")

  def parse_answer_kind!("number", _file, _field), do: :number
  def parse_answer_kind!("choice", _file, _field), do: :choice
  def parse_answer_kind!("multi_choice", _file, _field), do: :multi_choice
  def parse_answer_kind!("sequence", _file, _field), do: :sequence
  def parse_answer_kind!("set", _file, _field), do: :set
  def parse_answer_kind!("table", _file, _field), do: :table
  def parse_answer_kind!("matrix", _file, _field), do: :matrix
  def parse_answer_kind!("self_check", _file, _field), do: :self_check

  def parse_answer_kind!(other, file, field),
    do: fail!(file, field, "invalid answer kind #{inspect(other)}")

  def parse_generator_part_kind!("number", _file, _field), do: :number
  def parse_generator_part_kind!("sequence", _file, _field), do: :sequence
  def parse_generator_part_kind!("set", _file, _field), do: :set
  def parse_generator_part_kind!("table", _file, _field), do: :table
  def parse_generator_part_kind!("matrix", _file, _field), do: :matrix

  def parse_generator_part_kind!(other, file, field),
    do: fail!(file, field, "invalid generator part kind #{inspect(other)}")

  def parse_column_types!(list, file, field) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.map(fn
      {"number", _} -> :number
      {"token", _} -> :token
      {"set", _} -> :set
      {other, idx} -> fail!(file, "#{field}[#{idx}]", "invalid column type #{inspect(other)}")
    end)
  end

  def parse_column_types!(_other, file, field),
    do: fail!(file, field, "expected a list of column types")

  def parse_optional_localized!(nil, _file, _field, _require_es?), do: nil

  def parse_optional_localized!(val, file, field, require_es?),
    do: parse_localized!(val, file, field, require_es?)

  def parse_localized!(map, file, field, require_es?) when is_map(map) do
    check_allowed_keys!(map, ["en", "es"], file, field)
    en = require_non_empty_string!(map, "en", file, "#{field}.en")

    if not Markdown.dollars_balanced?(en) do
      fail!(file, "#{field}.en", "unbalanced $ math delimiters")
    end

    es =
      case Map.get(map, "es") do
        nil ->
          if require_es? do
            fail!(file, "#{field}.es", "missing required Spanish translation")
          else
            nil
          end

        s when is_binary(s) ->
          if String.trim(s) == "" do
            fail!(file, "#{field}.es", "Spanish translation must not be blank")
          end

          if not Markdown.dollars_balanced?(s) do
            fail!(file, "#{field}.es", "unbalanced $ math delimiters")
          end

          s

        _ ->
          fail!(file, "#{field}.es", "expected a string")
      end

    %{en: en, es: es}
  end

  def parse_localized!(nil, file, field, _require_es?),
    do: fail!(file, field, "missing required localised text")

  def parse_localized!(_other, file, field, _require_es?),
    do: fail!(file, field, "expected localised mapping {en: ..., es: ...}")

  def parse_localized_list!(list, file, field, require_es?) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.map(fn {entry, idx} ->
      parse_localized!(entry, file, "#{field}[#{idx}]", require_es?)
    end)
  end

  def parse_localized_list!(_other, file, field, _require_es?),
    do: fail!(file, field, "expected a list of localised text mappings")

  def parse_string_list!(list, file, field) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.map(fn
      {s, _idx} when is_binary(s) and byte_size(s) > 0 -> s
      {_, idx} -> fail!(file, "#{field}[#{idx}]", "expected a non-empty string")
    end)
  end

  def parse_string_list!(_other, file, field),
    do: fail!(file, field, "expected a list of strings")

  def parse_slug_list!(list, file, field) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.map(fn
      {s, idx} when is_binary(s) ->
        if Regex.match?(@slug_rx, s) do
          s
        else
          fail!(file, "#{field}[#{idx}]", "invalid topic slug '#{s}'")
        end

      {_, idx} ->
        fail!(file, "#{field}[#{idx}]", "expected a slug string")
    end)
  end

  def parse_slug_list!(_other, file, field),
    do: fail!(file, field, "expected a list of slugs")

  def parse_items!(list, parser_fun) when is_list(list) do
    list
    |> Enum.with_index()
    |> Enum.map(fn {item, idx} -> parser_fun.(item, idx) end)
  end

  def parse_items!(_other, _parser_fun), do: raise(ArgumentError, "expected list")

  def ensure_unique!(items, key_fn, file, field, label) do
    Enum.reduce(items, MapSet.new(), fn item, seen ->
      k = key_fn.(item)

      if MapSet.member?(seen, k) do
        fail!(file, field, "#{label}: '#{k}'")
      else
        MapSet.put(seen, k)
      end
    end)
  end

  @spec fail!(String.t(), String.t(), String.t()) :: no_return()
  def fail!(file, field, reason) do
    raise Error, file: file, field: field, reason: reason
  end
end
