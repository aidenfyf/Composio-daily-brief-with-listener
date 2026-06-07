# Composio Daily Brief with Listener — a personal "stay in the loop" system

> A working setup that posts a **daily email brief** and a **daily news brief** to a private
> Slack channel every weekday morning — and lets me **reply to the brief in Slack** to clean my
> inbox or ask questions about specific emails, without ever opening Gmail.
>
> Built on **Claude Code (headless) + Composio + Slack + launchd**. macOS.
>
> **Last revised: 2026-06-05.**

This is a **use-case / reference**, not a product. It's the exact shape of what I run for myself,
sanitized. The goal it solves: I want to feel *in the loop* M–F — what's in my inboxes, what's in
the news — **without scrolling**. One glance at one Slack channel and I'm caught up, then I get back
to work. It has genuinely killed most of my morning email/news doomscrolling.

## Demo

![Daily email brief, news brief, and the two-way reply listener — in Slack](docs/demo.png)

*Synthetic mockup with placeholder data (no real names, senders, emails, or content). The bottom thread shows the listener: reply to the brief and it answers in-thread.*

## What makes this different from the "official" examples

Composio ships a basic [Daily Morning Brief](https://composio.dev/use-case/daily-morning-brief) /
[Background Agent](https://docs.composio.dev/cookbooks/background-agent) (single account → Slack
digest on cron), and the `claude -p` + cron pattern is well-trodden. What I added to make it *mine*:

1. **Multi-inbox fan-out.** It scans *all* my connected Gmail accounts in parallel and synthesizes
   **one** cross-account brief grouped by signal (Top Priority / Action / Notable / Quiet), not a
   per-account dump.
2. **A two-way Slack control surface (the reply-listener).** This is the part I'm proudest of. I can
   reply *under the brief* with things like:
   - *"trash everything from Calendly this week"* → it cleans those across all inboxes and replies with counts.
   - *"what's the link in the Stripe email?"* → it finds the email, follows the tracking redirect, and replies with the real URL.
   Claude classifies each reply (cleanup / Q&A / help), acts, and answers in-thread. Slack becomes a
   tiny command line for my inbox.
3. **A second news brief** (RSS → Haiku summaries) so the same channel covers world/tech news too.
4. **Claude Code *as the runtime*.** No separate API server or key wiring — `claude -p` is the LLM
   engine, Composio is the hands (Gmail + Slack), launchd is the clock.

## Architecture (3 pieces)

```
            ┌─ launchd (Mon–Fri 9:00) ─→ bin/daily-brief.sh ─→ claude -p "Run my daily email brief"
            │                                                      │  (daily-email-brief sub-agent)
            │                                                      ▼  fan-out via Composio
   macOS ───┤                                              [Gmail acct 1..N] ──→ one <100-word brief ──→ Slack #daily-brief
            │
            ├─ launchd (Mon–Fri 10:00) ─→ bin/news-brief.sh ─→ RSS fetch → claude -p (Haiku) → Slack #daily-brief
            │
            └─ launchd (every 5 min) ──→ bin/daily-brief-listener.sh
                                            └─ new Slack thread reply? → claude -p classifier
                                                 ├─ Mode A: inbox cleanup (Composio Gmail trash)
                                                 ├─ Mode B: email Q&A (fetch body, follow links)
                                                 └─ Mode C: help → posts answer back in-thread
```

- **Layer it cleanly:** `bin/` = the deterministic shell glue, `agents/daily-email-brief.md` = the
  Claude Code sub-agent that does the cross-account synthesis, `launchd/` = the schedule.

## Repo layout

| Path | What |
|---|---|
| `bin/daily-brief.sh` | Email brief → Slack (calls the sub-agent) |
| `bin/news-brief.sh` | News brief (RSS → Haiku) → Slack |
| `bin/daily-brief-listener.sh` | The two-way reply listener |
| `agents/daily-email-brief.md` | Claude Code sub-agent: multi-inbox synthesis (→ `~/.claude/agents/`) |
| `launchd/*.plist` | macOS schedule templates |
| `config.example.sh` | Copy to `config.sh` (gitignored) and fill in channel + accounts |

## Requirements

- **macOS** (uses `launchd` + `caffeinate`; the schedulers are macOS-specific — swap for cron/systemd elsewhere)
- **[Claude Code](https://claude.com/claude-code)** installed and signed in (Pro/Max or API)
- **[Composio CLI](https://composio.dev)** (`~/.composio/composio`), logged in, with **Gmail** and **Slack** linked
- `jq`, `python3` (stdlib only)

See **[SETUP.md](SETUP.md)** for step-by-step install, and **[SECURITY.md](SECURITY.md)** before you commit anything.

## Honest caveats

- **Composio schema drift is the main maintenance tax.** The Slack action has been renamed
  (`SLACK_SEND_A_MESSAGE...` → `SLACK_SEND_MESSAGE`) and changed its field (`text` → `markdown_text`)
  mid-2026; each break is a one-line fix but you have to know to look. If posting fails, check the
  current schema: `composio execute SLACK_SEND_MESSAGE --get-schema`.
- The schedulers run **headless with `--permission-mode bypassPermissions`** so they don't hang on a
  prompt. Only do that for scripts you've read and trust (see SECURITY.md). The listener can act on
  your inbox — scope it to a private, single-user channel.
- **Mac must be awake** at the scheduled time; launchd doesn't make up missed runs by default.
- A cloud version is possible (Claude Code Routines), but Composio's API blocked the routine
  sandbox's egress IP for me — hence the local launchd approach.

## Why share it

It's a small, real example of treating **Claude Code as a personal automation runtime** with Composio
as the integration layer — and of turning a one-way digest into a two-way assistant you talk to from
Slack. If it saves you from your inbox/news scroll like it does for me, great.
