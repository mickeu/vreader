# TXT 阅读宿主结构 · 补证 2（第 173 轮）

## 本轮挑的两条未闭合项（原文照录）

来源：`TXT-阅读宿主结构-补证.md` §未证实 第 1、2 条（该节编号最靠前的两条）

**第 1 条原文：**
> 1. **witness 表到 Swift 协议要求名的一一映射**：`makeUIView/updateUIView/makeCoordinator` 是按「行为 + ABI（swiftself=x20、初始化调用序列）」认定，未解出 `__swift5_proto` 的 conformance descriptor → requirement 名。`0x100415d44`、`0x10007b64c`、`0x100078088` 等 8 个槽位业务名未证实。

**第 2 条原文：**
> 2. **谁构造 `TextReaderPageView` 并传入 `0x1003a16d4`**：无 direct `bl` 到 `0x1003a16d4/0x1003a1778`（只有 `__TEXT.__const` 的相对表项 `0x10098c338/0x10098c340`）；`ReaderPagedSurfaceView` / `PageCurlContentUIView` 里哪个 SwiftUI body 产出该值未闭合。

已知前提（前轮已落盘，本轮不改写）：
- `TextReaderPageView` desc `0x1009db754`，fielddesc `0x100aa8af8`，metadata `0x100b2de00`，VWT size `0x100b2ddd0/0x100b2ddd8 = 0x128`。
- witness 相对表项（`__TEXT.__const`，4-byte relative）：`0x10098c338 → 0x1003a16d4`、`0x10098c340 → 0x1003a1778`、`0x10098c348 → 0x100415d44`、`0x10098c350 → 0x1003a17c8`；另有 `0x10098c358..0x10098c380` 六个槽位 → `0x10007b64c/0x100078088/0x10007b654/0x10007b658/0x1000c63b4/0x1000c63e4`。
- 表头区：`0x10098c308 → 0x100b31a31`（协议描述）、`0x10098c30c → 0x1009db754`（TextReaderPageView 描述符）。

---

## 一、第 1 条：witness 槽 → SwiftUI 协议要求名（已闭合）

### 1.1 纠错：这不是「4-byte 相对 witness 表」，而是 conformance descriptor 内的「要求-见证」成对表

前轮记录「witness 相对表项（`__TEXT.__const`，4-byte relative）」的读法不完整。本轮按 `__swift5_proto` 回溯后确认：**`0x10098c308` 本身就是 `TextReaderPageView : SwiftUI.UIViewRepresentable` 的协议一致性描述符（ProtocolConformanceDescriptor）**，其后紧跟「协议要求描述符 + 见证实现」成对表（每项 8 字节：前 4 字节 = 要求描述符的相对可间接指针（bit0=1 表示间接），后 4 字节 = 见证的相对指针）。

**依据（`__swift5_proto` 反查）：**

| 地址 | 4 字节原文 | 中文解释 |
|---|---|---|
| `0x100ac3bfc` | `0xffa4…`（rel32 → `0x10098c308`） | `__swift5_proto` 第 N 条记录指向 `0x10098c308`，即 `TextReaderPageView` 的某个一致性描述符。全节共 9 条记录落在 `0x10098c200..0x10098c3f8`（`0x100ac3be8/3bec/3bf0/3bf4/3bf8/3bfc/3c00/3c04/3c08`），其中 `0x100ac3bfc → 0x10098c308` |

**描述符头（`0x10098c308`..`0x10098c318` 共 0x14 字节）：**

| 地址 | 4 字节原文 | 目标/解释 |
|---|---|---|
| `0x10098c308` | `0x001a5729` | +0x1a5729 = `0x100b31a31`；bit0=1（间接）→ 槽 `0x100b31a30`，dyld 绑定符号 `_$s7SwiftUI19UIViewRepresentableMp` = `SwiftUI.UIViewRepresentable` 协议描述符 |
| `0x10098c30c` | `0x0004f448` | = `0x1009db754` = `TextReaderPageView` 类型上下文描述符（一致性类型） |
| `0x10098c310` | `0x00000000` | 保留/0 |
| `0x10098c314` | `0x00030000` | 一致性标志字（kind/元数据种类等位域） |
| `0x10098c318` | `0x0000000d` | **条目数 = 13**（= 后随 13 对「要求, 见证」） |

### 1.2 解码规则（可复现）

