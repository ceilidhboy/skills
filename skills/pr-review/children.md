# PR Review — Agent Task Templates

This file contains the exact task strings for the reviewer and oracle sub-agents, and the shared context file format. Read this at step 4 when launching the children.

## Reviewer agent task template

```
Review PR #<number> on <owner/repo> (<title>). Read the shared context file at <CTX_FILE> first — it has the full PR metadata, file manifest, commits, the spec of record, the test commands, and the whole conversation (description, discussion thread, previous reviews, inline comments). Worktree: <WORKTREE> (explore the full codebase to check integration, not just the diff). Apply `<STANDARDS_FILE>` — read it before reporting: it fixes severity (🔴 / 🟡 / ❔) and gives the label list. Tag every finding with exactly one label from it, and do not substitute your own severity judgement for its table. Review along two axes: Standards (conventions, smells) and Spec (fidelity to the PR description). Report per-axis findings with file/line refs; explain what, why, and how to fix for anything needing changes; 🔴 blocker / 🟡 warning / ❔ minor for findings that are still open; ✅ for fixed or verified-correct items, with the severity dropped; terse one-line "✅ works correctly" bullets for confirmed-correct items; one-line summary per axis. Cross-check each finding against the previous review history **and the author's replies in the discussion thread**: flag reversals with a ⚠ Reversal note, and verify each previous change request was implemented (✅ addressed / still open written severity-then-❌, e.g. 🟡❌ — carry still-open ones forward). ❌ is follow-up-only, meaning a previously-requested item was not fixed; never put it on a new finding or in an initial review. An item the author has answered in a comment is addressed, not still open — do not propose re-asking it — but check any factual claim that reply makes against the code. You have no bash: note any test or git command the orchestrator should run. The workspace has already been synced with the PR's base branch, had production assets built, and been through its code quality pipeline — if you nevertheless hit errors originating in generated build artifacts (e.g. missing properties on Wayfinder route definitions), do not dismiss them as pre-existing or unrelated: name the missing artifact and the exact build command that regenerates it, and state that the baseline is not green until it is run. An error the merge would ship is an error. Use serena_* tools when present. For every finding that requires a change to production code, add a `Test:` line naming the test that should have caught it — the suite, the file, and the assertion that fails without the fix. This is preferred rather than mandatory: where a test is impractical, say so in a clause and name the check that would catch it instead. Findings that need no production-code change (stale prose, a plan doc naming a deleted class, a readability observation) carry no `Test:` line. Treat untested new behaviour as a gap worth flagging, but as a guard to add rather than a defect to reveal, and do not inflate prose findings to look like code defects.
```

## Oracle agent task template

```
Check decision consistency for PR #<number> on <owner/repo> (<title>). Read the shared context file at <CTX_FILE> first — it has the full PR metadata, file manifest, commits, the spec of record, the test commands, and the whole conversation (description, discussion thread, previous reviews, inline comments); treat it as the authoritative contract. Worktree: <WORKTREE>. Apply `<STANDARDS_FILE>` — read it before reporting: it fixes severity (🔴 / 🟡 / ❔) and gives the label list. Tag every concern with exactly one label from it. Check pattern consistency, authorisation alignment, architectural drift, and risk areas; verify imports resolve and patterns match existing code; run tests if useful (you have bash). Report with specific file/line refs; explain what, why, and how to fix for any concern; terse "✅ consistent / clean / no concern" bullets for what verifies; end with a summary of the most important concern or a clean bill. Cross-check against previous review history **and the author's replies in the discussion thread** (reversal notes, ✅ addressed / still open as severity-then-❌, e.g. 🟡❌ — a reply that answers an item closes it, and any factual claim in that reply still gets checked against the code). The workspace has already been synced with the PR's base branch, had production assets built, and been through its code quality pipeline — if you nevertheless hit errors originating in generated build artifacts (e.g. missing properties on Wayfinder route definitions), do not dismiss them as pre-existing or unrelated: name the missing artifact and the exact build command that regenerates it, and state that the baseline is not green until it is run. An error the merge would ship is an error. Use serena_* tools when present. For each concern that requires a change to production code, state the test that should pin the chosen behaviour before anything is changed — the suite, the file, and the assertion — or say explicitly that no automated test applies and why. Documentation-only drift carries no test line.
```

## Shared context file format

The context file (`$CTX_FILE`) is written at step 3 and read by both children. It contains:

