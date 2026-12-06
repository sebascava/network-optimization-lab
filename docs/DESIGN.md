# Visual Design System

This document defines the visual language, typography, colour tokens, layout geometry, and
component recipes for `network-optimization-lab`. Every LiveView screen and function component
implements these rules through Tailwind CSS v4 utilities and the semantic tokens/classes in
`assets/css/app.css`.

---

## 1. Aesthetic Direction & Principles

**Visual metaphor: Technical Academic Laboratory & Mathematical Atlas.**
The interface evokes a modern mathematical monograph paired with a precision drafting bench:
calm paper-and-slate surfaces, crisp typographic hierarchy, high-contrast formulas and network
diagrams, and zero decorative clutter.

Four design rules follow directly from `docs/SPEC.md` (§1 and §5):

1. **Sustained focus under time pressure.** Low-glare neutral surfaces (`slate-50` / `white` in
   light mode, `slate-950` / `slate-900` in dark mode) keep visual fatigue low during 60-minute
   exam simulations and multi-step algorithm traces.
2. **Practice-first hierarchy.** Primary actions (*Practise this*, *Check answer*, *Next step*,
   *Flip card*) use a single high-clarity **Teal / Cyan-Ink** accent. Reference theory, hints,
   and full workings stay one click away without competing with the active problem.
3. **Never colour alone.** Every state distinction pairs colour with geometry, typography, or
   iconography: highlighted graph vertices gain a thicker stroke plus an outer halo ring;
   highlighted edges widen from `1.75px` to `3.25px`; difficulty badges include `●○○` / `●●○` /
   `●●●` pips; wrong trace cells combine a rose wash, bold weight, and a `2px` inset border.
4. **100% offline & CSP-compliant.** Content Security Policy restricts `font-src 'self' data:`.
   Zero external web fonts are loaded. Local system stacks are optically tuned to pair seamlessly
   with bundled KaTeX fonts (`priv/static/assets/css/fonts/`).

---

## 2. Typography & KaTeX Integration

### 2.1 Font Stacks (100% Offline)

Defined on `:root` in `assets/css/app.css`:

| Token | Helper Class | Stack | Role |
|---|---|---|---|
| `--nol-font-sans` | `.nol-sans` (default on `html`) | `ui-sans-serif, -apple-system, BlinkMacSystemFont, "Segoe UI Variable Text", "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif` | Navigation, tabs, buttons, badges, card chrome, table headers, form labels |
| `--nol-font-prose` | `.nol-prose`, `.nol-prose-font` | `"Charter", "Bitstream Charter", "Cambria", "Iowan Old Style", "Palatino Linotype", "Book Antiqua", "Liberation Serif", Georgia, serif` | Long-form theory Markdown, worked-example explanations, problem statements, solutions |
| `--nol-font-mono` | `.nol-mono` | `ui-monospace, "Cascadia Mono", "SFMono-Regular", Consolas, "Liberation Mono", Menlo, monospace` | Vertex IDs (`1`, `s`, `z`), edge/set tokens (`(1,3)`, `{2,3}`), matrices, trace inputs, keyboard shortcut hints, timers |

**Why these stacks work with `KaTeX_Main`:**
- `Charter` (macOS/iPadOS/Linux) and `Cambria` (Windows, designed specifically for scientific
  reading alongside mathematical notation) share moderate x-heights (`~0.46em`), sturdy bracketed
  serifs, full English and Spanish diacritic coverage (`á, é, í, ó, ú, ü, ñ, ¿, ¡`), and clean
  italic forms that sit naturally beside `KaTeX_Main` and `KaTeX_Math` variables ($N = (V, E, D)$,
  $d(i)$, $S_F$).
- `.nol-prose` enforces `font-variant-numeric: lining-nums;` so prose numerals (`1`, `2`, `4`)
  always align with KaTeX's lining figures even if a fallback serif (such as `Georgia`) is active.
- `.nol-mono` enforces `font-variant-numeric: tabular-nums; font-feature-settings: "liga" 0, "calt" 0;`
  so multi-character operators (`<=`, `->`, `-`) never merge into programming ligatures inside
  token inputs, and digits align vertically to the pixel in matrices and ticking timers.

### 2.2 Type Scale & Rhythm

