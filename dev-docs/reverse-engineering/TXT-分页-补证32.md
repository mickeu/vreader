# 静页阅读反汇编取证 · TXT 分页 补证32

（第 383 轮，脚本前缀 `r383c_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证31.md` §四 未证实 1–7。二进制 `Payload/txt-reader.app/txt-reader`，vaddr = 0x100000000 + fileoff；函数边界只取 `r176_fstarts.json`；全量反汇编 `/tmp/txtr/full.asm`。）

## 一、结论汇总

| 补证31 §四 编号 | 本轮结论 |
|---|---|
| 1 `0x10097508c` 定义 | **闭合**：`__stubs` 桩 → **`$sScPMa` = `_Concurrency.TaskPriority` 元数据访问器**（GOT `0x100b1e000`）。两处调用（`0x1002b9fa4` / `0x1002b89d0`）都是「`userInitiated` 取值 → 取 md→VWT`+0x38` storeEnumTagSinglePayload(buf, w1=0, w2=1) ⇒ `.some`」⇒ **`.some(TaskPriority.userInitiated)` 的 Optional 注入**（§2-1） |
| 2 段 6 `0x1002ba81c` + 4 处 setter | **闭合**：段6 = **`await task.value` 抛错时的 catch 续体（错误收尾）**。判据 = `swift_dynamicCast(源=any Error, 目标=BookStore.TXTEditError)` + 三选一双语文案写 **字段 16 `_editMessage: State<String?>`**，收尾统一写 **字段 23 `_isApplyingEdit = false`** 并 dealloc 6 个 task 缓冲。setter 调用点实测 **3 处**（`0x1002ba9c8` / `0x1002baa7c` / `0x1002baae0`，不是 4 处）（§2-2） |
| 3 `0x10020dd28` size + 两个 `+0x18` | **闭合**：`0x10020de84 mov w1,#0x20` ⇒ **size = 0x20**（`w2=7` alignMask）。`+0x18` 不是本元数据字段，而是**相邻堆元数据块的 dtorFn 槽**：`0x10024d7f4` = 本函数所用元数据 `0x100b29098` 的析构函数；`0x10024d140` = 另一块 `0x100b290c0`（fn `0x100223d3c` 用）的析构函数（§2-3） |
| 4/5/6/7 `0x1002b0c20` 调用者 / `0x1002ba5fc` 门控 / `0x1002b87d4` 语义 | **闭合**：`0x1002b0c20` 仅 2 个调用者 —— `0x1002b0bc0`（fn `0x1002b0b54`：置 `_searchViewIsVisible=true` + 调它 + 置 `_searchFocused=true`）与 `0x1002c26d8`（fn `0x1002c26b0` = View body `0x1002ada84` 里 `.onChange(of:initial:)` 的闭包，`0x100973f64` stub）。`0x1002ba5fc` 门控 = **字段 24 `_searchViewIsVisible: State<Bool> == true`**（`0x1002ba5c8 ldrsw x8,[x27,#0x70]`）。`0x1002b87d4` = 调 `0x10020dd28`（子任务发射器）+ `Task.isCancelled` + `withTaskCancellationHandler` ⇒ 「提交编辑（发起可取消子任务）」由强推断升为**指令级实证**（§2-4） |
| 未证实余项 | 3 条（`0x1002b0b54` 触发者、`0x1002b8738` 发起者、段5 错误副本可达性）→ §四 |

## 二、逐条证据

### 2-1 补证31 §四-1：`0x10097508c` = `$sScPMa`（TaskPriority 元数据访问器），闭合

**（a）thunk 本体（`r326_dump.py 100974ff0 100975140`，84 行 = 84 指令）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `10097508c` | `adrp x16, 0x100b1e000` | 页基 |
| `100975090` | `ldr x16, [x16]` | 槽 `0x100b1e000` |
| `100975094` | `br x16` | `__stubs` 标准 12B 条 |

