# 静页阅读 txt-reader 1.2.10：PDF 进度链专项（第105轮）

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；所有地址为 VA，换算关系 `fileoff = VA - 0x100000000`。本报告严格区分已证实与未证实；没有运行时断点结果。

## 一、`EbookReaderView` 字段表与目标字段

### 1.1 类型、字段描述符及字段数量

**已证实：** `meta_all.json` 的 concrete metadata 项为：

```text
metadata = 0x100ac5230
nominal descriptor = 0x1009d7d74
field descriptor = 0x100aa3018
name = EbookReaderView
field count = 70
```

字段描述符头部的原始字节位于 `0x100aa3018`：

```text
ea 81 f4 ff 00 00 00 00 00 00 0c 00 46 00 00 00
```

其中 `0x0a..0x0b = 0x000c` 为 FieldRecord 大小 12，`0x0c..0x0d = 0x0046`，即 70 条 field record。故不是“119?”：**本类型反射字段表为 70 项**。

**已证实的声明顺序（0-based）：**

```text
00 book                         01 _settings
02 onProgressChange             03 onOpened
04 onReadingSessionEnd          05 onFinish
06 onUnfinish                   07 initialSearchTarget
08 onRequestClose               09 _dismiss
10 _scenePhase                  11 _publication
12 _catalog                     13 _selectedCatalogID
14 _source                      15 _state
16 _navigationID                17 _pageTurnRequest
18 _errorMessage                19 _showMarks
20 _marksTab                    21 _showBookmarks
22 _showContents                23 _pageCount
24 _pdfDocument                 25 _readerReady
26 _hasRenderedEPUBPage         27 _saveTask
28 _showSettings                29 _showDisplay
30 _sessionAccumulator          31 _readingActivityClock
32 _sessionStartProgress        33 _previousIdleTimer
34 _isVisible                   35 _markedFinished
36 _finishAnimationVisible      37 _finishAnimationTask
38 _settingsPanelHeight         39 _readerHeight
40 _readerWidth                 41 _showSearch
42 _selectionSearchQuery        43 _pendingEPUBNote
44 _searchTarget                45 _searchOrigin
46 _searchReturnLocation        47 _searchReturnWindow
48 _pdfLocationProvider         49 _bottomControlsHeight
50 _controlsVisible             51 _openingPageHasChanged
52 _displayedNightMode          53 _epubCanvas
54 _epubSnapshot                55 _foregroundCanvas
56 _foregroundPaintTask         57 _continuousWebSession
58 _searchCanvasSnapshot        59 _searchRevealTask
60 _searchPresentationActive    61 _marksPresentationActive
62 _autoInterval                63 _autoScrollSpeed
64 _autoRunning                 65 _autoCanResume
66 _autoTask                    67 _themeRevealTask
68 _previousThemeSettings       69 _themeRevision
```

**解释：** 这是反射 descriptor 的声明顺序，不是固定内存偏移。Swift resilient struct 的实际偏移须由运行时 field-offset vector 解出；在没有该 vector 实值及初始化现场时，不能把第 N 项写成固定 `view + imm`。

### 1.2 `onProgressChange` 的 ABI 与已证实 caller

**已证实：** 在文本 `ReaderView` 域存在共同进度保存函数 `0x10013e794`。其入口直接接收：

```asm
0x10013e7b8  stur w2,[x29,#-0xb8]
0x10013e7bc  stur x1,[x29,#-0xb0]
0x10013e7c0  fmov d8,d0
```

即 ABI 形态为 `(Double in d0, machine-word in x1, 1-bit/Int flag in w2)`。**此函数不能仅凭名字自动等同 `EbookReaderView.onProgressChange` 的 closure body。**

两个已证实 caller：

```asm
; 0x10017f460（外来候选值在 d0）
0x10017f4b8  fmov d0,d8
0x10017f4bc  mov  x1,#0
0x10017f4c0  mov  w2,#1
0x10017f4c4  bl   0x10013e794

; 0x100180180（保存输入 d0/x0/x1）
0x1001801d8  add  x0,x20,x8
0x1001801dc  and  w2,w19,#1
0x1001801e4  fmov d0,d8
0x1001801e8  mov  x1,x21
0x1001801ec  bl   0x10013e794
```

