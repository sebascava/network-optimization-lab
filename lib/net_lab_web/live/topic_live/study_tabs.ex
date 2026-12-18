defmodule NetLabWeb.TopicLive.StudyTabs do
  @moduledoc """
  Function components for the study tabs of `NetLabWeb.TopicLive`:
  `essentials_tab/1`, `theory_tab/1`, and `algorithms_tab/1`.
  """
  use NetLabWeb, :html

  # ==========================================================================
  # Tab 1: Essentials
  # ==========================================================================

  def essentials_tab(assigns) do
    ~H"""
    <div id="panel-essentials" class="space-y-8">
      <section class="rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900">
        <div class="flex flex-wrap items-center justify-between gap-4 border-b border-slate-100 pb-4 dark:border-slate-800">
          <div>
            <h2 class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100">
              {gettext("What you need to solve exercises")}
            </h2>

            <p class="mt-0.5 text-xs text-slate-600 dark:text-slate-400">
              {gettext("Compact summary of definitions, formulas, and rules for written problems.")}
            </p>
          </div>
          <.practise_cta href={@practice_href} id="essentials-practise-btn" />
        </div>

        <ul class="mt-5 space-y-4">
          <li
            :for={{item_html, idx} <- Enum.with_index(@topic.essentials_html)}
            class="flex items-start gap-3"
          >
            <span
              class="mt-2.5 size-1.5 shrink-0 rounded-full bg-teal-600 dark:bg-teal-400"
              aria-hidden="true"
            />
            <.md
              id={"essential-#{@topic.slug}-#{idx}"}
              content={item_html}
              locale={@locale}
              class="flex-1 text-slate-800 dark:text-slate-200"
            />
          </li>
        </ul>
      </section>
      <!-- Typical Mistakes Callout -->
      <aside
        :if={@topic.mistakes_html != []}
        id="essentials-mistakes"
        class="rounded-xl border border-amber-300/80 border-l-4 border-l-amber-600 bg-amber-50/80 p-5 sm:p-6 dark:border-amber-800/60 dark:border-l-amber-500 dark:bg-amber-950/35"
      >
        <div class="flex items-center gap-2 text-xs font-bold tracking-wide text-amber-900 uppercase dark:text-amber-300">
          <.icon name="hero-exclamation-triangle-mini" class="size-4 shrink-0" />
          <h2>{gettext("Typical mistakes to avoid")}</h2>
        </div>

        <ul class="mt-3 space-y-2.5">
          <li
            :for={{mistake_html, m_idx} <- Enum.with_index(@topic.mistakes_html)}
            class="flex items-start gap-2.5"
          >
            <span
              class="mt-2 size-1.5 shrink-0 rounded-full bg-amber-600 dark:bg-amber-400"
              aria-hidden="true"
            />
            <.md
              id={"mistake-#{@topic.slug}-#{m_idx}"}
              content={mistake_html}
              locale={@locale}
              class="text-amber-950 dark:text-amber-100"
            />
          </li>
        </ul>
      </aside>
      <!-- Topic Exercises Preview Strip -->
      <section
        :if={@topic.exercises != []}
        aria-labelledby="topic-exercises-preview-heading"
        class="space-y-3"
      >
        <div class="flex items-baseline justify-between gap-2">
          <h2
            id="topic-exercises-preview-heading"
            class="text-base font-semibold text-slate-900 dark:text-slate-100"
          >
            {gettext("Exercises in this topic")}
          </h2>

          <span class="nol-tabular text-xs text-slate-500 dark:text-slate-400">
            {ngettext("%{count} problem", "%{count} problems", length(@topic.exercises))}
          </span>
        </div>

        <div class="grid gap-3 sm:grid-cols-2">
          <.link
            :for={ex <- @topic.exercises}
            id={"exercise-preview-#{ex.id}"}
            navigate={~p"/topics/#{@topic.slug}/practice/#{ex.id}?lang=#{@locale}"}
            class="group flex flex-col justify-between gap-3 rounded-xl border border-slate-200 bg-white p-4 shadow-2xs transition hover:border-teal-500 hover:shadow-sm dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500"
          >
            <div class="space-y-1.5">
              <div class="flex flex-wrap items-center gap-2">
                <.level_badge level={ex.level} /> <.minutes_badge minutes={ex.minutes} />
                <.exercise_type_badge type={ex.type} />
              </div>

              <h3 class="text-sm font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
                <.localized field={ex.title} locale={@locale} />
              </h3>
            </div>
          </.link>
        </div>
      </section>
    </div>
    """
  end

  # ==========================================================================
  # Tab 2: Theory (Markdown + KaTeX + In-Page Table of Contents)
  # ==========================================================================

  def theory_tab(assigns) do
    toc =
      case {assigns.locale, Map.get(assigns.topic.theory_html, :es)} do
        {"es", es_html} when is_binary(es_html) and es_html != "" ->
          Map.get(assigns.topic.theory_toc, :es) || []

        _ ->
          Map.get(assigns.topic.theory_toc, :en) || []
      end

    assigns = assign(assigns, :toc, toc)

    ~H"""
    <div id="panel-theory" class="space-y-6">
      <!-- Mobile collapsible TOC -->
      <details
        :if={@toc != []}
        class="rounded-xl border border-slate-200 bg-white p-4 lg:hidden dark:border-slate-800 dark:bg-slate-900"
      >
        <summary class="cursor-pointer text-xs font-bold tracking-wider text-slate-700 uppercase select-none focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:text-slate-300">
          {gettext("Table of contents")}
        </summary>

        <ol
          id={"theory-toc-mobile-#{@topic.slug}"}
          phx-hook="Math"
          class="mt-3 space-y-2 border-t border-slate-100 pt-3 text-sm dark:border-slate-800"
        >
          <li :for={sec <- @toc}>
            <a
              href={"##{sec.id}"}
              class="inline-flex items-baseline gap-2 text-slate-600 hover:text-teal-700 dark:text-slate-400 dark:hover:text-teal-300"
            >
              <span class="nol-mono text-xs text-slate-400">{sec.index}.</span>
              <span>{raw(sec.title_html)}</span>
            </a>
          </li>
        </ol>
      </details>

      <div class="grid gap-8 lg:grid-cols-[minmax(0,1fr)_16rem] lg:items-start lg:gap-10">
        <!-- Main Theory Sheet -->
        <article class="rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900">
          <div class="mb-6 flex flex-wrap items-center justify-between gap-4 border-b border-slate-100 pb-4 dark:border-slate-800">
            <span class="text-xs font-semibold tracking-wider text-teal-700 uppercase dark:text-teal-400">
              {gettext("Theory & Formulations")}
            </span>
            <.practise_cta href={@practice_href} id="theory-practise-btn" />
          </div>

          <.md
            id={"theory-prose-#{@topic.slug}"}
            content={@topic.theory_html}
            locale={@locale}
            compact={false}
          />
        </article>
        <!-- Sticky Desktop TOC -->
        <aside
          :if={@toc != []}
          aria-label={gettext("Table of contents")}
          class="hidden rounded-xl border border-slate-200 bg-white p-4 shadow-2xs lg:sticky lg:top-24 lg:block dark:border-slate-800 dark:bg-slate-900"
        >
          <h2 class="text-xs font-bold tracking-wider text-slate-500 uppercase dark:text-slate-400">
            {gettext("On this page")}
          </h2>

          <ol
            id={"theory-toc-desktop-#{@topic.slug}"}
            phx-hook="Math"
            class="mt-3 space-y-2 text-xs leading-snug"
          >
            <li :for={sec <- @toc}>
              <a
                href={"##{sec.id}"}
                class="group flex items-baseline gap-2 rounded py-0.5 text-slate-600 transition hover:text-teal-700 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:text-slate-400 dark:hover:text-teal-300"
              >
                <span class="nol-mono text-[11px] text-slate-400 group-hover:text-teal-600 dark:group-hover:text-teal-400">
                  {sec.index}.
                </span>
                <span>{raw(sec.title_html)}</span>
              </a>
            </li>
          </ol>
        </aside>
      </div>
    </div>
    """
  end

  # ==========================================================================
  # Tab 3: Algorithms
  # ==========================================================================

  def algorithms_tab(assigns) do
    ~H"""
    <div id="panel-algorithms" class="space-y-6">
      <div class="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100">
            {gettext("Solution procedures")}
          </h2>

          <p class="text-xs text-slate-600 dark:text-slate-400">
            {gettext("Exact step-by-step algorithms, stopping rules, and exam pitfalls.")}
          </p>
        </div>
        <.practise_cta href={@practice_href} id="algorithms-practise-btn" />
      </div>

      <p
        :if={@topic.algorithms == []}
        class="rounded-xl border border-slate-200 bg-white p-6 text-sm text-slate-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-400"
      >
        {gettext("No standalone algorithms are listed for this topic.")}
      </p>

      <article
        :for={alg <- @topic.algorithms}
        id={"algorithm-#{alg.id}"}
        class="space-y-5 rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900"
      >
        <div class="space-y-2 border-b border-slate-100 pb-4 dark:border-slate-800">
          <h3 class="text-lg font-bold text-slate-900 dark:text-slate-100">
            <.localized field={alg.name} locale={@locale} />
          </h3>

          <div :if={alg.input_html} class="flex flex-wrap items-baseline gap-2 text-sm">
            <span class="font-semibold text-slate-700 dark:text-slate-300">
              {gettext("Input:")}
            </span>

            <.md
              id={"alg-input-#{alg.id}"}
              content={alg.input_html}
              locale={@locale}
              class="text-slate-600 dark:text-slate-400"
            />
          </div>
        </div>

        <ol class="space-y-3">
          <li
            :for={{step_html, s_idx} <- Enum.with_index(alg.steps_html, 1)}
            class="flex items-start gap-3"
          >
            <span class="nol-mono mt-0.5 inline-flex size-6 shrink-0 items-center justify-center rounded-full bg-teal-50 text-xs font-bold text-teal-800 ring-1 ring-teal-600/20 ring-inset dark:bg-teal-950 dark:text-teal-300 dark:ring-teal-400/30">
              {s_idx}
            </span>

            <.md
              id={"alg-#{alg.id}-step-#{s_idx}"}
              content={step_html}
              locale={@locale}
              class="flex-1 pt-0.5 text-slate-800 dark:text-slate-200"
            />
          </li>
        </ol>

        <div class="grid gap-4 pt-1 md:grid-cols-2">
          <!-- Stop Rule -->
          <aside
            :if={alg.stop_html}
            class="rounded-xl border border-indigo-200 border-l-4 border-l-indigo-600 bg-indigo-50/70 p-4 dark:border-indigo-800/60 dark:border-l-indigo-400 dark:bg-indigo-950/35"
          >
            <div class="flex items-center gap-2 text-xs font-bold tracking-wide text-indigo-900 uppercase dark:text-indigo-300">
              <.icon name="hero-flag-mini" class="size-4 shrink-0" />
              <span>{gettext("Stopping condition")}</span>
            </div>

            <.md
              id={"alg-stop-#{alg.id}"}
              content={alg.stop_html}
              locale={@locale}
              class="mt-1.5 text-indigo-950 dark:text-indigo-100"
            />
          </aside>
          <!-- Pitfalls -->
          <aside
            :if={alg.pitfalls_html != []}
            class="rounded-xl border border-amber-300/80 border-l-4 border-l-amber-600 bg-amber-50/80 p-4 dark:border-amber-800/60 dark:border-l-amber-500 dark:bg-amber-950/35"
          >
            <div class="flex items-center gap-2 text-xs font-bold tracking-wide text-amber-900 uppercase dark:text-amber-300">
              <.icon name="hero-exclamation-triangle-mini" class="size-4 shrink-0" />
              <span>{gettext("Pitfalls")}</span>
            </div>

            <ul class="mt-2 space-y-1.5">
              <li
                :for={{pf_html, pf_idx} <- Enum.with_index(alg.pitfalls_html)}
                class="flex items-start gap-2"
              >
                <span
                  class="mt-2 size-1.5 shrink-0 rounded-full bg-amber-600 dark:bg-amber-400"
                  aria-hidden="true"
                />
                <.md
                  id={"alg-#{alg.id}-pitfall-#{pf_idx}"}
                  content={pf_html}
                  locale={@locale}
                  class="text-amber-950 dark:text-amber-100"
                />
              </li>
            </ul>
          </aside>
        </div>
      </article>
    </div>
    """
  end

  attr :href, :string, required: true
  attr :id, :string, required: true

  defp practise_cta(assigns) do
    ~H"""
    <.link
      id={@id}
      patch={@href}
      class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 dark:bg-teal-600 dark:hover:bg-teal-500 dark:focus-visible:ring-teal-400"
    >
      <span>{gettext("Practise this")}</span> <.icon name="hero-arrow-right-micro" class="size-4" />
    </.link>
    """
  end
end
