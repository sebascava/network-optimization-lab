/**
 * Code Lab interactive LiveView hook (`docs/CODE_LAB.md` §4, `docs/ROADMAP.md` F5).
 *
 * Manages:
 * - Two CodeMirror 6 Python editors (runnable worked example + task editor).
 * - Per-exercise draft persistence in `localStorage` (`nol:code_lab:draft:<topic>/<id>`).
 * - Dedicated Pyodide Web Worker (`/assets/js/pyodide_worker.js`) created lazily on first run.
 * - Strict 20-second execution timeout: terminates and recreates the worker on infinite loops
 *   while keeping the UI responsive at all times.
 * - Rendering of captured `stdout`, `stderr`, Matplotlib PNG figures, and per-test pass/fail
 *   assertion cards, syncing pass/fail status back to LiveView for `nol:progress:v1["code_lab"]`.
 */
import {basicSetup} from "codemirror"
import {EditorView, keymap} from "@codemirror/view"
import {EditorState} from "@codemirror/state"
import {indentWithTab} from "@codemirror/commands"
import {python} from "@codemirror/lang-python"

export const EXECUTION_TIMEOUT_MS = 20_000
const RUNTIME_LOAD_TIMEOUT_MS = 90_000
const DRAFT_KEY_PREFIX = "nol:code_lab:draft:"
const WORKER_URL = "/assets/js/pyodide_worker.js"

const safeGetItem = (key) => {
  try {
    return localStorage.getItem(key)
  } catch (_err) {
    return null
  }
}

const safeSetItem = (key, value) => {
  try {
    localStorage.setItem(key, value)
  } catch (_err) {
    // Ignore private browsing or quota errors
  }
}

const safeRemoveItem = (key) => {
  try {
    localStorage.removeItem(key)
  } catch (_err) {
    // Ignore storage errors
  }
}

const nolEditorTheme = EditorView.theme({
  "&": {
    backgroundColor: "var(--nol-bg-surface)",
    color: "var(--nol-text-primary)",
    fontSize: "0.875rem",
    fontFamily: "var(--nol-font-mono)",
    borderRadius: "0.75rem",
  },
  ".cm-scroller": {
    fontFamily: "var(--nol-font-mono)",
    lineHeight: "1.6",
    maxHeight: "28rem",
    overflow: "auto",
  },
  ".cm-content": {
    padding: "0.75rem 0",
    caretColor: "var(--nol-accent)",
  },
  ".cm-gutters": {
    backgroundColor: "var(--nol-bg-subtle)",
    color: "var(--nol-text-muted)",
    borderRight: "1px solid var(--nol-border-subtle)",
    borderTopLeftRadius: "0.75rem",
    borderBottomLeftRadius: "0.75rem",
  },
  ".cm-activeLine": {
    backgroundColor: "color-mix(in srgb, var(--nol-accent) 7%, transparent)",
  },
  ".cm-activeLineGutter": {
    backgroundColor: "color-mix(in srgb, var(--nol-accent) 12%, transparent)",
  },
  "&.cm-focused": {
    outline: "2px solid var(--nol-focus-ring)",
    outlineOffset: "1px",
  },
})

const clearChildren = (el) => {
  while (el && el.firstChild) {
    el.removeChild(el.firstChild)
  }
}