| Element | Font | Desktop Size | Mobile Size | Weight / Line-Height | Notes |
|---|---|---|---|---|---|
| Page title (`h1`) | Sans | `1.875rem` (`30px`) | `1.5rem` (`24px`) | `700` / `1.25` | `tracking-tight` |
| Theory section (`h2` in `.nol-prose`) | Sans | `1.4375rem` (`23px`) | `1.3125rem` (`21px`) | `700` / `1.30` | `scroll-margin-top: 5.5rem`, bottom hairline |
| Subsection / Card title (`h3`) | Sans | `1.125rem` (`18px`) | `1.0625rem` (`17px`) | `600` / `1.38` | `scroll-margin-top: 5.5rem` in `.nol-prose` |
| Long-form prose (`.nol-prose`) | Prose | `1.0625rem` (`17px`) | `1rem` (`16px`) | `400` / `1.75` | Measure capped at `68ch` |
| Card prose (`.nol-prose.nol-prose-compact`) | Prose | `0.96875rem` (`15.5px`) | `0.9375rem` (`15px`) | `400` / `1.68` | `max-width: none`; zero outer margin bleed |
| UI body & controls | Sans | `0.875rem` (`14px`) | `0.875rem` (`14px`) | `400–600` / `1.5` | Buttons, tabs, filter controls |
| Matrix / Trace / SVG labels | Mono | `0.875rem` (`14px`) | `0.8125rem` (`13px`) | `600` / `1.4` | `tabular-nums` |
| Badges & micro-labels | Sans / Mono | `0.75rem` (`12px`) | `0.75rem` (`12px`) | `600` / `1.2` | `EN` badge uses `10px` bold uppercase |

### 2.3 KaTeX Sizing & Overflow Rules

Client-side math rendering (`assets/js/hooks/math.js`) uses `output: "htmlAndMathml"` so screen
readers read semantic MathML while sighted users see crisp KaTeX HTML.

1. **Inline math (`$...$`):**
   - `.katex` inherits `color: inherit` (automatic dark-mode and semantic state adaptation),
     uses `font-size: 1.06em` in UI sans and `1.08em` inside `.nol-prose`, and locks internal
     `line-height: 1.2`.
   - Combined with `.nol-prose` paragraph/list `line-height: 1.75`, inline expressions with
     subscripts or set builders (e.g. $i \in \arg\min\{\, d(k) : k \in R \,\}$ or
     $L(W) = \sum_{i=1}^{p-1} d_{v_i v_{i+1}}$) never clip ascenders/descenders or cause uneven
     paragraph leading.
2. **Display math (`$$...$$`):**
   - `.katex-display` sets `max-width: 100%; overflow-x: auto; overflow-y: hidden; padding: 0.75rem 0.5rem; -webkit-overflow-scrolling: touch;`.
   - Wide `aligned` integer/linear programming models scroll horizontally inside their container
     on narrow phones without breaking page layout, and the `0.75rem` vertical padding prevents
     tall summation limits from triggering phantom vertical scrollbars.
   - Standalone showcase formulas can wrap in `.nol-formula-block` for a subtle inset card frame.

---

## 3. Colour System & Token Reference

Theme switching sets `data-theme="light"` or `data-theme="dark"` on `<html>` (managed in
`assets/js/app.js` and persisted in `localStorage`). Tailwind `dark:` classes activate via
`@custom-variant dark (&:where([data-theme=dark], [data-theme=dark] *));`.

All pairs meet or exceed **WCAG 2.1 AA+** (`>= 4.5:1` for body text, `>= 3.0:1` for UI control
borders and graph strokes).

### 3.1 Surfaces, Text & Borders

| Token | Light (`:root`) | Contrast (Light) | Dark (`[data-theme="dark"]`) | Contrast (Dark) | Usage |
|---|---|---|---|---|---|
| `--nol-bg-page` | `#f8fafc` (`slate-50`) | — | `#020617` (`slate-950`) | — | Page backdrop (`<body>`) |
| `--nol-bg-surface` | `#ffffff` (`white`) | — | `#0f172a` (`slate-900`) | — | Cards, tables, inputs, flashcards |
| `--nol-bg-subtle` | `#f1f5f9` (`slate-100`) | — | `#1e293b` (`slate-800`) | — | Table headers, formula blocks, code blocks, pill tracks |
| `--nol-bg-elevated` | `#ffffff` (`white`) | — | `#1e293b` (`slate-800`) | — | Popovers, active switcher pills |
| `--nol-bg-muted` | `#e2e8f0` (`slate-200`) | — | `#334155` (`slate-700`) | — | Disabled/coming-soon pills, progress tracks |
| `--nol-text-primary` | `#0f172a` (`slate-900`) | **17.85:1** (AAA) | `#f1f5f9` (`slate-100`) | **15.90:1** (AAA) | Headings, prose, formulas, input values |
| `--nol-text-secondary` | `#334155` (`slate-700`) | **10.36:1** (AAA) | `#cbd5e1` (`slate-300`) | **11.49:1** (AAA) | Supporting copy, table headers, inactive tabs |
| `--nol-text-muted` | `#475569` (`slate-600`) | **7.58:1** (AAA) | `#94a3b8` (`slate-400`) | **6.40:1** (AA+) | Captions, metadata, `∞` and `-` placeholders |
| `--nol-border-subtle` | `#e2e8f0` (`slate-200`) | — | `#1e293b` (`slate-800`) | — | Card borders, row dividers |
| `--nol-border-default` | `#cbd5e1` (`slate-300`) | — | `#334155` (`slate-700`) | — | Input borders, matrix gridlines |
| `--nol-border-strong` | `#64748b` (`slate-500`) | **4.76:1** (UI) | `#64748b` (`slate-500`) | **3.37:1** (UI) | Hovered inputs, high-contrast strokes |

