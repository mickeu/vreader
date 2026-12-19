# 静页阅读反汇编取证 · TXT 分页 补证31

（第 380 轮，脚本前缀 `r380b_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证30.md` §六 残线 1/2/3/5。二进制 `Payload/txt-reader.app/txt-reader`，vaddr = 0x100000000 + fileoff；函数边界只取 `r176_fstarts.json`（30460 条）。全量反汇编 `/tmp/txtr/full.asm`。）

## 一、结论汇总

| 补证30 残线 | 本轮结论 |
|---|---|
| §六-1 `0x1002c44e0 → 0x1002b9dec` 异步 resume 链 | **闭合**：整条链 6 段全部读出（§2-1）。落点 = `self._workingBook = .some(result.book)`（`0x1002ba228`）、`self._workingTextBlocks = result.textBlocks`（`0x1002ba274`）、`onEditResult(result)`（`0x1002ba28c`） |
| §六-2 `0x1002b87d4` 全文 | **闭合**：读 `_workingBook`(字段13) / `_workingTextBlocks`(字段14) / `textBlocks`(字段1)，**不写 State**；`x25` = `swift_task_alloc` 出的 `Optional<TaskPriority>` 缓冲（值源 `TaskPriority.userInitiated`）；`0x1002b8aa0 bl 0x10020dd28` 传 `x0=x1=0`（空串）；语义 = **提交编辑的异步发起体**（§2-2） |
| §六-3 `0x10020dd28` 两个闭包上下文元数据 | **闭合**：`0x100b29070`/`0x100b29098` 均 `Kind=0x400(HeapLocalVariable)`、`OffsetToFirstCapture=0x10`、`CaptureDescription→0x100abf8f4/0x100abf904`（首字节 0x01）⇒ **2 个 8B 捕获槽，起点 +0x10**（§2-3） |
| §六-5 `0x1002b0c20`(w2=0) / `0x1002ba140`(w2=1) 触发路径 | **闭合**：A = **initialQuery 自动注入**（`_appliedInitialQueryID` vs `initialQueryID` 门控 + trim + 写 `_inputDraft`/`_queryIsEmpty=false`）；B = **编辑任务完成续体里的重搜**（`State<Bool>==1` 门控）⇒ 都不是按钮/回车（§2-4） |

## 二、逐条证据

### 2-1 异步 resume 链全段（`0x1002c44e0 → 0x1002b9dec → 0x1002b9f68 → 0x1002ba0dc → 0x1002ba140 / 0x1002ba81c`）

**链上每个地址都是 `r176_fstarts.json` 的独立函数起点**（`r380b_fn.py` 实测）：
`0x1002c44e0..0x1002c45b8`(54 指令) / `0x1002b9dec..0x1002b9f68`(95) / `0x1002b9f68..0x1002ba0dc`(93) /
`0x1002ba0dc..0x1002ba140`(25) / `0x1002ba140..0x1002ba81c`(439) / `0x1002ba81c..0x1002bab34`(198)。
前 3 段是「async 入口 + 两个 await 点的续体」，第 4 段是 `Task.value` 的 resume 垫片，第 5/6 段是它的两条分支续体。

**段 1 `0x1002c44e0`（async 闭包体 / 54 指令，尾 `b 0x1002b9dec`）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002c4500` | `mov x19, x0` | 形参 x0 = 闭包的普通实参（此处为空/无） |
| `1002c4504..4508` | `mov x0,#0x0 ; bl 0x1002acb1c` | `0x1002acb1c` = `BookTextSearchView` 元数据访问器（desc `0x1009da400`） |
| `1002c450c..4518` | `ldur x8,[x0,#-0x8]`/`ldrb w9,[x8,#0x50]`/`add x10,x9,#0x20`/`bic x26,x10,x9` | **VWT`+0x50` 低字节 = alignMask** → `x26 = alignUp(0x20, align(BookTextSearchView))` = 闭包箱捕获值区起点（cc 盒子约定） |
| `1002c451c` | `ldr x21,[x8,#0x40]` | VWT`+0x40` = Size → `x21 = sizeof(BookTextSearchView)` |
| `1002c4520..4538` | `bl 0x1002a11b0` / `ldr x8,[x8,#0x40]` / `add x10,x21,x9` / `add x10,x26,x10` / `bic x27,x10,x9` | `0x1002a11b0` = `PendingTXTEdit` 访问器 → `x27 = alignUp(x26+sizeof(BookTextSearchView), align(PendingTXTEdit))` = **第 2 个捕获槽偏移** |
| `1002c4540..4558` | `add x8,x8,x27`/`add x8,x8,#0x7`/`and x8,x8,#~7`/`add x8,x20,x8`/`ldr x24,[x8]`/`ldrb w25,[x8,#0x8]` | `x20` = **闭包上下文（swiftclosurecontext，闭包约定寄存器 x20）**；捕获区末尾还放了 `(u64, u8)` 两个值 → 第 3、4 个捕获（8B 值 + 1B 标志，**推断 = `Bool`） |
| `1002c455c..4568` | `adrp x8,0x100987000; ldr w0,[x8,#0xca4]` / `bl 0x1009770c0`(`swift_task_alloc`) | 上下文尺寸取自 async function pointer 记录 `0x100987ca4` 的 word1（`ldr w0,[rec,#4]`） |
| `1002c4570..4578` | `adrp x9,0x1000c6000; add x9,x9,#0x3ac` / `stp x22,x9,[x0]` | 新 async 上下文头 16B = `{parent = 旧 x22, resume = 0x1000c63ac}`；`0x1000c63ac` 是 **1 指令函数**（`0x1000c63ac..0x1000c63b0`）= 空 `ret` 垫片 |
| `1002c457c..4588` | `add x3,x20,x26` / `add x4,x20,x27` / `mov x22,x8` | 把「捕获槽 1/2 的地址」当形参 `x3/x4` 传下去；`x22` 换成新上下文（swiftasync 约定寄存器） |
| `1002c459c..45b4` | 恢复 callee-saved + `b 0x1002b9dec` | 尾调到段 2 |

