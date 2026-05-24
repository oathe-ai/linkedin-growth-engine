#!/usr/bin/env bash
# Named queries against learnings.db. Returns JSON for parsing by callers.
# Usage: query-learnings.sh <query-name> [args...]
#   top_hooks_by_topic_family <topic_family> [limit]
#   recent_posts [limit]
#   format_performance
#   topic_recency <topic_family>
#   posts_needing_metrics [days_back]
#   topic_mix_last_n_weeks <weeks>

set -euo pipefail

PLUGIN_DATA="${PLUGIN_DATA:-$HOME/.claude/plugins/data/linkedin-growth}"
DB="$PLUGIN_DATA/learnings.db"

if [ ! -f "$DB" ]; then
  echo '{"error":"learnings.db not found — run /linkedin-growth:init first","db_path":"'$DB'"}' >&2
  exit 1
fi

query="$1"; shift || true

case "$query" in
  top_hooks_by_topic_family)
    family="$1"; limit="${2:-5}"
    sqlite3 -json "$DB" "
      SELECT p.hook_pattern, p.hook_first_200, p.post_url, hp.engagement_score_7d
      FROM hook_patterns hp
      JOIN posts p ON p.id = hp.post_id
      WHERE p.topic_family = '$family'
        AND p.ts >= datetime('now','-90 days')
        AND hp.engagement_score_7d IS NOT NULL
      ORDER BY hp.engagement_score_7d DESC
      LIMIT $limit"
    ;;
  recent_posts)
    limit="${1:-10}"
    sqlite3 -json "$DB" "
      SELECT id, ts, topic, topic_family, format, hook_first_200, post_url
      FROM posts ORDER BY ts DESC LIMIT $limit"
    ;;
  format_performance)
    sqlite3 -json "$DB" "
      SELECT format, COUNT(*) AS n,
             AVG(CAST(json_extract(metrics_7d_json,'$.impressions') AS REAL)) AS avg_impressions_7d,
             AVG(CAST(json_extract(metrics_7d_json,'$.reactions')   AS REAL)) AS avg_reactions_7d
      FROM posts WHERE metrics_7d_json IS NOT NULL GROUP BY format"
    ;;
  topic_recency)
    family="$1"
    sqlite3 -json "$DB" "
      SELECT topic_family, last_posted, post_count, avg_engagement_7d
      FROM topics_seen WHERE topic_family = '$family'"
    ;;
  posts_needing_metrics)
    days="${1:-7}"
    sqlite3 -json "$DB" "
      SELECT id, ts, topic, post_url
      FROM posts
      WHERE metrics_24h_json IS NULL
        AND ts < datetime('now','-1 day')
        AND ts >= datetime('now','-$days days')
      ORDER BY ts ASC"
    ;;
  topic_mix_last_n_weeks)
    weeks="${1:-4}"
    sqlite3 -json "$DB" "
      SELECT topic_family, COUNT(*) AS posts, MAX(ts) AS last_posted
      FROM posts
      WHERE ts >= datetime('now','-$((weeks * 7)) days')
      GROUP BY topic_family"
    ;;
  *)
    echo "{\"error\":\"unknown query: $query\"}" >&2
    exit 1
    ;;
esac