### 3.2 Primary Accent (Teal / Cyan-Ink)

| Token | Light | Dark | Usage |
|---|---|---|---|
| `--nol-accent` | `#0f766e` (`teal-700`, **5.47:1**) | `#2dd4bf` (`teal-400`, **9.85:1**) | Active tab indicator, active borders, markers |
| `--nol-accent-hover` | `#115e59` (`teal-800`, **7.37:1**) | `#5eead4` (`teal-300`) | Hover accent ink |
| `--nol-accent-solid` | `#0f766e` (`teal-700`) | `#0d9488` (`teal-600`) | Solid primary button background (`#ffffff` label) |
| `--nol-accent-solid-hover` | `#115e59` (`teal-800`) | `#0f766e` (`teal-700`) | Solid primary button hover |
| `--nol-accent-text` | `#115e59` (`teal-800`, **6.96:1**) | `#5eead4` (`teal-300`, **11.5:1**) | Text on `--nol-accent-bg`, prose links |
| `--nol-accent-bg` | `#f0fdfa` (`teal-50`) | `rgba(19, 78, 74, 0.45)` | Active step wash, selected option, Essentials tint |
| `--nol-accent-border` | `#99f6e4` (`teal-200`) | `#115e59` (`teal-800`) | Subtle teal card/callout borders |
| `--nol-focus-ring` | `#0d9488` (`teal-600`, **3.74:1**) | `#2dd4bf` (`teal-400`, **9.85:1**) | `:focus-visible` outline (`2px` solid + `2px` offset) |

### 3.3 Semantic States (Validation, Feedback & Callouts)

| State | Tokens (`-bg` / `-border` / `-solid` / `-text`) | Light Values | Dark Values | Meaning |
|---|---|---|---|---|
| **Correct** (*Emerald*) | `--nol-success-*` | `#ecfdf5` / `#34d399` / `#059669` / `#065f46` (**7.25:1**) | `rgba(6,78,59,0.45)` / `#059669` / `#10b981` / `#6ee7b7` (**10.8:1**) | Verified answer, checked rubric item, passed test |
| **Partial / Pitfall** (*Amber*) | `--nol-warning-*` | `#fffbeb` / `#fbbf24` / `#d97706` / `#92400e` (**6.82:1**) | `rgba(120,53,15,0.45)` / `#d97706` / `#f59e0b` / `#fcd34d` (**9.45:1**) | Algorithm pitfalls, typical mistakes, hints, partial credit, `EN` fallback |
| **Wrong / Error** (*Rose*) | `--nol-danger-*` | `#fff1f2` / `#fda4af` / `#e11d48` / `#9f1239` (**7.74:1**) | `rgba(136,19,55,0.45)` / `#f43f5e` / `#f43f5e` / `#fda4af` (**8.55:1**) | Incorrect answer, first wrong trace row/cell |
| **Info / Rule** (*Indigo*) | `--nol-info-*` | `#eef2ff` / `#a5b4fc` / `#4f46e5` / `#3730a3` (**8.96:1**) | `rgba(49,46,129,0.45)` / `#6366f1` / `#818cf8` / `#c7d2fe` (**10.7:1**) | Stop rules, tie-breaking conventions, conceptual notes |

### 3.4 Network Graph SVG Tokens

Used by `graph_svg` via CSS custom properties and `.nol-graph-*` classes:

| Token | Light | Dark | Contrast / Role |
|---|---|---|---|
| `--nol-graph-bg` | `#f8fafc` | `#090e1a` | Drafting canvas background inside `.nol-graph-frame` |
| `--nol-vertex-fill` | `#ffffff` | `#1e293b` | Opaque interior of standard vertex circle (`r="18"`) |
| `--nol-vertex-stroke` | `#334155` | `#94a3b8` | **9.78:1** (L) / **7.05:1** (D) against graph canvas (`2px` stroke) |
| `--nol-vertex-text` | `#0f172a` | `#f8fafc` | **17.85:1** (L) / **13.12:1** (D) against vertex fill (`13px` bold mono) |
| `--nol-vertex-hl-fill` | `#ccfbf1` | `#134e4a` | Highlighted vertex fill (active/fixed set in worked examples & traces) |
| `--nol-vertex-hl-stroke` | `#0f766e` | `#2dd4bf` | **5.17:1** (L) / **10.75:1** (D) highlighted vertex stroke (`2.75px`) |
| `--nol-vertex-hl-ring` | `rgba(13,148,136,0.28)` | `rgba(45,212,191,0.28)` | Outer `7px` halo ring for non-colour-dependent emphasis |
| `--nol-edge-stroke` | `#64748b` | `#7c8ea6` | **4.50:1** (L) / **4.95:1** (D) standard edge & arc arrowhead (`1.75px`) |
| `--nol-edge-hl-stroke` | `#0f766e` | `#2dd4bf` | **5.17:1** (L) / **10.75:1** (D) highlighted edge & arc (`3.25px`) |
| `--nol-edge-label-bg` | `#ffffff` | `#0f172a` | Rounded knockout pill behind edge weight/flow labels |
| `--nol-edge-label-text` | `#1e293b` | `#e2e8f0` | **13.56:1** (L) / **13.79:1** (D) weight/capacity label (`12px` mono) |

