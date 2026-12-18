defmodule NetLabWeb.TopicLiveTest do
  use NetLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias NetLab.Drills

  describe "navigation and routing" do
    test "clicking a ready topic on HomeLive navigates to its Essentials tab", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/")

      {:ok, _topic_view, html} =
        view
        |> element("#topic-link-shortest-paths")
        |> render_click()
        |> follow_redirect(conn, "/topics/shortest-paths/essentials?lang=en")

      assert html =~ "Shortest paths"
      assert html =~ "What you need to solve exercises"
    end

    test "/topics/:slug defaults to essentials tab, and unknown or coming_soon slugs return 404",
         %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/topics/shortest-paths")
      assert html =~ "What you need to solve exercises"

      assert_error_sent 404, fn ->
        get(conn, ~p"/topics/nonexistent-topic/essentials")
      end

      assert_error_sent 404, fn ->
        get(conn, ~p"/topics/outlook/essentials")
      end
    end
  end

  describe "bilingual rendering across all six tabs (EN and ES)" do
    test "Essentials tab renders essentials, mistakes, and exercise badges in EN and ES", %{
      conn: conn
    } do
      {:ok, view_en, html_en} = live(conn, ~p"/topics/shortest-paths/essentials?lang=en")
      assert has_element?(view_en, "#panel-essentials")
      assert has_element?(view_en, "#essentials-mistakes")
      assert html_en =~ "Three questions."
      assert html_en =~ "Typical mistakes to avoid"
      assert html_en =~ "Courier between two depots"

      {:ok, view_es, html_es} = live(conn, ~p"/topics/shortest-paths/essentials?lang=es")
      assert has_element?(view_es, "#panel-essentials")
      assert html_es =~ "Caminos más cortos"
      assert html_es =~ "Tres preguntas."
      assert html_es =~ "Errores frecuentes"
      assert html_es =~ "Mensajero entre dos depósitos"
    end

    test "Theory tab renders Markdown, LaTeX, and in-page Table of Contents in EN and ES", %{
      conn: conn
    } do
      {:ok, view_en, html_en} = live(conn, ~p"/topics/shortest-paths/theory?lang=en")
      assert has_element?(view_en, "#panel-theory")
      assert has_element?(view_en, "#theory-prose-shortest-paths[phx-hook='Math']")
      assert html_en =~ ~s(href="#sec-1-the-shortest-path-problem")
      assert html_en =~ ~s(id="sec-1-the-shortest-path-problem")
      assert html_en =~ "Bidirectional Dijkstra"

      {:ok, view_es, html_es} = live(conn, ~p"/topics/shortest-paths/theory?lang=es")
      assert has_element?(view_es, "#panel-theory")
      assert html_es =~ ~s(href="#sec-1-el-problema-del-camino-mas-corto")
      assert html_es =~ ~s(id="sec-1-el-problema-del-camino-mas-corto")
      assert html_es =~ "Dijkstra bidireccional"
    end

    test "Algorithms tab renders steps, stopping conditions, and pitfalls in EN and ES", %{
      conn: conn
    } do
      {:ok, view_en, html_en} = live(conn, ~p"/topics/shortest-paths/algorithms?lang=en")
      assert has_element?(view_en, "#algorithm-dijkstra")
      assert has_element?(view_en, "#algorithm-bidirectional-dijkstra")
      assert has_element?(view_en, "#algorithm-astar")
      assert html_en =~ "Stopping condition"
      assert html_en =~ "Pitfalls"

      {:ok, _view_es, html_es} = live(conn, ~p"/topics/shortest-paths/algorithms?lang=es")
      assert html_es =~ "Algoritmo de Dijkstra"
      assert html_es =~ "Búsqueda A*"
    end

    test "Notation tab renders symbol table and all three seeded drill modes in EN and ES", %{
      conn: conn
    } do
      # 1. Symbol to meaning
      seed = 4242

      {:ok, view, html} =
        live(
          conn,
          ~p"/topics/shortest-paths/notation?drill=symbol_to_meaning&seed=#{seed}&lang=en"
        )

      assert has_element?(view, "#notation-row-label-d")
      assert html =~ "d of i"

      expected_drill = Drills.generate("shortest-paths", :symbol_to_meaning, seed)

      checked_html =
        view
        |> element("#drill-option-#{expected_drill.correct_index}")
        |> render_click()

      assert checked_html =~ "Correct!"
      assert checked_html =~ "Score: 1 / 1"
      assert has_element?(view, "#drill-option-0[aria-disabled='true']")

      # Advance to next deterministic seed
      view |> element("#drill-next-btn") |> render_click()
      next_seed = Drills.next_seed(seed)

      assert_patch(
        view,
        "/topics/shortest-paths/notation?drill=symbol_to_meaning&seed=#{next_seed}&lang=en"
      )

      # 2. Meaning to symbol in Spanish (wrong choice feedback)
      m2s = Drills.generate("shortest-paths", :meaning_to_symbol, 777)
      wrong_idx = rem(m2s.correct_index + 1, length(m2s.options))

      {:ok, view_es, html_es} =
        live(conn, ~p"/topics/shortest-paths/notation?drill=meaning_to_symbol&seed=777&lang=es")

      assert html_es =~ "d de i"

      wrong_html =
        view_es
        |> element("#drill-option-#{wrong_idx}")
        |> render_click()

      assert wrong_html =~ ~s(data-state="wrong")
      assert wrong_html =~ ~s(data-state="correct")

      # 3. Complete the formulation
      {:ok, view_cf, html_cf} =
        live(
          conn,
          ~p"/topics/shortest-paths/notation?drill=complete_formulation&seed=314&lang=en"
        )

      assert has_element?(view_cf, "#notation-drills")
      assert html_cf =~ "\\boxed{\\;\\text{?}\\;}"
    end

    test "Worked examples tab reveals steps one by one, updates graph highlights, and supports Show all",
         %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/topics/shortest-paths/examples?lang=en")

      assert has_element?(view, "#we-graph-we-dijkstra-directed")
      assert has_element?(view, "#we-step-we-dijkstra-directed-1")
      refute has_element?(view, "#we-step-we-dijkstra-directed-2")
      refute has_element?(view, "#we-result-we-dijkstra-directed")
      assert html =~ "Step 1 of 6"
      assert html =~ "highlighted vertices: 1"

      # Reveal step 2 -> highlights directed arcs [1,2] and [1,4]
      step2_html = view |> element("#we-next-step") |> render_click()
      assert has_element?(view, "#we-step-we-dijkstra-directed-2")
      assert step2_html =~ "Step 2 of 6"
      assert step2_html =~ "[1,2], [1,4]"

      # Show all -> reveals all 6 steps and final Result banner
      all_html = view |> element("#we-show-all") |> render_click()
      assert has_element?(view, "#we-step-we-dijkstra-directed-6")
      assert has_element?(view, "#we-result-we-dijkstra-directed")
      assert all_html =~ "Shortest path to 5, read backwards"

      # Reset collapses back to step 1
      view |> element("#we-reset") |> render_click()
      refute has_element?(view, "#we-step-we-dijkstra-directed-2")

      # Spanish rendering
      {:ok, _view_es, html_es} = live(conn, ~p"/topics/shortest-paths/examples?lang=es")
      assert html_es =~ "Dijkstra en una red dirigida"
      assert html_es =~ "Inicialización"
    end

    test "Flashcards tab flips cards, navigates, filters, and shuffles in EN and ES", %{
      conn: conn
    } do
      {:ok, view, html} = live(conn, ~p"/topics/shortest-paths/flashcards?lang=en")

      assert has_element?(view, "#panel-flashcards")
      assert html =~ "1 / 18"
      assert html =~ "Click card or press F to reveal the answer"
      assert has_element?(view, "[data-flipped='false']")

      # Flip to back (also exercises Shortcuts hook event)
      view |> element("#topic-screen-shortest-paths") |> render_hook("fc_flip", %{})
      assert has_element?(view, "[data-flipped='true']")
      view |> element("#fc-flip") |> render_click()
      assert has_element?(view, "[data-flipped='false']")

      # Flip to back via button
      view |> element("#fc-flip") |> render_click()
      assert has_element?(view, "[data-flipped='true']")

      # Next card resets flip state to front
      next_html = view |> element("#fc-next") |> render_click()
      assert next_html =~ "2 / 18"
      assert has_element?(view, "[data-flipped='false']")

      # Filter to notation-only cards (10 items in shortest-paths)
      not_html = view |> element("#fc-filter-notation") |> render_click()
      assert not_html =~ "1 / 10"

      # Spanish flashcards
      {:ok, view_es, html_es} = live(conn, ~p"/topics/shortest-paths/flashcards?lang=es")
      assert has_element?(view_es, "#panel-flashcards")
      assert html_es =~ "Tres versiones de la pregunta del camino más corto"
      assert html_es =~ "Haz clic en la tarjeta o pulsa F para mostrar la respuesta"
    end

    test "topics 09 (tsp-advanced) and 10 (integer-optimization-vrp) render all tabs, exercises, generators, and Code Lab in EN and ES",
         %{conn: conn} do
      tabs = ~w(essentials theory algorithms notation examples practice flashcards code_lab)

      for slug <- ["tsp-advanced", "integer-optimization-vrp"],
          tab <- tabs,
          lang <- ["en", "es"] do
        {:ok, _view, html} = live(conn, ~p"/topics/#{slug}/#{tab}?lang=#{lang}")
        refute html =~ "{{", "unreplaced placeholder on /topics/#{slug}/#{tab}?lang=#{lang}"
      end

      # Interactive check on Topic 09 static & generated 2-opt exercises
      {:ok, v09, html09_es} =
        live(conn, ~p"/topics/tsp-advanced/practice/ex-two-opt-pickup?lang=es")

      assert html09_es =~ "Mejorar un recorrido de reparto con 2-opt"

      res09 = v09 |> form("#part-form-b", %{"value" => "24"}) |> render_submit()
      assert res09 =~ "Correcto"
      assert has_element?(v09, "#solution-b")

      {:ok, vg09, html_g09} =
        live(conn, ~p"/topics/tsp-advanced/practice/gen/gen-two-opt-gain?seed=1&lang=en")

      refute html_g09 =~ "{{tour}}"
      assert has_element?(vg09, "#part-form-a")
      assert has_element?(vg09, "#part-form-b")

      # Interactive check on Topic 10 static & generated savings exercises (with reordered cluster input)
      {:ok, v10, html10_en} =
        live(conn, ~p"/topics/integer-optimization-vrp/practice/ex-savings-bakery?lang=en")

      assert html10_en =~ "Savings algorithm for a bakery round"

      res10 =
        v10 |> form("#part-form-c", %{"value" => "{5, 3, 1, 4}, {6}, {2}"}) |> render_submit()

      assert res10 =~ "Correct"
      assert has_element?(v10, "#solution-c")

      {:ok, vg10, html_g10} =
        live(
          conn,
          ~p"/topics/integer-optimization-vrp/practice/gen/gen-savings-routes?seed=1&lang=es"
        )

      assert html_g10 =~ "Capacidad" or html_g10 =~ "capacidad"
      assert has_element?(vg10, "#part-form-a")
      assert has_element?(vg10, "#part-form-b")

      # Code Lab workspaces for topics 09 and 10 in EN and ES
      for {topic, id, fn_name} <- [
            {"tsp-advanced", "tsp-two-opt", "def two_opt"},
            {"integer-optimization-vrp", "savings-heuristic", "def savings"}
          ],
          lang <- ["en", "es"] do
        {:ok, _vc, html_c} = live(conn, ~p"/code-lab/#{topic}/#{id}?lang=#{lang}")
        assert html_c =~ fn_name
      end
    end
  end
end
