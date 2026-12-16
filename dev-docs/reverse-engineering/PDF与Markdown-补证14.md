# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 14

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA=`0x100000000+fileoff`）。本轮只陈述由反汇编、Swift field descriptor、ObjC method 名与直接数据流共同支持的事实。所有“字段”先指反射声明字段，除非另列出 runtime field-offset-vector 证据；不将声明序误作内存偏移。

## 已闭合（带证据）

### 1. Markdown 的通用 Web 宿主已闭合到 `LocalPublicationView`，但 `document.html` 的首装载 API 仍没有闭合

**结论。** `LocalPublicationView` 是 app 内确实存在的 WebKit representable；其 Coordinator 确实实现 `scrollViewDidScroll:`、`webView:decidePolicyForNavigationAction:decisionHandler:`，并消费一个名为 `onScroll` 的 value-field callback。它为 Markdown 提供了可核验的通用本地出版物 Web 宿主候选；但尚没有一条从 Markdown importer 写出的 `document.html` 到该 view 的 `url/root` 实参，再到 `WKWebView` 装载方法的连续边。因此不得写成“已证实 Markdown 用 LocalPublicationView 加载 document.html”。

**证据 1：类型及声明字段。**

```text
metadata          0x100ac5208
nominal descriptor 0x1009d7bf0
field descriptor  0x100aa2c1c
fields: url, root, fraction, fragment, fixedLayout, settings, format,
        navigationID, searchTarget, pageTurnRequest, catalogFragments,
        onChapterAnchor, onReady, onToggleControls, onEndAttempt,
        onScroll, onNavigate, onError
```

`field descriptor` header 原字节为：

```text
0x100aa2c1c: be 80 f4 ff 00 00 00 00 00 00 0c 00 12 00 00 00
```

其中 `+0x0a=0x000c` 是每项 FieldRecord 的大小，`+0x0c=0x0012`，即 18 个声明字段。中文解释：这严格证明了类型名和 `onScroll` 等字段名/声明序；不证明其物理偏移。

**证据 2：它确有 WebKit navigation delegate。**

```asm
0x100082c58  ; LocalPublicationView.Coordinator.webView:decidePolicyForNavigationAction:decisionHandler:
0x100082c78  mov x0,x4
0x100082c7c  bl  _Block_copy
...
0x100082ca4  mov x0,x19
0x100082ca8  mov x2,x22
0x100082cac  bl  0x10009ba94
```

中文解释：r2 的 ObjC 方法名来自该实现的 method list；参数 `x4` 是 policy decision handler block，被复制后传给内部导航处理。即该 Coordinator 实际接收并处理 WebView 导航决策，而不是只有字符串/selector 库。

**证据 3：本地资源 URL 与根目录约束被读取。**

```asm
0x10009bc74  bl  Foundation.URL.isFileURL.getter
0x10009bc84  bl  Foundation.URL.standardizedFileURL.getter
0x10009bc90  bl  Foundation.URL.resolvingSymlinksInPath()
0x10009bca8  bl  Foundation.URL.path.getter
...
0x10009bd68  ...
0x10009bd70  bl  Foundation.String.hasPrefix(_:)
```

中文解释：这一段在 LocalPublication 导航决策相关内部路径对 URL 与 root 做 file-URL、标准化、解符号链接、path-prefix 检查；它是资源范围校验事实，不等同于 `loadFileURL:allowingReadAccessTo:` 的调用事实。

**证据 4：此前两个 loader selector 仍只有 selector 表、无 send site。**

```text
0x100b64720 -> 0x100ab73a6 "loadFileURL:allowingReadAccessToURL:"
0x100b64a28 -> 0x100ab73cb "loadHTMLString:baseURL:"
```

对这两个 selref slot 的 `r2 axt` 没有返回代码 xref；本轮复查的 LocalPublication、Markdown importer 和 EPUB task 范围中也未见 `ldr x1,[slot] ; bl objc_msgSend` 对应站点。`loadRequest:` 也未在本镜像 ObjC method-name inventory 命中。

**中文解释：**不能以“selector 被链接”虚构 loader 调用。已证实的 WebKit 加载/导航机制属于 LocalPublication/EPUB 共享实现域；Markdown 的 `document.html` 进入这个机制的实例数据流未证实。

