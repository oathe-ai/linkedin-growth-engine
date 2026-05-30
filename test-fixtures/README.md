# test-fixtures/

Reproducible test data for the linkedin-growth plugin's development and eval workflows. Committed to the repo so any contributor or new user can exercise the plugin without scraping anything themselves.

## voice-samples/

Per-creator folders of LinkedIn posts (one post per `.txt` file). Used as input to the `voice-extractor` subagent during development of `linkedin-init`. **NEVER used at runtime** by an end-user's plugin — at runtime, voice samples are the user's own posts pasted during init.

| Folder | Source | Count | Purpose |
|---|---|---|---|
| `cuban/`    | Mark Cuban's public LinkedIn posts                      | 25 | Short-form / reactive voice |
| `welsh/`    | Justin Welsh's public LinkedIn posts                    | 25 | Operator-authority framework ("I've seen X. Here's the lesson.") |
| `flanagan/` | Kieran Flanagan's public LinkedIn posts                 | 16 | Senior-operator GTM / AI predictions |
| `acosta/`   | Lara Acosta's public LinkedIn posts                     | 11 | Hook-first storytelling (SLAY framework) |

## Provenance

All posts were harvested **once, at dev-time** via the **Internet Archive's Wayback Machine** (`web.archive.org`), using the CDX API to enumerate archived snapshots of each creator's LinkedIn post URLs and then fetching each snapshot from `web.archive.org/web/<timestamp>id_/<original-url>`.

- No browser automation against `linkedin.com` was used
- No authenticated LinkedIn session was used
- No third-party LinkedIn-scraping service was used
- The plugin's runtime code does NOT perform this harvest — it's a one-time dev-time activity by the plugin author

## Use cases

1. **Voice-extractor development.** Point `agents/voice-extractor.md` at one of these folders to test the subagent end-to-end without needing your own LinkedIn post history.
2. **Eval test cases.** `skills/linkedin-init/evals/evals.json` can reference these paths as `files` for reproducible eval runs.
3. **Comparative experiments.** Multiple distinct voices in one place — useful for measuring how well the drafter discriminates between voice profiles.

## Compliance posture

These are short excerpts of public LinkedIn posts by public figures, archived by a third-party non-profit (Internet Archive) under its own legal framework, used in a non-commercial development context as test fixtures. The plugin code that ships does NOT scrape, does NOT redistribute the post bodies as LinkedIn-published content, and does NOT pass them off as the plugin user's voice. They are explicitly labeled as fixtures, not as anyone's actual voice profile.

If a creator named here objects to inclusion, open a GitHub issue and we'll remove their folder.
