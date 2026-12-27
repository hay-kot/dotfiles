# Drive markdown components

Drive markdown documents (`.md`) render four fenced components and `[[wikilinks]]` in ktrlr's Drive reader. The source of truth is the ktrlr repo: `src/markdown/fences.rs` and `src/markdown/chart/`. Agent feed `md` cards render the same fences. The reader also renders the older `hive-tree`, `hive-calls`, and `hive-forge` names the same way, so old docs still read; write the `ktrlr-` names in new docs.

## Where they render

| Surface | Fences | Wikilinks |
| --- | --- | --- |
| ktrlr Drive reader | Component | Link |
| ktrlr conversation view (your replies) | Component | Plain text |
| ktrlr task descriptions and comments, reviews, inbox items | Component | Plain text |
| GitHub and Gitea PR, issue, and comment bodies | YAML code block | Plain text |
| Terminal, Obsidian, Plannotator | YAML code block | Plain text |
| HTML Drive documents (`.html`) | Not parsed | Not parsed |

Write a fence so its YAML still reads as a plain code block, because most readers outside ktrlr see it that way.

## Rules for every fence

- The body is YAML 1.2, core schema. The reader ignores unknown keys.
- A body that does not parse or misses a required key shows an error above the raw source. The doc still reads, but the component is gone, so get the shape right.
- Quote a string that holds `: `, a leading `#`, `[`, `{`, `*`, `&`, or `!`. Issue titles and notes often hold a colon.
- Quote a version string: `1.10` parses as the number `1.1`.
- Only a top-level fence renders as a component. A fence inside a list item or a blockquote stays a code block.
- An unknown `ktrlr-*` lang shows as a plain code block. Do not invent fence names.

## ktrlr-tree: changed files

A collapsible file tree built from a flat list of paths. Use it for the files a change touches, the layout of a new package, or the files a review covered.

- `root` (optional): a path prefix shown as the top folder. The `path` values are relative to it.
- `files` (required): a list. Each item:
  - `path` (required): a file path, relative to `root`. Do not put `:line` in it, because the tree splits on `/` and shows the whole last segment as the file name. Put line refs in `note`.
  - `status` (optional): `added`, `modified`, `deleted`, or `renamed`. Leave it out for a file the doc only mentions.
  - `from` (optional): the old path of a rename.
  - `note` (optional): one line beside the file.

A path that matches a Drive document becomes a link.

````markdown
```ktrlr-tree
root: internal/auth
files:
  - path: service.go
    status: modified
    note: "NewService takes a clock; Login checks expiry"
  - path: service_test.go
    status: modified
    note: table tests for expired and revoked tokens
  - path: store/sql.go
    status: added
    note: Store backed by the sessions table
  - path: legacy/cookie.go
    status: deleted
  - path: tokens.go
    status: renamed
    from: token.go
```
````

## ktrlr-calls: call tree

One call tree with a root call. The reader clicks a row, or moves with the arrow keys, and reads its `explain` text in a strip under the tree. Use it for a request path, the flow of data from A to B, or the path that leads to a bug.

Each call is a map:

- `name` (required): the function, method, or component name, as in the code (`Service.Login`).
- `at` (optional): `path:line`, a path, or a package name (`markdown-it`).
- `kind` (optional): `function`, `method`, `component`, `computed`, or `external`. Without it, the reader picks from `at`: a `.vue` file with a capitalized name is a component, an `at` with no `/` or `.` is an external package, anything else is a function.
- `note` (optional): one line shown in the row.
- `explain` (optional): a few sentences shown when the row is selected. Defaults to `note`.
- `focus` (optional): `true` starts this row selected. Set it on at most one row, the call the doc is about.
- `more` (optional): a whole number of calls left out, shown as "... N more".
- `calls` (optional): the child calls, in call order.

The root is a single call, not a list. Show the calls that matter and count the rest in `more`.

````markdown
```ktrlr-calls
name: Handler.Login
at: internal/http/auth.go:41
kind: method
calls:
  - name: Service.Login
    at: internal/auth/service.go:88
    kind: method
    note: checks credentials, then issues a token
    calls:
      - name: Store.Get
        at: internal/auth/store/sql.go:23
        kind: method
      - name: issueToken
        at: internal/auth/tokens.go:15
        focus: true
        note: expiry comes from time.Now
        explain: "The expiry uses time.Now directly, so tests cannot fix the clock. The plan injects a clock here."
    more: 2
  - name: bcrypt.CompareHashAndPassword
    at: golang.org/x/crypto/bcrypt
    kind: external
```
````

