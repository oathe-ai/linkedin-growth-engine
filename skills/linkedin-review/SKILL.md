---
name: linkedin-review
description: Walks the user through last week's published posts, captures engagement metrics manually (LinkedIn's consumer API no longer exposes post analytics — `r_member_social` is approved-only), updates learnings.db, surfaces top-3-of-all-time candidates for the voice samples `_BEST.md`, writes a 5-line synthesis to notes.md for the next drafting cycle, and at quarter boundaries asks the user about new peer creators the LLM has discovered. Use this skill whenever the user runs `/linkedin-growth:review-week`, on the Sunday 6pm scheduled job, or when the user asks "review the week" / "let's do weekly review".
---

# linkedin-review

Runs in <15 minutes weekly. Closes the learning loop by ingesting metrics the API can't give us.

## Inputs

- `${CLAUDE_PLUGIN_DATA}/linkedin-growth/learnings.db` — posts table, with rows from past week missing metrics
- `${CLAUDE_PLUGIN_DATA}/linkedin-growth/notes.md` — for appending synthesis
- `${CLAUDE_PLUGIN_DATA}/linkedin-growth/voice_samples/_BEST.md` — to update best-of list
- `${CLAUDE_PLUGIN_DATA}/linkedin-growth/sources.yaml` — to add new peers (quarterly)
- `${CLAUDE_PLUGIN_DATA}/linkedin-growth/trends/YYYY-W##.md` — the week's trends report (for feedback on misranking)

## Process

### Step 1 — Identify posts needing metrics

Query: `${CLAUDE_PLUGIN_ROOT}/scripts/query-learnings.sh posts_needing_metrics 7`

Returns posts published in the last 7 days that lack `metrics_24h_json` and are at least 24h old.

If empty, skip to Step 3.

### Step 2 — Capture metrics manually

For each post returned:

1. Show the user: `Post URL: <post_url>` and the first 200 chars of the text
2. Ask: "Paste the analytics from this post (impressions, reactions, comments, shares) — or just numbers separated by spaces, or skip"
3. Parse the response. Accept formats:
   - JSON: `{"impressions": 4200, "reactions": 87, "comments": 14, "shares": 3}`
   - Space-separated: `4200 87 14 3` (interpreted as impressions/reactions/comments/shares)
   - Skip: store `null` so we don't ask again next week (24h has passed)
4. Update `posts.metrics_24h_json` with the JSON-encoded result via SQL.
5. Ask: "1-line note on this post — what worked / what didn't / hypothesis":
6. Append the note to `posts.notes`.

After all posts processed, run a second pass for posts that are now ≥7 days old to capture `metrics_7d_json`. Same prompt format.

### Step 3 — Recompute aggregates

Run SQL to update derived tables:

```sql
-- topics_seen aggregates
UPDATE topics_seen
SET avg_engagement_7d = (
  SELECT AVG(CAST(json_extract(metrics_7d_json, '$.reactions') AS REAL) +
             CAST(json_extract(metrics_7d_json, '$.comments') AS REAL) * 2 +
             CAST(json_extract(metrics_7d_json, '$.shares') AS REAL) * 5)
  FROM posts
  WHERE posts.topic_family = topics_seen.topic_family
    AND posts.metrics_7d_json IS NOT NULL
);

-- hook_patterns scores
UPDATE hook_patterns
SET engagement_score_7d = (
  SELECT CAST(json_extract(p.metrics_7d_json, '$.reactions') AS REAL) +
         CAST(json_extract(p.metrics_7d_json, '$.comments') AS REAL) * 2 +
         CAST(json_extract(p.metrics_7d_json, '$.shares') AS REAL) * 5
  FROM posts p WHERE p.id = hook_patterns.post_id
)
WHERE hook_patterns.engagement_score_7d IS NULL
   OR hook_patterns.engagement_score_7d = 0;
```

### Step 4 — Surface top-of-all-time candidates

Query the top-3 posts of all time by `engagement_score_7d`. For each that is NOT already in `voice_samples/_BEST.md`, ask:

"This post ranked #N of all time (score: X). Add to your best-of list? It'll be used as a voice anchor for future drafts."

If yes, write the post text to `voice_samples/YYYY-MM-DD-slug.txt` and append a line to `_BEST.md`:

```
- YYYY-MM-DD: <one-line summary> [score: X]
```

### Step 5 — Capture per-draft persona-fit feedback (v0.2)

For each post published this week (whether captured in step 2 or already had metrics), AND for any drafts the user rejected before publishing, ask:

"Did this read like you? `Yes / Mostly / No`."

