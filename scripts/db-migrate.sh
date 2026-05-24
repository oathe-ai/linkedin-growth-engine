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

# Future migrations land here:
# if [ "$current_version" -lt 2 ]; then
#   sqlite3 "$DB_PATH" < "$PLUGIN_ROOT/data-templates/migrations/002-name.sql"
#   sqlite3 "$DB_PATH" "INSERT OR REPLACE INTO schema_meta VALUES ('schema_version', '2')"
# fi

echo "[db-migrate] up to date"