### 3.5 Badge Palettes

Difficulty badges intentionally avoid Emerald, Amber, and Rose so problem difficulty is never
confused with answer validation feedback:

| Badge | Token / Recipe | Light | Dark | Cue |
|---|---|---|---|---|
| **Level 1** (*Basic*) | `.nol-badge-level-1` | Bg `#f0f9ff`, Text `#075985` (**7.5:1**) | Bg `rgba(12,74,110,0.5)`, Text `#7dd3fc` (**9.6:1**) | `●○○` + label |
| **Level 2** (*Exam level*) | `.nol-badge-level-2` | Bg `#eef2ff`, Text `#3730a3` (**8.9:1**) | Bg `rgba(49,46,129,0.5)`, Text `#a5b4fc` (**8.4:1**) | `●●○` + label |
| **Level 3** (*Challenge*) | `.nol-badge-level-3` | Bg `#faf5ff`, Text `#6b21a8` (**8.3:1**) | Bg `rgba(88,28,135,0.5)`, Text `#d8b4fe` (**9.2:1**) | `●●●` + label |
| **Minutes** | Neutral slate + `.nol-tabular` | `bg-slate-100 text-slate-700 ring-slate-300/80` | `dark:bg-slate-800 dark:text-slate-300 dark:ring-slate-700` | Clock icon + `6 min` |
| **Status: Ready** | Teal pill | `bg-teal-50 text-teal-800 ring-teal-600/25` | `dark:bg-teal-950/80 dark:text-teal-300 dark:ring-teal-400/30` | Filled teal dot |
| **Status: Coming soon** | Muted slate pill | `bg-slate-200/75 text-slate-600` | `dark:bg-slate-800 dark:text-slate-400` | Non-interactive |
| **`EN` Fallback** | Amber micro-badge | `bg-amber-100 text-amber-800` | `dark:bg-amber-950 dark:text-amber-300` | `EN` + tooltip |

---

## 4. Spacing, Containers & Responsive Breakpoints

### 4.1 Spacing & Container Widths

- **Base grid:** `4px` (`0.25rem`).
- **App shell (`Layouts.app`):** `max-w-5xl` (`64rem` / `1024px`) centered with horizontal gutters
  `px-4 sm:px-6 lg:px-8` and vertical main padding `py-8 sm:py-10`.
- **Sticky header clearance:** The top bar is `sticky top-0 z-30` (`~3.5rem` high). All in-page
  section targets (`h2[id]`, `h3[id]`) carry `scroll-margin-top: 5.5rem` (`--nol-header-offset`)
  so Table of Contents jumps never obscure headings.
- **Section rhythm:** `space-y-8` between subsections inside a tab; `space-y-10` between major
  screen regions; `p-5 sm:p-6` for standard cards and `p-6 sm:p-8` for primary reading sheets.

### 4.2 Responsive Breakpoints

| Viewport | Tailwind Prefix | Layout Behaviour |
|---|---|---|
| **Phone** (`< 640px`) | *(base)* | Single-column stack. Topic tabs scroll horizontally via `.nol-tab-scroll`. Theory Table of Contents renders as a collapsible `<details>` jump box above `.nol-prose`. Display formulas (`.katex-display`) and tables (`.nol-table-wrap`) scroll horizontally inside the card with zero viewport overflow. Flashcards and choice buttons span `w-full` with `>= 44px` tap height. |
| **Tablet** (`640px – 1023px`) | `sm:` / `md:` | 2-column topic and practice hub grids (`sm:grid-cols-2`). Worked examples and exercises stack the network graph SVG directly above the step list / trace table so wide tables keep full container width. |
| **Laptop / Desktop** (`>= 1024px`) | `lg:` / `xl:` | **Theory tab:** two-column asymmetric grid `lg:grid-cols-[minmax(0,1fr)_15rem] lg:gap-10` with `.nol-prose` (`max-w-[68ch]`) on the left and a sticky right-hand Table of Contents (`lg:sticky lg:top-24 lg:self-start`). **Worked examples:** optional split `lg:grid-cols-[minmax(0,1fr)_minmax(0,1.15fr)] lg:items-start` keeping the highlighted `graph_svg` sticky on the left while stepping through explanations on the right. |

---

## 5. Component Specifications

The recipes below combine Tailwind CSS v4 utilities with the semantic classes in
`assets/css/app.css`. Function components in `lib/net_lab_web/components/` and LiveViews should
use these exact patterns.

### 5.1 Cards

#### A. Interactive Topic / Exercise Card
Clickable card (`<.link>`) with subtle border lift and clear keyboard focus:

