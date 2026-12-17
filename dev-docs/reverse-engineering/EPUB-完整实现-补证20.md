# EPUB 完整实现 · 补证 20 —— PageCurlReaderView 的 SwiftUI View.body 见证与构造点（第 179 轮）

> 进程：先落盘草稿，随后逐节追加（file_edit）。
> 工具：python3 读 `/tmp/txtr/Payload/txt-reader.app/txt-reader` 与 `/tmp/txtr/full.asm`；函数边界只用 `/tmp/txtr/r176_fstarts.json`（LC_FUNCTION_STARTS）；未用 r2 批量。

## 0. 状态
本节曾为过程稿；**第 179b 轮已补写完毕：§2 取证过程逐条可复算（含 4 处「更正」），§3 未证实项已列清，§4 为下一步建议**。结论汇总见 §1，取证细节见 §2。

## 1. 结论摘要（每条 = 地址 / 原文 / 解释）

### 1.1 【结论】PageCurlReaderView 的 SwiftUI `body` 见证 = `0x10042a578`，它尾调 SwiftUI 默认实现，返回 `Never`
- View 一致性描述符 `0x10098f800`（+0x04 类型域 raw `0x0004cc04` → `0x1009dc408` = PageCurlReaderView；+0x0c flags `0x00030000`；见证表紧跟在 +0x10）。
- 见证表 `0x10098f810`：raw 原文 `06000000 ad2a1a00 91b70f00 ad2a1a00 abb50500 ad2a1a00 b0aca9ff ad2a1a00 f8aca9ff ad2a1a00 a8c46cff ad2a1a00 38ada9ff`（u32 计数 6 + 6 条 8 字节项，每项 = 4B 要求描述符相对指针（低位=1，间接→指向 `__DATA_CONST` 里一条 chained-fixup bind 记录）+ 4B 实现相对指针，相对该字段自身地址）。
- 第 6 项（index 5）实现字段在 `0x10098f840`，raw `0xffa9ad38` → `0x10098f840 - 0x5632c8 = 0x10042a578`。
- `0x10042a578` 全文（`full.asm`）：
  - `10042a578: stp x20, x19, [sp, #-0x20]!` / `10042a57c: stp x29, x30, [sp, #0x10]` / `10042a580: add x29, sp, #0x10`
  - `10042a584: mov x19, x0`（x0 = self 指针，952 B 的 PageCurlReaderView 值以间接方式传入）
  - `10042a588: bl 0x10043743c`（UIVCR 一致性见证表惰性 getter，见 §1.3）
  - `10042a58c: mov x1, x0` / `10042a590: mov x0, x19`
  - `10042a594: bl 0x100973910`
  - `10042a598: brk #0x1`
- `stubmap.json` 对 `0x100973910` 给出符号 `$s7SwiftUI29UIViewControllerRepresentablePAAE4bodys5NeverOvg`（= `SwiftUI.UIViewControllerRepresentable` 协议扩展的 `body` 默认 getter，返回类型 `Never`）。
- 解释：`bl 0x100973910` 之后紧跟 `brk #0x1`，正是"被调函数返回 Never（无值类型、永不返回）"的调用点标记。⇒ **PageCurlReaderView 自身没有手写 ViewBuilder body；`body` 的"视图树"为空（Never，不存在可构造的值）**。

### 1.2 【结论】真正把 PageCurlReaderView 接到 UIKit 的路径是 UIViewControllerRepresentable 见证（10 项），不是 body
- 一致性描述符 `0x10098f850`（+0x04 raw `0x0004cbb4` → `0x1009dc408`；见证表 `0x10098f860`，count `0a000000` = 10）。
- 10 项实现（相对指针场地址 / raw / 落地地址）：
  | # | 字段地址 | raw | 落地 | 身份（依据） |
  |---|---|---|---|---|
  | 0 | 0x10098f868 | 0x000fb749 | 0x100a8afb1 | `__swift5_typeref` 里的关联类型见证（非代码） |
  | 1 | 0x10098f870 | 0x000fb5ed | 0x100a8ae5d | 同上 |
  | 2 | 0x10098f878 | 0x000fb60f | 0x100a8ae87 | 同上；此 typeref 记录内可见 ASCII `So20UIPageViewControllerCSgXw` ⇒ 伴随类型 UIPageViewController |
  | 3 | 0x10098f880 | 0xffa9ab0c | 0x10042a38c | makeUIViewController(context:) thunk（memcpy 0x3b8 → `bl 0x10041c4a4`，该体用 `initWithTransitionStyle:navigationOrientation:options:`、`setViewControllers:direction:animated:completion:`） |
  | 4 | 0x10098f888 | 0xffa9ab4c | 0x10042a3d4 | updateUIViewController(_:context:) thunk（memcpy 0x3b8 → `bl 0x10041df34`） |
  | 5 | 0x10098f890 | 0xffa9ab94 | 0x10042a424 | 拆解/置空（`ldr x20,[x1]`→`bl 0x100420810`→`objc_msgSend(...,setDelegate:,NULL)`、`setDataSource:,NULL`；selref 0x100b64608 / 0x100b64be0） |
  | 6 | 0x10098f898 | 0xffa9abdc | 0x10042a474 | makeCoordinator()（`bl 0x10042a134`→`objc_allocWithZone`→`bl 0x1004229a0` Coordinator init） |
  | 7 | 0x10098f8a0 | 0xff80e6c0 | 0x10019df60 | 要求槽符号 = `sizeThatFits(_:uiViewController:context:)`（第179b 轮补齐，见 §2.4） |
  | 8 | 0x10098f8a8 | 0xff7479b4 | 0x1000d725c | 要求槽符号 = `_identifiedViewTree(in:)`；体 = `b 0x100973904`（SwiftUI 默认实现） |
  | 9 | 0x10098f8b0 | 0xff7479b0 | 0x1000d7260 | 要求槽符号 = `_layoutOptions(_:)`；体 = `b 0x1009738f8`（与 #8 相邻 4 字节，确为同族 thunk 对） |
- View 一致性（6 项）的 4 个代码见证，各自尾调 SwiftUI 侧默认实现（stubmap 符号原文）：
  | # | 落地 | 尾调 | stubmap 符号 |
  |---|---|---|---|
  | 2 | 0x10042a4d8 | 0x10097391c | `$s7SwiftUI29UIViewControllerRepresentablePAAE9_makeView4view6inputs...`（`_makeView(view:inputs:)` 默认实现） |
  | 3 | 0x10042a528 | 0x1009738ec | `...PAAE13_makeViewList4view6inputs...`（`_makeViewList` 默认实现） |
  | 4 | 0x10005bce0 | 0x100973c7c | `$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSg...`（`_viewListCount` 默认实现） |
  | 5 | 0x10042a578 | 0x100973910 | `...PAAE4bodys5NeverOvg`（`body` 默认实现，返回 Never） |
- 解释：SwiftUI 渲染 PageCurlReaderView 时走的是 `_makeView` → （SwiftUI 内部）经 UIVCR 见证表调 `makeUIViewController`/`updateUIViewController`/`makeCoordinator`。**整条链上没有任何 ViewBuilder 视图树，也没有 `PageCurlReaderView(...)` 的构造代码参与**。

