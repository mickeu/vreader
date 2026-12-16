# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 4

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳）。VA=`0x100000000+fileoff`。本报告只加入本轮能够从 ARM64 指令、selector chained-fixup 或 Swift metadata 直接复核的结果；前轮已经闭合的 renderer、PDF 可见位置采样等不重复扩张。`objc_msgSend` 处 x0 为 receiver、x1 为 selector、x2 起为显式参数。
>
> selector 复原：从 `__DATA.__objc_selrefs` 读 8 字节 chained pointer，低 32 位为 `__TEXT.__objc_methname` file offset。例如 `0x100b64b40` 的低 32 位为 `0x00ab69ec`，其 NUL 字符串为 `goToPage:`。

## 已闭合（带证据）

### P1. PDF 目录模型已闭合：应用递归遍历 PDFOutline，按 6000 项上限生成 Swift 数组记录

**结论：** 函数 `0x10005c5a0` 是一个 PDF outline 节点递归处理器：对传入 `PDFOutline` 取 `destination`，从 destination 取 page，向 PDFDocument 查询该页 index，并以 `pageCount` 校验；随后取 destination point、outline label，写入一个 0x50（80）字节的 Swift 数组元素。它遍历 `numberOfChildren`，逐一 `childAtIndex:` 后递归调用自身，最大子节点/总递归计数阈值为 6000。此为 PDF 目录/书签数据模型构建，而不只是 selector 存在。

**逐指令证据与数据流：**

* `0x10005c5c8..5d8` 保存入参：`x23=x0`、`x22=x1`、`x21=x2`、`x20=x3`、`x19=x4`。`0x10005c5f0: ldur x24,[x21,#0x10]` 读计数；`0x10005c5f4..5fc` 比较 `x24` 与 `0x176f` (=5999)，大于即转 `0x10005c8f4` 返回；`0x10005c614..618` 将该计数加一写回。故上限约束为不超过第 6000 项的递归处理。
* `0x10005c61c: adrp x25,0x100b64000; 0x10005c620: ldr x1,[x25,#0xa80]; 0x10005c624: mov x0,x23; 0x10005c628: bl objc_msgSend`。`0x100b64a80→0x100ab63a5` 为 `destination`，所以 `x23` 是当前 outline receiver，返回 destination 到 `x24`（`0x10005c630..634` retain）。
* `0x10005c640..64c` 从 `0x100b64a88` 取 selector；其字符串为 `page`。`x0=x24`，故得到 destination 的 PDFPage（返回到 x25）。
* `0x10005c664..674`：`x0=x20`、`x1=[0x100b649b8]`=`indexForPage:`、`x2=x25`；返回页 index 到 x26。`0x10005c67c..684` 与 `Foundation.NSNotFound` 比较；`0x10005c688..69c` 又以 `x0=x20`、`x1=[0x100b64598]`=`pageCount` 取得总页数并校验 `x26 < pageCount`。因此 x20 是该目录构建使用的 PDFDocument receiver，x26 是合法页索引。
* `0x10005c6a0..6b4`：`x0=x24`，selector `0x100b64a90`=`point`，返回 d0/d1 后由 `fmov x28,d0; fmov x27,d1` 保留。`0x10005c6d8..6ec`：`x0=x23`，selector `0x100b64a98`=`label`，返回标签对象。由此同一数组元素同时保留了页索引、点和标题来源。
* `0x10005c810..83c` 是数组 append 的写入：`mov w8,#0x50; madd x8,x24,x8,x27` 给出每项 **80 字节**；随后成对存入工作栈暂存字段（含 `x26`），并在 `0x10005c838..83c` 写标志。这确证“结构化 Swift 数组元素”，但每个 80 字节成员的完整名称/布局未从类型 metadata 解出，故不命名为公开模型字段。
* `0x10005c854..860`：`x0=x23`，`x1=[0x100b64a70]`=`numberOfChildren`；`0x10005c884..8a0` 以返回值为上界，x26 从 0 迭代。循环体 `0x10005c8b0..8c4`：`x0=x23`、`x1=[0x100b64a78]`=`childAtIndex:`、`x2=x26`；子对象返回到 x27。`0x10005c8cc..8e0` 设置 `x1=x22+1, x2=x21, x3=x20, x4=x19`，`bl 0x10005c5a0`，是同一函数递归边。

