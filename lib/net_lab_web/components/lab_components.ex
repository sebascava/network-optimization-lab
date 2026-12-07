defmodule NetLabWeb.LabComponents do
  @moduledoc """
  Shared domain UI components for Network Optimization Lab:
  formulas (KaTeX), pre-rendered Markdown with EN fallback badges,
  server-side SVG network graphs with trace highlights and text alternatives,
  matrices and data tables (`∞` for `"inf"`), difficulty/time/status badges,
  and the bilingual language switcher.
  """
  use Phoenix.Component
  use Gettext, backend: NetLabWeb.Gettext
  use NetLabWeb, :verified_routes

  import Phoenix.HTML, only: [raw: 1]
  import NetLabWeb.CoreComponents, only: [icon: 1]

  alias NetLab.Content
  alias NetLab.Content.Graph

  # ==========================================================================
  # 1. Localised Text, EN Fallback Badge & Pre-rendered Markdown
  # ==========================================================================

  @doc """
  Renders an `"EN"` micro-badge indicating that Spanish content fell back to English.
  """
  attr :class, :any, default: nil

  def en_badge(assigns) do
    ~H"""
    <span
      title={gettext("Shown in English (Spanish translation pending)")}
      class={[
        "ml-1.5 inline-flex items-center rounded bg-amber-100 px-1.5 py-0.5 text-[10px] font-bold tracking-wide text-amber-800 uppercase ring-1 ring-amber-600/20 ring-inset dark:bg-amber-950 dark:text-amber-300 dark:ring-amber-400/30",
        @class
      ]}
    >
      EN
    </span>
    """
  end

  @doc """
  Renders a localised plain-text field `%{en: ..., es: ...}` in `@locale`,
  appending `<.en_badge />` automatically if Spanish is missing.
  """
  attr :field, :map, required: true
  attr :locale, :string, required: true

  def localized(assigns) do
    {text, fallback?} = Content.t_with_fallback(assigns.field, assigns.locale)
    assigns = assign(assigns, text: text, fallback?: fallback?)

    ~H"""
    <span>{@text}</span><.en_badge :if={@fallback?} />
    """
  end

  @doc """
  Renders compile-time Markdown HTML inside a KaTeX-hooked `.nol-prose` container.
  `content` may be either a localised HTML map `%{en: html, es: html | nil}` or a
  pre-selected HTML string (with optional `fallback={true}`).
  """
  attr :id, :string, required: true
  attr :content, :any, required: true
  attr :locale, :string, default: "en"
  attr :compact, :boolean, default: true
  attr :fallback, :boolean, default: false
  attr :class, :any, default: nil

  def md(assigns) do
    {html, fallback?} =
      case assigns.content do
        %{en: _} = map -> Content.t_with_fallback(map, assigns.locale)
        str when is_binary(str) -> {str, assigns.fallback}
        _ -> {"", false}
      end

    assigns = assign(assigns, html: html, fallback?: fallback?)

    ~H"""
    <div
      id={@id}
      phx-hook="Math"
      class={["nol-prose", @compact && "nol-prose-compact", @class]}
    >
      {raw(@html)}
      <.en_badge :if={@fallback?} />
    </div>
    """
  end

  # ==========================================================================
  # 2. KaTeX Formula Component
  # ==========================================================================

  @doc """
  Renders a standalone inline (`$...$`) or display (`$$...$$`) LaTeX expression
  typeset client-side via the `Math` hook (`output: "htmlAndMathml"`).
  `latex` should not contain outer `$` delimiters.
  """
  attr :id, :string, required: true
  attr :latex, :string, required: true
  attr :display, :boolean, default: false
  attr :block, :boolean, default: false
  attr :class, :any, default: nil

  def formula(assigns) do
    delimited =
      if assigns.display do
        "$$#{assigns.latex}$$"
      else
        "$#{assigns.latex}$"
      end

    assigns = assign(assigns, :delimited, delimited)

    ~H"""
    <%= if @display do %>
      <div
        id={@id}
        phx-hook="Math"
        class={[@block && "nol-formula-block", @class]}
      >
        {@delimited}
      </div>
    <% else %>
      <span id={@id} phx-hook="Math" class={@class}>{@delimited}</span>
    <% end %>
    """
  end

  # ==========================================================================
  # 3. Badges & Language Switch
  # ==========================================================================

  @doc """
  Renders a difficulty level badge (`1` Basic, `2` Exam level, `3` Challenge)
  pairing distinct Sky/Indigo/Purple colour tokens with non-colour `●○○` pips.
  """
  attr :level, :integer, required: true
  attr :class, :any, default: nil

  def level_badge(assigns) do
    {pips, label} =
      case assigns.level do
        1 -> {"●○○", gettext("Basic")}
        2 -> {"●●○", gettext("Exam level")}
        _ -> {"●●●", gettext("Challenge")}
      end

    assigns = assign(assigns, pips: pips, label: label)

    ~H"""
    <span class={[
      "inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-semibold",
      "nol-badge-level-#{@level}",
      @class
    ]}>
      <span class="tracking-tighter" aria-hidden="true">{@pips}</span>
      <span>{@label}</span>
    </span>
    """
  end

  @doc """
  Renders an expected-time badge in minutes with tabular numerals.
  """
  attr :minutes, :integer, required: true
  attr :class, :any, default: nil

  def minutes_badge(assigns) do
    ~H"""
    <span class={[
      "nol-tabular inline-flex items-center gap-1 rounded-full bg-slate-100 px-2.5 py-0.5 text-xs font-medium text-slate-700 ring-1 ring-slate-300/80 ring-inset dark:bg-slate-800 dark:text-slate-300 dark:ring-slate-700",
      @class
    ]}>
      <.icon name="hero-clock-micro" class="size-3.5 text-slate-500 dark:text-slate-400" />
      <span>{gettext("%{min} min", min: @minutes)}</span>
    </span>
    """
  end

  @doc """
  Renders a topic readiness badge (`:ready` or `:coming_soon`).
  """
  attr :status, :atom, required: true
  attr :class, :any, default: nil

  def status_badge(%{status: :ready} = assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center gap-1.5 rounded-full bg-teal-50 px-2.5 py-0.5 text-xs font-semibold text-teal-800 ring-1 ring-teal-600/20 ring-inset dark:bg-teal-950/80 dark:text-teal-300 dark:ring-teal-400/25",
      @class
    ]}>
      <span class="size-1.5 rounded-full bg-teal-600 dark:bg-teal-400" aria-hidden="true" />
      {gettext("Ready")}
    </span>
    """
  end

  def status_badge(assigns) do
    ~H"""
    <span class={[
      "inline-flex items-center rounded-full bg-slate-200/75 px-2.5 py-0.5 text-xs font-medium text-slate-600 dark:bg-slate-800 dark:text-slate-400",
      @class
    ]}>
      {gettext("Coming soon")}
    </span>
    """
  end

  @doc """
  Renders the bilingual English / Spanish switcher, preserving current query parameters.
  """
  attr :locale, :string, required: true
  attr :current_path, :string, default: "/"

  def lang_switch(assigns) do
    ~H"""
    <nav
      aria-label={gettext("Language selector")}
      class="inline-flex items-center rounded-lg border border-slate-200 bg-slate-100 p-0.5 text-xs font-semibold dark:border-slate-700 dark:bg-slate-800"
    >
      <.link
        id="lang-switch-en"
        navigate={NetLabWeb.Locale.switch_locale_path(@current_path, "en")}
        aria-current={if @locale == "en", do: "true", else: nil}
        aria-label={gettext("Switch to English")}
        class={[
          "rounded-md px-2.5 py-1 transition-colors focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600",
          if(@locale == "en",
            do: "bg-white text-teal-800 shadow-2xs dark:bg-slate-900 dark:text-teal-300",
            else: "text-slate-600 hover:text-slate-900 dark:text-slate-400 dark:hover:text-slate-100"
          )
        ]}
      >
        EN
      </.link>
      <.link
        id="lang-switch-es"
        navigate={NetLabWeb.Locale.switch_locale_path(@current_path, "es")}
        aria-current={if @locale == "es", do: "true", else: nil}
        aria-label={gettext("Switch to Spanish")}
        class={[
          "rounded-md px-2.5 py-1 transition-colors focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600",
          if(@locale == "es",
            do: "bg-white text-teal-800 shadow-2xs dark:bg-slate-900 dark:text-teal-300",
            else: "text-slate-600 hover:text-slate-900 dark:text-slate-400 dark:hover:text-slate-100"
          )
        ]}
      >
        ES
      </.link>
    </nav>
    """
  end

  # ==========================================================================
  # 4. Data Tables & Matrices (`∞` for `"inf"`)
  # ==========================================================================

  @doc """
  Renders a labeled 2D matrix or transport cost tableau (`rows × cols`),
  displaying `"inf"` as `∞` and `nil` / `"-"` as `—`.
  """
  attr :id, :string, required: true
  attr :rows, :list, required: true
  attr :cols, :list, required: true
  attr :cells, :list, required: true
  attr :caption, :map, default: nil
  attr :locale, :string, default: "en"
  attr :corner_label, :string, default: ""
  attr :class, :any, default: nil

  def matrix(assigns) do
    {caption_text, caption_fallback?} =
      if assigns.caption do
        Content.t_with_fallback(assigns.caption, assigns.locale)
      else
        {nil, false}
      end

    assigns =
      assigns
      |> assign(:caption_text, caption_text)
      |> assign(:caption_fallback?, caption_fallback?)

    ~H"""
    <figure id={@id} phx-hook="Math" class={["space-y-2", @class]}>
      <figcaption
        :if={@caption_text}
        class="text-xs font-medium text-slate-600 dark:text-slate-400"
      >
        {@caption_text}
        <.en_badge :if={@caption_fallback?} />
      </figcaption>

      <div class="nol-table-wrap inline-block max-w-full">
        <table class="nol-matrix">
          <thead>
            <tr>
              <th scope="col" class="text-slate-500 dark:text-slate-400">{@corner_label}</th>
              <th :for={col <- @cols} scope="col">{col}</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={{row_label, r_idx} <- Enum.with_index(@rows)}>
              <th scope="row">{row_label}</th>
              <td :for={cell <- Enum.at(@cells, r_idx, [])}>
                <.matrix_cell value={cell} />
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </figure>
    """
  end

  @doc """
  Renders a structured data or trace table with `"inf"` rendered as `∞`.
  """
  attr :id, :string, required: true
  attr :columns, :list, required: true
  attr :rows, :list, required: true
  attr :caption, :map, default: nil
  attr :locale, :string, default: "en"
  attr :active_row, :integer, default: nil
  attr :error_row, :integer, default: nil
  attr :error_col, :integer, default: nil
  attr :class, :any, default: nil

  def data_table(assigns) do
    {caption_text, caption_fallback?} =
      if assigns.caption do
        Content.t_with_fallback(assigns.caption, assigns.locale)
      else
        {nil, false}
      end

    assigns =
      assigns
      |> assign(:caption_text, caption_text)
      |> assign(:caption_fallback?, caption_fallback?)

    ~H"""
    <figure id={@id} phx-hook="Math" class={["space-y-2", @class]}>
      <figcaption
        :if={@caption_text}
        class="text-xs font-medium text-slate-600 dark:text-slate-400"
      >
        {@caption_text}
        <.en_badge :if={@caption_fallback?} />
      </figcaption>

      <div class="nol-table-wrap">
        <table class="nol-table">
          <thead>
            <tr>
              <th :for={col <- @columns} scope="col" class="nol-mono">{col}</th>
            </tr>
          </thead>
          <tbody>
            <tr
              :for={{row, r_idx} <- Enum.with_index(@rows)}
              class={[
                @active_row == r_idx && "nol-trace-row-active",
                @error_row == r_idx && "nol-trace-row-error"
              ]}
            >
              <td
                :for={{cell, c_idx} <- Enum.with_index(row)}
                class={[
                  "nol-mono",
                  @error_row == r_idx && @error_col == c_idx && "nol-trace-cell-error"
                ]}
              >
                <.matrix_cell value={cell} keep_dash />
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </figure>
    """
  end

  attr :value, :any, required: true
  attr :keep_dash, :boolean, default: false

  defp matrix_cell(%{value: val} = assigns) when val in ["inf", :infinity] do
    ~H"""
    <span class="nol-cell-inf" aria-label={gettext("infinity")}>∞</span>
    """
  end

  defp matrix_cell(%{value: nil} = assigns) do
    ~H"""
    <span class="nol-cell-empty">—</span>
    """
  end

  defp matrix_cell(%{value: "-", keep_dash: false} = assigns) do
    ~H"""
    <span class="nol-cell-empty">—</span>
    """
  end

  defp matrix_cell(%{value: "-"} = assigns) do
    ~H"""
    <span class="nol-cell-empty">-</span>
    """
  end

  defp matrix_cell(assigns) do
    ~H"""
    {to_string(@value)}
    """
  end

  # ==========================================================================
  # 5. Server-Side Network Graph SVG (`graph_svg`)
  # ==========================================================================

  @vertex_r 18.0
  @arrow_stop_r 20.5

  @doc """
  Renders a server-side SVG network diagram (`%NetLab.Content.Graph{}`) with:
  - Cartesian-to-SVG coordinate scaling or deterministic circular fallback layout
  - Parallel / antiparallel edge curvature so arcs never overlap
  - Directed arrowheads ending cleanly at the vertex circle perimeter
  - Knockout pills behind edge weights / flow capacities (`w`, `l`, `c`, `x`)
  - Non-colour-only highlight states (halo ring on vertices, thicker stroke on edges)
  - Full screen-reader and collapsible text alternative listing all vertices and edges
  """
  attr :id, :string, required: true
  attr :graph, Graph, required: true
  attr :highlight, :map, default: nil
  attr :caption, :map, default: nil
  attr :locale, :string, default: "en"
  attr :class, :any, default: nil

  def graph_svg(assigns) do
    geometry = compute_graph_geometry(assigns.graph, assigns.highlight)

    {caption_text, caption_fallback?} =
      if assigns.caption do
        Content.t_with_fallback(assigns.caption, assigns.locale)
      else
        {nil, false}
      end

    text_alt = build_graph_text_alternative(assigns.graph, assigns.highlight)

    assigns =
      assigns
      |> assign(:geo, geometry)
      |> assign(:caption_text, caption_text)
      |> assign(:caption_fallback?, caption_fallback?)
      |> assign(:text_alt, text_alt)

    ~H"""
    <figure id={@id} class={["space-y-2", @class]}>
      <div class="nol-graph-frame">
        <svg
          viewBox={@geo.view_box}
          role="img"
          aria-labelledby={"#{@id}-title #{@id}-desc"}
          class="nol-graph-svg mx-auto block w-full max-w-xl"
        >
          <title id={"#{@id}-title"}>{@text_alt.title}</title>
          <desc id={"#{@id}-desc"}>{@text_alt.summary}</desc>

          <defs :if={@graph.directed}>
            <marker
              id={"#{@id}-arrow"}
              viewBox="0 0 10 10"
              refX="8.5"
              refY="5"
              markerWidth="6.5"
              markerHeight="6.5"
              orient="auto-start-reverse"
            >
              <path d="M 0 1.5 L 9.5 5 L 0 8.5 z" class="nol-graph-arrow" />
            </marker>
            <marker
              id={"#{@id}-arrow-hl"}
              viewBox="0 0 10 10"
              refX="8.5"
              refY="5"
              markerWidth="6.5"
              markerHeight="6.5"
              orient="auto-start-reverse"
            >
              <path d="M 0 1.5 L 9.5 5 L 0 8.5 z" class="nol-graph-arrow-hl" />
            </marker>
          </defs>

          <!-- Edges & Arcs -->
          <g class="nol-graph-edges">
            <g :for={e <- @geo.edges}>
              <path
                d={e.path_d}
                fill="none"
                data-highlighted={to_string(e.highlighted?)}
                marker-end={
                  cond do
                    not @graph.directed -> nil
                    e.highlighted? -> "url(##{@id}-arrow-hl)"
                    true -> "url(##{@id}-arrow)"
                  end
                }
                class={["nol-graph-edge", e.highlighted? && "nol-graph-edge-hl"]}
              />
              <g :if={e.label}>
                <rect
                  x={Float.round(e.lx - e.pill_w / 2.0, 1)}
                  y={Float.round(e.ly - 9.5, 1)}
                  width={Float.round(e.pill_w, 1)}
                  height="19"
                  rx="4.5"
                  class="nol-graph-edge-label-bg"
                />
                <text
                  x={Float.round(e.lx, 1)}
                  y={Float.round(e.ly, 1)}
                  text-anchor="middle"
                  dominant-baseline="central"
                  class="nol-graph-edge-label"
                >
                  {e.label}
                </text>
              </g>
            </g>
          </g>

          <!-- Vertices -->
          <g class="nol-graph-vertices">
            <g :for={v <- @geo.vertices}>
              <circle
                :if={v.highlighted?}
                cx={Float.round(v.cx, 1)}
                cy={Float.round(v.cy, 1)}
                r="23"
                class="nol-graph-vertex-ring"
              />
              <circle
                cx={Float.round(v.cx, 1)}
                cy={Float.round(v.cy, 1)}
                r={@geo.vertex_r}
                data-highlighted={to_string(v.highlighted?)}
                class={["nol-graph-vertex", v.highlighted? && "nol-graph-vertex-hl"]}
              />
              <text
                x={Float.round(v.cx, 1)}
                y={Float.round(v.cy, 1)}
                text-anchor="middle"
                dominant-baseline="central"
                class="nol-graph-vertex-label"
              >
                {v.id}
              </text>
            </g>
          </g>
        </svg>
      </div>

      <figcaption
        :if={@caption_text}
        id={"#{@id}-caption"}
        phx-hook="Math"
        class="text-xs font-medium text-slate-600 dark:text-slate-400"
      >
        {@caption_text}
        <.en_badge :if={@caption_fallback?} />
      </figcaption>

      <details class="rounded-lg border border-slate-200/80 bg-slate-50/70 px-3 py-2 text-xs text-slate-600 dark:border-slate-800 dark:bg-slate-900/50 dark:text-slate-400">
        <summary class="cursor-pointer font-medium select-none focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600">
          {gettext("Text alternative (vertices and edges)")}
        </summary>
        <p class="mt-1.5 nol-mono text-xs leading-relaxed text-slate-700 dark:text-slate-300">
          {@text_alt.summary}
        </p>
      </details>
    </figure>
    """
  end

  defp compute_graph_geometry(%Graph{} = graph, highlight) do
    hl_vertices =
      case highlight do
        %{vertices: vs} when is_list(vs) -> MapSet.new(vs)
        _ -> MapSet.new()
      end

    hl_edges =
      case highlight do
        %{edges: es} when is_list(es) ->
          Enum.reduce(es, MapSet.new(), fn
            [u, v], acc ->
              if graph.directed do
                MapSet.put(acc, {u, v})
              else
                acc |> MapSet.put({u, v}) |> MapSet.put({v, u})
              end

            _, acc ->
              acc
          end)

        _ ->
          MapSet.new()
      end

    {coords_map, width, height} = layout_vertices(graph.vertices)

    vertices =
      Enum.map(graph.vertices, fn v ->
        {cx, cy} = Map.fetch!(coords_map, v.id)
        %{id: v.id, cx: cx, cy: cy, highlighted?: MapSet.member?(hl_vertices, v.id)}
      end)

    pair_groups =
      graph.edges
      |> Enum.with_index()
      |> Enum.group_by(fn {e, _idx} ->
        if e.u <= e.v, do: {e.u, e.v}, else: {e.v, e.u}
      end)

    pair_position_map =
      Enum.reduce(pair_groups, %{}, fn {_pair, indexed_edges}, acc ->
        total = length(indexed_edges)

        indexed_edges
        |> Enum.with_index()
        |> Enum.reduce(acc, fn {{_e, orig_idx}, pos_in_group}, inner_acc ->
          Map.put(inner_acc, orig_idx, {pos_in_group, total})
        end)
      end)

    edges =
      graph.edges
      |> Enum.with_index()
      |> Enum.map(fn {e, idx} ->
        {x1, y1} = Map.fetch!(coords_map, e.u)
        {x2, y2} = Map.fetch!(coords_map, e.v)
        {pos, total} = Map.fetch!(pair_position_map, idx)
        highlighted? = MapSet.member?(hl_edges, {e.u, e.v})
        label = format_edge_label(e)

        {path_d, lx, ly} =
          build_edge_path(x1, y1, x2, y2, e.u <= e.v, pos, total, graph.directed)

        pill_w = if label, do: max(22.0, String.length(label) * 7.6 + 10.0), else: 0.0

        %{
          u: e.u,
          v: e.v,
          highlighted?: highlighted?,
          label: label,
          path_d: path_d,
          lx: lx,
          ly: ly,
          pill_w: pill_w
        }
      end)

    %{
      view_box: "0 0 #{round(width)} #{round(height)}",
      vertex_r: @vertex_r,
      vertices: vertices,
      edges: edges
    }
  end

  defp layout_vertices(vertices) do
    pad = 42.0

    all_have_coords? =
      vertices != [] and Enum.all?(vertices, &(is_number(&1.x) and is_number(&1.y)))

    if all_have_coords? do
      xs = Enum.map(vertices, &(&1.x * 1.0))
      ys = Enum.map(vertices, &(&1.y * 1.0))
      min_x = Enum.min(xs)
      max_x = Enum.max(xs)
      min_y = Enum.min(ys)
      max_y = Enum.max(ys)

      span_x = max(max_x - min_x, 1.0)
      span_y = max(max_y - min_y, 1.0)
      scale = 76.0

      width = pad * 2.0 + span_x * scale
      height = pad * 2.0 + span_y * scale

      coords =
        Map.new(vertices, fn v ->
          cx =
            if max_x == min_x do
              width / 2.0
            else
              pad + (v.x - min_x) * scale
            end

          cy =
            if max_y == min_y do
              height / 2.0
            else
              pad + (max_y - v.y) * scale
            end

          {v.id, {cx, cy}}
        end)

      {coords, width, height}
    else
      n = max(length(vertices), 1)
      radius = max(92.0, n * 22.0)
      center = pad + radius
      size = center * 2.0

      coords =
        vertices
        |> Enum.with_index()
        |> Map.new(fn {v, idx} ->
          angle = -:math.pi() / 2.0 + 2.0 * :math.pi() * idx / n
          cx = center + radius * :math.cos(angle)
          cy = center + radius * :math.sin(angle)
          {v.id, {cx, cy}}
        end)

      {coords, size, size}
    end
  end

  defp build_edge_path(x1, y1, x2, y2, canonical_dir?, pos, total, directed?) do
    dx = x2 - x1
    dy = y2 - y1
    dist = max(:math.sqrt(dx * dx + dy * dy), 1.0)
    ux = dx / dist
    uy = dy / dist

    start_trim = @vertex_r
    end_trim = if directed?, do: @arrow_stop_r, else: @vertex_r

    if total == 1 do
      sx = x1 + ux * start_trim
      sy = y1 + uy * start_trim
      ex = x2 - ux * end_trim
      ey = y2 - uy * end_trim
      mx = (x1 + x2) / 2.0
      my = (y1 + y2) / 2.0

      d =
        "M #{Float.round(sx, 1)} #{Float.round(sy, 1)} L #{Float.round(ex, 1)} #{Float.round(ey, 1)}"

      {d, mx, my}
    else
      # Canonical normal so antiparallel arcs [u,v] and [v,u] curve to opposite sides
      {nx, ny} =
        if canonical_dir? do
          {-uy, ux}
        else
          {uy, -ux}
        end

      step = pos - (total - 1) / 2.0
      offset = step * 34.0
      mid_x = (x1 + x2) / 2.0 + nx * offset
      mid_y = (y1 + y2) / 2.0 + ny * offset

      # Shorten start/end along tangent towards control point
      s_dx = mid_x - x1
      s_dy = mid_y - y1
      s_len = max(:math.sqrt(s_dx * s_dx + s_dy * s_dy), 1.0)
      sx = x1 + s_dx / s_len * start_trim
      sy = y1 + s_dy / s_len * start_trim

      e_dx = x2 - mid_x
      e_dy = y2 - mid_y
      e_len = max(:math.sqrt(e_dx * e_dx + e_dy * e_dy), 1.0)
      ex = x2 - e_dx / e_len * end_trim
      ey = y2 - e_dy / e_len * end_trim

      # Quadratic Bezier midpoint at t = 0.5
      lx = 0.25 * sx + 0.5 * mid_x + 0.25 * ex
      ly = 0.25 * sy + 0.5 * mid_y + 0.25 * ey

      d =
        "M #{Float.round(sx, 1)} #{Float.round(sy, 1)} Q #{Float.round(mid_x, 1)} #{Float.round(mid_y, 1)} #{Float.round(ex, 1)} #{Float.round(ey, 1)}"

      {d, lx, ly}
    end
  end

  defp format_edge_label(edge) do
    cond do
      edge.x != nil and edge.l != nil and edge.c != nil ->
        "#{fmt_num(edge.x)} [#{fmt_num(edge.l)},#{fmt_num(edge.c)}]"

      edge.l != nil and edge.c != nil ->
        "[#{fmt_num(edge.l)},#{fmt_num(edge.c)}]"

      edge.x != nil and edge.c != nil ->
        "#{fmt_num(edge.x)}/#{fmt_num(edge.c)}"

      edge.c != nil ->
        fmt_num(edge.c)

      edge.w != nil ->
        fmt_num(edge.w)

      true ->
        nil
    end
  end

  defp fmt_num(n) when is_integer(n), do: Integer.to_string(n)

  defp fmt_num(n) when is_float(n) do
    if Float.floor(n) == n do
      n |> trunc() |> Integer.to_string()
    else
      Float.to_string(n)
    end
  end

  defp fmt_num(other), do: to_string(other)

  defp build_graph_text_alternative(%Graph{} = graph, highlight) do
    vertex_list = Enum.map_join(graph.vertices, ", ", & &1.id)

    title =
      if graph.directed do
        gettext("Directed network with %{v} vertices and %{e} arcs",
          v: length(graph.vertices),
          e: length(graph.edges)
        )
      else
        gettext("Undirected network with %{v} vertices and %{e} edges",
          v: length(graph.vertices),
          e: length(graph.edges)
        )
      end

    edge_descriptions =
      Enum.map_join(graph.edges, "; ", fn e ->
        pair = if graph.directed, do: "[#{e.u},#{e.v}]", else: "(#{e.u},#{e.v})"

        case format_edge_label(e) do
          nil -> pair
          lbl -> "#{pair}: #{lbl}"
        end
      end)

    edges_text =
      if edge_descriptions == "" do
        gettext("none")
      else
        edge_descriptions
      end

    hl_vertices =
      case highlight do
        %{vertices: vs} when is_list(vs) -> vs
        _ -> []
      end

    hl_edges =
      case highlight do
        %{edges: es} when is_list(es) ->
          Enum.flat_map(es, fn
            [u, v] -> [if(graph.directed, do: "[#{u},#{v}]", else: "(#{u},#{v})")]
            _ -> []
          end)

        _ ->
          []
      end

    hl_text =
      if hl_vertices != [] or hl_edges != [] do
        parts =
          [
            if(hl_vertices != [],
              do: gettext("highlighted vertices: %{v}", v: Enum.join(hl_vertices, ", "))
            ),
            if(hl_edges != [],
              do: gettext("highlighted edges: %{e}", e: Enum.join(hl_edges, ", "))
            )
          ]
          |> Enum.reject(&is_nil/1)
          |> Enum.join("; ")

        " — " <> parts
      else
        ""
      end

    summary =
      gettext("Vertices: %{vertices}. Edges: %{edges}.",
        vertices: vertex_list,
        edges: edges_text
      ) <> hl_text

    %{title: title, summary: summary}
  end
end
