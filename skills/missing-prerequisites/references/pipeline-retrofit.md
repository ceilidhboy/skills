# Retrofitting a missing pipeline into a project

For the remediation side of this skill: a project that must now pass a hard requirement and does not,
because it never had the tooling. Auditing the population is the other half — this file is what to do
to each one afterwards, and what evidence the change needs before the owner merges it.

## Order

1. **Baseline the suite first, and write the numbers down** (`php artisan test` → passed / assertions).
   Without a before, "the tests still pass" says nothing about what the reformat changed, and the
   change under review is usually a mass reformat.
2. **Install the missing tool** (a formatter, a static analyser, a check script) and **copy its config
   from a project that already runs it** — verbatim, `notPath` lists included. Projects that are copies
   of one another must format identically; a hand-written config is a second standard nobody agreed to.
3. **Measure the blast radius with a dry run before committing anything** (`vendor/bin/pint --test`,
   `biome ci`, `prettier --check`) and report the file count. The owner is being asked to merge a
   reformat of N files, and N is their decision, not a footnote to it.
4. **Run the fixer, then re-run the check.** A second check run must pass: a formatter that rewrites
   its own output again is not idempotent, and every later run of the pipeline churns the tree.
5. **Re-run the suite and compare counts with the baseline.** Some fixers are semantic rather than
   cosmetic: strict comparison, modernised casts, multibyte string functions, `self::` qualification,
   `declare_strict_types`, `final` classes. Identical counts on both sides is the only evidence they
   were safe here.
6. **Split the commits when the retrofit also installs the tooling** — manifest, lockfile and config
   in one, the mechanical output alone in the next. The reviewer then approves one small diff and skips
   one large one. A single commit hides the decision inside the noise it created.
7. **Name the semantic fixers and the files they touched in the change description**, so the reviewer
   knows which hunks deserve more than a skim.
8. **Write the `fix`-shaped entry point last**, composed from what the project already declares, and
   check it composes: every `@script` reference resolves, the manifest still validates, and the script
   is listed. Say in the description that the individual scripts it calls are unchanged.

## When the project has no suite

The pipeline that can be written runs the formatter and nothing else. Do not add a test step that
would fail for want of tests, and do not call the result a code quality pipeline: say exactly what it
does. The owner's choices are to add a smoke test (one that boots the app, or fetches the home route)
or to leave the project out of scope until it has one — both are theirs, and a one-test minimum is a
legitimate answer where the suite would otherwise be empty.

## Pitfalls

- **Do not run the whole pipeline to prove a composed script on a machine without the project's
  dependencies.** Install, then run; a failure for want of `vendor/` or `node_modules/` is evidence
  about provisioning, not about the script.
- **The formatter's own config can change behaviour on the oldest sibling.** Check whether
  `declare_strict_types` is on in the config being copied before applying it to a project with no
  suite to catch the consequences; the minimal preset is the honest starting point there.
- **A dry run that reports files is not permission to commit them.** The count goes to the owner first
  when the project is not yours, and the reformat is one PR per project, not one PR across the family.
