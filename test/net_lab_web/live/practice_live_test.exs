defmodule NetLabWeb.PracticeLiveTest do
  use NetLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias NetLab.{Content, Generators}

  describe "static exercises in English and Spanish" do
    test "solves pilot Dijkstra exercise, highlights first wrong table cell, reveals hints, two-layer solution, and why self-assessment",
         %{conn: conn} do
      {:ok, view, html} =
        live(conn, ~p"/topics/shortest-paths/practice/ex-courier-dijkstra?lang=en")

      assert html =~ "Courier between two depots"
      assert has_element?(view, "#practice-stopwatch[phx-hook='Stopwatch']")
      assert has_element?(view, "#practice-graph-ex-courier-dijkstra")
      assert has_element?(view, "#quick-theory-link")

      # Reveal graded hint 1 on part (a) -> records hint usage
      hint_html = view |> element("#hint-btn-a") |> render_click()
      assert hint_html =~ "Hint 1 · Understand"
      assert has_element?(view, "#hints-used-badge")

      # Add 2 rows to reach 5 rows (starts at 3 rows)
      view |> element("#add-row-a") |> render_click()
      view |> element("#add-row-a") |> render_click()

      ex = Content.exercise!("shortest-paths", "ex-courier-dijkstra")
      [part_a, _part_b, _part_c] = ex.parts
      expected_rows = part_a.answer.value

      # Submit table with a deliberate mistake at row 2 (index 1), col 3 ("d(4)" = 99 instead of 9)
      bad_table_params =
        expected_rows
        |> List.replace_at(1, ["3", "3", "1", "99", "11", "3", "1", "3", "3", "{2,4,5}", "{1,3}"])
        |> rows_to_form_map()

      bad_html =
        view
        |> form("#part-form-a", %{"table" => bad_table_params})
        |> render_submit()

      assert bad_html =~ "First mismatch at row 2, column d(4)."
      assert has_element?(view, "#table-cell-a-1-3[data-state='first-error']")
      assert has_element?(view, "#solution-a")
      assert bad_html =~ "Answer and key idea"
      assert bad_html =~ "Full working"

      # Fix row 2 col 3 and re-submit -> :ok
      good_table_params = rows_to_form_map(expected_rows)

      ok_html =
        view
        |> form("#part-form-a", %{"table" => good_table_params})
        |> render_submit()

      assert ok_html =~ "Correct"
      refute has_element?(view, "#table-cell-a-1-3[data-state='first-error']")

      # Adding a row after checking clears stale validation states so new blank cells are not painted green
      view |> element("#add-row-a") |> render_click()
      refute has_element?(view, "#table-cell-a-5-0[data-state='correct']")
      refute has_element?(view, "#table-cell-a-5-1[data-state='correct']")

      # Submitting with a surplus 6th row marks all surplus cells as error (never 'correct')
      surplus_params = rows_to_form_map(expected_rows ++ [List.duplicate("0", 11)])
      view |> form("#part-form-a", %{"table" => surplus_params}) |> render_submit()
      assert has_element?(view, "#table-cell-a-5-0[data-state='first-error']")
      assert has_element?(view, "#table-cell-a-5-1[data-state='error']")
      refute has_element?(view, "#table-cell-a-5-1[data-state='correct']")

      # Remove the extra 6th row and re-submit clean answer
      view |> element("#remove-row-a") |> render_click()
      view |> form("#part-form-a", %{"table" => good_table_params}) |> render_submit()
      assert has_element?(view, "#feedback-a", "Correct")

      # Solve part (b) sequence with hyphen path notation and part (c) number
      view
      |> form("#part-form-b", %{"value" => "1 - 3 - 2 - 4 - 5"})
      |> render_submit()

      assert has_element?(view, "#feedback-b", "Correct")

      view
      |> form("#part-form-c", %{"value" => "10"})
      |> render_submit()

      assert has_element?(view, "#feedback-c", "Correct")

      # Complete "Why?" reasoning and self-assessment
      refute has_element?(view, "#why-model-answer")

      view
      |> form("#why-form", %{"why_text" => "Non-negative weights prevent shorter detours."})
      |> render_submit()

      assert has_element?(view, "#why-model-answer")
      view |> element("#why-rate-correct") |> render_click()
      assert has_element?(view, "#why-rate-correct[aria-pressed='true']")
    end

    test "renders in Spanish and evaluates self_check rubric, choice, multi_choice, and matrix inputs",
         %{conn: conn} do
      # Self-check formulation + choice in Spanish
      {:ok, view_es, html_es} =
        live(conn, ~p"/topics/modelling-fundamentals/practice/ex-print-shop-implicit?lang=es")

      assert html_es =~ "Una imprenta en forma implícita"

      # Reveal rubric on part (a)
      view_es
      |> form("#part-form-a", %{"notes" => "max sum m_i x_i"})
      |> render_submit()

      assert has_element?(view_es, "#rubric-a-0")
      assert has_element?(view_es, "#solution-a")

      # Tick 3 of 6 rubric items -> 50% partial
      view_es
      |> form("#part-form-a", %{
        "notes" => "max sum m_i x_i",
        "rubric" => %{"0" => "true", "1" => "true", "2" => "true"}
      })
      |> render_submit()

      assert render(view_es) =~ "50%"

      # Choice on part (c)
      view_es
      |> form("#part-form-c", %{"value" => "0"})
      |> render_submit()

      assert has_element?(view_es, "#choice-c-0")

      # Multi-choice in networks-and-trees
      {:ok, view_mc, _} =
        live(conn, ~p"/topics/networks-and-trees/practice/ex-trail-network?lang=en")

      view_mc
      |> form("#part-form-c", %{"values" => %{"0" => "true", "2" => "true"}})
      |> render_submit()

      assert has_element?(view_mc, "#feedback-c", "Correct")

      # Matrix in location-planning (wrong cell feedback)
      {:ok, view_mat, _} =
        live(conn, ~p"/topics/location-planning/practice/ex-fire-stations-cover?lang=en")

      ex_mat = Content.exercise!("location-planning", "ex-fire-stations-cover")
      mat_rows = hd(ex_mat.parts).answer.value
      bad_mat = List.replace_at(mat_rows, 2, [0, 0, 0, 0, 0, 0])

      mat_html =
        view_mat
        |> form("#part-form-a", %{"matrix" => rows_to_form_map(bad_mat)})
        |> render_submit()

      assert mat_html =~ "First mismatch at row 3, column 4."
    end

    test "returns 404 on unknown or coming_soon topic or unknown exercise", %{conn: conn} do
      assert_error_sent 404, fn ->
        get(conn, ~p"/topics/outlook/practice/ex-anything")
      end

      assert_error_sent 404, fn ->
        get(conn, ~p"/topics/shortest-paths/practice/ex-does-not-exist")
      end
    end
  end

  describe "seeded generated problems" do
    test "renders deterministic instance by URL seed, checks solver answer, and advances on New instance",
         %{conn: conn} do
      seed = 42

      {:ok, view, html} =
        live(
          conn,
          ~p"/topics/shortest-paths/practice/gen/gen-dijkstra-to-target?seed=#{seed}&lang=en"
        )

      assert html =~ "Seed #42"
      refute html =~ "{{"

      spec = Content.generator!("shortest-paths", "gen-dijkstra-to-target")
      generated = Generators.generate(spec, seed)
      [_part_a, part_b, part_c] = generated.parts

      # Submit exact solver path and length
      view
      |> form("#part-form-b", %{"value" => Enum.join(part_b.answer.value, " ")})
      |> render_submit()

      assert has_element?(view, "#feedback-b", "Correct")

      view
      |> form("#part-form-c", %{"value" => to_string(part_c.answer.value)})
      |> render_submit()

      assert has_element?(view, "#feedback-c", "Correct")

      # Click "New instance" -> patches to deterministic next seed
      next_seed = Generators.next_seed(seed)
      view |> element("#new-instance-btn") |> render_click()

      assert_patch(
        view,
        "/topics/shortest-paths/practice/gen/gen-dijkstra-to-target?seed=#{next_seed}&lang=en"
      )

      assert render(view) =~ "Seed ##{next_seed}"
    end

    test "attaches Math hook to generated graph captions containing LaTeX", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, ~p"/topics/maximum-flows/practice/gen/gen-ford-fulkerson?seed=7&lang=en")

      assert has_element?(
               view,
               "figcaption#practice-graph-gen-ford-fulkerson--s7-caption[phx-hook='Math']"
             )
    end
  end

  defp rows_to_form_map(rows) do
    rows
    |> Enum.with_index()
    |> Map.new(fn {row, r_idx} ->
      col_map =
        row
        |> Enum.with_index()
        |> Map.new(fn {cell, c_idx} -> {Integer.to_string(c_idx), to_string(cell)} end)

      {Integer.to_string(r_idx), col_map}
    end)
  end
end
