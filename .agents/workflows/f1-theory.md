---
description: F1 - Topic pages (essentials, theory, algorithms, notation, worked examples, flashcards) and design system
---

# F1 · Theory and notation

Read first: `docs/SPEC.md` (3, 4.1 to 4.4, 4.8, 5), `docs/CONTENT_SCHEMA.md`, the pilot topic
`content/topics/04-shortest-paths/`.

1. **Design system** (frontend designer subagent): define the visual language for the whole app
   (typography that pairs well with KaTeX, colour tokens for light and dark, spacing, components:
   cards, tabs, tables, answer inputs, badges for level/time/status). Document it in
   `docs/DESIGN.md`. The designer has full freedom; the only constraints are SPEC section 5
   (accessibility, responsive) and that formulas stay readable.
2. Function components: `formula`, `md` (pre-rendered Markdown HTML), `graph_svg`
   (vertices, edges, weights, arrows for arcs, highlight sets, text alternative listing the edges),
   `data_table`/`matrix` (∞ for `"inf"`), `level_badge`, `minutes_badge`, `lang_switch`.
3. `TopicLive` with tabs: Essentials, Theory (with in-page table of contents), Algorithms,
   Notation, Worked examples, Flashcards. Route: `/topics/:slug/:tab`.
4. Worked examples: step-by-step reveal, highlights on the graph per step, "show all".
5. Notation drills (SPEC 4.3): symbol to meaning, meaning to symbol (using `distractors`),
   complete the formulation. Options shuffled with a seed.
6. Basic flashcard flip (scheduling comes in F3).
7. Missing Spanish field: show English with an "EN" badge.
8. LiveView tests for each tab in both languages.

Acceptance: `docs/ROADMAP.md` F1. Then run the `audit-phase F1` workflow with the phase auditor subagent.