### 1.3 【结论】一致性见证表惰性 getter 的两个地址（更正补证 19 §2.4 的"5 处"里第 5 处身份）
- `0x10042d7c8: b 0x10042d7cc`（4 字节入口 thunk），`0x10042d7cc` 起为 getter 本体：`adrp x8,0x100b7f000` / `ldr x0,[x8,#0xa30]` / `cbz` / `ret`；未命中时 `adrp x0,0x10098f000`+`add x0,x0,#0x800`（=一致性 desc `0x10098f800`，即 **View** 那条）/ `adrp x1,0x100b31000`+`add x1,x1,#0xc48`（=元数据槽 `0x100b31c48`）/ `bl 0x100976f64`（stubmap: `swift_getWitnessTable`）/ `stlr` 写缓存槽 `0x100b7fa30`。⇒ 这是 **View 一致性** 的见证表 getter。
- `0x10043743c` 是**另一条**（UIVCR 一致性）getter（补证19 §2.4 第 5 处 `0x10043745c/0x100437460 add x1,x1,#0xc48` 就在此函数内），它的调用者只有 3 个：`0x10042a4fc`、`0x10042a54c`、`0x10042a588`——正好在 `_makeView` / `_makeViewList` / `body` 三个见证 thunk 内（各自把 UIVCR 见证表当 x3/x1 传给 SwiftUI 默认实现）。

### 1.4 【关键否证】View 一致性见证表 getter 在 `__text` 内 0 调用者 ⇒ 本二进制不存在"把 PageCurlReaderView 当 View 用"的代码点
- 扫描：对 `full.asm` 全量 2,477,266 条指令做字面量 `10042d7cc` 搜索 → 命中 2 条，均为自身：`10042d7c8: b 0x10042d7cc` 与 `10042d7cc:` 行本身；**bl/b 调用者 0 个**。
- 若 app 内有任一 `body` 写了 `PageCurlReaderView(...)` 并把它交给 SwiftUI 泛型（`ViewBuilder.buildBlock` / `_makeView` 等），该处**必然**要先取 View 见证表（否则无法满足 SwiftUI 的泛型约束），即必然 `bl 0x10042d7c8` 或 `bl 0x10042d7cc`。**0 命中 ⇒ 本二进制内不存在该构造点**。
- 与前轮否证一致（补证18 §6.2：`__text` 内无对 `+0x3a8/+0x3b0` 的静态偏移构造 store；metadata accessor `0x10042d62c` 0 调用；元数据槽 `0x100b31c48` 的 adrp+add 仅 5 处，全在 helper/getter 内）。本轮新增的是「**View 见证表 getter 0 调用**」这条独立证据链，方向不同、结论一致。

### 1.5 【结论】PageCurlReaderView 的完整字段表（本轮新解，26 字段 + 字段名 + 偏移）
- FieldDescriptor `0x100aaa474`（descriptor `0x1009dc408` 的 +0x10 相对指针 `0x000ce05c` → `0x100aaa474`），头部 0x18 字节（+0x00 mangledTypeName、+0x04 superclass、+0x08 kind 字 `0x000c0000`、+0x0c **numFields = 0x1a = 26**、+0x10/+0x14 保留），字段记录从 `0x100aaa48c` 起，每条 12 字节 = `[+0] FieldName 相对指针`、`[+4] flags（0 或 2）`、`[+8] MangledTypeName 相对指针`（此布局与 Swift 旧版"flags 在末尾"不同，实测以本表为准）。26 条刚好排到 `0x100aaa5c4`（= 下一个 FieldDescriptor 的起始区）。
- 字段偏移表在元数据 `0x100b31c48` 的 `+0x10` 起（26 个 u32，实测 `0,8,0xb0,0x158,0x200,0x2c8,0x2d0,0x2d8,0x2e0,0x2f0,0x300,0x308,0x310,0x318,0x320,0x330,0x340,0x350,0x360,0x370,0x371,0x372,0x378,0x388,0x398,0x3a8`，末字段 0x3a8 占 16 B（闭包对 fn+ctx），总长 0x3b8 = 952 B 吻合）。
- 表（index / 字段名 / 偏移 / 备注）：
  | # | 字段名 | 偏移 | 类型线索（MangledTypeName 可读者） |
  |---|---|---|---|
  | 0 | pageMode | +0x000 | — |
  | 1 | currentPage | +0x008 | — |
  | 2 | previousPage | +0x0b0 | — |
  | 3 | nextPage | +0x158 | — |
  | 4 | settings | +0x200 | `So7UIColorC`(式 mangled) |
  | 5 | textColor | +0x2c8 | `So7UIColorC` |
  | 6 | backgroundColor | +0x2d0 | — |
  | 7 | annotations | +0x2d8 | — |
  | 8 | onSelectionAction | +0x2e0 | 闭包 mangled（`…c`） |
  | 9 | onSelectionStateChange | +0x2f0 | `Sb`(读到的串，存疑) |
  | 10 | suppressUpdateAnimation | +0x300 | `Si` |
  | 11 | automaticTurnRequest | +0x308 | — |
  | 12 | visualPullOffset | +0x310 | `Sb`(存疑) |
  | 13 | bookmarkGestureEnabled | +0x318 | 闭包 mangled |
  | 14 | onPreviousPage | +0x320 | 闭包 |
  | 15 | onNextPage | +0x330 | 闭包 |
  | 16 | onPullDownOffset | +0x340 | 闭包 |
  | 17 | onPullDownBookmark | +0x350 | 闭包 |
  | 18 | onToggleControls | +0x360 | `Sb` |
  | 19 | isAtEnd | +0x370 | `Sb` |
  | 20 | isPageReady | +0x371 | `Sb` |
  | 21 | isSceneActive | +0x372 | 闭包(存疑) |
  | 22 | onForegroundRecoveryFailure | +0x378 | 闭包 |
  | 23 | onManualInteraction | +0x388 | 闭包 |
  | 24 | onMissingAdjacentPage | +0x398 | 闭包 |
  | 25 | onCommitPreparedPage | +0x3a8（fn +0x3a8 / ctx +0x3b0） | MangledTypeName 相对指针 `0xfffe0abe` → `0x100a8b07a`（`__swift5_typeref` 区） |
- **类型串一列：上一轮的"存疑"标注已在 §2.8 逐条核验，结论为「5 条误配 + 多条未证实」**：用字段位移向量的**跨度**做独立判据，#4 settings（200 B 却读到 `So7UIColorC`）、#9 onSelectionStateChange（16 B 却读到 `Sb`）、#13 bookmarkGestureEnabled（8 B 却读到 `yyc`）、#18 onToggleControls（16 B 却读到 `Sb`）、#21 isSceneActive（1 B 却读到 `yyc`）**判为误配**，不可按索引直读；其余指向 `__swift5_typeref` 符号化记录的字段类型标**未证实**。
- **更正（表内 3 处）**：#9 onSelectionStateChange **不是** `Sb`/`Si`，而是 **16 B 闭包对**；#21 isSceneActive **不是**闭包，而是 **1 B（Bool 级）**；#12 visualPullOffset 跨度 8 B，`Sb` 相容但**不能定论**。
- **字段名与偏移/跨度两列是硬结论**（26/26 名称可读、偏移向量单调、总长 0x3b8 吻合）。

