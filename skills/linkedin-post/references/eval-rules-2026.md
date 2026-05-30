# LinkedIn 2026 baseline rules — static layer of eval-rules.md

Sourced from current LinkedIn UA + Professional Community Policies + algorithm research as of 2026-05. Every draft must pass these before the user sees it. The user-specific layer (in `${CLAUDE_PLUGIN_DATA}/linkedin-growth/eval-rules.md`) wraps these with audience-specific additions.

Each rule below has: a name, a check (programmatic OR judge-prompt), and a fail action. The drafter applies them as a hard gate.

---

## R1. Length

- **Text post**: `char_count` between 800 and 1200 inclusive.
- **Single/multi-image post**: `char_count` between 600 and 1200 (image carries more weight).
- **Poll**: caption `char_count` between 100 and 300.
- **Check**: programmatic, count chars excluding leading/trailing whitespace.
- **Fail action**: regenerate, instructing the drafter to expand or compress.

## R2. Hashtag discipline

- 3–5 hashtags per post.
- Hashtags must be at the END of the post (after the body text).
- No hashtag may appear inside the body.
- Niche-leaning preferred over broad (`#PrimaryCareAI` > `#AI`).
- **Check**: regex + position check.
- **Fail action**: regenerate or repair (move trailing hashtags into a single block).

## R3. No external URL in body — CRITICAL 2026 RULE

- Zero URLs in the post body.
- Rationale: external links in body reduce reach by ~18.8% (van der Blom 2026).
- Workaround for sharing content: refer to the resource by name; user can put the link in their Featured section or pinned comment after publishing (note: even pinned/first-comment links are now suppressed ~80%; treat as last-resort).
- **Check**: regex `https?://` against body.
- **Fail action**: hard fail. Regenerate.

## R4. No link in first comment — CRITICAL 2026 RULE

- The drafter must NOT suggest publishing a link in the first comment. If the user does this manually it's their call, but the drafter shouldn't bake it in.
- **Check**: drafter's accompanying instructions must not include a "post link in first comment" step.
- **Fail action**: regenerate.

## R5. Hook in first 200 characters

- The first 200 characters must contain at least one of:
  - A specific number (`"3 hospitals tried"`, `"$2.4M"`, `"in 90 days"`)
  - A genuine question (ending in `?`, not rhetorical)
  - A contrarian claim (`"Nobody talks about..."`, `"Unpopular take:"`, `"Most people get this wrong:"`)
  - A specific event/anecdote opener (`"Last Tuesday I sat with..."`, `"During the call,..."`)
- **Check**: regex/heuristic on first 200 chars.
- **Fail action**: regenerate the opening.

## R6. AI-slop blocklist — anti-detection  [v0.2: MOVED to persona.md self-knowledge]

**Status in v0.2:** the blocklist content has moved into `persona.md`'s "When you slip back into LLM-default, you catch it" section, where it's framed as the writer's own self-detection rather than an external regenerate-gate. The empirical failure mode in v0.1: when R6 fired and the drafter regenerated, the rewrite produced an even more LLM-mean draft (the writer was Claude-trying-to-pass-an-audit; satisfying the constraint made the writing more average, not more human). As persona self-knowledge, the writer catches the slip *before* writing the line.

The reference content below is retained as the canonical source — `persona-composer` reads this file at init to populate the persona's self-detection section.



Reject drafts containing any of these phrases (case-insensitive):

```
delve | delving | delved
tapestry
leverage (as a verb)
leveraging | leveraged
seamless | seamlessly
robust (as a generic positive)
navigate the complexities | navigating the complexities
ever-evolving landscape
in today's fast-paced world
in today's (anything) landscape
unlock (as a marketing verb)
synergies | synergistic
empower (as a marketing verb)
holistic approach
revolutionize | revolutionary
game-changer | game-changing
thought leader | thought leadership (as self-description)
at the end of the day
moving forward (as transition)
dive deep | dive in | take a deep dive
```

Also reject the structural pattern of "three-clause balanced sentence with semicolons or em-dashes" when used more than twice in one post (heuristic: count `—` and `;` in clauses ≥ 8 words; if > 2, regenerate).

- **Check**: regex blocklist + structural heuristic.
- **Fail action**: regenerate, prompt the drafter with a list of forbidden tokens it just used.

## R7. Voice match (judge-prompt)  [v0.2: DEPRECATED]

**Status in v0.2:** removed. Persona embodiment replaces judge-based voice match — when `linkedin-post` opens with "load persona.md and INHABIT it," the drafter IS the writer and voice match becomes tautological. Asking a judge "how well does Claude-pretending-to-be-the-user match Claude-describing-the-user" added noise without signal in v0.1 testing (all drafts scored 4+/5 and still read as LLM slop).

The runtime drafter no longer invokes a voice-match judge. Voice is the writer's job because the writer IS them. Refinement happens weekly via `persona-refiner` based on user feedback and engagement signal, not per-draft via judge prompts.

(Original v0.1 spec retained below for reference:)

- A separate Claude invocation rates the draft 1–5 against `voice-profile.md`.
- Minimum acceptable score: 4 (user-overridable in user-specific layer).
- **Check**: judge-prompt. The judge sees the draft + the voice profile and returns `{ score: int, rationale: str }`.
- **Fail action**: regenerate, including the judge's rationale in the next prompt.

## R8. Originality vs recent posts

- Topic family must not appear in `learnings.db.posts` published within the last 14 days.
- "Topic family" comes from the topic-mix taxonomy (matched by exact string for now; can move to embedding similarity later).
- **Check**: SQL query: `SELECT COUNT(*) FROM posts WHERE topic_family=? AND ts > datetime('now','-14 days')`. Must return 0.
- **Fail action**: warn (don't hard-fail). Show the user the prior posts and ask "still draft this? regenerate with a different angle?"

## R9. Compliance — generic

- No competitor disparagement by name.
- No copyrighted song lyrics or poetry beyond fair-use snippets.
- No PII (email addresses, phone numbers) in the post body.
- **Check**: regex (emails, phones) + judge-prompt for disparagement.
- **Fail action**: regenerate or repair.

## R10. Compliance — healthcare audience

Only applied when `audience` in user's growth-playbook includes `healthcare`.

- No clinical advice phrasing that implies regulated medical guidance.
- No "FDA approved" without specifying clearance type (510(k), De Novo, PMA) or it's a specific product the user is verified to work on.
- No off-label claims about drugs/devices.
- No specific patient details (names, hospital, dates) without explicit consent flag set on the topic.
- **Check**: regex + judge-prompt.
- **Fail action**: regenerate.

---

## Eval-results JSON shape

The drafter records eval outcomes per draft as JSON. Schema:

```json
{
  "passed": true,
  "rules": [
    { "id": "R1", "passed": true },
    { "id": "R2", "passed": true },
    { "id": "R3", "passed": true },
    { "id": "R4", "passed": true },
    { "id": "R5", "passed": true, "hook_type": "specific-number" },
    { "id": "R6", "passed": true, "blocked_tokens": [] },
    { "id": "R7", "passed": true, "voice_match_score": 4, "judge_rationale": "..." },
    { "id": "R8", "passed": true, "originality_conflict": null },
    { "id": "R9", "passed": true },
    { "id": "R10", "passed": true, "applies": false }
  ],
  "ts": "2026-05-23T08:12:00Z"
}
```

The MCP publish tool accepts this as the opaque `eval_results_json` string; the hook persists it to `posts.eval_results_json`.
