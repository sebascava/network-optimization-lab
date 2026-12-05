# Code Lab

Optional Python practice for every topic. It is **not** part of the exam simulation and has its
own progress section. The aim is to understand algorithms by implementing them and to see how
they behave on instances far too large for pen and paper.

## 1. Exercise structure

Every exercise has the same four blocks, shown in this order:

1. **Goal**: one paragraph, what you will be able to do.
2. **Worked example with explanation** (mandatory): runnable code that solves a related, smaller
   problem, with an explanation of each important line. The user can run and modify it.
3. **Task**: the function to write, its signature, the expected behaviour and the input/output
   format. Up to three graded hints.
4. **Explore** (optional): a follow-up experiment, usually larger instances or a timing comparison.

## 2. Three levels

| Level | Meaning | Example |
|---|---|---|
| `use` | Solve with a library and read the result | shortest path with `networkx.dijkstra_path` |
| `complete` | Implement an algorithm or fill in its key fragment | Dijkstra with a priority queue |
| `scale` | Run and compare on large instances, measure time and work | Dijkstra vs bidirectional vs A* on 1,000 vertices |

Each topic aims for one exercise per level; the first exercise of the Code Lab is Python basics.

## 3. Files

```
content/code/<NN-topic>/<exercise-id>/
  exercise.yml    # see content/schema/code_exercise.schema.json
  starter.py      # given to the user; contains the function with gaps (raise NotImplementedError or TODOs)
  solution.py     # reference solution, never shown before the user asks for it
  tests.py        # plain asserts inside functions named test_*; imports from `submission`
```

`tests.py` imports the user's code as module `submission`:

```python
from submission import dijkstra
def test_small_graph():
    ...
```

Rules:

- Tests must not use randomness without a fixed seed.
- Tests must be fast (< 2 s each in Pyodide).
- Tests compare against hand-checked values **and**, where possible, against a library
  (e.g. `networkx`) on random instances with a fixed seed.
- Test names and assertion messages are in English and explain what failed.
- `starter.py` must fail at least one test; `solution.py` must pass all of them.
  `scripts/run_code_lab_tests.py` checks both in CI.

## 4. Runtime in the browser (F5)

- **Pyodide** in a dedicated **Web Worker** (UI never blocks), loaded on first visit to a Code Lab
  page from the jsDelivr CDN; packages loaded per exercise from `packages`.
- Editor: CodeMirror 6 with Python mode; the content of the editor is saved per exercise in
  localStorage.
- Run: executes the editor content, captures `stdout`/`stderr`, shows Matplotlib figures as PNG
  (Agg backend, `savefig` to bytes).
- Test: writes the editor content as `submission.py` into the Pyodide file system, runs every
  `test_*` function of `tests.py`, reports passed/failed with the assertion message.
- Time limit per run (e.g. 20 s): the worker is terminated and restarted if exceeded.
- Reset to starter; show solution (after confirmation, recorded in progress).

## 5. Optimization solvers

- In the browser: `scipy.optimize.linprog` and `scipy.optimize.milp` (HiGHS).
- Gurobi cannot run in Pyodide. When `notebook.gurobi_variant: true`, the exported notebook
  contains an additional, optional cell with the same model in `gurobipy`, to run in Jupyter or
  Colab with a local installation.

## 6. Notebook export

`scripts/build_notebooks.py` builds one `.ipynb` per exercise from the four files:
title and goal (Markdown), worked example explanation (Markdown) and code (code cell), task
(Markdown), starter (code cell), tests (code cell that runs all `test_*` functions), optional
Gurobi cell. The app offers the notebook as a download. Generated notebooks are build artifacts
(`priv/static/notebooks/`, git-ignored) and are rebuilt by the script.

## 7. Planned exercises

See the Code Lab rows in `docs/PROBLEM_CATALOG.md`. Pilot: `04-shortest-paths/dijkstra-from-scratch`.
