#!/usr/bin/env bash
# PreToolUse hook (macOS/Linux): block access to .env / .env.* files.
#
# hooks.json registers this script AND block-env-files.ps1 on every OS,
# because Claude Code has no per-OS hook selection. On Windows this script
# exits at once and the PowerShell script does the work. The decision logic
# lives in block-env-files.jq. Requires jq.

if [ "${OS:-}" = "Windows_NT" ] && [ -z "${HOOK_TEST_IGNORE_OS:-}" ]; then
  exit 0
fi

here="$(cd "$(dirname "$0")" && pwd)"

if ! command -v jq >/dev/null 2>&1; then
  # Fail closed: this is a secrets guard. Tell the user how to fix it.
  printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"env-blocker needs jq to check tool calls and it is not installed. Install jq (e.g. brew install jq / apt install jq) and restart Claude Code."}}'
  exit 0
fi

# Unreadable input: allow, as before (the hook must not wedge every tool).
jq -c -f "$here/block-env-files.jq" 2>/dev/null || true
exit 0