```heex
<.link
  navigate={@href}
  class="group flex h-full flex-col justify-between rounded-xl border border-slate-200 bg-white p-5 shadow-2xs transition hover:border-teal-500 hover:shadow-sm focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 dark:border-slate-800 dark:bg-slate-900 dark:hover:border-teal-500 dark:focus-visible:ring-teal-400 dark:focus-visible:ring-offset-slate-950"
>
  <!-- Header row: order/type + level/status badges -->
  <!-- Title + Math-enabled summary -->
  <!-- Footer metadata bar -->
</.link>
```

#### B. Primary Reading / Essentials Card & "Practise This" CTA
Used on the *Essentials* tab (shown first when opening a topic) with a signature top/left teal
accent and direct bridge to Practice:

```heex
<section class="rounded-2xl border border-slate-200 bg-white p-6 shadow-2xs sm:p-8 dark:border-slate-800 dark:bg-slate-900">
  <div class="flex flex-wrap items-center justify-between gap-4 border-b border-slate-100 pb-4 dark:border-slate-800">
    <div>
      <h2 class="text-lg font-bold tracking-tight text-slate-900 dark:text-slate-100">
        {@heading}
      </h2>
      <p class="mt-0.5 text-xs text-slate-600 dark:text-slate-400">{@subheading}</p>
    </div>
    <.link
      navigate={@practice_href}
      class="inline-flex items-center gap-1.5 rounded-lg bg-teal-700 px-3.5 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 dark:bg-teal-600 dark:hover:bg-teal-500 dark:focus-visible:ring-teal-400"
    >
      <span>{gettext("Practise this")}</span>
      <.icon name="hero-arrow-right-micro" class="size-4" />
    </.link>
  </div>

  <ul class="mt-5 space-y-3.5">
    <li :for={item <- @essentials} class="flex items-start gap-3">
      <span class="mt-2 size-1.5 shrink-0 rounded-full bg-teal-600 dark:bg-teal-400" aria-hidden="true" />
      <div class="nol-prose nol-prose-compact text-slate-800 dark:text-slate-200">
        <!-- Rendered Markdown + KaTeX -->
      </div>
    </li>
  </ul>
</section>
```

#### C. Callout Cards (Pitfalls, Typical Mistakes, Stop Rules, Tie-Breaking Rules)
Semantic left-accent border paired with an icon so callout purpose is unmistakable without colour:

- **Pitfalls & Typical Mistakes (`warning` / Amber):**
  ```html
  <aside class="rounded-xl border border-amber-300/80 border-l-4 border-l-amber-600 bg-amber-50/80 p-4 sm:p-5 dark:border-amber-800/60 dark:border-l-amber-500 dark:bg-amber-950/35">
    <div class="flex items-center gap-2 text-xs font-bold tracking-wide text-amber-900 uppercase dark:text-amber-300">
      <!-- <.icon name="hero-exclamation-triangle-mini" class="size-4 shrink-0" /> -->
      <span>Pitfalls to avoid</span>
    </div>
    <div class="mt-2 nol-prose nol-prose-compact text-amber-950 dark:text-amber-100">...</div>
  </aside>
  ```
- **Stop Rule / Tie-Breaking Convention (`info` / Indigo):**
  ```html
  <aside class="rounded-xl border border-indigo-200 border-l-4 border-l-indigo-600 bg-indigo-50/70 p-4 dark:border-indigo-800/60 dark:border-l-indigo-400 dark:bg-indigo-950/35">
    <div class="flex items-center gap-2 text-xs font-bold tracking-wide text-indigo-900 uppercase dark:text-indigo-300">
      <!-- <.icon name="hero-flag-mini" class="size-4 shrink-0" /> -->
      <span>Stopping condition</span>
    </div>
    <div class="mt-1.5 nol-prose nol-prose-compact text-indigo-950 dark:text-indigo-100">...</div>
  </aside>
  ```

#### D. Worked-Example Step Cards
Revealed one step at a time (`SPEC.md` §4.4). The **active (latest revealed) step** gets a teal
ring and soft accent header; earlier revealed steps remain calm white/slate cards for easy upward
reference; the final **Result** block uses an emerald summary banner:

```heex
<ol class="space-y-3">
  <li
    :for={{step, idx} <- Enum.with_index(@visible_steps, 1)}
    id={"step-#{idx}"}
    class={[
      "rounded-xl border p-4 sm:p-5 transition-colors",
      if(idx == @current_step,
        do: "border-teal-500 bg-teal-50/40 shadow-2xs dark:border-teal-500/80 dark:bg-teal-950/25",
        else: "border-slate-200 bg-white dark:border-slate-800 dark:bg-slate-900"
      )
    ]}
  >
    <div class="flex items-center gap-2.5">
      <span class={[
        "nol-mono inline-flex size-6 shrink-0 items-center justify-center rounded-full text-xs font-bold",
        if(idx == @current_step,
          do: "bg-teal-700 text-white dark:bg-teal-500 dark:text-slate-950",
          else: "bg-slate-200 text-slate-700 dark:bg-slate-800 dark:text-slate-300"
        )
      ]}>
        {idx}
      </span>
      <h4 class="text-sm font-semibold text-slate-900 dark:text-slate-100">{step.title}</h4>
    </div>
    <div class="mt-2.5 pl-8 nol-prose nol-prose-compact text-slate-700 dark:text-slate-300">
      {step.html}
    </div>
  </li>
</ol>

<!-- Step controls: "Next step" primary button + "Show all" ghost/secondary button -->
```

