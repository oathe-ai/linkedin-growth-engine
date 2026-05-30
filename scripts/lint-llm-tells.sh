#!/usr/bin/env bash
# Mechanical scan for LLM-tell patterns in draft text.
# Usage: lint-llm-tells.sh <file>
# Output: JSON to stdout — { "file": "...", "patterns": [{"id":"antithesis","severity":"high","line":N,"extract":"..."}], "summary": {"high":N,"medium":N,"low":N,"total":N} }
# Exit: 0 always (this is a linter, not a gate; caller decides what to do with hits)
#
# Patterns derived empirically from the v0.1 LLM-slop draft + cross-checked against
# 77 source posts from 4 creators (test-fixtures/voice-samples/{cuban,welsh,flanagan,acosta}).
# Goal: zero false positives across the source corpus, true positives on the v0.1 draft.

set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo '{"error":"usage: lint-llm-tells.sh <file>"}' >&2
  exit 1
fi

FILE="$1"
if [ ! -f "$FILE" ]; then
  echo "{\"error\":\"file not found: $FILE\"}" >&2
  exit 1
fi

python3 - "$FILE" <<'PY'
import sys, re, json
file_path = sys.argv[1]

# Strip markdown frontmatter (if present), scan only body
with open(file_path) as f:
    raw = f.read()
if raw.startswith("---\n"):
    parts = raw.split("---\n", 2)
    body = parts[2] if len(parts) >= 3 else raw
else:
    body = raw

hits = []

def add(pid, sev, pat, search_in=None, case_sensitive=False):
    target = search_in if search_in is not None else body
    offset = 0 if search_in is None else body.find(search_in)
    flags = re.S if case_sensitive else (re.S | re.I)
    for m in re.finditer(pat, target, flags):
        line = body.count('\n', 0, m.start() + offset) + 1
        extract = m.group(0).replace('\n', ' ').strip()
        if len(extract) > 160:
            extract = extract[:160] + '...'
        hits.append({"id": pid, "severity": sev, "line": line, "extract": extract})

# === HIGH severity: zero hits across the 77-post source corpus ===

# 1. Antithesis frame: "<1-4 word subject> asks: ... . <1-4 word subject> asks: ..."
add("antithesis-frame", "high",
    r"\b(?:\w+\s+){1,4}asks:.{5,200}?\.\s+(?:\w+\s+){1,4}asks:.{5,200}?\.")

# 2. Parallel-clause closer: "Both X. Only one Y."
add("parallel-clause-closer", "high",
    r"\bBoth\b[^.\n]{10,80}\.\s+Only one [^.\n]{10,80}\.")

# 3. Categorical-zero opener (start of paragraph)
add("categorical-zero-opener", "high",
    r"(?:^|\n\n)\s*Most\s+\w+[^.\n]{0,80}(?:zero|none|never|no)\s+\w+")

# 4. Fake-day hypothetical
add("fake-day-hypothetical", "high",
    r"\bnext\s+(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b")

# 5. Aphoristic closer near end of post: "The X verb-clause. The Y verb-clause."
# Case-sensitive: capital "The" only (avoids mid-sentence "the" false positives).
# Both halves must follow a sentence-end (./!/?) — no mid-paragraph matches.
tail = body[-400:] if len(body) > 400 else body
add("aphoristic-closer", "high",
    r"(?:^|(?<=[.!?])\s+)The\s+\w+\s+\w+[^.!?\n]{5,80}\.\s+The\s+\w+\s+\w+[^.!?\n]{5,80}\.",
    search_in=tail, case_sensitive=True)

# === MEDIUM severity: slop vocabulary (per eval-rules-2026.md R6) ===
SLOP_WORDS = [
    ("slop-delve",          r"\bdelv(?:e|ing|ed)\b"),
    ("slop-tapestry",       r"\btapestr(?:y|ies)\b"),
    ("slop-leverage-verb",  r"\bleverag(?:e|ing|ed)\b"),
    ("slop-seamless",       r"\bseamless(?:ly)?\b"),
    ("slop-todays-world",   r"\bin today'?s\s+\w+\s+(?:world|landscape)"),
    ("slop-evolving",       r"\bever[- ]evolving landscape\b"),
    ("slop-navigate-complexities", r"\bnavigate the complexit(?:y|ies)\b"),
    ("slop-synergies",      r"\bsynerg(?:y|ies|istic)\b"),
    ("slop-empower",        r"\bempower(?:ing|ed|s)?\b"),
    ("slop-holistic",       r"\bholistic approach\b"),
    ("slop-revolutionize",  r"\brevolutioniz(?:e|ing|ed|ation|ary)\b"),
    ("slop-game-changer",   r"\bgame[- ]chang(?:er|ing|ed)\b"),
    ("slop-thought-leader", r"\bthought leader(?:ship)?\b"),
    ("slop-end-of-day",     r"\bat the end of the day\b"),
    ("slop-moving-forward", r"\bmoving forward\b(?=,)"),
    ("slop-dive-deep",      r"\bdive (?:deep|in)\b"),
    ("slop-unlock",         r"\bunlock\s+(?:your|the)\b"),
]
for pid, pat in SLOP_WORDS:
    add(pid, "medium", pat)

# 6. Three-clause balanced sentences (em-dash or semicolon, >2 per body)
THREE_CLAUSE = r"[A-Z][^.!?\n]{20,}?[—;][^.!?\n]{8,}?[—;][^.!?\n]{8,}?[.!?]"
matches = list(re.finditer(THREE_CLAUSE, body))
if len(matches) > 2:
    for m in matches:
        line = body.count('\n', 0, m.start()) + 1
        ex = m.group(0).replace('\n', ' ').strip()
        if len(ex) > 160: ex = ex[:160] + '...'
        hits.append({"id": "three-clause-balanced", "severity": "medium", "line": line, "extract": ex})

# === LOW severity: vague first-person ===
add("vague-first-person", "low",
    r"\bI'?ve (?:watched|seen|noticed|observed|been)\s+(?:a few|several|many|some|lots of|countless|plenty of)\b")

# Dedupe by (id, line)
seen = set()
deduped = []
for h in hits:
    key = (h["id"], h["line"])
    if key in seen: continue
    seen.add(key); deduped.append(h)
hits = deduped

summary = {
    "high":   sum(1 for h in hits if h["severity"] == "high"),
    "medium": sum(1 for h in hits if h["severity"] == "medium"),
    "low":    sum(1 for h in hits if h["severity"] == "low"),
    "total":  len(hits),
}
print(json.dumps({"file": file_path, "patterns": hits, "summary": summary}, indent=2))
PY
