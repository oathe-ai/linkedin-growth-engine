---
name: linkedin-post
description: Drafts LinkedIn posts via an agentic loop — topic-researcher pulls specific events + peer commentary + position map for each topic, the drafter INHABITS the user (loads persona.md) and writes FROM the research bundle, then draft-critic judges the output (universal-claim audit, triplet-rhythm check, credential-w/o-specifics, contrarian thesis presence, persona's Six Rules compliance) and the loop iterates until grade=pass. Policy-only hard gate at publish (URL/PII/healthcare/length). Operates in two modes — weekly batch (Monday scheduled job, drafts 3–5 posts for the week) and ad-hoc (single draft on demand). Use this skill whenever the user says "draft a post", "write a LinkedIn post", "post about X", invokes `/linkedin-growth:post`, runs `/linkedin-growth:post --weekly-batch`, or when the Monday scheduled job fires.
---

# linkedin-post

The drafter is one role of three. Researcher feeds it specifics. Critic guards the exit. Loop until pass.

## Architecture (the simple version)

```
For each topic:
  1. researcher → research bundle (specific events, peer commentary, position map, writer anchors)
  2. drafter (you) writes a draft, loading ONLY persona.md + research bundle + topic
  3. critic → critique with grade
  4. If grade=pass → present to user
     If grade=revise → drafter rewrites with critique as additional input, loop
     If grade=reject → surface to user with full critique attached, don't loop
  5. On user approval → publish via MCP (policy hook fires at the gate)
```

No regex lint as a runtime gate. No voice-match judge. The critic does the judgment work because the critic can reason; regex can't.

## Step 1 — BECOME the writer

Read `${CLAUDE_PLUGIN_DATA}/linkedin-growth/persona.md` and INHABIT the writer. The Six Rules in that file are operational — you will check each one before producing any draft.

If `persona.md` is missing, halt and tell the user to run `/linkedin-growth:init`.

**You do not load other config files at this step.** Notes, trends, topics, learnings.db, growth-playbook — those are the researcher's inputs, not yours. You write FROM what the researcher hands you.

## Step 2 — Mode-specific topic selection

You do need to know which topic(s) you're writing about, and Mode A requires cadence/format from `growth-playbook.md`. Read that for orchestration purposes only — not for writing context.

### Mode A: weekly batch (`/linkedin-growth:post --weekly-batch`)

- Read `${CLAUDE_PLUGIN_DATA}/linkedin-growth/growth-playbook.md` for cadence (3/4/5).
- Read `${CLAUDE_PLUGIN_DATA}/linkedin-growth/topics.md` for the queue.
- Optionally read the current week's `trends/YYYY-W##.md` if recent (≤7 days).
- Pick N topics where N = cadence. Balance per the playbook's topic-mix weights. Skip topic families posted in last 14 days (query `scripts/query-learnings.sh topic_recency`).

### Mode B: ad-hoc (`/linkedin-growth:post "topic phrase"`)

- The user handed you a topic. Use it. Skip batch logic.

## Step 3 — Dispatch researcher PER topic (ALWAYS fresh — never reuse a stale bundle)

**Always run the researcher.** This is news-commentary; the value is being current. Do NOT reuse an existing `research/<topic-slug>.md` just because it's on disk — a bundle older than ~24h, or one with `specific_events_thin: true` / `cached_industry_knowledge_offline` in its frontmatter, is stale and will ground the post in last week's (or training-data) knowledge. When in doubt, re-run. The researcher pulls live events (firecrawl/HN/GitHub) in its Step 0, so a fresh run is cheap and current.

For each chosen topic, dispatch `linkedin-growth:topic-researcher` (this exact namespaced name; bare `topic-researcher` will fail with "agent type not found"). Pass:

- `topic`: the topic string
- `sources_path`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/sources.yaml`
- `notes_path`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/notes.md`
- `topics_path`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/topics.md`
- `trends_dir`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/trends/`
- `learnings_db`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/learnings.db`
- `current_week`: current ISO week (e.g. `2026-W22`)

Researcher returns a bundle (markdown with frontmatter). Save it to `${CLAUDE_PLUGIN_DATA}/linkedin-growth/research/<topic-slug>.md` so the critic + drafter both see it from disk and the bundle is auditable.

## Step 4 — Dispatch the drafter subagent (v0.5.2: fresh-context isolation)

**You are the orchestrator at this step, not the drafter.** Dispatch `linkedin-growth:drafter` as a subagent. The drafter runs in a fresh context — no memory of this conversation, no accumulated prior drafts, no critic-response feedback bleeding into its first attempt. That isolation is the architecture: persona embodiment is fragile in a polluted main context, robust in a clean subagent context.

Why fresh-context matters: across v0.1 → v0.5.1 we observed the drafter (when run inline in the main session) drifting toward meta-reasoning about the rules, the critic, the architecture — Claude-default analyzing its own situation instead of just writing as the writer. A subagent with only persona + research + (optional) critic feedback in its context can't do that meta-dance because the conversation history isn't there.

### How to dispatch

```yaml
Agent({
  subagent_type: 'linkedin-growth:drafter',
  prompt: |
    Topic: <one-line topic string>
    Persona path: ${CLAUDE_PLUGIN_DATA}/linkedin-growth/persona.md
    Research path: <path to research/<topic-slug>.md saved in Step 3>
    Iteration: 1
    Critic feedback path: <omit on iteration 1>

    Run Gates 0-6 per your agent spec. Return the full markdown (frontmatter + body)
    or the COULD_NOT_DRAFT YAML. No prose explanation outside the markdown.
})
```

The subagent returns the full markdown as text. You save it to `${CLAUDE_PLUGIN_DATA}/linkedin-growth/drafts/YYYY-W##/NN-slug.md` and proceed to Step 5.

### On rewrite iterations (iteration ≥ 2)

Save the prior critic verdict YAML to a temp path. Dispatch a fresh drafter subagent with `critic_feedback_path` set:

```yaml
Agent({
  subagent_type: 'linkedin-growth:drafter',
  prompt: |
    Topic: <same>
    Persona path: ${CLAUDE_PLUGIN_DATA}/linkedin-growth/persona.md
    Research path: <same>
    Iteration: <N>
    Critic feedback path: <temp path with prior critic verdict YAML>
})
```

Each rewrite is a fresh drafter subagent. It sees the critic feedback but not the prior draft body, not the conversation that produced it. This forces a clean re-execution rather than incremental tweaking of an existing body.

### The Gates the drafter executes (documented here for reference; lives in agents/drafter.md)

The drafter executes Gates 0-6 internally. For orchestrator reference, the gates are:

- **Gate 0 — INHABIT** — 3-5 sentences first-person present-tense citing specific persona stake
- **Gate 1 — PREMISE CHECK** — does the writer believe this? cite specific grounding. If no → COULD_NOT_DRAFT
- **Gate 2 — BRAINSTORM** — 5 candidate openers IN VOICE (actual sentences, not abstract angles)
- **Gate 3 — KILL** — per candidate, in-voice reasoning citing specific 11-failure check OR position_map entry OR persona stake
- **Gate 4 — PICK + STAKE** — if 0 survivors → COULD_NOT_DRAFT. Otherwise pick survivor + cite research anchor
- **Gate 5 — DRAFT** — write body with self-suspicion active
- **Gate 6 — SELF-CHECK** — judge-on-self via 14 voice failures; rewrite slips before returning

All 14 failure checks (Checks 1-14 from persona.md) are the drafter's kill-list during Gate 6. The critic then independently re-judges the same 14 checks (plus Check 12 trace audit) when you dispatch in Step 5.

### Detailed gate instructions

Live in `agents/drafter.md`. The orchestrator (you, reading this SKILL.md) doesn't need to know the per-gate prose — the drafter subagent owns that. You just need to know the dispatch shape (above) and the output schema (below).

### Step 4 output — single file with full trace (what the drafter returns; you save it)

If COULD_NOT_DRAFT at Gate 1 or Gate 4:

```yaml
status: COULD_NOT_DRAFT
topic: "<topic>"
reason: "<one sentence — was the inhabit/premise/0-survivors>"
inhabit: |
  <gate 0 output>
premise_check:
  position: "..."
  do_i_believe_this: no
  specific_grounding: "..."
candidates: [...]  # if Gate 2 ran
kills: [...]       # if Gate 3 ran
recommended_next: "Skip this topic. Pick a different one from topics.md. Or re-run topic-researcher with a different angle."
```

Otherwise, save the full draft with 6-gate trace as frontmatter + body:

```yaml
---
topic: "..."
status: drafted

inhabit: |
  <3-5 sentences first person present tense, cites persona stake>

premise_check:
  position: "..."
  do_i_believe_this: yes
  specific_grounding: "<named anchor from persona/research>"

candidates:
  - "<candidate opener 1, sentence in voice>"
  - "<candidate opener 2>"
  - "<...>"

kills:
  - candidate: "..."
    verdict: KEEP | KILL
    why_in_voice: "<cites 11-failure check OR position_map entry OR persona stake>"
  # one entry per candidate

chosen: "<the survivor opener>"
chosen_because: "<cites specific writer_anchor or specific_event from research bundle>"
position_against: "<from position_map.pushback or .underexplored — never .consensus>"
named_anchors_drafter_used: ["...", "..."]

self_check_failures:
  1_em_dash: pass | fail
  2_definite_article_cosplay: pass | fail              # individual + density (v0.5.1)
  3_slop_authority_nouns: pass | fail
  4_thesis_cosplay: pass | fail
  5_not_X_its_Y: pass | fail
  6_two_phrase_deadpan: pass | fail                    # any length, structure not word count (v0.5.1)
  7_engagement_bait_closer: pass | fail                # all 3 flavors (v0.5.1)
  8_fake_skeptical_kicker: pass | fail
  9_deck_cosplay: pass | fail
  10_triplets: pass | fail                             # includes cross-paragraph scene blocks (v0.5.1)
  11_thesis_restating: pass | fail                     # count aggressively (v0.5.1)
  13_sentence_must_earn: pass | fail                   # NEW v0.5.1 — every sentence earns its place
  14_opener_quality: pass | fail                       # NEW v0.5.1 — first sentence does real work
  15_sentence_complexity: pass | fail                  # NEW v0.5.4 — simple wins; no subordinate-clause stacks
  16_punchy_analyst_register: pass | fail              # NEW v0.5.4 — observational not analyst-take

self_caught_slips:
  - line: "<the verbatim line you caught>"
    why_slip: "<which check fired, judged not regex>"
    rewrite: "<what you changed it to>"
---

<draft body — final version after Gate 6 rewrites>

#hashtag1 #hashtag2
```

Required frontmatter fields: `inhabit`, `premise_check`, `candidates`, `kills`, `chosen`, `chosen_because`, `position_against`, `self_check_11_failures`. The critic's Check 12 reads these to judge whether the trace is writer-speaking or Claude-describing-writer. If any is missing the critic will return `grade: revise` with `missing_trace_gate`.

### Hard rule per gate — point at specifics

Every gate's output must POINT AT SPECIFICS. Abstract reasoning at any gate = redo that gate.

- `inhabit` cites a specific persona stake (named client, specific event, conversation).
- `premise_check.specific_grounding` cites a named anchor.
- `candidates` are sentences-in-voice, not abstract angles.
- `kills.why_in_voice` cites the specific 11-failure check OR specific position_map entry.
- `chosen_because` cites a specific writer_anchor or specific_event from research.
- `self_caught_slips` cite the line + which check fired + the rewrite.

If you find yourself writing generic prose at any gate ("this candidate is the strongest", "this position is contrarian"), STOP — that's Claude-default. Redo the gate citing the specific thing.

## Step 5 — Dispatch critic (only when Step 4 produced a draft)

If Step 4 exited COULD_NOT_DRAFT (at Gate 1 or Gate 4), skip critic. Surface that result to the user directly (Step 7).

Otherwise dispatch `linkedin-growth:draft-critic`. Pass:

- `draft_path`: the draft file you saved (the one with 6-gate frontmatter + body)
- `research_path`: the research bundle from Step 3
- `persona_path`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/persona.md`
- `iteration`: rewrite count, starting at 1

Critic returns YAML with `grade: pass | revise | reject`, an 11-element `checklist` (judge-prompt per check, not regex), `12_trace_audit` (judges your inhabit/premise/candidates/kills/chosen), verbatim `failures[]` with required `reasoning_trace` per failure, and `contrarian_thesis` / `named_anchors_used` for Checks A/B.

## Step 6 — The loop (no cap, no-progress escalation, fresh-context drafter per iteration)

```
if critic.grade == "pass":
    proceed to Step 7 (present to user)

elif critic.grade == "revise":
    # capture critique signature for no-progress detection
    sig = hash(sorted(critic.failures))
    if sig == last_critique_signature:
        same_count += 1
        if same_count >= 3:
            # drafter is stuck — escalate
            proceed to Step 7 with status "stuck"
    else:
        same_count = 0
        last_critique_signature = sig

    # Save the critic verdict YAML to a temp path so the next drafter dispatch can read it
    critic_feedback_path = save_critic_verdict_to_temp(critic_response)

    # Dispatch a FRESH drafter subagent — no accumulated context from prior iteration.
    # The drafter reads persona + research + critic_feedback_path and produces a new
    # draft from scratch. This forces clean re-execution rather than incremental tweaking.
    new_draft = Agent({
        subagent_type: 'linkedin-growth:drafter',
        prompt: |
            Topic: <same>
            Persona path: ${CLAUDE_PLUGIN_DATA}/linkedin-growth/persona.md
            Research path: <same>
            Iteration: <N+1>
            Critic feedback path: <critic_feedback_path>
    })

    save_draft(new_draft)
    increment iteration
    GOTO Step 5

elif critic.grade == "reject":
    proceed to Step 7 with status "rejected"
```

Why fresh-context per iteration matters: the v0.5.0 architecture had the drafter persisting state across iterations (re-doing Gates 0-4, then re-drafting Gate 5). Observed in practice that the drafter's context carried prior-draft bias and "the rules I just got flagged on" framing, producing incremental tweaks of the same shape instead of fundamental re-execution. v0.5.2 dispatches a fresh subagent every iteration — it sees the critic verdict but not the prior body, so it re-runs Gates 0-6 cleanly.

Sanity ceiling: if total tokens spent on this single topic exceed 50,000, escalate to user. Otherwise iterate until pass or stuck.

## Step 6.5 — MANDATORY simplifier pass (after critic passes, before presenting)

The critic is a gate — it catches slop tells but does NOT cut for clarity. A draft can pass every check and still be six-ideas-crammed, every-line-a-punch, hard to follow. So every passing draft goes through the simplifier before the user sees it.

Dispatch `linkedin-growth:simplifier`:

```yaml
Agent({
  subagent_type: 'linkedin-growth:simplifier',
  prompt: |
    Simplify this draft to one followable idea. SUBTRACTIVE ONLY — delete, merge,
    plain-word swaps. Never add a new fact/claim/idea/flourish.
    Draft path: <the passing draft file>
    Return the simplified body + one line: kept / cut.
})
```

The simplifier returns a leaner body. Because it's subtractive (can't add tells) and runs the lint itself, you do NOT re-run the full critic — but DO run `scripts/draft-lint.sh` on its output as a cheap backstop. If the lint is clean, save the simplified version as the final draft and present that. Keep the pre-simplifier version as `<slug>.verbose.md` so the user can compare if they want.

This is the stage that makes the post followable on one read. It's mandatory, not optional.

`same_count >= 3` means the drafter has tried to fix the same critique three times in a row and the critic is still flagging the same patterns. That's "stuck" — the user needs to intervene (manual edit, different topic, or different angle).

## Step 7 — Present to user

For each draft:

- Mode A (batch): write to `${CLAUDE_PLUGIN_DATA}/linkedin-growth/drafts/YYYY-W##/NN-slug.md` with frontmatter including the final critique (transparency).
- Mode B (ad-hoc): show the draft + critique inline + ask via AskUserQuestion (4 options): `Approve`, `Edit`, `Regenerate (with feedback)`, `Reject`.

Frontmatter (final saved version preserves Step 4's 6-gate trace + adds critic verdict):

```yaml
---
topic: "..."
topic_family: "..."
format: "text"
generated_at: "2026-05-24T08:12:00Z"
draft_id: "2026-W21-01-attestation-theater"

# Step 4's 6-gate CoT trace (carried forward verbatim)
inhabit: |
  <writer-speaking first-person stake>
premise_check: { position: "...", do_i_believe_this: yes, specific_grounding: "..." }
candidates: [...]
kills: [...]
chosen: "..."
chosen_because: "..."
position_against: "..."
named_anchors_drafter_used: [...]
self_check_11_failures: { 1_em_dash: pass, ... }
self_caught_slips: [...]

# Critic verdict (added at Step 7)
critic_grade: pass | stuck | rejected
critic_iterations: <int>
critic_critique:
  contrarian_thesis: "<one sentence>"
  named_anchors_used: [...]
  checklist: { 1_em_dash: pass, ..., 11_thesis_restating: pass }
  12_trace_audit: { overall_trace_grade: pass, ... }
  rule_violations: [...]   # empty on pass; each entry has reasoning_trace + span
---

[body text]

#hashtag1 #hashtag2
```

The critique stays in the frontmatter so the user can see what was caught and how it was resolved — or what's still wrong (on stuck/rejected).

## Step 8 — Policy gate at publish

When the user approves, the publish MCP tool fires. The PreToolUse hook runs `scripts/pre-publish-policy.sh` which checks only:

- R1 length (warn if extreme)
- R3 URL in body (block; LinkedIn -18.8%)
- R9 PII in body (block; email/phone regex)
- R10 healthcare medical-claim regex (block if audience includes healthcare)

No R6 slop blocklist (lives in persona's Six Rules now). No R7 voice judge (critic agent replaces it). No lint-llm-tells.sh as block (demoted to optional CI tool).

If policy blocks: surface the violation to the user. They can edit or reject. No silent regenerate.

## Step 9 — Approval and publish

On user **Approve**:
- text → `mcp__linkedin__linkedin_post_text` with `text`, `topic`, `topic_family`, `hashtags_json`, `draft_id`, `eval_results_json` (containing the critique JSON, not voice-match scores)
- single image → `mcp__linkedin__linkedin_post_image` with the same metadata + `image_path`, `image_alt_text`
- multi-image → `mcp__linkedin__linkedin_post_multi_image` with `images_json`

MCP tool returns `{ post_urn, post_url }`. PostToolUse hook fires automatically and writes the row to `learnings.db.posts`. Confirm: "Published: <post_url>".

On **Edit**: user edits text; re-run policy gate on the edited version; skip critic re-run (user override).

On **Regenerate**: take user feedback as additional context, restart from Step 4 with the same research bundle (no need to re-research).

On **Reject**: log rejection reason if user provides one (feeds persona-refiner during weekly review).

## What this skill does NOT do (v0.3)

- Does not run a voice-match judge (critic agent replaces it; R7 deprecated)
- Does not run regex slop-blocklist as a runtime regenerate-gate (R6 moved to persona's Six Rules; critic verifies)
- Does not load 7 config files into the drafter's context (persona + research bundle only)
- Does not cap the critic loop (no corners cut; loop until pass or stuck-escalate or token ceiling)
- Does not navigate to linkedin.com via /chrome
- Does not auto-publish without explicit user approval

## What changed from v0.2

- Drafter's input shrank from 7 files to 2 (persona + research bundle)
- Three-role architecture: researcher → drafter → critic (was: all-in-one drafter)
- No-cap iteration loop (was: max 2)
- Regex-lint demoted from runtime gate to optional CI tool (was: hard block)
- Voice-match judge removed entirely (critic agent replaces it)

## References

- `references/eval-rules-2026.md` — canonical policy reference (R6/R7 marked deprecated/moved)
- `references/format-priority.md` — format choice (still relevant for orchestrator)
- `references/hook-patterns.md` — hook style reference (persona's What you sound like supersedes when they conflict)