---

### 5.2 Tabs

Topic navigation (`/topics/:slug/:tab`) uses a horizontally scrollable border-bottom bar
(`.nol-tab-scroll`) so all 6–7 tabs stay single-line and touch-scrollable on narrow screens while
providing an unmistakable `2px` active indicator:

```heex
<nav aria-label={gettext("Topic sections")} class="nol-tab-scroll border-b border-slate-200 dark:border-slate-800">
  <ul class="-mb-px flex min-w-max items-center gap-1 sm:gap-2">
    <li :for={tab <- @tabs}>
      <.link
        patch={tab.href}
        aria-current={if @active_tab == tab.id, do: "page", else: nil}
        class={[
          "inline-flex items-center gap-2 border-b-2 px-3 py-2.5 text-sm font-semibold whitespace-nowrap transition-colors focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-inset dark:focus-visible:ring-teal-400",
          if(@active_tab == tab.id,
            do: "border-teal-700 text-teal-800 dark:border-teal-400 dark:text-teal-300",
            else: "border-transparent text-slate-600 hover:border-slate-300 hover:text-slate-900 dark:text-slate-400 dark:hover:border-slate-700 dark:hover:text-slate-100"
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
```

For in-component interactive sub-tabs without URL navigation, use the exact same visual classes
with `role="tablist"`, `role="tab"`, `aria-selected="true|false"`, and `aria-controls`.

---

### 5.3 Data Tables & Matrices

#### A. Data & Trace Tables (`data_table`)
Wrap tables in `.nol-table-wrap` for rounded corners and horizontal scroll safety on mobile:

```html
<div class="nol-table-wrap">
  <table class="nol-table">
    <thead>
      <tr>
        <th scope="col">Symbol</th>
        <th scope="col">How to read</th>
        <th scope="col">Meaning</th>
        <th scope="col">Example</th>
      </tr>
    </thead>
    <tbody>
      <tr>
        <td class="whitespace-nowrap font-medium"><!-- <.formula text={item.symbol} /> --></td>
        <td class="text-slate-600 italic dark:text-slate-400">d of i</td>
        <td><!-- Math-enabled prose --></td>
        <td class="text-slate-700 dark:text-slate-300"><!-- Math-enabled example --></td>
      </tr>
    </tbody>
  </table>
</div>
```

#### B. Matrices & Transport Tableaux (`matrix`)
Use `.nol-matrix` inside `.nol-table-wrap` (or `inline-block max-w-full overflow-x-auto`) so row
and column vertex IDs align with centered monospace cells:

- **`"inf"` cell convention (`CONTENT_SCHEMA.md` §4.3 & §4.5):**
  Render as `<span class="nol-cell-inf" aria-label={gettext("infinity")}>∞</span>`.
- **`"-"` or `null` cell convention:**
  Render as `<span class="nol-cell-empty">—</span>` (or `-` in raw trace tables).
- **Trace row & cell validation states:**
  - Active/current step row: `<tr class="nol-trace-row-active">`
  - Newly updated label in a worked example: `<td class="nol-trace-cell-updated">`
  - Verified cell: `<td class="nol-trace-cell-correct">`
  - First wrong row & first wrong cell (`SPEC.md` §4.5): `<tr class="nol-trace-row-error">` on
    the row and `<td class="nol-trace-cell-error">` on the exact diverging cell (`2px` inset rose
    border + bold text).

---

### 5.4 Network Graph SVG (`graph_svg`)

Graphs are rendered inside `.nol-graph-frame` using `<svg class="nol-graph-svg" viewBox="...">`:

- **Edges & Directed Arcs:**
  - `<line>` or `<path>` with `class={["nol-graph-edge", highlighted? && "nol-graph-edge-hl"]}`.
  - Directed graphs define two `<marker>` elements (`nol-arrow` with `.nol-graph-arrow` and
    `nol-arrow-hl` with `.nol-graph-arrow-hl`), shortened cleanly at the target vertex perimeter
    (`r = 18px`) so arrowheads touch the circle cleanly without being buried beneath it.
- **Edge Weight / Flow Knockout Pill:**
  - Centered `<rect class="nol-graph-edge-label-bg" rx="4" />` behind
    `<text class="nol-graph-edge-label">{weight_label}</text>` so edges never slash through minus
    signs or digits.
- **Vertices:**
  - When highlighted, render `<circle r="21" class="nol-graph-vertex-ring" />` beneath the main
    `<circle r="18" class={["nol-graph-vertex", highlighted? && "nol-graph-vertex-hl"]} />`,
    topped with `<text class="nol-graph-vertex-label">{v.id}</text>`.