- 要求字段在 `A`（4 字节值 `v`）：目标 = `A + (v & ~1)`；`v & 1 = 1` 表示该目标是 8 字节绑定槽（dyld chained-fixup BIND，`r171_fixups.pkl` 已解出符号名）。
- 见证字段在 `A`：目标 = `A + signed32(v)`（直接相对指针）。
- 验证：`0x10098c334` 值 `0x001a571d`，`& ~1` = `0x1a571c`，`0x10098c334 + 0x1a571c = 0x100b31a50` = `makeUIView` 要求槽，与 `0x10098c338` 的见证 `0x1003a16d4` 配对，与第 4 行一致。

### 1.3 13 对要求-见证全表（`0x10098c31c`..`0x10098c383`）

| # | 要求槽地址 | 要求槽符号（绑定名） | 语义（demangle） | 见证字段地址 | 见证原文 | 见证目标 |
|---|---|---|---|---|---|---|
| 1 | `0x10098c31c`→`0x100b31a38` | `_$s7SwiftUI19UIViewRepresentablePAA4ViewTb` | 一致性描述符 `UIViewRepresentable : View` | `0x10098c320` | `0x000d0d7b` | `0x100a5d09b`（typeref 记录） |
| 2 | `0x10098c324`→`0x100b31a40` | `_$s10UIViewType7SwiftUI0A13RepresentablePTl` | 关联类型描述符 `UIViewType` | `0x10098c328` | `0x000d0b3b` | `0x100a5ce63` → 首字 `0xfff7e6dd` → **`0x1009db540` = `CoreTextPageUIView` 描述符** |
| 3 | `0x10098c32c`→`0x100b31a48` | `_$s11Coordinator7SwiftUI19UIViewRepresentablePTl` | 关联类型描述符 `Coordinator` | `0x10098c330` | `0x000d0aff` | `0x100a5ce2f` → 首字 `0xfff7e6d5` → **`0x1009db504` = `TextReaderPageView.Coordinator` 描述符** |
| 4 | `0x10098c334`→`0x100b31a50` | `_$s7SwiftUI19UIViewRepresentableP04makeC07context0C4TypeQzAA0cD7ContextVyxG_tFTq` | 要求 `makeUIView(context:)` | `0x10098c338` | `0xffa1539c` | `0x1003a16d4` ✓（前轮认定） |
| 5 | `0x10098c33c`→`0x100b31a58` | `_$s7SwiftUI19UIViewRepresentableP06updateC0_7contexty0C4TypeQz_AA0cD7ContextVyxGtFTq` | 要求 `updateUIView(_:context:)` | `0x10098c340` | `0xffa15438` | `0x1003a1778` ✓ |
| 6 | `0x10098c344`→`0x100b31a60` | `_$s7SwiftUI19UIViewRepresentableP09dismantleC0_11coordinatory0C4TypeQz_11CoordinatorQztFZTq` | 静态要求 `dismantleUIView(_:coordinator:)` | `0x10098c348` | `0xffa899fc` | **`0x100415d44`** |
| 7 | `0x10098c34c`→`0x100b31a68` | `_$s7SwiftUI19UIViewRepresentableP15makeCoordinator0F0QzyFTq` | 要求 `makeCoordinator()` | `0x10098c350` | `0xffa15478` | `0x1003a17c8` ✓ |
| 8 | `0x10098c354`→`0x100b31a70` | `_$s7SwiftUI19UIViewRepresentableP19_identifiedViewTree2inAA011_IdentifiedfG0O0C4TypeQz_tFTq` | 要求 `_identifiedViewTree(in:)` | `0x10098c358` | `0xff6ef2f4` | **`0x10007b64c`** |
| 9 | `0x10098c35c`→`0x100b31a78` | `_$s7SwiftUI19UIViewRepresentableP12sizeThatFits_6uiView7contextSo6CGSizeVSgAA08ProposedI4SizeV_0C4TypeQzAA0cD7ContextVyxGtFTq` | 要求 `sizeThatFits(_:uiView:context:)` | `0x10098c360` | `0xff6ebd28` | **`0x100078088`** |
| 10 | `0x10098c364`→`0x100b31a80` | `_$s7SwiftUI19UIViewRepresentableP21_overrideSizeThatFits_2in6uiViewySo6CGSizeVz_AA09_ProposedF0V0C4TypeQztFTq` | 要求 `_overrideSizeThatFits(_:in:uiView:)` | `0x10098c368` | `0xff6ef2ec` | **`0x10007b654`** |
| 11 | `0x10098c36c`→`0x100b31a88` | `_$s7SwiftUI19UIViewRepresentableP21_overrideLayoutTraits_3foryAA01_fG0Vz_0C4TypeQztFTq` | 要求 `_overrideLayoutTraits(_:for:)` | `0x10098c370` | `0xff6ef2e8` | **`0x10007b658`** |
| 12 | `0x10098c374`→`0x100b31a90` | `_$s7SwiftUI19UIViewRepresentableP24_modifyBridgedViewInputsyyAA01_gH0VzFZTq` | 要求 `_modifyBridgedViewInputs(_:)` | `0x10098c378` | `0xff73a03c` | **`0x1000c63b4`** |
| 13 | `0x10098c37c`→`0x100b31a98` | `_$s7SwiftUI19UIViewRepresentableP14_layoutOptionsyAA013_PlatformViewd6LayoutF0V0C4TypeQzFZTq` | 要求 `_layoutOptions(_:)` | `0x10098c380` | `0xff73a064` | **`0x1000c63e4`** |

