#!/bin/bash
# Lightweight test harness for statusline-hp.sh
# Usage: ./tests/statusline.test.sh

set -u
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STATUSLINE="$SCRIPT_DIR/statusline-hp.sh"

# Hermetic HOME: the script reads ~/.claude/cache/* (changelog, latest-version,
# usage-limits) and ~/.claude/settings.json, so the developer's real files must
# not leak into assertions. Helpers that need specific files create their own.
TEST_HOME=$(mktemp -d "${TMPDIR:-/tmp}/statusline-home.XXXXXX") || exit 1
export HOME="$TEST_HOME"
trap 'rm -rf "$TEST_HOME"' EXIT

PASS=0
FAIL=0
FAILED_NAMES=()

# assert_contains <name> <theme> <json> <pattern>
# Runs statusline with given theme + JSON, checks output contains pattern.
assert_contains() {
  local name=$1 theme=$2 json=$3 pattern=$4
  local output
  output=$(printf '%s\n' "$json" | STATUSLINE_THEME="$theme" "$STATUSLINE" 2>&1)
  if printf '%s\n' "$output" | grep -qF "$pattern"; then
    PASS=$((PASS + 1))
    echo "PASS: $name"
  else
    FAIL=$((FAIL + 1))
    FAILED_NAMES+=("$name")
    echo "FAIL: $name"
    echo "  Theme:   $theme"
    echo "  Pattern: $pattern"
    echo "  Output:  $output"
  fi
}

# assert_not_contains <name> <theme> <json> <pattern>
assert_not_contains() {
  local name=$1 theme=$2 json=$3 pattern=$4
  local output
  output=$(printf '%s\n' "$json" | STATUSLINE_THEME="$theme" "$STATUSLINE" 2>&1)
  if printf '%s\n' "$output" | grep -qF "$pattern"; then
    FAIL=$((FAIL + 1))
    FAILED_NAMES+=("$name")
    echo "FAIL: $name (unexpected match)"
    echo "  Theme:   $theme"
    echo "  Pattern: $pattern"
    echo "  Output:  $output"
  else
    PASS=$((PASS + 1))
    echo "PASS: $name"
  fi
}

# Helper: run statusline with custom effort via temp HOME
run_with_effort() {
  local effort=$1 theme=$2 json=$3
  local tmp output status
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/statusline.XXXXXX") || return 1
  mkdir -p "$tmp/.claude"
  printf '{"effortLevel":"%s"}\n' "$effort" > "$tmp/.claude/settings.json"
  output=$(printf '%s\n' "$json" | HOME="$tmp" STATUSLINE_THEME="$theme" "$STATUSLINE" 2>&1)
  status=$?
  rm -rf "$tmp"
  printf '%s' "$output"
  return $status
}

assert_contains_effort() {
  local name=$1 effort=$2 theme=$3 json=$4 pattern=$5
  local output
  output=$(run_with_effort "$effort" "$theme" "$json")
  if echo "$output" | grep -qF "$pattern"; then
    PASS=$((PASS + 1))
    echo "PASS: $name"
  else
    FAIL=$((FAIL + 1))
    FAILED_NAMES+=("$name")
    echo "FAIL: $name"
    echo "  Output:  $output"
  fi
}

assert_not_contains_effort() {
  local name=$1 effort=$2 theme=$3 json=$4 pattern=$5
  local output
  output=$(run_with_effort "$effort" "$theme" "$json")
  if echo "$output" | grep -qF "$pattern"; then
    FAIL=$((FAIL + 1))
    FAILED_NAMES+=("$name")
    echo "FAIL: $name (unexpected match)"
    echo "  Output:  $output"
  else
    PASS=$((PASS + 1))
    echo "PASS: $name"
  fi
}

# Helper: run statusline with a specific COLUMNS value
run_with_cols() {
  local cols=$1 theme=$2 json=$3
  printf '%s\n' "$json" | COLUMNS="$cols" STATUSLINE_THEME="$theme" "$STATUSLINE" 2>&1
}

# assert_multiline <name> <cols> <theme> <json>
assert_multiline() {
  local name=$1 cols=$2 theme=$3 json=$4
  local output
  output=$(run_with_cols "$cols" "$theme" "$json")
  local line_count
  line_count=$(printf '%s' "$output" | awk 'END{print NR}')
  if [ "$line_count" -gt 1 ]; then
    PASS=$((PASS + 1))
    echo "PASS: $name"
  else
    FAIL=$((FAIL + 1))
    FAILED_NAMES+=("$name")
    echo "FAIL: $name (expected multi-line, got $line_count line(s))"
    echo "  Output: $output"
  fi
}

# assert_single_line <name> <cols> <theme> <json>
assert_single_line() {
  local name=$1 cols=$2 theme=$3 json=$4
  local output
  output=$(run_with_cols "$cols" "$theme" "$json")
  local line_count
  line_count=$(printf '%s' "$output" | awk 'END{print NR}')
  if [ "$line_count" -eq 1 ]; then
    PASS=$((PASS + 1))
    echo "PASS: $name"
  else
    FAIL=$((FAIL + 1))
    FAILED_NAMES+=("$name")
    echo "FAIL: $name (expected single line, got $line_count line(s))"
    echo "  Output: $output"
  fi
}

# --- Tests go below ---

# Baseline: minimal JSON works (regression)
assert_contains "baseline-rpg" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "Opus"

assert_contains "baseline-bloom" "bloom" \
  '{"model":{"display_name":"Opus"}}' \
  "Opus"

# A1 output_style
assert_contains "a1-explanatory-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"output_style":{"name":"explanatory"}}' \
  "📖explanatory"

assert_contains "a1-explanatory-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"output_style":{"name":"explanatory"}}' \
  "🌻explanatory"

assert_not_contains "a1-default-hidden-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"output_style":{"name":"default"}}' \
  "📖"

assert_not_contains "a1-default-hidden-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"output_style":{"name":"default"}}' \
  "🌻"

# A3 session_name
assert_contains "a3-session-name" "rpg" \
  '{"model":{"display_name":"Opus"},"session_name":"my-feature"}' \
  "#my-feature"

assert_not_contains "a3-no-session-name" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "#"

# A4 worktree
assert_contains "a4-git-worktree" "rpg" \
  '{"model":{"display_name":"Opus"},"workspace":{"git_worktree":"feature-xyz"}}' \
  "🌳feature-xyz"

assert_contains "a4-worktree-name" "rpg" \
  '{"model":{"display_name":"Opus"},"worktree":{"name":"wt-x"}}' \
  "🌳wt-x"

assert_contains "a4-priority" "rpg" \
  '{"model":{"display_name":"Opus"},"worktree":{"name":"wt-x"},"workspace":{"git_worktree":"wt-a"}}' \
  "🌳wt-x"

assert_not_contains "a4-priority-loser-absent" "rpg" \
  '{"model":{"display_name":"Opus"},"worktree":{"name":"wt-x"},"workspace":{"git_worktree":"wt-a"}}' \
  "wt-a"

assert_not_contains "a4-no-worktree" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "🌳"

# A2 wall time
# API=2m14s=134000ms, Wall=45m=2700000ms
assert_contains "a2-wall-time-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"cost":{"total_api_duration_ms":134000,"total_duration_ms":2700000}}' \
  "2m14s/45m"

assert_contains "a2-wall-time-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"cost":{"total_api_duration_ms":134000,"total_duration_ms":2700000}}' \
  "2m14s/45m"

assert_not_contains "a2-no-wall" "rpg" \
  '{"model":{"display_name":"Opus"},"cost":{"total_api_duration_ms":134000}}' \
  "/45m"

assert_contains "a2-api-still-shown" "rpg" \
  '{"model":{"display_name":"Opus"},"cost":{"total_api_duration_ms":134000}}' \
  "🔮 2m14s"

# B1 cooldown icon at 100%
assert_contains "b1-7d-cooldown-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"rate_limits":{"seven_day":{"used_percentage":100.0,"resets_at":9999999999}}}' \
  "⏳"

assert_contains "b1-7d-cooldown-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"rate_limits":{"seven_day":{"used_percentage":100.0,"resets_at":9999999999}}}' \
  "💤"

assert_contains "b1-5h-cooldown-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"rate_limits":{"five_hour":{"used_percentage":100.0,"resets_at":9999999999}}}' \
  "⏳"

assert_not_contains "b1-99-percent-no-cooldown" "rpg" \
  '{"model":{"display_name":"Opus"},"rate_limits":{"seven_day":{"used_percentage":99.99,"resets_at":9999999999}}}' \
  "⏳"

assert_contains "b1-7d-normal-rotate" "rpg" \
  '{"model":{"display_name":"Opus"},"rate_limits":{"seven_day":{"used_percentage":50.0,"resets_at":9999999999}}}' \
  "↻"

# B2 effort gradient — effort comes from the payload's effort.level (the only
# source since 0.6.2; the settings.json fallback displayed the baseline default
# for models that don't run effort at all)
assert_contains "b2-rpg-max-reverse" "rpg" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"max"}}' \
  $'\033[7m'

assert_contains "b2-rpg-xhigh-bold" "rpg" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"xhigh"}}' \
  $'\033[1m'

assert_not_contains "b2-rpg-xhigh-no-reverse" "rpg" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"xhigh"}}' \
  $'\033[7m'

assert_not_contains "b2-rpg-high-no-reverse" "rpg" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"high"}}' \
  $'\033[7m'

assert_contains "b2-bloom-max-reverse" "bloom" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"max"}}' \
  $'\033[7m'

assert_not_contains "b2-bloom-xhigh-no-reverse" "bloom" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"xhigh"}}' \
  $'\033[7m'

# Integration: all features together
FULL_JSON='{"model":{"display_name":"Opus"},"session_name":"my-feature","output_style":{"name":"explanatory"},"workspace":{"git_worktree":"wt-abc"},"cost":{"total_cost_usd":2.8,"total_api_duration_ms":134000,"total_duration_ms":2700000,"total_lines_added":87,"total_lines_removed":12},"rate_limits":{"five_hour":{"used_percentage":65.0,"resets_at":9999999999},"seven_day":{"used_percentage":100.0,"resets_at":9999999999}}}'

assert_contains "integration-session" "rpg" "$FULL_JSON" "#my-feature"
assert_contains "integration-worktree" "rpg" "$FULL_JSON" "🌳wt-abc"
assert_contains "integration-style" "rpg" "$FULL_JSON" "📖explanatory"
assert_contains "integration-wall" "rpg" "$FULL_JSON" "/45m"
assert_contains "integration-cooldown-7d" "rpg" "$FULL_JSON" "⏳"
assert_contains "integration-rotate-5h" "rpg" "$FULL_JSON" "↻"
assert_contains "integration-bloom-style" "bloom" "$FULL_JSON" "🌻explanatory"
assert_contains "integration-bloom-cooldown" "bloom" "$FULL_JSON" "💤"

# A2 wall-time icons removed
assert_not_contains "a2-no-stopwatch-icon" "rpg" \
  '{"model":{"display_name":"Opus"},"cost":{"total_api_duration_ms":134000,"total_duration_ms":2700000}}' \
  "⏱"

assert_not_contains "a2-no-pendulum-icon" "bloom" \
  '{"model":{"display_name":"Opus"},"cost":{"total_api_duration_ms":134000,"total_duration_ms":2700000}}' \
  "🕰"

# Responsive multi-line behavior
FULL_JSON_MR='{"model":{"display_name":"Opus"},"session_name":"demo","output_style":{"name":"explanatory"},"workspace":{"git_worktree":"wt-abc"},"cost":{"total_cost_usd":2.8,"total_api_duration_ms":134000,"total_duration_ms":2700000,"total_lines_added":87,"total_lines_removed":12},"context_window":{"used_percentage":42},"rate_limits":{"five_hour":{"used_percentage":65.0,"resets_at":9999999999},"seven_day":{"used_percentage":100.0,"resets_at":9999999999}},"version":"2.1.105"}'

assert_multiline "mr-narrow-wraps-rpg" "80" "rpg" "$FULL_JSON_MR"
assert_multiline "mr-narrow-wraps-bloom" "80" "bloom" "$FULL_JSON_MR"
assert_single_line "mr-wide-single-line-rpg" "250" "rpg" "$FULL_JSON_MR"
assert_single_line "mr-wide-single-line-bloom" "250" "bloom" "$FULL_JSON_MR"
assert_single_line "mr-minimal-narrow" "80" "rpg" \
  '{"model":{"display_name":"Opus"}}'

# Workspace dir display
assert_contains "workspace-dir-basename" "rpg" \
  '{"model":{"display_name":"Opus"},"workspace":{"current_dir":"/home/user/my-project"}}' \
  "📁 my-project"

assert_contains "workspace-dir-cwd-fallback" "rpg" \
  '{"model":{"display_name":"Opus"},"cwd":"/var/tmp/foo"}' \
  "📁 foo"

assert_not_contains "workspace-dir-no-field" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "📁"

# Effort label spelled out (RPG)
assert_contains "effort-word-max-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"max"}}' \
  "★max"

assert_contains "effort-word-high-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"high"}}' \
  "↑high"

# Effort label spelled out (Bloom)
assert_contains "effort-word-max-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"max"}}' \
  "⚫ max"

assert_contains "effort-word-high-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"high"}}' \
  "🔴 high"

# C1 effort.level (spec field) — payload wins even with a settings effortLevel present
assert_contains_effort "c1-runtime-overrides-settings-rpg" "low" "rpg" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"max"}}' \
  "★max"

