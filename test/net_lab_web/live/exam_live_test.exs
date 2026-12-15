defmodule NetLabWeb.ExamLiveTest do
  use NetLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias NetLab.{Exam, Progress}

  defp fill_correct_part_params(part) do
    case part.answer.kind do
      :number ->
        %{"value" => to_string(part.answer.value)}

      :choice ->
        %{"value" => to_string(part.answer.value)}

      :multi_choice ->
        vals = Map.new(part.answer.value, fn v -> {to_string(v), "true"} end)
        %{"multi_present" => "1", "values" => vals}

      :sequence ->
        %{"value" => Enum.join(part.answer.value, " ")}

      :set ->
        %{"value" => Enum.join(part.answer.value, " ")}

      :table ->
        grid =
          part.answer.value
          |> Enum.with_index()
          |> Map.new(fn {row, r_idx} ->
            row_map =
              row
              |> Enum.with_index()
              |> Map.new(fn {cell, c_idx} -> {Integer.to_string(c_idx), to_string(cell)} end)

            {Integer.to_string(r_idx), row_map}
          end)

        %{"table" => grid}

      :matrix ->
        grid =
          part.answer.value
          |> Enum.with_index()
          |> Map.new(fn {row, r_idx} ->
            row_map =
              row
              |> Enum.with_index()
              |> Map.new(fn {cell, c_idx} -> {Integer.to_string(c_idx), to_string(cell)} end)

            {Integer.to_string(r_idx), row_map}
          end)

        %{"matrix" => grid}

      :self_check ->
        %{"notes" => "Sets, variables, objective, and constraints written on paper."}
    end
  end

  defp submit_correct_answer_for_problem(view, exam, prob_idx) do
    prob = Enum.at(exam.problems, prob_idx)

    for part <- prob.exercise.parts do
      # Ensure table has enough rows when expected > 3
      if part.answer.kind == :table do
        needed_extra = max(0, length(part.answer.value) - 3)

        for _ <- 1..needed_extra//1 do
          view |> element("#add-row-exam-#{prob_idx}-#{part.id}") |> render_click()
        end
      end

      params =
        fill_correct_part_params(part)
        |> Map.put("part_id", part.id)
        |> Map.put("problem_idx", Integer.to_string(prob_idx))

      render_change(view, "exam_part_change", params)
    end
  end

  describe "ExamLive configuration and full 10-problem / 60-minute simulation" do
    test "configures, runs a 10-problem 60-min exam with zero hints/solutions, finishes, reviews, and saves exam history",
         %{conn: conn} do
      {:ok, view, html} = live(conn, ~p"/exam?lang=en")

      assert html =~ "Exam simulation"

      assert has_element?(
               view,
               "#exam-session-root[phx-hook='ExamSession'][data-exam-mode='config']"
             )

      assert has_element?(view, "#preview-problem-count", "10")
      assert has_element?(view, "#preview-total-minutes", "60 min")

      # Switch to auto time mode (sum of expected minutes), then back to fixed 60 with seed 42
      view
      |> form("#exam-config-form", %{"count" => "10", "time_mode" => "auto", "seed" => "42"})
      |> render_change()

      view
      |> form("#exam-config-form", %{
        "count" => "10",
        "time_mode" => "fixed",
        "minutes" => "60",
        "seed" => "42"
      })
      |> render_submit()

      assert_patch(view, "/exam?run=1&n=10&topics=all&time=60&seed=42&lang=en")

      running_html = render(view)
      assert has_element?(view, "#exam-running-screen")
      assert has_element?(view, "#exam-countdown-display", "01:00:00")
      assert has_element?(view, "#exam-problem-budget")
      assert has_element?(view, "#exam-nav-btn-0")
      assert has_element?(view, "#exam-nav-btn-9")

      # Strictly NO hints, NO check buttons, NO solutions while running
      refute has_element?(view, "[id^='hint-btn-']")
      refute has_element?(view, "[id^='check-btn-']")
      refute has_element?(view, "[id^='solution-']")
      refute running_html =~ "Answer and key idea"

      # Hydrate browser progress before finishing
      render_hook(view, "progress:loaded", %{"doc" => Progress.new("en"), "status" => "ok"})

      # Answer problem 0 accurately
      config =
        Exam.parse_config(%{"n" => "10", "topics" => "all", "time" => "60", "seed" => "42"})

      exam = Exam.build_exam(config)
      submit_correct_answer_for_problem(view, exam, 0)

      assert_push_event(view, "exam:sync_state", %{exam_id: exam_id, current_index: 0, answers: _})

      assert exam_id == exam.id
      assert has_element?(view, "#exam-nav-btn-0[data-answered='true']")

      # Navigate to problem 1 and back to problem 0
      view |> element("#exam-next-btn") |> render_click()
      assert has_element?(view, "#exam-problem-sheet-1")
      view |> element("#exam-prev-btn") |> render_click()
      assert has_element?(view, "#exam-problem-sheet-0")

      # Finish exam with confirmation
      view |> element("#btn-finish-exam") |> render_click()
      assert has_element?(view, "#exam-finish-confirm")

      review_html =
        view
        |> form("#exam-finish-form")
        |> render_submit(%{
          "total_elapsed_seconds" => "1540",
          "problem_elapsed_seconds" => "210",
          "problem_seconds_json" => Jason.encode!(%{"0" => 210, "1" => 345, "2" => 95})
        })

      assert has_element?(view, "#exam-review-screen")
      assert review_html =~ "Exam simulation completed"
      assert has_element?(view, "#review-solution-link-0")
      assert has_element?(view, "#review-solution-link-9")
      # Per-problem time from earlier problems is preserved on review
      assert has_element?(view, "#exam-review-problem-1", "5m 45s")
      assert has_element?(view, "#exam-review-problem-2", "1m 35s")

      # Every DOM id across all 10 rendered review problems must be strictly unique
      dom_ids =
        Regex.scan(~r/\bid="([^"]+)"/, review_html)
        |> Enum.map(fn [_, id] -> id end)

      assert length(dom_ids) == length(Enum.uniq(dom_ids))

      # Saved to nol:progress:v1["exams"] and active exam cleared
      assert_push_event(view, "progress:save", %{
        "exams" => [%{"problems" => 10, "seconds" => 1540} = saved_exam]
      })

      assert saved_exam["score"] >= 0.0
      assert_push_event(view, "exam:clear_state", %{exam_id: ^exam_id})

      # Saved exam appears in ProgressLive exam history
      {:ok, prog_view, _} = live(conn, ~p"/progress?lang=en")

      prog_html =
        render_hook(prog_view, "progress:loaded", %{
          "doc" => Map.put(Progress.new("en"), "exams", [saved_exam]),
          "status" => "ok"
        })

      assert has_element?(prog_view, "#exam-history-table")
      assert prog_html =~ "25m 40s"
    end

    test "time-up ends the exam automatically and saves partial results", %{conn: conn} do
      url = "/exam?run=1&n=4&topics=shortest-paths&time=20&seed=5&lang=en"
      {:ok, view, _html} = live(conn, url)
      render_hook(view, "progress:loaded", %{"doc" => Progress.new("en"), "status" => "ok"})

      config =
        Exam.parse_config(%{
          "n" => "4",
          "topics" => "shortest-paths",
          "time" => "20",
          "seed" => "5"
        })

      exam = Exam.build_exam(config)

      # Answer only problem 0 before time runs out
      submit_correct_answer_for_problem(view, exam, 0)

      # Trigger client countdown expiry
      review_html =
        render_hook(view, "exam_time_up", %{
          "remaining_seconds" => 0,
          "total_elapsed_seconds" => 1200,
          "problem_seconds" => %{"0" => 320, "1" => 880}
        })

      assert has_element?(view, "#exam-review-screen")
      assert review_html =~ "Time expired"
      assert has_element?(view, "#exam-review-problem-0")
      assert has_element?(view, "#exam-review-problem-3")

      assert_push_event(view, "progress:save", %{
        "exams" => [%{"problems" => 4, "seconds" => 1200, "score" => score}]
      })

      assert score == 1.0
      assert_push_event(view, "exam:clear_state", %{})
    end

    test "reloading during a running exam restores answers, current problem, and remaining countdown from localStorage",
         %{conn: conn} do
      url = "/exam?run=1&n=4&topics=shortest-paths&time=30&seed=9&lang=en"

      config =
        Exam.parse_config(%{
          "n" => "4",
          "topics" => "shortest-paths",
          "time" => "30",
          "seed" => "9"
        })

      exam = Exam.build_exam(config)

      # 1. Start exam, fill problem 0, navigate to problem 2
      {:ok, view1, _html} = live(conn, url)
      submit_correct_answer_for_problem(view1, exam, 0)
      view1 |> element("#exam-nav-btn-2") |> render_click()

      assert_push_event(view1, "exam:sync_state", %{
        exam_id: exam_id,
        current_index: 2,
        answers: serialized_answers
      })

      # 2. Simulate full browser reload: mount a brand new LiveView process for the same URL
      {:ok, view2, _html} = live(conn, url)
      assert has_element?(view2, "#exam-problem-sheet-0")

      # 3. ExamSession hook restores localStorage payload on connect
      restored_html =
        render_hook(view2, "exam:restore", %{
          "exam_id" => exam_id,
          "current_index" => 2,
          "remaining_seconds" => 1350,
          "total_elapsed_seconds" => 450,
          "problem_seconds" => %{"0" => 240, "2" => 210},
          "answers" => serialized_answers
        })

      assert has_element?(view2, "#exam-problem-sheet-2")
      assert has_element?(view2, "#exam-countdown-display", "22:30")
      assert has_element?(view2, "#exam-nav-btn-0[data-answered='true']")
      assert restored_html =~ "Problem 3 / 4"

      # 4. Finish after reload and confirm problem 0's restored answer still scores 1.0
      view2 |> element("#btn-finish-exam") |> render_click()

      view2
      |> form("#exam-finish-form")
      |> render_submit(%{"total_elapsed_seconds" => "460", "problem_elapsed_seconds" => "220"})

      assert_push_event(view2, "progress:save", %{
        "exams" => [%{"problems" => 4, "score" => score, "seconds" => 460}]
      })

      assert score == 1.0
    end

    test "renders exam configuration, resume banner, running exam, and review cleanly in Spanish",
         %{
           conn: conn
         } do
      {:ok, view, html} = live(conn, ~p"/exam?lang=es")
      assert html =~ "Simulacro de examen"
      assert html =~ "Iniciar simulacro de examen"

      # Simulate active exam discovered in localStorage on config screen
      banner_html =
        render_hook(view, "exam:active_found", %{
          "exam_id" => "exam-v1-test",
          "url" => "/exam?run=1&n=6&topics=all&time=30&seed=1&lang=es",
          "remaining_seconds" => 900
        })

      assert has_element?(view, "#exam-resume-banner")
      assert banner_html =~ "15:00"

      # Discard active exam clears banner
      view |> element("#btn-discard-saved-exam") |> render_click()
      refute has_element?(view, "#exam-resume-banner")
      assert_push_event(view, "exam:clear_state", %{exam_id: "exam-v1-test"})

      # Spanish running screen
      {:ok, run_es, run_html} =
        live(conn, "/exam?run=1&n=4&topics=shortest-paths&time=20&seed=1&lang=es")

      assert run_html =~ "Tiempo restante"
      assert has_element?(run_es, "#btn-finish-exam")
    end

    test "updates self-check rubric score in place without duplicating exam rows and resets cleanly on retry",
         %{conn: conn} do
      url = "/exam?run=1&n=3&topics=modelling-fundamentals&time=25&seed=1&lang=en"
      {:ok, view, _html} = live(conn, url)

      existing_exam = %{
        "date" => "2026-01-01",
        "problems" => 10,
        "score" => 7.5,
        "seconds" => 3000
      }

      render_hook(view, "progress:loaded", %{
        "doc" => Map.put(Progress.new("en"), "exams", [existing_exam]),
        "status" => "ok"
      })

      config =
        Exam.parse_config(%{
          "n" => "3",
          "topics" => "modelling-fundamentals",
          "time" => "25",
          "seed" => "1"
        })

      exam = Exam.build_exam(config)

      # Finish immediately to reach review screen with self-check problems
      view |> element("#btn-finish-exam") |> render_click()

      review_html =
        view
        |> form("#exam-finish-form")
        |> render_submit(%{"total_elapsed_seconds" => "600", "problem_elapsed_seconds" => "200"})

      assert has_element?(view, "#exam-review-screen")
      assert has_element?(view, "#review-self-check-pending")
      assert review_html =~ "pending self-check"

      # Initial finish appends exactly 1 new exam row (total 2)
      assert_push_event(view, "progress:save", %{
        "exams" => [%{"problems" => 3, "score" => initial_score}, ^existing_exam]
      })

      assert initial_score == 0.0

      # Find first self_check problem and tick all its rubric items
      sc_prob =
        Enum.find(exam.problems, fn p ->
          Enum.any?(p.exercise.parts, &(&1.answer.kind == :self_check))
        end)

      assert sc_prob
      sc_part = Enum.find(sc_prob.exercise.parts, &(&1.answer.kind == :self_check))

      rubric_params =
        sc_part.answer.rubric
        |> Enum.with_index()
        |> Map.new(fn {_item, idx} -> {Integer.to_string(idx), "true"} end)

      view
      |> form("#review-rubric-form-#{sc_prob.index}-#{sc_part.id}")
      |> render_change(%{"rubric" => rubric_params})

      # Score is updated in place without adding a 3rd row
      assert_push_event(view, "progress:save", %{
        "exams" => [%{"problems" => 3, "score" => updated_score}, ^existing_exam]
      })

      assert updated_score > 0.0

      # Retrying the same seed pushes exam:reset_state (so client restarts timer instead of stopping it)
      view |> element("#btn-retry-same-exam") |> render_click()
      assert has_element?(view, "#exam-running-screen")
      assert_push_event(view, "exam:reset_state", %{exam_id: exam_id})
      assert exam_id == exam.id
    end

    test "time-up preserves newer live server answers instead of overwriting with stale client snapshot",
         %{conn: conn} do
      url = "/exam?run=1&n=4&topics=shortest-paths&time=20&seed=5&lang=en"
      {:ok, view, _html} = live(conn, url)
      render_hook(view, "progress:loaded", %{"doc" => Progress.new("en"), "status" => "ok"})

      config =
        Exam.parse_config(%{
          "n" => "4",
          "topics" => "shortest-paths",
          "time" => "20",
          "seed" => "5"
        })

      exam = Exam.build_exam(config)
      submit_correct_answer_for_problem(view, exam, 0)

      # Client fires time-up with an older snapshot where problem 0 was still empty
      render_hook(view, "exam_time_up", %{
        "remaining_seconds" => 0,
        "total_elapsed_seconds" => 1200,
        "problem_seconds" => %{"0" => 300},
        "answers" => %{"0" => %{"a" => %{"value" => ""}}}
      })

      assert_push_event(view, "progress:save", %{
        "exams" => [%{"problems" => 4, "score" => 1.0}]
      })
    end
  end
end
