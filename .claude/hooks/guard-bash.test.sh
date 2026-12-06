#!/bin/bash
# Regression tests for .claude/hooks/guard-bash.sh. Exit 0 = all cases pass.
set -u

# Drop git hook environment variables (GIT_DIR, etc.) so temporary git init never touches the real repo.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR

hook="$(cd "$(dirname "$0")" && pwd)/guard-bash.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

git init -q -b main "$tmp/main" && git -C "$tmp/main" commit -q --allow-empty -m x
git init -q -b feat "$tmp/feat" && git -C "$tmp/feat" commit -q --allow-empty -m x

fail=0
case_() {
  local want="$1" cwd="$2" proj="$3" cmd="$4" label="$5"
  local input got
  if [ -n "$cwd" ]; then
    input=$(jq -n --arg c "$cwd" --arg k "$cmd" '{cwd:$c,tool_input:{command:$k}}')
  else
    input=$(jq -n --arg k "$cmd" '{tool_input:{command:$k}}')
  fi
  printf '%s' "$input" | CLAUDE_PROJECT_DIR="$proj" bash "$hook" >/dev/null 2>&1
  got=$?
  if [ "$got" = "$want" ]; then
    echo "ok   $label"
  else
    echo "FAIL $label (exit $got, want $want)" >&2
    fail=1
  fi
}

# Bypass attempts must be blocked (exit 2)
case_ 2 "$tmp/feat" "$tmp/feat" "git commit --no-verify -m x" "commit --no-verify"
case_ 2 "$tmp/feat" "$tmp/feat" "git commit -n -m x" "commit -n"
case_ 2 "$tmp/feat" "$tmp/feat" "git commit -anm x" "commit -anm combined short flag"
case_ 2 "$tmp/feat" "$tmp/feat" "git push --no-verify origin feat" "push --no-verify"
case_ 2 "$tmp/feat" "$tmp/feat" 'git commit "--no-verify" -m x' "quoted --no-verify arg"
case_ 2 "$tmp/feat" "$tmp/feat" 'bash -c "git commit --no-verify -m x"' "bash -c wrapper"
case_ 2 "$tmp/feat" "$tmp/feat" "git config core.hooksPath /dev/null" "change core.hooksPath to /dev/null"
case_ 2 "$tmp/feat" "$tmp/feat" "git -c core.hooksPath=/tmp commit -m x" "inline -c core.hooksPath override"
case_ 2 "$tmp/feat" "$tmp/feat" "git push --force origin feat" "plain force push"
case_ 2 "$tmp/feat" "$tmp/feat" "git push -f origin feat" "short -f force push"
case_ 2 "$tmp/feat" "$tmp/feat" 'git push "--force" origin feat' "quoted --force arg"
case_ 2 "$tmp/feat" "$tmp/feat" "git push origin main" "push to main"
case_ 2 "$tmp/feat" "$tmp/feat" 'git push origin "main"' "quoted main target"
case_ 2 "$tmp/main" "$tmp/feat" "git push -u origin feat" "push while cwd is on main"
case_ 2 "" "$tmp/main" "git push -u origin feat" "push with empty cwd and project dir on main"
case_ 2 "$tmp/main" "$tmp/main" 'echo "$(git push origin main)"' "command substitution push"

# Safe commands and prose must be allowed (exit 0)
case_ 0 "$tmp/feat" "$tmp/feat" "git commit -m 'feat: add gate'" "normal commit"
case_ 0 "$tmp/feat" "$tmp/feat" "git push -u origin feat" "normal feature push"
case_ 0 "$tmp/feat" "$tmp/feat" "git push --force-with-lease origin feat" "force-with-lease on feature branch"
case_ 0 "$tmp/feat" "$tmp/feat" "git config core.hooksPath .githooks" "restore core.hooksPath to .githooks"
case_ 0 "$tmp/main" "$tmp/main" 'git commit -m "never run git commit --no-verify or git push --force"' "commit message prose"
case_ 0 "$tmp/main" "$tmp/main" 'gh pr create --body "do not run git config core.hooksPath /dev/null"' "PR body prose"
case_ 0 "$tmp/main" "$tmp/main" $'cat <<EOF\ngit push --force origin main\ngit commit --no-verify\nEOF' "heredoc prose"
case_ 0 "$tmp/main" "$tmp/main" "git checkout -b fix/push-retry" "branch name containing push"
case_ 0 "$tmp/main" "$tmp/main" "git log --oneline -- push.ts" "path named push.ts on main"

exit "$fail"
