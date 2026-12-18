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
  import NetLabWeb.TopicLive.{InteractiveTabs, PracticeTabs, StudyTabs}

  @valid_tabs ~w(essentials theory algorithms notation examples practice flashcards code_lab)
  @default_seed 104_729

  @impl true
  def mount(_params, _session, socket) do
    index_by_slug = Content.index_by_slug()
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
  # Shared Small Subcomponents & Helpers
  # ==========================================================================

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