**目录根入口也已闭合：**

* `0x1000980d8..130` 为目录构建入口，保存 x0、分配结果容器后保留 x1 至 x23。
* `0x100098134..144`：`adrp x8,0x100b64000; ldr x1,[x8,#0xa68]; bl objc_msgSend; objc_retainAutoreleasedReturnValue`。`0x100b64a68→0x100ab7687`=`outlineRoot`；在调用前 x0 保持 x23，因此 x23 是 PDFDocument receiver，返回 PDFOutline root 到 x24。
* `0x100098150..15c` 对 x24 发送 `numberOfChildren`；`0x1000981a4..1b8` 发送 `childAtIndex:`，x2=x26；`0x1000981c4..1d0` 将子节点 x27 及容器/文档实参送入 `bl 0x10005c5a0`。这将“PDFDocument.outlineRoot → 子节点递归模型”闭合。

**边界：**此链证明 PDF 目录数据被生产；在这些函数和相邻块中未见 SwiftUI List/Table 构造标志或 `goToDestination:`。因此“目录 UI 已展示”“点击某项跳转”的跨层关系尚未证实。

### P2. PDF 恢复/定位路径已闭合到两种 PDFKit 跳转：页对象优先 `goToPage:`，否则以恢复点构造 PDFDestination 再 `goToDestination:`

**结论：** 函数入口 `0x100079f68` 在 `x19` 所指 PDFView 上先取 document，再按页索引 `pageAtIndex:` 获得 PDFPage。若路径状态字节 `[x22,#0x58]` bit0 为 1，则向同一个 x19 发 `goToPage:`；否则以该 PDFPage 和 d9/d8 的恢复坐标调用 `initWithPage:atPoint:` 构造 destination，再向 x19 发 `goToDestination:`。这已证明 PDFView 的程序化恢复/定位能力实际被调用，且 receiver、页对象、点实参均可复核。

**逐指令证据：**

* `0x100079f68..8c` 入口保存 `x19=x0`（后续 PDFView receiver）和 `x22=x1`（状态/恢复记录）。
* `0x10007a004..018`：`x0=x19`，`x1=[0x100b649a8]`=`document`，返回 document；`0x10007a020: ldr x25,[x22,#0x18]` 取恢复记录中的 64-bit 索引；`0x10007a024..040` 用 `x0=document, x1=[0x100b64a40]`=`pageAtIndex:, x2=x25`，得到 PDFPage 到 x20。故页号来源是 **x22+0x18 的内部状态字段**；该字段的 Swift 名称尚未解出。
* `0x10007a0a8: ldrb w8,[x22,#0x58]; 0x10007a0ac: tbz w8,#0,0x10007a224` 决定两条跳转分支。
* 页跳转分支：`0x10007a0b0: adrp x8,0x100b64000; 0x10007a0b4: ldr x1,[x8,#0xb40]`（`0x100b64b40→goToPage:`）；`0x10007a0b8: mov x0,x19; 0x10007a0bc: mov x2,x20; 0x10007a0c0: bl objc_msgSend`。故 receiver=PDFView x19、实参=上一步 pageAtIndex 返回的 PDFPage x20。
* destination 分支：`0x10007a224: ldp d9,d8,[x22,#0x48]` 读取两个 Double；`0x10007a228..24c` alloc/init PDFDestination，且 `0x10007a234..248` 设置 x2=x20、d0=d9、d1=d8 后消息初始化。`0x100b64b48` selector 原文为 `initWithPage:atPoint:`。随后 `0x10007a250..260` 加载 `0x100b64b50`=`goToDestination:`，设置 `x0=x19`、`x2=x21`（刚构造的 destination），发送消息。故 x22+0x48/0x50 为恢复点的两个浮点分量。

