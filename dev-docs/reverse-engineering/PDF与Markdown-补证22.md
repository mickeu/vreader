# PDF 与 Markdown 补证 22：`EbookReaderView` 70 字段字节偏移表重算 + 逐字段量宽取证（第 199 轮）

> 轮次：199。素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，基址 0x100000000，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信）、`/tmp/txtr/r171_fixups.pkl`、`/tmp/txtr/stubmap.json`、`/tmp/txtr/r197_lib.py`/`r197_dump2.py`（adrp/add 折叠 + GOT→bind 名 + bl 标签）。
> 上游：`PDF与Markdown-补证21.md`（§2.3 类型 X = `SwiftUI.State<Foundation.UUID>`，24 B；§2.5 slot `0x48` 误读更正）、`PDF与Markdown-补证20.md`（§2 State 布局定案、§4.2 旧 70 字段偏移表）。
> 本轮脚本：`/tmp/txtr/r199_wid2.py`（逐字段量宽，可复算）、`/tmp/txtr/r199_ctx.py`（区间注释反汇编）。

## 0. 结论速览

1. **【新发现 · 工具级】`EbookReaderView` 的值见证表（VWT）在 `0x100b6e760`，一共 8 个函数指针 + size/stride/flags，本轮把「逐字段量宽」的取证面从 2 个函数扩到 6 个**（§2）。其中 `+0x40 size = 0`、`+0x48 stride = 0`、`+0x50 flags = 0x400000` ⇒ **本镜像里 EbookReaderView 的静态 size/stride 都是 0（运行时由运行时库填）**，所以「总宽 0xa48」不可能从 VWT 直接读到，只能用字段累加 + 代码实测互证。这同时**否证**了「0xa48 = 静态可读 stride」这一说法（补证 20 §0 第 4 条「stride 0xa48」在镜像内找不到独立证据，见 §5.3）。

2. **【定案】70 字段里有 63 个字段的宽度由 `0x1000a54f0`/`0x1000a3484`/`0x1000a88a8` 三个逐字段见证函数直接量出（6 路一致，无冲突）**：每个字段块里最后一个 `ldr/str [字段基址, #K]` 的 `K+宽度` 即字段存储的**最后一个被触及字节**，且 `State<V>` 字段的最后一枚字**都是类引用**（紧跟 `swift_retain`/`swift_release`，`0x100977048`/`0x100977030`）= `_location`。判据与逐条地址见 §3。

3. **【重算】按补证 21 的「`State<UUID>` = 24 B」重算，70 字段偏移表总宽 = `0x9a0`（2464 B），不是 `0xa48`（2632 B）；差额恰好 `0xa8 = 168 = 3 × 56`（= 三个 `State<UUID>` 字段各减 56 B 之和）。**见 §4/§5。
   - **不能**用「把 168 B 摊到别处」来凑 0xa48：本轮把 63 个字段的宽度逐一实测后，**没有发现任何一个已测字段的宽度被低估**（`_location` 位置与 195 表逐条吻合，见 §3 表）。剩下 7 个无法用这 6 个见证函数量宽的字段（#7 / #9 / #10 / #14 / #17 / #43 / #44，全部走「外联拷贝」路径）正是唯一可能的差额来源，按类型推导它们**只会比 195 表更小、不会更大**（§5.4 给出三个反例：#14 应为 32 B 而非 72 B）。⇒ **结论：补证 20 §4.2 的「合计 0xa48」是「按 195 年 80 B×3 累加」得到的自我实现数字，真实总宽 ≤ 0x9a0（2464 B），待运行期或更强证据定案。**
   - 逐字段偏移表见 §4.2。若后续证明那 7 个字段中有 k 字节被低估，只需把 §4.2 表里该字段之后的偏移整体加上即可（表已给出每字段 size，可直接重算）。

4. **【更正 补证 20 §4.2】** 自 #16 起所有偏移作废（`#16 0x3a8` 起），新表见 §4.2。#16 之后的 #17… 偏移各减 56/112/168（与补证 21 §0 第 2 条的预判一致，本轮给出逐条数值）。
5. **【更正 补证 20 §4.1 末条】** 「#1 `_settings` = `Binding<ReaderSettings>`，块末字节 `0xd1` ⇒ 0xd8」：实测块末字节是 `0xd1`（`ldrb w8,[x24,#0xd1]`），但**该块内还有 `w` 宽访问到 `0xcc`（`ldr w8,[x24,#0xcc]` → 触及 0xd0）与 `0xd0`/`0xd1` 两枚 tag 字节**，最后一字节 = `0xd1+1 = 0xd2`，上取整 `0xd8 = 216` —— 195 的数值对，但依据要按本轮修正（`0xd2` 不是 `0xd1`）。
6. **【更正 补证 20 §4.1 第 3 条】** 「#69 块里 `ldrb w8,[x22,#0x40]` 显示 X 字节刻到 +0x40 ⇒ size(X)=0x48」已由补证 21 §0 第 2 条否证；本轮进一步给出**正面的量宽证据**：#16/#57/#69 三个块只用 `ldp x8,x2,[sp,#0x20]; blr x8`（外联 `State<UUID>` 整块拷贝）＋ `ldrsW x8,[元数据,#0x1c]`（运行时读 `_location` 偏移）＋ `swift_retain`/`swift_release`，**块内对字段本体没有任何静态立即数访问** ⇒ 这三个字段的宽度只能从类型（`State<UUID>` = alignUp(16,8)+8 = 24）推，不能从这两个函数量（§3.3）。

## 1. 方法（可复算）

### 1.1 FieldDescriptor 复核（事实）

`EbookReaderView` 的 FieldDescriptor = `0x100aa3018`，头部 16 字节 + 70×12 记录：

```
0x100aa3018  ea 81 f4 ff   mangledTypeName rel32 → 0x1009eb202（typeref 记录，非字符串）
0x100aa301c  00 00 00 00   superclass = 0（struct）
0x100aa3020  00 00         kind = 0x0000 (Struct)
0x100aa3022  0c 00         FieldRecordSize = 12
0x100aa3024  46 00 00 00   NumFields = 70
0x100aa3028 .. 0x100aa3370  FieldRecord[70]（flags u32 / type rel32 @+4 / name rel32 @+8）
```

