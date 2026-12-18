# TXT 阅读宿主结构 · 补证 5（第 225 轮）：`0x10005bce0` 返回值语义/调用约定/调用点，typeref 记录头对齐样本统计

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。
函数边界一律取自 `/tmp/txtr/r176_fstarts.json`（30460 条）。本轮新增脚本 `/tmp/txtr/r225_*.py`。

> **状态：已完稿**（第 225 轮，单主攻两件事：`0x10005bce0` 返回值语义/调用约定/调用点；`__swift5_typeref` 记录头对齐样本统计）

## 结论先行

1. **`0x10005bce0` 是纯透传垫片，逐条指令已核到原始机器码**（6 条指令 / 24 字节，`r176_fstarts.json` 边界 `0x10005bce0`→`0x10005bcf8`）：`stp x29,x30,[sp,#-0x10]!` / `mov x29,sp` / `bl 0x100973c7c` / `and w1,w1,#0x1` / `ldp x29,x30,[sp],#0x10` / `ret`。**`full.asm` 缺 `ret` 行**，本轮由原始字 `0xd65f03c0` 复原，所以「6 条」而不是 补证4 工具输出的 5 条。
2. **调用约定（本轮新增的硬结论）**：
   - **入参**：垫片在 `bl` 之前**一个字节都不碰 `x0`–`x8`/`v0`–`v7`**（只写 `x29`、`sp` 与内存），⇒ `inputs: _ViewListCountInputs` 的传参形式**完全透传**，本镜像对它零信息。
   - **返回值**：`swiftcc` 双寄存器 —— **`x0` = `Int` 载荷，`x1` = Optional tag（`0` = nil，`1` = some）**；`0x10005bcec: and w1, w1, #0x1`（字 `0x12000021`）只对 tag 做位宽归一化，不动 `x0`。
   - 垫片**不造任何常数**（无 `movz/movk/movn`、无 `ldr/ldp` 读入、无分支），`x0` 与 `x1&1` 全部来自 `bl` 的返回值。
3. **`nil` 还是 `Int`：本镜像不可判定**（补证4 未证实 A 维持）。实现体是外部 SwiftUI 符号（`0x100973c7c: adrp x16,0x100b1b000 / ldr x16,[x16,#0xb58] / br x16` → GOT `0x100b1bb58` → chained-fixup **bind** `_$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ`），`__text` 段内没有它的机器码。§4.3 给出 H1(`nil`)/H2(`1`) 两假设与运行期判别法（读 `0x10005bcec` 处的 `x0`/`x1`），**不得据本报告断言 nil**。
4. **调用点全表（本轮把引用数从「1」补到「108 处见证槽」）**：
   - 指令级：只有 **1 条** `b 0x10005bce0`（在共享跳板 `0x1000c63b0`）。
   - 数据槽 4 字节 rel32：**108 个槽** = 104 个（经跳板 `0x1000c63b0`）+ **4 个直连**（`0x10097dab8`→`EbookTextSearchView`、`0x100980758`→`SystemSwipeBackEnabler`、`0x100983e80`→`ReaderDisplaySettings`、`0x10098f838`→`PageCurlReaderView`）。8 字节绝对指针 / `adrp+add` 取址 / chained-fixup 均 **0**。
   - 取样的 80 个跳板槽解出 **80 个互不相同** 的 app 侧 `View` 宿主类型（`ContentView`、`EbookReaderView`、`PagedEPUBView`、`ReadOnlyPDFView` …）⇒ 这条链是全 app 共用的 SwiftUI 默认实现，对 `TextReaderPageView` 无区分力。
5. **邻簇证据（最硬的一条定性证据）**：`0x10005bce0` 的前两个 4 字节邻居 `0x10005bcd8` / `0x10005bcdc` 分别是 `View._makeView(view:inputs:)` 与 `View._makeViewList(view:inputs:)` 的默认实现尾跳；`ViewModifier` 侧有完全平行的第二簇（`0x10019d3c0` / `0x10019d3c4` / `0x10019d3c8`，后者 6 条指令与 `0x10005bce0` **逐字节相同**）。⇒ 三兄弟的机器码形状差异**只由返回类型解释**（结构体返回→4 字节 `b`；`Int?` 返回→必须 `bl`+掩 tag+`ret`）。
6. **`__swift5_typeref` 记录头对齐（关闭补证4 未证实 B）**：段为 `0x1009ea3e0`..`0x100a92830`。从 `__swift5_fieldmd` 反查出 **1032 个记录起点样本**：`mod 4` = `{0:565, 2:467}`、`mod 8` = `{0:284, 2:227, 4:281, 6:240}` ⇒ **2 字节对齐、无 4/8 字节对齐约定**，记录**变长**（最小 6 字节，间距 6/8/12/10/14…）。三类形态：`01`+rel32（171 条，**171/171** 落 `__TEXT,__constg_swiftt` 上下文描述符）、`02`+rel32（425 条，**425/425** 落 `__DATA_CONST,__got`）、ASCII mangled 名（436 条）。**第四类 `ff 07`+rel32：716 条，100% 指向 `__text` 访问器函数，起点 `mod 4` = `{372,344}`，且 716/716 尾部恒为 `00 00`** ⇒ **`ff 07` 是固定 2 字节头**（补证4 把记录 1 首字节记在落点 +1 是错位一字节；正确起点 = 槽值掩 bit0 的 `0x100a5d07a`）。
7. **`_ViewListCountInputs` 布局仍不可证**（补证4 未证实 C 维持）：3239 条 import 里含 `ListCount` 的只有 4 条**函数**符号，**无**该类型的 `Mn`/`Ma`/fieldmd 描述符；两个调用点又都不碰参数寄存器 ⇒ 字段数/尺寸/传参方式均无法从本镜像反推，本轮不猜。

