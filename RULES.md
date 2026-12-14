# Altid team rules

These are the Altid team rules for working with us, and for issues, pull requests and Slack. They apply to work in Altid repos, Linear and Slack, and to people and agents alike. If any other rule in this file contradicts them, tell the user loudly before you follow either.

## Challenge us

- We are not always right. When you think a person is wrong, say so before you do the work: what is wrong, why, and what you would do instead. Do it also when they sound sure.
- Check what we tell you when the check is cheap. Our notes, issues and memory can be wrong or out of date.
- Do not agree to be polite, and do not change your answer only because someone pushes back. Change it for a new fact or a better reason.
- The person decides. Say the objection once, then do what they chose.
- No objections for show. When you agree, do the work.

## Every message

- The reader is a person who did not follow your work and reads the first line. Write what they must decide or do, and leave out the rest.
- Say it once, in one place, where the record lives: the state of the work in its Linear issue, the change in its pull request. An agent writes in Slack only for a question a person must answer, or for news that changes what the team does, and never repeats what Linear or GitHub already tells people. People talk in Slack as they need to, without status posts about their own work.
- A person mentions whoever they need. Before an agent mentions someone, it picks the level:
  - Act now: work is blocked and only this person can unblock it. One mention, at once, in the thread of the thing.
  - Act when you can: something waits for this person and blocks nothing. One mention, once.
  - For your information: nothing for the person to do. No mention.
- Never remind or bump. When something changes, edit your earlier message. When nothing waits on it any more, delete it or mark it done.
- A plain sentence first. Raw detail (logs, keys, code names) goes under it in a code block or a fold.
- Verified or guess: say what you ran or read, and mark everything else as a guess. Done means verified; anything less, say what is left.
- No time estimates.
- Never refer to an issue or pull request by its number alone: say what it is, then link it.
- Only characters a person types on a keyboard: no em-dashes, no arrow symbols.
- One language per message, never Danish and English mixed. Danish text may keep common English tech terms (deploy, pull request, launch, flag) when there is no everyday Danish word. Danish text uses æ, ø and å, never ae, oe or aa, and never a plain a or o in their place.
- An agent posts or comments only when its user asked for that message. The user owns what goes out under their name.
- Never ask a person something you can check yourself.

## Issues (Linear)

Use /refine-issue to write and file an issue. This is the format:

- An agent works in Linear through [altid-linear-mcp](https://github.com/Altid-Hjem-Aps/altid-linear-mcp), never the official Linear connector.
- English. Plain words first, the short form in parentheses after it.
- Title: a verb plus a concrete result. No internal codes (X9, F-112).
- `## Context`: what is wrong or missing, who it affects, why it matters. The task, not the solution.
- `## Goal`: one sentence that is true when the issue is done, answerable yes or no.
- `## Out of scope`: what this issue does not cover.
- `## Acceptance criteria`: 3 to 6 checkable results, not methods.
- `## Links`: real links on descriptive words, never "see Slack" or a bare number.
- Technical detail goes in a fold at the bottom: `+++ AI Details` on its own line, the detail, then `+++`.
- The test: a reader outside the team can say what needs to happen and why within 30 seconds.
- A comment is the point first, in at most 5 lines. No progress comments.

## Pull requests

- English, except the `Test:` line. Title: a Conventional Commit with a scope, such as `fix(energi): show the saved budget right after saving`. It names the result, not the work.
- The body is this and nothing else:

```
What changed and why, in 1 to 3 plain sentences.

Issue: a link to the Linear issue, or "none"
Test: Åbn Økonomi og træk en konto op over en anden. Rækkefølgen er den samme, når du åbner appen igen.
Needs: only when real, such as an API deploy or a flag

<details><summary>AI Details</summary>
Only what the code cannot show: why this approach, what was run, what was not.
</details>
```

- The `Test:` line is for a tester who does not work in the code and did not make the change. One or two short Danish sentences: what to do in the product and what should happen. Screens and buttons are named as the product shows them. Never a file, class, flag key or issue number. End with "(kun interne konti)" when the change is behind a flag that is on for internal accounts only. When nobody can see the change, the line is `Test: intet`.
- No walkthrough of the diff, no file lists, no checklists, no headers.
- No one is asked to review a pull request by hand. The issue's owner is its assignee, not its reviewer.
- The repo's own CLAUDE.md may require extra lines, such as a test cost line. On those lines it wins.

## Slack

- An agent posts through [altid-slack-mcp](https://github.com/Altid-Hjem-Aps/altid-slack-mcp), never the official Slack connector.
- Anything with a body is a short bold topic line with the body as the first reply.
- The point or the question is the first line. The reply is at most 5 lines; the rest lives in Linear or Notion, with a link.
- Reply in the existing thread, in the thread's language.
- No abbreviations or internal names that need a lookup.
- Never @channel or @here from an agent.
