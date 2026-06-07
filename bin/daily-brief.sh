#!/bin/bash
# Daily EMAIL brief → Slack.
# Invokes the `daily-email-brief` Claude Code sub-agent (which fans out across your
# connected Gmail accounts via Composio and writes a single <100-word brief), then
# posts it to Slack via Composio. Scheduled by launchd Mon–Fri (see launchd/).
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$DIR/config.sh"
# launchd runs with a minimal PATH; add Homebrew so the headless claude process and
# any child hooks (e.g. node-based plugin hooks) resolve. Adjust if Homebrew isn't at /opt/homebrew.
export PATH="/opt/homebrew/bin:$PATH"

LOG="$BRIEF_DATA_DIR/run.log"
mkdir -p "$BRIEF_DATA_DIR"
{
  echo "=== $(date '+%Y-%m-%d %H:%M:%S %Z') run start ==="

  caffeinate -i -t 180 &            # keep the Mac awake for the run (macOS)
  CAFF_PID=$!
  trap "kill $CAFF_PID 2>/dev/null" EXIT

  # Headless Claude Code runs the sub-agent. NOTE: do NOT merge stderr (2>&1) into
  # BRIEF — diagnostic/hook noise must never reach Slack. stderr still hits the log
  # via the block redirect at the end of this script.
  BRIEF=$("$CLAUDE_BIN" -p --permission-mode bypassPermissions "Run my daily email brief")

  if [ -z "$BRIEF" ]; then
    echo "ERROR: empty brief output"
    exit 1
  fi

  # Slack formatting: **bold** → *bold*; leading "- " → "• ".
  BRIEF=$(echo "$BRIEF" | /usr/bin/sed -E -e 's/\*\*([^*]+)\*\*/*\1*/g' -e 's/^([[:space:]]*)- /\1• /')
  # Defensive: strip any stray hook/diagnostic lines that should never reach Slack.
  BRIEF=$(echo "$BRIEF" | /usr/bin/sed -E '/SessionEnd hook|command not found|hook \[/d')

  echo "--- Brief generated ($(echo "$BRIEF" | wc -w | tr -d ' ') words) ---"
  echo "$BRIEF"

  PAYLOAD_FILE=$(mktemp)
  /usr/bin/jq -n --arg ch "$SLACK_CHANNEL" --arg t "$BRIEF" \
      '{channel:$ch, markdown_text:$t}' > "$PAYLOAD_FILE"

  RESULT=$("$COMPOSIO_BIN" execute SLACK_SEND_MESSAGE -d @"$PAYLOAD_FILE" 2>&1)
  rm -f "$PAYLOAD_FILE"

  echo "--- Slack post result ---"
  echo "$RESULT"
  echo "=== done ==="
} >> "$LOG" 2>&1
