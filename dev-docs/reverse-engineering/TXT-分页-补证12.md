# TXT 分页补证 12：宿主与分页的连接

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base=`0x100000000`；下列均为 VA，fileoff=`VA-0x100000000`）。

**结论先行**：`TextReaderPageView` 的 10 个 stored-field 名可由 `0x100aa8af8` field descriptor 闭合；能直接解出的类型是 `text:String`、`textColor/backgroundColor:UIColor`、`annotations:Array<未解元素>`、`absoluteStartOffset:Int`。`settings`、`blockType`、`title`、`layoutWidth`、`pageTextRange` 的 typeref 在该 descriptor 中存在，但本轮未能把各复合 typeref 完整还原为源级类型，不能擅自命名。`[1mTextReaderPageView` 到三条 representable witness 的静态表边仍未恢复；但有两条 0x150-byte aggregate wrapper 分别到 `0x1003a1c6c`（创建路径）及 `0x1003a207c`（更新/安装路径）。前者实际通过 `swift_getObjCClassFromMetadata→objc_allocWithZone→objc_msgSend` 构造 ObjC 页面对象，后者取 `UIViewRepresentableContext.coordinator` 并更新 Coordinator 签名槽。`0x100245ddc` 真分页函数仍仅有两处静态 direct caller；从现有 update 路径、`ReaderPaginationJobs` 的 `0x100230ab8` 路径均未得到到它的闭合调用边。ReaderView 的 `_paginationTask`、`_settingsRepaginationTask`、`_page` 都已由 field descriptor 证实名字，物理 offset 分别为既有 `+0x138/+0x144/+0x1f8`，但本轮未获得它们 store/cancel→分页调用的闭合数据流。

---

## 一、TextReaderPageView 的字段、类型证据与分页输入边界

### 1. nominal descriptor 与 10-field descriptor

| 事实 | 地址 / 原始字节或指令 | 中文解释 |
|---|---|---|
| nominal descriptor | `__swift5_types 0x100ac5660 → 0x1009db754` | 相对指针指向 `TextReaderPageView` nominal descriptor。|
| descriptor 字段数 | `0x1009db754: 51 00 00 00 f4 ff ff ff 24 09 fb ff 54 84 9d ff 94 d3 0c 00 0a 00 00 00` | `+0x14=0x0a`，即 10 个 stored fields；`+0x10` relative 指向 field descriptor `0x100aa8af8`。|
| field descriptor 头 | `0x100aa8af8: 60 45 fb ff 00 00 00 00 00 00 0c 00 0a 00 00 00` | field-record stride=`0x0c`、record count=`10`。|
| 类型性质 | descriptor flags `0x51` | 这是 Swift 值类型描述符；field record 声明次序不是对象实例的固定 `+offset` 表。|

### 2. 十字段：已解类型与严格未解项

下表的字段名来自 `0x100aa8b08` 起、每条 12-byte 的 field record；type reference 地址是 record `+4` 的相对指针解算结果。类型字符串仅在二进制直接提供时才写成具体类型。

| # | 字段名 | FieldRecord VA | type ref VA / 原始 typeref | 可证实类型 | 业务归类 |
|---:|---|---|---|---|---|
| 0 | `text` | `0x100aa8b08` | `0x1009ea5de: 53 53 00` (`SS`) | `String` | 文本输入。|
| 1 | `settings` | `0x100aa8b14` | `0x100a5d040`（首字节 `02 87 b0 0b 00 ...`，含 symbolic ref） | **未证实** | 名称证明它是 settings 输入；具体 `ReaderSettings`/值或绑定类型未证实。|
| 2 | `blockType` | `0x100aa8b20` | `0x100a14584`（`01 77 4b fc ff ...` 多个 symbolic ref） | **未证实** | 名称证明 block type 输入；具体 enum/struct 未证实。|
| 3 | `title` | `0x100aa8b2c` | `0x1009ea5de: SS` | `String` | 标题输入；本 record 的 typeref 是 `SS`，故不能写成 `String?`。|
| 4 | `layoutWidth` | `0x100aa8b38` | `0x100a5cfe4`（`02 0b 0d 0c 00 ...`，含 symbolic ref） | **未证实** | 名称表明布局宽度；是否 `CGFloat`/`Double` 未证实。|
| 5 | `pageTextRange` | `0x100aa8b44` | `0x100a5d00e`（`02 21 14 0c 00 53 67...`） | **未证实** | 名称表明页文本范围；是否 `Range`、`NSRange`、optional 均未证实。|
| 6 | `textColor` | `0x100aa8b50` | `0x1009ead8a: So7UIColorC` | `UIColor` | 文字颜色输入。|
| 7 | `backgroundColor` | `0x100aa8b5c` | `0x1009ead8a: So7UIColorC` | `UIColor` | 背景颜色输入。|
| 8 | `annotations` | `0x100aa8b68` | `0x100a1cc9a: Say ...` | `Array<元素类型未证实>` | 标注集合输入；`Say` 只闭合为 Swift Array 前缀。|
| 9 | `absoluteStartOffset` | `0x100aa8b74` | `0x1009ea59c: Si` | `Int` | 绝对起始偏移输入。|