### 1.6 【结论】`0x10041d3f4` 与 `0x10041e794` 的归属（r176_fstarts.json）
- `0x10041d3f4` 是**独立函数起点**（下一函数 `0x10041d478`，长 0x84 = 132 B）；`0x10041e794` 是**独立函数起点**（下一函数 `0x10041eb94`，长 0x400 = 1024 B）。
- 两者都**不在**构造链上（无 `memcpy 0x3b8`、无 `adrp+add` 取 `0x100b31c48`、无 `bl 0x10042a4xx` 见证 thunk），判定见 §4。

## 2. 取证过程（可复算）

### 2.0 复算约定与读取工具
- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（13,414,976 B，arm64，`vaddr = 0x100000000 + fileoff`；本文件所有地址均在此 ptrauth-less 布局下，`__TEXT` 从 fileoff 0 起）。
- 本节的每一条"raw"都是**文件字节原文**，读取方式：`data[vaddr-0x100000000 : +N]`；本报告所有数值均由 python3 现算，未沿用前轮手算（下文"更正"条目即由此产生）。
- 相对指针两种语义（Swift ABI）：
  - **直接相对**（字段名 `FieldName`、见证表实现槽 `Impl`、描述符 `Parent/Name/AccessFunction/Fields`）：`target = 字段自身地址 + sign_extend32(raw)`。低位**不是**标志位。
  - **可间接相对**（`ProtocolConformanceDescriptor.NominalType`、见证表要求槽 `Requirement`、`__swift5_typeref` 里的类型引用）：`raw & 1 == 1` 时 `slot = 字段自身地址 + (raw & ~1)`，槽内 8 字节是 chained-fixup 记录（rebase 到本二进制内部地址，或 bind 到外部符号）。
- 段区定位（用 LC_SEGMENT_64 解析后比对）：`0x10098f800/0x10098f850` = `__TEXT,__const`；`0x100a8ae8c`/`0x100a8b07a` = `__TEXT,__swift5_typeref`；`0x100aaa474`（FieldDescriptor）与 26 条字段名 = `__TEXT,__swift5_fieldmd`；`0x100b31c48`、`0x100b322b8`～`0x100b32340` = `__DATA_CONST,__const`；`0x10042a578` 等 = `__TEXT,__text`。
- chained-fixup 取值沿用 `/tmp/txtr/r171_fixwalk.py` 生成的 `/tmp/txtr/r171_fixups.pkl`（`/tmp/txtr/r175_macho.py` 封装）：`fixup=('rebase', 目标)` 或 `fixup=('bind', ord, 符号名)`。

### 2.1 一致性描述符 `0x10098f800`（SwiftUI.View 一致性）逐字解码 —— 对应 §1.1
原文 16 字节（`0x10098f800`）：
```
00010098f800: b9 2a 1a 00 | 04 cc 04 00 | 00 00 00 00 | 00 00 03 00
```
| 偏移 | raw(u32) | 解释 | 落地 |
|---|---|---|---|
| +0x00 | `0x001a2ab9` | Protocol 相对指针（低位=1，间接）：槽 = `0x10098f800 + (0x1a2ab9 & ~1) = 0x100b322b8` | 槽内 fixup = `('bind', 2763, '_$s7SwiftUI4ViewMp')` ⇒ **协议 = SwiftUI.View 的协议描述符**（外部 dylib） |
| +0x04 | `0x0004cc04` | NominalType 相对指针（低位=0，直接）：`0x10098f804 + 0x4cc04 = 0x1009dc408` | `0x1009dc408` = PageCurlReaderView 的 nominal type 描述符（见 §2.6） |
| +0x08 | `0x00000000` | ConformanceFlags 位置（本机 Swift 运行时把 flags 放在 +0x0c，+0x08 为保留/0） | — |
| +0x0c | `0x00030000` | flags：bit16 `HasResilientWitnesses` + bit17 `HasGenericWitnessTable`（带关联类型 `Body` 的协议，见证表是 generic/resilient 形态，故 trailing 有"见证表 + pattern"） | — |
| +0x10 | `0x00000006` | WitnessTable 计数（count = 6） | 表体从 `0x10098f814` 起 |

（说明：`+0x08 = 0`、`+0x0c = 0x00030000` 在 View 与 UIVCR 两条描述符上**完全相同**，可交叉印证：见 §2.4 的同位置原文 `00 00 00 00 00 00 03 00`。）

### 2.2 View 见证表 `0x10098f810` 逐项解码 —— 对应 §1.1（含**新证据**：每项"要求"身份已解析出符号名）
原文（`0x10098f810` 起 0x34 字节）：
```
00010098f810: 06 00 00 00 | ad 2a 1a 00 91 b7 0f 00 | ad 2a 1a 00 ab b5 05 00
00010098f820: ad 2a 1a 00 b0 ac a9 ff | ad 2a 1a 00 f8 ac a9 ff | ad 2a 1a 00
00010098f830: a8 c4 6c ff | ad 2a 1a 00 38 ad a9 ff
```
（即 4 字节 count=6，随后 6 条 8 字节项，每项 = `[+0] Requirement 相对指针` + `[+4] Impl 相对指针`。）

6 条要求槽全部 raw `0x001a2aad`（低位=1 间接），槽地址 = 要求字段地址 + `0x1a2aac`，槽内容为 bind 符号（用 `r175_macho.py` 读 `__DATA_CONST,__const` 的 chained fixup）：

| # | 要求字段地址 | 要求槽地址 | 槽内 bind 符号（原文） | 身份 |
|---|---|---|---|---|
| 0 | 0x10098f814 | 0x100b322c0 | `_$s7SwiftUI4ViewP4BodyAC_AaBTn` | 关联类型 `Body` 的协议要求 |
| 1 | 0x10098f81c | 0x100b322c8 | `_$s4Body7SwiftUI4ViewPTl` | 关联类型 `Body` 描述符 |
| 2 | 0x10098f824 | 0x100b322d0 | `_$s7SwiftUI4ViewP05_makeC04view6inputs…FZTq` | `_makeView(view:inputs:)` 要求 |
| 3 | 0x10098f82c | 0x100b322d8 | `_$s7SwiftUI4ViewP05_makeC4List4view6inputs…FZTq` | `_makeViewList(view:inputs:)` 要求 |
| 4 | 0x10098f834 | 0x100b322e0 | `_$s7SwiftUI4ViewP14_viewListCount6inputsSiSg…FZTq` | `_viewListCount(inputs:)` 要求 |
| 5 | 0x10098f83c | 0x100b322e8 | `_$s7SwiftUI4ViewP4body4BodyQzvgTq` | **`body` 要求（getter，返回 `Body`）** |

⇒ 第 6 项（index 5）的**身份**由"槽 0x100b322e8 绑定到 `View.body` 的协议要求描述符"独立证实，不依赖 stubmap。

实现槽（**直接相对**，`target = 槽自身地址 + raw_signed`）：

| # | 实现字段地址 | raw(u32) | 复算 | 落地 | 区 |
|---|---|---|---|---|---|
| 0 | 0x10098f818 | 0x000fb791 | 0x10098f818 + 0xfb791 | 0x100a8afa9 | `__swift5_typeref` |
| 1 | 0x10098f820 | 0x0005b5ab | 0x10098f820 + 0x5b5ab | 0x1009eadcb | `__swift5_typeref` |
| 2 | 0x10098f828 | 0xffa9acb0 | 0x10098f828 − 0x565350 | 0x10042a4d8 | `__TEXT,__text` |
| 3 | 0x10098f830 | 0xffa9acf8 | 0x10098f830 − 0x565308 | 0x10042a528 | `__TEXT,__text` |
| 4 | 0x10098f838 | 0xff6cc4a8 | 0x10098f838 − 0x933b58 | 0x10005bce0 | `__TEXT,__text` |
| 5 | 0x10098f840 | 0xffa9ad38 | 0x10098f840 − 0x5652c8 = `0x10098f840 + sign_extend32(0xffa9ad38)` | **0x10042a578** | `__TEXT,__text` |

