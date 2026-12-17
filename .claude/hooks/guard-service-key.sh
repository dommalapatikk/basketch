#!/bin/bash
# PreToolUse (Write|Edit): CLAUDE.md "Do NOT put SUPABASE_SERVICE_ROLE_KEY in frontend code. It grants full write access."
# Blocks any write to web-next/ whose new text mentions the service-role key (added 2026-12-17). Exit 2 = block.
INPUT=$(cat)
FILE=$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // empty')
case "$FILE" in */web-next/*) ;; *) exit 0 ;; esac
TEXT=$(printf '%s' "$INPUT" | jq -r '[.tool_input.content, .tool_input.new_string, (.tool_input.edits // [] | map(.new_string))[]] | map(select(. != null)) | join("\n")')
if printf '%s' "$TEXT" | grep -qE 'SUPABASE_SERVICE_ROLE_KEY|service_role'; then
  echo "Blocked by .claude/hooks/guard-service-key.sh: the Supabase service-role key must never reach frontend code (web-next/). It grants full write access; the frontend reads with the anon key under RLS (CLAUDE.md, Common Pitfalls)." >&2
  exit 2
fi
exit 0
