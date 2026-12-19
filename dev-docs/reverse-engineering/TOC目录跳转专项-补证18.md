# 静页阅读反汇编取证 · TOC 目录跳转专项 补证 18（第 361 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证17.md`（第 355 轮）§三「未证实」U-17-A..U-17-H（8 条）。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）。反汇编：`/tmp/txtr/full.asm`。
> 符号解析：`stubmap.json`（stub VA→mangled）、`r171_fixups.pkl['fix']`（GOT→bind/rebase）。
> 本轮脚本前缀 `r361_`，全部在 `/tmp/txtr/`。本轮**只读**，未改动任何既有文件（含 `进度.md` / `/tmp/vr-tools`）。
> 起始 2026-12-19 22:52（LCL）。

## 一、结论汇总

| # | 项 | 结论 | 级别 |
|---|---|---|---|
| **U-17-A** | `0x100049a6c` 是否真落盘 | **是真落盘**：`0x100049a6c` →（throwing 直调）`0x100017b38` → `Foundation.JSONEncoder.encode(_:)` + **`Foundation.Data.write(to:options:)`**，目标 URL = 传入 URL 的 `.deletingLastPathComponent()` 再 `.appendingPathComponent("readonly-reading-state.json")`，`options = 1 = .atomic`。不走 `NSUserDefaults`/`setObject:forKey:`/SwiftData | 已证实 |
| **U-17-B** | `$sytN+8` 语义 | 符号**定名**：`$s` + `yt`（`type ::= type-list 't'` 配 `empty-list ::= 'y'` ⇒ 空元组 `()`）+ `N`（`global ::= type 'N' // type metadata (address point)`）⇒ **`()` 的 type metadata 符号**；本二进制 371 个 `#0x958` 载入点里凡当「类型元数据」用的**一律 `+8`**（`10005bab8` withAnimation 第 4 参、`10018b794` withMutation x4、swift_task_create futureResultType）。**`+8` 的 stdlib 侧原因不可静态证** | 定名已证实 / `+8` 原因未证实 |
| **U-17-C** | `0x100a07f4e` 完整 demangle | 43 B 逐字节解完（typeref 流：`02`/`01` 符号引用 6 处 + ASCII `y/G/_/AC/AE`），组成类型 5 个全定名（`_ConditionalContent.Storage`、`GeometryReader`、`ModifiedContent`、`ReadOnlyPDFView`、`AccessibilityAttachmentModifier`、`ContinuousEPUBView`），嵌套骨架 = `_ConditionalContent<GeometryReader<ModifiedContent<ReadOnlyPDFView, AccessibilityAttachmentModifier>>, <?sub><ContinuousEPUBView, ?sub>>.Storage`；**两处 substitution 索引 `AC`/`AE` 未定 ⇒ 单行 demangle 文本未定稿** | 骨架强推断 / 完整文本未证实 |
| **U-17-D** | `ScP` 复核 | 维持 `_Concurrency.TaskPriority`：3 stub（`userInitiatedScPvgZ` 47 调用点 / `utilityScPvgZ` 4 / `rawValues5UInt8Vvg` 34）；官方 demangle 文本仍缺 demangler | 已证实（复核） |
| **U-17-E** | `ContextDescriptorKind 0x11/0x12` | **0x11 = Struct，0x12 = Enum**（`Type_First=16` 起：Class=0x10/Struct=0x11/Enum=0x12），依据本地 Swift ABI 头 `swift_ABI/MetadataValues.h` 原文；二进制旁证：`ReadOnlyPDFView`/`ContinuousEPUBView` 描述符 `ctx_info.kind == 17 == 0x11`（Struct） | 已证实 |
| **U-17-F** | onMove switch 归属 | **未做**（时间用尽），只留锚点与做法 | 未证实 |
| **U-17-G** | `w1` bit0 stdlib 语义 | **未做**；本地 swift 源码副本只覆盖 IRGen/元数据布局，不含 SwiftUI `State` 协程 ABI | 未证实 |
| **U-17-H** | 两处清 nil 写入点的调用者 | 两处都**没有 BL/B 直调、也没有数据段指针**，唯一入口是 **partial apply forwarder 尾跳**：`0x1000af19c →(b) 0x10003ae10`、`0x1000ac45c →(b) 0x10004c934`；forwarder 地址分别在 `0x100039b6c`（func `0x100039344`，SwiftUI ViewBuilder）与 `0x10004af28`（func `0x10004a2c8`）用 `adrp+add` 物化。前者闭包对 = `(GeometryProxy)->CGSize` + `(CGSize)->Void`（get 闭包体 `0x10003ade8` 里 `bl 0x100973094 = GeometryProxy.size`）⇒ 几何变化回调；后者经 `bl 0x100973f64 = SwiftUI.View.onChange(of:initial:_:)`（conformance 槽 `0x100b1bea8`，`Bool: Equatable` witness 槽 `0x100b1cba0`）⇒ `onChange(of: Bool)` 的 action | 已证实 |

## 二、逐条证据

### U-17-A　`0x100049a6c` 走到 `Data.write(to:options:)`（真落盘）

