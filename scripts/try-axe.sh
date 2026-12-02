#!/usr/bin/env bash
# Best-effort real tap. Never fail the job if axe/idb cannot be installed.
set -u
UDID="${1:-}"
OUT="${2:-artifacts/axe.txt}"
: > "$OUT"
{
  echo "=== which axe idb ==="
  command -v axe || true
  command -v idb || true
  if ! command -v axe >/dev/null 2>&1; then
    echo "trying brew install axe / facebook/fb/idb-companion"
    brew install axe 2>&1 || brew install facebook/fb/idb-companion 2>&1 || true
  fi
  command -v axe || true
  command -v idb || true
  if command -v axe >/dev/null 2>&1; then
    echo "=== axe describe ==="
    axe describe --udid "$UDID" 2>&1 | head -200
    # Try a few possible labels from the app (yeet pad / debug play)
    axe tap --udid "$UDID" --text yeet 2>&1 || axe tap --udid "$UDID" --label yeet 2>&1 || true
  elif command -v idb >/dev/null 2>&1; then
    echo "=== idb ui describe ==="
    idb ui describe-all --udid "$UDID" 2>&1 | head -200
    idb ui tap --udid "$UDID" --name yeet 2>&1 || true
  else
    echo "axe/idb not available; relying on debug deep link"
  fi
} >> "$OUT" 2>&1 || true
