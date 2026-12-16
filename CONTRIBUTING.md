# Contributing

Guidelines for adding or updating skills in this repository.

## Working in the shared clone

Several chats run at once, and the clone at `~/code/ceilidhboy/skills` is shared by all of them. A git clone has one HEAD, one index and one working tree, so two chats that write there change the same files: one chat's uncommitted edit shows in another chat's diff, a branch switch moves another chat's uncommitted work, and a commit can sweep up files nobody reviewed.

**The primary clone is read-only for agents, except for the fast-forward pull after a merge.** An agent may read files there, and run `git log`, `git diff`, `git status` and `git fetch`. An agent must not edit a file, switch a branch, commit or push there. The one write it makes is `git pull --ff-only` in the shared clone after its own change has landed — see *Landing the change* — and it stops and reports when git refuses.

**A change goes in a worktree of its own**, made before the first edit. This repository does not ignore `.worktrees/`, so place it beside `src/`:

```bash
git worktree add ../.worktrees/<slug> -b <type>/<slug> origin/master
```

The worktree has its own HEAD and index, so another chat's edits are not visible in it, and its own edits are not visible to another chat until the branch merges. Cut from `origin/master`, never the clone's `HEAD`, and remove the worktree and the branch after the merge — `symlinked-worktrees` has the details.

Edits in a worktree are not live in `~/.agents/skills` until the branch merges and the primary clone fast-forwards, because the store's symlinks point at the primary checkout. That is deliberate; do not relink the store at a worktree.

**The operator owns the primary clone.** The operator writes there, or names one chat to do so. A chat that finds uncommitted edits there leaves them alone and says so: they are another session's work, not litter.

## Landing the change

This repository lands by pushing a branch straight to `master`, not through a pull request: there is no CI, the reviewer is the operator reading the change in the chat, and the App cannot merge a pull request anyway.

1. Work in a worktree, on a branch cut from `origin/master` (above). Check the change there — a script under `scripts/` where one covers it. Do not run `verify-skills.sh --mode dev` from a worktree: it expects the store's symlinks to point at the checkout it is reading, and they point at the primary clone.
2. Report what changed and how it was checked, and ask the operator before anything is pushed.
3. On the operator's yes, bring the branch up to date and push it to `master` from the worktree:
   ```bash
   git fetch origin && git rebase origin/master
   git push origin HEAD:master
   ```
   A fast-forward lands it. A refused push means `master` moved — another chat landed first — so rebase again and re-run the check if the rebase touched the same files. The chat holding the context resolves this; it never leaves a conflicted branch for the operator.
4. Right after the push, fast-forward the shared clone so the store sees the change: `git -C ~/code/ceilidhboy/skills/src pull --ff-only`. If it refuses — local `master` moved, or another chat's uncommitted file overlaps — report that and leave the clone alone; never force, stash or switch it there. Then delete the branch and remove the worktree: `git worktree remove <path>`, then `git branch -D <branch>`.
5. Nothing here closes a ticket on its own: `Closes #<n>` fires only when a pull request merges, which is how `Socially-Free/auto-pr-review` lands. Close any issue by hand.

## Adding a new skill

1. Create `skills/{name}/SKILL.md` with frontmatter and instructions.
2. Add reference files as needed (`template-x.md`, reference docs, etc.) inside `skills/{name}/`.
3. Update the Skills table in `README.md` to list the new skill.
4. Run `scripts/link-skills.sh` to symlink into `~/.agents/skills/` for local use.
5. Commit and push to GitHub. No other registry or manifest needs updating — `npx skills@latest` discovers skills by scanning `skills/{name}/SKILL.md`.

## Updating an existing skill

Edit the `SKILL.md` file directly, then run `scripts/link-skills.sh` to update the local symlink. After pushing to GitHub, see [Verification after a GitHub install](#2-verification-after-a-github-install) below.

Where a skill embeds bash an agent runs, its behaviour is tested rather than described: the test reads the blocks out of `SKILL.md` at run time and drives them, so there is one copy of the code. The three that exist are `scripts/test-split-times.sh` and `scripts/test-preflight.sh` (both for `pr-review`) and `scripts/test-verdict-wording.sh` (which drives `pr-review`'s identity check and posting state against a stub `gh`); run the relevant one after editing a block, and add a case to it when you add behaviour.

## Verification: two-step workflow

After adding or updating a skill, you should verify it works in two distinct ways:

### 1. Local development verification

Run this immediately after `link-skills.sh` to confirm the local symlinks are correct:

```bash
scripts/verify-skills.sh --mode dev
```

This confirms every skill in the repo has a working symlink pointing to the right location. All 21 should show ✓.

### 2. Verification after a GitHub install

After pushing to GitHub, install and verify as an end-user would. This catches any issues the installer might have (missing files, wrong structure, etc.):

```bash
# Prepare: backup and remove repo symlinks
scripts/prepare-test.sh

# Install fresh from GitHub (select all skills)
npx skills@latest add ceilidhboy/skills

# Verify — default auto mode accepts both symlinks and copies
scripts/verify-skills.sh

# Or use --mode prod for a stricter check (must be real copies)
scripts/verify-skills.sh --mode prod
```

If anything went wrong, restore from the timestamped backup (the script tells you the exact path):
```bash
rm -rf ~/.agents/skills && mv ~/.agents/skills.bak.TIMESTAMP ~/.agents/skills
```

If everything succeeded, clean up old backups:
```bash
scripts/cleanup-backup.sh
```
This prompts for each backup before removing. Use `-y` to remove all without prompting.

## Verify script reference

| `--mode` | What it checks | When to use |
|----------|---------------|-------------|
| `auto` (default) | Accepts symlinks or real directories. Passes either way. | Quick check, or after a GitHub install |
| `dev` | Must be a symlink pointing back to this repo. | After `link-skills.sh` during development |
| `prod` | Must be a real directory with `SKILL.md` (not a symlink). | After `npx skills@latest add` to confirm end-user install |

### Why `--mode prod` expects directories

The `npx skills@latest add` installer copies skill files into `~/.agents/skills/`
(the canonical location). Universal agents like Pi read directly from this
directory — no symlinks needed.

If you also selected Pi (or another agent) in the installer's optional agents
list, symlinks are created in that agent's own directory
(e.g. `~/.pi/agent/skills/`) pointing back to `~/.agents/skills/`. But the
canonical copy remains a real directory. So `--mode prod` showing all
"directory" means the install succeeded correctly — the skills are in place
and ready to use.

## Notes

- Only `skills/{name}/SKILL.md` matters to installers: `npx skills` discovers skills by scanning it, and Claude Code's plugin loader scans `skills/` for one `<name>/SKILL.md` per skill by default. No manifest is needed — a `.claude-plugin/plugin.json` that enumerates the skills adds nothing to that default scan and rots out of date, which is why there isn't one.
- The `README.md` is user-facing (how to install, what's available). Keep the Skills table in sync.
- Run `scripts/link-skills.sh` after any add or update to keep `~/.agents/skills/` current.
