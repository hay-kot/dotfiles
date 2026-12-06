#!/bin/bash
# Usage: request-review.sh <session-name> <agent-send> <agent-window>
# Requests a code review of the current branch
set -euo pipefail

CURRENT_SESSION_NAME="${1:-}"
AGENT_SEND="${2:-agent-send}"
AGENT_WINDOW="${3:-claude}"

if [ -z "$CURRENT_SESSION_NAME" ]; then
    echo "Error: Session name required"
    exit 1
fi

CURRENT_SESSION=$(hive session info --json)
CURRENT_REPO=$(echo "$CURRENT_SESSION" | jq -r '.remote')
CURRENT_BRANCH=$(git branch --show-current)

if [ -z "$CURRENT_BRANCH" ]; then
    echo "Error: Not on a git branch"
    exit 1
fi

# hive rejects session names over 60 characters; "review-" and "-<id>" take 12.
SAFE_BRANCH=$(echo "$CURRENT_BRANCH" | tr '/' '-' | cut -c1-48)

NEW_SESSION=$(hive msg topic --prefix "")
REVIEWER_INBOX="agent.$NEW_SESSION.inbox"

if [ -z "$NEW_SESSION" ] || [ -z "$CURRENT_REPO" ] || [ "$CURRENT_REPO" = "null" ]; then
    echo "Error: could not resolve the review session id or the repo remote" >&2
    exit 1
fi

# jq escapes the values; a quote or backslash in a branch or remote would
# otherwise produce invalid JSON.
BATCH_JSON=$(jq -n \
    --arg id "$NEW_SESSION" \
    --arg name "review-$SAFE_BRANCH-$NEW_SESSION" \
    --arg remote "$CURRENT_REPO" \
    --arg inbox "$REVIEWER_INBOX" \
    '{sessions: [{
        session_id: $id,
        name: $name,
        remote: $remote,
        prompt: "You are a code reviewer. Review instructions arrive in your inbox (\($inbox)). Read them with: hive msg inbox --ack. If the inbox is empty, wait for the first message with: hive msg inbox --wait --ack --timeout 30m"
    }]}')

echo "$BATCH_JSON" | hive batch

"$AGENT_SEND" "$CURRENT_SESSION_NAME:$AGENT_WINDOW" "A reviewer is waiting for a message from you at $REVIEWER_INBOX. Send them context on the work you are doing, how to access your branch, and what to review, with: hive msg pub -t $REVIEWER_INBOX -m '<message>'. Then wait up to 1 hour for their response with: hive msg inbox --wait --ack --timeout 1h"
