# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 6

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；VA=`0x100000000 + fileoff`。本轮重查 `full.asm`、Swift nominal/field metadata、r2（`bin.relocs.apply=true`）及实际指令。所有“已证实”均以地址和指令为准；没有连续赋值/调用边者明确列为未证实。

## 一、PDF：`0x100078a44` 闭包来源与恢复状态对象

### P6-1：`0x100078a44` 所执行的是“由弱捕获对象字段保存的可选 closure”；其 closure pair 的装配点已定位到同一 PDF representable 初始化函数，但字段名及最终 invoke target **仍未证实**

**已证实事实。** `0x100078a44` 的第一个参数是一个 weak-capture wrapper；加载成功后，函数用该对象的运行时 field-offset `0x100b6dd80` 取一对 closure words，并以 `blr` 调用。

```asm
0x100078a58  mov  x20, x1
0x100078a5c  mov  x19, x0
0x100078a60  add  x0, x0, 0x10
0x100078a78  bl   swift_unknownObjectWeakLoadStrong
0x100078a7c  cbz  x0, 0x100078b64
...
0x100078b30  adrp x8, 0x100b6d000
0x100078b34  ldr  x8, [x8, 0xd80]     ; runtime field offset
0x100078b38  add  x8, x19, x8
0x100078b3c  ldr  x21, [x8]           ; closure function
0x100078b40  cbz  x21, 0x100078b60
0x100078b44  ldr  x20, [x8, 8]        ; closure context
0x100078b48  mov  x0, x20
0x100078b4c  bl   swift_retain
0x100078b50  blr  x21
0x100078b54  mov  x0, x21
0x100078b58  mov  x1, x20
0x100078b5c  bl   0x10009ce30          ; closure dispose
```

**解释。** `blr x21` 的目标不是静态 BL；`x21` 来自加载的对象实例字段，故不能把该地址直接命名为 `onMove`、`onLocationProvider`、`EbookReaderView.onProgressChange` 或 Writer。

**选择状态门控亦已证实。** 在调用 closure 前，函数从第二个 weak wrapper（`x20`）取得 PDFView，读取 `currentSelection` 和 selection 的 `string`；只有无 selection、无 string 或 string 长度为零才到 `0x100078b30`：

```asm
0x100078aac  add x0, x20, 0x10
0x100078ab0  bl  swift_unknownObjectWeakLoadStrong
0x100078ab8  ldr x1, [x8, 0xb30]       ; currentSelection
0x100078ac4  bl  objc_msgSend
0x100078adc  ldr x1, [x8, 0xb38]       ; string
0x100078ae8  bl  objc_msgSend
0x100078b2c  cbnz x8, 0x100078b60      ; 非空字符串则退出
```

**与 representable 初始化的已闭合连接。** 同一段 PDF 安装函数在 `0x100078610..690` 分配两个 `+0x10` 弱引用 wrapper，并把某对值写到第三个 closure context：

```asm
0x100078610..648  swift_allocObject → swift_unknownObjectWeakInit  ; wrapper #1
0x100078650..670  swift_allocObject → swift_unknownObjectWeakInit  ; wrapper #2
0x100078678..688  swift_allocObject
0x100078690        stp x19, x20, [x0, 0x10]
```

其中通知桥为：

```asm
0x1000c2308  ldp x0, x1, [x20, 0x10]
0x1000c230c  b   0x100078a44
```

而位置采样桥为：

```asm
0x1000c2310  mov x0, x20
0x1000c2314  b   0x1000787f0
```

这证实二者都属于同一 PDF 装配区域，却**没有**证实 `0x100078a44` 内 field-offset `0xd80` 就对应 `ReadOnlyPDFView` 的哪一个命名字段。

`ReadOnlyPDFView` metadata/field descriptor 给出的字段序列是事实：metadata `0x100ac5244`，descriptor `0x1009d7e34`，field descriptor `0x100aa2d14`：

```text
document, viewportSize, location, navigationID, searchTarget,
onLocationProvider, background, nightMode, onToggleControls,
onReady, onEndAttempt, onMove
```

