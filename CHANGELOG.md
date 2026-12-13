# Changelog

All notable changes to `statusline-hp.sh`. Format loosely follows [Keep a Changelog](https://keepachangelog.com).
Versions are tagged in the `VERSION` file and embedded in the script as `STATUSLINE_HP_VERSION`.

## [Unreleased]

## [0.15.1] — 2026-12-13

- README: with a 1M window and a 400K auto-compact window, auto-compact runs at about 40% of the context bar, not 37%

## [0.15.0] — 2026-12-04

- **Context bar shows the share of the full window again**: Claude Code 2.1.336 changed `context_window.used_percentage` to count against the auto-compact window, like `/context`, so the bar jumped (a live payload with a 1M window and a 400K auto-compact window reported 182,683 tokens as 46%). The bar and number now show the input tokens of the latest request (`current_usage`: `input_tokens` + `cache_creation_input_tokens` + `cache_read_input_tokens`) / `context_window_size` (18% in that payload). The colour still follows `used_percentage`, so it turns yellow at 70% and red at 90% of the way to auto-compact: in that setup, 300k tokens shows a yellow 30%. Without a token count or a window size the bar shows `used_percentage` as before
- README: name Pro, Max and Ultra in the plan sections. Ultra accounts have no 5-hour limit (checked on a live account), so only the 7-day and per-model bars show
- Tests: +13 cases (full-window number and bar in both themes, colour from `used_percentage` cyan / yellow / red in both themes, truncation, 200K window, no window size, no token count, no `used_percentage`) (317 → 330)

## [0.14.0] — 2026-11-24

- **Cold cache cost** (`prompt_cache.recache_tokens_if_cold`): `⚡cold` is followed in grey by the tokens the next request writes to the cache again (`⚡cold 116k`). Claude Code reports null right after a compaction, and then nothing is added
- **Cache miss cause** (`prompt_cache.last_miss_cause`): a short grey label after `✗N` names the likely cause of the latest miss: `sys`, `tools`, `model`, `rewrite`, `ttl` or `server` (`✗2 tools`). `unknown` and unrecognised causes add nothing. `expected_rebuilds` (compaction and tool-result clearing) is documented as separate from `misses` and is not shown
- **Cache TTL** (`prompt_cache.ttl`): the warm countdown names the TTL the last request wrote (`⚡92% 3m/5m`, `<1m/1h`)
- Field semantics come from the status line input docs that Claude Code 2.1.331 embeds. A live 2.1.331 payload also showed `rate_limits` with only `seven_day`; the 7d bar renders alone, as before
- **Fix: per-model weekly cap bar on macOS**: `hooks/fetch-usage.sh` read the OAuth token only from `~/.claude/.credentials.json`, which Claude Code does not create on macOS (it keeps the credentials in the login Keychain), so the hook always exited and the Fable bar never appeared there. When the file is absent the hook now reads the `Claude Code-credentials` Keychain item with `security`. The file still wins when present. The Keychain read runs in the detached fetch, after the throttle, so the foreground never waits on it, and the credentials reach `python3` on stdin, keeping the token out of `ps`
- **Fix: effort level on macOS**: `${EFFORT,,}` is bash 4 syntax. macOS's `/bin/bash` 3.2 failed on it, so the effort level never rendered there. The script now lowercases with `tr`
- README: Claude Code 2.1.323 removed the `subagentStatusLine` setting, so the subagent-row section now says it applies only to older versions
- Tests: the hook cases put a fake `security` on `PATH`, so the suite never reads the real Keychain. Fixed a `$FIT_LONG·` expansion that macOS bash 3.2 read as part of the variable name, which aborted the suite at c17 under `set -u`. +4 cases (Keychain-only fetch, Keychain token sent, Keychain token never cached, file preferred over Keychain) (290 → 294)
- Tests: the suite now passes on macOS's bash 3.2 and BSD `touch`. `case` patterns inside `$(...)` are written with a leading `(`, and cache files are backdated with `os.utime` instead of GNU `touch -d`. +23 cases (TTL in both themes and under a minute, unknown TTL ignored, cold cost in k / M, grey, null and string ignored, absent while warm, miss cause in both themes, grey, `ttl`, `unknown` skipped then hidden, null and malformed hidden, no label without a miss, `rate_limits` with only `seven_day`) (294 → 317)

## [0.13.0] — 2026-10-27

- **Worktree marker on subagent rows**: `🌳` before the name when the subagent works in its own directory, such as an isolated worktree. Detected by the task `cwd` differing from the session `cwd`, both in the payload (a live 2.1.311 worktree spawn reported `<repo>/.claude/worktrees/agent-<id>`). Trailing slashes are ignored; a missing `cwd` on either side shows nothing
- **Subagent rows fit the panel**: when a row is wider than the payload's `columns`, only the name text is shortened with `…`. The status glyph, `🌳`, type tag, model, effort, sparkline, token count and clock stay. Width counts CJK and emoji as two cells, the same rule as the main row. Without `columns` nothing is shortened
- **CI**: GitHub Actions runs the test suite and a `bash -n` check of every script on each pull request and push to `main`. No third-party actions: the checkout is plain `git`, permissions are read-only, and event values reach the shell only through `env`
- Tests: +15 cases (worktree marker in both themes, same cwd, trailing slash, either cwd absent; rows fit 60 columns in both themes and with CJK, ellipsis, tag / model / numbers kept, wide enough or no `columns` leaves the name whole) (275 → 290)

## [0.12.0] — 2026-10-27

- **Cache miss count** (`prompt_cache.misses`, Claude Code 2.1.251+): a yellow `✗N` after the cache segment counts this session's cache misses, requests that re-processed content the cache already held and wrote it to the cache again (`⚡92% 3m ✗2`, `⚡cold ✗3`). Zero, absent, or a non-integer value renders nothing, and nothing renders while the cache segment itself is hidden. `/cost` names the likely cause of each miss
- Checked, no change: `/statustheme` takes effect on the next redraw. Claude Code re-applies the settings `env` to the status line within about a second of a settings.json edit, so the script's env-first theme lookup sees the new value (observed on 2.1.311)
- Tests: +8 cases (warm and cold in both themes, yellow, zero / absent / boolean / string hidden) (267 → 275)

## [0.11.0] — 2026-10-27

- **Subagent type on subagent rows** (`agentType`, Claude Code 2.1.293+): the type a subagent runs as (the built-in `Explore`, a custom `code-reviewer`) renders in grey before the row name, e.g. `⚔ Explore·find refs·haiku`. The default `general-purpose`, which every untyped spawn gets (confirmed in a live 2.1.311 payload), is hidden so it does not sit on nearly every row
- The row-name fallback chain is now `name → label → description → agentType → "agent"`. It no longer falls back to `type`, which the docs define as always `local_agent`; when the name comes from `agentType` the grey tag is not repeated
- README: field compatibility notes re-checked against the current statusline docs and Claude Code 2.1.311 (no main status line fields added or removed since 2.1.289)
- Tests: +9 cases (tag in both themes and grey, `general-purpose` hidden with the name kept, absent `agentType`, `agentType` as name fallback without doubling, `general-purpose`-only falls back to `agent`, `type` never shown), and the old `type`-fallback case rewritten (258 → 267)

## [0.10.0] — 2026-10-04

- **Prompt cache expiry** (`prompt_cache`, Claude Code 2.1.251+): while the cache is warm the `⚡` hit ratio gains its time to expiry in grey (`⚡92% 3m`, `<1m` in the last minute); once it is cold the ratio is replaced by a grey `⚡cold`, since the next request writes the whole context to the cache again. A `warm` flag whose `expires_at` has already passed counts as cold. Without `prompt_cache`, or while `caching_observed` is false, the ratio renders exactly as before. Claude Code re-runs the statusline when the cache expires; `refreshInterval` keeps the countdown moving while idle
- **Thinking badge inverted**: `💭` no longer shows while thinking is on; a grey `💭off` shows when it is explicitly off. Claude Code reports `thinking.enabled: true` for every model that cannot turn thinking off (Fable 5.1, Opus 5.5; verified in the 2.1.289 payload builder), so the old badge was permanently lit on those models. An absent field still renders nothing
- README samples and badge descriptions updated
- Tests: +14 cases (warm countdown in both themes, under a minute, cold shown and grey and hiding the ratio, expired-warm is cold, unobserved and absent keep the ratio without a countdown; thinking on hidden in both themes, off shown in both themes and grey; first double-digit minor version: an installed 0.10+ script shows no update badge for 0.9.99) (244 → 258)

## [0.9.2] — 2026-10-04

- `/statusline-update` now also refreshes the companion files you already installed: the update-check hook, the usage hook, the `/statustheme` skill, and the command itself. It never installs a file you skipped. Each download must pass `bash -n` (hooks) or start with `---` frontmatter (skill, command) and is compared before replacing, so an unchanged file reports `unchanged`; a companion that fails to download or validate is reported and left alone without failing the update. Companions are refreshed even when the script is already current (an older command may have updated the script without them), and are left untouched when the downgrade guard aborts. Before this, hook fixes such as 0.9.1's backoff never reached installed users
- Upgrading from 0.9.1 or earlier: re-download `commands/statusline-update.md` once (README, "Stay up to date" step 1), because the old command cannot refresh itself
- `/statustheme` skill frontmatter: `user_invocable` → `user-invocable`, the key Claude Code actually reads. No behaviour change: the key defaults to true
- Tests: +11 cases (companions refreshed on upgrade and on same version, hooks stay executable, missing companions never installed, downgrade abort leaves them, invalid hook / failed download / missing frontmatter keep the old copy without failing the update, skill frontmatter key) (233 → 244)

## [0.9.1] — 2026-10-04

- `hooks/fetch-usage.sh` now throttles by attempt instead of by successful write: at most one request a minute, and none for 5 minutes after a failure. Before, a failed fetch (429, rejected login, network) left the cache stale, so every `Stop` in every open session re-hit the endpoint. The endpoint rate-limits logins (Claude Code 2.1.284 added its own backoff for it) and Claude Code's `/usage` reads the same endpoint, so hammering it could blank `/usage` too. The next allowed attempt is kept as an epoch in `~/.claude/cache/usage-limits.next`; a missing or unreadable stamp counts as expired
- GitLab merge requests (`pr.kind: "mr"`, documented since Claude Code 2.1.234) render as `!N` instead of `#N`, matching GitLab numbering and Claude Code's own `MR !N` footer badge; GitHub PRs and code-review sessions are unchanged
- README: field compatibility notes re-checked against the current statusline docs and Claude Code 2.1.289 — `fast_mode` and `pr.kind` are now documented, only the `pr.kind: "cr"` value is not
- Tests: +11 cases (MR badge in both themes, approved glyph, no `#`; hook: failure not retried on the next Stop, failure backoff of minutes, success arms the one-minute throttle, future stamp skips the network, expired or garbage stamp refetches) (222 → 233)

## [0.9.0] — 2026-09-07

- **Model-scoped weekly limits** (the Fable weekly cap, and any future per-model cap): a new companion hook `hooks/fetch-usage.sh` (wire it to `Stop` + `SessionStart`) background-fetches the same OAuth usage endpoint `/usage` reads and caches only `label` / `percent` / `resets_at` per `weekly_scoped` row in `~/.claude/cache/usage-limits.json` — the token never touches disk outside `.credentials.json`. The statusline renders one extra health bar per row after `7d`, same colours and cooldown icon, labelled with the API `display_name` (`❤ Fable [███░░] 79% ↻4d1h`). Rows whose `resets_at` has passed are hidden; a missing or malformed cache renders nothing. The statusline payload itself only carries the 5h / 7d windows, hence the hook
- Hook never blocks: detached subshell, 5 s curl cap, skips when the cache is under a minute old, no-ops without `~/.claude/.credentials.json` (API-key users), keeps the previous cache on fetch failure
- Tests: +20 cases (render in both themes, expired/absent/malformed cache, cooldown, ordering after 7d, two rows; hook run against a fake `curl` + fake credentials: row extraction with ISO→epoch, token never written, no-creds skip, fresh-cache skips network, failure keeps old cache) (204 → 222)

## [0.8.0] — 2026-08-06

- Subagent rows now show the per-task model as a short name (`·haiku`, `·sonnet`, `·opus`, `·fable`); unknown model ids fall back to the value lower-cased and truncated to 12 characters, and the segment is omitted when the field is absent or `inherit`
- Subagent rows now show the per-task reasoning effort as a themed symbol (RPG `★⇈↑~↓`, Bloom `⚫🟣🔴🟡🔵`) matching the main row colours; a numeric token budget renders compact in grey, and an absent field (subagent inherits the session level) renders nothing. Requires Claude Code 2.1.214 or later
- Subagent token counts are now coloured by context usage (`tokenCount / contextWindowSize`) using the same thresholds as the main row context bar: cyan below 70%, yellow from 70%, red from 90%. Rows without `contextWindowSize` stay uncoloured
- Tests: +34 subagent model/effort/token-colour cases (170 → 204)

## [0.7.0] — 2026-07-06

- **Subagent status line**: point the `subagentStatusLine` setting at the same script — it auto-detects the `tasks[]` payload (structural check, not just the substring probe) and emits one `{"id","content"}` JSON line per task. Rows show a themed status glyph (RPG `⚔`/`💀`/`☠`/`⏳`, Bloom `🌱`/`🌸`/`🥀`/`💤`), the agent name (fallback chain `name → label → description → type`), a token-burn sparkline from `tokenSamples` deltas (`▁▂▃▄▅▆▇█` in RPG, 4 flower stages in Bloom), the compact token total, and elapsed time (`♔1m24s` / `⏱1m24s`). Per-task render errors skip that line so Claude Code falls back to its default row. Contract verified against the v2.1.201 payload builder (5s cadence, 5s timeout, ANSI + OSC 8 supported, partial output allowed)
- `/statusline-update` now refuses to downgrade: it compares the remote `VERSION` against the installed `STATUSLINE_HP_VERSION` (`sort -V`) and aborts when remote ≤ installed (the 2026-07-06 incident: a local repo ahead of GitHub caused the old unconditional download to downgrade 0.6.0 → 0.5.0); downloads are also validated (`bash -n` + embedded version must match the fetched `VERSION`) before touching the installed copy
- `pr.kind: "cr"` (remote code-review session) swaps the PR badge icon to `🔍` in both themes
- `workspace.repo.owner` + `.name` upgrade the directory badge to `📁 owner/name` (repo identity beats checkout-dir basename)
- README: documented the subagent status line setting and a new field-compatibility section for undocumented-but-emitted fields (`fast_mode`, `pr.kind`)
- Tests: +4 update-guard cases (mocked `curl` + isolated `HOME` running the real snippet from the command doc), +19 subagent-mode cases, +7 kind/repo badge cases (140 → 170)

## [0.6.2] — 2026-07-06

- Fixed phantom effort badge on effort-less models (e.g. `⇈xhigh` shown on Sonnet 4.5): Claude Code emits `effort.level` only for effort-capable models (reverse-engineered v2.1.201 — hardcoded denylist covers `claude-3-*`, `opus-4-0/4-1`, `sonnet-4-0`, `sonnet-4-5`, `haiku-4-5`), so field absence means "not running effort". The settings.json `effortLevel` fallback displayed the *new-session default* as if it were live session state, and only ever became visible exactly when it was wrong — removed; effort is now purely payload-driven
- Removed the `*Haiku*` model-name mask that was papering over the same bug for Haiku — no model allow-lists; if Claude Code ever emits `effort.level` for a future Haiku, it renders
- Tests: 11 render cases converted from the settings-fallback helper to payload-driven `effort.level` (matches the real data flow), +5 new `c6-*` cases covering absence-means-hidden (Sonnet 4.5/Opus/bloom), Haiku-with-payload renders, Haiku-without stays hidden (136 → 140)

## [0.6.1] — 2026-07-06

- `⚠200k` no longer stays permanently red in 1M-context sessions: `exceeds_200k_tokens` is a fixed 200k flag regardless of window size (verified against the Claude Code v2.1.201 payload builder), so in a 1M window it now renders as a yellow `💰200k+` pricing-tier hint (>200k input = 2x token rate) instead of a capacity alarm; the red `⚠200k` is unchanged for 200k windows (and when `context_window_size` is absent)
- Compat audit vs Claude Code v2.1.201: all 34 consumed JSON paths still emitted, `COLUMNS`-first width detection matches the 2.1.153+ contract, and `pr.*` (`pr.number`/`pr.url`/`pr.review_state`) is now officially documented — the 0.5.0 badge's field assumption is confirmed end-to-end; `fast_mode` is emitted unconditionally but remains undocumented
- +6 tests: red alarm in 200k/absent-size windows, yellow hint in 1M (both themes), no red alarm in 1M, no hint below the threshold (130 → 136)

## [0.6.0] — 2026-06-19

- `⏩fast` (rpg, bold bright-green) / `🐝 fast` (bloom, flat) badge in row1 when Opus fast mode (`/fast`) is on, parsed from the top-level `fast_mode` boolean
- Placed immediately after the effort indicator and before `output_style`, forming a "how the model runs" group (effort + output speed); shown only when `fast_mode` is truthy (no model guard needed — Claude Code only reports it truthy for Opus)
- Neutral styling by design: fast mode is a deliberate user choice, so the badge does not imply a cost warning
- Width: `⏩` (U+23E9) and `🐝` (U+1F41D) both measure 2 cells via `east_asian_width=W`, so the responsive wrap calculation is correct with no change to `dw()`
- +12 tests covering render (both themes), hidden-when-off, non-bool safe-degrade, position (after effort / before output_style), colour (rpg bold+green, bloom flat), and width/wrap differential (113 → 130)
- +6 Fable 5 regression tests (rpg + bloom) asserting the script stays model-agnostic: `model.display_name` pass-through, `[1M]` badge driven by `context_window_size` (not a model allow-list), and effort shown because `Fable 5` doesn't match the `*Haiku*` effort-hide guard

## [0.5.0] — 2026-06-03

- `🔀#1234✓` (rpg) / `🌷#1234✓` (bloom) PR badge in row1 when an open PR exists for the current branch (`pr.number` / `pr.review_state`)
- Review state shown as glyph + colour: `✓` approved (green), `…` pending (yellow), `✗` changes_requested (red), `✎` draft (grey); neutral cyan with no glyph when `review_state` is absent or unknown
- Badge is a clickable OSC 8 hyperlink to `pr.url` (degrades to plain text on terminals without OSC 8 support); the string-terminator escaping is colour-safe so the badge colour survives next to the link
- Width measurement now strips OSC 8 sequences so the hidden URL does not skew the responsive single-line / 2-row wrap decision
- README: documented the PR badge plus `hideVimModeIndicator` and `refreshInterval` settings tips
- +34 new tests covering the four review states, absent/unknown state (all glyphs guarded), position ordering, no-url fallback, OSC 8 colour-safety, OSC 8 width equivalence, theme colour rendering, and version consistency (73 → 107)

## [0.4.0] — 2026-05-20

- `📁 dir+N` count badge when `/add-dir` mounted extra directories (`workspace.added_dirs`)
- `🌳name⎇branch` dim suffix in `--worktree` sessions when `worktree.branch` is populated
- Both indicators are theme-agnostic; bloom and rpg render the same text decoration
- +8 new tests covering D1/D2 positive and negative cases (65 → 73)

## [0.3.0] — 2026-04-30

**Statusline self-update notification** (`71697ad`)

- New `hooks/check-update.sh` SessionStart hook background-fetches `VERSION` from GitHub (2s timeout, 6h cache)
- `📦 sl→X.Y.Z` cyan badge appears when installed `STATUSLINE_HP_VERSION` is older than the cached latest
- New `/statusline-update` slash command performs the in-place upgrade with a `.bak` backup

**Spec-driven evolution** (`481d3df`) — implements `docs/superpowers/specs/2026-04-24-statusline-evolution.md` and `responsive-multiline.md`:

- `output_style.name` → `📖<style>` (rpg) / `🌻<style>` (bloom), hidden when `default`
- `cost.total_duration_ms` → wall clock time appended after API time (`🔮 2m14s/45m00s`)
- `session_name` → `#<name>` after model
- `worktree.name` / `workspace.git_worktree` → `🌳<name>` indicator
- `workspace.current_dir` → `📁 <basename>` (or `~` for home)
- Rate limit 100% → cooldown icon (`⏳` rpg / `💤` bloom) replaces the `↻` reset arrow
- `xhigh` / `max` effort levels get stronger visual treatment (rpg: bold magenta / reverse video; bloom: reverse video on `⚫`)
- Responsive 2-row layout: measures display width (handles East Asian Width + emoji), wraps at narrow terminals, single-line at ≥200 cols fast path
- Removes `⏱` / `🕰` icons (East Asian Width ambiguity caused visual overlap)
- Lightweight test harness (`tests/statusline.test.sh`) with 65 tests across both themes

## Pre-0.3.0

No `VERSION` file existed before 0.3.0. Highlights from earlier commits:

- `348ece8` Document `/model` auto-sync and `⚠effort` drift warning
- `68b18b5` Transcript fallback so mid-session `/model` effort changes reflect in statusline
- `0b78bd5` Add `xhigh` and `max` effort levels for Opus 4.7
- `3a56825` Cache hit ratio (⚡), API duration (🔮 / 🌿), version update alert, vim mode, agent name indicators
- `fa091e4` Rate limit reset countdown
- `4310d2d` Initial statusline script with rpg + bloom themes

For exact history see `git log`.