export const CodeLab = {
  mounted() {
    this.worker = null
    this.busy = false
    this.activeRequestId = 0
    this.activeTarget = null
    this.execTimer = null
    this.loadTimer = null
    this.draftTimer = null
    this.exampleEditor = null
    this.taskEditor = null

    this.loadPayload()
    this.initEditors()
    this.bindButtons()
    this.bindServerEvents()
  },

  updated() {
    const prevKey = this.exerciseKey
    this.loadPayload()

    if (prevKey && this.exerciseKey && prevKey !== this.exerciseKey) {
      this.clearTimers()
      if (this.draftTimer) {
        window.clearTimeout(this.draftTimer)
        this.draftTimer = null
      }
      this.activeRequestId += 1
      this.terminateWorker()
      this.busy = false
      this.activeTarget = null
      if (this.exampleEditor) {
        this.exampleEditor.destroy()
        this.exampleEditor = null
      }
      if (this.taskEditor) {
        this.taskEditor.destroy()
        this.taskEditor = null
      }
      this.initEditors()
    }

    this.syncBusyButtons()
  },

  destroyed() {
    this.clearTimers()
    if (this.draftTimer) {
      window.clearTimeout(this.draftTimer)
      this.draftTimer = null
    }
    if (this.onClick) {
      this.el.removeEventListener("click", this.onClick)
      this.onClick = null
    }
    this.terminateWorker()
    if (this.exampleEditor) {
      this.exampleEditor.destroy()
      this.exampleEditor = null
    }
    if (this.taskEditor) {
      this.taskEditor.destroy()
      this.taskEditor = null
    }
  },

  loadPayload() {
    const raw = this.el.dataset.payload || "{}"
    let parsed = {}
    try {
      parsed = JSON.parse(raw)
    } catch (_err) {
      parsed = {}
    }

    this.exerciseKey = parsed.exercise_key || ""
    this.packages = Array.isArray(parsed.packages) ? parsed.packages : []
    this.exampleCode = typeof parsed.example_code === "string" ? parsed.example_code : ""
    this.starterCode = typeof parsed.starter_code === "string" ? parsed.starter_code : ""
    this.testsCode = typeof parsed.tests_code === "string" ? parsed.tests_code : ""
    this.labels = parsed.labels || {}
    this.draftStorageKey = `${DRAFT_KEY_PREFIX}${this.exerciseKey}`
  },

  initEditors() {
    const exampleMount = this.el.querySelector("[data-code-lab-example-editor]")
    if (exampleMount) {
      clearChildren(exampleMount)
      this.exampleEditor = new EditorView({
        state: EditorState.create({
          doc: this.exampleCode,
          extensions: [
            basicSetup,
            python(),
            nolEditorTheme,
            EditorView.contentAttributes.of({
              "aria-label": this.labels.example_editor_label || "Worked example Python editor",
            }),
            keymap.of([
              indentWithTab,
              {
                key: "Mod-Enter",
                run: () => {
                  this.runCode("example")
                  return true
                },
              },
            ]),
          ],
        }),
        parent: exampleMount,
      })
    }

    const taskMount = this.el.querySelector("[data-code-lab-task-editor]")
    if (taskMount) {
      clearChildren(taskMount)
      const savedDraft = safeGetItem(this.draftStorageKey)
      const initialDoc = typeof savedDraft === "string" && savedDraft.length > 0 ? savedDraft : this.starterCode

      this.taskEditor = new EditorView({
        state: EditorState.create({
          doc: initialDoc,
          extensions: [
            basicSetup,
            python(),
            nolEditorTheme,
            EditorView.contentAttributes.of({
              "aria-label": this.labels.task_editor_label || "Task Python editor",
            }),
            keymap.of([
              indentWithTab,
              {
                key: "Mod-Enter",
                run: () => {
                  this.runCode("task")
                  return true
                },
              },
              {
                key: "Mod-Shift-Enter",
                run: () => {
                  this.runTests()
                  return true
                },
              },
            ]),
            EditorView.updateListener.of((update) => {
              if (update.docChanged) {
                this.scheduleDraftSave()
              }
            }),
          ],
        }),
        parent: taskMount,
      })
    }
  },

  bindButtons() {
    this.onClick = (e) => {
      const btn = e.target && e.target.closest ? e.target.closest("[data-code-lab-action]") : null
      if (!btn) return

      const action = btn.dataset.codeLabAction
      if (action === "run-example") {
        e.preventDefault()
        this.runCode("example")
      } else if (action === "reset-example") {
        e.preventDefault()
        this.setEditorContent(this.exampleEditor, this.exampleCode)
      } else if (action === "run-task") {
        e.preventDefault()
        this.runCode("task")
      } else if (action === "run-tests") {
        e.preventDefault()
        this.runTests()
      } else if (action === "reset-task") {
        e.preventDefault()
        this.setEditorContent(this.taskEditor, this.starterCode)
        // Cancel the debounced save triggered synchronously by setEditorContent
        if (this.draftTimer) {
          window.clearTimeout(this.draftTimer)
          this.draftTimer = null
        }
        safeRemoveItem(this.draftStorageKey)
        this.setDraftStatus(this.labels.draft_reset || "Reset to starter code.")
      } else if (action === "stop") {
        e.preventDefault()
        this.abortRun(this.labels.stopped_by_user || "Execution stopped by user. Worker restarted.")
      }
    }
    this.el.addEventListener("click", this.onClick)
  },

  bindServerEvents() {
    this.handleEvent("code_lab:load_solution", (payload) => {
      if (payload && typeof payload.code === "string" && this.taskEditor) {
        this.setEditorContent(this.taskEditor, payload.code)
        this.saveDraftNow()
      }
    })
  },

  setEditorContent(editor, text) {
    if (!editor) return
    editor.dispatch({
      changes: {from: 0, to: editor.state.doc.length, insert: text},
    })
  },

  scheduleDraftSave() {
    if (this.draftTimer) window.clearTimeout(this.draftTimer)
    this.draftTimer = window.setTimeout(() => {
      this.saveDraftNow()
    }, 250)
  },

  saveDraftNow() {
    if (!this.taskEditor || !this.exerciseKey) return
    const text = this.taskEditor.state.doc.toString()
    safeSetItem(this.draftStorageKey, text)
    this.setDraftStatus(this.labels.draft_saved || "Draft saved locally")
  },

  setDraftStatus(msg) {
    const el = this.el.querySelector("[data-code-lab-draft-status]")
    if (el) el.textContent = msg
  },

  ensureWorker() {
    if (this.worker) return this.worker

    const worker = new Worker(WORKER_URL)
    worker.onmessage = (event) => this.handleWorkerMessage(event.data || {})
    worker.onerror = (err) => {
      const msg = err && err.message ? err.message : (this.labels.worker_error || "Python worker error")
      this.abortRun(msg)
    }

    this.worker = worker
    return worker
  },

  terminateWorker() {
    if (this.worker) {
      try {
        this.worker.terminate()
      } catch (_err) {
        // Ignore termination errors
      }
      this.worker = null
    }
  },

  clearTimers() {
    if (this.execTimer) {
      window.clearTimeout(this.execTimer)
      this.execTimer = null
    }
    if (this.loadTimer) {
      window.clearTimeout(this.loadTimer)
      this.loadTimer = null
    }
  },

  syncBusyButtons() {
    this.el.querySelectorAll("[data-code-lab-run-btn]").forEach((btn) => {
      btn.disabled = this.busy
    })
    this.el.querySelectorAll("[data-code-lab-stop-btn]").forEach((btn) => {
      btn.classList.toggle("hidden", !this.busy)
      btn.classList.toggle("inline-flex", this.busy)
    })
  },

  setBusy(isBusy, target = null, statusText = "") {
    this.busy = isBusy
    this.activeTarget = isBusy ? target : null
    this.syncBusyButtons()

    const statusEl = this.el.querySelector("[data-code-lab-worker-status]")
    if (statusEl) {
      statusEl.textContent = statusText || (isBusy ? (this.labels.running || "Running…") : (this.labels.ready || "Ready"))
    }
  },

  startLoadTimeout(reqId) {
    this.clearTimers()
    this.loadTimer = window.setTimeout(() => {
      if (this.activeRequestId !== reqId || !this.busy) return
      this.abortRun(
        this.labels.load_timeout ||
          "Loading Pyodide took too long. Check your internet connection and try again."
      )
    }, RUNTIME_LOAD_TIMEOUT_MS)
  },

  startExecutionTimeout(reqId) {
    if (this.loadTimer) {
      window.clearTimeout(this.loadTimer)
      this.loadTimer = null
    }
    if (this.execTimer) {
      window.clearTimeout(this.execTimer)
    }
    this.execTimer = window.setTimeout(() => {
      if (this.activeRequestId !== reqId || !this.busy) return
      this.abortRun(
        this.labels.timeout_message ||
          "Time limit exceeded (20 s). Execution was stopped and the Python worker was restarted."
      )
    }, EXECUTION_TIMEOUT_MS)
  },

  abortRun(reason) {
    const target = this.activeTarget || "task"
    this.clearTimers()
    this.activeRequestId += 1
    this.terminateWorker()
    // Pre-create a fresh worker immediately so subsequent runs recover cleanly
    try {
      this.ensureWorker()
    } catch (_err) {
      // Ignore if Worker is unavailable in test environments
    }

    this.setBusy(false, null, this.labels.restarted || "Worker restarted")
    this.renderOutput(target, {
      mode: "run",
      ok: false,
      stdout: "",
      stderr: "",
      figures: [],
      tests: [],
      error: reason,
      duration_ms: EXECUTION_TIMEOUT_MS,
    })
  },

  runCode(target) {
    if (this.busy) return
    const editor = target === "example" ? this.exampleEditor : this.taskEditor
    if (!editor) return

    const code = editor.state.doc.toString()
    if (target === "task") this.saveDraftNow()

    const reqId = ++this.activeRequestId
    this.setBusy(true, target, this.labels.starting || "Starting Python runtime…")
    this.renderRunningState(target)
    this.startLoadTimeout(reqId)

    const worker = this.ensureWorker()
    worker.postMessage({
      type: "run",
      id: reqId,
      target,
      code,
      packages: this.packages,
    })
  },

  runTests() {
    if (this.busy || !this.taskEditor) return
    this.saveDraftNow()

    const code = this.taskEditor.state.doc.toString()
    const reqId = ++this.activeRequestId
    this.setBusy(true, "task", this.labels.starting || "Starting Python runtime…")
    this.renderRunningState("task")
    this.startLoadTimeout(reqId)

    const worker = this.ensureWorker()
    worker.postMessage({
      type: "test",
      id: reqId,
      target: "task",
      code,
      tests_code: this.testsCode,
      packages: this.packages,
    })
  },

  handleWorkerMessage(msg) {
    if (msg.type === "status") {
      if (!this.busy) return
      const phase = msg.phase
      if (phase === "loading_runtime") {
        this.setBusy(true, this.activeTarget, this.labels.loading_runtime || "Loading Pyodide (first visit)…")
      } else if (phase === "loading_packages") {
        const prefix = this.labels.loading_packages || "Loading packages:"
        this.setBusy(true, this.activeTarget, `${prefix} ${msg.detail}`)
      } else if (phase === "running" || phase === "testing") {
        const label =
          phase === "testing"
            ? (this.labels.running_tests || "Running tests…")
            : (this.labels.running || "Running Python…")
        this.setBusy(true, this.activeTarget, label)
        this.startExecutionTimeout(this.activeRequestId)
      }
      return
    }

    if (msg.type === "result") {
      if (msg.id !== this.activeRequestId) return
      this.clearTimers()

      const target = msg.target === "example" ? "example" : "task"
      this.setBusy(false, null, this.labels.ready || "Ready")
      this.renderOutput(target, msg)

      if (msg.mode === "test") {
        this.pushEvent("code_lab:test_result", {
          passed: Boolean(msg.ok),
          passed_count: Number(msg.passed_count) || 0,
          total_count: Number(msg.total_count) || 0,
          duration_ms: Number(msg.duration_ms) || 0,
        })
      }
    }
  },

  renderRunningState(target) {
    const container = this.outputContainer(target)
    if (!container) return
    clearChildren(container)
    const p = document.createElement("p")
    p.className = "text-xs font-medium text-slate-600 dark:text-slate-400"
    p.textContent = this.labels.running || "Running Python in browser Web Worker…"
    container.appendChild(p)
  },

  outputContainer(target) {
    return target === "example"
      ? this.el.querySelector("[data-code-lab-example-output]")
      : this.el.querySelector("[data-code-lab-task-output]")
  },

  renderOutput(target, res) {
    const container = this.outputContainer(target)
    if (!container) return
    clearChildren(container)

    // 1. Test summary & per-test breakdown
    if (res.mode === "test" && Array.isArray(res.tests) && res.tests.length > 0) {
      const summary = document.createElement("div")
      summary.className = res.ok
        ? "mb-3 flex flex-wrap items-center justify-between gap-2 rounded-lg border border-emerald-300 bg-emerald-50 px-3.5 py-2 text-xs font-semibold text-emerald-900 dark:border-emerald-800 dark:bg-emerald-950/50 dark:text-emerald-200"
        : "mb-3 flex flex-wrap items-center justify-between gap-2 rounded-lg border border-rose-300 bg-rose-50 px-3.5 py-2 text-xs font-semibold text-rose-900 dark:border-rose-800 dark:bg-rose-950/50 dark:text-rose-200"

      const left = document.createElement("span")
      left.textContent = res.ok
        ? `${this.labels.all_tests_passed || "All tests passed"} (${res.passed_count}/${res.total_count})`
        : `${this.labels.some_tests_failed || "Tests failed"} (${res.passed_count}/${res.total_count})`

      const right = document.createElement("span")
      right.className = "nol-mono opacity-80"
      right.textContent = `${res.duration_ms || 0} ms`

      summary.appendChild(left)
      summary.appendChild(right)
      container.appendChild(summary)

      const list = document.createElement("ul")
      list.className = "mb-3 space-y-1.5"
      for (const t of res.tests) {
        const li = document.createElement("li")
        li.className = t.passed
          ? "rounded-lg border border-emerald-200/80 bg-emerald-50/40 px-3 py-2 text-xs dark:border-emerald-900/60 dark:bg-emerald-950/25"
          : "rounded-lg border border-rose-200/80 bg-rose-50/60 px-3 py-2 text-xs dark:border-rose-900/60 dark:bg-rose-950/30"

        const row = document.createElement("div")
        row.className = "flex items-center justify-between gap-2"

        const nameSpan = document.createElement("span")
        nameSpan.className = t.passed
          ? "nol-mono font-semibold text-emerald-800 dark:text-emerald-300"
          : "nol-mono font-semibold text-rose-800 dark:text-rose-300"
        nameSpan.textContent = `${t.passed ? "PASS" : "FAIL"}  ${t.name}`

        const msSpan = document.createElement("span")
        msSpan.className = "nol-mono text-[11px] text-slate-500 dark:text-slate-400"
        msSpan.textContent = `${t.duration_ms || 0} ms`

        row.appendChild(nameSpan)
        row.appendChild(msSpan)
        li.appendChild(row)

        if (!t.passed && t.message) {
          const msgEl = document.createElement("pre")
          msgEl.className = "nol-mono mt-1.5 whitespace-pre-wrap text-[11px] text-rose-900 dark:text-rose-200"
          msgEl.textContent = t.message
          li.appendChild(msgEl)
        }

        list.appendChild(li)
      }
      container.appendChild(list)
    }

    // 2. Captured stdout
    if (res.stdout && res.stdout.length > 0) {
      const pre = document.createElement("pre")
      pre.className =
        "nol-mono mb-2 max-h-64 overflow-auto whitespace-pre-wrap rounded-lg border border-slate-200 bg-slate-950 p-3 text-xs text-slate-100 dark:border-slate-800"
      pre.textContent = res.stdout
      container.appendChild(pre)
    }

    // 3. Captured stderr
    if (res.stderr && res.stderr.length > 0) {
      const pre = document.createElement("pre")
      pre.className =
        "nol-mono mb-2 max-h-48 overflow-auto whitespace-pre-wrap rounded-lg border border-amber-300 bg-amber-50 p-3 text-xs text-amber-950 dark:border-amber-800 dark:bg-amber-950/40 dark:text-amber-100"
      pre.textContent = res.stderr
      container.appendChild(pre)
    }

    // 4. Error / Traceback / Timeout
    if (res.error) {
      const pre = document.createElement("pre")
      pre.className =
        "nol-mono mb-2 max-h-64 overflow-auto whitespace-pre-wrap rounded-lg border border-rose-300 bg-rose-50 p-3 text-xs text-rose-950 dark:border-rose-800 dark:bg-rose-950/40 dark:text-rose-100"
      pre.textContent = res.error
      container.appendChild(pre)
    }

    // 5. Matplotlib PNG figures
    if (Array.isArray(res.figures) && res.figures.length > 0) {
      const figWrap = document.createElement("div")
      figWrap.className = "mt-2 space-y-3"
      res.figures.forEach((src, i) => {
        if (typeof src === "string" && src.startsWith("data:image/png;base64,")) {
          const img = document.createElement("img")
          img.src = src
          const altPrefix = this.labels.figure_alt || "Matplotlib figure"
          img.alt = `${altPrefix} ${i + 1}`
          img.className = "max-w-full rounded-lg border border-slate-200 bg-white p-2 shadow-2xs dark:border-slate-700"
          figWrap.appendChild(img)
        }
      })
      container.appendChild(figWrap)
    }

    // 6. Empty output confirmation for clean run
    if (
      container.childElementCount === 0 &&
      res.ok
    ) {
      const p = document.createElement("p")
      p.className = "text-xs text-slate-600 dark:text-slate-400"
      p.textContent = `${this.labels.finished_no_output || "Completed with no console output."} (${res.duration_ms || 0} ms)`
      container.appendChild(p)
    }
  },
}
