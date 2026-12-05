# network-optimization-lab

An interactive practice lab for network optimization and transportation models:
location planning, set covering, trees, shortest paths, transportation problems,
maximum flows, Eulerian circuits, the travelling salesman problem and vehicle routing.

The focus is practice. Every topic combines a short theory section, the mathematical
notation, worked examples, and exercises that are checked automatically, plus an optional
Code Lab with Python exercises that run directly in the browser.

Available in English and Spanish.

## Features

- **Theory and notation**: compact explanations and model formulations rendered with LaTeX.
- **Practice**: pen-and-paper style exercises (formulations, algorithm traces, short
  "why" questions). Algorithmic exercises are generated with fresh random instances and checked
  step by step.
- **Exam simulation**: a timed set of mixed problems.
- **Flashcards** for notation and definitions.
- **Progress** stored locally in your browser (no account, no database).
- **Code Lab** (optional): Python exercises (NetworkX, SciPy) with tests, executed in the browser
  through Pyodide; each exercise can also be downloaded as a Jupyter notebook.

## Tech stack

- [Phoenix](https://www.phoenixframework.org/) LiveView (Elixir), no database
- Content as versioned YAML and Markdown files in `content/`
- [KaTeX](https://katex.org/) for formulas
- [Pyodide](https://pyodide.org/) for the Code Lab

## Running locally

Requirements: Elixir and Erlang/OTP (see `.tool-versions` once the project is scaffolded).

```bash
mix setup
mix phx.server
```

Then open http://localhost:4000.

## Project layout

```
content/            topics (theory, notation, exercises) and Code Lab exercises
docs/               specification, architecture, content schema, roadmap
scripts/            content validation, Code Lab test runner, notebook export
.agents/            rules and workflows for coding agents
```

See `docs/SPEC.md` for what the app does and `docs/CONTENT_SCHEMA.md` for how to add content.

## Contributing content

Every exercise must be original, self-contained, and verified: numeric results are recomputed by
code and every Code Lab solution must pass its tests. Run before every commit:

```bash
python scripts/validate_content.py
python scripts/run_code_lab_tests.py
```

## License

Code: MIT (see `LICENSE`). Content in `content/`: CC BY 4.0 (see `LICENSE-CONTENT.md`).
