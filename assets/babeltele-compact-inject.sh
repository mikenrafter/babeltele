#!/usr/bin/env bash
# BabelTele compaction instruction injection — no CLI, no sidecar.
#
# Feeds BabelTele summarization rules to the compaction model:
# - Claude Code PreCompact: stdout via <local-command-stdout> tags
# - Codex SessionStart(source=compact): hookSpecificOutput.additionalContext
# - Cursor preCompact: JSON user_message
#
# Requires: BABELTELE_COMPACT_PROMPT_FILE, PYTHON3 (set by Nix wrapper)

set -euo pipefail

: "${BABELTELE_COMPACT_PROMPT_FILE:?}"
: "${PYTHON3:?}"

input="$(cat)"

if [[ ! -f "$BABELTELE_COMPACT_PROMPT_FILE" ]]; then
  exit 0
fi

if printf '%s' "$input" | grep -q '"hook_event_name"[[:space:]]*:[[:space:]]*"SessionStart"' \
  && printf '%s' "$input" | grep -q '"source"[[:space:]]*:[[:space:]]*"compact"'; then
  "$PYTHON3" - "$BABELTELE_COMPACT_PROMPT_FILE" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    msg = f.read().strip()
print(json.dumps({
    "hookSpecificOutput": {
        "hookEventName": "SessionStart",
        "additionalContext": msg,
    }
}))
PY
  exit 0
fi

if printf '%s' "$input" | grep -q '"hook_event_name"[[:space:]]*:[[:space:]]*"PreCompact"'; then
  echo '<local-command-stdout>'
  cat "$BABELTELE_COMPACT_PROMPT_FILE"
  echo '</local-command-stdout>'
  echo 'BabelTele compaction instructions injected.'
  exit 0
fi

"$PYTHON3" - "$BABELTELE_COMPACT_PROMPT_FILE" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    msg = f.read().strip()
print(json.dumps({"user_message": msg}))
PY