**明确结论。**

1. `text`、`title`、`layoutWidth`、`pageTextRange`、`absoluteStartOffset` 的字段名说明该 View 接收文本、标题、几何、页范围和位置相关值；但字段名不是调用边，不能由此得出“某字段触发重分页”。
2. 颜色字段是 `UIColor`，而非 SwiftUI `Color`：直接依据为 `So7UIColorC`。这与 UIKit/CoreText 承载路径相容，但不构成 `CoreTextPageUIView` 已被该 representable 创建的证明。
3. 10 条 record 中无闭合为 closure 的类型；也无 `State`、`Binding`、`paginationTask` 名称。故“哪些字段是 closure”的答案是：**该 field descriptor 中没有已证实的 closure 字段；不能把任一未解复合 typeref 宣称为 closure。**
4. 由于值类型没有像 class metadata 一样的运行时 field-offset vector，本报告不把表中 #0..#9 写成 ABI `+0x`。

### 3. 已知 Coordinator 的输入消费与 View 字段之间的边界

`0x1003a207c` / `0x1003a1c6c` 均复制/消费 `0x150` 字节 aggregate，并从其 `+0x130`、`+0x140` 取双字值：

```asm
0x1003a1d48  ldp x0,x1,[x21,#0x130]
0x1003a1d58  ldp x22,x23,[x20,x8]       ; x8 从 [0x100b7c6c8]=0x38
0x1003a1d5c  stp x0,x1,[x8]
...
0x1003a1d74  ldp x0,x1,[x21,#0x140]
0x1003a1d80  add x8,x20,x8              ; [0x100b7c6d0]=0x48
0x1003a1d88  stp x0,x1,[x8]
```

这是 aggregate→Coordinator 的真实数据流；**不是** `TextReaderPageView` 十字段逐项 ABI 映射。当前未有 aggregate metadata 或 value-witness 将它绑定到 `TextReaderPageView` 的 field layout，故不得称 `+0x130=pageTextRange`、`+0x140=textColor`，也不得称 `settings` 被直接写入 Coordinator。

---

## 二、Representable 三 witness：已定位的创建/更新簇，及未闭合的 witness 表

### 1. 真正可复核的三段入口形态

| 入口 | 原始指令/地址 | 可证实行为 | 源级 witness 名称 |
|---|---|---|---|
| `0x1003a1c6c` | `0x1003a1c90 bl 0x1003a5904; 0x1003a1c94 bl swift_getObjCClassFromMetadata; 0x1003a1c98 bl objc_allocWithZone; 0x1003a1ca4 bl objc_msgSend` | 从 metadata 获取 ObjC class、alloc、再向对象发消息；随后保存 aggregate 部分。 | **未证实**（可称“ObjC 页面对象创建路径”，不能硬命名 `makeUIView`）。|
| `0x1003a207c` | `0x1003a20ac ldrb w2,[x20,#0xf0]`；`0x1003a2148..0x1003a21c8` 写三个 signature 槽；`0x1003a21cc bl 0x1003a1f34` | 消费 aggregate，安装/替换 Coordinator 三签名，并进入弱页面对象检查。 | **未证实**（可称“Coordinator 更新/安装路径”，不能硬命名 `updateUIView`）。|
| `0x1003a1c4c` | `0x1003a1c54 adrp x0,0x100b68000; 0x1003a1c58 add x0,x0,#0xbd0; 0x1003a1c5c bl objc_opt_self; 0x1003a1c60 mov x1,#0; ret` | 返回一个 ObjC 类对象及零值第二返回位。 | **未证实**（可能是 metadata accessor/类获取 thunk；未获 witness-table 边）。|

