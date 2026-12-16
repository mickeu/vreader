# TXT 分页补证 13：`TextReaderPageView` 构造者、参数与任务边界

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64；image base=`0x100000000`；下文地址均为 VA，fileoff=`VA-0x100000000`）。

**结论先行**：本轮把 `TextReaderPageView` 的 10 个 field record 从二进制逐项复核，字段名、`String` / `UIColor` / `Int` / `Array` 外壳均闭合；5 项复合 typeref 仍只有原始编码，**不能**改写成 `CGSize`、`ReaderSettings`、`Range`、closure 等源级类型。`0x1003a1c6c` 并不是“仅 alloc 一个未知页面对象”：它确实是一个 0x150-byte aggregate 的 ObjC 创建/配置路径，但经 `0x1003a5904` 取到的具体 ObjC 类、以及该 aggregate 是否就是 `TextReaderPageView`，当前仍无静态 type/witness 边，故构造者与成员逐项传参仍**未证实**。对任务，已直接确认样本含 `swift_task_create`，并在 `0x10020d548` 等处真实创建 task；但这些点与 `ReaderView +0x138/+0x13c/+0x144` 尚无同一对象 offset/store 边，不能称作三个 ReaderView task 字段的创建点，更不能宣称其调用真分页。真分页 `0x100245ddc` 的 direct caller 仍严格只有 `0x1002236a0`、`0x10035e508`。

---

## 一、`TextReaderPageView` type / field descriptor：10 字段逐项闭合，5 项复合类型不越界

### 1. nominal → field descriptor 链

| 事实 | 地址 / 原始字节 | 中文解释 |
|---|---|---|
| `TextReaderPageView` nominal descriptor | `__swift5_types[?] 0x100ac5660 → 0x1009db754` | `meta_all.json` 同时记录 `ptr=0x100ac5660, desc=0x1009db754, fielddesc=0x100aa8af8`。|
| stored field 数 | `0x1009db754: 51 00 00 00 f4 ff ff ff 24 09 fb ff 54 84 9d ff 94 d3 0c 00 0a 00 00 00` | `+0x10` 的有符号 relative `0x000cd394` 指到 `0x100aa8af8`；`+0x14=0x0a`，为 10。|
| field descriptor 头 | `0x100aa8af8: 60 45 fb ff 00 00 00 00 00 00 0c 00 0a 00 00 00` | `FieldRecordSize=0x0c`、`numFields=0x0a`。|
| 值类型边界 | descriptor flags=`0x51` | field record 的顺序是声明顺序；本轮未取得此值类型的固定 instance field-offset vector，不能把下表顺序伪称为 `+offset`。|

### 2. 10 条 field record 对齐表

每条记录为 `field-record VA`、`type-ref VA`、字段名 relative string；类型只按 typeref 中可直接读出的标准 mangling 写出。