但 field descriptor 仅含名称/type reference；此处访问使用运行时 offset global，未取得该 global 的 field-name 绑定。因此“`blr x21` = onMove/onLocationProvider”是**未证实**，也就不能把其 target 追认成 `EbookReaderView.onProgressChange` 或 `ReaderProgressWriter`。

### P6-2：恢复状态对象的实例 layout 被进一步证实为“运行时 metadata-offset 驱动”，但来源、类型名和写入者仍未找到

`0x100079f68(x0=PDFView, x1=state)` 把 `x1` 保存为 `x22`：

```asm
0x100079f88  mov x22, x1
0x100079f8c  mov x19, x0
```

随后直接读 `x22+0x18` 给 `PDFDocument pageAtIndex:`：

```asm
0x10007a020  ldr x25, [x22, 0x18]
0x10007a024  ... selector pageAtIndex:
0x10007a030  mov x2, x25
0x10007a034  bl  objc_msgSend
```

以及读 `x22+0x58 bit0` 决定 whole-page 路径：

```asm
0x10007a0a8  ldrb w8, [x22, 0x58]
0x10007a0ac  tbz  w8, 0, 0x10007a224
0x10007a0b0  ... x1=goToPage:, x2=PDFPage
0x10007a0c0  bl   objc_msgSend
```

坐标路径先通过 metadata accessor（`0x10007a050: bl 0x1000b66e8`）与 runtime offsets 取状态内嵌字段；最终将两项作为 `CGPoint` 传入 `PDFDestination initWithPage:atPoint:`：

```asm
0x10007a0dc  ldrsw x8, [x24, 0x14]
0x10007a0e0  ldr x8, [x21, x8]         ; 与 page index 比较
0x10007a0ec  ldrsw x8, [x24, 0x18]
0x10007a0f0  add x8, x21, x8
0x10007a0f4  ldp x2, x3, [x8]          ; 两个 Double / CGPoint
```

因此上一轮“`+0x48/+0x50`”应严格修订：最终坐标仍确实进入 destination 构造，但本轮可见代码表明 `0x100079f68` 先通过 state type metadata 的 runtime offsets 转取，不能把反编译显示的固定 `+0x48/+0x50` 当作跨版本稳定 layout 事实。`+0x18` 和 `+0x58` 是此函数中直接指令所见的固定访问。

**未证实：**

* `x1` state 的 Swift nominal type 名；
* state 的 `swift_allocObject` 分配点；
* `strb ...,#0x58` 或与之同一 metadata-layout 的 store 写入点；
* 页索引/点/whole-page 标记来自 `Book.progress`、`Book.readingOffset`、journal 或纯会话状态的哪一处。

虽然 metadata 已确认 `Book` 有 `progress`、`readingOffset`，`StoredBookModel` 有 `_progress`、`_readingOffset`，但本轮未取得它们到 `x22` 状态的赋值边，不能建立来源关系。

## 二、Writer：`ReaderProgressWriter` 的真实直接调用边与 PDF/Markdown 边界

### W6-1：全二进制中对 `ReaderProgressWriter` metadata accessor `0x1001bbbe8` 的直接 BL 仅见一处，且它是单例/缓存初始化路径，不是阅读回调写入边

`ReaderProgressWriter` metadata：`0x100ac5354`；descriptor：`0x1009d8da8`；field descriptor：`0x100aa4eb0`；字段：`directory, journalLock, queue`。

其 metadata accessor：

```asm
0x1001bbbe8  adrp x1, 0x100b73000
0x1001bbbec  add  x1, x1, 0x408
0x1001bbbf0  adrp x2, 0x1009d8000
0x1001bbbf4  add  x2, x2, 0xda8      ; ReaderProgressWriter descriptor
0x1001bbbf8  b    0x10002aad8
```

直接 caller 是 `0x1001b99dc`：

