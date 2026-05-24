---
name: linkedin-post
description: Drafts LinkedIn posts in the user's voice, runs the eval-rules gate on every draft, asks the user for approval, and publishes via the bundled linkedin MCP server. Operates in two modes — weekly batch (auto-triggered by the Monday scheduled job, drafts 3–5 posts for the upcoming week across the user's topic mix and saves them to drafts/) and ad-hoc (a single draft on demand). Use this skill whenever the user says "draft a post", "write a LinkedIn post", "post about X", invokes `/linkedin-growth:post`, runs `/linkedin-growth:post --weekly-batch`, or when the Monday scheduled job fires.
---

# linkedin-post

Two entry points share most of the pipeline.

## Mode A — weekly batch

Trigger: `/linkedin-growth:post --weekly-batch`, or the Monday 8am scheduled job (the schedule was registered during `/linkedin-growth:init`).

1. Read context. Each file from `${CLAUDE_PLUGIN_DATA}/linkedin-growth/`:
   - `voice-profile.md`
   - `growth-playbook.md` (topic mix, cadence N, format priority, banned topics, sign-off)
   - `eval-rules.md`
   - The current week's `trends/YYYY-W##.md` (if older than 7 days, run `/linkedin-growth:trends` first)
   - `notes.md`
   - `topics.md` (the running queue)
   - Top 5 posts from `voice_samples/_BEST.md`
2. Query `learnings.db` via `${CLAUDE_PLUGIN_ROOT}/scripts/query-learnings.sh`:
   - `top_hooks_by_topic_family <each_family_in_mix> 5`
   - `recent_posts 10`
   - `format_performance`
   - `topic_mix_last_n_weeks 4`
3. Choose N topics where N = cadence from growth-playbook (3, 4, or 5):
   - Balance per topic-mix weights, biased by recency (under-posted families first)
   - Half from `topics.md` queue, half from `trends/YYYY-W##.md`, blend
   - Skip any topic that violates R8 (originality vs last 14 days)
4. For each topic, choose format (text / single_image / multi_image / poll):
   - Default from growth-playbook format-priority
   - If `format_performance` shows a clear winner for this topic family, override
5. Generate one draft per topic. For multi-image and single-image drafts, invoke `linkedin-image` for the asset(s).
6. Apply the eval gate per draft. For each rule in `eval-rules.md`, run its check. If any rule fails, regenerate up to 2× with the failure in the prompt. After 3 attempts that still fail, mark the draft `FAILED` and continue to the next topic (so the batch isn't blocked by one stubborn topic).
7. Save passing drafts to `${CLAUDE_PLUGIN_DATA}/linkedin-growth/drafts/YYYY-W##/NN-slug.md` with frontmatter:

```yaml
---
topic: "..."
topic_family: "..."
format: "text"
hook_pattern: "specific-number"
eval_results:
  passed: true
  rules: [{ id: R1, passed: true }, ...]
generated_at: "2026-05-23T08:12:00Z"
draft_id: "2026-W21-01-healthcare-ehr"
---

[body text]

#hashtag1 #hashtag2 #hashtag3
```

8. Output a summary message to the user: "Drafted N posts for this week. Review with `/lg drafts` or open `${CLAUDE_PLUGIN_DATA}/linkedin-growth/drafts/YYYY-W##/`. Nothing has been published — approval is per-draft when you're ready."

## Mode B — ad-hoc

Trigger: `/linkedin-growth:post "topic phrase"` or "draft a post about X".

1. Same context-reading as Mode A.
2. Skip the topic-mix balancing — use the user-supplied topic.
3. Generate one draft.
4. Apply eval gate. On failure, regenerate up to 2×.
5. Go straight to the approval prompt (don't save to drafts/ — user is here right now).

## Approval and publish

For any single draft (from Mode A review or Mode B):

1. Show the draft + eval results table + suggested image path (if any).
2. Ask the user: approve / edit / regenerate (with feedback) / reject.
3. On **edit**: present the draft as an editable buffer; user makes changes; re-run eval gate on the edited version.
4. On **regenerate**: take user's feedback as additional constraint; generate a new draft from scratch.
5. On **approve**: call the appropriate MCP tool:
   - text → `mcp__linkedin__linkedin_post_text` with `text`, `topic`, `topic_family`, `hashtags_json`, `draft_id`, `eval_results_json`
   - single image → `mcp__linkedin__linkedin_post_image` with the same metadata plus `image_path`, `image_alt_text`
   - multi-image → `mcp__linkedin__linkedin_post_multi_image` with `images_json` (JSON-encoded array of paths)
6. The MCP tool returns `{ post_urn, post_url }`. The post-publish hook fires automatically and writes the row to `learnings.db.posts`.
7. Confirm to the user: "Published: <post_url>".

## Eval gate — how each rule check is implemented

The rules live in `${CLAUDE_PLUGIN_DATA}/linkedin-growth/eval-rules.md` (concatenation of `references/eval-rules-2026.md` from this skill bundle plus user-specific additions from init).

For each rule:

- **R1 length** — `wc -c` style check on draft body.
- **R2 hashtags** — regex `#\w+`; count, ensure trailing-block-only.
- **R3 no URL in body** — regex `https?://`.
- **R4 no link in first comment** — drafter is instructed never to include such a step in any output it produces (this is an authorship rule on the drafter itself, not just the body).
- **R5 hook in first 200** — regex against opener.
- **R6 slop blocklist** — regex against the blocklist in `references/eval-rules-2026.md`.
- **R7 voice match** — judge-prompt invocation: read voice-profile.md + draft, ask "rate 1–5 with rationale". Cache rationale.
- **R8 originality** — SQL via `scripts/query-learnings.sh topic_recency <family>`.
- **R9 generic compliance** — regex (email/phone) + judge-prompt for disparagement.
- **R10 healthcare compliance** — only if `audience` includes `healthcare`.

Build the eval_results JSON per the schema in `references/eval-rules-2026.md`. Pass it as `eval_results_json` (stringified) to the MCP publish tool.

## What this skill does NOT do

- Does not bypass the eval gate (no "publish anyway" path; the user can edit a failing draft to make it pass, or reject it).
- Does not navigate to linkedin.com via `/chrome`. Posting is API-only.
- Does not write its own analytics — that's `/linkedin-growth:review-week`.
- Does not auto-publish without explicit user approval per draft.

## References

- `references/eval-rules-2026.md` — static 2026 baseline
- `references/format-priority.md` — format choice biases
- `references/hook-patterns.md` — hook style guide
