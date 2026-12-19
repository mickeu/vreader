# TOC 目录跳转专项 · 补证 12（第 311 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证11.md`（第 254 轮）§5「未证实」；回看 补证 10 §7、补证 9 §5。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（唯一可信）。反汇编：`/tmp/txtr/full.asm`（列序：地址\t助记符\t操作数，漏所有 ret）。
> 本轮脚本前缀 `r311_`，全部在 `/tmp/txtr/`。

## 轮次与时间

- 轮次：第 311 轮（TOC 目录跳转专项 补证 12）。
- 取证时间：2026-12-19 10:03 ~ 10:40（本地）。
- 主攻：补证 11 §5 未证实（U5/V3c 的 A/C/D 闭包、`callAsyncJavaScript` 的 JS 源串）＋补证 10 §7 U2（`Slot.index` 读点）。

## 素材与方法

| 素材 | 用法 |
|---|---|
| `/tmp/txtr/Payload/txt-reader.app/txt-reader` | 原始二进制（fileoff = vaddr − 0x100000000） |
| `/tmp/txtr/full.asm` + `r304_ann.py` | 区间 dump（stub 名 / adrp+add 折叠 / GOT 名） |
| `/tmp/txtr/r176_fstarts.json` + `r276_fn.py` | 函数边界判定 |
| `r172_symref.slot_decode` | 用 `LC_DYLD_CHAINED_FIXUPS` 的 bind 名核对 GOT 槽符号 |
| `r303_tr.decode` | 解 `__swift5_typeref` 记录（字段类型） |
| **`r311_map.py`（本轮新写）** | 枚举 `bl 0x100082fe4` / `bl 0x100077fd0` 调用点 → 取下一条 `ldrsw` → 映到字段名 |
| **`r311_field.py`（本轮新写）** | 解 struct ContextDescriptor → FieldDescriptor → 18 字段（名字 + 类型），并算字段偏移槽 = `metadata + 8*FieldOffsetVectorOffset + 4*i` |
| `r311_wr.py` / `r311_ctor.py`（本轮新写） | 找「构造侧写入点」的两次尝试（负结果，见 §7） |

## 0. 结论先行

| # | 项 | 结论 | 关键地址 |
|---|---|---|---|
| 1 | **更正 C1（推翻补证 11 §5 的路线假设）** | `0x100082fe4` / `0x100077fd0` **不是** protocol witness-table 访问器，而是两个 SwiftUI 值类型视图结构的**单例 metadata 访问器**：`0x100082fe4` = `LocalPublicationView`（18 字段），`0x100077fd0` = `ContinuousEPUBView`（18 字段）。内部调用的运行时函数是 **`swift_getSingletonMetadata`**（GOT `0x100b1db00` → `_swift_getSingletonMetadata`），不是 `swift_getWitnessTable`（后者 stub 在 `0x100976f64`，GOT `0x100b1db50`，与本节两访问器无关）。 | §1 |
| 2 | **更正 C2（派生）** | `ldrsw x8,[x0,#0x40/#0x44/#0x48/#0x4c/#0x54]` 读的是**字段偏移向量条目**（`metadata + 8*FieldOffsetVectorOffset + 4*i`，两类型 `FieldOffsetVectorOffset = 2` ⇒ 基址 `metadata+0x10`，`i = (off−0x10)/4`），不是「协议要求槽」。⇒ `0x100082fe4+0x4c` = `LocalPublicationView.onScroll`，`+0x40` = `onReady`，`+0x54` = `onError`，`+0x1c` = `fragment`，`+0x30` = `searchTarget`；`0x100077fd0+0x40` = `ContinuousEPUBView.onMove`。 | §1.2 / §1.3 |
| 3 | **U5-A（闭合）** | 调用点 A 的闭包 = **`ContinuousEPUBView.onMove: (EbookLocation) -> Void`**：`0x100070634 bl 0x100077fd0` → `0x100070638 ldrsw x8,[x0,#0x40]` → `0x100070640 ldp x19,x20,[x8]` → `0x100070650 blr x19`，实参 `x0 = x29−0xc0`（新建 `EbookLocation`）。闭包载体 = Coordinator 字段 0（槽 `0x100b6db30` = `parent`）内的 View 结构副本。 | §2.1 |
| 4 | **U5-B / C / D（闭合）** | B（fn `0x100081ebc`，`0x10008253c`）、C（fn `0x100082648`，`0x1000827a8`）、D（fn `0x10008283c`，`0x1000829a4`）三处**全是** `LocalPublicationView.onScroll: (Double) -> Void`（字段偏移槽 `+0x4c`），实参 `d0 = d8`。⇒ 新建本地阅读视图的滚动进度上抛统一走 `onScroll`；EPUB 老链路的「位置提交」走 `onMove`。 | §2.2 |
| 5 | **JS 源串（闭合，含全文）** | `callAsyncJavaScript` 的第一个参数（JS 源码）= **5 段字面量拼接**：`fn 0x100081060` 里 4 次 `String.append`（`0x1009ab990/0x1009ab9b0/0x1009abab0/0x1009acbe0`，长度 21 / 245 / 4391 / 216）＋1 个懒初始化全局 String（槽 `0x100bd8b10`，由 `fn 0x10007d1b8` 用 3 段字面量拼出，长度 1430 + 7794 + 538 = 9762）。总长 **14629 字符 / 14635 字节**。全文见 §4 附录（`/tmp/txtr/r311_js_full.js`）。其中目录跳转核心两行：`getElementById(targetFragment) || getElementsByName(targetFragment)[0]` → `scrollTo(0, target.getBoundingClientRect().top + scrollY)`；返回值 `distance > 0 ? clamp(scrollY / distance, 0, 1) : 0`（`distance = max(scrollHeight − innerHeight, 0)`）。 | §4 |
| 6 | **补证 10 §7 U2（未攻 / 仍开）** | `Slot.index` 的读点本轮两次扫描均无可靠命中（阈值判据不成立，见 §7），**未闭合**，不猜。 | §7 |

---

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

`0x100077fd0`（fn `0x100077fd0..0x100077fe4`，size 0x14）：

```
100077fd0  adrp  x1, 0x100b6e000
100077fd4  add   x1, x1, #0x230        ; x1 = 0x100b6e230   （缓存槽）
100077fd8  adrp  x2, 0x1009d7000
100077fdc  add   x2, x2, #0xc58        ; x2 = 0x1009d7c58   （描述符）
100077fe0  b     0x10002aad8
```

共享 thunk `0x10002aad8`（fn `0x10002aad8..0x10002ab08`，size 0x30）：

