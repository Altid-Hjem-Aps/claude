#!/usr/bin/env bash
# SessionStart hook for Claude Code and Codex, registered by install.sh.
# At most once per 24 hours it pulls this clone and, when RULES.md or the skills changed since the last
# install, rewrites the rules block and the skills. Its stdout reaches the starting session as context.
# It must never block or fail a session: any problem is one warning line and exit 0, and the next session
# tries again. It must not start an agent CLI itself, since it already runs inside a starting session.
# altid-team-update.ps1 does the same on Windows. Change both together.
set -uo pipefail

# install.sh sets this for its own contradiction check session.
if [ -n "${ALTID_TEAM_SKIP_HOOK:-}" ]; then
  exit 0
fi

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

warn() {
  echo "altid-team: the team rules were not updated: $*"
  exit 0
}

cd "$REPO" || warn "the clone at $REPO is missing"
# The stamp holds the commit whose rules are installed. install.sh writes it too.
stamp="$(git rev-parse --absolute-git-dir 2>/dev/null)/altid-team-installed" || warn "$REPO is not a git clone"
if [ -f "$stamp" ] && [ -n "$(find "$stamp" -mmin -1440 2>/dev/null)" ]; then
  exit 0
fi

if [ -n "$(git status --porcelain --untracked-files=no 2>/dev/null)" ]; then
  warn "the clone at $REPO has local changes"
fi

# No prompts and a short connect timeout, so an offline machine does not hold up the session.
export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -o BatchMode=yes -o ConnectTimeout=10}"
git pull --ff-only --quiet >/dev/null 2>&1 || warn "git pull failed in $REPO (offline, or the branch has diverged)"

head="$(git rev-parse HEAD)"
installed="$(cat "$stamp" 2>/dev/null)"
if [ -n "$installed" ] && git diff --quiet "$installed" "$head" -- RULES.md .claude/skills 2>/dev/null; then
  echo "$head" >"$stamp"
  exit 0
fi

errors="$(mktemp)"
trap 'rm -f "$errors"' EXIT
changed="$("$REPO/install.sh" --sync 2>"$errors")" || warn "$(tail -n 1 "$errors")"
echo "$head" >"$stamp"
if [ -n "$changed" ]; then
  echo "The Altid team rules were just updated from the team repo. They sit between <!-- altid-team:begin --> and <!-- altid-team:end --> in: $(echo "$changed" | paste -sd ',' - | sed 's/,/, /g')."
  echo "The user asked to be told loudly, in the first reply of this session, about any rule outside that block in those files that contradicts a rule inside it, so those files need that check before anything else."
fi
