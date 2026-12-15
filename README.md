# Network Optimization Lab

An interactive, bilingual (**English** / **Spanish**) practice web application for network
optimization and transportation models: modelling fundamentals, location planning, set covering,
networks and spanning trees, shortest paths, transportation problems, maximum flows, Eulerian
circuits and the Chinese postman problem, travelling salesman bounds and heuristics, and vehicle
routing.

Practice comes first; theory is always one click away. Every topic combines concise exam
essentials, typeset mathematical notation, step-by-step worked examples, automatically checked
exercises and random problem generators, timed exam simulations, Leitner spaced-repetition
flashcards, and an optional browser-based Python Code Lab.

No database, no accounts, and no server-side code execution: all progress lives locally in your
browser (`localStorage`) and can be exported or imported as JSON at any time.

---

## Screenshots

### Home — English & Spanish

| English (`?lang=en`) | Español (`?lang=es`) |
|---|---|
| ![Home screen in English](docs/screenshots/home-en.png) | ![Pantalla de inicio en español](docs/screenshots/home-es.png) |

### Practice & Browser Python Code Lab

| Practice with SVG network graph & stopwatch (EN) | Code Lab with worked example & CodeMirror 6 (ES) |
|---|---|
| ![Practice exercise in English](docs/screenshots/practice-en.png) | ![Laboratorio de código en español](docs/screenshots/code-lab-es.png) |

---

## Features

- **Theory, Essentials & Worked Examples**: concise exam essentials, Markdown + LaTeX theory with
  an in-page table of contents, step-by-step algorithm summaries with pitfalls, and revealable
  worked examples with live SVG graph highlights and text alternatives.
- **Notation & Seeded Drills**: symbol reference tables with three interactive drill modes
  (*symbol to meaning*, *meaning to symbol* with near-miss distractors, and *complete the
  formulation*) feeding directly into spaced-repetition progress.
- **Practice & Unlimited Seeded Generators**: static exam-style problems plus pure-Elixir solvers
  and seeded random generators across all 8 answer kinds (`number`, `choice`, `multi_choice`,
  `sequence`, `set`, `table`, `matrix`, `self_check` rubric). Highlights the first wrong row/cell
  on algorithm traces, provides up to 3 graded hints, a two-layer model solution, a stopwatch, and
  a mandatory *"Why?"* reasoning prompt.
- **Timed Exam Simulation**: configurable problem count (default 10), topic selection, and fixed
  (60 min) or automatic expected-time countdown; mixes level-2 static and generated problems with
  zero repeats, per-problem time budgets, reload recovery via `localStorage`, silent grading, and a
  full review screen with links to solutions.
- **Browser-Only Progress & Leitner Spaced Repetition**: Leitner boxes 1–5 (intervals 1, 2, 4, 8,
  16 days) for flashcards and notation items, *"Continue where you left off"* on Home, *"Weak spots
  first"* ordering in the Practice hub, per-topic time-versus-expected analytics, and JSON
  export / import / reset.
- **Optional Code Lab (Pyodide in a Web Worker)**: 17 Python exercises (`NetworkX`, `NumPy`,
  `SciPy`, `Matplotlib`) running entirely in the browser inside an isolated Web Worker with a
  20-second timeout, CodeMirror 6 editors, runnable worked examples, automated `tests.py` feedback,
  and downloadable bilingual Jupyter notebooks (`.ipynb`).
- **Bilingual Everywhere**: switch between English and Spanish on every screen (`?lang=en` /
  `?lang=es`); identical mathematical notation rendered with KaTeX (`htmlAndMathml` for screen
  readers).

---

## Tech Stack

