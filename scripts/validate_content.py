#!/usr/bin/env python3
"""Validate everything in content/ against the JSON schemas and the extra rules of
docs/CONTENT_SCHEMA.md (section 8).

Usage:  python scripts/validate_content.py [--strict]
  --strict  treat warnings as errors (used in CI)
Exit code 0 if valid, 1 otherwise.
"""
from __future__ import annotations

import ast
import json
import re
import sys
from pathlib import Path

import yaml
from jsonschema import Draft202012Validator

ROOT = Path(__file__).resolve().parent.parent
CONTENT = ROOT / "content"
SCHEMA = CONTENT / "schema"

errors: list[str] = []
warnings: list[str] = []


def err(where: str, msg: str) -> None:
    errors.append(f"ERROR   {where}: {msg}")


def warn(where: str, msg: str) -> None:
    warnings.append(f"WARNING {where}: {msg}")


def rel(p: Path) -> str:
    return p.relative_to(ROOT).as_posix()


def load_yaml(path: Path):
    try:
        with path.open(encoding="utf-8") as fh:
            return yaml.safe_load(fh)
    except yaml.YAMLError as exc:
        err(rel(path), f"invalid YAML: {exc}")
        return None


def validator(name: str) -> Draft202012Validator:
    with (SCHEMA / name).open(encoding="utf-8") as fh:
        return Draft202012Validator(json.load(fh))


def schema_check(v: Draft202012Validator, data, where: str) -> None:
    for e in sorted(v.iter_errors(data), key=lambda e: list(e.path)):
        loc = "/".join(str(x) for x in e.path) or "<root>"
        err(where, f"{loc}: {e.message}")


# ---------- forbidden terms ----------

def load_terms(path: Path) -> list[str]:
    if not path.exists():
        return []
    return [line.strip() for line in path.read_text(encoding="utf-8").splitlines()
            if line.strip() and not line.startswith("#")]


GENERIC_TERMS = load_terms(ROOT / "scripts" / "forbidden_terms.txt")
LOCAL_TERMS = load_terms(ROOT / "scripts" / "forbidden_terms.local.txt")


def term_regex(term: str) -> re.Pattern:
    return re.compile(r"(?<![\w])" + re.escape(term) + r"(?![\w])", re.IGNORECASE)


GENERIC_RX = [(t, term_regex(t)) for t in GENERIC_TERMS]
LOCAL_RX = [(t, term_regex(t)) for t in LOCAL_TERMS]


def scan_terms(text: str, where: str, rx_list) -> None:
    for term, rx in rx_list:
        if rx.search(text):
            err(where, f"forbidden term '{term}'")


# ---------- localisation and LaTeX ----------

def walk_L(node, path: str, on_L):
    """Call on_L(path, dict) for every localised text object {en: ..., es: ...}."""
    if isinstance(node, dict):
        keys = set(node)
        if keys and keys <= {"en", "es"} and "en" in keys and all(isinstance(v, str) for v in node.values()):
            on_L(path, node)
            return
        for k, v in node.items():
            walk_L(v, f"{path}/{k}", on_L)
    elif isinstance(node, list):
        for i, v in enumerate(node):
            walk_L(v, f"{path}/{i}", on_L)


def dollars_balanced(text: str) -> bool:
    count = len(re.findall(r"(?<!\\)\$", text))
    return count % 2 == 0


# ---------- topics ----------

def check_ids(topic: dict, where: str) -> None:
    seen: dict[str, str] = {}
    for section in ("notation", "algorithms", "worked_examples", "exercises", "generators", "flashcards"):
        for item in topic.get(section) or []:
            i = item.get("id")
            if i in seen:
                err(where, f"duplicate id '{i}' in {section} (already used in {seen[i]})")
            seen[i] = section
    for ex in topic.get("exercises") or []:
        part_ids = [p.get("id") for p in ex.get("parts", [])]
        if len(part_ids) != len(set(part_ids)):
            err(where, f"exercise {ex.get('id')}: duplicate part ids {part_ids}")


def check_graph(graph: dict, where: str) -> None:
    ids = [v["id"] for v in graph.get("vertices", [])]
    if len(ids) != len(set(ids)):
        err(where, "duplicate vertex ids")
    known = set(ids)
    for e in graph.get("edges", []):
        if e["u"] not in known or e["v"] not in known:
            err(where, f"edge {e['u']}-{e['v']} uses an undeclared vertex")


