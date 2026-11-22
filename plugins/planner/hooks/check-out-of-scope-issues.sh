#!/usr/bin/env bash
# Stop hook (macOS/Linux): remind the agent to log out-of-scope issues.
#
# hooks.json registers this script AND check-out-of-scope-issues.ps1 on every
# OS, because Claude Code has no per-OS hook selection. On Windows this
# script exits at once and the PowerShell script does the work. The decision
# logic lives in check-out-of-scope-issues.jq and the message in
# check-out-of-scope-issues.reason.txt. Requires jq; without it the reminder
# is skipped (it is a soft reminder, not a guard).

if [ "${OS:-}" = "Windows_NT" ] && [ -z "${HOOK_TEST_IGNORE_OS:-}" ]; then
  exit 0
fi

here="$(cd "$(dirname "$0")" && pwd)"
command -v jq >/dev/null 2>&1 || exit 0

payload="$(cat)"

# Loop guard: skip if we were already invoked in response to a previous block.
active="$(printf '%s' "$payload" | jq -r '.stop_hook_active // false' 2>/dev/null)" || exit 0
[ "$active" = "true" ] && exit 0

transcript="$(printf '%s' "$payload" | jq -r '.transcript_path // empty' 2>/dev/null)" || exit 0
{ [ -n "$transcript" ] && [ -r "$transcript" ]; } || exit 0

reason="$(cat "$here/check-out-of-scope-issues.reason.txt")" || exit 0

# Lines that are not valid JSON are skipped, as before.
jq -R 'fromjson? // empty' "$transcript" 2>/dev/null \
  | jq -c -s --arg reason "$reason" -f "$here/check-out-of-scope-issues.jq" 2>/dev/null \
  || true
exit 0