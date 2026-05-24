# Compliance — linkedin-growth

This document explains the deliberate constraints on what the plugin does, why they exist, and how to verify our compliance posture.

## TL;DR

- We only use LinkedIn's official API for posting (`/rest/posts` with `w_member_social` scope, auto-approved on dev apps)
- We never navigate to `linkedin.com` via browser automation — this is enforced in code
- The drafter gate enforces 2026 algorithm best practices (no URLs in body, hook in first 200 chars, 3–5 hashtags at end, anti-slop blocklist) and audience-specific compliance (e.g. healthcare medical-claims regex)
- The plugin defaults to **3 posts/week** with a ceiling of 5 — daily posting reduces per-post reach 26% (Richard van der Blom, 2026)
- Each user authenticates with their own LinkedIn Developer app — we are not the OAuth registrant

## Why we don't use `/chrome` on linkedin.com

LinkedIn's User Agreement §8.2 explicitly bans "software, devices, scripts, robots or any other means or processes (including crawlers, **browser plugins and add-ons** or any other technology) to scrape the Services or otherwise copy profiles and other data from the Services."

The clause is technology-neutral — it doesn't distinguish read vs. write, user-in-the-loop vs. autonomous, "organic" vs. fast.

Enforcement is via extension fingerprinting, not action-watching. "BrowserGate" (April 2026) revealed LinkedIn maintains a list of ~6,000 Chrome extension IDs. Extensions on the list trigger account flags merely by being installed in a browser visiting `linkedin.com` — regardless of whether they did anything that session. Precedent bans: Apollo, Seamless, HeyReach, Phantombuster, Dripify, Expandi.

We made a calibrated call: the **signal** from feed/peer scrolling is medium-value; the **cost** of an account restriction is asymmetric and irreversible. We use Tier-1 (user's own machine) and Tier-2 (peer creators' external footprints) instead. See `linkedin-trends/SKILL.md`.

## What we use instead

For "what's doing well on LinkedIn", we triangulate from sources LinkedIn cannot enforce against:

- **Tier 1** — your own machine: iMessage URLs from peers, browser history, bookmarks (opt-in)
- **Tier 2** — peer creators' external footprints: Substack/Beehiiv, Nitter (X), Bluesky, Mastodon, YouTube Data API
- **Tier 0** — industry signal: RSS, Hacker News, Reddit, GitHub Trending, Product Hunt

This recovers ~70–80% of what direct LinkedIn scrolling would provide.

## 2026 algorithm rules — encoded in the eval gate

Every draft must pass these before you see it. See `skills/linkedin-post/references/eval-rules-2026.md` for the full set.

- No external URL in post body (−18.8% reach)
- No link in first comment (now suppressed ~80%; this is a reversal from 2023 best-practice)
- 3–5 hashtags at end (10+ hashtags = 30–50% penalty)
- Hook in first 200 characters
- No banned-phrase slop (delve, tapestry, leverage-as-verb, seamless, in-today's-fast-paced-world, etc.)
- Voice match ≥ 4/5 against your voice profile
- Originality vs. last 14 days

## Audience-specific compliance

For users with healthcare audience, the eval gate adds:

- No clinical advice phrasing implying regulated medical guidance
- No "FDA approved" without specifying clearance type
- No off-label drug/device claims
- No PII without explicit consent flag

These were chosen based on common pitfalls in healthcare LinkedIn content, not LinkedIn-specific rules — they're additional safeguards we ship to protect users from inadvertent regulatory exposure.

## Nov 2025: LinkedIn AI training opt-out

On 2025-11-03, LinkedIn opted users into using their posted content to train LinkedIn's AI models, by default. Users can opt out at: Settings → Data privacy → Data for Generative AI Improvement → toggle off.

This is your call as the user. The plugin does not opt you in or out — but we want you to know it's there.

## Rate limits

LinkedIn's `w_member_social` quota: 150 requests/member/day, 100k requests/app/day.

The plugin caps at **100/day per user** to leave headroom for retries + uploads. The MCP server tracks usage in `${CLAUDE_PLUGIN_DATA}/rate-limits.json` and will refuse to publish past the cap until UTC rollover.

Realistically: 5 posts/week × ~6 API calls/post (auth + upload + post + verify) ≈ 30 calls/week. We're nowhere near the cap.

## Verifying our compliance posture

We re-fetch the following pages quarterly and diff against the previous release:

- LinkedIn User Agreement: https://www.linkedin.com/legal/user-agreement
- Professional Community Policies: https://www.linkedin.com/legal/professional-community-policies
- Prohibited software list: https://www.linkedin.com/help/linkedin/answer/a1341387
- AI-generated content guidance: https://www.linkedin.com/help/linkedin/answer/a1481496
- Microsoft Learn LinkedIn API: https://learn.microsoft.com/en-us/linkedin/marketing/community-management/shares/posts-api

If any of these change in a way that affects the plugin, we release a version update. Subscribe to the GitHub repo's releases for notifications.

## What this means for you

- Your LinkedIn account is at minimal risk from using this plugin, because we deliberately operate within the official API's sanctioned envelope.
- We can't promise zero risk (LinkedIn's enforcement is opaque), but we can promise we don't do anything documented as banned.
- If LinkedIn changes the rules in a way that retroactively affects our approach, we'll release an update and post a notice.
