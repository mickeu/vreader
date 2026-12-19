# TOC 目录跳转专项 · 补证 12（第 311 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证11.md`（第 254 轮）§5「未证实」；回看 补证 10 §7、补证 9 §5。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（唯一可信）。反汇编：`/tmp/txtr/full.asm`（列序：地址\t助记符\t操作数，漏所有 ret）。
> 本轮脚本前缀 `r311_`，全部在 `/tmp/txtr/`。

## 轮次与时间

- 轮次：第 311 轮（TOC 目录跳转专项 补证 12）。
- 取证时间：2026-12-19（本地，App 运行中）。
- 主攻：补证 11 §5 未证实（U5/V3c 的 A/C/D 闭包、`callAsyncJavaScript` 的 JS 源串）＋补证 10 §7 U2（`Slot.index` 读点）。

## 素材与方法

| 素材 | 用法 |
|---|---|
| `/tmp/txtr/Payload/txt-reader.app/txt-reader` | 原始二进制（fileoff = vaddr − 0x100000000） |
| `/tmp/txtr/full.asm` + `r304_ann.py` | 区间 dump（stub 名 / adrp+add 折叠 / GOT 名） |
| `/tmp/txtr/r176_fstarts.json` + `r276_fn.py` | 函数边界判定 |
| `r172_symref.slot_decode` | 用 `LC_DYLD_CHAINED_FIXUPS` 的 bind 名核对 GOT 槽符号 |
| `r303_tr.decode` | 解 `__swift5_typeref` 记录（字段类型） |
| `/tmp/txtr/r311_map.py`（本轮新写） | 枚举 `bl 0x100082fe4` / `bl 0x100077fd0` 调用点 → 取下一条 `ldrsw` → 映到字段名 |
| `/tmp/txtr/r311_field.py`（本轮新写） | 解 struct ContextDescriptor → FieldDescriptor → 18 字段（名字 + 类型），并算「字段槽地址」= metadata + 8*FieldOffsetVectorOffset + 4*i |

## 0. 结论先行

| # | 项 | 结论 | 关键地址 |
|---|---|---|---|
| 1 | **更正 C1（推翻补证 11 §5 的路线假设）** | `0x100082fe4` / `0x100077fd0` **不是** protocol witness-table 访问器，而是两个 SwiftUI 值类型视图结构的 **metadata 访问器**（单例 metadata）：`0x100082fe4` = `LocalPublicationView`（18 字段），`0x100077fd0` = `ContinuousEPUBView`（18 字段）。它们调的运行时函数是 **`swift_getSingletonMetadata`**（GOT `0x100b1db00` → `_swift_getSingletonMetadata`），不是 `swift_getWitnessTable`（那个在 `0x100976f64`，GOT `0x100b1db50`，本轮无人调用）。 | §1 |
| 2 | **更正 C2（派生）** | 因此 `ldrsw x8,[x0,#0x40/#0x44/#0x48/#0x4c/#0x54]` 读的**不是**「协议要求槽」，而是**字段偏移向量条目**（`metadata + 8*FieldOffsetVectorOffset + 4*i`，`FieldOffsetVectorOffset = 2` ⇒ 基址 `metadata+0x10`，`i = (off−0x10)/4`）。⇒ `0x100082fe4+0x4c` = `LocalPublicationView.onScroll`，`+0x40` = `onReady`，`+0x54` = `onError`；`0x100077fd0+0x40` = `ContinuousEPUBView.onMove`。 | §1.3 |
| 3 | **U5-A（闭合）** | 调用点 A 的闭包 = **`ContinuousEPUBView.onMove: (EbookLocation) -> Void`**（`0x100070634 bl 0x100077fd0` → `0x100070638 ldrsw x8,[x0,#0x40]` → `0x100070640 ldp x19,x20,[x8]` → `0x100070650 blr x19`，实参 `x0 = x29−0xc0` 即新建的 `EbookLocation`）。 | §2 |
| 4 | **U5-C / U5-D（闭合）** | C（fn `0x100082648`，`0x1000827a8`）、D（fn `0x10008283c`，`0x1000829a4`）都是 **`LocalPublicationView.onScroll: (Double) -> Void`**（`+0x4c`），实参 `d0 = d8`。B（fn `0x100081ebc`，`0x10008231c` 之后的 `0x10008253c`）也是同一个 `onScroll`。⇒ EPUB 滚动进度上抛统一走 `LocalPublicationView.onScroll`；A 是「位置提交」通道走 `ContinuousEPUBView.onMove`。 | §2 |
| 5 | **补证 10 §7 U2（闭合）** | `Slot.index` 读点：见 §3（`ldr w?, [slot,#0x10]` 全量枚举） | §3 |

