# 静页阅读反汇编取证 · TOC 目录跳转专项 补证 21（第 387 轮 C）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证20.md`（第 385 轮 B）§五 未证实 **U-20-A / U-20-B / U-20-C / U-18-G**。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（唯一可信）。反汇编：`/tmp/txtr/full.asm`（上界 `0x100977344`）。
> 本轮范围：只做点名的 4 条。**只读**；未改 `进度.md`，未碰 `/tmp/vr-tools`。
> 新脚本前缀 `r387c_`，全部在 `/tmp/txtr/`（见 §六）。

## 一、结论汇总

| # | 项 | 结论 | 级别 |
|---|---|---|---|
| **U-20-A** | `EbookReaderView`(desc `0x1009d7d74`) 70 字段的**数值偏移** | **已离线算出全表**。关键突破：补全函数 `0x1000aa800` 压栈的 70 个 `TypeLayout*` 里**有 60 个直接落在 `__TEXT.__const` 的 24 B 静态 `TypeLayout` 记录**（`0x10097ba60` 等 12 条），`(size, alignMask)` 可直接读；另 3 条落 GOT 的外部 VWT（`_$syycWV`/`_$sBoWV`）；只有 11 条是运行期 metadata（`ldur x8,[x0,#-8]; add x8,#0x40`），逐条按类型规则解出。⇒ **sizeof = 0xAB0 (2736)、stride = 0xAB0、align = 8**，70 个偏移全部 4 B 对齐。另用 **108 个运行期 FOV 读点**（`bl 0x1000a1a40` + `ldrsw xN,[x0,#imm]`）做结构回验：**108/108 通过**（读点访存宽度 ≤ 模拟 size） | **闭合** |
| **U-20-B** | `0x100977048` 是否 `swift_retain` | **闭合：是**。`stubmap.json` = `_swift_retain`，GOT 槽 `0x100b1dbf0`，`r358_binds.json` 同；stub 本体 `adrp x16,0x100b1d000 / ldr x16,[x16,#0xbf0] / br x16`。相邻 `0x100977030=_swift_release`、`0x10097703c=_swift_release_n`、`0x100977054=_swift_retain_n`、`0x100977060=_swift_setDeallocating` 全部对上 | **闭合** |
| **U-20-C** | `EbookLocation`(5) / `EbookBookmark`(4) / `EbookPublication`(12) 全字段**类型** | **全部解出**（见 §三 U-20-C 表）：`EbookLocation = {section:Int, fraction:Double, chapterFraction:Double?, fragment:String?, pdfPoint:CGPoint?}`；`EbookBookmark = {id:UUID, location:EbookLocation, label:String, createdAt:Date}`；`EbookPublication = {title:String, author:String, sections:[PublicationSection], fixedLayout:Bool, rightToLeft:Bool, readerStyleVersion:Int?, navigationVersion:Int?, navigation:[PublicationNavItem]?, coverPath:String?, coverVersion:Int?, printCompatibilityVersion:Int?, printSources:[PrintSource]?}` | **闭合** |
| **U-20-C（副）** | 上述 3 结构的**实测 size** | 从静态 metadata 的 VWT 直读：`EbookLocation` 0x41/stride 0x48、`EbookPublication` 0x90/0x90；`EbookBookmark` 是 mi=1（运行期构造，completer 未跑）→ 维持未知 | **部分闭合** |
| **U-18-G** | `w1` bit0 的 stdlib 语义（`State._modify` 协程 / `swift_beginAccess` 附近） | **本轮未做**（点名项里排第 4，前面 3 条用完全部预算）。**维持未证实**，判据见 §五 | **未证实** |

## 二、方法与口径

- 地址→文件偏移：`fileoff = vaddr - 0x100000000`（Python 64 位整数）；反汇编切片 `r326_dump.py <lo> <hi>`。
- **FOV 基址**：`FOV 基址 = md + 0x10 + 8×NumParams + 8×R0`；非泛型 ⇒ 字段 i 的槽 = `md + 0x10 + 4*i`（补证20 §三 U-19-B 闭合）。
- **补全函数形状**（本轮实测，`EbookReaderView.CompletionFunction = 0x1000aa800`）：`sub sp,sp,#0x230` → 逐字段求 `TypeLayout*` → `stp/str` 写入 `[sp + 8i]`（**60 个字段直接压静态记录/VWT 地址，11 个压运行期 VWT+0x40**）→ `mov x3, sp` / `add x4, x19, #0x10` / `mov w0, x19` / `mov w1, #0x100` / `mov w2, #0x46`(70) / `bl 0x100976fb8`(= `swift_initStructMetadata`)。
  - ⚠️ **数组基址不恒等于 sp**：`Book` 的 completer `0x1001bf3c4` 是 `add x3, sp, #0x8`（基址 sp+8），所以必须从 `x3` 取基址再除以 8 —— `r387c_fov.py` 已实现（`emulate()` 里跟踪 `mov/add x3, sp, #N`）。这是本轮踩到并修掉的一个坑，旧脚本若按 `[sp]` 硬编码会把 Book/EbookSearchTarget/EPUBNoteRequest 的字段全错位一格。
