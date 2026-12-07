---
description: F6 - Release, Docker, README with screenshots, neutrality scan, publish to GitHub
---

# F6 · Publication

1. `mix phx.gen.release --docker`; build and run the image locally; document in README.
2. README: screenshots (EN and ES), feature list, run instructions (mix and Docker), contribution
   rules, license.
3. Neutrality scan of the whole history: search `git log -p --all` for every term in
   `scripts/forbidden_terms.txt` and `scripts/forbidden_terms.local.txt`. Any hit must be removed
   before the repository becomes public (rewrite history if needed, with the author's approval).
4. Create the GitHub repository `sebascava/network-optimization-lab` (public), push, add topics
   (`phoenix`, `liveview`, `operations-research`, `graph-algorithms`, `education`).
5. Hosting decision (container host vs local only) with the author.

Then run the `audit-phase F6` workflow with the phase auditor subagent.