**结论（第 1 条闭合）**：前轮「8 个未知槽位」全部获得协议要求名：
- `0x100415d44` = `static dismantleUIView(_:coordinator:)` 见证
- `0x10007b64c` = `_identifiedViewTree(in:)`
- `0x100078088` = `sizeThatFits(_:uiView:context:)`
- `0x10007b654` = `_overrideSizeThatFits(_:in:uiView:)`
- `0x10007b658` = `_overrideLayoutTraits(_:for:)`
- `0x1000c63b4` = `_modifyBridgedViewInputs(_:)`
- `0x1000c63e4` = `_layoutOptions(_:)`
- （另两条原名已由本轮用同一张表**再次独立验证**：`0x1003a16d4` 确为 `makeUIView(context:)` 槽 `0x100b31a50`；`0x1003a1778` = `updateUIView(_:context:)` 槽 `0x100b31a58`；`0x1003a17c8` = `makeCoordinator()` 槽 `0x100b31a68`。）

**附带闭合（前轮未列）**：
- `UIViewType` 关联类型见证 → `CoreTextPageUIView`（`0x1009db540`）：`0x10098c328` 见证 → `0x100a5ce63` 记录首字 `0xfff7e6dd`（= -0x81923）→ `0x100a5ce63 - 0x81923 = 0x1009db540`。
- `Coordinator` 关联类型见证 → `TextReaderPageView.Coordinator`（`0x1009db504`）：`0x10098c330` 见证 → `0x100a5ce2f` 首字 `0xfff7e6d5`（= -0x8192b）→ `0x100a5ce2f - 0x8192b = 0x1009db504`。
- 条目 1 的见证 `0x100a5d09b` 落在 `__swift5_typeref`（`0x1009ea3e0..0x100a72830`），指向 `View` 一致性描述符的引用；此处未再展开（见未证实 A）。

### 1.4 同表通用性（旁证，不足为奇）

同一成对表格式在相邻一致性记录里也成立（例如 `0x10098c2b8` = `TextReaderPageView : View` 一致性描述符，条目数 `0x00000006`，其中 3 对为 `View._makeView` → `0x1003a187c`、`View._makeViewList` → `0x1003a18cc`、`View._viewListCount` → `0x1000c63b0`、`View.body` → …）。故本轮解出的名字不是启发式推断，而是**来自绑定表符号名的直接证据**。

---

## 二、第 1 条的延伸证据：见证实现全是 SwiftUI 协议扩展默认实现（除 3 个本地实现）

拿到要求名后，本轮把 7 个新命名槽的见证目标再解一层（thunk → GOT 槽 → dyld bind 符号名）：

| 见证目标 | 指令原文 | 中文解释 |
|---|---|---|
| `0x100415d44`（dismantleUIView） | `100415d44: b 0x10039ceec`；`10039ceec: b 0x100973598`；`100973598: adrp x16,0x100b1b000; ldr x16,[x16,#0x330]; br x16` | 尾跳到 `__got 0x100b1b330`，绑定 `_$s7SwiftUI19UIViewRepresentablePAAE09dismantleC0_11coordinatory0C4TypeQz_11CoordinatorQztFZ` = **SwiftUI 协议扩展默认实现 `UIViewRepresentable.dismantleUIView(_:coordinator:)`**（`PAAE` = protocol extension） |
| `0x10007b64c`（_identifiedViewTree） | `10007b64c: b 0x1009735c8` → `[0x100b1b350]` | 绑定 `_$s7SwiftUI19UIViewRepresentablePAAE19_identifiedViewTree2in...` = 默认实现 `_identifiedViewTree(in:)` |
| `0x100078088`（sizeThatFits） | `100078088: sub sp,sp,#0x20; … ; bl 0x1009735a4` → `[0x100b1b338]` | 默认实现 `sizeThatFits(_:uiView:context:)`；本地只做 `and w1/w3,#1; strb` 参数重排（把 Bool 位打包），再调默认实现 |
| `0x10007b654`（_overrideSizeThatFits） | `10007b654: b 0x1009735e0` → `[0x100b1b360]` | 默认实现 `_overrideSizeThatFits(_:in:uiView:)` |
| `0x10007b658`（_overrideLayoutTraits） | `10007b658: b 0x1009735d4` → `[0x100b1b358]` | 默认实现 `_overrideLayoutTraits(_:for:)` |
| `0x1000c63b4`（_modifyBridgedViewInputs） | `1000c63b4: b 0x10007b65c`；`10007b65c: b 0x1009735ec` → `[0x100b1b368]` | 默认实现 `_modifyBridgedViewInputs(_:)` |
| `0x1000c63e4`（_layoutOptions） | `1000c63e4: b 0x10007b660`；`10007b660: b 0x1009735bc` → `[0x100b1b348]` | 默认实现 `_layoutOptions(_:)` |