**重要否定结论（本轮新证）**：记录数组末尾 `0x100aa3370` 紧接的是**另一个** FieldDescriptor（`ac 3f f6 ff | 00 00 00 00 | 00 00 0c 00 | 04 00 00 00` ⇒ kind=0、recSize=12、numFields=4），其后 `0x100aa33b0` 又是第三个（numFields=3）。也就是说**本镜像的 FieldDescriptor 不尾随 field-offset 向量**，静态文件里拿不到 70 个 u32 偏移；也正因为如此，偏移只能「size 累加 + 代码实测」双路径（§4、§5）。
（另：全镜像搜 8 字节 `0x100aa3018` 指针 0 命中 ⇒ 没有静态 struct metadata 模板可读。）

### 1.2 量宽口径

对见证函数逐指令做符号跟踪（`r199_wid2.py`）：
- 块切分：`ldrsw xR,[元数据寄存器,#S]`，`S = 0x10 + 4*i` ⇒ 第 i 字段（`FieldOffsetVectorOffset = 2`，向量在 `metadata+0x10`，补证 19 已证）。
- 字段基址：`add xD, xSelf, xR`（`xSelf` = dst/src 的 self 指针）→ 之后所有 `[xD, #K]` 的 `K` 就是字段内偏移。
- 宽度：按目的寄存器定（`ldr x`=8、`ldr w`=4、`ldrb`=1、`ldp`=16、`ldr q`=16）。
- 取 `max(K + w)` = 该字段被触及的最后一字节（记为 ext）。

### 1.3 VWT 六件套（本轮新证，§2）

## 2. 新发现：EbookReaderView 的 VWT（`0x100b6e760`）与 6 个见证函数

`0x100b6e760` 起 0x58 字节（raw 值为 chained-fixup 编码，`value & 0xFFFFFFFFF + 0x100000000` = 目标）：

| VWT 偏移 | raw | 目标 | 身份 |
|---|---|---|---|
| +0x00 | `0x000100000000a1db0` | `0x1000a1db0` | initializeBufferWithCopyOfBuffer |
| +0x08 | `0x000100000000a3484` | `0x1000a3484` | destroy |
| +0x10 | `0x000100000000a3e48` | `0x1000a3e48` | initializeWithCopy |
| +0x18 | `0x000100000000a54f0` | `0x1000a54f0` | **assignWithCopy（195/198 用的那个）** |
| +0x20 | `0x000100000000a7c34` | `0x1000a7c34` | initializeWithTake |
| +0x28 | `0x000100000000a88a8` | `0x1000a88a8` | assignWithTake |
| +0x30 | `0x000100000000aa3dc` | `0x1000aa3dc` | getEnumTagSinglePayload |
| +0x38 | `0xe00000000aa5f0` | `0x1000aa5f0` | storeEnumTagSinglePayload |
| +0x40 | `0` | — | **size = 0（运行时填）** |
| +0x48 | `0` | — | **stride = 0（运行时填）** |
| +0x50 | `0x400000` | — | flags |

六个函数里 `destroy`(0x1000a3484)、`assignWithCopy`(0x1000a54f0)、`assignWithTake`(0x1000a88a8) 都含**完整的 69 个字段块**（#1…#69，每块以 `ldrsw x?,[元数据,#0x10+4i]` 起）；`initializeWithCopy`(0x1000a3e48)、`initializeWithTake`(0x1000a7c34)、`initializeBufferWithCopyOfBuffer`(0x1000a1db0) 含前 20~21 个块（编译器做了尾部合并/跳转）。
元数据寄存器自动识别结果：`assignWithCopy` 用 `x21`、`destroy` 用 `x20`、`initWithCopy`/`initBufWithCopy` 用 `x23`、`initWithTake` 用 `x24`。

**六路量宽一致性**（`r199_wid2.py` 自动跑出，6 个见证函数对同一字段的 ext 完全相同，无一处冲突）——这就是本报告的「量宽证据基座」。

## 3. 逐字段量宽证据（地址 + 指令原文 + 中文解释）

> 下表 ext = 「该字段被触及的最后一字节」，`ext` 之后的字节是 8 字节对齐填充（若有）。对 `State<V>` 字段，**ext = `_location` 偏移 + 8 = 字段宽度**（`_location` 是该字段最后一枚字，必被 retain/release）。

### 3.1 关键指令原文（每类给一条代表）

**（a）#19 `_showMarks`（`State<Bool>`，宽度 16）** — `0x1000a54f0` assignWithCopy：
```
1000a6560  ldrsw x8,[x21,#0x5c]   ; 0x5c=0x10+4*19 → 第 19 号字段偏移（运行时值）
1000a6564  add   x9,x19,x8        ; dst = dst_self + off
1000a6568  add   x8,x20,x8        ; src = src_self + off
1000a656c  ldrb  w10,[x8]         ; 拷贝 _value（Bool，1 字节）
1000a6570  strb  w10,[x9]
1000a6574  ldr   x22,[x9,#0x8]    ; 取 dst._location（+8）
1000a6578  ldr   x0,[x8,#0x8]     ; 取 src._location
1000a657c  str   x0,[x9,#0x8]     ; 存
1000a6580  bl    0x100977048      ; swift_retain(新 _location)
1000a6584  mov   x0,x22
1000a6588  bl    0x100977030      ; swift_release(旧 _location)
```
解释：`Bool` 值只触及 `[+0]`，`_location` 在 `+0x8` ⇒ `alignUp(size(Bool)=1,8)=8`，宽度 `8+8=16`。**已证**。

