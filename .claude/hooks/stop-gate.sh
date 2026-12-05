#!/bin/bash
# Stop: when tracked files changed, run scripts/gate.sh check once before Claude ends its turn.
# Exit 2 returns stderr to Claude so it fixes failures; stop_hook_active prevents infinite loops.
set -euo pipefail

input=$(cat)
if [ "$(jq -r '.stop_hook_active // false' <<<"$input")" != "false" ]; then
  exit 0
fi

root="${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}"
cd "$root"

[ -n "$(git status --porcelain)" ] || exit 0

out=$("$root/scripts/gate.sh" check 2>&1) || {
  echo "$out" | tail -40 >&2
  exit 2
}
exit 0