中文解释：第一个适配器固定传递空 machine-word 与真 flag；第二个透传一个 word 并取另一个输入的 bit 0。两者到 `0x10013e794` 的调用边已闭合。

**未证实：**

* `EbookReaderView.onProgressChange` 的 Swift 源码 closure 类型签名；
* 该字段实际装入的函数地址是否为 `0x10013e794`、`0x10017f460` 或 `0x100180180`；
* PDF 的 page-change closure 是否调用此字段；
* 上述 caller 的 UI 事件名。

理由：`0x100164fb0` 所引用的 descriptor 是 `0x1009d89c0`，其 name-relative pointer 解为 `ContentView`，并非 `EbookReaderView` descriptor `0x1009d7d74`。因此不能把 `0x10013e794` 的 `ReaderView/ContentView` 状态域证据冒充成 `EbookReaderView` 字段调用证据。

### 1.3 `_pdfDocument`、`_pageCount`、`_saveTask`、`_pdfLocationProvider` 与 `_continuousWebSession`

**已证实：** 上述五个目标项分别是 70 项声明表中的 #24、#23、#27、#48、#57（见 1.1）。这证明类型有这些 state/storage 字段，不证明其物理偏移、具体 Swift 泛型类型或读写点。

**未证实：**

* `_pdfDocument` 的 concrete 类型及其赋值点；
* `_pageCount` 的 concrete 数值类型、它是否用于 PDF 分母、读写点；
* `_saveTask` 是否是 `Task<Void, Never>?`，是否用于防抖或取消；
* `_pdfLocationProvider` 的 closure 参数/返回类型；
* `_continuousWebSession` 是否为连续滚动 WebKit session、与 Markdown 的调用关系。

唯一可审计的 task 相关反汇编不能归属此字段：`0x1000c231c..237c` 见 `swift_task_alloc`，并将任务 frame 写到 `x22+0x10`：

```asm
0x1000c234c  ldr w0,[x8,#0xc64]
0x1000c2350  bl  swift_task_alloc
0x1000c2358  str x0,[x22,#0x10]
```

该对象类型/`x22` 到 `EbookReaderView._saveTask` 的数据边没有恢复，故不能命名为 `_saveTask`。

## 二、PDF 位置提供者：ReadOnlyPDFView 的闭合链

### 2.1 `ReadOnlyPDFView.onLocationProvider` 被装入 coordinator 并被页变 closure 调用

**已证实：** `ReadOnlyPDFView` 的 metadata 为 `0x100ac5244`，descriptor `0x1009d7e34`，其 field descriptor 声明第 5 项为 `onLocationProvider`。`updateUIView` 读取其 field-offset vector 的 `#0x30` 项，取出 closure pair，并写入 coordinator 的动态位置：

```asm
0x100078e80  ldrsw x8,[x25,#0x30]
0x100078e84  add   x8,x27,x8
0x100078e88  ldp   x9,x0,[x8]             ; source function/context
0x100078e90  ldr   x8,[0x100b6dd80]
0x100078e94  add   x8,x21,x8
0x100078e9c  stp   x9,x0,[x8]             ; coordinator destination
```

之后 `PDFViewPageChangedNotification` 关联 closure `0x100078a44` 作 optional invoke：

```asm
0x100078b30  ldr x8,[0x100b6dd80]
0x100078b38  add x8,x19,x8
0x100078b3c  ldr x21,[x8]                 ; closure function
0x100078b40  cbz x21,0x100078b60
0x100078b44  ldr x20,[x8,#8]              ; closure context
0x100078b48  mov x0,x20
0x100078b4c  bl  swift_retain
0x100078b50  blr x21
```

中文解释：`0x100b6dd80` 是 `ReadOnlyPDFView.onLocationProvider` 在 coordinator 内的 closure-pair 存储位置；页变化后会调用该 closure，调用显式参数只有 context（`x0`），故当前直接证据支持其调用签名为 `() -> ...` 或无 Swift 显式参数的 thunk，而不支持“page/point 直接作为 closure 参数”。

### 2.2 `0x1000c2314 → 0x1000787f0` 产生什么

**已证实：** `0x1000c2314` 是无条件 branch thunk：