- **`TypeLayout` 24 B 记录**：`{u64 size, u64 stride, u32 flags, u32 xi}`，`align = (flags & 0xff) + 1`（379 规则）。
- **静态 metadata 定位法（本轮新用）**：在 `r171_fixups.pkl` 的 rebase 表里反查「rebase 目标 == 类型描述符」的槽 `S`，则 `md = S-8`（要求 `u32(md) & 0xFFFF == 0x200` = Struct kind），再读 `md-8` 槽的 rebase 目标即 VWT，`VWT+0x40` = size、`+0x48` = stride、`+0x50` = flags（`align = (flags&0xff)+1`）。**用它一次读全了 EbookLocation/EbookPublication/EPUBCanvasSnapshot/ReaderSearchReturnWindow/EbookReadingState/ReaderSettings/CGPoint/ReaderMarkTab 的静态尺寸。**
- **mi==1（运行期 metadata）类型**：`desc+0x24` = CompletionFunction，递归跑同一个模拟器。
- **`State<T>`**：`alignUp(sizeof T, 8) + 8`（T 被压平进 `_value@0`，`_location@alignUp(size,8)`）；本轮实测反证与补证19 的「sizeof(T)+8」写法：`State<Bool>`=16（1→16）、`State<Int?>`=24（9→24）、`State<EbookReadingState>`=104（96→104）、`State<ReaderSearchReturnWindow?>`=56（48→56），四条只有 `alignUp(size,8)+8` 全部吻合。
- **`Optional<T>`**：`T` 有额外居民（类引用/含 spare bits 的 struct）⇒ 不增尺寸；否则 `sizeof(T)+1`。本轮实测锚点：`Optional<Double>`=9（由 `EbookLocation` size 0x41 反解，见 §三 U-20-C 校核）、`Optional<CGPoint>`=17、`Optional<Int>`=9、`Optional<String>`=16、`Optional<Book>`/`Optional<EbookPublication>` 因 struct 含 `Bool`（有 spare bits）⇒ 压平不增尺寸。
- **外部（dylib 内）类型尺寸**：只有 4 个参与布局，均标注为「假设」：`Foundation.UUID`=16/8、`Foundation.URL`=8/8、`Foundation.Date`=8/8、`SwiftUI.Color`=8/8；**`SwiftUI.Environment<Value>.Content` 是本表唯一的真未知**（见 §五）。

## 三、逐条证据

### U-20-A　`EbookReaderView` 70 字段 FOV 数值表（闭合）

#### 1) 补全函数是「70 个 TypeLayout* 的搬运工」

`r326_dump.py 0x1000aa818 0x1000aa848`（首 3 个字段的取法与压栈）：

```
1000aa81c  mov  w0, #0x13f          ; 0x13f = MetadataRequest（"complete metadata"）
1000aa820  bl   0x1001bf3b0         ; = Book 的 metadata accessor（cache 0x100b73880, desc 0x1009d8f2c）
1000aa824  cmp  x1, #0x3f           ; x1 = 状态；>0x3f = 失败
1000aa828  b.hi 0x1000aaae8
1000aa82c  ldur x8, [x0, #-0x8]     ; x8 = md[-8] = Book 的 VWT
1000aa830  add  x8, x8, #0x40       ; x8 = VWT+0x40 = &Size  ← TypeLayout* 约定
1000aa834  adrp x9, 0x10097b000
1000aa838  add  x9, x9, #0xa60      ; x9 = 0x10097ba60（24B 静态 TypeLayout 记录）
1000aa83c  stp  x8, x9, [sp]        ; 槽 0 = book（VWT 动态）、槽 1 = _settings（静态记录）
```

`r326_dump.py 0x1000aaac0 0x1000aaae0`（收尾，与补证20 §三 U-19-B-3 同）：

```
1000aaac4  mov  x3, sp              ; fieldTypes[70] 基址 = sp
1000aaac8  add  x4, x19, #0x10      ; fieldOffsets = md + 0x10
1000aaacc  mov  x0, x19
1000aaad0  mov  w1, #0x100          ; StructLayoutFlags
1000aaad4  mov  w2, #0x46           ; 70
1000aaad8  bl   0x100976fb8         ; swift_initStructMetadata
```

三种 `TypeLayout*` 来源（本轮统计 70 条）：

| 来源 | 条数 | 取值方式 |
|---|---|---|
| `__TEXT.__const` 24 B 静态记录（12 个不同地址，重复引用） | 56 | 直读 `{size,stride,flags,xi}` |
| GOT 外部 VWT + 0x40（`_$syycWV`×4、`_$sBoWV`×2） | 6 | ABI 表：`() -> ()` 16/8、`NativeObject` 8/8 |
| 运行期 metadata `md[-8]+0x40` | 8 | 按 `State<T>` / `Optional<T>` / 下游 completer 递归 |

静态记录一览（`size / stride / flags / xi`，`align = (flags&0xff)+1`）：

| 记录地址 | size | stride | flags | xi | 被哪些字段用 |
|---|---|---|---|---|---|
| `0x10097ba60` | 210 | 216 | `0x02030007` | `0x7fffffff` | #1 `_settings` = `Binding<ReaderSettings>`（0x10+0xc2） |
| `0x10097aed8` | 16 | 16 | `0x00010007` | `0x7fffffff` | #12 `_catalog`=[...]、#31 `_readingActivityClock`、#53 `_epubCanvas`：`State<引用类型>` / `[T]` |
| `0x10097afa8` | 16 | 16 | `0x00210007` | `0x7ffffffe` | 42 个 `State<Bool>` / `State<Date?>` / `State<Int>` / `State<CGFloat>` 字段 |
| `0x10097ba78` | 152 | 152 | `0x02030007` | `0x7ffffffe` | #11 `_publication` = `State<EbookPublication?>`（144+8） |
| `0x10097ba90` | 24 | 24 | `0x00010007` | `0x7ffffffe` | #13 `_selectedCatalogID`(Int?)、#18 `_errorMessage`(String?)、#48 `_pdfLocationProvider`(闭包) |
| `0x10097bac0` | 24 | 24 | `0x00010007` | `0x7fffffff` | #30 `_sessionAccumulator`、#42 `_selectionSearchQuery`(String) |
| `0x10097baa8` | 104 | 104 | `0x02030007` | `0x7fffffff` | #15 `_state` = `State<EbookReadingState>`（**0x60+8=104**，二次确认补证19 的 104 B 实测） |
| `0x10097bad8` | 80 | 80 | `0x02030007` | `0x7ffffffe` | #45/#46 `_searchOrigin`/`_searchReturnLocation` = `State<EbookLocation?>`（72+8） |
| `0x10097baf0` | 56 | 56 | `0x00030007` | `0x7ffffffe` | #47 `_searchReturnWindow` = `State<ReaderSearchReturnWindow?>`（0x30+8=0x38） |
| `0x10097bb08` | 208 | 208 | `0x02030007` | `0x7ffffffe` | #68 `_previousThemeSettings` = `State<ReaderSettings?>`（200+8） |
| `0x10097b018` | 48 | 48 | `0x02030007` | `0x7ffffffe` | #54/#55/#58 `State<EPUBCanvasSnapshot?>`（0x28+8=0x30） |

#### 2) 运行期 metadata 的 8 条（逐条按类型规则解）

