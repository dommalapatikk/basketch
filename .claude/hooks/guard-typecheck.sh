#!/bin/bash
# PreToolUse (Bash): turns two CLAUDE.md "Testing Commands" rules into a hard stop (added 2026-12-17).
#  1. `npx tsc` from the repo root runs an unrelated npm package (no root node_modules) and "verifies nothing".
#  2. Piping tsc through tail/head/grep keeps the pipe's exit status, not tsc's, so a red type-check reads green.
# Exit 2 = block the call; stderr goes back to Claude as the reason. Everything else passes untouched.
INPUT=$(cat)
CMD=$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty')
CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // empty')
printf '%s' "$CMD" | grep -qE '(^|[[:space:];&|/])tsc([[:space:]]|$)' || exit 0

# Rule 1: npx tsc with no cd into a package folder, from a folder with no local tsc (repo root, docs/, a worktree root).
if printf '%s' "$CMD" | grep -qE 'npx[[:space:]]+tsc'; then
  if ! printf '%s' "$CMD" | grep -qE 'cd[[:space:]]+[^;&|]*(pipeline|web-next|shared)'; then
    if [ ! -x "$CWD/node_modules/.bin/tsc" ]; then
      echo "Blocked by .claude/hooks/guard-typecheck.sh: 'npx tsc' from the repo root runs an unrelated package and verifies nothing (CLAUDE.md, Testing Commands). Use: cd pipeline && ./node_modules/.bin/tsc --noEmit -p tsconfig.json (same for web-next)." >&2
      exit 2
    fi
  fi
fi

# Rule 2: tsc piped into another command without PIPESTATUS / pipefail.
if printf '%s' "$CMD" | grep -qE 'tsc[^|]*\|[^|]' && ! printf '%s' "$CMD" | grep -qE 'PIPESTATUS|pipefail'; then
  echo "Blocked by .claude/hooks/guard-typecheck.sh: piping tsc hides its exit code (CLAUDE.md, Testing Commands). Run it unpiped, or add 'set -o pipefail' / check \${PIPESTATUS[0]}." >&2
  exit 2
fi
exit 0
