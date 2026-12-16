# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 7

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；VA=`0x100000000 + fileoff`。本轮在补证 1–6 基础上复核 `full.asm`、`cstring_addr.txt`、`meta_all.json`、`ptrrefs.json` 与 r2（`bin.relocs.apply=true`）反汇编。结论严格区分已证实与未证实。

## 一、Markdown：renderer 的 headings 已被 JSON bridge 消费；但阅读加载器仍未闭合

### M7-1：`renderReadOnlyMarkdown` 的返回对象并非只取 `body`；同一导入函数明确读取 `headings`，取到对象后以 `JSON.stringify` 序列化，随后用 `JSONDecoder` 解码

**已证实。** `0x1000231c4` 是 MD 分支调用的导入函数（补证 6）；它在 `JSContext evaluateScript:` 返回 JSValue 后，先以 `body` 为 property name 取 body，后又以 `headings` 为 property name 取 headings。

```asm
; JSContext 执行 renderer
0x100023730..748  物化 0x1009a99a0 的 renderReadOnlyMarkdown(source) 脚本
0x100023750        ldr x1, [x8, 0x638]       ; evaluateScript:
0x100023758        mov x0, x26               ; JSContext
0x10002375c        mov x2, x19               ; NSString script
0x100023760        bl  objc_msgSend

; body property
0x10002383c..848  mov/movk 构造 "body"
0x100023850        ldr x1, [x22, 0x648]
0x100023858        mov x0, x24
0x10002385c        mov x2, x19
0x100023860        bl  objc_msgSend

; headings property
0x1000238b0..8c4  mov/movk 构造 "headings"
0x1000238cc        ldr x1, [x22, 0x648]
0x1000238d0        mov x0, x24
0x1000238d4        mov x2, x19
0x1000238d8        bl  objc_msgSend
```

`x22+0x648` 是这段 JSValue property 访问使用的 applied selector 槽；尽管本轮没有独立恢复该 selector 的字符串名，两个立即数分别就是 ASCII 小字符串 `body` 与 `headings`，而 receiver 是 renderer 返回的 JSValue，数据流不依赖命名猜测。

headings JSValue 随后再走 `x22+0x658` 指向的消息，返回 `NSData`；数据桥接为 Swift `Data` 后喂入 `JSONDecoder.decode`：

```asm
0x1000238f0        ldr x1, [x8, 0x658]
0x1000238f4        mov x0, x28               ; headings JSValue
0x1000238f8        mov x2, x20
0x100023900        bl  objc_msgSend
...
0x100023960        mov x0, x28
0x100023964        bl Foundation.Data._unconditionallyBridgeFromObjectiveC
...
0x100023974..990  JSONDecoder 分配、初始化
0x100023994..9a4  取得解码目标类型 metadata
0x1000239d8        bl Foundation.JSONDecoder.decode(...from:)
```

**中文解释：** renderer 返回 `{body, headings}` 后，原生代码确实提取 `headings`、把它转为 JSON bytes、再解为 Swift `Decodable` 值；所以“heading JSON 有 native bridge 消费”已闭合，不再是仅 JS 内生成。

### M7-2：heading JSON 的 Swift 解码结果被写入 MD 导入的输出值；其字段名/TOC UI/点击处理未证实

**已证实。** 成功解码后，函数将 `x19`（由 `JSONDecoder.decode` 返回的对象）写入输出聚合对象 `x27+0x20`：

```asm
0x1000239d8        bl  Foundation.JSONDecoder.decode(...from:)
...
0x100023be4        bl  0x1000260c8          ; 取静态对象/类型相关值
0x100023bec        add x1, x1, 0xe0
0x100023bf0        bl  swift_initStaticObject
0x100023bf4        mov x19, x0
...
0x100023c38        stp xzr, x8, [x27]
0x100023c40        stp xzr, x8, [x27, 0x10]
0x100023c44        str x19, [x27, 0x20]
```

此段存在 `JSONDecoder` 成功/失败两条控制流；失败块从 `0x100023bb0` 开始，其后仍填装输出对象，但 `x19` 改取静态对象。故只能确认 `x27+0x20` 接收“成功解码的 headings 结果或失败替代值”；不能将该固定 offset 直接命名为 `tableOfContents`。

渲染器原文（`0x1009a99a0`）给出 JSON element 的精确 shape：

```javascript
headings.push({
  title: title(token.tokens), path: 'document.html',
  fragment: id, depth: token.depth - 1
});
```