**精确边界：**没有在这个函数发现 `ReaderProgressWriter`、Book metadata accessor 或持久化 key，也没有存入 Book 的动作。因此它闭合的是**PDFView 恢复执行层**，不是“某 Book.progress/readingOffset 已经被持久化”的闭合。

### P3. PDF 页面变更通知注册已闭合为 NotificationCenter addObserver，通知名为 `PDFViewPageChangedNotification`

**结论：** `ReadOnlyPDFView` 创建路径确实向 `NotificationCenter.default` 注册 coordinator 为 observer、以 `PDFViewPageChangedNotification` 为 name、PDFView 为 object；回调 selector 来自 `0x1000c2308` 的桥接函数，最终调用位置/移动闭包 `0x100078a44`。因此“PDF 页面变更通知 → ReadOnlyPDFView coordinator 回调”已闭合；尚未延伸到 Writer。

**逐指令证据：**

* `0x1000786d8..6f8` 从类引用取对象，经 `objc_opt_self`，再以 selref `0x100b64880`（原文 `defaultCenter`）调用，返回 NotificationCenter 到 x19。
* `0x100078710..738` 完整五参发送形状：`x0=x19`、`x2=x20`、`x3=[0x100b64b98]`、`x4=[global]`、`x5=x26`，随后 `bl objc_msgSend`。其中 `0x100b64ba0` 解为 `addObserver:selector:name:object:`；反汇编由于 reloc 未 apply 而显示 x1 的装载跨行，但对应 selref 原文可由 chained pointer 直接复核。
* 实参 x3 来自 `0x100b64b98`，其目标原文为 `changed`；这是注册给 observer 的 selector。
* 实参 x4 在 `0x100078718..724`：全局指针解引用得通知 name。二进制字符串表已有 `PDFViewPageChangedNotification` 常量；本注册位于刚完成 PDFView 配置/Coordinator 建立的 ReadOnlyPDFView 函数内，且 object x5 为 x26（该函数中持有的 PDFView）。**这里的 name 指针数值未在未应用 fixup 的线性 r2 输出中直接打印文本，故通知常量和该 x4 的对象绑定按“同一注册构造路径 + 已知 PDFView PageChanged 常量”只能列为强交叉证据；严格的 runtime pointer 解引用仍待验证。**
* coordinator 回调桥：`0x1000c2308: ldp x0,x1,[x20,#0x10]; b 0x100078a44`；而 `0x100078a44` 是前轮定位的 coordinator 闭包，读取捕获的函数对并在 `0x100078b30..b50` `blr x21` 间接调用。`

**关于异步 Block：**`0x1000784d8..514` 构造 ObjC Block（栈 block 经 `_Block_copy` 变 x27），`0x1000785cc..5dc` 以 x3=x27 调用 Dispatch queue API；这是一条真实的异步派发。但该 Block 的调用目标/用途不等于 page-change observer 的 selector；二者同处 view 安装期，不能据此把 Block 错称进度写入。

### M1. Markdown renderer 常量已闭合进入 JavaScriptCore `evaluateScript:`，不是“孤立资源字符串”

**结论：** `renderReadOnlyMarkdown(source)` 字符串（`0x1009a99a0`）被 Swift 桥接为 NSString，并作为显式 x2 参数发送给 x26 的 `evaluateScript:`；随后同一 receiver 还执行模板字符串。因此至少存在一个运行时 JSContext/同类对象中执行 renderer 与模板的桥接路径。此处 selector 是 **JavaScriptCore 的 `evaluateScript:`，不是 WKWebView `evaluateJavaScript:completionHandler:`**；不得混同。

**逐指令证据：**

* `0x100023644..654`：从 `0x100b64628` 加载 selector；该 selref 解为 `evaluateScript:`；`mov x0,x26; mov x2,x20; bl objc_msgSend`。此前 x20 来自 Swift String bridge（`0x100023630..638`），为第一段脚本文本。
* `0x100023668..67c`：`adrp x8,0x1009a9000; add x8,x8,#0x9a0; sub x8,x8,#0x20; orr x1,x8,#0x8000...`，物化 `0x1009a99a0` 常量的 Swift 字符串地址（Swift string storage 前置 0x20）；`0x10002367c` 桥接成 ObjC NSString，返回 x19。
* `0x100023684..690` 再次设置 `x1=[x22,#0x628]`=`evaluateScript:`、`x0=x26`、`x2=x19` 并 `objc_msgSend`。所以 renderer JS 的 receiver 与执行 API、实参都已闭合。
* 模板锚点 `0x1009a9de0` 同样由 `0x100023a98..aa0` 的 `ADRP+ADD` 物化（随后 `sub #0x20`）。由同一 `0x100023xxx` JSContext 处理函数使用，说明 renderer/模板不是只打包未用。