> 更正（相对上一轮草稿 §1 的算法表述）：`0x10098f840 − 0x5632c8 = 0x10042a578` 中 `0x5632c8` 即 `0x100000000 − 0xffa9ad38`，等价于 `0x10098f840 + sign_extend32(0xffa9ad38)`，两者结果一致（**结论不变**）；本轮把"直接相对 / 间接槽"两种语义分开写清，避免与 4 项 typeref 目标（0x100a8af… 系列）混淆。

### 2.3 `0x10042a578` 反汇编原文 + stubmap 解析 —— 对应 §1.1
`/tmp/txtr/full.asm` 第 1087845～1087854 行（原样，含调用目标）：
```
10042a578:     	stp	x20, x19, [sp, #-0x20]!
10042a57c:     	stp	x29, x30, [sp, #0x10]
10042a580:     	add	x29, sp, #0x10
10042a584:     	mov	x19, x0
10042a588:     	bl	0x10043743c
10042a58c:     	mov	x1, x0
10042a590:     	mov	x0, x19
10042a594:     	bl	0x100973910
10042a598:     	brk	#0x1
```
（`0x10042a59c` 起是下一个函数 `stp d13,d12,[sp,#-0x90]!`，故 `0x10042a578` 函数体只有这 9 条、0x20 字节，无分支、无 ViewBuilder 调用、无 store 到 `[x19,#…]`。）

- `0x10042a588: bl 0x10043743c` = UIVCR 见证表惰性 getter（§2.5），返回值（x0 = UIVCR 见证表地址）经 `mov x1,x0` 作为 x1 传入。
- `0x10042a594: bl 0x100973910`，`/tmp/txtr/stubmap.json`（1860 条）在此键上给出原文：
  `"0x100973910": "$s7SwiftUI29UIViewControllerRepresentablePAAE4bodys5NeverOvg"`
  即 `SwiftUI.UIViewControllerRepresentable` 协议扩展的 `body` 默认 getter，返回类型 `s5NeverO` = `Swift.Never`。
- `0x10042a598: brk #0x1`：`Never` 返回值的调用点标记（`bl` 之后编译器插入 trap 因为被调函数声称永不返回）。⇒ `PageCurlReaderView` 没有手写 body；对 SwiftUI 而言 `Body == Never`，视图树为空。
- 同一"尾调默认实现"模式在 View 表另 3 个代码见证上一一对应（原文 + stubmap）：
  - `0x10042a524: b 0x10097391c`（= `...PAAE9_makeView4view6inputs…FZ`）；thunk 体 `0x10042a4fc: bl 0x10043743c` → `mov x3,x0` → 尾调。
  - `0x10042a574: b 0x1009738ec`（= `...PAAE13_makeViewList4view6inputs…FZ`）；thunk 体 `0x10042a54c: bl 0x10043743c`。
  - `0x10005bce0: stp x29,x30,[sp,#-0x10]! / mov x29,sp / bl 0x100973c7c / and w1,w1,#0x1 / ldp x29,x30,[sp],#0x10 / ret`；`0x100973c7c` = `$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSg…FZ`（注意这里 `and w1,w1,#1` 是对 `Int?` 返回值做 Bool 化掩码，仍是默认实现委托）。
  三者都在 `__TEXT,__text` 且都**没有**构造 `PageCurlReaderView` 的代码。

### 2.4 UIVCR 一致性描述符 `0x10098f850` + 见证表 `0x10098f860`（10 项）—— 对应 §1.2，并把 §1.2 中"未展开"的 #7/#8/#9 补齐
描述符原文（`0x10098f850`）：
```
00010098f850: a1 2a 1a 00 | b4 cb 04 00 | 00 00 00 00 | 00 00 03 00 | 0a 00 00 00
```
- `+0x00` raw `0x001a2aa1`（间接）→ 槽 `0x10098f850 + 0x1a2aa0 = 0x100b322f0` → fixup `('bind', 2840, '_$s7SwiftUI29UIViewControllerRepresentableMp')` ⇒ **协议 = SwiftUI.UIViewControllerRepresentable**。
- `+0x04` raw `0x0004cbb4`（直接）→ `0x10098f854 + 0x4cbb4 = 0x1009dc408`（同一个 PageCurlReaderView 类型描述符）。
- `+0x08 = 0`、`+0x0c = 0x00030000`（与 View 那条同形），`+0x10` count = `0x0a` = 10。
- 表体从 `0x10098f864` 起，10 项 × 8 字节（末项实现字段 `0x10098f8b0`，其 raw `0xff7479b0`）。

要求槽全部 raw `0x001a2a95`，槽地址 = 要求字段地址 + `0x1a2a94`，槽 = `0x100b322f8` 起的 10 个连续 bind 槽（`r175_macho.py` 读出）：

| # | 要求槽地址 | 槽内 bind 符号（原文） | 身份 | 实现字段/raw | 落地 |
|---|---|---|---|---|---|
| 0 | 0x100b322f8 | `_$s7SwiftUI29UIViewControllerRepresentablePAA4ViewTb` | 对 View 的继承一致性（关联一致性要求） | 0x10098f868 / 0x000fb749 | 0x100a8afb1（`__swift5_typeref`） |
| 1 | 0x100b32300 | `_$s20UIViewControllerType7SwiftUI0aB13RepresentablePTl` | 关联类型 `UIViewControllerType` | 0x10098f870 / 0x000fb5ed | 0x100a8ae5d（typeref） |
| 2 | 0x100b32308 | `_$s11Coordinator7SwiftUI29UIViewControllerRepresentablePTl` | 关联类型 `Coordinator` | 0x10098f878 / 0x000fb60f | 0x100a8ae87（typeref） |
| 3 | 0x100b32310 | `…RepresentableP04makecD07context…FTq` | `makeUIViewController(context:)` | 0x10098f880 / 0xffa9ab0c | 0x10042a38c |
| 4 | 0x100b32318 | `…RepresentableP06updatecD0_7context…FTq` | `updateUIViewController(_:context:)` | 0x10098f888 / 0xffa9ab4c | 0x10042a3d4 |
| 5 | 0x100b32320 | `…RepresentableP09dismantlecD0_11coordinatory…FZTq` | `dismantleUIViewController(_:coordinator:)` | 0x10098f890 / 0xffa9ab94 | 0x10042a424 |
| 6 | 0x100b32328 | `…RepresentableP15makeCoordinator0G0QzyFTq` | `makeCoordinator()` | 0x10098f898 / 0xffa9abdc | 0x10042a474 |
| 7 | 0x100b32330 | `…RepresentableP12sizeThatFits_06uiViewD07contextSo6CGSizeVSg…FTq` | **`sizeThatFits(_:uiViewController:context:)`** | 0x10098f8a0 / 0xff80e6c0 | **0x10019df60** |
| 8 | 0x100b32338 | `…RepresentableP19_identifiedViewTree2in…FTq` | **`_identifiedViewTree(in:)`** | 0x10098f8a8 / 0xff7479b4 | **0x1000d725c** |
| 9 | 0x100b32340 | `…RepresentableP14_layoutOptionsy…FZ` | **`_layoutOptions(_:)`** | 0x10098f8b0 / 0xff7479b0 | **0x1000d7260** |

