---
description: F4 - Timed exam simulation with mixed problems and review
---

# F4 · Exam simulation

Read first: `docs/SPEC.md` 4.7.

1. Configuration screen: number of problems (default 10), topics (default all ready), total time
   (default 60 min, or the sum of expected minutes).
2. Problem selection: level-2 static exercises and generated problems, mixed across topics,
   no repeats; seeded so an exam can be re-opened by URL.
3. Running exam: global countdown, per-problem budget indicator, navigation between problems,
   no hints, no solutions; answers checked silently.
4. Time-up or "finish": review screen with per-problem result, time spent, links to solutions.
5. Save the result in progress (exam history).
6. LiveView tests: complete exam, time-up path, reload during an exam (state restored from
   localStorage).

Acceptance: `docs/ROADMAP.md` F4. Then run the `audit-phase F4` workflow with the phase auditor subagent.