def check_instances(topic: dict, where: str) -> None:
    for section in ("exercises", "worked_examples"):
        for item in topic.get(section) or []:
            inst = item.get("instance")
            if not inst:
                continue
            w = f"{where} {section}/{item.get('id')}"
            if inst.get("kind") == "graph":
                check_graph(inst["graph"], w)
            else:
                rows, cols, cells = inst.get("rows", []), inst.get("cols", []), inst.get("cells", [])
                if len(cells) != len(rows) or any(len(r) != len(cols) for r in cells):
                    err(w, "matrix cells do not match rows x cols")


def check_answers(topic: dict, where: str) -> None:
    for ex in topic.get("exercises") or []:
        for part in ex.get("parts", []):
            a = part.get("answer", {})
            w = f"{where} exercises/{ex.get('id')}/{part.get('id')}"
            kind = a.get("kind")
            if kind == "table":
                cols, types = a.get("columns", []), a.get("column_types", [])
                if len(cols) != len(types):
                    err(w, "columns and column_types differ in length")
                for r, row in enumerate(a.get("value", [])):
                    if len(row) != len(cols):
                        err(w, f"row {r + 1} has {len(row)} cells, expected {len(cols)}")
                    for c, (cell, t) in enumerate(zip(row, types)):
                        if t == "number" and not (isinstance(cell, (int, float)) or cell in ("inf", "-")):
                            err(w, f"row {r + 1}, column {cols[c]}: '{cell}' is not a number, 'inf' or '-'")
                        if t == "set" and not (isinstance(cell, str) and cell.startswith("{") and cell.endswith("}")):
                            err(w, f"row {r + 1}, column {cols[c]}: set cells are written like '{{1,2}}'")
            if kind in ("choice",) and not isinstance(a.get("value"), int):
                err(w, "choice value must be an option index")
            if kind in ("choice", "multi_choice"):
                n = len(a.get("options", []))
                vals = a.get("value") if isinstance(a.get("value"), list) else [a.get("value")]
                if any(not isinstance(v, int) or v < 0 or v >= n for v in vals):
                    err(w, "choice value out of range")


def check_theory(folder: Path, where: str) -> None:
    en, es = folder / "theory.en.md", folder / "theory.es.md"
    for p in (en, es):
        if not p.exists():
            err(where, f"missing {p.name}")
    if en.exists() and es.exists():
        h_en = [l for l in en.read_text(encoding="utf-8").splitlines() if l.startswith("## ")]
        h_es = [l for l in es.read_text(encoding="utf-8").splitlines() if l.startswith("## ")]
        if len(h_en) != len(h_es):
            err(where, f"theory files have {len(h_en)} (en) and {len(h_es)} (es) '##' sections")
        for p in (en, es):
            text = p.read_text(encoding="utf-8")
            if not dollars_balanced(text):
                err(rel(p), "unbalanced $ delimiters")
            scan_terms(text, rel(p), GENERIC_RX)


def validate_topics() -> dict[str, dict]:
    index_path = CONTENT / "topics" / "index.yml"
    index = load_yaml(index_path)
    if index is None:
        return {}
    schema_check(validator("index.schema.json"), index, rel(index_path))
    topic_v = validator("topic.schema.json")
    folders = {p.name.split("-", 1)[1] if re.match(r"^\d+-", p.name) else p.name: p
               for p in (CONTENT / "topics").iterdir() if p.is_dir()}
    topics: dict[str, dict] = {}
    orders = [t.get("order") for t in index.get("topics", [])]
    if len(orders) != len(set(orders)):
        err(rel(index_path), "duplicate order values")
    for entry in index.get("topics", []):
        slug = entry.get("slug")
        folder = folders.get(slug)
        if entry.get("status") == "ready" and folder is None:
            err(rel(index_path), f"topic '{slug}' is ready but has no folder content/topics/NN-{slug}/")
            continue
        if folder is None:
            continue
        tpath = folder / "topic.yml"
        if not tpath.exists():
            err(rel(folder), "missing topic.yml")
            continue
        topic = load_yaml(tpath)
        if topic is None:
            continue
        where = rel(tpath)
        schema_check(topic_v, topic, where)
        for key in ("slug", "order", "status"):
            if topic.get(key) != entry.get(key):
                err(where, f"{key} '{topic.get(key)}' differs from index.yml '{entry.get(key)}'")
        if topic.get("title", {}).get("en") != entry.get("title", {}).get("en"):
            err(where, "English title differs from index.yml")
        check_ids(topic, where)
        check_instances(topic, where)
        check_answers(topic, where)

        def on_L(path, node, where=where, ready=topic.get("status") == "ready"):
            if "es" not in node:
                (err if ready and STRICT else warn)(where, f"{path}: missing Spanish text")
            for lang, text in node.items():
                if not dollars_balanced(text):
                    err(where, f"{path}/{lang}: unbalanced $ delimiters")

        walk_L(topic, "", on_L)
        scan_terms(tpath.read_text(encoding="utf-8"), where, GENERIC_RX)
        if topic.get("status") == "ready":
            check_theory(folder, rel(folder))
        topics[slug] = topic
    return topics