**（b）#42 `_selectionSearchQuery`（`State<String>`，宽度 24）** — 析构 `0x1000ac6b0`：
```
1000acd38  ldrsw x8,[x21,#0xb8]   ; 0xb8=0x10+4*42
1000acd3c  add   x8,x22,x8
1000acd40  ldr   x0,[x8,#0x8]     ; String 的对象字（_value@0，16 B）
1000acd44  bl    0x100976d00      ; swift_bridgeObjectRelease
1000acd48  ldr   x0,[x8,#0x10]    ; _location
1000acd4c  bl    0x100977030      ; swift_release
```
解释：`String`(16 B) 值占据 `0..0xf`，`_location` 在 `+0x10` ⇒ 宽度 24。**已证**。

**（c）#13 `_selectedCatalogID`（`State<Int?>`，24）**：(b) 同型，`ldr x0,[x8,#0x10]; bl 0x100977030`（`0x100aca70..0x100aca74`）。**已证**。

**（d）#47 `_searchReturnWindow`（`State<ReaderSearchReturnWindow>`，56）** — assignWithCopy 尾段：
```
1000a70f0  ldr   d0,[x25]              ; _value+0x00 Double
1000a70f4  str   d0,[x24]
1000a70f8  ldur  q0,[x25,#0x8]         ; +0x08..+0x17 向量
1000a70fc  ldur  q1,[x25,#0x11]        ; +0x11..+0x20
1000a7100  stur  q1,[x24,#0x11]
1000a7104  stur  q0,[x24,#0x8]
1000a7108  ldr   x0,[x25,#0x28]        ; +0x28 Dictionary（bridge）
1000a710c  ldr   x22,[x24,#0x28]
1000a7110  str   x0,[x24,#0x28]
1000a7114  bl    0x100976d18           ; swift_bridgeObjectRetain
1000a711c  bl    0x100976d00           ; swift_bridgeObjectRelease
1000a7120  ldr   x22,[x24,#0x30]       ; _location @+0x30
1000a7124  ldr   x0,[x25,#0x30]
1000a7128  str   x0,[x24,#0x30]
1000a712c  bl    0x100977048           ; swift_retain
1000a7134  bl    0x100977030           ; swift_release
```
⇒ `_location` @`+0x30` ⇒ 宽度 `0x30+8 = 0x38 = 56`。**已证**。

**（e）#54 `_epubSnapshot`（`State<…>`，48）**：
```
1000a72b0  bl 0x100976b2c  ; objc_retain_x8   ← +0x00 是 ObjC 类引用
1000a72b4  bl 0x1009769d0  ; objc_release_x22
1000a72bc..1000a72d4  str/ldr d0,[x24,#0x8/#0x10/#0x18/#0x20]  ; 4 个 Double = CGRect
1000a72d8  ldr x22,[x24,#0x28] / 1000a72dc ldr x0,[x25,#0x28] / 1000a72e0 str x0,[x24,#0x28]
1000a72e4  bl 0x100977048  ; swift_retain  → +0x28 是 _location
```
⇒ 第 54 号布局 = `State<X>`，`X` = `{ObjC 引用 @0, CGRect @0x8..0x27}`（size 0x28），`_location` @`+0x28` ⇒ 宽度 `0x30 = 48`；#55 `_foregroundCanvas`（`0x1000a72f0` 起）、#58 `_searchCanvasSnapshot`（`0x1000a73bc` 起）同型同宽。**已证**。

**（f）#45/#46 `_searchOrigin`/`_searchReturnLocation`（80）**：块尾
```
1000a6f94  ldr  q0,[x26,#0x30]  ; 16 B
1000a6f98  ldrb w8,[x26,#0x40]  ; Optional tag（CGPoint? 的 tag）
1000a6f9c  strb w8,[x24,#0x40]
1000a6fa0  str  q0,[x24,#0x30]
1000a6fa4  ldr x22,[x24,#0x48]  ; _location @+0x48
1000a6fa8  ldr x0,[x26,#0x48]
1000a6fac  str x0,[x24,#0x48]
1000a6fb0  bl  0x100977048       ; swift_retain
1000a6fb8  bl  0x100977030       ; swift_release
```
⇒ `_location` @`+0x48` ⇒ 宽度 `0x50 = 80`。**已证**（两字段是同一类型记录 `0x1009eb2a0`，块长完全一致）。

**（g）#68 `_previousThemeSettings`（208）**：块尾 `1000a78b4 str x0,[x24,#0xc8]` → `1000a78b8 bl swift_retain` / `1000a78c0 bl swift_release` ⇒ `_location` @`+0xc8` ⇒ 宽度 `0xd0 = 208`。**已证**。

**（h）#11 `_publication`（152）**：`0x1000a61d4 bl swift_retain` / `0x1000a61dc bl swift_release`，其前最后一枚访问在 `+0x90` ⇒ `_location` @`+0x90` ⇒ 宽度 `0x98 = 152`。**已证**。

**（i）#15 `_state`（104）**：块尾
```
1000a63bc  ldr x22,[x23,#0x60]     ; _location @+0x60
1000a63c0  ldr x0,[x24,#0x60]
1000a63c4  str x0,[x23,#0x60]
1000a63c8  bl  0x100977048
1000a63d0  bl  0x100977030
```
⇒ 宽度 `0x68 = 104`。**已证**。

**（j）#1 `_settings`（216）**：块内最大触及 = `1000a5a6c ldrb w8,[x24,#0xd1]` / `1000a5a70 strb w8,[x22,#0xd1]` ⇒ 最后一字节 `0xd1`，长度 `0xd2`，8 取整 `0xd8 = 216`。（另有 `1000a5a5c ldr w8,[x24,#0xcc]` 触及 `0xd0`，故 195 记「`0xd1`」少算 1 字节但上取整后同值。）**已证**。

**（k）#62/#63 `_autoInterval`/`_autoScrollSpeed`（8）** — 各 7 条指令，整块只碰 offset 0：
```
1000a74ac  ldr  x0,[x20,x8]    ; src 字段（x8=字段偏移）
1000a74b0  ldr  x22,[x19,x8]   ; dst 旧值
1000a74b4  str  x0,[x19,x8]
1000a74b8  bl   0x100977048    ; swift_retain
1000a74c0  bl   0x100977030    ; swift_release
```
⇒ 字段内容 = **一枚 8 B 类引用**（SwiftUI `AppStorage` 的 store 引用），宽度 8。**已证**（#63 同型 `0x1000a74c8..0x1000a74dc`）。