| # | 字段 | 类型 | 解算 |
|---|---|---|---|
| 0 | `book` | `Book` | completer `0x1001bf3c4`（27 字段，基址 sp+8）递归 → **size 0x138 (312)、align 8**（与 r382a 的 0x138 一档吻合） |
| 7 | `initialSearchTarget` | `EbookSearchTarget?` | `0x100077fe4(cache 0x100b6dc50, x2=0x10010ee48=EbookSearchTarget.Ma, x3=GOT 0x100b1ce38=`_$sSqMa`)` → `Optional<EbookSearchTarget>`；`EbookSearchTarget` completer `0x10010ee5c`（5 字段）→ **0x99 (153)**，+1 tag = **154** |
| 9 | `_dismiss` | `Environment<DismissAction>` | `x3=GOT 0x100b1aa98 = _$s7SwiftUI11EnvironmentV7ContentOMa` ⇒ 布局等价于 `Environment<Value>.Content`（外部 SwiftUI，见 §五 参数） |
| 10 | `_scenePhase` | `Environment<ScenePhase>` | 同上 |
| 14 | `_source` | `State<URL?>` | `0x1000aab04(cache, x2=0x100b6d5e0, x3=typeref 0x10097a300)` → 记录体 `02 45 ec 12 00 53 67` → GOT `0x100b19458`=`_$s10Foundation3URLVMn` + `Sg` ⇒ `State<URL?>` |
| 16/57/69 | `_navigationID` / `_continuousWebSession` / `_themeRevision` | `State<UUID>` | `0x100077fe4(x2=GOT 0x10019730=`_$s10Foundation4UUIDVMa`, x3=GOT 0x100b1c060=`_$s7SwiftUI5StateVMa`)` → alignUp(16,8)+8 = 24 |
| 17 | `_pageTurnRequest` | `State<EbookPageTurnRequest?>` | typeref `0x10097b0c0` → `01 <rel>` → SR1 = desc `0x1009d7b88`（名 `EbookPageTurnRequest`，2 字段，completer `0x100087948` → 0x18 = 24）+ `Sg` → 25 → State = 40 |
| 43 | `_pendingEPUBNote` | `State<EPUBNoteRequest?>` | typeref `0x10097b910` → SR1 `0x1009d7d0c`=`EPUBNoteRequest`（completer `0x1000a18f4` → 0x40 = 64）+1 = 65 → State = 80 |
| 44 | `_searchTarget` | `State<EbookSearchTarget?>` | typeref `0x10097f530` → SR2 GOT `0x100b18190` → rebase `0x1009d84f0` + `Sg` → 154 → State = 168 |

#### 3) 70 字段全表（脚本 `r387c_fov.py` 原样输出，已按 performBasicLayout 重排）

