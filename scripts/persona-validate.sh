#!/usr/bin/env bash
# Mechanical persona.md validator. Called from /linkedin-init Phase 3 step 9.
# Checks: frontmatter shape, required sections present in order, 2nd-person
# prose heuristic, length sanity, no slop-blocklist hits in prescriptive sections.
#
# Usage: persona-validate.sh <persona.md path>
# Exit: 0 = pass, 1 = fail (details to stderr as JSON)

set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo '{"error":"usage: persona-validate.sh <persona.md>"}' >&2
  exit 2
fi

FILE="$1"
if [ ! -f "$FILE" ]; then
  echo "{\"error\":\"file not found: $FILE\"}" >&2
  exit 2
fi

python3 - "$FILE" <<'PY'
import sys, re, json, os
path = sys.argv[1]
raw = open(path).read()
issues = []

# Split frontmatter from body
if not raw.startswith("---\n"):
    issues.append({"severity": "fail", "id": "no-frontmatter", "msg": "persona.md must start with --- YAML frontmatter"})
    body = raw; frontmatter = ""
else:
    parts = raw.split("---\n", 2)
    if len(parts) < 3:
        issues.append({"severity": "fail", "id": "malformed-frontmatter", "msg": "frontmatter block isn't closed"})
        frontmatter = ""; body = raw
    else:
        frontmatter = parts[1]
        body = parts[2]

# === Frontmatter checks ===
required_fm = ["generated_at", "provenance", "refinement_iterations", "last_refined"]
for key in required_fm:
    if not re.search(rf"^{re.escape(key)}\s*:", frontmatter, re.M):
        issues.append({"severity": "fail", "id": f"missing-frontmatter-{key}", "msg": f"frontmatter missing required key: {key}"})

# Provenance must be one of: user-own | peer-blend | mixed
m = re.search(r"^provenance\s*:\s*(\S+)", frontmatter, re.M)
if m and m.group(1) not in ("user-own", "peer-blend", "mixed"):
    issues.append({"severity": "fail", "id": "invalid-provenance", "msg": f"provenance must be one of user-own|peer-blend|mixed, got: {m.group(1)}"})

# refinement_iterations must be an integer >= -1 (-1 sentinel = provisional)
m = re.search(r"^refinement_iterations\s*:\s*(\S+)", frontmatter, re.M)
if m:
    try:
        int(m.group(1))
    except ValueError:
        issues.append({"severity": "fail", "id": "invalid-refinement-iterations", "msg": f"refinement_iterations must be an integer, got: {m.group(1)}"})

# === Required body sections, in order ===
# v0.4: 4-section persona. The "11 voice failures" section is the operational
# core — replaces v0.3's "Six rules" with a deterministic named-failure taxonomy.
# We accept either the v0.3 (Six rules) or v0.4 (11 voice failures) section title
# during the transition.
REQUIRED_SECTIONS_v04 = [
    "# You",
    "## 11 voice failures you catch and rewrite",
    "## What you sound like",
    "## Three of your own posts",
]
REQUIRED_SECTIONS_v03 = [
    "# You",
    "## Six rules you follow when writing",
    "## What you sound like",
    "## Three of your own posts",
]
# Detect which version this persona was generated under
if "## 11 voice failures" in raw:
    REQUIRED_SECTIONS = REQUIRED_SECTIONS_v04
    persona_version = "v0.4"
else:
    REQUIRED_SECTIONS = REQUIRED_SECTIONS_v03
    persona_version = "v0.3"
last_pos = -1
for section in REQUIRED_SECTIONS:
    pos = body.find(section)
    if pos < 0:
        issues.append({"severity": "fail", "id": f"missing-section-{section.lstrip('#').strip().lower().replace(' ', '-')[:40]}",
                       "msg": f"required section missing: '{section}'"})
    elif pos < last_pos:
        issues.append({"severity": "warn", "id": f"out-of-order-section",
                       "msg": f"section '{section}' appears before earlier-required sections (wrong order)"})
    else:
        last_pos = pos

