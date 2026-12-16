# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 13

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）。VA=`0x100000000+fileoff`。本轮以反射字段描述符、Swift metadata accessor、arm64 指令和闭包 pair 的 store/invoke 为证；不能由静态边闭合者均标作“未证实”。

## 一、`EbookReaderView`：70 字段全表及可审计布局边界

### E13-1 类型、字段表和 70 项计数：已证实

**证据（地址/原始字节）：**

```text
metadata        0x100ac5230
descriptor      0x1009d7d74
field descriptor 0x100aa3018

0x100aa3018: ea 81 f4 ff 00 00 00 00 00 00 0c 00 46 00 00 00
```

字段描述符 header 的 `+0x0a=0x000c` 是每条 FieldRecord 的字节数，`+0x0c=0x0046` 即 70；metadata accessor 也直接把本 descriptor 交给 singleton metadata helper：

```asm
0x1000a1a40  adrp x1,0x100b6e000
0x1000a1a44  add  x1,x1,#0x7b8
0x1000a1a48  adrp x2,0x1009d7000
0x1000a1a4c  add  x2,x2,#0xd74       ; x2=0x1009d7d74
0x1000a1a50  b    0x10002aad8        ; swift_getSingletonMetadata 路径
```

**中文解释：**这闭合了 `EbookReaderView` 具名 nominal type、其 field descriptor 和“恰有 70 个声明字段”。以下序号是反射声明序，不是未经运行时 offset vector 验证的固定对象/值内偏移。

### E13-2 70 字段逐项全表：已证实为声明字段名和顺序

每个 record 为 12 字节，name relative pointer 位于 record `+8`。例如：

```text
0x100aa3028（#00 record）→ book
0x100aa3040（#02 record）→ onProgressChange
0x100aa3268（#48 record）→ _pdfLocationProvider
0x100aa32d4（#57 record）→ _continuousWebSession
0x100aa3364（#69 record）→ _themeRevision
```

| # | 字段 | # | 字段 |
|---:|---|---:|---|
| 00 | `book` | 35 | `_markedFinished` |
| 01 | `_settings` | 36 | `_finishAnimationVisible` |
| 02 | `onProgressChange` | 37 | `_finishAnimationTask` |
| 03 | `onOpened` | 38 | `_settingsPanelHeight` |
| 04 | `onReadingSessionEnd` | 39 | `_readerHeight` |
| 05 | `onFinish` | 40 | `_readerWidth` |
| 06 | `onUnfinish` | 41 | `_showSearch` |
| 07 | `initialSearchTarget` | 42 | `_selectionSearchQuery` |
| 08 | `onRequestClose` | 43 | `_pendingEPUBNote` |
| 09 | `_dismiss` | 44 | `_searchTarget` |
| 10 | `_scenePhase` | 45 | `_searchOrigin` |
| 11 | `_publication` | 46 | `_searchReturnLocation` |
| 12 | `_catalog` | 47 | `_searchReturnWindow` |
| 13 | `_selectedCatalogID` | 48 | `_pdfLocationProvider` |
| 14 | `_source` | 49 | `_bottomControlsHeight` |
| 15 | `_state` | 50 | `_controlsVisible` |
| 16 | `_navigationID` | 51 | `_openingPageHasChanged` |
| 17 | `_pageTurnRequest` | 52 | `_displayedNightMode` |
| 18 | `_errorMessage` | 53 | `_epubCanvas` |
| 19 | `_showMarks` | 54 | `_epubSnapshot` |
| 20 | `_marksTab` | 55 | `_foregroundCanvas` |
| 21 | `_showBookmarks` | 56 | `_foregroundPaintTask` |
| 22 | `_showContents` | 57 | `_continuousWebSession` |
| 23 | `_pageCount` | 58 | `_searchCanvasSnapshot` |
| 24 | `_pdfDocument` | 59 | `_searchRevealTask` |
| 25 | `_readerReady` | 60 | `_searchPresentationActive` |
| 26 | `_hasRenderedEPUBPage` | 61 | `_marksPresentationActive` |
| 27 | `_saveTask` | 62 | `_autoInterval` |
| 28 | `_showSettings` | 63 | `_autoScrollSpeed` |
| 29 | `_showDisplay` | 64 | `_autoRunning` |
| 30 | `_sessionAccumulator` | 65 | `_autoCanResume` |
| 31 | `_readingActivityClock` | 66 | `_autoTask` |
| 32 | `_sessionStartProgress` | 67 | `_themeRevealTask` |
| 33 | `_previousIdleTimer` | 68 | `_previousThemeSettings` |
| 34 | `_isVisible` | 69 | `_themeRevision` |

