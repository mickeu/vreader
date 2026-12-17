# PDF 与 Markdown 补证 20：`SwiftUI.State<Value>` 的 `_location` 定案 + `EbookReaderView` 70 字段字节偏移表（第 195 轮）

> 轮次：195。素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，基址 0x100000000，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信）、`/tmp/txtr/r185_lib.py`（二分索引读 asm）、`/tmp/txtr/stubmap.json`、`/tmp/txtr/r171_fixups.pkl`、`/tmp/txtr/r185_fields.txt`。
> 上游：`PDF与Markdown-补证19.md`（§2.3 70 字段名、§2.4 第 47 号字段类型、§2.7/2.8 第 7 字争议、§5 建议）。
> 本轮两件主攻：(1) 判定 `SwiftUI.State<Value>` 是否含 8 B 类字段 `_location`（假说 A `{_value}` vs B `{_value, _location}`）；(2) 算 `EbookReaderView` 70 个字段字节偏移。

## 0. 结论速览

1. **【定案 · 假说 B 成立】`SwiftUI.State<Value>` 在本 SDK 是两成员结构：`_value: Value` 在 +0，`_location: AnyLocation<Value>` 的 8 B 类引用在 `alignUp(size(Value), 8)`，整个 `State<Value>` 尺寸 = `alignUp(size(Value),8) + 8`。** 判决证据（两条独立代码路径，各三条字段）：
   - 析构侧（`0x1000ac6b0` 闭包上下文析构）：第 19 号字段 `_showMarks`（`State<Bool>`，槽 `[x21,#0x5c]`）→ `ldr x0,[x8,#0x8]; bl 0x100977030 (swift_release)`；第 42 号 `_selectionSearchQuery`（`State<String>`）→ `+0x8` bridge 释放（String 本体）+ `+0x10` `swift_release`；第 13 号 `_selectedCatalogID`（`State<Int?>`）→ `+0x10` 释放。
   - 拷贝侧（`0x1000a54f0`，EbookReaderView 的 assignWithCopy 见证）：第 19 号 `_showMarks` 块 `ldrb w10,[x8]`（Bool）+ `ldr x0,[x8,#0x8]` 后 `swift_retain`；第 42 号 `+0x8` bridge retain + `+0x10` retain；第 47 号 `+0x28` bridge retain + `+0x30` retain。
   ⇒ 假说 A（`State<Value>` 只有 `_value`，无类引用）被**直接否证**：`State<Bool>` 里就有一枚被 `swift_retain/swift_release` 的 8 B 类指针。

2. **【更正 · 关键】第 47 号 `_searchReturnWindow` 的实参是 `ReaderSearchReturnWindow`（48 B），不是 `ReaderSearchReturnWindow?`**：`_location` 落在 `+0x30`（=48）⇒ `alignUp(size(Value),8)=48` ⇒ `size(Value)=48=R`。字段整宽 56 B（捕获块 7 字、拷贝块止于 `+0x30` 的 retain、析构块止于 `+0x30` 的 release）。**补证 19 §2.4 的 `State<ReaderSearchReturnWindow?>` 应改为 `State<ReaderSearchReturnWindow>`**；`0x100a5d460` 记录末尾的 `Sg` 归属列为未证实（§3）。

3. **【更正】70 个字段里并非全是 `State<…>`**：实测类型字（解 `02`-记录的目标 fixup）给出 #1 `_settings`=`SwiftUI.Binding<ReaderSettings>`、#9 `_dismiss`/`#10`_scenePhase`=`SwiftUI.Environment<…>`、#62 `_autoInterval`=`SwiftUI.AppStorage<Int>`、#63 `_autoScrollSpeed`=`SwiftUI.AppStorage<Double>`、#7 `initialSearchTarget`=`EbookSearchTarget?`（本地 struct）。补证 19 §2.3 把这些一并记作 `State<…>` 的部分应作废。

