---
name: long-running-services
description: "Use when a daemon needs a home: unit, paths, stop control."
version: 1.2.0
author: Hermes Agent
license: MIT
platforms: [linux]
metadata:
  hermes:
    tags: [systemd, daemon, service, systemd-user, operations, deployment]
---

# Long-Running Services

## When to Use

A process that outlives one run and supervises children of its own: a dispatcher, a queue
worker pool, a watcher that spawns and waits. Also when asked "where should this run?",
"which profile owns it?", "where do its logs go?" or "how do I stop it without killing the
work in flight?".

Not this skill: a check that runs and exits on a schedule — that is a Hermes cron job, see
`hermes-cron-jobs`. The boundary is in step 1 below.

**Every service test run is streamed live into the conversation as it happens, without being asked
again.** This operator has had to remind more than once: never wait for settlement and report a
summary only. Send an interim update the moment the trigger answers and the item is claimed, then
forward journal lines, state rows and stream events at each milestone (step 9 spells out what to
show).

## Procedure

### 1. Rule out a scheduler before designing a unit

A scheduled job is the answer only if the process **finishes inside its own interval and needs
nothing from the previous run**.

- Hermes cron is a loop **inside the gateway**, and a `--no-agent` script occupies a cron
  worker for its entire runtime. A job whose runtime can exceed its interval therefore
  overlaps itself and blocks other jobs; that is a service, not a job.
- Anything that must **survive a gateway restart** must live outside the gateway. Gateway
  restarts happen on every update and config change, and `KillMode=mixed` takes the children
  with it.
- A job whose work is event- or capacity-driven ("dispatch when a slot frees") cannot be
  expressed as "every N minutes" at all.

### 2. Check who can supervise at boot

```sh
loginctl show-user "$USER" | grep Linger        # must be Linger=yes
systemctl --user list-unit-files --no-pager
ls ~/.config/systemd/user/
```

`Linger=yes` is what makes a user unit start at boot **without anyone logging in**. Without
it, `WantedBy=default.target` is true only for as long as a session exists. `systemctl --user`
needs no root; never escalate a user unit to a system unit just to get boot start.

### 3. Copy the closest existing unit rather than writing from scratch

```sh
cat ~/.config/systemd/user/hermes-gateway.service
```

Take from it, deliberately: `Type=simple`, `Restart=always`, `RestartSec`, the explicit `PATH`,
`WorkingDirectory`, `StandardOutput=journal`, and `[Install] WantedBy=default.target`.

**Decide the restart bound by what the service is for — the gateway's answer is not universal.**
`StartLimitIntervalSec=0` never gives up, which is right for a service that must always be
available (the gateway) and wrong for one that drains work: an unbounded crash loop spins the
box that is also running its children, and nothing tells you it is doing so. For a
work-draining service bound it instead — `RestartSec=15`, `StartLimitIntervalSec=300`,
`StartLimitBurst=10` — so a deterministic crash lands in `failed` after ten attempts in five
minutes, a state `systemctl --user status` shows. The bound is only worth having if something
watches `failed`; if nothing does, say so rather than assuming the bound is the alarm. Put
`StartLimitIntervalSec` and `StartLimitBurst` in `[Unit]`: that is where systemd 255 documents
them, and the older `[Service]` placement is deprecated.

**`KillMode=mixed` is a precondition for the drain in step 7, not an optional extra.** The
default `control-group` sends SIGTERM to *every* process in the cgroup, so the moment
`systemctl stop` arrives the children die and no graceful stop is possible. `mixed` signals only
the main process and leaves children to finish.

### 4. Decide whether the service belongs to a profile at all

A process that spawns subprocesses and writes its own SQLite needs nothing from a profile. Keep it **profile-free** — no `HERMES_HOME`, no
dependency on the gateway — and name the unit after the work (`pr-queue.service`), not after
Hermes, so the boundary stays visible.

