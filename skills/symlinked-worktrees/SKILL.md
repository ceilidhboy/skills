---
name: symlinked-worktrees
description: >
  Use by default whenever a git worktree is created or set up in a
  bare-bundle Laravel checkout; when implementation needs branch isolation;
  or when the operator mentions gaw, setup-worktree, worktrees, or symlinked
  worktrees.
author: Mike Scott
version: '1.1.0'
updated: '2026-12-14'
---

# Symlinked worktrees

This skill decides **how** a worktree is created, not **whether** one is
needed. Do not create a worktree just because this skill is loaded.

Use `gaw` for every worktree creation **in a bare-bundle checkout** (one with `.bare`). `gaw`
creates the worktree and runs `setup-worktree`, which shares `vendor/` and `node_modules/` with a
peer worktree by hardlink. Do not use plain `git worktree add` there.

In a plain clone with no `.bare` (a repository whose docs describe an ignored `.worktrees/`
directory, say), `gaw` has nothing to set up: follow the repository's own layout and create the
worktree with `git worktree add .worktrees/<name> -b <type>/<slug> origin/<default-branch>` from
the default branch. Repository docs outrank this skill.

If a plain clone does not ignore `.worktrees/`, a worktree created inside it shows as untracked in
the main checkout — and the main checkout may hold another session's uncommitted work — so put the
worktree outside the working tree instead (a sibling directory beside `src/`, such as
`<repo>/.worktrees/<name>`). Cut the branch from `origin/<default-branch>`, never local `HEAD`: the
main checkout can sit several commits behind `origin`.

## Default behaviour

0. A repository's own documented convention — `AGENTS.md`, `docs/agents/*` — decides how worktrees
   are made there and outranks this skill: skip the `gaw` steps when it says something else. **When
   that convention sends you to plain `git worktree add`, cut the branch from the remote's default
   branch explicitly** — `git worktree add .worktrees/<slug> -b <type>/<slug> origin/<default>` —
   because the clone's own HEAD may be sitting on an older feature branch, and a branch cut without
   a start point inherits it; the symptom is a pull request carrying another session's commits.
1. If the operator names a worktree, use it.
2. If the current worktree can host the branch, use it. Do not create one.
3. If a worktree is needed, run `gaw <path> [<branch>]` in a bare-bundle checkout; in a plain
   clone use `git worktree add` per the repository's documented layout.
4. If `gaw` is missing, or a bare-bundle checkout has no `.bare`, stop and ask.

## Common commands

Run from the directory that contains `.bare` and the worktree parent,
usually the bundle root or its `src/` directory.

- `gaw <path>` — worktree at `<path>`, branch named after `<path>`.
- `gaw -b <branch> <path>` — new branch at `<path>`.
- `gaw <path> <branch>` — existing branch at `<path>`.
- `gaw --detach <path>` — detached worktree.
- `gaw --no-ceremony <path>` — throwaway worktree: no `.env`, `.serena`, or
  app key.
- `setup-worktree [<path>]` — repair or re-run setup on an existing worktree.
- `setup-worktree --dry-run [<path>]` — show what setup would do.

`gaw --init` ensures the `.git` pointer and hooks exist in a bundle root.
See [reference.md](reference.md) for every option.

## After creation

1. `cd` into the new worktree.
2. Confirm `git status` and `git branch --show-current`.
3. Run one focused test before starting work.
4. If a peer worktree changed `composer.lock`, run `composer install`.

## Removal

`gaw` and `setup-worktree` add and set up worktrees. They do not remove
them. Remove a worktree with the regular git command:

```bash
git worktree remove <path>
```

If git refuses because the worktree is dirty, stop and ask the operator.
Do not use `--force` without approval. Use `git worktree prune` only to
clear metadata for a worktree directory that is already gone.

**After the pull request merges, close the loop in the same session**: remove the worktree, then
fast-forward the parent clone — `git -C <clone> pull --ff-only <remote> <default>` — and remove the
now-merged local branch. A clone left on the pre-merge commit is the stale base the next session
cuts from, and an abandoned `.worktrees/<slug>` makes the next `git branch -d` ambiguous.

**Pruning a backlog of merged worktrees and branches in one pass:** for each linked worktree,
require both a clean `git status --porcelain` and `git merge-base --is-ancestor refs/heads/<branch>
origin/<default>` before touching it; remove with `git worktree remove` (no `--force`), then
`git branch -d <branch>`, and `git worktree prune` at the end. Leave any dirty or unmerged worktree
alone and report it, and skip branches the operator asked to keep (a dormant spike branch can be
fully merged and still wanted). Branches with deleted remotes show as `gone` in `git branch -vv` —
a gone upstream is not proof of a merge; the ancestor check is.

**When the clone refuses to fast-forward because a merged file is dirty, the edits are work, not
litter**: export them (`git diff > /tmp/edits.diff`), apply that diff onto `origin/<default>` in a
scratch worktree with `git apply --3way` (clean means they never conflicted with the merge), commit
and open a PR for them; then in the main clone `git stash push -- <the dirty paths>`,
`git merge --ff-only origin/<default>`, `git stash pop`, which re-applies the same diff over the new
base. Never `reset --hard` or `checkout --` the dirty files — the edits are usually the next
session's untracked lesson and survive only in that working tree.

## Committing in a worktree

- **Match the repository's commit identity.** In a clone with no repo-local `user.name`/
  `user.email`, read the recent commits (`git log -1 --format='%an <%ae>'`) and pass the same
  identity with `git -c user.name=... -c user.email=... commit` — global git config can name a
  different App's bot, so commit and pull-request authorship disagree.
- **Replacing a whole file when `write_file` refuses it as a partial or paginated read**: do not
  retry unchanged. Replace it in one `patch` call with the whole old content as `old_string` and
  the new content as `new_string`, or re-read it with explicit `offset=1, limit=2000` first.
  `read_file` can redact token-like lines or flag a file it returned in full as partial, and the
  write guard honours that.

## Stop conditions

Stop and ask the operator when:

- `gaw` or `setup-worktree` is not on `PATH` in a bare-bundle checkout.
- A bare-bundle checkout has no `.bare` directory, and nothing in the repository says how a worktree
  is made there.
- The branch is already checked out in another worktree.
- The target worktree is dirty or has an unfinished operation.
- Dependency sharing fails and a full install would be needed.

## Do not

- Do not call `git worktree add` directly in a bare-bundle checkout, except where rule 0 sends you
  there.
- Do not call `git worktree move`; the scripts do not support moving.
- Do not edit the skills store or the linked skill from a worktree. When a skill is repo-tracked
  and the store symlinks to the primary clone's working tree, editing through the store path dirties
  the main checkout and edits the wrong copy: edit the file at its worktree path and commit on the
  branch. The live skill keeps the old content until the branch merges — that lag is expected, not a
  failure, so verify the change in the worktree, not by loading the skill.
