#!/usr/bin/env bash
# Runs tests/*.cases.json against the macOS/Linux (bash + jq) half of each
# hook. The Windows half is covered by tests/run-tests.ps1 with the same cases.
# Usage: tests/run-tests.sh   (needs bash and jq; also runs on Windows via
# Git Bash or WSL, since HOOK_TEST_IGNORE_OS turns off the Windows guard)

set -u
here="$(cd "$(dirname "$0")" && pwd)"
root="$(dirname "$here")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOOK_TEST_IGNORE_OS=1

command -v jq >/dev/null 2>&1 || { echo "jq is required"; exit 2; }

total=0; failed=0
verdict() {
  if [ -z "$1" ]; then echo allow; return; fi
  printf '%s' "$1" | jq -r '.hookSpecificOutput.permissionDecision // .decision // "unknown"'
}
check() { # name expect output exitcode
  total=$((total + 1))
  got="$(verdict "$3")"
  if [ "$got" = "$2" ] && [ "$4" -eq 0 ]; then echo "  ok    $1"
  else failed=$((failed + 1)); echo "  FAIL  $1 (expected $2, got $got, exit $4)"; fi
}

echo "env-blocker (block-env-files.sh)"
script="$root/plugins/env-blocker/hooks/block-env-files.sh"
n="$(jq length "$here/env-blocker.cases.json")"
for i in $(seq 0 $((n - 1))); do
  name="$(jq -r ".[$i].name" "$here/env-blocker.cases.json")"
  expect="$(jq -r ".[$i].expect" "$here/env-blocker.cases.json")"
  out="$(jq -c ".[$i].input" "$here/env-blocker.cases.json" | bash "$script")"; code=$?
  check "$name" "$expect" "$out" "$code"
done

echo "planner (check-out-of-scope-issues.sh)"
script="$root/plugins/planner/hooks/check-out-of-scope-issues.sh"
cases="$here/planner.cases.json"
n="$(jq length "$cases")"
for i in $(seq 0 $((n - 1))); do
  name="$(jq -r ".[$i].name" "$cases")"
  expect="$(jq -r ".[$i].expect" "$cases")"
  tp="$tmp/transcript-$i.jsonl"
  if [ "$(jq -r ".[$i].transcript == null" "$cases")" = "true" ]; then
    payload="$(jq -c ".[$i] | {hook_event_name: \"Stop\", stop_hook_active: (.stop_hook_active // false)}" "$cases")"
  else
    jq -r ".[$i].transcript[] | if type == \"string\" then . else tojson end" "$cases" > "$tp"
    payload="$(jq -c --arg tp "$tp" ".[$i] | {hook_event_name: \"Stop\", stop_hook_active: (.stop_hook_active // false), transcript_path: \$tp}" "$cases")"
  fi
  out="$(printf '%s' "$payload" | bash "$script")"; code=$?
  check "$name" "$expect" "$out" "$code"
done

echo
echo "$((total - failed))/$total passed"
[ "$failed" -eq 0 ]