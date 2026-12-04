# Symlinked worktrees — reference

## What `gaw` does

`gaw` is a wrapper around `git worktree add`. It creates the worktree, then
runs `setup-worktree` from the new worktree. Unrecognised arguments pass
through to `git worktree add`, so git's own flags such as `--detach` work.

Run `gaw --help` for the current list.

| Command | Result |
|---|---|
| `gaw <path>` | Worktree at `<path>`, branch named after `<path>`. |
| `gaw <path> <branch>` | Worktree at `<path>` for an existing branch. |
| `gaw -b <branch> <path>` | New branch `<branch>` at `<path>`. |
| `gaw --detach <path>` | Detached worktree. |
| `gaw --init [<path>]` | Ensure the `.git` pointer exists and install the vendor re-link hooks. |
| `gaw --no-ceremony <path>` | Throwaway worktree: skip `.env`, `.mcp.json`, `.serena`, `storage:link`, the app key, and TIA `skip-worktree`. Package sharing still runs. |

## What `setup-worktree` does

`setup-worktree` prepares a Laravel worktree after checkout.

- Finds the parent `.env` by walking up from the worktree and links it.
- Copies `.mcp.json` when it is absent.
- Shares `.serena` at the bundle root by default.
- Runs `storage:link` and generates an application key when needed.
- Applies TIA `skip-worktree` so test-impact changes do not appear in
  `git status`.
- Finds an existing `develop` or `master` worktree and hardlink-copies its
  `vendor/` and `node_modules/` into the new worktree. The package code is
  shared at zero disk cost. Composer's generated autoload data and any
  divergent packages stay private to the new worktree.
- Falls back to a full install when no peer worktree is available.

Run `setup-worktree --help` for the current list.

| Option | Effect |
|---|---|
| `--full-install` | Install packages directly instead of sharing from a peer. |
| `--no-packages` | Skip package handling entirely. |
| `--key` | Generate the app key without prompting. |
| `--no-key` | Skip app key generation. |
| `--bun` | Force `bun install`. |
| `--npm` | Force `npm install`. |
| `--no-frontend` | Skip frontend dependency install. |
| `--serena` | Share `.serena` at the bundle root for this run. |
| `--no-serena` | Do not share `.serena`. |
| `--review` | Alias for `--no-ceremony`. |
| `--no-ceremony` | Skip `.env`, `.mcp.json`, `.serena`, `storage:link`, key generation, and TIA setup. |
| `--dry-run` | Print what would be done without doing it. |

## Configuration

`~/.config/gaw/config` is optional `key=value` configuration read by both
scripts. The supported key is:

```text
share_serena=true|false
```

Command-line flags win over the file.

## House of Smith example

The bundle root is the directory that contains `.bare`. Worktrees live under
its `src/` directory, so run `gaw` from `src/`:

```bash
cd path/to/repo/src
gaw feat/130-import-partner-listing
```

That creates the worktree and the branch `feat/130-import-partner-listing`.
If the branch already exists:

```bash
gaw feat/130-import-partner-listing feat/130-import-partner-listing
```

For a throwaway review worktree:

```bash
gaw --review review/pr-151
```

## Troubleshooting

| Symptom | Check |
|---|---|
| `gaw: command not found` | Confirm `~/.local/bin` is on `PATH` and the `gaw` symlink resolves. |
| No `.bare` found | Run `gaw --init` from the bundle root, or clone the bare repository first. |
| Branch already checked out | Remove the other worktree first, or choose a different branch. Git does not allow one branch in two worktrees. |
| Worktree is dirty | Commit or stop. Do not force removal without operator approval. |
| Packages are stale | Run `composer install` and the frontend install after a lockfile change. The `post-merge` and `post-rewrite` hooks re-link shared `vendor/` when `composer.lock` changes. |
| Setup failed halfway | Re-run `setup-worktree <path>`; it is repeatable. Use `--dry-run` to inspect first. |
