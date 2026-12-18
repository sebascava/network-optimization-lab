// Browser-only progress persistence hook (`docs/ARCHITECTURE.md` §6, `docs/ROADMAP.md` F3).
// Reads, migrates, backs up corrupted documents, and persists deltas under `nol:progress:v1`.

export const PROGRESS_STORAGE_KEY = "nol:progress:v1"
const LEGACY_STORAGE_KEYS = ["nol:progress:v0", "nol:progress"]
const CURRENT_VERSION = 1
const MAP_SECTIONS = ["exercises", "generated", "notation", "flashcards", "code_lab"]
const LEGACY_SIGNAL_KEYS = [
  "exercises",
  "generated",
  "notation",
  "flashcards",
  "exams",
  "code_lab",
  "items",
  "scores",
  "last_visited",
]

const isPlainObject = (val) =>
  Boolean(val) && typeof val === "object" && !Array.isArray(val)

const currentHtmlLang = () => {
  if (typeof document === "undefined" || !document.documentElement) return "en"
  const attr = document.documentElement.getAttribute("lang")
  return attr === "es" ? "es" : "en"
}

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

export const createFreshDoc = (lang = "en") => ({
  version: CURRENT_VERSION,
  lang: lang === "es" ? "es" : "en",
  exercises: {},
  generated: {},
  notation: {},
  flashcards: {},
  exams: [],
  code_lab: {},
  last_visited: null,
})

const backupCorruptAndReset = (rawString, fallbackLang) => {
  const backupKey = `nol:progress:corrupt:${Date.now()}`
  safeSetItem(backupKey, typeof rawString === "string" ? rawString : String(rawString))
  const fresh = createFreshDoc(fallbackLang)
  safeSetItem(PROGRESS_STORAGE_KEY, JSON.stringify(fresh))
  return {
    doc: fresh,
    status: "corrupt_reset",
    from_version: null,
    backup_key: backupKey,
  }
}

const hasValidSectionTypes = (obj) => {
  for (const key of MAP_SECTIONS) {
    if (obj[key] !== undefined && !isPlainObject(obj[key])) {
      return false
    }
  }
  if (obj.exams !== undefined && !Array.isArray(obj.exams)) {
    return false
  }
  if (
    obj.last_visited !== undefined &&
    obj.last_visited !== null &&
    typeof obj.last_visited !== "string"
  ) {
    return false
  }
  return true
}

const normalizeV1 = (obj, fallbackLang) => ({
  version: CURRENT_VERSION,
  lang: obj.lang === "es" || obj.lang === "en" ? obj.lang : (fallbackLang === "es" ? "es" : "en"),
  exercises: isPlainObject(obj.exercises) ? {...obj.exercises} : {},
  generated: isPlainObject(obj.generated) ? {...obj.generated} : {},
  notation: isPlainObject(obj.notation) ? {...obj.notation} : {},
  flashcards: isPlainObject(obj.flashcards) ? {...obj.flashcards} : {},
  exams: Array.isArray(obj.exams) ? [...obj.exams] : [],
  code_lab: isPlainObject(obj.code_lab) ? {...obj.code_lab} : {},
  last_visited: typeof obj.last_visited === "string" ? obj.last_visited : null,
})

const migrateV0ToV1 = (rawObj, fallbackLang) => {
  let exercises = {}
  if (isPlainObject(rawObj.exercises)) {
    exercises = {...rawObj.exercises}
  } else if (isPlainObject(rawObj.items)) {
    exercises = {...rawObj.items}
  } else if (isPlainObject(rawObj.scores)) {
    for (const [k, v] of Object.entries(rawObj.scores)) {
      const num = typeof v === "number" && Number.isFinite(v) ? Math.max(0, Math.min(1, v)) : 0
      exercises[k] = {attempts: 1, best: num, last_score: num, seconds: 0, hints: 0}
    }
  }

  return normalizeV1({...rawObj, version: CURRENT_VERSION, exercises}, fallbackLang)
}

const hasAnyLegacyData = (obj) =>
  obj.version === 0 || LEGACY_SIGNAL_KEYS.some((k) => Object.prototype.hasOwnProperty.call(obj, k))

const parseAndMigrateRaw = (raw, fallbackLang) => {
  if (typeof raw !== "string" || raw.trim() === "") {
    return backupCorruptAndReset(raw || "", fallbackLang)
  }

  let parsed
  try {
    parsed = JSON.parse(raw)
  } catch (_err) {
    return backupCorruptAndReset(raw, fallbackLang)
  }

  if (!isPlainObject(parsed)) {
    return backupCorruptAndReset(raw, fallbackLang)
  }

  const ver = parsed.version

  if (ver === undefined || ver === null || ver === 0) {
    if (
      (parsed.items !== undefined && !isPlainObject(parsed.items)) ||
      (parsed.scores !== undefined && !isPlainObject(parsed.scores)) ||
      !hasValidSectionTypes(parsed)
    ) {
      return backupCorruptAndReset(raw, fallbackLang)
    }

    if (hasAnyLegacyData(parsed)) {
      const migrated = migrateV0ToV1(parsed, fallbackLang)
      safeSetItem(PROGRESS_STORAGE_KEY, JSON.stringify(migrated))
      return {
        doc: migrated,
        status: "migrated",
        from_version: 0,
        backup_key: null,
      }
    }

    const fresh = createFreshDoc(parsed.lang || fallbackLang)
    safeSetItem(PROGRESS_STORAGE_KEY, JSON.stringify(fresh))
    return {
      doc: fresh,
      status: "ok",
      from_version: CURRENT_VERSION,
      backup_key: null,
    }
  }

  if (ver === CURRENT_VERSION) {
    if (!hasValidSectionTypes(parsed)) {
      return backupCorruptAndReset(raw, fallbackLang)
    }
    const clean = normalizeV1(parsed, fallbackLang)
    safeSetItem(PROGRESS_STORAGE_KEY, JSON.stringify(clean))
    return {
      doc: clean,
      status: "ok",
      from_version: CURRENT_VERSION,
      backup_key: null,
    }
  }

  // Negative, non-integer, or unsupported future schema version
  return backupCorruptAndReset(raw, fallbackLang)
}