（本表随取随补）

## 1. 更正 C1 / C2 —— `0x100082fe4` 与 `0x100077fd0` 的真实身份

### 1.1 机器核对：调的是 `swift_getSingletonMetadata`

`0x100082fe4`（fn `0x100082fe4..0x100082ff8`，size 0x14）原文：

```
100082fe4  adrp  x1, 0x100b6e000
100082fe8  add   x1, x1, #0x158        ; x1 = 0x100b6e158   （单例 metadata 缓存槽，__DATA）
100082fec  adrp  x2, 0x1009d7000
100082ff0  add   x2, x2, #0xbf0        ; x2 = 0x1009d7bf0   （类型描述符）
100082ff4  b     0x10002aad8
```

`0x10002aad8`（fn `0x10002aad8..0x10002ab08`，size 0x30）原文：

```
10002aad8  mov   x8, x0                ; 保存入参（requestedAddress；调用方一律 mov x0,#0）
10002aadc  ldr   x0, [x1]              ; x0 = *(0x100b6e158)  ← 缓存命中？
10002aae0  cbz   x0, 0x10002aaec
10002aae4  mov   x1, #0x0              ; （缺 ret：命中则返回 (metadata=x0, state=0)）
10002aaec  stp   x29, x30, [sp, #-0x10]!
10002aaf0  mov   x29, sp
10002aaf4  mov   x0, x8                ; arg0 = requestedAddress = 0
10002aaf8  mov   x1, x2                ; arg1 = 0x1009d7bf0
10002aafc  bl    0x100976eec           ; = _swift_getSingletonMetadata
10002ab00  ldp   x29, x30, [sp], #0x10
```

符号核对（`r172_symref.slot_decode`，底层是 `LC_DYLD_CHAINED_FIXUPS` 的 bind 流）：

```
0x100976eec  adrp x16,0x100b1d000 ; ldr x16,[x16,#0xb00] ; br x16   → GOT 0x100b1db00 → bind '_swift_getSingletonMetadata'
0x100976f64  adrp x16,0x100b1d000 ; ldr x16,[x16,#0xb50] ; br x16   → GOT 0x100b1db50 → bind '_swift_getWitnessTable'
```

⇒ `0x10002aad8` 的函数体就是「单例 metadata 访问器 thunk」，`0x100082fe4` / `0x100077fd0` 是它的两个包装（`adrp/add` 代入各自缓存槽与描述符）。
`_swift_getWitnessTable` 的 stub（`0x100976f64`）在本轮枚举的 54 个调用点里**一次都没出现**；该 stub 在 binary 里被 1829 处调用（正常使用，与本节两个访问器无关）。⇒ 任何把 `0x100082fe4`/`0x100077fd0` 当 witness 表的推断都不成立。

### 1.2 两个结构描述符解码（18 字段全表）

`r311_field.py`（新）解 struct ContextDescriptor：`flags = u32(p)`（低 5 位 kind）、`parent = p+4+s32(p+4)`、`name = p+8+s32(p+8)`、`accessFn = p+12+s32(p+12)`、`fields = p+16+s32(p+16)`、`numFields = u32(p+20)`、`fieldOffsetVectorOffset = u32(p+24)`；FieldDescriptor 记录自 `fd+16` 起、每条 12 B（flags / TypeName rel32 / FieldName rel32）。
**注意（本轮实测更正）**：FieldName 的 rel32 **不遵守「低位置 1 = 间接」**——直接 `cstr(rec+8+val)` 才是对的（按 补证 11 §6.2 的 `r228_typeref` 那样把 bit0 当间接会得到空串/垃圾；本轮是逐个二进制对齐比对确认的，见 §更正 C4）。

**A. `0x1009d7bf0` = `LocalPublicationView`（kind 17 Struct，flags `0x00010051`：bit6 IsGeneric 置位 ⇒ 泛型视图结构，故走单例 metadata）**
parent = `0x1009d7be8`（kind 2 Anonymous），accessFn = `0x100082fe4`（★ 自证），fields = `0x100aa2c1c`，numFields = 18，FieldOffsetVectorOffset = 2（word = 8 B ⇒ 向量基址 = metadata + 0x10，每项 4 B，i32）。