```
10002aad8  mov   x8, x0                ; 保存入参（requestedAddress；调用方一律 mov x0,#0）
10002aadc  ldr   x0, [x1]              ; x0 = *(缓存槽)  ← 命中？
10002aae0  cbz   x0, 0x10002aaec
10002aae4  mov   x1, #0x0              ;（full.asm 漏 ret：命中则返回 (metadata = x0, state = 0)）
10002aaec  stp   x29, x30, [sp, #-0x10]!
10002aaf0  mov   x29, sp
10002aaf4  mov   x0, x8                ; arg0 = requestedAddress = 0
10002aaf8  mov   x1, x2                ; arg1 = 描述符
10002aafc  bl    0x100976eec           ; = _swift_getSingletonMetadata
10002ab00  ldp   x29, x30, [sp], #0x10
```

符号核对（`r172_symref.slot_decode`，底层 `LC_DYLD_CHAINED_FIXUPS` bind）：

```
0x100976eec: adrp x16,0x100b1d000 ; ldr x16,[x16,#0xb00] ; br x16  → GOT 0x100b1db00 → '_swift_getSingletonMetadata'
0x100976f64: adrp x16,0x100b1d000 ; ldr x16,[x16,#0xb50] ; br x16  → GOT 0x100b1db50 → '_swift_getWitnessTable'
```

- `0x100976eec` 被 `bl` 62 次，`0x100976f64`（swift_getWitnessTable）被 `bl` 1829 次 —— 二者是**不同的** stub。
- `0x10002aad8` 被 `b` 到 156 次（全部是「adrp/add 缓存槽 + 描述符 + b 0x10002aad8」形态的访问器）。
- ⇒ `0x100082fe4` / `0x100077fd0` 是 metadata 访问器，**不是** witness table。

### 1.2 两个结构描述符解码（18 字段全表）

`r311_field.py`（新）解 struct ContextDescriptor：`flags = u32(p)`（低 5 位 kind）、`parent = p+4+s32(p+4)`、`name = p+8+s32(p+8)`、`accessFn = p+12+s32(p+12)`、`fields = p+16+s32(p+16)`、`numFields = u32(p+20)`、`fieldOffsetVectorOffset = u32(p+24)`；FieldDescriptor 记录自 `fd+16` 起、每条 12 B（flags / TypeName rel32 / FieldName rel32）。

**A. `0x1009d7bf0` = `LocalPublicationView`**（kind 17 Struct，flags `0x00010051`；高 16 位 = `0x0001`，与「走 `swift_getSingletonMetadata`」一致；低位含义本轮不作解读，见 §7）
parent = `0x1009d7be8`（kind 2 Anonymous），**accessFn = `0x100082fe4`（自证：描述符的 accessFunction 就是它自己）**，fields = `0x100aa2c1c`，numFields = 18，FieldOffsetVectorOffset = 2（word = 8 B ⇒ 向量基址 = `metadata + 0x10`，每项 4 B 有符号 i32）。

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
| 9 | `pageTurnRequest` | `EbookPageTurnRequest?`（`{@0x1009d7b88}Sg`） | `+0x34` |
| 10 | `catalogFragments` | `Sa<SS>` = `[String]` | `+0x38` |
| 11 | `onChapterAnchor` | `(String) -> Void`（`SSc`） | `+0x3c` |
| 12 | **`onReady`** | `() -> Void` | **`+0x40`** |
| 13 | `onToggleControls` | `() -> Void` | `+0x44` |
| 14 | `onEndAttempt` | `() -> Void` | `+0x48` |
| 15 | **`onScroll`** | `(Double) -> Void`（`Sdc`） | **`+0x4c`** |
| 16 | `onNavigate` | `(Foundation.URL) -> Void` | `+0x50` |
| 17 | **`onError`** | `(String) -> Void` | **`+0x54`** |

**B. `0x1009d7c58` = `ContinuousEPUBView`**（kind 17 Struct，flags `0x00010051` 同）
parent = `0x1009d7c50`（kind 2 Anonymous），**accessFn = `0x100077fd0`（自证）**，fields = `0x100aa2db4`，numFields = 18，FieldOffsetVectorOffset = 2。

| i | 字段名 | 类型 | 字段偏移槽 |
|---|---|---|---|
| 0 | `publication` | `EbookPublication`（`{@0x1009d7320}`） | `+0x10` |
| 1 | `root` | `Foundation.URL` | `+0x14` |
| 2 | `location` | `EbookLocation`（`{@0x1009d737c}`） | `+0x18` |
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
| 16 | `selectionContext` | `EPUBSelectionContext?`（`{@0x1009d7bcc}Sg`） | `+0x50` |
| 17 | `onSearchReturnScroll` | `(Dictionary<String,Double>?) -> Void`（`SD<SSSd>_SdtcSg`） | `+0x54` |

### 1.3 访问模式（实例）

```
; —— 读 onError（LocalPublicationView）0x100082234 段（fn 0x100081ebc）
100082234  bl    0x100082fe4             ; x0 = LocalPublicationView metadata
100082238  ldrsw x8, [x0, #0x54]         ; 字段偏移向量[17] = onError.offset
10008223c  add   x8, x20, x8             ; x20 = self + [0x100b6dea0]（LocalPublicationView.Coordinator 字段 0）
100082240  ldp   x23, x21, [x8]          ; x23 = 闭包函数指针, x21 = 闭包上下文
```

「witness 表」解释与真实机制的唯一差别：`+0x54` 处放的是**运行时由 metadata 算出的字段 byte offset（i32）**，不是函数指针。

### 1.4 基址 `metadata+0x10` 的独立验证（value-witness destroy）

`0x10009c4b8`（fn `0x10009c4b8..0x10009c708`，size 0x250）是 `LocalPublicationView` 的 **VWT destroy**（逐字段释放），16 条 `ldrsw` 全部对上字段表（⇒ 基址 `+0x10`、每项 4 B 成立）：

| 指令 | 偏移→字段序号 | 释放动作（指令原文） | 判定 |
|---|---|---|---|
| `10009c52c ldrsw x8,[x19,#0x14]` | 0x14 → i=1 `root` | `10009c528 blr x23`（x1 = `Foundation.URL` metadata ⇒ 调 URL 的 destroy） | ✓（若基址为 +0x8 则 i=3 = `fragment: String?`，不会走 URL VWT） |
| `10009c53c ldrsw x8,[x19,#0x1c]` | i=3 `fragment` | `10009c544 ldr x0,[x8,#0x8]` / `bl swift_bridgeObjectRelease` | ✓（Optional\<String\> 的 String 在 +8） |
| `10009c54c ldrsw x8,[x19,#0x24]` | i=5 `settings` | 4 次 `swift_bridgeObjectRelease`（+0x10/+0x58/+0x88/+0xb0） | ✓ |
| `10009c574 ldrsw x23,[x19,#0x2c]` | i=7 `navigationID` | UUID VWT destroy（`bl 0x100972824` 后 `blr x28`） | ✓ |
| `10009c658 ldrsw x8,[x19,#0x38]` | i=10 `catalogFragments` | `ldr x0,[x21,x8]` + `swift_bridgeObjectRelease` | ✓ |
| `10009c664/674/684/694` `#0x3c/#0x40/#0x44/#0x48` | i=11..14 `onChapterAnchor/onReady/onToggleControls/onEndAttempt` | 均为 `ldr x0,[x8,#0x8]` + `bl swift_release`（闭包上下文） | ✓ 四连闭包 |
| 其后 `#0x4c/#0x50/#0x54` | i=15..17 `onScroll/onNavigate/onError` | 同形 | ✓ |