**字段类型描述符的事实边界。** field record 内 type-reference 的起点可逐项确定，例如：

```text
#02 onProgressChange  record 0x100aa3040, type-ref 0x100a5d424
#48 _pdfLocationProvider record 0x100aa3268, type-ref 0x1009eb2b0
#57 _continuousWebSession record 0x100aa32d4, type-ref 0x100a5d358
```

但它们是 Swift reflection type reference 编码；本轮样本中没有取得可把这三项完整反解为源码泛型签名的符号/运行时记录。因此，**闭包具体 ABI 和 `_continuousWebSession` 的 concrete class/type 都未证实**。尤其不能把声明序 #57 直接写为固定 `view+0x158`：Swift `View` 值还包含 property-wrapper storage、对齐和 resilient layout，实际偏移须经该类型 metadata 的 field-offset vector 实值确认。

### E13-3 `onProgressChange` 的直接调用点：已证实的是另一 Reader/ContentView 域，不能冒充 EbookReaderView

通用提交函数为 `0x10013e794`。入口保存的 ABI 值是：

```asm
0x10013e7b8  stur w2,[x29,#-0xb8]
0x10013e7bc  stur x1,[x29,#-0xb0]
0x10013e7c0  fmov d8,d0
```

两个直接 caller：

```asm
; 0x10017f460：候选 progress 原样放入 d0，固定 x1=0、w2=1
0x10017f4b8  fmov d0,d8
0x10017f4bc  mov  x1,#0
0x10017f4c0  mov  w2,#1
0x10017f4c4  bl   0x10013e794

; 0x100180180：d0 透传、x1=x21、w2=input x1 的 bit 0
0x1001801dc  and  w2,w19,#1
0x1001801e4  fmov d0,d8
0x1001801e8  mov  x1,x21
0x1001801ec  bl   0x10013e794
```

**中文解释：**函数 `0x10013e794` 确实接收 `Double d0 + word x1 + flag w2`，且两个适配器确实调用它。函数内还明确有 clamp 与变更门槛：

```asm
0x10013e9fc..ea10  把 d8 钳到 [0,1]
0x10013ea2c  fmov d0,d9; bl 0x1001a4318
0x10013ea38  fmov d0,d8; bl 0x1001a4318
0x10013ea48  fabd d0,d9,d8
0x10013ea50  ldr d1,[0x10097eb18]  ; IEEE-754 0.001
0x10013ea54  fcmp d0,d1
```

但是该函数在 `0x10013e880` 调用的 metadata accessor 是 `0x100164fb0`，此前已解析到 `ContentView` descriptor，**不是** `EbookReaderView` accessor `0x1000a1a40`。因此：

* `0x10013e794` 的两个 caller 与其 progress 保存阈值：**已证实**；
* 它们就是 `EbookReaderView.onProgressChange` field 的 invoke：**未证实**；
* `EbookReaderView` field #02 的实际 closure body/装配者：**未证实**。

## 二、PDF representable：回调槽装配、通知调用和“来自 EbookReaderView”边界

### P13-1 `ReadOnlyPDFView` 的 memberwise-value 回调装入 coordinator：第一 pair 已严格绑定为 `onLocationProvider`

**类型和字段证据：**

```text
metadata 0x100ac5244
nominal descriptor 0x1009d7e34
field descriptor 0x100aa2d14
```

其声明字段 #5 是：