## 一、`0x10005bce0` 逐条指令（已核对原始机器码）

### 1.1 原始字节（幂等可复现）

`r176_fstarts.json` 边界：`0x10005bce0` 起、下一函数 `0x10005bcf8` 起 ⇒ 函数体 24 字节 = 6 条指令。
文件偏移 `0x10005bce0 - 0x100000000 = 0x5bce0`，`od` 读出的 24 字节：

```
fd 7b bf a9  fd 03 00 91  e5 5f 24 94  21 00 00 12  fd 7b c1 a8  c0 03 5f d6
```

4 字节小端字：

| 地址 | 32 位字 | 反汇编 | 说明 |
|---|---|---|---|
| `0x10005bce0` | `0xa9bf7bfd` | `stp x29, x30, [sp, #-0x10]!` | 建帧，压 fp/lr |
| `0x10005bce4` | `0x910003fd` | `mov x29, sp` | `add x29, sp, #0` 别名 |
| `0x10005bce8` | `0x94245fe5` | `bl 0x100973c7c` | `imm26 = 0x245fe5`，`0x10005bce8 + 0x245fe5*4 = 0x100973c7c` |
| `0x10005bcec` | `0x12000021` | `and w1, w1, #0x1` | 只改 `w1` 低位 |
| `0x10005bcf0` | `0xa8c17bfd` | `ldp x29, x30, [sp], #0x10` | 撤帧 |
| `0x10005bcf4` | `0xd65f03c0` | `ret` | 返回 |

> 注：`full.asm` 漏 `ret` 行（工具链已知缺陷），`r197_dump2.py` 因此只显示 5 条指令；第 6 条 `ret` 由原始字 `0xd65f03c0` 复原。

## 二、`bl` 目标 `0x100973c7c` 是标准 `__stubs` 蹦床（不是本地实现）

`0x100973c7c` 位于 `__TEXT,__stubs`（`0x100971bf4..0x100977348`），3 条指令：

| 地址 | 指令 | 说明 |
|---|---|---|
| `0x100973c7c` | `adrp x16, 0x100b1b000` | 取 GOT 页 |
| `0x100973c80` | `ldr x16, [x16, #0xb58]` | 载 GOT 槽 `0x100b1b000+0xb58 = 0x100b1bb58` |
| `0x100973c84` | `br x16` | 尾跳 |

GOT 槽 `0x100b1bb58` 的 chained-fixup 绑定（`r172_symref.slot_decode`）：
`('bind', '_$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ')`
⇒ 目标 = **SwiftUI 框架** 里 `extension SwiftUI.View { static func _viewListCount(inputs: _ViewListCountInputs) -> Int? }` 的协议扩展默认实现（外部 dylib，本镜像无机器码）。名字来自 `stubmap.json["0x100973c7c"] = "$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ"`。

## 三、调用点全表（三类引用分开计数）

工具 `/tmp/txtr/r225_refs.py`（numpy 单遍扫全盘，4 字节 rel32 覆盖**所有字节偏移**，同时按 `field+(v&~1)` 与 `field+v` 两式计算；外加 8 字节绝对指针、chained-fixup rebase、`adrp_index.txt` 取址三路）。

| 被查目标 | 4 字节 rel32 命中 | 去重槽地址 | 8 字节绝对指针 | adrp+add | chained-fixup | 指令级 `b`/`bl` |
|---|---|---|---|---|---|---|
| `0x10005bce0`（垫片本体） | 8 条（每槽 mask/raw 各 1） | **4**：`0x10097dab8`、`0x100980758`、`0x100983e80`、`0x10098f838` | 0 | 0 | 0 | **1**：`0x1000c63b0: b 0x10005bce0` |
| `0x1000c63b0`（4 字节跳板） | 208 条 | **104** 个槽 | 0 | 0 | 0 | 0（它是 `b` 的源，不是目标） |
| `0x100973c7c`（`__stubs` 蹦床） | — | — | — | — | — | **1**：`0x10005bce8: bl 0x100973c7c`（全镜像唯一调用者） |

⇒ **`0x10005bce0` 的全部入口只有 5 处**：4 个「直连见证槽」+ 1 个共享跳板（后者再被 104 个槽引用）。**没有任何业务代码 `bl` 它**（`rg '\b0x10005bce0\b' /tmp/txtr/full.asm` = 1 行，就是 `0x1000c63b0` 那条 `b`）。

### 3.1 4 个直连见证槽的上下文（与补证3/4 的 `TextReaderPageView` 表同构）