## 2. U5（V3c）—— A / B / C / D 四处闭包定名（闭合）

### 2.1 调用点 A = `ContinuousEPUBView.onMove`（fn `0x1000701cc`）

```
100070600  mov   x0, x19
100070604  sub   x8, x29, #0x10
100070608  ldur  x20, [x8, #-0x100]        ; x20 = self（Coordinator）
10007060c  bl    0x10006efc0               ; 造出待提交的 EbookLocation？
100070610  adrp  x8, 0x100b6d000
100070614  ldr   x8, [x8, #0xb30]          ; x8 = [0x100b6db30] = Coordinator 字段 0 偏移（= parent）
100070618  add   x19, x20, x8
10007061c  sub   x1, x29, #0xf0
100070620  mov   x0, x19
100070624  mov   x2, #0x0
100070628  mov   x3, #0x0
10007062c  bl    swift_beginAccess
100070630  mov   x0, #0x0
100070634  bl    0x100077fd0               ; ContinuousEPUBView 单例 metadata
100070638  ldrsw x8, [x0, #0x40]           ; 字段偏移向量[12] = onMove.offset
10007063c  add   x8, x19, x8
100070640  ldp   x19, x20, [x8]            ; x19 = fn, x20 = ctx
100070644  mov   x0, x20
100070648  bl    swift_retain
10007064c  sub   x0, x29, #0xc0            ; 实参 = 栈上的 EbookLocation（x29−0xc0）
100070650  blr   x19                       ; onMove(location)
100070654  sub   x0, x29, #0xc0
100070658  bl    0x1000283a8               ; 销毁该 EbookLocation 临时量
10007065c  mov   x0, x20
100070660  bl    swift_release
```

解释：`0x100060838`（提交门）返回真之后，取 `ContinuousEPUBView.onMove` 闭包，把 `x29−0xc0` 处那份 `EbookLocation` 作为实参调用。**闭包载体 = Coordinator 字段 0（`0x100b6db30` = `parent`）里那份 View 结构副本**。

### 2.2 B / C / D = `LocalPublicationView.onScroll`（三处同形）

**C**（fn `0x100082648`，size 0x1a0）：

```
1000827a4  mov   x0, #0x0
1000827a8  bl    0x100082fe4               ; LocalPublicationView metadata
1000827ac  ldrsw x8, [x0, #0x4c]           ; 字段偏移向量[15] = onScroll.offset
1000827b0  add   x8, x19, x8               ; x19 = self + [0x100b6dea0]（LocalPublicationView.Coordinator 字段 0）
1000827b4  ldp   x19, x20, [x8]
1000827b8  mov   x0, x20
1000827bc  bl    swift_retain
1000827c0  fmov  d0, d8
1000827c4  blr   x19                       ; onScroll(d8)
1000827c8  mov   x0, x20
1000827cc  bl    swift_release
```

**D**（fn `0x10008283c`，size 0x298）：

```
1000829a0  mov   x0, #0x0
1000829a4  bl    0x100082fe4
1000829a8  ldrsw x8, [x0, #0x4c]           ; onScroll
1000829ac  add   x8, x20, x8
1000829b0  ldp   x22, x20, [x8]
1000829b4  mov   x0, x20
1000829b8  bl    swift_retain
1000829bc  fmov  d0, d8
1000829c0  blr   x22                       ; onScroll(d8)
```

**B**（fn `0x100081ebc`）：`10008253c ldrsw x8,[x27,#0x4c]`（`x27 = 0x100082fe4()` 的结果）→ `100082550 fmov d0,d8` / `100082554 blr x21`。与补证 11 §3.4 一致，只是字段名现在是 `onScroll` 而不是「witness [+0x4c] 槽」。

### 2.3 同一函数里其余字段读点（顺带闭合）

| 地址 | 字段 | 用途（据上下文） |
|---|---|---|
| `0x100082238 ldrsw x8,[x0,#0x54]` | `onError` | 失败分支：`Error.localizedDescription` → `onError(String)`（`100082254..100082278`） |
| `0x100082324 ldrsw x8,[x0,#0x40]` | `onReady` | 提交后无参回调（`10008232c ldp x22,x20,[x8]` → `100082338 blr x22`） |
| `0x1000823a8 ldrsw x8,[x27,#0x1c]` | `fragment` | 与 `state.fragment` 判等 |
| `0x1000823b8 ldrsw x8,[x27,#0x30]` | `searchTarget` | 搜索目标比对 |
| `0x1000825a8 ldrsw x8,[x27,#0x38]` | `catalogFragments` | 目录片段数组 |
| `0x100082a40 ldrsw x8,[x0,#0x38]` | `catalogFragments`（D 里） | 同上 |
| `0x100082c08 ldrsw x8,[x0,#0x3c]` | `onChapterAnchor` | fn `0x100082b84` |

## 3. 全量访问点映射（54 处，`r311_map.py`）

> 列：`bl` 调用地址 / 访问器 / 随后 `ldrsw` 的偏移 / 字段序号 / 字段名。`<no ldrsw>` = 该访问点只用 `ldur x8,[x0,#-8]` 取 VWT（分配/拷贝用），不取字段偏移。

