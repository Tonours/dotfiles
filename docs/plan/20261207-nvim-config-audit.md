# Implemented: Neovim config audit fixes (Tree-sitter, TS 7 server, loader, formatting, installer)

## Metadata
- Archived: 2026-12-07
- Source plan: `PLAN.md` — fix the Neovim config defects and over-engineering found by the 2026-12-07 audit
- Source plan SHA-256: `5ae0f3ffa106932b04031bfc190f0c3af78c9027230d15c11008221980458b03`
- Status: IMPLEMENTED
- Tier: high-risk; review: full
- Commit / branch: fix/nvim-config-audit (base `924901ad63ca`; reviewed head `c8b4e19`, rewritten to `aa535f2` with the same tree after shortening three commit subjects)
- Workflow initiative: none

## Outcome
- nvim-treesitter loads at startup with its full spec. The highlighter starts only once every parser of the filetype's list, injections included, is available on `runtimepath` (bundled parsers count) and not mid-install. Highlighters left by a previous filetype are stopped, and waiting buffers restart after each install task.
- TypeScript uses the native TS 7 server (`tsc --lsp --stdio`), with `tsrs` opt-in when on `PATH`. `ts_ls` is gone, and the doctor reports the selected binary or why there is none.
- The `vim.pack` loader:
  - merges plugin registrations;
  - sends every plugin through `vim.pack.add` (pins reach the lockfile);
  - runs `make` builds on `PackChanged`, plus a load-time repair;
  - marks a plugin loaded only after a successful setup;
  - keeps keys and command stubs retryable;
  - sources `after/plugin` for late loads.
- conform loads at startup, so the first save of a session formats. Prettier is selected per buffer from the nearest config file or `package.json` marker.
- `scripts/install-editor`:
  - reports failures honestly (no success line and exit 1 when the main package or npm step fails);
  - drops `pacman -Sy`;
  - pins `typescript@7` and installs `tree-sitter-cli` on macOS and Arch.
- Removed:
  - ADE remnants;
  - 24 options equal to the defaults;
  - duplicated buffer, theme and gitsigns setup;
  - custom Telescope find commands;
  - project caches. One of them blocked project switches after `:set nomodified`.

## Context
- `plugins/markdown.lua` registered nvim-treesitter as a bare dependency first, and the old loader kept the first registration, so the full Tree-sitter spec never applied.
- nvim-treesitter main: `get_installed()` lists only its own install dir. It fires `User TSUpdate` only at operation start (`install.lua:495`). An install task can expose `parser/<lang>.so` before its queries.
- `vim.pack` owns `pack/core/opt` and the lockfile. Calling `add` for every plugin at each start is its documented usage.
- conform splits compound filetypes. With `lsp_format = "fallback"`, an empty formatter list falls back to LSP silently.

## Decisions
### One PR, one commit per behavior
- Context: the slices share files, and the user asked for all fixes together.
- Choice: one branch, with one Conventional Commit per behavior and the ADE removal as its own commit.
- Rejected options: one PR per slice.
- Rationale: overlapping files would force serial rebases.
- Consequences: the PR states the deviation from one-behavior-per-PR.

### conform at startup instead of a same-event replay in the loader
- Context: an event-triggered conform missed an immediate first `:write`.
- Choice: conform uses `lazy = false`.
- Rejected options: a generic same-event replay in `pack.lua`.
- Rationale: it is the smallest change that formats the first write.
- Consequences: about 0.4 ms extra at startup.

### Tree-sitter gate on the full parser list
- Context: starting the TS highlighter disables vim syntax, so injected regions lose color when their parser is missing.
- Choice: keep vim syntax until every listed parser is available. The native markdown ftplugin highlighter is kept.
- Rejected options: start the primary parser first and install injections in the background.
- Rationale: base users saw injected regions colored by vim syntax.
- Consequences: a failed injection-parser install keeps the buffer on vim syntax (residual risk).

### TypeScript selection by a filesystem version check
- Choice: `tsrs` if it is on `PATH`, else `exepath('tsc')` unless its manifest says major < 7. Shims are accepted.
- Rationale: no process is spawned at startup.

### Handlebars stays on vim syntax
- Choice: `plugins/ember.lua` owns hbs buffers, and `treesitter.lua` drops its hbs entries. This was already the effective behavior on base.

## Accepted Drift
- Original plan/spec: AC-10 said the spec headers point to `tests/run`.
  - Implemented reality: the stale ember `Run:` headers are deleted, and `nvim/README.md` documents `nvim/tests/run`.
  - Why accepted: the repo write guard refuses new Lua comments.
