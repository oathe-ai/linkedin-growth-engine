# Format priority — how the drafter picks a format

Per Metricool 2026 + practitioner reports, average engagement on personal-feed posts ranks roughly:

1. **Multi-image (2–4 images)** — top engagement. Use when the post can naturally split into image-sized chunks (steps, frames, before/after, list).
2. **Text post 800–1,200 chars** — second. Best for analysis, opinion, narrative.
3. **Single-image with text** — third. Use for quote cards, stat callouts, screenshots.
4. **Poll (3 options, 7 days)** — fourth. Use sparingly — feels lower-effort if overused.
5. **Plain short text (<500 chars)** — last resort. Only when brevity is the point.

## Biasing rules

- If the user's `format_performance` query result shows a clear winner for the **topic family**, override the global priority.
- If the topic involves data, prefer single-image (stat card) or multi-image (chart series).
- If the topic is a hot take or opinion, prefer text post (no image — image dilutes the rhetorical force).
- If the topic invites disagreement, consider a poll.
- Do not use a multi-image post unless you can describe each image specifically — vague "decorative images" tank engagement.

## When to use no image

Default to no image when:

- The user's voice samples are predominantly text-only
- The topic is sensitive (healthcare, policy) where images could mislead
- You can't justify each image's purpose

## Image asset call pattern

When the drafter chooses a format that needs an image, it invokes the `linkedin-image` skill with:

```yaml
asset_type: quote_card | stat_callout | illustrative | diagram
content:
  primary_text: "..."
  secondary_text: "..."  # for stat cards
brand:
  source: ${CLAUDE_PLUGIN_DATA}/linkedin-growth/assets/brand.json
out_dir: ${CLAUDE_PLUGIN_DATA}/linkedin-growth/assets/generated/
```

The image skill returns a file path, which the drafter records in the draft frontmatter and uses as the `image_path` arg on publish.
