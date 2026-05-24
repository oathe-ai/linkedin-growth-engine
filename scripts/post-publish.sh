#!/usr/bin/env bash
# PostToolUse hook: fires after any linkedin MCP publish tool succeeds.
# Reads tool input + output JSON from stdin, inserts a row into learnings.db.
# Per spec §9.

set -euo pipefail

PLUGIN_DATA="${PLUGIN_DATA:-$HOME/.claude/plugins/data/linkedin-growth}"
DB="$PLUGIN_DATA/learnings.db"

if [ ! -f "$DB" ]; then
  echo "[post-publish] learnings.db not found at $DB — skipping log" >&2
  exit 0
fi

payload=$(cat)

# Tool name (e.g. mcp__linkedin__linkedin_post_text)
tool_name=$(echo "$payload" | jq -r '.tool_name // .toolName // ""')

# Inputs (the args we passed)
text=$(echo "$payload" | jq -r '.tool_input.text // .input.text // ""')
topic=$(echo "$payload" | jq -r '.tool_input.topic // .input.topic // ""')
topic_family=$(echo "$payload" | jq -r '.tool_input.topic_family // .input.topic_family // ""')
hashtags=$(echo "$payload" | jq -c '.tool_input.hashtags // .input.hashtags // []')
draft_id=$(echo "$payload" | jq -r '.tool_input.draft_id // .input.draft_id // ""')
eval_results=$(echo "$payload" | jq -c '.tool_input.eval_results // .input.eval_results // null')

# Outputs (from LinkedIn API)
post_urn=$(echo "$payload" | jq -r '.tool_result.post_urn // .result.post_urn // .tool_output.post_urn // ""')
post_url=$(echo "$payload" | jq -r '.tool_result.post_url // .result.post_url // .tool_output.post_url // ""')

# Format derived from tool name
case "$tool_name" in
  *linkedin_post_text)        format="text" ;;
  *linkedin_post_image)       format="single_image" ;;
  *linkedin_post_multi_image) format="multi_image" ;;
  *) format="text" ;;
esac

# Derived fields
char_count=${#text}
hook_first_200=$(echo "$text" | head -c 200)

# Heuristic hook pattern labels (cheap, transparent)
hook_pattern="other"
if echo "$hook_first_200" | grep -qE '^[[:space:]]*[0-9]+'; then
  hook_pattern="number-opener"
elif echo "$hook_first_200" | grep -qE '\?'; then
  hook_pattern="question-opener"
elif echo "$hook_first_200" | grep -qiE '^(unpopular|hot take|controversial|nobody|everyone is wrong|here.s why)'; then
  hook_pattern="contrarian"
elif echo "$hook_first_200" | grep -qiE '^(i |my |when i |after )'; then
  hook_pattern="personal-story"
fi

ts=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

# Escape single quotes for SQL (basic — these strings shouldn't contain attacker-controlled data; user is the operator)
sql_escape() { printf '%s' "$1" | sed "s/'/''/g"; }

sqlite3 "$DB" <<SQL
INSERT INTO posts (ts, topic, topic_family, format, text, char_count, hook_first_200, hook_pattern, hashtags, post_urn, post_url, draft_id, eval_results_json)
VALUES (
  '$ts',
  '$(sql_escape "$topic")',
  '$(sql_escape "$topic_family")',
  '$format',
  '$(sql_escape "$text")',
  $char_count,
  '$(sql_escape "$hook_first_200")',
  '$hook_pattern',
  '$(sql_escape "$hashtags")',
  $([ -n "$post_urn" ] && echo "'$(sql_escape "$post_urn")'" || echo "NULL"),
  $([ -n "$post_url" ] && echo "'$(sql_escape "$post_url")'" || echo "NULL"),
  $([ -n "$draft_id" ] && echo "'$(sql_escape "$draft_id")'" || echo "NULL"),
  $([ "$eval_results" != "null" ] && echo "'$(sql_escape "$eval_results")'" || echo "NULL")
);

INSERT INTO hook_patterns (pattern_label, post_id)
VALUES ('$hook_pattern', last_insert_rowid());

INSERT INTO topics_seen (topic_family, last_posted, post_count)
VALUES ('$(sql_escape "$topic_family")', '$ts', 1)
ON CONFLICT(topic_family) DO UPDATE SET
  last_posted = '$ts',
  post_count = post_count + 1,
  updated_at = datetime('now');
SQL

echo "[post-publish] logged: $tool_name → $post_url"
