// Keyboard shortcuts for interactive TopicLive panels (worked examples, drills, flashcards).
// Ignores keystrokes inside form controls or when modifier keys are held.

const FORM_TAGS = new Set(["INPUT", "TEXTAREA", "SELECT"])

export const Shortcuts = {
  mounted() {
    this.handleKeyDown = (e) => {
      if (e.ctrlKey || e.metaKey || e.altKey) return
      if (e.target && (FORM_TAGS.has(e.target.tagName) || e.target.isContentEditable)) return

      const mode = this.el.dataset.shortcutMode

      if (mode === "examples") {
        if (e.key === "ArrowRight") {
          e.preventDefault()
          this.pushEvent("we_next_step", {})
        } else if (e.key === "ArrowLeft") {
          e.preventDefault()
          this.pushEvent("we_prev_step", {})
        }
      } else if (mode === "flashcards") {
        if (e.key === "ArrowRight") {
          e.preventDefault()
          this.pushEvent("fc_next", {})
        } else if (e.key === "ArrowLeft") {
          e.preventDefault()
          this.pushEvent("fc_prev", {})
        } else if (e.key === "f" || e.key === "F") {
          e.preventDefault()
          this.pushEvent("fc_flip", {})
        } else if (e.key === "1") {
          e.preventDefault()
          this.pushEvent("fc_grade", {result: "again"})
        } else if (e.key === "2") {
          e.preventDefault()
          this.pushEvent("fc_grade", {result: "good"})
        }
      } else if (mode === "notation") {
        if (["1", "2", "3", "4"].includes(e.key)) {
          e.preventDefault()
          this.pushEvent("drill_select", {index: String(Number(e.key) - 1)})
        } else if (e.key === "n" || e.key === "N") {
          e.preventDefault()
          this.pushEvent("drill_next", {})
        }
      }
    }

    window.addEventListener("keydown", this.handleKeyDown)
  },

  destroyed() {
    if (this.handleKeyDown) {
      window.removeEventListener("keydown", this.handleKeyDown)
    }
  },
}
