defmodule NetLabWeb.FlashcardsLive do
  @moduledoc """
  Cross-topic Flashcards & Spaced-Repetition Hub (`/flashcards`) combining concept
  flashcards and notation items from all ready topics with Leitner boxes `1..5`
  (intervals `1, 2, 4, 8, 16` days).
  """
  use NetLabWeb, :live_view

  alias NetLab.{Content, Drills, Progress}
  alias NetLab.Content.Topic

  @valid_filters ~w(due all)
  @valid_kinds ~w(all concepts notation)
  @default_seed 104_729

  @impl true
  def mount(_params, _session, socket) do
    topics = Content.topics()
    topic_slugs = MapSet.new(topics, & &1.slug)
    all_cards = build_all_cards(topics)

    socket =
      socket
      |> assign(:topics, topics)
      |> assign(:topic_slugs, topic_slugs)
      |> assign(:all_cards, all_cards)
      |> assign(:filter, "due")
      |> assign(:topic_filter, "all")
      |> assign(:kind_filter, "all")
      |> assign(:cards, all_cards)
      |> assign(:index, 0)
      |> assign(:flipped?, false)
      |> assign(:seed, @default_seed)
      |> assign(:reviewed_today_session, 0)
      |> assign(:box_counts, compute_box_counts(all_cards, socket.assigns.progress))

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filter = if params["filter"] in @valid_filters, do: params["filter"], else: "due"

    topic_filter =
      if is_binary(params["topic"]) and
           MapSet.member?(socket.assigns.topic_slugs, params["topic"]),
         do: params["topic"],
         else: "all"

    kind_filter = if params["kind"] in @valid_kinds, do: params["kind"], else: "all"

    socket =
      socket
      |> assign(:filter, filter)
      |> assign(:topic_filter, topic_filter)
      |> assign(:kind_filter, kind_filter)
      |> assign(:page_title, gettext("Flashcards"))
      |> refresh_deck(reset_index?: true)

    {:noreply, socket}
  end

  def on_progress_loaded(socket) do
    refresh_deck(socket, reset_index?: false)
  end

  @impl true
  def handle_event("filter_change", params, socket) do
    filter =
      if params["filter"] in @valid_filters, do: params["filter"], else: socket.assigns.filter

    topic_filter =
      cond do
        params["topic"] == "all" ->
          "all"

        is_binary(params["topic"]) and MapSet.member?(socket.assigns.topic_slugs, params["topic"]) ->
          params["topic"]

        true ->
          socket.assigns.topic_filter
      end

    kind_filter =
      if params["kind"] in @valid_kinds, do: params["kind"], else: socket.assigns.kind_filter

    query =
      [
        {"filter", filter},
        {"topic", topic_filter},
        {"kind", kind_filter},
        {"lang", socket.assigns.locale}
      ]
      |> Enum.reject(fn
        {"topic", "all"} -> true
        {"kind", "all"} -> true
        _ -> false
      end)
      |> URI.encode_query()

    {:noreply, push_patch(socket, to: "/flashcards?#{query}")}
  end

  def handle_event("fc_flip", _params, socket) do
    {:noreply, update(socket, :flipped?, &(not &1))}
  end

  def handle_event("fc_next", _params, socket) do
    total = length(socket.assigns.cards)

    if total == 0 do
      {:noreply, socket}
    else
      {:noreply,
       socket
       |> assign(:index, rem(socket.assigns.index + 1, total))
       |> assign(:flipped?, false)}
    end
  end

  def handle_event("fc_prev", _params, socket) do
    total = length(socket.assigns.cards)

    if total == 0 do
      {:noreply, socket}
    else
      {:noreply,
       socket
       |> assign(:index, rem(socket.assigns.index - 1 + total, total))
       |> assign(:flipped?, false)}
    end
  end

  def handle_event("fc_shuffle", _params, socket) do
    next_seed = Drills.next_seed(socket.assigns.seed)
    rng = :rand.seed_s(:exsss, {next_seed, next_seed + 17, next_seed + 31})

    {keyed, _rng} =
      Enum.map_reduce(socket.assigns.cards, rng, fn card, r ->
        {w, r2} = :rand.uniform_s(1_000_000_000, r)
        {{w, card}, r2}
      end)

    shuffled = keyed |> Enum.sort_by(&elem(&1, 0)) |> Enum.map(&elem(&1, 1))

    {:noreply,
     socket
     |> assign(:seed, next_seed)
     |> assign(:cards, shuffled)
     |> assign(:index, 0)
     |> assign(:flipped?, false)}
  end

  def handle_event("fc_grade", %{"result" => result}, socket) when result in ["again", "good"] do
    case Enum.at(socket.assigns.cards, socket.assigns.index) do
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
          |> update(:reviewed_today_session, &(&1 + 1))
          |> then(fn s ->
            if connected?(s), do: push_event(s, "progress:save", delta), else: s
          end)

        socket =
          if socket.assigns.filter == "due" do
            refresh_deck(socket, reset_index?: false)
          else
            total = length(socket.assigns.cards)
            next_idx = if total > 0, do: rem(socket.assigns.index + 1, total), else: 0

            socket
            |> assign(:box_counts, compute_box_counts(socket.assigns.all_cards, updated_progress))
            |> assign(:index, next_idx)
            |> assign(:flipped?, false)
          end

        {:noreply, socket}
    end
  end

  # ==========================================================================
  # Deck Helpers
  # ==========================================================================

  defp refresh_deck(socket, opts) do
    cards =
      filter_cards(
        socket.assigns.all_cards,
        socket.assigns.filter,
        socket.assigns.topic_filter,
        socket.assigns.kind_filter,
        socket.assigns.progress
      )

    next_index =
      if Keyword.get(opts, :reset_index?, false) do
        0
      else
        clamp_index(socket.assigns.index, length(cards))
      end

    socket
    |> assign(:cards, cards)
    |> assign(:index, next_index)
    |> assign(:flipped?, false)
    |> assign(:box_counts, compute_box_counts(socket.assigns.all_cards, socket.assigns.progress))
  end

  defp build_all_cards(topics) do
    Enum.flat_map(topics, fn %Topic{} = topic ->
      concept_cards =
        Enum.map(topic.flashcards, fn fc ->
          %{
            id: "#{topic.slug}-fc-#{fc.id}",
            progress_key: "#{topic.slug}/#{fc.id}",
            section: "flashcards",
            source: :concept,
            topic_slug: topic.slug,
            topic_title: topic.title,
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
            id: "#{topic.slug}-not-#{ni.id}",
            progress_key: "#{topic.slug}/#{ni.id}",
            section: "notation",
            source: :notation,
            topic_slug: topic.slug,
            topic_title: topic.title,
            front_kind: :latex,
            front_html: nil,
            front_latex: ni.symbol,
            back_html: ni.meaning_html,
            subtitle: ni.read
          }
        end)

      concept_cards ++ notation_cards
    end)
  end

  defp filter_cards(all_cards, filter, topic_filter, kind_filter, progress) do
    all_cards
    |> Enum.filter(fn card ->
      (topic_filter == "all" or card.topic_slug == topic_filter) and
        (kind_filter == "all" or
           (kind_filter == "concepts" and card.source == :concept) or
           (kind_filter == "notation" and card.source == :notation)) and
        (filter == "all" or
           Progress.card_leitner_state(progress, card.source, card.progress_key).due?)
    end)
  end

  defp compute_box_counts(all_cards, progress) do
    base = %{0 => 0, 1 => 0, 2 => 0, 3 => 0, 4 => 0, 5 => 0, due: 0}

    Enum.reduce(all_cards, base, fn card, acc ->
      st = Progress.card_leitner_state(progress, card.source, card.progress_key)

      acc
      |> Map.update!(st.box, &(&1 + 1))
      |> Map.update!(:due, &if(st.due?, do: &1 + 1, else: &1))
    end)
  end

  defp clamp_index(_idx, 0), do: 0
  defp clamp_index(idx, total) when idx >= total, do: total - 1
  defp clamp_index(idx, _total) when idx < 0, do: 0
  defp clamp_index(idx, _total), do: idx

  # ==========================================================================
  # Render
  # ==========================================================================

  @impl true
  def render(assigns) do
    card = Enum.at(assigns.cards, assigns.index)
    total = length(assigns.cards)

    leitner =
      if card do
        Progress.card_leitner_state(assigns.progress, card.source, card.progress_key)
      else
        nil
      end

    assigns =
      assigns
      |> assign(:card, card)
      |> assign(:leitner, leitner)
      |> assign(:total, total)

    ~H"""
    <Layouts.app
      flash={@flash}
      locale={@locale}
      current_path={@current_path}
      progress_notice={@progress_notice}
    >
      <div
        id="flashcards-hub-screen"
        phx-hook="Shortcuts"
        data-shortcut-mode="flashcards"
        class="space-y-8"
      >
        <header class="space-y-2">
          <p class="text-xs font-semibold tracking-wider text-teal-700 uppercase dark:text-teal-400">
            {gettext("Spaced Repetition · Leitner Boxes 1–5")}
          </p>
          <div class="flex flex-wrap items-end justify-between gap-4">
            <h1 class="text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl dark:text-white">
              {gettext("Flashcards")}
            </h1>
            <p class="nol-tabular text-xs font-medium text-slate-600 dark:text-slate-400">
              {gettext("%{due} due today · %{reviewed} reviewed this session",
                due: @box_counts.due,
                reviewed: @reviewed_today_session
              )}
            </p>
          </div>
        </header>

        <!-- Leitner Box Overview Strip -->
        <section
          aria-label={gettext("Leitner box distribution")}
          class="grid grid-cols-3 gap-2 sm:grid-cols-6"
        >
          <div class="rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-center dark:border-slate-800 dark:bg-slate-900">
            <p class="text-[11px] font-semibold text-slate-500 uppercase dark:text-slate-400">
              {gettext("New")}
            </p>
            <p class="nol-mono mt-0.5 text-lg font-bold text-slate-900 dark:text-slate-100">
              {@box_counts[0]}
            </p>
          </div>
          <div
            :for={box <- 1..5}
            class="rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-center dark:border-slate-800 dark:bg-slate-900"
          >
            <p class="text-[11px] font-semibold text-teal-700 uppercase dark:text-teal-400">
              {gettext("Box %{box}", box: box)}
              <span class="nol-mono font-normal text-slate-400">
                · {Progress.leitner_interval_days(box)}d
              </span>
            </p>
            <p class="nol-mono mt-0.5 text-lg font-bold text-slate-900 dark:text-slate-100">
              {@box_counts[box]}
            </p>
          </div>
        </section>

        <!-- Filters -->
        <section class="rounded-2xl border border-slate-200 bg-white p-4 shadow-2xs sm:p-5 dark:border-slate-800 dark:bg-slate-900">
          <form
            id="flashcards-filter-form"
            phx-change="filter_change"
            class="grid gap-3 sm:grid-cols-3"
          >
            <div>
              <label
                for="fc-hub-filter"
                class="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300"
              >
                {gettext("Queue")}
              </label>
              <select id="fc-hub-filter" name="filter" class="nol-input w-full text-xs">
                <option value="due" selected={@filter == "due"}>
                  {gettext("Due today (%{count})", count: @box_counts.due)}
                </option>
                <option value="all" selected={@filter == "all"}>
                  {gettext("All cards (%{count})", count: length(@all_cards))}
                </option>
              </select>
            </div>

            <div>
              <label
                for="fc-hub-topic"
                class="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300"
              >
                {gettext("Topic")}
              </label>
              <select id="fc-hub-topic" name="topic" class="nol-input w-full text-xs">
                <option value="all" selected={@topic_filter == "all"}>
                  {gettext("All ready topics")}
                </option>
                <option
                  :for={t <- @topics}
                  value={t.slug}
                  selected={@topic_filter == t.slug}
                >
                  {Content.t(t.title, @locale)}
                </option>
              </select>
            </div>

            <div>
              <label
                for="fc-hub-kind"
                class="mb-1 block text-xs font-semibold text-slate-700 dark:text-slate-300"
              >
                {gettext("Card type")}
              </label>
              <select id="fc-hub-kind" name="kind" class="nol-input w-full text-xs">
                <option value="all" selected={@kind_filter == "all"}>
                  {gettext("Concepts & notation")}
                </option>
                <option value="concepts" selected={@kind_filter == "concepts"}>
                  {gettext("Concepts only")}
                </option>
                <option value="notation" selected={@kind_filter == "notation"}>
                  {gettext("Notation only")}
                </option>
              </select>
            </div>
          </form>
        </section>

        <!-- Empty Queue State -->
        <div
          :if={is_nil(@card)}
          id="fc-hub-empty"
          class="rounded-2xl border border-emerald-200 bg-emerald-50/60 p-8 text-center space-y-3 dark:border-emerald-900/60 dark:bg-emerald-950/30"
        >
          <p class="text-base font-semibold text-emerald-900 dark:text-emerald-200">
            {if @filter == "due",
              do: gettext("You are caught up! No cards are due for this selection."),
              else: gettext("No flashcards match these filters.")}
          </p>
          <div class="flex flex-wrap justify-center gap-2">
            <.link
              :if={@filter == "due"}
              patch={~p"/flashcards?filter=all&lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-2 text-xs font-semibold text-white hover:bg-teal-800 dark:bg-teal-600"
            >
              {gettext("Browse all cards")}
            </.link>
            <.link
              navigate={~p"/practice?sort=weak&lang=#{@locale}"}
              class="inline-flex items-center gap-1.5 rounded-lg border border-slate-300 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 hover:border-teal-500 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200"
            >
              {gettext("Practise weak spots")}
            </.link>
          </div>
        </div>

        <!-- Active Card Deck -->
        <div :if={@card} class="mx-auto max-w-2xl space-y-4">
          <div class="flex flex-wrap items-center justify-between gap-2 text-xs">
            <div class="flex flex-wrap items-center gap-2">
              <.link
                navigate={~p"/topics/#{@card.topic_slug}/essentials?lang=#{@locale}"}
                class="rounded-full bg-slate-100 px-2.5 py-0.5 font-semibold text-slate-700 hover:text-teal-800 dark:bg-slate-800 dark:text-slate-300"
              >
                <.localized field={@card.topic_title} locale={@locale} />
              </.link>
              <span
                id="fc-hub-leitner-badge"
                class={[
                  "inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 font-semibold",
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

            <button
              :if={@total > 1}
              id="fc-hub-shuffle"
              type="button"
              phx-click="fc_shuffle"
              class="inline-flex items-center gap-1 rounded-lg border border-slate-200 bg-white px-2.5 py-1 text-xs font-semibold text-slate-700 hover:border-teal-500 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-300"
            >
              <.icon name="hero-arrows-right-left-micro" class="size-3.5" />
              <span>{gettext("Shuffle")}</span>
            </button>
          </div>

          <div class="nol-flashcard-scene">
            <div
              id={"hub-flashcard-#{@card.id}"}
              phx-click="fc_flip"
              data-flipped={to_string(@flipped?)}
              class="nol-flashcard cursor-pointer"
            >
              <div
                class="nol-flashcard-face nol-flashcard-front"
                aria-hidden={to_string(@flipped?)}
              >
                <div class="flex items-center justify-between text-xs font-semibold tracking-wider text-slate-500 uppercase dark:text-slate-400">
                  <span>
                    {if @card.source == :notation, do: gettext("Notation"), else: gettext("Prompt")}
                  </span>
                  <span class="nol-mono">{@index + 1} / {@total}</span>
                </div>

                <div class="my-8 flex items-center justify-center">
                  <%= if @card.front_kind == :latex do %>
                    <.formula
                      id={"hub-fc-front-latex-#{@card.id}"}
                      latex={@card.front_latex}
                      display
                      class="text-lg sm:text-xl"
                    />
                  <% else %>
                    <.md
                      id={"hub-fc-front-md-#{@card.id}"}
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

              <div
                class="nol-flashcard-face nol-flashcard-back"
                aria-hidden={to_string(not @flipped?)}
              >
                <div class="flex items-center justify-between text-xs font-semibold tracking-wider text-teal-700 uppercase dark:text-teal-400">
                  <span>{gettext("Answer")}</span>
                  <span class="nol-mono">{@index + 1} / {@total}</span>
                </div>

                <div class="my-6 space-y-3">
                  <p :if={@card.subtitle} class="text-xs italic text-slate-600 dark:text-slate-400">
                    “<.localized field={@card.subtitle} locale={@locale} />”
                  </p>
                  <.md
                    id={"hub-fc-back-md-#{@card.id}"}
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

          <!-- Leitner Review Buttons -->
          <div class="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-slate-50/80 px-4 py-3 dark:border-slate-800 dark:bg-slate-900/60">
            <span class="text-xs font-medium text-slate-600 dark:text-slate-400">
              {gettext("Rate your recall (Leitner):")}
            </span>
            <div class="flex flex-wrap items-center gap-2">
              <button
                id="fc-hub-grade-again"
                type="button"
                phx-click="fc_grade"
                phx-value-result="again"
                class="inline-flex items-center gap-1.5 rounded-lg border border-rose-300 bg-rose-50 px-3 py-1.5 text-xs font-semibold text-rose-800 transition hover:bg-rose-100 focus:outline-none focus-visible:ring-2 focus-visible:ring-rose-500 dark:border-rose-800 dark:bg-rose-950/60 dark:text-rose-200 dark:hover:bg-rose-900/60"
              >
                <kbd class="nol-kbd" aria-hidden="true">1</kbd>
                <span>{gettext("Again · Box 1 (1d)")}</span>
              </button>

              <button
                id="fc-hub-grade-good"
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

          <!-- Navigation Controls -->
          <div class="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-white px-4 py-3 shadow-2xs dark:border-slate-800 dark:bg-slate-900">
            <button
              id="fc-hub-prev"
              type="button"
              phx-click="fc_prev"
              class="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 transition hover:bg-slate-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-300"
            >
              <.icon name="hero-chevron-left-micro" class="size-4" />
              <span>{gettext("Previous")}</span>
            </button>

            <button
              id="fc-hub-flip"
              type="button"
              phx-click="fc_flip"
              aria-pressed={to_string(@flipped?)}
              class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-4 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:bg-teal-600 dark:hover:bg-teal-500"
            >
              <.icon name="hero-arrow-path-micro" class="size-4" />
              <span>
                {if @flipped?, do: gettext("Show prompt"), else: gettext("Show answer")}
              </span>
            </button>

            <button
              id="fc-hub-next"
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
    </Layouts.app>
    """
  end
end
