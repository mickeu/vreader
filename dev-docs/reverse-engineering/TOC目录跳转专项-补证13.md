# TOC 目录跳转专项 · 补证 13（第 322 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证12.md`（第 311 轮）§7「未证实」；回看 补证 11 §5、补证 10 §7。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（唯一可信）。反汇编：`/tmp/txtr/full.asm`（列序：地址\t助记符\t操作数，漏所有 ret）。
> 本轮脚本前缀 `r322_`，全部在 `/tmp/txtr/`。

## 轮次与时间

- 轮次：第 322 轮（TOC 目录跳转专项 补证 13）。
- 取证时间：2026-12-19 13:04 ~ 13:55（本地）。
- 主攻（最多两件）：
  1. **U-A**：`LocalPublicationView.onScroll`（字段偏移槽 `+0x4c`）/ `ContinuousEPUBView.onMove`（`+0x40`）两闭包字段的**赋值方**与**闭包体函数地址**。
  2. **U-B / U-D**：`Coordinator.Slot` class 描述符（补证 10 §7 U2 的 `Slot.index` 读点换判据复核）；`flags 0x00010051` 位定义。

## 0. 结论先行

| # | 项 | 结论 | 关键地址 |
|---|---|---|---|
| 1 | **U-A 赋值方（CEV.onMove）** | **两处**构造现场，两种取值：① **fn `0x100037660`**（真闭包）`0x10003813c ldrsw x8,[x11,#0x40]` → `0x100038144/0x100038148` 取 `0x1000b749c` → `0x10003814c str x9,[x8]`（fn）+ `0x100038150 ldr x9,[x19,#0x10]`/`0x100038154 str x9,[x8,#0x8]`（ctx）；② **fn `0x10005c9b4` 第一段**（默认/空实现）`0x10005d730 ldrsw x8,[x26,#0x40]` → `0x10005d738/0x10005d73c` 取 `0x100026be8` → `0x10005d740 stp x9,xzr,[x8]`。 | §1.2 / §1.2b |
| 2 | **U-A 赋值方（LPV.onScroll）** | **唯一**赋值点 = `LocalPublicationView` 的构造现场 **fn `0x10005c9b4` 第二段**：`0x10005de90 ldrsw x8,[x24,#0x4c]` → `0x10005de94/0x10005de98 adrp+add x9 = 0x100026be8` → `0x10005dea0 stp x9,xzr,[x8]`。即 **`onScroll = (0x100026be8, ctx = NULL)`**。 | §1.3 |
| 3 | **U-A 回调本体（onScroll）** | `0x100026be8` 的 4 字节原文 = `d65f03c0` = **`ret`**，即**空闭包（no-op）**。同一构造现场里 `onChapterAnchor`/`onToggleControls`/`onEndAttempt` 也是同一个 `0x100026be8`（+ ctx NULL）。⇒ 本 build 的 LPV 构造把 `onScroll` 设成空实现，`0x1000827ac`/`0x1000829a8`/`0x10008253c` 三处调用点调的是空闭包。**CEV 的第二处构造（fn `0x10005c9b4` 第一段）同样把 `onMove` 设成 `0x100026be8`（空）**。 | §1.3 / §1.4 / §1.2b |
| 4 | **U-A 回调本体（onMove）** | `0x1000b749c` 原文 `14000001` = `b 0x1000b74a0`；`0x1000b74a0`（15 条，末尾 `0x1000b74dc ret`）= partial-apply 前导：算出闭包上下文里内联的 `EbookReaderView`（md 访问器 `0x1000a1a40`，描述符 `0x1009d7d74`，70 字段）地址放进 **x20**（swiftself 传参），再 `bl 0x100035ed4`（**= onMove 本体**，0x6e0 字节，x0 = `EbookLocation*`，x20 = `&EbookReaderView` 副本）。**onMove 捕获的是 `EbookReaderView` 的整份值**，不是 Coordinator。 | §1.4 B |
| 5 | **U-B** | 不是新问题：`Slot.index` 的读点 **补证 11 §1.2 已给出指令级证据**（`0x100067e2c ldr x22,[x0,#0x10]` = `Slot.index`，用于 `slots[Slot.index]`）。本轮按「先解 class 描述符 → md 访问器 → 字段表」的判据**独立复核通过**（§2）。 | §2 |
| 6 | **U-D** | `0x00010051` 逐位：低 5 位 `0x11` = Kind **17 Struct**；bit5 `0x20` = IsGeneric（此二类型**未**置位）；bit6 `0x40` 置位；高 16 位 `0x0001` = KindSpecificFlags 的 bit0 = **MetadataInitialization = 1 (Singleton)**，与访问器走 `swift_getSingletonMetadata` 自洽。bit6 的语义按 bin 内 1110 条描述符统计只能给「经验判据」（§3）。 | §3 |

---

## 1. U-A —— 两个闭包字段的写入点与回调本体

### 1.1 方法

1. `r322_lib.py`（新）：用 `r171_lineidx.pkl` 的字节偏移按行号读 `full.asm`（不整体载入内存）。
2. `r311_map.py` 的 54 个访问器调用点 → 归并出 **47 个函数**（`/tmp/txtr/r322_sites.txt`）。
3. `r322_wr4.py`（新）：在这 47 个函数内做「`ldrsw xN,[xM,#imm]`（imm∈0x10..0x58）→ `add xD,xB,xN` → 12 条内 `str/stp [xD…]`」的**字段写入配对**（旧轮 `r311_wr.py` 只看 ldrsw 后 ±6 条、且不看 `add` 中转，所以漏掉了全部构造现场）。
4. `r315_xref.py` 做「闭包函数指针」的 `adrp+add` 反查（核对赋值点唯一性）。

