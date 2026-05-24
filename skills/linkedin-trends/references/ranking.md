# Ranking formula — trends skill

Each candidate item gets a score. Higher score = higher rank = more likely to appear in the weekly report.

## Components

### momentum

A measure of "is this rising right now":

```
recency_score = max(0, 1 - (age_in_hours / 168))   # 168 = 7 days
engagement_score =
  if source in {hn, reddit}: log10(points + 1) / log10(1000)   # clipped to [0, 1]
  if source in {bluesky, nitter, mastodon}: log10(likes + reposts + 1) / log10(500)
  if source in {substack, beehiiv}: 0.7 if recent post else 0.5
  if source in {imessage, safari, chrome, bookmark}: 0.8   # user-curated > algorithmic
  if source in {github_trending}: 0.6
  default: 0.5

momentum = recency_score * engagement_score
```

### user_fit

How well the item matches the user's topic mix:

```
match_weight = 0
for each topic_family in growth_playbook.topic_mix:
    if item_topic_family == topic_family:
        match_weight = topic_mix[topic_family].weight / 100   # weight is %, normalize to [0,1]
        break
    elif fuzzy_match(item.title, topic_family):
        match_weight = 0.5 * (topic_mix[topic_family].weight / 100)
        break

user_fit = 0.5 + match_weight   # baseline 0.5 so off-mix items can still surface if very hot
```

### saturation_penalty

Discourages clustering from one source:

```
count_so_far = number of items already in the batch from the same source
saturation_penalty = max(0.1, 1.0 - (count_so_far / 5))   # floor at 0.1
```

### final score

```
score = momentum * user_fit * saturation_penalty
```

## Topic family inference

For items without an explicit topic family (most RSS items), infer:

1. Tokenize title + summary.
2. Compute TF-IDF against each topic family's keywords (stored in sources.yaml or growth-playbook).
3. Highest-scoring family wins; if all scores below threshold, `topic_family = "other"`.

For now this is heuristic. Future v1.1: small embedding-based classifier.

## Display

The trends report shows score to 2 decimal places next to each item, so the user can sanity-check the ranking.

## When the formula misranks

If the user reviews a week's drafts and notices the trends report missed something obvious or surfaced noise, that's a feedback signal. We don't auto-tune the formula yet — but `/linkedin-growth:review-week` asks "anything in trends/YYYY-W##.md you wished I'd ranked differently?" and records the answer in `notes.md`. After 4 weeks of feedback, manually adjust the weights or thresholds.