**段 2 `0x1002b9dec`（async 入口 / 95 指令，尾 `b 0x100977114` = `swift_task_switch`）**

- 开头：`1002b9df0..9e0c` `strb w6,[x22,#0x1bb]` / `stp x4,x5,[x22,#0x118]` / `str x3,[x22,#0x110]` → 把段 1 传来的 4 个值（box.self 指针、box.pendingEdit 指针、8B 捕获、1B 捕获）存进 async 上下文（**帧槽 0x110 / 0x118 / 0x120 / 0x1bb**）。
- `1002b9e10..9ea0`：解析 `Optional<Book>`（typeref `0x10097e4f0` = `<DESC:Book>Sg`）→ 两块 task 局部缓冲 `[x22+0x128]`、`[x22+0x130]`（`swift_task_alloc`，尺寸 = VWT`+0x40`）。
- `1002b9ea4..9ecc`：解析 `0x100b6e2f0 ← 0x10097b470` = **`Optional<TaskPriority>`**（`ScPSg`）→ 缓冲 `[x22+0x168]`。
- `1002b9ed0..9ef0`：`bl 0x1001d9efc`（**`TextEditResult` 访问器**，desc `0x1009d91ec`）→ 缓冲 `[x22+0x178]`。
- `1002b9ef4..9f2c`：`bl 0x10097505c`(`$sScMMa` = `MainActor` 元数据) → `x19`；`bl 0x100975050`(`$sScM6sharedScMvgZ` = **`MainActor.shared` getter**) → `x20`，存 `[x22+0x180]`；`bl 0x100026200`(lazyWitnessTable，GOT`0x100b1dfe0` = `_$sScMScAsMc` 一致性描述符) → 见证表。
- `1002b9f38`：`bl 0x100975008`（`$sScA15unownedExecutorScevgTj` = **`Actor.unownedExecutor` 见证 thunk**）→ `{x0,x1}` = 串行执行器 `{identity, witness}`，存 `[x22+0x188]/[x22+0x190]`。
- `1002b9f44..9f64`：`x0 = 0x1002b9f68`（**续体 1**）/ `x1 = 执行器 identity` / `x2 = 见证` → **`b 0x100977114` = `swift_task_switch`**（GOT `0x100b1e1d0` = `_swift_task_switch`，`r358_binds.json`）。
  ⇒ 该 `swift_task_switch` 的实参口径：**x0 = resume 函数、x1/x2 = 目标执行器 `SerialExecutorRef{identity, witness}`**（本链 3 处调用一致，见段 4）。