结果（`/tmp/txtr/r322_wr4_out.txt`）：47 个函数里**只有 2 个函数**对这两个结构做整段字段写入 —— `0x100037660`（CEV）与 `0x10005c9b4`（LPV，且同函数还另建一份 CEV）。

### 1.2 `ContinuousEPUBView` 构造现场 fn `0x100037660`（size 0x1298）

调用方唯一：`0x100037634 bl 0x100037660`（在 fn `0x100037304` 里，紧接 `0x1000375fc bl SwiftUI.Alignment.topLeading`，即 SwiftUI body 的视图装配）。

元数据取得：`100037ab4 bl 0x100077fd0`（CEV metadata 访问器）→ `100037abc mov x21,x0` → `100037c08 str x21,[x19,#0x40]` ⇒ 之后 `100038048 ldr x11,[x19,#0x40]` 的 `x11` = CEV metadata。值基址 `x25 = [x19,#0x8]`（`100038020`）。

**闭包字段写入全表**（每对 = `str fn,[x8]` + `str ctx,[x8,#8]`，`x8 = x25 + ldrsw(md,#off)`）：

| 字段（槽） | 写 fn 的指令 | fn 值 | ctx（`ldr x9,[x19,#…]`） |
|---|---|---|---|
| 7 `onChapterAnchor` `+0x2c` | `1000380b8/0bc → 1000380c0` | `0x1000b73fc` | `[x19,#0x58]` |
| 8 `onLoading` `+0x30` | `1000380d4/d8 → 1000380dc` | `0x1000b7454` | `[x19,#0x48]` |
| 9 `onReady` `+0x34` | `1000380f0/f4 → 1000380f8` | `0x1000c6598` | `[x19,#0x38]` |
| 10 `onToggleControls` `+0x38` | `10003810c/110 → 100038114` | `0x1000aef58` | `[x19,#0x28]` |
| 11 `onEndAttempt` `+0x3c` | `100038128/12c → 100038130` | `0x1000c65a8` | `[x19,#0x20]` |
| **12 `onMove`** `+0x40` | `100038144/148 → 10003814c` | **`0x1000b749c`** | **`[x19,#0x10]`** |
| 13 `onNavigate` `+0x44` | `100038160/164 → 100038168` | `0x1000b74e0` | `[x19,#0x50]` |
| 14 `onError` `+0x48` | `10003817c/180 → 100038184` | `0x1000b74e4` | `[x19,#0x118]` |
| 15 `canvasReference` `+0x4c` | `100038190 ldrsw #0x4c` → `100038194 ldr x9,[x19,#0x128]` → `100038198 str x9,[x25,x8]` | （单指针，非闭包对） | — |
| 16 `selectionContext` `+0x50` | `10003819c..1000381d4`（5 个存储：`0x1000c67d8` / `0x1000c67a8` / `0x1000c67ac` / `[x19,#0x18]` / `stp x9,x20,[x8,#0x20]`） | 结构体 | — |
| 17 `onSearchReturnScroll` `+0x54` | `1000381d8 ldrsw #0x54` → `1000381e8 stp x9,x22,[x8]` | （x9）| `x22` |

**onMove 逐条原文**：

```
10003813c  ldrsw x8,[x11,#0x40]     ; x11 = CEV metadata → 字段偏移向量[12] = onMove 的 byte offset
100038140  add   x8,x25,x8          ; x25 = 新 CEV 值基址
100038144  adrp  x9,0x1000b7000
100038148  add   x9,x9,#0x49c       ; x9 = 0x1000b749c  ← onMove 的闭包函数指针
10003814c  str   x9,[x8]            ; onMove.fn
100038150  ldr   x9,[x19,#0x10]     ; onMove.ctx = 构造现场的槽 0x10
100038154  str   x9,[x8,#0x8]       ; onMove.ctx
```

### 1.2b 第二处 `ContinuousEPUBView` 构造：fn `0x10005c9b4` 第一段（空实现版）

同一函数 fn `0x10005c9b4` 在造 LPV 之前先造了一份 **CEV**：`10005d3d8 ldr x26,[x19,#0x68]`（`[x19,#0x68]` = `10005cb98 str x0,[x19,#0x68]` 存下的 **CEV metadata**），值基址 `x27`。

| 字段（槽） | 指令 | fn 值 | ctx |
|---|---|---|---|
| 7 `onChapterAnchor` `+0x2c` | `10005d6c4..10005d6d4 stp x9,xzr` | `0x100026be8` | NULL |
| 8 `onLoading` `+0x30` | `10005d6d8..10005d6ec stp x10,x9` | `0x1000c2a8c` | `[x19,#0xc8]` |
| 9 `onReady` `+0x34` | `10005d6f0..10005d704 stp x10,x9` | `0x1000c667c` | `[x19,#0xd0]` |
| 10 `onToggleControls` `+0x38` | `10005d708..10005d718` | `0x100026be8` | NULL |
| 11 `onEndAttempt` `+0x3c` | `10005d71c..10005d72c` | `0x100026be8` | NULL |
| **12 `onMove`** `+0x40` | `10005d730 ldrsw x8,[x26,#0x40]` / `10005d738 adrp x9,0x100026000` / `10005d73c add x9,x9,#0xbe8` / `10005d740 stp x9,xzr,[x8]` | **`0x100026be8`** | **NULL** |
| 13 `onNavigate` `+0x44` | `10005d744..10005d754 stp x9,x23` | `0x1000c67b0` | `x23` |
| 14 `onError` `+0x48` | `10005d758..10005d768 stp x9,x25` | `0x1000c67dc` | `x25` |
| 15 `canvasReference` `+0x4c` | `10005d76c..10005d770 str xzr,[x27,x8]` | NULL | — |
| 16 `selectionContext` `+0x50` | `10005d774..10005d784`（q0 清零） | 全 0 | — |
| 17 `onSearchReturnScroll` `+0x54` | `10005d788..10005d7b4 stp xzr,xzr,[x20]` | （0，0） | — |

