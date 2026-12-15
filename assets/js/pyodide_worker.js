/**
 * Dedicated Pyodide Web Worker for Network Optimization Lab Code Lab (`docs/CODE_LAB.md` §4).
 *
 * Isolation & safety:
 * - Loaded strictly on Code Lab pages; never imported by the main app bundle.
 * - Loads Pyodide from jsDelivr CDN on first execution, plus allowlisted packages
 *   (`networkx`, `numpy`, `scipy`, `matplotlib`) declared by each exercise.
 * - Blocks `fetch`, `XMLHttpRequest`, `WebSocket`, and `EventSource` during user
 *   code execution so user Python code cannot make network calls beyond Pyodide
 *   package loading (`docs/AUDIT_CHECKLIST.md` B11).
 * - Captures `stdout`, `stderr`, and Matplotlib (`Agg`) figures as base64 PNGs.
 * - Runs exercise test suites by writing editor code to `submission.py`, importing
 *   `tests.py`, and running every `test_*` callable cleanly.
 */

const PYODIDE_VERSION = "0.27.5"
const PYODIDE_INDEX_URL = `https://cdn.jsdelivr.net/pyodide/v${PYODIDE_VERSION}/full/`
const ALLOWED_PACKAGES = new Set(["networkx", "numpy", "scipy", "matplotlib"])

// Preserve native network constructors exclusively for Pyodide runtime/package loading,
// and block all network globals by default so user Python code (including deferred callbacks)
// cannot access the network outside Pyodide runtime/package loading.
const nativeFetch = typeof self.fetch === "function" ? self.fetch.bind(self) : null
const nativeXHR = typeof self.XMLHttpRequest === "function" ? self.XMLHttpRequest : null
const nativeWebSocket = typeof self.WebSocket === "function" ? self.WebSocket : null
const nativeEventSource = typeof self.EventSource === "function" ? self.EventSource : null
const nativeImportScripts =
  typeof self.importScripts === "function" ? self.importScripts.bind(self) : null

const blockedNetworkError = () =>
  new Error("Network access is disabled inside the Code Lab sandbox.")

const blockedFetch = () => Promise.reject(blockedNetworkError())
function BlockedXHR() {
  throw blockedNetworkError()
}
function BlockedWS() {
  throw blockedNetworkError()
}
function BlockedES() {
  throw blockedNetworkError()
}
const blockedImportScripts = () => {
  throw blockedNetworkError()
}

function blockNetwork() {
  self.fetch = blockedFetch
  self.XMLHttpRequest = BlockedXHR
  self.WebSocket = BlockedWS
  self.EventSource = BlockedES
  if (nativeImportScripts) self.importScripts = blockedImportScripts
}

async function withNetworkAllowed(fn) {
  if (nativeFetch) self.fetch = nativeFetch
  if (nativeXHR) self.XMLHttpRequest = nativeXHR
  if (nativeWebSocket) self.WebSocket = nativeWebSocket
  if (nativeEventSource) self.EventSource = nativeEventSource
  if (nativeImportScripts) self.importScripts = nativeImportScripts

  try {
    return await fn()
  } finally {
    blockNetwork()
  }
}

blockNetwork()

let pyodideInstance = null
let pyodideLoadingPromise = null
const loadedPackages = new Set()

const postStatus = (phase, detail = "") => {
  self.postMessage({type: "status", phase, detail})
}

async function ensurePyodide() {
  if (pyodideInstance) return pyodideInstance
  if (pyodideLoadingPromise) return pyodideLoadingPromise

  pyodideLoadingPromise = withNetworkAllowed(async () => {
    postStatus("loading_runtime", PYODIDE_VERSION)
    if (typeof self.loadPyodide !== "function") {
      self.importScripts(`${PYODIDE_INDEX_URL}pyodide.js`)
    }
    const py = await self.loadPyodide({indexURL: PYODIDE_INDEX_URL})
    pyodideInstance = py
    postStatus("runtime_ready", PYODIDE_VERSION)
    return py
  }).catch((err) => {
    pyodideLoadingPromise = null
    throw err
  })

  return pyodideLoadingPromise
}

