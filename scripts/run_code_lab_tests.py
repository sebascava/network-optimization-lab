#!/usr/bin/env python3
"""Check every Code Lab exercise in content/code/:

1. the worked example runs (and matches expected_output when given),
2. solution.py passes every test in tests.py,
3. starter.py fails at least one test.

Each run happens in a fresh subprocess and temporary directory, with the tested file copied
as `submission.py`, exactly like the browser runner does.

Usage:  python scripts/run_code_lab_tests.py [exercise-id ...]
"""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
CODE = ROOT / "content" / "code"
TIMEOUT = 120

RUNNER = r'''
import importlib, sys, time, traceback
sys.path.insert(0, ".")
tests = importlib.import_module("tests")
names = [n for n in dir(tests) if n.startswith("test_") and callable(getattr(tests, n))]
failed = 0
for n in sorted(names):
    t0 = time.perf_counter()
    try:
        getattr(tests, n)()
        status = "PASS"
    except Exception as exc:
        failed += 1
        status = f"FAIL ({type(exc).__name__}: {exc})"
    print(f"  {n}: {status} [{time.perf_counter() - t0:.2f}s]")
print(f"RESULT {len(names) - failed}/{len(names)}")
sys.exit(1 if failed else 0)
'''


def run_tests(folder: Path, submission: Path) -> tuple[int, str]:
    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        shutil.copy(folder / "tests.py", tmp_path / "tests.py")
        shutil.copy(submission, tmp_path / "submission.py")
        (tmp_path / "_runner.py").write_text(RUNNER, encoding="utf-8")
        proc = subprocess.run([sys.executable, "_runner.py"], cwd=tmp_path, capture_output=True,
                              text=True, timeout=TIMEOUT)
        return proc.returncode, proc.stdout + proc.stderr


def run_example(code: str) -> tuple[int, str]:
    with tempfile.TemporaryDirectory() as tmp:
        script = Path(tmp) / "example.py"
        script.write_text(code, encoding="utf-8")
        proc = subprocess.run([sys.executable, str(script)], cwd=tmp, capture_output=True,
                              text=True, timeout=TIMEOUT, env={**os.environ, "MPLBACKEND": "Agg"})
        return proc.returncode, proc.stdout + proc.stderr


def main() -> int:
    wanted = set(sys.argv[1:])
    problems = 0
    folders = sorted(p.parent for p in CODE.glob("*/*/exercise.yml"))
    if not folders:
        print("No Code Lab exercises found.")
        return 0
    for folder in folders:
        if wanted and folder.name not in wanted:
            continue
        data = yaml.safe_load((folder / "exercise.yml").read_text(encoding="utf-8"))
        print(f"\n== {folder.relative_to(CODE).as_posix()}")

        example = data.get("worked_example", {})
        code, out = run_example(example.get("code", ""))
        expected = (example.get("expected_output") or "").strip()
        if code != 0:
            problems += 1
            print(f"  worked example: ERROR\n{out}")
        elif expected and out.strip() != expected:
            problems += 1
            print(f"  worked example: output differs\n--- expected\n{expected}\n--- got\n{out.strip()}")
        else:
            print("  worked example: OK")

        code, out = run_tests(folder, folder / "solution.py")
        print("  solution.py:")
        print(out.rstrip())
        if code != 0:
            problems += 1
            print("  -> solution must pass all tests")

        code, out = run_tests(folder, folder / "starter.py")
        last = [l for l in out.splitlines() if l.startswith("RESULT")]
        print(f"  starter.py: {last[-1] if last else 'no result'}")
        if code == 0:
            problems += 1
            print("  -> starter must fail at least one test")

    print(f"\n{'OK' if problems == 0 else f'{problems} problem(s)'}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