4. **70 字段字节偏移表见 §4，总 size = `0xa48`（2632 B，stride 0xa48）**。每字段的 size 不是靠猜类型，而是**直接量出来的**：`0x1000a54f0` 是 EbookReaderView 的逐字段赋值见证函数，每个字段一段内联 `ld/st`，段内最大 `偏移+宽度` 就是该字段宽度（§4.1 有可复算方法）。

## 1. 方法（可复算）

- 函数边界：`r176_fstarts.json`（30460 条 int），`fstart(a)=st[bisect_right(st,a)-1]`，`fend(a)=st[bisect_right(st,a)]`。
- 反汇编读法：`r185_lib.asm_range(lo,hi)`；行格式 `ADDR:` + 空格 + TAB + `MNEMONIC` + TAB + `OPERANDS`。
- 字段偏移槽约定（补证 19 已实证，本轮再次复核）：`metadata + 0x10 + 4*index`（`FieldOffsetVectorOffset=2`，头 0x10）。本轮用 #19=0x5c / #42=0xb8 / #47=0xcc 三处与内容类型互相验证，映射一致。
- ARC 符号名（`stubmap.json`，本轮用到）：`0x100977030`=swift_release、`0x100977048`=swift_retain、`0x100976d00`=swift_bridgeObjectRelease、`0x100976d18`=swift_bridgeObjectRetain、`0x100976a24`=objc_release_x8、`0x100976ca0`=swift_allocObject、`0x1009740f0`=`$s7SwiftUI5StateV12wrappedValuexvs`、`0x100976e50`=swift_getEnumCaseMultiPayload、`0x10097712c`=swift_unknownObjectRelease、`0x100973070`=`$s7SwiftUI13DismissActionVMa`、`0x100972824`=`$s10Foundation4UUIDVMa`、`0x1000260c8`=惰性元数据取用（adrp 缓存槽 + adrp holder）。**注意 0x10018b590 这类目标是「泛型实例化元数据访问器」函数，不是类型描述符**（§4 未证实条）。

## 2. 主攻一：`State<Value>` 的 `_location` 定案

### 2.0 两个取证载体

| 函数 | 身份 | 判据 |
|---|---|---|
| `0x1000ac6b0 .. 0x1000ad10c`（2652 B） | **捕获了 EbookReaderView 值的闭包上下文析构** | `0x1000ac6d4 bl 0x1000a1a40` → `x21` = EbookReaderView 元数据；`0x1000ac6e0 ldrb w10,[x8,#0x50]`（VWT flags 低字节=align−1）+ `add x9,x10,#0x20` + `bic x22,x9,x10` = `alignUp(0x20,align)`，`0x1000ac728 add x22,x20,x22` ⇒ 被析构的 EbookReaderView 值在 `self+0x20`；此后全部字段访问都是 `add x?,x22,偏移槽值`。函数内 `x21` 只写一次（`0x1000ac6d8`），故槽基址恒为 EbookReaderView 元数据。 |
| `0x1000a54f0 .. 0x1000a7c34`（10052 B） | **EbookReaderView 的逐字段赋值/拷贝见证（assignWithCopy 家族）** | 签名 `x0=dst, x1=src, x2=metadata`（`0x1000a5510 mov x21,x2`、`mov x20,x1`、`mov x19,x0`）；先处理 `book` 字段（`0x1000a551c bl 0x100972824` UUID 元数据 + `0x1000a5548 bl 0x1001bf3b0` Book 元数据），随后按槽 `[x21,#0x14] … [x21,#0x124]` 依次处理 #1…#69。 |
| 附：`0x1000a3484` | EbookReaderView 的 **VWT `destroy`** | `0x100b6e760`（= 元数据模板 `0x100b6e810` 的 `[-8]` rebase 目标）`+0x08` = `0x1000a3484`、`+0x10` = `0x1000a3e48`；`+0x40` size / `+0x48` stride 为 **0**（运行时由 `swift_getSingletonMetadata` 填），所以总尺寸拿不到静态值，只能累加算（§4）。 |

### 2.1 判决证据 A：析构侧（`0x1000ac6b0`）