assert_not_contains_effort "c1-runtime-overrides-settings-not-low" "low" "rpg" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"max"}}' \
  "↓low"

# C1 case-insensitive (spec returns lower-case but be defensive)
assert_contains "c1-effort-uppercase" "rpg" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"HIGH"}}' \
  "↑high"

# C6 effort.level absence means the model is not running effort (Claude Code
# only emits the field for effort-capable models). settings.json effortLevel is
# the *default for new sessions*, not live session state — it must never be
# displayed. Regression: Sonnet 4.5 (on Claude Code's effort denylist) used to
# show the settings baseline ⇈xhigh via the fallback.
assert_not_contains_effort "c6-no-effort-no-badge-sonnet45" "xhigh" "rpg" \
  '{"model":{"display_name":"Sonnet 4.5"}}' \
  "xhigh"

assert_not_contains_effort "c6-no-effort-no-badge-opus" "high" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "↑high"

assert_not_contains_effort "c6-no-effort-no-badge-bloom" "max" "bloom" \
  '{"model":{"display_name":"Sonnet 4.5"}}' \
  "⚫ max"

# C6 pure data-driven: no model-name mask. If Claude Code ever emits
# effort.level for a Haiku-family model, trust the payload and render it.
assert_contains "c6-haiku-with-effort-renders" "rpg" \
  '{"model":{"display_name":"Haiku 4.5"},"effort":{"level":"high"}}' \
  "↑high"

assert_not_contains_effort "c6-haiku-without-effort-hidden" "xhigh" "rpg" \
  '{"model":{"display_name":"Haiku 4.5"}}' \
  "xhigh"

# C7 pr.kind — "cr" (remote code-review session, undocumented field verified
# emitted by 2.1.201) swaps the PR icon to 🔍 in both themes
assert_contains "c7-pr-kind-cr-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":42,"kind":"cr"}}' \
  "🔍#42"

assert_contains "c7-pr-kind-cr-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"pr":{"number":42,"kind":"cr"}}' \
  "🔍#42"

assert_contains "c7-pr-kind-absent-keeps-theme-icon" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":42}}' \
  "🔀#42"

assert_contains "c7-pr-kind-other-keeps-theme-icon" "bloom" \
  '{"model":{"display_name":"Opus"},"pr":{"number":42,"kind":"pr"}}' \
  "🌷#42"

# C11 pr.kind "mr" (documented, Claude Code 2.1.234+): a GitLab merge request.
# GitLab numbers MRs as !N, and Claude Code's own footer badge reads "MR !N",
# so the badge swaps the # prefix for ! and keeps the theme icon.
assert_contains "c11-pr-kind-mr-bang-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":42,"kind":"mr"}}' \
  "🔀!42"

assert_contains "c11-pr-kind-mr-bang-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"pr":{"number":42,"kind":"mr"}}' \
  "🌷!42"

assert_not_contains "c11-pr-kind-mr-no-hash" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":42,"kind":"mr"}}' \
  "#42"

assert_contains "c11-pr-kind-mr-approved-glyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":42,"kind":"mr","review_state":"approved"}}' \
  "🔀!42✓"

# C7 workspace.repo — owner+name upgrade the dir badge to owner/name
assert_contains "c7-repo-badge" "rpg" \
  '{"model":{"display_name":"Opus"},"workspace":{"current_dir":"/home/user/checkout","repo":{"host":"github.com","owner":"jerry","name":"my-project"}}}' \
  "📁 jerry/my-project"

assert_not_contains "c7-repo-badge-replaces-basename" "rpg" \
  '{"model":{"display_name":"Opus"},"workspace":{"current_dir":"/home/user/checkout","repo":{"owner":"jerry","name":"my-project"}}}' \
  "checkout"

assert_contains "c7-repo-partial-falls-back" "rpg" \
  '{"model":{"display_name":"Opus"},"workspace":{"current_dir":"/home/user/checkout","repo":{"owner":"jerry"}}}' \
  "📁 checkout"

# C2 thinking.enabled — only an explicit "off" is shown. Claude Code reports
# enabled=true whenever the model cannot turn thinking off (Fable 5.1, Opus 5.5;
# verified in the 2.1.289 payload builder), so "on" carries no information.
assert_not_contains "c2-thinking-on-hidden-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"thinking":{"enabled":true}}' \
  "💭"

assert_not_contains "c2-thinking-on-hidden-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"thinking":{"enabled":true}}' \
  "💭"

assert_contains "c2-thinking-off-shown-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"thinking":{"enabled":false}}' \
  "💭off"

assert_contains "c2-thinking-off-shown-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"thinking":{"enabled":false}}' \
  "💭off"

assert_contains "c2-thinking-off-is-gray" "rpg" \
  '{"model":{"display_name":"Opus"},"thinking":{"enabled":false}}' \
  $'\e[90m💭off'

assert_not_contains "c2-thinking-absent" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "💭"

# C13 prompt_cache (Claude Code 2.1.251+): a warm cache appends its time to
# expiry after the hit ratio; a cold one replaces the ratio with a grey
# ⚡cold. Without prompt_cache, or before any cache tokens were seen, the
# ratio renders as before.
# assert_plain <contains|not_contains|not_regex> <name> <theme> <json> <pattern>
# Matches against the output with ANSI colour codes stripped.
assert_plain() {
  local mode=$1 name=$2 theme=$3 json=$4 pattern=$5 output ok=1
  output=$(printf '%s\n' "$json" | STATUSLINE_THEME="$theme" "$STATUSLINE" 2>&1 | sed $'s/\e\\[[0-9;]*m//g')
  case "$mode" in
    contains)     printf '%s\n' "$output" | grep -qF -- "$pattern" && ok=0 ;;
    not_contains) printf '%s\n' "$output" | grep -qF -- "$pattern" || ok=0 ;;
    not_regex)    printf '%s\n' "$output" | grep -qE -- "$pattern" || ok=0 ;;
  esac
  if [ "$ok" = 0 ]; then PASS=$((PASS + 1)); echo "PASS: $name"
  else FAIL=$((FAIL + 1)); FAILED_NAMES+=("$name"); echo "FAIL: $name"; echo "  $mode: $pattern"; echo "  Output: $output"; fi
}
PC_NOW=$(date +%s)
pc_json() {  # <prompt_cache object or "">
  local pc=""
  [ -n "$1" ] && pc=",\"prompt_cache\":$1"
  printf '{"model":{"display_name":"Opus"},"context_window":{"current_usage":{"input_tokens":8,"cache_creation_input_tokens":0,"cache_read_input_tokens":92}}%s}' "$pc"
}
PC_WARM=$(pc_json "{\"warm\":true,\"caching_observed\":true,\"ttl\":\"5m\",\"expires_at\":$((PC_NOW + 200))}")
PC_WARM_SOON=$(pc_json "{\"warm\":true,\"caching_observed\":true,\"ttl\":\"5m\",\"expires_at\":$((PC_NOW + 30))}")
PC_COLD=$(pc_json '{"warm":false,"caching_observed":true,"ttl":"5m","expires_at":null}')
PC_EXPIRED=$(pc_json "{\"warm\":true,\"caching_observed\":true,\"ttl\":\"5m\",\"expires_at\":$((PC_NOW - 5))}")
PC_UNOBSERVED=$(pc_json '{"warm":false,"caching_observed":false,"expires_at":null}')
PC_ABSENT=$(pc_json "")

assert_plain contains     "c13-cache-warm-countdown-rpg"    "rpg"   "$PC_WARM"       "⚡92% 3m"
assert_plain contains     "c13-cache-warm-countdown-bloom"  "bloom" "$PC_WARM"       "⚡92% 3m"
assert_plain contains     "c13-cache-warm-under-a-minute"   "rpg"   "$PC_WARM_SOON"  "⚡92% <1m"
assert_plain contains     "c13-cache-cold-shown"            "rpg"   "$PC_COLD"       "⚡cold"
assert_plain not_contains "c13-cache-cold-hides-ratio"      "rpg"   "$PC_COLD"       "⚡92%"
assert_contains           "c13-cache-cold-is-gray"          "rpg"   "$PC_COLD"       $'\e[90m⚡cold'
assert_plain contains     "c13-cache-expired-is-cold"       "rpg"   "$PC_EXPIRED"    "⚡cold"
assert_plain contains     "c13-cache-unobserved-keeps-ratio" "rpg"  "$PC_UNOBSERVED" "⚡92%"
assert_plain not_contains "c13-cache-unobserved-not-cold"   "rpg"   "$PC_UNOBSERVED" "cold"
assert_plain contains     "c13-cache-absent-keeps-ratio"    "rpg"   "$PC_ABSENT"     "⚡92%"
assert_plain not_regex    "c13-cache-absent-no-countdown"   "rpg"   "$PC_ABSENT"     '⚡92% [0-9<]'

# C15 prompt_cache.misses: requests that re-processed content the cache already
# held. A positive count renders as a yellow ✗N after the cache segment, warm
# or cold; zero, absent, or a non-integer value renders nothing.
PC_WARM_MISS=$(pc_json "{\"warm\":true,\"caching_observed\":true,\"ttl\":\"5m\",\"expires_at\":$((PC_NOW + 200)),\"misses\":2}")
PC_COLD_MISS=$(pc_json '{"warm":false,"caching_observed":true,"expires_at":null,"misses":3}')
PC_ZERO_MISS=$(pc_json "{\"warm\":true,\"caching_observed\":true,\"ttl\":\"5m\",\"expires_at\":$((PC_NOW + 200)),\"misses\":0}")
PC_BOOL_MISS=$(pc_json "{\"warm\":true,\"caching_observed\":true,\"ttl\":\"5m\",\"expires_at\":$((PC_NOW + 200)),\"misses\":true}")
PC_STR_MISS=$(pc_json "{\"warm\":true,\"caching_observed\":true,\"ttl\":\"5m\",\"expires_at\":$((PC_NOW + 200)),\"misses\":\"2\"}")

assert_plain contains     "c15-misses-warm-rpg"          "rpg"   "$PC_WARM_MISS" "⚡92% 3m/5m ✗2"
assert_plain contains     "c15-misses-warm-bloom"        "bloom" "$PC_WARM_MISS" "⚡92% 3m/5m ✗2"
assert_plain contains     "c15-misses-cold"              "rpg"   "$PC_COLD_MISS" "⚡cold ✗3"
assert_contains           "c15-misses-yellow"            "rpg"   "$PC_WARM_MISS" $'\e[93m✗2'
assert_plain not_contains "c15-misses-zero-hidden"       "rpg"   "$PC_ZERO_MISS" "✗"
assert_plain not_contains "c15-misses-absent-hidden"     "rpg"   "$PC_WARM"      "✗"
assert_plain not_contains "c15-misses-bool-ignored"      "rpg"   "$PC_BOOL_MISS" "✗"
assert_plain not_contains "c15-misses-string-ignored"    "rpg"   "$PC_STR_MISS"  "✗"