**1) 顶层现场（func `0x100049a6c..0x100049dd8`，876 B，`r361_a.txt` 218 行）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `100049a90` | `mov x24, x20` | 入口 `x20` = swiftself ⇒ `x24` = `EbookReaderView` 内联值（与补证17 §闭-4 一致） |
| `100049a94..aa4` | `bl 0x1000260c8`（x0=`0x100b6d5e0`, x1=`0x10097a300`） | `0x1000260c8` = 惰性元数据缓存桩：`if(!*cache) *cache = swift_getTypeByMangledNameInContext2(name,len,0,0)`（内部 `bl 0x100976f40`，见 `r361_name.py` 输出 `$s…swift_getTypeByMangledNameInContext2`） |
| `100049ad0..ad4` | `mov x0,#0 ; bl 0x1009724e8` | `0x1009724e8` = stub **`$s10Foundation3URLVMa`** ⇒ 本函数第一件事是拿 `Foundation.URL` 的类型元数据并 `alloca` 一个 URL（`100049ae0 ldr x8,[x26,#0x40]` 取 size，`100049ac8 sub x21, x9, x8 ; mov sp, x21` 栈分配） |
| `100049b0c` | `bl 0x1000a1a40` | `EbookReaderView` 元数据访问器（补证17 同址） |
| `100049b2c..b34` | `add x20,x24,x20 ; … ; bl 0x1009740e4` | `0x1009740e4` = `$s7SwiftUI5StateV12wrappedValuexvg`（**State getter**） |
| `100049c78..c84` | `sub x20,x29,#0xb0 ; mov x0,x23 ; mov x21,#0 ; bl 0x100017b38` | **★ 关键调用**：`x0`=栈上 URL 缓冲、`x20`=`x29-0xb0`（间接结果缓冲）、**`x21` 出参（swifterror）** |
| `100049c8c` | `cbz x21, 0x100049d3c` | `x21 == 0`（无错误）→ 跳 `0x100049d3c`（**成功路径**）；否则落到 `0x100049c90`（**错误路径**） |
| `100049ccc` | `bl 0x10019c810` | 错误路径里取本地化文案（见下 2)） |
| `100049d1c` | `bl 0x1009740f0` | `0x1009740f0` = `$s7SwiftUI5StateV12wrappedValuexvs`（**State setter**）→ 只写 SwiftUI State（内存） |
| `100049d94` | `bl 0x100030164` | 成功路径里 `d0 = 1.0` 的另一次调用（动画/延时，非 IO） |
| `100049da4` | `blr x27` | 成功路径尾调捕获闭包（`x0=0, w1=1, x20=x21` 上下文）；错误路径 `100049d38 b 0x100049da8` 跳过它 |

> **更正补证17 用词**：补证17 U-17-A 写「做 3 次 `State.wrappedValue.setter`」。实测本函数 3 次是 **getter**（`100049b34` / `100049bdc` / `100049d80` 三条 `bl 0x1009740e4`），**setter 只有 1 次**（`100049d1c bl 0x1009740f0`）。见 §三 C1。

**2) `x21` 是 swifterror 而非「普通返回值」**

`0x100017b38` 首条即 `mov x25, x21`、末尾 `mov x21, x25`，且中间 `cbnz x25, 0x100017c98` 走早退 —— 这是 arm64 上 Swift `swifterror` 约定（错误对象走 `x21`，调用方在 `bl` 前置 0、`bl` 后判 0）。同时 `100049c80 mov x21,#0`（=0xd2800015，已核原始字节）+ `100049c8c cbz x21` 正是「`do { try … } catch { … }`」的最小形态。⇒ **`0x100049c90..0x100049d38` 是 catch 分支**（取本地化文案 → 写 State → 收尾释放），**`0x100049d3c..0x100049da4` 是 try 成功分支**。

**3) `0x100017b38`（func `0x100017b38..0x100017cbc`，388 B）逐条：落盘就在这里面**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `100017b64..b70` | `bl 0x1009724e8` → `ldur x28,[x0,#-8]` | `URL` 元数据 → `x28` = **VWT**（`md[-8]`，与补证17 C4 同口径） |
| `100017b74..b98` | `ldr x8,[x28,#0x40]` … `sub x23,x9,x12 ; mov sp,x23` | `VWT+0x40` = size ⇒ 栈上 alloca 一个 URL（结果 URL 缓冲） |
| `100017bb8..bcc` | `bl 0x100971e34`（`$s10Foundation11JSONEncoderCMa`）→ `ldr w1,[x0,#0x30] ; ldrh w2,[x0,#0x34] ; bl 0x100976ca0 (swift_allocObject)` | 建 `JSONEncoder` 实例（size/align 取自类元数据） |
| `100017bd0` | `bl 0x100971e28`（`$s10Foundation11JSONEncoderCACycfc`） | `JSONEncoder.init()` |
| `100017bd8..bec` | 三段 `ldp q0,q1,[x26,#…]` + `stp` 到 `x29-0xb0/-0x90/-0x70` | 把「被编码值」（`x26` = 入口 `x20` = 捕获上下文，96 B）整块拷到栈 |
| `100017bf0..c08` | `bl 0x10002ab3c` ; `x1 = GOT 0x100b1f2c0` ; `bl 0x100971e1c` | `0x100971e1c` = **`$s10Foundation11JSONEncoderC6encodeyAA4DataVxKSERzlFTj`** = `JSONEncoder.encode<T: Encodable>(_:)` 的协议 witness thunk ⇒ **序列化成 Data** |
| `100017c24..c2c` | `mov x20,x24 ; bl 0x100972434` | `0x100972434` = `$s10Foundation3URLV25deletingLastPathComponentACyF` ⇒ **取所在目录** |
| `100017c30..c50` | `adrp/add x8 = 0x1009aa570`；`orr x1,x8,#0x8000000000000000`；`mov x0,#0x1b ; movk x0,#0xd000,lsl48`；`bl 0x1009723f8` | `0x1009723f8` = `$s10Foundation3URLV22appendingPathComponentyACSSF`；实参指向 `0x1009aa570+0x20 = 0x1009aa590` 的 **`"readonly-reading-state.json"`（27 = 0x1b 字符）** |
| `100017c54..c58` | `ldr x20,[x28,#0x8] ; mov x0,x23 ; mov x1,x19 ; blr x20` | `VWT+0x8` = `valueWitness.destroy`，销毁临时 URL（补证17 C4 同口径） |
| **`100017c64..c78`** | `mov x0,x22 ; mov w1,#0x1 ; mov x2,x27 ; mov x3,x26 ; bl 0x1009725fc` | **★ `0x1009725fc` = `$s10Foundation4DataV5write2to7optionsyAA3URLV_So20NSDataWritingOptionsVtKF` = `Data.write(to:options:)`（throwing）**；`w1 = 1` = `NSDataWritingOptions.atomic` |
| `100017c8c..c94` | `bl 0x1000283d0` | 收尾释放 Data |

