---
name: github-cli-workarounds
description: Use when writing gh bodies or reading issue blockers.
author: Mike Scott
version: '1.1.0'
updated: '2026-12-14'
---

# GitHub CLI Workarounds

## The Problem

When using `gh issue create --body "..."` or `gh gist create` with inline content, the shell interprets special characters:

- **`$variable`** — expanded as a shell variable (e.g., `$content`, `$images`)
- **Backticks `` ` ``** — interpreted as command substitution
- **Double quotes** — broken nesting with the shell's quoting

This causes `Syntax error: word unexpected` or truncated content.

## The Fix: Always Use Temp Files

### Where to write it

Use `mktemp` — it lands in `$XDG_RUNTIME_DIR` (the per-user ramdisk, e.g. `/run/user/$(id -u)`: RAM-backed, wiped on logout, mode-700 private) when set, else `/tmp`. Prefer `/tmp` deliberately only when the file must outlive the session (e.g. a background job's log — the ramdisk is wiped on logout). Scratch files are transient: delete them after the `gh` command.

### For Issues

Write the body to a temp file, then use `--body-file`:

```bash
body_file=$(mktemp)
cat > "$body_file" << 'ISSUEBODY'
Content with $variables, `backticks`, and "quotes" works fine here.
ISSUEBODY

gh issue create --repo owner/repo \
  --title "Issue title" \
  --body-file "$body_file" \
  --label enhancement
rm -f "$body_file"
```

**Important:** Use `<< 'EOF'` (single-quoted delimiter) to prevent shell expansion in the heredoc.

### For Gists

Write to a temp file, then pipe it:

```bash
body_file=$(mktemp)
cat > "$body_file" << 'GISTCONTENT'
Content with $variables here.
GISTCONTENT

gh gist create "$body_file" --desc "Description"
rm -f "$body_file"
```

### For Pull Requests

Same pattern as issues:

```bash
body_file=$(mktemp)
cat > "$body_file" << 'PRBODY'
PR description with $special chars.
PRBODY

gh pr create --repo owner/repo \
  --title "PR title" \
  --body-file "$body_file"
rm -f "$body_file"
```

## Why This Works

- The heredoc (`<< 'EOF'`) with a quoted delimiter prevents ALL shell expansion
- `--body-file` reads the file directly, bypassing shell parsing entirely
- No escaping, no quoting gymnastics, no syntax errors

**One-call form:** when the body is already in this shell, a quoted heredoc inside command
substitution keeps the same literalness with no file to clean up:

```bash
gh pr create --title "PR title" --body "$(cat <<'EOF'
Multi-line body with $literal and `backticks`.
EOF
)"
```

The single-quoted delimiter stops expansion and the real newlines survive; never fall back to
`\n` inside a plain `'…'` argument.

## Common Pitfall: `\n` in Multi-line Bodies

Inside bash single quotes, `\n` is **two literal characters** (backslash + n), not a newline. This means:

```bash
# BROKEN — \n is literal text, not a newline
ga pr create --body 'line1\nline2'

# BROKEN — same issue with ga api -F
ga api ... -F body="line1\nline2"

# WORKS — heredoc + --body-file (or --field with real newlines)
body_file=$(mktemp)
cat > "$body_file" << 'BODY'
line1
line2
BODY
ga pr create --body-file "$body_file"
rm -f "$body_file"
```

**Rule of thumb:** Any time your body/description has more than one line, use `--body-file` with a heredoc. Never use `\n` in inline `--body` / `-F` arguments — it will appear literally on GitHub.

## Field traps: issue dependencies are GraphQL-only

`gh api repos/<owner>/<repo>/issues/<n>` does not carry dependencies. The REST issue object has no
`blockedBy`, so a `--jq '[.blockedBy.nodes[] | select(.state=="OPEN")]'` over it returns `[]` —
indistinguishable from "nothing blocks this" — while `.issue_dependencies_summary.blocked_by` on the
same response reports `1`. Ask the GraphQL connection instead:

```bash
gh api graphql -f query='
{ repository(owner:"<owner>", name:"<repo>") {
    issue(number: <n>) { blockedBy(first: 10) { nodes { number state } } } } }' \
  --jq '[.data.repository.issue.blockedBy.nodes[] | select(.state=="OPEN") | .number]'
```

- **A count and a list that disagree mean the list source is wrong, not the count.** Print both before believing either, and say which endpoint each came from.
- **`gh issue view <n> --json blockedBy` returns the same connection, closed blockers included**, so filter on `state` rather than assuming the field arrived narrowed.
- **An empty list is a claim.** Never report a ticket as unblocked, or a blocker as gone, from a field that the endpoint does not populate.

## Traps when reading PR state or the token's identity

- **`mergeable` is computed asynchronously.** After pushing a merge that resolves a PR's conflicts
  (the base branch folded into the head), `gh pr view --json mergeable` can keep reporting
  `CONFLICTING`, then `UNKNOWN`, for several seconds. Confirm the resolution locally first —
  `git merge-base --is-ancestor origin/<base> origin/<head>` succeeds once the pushed head contains
  the base — then re-query the PR; never force-push to "retry" a stale verdict.
- **`--json` is an allowlist, not a schema.** `gh pr view <n> --json state --jq '"#\(.number) \(.state)"'` prints `#null OPEN`: every field the jq filter names must also be listed in `--json`, and a missing one arrives as `null` with no error. A bare `null` for the number or the title is the field list to check first, not the query.
- **An issue or PR URL can 404 for a private repository when fetched without credentials.** A link
  handed over (a `@url:` in the request, a browser paste) proves nothing when an anonymous fetch
  returns HTTP 404: read the ticket through the App CLI instead — `gh-app org issue view <n> --json
  number,title,body,labels,comments,state` — and never report the 404 as the ticket not existing.
- **An installation token cannot read `/app`.** `gh api /app` wants an App JWT and returns `A JSON
  web token could not be decoded (HTTP 401)` even though the token is valid. To learn which bot the
  token acts as, ask GraphQL: `gh api graphql -f query='{viewer{login}}' --jq '.data.viewer.login'`
  (for example `agent-higgs[bot]`). That login is what the service's comments are authored under.

## When to Activate This Skill

- Creating GitHub issues, gists, or pull requests where the content contains PHP code examples with `$variables`, backtick-enclosed code, or special characters
- Any `gh` command where the body/description is longer than a single line or contains syntax examples
- Reading issue dependencies, blockers, or a ticket's blocked state through `gh`
