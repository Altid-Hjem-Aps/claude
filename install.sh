#!/usr/bin/env bash
# Installs the Altid team rules and skills (macOS / Linux).
#
#   ./install.sh              write the rules block, copy the skills, register the update hook, check for contradictions
#   ./install.sh --check      run the contradiction check again
#   ./install.sh --uninstall  remove the rules block and the update hook
#   ./install.sh --sync       write the rules block and the skills only, and print each instruction file whose block
#                             changed (used by hooks/altid-team-update.sh)
#
# The rules go between the markers below in ~/.claude/CLAUDE.md, and in AGENTS.md in the Codex home when it exists.
# Everything outside the markers is left byte-for-byte as it was.
# install.ps1 does the same on Windows. Change both together.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BEGIN='<!-- altid-team:begin -->'
END='<!-- altid-team:end -->'
CLAUDE_DIR="$HOME/.claude"
CODEX_DIR="${CODEX_HOME:-$HOME/.codex}"
HOOK_ID='altid-team-update'
HOOK_CMD="\"$REPO/hooks/$HOOK_ID.sh\""
JQ_HINT="install it (brew install jq, apt install jq or winget install jqlang.jq) and run again"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

die() {
  echo "altid-team: $*" >&2
  exit 1
}

say() {
  echo "altid-team: $*"
}

require() {
  command -v "$1" >/dev/null 2>&1 || die "$1 is required: $2"
}

# Replaces file $1 with file $2 only when they differ. Writing through the existing file keeps its
# permissions and any symlink. Returns 0 when the file changed, 1 when it did not.
replace_if_changed() {
  local file="$1" new="$2"
  if [ -f "$file" ] && cmp -s "$new" "$file"; then
    return 1
  fi
  mkdir -p "$(dirname "$file")" || die "could not create the folder for $file"
  cat "$new" >"$file" || die "could not write $file"
  return 0
}

# Shared jq definitions. A file has either no markers, or exactly one begin marker followed by one end marker.
BLOCK_JQ='
def malformed: error("\($file) has a malformed altid-team block. It needs exactly one \($begin) followed by one \($end). Fix it by hand and run again.");
# jq splits an empty string into no parts at all, so an empty file is handled first.
def parts:
  if . == "" then null else
  (split($begin)) as $b
  | (split($end)) as $e
  | if ($b | length) == 1 and ($e | length) == 1 then null
    elif ($b | length) == 2 and ($e | length) == 2 then
      ($b[1] | split($end)) as $in
      | if ($in | length) == 2 then {pre: $b[0], post: $in[1]} else malformed end
    else malformed end
  end;
'

# Writes file $1 with RULES.md in its block to file $2. Dies on a malformed block.
render_block() {
  local file="$1" new="$2" src="/dev/null"
  if [ -f "$file" ]; then
    src="$file"
  fi
  jq -Rsj --arg begin "$BEGIN" --arg end "$END" --arg file "$file" --rawfile rules "$REPO/RULES.md" "$BLOCK_JQ"'
    ($begin + "\n" + $rules + (if ($rules | endswith("\n")) then "" else "\n" end) + $end) as $block
    | parts as $p
    | if $p != null then $p.pre + $block + $p.post
      elif . == "" then $block + "\n"
      elif endswith("\n") then . + "\n" + $block + "\n"
      else . + "\n\n" + $block + "\n" end
  ' "$src" >"$new" || die "could not write the rules block in $file"
}

# Removes the block from file $1, with the newlines write_block added around it.
remove_block() {
  local file="$1" new="$WORK/block"
  [ -f "$file" ] || return 0
  jq -Rsj --arg begin "$BEGIN" --arg end "$END" --arg file "$file" "$BLOCK_JQ"'
    parts as $p
    | if $p == null then .
      else
        ($p.post | if startswith("\n") then .[1:] else . end) as $post
        | ($p.pre | if $post == "" and endswith("\n\n") then .[:-1] else . end) as $pre
        | $pre + $post
      end
  ' "$file" >"$new" || die "could not remove the rules block from $file"
  if replace_if_changed "$file" "$new"; then
    say "removed the rules block from $file"
  fi
}

copy_skills() {
  mkdir -p "$CLAUDE_DIR/skills"
  cp -R "$REPO/.claude/skills/." "$CLAUDE_DIR/skills/"
}