| 字段 | 槽 | 指令原文 | 判读 |
|---|---|---|---|
| #19 `_showMarks`<br>`State<Bool>` | `[x21,#0x5c]` | `1000acba0 ldrsw x8,[x21,#0x5c]`<br>`1000acba4 add x8,x22,x8`<br>`1000acba8 ldr x0,[x8,#0x8]`<br>`1000acbac bl 0x100977030` | `State<Bool>`：**+8 有 1 枚类引用被 `swift_release`**。`size(Bool)=1` ⇒ `_location` 在 `alignUp(1,8)=8`，`State<Bool>`=16 B。 |
| #42 `_selectionSearchQuery`<br>`State<String>` | `[x21,#0xb8]` | `1000acd38 ldrsw x8,[x21,#0xb8]`<br>`1000acd40 ldr x0,[x8,#0x8]` / `1000acd44 bl 0x100976d00`<br>`1000acd48 ldr x0,[x8,#0x10]` / `1000acd4c bl 0x100977030` | `_value`=String（0..0xf，对象字在 +8）⇒ bridge 释放在 +8；**`_location` 在 +0x10** = `alignUp(16,8)`。 |
| #13 `_selectedCatalogID`<br>`State<Int?>` | `[x21,#0x44]` | 同型块：`ldr x0,[x8,#0x10]; bl 0x100977030` | `Int?` 占 16 B（8 B Int + tag）⇒ `_location` 在 +0x10。 |
| #47 `_searchReturnWindow`<br>`State<R>` | `[x21,#0xcc]` | `1000acea0 ldrsw x8,[x21,#0xcc]`<br>`1000acea4 add x20,x22,x8`<br>`1000acea8 ldr x0,[x20,#0x28]` / `1000aceac bl 0x100976d00`<br>`1000aceb0 ldr x0,[x20,#0x30]` / `1000aceb4 bl 0x100977030` | `R.scrollPositions`（Dictionary）在 +0x28（bridge），**`_location` 在 +0x30** ⇒ `size(_value)=48=R`。 |
| #33 `State<Bool?>` | `[x21,#0x94]` | `1000acca0 ldrsw x8,[x21,#0x94]` / `1000acca4 add x8,x22,x8` / `1000acca8 ldr x0,[x8,#0x8]` / `1000accac bl 0x100977030` | `Bool?` ≤ 8 B（`MemoryLayout<Bool?>.size==1`）⇒ `_location` 仍在 +8，#33 = 16 B。 |
| #48 `_pdfLocationProvider`<br>`State<…>`（_value 16 B） | `[x21,#0xd0]` | `1000aceb8 ldrsw x8,[x21,#0xd0]`<br>`1000acec0 ldr x8,[x24]` / `1000acec4 cbz x8,0x1000aced0`<br>`1000acec8 ldr x0,[x24,#0x8]` / `1000acecc bl 0x100977030`<br>`1000aced0 ldr x0,[x24,#0x10]` / `1000aced4 bl 0x100977030` | `_value` 16 B（+0 有 Optional 类 niche ⇒ `cbz` 守卫，+8 为被守卫的类引用），**`_location` 在 +0x10** ⇒ 24 B。**【更正】补证 19 §7.3 把这条 `cbz` 记成「第 52 号字段 `_displayedNightMode` 的守卫」是槽号算错一位：`0xd0` 对应 48 号**（第 52 号是槽 `0xe0`，其块只有 `ldr x0,[x8,#0x8]; bl swift_release`）。 |

对照：**若假说 A 成立**（`State<Value>` 只有 `_value`），`State<Bool>` 的析构块里不可能出现任何 `swift_release`；实测它在 +8 处无条件 `swift_release`，且 `State<String>` 的释放位点从 +8 平移到 +0x10（跟 `size(Value)` 同步）——这是 `_location` 存在且偏移随 `Value` 尺寸走的**决定性证据**。

### 2.2 判决证据 B：拷贝侧（`0x1000a54f0`）

