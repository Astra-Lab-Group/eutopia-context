# Backends

English | [中文](#中文)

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
## 中文

### 后端

#### 范围

本文陈述本仓库交付的后端：各自产出什么、代价是什么、以及何时它是错误的选择。它不定义它们所
实现的契约——那在[压缩](compaction.md)——它也不定义第三方后端。

#### 两者并排

| | `basic` | `lcm` |
|:--|:--|:--|
| 机制 | 由模型写出一段摘要 | 确定性摘要，每个单元一个节点 |
| 无损 | 否 | **是** |
| 可审计 | 是 | 是 |
| 依赖模型 | 是 | 否 |
| 每次压缩的代价 | 一次模型调用 | 无调用 |
| 释放的上下文 | 多 | 中等 |
| 细节的恢复 | 经由记录重读原文 | 经由回引用工具 |

**两者没有哪个更好。** `basic` 释放更多上下文、失去细节；`lcm` 什么都不失去、释放得少。
声明表就是部署方据以选择的东西。

#### `basic` —— 模型写出的摘要

**后端把较早的对话连同一条指令发给一个模型，并保存返回的东西。** 指令固定了一套分节结构，
使之后一次压缩产出可比的东西。

| 分节 | 它持有 |
|:--|:--|
| 关键技术概念 | 在用的技术、模式与约定 |
| 文件与代码 | 精确路径、各自为何重要、改了什么 |
| 错误与修复 | 什么失败了、如何解决、以及来自用户的任何纠正 |
| 未完成的工作 | 被明确要求、尚未完成的工作 |
| 当前工作 | 在检查点那一刻正在进行的事 |
| 下一步 | 单一的下一个动作 |
| 关键上下文 | 决定及其理由、约束、偏好、未决问题 |

**结构是与模型之间的契约，而它是一个 `config` 值。** 改变它改变摘要，不改变机制。

**指令要求模型不要提及压缩这件事。** 一段宣告「上下文被压缩过」的摘要，会让之后每一轮都
变成关于压缩的对话。

**摘要调用复用对话自己的前缀**，因此唯一的新输入是末尾那条指令。

#### `basic` 换一个模板

**模板是一份配置，不是一个后端。** 部署方可以替换分节列表；机制、记录形状与标记都保持不变。

| 模板 | 结构 | 说明 |
|:--|:--|:--|
| `standard` | 上面的分节列表 | 人类可读、可审计 |
| `babeltele` | 供模型读取的稠密记法 | 实验性。不可人工审计；产出取决于产生它的模型 |

**`babeltele` 是实验性的，并被如此标注。** 它把上下文重编码成一段紧凑记法，模型读得好，人无法
复核。

| 优点 | 代价 |
|:--|:--|
| 同样的保真度下比散文释放更多上下文 | 不可审计：人无法复核留下了什么 |
| 对一个有能力的模型读起来自然 | 依赖模型：换一个模型可能解不出 |
| | 在调优所用模型之外未经证实 |

**需要人复核摘要的部署不使用它。** 声明写着 `auditable: false` 与 `experimental: true`；这就是
全部指引。

#### `lcm` —— 确定性摘要

**每个被保留的单元变成一个节点：它的位置范围、一个头、以及一个回引用。**

```
[12] user/message      位置 12-12   "refactor the auth module"        (48 tokens)
[13] tool/call         位置 13-13   read_file src/auth.ts             (12 tokens)
[14] tool/result       位置 14-14   read_file src/auth.ts  412 行     (52000 tokens)
[15] assistant/message 位置 15-15   "auth.ts delegates to session..." (140 tokens)
```

**一个节点的头由记录派生，不由内容派生。** 种类、角色、工具名与大小都从条目上读出；没有任何
东西被总结。

**模型可能需要完整读取的节点携带一个回引用。** 摘要是小的；`lcm_expand(位置)` 返回原文。

**标题是可选的、局部的。** 一个节点可以由一次模型调用获得一个短标题；拒绝那次调用让头保持
完整，只缺标题。

| 工具 | 它做什么 |
|:--|:--|
| `lcm_find(query)` | 被压缩范围内匹配的位置 |
| `lcm_expand(position)` | 某个位置的原始内容 |

**两者都是对会话日志的读取。** 都不维护索引；更强的搜索是会话查询的职责。

**`lcm` 释放的上下文比 `basic` 少，且什么都不失去。** 这就是它存在的那个权衡。

#### 选择

| 情形 | 后端 |
|:--|:--|
| 长会话，细节不再需要 | `basic` |
| 长会话，任何细节都可能再需要 | `lcm` |
| 必须复核模型被告知了什么的部署 | `basic` |
| 没有可用于摘要的模型的部署 | `lcm` |
| 窗口接近上限、细节可以舍弃 | `basic` |
| 审计链必须可重建 | `lcm` |

#### 这些后端保证什么

| 保证 | 适用于 |
|:--|:--|
| 记录保留每一条消息 | 两者 |
| 重放复现同一个表面 | 两者 |
| 摘要携带稳定标记 | 两者 |
| 被替换的内容可恢复 | `lcm` 完整；`basic` 只能经由记录 |
| 人能复核摘要 | `basic`；`babeltele` 不行 |
| 不需要模型调用 | `lcm` |