function detectPackagesToLoad(requested, code) {
  const toLoad = []
  const list = Array.isArray(requested) ? requested : []

  for (const pkg of list) {
    const clean = typeof pkg === "string" ? pkg.trim().toLowerCase() : ""
    if (ALLOWED_PACKAGES.has(clean) && !loadedPackages.has(clean)) {
      toLoad.push(clean)
    }
  }

  // Auto-load matplotlib if the user's code imports matplotlib/pyplot.
  if (
    typeof code === "string" &&
    /\b(matplotlib|pyplot)\b/.test(code) &&
    !loadedPackages.has("matplotlib") &&
    !toLoad.includes("matplotlib")
  ) {
    toLoad.push("matplotlib")
  }

  return toLoad
}

async function ensurePackages(pyodide, requested, code) {
  const toLoad = detectPackagesToLoad(requested, code)
  if (toLoad.length === 0) return

  postStatus("loading_packages", toLoad.join(", "))
  await withNetworkAllowed(async () => {
    await pyodide.loadPackage(toLoad)
  })
  for (const pkg of toLoad) {
    loadedPackages.add(pkg)
  }
}

const RUN_HARNESS_PY = `
import base64
import contextlib
import io
import json
import sys
import time
import traceback
import warnings

sys.dont_write_bytecode = True

def _nol_collect_figures():
    figs = []
    if "matplotlib.pyplot" in sys.modules:
        plt = sys.modules["matplotlib.pyplot"]
        try:
            for num in list(plt.get_fignums()):
                fig = plt.figure(num)
                buf = io.BytesIO()
                fig.savefig(buf, format="png", dpi=130, bbox_inches="tight")
                buf.seek(0)
                figs.append("data:image/png;base64," + base64.b64encode(buf.read()).decode("ascii"))
        finally:
            plt.close("all")
    return figs

def _nol_configure_matplotlib():
    warnings.filterwarnings("ignore", message="FigureCanvasAgg is non-interactive")
    if "matplotlib" in sys.modules:
        try:
            sys.modules["matplotlib"].use("Agg", force=True)
        except Exception:
            pass
    else:
        try:
            import matplotlib
            matplotlib.use("Agg", force=True)
        except Exception:
            pass

def _nol_run_code(source_code):
    _nol_configure_matplotlib()
    stdout_buf = io.StringIO()
    stderr_buf = io.StringIO()
    t0 = time.perf_counter()
    ok = True
    error_msg = None
    namespace = {"__name__": "__main__", "__file__": "submission.py"}
    with contextlib.redirect_stdout(stdout_buf), contextlib.redirect_stderr(stderr_buf):
        try:
            compiled = compile(source_code, "submission.py", "exec")
            exec(compiled, namespace)
        except BaseException:
            ok = False
            error_msg = traceback.format_exc()
    figures = _nol_collect_figures()
    duration_ms = int((time.perf_counter() - t0) * 1000)
    return json.dumps({
        "ok": ok,
        "stdout": stdout_buf.getvalue(),
        "stderr": stderr_buf.getvalue(),
        "figures": figures,
        "error": error_msg,
        "duration_ms": duration_ms,
    })

def _nol_run_tests():
    import importlib
    _nol_configure_matplotlib()
    stdout_buf = io.StringIO()
    stderr_buf = io.StringIO()
    t0 = time.perf_counter()
    results = []
    error_msg = None

    if "/home/pyodide" not in sys.path:
        sys.path.insert(0, "/home/pyodide")

    for mod_name in ("submission", "tests"):
        sys.modules.pop(mod_name, None)
    importlib.invalidate_caches()

    with contextlib.redirect_stdout(stdout_buf), contextlib.redirect_stderr(stderr_buf):
        try:
            importlib.import_module("submission")
            tests_mod = importlib.import_module("tests")
        except BaseException:
            error_msg = traceback.format_exc()
            tests_mod = None

        if tests_mod is not None:
            test_names = sorted(
                name
                for name in dir(tests_mod)
                if name.startswith("test_") and callable(getattr(tests_mod, name))
            )
            for name in test_names:
                fn = getattr(tests_mod, name)
                t_start = time.perf_counter()
                try:
                    fn()
                    results.append({
                        "name": name,
                        "passed": True,
                        "message": "",
                        "duration_ms": int((time.perf_counter() - t_start) * 1000),
                    })
                except AssertionError as exc:
                    msg = str(exc).strip() or "AssertionError"
                    results.append({
                        "name": name,
                        "passed": False,
                        "message": msg,
                        "duration_ms": int((time.perf_counter() - t_start) * 1000),
                    })
                except BaseException as exc:
                    msg = f"{type(exc).__name__}: {exc}".strip()
                    results.append({
                        "name": name,
                        "passed": False,
                        "message": msg,
                        "duration_ms": int((time.perf_counter() - t_start) * 1000),
                    })

    figures = _nol_collect_figures()
    duration_ms = int((time.perf_counter() - t0) * 1000)
    passed_count = sum(1 for r in results if r["passed"])
    total_count = len(results)
    all_ok = (error_msg is None) and (total_count > 0) and (passed_count == total_count)

    return json.dumps({
        "ok": all_ok,
        "passed_count": passed_count,
        "total_count": total_count,
        "tests": results,
        "stdout": stdout_buf.getvalue(),
        "stderr": stderr_buf.getvalue(),
        "figures": figures,
        "error": error_msg,
        "duration_ms": duration_ms,
    })
`

