// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/network_optimization_lab"
import {showProgressBar, hideProgressBar} from "./progress_bar"
import {Math} from "./hooks/math"

const PROGRESS_STORAGE_KEY = "nol:progress:v1"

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
  hooks: {...colocatedHooks, Math},
})

// Show progress bar on live navigation and form submits
window.addEventListener("phx:page-loading-start", _info => showProgressBar(300))
window.addEventListener("phx:page-loading-stop", _info => hideProgressBar())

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
