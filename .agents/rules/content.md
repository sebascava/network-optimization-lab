---
trigger: glob
globs: content/**
---

# Content rules

- Content follows `docs/CONTENT_SCHEMA.md` and `content/schema/*.schema.json`.
- Agents integrate and validate content; they do not invent theory or exercises. If something is
  missing or wrong, report it.
- Never change a stored answer to make a test pass without recomputing it and reporting the change.
- Every user-visible field has `en` and `es`; notation identical in both.
- LaTeX only for formulas (`$...$`, `$$...$$`), notation per CONTENT_SCHEMA section 7.
- No references to institutions, courses, people, lessons, sheets, slides or dates.
- After any change: `python scripts/validate_content.py`.
