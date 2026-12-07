---
description: F5 - Code Lab with Pyodide in a Web Worker, editor, tests and notebook export
---

# F5 · Code Lab

Read first: `docs/CODE_LAB.md`, the pilot `content/code/04-shortest-paths/dijkstra-from-scratch/`.

1. Loader: read `content/code/**/exercise.yml` with its three Python files.
2. Web Worker `assets/js/pyodide_worker.js`: load Pyodide from jsDelivr on first use, load
   `packages`, run code with captured stdout/stderr, Matplotlib (Agg) figures returned as PNG.
3. Test runner inside the worker: write the editor content to `submission.py`, import `tests.py`,
   run every `test_*`, return pass/fail with assertion messages.
4. Time limit (20 s): terminate and recreate the worker; show a message.
5. `CodeLabLive`: goal, worked example (runnable, explanation next to it), task, editor
   (CodeMirror 6, Python), buttons run / test / reset / show solution (confirm), hints, explore.
   Editor content saved per exercise in localStorage.
6. Notebook export: run `scripts/build_notebooks.py` as part of the build (mix alias), serve files
   from `priv/static/notebooks/`, download button.
7. Code Lab hub and links from topic pages; progress in `code_lab`.

Acceptance: `docs/ROADMAP.md` F5. Then run the `audit-phase F5` workflow with the phase auditor subagent.
