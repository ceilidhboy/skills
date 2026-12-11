# Verifying what a vendor CLI actually does, and pricing the gap

Use after install, when the user asks "which parts work?" or "what still needs
setting up?". Worked case throughout: a multi-channel reader CLI whose
`doctor` lists fourteen platforms.

## The three questions a vendor's status command conflates

Keep them apart in your own head and in the report:

1. **Installed / configured** — `doctor`, `status`, `version`. Reads local state
   files, usually makes no network call. This is the easiest and least useful.
2. **Calls succeed upstream** — the vendor's own live probe (`check <channel>`,
   `test`, `smoke`), which hits the real backend with a canned fixture.
3. **The action the user asked for works** — one real call against a real
   target obtained from the tool itself.

A `ready` from (1) means "files present". Only (3) answers the question. When you
report tier-1 output as "working", the next thing the user runs fails.

## Vendor probes pin fixtures that rot

A smoke test hardcodes its sample: a demo video, a reference repo, a sandbox
tenant. Those get deleted, geo-blocked or WAF'd, and the tool then reports the
*channel* broken. Two signatures:

- The probe fails with NOT_FOUND / 404 / "nothing here" on a fixed identifier.
- The probe fails while a sibling action on the same backend passes.

Before believing a failure, run the same action against a target the tool itself
just returned — take the first item from its own `search` or `list` action. One
real success outranks a canned failure, and one real failure outranks a canned
success.

## Localise a wall by varying the action, not the target

Same target, two actions, one passes and one is challenged → the wall is on that
call path (a player endpoint, a subtitle API, a signed-image route), not on the
IP, the account, or the channel. Say which, because the fix differs: a call-path
wall may clear with a different egress, an account wall needs a login, and a
broken upstream needs nothing from the user at all.

Read the vendor's own error code rather than the raw message. Good tools map the
upstream mess into a small vocabulary — `PLATFORM_BLOCKED` (challenge, may clear
with different egress), `NEED_LOGIN`, `NOT_FOUND`, `UPSTREAM_BROKEN`, `RATE_LIMITED`.
Quoting the code plus the one line of upstream text is enough; do not paste the
traceback.

Two failures on two different targets prove nothing. Keep going until something
succeeds on each backend, or state plainly that the channel is unproven.

## Prove a config hook reaches the component before pricing its use

A CLI often documents a setting (`configure proxy`, `--api-key`, an env var) that
is consumed by a *different* process than the one reading the config — a bundled
binary, a spawned extractor, a helper invoked through a subprocess wrapper. A
hook that silently no-ops is worse than no hook: the user pays for it and nothing
changes.

Test it with a deliberately broken value and confirm the failure moves:

```sh
# the error must now name the thing you set, not the original problem
HTTPS_PROXY=http://127.0.0.1:9 <tool> <the-failing-action>
# → "Unable to connect to proxy … 127.0.0.1:9"  proves the child inherits it
```

Do the equivalent for any hook: a bogus token, a bad port, a wrong region. If the
error is unchanged, the hook does not reach the component, and the honest answer
is that there is no supported fix — not a purchase. One clause is worth adding
when it does work: the subprocess wrapper must be copying `os.environ`, and most
`subprocess.run(..., env=...)` helpers do.

## Costing the gap

Only after the hook is proven does a price mean anything.

- **Read the price off the vendor's own pricing page at the moment of quoting.**
  Comparison articles are stale, disagree with each other, and mix list rates
  with promo rates. Open the provider page and quote the figures it shows.
- **Separate the unit rate from the entry minimum.** Per-GB pricing is quoted at
  volume; the smallest purchasable pack is what the user actually pays. When the
  workload is kilobytes per operation (a caption file, one HTML page, a JSON
  response), the entry minimum *is* the price and the unit rate is decoration —
  do the division and say how many operations the smallest pack buys.
- **Distinguish pay-as-you-go from subscription.** Non-expiring one-off credits
  beat a monthly line for sporadic use; a monthly trial that does not roll over
  is the worst of both.
- **Recommend the free trial as a falsification step, not as a purchase.** When
  the fix is still a hypothesis, the correct spend is zero: a small free tier
  (a few days, a hundred MB) either proves the hypothesis or kills it, and only
  then does a £5 pack become a decision.
- **Name the alternative that costs nothing.** A wall tied to one egress IP
  usually disappears from a machine on a domestic connection; a wall tied to a
  credential disappears with a login. Say which of these exists before quoting
  money, and label untested alternatives as untested.
- **State the terms-of-service position in one clause**, not a lecture: routing
  round a platform's bot check breaches its terms, and that is the user's
  commercial call, not yours to make quietly.

## Reporting the inventory

Four states, not two:

| State | Means |
|---|---|
| verified working | a real call succeeded this session, on a real target |
| known-broken action | the channel works; this one action does not, for a stated reason |
| configured but unproven | installed, no live call attempted |
| not added | the vendor offers it; no tools, no login, no cost |

Collapsing these makes a live channel look dead and a dead one look live. Add the
footprint — whether anything runs as a daemon, what was written to disk, whether
any credential exists yet — because "is it active" usually means "will it spend
money or touch a platform on its own".