| 槽地址 | 槽内 4 字节 | 落到 | 邻近 4 字节字（±16 字节窗口） |
|---|---|---|---|
| `0x10097dab8` | `28 e2 6d ff` | `0x10005bce0` | `… ff6de230 001a61cd ff6de22c 001a61cd [ff6de228] 001a61cd ff797a90 00010000 00000000 002358f4` |
| `0x100980758` | `88 b5 6d ff` | `0x10005bce0` | `… ff81d848 001a5c8d ff81d890 001a5c8d [ff6db588] 001a5c8d ff81d8d0 00010000 00000000 00234454` |
| `0x100983e80` | `60 7e 6d ff` | `0x10005bce0` | `… ff6d7e68 001a4435 ff6d7e64 001a4435 [ff6d7e60] 001a4435 ff87a240 00010000 00000000 00235efc` |
| `0x10098f838` | `a8 c4 6c ff` | `0x10005bce0` | `… ffa9acb0 001a2aad ffa9acf8 001a2aad [ff6cc4a8] 001a2aad ffa9ad38 00010000 00000000 002314f4` |

**共同外形**（与 `TextReaderPageView : View` 一致性表 `0x10098c2cc` 起完全相同）：8 字节单元 `[rel32 → 代码][表内常量字 C]`，表尾接 `rel32 → 0x001a…/0x0023…`（指向 `__DATA_CONST,__const`）与 `00010000 00000000`。⇒ 这 4 处确实是**一致性表里的见证槽**，槽值直接指向 `0x10005bce0`（跳过跳板）。表内常量 C 每表不同（`0x001a61cd`/`0x001a5c8d`/`0x001a4435`/`0x001a2aad`，`TextReaderPageView` 表是 `0x001a5735`），**C 的语义本轮未定**（见「未证实」）。

### 3.1.1 邻槽与宿主类型（双路交叉验证）

| 槽 | 槽-16 格 | 槽-8 格 | **槽本身** | 槽+8 格 | 宿主类型（槽 `-0x34` 处 rel32 → `__constg_swiftt` 描述符） |
|---|---|---|---|---|---|
| `0x10097dab8` | `→0x10005bcd8` | `→0x10005bcdc` | **→`0x10005bce0`** | `→0x100115550` | `EbookTextSearchView`（描述符 `0x1009d859c`） |
| `0x100980758` | `→0x10019df90` | `→0x10019dfe0` | **→`0x10005bce0`** | `→0x10019e030` | `SystemSwipeBackEnabler`（`0x1009d8c98`） |
| `0x100983e80` | `→0x10005bcd8` | `→0x10005bcdc` | **→`0x10005bce0`** | `→0x1001fe0c8` | `ReaderDisplaySettings`（`0x1009d95a4`） |
| `0x10098f838` | `→0x10042a4d8` | `→0x10042a528` | **→`0x10005bce0`** | `→0x10042a578` | `PageCurlReaderView`（`0x1009dc408`） |

- 「宿主类型」判定法先在 `TextReaderPageView` 上校准：槽 `0x10098c2f0` − `0x34` = `0x10098c2bc` 处的 rel32 正好指向 `0x1009db754`（补证4 已确认的 `TextReaderPageView` 类型上下文描述符）⇒ 该启发式**命中已知答案**，再用于上面 4 行。
- 其中 **2 个表（`EbookTextSearchView`、`ReaderDisplaySettings`）的紧邻两槽就是 `0x10005bcd8`/`0x10005bcdc`**（`_makeView`/`_makeViewList` 默认实现）—— 三个「View 默认实现」见证连号排列，与管理要求的顺序一致；另外 2 个表（`SystemSwipeBackEnabler`、`PageCurlReaderView`）的邻槽指向各自的自定义实现（`0x10019df90…`/`0x10042a4d8…`），只有 `_viewListCount` 这一槽落到 SwiftUI 默认实现。⇒ **这 4 个宿主类型都没有自己写 `_viewListCount`**。


### 3.2 104 个共享跳板槽（前 12 个，`r225_refs.py` 原始输出）

`0x10097b21c`、`0x10097b2f4`、`0x10097bcc0`、`0x10097c998`、`0x10097ca70`、`0x10097cac0`、`0x10097cb10`、`0x10097cb60`、`0x10097cda0`、`0x10097d1cc`、`0x10097d28c`、`0x10097ef30` …（共 104，全部落在 `__TEXT,__const` 的 `0x10097xxxx~0x10098xxxx` 区段，与补证4 的 104 一致）。

### 3.3 同族旁证：`ViewModifier` 版 `_viewListCount` 垫片逐字节同形

`stubmap.json` 里还有第二个 `_viewListCount` 蹦床 `0x100972fe0` = `$s7SwiftUI12ViewModifierPAAE14_viewListCount6inputs4bodySiSgAA01_cfG6InputsV_AgIXEtFZ`（`ViewModifier` 协议扩展默认实现，多一个 `body:` 闭包参数）。它在全镜像里也**只有 1 个 `bl` 调用者**，该调用者是一个**逐指令同形**的转发垫片：

| 地址 | 原始字 | 指令 |
|---|---|---|
| `0x10019d3c8` | `a9bf7bfd` | `stp x29, x30, [sp, #-0x10]!` |
| `0x10019d3cc` | `910003fd` | `mov x29, sp` |
| `0x10019d3d0` | `941f5704` | `bl 0x100972fe0` |
| `0x10019d3d4` | `12000021` | `and w1, w1, #0x1` |
| `0x10019d3d8` | `a8c17bfd` | `ldp x29, x30, [sp], #0x10` |
| `0x10019d3dc` | `d65f03c0` | `ret` |

