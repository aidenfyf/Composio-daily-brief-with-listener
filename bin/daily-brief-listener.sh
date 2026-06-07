#!/bin/bash
# Reply-listener: turns the Slack brief channel into a TWO-WAY control surface.
# Every ~5 min (launchd StartInterval) it checks for new thread replies under the
# brief, and routes each through a headless Claude classifier with 3 modes:
#   A) Inbox cleanup  B) Email Q&A  C) Help fallback
# Claude posts its answer back into the same thread. This is the "made it my own"
# piece — you can reply "what's the link in X's email?" or "trash all from Y this
# week" right under the brief and get an answer, without opening your inbox.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$DIR/config.sh"
export PATH="/opt/homebrew/bin:$PATH"

LOG="$BRIEF_DATA_DIR/listener.log"
STATE="$BRIEF_DATA_DIR/last-processed.ts"
mkdir -p "$BRIEF_DATA_DIR"

[ -f "$STATE" ] || date -v-1H +%s > "$STATE"
LAST_TS=$(cat "$STATE")

strip_preamble() { awk '/^{/{p=1} p'; }   # drop CLI banner lines before the JSON

{
  echo "=== $(date '+%Y-%m-%d %H:%M:%S %Z') listener start (since $LAST_TS) ==="

  # Slack's conversations.history returns PARENTS only (not thread replies).
  HIST_PAYLOAD=$(mktemp)
  /usr/bin/jq -n --arg c "$SLACK_CHANNEL_ID" '{channel:$c, limit:30}' > "$HIST_PAYLOAD"
  HIST=$("$COMPOSIO_BIN" execute SLACK_FETCH_CONVERSATION_HISTORY -d @"$HIST_PAYLOAD" 2>&1 | strip_preamble)
  rm -f "$HIST_PAYLOAD"

  PARENT_TSS=$(echo "$HIST" | /usr/bin/jq -r '.data.messages[]? | select((.reply_count // 0) > 0) | .ts' 2>/dev/null)
  if [ -z "$PARENT_TSS" ]; then echo "No threaded parents found."; echo "=== done ==="; exit 0; fi

  LATEST_TS="$LAST_TS"; ANY_PROCESSED=0

  while IFS= read -r PARENT_TS; do
    [ -z "$PARENT_TS" ] && continue
    THR_PAYLOAD=$(mktemp)
    /usr/bin/jq -n --arg c "$SLACK_CHANNEL_ID" --arg t "$PARENT_TS" --arg o "$LAST_TS" \
      '{channel:$c, ts:$t, oldest:$o, limit:50}' > "$THR_PAYLOAD"
    # Thread replies come from conversations.replies, fetched separately:
    THR=$("$COMPOSIO_BIN" execute SLACK_FETCH_MESSAGE_THREAD_FROM_A_CONVERSATION -d @"$THR_PAYLOAD" 2>&1 | strip_preamble)
    rm -f "$THR_PAYLOAD"

    # New, human (non-bot-prefixed) replies only.
    REPLIES=$(echo "$THR" | /usr/bin/jq -c --arg parent "$PARENT_TS" --arg lastTs "$LAST_TS" '
      [.data.messages[]?
        | select(.ts != $parent)
        | select((.ts | tonumber) > ($lastTs | tonumber))
        | select((.text // "") | test("^(🤖|:robot_face:|:robot:)") | not)
      ] | sort_by(.ts | tonumber) | .[]' 2>/dev/null)
    [ -z "$REPLIES" ] && continue

    while IFS= read -r REPLY; do
      TEXT=$(echo "$REPLY" | /usr/bin/jq -r '.text')
      TS=$(echo "$REPLY" | /usr/bin/jq -r '.ts')
      echo "--- Reply ts=$TS: $TEXT"

      PROMPT="A user replied in the Slack channel '#$SLACK_CHANNEL' under their daily email brief: \"$TEXT\"

Classify into exactly ONE mode and act. The final output of your turn is a single Slack reply posted to that thread.

First, discover the user's connected Gmail accounts:
  $COMPOSIO_BIN link gmail --list   (use the ACTIVE ca_... account IDs it returns)

═══ MODE A — INBOX CLEANUP ═══
Triggers: 'delete'/'trash'/'clean'/'clear'/'remove' + a scope qualifier (sender, subject/keyword, or timeframe).
Action: trash the matching emails across the accounts (require a scope qualifier; refuse and ask if none). Use Gmail's trash (reversible), never permanent delete. Post a SHORT confirmation (<80 words): per-account counts + totals, or the reason nothing was done.

═══ MODE B — EMAIL Q&A ═══
Triggers: questions about a specific email ('what does X say about Y?', 'give me the link from X', 'summarize email from X', etc.).
Action:
1. Identify the email (sender/subject/recency) from the wording.
2. Search the accounts in parallel via the Composio CLI:
     $COMPOSIO_BIN run --logs-off \"const r = await execute('GMAIL_FETCH_EMAILS', { user_id: 'me', query: '<gmail-query>', max_results: 5 }, { account: '<ca_id>' }); console.log(JSON.stringify(r));\"
3. Fetch the best match's FULL body (verbose:true, include_payload:true); decode base64 parts: Buffer.from(part.body.data, 'base64url').toString('utf-8').
4. If a URL is requested, extract URLs and FOLLOW tracking links to their real destination:
     curl -sL -A 'Mozilla/5.0' --max-time 10 -o /dev/null -w '%{url_effective}' '<url>'
5. Answer concisely (<150 words), always citing sender, subject, date. If nothing matches, say so and state the query you searched.

═══ MODE C — FALLBACK ═══
Anything else: post a short help message listing the supported intents (cleanup / email Q&A).

═══ POSTING THE REPLY ═══
Post via:  $COMPOSIO_BIN execute SLACK_SEND_MESSAGE -d @<tmpfile>
where tmpfile = { \"channel\": \"$SLACK_CHANNEL_ID\", \"thread_ts\": \"$PARENT_TS\", \"markdown_text\": \":robot_face: <your message>\" }
- The field is 'markdown_text' (Composio deprecated 'text' in 2026; it returns 'Unknown key text').
- Every reply MUST start with ':robot_face: ' (the listener skips its own messages via this prefix — see the jq filter above; keep prompt + filter in sync).
- Slack markdown only: SINGLE asterisks for *bold*, • for bullets."

      "$CLAUDE_BIN" -p --permission-mode bypassPermissions "$PROMPT" 2>&1
      LATEST_TS="$TS"; ANY_PROCESSED=1
    done <<< "$REPLIES"
  done <<< "$PARENT_TSS"

  if [ "$ANY_PROCESSED" -eq 1 ]; then echo "$LATEST_TS" > "$STATE"; echo "=== done (state now $LATEST_TS) ==="
  else echo "No new replies."; echo "=== done ==="; fi
} >> "$LOG" 2>&1