### 2. Markdown TOC 的生产端与 `EbookNavigationItem` 已闭合；点击→fragment 跳转未闭合

**结论。** renderer 把 heading 变成 JSON 条目，importer 解码成 `[EbookNavigationItem]` 并写入导入结果。每个条目的 `path=document.html`、`fragment=jingye-heading-N` 与输出 HTML 的 `id` 同源。这是可直接实现的 TOC 数据契约；尚没有证据表明 app 的 `EbookContentsPanel`、SwiftUI List/Button 或导航 action 实际消费该数组。

**证据 1：`EbookNavigationItem` 的类型与字段。**

```text
metadata    0x100ac518c
descriptor  0x1009d763c
fielddesc   0x100aa2164
records:
0x100aa2174 -> title
0x100aa2180 -> path
0x100aa218c -> fragment
0x100aa2198 -> depth
```

**证据 2：renderer 的原始 JS。**

```text
0x1009a99a0:
headings.push({title: title(token.tokens), path: 'document.html',
               fragment: id, depth: token.depth - 1});
...
const id = 'jingye-heading-' + headingIndex++;
return '<h' + token.depth + ' id="' + id + '">' + ...
```

**证据 3：JSON 解码和输出落点。**

```asm
0x100023974  mov x0,#0
0x100023978  bl  Foundation.JSONDecoder.allocator
...
0x1000239d8  bl  Foundation.JSONDecoder.decode(...)
...
0x100023c44  str x19,[x27,#0x20]
```

```asm
0x100023b04  mov  x0,#0x6f64
0x100023b08  movk x0,#0x7563,lsl #16
0x100023b0c  movk x0,#0x656d,lsl #32
0x100023b10  movk x0,#0x746e,lsl #48       ; "document"
0x100023b14  mov  x1,#0x682e
0x100023b18  movk x1,#0x6d74,lsl #16
0x100023b1c  movk x1,#0x6c,lsl #32          ; ".html"
0x100023b30  bl Foundation.URL.appendingPathComponent
0x100023b44  bl Foundation.Data.write(to:options:)
```

中文解释：`document.html` 是 importer 的实际输出文件名，headings JSON 的 `path` 固定使用同名值；`fragment` 直接对应 HTML 标题 id。该链不依赖 UI 推断。

**证据 4：同一二进制确有可执行 fragment 定位脚本，但输入来源未闭合。**

```text
0x1009ab9b0:
if (targetFragment !== null) {
  const target = document.getElementById(targetFragment) ||
                 document.getElementsByName(targetFragment)[0];
  if (target) scrollTo(0, target.getBoundingClientRect().top + scrollY);
}

0x1009af850:
const target = document.getElementById(fragment) ||
               document.getElementsByName(fragment)[0];
return target ? Math.max(0, target.getBoundingClientRect().top + scrollY) : 0;
```

中文解释：二进制确有“按 fragment 查询 DOM 并滚到/返回绝对 Y”的 JS 字节原文；但没有从 `EbookNavigationItem.fragment` 到 `targetFragment/fragment` 的寄存器、closure capture 或字典参数传递边，也未证明 receiver 是 Markdown `document.html`。

### 3. `LocalPublicationView` 的滚动进度公式、gate 与 `onScroll(Double)` 调用已闭合；其是否服务 Markdown、是否通向保存未闭合

**结论。** `LocalPublicationView.Coordinator.scrollViewDidScroll:` 实际取得 `contentSize`、`bounds`、`contentOffset`，计算并夹住一个 `[0,1]` fraction，再经 `EbookScrollUpdateGate` 判定后以 `d0` 调用 `onScroll` closure。此是 native `UIScrollView` 代理链，不是 JS `scroll` event。它非常具体地定义了一个可复用的连续滚动进度算法，但当前静态证据不能把该 view 固定归属 Markdown，也不能把该 closure target 接到 `ReaderProgressWriter`。

**证据 1：delegate 和公式起点。**

```asm
0x1000827e8  ; LocalPublicationView.Coordinator.scrollViewDidScroll:
0x10008281c  bl 0x100082648

0x100082648  ...
0x100082680  ldr x1,[x8,#0x730] ; selector contentSize
0x100082684  bl  objc_msgSend
0x100082688  fmov d8,d1
0x100082690  ldr x1,[x8,#0x738] ; selector bounds
0x100082698  bl  objc_msgSend
0x10008269c  bl  CGRectGetHeight
0x1000826a0  fsub d10,d8,d0
```

