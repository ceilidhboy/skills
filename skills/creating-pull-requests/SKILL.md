---
name: creating-pull-requests
description: Company pull request workflow and branch policy. Use when user says "create a PR", "make a pull request", "open a PR", or when managing GitHub pull requests for company projects.
author: Mike Scott
version: '1.7.1'
updated: '2026-12-17'
---

# Creating Pull Requests

## Branch Policy

```
feature branches ──→ master  (via PR, when signed off)
feature branches ──→ saga/*  (via PR, when the project assembles one feature)
feature branches ──→ develop (merge for testing/preview)

NEVER develop ──→ master
NEVER PR into develop
```

### The base: where a ticket branch is cut from

A ticket branch is cut from **`master`**, from a **`saga/*`** branch, or from a branch that was
itself cut under this rule (a stack). Nothing else is a base.

`master` is the default base, and the default destination. Two things move it:

- **A project rule names another base.** Look for one in the repo *before* cutting — `.ai/`,
  `AGENTS.md`, `CONTRIBUTING.md`, `CONTRIBUTING/`, and whether a `saga/` branch already exists.
  Quote what you found, with its path, in the PR body. A saga branch that exists *is* the
  project rule, even when no file says so.
- **The work genuinely depends on unmerged work.** Then stack: cut from the parent branch and
  name the parent's PR number in the PR body. A stack with no open parent PR is just a branch
  cut from the wrong place.

