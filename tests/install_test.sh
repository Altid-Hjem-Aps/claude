#!/usr/bin/env bash
# Tests install.sh and hooks/altid-team-update.sh in a fake home. The real home is never touched.
# The agent CLIs (claude, codex) are stubbed on PATH: each stub logs its call and answers with $STUB_ANSWER.
# Each test gets a fresh "origin" repo holding this working tree, a clone of it, and an empty home.
#
#   tests/install_test.sh
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROOT="$(mktemp -d)"
trap 'rm -rf "$ROOT"' EXIT
BEGIN='<!-- altid-team:begin -->'
END='<!-- altid-team:end -->'
CURRENT=""

# Tests run in subshells, so failures are counted in a file.
fail() {
  echo "  FAIL: $*"
  echo "$CURRENT" >>"$ROOT/failed"
}

# Fresh world for one test. Sets T, CLONE, SEED, CLAUDE_MD, SETTINGS, LOG and exports HOME and PATH.
setup() {
  T="$ROOT/$CURRENT"
  mkdir -p "$T/seed" "$T/home" "$T/bin"
  (cd "$SRC" && git ls-files -z -co --exclude-standard | tar --null -T - -cf -) | tar -xf - -C "$T/seed"
  SEED="$T/seed"
  git -C "$SEED" init -q -b main
  git -C "$SEED" add -A
  git -C "$SEED" -c user.name=test -c user.email=test@example.invalid commit -qm seed
  git clone -q --bare "$SEED" "$T/origin.git"
  git -C "$SEED" remote add origin "$T/origin.git"
  git clone -q "$T/origin.git" "$T/clone"
  CLONE="$T/clone"

  LOG="$T/agent.log"
  for cli in claude codex; do
    cat >"$T/bin/$cli" <<EOF
#!/bin/sh
echo "$cli \$* skip=\${ALTID_TEAM_SKIP_HOOK:-}" >>"$LOG"
cat >"$LOG.stdin"
printf '%s\n' "\${STUB_ANSWER:-NO_CONTRADICTIONS}"
EOF
    chmod +x "$T/bin/$cli"
  done

  export HOME="$T/home"
  export PATH="$T/bin:/usr/bin:/bin"
  unset CODEX_HOME STUB_ANSWER ALTID_TEAM_SKIP_HOOK
  CLAUDE_MD="$HOME/.claude/CLAUDE.md"
  SETTINGS="$HOME/.claude/settings.json"
}

# The block install.sh should write for the clone's current RULES.md.
expected_block() {
  printf '%s\n' "$BEGIN"
  cat "$CLONE/RULES.md"
  printf '%s' "$END"
}

agent_calls() {
  if [ -f "$LOG" ]; then wc -l <"$LOG" | tr -d ' '; else echo 0; fi
}

hook_cmd() {
  printf '"%s/hooks/altid-team-update.sh"' "$CLONE"
}

hook_count() {
  jq --arg cmd "$(hook_cmd)" '[.hooks.SessionStart[]?.hooks[]? | select(.command == $cmd)] | length' "$1"
}

commit_to_origin() {
  local file="$1" text="$2"
  printf '%s\n' "$text" >"$SEED/$file"
  git -C "$SEED" -c user.name=test -c user.email=test@example.invalid commit -qam "change $file"
  git -C "$SEED" push -q origin main
}

age_stamp() {
  touch -t 202001010000 "$(git -C "$CLONE" rev-parse --absolute-git-dir)/altid-team-installed"
}

run_test() {
  CURRENT="$1"
  echo "$CURRENT"
  (setup && "$CURRENT") || fail "aborted on an unexpected error"
}

test_fresh_file() {
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  { expected_block; printf '\n'; } >"$T/expected"
  cmp -s "$T/expected" "$CLAUDE_MD" || fail "CLAUDE.md is not exactly the block"
  [ -f "$HOME/.claude/skills/refine-issue/SKILL.md" ] || fail "skills not copied"
  [ "$(hook_count "$SETTINGS")" = 1 ] || fail "hook not registered once"
  [ "$(agent_calls)" = 1 ] || fail "contradiction check ran $(agent_calls) times, want 1"
  grep -q '^claude -p --tools= skip=1$' "$LOG" || fail "claude not called as 'claude -p --tools=' with the hook guard: $(cat "$LOG")"
  grep -qF "$BEGIN" "$LOG.stdin" || fail "the check did not get the file"
  [ ! -e "$HOME/.codex" ] || fail "created a Codex home that did not exist"
}

test_user_rules_preserved() {
  mkdir -p "$HOME/.claude"
  # No trailing newline, CRLF and Danish letters: all must survive byte for byte.
  printf '# Mine\r\n- Skriv på dansk med æ, ø og å\r\n- last rule' >"$T/original"
  cp "$T/original" "$CLAUDE_MD"
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  { cat "$T/original"; printf '\n\n'; expected_block; printf '\n'; } >"$T/expected"
  cmp -s "$T/expected" "$CLAUDE_MD" || fail "user text not kept byte for byte before an appended block"

  # A block in the middle: the text on both sides stays exactly as it was.
  printf 'før\n%s\nold rules\n%s\nefter æ\n' "$BEGIN" "$END" >"$CLAUDE_MD"
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  { printf 'før\n'; expected_block; printf '\nefter æ\n'; } >"$T/expected"
  cmp -s "$T/expected" "$CLAUDE_MD" || fail "user text around the block not kept byte for byte"
}