| bl 地址 | 访问器 | 槽 | 字段 |
|---|---|---|---|
| `100037ab4` | CEV | `+0x14` | 1 `root` |
| `1000615b8` | CEV | `+0x4c` | 15 `canvasReference` |
| `1000627a8` | CEV | `+0x1c` | 3 `settings` |
| `100062d50` | CEV | `+0x24` | 5 `searchTarget` |
| `100063d8c` | CEV | `+0x1c` | 3 `settings` |
| `100064490` | CEV | `+0x24` | 5 `searchTarget` |
| `1000651e0` | CEV | `+0x14` | 1 `root` |
| `100065798` | CEV | `+0x1c` | 3 `settings` |
| `100066680` | CEV | `+0x18` | 2 `location` |
| `1000667ac` | CEV | `+0x1c` | 3 `settings` |
| `100067400` | CEV | `+0x14` | 1 `root` |
| `100067f2c` | CEV | `+0x48` | 14 `onError` |
| `1000692e4` | CEV | `+0x30` | 8 `onLoading` |
| `10006b7f8` | CEV | `+0x44` | 13 `onNavigate` |
| `10006bcd4` | CEV | `+0x38` | 10 `onToggleControls` |
| `10006c330` / `10006c410` | CEV | `+0x14` | 1 `root` |
| `10006c570` | CEV | `+0x48` | 14 `onError` |
| `10006dc20` | CEV | `+0x40` | 12 `onMove` |
| `10006e394` | CEV | `+0x40` | 12 `onMove` |
| `10006ede4` | CEV | `+0x48` | 14 `onError` |
| `10006ef78` | CEV | `+0x34` | 9 `onReady` |
| `10006f2f4` | CEV | `+0x54` | 17 `onSearchReturnScroll` |
| `100070634` | CEV | `+0x40` | 12 `onMove`（**调用点 A**） |
| `100070988` | CEV | `+0x40` | 12 `onMove` |
| `10007104c` | CEV | `+0x2c` | 7 `onChapterAnchor` |
| `1000726b4` | CEV | `+0x1c` | 3 `settings` |
| `100077314` | CEV | `+0x14` | 1 `root` |
| `100077ae4` | CEV | `+0x48` | 14 `onError` |
| `100099a40` | CEV | `+0x4c` | 15 `canvasReference` |
| `10007e3c0` | LPV | `+0x44` | 13 `onToggleControls` |
| `10007f50c` | LPV | `+0x24` | 5 `settings`（并 `+0x20` `fixedLayout`、`+0x28` `format`） |
| `10007fc38` | LPV | `+0x2c` | 7 `navigationID` |
| `10007fffc` | LPV | `+0x2c` | 7 `navigationID` |
| `1000805fc` | LPV | `+0x20` | 4 `fixedLayout` |
| `100080d14` | LPV | `+0x24`(+`0x20`,`0x28`,`0x14`) | 5 `settings` |
| `100082234` | LPV | `+0x54` | 17 `onError` |
| `10008231c` | LPV | `+0x40` | 12 `onReady` |
| `1000827a8` | LPV | `+0x4c` | 15 `onScroll`（**调用点 C**） |
| `1000829a4` | LPV | `+0x4c` | 15 `onScroll`（**调用点 D**） |
| `100082a3c` | LPV | `+0x38` | 10 `catalogFragments` |
| `100082c04` | LPV | `+0x3c` | 11 `onChapterAnchor` |
| `10009bce8` | LPV | `+0x14` | 1 `root` |
| `10009bf4c` | LPV | `+0x54` | 17 `onError` |
| `100031444` / `10005cb14` / `10007e090` / `10007e4b4` / `100082ee8` / `10009c4dc` / `10009c730` / `10005cb94` / `10006264c` / `100077e58` | LPV/CEV | `<no ldrsw>` | 只用 `ldur x8,[x0,#-8]` 取 VWT：`ldr x8,[x8,#0x40]` = size → `sub sp` 分配；`ldrb w?,[x8,#0x50]` = VWT 的 `isValueInline` 位；`0x10009c4b8` 是整表 destroy |

（完整 54 行原始输出：`python3 /tmp/txtr/r311_map.py`）

## 4. JS 源串（闭合）—— `callAsyncJavaScript` 第一个参数的全文还原

### 4.1 调用点与拼装链

`fn 0x100081060`（size 0x900）里：

```
1000813ec  mov   w0, #0x1e6
1000813f0  bl    _StringGuts.grow            ; 容量提示（编译器给的估计，实际串更长）
...
1000813fc  adrp  x8,0x1009ab000 ; add x8,x8,#0x990 ; sub x8,x8,#0x20   ; = 0x1009ab970（字面量记录）
100081408  orr   x1, x8, #0x8000000000000000  ; 不朽字面量标记
100081410  mov   x0, #0x15 ; movk x0,#0xd000,lsl#48   ; 长度 0x15 = 21
100081418  bl    String.append(21B)           ; 片 1 → 数据 0x1009ab990

100081458  adrp  x8,0x100bd8000 ; add x8,x8,#0xb10                    ; = 0x100bd8b10（懒初始化全局 String）
100081460  ldp   x0, x1, [x8]
100081468  bl    String.append                ; 片 2（全局，9762 字符）

10008146c..100081484                          ; 长度 0xf5 = 245，数据 0x1009ab9b0
100081488..1000814a4                          ; 长度 0x1127 = 4391，数据 0x1009abab0
1000814a8..1000814c0                          ; 长度 0xd8 = 216，数据 0x1009acbe0

1000814c4  ldp   x9, x8, [sp, #0x60]
1000814c8  stp   x9, x8, [sp, #0x48]          ; 结果串存 [sp+0x48]/[sp+0x50]
...
100081900  ldp   x0, x21, [sp, #0x48]         ; JS 源码 = x0/x21
100081908  mov   x2, x28                      ; arguments: [String: Any]?
10008190c  mov   x3, #0x0                     ; in frame: nil
100081914  mov   x4, x23                      ; contentWorld = WKContentWorld.pageWorld
100081918  mov   x6, x27                      ; completionHandler ctx
10008191c  bl    WKWebView.callAsyncJavaScript(_:arguments:in:contentWorld:completionHandler:)
```

懒初始化全局 `0x100bd8b10`（`fn 0x10007d1b8`，size 0xac；guard 检查在 `0x100074ef0 cmn x8,#0x1 ; b.ne`，写入点在 `0x10007d244 ldp x8,x9,[sp] ; 0x10007d250 stp x8,x9,[0x100bd8b10]`）：

```
10007d1d4  mov  w0, #0x7b2 ; bl _StringGuts.grow
10007d1e4  adrp x8,0x1009ac000 ; add x8,x8,#0xe00 ; sub x8,x8,#0x20      ; 数据 0x1009ace00
10007d1f8  mov  x0,#0x596  ; movk x0,#0x1000,lsl#48                      ; 长度 1430
10007d200  bl   String.append
10007d204  adrp x8,0x1009ad000 ; add x8,x8,#0x3a0 ; sub x8,x8,#0x20      ; 数据 0x1009ad3a0
10007d218  mov  x0,#0x1e72 ; movk x0,#0x1000,lsl#48                      ; 长度 7794
10007d220  bl   String.append
10007d224  adrp x8,0x1009af000 ; add x8,x8,#0x220 ; sub x8,x8,#0x20      ; 数据 0x1009af220
10007d238  mov  x0,#0x21a  ; movk x0,#0xd000,lsl#48                      ; 长度 538
10007d240  bl   String.append
```

**字面量编码（本轮实证）**：Swift 不朽字面量 = `(_countAndFlagsBits = 0xd000_0000_0000_0000 | 长度, _object = 0x8000_0000_0000_0000 | 数据地址)`，数据地址 = `(adrp+add 结果) − 0x20`，而**真正字符数据在 `(adrp+add 结果)`**（即 `记录地址 + 0x20`）。长度放低 48 位。
**逐段校验**：7 段全无 NUL 字节；每段尾部都正好落在 JS 语句边界（`\n}\n` / `return top;` / `return true;` / `0;`），段末 8 字节为 0 填充 ⇒ 长度与边界完全自洽。