# C19 prompt_cache ttl / recache_tokens_if_cold / last_miss_cause (2.1.331 docs).
# Warm countdown gains the TTL written ("3m/5m"); a cold cache shows the tokens
# the next request re-caches ("⚡cold 116k"); a miss count gains the short label
# of the latest diagnosed cause ("✗2 tools"). Unknown, null, or malformed
# values add nothing.
pc_obj() {  # <extra fields, comma-led or ""> ; cold base with 2 misses
  printf '{"warm":false,"caching_observed":true,"ttl":"1h","expires_at":null,"misses":2%s}' "$1"
}
PC_TTL_1H=$(pc_json "{\"warm\":true,\"caching_observed\":true,\"ttl\":\"1h\",\"expires_at\":$((PC_NOW + 200))}")
PC_TTL_BAD=$(pc_json "{\"warm\":true,\"caching_observed\":true,\"ttl\":\"9d\",\"expires_at\":$((PC_NOW + 200))}")
PC_TTL_SOON=$(pc_json "{\"warm\":true,\"caching_observed\":true,\"ttl\":\"1h\",\"expires_at\":$((PC_NOW + 30))}")
PC_COLD_COST=$(pc_json "$(pc_obj ',"recache_tokens_if_cold":116463')")
PC_COLD_COST_M=$(pc_json "$(pc_obj ',"recache_tokens_if_cold":1250000')")
PC_COLD_COST_NULL=$(pc_json "$(pc_obj ',"recache_tokens_if_cold":null')")
PC_COLD_COST_STR=$(pc_json "$(pc_obj ',"recache_tokens_if_cold":"116463"')")
PC_WARM_COST=$(pc_json "{\"warm\":true,\"caching_observed\":true,\"ttl\":\"5m\",\"expires_at\":$((PC_NOW + 200)),\"recache_tokens_if_cold\":116463}")
PC_CAUSE_TOOLS=$(pc_json "$(pc_obj ',"last_miss_cause":{"causes":["tools_changed"],"tools_added":1}')")
PC_CAUSE_TTL=$(pc_json "$(pc_obj ',"last_miss_cause":{"causes":["ttl_expired_5m"]}')")
PC_CAUSE_UNKNOWN_FIRST=$(pc_json "$(pc_obj ',"last_miss_cause":{"causes":["unknown","model_changed"]}')")
PC_CAUSE_UNKNOWN=$(pc_json "$(pc_obj ',"last_miss_cause":{"causes":["unknown"]}')")
PC_CAUSE_NULL=$(pc_json "$(pc_obj ',"last_miss_cause":null')")
PC_CAUSE_BAD=$(pc_json "$(pc_obj ',"last_miss_cause":{"causes":"tools_changed"}')")
PC_CAUSE_NO_MISS=$(pc_json '{"warm":false,"caching_observed":true,"expires_at":null,"misses":0,"last_miss_cause":{"causes":["tools_changed"]}}')

assert_plain contains     "c19-ttl-1h-rpg"               "rpg"   "$PC_TTL_1H"    "⚡92% 3m/1h"
assert_plain contains     "c19-ttl-1h-bloom"             "bloom" "$PC_TTL_1H"    "⚡92% 3m/1h"
assert_plain contains     "c19-ttl-5m"                   "rpg"   "$PC_WARM"      "⚡92% 3m/5m"
assert_plain contains     "c19-ttl-under-a-minute"       "rpg"   "$PC_TTL_SOON"  "⚡92% <1m/1h"
assert_plain not_contains "c19-ttl-unknown-ignored"      "rpg"   "$PC_TTL_BAD"   "/9d"
assert_plain contains     "c19-cold-cost-rpg"            "rpg"   "$PC_COLD_COST" "⚡cold 116k ✗2"
assert_plain contains     "c19-cold-cost-bloom"          "bloom" "$PC_COLD_COST" "⚡cold 116k ✗2"
assert_contains           "c19-cold-cost-is-gray"        "rpg"   "$PC_COLD_COST" $'\e[90m 116k'
assert_plain contains     "c19-cold-cost-millions"       "rpg"   "$PC_COLD_COST_M" "⚡cold 1.2M"
assert_plain contains     "c19-cold-cost-null-hidden"    "rpg"   "$PC_COLD_COST_NULL" "⚡cold ✗2"
assert_plain contains     "c19-cold-cost-string-ignored" "rpg"   "$PC_COLD_COST_STR"  "⚡cold ✗2"
assert_plain not_contains "c19-warm-no-cold-cost"        "rpg"   "$PC_WARM_COST" "116k"
assert_plain contains     "c19-cause-tools-rpg"          "rpg"   "$PC_CAUSE_TOOLS" "✗2 tools"
assert_plain contains     "c19-cause-tools-bloom"        "bloom" "$PC_CAUSE_TOOLS" "✗2 tools"
assert_contains           "c19-cause-is-gray"            "rpg"   "$PC_CAUSE_TOOLS" $'\e[90m tools'
assert_plain contains     "c19-cause-ttl"                "rpg"   "$PC_CAUSE_TTL"   "✗2 ttl"
assert_plain contains     "c19-cause-skips-unknown"      "rpg"   "$PC_CAUSE_UNKNOWN_FIRST" "✗2 model"
assert_plain not_regex    "c19-cause-unknown-hidden"     "rpg"   "$PC_CAUSE_UNKNOWN" '✗2 [a-z]'
assert_plain not_regex    "c19-cause-null-hidden"        "rpg"   "$PC_CAUSE_NULL"    '✗2 [a-z]'
assert_plain not_regex    "c19-cause-malformed-hidden"   "rpg"   "$PC_CAUSE_BAD"     '✗2 [a-z]'
assert_plain not_contains "c19-cause-needs-a-miss"       "rpg"   "$PC_CAUSE_NO_MISS" "tools"

# C19 rate_limits without five_hour (seen live on 2.1.331): the 7d bar renders
# alone, no empty 5h bar.
RL_7D_ONLY='{"model":{"display_name":"Opus"},"rate_limits":{"seven_day":{"used_percentage":33,"resets_at":'$((PC_NOW + 90000))'}}}'
assert_plain contains     "c19-seven-day-only-renders"   "rpg"   "$RL_7D_ONLY" "7d ["
assert_plain not_contains "c19-seven-day-only-no-5h"     "rpg"   "$RL_7D_ONLY" "5h"

# C20 context bar (Claude Code 2.1.336+ counts used_percentage against the
# auto-compact window): bar and number show the share of the full window,
# current_usage tokens / context_window_size; the colour keeps following
# used_percentage so it still warns before auto-compact.
ctx_json() {  # <tokens or ""> <window size or ""> <used_percentage or "">
  local cw="" sep=""
  [ -n "$1" ] && { cw+="\"current_usage\":{\"input_tokens\":2,\"cache_creation_input_tokens\":0,\"cache_read_input_tokens\":$(($1 - 2))}"; sep=","; }
  [ -n "$2" ] && { cw+="${sep}\"context_window_size\":$2"; sep=","; }
  [ -n "$3" ] && cw+="${sep}\"used_percentage\":$3"
  printf '{"model":{"display_name":"Opus"},"context_window":{%s}}' "$cw"
}
CTX_140K=$(ctx_json 140000 1000000 35)
CTX_300K=$(ctx_json 300000 1000000 75)
CTX_360K=$(ctx_json 360000 1000000 90)
assert_plain contains     "c20-ctx-full-window-pct"      "rpg"   "$CTX_140K" "14%"
assert_plain not_contains "c20-ctx-not-autocompact-pct"  "rpg"   "$CTX_140K" "35%"
assert_plain contains     "c20-ctx-full-window-bar"      "rpg"   "$CTX_140K" "▮▯▯▯▯▯▯▯▯▯ 14%"
assert_plain contains     "c20-ctx-full-window-bloom"    "bloom" "$CTX_140K" "14%"
assert_contains "c20-ctx-cyan-far-from-compact"    "rpg"   "$CTX_140K" $'\033[36m14%'
assert_contains "c20-ctx-yellow-near-compact"      "rpg"   "$CTX_300K" $'\033[33m30%'
assert_contains "c20-ctx-red-at-compact"           "rpg"   "$CTX_360K" $'\033[31m36%'
assert_contains "c20-ctx-yellow-near-compact-bloom" "bloom" "$CTX_300K" $'\033[33m30%'
assert_plain contains "c20-ctx-truncates"          "rpg" "$(ctx_json 149999 1000000 37)" "14%"
assert_plain contains "c20-ctx-200k-window"        "rpg" "$(ctx_json 150000 200000 75)" "75%"
assert_plain contains "c20-ctx-no-size-uses-used"  "rpg" "$(ctx_json 140000 "" 42)" "42%"
assert_plain contains "c20-ctx-no-usage-uses-used" "rpg" "$(ctx_json "" 1000000 42)" "42%"
assert_contains "c20-ctx-no-used-colours-by-full"  "rpg" "$(ctx_json 950000 1000000 "")" $'\033[31m95%'

# C3 1M context window badge
assert_contains "c3-1m-badge" "rpg" \
  '{"model":{"display_name":"Opus"},"context_window":{"context_window_size":1000000}}' \
  "[1M]"

assert_not_contains "c3-200k-no-badge" "rpg" \
  '{"model":{"display_name":"Opus"},"context_window":{"context_window_size":200000}}' \
  "[1M]"

assert_not_contains "c3-no-size-no-badge" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "[1M]"

# C4 Fable 5 (new top-tier model) — script is model-agnostic, so a brand-new
# model must render correctly with no code changes: name passes through, the
# 1M-context badge keys off context_window_size (not a model allow-list), and
# effort shows because "Fable 5" doesn't match the Haiku effort-hide guard.
FABLE_JSON='{"model":{"display_name":"Fable 5"},"context_window":{"context_window_size":1000000},"effort":{"level":"max"}}'

assert_contains "c4-fable-name" "rpg" \
  "$FABLE_JSON" \
  "Fable 5"

assert_contains "c4-fable-1m-badge" "rpg" \
  "$FABLE_JSON" \
  "[1M]"

assert_contains "c4-fable-effort-shows" "rpg" \
  "$FABLE_JSON" \
  "★max"

# Bloom theme: name + [1M] badge are theme-independent; effort glyph differs
# (RPG ★max → Bloom ⚫ max), so it's the one assertion that genuinely re-exercises
# theme-specific rendering for the new model.
assert_contains "c4-fable-name-bloom" "bloom" \
  "$FABLE_JSON" \
  "Fable 5"

assert_contains "c4-fable-1m-badge-bloom" "bloom" \
  "$FABLE_JSON" \
  "[1M]"

assert_contains "c4-fable-effort-shows-bloom" "bloom" \
  "$FABLE_JSON" \
  "⚫ max"

# C5 exceeds_200k_tokens: same flag, two meanings. In a 200k window it is a
# capacity alarm (red ⚠200k); in a 1M window it marks the >200k long-context
# pricing tier (yellow 💰200k+), so the red alarm must NOT appear there.
assert_contains "c5-200k-warn-small-window" "rpg" \
  '{"model":{"display_name":"Opus"},"exceeds_200k_tokens":true,"context_window":{"context_window_size":200000}}' \
  "⚠200k"

assert_contains "c5-200k-warn-no-size" "rpg" \
  '{"model":{"display_name":"Opus"},"exceeds_200k_tokens":true}' \
  "⚠200k"

assert_contains "c5-200k-pricing-1m" "rpg" \
  '{"model":{"display_name":"Fable 5"},"exceeds_200k_tokens":true,"context_window":{"context_window_size":1000000}}' \
  "💰200k+"

assert_not_contains "c5-200k-no-red-warn-1m" "rpg" \
  '{"model":{"display_name":"Fable 5"},"exceeds_200k_tokens":true,"context_window":{"context_window_size":1000000}}' \
  "⚠200k"

assert_contains "c5-200k-pricing-1m-bloom" "bloom" \
  '{"model":{"display_name":"Fable 5"},"exceeds_200k_tokens":true,"context_window":{"context_window_size":1000000}}' \
  "💰200k+"

assert_not_contains "c5-200k-no-hint-under-200k-1m" "rpg" \
  '{"model":{"display_name":"Fable 5"},"exceeds_200k_tokens":false,"context_window":{"context_window_size":1000000}}' \
  "200k"

# C8 update-command downgrade guard — extract the bash snippet from
# commands/statusline-update.md and run it with a mocked curl + isolated HOME.
# run_update_snippet <remote VERSION> <version inside remote script> <installed version>
# Sets: UPD_STATUS (exit code), UPD_OUT (output), UPD_INSTALLED (version now on disk)
run_update_snippet() {
  local remote=$1 remote_script=$2 installed=$3
  local tmp
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/slupdate.XXXXXX") || return 1
  mkdir -p "$tmp/bin" "$tmp/home/.claude"
  cat > "$tmp/bin/curl" <<'FAKE'
#!/bin/bash
out=""; url=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -*) shift ;;
    *)  url="$1"; shift ;;
  esac
done
case "$url" in
  */VERSION)          content="$FAKE_REMOTE_VERSION" ;;
  */statusline-hp.sh) content="$FAKE_REMOTE_SCRIPT" ;;
  *) exit 22 ;;
