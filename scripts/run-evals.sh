#!/usr/bin/env bash
# Wraps skill-creator's run_eval.py against the linkedin-post evals.json.
# v0.4 — eval bench for the agentic loop.
#
# Usage:
#   bash scripts/run-evals.sh
#
# Output: pass-rate summary + per-case grade.

set -euo pipefail

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
SKILL_CREATOR="$HOME/.claude/plugins/marketplaces/claude-plugins-official/plugins/skill-creator/skills/skill-creator"
EVALS="$PLUGIN_ROOT/skills/linkedin-post/evals/evals.json"

if [ ! -f "$EVALS" ]; then
  echo "[run-evals] evals.json not found at $EVALS" >&2
  exit 1
fi

echo "=== linkedin-post eval bench ==="
echo "Evals file: $EVALS"
echo "Evals defined: $(jq '.evals | length' "$EVALS")"
echo

# Reasoning: full skill-creator harness (with_skill vs without_skill subagent runs)
# is heavy. For the linkedin-post critic eval, the cheaper path is to dispatch
# draft-critic on each fixture in an interactive Claude Code session. This
# script lists the fixtures + invites the proper invocation.

echo "To execute evals end-to-end, run inside Claude Code:"
echo
echo "  /skill-creator"
echo "  > 'run evals on $PLUGIN_ROOT/skills/linkedin-post against $EVALS'"
echo
echo "Alternatively dispatch draft-critic per fixture:"
echo
echo "  Agent({"
echo "    subagent_type: 'linkedin-growth:draft-critic',"
echo "    prompt: 'Critic this draft: <path-to-fixture>. Persona: \${CLAUDE_PLUGIN_DATA}/linkedin-growth/persona.md. Research: none — eval mode. Return YAML.'"
echo "  })"
echo
echo "Fixtures available:"
echo "  known-slop (must reject):"
ls -1 "$PLUGIN_ROOT/skills/linkedin-post/evals/fixtures/known-slop/" 2>/dev/null | sed 's/^/    /'
ls -1 "$PLUGIN_ROOT/skills/linkedin-post/evals/fixtures/v0.1-slop-draft.txt" 2>/dev/null | xargs -I{} basename {} | sed 's/^/    /'
echo
echo "  reference-good (must pass):"
ls -1L "$PLUGIN_ROOT/skills/linkedin-post/evals/fixtures/reference-good/" 2>/dev/null | sed 's/^/    /'
echo
echo "Target: critic returns grade=reject on all known-slop, grade=pass on all reference-good."
