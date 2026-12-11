# Harness recipe

Working shell for testing the blocks a prompt artefact embeds. Bash, `git`, `jq`; no other dependency.

## Skeleton

```bash
#!/usr/bin/env bash
set -uo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DOC="$ROOT/skills/<skill>/SKILL.md"
[ -f "$DOC" ] || { echo "cannot find $DOC" >&2; exit 2; }

WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
FAILED=0

ck() { # label actual expected
  if [ "$2" = "$3" ]; then printf '  ok    %s\n' "$1"
  else printf '  FAIL  %s\n        got  [%s]\n        want [%s]\n' "$1" "$2" "$3"; FAILED=1; fi
}

exit $FAILED
```

`set -uo pipefail` and never `-e`: a failing assertion is data (`FAILED=1`), not a reason to abandon the remaining cases.

## Extractor

```bash
# block <section-regex> <nth-fenced-bash-block-in-that-section>
block() {
  awk -v s="$1" -v want="$2" '
    inb && /^```/              { inb=0; if (n==want) exit; next }
    inb                        { print; next }
    $0 ~ s                     { f=1; n=0; next }
    f && /^#/ && $0 !~ s       { exit }
    f && /^```bash/            { n++; inb=(n==want); next }
  ' "$DOC"
}
```

The order of the rules is the point. The in-block rules come first, so a `#` comment inside a fence is printed as content instead of terminating the section.

A section is a heading regex (`'^### 2a[.]'`, `'^#### Post mode asserts'`); the escaped dot keeps `2.` from matching `2a.`. `^#` ends the section at the next heading of any level.

**Index 2 and above needs its own heading.** The in-block rules only track the block being *wanted*; a block the extractor is stepping over never sets `inb`, so its opening `#` comment hits `f && /^#/` and closes the section. `block '^#### Run it' 2` therefore returns nothing while `block '^#### Run it' 1` works, and the failure reads as "cannot extract the block". Give each extractable block a `####` of its own (`#### Run it`, `#### Stage and push`) and take every one with index 1.

## Filling placeholders

```bash
fill() { # block [repo] [branch] [sha]
  local repo="${2:-Owner/Repo}" branch="${3:-feat/x}" sha="${4:-$(rev-parse HEAD)}"
  sed -e "s|^REPO='<owner/repo>'|REPO='$repo'|" \
      -e "s|^HEAD_BRANCH='<PR_HEAD>'|HEAD_BRANCH='$branch'|" \
      -e "s|^HEAD_SHA='<PR_HEAD_SHA>'|HEAD_SHA='$sha'|" \
      -e 's|<owner>-<repo>|Owner-Repo|g' \
      -e 's|<number>|7|g' \
      <<<"$1"
}

# First: which placeholders do the blocks you fill actually carry? Prose and unfilled blocks
# legitimately hold <ticket>, <n>, <label>, <name> — never scan the whole document.
for spec in '^### 0[.]:1' '^#### Post mode asserts:1'; do
  printf '%s: ' "$spec"
  block "${spec%:*}" "${spec##*:}" | grep -o '<[a-z][a-z_/-]*>' | sort -u | paste -sd, -
done

# Then: refuse to run a script a placeholder survived into.
fill "$(block '^### 2[.]' 1)" > "$WORK/step.sh"
left=$(grep -o '<[a-z][a-z_/-]*>' "$WORK/step.sh" | sort -u | paste -sd, -)
[ -z "$left" ] || { echo "unfilled placeholder(s) in the generated script: $left" >&2; exit 2; }
```

Anchor line-level substitutions with `^VAR=` so the same text in prose is not rewritten, and use `|` as the delimiter — paths and URLs contain `/`.

Put the surviving-placeholder guard inside `fill()` itself so every caller is covered, and have it name the survivors: otherwise the run reaches a path or a directory called `<number>` and fails on the artefact logic instead. Check the paired placeholder by hand after a rename — `<owner>-<repo>` substitutes as a pair, so a bare `<owner>` left in the enumeration above means the pair regex stopped matching.

The guard `exit`s, and it has to: most callers redirect (`fill "$BLOCK" > "$WORK/x.sh"`) and a bare `return` is swallowed there, but a call site that captures stdout is a subshell, where `exit 1` only ends the subshell and the consumer runs on with an empty block. Convert those call sites to fill a file first.

```bash
# A substitution the guard cannot know about goes in before fill, not after.
fill "$(sed -e 's|<name>|t0|' <<<"$STAMP")" > "$WORK/stamp.sh"
out=$( XDG_RUNTIME_DIR="$RT" bash -c "$(cat "$WORK/stamp.sh"); printf '%s\n' \"\$SPLITS\"" )
```

Self-test the guard in the suite rather than trusting it: copy the document with one placeholder renamed, run the suite against the copy (`SKILL_UNDER_TEST=<copy> bash "$0"`, guarded by an env flag so the inner run does not recurse), and assert the output names that placeholder and says why — not a `FAIL` line, and not a pass. It dies at the first `fill`, so the inner run costs a second.

## Single-shell invariant