### 4.2 总长与语义要点

- 5 段长度 = 21 + 9762 + 245 + 4391 + 216 = **14629 字符**（UTF-8 14635 字节，因为含中文属性名/注释）。
- 目录/片段跳转核心（全文第 165–168 行）：

```js
if (targetFragment !== null) {
    const target = document.getElementById(targetFragment) || document.getElementsByName(targetFragment)[0];
    if (target) scrollTo(0, target.getBoundingClientRect().top + scrollY);
}
```
- 最终返回值（全文最后一行，即 `Result<Any,Error>.success` 里那个 `Double` → `EbookLocation.fraction`）：

```js
const distance = Math.max(document.documentElement.scrollHeight - innerHeight, 0);
return distance > 0 ? Math.min(Math.max(scrollY / distance, 0), 1) : 0;
```
- 其余要点：`await (async () => { ... })()` 两段；`#jingye-reader-appearance` 样式注入（`style.textContent = css`）；EPUB/CJK 行内字体加载与 `getClientRects` 排版修正（`isEPUB` 用 `--jingye-epub-first-line-indent` 判定）；`jingyeAnnotationRange(anchor)` + print-node 路径；`window.jingyePrintTrims` / `window.jingyePrintNodes` 两个宿主注入的 Map；每段之间 `await new Promise(resolve => setTimeout(resolve, 20))` 让出线程。

### 4.3 附录：JS 全文（`/tmp/txtr/r311_js_full.js`，14635 字节）

见文末 §9。

## 5. 闭合

- **K1** `0x100082fe4` = `LocalPublicationView` metadata 访问器（`swift_getSingletonMetadata` + 描述符 `0x1009d7bf0`，缓存槽 `0x100b6e158`）；18 字段全表见 §1.2。
- **K2** `0x100077fd0` = `ContinuousEPUBView` metadata 访问器（描述符 `0x1009d7c58`，缓存槽 `0x100b6e230`）；18 字段全表见 §1.2。
- **K3** 字段偏移向量基址 = `metadata + 0x10`（`FieldOffsetVectorOffset = 2`，word = 8 B），由 `0x10009c4b8` VWT destroy 逐字段类型交叉验证（§1.4）。
- **K4** U5-A = `ContinuousEPUBView.onMove(EbookLocation)`（`0x100070638`，槽 `+0x40`）——闭合。
- **K5** U5-B / C / D = `LocalPublicationView.onScroll(Double)`（`0x10008253c` / `0x1000827ac` / `0x1000829a8`，槽 `+0x4c`）——闭合。
- **K6** `callAsyncJavaScript` 的 JS 源码全文还原（5 段 + 懒初始化全局 3 段，共 7 个字面量，14629 字符）；数字长度与边界自洽——闭合。

## 6. 更正

| # | 位置 | 更正内容 | 证据 |
|---|---|---|---|
| **C1** | 补证 11 §5 U5 的下一步「`0x100082fe4` 的 witness table（`swift_getWitnessTable(0x1009d7bf0, 0x100b6e158)`）… 同一协议的 4 个要求」；补证 10 §7 U3/U5 路线② | **不成立**。`0x100082fe4` / `0x100077fd0` 调用的是 `swift_getSingletonMetadata`（GOT `0x100b1db00`），是 struct metadata 访问器。`0x1009d7bf0` 是 `TargetTypeContextDescriptor`（kind 17 Struct，name `LocalPublicationView`），不是 protocol conformance descriptor（后者 +0 是 protocol 相对指针、+4 是 typeref，而这里的 +4 = parent、+8 = name、+0xc = accessFunction=自身、+0x10 = fieldMd、+0x14 = 18、+0x18 = FieldOffsetVectorOffset=2，完全吻合 struct 描述符布局）。 | §1.1 / §1.2 |
| **C2** | 补证 11 §3.4 / 补证 10 §5「witness `[+0x4c]` 槽」措辞 | 应改为「`LocalPublicationView` 字段偏移向量第 15 项 = `onScroll`」。`+0x40/+0x44/+0x48/+0x4c/+0x54` 依次是 `onReady / onToggleControls / onEndAttempt / onScroll / onError`。 | §1.2 / §1.3 |
| **C3** | 补证 11 §6.2「`r254_fields.py` 里低位置 1 即间接是错的」的补充（反向更正） | **FieldName 的 rel32 低 bit 不是间接标志**：`0x100aa2c1c` 的 18 条 FieldRecord 中 8 条 FieldName 值为奇数（`fraction / fixedLayout / settings / searchTarget / onChapterAnchor / onReady / onScroll / onError`），按「bit0=间接」解会得到空串/垃圾（`r254_fields.py` 就是这么解出 8 个 `None`）；按**直接** `cstr(rec+8+val)` 解全部命中合法 Swift 标识符。TypeName 才需要走 `r303_tr.decode`（它可能指向 GOT/描述符记录）。 | §1.2 表；`r311_field.py` |
| **C4（自查）** | 本文 §1.1 初稿写「全 binary 没有调用 swift_getWitnessTable」 | 错。`bl 0x100976f64` 有 1829 处（正常使用）；只是本节的 54 个访问点不涉及它。已在正文改正。 | `rg -c 'bl\s+0x100976f64' full.asm` |
| **C5** | 补证 11 §5「JS 源串…在 `0x100081060..0x100081960` 内扫 adrp+add 指向 `__cstring` 的字面量无命中 ⇒ 不是内联字面量」 | 字面量**确实在 binary 里**，只是不在 `__cstring` 而在 `__TEXT,__const`（0x100979200 起，长 0x2f503），并且有 `sub x8,x8,#0x20` 的 −0x20 偏移 + `orr #0x8000000000000000` 标记，所以常规「adrp+add 直接命中 cstring」的扫描会漏。 | §4.1 |
| **C6** | 补证 11 §6.1 表（`ContinuousEPUBView.Coordinator` 28 字段）里 i=1 `scrollView` 等与本次无关；本轮**未**改动 | 仅说明：`0x100b6db30` 这个槽在本轮 A 处被读成「Coordinator 字段 0（补证 11 定名 `parent`）内嵌的 View 结构」——与 U4b 的结论一致，无冲突。 | §2.1 |

## 7. 未证实 / 下一步