esac
if [ -n "$out" ]; then printf '%s\n' "$content" > "$out"; else printf '%s\n' "$content"; fi
FAKE
  chmod +x "$tmp/bin/curl"
  printf '#!/bin/bash\nSTATUSLINE_HP_VERSION="%s"\n' "$installed" > "$tmp/home/.claude/statusline-hp.sh"
  sed -n '/^```bash$/,/^```$/p' "$SCRIPT_DIR/commands/statusline-update.md" | sed '1d;$d' > "$tmp/snippet.sh"
  local script_body
  printf -v script_body '#!/bin/bash\nSTATUSLINE_HP_VERSION="%s"\necho ok\n' "$remote_script"
  UPD_OUT=$(HOME="$tmp/home" PATH="$tmp/bin:$PATH" \
    FAKE_REMOTE_VERSION="$remote" FAKE_REMOTE_SCRIPT="$script_body" \
    bash "$tmp/snippet.sh" 2>&1)
  UPD_STATUS=$?
  UPD_INSTALLED=$(grep -m1 -oE '[0-9.]+' "$tmp/home/.claude/statusline-hp.sh" || echo "?")
  rm -rf "$tmp"
}

assert_update() {
  local name=$1 remote=$2 remote_script=$3 installed=$4 want_status=$5 want_installed=$6
  run_update_snippet "$remote" "$remote_script" "$installed"
  if [ "$UPD_STATUS" = "$want_status" ] && [ "$UPD_INSTALLED" = "$want_installed" ]; then
    PASS=$((PASS + 1)); echo "PASS: $name"
  else
    FAIL=$((FAIL + 1)); FAILED_NAMES+=("$name")
    echo "FAIL: $name"
    echo "  want status=$want_status installed=$want_installed"
    echo "  got  status=$UPD_STATUS installed=$UPD_INSTALLED"
    echo "  output: $UPD_OUT"
  fi
}

#              name                          remote  in-script  installed  status  installed-after
assert_update "c8-upgrade-installs"          "0.7.0" "0.7.0"    "0.6.0"    0       "0.7.0"
assert_update "c8-downgrade-aborts"          "0.5.0" "0.5.0"    "0.6.0"    1       "0.6.0"
assert_update "c8-same-version-noop"         "0.6.0" "0.6.0"    "0.6.0"    0       "0.6.0"
assert_update "c8-script-version-mismatch"   "0.7.0" "0.6.9"    "0.6.0"    1       "0.6.0"

# C12 /statusline-update also refreshes companion files the user already
# installed (both hooks, the theme skill, the command itself) and never
# installs new ones. Fake curl serves U_CHECK / U_FETCH / U_SKILL / U_CMD;
# an empty variable answers like a 404.
upd_env() {  # <remote version> <installed version>
  UPD_TMP=$(mktemp -d "${TMPDIR:-/tmp}/slupdate.XXXXXX") || return 1
  mkdir -p "$UPD_TMP/bin" "$UPD_TMP/home/.claude/hooks" \
    "$UPD_TMP/home/.claude/skills/statustheme" "$UPD_TMP/home/.claude/commands"
  cat > "$UPD_TMP/bin/curl" <<'FAKE'
#!/bin/bash
out=""; url=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -*) shift ;;
    *)  url="$1"; shift ;;
  esac
done
case "$url" in
  */VERSION)                       content="$FAKE_REMOTE_VERSION" ;;
  */statusline-hp.sh)              content="$FAKE_REMOTE_SCRIPT" ;;
  */hooks/check-update.sh)         content="$U_CHECK" ;;
  */hooks/fetch-usage.sh)          content="$U_FETCH" ;;
  */statusline-hp-SKILL.md)        content="$U_SKILL" ;;
  */commands/statusline-update.md) content="$U_CMD" ;;
  *) exit 22 ;;
esac
[ -n "$content" ] || exit 22
if [ -n "$out" ]; then printf '%s\n' "$content" > "$out"; else printf '%s\n' "$content"; fi
FAKE
  chmod +x "$UPD_TMP/bin/curl"
  UPD_REMOTE=$1
  printf '#!/bin/bash\nSTATUSLINE_HP_VERSION="%s"\n' "$2" > "$UPD_TMP/home/.claude/statusline-hp.sh"
  sed -n '/^```bash$/,/^```$/p' "$SCRIPT_DIR/commands/statusline-update.md" | sed '1d;$d' > "$UPD_TMP/snippet.sh"
  U_CHECK=""; U_FETCH=""; U_SKILL=""; U_CMD=""
}
upd_put() { printf '%s\n' "$2" > "$UPD_TMP/home/.claude/$1"; case "$1" in *.sh) chmod 755 "$UPD_TMP/home/.claude/$1" ;; esac; }
upd_get() { cat "$UPD_TMP/home/.claude/$1" 2>/dev/null || echo "<none>"; }
upd_run() {
  local body
  printf -v body '#!/bin/bash\nSTATUSLINE_HP_VERSION="%s"\necho ok\n' "$UPD_REMOTE"
  UPD_OUT=$(HOME="$UPD_TMP/home" PATH="$UPD_TMP/bin:$PATH" \
    FAKE_REMOTE_VERSION="$UPD_REMOTE" FAKE_REMOTE_SCRIPT="$body" \
    U_CHECK="$U_CHECK" U_FETCH="$U_FETCH" U_SKILL="$U_SKILL" U_CMD="$U_CMD" \
    bash "$UPD_TMP/snippet.sh" 2>&1)
  UPD_STATUS=$?
}
upd_check() {  # <name> <condition-exit-code>
  if [ "$2" = 0 ]; then PASS=$((PASS + 1)); echo "PASS: $1"
  else FAIL=$((FAIL + 1)); FAILED_NAMES+=("$1"); echo "FAIL: $1"; echo "  status=$UPD_STATUS output: $UPD_OUT"; fi
}
NEW_HOOK=$'#!/bin/bash\necho new-hook'
NEW_SKILL=$'---\nname: statustheme\n---\nnew-skill'
NEW_CMD=$'---\ndescription: x\n---\nnew-cmd'

# Upgrade: every installed companion is refreshed; hooks stay executable
upd_env "0.7.0" "0.6.0"
upd_put hooks/check-statusline-update.sh "old-check"; upd_put hooks/fetch-usage.sh "old-fetch"
upd_put skills/statustheme/SKILL.md "old-skill"; upd_put commands/statusline-update.md "old-cmd"
U_CHECK=$NEW_HOOK; U_FETCH=$NEW_HOOK; U_SKILL=$NEW_SKILL; U_CMD=$NEW_CMD
upd_run
upd_check "c12-upgrade-refreshes-hooks" "$([ "$UPD_STATUS" = 0 ] && [ "$(upd_get hooks/check-statusline-update.sh)" = "$NEW_HOOK" ] && [ "$(upd_get hooks/fetch-usage.sh)" = "$NEW_HOOK" ]; echo $?)"
upd_check "c12-hooks-stay-executable" "$([ -x "$UPD_TMP/home/.claude/hooks/check-statusline-update.sh" ] && [ -x "$UPD_TMP/home/.claude/hooks/fetch-usage.sh" ]; echo $?)"
upd_check "c12-upgrade-refreshes-skill-and-command" "$([ "$(upd_get skills/statustheme/SKILL.md)" = "$NEW_SKILL" ] && [ "$(upd_get commands/statusline-update.md)" = "$NEW_CMD" ]; echo $?)"
rm -rf "$UPD_TMP"

# Companions the user never installed stay uninstalled
upd_env "0.7.0" "0.6.0"
U_CHECK=$NEW_HOOK; U_FETCH=$NEW_HOOK; U_SKILL=$NEW_SKILL; U_CMD=$NEW_CMD
upd_run
upd_check "c12-never-installs-missing-companions" "$([ "$UPD_STATUS" = 0 ] && [ "$(upd_get hooks/fetch-usage.sh)" = "<none>" ] && [ "$(upd_get hooks/check-statusline-update.sh)" = "<none>" ] && [ "$(upd_get skills/statustheme/SKILL.md)" = "<none>" ] && [ "$(upd_get commands/statusline-update.md)" = "<none>" ]; echo $?)"
rm -rf "$UPD_TMP"

# Script already current: companions are still refreshed (an older command
# may have updated the script without them)
upd_env "0.7.0" "0.7.0"
upd_put hooks/fetch-usage.sh "old-fetch"; U_FETCH=$NEW_HOOK
upd_run
upd_check "c12-same-version-still-refreshes" "$([ "$UPD_STATUS" = 0 ] && [ "$(upd_get hooks/fetch-usage.sh)" = "$NEW_HOOK" ]; echo $?)"
rm -rf "$UPD_TMP"

# Downgrade abort leaves companions alone (a local repo ahead of GitHub)
upd_env "0.5.0" "0.6.0"
upd_put hooks/fetch-usage.sh "old-fetch"; U_FETCH=$NEW_HOOK
upd_run
upd_check "c12-downgrade-leaves-companions" "$([ "$UPD_STATUS" = 1 ] && [ "$(upd_get hooks/fetch-usage.sh)" = "old-fetch" ]; echo $?)"
rm -rf "$UPD_TMP"

# A hook that fails bash -n, a failed download, or a markdown file without
# frontmatter keeps the old copy, and does not fail the update
upd_env "0.7.0" "0.6.0"
upd_put hooks/fetch-usage.sh "old-fetch"; upd_put hooks/check-statusline-update.sh "old-check"
upd_put skills/statustheme/SKILL.md "old-skill"
U_FETCH=$'#!/bin/bash\nif then'; U_CHECK=""; U_SKILL="<html>not found</html>"
upd_run
upd_check "c12-invalid-hook-keeps-old" "$([ "$UPD_STATUS" = 0 ] && [ "$(upd_get hooks/fetch-usage.sh)" = "old-fetch" ]; echo $?)"
upd_check "c12-download-failure-keeps-old" "$([ "$(upd_get hooks/check-statusline-update.sh)" = "old-check" ]; echo $?)"
upd_check "c12-md-without-frontmatter-keeps-old" "$([ "$(upd_get skills/statustheme/SKILL.md)" = "old-skill" ]; echo $?)"
upd_check "c12-main-script-still-updated" "$(grep -q '"0.7.0"' "$UPD_TMP/home/.claude/statusline-hp.sh"; echo $?)"
rm -rf "$UPD_TMP"

# The theme skill frontmatter must use the key Claude Code reads
# (user-invocable, hyphen); the underscore spelling is silently ignored.
upd_check "c12-skill-frontmatter-key" "$(grep -qx 'user-invocable: true' "$SCRIPT_DIR/statusline-hp-SKILL.md" && ! grep -q 'user_invocable' "$SCRIPT_DIR/statusline-hp-SKILL.md"; echo $?)"

# C9 subagentStatusLine mode — tasks[] payload emits {"id","content"} JSON lines
# Helper: every non-empty output line must parse as JSON with id + content
assert_subagent_json() {
  local name=$1 theme=$2 json=$3
  local output
  output=$(printf '%s\n' "$json" | STATUSLINE_THEME="$theme" "$STATUSLINE" 2>&1)
  if printf '%s\n' "$output" | python3 -c '
import json, sys
ok = True
for line in sys.stdin:
    line = line.strip()
    if not line:
        continue
    try:
        o = json.loads(line)
        if not (isinstance(o.get("id"), str) and isinstance(o.get("content"), str)):
            ok = False
    except Exception:
        ok = False
sys.exit(0 if ok else 1)
'; then
    PASS=$((PASS + 1)); echo "PASS: $name"
  else
    FAIL=$((FAIL + 1)); FAILED_NAMES+=("$name")
    echo "FAIL: $name"; echo "  Output:  $output"
  fi
}

SUB_START=$(( ( $(date +%s) - 3723 ) * 1000 ))  # 1h02m ago (minute-stable vs race)
SUB_JSON='{"session_id":"s","cwd":"/tmp","columns":80,"tasks":[{"id":"t1","name":"explore-agent","type":"local_agent","status":"running","description":"d","label":"l","startTime":'$SUB_START',"tokenCount":38200,"tokenSamples":[100,200,400,800]},{"id":"t2","status":"completed","label":"verify:bugs","tokenCount":45100,"tokenSamples":[45100]}]}'

assert_subagent_json "c9-json-lines-valid-rpg" "rpg" "$SUB_JSON"
assert_subagent_json "c9-json-lines-valid-bloom" "bloom" "$SUB_JSON"

assert_contains "c9-running-glyph-rpg" "rpg" "$SUB_JSON" "⚔ "
assert_contains "c9-completed-glyph-rpg" "rpg" "$SUB_JSON" "💀"
assert_contains "c9-running-glyph-bloom" "bloom" "$SUB_JSON" "🌱"
assert_contains "c9-completed-glyph-bloom" "bloom" "$SUB_JSON" "🌸"

assert_contains "c9-token-compact" "rpg" "$SUB_JSON" "38.2k"
assert_contains "c9-elapsed-hours" "rpg" "$SUB_JSON" "♔1h02m"

# sparkline: deltas 100,200,400 normalize to ▃▅█ (rpg) / 🌿🌸🌼 (bloom)
assert_contains "c9-spark-rpg" "rpg" "$SUB_JSON" "▃▅█"
assert_contains "c9-spark-bloom" "bloom" "$SUB_JSON" "🌿🌸🌼"