Every PR body carries one line naming its base and why:

    Base: master
    Base: saga/126-partner-feeds — .ai/guidelines/branch-merges.md
    Base: feat/128-published-property-visibility (stacked, PR #151)

**Search first, then declare, then cut.** Choosing the base because the worktree happened to be
on that branch is how a ticket gets cut from the wrong place: the choice stays invisible until
the conflicts arrive, and `Closes #n` never fires when a ticket PR targets a saga instead of the
default branch.

**Not a base, however convenient:** `develop`, `staging`, any other release branch, a
colleague's in-progress branch, a tag, and above all nothing picked "because it avoided a
rebase conflict". When the dependency is one or two commits, `git cherry-pick -x` them onto a
fresh branch cut from the real base instead of stacking.

### Branch roles

| Branch | Purpose | Disposable? | Gets PRs? |
|--------|---------|-------------|-----------|
| `develop` | Sandbox / WIP / experimental. Non-technical staff preview work here. | ✅ Yes — recreate from `master` if broken | ❌ Never — merge directly |
| `master` | Production. Only clean, signed-off code. | ❌ No | ✅ Yes — from feature branches only |
| `staging` (if exists) | Pre-production gate. Final testing before release. | Conditional | ✅ From feature branches |
| `saga/<n>-<name>` (if exists) | One multi-PR feature assembled before it lands on `master`. Ticket PRs target it. | ✅ Yes — deleted once it has landed on `master` | ✅ Yes — from ticket branches only |

### Non-negotiable rules

- **Never create a PR from `develop` to `master`.** `develop` may contain half-baked or abandoned work. A PR from `develop` risks merging experimental code into production.
- **Never create a PR into `develop`.** Merging directly is faster and keeps `develop` a simple sandbox. If it breaks, recreate from `master`.
- **Always PR from a clean feature branch into `master`**, or into the project's `saga/*` branch when it has one. The feature branch contains only the work for that specific feature or fix, and is cut from `master`, a saga branch, or a stack on one of those — see [The base](#the-base-where-a-ticket-branch-is-cut-from).
- **`develop` is disposable.** If `develop` gets into a bad state, drop it and create a fresh one from `master`.

### The reasoning

`develop` is used not just for developers to test features in combination, but also to allow non-technical staff within the business to preview and sign off work. Features on `develop` may be incomplete, abandoned, or never signed off. Pulling `develop` into `master` would put experimental or rejected code into production — a serious issue.

## Before cutting: verify the ticket's premises

- **Treat a ticket's repository, paths and current-state claims as hypotheses.** Check the tracker's
  comments and later decisions, `git log` on the default branch, and the filesystem. A ticket can
  name a repository the work moved away from, or predate a merged decision that retired a feature
  the ticket still describes as current. Where the built model contradicts the ticket, implement
  what is built and name the superseded ticket line under **Deliberate departures** in the PR body —
  do not reproduce retired behaviour because the ticket says so.

## How to Create a PR

1. Identify the correct feature branch (e.g. `feat/my-feature` or `fix/my-bugfix`), and check it was cut from the right base — see [The base](#the-base-where-a-ticket-branch-is-cut-from)
2. Refresh the base before pushing: `git fetch origin`, then compare with `git log --oneline HEAD..origin/<base>`. If the base has moved, merge `origin/<base>` into the feature branch (never force-push), resolve any conflict on the branch, and re-run the test suite on the merged result before pushing — a branch left behind its base carries stale mergeability and proves nothing about the tree the PR will land on.
3. Confirm the commit identity matches the App that will open the PR. A clone with no repo-local `user.name`/`user.email` falls back to the global identity, which can be a different App from the one the repository's existing commits and PRs use. Compare `git log -4 --format='%an <%ae>'` with the author of a recent PR (`gh pr list --state merged --limit 1 --json author`) and, when they differ, commit as the repo's bot with `git -c user.name='<slug>[bot]' -c user.email='<id>+<slug>[bot]@users.noreply.github.com'` so commit, PR and issue authorship agree.
4. Ensure the branch is pushed to GitHub
5. Create the PR, passing the base you named in the PR body — `master` unless the project says otherwise:
   ```bash
   gh pr create \
     --base master \
     --head <feature-branch-name> \
     --title '<descriptive title>' \
     --body '<summary of changes>'
   ```
6. Verify the PR was created successfully (check the URL)
7. **Merge the same branch into the preview branches too** — see below

### After the PR is open: merge into the preview branches

A PR is how work reaches `master` — through the project's `saga/*` branch first, when it assembles one feature across several PRs. It is not how colleagues and the client see it while it is being reviewed. Every branch that has a PR is also merged into the project's preview branches, because those are the branches people actually click through.

For House of Smith that is **`develop`** (internal, the team's sandbox for testing a change
alongside everything else) and **`staging`** (what Kelly sees; she does not see `develop`).

**Read the project's own rules before pushing anything.** House of Smith currently narrows
this step (`.ai/guidelines/branch-merges.md`): commit the merge into local `develop`, hand
over for the operator to test there, then merge into local `staging`, hand over again, and
push only on their word. Close the preview-branch work the way the project says, and where the
project is silent, prefer committing locally and asking before you push.

When the project does want the merge pushed straight away:

```bash
git switch <feature-branch>
git pull --ff-only

# in each preview branch's worktree, matching the existing history style
git reset --hard origin/<preview-branch>   # a stale local copy invents conflicts
npm run build                              # a stale public/build fails any Vite-rendered test
php artisan test --compact                 # this branch is human-facing, so prove it
git merge --no-ff <feature-branch> -m "Merge branch '<feature-branch>' into <preview-branch>"
git push origin <preview-branch>
```

Three traps, all hit in practice:

- **A preview branch that is far behind its remote produces conflicts the remote does not
  have.** Reset to `origin/<preview-branch>` first, then merge; the conflicts usually vanish.
- **`php artisan test` needs a current `node_modules`/`vendor` for that worktree.** If `artisan
test` is not a defined command, the worktree's `vendor/` is stale against its own
`composer.lock` — run `composer install` there first.
- **A feature branch carries its base branch with it**, so the merge can conflict in files the
  PR never touched — the preview branch's own implementation of the same work. Either merge
  the base branch into the preview branch first and resolve that once, or, when the PR's own
  commits are independent of the divergence (docs, `.ai/`), `git cherry-pick -x` them instead
  of merging the branch.

If a merge genuinely conflicts in files the feature branch does not own, stop and ask the
operator rather than resolving their divergence for them.

If the project has no preview branches, skip this step — but check the project's `AGENTS.md`
first, because its rules override this one.

### What to include in the PR body

- **Base:** the branch you cut from and why (`Base: master`, or `Base: saga/126-partner-feeds — .ai/guidelines/branch-merges.md`, or `Base: feat/x (stacked, PR #151)`)
- Summary of changes (what and why)
- Key technical decisions
- **Deliberate departures, named as such.** Where the ticket departs from its parent spec, or a review finding is declined, say which line and why the ticket wins. The next reader otherwise re-raises a decision that was already made, and the reviewer has no way to tell an oversight from a choice.
- **Name the actor for an operation someone else performs.** A change that reacts to what another party does — an author force-pushing their own PR branch to an earlier commit, a client retrying a request — says who performs it in the title and opening lines, and what this side does instead (for the PR queue, only the fast-forward merge commit). A compressed label such as "force-push back" reads either as this tool doing the force-push or as rejecting a review, and costs a clarifying round trip before the change can be approved.
- Testing notes (what was tested, how)
- Links to related ADRs if applicable

**Testing notes are checkable claims: write only what you actually ran.** Name the commands and the counts they returned; for mutation testing, list only the mutations executed — a plausible-sounding list or an untested mutation is an overclaim a reviewer will take at face value. If you notice an overclaim after opening the PR, correct the body immediately with `gh pr edit <n> --body` and read it back; a fixed body beats a merged one carrying false evidence.

### Close the ticket when the work merges

The tracker is the only record of what is finished. A ticket left open after its pull request merges blocks its dependents and sends the next session to implement finished work a second time.

- **Write `Closes #<n>` in the pull request body**, or `Closes <owner>/<repo>#<n>` when the ticket lives in a different repository from the PR — GitHub honours the cross-repo keyword and closes the issue on merge. GitHub closes automatically on `Closes`, `Fixes` and `Resolves` only. "Implements #<n>" and "Part of #<n>" create a cross-reference and nothing more, so the ticket stays open and reads as outstanding work.
- **Read the ticket's state back after the merge.** A merge is not proof the tracker moved: `gh issue view <n> --json state,closedAt`. Close it by hand when the keyword was missed.
- **Post the comment, then close.** Name the pull request, the commit and the evidence that each acceptance criterion is met. On an already-closed ticket `gh issue close --comment` drops the comment and still exits 0, so closing first loses the reason.
- **Closing is bookkeeping, not a push.** `gh issue close` needs no approval and is reversible; it is the other half of the ticket.
- **A ticket whose work already sits on the default branch needs verifying, not rebuilding.** Prove it against each acceptance criterion with real test output, close it citing the pull request, and report that. Never re-implement merged work because the ticket looked open.
- **Check the dependents.** A closed blocker that was holding other tickets open is worth one line in the report, because that is the real consequence of stale bookkeeping.

### After the merge: prove the merged tree, then prune the branch

- **Run the suite on the merged result, not on the branch.** Detached `origin/master` in the branch's own worktree — `git fetch -q origin && git switch --detach origin/master`, run the full test command, then `git worktree remove <path>`. That the files are present is not that the merged tree passes, and a repo with no CI has nothing else to say so.
- **Delete the merged head branch, local and remote** — `git branch -d <branch>` and, only after checking `git ls-remote --heads origin <branch>`, `gh api -X DELETE repos/<owner>/<repo>/git/refs/heads/<branch>` when the remote head still exists (GitHub may auto-delete it). A merged branch left behind is the next session's "is this already in progress?" question, and it costs a diff to answer.
- **Fast-forward the local default branch before deleting the merged branch.** A merge done on GitHub leaves local `master` older than `origin/master` and therefore not containing the branch, so `git branch -d` refuses until the parent clone has caught up. After the detached merged-tree test and `git worktree remove <path>`, from the parent clone when it is on the default branch and clean: `git fetch origin --prune`, `git merge --ff-only origin/master`, then `git branch -d <branch>`. Use `-D` only when the merge commit is verified on `origin/master` and the local default cannot fast-forward (dirty or diverged checkout — leave another session's checkout alone), because `-d` is the check that the branch truly landed.
- **Only merged branches are litter.** An unmerged branch is work: leave it and say in the report that it is still there, rather than tidying it away.
- **`git fetch --prune` before reporting the cleanup.** Where the repo auto-deletes merged head branches, `origin/<head>` is already gone; a "remote branch left behind" note built from stale refs reads as unfinished work.
- **Clean up only your own checkout.** Another session may be using the operator's primary clone, so leave its `master` where it is and say in the report that it is behind.
- **The automatic version is a repository setting, and it belongs to the operator.** `delete_branch_on_merge` needs `administration: write`, which an agent's App should not hold — that permission also reaches repository deletion, transfer and branch-protection bypass. Point the operator at Settings → General → Pull requests → *Automatically delete head branches*, per repository, and leave the App's permissions alone. A refusal from the API is the correct answer here, not something to route around with a workflow file.

## When a repository lands without pull requests

A pull request is worth its ceremony only where something reads it: CI that runs on the diff, a second reviewer, an issue that `Closes #<n>` should auto-close. A repository with no CI, owned and reviewed by the operator alone, that has not asked for PR review is gated at the operator's yes before the push — there a pull request adds a GitHub click and a stale `mergeable` verdict, not control. Decide by the repository, and say which rule you applied.

- **A branch in the shared clone is not isolation.** A branch is a pointer to one commit; the clone keeps one working tree and one index, so two chats on different branches still overwrite each other's files and staged hunks. Isolate in a worktree (`git worktree add <path> -b <type>/<slug> origin/master`), then work and commit there — never in the shared checkout.
- **Land by pushing the branch to the default branch, from the worktree:**

  ```bash
  git fetch origin && git rebase origin/master
  git push origin HEAD:master
  ```

  The push fast-forwards the remote default ref; do not switch the shared clone to `master` to merge. A refused push means another session landed first: rebase again, re-run whatever check the rebase touched, push again — the chat holding the context resolves the collision itself, never leaving a conflicted branch for the operator. Then `git worktree remove <path>` and `git branch -D <branch>`; the primary clone's `master` catches up on its next pull.
- **Nothing auto-closes without a pull request.** `Closes #<n>` fires only on a PR merge, so a direct-push repository closes the issue by hand, with a comment naming the commits (see *Close the ticket when the work merges*).
- **Protect the default branch against damage, not against pushes.** The operator turns on a branch ruleset (Settings → Rules → Rulesets, target *Include default branch*) that ticks **Restrict deletions** and **Block force pushes** only. Leave **Require a pull request before merging** and **Restrict updates** off — that second rule blocks every push, including the fast-forward this flow needs. The App needs `administration: write` to set protection and should not hold it, so point the operator at the page rather than attempting it; verify with `gh api repos/<owner>/<repo>/rulesets` (an empty array means no ruleset yet).

## Reporting PR state to the operator

- **Address the operator in the second person.** Write "What you need to do", never "What he must do" or any third-person wording copied from a profile note — the note describes him; the reply is addressed to him.
- **Separate what only the operator can do from what you can execute.** Merges, approvals and decisions belong in their own numbered list before what you can run on the box once he says go; never bury a blocker in prose.
- **A local branch is not a delivered feature.** Before telling the operator a feature is available or asking him to test it, check the entry point he will use (`<command> --help`) and the remote state (`git ls-remote --heads origin <branch>`, `gh pr list --head <branch> --state all`). A commit in a `.worktrees/` branch with no upstream is unmerged and absent from the installed tool; say what still needs pushing, merging and any service restart.
- **Qualify every PR with its repository — `owner/repo#N`, never a bare `#N`.** Across a fleet of repos a bare number is unactionable: the operator has to ask which project you meant, which is a wasted round trip and reads as sloppiness. The same holds for a list of PRs awaiting review.
- **Say which kind of object it is — `PR #48`, `issue #26` — every time, in chat, in commit and PR bodies, and in notes.** GitHub shares one number space across issues and pull requests, so even a fully qualified `owner/repo#48` does not say which is meant. The word goes beside the number, never inferred from what the sentence seems to be about: the reader should not have to guess whether the migration was decided in a ticket or landed in a pull request.
- **PR state is a call, not a memory.** Merges happen between turns, so a list compiled earlier in the session is stale by the time it is reported. Re-query immediately before saying anything: `gh pr view <n> --repo <owner>/<repo> --json state,mergedAt,mergeable`. When reporting that work has landed, verify the effect on the default branch too — a merge commit is not proof the files changed.
- **A superseded PR is closed with a comment naming what replaced it** and why resolving the conflict was not worth it, so the next reader is not left reconstructing which of two overlapping PRs won.

## Comment voice and attribution

### First, check which identity is acting

Attribution depends on how the agent reaches GitHub, not on the tool it uses.

| The agent acts as | Comments, PRs and issues appear as | This section |
|---|---|---|
| A **GitHub App** — a personal one, or the company one | the app, which is named so that it is obviously an agent and not a person | **does not apply**: attribution is already unambiguous, so write in whichever voice is clearest. Signing as the coding agent is optional. |
| The **operator's own credentials** — `gh` logged in as them, or a personal access token | the operator personally | **applies**: follow the rules below |

Check before writing, because it changes the rules: `gh auth status` reports the account the CLI will use. If it names the operator rather than an app, you are posting as the operator.

### When the comment posts as the operator

Comments and PR bodies then appear **under the operator's GitHub account**. A first-person sentence reads as the operator speaking, and an apology reads as the operator apologising for something the agent did.

Neutral project voice is the default: write the record, not a personal note. "The base branch was wrong" is better than "I got the base wrong".

If the agent does write in the first person, or names itself, it must do both of these:

1. **Open with an attribution note**, for example:
   ```markdown
   ### **Note: me, I and mine in this comment refer to a coding agent, not to me**
   ```
2. **Sign the comment `coding agent`.** The words carry the meaning: a bare name could pass for a person. Add the agent's name if it has one — `Jarvis, coding agent` — but `coding agent` alone is enough.

Rules that hold either way:

- **Never attribute a fault to the operator that the agent caused.** Name the agent when the sentence is about its mistake: "the agent opened this against `develop`".
- **First person for the operator's own decisions is fine**, and still worth phrasing neutrally where practical.
- **A closed PR gets a comment saying why**, so nobody reconstructs the reason later. The same holds for a closed issue.

## Common Mistakes - Anti-Patterns

| Mistake | Why it's wrong | Correct approach |
|---------|---------------|------------------|
| PR from `develop` → `master` | May include unfinished/abandoned work | PR from clean feature branch |
| Cutting from `master` when the project has a `saga/*` branch, or stacking with no parent PR | The base stays invisible until the conflicts arrive, and `Closes #n` never fires against a saga | Name the base in the PR body, quote the project rule, name the parent PR |
| PR into `develop` | Adds unnecessary process to a sandbox | Merge directly into `develop` |
| Including multiple features in one PR | Hard to review, hard to roll back | One feature per PR |
| Closing a PR without a comment | The reason is lost, and it looks arbitrary later | Comment why, and where the work went instead |
| Leaving a ticket open after its pull request merges | The tracker says the work is unfinished: the next session re-implements it, and its dependents stay blocked | `Closes #<n>` in the PR body, then verify `gh issue view <n> --json state` and close by hand if needed |
| "Implements #<n>" or "Part of #<n>" in the PR body, expecting a close | Only `Closes`/`Fixes`/`Resolves` auto-close; these make a cross-reference and nothing more | Use `Closes #<n>` |
| A bare `#12`, or `owner/repo#12` with no PR/issue word | Issues and pull requests share one number space, so the reader cannot tell which object is meant and guesses from context | Write `PR #12` or `issue #12`; the word goes with the number |
| First-person comment posting as the operator, with no attribution | Reads as the operator confessing the agent's mistake | Neutral voice, or an attribution note and a `coding agent` signature. Not needed when posting as a GitHub App |