`0x1003a2f84` 与 `0x1003a2fcc` 分别是上述前两段的 0x150-byte copy wrapper：

```asm
; 0x1003a2f84：拷贝后调 0x1003a1c6c
0x1003a2fa0  mov x0,sp
0x1003a2fa4  mov w2,#0x150
0x1003a2fa8  bl memcpy
0x1003a2fb4  bl 0x1003a1c6c

; 0x1003a2fcc：拷贝后调 0x1003a207c
0x1003a2fe8  mov x0,sp
0x1003a2ff0  mov w2,#0x150
0x1003a2ff4  bl memcpy
0x1003a3004  bl 0x1003a207c
```

**解释。** 机器层已经存在“构造 ObjC 页面对象”的分支和“更新/安装 Coordinator 状态”的分支；它们的 aggregate 传入规模相同（336 bytes），符合同一 representable 族的结构特征。但是 Swift protocol conformance/witness record 尚未从 `__swift5_proto` / `__swift5_protocol_conformances` 解码到这四个入口，因此以下映射全部仍为**未证实**：

```text
0x1003a1c6c  == TextReaderPageView.makeUIView(_:)
0x1003a207c  == TextReaderPageView.updateUIView(_:context:)
0x1003a1c4c  == TextReaderPageView.makeCoordinator()
任何特定入口 == dismantleUIView(_:coordinator:)
```

### 2. update 簇确实读取 UIViewRepresentableContext.coordinator

在 `0x1003a1d9c..0x1003a1ddc`：

```asm
0x1003a1db8  mov x8,sp
0x1003a1dbc  mov x20,x19
0x1003a1dc0  bl  0x100973868   ; 导入符号：SwiftUI.UIViewRepresentableContext.coordinator...vg
0x1003a1dc4  ldr x19,[sp]
0x1003a1dcc  ldr x1,[x8,#0x608] ; selector ref
0x1003a1dd0  mov x0,x21
0x1003a1dd4  mov x2,x19
0x1003a1dd8  bl  0x100976964   ; objc_msgSend
```

**解释。** 该更新簇调用 SwiftUI `UIViewRepresentableContext.coordinator` getter，拿到的 coordinator 放在 `x19` 并作为 ObjC 消息第三参数传递。此为“representable context 被实际消费”的正证据；仍不足以从 Swift ABI 确定 source method 的名字或 owning nominal type。

### 3. Coordinator 的页面对象创建/弱缓存（连接到 UIKit，而非直接连到分页）

`0x1003a1f34`：

```asm
0x1003a1f48  ... ldr x8,[...,#0x6c8]     ; 值为 0x38
0x1003a1f50  ldr x19,[x20,x8]
0x1003a1f54  ... ldr x21,[...,#0x6d8]    ; 值为 0x58
0x1003a1f5c  add x0,x20,x21
0x1003a1f60  bl swift_unknownObjectWeakLoadStrong
0x1003a1f68  cbz x19,0x1003a1f84
0x1003a1f6c  cbz x2,0x1003a1fc0
...
0x1003a1fc8  ... ldr x0,[...,#0x60]
0x1003a1fd0  bl objc_allocWithZone
...
0x1003a2044  add x0,x20,x21
0x1003a204c  bl swift_unknownObjectWeakAssign
```