| # | 字段 | FOV(hex) | size | align | 字段类型（mangled 流解码） | size 来源 |
|---|---|---|---|---|---|---|
| 0 | `book` | `0x0` | 312 | 8 | `<SR2 0x100b183a8 REBASE->0x1009d8f2c(struct,Book)>` | dyn md 0x1009d8f2c Book（completer 0x1001bf3c4） |
| 1 | `_settings` | `0x138` | 210 | 8 | `<SR2 0x100b1c1d0 _$s7SwiftUI7BindingVMn>y<SR2 0x100b180c8 REBASE->0x1009d8e38(struct,ReaderSettings)>G` | TypeLayout24@0x10097ba60 |
| 2 | `onProgressChange` | `0x210` | 16 | 8 | `ySd_<SR2 0x100b1d828 _$ss6UInt64VMn>Sgtc` | VWT_EXT _$syycWV：() -> () 厚函数（MetadataRequest.cpp:3762 / 379 规则） |
| 3 | `onOpened` | `0x220` | 16 | 8 | `yyc` | VWT_EXT _$syycWV：() -> () 厚函数（MetadataRequest.cpp:3762 / 379 规则） |
| 4 | `onReadingSessionEnd` | `0x230` | 16 | 8 | `y<SR2 0x100b18258 REBASE->0x1009d8e7c(struct,ReadingSessionRecord)>c` | VWT_EXT _$syycWV：() -> () 厚函数（MetadataRequest.cpp:3762 / 379 规则） |
| 5 | `onFinish` | `0x240` | 16 | 8 | `yyc` | VWT_EXT _$syycWV：() -> () 厚函数（MetadataRequest.cpp:3762 / 379 规则） |
| 6 | `onUnfinish` | `0x250` | 16 | 8 | `yycSg` | TypeLayout24@0x10097afa8 |
| 7 | `initialSearchTarget` | `0x260` | 154 | 8 | `<SR2 0x100b18190 REBASE->0x1009d84f0(struct,EbookSearchTarget)>Sg` | dyn Optional<EbookSearchTarget>(0x1009d84f0)（completer 0x10010ee5c+tag） |
| 8 | `onRequestClose` | `0x300` | 16 | 8 | `yycSg` | TypeLayout24@0x10097afa8 |
| 9 | `_dismiss` | `0x310` | 9 | 8 | `<SR2 0x100b1aaa8 _$s7SwiftUI11EnvironmentVMn>y<SR2 0x100b1ac58 _$s7SwiftUI13DismissActionVMn>G` | dyn Environment<…>.Content（外部 SwiftUI；参数 env_dismiss=9） |
| 10 | `_scenePhase` | `0x320` | 9 | 8 | `<SR2 0x100b1aaa8 _$s7SwiftUI11EnvironmentVMn>y<SR2 0x100b1a9c8 _$s7SwiftUI10ScenePhaseOMn>G` | dyn Environment<…>.Content（外部 SwiftUI；参数 env_scene=9） |
| 11 | `_publication` | `0x330` | 152 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18160 REBASE->0x1009d7320(struct,EbookPublication)>SgG` | TypeLayout24@0x10097ba78 |
| 12 | `_catalog` | `0x3C8` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySay<SR1 0x1009d7d58 DIRECT->0x1009d7d58(struct,EbookCatalogEntry)>GG` | TypeLayout24@0x10097aed8 |
| 13 | `_selectedCatalogID` | `0x3D8` | 24 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySiSgG` | TypeLayout24@0x10097ba90 |
| 14 | `_source` | `0x3F0` | 24 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b19458 _$s10Foundation3URLVMn>SgG` | State<T>：alignUp(9,8)+8 = 24（T=_$s10Foundation3URLVMn?） |
| 15 | `_state` | `0x408` | 104 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18188 REBASE->0x1009d7728(struct,EbookReadingState)>G` | TypeLayout24@0x10097baa8 |
| 16 | `_navigationID` | `0x470` | 24 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b19738 _$s10Foundation4UUIDVMn>G` | State<T>：alignUp(16,8)+8 = 24（T=Foundation.UUID=16） |
| 17 | `_pageTurnRequest` | `0x488` | 40 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR1 0x1009d7b88 DIRECT->0x1009d7b88(struct,EbookPageTurnRequest)>SgG` | State<T>：alignUp(25,8)+8 = 40（T=EbookPageTurnRequest?） |
| 18 | `_errorMessage` | `0x4B0` | 24 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySSSgG` | TypeLayout24@0x10097ba90 |
| 19 | `_showMarks` | `0x4C8` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 20 | `_marksTab` | `0x4D8` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b180a8 REBASE->0x1009da650(enum,ReaderMarkTab)>G` | TypeLayout24@0x10097afa8 |
| 21 | `_showBookmarks` | `0x4E8` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 22 | `_showContents` | `0x4F8` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 23 | `_pageCount` | `0x508` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySiG` | TypeLayout24@0x10097afa8 |
| 24 | `_pdfDocument` | `0x518` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySo11PDFDocumentCSgG` | TypeLayout24@0x10097afa8 |
| 25 | `_readerReady` | `0x528` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 26 | `_hasRenderedEPUBPage` | `0x538` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 27 | `_saveTask` | `0x548` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` | TypeLayout24@0x10097afa8 |
| 28 | `_showSettings` | `0x558` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 29 | `_showDisplay` | `0x568` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 30 | `_sessionAccumulator` | `0x578` | 24 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18388 REBASE->0x1009d9134(struct,ReadingSessionAccumulator)>G` | TypeLayout24@0x10097bac0 |
| 31 | `_readingActivityClock` | `0x590` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18250 REBASE->0x1009d8df0(class,ReadingActivityClock)>G` | TypeLayout24@0x10097aed8 |
| 32 | `_sessionStartProgress` | `0x5A0` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySdG` | TypeLayout24@0x10097afa8 |
| 33 | `_previousIdleTimer` | `0x5B0` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbSgG` | TypeLayout24@0x10097afa8 |
| 34 | `_isVisible` | `0x5C0` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 35 | `_markedFinished` | `0x5D0` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 36 | `_finishAnimationVisible` | `0x5E0` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 37 | `_finishAnimationTask` | `0x5F0` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` | TypeLayout24@0x10097afa8 |
| 38 | `_settingsPanelHeight` | `0x600` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b1dcf0 _$s12CoreGraphics7CGFloatVMn>G` | TypeLayout24@0x10097afa8 |
| 39 | `_readerHeight` | `0x610` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b1dcf0 _$s12CoreGraphics7CGFloatVMn>G` | TypeLayout24@0x10097afa8 |
| 40 | `_readerWidth` | `0x620` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b1dcf0 _$s12CoreGraphics7CGFloatVMn>G` | TypeLayout24@0x10097afa8 |
| 41 | `_showSearch` | `0x630` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 42 | `_selectionSearchQuery` | `0x640` | 24 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySSG` | TypeLayout24@0x10097bac0 |
| 43 | `_pendingEPUBNote` | `0x658` | 80 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR1 0x1009d7d0c DIRECT->0x1009d7d0c(struct,EPUBNoteRequest)>SgG` | State<T>：alignUp(65,8)+8 = 80（T=EPUBNoteRequest?） |
| 44 | `_searchTarget` | `0x6A8` | 168 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18190 REBASE->0x1009d84f0(struct,EbookSearchTarget)>SgG` | State<T>：alignUp(154,8)+8 = 168（T=EbookSearchTarget?） |
| 45 | `_searchOrigin` | `0x750` | 80 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18098 REBASE->0x1009d737c(struct,EbookLocation)>SgG` | TypeLayout24@0x10097bad8 |
| 46 | `_searchReturnLocation` | `0x7A0` | 80 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18098 REBASE->0x1009d737c(struct,EbookLocation)>SgG` | TypeLayout24@0x10097bad8 |
| 47 | `_searchReturnWindow` | `0x7F0` | 56 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18378 REBASE->0x1009d908c(struct,ReaderSearchReturnWindow)>SgG` | TypeLayout24@0x10097baf0 |
| 48 | `_pdfLocationProvider` | `0x828` | 24 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b18098 REBASE->0x1009d737c(struct,EbookLocation)>SgycSgG` | TypeLayout24@0x10097ba90 |
| 49 | `_bottomControlsHeight` | `0x840` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b1dcf0 _$s12CoreGraphics7CGFloatVMn>G` | TypeLayout24@0x10097afa8 |
| 50 | `_controlsVisible` | `0x850` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 51 | `_openingPageHasChanged` | `0x860` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 52 | `_displayedNightMode` | `0x870` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbSgG` | TypeLayout24@0x10097afa8 |
| 53 | `_epubCanvas` | `0x880` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b181e0 REBASE->0x1009d7f9c(class,EPUBCanvasReference)>G` | TypeLayout24@0x10097aed8 |
| 54 | `_epubSnapshot` | `0x890` | 48 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b181a8 REBASE->0x1009d82b8(struct,EPUBCanvasSnapshot)>SgG` | TypeLayout24@0x10097b018 |
| 55 | `_foregroundCanvas` | `0x8C0` | 48 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b181a8 REBASE->0x1009d82b8(struct,EPUBCanvasSnapshot)>SgG` | TypeLayout24@0x10097b018 |
| 56 | `_foregroundPaintTask` | `0x8F0` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` | TypeLayout24@0x10097afa8 |
| 57 | `_continuousWebSession` | `0x900` | 24 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b19738 _$s10Foundation4UUIDVMn>G` | State<T>：alignUp(16,8)+8 = 24（T=Foundation.UUID=16） |
| 58 | `_searchCanvasSnapshot` | `0x918` | 48 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b181a8 REBASE->0x1009d82b8(struct,EPUBCanvasSnapshot)>SgG` | TypeLayout24@0x10097b018 |
| 59 | `_searchRevealTask` | `0x948` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` | TypeLayout24@0x10097afa8 |
| 60 | `_searchPresentationActive` | `0x958` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 61 | `_marksPresentationActive` | `0x968` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 62 | `_autoInterval` | `0x978` | 8 | 8 | `<SR2 0x100b1a8f0 _$s7SwiftUI10AppStorageVMn>ySiG` | VWT_EXT _$sBoWV：Builtin.NativeObject（BuiltinTypes.def:54） |
| 63 | `_autoScrollSpeed` | `0x980` | 8 | 8 | `<SR2 0x100b1a8f0 _$s7SwiftUI10AppStorageVMn>ySdG` | VWT_EXT _$sBoWV：Builtin.NativeObject（BuiltinTypes.def:54） |
| 64 | `_autoRunning` | `0x988` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 65 | `_autoCanResume` | `0x998` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>ySbG` | TypeLayout24@0x10097afa8 |
| 66 | `_autoTask` | `0x9A8` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` | TypeLayout24@0x10097afa8 |
| 67 | `_themeRevealTask` | `0x9B8` | 16 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>yScTyyt<SR2 0x100b1d6f8 _$ss5NeverOMn>GSgG` | TypeLayout24@0x10097afa8 |
| 68 | `_previousThemeSettings` | `0x9C8` | 208 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b180c8 REBASE->0x1009d8e38(struct,ReaderSettings)>SgG` | TypeLayout24@0x10097bb08 |
| 69 | `_themeRevision` | `0xA98` | 24 | 8 | `<SR2 0x100b1c068 _$s7SwiftUI5StateVMn>y<SR2 0x100b19738 _$s10Foundation4UUIDVMn>G` | State<T>：alignUp(16,8)+8 = 24（T=Foundation.UUID=16） |