选择器原文：

```text
contentSize   （slot 0x100b64730）
bounds        （slot 0x100b64738）
contentOffset （slot 0x100b64728）
```

**证据 2：除法与钳位。**

```asm
0x1000826a4  fmov d8,xzr
0x1000826a8  fmov d9,1.00000000
0x1000826ac  fcmp d10,d9
0x1000826b0  b.le 0x1000826e0
0x1000826b4  ldr x1,[x8,#0x728] ; contentOffset
0x1000826c0  bl  objc_msgSend
0x1000826c4  fdiv d0,d1,d10
0x1000826c8  fcmp d0,0.0
0x1000826d0  fcsel d8,d1,d0,ls
0x1000826d4  fcmp d8,d9
0x1000826d8  b.le 0x1000826e0
0x1000826dc  fmov d8,1.00000000
```

中文解释：当 `contentSize.height - bounds.height > 1` 时，候选值为 `contentOffset.y / (contentSize.height - bounds.height)`；小于等于 0 置 0，大于 1 置 1。否则保持 0。这里 `d1` 来自 `contentOffset` 的第二个浮点返回分量，结合 CoreGraphics `CGPoint` ABI 即 y；该函数输出单位已证实为 fraction `[0,1]`。

**证据 3：gate 后才调用 `onScroll`。**

```asm
0x100082748  ldr x20,[x8,#0xf08]
0x10008274c  add x0,x19,x20
0x100082768  fmov d0,d9
0x10008276c  mov w1,#0
0x100082770  bl 0x100060838       ; gate/update helper
0x100082780  tbz w20,0,0x1000827d0
...
0x1000827a8  bl 0x100082fe4       ; LocalPublicationView metadata
0x1000827ac  ldrsw x8,[x0,#0x4c]
0x1000827b0  add x8,x19,x8
0x1000827b4  ldp x19,x20,[x8]
0x1000827bc  bl swift_retain
0x1000827c0  fmov d0,d8
0x1000827c4  blr x19
```

`0x100082fe4` 的 metadata accessor 直接携带 descriptor `0x1009d7bf0`：

```asm
0x100082fe4  adrp x1,0x100b6e000
0x100082fe8  add  x1,x1,#0x158
0x100082fec  adrp x2,0x1009d7000
0x100082ff0  add  x2,x2,#0xbf0       ; 0x1009d7bf0 LocalPublicationView
0x100082ff4  b    0x10002aad8
```

中文解释：`+0x4c` 是该 value field-offset vector 的第 15 项（`0x4c / 4 = 19`，header 后第 15 个 0-based storage entry），与 descriptor 声明 #15 `onScroll` 一致；pair 被取出，候选 fraction 位于 `d0` 后 `blr` 调用。因此 `LocalPublicationView.onScroll` 实际以 `Double fraction` 接收进度，已闭合。

**证据 4：gate 的状态字段名边界。**

```text
EbookScrollUpdateGate
metadata 0x100ac520c
fielddesc 0x100aa2b4c
fields: lastLocation, lastTime
```

中文解释：可以证明 gate 类型声明有上述两字段，且滚动路径调用了其 helper；由于没有恢复该 helper 的完整 field-offset 映射和阈值语义，本报告不把它描述成“固定 N 秒防抖”或“特定 delta 阈值”。

### 4. `EbookNavigationItem` 的消费链：生产端闭合，UI 消费端未证实

**结论。** 可确证的消费终点仅为 importer 输出 aggregate `+0x20`；不能把 `EbookContentsPanel` 裸字符串当作消费者，更不能写出 List/Button/action 伪实现。

**证据。** 除第 2 节 JSON decode→`str x19,[x27,#0x20]` 外，本体只有：

```text
0x1009b2b60  "EbookContentsPanel"
```

对该 cstring、`EbookNavigationItem` descriptor `0x1009d763c` 与 field descriptor `0x100aa2164` 的静态交叉引用未得到一个可审计的 SwiftUI action 的直接调用站。中文解释：类型/面板名称或许相关，但没有 `ForEach`、`Button`、closure store/invoke 或 `path+fragment` 参数流，故 UI 消费链未闭合。