- **Accessibility (`SPEC.md` §5):**
  - Include `<title>` inside `<svg>` and pair every graph with a screen-reader-accessible text
    alternative (`<div class="sr-only">` or collapsible edge list) enumerating vertices and
    weighted edges/arcs (e.g. `Directed network with 5 vertices (1..5) and arcs: [1,2] weight 7, ...`).

---

### 5.5 Answer Inputs & Drill Controls

All custom inputs use `.nol-input` (or override `<.input class="nol-input ...">` completely per
Phoenix guidelines).

1. **Numeric Input (`number`):**
   ```html
   <input
     type="text"
     inputmode="decimal"
     autocomplete="off"
     class="nol-input nol-input-mono w-40"
     placeholder="0"
   />
   ```
   *(Using `type="text" inputmode="decimal"` avoids accidental mouse-wheel value mutations while
   preserving numeric mobile keyboards and exact decimal/negative entry.)*

2. **Sequence & Set Token Inputs (`sequence`, `set`):**
   ```html
   <div class="space-y-1.5">
     <input
       type="text"
       autocomplete="off"
       spellcheck="false"
       class="nol-input nol-input-mono w-full max-w-md"
       placeholder="1 3 2 4"
     />
     <p class="text-xs text-slate-600 dark:text-slate-400">
       Separate tokens with spaces, e.g. <code class="nol-mono">(1,3) (2,4)</code>.
     </p>
   </div>
   ```

3. **Trace Table & Matrix Grid Inputs (`table`, `matrix`):**
   Inside `<td>` cells (`p-1`), render `.nol-grid-input` (`data-state="correct"` or `"error"`
   after checking):
   ```html
   <input
     type="text"
     autocomplete="off"
     spellcheck="false"
     aria-label="Row 2, column R"
     class="nol-grid-input"
     placeholder="-"
   />
   ```

4. **Multiple-Choice & Notation Drill Option Buttons (`choice`, `multi_choice`):**
   Used in F1 Notation Drills (*Symbol to meaning*, *Meaning to symbol*, *Complete the
   formulation*) and F2 Practice. Supports full KaTeX expressions inside options without clipping:
   ```heex
   <button
     type="button"
     phx-click="select_option"
     phx-value-index={@idx}
     data-selected={to_string(@selected?)}
     data-state={@validation_state}
     class="nol-choice-option"
   >
     <kbd class="nol-kbd" aria-hidden="true">{@idx + 1}</kbd>
     <span class="min-w-0 flex-1 overflow-x-auto text-sm leading-relaxed">
       {render_slot(@inner_block)}
     </span>
     <.icon
       :if={@validation_state == "correct"}
       name="hero-check-circle-solid"
       class="size-5 shrink-0 text-emerald-600 dark:text-emerald-400"
     />
     <.icon
       :if={@validation_state == "wrong"}
       name="hero-x-circle-solid"
       class="size-5 shrink-0 text-rose-600 dark:text-rose-400"
     />
   </button>
   ```

5. **Self-Check Formulation Rubric & Two-Layer Solution (`self_check` & `"Why?"`):**
   - Scratchpad `<textarea rows="4" class="nol-input w-full font-mono text-sm">` or *"Solved on paper — reveal rubric"* button.
   - **Layer 1 ("Answer and key idea"):** Tinted teal/emerald card shown immediately upon check.
   - **Layer 2 ("Full working"):** Expandable `<details class="group rounded-xl border border-slate-200 bg-slate-50/60 dark:border-slate-800 dark:bg-slate-900/60">` so full derivations stay tucked away until needed.
   - **Rubric Checklist:** Stack of `<label class="nol-rubric-item">` rows containing an
     accessible `<input type="checkbox" class="mt-1 size-4 rounded border-slate-300 text-teal-700 focus:ring-teal-600">`
     and KaTeX-rendered criterion text.

---

### 5.6 Badges (`level_badge`, `minutes_badge`, `status`, `EN`)

Shared base pill geometry: `inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-semibold`.

- **`level_badge`:**
  ```heex
  <span class={["inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-semibold", "nol-badge-level-#{@level}"]}>
    <span class="tracking-tighter" aria-hidden="true">
      {case @level do
        1 -> "●○○"
        2 -> "●●○"
        3 -> "●●●"
      end}
    </span>
    <span>{@label}</span>
  </span>
  ```
- **`minutes_badge`:**
  ```heex
  <span class="nol-tabular inline-flex items-center gap-1 rounded-full bg-slate-100 px-2.5 py-0.5 text-xs font-medium text-slate-700 ring-1 ring-slate-300/80 ring-inset dark:bg-slate-800 dark:text-slate-300 dark:ring-slate-700">
    <.icon name="hero-clock-micro" class="size-3.5 text-slate-500 dark:text-slate-400" />
    <span>{gettext("%{min} min", min: @minutes)}</span>
  </span>
  ```
