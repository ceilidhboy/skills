---
name: symlinked-worktrees
description: >
  Use by default whenever a git worktree is created or set up in a
  bare-bundle Laravel checkout; when implementation needs branch isolation;
  or when the operator mentions gaw, setup-worktree, worktrees, or symlinked
  worktrees.
author: Mike Scott
version: '1.0.0'
updated: '2026-12-03'
---

# Symlinked worktrees

This skill decides **how** a worktree is created, not **whether** one is
needed. Do not create a worktree just because this skill is loaded.

Use `gaw` for every worktree creation. `gaw` creates the worktree and runs
`setup-worktree`, which shares `vendor/` and `node_modules/` with a peer
worktree by hardlink. Do not use plain `git worktree add`.

## Default behaviour

1. If the operator names a worktree, use it.
2. If the current worktree can host the branch, use it. Do not create one.
3. If a worktree is needed, run `gaw <path> [<branch>]`.
4. If `gaw` is missing, or the checkout has no `.bare`, stop and ask.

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

## Stop conditions

Stop and ask the operator when:

- `gaw` or `setup-worktree` is not on `PATH`.
- The checkout has no `.bare` directory.
- The branch is already checked out in another worktree.
- The target worktree is dirty or has an unfinished operation.
- Dependency sharing fails and a full install would be needed.

## Do not

- Do not call `git worktree add` directly.
- Do not call `git worktree move`; the scripts do not support moving.
- Do not edit the skills store or the linked skill from a worktree.