⇒ 上一轮标"未展开"的 #7/#8/#9 本轮由要求槽符号确定为 `sizeThatFits` / `_identifiedViewTree` / `_layoutOptions` 三个 UIVCR 要求；其实现体的转发目标（stubmap 原文）：
- `0x1000d725c: b 0x100973904`，`stubmap["0x100973904"] = "$s7SwiftUI29UIViewControllerRepresentablePAAE19_identifiedViewTree2inAA011_IdentifiedgH0O0cD4TypeQz_tF"`（协议扩展默认实现）；
- `0x1000d7260: b 0x1009738f8`，`stubmap["0x1009738f8"] = "$s7SwiftUI29UIViewControllerRepresentablePAAE14_layoutOptionsyAA013_PlatformViewe6LayoutG0V0cD4TypeQzFZ"`（默认实现，类方法）；
- `0x10019df60`：`sub sp,sp,#0x20 / stp x29,x30 / add x29,sp,#0x10 / and w1,w1,#0x1 / strb w1,[sp,#0x8] / and w3,w3,#0x1 / strb w3,[sp] / bl 0x1009738e0 / and w2,w2,#0x1 / ldp x29,x30 / add sp,sp,#0x20 / ret` —— 先按 `Bool` 规范化 x1/x3 再调 `0x1009738e0`；该地址与本文件 stubmap 已证实的 6 个 `0x1009738ec/8f8/904/910/91c/c7c` 同在 `0x100973xxx` 的**导入符号桩区**（SwiftUI 侧函数经此区跳转），故判为 SwiftUI 默认 `sizeThatFits` 实现；`0x1009738e0` 本身未在 stubmap 键中命中 ⇒ 精确符号名见 §3.6（未证实）。
⇒ 结论不变且更强：**这 7 个代码见证（#3~#9）全部都是"转调 SwiftUI 协议扩展默认实现"的 thunk**（#3~#6 走 `0x10042a38c/0x10042a3d4/0x10042a424/0x10042a474` 四个 thunk 再进 `0x10041c4a4`/`0x10041df34` 等本工程体；#7~#9 直接尾调 SwiftUI 默认实现），另 3 项（#0/#1/#2）是纯 typeref 数据。**没有任何一项回到"构造视图树"或"构造 PageCurlReaderView"的代码**。

### 2.5 两个见证表 getter（惰性实例化）—— 对应 §1.3
**View 那条**（`0x10042d7c8` 4 字节入口 + `0x10042d7cc` 本体），`full.asm` 第 1091065～1091082 行原文：
```
10042d7c8:     	b	0x10042d7cc
10042d7cc:     	adrp	x8, 0x100b7f000
10042d7d0:     	ldr	x0, [x8, #0xa30]
10042d7d4:     	cbz	x0, 0x10042d7dc
10042d7d8:     	ret
10042d7dc:     	stp	x29, x30, [sp, #-0x10]!
10042d7e0:     	mov	x29, sp
10042d7e4:     	adrp	x0, 0x10098f000
10042d7e8:     	add	x0, x0, #0x800
10042d7ec:     	adrp	x1, 0x100b31000
10042d7f0:     	add	x1, x1, #0xc48
10042d7f4:     	bl	0x100976f64
10042d7f8:     	adrp	x8, 0x100b7f000
10042d7fc:     	add	x8, x8, #0xa30
10042d800:     	stlr	x0, [x8]
10042d804:     	ldp	x29, x30, [sp], #0x10
10042d808:     	ret
```
- 缓存槽 = `0x100b7fa30`（`adrp 0x100b7f000 + 0xa30`）；未命中时 `x0 = 0x10098f800`（**View** 一致性描述符，§2.1）、`x1 = 0x100b31c48`（类型元数据槽，§2.6）、`0x100976f64` = stubmap `swift_getWitnessTable`，结果 `stlr` 写回 `0x100b7fa30`。⇒ 这是 **View 一致性**见证表 getter。

**UIVCR 那条**（`0x10043743c`），`full.asm` 第 1101078～1101093 行：
```
10043743c:     	adrp	x8, 0x100b7f000
100437440:     	ldr	x0, [x8, #0xac8]
100437444:     	cbz	x0, 0x10043744c
100437448:     	ret
10043744c:     	stp	x29, x30, [sp, #-0x10]!
100437450:     	mov	x29, sp
100437454:     	adrp	x0, 0x10098f000
100437458:     	add	x0, x0, #0x850
10043745c:     	adrp	x1, 0x100b31000
100437460:     	add	x1, x1, #0xc48
100437464:     	bl	0x100976f64
100437468:     	adrp	x8, 0x100b7f000
10043746c:     	add	x8, x8, #0xac8
100437470:     	stlr	x0, [x8]
100437474:     	ldp	x29, x30, [sp], #0x10
100437478:     	ret
```
- 缓存槽 `0x100b7fac8`；miss 时 `x0 = 0x10098f850`（**UIVCR** 描述符）、`x1 = 0x100b31c48`。
- 调用者全量扫描（`rg -n 'bl\s+0x10043743c' full.asm`）**只有 3 条**，全部落在 View 表的代码见证 thunk 内：
  `1087814:10042a4fc`（`_makeView` thunk）、`1087834:10042a54c`（`_makeViewList` thunk）、`1087849:10042a588`（`body` thunk）。
- ⇒ 更正补证19 §2.4 的"元数据槽 5 处"里第 5 处身份：`0x10043745c/0x100437460` 属 **UIVCR 一致性** getter，不是 View 那条（View 那条是 `0x10042d7cc` 本体，`0x10042d7f0: add x1,x1,#0xc48`）。

### 2.6 "View 见证表 getter 0 调用"扫描（§1.4 的复算）
```
$ rg -c '10042d7c[8c]' full.asm   →  2
$ rg -n '10042d7c[8c]' full.asm   →  1091065:10042d7c8:  b 0x10042d7cc   /   1091066:10042d7cc: adrp x8,0x100b7f000
$ rg -n '(bl|b)\s+0x10042d7(c8|cc)' full.asm → 仅 1 条：1091065 行自身的 b（自跳转入口 thunk）
```
⇒ 全量 2,477,266 条指令里，`0x10042d7c8`/`0x10042d7cc` 只被"自己"引用，**`bl`/`b` 调用者 0 个**。SwiftUI 泛型要消费 `PageCurlReaderView` 当 `View` 用，必然先取 View 见证表（"不能在没有见证表的情况下满足关联类型约束"），即必然出现 `bl 0x10042d7c8`（或直接 `bl 0x10042d7cc`）；0 命中 ⇒ **本二进制 `__text` 内不存在"把 PageCurlReaderView 当 View 交给 SwiftUI"的调用点**。方向不同于补证18 §6.2（无 `+0x3a8/+0x3b0` 静态偏移 store、metadata accessor `0x10042d62c` 0 调用），结论一致（两条独立证据链）。