⇒ `ContinuousEPUBView.onMove` 在静态代码里有**两种赋值**：`0x1000b749c`（fn `0x100037660`，真闭包）与 `0x100026be8`（fn `0x10005c9b4`，空闭包）。两个构造点的调用方分别是 `0x100037634`（SwiftUI `Alignment.topLeading` 旁）与 `0x100060260`（`Alignment.center` 旁）。

### 1.3 `LocalPublicationView` 构造现场 fn `0x10005c9b4`（size 0x1ae4）

调用方唯一：`0x100060260 bl 0x10005c9b4`（fn `0x1000601f4`，前一条是 `0x100060238 bl SwiftUI.Alignment.center`）。

元数据：`10005cb14 bl 0x100082fe4` → `10005cb18 str x0,[x19,#0x40]`（LPV md）；`10005cb94 bl 0x100077fd0` → `10005cb98 str x0,[x19,#0x68]`（CEV md）。LPV 值基址 `x21`，md 在 `x24`（`10005dc50 ldr x24,[x19,#0x40]`）。

**LPV 字段写入表**（第二段 `0x10005ddbc..0x10005decc`，`x8 = x21 + ldrsw(x24,#off)`）：

| 字段（槽） | 指令 | 写入值 |
|---|---|---|
| 2 `fraction` `+0x18` | `10005ddbc ldrsw x8,[x24,#0x18]` → `10005ddc0 str xzr,[x21,x8]` | `0.0`（xzr） |
| 3 `fragment` `+0x1c` | `10005ddc4 ldrsw x8,[x24,#0x1c]` → `10005ddcc ldp x9,x10,[x19,#0xa8]` → `10005ddd0 stp x10,x9,[x8]` | `String?`（16 B：guts/obj 顺序 x10,x9） |
| 4 `fixedLayout` `+0x20` | `10005ddd4..10005dddc strb w9,[x21,x8]` | `w9 = [x19,#0xb8]` |
| 5 `settings` `+0x24` | `10005dde0..10005de1c`（0xc8 字节 q 拷贝） | `[x19+0x270..]` |
| 6 `format` `+0x28` | `10005de20..10005de28 strb` | `[x19,#0x14]` |
| 10 `catalogFragments` `+0x38` | `10005de2c ldr x8,[0x100b1d970]; 10005de34 ldrsw x9,[x24,#0x38]; 10005de38 str x8,[x21,x9]` | 全局 GOT 槽 `0x100b1d970`（空数组字面量） |
| 11 `onChapterAnchor` `+0x3c` | `10005de40/44 add x9 = 0x100026be8` → `10005de4c stp x9,xzr` | **0x100026be8, NULL** |
| 12 `onReady` `+0x40` | `10005de54/58 add x10 = 0x1000c667c`；`10005de60 ldr x9,[x19,#0xc8]`；`10005de64 stp x10,x9` | 0x1000c667c, `[x19,#0xc8]` |
| 13 `onToggleControls` `+0x44` | `10005de6c/70 → 10005de78 stp x9,xzr` | **0x100026be8, NULL** |
| 14 `onEndAttempt` `+0x48` | `10005de80/84 → 10005de8c stp x9,xzr` | **0x100026be8, NULL** |
| **15 `onScroll`** `+0x4c` | `10005de90 ldrsw x8,[x24,#0x4c]`；`10005de94/98 add x9 = 0x100026be8`；`10005de9c add x8,x21,x8`；`10005dea0 stp x9,xzr,[x8]` | **0x100026be8, NULL** |
| 16 `onNavigate` `+0x50` | `10005deac add x10 = 0x1000c288c`；`10005deb4 ldr x9,[x19,#0xd0]`；`10005deb8 stp x10,x9` | 0x1000c288c, `[x19,#0xd0]` |
| 17 `onError` `+0x54` | `10005dec4 add x9 = 0x1000c2890`；`10005decc stp x9,x23` | 0x1000c2890, `x23` |

**onScroll 逐条原文**：

```
10005de90  ldrsw x8,[x24,#0x4c]     ; LPV 字段偏移向量[15] = onScroll 的 byte offset
10005de94  adrp  x9,0x100026000
10005de98  add   x9,x9,#0xbe8       ; x9 = 0x100026be8
10005de9c  add   x8,x21,x8          ; x21 = 新 LPV 值基址
10005dea0  stp   x9,xzr,[x8]        ; onScroll.fn = 0x100026be8 ; onScroll.ctx = NULL
```

### 1.4 两个闭包体的机器形态

**A. `onScroll = 0x100026be8`（空闭包）**

```
0x100026be8: d65f03c0        ; ret  （原始字，4 字节函数，r176_fstarts 记为 0x100026be8..0x100026bec size 4）
0x100026be4: d65f03c0        ; ret  （同族小函数，未列为函数起点）
```
- `full.asm` 漏 ret 行，所以这个函数在 full.asm 里看不到指令 —— 必须读原始字（见「解码规则」）。
- 该地址被 `bl` 118 次（`rg -c 'bl\t0x100026be8' full.asm` = 118），是同地址 ICF 合并后的「空函数」：既作 `{_ in}` 空闭包，也作零字段类型的 value-witness destroy。
- 同一次 LPV 构造中 `onChapterAnchor`(0x3c) / `onToggleControls`(0x44) / `onEndAttempt`(0x48) 与 `onScroll`(0x4c) 共用它，ctx 均为 0（NULL）。

