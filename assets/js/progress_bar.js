// Lightweight page-loading indicator for Phoenix LiveView navigation.

let barEl = null
let showTimer = null
let hideTimer = null

function ensureBar() {
  if (barEl) return barEl
  barEl = document.createElement("div")
  barEl.setAttribute("aria-hidden", "true")
  Object.assign(barEl.style, {
    position: "fixed",
    top: "0",
    left: "0",
    height: "2px",
    width: "0%",
    opacity: "0",
    zIndex: "9999",
    pointerEvents: "none",
    backgroundColor: "#0f766e",
    boxShadow: "0 0 8px rgba(15, 118, 110, 0.45)",
    transition: "width 240ms ease-out, opacity 180ms ease-in-out",
  })
  document.body.appendChild(barEl)
  return barEl
}

export function showProgressBar(delayMs = 300) {
  clearTimeout(showTimer)
  clearTimeout(hideTimer)

  showTimer = setTimeout(() => {
    const el = ensureBar()
    el.style.opacity = "1"
    el.style.width = "72%"
  }, delayMs)
}

export function hideProgressBar() {
  clearTimeout(showTimer)
  if (!barEl || barEl.style.opacity === "0") return

  barEl.style.width = "100%"
  hideTimer = setTimeout(() => {
    if (!barEl) return
    barEl.style.opacity = "0"
    setTimeout(() => {
      if (barEl && barEl.style.opacity === "0") {
        barEl.style.width = "0%"
      }
    }, 180)
  }, 120)
}
