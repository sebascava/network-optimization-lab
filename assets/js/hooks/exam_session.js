// Client-side Exam Simulation hook (`docs/SPEC.md` §4.7, `docs/ROADMAP.md` F4).
// Manages the global countdown, per-problem time budget indicator, automatic time-up
// submission, and full reload recovery via `localStorage` (`nol:exam:active:v1`).

export const ACTIVE_EXAM_STORAGE_KEY = "nol:exam:active:v1"

const isPlainObject = (val) =>
  Boolean(val) && typeof val === "object" && !Array.isArray(val)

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
    return true
  } catch (_err) {
    return false
  }
}

const safeRemoveItem = (key) => {
  try {
    localStorage.removeItem(key)
  } catch (_err) {
    // Ignore storage restrictions
  }
}

export const sanitizeProblemSeconds = (raw) => {
  if (!isPlainObject(raw)) return {}
  const clean = {}
  for (const [k, v] of Object.entries(raw)) {
    const n = Number(v)
    if (Number.isFinite(n) && n >= 0) {
      clean[k] = Math.floor(n)
    }
  }
  return clean
}

export const readActiveExamState = () => {
  const raw = safeGetItem(ACTIVE_EXAM_STORAGE_KEY)
  if (!raw) return null

  try {
    const parsed = JSON.parse(raw)
    if (
      !isPlainObject(parsed) ||
      typeof parsed.exam_id !== "string" ||
      parsed.exam_id.length === 0 ||
      typeof parsed.remaining_seconds !== "number" ||
      !Number.isFinite(parsed.remaining_seconds) ||
      parsed.remaining_seconds < 0
    ) {
      safeRemoveItem(ACTIVE_EXAM_STORAGE_KEY)
      return null
    }
    return parsed
  } catch (_err) {
    safeRemoveItem(ACTIVE_EXAM_STORAGE_KEY)
    return null
  }
}

export const formatClock = (totalSeconds) => {
  const safe = Math.max(0, Math.floor(totalSeconds || 0))
  const hrs = Math.floor(safe / 3600)
  const mins = Math.floor((safe % 3600) / 60)
  const secs = safe % 60

  if (hrs > 0) {
    return `${String(hrs).padStart(2, "0")}:${String(mins).padStart(2, "0")}:${String(secs).padStart(2, "0")}`
  }
  return `${String(mins).padStart(2, "0")}:${String(secs).padStart(2, "0")}`
}