```
【#19 _showMarks（State<Bool>）】          【#42 _selectionSearchQuery（State<String>）】
1000a656c  ldrb w10,[x8]                  1000a5e..  ldr x0,[x8,#0x8] ; bl 0x100976d18 (bridgeObjectRetain)
1000a6570  strb w10,[x9]                  …           ldr x0,[x8,#0x10] ; str x0,[x9,#0x10]
1000a6574  ldr x22,[x9,#0x8]                           bl 0x100977048 (swift_retain)
1000a6578  ldr x0,[x8,#0x8]               【#47 _searchReturnWindow（State<R>）】
1000a657c  str x0,[x9,#0x8]               1000a70f0  ldr d0,[x25] ; str d0,[x24]            ; +0x00 distance
1000a6580  bl 0x100977048 (retain)        1000a70f8  ldur q0,[x25,#0x8] ; ldur q1,[x25,#0x11]  ; +0x08..+0x20
1000a6584  mov x0,x22                     1000a7108  ldr x0,[x25,#0x28] ; … bridgeObjectRetain
1000a6588  bl 0x100977030 (release)       1000a7120  ldr x22,[x24,#0x30]
                                          1000a7124  ldr x0,[x25,#0x30] ; str ; bl swift_retain  ; _location
```
（x9/x24 = dst+字段偏移，x8/x25 = src+字段偏移；`x8` 由紧邻上一条 `ldrsw x8,[x21,#槽]` 给出。）

⇒ 拷贝/析构/retain 三个方向在 `+alignUp(size(Value),8)` 上完全一致。

### 2.3 结论与公式

```
SwiftUI.State<Value>  (本 SDK, @frozen, 存储体 = 2 成员)
  +0x00 : _value        : Value                    ; 尺寸 size(Value)
  +K    : _location     : AnyLocation<Value>       ; K = alignUp(size(Value), 8)，8 B 类引用，非 Optional（无条件 retain/release）
  总尺寸 = K + 8        对齐 = max(align(Value), 8)
```
与 SwiftUI 源码形态 `@State var _value: Value; var _location: AnyLocation<Value>?` 的差别：本 SDK 的 `_location` **按非 Optional 类引用生成代码**（无 `cbz` 守卫，见 §2.1 三例），即可选性被编译器折叠或该版本为强引用字段。此点列入 §6 未证实第 2 条（只影响「是否可能为 nil」的语义，不影响偏移）。

## 3. 【更正】第 47 号字段类型：`State<ReaderSearchReturnWindow>`（不含 `?`）

| 事实 | 依据 |
|---|---|
| 字段整宽 56 B | 捕获块（补证 19 §2.1）拷 7 字；拷贝块 `0x1000a70f0..0x1000a7134` 止于 `+0x30`；析构块 `0x1000acea0..b4` 止于 `+0x30` |
| `+0x30` 是**类引用**（`swift_retain`/`swift_release`），不是 Optional tag | `1000a7128 str x0,[x24,#0x30]` 后 `bl 0x100977048`；`1000aceb0 ldr x0,[x20,#0x30]` 后 `bl 0x100977030` |
| `+0x28` 的 Dictionary 释放**无 tag 守卫**（若为 `R?` 必须有） | `1000acea8 ldr x0,[x20,#0x28]` 紧接 `1000aceac bl 0x100976d00`，中间无 `ldrb/cbz` |
| 类型记录 0x100a5d460 末尾确有 `53 67`=「Sg」 | `0x100a5d460: 02 07 ec 0b 00 | 79 | 02 11 af 0b 00 | 53 67 | 47` |

**结论**：`_searchReturnWindow: State<ReaderSearchReturnWindow>`（Value = `R`，48 B，VWT size 0x30）。补证 19 §2.4/§7.1 的 `State<ReaderSearchReturnWindow?>` 作废。
「Sg」的可能来源（推断，未证实）：该 `__swift5_typeref` 记录被 `SwiftUI.State<R?>` 的某个**别的使用者**共享（例如 `State.wrappedValue` 传参路径 `0x100043bfc` 里 §7.2 只清零 48 B 也支持 Value=R）；或该记录是「符号化记录 + 后缀粘接」时把下一条记录的字节卷进来了（`0x100a5d46d` 之后是 `00 00` 对齐填充，无法自证）。**建议下一轮用「同一 holder 的 metadata 访问器被谁调用 + 该调用的 newValue 宽度」二选一定案。**