| # | field record | 字段名及地址 | type-ref / 原文首段 | 已证实类型 | 未证实部分 |
|---:|---|---|---|---|---|
| 0 | `0x100aa8b08` | `text`，名串 `0x100a974d8` | `0x1009ea5de: 53 53 00` (`SS`) | `String` | 无。|
| 1 | `0x100aa8b14` | `settings`，`0x100a976ba` | `0x100a5d040: 02 87 b0 0b 00 00 79 01 a8 e6 f7 ff ...` | 仅有名 `settings` | 复合 typeref 含 symbolic reference；**未证实**为任意 `ReaderSettings`、binding 或 closure。|
| 2 | `0x100aa8b20` | `blockType`，`0x100a973a8` | `0x100a14584: 01 77 4b fc ff 00 01 19 49 fc ff ...` | 仅有名 `blockType` | **未证实**具体 enum/struct。|
| 3 | `0x100aa8b2c` | `title`，`0x100a974dd` | `0x1009ea5de: 53 53 00` | `String` | typeref 是 `SS`；不能写成 `String?`。|
| 4 | `0x100aa8b38` | `layoutWidth`，`0x100a97563` | `0x100a5cfe4: 02 0b 0d 0c 00 00 01 85 e7 f7 ff ...` | 仅有名 `layoutWidth` | **未证实**为 `CGFloat`、`Double`、`CGSize` 或任何页面尺寸结构。|
| 5 | `0x100aa8b44` | `pageTextRange`，`0x100a97604` | `0x100a5d00e: 02 21 14 0c 00 53 67 00 ...` | 仅有名 `pageTextRange` | **未证实**为 `Range`、`NSRange`、optional 及其元素类型。|
| 6 | `0x100aa8b50` | `textColor`，`0x100a976c3` | `0x1009ead8a: So7UIColorC` | `UIColor` | 无。|
| 7 | `0x100aa8b5c` | `backgroundColor`，`0x100a97702` | 同 `0x1009ead8a: So7UIColorC` | `UIColor` | 无。|
| 8 | `0x100aa8b68` | `annotations`，`0x100a976da` | `0x100a1cc9a: Say 02 42 b4 0f 00 47 00 ...` | `Array<未解元素>`（`Say...G` Array 外壳） | 元素 nominal type、是否页内/全书 annotation 均**未证实**。|
| 9 | `0x100aa8b74` | `absoluteStartOffset`，`0x100a975f0` | `0x1009ea59c: 53 69 00` (`Si`) | `Int` | 无。|

**严格结论。**

1. `text:String` 与 `absoluteStartOffset:Int` 是该值类型的真实输入字段；`title:String`、两个 `UIColor` 和 `annotations:Array<?>` 同样已由 field descriptor + typeref 闭合。
2. 复合项恰为 `settings`、`blockType`、`layoutWidth`、`pageTextRange`，以及 `annotations` 的元素类型；“5 项 composite”若按字段计数可包含 array-element 这一未解层。它们的原始 typeref 已保存于上表，**没有任一条可解为 closure 的直接证据**。
3. `settings` 字段名不是参数来源，更不是重分页调用边；`absoluteStartOffset`/`pageTextRange` 的名字也不是“已传给 CoreText”的证据。

### 3. `text` / `absoluteStartOffset` 到分页核心：本轮结论为未闭合

真分页候选 `0x100245ddc` 的全部静态 direct BL caller 复核为：

```asm
0x100223698  mov  x3,x20
0x10022369c  mov  w4,#0x40
0x1002236a0  bl   0x100245ddc

0x10035e500  mov  x3,x23
0x10035e504  mov  w4,#0x40
0x10035e508  bl   0x100245ddc
```

全量 `full.asm` 对 `0x100245ddc` 的命中仅以上两条 call 和函数入口本身。`0x1003a1c6c`、`0x1003a207c`、`0x1003a2f84`、`0x1003a2fcc` 均不含该 BL。故下列边均为**未证实**：

```text
TextReaderPageView.text                 ──?> 0x100245ddc
TextReaderPageView.absoluteStartOffset  ──?> 0x100245ddc
TextReaderPageView.annotations           ──?> 0x100245ddc / CoreText visibleRange
```

`annotations` 的已证事实只有 Array 形态和字段名；本轮没有取得读该字段、筛选 annotation、或绘制 annotation 的构造者 CFG，故其用途为**未证实**。

---

## 二、构造者与参数来源：已找到 representable wrapper 族，未把 producer 绑定到 `TextReaderPageView.init`

### 1. 0x150-byte aggregate 的创建 wrapper 与 update wrapper