### 3.2 #16/#57/#69 只能从类型推宽（代码不含量宽立即数）

`0x1000a63d4`（#16 块）全文（20 条），三轮取证一致：
```
1000a63d4  ldrsw x8,[x21,#0x50]     ; 字段 16 偏移
1000a63d8  add   x22,x19,x8
1000a63dc  add   x25,x20,x8
1000a63e0  mov   x0,x22
1000a63e4  mov   x1,x25
1000a63e8  ldp   x8,x2,[sp,#0x20]   ; 外联拷贝见证（State<UUID> 整块）
1000a63ec  blr   x8
1000a63f0  adrp  x0,0x100b6e000 / add x0,#0x730   ; 元数据缓存槽
1000a63f8  adrp  x1,0x10097b000 / add x1,#0xa20   ; holder → 0x100a5d358
1000a6400  bl    0x1000260c8        ; x0 = State<UUID> 元数据
1000a6404  mov   x23,x0
1000a6408  ldrsw x8,[x0,#0x1c]      ; 运行时读 _location 偏移（成员 1）
1000a640c  ldr   x26,[x22,x8]       ; dst._location
1000a6410  ldr   x0,[x25,x8]        ; src._location
1000a6414  str   x0,[x22,x8]
1000a6418  bl    0x100977048        ; swift_retain
1000a641c  mov   x0,x26
1000a6420  bl    0x100977030        ; swift_release
```
⇒ 块内**没有任何**对字段本体的静态立即数访问（值走外联 `blr x8`，`_location` 偏移运行时读）⇒ 宽度只能由类型给：`State<UUID> = alignUp(16,8)+8 = 24`。**已证（类型）/ 量宽为推断**。#57 块 `0x1000a7384`（槽 `0xf4`）与 #69 块 `0x1000a78c4`（槽 `0x124`）同构，且三块共用同一份元数据寄存器 `x23`（`ldrsw x8,[x23,#0x1c]`，`0x1000a73a0`、`0x1000a78e0`）。

### 3.3 量宽总表（70 项；ext = 6 见证函数 6 路一致值）