**B. `onMove = 0x1000b749c` → 前导 `0x1000b74a0` → 本体 `0x100035ed4`**

```
0x1000b749c: 14000001   ; b 0x1000b74a0        （4 字节 thunk，r176_fstarts 独立函数起点）
0x1000b74a0..0x1000b74dc  （fn 0x1000b74a0..0x1000b74e0，size 0x40，15 条 + 末尾 ret）
0x1000b74a0  stp x20,x19,[sp,#-0x20]!
0x1000b74a4  stp x29,x30,[sp,#0x10]
0x1000b74a8  add x29,sp,#0x10
0x1000b74ac  mov x19,x0            ; x19 = 实参（EbookLocation*，调用方 0x10007064c 传 x29−0xc0）
0x1000b74b0  mov x0,#0x0
0x1000b74b4  bl  0x1000a1a40       ; EbookReaderView 单例 metadata 访问器
0x1000b74b8  ldur x8,[x0,#-0x8]    ; VWT
0x1000b74bc  ldrb w8,[x8,#0x50]
0x1000b74c0  add x9,x8,#0x10
0x1000b74c4  bic x8,x9,x8
0x1000b74c8  add x20,x20,x8        ; x20(=ctx) + 内联值偏移 = &闭包上下文里的 EbookReaderView 副本
0x1000b74cc  mov x0,x19            ; x0 = EbookLocation*
0x1000b74d0  bl  0x100035ed4       ; ★ onMove 本体（x0 = EbookLocation*，x20 = &EbookReaderView）
0x1000b74d4  ldp x29,x30,[sp,#0x10]
0x1000b74d8  ldp x20,x19,[sp],#0x20
0x1000b74dc  d65f03c0              ; ret   （原字读得；full.asm 漏 ret 行）
```

- `0x1000a1a40` = `adrp x1,0x100b6e000; add x1,#0x7b8; adrp x2,0x1009d7000; add x2,#0xd74; b 0x10002aad8` ⇒ **`EbookReaderView`**（struct，描述符 `0x1009d7d74`，flags `0x00010051`，**70 字段**，父 `0x1009d7264`=`txt_reader`）。即 **onMove 闭包捕获的是整个 `EbookReaderView` 值**。
- **本体 `0x100035ed4`**（fn 0x100035ed4..0x1000365b4，size 0x6e0）：入口 `mov x24,x20`（保存 &EbookReaderView）、`mov x26,x0`（保存 EbookLocation*）；`bl 0x1000a1a40` 取 EbookReaderView metadata 后 `ldr x27,[x26]`（`tbnz x27,#0x3f` 判负/空）、`bl 0x10002fe8c` 取上界并 `cmp x27,x0 / b.ge`、`ldr d8,[x26,#0x8]`（Double）+ `fmov`/`and #0x7fffffffffffffff`/`cmp #0x7fefffffffffffff`（NaN/∞ 判据）；随后 `bl 0x1001bf3b0` + `ldrsw x8,[x0,#0x5c]` 按枚举值 `cmp w8,#0..4`（`0x444d` 等 smol 字符串常量）分派。**这一段就是 onMove 的回调本体：消费 `EbookLocation`（index + fraction）并更新 `EbookReaderView` 的状态**。
- **顺带更正一条链**：`0x1000b74e0`（CEV `onNavigate` 的 fn 指针）是**另一个 4 字节函数**：`0x1000b74e0: 17fff94a` = `b 0x1000b5a08`；`0x1000b5a08` → `bl 0x1000365b4`（0x79c：`Foundation.URL.deletingLastPathComponent`（`0x100972434`）+ `appendingPathComponent("publication-v1", isDirectory: true)`（`0x1009723ec`，字符串由 `movz/movk` 拼出 `"publicat"`+`"ion-v1"`+`0xEE` smol 标记）+ `.standardizedFileURL` / `.path` / `String.count`）。**这条 URL 链属于 `onNavigate`，不属于 `onMove`**（初稿误并，见 §5 更正 C5）。

> 备注（事实）：`0x1000b73fc / 0x1000b7454 / 0x1000b749c / 0x1000b74e0 / 0x1000b74e4` 五个闭包 fn 指针同处 `0x1000b73xx–0x1000b74xx` 一段，形态一致（`b` 或 `adrp+add` 起手）；`0x1000c6598 → b 0x1000b6708`（onReady）、`0x1000c65a8 → b 0x1000b671c`（onEndAttempt）、`0x1000c67d8 → b 0x1000b5a84`、`0x1000c67a8 → b 0x1000b5a90`、`0x1000c67ac → b 0x1000b5aa4`、`0x1000c667c → b 0x1000c2eb0`、`0x1000c288c → b 0x1000c2a94` 都是 `b <目标>` 形态的 thunk（4 字节）。

### 1.5 唯一性核对

- `r315_xref.py`：`0x1000b749c` 的 `ADD` 引用点唯一（`0x100038148`）。`0x100026be8` 被 118 处 `bl` 共享（ICF 空函数），不作为唯一性判据。
- 47 个访问器函数里，对这两个类型做字段写入的只有 `0x100037660`（CEV，真闭包版）、`0x10005c9b4`（**先 CEV 空实现版，再 LPV**）、`0x100099980`（`ldrsw #0x4c` 后 `str xzr`：仅清零）、`0x10007e3fc`（读 `#0x18` 的 Double 复制到别处，非闭包）、`0x1000312f8`（`#0x58/#0x24`，属其他类型）。
- ⇒ **在这份 binary 的静态代码里**：`LPV.onScroll` 只有一种赋值 = `0x100026be8`（空闭包）；`CEV.onMove` 有两种 = `0x1000b749c`（`0x100037660`）与 `0x100026be8`（`0x10005c9b4`）。
- ⇒ 两个构造点**各只有一个 `bl` 调用方**（`0x100037634`、`0x100060260`），且二者都是 SwiftUI body 里的视图装配（前者紧跟 `Alignment.topLeading`，后者紧跟 `Alignment.center`）。

