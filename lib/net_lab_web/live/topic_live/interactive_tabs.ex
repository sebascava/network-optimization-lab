defmodule NetLabWeb.TopicLive.InteractiveTabs do
  @moduledoc """
  Function components for the interactive study tabs of `NetLabWeb.TopicLive`:
  `notation_tab/1`, `examples_tab/1`, and `flashcards_tab/1`.
  """
  use NetLabWeb, :html

  alias NetLab.{Drills, Progress}
  alias NetLab.Content.Topic

  # ==========================================================================
  # Tab 4: Notation (Symbol Table + 3 Seeded Drills)
  # ==========================================================================

  def notation_tab(assigns) do
    modes = [
      {:mixed, gettext("Mixed")},
      {:symbol_to_meaning, gettext("Symbol → meaning")},
      {:meaning_to_symbol, gettext("Meaning → symbol")},
      {:complete_formulation, gettext("Complete the formulation")}
    ]

    assigns = assign(assigns, :modes, modes)

    ~H"""
    <div id="panel-notation" class="space-y-10">
      <!-- 1. Symbol Reference Table -->
      <section aria-labelledby="notation-table-heading" class="space-y-4">
        <div>
          <h2
            id="notation-table-heading"
            class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100"
          >
            {gettext("Notation reference")}
          </h2>

          <p class="text-xs text-slate-600 dark:text-slate-400">
            {gettext("Symbols, how to read them aloud, exact meaning, and words-to-math examples.")}
          </p>
        </div>

        <div class="nol-table-wrap">
          <table class="nol-table">
            <thead>
              <tr>
                <th scope="col">{gettext("Symbol")}</th>

                <th scope="col">{gettext("How to read")}</th>

                <th scope="col">{gettext("Meaning")}</th>

                <th scope="col">{gettext("Example")}</th>
              </tr>
            </thead>

            <tbody>
              <tr :for={item <- @topic.notation} id={"notation-row-#{item.id}"}>
                <td class="whitespace-nowrap font-medium">
                  <.formula id={"not-sym-#{item.id}"} latex={item.symbol} />
                </td>

                <td class="text-slate-600 italic dark:text-slate-400">
                  <.localized field={item.read} locale={@locale} />
                </td>

                <td>
                  <.md id={"not-meaning-#{item.id}"} content={item.meaning_html} locale={@locale} />
                </td>

                <td class="text-slate-700 dark:text-slate-300">
                  <%= if item.example_html do %>
                    <.md id={"not-example-#{item.id}"} content={item.example_html} locale={@locale} />
                  <% else %>
                    <span class="nol-cell-empty">—</span>
                  <% end %>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </section>
      <!-- 2. Interactive Seeded Notation Drills -->
      <section
        :if={@drill}
        id="notation-drills"
        aria-labelledby="notation-drills-heading"
        class="space-y-5 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900"
      >
        <div class="flex flex-wrap items-center justify-between gap-4 border-b border-slate-100 pb-4 dark:border-slate-800">
          <div>
            <h2
              id="notation-drills-heading"
              class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100"
            >
              {gettext("Notation drills")}
            </h2>

            <p class="text-xs text-slate-600 dark:text-slate-400">
              {gettext("Draws from this topic and earlier topics. Keys 1–4 select, N advances.")}
            </p>
          </div>

          <div
            :if={@drill_answered > 0}
            class="nol-tabular rounded-full bg-teal-50 px-3 py-1 text-xs font-semibold text-teal-800 dark:bg-teal-950 dark:text-teal-300"
          >
            {gettext("Score: %{correct} / %{total}",
              correct: @drill_correct,
              total: @drill_answered
            )}
          </div>
        </div>
        <!-- Drill Mode Selector -->
        <nav aria-label={gettext("Drill type")} class="flex flex-wrap gap-1.5">
          <.link
            :for={{mode_atom, label} <- @modes}
            id={"drill-mode-#{mode_atom}"}
            patch={
              ~p"/topics/#{@topic.slug}/notation?drill=#{Drills.mode_to_param(mode_atom)}&seed=#{@drill_seed}&lang=#{@locale}"
            }
            aria-current={if @drill_mode == mode_atom, do: "true", else: nil}
            class={[
              "rounded-lg px-3 py-1.5 text-xs font-semibold transition focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600",
              if(@drill_mode == mode_atom,
                do: "bg-teal-700 text-white shadow-2xs dark:bg-teal-600",
                else:
                  "bg-slate-100 text-slate-700 hover:bg-slate-200 dark:bg-slate-800 dark:text-slate-300 dark:hover:bg-slate-700"
              )
            ]}
          >
            {label}
          </.link>
        </nav>
        <!-- Drill Prompt Card -->
        <div class="space-y-4 rounded-xl border border-slate-200/90 bg-slate-50/70 p-5 dark:border-slate-800 dark:bg-slate-950/60">
          <div class="flex flex-wrap items-center justify-between gap-2 text-xs text-slate-500 dark:text-slate-400">
            <span class="font-semibold text-teal-700 dark:text-teal-400">
              {drill_kind_instruction(@drill.kind, @drill.blank_role)}
            </span>

            <span>
              <.localized field={@drill.source_topic_title} locale={@locale} />
            </span>
          </div>

          <p
            :if={@drill.context_title}
            class="text-xs font-medium text-slate-600 dark:text-slate-400"
          >
            <.localized field={@drill.context_title} locale={@locale} />
          </p>

          <.formula
            :if={@drill.prompt_latex}
            id={"drill-prompt-latex-#{@drill.seed}-#{@drill.kind}"}
            latex={@drill.prompt_latex}
            display
            block
          />
          <.md
            :if={@drill.prompt_html}
            id={"drill-prompt-html-#{@drill.seed}-#{@drill.kind}"}
            content={@drill.prompt_html}
            locale={@locale}
            class="text-base font-medium text-slate-900 dark:text-slate-100"
          />
        </div>
        <!-- Drill Options -->
        <div class="grid gap-2.5" role="group" aria-label={gettext("Answer choices")}>
          <button
            :for={opt <- @drill.options}
            id={"drill-option-#{opt.index}"}
            type="button"
            phx-click="drill_select"
            phx-value-index={opt.index}
            aria-disabled={if not is_nil(@drill_selected), do: "true", else: nil}
            data-selected={to_string(@drill_selected == opt.index)}
            data-state={drill_option_state(@drill_selected, opt.index, @drill.correct_index)}
            class="nol-choice-option"
          >
            <kbd class="nol-kbd" aria-hidden="true">{opt.index + 1}</kbd>
            <span class="min-w-0 flex-1 overflow-x-auto text-left text-sm leading-relaxed">
              <%= if opt.kind == :latex do %>
                <.formula
                  id={"drill-opt-latex-#{@drill.seed}-#{opt.index}"}
                  latex={opt.latex}
                />
              <% else %>
                <.md
                  id={"drill-opt-html-#{@drill.seed}-#{opt.index}"}
                  content={opt.html}
                  locale={@locale}
                />
              <% end %>
            </span>

            <.icon
              :if={drill_option_state(@drill_selected, opt.index, @drill.correct_index) == "correct"}
              name="hero-check-circle-solid"
              class="size-5 shrink-0 text-emerald-600 dark:text-emerald-400"
            />
            <.icon
              :if={drill_option_state(@drill_selected, opt.index, @drill.correct_index) == "wrong"}
              name="hero-x-circle-solid"
              class="size-5 shrink-0 text-rose-600 dark:text-rose-400"
            />
          </button>
        </div>
        <!-- Feedback & Next Question -->
        <div class="flex flex-wrap items-center justify-between gap-4 pt-2">
          <div role="status" class="min-w-0 flex-1">
            <%= cond do %>
              <% is_nil(@drill_selected) -> %>
                <span class="text-xs text-slate-500 dark:text-slate-400">
                  {gettext("Choose the matching option to check your answer.")}
                </span>
              <% @drill_selected == @drill.correct_index -> %>
                <p class="text-sm font-semibold text-emerald-700 dark:text-emerald-400">
                  {gettext("Correct!")}
                </p>
              <% true -> %>
                <p class="text-sm font-semibold text-rose-700 dark:text-rose-400">
                  {gettext("Not quite — option %{num} is the exact notation.",
                    num: @drill.correct_index + 1
                  )}
                </p>
            <% end %>
          </div>

          <button
            id="drill-next-btn"
            type="button"
            phx-click="drill_next"
            class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-4 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 dark:bg-teal-600 dark:hover:bg-teal-500"
          >
            <span>{gettext("Next question")}</span>
            <.icon name="hero-arrow-right-micro" class="size-4" />
          </button>
        </div>
      </section>
    </div>
    """
  end

  defp drill_kind_instruction(:symbol_to_meaning, _role),
    do: gettext("Symbol to meaning — what does this notation represent?")

  defp drill_kind_instruction(:meaning_to_symbol, _role),
    do: gettext("Meaning to symbol — pick the exact formula:")

  defp drill_kind_instruction(:complete_formulation, :objective),
    do: gettext("Complete the formulation — select the missing objective:")

  defp drill_kind_instruction(:complete_formulation, :domain),
    do: gettext("Complete the formulation — select the missing variable domain:")

  defp drill_kind_instruction(:complete_formulation, _role),
    do: gettext("Complete the formulation — select the missing constraint:")

  defp drill_option_state(nil, _opt_idx, _correct_idx), do: nil
  defp drill_option_state(_selected, opt_idx, opt_idx), do: "correct"
  defp drill_option_state(selected, selected, _correct_idx), do: "wrong"
  defp drill_option_state(_selected, _opt_idx, _correct_idx), do: nil

  # ==========================================================================
  # Tab 5: Worked Examples (Step-by-Step Reveal + Graph Highlights + Show All)
  # ==========================================================================

  def examples_tab(assigns) do
    we = Enum.at(assigns.topic.worked_examples, assigns.we_index)
    total_steps = if we, do: length(we.steps), else: 0
    visible_steps = if we, do: Enum.take(we.steps, assigns.we_revealed), else: []
    active_step_obj = if we, do: Enum.at(we.steps, assigns.we_active_step - 1), else: nil
    active_highlight = active_step_obj && active_step_obj.highlight

    assigns =
      assigns
      |> assign(:we, we)
      |> assign(:total_steps, total_steps)
      |> assign(:visible_steps, visible_steps)
      |> assign(:active_highlight, active_highlight)

    ~H"""
    <div id="panel-examples" class="space-y-6">
      <p
        :if={is_nil(@we)}
        class="rounded-xl border border-slate-200 bg-white p-6 text-sm text-slate-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-400"
      >
        {gettext("No worked examples are available for this topic yet.")}
      </p>

      <div :if={@we} class="space-y-6">
        <!-- Selector when multiple worked examples exist -->
        <div
          :if={length(@topic.worked_examples) > 1}
          role="tablist"
          aria-label={gettext("Worked examples")}
          class="flex flex-wrap gap-2"
        >
          <button
            :for={{ex_item, idx} <- Enum.with_index(@topic.worked_examples)}
            id={"we-select-#{ex_item.id}"}
            type="button"
            role="tab"
            aria-selected={to_string(@we_index == idx)}
            phx-click="we_select"
            phx-value-index={idx}
            class={[
              "rounded-lg px-3.5 py-2 text-xs font-semibold transition focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600",
              if(@we_index == idx,
                do: "bg-teal-700 text-white shadow-2xs dark:bg-teal-600",
                else:
                  "border border-slate-200 bg-white text-slate-700 hover:border-teal-500 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300"
              )
            ]}
          >
            <.localized field={ex_item.title} locale={@locale} />
          </button>
        </div>
        <!-- Worked Example Header & Intro -->
        <section class="rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900">
          <h2 class="text-lg font-bold tracking-tight text-slate-900 sm:text-xl dark:text-slate-100">
            <.localized field={@we.title} locale={@locale} />
          </h2>

          <.md
            :if={@we.intro_html}
            id={"we-intro-#{@we.id}"}
            content={@we.intro_html}
            locale={@locale}
            class="mt-3 text-slate-700 dark:text-slate-300"
          />
        </section>
        <!-- Instance Diagram + Step-by-Step Walkthrough -->
        <div class={[
          "grid gap-6",
          @we.instance && "lg:grid-cols-[minmax(0,1fr)_minmax(0,1.15fr)] lg:items-start lg:gap-8"
        ]}>
          <!-- Left: Graph SVG or Matrix (sticky on desktop) -->
          <div :if={@we.instance} class="lg:sticky lg:top-24">
            <%= case @we.instance.kind do %>
              <% :graph -> %>
                <.graph_svg
                  id={"we-graph-#{@we.id}"}
                  graph={@we.instance.graph}
                  highlight={@active_highlight}
                  caption={@we.instance.caption}
                  locale={@locale}
                />
              <% :matrix -> %>
                <.matrix
                  id={"we-matrix-#{@we.id}"}
                  rows={@we.instance.rows}
                  cols={@we.instance.cols}
                  cells={@we.instance.cells}
                  caption={@we.instance.caption}
                  locale={@locale}
                />
              <% :table -> %>
                <.data_table
                  id={"we-table-#{@we.id}"}
                  columns={@we.instance.cols}
                  rows={@we.instance.cells}
                  caption={@we.instance.caption}
                  locale={@locale}
                />
            <% end %>
          </div>
          <!-- Right: Step Controls & Revealed Steps -->
          <div class="space-y-4">
            <div class="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white px-4 py-3 shadow-2xs dark:border-slate-800 dark:bg-slate-900">
              <span class="nol-tabular text-xs font-semibold text-slate-700 dark:text-slate-300">
                {gettext("Step %{current} of %{total}",
                  current: @we_active_step,
                  total: @total_steps
                )}
              </span>

              <div class="flex flex-wrap items-center gap-2">
                <button
                  id="we-prev-step"
                  type="button"
                  phx-click="we_prev_step"
                  disabled={@we_active_step <= 1}
                  class="inline-flex items-center gap-1 rounded-lg border border-slate-200 bg-white px-2.5 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 disabled:cursor-not-allowed disabled:opacity-45 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-300"
                >
                  <.icon name="hero-chevron-left-micro" class="size-4" />
                  <span>{gettext("Previous")}</span>
                </button>

                <button
                  id="we-next-step"
                  type="button"
                  phx-click="we_next_step"
                  disabled={@we_revealed >= @total_steps and @we_active_step >= @total_steps}
                  class="inline-flex items-center gap-1 rounded-lg bg-teal-700 px-3 py-1.5 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 disabled:cursor-not-allowed disabled:opacity-45 dark:bg-teal-600 dark:hover:bg-teal-500"
                >
                  <span>{gettext("Next step")}</span>
                  <.icon name="hero-chevron-right-micro" class="size-4" />
                </button>

                <button
                  :if={@we_revealed < @total_steps}
                  id="we-show-all"
                  type="button"
                  phx-click="we_show_all"
                  class="rounded-lg border border-slate-200 bg-slate-50 px-3 py-1.5 text-xs font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-300 dark:hover:border-teal-400"
                >
                  {gettext("Show all")}
                </button>

                <button
                  :if={@we_revealed > 1}
                  id="we-reset"
                  type="button"
                  phx-click="we_reset"
                  class="rounded-lg px-2.5 py-1.5 text-xs font-medium text-slate-500 transition hover:text-slate-900 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:text-slate-400 dark:hover:text-slate-100"
                >
                  {gettext("Reset")}
                </button>
              </div>
            </div>

            <ol class="space-y-3">
              <li
                :for={{step, idx} <- Enum.with_index(@visible_steps, 1)}
                id={"we-step-#{@we.id}-#{idx}"}
                class={[
                  "rounded-xl border p-4 sm:p-5 transition-colors",
                  if(idx == @we_active_step,
                    do:
                      "border-teal-500 bg-teal-50/40 shadow-2xs dark:border-teal-500/80 dark:bg-teal-950/25",
                    else: "border-slate-200 bg-white dark:border-slate-800 dark:bg-slate-900"
                  )
                ]}
              >
                <button
                  type="button"
                  phx-click="we_focus_step"
                  phx-value-step={idx}
                  class="flex w-full items-center gap-2.5 text-left focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 rounded"
                >
                  <span class={[
                    "nol-mono inline-flex size-6 shrink-0 items-center justify-center rounded-full text-xs font-bold",
                    if(idx == @we_active_step,
                      do: "bg-teal-700 text-white dark:bg-teal-500 dark:text-slate-950",
                      else: "bg-slate-200 text-slate-700 dark:bg-slate-800 dark:text-slate-300"
                    )
                  ]}>
                    {idx}
                  </span>

                  <h3 class="text-sm font-semibold text-slate-900 dark:text-slate-100">
                    <%= if step.title do %>
                      <.localized field={step.title} locale={@locale} />
                    <% else %>
                      {gettext("Step %{n}", n: idx)}
                    <% end %>
                  </h3>
                </button>

                <div class="mt-2.5 pl-8">
                  <.md
                    id={"we-step-body-#{@we.id}-#{idx}"}
                    content={step.text_html}
                    locale={@locale}
                    class="text-slate-700 dark:text-slate-300"
                  />
                </div>
              </li>
            </ol>
            <!-- Final Result Banner (shown once all steps are revealed) -->
            <div
              :if={@we_revealed >= @total_steps and @we.result_html != nil}
              id={"we-result-#{@we.id}"}
              class="rounded-xl border border-emerald-300 bg-emerald-50/80 p-4 sm:p-5 dark:border-emerald-800/70 dark:bg-emerald-950/35"
            >
              <div class="flex items-center gap-2 text-xs font-bold tracking-wide text-emerald-900 uppercase dark:text-emerald-300">
                <.icon name="hero-check-circle-mini" class="size-4 shrink-0" />
                <span>{gettext("Result")}</span>
              </div>

              <.md
                id={"we-result-body-#{@we.id}"}
                content={@we.result_html}
                locale={@locale}
                class="mt-2 text-emerald-950 dark:text-emerald-100"
              />
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end

  # ==========================================================================
  # Tab 6: Flashcards (Basic Flip + Concept & Notation Deck)
  # ==========================================================================

  def flashcards_tab(assigns) do
    card = Enum.at(assigns.fc_cards, assigns.fc_index)
    total = length(assigns.fc_cards)

    leitner =
      if card do
        Progress.card_leitner_state(assigns.progress, card.source, card.progress_key)
      else
        nil
      end

    due_count = length(build_flashcards(assigns.topic, "due", assigns.progress))

    filters = [
      {"all", gettext("All cards")},
      {"due", gettext("Due today (%{count})", count: due_count)},
      {"concepts", gettext("Concepts")},
      {"notation", gettext("Notation")}
    ]

    assigns =
      assigns
      |> assign(:card, card)
      |> assign(:leitner, leitner)
      |> assign(:total, total)
      |> assign(:filters, filters)

    ~H"""
    <div id="panel-flashcards" class="space-y-6">
      <div class="flex flex-wrap items-center justify-between gap-4">
        <div role="group" aria-label={gettext("Flashcard deck filter")} class="flex flex-wrap gap-1.5">
          <button
            :for={{f_key, f_label} <- @filters}
            id={"fc-filter-#{f_key}"}
            type="button"
            phx-click="fc_filter"
            phx-value-filter={f_key}
            aria-pressed={to_string(@fc_filter == f_key)}
            class={[
              "rounded-lg px-3 py-1.5 text-xs font-semibold transition focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600",
              if(@fc_filter == f_key,
                do: "bg-teal-700 text-white shadow-2xs dark:bg-teal-600",
                else:
                  "bg-white text-slate-700 border border-slate-200 hover:border-teal-500 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300"
              )
            ]}
          >
            {f_label}
          </button>
        </div>

        <button
          :if={@total > 1}
          id="fc-shuffle"
          type="button"
          phx-click="fc_shuffle"
          class="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300"
        >
          <.icon name="hero-arrows-right-left-micro" class="size-4" />
          <span>{gettext("Shuffle")}</span>
        </button>
      </div>

      <p
        :if={is_nil(@card)}
        class="rounded-xl border border-slate-200 bg-white p-6 text-sm text-slate-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-400"
      >
        {if @fc_filter == "due",
          do: gettext("All due cards in this topic have been reviewed for today."),
          else: gettext("No flashcards in this deck.")}
      </p>

      <div :if={@card} class="mx-auto max-w-2xl space-y-4">
        <div class="flex flex-wrap items-center justify-between gap-2 text-xs">
          <div class="flex flex-wrap items-center gap-2">
            <span
              id="fc-leitner-badge"
              class={[
                "inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 font-semibold",
                if(@leitner.box == 0,
                  do: "bg-slate-100 text-slate-700 dark:bg-slate-800 dark:text-slate-300",
                  else: "bg-teal-50 text-teal-800 dark:bg-teal-950/80 dark:text-teal-300"
                )
              ]}
            >
              {if @leitner.box == 0,
                do: gettext("New card"),
                else: gettext("Leitner Box %{box} / 5", box: @leitner.box)}
            </span>

            <span :if={@leitner.due} class="nol-mono text-slate-500 dark:text-slate-400">
              {gettext("Next review: %{date}", date: @leitner.due)}
            </span>
          </div>

          <.link
            navigate={~p"/flashcards?filter=due&lang=#{@locale}"}
            class="font-semibold text-teal-700 hover:underline dark:text-teal-400"
          >
            {gettext("Open all-topics deck")} →
          </.link>
        </div>

        <div class="nol-flashcard-scene">
          <div
            id={"flashcard-#{@card.id}"}
            phx-click="fc_flip"
            data-flipped={to_string(@fc_flipped?)}
            class="nol-flashcard cursor-pointer"
          >
            <!-- Front Face -->
            <div
              class="nol-flashcard-face nol-flashcard-front"
              aria-hidden={to_string(@fc_flipped?)}
            >
              <div class="flex items-center justify-between text-xs font-semibold tracking-wider text-slate-500 uppercase dark:text-slate-400">
                <span>
                  {if @card.source == :notation, do: gettext("Notation"), else: gettext("Prompt")}
                </span>
                <span class="nol-mono">{@fc_index + 1} / {@total}</span>
              </div>

              <div class="my-8 flex items-center justify-center">
                <%= if @card.front_kind == :latex do %>
                  <.formula
                    id={"fc-front-latex-#{@card.id}"}
                    latex={@card.front_latex}
                    display
                    class="text-lg sm:text-xl"
                  />
                <% else %>
                  <.md
                    id={"fc-front-md-#{@card.id}"}
                    content={@card.front_html}
                    locale={@locale}
                    class="text-center text-base font-medium sm:text-lg"
                  />
                <% end %>
              </div>

              <p class="text-center text-xs text-slate-500 dark:text-slate-400">
                {gettext("Click card or press F to reveal the answer")}
              </p>
            </div>
            <!-- Back Face -->
            <div
              class="nol-flashcard-face nol-flashcard-back"
              aria-hidden={to_string(not @fc_flipped?)}
            >
              <div class="flex items-center justify-between text-xs font-semibold tracking-wider text-teal-700 uppercase dark:text-teal-400">
                <span>{gettext("Answer")}</span>
                <span class="nol-mono">{@fc_index + 1} / {@total}</span>
              </div>

              <div class="my-6 space-y-3">
                <p
                  :if={@card.subtitle}
                  class="text-xs italic text-slate-600 dark:text-slate-400"
                >
                  “<.localized field={@card.subtitle} locale={@locale} />”
                </p>

                <.md
                  id={"fc-back-md-#{@card.id}"}
                  content={@card.back_html}
                  locale={@locale}
                  class="text-base"
                />
              </div>

              <p class="text-center text-xs text-slate-500 dark:text-slate-400">
                {gettext("Click card or press F to return to prompt")}
              </p>
            </div>
          </div>
        </div>
        <!-- Leitner Spaced-Repetition Grading -->
        <div
          id="fc-leitner-controls"
          class="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-slate-50/80 px-4 py-3 dark:border-slate-800 dark:bg-slate-900/60"
        >
          <span class="text-xs font-medium text-slate-600 dark:text-slate-400">
            {gettext("Rate your recall (Leitner):")}
          </span>

          <div class="flex flex-wrap items-center gap-2">
            <button
              id="fc-grade-again"
              type="button"
              phx-click="fc_grade"
              phx-value-result="again"
              class="inline-flex items-center gap-1.5 rounded-lg border border-rose-300 bg-rose-50 px-3 py-1.5 text-xs font-semibold text-rose-800 transition hover:bg-rose-100 focus:outline-none focus-visible:ring-2 focus-visible:ring-rose-500 dark:border-rose-800 dark:bg-rose-950/60 dark:text-rose-200 dark:hover:bg-rose-900/60"
            >
              <kbd class="nol-kbd" aria-hidden="true">1</kbd>
              <span>{gettext("Again · Box 1 (1d)")}</span>
            </button>

            <button
              id="fc-grade-good"
              type="button"
              phx-click="fc_grade"
              phx-value-result="good"
              class="inline-flex items-center gap-1.5 rounded-lg border border-emerald-300 bg-emerald-50 px-3 py-1.5 text-xs font-semibold text-emerald-800 transition hover:bg-emerald-100 focus:outline-none focus-visible:ring-2 focus-visible:ring-emerald-600 dark:border-emerald-800 dark:bg-emerald-950/60 dark:text-emerald-200 dark:hover:bg-emerald-900/60"
            >
              <kbd class="nol-kbd" aria-hidden="true">2</kbd>
              <span>
                {gettext("Got it · Box %{box} (%{days}d)",
                  box: min(@leitner.box + 1, 5),
                  days: Progress.leitner_interval_days(min(@leitner.box + 1, 5))
                )}
              </span>
            </button>
          </div>
        </div>
        <!-- Linear Keyboard-Accessible Card Controls -->
        <div class="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white px-4 py-3 shadow-2xs dark:border-slate-800 dark:bg-slate-900">
          <button
            id="fc-prev"
            type="button"
            phx-click="fc_prev"
            class="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-300"
          >
            <.icon name="hero-chevron-left-micro" class="size-4" /> <span>{gettext("Previous")}</span>
          </button>

          <button
            id="fc-flip"
            type="button"
            phx-click="fc_flip"
            aria-pressed={to_string(@fc_flipped?)}
            class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-4 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:bg-teal-600 dark:hover:bg-teal-500"
          >
            <.icon name="hero-arrow-path-micro" class="size-4" />
            <span>
              {if @fc_flipped?, do: gettext("Show prompt"), else: gettext("Show answer")}
            </span>
          </button>

          <button
            id="fc-next"
            type="button"
            phx-click="fc_next"
            class="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-300"
          >
            <span>{gettext("Next")}</span> <.icon name="hero-chevron-right-micro" class="size-4" />
          </button>
        </div>
      </div>
    </div>
    """
  end

  @doc """
  Builds the combined concept + notation flashcard deck for `topic`, filtered by
  `"all"`, `"concepts"`, `"notation"`, or `"due"`.
  """
  def build_flashcards(%Topic{} = topic, filter, progress) do
    concept_cards =
      Enum.map(topic.flashcards, fn fc ->
        %{
          id: "fc-#{fc.id}",
          raw_id: fc.id,
          progress_key: "#{topic.slug}/#{fc.id}",
          section: "flashcards",
          source: :concept,
          front_kind: :md,
          front_html: fc.front_html,
          front_latex: nil,
          back_html: fc.back_html,
          subtitle: nil
        }
      end)

    notation_cards =
      Enum.map(topic.notation, fn ni ->
        %{
          id: "not-#{ni.id}",
          raw_id: ni.id,
          progress_key: "#{topic.slug}/#{ni.id}",
          section: "notation",
          source: :notation,
          front_kind: :latex,
          front_html: nil,
          front_latex: ni.symbol,
          back_html: ni.meaning_html,
          subtitle: ni.read
        }
      end)

    all_cards = concept_cards ++ notation_cards

    case filter do
      "concepts" ->
        concept_cards

      "notation" ->
        notation_cards

      "due" ->
        Enum.filter(all_cards, fn card ->
          Progress.card_leitner_state(progress, card.source, card.progress_key).due?
        end)

      _ ->
        all_cards
    end
  end
end
