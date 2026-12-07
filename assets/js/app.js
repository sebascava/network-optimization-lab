// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/network_optimization_lab"
import {showProgressBar, hideProgressBar} from "./progress_bar"
import {Math} from "./hooks/math"
import {Shortcuts} from "./hooks/shortcuts"
import {Stopwatch} from "./hooks/stopwatch"

const PROGRESS_STORAGE_KEY = "nol:progress:v1"

const systemTheme = () =>
  window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light"

const syncThemeButtons = (activeChoice) => {
  document.querySelectorAll("[data-phx-theme]").forEach((btn) => {
    btn.setAttribute("aria-pressed", String(btn.dataset.phxTheme === activeChoice))
  })
}

const readStoredTheme = () => {
  try {
    return localStorage.getItem("phx:theme") || "system"
  } catch (_err) {
    return "system"
  }
}

const setTheme = (theme) => {
  const choice = theme === "light" || theme === "dark" ? theme : "system"
  try {
    if (choice === "system") {
      localStorage.removeItem("phx:theme")
    } else {
      localStorage.setItem("phx:theme", choice)
    }
  } catch (_err) {
    // Ignore storage restrictions
  }

  if (choice === "system") {
    document.documentElement.setAttribute("data-theme", systemTheme())
    document.documentElement.setAttribute("data-theme-source", "system")
  } else {
    document.documentElement.setAttribute("data-theme", choice)
    document.documentElement.setAttribute("data-theme-source", "user")
  }
  syncThemeButtons(choice)
}

if (!document.documentElement.hasAttribute("data-theme")) {
  setTheme(readStoredTheme())
} else {
  syncThemeButtons(readStoredTheme())
}

window.addEventListener("storage", (e) => {
  if (e.key === "phx:theme") setTheme(e.newValue || "system")
})

window.addEventListener("phx:set-theme", (e) => {
  const btn = e.target && e.target.closest ? e.target.closest("[data-phx-theme]") : null
  if (btn && btn.dataset.phxTheme) {
    setTheme(btn.dataset.phxTheme)
  }
})

window.matchMedia("(prefers-color-scheme: dark)").addEventListener("change", () => {
  if (document.documentElement.getAttribute("data-theme-source") === "system") {
    document.documentElement.setAttribute("data-theme", systemTheme())
  }
})

const persistLocale = (locale) => {
  if (locale !== "en" && locale !== "es") return

  document.documentElement.setAttribute("lang", locale)
  document.cookie = `nol_locale=${locale}; path=/; max-age=31536000; SameSite=Lax`

  let doc = {version: 1}
  try {
    const raw = localStorage.getItem(PROGRESS_STORAGE_KEY)
    if (raw) {
      const parsed = JSON.parse(raw)
      if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
        doc = parsed
      }
    }
  } catch (_err) {
    doc = {version: 1}
  }

  try {
    doc.version = typeof doc.version === "number" ? doc.version : 1
    doc.lang = locale
    localStorage.setItem(PROGRESS_STORAGE_KEY, JSON.stringify(doc))
  } catch (_err) {
    // Ignore storage errors (e.g. private browsing restrictions)
  }
}

window.addEventListener("phx:locale:changed", ({detail}) => {
  if (detail && detail.locale) {
    persistLocale(detail.locale)
  }
})

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks, Math, Shortcuts, Stopwatch},
})

// Show progress bar on live navigation and form submits
window.addEventListener("phx:page-loading-start", _info => showProgressBar(300))
window.addEventListener("phx:page-loading-stop", _info => {
  hideProgressBar()
  syncThemeButtons(readStoredTheme())
})

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    reloader.enableServerLogs()

    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if (keyDown === "c") {
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if (keyDown === "d") {
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}
