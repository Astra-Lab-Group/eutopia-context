# Backends

English | [中文](backends.zh.md)

## Scope

This document states the backends that ship with this repository: what each produces, what it
costs, and when it is the wrong choice. It does not define the contract they implement — that is
[Compaction](compaction.md) — and it does not define a third-party backend.

## The two, side by side

| | `basic` | `lcm` |
|:--|:--|:--|
| Mechanism | A model writes a summary | A deterministic digest, one node per unit |
| Lossless | No | **Yes** |
| Auditable | Yes | Yes |
| Model-dependent | Yes | No |
| Cost per compaction | One model call | No calls |
| Context freed | Large | Moderate |
| Recovery of detail | By re-reading the original through the log | Through a back-reference tool |

**Neither is better.** `basic` frees more context and loses detail; `lcm` loses nothing and frees
less. The declaration table is how a deployment chooses.

## `basic` — a model-written summary

**The backend sends the earlier conversation to a model with an instruction, and stores what comes
back.** The instruction fixes a section structure so that a later compaction produces something
comparable.

| Section | What it holds |
|:--|:--|
| Key concepts | Technologies, patterns and conventions in play |
| Files and code | Exact paths, why each matters, what changed |
| Errors and fixes | What failed, how it was resolved, and any correction from the user |
| Pending jobs | Work explicitly requested and not yet completed |
| Current work | What was in progress at the checkpoint |
| Next step | The single next action |
| Critical context | Decisions and their reasons, constraints, preferences, open questions |

**The structure is the contract with the model, and it is a `config` value.** Changing it changes
the summary without changing the mechanism.

**The instruction tells the model not to mention the compaction.** A summary that announces "the
context was compacted" makes every later turn about the compaction.

**The summary call reuses the conversation's own prefix**, so the only new input is the trailing
instruction.

## `basic` with a different template

**A template is a configuration, not a backend.** A deployment may replace the section list; the
mechanism, the record shape and the marker stay the same.

| Template | Structure | Notes |
|:--|:--|:--|
| `standard` | The section list above | Human-readable, auditable |
| `babeltele` | A dense notation for a model reader | Experimental. Not human-auditable; output depends on the model that produced it |

**`babeltele` is experimental and marked as such.** It re-encodes the context into a compact
notation that a model reads well and a person cannot review.

| Advantage | Cost |
|:--|:--|
| Frees more context than prose for the same fidelity | Not auditable: a human cannot review what was kept |
| Reads naturally to a capable model | Model-dependent: a different model may not decode it |
| | Unproven outside the model it was tuned on |

**A deployment that needs a human to review a summary does not use it.** The declaration says
`auditable: false` and `experimental: true`; that is the whole of the guidance.

## `lcm` — a deterministic digest

**Every retained unit becomes one node: its position range, a header, and a back-reference.**

```
[12] user/message      positions 12-12   "refactor the auth module"        (48 tokens)
[13] tool/call         positions 13-13   read_file src/auth.ts             (12 tokens)
[14] tool/result       positions 14-14   read_file src/auth.ts  412 lines  (52000 tokens)
[15] assistant/message positions 15-15   "auth.ts delegates to session..." (140 tokens)
```

**A node's header is derived from the record, not from the content.** Kind, role, tool name and
size are read off the entry; nothing is summarized.

**A node that a model might need to read in full carries a back-reference.** The digest is small;
`lcm_expand(position)` returns the original.

**Titles are optional and local.** A node may be given a short title by a model call; refusing
that call leaves the header intact and only the title missing.

| Tool | What it does |
|:--|:--|
| `lcm_find(query)` | Positions inside the compacted range that match |
| `lcm_expand(position)` | The original content of one position |

**Both are reads over the session log.** Neither keeps an index; a stronger search is the job of
session query.

**`lcm` frees less context than `basic` and loses nothing.** That is the trade it exists to offer.

## Choosing

| Situation | Backend |
|:--|:--|
| A long session, detail no longer needed | `basic` |
| A long session where any detail may be needed again | `lcm` |
| A deployment that must review what the model was told | `basic` |
| A deployment without a model available to summarize | `lcm` |
| A context window near its limit and detail is expendable | `basic` |
| An audit trail must be reconstructable | `lcm` |

## What these backends guarantee

| Guarantee | Applies to |
|:--|:--|
| The record keeps every message | Both |
| A replay reproduces the same surface | Both |
| A summary carries the stable marker | Both |
| What was replaced can be recovered | `lcm` in full; `basic` only through the record |
| A human can review the summary | `basic`; not `babeltele` |
| No model call is needed | `lcm` |
