---
name: youtube-transcript-recovery
description: Getting a YouTube transcript from a cloud VPS where YouTube blocks the IP, and checking a tutorial for drift before summarising it. Migrated out of the bundled `youtube-content` skill.
author: Higgs
version: '1.0.0'
updated: '2026-12-13'
---

# YouTube transcripts and tutorial drift

Two things the bundled `youtube-content` skill does not cover, both learned on this box.

## When YouTube blocks the IP, that is not a missing transcript

`RequestBlocked` / `IpBlocked` / "YouTube is blocking requests from your IP": the host is a cloud VPS
and YouTube blocks datacenter IPs. This is **not** a disabled transcript. Do not report it as one, and
do not retry in a loop.

Fall back to a server-side transcript mirror with `web_extract`:
`https://youtubetotranscript.com/transcript?v=<VIDEO_ID>` returns the full transcript inline — drop the
timestamp markup, since segments arrive one per line.

What does *not* work from the same IP:

- the video page itself via `web_extract` — gives chapters, description and duration, but no
  transcript body;
- the browser route (clicking "Show transcript", or POSTing to `/youtubei/v1/get_transcript`) — fails
  with `FAILED_PRECONDITION`.

## Tutorials and how-to videos: verify before summarising

A how-to transcript is a set of claims about software **at the time of recording**, not a procedure.
When the video teaches a setup or install, treat the summary as research rather than as the answer:

- **Check the project's current docs and latest release before presenting any command**, and state the
  version you verified against. A tutorial six months old on fast-moving software can be two breaking
  changes behind.
- **Map old to new explicitly** in a small table rather than silently modernising. The user may be
  following along, and a verb that no longer exists is the single most useful thing you can tell them;
  silently correcting it removes the signal that the source is stale.
- **Look for what the video omits that the current docs treat as a decision point.** A feature that is
  now off by default, or optional-but-important (a relay server, a proxy requirement, an ACL step), is
  a gap in the tutorial, not evidence the thing does not exist. Name the gap: it is usually where the
  user's actual question lives.
- **Lead with the drift when the user's plan rests on the video being current.** "This approach is no
  longer the recommended install path" changes the plan; burying it in a walkthrough does not.

---

*Migrated 13 December 2026 out of the bundled `youtube-content` skill so that skill could be returned
to stock and resume receiving upstream updates.*
