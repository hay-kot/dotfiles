# Review doc template

Write plainly and briefly. A reader goes through it once. Use short sentences, name things as the code does, and leave out praise and filler.

## Front matter

```yaml
title: <PR title, or a plain description of the branch>
repository: <owner/name>
pr: <number, or leave out before a PR exists>
branch: <branch>
base: <base branch>
head: <short commit>
date: <YYYY-MM-DD>
```

## Sections, in order

1. **Summary.** Two to four sentences: what the change does and why it exists. Link the issue or PR.
2. **Before and after.** Two stacked `mermaid` blocks under `### Before` and `### After`, or one sentence saying why there is no diagram. Add one or two sentences after them on what moved.
3. **Why.** The problem, in the reader's terms. Include the tradeoff or alternative that was rejected, when the diff or PR shows one.
4. **Files** (only when more than three files change). A `ktrlr-tree` with status and a short note per file.
5. **Request path** (optional). A `ktrlr-calls` block when one path through the code is the hard part. Mark the call that matters with `focus: true`.
6. **Look at first.** A numbered list, three to five items. Each is `path:line`, then what to check and why it can go wrong.
7. **Risk.** The level on the first line (`low`, `medium` or `high`), then at most three sentences of rationale. Then a table of signals: `Signal`, `Effect` (raises, lowers or none), `Why`. Add the applying memories as signals. End with one line: this is a qualitative judgment, not a measured rate.
8. **Not checked.** A bullet list of what you could not or did not check, such as an end-to-end run, production data or a service you could not reach. These are not risk reasons. Keep the section even when the list is short. Do not write "nothing left unchecked": say what you did check in the next section instead.
9. **How it was verified.** Only evidence: tests you ran with the result, CI checks with the date you read them, manual steps. If there is none, write "No verification was run for this doc."
10. **Glossary** (optional). A `glossary` block for terms used in a specific sense.
11. **Provenance.** One line: the model, the date, and the commit the doc describes.

## Example

The example below is a whole doc. Match its shape.

````markdown
---
title: Cache tenant lookups in the rule recommender
repository: acme/rules-api
pr: 412
branch: feat/tenant-cache
base: main
head: 3f9c2a1
date: 2026-12-10
---

# Cache tenant lookups in the rule recommender

## Summary

The recommender asked the tenant service for tenant settings once per rule. A tenant with 40,000 rules made 40,000 calls each cycle. This PR adds a per-cycle cache, so each tenant is fetched once. It closes [acme/rules-api#398](https://github.com/acme/rules-api/issues/398).

## Before and after

### Before

```mermaid
flowchart LR
  run[Recommender.Run] --> rules[computeRules]
  rules -->|one call per rule| tenants[(Tenant service)]
  rules --> store[(Segment store)]
```

### After

```mermaid
flowchart LR
  run[Recommender.Run] --> rules[computeRules]
  rules --> cache[TenantCache]:::changed
  cache -->|one call per tenant| tenants[(Tenant service)]
  rules --> store[(Segment store)]
  classDef changed stroke-width:3px
```

The calls to the tenant service now go through `TenantCache`. The rest of the path is unchanged.

## Why

The tenant service rate-limits at 500 requests a second. The old loop hit that limit on large tenants, and the cycle took over ten minutes. A shared process-wide cache was rejected: tenant settings change, and a stale entry would apply the wrong limits across cycles. A cache that lives for one cycle bounds the staleness.

## Files

```ktrlr-tree
root: internal/recommender
files:
  - path: tenant_cache.go
    status: added
    note: "per-cycle cache with a mutex"
  - path: rules.go
    status: modified
    note: "computeRules reads tenants through the cache"
  - path: tenant_cache_test.go
    status: added
    note: "hit, miss and concurrent reads"
  - path: run.go
    status: modified
    note: "creates the cache at the start of each cycle"
```

## Look at first

1. `internal/recommender/tenant_cache.go:31` -- the lock is held while the tenant service is called. Check that a slow call for one tenant does not block the others.
2. `internal/recommender/run.go:57` -- the cache must be created inside the cycle. If it moves out, stale settings carry over between cycles.
3. `internal/recommender/rules.go:112` -- a failed lookup is cached as an empty tenant here. Check that this does not turn a temporary error into a skipped tenant for the whole cycle.

## Risk

medium. The change is small, but it sits on the path that decides which rules a tenant gets. A cached error would silently skip a tenant. The cycle-scoped cache limits how long a mistake lasts.

| Signal | Effect | Why |
| --- | --- | --- |
| 96 lines across 4 files | lowers | A small change is easy to read in full. |
| `internal/recommender/**` | raises | The path decides which rules a tenant gets. |
| Memory: "Cache errors must not outlive the call" | raises | Applies to the failed-lookup case in `rules.go:112`. |

This is a qualitative judgment, not a measured rate.

## Not checked

- No run against the real tenant service, so the rate-limit claim comes from the PR description.
- The behavior under a tenant service outage.

## How it was verified

CI on `3f9c2a1`, read on 2026-12-10: 14 checks passed, 1 skipped (the end-to-end job). I did not run the tests locally.

## Glossary

```glossary
- term: cycle
  def: One recommender run over every tenant.
  aliases: [cycles]
- term: segment store
  def: The Postgres tables that hold rule segments, one row per recommendation.
```

## Provenance

Written by an agent on 2026-12-10 for commit `3f9c2a1`. It describes the diff against `main`.
````
