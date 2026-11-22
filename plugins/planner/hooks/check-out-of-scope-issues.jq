# Decision logic for the macOS/Linux half of the planner Stop hook (run by
# check-out-of-scope-issues.sh). The Windows half is
# check-out-of-scope-issues.ps1. Keep the two in sync:
# tests/planner.cases.json is run against both.
#
# Input: the transcript as an array of entries; $reason is passed with --arg.
# Output: a block decision, or nothing. Soft-blocks the Stop when the current
# assistant turn mentions issue-like keywords and wrote no file under
# tasks/out-of-scope-issues/.

# A real user message delimits the current turn. Synthetic user entries that
# carry tool_result objects are tool output, not turn boundaries.
def is_real_user:
  .type == "user"
  and (((.message // {}).content) as $c
       | ($c | type) == "string"
         or (($c | type) == "array" and any($c[]; type == "object" and .type == "text")));

def current_turn:
  reverse
  | (map(is_real_user) | index(true)) as $i
  | (if $i == null then . else .[:$i] end)
  | reverse;

. as $entries
| ($entries | current_turn | map(select(.type == "assistant") | ((.message // {}).content // []))) as $contents
| ([ $contents[]
     | if type == "string" then .
       elif type == "array" then .[] | select(type == "object" and .type == "text") | .text | strings
       else empty end ] | join("\n")) as $text
| ([ $contents[] | arrays | .[]
     | select(type == "object" and .type == "tool_use" and (.name == "Write" or .name == "Edit"))
     | (.input // {}).file_path | strings ]) as $paths
| if ($text | test("(pre-existing|out[- ]of[- ]scope|follow-up|no-op|\\bskipped\\b|code smell)"; "i")) | not then empty
  elif any($paths[]; gsub("\\\\"; "/") | ascii_downcase | contains("tasks/out-of-scope-issues/")) then empty
  else {decision: "block", reason: $reason} end