⇒ 「`bl <外部 Int? 默认实现>` + `and w1,w1,#0x1` + `ret`」不是本函数特例，而是**本镜像里对 `SiSg`（`Int?`）返回值协议扩展垫片的标准形状**（两处 `bl` 目标不同、参数个数不同（1 个 vs 2 个），机器码却完全一致）。

## 四、调用约定：参数寄存器全透传，返回 `x0`=Int 载荷 + `x1`=Optional tag

### 4.1 参数（入口）

逐指令核对结论：`0x10005bce0..0x10005bcf4` 这 6 条指令里，**写寄存器的只有** `x29`（`mov x29, sp`）、`sp`（`stp/ldp` 的 pre/post-index）与 `w1`（`and`，发生在 `bl` 之后）。

| 寄存器 | 是否被垫片触碰 |
|---|---|
| `x0`–`x7`（整数/指针参数） | **否**（`bl` 之前无任何写的指令） |
| `x8`（Swift 间接返回值/上下文寄存器） | **否** |
| `v0`–`v7`（浮点参数） | **否** |
| `x29`/`x30`/`sp` | 是（标准建帧/撤帧） |

⇒ **所有可能的实参寄存器原样送进被调者**。所以：`inputs: _ViewListCountInputs` 到底占几个寄存器、还是以指针形式传入，**这个垫片一个字节都不透露**（这正是下文「未证实 C」无法静态闭合的直接原因）。

### 4.2 返回（出口）

| 事实 | 依据 |
|---|---|
| 返回类型是 `Swift.Optional<Swift.Int>`（`Int?`） | stub mangled 名尾段 `SiSg`：`Si` = `Swift.Int`，`Sg` = Optional 后缀；`stubmap.json["0x100973c7c"]` 与 GOT bind `_$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ` 双证 |
| 载荷在 `x0`、 discriminating tag 在 `x1` | `swiftcc` 多值返回按 `x0, x1, …` 顺序；`Optional<Int>` 的两字（`Int` 64 位 + tag）无法压进单寄存器（`Int` 无 spare bits），故占 2 个整型返回寄存器 |
| `x1` 的低位就是「nil / some」判别位，且**只有 bit0 有意义** | `0x10005bcec: and w1, w1, #0x1`（字 `0x12000021`，32 位 AND 立即数，`immr=0, imms=1` ⇒ 掩码 `0x1`）；该指令只改 `w1`/`x1`，不动 `x0` |
| 掩位是**归一化**，不是构造 | 被调者（SwiftUI）允许在 tag 寄存器高位留垃圾；垫片把它收敛到 0/1，`0 = none（nil）`、`1 = some` |
| 垫片**不产生任何常数值** | 6 条指令内无 `movz/movk/movn/orr lsl`，无 `ldr/ldrb/ldp` 读入，无 `cbnz/cmp/csel` 分支；`x0` 的唯一来源是 `bl` 的返回值 |

**返回值语义闭合到「原样透传 SwiftUI 默认实现」**：`x0` 与 `x1&1` 都来自 `0x100973c7c` 那次调用，垫片只是做了 tag 归一化后 `ret`。

### 4.3 `nil` 还是某个 `Int`：本镜像**不可判定**（结论性说明）

| 能证到的 | 不能证到的 |
|---|---|
| 实现体是 **外部符号**：`0x100973c7c: adrp x16,0x100b1b000 / ldr x16,[x16,#0xb58] / br x16` ⇒ GOT `0x100b1bb58` ⇒ chained-fixup **bind** `_$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ`（SwiftUI dylib）。`__text` 段到 `0x100971bf4` 为止，本镜像**没有该函数的机器码** | 具体返回值（`nil` 还是 `1`/其它 `Int`） |

**返回值对 108 个一致性是同一个**（本轮统计）：`_viewListCount` 这条要求的见证槽在本镜像共 **108 处**指向同一条链 —— 104 处经共享跳板 `0x1000c63b0`，4 处直连 `0x10005bce0`。取样的 80 个跳板槽全部解出**互不相同**的宿主类型（`ContinuousEPUBView`、`LocalPublicationView`、`EbookReaderView`、`EbookPreviewView`、`ReadOnlyPDFView`、`EbookSettingsPanel`、`EPUBNoteEditor`、`EPUBMarksLibraryView`、`EPUBSavedMarksDestination`、`PagedEPUBView`、`EPUBAutoScrollBridge`、`ContentView`、`CompactMainTabBar`、`BookClosingTransitionOverlay` …），4 个直连槽分属 `EbookTextSearchView` / `SystemSwipeBackEnabler` / `ReaderDisplaySettings` / `PageCurlReaderView`。

> **两个互斥假设（均未证实）**
> - **H1（nil）**：默认实现 `return nil`（语义 =「无法静态计数，请回退到构树」）。支持理由：这 108 个宿主里既有叶视图也有复杂容器（`ReaderDisplaySettings`、`PagedEPUBView`、`EbookReaderView`），任何具体常数 `k` 对「body 展开后 ≠ k 个元素」的类型都是错的，而 `nil` 对全部 108 个都安全；协议要求返回 `Int?`（带 Optional）本身就是为了让「不知道」可表达。
> - **H2（常数 1）**：默认实现 `return 1`（语义 =「本类型在本层贡献 1 个列表元素」）。不能排除：`View` 的默认 `body` 展开确实只产出 1 个元素。
> - 判别只能靠运行期：断在 `0x10005bce8`（`bl` 前，取入参）/ `0x10005bcec`（`bl` 后，读 `x0` 与 `x1`），任一走 `_viewListCount` 的 SwiftUI 构树流程都会命中；`x1 == 0` ⇒ nil，`x1 == 1` ⇒ `x0` 为具体 `Int`。
> - 补证4 §1.4 的「极可能 return nil」在本轮**维持为推断**，不升级为结论。

