# linkedin-growth

[![Oathe Security](https://img.shields.io/endpoint?url=https%3A%2F%2Faudit-engine.oathe.ai%2Fapi%2Fbadge%2Foathe-ai%2Flinkedin-growth-engine&style=for-the-badge&logo=data:image/svg%2Bxml;base64,PHN2ZyB4bWxucz0naHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmcnIHZpZXdCb3g9JzAgMCAyNCAyNCcgZmlsbD0nd2hpdGUnPjxwYXRoIGQ9J00xMiAyQzkuMjQgMiA3IDQuMjQgNyA3djNINmMtMS4xIDAtMiAuOS0yIDJ2OGMwIDEuMS45IDIgMiAyaDEyYzEuMSAwIDItLjkgMi0ydi04YzAtMS4xLS45LTItMi0yaC0xVjdjMC0yLjc2LTIuMjQtNS01LTV6bTMgMTBIOVY3YzAtMS42NiAxLjM0LTMgMy0zczMgMS4zNCAzIDN2M3onLz48L3N2Zz4=&labelColor=000000&cacheSeconds=3600)](https://oathe.ai/report/oathe-ai/linkedin-growth-engine)

A Claude Code plugin that drafts, publishes, and learns from LinkedIn posts. Voice-matched. Compliant with LinkedIn 2026 algorithm + policy. Multi-user from day 1. Zero infrastructure (runs on your Mac with your own Claude Code session).

## What it does

- **Drafts posts in your voice** — extracted from 15–25 of your past LinkedIn posts during init
- **Researches trends weekly** — RSS, HN, Reddit, GitHub, Product Hunt, plus peer creators' Substack/Bluesky/X-via-Nitter/YouTube. No LinkedIn scraping.
- **Enforces a 2026 compliance + algorithm gate** before you see any draft — no slop phrases, no URLs in body, hook in first 200 chars, voice match ≥4/5
- **Publishes via the official LinkedIn API** (no browser automation on linkedin.com)
- **Learns from engagement** — manually-pasted weekly metrics feed a SQLite database that biases future drafts toward what's worked

## Quickstart

```
# 1. Install the plugin (one-time)
/plugin marketplace add github:oathe-ai/linkedin-growth-engine     # or local path
/plugin install linkedin-growth@<marketplace>

# 2. Configure (one-time — Claude Code will prompt you)
#    You'll need a LinkedIn Developer app (free, self-serve).
#    See "Getting LinkedIn API credentials" below.

# 3. Initialize
/linkedin-growth:init

# 4. Run weekly research
/linkedin-growth:trends

# 5. Draft this week's posts
/linkedin-growth:post --weekly-batch

# 6. Review last week's posts (Sundays)
/linkedin-growth:review-week
```

Steps 4–6 also get registered as scheduled jobs during `/linkedin-growth:init` (you can opt out and run them manually).

## Getting LinkedIn API credentials

1. Go to https://developer.linkedin.com/ and sign in with your LinkedIn account.
2. Create a new app. Pick any "company" (you can use your own personal page or your employer's — LinkedIn just needs a page to associate the app with).
3. On the Auth tab:
   - Copy the **Client ID** and **Client Secret** — you'll paste these into the plugin's `userConfig` at install time.
   - Add `http://localhost:8765/callback` to the **OAuth 2.0 redirect URLs** list. (If you want to change the port, also update `linkedin_redirect_uri` in your plugin config.)
4. On the Products tab, request **"Share on LinkedIn"** — this is auto-approved within seconds. You do NOT need any other products.
5. Run `/linkedin-growth:init` and follow the OAuth prompt.

The plugin stores tokens in your OS keychain (via the plugin's `sensitive: true` `userConfig` fields) and refreshes them automatically before they expire.

## Architecture (one paragraph)

A Claude Code plugin: skills under `skills/`, hooks under `hooks/`, a bundled MCP server under `mcp/linkedin/` (TypeScript) that owns OAuth + posting + rate limits. Per-user state (voice profile, learnings DB, drafts, generated images) lives in `${CLAUDE_PLUGIN_DATA}/linkedin-growth/` — survives plugin updates, isolated per user. Plugin code is read-only on the user's machine; mutable state is only in plugin-data.

## What this plugin will NOT do

- Will never navigate to `linkedin.com` via browser automation (Claude in Chrome, Playwright, etc.). This is enforced in code. Reason: LinkedIn's UA §8.2 + Prohibited Software list + active extension fingerprinting (BrowserGate, 2026) put your account at material risk.
- Will not publish anything without your explicit per-draft approval.
- Will not call paid services without your `userConfig` opt-in.
- Will not exceed 100 LinkedIn API requests/day from your account (headroom under LinkedIn's 150/day cap).

## Skills

| Skill | Purpose |
|---|---|
| `linkedin-init` | First-time setup: OAuth, interview, voice extraction, file generation, smoke test. Re-runnable. |
| `linkedin-trends` | Weekly trend research from sanctioned sources. Never touches linkedin.com. |
| `linkedin-post` | Drafts posts in your voice. Two modes: weekly batch + ad-hoc. Eval gate + approval flow + publish. |
| `linkedin-image` | Generates quote/stat cards via HTML+headless-Chromium. Illustrative imagery via Gemini (your own session). |
| `linkedin-review` | Sunday weekly review: capture metrics, update learnings, surface best-of, quarterly peer-discovery. |

## Privacy

See `PRIVACY.md` for what data the plugin touches on your machine, and how to opt out of optional signal sources (iMessage, browser history, bookmarks).

## Compliance

See `COMPLIANCE.md` for our stance on LinkedIn's UA, the Nov 2025 AI-training opt-out, and why this plugin is deliberately limited in what it does.

## Development

See `DEVELOPING.md`.

## License

MIT. See LICENSE.
