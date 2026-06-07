# Setup

macOS. ~15 minutes.

## 1. Prerequisites
- [Claude Code](https://claude.com/claude-code) installed + signed in: `claude --version`
- [Composio CLI](https://composio.dev): installed at `~/.composio/composio`, then `composio login`
- `jq` and `python3` available (`brew install jq`; python3 ships with macOS / Homebrew)

## 2. Connect Gmail + Slack through Composio
```bash
# Link each Gmail inbox you want scanned (run once per account; opens a browser OAuth):
composio link gmail

# Link Slack (the account that will POST as you):
composio link slack

# Confirm + grab your connected Gmail account IDs (the ca_... values):
composio link gmail --list
```

## 3. Configure
```bash
cp config.example.sh config.sh
```
Edit `config.sh`:
- `SLACK_CHANNEL` — the channel name to post into (create a **private, single-user** channel, e.g. `#daily-brief`)
- `SLACK_CHANNEL_ID` — the channel's ID (Slack → channel name → **View channel details** → bottom). Needed by the listener.
- `GMAIL_ACCOUNTS` — `ca_id|email` pairs from step 2 (optional; the agent can auto-discover too)
- `NEWS_FEEDS` — your RSS feeds

## 4. Install the email-brief sub-agent
```bash
cp agents/daily-email-brief.md ~/.claude/agents/
```
(Open it once and confirm the account section matches how you want discovery to work.)

## 5. Smoke-test each piece manually (before scheduling)
```bash
bash bin/daily-brief.sh   ;  tail -n 40 ~/.local/share/daily-brief/run.log
bash bin/news-brief.sh    ;  tail -n 40 ~/.local/share/daily-brief/news-run.log
bash bin/daily-brief-listener.sh  # reply to the brief in Slack first, then run this
```
You should see the briefs land in your Slack channel and `"successful": true` in the logs.

## 6. Schedule with launchd
```bash
# Edit each plist in launchd/: replace USERNAME and the /path/to/ with real absolute paths.
cp launchd/com.example.daily-brief.plist          ~/Library/LaunchAgents/
cp launchd/com.example.news-brief.plist           ~/Library/LaunchAgents/
cp launchd/com.example.daily-brief-listener.plist ~/Library/LaunchAgents/   # optional (two-way replies)

for f in daily-brief news-brief daily-brief-listener; do
  launchctl bootstrap gui/$UID ~/Library/LaunchAgents/com.example.$f.plist
done
launchctl list | grep example   # verify loaded
```

## Common operations
```bash
# Manual run
bash bin/daily-brief.sh

# Reload after editing a plist
launchctl bootout  gui/$UID/com.example.daily-brief
launchctl bootstrap gui/$UID ~/Library/LaunchAgents/com.example.daily-brief.plist

# Disable
launchctl bootout gui/$UID/com.example.daily-brief

# If Slack posting breaks (Composio schema drift):
composio execute SLACK_SEND_MESSAGE --get-schema | head -40
```