```text
0x100aa2d60 -> onLocationProvider
```

`updateUIView` 路径使用 SwiftUI coordinator getter 后，由 field-offset vector 的 `+0x30` 取 source pair：

```asm
0x100078e74  mov x0,x22
0x100078e78  bl SwiftUI.UIViewRepresentableContext.coordinator...vg
0x100078e7c  ldur x21,[x29,#-0xa8]
0x100078e80  ldrsw x8,[x25,#0x30]       ; ReadOnlyPDFView field #5 offset
0x100078e84  add   x8,x27,x8
0x100078e88  ldp   x9,x0,[x8]            ; function/context source pair
0x100078e90  ldr   x8,[0x100b6dd80]
0x100078e94  add   x8,x21,x8
0x100078e98  ldp   x19,x28,[x8]          ; old pair
0x100078e9c  stp   x9,x0,[x8]            ; install new pair
0x100078ea0  bl    swift_retain
0x100078eac  bl    0x10009ce30           ; dispose old pair
```

**中文解释：**这不是仅“存在名称”：value field #5 的 closure pair 被明确拷到 coordinator 的动态偏移 `*[0x100b6dd80]`。故：

```text
coordinator + *0x100b6dd80 = ReadOnlyPDFView.onLocationProvider closure pair
```

是已证实结论。

### P13-2 页变通知实际 invoke `onLocationProvider`；它无 PDF page/point 显式参数

页变 closure `0x100078a44` 先读取 coordinator，再执行 optional closure 调用：

```asm
0x100078b30  adrp x8,0x100b6d000
0x100078b34  ldr  x8,[x8,#0xd80]         ; [0x100b6dd80]
0x100078b38  add  x8,x19,x8
0x100078b3c  ldr  x21,[x8]               ; function
0x100078b40  cbz  x21,0x100078b60
0x100078b44  ldr  x20,[x8,#8]            ; context
0x100078b48  mov  x0,x20
0x100078b4c  bl   swift_retain
0x100078b50  blr  x21
```

**中文解释：**页变化通知会调用刚才由 `ReadOnlyPDFView.onLocationProvider` 传来的 closure；传入 `blr` 前唯一明确设置的 ABI 寄存器是 closure context `x0`。所以“它会被通知调用”已闭合；“PDF page/point 作为其显式参数”不成立于当前 ABI 证据。

### P13-3 第二 pair 的装配已证实；将其命名为 `onMove`、或称其来自 EbookReaderView，均未证实

第二次 transfer 为：

```asm
0x100078eb4  ... coordinator getter
0x100078ec4  ldrsw x8,[x25,#0x38]
0x100078ec8  add   x8,x27,x8
0x100078ecc  ldp   x9,x0,[x8]
0x100078ed0  ldr   x8,[0x100b6dd88]
0x100078ed8  add   x8,x21,x8
0x100078edc  ldp   x19,x28,[x8]
0x100078ee0  stp   x9,x0,[x8]
0x100078ee4  bl    swift_retain
0x100078ef0  bl    0x10009ce30
```

**已证实：**`*[0x100b6dd88]` 是 coordinator 中第二个由 `ReadOnlyPDFView.updateUIView` 替换的 closure pair。

**未证实：**它等于字段 #11 `onMove`。原因是本轮没有 runtime field-offset vector 值或 memberwise init 的逐 field store map，不能仅以 `+0x38` 紧邻已确认 `+0x30` 就把它绑定到声明最后一项。

**更关键的未证实项：**尚无任何指令完成以下必要数据边之一：

1. 读取 `EbookReaderView` field #48 `_pdfLocationProvider` 的 offset；
2. 将该 function/context pair 写入 `ReadOnlyPDFView` field #5；
3. 或 pair 值证明与 coordinator `*[0x100b6dd80]` 相同；
4. 或把 `EbookReaderView` field #02 `onProgressChange` 装成上述 page-change callback。

所以**“ReadOnlyPDFView 的 onLocationProvider/onMove 来自 EbookReaderView 字段”未证实**。