**Say what stays shared.** Profile-free removes the gateway from the lifecycle; it removes no
state. A service that spawns `pi` uses the same `~/.pi/agent` as interactive sessions, so an
extension, agent or model added for interactive work silently joins every dispatched run. That
is parity, usually what you want — but record it, because the other reading (that dispatched
runs are isolated) is the one people assume and act on.

Reporting is the separate half: one cron job in **the profile that owns the messaging
channel** reads the service's state and speaks. Check that profile can actually deliver
before choosing it:

```sh
grep -A6 '^platforms:' ~/.hermes/config.yaml          # home_channel present?
grep -n '^platforms:' ~/.hermes/profiles/<name>/config.yaml   # absent = no delivery
hermes -p <profile> cron status
```

A profile with no `home_channel` cannot be the reporting home, however good its skills are;
the credentials a service needs may also live in only one profile's home, so prefer the
absolute path to a wrapper script over inheriting a profile's environment.

### 5. Set PATH explicitly — units get no login shell

Nothing sources `~/.bashrc`. Copy the PATH line from a working unit and **verify the binary
resolves under it** before trusting the unit:

```sh
env -i PATH="<the unit's PATH>" command -v <binary>
```

Two traps that bite silently: the system `node` may be older than what a tool under
`~/.hermes/tools/` needs (the tool then crashes on startup with a syntax error in its own
bundle, which reads as "the service is broken"), and `~/.local/bin` may be missing from the
default unit PATH.

**Hermes's bundled runtimes are versioned and old directories get pruned — follow them with a user-local wrapper, do not pin them.** A unit whose PATH names `~/.hermes/tools/node-<version>-linux-x64/bin` and/or a `~/.local/bin/node` symlink into it breaks silently when Hermes installs a newer Node and prunes the old directory: resolution falls through to `/usr/bin/node` (on Ubuntu 24.04 Node 18, which lacks `node:module.enableCompileCache` that Pi's bundle imports), and every dispatched review dies in seconds with an empty trace and that SyntaxError in its `.err`. Do not repoint the version pin after each Hermes update; install user-local wrappers at `~/.local/bin/node`, `npm` and `npx` (no sudo, no root-owned wrapper executing binaries from a writable home) that resolve the newest `$HOME/.hermes/tools/node-*/bin` at invocation (`ls -d ... | sort -V | tail -1`). `node` falls back to `/usr/bin/node`; `npm`/`npx` guards must check `[ -n "$d" ] && [ -x "$d/node" ] && [ -e "$d/npm" ]` before execing the bundled script, then fall back to a distro binary if present or exit 127 with a clear message. Keep any versioned Node directory out of the unit's `Environment=PATH=`; make `~/.local/bin` first and keep bun, `/usr/local/bin`, `/usr/bin` behind it. If a unit PATH edit happens, run `systemctl --user daemon-reload` before restarting; verify through the unit's PATH with `env -i HOME=/home/<user> PATH="…" sh -c 'command -v node; node --version; pi --version'`. Unit tests should assert the unit PATH contains no `node-<version>` entry and resolves `node` to `~/.local/bin/node`; wrapper tests should use a temp `HOME` to prove newest-version selection, npm/npx dispatch, and clear failure without tools. Avoid installing the wrapper in `/usr/local/bin`: a root-owned system path would run binaries from a user-writable home, and under root `$HOME=/root` it would silently fall back to Node 18.

**Capture host-level setup in the team repo, not in memory.** New-VPS and move-host steps belong in `Socially-Free/hermes-agent` (on branch `docs/vps-host-setup` until merged): `docs/runbooks/vps-host-setup.md` is the rebuild/move runbook, and `scripts/install-node-wrappers` links the canonical wrappers from the `auto-pr-review` checkout into `~/.local/bin` and verifies Node ≥ 22, npm, npx and Pi under the clean service PATH. Run that script when rebuilding or moving the VPS, and update the runbook and script in the same change whenever a host-level rule like the Node-wrapper setup changes — a live-box fix that exists only in a shell history will be missed on the next install.

