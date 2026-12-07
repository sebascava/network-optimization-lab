---
description: F3 - Browser-only progress (localStorage), progress page, spaced repetition, weak spots
---

# F3 · Progress and review

Read first: `docs/ARCHITECTURE.md` 6, `docs/SPEC.md` 4.1, 4.6, 4.8, 4.10.

1. `Progress` JS hook: load `nol:progress:v1` on connect and push it to the LiveView; receive
   `progress:save` deltas and persist; versioned migrations; corrupted JSON → backup copy under
   `nol:progress:corrupt:<timestamp>` and fresh document, with a visible message.
2. Wire events: exercise checked (score, seconds, hints, why self-assessment), generated problem
   result, drill answers, flashcard reviews, exam results, Code Lab results (F5), last visited.
3. Leitner boxes (1 to 5; intervals 1, 2, 4, 8, 16 days) for flashcards and notation items.
4. Progress page: per-topic summary, time versus expected, notation mastery, exam history,
   export (download JSON), import (validate, then replace), reset (confirmation).
5. Home: "continue where you left off", "weak spots", "cards due today".
6. Practice hub: "weak spots first" ordering.

Acceptance: `docs/ROADMAP.md` F3. Then run the `audit-phase F3` workflow with the phase auditor subagent.
