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

### Editing an existing issue or pull-request body

Fetch, patch and send back the whole body; there is no field-level edit.

1. Write the current body out with `gh issue view <n> --json body --jq .body`. `--jq` prints a
trailing newline the API string does not carry — strip it (`rstrip("\n")`) before editing, or the
PATCH appends a blank line and your own read-back comparison fails.
2. Replace exact anchors in Python, asserting each occurs once (`body.count(anchor) == 1`) so a
drifted anchor is an error rather than a silent no-op.
3. Send it back with `gh api --method PATCH repos/<owner>/<repo>/issues/<n> -F body=@<file>`: `-F`
reads the file's content as a string, while `-f body=@<file>` sends the literal `@<file>`.
4. Read the body back (`gh issue view <n> --json body --jq .body`) and compare it to the text you
meant to send. A PATCH overwrites the whole field, so anything another writer changed since step 1
is silently clobbered otherwise.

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

**But not when the body quotes a command the shell tool's deny rules refuse.** Deny rules match the
command text you send, not what the shell would run: a body quoting a forbidden phrase (a git
operation the repo bans, a force flag, anything on the deny list) gets the whole call blocked before
`gh` or the heredoc executes — even when the phrase sits inside a Python heredoc's string literal.
Write the body with `write_file` (no shell) and pass `--body-file`; put a script that contains such
a literal in a file and run it by path. Do not rephrase the body just to dodge the rule — the text
was accurate and the rule was matching a substring.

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
- **`gh api user` fails under an installation token, and its 403 body lands on stdout.**
  `gh api user --jq .login 2>/dev/null || true` prints `{"message":"Resource not accessible by
  integration",…}` — gh emits the error body before exiting non-zero and does not apply `--jq`
  to it — so a shell variable captured that way holds the JSON object, not a login, and any jq
  expression or identity comparison built from it silently breaks or matches nothing. Use the
  GraphQL `{viewer{login}}` query above to identify an App; when a script must tolerate both a
  user login and an installation token, validate first:
  `case "$VIEWER" in ''|*[!A-Za-z0-9-]*) VIEWER="" ;; esac`.

## Reading paginated API lists, and distinguishing reviews from comments

- **`gh api --paginate --slurp` returns an array of page arrays, not a flat item list.**
  `.../pulls/<n>/reviews --paginate --slurp` yields `[[review, ...], [review, ...]]`; a jq filter
  written for flat items (`.[] | select(.body | contains("marker"))`) runs on page arrays and
  matches nothing. Flatten first (`add // [] | .[] | select(...)` or `.[][]`). Without `--slurp`,
  `--paginate` emits one JSON document per page back-to-back, which is not one valid JSON value —
  pipe through `jq -s` before filtering.
- **`--slurp` is refused together with `--jq`** (`the --slurp option is not supported with --jq or
  --template`): either keep `--jq` and drop the pagination flags (a `per_page=100` page is enough
  for review lists), or run `--paginate --slurp` bare and pipe into `jq`. And `--jq` takes the
  whole program as one argument — `--jq --arg viewer "$VIEWER" '…'` is read as the program `--arg`
  and fails with `accepts 1 arg(s), received 4`; interpolate shell values into the single quoted
  program string instead.
- **A PR review is not an issue comment.** Review bodies live at
  `repos/<owner>/<repo>/pulls/<n>/reviews` (create `POST`, update body only `PUT .../reviews/<id>`),
  not at `issues/<n>/comments`; list comments with the issue-comments endpoint when looking for the
  discussion thread, and reviews with the reviews endpoint when checking verdicts. Their URLs differ
  too — `#pullrequestreview-<id>` versus `#issuecomment-<id>` — so record the `html_url` the create
  call answered with, never build it by hand.

## Reading a ticket you are about to implement

- **A ticket body is a snapshot, not the current state.** Check the target repository's current branch and recent merged PRs before editing: work can land in a different repository from the tracker, whose pull requests do not close the tracker's issue, so an open ticket may already be implemented. Implement the residual gaps and say what was already in place. Where a later merged change deliberately contradicts an older acceptance criterion, keep the repo's current documented behaviour and flag the tension instead of silently reverting it.
- **A `needs-triage` ticket is evaluated before code, and a shipped piece can contradict it.** Compare the ticket with merged PRs and `git log` on the default branch, not only the working tree. A shipped piece that agrees with the ticket is dropped from the brief as already in place; one that contradicts the ticket (a verdict review where the ticket demands a plain comment) is a numbered decision for the maintainer with a marked recommendation, not a `wontfix`. The answer to those decisions is the triage outcome: amend the ticket body and acceptance criteria to match, post the agent brief, change the labels, close any overlapping ticket as merged into this one, then implement. A ticket whose work spans two repositories is split — file the other half as a sibling ticket in its own repository and reference it by `owner/repo#n` in the amended ticket and brief.
- **`gh` infers the repository from the working directory.** A `gh-app` call made from a scratch directory or from a clone of another repository fails with `Could not resolve to a Repository with the name '<owner>/<wrong-name>'`; run it inside the target clone or pass `--repo <owner>/<repo>` on every subcommand (`issue view`, `comment`, `edit`, `close`). The wrapper names the App owner: `gh-app personal` for a personal-account repository, `gh-app org` for the company org. When a command's output is redirected or written to a file outside the repo, expect the same failure until `--repo` is supplied.
- **Treat named repositories and paths as hypotheses.** Confirm the clone and file exist (`git ls-files`, directory listing) before writing; a checkout path quoted in an old ticket can have moved or gone.
- **A `Decision needed` section is not a blocker when the operator invokes implement on the ticket.** The invocation is the decision: take the recommended option — or the one the shipped code already implements — and name the option taken in the report. Such a ticket often lists options where the chosen branch is already live, so the work is aligning the documentation and pinning the behaviour with a test rather than new code.
- **"The rule must match in three places" names files in more than one repository.** Read each named place (a spec issue body, a skill repo's `SKILL.md`/`guide.md`, this repo's `README.md`) before writing: edit only the places that disagree and say which already matched. A spec issue body named as part of the deliverable is edited in place with the fetch-patch-PATCH-read-back recipe above, through the `gh-app org api --method PATCH ... -F body=@file` wrapper.

## When to Activate This Skill

- Creating GitHub issues, gists, or pull requests where the content contains PHP code examples with `$variables`, backtick-enclosed code, or special characters
- Any `gh` command where the body/description is longer than a single line or contains syntax examples
- Reading issue dependencies, blockers, or a ticket's blocked state through `gh`