**4) 结论（U-17-A）**

```swift
// 0x100049a6c  (swiftself = EbookReaderView)   —— 补证17 已知由 _saveTask 的 0.5 s 防抖任务调用
func saveReadingPosition() {                       // 逻辑等价
    let url = /* 捕获的 URL（函数首件事=取 Foundation.URL 元数据 + alloca） */
    do {
        let enc = JSONEncoder()                    // 100017bd0
        let data = try enc.encode(state)           // 100017bf0..c08（被编码值 = 入口 x20 指向的 96 B 捕获块）
        try data.write(to: url.deletingLastPathComponent()
                              .appendingPathComponent("readonly-reading-state.json"),  // 100017c50
                        options: .atomic)          // 100017c64..c78   ★真落盘
        /* 成功分支 100049d3c..da4：读一个 Bool State，未置位则 100030164(d0=1.0)，再 blr 捕获闭包(0, 1) */
    } catch {                                      // 100049c90..d38
        self.<State> = L("reader.epub.autoScrollSpeed"…)   // 100049ccc → 0x10019c810
        /* 100049d1c State setter；随后 swift_errorRelease(100049d20) 并跳结语 */
    }
}
```

- **落盘判定：落到文件**，文件名 `readonly-reading-state.json`，写在传入 URL 的**父目录**，`options = .atomic`。**没有** `NSUserDefaults`（无 `objc_msgSend` 到 `setObject:forKey:`）、**没有** SwiftData/CoreData `save`（本函数及 `0x100017b38` 全部 `bl` 目标已逐条命名，无 `objc_msgSend`、无 `NSManagedObjectContext`）。
- `0x100049ccc` 的 6 参现场（补证17 列为待解）：实为 `0x10019c810(x0,x1 = 中文串, x2,x3 = 英文串, x4,x5 = (0,0))`，**第 3 个参数是空串**，不是 4 个独立整型参数。函数体 `10019c8b8/10019c8ec` 两次 `bl 0x100972b48 = $s11Observation0A9RegistrarV6access_7keyPathyx_s03KeyE0Cyxq_GtAA10ObservableRzr0_lF`（`@Observable` 属性访问登记）、`10019c86c/10019c8c8` 两次 `bl 0x100976e98 = swift_getKeyPath`、`10019c91c..c928` 把当前语言与 **`"zh-Hans"`**（`mov x27,#0x687a / movk #0x482d,lsl16 / movk #0x6e61,lsl32 / movk #0x73,lsl48` = 字节 `7a 68 2d 48 61 6e 73 00`）比较、`10019ca4c..ca58` 把 **`"Localizable"`**（`0x6163696c61636f4c` → `"Localiza"` + `"ble"`/0xEB，11 字符）桥接成 `NSString`、`10019ca78 bl objc_msgSend`（`x1` 取自 rebase 槽 `0x100b64ee8`）、`10019ca9c bl 0x10097496c`（`String._unconditionallyBridgeFromObjectiveC`）。⇒ **`0x10019c810` 是工程自研的「本地化取词 + 语言切换可观察」助手**（全二进制 451 个 `bl` 调用点，`r352_bl.py 0x10019c810`），**不是**任何持久化 API。
  - 中文参数指向 `0x1009b29b0+0x20 = 0x1009b29d0` = **`您的位置保存失败，请检查设备存储空间。`**（48 B / 16 字）；英文参数指向 `0x1009b29f0+0x20 = 0x1009b2a10` = **`Unable to save reading position. Check available device storage.`**（64 字符，与 `x0` 低 16 位 `0x40` 完全吻合）。
- **0x100049a6c 的 9 个调用点**（`r352_bl.py 0x100049a6c`）：`0x100035cac`(f `0x100035a90`)、`0x100037208`(f `0x100036d50`)、`0x1000440c4`(f `0x100043d44`)、`0x10004c478`(f `0x10004c180`)、`0x10004cf10`(f `0x10004cae8`)、`0x10004f4fc`(f `0x10004f4a4`)、`0x100050ffc`(f `0x100050fdc`)、`0x100054958`(f `0x100054598`)、**`0x10005b864`(f `0x10005b83c` = `_saveTask` 0.5 s 防抖任务的业务调用点，补证17 §闭-4)**。⇒ 它是一个「立即保存」入口，被 8 处同步流程 + 1 处防抖任务共用。

---

### U-17-E　`ContextDescriptorKind` 0x11 / 0x12 = Struct / Enum

依据：本地 Swift ABI 头副本 `/tmp/txtr/r267_MetadataValues.h`（同内容亦见 `r235_MetadataValues.h`）第 1995–2025 行原文：

```cpp
enum class ContextDescriptorKind : uint8_t {
  Module = 0, Extension = 1, Anonymous = 2, Protocol = 3, OpaqueType = 4,
  Type_First = 16,          // 0x10
  Class  = Type_First,      // 0x10
  Struct = Type_First + 1,  // 0x11
  Enum   = Type_First + 2,  // 0x12
  Type_Last = 31,
};
```
且 `ContextDescriptorFlags::getKind()` = `ContextDescriptorKind(Value & 0x1Fu)`（同文件 2053–2055 行）⇒ **描述符首 32 位字（flags）的低 5 位就是 kind**。
- **0x11 = `Struct`（结构体类型族）**，**0x12 = `Enum`（枚举类型族）**；0x10 = `Class`。
- 定论：`0x11`/`0x12` 属「类型族」（`Type_First..Type_Last` = 0x10..0x1F 区间）。