### P13-4 已找到 coordinator 的构造点，但不是 ReadOnlyPDFView memberwise init，也不提供上层实参

`makeCoordinator` thunk 的实例创建路径：

```asm
0x10007b5f0  ldrsw x8,[x0,#0x3c]
0x10007b604  add   x8,x20,x8
0x10007b60c  ldp   x20,x21,[x8]
0x10007b614  bl    0x10007b500            ; Coordinator metadata
0x10007b618  bl    objc_allocWithZone
0x10007b628  mov   x0,x20
0x10007b62c  mov   x1,x21
0x10007b634  bl    0x10007ab2c            ; Coordinator init
0x10007b638  str   x0,[x19]
```

`0x10007abf4..ac0c` 将两对 coordinator closure 槽初始化成 nil：

```asm
0x10007abf4  ldr x8,[0x100b6dd80]
0x10007abf8  add x8,x20,x8
0x10007abfc  stp xzr,xzr,[x8]
0x10007ac04  ldr x8,[0x100b6dd88]
0x10007ac08  add x8,x20,x8
0x10007ac0c  stp xzr,xzr,[x8]
```

**中文解释：**这证明这两槽属于被初始化的 PDF coordinator；实际 callback 实参仍在每次 `updateUIView` 从 representable value 拷入。上层 `ReadOnlyPDFView` 的 memberwise init/SwiftUI body 构造点与其每个闭包 capture 尚未恢复，故题目要求的“实参来自何处”在静态证据上仍未闭合。

## 三、PDF 位置采样到进度：采样事实闭合；公式和写 Book/进度链未闭合

### P13-5 `0x1000787f0` 确实生成 PDF page/point/bounds 派生 aggregate

调用 thunk：

```asm
0x1000c2314  b 0x1000787f0
```

`0x1000787f0` 使用 PDFKit receiver / selector 的实指令：

```asm
0x10007884c  ldr x1,[...#0x9b0] ; currentPage
0x100078850  bl  objc_msgSend
0x100078868  ldr x1,[...#0x9a8] ; document
0x100078870  bl  objc_msgSend
0x1000788e0  ldr x1,[...#0xba8] ; convertPoint:toPage:
0x1000788f0  bl  objc_msgSend
0x100078904  ldr x1,[...#0xbb0] ; boundsForBox:
0x100078910  bl  objc_msgSend
```

之后对 point 与 bounds 作合法性检查、min/max 钳制：

```asm
0x100078998  ...
0x1000789a8  bl   CGRectGetMinX
0x1000789ac  fcmp d9,d0
0x1000789b0  fcsel d9,d0,d9,ls
0x1000789c4  bl   CGRectGetMaxX
0x1000789cc  fcsel d14,d0,d9,mi
0x1000789e0  bl   CGRectGetMinY
0x1000789e8  fcsel d8,d0,d8,ls
0x1000789fc  bl   CGRectGetMaxY
0x100078a04  fcsel d8,d0,d8,mi
```

最终写出 0x41-byte 间接返回 aggregate：

```asm
0x10007895c  stp x23,xzr,[x19]
0x100078960  stp xzr,x8,[x19,#0x10]
0x100078964  stp xzr,x9,[x19,#0x20]
0x100078968  stp d14,d8,[x19,#0x30]
0x10007896c  strb wzr,[x19,#0x40]
```

**中文解释：**“从 currentPage、document、转换 point 和页面 bounds 取样，并返回包含对象/数值/标记的 aggregate”是已证实的；aggregate 的字段语义尚未解出。

### P13-6 PDF 位置 → `page/pageCount`/Book 写入/`onProgressChange`：未证实

未发现以下任何必要指令边：

* `0x1000787f0` 内无 `fdiv`、页序号 getter→总页数字段读取链；
* 该函数内无 `bl 0x10013e794`、`bl 0x10013ecb0` 或 `bl 0x1001a696c`；
* 页变 closure `0x100078a44` 在 `blr x21` 后无静态可见 closure target；
* `EbookReaderView._pageCount`（field #23）或 `_pdfLocationProvider`（#48）没有被证明为该 sampler/closure consumer。