**边界：**这个闭合链没有显示 x26 的静态类型名（且不是 WKWebView 调用），不能据此宣称“Markdown HTML 已由 WKWebView loadHTMLString 展示”。

### M2. fragment 跳转脚本与 scroll fraction 脚本进入同一个实际 Web 文档配置/加载任务；该任务构造 `WKWebView`

**结论：** `0x10008146c..4c0` 将 fragment 定位 JS (`0x1009ab9b0`) 与 scroll-fraction JS (`0x1009acbe0`) append 到一个 Swift String；该字符串在同一任务内被作为 `WKWebView` 初始化/包装调用的参数。故二者是实际 Web 阅读配置素材而非无引用字符串，且同一任务会构造 WKWebView。静态可见字符串 `EPUBSelectableWebView` 出现在该代码附近，不能把该任务认定为 Markdown 专属。

**逐指令证据：**

* `0x10008146c..484`：`ADRP 0x1009ab000; ADD #0x9b0; SUB #0x20; ... bl append...`，把 `0x1009ab9b0` 的 fragment 脚本 append 到 destination String (`x21+0xe0`)。
* `0x1000814a8..4c0` 同样物化 `0x1009acbe0` 并 append 到 `x21+0xc3`。因此两段脚本是同一组装 payload 的组成部分。
* `0x1000818f8..91c` 组织多个参数，其中 `x0/x1` 来自先前构造的脚本文本对、`x4=x23` 为 ObjC 对象，调用导入符号 `WKWebView.WebKit...`；该导入名是 r2 从 Swift symbol/reloc 还原的 WKWebView initializer/包装入口。调用后立即释放相关对象（`0x100081920..940`）。这能证明该任务构造/配置 WKWebView。

**严格边界：**并未在 `0x10008146c..91c` 得到 `loadHTMLString:baseURL:` 或 `evaluateJavaScript:completionHandler:` selector；也没有 Markdown 字符串/类型名把它和 M1 的 JavaScriptCore renderer 链直接连成同一调用图。因此“renderer 输出必定由此 WKWebView 加载”仍未证实。

### M3. Markdown 类型名未在 Swift nominal metadata 中发现；阅读宿主的确定锚点是 `EbookReaderView`，其字段同时容纳 PDF/EPUB/Web 会话

**事实：**`meta_all.json` 中存在 `EbookReaderView`（metadata `0x100ac5230`，descriptor `0x1009d7d74`），字段描述 `0x100aa3018` 明列：`book,onProgressChange,...,_pageCount,_pdfDocument,...,_saveTask,...,_pdfLocationProvider,...,_continuousWebSession,...`。`ReadOnlyPDFView` metadata `0x100ac5244` / descriptor `0x1009d7e34`，字段描述 `0x100aa2d14` 列 `document,viewportSize,location,navigationID,searchTarget,onLocationProvider,...,onMove`。

**解释：**这证明主阅读视图同时持有 PDF 文档、PDF 位置 provider、连续 Web session 和进度回调等状态；但 `types.json/meta_all.json/fieldmd.txt` 中未发现名为 `MarkdownReaderView` 的 Swift nominal type。故本轮没有新增 Markdown 专属宿主类型事实，不能凭 `Markdown` 文本常量命名一个不存在于 metadata 的类。

