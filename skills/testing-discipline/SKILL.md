---
name: testing-discipline
description: What counts as a red, over-specified tests, false greens, and honest retrofits. Migrated out of the bundled `test-driven-development` skill.
author: Higgs
version: '1.0.0'
updated: '2026-12-13'
---

# Testing discipline

The parts of test-first work that the bundled `test-driven-development` skill leaves implicit: what
actually counts as a red, when the test rather than the code is wrong, what the green suite hides, and
how to retrofit honestly.

## An `ImportError` is not a red

When the module does not exist yet, the only failure available is the import — which proves the file is
absent, not that the test states behaviour correctly. Create the module with a stub returning an empty
value, then re-run: you should now see one assertion failure per test, each quoting the string or value
it expected. That is the red worth keeping.

## Prove red against the previous revision rather than by reverting your work

When the test lands after the fix — a repair, or a check added to code that already shipped — the red is
still obtainable, and costs one command: `git worktree add /tmp/red <pre-fix-rev>`, put the new test in
that tree, run it there. It proves the test catches the actual defect, and it never dirties the branch
you are working on. A test that has only ever been green is a syntax check.

## When the test fails: code wrong, or test over-specified

Default to fixing the code — but first check that the test is asserting behaviour and not an internal
representation. Two failures look identical from the traceback:

- **The code is wrong** → fix the code.
- **The test is over-specified** → fix the test, and say so out loud.

An assertion that pins internals fails against correct code: asserting `"sev/high" in html` when the
page deliberately renders a `high` chip, or a helper whose default fixture date is not the date the test
meant to pass. "Fixing" the implementation to satisfy that makes the output worse. When you change the
expectation rather than the implementation, report it as *the test was wrong* — a test that fails for
the wrong reason is as misleading as one that passes for the wrong reason, and silently editing it looks
like hiding a defect.

## Refactor is where the green suite lies to you

A suite that went green on the first implementation has not been tested against itself. Three moves
belong here, in this order; skipping them is how "we did TDD" still ships defects:

1. **Hunt false greens.** A negative assertion (`assertNotIn`, `assertFalse`, "no section when empty")
   passes against an empty return value, so it is green while testing nothing at all. For each one, add
   a positive control in the same test asserting the output is non-empty and right.
2. **Take newly-noticed defects back to red.** Tidying a helper is when grammar bugs, plural/empty-state
   errors and off-by-one boundaries become visible. Write the failing test for the defect first, watch it
   fail, then fix it. The refactor step licenses no untested edit, however small.
3. **Then simplify.** Only after 1 and 2, with the suite green at every step. Delete dead code left by
   the first pass (unused import, unused helper, a `setUp` that sets an attribute nothing reads).

## Traps that produce a green that means nothing

- **Vacuous negative assertions** — `assertNotIn(x, out)` is green when `out` is empty; pair every one
  with a positive control. The same trap catches a consistency check that compares two derived values:
  when both come out empty they match, and the check announces agreement between nothing.
- **Asserting the input, not the output** — a scripted edit that asserts each anchor matched exactly
  once and then writes the file without applying the replacements reports every assertion green and
  changes nothing. After any scripted patch, read the artefact back and assert the post-condition: the
  new text is present and the old text is gone.
- **Invented expectations** — an expected line count or string length you guessed rather than measured
  fails for reasons unrelated to the behaviour, and teaches nothing when it flips. Assert the property:
  non-empty, contains the marker, agrees with the other set.
- **Asserting on the document instead of the element** — in HTML tests a bare token check
  (`assertIn("needs-high", html)`, and its `assertNotIn` twin) matches the stylesheet, which defines
  every class whether or not it is ever applied. Both directions then pass or fail for reasons unrelated
  to behaviour. Assert on the element's own attribute: `assertIn('class="needs needs-high"', html)`.
- **A source-grepping guard test matches the comment that explains the bug.** `assertNotIn("186
  archives", src)` fails the moment the docstring quotes the banned literal to explain why it was
  banned, and passes for a file that assembles the same string at runtime. Assert the behaviour; if the
  source really must be read, assert on the assignment form (`'"approved": "'`) and say in the test which
  form is meant.
- **Invented fixtures** — a hand-written sample is a guess about the real format, and the guess is what
  breaks.
- **A "dry run" nobody proved is a dry run.** Every mode that promises *no writes* — `--dry-run`,
  `--plan`, a preview, a validation pass — needs a test that runs it against a live store and asserts
  the store is unchanged afterwards: the row count, a checksum, or the absence of the specific rows it
  would have written. Without that test the classifying helper and the persisting helper get conflated,
  the command prints "nothing written" while the data is already gone, and the next run reads a store
  that no longer matches the input. It is worse than no dry run, because the message is the assurance.
  Green suite, silent corruption, and the only surviving evidence is the rows themselves.
- **A check that only runs inside a script's `main()` is not a test.** A parity or consistency check —
  two counts that must agree, a source and its mirror — invoked by a CLI fires on the day it is written
  and never again, so a change to the path it guards can retract the only thing that was watching. Put
  the assertion in the suite as a function and let the script import it: the script keeps the
  human-facing output, the suite keeps the guard.

## Prefer captured fixtures over invented ones

When the input is a real artifact — a provider's email, an API response, a log file, a PDF — capture the
actual bytes once into `tests/fixtures/` and assert against those. Real payloads carry the quirks
documentation omits: misspelled field labels, plural/singular variants of the same marker, tracking
redirects wrapped around the text, HTML with no plain-text part. Each quirk is a defect an invented
fixture would have hidden. Keep the capture script beside the fixtures so they can be refreshed when the
format changes.

## Retrofitting an untested module (only when the user asks for it)

The Iron Law assumes the code does not exist yet. It does not licence deleting working code when
production code is already in place and the user directs a retrofit. Do not pretend the cycle happened
either. In that case:

1. **Capture real artefacts as fixtures first** (see above). The fixtures are what makes the retrofit
   honest — they encode behaviour that actually shipped.
2. **Write characterisation tests that pin the CURRENT behaviour.** Expect some to fail: each failure is
   either a real defect or a wrong expectation, and deciding which is the whole value of the exercise.
   Fix code where it is wrong; fix the expectation — and say so — where the test was wrong.
3. **Every change after that point is test-first.** The retrofit is a starting line, not a licence.

Label the two kinds of test in the report so nobody assumes the whole suite was red-first.

## Reporting the cycle

The cycle is evidence, so report it as evidence rather than as process narration: named the failing
assertion, what turned it green, what the refactor changed. The refactor is the step agents skip and the
one the user checks — if it produced nothing, say so rather than inventing a move to look thorough.
Discovering a defect while tidying goes back to red before it is fixed.

---

*Migrated 13 December 2026 out of the bundled `test-driven-development` skill so it could be returned to
stock and resume receiving upstream updates.*
