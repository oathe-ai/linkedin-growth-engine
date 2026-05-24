---
name: linkedin-image
description: Generates LinkedIn post imagery — quote cards, stat callouts, illustrative imagery, and diagrams. Quote and stat cards render via HTML templates and headless Chromium screenshots (deterministic, free, brand-compliant). Illustrative imagery uses Claude in Chrome to navigate gemini.google.com — the user's own Gemini session, so no policy or auth concern. Diagrams render via Mermaid CLI locally. Use this skill when a draft would benefit from an image, when the user requests a graphic, when `linkedin-post` specifies a single_image or multi_image format, or when the user invokes `/linkedin-growth:image`.
---

# linkedin-image

Returns a file path to a generated image. Caller (usually `linkedin-post`) passes the path to the LinkedIn MCP server as `image_path`.

## Inputs

```yaml
asset_type: quote_card | stat_callout | illustrative | diagram
content:
  # for quote_card:
  quote: "..."
  attribution: "..."   # optional
  # for stat_callout:
  primary_text: "..."  # e.g. "$2.4M"
  secondary_text: "..." # e.g. "spent on prior-auth labor in 2025"
  # for illustrative:
  prompt: "..."        # natural-language description of the desired image
  # for diagram:
  mermaid_source: "..."
brand_json_path: "${CLAUDE_PLUGIN_DATA}/linkedin-growth/assets/brand.json"
out_dir: "${CLAUDE_PLUGIN_DATA}/linkedin-growth/assets/generated/"
slug: "2026-W21-01-healthcare-ehr"   # used in the output filename
```

## Process by asset type

### `quote_card` and `stat_callout` — HTML + headless Chromium

1. Read `brand.json` for colors, fonts, logo path.
2. Load `templates/quote-card.html` or `templates/stat-card.html`.
3. Substitute variables (`{{quote}}`, `{{primary_text}}`, etc.) and brand values.
4. Render via `${CLAUDE_PLUGIN_ROOT}/scripts/render-card.sh <filled-html> <out_path>`.
5. The script invokes Puppeteer (Node) or `chromium --headless` with `--screenshot=<path> --window-size=1080,1080`.
6. Output: 1080×1080 PNG saved to `${out_dir}/{{ts}}-{{slug}}.png`.
7. Return path.

### `illustrative` — `/chrome` → Gemini

Use the Claude in Chrome MCP tools. THIS IS THE ONE CASE where `/chrome` IS allowed (target is `gemini.google.com`, never `linkedin.com`).

1. Open `https://gemini.google.com/` (if user isn't logged in, ask them to log in in the browser tab first; the extension uses their session).
2. Enter a prompt assembled from the `content.prompt` + brand-anchor sentence from `brand.json` (e.g. "Style: clean editorial illustration, healthcare-enterprise palette, no stock-photo aesthetic, no people unless specified.")
3. Wait for Gemini to generate (typically 10–30s; poll for the image element).
4. Right-click → save image; or use the screenshot tool on the image element; save to `${out_dir}/{{ts}}-{{slug}}.png`.
5. Return path.

Known fragility (documented in PRIVACY.md): Gemini's UI changes occasionally; selectors may need updating. If the flow times out (>60s), surface the error to the user with a "skip image / try again / use a different asset_type" prompt.

### `diagram` — Mermaid CLI

1. Confirm `mmdc` (mermaid-cli) is installed. If not, instruct the user to `npm install -g @mermaid-js/mermaid-cli`.
2. Write `content.mermaid_source` to a temp `.mmd` file.
3. Run: `mmdc -i temp.mmd -o ${out_dir}/{{ts}}-{{slug}}.png -b transparent -w 1080 -H 1080`.
4. Apply brand colors via `--theme custom --themeCSS <path>` referencing `templates/mermaid-brand.css`.
5. Return path.

## Output schema

```json
{
  "asset_type": "quote_card",
  "image_path": "/abs/path/to/2026-05-23T08-12-00-2026-W21-01-healthcare-ehr.png",
  "width": 1080,
  "height": 1080,
  "bytes": 142893,
  "alt_text_suggestion": "Quote card: 'X' attributed to Y"
}
```

The caller uses `image_path` as the LinkedIn MCP `image_path` arg and `alt_text_suggestion` as the `image_alt_text` (user can edit before publish).

## Validation

Before returning, verify:
- File exists at `image_path`
- File is non-empty (`size > 0`)
- File starts with PNG magic bytes (`\x89PNG`) — basic format sanity check

If any check fails, raise an error rather than returning a broken path.

## What this skill does NOT do

- Does not navigate to `linkedin.com` ever (only Gemini for illustrative).
- Does not call paid image APIs in v1 (Replicate, OpenAI, etc.). If we add a BYO image MCP in v1.1, it'll be a separate code path.
- Does not auto-attach images to posts — only returns paths. `linkedin-post` decides whether to use them.

## References

- Brand contract: `${CLAUDE_PLUGIN_DATA}/linkedin-growth/assets/brand.json`
- Templates: `templates/quote-card.html`, `templates/stat-card.html`
- Renderer: `${CLAUDE_PLUGIN_ROOT}/scripts/render-card.sh`
