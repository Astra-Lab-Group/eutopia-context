# Pressure

English | [中文](pressure.zh.md)

## Scope

This document fixes `eutopia-token-meter`: what it measures, what it reports, and what it does
not decide. It does not define compaction — that is [Compaction](compaction.md) — and it does not
choose when a compaction runs.

The component's shape — what a component module exports, how its service is read, and why a
consumer does not import it — is in [Assembly](../reference/assembly.md) in the core
repository. This document states only what this component's service carries.

## The service

**The meter publishes the key `eutopia-token-meter`.** A consumer reads it from the context
and asks it for an operation by name.

| Operation | Answers |
|:--|:--|
| `pressure` | A reading for a session, against a stated window |
| `record-usage!` | Records what a completed call actually used, correcting the estimate |
| `correction-of` | The correction this meter holds for a session |
| `surface-tokens` | The measured size of a surface |
| `surface-position-tokens` | The cost of each surface position, in order |
| `pressure-fields` | The names a reading carries |
| `pressure-positions` | The positions field of a reading |
| `pressure-fraction` | The fraction field of a reading |

**A meter instance owns its corrections.** The corrections are created by the effect body and
closed over by the service, so two loads of this component correct their own estimates. There
is no module-level table: a meter loaded twice would otherwise be one meter wearing two names.

## Three numbers

**A request has a cost, a surface has a size, and a model has a window.**

| Number | Question it answers |
|:--|:--|
| Request cost | What will the next call spend |
| Surface size | How much is being carried now |
| Window | How much the model accepts |

**The first is an estimate and the second is a measurement.** A request's cost is computed from
the messages about to be sent; the surface's size is what it currently holds.

**Cost is estimated before the call; it is not inferred afterwards.** The window is a property
of the model, so the estimate is the only number available at the moment a decision is made.

## Estimation, and the usage that corrects it

| Source | When | Precision |
|:--|:--|:--|
| Estimate | Before the call | Approximate |
| Reported usage | After the call | The provider's own count |

**Every completed call reports what it actually used, and that corrects the estimate.** An
estimate that drifted from reality and was never corrected would decide a compaction at the
wrong moment and keep doing so.

**The estimate is not a tokeniser.** A per-model tokeniser would tie this component to each
provider's implementation. The estimate is a character-based approximation, corrected by usage.

## What a pressure reading contains

```scheme
(token-meter-pressure (session s) (window 1048576))
;; =>
(pressure
  (surface-tokens 142000)     ; measured
  (window 1048576)            ; what the caller declared
  (fraction 0.71)             ; recomputed on read
  (positions (620 480 910 …)) ; the cost of each surface position, in order
  (next-request-estimate 152000))
```

**The window is an argument, not a value this component holds.** A model's limit is
deployment data: the caller states it, the meter measures against it, and no reading is
produced without one. The meter does not read a window out of the session and does not
supply a default for a caller that omitted it.

**The window is a positive integer.** Zero, a negative and a non-integer window produce no
reading.

**`positions` is a measurement, in surface order.** It is what a caller needs to choose
which range to replace, and it carries no recommendation: which positions to keep is the
caller's decision, not the meter's.

**The fraction is derived, never stored.** A stored ratio goes stale the moment either side
changes.

**A reading says nothing about what to do.** Whether 0.71 is urgent is a policy question; the
meter reports the number and stops.

## What this component does not do

| Not the meter's | Whose |
|:--|:--|
| Deciding that a compaction is due | The caller — an agent loop, or a command |
| Choosing which range to replace | The caller — an agent loop, or a command |
| Replacing a range of the surface | `eutopia-compaction` |
| Choosing a compaction backend | `config` |
| Mapping a model name to its window | A `config` value: the window is deployment data |
| Supplying a window the caller omitted | The caller — an agent loop, or a command |

**The window is a configuration value, not a constant.** A model's limit is a fact about the
deployment's provider, and a constant in code would be wrong for the next model.

## What this component guarantees

| Guarantee | Consequence |
|:--|:--|
| Cost is estimated before the call | A decision has a number to use |
| Reported usage corrects the estimate | The estimate does not drift |
| The fraction is derived on read | It cannot go stale |
| The window is configuration | A new model needs a value, not a code change |
| A reading carries no recommendation | Policy stays with the caller |