**解释。** `+0x38`（已有字段名 `attributedSignature`）为非零而 `+0x58` 弱槽无对象时，函数 alloc/init 一个 ObjC 对象并 weak-assign 回 `+0x58`。这闭合了 Coordinator→弱 UIKit 对象缓存的连接。`objc_allocWithZone` 的 classref 还未由 relocation/class list 解为 `CoreTextPageUIView`，故该对象具体类仍为**未证实**；不能把它当作 `CoreTextPageUIView` 或 `ReaderSelectableTextView` 写死。

### 4. 谁构造 TextReaderPageView：本轮结果

**未证实。** 全量 `full.asm` 的普通直接 branch 检索只见：

```text
0x1003a2fb4  bl 0x1003a1c6c
0x1003a3004  bl 0x1003a207c
```

而未见对 `0x1003a2f84` / `0x1003a2fcc` 的普通 direct `bl` / `b` caller，也没有 method descriptor 将该 aggregate producer 标为 `ReaderView.body` 或 `TextReaderPageView.init`。这与 SwiftUI closure/witness/indirect dispatch 相容，但“相容”不等于证据。故 `ReaderView body → TextReaderPageView(...)` 和十几何字段的具体取值来源全部**未证实**。

---

## 三、分页函数、Jobs 与 update 路径：直接边、负证据与调用图

### 1. `0x100245ddc` 真分页函数的直接 caller 仍只有两处

`full.asm` 中 `bl 0x100245ddc` 的命中为：

```asm
; A：所在函数入口 0x100223398
0x10022368c  ldur x0,[x29,#-0x90]
0x100223690  mov  x1,x22
0x100223694  mov  x2,x23
0x100223698  mov  x3,x20
0x10022369c  mov  w4,#0x40
0x1002236a0  bl   0x100245ddc
0x1002236a4  mov  x19,x0
0x1002236a8  mov  x26,x1
0x1002236ac  stur x2,[x29,#-0x98]

; B：0x10035e508 所在大型函数
0x10035e4f8  mov x1,x24
0x10035e4fc  mov x2,x19
0x10035e500  mov x3,x23
0x10035e504  mov w4,#0x40
0x10035e508  bl  0x100245ddc
0x10035e510  stur x0,[x8,#-0x100]
0x10035e514  mov x25,x1
0x10035e51c  stur x2,[x8,#-0x100]
```

**解释。** 两 caller 以同一寄存器 ABI 调 `0x100245ddc`，并消费至少 `x0/x1/x2` 三个机器字返回值。这是“真分页函数存在且这两点为直接调用方”的闭合结论。函数开头 `0x100245dfc stp x2,x4,[x29,#-0xb0]`、`0x100245e00 mov x19,x3`、`0x100245e08 mov x22,x0` 也与五参数入口一致。

A 到达真分页前存在门控：

```asm
0x100223668  cmp x22,x0
0x10022366c  b.eq 0x1002238c4
0x100223670  cmp x23,#1
0x100223674  b.lt 0x1002238c4
...
0x1002236a0  bl 0x100245ddc
```

这只能证明比较失败会避开该 call；`x22/x23` 的业务语义（页号、范围长度、缓存结果等）尚未恢复，不能命名。

### 2. 从 representable update 到真分页：未闭合

`0x1003a1c6c`、`0x1003a207c`、`0x1003a1f34` 及 `0x1003a2f84/0x1003a2fcc` 的直接 BL 序列中，没有：

```text
bl 0x100245ddc
bl 0x1002236a0
bl 0x10035e508
```

同时，`0x100245ddc` 的两处 direct caller 也不是上述 representable 入口。故：

```text
TextReaderPageView update/Coordinator  ──?> 0x100245ddc
```

是**未证实**；不能把 UIColor/text/size 更新自动等同为同步重分页。已闭合的是 Coordinator 状态更新和弱页面对象的创建/缓存，不是 paging invocation。

### 3. `ReaderPaginationJobs` 及 `0x100230ab8`：异步桥接入口，不是已证分页 call

metadata 事实：