因此，下列说法全部**未证实**：

1. `progress = pageIndex/pageCount`；
2. `(pageIndex+1)/pageCount` 或页内 y 比例；
3. `onLocationProvider` closure 从 sampler aggregate 算出上述 progress；
4. 该 closure 写 `Book`、调用 `EbookReaderView.onProgressChange`，或落入 `0x10013e794`。

可实现但仅表达已证实行为的伪代码：

```swift
// 0x1000787f0；aggregate 字段布局/含义仍未知
let page = pdfView.currentPage
let document = pdfView.document
let p = pdfView.convertPoint(point, to: page)
let bounds = page.bounds(for: /* raw box value 1 */)
return sampledAggregate(clampedPoint: clamp(p, bounds), page: page, document: document)

// 0x100078a44
if let callback = coordinator.onLocationProvider { callback() }
```

## 四、Markdown / 连续 Web 状态 / TOC，以及本轮结论表

### M13-1 `_continuousWebSession` 的类型：未反解；不能把它认定为 Markdown 或 WKWebView 宿主

**已证实：**`EbookReaderView` field #57 的 record 是：

```text
0x100aa32d4: name -> _continuousWebSession
type-reference start = 0x100a5d358
```

该 type-reference 的字节流不是一个直接裸类名；本轮未取得该记录对应的完整 Swift mangling/metadata access chain。因此其 concrete 类型**未证实**。

另一方面，本二进制中确实有明确含 `WKWebView` 的独立类型记录：

```text
Slot (ContinuousEPUBView.Coordinator.Slot)
metadata 0x100ac51e0, fieldmd 0x100aa284c
field #1 0x100aa2868 -> webView
type-ref  0x1009eac16 contains "So9WKWebViewC"

EbookSearchSession
metadata 0x100ac5298, fieldmd 0x100aa3dfc
field #0 0x100aa3e0c -> webView
type-ref  0x100a0856a begins "So9WKWebViewCSg"
```

Continuous EPUB view 本身的 descriptor/字段也可确认：

```text
ContinuousEPUBView: metadata 0x100ac5214; fieldmd 0x100aa2db4
fields include publication/root/location/settings/.../onMove/.../onSearchReturnScroll
```

且已定位的 WebKit 异步 JavaScript send-site 属于 EPUB coordinator：

```asm
0x10009a20c..a230  构造 callAsyncJavaScript 参数
0x10009a238         bl 0x10097553c
; import: WKWebView.callAsyncJavaScript(_:arguments:in:completionHandler:)
```

周边 runtime type strings 是 `EPUBContinuousScrollView`、`ContinuousEPUBView.Coordinator`、`EPUBSelectableWebView`（分别见 `0x1009aa710`、`0x1009aa7b0`、`0x1009aad40`）。

**结论：**WebKit/WKWebView 的已证实宿主链属于 EPUB 连续阅读和搜索 session；`_continuousWebSession` 与任一上述类型的同一性、它是否承载 Markdown、或 Markdown `document.html` 是否由 WKWebView 装载，均**未证实**。

### M13-2 Markdown TOC 数据产物仍已闭合；List/ForEach/Button 与搜索共用关系未证实

已知 `EbookNavigationItem`：

```text
metadata 0x100ac518c
descriptor 0x1009d763c
fieldmd 0x100aa2164
0x100aa2174 -> title
0x100aa2180 -> path
0x100aa218c -> fragment
0x100aa2198 -> depth
```

Markdown importer JSON decoder 和 aggregate store：

```asm
0x100023974  mov x0,#0
0x100023978  bl Foundation.JSONDecoder.allocator
...
0x1000239d8  bl Foundation.JSONDecoder.decode(...)
0x100023c44  str x19,[x27,#0x20]
```

renderer JS（`0x1009a99a0`）原文包含：

```js
headings.push({title: title(token.tokens), path: 'document.html',
               fragment: id, depth: token.depth - 1});
```

并由 importer 在：

