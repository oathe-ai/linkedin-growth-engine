#!/usr/bin/env bash
# fetch-signals.sh — robust free-source live-signal fetcher.
#
# Replaces fragile improvised curl loops. One tested script the trends skill
# and topic-researcher both call. Pulls HN + Reddit + GitHub for a query,
# emits clean JSON. Every source is isolated: one failing never kills the rest.
#
# Usage:
#   fetch-signals.sh "<query>" [subreddits_csv] [days]
#   fetch-signals.sh "enterprise AI agents" "artificial,ExperiencedDevs" 14
#
# Output: JSON to stdout. Exit 0 always (partial results are fine).

set -uo pipefail   # NOT -e: a failing source must not abort the script

QUERY="${1:-}"
SUBS="${2:-artificial,ExperiencedDevs,recruiting}"
DAYS="${3:-14}"

if [ -z "$QUERY" ]; then
  echo '{"error":"usage: fetch-signals.sh <query> [subreddits_csv] [days]"}' >&2
  exit 2
fi

QUERY="$QUERY" SUBS="$SUBS" DAYS="$DAYS" python3 <<'PY'
import os, json, urllib.request, urllib.parse, time

QUERY = os.environ["QUERY"]
SUBS = [s.strip() for s in os.environ["SUBS"].split(",") if s.strip()]
DAYS = int(os.environ["DAYS"])
since = int(time.time()) - DAYS * 86400
UA = "linkedin-growth-research/1.0 (+https://github.com/shez/linkedin-growth)"

out = {"query": QUERY, "since_days": DAYS, "hn": [], "reddit": [], "github": [], "errors": {}}

def get(url, timeout=20):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8", "replace"))

# ---- Hacker News (Algolia: searchable, has points, sortable) ----
try:
    q = urllib.parse.quote(QUERY)
    url = f"http://hn.algolia.com/api/v1/search?query={q}&tags=story&numericFilters=created_at_i>{since}&hitsPerPage=15"
    data = get(url)
    hits = sorted(data.get("hits", []), key=lambda h: h.get("points") or 0, reverse=True)
    for h in hits[:10]:
        out["hn"].append({
            "title": h.get("title"),
            "url": h.get("url") or f"https://news.ycombinator.com/item?id={h.get('objectID')}",
            "points": h.get("points"),
            "comments": h.get("num_comments"),
            "date": h.get("created_at"),
        })
except Exception as e:
    out["errors"]["hn"] = f"{type(e).__name__}: {e}"

# ---- GitHub (free search, no auth; UA required) ----
try:
    # created in the window, sorted by stars = what's blowing up
    from datetime import datetime, timezone, timedelta
    d = (datetime.now(timezone.utc) - timedelta(days=DAYS)).strftime("%Y-%m-%d")
    q = urllib.parse.quote(f"{QUERY} created:>{d}")
    url = f"https://api.github.com/search/repositories?q={q}&sort=stars&order=desc&per_page=8"
    data = get(url)
    for it in data.get("items", [])[:8]:
        out["github"].append({
            "name": it.get("full_name"),
            "url": it.get("html_url"),
            "stars": it.get("stargazers_count"),
            "desc": it.get("description"),
            "created": it.get("created_at"),
        })
except Exception as e:
    out["errors"]["github"] = f"{type(e).__name__}: {e}"

# ---- Reddit (free JSON; UA required or 429) ----
for sub in SUBS:
    try:
        url = f"https://www.reddit.com/r/{sub}/top.json?t=week&limit=8"
        data = get(url)
        for c in data.get("data", {}).get("children", []):
            d = c.get("data", {})
            out["reddit"].append({
                "subreddit": sub,
                "title": d.get("title"),
                "url": "https://reddit.com" + (d.get("permalink") or ""),
                "ups": d.get("ups"),
                "comments": d.get("num_comments"),
            })
    except Exception as e:
        out["errors"].setdefault("reddit", {})[sub] = f"{type(e).__name__}: {e}"

# rank reddit by ups, keep top 10 across subs
out["reddit"] = sorted(out["reddit"], key=lambda r: r.get("ups") or 0, reverse=True)[:10]

out["summary"] = {
    "hn_count": len(out["hn"]),
    "github_count": len(out["github"]),
    "reddit_count": len(out["reddit"]),
    "sources_failed": list(out["errors"].keys()),
}
print(json.dumps(out, indent=2))
PY
