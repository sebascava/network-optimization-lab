# Specification

What the app must do. This document deliberately says nothing about visual design: layout,
colours, typography and components are decided by the frontend designer (Antigravity).

## 1. Purpose and users

A practice tool for a written exam on network optimization and transportation models.
The exam consists of 10 to 12 short problems similar to weekly exercise sheets; the main
difficulties are **time pressure** and **recalling formulations and solution procedures**.

Design consequences:

1. Practice comes first; theory is always one click away from an exercise.
2. Problems are solved the way they are solved on paper: formulations written by hand and then
   self-checked, algorithm traces entered step by step and checked automatically.
3. Every exercise shows an expected time, and a timed exam mode exists.
4. Every exercise ends with a "why" question (reasoning, not restating steps).
5. Notation must be seen and reproduced exactly; formulas are always typeset (KaTeX).

Users: the author first; later other students. No login, no accounts.

## 2. Languages

- Toggle English / Spanish, available on every screen; the choice persists (localStorage)
  and is reflected in the URL (`?lang=es`) so links keep the language.
- UI strings: Gettext. Content: `en`/`es` fields in `content/`.
- If a Spanish field is missing, show English and mark it with a small "EN" badge (never fail).

## 3. Information architecture

```
Home
├── Topics (list, in course order, with status: ready / coming soon)
│   └── Topic
│       ├── Essentials       (the half-page "what you need to solve exercises")
│       ├── Theory           (Markdown + LaTeX, sections)
│       ├── Notation         (symbol table + drills)
│       ├── Algorithms       (step lists, with pitfalls)
│       ├── Worked examples  (step-by-step, revealable one step at a time)
│       ├── Practice         (static exercises + generated problems)
│       ├── Flashcards
│       └── Code Lab         (optional, link to the topic's Code Lab exercises)
├── Practice hub      (all topics, filter by topic / level / type, "weak spots first")
├── Exam simulation
├── Flashcards hub
├── Code Lab hub
├── Progress
└── About (license, how to contribute, language)
```

Only topics with `status: ready` are clickable; `coming_soon` topics are listed with their title.

## 4. Screens and behaviour

### 4.1 Home
- Continue where you left off (last exercise or topic).
- Quick actions: practise weak spots, start an exam simulation, flashcards due today.
- Topic overview with per-topic progress.

### 4.2 Topic: Essentials, Theory, Algorithms
- Essentials: the bullet list from `topic.yml` (`essentials`), shown first.
- Theory: rendered from `theory.<lang>.md`; headings become an in-page table of contents.
- Algorithms: numbered steps from `topic.yml` (`algorithms`), with a "pitfalls" list.
- Each section has a "Practise this" button that opens Practice filtered to this topic.

### 4.3 Notation
- Table: symbol (typeset), how to read it, meaning, example "words to math".
- Drills (generated from the notation list of the topic and of all earlier topics):
  1. **Symbol to meaning** (multiple choice).
  2. **Meaning to symbol** (choose the correctly typeset formula among near-misses that differ in
     an index, a quantifier, a set or an inequality sign; near-misses are written in the
     content as `distractors`).
  3. **Complete the formulation**: a model with one blank (objective, a constraint, or a domain
     line); the user picks the missing piece.
- Drill results feed the progress of the notation item.

### 4.4 Worked examples
- One step at a time ("next step" reveal), each step with its explanation and, where relevant, the
  current state (table of labels, current graph highlighted, current matrix).
- "Show all" option.

### 4.5 Practice: one exercise
Common to all exercises:
- Header: topic, level (1 basic, 2 exam level, 3 challenge), expected minutes, type.
- A visible stopwatch (can be hidden); the time spent is stored.
- Statement with data (tables, graphs drawn from the instance).
- Parts (a), (b), (c)… each with its own answer area and check.
- "Why?" question at the end with a free-text box, then the model answer and a self-assessment
  (correct / partly / wrong).
- Hints: up to three graded hints per part if present in the content (understand, structure,
  nudge). Using a hint is recorded.
- After checking: show the model solution in two layers: "Answer and key idea" first, then
  "Full working" (expandable).

Answer kinds (see `docs/CONTENT_SCHEMA.md`):

| Kind | Input | Check |
|---|---|---|
| `number` | numeric field | exact or with tolerance |
| `choice` / `multi_choice` | options | exact |
| `sequence` | ordered list of tokens (e.g. a path `1 3 4`) | exact, optionally also reversed |
| `set` | unordered tokens (e.g. edges `(1,2) (2,4)`) | set equality; edge tokens normalised for undirected graphs |
| `table` | grid with fixed columns, one row per iteration | row by row; first wrong row and cell highlighted |
| `matrix` | grid with fixed rows/columns (e.g. transport plan, 0-1 matrix) | cell by cell |
| `self_check` | free text or "done on paper" | model answer + rubric checklist; user marks each rubric item |

Formulation exercises always use `self_check` with a rubric (sets, parameters, variables with
domain, objective, each constraint with its meaning, domain line).

Generated problems (`generators` in `topic.yml`): a "new instance" button creates a fresh random
instance with the same structure; the solver computes the expected answer and the full trace.
The URL contains generator id, parameters and seed.

### 4.6 Practice hub
- Filters: topic, level, type (formulation, trace, compute, concept), status (new, failed, solved).
- "Weak spots first" ordering: items with the lowest score or not seen for the longest time.

### 4.7 Exam simulation
- Configuration: number of problems (default 10), topics (default all ready topics), total time
  (default 60 minutes, or the sum of the expected minutes).
- Problems are drawn from static exercises (level 2) and generated problems, mixed across topics.
- One global countdown plus a per-problem time budget indicator.
- No hints and no solutions during the simulation; review at the end with per-problem time,
  result, and link to the solutions.
- Results are stored in progress (exam history).

### 4.8 Flashcards
- Cards from `flashcards` and from `notation` of each topic.
- Simple spaced repetition (Leitner boxes 1 to 5) stored in localStorage.
- Front and back may contain LaTeX.

### 4.9 Code Lab
See `docs/CODE_LAB.md`. Separate from the exam: not part of exam simulation and tracked in its
own progress section. Every exercise starts with a worked example and its explanation.

### 4.10 Progress
- Per topic: exercises solved, average score, time versus expected time, notation mastery.
- Exam history.
- Code Lab: exercises passed.
- Export progress as JSON file, import from JSON, reset (with confirmation).

## 5. Non-functional requirements

- **No database, no accounts.** Progress only in localStorage (see ARCHITECTURE section 6).
- **Responsive**: usable on a laptop and a tablet; phone usable for flashcards and theory.
- **Accessibility**: keyboard navigation, focus states, sufficient contrast, KaTeX output readable
  by screen readers (KaTeX MathML output enabled), graphs with a text alternative (edge list).
- **Performance**: first page load without the Code Lab under 2 s locally; Pyodide is loaded only
  when a Code Lab page is opened.
- **Internet**: the app works locally; the Code Lab may download Pyodide from a CDN the first time.
- **Neutral content**: see AGENTS.md hard rule 5.

## 6. Out of scope

- User accounts, server-side progress, multiplayer, comments.
- Automatic grading of free-text formulations (self-check with rubric instead).
- Running user code on the server.
