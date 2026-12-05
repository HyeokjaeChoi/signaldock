#!/bin/bash
# PreToolUse(Bash): block commands that bypass .githooks or push unsafely to main.
# Exit 2 blocks tool execution and sends stderr feedback to Claude.
set -euo pipefail

input=$(cat)
cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
[ -n "$cmd" ] || exit 0

# Drop heredoc bodies and blank quoted multi-word prose so commit/PR messages do not false-positive.
# Single-token quotes ("--no-verify", "main") are unwrapped; double quotes with $( or backticks, and shell wrappers, stay visible.
chk=$(perl -0pe 's/(<<-?[ \t]*([\x27"]?)(\w+)\2[^\n]*\n).*?\n[ \t]*\3(?=\n|$)/$1$3/sg;
  s/("(?:\\.|[^"\\])*"|\x27[^\x27]*\x27)/my $q=$1; my $c=substr($q,0,1); ($c eq "\"" && $q =~ m{\$\(|`}) ? $q : $q =~ m{\s} ? "$c$c" : substr($q,1,-1)/ge' <<<"$cmd") || chk="$cmd"
if grep -Eq '(^|[[:space:];&|(])(bash|sh|zsh|eval)([[:space:]]|$)' <<<"$chk"; then
  chk="$cmd"
fi

block() {
  echo "Blocked by .claude/hooks/guard-bash.sh: $1" >&2
  exit 2
}

if grep -Eq 'git[^|;&]*\b(commit|push|merge|rebase)\b[^|;&]*--no-verify' <<<"$chk" ||
  grep -Eq 'git[^|;&]*\bcommit\b[^|;&]*[[:space:]]-[a-zA-Z]*n[a-zA-Z]*([[:space:]]|$)' <<<"$chk"; then
  block "do not skip git hooks (--no-verify, commit -n). Fix what scripts/gate.sh reports."
fi

if sed 's/git config core\.hooksPath \.githooks//g' <<<"$chk" |
  grep -Eiq 'git([[:space:]]+[^|;&]+)*[[:space:]]+(config|-c)[[:space:]]+[^|;&]*core\.hookspath'; then
  block "do not change core.hooksPath. It must stay .githooks."
fi

gp='git([[:space:]]+[^[:space:];&|]+)*[[:space:]]+["'\'']?push["'\'']?([^[:alnum:]_./-]|$)'

if grep -Eq "${gp}"'([^|;&]*[[:space:]])?(--force([[:space:]")]|$)|-[a-zA-Z]*f|\+[^[:space:]])' <<<"$chk"; then
  block "no plain force push (--force, -f, +refspec). Use --force-with-lease on a feature branch."
fi

if grep -Eq "${gp}"'([^|;&]*[[:space:]])?(origin[[:space:]]+)?([^[:space:]]*:)?(refs/heads/)?(main|master)([[:space:]")]|$)' <<<"$chk"; then
  block "do not push directly to main. Open a PR."
fi

if grep -Eq "$gp" <<<"$chk"; then
  cwd=$(jq -r '.cwd // empty' <<<"$input")
  dir="${cwd:-${CLAUDE_PROJECT_DIR:-.}}"
  if [ "$(git -C "$dir" branch --show-current 2>/dev/null || true)" = "main" ]; then
    block "you are on main ($dir). Create a feature branch and open a PR."
  fi
fi

exit 0
