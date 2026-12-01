# Altid team rules

These are the Altid team rules for issues, pull requests and Slack. They apply to work in Altid repos, Linear and Slack, and to people and agents alike. If any other rule in this file contradicts them, tell the user loudly before you follow either.

## Issues (Linear)

Use /refine-issue to write and file an issue. This is the format:

- English. Plain words first, the short form in parentheses after it.
- Title: a verb plus a concrete result. No internal codes (X9, F-112).
- `## Context`: what is wrong or missing, who it affects, why it matters. The task, not the solution.
- `## Goal`: one sentence that is true when the issue is done, answerable yes or no.
- `## Out of scope`: what this issue does not cover.
- `## Acceptance criteria`: 3 to 6 checkable results, not methods.
- `## Links`: real links on descriptive words, never "see Slack" or a bare number.
- Technical detail goes in a fold at the bottom: `+++ AI Details` on its own line, the detail, then `+++`.
- The test: a reader outside the team can say what needs to happen and why within 30 seconds.

## Pull requests

- English, except the `Test:` line. Title: a Conventional Commit with a scope, such as `fix(energi): show the saved budget right after saving`. It names the result, not the work.
- The body is this and nothing else:

```
What changed and why, in 1 to 3 plain sentences.

Issue: a link to the Linear issue, or "none"
Test: in Danish, what to do and what should happen, or "intet"
Needs: only when real, such as an API deploy or a flag

<details><summary>AI Details</summary>
The technical part: approach, trade-offs, what was verified and how.
</details>
```

- The `Test:` line is in clear, simple Danish, with æ, ø and å. It is the instruction for someone who did not make the change: what to do in the product, step by step, and what they should see. No code names, no issue numbers, nothing they would have to look up.
- No walkthrough of the diff, no file lists, no checklists, no headers.
- The repo's own CLAUDE.md may require extra lines, such as a test cost line. On those lines it wins.

## Slack

- An agent posts through altid-slack-mcp, never the official Slack connector.
- Anything with a body is a short bold topic line with the body as the first reply.
- Put the point or the question in the first line.
- At most 5 lines. The rest goes in Linear or Notion, with a link.
- Reply in the existing thread, in the thread's language.
- No abbreviations or internal names that need a lookup.
- Mention only people who must act, each with what you need from them.
- Never an FYI mention. Never @channel or @here from an agent.
- Never ask a person something you can check yourself.
- No progress updates on your own work unless someone is waiting for it.

## Comments (Linear and GitHub)

- The Slack rules on length and mentions apply: the point first, at most 5 lines, the technical part in an AI Details fold.