```asm
0x1001b99d8  mov x0, 0
0x1001b99dc  bl  0x1001bbbe8
0x1001b99e0  ldr w1, [x0, 0x30]
0x1001b99e4  ldrh w2, [x0, 0x34]
0x1001b99e8  bl  swift_allocObject
0x1001b99ec  mov x20, x0
0x1001b99f0  mov x0, x19
0x1001b99f4  bl  0x1001ba2fc
0x1001b99f8  adrp x8, 0x100bd8000
0x1001b99fc  str x20, [x8, 0xcf8]
```

**中文解释：** accessor 返回类型 metadata，随后分配 Writer object，初始化后将实例写入全局槽 `0x100bd8cf8`。这闭合了“Writer 有全局保存实例”的初始化边；没有显示 PDF/Markdown callback 参数，也没有证明该调用本身为一次进度提交。

`full.asm` 中检索 `bl 0x1001bbbe8` 仅得到上述 `0x1001b99dc`（另有 accessor 内/跳板 `0x1001bbbe4 → b 0x1001bbbe8`）。本轮未找到 PDF `0x100078*`、恢复 `0x100079*` 或 Markdown `0x100023*` 到它的 direct BL。

### W6-2：PDF 与 Markdown 到 Writer 的调用边仍未证实

* PDF notification 路径终止在 runtime closure `blr x21`（`0x100078b50`）；无静态 target。
* PDF visible-location 路径为 `0x1000c2314 → 0x1000787f0`，本轮仍没有其到 Writer 的 direct edge。
* Markdown 函数 `0x1000231c4` 是导入/预处理函数（见下一节），无 `bl 0x1001bbbe8`。

故可写成的严格链只到：

```text
PDF page-change → changed: bridge → 0x100078a44 → indirect optional closure
PDF visible position → 0x1000787f0
ReaderProgressWriter initialization → global 0x100bd8cf8
```

三段之间没有本轮取得的静态调用边；“PDF/MD 均汇入 Writer”是**未证实**。

## 三、Markdown：宿主、渲染、HTML 模板与 WebView selector

### M6-1：`renderReadOnlyMarkdown(source)` 的实际 caller 已闭合为 Markdown 导入/预处理函数；该函数由文件类型 `MD` 分支调用

`0x10000927c..2b8` 明确将格式字符串与 `"MD"` 比较：

```asm
0x10000927c  mov x1, x24
0x100009280  mov w2, 0x444d            ; "MD"
0x100009284  mov x3, -0x1e00000000000000
0x10000928c  bl  _stringCompareWithSmolCheck...
0x1000092a4  tbz w23, 0, 0x1000092c0
0x1000092a8  add x20, x19, 0x600
0x1000092b0  mov x1, x26
0x1000092b4  mov x21, x22
0x1000092b8  bl  0x1000231c4
```

因此 `0x1000231c4` 是 MD 分支的被调用函数，且它收到文件 URL（进入 `Foundation.Data(contentsOf:options:)`）：

```asm
0x1000232c0  mov x0, x22
0x1000232c4  mov x1, 0
0x1000232cc  bl  Foundation.Data.contentsOf:options:
```

它还实施 2 MiB 上限：

```asm
0x100023334  cmp x8, 0x200, lsl 12     ; 0x200000
0x100023338  b.le 0x100023368
```

并 UTF-8 解析、失败时尝试 UTF-16：

```asm
0x100023374  bl Foundation.String.Encoding.utf8 getter
0x100023384  bl Foundation.String.init(data:encoding:)
0x100023390  bl Foundation.String.Encoding.utf16 getter
0x1000233a0  bl Foundation.String.init(data:encoding:)
```

渲染器调用的严格位置是：

```asm
0x100023730  ADRP/ADD/SUB → 0x1009a99a0  ; renderReadOnlyMarkdown(source)
0x100023748  bl Foundation.String._bridgeToObjectiveC
0x100023750  ldr x1, [x8, 0x638]        ; evaluateScript:
0x100023758  mov x0, x26                 ; JSContext receiver
0x10002375c  mov x2, x19                 ; NSString script
0x100023760  bl  objc_msgSend
```

即 renderer 在 **JavaScriptCore `JSContext evaluateScript:`** 中执行，而不是 WKWebView 的 `evaluateJavaScript:completionHandler:`。

