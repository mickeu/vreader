# 静页阅读反汇编取证 · TOC 目录跳转专项 补证 20（第 385 轮 B）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证19.md`（第 381 轮）§六 / §七 残线。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（唯一可信）。反汇编：`/tmp/txtr/full.asm`（上界 `0x100977344`）。
> 本轮范围：只做点名的 4 条（U-19-B、U-19-A、U-18-F、`_state` JSON 顶层结构）。**只读**；未改 `进度.md`，未碰 `/tmp/vr-tools`。
> 新脚本前缀 `r385b_`，全部在 `/tmp/txtr/`（见 §六）。

## 一、结论汇总

| # | 项 | 结论 | 级别 |
|---|---|---|---|
| **U-19-B** | `EbookReaderView` 字段偏移向量（FOV）基址 | **基址 = metadata + 0x10**，本轮不是抽样，而是**直接证明**：该类型的元数据补全函数 `0x1000aa800` 末段 `add x4, x19, #0x10` + `mov w2, #0x46`(70) + `bl 0x100976fb8`=`swift_initStructMetadata`，而该运行的形参第 5 个正是 `uint32_t *fieldOffsets`。⇒ FOV[0] 在 `md+0x10`，字段 i 的偏移 = `*(int32*)(md + 0x10 + 4*i)`。与 384b 校准的「非泛型 ⇒ FOV 基址 = md+0x10」完全一致 | **闭合** |
| **U-19-B（续）** | 能否静态读出 70 个偏移**数值** | **不能**：`EbookReaderView` 的元数据是**运行期构造**的（访问器 `0x1000a1a40` → `0x10002aad8` → `swift_getSingletonMetadata`），静态模板在 `0x100b6e810`，其 FOV 区 70 个字**全为 0**；偏移值由 `swift_initStructMetadata` 依 70 个字段类型在运行期算出。静态取值方式见 §三 U-19-B-4（给出算法 + 全 70 字段名/类型表，可直接重算） | **闭合（不可静态取值）+ 已给替代路径** |
| **U-19-B（副产物）** | 字段记录（`__swift5_fieldmd` FieldRecord）**布局更正** | 实测记录为 `+0 Flags(u32) / +4 MangledTypeName(rel32) / +8 FieldName(rel32)`，字段名是 **C 串**（无长度前缀）；不是「+0 name / +4 type / +8 flags」 | **闭合（更正）** |
| **U-19-A** | `0x100b1e410` rebase 目标 → `_GeometryActionModifier<?>` 的 `Value` | `('rebase', 4305286040)` = `0x1009d7398` = **`CoreGraphics.CGSize`** 的结构描述符（kind=17，2 字段 `width`/`height`，均 `CGFloat`）。⇒ typeref 里的 `_GeometryActionModifier<…SR2 0x100b1e410…>` = **`_GeometryActionModifier<CoreGraphics.CGSize>`**。⇒ **U-18-A 由「强推断」升为闭合** | **闭合** |
| **U-18-F** | `0x1009eada0` 类型记录 = `onMove` 字段类型 | 流原文 `y<SR2 0x100b18098(REBASE→0x1009d737c struct EbookLocation)>c` ⇒ **`(EbookLocation) -> Void`**（`y`=bound-generic 起点、`c`=函数类型）。⇒ 补证19 的「形态」升为**类型级闭合** | **闭合** |
| **U-18-F（续）** | onMove 的**调用/分派点** | 找到 4 处 `bl 0x100077fd0`(=`ContinuousEPUBView` 元数据访问器) + `ldrsw x8,[x0,#0x40]` 组合：**`0x10006dc20`、`0x10006e394`、`0x100070634`、`0x100070988`**。字偏移 `0x40` 对应索引 `(0x40-0x10)/4 = 12` = **`onMove`** —— 同时是 U-19-B 的**第二例校准**。以 `0x10006dc24` 为代表：`ldp x21,x20,[x8]` 取 16 B thick closure → `add x0,x19,#0x2a0` → `blr x21` | **闭合（调用点已定位）**；「switch 跳表归属」仍**未证实**（本处不是跳表，是直接 `ldrsw+blr` 闭包调用） |
| **`_state`** | `EbookReaderView._state`（104 B）的 JSON 顶层结构 | `_state` 类型 = `SwiftUI.State<EbookReadingState>`（type stream `0x1009eb232`：`<SR2 0x100b1c068 State Mn> y <SR2 0x100b18188 REBASE→0x1009d7728 struct EbookReadingState> G`）。`EbookReadingState`(0x1009d7728) **3 字段**：`printCompatibilityVersion: Int?` / `location: EbookLocation` / `bookmarks: [EbookBookmark]`。⇒ `readonly-reading-state.json` 顶层 key = 这 3 个（与题给的 printCompatibilityVersion/location/bookmarks **逐字吻合**） | **闭合** |
| **`_state`（续）** | 嵌套结构 | `EbookLocation`(0x1009d737c) 5 字段：`section/fraction/chapterFraction/fragment/pdfPoint`；`EbookBookmark`(0x1009d7830) 4 字段：`id/location/label/createdAt` | **闭合** |

