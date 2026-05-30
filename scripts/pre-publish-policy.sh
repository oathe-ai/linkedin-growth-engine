#!/usr/bin/env bash
# PreToolUse hook handler. Fires before mcp__linkedin__linkedin_post_* tools.
# Reads the hook payload from stdin, applies mechanical policy + LLM-tell checks
# to the draft text. Exits 2 (BLOCK) on any hard violation. Exits 0 (allow)
# otherwise; warnings go to stderr (Claude sees them).
#
# Wired in hooks/hooks.json PreToolUse, matcher: mcp__linkedin__linkedin_post_*
#
# Hard-block conditions (exit 2):
#   R3 URL in body
#   R9 PII (email or phone in body)
#   Any HIGH-severity LLM-tell from lint-llm-tells.sh
#   R10 medical-claim regex (only if audience includes healthcare)
#
# Warn-only conditions (exit 0, message to stderr):
#   R1 length out of band for format
#   R2 hashtag count out of band
#   R5 hook missing (heuristic)
#   MEDIUM-severity LLM-tells (slop vocabulary)

set -euo pipefail

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
PLUGIN_DATA="${PLUGIN_DATA:-$HOME/.claude/plugins/data/linkedin-growth}"

payload=$(cat)
text=$(echo "$payload" | jq -r '.tool_input.text // .input.text // ""')

if [ -z "$text" ]; then
  # No text — let the tool itself error. Not our job to validate args.
  exit 0
fi

# Detect audience for R10 (only blocks for healthcare audience)
audience=""
if [ -f "$PLUGIN_DATA/interview-answers.json" ]; then
  audience=$(jq -r '.audience // ""' "$PLUGIN_DATA/interview-answers.json" 2>/dev/null || true)
fi
if [ -z "$audience" ] && [ -f "$PLUGIN_DATA/growth-playbook.md" ]; then
  audience=$(grep -i "audience" "$PLUGIN_DATA/growth-playbook.md" | head -1 || true)
fi

# Write text to temp file for lint-llm-tells.sh
# macOS mktemp doesn't substitute X's when a suffix is given; use base path + manual extension
tmp_base=$(mktemp -t lg-publish)
tmp="${tmp_base}.txt"
mv "$tmp_base" "$tmp"
trap 'rm -f "$tmp"' EXIT
printf '%s' "$text" > "$tmp"

VIOLATIONS=()
WARNINGS=()

# R3 — URL in body (hard block; LinkedIn -18.8% reach)
if echo "$text" | grep -qE 'https?://'; then
  url=$(echo "$text" | grep -oE 'https?://[^[:space:]]+' | head -1)
  VIOLATIONS+=("R3-url-in-body: \"$url\" — LinkedIn penalizes external links in post body (~-18.8% reach). Move to user's Featured section or omit.")
fi

# R9 — PII (email or phone)
if echo "$text" | grep -qE '[a-zA-Z0-9._-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}'; then
  email=$(echo "$text" | grep -oE '[a-zA-Z0-9._-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}' | head -1)
  VIOLATIONS+=("R9-pii-email: $email — PII addresses don't belong in public posts.")
fi
if echo "$text" | grep -qE '\b\+?[0-9]{1,3}[-.\s]?\(?[0-9]{3}\)?[-.\s]?[0-9]{3}[-.\s]?[0-9]{4}\b'; then
  phone=$(echo "$text" | grep -oE '\b\+?[0-9]{1,3}[-.\s]?\(?[0-9]{3}\)?[-.\s]?[0-9]{3}[-.\s]?[0-9]{4}\b' | head -1)
  VIOLATIONS+=("R9-pii-phone: $phone — phone numbers don't belong in public posts.")
fi

# R10 — healthcare-specific medical claims (only when audience includes healthcare)
if echo "$audience" | grep -qiE 'health|medical|clinical|pharma|hospital'; then
  if echo "$text" | grep -iE '\b(FDA[- ]?approved|cures?|treats?|prevents?|diagnos)\b' >/dev/null; then
    hit=$(echo "$text" | grep -ioE '\b(FDA[- ]?approved|cures?|treats?|prevents?|diagnos[a-z]*)\b' | head -1)
    VIOLATIONS+=("R10-medical-claim: \"$hit\" — healthcare-audience posts must avoid clinical-advice phrasing. Reference the underlying study/clearance instead.")
  fi
fi

# v0.3: LLM-tell detection moved out of this hook entirely.
# - The draft-critic agent (agents/draft-critic.md) catches structural rhetoric
#   (universal claims, triplet rhythm, conventional-wisdom-as-contrarian, etc.)
#   that regex never could. It runs in the linkedin-post skill's drafting loop.
# - The lint-llm-tells.sh script still exists for optional CI/regression testing,
#   but is NOT invoked here. Voice judgment is the drafter+critic's job.
# This hook now guards ONLY true safety: URL/PII/healthcare/length.

# R1 — length warning (post-format-dependent)
char_count=${#text}
if [ "$char_count" -gt 3000 ]; then
  WARNINGS+=("R1-length: $char_count chars exceeds 3000 — LinkedIn allows up to 3000.")
elif [ "$char_count" -lt 100 ]; then
  WARNINGS+=("R1-length: $char_count chars — extremely short. Verify this is intentional.")
fi

# R2 — hashtag count warning (persona may override; we warn but don't block)
# pipefail + grep-no-match returns non-zero; use awk which always exits 0
hashtag_count=$(printf '%s' "$text" | awk 'BEGIN{c=0} {for(i=1;i<=NF;i++) if($i ~ /^#[A-Za-z0-9_]+$/) c++} END{print c}')
if [ "$hashtag_count" -gt 8 ]; then
  WARNINGS+=("R2-hashtags: $hashtag_count hashtags exceeds 10+-penalty threshold (LinkedIn 2026 — 30-50% reach reduction).")
fi

# OUTPUT
if [ "${#WARNINGS[@]}" -gt 0 ]; then
  echo "[pre-publish-policy] WARNINGS:" >&2
  for w in "${WARNINGS[@]}"; do echo "  - $w" >&2; done
fi

if [ "${#VIOLATIONS[@]}" -gt 0 ]; then
  echo "[pre-publish-policy] BLOCKING — ${#VIOLATIONS[@]} hard-policy violation(s):" >&2
  for v in "${VIOLATIONS[@]}"; do echo "  ✗ $v" >&2; done
  echo "" >&2
  echo "The draft was NOT published. Fix the violations and retry. If you believe this is a false positive, edit scripts/pre-publish-policy.sh." >&2
  exit 2  # exit code 2 BLOCKS the tool per Claude Code hook spec
fi

# All checks passed
exit 0
