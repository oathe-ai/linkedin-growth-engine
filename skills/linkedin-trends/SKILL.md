---
name: linkedin-trends
description: Researches and ranks current content trends across the user's topic universe to inform LinkedIn post drafting. Pulls from RSS feeds (industry/news/arxiv per the user's sources.yaml), Hacker News top stories, Reddit weekly tops, GitHub trending, Product Hunt. Adds Tier-1 user-machine signal — iMessage chat.db for peer-shared LinkedIn URLs, Safari/Chrome history for what the user themselves read this week, browser bookmarks — gated on userConfig opt-ins. Adds Tier-2 peer-creator external footprints — Substack/Beehiiv RSS, Nitter RSS for X cross-posts, Bluesky API, Mastodon RSS, YouTube Data API. Writes a ranked weekly trends report to `${CLAUDE_PLUGIN_DATA}/linkedin-growth/trends/YYYY-W##.md`. Never navigates to linkedin.com. Use whenever the user runs `/linkedin-growth:trends`, asks "what's hot this week", or as the upstream step the Monday batch-draft job runs before invoking linkedin-post.
---

# linkedin-trends

Goal: produce one ranked trend report per week with enough signal to bias the drafter toward timely, relevant angles — without ever scraping linkedin.com.

## Inputs

- `${CLAUDE_PLUGIN_DATA}/linkedin-growth/sources.yaml` — configured by `/linkedin-growth:init`
- `${CLAUDE_PLUGIN_DATA}/linkedin-growth/growth-playbook.md` — for audience and topic mix
- userConfig flags: `enable_imessage_signal`, `enable_browser_history`, `enable_browser_bookmarks`
- userConfig paths: `safari_history_db_path`, `chrome_history_db_path`

## Process

Run all fetches in parallel where possible.

### Step 1 — Tier 0 (always on)

**Do NOT improvise curl loops — they fail silently.** Use the committed fetcher for HN + GitHub, firecrawl for everything else.

- **HN + GitHub** — one robust call per keyword cluster from `sources.yaml` (it isolates failures and returns JSON with a `summary`/`errors` block):
  ```
  bash ${CLAUDE_PLUGIN_ROOT}/scripts/fetch-signals.sh "<keyword cluster>" "<subs csv>" 7
  ```
  `hn[]` is sorted by points (traction), `github[]` by stars (what's blowing up). Run it for each of the user's main topic clusters.
- **RSS feeds**: fetch via firecrawl (`firecrawl scrape <rss_url>`) or `curl` + `xmlstarlet`. Keep items from last 7 days: title, link, summary, ts.
- **Reddit + Product Hunt + news**: via firecrawl (it bypasses the blocks that kill direct JSON/HTML fetches):
  ```
  firecrawl search "<topic>" --tbs qdr:w --sources news --limit 8 -o /tmp/lg-news.json
  firecrawl scrape "https://www.reddit.com/r/<sub>/top/?t=week" -o /tmp/lg-reddit.json
  ```
  Direct `reddit.com/*.json` now 403s for unauthenticated fetches — always go through firecrawl.

### Step 2 — Tier 1 (gated)

Only if the corresponding userConfig flag is true:

- **iMessage** (`enable_imessage_signal`): query `~/Library/Messages/chat.db` for messages in last 7 days containing `linkedin.com/posts/` or `linkedin.com/feed/update/`. SQL: `SELECT text, date, handle_id FROM message WHERE text LIKE '%linkedin.com/posts/%' AND date > [unix-7d];`. Extract URLs.
- **Safari history** (`enable_browser_history` + `safari_history_db_path`): query Safari's `History.db` for LinkedIn URLs in last 7 days. Rank by visit count + recency. (Safari does not track dwell time despite older docs; use visit_count.)
- **Chrome history** (`enable_browser_history` + `chrome_history_db_path`): query Chrome's `History` SQLite for LinkedIn URLs; rank by visit count + recency.
- **Browser bookmarks** (`enable_browser_bookmarks`): Safari bookmarks live in `~/Library/Safari/Bookmarks.plist`; Chrome bookmarks at `~/Library/Application Support/Google/Chrome/Default/Bookmarks` (JSON). Filter for `linkedin.com/posts/` URLs.

Store each found item in `learnings.db.peer_signal` with source field set accordingly.

Note: never write the LinkedIn URLs back out OR navigate to them via /chrome. The signal we extract is the URL itself + any context (who shared, what they said about it). That's enough for the drafter to know "this post got someone's attention."

### Step 3 — Tier 2 (always on)

For each peer creator in `sources.yaml.tier2.peers`:

- If `substack` or `blog` URL given: fetch RSS at `<url>/feed` or `<url>/rss`.
- If `x_handle` given: fetch Nitter RSS at `https://nitter.net/{handle}/rss` (fallback to other Nitter instances if main is down). Free, no auth.
- If `bluesky_handle` given: GET `https://public.api.bsky.app/xrpc/app.bsky.feed.getAuthorFeed?actor={handle}`. Free, no auth.
- If `mastodon_handle` given: every Mastodon account has built-in RSS at `https://{instance}/@{user}.rss`.
- If `youtube_channel_id` given: GET YouTube Data API v3 `playlistItems.list` for the channel's uploads playlist (requires user's YT API key if quota matters; default to `<10 calls/day` which fits free tier without a key for many endpoints — but if not, document the requirement).