> 覆盖面声明（事实）：上述结论限定在「**通过 `bl 0x100082fe4` / `bl 0x100077fd0` 拿到 metadata 的 47 个函数**」内（这两个访问器是各自描述符 `accessFn` 的唯一 xref，补证 12 §1.2 已核）。若某处代码把 metadata 通过参数/全局槽**传入**而不自己调访问器，则不在本次扫描范围内；本轮未发现这种形态（47 个函数已含 `0x1000312f8`/`0x10005c9b4` 这类把 md 存进 `[x19,#0x40]` 槽再用的函数，其写入已被 `ldrsw → add → str/stp` 配对抓到）。

## 2. U-B —— `Slot.index` 读点复核（补证 10 §7 U2）

### 2.1 class 描述符 → 字段表 → md 访问器（新判据）

```
Slot 描述符        = 0x1009d79d0
+0x00 flags        = 0x80000050   （kind=0x10=16 Class；bit6=1；hi16=0x8000）
+0x04 parent rel   → 0x1009d7988  = Coordinator   （+0x08 名 "Slot"）
+0x0c accessFn rel → 0x10007803c  （Slot 的 class metadata 访问器）
+0x10 fields  rel → 0x100aa284c  （FieldDescriptor，NumFields=10，recordSize=12）
+0x14 SuperclassType rel = 0       （无父类）
+0x18 NegSize = 3   +0x1c PosSize = 0x15(21)   +0x20 NumImmediateMembers = 0xb(11)
+0x24 NumFields = 0xa(10)   +0x28 FieldOffsetVectorOffset = 0xa(10)
+0x2c = 0x14   +0x30 = 1   +0x34 = 1   +0x38 = 0   （vtable / method 区，本轮未用）
```
字段偏移向量基址 = `metadata + 8*10 = metadata + 0x50`，每项 8 字节（class 用 8 字节字段偏移）。

| i | 字段名 | 类型（`r303_tr.decode`） | 偏移（补证 10 已测：0x10,0x18,…,0x50,0x51） |
|---|---|---|---|
| 0 | **`index`** | `Si` = `Int` | **`+0x10`** |
| 1 | `webView` | `So9WKWebViewC` | `+0x18` |
| 2 | `spinner` | `UIActivityIndicatorView` | `+0x20` |
| 3 | `task` | `Task<Void,Never>?` | `+0x28` |
| 4 | `observation` | `NSKeyValueObservation?` | `+0x30` |
| 5 | `tappedLinkLookup` | `Task<URL?,Never>?` | `+0x38` |
| 6 | `navigation` | `WKNavigation?` | `+0x40` |
| 7 | `domTask` | `Task<Void,Never>` | `+0x48` |
| 8 | `preparing` | `Bool` | `+0x50` |
| 9 | `ready` | `Bool` | `+0x51` |

（与补证 10 §1.2 的 10 项反射表逐项一致；本轮用 `r311_field.py` 的 FieldRecord 解析独立复算。）

### 2.2 读点（与补证 11 §1.2 一致，指令级复核）

```
100067dfc  sub sp,sp,#0x1c0        ; fn 0x100067dfc（Coordinator.applyMeasuredHeight(_ slot: Slot)）
100067e28  mov x23,x0              ; x0 = 实参 = Slot 实例
100067e2c  ldr x22,[x0,#0x10]      ; ★ 读 Slot.index（字段 0，偏移 0x10）
100067e34  ldr x19,[x8,#0xb58]     ; x19 = Coordinator.slots 的字段偏移槽 0x100b6db58
100067e4c  ldr x20,[x20,x19]       ; x20 = slots（Array）
100067e50  ldr x8,[x20,#0x10]      ; Array.count
100067e58  mov x0,x22
100067e5c  bl 0x10018c3f4          ; Array._checkSubscript(index)
…
100067e94  ldr x0,[x23,#0x18]      ; Slot.webView
```
⇒ `Slot.index` 的读点 = `0x100067e2c`，用途 = 用 `Slot.index` 去索引 `Coordinator.slots`；补证 11 §1.2 的记录与本次复核完全一致，**U2 已在补证 11 闭合，本轮只是换判据复核通过**。

### 2.3 顺带定位：Slot 实例分配点（唯一 `bl 0x10007803c` + `swift_allocObject`）

```
1000674fc  bl 0x100976d00  (swift_bridgeObjectRelease)
100067500  mov x0,#0x0
100067504  bl 0x10007803c                 ; Slot class metadata
100067508  mov w1,#0x52                   ; 实例大小 0x52 字节（= PosSize 0x15 字 = 21*8=0xa8? 见注）
10006750c  mov w2,#0x7                    ; 对齐 2^7=128? 见注
100067510  bl 0x100976ca0  (swift_allocObject)
```
所在函数 fn `0x10006724c`（size 0x918）。注：`w2=#0x7` 为该运行时 ABI 里的对齐参数编码（`swift_allocObject(md, size, alignMask?)`），本轮只记录原文，不对参数语义作断言。