- Original plan/spec: `:ProjectInfo` output was unchanged.
  - Implemented reality: the `Marker:` line and the "unsaved changes since session" wording are gone with `config/project_runtime.lua`.
  - Why accepted: that tracker only fed the ADE statusline marker, and the removal is part of the ADE commit.
- Original plan/spec: AC-1 parser lists.
  - Implemented reality: `json` is added to html, php and astro for the `html_tags` importmap injection. Bundled parsers count as available. Parsers being installed count as missing. A stale highlighter is stopped on any filetype.
  - Why accepted: review findings T1, T2 and Logic, all folded into AC-1.
- Original plan/spec: prettier config names.
  - Implemented reality: an explicit list matching Prettier 3.10.2 (including `.prettierrc.{ts,cts,mts}`), regular files only.
  - Why accepted: findings from the T1 Spec hunter and the T2 adversary.

## Validation Evidence
- `nvim/tests/run` passes all 5 specs, 0 failed:
  - ember 28;
  - ember cursor 29;
  - lsp 15;
  - pack 21;
  - projects 2.
  - It also passes from `/`, from a path with spaces and from a path with commas.
  - The loader reproducer failed 9/13 on base.
- `scripts/test-install-editor` reports all checks passed (base: 18 failed).
- C2/C7 smoke (`bin/smoke`, fresh data dir) passes 15 scenarios. Its markdown case only checks that render-markdown loads.
  - With parsers: telescope, VeryLazy + gitsigns, commands, cmp sources on first `InsertEnter`, hbs ×2, gts, gjs, html css/js captures + `json`.
  - Filetype switches: ts→hbs, ts→js while installing, ts→vim + native help highlighter.
  - Install timing: a second TS buffer opened mid-install (fails without the pending guard), and `:bunload` during install.
  - Pickers: hidden/normal find and grep exclusions.
  - No `tree-sitter` CLI: `lua` and `markdown` highlighters active, as on base.
- C3: hover and diagnostics through both `tsc` (TS 7) and `tsrs` on a real project.
- C5: startup with `z.txt` stays within +10 ms of base (+1.8 and +8.8 ms, interleaved, n=40). `--startuptime` self-time is about +3–4 ms. The `b.lua` run was inconclusive under machine load.
- C6:
  - cold install: lockfile differs only by the treesitter `version`, and all 21 HEADs match;
  - warm offline restart: lockfile byte-identical;
  - a controlled update honors the pin;
  - the fzf repair rebuilds the native library;
  - a read-only or invalid lockfile is notified while theme and picker still work.
- C8: the first write is formatted on an existing file and on `:enew` + `:write`, in a prettier monorepo. Without prettier: no warning. On base, the first write was not formatted.
- C9: removed symbols have no callers, and the 24 removed options equal the defaults.
- C10: in a TUI with neo-tree, `<leader>bD` and `<leader>bd` delete buffers. Both base and branch show the pre-existing `E216 FileExplorer` at startup.
- mutation: unavailable ("No write sandbox: linux has no sandbox-exec"), residual risk.
- simplify: clean.
- quality: pass (`code-quality`, one mechanical fix: shared `read_json`).
- Review:
  - plan adversary: T1–T10 (codex `gpt-6.2-sol`);
  - code T1 and T2: Pi glm-5.4 hunters, where Logic hit `HUNTER_TIMEOUT` twice, then fallback Claude `reviewer` hunters (template inline) and the codex `gpt-6.2-sol` adversary;
  - D1: adversary;
  - D2: Logic hunter + adversary, Logic GO, adversary BLOCK with 1 medium rejected (pre-existing on base, AC-1 wording narrowed) and 1 low kept as residual.
  - Sessions and dispositions are recorded in the PR.

## Follow-up State
- Remaining risks:
  - TS 7 diagnostics can differ from a project still on TS 6;
  - a failed injection-parser install keeps vim syntax;
  - a manual `:TSInstall` does not wake waiting buffers (`:edit` does);
  - `.prettierrc` YAML in `package.yaml` is not detected;
  - a highlighter can start while a manual `:TSInstall!` reinstalls a present parser (pre-existing on base);
  - `nvim/tests/run` mis-resolves a checkout path with repeated comma-separated fragments (`Work,Archive,Archive,…`);
  - Bash 3.2 was not run natively;
  - the mutation probe was unavailable on Linux.
- Parking lot: `E216 FileExplorer` at startup (pre-existing); `sh` filetype has no Tree-sitter entry (pre-existing).
- Superseded docs/specs: none.
- Next links: the PR for branch fix/nvim-config-audit.
