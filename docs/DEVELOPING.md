# Developing — linkedin-growth

For contributors and people forking the plugin.

## Repo layout

See spec §3 in `/Users/shezmalik/.claude/plans/i-m-making-a-linkedin-fancy-bachman.md` for the canonical tree.

Highlights:

```
.claude-plugin/plugin.json     # manifest + userConfig schema
.mcp.json                      # bundles the LinkedIn MCP server
mcp/linkedin/                  # the bundled MCP server (TypeScript/Node)
skills/<name>/SKILL.md         # one per skill
skills/<name>/evals/evals.json # per-skill test cases (skill-creator schema)
hooks/hooks.json               # PostToolUse hook for logging publishes
scripts/                       # bash helpers (db migrate, query, hook, render)
data-templates/                # source-of-truth SQL schemas
docs/                          # README + PRIVACY + COMPLIANCE + this file
```

## Local testing

```sh
# Install MCP server deps
cd mcp/linkedin && npm install && npm run build

# Add the plugin from local path
/plugin marketplace add /Users/you/path/to/linkedin-growth-engine
/plugin install linkedin-growth@local

# Provide a LinkedIn dev app's client_id/client_secret via /plugin reconfigure
# Then run init in a sandbox directory:
mkdir /tmp/lg-test && cd /tmp/lg-test
claude
/linkedin-growth:init
```

Tokens, state, and rate-limit JSON live at `~/.claude/plugins/data/linkedin-growth/`.

## Running the eval suite

Use the `skill-creator` plugin (bundled with the official Claude marketplace) to develop and benchmark each skill.

```sh
# Develop a skill iteration
/skill-creator <path-to-skills/linkedin-post>

# Or run evals directly (script lives in skill-creator's plugin dir)
python -m scripts.run_eval --skill skills/linkedin-post --eval-set skills/linkedin-post/evals/evals.json --iteration 1

# Aggregate results
python -m scripts.aggregate_benchmark <workspace>/iteration-1 --skill-name linkedin-post
```

Outputs land in `<skill>-workspace/iteration-N/`:
- `eval-<name>/with_skill/outputs/` — runs with the skill loaded
- `eval-<name>/without_skill/outputs/` — baseline runs
- `eval-<name>/grading.json` — assertion results
- `benchmark.json` — pass_rate, tokens, duration per configuration

Use `eval-viewer/generate_review.py` to open an HTML view for human qualitative review.

## Description optimization

After each skill stabilizes, run the trigger-description optimizer to maximize "right skill triggers on the right prompts":

```sh
python -m scripts.run_loop \
  --eval-set skills/linkedin-post/evals/trigger-set.json \
  --skill-path skills/linkedin-post \
  --model <session-model-id> \
  --max-iterations 5 \
  --verbose
```

Outputs `best_description`; copy into the skill's frontmatter.

## Releasing

1. Bump `version` in `.claude-plugin/plugin.json`
2. Update `docs/CHANGELOG.md` (TODO if/when we have one)
3. Commit, tag `v0.1.x`, push
4. Users update via `/plugin update linkedin-growth`

## Compliance re-verification (quarterly)

1. Refetch LinkedIn UA + Prohibited Software + AI content guidance pages (see COMPLIANCE.md for URLs)
2. Diff against committed snapshot
3. If material change, update `eval-rules-2026.md`, ship a version

## Where the per-user-only logic lives

Anything user-specific belongs in `${CLAUDE_PLUGIN_DATA}/linkedin-growth/`. The plugin source tree (`skills/`, `agents/`, `mcp/`, `scripts/`) is universal. If you find yourself writing user-specific defaults into the plugin source, push them into the `linkedin-init` interview answers and template substitution instead.

## Known fragilities

- Gemini's UI changes occasionally; the `linkedin-image` illustrative path uses DOM selectors that may break (see `skills/linkedin-image/SKILL.md` for the path).
- Nitter instances rotate; if `nitter.net` goes down, the trends skill should fall back to other public Nitter mirrors (TODO: implement fallback list).
- LinkedIn API versioning: we currently send `LinkedIn-Version: 202504`. Update annually per Microsoft Learn's versioning policy.

## Pull request expectations

- Run the eval suite for any skill you modify. PR description must include the before/after benchmark numbers.
- Compliance-sensitive changes (eval-rules, anything touching the linkedin-trends source allowlist) require a paragraph in the PR explaining the compliance impact.
- TypeScript: build must pass with no warnings (`npm run build`).