export const loadProgressFromStorage = (fallbackLang = currentHtmlLang()) => {
  const raw = safeGetItem(PROGRESS_STORAGE_KEY)
  if (raw !== null) {
    return parseAndMigrateRaw(raw, fallbackLang)
  }

  for (const legacyKey of LEGACY_STORAGE_KEYS) {
    const legacyRaw = safeGetItem(legacyKey)
    if (legacyRaw !== null) {
      const result = parseAndMigrateRaw(legacyRaw, fallbackLang)
      safeRemoveItem(legacyKey)
      return result
    }
  }

  const fresh = createFreshDoc(fallbackLang)
  safeSetItem(PROGRESS_STORAGE_KEY, JSON.stringify(fresh))
  return {
    doc: fresh,
    status: "ok",
    from_version: CURRENT_VERSION,
    backup_key: null,
  }
}

export const applyProgressDelta = (baseDoc, delta) => {
  const next = normalizeV1(isPlainObject(baseDoc) ? baseDoc : createFreshDoc(), currentHtmlLang())
  if (!isPlainObject(delta)) return next

  for (const section of MAP_SECTIONS) {
    if (isPlainObject(delta[section])) {
      next[section] = {...next[section], ...delta[section]}
    }
  }

  if (Array.isArray(delta.exams)) {
    next.exams = [...delta.exams]
  }

  if (Object.prototype.hasOwnProperty.call(delta, "last_visited")) {
    next.last_visited = typeof delta.last_visited === "string" ? delta.last_visited : null
  }

  if (delta.lang === "en" || delta.lang === "es") {
    next.lang = delta.lang
  }

  return next
}

export const persistLocaleToProgress = (locale) => {
  if (locale !== "en" && locale !== "es") return

  const raw = safeGetItem(PROGRESS_STORAGE_KEY)
  if (raw === null) {
    const fresh = createFreshDoc(locale)
    safeSetItem(PROGRESS_STORAGE_KEY, JSON.stringify(fresh))
    return
  }

  try {
    const parsed = JSON.parse(raw)
    if (isPlainObject(parsed) && parsed.version === CURRENT_VERSION) {
      parsed.lang = locale
      safeSetItem(PROGRESS_STORAGE_KEY, JSON.stringify(parsed))
    }
  } catch (_err) {
    // Leave corrupt raw payload untouched so Progress.mounted() can back it up and notify the user.
  }
}

const triggerJsonDownload = (jsonString, filename) => {
  const blob = new Blob([jsonString], {type: "application/json;charset=utf-8"})
  const url = URL.createObjectURL(blob)
  const link = document.createElement("a")
  link.href = url
  link.download = filename || "nol-progress.json"
  link.style.display = "none"
  document.body.appendChild(link)
  link.click()
  document.body.removeChild(link)
  setTimeout(() => URL.revokeObjectURL(url), 1000)
}

export const Progress = {
  syncFromStorage() {
    const loaded = loadProgressFromStorage(currentHtmlLang())
    this.doc = loaded.doc

    this.pushEvent("progress:loaded", {
      doc: loaded.doc,
      status: loaded.status,
      from_version: loaded.from_version,
      backup_key: loaded.backup_key,
    })
  },

  mounted() {
    this.syncFromStorage()

    this.handleEvent("progress:save", (delta) => {
      const latestRaw = safeGetItem(PROGRESS_STORAGE_KEY)
      let base = this.doc
      if (latestRaw) {
        try {
          const parsed = JSON.parse(latestRaw)
          if (isPlainObject(parsed) && parsed.version === CURRENT_VERSION) {
            base = parsed
          }
        } catch (_err) {
          // Keep in-memory base
        }
      }

      this.doc = applyProgressDelta(base, delta)
      safeSetItem(PROGRESS_STORAGE_KEY, JSON.stringify(this.doc))
    })

    this.handleEvent("progress:replace", (payload) => {
      if (payload && isPlainObject(payload.doc)) {
        this.doc = normalizeV1(payload.doc, currentHtmlLang())
        safeSetItem(PROGRESS_STORAGE_KEY, JSON.stringify(this.doc))
      }
    })

    this.handleEvent("progress:export", (payload) => {
      if (payload && typeof payload.json === "string") {
        triggerJsonDownload(payload.json, payload.filename)
      }
    })
  },

  reconnected() {
    this.syncFromStorage()
  },
}

export const ProgressImport = {
  mounted() {
    this.onChange = (e) => {
      const file = e.target.files && e.target.files[0]
      if (!file) return

      const reader = new FileReader()
      reader.onload = () => {
        const text = typeof reader.result === "string" ? reader.result : ""
        this.pushEvent("import_progress", {
          json: text,
          filename: file.name || "progress.json",
        })
        this.el.value = ""
      }
      reader.onerror = () => {
        this.pushEvent("import_progress", {
          json: "{corrupt",
          filename: file.name || "progress.json",
        })
        this.el.value = ""
      }
      reader.readAsText(file)
    }

    this.el.addEventListener("change", this.onChange)
  },

  destroyed() {
    if (this.onChange) {
      this.el.removeEventListener("change", this.onChange)
    }
  },
}
