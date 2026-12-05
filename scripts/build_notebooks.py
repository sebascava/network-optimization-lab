#!/usr/bin/env python3
"""Build one Jupyter notebook per Code Lab exercise and language.

Output: priv/static/notebooks/<topic>__<exercise-id>.<lang>.ipynb  (git-ignored build artifacts)

Usage:  python scripts/build_notebooks.py [--out DIR]
"""
from __future__ import annotations

import sys
from pathlib import Path

import nbformat
import yaml
from nbformat.v4 import new_code_cell, new_markdown_cell, new_notebook

ROOT = Path(__file__).resolve().parent.parent
CODE = ROOT / "content" / "code"
LANGS = ("en", "es")
LABELS = {
    "en": {"goal": "Goal", "example": "Worked example", "task": "Your task", "tests": "Run the tests",
           "hints": "Hints", "explore": "Explore further", "gurobi": "Optional: the same model with Gurobi (local installation)"},
    "es": {"goal": "Objetivo", "example": "Ejemplo resuelto", "task": "Tu tarea", "tests": "Ejecuta las pruebas",
           "hints": "Pistas", "explore": "Para explorar", "gurobi": "Opcional: el mismo modelo con Gurobi (instalación local)"},
}

TEST_CELL = '''# Runs every test_* function defined above against your function.
import types, traceback
submission = types.ModuleType("submission")
submission.__dict__.update({k: v for k, v in globals().items() if not k.startswith("_")})
import sys; sys.modules["submission"] = submission
_passed = _failed = 0
for _name, _fn in list(globals().items()):
    if _name.startswith("test_") and callable(_fn):
        try:
            _fn(); _passed += 1; print("PASS", _name)
        except Exception as _exc:
            _failed += 1; print("FAIL", _name, "-", _exc)
print(f"{_passed} passed, {_failed} failed")
'''


def t(node: dict | None, lang: str) -> str:
    if not node:
        return ""
    return node.get(lang) or node.get("en", "")


def strip_submission_import(tests_src: str) -> str:
    return "\n".join(l for l in tests_src.splitlines() if not l.strip().startswith("from submission import"))


def build(folder: Path, lang: str) -> nbformat.NotebookNode:
    data = yaml.safe_load((folder / "exercise.yml").read_text(encoding="utf-8"))
    lab = LABELS[lang]
    cells = [new_markdown_cell(f"# {t(data['title'], lang)}\n\n**{lab['goal']}.** {t(data['goal'], lang)}")]
    if data.get("packages"):
        cells.append(new_code_cell("# %pip install " + " ".join(data["packages"])))
    ex = data["worked_example"]
    cells.append(new_markdown_cell(f"## {lab['example']}\n\n{t(ex['explanation'], lang)}"))
    cells.append(new_code_cell(ex["code"]))
    cells.append(new_markdown_cell(f"## {lab['task']}\n\n{t(data['task'], lang)}\n\n`{data['function']['signature']}`"))
    if data.get("hints"):
        hints = "\n".join(f"{i + 1}. {t(h, lang)}" for i, h in enumerate(data["hints"]))
        cells.append(new_markdown_cell(f"<details><summary>{lab['hints']}</summary>\n\n{hints}\n\n</details>"))
    cells.append(new_code_cell((folder / "starter.py").read_text(encoding="utf-8")))
    cells.append(new_markdown_cell(f"## {lab['tests']}"))
    cells.append(new_code_cell(strip_submission_import((folder / "tests.py").read_text(encoding="utf-8"))))
    cells.append(new_code_cell(TEST_CELL))
    gurobi = folder / "gurobi.py"
    if (data.get("notebook") or {}).get("gurobi_variant") and gurobi.exists():
        cells.append(new_markdown_cell(f"## {lab['gurobi']}"))
        cells.append(new_code_cell(gurobi.read_text(encoding="utf-8")))
    if data.get("explore"):
        cells.append(new_markdown_cell(f"## {lab['explore']}\n\n{t(data['explore'], lang)}"))
    nb = new_notebook(cells=cells)
    nb.metadata["kernelspec"] = {"name": "python3", "display_name": "Python 3", "language": "python"}
    return nb


def main() -> int:
    out = ROOT / "priv" / "static" / "notebooks"
    if "--out" in sys.argv:
        out = Path(sys.argv[sys.argv.index("--out") + 1])
    out.mkdir(parents=True, exist_ok=True)
    count = 0
    for ex_yml in sorted(CODE.glob("*/*/exercise.yml")):
        folder = ex_yml.parent
        topic = yaml.safe_load(ex_yml.read_text(encoding="utf-8"))["topic"]
        for lang in LANGS:
            nb = build(folder, lang)
            nbformat.validate(nb)
            target = out / f"{topic}__{folder.name}.{lang}.ipynb"
            nbformat.write(nb, target)
            count += 1
    print(f"{count} notebook(s) written to {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