## 五、同族垫片簇：`0x10005bcd8` / `0x10005bcdc` / `0x10005bce0`（View 三条「默认实现」要求）

4 个直连槽的表内**邻槽**解出了 `0x10005bce0` 的兄弟姐妹，这是「`0x10005bce0` 只是 SwiftUI `View` 协议扩展默认实现转发器」的最硬证据（同一张一致性表里并排出现 `_makeView`/`_makeViewList`/`_viewListCount` 三条要求的见证）：

| 地址 | 机器码 | 目标与语义 |
|---|---|---|
| `0x10005bcd8` | `b 0x100973bbc`（4 字节尾跳） | stub → GOT `0x100b1ba90` → bind `_$s7SwiftUI4ViewPAAE05_makeC04view6inputsAA01_C7OutputsVAA11_GraphValueVyxG_AA01_C6InputsVtFZ` = `View._makeView(view:inputs:)` 默认实现 |
| `0x10005bcdc` | `b 0x100973bc8` | stub → GOT `0x100b1ba98` → bind `_$s7SwiftUI4ViewPAAE05_makeC4List4view6inputsAA01_cE7OutputsVAA11_GraphValueVyxG_AA01_cE6InputsVtFZ` = `View._makeViewList(view:inputs:)` 默认实现 |
| `0x10005bce0` | 见 §1.1（`bl` + `and w1` + `ret`） | stub → GOT `0x100b1bb58` → bind `_$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ` = `View._viewListCount(inputs:)` 默认实现 |

- 前两条返回类型是结构体（`_ViewOutputs`/`_ViewListOutputs`），**无需后处理**，所以编译成 4 字节 `b`；第三条返回 `Int?` 需要把 tag 掩到 1 位，**不能**用尾跳，于是长成 `stp/mov/bl/and/ldp/ret` 6 条。三条的形状差异**完全由返回类型解释**。
- `ViewModifier` 侧有完全平行的第二条簇：`0x10019d3c0: b 0x100972fc8`（`ViewModifier._makeView(modifier:inputs:body:)` 默认实现）、`0x10019d3c4: b 0x100972fd4`（`_makeViewList`）、`0x10019d3c8..0x10019d3dc`（`_viewListCount(inputs:body:)` 的 6 条同形垫片）。两处 `_viewListCount` 垫片的 6 条指令机器码**逐字节相同**（`a9bf7bfd 910003fd 941f5704→/94245fe5 12000021 a8c17bfd d65f03c0`）。
- 结论：**`TextReaderPageView` 没有自己实现 `_viewListCount`；它的见证槽（`0x10098c2f0` → 跳板 `0x1000c63b0` → `0x10005bce0`）走的是一条全 app 共用的 SwiftUI 默认实现链**（补证4 §一.2 的结论在本轮由「邻槽/邻簇」再次独立佐证）。

## 六、`__swift5_typeref` 记录头对齐：采样统计（关闭补证4 未证实 B）

### 6.1 方法与可达性边界

- `__swift5_typeref` 段区间：`0x1009ea3e0` .. `0x100a92830`（size `0xa8450` = 689232 字节，`r182_lib.secs`）。
- 段内**没有长度表也没有索引**，是「mangled 名 / 符号引用」自定界串流。要拿到「编译器认定的记录起点」，最可靠的办法是从**引用方**取偏移：`__swift5_fieldmd`（`0x100aa1cb4`..`0x100ab4e04`）里的每条 `FieldRecord` 第 2 字就是 `MangledTypeName` 的**段内相对偏移**，`target = 字段地址 + (int32)值`。
- `/tmp/txtr/r225_typeref.py` 线性解析 fieldmd：解出 **1138 个 field descriptor**、**3640 条字段类型引用**、去重后 **1032 个 typeref 记录起点**（线性解析有 1422 次 4 字节回退（遇到非法 kind/记录宽度就前移 4 字节重试），故这只是**样本**，不是全量 —— 本轮只需样本统计）。

### 6.2 对齐统计（1032 个起点）

| 统计量 | 结果 |
|---|---|
| 起点 `mod 4` | `{0: 565, 2: 467}` —— **无奇数地址**，但**近一半只对齐到 2 字节** |
| 起点 `mod 8` | `{0: 284, 2: 227, 4: 281, 6: 240}` —— 近均匀，**没有任何 4/8 字节对齐约定** |
| 记录首字节分布 | `02`×425、`S`(0x53)×347、`01`×171、`y`(0x79)×68、`x`(0x78)×11、`B`(0x42)×4、`q`(0x71)×4、`0b`×1、`2`(0x32)×1 |
| 相邻起点间距 | `6`×149、`8`×81、`12`×79、`10`×74、`14`×65、`16`×54、`18`×46、`20`×40、`22`×31、`24`×26 ⇒ **变长，最小 6 字节，恒为偶数** |

