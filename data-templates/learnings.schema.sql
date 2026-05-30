-- learnings.db schema — source of truth for ${CLAUDE_PLUGIN_DATA}/linkedin-growth/learnings.db
-- Initialized by /linkedin-init step 4; migrated by scripts/db-migrate.sh.
-- Per spec §8.

PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS posts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  ts TEXT NOT NULL,
  topic TEXT NOT NULL,
  topic_family TEXT,
  format TEXT NOT NULL CHECK (format IN ('text', 'single_image', 'multi_image', 'poll')),
  text TEXT NOT NULL,
  char_count INTEGER,
  hook_first_200 TEXT,
  hook_pattern TEXT,
  hashtags TEXT,
  visibility TEXT DEFAULT 'PUBLIC',
  post_urn TEXT UNIQUE,
  post_url TEXT,
  metrics_24h_json TEXT,
  metrics_7d_json TEXT,
  draft_id TEXT,
  eval_results_json TEXT,
  notes TEXT,
  persona_fit_notes TEXT,                -- v0.2 — captured during /linkedin-review step 4.5
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS topics_seen (
  topic_family TEXT PRIMARY KEY,
  last_posted TEXT,
  post_count INTEGER DEFAULT 0,
  avg_engagement_24h REAL,
  avg_engagement_7d REAL,
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS hook_patterns (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  pattern_label TEXT NOT NULL,
  post_id INTEGER REFERENCES posts(id) ON DELETE CASCADE,
  engagement_score_7d REAL,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS peer_signal (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  source TEXT NOT NULL,
  signal_ts TEXT NOT NULL,
  url TEXT,
  title TEXT,
  notes TEXT,
  ingested_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS schema_meta (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

INSERT OR REPLACE INTO schema_meta (key, value) VALUES ('schema_version', '2');
INSERT OR REPLACE INTO schema_meta (key, value) VALUES ('initialized_at', datetime('now'));

CREATE INDEX IF NOT EXISTS idx_posts_ts ON posts(ts);
CREATE INDEX IF NOT EXISTS idx_posts_topic ON posts(topic);
CREATE INDEX IF NOT EXISTS idx_posts_topic_family ON posts(topic_family);
CREATE INDEX IF NOT EXISTS idx_peer_signal_ts ON peer_signal(signal_ts);
CREATE INDEX IF NOT EXISTS idx_peer_signal_source ON peer_signal(source);
CREATE INDEX IF NOT EXISTS idx_hook_patterns_label ON hook_patterns(pattern_label);