**Enumerate every external command the service runs, and every one its children run.** Work the
service performs on its own behalf — cloning, installing dependencies, calling a forge CLI — runs
under the unit's `PATH` too, and a missing package manager there is the silent kind: installer
tooling commonly warns and carries on, so the work is half-provisioned while the unit still reports
`active`, and the failure surfaces later as a child's own preflight or a run with no dependencies.
Check them together:

```sh
for command in <the commands the service and its children call>; do
  printf '%s -> %s\n' "$command" \
    "$(env -i PATH="<the unit's PATH>" command -v "$command" || echo MISSING)"
done
```

A manager named by a repository's lockfile but absent here disables a whole class of work, and a
repository that declares a frontend with no lockfile at all gets no install path from a lockfile-
driven toolset — both are decisions to make before the service runs unattended, not after.

**Make the consumer's own pre-flight agree with what provisioning installs.** An assertion that
demands an installed dependency merely because a manifest exists (`package.json`, `composer.json`)
blocks work that never declares an installable package set; key it on what declares one — a
committed lockfile — so the check and the installer name the same artefact, and a scaffolding
manifest demands nothing.

### 6. Place the state, the traces and the scratch separately

| What | Where | Why |
|---|---|---|
| lifecycle, restarts, errors | journald (`StandardOutput=journal`) | already rotating; `journalctl --user -u <unit>` correlates with crash and restart |
| database and per-run traces | XDG state: `~/.local/state/<name>/` | survives reboot and logout; keep it out of the repo |
| worktrees, artefacts, sockets | `$XDG_RUNTIME_DIR/<name>/` | wiped at logout/reboot, which is correct for scratch |
| the code | the repo clone | never write runtime state into it |

Check journald is persistent before relying on it: **no `/var/log/journal` means volatile
storage**, and every log line dies at reboot — the wrong choice for an unattended multi-day
run whose output you will want to audit afterwards.