### 2.7 类型描述符 / 元数据 / 字段表 —— 对应 §1.5（全部现算，含 2 处更正）
**(a) nominal type 描述符 `0x1009dc408`**（由 §2.1 的 `0x10098f804 + 0x4cc04` 得到）原文 0x20 字节：
```
0001009dc408: 51 00 00 00 | 58 ae ff ff | c0 33 fb ff | 18 12 a5 ff
0001009dc418: 5c e0 0c 00 | 1a 00 00 00 | 02 00 00 00 | 51 00 01 00
```
| 偏移 | raw | 语义 | 落地（复算） |
|---|---|---|---|
| +0x00 | `0x00000051` | ContextDescriptorFlags：低 5 位 `0x11` = Kind **Struct(17)**；bit `0x40` = IsUnique | — |
| +0x04 | `0xfffeae58` | Parent（直接相对） | `0x1009dc40c − 0x151a8 = 0x1009c7264`（模块上下文） |
| +0x08 | `0xfffb33c0` | Name（直接相对） | `0x1009dc410 − 0x4cc40 = 0x10098f7d0`，原文 ASCII `PageCurlReaderView\0`（文件内唯一该串，前后为 `CurlInput\0` / `PanOrigin\0`） |
| +0x0c | `0xffa51218` | AccessFunction（直接相对） | `0x1009dc414 − 0x5aede8 = 0x10042d62c`（metadata accessor，补证18 已列：0 调用） |
| +0x10 | `0x000ce05c` | Fields（直接相对） | `0x1009dc418 + 0xce05c = 0x100aaa474`（`__TEXT,__swift5_fieldmd`） |
| +0x14 | `0x0000001a` | **NumFields = 26** | — |
| +0x18 | `0x00000002` | FieldOffsetVectorOffset = 2（单位 8 B → metadata + 0x10） | `0x100b31c48 + 0x10 = 0x100b31c58` |
| +0x1c | `0x00010051` | 下一描述符起始（`0x51` 型 flags + `0x0001` kind 位） | — |

**(b) 元数据槽 `0x100b31c48`**（`__DATA_CONST,__const`）原文：
```
000100b31c48: 00 02 00 00 00 00 00 00 | 08 c4 9d 00 00 00 e0 00
000100b31c58: 00000000 00000008 000000b0 00000158 00000200 000002c8 000002d0 000002d8
000100b31c78: 000002e0 000002f0 00000300 00000308 00000310 00000318 00000320 00000330
000100b31c98: 00000340 00000350 00000360 00000370 00000371 00000372 00000378 00000388
000100b31cb8: 00000398 000003a8 | f4 62 02 00 00 00 10 00 ...
```
- `+0x00` = `0x0000000000000200` → MetadataKind `0x200` = **Struct**（与描述符 kind 一致）。
- `+0x08` = `08 c4 9d 00 00 00 e0 00`，`r175_macho.py` 解出 `fixup=('rebase', 4305306632)`，`4305306632 = 0x1009dc408` ⇒ 元数据里回指同一个类型描述符，**闭环印证**。
- `+0x10` 起 **26 个 u32 字段位移**（原文逐个抄录，自 `0x100b31c58` 起）：`0x0, 0x8, 0xb0, 0x158, 0x200, 0x2c8, 0x2d0, 0x2d8, 0x2e0, 0x2f0, 0x300, 0x308, 0x310, 0x318, 0x320, 0x330, 0x340, 0x350, 0x360, 0x370, 0x371, 0x372, 0x378, 0x388, 0x398, 0x3a8`（严格单调递增、共 26 项；26×4 = 0x68 → 止于 `0x100b31cc0`）；末尾字段 0x3a8 再加一个闭包对 16 B ⇒ 总长 `0x3b8 = 952 B`，与 §1.2 三个 thunk 的 `memcpy 0x3b8` 完全吻合（三处独立数据互相印证：26 项位移 / `memcpy #0x3b8` / 26 条字段记录）。
- `0x100b31cc0` 起紧接着是 `__DATA_CONST` 的要求指针数组（首项 `f4 62 02 00 00 00 10 00`，rebase 型 fixup），说明元数据与见证表数据在同一 `__const` 块内连续排放。

**(c) FieldDescriptor `0x100aaa474`** 原文：
```
000100aaa474: 18 0a fe ff | 00 00 00 00 | 00 00 0c 00 | 1a 00 00 00
000100aaa484: 00 00 00 00 | 00 00 00 00 | 28 e7 fc ff | 7b ec fe ff
```
- `+0x00` MangledTypeName（直接相对）`0xfffe0a18` → `0x100aaa474 − 0x1f5e8 = 0x100a8ae8c`（`__TEXT,__swift5_typeref`，非纯字符串，见 §2.8）。
- `+0x04` Superclass = 0（struct 无父类）。
- `+0x08` = `0x000c0000` 拆两半：u16 **Kind = 0x0000（Struct）**、u16 **FieldRecordSize = 0x000c = 12**。
- `+0x0c` = **NumFields = 0x1a = 26**；`+0x10` / `+0x14` 各 0（本 ABI 的两个保留字）⇒ 字段记录数组从 `+0x18 = 0x100aaa48c` 起。
- 26 条 × 12 B ⇒ 末条起 `0x100aaa5b8`，数组止于 `0x100aaa5c4`，与 `+0x18 + 26*12` 精确重合（无越界、无多余字）。
- 26 条记录的第 1 个字全部解出**可读字段名**（`FieldName` 是**直接相对**，低位不代表"间接"，落点允许是奇数地址，例如第 1 条名字落在 `0x100a99107`）：`pageMode, currentPage, previousPage, nextPage, settings, textColor, backgroundColor, annotations, onSelectionAction, onSelectionStateChange, suppressUpdateAnimation, automaticTurnRequest, visualPullOffset, bookmarkGestureEnabled, onPreviousPage, onNextPage, onPullDownOffset, onPullDownBookmark, onToggleControls, isAtEnd, isPageReady, isSceneActive, onForegroundRecoveryFailure, onManualInteraction, onMissingAdjacentPage, onCommitPreparedPage` —— 26/26 可读，且与 §2.7(b) 的 26 个位移一一配对后**每项跨度都与字段名语义自洽**（11 个 `on*` 回调全部落在 16 B 闭包槽上：`onSelectionAction/onSelectionStateChange/onPreviousPage/onNextPage/onPullDownOffset/onPullDownBookmark/onToggleControls/onForegroundRecoveryFailure/onManualInteraction/onMissingAdjacentPage/onCommitPreparedPage`；`isAtEnd/isPageReady/isSceneActive` 三个连着占 `0x370/0x371/0x372` 各 1 B）。⇒ **字段名 + 偏移 + 跨度 三者互证，是硬结论**。
- **更正（布局表述）**：上一轮写的"每条 = [+0] 名、[+4] flags(0/2)、[+8] MangledTypeName"只在第 1～25 条成立；**第 26 条**（`onCommitPreparedPage` @ `0x100aaa5b8`）实测为 `[+0]=0xfffeed78`（名 → `0x100a99330`）、`[+4]=0xfffe0abe`（类型 → `0x100a8b07a`，`__swift5_typeref`）、`[+8]=0x00000000`（flags=0）。即末条把类型放 `+4`、flags 放 `+8`，与前 25 条相反。本轮**未能解释**这一例外（列入 §3）。

