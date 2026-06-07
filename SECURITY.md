# Security

## No secrets in this repo
- **No API keys are stored here.** Auth lives in the Composio CLI (`composio login`, stored under
  `~/.composio/`) and in Claude Code's own sign-in. The scripts only *call* those CLIs.
- Your channel ID and account references go in **`config.sh`**, which is **gitignored**. Only
  `config.example.sh` (placeholders) is committed.
- The committed `agents/daily-email-brief.md` uses placeholder accounts (`ca_xxxx`, `you@example.com`)
  and prefers runtime discovery. Don't paste real `ca_...` IDs or emails into committed files.

## Before you publish your own fork — scrub these
Real values that must NEVER be committed:
- Email addresses, Composio account IDs (`ca_...`), Composio API keys (`uak_...`, `ck_...`)
- Slack channel IDs / workspace IDs / tokens
- Anything under `~/.local/share/daily-brief/` (logs can contain email contents)

Quick check before any push:
```bash
git grep -nE 'ca_[A-Za-z0-9]{8}|uak_|ck_[A-Za-z0-9]|xox[bap]-|@gmail\.com|C0[A-Z0-9]{8}' && echo "POTENTIAL SECRET ↑" || echo "clean"
```

## About `--permission-mode bypassPermissions`
The schedulers run Claude Code headless with bypassed permission prompts so they don't hang waiting
for input. That means the scheduled agent can take actions (read inboxes, trash emails, post to Slack)
without asking. Only run scripts you've read. Keep the brief channel **private and single-user** — the
reply-listener acts on whatever is posted there.

## Logs
Run/listener logs under `~/.local/share/daily-brief/` may contain snippets of your email content.
They stay local and are gitignored. Rotate/delete them if that's a concern.