# === Length sanity ===
line_count = body.count("\n")
if line_count < 30:
    issues.append({"severity": "warn", "id": "too-short", "msg": f"persona body is {line_count} lines — likely missing detail or sections"})
elif line_count > 600:
    issues.append({"severity": "warn", "id": "too-long", "msg": f"persona body is {line_count} lines — drafter loads this every invocation; consider trimming"})

# === 2nd-person prose heuristic ===
# Count 3rd-person references in prescriptive sections.
# v0.3: sections are "# You", "## Six rules...", "## What you sound like".
# Skip "## Three of your own posts" — sample captions may reference 3rd-party patterns.
prescriptive_start = body.find("# You")
prescriptive_end = body.find("## Three of your own posts")
if prescriptive_end < 0:
    prescriptive_end = len(body)
if prescriptive_start >= 0 and prescriptive_end > prescriptive_start:
    prescriptive = body[prescriptive_start:prescriptive_end]
    third_person_hits = len(re.findall(r"\b(the user|the writer|they (?:are|do|write|notice|avoid))\b", prescriptive, re.I))
    if third_person_hits > 2:
        issues.append({"severity": "fail", "id": "third-person-prose",
                       "msg": f"prescriptive sections contain {third_person_hits} 3rd-person references ('the user', 'they do'). Persona must be 2nd-person ('you do')."})

# === Six Rules / 11 Voice Failures check ===
# v0.3: "## Six rules" needs ≥5 numbered rules
# v0.4: "## 11 voice failures" needs ≥10 enumerated failures (bold-numbered like "**1. ...**")
rules_section_title = "## 11 voice failures" if persona_version == "v0.4" else "## Six rules you follow"
rules_start = body.find(rules_section_title)
if rules_start >= 0:
    next_section = body.find("\n## ", rules_start + len(rules_section_title))
    rules_region = body[rules_start:next_section if next_section > 0 else len(body)]
    if persona_version == "v0.4":
        # v0.4 uses "**1. <name>**" bold-numbered format
        rule_count = len(re.findall(r"^\*\*\d+\.\s", rules_region, re.M))
        min_required = 10
    else:
        rule_count = len(re.findall(r"^\s*\d+\.\s", rules_region, re.M))
        min_required = 5
    if rule_count < min_required:
        issues.append({"severity": "fail", "id": "thin-rules-section",
                       "msg": f"'{rules_section_title}' has only {rule_count} rules. Need at least {min_required} for this persona version ({persona_version})."})

