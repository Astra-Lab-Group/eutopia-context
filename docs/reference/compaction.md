# Compaction

English | [中文](compaction.zh.md)

`eutopia-compaction` is a component. Its shape — the four exports, the service read by key,
state owned by the instance — is the component contract in the core repository, under
Assembly, §What a component is.

## The service

**The component publishes the key `eutopia-compaction`.**

| Operation | Answers |
|:--|:--|
| `compact!` | Replaces a surface range with a summary |
| `replay` | Applies the record again, so the same surface follows from it |

**Compaction holds no instance state: the record is the caller's, and the rule is the same for every load.**

## Scope

This document fixes `eutopia-compaction`: the operation a backend performs, the record and result
it must produce, and the capability declarations a deployment chooses by. It does not define the
surface — that is [Session](https://github.com/Astra-Lab-Group/eutopia/blob/master/docs/session.md)
— and it does not define any backend's output; each backend states its own in
[Backends](backends.md).

## What compaction does

**Compaction replaces a range of the surface with one summary, and records both.**

```mermaid
sequenceDiagram
    participant C as caller
    participant K as compaction
    participant B as backend
    participant S as session
    C->>K: compact this range, because <trigger>
    K->>B: summarize these messages
    B-->>K: a summary
    K->>S: append summary entry
    K->>S: append compact entry (covered range)
    S-->>K: the surface now shows the summary in place of the range
```

**The summary is an entry of its own, and the compact entry is the bookkeeping that says
which positions it replaced.** Session defines both: `session.md` lists the summary as an
input to the projection, so a summary that lived only inside the compact entry would be
a message nothing could show. The compact entry carries the range, and the projection
reads that to know what not to show.

**The record keeps every message; the surface stops showing the range.** A caller that inspects
the record afterwards finds the originals.

## The call

```scheme
(compaction-compact
  (session s)
  (range '(start . end))     ; surface positions
  (trigger 'pressure)        ; pressure | overflow | manual | explicit
  (target 20000))            ; the summary's budget, in tokens
;; =>
(compaction-result
  (summary ...)              ; what the backend produced
  (shadowed '(1 4 7 ...))    ; the surface positions replaced
  (tokens-freed 138000))
```

| Field | Meaning |
|:--|:--|
| `range` | The surface positions to replace |
| `trigger` | Why this call happened — recorded, not interpreted |
| `target` | The size the summary should aim for |

| Trigger | Meaning |
|:--|:--|
| `pressure` | The projection reached the compaction threshold |
| `overflow` | The provider refused a request for exceeding the context window |
| `manual` | A person asked for it |
| `explicit` | A caller named the range and asked for it |

**The trigger is recorded and not acted on.** A backend may summarize differently under
confirmed overflow than under ordinary pressure, and that choice is the backend's. What the
component guarantees is that the reason is written down.

**The caller chooses the range.** A compaction that selected its own range would be a policy in a
mechanism, and two deployments would differ in what they compact without saying so.

**The caller must not select the most recent range.** That rule belongs to
[Session](https://github.com/Astra-Lab-Group/eutopia/blob/master/docs/session.md), which keeps the
newest range out of a compaction so a task that is still running never loses what it just did. This
component compresses whatever range it is given and does not enforce the rule itself: two
deployments that both honour it differ in how, not in whether.

## What a backend must produce

| Requirement | Why |
|:--|:--|
| A summary as context blocks | It replaces messages, so it is a message |
| The shadowed range | The surface projection needs it |
| A stable marker | Any consumer recognizes a summary without knowing the backend |
| A checkpoint record | A replay reproduces the same surface |

**A summary carries a marker, and the marker is the same for every backend.** A consumer that
had to know which backend wrote a summary could not recognize condensed history after a clone.

**A replay through the same backend reproduces the same surface.** The record holds the summary
and the range; applying the rule again yields what the model saw.

## Failure

**A failed compaction leaves the surface unchanged.**

| Outcome | Effect |
|:--|:--|
| The backend failed | No `compact` entry; the surface keeps its range |
| The backend produced a summary larger than the range | The replacement is refused |
| The backend exceeded its time budget | No `compact` entry |

**A summary larger than what it replaces is refused.** A compaction that grows the surface has
made the problem worse, and accepting its output would leave the caller unable to explain why the
conversation shrank and then expanded.

## The three declarations

**A backend declares what its output is like, and a deployment chooses by it.**

| Declaration | Question |
|:--|:--|
| `lossless` | Is the replaced content recoverable from the record |
| `auditable` | Can a human read the summary and tell what happened |
| `model-dependent` | Does the output depend on one specific model |

**These are properties of the output, not of the mechanism.** Two backends that both call a model
may differ in whether their output is auditable.

**A deployment that needs recoverability reads `lossless`; one that needs a human to review reads
`auditable`.** A backend declares; the deployment decides.

## What this component does not do

| Not compaction's | Whose |
|:--|:--|
| Deciding when to compact | The caller |
| Choosing which range | The caller |
| Selecting a backend | `config` |
| Measuring pressure | `eutopia-token-meter` |
| Finding a value inside a compacted range | A backend that offers it, through its own tools |

## What this component guarantees

| Guarantee | Consequence |
|:--|:--|
| The record keeps every message | A compacted span is recoverable |
| The surface shows the summary in place | The context actually shrinks |
| The trigger is recorded | A reader can explain why it happened |
| A summary carries a stable marker | Condensed history is recognizable after a clone |
| A failed compaction changes nothing | A failure never loses content |
| A growing summary is refused | Compaction never enlarges the surface |