并以 `id = 'jingye-heading-' + headingIndex++` 输出 `<hN id="...">`。这证明 Swift 解码输入包含 `title/path/fragment/depth` 四键，且 fragment 值与写入 HTML 的 `id` 一致。

**未证实：**

* `0x100023994..9a4` 的 metadata 对应的 Swift nominal type 名；
* `x27+0x20` 所属结果类型字段名；
* 此结果何处进入 TOC SwiftUI UI；
* 点击后是否以 `document.html#jingye-heading-N` 或 WebView JS 滚动。

因此不得写成“TOC 已显示/已可点击”；本轮只闭合到“原生 JSON 解码并返回给上游”。

### M7-3：HTML 仍被可靠写成 `document.html`，但 `loadFileURL:allowingReadAccessToURL:` 的 applied send xref 未找到

**已证实。** body 和模板拼接、写文件仍有直接指令：

```asm
0x100023a98..ab4  物化模板 0x1009a9de0 并 String.append
0x100023abc..ac4  append renderer body
0x100023ad0..af0  append "</body></html>"
0x100023b04..b20  构造 "document.html"
0x100023b30        bl Foundation.URL.appendingPathComponent
0x100023b44        bl Foundation.Data.write(to:options:)
```

二进制中 selector 原文字节确实存在：`loadFileURL:allowingReadAccessToURL:` 位于 `0x100ab73a6`，`loadHTMLString:baseURL:` 位于 `0x100ab73cb`。但对全量指令/预建 pointer-xref/r2 `axt` 的复核，没有得到将任一 selector 槽装入 `x1`、紧接 `objc_msgSend` 的 applied-send xref。

**结论：** `document.html` 的落盘已证实；“它被 WKWebView 用 `loadFileURL:allowingReadAccessToURL:` 加载”仍为**未证实**。也未找到 `loadHTMLString:baseURL:` 的实际调用，不能以 selector 常量存在代替调用证据。

### M7-4：Markdown 路径未取得 scroll fraction 回传证据

`0x1009ace00` / `0x1009af220` 确有包含 `scrollY`、`oldFraction`、`restoreFraction` 的脚本字符串；但补证 6 已将其所在配置路径定位到 `EPUBSelectableWebView`。本轮 MD 导入函数 `0x1000231c4..cd0` 的静态调用只见：读取、JSContext renderer、body/headings bridge、JSONDecoder、HTML 写文件及 completion；未见该 fraction 脚本物化或 `ReaderProgressWriter` accessor 的 direct BL。

**结论：** Markdown scroll fraction→native 回传/进度提交，**未证实**；不能借 EPUB JS 片段归属 Markdown。

## 二、PDF：`0x100079f68` 的“所有 direct caller”结论修正为 Swift 间接 callback；state 的命名与来源仍未闭合

### P7-1：`0x100079f68` 没有可见 `BL` direct caller；唯一静态取址点是 Swift reabstraction/thunk 形式的 callback entry

对 `__text` 全量 ARM64 branch 扫描，未发现 `bl`/`b` immediate 直接指向 `0x100079f68`。但 `ptrrefs.json` 对此地址给出唯一代码取址：`0x1000c1e08`（`add`）。实机反汇编：

```asm
0x1000c1dfc  adrp x0, 0x1000b6000
0x1000c1e00  add  x0, x0, 0x6e8
0x1000c1e04  adrp x1, 0x100079000
0x1000c1e08  add  x1, x1, 0xf68           ; x1 = 0x100079f68
0x1000c1e0c  b    0x1000c1e10

0x1000c1e1c  str  x1, [sp, 8]
0x1000c1e20  mov  x8, x0
0x1000c1e24  mov  x0, 0
0x1000c1e28  blr  x8                       ; 间接 metadata/accessor 调用
...
0x1000c1e3c  ldr  x0, [x20, 0x10]
0x1000c1e40  add  x1, x20, x8              ; x1 指向 x20 内嵌 state
0x1000c1e44  ldr  x2, [sp, 8]              ; x2 = 0x100079f68
0x1000c1e50  br   x2
```

**中文解释：** `0x100079f68` 以函数地址形式传给适配器，实际调用为 `br x2`。进入时 `x0=[x20+0x10]`，`x1=x20+align(metadata value-layout)`；这比上一轮“找所有 direct callers”更精确：它不是常规 `BL` 调用，而是泛型/值类型 payload 经函数指针尾调用。

