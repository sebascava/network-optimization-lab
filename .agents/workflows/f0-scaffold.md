---
description: F0 - Scaffold the Phoenix project (no database), content loader, i18n and KaTeX
---

# F0 · Scaffold

Read first: `AGENTS.md`, `docs/ARCHITECTURE.md` (sections 2 to 7), `docs/ROADMAP.md` (F0).

0. Move the files listed in `setup/README.md` into `.claude/commands/` and `.github/workflows/`,
   then delete `setup/`.
1. Check the toolchain: `elixir --version`, `mix phx.new --version` (Phoenix 1.8 expected).
   Record the versions in `.tool-versions`.
2. Generate into a temporary folder so existing files are not overwritten:
   ```
   mix phx.new _phx_tmp --app network_optimization_lab --module NetLab --no-ecto --no-mailer --install
   ```
3. Move everything from `_phx_tmp/` into the repository root **except** `README.md`.
   - Move `_phx_tmp/AGENTS.md` to `.agents/rules/phoenix-guidelines.md` (keep its content).
   - Append the content of Phoenix's `.gitignore` to the existing `.gitignore` (keep the
     project-specific lines at the top, especially `scripts/forbidden_terms.local.txt`).
   - Delete `_phx_tmp/`.
4. Add dependencies: `{:yaml_elixir, "~> 2.11"}` and a Markdown library that can leave
   `$...$` untouched (evaluate `mdex` or `earmark`; protect math before conversion if needed).
   JS: `npm install katex --prefix assets` and import its CSS.
5. Gettext: locales `en` and `es`; plug + `on_mount` hook that sets the locale from `?lang=`, then the
   stored choice, then `Accept-Language`, fallback `en`.
6. `NetLab.Content.Loader`: load `content/topics/index.yml` and every `ready` topic folder at compile
   time (`@external_resource`), build structs, raise a clear error naming file and field when
   invalid. Add `content/` to the live reload patterns.
7. `Math` JS hook: KaTeX `renderMathInElement` on `mounted` and `updated`, delimiters `$$…$$`
   (display) and `$…$` (inline), `output: "htmlAndMathml"`, `throwOnError: false`.
8. Placeholder home page: list of topics from `index.yml` with status and language switch; one
   formula rendered.
9. Tests: loader loads the pilot topic; locale switching.
10. Add `.github/workflows/elixir.yml`: setup-beam, `mix deps.get`, `mix format --check-formatted`,
    `mix compile --warnings-as-errors`, `mix test`.
11. Run the checks listed in `AGENTS.md` and commit: `chore: scaffold phoenix app without database`.

Then run the `audit-phase F0` workflow with the phase auditor subagent.