**段 3 `0x1002b9f68`（`MainActor` 上的续体 1 / 93 指令，尾 `b 0x1009750b0` = `Task.value.getter`）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b9f88..9f94` | `ldp x19,x20,[x22,#0x160]`/`ldp x25,x24,[x22,#0x150]`/`ldrb w26,[x22,#0x1bb]`/`ldp x21,x27,[x22,#0x118]` | 取回段 2 存的帧槽：`x19`=PendingTXTEdit 缓冲、`x25`=其 VWT、`x24`=其 Size、`x21`=box.pendingEdit 指针、`x27`=8B 捕获 |
| `1002b9f9c` | `bl 0x100975068` | `$sScP13userInitiatedScPvgZ` = **`TaskPriority.userInitiated`** |
| `1002b9fa4` | `bl 0x10097508c` | `x0 = #0` 进入的局部 thunk（`0x10097508c`，`r361_name.py` 记 local）→ 见 §四-1 待验证 |
| `1002b9fc0` | `blr x8`（`x8 = VWT[x0-8]+0x38`，`w1=0,w2=1`） | `storeEnumTagSinglePayload(buf, 0, 1)` → 写 `.some` 标签（对 `Optional<TaskPriority>`） |
| `1002b9fcc..9fd8` | `mov x0,x21; mov x1,x19; mov x2,x23; bl 0x100029670` | `0x100029670` = **initWithCopy(src,dst,md)**（thunk 内 `VWT+0x10`，`x0=src,x1=dst`，见 `10002967c..96a0`）→ 把 box 里的 `PendingTXTEdit` 拷进 task 缓冲 `x19` |
| `1002b9ff4..a004` | `x0=0x100b2b3c0` `x1=x24+9` `x2=alignMask|7` `bl 0x100976ca0` | `swift_allocObject` 分配**新闭包箱**（尺寸 = PendingTXTEdit Size + 8 + 1） |
| `1002ba014..a01c` | `mov x0,x19; mov x2,x23; bl 0x10002962c` | `0x10002962c` = **initializeWithTake**（`VWT+0x20`）→ 把 `PendingTXTEdit` 移进新箱子 |
| `1002ba020..a02c` | `str x27,[x8]` / `strb w9,[x8,#0x8]`（`w9 = w26 & 1`） | 新箱子尾部写 8B 捕获 + 1B 捕获（`& 1` ⇒ **该 1B 是 `Bool`**） |
| `1002ba030..a048` | `x3 = 0x100987cc0`（async function pointer 记录）/ `x2 = x20` / `x4 = x21`（新箱子）/ `bl 0x10005b26c` | **`swift_task_create` 包装**（20 B thunk）：发起子任务，实参 = (flags=0, priority=0, Task 元数据, AF 记录 `0x100987cc0`, 闭包上下文) |
| `1002ba054..a068` | `bl 0x100029a38`（`VWT+0x8` = **destroy**，`x0=x20`） | 释放 `MainActor.shared` 引用（`x20`） |
| `1002ba06c..a080` | `ldr x8,[GOT 0x100b1e028]` / `ldr w0,[x8,#0x4]` / `bl 0x1009770c0` | GOT`0x100b1e028` 绑定 = **`_$sScT5valuexvgTu`**（`Task.value.getter` 的 AF 记录）→ 按其 word1 尺寸 `swift_task_alloc` 出**第 3 个 async 上下文**（×`x20`） |
| `1002ba0a0..a0a8` | `x8 = 0x1002ba0dc` / `stp x22,x8,[x20]` | 新上下文头 = `{parent = 本函数上下文, resume = 0x1002ba0dc}`（**段 4**） |
| `1002ba0ac..a0bc` | `ldp x2,x0,[x22,#0x138]`/`ldr x4,[GOT 0x100b1d6a8 = _$ss5ErrorWS]`/`mov x1,x19`（Task 对象）/ `mov x22,x20` | 准备 `Task<(TextEditResult,[TextBlock])>.value` 尾调用的（间接返回缓冲 x0、元数据 x2、错误见证 x4） |
| `1002ba0d8` | `b 0x1009750b0` | `0x1009750b0` = **`$sScT5valuexvg` = `Task.value.getter`** → **`await task.value`** |

**段 4 `0x1002ba0dc`（`Task.value` 的 resume 垫片 / 25 指令）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ba0f0..a0fc` | `ldr x19,[x22]` / `ldr x0,[x19,#0x1a0]` / `ldr x22,[x22]` | async 上下文头 word0 = **父上下文**（段 3 的 x22）；`x22` 复原成父上下文 |
| `1002ba104` | `str x20,[x19,#0x1b0]` | 把 `x20` 存进父上下文帧槽 **0x1b0**（后续 `0x1002ba164` 取回） |
| `1002ba108` / `1002ba110` | `bl 0x1009770d8`（`swift_task_dealloc`）/ `bl 0x100977030`（`swift_release`） | 释放 `[x19+0x1a0]` 上下文与 `[x19+0x198]`（Task 对象） |
| `1002ba114` | `ldp x1,x2,[x19,#0x188]` | 取回段 2 存的 `MainActor` 执行器 `{identity, witness}` |
| `1002ba118..a12c` | `cbz x20,0x1002ba128` → `x0 = 0x1002ba81c`（非 0）/ `x0 = 0x1002ba140`（0） | 按 `x20` 是否为 0 选**两条续体之一** |
| `1002ba13c` | `b 0x100977114` | `swift_task_switch(resume = 选中的续体, 执行器)` |

**段 5 `0x1002ba140`（`x20 == 0` 分支 / 439 指令）— 写 State + 调 `onEditResult` 的落点**

帧槽对照（段 2 写入）：`[x22+0x138]`=元组 `(TextEditResult,[TextBlock])` 元数据、`[x22+0x140]`=其结果缓冲、`[x22+0x170]/[0x178]`=`TextEditResult` 元数据/缓冲、`[x22+0x128]/[0x130]`=两块 `Optional<Book>` 缓冲、`[x22+0x110]`=box.self 指针、`[x22+0x118]`=box.pendingEdit 指针。

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ba164..a168` | `ldr x8,[x22,#0x1b0]` / `str x8,[sp,#0x8]` | 取段 4 存下的 `x20`（`Task` 结果/任务句柄） |
| `1002ba16c..a178` | `ldp x24,x0,[x22,#0x178]` / `ldp x19,x20,[x22,#0x138]` / `ldp x25,x23,[x22,#0x128]` / `ldr x28,[x22,#0x110]` | 取回各缓冲与 `box.self` 指针（`x28`）；`x0 = MainActor.shared` 交给 `1002ba17c bl 0x100977030`（`swift_release`） |
| `1002ba180..a184` | `ldrsw x8,[x19,#0x30]` / `ldr x21,[x20,x8]` | `x19` = 元组元数据，`+0x30` 是元组第 2 元素偏移 → **`x21 = result.1 = [TextBlock]`** |
| `1002ba188..a198` | `x2 = 0x1001d9efc`；`x0 = x20`（元组缓冲）、`x1 = x24`、`bl 0x10002962c` | **initializeWithTake(src=元组缓冲, dst=TextEditResult 缓冲)** → 把 `TextEditResult` 从元组里移出 |
| `1002ba19c..a1ac` | `x2 = 0x1001bf3b0`（**`Book` 访问器**，desc `0x1009d8f2c`）；`x0 = x24`、`x1 = x23`、`bl 0x100029670` | initWithCopy(src = `&result`（`book` 是 `TextEditResult` 的第 0 字段）、dst = `Optional<Book>` 缓冲) |
| `1002ba1b0..a1d0` | `bl 0x1001bf3b0` → `VWT+0x38`；`x0=x23, w1=0, w2=1, blr x8` | `Optional<Book>` 的 **`storeEnumTagSinglePayload(tag=0, numEmptyCases=1)` = `.some`** |
| `1002ba1d4..a1e0` | `bl 0x1002acb1c` / `ldrsw x20,[x0,#0x44]` | `BookTextSearchView` FOV：`(0x44-0x10)/4 = 13` → **`_workingBook: State<Book?>`** |
| `1002ba208..a228` | `x0=0x100b7cac0, x1=0x10097ed10`（`<State>y<Book>SgG`）→ `bl 0x1000260c8`；`add x20,x28,x20`；`mov x0,x25`；**`bl 0x1009740f0`** | **`State.wrappedValue.setter(self = box.self+0x44 = &self._workingBook, newValue = x25（`Optional<Book>.some(result.book)`）, md = State<Book?>`)** ⇒ **`self._workingBook = result.book`** |
| `1002ba1f4..a204` | `x0=x23, x1=x25, x2=0x100b6e650, x3=0x10097e4f0, bl 0x100029c5c` | initWithCopy 把刚建好的 `Optional<Book>` 从 `x23` 拷到 `x25`（setter 实参用） |
| `1002ba22c..a238` | `x0=x23, x1=0x100b6e650, x2=0x10097e4f0, bl 0x100029a38` | destroy 临时 `Optional<Book>` |
| `1002ba23c..a240` | `ldrsw x8,[x27,#0x48]`（`x27`=`BookTextSearchView` md）→ `(0x48-0x10)/4 = 14`；`ldr q0,[x28,x8]` | **`_workingTextBlocks: State<[TextBlock]?>`**，16B = 8B `Value` + 8B `_location` |
| `1002ba248..a250` | `str q0,[x23,#0xb0]!`（`x23 = x22+0xb0`）/ `str x21,[x20,#0x48]!`（`x20 = x22+0xf8`） | 把 State 拷到帧温度槽，再把 `result.1 = [TextBlock]` 写进 `newValue` 槽 |
| `1002ba254..a274` | `x0=0x100b787d8, x1=0x100987c40`（`<State>ySay<TextBlock>GSgG`）→ md；`x1=md; x0=x20(newValue); x20=x23(State self); bl 0x1009740f0` | **`self._workingTextBlocks = result.1`** |
| `1002ba278..a28c` | `ldrsw x8,[x27,#0x2c]`（`(0x2c-0x10)/4 = 7` → **`onEditResult: (TextEditResult) -> Void`**）；`add x8,x28,x8`；`ldp x9,x20,[x8]`；`mov x0,x24`；**`blr x9`** | **调 `onEditResult(result)`**（`x9` = 函数指针、`x20` = 闭包上下文、`x0` = `TextEditResult`（间接）） |
| `1002ba290` | `cbz x21, 0x1002ba45c` | `x21` = 段 4 存的 `x20`（`Task` 句柄）：为 0 走**正常收尾** `0x1002ba45c`，非 0 走**错误/二次处理分支** `0x1002ba294` |
| `1002ba29c..a2cc` | `bl 0x100249cf8` / `bl swift_allocError` / `mov w8,#4; strb w8,[x1]` / `bl swift_willThrow`(`0x10097721c`) | 非 0 分支：构造并抛出错误（tag 字节 = 4） |
| `1002ba45c..a488` | `ldp x9,x8,[x22,#0x170]`（`TextEditResult` md/缓冲）/ `ldr x10,[x22,#0x148]`（`PendingTXTEdit` md）/ `ldp x26,x11,[x22,#0x110]` / `ldrsw x10,[x10,#0x1c]`（`(0x1c-0x10)/4 = 3` → `PendingTXTEdit.replacement: String`）/ `ldp x11,x10,[x10]` + smol-String 判别（`ubfx x12,x10,#56,#4`/`and x11,#0xffffffffffff`/`tst #0x2000000000000000`/`csel`）→ `x19 = replacement.count` | 正常收尾：先取 `PendingTXTEdit.replacement.count` 与 `TextEditResult` 字段 #1（`ldrsw x9,[x9,#0x14]` → `(0x14-0x10)/4 = 1`；`ldr x21,[x8,x9]`） |
| `1002ba48c..a4a8` | `bl 0x1000260c8` → `mov w1,#0x48; mov w2,#7; bl 0x100976ca0`（`swift_allocObject`） | 分配 0x48 B 闭包箱，`str q0,[x0,#0x10]`、`stp x9,x10,[x0,#0x38]`、`str x21,[x0,#0x20]`，再按 `cmp x21,#1` / `cmp x19,#0` 做 smol-String 的指针选择 → 造出一条消息字符串 |

**段 6 `0x1002ba81c`（`x20 != 0` 分支 / 198 指令）**：4 处 `State.wrappedValue.setter`（`0x1002ba9c8`/`0x1002baa7c`/`0x1002baae0` 及前置 1 处）——见 §2-1 附注与 §四-2。

**补证30 §四-3 的结论更新**：上表把 `TextEditResult` 的去向钉死为 3 个落点（`_workingBook` / `_workingTextBlocks` / `onEditResult`），**不再有第二个 State 写点**（段 5 的 6 个 `bl 0x1009740f0` 中，`0x1002ba228`、`0x1002ba274` 是这两处，其余 4 处在错误/消息分支，见下条）。

### 2-2 `0x1002b87d4` 全文（fn `0x1002b87d4..0x1002b8bd8`，0x404 B，257 指令；dump = `r380b_f_87d4.txt`）

**它读的 State（`md+0x10+4i`，`md` 由 `bl 0x1002acb1c` 取，`0x1002b888c`）**

| 地址 | 指令原文 | 字段序号 | 名称 |
|---|---|---|---|
| `1002b8898` | `ldrsw x25, [x0, #0x44]` → `0x1002b88b8 bl 0x1009740e4`（`State.wrappedValue.getter`） | (0x44−0x10)/4 = **13** | **`_workingBook: State<Book?>`** |
| `1002b8944` | `ldrsw x8, [x21, #0x48]` → `0x1002b896c bl 0x1009740e4` | (0x48−0x10)/4 = **14** | **`_workingTextBlocks: State<[TextBlock]?>`** |
| `1002b897c` | `ldrsw x9, [x21, #0x14]`（不经 State 访问器） | (0x14−0x10)/4 = **1** | `textBlocks: [TextBlock]`（非 State 普通字段） |

⇒ 该函数**同时读 `_workingBook` 与 `_workingTextBlocks` 两个 State**，并与普通字段 `textBlocks` 对照。**它不写任何 State**（全函数 0 个 `bl 0x1009740f0`，见 `r380b_f_87d4.txt` 全文：只有 2 处 getter 调用）。

**`x25` 的真正来源（更正补证30 §四-2 的「x25 = Optional<TaskPriority>」措辞）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b89bc` | `bl 0x1009770c0`（`swift_task_alloc`）+ `1002b89c0 mov x25, x0` | **`x25` = 刚分配的 task 局部缓冲**（不是优先级值本身） |
| `1002b89c8` | `bl 0x100975068` | `$sScP13userInitiatedScPvgZ` = **`TaskPriority.userInitiated`** |
| `1002b89d0` | `bl 0x10097508c` | 局部 thunk（与 §2-1 段 3 的 `0x1002b9fa4` 同一个），把优先级/`Optional<TaskPriority>` 写入上述缓冲 |
| `1002b89f4` | `bl 0x1009770c0` | 再分配一个 task 局部缓冲（闭包上下文用） |

⇒ 口径修正：`x25` = **装着 `Optional<TaskPriority>` 的 task 局部缓冲指针**；`TaskPriority` 值来自 `TaskPriority.userInitiated`（显式立即数语义：16 进制的 `w0` 由该 getter 返回）。

**x0/x1 传 0/0 的那次调用**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b8a4c` | `bl 0x100976ca0`（`swift_allocObject`） | 分配闭包箱（第 3 个参数是 align，此前 `1002b8a88 adrp x3,0x100987000` 取 AF 记录） |
| `1002b8a7c` / `1002b8a84` | `bl 0x1009770d8`（`swift_task_dealloc`）/ `bl 0x100976d18`（`swift_bridgeObjectRetain`） | 释放上一步的局部缓冲、把捕获的 String 加引用 |
| `1002b8a90` / `1002b8a94` | `mov x0,#0x0` / `mov x1,#0x0` | **两个实参都传空串（swift 小字符串的 (w0,w1) = (0,0) 即 `String("")`）** |
| `1002b8aa0` | `bl 0x10020dd28` | **唯一调用点**（全二进制仅此 1 处，补证30 §2-1 表 #7 同结论）；被调者内部 `0x10020de70 bl 0x100974b34` = `String.utf8CString.getter`，把 `(x0,x1)` 当 `String` 用 |
| `1002b8ad0` | `bl 0x100975050`（`MainActor.shared`） | 之后 `1002b8b90 bl 0x100975008`（`Actor.unownedExecutor`）⇒ 又是一次 MainActor 执行器 hop，与 §2-1 段 2/3 同型 |

**段内其余调用（`r369_blprof.py 1002b87d4` 复核要点）**：`0x1002b87f8 bl 0x1009750d4`（`$sScT...` 系列 `Task.cancel`/`Task` 相关 stub，`1002b8804 bl 0x100977030` = `swift_release`）、`0x1002b8850/0x1002b8880/0x1002b8910` 全为 `swift_task_alloc` + 类型解析（`0x10097e4f0` = `Optional<Book>`）。

**语义结论（强推断，依据 = 上表 + 被调符号）**：`0x1002b87d4` 是 **「提交编辑」型异步发起体**：读 `_workingBook` / `_workingTextBlocks`（编辑预览的两份工作副本），用 `TaskPriority.userInitiated` 建子任务（`0x10020dd28` = `swift_task_create` 二次包装，`Task.Success = [BookTextSearchResult]` 见补证30），传给任务的 `String` 实参是**空串 0/0**，随后 hop 回 MainActor。它**不是**搜索入口（不含 `0x1002b5c40` 调用），也**不写 State**——写 State 的是它的续体（§2-1 段 5）。

### 2-3 `0x10020dd28` 的两个闭包上下文元数据 `0x100b29070` / `0x100b29098`

**源码字段定义（`/tmp/rt_dl/ABIMetadata.h:1212-1226`，原文）**
```c
template <typename Runtime>
struct TargetHeapLocalVariableMetadata : public TargetHeapMetadata<Runtime> {
  using StoredPointer = typename Runtime::StoredPointer;
  uint32_t OffsetToFirstCapture;
  TargetPointer<Runtime, const char> CaptureDescription;
  ... classof: metadata->getKind() == MetadataKind::HeapLocalVariable
};
using HeapLocalVariableMetadata = TargetHeapLocalVariableMetadata<InProcess>;
```
⇒ 内存布局：`+0x00 u64 Kind`（`MetadataKind::HeapLocalVariable` = **0x400**）/ `+0x08 u32 OffsetToFirstCapture`（+4B 填充）/ `+0x10 u64 CaptureDescription`。

**字节原文（`r380b` 直读，每对象步长 0x28，同族连续 4 个：`0x100b29048 / 0x100b29070 / 0x100b29098 / 0x100b290c0`）**

| 地址 | +0x00 Kind | +0x08 OffsetToFirstCapture | +0x10 CaptureDescription | +0x18 | +0x20 |
|---|---|---|---|---|---|
| `0x100b29070` | `00000400 00000000` = **0x400** | `00000010` = **0x10** | `00abf8f4 00100000` = chained-fixup rebase → **0x100abf8f4** | `0024d7f4 00400000`（fixup rebase → 0x10024d7f4，**4 B 函数 = 空 `ret`**） | 0 |
| `0x100b29098` | `00000400 00000000` = **0x400** | `00000010` = **0x10** | `00abf904 00100000` → **0x100abf904** | `0024d140 00400000`（fixup rebase → 0x10024d140，11 指令函数） | 0 |

- 两对象的 `CaptureDescription` 目标字节实测都是 `01`（`0x100abf8f4`/`0x100abf904` 处首字节 0x01，非 C 字符串）⇒ Swift 6 的**捕获描述记录**（kind 字节 = 0x01），不是可读名。
- 引用点复核：`0x100b29070` 由 `0x10020df18 add` 物化、`0x100b29098` 由 `0x10020de7c add` 物化，两者都在 `0x10020dd28` 内（`r371_who.py`）；同族 `0x100b29048` 由 `0x10020d4d8` 物化（在 `0x10020d384` 内，属另一处 `swift_allocObject`）。
- **`OffsetToFirstCapture = 0x10` 与补证30 §一-2 的结论互为印证**：`0x10020dd28` 用 `swift_allocObject(md, size, align)` 分配的新对象里 `+0x10` = AF 记录、`+0x18` = 原闭包上下文 ⇒ 正是「首个捕获槽 = +0x10」。
- **捕获槽数量/类型反推**：`0x10020dd28` 只往 `+0x10`/`+0x18` 写两个 8 字节槽（AF 记录指针 + 闭包上下文指针），对象尺寸 = `0x10 头 + 0x10 捕获 = 0x20`（尺寸由该函数 `0x10020de60` 附近的 `mov w1,#0x20`（第 2 实参 size）给出，见 §四-3 待补）⇒ **2 个捕获槽，类型均为 8 字节不透明指针**；元数据本身**不携带**捕获类型信息（`CaptureDescription` 只到 kind 字节 0x01 一层）。
- `+0x18` 的两个 rebase 目标（`0x10024d7f4` = 1 指令空函数、`0x10024d140` = 11 指令）**不在 `TargetHeapLocalVariableMetadata` 的字段表内** ⇒ 判为**邻接数据**（同族对象的附加表项），非元数据字段；**未证实**（§四-4）。

### 2-4 w2=0 / w2=1 触发路径对照（`0x1002b5c40` 的两个调用者）

**A. `0x1002b0c20`（fn `0x1002b0c20..0x1002b1334`，453 指令）→ `0x1002b1158 bl 0x1002b5c40`，`w2 = 0`**

`r369_blprof.py 1002b0c20` 的被调符号表给出定性：
`_$s10Foundation4UUIDVMa`（`0x1002b0c44`）、`CharacterSet.whitespacesAndNewlines`（`0x1002b0ddc`）、`_$sSy10FoundationE18trimmingCharacters2inSSAA12CharacterSetV_tF`（`0x1002b0df8`，**trim 空白**）、5× `State.wrappedValue.getter`、2× `State.wrappedValue.setter`、`swift_getKeyPath` + `Observation.Registrar.access/withMutation`、`_stringCompareWithSmolCheck`。

字段槽（`r380b_f_b0c20.txt`）：

| 地址 | 指令原文 | 字段 | 解释 |
|---|---|---|---|
| `1002b0e34` | `ldrsw x19, [x27, #0x58]` → `1002b0e5c bl 0x1009740e4` | (0x58−0x10)/4 = **18** → `_appliedInitialQueryID: State<UUID?>` | 读「已应用的初始查询 ID」 |
| `1002b0e64` | `ldrsw x9, [x27, #0x24]` | **5** → `initialQueryID: UUID` | 与上者比较（`UUID` 元数据在 `1002b0c44` 取） |
| `1002b0dbc` | `ldrsw x8, [x0, #0x20]` | **4** → `initialQuery: String` | 取出入参查询 → `trimmingCharacters(in: .whitespacesAndNewlines)` |
| `1002b1088` / `1002b1228` | `ldrsw x8, [x28, #0x38]` → getter | **10** → `_inputDraft: State<BookSearchInputDraft>` | 读/写输入草稿 |
| `1002b1108` | `ldrsw x8, [x28, #0x3c]` | **11** → `_queryIsEmpty: State<Bool>` | `1002b1110 ldrb w9,[x8]` + `1002b1120 sturb wzr,[x29,#-0x70]` + `1002b1144 bl 0x1009740f0`（md = `0x10097be70` → `State<Bool>`）⇒ **写 `_queryIsEmpty = false`** |
| `1002b1148..1158` | `mov x0,x27; mov x1,x26; mov w2,#0x0; mov x20,x25; bl 0x1002b5c40` | — | **`search(query, draft, userSubmitted: false)`**，紧接 `1002b115c b 0x1002b130c`（函数收尾） |

⇒ **A 是「initialQuery 自动注入」路径**（不是按钮、不是回车）：判据 = 它先比 `_appliedInitialQueryID` vs `initialQueryID`、trim `initialQuery`、写 `_inputDraft` + `_queryIsEmpty=false`，再以 `userSubmitted=false` 调搜索入口。对应 SwiftUI 侧 `.task(id:)` / `.onAppear` 类「首次进入自动填词并预搜索」。**（该函数自身是谁的闭包/回调 = 未证实，见 §四-5。）**

**B. `0x1002ba140`（§2-1 段 5，编辑任务续体）→ `0x1002ba6c0 bl 0x1002b5c40`，`w2 = 1`**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ba5fc` | `bl 0x1009740e4`（getter，md `0x10097be70` = `State<Bool>`，`1002ba5f8 add x8,x20,#0xea`） | 读一个 `State<Bool>` 到 `w8` |
| `1002ba604` / `1002ba60c` | `cmp w8, #0x1` / `b.ne 0x1002ba6cc` | **门控：该 Bool 必须为 true 才继续** |
| `1002ba610` | `ldr x21, [x22, #0x110]` | 取 `box.self`（闭包捕获的 `BookTextSearchView`） |
| `1002ba614..620` | `ldrsw x8,[x28,#0x38]` → `ldp x9,x8,[x8]` → `stp x9,x8,[x22,#0xe0]` | 读字段 10 `_inputDraft` 的 16B 值（`State<BookSearchInputDraft>`） |
| `1002ba624..640` | md `0x100987bf0` → `State<BookSearchInputDraft>`；`add x8,x23,#0x50` / `add x20,x23,#0x30` / `bl 0x1009740e4` | 从草稿里取 query（getter） |
| `1002ba648..690` | `bl 0x100976e98`（`swift_getKeyPath`）、`bl 0x100026200`（lazyWitnessTable，conf `0x100986ed0`）、`bl 0x100972b48`（`Observation.Registrar.access`） | 走 `@Observable` 访问路径取查询串 |
| `1002ba69c..a6c0` | `ldp x20,x23,[x24,#0x10]` / `bl 0x100976d18`（retain）/ `bl 0x100977030`（release）/ `mov x0,x20; mov x1,x23; mov w2,#0x1; bl 0x1002b5c40` | **`search(query, ?, userSubmitted: true)`** |
| `1002ba6c4` | `mov x0,x23; bl 0x100976d00`（`swift_bridgeObjectRelease`） | 释放 query 串 |

⇒ **B 是「编辑应用完成后自动重搜」路径**：它在 `await task.value` 返回后的续体里（§2-1 段 5，`onEditResult(result)` 之后），由一个 `State<Bool>` 门控（**强推断 = `_searchViewIsVisible`（字段 24）或 `_isApplyingEdit`（字段 23）**——两者都是 Bool State；判定依据：该 Bool 的地址不在 `box.self` 上而是在帧温度槽 `x20+0xea`，故**未证实**，见 §四-6），门控为真时取当前输入草稿的 query，再以 `userSubmitted=true` 调搜索入口。⇒ 与 A 的差别：**A = 初始查询注入（false），B = 编辑结算后重搜（true）**；两者都**不是**键盘回车/搜索按钮（回车/按钮路径见补证30 §2-4 的第三调用点 `0x1002b6c20`，在 `0x1002b6b54` 内）。

## 三、更正

1. **更正 补证30 §四-2 的措辞「x25（Optional<TaskPriority>）」**：`x25` 在 `0x1002b87d4` 里是 `0x1002b89bc bl 0x1009770c0`（`swift_task_alloc`）刚分配出的 **task 局部缓冲指针**（`0x1002b89c0 mov x25, x0`），`Optional<TaskPriority>` 是**写在该缓冲里**的内容（源 = `TaskPriority.userInitiated`，`0x1002b89c8 bl 0x100975068`）。见 §2-2。
2. **更正 补证30 §六-1 的待读项为已闭合**：`0x1002c44e0 → 0x1002b9dec → 0x1002b9f68 → 0x1002ba0dc → {0x1002ba140 | 0x1002ba81c}` 全链已读通；`TextEditResult` 的去向 = **`_workingBook`（0x1002ba228）、`_workingTextBlocks`（0x1002ba274）、`onEditResult(result)`（0x1002ba28c）**三处，无第四处。
3. **更正 补证30 §2-3（`swift_task_switch` 实参口径）**：本链 3 处 `b 0x100977114`（`0x1002b9f64` / `0x1002ba13c`）实测 — **x0 = resume 函数、x1/x2 = `SerialExecutorRef{identity, witness}`**（`0x1002b9f30 mov x1,x0`(lazyWitnessTable 结果)、`0x1002b9f40 mov x2,x1`(unownedExecutor 第 2 字)、`0x1002b9f50 mov x1,x8`），不是「x1 = context、x2 = flags」。⇒ `swift_task_switch` 在本镜像的用法是「按执行器 hop」。
4. **更正「`0x1002ba0dc` 是普通函数」的说法（补证30 未提及，本轮首读）**：它是 `await task.value` 的 **resume 垫片**——`0x1002ba0f0 ldr x19,[x22]` 取上下文头 word0（父上下文）、`0x1002ba0fc ldr x22,[x22]` 复原 `swiftasync`、`0x1002ba13c b 0x100977114` 再 hop。
5. **更正 补证30 §2-4 表格的「三个调用点」命名**：`0x1002b1158` 的 `w2=0` 调用者应记为 **initialQuery 自动注入路径**（`_appliedInitialQueryID` vs `initialQueryID` 门控），`0x1002ba6c0` 的 `w2=1` 调用者应记为 **编辑任务完成后续体里的重搜**，`0x1002b6c20` 的 `w2=1` 才是用户提交（`onEdit` 尾段，补证25 §2）。见 §2-4。

## 四、未证实

1. **`0x10097508c` 的精确定义**（`r361_name.py` 记 `local`，无绑定名）：本链两处调用（`0x1002b9fa4`、`0x1002b89d0`）都是「紧跟 `TaskPriority` 相关调用之后、`x0 = #0` 进入」的小 thunk。**强推断**= `Optional<TaskPriority>` 的 `init`/`some` 包装（与 `0x100975068` = `TaskPriority.userInitiated` 成对出现）；**未验证**（需读 `0x10097508c` 所在 `__stubs` 槽的 GOT 绑定名或 thunk 本体）。
2. **段 6 `0x1002ba81c`（`x20 != 0` 分支，198 指令）的语义未逐条读**：已知它含 4 处 `State.wrappedValue.setter`（`0x1002ba9c8` / `0x1002baa7c` / `0x1002baae0` 及前置 1 处），`r380b_states.py` 可一键列上下文；本轮时间不足，未定出这 4 处字段归属。
3. **`0x10020dd28` 传给 `swift_allocObject` 的 size 立即数未逐字确认**：本报告按「捕获槽 = +0x10/+0x18 两个 8B」推得 `size = 0x20`；**未**从指令读回（`0x10020de60` 附近）。
4. **两个元数据对象 `+0x18` 的 rebase 目标（`0x10024d7f4` 空函数 / `0x10024d140` 11 指令）的用途**：不在 `TargetHeapLocalVariableMetadata` 字段表内，判为邻接表项；**未证实**。
5. **`0x1002b0c20` 的调用者（谁触发它）未查**：本轮只做函数内取证（`r371_who.py 1002b0c20` 未跑）。
6. **`0x1002ba140` 里 `0x1002ba5fc` 门控的 `State<Bool>` 具体字段未定**：其地址为帧温度槽 `x20+0xea`（非 `box.self+offset`），无法用 FOV 直读，只能由后续写点回溯。
7. **`0x1002b87d4` 的语义「提交编辑」属强推断**：依据是「读 `_workingBook`/`_workingTextBlocks` + `TaskPriority.userInitiated` + `0x10020dd28` 的 `Task.Success=[BookTextSearchResult]`」，无字符串/符号直证。

## 五、脚本清单（均在 `/tmp/txtr/`，前缀 `r380b_`）

| 脚本 / 产物 | 作用 | 关键输出 |
|---|---|---|
| `r380b_fn.py <va>...` | 用 `r176_fstarts.json` 打印地址所属函数区间/大小/指令数 | 6 段 resume 全部是独立函数起点 |
| `r380b_states.py <dumpfile> [--n N]` | 在 dump 文本里定位 `State` 四个访问器调用点（GOT 名 → 语义），回看 N 条指令上下文并过滤噪声 | §2-1 段 5 的 6 处 setter / 2 处 getter 上下文 |
| `r380b_f_87d4.txt` | `0x1002b87d4..0x1002b8bd8` 全量 dump（257 行） | §2-2 |
| `r380b_c_ba140.txt` | `0x1002ba140..0x1002ba81c` dump（439 行） | §2-1 段 5、§2-4 B |
| `r380b_c_ba81c.txt` | `0x1002ba81c..0x1002bab34` dump（198 行） | §四-2 |
| `r380b_f_b0c20.txt` | `0x1002b0c20..0x1002b1334` dump（453 行） | §2-4 A |
| 复用 | `r326_dump.py`（区间 dump）、`r367_typeref.py`（typeref 解码）、`r361_name.py`（stub → mangled）、`r369_blprof.py`（bl 目标 + 语义摘要）、`r371_who.py`（引用点）、`r375_g.py`（函数 → 描述符）、`r255_layout.py`（字段表）、`r358_binds.json`（GOT → 导入符号） | — |

复现命令：

```sh
cd /tmp/txtr
python3 r380b_fn.py 1002c44e0 1002b9dec 1002b9f68 1002ba0dc 1002ba140 1002ba81c
python3 r326_dump.py 1002c44e0 1002c45b8
python3 r326_dump.py 1002b9dec 1002ba140
python3 r326_dump.py 1002ba140 1002ba81c > r380b_c_ba140.txt
python3 r380b_states.py r380b_c_ba140.txt --n 14
python3 r361_name.py 100977114 1009770c0 100975008 100975050 10097505c 100975068 10097508c 1009750b0 100976ca0 100977030 1009770d8 100976e98 100972b48 100976d18 100976d00
python3 r367_typeref.py 10097e4f0 100987cb0 100987c40 10097ed10 10097db80 100987bf0 10097be70 10097b470
python3 r367_typeref.py 10097e4f0 | head -3   # Optional<Book>
python3 r255_layout.py 1009da400            # BookTextSearchView 25 字段
python3 r371_who.py 100b29070 100b29098 100b29048
python3 r369_blprof.py 1002b0c20
python3 r326_dump.py 1002ba5e0 1002ba700     # §2-4 B
python3 r326_dump.py 1002b1060 1002b1180     # §2-4 A
```

（`/tmp/rt_dl/ABIMetadata.h:1212-1226` 为 `TargetHeapLocalVariableMetadata` 字段定义来源。）

