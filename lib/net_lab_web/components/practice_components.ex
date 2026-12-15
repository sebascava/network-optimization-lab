defmodule NetLabWeb.PracticeComponents do
  @moduledoc """
  Reusable UI function components for `PracticeLive` and `PracticeHubLive`:
  exercise type badges, client-side stopwatch bar, answer inputs for all 8 answer
  kinds (`number`, `choice`, `multi_choice`, `sequence`, `set`, `table`, `matrix`,
  `self_check`), validation banners pointing to the first wrong row/cell, and
  two-layer model solutions.
  """
  use Phoenix.Component
  use Gettext, backend: NetLabWeb.Gettext

  import NetLabWeb.CoreComponents, only: [icon: 1]
  import NetLabWeb.LabComponents, only: [data_table: 1, matrix: 1, md: 1]

  alias NetLab.Checking

  # ==========================================================================
  # 1. Exercise Type Badge & Stopwatch
  # ==========================================================================

  @doc """
  Renders a badge naming the problem category (`formulation`, `trace`, `compute`, `concept`).
  """
  attr :type, :atom, required: true
  attr :class, :any, default: nil

  def exercise_type_badge(assigns) do
    label = type_label(assigns.type)
    assigns = assign(assigns, :label, label)

    ~H"""
    <span class={[
      "inline-flex items-center gap-1 rounded-md bg-slate-100 px-2 py-0.5 text-xs font-semibold text-slate-700 ring-1 ring-slate-300/75 ring-inset dark:bg-slate-800 dark:text-slate-300 dark:ring-slate-700",
      @class
    ]}>
      {@label}
    </span>
    """
  end

  @doc """
  Returns the localised label for an exercise type atom.
  """
  @spec type_label(atom()) :: String.t()
  def type_label(:formulation), do: gettext("Formulation")
  def type_label(:trace), do: gettext("Algorithm trace")
  def type_label(:compute), do: gettext("Computation")
  def type_label(:concept), do: gettext("Concept")
  def type_label(other), do: to_string(other)

  @doc """
  Renders the non-intrusive client-side stopwatch bar (`phx-hook="Stopwatch"`).
  """
  attr :id, :string, default: "practice-stopwatch"
  attr :exercise_key, :string, required: true
  attr :expected_minutes, :integer, required: true
  attr :initial_seconds, :integer, default: 0

  def stopwatch_bar(assigns) do
    ~H"""
    <div
      id={@id}
      phx-hook="Stopwatch"
      data-exercise-key={@exercise_key}
      data-initial-seconds={@initial_seconds}
      class="inline-flex flex-wrap items-center gap-2 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs shadow-2xs dark:border-slate-800 dark:bg-slate-900"
      aria-label={gettext("Practice stopwatch")}
    >
      <span class="inline-flex items-center gap-1.5 font-medium text-slate-600 dark:text-slate-400">
        <.icon name="hero-clock-micro" class="size-3.5 text-teal-600 dark:text-teal-400" />
        <span
          data-stopwatch-display
          class="nol-mono text-sm font-bold text-slate-900 dark:text-slate-100"
        >
          00:00
        </span>
        <span
          data-stopwatch-masked
          class="hidden nol-mono text-xs font-medium text-slate-500 dark:text-slate-400"
        >
          --:--
        </span>
        <span class="text-slate-400 dark:text-slate-600">/</span>
        <span class="nol-tabular">
          {gettext("target %{count} min", count: @expected_minutes)}
        </span>
      </span>

      <div class="flex items-center gap-1 border-l border-slate-200 pl-2 dark:border-slate-800">
        <button
          type="button"
          data-stopwatch-action="toggle-pause"
          data-pause-label={gettext("Pause")}
          data-resume-label={gettext("Resume")}
          aria-pressed="false"
          class="rounded px-2 py-0.5 font-medium text-slate-600 transition hover:bg-slate-100 hover:text-slate-900 dark:text-slate-300 dark:hover:bg-slate-800 dark:hover:text-white"
        >
          {gettext("Pause")}
        </button>
        <button
          type="button"
          data-stopwatch-action="toggle-hide"
          data-hide-label={gettext("Hide")}
          data-show-label={gettext("Show")}
          aria-pressed="false"
          class="rounded px-2 py-0.5 font-medium text-slate-600 transition hover:bg-slate-100 hover:text-slate-900 dark:text-slate-300 dark:hover:bg-slate-800 dark:hover:text-white"
        >
          {gettext("Hide")}
        </button>
      </div>
    </div>
    """
  end

  # ==========================================================================
  # 2. Answer Input Form per Part (All 8 Answer Kinds)
  # ==========================================================================

  @doc """
  Renders the interactive input widget and (outside exam mode) "Check answer" control
  for a single exercise `%Part{}`.
  """
  attr :part, :map, required: true
  attr :part_state, :map, required: true
  attr :instance, :any, default: nil
  attr :locale, :string, required: true
  attr :elapsed_seconds, :integer, default: 0
  attr :exam_mode, :boolean, default: false
  attr :problem_index, :integer, default: nil

  def part_answer_form(assigns) do
    kind = assigns.part.answer.kind
    result = if assigns.exam_mode, do: nil, else: assigns.part_state.result

    form_id =
      if assigns.exam_mode and not is_nil(assigns.problem_index),
        do: "exam-part-form-#{assigns.problem_index}-#{assigns.part.id}",
        else: "part-form-#{assigns.part.id}"

    id_prefix =
      if assigns.exam_mode and not is_nil(assigns.problem_index),
        do: "exam-#{assigns.problem_index}",
        else: nil

    assigns = assign(assigns, kind: kind, result: result, form_id: form_id, id_prefix: id_prefix)

    ~H"""
    <form
      id={@form_id}
      phx-change={if(@exam_mode, do: "exam_part_change", else: "part_change")}
      phx-submit={if(@exam_mode, do: "exam_part_noop", else: "part_check")}
      class="space-y-4"
    >
      <input type="hidden" name="part_id" value={@part.id} />
      <input :if={@exam_mode} type="hidden" name="problem_idx" value={@problem_index} />
      <input
        :if={not @exam_mode}
        type="hidden"
        name="elapsed_seconds"
        value={@elapsed_seconds}
        data-stopwatch-input
      />
      <input
        :if={@exam_mode}
        type="hidden"
        name="total_elapsed_seconds"
        value={@elapsed_seconds}
        data-exam-total-elapsed-input
      />
      <input
        :if={@exam_mode}
        type="hidden"
        name="problem_elapsed_seconds"
        value="0"
        data-exam-problem-seconds-input
      />

      <%= case @kind do %>
        <% :number -> %>
          <.number_input
            part={@part}
            value={@part_state.value}
            result={@result}
            id_prefix={@id_prefix}
          />
        <% :choice -> %>
          <.choice_input
            part={@part}
            value={@part_state.value}
            result={@result}
            locale={@locale}
            id_prefix={@id_prefix}
          />
        <% :multi_choice -> %>
          <.multi_choice_input
            part={@part}
            value={@part_state.value}
            result={@result}
            locale={@locale}
            id_prefix={@id_prefix}
          />
        <% :sequence -> %>
          <.token_list_input
            mode={:sequence}
            part={@part}
            value={@part_state.value}
            result={@result}
            id_prefix={@id_prefix}
          />
        <% :set -> %>
          <.token_list_input
            mode={:set}
            part={@part}
            value={@part_state.value}
            result={@result}
            id_prefix={@id_prefix}
          />
        <% :table -> %>
          <.table_input
            part={@part}
            rows={@part_state.rows}
            result={@result}
            id_prefix={@id_prefix}
          />
        <% :matrix -> %>
          <.matrix_input
            part={@part}
            rows={@part_state.rows}
            instance={@instance}
            result={@result}
            id_prefix={@id_prefix}
          />
        <% :self_check -> %>
          <.self_check_input
            part={@part}
            notes={@part_state.notes}
            checked_set={@part_state.rubric_checked}
            revealed?={if(@exam_mode, do: false, else: @part_state.revealed?)}
            locale={@locale}
            id_prefix={@id_prefix}
          />
      <% end %>

      <div :if={not @exam_mode} class="flex flex-wrap items-center gap-3 pt-1">
        <button
          type="submit"
          id={"check-btn-#{@part.id}"}
          class="inline-flex items-center gap-2 rounded-lg bg-teal-700 px-4 py-2 text-sm font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-teal-600 dark:bg-teal-600 dark:hover:bg-teal-500"
        >
          <.icon name="hero-check-circle-micro" class="size-4" />
          <%= if @kind == :self_check do %>
            {if @part_state.revealed?,
              do: gettext("Update self-check"),
              else: gettext("Show rubric & solution")}
          <% else %>
            {gettext("Check answer")}
          <% end %>
        </button>
      </div>
    </form>
    """
  end

  # ---------- Number Input ----------

  attr :part, :map, required: true
  attr :value, :any, default: ""
  attr :result, :any, default: nil
  attr :id_prefix, :string, default: nil

  defp number_input(assigns) do
    tol = assigns.part.answer.tolerance
    dom_suffix = scoped_part_suffix(assigns.id_prefix, assigns.part.id)
    assigns = assign(assigns, tol: tol, dom_suffix: dom_suffix)

    ~H"""
    <div class="max-w-xs space-y-1.5">
      <label
        for={"input-number-#{@dom_suffix}"}
        class="block text-xs font-semibold tracking-wide text-slate-600 uppercase dark:text-slate-400"
      >
        {gettext("Numeric answer")}
        <span :if={is_number(@tol) and @tol > 0} class="ml-1 font-normal normal-case">
          ({gettext("tolerance ±%{tol}", tol: @tol)})
        </span>
      </label>
      <input
        type="text"
        inputmode="decimal"
        id={"input-number-#{@dom_suffix}"}
        name="value"
        value={@value}
        autocomplete="off"
        placeholder={gettext("Enter a number")}
        class="nol-input-mono block w-full rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-sm text-slate-900 shadow-2xs transition focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-900 dark:text-slate-100 dark:focus:border-teal-400"
      />
    </div>
    """
  end

  # ---------- Single Choice Input ----------

  attr :part, :map, required: true
  attr :value, :any, default: nil
  attr :result, :any, default: nil
  attr :locale, :string, required: true
  attr :id_prefix, :string, default: nil

  defp choice_input(assigns) do
    selected_str =
      if is_nil(assigns.value) or assigns.value == "", do: nil, else: to_string(assigns.value)

    expected_str = to_string(assigns.part.answer.value)
    checked? = not is_nil(assigns.result)
    dom_suffix = scoped_part_suffix(assigns.id_prefix, assigns.part.id)

    assigns =
      assign(assigns,
        selected_str: selected_str,
        expected_str: expected_str,
        checked?: checked?,
        dom_suffix: dom_suffix
      )

    ~H"""
    <fieldset class="space-y-2">
      <legend class="sr-only">{gettext("Choose one option")}</legend>
      <%= for {opt_html, idx} <- Enum.with_index(@part.answer.options_html || []) do %>
        <% idx_str = Integer.to_string(idx) %>
        <% is_sel? = @selected_str == idx_str %>
        <% opt_state =
          cond do
            not @checked? -> nil
            idx_str == @expected_str and is_sel? -> "correct"
            is_sel? and idx_str != @expected_str -> "wrong"
            true -> nil
          end %>
        <label
          for={"choice-#{@dom_suffix}-#{idx}"}
          data-selected={if(is_sel? and is_nil(opt_state), do: "true")}
          data-state={opt_state}
          class="nol-choice-option items-center"
        >
          <input
            type="radio"
            id={"choice-#{@dom_suffix}-#{idx}"}
            name="value"
            value={idx_str}
            checked={is_sel?}
            class="mt-0.5 size-4 border-slate-300 text-teal-700 focus:ring-teal-600 dark:border-slate-600 dark:bg-slate-800"
          />
          <div class="min-w-0 flex-1">
            <.md
              id={"choice-md-#{@dom_suffix}-#{idx}"}
              content={opt_html}
              locale={@locale}
              compact={true}
            />
          </div>
        </label>
      <% end %>
    </fieldset>
    """
  end

  # ---------- Multi-Choice Input ----------

  attr :part, :map, required: true
  attr :value, :any, default: []
  attr :result, :any, default: nil
  attr :locale, :string, required: true
  attr :id_prefix, :string, default: nil

  defp multi_choice_input(assigns) do
    selected_set =
      case assigns.value do
        list when is_list(list) -> MapSet.new(list, &to_string/1)
        %MapSet{} = ms -> MapSet.new(ms, &to_string/1)
        _ -> MapSet.new()
      end

    expected_set = MapSet.new(assigns.part.answer.value || [], &to_string/1)
    checked? = not is_nil(assigns.result)
    dom_suffix = scoped_part_suffix(assigns.id_prefix, assigns.part.id)

    assigns =
      assign(assigns,
        selected_set: selected_set,
        expected_set: expected_set,
        checked?: checked?,
        dom_suffix: dom_suffix
      )

    ~H"""
    <fieldset class="space-y-2">
      <legend class="text-xs font-semibold tracking-wide text-slate-600 uppercase dark:text-slate-400">
        {gettext("Select all that apply")}
      </legend>
      <input type="hidden" name="multi_present" value="1" />
      <%= for {opt_html, idx} <- Enum.with_index(@part.answer.options_html || []) do %>
        <% idx_str = Integer.to_string(idx) %>
        <% is_sel? = MapSet.member?(@selected_set, idx_str) %>
        <% is_exp? = MapSet.member?(@expected_set, idx_str) %>
        <% opt_state =
          cond do
            not @checked? -> nil
            is_sel? and is_exp? -> "correct"
            is_sel? and not is_exp? -> "wrong"
            true -> nil
          end %>
        <label
          for={"multi-#{@dom_suffix}-#{idx}"}
          data-selected={if(is_sel? and is_nil(opt_state), do: "true")}
          data-state={opt_state}
          class="nol-choice-option items-center"
        >
          <input
            type="checkbox"
            id={"multi-#{@dom_suffix}-#{idx}"}
            name={"values[#{idx_str}]"}
            value="true"
            checked={is_sel?}
            class="mt-0.5 size-4 rounded border-slate-300 text-teal-700 focus:ring-teal-600 dark:border-slate-600 dark:bg-slate-800"
          />
          <div class="min-w-0 flex-1">
            <.md
              id={"multi-md-#{@dom_suffix}-#{idx}"}
              content={opt_html}
              locale={@locale}
              compact={true}
            />
          </div>
        </label>
      <% end %>
    </fieldset>
    """
  end

  # ---------- Sequence & Set Token Input ----------

  attr :mode, :atom, required: true
  attr :part, :map, required: true
  attr :value, :string, default: ""
  attr :result, :any, default: nil
  attr :id_prefix, :string, default: nil

  defp token_list_input(assigns) do
    raw = assigns.value || ""

    preview_tokens =
      if assigns.mode == :set do
        if String.trim(raw) in ["{}", "∅"] do
          [:empty_set]
        else
          Checking.split_tokens(raw, strip_outer_braces: true, split_hyphens: false)
        end
      else
        allow_hyphen? =
          not Enum.any?(assigns.part.answer.value || [], fn t ->
            String.contains?(to_string(t), "-")
          end)

        Checking.split_tokens(raw, strip_outer_braces: false, split_hyphens: allow_hyphen?)
      end

    dom_suffix = scoped_part_suffix(assigns.id_prefix, assigns.part.id)
    assigns = assign(assigns, raw: raw, preview_tokens: preview_tokens, dom_suffix: dom_suffix)

    ~H"""
    <div class="max-w-xl space-y-2">
      <label
        for={"input-tokens-#{@dom_suffix}"}
        class="block text-xs font-semibold tracking-wide text-slate-600 uppercase dark:text-slate-400"
      >
        <%= if @mode == :sequence do %>
          {gettext("Ordered sequence of tokens")}
        <% else %>
          {gettext("Set of items (order does not matter)")}
          <span
            :if={@part.answer.undirected_pairs == true}
            class="ml-1 font-normal normal-case text-slate-500 dark:text-slate-400"
          >
            ({gettext("undirected pairs: (u,v) = (v,u)")})
          </span>
        <% end %>
      </label>

      <input
        type="text"
        id={"input-tokens-#{@dom_suffix}"}
        name="value"
        value={@raw}
        autocomplete="off"
        placeholder={
          if @mode == :sequence,
            do: gettext("e.g. 1 3 2 4 5"),
            else: gettext("e.g. (1,2) (2,3) or {} for empty set")
        }
        class="nol-input-mono block w-full rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-sm text-slate-900 shadow-2xs transition focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-900 dark:text-slate-100 dark:focus:border-teal-400"
      />

      <div
        :if={@preview_tokens != []}
        class="flex flex-wrap items-center gap-1.5 text-xs text-slate-600 dark:text-slate-400"
        aria-live="polite"
      >
        <span class="font-medium">{gettext("Parsed:")}</span>
        <%= if @preview_tokens == [:empty_set] do %>
          <span class="nol-mono rounded bg-slate-100 px-2 py-0.5 font-semibold text-slate-700 dark:bg-slate-800 dark:text-slate-300">
            ∅
          </span>
        <% else %>
          <span :if={@mode == :set} class="nol-mono font-bold text-slate-400"><%= "{" %></span>
          <%= for {tok, idx} <- Enum.with_index(@preview_tokens) do %>
            <span
              :if={idx > 0 and @mode == :sequence}
              class="text-slate-400 dark:text-slate-500"
              aria-hidden="true"
            >
              →
            </span>
            <span class="nol-mono rounded bg-slate-100 px-2 py-0.5 font-semibold text-slate-800 ring-1 ring-slate-300/70 ring-inset dark:bg-slate-800 dark:text-slate-200 dark:ring-slate-700">
              {tok}
            </span>
          <% end %>
          <span :if={@mode == :set} class="nol-mono font-bold text-slate-400"><%= "}" %></span>
        <% end %>
      </div>
    </div>
    """
  end

  # ---------- Table Input (Dynamic Rows, Fixed Columns) ----------

  attr :part, :map, required: true
  attr :rows, :list, required: true
  attr :result, :any, default: nil
  attr :id_prefix, :string, default: nil

  defp table_input(assigns) do
    columns = assigns.part.answer.columns || []
    col_types = assigns.part.answer.column_types || []
    {first_wrong, wrong_set, checked?} = extract_grid_validation(assigns.result)
    dom_suffix = scoped_part_suffix(assigns.id_prefix, assigns.part.id)

    assigns =
      assign(assigns,
        columns: columns,
        col_types: col_types,
        first_wrong: first_wrong,
        wrong_set: wrong_set,
        checked?: checked?,
        dom_suffix: dom_suffix
      )

    ~H"""
    <div class="space-y-2.5">
      <div class="flex flex-wrap items-center justify-between gap-2 text-xs text-slate-600 dark:text-slate-400">
        <span>
          {gettext(
            "Enter one row per step/iteration. Use inf (or ∞) for infinity, - for undefined, and {a,b} (or {}) for sets."
          )}
        </span>
      </div>

      <div class="nol-table-wrap">
        <table class="nol-table" id={"table-input-#{@dom_suffix}"}>
          <thead>
            <tr>
              <th scope="col" class="w-10 text-center text-xs text-slate-400">#</th>
              <th :for={col <- @columns} scope="col" class="nol-mono text-center">
                {col}
              </th>
              <th scope="col" class="w-10"><span class="sr-only">{gettext("Row actions")}</span></th>
            </tr>
          </thead>
          <tbody>
            <%= for {row, r_idx} <- Enum.with_index(@rows) do %>
              <% is_first_wrong_row? = not is_nil(@first_wrong) and @first_wrong.row == r_idx %>
              <tr data-row-state={if(is_first_wrong_row?, do: "first-error")}>
                <td class="nol-mono text-center text-xs font-semibold text-slate-400">
                  {r_idx + 1}
                </td>
                <%= for {col_name, c_idx} <- Enum.with_index(@columns) do %>
                  <% col_type = Enum.at(@col_types, c_idx, :token) %>
                  <% cell_val = Enum.at(row, c_idx, "") %>
                  <% cell_state =
                    grid_cell_state(@checked?, @first_wrong, @wrong_set, r_idx, c_idx) %>
                  <td class="p-1">
                    <input
                      type="text"
                      id={"table-cell-#{@dom_suffix}-#{r_idx}-#{c_idx}"}
                      name={"table[#{r_idx}][#{c_idx}]"}
                      value={cell_val}
                      autocomplete="off"
                      placeholder={cell_placeholder(col_type)}
                      data-state={cell_state}
                      aria-label={gettext("Row %{row}, column %{col}", row: r_idx + 1, col: col_name)}
                      class="nol-grid-input"
                    />
                  </td>
                <% end %>
                <td class="p-1 text-center">
                  <button
                    :if={length(@rows) > 1}
                    type="button"
                    phx-click="table_delete_row"
                    phx-value-part={@part.id}
                    phx-value-row={r_idx}
                    title={gettext("Delete row %{row}", row: r_idx + 1)}
                    aria-label={gettext("Delete row %{row}", row: r_idx + 1)}
                    class="inline-flex size-7 items-center justify-center rounded text-slate-400 transition hover:bg-rose-50 hover:text-rose-600 dark:hover:bg-rose-950/50 dark:hover:text-rose-400"
                  >
                    <.icon name="hero-x-mark-micro" class="size-4" />
                  </button>
                </td>
              </tr>
            <% end %>
          </tbody>
        </table>
      </div>

      <div class="flex flex-wrap items-center gap-2">
        <button
          type="button"
          id={"add-row-#{@dom_suffix}"}
          phx-click="table_add_row"
          phx-value-part={@part.id}
          class="inline-flex items-center gap-1 rounded-md border border-slate-300 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-50 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200 dark:hover:bg-slate-700"
        >
          <.icon name="hero-plus-micro" class="size-3.5" />
          {gettext("Add row")}
        </button>

        <button
          type="button"
          phx-click="table_add_3_rows"
          phx-value-part={@part.id}
          class="inline-flex items-center gap-1 rounded-md border border-slate-300 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-50 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200 dark:hover:bg-slate-700"
        >
          <.icon name="hero-plus-micro" class="size-3.5" />
          {gettext("Add 3 rows")}
        </button>

        <button
          :if={length(@rows) > 1}
          type="button"
          id={"remove-row-#{@dom_suffix}"}
          phx-click="table_remove_row"
          phx-value-part={@part.id}
          class="inline-flex items-center gap-1 rounded-md border border-slate-300 bg-white px-3 py-1.5 text-xs font-medium text-slate-600 transition hover:bg-slate-50 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-300 dark:hover:bg-slate-700"
        >
          <.icon name="hero-minus-micro" class="size-3.5" />
          {gettext("Remove last row")}
        </button>
      </div>
    </div>
    """
  end

  defp cell_placeholder(:set), do: "{...}"
  defp cell_placeholder(:number), do: "0"
  defp cell_placeholder(:token), do: "-"

  # ---------- Matrix Input (Fixed Dimensions) ----------

  attr :part, :map, required: true
  attr :rows, :list, required: true
  attr :instance, :any, default: nil
  attr :result, :any, default: nil
  attr :id_prefix, :string, default: nil

  defp matrix_input(assigns) do
    expected = assigns.part.answer.value || []
    m = length(expected)
    n = expected |> List.first([]) |> length()
    {row_headers, col_headers} = matrix_headers(assigns.instance, m, n)
    {first_wrong, wrong_set, checked?} = extract_grid_validation(assigns.result)
    dom_suffix = scoped_part_suffix(assigns.id_prefix, assigns.part.id)

    assigns =
      assign(assigns,
        row_headers: row_headers,
        col_headers: col_headers,
        first_wrong: first_wrong,
        wrong_set: wrong_set,
        checked?: checked?,
        dom_suffix: dom_suffix
      )

    ~H"""
    <div class="nol-table-wrap">
      <table class="nol-table nol-matrix" id={"matrix-input-#{@dom_suffix}"}>
        <thead>
          <tr>
            <th scope="col" class="w-12 text-center text-xs text-slate-400">×</th>
            <th :for={ch <- @col_headers} scope="col" class="nol-mono text-center">
              {ch}
            </th>
          </tr>
        </thead>
        <tbody>
          <%= for {r_label, r_idx} <- Enum.with_index(@row_headers) do %>
            <% row_vals = Enum.at(@rows, r_idx, []) %>
            <% is_first_wrong_row? = not is_nil(@first_wrong) and @first_wrong.row == r_idx %>
            <tr data-row-state={if(is_first_wrong_row?, do: "first-error")}>
              <th
                scope="row"
                class="nol-mono bg-slate-50 text-center font-semibold dark:bg-slate-800/60"
              >
                {r_label}
              </th>
              <%= for {c_label, c_idx} <- Enum.with_index(@col_headers) do %>
                <% cell_val = Enum.at(row_vals, c_idx, "") %>
                <% cell_state =
                  grid_cell_state(@checked?, @first_wrong, @wrong_set, r_idx, c_idx) %>
                <td class="p-1">
                  <input
                    type="text"
                    id={"matrix-cell-#{@dom_suffix}-#{r_idx}-#{c_idx}"}
                    name={"matrix[#{r_idx}][#{c_idx}]"}
                    value={cell_val}
                    autocomplete="off"
                    placeholder="0"
                    data-state={cell_state}
                    aria-label={gettext("Row %{row}, column %{col}", row: r_label, col: c_label)}
                    class="nol-grid-input"
                  />
                </td>
              <% end %>
            </tr>
          <% end %>
        </tbody>
      </table>
    </div>
    """
  end

  @doc """
  Determines matrix row and column headers, reusing `instance.rows` / `instance.cols`
  when dimensions match and falling back to `"1".."m"` and `"1".."n"`.
  """
  @spec matrix_headers(any(), non_neg_integer(), non_neg_integer()) ::
          {[String.t()], [String.t()]}
  def matrix_headers(instance, m, n) do
    row_headers =
      if is_map(instance) and is_list(Map.get(instance, :rows)) and length(instance.rows) == m do
        instance.rows
      else
        if m == 0, do: [], else: Enum.map(1..m, &Integer.to_string/1)
      end

    col_headers =
      if is_map(instance) and is_list(Map.get(instance, :cols)) and length(instance.cols) == n do
        instance.cols
      else
        if n == 0, do: [], else: Enum.map(1..n, &Integer.to_string/1)
      end

    {row_headers, col_headers}
  end

  # ---------- Self-Check Rubric Input ----------

  attr :part, :map, required: true
  attr :notes, :string, default: ""
  attr :checked_set, :any, required: true
  attr :revealed?, :boolean, default: false
  attr :locale, :string, required: true
  attr :id_prefix, :string, default: nil

  defp self_check_input(assigns) do
    assigns = assign(assigns, :dom_suffix, scoped_part_suffix(assigns.id_prefix, assigns.part.id))

    ~H"""
    <div class="space-y-4">
      <div>
        <label
          for={"self-notes-#{@dom_suffix}"}
          class="mb-1.5 block text-xs font-semibold tracking-wide text-slate-600 uppercase dark:text-slate-400"
        >
          {gettext("Your draft (optional — or write on paper first)")}
        </label>
        <textarea
          id={"self-notes-#{@dom_suffix}"}
          name="notes"
          rows="3"
          placeholder={
            gettext(
              "Write your sets, variables, objective and constraints on paper or sketch them here before revealing the rubric..."
            )
          }
          class="block w-full rounded-lg border border-slate-300 bg-white px-3.5 py-2.5 text-sm text-slate-900 shadow-2xs transition focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20 focus:outline-none dark:border-slate-700 dark:bg-slate-900 dark:text-slate-100"
        >{@notes}</textarea>
      </div>

      <div :if={@revealed?} class="space-y-2.5">
        <p class="text-xs font-semibold tracking-wide text-slate-700 uppercase dark:text-slate-300">
          {gettext("Self-check rubric — tick every item present in your solution:")}
        </p>
        <input type="hidden" name="rubric_present" value="1" />
        <div class="space-y-2">
          <%= for {item_html, idx} <- Enum.with_index(@part.answer.rubric_html || []) do %>
            <% is_checked? = MapSet.member?(@checked_set, idx) %>
            <label for={"rubric-#{@dom_suffix}-#{idx}"} class="nol-rubric-item">
              <input
                type="checkbox"
                id={"rubric-#{@dom_suffix}-#{idx}"}
                name={"rubric[#{idx}]"}
                value="true"
                checked={is_checked?}
                class="mt-1 size-4 rounded border-slate-300 text-emerald-600 focus:ring-teal-600 dark:border-slate-600 dark:bg-slate-800"
              />
              <div class="min-w-0 flex-1">
                <.md
                  id={"rubric-md-#{@dom_suffix}-#{idx}"}
                  content={item_html}
                  locale={@locale}
                  compact={true}
                />
              </div>
            </label>
          <% end %>
        </div>
      </div>
    </div>
    """
  end

  # ==========================================================================
  # 3. Validation Feedback Banner & Two-Layer Model Solution
  # ==========================================================================

  @doc """
  Renders the validation status banner for a checked part, pointing explicitly to
  the first wrong row and column on `:table` and `:matrix` answers.
  """
  attr :part, :map, required: true
  attr :result, :any, required: true
  attr :instance, :any, default: nil
  attr :id_prefix, :string, default: nil

  def part_feedback_banner(assigns) do
    {status, details} = assigns.result
    first_wrong_msg = format_first_wrong_message(assigns.part, details, assigns.instance)
    row_mismatch_msg = format_row_count_message(details)

    dom_suffix =
      if assigns.id_prefix, do: "#{assigns.id_prefix}-#{assigns.part.id}", else: assigns.part.id

    assigns =
      assign(assigns,
        status: status,
        details: details,
        first_wrong_msg: first_wrong_msg,
        row_mismatch_msg: row_mismatch_msg,
        dom_suffix: dom_suffix
      )

    ~H"""
    <div
      id={"feedback-#{@dom_suffix}"}
      role="status"
      class={[
        "rounded-lg border px-4 py-3 text-sm",
        @status == :ok &&
          "border-emerald-300 bg-emerald-50 text-emerald-900 dark:border-emerald-700 dark:bg-emerald-950/45 dark:text-emerald-200",
        @status == :partial &&
          "border-amber-300 bg-amber-50 text-amber-900 dark:border-amber-700 dark:bg-amber-950/45 dark:text-amber-200",
        @status == :wrong &&
          "border-rose-300 bg-rose-50 text-rose-900 dark:border-rose-700 dark:bg-rose-950/45 dark:text-rose-200",
        @status == :self_check &&
          "border-indigo-300 bg-indigo-50 text-indigo-900 dark:border-indigo-700 dark:bg-indigo-950/45 dark:text-indigo-200"
      ]}
    >
      <div class="flex flex-wrap items-center gap-2 font-semibold">
        <%= case @status do %>
          <% :ok -> %>
            <.icon
              name="hero-check-circle-solid"
              class="size-4 text-emerald-600 dark:text-emerald-400"
            />
            <span>{gettext("Correct")}</span>
          <% :partial -> %>
            <.icon
              name="hero-exclamation-triangle-solid"
              class="size-4 text-amber-600 dark:text-amber-400"
            />
            <span>
              {gettext("Partially correct (%{pct}%)",
                pct: round((@details[:score] || 0.0) * 100)
              )}
            </span>
          <% :wrong -> %>
            <.icon name="hero-x-circle-solid" class="size-4 text-rose-600 dark:text-rose-400" />
            <span>{gettext("Incorrect — check the highlighted feedback below")}</span>
          <% :self_check -> %>
            <.icon
              name="hero-clipboard-document-check-solid"
              class="size-4 text-indigo-600 dark:text-indigo-400"
            />
            <span>{gettext("Compare your draft with the rubric and tick each satisfied item")}</span>
        <% end %>
      </div>

      <p :if={@first_wrong_msg} class="mt-1 text-xs font-medium">
        {@first_wrong_msg}
      </p>
      <p :if={@row_mismatch_msg} class="mt-0.5 text-xs">
        {@row_mismatch_msg}
      </p>
    </div>
    """
  end

  defp format_first_wrong_message(_part, %{kind: :table, first_wrong: %{} = fw}, _instance) do
    col_name = fw.column || Integer.to_string(fw.col + 1)
    gettext("First mismatch at row %{row}, column %{col}.", row: fw.row + 1, col: col_name)
  end

  defp format_first_wrong_message(part, %{kind: :matrix, first_wrong: %{} = fw}, instance) do
    expected = part.answer.value || []
    m = length(expected)
    n = expected |> List.first([]) |> length()
    {r_headers, c_headers} = matrix_headers(instance, m, n)
    r_label = Enum.at(r_headers, fw.row, Integer.to_string(fw.row + 1))
    c_label = Enum.at(c_headers, fw.col, Integer.to_string(fw.col + 1))
    gettext("First mismatch at row %{row}, column %{col}.", row: r_label, col: c_label)
  end

  defp format_first_wrong_message(_part, %{kind: :sequence, first_wrong_index: idx}, _instance)
       when is_integer(idx) do
    gettext("First mismatch at position %{pos}.", pos: idx + 1)
  end

  defp format_first_wrong_message(_part, _details, _instance), do: nil

  defp format_row_count_message(%{
         kind: :table,
         row_count_match?: false,
         expected_rows: exp,
         actual_rows: act
       }) do
    gettext("Expected %{expected} rows, you entered %{actual}.", expected: exp, actual: act)
  end

  defp format_row_count_message(_), do: nil

  @doc """
  Renders the two-layer model solution after a part has been checked:
    1. Layer 1 ("Answer and key idea") — visible immediately
    2. Layer 2 ("Full working") — expandable `<details>` disclosure (including the
       complete expected table/matrix for grid answers)
  """
  attr :part, :map, required: true
  attr :instance, :any, default: nil
  attr :locale, :string, required: true
  attr :id_prefix, :string, default: nil

  def two_layer_solution(assigns) do
    kind = assigns.part.answer.kind

    dom_suffix =
      if assigns.id_prefix, do: "#{assigns.id_prefix}-#{assigns.part.id}", else: assigns.part.id

    {mat_rows, mat_cols} =
      if kind == :matrix do
        expected = assigns.part.answer.value || []
        m = length(expected)
        n = expected |> List.first([]) |> length()
        matrix_headers(assigns.instance, m, n)
      else
        {[], []}
      end

    assigns =
      assign(assigns,
        kind: kind,
        mat_rows: mat_rows,
        mat_cols: mat_cols,
        dom_suffix: dom_suffix
      )

    ~H"""
    <div
      id={"solution-#{@dom_suffix}"}
      class="rounded-xl border border-slate-200 bg-slate-50/70 p-4 dark:border-slate-800 dark:bg-slate-900/60"
    >
      <div class="space-y-1.5">
        <p class="text-xs font-bold tracking-wide text-teal-800 uppercase dark:text-teal-300">
          {gettext("Answer and key idea")}
        </p>
        <.md
          id={"sol-key-#{@dom_suffix}"}
          content={@part.solution_html.key}
          locale={@locale}
          compact={true}
        />
      </div>

      <details class="group mt-3 border-t border-slate-200 pt-3 dark:border-slate-800">
        <summary class="flex cursor-pointer list-none items-center gap-1.5 text-xs font-semibold text-slate-700 transition hover:text-teal-700 dark:text-slate-300 dark:hover:text-teal-300">
          <.icon
            name="hero-chevron-right-micro"
            class="size-4 transition-transform group-open:rotate-90"
          />
          <span>{gettext("Full working")}</span>
        </summary>

        <div class="mt-3 space-y-3">
          <.md
            id={"sol-full-#{@dom_suffix}"}
            content={@part.solution_html.full}
            locale={@locale}
            compact={true}
          />

          <div :if={@kind == :table} class="pt-1">
            <.data_table
              id={"sol-ref-table-#{@dom_suffix}"}
              columns={@part.answer.columns}
              rows={@part.answer.value}
              locale={@locale}
            />
          </div>

          <div :if={@kind == :matrix} class="pt-1">
            <.matrix
              id={"sol-ref-matrix-#{@dom_suffix}"}
              rows={@mat_rows}
              cols={@mat_cols}
              cells={@part.answer.value}
              locale={@locale}
            />
          </div>
        </div>
      </details>
    </div>
    """
  end

  # ---------- Grid Validation State Helpers ----------

  defp scoped_part_suffix(nil, part_id), do: part_id
  defp scoped_part_suffix(prefix, part_id), do: "#{prefix}-#{part_id}"

  defp extract_grid_validation(nil), do: {nil, MapSet.new(), false}

  defp extract_grid_validation({_status, details}) do
    fw = Map.get(details, :first_wrong)

    wrong_set =
      details
      |> Map.get(:wrong_cells, [])
      |> MapSet.new(fn c -> {c.row, c.col} end)

    {fw, wrong_set, true}
  end

  defp grid_cell_state(false, _fw, _wrong_set, _r, _c), do: nil

  defp grid_cell_state(true, fw, wrong_set, r, c) do
    cond do
      not is_nil(fw) and fw.row == r and fw.col == c -> "first-error"
      MapSet.member?(wrong_set, {r, c}) -> "error"
      true -> "correct"
    end
  end
end