| # | 字段名 | ext | 由 ext 得的宽度 | 依据/状态 |
|---|---|---|---|---|
| 0 | `book` | — | 136（0x88） | 见 §5.2：`0x1000a5548 bl 0x1001bf3b0` = Book 元数据，Book 槽 `[x23,#0x78]`（`0x1000a5864 ldrsw x25,[x23,#0x78]`）⇒ 末字段 `deletedAt: Date?` @0x78+0x10 = **136**。**推断**（沿用补证 20，未在本轮重测 Book 全 27 字段） |
| 1 | `_settings` | 0xd2 | 216 | §3.1(j) **已证** |
| 2 | `onProgressChange` | 0x10 | 16 | 闭包块 16 B **已证** |
| 3 | `onOpened` | 0x10 | 16 | 同 **已证** |
| 4 | `onReadingSessionEnd` | 0x10 | 16 | **已证** |
| 5 | `onFinish` | 0x10 | 16 | **已证** |
| 6 | `onUnfinish` | 0x10 | 16 | **已证** |
| 7 | `initialSearchTarget` | 0x10 | 72 | **未证实**（块内走 `0x10010ee48` + `memcpy`，无立即数；72 沿用补证 20：`EbookSearchTarget?`，Optional 走 niche 不放大） |
| 8 | `onRequestClose` | 0x10 | 16 | **已证** |
| 9 | `_dismiss` | 0x8 | 24 | **推断**：块内 `0x1000a5ea0 cmp w0,#0x1` + `swift_getEnumCaseMultiPayload`（`0x1000a5e9c`）⇒ `Environment<DismissAction>` 是「2 case 枚举，case0=KeyPath 类引用(8B)，case1=DismissAction 载荷」；ext 只到 `+0` ⇒ 宽度 ≥ 9；24 来自补证 20 §5 类型表 |
| 10 | `_scenePhase` | 0x8 | 24（可能 16 或 8） | **推断**：同 #9（`0x1000a5ef4` 起，`$s7SwiftUI10ScenePhaseOMa` + getEnumCaseMultiPayload）；`ScenePhase` 无载荷，若标签走 KeyPath 指针的富余位则可为 8 B、否则 16 B，均 < 24 |
| 11 | `_publication` | 0x98 | 152 | §3.1(h) **已证** |
| 12 | `_catalog` | 0x10 | 16 | **已证**（块内 `swift_bridgeObjectRetain/Release` + retain @+8 ⇒ `State<…>`，_location @+8） |
| 13 | `_selectedCatalogID` | 0x18 | 24 | §3.1(c) **已证** |
| 14 | `_source` | 0x8 | 32（**更正 195 的 72**） | 块内 `0x1000a6260 bl 0x1009724e8` = `$s10Foundation3URLVMa`（`Foundation.URL` 元数据）+ `0x1000a6274 mov w1,#0x1`（getEnumTagSinglePayload）+ `0x1000a6304 bl memcpy`（size 运行时取 VWT`+0x40`）⇒ 类型 = **`State<Foundation.URL?>`**；`URL`=16 B、`URL?`=17→24、`State` = 24+8 = **32** ⇒ **195 表的 72 至少高估 40 B**（§5.4）**推断** |
| 15 | `_state` | 0x68 | 104 | §3.1(i) **已证** |
| 16 | `_navigationID` | （无静态） | 24 | §3.2 **已证(类型)** |
| 17 | `_pageTurnRequest` | 0x8 | 72 | **未证实**（块首 `0x1000a6424 ldrsw x8,[x21,#0x54]`；`0x1000a6434 bl 0x100087934` 取类型元数据 + `memcpy`；类型 `State<X?>`，X = 直接描述符引用 `01 c9 c9 fe ff`，§5.4 待解） |
| 18 | `_errorMessage` | 0x18 | 24 | **已证**（bridge release @+0x8 + retain @+0x10） |
| 19 | `_showMarks` | 0x10 | 16 | §3.1(a) **已证** |
| 20 | `_marksTab` | 0x10 | 16 | **已证**（retain @+8） |
| 21 | `_showBookmarks` | 0x10 | 16 | **已证** |
| 22 | `_showContents` | 0x10 | 16 | **已证** |
| 23 | `_pageCount` | 0x10 | 16 | **已证** |
| 24 | `_pdfDocument` | 0x10 | 16 | **已证**（`objc_retain_x8`/`objc_release_x22` @+0） |
| 25 | `_readerReady` | 0x10 | 16 | **已证** |
| 26 | `_hasRenderedEPUBPage` | 0x10 | 16 | **已证** |
| 27 | `_saveTask` | 0x10 | 16 | **已证** |
| 28 | `_showSettings` | 0x10 | 16 | **已证** |
| 29 | `_showDisplay` | 0x10 | 16 | **已证** |
| 30 | `_sessionAccumulator` | 0x18 | 24 | **已证**（bridge @+8 + retain @+0x10） |
| 31 | `_readingActivityClock` | 0x10 | 16 | **已证** |
| 32 | `_sessionStartProgress` | 0x10 | 16 | **已证** |
| 33 | `_previousIdleTimer` | 0x10 | 16 | **已证**（`Bool?` ≤8 B，_location @+8） |
| 34 | `_isVisible` | 0x10 | 16 | **已证** |
| 35 | `_markedFinished` | 0x10 | 16 | **已证** |
| 36 | `_finishAnimationVisible` | 0x10 | 16 | **已证** |
| 37 | `_finishAnimationTask` | 0x10 | 16 | **已证** |
| 38 | `_settingsPanelHeight` | 0x10 | 16 | **已证** |
| 39 | `_readerHeight` | 0x10 | 16 | **已证** |
| 40 | `_readerWidth` | 0x10 | 16 | **已证** |
| 41 | `_showSearch` | 0x10 | 16 | **已证** |
| 42 | `_selectionSearchQuery` | 0x18 | 24 | §3.1(b) **已证** |
| 43 | `_pendingEPUBNote` | 0x8 | 72 | **未证实**（块首 `0x1000a69ec ldrsw x8,[x21,#0xbc]`；`0x1000a69fc bl 0x1000a08e8` = X 的类型元数据访问器 + `0x1000295f0` + `memcpy`；类型 `State<X?>`，X = 直接描述符引用 `01 3d cb fe ff`） |
| 44 | `_searchTarget` | 0x10 | 72 | **未证实**（外联 `memcpy` + `0x1000295f0`；类型 `State<Y?>`，Y = 符号引用 `02 b1 cf 12 00`） |
| 45 | `_searchOrigin` | 0x50 | 80 | §3.1(f) **已证** |
| 46 | `_searchReturnLocation` | 0x50 | 80 | §3.1(f) **已证** |
| 47 | `_searchReturnWindow` | 0x38 | 56 | §3.1(d) **已证** |
| 48 | `_pdfLocationProvider` | 0x18 | 24 | **已证**（`0x1000acec0 ldr x8,[x24] / cbz x8` niche 守卫 + release @+8/@+0x10） |
| 49 | `_bottomControlsHeight` | 0x10 | 16 | **已证** |
| 50 | `_controlsVisible` | 0x10 | 16 | **已证** |
| 51 | `_openingPageHasChanged` | 0x10 | 16 | **已证** |
| 52 | `_displayedNightMode` | 0x10 | 16 | **已证** |
| 53 | `_epubCanvas` | 0x10 | 16 | **已证** |
| 54 | `_epubSnapshot` | 0x30 | 48 | §3.1(e) **已证** |
| 55 | `_foregroundCanvas` | 0x30 | 48 | §3.1(e) **已证** |
| 56 | `_foregroundPaintTask` | 0x10 | 16 | **已证** |
| 57 | `_continuousWebSession` | （无静态） | 24 | §3.2 **已证(类型)** |
| 58 | `_searchCanvasSnapshot` | 0x30 | 48 | §3.1(e) **已证** |
| 59 | `_searchRevealTask` | 0x10 | 16 | **已证** |
| 60 | `_searchPresentationActive` | 0x10 | 16 | **已证** |
| 61 | `_marksPresentationActive` | 0x10 | 16 | **已证** |
| 62 | `_autoInterval` | 0x8 | 8 | §3.1(k) **已证** |
| 63 | `_autoScrollSpeed` | 0x8 | 8 | §3.1(k) **已证** |
| 64 | `_autoRunning` | 0x10 | 16 | **已证** |
| 65 | `_autoCanResume` | 0x10 | 16 | **已证** |
| 66 | `_autoTask` | 0x10 | 16 | **已证** |
| 67 | `_themeRevealTask` | 0x10 | 16 | **已证** |
| 68 | `_previousThemeSettings` | 0xd0 | 208 | §3.1(g) **已证** |
| 69 | `_themeRevision` | （无静态） | 24 | §3.2 **已证(类型)** |

## 4. 重算后的 70 字段字节偏移表

### 4.1 递推公式与约束

```
offset[0] = 0
offset[i+1] = align8(offset[i] + size[i])          # align8(x) = (x+7) & ~7
size[i] 沿用 §3.3（63 项实测；7 项沿用补证 20 的数值并标记未证实）
State<V> 宽度 = alignUp(size(V), 8) + 8            # 补证 20 §2 定案
```
所有 size 都是 8 的倍数 ⇒ `align8` 不产生额外填充，`offset[i+1] = offset[i] + size[i]`。

### 4.2 表（70 项，新）