# name fallback chain: no name → label; no name/label → description;
# → agentType (except the default general-purpose) → "agent". `type` is never
# used: the docs define it as always local_agent, which says nothing.
assert_contains "c9-name-fallback-label" "rpg" "$SUB_JSON" "verify:bugs"
assert_contains "c9-name-fallback-description" "rpg" \
  '{"tasks":[{"id":"a","status":"running","description":"only-desc","tokenCount":5}]}' \
  "only-desc"
assert_not_contains "c9-name-fallback-skips-type" "rpg" \
  '{"tasks":[{"id":"a","status":"running","type":"local_agent","tokenCount":5}]}' \
  "local_agent"

# C14 agentType (Claude Code 2.1.293+): the subagent type ("Explore", a custom
# "code-reviewer") renders in grey before the row name. The default
# general-purpose (what an untyped spawn gets; seen in a live 2.1.311 payload)
# is hidden, since it would sit on nearly every row.
# sub_plain <theme> <json>: one row per line, ANSI stripped from content
sub_plain() {
  printf '%s\n' "$2" | STATUSLINE_THEME="$1" "$STATUSLINE" 2>/dev/null | python3 -c '
import json, re, sys
for line in sys.stdin:
    line = line.strip()
    if line:
        print(re.sub(r"\x1b\[[0-9;]*m", "", json.loads(line).get("content", "")))'
}
assert_sub() {  # <contains|not_contains> <name> <theme> <json> <pattern>
  local mode=$1 name=$2 theme=$3 json=$4 pattern=$5 out ok=1
  out=$(sub_plain "$theme" "$json")
  if printf '%s\n' "$out" | grep -qF -- "$pattern"; then [ "$mode" = contains ] && ok=0
  else [ "$mode" = not_contains ] && ok=0; fi
  if [ "$ok" = 0 ]; then PASS=$((PASS + 1)); echo "PASS: $name"
  else FAIL=$((FAIL + 1)); FAILED_NAMES+=("$name"); echo "FAIL: $name"; echo "  $mode: $pattern"; echo "  Rows: $out"; fi
}
AT_EXPLORE='{"tasks":[{"id":"a","status":"running","type":"local_agent","agentType":"Explore","description":"d","label":"find refs","model":"claude-haiku-5-5","tokenCount":5}]}'
AT_GP='{"tasks":[{"id":"a","status":"running","type":"local_agent","agentType":"general-purpose","description":"d","label":"find refs","tokenCount":5}]}'
AT_NONE='{"tasks":[{"id":"a","status":"running","type":"local_agent","description":"d","label":"find refs","tokenCount":5}]}'
AT_ONLY='{"tasks":[{"id":"a","status":"running","type":"local_agent","agentType":"code-reviewer","tokenCount":5}]}'
AT_GP_ONLY='{"tasks":[{"id":"a","status":"running","type":"local_agent","agentType":"general-purpose","tokenCount":5}]}'

assert_sub contains     "c14-agent-type-tag-rpg"             "rpg"   "$AT_EXPLORE" "⚔ Explore·find refs·haiku"
assert_sub contains     "c14-agent-type-tag-bloom"           "bloom" "$AT_EXPLORE" "Explore·find refs"
assert_contains         "c14-agent-type-tag-is-gray"         "rpg"   "$AT_EXPLORE" '\u001b[90mExplore·\u001b[0m'
assert_sub not_contains "c14-general-purpose-hidden"         "rpg"   "$AT_GP"      "general-purpose"
assert_sub contains     "c14-general-purpose-keeps-name"     "rpg"   "$AT_GP"      "⚔ find refs"
assert_sub contains     "c14-agent-type-absent-no-tag"       "rpg"   "$AT_NONE"    "⚔ find refs"
assert_sub contains     "c14-agent-type-as-name-fallback"    "rpg"   "$AT_ONLY"    "⚔ code-reviewer"
assert_sub not_contains "c14-agent-type-not-doubled"         "rpg"   "$AT_ONLY"    "code-reviewer·code-reviewer"
assert_sub contains     "c14-general-purpose-only-is-agent"  "rpg"   "$AT_GP_ONLY" "⚔ agent"

# C16 a subagent working in its own directory (an isolated worktree) gets 🌳
# before its name. Detected by the task cwd differing from the session cwd
# (both in the payload; a live 2.1.311 worktree spawn reported
# <repo>/.claude/worktrees/agent-<id> against the session's <repo>).
WT_TASK() {  # <session cwd or ""> <task cwd or "">
  local top="" tc=""
  [ -n "$1" ] && top="\"cwd\":\"$1\","
  [ -n "$2" ] && tc=",\"cwd\":\"$2\""
  printf '{%s"columns":174,"tasks":[{"id":"a","status":"running","type":"local_agent","agentType":"Explore","label":"find refs","tokenCount":5%s}]}' "$top" "$tc"
}
assert_sub contains     "c16-worktree-marked-rpg"       "rpg"   "$(WT_TASK /r /r/.claude/worktrees/agent-1)" "⚔ 🌳Explore·find refs"
assert_sub contains     "c16-worktree-marked-bloom"     "bloom" "$(WT_TASK /r /r/.claude/worktrees/agent-1)" "🌳Explore·find refs"
assert_sub not_contains "c16-same-cwd-unmarked"         "rpg"   "$(WT_TASK /r /r)"                           "🌳"
assert_sub not_contains "c16-trailing-slash-same-cwd"   "rpg"   "$(WT_TASK /r/ /r)"                          "🌳"
assert_sub not_contains "c16-task-cwd-absent-unmarked"  "rpg"   "$(WT_TASK /r "")"                           "🌳"
assert_sub not_contains "c16-session-cwd-absent-unmarked" "rpg" "$(WT_TASK "" /r/.claude/worktrees/agent-1)" "🌳"

# C17 rows fit the payload's columns: when a row is wider, only the name text
# is shortened with "…"; the status glyph, type tag, model, effort, sparkline,
# token count and clock stay. Width counts wide characters (CJK, emoji) as 2.
# assert_sub_fits <name> <theme> <json> <cols>: every row's display width <= cols
assert_sub_fits() {
  local name=$1 theme=$2 json=$3 cols=$4 widest
  widest=$(sub_plain "$theme" "$json" | python3 -c '
import sys, unicodedata
def dw(s):
    w = 0
    for ch in s:
        if unicodedata.category(ch).startswith("M"):
            continue
        w += 2 if unicodedata.east_asian_width(ch) in ("W", "F") or ord(ch) >= 0x2600 else 1
    return w
print(max([dw(l.rstrip("\n")) for l in sys.stdin] or [0]))')
  if [ "$widest" -le "$cols" ]; then PASS=$((PASS + 1)); echo "PASS: $name"
  else FAIL=$((FAIL + 1)); FAILED_NAMES+=("$name"); echo "FAIL: $name (widest row $widest > $cols)"; echo "  Rows: $(sub_plain "$theme" "$json")"; fi
}
FIT_START=$(( ( $(date +%s) - 3723 ) * 1000 ))  # 1h02m ago (minute-stable vs race)
FIT_JSON() {  # <columns or ""> <label>
  local c=""
  [ -n "$1" ] && c="\"columns\":$1,"
  printf '{%s"tasks":[{"id":"a","status":"running","type":"local_agent","agentType":"Explore","label":"%s","model":"claude-haiku-5-5","effort":"high","startTime":%s,"tokenCount":38200,"tokenSamples":[100,200,400,800]}]}' "$c" "$2" "$FIT_START"
}
FIT_LONG="investigate why the statusline subagent rows overflow on narrow terminals and propose a fix"
FIT_CJK="找出所有呼叫狀態列子代理列渲染的位置並整理成表格回報給主對話"
assert_sub_fits         "c17-long-name-fits-rpg"        "rpg"   "$(FIT_JSON 60 "$FIT_LONG")" 60
assert_sub_fits         "c17-long-name-fits-bloom"      "bloom" "$(FIT_JSON 60 "$FIT_LONG")" 60
assert_sub_fits         "c17-cjk-name-fits"             "rpg"   "$(FIT_JSON 60 "$FIT_CJK")"  60
assert_sub contains     "c17-truncated-has-ellipsis"    "rpg"   "$(FIT_JSON 60 "$FIT_LONG")" "…"
assert_sub contains     "c17-truncated-keeps-tag"       "rpg"   "$(FIT_JSON 60 "$FIT_LONG")" "⚔ Explore·investigate"
assert_sub contains     "c17-truncated-keeps-tail"      "rpg"   "$(FIT_JSON 60 "$FIT_LONG")" "38.2k ♔1h02m"
assert_sub contains     "c17-truncated-keeps-model"     "rpg"   "$(FIT_JSON 60 "$FIT_LONG")" "…·haiku"
assert_sub contains     "c17-wide-enough-unchanged"     "rpg"   "$(FIT_JSON 174 "$FIT_LONG")" "${FIT_LONG}·haiku"
assert_sub contains     "c17-no-columns-unchanged"      "rpg"   "$(FIT_JSON "" "$FIT_LONG")"  "${FIT_LONG}·haiku"

# single-sample task renders no sparkline; missing startTime renders no clock
assert_not_contains "c9-single-sample-no-spark" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":5,"tokenSamples":[5]}]}' \
  "▁"
assert_not_contains "c9-no-starttime-no-clock" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":5}]}' \
  "♔"

# unknown status falls back to the running glyph
assert_contains "c9-unknown-status-runs" "rpg" \
  '{"tasks":[{"id":"a","status":"someday-new","label":"x","tokenCount":5}]}' \
  "⚔ "

# empty tasks list is still subagent mode: no main-statusline leakage
assert_not_contains "c9-empty-tasks-no-main-render" "rpg" \
  '{"tasks":[]}' \
  "🧠"

# main mode must not be hijacked: "tasks" as a non-list value falls through
assert_contains "c9-tasks-not-list-main-mode" "rpg" \
  '{"model":{"display_name":"Opus"},"tasks":"nope"}' \
  "⚔ Opus"
assert_contains "c9-tasks-substring-main-mode" "rpg" \
  '{"model":{"display_name":"Opus"},"session_name":"my-tasks-list"}' \
  "#my-tasks-list"

# --- 0.8.0: model 縮寫 ---
assert_contains "c9-model-full-id-shortens" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","model":"claude-haiku-4-5-20251001","tokenCount":5}]}' \
  '\u001b[90m·haiku'
assert_contains "c9-model-alias-passthrough" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","model":"sonnet","tokenCount":5}]}' \
  '\u001b[90m·sonnet'
assert_contains "c9-model-fable" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","model":"claude-fable-5","tokenCount":5}]}' \
  '\u001b[90m·fable'
assert_contains "c9-model-opus" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","model":"claude-opus-5","tokenCount":5}]}' \
  '\u001b[90m·opus'
# 未知 model：原樣小寫、截 12 字元
assert_contains "c9-model-unknown-truncated" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","model":"Claude-Zeta-1-Preview-2027","tokenCount":5}]}' \
  '\u001b[90m·claude-zeta-'
# 缺席／空字串／inherit 都不顯示分隔符
assert_not_contains "c9-model-absent-no-dot" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":5}]}' \
  "·"
assert_not_contains "c9-model-inherit-no-dot" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","model":"inherit","tokenCount":5}]}' \
  "·"
assert_not_contains "c9-model-empty-no-dot" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","model":"","tokenCount":5}]}' \
  "·"
# 型別怪異不得炸掉該列
assert_contains "c9-model-non-string-survives" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"survivor","model":123,"tokenCount":5}]}' \
  "survivor"

# --- 0.8.0: effort 短符號 ---
# rpg：符號 + 主列同款 ANSI
assert_contains "c9-effort-max-rpg" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"max","tokenCount":5}]}' \
  '\u001b[7m\u001b[1m\u001b[35m★'
assert_contains "c9-effort-xhigh-rpg" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"xhigh","tokenCount":5}]}' \
  '\u001b[1m\u001b[35m⇈'
assert_contains "c9-effort-high-rpg" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"high","tokenCount":5}]}' \
  '\u001b[91m↑'
assert_contains "c9-effort-medium-rpg" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"medium","tokenCount":5}]}' \
  '\u001b[93m~'
assert_contains "c9-effort-low-rpg" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"low","tokenCount":5}]}' \
  '\u001b[90m↓'
# 大小寫不敏感
assert_contains "c9-effort-case-insensitive" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"HIGH","tokenCount":5}]}' \
  '\u001b[91m↑'
# bloom：emoji 自帶顏色，不加 ANSI（max 也不反白）
assert_contains "c9-effort-max-bloom" "bloom" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"max","tokenCount":5}]}' \
  "⚫"
