# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 12

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）。VA = `0x100000000 + fileoff`。本轮重新核查补证 1–11，并只把可由地址、机器指令及数据流直接支持的内容列为“已证实”。

## 一、Markdown：TOC 数据产物已闭合；SwiftUI TOC 控件/点击跳转仍未闭合

### M12-1 `EbookNavigationItem` 是 Markdown headings JSON 的目标元素类型，字段声明顺序再核

**已证实。** Swift 类型 metadata / descriptor / field descriptor 分别为：

```text
metadata    0x100ac518c
descriptor  0x1009d763c
fieldmd     0x100aa2164
字段顺序    title, path, fragment, depth
```

field descriptor 的逐条原始解析（每项 12 字节，name relative pointer 在 record `+0x8`）如下：

```text
0x100aa2174 -> title
0x100aa2180 -> path
0x100aa218c -> fragment
0x100aa2198 -> depth
```

Markdown renderer 内置 JS（`0x1009a99a0`）的对象原文是：

```js
headings.push({title: title(token.tokens), path: 'document.html',
               fragment: id, depth: token.depth - 1});
```

而 importer 中的 JSON 解码调用是：

```asm
0x100023974  mov x0,#0
0x100023978  bl  Foundation.JSONDecoder.allocator
...
0x100023994  adrp x0,0x100b6d000
0x100023998  add  x0,x0,#0x3c8
0x10002399c  adrp x1,0x100979000
0x1000239a0  add  x1,x1,#0x5d8
0x1000239a4  bl   0x1000260c8
0x1000239ac  bl   0x100027f00
0x1000239d8  bl   Foundation.JSONDecoder.decode(...)
...
0x100023c44  str  x19,[x27,#0x20]
```

中文解释：renderer 输出的四个 JSON key 与 `EbookNavigationItem` 的四个反射字段逐项同名；该解码结果随后被存入 importer 输出 aggregate 的 `+0x20`。这闭合了“Markdown headings → `[EbookNavigationItem]` → 导入结果”的数据生产链。

**未证实：** `title/path/fragment/depth` 的 value-layout 固定字节偏移。field descriptor 只给出声明字段及顺序，不能据此把某个字段写成未经 runtime field-offset vector 验证的 `+imm`。

### M12-2 `document.html` 与 TOC fragment 的导入侧引用关系已闭合，但不等于点击行为

**已证实。** `document.html` 由指令直接构造并写出：

```asm
0x100023b04  mov  x0,#0x6f64             ; "do"
0x100023b08  movk x0,#0x7563,lsl #16     ; "cu"
0x100023b0c  movk x0,#0x656d,lsl #32     ; "me"
0x100023b10  movk x0,#0x746e,lsl #48     ; "nt"
0x100023b14  mov  x1,#0x682e             ; ".h"
0x100023b18  movk x1,#0x6d74,lsl #16     ; "tm"
0x100023b1c  movk x1,#0x6c,lsl #32       ; "l"
0x100023b30  bl   0x1009723f8            ; URL appendingPathComponent 路径
0x100023b44  bl   0x1009725fc            ; Data.write(to:options:) 路径
```

JS 同时把每一 heading 的 `path` 固定为 `document.html`，并将 HTML 标题写为：

```js
const id = 'jingye-heading-' + headingIndex++;
return '<h' + token.depth + ' id="' + id + '">' + ...;
```

中文解释：TOC 条目中的 `path` 与物化文件名一致，`fragment` 与该 HTML 中 `<hN id=...>` 一致；这是同一导入产物内部的可解析引用。

**未证实：** 任一 `EbookNavigationItem` 被 SwiftUI `List` / `ForEach` / `Button` 消费，或任一点击把 `path + fragment` 交给 reader/WebKit。当前没有从本类型 metadata、field accessor 或 aggregate `+0x20` 到 SwiftUI action 的连续静态边，不能把上述内部链接关系表述为“目录可点击跳转”。

### M12-3 `EbookContentsPanel` 仅证明名称字符串存在，不能当作 TOC UI 证据

**已证实：** `__cstring` 有精确字符串：

```text
0x1009b2b60  "EbookContentsPanel"
```

**未证实：** 它对应 app 自建 SwiftUI panel、其参数类型为 `[EbookNavigationItem]`、或它渲染 Markdown TOC。对该字符串、`EbookNavigationItem` descriptor `0x1009d763c`、metadata `0x100ac518c` 及字段名地址执行静态 `axt`，没有产生可用 code xref；而字符串本身不能构成调用/消费证据。