## 二、方法与口径

- 地址→文件偏移：`fileoff = vaddr - 0x100000000`（Python 64 位整数）；反汇编切片 `r326_dump.py <lo> <hi>`。
- **FOV 基址**：`FOV 基址 = md + 0x10 + 8×NumParams + 8×R0`（384b 校准）。非泛型（`flags & 0x80 = 0`）⇒ R0=0、NumParams=0 ⇒ **md+0x10**；字段 i 的字偏移 = `0x10 + 4*i`。
- **描述符 `TargetStructDescriptor`**（本轮实测复核）：`+0x00 Flags / +0x04 Parent / +0x08 Name / +0x0C AccessFn / +0x10 Fields(rel) / +0x14 NumFields / +0x18 FieldOffsetVectorOffset / +0x1C InitializationCache(rel) / +0x20 IncompleteMetadata(rel) / +0x24 CompletionFunction(rel)`。
- **`__swift5_fieldmd` FieldRecord 12 B（本轮更正）**：`+0 Flags(u32) / +4 MangledTypeName(rel32，基准=该字段自身地址) / +8 FieldName(rel32，基准=该字段自身地址)`；FieldName 指向 **NUL 终止 C 串**（无长度前缀字节）。
- **mangled type 流**：`+4` 的 rel32 目标**直接**是 mangled 字节流起点（**不是** 8 B `{rel32,len}` typeref 记录）。流内 `0x01 <rel32>` = SR1（直指描述符）、`0x02 <rel32>` = SR2（指向 GOT 槽，rel 基准 = rel32 字段自身地址）、`0x00` = 流结束。
- 名称解析：`r358_binds.json`（GOT → 导入名）、`r171_fixups.pkl['fix']`（`bind` / `rebase`）；stub 名 `stubmap.json`。

## 三、逐条证据

### U-19-B　FOV 基址 = `metadata + 0x10`（闭合）

#### 1) 访问器 → 运行期元数据构造（证明「md 不是静态的」）

`r326_dump.py 0x1000a1a40 0x1000a1a54`（`EbookReaderView` 元数据访问器）：

```
1000a1a40  adrp x1, 0x100b6e000
1000a1a44  add  x1, x1, #0x7b8      ; x1 = 0x100b6e7b8 = InitializationCache（= desc+0x1C 的 rel32 目标）
1000a1a48  adrp x2, 0x1009d7000
1000a1a4c  add  x2, x2, #0xd74      ; x2 = 0x1009d7d74 = EbookReaderView 类型描述符
1000a1a50  b    0x10002aad8         ; 通用「单例元数据」取用桩
```

`0x10002aad8` 的首段：

```
10002aad8  mov  x8, x0
10002aadc  ldr  x0, [x1]            ; 读 InitializationCache 槽
10002aae0  cbz  x0, 0x10002aaec     ; 空 ⇒ 去构造
10002aaec  stp  x29, x30, [sp, #-0x10]!
10002aaf4  mov  x0, x8
10002aaf8  mov  x1, x2              ; x1 = 描述符
10002aafc  bl   0x100976eec         ; = swift_getSingletonMetadata
```

`stubmap.json`：`0x100976eec -> swift_getSingletonMetadata`。

#### 2) 描述符的 trailing 初始化记录（`+0x1C..+0x27`）

| 字段 | ContinuousEPUBView `0x1009d7c58` | EbookReaderView `0x1009d7d74` |
|---|---|---|
| `+0x10` Fields(rel) | `0xcb14c` → `0x100aa2db4` | `0xcb294` → `0x100aa3018` |
| `+0x14` NumFields | `18` | `70` |
| `+0x18` FieldOffsetVectorOffset | `2` | `2` |
| `+0x1C` InitializationCache | `0x1965bc` → `0x100b6e230` | `0x196a28` → `0x100b6e7b8` |
| `+0x20` IncompleteMetadata | `0x1965d8` → `0x100b6e250` | `0x196a7c` → `0x100b6e810` |
| `+0x24` CompletionFunction | `0xff6b4a78` → **`0x10008c6f4`** | `0xff6d2a68` → **`0x1000aa800`** |

`IncompleteMetadata` 静态模板（`md` 候选）实测：

```
0x100b6e250 (ContinuousEPUBView) : [0]=0x0000000000000200  [8]=0x55000000009d7c58  FOV(18 字) 全 0
0x100b6e810 (EbookReaderView)    : [0]=0x0000000000000200  [8]=0x22500000009d7d74  FOV(70 字) 全 0
```

⇒ 静态模板里 **70 个偏移字全为 0**，偏移值是运行期写入的 ⇒ **「md 实址 + md+0x10.. 70 项」在静态文件里不存在**，不能直接读出数值。这一条就是题面预留的「若 md 动态不可得」分支。

#### 3) **闭合证据**：补全函数把 `md+0x10` 作为 `fieldOffsets` 传给 `swift_initStructMetadata`

`r326_dump.py 0x1000aaac0 0x1000aaae0`（`EbookReaderView` 的 CompletionFunction `0x1000aa800` 末段，原文）：

