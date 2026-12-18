defmodule NetLabWeb.ProgressLiveTest do
  use NetLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias NetLab.{Content, Progress}

  defp total_static_exercises do
    Content.topics() |> Enum.map(&length(&1.exercises)) |> Enum.sum()
  end

  defp sample_progress_doc do
    today = ~D[2026-12-09]

    Progress.new("en")
    |> elem_doc(
      &Progress.record_exercise(&1, "shortest-paths/ex-courier-dijkstra", %{
        score: 1.0,
        new_attempt?: true,
        seconds_delta: 300,
        hints: 1,
        why: "correct",
        today: today
      })
    )
    |> elem_doc(
      &Progress.record_exercise(&1, "shortest-paths/ex-parcel-all-distances", %{
        score: 0.5,
        new_attempt?: true,
        seconds_delta: 420,
        hints: 2,
        why: "partly",
        today: ~D[2026-12-07]
      })
    )
    |> elem_doc(
      &Progress.record_generated(&1, "shortest-paths/gen-dijkstra-to-target", %{
        new_attempt?: true,
        newly_solved?: true,
        seconds_delta: 250,
        today: today
      })
    )
    |> elem_doc(
      &Progress.record_leitner_review(&1, "notation", "shortest-paths/label-d", true, today)
    )
    |> elem_doc(
      &Progress.record_leitner_review(&1, "notation", "shortest-paths/label-d", true, today)
    )
    |> elem_doc(
      &Progress.record_leitner_review(&1, "notation", "shortest-paths/label-d", true, today)
    )
    |> elem_doc(
      &Progress.record_exam(&1, %{
        date: today,
        problems: 10,
        score: 8.5,
        seconds: 3120
      })
    )
    |> elem_doc(
      &Progress.record_code_lab(&1, "shortest-paths/dijkstra-from-scratch", true, today)
    )
    |> elem_doc(
      &Progress.record_last_visited(&1, "/topics/shortest-paths/practice/ex-courier-dijkstra")
    )
  end

  defp elem_doc(doc, fun) do
    {updated, _delta} = fun.(doc)
    updated
  end

  describe "ProgressLive (/progress) dashboard, export -> reset -> import, and validation" do
    test "hydrates progress, exports JSON, resets with confirmation, and restores identical state on import",
         %{conn: conn} do
      doc = sample_progress_doc()
      {:ok, view, html} = live(conn, ~p"/progress?lang=en")

      assert html =~ "Progress &amp; Review"
      assert has_element?(view, "#nol-progress-sync[phx-hook='Progress']")

      # Hydrate from browser localStorage
      hydrated_html =
        render_hook(view, "progress:loaded", %{
          "doc" => doc,
          "status" => "ok",
          "from_version" => 1,
          "backup_key" => nil
        })

      total = total_static_exercises()
      assert hydrated_html =~ "1 / #{total}"
      assert hydrated_html =~ "8.5 / 10"
      assert hydrated_html =~ "52m"

      # Export JSON
      view |> element("#btn-export-progress") |> render_click()
      assert_push_event(view, "progress:export", %{json: exported_json, filename: filename})
      assert String.starts_with?(filename, "nol-progress-")
      assert String.ends_with?(filename, ".json")

      # Request reset, cancel first (keeps progress)
      view |> element("#btn-request-reset") |> render_click()
      assert has_element?(view, "#reset-confirm-panel")
      view |> element("#btn-cancel-reset") |> render_click()
      refute has_element?(view, "#reset-confirm-panel")
      assert render(view) =~ "1 / #{total}"

      # Request reset and confirm
      view |> element("#btn-request-reset") |> render_click()
      reset_html = view |> element("#btn-confirm-reset") |> render_click()
      assert_push_event(view, "progress:replace", %{doc: %{"exercises" => %{}, "exams" => []}})
      assert reset_html =~ "0 / #{total}"
      assert reset_html =~ "No exam simulations recorded yet"

      # Reject invalid JSON without crashing
      view
      |> form("#progress-import-form", %{"json" => "{not valid json"})
      |> render_submit()

      assert render(view) =~ "not valid JSON"

      # Reject malformed v0/unversioned JSON without overwriting existing progress
      view
      |> form("#progress-import-form", %{"json" => ~s({"version": 0, "exams": "corrupt"})})
      |> render_submit()

      assert render(view) =~ "Invalid progress structure"
      refute_push_event(view, "progress:replace", %{})

      # Import the exported JSON -> restores identical state
      restored_html =
        view
        |> form("#progress-import-form", %{"json" => exported_json})
        |> render_submit()

      assert_push_event(view, "progress:replace", %{doc: restored_doc})
      assert restored_doc == doc
      assert restored_html =~ "1 / #{total}"
      assert restored_html =~ "8.5 / 10"
    end

    test "renders ProgressLive in Spanish and shows corrupt_reset & migration banners safely", %{
      conn: conn
    } do
      {:ok, view, html} = live(conn, ~p"/progress?lang=es")
      assert html =~ "Progreso y repaso"

      # Corrupt reset notice with backup key
      corrupt_html =
        render_hook(view, "progress:loaded", %{
          "doc" => Progress.new("es"),
          "status" => "corrupt_reset",
          "backup_key" => "nol:progress:corrupt:1796849800000"
        })

      assert has_element?(view, "#progress-notice-banner")
      assert corrupt_html =~ "nol:progress:corrupt:1796849800000"

      # Dismiss banner
      view |> element("#dismiss-progress-notice") |> render_click()
      refute has_element?(view, "#progress-notice-banner")

      # Legacy v0 document migrated on server
      migrated_html =
        render_hook(view, "progress:loaded", %{
          "version" => 0,
          "scores" => %{"shortest-paths/ex-courier-dijkstra" => 1.0}
        })

      assert_push_event(view, "progress:replace", %{
        doc: %{
          "version" => 1,
          "exercises" => %{"shortest-paths/ex-courier-dijkstra" => %{"best" => 1.0}}
        }
      })

      assert has_element?(view, "#progress-notice-banner")
      assert migrated_html =~ "1 / #{total_static_exercises()}"
    end
  end

  describe "Progress event wiring across PracticeLive, TopicLive, HomeLive, and PracticeHubLive" do
    test "PracticeLive pushes progress:save on part check and why self-assessment", %{conn: conn} do
      {:ok, view, _html} =
        live(conn, ~p"/topics/shortest-paths/practice/ex-courier-dijkstra?lang=en")

      render_hook(view, "progress:loaded", %{"doc" => Progress.new("en"), "status" => "ok"})

      # Check part (b) shortest distance = 9
      view
      |> form("#part-form-b", %{"value" => "9"})
      |> render_submit(%{"elapsed_seconds" => "120"})

      assert_push_event(view, "progress:save", %{
        "exercises" => %{
          "shortest-paths/ex-courier-dijkstra" => %{
            "attempts" => 1,
            "seconds" => 120
          }
        }
      })

      # Rate the Why? question
      view
      |> form("#why-form", %{"why_text" => "Non-negative weights keep labels permanent."})
      |> render_submit()

      view |> element("#why-rate-partly") |> render_click()

      assert_push_event(view, "progress:save", %{
        "exercises" => %{
          "shortest-paths/ex-courier-dijkstra" => %{
            "why" => "partly"
          }
        }
      })
    end

    test "TopicLive pushes progress:save for notation drills and Leitner flashcard reviews", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, ~p"/topics/shortest-paths/notation?lang=en")
      render_hook(view, "progress:loaded", %{"doc" => Progress.new("en"), "status" => "ok"})

      # Answer the first notation drill option
      view |> element("#drill-option-0") |> render_click()
      assert_push_event(view, "progress:save", %{"notation" => notation_delta})
      assert map_size(notation_delta) == 1

      # Switch to Flashcards tab and grade card with "Got it"
      {:ok, fc_view, _html} = live(conn, ~p"/topics/shortest-paths/flashcards?lang=en")
      render_hook(fc_view, "progress:loaded", %{"doc" => Progress.new("en"), "status" => "ok"})

      fc_view |> element("#fc-grade-good") |> render_click()
      assert_push_event(fc_view, "progress:save", %{"flashcards" => fc_delta})
      [{_key, %{"box" => 1}}] = Map.to_list(fc_delta)
    end

    test "HomeLive displays Continue where you left off and per-topic solved count", %{conn: conn} do
      doc = sample_progress_doc()
      {:ok, view, _html} = live(conn, ~p"/?lang=en")

      refute has_element?(view, "#home-continue-card")

      html = render_hook(view, "progress:loaded", %{"doc" => doc, "status" => "ok"})

      assert has_element?(view, "#home-continue-card")
      assert html =~ "Continue where you left off"
      assert html =~ NetLab.Content.exercise!("shortest-paths", "ex-courier-dijkstra").title.en
      assert html =~ "1 of #{total_static_exercises()} exercises solved"
      assert has_element?(view, "#quick-action-weak-spots")
      assert has_element?(view, "#quick-action-due-cards")
    end

    test "PracticeHubLive orders weak spots first (?sort=weak) and filters real statuses", %{
      conn: conn
    } do
      doc = sample_progress_doc()
      {:ok, view, _html} = live(conn, ~p"/practice?topic=shortest-paths&sort=weak&lang=en")

      html = render_hook(view, "progress:loaded", %{"doc" => doc, "status" => "ok"})

      # Failed item (score 0.5) must appear before solved item (score 1.0)
      {failed_pos, _} = :binary.match(html, "hub-item-shortest-paths-ex-parcel-all-distances")
      {solved_pos, _} = :binary.match(html, "hub-item-shortest-paths-ex-courier-dijkstra")
      assert failed_pos < solved_pos

      # Filtering status = solved shows the solved exercise & solved generator
      view
      |> form("#practice-hub-filters", %{
        "topic" => "shortest-paths",
        "level" => "all",
        "type" => "all",
        "status" => "solved",
        "sort" => "weak"
      })
      |> render_change()

      assert has_element?(view, "#hub-item-shortest-paths-ex-courier-dijkstra")
      refute has_element?(view, "#hub-item-shortest-paths-ex-parcel-all-distances")
    end
  end
end
