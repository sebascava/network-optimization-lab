import {describe, it, beforeEach} from "node:test"
import assert from "node:assert/strict"
import {
  ACTIVE_EXAM_STORAGE_KEY,
  formatClock,
  readActiveExamState,
  sanitizeProblemSeconds,
} from "../hooks/exam_session.js"

function installMockStorage() {
  const store = new Map()
  globalThis.localStorage = {
    getItem: (k) => (store.has(k) ? store.get(k) : null),
    setItem: (k, v) => store.set(k, String(v)),
    removeItem: (k) => store.delete(k),
    clear: () => store.clear(),
  }
  return store
}

describe("ExamSession localStorage and clock helpers", () => {
  let store

  beforeEach(() => {
    store = installMockStorage()
  })

  it("formats MM:SS and HH:MM:SS cleanly and clamps negative values", () => {
    assert.equal(formatClock(0), "00:00")
    assert.equal(formatClock(-15), "00:00")
    assert.equal(formatClock(65), "01:05")
    assert.equal(formatClock(3599), "59:59")
    assert.equal(formatClock(3600), "01:00:00")
    assert.equal(formatClock(3661.9), "01:01:01")
  })

  it("sanitizes per-problem elapsed seconds maps", () => {
    assert.deepEqual(sanitizeProblemSeconds(null), {})
    assert.deepEqual(sanitizeProblemSeconds([1, 2]), {})
    assert.deepEqual(
      sanitizeProblemSeconds({"0": 42.8, "1": -5, "2": "NaN", "3": "17", "4": Infinity}),
      {"0": 42, "3": 17}
    )
  })

  it("reads valid active exam state and removes invalid or corrupt entries", () => {
    assert.equal(readActiveExamState(), null)

    const valid = {
      exam_id: "exam-s123",
      remaining_seconds: 1840,
      current_index: 2,
      answers: {"0": {a: "42"}},
    }
    store.set(ACTIVE_EXAM_STORAGE_KEY, JSON.stringify(valid))
    assert.deepEqual(readActiveExamState(), valid)

    store.set(ACTIVE_EXAM_STORAGE_KEY, "{broken-json")
    assert.equal(readActiveExamState(), null)
    assert.equal(store.has(ACTIVE_EXAM_STORAGE_KEY), false)

    store.set(
      ACTIVE_EXAM_STORAGE_KEY,
      JSON.stringify({exam_id: "exam-bad", remaining_seconds: -10})
    )
    assert.equal(readActiveExamState(), null)
    assert.equal(store.has(ACTIVE_EXAM_STORAGE_KEY), false)
  })
})