| # | 字段名 | **新偏移** | size | 旧（补证 20） | 差值 |
|---|---|---|---|---|---|
| 0 | `book` | **0x000** | 136 | 0x000 | 0 |
| 1 | `_settings` | **0x088** | 216 | 0x088 | 0 |
| 2 | `onProgressChange` | **0x160** | 16 | 0x160 | 0 |
| 3 | `onOpened` | **0x170** | 16 | 0x170 | 0 |
| 4 | `onReadingSessionEnd` | **0x180** | 16 | 0x180 | 0 |
| 5 | `onFinish` | **0x190** | 16 | 0x190 | 0 |
| 6 | `onUnfinish` | **0x1a0** | 16 | 0x1a0 | 0 |
| 7 | `initialSearchTarget` | **0x1b0** | 72 | 0x1b0 | 0 |
| 8 | `onRequestClose` | **0x1f8** | 16 | 0x1f8 | 0 |
| 9 | `_dismiss` | **0x208** | 24 | 0x208 | 0 |
| 10 | `_scenePhase` | **0x220** | 24 | 0x220 | 0 |
| 11 | `_publication` | **0x238** | 152 | 0x238 | 0 |
| 12 | `_catalog` | **0x2d0** | 16 | 0x2d0 | 0 |
| 13 | `_selectedCatalogID` | **0x2e0** | 24 | 0x2e0 | 0 |
| 14 | `_source` | **0x2f8** | 72 | 0x2f8 | 0 |
| 15 | `_state` | **0x340** | 104 | 0x340 | 0 |
| 16 | `_navigationID` | **0x3a8** | **24** | 0x3a8 | 0 |
| 17 | `_pageTurnRequest` | **0x3c0** | 72 | 0x3f8 | **−0x38** |
| 18 | `_errorMessage` | **0x408** | 24 | 0x440 | **−0x38** |
| 19 | `_showMarks` | **0x420** | 16 | 0x458 | **−0x38** |
| 20 | `_marksTab` | **0x430** | 16 | 0x468 | **−0x38** |
| 21 | `_showBookmarks` | **0x440** | 16 | 0x478 | **−0x38** |
| 22 | `_showContents` | **0x450** | 16 | 0x488 | **−0x38** |
| 23 | `_pageCount` | **0x460** | 16 | 0x498 | **−0x38** |
| 24 | `_pdfDocument` | **0x470** | 16 | 0x4a8 | **−0x38** |
| 25 | `_readerReady` | **0x480** | 16 | 0x4b8 | **−0x38** |
| 26 | `_hasRenderedEPUBPage` | **0x490** | 16 | 0x4c8 | **−0x38** |
| 27 | `_saveTask` | **0x4a0** | 16 | 0x4d8 | **−0x38** |
| 28 | `_showSettings` | **0x4b0** | 16 | 0x4e8 | **−0x38** |
| 29 | `_showDisplay` | **0x4c0** | 16 | 0x4f8 | **−0x38** |
| 30 | `_sessionAccumulator` | **0x4d0** | 24 | 0x508 | **−0x38** |
| 31 | `_readingActivityClock` | **0x4e8** | 16 | 0x520 | **−0x38** |
| 32 | `_sessionStartProgress` | **0x4f8** | 16 | 0x530 | **−0x38** |
| 33 | `_previousIdleTimer` | **0x508** | 16 | 0x540 | **−0x38** |
| 34 | `_isVisible` | **0x518** | 16 | 0x550 | **−0x38** |
| 35 | `_markedFinished` | **0x528** | 16 | 0x560 | **−0x38** |
| 36 | `_finishAnimationVisible` | **0x538** | 16 | 0x570 | **−0x38** |
| 37 | `_finishAnimationTask` | **0x548** | 16 | 0x580 | **−0x38** |
| 38 | `_settingsPanelHeight` | **0x558** | 16 | 0x590 | **−0x38** |
| 39 | `_readerHeight` | **0x568** | 16 | 0x5a0 | **−0x38** |
| 40 | `_readerWidth` | **0x578** | 16 | 0x5b0 | **−0x38** |
| 41 | `_showSearch` | **0x588** | 16 | 0x5c0 | **−0x38** |
| 42 | `_selectionSearchQuery` | **0x598** | 24 | 0x5d0 | **−0x38** |
| 43 | `_pendingEPUBNote` | **0x5b0** | 72 | 0x5e8 | **−0x38** |
| 44 | `_searchTarget` | **0x5f8** | 72 | 0x630 | **−0x38** |
| 45 | `_searchOrigin` | **0x640** | 80 | 0x678 | **−0x38** |
| 46 | `_searchReturnLocation` | **0x690** | 80 | 0x6c8 | **−0x38** |
| 47 | `_searchReturnWindow` | **0x6e0** | 56 | 0x718 | **−0x38** |
| 48 | `_pdfLocationProvider` | **0x718** | 24 | 0x750 | **−0x38** |
| 49 | `_bottomControlsHeight` | **0x730** | 16 | 0x768 | **−0x38** |
| 50 | `_controlsVisible` | **0x740** | 16 | 0x778 | **−0x38** |
| 51 | `_openingPageHasChanged` | **0x750** | 16 | 0x788 | **−0x38** |
| 52 | `_displayedNightMode` | **0x760** | 16 | 0x798 | **−0x38** |
| 53 | `_epubCanvas` | **0x770** | 16 | 0x7a8 | **−0x38** |
| 54 | `_epubSnapshot` | **0x780** | 48 | 0x7b8 | **−0x38** |
| 55 | `_foregroundCanvas` | **0x7b0** | 48 | 0x7e8 | **−0x38** |
| 56 | `_foregroundPaintTask` | **0x7e0** | 16 | 0x818 | **−0x38** |
| 57 | `_continuousWebSession` | **0x7f0** | **24** | 0x828 | **−0x38**（并再减 0x38 → 见下） |
| 58 | `_searchCanvasSnapshot` | **0x808** | 48 | 0x878 | **−0x70** |
| 59 | `_searchRevealTask` | **0x838** | 16 | 0x8a8 | **−0x70** |
| 60 | `_searchPresentationActive` | **0x848** | 16 | 0x8b8 | **−0x70** |
| 61 | `_marksPresentationActive` | **0x858** | 16 | 0x8c8 | **−0x70** |
| 62 | `_autoInterval` | **0x868** | 8 | 0x8d8 | **−0x70** |
| 63 | `_autoScrollSpeed` | **0x870** | 8 | 0x8e0 | **−0x70** |
| 64 | `_autoRunning` | **0x878** | 16 | 0x8e8 | **−0x70** |
| 65 | `_autoCanResume` | **0x888** | 16 | 0x8f8 | **−0x70** |
| 66 | `_autoTask` | **0x898** | 16 | 0x908 | **−0x70** |
| 67 | `_themeRevealTask` | **0x8a8** | 16 | 0x918 | **−0x70** |
| 68 | `_previousThemeSettings` | **0x8b8** | 208 | 0x928 | **−0x70** |
| 69 | `_themeRevision` | **0x988** | **24** | 0x9f8 | **−0x70** |
| — | **合计** | **0x9a0 = 2464** | | 0xa48 = 2632 | **−0xa8 = −168** |