```
1000aaac4  mov  x3, sp            ; x3 = 栈上 fieldTypes 指针数组（[sp], stride 8，共 70 项）
1000aaac8  add  x4, x19, #0x10    ; x4 = md + 0x10   ← …… fieldOffsets
1000aaacc  mov  x0, x19           ; x0 = md
1000aaad0  mov  w1, #0x100        ; w1 = StructLayoutFlags 0x100
1000aaad4  mov  w2, #0x46         ; w2 = 70 = NumFields
1000aaad8  bl   0x100976fb8       ; = swift_initStructMetadata
```

`stubmap.json`：`0x100976fb8 -> swift_initStructMetadata`。运行期源码（`/tmp/rt_dl/Metadata.cpp:2924`）签名：

```cpp
void swift::swift_initStructMetadata(StructMetadata *structType,
                                     StructLayoutFlags layoutFlags,
                                     size_t numFields,
                                     const TypeLayout *const *fieldTypes,
                                     uint32_t *fieldOffsets);
```
`assignUnlessEqual(fieldOffsets[i], offset)` —— 第 5 参就是 FOV 首地址。

⇒ **`fieldOffsets = md + 0x10`，一项 4 B，索引 = `(字偏移-0x10)/4`。U-19-B 闭合。**

#### 4) 第二例校准：`ContinuousEPUBView.onMove`(#12) 的 `ldrsw` 站点 = `#0x40`

字偏移应为 `0x10 + 4×12 = 0x40`。全量扫 `full.asm`：在有 `bl 0x100077fd0`（`ContinuousEPUBView` 元数据访问器，33 处调用点）的函数内匹配 `ldrsw/ldursw ..., #0x40]`，命中 **4 处**：

| 站点 | 指令原文 |
|---|---|
| `0x10006dc24` | `ldrsw x8, [x0, #0x40]` |
| `0x10006e398` | `ldrsw x8, [x0, #0x40]` |
| `0x100070638` | `ldrsw x8, [x0, #0x40]` |
| `0x10007098c` | `ldrsw x8, [x0, #0x40]` |

`0x40 = 0x10 + 4×12` ⇒ 与「基址 md+0x10」完全一致（若按描述符自报的 `FieldOffsetVectorOffset=2`（+0x8 基址）读，`#0x40` 会落到索引 14 = `onError`，与后续 `ldp x21,x20,[x8]`+`blr` 取闭包再传 `EbookLocation` 的形态矛盾：`onError` 的类型是 `(String) -> Void`）。**即 384b 的「FOV 基址 = md+0x10」口径成立。**

#### 5) 静态取值方式（70 字段偏移的替代路径）

不能读文件，但可**重算**：`swift_initStructMetadata` 的内部逻辑（`performBasicLayout`）是确定性算法：

```
off = 0; align_all = 1
for i in 0..<70:
    off = roundUp(off, align(type_i))
    FOV[i] = off
    off += size(type_i)
    align_all = max(align_all, align(type_i))
size = roundUp(off, align_all)
```
把它作用于下表（本轮流解码的 70 个字段类型，`r385b_ty.py --fields 0x1009d7d74` 原样输出）即可得到全表。

