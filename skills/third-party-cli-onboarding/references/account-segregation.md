# Personal vs work accounts on a vendor CLI

"Should I make a new profile / a new login / a new account?" is really **what
enforces the boundary**. Answer that, then name the mechanism.

## The enforcement ladder (weakest → strongest)

| lever | what it separates | fails open? | cost |
|---|---|---|---|
| per-call selector (`--account`, `--alias`) | which account one call uses | yes — omitting it silently picks a default | zero |
| workspace / org in the vendor's control plane | ownership, members, billing, audit | yes — one user key usually switches orgs freely | usually UI-only setup |
| different identity (other account, other API key, project-scoped key) | the credential set itself | no | a second relationship with the vendor |
| different OS user | everything | no | needs root to create |

Recommend the cheapest lever that actually bounds the risk. Sending mail,
spending money, or deleting anything raises the bar by one level; read-only
listing does not.

## Probe before you describe

```sh
mkdir -p <scratch>/fakehome
HOME=<scratch>/fakehome <tool> whoami   # "not logged in" → the store is $HOME/.<vendor>
<VENDOR>_DIR=/tmp/x <tool> whoami       # still answers → the *_DIR variable is not the store
<VENDOR>_API_KEY=bogus <tool> whoami    # still answers → stored session outranks the env
```

Then read the store's real contents and report only non-secret shape (key names,
org/workspace id, `destructive_actions: false`-style defaults).

**A second directory holding the same login is not isolation.** It is the same
identity with the same server-side resources, and it will look like a boundary
without being one. Only a different account, a different key, or a
project-scoped key is a wall. Never let a *directory* decision be presented as a
*security* decision.

## Worked example — Composio's ladder

Their nouns, in order: **account** (the human login, owns orgs and billing) →
**organization** ("every Composio account belongs to an organization"; a new one
starts as `<user>_workspace`; creation and rename are dashboard-only, the CLI
can only `orgs list` / `orgs switch`) → **project** ("projects are Composio's
multi-tenancy primitive": API keys, connected accounts, auth configs and
webhooks are scoped to it and invisible across projects; creatable via the API
with an `x-org-api-key`, the CLI's `dev projects` only lists and switches) →
**auth config** (the blueprint: method, scopes, credentials — managed by the
vendor *or* your own OAuth app) → **connected account** (one user's grant).
"Tenant" is not one of their nouns: their tenant primitive is `user_id`, which
only matters once other people's accounts are in the system.

Behaviour that decides the advice:

- **Default account selection fails open.** With several accounts for one
toolkit, a plain `execute` uses the most recently connected one unless you pass
  the selector. Explicit selection is opt-in. State this failure mode rather
  than the happy path.
- **Two product surfaces do not share resources.** Developer projects and the
  personal-agent surface each hold their own connections; a project created for
  isolation does nothing for connections made through the agent-facing CLI.
  Verify with a list command before promising either.
- **Org switching is a context toggle stored in the local config**, not a wall:
  one user key spans every org the person owns. Good for ownership, billing and
  audit; not for keeping an unattended agent away from an account.
- **Hermes hosted connectors are the stricter model, for contrast:** once an app
  has two named accounts every tool of that app demands a `connector_alias` and
  the call fails without it. Use the comparison to explain why per-call
  selectors are not isolation.

## Auth config = whose OAuth client holds the grant

This is the decision behind "can I use this vendor as my single auth broker?"

- **Managed auth** (the vendor's own OAuth app): zero setup, works for any
  account, but a third party now holds a grant on the user's mail/files. For a
  company tenant, that can collide with the workspace's third-party app access
  controls — check that gate before promising it.
- **Custom auth config** (the user's own OAuth client): consent screen, scopes,
  revocation and provider audit stay theirs; the vendor only stores and
  refreshes. An `INTERNAL`-consent client can only ever authenticate that
  organisation's accounts, which is usually exactly what a work identity wants.

Prefer custom auth configs when the account is company-owned and the grant is
sensitive; prefer managed when the goal is a fast personal integration.

## Advice shape for this user

- One marked recommendation, the failure mode it accepts, and the cheaper
alternative — not a menu of equals.
- When a claim gets probed and turns out to have been a preference stated as a
  fact, correct the rule in one sentence and move on. Do not defend the earlier
  framing.
- Do not migrate a working pipeline to a new broker on the strength of
  architectural tidiness; add the broker for new integrations first.
