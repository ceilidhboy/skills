---
name: third-party-cli-onboarding
description: Use when installing a vendor CLI and logging it in headless.
version: 1.0.0
author: Higgs
license: MIT
metadata:
  hermes:
    tags: [cli, install, oauth, headless, vps, vendor-tools]
    related_skills: [decision-briefing, github, third-party-skills-into-hermes-profiles]
---

# Third-party CLI onboarding (headless box)

## When to Use

- The user asks to install a vendor CLI, especially with a `curl … | sh`
  one-liner or a vendor install URL.
- A freshly installed CLI needs a login/OAuth/sign-in step on a machine with no
  browser, or the user says "install X and log it in".
- A vendor login is stuck waiting on a browser, or a poll has to be resumed.

Not for: Hermes' own install/upgrade (use `hermes-agent`), or installing
third-party *skills* into profiles (`third-party-skills-into-hermes-profiles`).

Class of task: the user asks to install a vendor CLI (`curl … | sh`, a release
zip/tarball, a vendor installer) and/or sign it in. Assume the target is this
box: no browser, no sudo for `kepler`, SSH only. Every OAuth login therefore
needs a URL the user clicks from their own machine, or a token they supply.

## 0. Who runs it: agree before the first command

An install is a visible act, not a background convenience. This user's standing
preference, stated plainly: on a machine he uses, **he runs the install commands and
the agent verifies afterwards** — an install performed invisibly leaves him unable to
tell your setup from his own, and he is the one who will notice a deviation from how
he did it on his other boxes. Before the first command:

- Lay the plan out as numbered steps, one command each, and ask *you run these, or
  shall I?*
- **If he defers part of the job, that is not permission for the rest.** "You handle
  the update mechanics" authorises updates, not installs; scope the permission to
  exactly the step he named and ask again when the next step is a different kind of
  act.
- If you do run them, show each command in chat *before* it fires, so the approval
  prompt matches something he has already read. One step, one approval, one line
  saying what changes.
- **Never bundle a procedure into one shell command or a heredoc.** The approval
  banner then shows a wall of shell nobody can audit, he cannot tell which step the
  banner belongs to, and a denial lands on an entire workflow instead of one action.
  Write files with the file tool, not `cat > file`.
- **A denied approval is a stop signal, not a hint to rephrase.** Stop the workflow,
  report exactly what already changed on disk (package manager, binary paths, rc
  files touched), and offer the rollback commands rather than a different route to
  the same outcome.

## 1. Fetch, hash, audit — then run

Never pipe a remote installer straight into a shell. This holds even when the
vendor's own page advertises `curl … | sh` — that is precisely the case the
fetch/audit/run steps exist to replace, and "the vendor documents it" is not an
audit.

```sh
cd ~/.hermes/cache/scratch && mkdir -p <tool> && cd <tool>
curl -fsSL <install-url> -o install.sh
sha256sum install.sh && wc -c install.sh
```

Audit it before executing (or run `scripts/audit-installer.sh <url>`):

- `grep -nE 'eval|base64 -d|sudo|\bnc\b|--insecure' install.sh` → expect empty.
- `grep -oE 'https?://[a-zA-Z0-9._/-]+' install.sh | sort -u` → hosts must be the
  vendor's own; for release-based installers that means the vendor GitHub org
  plus `api.github.com`, nothing else.
- `grep -nE '/(etc|usr|opt|var)/' install.sh` → writes outside `$HOME` need a
  stated reason (sudo is unavailable here anyway).
- Check that it verifies checksums and **hard-fails** when the manifest is
  missing. An installer that silently continues unverified is the thing to
  reject.
- **Confirm the name belongs to the vendor before installing by name.** A
  same-named package on the public registry is frequently an unrelated project
  that got there first; a vendor whose own docs shout "never install from PyPI"
  is telling you the squatter exists. Install from the vendor's own source (git
  tag archive, release asset), and mention the trap in the report — the name is
  the first thing anyone else will try.

Run `sh ./install.sh`, not `curl … | sh`, so the bytes audited are the bytes
executed. Then report the audit in one line — this user reads whether an
install was reviewed before it ran. One line, not a narrative replayed.

## 2. Install, and treat PATH as a new-shell problem

- `<tool> --version` after install; the installer may claim success while the
  binary fails its own version check.
- Installers register PATH in rc files for **future** shells only. In-session,
  `export PATH=$HOME/.local/bin:$PATH` (the usual bin dir) and say so.
- Note which rc files were rewritten (`~/.bashrc`, `~/.bash_profile`) and which
  install dir/symlink was used — the user reverts by hand later.
- Installer "plugin/setup" steps (`setup --target auto --yes`, `install-plugins`)
  write into other agent hosts' configs. Let them run only if the user asked for
  a default install, and enumerate what they touched.