---

### U-17-H　两处清 nil 写入点的调用者

**1) 两处写入点函数既无 `bl`/`b` 直调，也无数据段指针**

| 查询 | 结果 |
|---|---|
| `r352_bl.py 0x10003ae10`（只扫 `bl`） | hits = 0 |
| `r352_bl.py 0x10004c934`（只扫 `bl`） | hits = 0 |
| `r343_scanptr.py 0x10003ae10` / `0x10004c934`（8B 对齐 chained-fixup 低 36 位） | hits = 0 / 0 |
| `r310_findptr.py 0x10003ae10 0x10004c934`（rel32 / abs64 / fix-rebase 三路） | 全空 |
| **`r315_xref.py 0x10003ae10 0x10004c934`（含 `b` imm26 与 adrp+add）** | **2 命中**（下表） |

| `b` 站点 | 目标 | 所在函数 | 原文 |
|---|---|---|---|
| `0x1000af1d4` | `0x10003ae10` | `0x1000af19c`（84 B） | `b 0x10003ae10` |
| `0x1000ac4a4` | `0x10004c934` | `0x1000ac45c`（76 B） | `b 0x10004c934` |

⇒ 两处写入点的**唯一入口是 partial apply forwarder 的尾跳**（`r352_bl.py` 不加 `--b` 会漏，本轮已用 `r315_xref.py` 补上）。

**2) 两个 forwarder 的构造（自身就是「partial apply forwarder for closure #N」模板）**

`0x1000af19c`（→`0x10003ae10`）：
```
1000af1ac  mov x0,#0 ; bl 0x1000a1a40          ; EbookReaderView 元数据
1000af1b4  ldur x8,[x0,#-8] ; ldrb w8,[x8,#0x50]
1000af1bc  add x9,x8,#0x10 ; bic x8,x9,x8 ; add x1,x20,x8   ; x1 = ctx(x20) + inline 值偏移
1000af1c8  mov x0,x19                                        ; x0 = 闭包实参（首参）
1000af1d4  b 0x10003ae10
```
`0x1000ac45c`（→`0x10004c934`）：
```
1000ac46c..470  mov x19,x1 ; mov x21,x0
1000ac478  bl 0x1000a1a40 ; same inline-offset 计算 ; add x2,x20,x8   ; x2 = swiftself 内联值地址
1000ac490  mov x0,x21 ; mov x1,x19
1000ac4a4  b 0x10004c934
```
⇒ 两者都是「**把捕获的 self 内联值地址补成 swiftself 第 3/第 2 参**」的 partial-apply 转发器（`ldrb w8,[md,#0x50]` + `bic` 是 SwiftUI `View` 内联值偏移的标准算法）。

**3) forwarder 地址的物化点（= 真正「谁在调」）**

| 物化点 | `adrp+add` 结果 | 所在函数 | 上下文 |
|---|---|---|---|
| `0x100039b6c` | `add x9,x9,#0x19c` → `0x1000af19c` | **`0x100039344`**（`0x100039344..0x10003ade8`，6.8 KB，SwiftUI ViewBuilder body） | `100039b50..b70`：`ldr x8,[x19,#0xb8]; ldrsw x8,[x8,#0x24]; add x8,x26,x8; stp x9(0x10003ade8),xzr,[x8]; stp x9(0x1000af19c),x21,[x8,#0x10]` ⇒ 写入一对 **（get 闭包, set 闭包）共 32 B** 的 `Binding` 形态槽 |
| `0x10004af28` | `add x2,x2,#0x45c` → `0x1000ac45c` | **`0x10004a2c8`**（`0x10004a2c8..0x10004b984`） | `10004af24..af54`：`x2 = 0x1000ac45c`、`x5 = 0x100b26478`、`x7 = 另一个闭包`、`bl 0x100973f64` |

**4) 两个调用者的语义（已证实）**

- **`0x10004c934` 的调用者 = `SwiftUI.View.onChange(of:initial:_:)` 的 action 闭包**：
  - `10004af54 bl 0x100973f64` = stub **`$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lF`** = `View.onChange(of:initial:_:)`；
  - 同一现场 `x1 = GOT 0x100b1bea8` = `('bind',1625,'_$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lFQOMQ')`（该 API 的 opaque conformance）、`x3 = GOT 0x100b1cba0` = `('bind',2040,'_$sSbSQsWP')`（**`Bool: Equatable` witness 表**）⇒ `of:` 的新旧值类型是 **`Bool`**。
  - 闭包体 `0x10004c934` 自身：`10004c94c bl 0x10002d448`（`_searchReturnWindow` 类 `_modify` 协程的 `yield` 缓冲）→ `ldr x8,[x1,#0x28]; cbz x8,0x10004c98c` → 命中则 `stp xzr,xzr,[x1,#0x8] ; str xzr,[x1,#0x18] ; mov w8,#1 ; strb w8,[x1,#0x20]` = **把该引用字写成 nil**；随后 `10004c96c ldr x0,[0x100b1d970]` + `bl 0x10019f6a0` 重算 `[x20,#0x28]`；最后 `10004c990 mov w1,#0 ; blr x19`。
  - ⇒ 语义：**某个 `Bool` 属性一变（onChange），就把 `_searchReturnWindow` 盒子的高亮/命中字段清成 nil 并重算窗口**（TOC 跳转后高亮清除路径的调用者确认）。
