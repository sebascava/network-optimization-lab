import {describe, it, beforeEach} from "node:test"
import assert from "node:assert/strict"
import {
  PROGRESS_STORAGE_KEY,
  applyProgressDelta,
  createFreshDoc,
  loadProgressFromStorage,
  persistLocaleToProgress,
} from "../hooks/progress.js"

function installMockStorage() {
  const store = new Map()
  globalThis.localStorage = {
    getItem: (k) => (store.has(k) ? store.get(k) : null),
    setItem: (k, v) => store.set(k, String(v)),
    removeItem: (k) => store.delete(k),
    clear: () => store.clear(),
    keys: () => Array.from(store.keys()),
  }
  return store
}

describe("Progress localStorage hook", () => {
  let store

  beforeEach(() => {
    store = installMockStorage()
  })

  it("initializes a fresh v1 document when storage is empty", () => {
    const res = loadProgressFromStorage("es")
    assert.equal(res.status, "ok")
    assert.equal(res.from_version, 1)
    assert.equal(res.backup_key, null)
    assert.equal(res.doc.version, 1)
    assert.equal(res.doc.lang, "es")
    assert.deepEqual(res.doc.exercises, {})
    assert.deepEqual(res.doc.exams, [])
    assert.ok(store.has(PROGRESS_STORAGE_KEY))
  })

  it("migrates legacy v0 progress under nol:progress:v0 and removes the legacy key", () => {
    store.set(
      "nol:progress:v0",
      JSON.stringify({
        version: 0,
        scores: {"shortest-paths/ex-courier-dijkstra": 1.0, "mst/ex-bad": 2.5},
        last_visited: "/topics/shortest-paths/essentials",
      })
    )

    const res = loadProgressFromStorage("en")
    assert.equal(res.status, "migrated")
    assert.equal(res.from_version, 0)
    assert.equal(res.doc.version, 1)
    assert.equal(res.doc.exercises["shortest-paths/ex-courier-dijkstra"].best, 1.0)
    assert.equal(res.doc.exercises["mst/ex-bad"].best, 1.0)
    assert.equal(res.doc.last_visited, "/topics/shortest-paths/essentials")
    assert.equal(store.has("nol:progress:v0"), false)
    assert.ok(store.has(PROGRESS_STORAGE_KEY))
  })

  it("backs up corrupted JSON and resets cleanly to a fresh v1 document", () => {
    store.set(PROGRESS_STORAGE_KEY, "{not-valid-json")

    const res = loadProgressFromStorage("es")
    assert.equal(res.status, "corrupt_reset")
    assert.ok(res.backup_key.startsWith("nol:progress:corrupt:"))
    assert.equal(store.get(res.backup_key), "{not-valid-json")
    assert.equal(res.doc.version, 1)
    assert.equal(res.doc.lang, "es")
  })

  it("backs up and resets when section types are invalid or version is unsupported", () => {
    store.set(PROGRESS_STORAGE_KEY, JSON.stringify({version: 1, exams: "corrupt"}))
    const badType = loadProgressFromStorage("en")
    assert.equal(badType.status, "corrupt_reset")
    assert.ok(badType.backup_key.startsWith("nol:progress:corrupt:"))

    store.set(PROGRESS_STORAGE_KEY, JSON.stringify({version: 99, exercises: {}}))
    const futureVer = loadProgressFromStorage("en")
    assert.equal(futureVer.status, "corrupt_reset")
  })

  it("merges section deltas without clobbering unrelated sections", () => {
    const base = createFreshDoc("en")
    const afterEx = applyProgressDelta(base, {
      exercises: {"tsp-advanced/ex-two-opt-pickup": {attempts: 1, best: 1.0}},
      last_visited: "/topics/tsp-advanced/practice/ex-two-opt-pickup",
    })
    const afterCode = applyProgressDelta(afterEx, {
      code_lab: {"integer-optimization-vrp/knapsack-branch-and-bound": {passed: true}},
      lang: "es",
    })

    assert.equal(afterCode.exercises["tsp-advanced/ex-two-opt-pickup"].best, 1.0)
    assert.equal(afterCode.code_lab["integer-optimization-vrp/knapsack-branch-and-bound"].passed, true)
    assert.equal(afterCode.last_visited, "/topics/tsp-advanced/practice/ex-two-opt-pickup")
    assert.equal(afterCode.lang, "es")
  })

  it("persists locale changes without overwriting corrupt payloads", () => {
    persistLocaleToProgress("es")
    const saved = JSON.parse(store.get(PROGRESS_STORAGE_KEY))
    assert.equal(saved.lang, "es")

    store.set(PROGRESS_STORAGE_KEY, "{broken")
    persistLocaleToProgress("en")
    assert.equal(store.get(PROGRESS_STORAGE_KEY), "{broken")
  })
})