assert_contains "c9-effort-high-bloom" "bloom" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"high","tokenCount":5}]}' \
  "🔴"
assert_not_contains "c9-effort-max-bloom-no-reverse" "bloom" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"max","tokenCount":5}]}' \
  '\u001b[7m'
# 數字 token budget → compact 灰字，不配符號
assert_contains "c9-effort-numeric-budget" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":30000,"tokenCount":5}]}' \
  '\u001b[90m 30.0k'
assert_contains "c9-effort-numeric-string-budget" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"30000","tokenCount":5}]}' \
  '\u001b[90m 30.0k'
# 缺席（繼承 session effort）不顯示
assert_not_contains "c9-effort-absent-rpg" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":5}]}' \
  "↑"
# 未知等級字串不顯示
assert_not_contains "c9-effort-unknown-level" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"ludicrous","tokenCount":5}]}' \
  "★"
# model + effort 並存的完整組合
assert_contains "c9-model-and-effort-together" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","model":"haiku","effort":"high","tokenCount":5}]}' \
  '\u001b[90m·haiku\u001b[0m\u001b[91m↑'
# model 缺席但 effort 存在：符號直接接名稱，不出現分隔符
assert_not_contains "c9-effort-without-model-no-dot" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","effort":"high","tokenCount":5}]}' \
  "·"

# --- 0.8.0: token 數 HP 變色（門檻同主列 ctx_bar：>=90 紅、>=70 黃、其餘青）---
# 69% → CYAN（邊界下緣）
assert_contains "c9-token-color-cyan-69" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":69000,"contextWindowSize":100000}]}' \
  '\u001b[36m69.0k'
# 70% → YELLOW（邊界）
assert_contains "c9-token-color-yellow-70" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":70000,"contextWindowSize":100000}]}' \
  '\u001b[33m70.0k'
# 89% → YELLOW（邊界上緣）
assert_contains "c9-token-color-yellow-89" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":89000,"contextWindowSize":100000}]}' \
  '\u001b[33m89.0k'
# 90% → RED（邊界）
assert_contains "c9-token-color-red-90" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":90000,"contextWindowSize":100000}]}' \
  '\u001b[31m90.0k'
# 超過 100% 仍是紅、數字照實顯示
assert_contains "c9-token-color-red-over-100" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":150000,"contextWindowSize":100000}]}' \
  '\u001b[31m150.0k'
# contextWindowSize 缺席 → 不變色（維持現行白字，輸出僅有裸 token 數）
assert_not_contains "c9-token-no-ctxsize-no-color" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":38200}]}' \
  '\u001b[36m38.2k'
assert_contains "c9-token-no-ctxsize-plain" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":38200}]}' \
  "38.2k"
# contextWindowSize 為 0 → 不變色（不得除以零）
assert_contains "c9-token-zero-ctxsize-plain" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":38200,"contextWindowSize":0}]}' \
  "38.2k"
# tokenCount 缺席視為 0 → CYAN
assert_contains "c9-token-absent-count-cyan" "rpg" \
  '{"tasks":[{"id":"a","status":"running","label":"x","contextWindowSize":100000}]}' \
  '\u001b[36m0'
# bloom 主題共用同一套門檻
assert_contains "c9-token-color-red-bloom" "bloom" \
  '{"tasks":[{"id":"a","status":"running","label":"x","tokenCount":95000,"contextWindowSize":100000}]}' \
  '\u001b[31m95.0k'

# Helper: run statusline with a latest-version cache file present
run_with_sl_latest() {
  local latest=$1 theme=$2 json=$3
  local tmp output status
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/statusline.XXXXXX") || return 1
  mkdir -p "$tmp/.claude/cache"
  printf '%s\n' "$latest" > "$tmp/.claude/cache/statusline-hp.latest-version"
  output=$(printf '%s\n' "$json" | HOME="$tmp" STATUSLINE_THEME="$theme" "$STATUSLINE" 2>&1)
  status=$?
  rm -rf "$tmp"
  printf '%s' "$output"
  return $status
}

assert_sl_contains() {
  local name=$1 latest=$2 theme=$3 json=$4 pattern=$5
  local output
  output=$(run_with_sl_latest "$latest" "$theme" "$json")
  if echo "$output" | grep -qF "$pattern"; then
    PASS=$((PASS + 1))
    echo "PASS: $name"
  else
    FAIL=$((FAIL + 1))
    FAILED_NAMES+=("$name")
    echo "FAIL: $name"
    echo "  Output:  $output"
  fi
}

assert_sl_not_contains() {
  local name=$1 latest=$2 theme=$3 json=$4 pattern=$5
  local output
  output=$(run_with_sl_latest "$latest" "$theme" "$json")
  if echo "$output" | grep -qF "$pattern"; then
    FAIL=$((FAIL + 1))
    FAILED_NAMES+=("$name")
    echo "FAIL: $name (unexpected match)"
    echo "  Output:  $output"
  else
    PASS=$((PASS + 1))
    echo "PASS: $name"
  fi
}

# C4 statusline self-update badge
assert_sl_contains "c4-newer-shows-badge" "9.9.9" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "📦 sl→9.9.9"

assert_sl_not_contains "c4-equal-no-badge" "0.4.0" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "📦"

assert_sl_not_contains "c4-older-no-badge" "0.0.1" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "📦"

# Versions compare numerically per segment: the installed 0.10+ script is newer
# than 0.9.99, although "0.9.99" sorts after "0.10.0" as a string
assert_sl_not_contains "c13-double-digit-minor-no-false-badge" "0.9.99" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "📦"

# Cache absent should not break or show badge
assert_not_contains "c4-no-cache-no-badge" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "📦"

# D1 workspace.added_dirs — count badge after workspace dir
assert_contains "d1-added-dirs-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"workspace":{"current_dir":"/home/user/proj","added_dirs":["/tmp/a","/tmp/b"]}}' \
  "📁 proj+2"

assert_contains "d1-added-dirs-single" "rpg" \
  '{"model":{"display_name":"Opus"},"workspace":{"current_dir":"/home/user/proj","added_dirs":["/tmp/a"]}}' \
  "📁 proj+1"

assert_not_contains "d1-added-dirs-empty" "rpg" \
  '{"model":{"display_name":"Opus"},"workspace":{"current_dir":"/home/user/proj","added_dirs":[]}}' \
  "+0"

assert_not_contains "d1-added-dirs-missing" "rpg" \
  '{"model":{"display_name":"Opus"},"workspace":{"current_dir":"/home/user/proj"}}' \
  "proj+"

# D2 worktree.branch — dim suffix after worktree name
assert_contains "d2-worktree-branch" "rpg" \
  '{"model":{"display_name":"Opus"},"worktree":{"name":"my-feature","branch":"worktree-my-feature"}}' \
  "🌳my-feature"

assert_contains "d2-worktree-branch-shows" "rpg" \
  '{"model":{"display_name":"Opus"},"worktree":{"name":"my-feature","branch":"worktree-my-feature"}}' \
  "⎇worktree-my-feature"

assert_not_contains "d2-worktree-no-branch" "rpg" \
  '{"model":{"display_name":"Opus"},"worktree":{"name":"my-feature"}}' \
  "⎇"

# D2 branch absent for workspace.git_worktree fallback (no branch field there)
assert_not_contains "d2-git-worktree-no-branch" "rpg" \
  '{"model":{"display_name":"Opus"},"workspace":{"git_worktree":"feature-xyz"}}' \
  "⎇"

# === PR badge (pr.*) ===

# Core render: approved -> icon + number + check, per theme
assert_contains "pr-approved-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"approved"}}' \
  "🔀#1234✓"

assert_contains "pr-approved-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"approved"}}' \
  "🌷#1234✓"

# State glyphs (theme-agnostic), rpg icon
assert_contains "pr-pending-glyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":7,"review_state":"pending"}}' \
  "🔀#7…"

assert_contains "pr-changes-glyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":7,"review_state":"changes_requested"}}' \
  "🔀#7✗"

assert_contains "pr-draft-glyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":7,"review_state":"draft"}}' \
  "🔀#7✎"

# Colour assertions pin the full colour+icon+number+glyph run rather than the
# bare escape code, so they identify the badge unambiguously and stay conclusive
# even if rate-limit fields (which reuse the same bright colours) are later added
# to a test JSON.
# changes_requested -> BRIGHT_RED
assert_contains "pr-changes-colour-red" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":7,"review_state":"changes_requested"}}' \
  $'\033[91m🔀#7✗'

# approved -> BRIGHT_GREEN
assert_contains "pr-approved-colour-green" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":7,"review_state":"approved"}}' \
  $'\033[92m🔀#7✓'

# pending -> BRIGHT_YELLOW
assert_contains "pr-pending-colour-yellow" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":7,"review_state":"pending"}}' \
  $'\033[93m🔀#7…'

# draft -> GRAY (bare \033[90m is not conclusive: GRAY appears more than once)
assert_contains "pr-draft-colour-gray" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":7,"review_state":"draft"}}' \
  $'\033[90m🔀#7✎'

# Bloom theme shares the same colour codes; pin one to guard the bloom render path.
assert_contains "pr-approved-colour-green-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"pr":{"number":7,"review_state":"approved"}}' \
  $'\033[92m🌷#7✓'

# Review state absent -> number shows, neutral, NO glyph
assert_contains "pr-no-review-number" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234}}' \
  "🔀#1234"

assert_not_contains "pr-no-review-no-checkglyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234}}' \
  "✓"

assert_not_contains "pr-no-review-no-xglyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234}}' \
  "✗"

# Absent review_state must show NONE of the four state glyphs, not just the
# check/x pair: guard the pending (…) and draft (✎) glyphs too.
assert_not_contains "pr-no-review-no-ellipsis-glyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234}}' \
  "…"

assert_not_contains "pr-no-review-no-draft-glyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234}}' \
  "✎"

# Unknown review state -> safe degrade (no glyph), still shows number
assert_contains "pr-unknown-review-number" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"weird"}}' \
  "🔀#1234"

assert_not_contains "pr-unknown-review-no-glyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"weird"}}' \
  "✓"

# An unrecognised state must not leak ANY of the other three glyphs either.
assert_not_contains "pr-unknown-review-no-xglyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"weird"}}' \
  "✗"

assert_not_contains "pr-unknown-review-no-ellipsis-glyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"weird"}}' \
  "…"

assert_not_contains "pr-unknown-review-no-draft-glyph" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"weird"}}' \
  "✎"

# No pr -> no badge (baseline regression)
assert_not_contains "pr-absent-rpg" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "🔀"

assert_not_contains "pr-absent-bloom" "bloom" \
  '{"model":{"display_name":"Opus"}}' \
  "🌷"

# pr present but number missing -> no badge
assert_not_contains "pr-no-number-no-badge" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"review_state":"approved"}}' \
  "🔀"

# Position: PR badge sits after 🌳worktree and before ·agent (full ordering contract)
# Pattern spans wt→RESET→space→GREEN→badge as a contiguous byte sequence, proving
# the badge immediately follows the worktree segment (no reordering possible).
assert_contains "pr-position-order" "rpg" \
  '{"model":{"display_name":"Opus"},"worktree":{"name":"wt"},"pr":{"number":9,"review_state":"approved"},"agent":{"name":"sec"}}' \
  $'wt\033[0m \033[92m🔀#9✓'

# Other half of the contract: badge sits BEFORE ·agent even with no worktree.
# Pattern spans badge→RESET→GRAY→·agent contiguously, proving the order.
assert_contains "pr-position-before-agent" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":9,"review_state":"approved"},"agent":{"name":"sec"}}' \
  $'\033[92m🔀#9✓\033[0m\033[90m·sec'

# === PR badge OSC 8 clickable link (pr.url) ===

# OSC 8 link present when pr.url is set
assert_contains "pr-osc8-link" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"approved","url":"https://github.com/o/r/pull/1234"}}' \
  "]8;;https://github.com/o/r/pull/1234"

# Still shows the visible badge text alongside the link
assert_contains "pr-osc8-text-still-shown" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"approved","url":"https://github.com/o/r/pull/1234"}}' \
  "🔀#1234✓"

# Colour must survive next to the link: the OSC 8 open + ST must be immediately
# followed by the real GREEN escape (ESC[92m), NOT a literal "033[92m". This
# catches the echo -e backslash-merge where the ST eats the colour escape lead.
assert_contains "pr-osc8-colour-intact" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"approved","url":"https://github.com/o/r/pull/1234"}}' \
  $'\033]8;;https://github.com/o/r/pull/1234\033\\\033[92m'