- **`0x10003ae10` 的调用者 = 「几何变化」闭包对（`GeometryProxy` → `CGSize`）的 set 半**：
  - get 半 `0x10003ade8`（紧邻 `0x10003ae10` 之前、被 `100039b5c` 用 `adrp/add 0x10003a000+0xde8` 物化）只有 3 条有效指令：`mov x20,x0 ; bl 0x100973094 ; stp d0,d1,[x19]`，而 `0x100973094` = stub **`$s7SwiftUI13GeometryProxyV4sizeSo6CGSizeVvg`** = `GeometryProxy.size`（返回 `CGSize`，两个 Double）。
  - set 半 `0x10003ae10` 头两条即 `ldp d8,d9,[x0]`（收 `CGSize` 两个 Double）→ `bl 0x1000a1a40`（`EbookReaderView` 元数据）→ `ldrsw x8,[x0,#0xb0]` 取字段偏移 → `bl 0x1009740e4 (State.wrappedValue.getter)` 读两个 `State<Double>` 与 `d8,d9` 比较，任一不等才写（补证17 §闭-3 的 4 号位）。
  - 所在函数 `0x100039344` 的调用率最高的 SwiftUI API（`r361_fncalls.py`）：`_FlexFrameLayout.init`（`100039a7c`/`10003ac00`）、`accessibilityHidden`（`100039f1c`/`10003a9f4`）、`accessibilityIdentifier`（`10003a5cc`/`10003ac90`）、`onTapGesture(count:perform:)`（`10003a55c`）、`Color.clear/black/opacity`、`Alignment.center`、`SafeAreaRegions.all`、`Edge.Set.all`。
  - ⇒ 语义：**某个响应式布局里用「(GeometryProxy)->CGSize + (CGSize)->Void」闭包对监听尺寸变化；尺寸一变就把 `_searchReturnWindow` 那份盒子的引用字段清 nil**（与 `0x10004c934` 是同一「清 nil」动作的两个不同触发源：`onChange(of: Bool)` 与几何变化）。**注**：这个闭包对最终交给哪个 SwiftUI API（`onGeometryChange(for:of:action:)` 等）在 `0x100039344` 内没有 `bl onGeometryChange`，其消费者在**外层**（`0x100039344` 的唯一调用者 `0x100038ea8`，func `0x100038e10`）——列为待验证 U-18-A。

---

### U-17-B　`_$sytN` 与 `+8`（原 U-16-B）

**1) 符号定名（本轮新增，已证实）**
- GOT 槽 `0x100b1d958` = `('bind',2479,'_$sytN')`（`r171_fixups.pkl`；`r358_binds.json` 同）。
- 按 `r321_mangling.rst` 句法拆：`$s` = Swift 模块；`yt` = **`type ::= type-list 't'`（第 847 行）配 `empty-list ::= 'y'`（第 886 行）⇒ 空 type-list 的元组 = `()`**；尾 `N` = **`global ::= type 'N'`（第 142 行，注释原文「type metadata (address point)」）**。
- ⇒ **`_$sytN` = 空元组类型 `()` 的 type metadata 符号（address point）**。这是对补证16/17「`$sytN` 是 `()` 元数据」的**句法级确认**（此前只有「`Task<(),Never>` 三件套并列」的旁证）。

**2) 两个站点（本轮核到，已证实「恒 +8」）**

| 站点 | 原文 | 用途 |
|---|---|---|
| `10005baa8..bab8` | `adrp x8,0x100b1d000 ; ldr x8,[x8,#0x958]` → `add x3, x8, #0x8` → `bl 0x10097310c`（**`$s7SwiftUI13withAnimationyxAA0D0VSg_xyKXEtKlF`**） | `withAnimation(.easeOut(duration:1.15), body)` 的**第 4 参**（`x0`=Animation `10005ba90 bl 0x10097439c`；`x1`=闭包 fn `0x1000af024`；`x2`=`x19`=`swift_allocObject(0x20)` 的上下文，`[x19,#0x10]`=捕获值 `x23=[x22,#0x10]`）⇒ 泛型 `Result` 的类型元数据槽 = `Void`（无返回值闭包） |
| `10018b780..794`（补证2 已录） | `ldr x8,[0x100b1d958]` → `add x4, x8, #0x8` → `bl withMutation` | Observation `withMutation` 的泛型实参槽 |

全文件扫 `#0x958` 载入点 371 处（含同页其它 GOT 槽），命中点凡用于**泛型实参/结果类型**的，均见下一条指令 `add xN, x8, #0x8`（如 `10005bab8`、`100043134`、`100057a1c`、`100035cf4`、`100056e94` …）。

**3) 结论与保留**
- **已证实**：`_$sytN` 的句法 = `()` 的 type metadata 符号（address point）；本二进制里凡把它当「类型元数据」用时**一律 `+8`**（`withAnimation` 泛型实参、`withMutation` 泛型实参、`swift_task_create` 的 `futureResultType` 三处一致）。
- **未证实（本二进制不可静态证）**：**`+8` 的 stdlib 侧原因**——即 libswiftCore 里 `_$sytN` 符号处到底放了什么（是否前 8 字节是元数据描述符/相对指针，address point 实为 `+8`）。要证只能读 macOS 的 `dyld_shared_cache` 里 libswiftCore 的 `_$sytN` 字节，或 `xcrun swift-demangle --print-...`/Swift 源码 `stdlib/public/core/Tuple.swift`+ABI JSON。**保留为 U-18-B**。

---

### U-17-C　`0x10097ccd0` → `0x100a07f4e`（43 B）逐字节解

**1) 先更正理解**：这 43 B **不是 mangled 名字符串**，而是 **Swift symbolic-reference 混合的 typeref 字节流**（`0x01`=直接相对引用到描述符、`0x02`=间接引用到 GOT 槽，各跟 4 B rel32，基准 = 该 rel32 字段自身地址；其余字节是 mangled 名的 ASCII 片段）。

