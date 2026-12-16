# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 11

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；VA=`0x100000000+fileoff`。本轮复核补证 1–10；地址均为 VA。结论严格分为“已证实”与“未证实”。

## 一、Markdown：`EbookNavigationItem` 字段已闭合；TOC SwiftUI 消费者与点击跳转仍未证实

### M11-1 `EbookNavigationItem` 的 nominal 类型、字段声明顺序和 Markdown JSON 键一致

**已证实。** `meta_all.json` 的 concrete metadata 记录：

```text
metadata 0x100ac518c
nominal descriptor 0x1009d763c
name EbookNavigationItem
field descriptor 0x100aa2164
fields: title, path, fragment, depth
```

descriptor `0x1009d763c` 的相对 name 指针（descriptor `+0x8`）解至字符串 `ReadOnly...` 之外的实际本类型名 `EbookNavigationItem`；字段表为上列四项。此前 importer 的 JSON decoder 入口为：

```asm
0x100023994  adrp x0, 0x100b6d000
0x100023998  add  x0, x0, #0x3c8
0x10002399c  adrp x1, 0x100979000
0x1000239a0  add  x1, x1, #0x5d8
0x1000239a4  bl   0x1000260c8
0x1000239ac  bl   0x100027f00
0x1000239d8  bl   Foundation.JSONDecoder.decode(...)
```

JS 生成对象的原文位于 `0x1009a99a0`：

```js
headings.push({title: title(token.tokens), path: 'document.html',
               fragment: id, depth: token.depth - 1});
```

中文解释：JSON 的四个键与该 Swift 类型反射字段逐项一致；再结合补证 10 已闭合的泛型 decoder metadata 参数，导入结果是 `[EbookNavigationItem]`，并在 `0x100023c44` 写入 aggregate `+0x20`：

```asm
0x100023c44  str x19, [x27, #0x20]
```

**字段偏移/物理布局未证实。** 本轮可确认声明字段名和顺序，未取得该 value-type 的 runtime field-offset vector 及每个字段字节偏移；不能将 `fragment` 擅自标为某个固定 `+imm`。

### M11-2 Markdown 标题 ID 生成与 `document.html` 物化仍为同一导入链；不等于 UI 点击链

**已证实。** JS 模板生成 `jingye-heading-N` 并限制 headings 数量：

```js
const id = 'jingye-heading-' + headingIndex++;
if (headings.length < 6000) headings.push(... fragment: id ...);
return '<h' + token.depth + ' id="' + id + '">' + ...
```

而 importer 写出文件名的指令位于：

```asm
0x100023b04..0x100023b20  构造 ASCII "document.html"
0x100023b30               Foundation.URL.appendingPathComponent
0x100023b44               Foundation.Data.write(to:options:)
```

中文解释：每个标题项的 `path=document.html` 和 HTML 的实际落盘文件名一致；每个 `fragment` 是此 HTML 中 `<hN id=...>` 的值。这只闭合“导入产物内部引用关系”。

**未证实：** `[EbookNavigationItem]` 被 `List`、`ForEach`、Menu、sheet 或其他 SwiftUI TOC 控件读取；也未证实点击将 `path+fragment` 交给 reader。对完整 `__text`、字符串和已定位 importer/caller 的反查，没有获得 `EbookNavigationItem` metadata/field accessor → SwiftUI action closure → URL 或 JavaScript 的连续指令链。

### M11-3 `fragment` 滚动脚本存在，但不能归因给 Markdown TOC 点击

**已证实。** cstring 中有两个片段解析 JS：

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

中文解释：二进制确实携带按 fragment 查 DOM 并计算/滚动位置的脚本。

**未证实：** 以上脚本的 receiver 是 Markdown `document.html`；未证实它的 `targetFragment/fragment` 输入来自 `EbookNavigationItem.fragment`；未证实任何 Markdown TOC 点击调用它。静态字符串共存不是调用关系。

## 二、Markdown 的 WebKit 装载：selector inventory 与 PDF representable 对照；Markdown loader 未闭合

### M11-4 本体只保留两项已知 WebKit loader selector；均未恢复静态 send site

**已证实。** `__objc_selrefs` 读取结果：

```text
0x100b64720 -> 0x100ab73a6 "loadFileURL:allowingReadAccessToURL:"
0x100b64a28 -> 0x100ab73cb "loadHTMLString:baseURL:"
```

并且本体 methname/selref 搜索结果：