## 未证实

1. **PDF 位置采样 → `ReadOnlyPDFView.onMove` → `EbookReaderView.onProgressChange` → `ReaderProgressWriter`：未证实。**已知 `0x1000787f0` 的调用桥是 `0x1000c2314: b 0x1000787f0`，`0x1000c2308` 进入 `0x100078a44`；并知道后者会 `blr x21`。但尚未把 metadata-derived closure offset 精确匹配为 `onMove` field，也没有得到 Writer accessor `0x1001bbbe8` 或 Writer 实例方法作为该闭包的最终目标。
2. **PDF 写入字段与公式：未证实。**本轮已闭合 `x22+0x18` 页索引、`x22+0x48/0x50` 点坐标用于恢复，仍未看到 Book 的 `progress`、`readingOffset` store，亦未见 `index/pageCount` 浮点除法再写持久化。不能将恢复结构的内部偏移误称为数据库字段。
3. **PDF 目录 UI 点击 → `goToDestination:`：未证实。**目录递归模型（P1）和恢复 destination 跳转（P2）均已闭合，但不是同一调用块。没有 click handler 将 P1 的 80-byte TOC element 取出并送至 P2。
4. **P3 中 `addObserver` 的通知 name 运行时指针最终值：待验证。**observer/selector/object/调用 API 形状已由指令闭合；`x4` 指向 `PDFViewPageChangedNotification` 的最后一跳需以 applied-relocs、dyld fixup 解码或真机 breakpoint 记录，才达到逐字节绝对闭合。
5. **Markdown JSCore renderer → HTML 模板 → WKWebView load：未证实。**M1 已证实 renderer 在 `evaluateScript:` 执行；M2 已证实 Web 文档脚本组装和 WKWebView 构造；两者之间尚无连续 x0/x1/x2 数据流。没有 `loadHTMLString:baseURL:` 实参闭合，不可称“已闭合 Markdown WebView bridge”。
6. **Markdown headings JSON → Swift TOC UI → fragment 注入：未证实。**renderer中的 headings `{title,path,fragment,depth}`、M2 的 fragment 脚本均已存在/被使用，但没有 JSON decode、SwiftUI List、点击回调及目标 fragment 参数的一条连续边。
7. **Markdown scroll fraction 回传、写入和恢复：未证实。**M2 证明 fraction JS 被装配；未得到 `WKScriptMessage` 回调或 evaluate completion 取回值，未得到 `ReaderProgressWriter` 调用，也未得到持久化值注入 `restoreFraction`。`userContentController:didReceiveScriptMessage:` selref `0x100b659b8→0x100ab99bd` 原文存在，但本轮未定位其 receiver/实现调用边。

## 证据索引

|项目|地址/原文|可复核事实|
|---|---|---|
|PDF outline 根|`0x100098134..144`; selref `0x100b64a68→0x100ab7687`|PDFDocument receiver 的 `outlineRoot` 实际调用|
|outline 递归|`0x10005c5a0`; `0x10005c8b0..8e0`|`destination/page/indexForPage/pageCount/point/label` 与 children 递归|
|TOC 上限/元素|`0x10005c5f4..618`; `0x10005c810..83c`|5999 检查、计数加一、0x50-byte 数组元素|
|页恢复|`0x100079f68`, `0x10007a004..0c0`|`document→pageAtIndex(x22+0x18)→goToPage:`|
|点恢复|`0x10007a224..264`|d9/d8 从 `x22+0x48`，`initWithPage:atPoint:`→`goToDestination:`|
|通知注册|`0x1000786d8..738`; sel `0x100b64ba0`|NotificationCenter `addObserver:selector:name:object:` 调用形状|
|通知回调桥|`0x1000c2308..314`|分别跳入 `0x100078a44` 和 `0x1000787f0`|
|Markdown renderer bridge|`0x100023668..690`; sel `0x100b64628`|`0x1009a99a0` 经 NSString bridge 作为 `evaluateScript:` 实参|
|Markdown 模板物化|`0x100023a98..aa0`|`0x1009a9de0` 的 ADRP+ADD materialization|
|fragment/fraction 物化|`0x10008146c..4c0`|`0x1009ab9b0`,`0x1009acbe0` 被 append 至脚本 String|
|WKWebView 构造任务|`0x1000818f8..91c`|调用导入 `WKWebView.WebKit...` 包装/initializer|
|阅读主视图 metadata|`0x100ac5230`, `0x1009d7d74`, `0x100aa3018`|`EbookReaderView` 的 PDF/Web/进度字段名|