export const ExamSession = {
  mounted() {
    this.mode = this.el.dataset.examMode || "config"
    this.examId = this.el.dataset.examId || ""
    this.totalSeconds = parseInt(this.el.dataset.totalSeconds || "3600", 10) || 3600
    this.currentIndex = parseInt(this.el.dataset.currentIndex || "0", 10) || 0
    this.budgetSeconds = parseInt(this.el.dataset.problemBudgetSeconds || "360", 10) || 360
    this.remainingSeconds = this.totalSeconds
    this.totalElapsed = 0
    this.problemSeconds = {}
    this.answers = {}
    this.timeUpSent = false
    this.pendingRestore = false

    this.onDomUpdate = () => {
      if (this.mode === "running") {
        this.renderDisplays()
      } else {
        this.syncInputs()
      }
    }
    window.addEventListener("phx:update", this.onDomUpdate)

    this.handleEvent("exam:sync_state", (payload) => {
      if (!payload || payload.exam_id !== this.examId) return
      if (typeof payload.current_index === "number") {
        this.currentIndex = payload.current_index
      }
      if (isPlainObject(payload.answers)) {
        this.answers = payload.answers
      }
      this.pendingRestore = false
      this.persistState()
      this.renderDisplays()
    })

    this.handleEvent("exam:clear_state", (payload) => {
      this.stopTimer()
      this.pendingRestore = false
      const stored = readActiveExamState()
      if (!payload || !payload.exam_id || (stored && stored.exam_id === payload.exam_id)) {
        safeRemoveItem(ACTIVE_EXAM_STORAGE_KEY)
      }
    })

    this.handleEvent("exam:reset_state", (payload) => {
      if (payload && payload.exam_id && payload.exam_id !== this.examId) return
      this.stopTimer()
      safeRemoveItem(ACTIVE_EXAM_STORAGE_KEY)
      this.totalSeconds = parseInt(this.el.dataset.totalSeconds || "3600", 10) || 3600
      this.remainingSeconds = this.totalSeconds
      this.totalElapsed = 0
      this.currentIndex = 0
      this.problemSeconds = {}
      this.answers = {}
      this.timeUpSent = false
      this.pendingRestore = false

      if (this.mode === "running") {
        this.persistState()
        this.renderDisplays()
        this.startTimer()
      }
    })

    if (this.mode === "config") {
      this.notifyExistingActiveExam()
    } else if (this.mode === "running") {
      this.restoreOrInitRunningExam()
      this.renderDisplays()
      this.startTimer()
    }
  },

  reconnected() {
    if (this.mode === "running") {
      if (this.remainingSeconds <= 0) {
        this.timeUpSent = false
        this.triggerTimeUp()
      } else {
        const stored = readActiveExamState()
        if (stored && stored.exam_id === this.examId) {
          this.pendingRestore = true
          this.pushEvent("exam:restore", stored)
        }
      }
    }
  },

  updated() {
    const nextMode = this.el.dataset.examMode || "config"
    const nextExamId = this.el.dataset.examId || ""
    const nextIndex = parseInt(this.el.dataset.currentIndex || "0", 10) || 0
    const nextBudget = parseInt(this.el.dataset.problemBudgetSeconds || "360", 10) || 360

    this.budgetSeconds = nextBudget

    if (nextMode !== this.mode || nextExamId !== this.examId) {
      this.stopTimer()
      this.mode = nextMode
      this.examId = nextExamId
      this.totalSeconds = parseInt(this.el.dataset.totalSeconds || "3600", 10) || 3600
      this.currentIndex = nextIndex
      this.timeUpSent = false
      this.pendingRestore = false

      if (this.mode === "running") {
        this.restoreOrInitRunningExam()
        this.renderDisplays()
        this.startTimer()
      } else if (this.mode === "config") {
        this.notifyExistingActiveExam()
      }
      return
    }

    if (this.mode === "running") {
      if (this.pendingRestore) {
        if (nextIndex === this.currentIndex) {
          this.pendingRestore = false
        }
      } else if (nextIndex !== this.currentIndex) {
        this.currentIndex = nextIndex
        this.persistState()
      }
      this.renderDisplays()
    }
  },

  destroyed() {
    this.stopTimer()
    if (this.onDomUpdate) {
      window.removeEventListener("phx:update", this.onDomUpdate)
    }
  },

  notifyExistingActiveExam() {
    const stored = readActiveExamState()
    if (
      stored &&
      typeof stored.url === "string" &&
      stored.url.startsWith("/exam?") &&
      typeof stored.remaining_seconds === "number" &&
      stored.remaining_seconds > 0
    ) {
      this.pushEvent("exam:active_found", {
        exam_id: stored.exam_id,
        url: stored.url,
        remaining_seconds: stored.remaining_seconds,
      })
    }
  },

  restoreOrInitRunningExam() {
    const stored = readActiveExamState()
    if (stored && stored.exam_id === this.examId) {
      this.remainingSeconds = Math.min(
        this.totalSeconds,
        Math.max(0, Math.floor(Number(stored.remaining_seconds) || 0))
      )
      this.totalElapsed = Math.max(0, Math.floor(Number(stored.total_elapsed_seconds) || 0))
      this.currentIndex = Math.max(0, Math.floor(Number(stored.current_index) || 0))
      this.problemSeconds = sanitizeProblemSeconds(stored.problem_seconds)
      this.answers = isPlainObject(stored.answers) ? {...stored.answers} : {}

      if (this.remainingSeconds <= 0) {
        this.triggerTimeUp()
      } else {
        this.pendingRestore = true
        this.pushEvent("exam:restore", {
          ...stored,
          remaining_seconds: this.remainingSeconds,
          total_elapsed_seconds: this.totalElapsed,
          current_index: this.currentIndex,
          problem_seconds: this.problemSeconds,
          answers: this.answers,
        })
      }
    } else {
      this.remainingSeconds = this.totalSeconds
      this.totalElapsed = 0
      this.problemSeconds = {}
      this.answers = {}
      this.pendingRestore = false
      this.persistState()
    }
  },

  startTimer() {
    this.stopTimer()
    if (this.mode !== "running" || this.timeUpSent) return

    this.intervalId = window.setInterval(() => {
      if (this.mode !== "running" || this.timeUpSent) {
        this.stopTimer()
        return
      }

      this.remainingSeconds = Math.max(0, this.remainingSeconds - 1)
      this.totalElapsed += 1
      const key = String(this.currentIndex)
      this.problemSeconds[key] = (Number(this.problemSeconds[key]) || 0) + 1

      this.persistState()
      this.renderDisplays()

      if (this.remainingSeconds <= 0) {
        this.triggerTimeUp()
      }
    }, 1000)
  },

  stopTimer() {
    if (this.intervalId) {
      window.clearInterval(this.intervalId)
      this.intervalId = null
    }
  },

  triggerTimeUp() {
    if (this.timeUpSent) return
    this.timeUpSent = true
    this.stopTimer()
    this.pushEvent("exam_time_up", {
      remaining_seconds: 0,
      total_elapsed_seconds: this.totalElapsed,
      problem_seconds: this.problemSeconds,
      answers: this.answers,
    })
  },

  persistState() {
    if (this.mode !== "running" || !this.examId) return

    const url = `${window.location.pathname}${window.location.search}`
    safeSetItem(
      ACTIVE_EXAM_STORAGE_KEY,
      JSON.stringify({
        exam_id: this.examId,
        url,
        remaining_seconds: this.remainingSeconds,
        total_elapsed_seconds: this.totalElapsed,
        current_index: this.currentIndex,
        problem_seconds: this.problemSeconds,
        answers: this.answers,
        updated_at: Date.now(),
      })
    )
  },

  renderDisplays() {
    const countdownEl = this.el.querySelector("[data-exam-countdown]")
    const countdownBox = this.el.querySelector("[data-exam-countdown-box]")
    if (countdownEl) {
      countdownEl.textContent = formatClock(this.remainingSeconds)
    }
    if (countdownBox) {
      const urgency =
        this.remainingSeconds <= 60
          ? "critical"
          : this.remainingSeconds <= 300
            ? "warning"
            : "normal"
      countdownBox.setAttribute("data-urgency", urgency)
    }

    const probSecs = Number(this.problemSeconds[String(this.currentIndex)]) || 0
    const probElapsedEl = this.el.querySelector("[data-exam-problem-elapsed]")
    if (probElapsedEl) {
      probElapsedEl.textContent = formatClock(probSecs)
    }

    const budgetBarEl = this.el.querySelector("[data-exam-budget-bar]")
    if (budgetBarEl) {
      const pct = Math.min(100, Math.round((probSecs / Math.max(this.budgetSeconds, 1)) * 100))
      budgetBarEl.style.width = `${pct}%`
      const state =
        probSecs > this.budgetSeconds
          ? "over"
          : probSecs >= this.budgetSeconds * 0.8
            ? "near"
            : "ok"
      budgetBarEl.setAttribute("data-budget-state", state)
    }

    this.syncInputs()
  },

  syncInputs() {
    const probSecs = Number(this.problemSeconds[String(this.currentIndex)]) || 0
    const probJson = JSON.stringify(this.problemSeconds)
    document.querySelectorAll("input[data-exam-total-elapsed-input]").forEach((inp) => {
      inp.value = String(this.totalElapsed)
    })
    document.querySelectorAll("input[data-exam-remaining-input]").forEach((inp) => {
      inp.value = String(this.remainingSeconds)
    })
    document.querySelectorAll("input[data-exam-problem-seconds-input]").forEach((inp) => {
      inp.value = String(probSecs)
    })
    document.querySelectorAll("input[data-exam-problem-seconds-json-input]").forEach((inp) => {
      inp.value = probJson
    })
  },
}