- **Install only what the current step consumes.** Downloaded infrastructure (a
  bundled browser, a runtime, a language toolchain) is often an *artifact* of
  `add <feature>` rather than a prerequisite you can install ahead of it: adding
  the feature would have installed it anyway, so pre-installing saves nothing,
  buys nothing, and leaves an unused runtime on disk. Determine which it is
  before recommending it — and check whether anything the user is actually
  running needs it at all.

## 3. Log in: read `--help` before attempting anything interactive

`<tool> login --help` first. Choose in this order:

1. **Credential injection** (`--user-api-key`, `--with-token`, env var) — only
   with a credential the user supplies. Never invent or reuse one.
2. **Device/URL flow** (`--no-wait`, `--no-browser`, `--device-code`, then
   `--poll` / `--key`) — the default when a human is reachable.
3. **Anonymous/agent signup** (`--agent`) — last resort, only when nobody can
   click. It creates a separate account the user does not own; never use it
   while a human is present.

With a human present (they are in the chat):

```sh
export PATH=$HOME/.local/bin:$PATH
<tool> login --no-wait          # mints the session URL; exits immediately
```

Put that URL as the **number-one ask at the top** of the reply, then start the
poll in the background so the turn does not block:

```sh
<tool> login --poll --yes > login.log 2>&1 < /dev/null &
```

- `--yes` / auto-confirm skips account and org pickers.
- `</dev/null` turns any remaining prompt into an immediate logged failure
  instead of a silent hang; read `login.log` to see it, then re-run with the
  explicit `--org` / `--account` flag.
- Never run the poll in the foreground — it long-polls for ~10 minutes.
- If the window lapses, mint a **fresh** URL rather than resending a dead one.
- Never type a password, OTP or API key yourself, and never accept one in chat.

## 4. Verify, do not trust the exit code

The poll exiting 0 means "credentials were written", not "you are who you think".
Run the tool's own status command (`whoami`, `auth status`, `config get`) and
read its config file for safety-relevant defaults (e.g. `destructive_actions`
false, `security: auto`). Report the verified identity, org/workspace, and those
defaults.

### Status commands are offline; reach is measured

`doctor` / `status` / `version` read local state and make no network call. Report
them as "configured", never as "working". Run the vendor's own live probe
(`check <channel>`, `test`, `smoke`) next, then one real call with a real target —
only that third tier answers the question the user asked.

- **Vendor probes pin fixtures that rot.** A canned sample gets deleted or
  blocked, and the tool then reports the whole *channel* broken. Re-run the same
  action against a target the tool itself just returned before believing it.
- **Localise a wall by varying the action, not the target.** Same target, one
  action passes and another is challenged → the wall is on that call path, not on
  the IP or the account. Say which; the fix differs.
- **Prove a documented config hook reaches the component it claims to fix** by
  setting it to a deliberately broken value and confirming the error now names
  the thing you set. A hook that silently no-ops is worse than none, and only
  once it works does a price for using it mean anything.

Probe recipes, error-code vocabulary, the costing rules and the four-state
inventory table: `references/reach-and-cost-verification.md`.

A clean login also says nothing about **reach** — what the credential can touch.
After any app link, enumerate the resources the grant actually sees and
aggregate them (count, owner histogram) rather than reading page one. Consent
screens offer per-resource checkboxes (organisations, sites, drives), but a
classic OAuth grant still reaches every resource whose owner has not restricted
third-party apps, so "personal only" must be measured. If the reach is wrong,
the narrower lever is a custom auth config holding a scoped token, not another
tick box.

## 5. Report shape

Signed-in/installed conclusion first, then the outstanding ask (if any), then a
small table of version / binary path / entry point / integrity / rc files
touched, then next steps with a recommendation. See `decision-briefing` for the
briefing format.

- **A recommendation resolves to one action.** A reply containing both "install
  X" and "don't add X yet" has not decided, and the user will ask which. Pick
  one, name the trigger that would change it, and drop the other.
- **Price a gap from the vendor's own page at the moment of quoting**, never from
  recall, and size it against the actual workload first. When the fix is sold per
  GB and the workload is kilobytes, the entry minimum *is* the price; a free tier
  that falsifies the hypothesis beats a purchase.
- **Report the inventory in four states** — verified working, known-broken
  action, configured but unproven, not added — plus the footprint (daemons,
  files written, credentials that exist). "Is it active?" usually means "will it
  spend money or touch a platform on its own".

## 6. The question that follows: whose identity, kept where

Once the tool works, the user asks whether this login should be their personal
or their work identity, and how to keep the two apart. Answer from probes and
the vendor's own vocabulary — never from an invented noun.

Probe the credential store before describing it:

```sh
mkdir -p <scratch>/fakehome
HOME=<scratch>/fakehome <tool> whoami     # "not logged in" proves $HOME/.<vendor> is the store
<VENDOR>_DIR=/tmp/x <tool> whoami         # still answers → that variable is NOT the store
<VENDOR>_API_KEY=bogus <tool> whoami      # still answers → a stored session outranks the env
```

- **A directory is not an identity.** A second `<vendor>` config dir holding the
  same login is the same identity and buys no isolation; the walls are a
  different account/API key, or a project-scoped key. Say which of the two you
  are proposing.
- **Use the vendor's nouns.** Pull their docs and use their words
  (organization, project, auth config, connected account, user ID) instead of
  coining shorthand — an undefined term costs a whole turn of confusion, and
  this user reads the manual first.
- **A routing preference is not a constraint.** "Keep work out of <tool>" is a
  default to *propose*. If the user says the vendor may become their general
  auth broker, the question has shifted to custody and blast radius — that is
  their architectural call, not a property of the tool.
- **Check that the vendor offers per-profile separation at all** before
  recommending a second agent profile: a store keyed to `$HOME` is shared by
  every profile, so only a wrapper / env override splits it.
- **Read the binary when the docs and the CLI disagree about which level a
  command honours.** `grep -aoE '/api/v[0-9.]+/[a-z/_{}-]+' <vendor-binary> |
  sort -u` plus the headers the call carries (`x-org-id`, `x-account-id`, …)
  shows the selector that actually bounds the request. That, not the docs' noun,
  decides whether a project, an org or an account is the real separator.

Enforcement ladder, probe results, and a worked example:
`references/account-segregation.md`.

## 7. When the credential expires: mint, cache, refresh

A login that expires within the hour is not an onboarding step, it is a runtime dependency. Any script that hands a token to another program must guarantee three things: it never returns an expired token, it never returns an empty string, and it does not mint on every call.

- **Cache the token with its expiry**, not the token alone (`{token, expires_at}`, mode 0600, written atomically). Reuse it while more than a margin remains; re-mint inside the margin, so a token cannot expire between the check and the use.
- **Only stdout may carry the token.** Warnings and errors go to stderr with a non-zero exit. A shell capture — `T=$(tool token)` — silently absorbs anything else on stdout, and the failure then surfaces three layers away as an authentication error naming the wrong cause.
- **Parse UTC stamps as UTC.** `time.mktime()` reads a `…Z` timestamp as local time; under summer time every token then looks valid for an extra hour and an expired one gets handed out.
- **Retry the mint, then fall back.** Transient 5xx/429/network failures get a few attempts with backoff; if the mint still fails, use the cached token while it has not actually expired, warn on stderr, and fail only when neither is available.
- **One implementation, many credentials.** Take the credential directory as an argument and glob the key; leave one-line wrappers on the existing paths so helpers and callers keep working. Fixes then land once instead of once per copy.

Recipe, cache format, the UTC trap and the verification matrix: `references/short-lived-token-cache.md`.

## Pitfalls

- **Do not connect a vendor toolkit to scopes the user already has.** A vendor
  CLI login is often a *personal* account, and the login identity does not decide
  which account a connected toolkit authenticates as — one address can own the
  workspace while a different one authenticates the grant. Either way, wiring a
  toolkit to scopes the user already holds duplicates or shadows the existing
  OAuth. Ask before connecting any external toolkit, and name the account
  difference.
- Repeating the login URL in a later message wastes the window — resend only a
  fresh one, with the expiry stated.
- `<tool> login` may install its own agent skill (`--no-skill-install` skips it).
  Know which you asked for. A vendor skill symlinked into `~/.hermes/skills/<tool>`
  is vendor-managed: its next `update` rewrites the real copy, so lessons typed
  into it are lost. Keep your own rules in your own skill and leave theirs alone.
- A vendor `--no-wait` key is a bearer credential in a URL. Treat it like a
  secret in logs; do not paste it into files that get committed.

## Files

- `scripts/audit-installer.sh` — downloads an installer, hashes it, and prints
  the risky-construct / host / non-HOME-write checklist above.
- `references/account-segregation.md` — personal-vs-work accounts for a vendor
  CLI: the enforcement ladder, how to probe where the credential lives, managed
  vs custom OAuth clients, and a worked Composio example.
- `references/short-lived-token-cache.md` — minting and refreshing short-lived
  tokens (GitHub App installation tokens as the worked case): cache blob, margin
  and fallback policy, the UTC-parsing trap, one-implementation-many-apps layout,
  and the verification matrix.
- `references/reach-and-cost-verification.md` — proving what a vendor CLI
  actually does: the three tiers of verification, rotting probe fixtures,
  localising a wall to a call path, proving a config hook with a broken value,
  costing a gap against real volume, and the four-state inventory table.
