/**
 * Client-side Stopwatch hook for PracticeLive.
 *
 * Ticks once per second in the browser without sending WebSocket traffic on every tick,
 * supports hiding/showing the timer display and pausing/resuming, resets automatically
 * when `data-exercise-key` changes (e.g. "New instance"), and keeps all
 * `[data-stopwatch-input]` hidden inputs synchronized so part checks and self-assessments
 * record elapsed time accurately.
 */
export const Stopwatch = {
  mounted() {
    this.exerciseKey = this.el.dataset.exerciseKey || ""
    this.seconds = parseInt(this.el.dataset.initialSeconds || "0", 10) || 0
    this.paused = false
    this.hiddenTimer = false

    this.onDomUpdate = () => this.syncInputs()
    window.addEventListener("phx:update", this.onDomUpdate)

    this.bindControls()
    this.render()
    this.startTimer()

    this.handleEvent("stopwatch:reset", () => {
      this.seconds = 0
      this.paused = false
      this.render()
    })
  },

  updated() {
    const nextKey = this.el.dataset.exerciseKey || ""
    if (nextKey !== this.exerciseKey) {
      this.exerciseKey = nextKey
      this.seconds = 0
      this.paused = false
    }
    this.render()
  },

  destroyed() {
    this.stopTimer()
    if (this.onDomUpdate) {
      window.removeEventListener("phx:update", this.onDomUpdate)
    }
  },

  startTimer() {
    this.stopTimer()
    this.intervalId = window.setInterval(() => {
      if (!this.paused && document.visibilityState !== "hidden") {
        this.seconds += 1
        this.render()
      }
    }, 1000)
  },

  stopTimer() {
    if (this.intervalId) {
      window.clearInterval(this.intervalId)
      this.intervalId = null
    }
  },

  bindControls() {
    this.el.addEventListener("click", (e) => {
      const btn = e.target && e.target.closest ? e.target.closest("[data-stopwatch-action]") : null
      if (!btn) return

      const action = btn.dataset.stopwatchAction
      if (action === "toggle-pause") {
        e.preventDefault()
        this.paused = !this.paused
        this.render()
      } else if (action === "toggle-hide") {
        e.preventDefault()
        this.hiddenTimer = !this.hiddenTimer
        this.render()
      }
    })
  },

  formatTime(totalSeconds) {
    const mins = Math.floor(totalSeconds / 60)
    const secs = totalSeconds % 60
    return `${String(mins).padStart(2, "0")}:${String(secs).padStart(2, "0")}`
  },

  render() {
    const displayEl = this.el.querySelector("[data-stopwatch-display]")
    const hiddenMaskEl = this.el.querySelector("[data-stopwatch-masked]")
    const pauseBtn = this.el.querySelector("[data-stopwatch-action='toggle-pause']")
    const hideBtn = this.el.querySelector("[data-stopwatch-action='toggle-hide']")

    if (displayEl) {
      displayEl.textContent = this.formatTime(this.seconds)
      displayEl.classList.toggle("hidden", this.hiddenTimer)
    }

    if (hiddenMaskEl) {
      hiddenMaskEl.classList.toggle("hidden", !this.hiddenTimer)
    }

    if (pauseBtn) {
      pauseBtn.setAttribute("aria-pressed", String(this.paused))
      const pauseLabel = this.paused
        ? pauseBtn.dataset.resumeLabel || "Resume"
        : pauseBtn.dataset.pauseLabel || "Pause"
      pauseBtn.textContent = pauseLabel
    }

    if (hideBtn) {
      hideBtn.setAttribute("aria-pressed", String(this.hiddenTimer))
      const hideLabel = this.hiddenTimer
        ? hideBtn.dataset.showLabel || "Show timer"
        : hideBtn.dataset.hideLabel || "Hide timer"
      hideBtn.textContent = hideLabel
    }

    this.syncInputs()
  },

  syncInputs() {
    document.querySelectorAll("input[data-stopwatch-input]").forEach((inp) => {
      inp.value = String(this.seconds)
    })
  },
}