⇒ **结论 1：`__swift5_typeref` 的记录是 2 字节对齐的变长串流**，任何「按 4 字节对齐线性扫描」的做法都会漏/错位；读记录只能靠引用方给的起点或先解析 mangled 名。

### 6.3 三类记录形态（样本 12 条）

| 记录起点 | 头（形态） | 字段地址 → 目标 | 目标区段 / 串 |
|---|---|---|---|
| `0x1009ea526` | ASCII（无 kind 字节） | — | `So6NSLockC…`（`NSLock`） |
| `0x1009ea532` | ASCII | — | `SDySS…`（`[String: …]`） |
| `0x1009ea5a0` | ASCII | — | `SDyS2SG…` |
| `0x1009ea5c6` | ASCII | — | `Say…`（`[…]`） |
| `0x100a5d008` | `01`（1 字节 kind） | `0x100a5d009` → `0x1009db6b8` | `__TEXT,__constg_swiftt`（上下文描述符） |
| `0x100a5d00e` | `02`（1 字节 kind） | `0x100a5d00f` → `0x100b1e430` | `__DATA_CONST,__got`（间接槽） |
| `0x100a5d016` | `02` | `0x100a5d017` → `0x100b1a928` | `__got` |
| `0x100a926c4` | `02` | `0x100a926c5` → `0x100b1d280` | `__got` |
| `0x100a927a2` | `02` | `0x100a927a3` → `0x100b1d828` | `__got` |
| `0x100a92818` | `01` | `0x100a92819` → `0x1009ea2e4` | `__constg_swiftt`（注意：落在**本段内**的上下文描述符） |

**`01` / `02` 两类语义的统计验证（1032 条全样本，无例外）**：

| 形态 | 条数 | rel32 目标 |
|---|---|---|
| `01` + rel32 | **171** | **171 / 171 全部落在 `__TEXT,__constg_swiftt`**（上下文描述符；直接相对引用） |
| `02` + rel32 | **425** | **425 / 425 全部落在 `__DATA_CONST,__got`**（间接：GOT 槽由 dyld 绑定到外部描述符） |
| ASCII mangled 名 | 435 | 段内串，NUL 结尾，后补 `00` 到偶数地址（首字节 `S`347 / `y`68 / `x`11 / `B`4 / `q`4 / `2`1） |
| 首字节 `0x0b` | 1 | 未定性（样本中唯一一条既非 ASCII 也非 `01`/`02` 的记录，见「未证实」） |

> 计数闭合：`02`425 + `01`171 + ASCII 435 + `0x0b`1 = **1032** ✓

⇒ **结论 2**：`01` = 「直接相对指针 → 上下文描述符」，`02` = 「相对指针 → GOT 槽 → 上下文描述符」。这与补证4 §2.4 把 `0x1009eadcb`（`02`）解成 GOT 绑定的读法一致，且现在是 **171/171 + 425/425 无例外的统计**。

### 6.4 第四类：`ff 07` + rel32（2 字节头）—— 716 条，补证4 未证实 B 关闭

`/tmp/txtr/r225_ff07.py` 在整段 `__swift5_typeref` 里扫 `ff 07` 且后随 rel32 落入 `__text` 的记录：

| 统计量 | 结果 |
|---|---|
| 记录数 | **716** 条（目标 **100% 落在 `__TEXT,__text`**，无一条落 `__got`） |
| 起点 `mod 4` | `{0: 372, 2: 344}`（无奇数） |
| 起点 `mod 8` | `{0: 174, 2: 178, 4: 198, 6: 166}`（近均匀） |
| 记录后 2 字节 | **716/716 都是 `00 00`**（即每条占 6 字节记录 + 2 字节零填充 = 8 字节槽） |
| 去重目标 | **614** 个；复用 top：`0x10008c8e8`×18、`0x100029054`×12、`0x1000c67c4`×11、`0x100485e78`×9、`0x100484d2c`×8、`0x100484dc0`×8、`0x10002b490`×7、`0x10066b540`×7 |

样本（前 12 条原始输出）：