| 入口 | 原始指令 | 可证实机器动作 | 不能越过的边界 |
|---|---|---|---|
| `0x1003a2f84` | `0x1003a2fa0 mov x0,sp; 0x1003a2fa4 mov w2,#0x150; 0x1003a2fa8 bl memcpy; 0x1003a2fb4 bl 0x1003a1c6c` | 把 `x20` 指向的 336-byte aggregate 拷至栈，调用创建/配置入口。 | aggregate nominal type、producer、与 `TextReaderPageView` 的关系均未证实。|
| `0x1003a2fcc` | `0x1003a2fe8 mov x0,sp; 0x1003a2ff0 mov w2,#0x150; 0x1003a2ff4 bl memcpy; 0x1003a3004 bl 0x1003a207c` | 同样复制 0x150 bytes，然后以两个显式参数进入更新入口。 | 同上。|
| direct caller 枚举 | branch-immediate 全段扫描：`0x1003a1c6c ← 0x1003a2fb4`；`0x1003a207c ← 0x1003a3004`；而 `0x1003a2f84`、`0x1003a2fcc` 无普通 direct `bl/b` caller | wrapper 可能从 witness/函数表/间接调用进入。 | “无 direct caller”不是“从 ReaderView.body 调入”的证明。|

### 2. `0x1003a1c6c`：ObjC alloc / message 链和 aggregate 消费

入口实际指令：

```asm
0x1003a1c88  mov x21,x20                    ; aggregate base
0x1003a1c8c  mov x19,x0
0x1003a1c90  bl  0x1003a5904
0x1003a1c94  bl  swift_getObjCClassFromMetadata
0x1003a1c98  bl  objc_allocWithZone
0x1003a1c9c  adrp x8,0x100b64000
0x1003a1ca0  ldr  x1,[x8,#0x548]
0x1003a1ca4  bl  objc_msgSend
...
0x1003a1cf4  mov w1,#0x160
0x1003a1cf8  mov w2,#7
0x1003a1cfc  bl  swift_allocObject
0x1003a1d04  add x0,x0,#0x10
0x1003a1d08  mov x1,x21
0x1003a1d0c  mov w2,#0x150
0x1003a1d10  bl  memcpy
```

**可证实解释。** `0x1003a1c6c` 先从 `0x1003a5904` 返回的 metadata 取得 ObjC class，再 alloc、发 selector 消息；随后为一个 size `0x160` 的 Swift object 分配空间，且从 `x21` 复制完整 0x150-byte aggregate 至对象 `+0x10`。

**类身份结论。** `0x1003a5904` 本身仅：

```asm
0x1003a590c adrp x0,0x100b68000
0x1003a5910 add  x0,x0,#0xe18
0x1003a5914 bl   objc_opt_self
0x1003a5918 mov  x1,#0
```

本轮无法从该 class reference 的 bind/relocation 还原为可读 class 名。因此“这里 alloc 的具体页面 UIView 是 `CoreTextPageUIView`/`ReaderSelectableTextView`”为**未证实**，不能写成结论。

### 3. 该路径具 UIViewRepresentable 证据，但尚不能命名 source witness

`0x1003a1c6c` 在完成 aggregate/Coordinator 状态替换后，直接调用 SwiftUI coordinator getter：

```asm
0x1003a1dbc mov x8,sp
0x1003a1dc0 bl  SwiftUI.UIViewRepresentableContext.coordinator...vg
0x1003a1dc4 ldr x19,[sp]
0x1003a1dcc ldr x1,[x8,#0x608]       ; selector
0x1003a1dd0 mov x0,x21
0x1003a1dd4 mov x2,x19
0x1003a1dd8 bl  objc_msgSend
```

这证实它消费 `UIViewRepresentableContext.coordinator`；不证实它就是某一 source 层的 `TextReaderPageView.updateUIView`。另有以下 protocol forwarding thunk：

```asm
0x1003a30cc bl 0x100414094
0x1003a30f4 b  SwiftUI.UIViewRepresentable...Inputs...FZ

0x1003a311c bl 0x100414094
0x1003a3144 b  SwiftUI.UIViewRepresentable...Inputs...FZ
```

它们说明邻近代码确实与 `UIViewRepresentable` requirement forwarding 相连；但没有把 `0x1003a2f84/0x1003a2fcc` 或 `0x1003a1c6c/0x1003a207c` 静态标为 `TextReaderPageView` 的 conformance slot。故：