```text
loadRequest:                 未命中
loadFileRequest:             未命中
WKWebView                    未作为可定位类/字符串命中
initWithFrame:configuration: 未命中
```

补证 10 已对 `0x100b64720`、`0x100b64a28` 做 `r2 axt` 和 `__text` 的 ADRP+LDR→`objc_msgSend` 模式复核，未得到把上述 slot 装入 `x1` 的静态 send。故：**只能证明 selector 进入二进制的 selector 表，不能证明 app 调用了它们，更不能证明用于 Markdown。**

### M11-5 PDF `UIViewRepresentable` 路径实际证明的是 PDFKit/ObjC view 更新，不能移作 WKWebView 证据

**已证实。** `ReadOnlyPDFView` 的 update 路径从 SwiftUI context 取 coordinator：

```asm
0x100078e74..0x100078e78  bl SwiftUI.UIViewRepresentableContext.coordinator...vg
0x100078e7c               ldur x21,[x29,#-0xa8]
```

接着更新 coordinator 内两个 closure pair（详见第三节）。该函数也存在普通 ObjC 发送，例如：

```asm
0x100078f94  adrp x8, 0x100b64000
0x100078f98  ldr  x1, [x8,#0x6d8]
0x100078f9c  ldur x0, [x29,#-0xb0]
0x100078fa0  mov  x2,x27
0x100078fa4  bl   objc_msgSend
```

中文解释：这证明 PDF 的 representable update 过程确实可向其 UIKit/PDFKit receiver 发 ObjC 消息。但本段 selector slot `0x100b646d8` 解出的原文是 `setBackgroundColor:`，不是 WebKit loader：

```text
0x100b646d8 -> 0x100ab876e "setBackgroundColor:"
```

所以这是一条反向排除证据：**已定位的 PDF ObjC send 不能被误报为 Markdown 的 WKWebView 装载。**

### M11-6 Markdown `document.html` 实际如何进入 WebView：未证实

已证实的最远端仍是 `0x100023b44` 的 `Data.write(to:options:)` 和 M11-4 的两个无 send-site loader selector。没有恢复到：`WKWebView.alloc`、`initWithFrame:configuration:`、`loadFileURL:`、`loadHTMLString:`、`loadFileRequest:`、`loadRequest:`，或经 Swift dispatch/closure 传递的等价调用链。

因此，下面命题全部**未证实**：

1. `document.html` 由 `WKWebView` 加载；
2. 加载 API 为 `loadFileURL:allowingReadAccessToURL:` 或 `loadHTMLString:baseURL:`；
3. 存在 Markdown 专属 WK coordinator；
4. reader 通过私有 selector 或 `evaluateJavaScript:` 装载/跳转 Markdown。

运行期对 `objc_msgSend` 设 selector 条件断点，并记录 receiver 类、两个 URL 参数或 HTML/base URL，才是闭合本题的必要证据。

## 三、PDF：`ReadOnlyPDFView` closure 装配、pair 命名与 state-host 类型

### P11-1 `ReadOnlyPDFView` 具名类型与字段声明表已复核

**已证实。** metadata / descriptor：

```text
metadata       0x100ac5244
descriptor     0x1009d7e34
fielddesc      0x100aa2d14
name           ReadOnlyPDFView
fields (声明顺序):
0 document
1 viewportSize
2 location
3 navigationID
4 searchTarget
5 onLocationProvider
6 background
7 nightMode
8 onToggleControls
9 onReady
10 onEndAttempt
11 onMove
```

descriptor `0x1009d7e34` 的 `+0x8` relative name pointer 实解为 `ReadOnlyPDFView`；这使该 12 项为具名类型自身字段表，而非旁邻结构。

### P11-2 `onLocationProvider` 从 representable value 装入 coordinator、且在页变通知 closure 被调用：已闭合

**已证实。** update 函数中，`x25` 为 `ReadOnlyPDFView` field-offset vector 基址，`x27` 为该 value 的地址；源 closure pair 取自 vector `#0x30` 所给偏移：

```asm
0x100078e80  ldrsw x8,[x25,#0x30]
0x100078e84  add   x8,x27,x8
0x100078e88  ldp   x9,x0,[x8]             ; source function/context
0x100078e8c  adrp  x8,0x100b6d000
0x100078e90  ldr   x8,[x8,#0xd80]         ; [0x100b6dd80]
0x100078e94  add   x8,x21,x8
0x100078e98  ldp   x19,x28,[x8]           ; old destination pair
0x100078e9c  stp   x9,x0,[x8]             ; install new pair
```