- [Phoenix](https://www.phoenixframework.org/) LiveView (Elixir, OTP 26, no Ecto / no database)
- Content stored as versioned YAML and Markdown files under `content/`, loaded at compile time
- [KaTeX](https://katex.org/) for client-side LaTeX typesetting (bundled offline fonts + MathML)
- [CodeMirror 6](https://codemirror.net/) and [Pyodide](https://pyodide.org/) (Web Worker) for the
  Code Lab
- [Tailwind CSS](https://tailwindcss.com/) v4 for responsive light/dark styling

---

## Running Locally (Mix)

### Requirements

- **Elixir & Erlang/OTP**: see [`.tool-versions`](.tool-versions) (`elixir 1.17.3-otp-26`,
  `erlang 26.2.5.21`)
- **Node.js & npm**: required by `mix assets.setup` to install KaTeX and CodeMirror 6
- **Python 3** with `pyyaml` and `nbformat` (or install all validation/Code Lab test dependencies via
  `pip install -r scripts/requirements.txt`)

### Start the development server

```bash
mix setup
mix phx.server
```

Open [http://localhost:4000](http://localhost:4000) (or
[http://localhost:4000/?lang=es](http://localhost:4000/?lang=es) for Spanish).

---

## Running with Docker

Build the multi-stage production image (compiles the Elixir release, bundles KaTeX/CodeMirror 6
assets, and generates all downloadable `.ipynb` notebooks):

```bash
docker build -t network-optimization-lab .
```

Generate a 64-byte secret key base (for example with `openssl rand -base64 48` or
`mix phx.gen.secret`) and run the container locally on port `4000`:

```bash
docker run --rm -p 4000:4000 \
  -e SECRET_KEY_BASE="replace-with-at-least-64-random-characters-from-openssl-rand-base64-48" \
  network-optimization-lab
```

Then open [http://localhost:4000](http://localhost:4000).

### Production hosting environment variables

| Variable | Default | Description |
|---|---|---|
| `SECRET_KEY_BASE` | *(required)* | 64+ character random secret for signing LiveView tokens |
| `PORT` | `4000` | HTTP port bound inside the container |
| `PHX_HOST` | `localhost` | Public hostname (e.g. `optlab.example.com`) |
| `PHX_SCHEME` | `http` on `localhost`, else `https` | Public URL scheme for WebSocket origin checks |
| `PHX_URL_PORT` | `4000` for `http`, `443` for `https` | Public port used in generated URLs |

---

## Verification & Tests

Run all automated Elixir and Python checks before committing:

```bash
mix format --check-formatted
mix compile --warnings-as-errors
mix gettext.extract --merge --check-up-to-date
mix test
python scripts/validate_content.py --strict
python scripts/run_code_lab_tests.py
```

---

## Project Layout

```text
assets/             Tailwind CSS, LiveView hooks, CodeMirror 6, and Pyodide Web Worker
config/             Phoenix, esbuild, Tailwind, and runtime release configuration
content/            Versioned topics (theory, notation, exercises) and Code Lab exercises
docs/               Specification, architecture, content schema, design system, roadmap
lib/net_lab/        Content loader, pure-Elixir solvers, seeded generators, checker, exam, progress
lib/net_lab_web/    LiveViews, SVG graph & answer components, bilingual locale & progress hooks
priv/gettext/       English and Spanish UI translations
rel/                Phoenix release overlays (`bin/server`)
scripts/            Content validator, Code Lab test runner, and Jupyter notebook builder
test/               ExUnit solver property tests, content verification, and LiveView tests
```

See [`docs/SPEC.md`](docs/SPEC.md) for product behaviour, [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)
for module design, and [`docs/CONTENT_SCHEMA.md`](docs/CONTENT_SCHEMA.md) for the content format.

---

## Contributing

Contributions of new topics, exercises, solvers, or translations are welcome:

1. **Original & neutral content only**: do not copy third-party problem sheets, slides, or
   notebooks, and keep all text free of university, course, instructor, or term names.
2. **Bilingual EN/ES**: provide English and Spanish text for every user-visible field, using LaTeX
   (`$...$` / `$$...$$`) for mathematical notation.
3. **Verified answers**: numeric answers and algorithm traces must be verified against the pure
   Elixir solvers; Code Lab `solution.py` must pass every test in `tests.py` while `starter.py`
   fails at least one.
4. **Green checks**: ensure all Mix and Python commands listed in *Verification & Tests* pass
   without warnings before opening a pull request.

---

## License

- **Code**: MIT License — see [`LICENSE`](LICENSE).
- **Content (`content/`)**: Creative Commons Attribution 4.0 International (CC BY 4.0) — see
  [`LICENSE-CONTENT.md`](LICENSE-CONTENT.md).