### M12-4 fragment DOM 查询脚本仍只证明脚本存在

**已证实：** cstring 中保留：

```js
const target = document.getElementById(fragment) ||
               document.getElementsByName(fragment)[0];
return target ? Math.max(0, target.getBoundingClientRect().top + scrollY) : 0;
```

地址：`0x1009af850`；另一个实际 `scrollTo` 片段位于 `0x1009ab9b0`。

**未证实：** 上述 `fragment` 入参来自 `EbookNavigationItem.fragment`，或 receiver 正是 Markdown `document.html`。静态字符串共存不足以建立数据流。

## 二、Markdown 装载：已找到真实 WKWebView 异步 JavaScript 调用，但它属于 EPUB 连续阅读协调器；Markdown `document.html` 装载仍未证实

### M12-5 本体真实调用 WebKit 的 `WKWebView.callAsyncJavaScript`，但调用方可归属 EPUB coordinator

**已证实。** import 表含 Swift WebKit 扩展符号：

```text
0x10097553c  $sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2inAF17completionHandlery...
```

在 `0x10009a238` 有真实直接调用：

```asm
0x10009a20c  adrp x5,0x10009a000
0x10009a210  add  x5,x5,#0x4b0          ; completion 函数地址
0x10009a21c  add  x0,x8,#0x11f          ; x0 = Swift String 参数
0x10009a220  orr  x1,x27,#0x8000000000000000
0x10009a224  mov  x2,x20
0x10009a228  mov  x3,#0
0x10009a22c  mov  x4,x24
0x10009a230  mov  x6,x26
0x10009a238  bl   0x10097553c           ; WKWebView.callAsyncJavaScript
```

调用所在 task 状态机周围的 ObjC runtime 名称连续出现：

```text
0x1009aa710  ...EPUBContinuousScrollView
0x1009aa7b0  ...ContinuousEPUBView11Coordinator
0x1009aaa30  ...ContinuousEPUBView11Coordinator4Slot
0x1009aad40  EPUBSelectableWebView
0x1009aae50  EPUBTextSelectionProxy
```

且该 task 在 `0x10009a0d8..0x10009a10c` 对 `x22`（task context）构造 continuation，再在后续访问 EPUB 相关状态字段；因此可严谨归属为 **ContinuousEPUBView.Coordinator 的 WebKit 异步 JS 路径**。

中文解释：此前“没有恢复任何 WebKit 静态 send site”需要修正为：本体确实有 WebKit JS 调用的直接静态 call；但其可识别宿主是 EPUB 连续阅读 coordinator，而非 Markdown importer。

### M12-6 Markdown `document.html` 与该 WK 调用之间没有静态数据边

**已证实的分离事实：**

1. Markdown importer 在 `0x100023b04..0x100023b44` 构造并写出 `document.html`（M12-2）。
2. EPUB coordinator 在 `0x10009a238` 调用 `WKWebView.callAsyncJavaScript`（M12-5）。
3. Markdown importer 的完整关键范围 `0x1000231c4..0x100023cd0` 未出现对 `0x10097553c` 的 `bl`。

**未证实：** Markdown 文件由该 WKWebView 或任何 WKWebView 装载；未证实装载 API 是 `loadFileURL:allowingReadAccessToURL:` / `loadHTMLString:baseURL:` / `loadRequest:`；未证实 `document.html` URL 被传到 `0x10009a238` 所在对象。

补充的 selector inventory 仍是：

```text
0x100b64720 -> "loadFileURL:allowingReadAccessToURL:"
0x100b64a28 -> "loadHTMLString:baseURL:"
```

但没有恢复“装入 x1 → objc_msgSend”的对应 send-site。因此 selector 存在不等于 Markdown 调用。

### M12-7 `callAsyncJavaScript` 不是文件装载 API，不能替代加载证据

**已证实：** 导入符号的 ABI 名明确为 `callAsyncJavaScript(_:arguments:in:completionHandler:)`，且调用 `0x10009a238` 参数位置符合该 Swift import（脚本 String、arguments、frame/content world、completion）。

中文解释：这是对既有 WebView 文档执行异步 JavaScript 的接口；其存在可证明 EPUB WebKit runtime 脚本能力，但不提供 HTML/file URL 首次装载的证据。

