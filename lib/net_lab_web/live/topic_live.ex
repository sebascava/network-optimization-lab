defmodule NetLabWeb.TopicLive do
  @moduledoc """
  Topic study screen (`/topics/:slug/:tab`) with six tabs:
  - `essentials`: key exam takeaways, typical mistakes, and exercises overview
  - `theory`: rendered Markdown + KaTeX with in-page Table of Contents
  - `algorithms`: step-by-step procedures, stopping conditions, and pitfalls
  - `notation`: symbol reference table and three seeded interactive drills
  - `examples`: step-by-step worked examples with live SVG graph highlights and Show All
  - `flashcards`: interactive flip deck combining concept cards and notation symbols
  """
  use NetLabWeb, :live_view

  alias NetLab.{Content, Drills, Progress}
  alias NetLab.Content.Topic

  @valid_tabs ~w(essentials theory algorithms notation examples practice flashcards code_lab)
  @default_seed 104_729

  @impl true
  def mount(_params, _session, socket) do
    index_by_slug = Map.new(Content.index(), &{&1.slug, &1})
    ready_topics = Content.topics()

    socket =
      socket
      |> assign(:index_by_slug, index_by_slug)
      |> assign(:ready_topics, ready_topics)
      |> assign(:topic, nil)
      |> assign(:active_tab, "essentials")
      |> assign(:drill, nil)
      |> assign(:drill_mode, :mixed)
      |> assign(:drill_seed, @default_seed)
      |> assign(:drill_selected, nil)
      |> assign(:drill_answered, 0)
      |> assign(:drill_correct, 0)
      |> assign(:we_index, 0)
      |> assign(:we_revealed, 1)
      |> assign(:we_active_step, 1)
      |> assign(:fc_filter, "all")
      |> assign(:fc_cards, [])
      |> assign(:fc_index, 0)
      |> assign(:fc_flipped?, false)
      |> assign(:fc_seed, @default_seed)

    {:ok, socket}
  end

  @impl true
  def handle_params(%{"slug" => slug} = params, _uri, socket) do
    topic =
      case Content.topic(slug) do
        {:ok, %Topic{} = t} -> t
        :error -> raise NetLabWeb.NotFoundError, "Topic not found: #{slug}"
      end

    same_topic? = match?(%Topic{slug: ^slug}, socket.assigns.topic)

    socket =
      if same_topic? do
        socket
      else
        init_topic_state(socket, topic)
      end

    raw_tab = params["tab"]

    {active_tab, redirect_canonical?} =
      cond do
        is_nil(raw_tab) -> {"essentials", false}
        raw_tab in @valid_tabs -> {raw_tab, false}
        true -> {"essentials", true}
      end

    drill_mode = Drills.parse_mode(params["drill"])
    drill_seed = Drills.parse_seed(params["seed"], socket.assigns.drill_seed)

    socket =
      socket
      |> assign(:topic, topic)
      |> assign(:active_tab, active_tab)
      |> assign(:page_title, Content.t(topic.title, socket.assigns.locale))
      |> maybe_refresh_drill(topic, drill_mode, drill_seed)

    if redirect_canonical? do
      {:noreply,
       push_patch(socket,
         to: ~p"/topics/#{topic.slug}/essentials?lang=#{socket.assigns.locale}"
       )}
    else
      {:noreply, socket}
    end
  end

  def on_progress_loaded(socket) do
    case socket.assigns.topic do
      %Topic{} = topic ->
        cards = build_flashcards(topic, socket.assigns.fc_filter, socket.assigns.progress)
        idx = clamp_index(socket.assigns.fc_index, length(cards))
        socket |> assign(:fc_cards, cards) |> assign(:fc_index, idx)

      _ ->
        socket
    end
  end

  defp init_topic_state(socket, %Topic{} = topic) do
    cards = build_flashcards(topic, "all", socket.assigns.progress)

    socket
    |> assign(:we_index, 0)
    |> assign(:we_revealed, 1)
    |> assign(:we_active_step, 1)
    |> assign(:fc_filter, "all")
    |> assign(:fc_cards, cards)
    |> assign(:fc_index, 0)
    |> assign(:fc_flipped?, false)
    |> assign(:fc_seed, @default_seed)
    |> assign(:drill_answered, 0)
    |> assign(:drill_correct, 0)
  end

  defp maybe_refresh_drill(socket, %Topic{} = topic, mode, seed) do
    current = socket.assigns.drill

    needs_new? =
      is_nil(current) or
        current.topic_slug != topic.slug or
        current.mode != mode or
        current.seed != seed

    if needs_new? do
      drill = Drills.generate(topic.slug, mode, seed)

      socket
      |> assign(:drill_mode, mode)
      |> assign(:drill_seed, seed)
      |> assign(:drill, drill)
      |> assign(:drill_selected, nil)
    else
      socket
    end
  end

  # ==========================================================================
  # Interactive Events:Worked Examples, Notation Drills, Flashcards
  # ==========================================================================

  @impl true
  def handle_event("we_select", %{"index" => idx_str}, socket) do
    max_idx = max(length(socket.assigns.topic.worked_examples) - 1, 0)
    idx = parse_bounded_int(idx_str, 0, max_idx, 0)

    {:noreply,
     socket
     |> assign(:we_index, idx)
     |> assign(:we_revealed, 1)
     |> assign(:we_active_step, 1)}
  end

  def handle_event("we_next_step", _params, socket) do
    case current_worked_example(socket) do
      nil ->
        {:noreply, socket}

      we ->
        total = length(we.steps)
        active = socket.assigns.we_active_step
        revealed = socket.assigns.we_revealed

        socket =
          cond do
            active < revealed ->
              assign(socket, :we_active_step, active + 1)

            revealed < total ->
              socket
              |> assign(:we_revealed, revealed + 1)
              |> assign(:we_active_step, revealed + 1)

            true ->
              socket
          end

        {:noreply, socket}
    end
  end

  def handle_event("we_prev_step", _params, socket) do
    active = max(socket.assigns.we_active_step - 1, 1)
    {:noreply, assign(socket, :we_active_step, active)}
  end

  def handle_event("we_focus_step", %{"step" => step_str}, socket) do
    step =
      parse_bounded_int(step_str, 1, socket.assigns.we_revealed, socket.assigns.we_active_step)

    {:noreply, assign(socket, :we_active_step, step)}
  end

  def handle_event("we_show_all", _params, socket) do
    case current_worked_example(socket) do
      nil ->
        {:noreply, socket}

      we ->
        total = length(we.steps)

        {:noreply,
         socket
         |> assign(:we_revealed, total)
         |> assign(:we_active_step, total)}
    end
  end

  def handle_event("we_reset", _params, socket) do
    {:noreply,
     socket
     |> assign(:we_revealed, 1)
     |> assign(:we_active_step, 1)}
  end

  def handle_event("drill_select", %{"index" => idx_str}, socket) do
    if not is_nil(socket.assigns.drill_selected) do
      {:noreply, socket}
    else
      drill = socket.assigns.drill
      max_idx = max(length(drill.options) - 1, 0)
      idx = parse_bounded_int(idx_str, 0, max_idx, -1)

      if idx >= 0 do
        correct? = idx == drill.correct_index

        socket =
          socket
          |> assign(:drill_selected, idx)
          |> update(:drill_answered, &(&1 + 1))
          |> update(:drill_correct, &if(correct?, do: &1 + 1, else: &1))

        socket =
          case Map.get(drill, :notation_key) do
            key when is_binary(key) and key != "" ->
              {updated_progress, delta} =
                Progress.record_leitner_review(
                  socket.assigns.progress,
                  "notation",
                  key,
                  correct?
                )

              socket = assign(socket, :progress, updated_progress)

              if connected?(socket),
                do: push_event(socket, "progress:save", delta),
                else: socket

            _ ->
              socket
          end

        {:noreply, socket}
      else
        {:noreply, socket}
      end
    end
  end

  def handle_event("drill_next", _params, socket) do
    next_seed = Drills.next_seed(socket.assigns.drill_seed)
    mode_str = Drills.mode_to_param(socket.assigns.drill_mode)
    slug = socket.assigns.topic.slug
    locale = socket.assigns.locale

    {:noreply,
     push_patch(socket,
       to: ~p"/topics/#{slug}/notation?drill=#{mode_str}&seed=#{next_seed}&lang=#{locale}"
     )}
  end

  def handle_event("fc_flip", _params, socket) do
    {:noreply, update(socket, :fc_flipped?, &(not &1))}
  end

  def handle_event("fc_next", _params, socket) do
    total = length(socket.assigns.fc_cards)

    if total == 0 do
      {:noreply, socket}
    else
      next_idx = rem(socket.assigns.fc_index + 1, total)
      {:noreply, socket |> assign(:fc_index, next_idx) |> assign(:fc_flipped?, false)}
    end
  end

  def handle_event("fc_prev", _params, socket) do
    total = length(socket.assigns.fc_cards)

    if total == 0 do
      {:noreply, socket}
    else
      prev_idx = rem(socket.assigns.fc_index - 1 + total, total)
      {:noreply, socket |> assign(:fc_index, prev_idx) |> assign(:fc_flipped?, false)}
    end
  end

  def handle_event("fc_filter", %{"filter" => filter}, socket) do
    valid_filter = if filter in ~w(all due concepts notation), do: filter, else: "all"
    cards = build_flashcards(socket.assigns.topic, valid_filter, socket.assigns.progress)

    {:noreply,
     socket
     |> assign(:fc_filter, valid_filter)
     |> assign(:fc_cards, cards)
     |> assign(:fc_index, 0)
     |> assign(:fc_flipped?, false)}
  end

  def handle_event("fc_grade", %{"result" => result}, socket)
      when result in ["again", "good"] do
    case Enum.at(socket.assigns.fc_cards, socket.assigns.fc_index) do
      nil ->
        {:noreply, socket}

      card ->
        remembered? = result == "good"

        {updated_progress, delta} =
          Progress.record_leitner_review(
            socket.assigns.progress,
            card.section,
            card.progress_key,
            remembered?
          )

        socket =
          socket
          |> assign(:progress, updated_progress)
          |> then(fn s ->
            if connected?(s), do: push_event(s, "progress:save", delta), else: s
          end)

        socket =
          if socket.assigns.fc_filter == "due" do
            remaining = build_flashcards(socket.assigns.topic, "due", updated_progress)
            next_idx = clamp_index(socket.assigns.fc_index, length(remaining))

            socket
            |> assign(:fc_cards, remaining)
            |> assign(:fc_index, next_idx)
            |> assign(:fc_flipped?, false)
          else
            total = length(socket.assigns.fc_cards)
            next_idx = if total > 0, do: rem(socket.assigns.fc_index + 1, total), else: 0

            socket
            |> assign(:fc_index, next_idx)
            |> assign(:fc_flipped?, false)
          end

        {:noreply, socket}
    end
  end

  def handle_event("fc_shuffle", _params, socket) do
    next_seed = Drills.next_seed(socket.assigns.fc_seed)
    rng = :rand.seed_s(:exsss, {next_seed, next_seed + 11, next_seed + 29})

    {keyed, _rng} =
      Enum.map_reduce(socket.assigns.fc_cards, rng, fn card, r ->
        {w, r2} = :rand.uniform_s(1_000_000_000, r)
        {{w, card}, r2}
      end)

    shuffled = keyed |> Enum.sort_by(&elem(&1, 0)) |> Enum.map(&elem(&1, 1))

    {:noreply,
     socket
     |> assign(:fc_seed, next_seed)
     |> assign(:fc_cards, shuffled)
     |> assign(:fc_index, 0)
     |> assign(:fc_flipped?, false)}
  end

  # ==========================================================================
  # Render
  # ==========================================================================

  @impl true
  def render(assigns) do
    tabs = topic_tabs(assigns.topic, assigns.locale)
    {prev_topic, next_topic} = adjacent_ready_topics(assigns.ready_topics, assigns.topic.slug)

    assigns =
      assigns
      |> assign(:tabs, tabs)
      |> assign(:prev_topic, prev_topic)
      |> assign(:next_topic, next_topic)
      |> assign(
        :practice_cta_href,
        ~p"/topics/#{assigns.topic.slug}/practice?lang=#{assigns.locale}"
      )

    ~H"""
    <Layouts.app
      flash={@flash}
      locale={@locale}
      current_path={@current_path}
      progress_notice={@progress_notice}
    >
      <div
        id={"topic-screen-#{@topic.slug}"}
        phx-hook="Shortcuts"
        data-shortcut-mode={@active_tab}
        class="space-y-8"
      >
        <!-- Breadcrumb & Topic Header -->
        <header class="space-y-4">
          <div class="flex flex-wrap items-center justify-between gap-2 text-xs text-slate-500 dark:text-slate-400">
            <.link
              navigate={~p"/?lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 font-medium text-slate-600 transition hover:text-teal-700 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:text-slate-400 dark:hover:text-teal-300"
            >
              <.icon name="hero-arrow-left-micro" class="size-4" />
              <span>{gettext("All topics")}</span>
            </.link>

            <span class="nol-mono font-semibold text-teal-700 dark:text-teal-400">
              {gettext("Topic %{order}", order: @topic.order)}
            </span>
          </div>

          <div class="space-y-2.5">
            <h1 class="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl dark:text-slate-100">
              <.localized field={@topic.title} locale={@locale} />
            </h1>

            <.md
              id={"topic-intro-summary-#{@topic.slug}"}
              content={@topic.summary_html}
              locale={@locale}
              class="text-sm text-slate-600 sm:text-base dark:text-slate-300"
            />

            <div
              :if={@topic.prerequisites != []}
              class="flex flex-wrap items-center gap-2 pt-1 text-xs text-slate-500 dark:text-slate-400"
            >
              <span class="font-medium">{gettext("Prerequisites:")}</span>
              <.prerequisite_chip
                :for={pre_slug <- @topic.prerequisites}
                slug={pre_slug}
                entry={Map.get(@index_by_slug, pre_slug)}
                locale={@locale}
              />
            </div>
          </div>

          <!-- Section Tabs -->
          <nav
            aria-label={gettext("Topic sections")}
            class="nol-tab-scroll border-b border-slate-200 pt-2 dark:border-slate-800"
          >
            <ul class="-mb-px flex min-w-max items-center gap-1 sm:gap-2">
              <li :for={tab <- @tabs}>
                <.link
                  id={"tab-link-#{tab.id}"}
                  patch={tab.href}
                  aria-current={if @active_tab == tab.id, do: "page", else: nil}
                  class={[
                    "inline-flex items-center gap-2 border-b-2 px-3 py-2.5 text-sm font-semibold whitespace-nowrap transition-colors focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-inset dark:focus-visible:ring-teal-400",
                    if(@active_tab == tab.id,
                      do: "border-teal-700 text-teal-800 dark:border-teal-400 dark:text-teal-300",
                      else:
                        "border-transparent text-slate-600 hover:border-slate-300 hover:text-slate-900 dark:text-slate-400 dark:hover:border-slate-700 dark:hover:text-slate-100"
                    )
                  ]}
                >
                  <span>{tab.label}</span>
                  <span
                    :if={tab.count}
                    class="nol-mono rounded-full bg-slate-100 px-1.5 py-0.5 text-[11px] font-semibold text-slate-600 dark:bg-slate-800 dark:text-slate-400"
                  >
                    {tab.count}
                  </span>
                </.link>
              </li>
            </ul>
          </nav>
        </header>

        <!-- Active Tab Content -->
        <div>
          <%= case @active_tab do %>
            <% "essentials" -> %>
              <.essentials_tab
                topic={@topic}
                locale={@locale}
                practice_href={@practice_cta_href}
              />
            <% "theory" -> %>
              <.theory_tab
                topic={@topic}
                locale={@locale}
                practice_href={@practice_cta_href}
              />
            <% "algorithms" -> %>
              <.algorithms_tab
                topic={@topic}
                locale={@locale}
                practice_href={@practice_cta_href}
              />
            <% "notation" -> %>
              <.notation_tab
                topic={@topic}
                locale={@locale}
                drill={@drill}
                drill_mode={@drill_mode}
                drill_seed={@drill_seed}
                drill_selected={@drill_selected}
                drill_answered={@drill_answered}
                drill_correct={@drill_correct}
              />
            <% "examples" -> %>
              <.examples_tab
                topic={@topic}
                locale={@locale}
                we_index={@we_index}
                we_revealed={@we_revealed}
                we_active_step={@we_active_step}
              />
            <% "practice" -> %>
              <.practice_tab topic={@topic} locale={@locale} />
            <% "flashcards" -> %>
              <.flashcards_tab
                topic={@topic}
                locale={@locale}
                progress={@progress}
                fc_filter={@fc_filter}
                fc_cards={@fc_cards}
                fc_index={@fc_index}
                fc_flipped?={@fc_flipped?}
              />
            <% "code_lab" -> %>
              <.code_lab_tab topic={@topic} locale={@locale} progress={@progress} />
          <% end %>
        </div>

        <!-- Topic Footer Navigation -->
        <nav
          :if={@prev_topic || @next_topic}
          aria-label={gettext("Adjacent topics")}
          class="flex flex-wrap items-center justify-between gap-4 border-t border-slate-200 pt-6 dark:border-slate-800"
        >
          <div>
            <.link
              :if={@prev_topic}
              navigate={~p"/topics/#{@prev_topic.slug}/#{@active_tab}?lang=#{@locale}"}
              class="inline-flex items-center gap-2 rounded-lg border border-slate-200 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300 dark:hover:border-teal-500 dark:hover:text-teal-300"
            >
              <.icon name="hero-arrow-left-micro" class="size-4" />
              <span><.localized field={@prev_topic.title} locale={@locale} /></span>
            </.link>
          </div>

          <div>
            <.link
              :if={@next_topic}
              navigate={~p"/topics/#{@next_topic.slug}/#{@active_tab}?lang=#{@locale}"}
              class="inline-flex items-center gap-2 rounded-lg border border-slate-200 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 transition hover:border-teal-500 hover:text-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300 dark:hover:border-teal-500 dark:hover:text-teal-300"
            >
              <span><.localized field={@next_topic.title} locale={@locale} /></span>
              <.icon name="hero-arrow-right-micro" class="size-4" />
            </.link>
          </div>
        </nav>
      </div>
    </Layouts.app>
    """
  end

  # ==========================================================================
  # Tab 1: Essentials
  # ==========================================================================

  defp essentials_tab(assigns) do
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
                <.level_badge level={ex.level} />
                <.minutes_badge minutes={ex.minutes} />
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

  defp theory_tab(assigns) do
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

  defp algorithms_tab(assigns) do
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

  # ==========================================================================
  # Tab 4: Notation (Symbol Table + 3 Seeded Drills)
  # ==========================================================================

  defp notation_tab(assigns) do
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

  defp examples_tab(assigns) do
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

  defp flashcards_tab(assigns) do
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
            <.icon name="hero-chevron-left-micro" class="size-4" />
            <span>{gettext("Previous")}</span>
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
            <span>{gettext("Next")}</span>
            <.icon name="hero-chevron-right-micro" class="size-4" />
          </button>
        </div>
      </div>
    </div>
    """
  end

  # ==========================================================================
  # Tab 6: Practice (Static Exercises & Seeded Generators)
  # ==========================================================================

  defp practice_tab(assigns) do
    ~H"""
    <div id="panel-practice" class="space-y-8">
      <div class="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100">
            {gettext("Practice exercises & random generators")}
          </h2>
          <p class="text-xs text-slate-600 dark:text-slate-400">
            {gettext("Solve fixed exam-style problems or generate unlimited seeded instances.")}
          </p>
        </div>

        <.link
          id="topic-open-practice-hub"
          navigate={~p"/practice?topic=#{@topic.slug}&lang=#{@locale}"}
          class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200 dark:hover:border-teal-500"
        >
          <span>{gettext("Filter in Practice hub")}</span>
          <.icon name="hero-arrow-right-micro" class="size-4" />
        </.link>
      </div>

      <!-- Static Exercises -->
      <section :if={@topic.exercises != []} class="space-y-3">
        <h3 class="text-sm font-bold tracking-wide text-slate-700 uppercase dark:text-slate-300">
          {gettext("Static exercises")}
        </h3>
        <div class="grid gap-3.5 sm:grid-cols-2">
          <.link
            :for={ex <- @topic.exercises}
            id={"topic-practice-ex-#{ex.id}"}
            navigate={~p"/topics/#{@topic.slug}/practice/#{ex.id}?lang=#{@locale}"}
            class="group flex flex-col justify-between gap-3 rounded-xl border border-slate-200 bg-white p-5 shadow-2xs transition hover:border-teal-500 hover:shadow-sm dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500"
          >
            <div class="space-y-2">
              <div class="flex flex-wrap items-center gap-2">
                <.level_badge level={ex.level} />
                <.minutes_badge minutes={ex.minutes} />
                <.exercise_type_badge type={ex.type} />
              </div>
              <h4 class="text-base font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
                <.localized field={ex.title} locale={@locale} />
              </h4>
            </div>
          </.link>
        </div>
      </section>

      <!-- Random Generators -->
      <section :if={@topic.generators != []} class="space-y-3">
        <h3 class="text-sm font-bold tracking-wide text-slate-700 uppercase dark:text-slate-300">
          {gettext("Unlimited random generators")}
        </h3>
        <div class="grid gap-3.5 sm:grid-cols-2">
          <.link
            :for={gen <- @topic.generators}
            id={"topic-practice-gen-#{gen.id}"}
            navigate={~p"/topics/#{@topic.slug}/practice/gen/#{gen.id}?seed=1&lang=#{@locale}"}
            class="group flex flex-col justify-between gap-3 rounded-xl border border-teal-200 bg-teal-50/30 p-5 shadow-2xs transition hover:border-teal-500 hover:bg-teal-50/60 dark:border-teal-800/60 dark:bg-teal-950/20 dark:hover:border-teal-500"
          >
            <div class="space-y-2">
              <div class="flex flex-wrap items-center justify-between gap-2">
                <div class="flex flex-wrap items-center gap-2">
                  <.level_badge level={gen.level} />
                  <.minutes_badge minutes={gen.minutes} />
                  <.exercise_type_badge type={gen.type} />
                </div>
                <span class="inline-flex items-center gap-1 rounded-full bg-teal-100 px-2 py-0.5 text-[11px] font-bold text-teal-800 dark:bg-teal-900/70 dark:text-teal-200">
                  <.icon name="hero-sparkles-micro" class="size-3" />
                  <span>{gettext("Generator")}</span>
                </span>
              </div>
              <h4 class="text-base font-semibold text-slate-900 group-hover:text-teal-700 dark:text-slate-100 dark:group-hover:text-teal-300">
                <.localized field={gen.title} locale={@locale} />
              </h4>
            </div>
          </.link>
        </div>
      </section>
    </div>
    """
  end

  # ==========================================================================
  # Tab 8: Code Lab Links for Topic
  # ==========================================================================

  defp code_lab_tab(assigns) do
    code_exercises = Content.code_exercises(assigns.topic.slug)
    assigns = assign(assigns, :code_exercises, code_exercises)

    ~H"""
    <div id="panel-code-lab" class="space-y-6">
      <div class="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100">
            {gettext("Python Code Lab for this topic")}
          </h2>
          <p class="text-xs text-slate-600 dark:text-slate-400">
            {gettext(
              "Optional browser-only Python exercises with worked examples, automated tests, and Jupyter notebook export."
            )}
          </p>
        </div>

        <.link
          id="topic-open-code-lab-hub"
          navigate={~p"/code-lab?topic=#{@topic.slug}&lang=#{@locale}"}
          class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 shadow-2xs transition hover:border-teal-500 hover:text-teal-800 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200"
        >
          <span>{gettext("Open Code Lab hub")}</span>
          <.icon name="hero-arrow-right-micro" class="size-4" />
        </.link>
      </div>

      <p
        :if={@code_exercises == []}
        class="rounded-xl border border-slate-200 bg-white p-6 text-sm text-slate-600 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-400"
      >
        {gettext("No Code Lab exercises are published for this topic yet.")}
      </p>

      <div :if={@code_exercises != []} class="grid gap-3.5 sm:grid-cols-2">
        <%= for ex <- @code_exercises do %>
          <% passed? = get_in(@progress, ["code_lab", "#{ex.topic}/#{ex.id}", "passed"]) == true %>
          <article
            id={"topic-code-ex-#{ex.id}"}
            class="flex flex-col justify-between gap-3 rounded-xl border border-slate-200 bg-white p-5 shadow-2xs transition hover:border-teal-500 hover:shadow-sm dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500"
          >
            <div class="space-y-2">
              <div class="flex flex-wrap items-center justify-between gap-2">
                <div class="flex flex-wrap items-center gap-1.5">
                  <.minutes_badge minutes={ex.minutes} />
                  <span
                    :for={pkg <- ex.packages}
                    class="nol-mono rounded bg-slate-100 px-1.5 py-0.5 text-[11px] font-medium text-slate-700 dark:bg-slate-800 dark:text-slate-300"
                  >
                    {pkg}
                  </span>
                </div>
                <span
                  :if={passed?}
                  class="inline-flex items-center gap-1 rounded-full bg-emerald-50 px-2 py-0.5 text-[11px] font-semibold text-emerald-800 dark:bg-emerald-950/70 dark:text-emerald-300"
                >
                  <.icon name="hero-check-circle-micro" class="size-3" />
                  <span>{gettext("Passed")}</span>
                </span>
              </div>

              <.link
                id={"topic-code-link-#{ex.id}"}
                navigate={~p"/code-lab/#{ex.topic}/#{ex.id}?lang=#{@locale}"}
                class="block text-base font-semibold text-slate-900 hover:text-teal-700 dark:text-slate-100 dark:hover:text-teal-300"
              >
                <.localized field={ex.title} locale={@locale} />
              </.link>

              <.md
                id={"topic-code-goal-#{ex.id}"}
                content={ex.goal_html}
                locale={@locale}
                compact={true}
                class="text-xs text-slate-600 dark:text-slate-400"
              />
            </div>

            <div class="flex items-center justify-between border-t border-slate-100 pt-3 dark:border-slate-800">
              <a
                href={Content.notebook_path(ex, @locale)}
                download
                class="inline-flex items-center gap-1 text-xs font-semibold text-slate-600 hover:text-teal-700 dark:text-slate-400 dark:hover:text-teal-300"
              >
                <.icon name="hero-arrow-down-tray-micro" class="size-3.5" />
                <span>.ipynb</span>
              </a>
              <.link
                navigate={~p"/code-lab/#{ex.topic}/#{ex.id}?lang=#{@locale}"}
                class="inline-flex items-center gap-1 text-xs font-semibold text-teal-700 hover:underline dark:text-teal-400"
              >
                <span>{gettext("Open exercise")}</span>
                <.icon name="hero-arrow-right-micro" class="size-3.5" />
              </.link>
            </div>
          </article>
        <% end %>
      </div>
    </div>
    """
  end

  # ==========================================================================
  # Shared Small Subcomponents & Helpers
  # ==========================================================================

  attr :href, :string, required: true
  attr :id, :string, required: true

  defp practise_cta(assigns) do
    ~H"""
    <.link
      id={@id}
      patch={@href}
      class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 dark:bg-teal-600 dark:hover:bg-teal-500 dark:focus-visible:ring-teal-400"
    >
      <span>{gettext("Practise this")}</span>
      <.icon name="hero-arrow-right-micro" class="size-4" />
    </.link>
    """
  end

  attr :slug, :string, required: true
  attr :entry, :any, default: nil
  attr :locale, :string, required: true

  defp prerequisite_chip(%{entry: %{status: :ready}} = assigns) do
    ~H"""
    <.link
      navigate={~p"/topics/#{@slug}/essentials?lang=#{@locale}"}
      class="rounded-full bg-teal-50 px-2.5 py-0.5 font-medium text-teal-800 transition hover:bg-teal-100 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:bg-teal-950 dark:text-teal-300"
    >
      <.localized field={@entry.title} locale={@locale} />
    </.link>
    """
  end

  defp prerequisite_chip(%{entry: %{title: _}} = assigns) do
    ~H"""
    <span class="rounded-full bg-slate-100 px-2.5 py-0.5 text-slate-600 dark:bg-slate-800 dark:text-slate-400">
      <.localized field={@entry.title} locale={@locale} />
    </span>
    """
  end

  defp prerequisite_chip(assigns) do
    ~H"""
    <span class="nol-mono rounded-full bg-slate-100 px-2.5 py-0.5 text-slate-600 dark:bg-slate-800 dark:text-slate-400">
      {@slug}
    </span>
    """
  end

  defp topic_tabs(%Topic{} = topic, locale) do
    fc_total = length(topic.flashcards) + length(topic.notation)
    code_total = length(Content.code_exercises(topic.slug))

    base = [
      %{
        id: "essentials",
        label: gettext("Essentials"),
        count: nil,
        href: ~p"/topics/#{topic.slug}/essentials?lang=#{locale}"
      },
      %{
        id: "theory",
        label: gettext("Theory"),
        count: nil,
        href: ~p"/topics/#{topic.slug}/theory?lang=#{locale}"
      },
      %{
        id: "algorithms",
        label: gettext("Algorithms"),
        count: length(topic.algorithms),
        href: ~p"/topics/#{topic.slug}/algorithms?lang=#{locale}"
      },
      %{
        id: "notation",
        label: gettext("Notation"),
        count: length(topic.notation),
        href: ~p"/topics/#{topic.slug}/notation?lang=#{locale}"
      },
      %{
        id: "examples",
        label: gettext("Worked examples"),
        count: length(topic.worked_examples),
        href: ~p"/topics/#{topic.slug}/examples?lang=#{locale}"
      },
      %{
        id: "practice",
        label: gettext("Practice"),
        count: length(topic.exercises) + length(topic.generators),
        href: ~p"/topics/#{topic.slug}/practice?lang=#{locale}"
      },
      %{
        id: "flashcards",
        label: gettext("Flashcards"),
        count: fc_total,
        href: ~p"/topics/#{topic.slug}/flashcards?lang=#{locale}"
      }
    ]

    if code_total > 0 do
      base ++
        [
          %{
            id: "code_lab",
            label: gettext("Code Lab"),
            count: code_total,
            href: ~p"/topics/#{topic.slug}/code_lab?lang=#{locale}"
          }
        ]
    else
      base
    end
  end

  defp adjacent_ready_topics(ready_topics, slug) do
    case Enum.find_index(ready_topics, &(&1.slug == slug)) do
      nil ->
        {nil, nil}

      idx ->
        prev = if idx > 0, do: Enum.at(ready_topics, idx - 1), else: nil
        next = Enum.at(ready_topics, idx + 1)
        {prev, next}
    end
  end

  defp current_worked_example(socket) do
    Enum.at(socket.assigns.topic.worked_examples, socket.assigns.we_index)
  end

  defp build_flashcards(%Topic{} = topic, filter, progress) do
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

  defp clamp_index(_idx, 0), do: 0
  defp clamp_index(idx, total) when idx >= total, do: total - 1
  defp clamp_index(idx, _total) when idx < 0, do: 0
  defp clamp_index(idx, _total), do: idx

  defp parse_bounded_int(val, min_v, max_v, default) when is_binary(val) do
    case Integer.parse(String.trim(val)) do
      {n, ""} when n >= min_v and n <= max_v -> n
      _ -> default
    end
  end

  defp parse_bounded_int(val, min_v, max_v, _default)
       when is_integer(val) and val >= min_v and val <= max_v,
       do: val

  defp parse_bounded_int(_val, _min_v, _max_v, default), do: default
end