### M6-2：HTML 模板的实际用途已比上一轮更完整：它与 renderer 的 `body` 字符串拼装后，写成 `document.html`；尚未找到此 HTML 的 `loadHTMLString:baseURL:` 使用边

模板并非仅“被物化”。`0x100023a98..af0` 将 `0x1009a9de0` 追加到正在构建的 Swift String，随后追加 renderer 结果中的 body / 结尾 HTML：

```asm
0x100023a98  adrp x8, 0x1009a9000
0x100023a9c  add  x8, x8, 0xde0
0x100023aa0  sub  x8, x8, 0x20          ; 物化 0x1009a9de0 模板
0x100023aac  ...
0x100023ab4  bl   String.append
0x100023abc  ldur x0, [x8, -0x100]
0x100023ac4  bl   String.append          ; 拼入 body 变量
0x100023ad0..aec  常量 "</body></html>"
0x100023af0  bl   String.append
```

之后形成文件名 `document.html`，并执行 Data 写文件：

```asm
0x100023b04..b20  构造 "document.html"
0x100023b30  bl Foundation.URL.appendingPathComponent
0x100023b44  bl Foundation.Data.write(to:options:)
```

**结论：** `0x1009a9de0` 模板的用途已经闭合为“MD 导入时，和 JS renderer 返回 body 拼接，并落盘为 `document.html`”。它不是只存在于常量区。

**仍未证实：** 该 `document.html` 后续被哪个 reader/WebView 加载；二进制 selector string `loadHTMLString:baseURL:` 位于 `0x100ab73cb`，本轮未在 selector ref/relocation/xref 中取得其实际 `objc_msgSend` 使用点，故不能称 Markdown 使用了 `loadHTMLString:`。反而本函数落盘证据支持后续可能采用 file URL 路径，但“可能”不作为结论。

### M6-3：`0x10008146c..4c0` 的 fragment/fraction 配置属 EPUB 选择 WebView 路径，不能归给 Markdown

该片段的两段 JS 物化/append 是事实：

```asm
0x10008146c..484  物化 0x1009ab9b0 并 String.append
0x1000814a8..4c0  物化 0x1009acbe0 并 String.append
```

但紧接着有 `EPUBSelectableWebView` 类型锚：

```asm
0x1000814cc  adrp x0, 0x100b6e000
0x1000814d0  add  x0, x0, 0x2c0
0x1000814d4  adrp x1, 0x10097b000
0x1000814d8  add  x1, x1, 0x440          ; "EPUBSelectableWebView"
0x1000814dc  bl   0x1000260c8
```

对应 Swift nominal metadata 已存在：`EPUBSelectableWebView` metadata `0x100ac51f4`、descriptor `0x1009d7b0c`、field descriptor `0x100aa2a70`，字段为：

```text
onAnnotationsRendered, annotationRoot, selectionContext, selectedAnchor,
annotationObserver, requestedAnnotations, annotationRenderRevision
```

故 fragment 脚本 `0x1009ab9b0`、fraction 脚本 `0x1009acbe0` 已能严格归属 **EPUBSelectableWebView 配置任务**，不能作为 Markdown 文档层/进度层证据。

### M6-4：脚本消息 selector 的 receiver 类已闭合为 EPUB 相关三类；没有 Markdown receiver

r2 的 Objective-C method/selector metadata 将 `userContentController:didReceiveScriptMessage:` 指向同一 IMP/entry `0x100978e78` 的三个声明：

```text
method.txt_reader.EPUBSelectableWebView.userContentController:didReceiveScriptMessage:
method.txt_reader._33470547BB55D77A6BC4CCCD5EDD8963.EPUBTextSelectionProxy.userContentController:didReceiveScriptMessage:
method.txt_reader._75F2D712CDDAE6D5D170E2DD0E95687A.EPUBSelectionObserver.userContentController:didReceiveScriptMessage:
```

