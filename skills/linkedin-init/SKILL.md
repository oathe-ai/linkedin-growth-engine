---
name: linkedin-init
description: Onboard a new user to the LinkedIn Growth plugin. Runs first-time setup — OAuth to LinkedIn, audience and voice interview, voice profile extraction from past posts, generation of personalized config files (voice-profile, growth-playbook, eval-rules, sources.yaml, topics.md), learnings.db initialization, and a smoke test of the drafting loop. Re-runnable any time to refresh voice or playbook. Use this skill whenever the user runs `/linkedin-growth:init`, says "set up the LinkedIn plugin", "let's get started", or when another linkedin-growth skill detects missing config files in `${CLAUDE_PLUGIN_DATA}/linkedin-growth/`.
---

# linkedin-init — Bootstrap

Five phases. Each phase is mandatory the first time; on re-run, the user can skip phases that already have valid state.

## Phase 1 — OAuth to LinkedIn

Goal: obtain `linkedin_access_token` and `linkedin_refresh_token` and confirm the LinkedIn person URN.

1. Check whether `mcp__linkedin__linkedin_whoami` returns a valid person_urn. If so, OAuth is already done — skip to Phase 2 (and inform the user).
2. Otherwise:
   - Confirm `linkedin_client_id` and `linkedin_client_secret` are present (they were prompted at plugin install via `userConfig`). If missing, tell the user to run `/plugin reconfigure linkedin-growth` and re-enter them.
   - Call `mcp__linkedin__linkedin_oauth_begin`. It returns an `auth_url` and starts a one-shot localhost listener.
   - Show the URL to the user: "Open this URL to approve LinkedIn access. After you approve, the listener will capture the callback automatically."
   - Call `mcp__linkedin__linkedin_oauth_complete` (with default 5-minute timeout). This blocks until the callback arrives.
   - Confirm tokens are saved: call `mcp__linkedin__linkedin_whoami` — should now return person_urn.

If the user reports the redirect URI in their LinkedIn dev app doesn't match `linkedin_redirect_uri` from userConfig, tell them exactly what to set on developer.linkedin.com and how to retry.

## Phase 2 — Interview

Goal: gather audience, topic mix, cadence, banned topics, sign-off, signal opt-ins, and peer creator list. Save answers to `interview-answers.json` in `${CLAUDE_PLUGIN_DATA}/linkedin-growth/` as you go.

### Tool constraints

`AskUserQuestion` is bounded: **2–4 options per question, max 4 questions per call**, and "Other" is added automatically (do NOT list it as one of your options). For anything that doesn't fit — 5+ options, free-form text, weight assignment, lists of names — use a **plain text prompt** instead and parse the response yourself.

Rule of thumb: AskUserQuestion only for "pick one of a small enum" or "multi-select from a small set". Otherwise text.

### Question sequence