## 三、PDF：state host 复核、第二 closure 的严格边界、背景字段

### P12-1 `ReadOnlyPDFView` 的字段声明顺序与已确认的第一回调绑定

**已证实。** metadata `0x100ac5244` → descriptor `0x1009d7e34` → fieldmd `0x100aa2d14`。field descriptor records 的名称解析为：

```text
0x100aa2d24 document             0x100aa2d60 onLocationProvider
0x100aa2d30 viewportSize         0x100aa2d6c background
0x100aa2d3c location             0x100aa2d78 nightMode
0x100aa2d48 navigationID         0x100aa2d84 onToggleControls
0x100aa2d54 searchTarget         0x100aa2d90 onReady
                                 0x100aa2d9c onEndAttempt
                                 0x100aa2da8 onMove
```

update 函数（始于 `0x1000781c4`）将 field-offset vector 的 `+0x30` 所指 closure pair 转移给 coordinator：

```asm
0x100078e80  ldrsw x8,[x25,#0x30]
0x100078e84  add   x8,x27,x8
0x100078e88  ldp   x9,x0,[x8]            ; value 源 pair
0x100078e90  ldr   x8,[x8,#...]          ; offset global 0x100b6dd80
0x100078e94  add   x8,x21,x8
0x100078e98  ldp   x19,x28,[x8]
0x100078e9c  stp   x9,x0,[x8]
```

页变通知 closure `0x100078a44` 又读取同一 coordinator 字段并调用：

```asm
0x100078b30  adrp x8,0x100b6d000
0x100078b34  ldr  x8,[x8,#0xd80]         ; [0x100b6dd80]
0x100078b38  add  x8,x19,x8
0x100078b3c  ldr  x21,[x8]
0x100078b40  cbz  x21,0x100078b60
0x100078b44  ldr  x20,[x8,#8]
0x100078b48  mov  x0,x20
0x100078b4c  bl   swift_retain
0x100078b50  blr  x21
```

因此，`0x100b6dd80` 是从 `ReadOnlyPDFView.onLocationProvider` 转入 coordinator 并由页变处理调用的 closure pair，结论维持为**已证实**。

### P12-2 `0x100b6dd88` 仍只能命名为“第二 transferred closure”；`onMove` 未证实

**已证实。** 紧随上段的第二次独立转移为：

```asm
0x100078ec4  ldrsw x8,[x25,#0x38]
0x100078ec8  add   x8,x27,x8
0x100078ecc  ldp   x9,x0,[x8]            ; 源 closure pair
0x100078ed0  adrp x8,0x100b6d000
0x100078ed4  ldr  x8,[x8,#0xd88]         ; [0x100b6dd88]
0x100078ed8  add  x8,x21,x8
0x100078edc  ldp  x19,x28,[x8]
0x100078ee0  stp  x9,x0,[x8]
0x100078ee4  bl   swift_retain
0x100078ef0  bl   0x10009ce30            ; 释放被替换旧 pair
```

中文解释：地址 `0x100b6dd88` 确定是 coordinator 中第二个、由 PDF representable update 更新的 closure pair。

**未证实：** 它就是源码字段 `onMove`。原因不是字段名缺失（fieldmd 的确有末项 `onMove`），而是本轮仍未取得 runtime `ReadOnlyPDFView` field-offset vector 中每一项的实际值 / initializer copy-map，无法把 source vector `#0x38` 严格绑定至第 11 个声明字段。字段声明顺序和两个相邻 source vector slot 只支持布局推断，不满足本报告的事实标准。

### P12-3 state host 的 payload 类型、转发 ABI、析构链已闭合；host nominal type 与构造者未证实

**已证实。** `ReadOnlyPDFView` metadata accessor：

```asm
0x1000b66e8  adrp x1,0x100b6f000
0x1000b66ec  add  x1,x1,#0xaf0
0x1000b66f0  adrp x2,0x1009d7000
0x1000b66f4  add  x2,x2,#0xe34          ; descriptor 0x1009d7e34
0x1000b66f8  b    0x10002aad8            ; singleton metadata helper
```

state-host forwarding thunk：