# Close ST must not swallow the following agent colour either (agent abuts badge
# with no leading space): link-close ST then GRAY then ·agent, contiguous.
assert_contains "pr-osc8-close-keeps-agent-colour" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"approved","url":"https://github.com/o/r/pull/1234"},"agent":{"name":"sec"}}' \
  $'\033]8;;\033\\\033[90m·sec'

# No url -> no OSC 8 sequence, but badge still renders
assert_not_contains "pr-no-url-no-osc8" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"approved"}}' \
  "]8;;"

assert_contains "pr-no-url-badge-shown" "rpg" \
  '{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"approved"}}' \
  "🔀#1234✓"

# === PR badge OSC 8 width measurement ===
# The hidden URL inside the OSC 8 link must NOT count toward row width. A ~150-char
# URL would blow past COLUMNS=80 if counted, forcing a 2-row wrap. With correct
# stripping, visible row1 (⚔ Opus 🔀#1234✓) + row2 (ctx bar) fits on one line.
PR_LONGURL='{"model":{"display_name":"Opus"},"pr":{"number":1234,"review_state":"approved","url":"https://github.com/an-extremely-long-organisation-name-here/an-extremely-long-repository-name-goes-right-here/pull/1234567890123456"}}'

assert_single_line "pr-osc8-width-stripped" "80" "rpg" "$PR_LONGURL"
assert_single_line "pr-osc8-width-stripped-bloom" "80" "bloom" "$PR_LONGURL"

# === fast_mode indicator (fast_mode) ===

# Core render per theme
assert_contains "fast-on-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"fast_mode":true}' \
  "⏩fast"

assert_contains "fast-on-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"fast_mode":true}' \
  "🐝 fast"

# Hidden when false / absent (guard each theme glyph)
assert_not_contains "fast-false-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"fast_mode":false}' \
  "⏩"

assert_not_contains "fast-false-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"fast_mode":false}' \
  "🐝"

assert_not_contains "fast-absent-rpg" "rpg" \
  '{"model":{"display_name":"Opus"}}' \
  "⏩"

assert_not_contains "fast-absent-bloom" "bloom" \
  '{"model":{"display_name":"Opus"}}' \
  "🐝"

# Safe degrade: non-bool truthy shows; non-bool falsy (0) hides
assert_contains "fast-truthy-string-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"fast_mode":"yes"}' \
  "⏩fast"

assert_not_contains "fast-falsy-zero-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"fast_mode":0}' \
  "⏩"

# Position: fast sits immediately AFTER the effort indicator …
assert_contains "fast-after-effort-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"high"},"fast_mode":true}' \
  $'↑high\033[0m \033[1m\033[92m⏩fast'

# … and immediately BEFORE output_style
assert_contains "fast-before-style-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"fast_mode":true,"output_style":{"name":"explanatory"}}' \
  $'⏩fast\033[0m \033[36m📖explanatory'

# Bloom ordering (after effort): flat badge, no bright-green
assert_contains "fast-after-effort-bloom" "bloom" \
  '{"model":{"display_name":"Opus"},"effort":{"level":"high"},"fast_mode":true}' \
  $'🔴 high\033[0m 🐝 fast'

# RPG badge carries BOLD + BRIGHT_GREEN
assert_contains "fast-colour-rpg" "rpg" \
  '{"model":{"display_name":"Opus"},"fast_mode":true}' \
  $'\033[1m\033[92m⏩fast'

# Bloom badge is flat — must NOT inherit the RPG bright-green
assert_not_contains "fast-bloom-flat-no-green" "bloom" \
  '{"model":{"display_name":"Opus"},"fast_mode":true}' \
  $'\033[92m🐝'

# === fast_mode width / wrap ===
FAST_W_OFF='{"model":{"display_name":"Opus"},"effort":{"level":"high"},"output_style":{"name":"explanatory"},"context_window":{"used_percentage":42}}'
FAST_W_ON='{"model":{"display_name":"Opus"},"effort":{"level":"high"},"output_style":{"name":"explanatory"},"context_window":{"used_percentage":42},"fast_mode":true}'

assert_single_line "fast-width-control-rpg"     "55" "rpg"   "$FAST_W_OFF"
assert_multiline   "fast-width-badge-wraps-rpg" "55" "rpg"   "$FAST_W_ON"
assert_single_line "fast-width-control-bloom"   "62" "bloom" "$FAST_W_OFF"
assert_multiline   "fast-width-badge-wraps-bloom" "62" "bloom" "$FAST_W_ON"

# === C10 model-scoped weekly limits (Fable etc.) ===
# The companion hook (hooks/fetch-usage.sh) writes ~/.claude/cache/usage-limits.json
# as [{"label","percent","resets_at"}]; the statusline renders one extra health bar
# per row after 7d. Tests inject the cache via a temp HOME.
run_with_scoped() {
  local cache_json=$1 theme=$2 json=$3
  local tmp output status
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/statusline.XXXXXX") || return 1
  mkdir -p "$tmp/.claude/cache"
  [ -n "$cache_json" ] && printf '%s\n' "$cache_json" > "$tmp/.claude/cache/usage-limits.json"
  output=$(printf '%s\n' "$json" | HOME="$tmp" STATUSLINE_THEME="$theme" "$STATUSLINE" 2>&1)
  status=$?
  rm -rf "$tmp"
  printf '%s' "$output"
  return $status
}

assert_scoped() {
  local mode=$1 name=$2 cache_json=$3 theme=$4 json=$5 pattern=$6
  local output matched=0
  output=$(run_with_scoped "$cache_json" "$theme" "$json")
  printf '%s\n' "$output" | grep -qF "$pattern" && matched=1
  if { [ "$mode" = contains ] && [ $matched = 1 ]; } || { [ "$mode" = not_contains ] && [ $matched = 0 ]; }; then
    PASS=$((PASS + 1)); echo "PASS: $name"
  else
    FAIL=$((FAIL + 1)); FAILED_NAMES+=("$name")
    echo "FAIL: $name ($mode '$pattern')"
    echo "  Output:  $output"
  fi
}

SCOPED_FUTURE=$(( $(date +%s) + 4*86400 + 7200 ))   # 4d1h59m ahead -> renders 4d1h
SCOPED_PAST=$(( $(date +%s) - 60 ))
SCOPED_JSON='{"model":{"display_name":"Fable"},"rate_limits":{"seven_day":{"used_percentage":12,"resets_at":'"$SCOPED_FUTURE"'}}}'
FABLE_21="[{\"label\":\"Fable\",\"percent\":21,\"resets_at\":$SCOPED_FUTURE}]"

# RPG bars show remaining HP (100 - used), Bloom shows used%; label is followed by a colour code
assert_scoped contains     "c10-scoped-label"           "$FABLE_21" "rpg"   "$SCOPED_JSON" $'\e[97mFable '
assert_scoped contains     "c10-scoped-percent-rpg-hp"  "$FABLE_21" "rpg"   "$SCOPED_JSON" "79%"
assert_scoped contains     "c10-scoped-countdown"       "$FABLE_21" "rpg"   "$SCOPED_JSON" "↻4d1h"
assert_scoped contains     "c10-scoped-bloom"           "$FABLE_21" "bloom" "$SCOPED_JSON" "Fable 🌸"
assert_scoped contains     "c10-scoped-bloom-used-pct"  "$FABLE_21" "bloom" "$SCOPED_JSON" "21%"
assert_scoped not_contains "c10-scoped-no-cache"        ""          "rpg"   "$SCOPED_JSON" $'\e[97mFable '
assert_scoped not_contains "c10-scoped-expired-hidden" \
  "[{\"label\":\"Fable\",\"percent\":21,\"resets_at\":$SCOPED_PAST}]" "rpg" "$SCOPED_JSON" $'\e[97mFable '
assert_scoped contains     "c10-scoped-cooldown-rpg" \
  "[{\"label\":\"Fable\",\"percent\":100,\"resets_at\":$SCOPED_FUTURE}]" "rpg" "$SCOPED_JSON" "⏳4d1h"
assert_scoped contains     "c10-scoped-cooldown-bloom" \
  "[{\"label\":\"Fable\",\"percent\":100,\"resets_at\":$SCOPED_FUTURE}]" "bloom" "$SCOPED_JSON" "💤4d1h"
assert_scoped contains     "c10-scoped-two-rows" \
  "[{\"label\":\"Fable\",\"percent\":21,\"resets_at\":$SCOPED_FUTURE},{\"label\":\"Opus\",\"percent\":5,\"resets_at\":$SCOPED_FUTURE}]" \
  "rpg" "$SCOPED_JSON" $'\e[97mOpus '
assert_scoped not_contains "c10-scoped-bad-json-ignored" "not json" "rpg" "$SCOPED_JSON" $'\e[97mFable '
# Order: the scoped bar comes after the 7d bar
SCOPED_OUT=$(run_with_scoped "$FABLE_21" "rpg" "$SCOPED_JSON")
if printf '%s\n' "$SCOPED_OUT" | grep -qE '7d .*Fable '; then
  PASS=$((PASS + 1)); echo "PASS: c10-scoped-after-7d"
else
  FAIL=$((FAIL + 1)); FAILED_NAMES+=("c10-scoped-after-7d"); echo "FAIL: c10-scoped-after-7d"; echo "  Output: $SCOPED_OUT"
fi

# backdate_2m <file>: set mtime two minutes back. Portable: BSD touch (macOS)
# has no -d "2 minutes ago".
backdate_2m() { python3 -c 'import os,sys,time; t=time.time()-120; os.utime(sys.argv[1],(t,t))' "$1"; }

# --- hooks/fetch-usage.sh ---
# Fake curl + fake credentials; the hook must write only label/percent/resets_at,
# never the token, and must skip the network when the cache is fresh.
FETCH_HOOK="$SCRIPT_DIR/hooks/fetch-usage.sh"
USAGE_FIXTURE='{"five_hour":{"utilization":4.0},"seven_day":{"utilization":12.0},
 "limits":[
  {"kind":"session","group":"session","percent":4,"resets_at":"2026-09-07T10:40:00.252623+00:00","scope":null},
  {"kind":"weekly_all","group":"weekly","percent":12,"resets_at":"2026-09-11T13:00:00.252642+00:00","scope":null},
  {"kind":"weekly_scoped","group":"weekly","percent":21,"resets_at":"2026-09-11T13:00:00.252851+00:00",
   "scope":{"model":{"id":null,"display_name":"Fable"},"surface":null}}
 ]}'

# Fake macOS `security`: prints $FAKE_KEYCHAIN_JSON for the Claude Code
# service, else exits 44 (item not found). Every hook run below puts it on
# PATH so the suite never reads the real Keychain.
# fake_security <bin dir>
fake_security() {
  cat > "$1/security" <<'FAKE'
#!/bin/bash
[ "$1" = find-generic-password ] || exit 1
svc=""
while [ $# -gt 0 ]; do case "$1" in -s) svc="$2"; shift 2 ;; *) shift ;; esac; done
[ "$svc" = "Claude Code-credentials" ] && [ -n "${FAKE_KEYCHAIN_JSON:-}" ] || exit 44
printf '%s\n' "$FAKE_KEYCHAIN_JSON"
FAKE
  chmod +x "$1/security"
}

# run_fetch_hook <have_creds 0/1/keychain> <curl_exit> <prefill_cache_json or "">
# have_creds: 1 = credentials file, keychain = Keychain only, 0 = neither.
# Sets FH_STATUS, FH_CACHE (file content or "<none>"), FH_CURL_CALLED (0/1),
# FH_AUTH (Authorization header the fake curl received, or "<none>")
run_fetch_hook() {
  local have_creds=$1 curl_exit=$2 prefill=$3
  local tmp keychain_json=""
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/fetchusage.XXXXXX") || return 1
  mkdir -p "$tmp/bin" "$tmp/home/.claude/cache"
  fake_security "$tmp/bin"
  [ "$have_creds" = keychain ] && keychain_json='{"claudeAiOauth":{"accessToken":"sk-ant-oat01-KEYCHAINTOKEN"}}'
  cat > "$tmp/bin/curl" <<'FAKE'
#!/bin/bash
touch "$FAKE_CURL_MARKER"
out=""
while [ $# -gt 0 ]; do
  case "$1" in
    -H) case "$2" in @*) grep -i '^Authorization:' "${2#@}" > "$FAKE_CURL_MARKER" ;; esac; shift 2 ;;
    -o|--max-time) [ "$1" = -o ] && out="$2"; shift 2 ;;
    -*) shift ;;
    *)  shift ;;
  esac