test_block_replaced_on_rerun() {
  mkdir -p "$HOME/.claude"
  printf '# Mine\n' >"$CLAUDE_MD"
  "$CLONE/install.sh" >/dev/null || fail "first install exited non-zero"
  printf 'Brand new team rule.\n' >"$CLONE/RULES.md"
  "$CLONE/install.sh" >/dev/null || fail "second install exited non-zero"
  { printf '# Mine\n\n'; expected_block; printf '\n'; } >"$T/expected"
  cmp -s "$T/expected" "$CLAUDE_MD" || fail "block not replaced with the new rules"
  [ "$(grep -c "$BEGIN" "$CLAUDE_MD")" = 1 ] || fail "more than one block after rerun"
  [ "$(agent_calls)" = 2 ] || fail "check ran $(agent_calls) times, want 2 (the block changed)"
}

test_idempotent_rerun() {
  mkdir -p "$HOME/.claude"
  printf '# Mine\n' >"$CLAUDE_MD"
  "$CLONE/install.sh" >/dev/null || fail "first install exited non-zero"
  cp "$CLAUDE_MD" "$T/md-1"
  cp "$SETTINGS" "$T/settings-1"
  "$CLONE/install.sh" >/dev/null || fail "second install exited non-zero"
  cmp -s "$T/md-1" "$CLAUDE_MD" || fail "CLAUDE.md changed on a rerun"
  cmp -s "$T/settings-1" "$SETTINGS" || fail "settings.json changed on a rerun"
  [ "$(agent_calls)" = 1 ] || fail "check ran again although the block did not change"
}

test_malformed_block_fails() {
  mkdir -p "$HOME/.claude"
  local content
  for content in \
    "# Mine\n$BEGIN\nno end\n" \
    "# Mine\nno begin\n$END\n" \
    "$BEGIN\na\n$END\n$BEGIN\nb\n$END\n" \
    "$END\nbackwards\n$BEGIN\n"; do
    printf "$content" >"$CLAUDE_MD"
    cp "$CLAUDE_MD" "$T/before"
    if "$CLONE/install.sh" >/dev/null 2>"$T/err"; then
      fail "install succeeded on: $content"
    fi
    grep -q 'malformed' "$T/err" || fail "no malformed message for: $content"
    cmp -s "$T/before" "$CLAUDE_MD" || fail "file changed although the block is malformed: $content"
    [ ! -e "$SETTINGS" ] || fail "settings.json written although the install failed"
  done
  [ "$(agent_calls)" = 0 ] || fail "check ran on a failed install"
}

test_settings_merge_keeps_existing() {
  mkdir -p "$HOME/.claude"
  cat >"$SETTINGS" <<'EOF'
{
  "model": "opus",
  "hooks": {
    "SessionStart": [
      {"matcher": "startup", "hooks": [{"type": "command", "command": "echo mine"}]},
      {"matcher": "startup", "hooks": [{"type": "command", "command": "\"/old/clone/hooks/altid-team-update.sh\""}]}
    ],
    "PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "echo pre"}]}]
  }
}
EOF
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  "$CLONE/install.sh" >/dev/null || fail "rerun exited non-zero"
  [ "$(jq -r .model "$SETTINGS")" = opus ] || fail "other settings lost"
  [ "$(jq '[.hooks.SessionStart[].hooks[] | select(.command == "echo mine")] | length' "$SETTINGS")" = 1 ] || fail "user SessionStart hook lost"
  [ "$(jq -c '.hooks.PreToolUse' "$SETTINGS")" = '[{"matcher":"Bash","hooks":[{"type":"command","command":"echo pre"}]}]' ] || fail "other hook events changed"
  [ "$(hook_count "$SETTINGS")" = 1 ] || fail "our hook not there exactly once"
  [ "$(jq '[.. | strings | select(contains("/old/clone/"))] | length' "$SETTINGS")" = 0 ] || fail "stale hook from an old clone path kept"
}

test_contradictions_are_reported() {
  export STUB_ANSWER='"Use bold in Slack" contradicts "No bold"'
  if "$CLONE/install.sh" >"$T/out" 2>&1; then
    fail "install exited 0 although contradictions were found"
  fi
  grep -q 'CONTRADICTIONS FOUND' "$T/out" || fail "no banner"
  grep -qF 'Use bold in Slack' "$T/out" || fail "the hits are not printed"
  grep -qF "$BEGIN" "$CLAUDE_MD" || fail "block not written before the check"
}

test_no_agent_cli_fails() {
  rm "$T/bin/claude" "$T/bin/codex"
  if "$CLONE/install.sh" >/dev/null 2>"$T/err"; then
    fail "install succeeded without claude or codex"
  fi
  grep -q 'neither claude nor codex' "$T/err" || fail "no clear message: $(cat "$T/err")"
  [ ! -e "$CLAUDE_MD" ] || fail "wrote CLAUDE.md before failing"
}