## ktrlr-forge: PR and issue cards

Static cards for pull requests and issues from GitHub, Gitea, Forgejo, or GitLab. The reader fetches nothing when the doc opens, so the cards show what you wrote. Fetch the data (`gh`, `tea`, `ghissues`) at the time you write the doc, and set `snapshot` so the reader knows its age.

- `snapshot` (optional, but always set it): when you took the data, such as `2026-11-23T14:05`.
- `host` (optional): the default host for items without `url`. Default `github.com`.
- `items` (required): a list. Each item:
  - `kind` (required): `pr` or `issue`.
  - `ref` (required): `owner/repo#123`.
  - `title` (required): quote it, because titles often hold `:` or `#`.
  - `state` (required): `open`, `draft`, `merged`, or `closed`.
  - `url` (optional): required in practice for any host other than github.com. Without it the reader builds a GitHub-style URL, which is wrong for Gitea, Forgejo, and GitLab.
  - `author`, `checks` (such as `6/6`), `diff` (such as `+120 -30`), `comments` (a number), `labels` (a list of strings), `updated` (optional).

Do not guess a field. Leave out what you did not fetch.

````markdown
```ktrlr-forge
snapshot: 2026-11-23T14:05
items:
  - kind: issue
    ref: acme/api#412
    title: "Login: tokens never expire in tests"
    state: open
    labels: [bug, auth]
  - kind: pr
    ref: infra/deploy#212
    url: https://gitea.example.com/infra/deploy/pulls/212
    title: Pin the runner image
    state: merged
    checks: 6/6
```
````

## ktrlr-chart: charts

A chart drawn from data you write into the block. ktrlr never runs a query: the fence is everything the chart shows, so fetch the data (gcx, a benchmark, a log count) when you write the doc. The Drive reader, feed cards and Ktrlr Cloud draw the same chart.

Pick `kind` by what the reader must see:

| The reader must see | `kind` | Axis keys |
| --- | --- | --- |
| Values over time: a latency spike, an error rate around a deploy | `timeseries` (default) | `start` and `step`, or `times` |
| Amounts per category: errors per service, cost per team | `bar` | `categories`; `orientation`, `layout` |
| A trend over ordered steps that are not times: releases, builds | `line` | `categories` |
| How one measure spreads: a latency distribution | `histogram` | `edges` |
| A few headline numbers right now | `stat` | none |

A single number with no comparison is a sentence, not a chart. More than about 7 categories that all matter, or several columns per row, read better as a table.

Keys for every kind:

- `title` (required): the chart's name.
- `unit` (optional): text such as `req/s`, or a Grafana unit id: `reqps`, `ms`, `s`, `bytes`, `percent`. Axes in `bytes`, `s` and `ms` step in whole KiB, minutes and so on.
- `as_of` (optional, but set it): when you took the data, such as `2026-12-08T21:40Z`. A UTC stamp shows on the reader's clock.
- `series` (required): a list. Each item has `name` and `values`, numbers with `null` for a gap or a missing bar. Every series has the same number of values, except in `stat`.
- `thresholds` (optional; timeseries, line and bar): up to 4 items of `value` and an optional `label`, such as an SLO or a budget. Each draws a line across the plot.
- `links` (optional): a list of `label` and `url` (`http` or `https` only). Each draws a button in the header that opens the source.

Keys per kind:

- `timeseries`: `start` and `step` (unix seconds of the first value, seconds between values), or `times` (one unix second per value, ascending), not both. `fill: area` fills under each line.
- `bar`: `categories`, one label per value. Quote a label YAML would read as a number, such as `"1.10"`. `orientation: horizontal` puts the categories down the side: use it for long labels or more than about 8 categories, and sort them largest first. `layout: stacked` stacks the series into one bar per category, for parts of a whole; stacked values must be 0 or more. The defaults are `vertical` and `grouped`.
- `line`: `categories`, as for `bar`. `fill: area` fills under each line and starts the axis at zero.
- `histogram`: `edges`, the bin edges in ascending order, one more than the values. One series of counts; `unit` is the edges' unit.
- `stat`: one tile per series with its name, its last value, and a sparkline of its values when it has two or more. A series may set its own `unit`, because tiles rarely share one.