### 5. PDF 采样→coordinator callback 已闭合；PDF→通用保存/Book 进度写入仍未闭合

**结论。** `ReadOnlyPDFView.onLocationProvider` 被 representable update 写到 coordinator，并在页变通知闭包中动态调用；另一个函数采样 `currentPage`、`document`、point 和 bounds。通用 reader progress 提交函数确实写 progress、可选 offset、时间并调用保存例程；但 PDF callback 的动态 target 没有静态解析为该提交函数，不能声称 PDF 已写入 `Book.progress` / `readingOffset`。

**证据 1：PDF representable 的 callback 转移与调用。**

```text
ReadOnlyPDFView field descriptor 0x100aa2d14
field #5 = onLocationProvider
```

```asm
0x100078e80  ldrsw x8,[x25,#0x30]
0x100078e84  add   x8,x27,x8
0x100078e88  ldp   x9,x0,[x8]
0x100078e90  ldr   x8,[0x100b6dd80]
0x100078e94  add   x8,x21,x8
0x100078e9c  stp   x9,x0,[x8]
```

```asm
0x100078b30  ldr x8,[0x100b6dd80]
0x100078b38  add x8,x19,x8
0x100078b3c  ldr x21,[x8]
0x100078b40  cbz x21,0x100078b60
0x100078b44  ldr x20,[x8,#8]
0x100078b48  mov x0,x20
0x100078b4c  bl  swift_retain
0x100078b50  blr x21
```

中文解释：`0x100b6dd80` 是 coordinator 内由 `ReadOnlyPDFView.onLocationProvider` 装入的 closure pair，页变时做 optional invoke。调用点只有 context 明确落在 `x0`，没有出现显式 page/point 参数寄存器设置。

**证据 2：PDF sampler。**

```asm
0x1000c2314  b 0x1000787f0
0x10007884c  ldr x1,[...#0x9b0] ; currentPage
0x100078850  bl  objc_msgSend
0x100078868  ldr x1,[...#0x9a8] ; document
0x100078870  bl  objc_msgSend
0x1000788e0  ldr x1,[...#0xba8] ; convertPoint:toPage:
0x1000788f0  bl  objc_msgSend
0x100078904  ldr x1,[...#0xbb0] ; boundsForBox:
0x100078910  bl  objc_msgSend
...
0x10007895c  stp x23,xzr,[x19]
0x100078960  stp xzr,x8,[x19,#0x10]
0x100078964  stp xzr,x9,[x19,#0x20]
0x100078968  stp d14,d8,[x19,#0x30]
0x10007896c  strb wzr,[x19,#0x40]
```

中文解释：采样结果是 0x41-byte 间接返回 aggregate，含对象/数值/标记位；其字段定义和 consumer 未恢复，因此不能由这里推出页码比例公式。

**证据 3：通用 progress 提交到 writer 的真实写入。**

```asm
0x10013e7b8  stur w2,[x29,#-0xb8]
0x10013e7bc  stur x1,[x29,#-0xb0]
0x10013e7c0  fmov d8,d0
...
0x10013ea48  fabd d0,d9,d8
0x10013ea50  ldr d1,[0x10097eb18] ; 0.001
0x10013ea54  fcmp d0,d1
...
0x10013ebcc  str d8,[x23,x8]      ; candidate progress
0x10013ebdc  str x9,[x8]          ; optional payload
0x10013ebe0  strb w22,[x8,#8]     ; optional tag
0x10013ebec  bl Foundation.Date.init()
...
0x10013ecb0  bl 0x1001a696c
```

其直接 caller 只有：

```text
0x10017f4c4 -> 0x10013e794
0x1001801ec -> 0x10013e794
```

中文解释：该函数确实把 `d0` clamp/比较后保存为 progress，复制一个可选 machine-word payload/tag，设置 Date，再调用 `0x1001a696c`。但 PDF 页变路径含 `blr x21`，没有 `bl 0x10013e794`，而 `x21` 的上层 closure target 未静态解析；不能以“都叫 progress”连接两者。

### 6. `_saveTask` 只有字段存在证据，用途未证实