| i | 字段名 | 类型（`r303_tr.decode`） | 字段偏移槽（= metadata + 0x10 + 4i） |
|---|---|---|---|
| 0 | `url` | `Foundation.URL` | `+0x10` |
| 1 | `root` | `Foundation.URL` | `+0x14` |
| 2 | `fraction` | `Sd` = `Double` | `+0x18` |
| 3 | `fragment` | `SSSg` = `String?` | `+0x1c` |
| 4 | `fixedLayout` | `Sb` = `Bool` | `+0x20` |
| 5 | `settings` | `«…@0x1009d8e38»` | `+0x24` |
| 6 | `format` | `«…@0x1009d9118»` | `+0x28` |
| 7 | `navigationID` | `Foundation.UUID` | `+0x2c` |
| 8 | `searchTarget` | `«…@0x1009d84f0»?` | `+0x30` |
| 9 | `pageTurnRequest` | `EbookPageTurnRequest?` | `+0x34` |
| 10 | `catalogFragments` | `Sa<SS>` = `[String]` | `+0x38` |
| 11 | `onChapterAnchor` | `(String) -> Void`（`SSc`） | `+0x3c` |
| 12 | **`onReady`** | `() -> Void`（`<<c`） | **`+0x40`** |
| 13 | `onToggleControls` | `() -> Void` | `+0x44` |
| 14 | `onEndAttempt` | `() -> Void` | `+0x48` |
| 15 | **`onScroll`** | `(Double) -> Void`（`Sdc`） | **`+0x4c`** |
| 16 | `onNavigate` | `(Foundation.URL) -> Void` | `+0x50` |
| 17 | **`onError`** | `(String) -> Void` | **`+0x54`** |

**B. `0x1009d7c58` = `ContinuousEPUBView`（kind 17 Struct，flags `0x00010051` 同为 IsGeneric）**
parent = `0x1009d7c50`（kind 2 Anonymous），accessFn = `0x100077fd0`（★），fields = `0x100aa2db4`，numFields = 18，FieldOffsetVectorOffset = 2（向量基址 `metadata+0x10`）。

| i | 字段名 | 类型 | 字段偏移槽 |
|---|---|---|---|
| 0 | `publication` | `EbookPublication` | `+0x10` |
| 1 | `root` | `Foundation.URL` | `+0x14` |
| 2 | `location` | `EbookLocation` | `+0x18` |
| 3 | `settings` | `«…@0x1009d8e38»` | `+0x1c` |
| 4 | `navigationID` | `Foundation.UUID` | `+0x20` |
| 5 | `searchTarget` | `«…@0x1009d84f0»?` | `+0x24` |
| 6 | `pageTurnRequest` | `EbookPageTurnRequest?` | `+0x28` |
| 7 | `onChapterAnchor` | `(Int, String) -> Void`（`Si_SStc`） | `+0x2c` |
| 8 | `onLoading` | `() -> Void` | `+0x30` |
| 9 | `onReady` | `() -> Void` | `+0x34` |
| 10 | `onToggleControls` | `() -> Void` | `+0x38` |
| 11 | `onEndAttempt` | `() -> Void` | `+0x3c` |
| 12 | **`onMove`** | `(EbookLocation) -> Void` | **`+0x40`** |
| 13 | `onNavigate` | `(Foundation.URL) -> Void` | `+0x44` |
| 14 | `onError` | `(String) -> Void` | `+0x48` |
| 15 | `canvasReference` | `«…@0x1009d7f9c»?` | `+0x4c` |
| 16 | `selectionContext` | `EPUBSelectionContext?` | `+0x50` |
| 17 | `onSearchReturnScroll` | `(Dictionary<String,Double>?) -> Void`（`SD<SSSd>_SdtcSg`） | `+0x54` |

### 1.3 访问模式（三处实例）

```
; —— 读 onError（LocalPublicationView）  0x100082234 段（fn 0x100081ebc）
100082234  bl    0x100082fe4             ; x0 = LocalPublicationView metadata
100082238  ldrsw x8, [x0, #0x54]         ; x8 = 字段偏移 = onError 的 offset
10008223c  add   x8, x20, x8             ; x20 = self + [0x100b6dea0]
100082240  ldp   x23, x21, [x8]          ; x23 = 闭包函数指针, x21 = 闭包上下文
```
与「witness 表」解释的唯一区别就是：`+0x54` 处放的是 **i32 字段偏移**（运行时由 metadata 计算的相对 self 的 byte offset），不是函数指针。

**顺带更正补证 11 §3.4 / 补证 10 §5 的措辞**：`+0x4c` 记作「witness `[+0x4c]`」应改为「`LocalPublicationView` 字段偏移向量第 15 项 = `onScroll`」。

## 闭合

（进行中）

## 更正

（进行中）

## 未证实

（进行中）

## 脚本

（进行中）