**Per-run traces need a retention rule decided before they accumulate.** They are large (a
review's event stream is megabytes, not kilobytes), so cap them by **size**, not by age: an age
rule deletes the window a slow burndown is still working through. Prune oldest-first, and only
traces whose work is **terminal and successful** — a running trace is live and a queued one is
about to matter, so either being pruned for being old destroys the evidence. Keep failed traces
until a human removes them. Have the database row store the trace's path: a pruned trace then
reads as pruned rather than missing, which is what makes a wrong prune diagnosable.

### 7. Make SIGTERM drain, not kill

`systemctl --user stop` is the ordinary stop, so it must be the *polite* one:

- The supervisor traps SIGTERM, stops claiming new work, waits for in-flight children, exits.
- Set `TimeoutStopSec` **longer than the hard cap on one unit of work**, not its typical
  runtime. A review that usually takes 17–25 minutes and is abandoned at 45 needs 3600s; sizing
the timeout to the usual 1800s SIGKILLs a legitimate run mid-drain, which is the exact failure
the drain exists to prevent.
- `KillMode=mixed` is required for any of this to happen (step 3).
- A hard kill stays available as the emergency lever, and is expected to lose work.

The mechanism behind this rule: anything with a lease-and-retry scheme charges an **attempt**
when an in-flight row is abandoned, and attempts are usually capped — so repeated hard stops
do not merely lose a run, they strand entries permanently in a `failed` state that then needs
a human. Prefer the drain.

Give the operator a second lever that does not touch running children: a **pause flag** the
supervisor reads each loop (a row in its own database), so "stop taking new work" is
instantaneous and survives the process being killed. Do not reach for a global agent pause
(`hermes pause`) as the service's stop — it stops the whole agent, not the burndown.

**Seed the pause flag at install, and never re-seed it.** A first install that starts burning a
backlog before anyone has watched a single unit of work is the wrong first run; a service that
demands arming after every reboot is the wrong steady state. Seed it to paused, clear it once
with the service's own resume command, and let it persist across reboots from then on.

**Add a signal as the third lever when one unit of work at a time needs watching.** `resume` opens
the gate for the whole backlog and `pause` closes it; a **signal** — the semaphore operation, so
`signal`, never "pulse" — opens it for a counted number of claims (default 1), and the supervisor
closes the gate itself, through the same write `pause` makes, once the budget is spent and nothing
is in flight. Spend the permit **inside the claim's own transaction**, not at the job's end: a job
that fails and returns its item to the queue then leaves the gate closed with the item visible,
waiting for another signal, which is what makes a signal useful for testing a fresh daemon. Keep
the budget as a row on the run — absent means unlimited, so a `resume` during a signalled run can
lift the cap by clearing it — and show the claims left in the status view.

**A control command another process writes is only noticed when the loop wakes.** `pause`,
`resume` and `signal` write rows the supervisor reads, so they reach it only if the loop's idle
wait looks: a wait that blocks until the next poll tick leaves a typed `signal` or `resume`
sitting unnoticed for up to the whole poll interval (five minutes at the default), with nothing in
the journal to say it was received. Read the gate — the paused flag and the claim budget — on
each short wait slice and return from the wait when it differs from what the loop last saw, so the
ordinary gate/sweep/fill path runs at once; quiet slices must do no other loop work. Prove it by
starting the supervisor with `poll_interval` set to an hour, leaving it idle and paused, running
the CLI command against the running process, and asserting the work starts within seconds —
restarting the service after the command tests the restart, not the lever.

**Opening a run adopts every pending item, not just an open run's.** Pausing closes the active
run, so a `signal` or `resume` from paused finds no open run to move waiting items from: re-tagging
only the open run's rows (or unassigned ones) leaves backlog attributed to a closed run, and a
status grouped by run then reports nothing in flight and nothing to go while a worker is running
an item. When a signalled run's budget is spent, close it and pause in the same act; the next
signal or resume opens a fresh run and moves all still-pending items into it. Log a signalled
budget only while one remains: the gate is read in the same loop that starts the worker, which can
spend the single claim before the next pass, and a line reading "0 claim(s) allowed" after a
signal allowed one reports the race, not the gate.

### 8. Guard memory in software, not with `MemoryMax`

A cgroup cap OOM-kills the **whole unit**, in-flight children included, and a per-process cap
cannot see children that live in another cgroup (container runs). Instead have the supervisor
refuse to claim new work when `MemAvailable` drops below a floor measured on this box — the
same guard a capacity measurement uses — so the service degrades to idle rather than dying
mid-work. Leave `MemoryMax` off unless the entire unit dying is the acceptable outcome.

**Derive the floor, never pick it.** The threshold must exceed one unit of work's footprint
*plus* the OS working set, or it admits a claim onto a box that is already swapping: a review
tree measured at 1.4–1.9 GB on a box whose measured `MemAvailable` floor at N=3 was 2.4 GB sets
the guard at 2 GB, while the 700 MB a measurement script aborts a level at would not. `MemoryHigh`
is a reasonable belt alongside it — soft pressure reclaims and throttles where a hard cap kills
every child at once — but it never replaces the claiming guard, which is what stops the *next*
claim from tipping the box.

### 9. Enable, then prove it

```sh
systemd-analyze verify systemd/<unit>.service   # syntax, ExecStart executable, section placement
systemctl --user daemon-reload
systemctl --user enable --now <unit>
systemctl --user status <unit>
journalctl --user -u <unit> -n 50 --no-pager
systemctl --user restart <unit>      # proves Restart= and the stop path, not just the start
```

**When the installed unit is a symlink into the repo, a restart does not load the edit.** Pulling
the repo changes the file on disk, but systemd still holds the parsed definition from the last
daemon-reload: `systemctl --user restart` prints "The unit file, source configuration file or
drop-ins of <unit> changed on disk. Run 'systemctl --user daemon-reload' to reload units" (a
warning only) and starts the process with the **old** `Environment=`/`ExecStart=`. Run
`systemctl --user daemon-reload` before the restart, then confirm the new process really got the
change by reading `/proc/<MainPID>/environ` and resolving a newly added command through that
`PATH` — never trust the unit file's contents as proof the running process has them. Equally,
editing `~/.config/systemd/user/<unit>` through that symlink edits the repo's main checkout
working tree: make the change in a feature worktree, copy it into place for the live reload, and
restore or pull the merged copy into main so the checkout is not left dirty.

