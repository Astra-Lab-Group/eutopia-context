# eutopia-context

Two components, and the compaction backends they offer.

| Component | Contract |
|:--|:--|
| `eutopia-token-meter` | [Pressure](reference/pressure.md) |
| `eutopia-compaction` | [Compaction](reference/compaction.md) |
| backends | [Backends](reference/backends.md) |

**Compaction acts on the surface, never on the record.** The record keeps every message; the
surface stops showing the replaced range, and a replay reproduces the same surface.

**A backend declares what its output is like** — `lossless`, `auditable`, `model-dependent` — and
a deployment chooses with that in hand.

The design this implements is [Eutopia's architecture](https://github.com/Astra-Lab-Group/eutopia).

## 中文

# eutopia-context（中文）

两个组件，以及它们所提供的压缩后端。

| 组件 | 契约 |
|:--|:--|
| `eutopia-token-meter` | [压力](reference/pressure.md) |
| `eutopia-compaction` | [压缩](reference/compaction.md) |
| 后端 | [后端](reference/backends.md) |

**压缩作用于表面，永不作用于记录。** 记录保留每一条消息；表面不再显示被替换的范围，而重放
复现同一个表面。

**后端声明它的产出具有什么性质**——`lossless`、`auditable`、`model-dependent`——部署方带着
这份信息做选择。

本仓库实现的实现在 [Eutopia 的体系结构](https://github.com/Astra-Lab-Group/eutopia)中。