**（b）名字**：`r368_stubmap.json`：`0x10097508c → ['_$sScPMa', '0x100b1e000']`；`r358_binds.json[0x100b1e000] = ['_$sScPMa', 0]`。mangled：`Sc` = `_Concurrency`、`P` = `TaskPriority`、`Ma` = type metadata accessor。同族槽位：`0x100975068→_$sScP13userInitiatedScPvgZ`、`0x100975074→_$sScP7utilityScPvgZ`、`0x100975080→_$sScP8rawValues5UInt8Vvg`（`rawValue: UInt8`）。

**（c）调用点 1 `0x1002b9fa4`（段3 `0x1002b9f68` 内）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b9f88` | `ldp x19, x20, [x22, #0x160]` | `x20` = 帧槽 `0x168` = 段2 配出的 **`Optional<TaskPriority>` 缓冲**（typeref `0x10097b470`） |
| `1002b9f98` | `mov x8, x20` | getter 间接返回缓冲 = 载荷首址 |
| `1002b9f9c` | `bl 0x100975068` | `TaskPriority.userInitiated.getter` 写 1B 载荷 |
| `1002b9fa0` | `mov x0, #0x0` | 元数据访问器实参 0 |
| `1002b9fa4` | `bl 0x10097508c` | **`$sScPMa`** → `x0 = TaskPriority 元数据` |
| `1002b9fa8..9fb0` | `mov x3,x0` / `ldur x8,[x0,#-0x8]` / `ldr x8,[x8,#0x38]` | `md[-8]`=VWT，`VWT+0x38` = **storeEnumTagSinglePayload** |
| `1002b9fb4..9fc0` | `mov x0,x20` / `mov w1,#0x0` / `mov w2,#0x1` / `blr x8` | `storeEnumTagSinglePayload(缓冲, whichCase=0, numEmptyCases=1)` |

语义：`whichCase=0` = 有载荷 case、`numEmptyCases=1` = 恰一个空 case（`nil`）⇒ **写 `.some` 标签**。对应 IRGen `storeFixedTypeEnumTagSinglePayload`（`/tmp/irgen_dl/GenType.cpp:780-856`：`whichCase<=numExtraInhabitants && whichCase==0` ⇒ 只清零 tag 位 = 载荷 case）。源码形态 = `Optional<TaskPriority>.some(.userInitiated)`。

**（d）调用点 2 `0x1002b89d0`（`0x1002b87d4` 内，同型）**：`1002b89bc bl swift_task_alloc` → `1002b89c0 mov x25,x0` / `1002b89c8 bl 0x100975068` / `1002b89cc mov x0,#0` / `1002b89d0 bl 0x10097508c` / `1002b89d8..89dc ldur x8,[x0,#-8]; ldr x8,[x8,#0x38]` / `1002b89e0..89ec x0=x25, w1=0, w2=1, blr x8` ⇒ 与 (c) 逐条同型。

### 2-2 段 6 `0x1002ba81c`（198 指令，`0x1002ba81c..0x1002bab34`）= 错误续体

**入口性质**：async 续体函数（末尾 `1002bab14 ldr x0,[x22,#0x8]` + `1002bab30 br x0`）。由段4 `0x1002ba0dc` 分派：`1002ba118 cbz x20, 0x1002ba128`（x20 = Task.value 的错误）→ 成功取 `#0x140`（段5）、错误取 `#0x81c`（段6）；`1002ba104 str x20, [x19, #0x1b0]`。`r371_who` 实测 `0x1002ba81c`/`0x1002ba140` 的唯一代码引用点即 `0x1002ba11c..0x1002ba12c`。

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ba84c..850` | `ldr x0,[x22,#0x180]` / `bl 0x100977030`(`swift_release`) | 释放段2 存的 `MainActor.shared` 引用（槽 0x180） |
| `1002ba854` | `ldr x21,[x22,#0x1b0]` | 取错误对象（段4 存入） |
| `1002ba858..85c` | `mov x19,x22` / `str x21,[x19,#0xf0]!` | `x19 = x22+0xf0`；错误放入 cast 源槽 0xf0 |
| `1002ba860` | `ldr x20,[x19,#0xb8]` | `x20 = [x22+0x1a8]` = **`any Error` 元数据**（写点 `1002ba084..9c`：`0x1000260c8(0x100b6d570, 0x10097a2c0)`；`r367_typeref 10097a2c0` → `$ss5Error_p`） |
| `1002ba868` | `bl 0x100976e20`(`swift_errorRetain`) | retain |
| `1002ba86c..870` | `adrp x3,0x100b28000; add x3,x3,#0x930` | x3 = **`0x100b28930`** = **`BookStore.TXTEditError` 枚举元数据**（`r374_fields 1009d9ad8`：flags 0x52 kind=Enum、Parent `BookStore`、Name "TXTEditError"、5 case：noMatch / staleVersion / invalidSource / unsupportedEncoding / recoveryPending，各带 `STR` 载荷） |
| `1002ba874..884` | `add x0,x19,#0xc8` / `mov x1,x19` / `mov x2,x20` / `mov x4,#0` / `bl 0x100976dcc`(`swift_dynamicCast`) | `dest = x22+0x1b8`、`src = x22+0xf0`、**srcMD = any Error**、**tgtMD = TXTEditError**、flags=0（口径据 `/tmp/irgen_dl/GenCast.cpp:92-100`：`args = {dest, src, srcMetadata, targetMetadata, flags}`）⇒ **`error as? BookStore.TXTEditError`** |
| `1002ba888` | `tbz w0,#0x0, 0x1002ba91c` | cast 失败 → 默认文案分支 |
| `1002ba88c` | `ldurb w8,[x19,#0xc8]` | 枚举 tag（`x22+0x1b8`） |
| `1002ba890..894` | `cmp w8,#0x1` / `b.eq 0x1002ba9e8` | **tag1 = `staleVersion`** |
| `1002ba898..89c` | `cmp w8,#0x4` / `b.ne 0x1002ba91c` | **tag4 = `recoveryPending`** → 落空则默认分支（tag0/2/3 = noMatch/invalidSource/unsupportedEncoding） |

**（b）三组双语文案（解析器 `0x10019c810`）**：该函数是**中英双语选择器**——`10019c854-860` 内联字面量 `0x687a/0x482d/0x6e61/0x73` = `"zh-Hans"`，`10019c91c-928` 与当前 locale 比较，命中则 `10019c948` 返回第 1 对、否则返回第 2 对（中间走 `0x10018c6c0` 缓存查表 + `10019ca78 objc_msgSend` (`localizedStringForKey:value:table:`) + 小串 `"Localizable"` @`10019ca3c-4c`）。常量口径：**立即数指针 = 数据地址 − 0x20**（`adrp/add #<数据+0x20>; sub #0x20`），串头字低位 = 字节长度。逐条核长（Python 实测）：

| 分支 | zh 数据 / 长度 | en 数据 / 长度 |
|---|---|---|
| 默认（cast 失败或 tag∉{1,4}） `1002ba930..950` | `0x1009bca90`「没有完成修改，原文已保留。」42B（头字 `0x100000000000002a`） | `0x1009bcac0` "Changes were not saved. The current text has been preserved." 60B（`0xd00000000000003c`） |
| tag1 `staleVersion` `1002ba9fc..a20` | `0x1009bcb00`「正文版本已更新。请重新打开图书再编辑。」57B（`…0039`） | `0x1009bcb40` "The text version has changed. Reopen the book before editing again." 67B（`…0043`） |
| tag4 `recoveryPending` `1002ba8b4..8d8` | `0x1009bcb90`「修改尚未保存完成。请检查设备空间后重新打开图书，以恢复本次修改。」96B（`…0060`） | `0x1009bcc00` "Saving did not finish. Check available storage and reopen the book to recover this edit." 88B（`…0058`） |

**（c）三条分支的 State 写（字段归属：`r255_layout 1009da400` = BookTextSearchView 25 字段）**

| setter 调用点 | 分支 | 取值字段（`ldrsw x8,[md+off]`，index=(off−0x10)/4） | 结论 |
|---|---|---|---|
| `1002ba9c8` | 默认（`1002ba91c..9c8`） | `1002ba980 ldrsw x8,[x0,#0x50]` → **16** | 写 **`_editMessage: State<String?>`**（md `0x1000260c8(0x100b6ec40,0x10097db80)`） |
| `1002baa7c` | tag1（`1002ba9e8..a5c` 落入 `1002baa60`）与 tag4（`1002ba8a0..918 b 1002baa60`）共用 | `1002ba9fc/a44` 等均 `ldrsw x8,[x0,#0x50]` → **16** | 写 **`_editMessage`**（两分支前各自把 24B State 拷到帧温槽 `x22+0x28` / `x22+0x40`，新值放 `x22+0x90` / `x22+0xa0`） |
| `1002baae0` | 公共尾段（所有分支都走） | `1002baaa4 ldrsw x8,[x19,#0x6c]` → **23**（`0x1000260c8(0x100b70ff0,0x10097be70)` = `State<Bool>`） | 写 **`_isApplyingEdit = false`**（`1002baac0 strb wzr,[x22,#0x1b9]` 新值 0） |

补充：字段 16 的类型是 `State<String?>`（24B = 16+8）——两处拷贝都是 `ldr q0,[x8]`(16B)+`ldr x9,[x8,#0x10]`(8B)，与 `String?` 18→16 字节载荷吻合；字段 23 是 `State<Bool>`（`ldrb`+`str x8,[x8,#0x8]`，16B）。

**（d）公共尾段（`1002baa88..bab30`）**：`1002baa9c bl 0x1002acb1c`（BookTextSearchView 元数据）→ 读字段 23 → `1002baae0` 写 false；随后 `1002baae4..bab10` 6 × `bl 0x1009770d8`（`swift_task_dealloc`）释放 `[x22+0x178]/[0x160]/[0x168]/[0x140]/[0x128]/[0x130]` 的 task 局部缓冲（与段2 的 `swift_task_alloc` 一一对应）；`1002bab14/1002bab30` 取 `[x22+0x8]` 并 `br` = 交还下一 resume 函数。

**段6 整体语义**：**`await task.value` 失败后的 catch 收尾**——① 释放 MainActor.shared、② 把错误 `as? BookStore.TXTEditError` 按 case 选文案 ③ 写 `_editMessage`（失败提示）④ 即使无错误匹配也写 `_editMessage` 默认提示 ⑤ 统一 `_isApplyingEdit = false` ⑥ 释放 6 个 task 缓冲并返回。**不写** `_workingBook` / `_workingTextBlocks` / `_results` / `_queryIsEmpty`（错误路径不动数据）。
对照：段5 `0x1002ba140`（成功续体）在 `1002ba45c..1002ba5c4` 也写 `_editMessage`（成功文案，经 `0x10019cc70`）、随后 `1002ba5c8` 读字段 24 做 B 路重搜门控，尾部 `1002ba788..1002ba7c4` 同样 `_isApplyingEdit = false`。

### 2-3 补证31 §四-3/4：`0x10020dd28` 的 size 与「+0x18 邻接项」

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `10020de78` | `add x26, x0, #0x20` | 参数块尺寸（`String.utf8CString` 结果 + 0x20） |
| `10020de7c..80` | `adrp x0,0x100b29000; add x0,x0,#0x98` | **堆元数据 = `0x100b29098`** |
| `10020de84` | `mov w1, #0x20` | **size = 0x20**（闭合补证31 未证实 3） |
| `10020de88` | `mov w2, #0x7` | alignMask = 7（8 字节对齐） |
| `10020de8c` | `bl 0x100976ca0`(`swift_allocObject`) | 分配闭包上下文箱 |
| `10020de94` | `stp x22, x19, [x0, #0x10]` | 两个 8B 捕获槽 @ +0x10 / +0x18 |
| `10020df18..df30` | `…add x0,x0,#0x70` / `mov w1,#0x20` / `mov w2,#0x7` / `swift_allocObject` / `stp x22,x19,[x0,#0x10]` | 另一分支同样 size **0x20**，元数据 `0x100b29070` |

元数据块实测（小端 5×u64）：`0x100b29098` = `[0x400, 0x10, 0x100abf904, 0x4000000024d140, …]`；`0x100b29070` = `[0x400, 0x10, 0x100abf8f4, 0x4000000024d7f4, …]`。按 `/tmp/irgen_dl/GenHeap.cpp:500-570`（`buildPrivateMetadata`）布局：块首 = `{dtorFn@+0x00, null(witness)@+0x08, kind@+0x10, OffsetToFirstCapture@+0x18, CaptureDescription@+0x20}`，而传给 `swift_allocObject` 的**元数据指针 = 块首 + 0x10**。⇒ 相对元数据指针 M：`M−0x10 = dtorFn`、`M−0x8 = null`、`M+0 = 0x400(HeapLocalVariable)`、`M+8 = 0x10(OffsetToFirstCapture)`、`M+0x10 = CaptureDescription`；**`M+0x18` 属下一块（块长 0x28）的 dtorFn**。

| 槽（rebase 目标，`r371_who`） | 值 | 归属 |
|---|---|---|
| `0x100b29060` | `0x10024d7f0` | 元数据 `0x100b29070` 的 **dtorFn** |
| `0x100b29088` | `0x10024d7f4` | 元数据 **`0x100b29098` 的 dtorFn**（= 本函数 `0x10020de7c` 所用） |
| `0x100b290b0` | `0x10024d140` | 元数据 `0x100b290c0` 的 **dtorFn**（该元数据唯一使用点 `0x1002258d4`，在 fn `0x100223d3c` 内） |
| `0x100b290d8` | `0x10024d7f8` | 下一块 dtorFn |

析构函数本体：
- `0x10024d7f4`：`b 0x10024c0e4`（1 指令跳板）。`0x10024c0e4`：`ldr x0,[x20,#0x18]` / `bl swift_release` / `mov x0,x20; mov w1,#0x20; mov w2,#0x7; b 0x100976d84(swift_deallocObject)` ⇒ **释放 +0x18 捕获并按 (0x20,7) 释放箱体**，与 `0x10020dd28` 的 (size 0x20, align 8) 完全吻合。
- `0x10024d140`（11 指令）：`ldr x8,[x20,#0x10]; cbz x8 → 0x10024d158` / `ldr x0,[x20,#0x18]; bl swift_release` / `mov x0,x20; mov w1,#0x20; mov w2,#0x7; b swift_deallocObject` ⇒ 同类析构（多一层「+0x10 为 0 则不释放 +0x18」的空值保护），属**另一闭包箱**（不是本函数的）。

### 2-4 补证31 §四-5/6/7：`0x1002b0c20` 调用者、`0x1002ba5fc` 门控字段、`0x1002b87d4` 复核

**（a）`0x1002b0c20` 的调用者（`r369_callgraph callers 0x1002b0c20`）**：仅 2 处。
1. `0x1002b0bc0`（fn `0x1002b0b54`，51 指令）：

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b0b6c..b74` | `mov x0,#0; bl 0x1002acb1c` | BookTextSearchView 元数据 |
| `1002b0b78..b8c` | `ldrsw x8,[x0,#0x70]` / `ldrb w9,[x8]` / `ldr x8,[x8,#0x8]` / `strb w9,[sp,#8]` / `str x8,[sp,#0x10]` | 读**字段 24 `_searchViewIsVisible: State<Bool>`**（(0x70−0x10)/4=24） |
| `1002b0b90..bb8` | `mov w22,#0x1` / `strb w22,[sp,#0x1f]` / `bl 0x1000260c8(0x100b70ff0,0x10097be70)` / `bl 0x1009740f0` | **`_searchViewIsVisible = true`** |
| `1002b0bbc..bc0` | `mov x20,x19` / `bl 0x1002b0c20` | 以 self（x20）调用本函数 |
| `1002b0bc4..c08` | `ldrsw x8,[x21,#0x34]`(→9) / 24B 拷贝 / `strb w22,[sp,#0x1f]` / `bl 0x1000260c8(0x100b710100,0x1009872e0)` / `bl 0x100972dd0` | 读**字段 9 `_searchFocused: FocusState<Bool>`** 并置 true（`0x100972dd0 = $s7SwiftUI10FocusStateV12wrappedValuexvs`，聚焦搜索框） |

⇒ `0x1002b0b54` = 「搜索视图置可见 → 自动注入初始查询并搜索 → 聚焦输入框」的一段处理函数。**触发者未证实**（无 `bl` 调用者、`r371_who` 无 rebase 槽、`r383c_relref` 无 rel32 命中）。
2. `0x1002c26d8`（fn `0x1002c26b0`，14 指令）：函数指针在 `0x1002ae834..0x1002ae838`（`adrp x2,0x1002c2000; add x2,x2,#0x6b0`）连同上下文 `x3=x19`、`w1=#0`（initial: false）传给 `0x100973f64` = **`SwiftUI.View.onChange(of:initial:_:)`**（stub 名 `$s7SwiftUI4PAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lF`），所在函数 `0x1002ada84` 是 View body（含 `Divider`/`RoundedRectangle`/`ProgressView`/`interactiveDismissDisabled` 等）。闭包体：`1002c26c0 bl 0x1002acb1c` → 取 VWT alignMask 求 `alignUp(0x10, align)` 加回 `x20`（闭包捕获的 self）→ `1002c26d8 bl 0x1002b0c20` → `1002c26e8 b 0x10029ede4`（`@Observable` 属性 getter：`swift_getKeyPath` + `Observation.Registrar.access` + `swift_bridgeObjectRetain`）。
⇒ **`0x1002b0c20` 的现实触发者之一闭合 = View body `0x1002ada84` 的 `.onChange(of:)` 闭包**（与 `0x1002b0b54` 的「置可见→自动注入」同一族）。

**（b）`0x1002ba5fc` 门控的字段（补证31 §四-6 闭合）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ba5c8` | `ldrsw x8, [x27, #0x70]` | `x27` = BookTextSearchView 元数据 → **字段 24 `_searchViewIsVisible: State<Bool>`** |
| `1002ba5cc..5e0` | `add x8,x26,x8`(x26=box.self) / `ldrb w9,[x8]` / `ldr x8,[x8,#0x8]` / `strb w9,[x20,#0xd0]!` / `str x8,[x20,#0x8]` | 把 16B State 拷进帧温槽（x20 = x22+0xd0） |
| `1002ba5e4..5f4` | `0x1000260c8(0x100b70ff0, 0x10097be70)` | `State<Bool>` 元数据 |
| `1002ba5f8..5fc` | `add x8,x20,#0xea` / `bl 0x1009740e4` | `State.wrappedValue.getter`（结果写 x8=x22+0x1ba） |
| `1002ba600..60c` | `ldrb w8,[x20,#0xea]` / `cmp w8,#0x1` / `b.ne 0x1002ba6cc` | **门控：`_searchViewIsVisible == true` 才走 B（重搜 w2=1）** |

⇒ 补证31 §2-4 的 B（编辑完成后自动重搜）门控字段 = `_searchViewIsVisible`（不是 `_isApplyingEdit`）。

**（c）`0x1002b87d4` 语义复核（补证31 §四-7）**：`r369_blprof 1002b87d4 1002b8bd8` 得 24 个目标，关键 6 个：`0x1009750d4` = `Task.isCancelled`（@`1002b87f8`）、`0x100975eb4` = **`withTaskCancellationHandler(operation:onCancel:isolation:)`**（@`1002b8b78`）、`0x10020dd28`（@`1002b8aa0`，x3 = `0x100987c50` AF 记录→`0x1002c30a8`，x4 = `x19` 箱体）、`swift_allocObject`（@`1002b8a4c`）、两处 `State.wrappedValue.getter`（@`1002b88b8` / `1002b896c`，均无 setter）、`swift_task_switch`（@`1002b8bd4`，说明内含第二个 await）。⇒ 该续体的语义 = 「**提交编辑**：先判取消，读 `_workingBook`/`_workingTextBlocks`（字段 13/14）与 `textBlocks`（字段 1），构造待应用编辑箱，经 `0x10020dd28` 发起带优先级 `userInitiated` 的子任务，并在 `withTaskCancellationHandler` 里 await 它」。**「提交编辑」结论成立，且不写任何 State**（补证31 §2-2 结论一致、本轮补上 4 个实据）。所属 async 函数入口 = `0x1002b8738`（`1002b87d0 b 0x100977114` 首跳；AF 记录 `0x100987c28` rel32→`0x1002b8738`、word1=0x110）。

## 三、更正

1. **更正补证31 §四-1 表述**：`0x10097508c` 不是未命名的局部 thunk / 「Optional some 包装函数」，而是 `__stubs` 桩 → **`_$sScPMa`（TaskPriority 类型元数据访问器）**；`.some` 的写入由 `VWT[TaskPriority]+0x38 storeEnumTagSinglePayload` 在 `0x1002b9fc0`/`0x1002b89ec` 的 `blr x8` 完成。§四-1 闭合。
2. **更正补证31 §四-2 的「4 处 setter（0x1002ba9c8 / 0x1002baa7c / 0x1002baae0 及前置 1 处）」**：`r380b_states.py r380b_c_ba81c.txt` 实测段6 只有 **3 个** `State.wrappedValue.setter` 调用点（`0x1002ba9c8`、`0x1002baa7c`、`0x1002baae0`），不存在第 4 处；三处分别归 BookTextSearchView 字段 16（`_editMessage`，前两处）与字段 23（`_isApplyingEdit`，一处），段6 无其它 State 写。
3. **更正补证31 §四-4 对 `+0x18` 的判断**：它不是 `TargetHeapLocalVariableMetadata` 的邻接表项，而是**紧随其后的下一块堆元数据的 dtorFn 槽**（GenHeap `buildPrivateMetadata`：块首 dtorFn，元数据指针 = 块首+0x10，块步长 0x28）。据此：`0x10024d7f4` 是 `0x10020dd28` 所用元数据 `0x100b29098` 的析构函数（`b 0x10024c0e4` → `release(+0x18)` + `swift_deallocObject(self,0x20,7)`），`0x10024d140` 是元数据 `0x100b290c0`（fn `0x100223d3c` 用）的析构函数，**两者都不是闭包的被调目标 / completion**，而是「释放箱体」的析构回调。
4. **更正任务书「smol/大串位布局」规则**（本轮实证反例）：小串最高字节 = **`(判别 << 4) | 长度`**（判别在高半字节、长度在低半字节），实证 `0x10019ca3c-0c4c` 构造 `"Localizable"`（总长 11 = 0xb，字节 `0xeb`）；另：本镜像常量长串以 (串头字, 指针) 两字给出，**指针立即数 = 数据地址 − 0x20**、长度在串头字低位（`0x1002ba360-0x370` 等三组实测 6/6 相符）。
5. **更正补证31 §2-1 段3 的描述**「`0x1002b9fa4 bl U`（局部 thunk）」→ 该处是 `$sScPMa`；且段3 的 `0x1002b9fc0 blr x8` 参数口径确认为 `(缓冲, whichCase=0, numEmptyCases=1)`（x0=缓冲而非 x3）。

## 四、未证实

1. **`0x1002b0b54` 的触发者**：无 `bl` 调用者、`r371_who` 无 rebase 数据槽、`r383c_relref` 无 rel32 命中（`r369_callgraph callers` 亦为 0）。推断 = 经闭包/匿名描述符或 GOT 型引用传入的函数指针（同族 0x1002c26b0 就是 `.onChange` 的闭包指针），待用「__TEXT 相对指针/匿名 descriptor 扫描」验证。
2. **`0x1002b8738`（`0x1002b87d4` 所属 async 函数入口）的发起者**：AF 记录 `0x100987c28`（`word0=0xff930b10 → 0x1002b8738`、`word1=0x110`）在代码中找不到 `adrp+add`（#0xc28）或 rebase 引用；`swift_task_create` 直接调用点也未匹配到该记录。（`0x1002b87d4` 本身的语义已闭合，缺的只是「谁创建这个 Task」。）
3. **段5 `0x1002ba294..0x1002ba458` 的错误副本可达性**：该副本先 `swift_allocError(TXTEditError, …)` + `strb #4,[x1]`（打成 `recoveryPending`）再走与段6 同型的文案/清理；但段4 在 `0x1002ba118 cbz x20` 已把错误分支分派给段6，段5 入口读到的 `[x22+0x1b0]` 恒为 0 ⇒ **静态看不可达**（推断 = 编译器为同一 do/catch 生成的成功/错误两份续体副本之一，或存在尚未识别的第二入口）。
4. **`0x1002c26b0` 的 `.onChange(of:)` 具体观察值**（x4/x6 传入的 @Observable 属性 / State）未解 —— 需完整读 `0x1002ada84` 前段 `1002ae7xx..834` 的值构造链。

## 五、脚本清单（均在 `/tmp/txtr/`，前缀 `r383c_`）

| 脚本 / 产物 | 作用 | 关键输出 |
|---|---|---|
| `r383c_relref.py <target_hex> …` | **新增**：全镜像 4 字节对齐 rel32 引用扫描（`addr + s32(word) == target`），用于 AF 记录 / typeref / 相对指针定位 | `0x1002b8738→0x100987c28`、`0x1002c4820→0x100987cc0`、`0x10024d0d0→0x100984f18/0x100984f28` |
| `r383c/meta 读取`（inline python） | 读 `0x100b29070/98/c0` 元数据 5×u64、CaptureDescription 字节 | §2-3 表 |
| 复用 `r326_dump.py` | 区间 dump（`10020dd28..10020df98`、`1002ba81c..1002bab34`、`1002b0b54..1002b0c20`、`1002c26b0..1002c26e8`、`1002b8738..1002b87d4`、`10019c810..10019cb08`） | §2-1..2-4 |
| 复用 `r380b_states.py r380b_f_87d4.txt --n 6` | State 访问器站点 | `0x1002b87d4` 仅 2 处 getter、0 处 setter |
| 复用 `r369_blprof.py` | 函数 bl 目标 + 语义摘要 | `0x1002b87d4` 的 `withTaskCancellationHandler` / `Task.isCancelled` / `0x10020dd28`；`0x1002ada84` 的 `onChange` 等 |
| 复用 `r361_name.py` / `r368_stubmap.json` / `r358_binds.json` | 地址 → 符号 | `0x10097508c=$sScPMa`、`0x100976dcc=swift_dynamicCast`、`0x100973f64=View.onChange`、`0x100976ca0=swift_allocObject`、`0x100976d84=swift_deallocObject` |
| 复用 `r369_callgraph.py callers` | `bl` 反查 | `0x1002b0c20` 2 个调用者；`0x10019c810` 451 个 |
| 复用 `r371_who.py` | rebase 槽 + adrp 折叠反查 | `0x1002ba81c`/`0x1002ba140` 唯一引用；`0x100b29088→0x10024d7f4`、`0x100b290b0→0x10024d140` |
| 复用 `r367_typeref.py 10097a2c0` / `r374_fields.py 1009d9ad8` / `r255_layout.py 1009da400` | typeref / 描述符 / 字段表 | `$ss5Error_p` / `BookStore.TXTEditError`(5 case) / BookTextSearchView 25 字段 |
| 复用 `/tmp/irgen_dl/GenHeap.cpp:500-570`、`GenCast.cpp:92-100`、`GenType.cpp:780-856` | 编译器口径核对 | 堆元数据块布局、`swift_dynamicCast(dest,src,srcMD,tgtMD,flags)`、enum tag 写入语义 |

复现命令：

```sh
cd /tmp/txtr
python3 r326_dump.py 100974ff0 100975140 | sed -n '/10097508c/,+2p'
python3 r361_name.py 10097508c 100976dcc 100976ca0 100976d84 100973f64
python3 r380b_states.py r380b_c_ba81c.txt --n 16
python3 r367_typeref.py 10097a2c0
python3 r374_fields.py 1009d9ad8 | head -12
python3 r255_layout.py 1009da400 | sed -n '1,3p;18,30p'
python3 r326_dump.py 10020de70 10020de9c
python3 r371_who.py 1002b29088 1002b290b0 1002ba81c 1002ba140
python3 r369_callgraph.py callers 0x1002b0c20
python3 r326_dump.py 1002b0b68 1002b0c0c
python3 r326_dump.py 1002c26b0 1002c26e8
python3 r369_blprof.py 1002b87d4 1002b8bd8
python3 r383c_relref.py 1002b8738 1002c4820 10024d0d0
```