结论：`TextReaderPageView` 只实现了 3 个 UIKit 桥必须项（`makeUIView`=`0x1003a16d4`、`updateUIView`=`0x1003a1778`、`makeCoordinator`=`0x1003a17c8`），其余 7 项全部走 SwiftUI 默认实现。这也解释了「为什么只有 3 个本地实现函数能被行为识别」：其它槽位本来就没有本地代码。

---

## 三、第 2 条：谁构造 TextReaderPageView 并传入 `0x1003a16d4`（部分推进，未完全闭合）

### 3.1 进程内已核对的事实

| 地址 | 字节/指令原文 | 中文解释 |
|---|---|---|
| `0x1009db754` | `51 00 00 00` 头 + `+0x08 → 0x10098c080`（字符串 `TextReaderPageView`）+ `+0x0c → 0x1003b3bb4`（access function）+ `+0x10 → 0x100aa8af8`（field descriptor）+ `+0x14 = 0x0000000a`（10 字段） | 类型上下文描述符自洽；`+0x0c` 是**类型元数据访问器相对指针** |
| `0x1003b3bb4` | `adrp x0,0x100b2d000; add x0,x0,#0xdf8; mov x1,#0; ret` | 即 `TextReaderPageView` 的 metadata accessor（返回 `0x100b2ddf8`，紧邻 metadata `0x100b2de00`） |
| 全二进制 rel32 反查 `0x1003b3bb4` | 命中 **1** 处：`0x1009db760` | 访问器**只**被类型描述符的 access-function 字段引用；`full.asm` 中 `rg 0x1003b3bb4` 零命中 → **没有任何 `bl` 直接调用该访问器** |

全二进制 rel32 反查 `0x1009db754`（类型描述符）：命中 19 处 —— `0x10098c2bc`、`0x10098c30c`（两条一致性描述符的类型字段）、`0x1009db508`（`Coordinator` 描述符的 parent 字段，证实嵌套关系）、`0x1009db734`、`0x1009db774`、`0x100ac5660`（`__swift5_types` 类型表），以及 `0x100a6aa08 / 0x100a6b034 / 0x100a6da20 / 0x100a6e038 / 0x100a70660 / 0x100a715a4 / 0x100a71f80 / 0x100a728d4 / 0x100a73070 / 0x100a7411c / 0x100a75c24 / 0x100a75eb8 / 0x100a765b4` 13 处（`__swift5_typeref` 区段内）。
对这 13 个地址再做全二进制 rel32（含 bit0/bit1 掩码、以及非对齐字节偏移）反查：**零引用**；8 字节绝对指针与 chained-fixup rebase 反查同样零命中。故这 13 处目前只能判为「区段内的相对指针槽（疑似签名/typeref 内层字段）」，不能据此指认调用方。

### 3.2 由此得到的结构性结论（推断，明确标注）

- `makeUIView` 的调用者是 SwiftUI 框架：框架通过一致性描述符的「要求-见证」表（见 §一）取到 `0x1003a16d4`，**不会**在 app 代码里出现 `bl 0x1003a16d4`（与前轮「无 direct bl」一致）。
- `TextReaderPageView` 值的构造者若是某个 `View.body`，其返回走 sret（x8）间接缓冲，**不需要**调用 metadata accessor，因此「访问器零调用者」与「body 构造值」并不矛盾；这条正是下轮要抓的边。
- 13 处 `__swift5_typeref` 命中地址附近字节呈压缩名字形态（如 `0x100a6a9c0` 起为 `79 41 41 79 …` ASCII `yAAyAA…`），是否真为 typeref 记录本身待验证（见未证实 B）。

### 3.3 sret 写入扫描（已运行，未得闭合）