done
[ "$FAKE_CURL_EXIT" = 0 ] || exit "$FAKE_CURL_EXIT"
if [ -n "$out" ]; then printf '%s\n' "$FAKE_USAGE_JSON" > "$out"; else printf '%s\n' "$FAKE_USAGE_JSON"; fi
FAKE
  chmod +x "$tmp/bin/curl"
  [ "$have_creds" = 1 ] && printf '{"claudeAiOauth":{"accessToken":"sk-ant-oat01-FAKETOKENXYZ","subscriptionType":"max"}}\n' > "$tmp/home/.claude/.credentials.json"
  [ -n "$prefill" ] && printf '%s\n' "$prefill" > "$tmp/home/.claude/cache/usage-limits.json"
  HOME="$tmp/home" PATH="$tmp/bin:$PATH" FAKE_CURL_MARKER="$tmp/curl.called" \
    FAKE_CURL_EXIT="$curl_exit" FAKE_USAGE_JSON="$USAGE_FIXTURE" FAKE_KEYCHAIN_JSON="$keychain_json" \
    bash "$FETCH_HOOK" >/dev/null 2>&1
  FH_STATUS=$?
  # the fetch is detached; give it a moment
  local i; for i in 1 2 3 4 5 6 7 8 9 10; do
    [ -f "$tmp/curl.called" ] || [ "$have_creds" = 0 ] && break; sleep 0.2
  done
  sleep 0.3
  FH_CURL_CALLED=0; [ -f "$tmp/curl.called" ] && FH_CURL_CALLED=1
  FH_AUTH="<none>"; [ -s "$tmp/curl.called" ] && FH_AUTH=$(cat "$tmp/curl.called")
  FH_CACHE="<none>"; [ -f "$tmp/home/.claude/cache/usage-limits.json" ] && FH_CACHE=$(cat "$tmp/home/.claude/cache/usage-limits.json")
  rm -rf "$tmp"
}

fh_check() {  # <name> <condition-exit-code>
  if [ "$2" = 0 ]; then PASS=$((PASS + 1)); echo "PASS: $1"
  else FAIL=$((FAIL + 1)); FAILED_NAMES+=("$1"); echo "FAIL: $1"; echo "  status=$FH_STATUS curl_called=$FH_CURL_CALLED cache=$FH_CACHE"; fi
}

run_fetch_hook 1 0 ""
fh_check "c10-hook-exit-zero" "$([ "$FH_STATUS" = 0 ]; echo $?)"
fh_check "c10-hook-writes-scoped-row" "$(printf '%s' "$FH_CACHE" | python3 -c '
import json,sys
rows=json.load(sys.stdin)
ok = rows==[{"label":"Fable","percent":21,"resets_at":1789131600}]
sys.exit(0 if ok else 1)' 2>/dev/null; echo $?)"
fh_check "c10-hook-never-writes-token" "$(printf '%s' "$FH_CACHE" | grep -q FAKETOKEN; [ $? = 1 ]; echo $?)"

run_fetch_hook 0 0 ""
fh_check "c10-hook-no-creds-skips" "$([ "$FH_STATUS" = 0 ] && [ "$FH_CURL_CALLED" = 0 ] && [ "$FH_CACHE" = "<none>" ]; echo $?)"

# macOS: no credentials file, token in the Keychain (C18)
run_fetch_hook keychain 0 ""
fh_check "c18-hook-keychain-fetches" "$([ "$FH_STATUS" = 0 ] && [ "$FH_CURL_CALLED" = 1 ] && printf '%s' "$FH_CACHE" | grep -q Fable; echo $?)"
fh_check "c18-hook-keychain-token-sent" "$(printf '%s' "$FH_AUTH" | grep -q 'Bearer sk-ant-oat01-KEYCHAINTOKEN'; echo $?)"
fh_check "c18-hook-keychain-never-writes-token" "$(printf '%s' "$FH_CACHE" | grep -q KEYCHAINTOKEN; [ $? = 1 ]; echo $?)"

run_fetch_hook 1 0 ""
fh_check "c18-hook-file-wins-over-keychain" "$(printf '%s' "$FH_AUTH" | grep -q 'Bearer sk-ant-oat01-FAKETOKENXYZ'; echo $?)"

run_fetch_hook 1 0 '[{"label":"Stale","percent":1,"resets_at":1}]'
fh_check "c10-hook-fresh-cache-skips-network" "$([ "$FH_CURL_CALLED" = 0 ] && printf '%s' "$FH_CACHE" | grep -q Stale; echo $?)"

# make the prefilled cache old enough (mtime 2 minutes ago) so the hook refetches
run_fetch_hook_old() {
  local curl_exit=$1
  local tmp
  tmp=$(mktemp -d "${TMPDIR:-/tmp}/fetchusage.XXXXXX") || return 1
  mkdir -p "$tmp/bin" "$tmp/home/.claude/cache"
  printf '#!/bin/bash\ntouch "$FAKE_CURL_MARKER"; exit %s\n' "$curl_exit" > "$tmp/bin/curl"; chmod +x "$tmp/bin/curl"
  fake_security "$tmp/bin"
  printf '{"claudeAiOauth":{"accessToken":"sk-ant-oat01-FAKETOKENXYZ"}}\n' > "$tmp/home/.claude/.credentials.json"
  printf '[{"label":"Old","percent":9,"resets_at":1}]\n' > "$tmp/home/.claude/cache/usage-limits.json"
  backdate_2m "$tmp/home/.claude/cache/usage-limits.json"
  HOME="$tmp/home" PATH="$tmp/bin:$PATH" FAKE_CURL_MARKER="$tmp/curl.called" bash "$FETCH_HOOK" >/dev/null 2>&1
  FH_STATUS=$?
  local i; for i in 1 2 3 4 5 6 7 8 9 10; do [ -f "$tmp/curl.called" ] && break; sleep 0.2; done
  sleep 0.3
  FH_CURL_CALLED=0; [ -f "$tmp/curl.called" ] && FH_CURL_CALLED=1
  FH_CACHE=$(cat "$tmp/home/.claude/cache/usage-limits.json" 2>/dev/null || echo "<none>")
  rm -rf "$tmp"
}
run_fetch_hook_old 22
fh_check "c10-hook-curl-failure-keeps-old-cache" "$([ "$FH_CURL_CALLED" = 1 ] && printf '%s' "$FH_CACHE" | grep -q Old; echo $?)"

# --- fetch-usage.sh throttle + failure backoff (C11) ---
# The usage endpoint rate-limits logins (Claude Code 2.1.284 added its own
# backoff), and Claude Code's /usage reads the same endpoint. The hook must
# throttle by attempt, not by successful write: ~/.claude/cache/usage-limits.next
# holds the epoch of the next allowed attempt (1 min after any attempt, 5 min
# after a failure).
# fh_env <curl_exit> <stamp content or "">: creds + 2-minute-old cache in $FH_TMP
fh_env() {
  local curl_exit=$1 stamp=$2
  FH_TMP=$(mktemp -d "${TMPDIR:-/tmp}/fetchusage.XXXXXX") || return 1
  mkdir -p "$FH_TMP/bin" "$FH_TMP/home/.claude/cache"
  cat > "$FH_TMP/bin/curl" <<'FAKE'
#!/bin/bash
touch "$FAKE_CURL_MARKER"
out=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o|-H|--max-time) [ "$1" = -o ] && out="$2"; shift 2 ;;
    *) shift ;;
  esac
done
[ "$FAKE_CURL_EXIT" = 0 ] || exit "$FAKE_CURL_EXIT"
[ -n "$out" ] && printf '%s\n' "$FAKE_USAGE_JSON" > "$out"
exit 0
FAKE
  chmod +x "$FH_TMP/bin/curl"
  FH_CURL_EXIT=$curl_exit
  fake_security "$FH_TMP/bin"
  printf '{"claudeAiOauth":{"accessToken":"sk-ant-oat01-FAKETOKENXYZ"}}\n' > "$FH_TMP/home/.claude/.credentials.json"
  printf '[{"label":"Old","percent":9,"resets_at":1}]\n' > "$FH_TMP/home/.claude/cache/usage-limits.json"
  backdate_2m "$FH_TMP/home/.claude/cache/usage-limits.json"
  [ -n "$stamp" ] && printf '%s\n' "$stamp" > "$FH_TMP/home/.claude/cache/usage-limits.next"
  return 0
}
# fh_invoke: run the hook once in $FH_TMP and wait for the detached fetch.
# Sets FH_CURL_CALLED (0/1) and FH_NEXT (stamp content or "<none>").
fh_invoke() {
  rm -f "$FH_TMP/curl.called"
  HOME="$FH_TMP/home" PATH="$FH_TMP/bin:$PATH" FAKE_CURL_MARKER="$FH_TMP/curl.called" \
    FAKE_CURL_EXIT="$FH_CURL_EXIT" FAKE_USAGE_JSON="$USAGE_FIXTURE" bash "$FETCH_HOOK" >/dev/null 2>&1
  FH_STATUS=$?
  local i; for i in 1 2 3 4 5 6 7 8 9 10; do [ -f "$FH_TMP/curl.called" ] && break; sleep 0.2; done
  sleep 0.4
  FH_CURL_CALLED=0; [ -f "$FH_TMP/curl.called" ] && FH_CURL_CALLED=1
  FH_NEXT=$(cat "$FH_TMP/home/.claude/cache/usage-limits.next" 2>/dev/null || echo "<none>")
  FH_CACHE=$(cat "$FH_TMP/home/.claude/cache/usage-limits.json" 2>/dev/null || echo "<none>")
}

# A failed fetch must not be retried on the very next Stop (the bug: the cache
# stayed stale, so every Stop in every session re-hit the endpoint).
fh_env 22 ""
fh_invoke; FH_FIRST_CALLED=$FH_CURL_CALLED; FH_FAIL_NEXT=$FH_NEXT; FH_NOW=$(date +%s)
fh_invoke
fh_check "c11-hook-failure-not-retried-next-stop" "$([ "$FH_FIRST_CALLED" = 1 ] && [ "$FH_CURL_CALLED" = 0 ]; echo $?)"
fh_check "c11-hook-failure-backs-off-minutes" "$(case "$FH_FAIL_NEXT" in (''|*[!0-9]*) echo 1 ;; (*) [ "$FH_FAIL_NEXT" -ge $((FH_NOW + 200)) ]; echo $? ;; esac)"
rm -rf "$FH_TMP"

# A successful fetch arms the normal one-minute throttle, not the long backoff.
fh_env 0 ""
fh_invoke; FH_NOW=$(date +%s)
fh_check "c11-hook-success-throttles-one-minute" "$(case "$FH_NEXT" in (''|*[!0-9]*) echo 1 ;; (*) [ "$FH_CURL_CALLED" = 1 ] && [ "$FH_NEXT" -gt "$FH_NOW" ] && [ "$FH_NEXT" -le $((FH_NOW + 90)) ]; echo $? ;; esac)"
fh_check "c11-hook-success-writes-cache" "$(printf '%s' "$FH_CACHE" | grep -q Fable; echo $?)"
rm -rf "$FH_TMP"

fh_env 0 "$(( $(date +%s) + 120 ))"
fh_invoke
fh_check "c11-hook-future-stamp-skips-network" "$([ "$FH_CURL_CALLED" = 0 ]; echo $?)"
rm -rf "$FH_TMP"

fh_env 0 "$(( $(date +%s) - 10 ))"
fh_invoke
fh_check "c11-hook-expired-stamp-refetches" "$([ "$FH_CURL_CALLED" = 1 ]; echo $?)"
rm -rf "$FH_TMP"

fh_env 0 "garbage"
fh_invoke
fh_check "c11-hook-garbage-stamp-refetches" "$([ "$FH_CURL_CALLED" = 1 ] && [ "$FH_STATUS" = 0 ]; echo $?)"
rm -rf "$FH_TMP"

# === Version consistency ===
# VERSION file and STATUSLINE_HP_VERSION in the script must stay in sync. Checks
# the invariant (they are equal and look like x.y.z) WITHOUT hardcoding a version,
# so the suite stays green across future bumps and only fails on real drift.
VERSION_FILE="$(cat "$SCRIPT_DIR/VERSION")"
SCRIPT_VERSION="$(grep -E '^STATUSLINE_HP_VERSION=' "$STATUSLINE" | sed -E 's/.*"([^"]+)".*/\1/')"
if [ "$VERSION_FILE" = "$SCRIPT_VERSION" ] && echo "$VERSION_FILE" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$'; then
  PASS=$((PASS + 1)); echo "PASS: version-consistency"
else
  FAIL=$((FAIL + 1)); FAILED_NAMES+=("version-consistency")
  echo "FAIL: version-consistency (VERSION=$VERSION_FILE SCRIPT=$SCRIPT_VERSION)"
fi

# --- Summary ---
echo ""
echo "Passed: $PASS"
echo "Failed: $FAIL"
if [ $FAIL -gt 0 ]; then
  echo "Failed tests: ${FAILED_NAMES[*]}"
  exit 1
fi