**2) 逐字节（`r342_ty.py 0x100a07f4e`，本轮复跑 + 补 GOT 名）**

| 偏移 | 字节 | 解释（目标名来自 `r358_binds.json` / `r228_typeref.ctx_info`） |
|---|---|---|
| `0x100a07f4e` | `02 51 34 11 00` | SR2 rel=0x113451，`0x100a07f4f+0x113451 = 0x100b1b3a0` = `_$s7SwiftUI19_ConditionalContentV7StorageOMn` ⇒ **`SwiftUI._ConditionalContent.Storage`** |
| `0x100a07f53` | `79` | `'y'` = `bound-generic-args` 起始（第 771/773 行） |
| `0x100a07f54` | `02 13 2e 11 00` | SR2 rel=0x112e13，`0x100a07f55+0x112e13 = 0x100b1ad68` = `_$s7SwiftUI14GeometryReaderVMn` ⇒ **`SwiftUI.GeometryReader`** |
| `0x100a07f59` | `79` | `'y'` |
| `0x100a07f5a` | `02 7d 2f 11 00` | SR2 rel=0x112f7d，`0x100a07f5b+0x112f7d = 0x100b1aed8` = `_$s7SwiftUI15ModifiedContentVMn` ⇒ **`SwiftUI.ModifiedContent`** |
| `0x100a07f5f` | `79` | `'y'` |
| `0x100a07f60` | `01 d3 fe fc ff` | SR1 rel=−0x3012d，`0x100a07f61−0x3012d = 0x1009d7e34` = **`txt_reader.ReadOnlyPDFView`**（`ctx_info`: kind=17=Struct、name=ReadOnlyPDFView，见 U-17-E） |
| `0x100a07f65` | `02 9a 38 11 00` | SR2 rel=0x11389a，`0x100a07f66+0x11389a = 0x100b1b800` = `_$s7SwiftUI31AccessibilityAttachmentModifierVMn` ⇒ **`SwiftUI.AccessibilityAttachmentModifier`** |
| `0x100a07f6a` | `47 47` | `'G' 'G'`（两次 bound-generic 收尾） |
| `0x100a07f6c` | `41 43` | `'A' 'C'` = substitution 索引（第 1306/1307 行 `substitution ::= 'A' INDEX`）**未定** |
| `0x100a07f6e` | `79` | `'y'` |
| `0x100a07f6f` | `01 e8 fc fc ff` | SR1 rel=−0x30318，`0x100a07f70−0x30318 = 0x1009d7c58` = **`txt_reader.ContinuousEPUBView`**（kind=17=Struct） |
| `0x100a07f74` | `41 45` | `'A' 'E'` = substitution 索引 **未定** |
| `0x100a07f76` | `47 5f 47` | `'G' '_' 'G'`：`'_'`=bound-generic-args 的「嵌套层分隔符」（**外层 `_ConditionalContent` 的参数表 → 内层 `Storage` 的空参数表**），末 `G` 收尾 |

**3) 还原出的类型骨架（强推断；两处 substitution 索引未定）**

```swift
SwiftUI._ConditionalContent<
    SwiftUI.GeometryReader<
        SwiftUI.ModifiedContent<txt_reader.ReadOnlyPDFView,
                                SwiftUI.AccessibilityAttachmentModifier>>,
    <?sub>          <SwiftUI.ContinuousEPUBView, ?sub>          // 两个 'A?' substitution 索引未定
>.Storage
```
- 依据：`'y' ... 'G'` 三层嵌套（`ModifiedContent` 的 `y` 被前两个 `G` 依次收：先收 `ModifiedContent<ReadOnlyPDFView, AccessibilityAttachmentModifier>`，再收 `GeometryReader<…>`）；末段 `y <ContinuousEPUBView> A E G` + `_` + `G` 正好对应 grammar 注释「one type-list per nesting level of type」：第 1 层 = `_ConditionalContent` 的两个实参，第 2 层 = `Storage` 自身（空）。
- **未能定稿的部分**：`'A' 'C'`（substitution index）与 `'A' 'E'` 指向哪两个已出现类型；按 Swift substitution 计数规则需完整 demangler 的 substitution 表（本地无 demangler）。⇒ **完整单行 demangle 文本仍未证实（U-18-C）**；但「5 个组成类型 + 嵌套骨架」已闭合到 `0x100a07f4e` 每一个字节。
- 附：紧邻的下一条 typeref 流起点 = `0x100a07f7a`（`02 3d 34 11 00` → `0x100a07f7b+0x11343d = 0x100b1b3b8` = `_$s7SwiftUI19_ConditionalContentVMn`），说明 355 §四 把 `0x10097ccd0` 的第二个 `{rel32,len}` 读成 `0x100a07f72 / 42 B` 与字节流对不上（真实起点 `0x100a07f7a`）⇒ 记入 §三 C2。

---

### U-17-D　`ScP`（`_Concurrency.TaskPriority`）复核

- stub 表 3 条：`0x100975068 $sScP13userInitiatedScPvgZ`、`0x100975074 $sScP7utilityScPvgZ`、`0x100975080 $sScP8rawValues5UInt8Vvg`（`stubmap.json`）。
- 调用点数（`r352_bl.py`）：`userInitiated` **47** 处（如 `0x100045c40` in `0x100045968`、`0x100046848` in `0x100046510`、`0x10005f3ac` in `0x10005f1cc`）；`utility` **4** 处（`0x100103b14`/`0x10012b8a0`/`0x10012c02c`/`0x100387074`）；`rawValue(s5UInt8V)` **34** 处（`0x100058350`/`0x1000585b0`/`0x10005ae80`/`0x10005b0b4` …）。
- 结论：维持补证15 §U-2「`ScP` = `_Concurrency.TaskPriority`」；三符号的 `vgZ` 尾（`v`=getter、`g`=global、`Z`=static）与「静态属性/实例 getter」齐备。**官方 demangle 文本仍缺 demangler**（留 U-18-D）。

