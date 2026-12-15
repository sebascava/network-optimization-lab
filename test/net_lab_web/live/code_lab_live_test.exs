defmodule NetLabWeb.CodeLabLiveTest do
  use NetLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias NetLab.{Content, Progress}

  describe "CodeLabHubLive (/code-lab)" do
    test "lists all Code Lab exercises in EN and ES, filters by topic/level/status, and reflects progress",
         %{conn: conn} do
      total = length(Content.code_exercises())
      {:ok, view, html} = live(conn, ~p"/code-lab?lang=en")

      assert html =~ "Code Lab"
      assert has_element?(view, "#code-lab-hub-passed", "0 / #{total}")
      assert has_element?(view, "#code-link-shortest-paths-dijkstra-from-scratch")

      # Hydrate progress with dijkstra-from-scratch passed
      {doc, _} =
        Progress.new("en")
        |> Progress.record_code_lab("shortest-paths/dijkstra-from-scratch", true, ~D[2026-12-15])

      hydrated = render_hook(view, "progress:loaded", %{"doc" => doc, "status" => "ok"})
      assert hydrated =~ "1 / #{total}"

      # Filter to status = passed
      view
      |> form("#code-lab-hub-filters", %{
        "topic" => "all",
        "level" => "all",
        "status" => "passed"
      })
      |> render_change()

      assert_patch(view, "/code-lab?lang=en&status=passed")
      assert has_element?(view, "#code-card-shortest-paths-dijkstra-from-scratch")
      refute has_element?(view, "#code-card-modelling-fundamentals-python-basics")

      # Reset filters
      view |> element("#code-reset-filters-btn") |> render_click()
      assert_patch(view, "/code-lab?lang=en")
      assert has_element?(view, "#code-card-modelling-fundamentals-python-basics")

      # Spanish rendering
      {:ok, _view_es, html_es} = live(conn, ~p"/code-lab?lang=es")
      assert html_es =~ "Laboratorio de código"
      assert html_es =~ "El algoritmo de Dijkstra desde cero"
    end
  end

  describe "CodeLabLive (/code-lab/:topic/:id) pilot exercise" do
    test "renders all 4 blocks, reveals graded hints, confirms solution view, and records test results in progress",
         %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/code-lab/shortest-paths/dijkstra-from-scratch?lang=en")

      assert html =~ "Dijkstra&#39;s algorithm from scratch"

      assert has_element?(
               view,
               "#code-lab-workspace-shortest-paths-dijkstra-from-scratch[phx-hook='CodeLab']"
             )

      assert has_element?(view, "#code-lab-goal")
      assert has_element?(view, "#code-lab-worked-example")
      assert has_element?(view, "#btn-example-stop[data-code-lab-stop-btn]")
      assert has_element?(view, "#code-lab-task")
      assert has_element?(view, "#code-lab-explore")
      assert html =~ "Worked example Python editor"
      assert html =~ "Task Python editor"
      assert html =~ "Matplotlib figure"

      assert has_element?(
               view,
               "#btn-download-notebook[href='/notebooks/shortest-paths__dijkstra-from-scratch.en.ipynb']"
             )

      # Zero inline <script> tags (strict CSP compliance)
      refute html =~ ~r/<script(?![^>]*\bsrc=)[^>]*>/i

      # Solution is hidden until explicitly confirmed
      refute has_element?(view, "#code-solution-panel")

      # Reveal graded hints one by one
      view |> element("#code-hint-btn") |> render_click()
      assert has_element?(view, "#code-hints-box")
      assert has_element?(view, "#code-hint-md-dijkstra-from-scratch-1")

      # Request solution -> cancel keeps it hidden
      view |> element("#btn-request-solution") |> render_click()
      assert has_element?(view, "#solution-confirm-panel")
      view |> element("#btn-cancel-solution") |> render_click()
      refute has_element?(view, "#solution-confirm-panel")
      refute has_element?(view, "#code-solution-panel")

      # Hydrate progress then confirm show solution -> recorded in progress
      render_hook(view, "progress:loaded", %{"doc" => Progress.new("en"), "status" => "ok"})
      view |> element("#btn-request-solution") |> render_click()
      view |> element("#btn-confirm-solution") |> render_click()

      assert has_element?(view, "#code-solution-panel")

      assert_push_event(view, "progress:save", %{
        "code_lab" => %{
          "shortest-paths/dijkstra-from-scratch" => %{
            "passed" => false,
            "solution_viewed" => true
          }
        }
      })

      # Load solution into editor emits client event
      view |> element("#btn-load-solution") |> render_click()
      assert_push_event(view, "code_lab:load_solution", %{code: sol_code})
      assert sol_code =~ "def dijkstra"

      # Passing test result updates progress and badge
      pass_html =
        render_hook(view, "code_lab:test_result", %{
          "passed" => true,
          "passed_count" => 6,
          "total_count" => 6,
          "duration_ms" => 42
        })

      assert has_element?(view, "#code-lab-passed-badge")
      assert has_element?(view, "#code-lab-last-test-badge", "6 / 6")
      assert pass_html =~ "Passed"

      assert_push_event(view, "progress:save", %{
        "code_lab" => %{
          "shortest-paths/dijkstra-from-scratch" => %{
            "passed" => true,
            "solution_viewed" => true
          }
        }
      })
    end

    test "renders pilot exercise in Spanish, serves built .ipynb notebooks, and links from TopicLive code_lab tab",
         %{conn: conn} do
      {:ok, view_es, html_es} =
        live(conn, ~p"/code-lab/shortest-paths/dijkstra-from-scratch?lang=es")

      assert html_es =~ "El algoritmo de Dijkstra desde cero"
      assert html_es =~ "Editor de Python del ejemplo resuelto"
      assert html_es =~ "Editor de Python de la tarea"
      assert html_es =~ "Figura de Matplotlib"

      assert has_element?(
               view_es,
               "#btn-download-notebook[href='/notebooks/shortest-paths__dijkstra-from-scratch.es.ipynb']"
             )

      # TopicLive code_lab tab links to Code Lab exercises
      {:ok, topic_view, _html} = live(conn, ~p"/topics/shortest-paths/code_lab?lang=en")
      assert has_element?(topic_view, "#panel-code-lab")
      assert has_element?(topic_view, "#topic-code-link-dijkstra-from-scratch")

      # Static notebook files served directly from priv/static/notebooks/
      conn_en = get(conn, "/notebooks/shortest-paths__dijkstra-from-scratch.en.ipynb")
      assert conn_en.status == 200
      nb_en = Jason.decode!(conn_en.resp_body)
      assert nb_en["nbformat"] == 4
      assert is_list(nb_en["cells"])

      conn_es = get(conn, "/notebooks/shortest-paths__dijkstra-from-scratch.es.ipynb")
      assert conn_es.status == 200
      nb_es = Jason.decode!(conn_es.resp_body)
      assert nb_es["nbformat"] == 4

      # Unknown Code Lab exercise returns 404
      assert_raise NetLabWeb.NotFoundError, fn ->
        live(conn, ~p"/code-lab/shortest-paths/does-not-exist?lang=en")
      end
    end
  end
end