If `Mostly` or `No`: ask "What felt off? (1–2 sentences)" via free-text prompt.

Write the answer to the `persona_fit_notes` column on the corresponding `posts` row:

```sql
UPDATE posts SET persona_fit_notes = ? WHERE post_urn = ?;
```

For rejected drafts (which never reached `posts` because they weren't published), append a brief note to `notes.md` under this week's section: "Rejected draft '<topic>' — felt off because: <reason>". The `persona-refiner` reads notes.md and will incorporate.

If a published post already has `persona_fit_notes` (re-running review on same week), skip — don't overwrite without explicit confirmation.

### Step 6 — Write 5-line synthesis to notes.md

After all metrics + best-of updates, append to `notes.md`:

```
## Week of YYYY-MM-DD
- {{top performer of the week + why}}
- {{lowest performer of the week + why}}
- {{pattern observed across the week}}
- {{adjustment to try next week}}
- {{anything from trends/YYYY-W##.md you wished ranked differently}}
```

Generate these by reading the captured metrics and the user's per-post notes. Don't ask the user to type all 5; ask them to confirm/edit.

### Step 7 — Refine the persona (v0.2)

After the synthesis is written to notes.md, **dispatch the `linkedin-growth:persona-refiner` subagent** (use this exact namespaced name with the Agent tool — bare `persona-refiner` will fail). Source: `agents/persona-refiner.md`. Pass these inputs:

- `persona_path`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/persona.md`
- `notes_path`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/notes.md`
- `recent_drafts_dir`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/drafts/YYYY-W##/` (last week's directory)
- `recent_published_json`: JSON array assembled from `learnings.db` — for each row in `posts` published in the last 7 days, include `post_url`, `topic`, `topic_family`, `hook_pattern`, `text_first_200`, `metrics_24h_json` (parsed), `persona_fit_notes`, `notes`
- `current_iso_week`: e.g. `2026-W22`

The subagent returns a markdown block (`### YYYY-W## — <summary>` heading + 2–4 sentences, possibly with `**Possible upstream change:**` footer).

Show the block to the user via plain text + ask via AskUserQuestion (3 options):

- `Apply (append to persona.md and bump refinement_iterations)`
- `Skip this week (the signal isn't strong enough yet)`
- `Apply + handle upstream change` (only offer if the subagent's output included a `**Possible upstream change:**` line)

On Apply:
1. Append the block to `persona.md` under the existing `## Refinements` section
2. Update frontmatter: increment `refinement_iterations`, set `last_refined` to ISO8601 now
3. If `Apply + handle upstream change`: show the user the specific question the subagent posed and ask them to type the resolution (e.g., "Yes, lift the CTA restriction" or "No, keep as-is"). Apply their answer as a small surgical edit to the relevant persona section, with a brief change-log line at the top of the Refinements append: "`Upstream edit: <section name> — <one-line summary of change>.`"

On Skip: do nothing to persona.md (the refiner's block is discarded for this week).

### Step 8 — Trends-report feedback

Show the user the trends report from the past week and ask: "Anything in this week's trends you wished I'd ranked higher or lower?"

Append their answer to `notes.md` under the week's heading. After 4 weeks, we'll adjust the ranking weights manually.

### Step 9 — Quarterly: peer-creator discovery

If today is in the first week of a calendar quarter (Jan, Apr, Jul, Oct), additionally:

1. Read `voice-profile.md` and `growth-playbook.md`.
2. Generate 5 candidate peer creators via LLM call:
   "Given this user's voice profile and audience [...], suggest 5 LinkedIn-active creators worth tracking they may not already know. For each, give: (a) name, (b) why they fit, (c) the URL where they publish OUTSIDE LinkedIn (Substack, blog, X via Nitter, Bluesky, Mastodon, YouTube). Skip anyone without an external publishing footprint."
3. Show the 5 to the user. For each: keep / skip / "tell me more".
4. For accepted candidates, append to `sources.yaml.tier2.peers` with the external URL.

## What this skill does NOT do

- Does not call any LinkedIn API to fetch metrics (none exists for personal posts on the consumer surface).
- Does not navigate to linkedin.com via /chrome (compliance).
- Does not auto-modify ranking weights — surfaces feedback, user reviews in batch.

## Exit state

A clean weekly-review run leaves:
- 0 rows in `posts` with `ts < now-1d` and `metrics_24h_json IS NULL` (all captured or skipped)
- An updated paragraph in `notes.md`
- Possibly a longer `_BEST.md`
- Possibly new peers in `sources.yaml` (quarterly only)

The next Monday's batch draft reads this updated state.
