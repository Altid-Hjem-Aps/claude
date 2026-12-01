These are the Altid team rules for issues, pull requests and Slack. If any other rule in this file contradicts them, tell the user loudly before you follow either.

## Issues (Linear)

- Use /refine-issue to write and file an issue. It holds the full format.
- English. Plain words first, the short form in parentheses after it.
- Title: a verb plus a concrete result. No codes.
- `## Context`: what is wrong or missing, who it affects, why it matters. The task, not the solution.
- `## Goal`: one sentence that is true when the issue is done, answerable yes or no.
- `## Out of scope`: what this issue does not cover.
- `## Acceptance criteria`: 3 to 6 checkable results, not methods.
- `## Links`: real links on descriptive words, never "see Slack" or a bare number.
- Technical detail goes in a fold at the bottom: `+++ AI Details` on its own line, the detail, then `+++`.
- The test: a reader outside the team can say what needs to happen and why within 30 seconds.

## Pull requests

- Title: a Conventional Commit with a scope, such as `fix(energi): ...`.
- The body leads with what changed and why, in at most 5 lines.
- Link the issue and say how to test the change.
- No walkthrough of the diff, no file lists, no checklists, and no headers in a small PR.
- The repo's own CLAUDE.md may require extra lines, such as `Test:`. On those lines it wins.

## Slack (agents posting as a person)

- Post through altid-slack-mcp, never the official Slack connector.
- Put the point or the question in the first line.
- At most 5 lines. The rest goes in Linear or Notion, with a link.
- Reply in the existing thread, in the thread's language.
- No abbreviations or internal names that need a lookup.
- Mention a person only when that one person must act, and say what you need from them.
- Never an FYI mention. Never @channel or @here from an agent.
- Never ask a person something you can check yourself.
- No status posts when nobody has to act.