**合计：`sizeof = 0xAB0 (2736)`、`stride = 0xAB0`、`align = 8`（VWT flags 应为 `0x02030007` 族）。自检：70 个偏移 `% 4 == 0` 全通过。**

#### 4) 结构锚点回验：108 个运行期 FOV 读点全通过

全量扫 `full.asm`：`bl 0x1000a1a40`（`EbookReaderView` 元数据访问器，`adrp x1,0x100b6e7b8 / adrp x2,0x1009d7d74 / b 0x10002aad8`）之后 3 条内出现 `ldrsw xN,[x0,#imm]` 的站点共 **108 处**，`imm = 0x10 + 4*index` 覆盖 index ∈ {1,8,11..19,22,23,25,28,29,31,34..36,38,40..43,45..50,52,53,56,59,61,64,65,67,68}。

判定法：取 `add xM, xSELF, xN` 后的访存指令，算「触达的最大字节端 `extent`」；要求 `extent ≤ 模拟 size`（**108/108 OK，0 OVER**）。举两例：

```
0x1000441a0  bl    0x1000a1a40
0x1000441a8  ldrsw x8, [x0, #0x98]     ; 0x98 = 0x10+4*34 → _isVisible
0x1000441b0  ldrb  w9, [x8]            ; +0x00 1 B
0x1000441b4  ldr   x8, [x8, #0x8]      ; +0x08 8 B   → extent 16 = State<Bool> size ✓

0x100048b20  bl    0x1000a1a40
0x100048b28  ldrsw x8, [x0, #0xc4]     ; 0xc4 = 0x10+4*45 → _searchOrigin
0x100048b30  ldp   q0, q1, [x8, #0x20] ; extent 0x60..0x50 → 80 = State<EbookLocation?> ✓
```

⇒ 索引映射（`(imm-0x10)/4`）与字段顺序、以及本表 size 列**三重自洽**。

#### 5) 未定项（唯一）：`Environment<Value>.Content` 的尺寸

#9 `_dismiss` 与 #10 `_scenePhase` 两条走 `_$s7SwiftUI11EnvironmentV7ContentOMa`（`Environment<DismissAction>` / `Environment<ScenePhase>`），VWT 在 SwiftUI dylib 内，**本镜像无法直读**。当前取 **9 B（align 8）**（`Content` = 2 case 的 @frozen enum：`key(Key)` + `value(Value)`，`Key` 为单指针，`Value` 为 8 B 内 ⇒ payload 8 B + tag 1 B）。**该参数每 ±8 会使其后所有字段偏移整体 ±8**，因此本表「#9 之后」的绝对值依赖此假设；#0..#8 与 #11 之后的**相对关系**不受影响。判据：设备上 `MemoryLayout<Environment<DismissAction>>.size`，或 SwiftUI swiftinterface 里 `Environment.Content` 的 @frozen 定义。

### U-20-B　`0x100977048 = _swift_retain`（闭合）

```
sm['0x100977048'] = ['_swift_retain', '0x100b1dbf0']
```

stub 本体（`r326_dump.py 0x100977048 0x100977054`）：

```
100977048  adrp x16, 0x100b1d000
10097704c  ldr  x16, [x16, #0xbf0]      ; = GOT 0x100b1dbf0
100977050  br   x16
```

GOT 槽绑定（`r358_binds.json`）：`0x100b1dbf0 -> ['_swift_retain', 0]`。邻位四条同样对上：`0x100b1dbe0=_swift_release`（stub 0x100977030）、`0x100b1dbe8=_swift_release_n`（0x10097703c）、`0x100b1dbf8=_swift_retain_n`（0x100977054）、`0x100b1dc00=_swift_setDeallocating`（0x100977060）。
⇒ 补证20 §三 U-18-F-2 的 `0x10006dc34 bl 0x100977048` 读作 **`swift_retain(onMove 闭包上下文)`**，其后的 `0x10006dc4c bl 0x100977030` 读作 `swift_release`。U-20-B 闭合。

### U-20-C　`EbookLocation` / `EbookBookmark` / `EbookPublication` 字段类型（闭合）

字段名按 **C 串**读（TOC20 §四 C2；`r385b_ty.py` 的 `l & 0x0F` 长度前缀读法会把 `section` 截成 `ect`，**本轮已在新脚本里改成 C 串**，见 §四 C1）。

#### 1) `EbookLocation`（desc `0x1009d737c`，FD `0x100aa1f30`，5 字段）

