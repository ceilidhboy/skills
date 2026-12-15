---
name: testing-embedded-bash
description: "Test the shell a prompt skill embeds: extract and drive."
version: '1.0.0'
author: Mike Scott
license: MIT
metadata:
  hermes:
    tags: [testing, skills, bash, prompt-artefacts]
    related_skills: [write-a-skill, code-review]
---

# Testing embedded bash

A prompt artefact — a `SKILL.md`, a runbook, an `AGENTS.md`, a playbook — that embeds shell an agent will run is carrying code. That code has no compiler and no caller to raise an error: it fails at the moment an agent pastes it, in a directory nobody is watching. So it gets a test.

The unit under test is **the document itself**. The harness extracts the fenced blocks at run time and executes them, so editing the prose edits the thing under test, and there is exactly one copy of every command. A harness that keeps its own pasted copy drifts the first time somebody fixes the skill.

## When to Use

- A `SKILL.md`, runbook or `AGENTS.md` you are editing embeds shell an agent will paste and run.
- A step in a prompt skill has produced a wrong result in practice and you need to know which block is lying.
- You are reviewing a change to a prompt artefact and want evidence instead of a careful read.
- A block depends on a variable, a path or an environment that the prose sets up in a different step.
- A prompt skill's bash must return a specific exit status, write a specific file, or set a specific mode, because something else reads it.

## Process

1. **Name each block's intent before testing it.** Every block in a prompt is a step with a claim — "assert the workspace", "post the comment", "stamp the phase". The intent is the assertion label, and it is what a failing test should print.
2. **Put the harness beside the skill**, not beside a project test suite: `scripts/test-<topic>.sh` in the same repo, following whatever that repo already does. One `ck`/`assert` helper, one `block <section-regex> <nth-fence>` extractor, one `mktemp -d` workspace.
3. **Drive each block the way an agent will**: one shell call, cwd set as the step expects, placeholders filled as the prose says. Never `source` a block into the harness shell — that lends it the harness's variables and hides exactly the empty-variable failures it will hit in use.
4. **Prototype the block in a scratch fixture before it goes into the document.** Write the candidate to a file, build the tree it expects, put fake externals early on `PATH`, and run it there — the fake should read the fixture's own manifest (`composer.json`, `package.json`) so the fixture, not the fake, decides behaviour. A block that has never run is prose; iterating outside the document is much cheaper, and the guesses it kills (a `jq` filter that returns nothing, a `grep` that exits 1 under `pipefail`) are the ones otherwise debugged through the extractor. Then run the **extracted** copy, so the harness and the document agree. Once it passes on fixtures, run it once against a real input of the kind it will meet — a real project manifest, a live repo layout — because a fixture proves the logic and a real input proves the assumptions.
5. **Assert on external behaviour only**: exit status, files and their modes, git state a human could query, the text printed. Reaching inside the block's logic locks the implementation and stops the prose being edited.
6. **Prove the harness bites.** In a scratch copy of the repo, delete the assertion or the derivation under test, run the suite, and expect specific named failures. A harness that has only ever run green is decoration. Restore afterwards.
7. **Make it findable.** Reference the script from the repo's contributor guide. A test nobody knows about is a test nobody runs — that is the whole difference between a guard and an artefact.

## The single-shell invariant

The highest-value check, because the defect it catches is invisible in review and obvious in use: **each block runs in its own shell**, so a block that *reads* a value the skill derives must *assign* it in the same block. Prose cannot enforce that; a loop over the whole document can. Walk every fenced block, and for each variable the skill derives, fail when the block reads it without assigning it. Allow only the defaulted form `${VAR:-fallback}`, which is self-sufficient by construction.

The defects it finds are the ones a careful author still writes: a step that derives a path and a later step that uses it, a variable documented in one block and consumed in another, a name renamed in one place and not the other. Fix them by repeating the derivation in each block — with the harness asserting the copies identical, so the duplication becomes a checked invariant rather than something to remember.

State the rule in the skill itself too ("a bash call is its own shell; this block re-derives the path") so an agent reading the prose does not have to infer it from the test.

## Mode and status are part of the contract

A block that changes state — pushes, resets, posts, deletes — is only safe in the context it was written for, and a prompt has no compiler to stop the other context running it. So the block asserts its own context before it touches anything:

```bash
# $EXPECTED is the mode this block was written for; the other mode's block is elsewhere in the document.
[ "${MODE:-default}" = "$EXPECTED" ] || { echo "this block belongs to $EXPECTED mode, not ${MODE:-default}" >&2; exit 2; }
```

and the harness drives it both ways: once in its own context for the intended effect, once with the wrong context set for a refusal that changed nothing (exit status, the message, and the state untouched). Without both halves the guard is the operator's memory — the same text pasted in the other mode pushes the branch the document promised never to push, or discards the work the other mode exists to keep, and neither failure leaves a trace a green suite would have caught.

Where another program branches on the exit status, the codes are a contract and each keeps its meaning. A code that already means "an assertion failed and this artefact names which" must not be reused by a new refusal that writes nothing: the caller goes looking for a file that was never produced. Give the new case its own number, state it beside the others in the prose the caller is written from and in the block's comment, and provoke it in the suite — a code documented but never tested drifts back to the nearest free one.

## Pitfalls

