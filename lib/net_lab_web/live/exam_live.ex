defmodule NetLabWeb.ExamLive do
  @moduledoc """
  Timed Exam Simulation LiveView (`/exam`, `docs/SPEC.md` §4.7, `docs/ROADMAP.md` F4).

  Three phases within one LiveView:
    * `:config` — choose problem count (default 10), ready topics (default all),
      total time (default 60 min or sum of expected minutes), and optional seed.
    * `:running` — seeded mix of level-2 static and generated problems across topics
      with global countdown, per-problem time budget indicator, problem navigation,
      zero hints/solutions, silent answer tracking, and `localStorage` reload recovery.
    * `:review` — silent grading breakdown on finish or time-up, per-problem timing,
      self-check rubric grading, direct links to full solutions, and automatic save
      into `nol:progress:v1["exams"]`.
  """
  use NetLabWeb, :live_view

  alias NetLab.{Content, Exam, Generators, Progress}
  alias NetLab.Content.Part
  import NetLabWeb.ExamLive.{ConfigView, ReviewView, RunningView}

  @impl true
  def mount(_params, _session, socket) do
    ready_topics = Content.topics()
    default_cfg = Exam.default_config(ready_topics)
    initial_seed = :rand.uniform(999_999)

    config = %{default_cfg | seed: initial_seed}

    socket =
      socket
      |> assign(:ready_topics, ready_topics)
      |> assign(:phase, :config)
      |> assign(:config, config)
      |> assign(:preview_exam, Exam.build_exam(config, ready_topics))
      |> assign(:active_saved_exam, nil)
      |> assign(:exam, nil)
      |> assign(:answers, %{})
      |> assign(:current_index, 0)
      |> assign(:remaining_seconds, 0)
      |> assign(:total_elapsed_seconds, 0)
      |> assign(:problem_seconds, %{})
      |> assign(:confirm_finish?, false)
      |> assign(:finish_reason, nil)
      |> assign(:graded, nil)
      |> assign(:exam_saved?, false)
      |> assign(:answers_touched?, false)

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    ready_topics = socket.assigns.ready_topics

    if params["run"] == "1" do
      config = Exam.parse_config(params, ready_topics)
      new_id = Exam.exam_id(config)
      already_loaded? = not is_nil(socket.assigns.exam) and socket.assigns.exam.id == new_id

      socket =
        if already_loaded? and socket.assigns.phase in [:running, :review] do
          assign(socket, :page_title, gettext("Exam simulation"))
        else
          exam = Exam.build_exam(config, ready_topics)

          socket
          |> assign(:phase, :running)
          |> assign(:config, config)
          |> assign(:exam, exam)
          |> assign(:answers, Exam.initial_answers(exam))
          |> assign(:current_index, 0)
          |> assign(:remaining_seconds, exam.total_seconds)
          |> assign(:total_elapsed_seconds, 0)
          |> assign(:problem_seconds, %{})
          |> assign(:confirm_finish?, false)
          |> assign(:finish_reason, nil)
          |> assign(:graded, nil)
          |> assign(:exam_saved?, false)
          |> assign(:answers_touched?, false)
          |> assign(:page_title, gettext("Exam simulation"))
        end

      {:noreply, socket}
    else
      config =
        if Map.has_key?(params, "n") or Map.has_key?(params, "topics") or
             Map.has_key?(params, "time") or Map.has_key?(params, "seed") do
          Exam.parse_config(params, ready_topics)
        else
          socket.assigns.config
        end

      socket =
        socket
        |> assign(:phase, :config)
        |> assign(:config, config)
        |> assign(:preview_exam, Exam.build_exam(config, ready_topics))
        |> assign(:exam, nil)
        |> assign(:confirm_finish?, false)
        |> assign(:graded, nil)
        |> assign(:page_title, gettext("Exam simulation"))

      {:noreply, socket}
    end
  end

  # ==========================================================================
  # Configuration Events
  # ==========================================================================

  @impl true
  def handle_event("config_change", params, socket) do
    config = parse_config_form(params, socket.assigns.config, socket.assigns.ready_topics)
    preview = Exam.build_exam(config, socket.assigns.ready_topics)

    {:noreply,
     socket
     |> assign(:config, config)
     |> assign(:preview_exam, preview)}
  end

  def handle_event("select_all_topics", _params, socket) do
    slugs = Enum.map(socket.assigns.ready_topics, & &1.slug)
    config = %{socket.assigns.config | topics: slugs, all_topics?: true}

    {:noreply,
     socket
     |> assign(:config, config)
     |> assign(:preview_exam, Exam.build_exam(config, socket.assigns.ready_topics))}
  end

  def handle_event("new_exam_seed", _params, socket) do
    next_seed = Generators.next_seed(socket.assigns.config.seed)
    config = %{socket.assigns.config | seed: next_seed}

    {:noreply,
     socket
     |> assign(:config, config)
     |> assign(:preview_exam, Exam.build_exam(config, socket.assigns.ready_topics))}
  end

  def handle_event("start_exam", params, socket) do
    config = parse_config_form(params, socket.assigns.config, socket.assigns.ready_topics)
    query = Exam.config_to_query(config, socket.assigns.locale, true) |> URI.encode_query()
    {:noreply, push_patch(socket, to: "/exam?#{query}")}
  end

  def handle_event("exam:active_found", params, socket) when is_map(params) do
    url = Map.get(params, "url")
    rem_s = parse_non_neg_int(Map.get(params, "remaining_seconds"), 0)

    if is_binary(url) and String.starts_with?(url, "/exam?") and rem_s > 0 do
      {:noreply,
       assign(socket, :active_saved_exam, %{
         exam_id: Map.get(params, "exam_id"),
         url: url,
         remaining_seconds: rem_s
       })}
    else
      {:noreply, socket}
    end
  end

  def handle_event("discard_active_exam", _params, socket) do
    exam_id =
      case socket.assigns.active_saved_exam do
        %{exam_id: id} -> id
        _ -> nil
      end

    socket =
      socket
      |> assign(:active_saved_exam, nil)
      |> then(fn s ->
        if connected?(s), do: push_event(s, "exam:clear_state", %{exam_id: exam_id}), else: s
      end)

    {:noreply, socket}
  end

  # ==========================================================================
  # Running Exam Events (Silent Checking, Navigation, Reload Recovery, Time-Up)
  # ==========================================================================

  def handle_event("exam:restore", payload, socket) when is_map(payload) do
    case socket.assigns.exam do
      %{id: exam_id} = exam when socket.assigns.phase == :running ->
        if Map.get(payload, "exam_id") == exam_id do
          restored_answers = Exam.restore_answers(exam, Map.get(payload, "answers"))
          max_idx = max(length(exam.problems) - 1, 0)
          idx = clamp_int(Map.get(payload, "current_index"), 0, max_idx, 0)

          rem_s =
            clamp_int(
              Map.get(payload, "remaining_seconds"),
              0,
              exam.total_seconds,
              exam.total_seconds
            )

          elapsed_s = parse_non_neg_int(Map.get(payload, "total_elapsed_seconds"), 0)

          prob_secs =
            parse_problem_seconds(Map.get(payload, "problem_seconds"), length(exam.problems))

          socket =
            socket
            |> assign(:answers, restored_answers)
            |> assign(:answers_touched?, true)
            |> assign(:current_index, idx)
            |> assign(:remaining_seconds, rem_s)
            |> assign(:total_elapsed_seconds, elapsed_s)
            |> assign(:problem_seconds, prob_secs)

          if rem_s <= 0 do
            {:noreply, finish_exam(socket, :time_up)}
          else
            {:noreply, socket}
          end
        else
          {:noreply, socket}
        end

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("exam_part_noop", _params, socket), do: {:noreply, socket}

  def handle_event("exam_part_change", %{"part_id" => part_id} = params, socket) do
    if socket.assigns.phase != :running or is_nil(socket.assigns.exam) do
      {:noreply, socket}
    else
      socket = sync_timings_from_params(socket, params)
      exam = socket.assigns.exam

      idx =
        clamp_int(
          params["problem_idx"],
          0,
          max(length(exam.problems) - 1, 0),
          socket.assigns.current_index
        )

      with prob when not is_nil(prob) <- Enum.at(exam.problems, idx),
           %Part{} = part <- Enum.find(prob.exercise.parts, &(&1.id == part_id)) do
        p_map = Map.get(socket.assigns.answers, idx, %{})
        current_part_state = Map.get(p_map, part.id, Exam.initial_part_state(part))
        updated_part_state = Exam.apply_part_params(part, current_part_state, params)

        updated_answers =
          Map.put(socket.assigns.answers, idx, Map.put(p_map, part.id, updated_part_state))

        socket =
          socket
          |> assign(:answers, updated_answers)
          |> assign(:answers_touched?, true)
          |> push_exam_sync_state()

        {:noreply, socket}
      else
        _ -> {:noreply, socket}
      end
    end
  end

  def handle_event("table_add_row", %{"part" => part_id}, socket) do
    {:noreply, update_current_table(socket, part_id, &Exam.add_table_rows(&1, &2, 1))}
  end

  def handle_event("table_add_3_rows", %{"part" => part_id}, socket) do
    {:noreply, update_current_table(socket, part_id, &Exam.add_table_rows(&1, &2, 3))}
  end

  def handle_event("table_remove_row", %{"part" => part_id}, socket) do
    {:noreply, update_current_table(socket, part_id, &Exam.remove_table_row(&1, &2, :last))}
  end

  def handle_event("table_delete_row", %{"part" => part_id, "row" => row_str}, socket) do
    case Integer.parse(to_string(row_str)) do
      {r_idx, ""} when r_idx >= 0 ->
        {:noreply, update_current_table(socket, part_id, &Exam.remove_table_row(&1, &2, r_idx))}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("select_problem", %{"index" => idx_str}, socket) do
    if socket.assigns.phase != :running or is_nil(socket.assigns.exam) do
      {:noreply, socket}
    else
      max_idx = max(length(socket.assigns.exam.problems) - 1, 0)
      idx = clamp_int(idx_str, 0, max_idx, socket.assigns.current_index)

      socket =
        socket
        |> assign(:current_index, idx)
        |> assign(:confirm_finish?, false)
        |> push_exam_sync_state()

      {:noreply, socket}
    end
  end

  def handle_event("prev_problem", _params, socket) do
    if socket.assigns.phase != :running or is_nil(socket.assigns.exam) do
      {:noreply, socket}
    else
      next_idx = max(socket.assigns.current_index - 1, 0)

      {:noreply,
       socket
       |> assign(:current_index, next_idx)
       |> assign(:confirm_finish?, false)
       |> push_exam_sync_state()}
    end
  end

  def handle_event("next_problem", _params, socket) do
    if socket.assigns.phase != :running or is_nil(socket.assigns.exam) do
      {:noreply, socket}
    else
      max_idx = max(length(socket.assigns.exam.problems) - 1, 0)
      next_idx = min(socket.assigns.current_index + 1, max_idx)

      {:noreply,
       socket
       |> assign(:current_index, next_idx)
       |> assign(:confirm_finish?, false)
       |> push_exam_sync_state()}
    end
  end

  def handle_event("request_finish", _params, socket) do
    if socket.assigns.phase != :running or is_nil(socket.assigns.exam) do
      {:noreply, socket}
    else
      {:noreply, assign(socket, :confirm_finish?, true)}
    end
  end

  def handle_event("cancel_finish", _params, socket) do
    {:noreply, assign(socket, :confirm_finish?, false)}
  end

  def handle_event("confirm_finish_exam", params, socket) do
    if socket.assigns.phase == :running and not is_nil(socket.assigns.exam) do
      socket = sync_timings_from_params(socket, params)
      {:noreply, finish_exam(socket, :submitted)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("exam_time_up", params, socket) when is_map(params) do
    if socket.assigns.phase == :running and not is_nil(socket.assigns.exam) do
      exam = socket.assigns.exam

      socket =
        if socket.assigns.answers_touched? do
          socket
        else
          case Map.get(params, "answers") do
            raw when is_map(raw) and map_size(raw) > 0 ->
              assign(socket, :answers, Exam.restore_answers(exam, raw))

            _ ->
              socket
          end
        end

      elapsed =
        parse_non_neg_int(Map.get(params, "total_elapsed_seconds"), exam.total_seconds)

      prob_secs =
        case Map.get(params, "problem_seconds") do
          m when is_map(m) -> parse_problem_seconds(m, length(exam.problems))
          _ -> socket.assigns.problem_seconds
        end

      merged_prob_secs =
        Map.merge(socket.assigns.problem_seconds, prob_secs, fn _k, v1, v2 -> max(v1, v2) end)

      socket =
        socket
        |> assign(:remaining_seconds, 0)
        |> assign(:total_elapsed_seconds, max(elapsed, socket.assigns.total_elapsed_seconds))
        |> assign(:problem_seconds, merged_prob_secs)

      {:noreply, finish_exam(socket, :time_up)}
    else
      {:noreply, socket}
    end
  end

  # ==========================================================================
  # Review Screen Self-Check Rubric Updates
  # ==========================================================================

  def handle_event(
        "review_rubric_change",
        %{"problem_idx" => p_idx_str, "part_id" => part_id} = params,
        socket
      ) do
    if socket.assigns.phase != :review or is_nil(socket.assigns.exam) do
      {:noreply, socket}
    else
      exam = socket.assigns.exam
      idx = clamp_int(p_idx_str, 0, max(length(exam.problems) - 1, 0), -1)

      with true <- idx >= 0,
           prob when not is_nil(prob) <- Enum.at(exam.problems, idx),
           %Part{answer: %{kind: :self_check}} = part <-
             Enum.find(prob.exercise.parts, &(&1.id == part_id)) do
        p_map = Map.get(socket.assigns.answers, idx, %{})
        current = Map.get(p_map, part.id, Exam.initial_part_state(part))

        updated_part =
          Exam.apply_part_params(part, current, Map.put(params, "rubric_present", "1"))

        updated_answers =
          Map.put(socket.assigns.answers, idx, Map.put(p_map, part.id, updated_part))

        graded = Exam.grade_exam(exam, updated_answers, socket.assigns.problem_seconds)

        # Update the just-recorded exam entry in progress["exams"] in place (no duplicate row)
        socket =
          socket
          |> assign(:answers, updated_answers)
          |> assign(:graded, graded)
          |> update_latest_exam_score(graded.total_score)

        {:noreply, socket}
      else
        _ -> {:noreply, socket}
      end
    end
  end

  def handle_event("retry_same_exam", _params, socket) do
    case socket.assigns.exam do
      nil ->
        {:noreply, push_patch(socket, to: ~p"/exam?lang=#{socket.assigns.locale}")}

      exam ->
        fresh_exam = Exam.build_exam(exam.config, socket.assigns.ready_topics)

        socket =
          socket
          |> assign(:phase, :running)
          |> assign(:exam, fresh_exam)
          |> assign(:answers, Exam.initial_answers(fresh_exam))
          |> assign(:current_index, 0)
          |> assign(:remaining_seconds, fresh_exam.total_seconds)
          |> assign(:total_elapsed_seconds, 0)
          |> assign(:problem_seconds, %{})
          |> assign(:confirm_finish?, false)
          |> assign(:finish_reason, nil)
          |> assign(:graded, nil)
          |> assign(:exam_saved?, false)
          |> assign(:answers_touched?, false)
          |> then(fn s ->
            if connected?(s),
              do: push_event(s, "exam:reset_state", %{exam_id: fresh_exam.id}),
              else: s
          end)

        {:noreply, socket}
    end
  end

  # ==========================================================================
  # Internal Helpers
  # ==========================================================================

  defp finish_exam(socket, reason) do
    exam = socket.assigns.exam
    graded = Exam.grade_exam(exam, socket.assigns.answers, socket.assigns.problem_seconds)

    total_secs =
      cond do
        socket.assigns.total_elapsed_seconds > 0 ->
          socket.assigns.total_elapsed_seconds

        reason == :time_up ->
          exam.total_seconds

        true ->
          socket.assigns.problem_seconds |> Map.values() |> Enum.sum()
      end

    {updated_progress, delta} =
      if socket.assigns.exam_saved? do
        {socket.assigns.progress, %{}}
      else
        Progress.record_exam(socket.assigns.progress, %{
          date: Date.utc_today(),
          problems: graded.problem_count,
          score: graded.total_score,
          seconds: total_secs
        })
      end

    socket =
      socket
      |> assign(:phase, :review)
      |> assign(:confirm_finish?, false)
      |> assign(:finish_reason, reason)
      |> assign(:total_elapsed_seconds, total_secs)
      |> assign(:graded, graded)
      |> assign(:progress, updated_progress)
      |> assign(:exam_saved?, true)

    socket =
      if connected?(socket) do
        socket =
          if delta != %{}, do: push_event(socket, "progress:save", delta), else: socket

        push_event(socket, "exam:clear_state", %{exam_id: exam.id})
      else
        socket
      end

    socket
  end

  defp update_latest_exam_score(socket, new_score) do
    case Map.get(socket.assigns.progress, "exams", []) do
      [latest | rest] when is_map(latest) ->
        updated_latest = Map.put(latest, "score", Float.round(new_score * 1.0, 4))
        updated_exams = [updated_latest | rest]
        updated_progress = Map.put(socket.assigns.progress, "exams", updated_exams)

        socket
        |> assign(:progress, updated_progress)
        |> then(fn s ->
          if connected?(s),
            do: push_event(s, "progress:save", %{"exams" => updated_exams}),
            else: s
        end)

      _ ->
        socket
    end
  end

  defp update_current_table(socket, part_id, fun) do
    if socket.assigns.phase != :running or is_nil(socket.assigns.exam) do
      socket
    else
      idx = socket.assigns.current_index
      prob = Enum.at(socket.assigns.exam.problems, idx)

      with true <- not is_nil(prob),
           %Part{answer: %{kind: :table}} = part <-
             Enum.find(prob.exercise.parts, &(&1.id == part_id)) do
        p_map = Map.get(socket.assigns.answers, idx, %{})
        current = Map.get(p_map, part.id, Exam.initial_part_state(part))
        updated = fun.(part, current)
        updated_answers = Map.put(socket.assigns.answers, idx, Map.put(p_map, part.id, updated))

        socket
        |> assign(:answers, updated_answers)
        |> assign(:answers_touched?, true)
        |> push_exam_sync_state()
      else
        _ -> socket
      end
    end
  end

  defp push_exam_sync_state(socket) do
    if connected?(socket) and socket.assigns.phase == :running and not is_nil(socket.assigns.exam) do
      exam = socket.assigns.exam

      push_event(socket, "exam:sync_state", %{
        exam_id: exam.id,
        current_index: socket.assigns.current_index,
        answers: Exam.serialize_answers(exam, socket.assigns.answers)
      })
    else
      socket
    end
  end

  defp sync_timings_from_params(socket, params) do
    total_elapsed =
      parse_non_neg_int(
        Map.get(params, "total_elapsed_seconds"),
        socket.assigns.total_elapsed_seconds
      )

    total_problems =
      if socket.assigns.exam, do: length(socket.assigns.exam.problems), else: 0

    decoded_prob_secs =
      case Map.get(params, "problem_seconds_json") do
        raw when is_binary(raw) and raw != "" ->
          case Jason.decode(raw) do
            {:ok, map} when is_map(map) -> parse_problem_seconds(map, total_problems)
            _ -> %{}
          end

        _ ->
          %{}
      end

    merged_prob_secs =
      Map.merge(socket.assigns.problem_seconds, decoded_prob_secs, fn _k, v1, v2 ->
        max(v1, v2)
      end)

    prob_elapsed =
      parse_non_neg_int(
        Map.get(params, "problem_elapsed_seconds"),
        Map.get(merged_prob_secs, socket.assigns.current_index, 0)
      )

    prob_secs =
      Map.put(
        merged_prob_secs,
        socket.assigns.current_index,
        max(
          prob_elapsed,
          Map.get(merged_prob_secs, socket.assigns.current_index, 0)
        )
      )

    socket
    |> assign(:total_elapsed_seconds, max(total_elapsed, socket.assigns.total_elapsed_seconds))
    |> assign(:problem_seconds, prob_secs)
  end

  defp parse_config_form(params, current_config, ready_topics) do
    merged = %{
      "count" => Map.get(params, "count", current_config.count),
      "time_mode" => Map.get(params, "time_mode", Atom.to_string(current_config.time_mode)),
      "minutes" => Map.get(params, "minutes", current_config.minutes),
      "seed" => Map.get(params, "seed", current_config.seed),
      "topics" =>
        if Map.has_key?(params, "topics_present") do
          Map.get(params, "topics", %{})
        else
          current_config.topics
        end
    }

    Exam.parse_config(merged, ready_topics)
  end

  defp parse_problem_seconds(map, total_problems) when is_map(map) do
    Enum.reduce(map, %{}, fn {k, v}, acc ->
      case Integer.parse(to_string(k)) do
        {idx, ""} when idx >= 0 and idx < total_problems ->
          Map.put(acc, idx, parse_non_neg_int(v, 0))

        _ ->
          acc
      end
    end)
  end

  defp parse_problem_seconds(_, _), do: %{}

  defp parse_non_neg_int(n, _fb) when is_integer(n) and n >= 0, do: n
  defp parse_non_neg_int(n, _fb) when is_float(n) and n >= 0, do: trunc(n)

  defp parse_non_neg_int(s, fb) when is_binary(s) do
    case Integer.parse(String.trim(s)) do
      {n, ""} when n >= 0 -> n
      _ -> fb
    end
  end

  defp parse_non_neg_int(_, fb), do: fb

  defp clamp_int(val, lo, hi, fb) do
    case val do
      n when is_integer(n) ->
        min(max(n, lo), hi)

      s when is_binary(s) ->
        case Integer.parse(String.trim(s)) do
          {n, ""} -> min(max(n, lo), hi)
          _ -> fb
        end

      _ ->
        fb
    end
  end

  # ==========================================================================
  # Render
  # ==========================================================================

  @impl true
  def render(assigns) do
    current_problem =
      if assigns.exam do
        Enum.at(assigns.exam.problems, assigns.current_index)
      else
        nil
      end

    answered_count =
      if assigns.exam do
        Enum.count(assigns.exam.problems, fn p ->
          Exam.problem_answered?(p, Map.get(assigns.answers, p.index, %{}))
        end)
      else
        0
      end

    assigns =
      assigns
      |> assign(:current_problem, current_problem)
      |> assign(:answered_count, answered_count)

    ~H"""
    <Layouts.app
      flash={@flash}
      locale={@locale}
      current_path={@current_path}
      progress_notice={@progress_notice}
    >
      <div
        id="exam-session-root"
        phx-hook="ExamSession"
        data-exam-mode={Atom.to_string(@phase)}
        data-exam-id={if(@exam, do: @exam.id, else: "")}
        data-total-seconds={if(@exam, do: @exam.total_seconds, else: 3600)}
        data-current-index={@current_index}
        data-problem-budget-seconds={
          if(@current_problem, do: max(@current_problem.exercise.minutes || 5, 1) * 60, else: 360)
        }
        class="space-y-8"
      >
        <%= case @phase do %>
          <% :config -> %>
            <.config_view
              ready_topics={@ready_topics}
              config={@config}
              preview_exam={@preview_exam}
              active_saved_exam={@active_saved_exam}
              locale={@locale}
            />
          <% :running -> %>
            <.running_view
              exam={@exam}
              current_problem={@current_problem}
              current_index={@current_index}
              answers={@answers}
              answered_count={@answered_count}
              remaining_seconds={@remaining_seconds}
              total_elapsed_seconds={@total_elapsed_seconds}
              problem_seconds={@problem_seconds}
              confirm_finish?={@confirm_finish?}
              locale={@locale}
            />
          <% :review -> %>
            <.review_view
              exam={@exam}
              graded={@graded}
              answers={@answers}
              finish_reason={@finish_reason}
              total_elapsed_seconds={@total_elapsed_seconds}
              locale={@locale}
            />
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