## 4. 主攻二：`EbookReaderView` 70 字段字节偏移表

### 4.1 方法：从 assignWithCopy 见证量字段宽度（不靠类型猜测）

`0x1000a54f0` 对每个字段发一段内联指令，段与段之间以 `ldrsw x8,[x21,#0x10+4i]` 分隔（脚本按此切块）。对每块取「字段基址寄存器（x8/x9 或 x24/x25）出现的最大 `立即数 + 宽度`」即该字段宽度。三点校验：

- #19 块：`ldrb w10,[x8]` + `ldr x0,[x8,#0x8]` ⇒ 宽 16，与 `State<Bool>`=16 吻合；
- #47 块：最大 `ldr [..,#0x30]` ⇒ 宽 0x38=56，与捕获块 56 B 吻合；
- #68 块：最大 `ldr [..,#0xc8]` ⇒ 宽 0xd0=208；#1 块末 `ldrb w8,[x24,#0xd1]` ⇒ 宽 ≥0xd2 → 取 0xd8=216。

零散补充（内联块看不到宽度、或只有单字拷贝的字段）：
- #62/#63（`AppStorage<Int>`/`AppStorage<Double>`）：块内只有 6 条指令——`ldrsw x8,[x21,#0x108]` / `ldr x0,[x20,x8]` / `ldr x22,[x19,x8]` / `str x0,[x19,x8]` / `bl swift_retain` / `bl swift_release` ⇒ 字段就是**一枚 8 B 类引用**，占 8 B（也解释了它们为何不是 State）。
- #16/#57/#69（同一类型 `State<X>`）：块内先 `ldp x8,x2,[sp,#0x20]; blr x8`（走外联的 State<X> 拷贝），随后 `ldr x22,[x21,#0x48]`（_location retain）。#69 块里对 X 本体的内联拷贝显示字节刻到 `+0x40`（`ldrb w8,[x22,#0x40]`）且 `+0x28` 是 Dictionary（bridge）⇒ `size(X)=0x48`，`_location` 在 0x48 ⇒ **State<X>=0x50=80 B**。
- #0 `book`：由 `0x1000a5544 bl 0x1001bf3b0`（Book 元数据）分支拷贝，末字段是 Book 槽 `[x23,#0x78]`（代码见 `0x1000a5864 ldrsw x25,[x23,#0x78]`）；Book 的 FieldDescriptor `0x100aa4f58`（27 字段）末字段为 `deletedAt: Date?`（16 B）⇒ `0x78+0x10 = 0x88` ⇒ **book = 0x88 = 136 B**。
- #1 `_settings` = `Binding<ReaderSettings>`：析构块 `0x1000ac844..0x1000ac878` 显示其内容是 ReaderSettings 本体（类引用 @0/@8，bridge @0x20/0x68/0x98/0xc0），拷贝块末字节 `0xd1` ⇒ 0xd8。

### 4.2 偏移表（70 项，累加 align 8）