### P7-2：恢复 state 的 allocation/copy/store 上游尚不能从该 thunk 归因；但 x1 确定是某个对象 `x20` 的 metadata 对齐后内嵌值地址

上节 `0x1000c1e2c..44` 使用运行时 metadata：

```asm
0x1000c1e2c  ldur x8, [x0, -8]
0x1000c1e30  ldrb w8, [x8, 0x50]
0x1000c1e34  add  x9, x8, 0x18
0x1000c1e38  bic  x8, x9, x8              ; 对齐计算
0x1000c1e3c  ldr  x0, [x20, 0x10]
0x1000c1e40  add  x1, x20, x8
```

故 `x1` **不是**在 thunk 中由固定 `str #0x18/#0x58` 组装的独立 heap allocation；它是 `x20` 内部、依 metadata alignment 决定的值地址。`0x100079f68` 随后对这个 state 的直接读取仍是：

```asm
0x10007a020  ldr  x25, [x22, 0x18]         ; page index
0x10007a0a8  ldrb w8, [x22, 0x58]          ; whole-page flag bit0
0x10007a0dc..f4  runtime field offsets → ldp x2,x3  ; CGPoint 两个 Double
```

**未证实：** `x20` 的 concrete nominal type、其 allocation/copy 点、state 内 `+0x18/+0x58` 的写入点，以及它与 `Book.progress` / `readingOffset` / journal 的来源关系。虽然 thunk 将 `x1` 精确限定为“某 host value 的内嵌 payload”，但没有连到 Book 或 Writer 的赋值边，故不可再作来源推断。

### P7-3：PDF `ReadOnlyPDFView` closure 的具体字段名仍未恢复

补证 6 的间接调用证据保持有效：

```asm
0x100078b30  ldr x8, [0x100b6dd80]         ; resilient field offset
0x100078b38  add x8, x19, x8
0x100078b3c  ldr x21, [x8]                 ; function
0x100078b44  ldr x20, [x8, 8]              ; context
0x100078b50  blr x21
```

且 metadata field descriptor 的字段序列含 `onLocationProvider`、`onMove`，但当前二进制证据没有 `0x100b6dd80` 到 field descriptor index 的绑定表。恢复 state thunk `0x1000c1dfc` 也没有和 `0x100078b30` 的 closure pair 形成静态连边。

**结论：** `blr x21` 是 `ReadOnlyPDFView` 某个可选 closure 的调用这一点已证实；其是否 `onMove`、是否提交 PDF 进度，**未证实**。

## 三、Writer：单例初始化已证实；PDF/Markdown 交付与具体 enqueue/write 仍未证实

### W7-1：`ReaderProgressWriter` 实例确实写入全局槽 `0x100bd8cf8`

```asm
0x1001b99dc  bl   0x1001bbbe8              ; ReaderProgressWriter metadata accessor
0x1001b99e0  ldr  w1, [x0, 0x30]
0x1001b99e4  ldrh w2, [x0, 0x34]
0x1001b99e8  bl   swift_allocObject
0x1001b99ec  mov  x20, x0
0x1001b99f0  mov  x0, x19
0x1001b99f4  bl   0x1001ba2fc              ; 初始化
0x1001b99f8  adrp x8, 0x100bd8000
0x1001b99fc  str  x20, [x8, 0xcf8]         ; [0x100bd8cf8] = writer
```

metadata/field descriptor 确认该类为 `ReaderProgressWriter`（metadata `0x100ac5354`；descriptor `0x1009d8da8`；字段 `directory, journalLock, queue`）。以上只证明实例创建和全局保存。

### W7-2：Writer 序列化代码存在，但尚无从 PDF/MD callback 到它的提交边

紧邻初始化区后的函数 `0x1001b9a1c` 具有编码工作：例如 `0x1001b9a98` 取得 encoder 相关对象，`0x1001b9ab8`、`0x1001b9b08`、`0x1001b9b48` 调用 `KeyedEncodingContainer.encode(...forKey:)`。这证明该区域包含某对象编码逻辑，但**未证实**它就是 Writer 的 enqueue/write entry，也未证实参数为阅读进度。

对 MD 导入函数和 PDF `0x100078* / 0x100079*` 路径，未找到 `bl 0x1001bbbe8`，也未取得对全局槽 `0x100bd8cf8` 的已解析加载点。Swift 的 global/addressor 间接方式仍可能存在，但本轮未能以可审计指令将它还原。

