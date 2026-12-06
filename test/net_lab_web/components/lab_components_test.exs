defmodule NetLabWeb.LabComponentsTest do
  use NetLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias NetLab.Content.Graph
  alias NetLabWeb.LabComponents

  describe "formula, md, and missing Spanish EN fallback badge" do
    test "formula renders inline and display LaTeX with Math hook" do
      inline = render_component(&LabComponents.formula/1, id: "f-in", latex: "d(i) + d_{ik}")
      assert inline =~ ~s(id="f-in")
      assert inline =~ ~s(phx-hook="Math")
      assert inline =~ "$d(i) + d_{ik}$"

      display =
        render_component(&LabComponents.formula/1,
          id: "f-disp",
          latex: "\\sum_{i=1}^n x_i",
          display: true,
          block: true
        )

      assert display =~ ~s(id="f-disp")
      assert display =~ "nol-formula-block"
      assert display =~ "$$\\sum_{i=1}^n x_i$$"
    end

    test "localized and md show English with EN badge when Spanish field is missing" do
      missing_es = %{en: "Shortest path tree", es: nil}

      html_es = render_component(&LabComponents.localized/1, field: missing_es, locale: "es")
      assert html_es =~ "Shortest path tree"
      assert html_es =~ ">\n  EN\n</span>" or html_es =~ "EN"

      html_en = render_component(&LabComponents.localized/1, field: missing_es, locale: "en")
      assert html_en =~ "Shortest path tree"
      refute html_en =~ "EN</span>"

      md_missing = %{en: "<p>Weight $d_{ij}$.</p>", es: nil}

      md_es =
        render_component(&LabComponents.md/1,
          id: "md-fallback",
          content: md_missing,
          locale: "es"
        )

      assert md_es =~ "<p>Weight $d_{ij}$.</p>"
      assert md_es =~ "EN"
    end
  end

  describe "matrix and data_table components" do
    test "renders 'inf' as infinity symbol ∞ and nil as em-dash" do
      html =
        render_component(&LabComponents.matrix/1,
          id: "mat-1",
          rows: ["1", "2"],
          cols: ["3", "4"],
          cells: [[12, "inf"], [nil, 5]],
          caption: %{en: "Unit costs $c_{ki}$", es: "Costos unitarios $c_{ki}$"},
          locale: "en"
        )

      assert html =~ "nol-matrix"
      assert html =~ "Unit costs $c_{ki}$"
      assert html =~ "∞"
      assert html =~ "nol-cell-inf"
      assert html =~ "—"
      refute html =~ ">inf<"
    end

    test "data_table highlights active and error rows/cells and formats inf" do
      html =
        render_component(&LabComponents.data_table/1,
          id: "tbl-1",
          columns: ["i", "d(2)", "R"],
          rows: [["1", "inf", "{2}"], ["2", 4, "{}"]],
          active_row: 0,
          error_row: 1,
          error_col: 1
        )

      assert html =~ "nol-trace-row-active"
      assert html =~ "nol-trace-row-error"
      assert html =~ "nol-trace-cell-error"
      assert html =~ "∞"
    end
  end

  describe "graph_svg component" do
    test "renders directed arcs with arrowheads, highlights, and accessible text alternative" do
      graph = %Graph{
        directed: true,
        vertices: [
          %{id: "1", label: nil, x: 0, y: 1},
          %{id: "2", label: nil, x: 2, y: 2},
          %{id: "3", label: nil, x: 2, y: 0}
        ],
        edges: [
          %{u: "1", v: "2", w: 5, l: nil, c: nil, x: nil},
          %{u: "1", v: "3", w: 9, l: nil, c: nil, x: nil},
          %{u: "2", v: "1", w: 3, l: nil, c: nil, x: nil}
        ]
      }

      html =
        render_component(&LabComponents.graph_svg/1,
          id: "g-dir",
          graph: graph,
          highlight: %{vertices: ["1"], edges: [["1", "2"]]}
        )

      assert html =~ ~s(id="g-dir-arrow")
      assert html =~ ~s(id="g-dir-arrow-hl")
      assert html =~ "nol-graph-vertex-ring"
      assert html =~ "nol-graph-vertex-hl"
      assert html =~ "nol-graph-edge-hl"
      # Antiparallel arcs [1,2] and [2,1] use quadratic Bezier curves
      assert html =~ " Q "
      assert html =~ "Vertices: 1, 2, 3."
      assert html =~ "[1,2]: 5"
      assert html =~ "highlighted vertices: 1"
      assert html =~ "highlighted edges: [1,2]"
    end

    test "includes partial highlight maps in text alternative and handles empty graphs safely" do
      graph = %Graph{
        directed: true,
        vertices: [%{id: "1", label: nil, x: 0, y: 0}, %{id: "2", label: nil, x: 1, y: 0}],
        edges: [%{u: "1", v: "2", w: 3, l: nil, c: nil, x: nil}]
      }

      v_only =
        render_component(&LabComponents.graph_svg/1,
          id: "g-vonly",
          graph: graph,
          highlight: %{vertices: ["1"]}
        )

      assert v_only =~ "highlighted vertices: 1"

      e_only =
        render_component(&LabComponents.graph_svg/1,
          id: "g-eonly",
          graph: graph,
          highlight: %{edges: [["1", "2"]]}
        )

      assert e_only =~ "highlighted edges: [1,2]"

      empty_html =
        render_component(&LabComponents.graph_svg/1,
          id: "g-empty",
          graph: %Graph{directed: false, vertices: [], edges: []}
        )

      assert empty_html =~ "Undirected network with 0 vertices and 0 edges"
    end

    test "uses deterministic circular layout when coordinates are absent and matches reversed undirected highlights" do
      graph = %Graph{
        directed: false,
        vertices: [
          %{id: "a", label: nil, x: nil, y: nil},
          %{id: "b", label: nil, x: nil, y: nil},
          %{id: "c", label: nil, x: nil, y: nil}
        ],
        edges: [
          %{u: "a", v: "b", w: 4, l: nil, c: nil, x: nil},
          %{u: "b", v: "c", w: nil, l: nil, c: nil, x: nil}
        ]
      }

      html1 =
        render_component(&LabComponents.graph_svg/1,
          id: "g-circ",
          graph: graph,
          highlight: %{vertices: [], edges: [["b", "a"]]}
        )

      html2 =
        render_component(&LabComponents.graph_svg/1,
          id: "g-circ",
          graph: graph,
          highlight: %{vertices: [], edges: [["b", "a"]]}
        )

      assert html1 == html2
      refute html1 =~ "<marker"
      assert html1 =~ "nol-graph-edge-hl"
      assert html1 =~ "(a,b): 4"
    end
  end

  describe "level_badge and minutes_badge" do
    test "renders distinct level pips and tabular minutes" do
      b1 = render_component(&LabComponents.level_badge/1, level: 1)
      b2 = render_component(&LabComponents.level_badge/1, level: 2)
      b3 = render_component(&LabComponents.level_badge/1, level: 3)
      min = render_component(&LabComponents.minutes_badge/1, minutes: 8)

      assert b1 =~ "●○○" and b1 =~ "nol-badge-level-1"
      assert b2 =~ "●●○" and b2 =~ "nol-badge-level-2"
      assert b3 =~ "●●●" and b3 =~ "nol-badge-level-3"
      assert min =~ "8 min"
    end
  end
end