| # | 字段名 | 字节偏移 | size | 备注 |
|---|---|---|---|---|
| 0 | `book` | **0x000** | 136 | `Book`（本地 struct，27 字段，末字段 `deletedAt: Date?` @0x78） |
| 1 | `_settings` | **0x088** | 216 | `SwiftUI.Binding<ReaderSettings>` |
| 2 | `onProgressChange` | **0x160** | 16 | 闭包 `(Double, …?) -> ()` |
| 3 | `onOpened` | **0x170** | 16 | `() -> ()` |
| 4 | `onReadingSessionEnd` | **0x180** | 16 | 闭包 |
| 5 | `onFinish` | **0x190** | 16 | `() -> ()` |
| 6 | `onUnfinish` | **0x1a0** | 16 | `(() -> ())?` |
| 7 | `initialSearchTarget` | **0x1b0** | 72 | `EbookSearchTarget?`（本地 struct，0x48；0x100b18190 → 描述符 0x1009d84f0，5 字段） |
| 8 | `onRequestClose` | **0x1f8** | 16 | `(() -> ())?` |
| 9 | `_dismiss` | **0x208** | 24 | `SwiftUI.Environment<DismissAction>` |
| 10 | `_scenePhase` | **0x220** | 24 | `SwiftUI.Environment<ScenePhase>` |
| 11 | `_publication` | **0x238** | 152 | `State<…?>`（0x98） |
| 12 | `_catalog` | **0x2d0** | 16 | `State<…>` |
| 13 | `_selectedCatalogID` | **0x2e0** | 24 | `State<Int?>` |
| 14 | `_source` | **0x2f8** | 72 | `State<…?>` |
| 15 | `_state` | **0x340** | 104 | `State<…>`（0x68） |
| 16 | `_navigationID` | **0x3a8** | 80 | `State<X>`，X=0x48（元数据访问器 0x10018b590） |
| 17 | `_pageTurnRequest` | **0x3f8** | 72 | `State<…?>` |
| 18 | `_errorMessage` | **0x440** | 24 | `State<String?>` |
| 19 | `_showMarks` | **0x458** | 16 | `State<Bool>`（本轮判决字段） |
| 20 | `_marksTab` | **0x468** | 16 | `State<…>` |
| 21 | `_showBookmarks` | **0x478** | 16 | `State<Bool>` |
| 22 | `_showContents` | **0x488** | 16 | `State<Bool>` |
| 23 | `_pageCount` | **0x498** | 16 | `State<Int>` |
| 24 | `_pdfDocument` | **0x4a8** | 16 | `State<PDFDocument?>` |
| 25 | `_readerReady` | **0x4b8** | 16 | `State<Bool>` |
| 26 | `_hasRenderedEPUBPage` | **0x4c8** | 16 | `State<Bool>` |
| 27 | `_saveTask` | **0x4d8** | 16 | `State<Task<…>?>` |
| 28 | `_showSettings` | **0x4e8** | 16 | `State<Bool>` |
| 29 | `_showDisplay` | **0x4f8** | 16 | `State<Bool>` |
| 30 | `_sessionAccumulator` | **0x508** | 24 | `State<…>`（_value 16 B） |
| 31 | `_readingActivityClock` | **0x520** | 16 | `State<…>` |
| 32 | `_sessionStartProgress` | **0x530** | 16 | `State<Double>` |
| 33 | `_previousIdleTimer` | **0x540** | 16 | `State<Bool?>` |
| 34 | `_isVisible` | **0x550** | 16 | `State<Bool>` |
| 35 | `_markedFinished` | **0x560** | 16 | `State<Bool>` |
| 36 | `_finishAnimationVisible` | **0x570** | 16 | `State<Bool>` |
| 37 | `_finishAnimationTask` | **0x580** | 16 | `State<Task<…>?>` |
| 38 | `_settingsPanelHeight` | **0x590** | 16 | `State<…>`（Double 级） |
| 39 | `_readerHeight` | **0x5a0** | 16 | 同 38 |
| 40 | `_readerWidth` | **0x5b0** | 16 | 同 38 |
| 41 | `_showSearch` | **0x5c0** | 16 | `State<Bool>` |
| 42 | `_selectionSearchQuery` | **0x5d0** | 24 | `State<String>` |
| 43 | `_pendingEPUBNote` | **0x5e8** | 72 | `State<…?>` |
| 44 | `_searchTarget` | **0x630** | 72 | `State<…?>` |
| 45 | `_searchOrigin` | **0x678** | 80 | `State<…?>`（_value ≤0x48，_location @0x48） |
| 46 | `_searchReturnLocation` | **0x6c8** | 80 | 同 45（同一类型记录 0x1009eb2a0） |
| 47 | `_searchReturnWindow` | **0x718** | 56 | `State<ReaderSearchReturnWindow>`（_location @0x30） |
| 48 | `_pdfLocationProvider` | **0x750** | 24 | `State<…>`（_value 16 B，含 optional 类 niche 分支） |
| 49 | `_bottomControlsHeight` | **0x768** | 16 | `State<…>` |
| 50 | `_controlsVisible` | **0x778** | 16 | `State<Bool>` |
| 51 | `_openingPageHasChanged` | **0x788** | 16 | `State<Bool>` |
| 52 | `_displayedNightMode` | **0x798** | 16 | `State<Bool?>` |
| 53 | `_epubCanvas` | **0x7a8** | 16 | `State<…>` |
| 54 | `_epubSnapshot` | **0x7b8** | 48 | `State<…?>`（0x30） |
| 55 | `_foregroundCanvas` | **0x7e8** | 48 | 同 54 |
| 56 | `_foregroundPaintTask` | **0x818** | 16 | `State<Task<…>?>` |
| 57 | `_continuousWebSession` | **0x828** | 80 | `State<X>`（同 16） |
| 58 | `_searchCanvasSnapshot` | **0x878** | 48 | 同 54 |
| 59 | `_searchRevealTask` | **0x8a8** | 16 | `State<Task<…>?>` |
| 60 | `_searchPresentationActive` | **0x8b8** | 16 | `State<Bool>` |
| 61 | `_marksPresentationActive` | **0x8c8** | 16 | `State<Bool>` |
| 62 | `_autoInterval` | **0x8d8** | 8 | `SwiftUI.AppStorage<Int>` |
| 63 | `_autoScrollSpeed` | **0x8e0** | 8 | `SwiftUI.AppStorage<Double>` |
| 64 | `_autoRunning` | **0x8e8** | 16 | `State<Bool>` |
| 65 | `_autoCanResume` | **0x8f8** | 16 | `State<Bool>` |
| 66 | `_autoTask` | **0x908** | 16 | `State<Task<…>?>` |
| 67 | `_themeRevealTask` | **0x918** | 16 | `State<Task<…>?>` |
| 68 | `_previousThemeSettings` | **0x928** | 208 | `State<…?>`（_value 0xd2 字节） |
| 69 | `_themeRevision` | **0x9f8** | 80 | `State<X>`（同 16） |
| — | **合计** | **0xa48** | **2632** | align 8，stride 0xa48 |