1. **Primary audience** — `AskUserQuestion` single-select with **3 options**: `Indian healthcare`, `Enterprise / B2B tech`, `Founder / VC / policy`. AskUserQuestion's auto-added "Other" handles anything else → fall through to `interview/generic.md`.
2. Based on the answer, read the matching `interview/<audience>.md` (healthcare.md / enterprise.md / founder.md / generic.md) for audience-specific topic taxonomy and common pitfalls. Show the topic taxonomy to the user before asking the next question.
3. **Topic mix** — pre-populate from the `suggested_mix` section of the loaded audience file (healthcare/enterprise/founder). Show the user the proposed 5-family mix with weights summing to 100, then ask via AskUserQuestion with **3 options**: `Use this mix as-is`, `Adjust weights (text reply)`, `Pick different families (text reply)`. If user picks adjust/different, follow up with a text prompt and parse `<family>: <weight%>` pairs. For generic audience (no suggested_mix in file), skip the proposal and go straight to the text prompt: "List 3–5 topic families and weights summing to 100 (skip percentages for equal weighting)."
4. **Cadence** — `AskUserQuestion` single-select with **3 options**: `3 posts/week (default, lowest-risk)`, `4 posts/week`, `5 posts/week (ceiling — daily posting reduces per-post reach 26% per van der Blom 2026)`.
5. **Posting time windows** — text prompt: "Morning, lunchtime, or evening — pick 1–2 windows in your local time. (Combined with your timezone from plugin config.)"
6. **Banned topics** — text prompt: "Anything you want me to never draft about? Free text, or 'none'."
7. **Sign-off style** — `AskUserQuestion` single-select with **4 options**: `None`, `Single-line tagline`, `Genuine question`, `Call-to-action`. (Auto-Other handles custom.)
8. **Tier-1 signal opt-ins** — these were already set at install time via plugin userConfig. Read them via the `CLAUDE_PLUGIN_OPTION_*` env vars (or just remind the user what they chose). If any opt-in is on, briefly describe what the trends skill will read from that source so the user can disable via `/plugin reconfigure` later if uncomfortable.
9. **Peer creators** — dispatch the `linkedin-growth:peer-discovery` subagent (use this exact namespaced name with the Agent tool; the bare `peer-discovery` will fail with "agent type not found"). The subagent's source is `agents/peer-discovery.md`. Pass the user's topic mix + audience as input. The subagent uses Claude in Chrome to search the web (NEVER linkedin.com) for creators with verifiable external publishing footprints on those topics — the footprint IS the qualification, because we can scrape it compliantly via Tier-2.

   Subagent returns 10–15 candidates with: name, primary external URL, source type (substack/beehiiv/blog/bluesky/mastodon/youtube), last-published date, topic-family match.

   Present the discovered list to the user, then ask via AskUserQuestion with **3 options**: `Use this list as-is`, `Edit (text reply to add/remove names)`, `Re-run discovery with tweaked queries`. Save accepted peers to `sources.yaml.tier2.peers`.

   Skip the subagent entirely if the user has /chrome unavailable; fall back to a text prompt: "List 5–20 LinkedIn-active people whose content you respect, one per line. Format: `Name | URL` (URL optional)."

## Phase 3 — Voice ingestion (v0.3 simplified)

Goal: produce `persona.md` in `${CLAUDE_PLUGIN_DATA}/linkedin-growth/` — the operational character study the drafter will inhabit. v0.3 collapsed this phase: persona-composer reads voice samples directly. No intermediate voice-profile.md, no voice-audit, no audit JSON artifact.