| # | 项 | 现状 | 下一步 |
|---|---|---|---|
| **U-A** | 4 处闭包的**闭包体函数地址**（即 `onScroll` / `onMove` 具体指向哪个 Swift 闭包实现） | 半闭合：字段名/类型/调用约定已定名（§2），但**赋值方未找到**。本轮两次穷举：① `r311_wr.py`（accessor + `ldrsw` + `stp/str` 的 ±6 指令窗）只命中 4 处无关写；② `r311_ctor.py`（函数级轻量污点）因寄存器复用产生大量假阳性，不可用。统计事实：`LocalPublicationView` / `ContinuousEPUBView` 两个描述符全 binary **各只有 1 处 xref**（就是各自的访问器 `0x100082ff0` / `0x100077fdc`），54 个访问点里**没有任何一个**是「一次性取 18 个字段偏移然后逐字段写入」的成员初始化形态（唯一 16 条 `ldrsw` 连读的是 VWT destroy `0x10009c4b8`）。⇒ 构造侧要么不经过这两个访问器（编译器用了别的 metadata 路径/内联布局），要么在 dyld shared cache 或运行时生成。 | ① 在 `full.asm` 里找 `swift_allocObject` 且 size 参数来源为这两个 VWT `+0x40`（`ldr x8,[vwt,#0x40]`）的调用群，从中筛「随后有大量 `stp` + `orr x1,#0x8000000000000000` 闭包构造」的函数；② 若静态仍不可得，需真机 lldb 在 `0x1000827c4` 打印 `x19`（闭包 fn）——属运行时方法，本轮不做。 |
| **U-B** | 补证 10 §7 **U2**：`Slot.index` 的读点 | 未攻成。判据「`ldrb w?,[x?,#0x51]`（Slot.ready）±14 条内有 `ldr w?,[x?,#0x10]`」盲扫 0 命中；放宽到「同函数内」时 1547 个函数「碰过 `#0x50/#0x51`」（不具区分度），只剩 3 个命中（`0x10003fde0` / `0x10025d080` / `0x1002d9270`，均在其它模块，与 Slot 无关）。 | 换判据：先用 `Coordinator.Slot` 的 class 描述符找到它的 metadata accessor，再扫「该访问器返回值的 `ldr w?,[x?,#0x10]`」。 |
| **U-C** | `0x7b2` / `0x1e6` 两个 `_StringGuts.grow` 的容量提示与实际串长（1970 / 486 vs 9762 / 14629）不一致 | 未证实原因（observation，非结论）。可能是编译器按「段数 + 短常量」估算或 `grow` 只作下界；不影响字符串内容（逐段长度与数据边界已双向校验）。 | 若要严谨：查 Swift 版本对应的 IRGen `grow` 语义；对本题无影响，可不追。 |
| **U-D** | `LocalPublicationView` / `ContinuousEPUBView` 描述符 flags `0x00010051` 各位含义（高 16 位 `0x0001` 已与「走 Singleton metadata」自洽） | 未证实（不猜具体 bit 定义）。全 binary `__swift5_types` 1110 项里，`1/0x10000` 组合 = 125 struct + 70 class。 | 若需要：按 Swift ABI `ContextDescriptorFlags` / `TypeContextDescriptorFlags` 文档核对 bit 定义（属外部文档，不在 binary 内）。 |

## 8. 脚本（`/tmp/txtr/`，前缀 `r311_`）

| 文件 | 作用 |
|---|---|
| `r311_field.py` | struct ContextDescriptor + FieldDescriptor 全解（输出 18 字段名/类型/字段偏移槽），用法 `python3 r311_field.py 0x1009d7bf0 0x1009d7c58` |
| `r311_map.py` | 枚举两个 metadata 访问器的全部 `bl` 调用点 → 取随后第一条 `ldrsw` → 映字段名（54 行） |
| `r311_wr.py` | 「accessor → ldrsw → 后续 6 条内 stp/str」的构造侧扫描（负结果） |
| `r311_ctor.py` | 函数级污点扫描（假阳性多，仅留档） |
| `r311_81060.txt` | `0x100081060..0x100081960` 全 576 条带注释 dump（JS 拼装 + `callAsyncJavaScript` 调用） |
| `r311_js_full.js` | JS 源串全文（14635 字节） |
| `r311_jspieces.txt` / `r311_jsglobal.bin` | 4 段外层片 / 3 段全局片原始字节 |

复算命令：

```
python3 /tmp/txtr/r311_field.py 0x1009d7bf0 0x1009d7c58
python3 /tmp/txtr/r311_map.py
python3 /tmp/txtr/r276_fn.py 0x100082fe4 0x100077fd0 0x10002aad8
python3 /tmp/txtr/r304_ann.py 0x100082fe0 0x100083000      # 访问器 + 共享 thunk 形态
python3 /tmp/txtr/r304_ann.py 0x1000705e0 0x100070690      # 调用点 A（onMove）
python3 /tmp/txtr/r304_ann.py 0x100082740 0x1000827d8      # 调用点 C（onScroll）
python3 /tmp/txtr/r304_ann.py 0x100082960 0x100082a10      # 调用点 D（onScroll）
python3 /tmp/txtr/r304_ann.py 0x10009c4b8 0x10009c708      # LocalPublicationView VWT destroy（字段偏移交叉验证）
python3 /tmp/txtr/r304_ann.py 0x10007d1b8 0x10007d264      # 全局 JS 片（3 段字面量）
python3 /tmp/txtr/r304_ann.py 0x1000813a0 0x100081920      # JS 拼装 + 调用
```

### 一句话可执行结论（给实现方）

1. **目录跳转（TOC → 某个 fragment）的落地动作在 JS 侧**：`document.getElementById(targetFragment) || document.getElementsByName(targetFragment)[0]`，命中就 `scrollTo(0, target.getBoundingClientRect().top + scrollY)`（全文 14629 字符中的第 165–168 行）。
2. **滚动进度（写回 `EbookLocation.fraction` 的那个 Double）由 JS 最后一行算出**：`distance = max(document.documentElement.scrollHeight − innerHeight, 0); return distance > 0 ? clamp(scrollY / distance, 0, 1) : 0`。
3. **两条回调通道别搞混**：`ContinuousEPUBView`（老 EPUB 链路）用 `onMove(EbookLocation)` 传「位置对象」；`LocalPublicationView`（本地发布）用 `onScroll(Double)` 传「小数进度」，另有 `onReady()` / `onError(String)` / `onChapterAnchor(String)` / `onNavigate(URL)` / `onToggleControls()` / `onEndAttempt()` / `catalogFragments: [String]`。
4. **别再按 witness table 去查 `0x100082fe4`**：那是 struct metadata 访问器 + 字段偏移向量（基址 `metadata+0x10`，每项 4 B），`+0xNN` 只是字段偏移槽。

## 9. 附录：JS 源串全文（14635 字节 UTF-8，`/tmp/txtr/r311_js_full.js`）

