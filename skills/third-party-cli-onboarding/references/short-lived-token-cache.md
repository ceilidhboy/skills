# Short-lived tokens: mint, cache, refresh

Worked case: a GitHub App installation token, which expires after one hour and can be re-minted at any
time by signing a JWT with the App's private key. The pattern generalises to any credential with an
expiry stamp.

## The contract a token script must honour

1. Never return an expired token.
2. Never return an empty string when it fails — fail loudly, non-zero, with a reason.
3. Never mint on every call when a valid token is already cached.

A failure to honour (2) is the expensive one, because it is invisible: `T=$(tool token)` captures the
empty string, git or curl receives no credential, and the error surfaces three layers away as
"Repository not found" or "Invalid username or token" — neither of which points at the mint.

## Cache blob

```json
{"token": "ghs_…", "expires_at": "2026-11-09T14:22:31Z", "installation_id": 12345678}
```

Mode `0600`, written through a tempfile in the same directory then `os.replace` (chmod before the
replace). An interrupted write must not become the cache; a corrupt cache must be treated as a miss, not
as an exception.

## Refresh policy

- Reuse while `expires_at - now > MARGIN` (300 s is comfortable for an hour-long token; the point is
  that the token is used milliseconds after the check, so any margin far exceeds real usage latency).
- Re-mint inside the margin.
- Retry a failed mint a few times with backoff when the failure is plausibly transient — HTTP 5xx, 429,
  `URLError`, timeout.
- If the mint still fails, use a cached token that has **not yet expired** (a smaller floor, e.g. 60 s),
  warn on stderr, and only then fail. A token with four minutes left is still a working token, and a
  handoff that degrades to a warning beats one that dies on a transient 500.
- Once a mint has failed, do not cache the failure — the next call should try again.

## The UTC parsing trap

```python
# wrong: reads a "…Z" stamp as local time
expiry = time.mktime(time.strptime(stamp, "%Y-%m-%dT%H:%M:%SZ"))
# right
import calendar
expiry = calendar.timegm(time.strptime(stamp, "%Y-%m-%dT%H:%M:%SZ"))
```

In UTC this is harmless, which is exactly why it survives testing: under BST the wrong form makes every
token look valid for an extra hour, so an hour-expired token is handed out for another hour. Any
`mktime` on a value that carries `Z` or an explicit offset is a latent summer-time bug.

## One implementation, many credentials

Pass the credential directory as `--home`, glob the single `*.pem` inside it, and read the app id from a
file there. Put a one-line wrapper (`exec python3 … --home "$(dirname "$(readlink -f "$0")")" "$@"`) on
each existing path so git credential helpers and other callers keep working unchanged. Two near-identical
copies of a token script is how half a bug fix ships: they differ by nothing but a filename and drift
anyway.

## Verification matrix

Run every case against a **copy** of the credential directory, so the live cache is untouched:

| case | expected |
|---|---|
| local self-test (sign + `openssl dgst -verify`, no network) | `Verified OK` |
| identity probe (`whoami`) | the credential's owner, install count, permissions |
| first mint, empty cache | a token of the expected shape |
| second call | the identical token — proof the cache was used |
| expiry inside the margin | a different token |
| expiry in the past | a different token |
| cache containing junk | recovers by minting, no traceback |
| fallback (mint forced to fail) | cached token plus a stderr warning |
| downstream | one real authenticated read through the credential helper |

Never print the token: check length and prefix, and redact when echoing a helper's output.

## JWT details (RS256, GitHub App)

Header `{"alg":"RS256","typ":"JWT"}`; payload `{"iat": now-60, "exp": now+540, "iss": app_id}`
(the backdate absorbs clock skew, and 9 minutes stays under GitHub's 10-minute ceiling); sign
`header.payload` with `openssl dgst -sha256 -sign key.pem`, base64url the signature with padding
stripped. Then `POST /app/installations/{id}/access_tokens`.