`0x10007803c` 全 binary 只被 `bl` 3 次：`0x100067504`（Slot 分配）、`0x10009388c`（`[Slot]` 数组缓冲分配，`_allocateBufferUninitialized`）、`0x1000edbf8`（`[Slot]` 数组复制，`swift_arrayInitWithCopy`）。

## 3. U-D —— `flags 0x00010051` 逐位（bin 内统计 + 自洽验证）

### 3.1 逐位

`0x00010051 = 0000_0000_0000_0001_0000_0000_0101_0001`

| 位 | 值 | 判据（本轮实测） | 结论 |
|---|---|---|---|
| bit0..4 | `0x11` = 17 | `__swift5_types` 1110 条：kind 只有 16(Class,402) / 17(Struct,481) / 18(Enum,227)，与本描述符 `name=LocalPublicationView`（`r311_field.py` 已确认是 struct 布局）一致 | **Kind = Struct** |
| bit5 (`0x20`) | 0 | 1110 条里**从未置位**（`r322_flags.py`：bit5 n=0） | 与「IsGeneric」不冲突（本 binary 的 types 表里没有泛型类型）；**无法在本 binary 内交叉验证**，标未证实 |
| bit6 (`0x40`) | 1 | 1110 条里置位 1051 条；**未置位的 59 条恰好全部是 hi16 ∈ {0x0002, 0x0006} 的 Clang 导入类型**（`CTFramesetter`/`_NSRange`/`CGRect`/`CFString`/`_xmlNode`/`__sFILE`/`AVMetadataIdentifier`…）⇒ bit6 = 0 ⟺ MetadataInitialization = 2(Foreign) | **bit6 不是「本类型独有」的标志位**（几乎全置位）；其官方名称本轮无 bin 内证据，标未证实（旧称 IsUnique 与数据不符，见 §5 更正 C2） |
| 高 16 位 `0x0001` | 1 | `bits[1:0]` 实测取值只有 0 / 1 / 2，且 **hi16=1 的 125 个 struct 里 104 个的 accessFn 尾指令是 `b 0x10002aad8`（即 `swift_getSingletonMetadata`）；hi16=0 的 312 个 struct 的 accessFn 是 3 条指令的普通访问器**（`adrp x0,<cache>; add x0,x0,#imm; mov x1,#0`） | **MetadataInitialization = 1 (Singleton)** ✔ 与补证 12 §1.1「访问器走 `swift_getSingletonMetadata`」自洽 |

hi16 其它实测置位（供参考，未命名）：
- bit17 (`0x0002`) 见上（Foreign）；bit18 (`0x0004`) 出现在 `0x0006`、`0x0001c...`；
- bit23/24 (`0x0080_0000`/`0x0100_0000`) 只在 Class（各 23 条）；
- bit30/31 (`0x4000_0000`/`0x8000_0000`) 只在 Class（81 / 333 条）。

### 3.2 三个同族类型的 flags 完全相同

`LocalPublicationView 0x1009d7bf0` / `ContinuousEPUBView 0x1009d7c58` / `EbookReaderView 0x1009d7d74` 三者 `flags=0x00010051`，`FieldOffsetVectorOffset=2`（⇒ 槽基址 `metadata+0x10`、每项 4 B），与补证 12 §1.2 一致。

---

## 4. 闭合（本轮）

| # | 项 | 内容 | 关键地址 |
|---|---|---|---|
| **K1** | U-A 赋值方（CEV.onMove） | ① 真闭包：fn `0x100037660`，`0x10003813c ldrsw x8,[x11,#0x40]` → `0x100038144/0x100038148` 取 `0x1000b749c` → `0x10003814c str x9,[x8]` + `0x100038150 ldr x9,[x19,#0x10]` + `0x100038154 str x9,[x8,#8]`；② 空实现：fn `0x10005c9b4` 第一段，`0x10005d730..0x10005d740` → `0x100026be8` + NULL | §1.2 / §1.2b |
| **K2** | U-A 赋值方（LPV.onScroll） | `LocalPublicationView` 构造现场 fn `0x10005c9b4`：`0x10005de90 ldrsw x8,[x24,#0x4c]` → `0x10005de94/0x10005de98` 取 `0x100026be8` → `0x10005dea0 stp x9,xzr,[x8]`（ctx = NULL） | §1.3 |
| **K3** | U-A 回调本体（onScroll） | `0x100026be8` 原字 `d65f03c0` = `ret` ⇒ **空闭包**；同构造里 `onChapterAnchor`/`onToggleControls`/`onEndAttempt` 共用它 | §1.4 A |
| **K4** | U-A 回调本体（onMove） | `0x1000b749c`（原字 `14000001` `b 0x1000b74a0`）→ 前导 `0x1000b74a0..0x1000b74e0`（末条 `0x1000b74dc d65f03c0 ret`）取 `EbookReaderView` 内联值地址放 x20（md 访问器 `0x1000a1a40`/描述符 `0x1009d7d74`，70 字段）→ **`bl 0x100035ed4` = 本体**（x0=`EbookLocation*`，x20=`&EbookReaderView`：读 `[x0]` index + `[x0,#8]` fraction 并做范围/NaN 判据，再按枚举 0..4 分派） | §1.4 B |
| **K5** | 赋值点分布 | `r315_xref.py`：`0x1000b749c` 仅 `0x100038148` 一处 `adrp+add`；47 个访问器函数的字段写配对扫描（`r322_wr4.py`）只有 2 个构造现场（`0x100037660` / `0x10005c9b4`，后者含 CEV 与 LPV 两段）；两个构造点各只有一个 `bl` 调用方（`0x100037634` / `0x100060260`） | §1.5 |
| **K6** | U-B 复核 | Slot class 描述符 `0x1009d79d0`（flags `0x80000050`、parent `0x1009d7988`=Coordinator、accessFn `0x10007803c`、FieldDescriptor `0x100aa284c`、NumFields=10、FOVOffset=10）→ `index: Int` 第 0 字段、偏移 `0x10`；读点 `0x100067e2c ldr x22,[x0,#0x10]` → `0x100067e5c bl 0x10018c3f4`（`Array._checkSubscript`）⇒ 与补证 11 §1.2 一致 | §2 |
| **K7** | U-D | `0x00010051` = Kind 17(Struct) + bit6（1051/1110 置位，缺的 59 条恰为 Clang 导入类型）+ hi16 bit0 = **MetadataInitialization=1 Singleton**（104/125 struct 访问器尾 `b 0x10002aad8` 直证） | §3 |