```js
await (async () => { const body = document.body;
if (!body) return false;
const initialHeight = Math.max(document.documentElement.scrollHeight - innerHeight, 0);
const oldFraction = initialHeight > 0 ? scrollY / initialHeight : 0;
const anchor = document.elementFromPoint(innerWidth / 2, Math.min(60, innerHeight / 3));
const anchorTop = anchor ? anchor.getBoundingClientRect().top : 0;
let style = document.getElementById('jingye-reader-appearance');
if (!style) { style = document.createElementNS('http://www.w3.org/1999/xhtml', 'style'); style.id = 'jingye-reader-appearance'; document.head.appendChild(style); }
style.textContent = css;
// Lay out the chapter before checking which local font faces WebKit needs.
body.getBoundingClientRect();
const isEPUB = Number.isFinite(parseFloat(getComputedStyle(body).getPropertyValue('--jingye-epub-first-line-indent')));
// Force layout and explicitly load the active face, including in hidden chapter views.
const fontSize = getComputedStyle(body).fontSize;
if (isEPUB && document.fonts?.status === 'loading') {
    await Promise.race([document.fonts.ready, new Promise(resolve => setTimeout(resolve, 1000))]);
} else if (getComputedStyle(body).fontFamily.includes('JingyeReaderFont')) {
    try {
        await Promise.race([
            document.fonts.load(fontSize + ' JingyeReaderFont', '中文Reading'),
            new Promise(resolve => setTimeout(resolve, 1000))
        ]);
    } catch (_) {}
}
(() => {
    if (!document.body || !Number.isFinite(parseFloat(getComputedStyle(document.body)
        .getPropertyValue('--jingye-epub-first-line-indent')))) return;
    const property = '--jingye-epub-paragraph-align';
    const paragraphs = Array.from(document.body.querySelectorAll('p'));
    for (const p of paragraphs) p.style.removeProperty(property);
    const changes = [], measure = document.createElement('canvas').getContext('2d');
    if (!measure) return;
    const han = /[\p{Script=Han}]/u;
    const latin = /\p{Script=Latin}[\p{Script=Latin}\p{Mark}\p{Number}'’\-]*/gu;
    const excluded = 'pre,code,kbd,samp,svg,math,table,figure';
    for (const p of paragraphs) {
        if (p.closest(excluded) || p.querySelector('br,img,svg,math,video,iframe,canvas,object')) continue;
        const style = getComputedStyle(p);
        if (style.textAlign !== 'justify' || style.direction !== 'ltr' ||
            style.writingMode !== 'horizontal-tb' || style.whiteSpace.startsWith('pre') ||
            style.whiteSpace === 'break-spaces') continue;
        const nodes = [], walker = document.createTreeWalker(p, NodeFilter.SHOW_TEXT);
        let node, text = '';
        while ((node = walker.nextNode())) {
            if (node.parentElement?.closest('script,style,noscript,template,[hidden]')) continue;
            nodes.push({node, start:text.length, end:text.length + node.data.length});
            text += node.data;
        }
        if (!han.test(text)) continue;
        const words = Array.from(text.matchAll(latin));
        if (!words.length) continue;
        const font = parseFloat(style.fontSize);
        const limit = Math.max(font, (parseFloat(style.letterSpacing) || 0) * 2 + font * 0.5);
        const rect = (start, end) => {
            const a = nodes.find(n => n.start <= start && start < n.end);
            const b = nodes.find(n => n.start < end && end <= n.end);
            if (!a || !b) return null;
            const range = document.createRange();
            range.setStart(a.node, start - a.start); range.setEnd(b.node, end - b.start);
            const boxes = Array.from(range.getClientRects()).filter(r => r.width > 0 && r.height > 0);
            if (!boxes.length || boxes.some(r => Math.abs(r.top - boxes[0].top) >= font * 0.5)) return null;
            return {left:Math.min(...boxes.map(r => r.left)), right:Math.max(...boxes.map(r => r.right)), top:boxes[0].top};
        };
        // WebKit can include the expanded boundary in the preceding glyph's
        // Range rectangle. Compare advance with the same font's natural
        // measure as well as checking the gap between adjacent rectangles.
        const stretched = (start, end, box) => {
            if (!box) return false;
            let natural = 0;
            for (const entry of nodes) {
                const a = Math.max(start, entry.start), b = Math.min(end, entry.end);
                if (b <= a) continue;
                const fontStyle = getComputedStyle(entry.node.parentElement);
                measure.font = `${fontStyle.fontStyle} ${fontStyle.fontWeight} ${fontStyle.fontSize} ${fontStyle.fontFamily}`;
                const value = text.slice(a, b);
                natural += measure.measureText(value).width +
                    (parseFloat(fontStyle.letterSpacing) || 0) * Array.from(value).length;
            }
            return box.right - box.left > natural + limit;
        };
        const excessive = (a, b) => a && b && Math.abs(a.top - b.top) < font * 0.5 &&
            b.left >= a.right && b.left - a.right > limit;
        let previous = null, expanded = false;
        for (const word of words) {
            const start = word.index, end = start + word[0].length, box = rect(start, end);
            const left = text.slice(0, start).match(/(\p{Script=Han})\s*$/u);
            const right = text.slice(end).match(/^\s*(\p{Script=Han})/u);
            const a = left ? rect(left.index, left.index + left[1].length) : null;
            const b = right ? rect(end + right[0].length - right[1].length, end + right[0].length) : null;
            if (stretched(start, end, box) ||
                left && (excessive(a, box) || stretched(left.index, left.index + left[1].length, a)) ||
                right && (excessive(box, b) || stretched(end + right[0].length - right[1].length, end + right[0].length, b)) ||
                previous && /^\s+$/u.test(text.slice(previous.end, start)) && excessive(previous.box, box)) {
                expanded = true; break;
            }
            previous = {end, box};
        }
        if (expanded) changes.push(p);
    }
    // Batch writes after measurement, avoiding a reflow for each word.
    for (const p of changes) p.style.setProperty(property, 'start');
})();
(() => {
    if (!document.body) return;
    const requested = parseFloat(getComputedStyle(document.body).getPropertyValue('--jingye-epub-first-line-indent'));
    if (!Number.isFinite(requested)) return;
    const property = '--jingye-source-indent';
    const paragraphs = [];
    const excluded = 'pre,code,kbd,samp,svg,math,table,figure';
    for (const paragraph of document.body.querySelectorAll('p')) {
        if (paragraph.closest(excluded) || paragraph.querySelector('br,img,svg,math,video,iframe,canvas,object')) continue;
        const walker = document.createTreeWalker(paragraph, NodeFilter.SHOW_TEXT);
        let node, prefix = false, found = null;
        while ((node = walker.nextNode())) {
            if (node.parentElement?.closest('script,style,noscript,template,[hidden]')) continue;
            const offset = node.data.search(/\S/u);
            if (offset < 0) { if (node.data.length) prefix = true; continue; }
            const range = document.createRange();
            range.setStart(node, offset); range.setEnd(node, offset + (node.data.codePointAt(offset) > 65535 ? 2 : 1));
            if (!range.getClientRects().length) continue;
            if (prefix || offset > 0) found = range;
            break;
        }
        if (!found) {
            if (paragraph.style.getPropertyValue(property)) paragraph.style.removeProperty(property);
            continue;
        }
        const style = getComputedStyle(paragraph);
        if (style.whiteSpace.startsWith('pre') || style.whiteSpace === 'break-spaces' || style.writingMode !== 'horizontal-tb' ||
            !['start', 'justify'].includes(style.textAlign)) continue;
        paragraphs.push([paragraph, found]);
    }
    // Justification can slightly change a prefix's advance after reflow.
    // Correct the first visible glyph, rather than assuming that every
    // original blank is exactly one em. Reads and writes stay batched.
    for (let pass = 0; pass < 4; pass++) {
        const changes = [];
        for (const [paragraph, range] of paragraphs) {
            const box = paragraph.getClientRects()[0], glyph = range.getClientRects()[0];
            if (!box || !glyph) continue;
            const style = getComputedStyle(paragraph), font = parseFloat(style.fontSize);
            const lineHeight = parseFloat(style.lineHeight) || font * 1.5;
            if (glyph.top >= box.top + parseFloat(style.paddingTop) + lineHeight) continue;
            const origin = box.left + parseFloat(style.paddingLeft) + parseFloat(style.borderLeftWidth);
            const delta = glyph.left - origin - requested * font;
            if (!Number.isFinite(delta) || Math.abs(delta) < 0.05) continue;
            const previous = parseFloat(paragraph.style.getPropertyValue(property)) || 0;
            changes.push([paragraph, (previous + delta).toFixed(3) + 'px']);
        }
        if (!changes.length) break;
        for (const [paragraph, value] of changes) paragraph.style.setProperty(property, value, 'important');
    }
})();
body.getBoundingClientRect();
await new Promise(resolve => setTimeout(resolve, 50));
if (restoreFraction !== null) {
    scrollTo(0, Math.max(document.documentElement.scrollHeight - innerHeight, 0) * restoreFraction);
} else if (anchor && anchor !== body && anchor !== document.documentElement) {
    scrollBy(0, anchor.getBoundingClientRect().top - anchorTop);
} else {
    scrollTo(0, Math.max(document.documentElement.scrollHeight - innerHeight, 0) * oldFraction);
}
await new Promise(resolve => setTimeout(resolve, 20));
return true; })();
if (targetFragment !== null) {
    const target = document.getElementById(targetFragment) || document.getElementsByName(targetFragment)[0];
    if (target) scrollTo(0, target.getBoundingClientRect().top + scrollY);
}
await (async () => { function jingyeAnnotationRange(anchor) {
    try {
        const nodeAt = path => window.jingyePrintNodes?.get(path.join('/')) || path.reduce((node, index) => node?.childNodes[index], document.body);
        const first = nodeAt(anchor.startPath), last = nodeAt(anchor.endPath);
        const range = document.createRange();
        range.setStart(first, Math.max(0, anchor.startOffset - (window.jingyePrintTrims?.get(first) || 0)));
        range.setEnd(last, Math.max(0, anchor.endOffset - (window.jingyePrintTrims?.get(last) || 0)));
        return range.toString() === anchor.text ? range : null;
    } catch (_) { return null; }
}
function jingyeTextIndex() {
    const segments = [];
    let text = '', previousBlock = null;
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    let node, visited = 0;
    while ((node = walker.nextNode())) {
        if (++visited > 100000) throw new Error('Document exceeds searchable node limit');
        const parent = node.parentElement;
        if (!parent || parent.closest('script,style,noscript,template,svg,canvas,[hidden],[data-jingye-search]')) continue;
        const style = getComputedStyle(parent);
        if (style.display === 'none' || style.visibility === 'hidden' || !parent.getClientRects().length) continue;
        const block = parent.closest('p,div,h1,h2,h3,h4,h5,h6,li,pre,td,th,blockquote,section,article') || document.body;
        let value = node.data.replace(/\s+/g, ' ');
        if (!value.trim() && block !== previousBlock) continue;
        if (previousBlock && block !== previousBlock) text += '\n';
        const leading = text.endsWith(' ') && value.startsWith(' ') ? 1 : 0;
        value = value.slice(leading);
        if (!value.length) continue;
        segments.push({node, start: text.length, end: text.length + value.length, leading});
        text += value;
        previousBlock = block;
        if (text.length > 8000000) throw new Error('Document exceeds searchable text limit');
    }
    return {text, segments};
}
function jingyeRawOffset(segment, offset) {
    const raw = segment.node.data;
    let i = 0, count = 0, target = offset + segment.leading;
    while (i < raw.length && count < target) {
        if (/\s/.test(raw[i])) { do { i++; } while (i < raw.length && /\s/.test(raw[i])); }
        else i++;
        count++;
    }
    return i;
}document.querySelectorAll('[data-jingye-search]').forEach(e => e.remove());
let range;
if (typeof annotationAnchor !== 'undefined' && annotationAnchor !== null) {
    range = jingyeAnnotationRange(annotationAnchor);
    if (!range) return null;
} else {
    if (matchStart === null) return null;
    const index = jingyeTextIndex(), end = matchStart + matchLength;
    const first = index.segments.find(s => s.end > matchStart);
    const last = index.segments.find(s => s.end >= end && s.start < end);
    if (!first || !last || matchStart < first.start) return null;
    range = document.createRange();
    range.setStart(first.node, jingyeRawOffset(first, matchStart - first.start));
    range.setEnd(last.node, jingyeRawOffset(last, end - last.start));
}
const rectangles = Array.from(range.getClientRects()).filter(r => r.width > 0 && r.height > 0)
    .map(r => ({left: r.left + scrollX, top: r.top + scrollY, width: r.width, height: r.height}));
if (!rectangles.length) return null;
const overlay = document.createElement('div');
overlay.setAttribute('data-jingye-search', 'true');
overlay.setAttribute('aria-hidden', 'true');
overlay.style.cssText = 'position:absolute!important;left:0!important;top:0!important;width:0!important;height:0!important;pointer-events:none!important;z-index:2147483000!important;';
document.body.appendChild(overlay);
const origin = overlay.getBoundingClientRect();
for (const r of rectangles) {
    const mark = document.createElement('div');
    mark.style.cssText = 'position:absolute!important;pointer-events:none!important;background-color:rgba(255,210,0,.35)!important;';
    mark.style.setProperty('left', (r.left - origin.left - scrollX) + 'px', 'important');
    mark.style.setProperty('top', (r.top - origin.top - scrollY) + 'px', 'important');
    for (const key of ['width','height']) mark.style.setProperty(key, r[key] + 'px', 'important');
    overlay.appendChild(mark);
}
const top = Math.max(0, rectangles[0].top);
if (scrollToMatch) scrollTo(0, top);
return top; })();
await new Promise(resolve => setTimeout(resolve, 20));
const distance = Math.max(document.documentElement.scrollHeight - innerHeight, 0);
return distance > 0 ? Math.min(Math.max(scrollY / distance, 0), 1) : 0;
```