```asm
0x1000c2314  b 0x1000787f0
```

`0x1000787f0` 的输入是 PDF view/context。它使用 PDFKit selectors：

```text
0x100b649b0 -> "currentPage"
0x100b649a8 -> "document"
0x100b64ba8 -> "convertPoint:toPage:"
0x100b64bb0 -> "boundsForBox:"
```

相应指令包括：

```asm
0x10007884c  ldr x1,[x8,#0x9b0]       ; currentPage
0x100078850  bl  objc_msgSend
0x100078868  ldr x1,[x8,#0x9a8]       ; document
0x100078870  bl  objc_msgSend
0x1000788e0  ldr x1,[x8,#0xba8]       ; convertPoint:toPage:
0x1000788f0  bl  objc_msgSend
0x100078904  ldr x1,[x8,#0xbb0]       ; boundsForBox:
0x100078910  bl  objc_msgSend
```

成功路径对页面 bounds 做 Min/Max 钳制，最终向 `x8`（函数 ABI 的间接结果地址，入口保存至 `x19`）写 0x41 字节 aggregate：

```asm
0x10007895c  stp x23,xzr,[x19]
0x100078960  stp xzr,x8,[x19,#0x10]
0x100078964  stp xzr,x9,[x19,#0x20]
0x100078968  stp d14,d8,[x19,#0x30]
0x10007896c  strb wzr,[x19,#0x40]
```

中文解释：该函数确实从 `currentPage`、PDF document、转换后的 point 与页面 bounds 采样，并返回一个含对象/数值/标记的 aggregate；但 aggregate 的字段定义尚未解出。

**未证实：** 此结果被 `EbookReaderView._pdfLocationProvider` 消费或转换为 reader progress。`0x1000c2314` 仅是位置采样 thunk；静态代码没有恢复其结果 → `EbookReaderView` closure/store → `onProgressChange` 的连续数据边。

### 2.3 两个“位置 provider”不是已证实的同一个 closure

**未证实：** `EbookReaderView._pdfLocationProvider` 与 `ReadOnlyPDFView.onLocationProvider` 是同一个 closure。

已证实者仅为：后者经 `0x100078e80..e9c` 存在于 coordinator `+[0x100b6dd80]`，并经 `0x100078b30..b50` 被调用。前者只在 `EbookReaderView` 的反射字段表中出现（声明序 #48）。没有发现以下任一必要边：

1. 从 `EbookReaderView` field-offset vector 取 #48 的 closure pair；
2. 将其写入 `ReadOnlyPDFView` value 的 field #5；
3. 该 pair 的 function/context 与 `0x100b6dd80` pair 相等，或有 copy/store 数据流。

因此“同一个 closure”不得作为事实报告。

## 三、进度保存链与 PDF 数值转换边界

### 3.1 已证实的通用进度提交链

`0x10013e794` 在候选 progress 与现有值之间做边界处理、百分档/绝对差异判定；关键指令为：

```asm
0x10013ea2c  fmov d0,d9
0x10013ea30  bl   0x1001a4318
0x10013ea38  fmov d0,d8
0x10013ea3c  bl   0x1001a4318
0x10013ea40  cmp  x20,x0
0x10013ea48  fabd d0,d9,d8
0x10013ea50  ldr  d1,[0x10097eb18]    ; IEEE-754 0.001
0x10013ea54  fcmp d0,d1
```

更新分支原样复制 optional 64-bit offset payload/tag，并进入提交函数：

```asm
0x10013ebcc  str d8,[x23,x8]           ; progress
0x10013ebdc  str x9,[x8]               ; offset payload
0x10013ebe0  strb w22,[x8,#8]          ; optional tag
0x10013ebec  bl  Foundation.Date.init()
0x10013ecb0  bl  0x1001a696c
```

**解释：** 已证实保存阈值包含百分等级变化或 `abs(delta)>0.001`（以及函数内其它变化条件）；成功提交继续流入 `0x1001a696c`，且既有证据把该函数接到 `0x1001b5118`/Dispatch async/JSON Writer 链。

### 3.2 PDF → 保存链：未闭合

**未证实：** PDF 页变 `0x100078a44` 或 PDF 位置采样 `0x1000787f0` 调用 `0x10013e794` / `0x10013ecb0` / `0x1001a696c`。