1. Ask the user: "Paste 15–25 of your best LinkedIn posts here, one at a time, or give me a directory path with .txt files (one post per file). 10 minimum, 15–25 ideal." Include the v0.4 hint: "**For peer-blend bootstrap (most common for new users)**, point me at `${CLAUDE_PLUGIN_ROOT}/test-fixtures/voice-samples` — this is the PARENT directory containing 4 creator subdirs (cuban, welsh, flanagan, acosta). persona-composer reads ALL FOUR and synthesizes the executive-polished texture across them. Do NOT point at a single creator subdir alone (that produced LinkedIn-essay slop in v0.3) — give me the parent."
2. Save each post to `${CLAUDE_PLUGIN_DATA}/linkedin-growth/voice_samples/YYYY-MM-DD-slug.txt`. If user provides metadata, record in a sidecar JSON.
3. **Compose the persona.** Dispatch `linkedin-growth:persona-composer` (use this exact namespaced name — bare `persona-composer` will fail). Source: `agents/persona-composer.md`. Pass:
   - `voice_samples_dir`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/voice_samples/`
   - `interview_answers_path`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/interview-answers.json`
   - `context_dir`: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/context/` (skip if missing)
   - `provenance`: `user-own` if the user pasted their own posts; `peer-blend` if from `test-fixtures/voice-samples/` or peer creators; `mixed` if both

   The subagent returns 2nd-person persona markdown with the 4-section Six-Rules format (see `agents/persona-composer.md` for the exact output shape). Write it to `${CLAUDE_PLUGIN_DATA}/linkedin-growth/persona.md`.

4. **Validate the persona.** Run `${CLAUDE_PLUGIN_ROOT}/scripts/persona-validate.sh ${CLAUDE_PLUGIN_DATA}/linkedin-growth/persona.md`. Mechanical check: frontmatter shape, required sections present, 2nd-person prose heuristic, length sanity. On non-zero exit: surface failures to the user. They can recompose, hand-edit, or override.

5. **Show + confirm.** Show the user the "# You" block from the generated persona and ask via AskUserQuestion: "This is who the drafter will inhabit. Does this read like you? `Keep / Edit a section (text reply) / Recompose with different provenance`."

   If user picks recompose with different provenance: re-dispatch step 3 with the updated `provenance` value.

### Hard gate before Phase 4

**Do NOT proceed to Phase 4 until ALL of the following are true:**

- `${CLAUDE_PLUGIN_DATA}/linkedin-growth/persona.md` exists on disk
- `persona-validate.sh` exited 0 (or user explicitly overrode after seeing the failures)
- The persona's frontmatter has `provenance` set, `refinement_iterations: 0`, and `generated_at` filled
- The user has seen and accepted the "# You" block (step 5 confirmation)

If any of the above is false, halt and surface the missing condition. Do not silently advance.

### Migration path — pre-v0.3 plugin-data dir present

If on re-run we detect any of these legacy v0.2 artifacts in `${CLAUDE_PLUGIN_DATA}/linkedin-growth/`, clean them up:

- `voice-profile.md` → delete (persona.md is now the single source of voice truth)
- `voice-audit.last.json` → delete (dead artifact — zero readers anywhere)
- `eval-rules.md` → delete (policy enforcement lives in `pre-publish-policy.sh` + static `eval-rules-2026.md`, not a per-user copy)
- `peers.yaml` → delete if present (merged into `sources.yaml.tier2.peers`)

These deletions happen automatically during init Phase 3 step 3 dispatch. Inform the user: "Cleaned up 3 legacy artifacts from your prior install (voice-profile.md, voice-audit.last.json, eval-rules.md). The drafter now reads persona.md as its single voice source."

## Phase 4 — Generate personalized files

Goal: emit the runtime config files the drafter, researcher, and trends skills will read.

Generate each from this skill's `templates/` directory, substituting answers from `interview-answers.json`:

1. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/growth-playbook.md` — encodes topic mix, cadence, format priorities, time windows. Template variables: `{{audience}}`, `{{topic_mix}}`, `{{cadence}}`, `{{posting_windows}}`, `{{user_timezone}}`.
2. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/sources.yaml` — seeded from interview. Tier-1 opt-in flags, Tier-2 peer creators (resolved to external URLs where given), default industry RSS for the chosen audience.
3. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/topics.md` — initial queue seeded from voice samples (extract topics covered) plus a few suggested first-week topics.
4. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/notes.md` — empty file, ready for user input.
5. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/assets/brand.json` — minimal stub (palette, sans-serif font). User can edit after.
6. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/learnings.db` — initialize via `${CLAUDE_PLUGIN_ROOT}/scripts/db-migrate.sh` (idempotent).

**v0.3 note:** no `eval-rules.md` per-user file. Policy enforcement lives in `pre-publish-policy.sh` + the static `skills/linkedin-post/references/eval-rules-2026.md`. The audience flag from `interview-answers.json` is sufficient for audience-specific compliance (the hook reads it). One source of truth, no duplication, no drift.

## Phase 5 — Smoke test

Goal: prove the loop works end-to-end before the user relies on it.

1. Pick a topic from `topics.md` (or ask the user).
2. Invoke `linkedin-post` skill with that topic in ad-hoc mode.
3. Show the user the draft + eval results.
4. If the eval gate fails, surface why and offer to regenerate or skip.
5. Do NOT publish in the smoke test — just confirm a passing draft is producible.
6. Optionally: schedule the two recurring jobs (Mon-batch and Sun-review) by invoking the `schedule` skill.

## On re-run

If `voice-profile.md` already exists, ask: "Refresh voice profile from new samples, refresh playbook only, or full re-init?" Don't blow away existing data without explicit confirmation.

## What this skill does NOT do

- Does not publish anything to LinkedIn (only the user-driven approval flow in `linkedin-post` does).
- Does not touch any non-LinkedIn external service besides the OAuth handshake.
- Does not write to anywhere outside `${CLAUDE_PLUGIN_DATA}/linkedin-growth/`.