# ---------- Code Lab ----------

def validate_code(topics: dict[str, dict]) -> None:
    code_root = CONTENT / "code"
    if not code_root.exists():
        return
    v = validator("code_exercise.schema.json")
    for ex_yml in sorted(code_root.glob("*/*/exercise.yml")):
        folder = ex_yml.parent
        where = rel(ex_yml)
        data = load_yaml(ex_yml)
        if data is None:
            continue
        schema_check(v, data, where)
        if data.get("id") != folder.name:
            err(where, f"id '{data.get('id')}' must equal the folder name '{folder.name}'")
        if data.get("topic") not in topics:
            warn(where, f"topic '{data.get('topic')}' has no topic folder yet")
        for name in ("starter.py", "solution.py", "tests.py"):
            p = folder / name
            if not p.exists():
                err(where, f"missing {name}")
                continue
            src = p.read_text(encoding="utf-8")
            try:
                tree = ast.parse(src)
            except SyntaxError as exc:
                err(rel(p), f"syntax error: {exc}")
                continue
            if name in ("starter.py", "solution.py"):
                fn = (data.get("function") or {}).get("name")
                if fn and not any(isinstance(n, ast.FunctionDef) and n.name == fn for n in tree.body):
                    err(rel(p), f"function '{fn}' is not defined")
            scan_terms(src, rel(p), GENERIC_RX)

        def on_L(path, node, where=where):
            if "es" not in node:
                (err if STRICT else warn)(where, f"{path}: missing Spanish text")
            for lang, text in node.items():
                if not dollars_balanced(text):
                    err(where, f"{path}/{lang}: unbalanced $ delimiters")

        walk_L(data, "", on_L)
        scan_terms(ex_yml.read_text(encoding="utf-8"), where, GENERIC_RX)


# ---------- repository-wide scan with the local list ----------

TEXT_SUFFIXES = {".md", ".yml", ".yaml", ".json", ".py", ".ex", ".exs", ".heex", ".eex",
                 ".js", ".ts", ".css", ".txt", ".po", ".pot", ".toml"}
SKIP_DIRS = {".git", "_build", "deps", "node_modules", ".elixir_ls", "__pycache__", ".pytest_cache"}


def scan_repository_local_terms() -> None:
    if not LOCAL_RX:
        return
    for p in ROOT.rglob("*"):
        if not p.is_file() or p.suffix not in TEXT_SUFFIXES:
            continue
        if any(part in SKIP_DIRS for part in p.relative_to(ROOT).parts):
            continue
        if p.name == "forbidden_terms.local.txt":
            continue
        try:
            text = p.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        scan_terms(text, rel(p), LOCAL_RX)


STRICT = "--strict" in sys.argv


def main() -> int:
    topics = validate_topics()
    validate_code(topics)
    scan_repository_local_terms()
    for line in warnings + errors:
        print(line)
    n_err = len(errors) + (len(warnings) if STRICT else 0)
    ready = sum(1 for t in topics.values() if t.get("status") == "ready")
    n_ex = sum(len(t.get("exercises") or []) for t in topics.values())
    print(f"\n{len(topics)} topic file(s), {ready} ready, {n_ex} static exercise(s); "
          f"{len(errors)} error(s), {len(warnings)} warning(s)"
          + ("" if LOCAL_RX else "; local forbidden-terms list not found (skipped)"))
    return 1 if n_err else 0


if __name__ == "__main__":
    sys.exit(main())
