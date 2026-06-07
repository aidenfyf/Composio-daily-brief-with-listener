#!/bin/bash
# Daily NEWS brief → Slack.
# Pulls top items from a few RSS feeds, has Claude (Haiku, for cost) summarize each
# into a 15-word bullet, posts to the same Slack channel. Scheduled by launchd
# (e.g. 1 hour after the email brief).
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$DIR/config.sh"
export PATH="/opt/homebrew/bin:$PATH"   # ensure headless claude + child hooks resolve under launchd's minimal PATH

LOG="$BRIEF_DATA_DIR/news-run.log"
mkdir -p "$BRIEF_DATA_DIR"
{
  echo "=== $(date '+%Y-%m-%d %H:%M:%S %Z') news-brief start ==="

  caffeinate -i -t 180 &
  CAFF_PID=$!
  trap "kill $CAFF_PID 2>/dev/null" EXIT

  # Render the feed list for the Python fetcher (one "Label|URL" per line).
  FEEDS_TXT=$(printf '%s\n' "${NEWS_FEEDS[@]}")

  FEEDS_PARSED=$(FEEDS_TXT="$FEEDS_TXT" /usr/bin/python3 - <<'PYEOF'
import os, urllib.request, xml.etree.ElementTree as ET, re
from html import unescape

FEEDS = [tuple(line.split("|", 1)) for line in os.environ["FEEDS_TXT"].splitlines() if "|" in line]
ITEMS_PER_FEED = 2

def strip_html(s):
    return unescape(re.sub(r"<[^>]+>", "", s or "")).strip()

out = []
for label, url in FEEDS:
    try:
        # Safari-ish UA bypasses bot-detection on some Cloudflare-fronted feeds (e.g. Wired).
        req = urllib.request.Request(url, headers={
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Safari/605.1.15",
            "Accept": "application/rss+xml, application/xml, text/xml, */*",
        })
        with urllib.request.urlopen(req, timeout=15) as r:
            data = r.read()
        items = ET.fromstring(data).findall(".//item")[:ITEMS_PER_FEED]
        out.append(f"### {label} — {url}")
        for it in items:
            title = strip_html((it.findtext("title") or "").strip())
            link = (it.findtext("link") or "").strip()
            desc = strip_html((it.findtext("description") or "").strip())[:240]
            out.append(f"- [{label}] {title}")
            if desc and desc.lower() != title.lower():
                out.append(f"    {desc}")
            if link:
                out.append(f"    {link}")
        out.append("")
    except Exception as e:
        out.append(f"### {label} — FETCH FAILED: {e}")
        out.append("")
print("\n".join(out))
PYEOF
)

  echo "--- Parsed feed items ($(echo "$FEEDS_PARSED" | wc -l | tr -d ' ') lines) ---"

  PROMPT="Below are the top 2 items from each RSS feed. Summarize each into a concise 15-word bullet, grouped by source.

Format EXACTLY (preserve blank lines between source groups):
🗞️ News Brief — $(date '+%B %-d, %Y')

*<Source 1>*
• <15-word summary of item 1>
• <15-word summary of item 2>

(...repeat one bold section per source, in the order given...)

Sources: <comma-separated source labels>

Hard rules:
- Each summary is 15 words (12-17 acceptable). COUNT the words.
- Use bullet character • not -
- Preserve item order within each source (item 1 = first in feed)
- If a source FETCH FAILED, skip its section and note '(N/A: <Source>)' on the Sources line
- No preamble, no closing remarks, just the brief

Items:
$FEEDS_PARSED"

  # Do NOT merge stderr into BRIEF (keeps hook/diagnostic noise out of Slack).
  BRIEF=$("$CLAUDE_BIN" -p --permission-mode bypassPermissions --model "$NEWS_MODEL" "$PROMPT")

  if [ -z "$BRIEF" ]; then
    echo "ERROR: empty brief output"
    exit 1
  fi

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