```asm
0x1000c1dfc  adrp x0,0x1000b6000
0x1000c1e00  add  x0,x0,#0x6e8           ; ReadOnlyPDFView metadata accessor
0x1000c1e04  adrp x1,0x100079000
0x1000c1e08  add  x1,x1,#0xf68           ; continuation
...
0x1000c1e28  blr  x8                     ; metadata()
0x1000c1e2c  ldur x8,[x0,#-8]
0x1000c1e30  ldrb w8,[x8,#0x50]          ; alignment mask
0x1000c1e34  add  x9,x8,#0x18
0x1000c1e38  bic  x8,x9,x8               ; alignUp(0x18, mask)
0x1000c1e3c  ldr  x0,[x20,#0x10]
0x1000c1e40  add  x1,x20,x8              ; inline ReadOnlyPDFView payload
0x1000c1e44  ldr  x2,[sp,#8]
0x1000c1e50  br   x2
```

析构路径 `0x1000c1c84..0x1000c1df8` 也先得到同一 metadata，再按 field-offset vector 释放 payload：

```asm
0x1000c1d88  ldrsw x8,[x19,#0x28]
0x1000c1d8c  ldr   x8,[x27,x8]
0x1000c1d90  bl    swift_release
0x1000c1d94  ldrsw x8,[x19,#0x30]
0x1000c1d98  add   x8,x27,x8
0x1000c1d9c  ldr   x0,[x8,#8]
0x1000c1da0  bl    swift_bridgeObjectRelease
...（继续经 #0x34/#0x38/#0x3c）
```

中文解释：host 的 header 从 `+0x18` 起经过 `ReadOnlyPDFView` alignment 动态对齐后，内嵌 concrete `ReadOnlyPDFView` value；`host+0x10` 作为另一个转发参数。payload 类型与 ABI 已闭合。

**未证实：** host 自身 Swift nominal type 名、`swift_allocObject` 构造点、以及题列 `host+0x18/+0x48/+0x50/+0x58` 的“固定业务字段”解释。payload 起点是 `alignUp(0x18, alignmentMask)`，不是可跳过 ABI 检查而固定解释的普通字段偏移。

### P12-4 `background` / `nightMode` 是 ReadOnlyPDFView 具名字段；其来源及 PDF 边距设置未证实

**已证实：** fieldmd 中：

```text
0x100aa2d6c -> background
0x100aa2d78 -> nightMode
```

并且 PDF update 逻辑确实向 UIKit/PDFKit receiver 发送背景色消息：

```asm
0x100078f94  adrp x8,0x100b64000
0x100078f98  ldr  x1,[x8,#0x6d8]
0x100078f9c  ldur x0,[x29,#-0xb0]
0x100078fa0  mov  x2,x27
0x100078fa4  bl   objc_msgSend
```

其中 selref `0x100b646d8` 解出的 selector 原文为：

```text
setBackgroundColor:
```

中文解释：PDF representable update 确有背景色 ObjC send；同时 view 类型声明中有 `background`、`nightMode` 两字段。

**未证实：** `setBackgroundColor:` 的 `x2=x27` 是否直接由 `ReadOnlyPDFView.background` 计算；`nightMode` 是否驱动该颜色；背景偏好值来自哪个 settings object；PDF page margin / page-break / displayBox 设置来自何处。当前仅有字段声明和一次 UIKit 背景 setter send，缺少 field-offset → 参数构造 → settings source 的连续链。

## 四、Writer、结论表与下一步

### W12-1 Writer global 读取者已复核，仍没有 PDF/Markdown 直接调用边

**已证实。** Writer global 为 `0x100bd8cf8`；下列入口均以 ADRP+LDR 读取它，再取 queue/同步执行路径：

```asm
0x100151f5c  adrp x8,0x100bd8000
0x100151f60  ldr  x20,[x8,#0xcf8]        ; 0x100bd8cf8
0x100151f68  ldr  x8,[x8,#0x3d8]
0x100151f6c  ldr  x21,[x20,x8]

0x1001a5f10..0x1001a5f28  同模式
0x1001a678c..0x1001a679c  同模式
0x1001b656c..0x1001b657c  同模式
```

Markdown importer caller `0x1000092b8` 的直接边是：

```asm
0x1000092b8  bl 0x1000231c4
```

对 importer `0x1000231c4`、PDF `0x1000781c4` / `0x100078a44` / `0x100079f68`，以及四个 Writer reader 入口复核 `bl` 关系，未发现 PDF/Markdown → Writer reader 的直接 `bl`。