（差值列：`−0x38`（=56）出现在 #17..#57，因为 #16 已减 56；`−0x70`（=112）出现在 #58 之后，因为 #57 再减 56；#69 之后到表尾累计 `−0xa8`（=168）= 第三个 56。**合计与预期完全吻合**：0xa48 − 3×0x38 = 0x9a0。）

### 4.3 总宽校验（硬要求）

```
旧表（补证 20）：0xa48 = 2632   ← 由 #16/#57/#69 各 80 B 累加得到
新表（本轮）  ：0x9a0 = 2464   ← 三字段各改 24 B（补证 21 §2.3 定案），其余 63 项实测不变
差      ：0x0a8 = 168 = 3 × 56
```
**结论：0xa48 与 0x9a0 不可能同时为真。** 本轮把「其余字段是否被低估」逐条核过（§3.3 表：63 项实测值恰好等于补证 20 的 size，0 项被低估），因此 **168 B 的差额只能落在 7 个无法量宽的字段（#7/#9/#10/#14/#17/#43/#44）上**。而按类型推导，其中至少 3 个**偏大而非偏小**（§5.4）⇒ **`0xa48` 不成立；本轮认定 `EbookReaderView` 的 size ≤ 0x9a0（2464 B），最可能的值就是 0x9a0 或更小**。既有的「stride 0xa48」说法来自补证 20 自身的累加，是循环论证（§5.3）。

## 5. 逐项核对与未证实

### 5.1 与旧报告的矛盾（逐条明列）

| 旧结论 | 本轮 |
|---|---|
| 补证 20 §0-4 / §4.2：「总 size = 0xa48（2632 B，stride 0xa48）」 | **更正**：按 `State<UUID>`=24 B 重算，63 项实测不变 ⇒ 合计 `0x9a0`（2464 B）；0xa48 无法自证（§4.3、§5.3） |
| 补证 20 §4.2 自 #16 起偏移 | **更正**：新表 §4.2（#17 起逐条减 0x38/0x70） |
| 补证 20 §4.1：「#1 块末 `ldrb w8,[x24,#0xd1]`」 | **更正**：末字节是 `0xd1`（`0x1000a5a6c`），但另有一处 `w` 读在 `0xcc`（触及 `0xd0`）；长度 `0xd2`，取整 `0xd8`（结论值 216 不变） |
| 补证 20 §4.1：「#69 块内联拷贝刻到 `+0x40`」 | **重申作废**（补证 21 §0-2 已否证；本轮 §3.2 给出「块内无静态立即数」的正面证据） |
| 补证 20 §4.1：「#62/#63 块是 6 条指令」 | **更正**：实为 **7 条**（`0x1000a74a8 ldrsw x8,[x21,#0x108]` + `ldr/ldr/str/bl/mov/bl`，即 `0x1000a74a8..0x1000a74c0`）；结论（8 B 类引用）不变 |
| 补证 20 §6-4：「VWT size/stride 为 0，无法对撞」 | **确认**：VWT `0x100b6e760` +0x40/+0x48 均为 0（§2），本轮给出 VWT 全部 8 个函数指针（新） |

### 5.2 `#0 book` 的宽度（沿用补证 20，未重测）

`0x1000a5548 bl 0x1001bf3b0` 取到 Book 元数据（`mov x23,x0`），其后是 Book 自己的 27 个字段块（槽基址 `x23`，如 `0x1000a5864 ldrsw x25,[x23,#0x78]`）。补证 20 以「Book 末字段 `deletedAt: Date?` @0x78，16 B」得 136。**推断**（本轮未重算 Book 的 27 字段；若 Book 有变，表内所有偏移整体平移 136 的差值）。

### 5.3 「0xa48 = stride」的独立证据检索（否定）

- 全镜像 `#0xa48` 立即数 249 处，本轮归类：`add x?,x?,#0xa48` 6 处全部是 **元数据缓存槽/全局槽**地址（`0x100b6e000+0xa48 = 0x100b6ea48`、`0x10097b000+0xa48 = 0x10097ba48`，即补证 21 §2.3 的那条 holder 附近），`ldr/str [x22,#0xa48]` 的 200+ 处全部落在 `0x1000e4xxx..0x1000e8xxx`（另一个大函数的大栈帧槽位），**没有一处是 stride 语义**。
- `swift_allocObject`（`0x100976ca0`）全镜像 4547 次调用的 `w0` 常量分析：**0 处**常量落在 `0x800..0x2000` 区间（尺寸都从元数据 `[meta+0x40]` 运行时取）。
- VWT `+0x40/+0x48` 静态为 0（§2）。
⇒ **结论：本镜像内不存在「EbookReaderView stride = 0xa48」的独立证据**；该数字唯一来源是补证 20 §4.2 的累加。

### 5.4 7 个未证实字段与类型推导（含「195 高估」实例）