### 2.8 §1.5 标「存疑」的 mangled 类型串：逐条核验（硬证据 = 跨度；类型串作交叉参考）
判定规则（不依赖类型串本身）：`跨度 = 下一字段位移 − 本字段位移`（末字段用 `0x3b8` 收尾）。
- 1 B ⇒ `Bool`/`UInt8` 级；
- 8 B ⇒ 单个 8 字节标量（`Int`/`Double`/`CGFloat`/引用/`Bool`+7 B 填充）；
- 16 B ⇒ 闭包对（fn + ctx，`yyc` 家族）。

| # | 字段 | 位移 | 跨度 | 该条记录的类型字原文 | 跨度假定 | 核验结论 |
|---|---|---|---|---|---|---|
| 4 | settings | 0x200 | **0xc8 = 200 B** | → `0x1009ead8a` = ASCII `So7UIColorC` | 200 B 结构体 | **冲突**：`So7UIColorC`（8 B ObjC 类）不可能占 200 B ⇒ 该类型串**不能**是 settings 的类型 |
| 5 | textColor | 0x2c8 | 8 B | 同址 `So7UIColorC` | UIColor(8) | **相容** ✓ |
| 8 | onSelectionAction | 0x2e0 | 16 B | → `0x1009ead3a` = `ySbc`（`(Swift.Bool) -> ()`） | 闭包 | **相容** ✓ |
| 9 | onSelectionStateChange | 0x2f0 | **16 B** | → `0x100a5cd5c` = ASCII `Sb` | 闭包对 | **冲突**：16 B 槽 ⇒ 是两字闭包，**既不是 `Sb` 也不是 `Si`**；§1.5 的 `Sb(存疑)` **更正为「16 B 闭包对，符号签名未证实」** |
| 10 | suppressUpdateAnimation | 0x300 | 8 B | → `0x1009ea59c` = `Si` | Int(8) | **相容** ✓ |
| 12 | visualPullOffset | 0x310 | 8 B | → `0x100a5cd5c` = `Sb` | Bool(1)+7 填充 **或** 8 B 标量 | **未证实**：跨度 8 B 与 `Sb` 相容（下一字段 0x318 是闭包，8 B 对齐，1 B Bool + 7 B 填充合法），但同样容得下 `Double`/`CGFloat` ⇒ 不能定论（§3） |
| 13 | bookmarkGestureEnabled | 0x318 | 8 B | → `0x100a5d43c` = ASCII `yyc`（`() -> ()`） | 闭包需 16 B | **冲突** ⇒ 该串不是本字段类型（8 B 槽只可能是 `Bool`+填充或标量） |
| 14/16/17 | onPreviousPage / onPullDownOffset / onPullDownBookmark | 0x320/0x340/0x350 | 16 B | 同址 `yyc` | 闭包 | **相容** ✓（`() -> ()`） |
| 18 | onToggleControls | 0x360 | **16 B** | → `0x100a5cd5c` = `Sb` | 闭包对 | **冲突**（同 #9）⇒ `Sb` 不是本字段类型 |
| 19 | isAtEnd | 0x370 | 1 B | → `0x100a5cd5c` = `Sb` | Bool(1) | **相容** ✓（`0x370/0x371/0x372` 三连 1 B 是 Bool 打包的铁证） |
| 20 | isPageReady | 0x371 | 1 B | `Sb` | Bool(1) | **相容** ✓ |
| 21 | isSceneActive | 0x372 | 1 B（+5 B 对齐填充到 0x378） | → `0x100a5d43c` = `yyc` | 闭包需 16 B | **冲突** ⇒ §1.5 的「闭包(存疑)」**更正为「1 B，Bool 级；不是闭包」** |
| 22 | onForegroundRecoveryFailure | 0x378 | 16 B | `yyc` | 闭包 | **相容** ✓ |
| 23 | onManualInteraction | 0x388 | 16 B | → `0x100a78af4` = `ySic`（`(Swift.Int) -> ()`） | 闭包 | **相容** ✓ |
| 1/2/3 | currentPage / previousPage / nextPage | 0x8/0xb0/0x158 | 各 0xa8 = 168 B | → `0x100a8af12`（typeref，`#1` 与 `#2` 同址） | 168 B 结构体 | 类型串**未证实**（typeref 记录，见下） |
| 0/6/7/11/15/24/25 | pageMode / backgroundColor / annotations / automaticTurnRequest / onNextPage / onMissingAdjacentPage / onCommitPreparedPage | — | — | → `0x100a5d008`、`0x1009ead22`、`0x100a78b9a`、`0x100a5cfe4`、`0x100a78aec`、`0x100a8af9a`、`0x100a8b07a`（全部落在 `__TEXT,__swift5_typeref` 的记录内部，首字节非 ASCII） | — | **未证实**：指向符号化 typeref 记录，非纯 mangled 串 |

**typeref 记录的实测形状**（供后续接续，原文直接给出）：
```
000100a8ae8c: 01 7b 15 f5 ff 00 53 6f 32 30 55 49 50 61 67 65   → [0x01][rel 0xfff5157b][0x00] "So20UIPage"
000100a8af12: 02 2d d3 08 00 53 67 00 …                        → [0x02][rel 0x0008d32d] "Sg\0"
000100a5cd5c: 53 62 00 00 79 02 8e 0f 0c 00 63 53 67 00 …     → "Sb\0"（纯串，后接另一条记录）
```
- `0x100a8ae8c` 的 `[0x01]`+rel 记录：rel 取 `0xfff5157b`（自址 `0x100a8ae8d` 起算）→ `0x1009dc408`（就是 PageCurlReaderView 描述符本身，与 §2.1 的 NominalType 落点相同），其后紧跟 ASCII `So20UIPageViewControllerCSgXw`（`Swift.Optional<UIPageViewController>`，`Xw` 后缀）；这与 §2.4 UIVCR #1/#2 关联类型（`UIViewControllerType = UIPageViewController?`、`Coordinator`）互证。
- `0x100a8af12` 的 `[0x02]`+rel 记录：rel `0x0008d32d` → 槽 `0x100b58240`（`__DATA,__objc_const`，`fixup=('rebase', 4305222000)`），后跟后缀串 `Sg`（Optional）与 `SS4page_SS5style…` 类标识符串。
- ⇒ 这些记录属 Swift 的**符号化 mangled name（relative mangled name）**编码（1 字节 kind + 4 字节相对指针 + 后缀串，后缀可再引用外部元数据槽）。本轮**未完成**该编码的完整解码（尤其 `0x02` 型记录），因此：
  - 纯串可读者（`So7UIColorC`/`ySbc`/`Sb`/`Si`/`yyc`/`ySic`）**只在其与跨度相容时才采信**（相容并采信：#5 `So7UIColorC`、#8 `ySbc`、#10 `Si`、#14/#16/#17/#22 `yyc`、#19/#20 `Sb`、#23 `ySic`；相容但不能定论：#12 `Sb`；判**误配**：#4、#9、#13、#18、#21）；
  - 其余全部标**未证实（指向 `__swift5_typeref` 符号化元数据 / 外部 ObjC 元数据）**，不猜。
- 反证"按索引直读类型串不可靠"的独立证据：`#4 settings` 的跨度 200 B 与 `So7UIColorC` 直接矛盾、`#13`/`#21` 的 `yyc` 与 8 B/1 B 跨度矛盾。⇒ 上一轮表格里"类型线索"一列**不能**按索引直接引用；字段名/偏移/跨度三列才是硬结论。