selector 原文地址为 `0x100ab99bd`。`0x100978e78` 位于 ObjC method-list/const 数据而非可直接反汇编的 `__text`（r2 读出 `invalid` 数据字），故本轮没有该 IMP 的具体机器码体，也无法从这一表项单独识别消息名/body shape。

**严格结论：** 已证实该 selector 的实现声明属于 EPUBSelectableWebView/EPUB selection 辅助对象，而非已知 Markdown type。未找到 `jingye-heading-` 的 Swift 字符串消费者、headings JSON decode、TOC UI 或 Writer 调用边。

## 四、闭合清单、可实现伪代码与待验证

### 本轮新增闭合

| 项目 | 状态 | 证据 |
|---|---|---|
| PDF 间接 closure 的存储形态 | 已证实 | `0x100078b30..b50`：runtime offset→function/context pair→`blr` |
| PDF callback 的 selection gating | 已证实 | `0x100078aac..b2c`：`currentSelection`、`string`、非空退出 |
| PDF wrapper/bridge 所在装配区域 | 已证实 | `0x100078610..690`；`0x1000c2308..14` |
| Writer metadata accessor 的 direct caller | 已证实 | `0x1001b99dc → 0x1001bbbe8`，实例写 `0x100bd8cf8` |
| MD renderer 上游宿主 | 已证实为 MD 导入分支 | `0x10000927c..2b8` 比较 `MD` 后调用 `0x1000231c4` |
| JS renderer 执行 API | 已证实 | `0x100023730..760`，JSContext `evaluateScript:` |
| HTML 模板使用 | 已证实为拼 `body` 后写 `document.html` | `0x100023a98..af0`、`0x100023b04..b44` |
| fraction/fragment 脚本所属 | 已证实为 EPUBSelectableWebView 配置路径 | `0x10008146c..4dc` |
| script-message receiver 声明 | 已证实为 EPUB 三类 | ObjC method metadata `0x100978e78` |

### 可直接复现的 Markdown 导入局部逻辑（只表达已证实行为）

```swift
func importMarkdown(_ url: URL, outputDirectory: URL) throws {
    let data = try Data(contentsOf: url)
    guard data.count <= 0x20_0000 else { throw TooLarge() }
    let source = String(data: data, encoding: .utf8)
              ?? String(data: data, encoding: .utf16)
    guard let source else { throw DecodeFailed() }

    // JSContext.evaluateScript("renderReadOnlyMarkdown(source)")
    // 返回对象中的 body 被取出；headings 的 Swift 消费未证实。
    let body = evaluateReadOnlyMarkdownInJSContext(source)
    let html = htmlTemplate + body + "</body></html>"
    try html.data(using: .utf8)!.write(to: outputDirectory.appendingPathComponent("document.html"))
}
```

该伪代码不声称 `document.html` 的实际加载器、baseURL、heading 数据持久化或阅读进度写入。

### 待验证与下一步

1. **PDF indirect closure 命名：** 需在运行时抓取 `0x100078a44` 的 `x19 + *(0x100b6dd80)` pair，或恢复 ReadOnlyPDFView resilient field-offset table，才能把 `blr x21` 绑定到具体 `onMove`/其他 closure。
2. **恢复 state 来源：** 对 `0x100079f68` 的所有 direct callers 做数据流回溯；尤其找传入 `x1` 的 allocation、copy 和 metadata-offset store，不能只按字节偏移搜 `strb #0x58`。
3. **Writer 提交函数：** 从全局实例槽 `0x100bd8cf8` 的读取点、`ReaderProgressWriter` vtable/方法描述及 `journalLock/queue` 的使用点出发，定位实际 enqueue/write 方法；metadata accessor 只证明初始化。
4. **Markdown 阅读加载：** 搜 `document.html` 常量和 `loadFileURL:allowingReadAccessToURL:` 的 applied selector refs/ObjC sends；本轮 `loadHTMLString:` 未出现可证实 xref。
5. **`jingye-heading-` 消费：** 对 renderer 输出的 JSValue property 读取、JSON bridge、以及 `document.html`/fragment 字符串构造点做动态 trace；现有静态证据只证明生成，不证明 TOC 消费。