```asm
0x100023b04..b20  构造 "document.html"
0x100023b30        URL.appendingPathComponent
0x100023b44        Data.write(to:options:)
```

写出。故“Markdown heading JSON → `[EbookNavigationItem]` → importer aggregate `+0x20`，且 path/fragment 与 `document.html` / heading id 对应”仍为已证实。

**但 UI 消费仍未证实：**本轮继续检索 `EbookNavigationItem`、`EbookContentsPanel`、`ReaderAutoContents`、`No table of contents found yet.`，仅找到字符串本体：

```text
0x1009b2b60 "EbookContentsPanel"
0x1009c00d0 "No table of contents found yet."
0x1009c00f0 "ReaderAutoContents"
```

没有得到 `EbookNavigationItem` metadata/decoded aggregate 到 `List`、`ForEach`、`Button` 的连续代码边，也没有 `fragment` 被传入 DOM JS/URL 的 action 边。因此：

* `EbookNavigationItem` 被目录 UI 使用：**未证实**；
* 它被搜索 UI 使用：**未证实**；
* 二者共用同一 item 类型：**未证实**；
* 点击 TOC 后按 `path+fragment` 跳转：**未证实**。

### 本轮总表

| 目标 | 状态 | 最强证据 |
|---|---|---|
| `EbookReaderView` 70 字段名与声明序 | 已证实 | `fieldmd 0x100aa3018`，header count=`0x46` |
| `#57 _continuousWebSession` 的 concrete 类型 | 未证实 | 仅有 type-ref `0x100a5d358`，无可还原 nominal/metadata 边 |
| `ReadOnlyPDFView.onLocationProvider` 装入 coordinator | 已证实 | `0x100078e80..ea0` → `*[0x100b6dd80]` |
| 页变通知调用该 closure | 已证实 | `0x100078b30..b50` |
| `0x100b6dd88` 为第二 transferred pair | 已证实 | `0x100078ec4..ef0` |
| 第二 pair=`onMove` | 未证实 | 缺 field-offset/init bind |
| PDF callbacks 来自 EbookReaderView #48/#02 | 未证实 | 缺 closure pair copy/equality 数据边 |
| PDF sampler 取 page/point/bounds | 已证实 | `0x1000787f0` 的 PDFKit sends 与 aggregate write |
| PDF→pageCount 公式/Book/进度保存 | 未证实 | 无 `fdiv`/field read/closure target/保存 call chain |
| `onProgressChange` 的实际 invoke | 未证实为 EbookReaderView；另域直接 caller已证实 | `0x10017f4c4`,`0x1001801ec`→`0x10013e794`，但后者使用 ContentView accessor |
| Markdown headings→`[EbookNavigationItem]` | 已证实 | `0x100023994..9d8`,`0x100023c44`、JS `0x1009a99a0` |
| TOC List/ForEach/Button 或搜索共用 | 未证实 | 无 consumer/action 数据流 |

### 待验证与下一步建议

1. 在真机运行期读取 `EbookReaderView` metadata field-offset vector，并在 body 构造现场追踪 #02/#48/#57 的 source address、function/context pair；这能同时解决进度 closure 和连续 session 类型。
2. 对 `0x100078b50` 的 `blr x21` 断点抓真实 target、`x0/d0/x1/w2`、backtrace；只有 target 落到进度 closure/保存 adapter 才能闭合 PDF→进度。
3. watch `0x1000787f0` 的间接结果 aggregate consumer，追到页号、分母、`fdiv` 或写 Book 的目标，才能声明进度公式。
4. 在 `WKWebView.loadFileURL:allowingReadAccessToURL:`、`loadHTMLString:baseURL:` 及 `callAsyncJavaScript` 断点记录 URL、receiver 类、调用栈，区分 EPUB 与 Markdown。
5. 对 Markdown decoded aggregate `+0x20` 的 consumer 和 SwiftUI Button action 采样；捕获 `EbookNavigationItem.fragment` 被读取/传给脚本，才可证明 TOC/搜索 UI 归属。