---

### U-17-F　onMove 的 switch 归属 —— **未证实（本轮未做）**

时间用尽，未下钻。已有可接的锚点：`ContinuousEPUBView.onMove` = 字段 12，类型 `(EbookLocation) -> Void`（补证17 §闭-2），next 步建议：`r320_typeref.py 0x1009d7c58` 拿字段 12 的 typeref → 找对应闭包体 → 在闭包体内找 `mov w?, #imm` + 跳表（`adrp+add` 到 `__TEXT,__const` 表 + `ldrsw` + `add` + `br`）模式，再用 `r361_name.py` 把跳表每格目标所属函数名打印出来比对 `EbookLocation`（5 字段，补证15 §U-1）。

### U-17-G　`w1` bit0 的 stdlib 语义 —— **未证实（本轮未做）**

本二进制侧结论不变（补证17 §闭-3：`w1` 恒 0、`tbz` 分支静态不执行）。stdlib 侧解释需要 libswiftCore 的 `State._modify`/`_searchReturnWindow` 生成器源码或 `dyld_shared_cache` 反汇编，本地 swift 源码副本（`swift_Metadata.cpp`/`MetadataValues.h`/`GenMeta.cpp`/`GenClass.cpp`/`r292_GenStruct.cpp`）只覆盖 IRGen/元数据布局，不含 SwiftUI 的 `State` 协程 ABI ⇒ 标「静态等价于 w1=0 路径」，原因留待 U-18-G。

---

## 三、更正前轮

| # | 原结论（位置） | 新证据 | 改判 |
|---|---|---|---|
| **C1** | 补证17 §三 U-17-A：「`0x100049a6c` … 做 **3 次 `State.wrappedValue.setter`**」 | `r361_a.txt` 全函数 218 行：`bl 0x1009740e4`（getter）出现 3 次（`100049b34`/`100049bdc`/`100049d80`），`bl 0x1009740f0`（setter）**只 1 次**（`100049d1c`，错误分支里写本地化错误文案） | 应为「3 次 State **getter** + 1 次 State **setter**」 |
| **C2** | 补证17 §四：「记录 `0x10097ccd0` → 两条 `{rel32,len}` 记录 → 串 `0x100a07f4e`（43 B）/ `0x100a07f72`（42 B）」 | 字节级复核：`0x100a07f4e` 起 43 B 确实止于 `0x100a07f79`（末 5 B = ASCII `AEG_G`，`0x100a07f4e+0x2b` ✓）；但**第二条流的真实起点是 `0x100a07f7a`**（`02 3d 34 11 00` → `_ConditionalContent` GOT 0x100b1b3b8），记录的 `0x100a07f72 / len=42` 与之重叠 7 B，不能按「两串并排」理解 | 记法改为「`0x100a07f4e`(43 B) 一条 typeref 流；下一条流自 `0x100a07f7a` 起」；`0x10097ccd0` 的 8 B 字段语义待重解（U-18-C） |
| **C3** | 补证17 §三 U-17-A：「`100049ccc` 的 6 参现场（`0x1000000000000039` / `0x1000000000000040` 高位标记）需先解参数 ABI」 | 现场：`x0=0x1000000000000039`（低 16 位 0x39）、`x1=0x800000001009b29b0`、`x2=0xd000000000000040`、`x3=0x800000001009b29f0`、`x4=x5=0` → 被调 `0x10019c810` 把 `(x4,x5)` 与 `(x2,x3)` 二选一后 `String._bridgeToObjectiveC`、结果 `String._unconditionallyBridgeFromObjectiveC` 返回 `(x0,x1)` ⇒ 实参是 **3 个「类 String 对」（2 寄存器/个）**，不是 6 个独立整型 | 6 参现场解释为 `0x10019c810(key_zh, key_en, "")` 三串；`0x1009b29b0+0x20`/`0x1009b29f0+0x20` = 两串字符数据起点（`"readonly-reading-state.json"` 那处 `0x1009aa570+0x20`/len `0x1b` 完全吻合 = 宽度口径） |
| **C4** | 补证17 §三 U-17-H 判据：「对 `0x10003ae10`/`0x10004c934` 跑 `r352_bl.py`（本轮未做）」 | `r352_bl.py`（仅 `bl`）确实 hits=0；但 `r315_xref.py`（含 `b` imm26）给出 `0x1000af1d4 b 0x10003ae10`、`0x1000ac4a4 b 0x10004c934` | 「无调用者」是**扫描口径**问题：两处均由 partial-apply-forwarder 尾跳到达 |

---

## 四、未证实（逐条）