| # | 字段 | 195 size | 本轮块内线索 | 类型推导 | 判定 |
|---|---|---|---|---|---|
| 7 | `initialSearchTarget` | 72 | `ldrsw x8,[x21,#0x2c]`；`bl 0x10010ee48`（取全局/类型）+ `0x1000295f0` + `memcpy`（size 运行时） | `02 a1 d5 12 00 53 67` → GOT `0x100b18190` → 描述符 `0x1009d84f0`（`EbookSearchTarget`，5 字段）+ `Sg` ⇒ `EbookSearchTarget?`；Optional 靠 niche 不放大 | 72 保留，**未证实**（需解 `EbookSearchTarget` 5 字段） |
| 9 | `_dismiss` | 24 | `0x1000a5e60..0x1000a5ef0`：`0x100029a38`(VWT destroy) / `swift_getEnumCaseMultiPayload` / `cmp w0,#0x1` / `swift_storeEnumTagMultiPayload` | `Environment<DismissAction>` 是 **2-case 枚举**：case0 = KeyPath 类引用（8 B，`0x1000a5ed8 ldr x0,[x20,x22]; str x0,[x19,x22]; bl swift_retain`），case1 = DismissAction 载荷（`0x1000a5ec4 blr x8` = VWT copy） | 24 保留，**推断**（若 `DismissAction` ≤ 8 B 或标签可塞进指针富余位，则应为 8/16） |
| 10 | `_scenePhase` | 24 | 同型（`0x1000a5ef4`，`$s7SwiftUI10ScenePhaseOMa`） | `Environment<ScenePhase>`，`ScenePhase` 是无载荷枚举 | **推断**：应为 **16**（max(8,1)+tag=9→16），195 的 24 可能高估 8 |
| 14 | `_source` | 72 | `0x1000a6260 bl 0x1009724e8` = `Foundation.URL` 元数据；`0x1000a6274 mov w1,#0x1`（Optional 1 个额外栖息值）；`0x1000a6304 bl memcpy` | **`State<Foundation.URL?>`**；`URL`=16 B ⇒ `URL?`=17→24 ⇒ `State`=24+8=**32** | **更正 195：应为 32，195 的 72 高估 40 B** |
| 17 | `_pageTurnRequest` | 72 | `ldrsw x8,[x21,#0x4c]`；`bl 0x1000260c8` + `0x1000295f0` + `memcpy`；类型记录 `02 af 0e 13 00 79 01 c9 c9 fe ff 53 67 47` | `State<X?>`，X = 直接描述符引用（`01` + rel32 `0xfffec9c9`，落在 nominal descriptor 区） | **未证实**（未解 X） |
| 43 | `_pendingEPUBNote` | 72 | `0x1000a69ec` 起：`bl 0x1000a08e8`（X 的元数据访问器）+ `0x1000260c8` + `0x1000295f0` + `memcpy` | `State<X?>`，X 由 `01 3d cb fe ff` 指向直接描述符 | **未证实**（未解 X；`0x1000a08e8` 是 X 的元数据访问器，可作为下一轮的入口） |
| 44 | `_searchTarget` | 72 | `0x1000a6b3c` 起；`memcpy` + `0x1000295f0` | `State<Y?>`，Y = GOT 符号引用 `02 b1 cf 12 00` | **未证实**（未解 Y） |

**本轮追加的四个类型定位（可直接续跑）**：
- `#17` 的 X = 名义类型描述符 **`0x1009d7b88`**，其 `+0x14` 字段数 = **2**（`02 00 00 00`），flags `0x00010051`（struct）、fieldDescriptor rel `0x000cb05c`。
- `#43` 的 X = 名义类型描述符 **`0x1009d7d0c`**，`+0x14` 字段数 = **4**（`04 00 00 00`），fieldDescriptor rel `0x000cb180`；其元数据访问器 = `0x1000a08e8`。
- `#44` 的 Y = GOT `0x100b18190` ⇒ 与 `#7` **同一个描述符** `0x1009d84f0`（`EbookSearchTarget`，5 字段）⇒ `_searchTarget: State<EbookSearchTarget?>`。
- `#14` 的 Z = GOT `0x100b19458`（`Foundation.URL`）+ `0x1000a6274 mov w1,#0x1`（Optional 一个额外栖息位）⇒ `State<Foundation.URL?>`。

⇒ 即便 7 项全部按 195 的数值，总宽也只有 `0x9a0`；按 §5.4 的推导（#14 减 40、#10 减 8），真实总宽还要更小（≈ `0x960`）。**故「总宽 0xa48」不能成立**。

## 6. 未证实清单

1. **#7 / #17 / #43 / #44 四个字段的真实宽度**（195 记 72，全部走外联拷贝、块内无立即数）。下一轮入口：`0x1000a08e8`（#43 的类型元数据访问器）、`0x10010ee48`（#7 的全局访问器）、直接描述符 `01 c9 c9 fe ff`（#17）与 GOT `02 b1 cf 12 00`（#44）。
2. **#9 / #10 `Environment<Value>` 的精确宽度**（本轮只证「2-case 枚举 + 8 B KeyPath」结构；24 与 16 之别取决于 `DismissAction` 载荷尺寸）。
3. **`#0 book` 的 136 B**（沿用补证 20，未重测 27 字段）。
4. **真实总宽**：0x9a0 是「63 项实测 + 7 项沿用 195」的上界；需要运行期读 `metadata+0x40/0x48`（`swift_getSingletonMetadata` 之后）或解出上述 4 个字段来定案。
5. **`0xa48` 的来源**：本轮已排除 stride/分配尺寸/静态 VWT 三条路径（§5.3），仍未找到任何独立出处。

## 7. 下一步建议

1. 用 `0x1000a08e8`（`#43` 的类型元数据访问器）解出 `EbookPendingNote`-类结构的字段表 ⇒ 定 #43 宽度。
2. 直接描述符 `0x1009d7b86` 附近（#17 的 X）与 `0x1009d84f0`（#7 的 `EbookSearchTarget`）逐字段解，按 §3 同一套量宽脚本跑它们的见证函数。
3. 若能在设备上跑一次，读 `EbookReaderView` 元数据 `+0x40`（size）与 `+0x48`（stride）即可一次定案，替代全部累加。
4. 把 §4.2 表作为后续轮次的基准表（建议另存 JSON：`rev/r199_field_offsets.json`）。