| 项 | 证据 | 解释 |
|---|---|---|
| `ReaderPaginationJobs` descriptor | `0x100ac5460 → 0x1009d9990 → fielddesc 0x100aa646c` | nominal type 存在。|
| fields | `0x100aa646c` 对应已解析字段 `$defaultActor, jobs` | 只证 actor/jobs 存储字段名。|
| 异步 wrapper | `0x100230a7c..0x100230ab4` | 从 continuation `x22` 取参数后 `0x100230aa0 bl 0x100230ab8`，末尾 `br x0` 恢复 continuation。|
| 主段入口 | `0x100230ab8`：`stur w4,[x29,#-0xa4]`、保存 `x0..x3`，随后 `Foundation.UUID...VMa` | 确为有 task/continuation 外形的 Swift 函数段。|

原始 wrapper：

```asm
0x100230a90  ldp x2,x3,[x22,#0x28]
0x100230a94  ldp x0,x1,[x22,#0x18]
0x100230a98  ldr x20,[x22,#0x10]
0x100230a9c  mov w4,#1
0x100230aa0  bl 0x100230ab8
0x100230aa4  ldr x0,[x22,#8]
0x100230ab4  br x0
```

**负证据。** `0x100230ab8` 及已展开的可见主体段没有 `bl 0x100245ddc`、`bl 0x1002236a0` 或 `bl 0x10035e508`。另，`0x100230ab8` 的普通 direct caller在 `full.asm` 中就是该 `0x100230aa0` wrapper。故 `ReaderPaginationJobs → 0x100245ddc` 仍为**未证实**；不能因名字含 Pagination 就宣布连接成立。

### 4. `0x100245530` 的边界

`0x100245530` 不是本轮能独立确认的“分页函数入口”。`full.asm` 显示其前连续指令属于前一段，`0x100245ddc` 才出现新函数保存序言：

```asm
0x100245520  str xzr,[x19,#0x118]
0x100245524  mov x25,#0
0x100245528  str xzr,[x19,#0xa0]
0x10024552c  str xzr,[x19,#0x48]
0x100245530  adrp x27,0x100b1d000
...
0x100245ddc  stp x28,x27,[sp,#-0x60]!
```

因此本轮只将 `0x100245ddc` 作为带两个直接 caller 的分页核心候选；`0x100245530` 的函数边界/独立调用关系**未证实**，不把它计为额外分页触发点。

---

## 四、ReaderView 重分页状态、`_page` 字段与可实现边界

### 1. ReaderView 相关字段名及物理 offset

`ReaderView` metadata 链：`0x100ac5690 → descriptor 0x1009db8fc → fielddesc 0x100aa8c60`。field descriptor 原始头：

```text
0x100aa8c60: 44 47 fb ff 00 00 00 00 00 00 0c 00 77 00 00 00
```

其中 `0x77=119`，表明有 119 条声明字段。`meta_all.json` 从该 field descriptor 解出的连续字段名包含：

```text
... _readerSafeAreaTop, _readerSafeAreaBottom,
    _paginationTask, _preloadPaginationTask, _adjacentPaginationRequestKey,
    _settingsRepaginationTask, _paginationRequestID, ...
...
    _didLogFirstStablePage, _page
```

既有 offset-vector 结论（本轮沿用且未篡改）如下：

| ReaderView 字段 | 已记录物理偏移 | 能确认的事实 | 本轮未闭合的部分 |
|---|---:|---|---|
| `_paginationTask` | `+0x138` | runtime field-offset 映射已归档；名称来自第 75 条（0-based 74）field record。 | 任务具体 type、创建/cancel store、是否调用 `0x100245ddc` 均未证实。|
| `_settingsRepaginationTask` | `+0x144` | runtime field-offset 映射已归档；名称来自第 78 条（0-based 77）field record。 | 任务具体 type、settings 变化源、是否重新发起分页均未证实。|
| `_page` | `+0x1f8` | 最后一个 field record 的字段名，且已归档 runtime offset。 | 类型、写入点、是否为当前页号/页面对象/分页结果均未证实。|

**特别说明：** field descriptor 宣告的是 `ReaderView` 的声明顺序；上表偏移来自既有 ReaderView offset 证据。当前没有发现能将 `ReaderView+0x138/+0x144/+0x1f8` 的 `ldr/str` 连到 `0x100245ddc` 的同一 CFG/调用链。因此“settings 改变→`_settingsRepaginationTask`→真分页”是合理的待验假设方向，却不是可写成事实的结论。