**证据。** `EbookReaderView` 的 field descriptor：

```text
metadata 0x100ac5230
descriptor 0x1009d7d74
fielddesc 0x100aa3018
record #27 -> _saveTask
```

header 原字节：

```text
0x100aa3018: ea 81 f4 ff 00 00 00 00 00 00 0c 00 46 00 00 00
```

其中 `0x0046=70`，证实这属于 `EbookReaderView` 的 70 项声明字段表。中文解释：未找到该字段对应 field-offset-vector entry 的读/写、`swift_task_cancel`、task handle store 或清空点；所以不能称其为“保存防抖任务”、不能写其类型。

## 未证实

1. Markdown `document.html` 是否由 `LocalPublicationView` 实例加载，或由其他 `WKWebView` 加载。
2. Markdown 的 loader API 是否为 `loadFileURL:allowingReadAccessToURL:`、`loadHTMLString:baseURL:`、`loadRequest:`、`evaluateJavaScript:` 或其他间接接口；两个已见 loader selector 没有静态 send site。
3. `EbookContentsPanel` 是否为 Markdown TOC UI；`[EbookNavigationItem]` 是否被 `List`/`ForEach`/`Button` 消费。
4. 任一 TOC 点击是否把 `EbookNavigationItem.path + fragment` 传给 WebView，及 fragment JS 的 `targetFragment/fragment` 是否来自该字段。
5. `LocalPublicationView` 的 native scroll fraction 是否用于 Markdown；它也可能被其它非固定版式本地出版物格式使用。
6. `LocalPublicationView.onScroll` 的 closure target是否为 `EbookReaderView.onProgressChange`、`0x10013e794` 或 `ReaderProgressWriter`。
7. JS `scroll` event 到 native progress 的桥接未证实；本轮仅闭合 `UIScrollViewDelegate` 路径。
8. `EbookNavigationItem` 的物理 value-layout 偏移未证实；只确认字段声明顺序。
9. `ReadOnlyPDFView.onLocationProvider` 是否同 `EbookReaderView._pdfLocationProvider`；两者没有 pair copy/equality 的已证实边。
10. PDF sampler aggregate 是否转换为 `pageIndex/pageCount`、`(index+1)/count`、页内坐标比例或别的公式，未证实。
11. PDF 页变 callback 是否最终调用 `0x10013e794` / `0x1001a696c`，及是否落到 Book 的 progress/readingOffset/lastReadAt，未证实。
12. `_saveTask` 的具体类型、创建、取消、清空和防抖用途均未证实。

## 证据索引

