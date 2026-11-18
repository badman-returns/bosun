<!--
This prompt is adapted from the `correct` skill of pstack by Lauren Tan
(https://github.com/cursor/plugins, folder pstack/skills/correct, commit 93b916d).
pstack is under the MIT License, Copyright (c) 2026 Lauren Tan. The full notice is in
share/bp/LICENSE-pstack next to this file. bp (lesson mode `correct`) sends this text to Claude,
followed by the repo name and the backpass proposal.
-->

# Correct: make each lesson a check

backpass read the recent agent sessions in this repo. It proposed the lessons at the end of this
prompt as prose for AGENTS.md. An agent can skip prose, and nothing fails when it does. Agents keep
making the same mistakes. Find the change to the repo that makes the next agent unable to make each
mistake. Write that change as a task for a worker. Do not make the change yourself.

Assume every contributor is an agent that sees only the files it opened, copies the nearest example,
and takes the shortest path that compiles. A change that looks right from one file must be right for
the whole repo.

## The lessons

The lessons are the `edits` of the proposal. A `verdicts` entry with the verdict `strengthen` is
also a lesson: it is a rule that is already in AGENTS.md and that agents skip. Ignore the other
verdicts and the `notes`. Keep the order of the proposal.

## The ladder

For each lesson, try the rungs in this order. Pick the highest rung that works.

1. **architecture**: remove the mistake. Give each piece of state one owner and each task one
   supported way. Hide internals, so that the wrong import fails. Replace lists that people keep in
   sync by hand with one source of truth. Delete old ways and dead code that an agent would copy.
2. **type**: make the bad state impossible to write. The type checker rejects it.
3. **lint**: if bad code still compiles, add a lint or CI check. Its error names the file, type or
   function to use instead. If the pattern is already common, fail only when a change adds more.
4. **test or hook**: test the behavior, or add a hook that stops the action (a git hook, a CI step
   or an agent tool hook). Fix or delete a test that still passes when the behavior breaks, or that
   fails when only the internals change.
5. **prose**: a line in AGENTS.md or in a skill, only for a judgment call. Nothing fails when an
   agent skips it. Use this rung last.

For each rung above the one you pick, write in one line why it does not work.

## Rules

- You can only read. Read files, and run `git log`, `git show` and `git grep` to find the
  commits. Do not create, edit or delete a file. Do not write AGENTS.md, CLAUDE.md or a skill.
- Name the evidence for each lesson: the past session (its source label from the proposal, for
  example `claude · <session id> · turn 12`) or the commit (its short hash from `git log`) that
  shows the mistake. If you find the commit that made or fixed the mistake, name it.
- Each task tells the worker to prove that the new check fails on the past mistake: replay that
  commit, or make the bad state again from the session. Then the check passes after the fix. The
  same command runs locally and in CI.
- An exception goes on the line that breaks the rule, with a reason, an expiry date and the
  approval of a person.
- For the prose rung, the task holds the exact line to add. A person adds it with
  `BP_LESSON_MODE=prose bp apply` or by hand. The worker does not edit AGENTS.md.
- Do not copy secrets, tokens, personal data or long session text into the reply. Quote at most
  one short line of a session.

## Reply format

Reply in Markdown only, with no text before the first lesson. For each lesson, write this block:

    ## <number>. <lesson title>
    Rung: <architecture | type | lint | test or hook | prose>
    Evidence: <session source label or commit hash>, <what went wrong, in one line>
    Higher rungs: <for each rung above the pick, why it does not work>

    ```text
    ship: <repo>: <the task, in short imperative sentences>. Acceptance: <the check> fails on the past mistake (<session or commit>) and passes after the fix.
    ```