脚本 `/tmp/txtr/r173_sret_scan.py 4`：按 `r168_funcstarts.json` 划函数，跟踪「x8 及其 `mov`/`add` 别名」，统计 `str/strb/stp … [别名寄存器, #off]` 的立即数落在 `{0x0,0xd2,0xd8,0xe8,0xf0,0x100,0x108,0x110,0x118,0x120}` 的个数。

- 命中 ≥4 个字段偏移的候选函数共 **29 个**（`0x10052a990`、`0x1006c8d60`、`0x100055e30`、`0x10039b8f0`、`0x1005bf210`、`0x100796830`、`0x10083e070`、`0x1008aaf70`、`0x10000f630`、`0x1000c9f00`、`0x1002744a0`、`0x10051d960`、`0x100615400`、`0x100485e80`、`0x1007feab0`、`0x1005c2280`、`0x1008574b0`、`0x1000619d0`、`0x1001144b0`、`0x100149660`、`0x1002cdb00`、`0x100481bb0`、`0x1004c8b50`、`0x10053a1c0`、`0x1006bec50`、`0x10074af70`、`0x1008a3c30`、`0x1008cfaa0`、`0x1009070b0`）。
- 逐个核对前两名即判为假阳性：
  - `0x10039b8f0` 实为某个前序函数的**尾声**（`ldp x29,x30,[sp,#0xb0]; … ; ret`），其后的 `0x10039b950` 是一个带动态 `alloca`（`mov sp, x24` 等）的大函数，`x8` 被用作 `swift_allocObject`/`__swift_stdlib_report…` 的返回值与 `alloca` 结果中转，不是 sret 结构写。
  - `0x1006c8d60` 根本不是函数入口（`ret` + 分支片段），且 `x8` 被当作 `x29-0x28` 的派生基址（`sub x8, x29, #0x28; ldur x1,[x8,#-0x100]`）。
- 结论：**该扫描方法噪声过大（x8 在 arm64 Swift 代码里被多处复用），本轮不能据此指认构造者**；§未证实 C 仍成立。

---

## 未证实

A. **条目 1 的见证 `0x100a5d09b`**（要求槽 `0x100b31a38` = `UIViewRepresentable : View` 一致性）：该地址位于 `__swift5_typeref`，首 4 字节 `0xff956dcc`（= -0x6a9234）→ `0x1003b3e67`，落在 `__text` 中但尚未反汇编确认其性质（是否「返回 View 一致性的 witness thunk」）。**未证实**。
B. **13 处 `__swift5_typeref`-区命中（0x100a6aa08 等）的语义与引用者**：全二进制（4-byte rel32 含掩码、非对齐；8-byte 绝对；fixup rebase）零引用，且周边字节呈压缩名字形态，无法确认它们是否就是「返回 TextReaderPageView 的 typeref 记录」。**未证实**。
C. **构造 `TextReaderPageView` 的 SwiftUI `body` 函数**：本轮的「sret 写入」扫描已跑完（§3.3），29 个候选中前两名经反汇编核对为假阳性（x8 被复用为 alloca/allocObject 中转），无法指认构造者。**仍是本条的未闭合部分**。可确定的是：静态 `bl` 边不存在（访问器 `0x1003b3bb4` 只有描述符 `0x1009db760` 一处相对引用、`makeUIView` 只在要求在见证表 `0x10098c338` 一处），故只能靠更严的 sret/传递型数据流分析或动态验证闭合。
D. **`dismantleUIView` 之外 7 个默认实现的语义与 TextReaderPageView 的关系**：名字已由绑定符号确认，但默认实现内部行为不在本轮范围。**未证实**。

---

## 复现脚本

- `/tmp/txtr/r173_secs.py`：Mach-O section 表导出 + 原始字节/16 进制 dump（本轮全部字节读数用它）。
- `/tmp/txtr/r171_fixwalk.py` + `/tmp/txtr/r171_fixups.pkl`：chained fixup 解码（把要求槽 `0x100b31aXX` 解成 SwiftUI 符号名，以及 GOT 槽 `0x100b1b338` 等解成默认实现符号名）。
- `/tmp/txtr/r173_store_scan.py`：按函数统计「字段偏移立即数 store」（输出为候选池，噪声大，未用于结论）。
- `/tmp/txtr/r173_sret_scan.py`：低内存版 sret(x8) 别名跟踪写入扫描（已跑，结果见 §3.3；候选为假阳性）。
- 复用：`/tmp/txtr/r172_lib.py`（`full.asm` 反汇编读取）、`/tmp/txtr/r164_lib.py`（va↔fileoff、rd/u32/s32）。

（后续各节随分析补齐。）