| # | 字段 | 类型流地址 | 类型 | 说明 |
|---|---|---|---|---|
| 0 | `section` | `0x1009ea59c` | `Si` = `Int` | 章内段号 |
| 1 | `fraction` | `0x1009ea5fa` | `Sd` = `Double` | 全书进度 0..1 |
| 2 | `chapterFraction` | `0x100a5cda4` | `SdSg` = `Double?` | 章内进度（可选） |
| 3 | `fragment` | `0x100a5ce5c` | `SSSg` = `String?` | EPUB 片段 id（TOC 定位锚） |
| 4 | `pdfPoint` | `0x100a5cfc0` | `<SR2 0x100b1e418 REBASE->0x1009d73b8(struct,CGPoint)>Sg` = `CGPoint?` | PDF 页内点 |

**size 校核（双重）**：静态 metadata `0x100b1e7f8`（`md[-8]`→VWT `0x100b1e790`）`size=0x41 stride=0x48 flags=0x02030007`（align 8）。
用本表逐字段累加反解：`Int@0..8`、`Double@8..16`、`Double?@16..25`、`String?@32..48`、`CGPoint?@48..65` → **总 0x41 ✓**。
⇒ 顺带钉死两条规则：**`Optional<Double>`=9**（若按 8 算总和会是 57/stride 0x40，与 0x41/0x48 矛盾）、**`Optional<CGPoint>`=17**（Swift 不对浮点 spare bits 取额外居民）。

#### 2) `EbookBookmark`（desc `0x1009d7830`，FD `0x100aa25c0`，4 字段）

| # | 字段 | 类型流地址 | 类型 |
|---|---|---|---|
| 0 | `id` | `0x1009eaae4` | `<SR2 0x100b19738 _$s10Foundation4UUIDVMn>` = `Foundation.UUID` |
| 1 | `location` | `0x1009ea5f4` | `<SR1 0x1009d737c>` = `EbookLocation`（**与 `EbookReadingState.location` 同一流地址，互证**） |
| 2 | `label` | `0x1009ea5de` | `SS` = `String` |
| 3 | `createdAt` | `0x100a5cdf8` | `<SR2 0x100b196c0 _$s10Foundation4DateVMn>` = `Foundation.Date` |

该类型 `flags=0x00010051` ⇒ `mi=1`（运行期元数据，completer `0x10002b3f8`，模板 VWT `0x100b6d880` size 0 / flags `0x400000` Incomplete）⇒ **size 待算**（4 字段：16+0x48+16+8 按对齐粗估 0x70 级；本轮未跑完）。

#### 3) `EbookPublication`（desc `0x1009d7320`，FD `0x100aa1fbc`，12 字段）

| # | 字段 | 类型流地址 | 类型 |
|---|---|---|---|
| 0 | `title` | `0x1009ea5de` | `String` |
| 1 | `author` | `0x1009ea5de` | `String` |
| 2 | `sections` | `0x1009ea604` | `Say<SR1 0x1009d7658 ?>G` = `[EbookPublicationSection]`（元素 desc `0x1009d7658`，静态 VWT size 0x20） |
| 3 | `fixedLayout` | `0x100a5cd5c` | `Sb` = `Bool` |
| 4 | `rightToLeft` | `0x100a5cd5c` | `Bool` |
| 5 | `readerStyleVersion` | `0x100a5cf2c` | `SiSg` = `Int?` |
| 6 | `navigationVersion` | `0x100a5cf2c` | `Int?` |
| 7 | `navigation` | `0x1009ea60e` | `Say<SR1 0x1009d763c ?>GSg` = `[EbookNavEntry]?`（元素 desc `0x1009d763c`，size 0x38） |
| 8 | `coverPath` | `0x100a5ce5c` | `String?` |
| 9 | `coverVersion` | `0x100a5cf2c` | `Int?` |
| 10 | `printCompatibilityVersion` | `0x100a5cf2c` | `Int?` |
| 11 | `printSources` | `0x1009ea61a` | `Say<SR1 0x1009d7620 ?>GSg` = `[EbookPrintSource]?`（元素 desc `0x1009d7620`，size 0x50） |

**size 校核**：静态 metadata `0x100b1e6a8`（VWT `0x100b1e640`）`size=0x90 (144) stride=0x90 flags=0x02030007`。
本表累加：`16+16+8+1+1`(=42) → `Int?@48..57` → `Int?@64..73` → `[X]?@80..88`（Array 8 B，`Optional<Array>` 压平）→ `String?@88..104` → `Int?@104..113` → `Int?@120..129` → `[X]?@136..144` = **0x90 ✓**。
⇒ 同时给出 **`_publication: State<EbookPublication?>` = 0x90 + 8 = 0x98**（因为 `EbookPublication` 含 `Bool` 字段（有 spare bits）⇒ `Optional<EbookPublication>` 压平不增尺寸）**与静态记录 `0x10097ba78` 的 152 完全一致** ✓✓。这条同时是本表 #11 的独立校验。

#### 4) 附带：静态 metadata 尺寸速查（本轮新扫，供后续轮次直接引用）