**严格链：**

```text
ReaderProgressWriter metadata → alloc/init → store global 0x100bd8cf8   （已证实）
PDF page/visible-location callback → optional indirect closure           （已证实）
Markdown import → headings JSON decode + document.html write             （已证实）
PDF/Markdown → ReaderProgressWriter enqueue/write                        （未证实）
```

## 四、结论、可实现局部伪代码、待验证

### 本轮闭合矩阵

| 目标 | 状态 | 关键证据 |
|---|---|---|
| Markdown heading 输出是否被 native 消费 | **已证实** | `0x1000238b0..d8` 读取 `headings`；`0x1000238f0..964` NSData/Data；`0x100023974..9d8` JSONDecoder |
| JSON heading 是否进入 import 输出 | **已证实（字段未命名）** | `0x100023c44: str x19,[x27,#0x20]` |
| TOC UI/点击导航 | 未证实 | 无上游消费/点击 handler 静态边 |
| `document.html` 落盘 | **已证实** | `0x100023b04..b44` |
| MD 用 `loadFileURL` / WKWebView 加载 | 未证实 | selector 常量 `0x100ab73a6` 无 applied-send xref |
| MD scroll fraction 回传 | 未证实 | fraction JS 归属 EPUB，不在 MD import 链 |
| `0x100079f68` 调用机制 | **已证实为 thunk 间接尾调用** | `0x1000c1e08` 取址，`0x1000c1e44..50` `br x2` |
| 恢复 state 的宿主形态 | **已证实为 host 内嵌、metadata 对齐 payload** | `0x1000c1e2c..40` |
| 恢复 state/Book/journal 来源 | 未证实 | 缺 allocation/store 和数据边 |
| PDF closure 是哪个命名字段 | 未证实 | `0x100078b30..50` 只有 resilient offset + `blr` |
| Writer 初始化和全局槽 | **已证实** | `0x1001b99dc..9fc` |
| PDF/MD 到 Writer 提交 | 未证实 | 无可审计调用/槽读取边 |

### 可直接实现的、仅表达已证实行为的 Markdown 局部逻辑

```swift
// 返回模型名称和字段名均未恢复；以下只表达二进制数据流。
func importMarkdown(_ url: URL, directory: URL) throws -> ImportedResult {
    let source = try decodeUTF8OrUTF16Under2MiB(url)
    let result = jsContext.evaluateScript("renderReadOnlyMarkdown(source)")!

    let body = result.value(forProperty: "body") as! String
    let headingsJSON = result.value(forProperty: "headings")
        ./* native JSON conversion selector */() as! Data
    let headings = try JSONDecoder().decode(UnknownHeadingContainer.self,
                                             from: headingsJSON)

    let html = template + body + "</body></html>"
    try html.data(using: .utf8)!.write(to: directory.appendingPathComponent("document.html"))
    return ImportedResult(/* unknown fields */, headings /* stored at output +0x20 */)
}
```

这里 `UnknownHeadingContainer` 不应被替换为已命名的 TOC 类型；也不应加入 WKWebView load、scroll progress 或 Writer save，因为那些边尚未被取证。

### 待验证与下一步建议

1. **MD 阅读加载：** 对 ObjC `__objc_selrefs` 的 pointer authentication / chained-fixups 解码后，再从 `loadFileURL:allowingReadAccessToURL:` selref 反查 applied `objc_msgSend`；当前普通静态 xref 不足。
2. **heading→TOC：** 从 `0x100023c44` 输出对象调用者继续追踪，先恢复其 concrete return type 与 `+0x20` field，再找 SwiftUI `ForEach` / action closure / fragment URL 构造。
3. **PDF state：** 以 `0x1000c1dfc` 所取的 `0x1000b66e8` metadata/accessor 为锚，找 `x20` host 的构造和 `x20+alignedPayload` 写入，而不是再搜固定 `+0x58` store。
4. **PDF closure：** 解析 `0x100b6dd80` 的 runtime field-offset global 初始化，映射至 `ReadOnlyPDFView` descriptor field index；仅动态抓取 closure pair 前不得命名。
5. **Writer：** 解 Swift global addressor/chained fixup 后对 `0x100bd8cf8` 的加载点建 xref；再以 `queue`/`journalLock` 使用点切出实际异步 write/enqueue，并要求取得 PDF/MD callback 到该点的完整数据流。