| # | 字段名 | 类型流地址 | 类型（`r385b_ty.py` 解码，`<SR…>` = 描述符/GOT 槽解析） |
|---|---|---|---|
| 0 | `book` | `0x100a5d3e8` | `<SR2 0x100b183a8 REBASE->0x1009d8f2c(struct,Book)>` |
| 1 | `_settings` | `0x100a5d3f4` | `<SR2 0x100b1c1d0 _$s7SwiftUI7BindingVMn>y<SR2 0x100b180c8 REBASE->0x1009d8e38(struct,ReaderSettings)>G` |
| 2 | `onProgressChange` | `0x100a5d424` | `ySd_<SR2 0x100b1d828 _$ss6UInt64VMn>Sgtc` |
| 3 | `onOpened` | `0x100a5d43c` | `yyc` |
| 4 | `onReadingSessionEnd` | `0x1009eb208` | `y<SR2 0x100b18258 REBASE->0x1009d8e7c(struct,ReadingSessionRecord)>c` |
| 5 | `onFinish` | `0x100a5d43c` | `yyc` |
| 6 | `onUnfinish` | `0x100a5cd20` | `yycSg` |
| 7 | `initialSearchTarget` | `0x1009eabee` | `<SR2 0x100b18190 REBASE->0x1009d84f0(struct,EbookSearchTarget)>Sg` |
| 8 | `onRequestClose` | `0x100a5cd20` | `yycSg` |
| 9 | `_dismiss` | `0x100a5d37c` | `<SR2 0x100b1aaa8 _$s7SwiftUI11EnvironmentVMn>y<SR2 0x100b1ac58 _$s7SwiftUI13DismissActionVMn>G` |
| 10 | `_scenePhase` | `0x1009eb1e8` | `<SR2 0x100b1aaa8 _$s7SwiftUI11EnvironmentVMn>y<SR2 0x100b1a9c8 _$s7SwiftUI10ScenePhaseOMn>G` |
| 11 | `_publication` | `0x1009eb210` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18160 REBASE->0x1009d7320(struct,EbookPublication)>SgG` |
| 12 | `_catalog` | `0x1009eb220` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySay<SR1 0x1009d7d58 ?>GG` |
| 13 | `_selectedCatalogID` | `0x100a5d524` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySiSgG` |
| 14 | `_source` | `0x1009eb1a8` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b19458 _$s10Foundation3URLVMn>SgG` |
| 15 | `_state` | `0x1009eb232` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18188 REBASE->0x1009d7728(struct,EbookReadingState)>G` |
| 16 | `_navigationID` | `0x100a5d358` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b19738 _$s10Foundation4UUIDVMn>G` |
| 17 | `_pageTurnRequest` | `0x1009eb1b8` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR1 0x1009d7b88 ?>SgG` |
| 18 | `_errorMessage` | `0x100a5d4ac` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySSSgG` |
| 19 | `_showMarks` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 20 | `_marksTab` | `0x1009eb24a` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b180a8 REBASE->0x1009da650(enum,ReaderMarkTab)>G` |
| 21 | `_showBookmarks` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 22 | `_showContents` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 23 | `_pageCount` | `0x1009eb258` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySiG` |
| 24 | `_pdfDocument` | `0x1009eb262` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySo11PDFDocumentCSgG` |
| 25 | `_readerReady` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 26 | `_hasRenderedEPUBPage` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 27 | `_saveTask` | `0x100a5d3c8` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` |
| 28 | `_showSettings` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 29 | `_showDisplay` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 30 | `_sessionAccumulator` | `0x100a5d550` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18388 REBASE->0x1009d9134(struct,ReadingSessionAccumulator)>G` |
| 31 | `_readingActivityClock` | `0x1009eb27c` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18250 REBASE->0x1009d8df0(class,ReadingActivityClock)>G` |
| 32 | `_sessionStartProgress` | `0x100a5d56c` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySdG` |
| 33 | `_previousIdleTimer` | `0x1009eb28a` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbSgG` |
| 34 | `_isVisible` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 35 | `_markedFinished` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 36 | `_finishAnimationVisible` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 37 | `_finishAnimationTask` | `0x100a5d3c8` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` |
| 38 | `_settingsPanelHeight` | `0x100a5d470` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b1dcf0 _$s12CoreGraphics7CGFloatVMn>G` |
| 39 | `_readerHeight` | `0x100a5d470` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b1dcf0 _$s12CoreGraphics7CGFloatVMn>G` |
| 40 | `_readerWidth` | `0x100a5d470` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b1dcf0 _$s12CoreGraphics7CGFloatVMn>G` |
| 41 | `_showSearch` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 42 | `_selectionSearchQuery` | `0x1009eb296` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySSG` |
| 43 | `_pendingEPUBNote` | `0x1009eb1c8` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR1 0x1009d7d0c ?>SgG` |
| 44 | `_searchTarget` | `0x1009eb1d8` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18190 REBASE->0x1009d84f0(struct,EbookSearchTarget)>SgG` |
| 45 | `_searchOrigin` | `0x1009eb2a0` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18098 REBASE->0x1009d737c(struct,EbookLocation)>SgG` |
| 46 | `_searchReturnLocation` | `0x1009eb2a0` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18098 REBASE->0x1009d737c(struct,EbookLocation)>SgG` |
| 47 | `_searchReturnWindow` | `0x100a5d460` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18378 REBASE->0x1009d908c(struct,ReaderSearchReturnWindow)>SgG` |
| 48 | `_pdfLocationProvider` | `0x1009eb2b0` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18098 REBASE->0x1009d737c(struct,EbookLocation)>SgycSgG` |
| 49 | `_bottomControlsHeight` | `0x100a5d470` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b1dcf0 _$s12CoreGraphics7CGFloatVMn>G` |
| 50 | `_controlsVisible` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 51 | `_openingPageHasChanged` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 52 | `_displayedNightMode` | `0x1009eb28a` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbSgG` |
| 53 | `_epubCanvas` | `0x1009eb2c4` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b181e0 REBASE->0x1009d7f9c(class,EPUBCanvasReference)>G` |
| 54 | `_epubSnapshot` | `0x1009eb2d2` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b181a8 REBASE->0x1009d82b8(struct,EPUBCanvasSnapshot)>SgG` |
| 55 | `_foregroundCanvas` | `0x1009eb2d2` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b181a8 REBASE->0x1009d82b8(struct,EPUBCanvasSnapshot)>SgG` |
| 56 | `_foregroundPaintTask` | `0x100a5d3c8` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` |
| 57 | `_continuousWebSession` | `0x100a5d358` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b19738 _$s10Foundation4UUIDVMn>G` |
| 58 | `_searchCanvasSnapshot` | `0x1009eb2d2` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b181a8 REBASE->0x1009d82b8(struct,EPUBCanvasSnapshot)>SgG` |
| 59 | `_searchRevealTask` | `0x100a5d3c8` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` |
| 60 | `_searchPresentationActive` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 61 | `_marksPresentationActive` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 62 | `_autoInterval` | `0x1009eb2e2` | `<SR2 0x100b1a8f0 _$s7SwiftUI10AppStorageVMn>ySiG` |
| 63 | `_autoScrollSpeed` | `0x100a5d3b4` | `<SR2 0x100b1a8f0 _$s7SwiftUI10AppStorageVMn>ySdG` |
| 64 | `_autoRunning` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 65 | `_autoCanResume` | `0x1009eb240` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` |
| 66 | `_autoTask` | `0x100a5d3c8` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` |
| 67 | `_themeRevealTask` | `0x100a5d3c8` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` |
| 68 | `_previousThemeSettings` | `0x1009eb2ec` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b180c8 REBASE->0x1009d8e38(struct,ReaderSettings)>SgG` |
| 69 | `_themeRevision` | `0x100a5d358` | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b19738 _$s10Foundation4UUIDVMn>G` |

> 表中 `<SR1 …>` / `<SR2 …>` 的解析：SR2 指向 GOT 槽，`r358_binds.json` 给 `_$s…Mn`（外部 nominal 描述符符号）或 `r171_fixups.pkl` 给 `('rebase', t)`，t 是**本二进制内的类型描述符**（已就地解出 `(kind,名字)`）。`y…G` = bound-generic 起止，`c` = 函数类型，`Sg` = Optional，`Sd` = Double，`Si` = Int，`Sb` = Bool，`SS` = String，`ScT` = `_Concurrency.Task`。
> 说明：本轮**没有**在二进制里找到任何静态存放这 70 个偏移字的数组（见 §三 U-19-B-2），所以「70 字段全偏移表」的**数值**列必须以 §三 U-19-B-5 的算法运行期/离线重算，本报告给出的是**重算所需的全部输入**（70 个字段名 + 70 个精确类型）。

---

### U-19-A　`0x100b1e410` 的 rebase 目标 = `CoreGraphics.CGSize`（闭合）

#### 1) fixup 记录

```
r171_fixups.pkl['fix'][0x100b1e410] == ('rebase', 4305286040)
4305286040 == 0x1009d7398
```

#### 2) `0x1009d7398` 的类型描述符头（`r326`/自写脚本直读）

```
0x1009d7398  v=0x00020011   ; Flags: kind = 0x11 = 17(Struct)
0x1009d739c  v=0xffffff08   ; Parent rel32 -> 0x1009d72a4（CoreGraphics 模块描述符）
0x1009d73a0  v=0xfffa1fd3   ; Name rel32  -> "CGSize"
0x1009d73a8  v=0x000cab60   ; Fields rel32
0x1009d73ac  v=0x00000002   ; NumFields = 2
0x1009d73b0  v=0x00000002   ; FieldOffsetVectorOffset = 2
```

`r377_tbl.py 0x1009d7398` 原样输出：

```
# desc 0x1009d7398 "CGSize" kind=17 NumFields(desc)=2 FOVOff=2 | FD@0x100aa1f08 RecSize=12 NumFields=2
  0 f=2 width                      普通存储/闭包          <sym02:_$s12CoreGraphics7CGFloatVMn>
  1 f=2 height                     普通存储/闭包          <sym02:_$s12CoreGraphics7CGFloatVMn>
