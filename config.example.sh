#!/bin/bash
# ──────────────────────────────────────────────────────────────────────────────
# Copy this file to `config.sh` and fill in your values.
#   cp config.example.sh config.sh
# `config.sh` is gitignored — it holds your channel + account references.
# NOTE: no API keys live here. Auth is handled by the Composio CLI login
#       (`composio login`) and stored under ~/.composio — never committed.
# ──────────────────────────────────────────────────────────────────────────────

# Where logs + state live (created automatically).
BRIEF_DATA_DIR="$HOME/.local/share/daily-brief"

# Binaries (leave as-is unless yours are elsewhere).
CLAUDE_BIN="$(command -v claude || echo /opt/homebrew/bin/claude)"
COMPOSIO_BIN="$HOME/.composio/composio"

# Slack channel to post into.
SLACK_CHANNEL="daily-brief"          # channel NAME (used by the post step)
SLACK_CHANNEL_ID="C0XXXXXXXXX"       # channel ID (the reply-listener needs this; copy it from Slack → channel details)

# Model for the news brief (cheap + fast). The email brief uses your default Claude Code model.
NEWS_MODEL="claude-haiku-4-5-20251001"

# RSS feeds for the news brief: "Label|URL", top 2 items each.
NEWS_FEEDS=(
  "HackerNews|https://news.ycombinator.com/rss"
  "TechCrunch|https://techcrunch.com/feed/"
  "Wired AI|https://www.wired.com/feed/tag/ai/latest/rss"
)

# Gmail accounts to scan, as "composio_account_id|email" pairs.
# Discover your connected account IDs with:  composio link gmail --list
# (The email-brief agent can ALSO auto-discover these at runtime — see agents/daily-email-brief.md —
#  so this list is mainly for reference / the listener.)
GMAIL_ACCOUNTS=(
  "ca_xxxxxxxxxxxx|you@example.com"
  "ca_yyyyyyyyyyyy|you-two@example.com"
)
