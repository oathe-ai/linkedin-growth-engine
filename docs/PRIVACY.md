# Privacy — linkedin-growth

What this plugin touches on your machine, where data lives, and how to opt out of optional sources.

## TL;DR

- Everything runs **on your machine** — no plugin-author server, no telemetry
- LinkedIn OAuth tokens live in **your OS keychain**
- Per-user state (voice profile, drafts, learnings DB) lives in **`~/.claude/plugins/data/linkedin-growth/`**
- Tier-1 signal sources (iMessage, browser history, bookmarks) are **opt-in, off by default**
- The plugin **never navigates to linkedin.com** via browser automation

## What's read, by category

### 1. LinkedIn (via official API only)

- Your own profile (`/v2/userinfo`) — once during init to obtain your `person_urn`
- Posts you publish through this plugin (`POST /rest/posts`)
- **Not read:** anyone else's posts, your feed, your network, message history
- **Cannot read:** post analytics — LinkedIn's consumer API restricts `r_member_social` to approved partners; that's why we ask you to paste metrics manually in `/review-week`

### 2. Your own machine (opt-in only, off by default)

Set these `userConfig` flags to `true` to enable. You can opt out at any time via `/plugin reconfigure linkedin-growth`.

| Source | What's read | Setting |
|---|---|---|
| iMessage `chat.db` | Messages from the last 7 days containing `linkedin.com/posts/` URLs. Only the URL + timestamp + sender ID. Not message content. | `enable_imessage_signal` |
| Safari history `History.db` | URLs visited in last 7 days on `linkedin.com/posts/`. Visit count. Not full browsing history. | `enable_browser_history` + `safari_history_db_path` |
| Chrome history | Same as Safari. | `enable_browser_history` + `chrome_history_db_path` |
| Safari/Chrome bookmarks | LinkedIn URLs you've bookmarked. | `enable_browser_bookmarks` |

These read-only queries surface in `${CLAUDE_PLUGIN_DATA}/linkedin-growth/learnings.db.peer_signal`. The plugin never opens any of these URLs in a browser — it only knows them as text.

### 3. The internet (always on)

- RSS feeds you list in `sources.yaml` (industry/news/arxiv/peer creators' blogs)
- Hacker News public API
- Reddit public JSON endpoints (no auth)
- GitHub trending public HTML
- Product Hunt public HTML
- Nitter / Bluesky / Mastodon / YouTube Data API for peer creators

Each fetch is a vanilla HTTP request from your machine. No middleman.

### 4. Gemini (only for illustrative image gen)

When you ask for an illustrative image, the plugin opens `https://gemini.google.com/` in your existing Chrome session (via Claude in Chrome). You're using your own Gemini account — same as if you typed the prompt yourself. The plugin then saves the resulting image locally.

If you don't want this, skip illustrative imagery and use quote/stat cards (rendered locally, no network).

## What's stored, where

| Data | Location | Survives plugin updates? |
|---|---|---|
| LinkedIn OAuth tokens | OS keychain via `userConfig sensitive: true` | Yes |
| LinkedIn refresh tokens | OS keychain | Yes |
| Voice profile, growth playbook, eval rules | `~/.claude/plugins/data/linkedin-growth/*.md` | Yes |
| Voice samples (your pasted posts) | `~/.claude/plugins/data/linkedin-growth/voice_samples/` | Yes |
| Drafts | `~/.claude/plugins/data/linkedin-growth/drafts/YYYY-W##/` | Yes |
| Learnings DB | `~/.claude/plugins/data/linkedin-growth/learnings.db` | Yes |
| Generated images | `~/.claude/plugins/data/linkedin-growth/assets/generated/` | Yes |
| Trends reports | `~/.claude/plugins/data/linkedin-growth/trends/YYYY-W##.md` | Yes |
| Rate-limit accounting | `~/.claude/plugins/data/linkedin-growth/rate-limits.json` | Yes |

To wipe everything: `rm -rf ~/.claude/plugins/data/linkedin-growth/` (does NOT remove keychain tokens — see below).

To wipe tokens: `/plugin reconfigure linkedin-growth` and set `linkedin_access_token` / `linkedin_refresh_token` to empty, or remove the plugin via `/plugin uninstall linkedin-growth` (without `--keep-data` if you want to wipe everything).

## Data NOT collected

- No telemetry sent to the plugin author
- No data sent anywhere outside the services listed above
- No analytics on your prompting behavior
- No tracking pixels, no IDs, no usage logs sent off-machine

## A note on Claude Code itself

The plugin runs inside Claude Code, which means Anthropic's standard privacy terms apply to your conversations with the assistant. The plugin author has no special visibility into them.

## If something feels wrong

Open a GitHub issue at https://github.com/shez/linkedin-growth/issues with the scenario. Privacy concerns get triaged first.
