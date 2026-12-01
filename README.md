# Altid team rules for Claude Code and Codex

The shared rules every Altid agent follows when it writes issues, pull requests and Slack posts, plus the team's skills.
The rules live in [RULES.md](RULES.md). The skills live in [.claude/skills](.claude/skills).

## Install

macOS and Linux:

```sh
git clone git@github.com:Altid-Hjem-Aps/claude.git ~/altid-claude && ~/altid-claude/install.sh
```

Windows:

```powershell
git clone git@github.com:Altid-Hjem-Aps/claude.git $HOME\altid-claude; powershell -ExecutionPolicy Bypass -File $HOME\altid-claude\install.ps1
```

Keep the clone where it is: the update hook runs from it.
The installer needs `git`, `claude` or `codex` on the PATH, and on macOS and Linux also `jq`.

## What it does

- It writes RULES.md into a managed block in `~/.claude/CLAUDE.md`, and in `~/.codex/AGENTS.md` when `~/.codex` exists (or `$CODEX_HOME` is set).
  The block sits between `<!-- altid-team:begin -->` and `<!-- altid-team:end -->`.
  Everything outside it is yours and stays byte-for-byte as it was.
  Do not edit inside the block: the next update overwrites it.
- It copies the skills to `~/.claude/skills`.
- When the block changed, it asks `claude -p` (or `codex exec` when only Codex is installed) whether any of your own rules contradict the team rules.
  Hits are printed in a loud banner and the installer exits non-zero.
  It never changes your rules: resolve them by hand.
  Run `./install.sh --check` to run the check again.

## Updates

The installer registers a SessionStart hook in `~/.claude/settings.json`, and in `~/.codex/hooks.json` when Codex is installed.
At most once a day, when a session starts, it pulls the clone and rewrites the block and the skills if they changed.
When the rules changed, the starting session is told to check your file for contradicting rules and to tell you.
Offline, or with local changes in the clone, it prints one warning line and the session starts as normal.

Codex runs a new hook only after you trust it: run `/hooks` in Codex once after the install.

## Uninstall

```sh
~/altid-claude/install.sh --uninstall
```

On Windows: `install.ps1 -Uninstall`.
It removes the block and the hook. The skills stay in `~/.claude/skills`; delete the ones you do not want.

## Changing the rules

Edit RULES.md in a pull request.
Keep it short: every line lands in every teammate's context.
After changing the installers, run `tests/install_test.sh`.

[examples/CLAUDE.md](examples/CLAUDE.md) is a personal CLAUDE.md you may borrow from. It is not installed.

## License

[MIT](LICENSE) © Lars Støttrup Nielsen