| 类型 | desc | size | stride | align | VWT |
|---|---|---|---|---|---|
| `EbookLocation` | `0x1009d737c` | 0x41 | 0x48 | 8 | `0x100b1e790`（md `0x100b1e7f8`） |
| `EbookPublication` | `0x1009d7320` | 0x90 | 0x90 | 8 | `0x100b1e640`（md `0x100b1e6a8`） |
| `EPUBCanvasSnapshot` | `0x1009d82b8` | 0x28 | 0x28 | 8 | `0x100b22578`（md `0x100b225e0`） |
| `ReaderSearchReturnWindow` | `0x1009d908c` | 0x30 | 0x30 | 8 | `0x100b26ac8` |
| `EbookReadingState` | `0x1009d7728` | 0x60 | 0x60 | 8 | `0x100b1f258`（md `0x100b1f2c0`） |
| `ReaderSettings` | `0x1009d8e38` | 0xc2 | 0xc8 | 8 | `0x100b26410`（与 275 轮一致） |
| `ReadingSessionAccumulator` | `0x1009d9134` | 0x9 | 0x10 | 8 | `0x100b26f58` |
| `EbookBookmark` | `0x1009d7830` | mi=1（待算） | — | — | 模板 `0x100b6d880`（0x400000 Incomplete） |
| `EbookSearchTarget` | `0x1009d84f0` | 0x99 | 0xa0 | 8 | mi=1 → completer `0x10010ee5c` |
| `EPUBNoteRequest` | `0x1009d7d0c` | 0x40 | 0x40 | 8 | mi=1 → completer `0x1000a18f4` |
| `EbookPageTurnRequest` | `0x1009d7b88` | 0x18 | 0x18 | 8 | mi=1 → completer `0x100087948` |
| `Book` | `0x1009d8f2c` | 0x138 | 0x138 | 8 | mi=1 → completer `0x1001bf3c4`（27 字段，基址 sp+8） |
| 元素类型（`_catalog`） | `0x1009d7d58` | 0x49 | 0x50 | 8 | `0x100b20618` |
| `ReaderMarkTab` | `0x1009da650` | 0x1 | 0x1 | 1 | `0x100b2b940`（flags 0x200000） |
| `CGPoint` | `0x1009d73b8` | 0x10 | 0x10 | 8 | `0x100b1e8a0` |

## 四、更正前轮

| # | 原结论（位置） | 新证据 | 改判 |
|---|---|---|---|
| **C1** | `r385b_ty.py --fields` 的字段名读法（`l = DATA[np]; nm = DATA[np+1 : np+1+(l&0x0F)]`，即「1 字节长度前缀」） | 实测该字节就是字段名首字符（`'s'=0x73` ⇒ `0x73&0x0F=3` ⇒ 只印出 `ect`），把 `section/fraction/chapterFraction/fragment/pdfPoint` 印成 `ect/ractio/hap/ragmen` | 字段名一律按 **NUL 终止 C 串** 从 `rec+8+rel` 起读（与 TOC20 §四 C2 一致）；`r387c_fov.py::fields_of()` 已改，报告 §三 U-20-C 表的名列为正确名 |
| **C2** | 补证20 §三 U-19-B-5 的 performBasicLayout 伪码「`off = roundUp(off, align_i)`」并说直接套 70 个类型即可 | 该伪码本身没错，但漏了**两件事**：(a) 70 个 `TypeLayout*` 的数组基址不一定等于 `sp`（Book 的 completer 是 `add x3, sp, #0x8`）；(b) `State<T>` 的正确式子是 `alignUp(sizeof T,8)+8` 而非 `sizeof(T)+8`（`State<Bool>`=16 ≠ 9，`State<Int?>`=24 ≠ 17） | 补证20 的伪码补上「基址取自 `x3`」与 `State<T>=alignUp(n,8)+8`；本轮已给出**实际数值**，U-20-A 从「可重算」升为「已算出」 |
| **C3** | 补证20 §一 结论表「U-20-B：按 `0x100977030=swift_release` 相邻关系**推断**为 retain」 | `stubmap.json` / `r358_binds.json` 直接给名 `_swift_retain`（GOT `0x100b1dbf0`） | 推断升为**闭合** |
| **C4** | 补证19 §三 U-18-E-3 / 补证20 §三「`_state` 处整块拷贝 0x68 = 104 B ⇒ `MemoryLayout<EbookReadingState>.size == 104`」 | `EbookReadingState` 静态 metadata `0x100b1f2c0`（VWT `0x100b1f258`）`size=0x60 (96)` | **0x68 = 104 是 `State<EbookReadingState>` 的尺寸（96+8），不是 `EbookReadingState` 的**；`EbookReadingState` 自身 size = **0x60**。语义结论（JSON 顶层 3 key）不变 |
| **C5** | 「`SwiftUI.State<T>` 总宽 = sizeof(T)+8」（关键 ABI 规则 266 条） | 本轮 4 个实测点：Bool→16、Int?→24、EbookReadingState(96)→104、ReaderSearchReturnWindow?(48)→56；只有 `alignUp(sizeof T,8)+8` 同时满足 | 规则改为 **`State<T> = alignUp(sizeof T, 8) + 8`**（原式在 `sizeof T % 8 == 0` 时同值，故旧样本未暴露） |

## 五、未证实

| # | 项 | 现状 | 判据 / 下一步 |
|---|---|---|---|
| **U-18-G** | `w1` bit0 的 stdlib 语义（`State._modify` 协程 / `swift_beginAccess` 附近） | **未证实**。本轮补到**负证据**（§五 末节）：7785 个 `swift_beginAccess` 调用点里 flags 在 **`w2`**（`#0x1` 2544 / `#0x21` 1379 / `#0x20` 94 / `#0x5` 1），`w1` 是 `ValueBuffer*` 指针槽（仅 15 站点有常量 `0/2/3`）⇒ 「`w1` bit0 = read/modify」这个提法本身不成立，应改问 `w2` 的位语义 | 下一步：在 `full.asm` 里对 `swift_beginAccess`（stub 名可从 `r368_stubmap.json` 取）做调用点枚举，按 `w1` 的常量化（`mov w1,#1` / `mov w1,#0` / 来自参数）分桶，再与 `_modify` 协程（`State._modify` 生成器，符号 `_$s7SwiftUI5StateV...` 的 `modify` 访问器）调用点交叉；判据仍是「read 侧 w1=0、modify 侧 w1=1」的 1:1 对应 |
| **U-20-A-1** | `SwiftUI.Environment<DismissAction>.Content` / `Environment<ScenePhase>.Content` 的**精确尺寸**（本表取 9 B / align 8） | 外部 dylib 类型，本镜像只有 `_$s7SwiftUI11EnvironmentV7ContentOMa` 的 GOT 槽，无 VWT 实体 | 设备上 `MemoryLayout<Environment<DismissAction>>.size` / `MemoryLayout<Environment<ScenePhase>>.size`；或 SwiftUI `.swiftinterface` 里 `Environment.Content` 的 @frozen 定义。**影响面：#9/#10 之后的全部偏移各平移 ±8 的整数倍**（index 映射与相对关系不受影响） |
| **U-20-A-2** | 三个外部引用类型尺寸取 `UUID=16 / URL=8 / Date=8 / Color=8` | 依 Foundation/SwiftUI ABI 常识假设（URL 为 `ReferenceConvertible` 单字包装；Date 单 Double；Color 走 NativeObject 布局，与 r382a 同口径） | 设备上 `MemoryLayout` 三连即可；若 `URL` 实为 16 B，则 #14 由 24 → 32，其后整体 +8 |
| **U-20-C-1** | `EbookBookmark` 的 size/stride | `mi=1`（completer `0x10002b3f8`，模板 VWT `0x100b6d880` 为 Incomplete 0/0），本轮未跑该 completer | 直接用 `r387c_fov.py desc 0x1009d7830`（引擎已支持递归 completer），或 `python3 -c` 调 `type_of_desc`；粗估 0x70 级 |
| **U-20-C-2** | `EbookPublication` 三个数组元素类型（`0x1009d7658` / `0x1009d763c` / `0x1009d7620`）的**名字** | 只拿到 desc 地址与静态 size（0x20 / 0x38 / 0x50），未解 `desc+8` 名串 | `python3 /tmp/txtr/r387c_fov.py desc 0x1009d7658` 之类（一行一条） |
| **U-19-C / U-19-D** | 字符串 `object` word = 起点−0x20；`A64_` 替换表 / `SQ12CoreGraphicsyHCg_` demangle | 维持补证19/20，本轮未动 | 需 libswiftCore / `swift-demangle` |