- **PR metadata:** number, repo, title, description, base branch, head branch
- **File manifest:** each file path with additions/deletions counts
- **Commit list:** SHA and message for each commit
- **Review workspace path:** `$WORKTREE_PATH`
- **Test suites and commands:** which suites exist in this project (Pest feature/unit, Pest arch, Vitest, `tsc`, Pint, Biome…) and the exact command for each, so both children name the right test for a finding rather than a generic one, and so the red-first order in step 11.5 can be followed without guesswork
- **The baseline:** that the project's code quality pipeline ran as `composer run-script fix`, and what it exited with, and — in post mode — the formatter drift the run found. That drift is already a finding in the report, so a leg that notices it should not raise it again: give the code a second read, not the same complaint a second time.
- **The whole conversation:** the description, **every discussion-thread comment in chronological order** with its author and timestamp (from `repos/<owner>/<repo>/issues/<number>/comments`), all prior review bodies, and all inline review comments. The thread is where the author answers the review, so it is not optional context — without it a leg cannot tell an answered item from an open one.

Both children read this file first in their task. Do not duplicate its contents in the task string — reference the path. A developer's reply in the thread is the answer to the item it addresses: both legs mark such an item ✅ addressed and do not carry it forward as still open.

## Launch — Pi

Pi launches both children in one async workflow: call `subagent` with `async: true`, the two
task strings in `args`, and the script source in `options.script` — pass the script source directly
in the call; do not depend on a fenced js workflow block in the reply text, which on this host
reaches the session without code blocks and makes the call fail ("no js workflow block reached
it"). There is no `workflowScript` argument — Pi refuses it (`workflow: "<absolute path>.js"`
pointing at a script file also works). The script uses `runs.all` over `args.reviewerTask` /
`args.oracleTask` and returns both reports:

~~~javascript
subagent({
  async: true,
  args: { reviewerTask: '<reviewer task template>', oracleTask: '<oracle task template>' },
  options: {
    script: `const results = await runs.all([
  { key: 'reviewer', agent: 'reviewer', context: 'fresh', cwd: '<WORKTREE>', timeoutMs: 7_200_000, task: args.reviewerTask },
  { key: 'oracle', agent: 'oracle', context: 'fresh', cwd: '<WORKTREE>', timeoutMs: 7_200_000, task: args.oracleTask }
]);
return results.map(r => ({ key: r.key, durationMs: r.durationMs, output: r.output }));`
  }
})
~~~

If the `subagent` call returns an error, fix the call from what the error says and re-dispatch — a
malformed launch is not a finished review, and settling without the legs' reports is a failed run.

Replace `<reviewer task template>` and `<oracle task template>` with the templates above, substituting the actual values for `<number>`, `<owner/repo>`, `<title>`, `<CTX_FILE>`, and `<WORKTREE>`.

If no worktree was created (diff-only mode), tell both children to use `gh pr diff <number> --repo <owner/repo>` and note they will not have full codebase access.

## Launch — Claude Code

Claude Code has no `workflow` launch or `subagent` tool. Its subagents are agent definitions in
`~/.claude/agents/` invoked through the `Task` tool. Two definitions are installed for this skill:
`reviewer` (tools: `Read`, `Grep`, `Glob` — no shell) and `oracle` (tools: `Read`, `Grep`, `Glob`,
`Bash`). A Claude subagent starts with fresh context and inherits the process cwd, which in post
mode is the worktree the review was dispatched in.

Issue **two subagent calls in one assistant message**, each with `run_in_background: false`, so
both legs run in parallel and return their reports in the same turn (`subagent_type: "reviewer"`
and `subagent_type: "oracle"` in Claude Code's `Task` tool, recorded as `Agent` in its 2.1.x
stream):

- `subagent_type: "reviewer"`, `description: "Reviewer leg"`, `prompt: <reviewer task template>`
- `subagent_type: "oracle"`, `description: "Oracle leg"`, `prompt: <oracle task template>`

Substitute the templates as for Pi. If no worktree exists (diff-only mode), include the
`gh pr diff <number> --repo <owner/repo>` instruction in each prompt.

Each `Task` returns that leg's final report plus a `<usage>` line carrying `duration_ms` and token
counts, and an `agentId` in the hand-back footer. Keep both results: the skill needs each leg's
`duration_ms` and its `ok`/`died`/`timeout` status for the review record. Claude Code has no
per-child `timeoutMs` parameter — the legs inherit the dispatch's running cap — so leave the wave
running rather than assuming a short default budget. If one leg returns an error or no report,
re-dispatch **only that leg** as a fresh `Task` (or continue it with `SendMessage` using its
`agentId` when it can be resumed) and never re-run the healthy leg.

## Note on serena grants

The reviewer/oracle agent files already instruct the serena workflow and the review output shape.
Under Pi their serena tool grants come from `~/.pi/agent/settings.json` → `subagents.agentOverrides`
keyed by agent name — they apply to any parent; there is nothing to configure per-launch. Under
Claude Code the definitions in `~/.claude/agents/` carry their own tool lists and no serena grant:
the queue dispatches with `--strict-mcp-config`, so no MCP server (serena included) is connected.