该 vector 项是第 5 个 storage field 的绑定（补证 10 已按 Swift field-offset vector header 计数复核），与 P11-1 的 `onLocationProvider` 对应。因此 coordinator 字段偏移全局 `0x100b6dd80` 是 **`onLocationProvider`**。

通知 closure `0x100078a44` 路径对同一 destination 作 optional closure 调用：

```asm
0x100078b30  adrp x8,0x100b6d000
0x100078b34  ldr  x8,[x8,#0xd80]          ; [0x100b6dd80]
0x100078b38  add  x8,x19,x8
0x100078b3c  ldr  x21,[x8]                ; function
0x100078b40  cbz  x21,0x100078b60
0x100078b44  ldr  x20,[x8,#8]             ; context
0x100078b48  mov  x0,x20
0x100078b4c  bl   swift_retain
0x100078b50  blr  x21
```

中文解释：update 将 value 回调存入 coordinator；页变处理读取函数指针，非空即以 context 作为 x0 调用。这就是 `onLocationProvider` 的装配与消费链。

### P11-3 `0x100b6dd88` 接收第二个 closure pair；命名为 `onMove` 仍未证实

**已证实。** 紧随 P11-2 的第二次 coordinator 取得和 pair 置换：

```asm
0x100078eb4  ... UIViewRepresentableContext.coordinator...vg
0x100078ec0  ldur  x21,[x29,#-0xa8]
0x100078ec4  ldrsw x8,[x25,#0x38]
0x100078ec8  add   x8,x27,x8
0x100078ecc  ldp   x9,x0,[x8]             ; source pair
0x100078ed0  adrp  x8,0x100b6d000
0x100078ed4  ldr   x8,[x8,#0xd88]         ; [0x100b6dd88]
0x100078ed8  add   x8,x21,x8
0x100078edc  ldp   x19,x28,[x8]
0x100078ee0  stp   x9,x0,[x8]             ; destination pair
```

中文解释：`0x100b6dd88` 毫无歧义地是 coordinator 中第二个被 `ReadOnlyPDFView` value 回调覆盖的 closure-pair 字段。

**未证实其源码名字为 `onMove`。** 虽然 P11-1 descriptor 的最后一个回调字段是 `onMove`，且 `#0x38` 紧随已确认的 `#0x30` source vector 项，当前没有完整 runtime field-offset vector / initializer 映射，将 `#0x38` 与声明序列最后字段一一绑定。故本轮不得把“相邻第二 pair”升格为 `onMove` 事实。结论维持：

```text
0x100b6dd88 = 第二个由 ReadOnlyPDFView update 装入 coordinator 的 closure pair（已证实）
0x100b6dd88 = onMove（未证实；此前仅高置信布局推断）
```

### P11-4 state-host accessor 的 concrete 类型现已闭合为 `ReadOnlyPDFView`

**已证实。** 补证 10 所称 accessor thunk `0x1000b66e8` 不是未知类型：它将 nominal descriptor `0x1009d7e34` 作为 x2 传给 singleton metadata helper：

```asm
0x1000b66e8  adrp x1,0x100b6f000
0x1000b66ec  add  x1,x1,#0xaf0
0x1000b66f0  adrp x2,0x1009d7000
0x1000b66f4  add  x2,x2,#0xe34          ; x2 = 0x1009d7e34
0x1000b66f8  b    0x10002aad8

0x10002aad8  mov x8,x0
0x10002aadc  ldr x0,[x1]
0x10002aae0  cbz x0,0x10002aaec
...
0x10002aaf4  mov x0,x8
0x10002aaf8  mov x1,x2
0x10002aafc  bl  swift_getSingletonMetadata
```

P11-1 已将 `0x1009d7e34` 解为 `ReadOnlyPDFView` descriptor。因此：**`0x1000b66e8` 是 `ReadOnlyPDFView` metadata accessor。** 补证 10 的“concrete host/payload 类型未闭合”应修正为：其中被 accessor 查询、并以其 alignment/layout 计算的内嵌 payload 类型已闭合为 `ReadOnlyPDFView`。

### P11-5 `0x1000c1dfc` host 的 payload ABI 与析构证据；host 自身 nominal 类型未证实

**已证实。** `0x1000c1dfc` 以 `ReadOnlyPDFView` accessor 和 continuation `0x100079f68` 建立转发：

