#!/usr/bin/env bash
# Idempotent migration runner. Creates learnings.db from schema if missing,
# applies any pending migrations otherwise.
# Usage: db-migrate.sh
# Env: PLUGIN_DATA (default ~/.claude/plugins/data/linkedin-growth)

set -euo pipefail

PLUGIN_DATA="${PLUGIN_DATA:-$HOME/.claude/plugins/data/linkedin-growth}"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
DB_PATH="$PLUGIN_DATA/learnings.db"
SCHEMA="$PLUGIN_ROOT/data-templates/learnings.schema.sql"

mkdir -p "$PLUGIN_DATA"

if [ ! -f "$DB_PATH" ]; then
  echo "[db-migrate] initializing $DB_PATH from $SCHEMA"
  sqlite3 "$DB_PATH" < "$SCHEMA"
  echo "[db-migrate] initialized"
  exit 0
fi

current_version=$(sqlite3 "$DB_PATH" "SELECT value FROM schema_meta WHERE key='schema_version'" 2>/dev/null || echo "0")
echo "[db-migrate] current schema_version=$current_version"

# v0.2 — add posts.persona_fit_notes column (captured during /linkedin-review)
if [ "$current_version" -lt 2 ]; then
  if ! sqlite3 "$DB_PATH" "SELECT persona_fit_notes FROM posts LIMIT 0" >/dev/null 2>&1; then
    echo "[db-migrate] applying v2: ALTER TABLE posts ADD COLUMN persona_fit_notes TEXT"
    sqlite3 "$DB_PATH" "ALTER TABLE posts ADD COLUMN persona_fit_notes TEXT"
  fi
  sqlite3 "$DB_PATH" "INSERT OR REPLACE INTO schema_meta (key, value) VALUES ('schema_version', '2')"
  echo "[db-migrate] v2 applied"
fi

echo "[db-migrate] up to date"
