# Pressure

English | [中文](#中文)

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
## 中文

### 压力

#### 范围

本文固定 `eutopia-token-meter`：它测什么、报告什么、以及它不决定什么。它不定义压缩——那在
[压缩](compaction.md)——它也不选择何时运行一次压缩。

#### 三个数

**一次请求有代价，一个表面有大小，一个模型有窗口。**

| 数 | 它回答的问题 |
|:--|:--|
| 请求代价 | 下一次调用将花多少 |
| 表面大小 | 现在携带着多少 |
| 窗口 | 模型接受多少 |

**第一个是估算，第二个是测量。** 一次请求的代价由即将发送的消息计算；表面的大小是它现在持有
的东西。

**代价在调用之前被估算；它不在事后被反推。** 窗口是模型的一个属性，因此在做出决定的那一刻，
估算值是唯一可用的数。

#### 估算，以及校正它的用量

| 来源 | 何时 | 精度 |
|:--|:--|:--|
| 估算 | 调用之前 | 近似 |
| 报告的用量 | 调用之后 | 提供者自己的计数 |

**每一次完成的调用都报告它实际用了多少，而那会校正估算。** 一个偏离现实、又从不被校正的估算，
会在错误的时刻决定一次压缩，并持续如此。

**估算不是一个分词器。** 每个模型一个分词器会把本组件系于每一个提供者的实现。估算是一个基于
字符的近似，由用量校正。

#### 一次压力读数包含什么

```scheme
(token-meter-pressure (session s))
;; =>
(pressure
  (surface-tokens 142000)     ; 测量值
  (window 200000)             ; 模型的限制
  (fraction 0.71)             ; 读取时重算
  (next-request-estimate 152000))
```

**比例是派生出来的，永不存储。** 一个存储下来的比率会在任何一侧改变的瞬间过期。

**一个读数对「该做什么」什么也没说。** 0.71 是否紧急是一个策略问题；度量器报告这个数，然后
停止。

#### 本组件不做什么

| 不属于度量器 | 属于 |
|:--|:--|
| 判定一次压缩已到期 | 调用者——一个智能体循环，或一条命令 |
| 替换表面上的一段范围 | `eutopia-compaction` |
| 选择一个压缩后端 | `config` |
| 把一个模型名映射到它的窗口 | 一个 `config` 值：窗口是部署数据 |

**窗口是一个配置值，不是常量。** 一个模型的限制是关于部署所用提供者的事实；代码里的一个常量
对下一个模型就是错的。

#### 本组件保证什么

| 保证 | 后果 |
|:--|:--|
| 代价在调用前被估算 | 一个决定有数可用 |
| 报告的用量校正估算 | 估算不漂移 |
| 比例在读取时派生 | 它无法过期 |
| 窗口是配置 | 一个新模型需要一个值，不是一次代码改动 |
| 读数不携带建议 | 策略留在调用者那里 |