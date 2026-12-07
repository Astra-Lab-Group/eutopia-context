# eutopia-context

English | [中文](#中文)

Keeping a conversation inside the window: measuring its pressure, and condensing what no longer
needs to be verbatim.

## What this repository is

Two components, and the compaction backends they offer.

| Component | Responsibility |
|:--|:--|
| `eutopia-token-meter` | Measures what a request will cost and how full the surface is |
| `eutopia-compaction` | Replaces a range of the surface with a summary that can be read back |

**Compaction backends, chosen by `config`:**

| Backend | Mechanism | Lossless | Auditable | Model-dependent |
|:--|:--|:--:|:--:|:--:|
| `basic` | A model writes a structured summary | No | Yes | Yes |
| `lcm` | A deterministic digest with a back-reference per unit | **Yes** | Yes | No |

**A backend is a value of `config`, not a component.** Both ship here; a third-party backend is
its own package, installed by whoever wants it.

**A backend declares what its output is like** — whether content is recoverable, whether a human
can read it, whether it depends on one model. A deployment chooses with that in hand.

## Read in this order

| Document | States |
|:--|:--|
| [Pressure](docs/reference/pressure.md) | What the meter measures, and the three numbers it reports |
| [Compaction](docs/reference/compaction.md) | The contract: what a backend must produce, and how a range is replaced |
| [Backends](docs/reference/backends.md) | `basic` and `lcm`: what each produces, and what each costs |

## Ground

The design this repository implements is in
[Eutopia's architecture](https://github.com/Astra-Lab-Group/eutopia). Compaction acts on the
**surface**, which [Session](https://github.com/Astra-Lab-Group/eutopia/blob/master/docs/session.md)
defines.

## Build and check

```
guix shell -D -f guix.scm -- make check
```

## Licence

AGPL-3.0-or-later. See [LICENSE](LICENSE).

## 中文

# eutopia-context（中文）

## 这是什么

两个组件，以及它们所提供的压缩后端。

| 组件 | 职责 |
|:--|:--|
| `eutopia-token-meter` | 度量一次请求将花多少、表面有多满 |
| `eutopia-compaction` | 把表面上的一段范围替换成一段能被读回的摘要 |

**压缩后端，由 `config` 选择：**

| 后端 | 机制 | 无损 | 可审计 | 依赖模型 |
|:--|:--|:--:|:--:|:--:|
| `basic` | 由模型写出一段结构化摘要 | 否 | 是 | 是 |
| `lcm` | 每个单元一条确定性摘要头，带回引用 | **是** | 是 | 否 |

**后端是 `config` 的一个值，不是组件。** 两者都在本仓交付；第三方后端是它自己的包，由想要它的
人安装。

**后端声明它的产出具有什么性质**——内容是否可恢复、人是否读得懂、是否依赖某一个具体模型。部署方
带着这份信息做选择。

## 按这个顺序读

| 文档 | 陈述什么 |
|:--|:--|
| [压力](docs/reference/pressure.md#中文) | 度量器测什么，以及它报告的三个数 |
| [压缩](docs/reference/compaction.md#中文) | 契约：后端必须产出什么，以及一段范围如何被替换 |
| [后端](docs/reference/backends.md#中文) | `basic` 与 `lcm`：各自产出什么，代价是什么 |

## 依据

本仓库实现的实现在 [Eutopia 的体系结构](https://github.com/Astra-Lab-Group/eutopia)中。压缩
作用于**表面**，它由
[会话](https://github.com/Astra-Lab-Group/eutopia/blob/master/docs/session.zh.md)定义。

## 构建与检查

```
guix shell -D -f guix.scm -- make check
```

## 许可证

AGPL-3.0-or-later，见 [LICENSE](LICENSE)。