```text
ReaderView.body → TextReaderPageView(...)                     未证实
TextReaderPageView memberwise init → 0x150 aggregate          未证实
0x1003a1c6c == TextReaderPageView.makeUIView                  未证实
0x1003a207c == TextReaderPageView.updateUIView                未证实
```

### 4. 不能伪造 memberwise init

搜寻结论：本样本 local symbols 没有可用 `TextReaderPageView.init` 符号；`0x1003a2f84/0x1003a2fcc` 无 direct caller；可见的 `swift_allocObject + memcpy` 位于 UIKit/Coordinator 侧的 reference-object 状态复制，并非值类型 memberwise init 的充分指纹。Swift 值类型 memberwise init 可以被内联或不以 `swift_allocObject` 实现。

因此本轮**没有找到并证明** `TextReaderPageView` 的 memberwise init，也**没有找到谁向该 init 分别传入 text/settings/blockType/title/layoutWidth/pageTextRange/colors/annotations/absoluteStartOffset**。这是明确负结论，而非“这些参数来自 ReaderView”的推测。

---

## 三、页面 UIView 与 CoreText：创建链已证实，具体 alloc 类仍未闭合；text/range 更新是另一条已知路径

### 1. Coordinator 的弱页面对象逻辑

`0x1003a1f34`：

```asm
0x1003a1f48 ldr x8,[...,#0x6c8]      ; runtime value=0x38
0x1003a1f50 ldr x19,[x20,x8]
0x1003a1f54 ldr x21,[...,#0x6d8]     ; runtime value=0x58
0x1003a1f5c add x0,x20,x21
0x1003a1f60 bl  swift_unknownObjectWeakLoadStrong
0x1003a1f68 cbz x19,0x1003a1f84
0x1003a1f6c cbz x2,0x1003a1fc0
...
0x1003a1fc8 adrp x8,0x100b66000
0x1003a1fcc ldr x0,[x8,#0x60]
0x1003a1fd0 bl  objc_allocWithZone
...
0x1003a2044 add x0,x20,x21
0x1003a2048 ldr x1,[sp,#8]
0x1003a204c bl  swift_unknownObjectWeakAssign
```

**事实。** Coordinator 的 `+0x38` 非零且 `+0x58` 弱槽为空时，该函数 alloc/init 一个 ObjC 对象并 weak-assign 回 `+0x58`；若已有对象则仅 release 强加载结果。此前 descriptor 已闭合 `+0x38=attributedSignature`、`+0x58=weak object`。

**未证实。** `0x100b66060` 是一个 ObjC classref relocation 槽；本轮未将其 class bind 名解析到 `CoreTextPageUIView`。所以它是“具体 ObjC 页面对象创建链”，不是“已验证 `CoreTextPageUIView` 创建链”。

### 2. 独立确认的 CoreText 页面更新/绘制路径

`CoreTextPageUIView` 类型字符串事实：`cstring 0x1009bf160: _TtC10txt_reader18CoreTextPageUIView`。其真实 field descriptor 名为 `attributedText, visibleRange, cachedFramesetter`（既有元数据链）。

更新函数 `0x1003a1308` 具有可复核数据流：

```asm
0x1003a1330 ldr x24,[x20,x23]                  ; old attributed object
0x1003a1334 cmp x24,x0
0x1003a133c mov x0,x22
0x1003a1340 bl  CTFramesetterCreateWithAttributedString
0x1003a134c ldr x9,[x20,x8]
0x1003a1350 str x0,[x20,x8]                    ; cached framesetter
0x1003a135c str x22,[x20,x23]                  ; attributed object
0x1003a1374 stp x21,x19,[x8]                   ; range pair
0x1003a137c ldr x1,[x8,#0x2b8]
0x1003a1380 mov x0,x20
0x1003a1394 b   objc_msgSend
```

绘制函数入口应从 `0x1003d5bb8` 计（`0x1003d5c50` 是其内部宽高检查分支，而**不是函数入口**）：