# === v0.4: multi-creator synthesis check ===
# If peer_blend_members has >=2 entries, the "Three of your own posts" section
# must cite >=2 distinct creators (caught the v0.3 failure where Welsh dominated).
if persona_version == "v0.4":
    # Extract peer_blend_members from frontmatter
    members_match = re.search(r"^peer_blend_members:\s*\[([^\]]+)\]", frontmatter, re.M)
    if members_match:
        members = [m.strip().strip('"').strip("'") for m in members_match.group(1).split(",") if m.strip()]
        if len(members) >= 2:
            posts_section_start = body.find("## Three of your own posts")
            if posts_section_start >= 0:
                posts_region = body[posts_section_start:]
                # Count how many of the listed members are cited (case-insensitive)
                cited = [m for m in members if re.search(rf"\b{re.escape(m)}\b", posts_region, re.I)]
                if len(cited) < 2:
                    issues.append({"severity": "fail", "id": "single-creator-synthesis",
                                   "msg": f"peer_blend_members lists {len(members)} creators {members} but 'Three of your own posts' only cites {len(cited)} ({cited}). v0.4 requires ≥2 distinct creators cited when peer-blend has multiple sources (this catches the v0.3 failure where Welsh dominated the persona)."})

            # === v0.5: synthesis_trace SCHEMA check (presence only — authenticity is judge-prompt territory) ===
            # When peer_blend_members ≥ 2, frontmatter must have synthesis_trace
            # with per_creator_signature listing each member, blend_decisions,
            # why_this_synthesis, drafted_11_failures_in_my_own_voice.
            # We check SCHEMA only — does the field exist? — never content quality.
            # Authenticity of the trace is judged later by reading drafts that
            # USED this persona; that's empirical, not regex.
            if not re.search(r"^synthesis_trace\s*:", frontmatter, re.M):
                issues.append({"severity": "fail", "id": "missing-synthesis-trace",
                               "msg": f"v0.5: peer_blend_members has {len(members)} creators but frontmatter lacks 'synthesis_trace' block. Required keys: per_creator_signature, blend_decisions, why_this_synthesis, drafted_11_failures_in_my_own_voice."})
            else:
                # Check required sub-keys exist
                trace_required = ["per_creator_signature", "blend_decisions", "why_this_synthesis", "drafted_11_failures_in_my_own_voice"]
                for key in trace_required:
                    if not re.search(rf"^\s+{re.escape(key)}\s*:", frontmatter, re.M):
                        issues.append({"severity": "fail", "id": f"synthesis-trace-missing-{key}",
                                       "msg": f"v0.5: synthesis_trace exists but is missing required key '{key}'."})

                # Check per_creator_signature lists each member of peer_blend_members
                pcs_match = re.search(r"^\s+per_creator_signature\s*:\s*\n((?:\s{4,}.*\n)+)", frontmatter, re.M)
                if pcs_match:
                    pcs_block = pcs_match.group(1)
                    missing = [m for m in members if not re.search(rf"^\s+{re.escape(m)}\s*:", pcs_block, re.M | re.I)]
                    if missing:
                        issues.append({"severity": "fail", "id": "synthesis-trace-missing-creator",
                                       "msg": f"v0.5: synthesis_trace.per_creator_signature is missing entries for: {missing}. Each peer_blend_members entry must have a one-line signature."})

# === No slop in the prescriptive body ===
# In v0.3 the Six Rules section LISTS slop patterns as banned — that's fine.
# But the "# You" bio and "## What you sound like" sections should be clean.
SLOP = [r"\bdelv(?:e|ing|ed)\b", r"\btapestr(?:y|ies)\b", r"\bleverag(?:e|ing|ed)\b",
        r"\bseamless(?:ly)?\b", r"\brevolutioniz", r"\bgame[- ]chang"]
# Check "# You" + "## What you sound like" regions
for section_start, section_label in [("# You", "bio"), ("## What you sound like", "voice signature")]:
    s = body.find(section_start)
    if s < 0: continue
    # Find next section
    e = body.find("\n## ", s + len(section_start))
    if e < 0: e = body.find("\n# ", s + len(section_start))
    if e < 0: e = len(body)
    region = body[s:e]
    for pat in SLOP:
        if re.search(pat, region, re.I):
            issues.append({"severity": "fail", "id": f"slop-in-{section_label}",
                           "msg": f"slop pattern /{pat}/ found in persona '{section_label}' section. The persona is teaching the drafter to use slop."})

# === Empty/placeholder check: # You block must have substance ===
m = re.search(r"# You\n+(.+?)(?=\n## )", body, re.S)
if m:
    bio = m.group(1).strip()
    word_count = len(re.findall(r"\w+", bio))
    if word_count < 40:
        issues.append({"severity": "fail", "id": "thin-bio",
                       "msg": f"'# You' block has only {word_count} words. The bio needs concrete stake — role, what you've seen, what frustrates you. Generic professional prose fails embodiment."})

# === OUTPUT ===
fails = [i for i in issues if i["severity"] == "fail"]
warns = [i for i in issues if i["severity"] == "warn"]
report = {
    "file": path,
    "grade": "fail" if fails else ("warn" if warns else "pass"),
    "fails": fails,
    "warns": warns,
    "summary": f"{len(fails)} fail(s), {len(warns)} warn(s)"
}

print(json.dumps(report, indent=2), file=sys.stderr)
sys.exit(1 if fails else 0)
PY
