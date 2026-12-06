# Working agreement

Read this before changing anything in this repository. It states what must stay true, not how to
do a task.

## What this repository is

Keeping a conversation inside the model's window: a meter that measures pressure, and a compaction
that replaces a range of the surface with something readable back. Two components, and the
backends they offer.

The design this implements is [Eutopia's architecture](https://github.com/Astra-Lab-Group/eutopia).

## Hard rules

1. **Compaction acts on the surface, never on the record.** The record keeps every message; the
   surface stops showing the replaced range.
2. **A backend is a value of `config`, not a component.** It declares its output's properties;
   the deployment chooses by them.
3. **A backend declares `lossless`, `auditable` and `model-dependent`, and the declaration is
   accurate.** A deployment chooses with that table in hand.
4. **A failed compaction changes nothing.** A failure never loses content.
5. **A summary larger than the range it replaces is refused.** Compaction never enlarges the
   surface.
6. **The trigger is recorded, not interpreted.** A backend may act on it; this component writes
   down why it was called.
7. **The meter reports; it does not decide.** Policy belongs to the caller.
8. **`master` receives nothing but merges.** Work on `feature/<topic>`, merge into `development`,
   reach `master` through a pull request.
9. **No private topology in committed content.**

## Document rules

- Type first: reference states *what*, explanation states *why*, how-to states *steps*.
- Each document has a scope section stating what it fixes and at what granularity.
- Links, never copies. Mermaid for diagrams.

## Commits

- Signed; the identity is in `AGENTS.local.md`.
- The message states what became true, not what was edited.