```asm
0x1003d5bb8 sub sp,sp,#0xb0
...
0x1003d5c6c bl  UIGraphicsGetCurrentContext
0x1003d5c94 bl  CGContextSetTextMatrix
0x1003d5cb4 bl  CGContextTranslateCTM
0x1003d5cc4 bl  CGContextScaleCTM
0x1003d5d0c bl  CTFramesetterCreateFrame
0x1003d5d14 bl  CTFrameGetVisibleStringRange
0x1003d5da8 bl  CTFrameDraw
```

这证明存在“attributed text + range → framesetter → redraw/绘制”的 CoreText 页面实现。**未证实** `TextReaderPageView.text` / `absoluteStartOffset` 如何生成上段的 attributed string / range，亦未证实真分页 `0x100245ddc` 的返回值是否调用 `0x1003a1308`。

---

## 四、ReaderView 三个 task 字段、真实 task 创建点与分页调用图

### 1. 字段名与当前可确认的 offset

`ReaderView` descriptor 链：`0x100ac5690 → 0x1009db8fc → 0x100aa8c60`；descriptor 头 `0x100aa8c60` 的 record count 是 `0x77`。`meta_all.json` 的连续字段名中有：

```text
... _readerSafeAreaTop, _readerSafeAreaBottom,
    _paginationTask, _preloadPaginationTask, _adjacentPaginationRequestKey,
    _settingsRepaginationTask, _paginationRequestID, ...
```

沿用已归档的 runtime offset 事实：

| ReaderView 字段 | 物理 offset | 目前证实 | 本轮仍未证实 |
|---|---:|---|---|
| `_paginationTask` | `+0x138` | field descriptor 中的真实字段名；既有 offset 映射 | Swift 类型、store/cancel 点、闭包入口、是否到 `0x100245ddc`。|
| `_preloadPaginationTask` | `+0x13c` | 字段名存在（注意该紧邻布局可能包含小尺寸/包装 layout，不能仅凭邻近 qword 断类型） | 物理 offset 的独立原始 vector/类型、store/cancel/分页边。|
| `_settingsRepaginationTask` | `+0x144` | field descriptor 中真实字段名；既有 offset 映射 | Swift 类型、settings 来源、store/cancel/分页边。|

### 2. `swift_task_create` 的正证据，不误认作 ReaderView 字段

样本 import 符号含 `swift_task_create`，其 stub 为 `0x1009770cc`。在阅读相关 text 区存在真实 task create 调用，例如：

```asm
0x10020d4e0 adrp x0,0x100b29000
0x10020d4e4 mov  w1,#0x20
0x10020d4e8 mov  w2,#7
0x10020d4ec bl   swift_allocObject
...
0x10020d534 adrp x3,0x100984000
0x10020d538 add  x3,x3,#0xf00
0x10020d53c sub  x1,x29,#0x98
0x10020d540 mov  x0,x21
0x10020d544 mov  x4,x24
0x10020d548 bl   swift_task_create
```

同一簇还有 `0x10020d5d4`、`0x10020d7b8`、`0x10020d844`、`0x10020da60`、`0x10020da98` 等 `swift_task_create` call。它们足以证明 app 的确以 Swift concurrency 创建 task；但调用现场没有 `ReaderView` nominal metadata、没有已闭合的 `xN+[0x138/0x13c/0x144]` store，也没有可追到这三字段的生命周期操作。

**结论：**不得把上述 task create 点命名为 `_paginationTask`、`_preloadPaginationTask` 或 `_settingsRepaginationTask` 的创建者。

### 3. task 簇与真分页的负证据

已展开的 `0x10020d548` 附近 task-create 簇中未出现：

```text
bl 0x100245ddc
bl 0x1002236a0
bl 0x10035e508
bl 0x100230ab8
```

而 `0x100230ab8` 的普通 direct caller仍只有 async wrapper：