test_codex_only() {
  rm "$T/bin/claude"
  mkdir -p "$HOME/.codex"
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  { expected_block; printf '\n'; } >"$T/expected"
  cmp -s "$T/expected" "$HOME/.codex/AGENTS.md" || fail "AGENTS.md is not exactly the block"
  [ "$(hook_count "$HOME/.codex/hooks.json")" = 1 ] || fail "Codex hook not registered"
  [ "$(grep -c '^codex exec --skip-git-repo-check - skip=1$' "$LOG")" = 2 ] || fail "codex exec not used for both files: $(cat "$LOG")"
}

test_uninstall_restores() {
  mkdir -p "$HOME/.claude"
  printf '# Mine\n- keep me\n' >"$T/original"
  cp "$T/original" "$CLAUDE_MD"
  printf '{"hooks": {"SessionStart": [{"hooks": [{"type": "command", "command": "echo mine"}]}]}}\n' >"$SETTINGS"
  jq -S . "$SETTINGS" >"$T/settings-original"
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  "$CLONE/install.sh" --uninstall >/dev/null || fail "uninstall exited non-zero"
  cmp -s "$T/original" "$CLAUDE_MD" || fail "CLAUDE.md not restored byte for byte"
  jq -S . "$SETTINGS" | cmp -s "$T/settings-original" - || fail "settings.json not restored: $(cat "$SETTINGS")"
}

test_hook_updates_rules() {
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  commit_to_origin RULES.md "Rule from upstream."
  age_stamp
  "$CLONE/hooks/altid-team-update.sh" >"$T/out" || fail "hook exited non-zero"
  grep -qF 'Rule from upstream.' "$CLAUDE_MD" || fail "block not rewritten from the pulled rules"
  grep -qF 'team rules were just updated' "$T/out" || fail "no note for the session: $(cat "$T/out")"
  grep -qF "$CLAUDE_MD" "$T/out" || fail "the note does not name the file"
  [ "$(agent_calls)" = 1 ] || fail "the hook started an agent CLI"
}

test_hook_runs_at_most_daily() {
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  commit_to_origin RULES.md "Rule from upstream."
  "$CLONE/hooks/altid-team-update.sh" >"$T/out" || fail "hook exited non-zero"
  [ ! -s "$T/out" ] || fail "hook printed within 24 hours of the install: $(cat "$T/out")"
  ! grep -qF 'Rule from upstream.' "$CLAUDE_MD" || fail "hook pulled within 24 hours of the install"
}

test_hook_quiet_when_rules_unchanged() {
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  cp "$CLAUDE_MD" "$T/before"
  commit_to_origin README.md "Only the readme changed."
  age_stamp
  "$CLONE/hooks/altid-team-update.sh" >"$T/out" || fail "hook exited non-zero"
  [ ! -s "$T/out" ] || fail "hook printed although the rules did not change: $(cat "$T/out")"
  [ "$(git -C "$CLONE" log -1 --format=%s)" = "change README.md" ] || fail "hook did not pull"
}

test_hook_offline_warns_and_exits_0() {
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  mv "$T/origin.git" "$T/gone.git"
  age_stamp
  "$CLONE/hooks/altid-team-update.sh" >"$T/out" || fail "hook exited non-zero when offline"
  [ "$(wc -l <"$T/out" | tr -d ' ')" = 1 ] || fail "want one warning line, got: $(cat "$T/out")"
  grep -q 'git pull failed' "$T/out" || fail "warning does not say why"
}

test_hook_dirty_clone_warns_and_exits_0() {
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  commit_to_origin RULES.md "Rule from upstream."
  printf 'local edit\n' >>"$CLONE/README.md"
  age_stamp
  "$CLONE/hooks/altid-team-update.sh" >"$T/out" || fail "hook exited non-zero on a dirty clone"
  [ "$(wc -l <"$T/out" | tr -d ' ')" = 1 ] || fail "want one warning line, got: $(cat "$T/out")"
  grep -q 'local changes' "$T/out" || fail "warning does not say why"
  ! grep -qF 'Rule from upstream.' "$CLAUDE_MD" || fail "pulled into a dirty clone"
}

test_hook_skipped_inside_the_check_session() {
  "$CLONE/install.sh" >/dev/null || fail "install exited non-zero"
  commit_to_origin RULES.md "Rule from upstream."
  age_stamp
  ALTID_TEAM_SKIP_HOOK=1 "$CLONE/hooks/altid-team-update.sh" >"$T/out" || fail "hook exited non-zero"
  [ ! -s "$T/out" ] || fail "hook printed although skipped"
  ! grep -qF 'Rule from upstream.' "$CLAUDE_MD" || fail "hook ran although skipped"
}

for t in $(declare -F | awk '{print $3}' | grep '^test_'); do
  run_test "$t"
done

if [ -f "$ROOT/failed" ]; then
  echo "failed: $(sort -u "$ROOT/failed" | tr '\n' ' ')"
  exit 1
fi
echo "all tests passed"