依据：PDF 函数段中已审的关键 call 为 PDFKit `objc_msgSend`、`swift_retain/release` 和 coordinator closure `blr x21`；没有对三者的 `bl`。`blr x21` 的真实目标来自运行时 closure pair，静态样本未恢复该 pair 的上层构造者，故它不能被擅自绑定到 `0x10013e794`。

### 3.3 “page, point → progress = index/pageCount”未证实

**未证实：** PDF 进度等于 `pageIndex / _pageCount`，也未证实使用 `(index+1)/pageCount`、页内 y 比例，或由其他 locator 公式计算。

已证实的 PDF sampler 确实取得页面和坐标/边界（2.2）；但到达 `0x10007895c..96c` 的是未解类型 aggregate，未见 `_pageCount` 的 field-offset load，也未见 `fdiv` 或整数页号除总页数的指令链。`EbookReaderView._pageCount` 虽为 field #23，却没有恢复到与该 sampler/保存函数相连的 read site。故不存在可证实的 PDF 进度公式。

## 四、`_saveTask`、连续 Web 状态、可实现伪代码与待验证

### 4.1 `_saveTask`

**结论：未证实类型与用途。** 反射字段 #27 只能证明字段存在。没有 `swift_task_cancel`、Task handle 写入/清空或该字段的 offset-vector 访问被闭合到 #27；不能称其“保存防抖任务”或“取消任务”。

### 4.2 `_continuousWebSession` 与 Markdown

**结论：未证实。** 字段 #57 的命名证明 app 的 `EbookReaderView` 持有一个名为 `_continuousWebSession` 的状态槽；它不等于已证明的 WKWebView session，也不等于 Markdown 专属 session。此前仅能证实 Markdown importer 生成 `document.html`，以及 binary selector 表含 `loadFileURL:allowingReadAccessToURL:` / `loadHTMLString:baseURL:`；缺 loader send-site 和本字段读写链，故二者关系未闭合。

### 4.3 仅表达已证实行为的伪代码

```swift
// ReadOnlyPDFView update，0x100078e80..e9c
coordinator.dynamicClosure(at: offsetGlobal_0x100b6dd80) =
    readOnlyPDFView.onLocationProvider

// PDF 页变 closure，0x100078b30..b50
if let f = coordinator.dynamicClosure(at: offsetGlobal_0x100b6dd80) {
    f()                 // 显式 ABI 参数仅为 closure context
}

// PDF sampler，0x1000c2314 -> 0x1000787f0
let page = pdfView.currentPage
let document = pdfView.document
let pointOnPage = pdfView.convertPoint(point, to: page)
let bounds = page.bounds(for: /* raw enum 1 */)
return sampledAggregate(/* page/point/bounds-derived fields; layout 未证实 */)

// 通用保存，0x10013e794..0x10013ecb0
if progressChangedByPercentOrAbsDelta(candidate, old, 0.001) || otherChange {
    record.progress = candidate
    record.readingOffset = upstreamOptionalInt // 单位/来源未证实
    record.lastReadAt = Date()
    submit_1001a696c(record)
}
```

### 待验证项与下一步建议

1. 在运行时 watch `EbookReaderView` 的 field-offset vector，记录 #48 (`_pdfLocationProvider`) 与 `ReadOnlyPDFView` field #5 的 function/context pair；只有 pair copy 或相等性证据能闭合“同一个 closure”。
2. 对 `0x100078b50` 的 `blr x21` 断点记录真实 target、调用栈与 `d0/x1/w2`；若落到 `0x10013e794` 或其 adapter，PDF→保存链才成立。
3. 对 `0x1000787f0` 的间接结果 `x19` 和其 consumer 下 watchpoint；追到 `fdiv`/页数读取或保存 d0，才能恢复 PDF 进度公式。
4. 断点 `swift_task_alloc`、`swift_task_cancel`，并同时记录 `EbookReaderView` field #27 的地址，才能判断 `_saveTask` 是否为防抖/取消机制。
5. 对 `_continuousWebSession` 的初始化/销毁及 WebKit `objc_msgSend` loader selector 下断点；记录 receiver、URL/HTML 和 reader format，才能判断 Markdown/连续阅读关联。
