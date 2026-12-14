---
name: debugging-discipline
description: Verification is not diagnosis, and finding the delta when something worked elsewhere. Migrated out of the bundled `systematic-debugging` skill.
author: Higgs
version: '1.0.0'
updated: '2026-12-13'
---

# Debugging discipline

Two parts of the debugging loop that the bundled `systematic-debugging` skill does not cover: what to
do when *nothing has failed yet*, and what to do when it worked somewhere else.

## Verification is not diagnosis

"Does this work?" is not root-cause work, and running the elimination discipline before anything has
failed inverts the order of both. When nothing is broken yet:

1. **State the acceptance criterion before running.** Name the artefact, exit code, field or output
   that will prove it works — written down *first*, so the result cannot be reinterpreted after the
   fact. Same reason a test's failing condition is written before the code that satisfies it.
2. **Run it once and check the criterion against what you wrote.**
3. **Now** there is a failure to explain, and the rival set, the discriminating probe and the stopping
   condition all belong at that point.

Enumerating reasons an unverified thing might fail — or designing probes for a fault that has not
occurred — spends runs proving what nobody doubted, and reads as hunting for a problem instead of
establishing a baseline. It also hides the real outcome behind a hypothesis list: the point of a first
run is the observation, not the theory.

**Pre-flight is the legitimate exception**, and it is not elimination: check that the prerequisites
exist and that the target implements the convention it is about to be judged against (is the
dependency installed, is the tooling the procedure calls actually present) before spending the run.
That is what stops you testing the wrong thing and then misdiagnosing the result.

## Establish the delta when it worked elsewhere

"It was fine on the old box" is a datum, not nostalgia: a shared code path cannot explain a difference
between two installs, so **the differentiator is still unfound and no fix is yet justified**. A patch
that silences the symptom without naming the delta is a symptom fix, however cleanly it passes its
probe.

Work the delta from artifacts, not from reasoning:

1. **Confirm the build is actually the same.** Two installs on the same version/commit eliminate a code
   regression in one step; then only configuration, data, and topology can differ.
2. **Diff the configs.** An export/backup of the old install usually contains the old `config.yaml`
   (`unzip -p <export>.zip config.yaml`, or the backup dir) — diff it against the live one instead of
   asking the user what they had set.
3. **Diff the topology, not just the keys.** Which process, transport, or thread executes the failing
   path on each side? A managed turn, a daemon, a spawned child, or an executor-thread offload can
   differ between two installs with identical config.
4. **Attribute the failure to a process before theorising.** The failing line's own timestamps plus the
   pid/unit/argv of whatever produced it (`ps -o ppid= -p $$` for the process running your tools,
   `journalctl -u <unit>`, `/proc/<pid>/cmdline`) turn a guess into a fact; a failure that appears only
   in non-unit child processes is a topology finding.
5. **Test each candidate delta directly.** Toggle or emulate the candidate and re-run the loop; a delta
   you have not falsified is a hypothesis, and a config difference that looks suspicious is routinely
   innocent.

---

*Migrated 13 December 2026 out of the bundled `systematic-debugging` skill so it could be returned to
stock and resume receiving upstream updates.*
