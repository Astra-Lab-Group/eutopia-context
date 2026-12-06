# Compaction

English | [中文](#中文)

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
    K->>S: append compact entry (summary, covered range)
    S-->>K: the surface now shows the summary in place of the range
```

**The record keeps every message; the surface stops showing the range.** A caller that inspects
the record afterwards finds the originals.

## The call

```scheme
(compaction-compact
  (session s)
  (range '(start . end))     ; surface positions
  (trigger 'pressure)        ; pressure | manual | explicit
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

**The trigger is recorded and not acted on.** A backend may summarize differently under
confirmed overflow than under ordinary pressure, and that choice is the backend's. What the
component guarantees is that the reason is written down.

**The caller chooses the range.** A compaction that selected its own range would be a policy in a
mechanism, and two deployments would differ in what they compact without saying so.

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
## 中文

### 压缩

#### 范围

本文固定 `eutopia-compaction`：一个后端所执行的操作、它必须产出的记录与结果、以及部署方据以
选择的性质声明。它不定义表面——那在
[会话](https://github.com/Astra-Lab-Group/eutopia/blob/master/docs/session.zh.md)——它也不定义
任何后端的产出；每个后端在[后端](backends.md)中陈述自己的。

#### 压缩做什么

**压缩把表面上的一段范围替换成一段摘要，并把两者都记录下来。**

```mermaid
sequenceDiagram
    participant C as 调用者
    participant K as compaction
    participant B as 后端
    participant S as 会话
    C->>K: 压缩这段范围，因为 <trigger>
    K->>B: 为这些消息生成摘要
    B-->>K: 一段摘要
    K->>S: 追加 compact 条目（摘要，覆盖范围）
    S-->>K: 表面现在以摘要代替那段范围
```

**记录保留每一条消息；表面不再显示那段范围。** 之后检查记录的调用者能找到原件。

#### 调用

```scheme
(compaction-compact
  (session s)
  (range '(start . end))     ; 表面位置
  (trigger 'pressure)        ; pressure | manual | explicit
  (target 20000))            ; 摘要的预算，按 token
;; =>
(compaction-result
  (summary ...)              ; 后端产出的东西
  (shadowed '(1 4 7 ...))    ; 被替换的表面位置
  (tokens-freed 138000))
```

| 字段 | 含义 |
|:--|:--|
| `range` | 要被替换的表面位置 |
| `trigger` | 这次调用为何发生——被记录，不被解释 |
| `target` | 摘要应当瞄准的大小 |

**trigger 被记录，不被据以行动。** 后端在确认溢出时与在普通压力下可以有不同的摘要方式，而这个
选择属于后端。组件保证的是：那个理由被写下来。

**范围由调用者选择。** 一个自己选择范围的压缩，会是一个藏在机制里的策略，而两个部署会在不知会
任何人的情况下压缩不同的东西。

#### 一个后端必须产出什么

| 要求 | 为什么 |
|:--|:--|
| 摘要，作为上下文块 | 它替换消息，所以它是一条消息 |
| 被遮蔽的范围 | 表面投影需要它 |
| 一个稳定的标记 | 任何消费者无需知道后端就能认出摘要 |
| 一条检查点记录 | 重放复现同一个表面 |

**摘要携带一个标记，而标记对每一个后端都相同。** 一个必须知道是哪个后端写了摘要的消费者，
在克隆之后就无法认出被压缩的历史。

**经由同一个后端重放，复现同一个表面。** 记录持有摘要与范围；再次应用同一条规则，得到模型
所看到的东西。

#### 失败

**一次失败的压缩让表面保持不变。**

| 结果 | 影响 |
|:--|:--|
| 后端失败 | 没有 `compact` 条目；表面保留那段范围 |
| 后端产出的摘要大于它替换的范围 | 替换被拒绝 |
| 后端超出它的时间预算 | 没有 `compact` 条目 |

**大于其所替换内容的摘要被拒绝。** 一次让表面变大的压缩把问题弄得更糟，接受它的产出会让调用者
无法解释会话为什么先缩小又膨胀。

#### 三项声明

**一个后端声明它的产出具有什么性质，部署方据此选择。**

| 声明 | 问题 |
|:--|:--|
| `lossless` | 被替换的内容能否从记录恢复 |
| `auditable` | 人能否读懂摘要并看出发生了什么 |
| `model-dependent` | 产出是否依赖某一个具体模型 |

**这些是产出的性质，不是机制的性质。** 两个都调用模型的后端，可以在「产出是否可审计」上不同。

**需要可恢复性的部署读 `lossless`；需要人复核的部署读 `auditable`。** 后端声明；部署方决定。

#### 本组件不做什么

| 不属于压缩 | 属于 |
|:--|:--|
| 决定何时压缩 | 调用者 |
| 选择哪一段范围 | 调用者 |
| 选择一个后端 | `config` |
| 度量压力 | `eutopia-token-meter` |
| 在被压缩的范围里找一个值 | 提供这项能力的后端，经由它自己的工具 |

#### 本组件保证什么

| 保证 | 后果 |
|:--|:--|
| 记录保留每一条消息 | 被压缩的一段可恢复 |
| 表面在原地显示摘要 | 上下文真的变小了 |
| trigger 被记录 | 读者能解释它为何发生 |
| 摘要携带稳定标记 | 克隆之后被压缩的历史可辨认 |
| 失败的压缩什么都不改 | 失败永不丢失内容 |
| 变大的摘要被拒绝 | 压缩永不把表面扩大 |