## 5. 更正

| # | 位置 | 更正内容 | 证据 |
|---|---|---|---|
| **C1** | 补证 12 §7 U-A 第 ① 条「找 `swift_allocObject` 且 size 来自 VWT+0x40 的函数群」 | 该路线**不必要的**：构造现场是「`bl 访问器` → `ldrsw` → `add` → `str/stp`」的**成员逐一赋值**，不走 `swift_allocObject`（LPV/CEV 是值类型，构造在栈/父结构里；`swift_allocObject` 只用于**闭包上下文**，例如 `0x100038004 bl 0x100976ca0` / `0x100060298 bl 0x100976ca0`）。只要把「`ldrsw` → `add` → `str/stp`」配对（`r322_wr4.py`）就能一次抓出全部写点。 | §1.1、§1.2 |
| **C2** | 本轮任务书 / 补证 12 §7 U-D「flags bit6 疑为 IsUnique」 | 按 bin 内 1110 条描述符统计，**bit6 在 1051 条上置位、只有 59 条不置位，而 59 条全是被 Clang 导入的 foreign 类型**（hi16=0x0002/0x0006）；⇒ bit6 不是「唯一/单例」类区分位。真正携带「Singleton」信息的是**高 16 位 bit0**（hi16=0x0001）。 | §3.1 |
| **C3** | 补证 12 §2（U5-B/C/D）后的隐含预期「三处 onScroll 调用会真的落地进度」 | 本 build 的 LPV 构造把 `onScroll` 赋成**空闭包**（`0x100026be8`，`ret`；ctx=NULL），因此 `0x10008253c`/`0x1000827ac`/`0x1000829a8` 三处 `blr` 实际是空操作。若实现方要复刻「LPV 的滚动进度上抛」，不能照抄这条链，需用 CEV 的 `onMove(EbookLocation)` 通道（真闭包 `0x1000b749c`）或自行实现。 | §1.3、§1.4 A |
| **C4** | 补证 12 §7 U-A 的「半闭合：赋值方未找到」 | 已找到（K1/K2）。`LPV.onScroll` 的赋值点唯一；`CEV.onMove` 有**两处**构造点（真闭包 / 空闭包），见 C6。 | §1 |
| **C5（自查）** | 本文 §1.4 B 初稿 | 初稿把 `0x1000b74a0` 的结尾当成 tail `b 0x1000b5a08`，进而把 `0x1000365b4`（`publication-v1` URL 装配）算到 onMove 头上。**错**：`0x1000b74dc` 是 `ret`（原字 `d65f03c0`），`0x1000b74a0` 到 `0x1000b74dc` 结束；`0x1000b74e0` 是另一个 4 字节函数（`b 0x1000b5a08`），而它是 **CEV `onNavigate` 的闭包指针**。已在正文改正。 | §1.4 B；原字 `0x1000b74dc = d65f03c0`、`0x1000b74e0 = 17fff94a` |
| **C6（自查）** | 本文 §0 第 1 行 / §1.2 / §1.5 初稿「`CEV.onMove` 唯一赋值点 = fn `0x100037660`」 | **错**：fn `0x10005c9b4` 在造 LPV **之前**先用 `[x19,#0x68]` 里的 CEV metadata 造了一份 CEV（值基址 x27），并把 `onMove`(+0x40) 写成 `0x100026be8` + NULL（`0x10005d730..0x10005d740`）。⇒ `CEV.onMove` 有**两种**静态赋值：`0x1000b749c`（`0x100037660`）与 `0x100026be8`（`0x10005c9b4`）。已在 §0/§1.2b/§1.5 改正。 | §1.2b；`10005d3d8 ldr x26,[x19,#0x68]`、`10005d730 ldrsw x8,[x26,#0x40]`、`10005d740 stp x9,xzr,[x8]` |

## 6. 未证实 / 下一步