| # | 项 | 现状 | 判据 / 下一步 |
|---|---|---|---|
| **U-18-A** | 闭包对 `(GeometryProxy)->CGSize` + `(CGSize)->Void`（`0x100039b5c..b70` 物化）最终交给哪个 SwiftUI API | `0x100039344` 内 `bl` 目标已全列（`r361_c1.txt` 191 行），**无** `onGeometryChange`；该函数唯一调用者 `0x100038ea8`（func `0x100038e10`） | dump `0x100038e10` 的 `bl` 清单找 `onGeometryChange(for:of:action:)` / `GeometryReader` 消费者 |
| **U-18-B** | `_$sytN + 8` 的 stdlib 侧原因（为何 address point 要 +8） | 已证「符号 = `()` type metadata（grammar `type 'N'`）」且本二进制凡用必 `+8` | 需 macOS `dyld_shared_cache` libswiftCore 的 `_$sytN` 原始字节 |
| **U-18-C** | `0x100a07f4e` 的**完整单行 demangle**（两个 substitution index `AC`/`AE`）+ `0x10097ccd0` 字段语义 | 5 个组成类型 + 3 层嵌套骨架已定；`AC`/`AE` 需 substitution 表 | 用 `xcrun swift-demangle` 跑还原后的名字，或按 `r321_mangling.rst` 的 substitution 计数规则手推（第 1306/1307 行） |
| **U-18-D** | `ScP` 官方 demangle 文本（`Swift.TaskPriority`） | 3 stub 名 + 调用点数已复核 | 同 U-18-C，需 demangler（低价值） |
| **U-18-E** | 0x100049a6c 捕获块 96 B 的字段归属（哪个 `State`/`URL` 落在 `0x58`/`0x18`/`0x9c` 槽） | `ldrsw x8,[x25,#0x58]`（`x25`=`0x1000a1a40` 元数据）等 3 处字段偏移已见 | `r320_typeref.py` 对 `0x1000a1a40` 对应的 record 跑字段名 |
| **U-18-F** | U-17-F onMove switch 归属 | 未做 | 见 §二 U-17-F |
| **U-18-G** | U-17-G `w1` bit0 stdlib 语义 | 未做 | 见 §二 U-17-G |
| **U-18-H** | `0x100049ccc` 三个「类 String 对」的 `count` 字段口径（中文串 `0x39`=57 对 48 字节/16 字；英文串 `0x40`=64 = strlen ✓；`0x1b`=27 = strlen ✓） | 3 例对上 2 例，中文串不吻合 | 需确认是否另有「计数含 padding/按 UTF-16 计」规则；建议在 binary 里找同一中文串的其它引用点比对 count |

---

## 五、本轮新脚本清单（全部在 `/tmp/txtr/`）

| 文件 | 作用 |
|---|---|
| `r361_name.py` | 地址 → 名字解析器：`stubmap.json`（stub VA→mangled）+ `r358_binds.json`（GOT→导入名）+ `r176_fstarts.json` 报函数区间；一行一条 |
| `r361_fncalls.py` | `<lo> <hi>` 区间内全部 `bl`/`b` 目标 + 符号名（rg 页前缀过滤，`q[1]`=mnemonic / `q[2]`=operands 的正确切法） |
| `r361_a.txt` | `0x100049a6c..0x100049dd8` dump（218 行，U-17-A 主证据） |
| `r361_c1.txt` | func `0x100039344` 的 `bl/b` 全清单（191 行，U-17-H 证据） |

```bash
# U-17-A
python3 /tmp/txtr/r326_dump.py 0x100049a6c 0x100049dd8 > /tmp/txtr/r361_a.txt
python3 /tmp/txtr/r361_name.py 0x1009724e8 0x100971e34 0x100971e28 0x100971e1c 0x100972434 0x1009723f8 0x1009725fc
python3 /tmp/txtr/r326_dump.py 0x100017b38 0x100017cbc
python3 /tmp/txtr/r352_bl.py 0x100049a6c          # 9 个调用点
python3 /tmp/txtr/r352_bl.py 0x10019c810          # 451 个调用点（本地化助手）
python3 -c "B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read();
o=0x1009b29b0-0x100000000;print(B[o:o+0xc0])"
# U-17-H
python3 /tmp/txtr/r315_xref.py 0x10003ae10 0x10004c934     # 2 个 b 站点
python3 /tmp/txtr/r315_xref.py 0x1000ac45c 0x1000af19c     # forwarder 的 adrp+add 物化点
python3 /tmp/txtr/r352_bl.py 0x100039344                   # 唯一调用者 0x100038ea8
python3 /tmp/txtr/r361_fncalls.py 0x100039344 0x10003ade8 > /tmp/txtr/r361_c1.txt
# U-17-C
python3 -c "
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read()
base=0x10097ccd0;o=base-0x100000000
for i in range(2):
    rel,ln=struct.unpack_from('<iI',B,o+8*i);print(hex(base+rel),ln,B[base+rel-0x100000000:base+rel-0x100000000+ln].hex(' '))"
python3 /tmp/txtr/r342_ty.py 0x100a07f4e 0x100a07f7a
# U-17-D
python3 /tmp/txtr/r352_bl.py 0x100975068   # 47
python3 /tmp/txtr/r352_bl.py 0x100975074   # 4
python3 /tmp/txtr/r352_bl.py 0x100975080   # 34
```

## 六、下轮可接残线

1. **U-18-A**：`0x100038e10` 的 `bl` 清单（`r361_fncalls.py 0x100038e10 0x100039344`）→ 定 `onGeometryChange` 这一路；这是「清 nil」两个触发源中唯一还差「谁登记了回调」的一环。
2. **U-18-E**：`0x100049a6c` 捕获块 96 B 的字段名（`0x1000a1a40` 的 record）→ 把 `[x25,#0x58]/[#0x18]/[#0x9c]` 三个槽换成属性名，就能给出 `saveReadingPosition()` 读写的确切 State 列表。
3. **`0x100017b38` 的被编码值**：`[x26..+0x60]` 96 B 拷栈后交给 `JSONEncoder.encode`（`x2 = bl 0x10002ab3c` 的返回值，**`0x10002ab3c` 语义本轮未验证**，按 IRGen 惯例疑为元数据/一致性访问器）；dump `0x10002ab3c` 可定「`readonly-reading-state.json` 的顶层结构」（JSON key 名可据此枚举，对「阅读位置恢复」主线的字段级对齐价值最高）。
4. **U-18-C**：`0x10097ccd0` 8 B 字段语义（两条 rel32+len 与真实流起点错位），需重看 `0x10097cc00..0x10097cd00` 全貌。
5. **U-18-F / U-18-G**：见 §二。
