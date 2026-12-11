---
name: missing-prerequisites
description: "Use when required input is missing: stop, don't improvise."
version: 1.0.0
author: Higgs
license: MIT
platforms: [linux, macos]
metadata:
  hermes:
    tags: [fail-fast, pipelines, discipline]
    related_skills: [unexpected-situations, implement, code-review]
---

# Missing prerequisites

A step needs something that is not there: a required script in a manifest, a formatter, a config file,
a dependency, a branch, a secret. The default behaviour — find the parts that are present and rebuild
the step out of them — is the one to avoid, and it is the one an agent reaches for, because it keeps
the work moving and nothing visibly breaks.

## When to Use

- A pipeline step wants a named entry point (`fix`, `check`, `test`, `build`) and the project does not
  declare it.
- A tool, formatter or config the step assumes is absent, and you are about to invoke an alternative.
- You catch yourself writing "…and if that isn't there, fall back to whatever scripts exist".
- You are about to relax a requirement so that a set of existing projects can pass.

## The rule

**Stop. Name the expected thing, name what was found instead, and say there is no substitute.** Do not
assemble one, do not relax the requirement, and do not leave the fallback path in the code as a last
resort — a fallback that exists is a fallback that runs.

Three mechanisms, in the order they bite:

1. **A substituted prerequisite judges the work by a standard nobody claimed.** The project claims one
   pipeline; the run applies another made of leftovers, and the report still reads green. Nobody reading
   it can tell which standard was applied.
2. **It hides the absence for as long as it keeps succeeding.** Weekly work that routes around a missing
   piece means nobody ever has to act on it, so nobody does — months pass and the gap is discovered only
   when someone finally reads the manifest.
3. **Fail fast is the whole point in a development environment.** There is no uptime argument: the missing
   piece is a defect in the project, found on the first run and fixed in minutes. The cost of finding it
   late is every change made on top of it.

## Report it in the channel the caller reads failures from

- **A machine-readable artefact plus a non-zero exit**, where the harness has one: the same shape the
  existing failures use, with an assertion name, the expected value, the actual value (list what *does*
  exist — it is what the fixer will edit) and the revision it applies to.
- **Prose only where a human is watching** — the interactive half of a tool that writes an artefact only
  in its unattended half keeps that split rather than inventing a third behaviour.
- **A new refusal gets its own exit code.** Reusing a code that already means "an assertion failed and
  this file names which" sends the caller looking for a file that was never written.
- **Never let an empty resolution mean "nothing to do".** If resolution can fail, the later step must
  refuse an empty answer rather than loop zero times and report success.

## Keep the written record honest

When the requirement came from the operator rather than from the ticket, the ticket or spec now says the
opposite of what the code does. Report that plainly in the same breath, and amend the document: a spec
left describing the old behaviour is how the next session reintroduces the workaround. Do not implement
both readings and split the difference.

## Before making a requirement hard, measure who fails it

Turning a soft requirement into a hard one is a change with a blast radius, and the operator needs the
number before it lands. Enumerate the population from the source of truth — every repository in the
register, every project in the workspace — and check the actual manifest in each, not the presence of a
file with a suggestive name. Report as a table: which pass, which fail, and what each failing one
*does* declare. Then say what happens to the failures on merge: their runs stop until they are fixed,
which is the intent, and the operator should hear it as a consequence rather than discover it.

If a large fraction of the population fails, the common shape is usually that the requirement was never
real for them; the honest options are to remediate each one (name the cost — often a one-off reformat)
or take them out of scope, and both belong to the operator.

**Audit capability, not only the named script.** What each failing project needs in order to pass is a
second measurement, and it usually splits the population: one group has every part and lacks only the
entry point, another lacks the tooling the entry point would call, and a third has nothing for it to
run. Group them that way in the table, because the decision differs for each — a project that needs one
script composed from scripts it already declares is not the same job as a project that needs a
formatter, a config and a suite.

**Do not name a partial remediation after the whole.** Where a project has no test suite, the pipeline
that can be written runs the formatter and nothing else: say exactly that, and let the operator choose
between adding what is missing and dropping the project from scope. A thin pipeline wearing the full
name is the same dishonesty as a substituted pipeline, one level down — and it is discovered by
whoever trusts the report.

**Copy the config from an existing adopter, then read its strictest rules against its oldest sibling.**
Settings that change semantics rather than whitespace (`declare_strict_types`, `final_class`, strict
comparison, ordered class elements) are behaviour changes, and a project with no suite cannot catch
them. Where the oldest project is the outlier, the minimal preset is the honest starting point and the
stricter config belongs to the projects that already have tests to prove it.

## Pitfalls

- **"It worked" is not evidence the workaround was acceptable.** The substituted path succeeding is
  exactly what makes the gap invisible; success is the signal to check whether the real prerequisite
  was ever there.
- **A requirement softened to fit today's projects never hardens again.** If a project genuinely cannot
  satisfy it, that is a finding about the project to report — not a clause to add to the reference
  implementation.
- **Check the manifest, not the filesystem.** A `pint.json` or a `tsconfig.json` sitting next to a project
  says nothing about whether the pipeline invokes the tool; the declared script is the fact.
- **One entry point per pipeline.** When the project's manifest names the single script that runs
  formatting, linting, tests and type-checks, run that and nothing else. Enumerating its parts to run
  them individually re-derives the pipeline in a second place, and the two drift.
- **Do not audit by URL or by default branch alone.** Read the manifest of the branch the work happens
  on; a skim of the repository's front page can differ from what the branch under review declares.

## References

- [pipeline-retrofit.md](references/pipeline-retrofit.md) — remediating a project that fails the new
  requirement: baseline the suite before and after a mass reformat, dry-run the blast radius, prove
  idempotence, split tooling from output in the commits, and what to say about a project with no suite.