| # | 项 | 现状 | 下一步 |
|---|---|---|---|
| **U-1** | `ContextDescriptorFlags` bit6 的官方名 | 只证了「≠ IsUnique；= 0 ⟺ MetadataInitialization=2(Foreign)」。未在 bin 内找到命名依据（无符号、无源码）。 | 需对照 Swift 运行时源码 `include/swift/ABI/MetadataValues.h`（外部文档）；或在 dyld shared cache 的反汇编里找读数该位的 `swift_...` 函数。 |
| **U-2** | bit23/24/30/31（仅 Class 出现）的语义 | 未证实（本轮只做计数）。 | 若需要：对照 `ClassContextDescriptorFlags` 文档 + 抽样类（如 `0x80010050` 的 51 个）比对是否「有 vtable / 有 override table」。 |
| **U-3** | `0x100035ed4`（onMove 本体）内部完整语义 | 只读到「取 `EbookLocation` 的 index + fraction、`bl 0x10002fe8c` 做上界判断、`bl 0x1001bf3b0` 取另一类型字段偏移后按枚举 0..4 分派」；后面 0x6e0 字节未逐条读完（含若干分支）。 | 若要移植：全量 dump `0x100035ed4..0x1000365b4`，配 `r304_ann.py` 注号，逐块还原分支。 |
| **U-4** | `0x1000365b4`（= `onNavigate` 链 `0x1000b74e0 → 0x1000b5a08 → bl 0x1000365b4`）与「目录跳转」的关系 | 已确认它做 `deletingLastPathComponent` + `appendingPathComponent("publication-v1")` + `standardizedFileURL` + `path` + `String.count`，是**导航（打开 URL）**而非滚动进度链；其返回值/写回点未逐条验证。 | dump `0x1000365b4..0x100036d50` 尾部，找 `swift_beginAccess` + `str`。 |
| **U-5** | LPV 的 `onReady`/`onNavigate`/`onError` 三个真闭包的实体（`0x1000c667c` / `0x1000c288c` / `0x1000c2890`） | 本轮只取了它们的 `b <目标>` 形态（例如 `0x1000c667c: 17fff20d` = `b 0x1000c2eb0`；`0x1000c288c: 14000082` = `b 0x1000c2a94`；`0x1000c2890` 起手 `adrp x2,…`），未展开。 | 按 `b` 目标逐个 dump（每个预计 < 0x400 字节）。 |
| **U-6** | `0x100026be8` 被 118 处 `bl` 的「空函数」身份 | 本轮只确认它是 4 字节 `ret`；118 处 `bl` 里多少是空闭包、多少是零字段类型的 value-witness destroy，未分类。 | 按调用点上下文分类（多数出现在 `bl` 后紧跟 `operator delete` 或 `mov w1` 设置参数处）。 |
| **U-7** | 两处 `ContinuousEPUBView` 构造（`0x100037660` 真闭包版 vs `0x10005c9b4` 空实现版）分别属于哪个视图的 body / 运行时走哪条 | 两个调用方 `0x100037304`（214 条）与 `0x1000601f4`（80 条）内**没有**直接 `adrp+add` 到 `0x1009d7xxx` 类型描述符（描述符可能经寄存器/槽传入），本轮未定名其所属视图类型。 | 对 `0x100037304`/`0x1000601f4` 做 `r304_ann.py` 全量注号，看它们的 `SwiftUI` witness 调用与入参来源；或用 Coordinator 侧的 `parent` 字段反推（`0x100b6dea0`/`0x100b6db30` 槽）。 |

## 7. 脚本（`/tmp/txtr/`，前缀 `r322_`）

| 文件 | 作用 |
|---|---|
| `r322_lib.py` | 用 `r171_lineidx.pkl` 字节偏移按行号读 `full.asm`（`getline/fn_lines/fn_of`）+ u32/s32/cstr 助手 |
| `r322_wr2.py` | 全 binary 流式扫描 `ldrsw xN,[xM,#imm]`（imm 0x10..0x58）→ 40 条内变址 `str/stp`（产出 21578 行，噪声大，仅留档 `r322_wr2_out.txt`） |
| `r322_wr3.py` | 47 个访问器函数内的变址存储配对（中间结果） |
| `r322_wr4.py` | **本轮主力**：47 个访问器函数内 `ldrsw → add xD,xB,xN → str/stp [xD…]` 配对（输出 `r322_wr4_out.txt`，抓出 2 个构造现场） |
| `r322_flags.py` | `__swift5_types` 1110 条描述符 flags 位分布 / 交叉表（U-D） |
| `r322_sites.txt` | 54 个访问器 `bl` 调用点地址 |

复算命令：

```
python3 /tmp/txtr/r322_wr4.py                       # 字段写入配对（构造现场）
python3 /tmp/txtr/r304_ann.py 0x1000380a0 0x1000381f0   # CEV 构造现场闭包写入段
python3 /tmp/txtr/r304_ann.py 0x10005de80 0x10005ded0   # LPV onScroll 写入 4 条
python3 /tmp/txtr/r304_ann.py 0x1000b7490 0x1000b74e0   # onMove 闭包前导
python3 /tmp/txtr/r304_ann.py 0x1000b5a08 0x1000b5a84   # onMove 第 2 段
python3 /tmp/txtr/r322_flags.py                     # flags 位统计
python3 /tmp/txtr/r315_xref.py 0x1000b749c 0x1000c667c 0x1000c288c 0x1000c2890
```

### 一句话可执行结论（给实现方）

1. **TXT/本地发布链路（`LocalPublicationView`）的 `onScroll` 在这份 app 里是空实现**（`0x026be8` = `ret`），别照抄这条回调；要进度上报请走 `ContinuousEPUBView.onMove(EbookLocation)`（真闭包写点 `0x10003814c`，闭包 `0x1000b749c` → 前导 `0x1000b74a0` → 本体 `0x100035ed4`）。注意 CEV 另有一处「空实现」构造（fn `0x10005c9b4`，`0x10005d740`）。
2. **写点**：LPV 在 `fn 0x10005c9b4`（由 `0x100060260` 调用，SwiftUI `Alignment.center` body，唯一）；CEV 有 2 处：`fn 0x100037660`（由 `0x100037634` 调用，`Alignment.topLeading` body，真闭包）+ `fn 0x10005c9b4` 第一段（空闭包）。
3. **`Slot.index` 读点 = `0x100067e2c`（`ldr x22,[x0,#0x10]`）**，用于 `slots[Slot.index]`；`Slot` 字段表 10 项已复核。
4. **`flags 0x00010051`**：Struct + (bit6，非区分位) + high16 bit0 = Singleton metadata；判定「是不是单例 metadata 类型」只看 **hi16 的 bit0**。