```asm
0x100230a90 ldp x2,x3,[x22,#0x28]
0x100230a94 ldp x0,x1,[x22,#0x18]
0x100230a98 ldr x20,[x22,#0x10]
0x100230a9c mov w4,#1
0x100230aa0 bl  0x100230ab8
0x100230ab4 br  x0
```

并且 `0x100230ab8` 可见主体未含 `bl 0x100245ddc`。所以：

```text
ReaderView._paginationTask             ──?> 0x100245ddc  未证实
ReaderView._preloadPaginationTask      ──?> 0x100245ddc  未证实
ReaderView._settingsRepaginationTask   ──?> 0x100245ddc  未证实
ReaderPaginationJobs / 0x100230ab8     ──?> 0x100245ddc  未证实
```

### 4. 当前可复核调用图与实现伪代码

```text
已闭合
TextReaderPageView descriptor
  ├─ text:String, title:String
  ├─ textColor/backgroundColor: UIColor
  ├─ annotations: Array<?>
  └─ absoluteStartOffset: Int

0x1003a2f84 ──memcpy 0x150──> 0x1003a1c6c
  ├─ swift_getObjCClassFromMetadata → objc_allocWithZone → objc_msgSend
  └─ swift_allocObject(size 0x160) + memcpy aggregate(0x150)

0x1003a2fcc ──memcpy 0x150──> 0x1003a207c
  └─ Coordinator signatures / weak-page check

0x1002236a0 ─┐
              ├─ bl 0x100245ddc
0x10035e508 ─┘

未闭合（禁止补线）
ReaderView.body ──?> TextReaderPageView(...)
memberwise init ──?> 0x150 aggregate
TextReaderPageView.text/offset ──?> paginate/CoreText page range
ReaderView task slots ──?> swift_task_create closure ──?> paginate
Coordinator weak ObjC object ──?> CoreTextPageUIView
```

```c
// 只表达被指令证明的行为；非真实源级签名。
Object *createAndConfigure(void *arg0, const uint8_t aggregate[0x150]) {
    Class cls = swift_getObjCClassFromMetadata(metadata_from_0x1003a5904());
    Object *obj = objc_msgSend(objc_allocWithZone(cls), SEL_at_0x100b640548);
    void *box = swift_allocObject(/* metadata */, 0x160, 7);
    memcpy((uint8_t *)box + 0x10, aggregate, 0x150);
    // 后续 context/coordinator 和 ObjC messages；aggregate 字段语义未证实。
    return obj;
}

// 不能实现为既定事实：
// TextReaderPageView init(...) { ... }
// ReaderView startPaginationTask() { _paginationTask = Task { paginate(...) } }
```

### 待验证项与下一步建议

1. **conformance / witness 反解**：从 `TextReaderPageView` metadata 对应的 protocol-conformance record 建 requirement→witness 表；这是给 `0x1003a1c6c`、`0x1003a207c` 正确命名、并逆到 aggregate producer 的必要步骤。
2. **aggregate producer 回溯**：以 `0x1003a2f84/0x1003a2fcc` 的函数表地址、`blr` target、Swift capture descriptors 为锚，定位首个 0x150-byte aggregate 写入序列；再逐项对照 10-field descriptor，不能先假设 layout。
3. **ReaderView offset vector 原始复核**：导出 `+0x138/+0x13c/+0x144` 所属 offset slots 和 access function，再搜 `swift_task_create` 返回值的 store / cancellation destroy；只有同一 base-object 的 dataflow 才能绑定任务字段。
4. **页面类 bind 解码**：对 `0x100b66060` 的 ObjC classref relocation 解 bind symbol，并将 init selector、`CoreTextPageUIView` method list 与 `0x1003a1f34` 对齐。
5. **分页返回消费者**：从两个 direct caller 的 `x0/x1/x2` 返回值消费处向后展开，寻找到 `0x1003a1308` 或实际 UIView setter 的唯一可复核 call；在此以前不能声明分页完成刷新页面。