### 2.9 `0x10041d3f4` / `0x10041e794` 的函数边界与归属 —— 对应 §1.6
`/tmp/txtr/r176_fstarts.json`（30460 条，LC_FUNCTION_STARTS 解析）现算：
```
0x10041d3f4  next 0x10041d478  size 0x84  (132 B)
0x10041e794  next 0x10041eb94  size 0x400 (1024 B)
```
同轮一并核到的、本报告引用的函数边界（供复算，均为 r176 值）：
`0x10042a578→0x10042a59c (0x24)`、`0x10042a38c→0x10042a3d4 (0x48)`、`0x10042a3d4→0x10042a424 (0x50)`、`0x10042a424→0x10042a474 (0x50)`、`0x10042a474→0x10042a4d8 (0x64)`、`0x10042d7c8→0x10042d7cc (0x4，入口 thunk)`、`0x10043743c→0x10043747c (0x40)`、`0x10019df60→0x10019df90 (0x30)`、`0x1000d725c→0x1000d7260 (0x4)`。
- `0x10042a578` 实测 **0x24 = 36 B = 9 条指令**（§2.3 列出的 9 条），无分支、无 store 到 `[x19,#…]`（即不触碰 26 字段中的任何一格）。
- 补充观察：`0x10041d3f4` 与 `0x10041d478` 这两个起点在 `full.asm` 里作为 `b` 目标出现于 `0x10043742c: ldp x0, x1, [x20, #0x10] / b 0x10041d3f4` 与 `0x100437434: ldp x0, x1, [x20, #0x10] / b 0x10041d478` —— 即它们是一对同族 thunk/vtable 槽的尾调目标，与 PageCurlReaderView 的构造链（`memcpy 0x3b8` / 见证 thunk / `0x100b31c48` 元数据槽）无交集；`0x10041e794`（1024 B）同样不在该链上。⇒ §1.6 的判定维持，且"不在构造链"现在有了更强的旁证（它们是别的调用族的尾调目标）。

## 3. 未证实项（残余，逐条列清）
1. **闭包字段的具体符号签名**（`onSelectionStateChange` +0x2f0、`onToggleControls` +0x360，以及 `pageMode` / `backgroundColor` / `annotations` / `automaticTurnRequest` / `onNextPage` / `onMissingAdjacentPage` / `onCommitPreparedPage`、`currentPage/previousPage/nextPage`）：这些字段的类型字指向 `__TEXT,__swift5_typeref` 的**符号化 mangled name 记录**（形如 `[kind 0x01/0x02][4B 相对指针][后缀串]`，见 §2.8 原文），本轮未完成该编码（尤其 `0x02` 型）的完整解码 ⇒ **未证实（指向符号化元数据 / 外部元数据槽）**。可确定的只有宽度类别（跨度）。
2. **`FieldRecord` 末条（#25 onCommitPreparedPage）排列与前 25 条相反**（类型在 +4、flags 在 +8=0）的现象，本轮**未解释**（疑与"最后一字段为 16 B 闭包对/编译器尾记录布局"有关，未验证）。
3. **`FieldRecord` 第 +4 字取值 0/2 的语义**（前 18 条 0、后 7 条 2）未证实：疑为 Swift ABI 的 `FieldRecordFlags`（IsVar 之类），未取到可核对的符号/规范原文。
4. **§2.8 中判为"误配"的 5 条**（#4 settings、#9、#13、#18、#21）：只能证明"按索引直读的类型串与跨度矛盾"，**未能**给出正确类型串 ⇒ 正确类型串属未证实。
5. **§1.2 的 3 条 typeref 见证（UIVCR #0/#1/#2）与 View 表 #0/#1**：仅按槽符号识别为"对 View 的继承一致性 / UIViewControllerType / Coordinator / Body 关联类型"；其 typeref 记录的完整解码未做（例：`0x100a8afb1` 起的记录内容未逐字节写出）。
6. **`0x10019df60`（sizeThatFits 见证）尾调的 `0x1009738e0`**：落点未在 stubmap 键里命中（stubmap 有 `0x1009738f8`/`0x100973904`/`0x100973910`/`0x10097391c` 等），因此其精确符号名未证实（推断为 SwiftUI 侧 `UIViewControllerRepresentable.sizeThatFits` 扩展默认实现，**推断依据**：同表 #8/#9 的 `b 0x100973904`/`b 0x1009738f8` 已由 stubmap 证实为同协议扩展默认实现，且地址相邻）。
7. **`PageCurlReaderView` 的实际使用点**：本二进制内未找到（View 见证表 getter 0 调用 + 无 `0x3a8/0x3b0` 构造 store + metadata accessor 0 调用）。这不等于"该类型是死代码"——它可能由 SwiftUI 的元数据反射/运行时注册消费，或由未导出的泛型路径动态取用；**未证实其运行时可达性**，也**未证实**是否存在其它二进制（App Extension / 旧版本）内的构造点。
8. **`0x1009c7264`（Parent）指向的模块上下文**只做了地址复算，未解析其模块名（若后续需要确认模块归属，可继续）。

## 4. 下一步建议
1. **解码 `__swift5_typeref` 符号化记录**（解 §3.1/§3.4 的唯一路径）：用 Swift ABI 的 "relative mangled name" 语法对 `[kind][relptr][suffix]` 逐条还原；先拿 3 个已知答案做标定样本——`0x1009ead3a → ySbc`（#8 onSelectionAction，已知 `(Bool)->()`）、`0x1009ea59c → Si`（#10）、`0x100a8af12 → ?`（#1 currentPage，168 B 结构体）——把 `0x02` 型记录的语义定下来，再回填 #0/#6/#7/#11/#15/#24/#25。
2. **用成员访问代码独立定类型**（绕开元数据）：在 `full.asm` 里找同时出现 `#0x370/#0x371/#0x372` 或 `#0x3a8/#0x3b0` 的函数（应为 PageCurlReaderView 的成员访问/初始化代码），看对 `#0x2f0`、`#0x360` 是 `ldp/strp` 两字（闭包）还是 `ldrb`（Bool），以及对 `#0x310` 是 `ldr d?`/`ldrb`。这能把 §3.1/§3.4 的"宽度类别"升级为"逐字段确定"。
3. **补 §1.2 的 typeref 三条**：把 `0x100a8afb1`、`0x100a8ae5d`、`0x100a8ae87` 三条记录按 §2.8 的形状逐字节写出并解，确认 `UIViewControllerType = Optional<UIPageViewController>`、`Coordinator = PageCurlReaderView.Coordinator`（后者可由 `_TtCV10txt_reader18PageCurlReaderView11Coordinator` 的 ObjC 名与 `0x1004229a0` 的 init 交叉印证）。
4. **解释 FieldRecord 末条例外**（§3.2）：在系统 dylib 里找同版本 Swift 编译的、字段数>0 的 struct FieldDescriptor 做横向对比（例如本二进制相邻的 `0x100aaa5c4` 起的下一条字段描述符），看是否普遍如此。
5. **可达性复核**（§3.7）：若要回答"PB 里 ebook 的 pageCurl 模式到底走不走这条链"，应转去 `EPUB-翻页状态机.md` / 跨章 CFG 方向的调用图，而不是继续在本类型上挖；本类型侧的证据链到此闭合。