### 2. 宿主—分页现状调用图

```text
已闭合
TextReaderPageView descriptor (10 fields)
  ├─ text:String / title:String / colors:UIColor / annotations:Array<?> / offset:Int
  └─ 其余复合 typeref 待解

0x1003a2f84 ──memcpy 0x150──> 0x1003a1c6c
  └─ getObjCClassFromMetadata → objc_allocWithZone → objc_msgSend

0x1003a2fcc ──memcpy 0x150──> 0x1003a207c
  ├─ 写 Coordinator +0x28/+0x38/+0x48
  ├─ UIViewRepresentableContext.coordinator getter
  └─ 0x1003a1f34：弱 ObjC 页面对象按需创建/缓存

0x1002236a0 ─┐
              ├─ bl 0x100245ddc（真分页核心候选）
0x10035e508 ─┘

未闭合（不得补线）
ReaderView.body ──?> TextReaderPageView(...)
TextReaderPageView UIViewRepresentable witness table ──?> 0x1003a1c6c/0x1003a207c/0x1003a1c4c
update/coordinator ──?> 0x100245ddc
ReaderPaginationJobs / 0x100230ab8 ──?> 0x100245ddc
ReaderView+0x138/+0x144 ──?> 0x100245ddc
ReaderView._page(+0x1f8) ──?> 当前页面/页码/分页结果
Coordinator weak object ──?> CoreTextPageUIView（具体类仍未证）
```

### 3. 可实现伪代码（仅表达已证实机器动作）

```c
// 不是源级签名；aggregate 真实 nominal type 未证实。
Object *create_page_object_from_aggregate(const uint8_t in[0x150], void *ctx) {
    Object *page = objc_allocWithZone(swift_getObjCClassFromMetadata(/* 0x1003a5904 */));
    // 0x1003a1c6c 后续复制 aggregate 的部分；各字段语义未证实。
    return objc_msgSend(page, /* selector ref 0x100b640548 */);
}

void update_coordinator_from_aggregate(Coordinator *c, const uint8_t in[0x150],
                                       UIViewRepresentableContext ctx) {
    // +0x130、+0x140 为 aggregate 内双字值；业务字段类型未证实。
    c->attributedSignature = pair_at(in, 0x130);  // c+0x38
    c->colorSignature      = pair_at(in, 0x140);  // c+0x48
    ensure_weak_page_object(c);                    // 0x1003a1f34
    Object *coord = UIViewRepresentableContext_getCoordinator(ctx);
    objc_msgSend(/* object */, /* selector */, coord);
}

// 以下函数调用关系未证，故不应实现为已还原算法：
// ReaderView.settingsChanged -> cancel/start _settingsRepaginationTask -> paginate(...)
```

### 待验证项与下一步建议

1. **witness table 闭合**：解析 `TextReaderPageView` 的 protocol conformance 记录，按 relative requirement/witness slots 找到 `UIViewRepresentable` 三或四项实现地址；只有此步完成后才能将 `0x1003a1c6c`、`0x1003a207c` 命名为 make/update/dismantle。
2. **View 构造者**：对复制 0x150 aggregate 的 producer 做 `blr` / closure invoke 回溯，找第一条构造该 aggregate 的 store；同时验证是否来自 `ReaderView.body`。
3. **Task 物理 xref**：以 ReaderView runtime offset `+0x138/+0x144/+0x1f8` 为锚搜索 `swift_beginAccess` 后的 load/store，再向 closure/context invoke 展开；重点验证其是否到 `0x1002236a0` 或 `0x10035e508`。
4. **Jobs continuation**：继续恢复 `0x100230ab8` 内动态 `blr` 和 async continuation 目标；只有出现到两个 direct caller 或 `0x100245ddc` 的可复核边，才可宣布 Jobs 驱动真分页。
5. **页面对象 classref**：解 `0x1003a1f34` 的 `objc_allocWithZone` class reference 及 selector refs，确认弱缓存对象是否 `CoreTextPageUIView`，并再查该对象设置 attributed text/range 后的 redraw 路径。