Limits: 1,500 values a series (widen the step), 100 categories or bins, 256 KiB a body. The first 8 series draw; the rest show as "N more series". A series keeps its colour by its position in `series`.

From `gcx metrics query EXPR --since 6h --step 1m -o json`: each `data.result[]` is a series. Name it from its `metric` labels. The first `values` pair's timestamp is `start`, the query's step is `step`, and each pair's second item, as a number, is a value. Put `null` where a step has no sample.

````markdown
```ktrlr-chart
title: p95 latency by service
unit: ms
as_of: 2026-12-08T21:40Z
start: 1796744400
step: 60
series:
  - name: checkout
    values: [182.4, 185.0, null, 431.2, 190.8]
  - name: search
    values: [95.3, 96.1, 94.8, 99.0, 95.5]
thresholds:
  - value: 300
    label: SLO
links:
  - label: Grafana
    url: https://example.grafana.net/d/abc123?from=now-6h
```
````

````markdown
```ktrlr-chart
title: Errors by service, last hour
kind: bar
unit: errors
categories: [checkout, search, payments]
series:
  - name: us-east
    values: [42, 18, 7]
  - name: eu-west
    values: [30, 22, 12]
```
````

````markdown
```ktrlr-chart
title: p95 latency by endpoint
kind: bar
orientation: horizontal
unit: ms
categories: [/api/checkout/confirm, /api/search, /api/cart]
series:
  - name: p95
    values: [612, 480, 302]
thresholds:
  - value: 500
    label: SLO 500 ms
```
````

````markdown
```ktrlr-chart
title: Checkout request latency
kind: histogram
unit: ms
edges: [0, 25, 50, 100, 250, 1000]
series:
  - name: requests
    values: [120, 1180, 860, 210, 12]
```
````

````markdown
```ktrlr-chart
title: Checkout right now
kind: stat
as_of: 2026-12-08T21:40Z
series:
  - name: Error rate
    unit: percent
    values: [0.4, 0.6, 0.9, 0.5]
  - name: p95 latency
    unit: ms
    values: [212, 240, 251]
```
````

## Wikilinks

Link to another document in the same Drive space:

| Write | Links to |
| --- | --- |
| `[[research/2026-11-20-auth-flow]]` | The doc at that path. `.md` is optional. |
| `[[research/2026-11-20-auth-flow\|the research]]` | The same doc, shown as "the research". |
| `[[2026-11-20-auth-flow]]` | The one doc with that file name in the space. |

- The path is relative to the space root, not to `.hive/` in the checkout: write `[[plans/x]]`, not `[[.hive/plans/x]]`.
- Inside a table cell, escape the alias pipe as `\|`.
- A link that matches nothing shows as plain text, so check the target with `find .hive/ -type f`.
- Front matter is YAML, not markdown. Keep plain paths there (`research: .hive/research/x.md`) and put the wikilink in the body.

## Graphs

There is no fence for dependency or component graphs. Use a `mermaid` fence with `flowchart LR`. Mermaid renders in Drive and on GitHub.

## Pick one

| Content | Use |
| --- | --- |
| Files a change adds, changes, or deletes | `ktrlr-tree` |
| A package layout for new code | `ktrlr-tree` with `status: added` |
| How a call or request moves through the code | `ktrlr-calls` |
| Components and how they depend on each other | `mermaid` `flowchart LR` |
| Related PRs and issues | `ktrlr-forge` |
| Numbers over time (metrics, benchmarks, counts) | `ktrlr-chart` (`timeseries`) |
| Amounts per category, or parts of a whole | `ktrlr-chart` (`bar`) |
| A trend across releases or builds | `ktrlr-chart` (`line`) |
| How values spread (latency, sizes) | `ktrlr-chart` (`histogram`) |
| A few headline numbers | `ktrlr-chart` (`stat`) |
| Words used in a specific sense | `glossary` (see `ktrlr-render`) |
| Another Drive doc | `[[wikilink]]` |
| A comparison, or several columns per row | a markdown table |
