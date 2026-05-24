# Hook patterns — first-200-character openers that work

The first 200 chars determine whether the rest gets read. R5 requires the hook contain at least one of: specific number, genuine question, contrarian claim, or specific event/anecdote opener.

## Patterns (ranked by avg engagement across LinkedIn 2026 research)

### 1. Specific number opener — `specific-number`
> "3 hospitals tried switching from Epic to a cloud-native EHR last quarter. None finished the migration."
> "$2.4M is what we spent on prior-auth labor last year. Then we measured what it actually prevented."

Diagnostic: contains a digit + a specific noun. Don't write "many" / "several" — write the number.

### 2. Contrarian opener — `contrarian`
> "Unpopular take: most digital-health pilots fail because the leadership is too senior, not too junior."
> "Everyone's talking about AI scribes. Nobody's talking about what happens when one is wrong."

Diagnostic: opens with a claim against the reader's prior. Avoid "hot take:" framing — overused. Lead with the substance.

### 3. Specific event/anecdote opener — `personal-story`
> "Last Tuesday I sat across from a CMO who had just killed a 2-year platform project."
> "During the demo, the buyer stopped me at slide 3 and asked: how does this not get rolled into Epic next year?"

Diagnostic: opens with a particular moment, named role, specific time. NOT "I was talking to a customer recently" — that's a non-specific anecdote.

### 4. Genuine question opener — `question`
> "What would convince a 50-year-old radiologist that the AI assist isn't going to replace them?"
> "When was the last time your org actually retired a tool you used to call mission-critical?"

Diagnostic: ends in `?`, can't be answered yes/no, no rhetorical setup. Reader should think before answering.

## Anti-patterns to suppress

Reject the following first-200-char openers in any generated draft:

- "I'm humbled to..." / "Blessed to announce..."
- "Excited to share..."
- "Here are X lessons I learned..."
- "In today's [adjective] world..."
- "Let me tell you about..."
- "Imagine this..."
- "Picture this..."
- Long throat-clearing before the substance ("So I was thinking about X, and I realized Y, and I wanted to share Z with all of you...")

## Drafter behavior

For each draft, the drafter:

1. Picks one of the 4 patterns based on the topic and format
2. Verifies the opener passes R5 (heuristic regex)
3. Records the chosen pattern as `hook_pattern` in the draft frontmatter and (later) `posts.hook_pattern` in learnings.db
4. Avoids the same pattern twice in one weekly batch (variety)

The hook_pattern column in learnings.db enables the `top_hooks_by_topic_family` query — the drafter uses it to bias hook selection toward what's worked for similar topics.
