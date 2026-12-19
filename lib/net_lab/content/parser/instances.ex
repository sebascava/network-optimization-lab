defmodule NetLab.Content.Parser.Instances do
  @moduledoc """
  Parses and validates `instance` (`graph`, `matrix`, `table`) blocks for
  worked examples and exercises.
  """

  import NetLab.Content.Parser.Primitives

  alias NetLab.Content.{Graph, Instance}

  # ---------- Instances & Graphs ----------

  def parse_optional_instance!(nil, _file, _field, _ready?), do: nil

  def parse_optional_instance!(inst, file, field, ready?) when is_map(inst) do
    check_allowed_keys!(inst, ["kind", "graph", "rows", "cols", "cells", "caption"], file, field)

    kind =
      case Map.get(inst, "kind") do
        "graph" -> :graph
        "matrix" -> :matrix
        "table" -> :table
        other -> fail!(file, "#{field}.kind", "invalid instance kind #{inspect(other)}")
      end

    caption =
      parse_optional_localized!(Map.get(inst, "caption"), file, "#{field}.caption", ready?)

    case kind do
      :graph ->
        graph = parse_graph!(Map.get(inst, "graph"), file, "#{field}.graph", ready?)
        %Instance{kind: :graph, graph: graph, caption: caption}

      matrix_or_table ->
        rows =
          inst
          |> require_list!("rows", file, "#{field}.rows")
          |> parse_string_list!(file, "#{field}.rows")

        cols =
          inst
          |> require_list!("cols", file, "#{field}.cols")
          |> parse_string_list!(file, "#{field}.cols")

        cells = require_list!(inst, "cells", file, "#{field}.cells")

        if length(cells) != length(rows) or
             Enum.any?(cells, &(not is_list(&1) or length(&1) != length(cols))) do
          fail!(file, "#{field}.cells", "matrix cells dimensions must match rows x cols")
        end

        %Instance{kind: matrix_or_table, rows: rows, cols: cols, cells: cells, caption: caption}
    end
  end

  def parse_optional_instance!(_other, file, field, _ready?),
    do: fail!(file, field, "expected an instance mapping")

  def parse_graph!(graph, file, field, ready?) when is_map(graph) do
    check_allowed_keys!(graph, ["directed", "vertices", "edges"], file, field)

    directed =
      case Map.get(graph, "directed") do
        b when is_boolean(b) -> b
        _ -> fail!(file, "#{field}.directed", "expected a boolean")
      end

    raw_vertices = require_non_empty_list!(graph, "vertices", file, "#{field}.vertices")

    vertices =
      raw_vertices
      |> Enum.with_index()
      |> Enum.map(fn {v, v_idx} ->
        v_field = "#{field}.vertices[#{v_idx}]"
        expect_map!(v, file, v_field)
        check_allowed_keys!(v, ["id", "label", "x", "y"], file, v_field)

        %{
          id: require_non_empty_string!(v, "id", file, "#{v_field}.id"),
          label: parse_optional_localized!(Map.get(v, "label"), file, "#{v_field}.label", ready?),
          x: parse_optional_number!(Map.get(v, "x"), file, "#{v_field}.x"),
          y: parse_optional_number!(Map.get(v, "y"), file, "#{v_field}.y")
        }
      end)

    ensure_unique!(vertices, & &1.id, file, "#{field}.vertices.id", "duplicate vertex id")
    vertex_ids = MapSet.new(vertices, & &1.id)

    raw_edges = require_list!(graph, "edges", file, "#{field}.edges")

    edges =
      raw_edges
      |> Enum.with_index()
      |> Enum.map(fn {e, e_idx} ->
        e_field = "#{field}.edges[#{e_idx}]"
        expect_map!(e, file, e_field)
        check_allowed_keys!(e, ["u", "v", "w", "l", "c", "x"], file, e_field)

        u = require_non_empty_string!(e, "u", file, "#{e_field}.u")
        v = require_non_empty_string!(e, "v", file, "#{e_field}.v")

        if not MapSet.member?(vertex_ids, u) do
          fail!(file, "#{e_field}.u", "edge endpoint '#{u}' is not a declared vertex")
        end

        if not MapSet.member?(vertex_ids, v) do
          fail!(file, "#{e_field}.v", "edge endpoint '#{v}' is not a declared vertex")
        end

        %{
          u: u,
          v: v,
          w: parse_optional_number!(Map.get(e, "w"), file, "#{e_field}.w"),
          l: parse_optional_number!(Map.get(e, "l"), file, "#{e_field}.l"),
          c: parse_optional_number!(Map.get(e, "c"), file, "#{e_field}.c"),
          x: parse_optional_number!(Map.get(e, "x"), file, "#{e_field}.x")
        }
      end)

    %Graph{directed: directed, vertices: vertices, edges: edges}
  end

  def parse_graph!(_other, file, field, _ready?),
    do: fail!(file, field, "expected a graph mapping")
end