# TALLY {'普通存储/闭包': 2} total=2
```

#### 3) 结论

- `0x100b1e410` 槽 = `_GeometryActionModifier<…>` 的泛型实参槽，rebase 指向 **`CGSize`**（`struct CGSize { width: CGFloat; height: CGFloat }`，16 B，与补证19 §三 U-18-A-5 量到的「16 字节、`stp d0,d1,[x19]`」宽度一致）。
- ⇒ 补证19 §三 U-18-A-4 里那几处 `_GeometryActionModifier<…SR2 0x100b1e410…>` 应读作 **`_GeometryActionModifier<CoreGraphics.CGSize>`**；连同 `<CGFloat>` 的 4 处一起，本函数的 typeref 里**确实存在 CGSize 实参**。
- ⇒ **U-18-A 升级为闭合**：`View.onGeometryChange(for: CGSize.self, of: { proxy in proxy.size }, action: { newSize in … })`，落地类型 = `SwiftUI._GeometryActionModifier<CGSize>`（`value: (GeometryProxy)->CGSize` + `action: (CGSize)->Void`，两个 thick closure = 32 B，写于 `0x100039b50..b70`）。
- 残留（不影响本结论）：`A64_` 替换表索引 64 的完整 demangle 仍缺 `swift-demangle`（U-19-D 维持未证实）。

---

### U-18-F　`onMove` 字段类型 + 调用点（闭合）

#### 1) `0x1009eada0` = `onMove`(#12) 的类型流（`r385b_ty.py`）

```
$ python3 r385b_ty.py 0x1009eada0
0x1009eada0  y<SR2 0x100b18098 REBASE->0x1009d737c(struct,EbookLocation)>c
```

字节级：`0x1009eada0` 起 `79 'y'`，`0x1009eada1` = `02` + rel32(+0x12cfa…) → 槽 `0x100b18098`，其 fixup = `('rebase', 0x1009d737c)`，描述符名 `EbookLocation`（struct，5 字段），流以 `63 'c'`（函数类型）结尾。

⇒ **`onMove: (EbookLocation) -> Void`**（`c`=函数类型；`y`=bound-generic 起点，`G` 缺失说明这里不是 `y…G` 包裹而是 `y` 前缀+结尾 `c` 的简写形态）。

`ContinuousEPUBView`(0x1009d7c58) 18 字段全表（本轮 `r385b_ty.py --fields` 原样，字段名来自 FieldRecord+8 的 C 串）：

| # | 字段名 | 类型 |
|---|---|---|
| 0 | `publication` | `EbookPublication`（SR1 0x1009d7320，12 字段） |
| 1 | `root` | `Foundation.URL` |
| 2 | `location` | `EbookLocation`（SR1 0x1009d737c） |
| 3 | `settings` | `ReaderSettings`（struct 0x1009d8e38） |
| 4 | `navigationID` | `Foundation.UUID` |
| 5 | `searchTarget` | `EbookSearchTarget?` |
| 6 | `pageTurnRequest` | `<?>?`（SR1 0x1009d7b88） |
| 7 | `onChapterAnchor` | `(Int, String) -> ()`（`ySi_SStc`） |
| 8 | `onLoading` | `() -> ()` |
| 9 | `onReady` | `() -> ()` |
| 10 | `onToggleControls` | `() -> ()` |
| 11 | `onEndAttempt` | `() -> ()` |
| 12 | **`onMove`** | **`(EbookLocation) -> ()`** |
| 13 | `onNavigate` | `(Foundation.URL) -> ()` |
| 14 | `onError` | `(String) -> ()` |
| 15 | `canvasReference` | `EPUBCanvasReference?`（class 0x1009d7f9c） |
| 16 | `selectionContext` | `<?>?`（SR1 0x1009d7bcc） |
| 17 | `onSearchReturnScroll` | `([String: Double], Double) -> ()?`（`ySDySSSdG_SdtcSg`） |

#### 2) 调用点（**不是** switch 跳表：是 `ldrsw` + 16 B thick closure + `blr`）

`r326_dump.py 0x10006dc10 0x10006dc60`（代表站点，另 3 处同形）：

```
10006dc20  bl    0x100077fd0        ; ContinuousEPUBView 元数据访问器（desc 0x1009d7c58）
10006dc24  ldrsw x8, [x0, #0x40]    ; FOV[(0x40-0x10)/4] = FOV[12] = onMove 偏移
10006dc28  add   x8, x20, x8        ; x8 = self + onMove 偏移
10006dc2c  ldp   x21, x20, [x8]     ; 取 16 B thick closure：(fn=x21, ctx=x20)
10006dc30  mov   x0, x20
10006dc34  bl    0x100977048        ; （推断）swift_retain(ctx)
10006dc38  add   x0, x19, #0x2a0    ; x0 = 实参：self 内 0x2a0 处的 EbookLocation
10006dc3c  blr   x21                ; ← onMove(EbookLocation) 真正调用点
10006dc40  add   x0, x19, #0x2a0
10006dc44  bl    0x1000283a8        ; 调用后销毁该 EbookLocation 局部副本
10006dc48  mov   x0, x20
10006dc4c  bl    0x100977030        ; swift_release(ctx)
```

- 4 个 `ldrsw …, #0x40` 站点：`0x10006dc24`、`0x10006e398`、`0x100070638`、`0x10007098c`（全部落在含 `bl 0x100077fd0` 的函数内）。
- ⇒ 补证19 U-18-F 要求的「onMove switch 归属」更正为：**onMove 没有 switch 跳表**，调用形态是「元数据 FOV 取偏移 → `ldp` 取 thick closure → `blr` 间接调用 ×4 处」。
- ⇒ 这也是 U-19-B 的**第二例校准**（索引 12 ↔ 字偏移 0x40）。


---

### `_state`（104 B）的 JSON 顶层结构（闭合）

#### 1) `_state` 字段类型 = `SwiftUI.State<EbookReadingState>`

`r385b_ty.py 0x1009eb232`（= 补证19 §七-4 点名的字段类型流地址）：

```
0x1009eb232  <SR2 0x100b1c068 _$s7SwiftUI5StateVMn> y <SR2 0x100b18188 REBASE->0x1009d7728(struct,EbookReadingState)> G
```

- `<SR2 0x100b1c068>`：`r358_binds.json` 该 GOT 槽绑定 `_$s7SwiftUI5StateVMn` = `SwiftUI.State` 的 nominal 描述符。
- `<SR2 0x100b18188>`：`r171_fixups.pkl` = `('rebase', 0x1009d7728)` → 就地解出 `struct EbookReadingState`。
- ⇒ `_state: State<EbookReadingState>`（非 Optional）。

#### 2) `EbookReadingState`（desc `0x1009d7728`，NumFields=3，FD `0x100aa2464`）字段表

`r385b_ty.py --fields 0x1009d7728`（字段名取 FieldRecord+8 的 C 串）：

| # | 字段名 | 类型流地址 | 类型 |
|---|---|---|---|
| 0 | **`printCompatibilityVersion`** | `0x100a5cf2c` | `Int?`（`SiSg`） |
| 1 | **`location`** | `0x1009ea5f4` | `EbookLocation`（`<SR1 0x1009d737c>`） |
| 2 | **`bookmarks`** | `0x1009eaa26` | `[EbookBookmark]`（`Say<SR1 0x1009d7830>G`） |

字段名串原文（0x100a92ab0 起）：`printCompatibilityVersion\0location\0…`、`0x100a92bc2` 起 `bookmarks\0…`。

⇒ `readonly-reading-state.json` 的**顶层 key 逐个对上**题给的 `printCompatibilityVersion / location / bookmarks`（3 个，无第 4 个）。

#### 3) 嵌套结构（JSON 二级 key）

| 结构 | desc | 字段（名 → 类型流） |
|---|---|---|
| `EbookLocation` | `0x1009d737c`（5 字段） | `section`→`0x1009ea59c`；`fraction`→`0x1009ea5fa`；`chapterFraction`→`0x100a5cda4`；`fragment`→`0x100a5ce5c`；`pdfPoint`→`0x100a5cfc0` |
| `EbookBookmark` | `0x1009d7830`（4 字段） | `id`→`0x1009eaae4`；`location`→`0x1009ea5f4`；`label`→`0x1009ea5de`；`createdAt`→`0x100a5cdf8` |
| `EbookPublication` | `0x1009d7320`（12 字段） | `title`/`author`/`sections`/`fixedLayout`/`rightToLeft`/`readerStyleVersion`/`navigationVersion`/`navigation`/`coverPath`/`coverVersion`/`printCompatibilityVersion`/`printSources` |

（`fraction`/`chapterFraction` 的类型流 = `0x1009ea5fa` 与 `0x100a5cda4`，与 `printCompatibilityVersion` 同族 `SiSg`/`Sd`；本轮未逐条 demangle，只给地址，见 §五。）

#### 4) 与「104 B」的关系

补证19 §三 U-18-E-3 实测 `_state` 处整块拷贝 = `0x68` = 104 B，随后 `bl 0x1009740e4`（`SwiftUI.State.wrappedValue.getter`）。`State<T>` 内联存储 `T` ⇒ `MemoryLayout<EbookReadingState>.size == 104` 是**运行期值**（同 U-19-B 一样由 `swift_initStructMetadata` 算出，静态模板为 0），本条只确认**类型与字段集合**，字节数维持补证19 的实测 104。

- 推论（强推断）：`printCompatibilityVersion: Int?`(8+1→16 B，Optional<Int> 有额外字节)、`location: EbookLocation`(5 字段，含 2 个 Double + String 等 ≈ 48–56 B)、`bookmarks: [EbookBookmark]`(Array 8 B) 三者之和取对齐后 = 104 B，量级吻合。


---

## 四、更正前轮

| # | 原结论（位置） | 新证据 | 改判 |
|---|---|---|---|
| **C1** | 补证19 §三 U-18-F / §二：「`0x1009eada0` 是字段类型**记录**（8 B `{rel32,len}` 口径）」 | `0x1009eada0` 处的字节是 `79 02 …`（`y` + SR2），**不是** `{rel32,len}` 记录；fieldmd 的 `FieldRecord.MangledTypeName` 直接指向 mangled 字节流 | 字段类型应**直接把 `typeRecAddr` 当 mangled 流起点**读（`r385b_ty.py`），不能用 `r381b_ty.py <record_addr>`；`len=6488082` 之类垃圾数就是口径错误 |
| **C2** | 各报告（含 r377_fields 文档串）：「FieldRecord(12B): `+0 Flags(u32) +4 MangledTypeName(rel) +8 FieldName(rel)`」中 `FieldName` 指向**长度前缀**串 | 实测 `FieldName` rel32 目标处是 **NUL 终止 C 串**（`0x100a92ab0` 起 `printCompatibilityVersion\0`，其前 2 字节是 0x00 0x00，不是长度字节） | 字段名按 C 串读；记录三段布局 `+0 Flags / +4 Type / +8 Name` **成立**（本轮二次核对 70 + 18 + 3 个字段全对） |
| **C3** | 补证19 §三 U-19-B：「`FieldOffsetVectorOffset=2` 与实际存在 8 B 偏差（+2 字 vs +0x10）」 | 该字段（`desc+0x18`）的 `2` **不是** FOV 的字节/字偏移：补全函数 `0x1000aaac8 add x4,x19,#0x10` 直接把它给的地址写死为 md+0x10；运行期 `swift_initStructMetadata` 第 5 参即 `fieldOffsets` | 描述符 `+0x18` 的 `2` 应为「FOV 相对 metadata 的**指针字**数（2×8=0x10）」——**不是偏差**；口径统一为「FOV 基址 = md + 8×该字段值」= md + 0x10，与 384b 公式 `md+0x10+8×NumParams+8×R0`（非泛型）等价 |
| **C4** | 补证19 §一 U-19-A：「本函数 typeref 里出现的 Value 是 CGFloat 或未解析 rebase，**没有 CGSize**」 | `0x100b1e410` = `('rebase', 0x1009d7398)`，`0x1009d7398` = `CGSize`（width/height: CGFloat） | 「没有 CGSize」**更正为「有」**；U-18-A 由强推断升为闭合 |
| **C5** | 补证19 §三 U-18-F：「下一步：在该闭包体内找 adrp+add 到 `__TEXT,__const` 跳表 + `ldrsw` + `add` + `br`」 | 实测无跳表：4 处 `bl 0x100077fd0` → `ldrsw x8,[x0,#0x40]` → `ldp x21,x20,[x8]` → `blr x21` | 「switch 跳表归属」这一问法**作废**，改为「闭包间接调用点 4 处」（见 §三 U-18-F-2） |

## 五、未证实

| # | 项 | 现状 | 下一步 |
|---|---|---|---|
| **U-20-A** | `EbookReaderView` 70 个字段偏移的**具体数值** | 偏移在运行期由 `swift_initStructMetadata` 算出（静态模板 0x100b6e810 的 FOV 区全 0）；本轮给出全部 70 个字段名+类型，可离线重算 | 按 §三 U-19-B-5 的算法写 `r386_fov.py`，对 70 个类型逐个取 `(size, align)`（stdlib 类型可硬编码；`Book`/`ReaderSettings`/`EbookPublication`/`EbookLocation`/`EbookSearchTarget`/`EPUBCanvasSnapshot`/`ReadingSessionAccumulator`/`ReaderSearchReturnWindow` 有各自描述符，需递归求布局）；或直接跑设备取 md |
| **U-20-B** | `0x100977048` 是否 `swift_retain`（U-18-F 站点里 `mov x0,x20; bl 0x100977048`） | `stubmap.json` 无该地址名；按 `0x100977030 = swift_release` 相邻关系推断为 retain | 查 `__stubs`/bind 表 |
| **U-20-C** | `EbookLocation` 5 字段 / `EbookBookmark` 4 字段 / `EbookPublication` 12 字段的**类型**（只出了名字与类型流地址） | 已给地址，未逐条 demangle | `r385b_ty.py 0x1009ea59c …` 一条命令即可（本轮时间不够） |
| **U-19-C / U-19-D** | 字符串 `object` word = 起点−0x20 的 stdlib 理由；`A64_` 替换表 / `SQ12CoreGraphicsyHCg_` 的完整 demangle | 维持补证19 | 需 libswiftCore / `swift-demangle` |
| **U-18-G** | `w1` bit0 的 stdlib 语义 | 维持补证19/18 | 需 `State._modify` 生成器代码 |

## 六、本轮新脚本清单（`/tmp/txtr/`，前缀 `r385b_`）

| 文件 | 作用 |
|---|---|
| **`r385b_ty.py`** | 解「直接指向 mangled type 字节流」的 fieldmd 字段类型：`r385b_ty.py <stream_addr>…` 单条；`r385b_ty.py --fields <desc_hex>` 整表（字段名 = FieldRecord+8 的 C 串；SR2 先查 `r358_binds.json`，未命中再查 `r171_fixups.pkl` 的 rebase，若目标是类型描述符则就地解出 `(kind,名字)`）。修正了 r377_fields/r381b_ty 的两处口径（见 §四 C1/C2） |
| `r385b_f70.md` | 上一步对 `0x1009d7d74` 生成的 70 字段 name+type 表（已并入 §三 U-19-B-5） |

复现命令：

```bash
# U-19-B：访问器→描述符→补全函数→swift_initStructMetadata（x4 = md+0x10）
python3 /tmp/txtr/r326_dump.py 0x1000a1a40 0x1000a1a54
python3 /tmp/txtr/r326_dump.py 0x10002aad8 0x10002ab10
python3 /tmp/txtr/r326_dump.py 0x1000aaac0 0x1000aaae0      # add x4,x19,#0x10 / w2=70 / bl swift_initStructMetadata
python3 - <<'PY'   # 静态模板 FOV 全 0
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read()
for md,nf in ((0x100b6e810,70),(0x100b6e250,18)):
    print(hex(md),[struct.unpack_from('<I',B,md-0x100000000+0x10+4*i)[0] for i in range(nf)][:8],'...')
PY
# U-19-B 第二例 / U-18-F 调用点
python3 - <<'PY'   # 全量扫 bl 0x100077fd0 邻域里的 ldrsw #0x40
...
PY
python3 /tmp/txtr/r326_dump.py 0x10006dc10 0x10006dc60
# U-19-A
python3 /tmp/txtr/r377_tbl.py 0x1009d7398        # -> CGSize width/height CGFloat
python3 /tmp/txtr/r381b_ty.py 0x1009eb232        # _state = State<EbookReadingState>
# 字段表
python3 /tmp/txtr/r385b_ty.py --fields 0x1009d7d74   # EbookReaderView 70 字段
python3 /tmp/txtr/r385b_ty.py --fields 0x1009d7c58   # ContinuousEPUBView 18 字段
python3 /tmp/txtr/r385b_ty.py --fields 0x1009d7728   # EbookReadingState 3 字段
python3 /tmp/txtr/r385b_ty.py 0x1009eada0            # (EbookLocation) -> Void
```
