defmodule NetLab.CheckingTest do
  use ExUnit.Case, async: true

  alias NetLab.Checking
  alias NetLab.Content
  alias NetLab.Content.Answer

  describe "number" do
    test "checks exact numbers, float formatting, whitespace, and Spanish decimal comma" do
      spec = %Answer{kind: :number, value: 10}
      assert {:ok, %{score: 1.0}} = Checking.check(spec, 10)
      assert {:ok, %{score: 1.0}} = Checking.check(spec, "  10.0 ")
      assert {:wrong, %{score: score}} = Checking.check(spec, "11")
      assert score == 0.0
      assert {:wrong, %{reason: :empty}} = Checking.check(spec, "   ")
      assert {:wrong, %{reason: :invalid_number}} = Checking.check(spec, "ten")

      dec_spec = %Answer{kind: :number, value: 215.6, tolerance: 0.1}
      assert {:ok, _} = Checking.check(dec_spec, "215.54")
      assert {:ok, _} = Checking.check(dec_spec, "215,65")
      assert {:wrong, _} = Checking.check(dec_spec, "215.8")
    end

    test "supports infinity representations and Unicode minus" do
      inf_spec = %Answer{kind: :number, value: "inf"}
      assert {:ok, _} = Checking.check(inf_spec, "INF")
      assert {:ok, _} = Checking.check(inf_spec, "∞")
      assert {:wrong, _} = Checking.check(inf_spec, "999999")

      neg_spec = %Answer{kind: :number, value: -14}
      assert {:ok, _} = Checking.check(neg_spec, "−14")
    end
  end

  describe "choice and multi_choice" do
    test "checks single choice indices as integer or string" do
      spec = %Answer{
        kind: :choice,
        value: 1,
        options: [%{en: "A", es: "A"}, %{en: "B", es: "B"}]
      }

      assert {:ok, %{score: 1.0}} = Checking.check(spec, 1)
      assert {:ok, %{score: 1.0}} = Checking.check(spec, " 1 ")
      assert {:wrong, %{actual: 0}} = Checking.check(spec, "0")
      assert {:wrong, %{reason: :empty}} = Checking.check(spec, "")
    end

    test "checks multi_choice with partial credit and false-positive penalty" do
      spec = %Answer{
        kind: :multi_choice,
        value: [0, 2],
        options: [
          %{en: "walk", es: "recorrido"},
          %{en: "path", es: "camino"},
          %{en: "cycle", es: "ciclo"}
        ]
      }

      assert {:ok, %{score: 1.0}} = Checking.check(spec, ["2", "0"])
      assert {:ok, %{score: 1.0}} = Checking.check(spec, %{"0" => "true", "2" => true})

      assert {:partial, %{score: 0.5, missing: [2], extra: []}} = Checking.check(spec, [0])
      # Selecting 1 right and 1 wrong cancels out to 0.0 -> :wrong
      assert {:wrong, %{score: score, missing: [2], extra: [1]}} = Checking.check(spec, [0, 1])
      assert score == 0.0
      assert {:wrong, %{reason: :empty}} = Checking.check(spec, [])
    end
  end

  describe "sequence" do
    test "checks ordered tokens across space, comma, arrow, and hyphen path notations" do
      spec = %Answer{kind: :sequence, value: ["1", "3", "2", "4", "5"]}

      assert {:ok, _} = Checking.check(spec, "1 3 2 4 5")
      assert {:ok, _} = Checking.check(spec, "1, 3, 2, 4, 5")
      assert {:ok, _} = Checking.check(spec, "1 - 3 - 2 - 4 - 5")
      assert {:ok, _} = Checking.check(spec, "1-3-2-4-5")
      assert {:ok, _} = Checking.check(spec, "1 -> 3 -> 2 -> 4 -> 5")

      assert {:wrong, %{first_wrong_index: 2}} = Checking.check(spec, "1 3 4 2 5")
      assert {:wrong, _} = Checking.check(spec, "5 4 2 3 1")
    end

    test "keeps parenthesised cell tokens intact and respects accept_reversed" do
      cells_spec = %Answer{
        kind: :sequence,
        value: ["(3,7)", "(2,6)", "(1,5)"],
        accept_reversed: true
      }

      assert {:ok, %{reversed?: false}} = Checking.check(cells_spec, "(3, 7), (2, 6)  (1, 5)")
      assert {:ok, %{reversed?: true}} = Checking.check(cells_spec, "(1,5) (2,6) (3,7)")
    end
  end

  describe "set" do
    test "compares unordered tokens with case-insensitivity and directed vs undirected pairs" do
      directed_spec = %Answer{
        kind: :set,
        value: ["(1,2)", "(2,3)", "(3,4)"],
        undirected_pairs: false
      }

      assert {:ok, _} = Checking.check(directed_spec, "{ (3, 4), (1, 2), (2, 3) }")
      # Directed arc notation [u,v] is accepted for (u,v), but reversed direction is rejected
      assert {:ok, _} = Checking.check(directed_spec, "[1,2] [2,3] [3,4]")

      assert {:partial, %{missing: ["(1,2)"], extra: ["(2,1)"]}} =
               Checking.check(directed_spec, "(2,1) (2,3) (3,4)")

      undirected_spec = %Answer{
        kind: :set,
        value: ["(1,4)", "(2,3)", "(3,6)"],
        undirected_pairs: true
      }

      assert {:ok, _} = Checking.check(undirected_spec, "(4, 1) (6, 3) (3, 2)")

      assert {:partial, %{score: 0.6667, missing: ["(3,6)"]}} =
               Checking.check(undirected_spec, "(4,1) (2,3)")
    end

    test "distinguishes blank input from explicit empty set {}" do
      empty_spec = %Answer{kind: :set, value: []}
      assert {:wrong, %{reason: :empty}} = Checking.check(empty_spec, "   ")
      assert {:ok, _} = Checking.check(empty_spec, "{}")
      assert {:ok, _} = Checking.check(empty_spec, "∅")
    end
  end

  describe "table" do
    test "validates pilot Dijkstra table with ∞/inf, - dash, {a,b} set cells, and points to first wrong cell" do
      ex = Content.exercise!("shortest-paths", "ex-courier-dijkstra")
      part_a = hd(ex.parts)

      user_ok = [
        ["1", "4", "1", "∞", "INF", "1", "1", "-", "—", "{3, 2}", "{1}"],
        ["3", "3", "1", "9", "11", "3", "1", "3", "3", "2, 4, 5", "{1,3}"],
        ["2", 3, 1, 8, 11, "3", "1", "2", "3", "{5,4}", "{3,1,2}"],
        ["4", 3, 1, 8, 10, "3", "1", "2", "4", "{5}", "{1,2,3,4}"],
        ["5", 3, 1, 8, 10, "3", "1", "2", "4", "∅", "{1,2,3,4,5}"]
      ]

      assert {:ok, %{score: 1.0, first_wrong: nil}} = Checking.check(part_a.answer, user_ok)

      # Introduce errors at row 1 col 3 ("d(4)" = 10 instead of 9) and row 2 col 9 ("R")
      user_bad =
        user_ok
        |> List.replace_at(1, ["3", "3", "1", "10", "11", "3", "1", "3", "3", "{2,4,5}", "{1,3}"])
        |> List.replace_at(2, ["2", 3, 1, 8, 11, "3", "1", "2", "3", "{4}", "{1,2,3}"])

      assert {:partial, details} = Checking.check(part_a.answer, user_bad)
      assert details.first_wrong.row == 1
      assert details.first_wrong.col == 3
      assert details.first_wrong.column == "d(4)"
      assert details.first_wrong.expected == 9
      assert details.first_wrong.actual == "10"
      assert length(details.wrong_cells) == 2
    end

    test "blank cells never accidentally match '-' or '{}'" do
      spec = %Answer{
        kind: :table,
        columns: ["i", "d(2)", "p(2)", "R"],
        column_types: [:token, :number, :token, :set],
        value: [["1", "-", "-", "{}"]]
      }

      assert {:wrong, %{score: score, first_wrong: %{row: 0, col: 0}}} =
               Checking.check(spec, [["", "", "", ""]])

      assert score == 0.0
    end

    test "canonicalises perfect-matching tokens like {(1,2),(4,6)}" do
      spec = %Answer{
        kind: :table,
        columns: ["matching", "cost"],
        column_types: [:token, :number],
        value: [["{(1,2),(4,6)}", 15]]
      }

      assert {:ok, _} = Checking.check(spec, [["{ (6, 4), (2, 1) }", "15"]])
    end

    test "marks all columns of extra surplus rows as wrong while pointing first_wrong to col 0" do
      spec = %Answer{
        kind: :table,
        columns: ["step", "edge", "weight"],
        column_types: [:number, :token, :number],
        value: [["1", "(1,2)", 4]]
      }

      assert {:partial, details} =
               Checking.check(spec, [
                 ["1", "(1,2)", "4"],
                 ["2", "(2,3)", "7"]
               ])

      assert details.first_wrong.row == 1
      assert details.first_wrong.col == 0
      assert Enum.map(details.wrong_cells, &{&1.row, &1.col}) == [{1, 0}, {1, 1}, {1, 2}]
    end
  end

  describe "matrix" do
    test "checks cell-by-cell and reports first wrong row and column" do
      spec = %Answer{
        kind: :matrix,
        value: [
          [15, 35, 0, 0],
          [25, 0, 45, 0],
          [0, 0, 0, 30]
        ]
      }

      assert {:ok, %{score: 1.0}} =
               Checking.check(spec, [
                 ["15", "35", "0", "0"],
                 ["25", "0", "45", "0"],
                 ["0", "0", "0", "30"]
               ])

      assert {:partial, %{first_wrong: %{row: 1, col: 2, expected: 45, actual: "40"}}} =
               Checking.check(spec, [
                 ["15", "35", "0", "0"],
                 ["25", "0", "40", "5"],
                 ["0", "0", "0", "30"]
               ])
    end
  end

  describe "self_check" do
    test "returns rubric when ungraded and computes score when checklist items are submitted" do
      ex = Content.exercise!("modelling-fundamentals", "ex-roastery-blends")
      part_a = hd(ex.parts)

      assert {:self_check, %{rubric: rubric, total: 4, score: nil}} =
               Checking.check(part_a.answer, nil)

      assert length(rubric) == 4

      assert {:partial, %{checked: [0, 2], score: 0.5}} =
               Checking.check(part_a.answer, %{checked: ["0", "2"]})

      assert {:ok, %{checked: [0, 1, 2, 3], score: 1.0}} =
               Checking.check(part_a.answer, %{checked: [0, 1, 2, 3]})

      assert {:wrong, %{checked: [], score: score}} =
               Checking.check(part_a.answer, %{checked: []})

      assert score == 0.0
    end
  end

  describe "cluster sets (VRP routes)" do
    test "accepts unordered members inside cluster braces and optional outer braces" do
      spec = %Answer{kind: :set, value: ["{1,3,4,5}", "{2}", "{6}"]}

      assert {:ok, %{score: 1.0}} = Checking.check(spec, "{1,3,4,5}, {2}, {6}")
      assert {:ok, %{score: 1.0}} = Checking.check(spec, "{5, 1, 4, 3} {6} {2}")
      assert {:ok, %{score: 1.0}} = Checking.check(spec, "{{4,3,5,1}, {6}, {2}}")

      assert {:partial, %{missing: ["{1,3,4,5}"], extra: ["{1,3,4}"]}} =
               Checking.check(spec, "{1,3,4}, {2}, {6}")

      single_spec = %Answer{kind: :set, value: ["{1,2,3}"]}
      assert {:ok, %{score: 1.0}} = Checking.check(single_spec, "{3, 1, 2}")
      assert {:ok, %{score: 1.0}} = Checking.check(single_spec, "{{2,3,1}}")
    end
  end
end