**未证实：** PDF 或 Markdown 经 closure / async task 间接进入 Writer。没有 closure function-pointer 写入到 Writer block 的证据，也没有运行时栈证据，故不能把“Data.write”或任何 PDF callback 误报为 Writer 使用。

### 仅表达已证实行为的伪代码

```swift
// Markdown importer，已证实至数据产物
let items: [EbookNavigationItem] = try JSONDecoder().decode(
    [EbookNavigationItem].self, from: headingsJSON)
output.aggregate.store(items, atByteOffset: 0x20)
try htmlData.write(to: outputURL.appendingPathComponent("document.html"))

// ReadOnlyPDFView update，第二 closure 不强行命名
let c = context.coordinator
c.dynamicClosure(offsetGlobal: 0x100b6dd80) = view.onLocationProvider
c.dynamicClosure(offsetGlobal: 0x100b6dd88) = view.secondTransferredClosure

// host forwarding，payload 起点由 metadata alignment 决定
let start = alignUp(0x18, ReadOnlyPDFView.metadata.alignmentMask)
tailcall_100079f68(host.word(at: 0x10), host + start)
```

### 本轮状态表

| 目标 | 状态 | 最强证据 |
|---|---|---|
| Markdown headings → `[EbookNavigationItem]` | 已证实 | `0x100023994..0x1000239d8`；fieldmd `0x100aa2164` |
| 条目与 `document.html`/heading id 的内部对应 | 已证实 | JS `0x1009a99a0`；write `0x100023b04..b44` |
| SwiftUI TOC List/ForEach/Button 消费 | 未证实 | 无类型/字段到 UI action 的连续边 |
| Markdown TOC 点击 fragment 跳转 | 未证实 | 无 `fragment` 输入/receiver 链 |
| WKWebView 异步 JS 调用存在 | 已证实 | `0x10009a238 -> 0x10097553c` |
| 该 WebKit 调用为 Markdown loader | 未证实；反有 EPUB coordinator 归属证据 | runtime 名 `0x1009aa710..0x1009aae50` |
| `document.html` 被 WKWebView 装载 | 未证实 | 无 file URL/HTML loader send 或数据边 |
| `0x100b6dd88` 是第二 transferred closure | 已证实 | `0x100078ec4..0x100078ef0` |
| `0x100b6dd88 == onMove` | 未证实 | 缺 field-offset vector / initializer binding |
| state-host inline payload 为 ReadOnlyPDFView | 已证实 | `0x1000c1dfc..0x1000c1e50` |
| host 自身类型、构造/写入者 | 未证实 | 未取得 alloc/init 上游链 |
| PDF background setter send | 已证实 | `0x100078f94..0x100078fa4`、selref `setBackgroundColor:` |
| background/nightMode settings 来源、PDF 边距来源 | 未证实 | 无 field→settings→参数链 |
| PDF/Markdown → Writer | 未证实 | 无 direct 或 closure data edge |

### 待验证项与下一步建议

1. **Markdown TOC：** 运行时在 decoded aggregate `+0x20` 的 consumer、SwiftUI `ForEach`/`Button` action 处采集 backtrace；只有捕获 `EbookNavigationItem.fragment` 被读出并交给 URL/JS，才能闭合点击链。
2. **Markdown load：** 在 `WKWebView` 的 `loadFileURL:allowingReadAccessToURL:`、`loadHTMLString:baseURL:`、`loadRequest:` 及 `callAsyncJavaScript` 下断点，记录 receiver class、URL/HTML、调用栈；重点区分 EPUB coordinator 与 Markdown reader。
3. **onMove：** 运行期读出 `ReadOnlyPDFView` metadata 的 field-offset vector，或找到 value initializer 的每 field store，再把 vector `#0x38` 严格映射到声明字段；完成前保留“第二 closure”名称。
4. **state host：** 捕获 host `swift_allocObject` 之后的 copy/init，先计算 `alignUp(0x18, mask)`，再记录 ReadOnlyPDFView payload 内各字段写入。
5. **背景/边距：** 在 `0x100078fa4` 的 `setBackgroundColor:` 前记录 `x2` 回溯到 view field；并针对 PDFView 的 display/scale/page-break/margin selector 设断点，获取 settings source。
6. **Writer：** 对四个 global reader 的 `dispatch_sync` block 采样调用栈；仅发现 Markdown/PDF 上游帧或 closure slot 写入边时，建立 Writer 关系。