let harnessInstalled = false

async function ensureHarness(pyodide) {
  if (harnessInstalled) return
  pyodide.runPython(RUN_HARNESS_PY)
  harnessInstalled = true
}

self.onmessage = async (event) => {
  const msg = event.data || {}
  const {type, id} = msg

  try {
    if (type === "preload") {
      const pyodide = await ensurePyodide()
      await ensurePackages(pyodide, msg.packages || [], "")
      await ensureHarness(pyodide)
      self.postMessage({type: "ready", id})
      return
    }

    if (type === "run") {
      const source = typeof msg.code === "string" ? msg.code : ""
      const pyodide = await ensurePyodide()
      await ensurePackages(pyodide, msg.packages || [], source)
      await ensureHarness(pyodide)
      postStatus("running", msg.target || "editor")

      blockNetwork()
      pyodide.globals.set("_nol_src", source)
      let jsonStr
      try {
        jsonStr = pyodide.runPython("_nol_run_code(_nol_src)")
      } finally {
        pyodide.globals.delete("_nol_src")
      }

      const parsed = JSON.parse(jsonStr)
      self.postMessage({
        type: "result",
        id,
        mode: "run",
        target: msg.target || "editor",
        ...parsed,
      })
      return
    }

    if (type === "test") {
      const source = typeof msg.code === "string" ? msg.code : ""
      const testsCode = typeof msg.tests_code === "string" ? msg.tests_code : ""
      const pyodide = await ensurePyodide()
      await ensurePackages(pyodide, msg.packages || [], `${source}\n${testsCode}`)
      await ensureHarness(pyodide)
      postStatus("testing", "")

      blockNetwork()
      pyodide.FS.writeFile("/home/pyodide/submission.py", source, {encoding: "utf8"})
      pyodide.FS.writeFile("/home/pyodide/tests.py", testsCode, {encoding: "utf8"})
      const jsonStr = pyodide.runPython("_nol_run_tests()")

      const parsed = JSON.parse(jsonStr)
      self.postMessage({
        type: "result",
        id,
        mode: "test",
        ...parsed,
      })
      return
    }
  } catch (err) {
    self.postMessage({
      type: "result",
      id,
      mode: type || "run",
      target: msg.target || "editor",
      ok: false,
      stdout: "",
      stderr: "",
      figures: [],
      tests: [],
      passed_count: 0,
      total_count: 0,
      error: err && err.message ? String(err.message) : String(err),
      duration_ms: 0,
    })
  }
}