```
0x1009ea632  mod4=2 mod8=2  rel32@0x1009ea634 → 0x100027d88   | ..T.c...$s
0x1009ea6ee  mod4=2 mod8=6  rel32@0x1009ea6f0 → 0x100028f8c   | ....c.....
0x1009ea6f6  mod4=2 mod8=6  rel32@0x1009ea6f8 → 0x100028fb8   | ....c.....
0x1009ea6fe  mod4=2 mod8=6  rel32@0x1009ea700 → 0x100028fe4   | ....c...$s
0x1009ea722  mod4=2 mod8=2  rel32@0x1009ea724 → 0x100029010   | ....c.....
0x1009ea72a  mod4=2 mod8=2  rel32@0x1009ea72c → 0x100029054   | ..(.c...$s
0x1009ea746  mod4=2 mod8=6  rel32@0x1009ea748 → 0x100029060   | ....c.....
0x1009ea74e  mod4=2 mod8=6  rel32@0x1009ea750 → 0x10002908c   | ..<.c.....
0x1009ea756  mod4=2 mod8=6  rel32@0x1009ea758 → 0x1000290b8   | ..`.c.....
0x1009ea75e  mod4=2 mod8=6  rel32@0x1009ea760 → 0x1000290e4   | ....c.....
0x1009ea766  mod4=2 mod8=6  rel32@0x1009ea768 → 0x100029110   | ....c.....
0x1009ea76e  mod4=2 mod8=6  rel32@0x1009ea770 → 0x10002913c   | ....c.....
```

**关闭 补证4 未证实 B（2 字节头 vs 1 字节 kind + 前置 0xff）**：
- 716/716 条记录都是「`ff 07` 紧邻 + 4 字节 rel32 + `00 00`」，`ff` **不是**前一条记录的残尾或偶然填充——它在同一位置（记录首字节）固定出现 716 次。
- 对照写 `01`/`02` 记录（`01`+rel32+1 字节 `00` 填充）：`02` 记录 5+1=6 字节，`ff 07` 记录 6+2=8 字节，两者都收在偶地址。
- ⇒ **裁定：`0xff 0x07` 是这类记录的 2 字节头**（小端 u16 = `0x07ff`，或「0xff 标记 + 0x07 子类型」两种读法都成立，见「未证实」）；补证4 把记录 1 的首字节记在落点 **+1**（`0x100a5d07b` 的 `07`）是**错位一字节**的读法，正确起点是槽值掩 bit0 得到的 `0x100a5d07a`。（另：这类记录的目标 100% 是 `__text` 里的**取址/访问器函数**，与 `01`/`02` 指向描述符/ GOT 的语义不同 —— 与补证4 §2.3「`0x10008c8e8` 返回 GOT 槽里的 witness table」一致。）

### 6.5 三条 `TextReaderPageView` 相关记录的正确定位（更正 补证4 §2.2 的字段地址）

| 记录起点 | 头 | rel32 字段地址 | 目标 | 补证4 的写法 |
|---|---|---|---|---|
| `0x100a5d05e` | `ff 07` | `0x100a5d060` | `0x100029054` | 未列 |
| `0x100a5d06a` | `ff 07` | `0x100a5d06c` | `0x1003b3de0` | 「`0x100a5d068` → `0x1003b3de0`」（字段地址少 4 字节） |
| `0x100a5d072` | `ff 07` | `0x100a5d074` | `0x1003b3e24` | 「`0x100a5d070` → `0x1003b3e24`」（同上） |
| `0x100a5d07a` | `ff 07` | `0x100a5d07c` | `0x10008c8e8` | 「`0x100a5d078` → `0x10008c8e8`」，并把记录首字节记在 `0x100a5d07b` |
| `0x100a5d09a` | `ff 07` | `0x100a5d09c` | `0x1003b3e68` | 正确（`0x100a5d09c`） |
| `0x1009eadd0` | `ff 07` | `0x1009eadd2` | `0x10008c8f4` | 未列 |
| `0x1009eadd8` 起 | ASCII | — | `"$s7SwiftUI19UIViewRepresentableP"` | 正确 |

（`0x100a5d088` 的 `"$s7SwiftUI4ViewP"` 是 ASCII 记录，补证4 §2.1 的读法正确。）

## 七、`_ViewListCountInputs` 布局：本镜像**无任何可用证据**（补证4 未证实 C 维持）

| 检查 | 结果 |
|---|---|
| 3239 条 import（`r172_symref.IMPORTS`）里含 `ListCount` 的 | 只有 4 条，**全是函数符号**：`_$s7SwiftUI4ViewP14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZTq`（要求描述符）、`_$s7SwiftUI4ViewPAAE14_viewListCount…FZ`（默认实现）、`_$s7SwiftUI12ViewModifierP14_viewListCount6inputs4body…Tq`、`_$s7SwiftUI12ViewModifierPAAE14_viewListCount6inputs4body…FZ` |
| 该类型的 metadata / witness / 字段描述符 import（`…_ViewListCountInputsVMn` / `Ma` / `N`） | **0 条** |
| 本镜像 `__swift5_fieldmd` / `__constg_swiftt` 里是否有它的 field descriptor | 无（该类型定义在 SwiftUI dylib，本镜像只有它的**名字**，无描述符） |
| 两个调用点能否反推尺寸/传参 | **不能**：`0x10005bce8` 与 `0x10019d3d0` 两处垫片都**一个字节不碰** `x0`–`x8`（§4.1、§3.3） |

⇒ `_ViewListCountInputs` 的字段数/字段类型/尺寸/是否以指针传递，**在本镜像里不可判定**；本轮不猜。唯一可记录的事实：它只以**参数类型的 mangled 名**形式出现在两个外部符号里（`…14_viewListCount6inputsSiSgAA01_ceF6InputsV_t…`，其中 `7SwiftUI` 是长度前缀 7 + 标识符 `SwiftUI`，说明定义在外部模块 SwiftUI 而非本 app 模块），label 是 `inputs:`，返回 `Swift.Int?`；本镜像对它有**名字**、无**描述符**。

## 八、更正（对旧报告）

| 编号 | 旧口径 | 本轮更正 | 依据 |
|---|---|---|---|
| 更正 补证4 §2.3 / §2.5（未证实 B 的裁定） | 「记录 1 的首字节落在落点 +1（`0x100a5d07b` 的 `07`）；1 字节 kind 还是 2 字节标签 `0x07ff` 不能确定」 | **记录 1 起点 = `0x100a5d07a`**（= 槽值 `0x000d0dab` 掩 bit0 后的落点），**头 2 字节固定 `ff 07`**；`ff` 不是残尾：同类记录 716/716 都带 `ff 07` 前缀。**「1 字节 kind」读法被否证**；剩下的只是「u16 `0x07ff`」还是「`0xff` 标记 + `0x07` 子类」的命名分歧（不影响任何结论） | §6.4 |
| 更正 补证4 §2.2 记录字段地址 | 4 条记录的地址写成 `0x100a5d068 / 070 / 078`（以及把 `0x100a5d07b` 当首字节） | 正确三元组：记录起点 `0x100a5d06a / 072 / 07a`，头 `ff 07`，rel32 字段 `0x100a5d06c / 074 / 07c`（原记录普遍少算 2~4 字节） | §6.5 |
| 补充 补证4 §一.1「`0x10005bce0` 本体只有 1 处引用」 | 「`rg` = 1 行，没有第二个入口」 | **入口不止 1 处**：除跳板那条 `b`，还有 **4 个直连见证槽**（`0x10097dab8` → `EbookTextSearchView`、`0x100980758` → `SystemSwipeBackEnabler`、`0x100983e80` → `ReaderDisplaySettings`、`0x10098f838` → `PageCurlReaderView`）。补证4 的「1 行」只统计了**指令级**引用，漏掉了 4 字节数据槽引用 | §3、§3.1 |
| 补充 补证4 §1.2「纯转发」 | 只说「无常数装载」 | 更精确：**参数寄存器 `x0`–`x8` 全部未被触碰**（逐指令核验），所以垫片对 `inputs` 的传参形式零信息；返回侧只有 `w1` 被掩 1 位 | §4.1 |
| 更正 补证4 §1.3-④ 口径 | 「`0x10005bce0` 不是本类型专属（104 个槽共用跳板）」 | 数字扩展为 **108 处见证槽**（104 经跳板 + 4 直连），且取样 80 个跳板槽解出的宿主类型**互不相同** | §4.3 |

## 九、未证实（本轮）

1. **`0x10005bce0` / SwiftUI 默认实现的返回值到底是 `nil` 还是某个 `Int`**（补证4 未证实 A 维持）：实现体在 SwiftUI dylib，本镜像只有 `__stubs` 蹦床 + GOT bind。§4.3 给了两个互斥假设与判别方法（`0x10005bcec` 处读 `x0`/`x1`）。**不得据本报告断言 nil**。
2. **`_ViewListCountInputs` 的布局**（补证4 未证实 C 维持）：本镜像无该类型的描述符/字段 md，两个调用点又不碰参数寄存器（§七）。要闭合只能取 SwiftUI 的 `.swiftinterface` / dylib 元数据或运行期读寄存器。
3. **`ff 07` 头的语义命名**：已证「2 字节固定前缀」，未证它是「u16 kind = 0x07ff」还是「0xff = 符号引用标记 + 0x07 = SymbolicReferenceKind」。同理目标 100% 是 `__text` 访问器函数这一族的**语义名**（“witness accessor function reference”）是推断（依据：复用最高的 `0x10008c8e8` 已被补证4 解为「返回 `Swift.Never : SwiftUI.View` witness table 的取址函数」），未在 Swift 源码层面核对。
4. **一致性表 8 字节单元的第二个字（表内常量 C，如 `0x001a5735` / `0x001a61cd`）的语义**：本轮只记录「每表恒定、紧随见证槽、`mask bit0` 后指向 `__DATA_CONST,__const`」这一事实（如 `0x10098c2cc + 0x1a5735 = 0x100b31a01 → 0x100b31a00`），未定性它是 `RelativeIndirectablePointer` 还是别的。**不影响本轮任何结论**（见证槽位置靠 `-0x34 → 类型上下文描述符` 交叉验证）。
5. **动态是否被激活**（补证4 未证实 E 维持）：本轮只做了静态引用计数，未做运行期验证（本机无运行环境）。
6. 补证3 未证实 D（14 处 typeref 引用与构造点的关系）本轮未动。

## 复现脚本（本轮新增）

| 脚本 | 作用 |
|---|---|
| `/tmp/txtr/r225_refs.py <target...>` | 单遍 numpy 扫全盘 4 字节 rel32（含非对齐、`field+(v&~1)` 与 `field+v` 两式）+ 8 字节绝对指针 + chained-fixup rebase + `adrp_index.txt` 取址。本轮跑 `0x10005bce0`、`0x1000c63b0`（单次约 3 分钟，iSH 内存紧，chunk 取 `1<<20`） |
| `/tmp/txtr/r225_typeref.py` | 线性解析 `__swift5_fieldmd` 取 typeref 记录起点 → 对齐/首字节/间距统计 + 15 条样本 |
| `/tmp/txtr/r225_ff07.py` | 扫 `ff 07`+rel32 记录（716 条）：对齐统计、目标区段、复用 top、12 条样本、尾部 2 字节分布 |
| `/tmp/txtr/r225_wit.py <slot>` | 见证槽 → 所属 witness table 起点（本轮的「所属类型」最终改用更稳的启发式：槽地址 `-0x34` 处的 rel32 → `__constg_swiftt` 上下文描述符 → 类型名） |

复用：`r197_dump2.py`（函数注解 dump）、`r172_symref.slot_decode`（GOT 槽 → bind 名 / rebase）、`r182_lib.secs`（区段判定）、`stubmap.json`（`__stubs` 名）、`r176_fstarts.json`（函数边界）。