- **Track the fence when extracting, not the heading.** A `#` comment inside a block is content, so the in-block rules must come before the section-ending rule; written the other way round, a commented block closes its own section and the test runs against half of it.
- **Index-based extraction dies on the comment line of a block it is skipping.** Asking for block 2 of a section whose block 1 opens with `# …`: block 1 never sets the in-block flag, so its comment hits the section-ending rule and the section closes before block 2 is reached — the extraction comes back empty and reads as a missing block. Give every extractable block its own `####` subsection heading and take each with index 1; the comment-first convention is only safe in sections that ever yield one block.
- **Never pre-set, in the harness, a variable the harness exists to prove the block sets.** Exporting it makes the missing assignment pass, and the test proves the opposite of what it claims.
- **A helper that pipes through `sed`/`awk` with no input returns nothing.** Inside a shell function, `sed -e 's/a/b/'` reads stdin. Pass `<<<"$1"`; an empty output that looks like a mismatch is otherwise very hard to read back to the cause.
- **`${VAR:?message}` exits 1, not the code you documented.** Where the exit status is part of the contract, write `[ -n "${VAR:-}" ] || { echo ... >&2; exit 2; }`.
- **A value computed inside `bash script.sh` is not visible to a trailer outside it.** To assert on a variable the block sets, append the reader to the script and run both as one shell.
- **Isolate fixtures from the repository that encloses them.** A "not a git repository" fixture created under a checkout is inside a repository; run it with `GIT_CEILING_DIRECTORIES` at the fixture root. Set `user.email`/`user.name` in any fixture that commits, or it fails for a reason unrelated to the test.
- **Assert the placeholders are gone — but scope the check to what you fill.** After filling `<number>` and friends, fail if any `<...>` survives in the generated script: a silent placeholder creates a directory literally named `<number>`, and the assertion that catches it then fails on the wrong thing. Before writing that check, enumerate the placeholders in the blocks the harness actually fills — `grep -o '<[a-z][a-z_/-]*>'` over each extracted block. The document as a whole legitimately carries `<ticket>`, `<n>`, `<label>` and `<name>` in prose and in blocks nothing fills, so a scan of the whole `SKILL.md` fires on correct content and teaches you to delete the guard. Note also that a paired placeholder reads as two bare ones: `<owner>-<repo>` greps as `<owner>` and `<repo>`, which is exactly the shape the check should catch when `fill()` misses it. Exit non-zero naming the survivors, so the failure reads as harness/skill drift rather than a path mismatch.
- **Never write `<…>` inside a block, comments included.** `# <manifest> <script>` is a surviving placeholder to every guard the harness has, so the author's own parameter note aborts the fill and the suite stops before the case it was testing. Describe parameters in words (`# manifest file, script name`) and reserve angle brackets for values a filling step really substitutes — then fill is the only thing that has to know their spelling.
- **A placeholder guard must `exit`, and a caller that captures stdout must fill into a file first.** Inside `$(fill …)` an `exit 1` leaves the subshell and the caller runs on with an empty block; a `return 1` is swallowed at every call site. Fill to `$WORK/x.sh` and paste `$(cat "$WORK/x.sh")` into the consumer instead. Where a block carries a placeholder the guard does not know (a `<name>` the test substitutes itself), substitute it *before* calling `fill`, or the guard fires on work the caller was about to do.
- **A block copied between two steps is the same drift as a pasted copy in the harness.** When a later step needs the loop an earlier one already has, the later step says *run that block*. The single-shell rule forces each block to re-derive the paths it reads, and that is a couple of assignments, not a second copy of the loop, its snapshots and its output format. Two copies diverge on the first fix, and the one that is wrong is the one nobody re-read.
- **A block that gains a placeholder aborts the harness at the first fill of that block, not at your
  edit.** The fill guard exits there, so the suite stops early and every later section silently does
  not run; your new case can print `ok` while the run exits non-zero. Read the exit status and the
  final summary line, and teach `fill()` the new placeholder (or substitute it at the call site
  before calling `fill`) in the same change as the block.
- **Establish the harness's baseline before editing the block.** Run the unmodified script against the
  unmodified skill first (`SKILL_UNDER_TEST=<skill path> bash scripts/test-<topic>.sh` where the
  script honours a path override); if it already aborts — commonly the fill guard stopping on a
  placeholder an earlier edit added to a block — then later sections were never running and the
  suite's silence is not yours. Name that drift and repair the harness in the same change rather
  than reading the abort as fallout from your edit.
- **Changing what an assertion block demands also changes the shared fixture.** The base fixture's
  tree decides what every existing case covers: commit there the manifest or file the check now
  keys on, keep the old case that still fails, and add one case per new branch — one where the
  requirement holds and one where it is exempt — so both halves are pinned.
- **`set -e` is suppressed inside a function called on the left of `||`.** In
  `install_x … || install_y …`, a `run cmd` that fails inside `install_x` does not stop the
  function: the next line prints `… completed` and returns 0, the fallback never runs, and the
  caller sees success after a command-not-found. Check the status explicitly (`run cmd || return 1`,
  or `if ! run cmd; then return 1; fi`) whenever a function runs external commands and reports.

## References

- `references/harness-recipe.md` — the extractor function and its index trap, the invariant checker, the fill guard and its self-test, and the fixture shapes that have held up.
