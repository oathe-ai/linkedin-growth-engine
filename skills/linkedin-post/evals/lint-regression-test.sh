#!/usr/bin/env bash
# Regression test for scripts/lint-llm-tells.sh and scripts/pre-publish-policy.sh.
# Run from anywhere; uses absolute paths.
# Asserts:
#   - The v0.1 LLM-slop fixture triggers ≥3 high-severity lint hits AND pre-publish-policy exits 2
#   - Every source post in test-fixtures/voice-samples/{cuban,welsh,flanagan,acosta}/ has 0 high-severity lint hits
#   - Pre-publish-policy returns 0 (or 2 with R3-url only) for every source post — no false positives
#
# Usage: bash skills/linkedin-post/evals/lint-regression-test.sh
# Exit: 0 if all assertions pass, 1 if any fail

set -u
# don't set -e — we want to run all assertions

PR=/Users/shezmalik/Projects/linkedin-growth-engine
LINT="$PR/scripts/lint-llm-tells.sh"
POLICY="$PR/scripts/pre-publish-policy.sh"
FIXTURES="$PR/test-fixtures/voice-samples"
SLOP_FIXTURE="$PR/skills/linkedin-post/evals/fixtures/v0.1-slop-draft.txt"

# Set up slop fixture (committed)
mkdir -p "$(dirname "$SLOP_FIXTURE")"
cat > "$SLOP_FIXTURE" <<'EOF'
Most enterprise "AI assurance" programs change zero failure modes.

I've watched a few of these now. The pattern is identical: 6-month SOC2-for-AI engagement, $250k of consulting time, a 40-page attestation report.

The audit measured none of the things that actually break LLM deployments in production.

Attestation theater asks: governance committee, model card, deprecation policy. Real assurance asks: what happens when an attacker controls the input, the retrieved doc, or the tool output.

Both produce certificates. Only one produces safety.

If you're a CISO buying AI governance, the diagnostic is one question: show me the eval that would fail if the model changed underneath us next Tuesday.

The boring teams already shipped that eval. The expensive ones shipped a binder.

#AIGovernance #AISecurity
EOF

n_assert=0
n_pass=0
n_fail=0
fail_msgs=()

assert() {
  local name="$1" condition="$2" detail="${3:-}"
  n_assert=$((n_assert+1))
  if eval "$condition"; then
    n_pass=$((n_pass+1))
    echo "  PASS  $name"
  else
    n_fail=$((n_fail+1))
    echo "  FAIL  $name  $detail"
    fail_msgs+=("$name: $detail")
  fi
}

echo "=== ASSERTION SET 1: slop fixture must trigger ==="
slop_high=$("$LINT" "$SLOP_FIXTURE" | python3 -c "import json,sys; print(json.load(sys.stdin)['summary']['high'])")
assert "lint catches ≥3 high-severity patterns in slop fixture" "[ \"$slop_high\" -ge 3 ]" "got $slop_high high-severity hits"

policy_payload=$(python3 -c "import json; print(json.dumps({'tool_name':'mcp__linkedin__linkedin_post_text','tool_input':{'text':open('$SLOP_FIXTURE').read()}}))")
echo "$policy_payload" | "$POLICY" >/dev/null 2>&1
policy_exit=$?
assert "pre-publish-policy exits 2 (BLOCK) on slop fixture" "[ \"$policy_exit\" -eq 2 ]" "got exit code $policy_exit"

echo
echo "=== ASSERTION SET 2: source corpus — 0 high-severity hits, 0 unexpected blocks ==="
n_posts=0; n_lint_clean=0; n_lint_dirty=0
for f in "$FIXTURES"/*/[0-9]*.txt; do
  n_posts=$((n_posts+1))
  high=$("$LINT" "$f" | python3 -c "import json,sys; print(json.load(sys.stdin)['summary']['high'])")
  if [ "$high" -eq 0 ]; then
    n_lint_clean=$((n_lint_clean+1))
  else
    n_lint_dirty=$((n_lint_dirty+1))
    echo "  FALSE POSITIVE (lint): $f had $high high-severity hits"
  fi
done
assert "lint has 0 false positives across $n_posts source posts" "[ \"$n_lint_dirty\" -eq 0 ]" "$n_lint_dirty posts had hits"

n_policy_pass=0; n_policy_block_url=0; n_policy_block_other=0
for f in "$FIXTURES"/*/[0-9]*.txt; do
  payload=$(python3 -c "import json; print(json.dumps({'tool_name':'mcp__linkedin__linkedin_post_text','tool_input':{'text':open('$f').read()}}))")
  result=$(echo "$payload" | "$POLICY" 2>&1); ec=$?
  if [ "$ec" -eq 0 ]; then
    n_policy_pass=$((n_policy_pass+1))
  elif echo "$result" | grep -q "R3-url-in-body"; then
    # R3 blocks are EXPECTED if the source post genuinely has a URL
    n_policy_block_url=$((n_policy_block_url+1))
  else
    n_policy_block_other=$((n_policy_block_other+1))
    echo "  UNEXPECTED POLICY BLOCK: $f"
    echo "$result" | head -5 | sed 's/^/      /'
  fi
done
assert "pre-publish-policy has 0 unexpected blocks (R3-url is OK; that means the source post genuinely has a URL)" "[ \"$n_policy_block_other\" -eq 0 ]" "$n_policy_block_other posts had unexpected blocks"

echo
echo "=== SUMMARY ==="
echo "Assertions:  $n_assert  |  Pass: $n_pass  |  Fail: $n_fail"
echo "Source corpus: $n_posts posts | lint-clean: $n_lint_clean | policy-pass: $n_policy_pass | policy-block-R3: $n_policy_block_url | policy-block-other: $n_policy_block_other"

if [ "$n_fail" -gt 0 ]; then
  echo
  echo "FAILED ASSERTIONS:"
  for m in "${fail_msgs[@]}"; do echo "  - $m"; done
  exit 1
fi
echo
echo "✓ ALL PASS"
exit 0