### 4.3 一致性校验

- 表内 #19/#42/#13/#47 的 `_location` 位置与 §2 的 ARC 指令逐条吻合（+8 / +0x10 / +0x10 / +0x30）。
- 每字段 size 的「最大触及偏移+宽度」都能从 `0x1000a54f0` 读出（§4.1 三例）。
- 元数据模板 `0x100b6e810` 的偏移向量静态为 0，VWT `0x100b6e760` 的 size/stride 也为 0 ⇒ **总尺寸与偏移必须由本表累加得出**，无法用静态值对撞；本表的间接校验只有「块内最大触及字节 = 该字段最后一字节」这一条硬约束。

## 5. 【更正】字段类型字重解（70 项中非 `State` 的 5 个）

解 `02 <rel32> <ASCII 后缀>` 记录的首段目标 fixup（`r171_fixups.pkl`）：

| 字段 | 记录 | 首段目标 | fixup | 结论 |
|---|---|---|---|---|
| #1 `_settings` | 0x100a5d3f4 | 0x100b1c1d0 | bind `_$s7SwiftUI7BindingVMn` | `Binding<ReaderSettings>`（`ReaderSettings` = 本地 struct，21 字段，描述符 0x1009d8e38） |
| #9 `_dismiss` | 0x100a5d37c | 0x100b1aaa8 | bind `_$s7SwiftUI11EnvironmentVMn` | `Environment<DismissAction>`（`0x100973070` = `DismissAction` 元数据访问器，destructor 里 `bl 0x100976e50`=getEnumCaseMultiPayload） |
| #10 `_scenePhase` | 0x1009eb1e8 | 0x100b1aaa8 | 同上 | `Environment<ScenePhase>` |
| #62 `_autoInterval` | 0x1009eb2e2 | 0x100b1a8f0 | bind `_$s7SwiftUI10AppStorageVMn` | `AppStorage<Int>` |
| #63 `_autoScrollSpeed` | 0x100a5d3b4 | 0x100b1a8f0 | 同上 | `AppStorage<Double>` |
| #7 `initialSearchTarget` | 0x1009eabee | 0x100b18190 | rebase → 描述符 0x1009d84f0 | `EbookSearchTarget?`（本地 struct，5 字段） |
| #0 `book` | 0x100a5d3e8 | 0x100b183a8 | rebase → 描述符 0x1009d8f2c | `Book`（本地 struct，27 字段；字段表已解，见 §4.1） |

