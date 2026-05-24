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

Goal: gather audience, topic mix, cadence, banned topics, sign-off, signal opt-ins, and peer creator list.

Use `AskUserQuestion` (or equivalent multi-select prompts) to ask in this order. Save answers to `interview-answers.json` in `${CLAUDE_PLUGIN_DATA}/linkedin-growth/` as you go.

1. **Primary audience** (single-select): Indian healthcare / US enterprise / founder & policy / technical / generic.
2. Read the matching `interview/<audience>.md` file from this skill's bundle for audience-specific follow-ups (deeper topic taxonomy, common pitfalls, etc.).
3. **Topic mix** (multi-select with weights summing to 100%): pick 3–5 topic families and assign each a percentage.
4. **Cadence** (single-select): 3, 4, or 5 posts/week. (Default 3. Cap at 5 — daily posting reduces per-post reach 26% per van der Blom 2026.)
5. **Posting window times** (free-form): morning/lunchtime/evening preference in local time. Will combine with `user_timezone` from userConfig.
6. **Banned topics** (free-form): subjects to never draft about.
7. **Sign-off style**: pick one of "none / single-line tagline / question / call-to-action" or free-form.
8. **Tier 1 signal opt-ins** (multi-select): iMessage, Safari/Chrome browsing history, browser bookmarks. Default none. Explain what each touches before asking.
9. **Peer creators** (free-form, 5–20 names): people whose LinkedIn content the user respects. For each name, ask: "Does this person publish anywhere outside LinkedIn (Substack, blog, X, Bluesky, YouTube)? If yes, the URL." Save to a peers list.

## Phase 3 — Voice ingestion

Goal: produce `voice-profile.md` in `${CLAUDE_PLUGIN_DATA}/linkedin-growth/`.

1. Ask the user: "Paste 15–25 of your best LinkedIn posts here, one at a time, or give me a directory path with .txt files (one post per file). The more you paste, the better the voice match. You can stop any time after 10."
2. Save each post to `${CLAUDE_PLUGIN_DATA}/linkedin-growth/voice_samples/YYYY-MM-DD-slug.txt`. If user provides metadata (date, engagement count), record it in a sidecar JSON file.
3. Dispatch the `voice-extractor` subagent (this plugin's `agents/voice-extractor.md`) with the voice_samples/ directory as input.
4. The subagent returns `voice-profile.md` content. Write it to `${CLAUDE_PLUGIN_DATA}/linkedin-growth/voice-profile.md`.
5. Show the user a one-paragraph summary and ask: "Does this match how you'd describe your voice? Want me to adjust anything?"

## Phase 4 — Generate personalized files

Goal: emit all the runtime config files the drafter and trends skills will read.

Generate each from this skill's `templates/` directory, substituting answers from `interview-answers.json`:

1. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/growth-playbook.md` — encodes topic mix, cadence, format priorities, time windows. Template variables: `{{audience}}`, `{{topic_mix}}`, `{{cadence}}`, `{{posting_windows}}`, `{{user_timezone}}`.
2. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/eval-rules.md` — the runtime gate. Concatenates the static `skills/linkedin-post/references/eval-rules-2026.md` (LinkedIn 2026 compliance baseline) with user-specific bans (banned topics, banned phrases, medical-claim regex if healthcare audience).
3. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/sources.yaml` — seeded from interview. Includes Tier-1 opt-in flags, Tier-2 peer creators (resolved to external URLs where given), default industry RSS for the chosen audience.
4. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/topics.md` — initial queue seeded from voice samples (extract topics covered) plus a few suggested first-week topics for the chosen audience.
5. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/notes.md` — empty file, ready for user input.
6. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/assets/brand.json` — minimal stub (palette, sans-serif font). User can edit after.
7. `${CLAUDE_PLUGIN_DATA}/linkedin-growth/learnings.db` — initialize via `${CLAUDE_PLUGIN_ROOT}/scripts/db-migrate.sh` (idempotent).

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