## 可直接实现的部分

### 1. PDF outline 提取器（与已证实指令一致的局部实现）

```swift
// 对应 0x10005c5a0 / 0x1000980d8；元素字段名仅按语义描述，存储布局不照抄。
func walk(_ node: PDFOutline, document: PDFDocument,
          depth: Int, counter: inout Int, out: inout [TOCRow]) {
    guard counter <= 5999 else { return }
    counter += 1

    if let dest = node.destination,
       let page = dest.page {
        let index = document.index(for: page)
        if index != NSNotFound && index < document.pageCount {
            out.append(TOCRow(label: node.label ?? "",
                              pageIndex: index,
                              point: dest.point,
                              depth: depth))
        }
    }
    let n = node.numberOfChildren
    guard n > 0 else { return }
    for i in 0..<n {
        if let child = node.child(at: i) {
            walk(child, document: document, depth: depth + 1,
                 counter: &counter, out: &out)
        }
    }
}
```

实现边界：原二进制的 80-byte 行结构还包含未解字段/可选标志，且 `label`/无 destination 的保留策略应依产品需要决定；不能宣称与原结构字节兼容。

### 2. PDF 恢复定位（与 P2 的两分支一致）

```swift
func restore(pdfView: PDFView, document: PDFDocument,
             pageIndex: Int, point: CGPoint, wholePage: Bool) {
    guard let page = document.page(at: pageIndex) else { return }
    if wholePage {
        pdfView.go(to: page)                         // 0x10007a0b0..0c0
    } else {
        pdfView.go(to: PDFDestination(page: page, at: point)) // 0x10007a224..260
    }
}
```

原 app 的 `wholePage` 来源为恢复状态字节 `x22+0x58` bit0；其持久化字段来源仍未证实。

### 3. Markdown 渲染执行层与 Web 文档脚本层应分层实现

* 解析层可在 JavaScriptCore/JSContext 中执行 `renderReadOnlyMarkdown(source)` 并取 `{body, headings}`（M1）。
* 文档层可将 fragment 定位和 fraction 采样脚本作为 Web 文档脚本组装（M2）。
* **不要**在尚未补齐 load/message/writer 调用边前，声称原 app 用同一 WKWebView 完成上述两层或写入同一进度字段。

## 下一步建议

1. 对 `0x100078a44` 的 closure context 做 Swift closure descriptor/metadata field-offset 解码，并从其最终 `blr x21` 目标反查到 `EbookReaderView` 的 `onProgressChange` 或 Writer；这是 PDF 进度链唯一缺口。
2. 在 applied relocs 的 r2/LLDB 下读取 `0x100078718..724` 的 x4 实际指针，或对 `addObserver` 下 breakpoint，彻底证实 P3 notification name。
3. 从 `0x10007a0a8` 的恢复状态对象分配/写入者反向寻找 x22+0x18、+0x48、+0x58 的来源，区分页索引、点、whole-page 标志与 Book 持久化记录。
4. Hook/静态追踪 `WKWebView loadHTMLString:baseURL:`、`evaluateJavaScript:completionHandler:` 和 `userContentController:didReceiveScriptMessage:`；记录调用 LR、正文 hash、message body，才可将 JSCore Markdown renderer、WK 文档和进度 writer 三段严格接合。