```bash
BLOCKS="$WORK/blocks"; mkdir -p "$BLOCKS"
awk -v dir="$BLOCKS" '
  /^```bash/ { n++; f = dir "/" sprintf("%03d.sh", n); inb=1; next }
  inb && /^```/ { inb=0; next }
  inb { print > f; next }
' "$DOC"

leaks=""
for file in "$BLOCKS"/*.sh; do
  for var in REVIEW_DIR REPORT_FILE PR_HEAD PR_HEAD_SHA CURRENT_BRANCH MODE; do
    grep -qE "\\\$\{?$var([^A-Za-z0-9_]|$)" "$file" || continue
    grep -qE "^[[:space:]]*(export[[:space:]]+)?$var=" "$file" && continue
    leaks="$leaks $(basename "$file"):$var"
  done
  # a defaulted read is self-sufficient; a bare one is not
  if grep -qE '\$WORKTREE_PATH' "$file" && ! grep -qE '\$\{WORKTREE_PATH:-' "$file"; then
    leaks="$leaks $(basename "$file"):WORKTREE_PATH"
  fi
done
ck no_leaked_variables "$leaks" ""
```

List the variables the document actually derives. On failure the output names block file and variable, which is a precise instruction — go and add the derivation line to that block.

## Mutation check

```bash
cp -a "$REPO" /tmp/mut && cd /tmp/mut && rm -rf .git
python3 - <<'EOF'
p = 'skills/<skill>/SKILL.md'
s = open(p).read()
s = s.replace('REVIEW_DIR="$XDG_RUNTIME_DIR/pr-review/<owner>-<repo>/<number>"\nCTX_FILE=', 'CTX_FILE=', 1)
open(p, 'w').write(s)
EOF
bash scripts/test-<topic>.sh | grep FAIL   # expect the specific cases, by name
```

Expect *named* failures. A mutation that produces only unrelated failures means the case for that rule is missing — add it before the change, not after.

## Destructive and refusable blocks

The blocks that write need three cases each, because "did the right thing" is only a third of the contract:

```bash
# 1. its own mode: the intended effect, and the tree left exactly as the block promised
( cd "$WT" && env PATH="$BIN:$PATH" MODE=post bash "$RUN" ) > "$WORK/out" 2>&1; ck ran $? 0
ck reversed "$(git -C "$WT" show HEAD:app/Styled.php | cmp -s - "$WT/app/Styled.php" && echo same || echo changed)" same
ck nothing_staged "$(git -C "$WT" status --porcelain)" ""

# 2. the wrong mode: exit 2, the reason, nothing touched
( cd "$WT" && env PATH="$BIN:$PATH" MODE=present bash "$RUN" ) > "$WORK/out" 2>&1; ck refuses $? 2
ck refusal_says_why "$(grep -c 'belongs to post' "$WORK/out")" 1
ck refusal_changed_nothing "$(git -C "$WT" status --porcelain)" ""

# 3. its input missing: the guard, not a partial run
rm -f "$RT/pr-review/Owner-Repo/7/pipeline.tsv"
( cd "$WT" && env PATH="$BIN:$PATH" MODE=post bash "$RUN" ) > "$WORK/out" 2>&1; ck missing_input $? 2
```

**Byte-identity is a content comparison, not a clean status.** An empty `git status --porcelain` proves the index and the worktree agree with each other, not that the file is what HEAD says: `cmp` it against `git show HEAD:<path>`. And treat untracked files as a separate claim — a formatter rewrites tracked files, a build script creates new ones — so a block that promises nothing changed promises it about tracked content, and the suite should assert the build output survives and is named in the output. Otherwise the promise is wider than the behaviour.

**Two commands over one file is one file.** Where an aggregate is assembled from several sources, add a case with two sources touching the same path: a per-source sum and a de-duplicated set disagree there and nowhere else. A single-source fixture passes whichever arithmetic the block uses, which is how a double count reaches a report.

**Run the read-only blocks against a real input.** Point the artefact directory at scratch (`XDG_RUNTIME_DIR="$WORK/rt"`) and run the resolution or assertion block inside a real checkout of the kind it will meet: it only reads, so it costs nothing, and a real manifest kills assumptions a fixture shared with the fake. Never in the same breath as a block that writes.

## Fixtures that have held up

- **A clone, then a rewritten origin URL.** `git clone <local upstream> <wt>` gives real remote-tracking refs (`refs/remotes/origin/<branch>`) without a network; `git remote set-url origin https://github.com/Owner/Repo.git` afterwards lets a URL-comparison assertion see a realistic slug. Nothing fetches, so the fake URL costs nothing.
- **Gitignored dependency directories** (`vendor/`, `node_modules/` in `.gitignore`) so "dependencies present" and "tree clean" can both be true at once; delete the directory to break the dependency assertion.
- **Fake executables early on `PATH`** that append to a log, to prove a step *did not* install or build: `for cmd in composer bun npm; do printf '#!/bin/sh\necho "%s $*" >> "%s/log"\n' "$cmd" "$WORK" > "$WORK/bin/$cmd"; chmod +x "$WORK/bin/$cmd"; done`, then assert the log is empty.
- **A fake that reads the fixture's own manifest**, when the block under test decides *what to run* rather than doing it. The fixture's `composer.json` then drives the behaviour, so a case is one JSON string and the fake never has to grow. Keep it to the two things composer does that the block depends on — `run-script <name>`, and `@script` references: `jq -r --arg s "$1" '.scripts[$s] // empty | if type=="array" then .[] else . end' composer.json`, expanded recursively, each leaf through `sh -c`. Add one formatter stand-in (`pint` that appends a line to one tracked file) and the same fake serves every project shape.
- **`GIT_CEILING_DIRECTORIES="$WORK"`** for the "not inside a repository" case, because the test tree usually sits inside one.
- **A detached checkout** (`git checkout --detach <sha>`) as the *passing* case wherever the consumer adds worktrees detached — the interesting assertion is then the sha, not the branch name.
- **File modes** read with `stat -c %a`: a `600` artefact and a `700` directory are claims a test can check and a human cannot eyeball.