**Prove the crash path with a kill, and read back the settings systemd actually loaded.**
`systemctl --user kill -s KILL <unit>`, then check `systemctl --user show -p MainPID -p NRestarts`
and the journal (`Main process exited, code=killed` then `Scheduled restart job, restart counter is
at 1` next to the `RestartUSec` interval). A directive placed in the wrong section is accepted at
daemon-reload and ignored at runtime, so read the effective values back:
`systemctl --user show <unit> -p Restart -p RestartUSec -p KillMode -p TimeoutStopUSec -p MemoryHigh -p MemoryMax -p StartLimitIntervalUSec -p StartLimitBurst`,
and for memory caps compare the cgroup's own `memory.high` / `memory.max` under
`/sys/fs/cgroup<ControlGroup>/`.

**When the unit's `ExecStart` runs a script from a repo clone, restarting does not update the
code either.** Pull (`git pull --ff-only`) the clone the symlink or path resolves into before the
restart, and restart after the pull, or the service starts the old commit; confirm the running
process picked the merged change up (a changed journal line, the new behaviour on its first tick)
rather than assuming the restart reloaded it.

**`is-active` proves the process started, not that it works.** Read the first real tick's
outcome — the journal line, the state row's outcome column, the first API call's result —
before calling the install done. A supervisor can sit `active` while its first poll or import
has failed, and that tick is the only place missing credentials surface; `status` shows none
of it.

**Whenever a test run is started, print the running output as it happens — every time, not only
when asked.** Print the trigger command and its immediate answer, then poll in bounded waits and show the evidence at each stage: new journal lines, the
state row and settings read straight from the service's own database, and the key events of the
run stream (artefacts written, the subprocess commands and their outcomes, the finding, the posted
review or comment URL and read its opening lines and state back — a delivery wrapper that prepends
an "automated, not a verdict / not a request for changes" banner or posts the report as a plain
comment is a bug to fix before calling the run done). Send an interim update as soon as the trigger has answered and the item is claimed —
the operator should be reading progress while the work is in flight, not a black-box summary after
settlement — then each milestone and the settlement summary as they occur. A before-and-after
summary alone reads as if the test were a black box; an operator who asked to watch a run wants the
commands and outputs as they unfold. When a status summary disagrees with the database row
mid-run, trust the row and the stream and report the discrepancy rather than repeating the summary.
Keep the watch in a small loop script launched as a background process that writes the full
summary to a workspace file before printing it, and read that file back to report: background
notifications truncate the middle of long output, and the file is where the complete record
survives.

**Repairing live rows while the service is still running races its loop.** Do the repair through
the service's own public lifecycle moves (`claim → start → complete`, `supersede`) with the shipped
defaults, never raw `UPDATE`s that invent states. Expect the running loop to move rows between your
reads — the boot import tick and the sweep keep firing even while the queue is paused — so a move
refused as illegal usually means the service already did it: re-read the row before treating the
repair as failed, and never re-apply a move to a row you read minutes ago. Finish the repair by
reading the affected rows and the status view back, and with the pair reconciled (one completed
row at the identity that was reviewed, the old-head row superseded by it) rather than two rows
describing the same review.

**A credential wrapper written for children covers the children only.** A service that mints
per-call credentials by putting a wrapper first on `PATH` for its spawned workers (`gh` ->
`exec env GH_TOKEN="$(mint)" gh "$@"`) still resolves the bare binary for its own calls —
import, posting, polling — unless the same wrapper directory is prepended to the supervisor's
own `PATH`/environment at startup. Put it on both, and prove the supervisor's own call carries
the minted credential, not only a child's. When the journal shows `gh auth login` advice, name
which credential path the service was meant to use: that string is `gh`'s generic missing-token
message, not an instruction to adopt personal credentials.

