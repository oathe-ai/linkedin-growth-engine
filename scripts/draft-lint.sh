#!/usr/bin/env bash
# draft-lint.sh — DETERMINISTIC enumeration layer for the draft-critic.
#
# This is NOT a judge and NOT a gate. It mechanically ENUMERATES every tell in a
# draft body so the critic can't miss one, then the critic ADJUDICATES each
# (warranted vs slop) with judgment. Mechanical completeness + LLM nuance.
#
# Reliability rationale: across v0.1–v0.5 the critic kept eyeballing the body and
# under-counting "the" cosplay, em-dashes, long sentences, triplets. A judge that
# scans misses things. A grep that enumerates does not. So we grep first, judge second.
#
# Usage:  draft-lint.sh <draft_path>
# Output: JSON to stdout. Exit 0 always (enumeration, not a gate).
#
# The critic reads this JSON as Step 0, then adjudicates each enumerated item.

set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo '{"error":"usage: draft-lint.sh <draft_path>"}' >&2
  exit 2
fi

FILE="$1"
if [ ! -f "$FILE" ]; then
  echo "{\"error\":\"file not found: $FILE\"}" >&2
  exit 2
fi

python3 - "$FILE" <<'PY'
import sys, re, json

path = sys.argv[1]
raw = open(path, encoding="utf-8").read()

# Strip YAML frontmatter so we lint the BODY only (the trace lives in frontmatter).
if raw.startswith("---\n"):
    parts = raw.split("---\n", 2)
    body = parts[2] if len(parts) >= 3 else raw
else:
    body = raw

# Drop hashtag line(s) from body-prose analysis but count them.
lines = body.splitlines()
hashtag_lines = [l for l in lines if l.strip().startswith("#")]
hashtags = re.findall(r"#\w+", " ".join(hashtag_lines))
prose = "\n".join(l for l in lines if not l.strip().startswith("#")).strip()

# ---- 1. Every "the [noun]" with line context (the reliability centerpiece) ----
the_hits = []
for i, line in enumerate(prose.splitlines(), 1):
    for m in re.finditer(r"\b[Tt]he\s+([A-Za-z][A-Za-z'\-]*)", line):
        the_hits.append({
            "line": i,
            "phrase": m.group(0),
            "noun": m.group(1).lower(),
            "context": line.strip()[:120],
        })

# ---- 2. Em-dashes (— and standalone --) ----
em_dashes = []
for i, line in enumerate(prose.splitlines(), 1):
    for m in re.finditer(r"\s—\s|\s--\s|—", line):
        em_dashes.append({"line": i, "context": line.strip()[:120]})

# ---- 3. Sentence length + clause-stack flags ----
# crude sentence split on . ! ? followed by space/newline
sentences = re.split(r"(?<=[.!?])\s+", prose.replace("\n", " "))
sentences = [s.strip() for s in sentences if s.strip()]
long_sentences = []
for s in sentences:
    wc = len(s.split())
    # count clause-stack signals: commas, prepositions, relative pronouns, em-dashes
    preps = len(re.findall(r"\b(at|in|for|with|of|on|to|from|by|into|where|when|that|which|who)\b", s, re.I))
    commas = s.count(",")
    if wc > 28 or (preps >= 4 and wc > 18):
        long_sentences.append({"words": wc, "preps": preps, "commas": commas, "text": s[:180]})

# ---- 4. Parallel-structure / triplet candidates (consecutive short sentences w/ same opener) ----
triplet_flags = []
openers = [(s.split()[0].lower() if s.split() else "") for s in sentences]
for i in range(len(openers) - 2):
    if openers[i] and openers[i] == openers[i+1] == openers[i+2]:
        triplet_flags.append({"opener": openers[i], "sentences": sentences[i:i+3]})

# ---- 5. Counts ----
char_count = len(prose)
word_count = len(prose.split())
sentence_count = len(sentences)
avg_words = round(word_count / sentence_count, 1) if sentence_count else 0

# Distinct generic-the nouns (collapsed) for quick scan
from collections import Counter
the_noun_counts = Counter(h["noun"] for h in the_hits)

report = {
    "file": path,
    "counts": {
        "char_count": char_count,
        "word_count": word_count,
        "sentence_count": sentence_count,
        "avg_words_per_sentence": avg_words,
        "the_total": len(the_hits),
        "the_distinct_nouns": len(the_noun_counts),
        "em_dash_count": len(em_dashes),
        "long_sentence_count": len(long_sentences),
        "triplet_flag_count": len(triplet_flags),
        "hashtag_count": len(hashtags),
    },
    "the_sweep": the_hits,                 # critic adjudicates EACH of these
    "the_noun_frequency": dict(the_noun_counts.most_common()),
    "em_dashes": em_dashes,
    "long_sentences": long_sentences,
    "triplet_flags": triplet_flags,
    "hashtags": hashtags,
    "notes": "Enumeration only. The critic adjudicates each the_sweep item (warranted vs rewrite-toward-personal), each long_sentence (split?), each triplet_flag (substantive parallelism vs empty rhythm). Mechanical completeness; judgment stays with the critic.",
}

print(json.dumps(report, indent=2))
PY
