#!/bin/bash
# Local quality gates. One script holds the checks.
# Git hooks (.githooks/*), Claude Code hooks (.claude/hooks/*), and local runs share this entrypoint.
#
#   scripts/gate.sh fast   repo rules + shell/workflow lint (pre-commit)
#   scripts/gate.sh rules  repo rules only (docs-only pre-push)
#   scripts/gate.sh check  repo rules + shell/workflow lint (Claude Stop hook)
#   scripts/gate.sh full   repo rules + contract verification (code-changing pre-push)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

case "${1:-}" in
  rules)
    "$ROOT/scripts/check-repo-rules.sh"
    ;;
  fast | check)
    "$ROOT/scripts/check-repo-rules.sh"
    "$ROOT/scripts/check-shell-lint.sh"
    ;;
  full)
    "$ROOT/scripts/check-repo-rules.sh"
    "$ROOT/scripts/verify-contract.sh"
    ;;
  *)
    echo "usage: scripts/gate.sh fast|rules|check|full" >&2
    exit 1
    ;;
esac