# The jq filter that drops our hook from every SessionStart group, and drops a group it leaves empty.
STRIP_JQ='
def ours: (.command // "") | contains($id);
def strip: map(if any((.hooks // [])[]; ours) then (.hooks |= map(select(ours | not)) | select(.hooks | length > 0)) else . end);
'

# Registers the update hook as a SessionStart hook in hooks file $1 (Claude settings.json or Codex hooks.json,
# same shape). Other settings and hooks stay. An entry from an older clone path is replaced.
# Returns 0 when the file changed, 1 when it did not.
register_hook() {
  local file="$1" src="$WORK/settings-in" new="$WORK/settings-out"
  if [ -f "$file" ]; then
    if jq -e --arg cmd "$HOOK_CMD" 'any(.hooks.SessionStart[]?.hooks[]?; .command == $cmd)' "$file" >/dev/null 2>&1; then
      return 1
    fi
    cat "$file" >"$src" || die "could not read $file"
  else
    echo '{}' >"$src"
  fi
  jq -e 'type == "object"' "$src" >/dev/null 2>&1 || die "$file is not a JSON object. Fix it by hand and run again."
  jq --arg cmd "$HOOK_CMD" --arg id "$HOOK_ID" "$STRIP_JQ"'
    .hooks.SessionStart = (
      ((.hooks.SessionStart // []) | strip)
      + [{matcher: "startup", hooks: [{type: "command", command: $cmd, timeout: 30}]}]
    )
  ' "$src" >"$new" || die "could not add the update hook to $file (is it valid JSON?)"
  replace_if_changed "$file" "$new"
}

unregister_hook() {
  local file="$1" new="$WORK/settings-out"
  [ -f "$file" ] || return 0
  jq -e 'type == "object"' "$file" >/dev/null 2>&1 || die "$file is not a JSON object. Fix it by hand and run again."
  jq --arg id "$HOOK_ID" "$STRIP_JQ"'
    if any(.hooks.SessionStart[]?.hooks[]?; ours) then
      .hooks.SessionStart |= strip
      | if .hooks.SessionStart == [] then del(.hooks.SessionStart) else . end
      | if .hooks == {} then del(.hooks) else . end
    else . end
  ' "$file" >"$new" || die "could not remove the update hook from $file (is it valid JSON?)"
  if replace_if_changed "$file" "$new"; then
    say "removed the update hook from $file"
  fi
}

# Asks an agent CLI for rules outside the block in file $1 that contradict it, and prints its answer.
# It runs in an empty folder so no project instructions mix in. ALTID_TEAM_SKIP_HOOK keeps our own
# SessionStart hook from running inside that session.
ask_for_contradictions() {
  local file="$1" prompt
  prompt="Below is the global instruction file of an AI coding agent. The part between the lines $BEGIN and $END holds the Altid team rules.
List every rule outside that part that contradicts a rule inside it. A rule that is only stricter, or only adds detail, is not a contradiction.
For each contradiction write one line: the outside rule in quotes, then the team rule it contradicts. Write only those lines.
If there are none, answer with exactly NO_CONTRADICTIONS and nothing else.

--- FILE START ---
$(cat "$file")
--- FILE END ---"
  mkdir -p "$WORK/check"
  if command -v claude >/dev/null 2>&1; then
    (cd "$WORK/check" && printf '%s\n' "$prompt" | ALTID_TEAM_SKIP_HOOK=1 claude -p --tools=)
  else
    (cd "$WORK/check" && printf '%s\n' "$prompt" | ALTID_TEAM_SKIP_HOOK=1 codex exec --skip-git-repo-check -)
  fi
}

# Checks each file given. Returns 1 when any of them has contradictions.
check_contradictions() {
  local file answer found=0
  for file in "$@"; do
    say "checking $file for rules that contradict the team rules"
    answer="$(ask_for_contradictions "$file")" || die "the contradiction check failed for $file. Run ./install.sh --check to try again."
    answer="$(printf '%s' "$answer" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    if [ "$answer" = "NO_CONTRADICTIONS" ]; then
      say "no contradicting rules in $file"
    else
      found=1
      echo
      echo "################################################################################"
      echo "#  ALTID TEAM RULES: CONTRADICTIONS FOUND"
      echo "#  in $file"
      echo "################################################################################"
      printf '%s\n' "$answer"
      echo "################################################################################"
      echo "#  Nothing outside the altid-team block was changed. Resolve these by hand."
      echo "################################################################################"
      echo
    fi
  done
  return "$found"
}

# The instruction files to write: always Claude's, and Codex's when Codex is installed.
targets() {
  TARGETS=("$CLAUDE_DIR/CLAUDE.md")
  if [ -d "$CODEX_DIR" ]; then
    TARGETS+=("$CODEX_DIR/AGENTS.md")
  fi
}

# Renders every target first and only then writes, so a malformed block or hooks file stops the install
# before anything is changed. Sets CHANGED to the files whose block changed. With "report" it says what it did.
write_blocks() {
  local i file
  CHANGED=()
  targets
  for i in "${!TARGETS[@]}"; do
    render_block "${TARGETS[$i]}" "$WORK/block-$i"
  done
  for file in "$CLAUDE_DIR/settings.json" "$CODEX_DIR/hooks.json"; do
    if [ -f "$file" ]; then
      jq -e 'type == "object"' "$file" >/dev/null 2>&1 || die "$file is not a JSON object. Fix it by hand and run again."
    fi
  done
  for i in "${!TARGETS[@]}"; do
    if replace_if_changed "${TARGETS[$i]}" "$WORK/block-$i"; then
      CHANGED+=("${TARGETS[$i]}")
      if [ "${1:-}" = report ]; then say "wrote the team rules into ${TARGETS[$i]}"; fi
    else
      if [ "${1:-}" = report ]; then say "the team rules in ${TARGETS[$i]} are already current"; fi
    fi
  done
}

# The file holding the commit whose rules are installed. Inside the clone's git folder, so it never makes it dirty.
stamp_path() {
  echo "$(git -C "$REPO" rev-parse --absolute-git-dir)/altid-team-installed"
}

require_agent_cli() {
  if ! command -v claude >/dev/null 2>&1 && ! command -v codex >/dev/null 2>&1; then
    die "neither claude nor codex is on PATH, and the contradiction check needs one of them. Install Claude Code or Codex and run again."
  fi
}

install() {
  require jq "$JQ_HINT"
  require git "the update hook pulls this clone with git"
  git -C "$REPO" rev-parse --is-inside-work-tree >/dev/null 2>&1 ||
    die "$REPO is not a git clone, so it cannot update itself. Clone the repo and run install.sh from the clone."
  require_agent_cli

  write_blocks report
  copy_skills
  say "copied the skills to $CLAUDE_DIR/skills"
  # The update hook reads this to know which commit's rules are installed.
  git -C "$REPO" rev-parse HEAD >"$(stamp_path)"

  if register_hook "$CLAUDE_DIR/settings.json"; then
    say "registered the update hook in $CLAUDE_DIR/settings.json"
  fi
  if [ -d "$CODEX_DIR" ]; then
    if register_hook "$CODEX_DIR/hooks.json"; then
      say "registered the update hook in $CODEX_DIR/hooks.json. Run /hooks in Codex once to trust it."
    fi
    if [ -s "$CODEX_DIR/AGENTS.override.md" ]; then
      say "warning: $CODEX_DIR/AGENTS.override.md exists, so Codex ignores AGENTS.md and the team rules in it"
    fi
  fi

  if [ "${#CHANGED[@]}" -gt 0 ]; then
    check_contradictions "${CHANGED[@]}"
  fi
}

check() {
  require_agent_cli
  targets
  check_contradictions "${TARGETS[@]}"
}

sync() {
  require jq "$JQ_HINT"
  write_blocks
  if [ "${#CHANGED[@]}" -gt 0 ]; then
    printf '%s\n' "${CHANGED[@]}"
  fi
  copy_skills
}

uninstall() {
  require jq "$JQ_HINT"
  remove_block "$CLAUDE_DIR/CLAUDE.md"
  remove_block "$CODEX_DIR/AGENTS.md"
  unregister_hook "$CLAUDE_DIR/settings.json"
  unregister_hook "$CODEX_DIR/hooks.json"
  rm -f "$(stamp_path)"
  say "uninstalled. The skills in $CLAUDE_DIR/skills stay; delete the ones you do not want."
}

case "${1:-}" in
  "") install ;;
  --check) check ;;
  --uninstall) uninstall ;;
  --sync) sync ;;
  *) die "unknown option $1. Use --check, --uninstall, or no option to install." ;;
esac
