#!/bin/bash
# Stop hook for the builder agent (wired in .claude/agents/builder.md frontmatter; added 2026-12-17).
# Turns "tests pass and it type-checks" from a claim into a check: when the builder tries to finish, run the
# test suite and type check of every package folder it changed (uncommitted + untracked files). If one fails,
# exit 2 so the builder must keep working; the failing output is fed back to it.
# - Loop guard: if the builder is already continuing because of this hook (stop_hook_active), let it stop, so an
#   unfixable failure cannot trap it. It has then been told once, and code-reviewer still checks.
# - A folder without node_modules cannot be checked here: tell the PM instead of blocking.
# - Python (migros/ocr.py) is left to CI (ci.yml test-python).

INPUT=$(cat)
ACTIVE=$(printf '%s' "$INPUT" | jq -r '.stop_hook_active // false')
CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // empty')
[ "$ACTIVE" = "true" ] && exit 0

ROOT=$(git -C "${CWD:-$CLAUDE_PROJECT_DIR}" rev-parse --show-toplevel 2>/dev/null) || exit 0
CHANGED=$( { git -C "$ROOT" diff --name-only HEAD; git -C "$ROOT" ls-files --others --exclude-standard; } 2>/dev/null | sort -u)
[ -z "$CHANGED" ] && exit 0

FAILED=""
SKIPPED=""
run() { # folder, label, command...
  local dir="$1" label="$2"; shift 2
  local out
  out=$(cd "$ROOT/$dir" && "$@" 2>&1)
  if [ $? -ne 0 ]; then
    FAILED="$FAILED
--- $dir: $label FAILED ---
$(printf '%s\n' "$out" | tail -40)"
  fi
}

for dir in pipeline web-next shared; do
  printf '%s\n' "$CHANGED" | grep -q "^$dir/" || continue
  if [ ! -d "$ROOT/$dir/node_modules" ]; then
    SKIPPED="$SKIPPED $dir"
    continue
  fi
  case "$dir" in
    pipeline) run pipeline "npm test" npm test
              run pipeline "tsc --noEmit" ./node_modules/.bin/tsc --noEmit -p tsconfig.json ;;
    web-next) run web-next "npm test" npm test
              run web-next "tsc --noEmit" ./node_modules/.bin/tsc --noEmit -p tsconfig.json ;;
    shared)   run shared "vitest run" npx vitest run ;;
  esac
done

if [ -n "$FAILED" ]; then
  printf 'builder-verify (.claude/hooks/builder-verify.sh): you changed files in these folders and their checks fail. Fix them before finishing, or explain in your report why they cannot pass.%s\n' "$FAILED" >&2
  exit 2
fi
if [ -n "$SKIPPED" ]; then
  printf '{"systemMessage":"builder-verify: could not run tests for%s (no node_modules; run npm install there). The builder finished unchecked."}\n' "$SKIPPED"
fi
exit 0