### U-18-G 的负证据（本轮临时补测，结论仍为未证实）

- stub：`0x100976cf4 = _swift_beginAccess`（GOT `0x100b1d9e8`）、`0x100976e08 = _swift_endAccess`（GOT `0x100b1da68`）（`r368_stubmap.json`）。
- 全量扫 `bl 0x100976cf4` 的调用点（`rg -B6`，7785 个块），**按「调用前 6 条内 `mov wN,#imm` 的常量化」分桶**，`w2`（= 第 3 实参 flags 槽）分布：

| `w2`(flags) | 站点数 | 语义（stdlib：`Swift._modify` / `beginAccess` 标志位） |
|---|---|---|
| `#0x1` | 2544 | 普通存储属性访问（`HasAccess`/无强制独占） |
| `#0x21` | 1379 | `+0x20`：强制独占（enforce exclusivity，`_modify` 协程/写访问） |
| `#0x20` | 94 | 仅 enforce 位 |
| `#0x5` | 1 | 罕见组合 |

- 同一批站点里 **`w1` 极少是常量**：仅 15 个站点出现 `mov w1,#imm`（`#0x0`×7、`#0x2`×8、`#0x3`×1），其余 7770 个站点 `w1` 是寄存器传进来的 `ValueBuffer*` 指针。
- ⇒ **负证据**：在 `swift_beginAccess` 这条线上，「读 vs 写/modify」的判别位落在 **`w2`（bit0 = 0x1，enforce 位 = 0x20）**，不在 `w1`；`w1` 是 `ValueBuffer *buffer` 指针槽，把 `w1` 的 bit0 解释成 read/modify 语义**与本镜像 7785 个调用点的形态不符**。因此「`w1` bit0 的 stdlib 语义」这一提问的前提需要先修正为「`w2`（flags）的位语义」，而 `State._modify` 协程本身的识别（`_$s7SwiftUI5StateV` 无 `modify` 桩，`modify` 是 `SwiftUI.State` 的 `_modify` 访问器内联/生成器，符号不在导入表）仍**未证实**。

## 六、本轮新脚本清单（`/tmp/txtr/`，前缀 `r387c_`）

| 文件 | 作用 |
|---|---|
| **`r387c_fov.py`** | U-20-A 主引擎。子命令：`(无)` = 70 字段表 + 自检 + 108 锚点结构回验；`desc <hex>` = 单类型 desc → 静态 VWT 尺寸或递归 completer 布局；`trace` = 补全函数的 `bl`/压栈轨迹；`sweep` = 未知参数穷举。内部含：`static_vwt()`（由 rebase 反查静态 metadata 读 VWT）、`type_of_desc()`（递归 com­pleter）、`emulate()`（符号执行 completer，**自动跟踪 `x3=sp+N` 基址**）、`classify()`（`bl` 目标 → 本地 Ma / stub Ma / 外部 Ma / 三个 helper）、`perform_basic_layout()`、`access_extent()` + `anchors()`（108 个运行期读点结构回验） |
| `r387c_fov_out.txt` | 上一步主输出的留档（185 行，含 70 行表 + 108 行锚点判定） |
| `r387c_table.md` | 70 行 Markdown 表（本报告 §三 U-20-A-3 的原文） |
| `r387c_mkreport.py` | 本报告的生成脚本（把 `r387c_table.md` 嵌进报告骨架） |

复现命令：

```bash
python3 /tmp/txtr/r387c_fov.py                      # 70 字段表 + 自检 + 锚点（108/108 OK）
python3 /tmp/txtr/r387c_fov.py trace                # 补全函数 bl 轨迹（Book.Ma / MaOver / StateTyperef / extMa）
python3 /tmp/txtr/r387c_fov.py desc 0x1009d7830     # EbookBookmark（mi=1，递归 completer）
python3 /tmp/txtr/r326_dump.py 0x1000aa800 0x1000aaae4   # EbookReaderView CompleterFunction 全文
python3 /tmp/txtr/r326_dump.py 0x100977048 0x100977054   # U-20-B: adrp/ldr/br → GOT 0x100b1dbf0 = _swift_retain
python3 - <<'PY'   # 静态 metadata 反查（VWT 直读尺寸）
import pickle,struct
FIX=pickle.load(open('/tmp/txtr/r171_fixups.pkl','rb'))['fix']
inv={}
for s,e in FIX.items():
    if e[0]=='rebase': inv.setdefault(e[1],[]).append(s)
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read()
q=lambda a: struct.unpack_from('<Q',B,a-0x100000000)[0]
u=lambda a: struct.unpack_from('<I',B,a-0x100000000)[0]
for d in (0x1009d737c,0x1009d7320,0x1009d7728):
    for s in inv[d]:
        md=s-8
        if u(md)&0xFFFF==0x200:
            v=FIX[md-8][1]; print(hex(d),'size=%#x stride=%#x flags=%#x'%(q(v+0x40),q(v+0x48),u(v+0x50)))
PY
```
