# Weekly content update

New topics are added while the app is being built. Content is produced from the author's study
material outside this repository and arrives as files that follow `docs/CONTENT_SCHEMA.md`.

## Flow

1. **Produce** (outside the repo): for the new topic, create in `content/topics/<NN>-<slug>/`:
   - `topic.yml` with essentials, notation, algorithms, at least one worked example, three static
     exercises (levels 1, 2, 3, each with a why-question), generator entries for the
     algorithmic problem types of the topic, flashcards and typical mistakes;
   - `theory.en.md` and `theory.es.md`;
   - Code Lab exercises in `content/code/<NN>-<slug>/` (one per level where it makes sense), each
     with a worked example and explanation;
   - update `content/topics/index.yml` (`status: ready`).
   - Update `docs/PROBLEM_CATALOG.md` (status and any new problem type).
2. **Validate**:
   ```bash
   python scripts/validate_content.py
   python scripts/run_code_lab_tests.py
   ```
3. **Integrate** (Antigravity, workflow `.agents/workflows/add-topic.md`): if the topic needs a new
   solver or generator, implement it with tests; check that every `verify` entry passes.
4. **Audit** (Antigravity content auditor subagent, workflow `audit-content <slug>`), then fix and re-run.
5. **Commit**: `content: add <slug>` (content) and `feat: <solver/generator>` (code), separately.

## Quality bar for each new topic

- Exercises are original: new scenarios, new data. Style and difficulty are modelled on typical
  exam problems, but nothing is copied.
- Every exercise is self-contained, has one intended solution (tie rules stated), states the
  answer format, and has a time estimate.
- Every numeric answer has been recomputed by code.
- Both languages present and equivalent; notation identical.
- No references to the source course (AGENTS.md hard rule 5).
