# EPUB 完整实现 · 补证 20 —— PageCurlReaderView 的 SwiftUI View.body 见证与构造点（第 179 轮）

> 进程：先落盘草稿，随后逐节追加（file_edit）。
> 工具：python3 读 `/tmp/txtr/Payload/txt-reader.app/txt-reader` 与 `/tmp/txtr/full.asm`；函数边界只用 `/tmp/txtr/r176_fstarts.json`（LC_FUNCTION_STARTS）；未用 r2 批量。

## 0. 状态
本节为过程稿；结论汇总见 §1，取证细节见 §2 起。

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
  | 7 | 0x10098f8a0 | 0xff80e6c0 | 0x10019df60 | 未展开（本轮边界内，见 §5 待验证） |
  | 8 | 0x10098f8a8 | 0xff7479b4 | 0x1000d725c | 未展开 |
  | 9 | 0x10098f8b0 | 0xff7479b0 | 0x1000d7260 | 未展开（与 #8 相邻 4 字节，疑为同族 thunk 对） |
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
- 类型串一列多数字节可读但存疑（记录对齐/间接层未逐条验证），已在 §5 列为待验证；**字段名与偏移一列是硬结论**（26/26 名称可读、偏移向量单调、总长吻合）。

### 1.6 【结论】`0x10041d3f4` 与 `0x10041e794` 的归属（r176_fstarts.json）
- `0x10041d3f4` 是**独立函数起点**（下一函数 `0x10041d478`，长 0x84 = 132 B）；`0x10041e794` 是**独立函数起点**（下一函数 `0x10041eb94`，长 0x400 = 1024 B）。
- 两者都**不在**构造链上（无 `memcpy 0x3b8`、无 `adrp+add` 取 `0x100b31c48`、无 `bl 0x10042a4xx` 见证 thunk），判定见 §4。

## 2. 取证过程
（待填）

## 3. 未证实项
（待填）
