---
name: citation-auditing
description: Auditing someone else's cited answer, and reading vendor comparison pages. Migrated out of the bundled `grounded-citations` skill.
author: Higgs
version: '1.0.0'
updated: '2026-12-13'
---

# Citation auditing

Checking whether a *cited* answer — another model's, a vendor's, a research summary someone handed
you — actually says what it claims. Companion to the bundled `grounded-citations` skill, which covers
producing citations; this covers auditing them and judging sources.

## Auditing another model's cited answer: a failed search is not evidence of invention

When a tool returns prose with page or source labels attached, check a sample of claims by searching
the **cited** source for the claim's distinctive wording — and try the obvious variants (number words
vs digits, contractions, hyphenation, singular/plural) before calling a claim fabricated. A true claim
written as "nine months of updates" survives a grep for "9 months" unchanged and reads exactly like a
hallucination; the accusation cannot be walked back once made, so the variants are part of the check,
not a courtesy.

Then separate the two failure modes, which need different fixes:

- the cited page does not contain the claim — **wrong page attributed**;
- no page in the corpus says it — **fabrication**.

Grade on claim accuracy, citation *placement*, and whether the gaps section admits the real unknowns.
A synthesis layer that invents nothing but cites the wrong page is still unusable for decisions.

## Treating a vendor's comparison post as a neutral source

"Best X in 2026" and "alternatives to Y" pages are usually written by one of the vendors, or by a
company selling adjacent tooling; they rank the author's product first and benchmark against stale or
archived competitors. Read them for the list of names, then verify each candidate's licence, pricing
and self-hosting claim against its own repo and pricing page before it enters the comparison.

Benchmark tables in a contested category are mutually contradictory — every vendor publishes a
harness it wins — so rank on licence, integration surface and cost, and label which figures are
self-reported.

---

*Migrated 13 December 2026 out of the bundled `grounded-citations` skill so that skill could be
returned to stock and resume receiving upstream updates. The two sections above are the only parts of
that copy that were ours.*