**A child that refuses an item at its own pre-check is an outcome, not a silent failure.** A
supervisor that spawns children which validate their input first (a preflight, a base-merge probe,
a lockfile check) will meet refusals: the child stops correctly, says why in its last message, and
writes nothing to the artefact the supervisor reads. Recorded as the generic "child settled without
writing <artefact>" failure, that refusal costs an attempt, returns to the head of the queue, is
retried on the next run against the same unchanged input, and cannot be told from a child that
died. Have the child write the refusal where the supervisor already reads outcomes (`conflict.json`
beside the report, say) and have the supervisor report it as a **finding of the item** — the work
produced a result the operator can read, recorded as reviewed with the finding posted like any
other outcome — not as a process failure: no failure stage, no attempt burned, no retry, because a
refusal is deterministic until the input changes and changed input arrives as a fresh item. A
generic "child settled without writing <artefact>" failure in the journal is then a bug in that
contract, not a flaky child. Before the first watched run, also check the first items'
preconditions against live state — the first signal or resume should run something that can
succeed, not burn a deterministic failure while the operator watches.

**An uncaught exception in a worker thread kills the thread, not the service.** The supervisor
stays `active`, its other workers carry on, and the item the dead worker held is left `running`
until its lease expires and the sweep returns it to the queue as "the claim ran out; no heartbeat
renewed it", with an attempt burnt — a misleading reason for a bug in the completion path, read as
a stuck item rather than a crashed worker. Convert storage and constraint errors raised while
recording an outcome (a `UNIQUE` violation on an adoption or completion path, an `IntegrityError`)
into a recorded failure for the item rather than letting them escape the worker, and wrap any
multi-step state adoption (read another row, supersede it, update this one) in one transaction that
refuses a collision as a handled error. When a journal line does say a worker died, treat the item
it held as unreconciled and repair the row as well as the code.

**A row moved onto an identity key another row already holds hits the UNIQUE constraint even if
you supersede the other row first — a superseded row keeps its key.** Such a collision cannot be
reconciled inside the completion path; stop it at admission instead. When a running review may
itself move the item's identity (a resolved base merge pushed mid-review), the importer admits no
new identity for that item while the entry is `running`: the head the review pushed gets no second
row, the moved head is admitted by the next pass after the review settles, and the completed entry
adopts the identity its canonical result line names (the verdict copy, the comment marker and the
entry all follow the reviewed head). Block admission only for `running` entries — a `claimed` entry
has not started and is still superseded on the spot, which gives up its claim before any work is
spent. If a live run shows the old entry left `running` with a duplicate queued at the pushed head,
the admission guard is missing; the review result itself is usually fine, so keep its comment,
find the row at the reviewed head, and reconcile the pair instead of re-running the review.

Proving boot start needs the `Linger` check from step 2, not a reboot: `Linger=yes` plus
`enabled` plus `WantedBy=default.target` is the whole mechanism.

### 10. Watch it from outside the unit — three outcomes, not two

A cron or reporting job that reads the unit is the other half of the crash bound: without a
watch, `failed` is a state nobody sees. Query `systemctl --user show <unit>` for
`LoadState,ActiveState,SubState,Result,NRestarts,StateChangeTimestamp`, and alarm on three
distinct outcomes:

- **`failed`** — alarm on the first check: reaching the start limit has already cost the burst,
  and `Restart=always` will not revive the unit. The fix command is
  `systemctl --user reset-failed <unit> && systemctl --user start <unit>`; `reset-failed` is not
  optional, and "start it" alone looks like a fix that does nothing.
- **`inactive`** — alarm on the **second consecutive** check, not the first, so a deliberate stop
  and start around a config change never pages while a unit left stopped is still named inside
  one work cycle. The fix command is `systemctl --user start <unit>`.
- **`active`, `activating`, `deactivating`** — silent. `activating` is backoff inside a crash
  loop; `deactivating` is a drain up to `TimeoutStopSec`.