```asm
0x1000c1dfc  adrp x0,0x1000b6000
0x1000c1e00  add  x0,x0,#0x6e8           ; accessor 0x1000b66e8
0x1000c1e04  adrp x1,0x100079000
0x1000c1e08  add  x1,x1,#0xf68           ; continuation 0x100079f68
...
0x1000c1e24  mov x0,#0
0x1000c1e28  blr x8                       ; metadata(ReadOnlyPDFView)
0x1000c1e2c  ldur x8,[x0,#-8]
0x1000c1e30  ldrb w8,[x8,#0x50]           ; alignment mask
0x1000c1e34  add  x9,x8,#0x18
0x1000c1e38  bic  x8,x9,x8                ; alignUp(0x18, mask)
0x1000c1e3c  ldr  x0,[x20,#0x10]
0x1000c1e40  add  x1,x20,x8               ; inline ReadOnlyPDFView payload
0x1000c1e44  ldr  x2,[sp,#8]
0x1000c1e50  br   x2
```

中文解释：host `x20` 的 `+0x10` 被作为 x0；其 `+alignUp(0x18, ReadOnlyPDFView.alignmentMask)` 是内嵌 `ReadOnlyPDFView` value，并作为 x1 传给 `0x100079f68`。这比补证 10 的“某 payload”更强：payload 的 concrete 类型已知。

析构函数 `0x1000c1c84..df8` 也按同一 accessor 计算 `x27=x20+alignUp(0x18,mask)`，再逐个释放 value fields：

```asm
0x1000c1ca4  bl 0x1000b66e8
0x1000c1cb0  ldrb w24,[x8,#0x50]
0x1000c1cb4  add  x9,x24,#0x18
0x1000c1cb8  bic  x25,x9,x24
0x1000c1cc8  add  x27,x20,x25
...
0x1000c1d7c..0x1000c1dd0  通过 ReadOnlyPDFView field-offset vector，释放多个 payload field
0x1000c1df8  b swift_deallocObject
```

**未证实：** `x20` host 自身的 nominal type 名称、构造/初始化点，以及固定 `host+0x18/+0x48/+0x50/+0x58` 的业务字段名。原因是 `+0x18` 后是按 `ReadOnlyPDFView` alignment 计算的 inline payload 起点，而不是可跨 ABI 固定解释的普通字段起点；题列的 `+0x48/+0x50/+0x58` 若未先计算 runtime payload offset，不能无条件归入 host header。

### P11-6 `ReadOnlyPDFView` representable 装配结论

**已证实。** `ReadOnlyPDFView` 实现 `UIViewRepresentable` 路径；update 调用 SwiftUI 的 `UIViewRepresentableContext.coordinator` getter（`0x100078e74..e7c`、`0x100078eb4..ec0`），再把至少两个 value closure pair 放入 coordinator（P11-2、P11-3）。

**未证实：** 每个 closure 的源码捕获体、`onMove` 的具体 callback body，以及 closure pair 由哪个上层 SwiftUI view 创建。本轮仅能可靠写出：

```swift
// 已证实到 ABI/存储层
let coordinator = context.coordinator
coordinator.<field at dynamic offset 0x100b6dd80> = view.onLocationProvider
coordinator.<field at dynamic offset 0x100b6dd88> = view.<second callback> // 名称未证实
```

不能补写为 `coordinator.onMove = view.onMove`，除非先导出 `#0x38` source offset 的 field binding。

## 四、PDF/Markdown 进度、Writer 与本轮闭合表

### W11-1 Writer global 读取者与 PDF/Markdown 之间仍没有直接调用边

**已证实。** Writer global `0x100bd8cf8` 的已定位读取者仍为：

```text
0x100151f5c..6c
0x1001a5f10..20
0x1001a678c..9c
0x1001b656c..7c
```

各段读取 global 后，以 `offset(0x100b733d8)` 取 queue 并流入 `dispatch_sync`（补证 9–10 已核验）。本轮再次对 Markdown importer `0x1000231c4` / caller `0x1000092b8` 和 PDF `0x100078xxx` / `0x100079xxx`、以及上述 Writer 入口地址做 `bl`/xref 复核：未获得 PDF 或 Markdown 到这四入口的直接 `bl`，也未得到将入口写进 closure function slot 的数据边。