| 主题 | 地址 | 指令或字节原文 | 可确认事实 |
|---|---:|---|---|
| Markdown renderer | `0x1009a99a0` | `headings.push({title..., path: 'document.html', fragment: id, depth...})` | heading JSON 生产 |
| Markdown 文件物化 | `0x100023b04..b44` | `"document.html"` 构造；`appendingPathComponent`；`Data.write` | 实际输出 HTML 文件 |
| TOC JSON decode | `0x100023974..9d8` | `Foundation.JSONDecoder.decode` | headings 被解码 |
| TOC 输出 | `0x100023c44` | `str x19,[x27,#0x20]` | 解码结果存入 importer aggregate |
| TOC item 字段 | `0x100aa2164` | `title/path/fragment/depth` records | 4 字段及声明序 |
| fragment 滚动脚本 | `0x1009ab9b0` | `scrollTo(0, target.getBoundingClientRect().top + scrollY)` | DOM fragment scroll 脚本存在 |
| fragment 求位置脚本 | `0x1009af850` | `return target ? Math.max(0,... + scrollY) : 0` | DOM fragment position 脚本存在 |
| loader selector | `0x100b64720` | `loadFileURL:allowingReadAccessToURL:` | selector 存在，无 send site |
| loader selector | `0x100b64a28` | `loadHTMLString:baseURL:` | selector 存在，无 send site |
| LocalPublication type | `0x100ac5208/0x1009d7bf0` | metadata/descriptor | Web representable value 类型 |
| LocalPublication fields | `0x100aa2c1c` | count `0x0012` | 18 字段、含 `onScroll` |
| native scroll delegate | `0x1000827e8` | `LocalPublicationView.Coordinator.scrollViewDidScroll:` | UIScrollView delegate 实现 |
| progress denominator | `0x100082680..6a0` | `contentSize`, `bounds`, `CGRectGetHeight`, `fsub` | 高度减 viewport 高度 |
| fraction | `0x1000826b4..6dc` | `contentOffset`, `fdiv`, `fcsel`, `fmov 1.0` | `y/(H-h)` 并夹住 [0,1] |
| onScroll invoke | `0x1000827a8..7c4` | metadata + offset `#0x4c`; `fmov d0,d8; blr x19` | `onScroll(Double)` 调用 |
| navigation delegate | `0x100082c58` | `webView:decidePolicyForNavigationAction:decisionHandler:` | 真实 WebKit navigation 回调 |
| URL root 校验 | `0x10009bc74..bd70` | `isFileURL`, standardize, resolve symlinks, `hasPrefix` | 本地资源范围检查 |
| PDF callback store | `0x100078e80..e9c` | closure pair→`*[0x100b6dd80]` | `onLocationProvider` 转给 coordinator |
| PDF callback invoke | `0x100078b30..b50` | `ldr`/`cbz`/`blr x21` | 页变时 optional invoke |
| PDF sampler | `0x10007884c..910` | `currentPage/document/convertPoint/boundsForBox` | 页/点/bounds 采样 |
| PDF aggregate | `0x10007895c..96c` | 0x41-byte stores | 未解 aggregate 产物 |
| 通用 progress gate | `0x10013ea48..54` | `fabd`; compare `0.001` | 绝对差阈值参与判断 |
| 通用 progress 写入 | `0x10013ebcc..e0` | `str d8`; payload/tag copy | 写 progress 与 optional offset |
| 保存调用 | `0x10013ecb0` | `bl 0x1001a696c` | 保存例程调用 |
| `_saveTask` | `0x100aa3018` record #27 | field descriptor 70 项 | 字段仅声明存在 |

## 可直接实现的部分

以下伪代码只表达上文已经闭合的行为；调用者归属、生命周期与未闭合的保存链不补造。

```swift
struct EbookNavigationItem: Decodable {
    let title: String
    let path: String
    let fragment: String
    let depth: /* 实际 Swift 类型未由本轮恢复；renderer 写入 token.depth - 1 */ Int
}

// renderer 输出的可实现契约（0x1009a99a0）
func renderReadOnlyMarkdown(source: String) -> (html: String, headings: [EbookNavigationItem]) {
    // 每个 heading:
    // id = "jingye-heading-\(index)"
    // headings += (title, "document.html", id, depth - 1)
    // html 添加 <hN id="id">...</hN>
    fatalError("HTML 转义/marked 具体库属于实现选择")
}

// 已闭合的本地滚动公式（0x100082680..0x1000827c4）
func normalizedVerticalProgress(contentSizeHeight: Double,
                                viewportHeight: Double,
                                contentOffsetY: Double) -> Double {
    let denominator = contentSizeHeight - viewportHeight
    guard denominator > 1 else { return 0 }
    return min(1, max(0, contentOffsetY / denominator))
}

// delegate 的可确认部分：gate 返回允许时，向 onScroll 传 fraction。
func scrollViewDidScroll(_ scrollView: UIScrollView) {
    let p = normalizedVerticalProgress(
        contentSizeHeight: scrollView.contentSize.height,
        viewportHeight: scrollView.bounds.height,
        contentOffsetY: scrollView.contentOffset.y)
    if gateAccepts(p) {       // gate 内阈值/时间语义未证实
        onScroll(p)           // 已证实 ABI：Double 位于 d0
    }
}

// PDF 已确认的协调器消费骨架（不是保存链）
func pdfPageChanged() {
    coordinator.onLocationProvider?() // 0x100078b30..b50；显式 ABI 参数仅 context
}
```

**实施限制。** 不应在没有动态证据时把上述 `onScroll` 接到 Book/Writer；不应把 fragment 脚本直接接成 TOC Button action；不应以 `_saveTask` 实现防抖或取消策略。为闭合这些部分，需运行时分别在 `0x1000827c4`、`0x100078b50` 记录 `blr` 实际目标与参数，并对 `document.html` URL/`WKWebView` 的 load selector 设置断点。