- **`status` badge (`ready` / `coming_soon`):**
  - `ready`: `inline-flex items-center gap-1.5 rounded-full bg-teal-50 px-2.5 py-0.5 text-xs font-semibold text-teal-800 ring-1 ring-teal-600/20 ring-inset dark:bg-teal-950/80 dark:text-teal-300 dark:ring-teal-400/25` with a `size-1.5 rounded-full bg-teal-600 dark:bg-teal-400` dot.
  - `coming_soon`: `inline-flex items-center rounded-full bg-slate-200/75 px-2.5 py-0.5 text-xs font-medium text-slate-600 dark:bg-slate-800 dark:text-slate-400`.
- **`EN` fallback badge:**
  ```heex
  <span
    title={gettext("Shown in English (Spanish translation pending)")}
    class="ml-1.5 inline-flex items-center rounded bg-amber-100 px-1.5 py-0.5 text-[10px] font-bold tracking-wide text-amber-800 uppercase ring-1 ring-amber-600/20 ring-inset dark:bg-amber-950 dark:text-amber-300 dark:ring-amber-400/30"
  >
    EN
  </span>
  ```

---

### 5.7 Flashcard Flip Container

Uses CSS Grid `1 / 1` face stacking (`.nol-flashcard-scene` > `.nol-flashcard` >
`.nol-flashcard-face`) so cards expand naturally to fit multi-line KaTeX derivations on either
side without fixed-height overflow clipping:

```heex
<div class="nol-flashcard-scene mx-auto max-w-2xl">
  <div
    id={"flashcard-#{@card.id}"}
    data-flipped={to_string(@flipped?)}
    class="nol-flashcard"
  >
    <!-- Front face -->
    <div class="nol-flashcard-face nol-flashcard-front" aria-hidden={to_string(@flipped?)}>
      <div class="flex items-center justify-between text-xs font-semibold tracking-wider text-slate-500 uppercase dark:text-slate-400">
        <span>{gettext("Prompt")}</span>
        <span class="nol-mono">{@index} / {@total}</span>
      </div>
      <div class="my-6 nol-prose nol-prose-compact text-base sm:text-lg">
        {@front_html}
      </div>
      <div class="flex items-center justify-between border-t border-slate-100 pt-3 text-xs text-slate-500 dark:border-slate-800 dark:text-slate-400">
        <span>{gettext("Flip to check your recall")}</span>
        <button
          type="button"
          phx-click="flip_card"
          class="inline-flex items-center gap-1.5 rounded-lg bg-slate-100 px-3 py-1.5 font-semibold text-slate-800 transition hover:bg-teal-50 hover:text-teal-800 focus:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 dark:bg-slate-800 dark:text-slate-200 dark:hover:bg-teal-950 dark:hover:text-teal-300"
        >
          <.icon name="hero-arrow-path-micro" class="size-4" />
          <span>{gettext("Show answer")}</span>
        </button>
      </div>
    </div>

    <!-- Back face -->
    <div class="nol-flashcard-face nol-flashcard-back" aria-hidden={to_string(!@flipped?)}>
      <div class="flex items-center justify-between text-xs font-semibold tracking-wider text-teal-700 uppercase dark:text-teal-400">
        <span>{gettext("Answer")}</span>
        <span class="nol-mono">{@index} / {@total}</span>
      </div>
      <div class="my-6 nol-prose nol-prose-compact text-base">
        {@back_html}
      </div>
      <!-- Flip back or Leitner box controls (F3) -->
    </div>
  </div>
</div>
```

**Motion & Focus Safety:**
- Toggling `data-flipped="true"` (or `.is-flipped`) rotates `.nol-flashcard` smoothly over `320ms`
  when motion is allowed.
- Under `@media (prefers-reduced-motion: reduce)`, `assets/css/app.css` disables all 3D rotation
  and transitions, swapping `.nol-flashcard-front` and `.nol-flashcard-back` instantaneously via
  `visibility` and `opacity`.
- Pass `aria-hidden` on the inactive face and keep interactive controls disabled/inert on the
  hidden face so Tab navigation never lands on back-face buttons prematurely.

---

## 6. Accessibility & Quality Checklist

Every screen built against this design system must satisfy:

1. **Contrast:** Body and formula text `>= 4.5:1` (typically `7:1–17:1`), non-text borders,
   inputs, and graph strokes `>= 3.0:1` in both Light and Dark themes.
2. **Keyboard operability:** Unmistakable `:focus-visible` outlines (`--nol-focus-ring`), logical
   DOM tab order, and clickable `<label>` targets (`>= 40px` height on touch devices).
3. **Math & Graph screen-reader fidelity:** KaTeX `htmlAndMathml` output enabled; every
   `graph_svg` accompanied by a textual vertex/edge description.
4. **Viewport resilience:** Zero horizontal `<body>` overflow down to `360px` viewport width; wide
   display equations (`.katex-display`), tabs (`.nol-tab-scroll`), and trace tables
   (`.nol-table-wrap`) scroll locally inside their containers.
5. **Reduced motion:** Full respect for `prefers-reduced-motion: reduce` across scroll behaviour,
   loading spinners (`motion-safe:animate-spin`), and flashcard flips.