A check that cannot run — no bus, `systemctl` non-zero, output that does not parse — is a
**broken check**: report it naming its error and never as the unit being down, and give it no
`Fix:` command (no `systemctl` command fixes a broken bus). Keep the memory in a small JSON
beside the service's database, with the reported episode keys, the pending first `inactive`
sighting, and a broken-check flag held separately: one message per episode, at most four lines
(state and since when, `Result`/`NRestarts`, the fix command); a reported episode closes with
one line on recovery so a flapping unit cannot read as one that never happened, while an
unreported episode (one `inactive` sighting that went away) recovers in silence; a check that
runs when nothing changed writes nothing.

**Do not keep a single "current episode" that each reading overwrites.** Two real faults came
from that shape: a broken check replaced the reported `failed` episode, so the next working
check re-alarmed the same failure (two messages for one episode); and a reported `failed`
episode followed by an `inactive` sighting lost its reported flag, so the later `active` recovery
was silent. Keep reported `ActiveState`+`Result` keys until the unit goes active, clear the
broken flag only when a check works, and key a broken episode on `broken` rather than on the
error text — a changing stderr message from the same outage is still one broken episode.

**Verify the two edge shapes before trusting the query.** `systemctl --user show <missing>`
exits 0 with `ActiveState=inactive`, `SubState=dead`, `Result=success` and
`LoadState=not-found` — check `LoadState=loaded` or the alarm names a start command that will
fail. A loaded unit that has never started has `ActiveState=inactive` with an empty
`StateChangeTimestamp`; that is still a real inactive unit, not a broken check — render the
"since" as boot/unknown rather than rejecting the reading.

**Read only the properties the decision uses, and make optional ones optional.** `SubState` is
useful context but no alarm decision branches on it: requiring it in the parser turns a valid
reading into a broken check.

**`Result` is verbatim metadata, not an enum to branch on.** On systemd 255 (Ubuntu 24.04) a
`Restart=always` unit exhausting `StartLimitBurst` lands `failed` with `Result=exit-code`
(the journal says `Start request repeated too quickly`), not `Result=start-limit-hit`; quote
whatever systemd reports and let `ActiveState=failed` trigger the alarm. The start limit still
requires `reset-failed` to clear.

A cron-run watchdog has no login session: export `XDG_RUNTIME_DIR` and
`DBUS_SESSION_BUS_ADDRESS` before any `systemctl --user` call, or systemctl exits 1 with
`Failed to connect to bus` and a watchdog that reads that as "down" pages every tick. Test the
watchdog with a fake `systemctl` executable first on `PATH` that records argv and those two
variables: strip the variables from the child environment, and run the `Fix:` command extracted
from the alarm through `bash -c` against the recording stub in a logged-in-shell environment.

## Pitfalls

- **Do not lean on `%h`/`%U` specifiers inside `Environment=`, or hardcode `/run/user/<uid>`.**
  A unit file's `Environment=` expands specifiers per the manual, but the same key set through
  `systemd-run -p Environment=` does not, so a test through a transient property proves nothing;
  use literal `/home/<user>/...` paths, matching the box's working units. `XDG_RUNTIME_DIR` is
  supplied by the user manager to lingering user services — verify by reading
  `/proc/<pid>/environ` of an existing unit rather than embedding a numeric UID.
- **A user unit that writes root-owned files wedges itself.** Run the service as the user,
  never as root, and check ownership of anything it writes the first time it fails to start.
- **`Restart=always` without `StartLimitIntervalSec=0`** gives up quietly after a few crashes
  and leaves nothing running; the unit looks merely "inactive".
- **Do not put the service in the gateway's cgroup** to inherit its environment. It then dies
  on every gateway restart, and the failure looks like the service crashing.
- **`XDG_RUNTIME_DIR` is not durable.** Anything that must be read after a reboot belongs in
  XDG state; a worktree or socket in the runtime dir is *supposed* to vanish.
- **A long job on a short cron schedule is the recurring version of the same mistake.** If a
  run can outlast its interval, the design is a service with an internal loop.
- **Name the unit after the work it does.** `hermes-*` implies the gateway owns it, which is
  exactly the coupling steps 1 and 4 exist to avoid.