其余 60 余项经首段 fixup 复核均为 `_$s7SwiftUI5StateVMn`（0x100b1c068），与补证 19 §2.3 一致。

## 6. 未证实 / 待验证

1. **`0x100a5d460` 末尾 `Sg` 的归属**（§3）：布局层面已定（Value=R，48 B），但「为何记录串带 Sg」未解。候选解释二选一：共享记录 / 记录粘接。
2. **`_location` 是否 Optional**：本 SDK 代码生成按**非 Optional 类引用**（三处均无 `cbz` 守卫）。若 SwiftUI 声明是 `AnyLocation<Value>?`，则说明编译器做了折叠（例如 `init` 保证非空）。不影响偏移。
3. **类型 X**（#16 `_navigationID` / #57 `_continuousWebSession` / #69 `_themeRevision`）：`0x100b18138` 的 rebase 目标是**函数** `0x10018b590`（形如 `swift_getSingletonMetadata` 调用者的泛型实例化元数据访问器），不是类型描述符；size(X)=0x48 由 #69 块的内联字节上限（0x40）+ `_location`@0x48 推得，**未解出 X 的名字与字段表**。
4. **`EbookReaderView` 总 size 的静态对照**：VWT `0x100b6e760` 的 size/stride 为 0（运行时填），无法与 0xa48 对撞；需要跑起来或从 `swift_getSingletonMetadata` 的写入代码取值。
5. **`Binding<Value>` 的精确布局**：#1 的析构只覆盖 `ReaderSettings` 本体（无尾部 `_location` 释放），故 `Binding<Value>` 在本 SDK 的成员构成（是否也含 8 B 类引用）**未定**；0xd8 是按拷贝块末字节 0xd1 上取整得到。
6. `#45/#46` 的 `_value` 精确尺寸（∈(0x40,0x48]）与类型名未解（两者共用记录 0x1009eb2a0）。
7. `#68` `_previousThemeSettings` 的 State 值类型名未解（_value 0xd2 字节，取整 0xd8）。

## 7. 下一步建议

1. 用 `0x100043bfc`（补证 19 §7.2）里 `swift_storeEnumTagSinglePayload / memset` 的实际清零宽度再判一次 §3 的 `Sg`：若清零 48 B 且随后只对 `+0x30` 做 retain，则 `Sg` 必定属于别的类型。
2. 解 `0x10018b590`：它是泛型实例化元数据访问器，其 `swift_getSingletonMetadata` 的 holder（`0x10097fdd0` 附近的 `descriptor rel`）能给出 X 的 mangled 名 → 补齐 #16/#57/#69 的类型名。
3. 用 §4 的偏移表直接去脚本化：把 `r195_table.md`（本轮生成）作为后续轮次「按偏移读字段」的基准表；建议在 `进度.md` 之外单独存 `rev/r195_field_offsets.json`。
4. 若要拿总尺寸做硬校验：从 `0x1000a1a40`（元数据访问器）跳进 `swift_getSingletonMetadata` 的调用点，读它写入 metadata 之后的 `metadata+...` size 或在 `+0x50` 之外的 `VWT` 补丁。

## 8. 本轮脚本与中间产物

- `/tmp/txtr/r195_dtor.txt`：`0x1000ac6b0..0x1000ad10c` 全量反汇编（664 行）。
- `/tmp/txtr/r195_copy.txt`：`0x1000a54f0..0x1000a7c34` 全量反汇编（2514 行）。
- `/tmp/txtr/r195_types.txt`：70 个字段类型记录原始字节 + ASCII。
- `/tmp/txtr/r195_table.md`：§4.2 的 markdown 表（脚本生成，无手抄错误）。
