# Changelog

## 2026-06-05 — last revised
- Hardened the schedulers: scripts now `export PATH` so the headless Claude process and its child
  hooks resolve under launchd's minimal PATH; stopped merging stderr into the brief (`2>&1` removed
  from the capture) and added a defensive `sed` strip so diagnostic/hook noise can never reach Slack.
- Email-brief agent: switched to runtime account discovery (`composio link gmail --list`) so a stale
  hardcoded list can't silently drop an inbox.

## Earlier
- Reply-listener added: two-way Slack control surface (inbox cleanup + email Q&A), polled every 5 min.
- News brief added (RSS → Haiku summaries) posting to the same channel.
- Moved from a cloud routine to local launchd (Composio API blocked the routine sandbox's egress IP).
- Email brief: multi-account fan-out + single cross-account synthesis under 100 words.

_Dates reflect when the behavior was last changed in the author's live setup._