**结论：** PDF/Markdown → Writer enqueue 或同步写入路径仍**未证实**。Markdown import 自身 `JSONEncoder` + `Data.write` 的事实，不能替代此调用关系；PDF coordinator closure 的存在也不能替代此调用关系。

### 仅表达已证实行为的伪代码

```swift
// Markdown importer：0x100023994..0x1000239d8，0x100023c44
let headings: [EbookNavigationItem] = try JSONDecoder().decode(
    [EbookNavigationItem].self, from: headingsJSON)
aggregate.store(headings, atByteOffset: 0x20)

// PDF representable update：0x100078e74..0x100078ef4
let c = context.coordinator
c.dynamicClosure(offsetGlobal: 0x100b6dd80) = view.onLocationProvider
c.dynamicClosure(offsetGlobal: 0x100b6dd88) = view.secondTransferredClosure

// PDF 页变 closure：0x100078b30..0x100078b50
if let f = c.dynamicClosure(offsetGlobal: 0x100b6dd80) { f() }

// state-host forwarding：0x1000c1dfc..0x1000c1e50
let payloadMeta = ReadOnlyPDFView.metadata
let payload = host + alignUp(0x18, payloadMeta.alignmentMask)
tailcall_100079f68(host.wordAt(0x10), payload)
```

### 本轮闭合表

| 目标 | 状态 | 最强依据 |
|---|---|---|
| `EbookNavigationItem` 名称与字段声明 | 已证实 | metadata `0x100ac518c`；descriptor `0x1009d763c`；fielddesc `0x100aa2164` |
| Markdown headings 为 `[EbookNavigationItem]` 并存 aggregate `+0x20` | 已证实 | `0x100023994..9d8`、`0x100023c44` |
| Markdown TOC 的 List/ForEach/点击 action | 未证实 | 无类型/字段→SwiftUI action 连续链 |
| 点击后 fragment 跳转 | 未证实 | JS 存在于 `0x1009ab9b0`/`0x1009af850`，无输入/receiver 链 |
| `document.html` 被 WKWebView 实际装载 | 未证实 | loader selector 仅 selref，无 send site |
| `ReadOnlyPDFView` 类型/字段声明 | 已证实 | descriptor `0x1009d7e34`、metadata `0x100ac5244` |
| `0x100b6dd80 = onLocationProvider` | 已证实 | `0x100078e80..e9c`；`0x100078b30..b50` |
| `0x100b6dd88` 是第二 transferred closure | 已证实 | `0x100078ec4..ee0` |
| `0x100b6dd88 = onMove` | 未证实 | 缺 `#0x38` 至 field declaration 的完整 binding |
| `0x1000b66e8` metadata 类型 | 已证实为 `ReadOnlyPDFView` | `0x1000b66f0..f8`→descriptor `0x1009d7e34` |
| `0x1000c1dfc` inline payload | 已证实为 `ReadOnlyPDFView` | `0x1000c1dfc..e50` |
| state host 自身类型/构造者/题列固定偏移写入者 | 未证实 | 无 allocation/init 写入链；payload 起点受 alignment 影响 |
| PDF/MD 到 Writer global 的调用 | 未证实 | 无 direct/closure data edge |

### 待验证项与下一步建议

1. **Markdown TOC：** 对 `EbookNavigationItem` 的 concrete metadata、field accessors 或 decoded import-record consumer 做运行期 backtrace；捕获 SwiftUI `ForEach`/button action 后，追至 `fragment` 参数。
2. **WebKit：** 对 `objc_msgSend` 按 selector `loadFileURL:allowingReadAccessToURL:`、`loadHTMLString:baseURL:`、`evaluateJavaScript:completionHandler:` 下条件断点；记录 receiver 类和 URL/HTML 参数。静态无 send-site 时，这是必要补证。
3. **onMove：** 导出 `ReadOnlyPDFView` runtime field-offset vector 实值，或在 `0x100078ec4` 处记录 `x25+0x38` 解出的 source 地址，再和 value initializer/store 对照；完成前保持未证实。
4. **state host：** 在 `swift_allocObject` 后追踪对象 metadata 与 `ReadOnlyPDFView` inline copy/init；先求实际 `alignUp(0x18, mask)`，再审计 payload 内相对偏移，禁止把 host 固定 `+0x48/+0x50/+0x58` 直接当字段。
5. **Writer：** 对四个 `dispatch_sync` block 做调用栈采样；只在获得 PDF/MD 上游栈帧或 closure function-pointer 写入边后，才建立 Writer 关系。
