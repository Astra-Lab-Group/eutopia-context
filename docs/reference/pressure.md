# Pressure

English | [中文](pressure.zh.md)

## Scope

This document fixes `eutopia-token-meter`: what it measures, what it reports, and what it does
not decide. It does not define compaction — that is [Compaction](compaction.md) — and it does not
choose when a compaction runs.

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
(token-meter-pressure (session s))
;; =>
(pressure
  (surface-tokens 142000)     ; measured
  (window 200000)             ; the model's limit
  (fraction 0.71)             ; recomputed on read
  (next-request-estimate 152000))
```

**The fraction is derived, never stored.** A stored ratio goes stale the moment either side
changes.

**A reading says nothing about what to do.** Whether 0.71 is urgent is a policy question; the
meter reports the number and stops.

## What this component does not do

| Not the meter's | Whose |
|:--|:--|
| Deciding that a compaction is due | The caller — an agent loop, or a command |
| Replacing a range of the surface | `eutopia-compaction` |
| Choosing a compaction backend | `config` |
| Mapping a model name to its window | A `config` value: the window is deployment data |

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
