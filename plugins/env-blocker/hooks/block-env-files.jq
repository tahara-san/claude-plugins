# Decision logic for the macOS/Linux half of env-blocker (run by
# block-env-files.sh). The Windows half is block-env-files.ps1. Keep the two
# in sync: tests/env-blocker.cases.json is run against both.
#
# Input: the PreToolUse hook payload. Output: a deny decision, or nothing.
# Matching is case-insensitive because macOS and Windows filesystems are.

def allowed: [".env.example", ".env.sample", ".env_example", ".env_sample"];
def is_allowed: ascii_downcase as $b | allowed | index($b) != null;
def leaf: split("/") | last // "" | split("\\") | last // "";
def blocked_name: . as $b
  | ($b != "") and ($b | is_allowed | not) and ($b | test("^\\.env(\\..+|_.+)?$"; "i"));

def suffix: " env-blocker plugin policy forbids access to .env and .env.* files. Allowed: .env.example, .env.sample, .env_example, .env_sample. Source files like env.ts / env.js / env.mjs are allowed.";
def deny($r): {hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: ($r + suffix)}};

def check_path($p):
  if ($p | leaf | blocked_name) then deny("Blocked env-file access: \($p).") else empty end;

def check_glob($p):
  ($p | leaf) as $b
  | if ($b | is_allowed) then empty
    elif ($b | ascii_downcase | startswith(".env")) then deny("Blocked glob targets env files: \($p).")
    else empty end;

# A ".env" token that is a real filename reference: not part of "app.env",
# ".envrc" or ".environment".
def check_shell($tool; $c):
  [ $c | scan("(?<![A-Za-z0-9_\\-])\\.env(?:\\.[A-Za-z0-9_\\-]+|_[A-Za-z0-9_\\-]+)?(?![A-Za-z0-9_\\-])"; "i")
    | select(is_allowed | not) ]
  | first // empty
  | deny("Blocked: \($tool) command references env file '\(.)'.");

(.tool_name // "") as $tool
| (.tool_input // {}) as $ti
| if   ($tool | IN("Read", "Edit", "Write", "MultiEdit")) then check_path($ti.file_path // "")
  elif $tool == "NotebookEdit" then check_path($ti.notebook_path // "")
  elif $tool == "Glob" then check_glob($ti.pattern // "")
  elif ($tool | IN("Bash", "PowerShell")) then check_shell($tool; $ti.command // "")
  else empty end