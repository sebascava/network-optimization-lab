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

  defp format_clock(total_seconds) when is_integer(total_seconds) do
    safe = max(total_seconds, 0)
    hrs = div(safe, 3600)
    mins = div(rem(safe, 3600), 60)
    secs = rem(safe, 60)

    if hrs > 0 do
      "#{pad2(hrs)}:#{pad2(mins)}:#{pad2(secs)}"
    else
      "#{pad2(mins)}:#{pad2(secs)}"
    end
  end

  defp format_clock(_), do: "00:00"

  defp pad2(n), do: n |> Integer.to_string() |> String.pad_leading(2, "0")

  defp format_duration(seconds) when is_integer(seconds) and seconds > 0 do
    mins = div(seconds, 60)
    rem_s = rem(seconds, 60)

    cond do
      mins >= 60 -> "#{div(mins, 60)}h #{rem(mins, 60)}m"
      mins > 0 and rem_s > 0 -> "#{mins}m #{rem_s}s"
      mins > 0 -> "#{mins}m"
      true -> "#{rem_s}s"
    end
  end

  defp format_duration(_), do: "0m"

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

  # ==========================================================================
  # Phase 1: Configuration View
  # ==========================================================================

  defp config_view(assigns) do
    selected_set = MapSet.new(assigns.config.topics)
    assigns = assign(assigns, :selected_set, selected_set)

    ~H"""
    <div id="exam-config-screen" class="space-y-8">
      <header class="space-y-2">
        <p class="text-xs font-semibold tracking-wider text-teal-700 uppercase dark:text-teal-400">
          {gettext("Timed Exam Simulation")}
        </p>
        <h1 class="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl dark:text-white">
          {gettext("Exam simulation")}
        </h1>
        <p class="max-w-2xl text-sm text-slate-600 dark:text-slate-300">
          {gettext(
            "Practise under real exam conditions: mixed level-2 and generated problems across topics, one global countdown, per-problem time budgets, and no hints or solutions until you finish."
          )}
        </p>
      </header>

      <!-- Resume In-Progress Exam Banner -->
      <div
        :if={@active_saved_exam}
        id="exam-resume-banner"
        class="flex flex-wrap items-center justify-between gap-4 rounded-2xl border border-amber-300/80 border-l-4 border-l-amber-600 bg-amber-50/80 p-5 dark:border-amber-800/70 dark:border-l-amber-500 dark:bg-amber-950/35"
      >
        <div class="space-y-1">
          <p class="text-xs font-bold tracking-wider text-amber-900 uppercase dark:text-amber-300">
            {gettext("Exam in progress")}
          </p>
          <p class="text-sm font-medium text-amber-950 dark:text-amber-100">
            {gettext("You have an unfinished simulation with %{time} remaining.",
              time: format_clock(@active_saved_exam.remaining_seconds)
            )}
          </p>
        </div>
        <div class="flex flex-wrap items-center gap-2">
          <.link
            id="btn-resume-saved-exam"
            navigate={@active_saved_exam.url}
            class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 dark:bg-teal-600"
          >
            <span>{gettext("Resume exam")}</span>
            <.icon name="hero-arrow-right-micro" class="size-4" />
          </.link>
          <button
            id="btn-discard-saved-exam"
            type="button"
            phx-click="discard_active_exam"
            class="inline-flex items-center gap-1 rounded-lg border border-amber-400 bg-white px-3 py-2 text-xs font-semibold text-amber-900 transition hover:bg-amber-100 dark:border-amber-700 dark:bg-slate-900 dark:text-amber-200"
          >
            {gettext("Discard")}
          </button>
        </div>
      </div>

      <form
        id="exam-config-form"
        phx-change="config_change"
        phx-submit="start_exam"
        class="grid gap-6 lg:grid-cols-[1.35fr_1fr] lg:items-start"
      >
        <!-- Left Column: Settings -->
        <div class="space-y-6 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-7 dark:border-slate-800 dark:bg-slate-900">
          <!-- Problem Count & Seed -->
          <div class="grid gap-4 sm:grid-cols-2">
            <div>
              <label
                for="exam-count-input"
                class="mb-1.5 block text-xs font-semibold tracking-wide text-slate-700 uppercase dark:text-slate-300"
              >
                {gettext("Number of problems")}
              </label>
              <input
                id="exam-count-input"
                type="number"
                name="count"
                min="1"
                max="15"
                value={@config.count}
                class="nol-input nol-mono w-full"
              />
              <p class="mt-1 text-xs text-slate-500 dark:text-slate-400">
                {gettext("Default: 10 problems (max 15)")}
              </p>
            </div>

            <div>
              <label
                for="exam-seed-input"
                class="mb-1.5 block text-xs font-semibold tracking-wide text-slate-700 uppercase dark:text-slate-300"
              >
                {gettext("Exam seed")}
              </label>
              <div class="flex items-center gap-2">
                <input
                  id="exam-seed-input"
                  type="number"
                  name="seed"
                  min="1"
                  max="999999999"
                  value={@config.seed}
                  class="nol-input nol-mono flex-1"
                />
                <button
                  id="btn-new-exam-seed"
                  type="button"
                  phx-click="new_exam_seed"
                  title={gettext("Generate a fresh random seed")}
                  class="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-3 py-2 text-xs font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200"
                >
                  <.icon name="hero-arrow-path-micro" class="size-4" />
                  <span>{gettext("New")}</span>
                </button>
              </div>
              <p class="mt-1 text-xs text-slate-500 dark:text-slate-400">
                {gettext("Same seed and settings reproduce the exact same exam URL.")}
              </p>
            </div>
          </div>

          <!-- Total Time Configuration -->
          <fieldset class="space-y-3 border-t border-slate-100 pt-5 dark:border-slate-800">
            <legend class="text-xs font-semibold tracking-wide text-slate-700 uppercase dark:text-slate-300">
              {gettext("Total exam duration")}
            </legend>

            <div class="grid gap-3 sm:grid-cols-2">
              <label
                for="time-mode-fixed"
                class={[
                  "flex cursor-pointer items-start gap-3 rounded-xl border p-3.5 transition",
                  if(@config.time_mode == :fixed,
                    do: "border-teal-500 bg-teal-50/50 dark:border-teal-500 dark:bg-teal-950/30",
                    else: "border-slate-200 bg-white dark:border-slate-800 dark:bg-slate-900"
                  )
                ]}
              >
                <input
                  id="time-mode-fixed"
                  type="radio"
                  name="time_mode"
                  value="fixed"
                  checked={@config.time_mode == :fixed}
                  class="mt-1 size-4 text-teal-700 focus:ring-teal-600"
                />
                <div class="flex-1 space-y-2">
                  <span class="block text-sm font-semibold text-slate-900 dark:text-slate-100">
                    {gettext("Fixed duration")}
                  </span>
                  <div class="flex items-center gap-2">
                    <input
                      id="exam-minutes-input"
                      type="number"
                      name="minutes"
                      min="5"
                      max="180"
                      value={@config.minutes}
                      aria-label={gettext("Minutes")}
                      class="nol-input nol-mono w-24 py-1 text-sm"
                    />
                    <span class="text-xs text-slate-600 dark:text-slate-400">
                      {gettext("minutes")}
                    </span>
                  </div>
                </div>
              </label>

              <label
                for="time-mode-auto"
                class={[
                  "flex cursor-pointer items-start gap-3 rounded-xl border p-3.5 transition",
                  if(@config.time_mode == :auto,
                    do: "border-teal-500 bg-teal-50/50 dark:border-teal-500 dark:bg-teal-950/30",
                    else: "border-slate-200 bg-white dark:border-slate-800 dark:bg-slate-900"
                  )
                ]}
              >
                <input
                  id="time-mode-auto"
                  type="radio"
                  name="time_mode"
                  value="auto"
                  checked={@config.time_mode == :auto}
                  class="mt-1 size-4 text-teal-700 focus:ring-teal-600"
                />
                <div class="space-y-1">
                  <span class="block text-sm font-semibold text-slate-900 dark:text-slate-100">
                    {gettext("Sum of expected minutes")}
                  </span>
                  <p class="nol-tabular text-xs text-slate-600 dark:text-slate-400">
                    {gettext("Currently %{min} min for this selection",
                      min: @preview_exam.expected_minutes_sum
                    )}
                  </p>
                </div>
              </label>
            </div>
          </fieldset>

          <!-- Topic Selection -->
          <fieldset class="space-y-3 border-t border-slate-100 pt-5 dark:border-slate-800">
            <div class="flex items-center justify-between gap-2">
              <legend class="text-xs font-semibold tracking-wide text-slate-700 uppercase dark:text-slate-300">
                {gettext("Included topics")}
              </legend>
              <button
                type="button"
                id="btn-select-all-topics"
                phx-click="select_all_topics"
                class="text-xs font-semibold text-teal-700 hover:underline dark:text-teal-400"
              >
                {gettext("Select all")}
              </button>
            </div>
            <input type="hidden" name="topics_present" value="1" />
            <div class="grid gap-2 sm:grid-cols-2">
              <label
                :for={topic <- @ready_topics}
                for={"exam-topic-#{topic.slug}"}
                class="flex cursor-pointer items-start gap-2.5 rounded-xl border border-slate-200 bg-slate-50/60 p-3 transition hover:border-teal-500 dark:border-slate-800 dark:bg-slate-950/40"
              >
                <input
                  id={"exam-topic-#{topic.slug}"}
                  type="checkbox"
                  name={"topics[#{topic.slug}]"}
                  value="true"
                  checked={MapSet.member?(@selected_set, topic.slug)}
                  class="mt-0.5 size-4 rounded border-slate-300 text-teal-700 focus:ring-teal-600 dark:border-slate-600 dark:bg-slate-800"
                />
                <span class="text-xs font-medium text-slate-800 dark:text-slate-200">
                  <span class="nol-mono mr-1 text-slate-400">{topic.order}.</span>
                  <.localized field={topic.title} locale={@locale} />
                </span>
              </label>
            </div>
          </fieldset>
        </div>

        <!-- Right Column: Live Summary & Start CTA -->
        <aside class="space-y-5 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs dark:border-slate-800 dark:bg-slate-900">
          <h2 class="text-base font-bold text-slate-900 dark:text-white">
            {gettext("Simulation summary")}
          </h2>

          <dl class="space-y-3 text-sm">
            <div class="flex items-center justify-between border-b border-slate-100 pb-2 dark:border-slate-800">
              <dt class="text-slate-600 dark:text-slate-400">{gettext("Problems selected")}</dt>
              <dd id="preview-problem-count" class="nol-mono font-bold text-slate-900 dark:text-white">
                {length(@preview_exam.problems)}
              </dd>
            </div>
            <div class="flex items-center justify-between border-b border-slate-100 pb-2 dark:border-slate-800">
              <dt class="text-slate-600 dark:text-slate-400">{gettext("Topics covered")}</dt>
              <dd class="nol-mono font-bold text-slate-900 dark:text-white">
                {length(@config.topics)} / {length(@ready_topics)}
              </dd>
            </div>
            <div class="flex items-center justify-between border-b border-slate-100 pb-2 dark:border-slate-800">
              <dt class="text-slate-600 dark:text-slate-400">{gettext("Countdown")}</dt>
              <dd
                id="preview-total-minutes"
                class="nol-mono font-bold text-teal-700 dark:text-teal-400"
              >
                {gettext("%{min} min", min: @preview_exam.total_minutes)}
              </dd>
            </div>
            <div class="flex items-center justify-between">
              <dt class="text-slate-600 dark:text-slate-400">{gettext("Expected sum")}</dt>
              <dd class="nol-mono text-slate-700 dark:text-slate-300">
                {gettext("%{min} min", min: @preview_exam.expected_minutes_sum)}
              </dd>
            </div>
          </dl>

          <div class="rounded-xl border border-indigo-200 border-l-4 border-l-indigo-600 bg-indigo-50/70 p-3.5 text-xs text-indigo-950 dark:border-indigo-800/60 dark:border-l-indigo-400 dark:bg-indigo-950/35 dark:text-indigo-100">
            <p class="font-bold uppercase tracking-wide text-indigo-900 dark:text-indigo-300">
              {gettext("Exam rules")}
            </p>
            <ul class="mt-1.5 list-disc space-y-1 pl-4">
              <li>{gettext("No hints and no solutions are shown while the clock is running.")}</li>
              <li>{gettext("Answers are saved in your browser so reloading will not lose work.")}</li>
              <li>{gettext("When time expires, your answers are submitted automatically.")}</li>
            </ul>
          </div>

          <button
            id="btn-start-exam"
            type="submit"
            class="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-teal-700 px-5 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 dark:bg-teal-600 dark:hover:bg-teal-500"
          >
            <.icon name="hero-play-micro" class="size-4" />
            <span>{gettext("Start exam simulation")}</span>
          </button>
        </aside>
      </form>
    </div>
    """
  end

  # ==========================================================================
  # Phase 2: Running Exam View (No Hints, No Solutions, Silent Tracking)
  # ==========================================================================

  defp running_view(assigns) do
    prob = assigns.current_problem
    total = length(assigns.exam.problems)
    prob_answers = Map.get(assigns.answers, assigns.current_index, %{})
    prob_secs = Map.get(assigns.problem_seconds, assigns.current_index, 0)
    budget_secs = max(prob.exercise.minutes || 5, 1) * 60
    budget_pct = min(100, round(prob_secs / max(budget_secs, 1) * 100))

    assigns =
      assigns
      |> assign(:prob, prob)
      |> assign(:total, total)
      |> assign(:prob_answers, prob_answers)
      |> assign(:prob_secs, prob_secs)
      |> assign(:budget_secs, budget_secs)
      |> assign(:budget_pct, budget_pct)

    ~H"""
    <div id="exam-running-screen" class="space-y-6">
      <!-- Top Exam Status Bar: Global Countdown + Per-Problem Budget + Finish -->
      <section class="sticky top-16 z-20 rounded-2xl border border-slate-200 bg-white/95 p-4 shadow-sm backdrop-blur-md dark:border-slate-800 dark:bg-slate-900/95">
        <div class="flex flex-wrap items-center justify-between gap-4">
          <!-- Global Countdown -->
          <div
            id="exam-countdown-box"
            data-exam-countdown-box
            data-urgency={
              cond do
                @remaining_seconds <= 60 -> "critical"
                @remaining_seconds <= 300 -> "warning"
                true -> "normal"
              end
            }
            class="flex items-center gap-2.5 rounded-xl border border-slate-200 bg-slate-50 px-3.5 py-2 data-[urgency=warning]:border-amber-400 data-[urgency=warning]:bg-amber-50 data-[urgency=critical]:border-rose-500 data-[urgency=critical]:bg-rose-50 dark:border-slate-700 dark:bg-slate-800/80 dark:data-[urgency=warning]:bg-amber-950/50 dark:data-[urgency=critical]:bg-rose-950/60"
          >
            <.icon name="hero-clock-mini" class="size-5 text-teal-700 dark:text-teal-400" />
            <div>
              <p class="text-[10px] font-bold tracking-wider text-slate-500 uppercase dark:text-slate-400">
                {gettext("Time remaining")}
              </p>
              <p
                id="exam-countdown-display"
                data-exam-countdown
                class="nol-mono text-lg font-bold text-slate-900 dark:text-white"
              >
                {format_clock(@remaining_seconds)}
              </p>
            </div>
          </div>

          <!-- Per-Problem Time Budget -->
          <div id="exam-problem-budget" class="min-w-[12rem] flex-1 max-w-sm space-y-1.5">
            <div class="flex items-center justify-between text-xs">
              <span class="font-semibold text-slate-700 dark:text-slate-300">
                {gettext("Problem %{num} of %{total} · budget",
                  num: @current_index + 1,
                  total: @total
                )}
              </span>
              <span class="nol-mono font-semibold text-slate-600 dark:text-slate-400">
                <span data-exam-problem-elapsed>{format_clock(@prob_secs)}</span>
                <span> / {format_clock(@budget_secs)}</span>
              </span>
            </div>
            <div class="h-2 w-full overflow-hidden rounded-full bg-slate-200 dark:bg-slate-800">
              <div
                data-exam-budget-bar
                data-budget-state={
                  cond do
                    @prob_secs > @budget_secs -> "over"
                    @prob_secs >= @budget_secs * 0.8 -> "near"
                    true -> "ok"
                  end
                }
                class="h-full rounded-full bg-teal-600 transition-all data-[budget-state=near]:bg-amber-500 data-[budget-state=over]:bg-rose-600 dark:bg-teal-400"
                style={"width: #{@budget_pct}%"}
              />
            </div>
          </div>

          <!-- Finish Button -->
          <div class="flex items-center gap-2">
            <span class="nol-tabular hidden text-xs font-medium text-slate-500 sm:inline dark:text-slate-400">
              {gettext("%{answered}/%{total} answered",
                answered: @answered_count,
                total: @total
              )}
            </span>
            <button
              :if={not @confirm_finish?}
              id="btn-finish-exam"
              type="button"
              phx-click="request_finish"
              class="inline-flex items-center gap-1.5 rounded-lg bg-slate-900 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:bg-teal-600 dark:hover:bg-teal-500"
            >
              <.icon name="hero-flag-micro" class="size-4" />
              <span>{gettext("Finish exam")}</span>
            </button>
          </div>
        </div>

        <!-- Inline Finish Confirmation -->
        <div
          :if={@confirm_finish?}
          id="exam-finish-confirm"
          class="mt-4 flex flex-wrap items-center justify-between gap-3 rounded-xl border border-amber-300 bg-amber-50/90 px-4 py-3 dark:border-amber-800 dark:bg-amber-950/45"
        >
          <p class="text-xs font-semibold text-amber-950 sm:text-sm dark:text-amber-100">
            {gettext(
              "Finish and grade now? You have entered answers for %{answered} of %{total} problems.",
              answered: @answered_count,
              total: @total
            )}
          </p>
          <div class="flex flex-wrap items-center gap-2">
            <form id="exam-finish-form" phx-submit="confirm_finish_exam" class="inline">
              <input
                type="hidden"
                name="total_elapsed_seconds"
                value={@total_elapsed_seconds}
                data-exam-total-elapsed-input
              />
              <input
                type="hidden"
                name="problem_elapsed_seconds"
                value={@prob_secs}
                data-exam-problem-seconds-input
              />
              <input
                type="hidden"
                name="problem_seconds_json"
                value="{}"
                data-exam-problem-seconds-json-input
              />
              <button
                id="btn-confirm-finish"
                type="submit"
                class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-1.5 text-xs font-semibold text-white hover:bg-teal-800 dark:bg-teal-600"
              >
                {gettext("Yes, finish & review")}
              </button>
            </form>
            <button
              id="btn-cancel-finish"
              type="button"
              phx-click="cancel_finish"
              class="inline-flex items-center gap-1 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 hover:bg-slate-50 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
            >
              {gettext("Keep working")}
            </button>
          </div>
        </div>
      </section>

      <!-- Problem Navigation Stepper -->
      <nav
        id="exam-problem-nav"
        aria-label={gettext("Exam problems")}
        class="flex flex-wrap items-center gap-1.5"
      >
        <button
          :for={p <- @exam.problems}
          id={"exam-nav-btn-#{p.index}"}
          type="button"
          phx-click="select_problem"
          phx-value-index={p.index}
          aria-current={if(@current_index == p.index, do: "step")}
          data-answered={to_string(Exam.problem_answered?(p, Map.get(@answers, p.index, %{})))}
          class={[
            "nol-mono inline-flex size-9 items-center justify-center rounded-lg border text-xs font-bold transition focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600",
            cond do
              @current_index == p.index ->
                "border-teal-700 bg-teal-700 text-white shadow-2xs dark:border-teal-500 dark:bg-teal-600"

              Exam.problem_answered?(p, Map.get(@answers, p.index, %{})) ->
                "border-emerald-300 bg-emerald-50 text-emerald-900 hover:border-teal-500 dark:border-emerald-800 dark:bg-emerald-950/50 dark:text-emerald-200"

              true ->
                "border-slate-200 bg-white text-slate-700 hover:border-teal-500 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300"
            end
          ]}
        >
          {p.index + 1}
        </button>
      </nav>

      <!-- Active Problem Sheet (Zero Hints, Zero Solutions) -->
      <div id={"exam-problem-sheet-#{@current_index}"} class="space-y-6">
        <section class="rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900">
          <div class="space-y-2.5 border-b border-slate-100 pb-5 dark:border-slate-800">
            <div class="flex flex-wrap items-center gap-2">
              <span class="nol-mono rounded-md bg-slate-100 px-2 py-0.5 text-xs font-bold text-slate-700 dark:bg-slate-800 dark:text-slate-200">
                {gettext("Problem %{num} / %{total}", num: @current_index + 1, total: @total)}
              </span>
              <span class="rounded-md bg-teal-50 px-2 py-0.5 text-xs font-semibold text-teal-800 dark:bg-teal-950 dark:text-teal-300">
                <.localized field={@prob.topic_title} locale={@locale} />
              </span>
              <.level_badge level={@prob.exercise.level} />
              <.minutes_badge minutes={@prob.exercise.minutes} />
              <.exercise_type_badge type={@prob.exercise.type} />
            </div>

            <h1 class="text-xl font-bold tracking-tight text-slate-900 sm:text-2xl dark:text-white">
              <.localized field={@prob.exercise.title} locale={@locale} />
            </h1>
          </div>

          <div class="mt-5 space-y-5">
            <.md
              id={"exam-statement-#{@current_index}-#{@prob.exercise.id}"}
              content={@prob.exercise.statement_html}
              locale={@locale}
              compact={false}
            />

            <%= if @prob.exercise.instance do %>
              <div id={"exam-instance-#{@current_index}"} class="pt-1">
                <%= case @prob.exercise.instance.kind do %>
                  <% :graph -> %>
                    <.graph_svg
                      id={"exam-graph-#{@current_index}-#{@prob.exercise.id}"}
                      graph={@prob.exercise.instance.graph}
                      caption={@prob.exercise.instance.caption}
                      locale={@locale}
                    />
                  <% :matrix -> %>
                    <.matrix
                      id={"exam-matrix-#{@current_index}-#{@prob.exercise.id}"}
                      rows={@prob.exercise.instance.rows}
                      cols={@prob.exercise.instance.cols}
                      cells={@prob.exercise.instance.cells}
                      caption={@prob.exercise.instance.caption}
                      locale={@locale}
                    />
                  <% :table -> %>
                    <.data_table
                      id={"exam-table-#{@current_index}-#{@prob.exercise.id}"}
                      columns={@prob.exercise.instance.cols}
                      rows={@prob.exercise.instance.cells}
                      caption={@prob.exercise.instance.caption}
                      locale={@locale}
                    />
                <% end %>
              </div>
            <% end %>

            <aside
              :if={@prob.exercise.rules_html}
              id={"exam-rules-#{@current_index}"}
              class="rounded-xl border border-indigo-200 border-l-4 border-l-indigo-600 bg-indigo-50/70 p-4 dark:border-indigo-800/60 dark:border-l-indigo-400 dark:bg-indigo-950/35"
            >
              <div class="flex items-center gap-1.5 text-xs font-bold tracking-wide text-indigo-900 uppercase dark:text-indigo-300">
                <.icon name="hero-information-circle-mini" class="size-4 shrink-0" />
                <span>{gettext("Conventions & tie-breaking rules")}</span>
              </div>
              <.md
                id={"exam-rules-md-#{@current_index}-#{@prob.exercise.id}"}
                content={@prob.exercise.rules_html}
                locale={@locale}
                compact={true}
                class="mt-1.5 text-indigo-950 dark:text-indigo-100"
              />
            </aside>
          </div>
        </section>

        <!-- Silent Parts (No Hints, No Feedback, No Solutions) -->
        <section aria-label={gettext("Problem parts")} class="space-y-5">
          <%= for part <- @prob.exercise.parts do %>
            <% p_state = Map.get(@prob_answers, part.id, Exam.initial_part_state(part)) %>
            <article
              id={"exam-part-card-#{@current_index}-#{part.id}"}
              class="space-y-4 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs dark:border-slate-800 dark:bg-slate-900"
            >
              <div class="flex items-start gap-3">
                <span class="nol-mono mt-0.5 inline-flex size-7 shrink-0 items-center justify-center rounded-lg bg-teal-50 text-sm font-bold text-teal-800 ring-1 ring-teal-600/20 ring-inset dark:bg-teal-950 dark:text-teal-300 dark:ring-teal-400/30">
                  ({part.id})
                </span>
                <.md
                  id={"exam-part-prompt-#{@current_index}-#{part.id}"}
                  content={part.prompt_html}
                  locale={@locale}
                  compact={true}
                  class="pt-0.5 font-medium text-slate-900 dark:text-slate-100"
                />
              </div>

              <.part_answer_form
                part={part}
                part_state={p_state}
                instance={@prob.exercise.instance}
                locale={@locale}
                elapsed_seconds={@total_elapsed_seconds}
                exam_mode={true}
                problem_index={@current_index}
              />
            </article>
          <% end %>
        </section>

        <!-- Bottom Problem Navigation -->
        <div class="flex flex-wrap items-center justify-between gap-3 border-t border-slate-200 pt-5 dark:border-slate-800">
          <button
            id="exam-prev-btn"
            type="button"
            phx-click="prev_problem"
            disabled={@current_index == 0}
            class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-4 py-2 text-xs font-semibold text-slate-700 transition hover:border-teal-500 disabled:cursor-not-allowed disabled:opacity-40 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
          >
            <.icon name="hero-chevron-left-micro" class="size-4" />
            <span>{gettext("Previous problem")}</span>
          </button>

          <%= if @current_index < @total - 1 do %>
            <button
              id="exam-next-btn"
              type="button"
              phx-click="next_problem"
              class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-4 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 dark:bg-teal-600 dark:hover:bg-teal-500"
            >
              <span>{gettext("Next problem")}</span>
              <.icon name="hero-chevron-right-micro" class="size-4" />
            </button>
          <% else %>
            <button
              id="exam-finish-bottom-btn"
              type="button"
              phx-click="request_finish"
              class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-4 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 dark:bg-teal-600 dark:hover:bg-teal-500"
            >
              <.icon name="hero-flag-micro" class="size-4" />
              <span>{gettext("Finish & review exam")}</span>
            </button>
          <% end %>
        </div>
      </div>
    </div>
    """
  end

  # ==========================================================================
  # Phase 3: Review View (Results, Timings, Solutions, Self-Check Rubrics)
  # ==========================================================================

  defp review_view(assigns) do
    ~H"""
    <div id="exam-review-screen" class="space-y-8">
      <!-- Review Summary Banner -->
      <section
        id="exam-review-banner"
        class="rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900"
      >
        <div class="flex flex-wrap items-start justify-between gap-4 border-b border-slate-100 pb-5 dark:border-slate-800">
          <div class="space-y-1.5">
            <span class={[
              "inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-semibold",
              if(@finish_reason == :time_up,
                do: "bg-amber-100 text-amber-900 dark:bg-amber-950/70 dark:text-amber-300",
                else: "bg-teal-50 text-teal-800 dark:bg-teal-950/80 dark:text-teal-300"
              )
            ]}>
              {if @finish_reason == :time_up,
                do: gettext("Time expired — submitted automatically"),
                else: gettext("Exam simulation completed")}
            </span>
            <h1 class="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl dark:text-white">
              {gettext("Exam review")}
            </h1>
            <p class="text-xs text-slate-600 sm:text-sm dark:text-slate-400">
              {gettext("This result has been saved to your browser progress history.")}
            </p>
          </div>

          <div class="flex flex-wrap items-center gap-2">
            <.link
              id="btn-review-progress"
              navigate={~p"/progress?lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs hover:bg-teal-800 dark:bg-teal-600"
            >
              <span>{gettext("View exam history")}</span>
              <.icon name="hero-arrow-right-micro" class="size-4" />
            </.link>
            <button
              id="btn-retry-same-exam"
              type="button"
              phx-click="retry_same_exam"
              class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 hover:border-teal-500 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
            >
              {gettext("Retry same seed")}
            </button>
            <.link
              id="btn-new-exam-config"
              navigate={~p"/exam?lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 hover:border-teal-500 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
            >
              {gettext("New exam")}
            </.link>
          </div>
        </div>

        <!-- Score & Timing KPI Strip -->
        <dl class="mt-5 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <div class="rounded-xl border border-slate-200 bg-slate-50/70 p-4 dark:border-slate-800 dark:bg-slate-950/40">
            <dt class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Total score")}
            </dt>
            <dd
              id="review-total-score"
              class="nol-mono mt-1 text-2xl font-bold text-slate-900 dark:text-white"
            >
              {@graded.total_score} / {@graded.problem_count}
              <span class="ml-1 text-sm font-semibold text-teal-700 dark:text-teal-400">
                ({@graded.score_pct}%)
              </span>
            </dd>
          </div>

          <div class="rounded-xl border border-slate-200 bg-slate-50/70 p-4 dark:border-slate-800 dark:bg-slate-950/40">
            <dt class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Time used")}
            </dt>
            <dd
              id="review-time-used"
              class="nol-mono mt-1 text-2xl font-bold text-slate-900 dark:text-white"
            >
              {format_duration(@total_elapsed_seconds)}
              <span class="text-sm font-normal text-slate-500 dark:text-slate-400">
                / {@exam.total_minutes}m
              </span>
            </dd>
          </div>

          <div class="rounded-xl border border-slate-200 bg-slate-50/70 p-4 dark:border-slate-800 dark:bg-slate-950/40">
            <dt class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Correct / Partial")}
            </dt>
            <dd class="nol-mono mt-1 text-2xl font-bold text-emerald-700 dark:text-emerald-400">
              {@graded.correct_count}
              <span class="text-base font-medium text-amber-700 dark:text-amber-400">
                / {@graded.partial_count}
              </span>
            </dd>
          </div>

          <div class="rounded-xl border border-slate-200 bg-slate-50/70 p-4 dark:border-slate-800 dark:bg-slate-950/40">
            <dt class="text-xs font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("Wrong / Unanswered")}
            </dt>
            <dd class="nol-mono mt-1 text-2xl font-bold text-rose-700 dark:text-rose-400">
              {@graded.wrong_count}
              <span class="text-base font-medium text-slate-500 dark:text-slate-400">
                / {@graded.unanswered_count}
              </span>
            </dd>
            <p
              :if={@graded.self_check_pending_count > 0}
              id="review-self-check-pending"
              class="mt-1 text-xs font-medium text-indigo-700 dark:text-indigo-300"
            >
              {ngettext(
                "%{count} pending self-check",
                "%{count} pending self-checks",
                @graded.self_check_pending_count
              )}
            </p>
          </div>
        </dl>
      </section>

      <!-- Per-Problem Review Cards -->
      <section aria-labelledby="review-problems-heading" class="space-y-4">
        <h2
          id="review-problems-heading"
          class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100"
        >
          {gettext("Per-problem breakdown & solutions")}
        </h2>

        <article
          :for={res <- @graded.problems}
          id={"exam-review-problem-#{res.index}"}
          class="space-y-4 rounded-2xl border border-slate-200 bg-white p-5 shadow-2xs sm:p-6 dark:border-slate-800 dark:bg-slate-900"
        >
          <div class="flex flex-wrap items-start justify-between gap-3">
            <div class="space-y-1.5">
              <div class="flex flex-wrap items-center gap-2">
                <span class="nol-mono rounded-md bg-slate-100 px-2 py-0.5 text-xs font-bold text-slate-700 dark:bg-slate-800 dark:text-slate-200">
                  #{res.index + 1}
                </span>
                <.review_status_badge status={res.status} score={res.score} />
                <span class="text-xs font-semibold text-slate-500 dark:text-slate-400">
                  <.localized field={res.problem.topic_title} locale={@locale} />
                </span>
                <span class="nol-mono text-xs text-slate-500 dark:text-slate-400">
                  {format_duration(res.seconds)} / {div(res.expected_seconds, 60)}m
                </span>
              </div>
              <h3 class="text-base font-semibold text-slate-900 dark:text-white">
                <.localized field={res.problem.exercise.title} locale={@locale} />
              </h3>
            </div>

            <.link
              id={"review-solution-link-#{res.index}"}
              navigate={Exam.solution_href(res.problem, @locale)}
              class="inline-flex shrink-0 items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200"
            >
              <span>{gettext("Open full solution")}</span>
              <.icon name="hero-arrow-top-right-on-square-micro" class="size-3.5" />
            </.link>
          </div>

          <details open={res.status != :correct} class="space-y-4">
            <summary class="cursor-pointer text-xs font-semibold text-teal-700 hover:underline dark:text-teal-400">
              {gettext("Inspect part results & model solutions")}
            </summary>

            <div class="mt-4 space-y-5 border-t border-slate-100 pt-4 dark:border-slate-800">
              <%= for part <- res.problem.exercise.parts do %>
                <% part_res = Map.fetch!(res.part_results, part.id) %>
                <% p_state = get_in(@answers, [res.index, part.id]) || Exam.initial_part_state(part) %>
                <div class="space-y-3 rounded-xl border border-slate-200/80 bg-slate-50/50 p-4 dark:border-slate-800 dark:bg-slate-950/30">
                  <div class="flex items-start gap-2.5">
                    <span class="nol-mono inline-flex size-6 shrink-0 items-center justify-center rounded bg-teal-50 text-xs font-bold text-teal-800 dark:bg-teal-950 dark:text-teal-300">
                      ({part.id})
                    </span>
                    <.md
                      id={"review-part-prompt-#{res.index}-#{part.id}"}
                      content={part.prompt_html}
                      locale={@locale}
                      compact={true}
                      class="text-sm font-medium text-slate-900 dark:text-slate-100"
                    />
                  </div>

                  <.part_feedback_banner
                    part={part}
                    result={part_res}
                    instance={res.problem.exercise.instance}
                    id_prefix={"exam-#{res.index}"}
                  />

                  <!-- Interactive Self-Check Rubric on Review Screen -->
                  <form
                    :if={part.answer.kind == :self_check and is_list(part.answer.rubric_html)}
                    id={"review-rubric-form-#{res.index}-#{part.id}"}
                    phx-change="review_rubric_change"
                    class="space-y-2 rounded-lg border border-slate-200 bg-white p-3.5 dark:border-slate-800 dark:bg-slate-900"
                  >
                    <input type="hidden" name="problem_idx" value={res.index} />
                    <input type="hidden" name="part_id" value={part.id} />
                    <input type="hidden" name="rubric_present" value="1" />
                    <p class="text-xs font-semibold text-slate-700 uppercase dark:text-slate-300">
                      {gettext(
                        "Self-check rubric — tick items present in your formulation to update score:"
                      )}
                    </p>
                    <div class="space-y-1.5">
                      <%= for {item_html, r_idx} <- Enum.with_index(part.answer.rubric_html) do %>
                        <% checked? = MapSet.member?(p_state.rubric_checked, r_idx) %>
                        <label
                          for={"review-rubric-#{res.index}-#{part.id}-#{r_idx}"}
                          class="nol-rubric-item"
                        >
                          <input
                            type="checkbox"
                            id={"review-rubric-#{res.index}-#{part.id}-#{r_idx}"}
                            name={"rubric[#{r_idx}]"}
                            value="true"
                            checked={checked?}
                            class="mt-1 size-4 rounded border-slate-300 text-emerald-600 focus:ring-teal-600 dark:border-slate-600 dark:bg-slate-800"
                          />
                          <div class="min-w-0 flex-1">
                            <.md
                              id={"review-rubric-md-#{res.index}-#{part.id}-#{r_idx}"}
                              content={item_html}
                              locale={@locale}
                              compact={true}
                            />
                          </div>
                        </label>
                      <% end %>
                    </div>
                  </form>

                  <.two_layer_solution
                    part={part}
                    instance={res.problem.exercise.instance}
                    locale={@locale}
                    id_prefix={"exam-#{res.index}"}
                  />
                </div>
              <% end %>
            </div>
          </details>
        </article>
      </section>
    </div>
    """
  end

  attr :status, :atom, required: true
  attr :score, :float, required: true

  defp review_status_badge(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-xs font-semibold",
      case @status do
        :correct ->
          "bg-emerald-50 text-emerald-800 ring-1 ring-emerald-600/20 ring-inset dark:bg-emerald-950/70 dark:text-emerald-300"

        :partial ->
          "bg-amber-50 text-amber-800 ring-1 ring-amber-600/20 ring-inset dark:bg-amber-950/70 dark:text-amber-300"

        :self_check_pending ->
          "bg-indigo-50 text-indigo-800 ring-1 ring-indigo-600/20 ring-inset dark:bg-indigo-950/70 dark:text-indigo-300"

        :unanswered ->
          "bg-slate-100 text-slate-700 ring-1 ring-slate-300/70 ring-inset dark:bg-slate-800 dark:text-slate-300"

        _ ->
          "bg-rose-50 text-rose-800 ring-1 ring-rose-600/20 ring-inset dark:bg-rose-950/70 dark:text-rose-300"
      end
    ]}>
      <%= case @status do %>
        <% :correct -> %>
          {gettext("Correct")}
        <% :partial -> %>
          {gettext("Partial · %{pct}%", pct: round(@score * 100))}
        <% :self_check_pending -> %>
          {gettext("Self-check")}
        <% :unanswered -> %>
          {gettext("Unanswered")}
        <% _ -> %>
          {gettext("Incorrect")}
      <% end %>
    </span>
    """
  end
end