Recent items from each peer (last 7 days) feed into the ranked list.

### Step 4 — Dedupe + rank

Each candidate signal item has: title, url, source, ts, optional engagement_count (HN/Reddit), peer_name (Tier 2).

Compute a score per item:
- **momentum** = recency_score × engagement_score (where available; default 0.5 if not)
- **user_fit** = topic_family_match_to_growth_playbook × 1.0 to 1.5 depending on weight
- **saturation_penalty** = 1.0 minus (count of items already in batch from same source / 5)
- **score** = momentum × user_fit × saturation_penalty

Group by topic_family. Take top 2 per family. Cap total at 15.

Bonus: if quarter-boundary, also dispatch a small LLM call to suggest 5 new peer creators given the user's voice/audience. Surface these as "candidate peers to add to sources.yaml" — the user confirms during `/review-week`.

### Step 5 — Write the report

Write to `${CLAUDE_PLUGIN_DATA}/linkedin-growth/trends/YYYY-W##.md` (overwriting any existing report for that ISO week). Format:

```markdown
# Trends — Week of YYYY-MM-DD

_Generated YYYY-MM-DDTHH:MM:SS by /linkedin-growth:trends. {{n_sources}} sources checked, {{n_candidates}} candidates ranked, {{n_kept}} retained._

## Top 10–15 ranked items

### 1. [Title] — topic_family
Source: {{source}} · {{ts}} · score {{score}}
Link: {{url}}
{{1-2 sentence summary}}
Suggested angles for {{user_name}}'s feed:
- {{angle 1}}
- {{angle 2}}

[... ranks 2 through N ...]

## Tier 1 user-machine signal (this week)

What you saved/read on LinkedIn this week:
- {{url}} — {{title}} ({{source: imessage|safari|chrome|bookmark}})

## Tier 2 peer-creator signal (this week)

- {{peer_name}} ({{platform}}): {{title}}  
  Link: {{url}}

## Quarterly peer-discovery candidates

(Only present at quarter boundaries.)

- {{candidate_name}} — why they fit: {{rationale}} — where to follow them: {{url}}
```

The drafter reads this file at the top of every `linkedin-post` invocation.

## What this skill MUST NOT do

- Never navigate to a `linkedin.com/*` URL via `/chrome`, `WebFetch`, or any browser tool.
- Never make authenticated requests to LinkedIn outside the bundled MCP server.
- Never write LinkedIn URLs back to a public feed or share them outside `${CLAUDE_PLUGIN_DATA}/linkedin-growth/`.

If a tool call would touch linkedin.com (for example, a user accidentally adds `linkedin.com/in/...` to their RSS list), refuse with an error and ask them to use a peer's external blog instead.

## References

- `references/ranking.md` — fuller treatment of the score formula
