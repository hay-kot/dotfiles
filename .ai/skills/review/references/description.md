# Branch description template

The description is what a pull request's body would say, written for the person who reads the diff's Overview. It is not the review: findings go in comments and the summary. Write it from the diff, the commits and the intent from Step 1.

Keep it short. Prefer a diagram to a paragraph. Use Mermaid fences (```mermaid); they render on the Overview.

````markdown
<two to four sentences: what the branch changes and why, in the reader's terms>

## Before

```mermaid
flowchart LR
  <the behavior or structure the branch changes, as it was>
```

## After

```mermaid
flowchart LR
  <the same view after the branch; name the new or changed parts the same way as above>
```

## Risks and notes

- <what could break, what the reviewer should look at, what is left out on purpose>
````

Rules:

- Draw the same view twice, so the reader sees the difference at a glance. Use the same node names in both diagrams.
- Pick the diagram for the change: `flowchart` for control flow or data flow, `sequenceDiagram` for calls between components, `classDiagram` or `flowchart` for module structure, `stateDiagram-v2` for state machines.
- Keep each diagram under about 12 nodes. Split a larger change into two pairs, each under its own heading.
- A change with no behavior or structure to draw (docs, a rename, a dependency bump) gets one or two sentences and no diagrams.
- Quote no findings here, and give no verdict: those are the summary's.
- Keep the description under 16000 characters, the limit `ktrl review put` takes.
- The Overview shows the newest description a review put. On a re-review, write a new one only when the branch changed what the last one says.
