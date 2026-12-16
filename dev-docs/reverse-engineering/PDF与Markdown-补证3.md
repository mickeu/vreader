# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 3

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳）；VA = `0x100000000 + fileoff`。本轮先读取了前三份 PDF/Markdown 与进度写入报告；只新增可复核事实，不把库能力、字段名或字符串邻接写成业务调用链。
>
> **selector 复原方法：** `__DATA.__objc_selrefs` 为 `0x100b64528..0x100b65e98`。逐项读取 8-byte chained pointer，低 32 位为 `__TEXT.__objc_methname` file offset；例如 `0x100b649b0` 的原值 `0x00100000_00ab62ac`，低 32 位 `0x00ab62ac` 指向原文 `currentPage\0`。以下 selector 名均按此法复原；指令中的 `ADRP+LDR` 索引该 selref，再 `bl objc_msgSend`。

## 已闭合（带证据）

### P1. PDF 视图已具备“当前可见页的坐标→PDF 页内坐标→页索引”位置计算；该结果不是 `currentPage/pageCount` 比值

**结论：** `ReadOnlyPDFView` 的 Coordinator 闭包 `0x1000787f0` 从 PDFView 的可见 bounds 取中点/上边偏移，调用 `convertPoint:toPage:`，再调用 `PDFDocument indexForPage:`。这是页面索引（整数）和页面坐标的计算路径；本段没有除法、没有 `pageCount`，故不能把它误写成已证实的 `0..1` progress 公式。

* 对象来源：`0x100078834: add x0,x20,#0x10; 0x100078838: bl swift_unknownObjectWeakLoadStrong`，得到弱持有的 PDFView；为 0 时跳至 `0x10007894c` 的空结果初始化。
* selector/数据流：
  * `0x100078848..850` 取 selref `0x100b649b0`=`currentPage`，向 x21（PDFView）发消息；返回 x20（当前 `PDFPage`）。
  * `0x100078864..870` 取 selref `0x100b649a8`=`document`，向 PDFView 发消息；返回 x22（PDFDocument）。
  * `0x100078890` 取 selref `0x100b64738`=`bounds`，`0x100078894` 向 PDFView 发消息；`0x100078898: bl CGRectGetMidX` 得到 x 中点。随后第二次 `bounds` 返回 d0..d3，`0x1000788d0: bl CGRectGetMinY`，`0x1000788d4: fmov d1,1.0; 0x1000788d8: fadd d1,d0,d1`，即 y=minY+1。
  * `0x1000788dc..8f0` 取 `0x100b64ba8`=`convertPoint:toPage:`；x0=x21(PDFView)、d0=midX、d1=minY+1、x2=x20(currentPage)。返回点保留于 d0/d1。
  * `0x100078900..910` 取 `0x100b649b8`=`indexForPage:`；x0=x20(PDFDocument)、w2=1（经 `mov w2,#1`）、并将返回值 d0/d1 存入 d9/d8。此处参数寄存器形状与 ABI/反汇编显示存在非直观桥接，**仅能严格确认该 selector 对 PDFDocument 被发送，不能从这四条指令单独断言传参的 Swift/ObjC 桥接细节。**
* 坐标钳制：`0x100078998..0x100078a04` 对同一 CGRect 分别调用 `CGRectGetMinX/MaxX/MinY/MaxY`，以 `fcsel` 取范围内值；`0x100078a08..a18` 再用 `convertPoint:toPage:`。因此实现至少生成了“当前页 + 该页内、经可见范围钳制的点”这一位置描述。
* 返回结构写入：`0x10007895c..96c` 向 x19 输出槽写入 x23、标志位和 d14/d8；这证明上述结果被封装交还调用者。**结构字段布局/名称未证实。**

**可直接实现的局部伪代码（只对应上述指令，未知字段不命名）：**
```c
// 0x1000787f0；返回/参数结构的精确类型待验证
if ((pdfView = weakLoad(coordinator.pdfView)) != nil &&
    (page = [pdfView currentPage]) != nil &&
    (doc = [pdfView document]) != nil) {
    CGRect r = [pdfView bounds];
    CGPoint p = [pdfView convertPoint:(CGPoint){CGRectGetMidX(r), CGRectGetMinY(r)+1}
                               toPage:page];
    /* [doc indexForPage:...] 的返回参与位置结果；ABI 桥接实参待验证 */
    p = clampToVisibleConvertedBounds(p);
    return PositionResult(/* page/index and point, exact layout unknown */);
}
return EmptyPositionResult;
```

### P2. `ReadOnlyPDFView` 内部确实读取 `currentPage`、`document`、调用 `convertPoint:toPage:`、`indexForPage:`；此前“只有 selector 存在”的边界已收紧

* `currentPage`：selref `0x100b649b0` 原字节指向 `0x100ab62ac` 的 `currentPage\0`；调用 `0x100078848..850`。
* `document`：selref `0x100b649a8` 指向 `0x100ab643b` 的 `document\0`；调用 `0x100078864..870`。
* `convertPoint:toPage:`：selref `0x100b64ba8` 指向 `0x100ab612d`；调用 `0x1000788dc..8f0` 与 `0x100078a08..a18`。
* `indexForPage:`：selref `0x100b649b8` 指向 `0x100ab6ae2`；调用 `0x100078900..910`。
* 中文解释：这条链路属于已定位的 `ReadOnlyPDFView` Coordinator，而非任意 PDFKit 代码。它证明 PDF UI 有“PDFView 当前可见位置→页”的计算；尚未连至进度存储器。

### P3. PDFView 的创建期还设置背景、交互和无障碍隐藏，而非只有四个 PDFKit setter

这是对前轮“仅取得四个 PDFKit 配置”的**新增边界说明**，不改变前轮的 PDFKit 四项结论。

* `0x1000782e0..2ec`：`ADRP/LDR` 取 selref `0x100b646e8`=`setAlpha:`；`x0=x24`（新 PDFView），d0=0，`bl objc_msgSend`。
* `0x1000782f0..300`：selref `0x100b646f0`=`setUserInteractionEnabled:`，x0=x24，w2=0。
* `0x100078304..314`：selref `0x100b646f8`=`setAccessibilityElementsHidden:`，x0=x24，w2=1。
* `0x100078320..330`：selref `0x100b646d8`=`setBackgroundColor:`，x0=x24，x2=x21（颜色对象来自包装输入）。
* 随后前轮已闭合的 PDFKit 配置仍为：`0x1000783d4..3e4` `setAutoScales:YES`；`0x1000783e8..3f8` `setDisplayMode:1`；`0x1000783fc..40c` `setDisplayDirection:0`；`0x100078410..420` `setDocument:`。
* 中文解释：PDFView 被设置为透明、不可直接交互、对辅助功能元素隐藏；背景色由包装输入提供。这里不解释外围手势/覆盖层的具体实现，因为其闭包调用链未闭合。

### P4. PDF Coordinator 的 `onMove`/位置回调是存在的间接闭包通道；但接收者是否 `ReaderProgressWriter` 未证实

* `ReadOnlyPDFView` field metadata：descriptor `0x1009d7e34` 的 field descriptor `0x100aa2d14` 原始字段名包含 `document, viewportSize, location, navigationID, searchTarget, onLocationProvider, background, nightMode, onToggleControls, onReady, onEndAttempt, onMove`。这证明 view 定义有 `location` 和 `onMove` 两个独立字段，不是只从函数猜名。
* 在闭包 `0x100078a44`：先弱取对象 `0x100078a74..ab0`，条件满足后从 metadata-derived `+0xd80` 读取两个字 `0x100078b30..b48`，`0x100078b50: blr x21` 进行闭包/函数值间接调用，随后 `0x100078b54..b5c` 调本地释放辅助函数。
* 中文解释：此段可证实 Coordinator 有条件地调用一个保存为函数对的 Swift 闭包；结合 view 已声明 `onMove`，这是 **位置/移动回调候选通道**，但没有把 metadata offset 与具体 field record 的实例 offset 闭合，故不得将 `blr x21` 命名为 `onMove`，也不得称其写进 `ReaderProgressWriter`。

### P5. 已确认 PDF 路径不是 app 直接开启 PDFKit page-view-controller 卷页开关

* 全 Mach-O NUL 终止 selector 扫描：`usePageViewController:withViewOptions:`、`pageShadowsEnabled`、`displaysPageBreaks` 匹配数均为 0（前轮复核结果，本轮仍以 `__TEXT.__objc_methname` 范围 `0x100ab4e04..0x100ab9e20` 核验）。
* 已定位 PDF 创建路径 `0x1000781c4..768` 中，PDFView 只见 `setAutoScales:`、`setDisplayMode:`、`setDisplayDirection:`、`setDocument:` 等配置，未见 `UIPageViewController` 的构造/赋值调用。
* 中文解释：**app 没有直接调用上述 PDFView 卷页控制 selector，且 ReadOnlyPDFView 范围没有 UIPageViewController 接入证据。**这不等价于证明 PDFKit 内部绝不使用 page controller，也不排除应用别处的非 PDF 页面卷曲。

### M1. `evaluateJavaScript:completionHandler:` 的实际调用点集中属于 EPUB/搜索 WebKit 路径；不能把这些调用归因给 Markdown

* `evaluateJavaScript:completionHandler:` 的 selref 是 `0x100b64798`，原字节地址 `0x100ab66d8`。其 selector 复原见本文顶部方法。
* 已反汇编可复核调用举例：
  * `0x100071604..614`：`ldr x1,[x8,#0x798]`（即 selref 0x100b64798），x0=x20、x2=x19，`bl objc_msgSend`；该函数紧邻 r2 标注 `ContinuousEPUBView.Coordinator.webView:didCommitNavigation:`（入口 `0x100071e90`）。
  * `0x100071e48..5c`：同一 selector，x0=x22、x2=x20、x3=x19，`bl objc_msgSend`；同一 `ContinuousEPUBView` 协调器区域。
  * `0x10010db08..1c`：同一 selector，x0=x19、x2=x21、x3=x20；后续 r2 标注 `EbookSearchSession.webView:didCommitNavigation:`（`0x10010db44`）。
  * `0x1000868b4..8c8`：同一 selector，x0=x22、x2=x20（Swift String bridge 后的 JS）、x3=0；周边同时构造字符串 `EPUB...`，并调用 `WKUserScript` 相关对象。
* 中文解释：本二进制当然链接并调用 WKWebView evaluate JavaScript；但本轮能静态归属的调用落在 ContinuousEPUBView / EbookSearchSession 或 EPUB 脚本配置路径。**这反证了“只要二进制有 evaluateJavaScript 就必然是 Markdown 桥接”的归因方式不成立。**Markdown HTML/JS 常量仍尚未闭合到这些或其它调用点。

### M2. Markdown headings、fragment、滚动分数 JS 与 EPUB WebView JS 目前必须区分为“共享候选素材”，不能写成 Markdown Swift 已桥接

* Markdown renderer 原文起点 `0x1009a99a0`：`renderReadOnlyMarkdown(source)` 返回 `{body, headings}`；heading 条目为 `{title, path:'document.html', fragment:id, depth:token.depth-1}`。
* fragment 定位 JS 在 `0x1009ab9b0`：`document.getElementById(targetFragment) || document.getElementsByName(targetFragment)[0]` 后 `scrollTo(0, target.getBoundingClientRect().top + scrollY)`。
* 滚动分数 JS 在 `0x1009acbe0`：`distance=Math.max(document.documentElement.scrollHeight-innerHeight,0)`，有距离时返回 clamp(`scrollY/distance`,0,1)，无距离返回 0。
* 但 M1 已证实多个 evaluate 调用直接位于 `ContinuousEPUBView` / `EbookSearchSession`。并且 metadata 显示 `ContinuousEPUBView`（descriptor `0x1009d7c58`，fieldmd `0x100aa2db4`）本身有 `location,onMove,onNavigate` 等字段；`EbookSearchSession`（`0x1009d845c`/`0x100aa3dfc`）有 `webView,pending,documentReadyTask,...`。故不能用“脚本中出现 fragment/scroll”给 Markdown 专属 UI 归因。
* 中文解释：上述 JS 算法本身已证实且可复用；**调用者、Markdown headings JSON→Swift TOC→点击注入的桥接链仍未证实。**

### W1. `ReaderProgressWriter` 仍已闭合至真实 Swift class metadata/构造，但没有新增业务方法或格式调用边

* class descriptor `0x1009d8da8`，metadata accessor `0x1001bbbe8`：`adrp x2,0x1009d8000; add x2,x2,#0xda8; b 0x10002aad8`。
* 构造分配：`0x1001bbc10: mov w0,#0x13f; 0x1001bbc14: bl 0x1009724e8`，请求大小 319 字节。
* `ReaderProgressJournal` 名称构造并邻接 Writer metadata 的路径仍是 `0x1001b99a4..9f4`；持久化 key `reader.progress-persistence` 的实际 String 构造/传参路径仍是 `0x1001ba3cc..498`。
* 本轮反汇编的 PDF 位置函数（`0x1000787f0`）、PDF 回调闭包（`0x100078a44`）和 WebKit evaluate 路径均没有直接 `bl 0x1001bbbe8`、Writer 可识别业务方法，亦没有已解出 Writer 实例作为 receiver 的调用。
* 中文解释：Writer 确实存在且参与持久化初始化；PDF/Markdown/EPUB 哪一个把何值传给 Writer，仍未证实。也未见可以归属给 PDF 或 Markdown 的 `Timer`/`Task.sleep`/`asyncAfter` 节流常量，故“节流策略”未证实。

## 未证实

### PDF

1. **进度公式与持久化：未证实。**虽然 P1 证明 `PDFView` 位置会计算到当前页/页坐标，且 `pageCount` selref `0x100b64598`→`0x100ab76c0` 存在，但尚未在 P1/P4 或 Writer 路径中得到 `pageCount` 调用、浮点除法、Book.`progress`/`readingOffset` 实例 store、Writer writer-method 调用。因此不能说是 `index/pageCount`、`(index+1)/pageCount` 或某个 Readium progression。
2. **恢复：未证实。**`goToPage:` selref `0x100b64b40`（原文 `0x100ab69ec`）和 `goToDestination:` selref `0x100b64b50`（`0x100ab69db`）确实存在；本轮未闭合到 `ReadOnlyPDFView` 初始化/更新路径，未取得恢复的 page/index/destination 实参来源。
3. **PDF outline/TOC UI：未证实。**`outlineRoot`/`numberOfChildren`/`childAtIndex:`/`destination` 四个 selref 分别在 `0x100b64a68/70/78/80`，原文分别为 `0x100ab7687/75de/5e95/63a5`；但没有取得带 PDFDocument receiver 的调用基本块、递归/表格模型、点击到 `goToDestination:` 的调用边。Readium `LCPDFTableOfContentsService` 类型和 CGPDF outline 导入仍只是依赖证据。
4. **页面变更 notification 的准确名称与进度关系：未证实。**`0x1000784d8..514` 确实构造 Block，`0x1000785cc..5dc` 向 queue 派发；但 `0x1000786c0..738` 该段的 `addObserver:selector:name:object:` 参数绑定尚未可靠解到 PDF 页变通知。`0x1000c2274` 只转发到 `0x10007876c`，后者再建立弱捕获/闭包，不是 Writer 调用证据。

### Markdown

1. **模板/JS 的 Swift 桥接：未证实。**尚未把 `0x1009a99a0/0x1009a9de0/0x1009ab9b0/0x1009acbe0/0x1009af220/0x1009af850` 的 ADRP+ADD materialization 与某个 WKWebView receiver、`evaluateJavaScript:`/`loadHTMLString:` 的实参闭合。现有可归属 evaluate 调用主要是 EPUB/搜索路径（M1）。
2. **WKUserContentController message handler：未证实。**尽管 selector 原文 `userContentController`（selref `0x100b64708`）和 `userContentController:didReceiveScriptMessage:`（selref `0x100b659b8`）存在，尚未取得 Markdown 视图的 controller 配置或 handler 收包函数链。
3. **Markdown TOC UI：未证实。**heading JSON 结构和 fragment JS 已证实；Swift 将 JSON 解码为哪个模型、表格/List UI 的构造、点击时传入的 fragment、以及是否调用 `scrollTo` JS，均无调用边。
4. **Markdown 进度保存/恢复：未证实。**scroll fraction 与 restoreFraction 算法已在 JS 常量中存在；未取得其值回传 Swift、写入 Book/Writer，或 Book 中保存值再注入 JS 的证据。尤其因 M1 的 EPUB 调用证据，不能把通用 Web 脚本误称 Markdown 专属。

## 证据索引

|项目|地址 / 原始内容|可复核事实|
|---|---|---|
|PDF UI 类型|`0x1009d7e34` / fieldmd `0x100aa2d14`|`ReadOnlyPDFView` 字段含 document/location/onLocationProvider/onMove 等|
|PDF 可见位置|`0x1000787f0..a40`|currentPage、document、bounds、坐标转换、indexForPage 调用|
|PDF callback 候选|`0x100078a44..b64`|弱取对象、条件检查、函数对 `blr x21` 间接调用|
|PDF 创建 UI 属性|`0x1000782e0..330`|alpha=0、交互关闭、a11y 隐藏、背景色入参|
|PDFKit 基础配置|`0x1000783d4..420`|autoScales=1、displayMode=1、displayDirection=0、document|
|WebKit evaluate selector|selref `0x100b64798`; methname `0x100ab66d8`|真实 ObjC selector 映射|
|EPUB evaluate 调用|`0x100071604/1b24/1e48`|ContinuousEPUBView Coordinator 区域调用|
|搜索 evaluate 调用|`0x10010db08`|EbookSearchSession 区域调用|
|Markdown renderer|`0x1009a99a0`|body/headings、`jingye-heading-N`、受限 renderer|
|fragment 与 fraction JS|`0x1009ab9b0` / `0x1009acbe0`|绝对 scrollTo；clamp(scrollY/distance)|
|Writer metadata|`0x1009d8da8`, `0x1001bbbe8`, `0x1001bbc10`|真实 class/accessor/0x13f allocation|

## 可直接实现的部分

1. **PDF 可见位置采样（局部算法）：**以 PDFView 当前页为 page，取其 view bounds 的 `(midX, minY+1)`，通过 `convertPoint:toPage:` 得页内点；对候选可见矩形取 min/max 钳制。此项有 P1 的逐指令证据。输出数据格式、如何映射成 Book 进度需另定。
2. **Markdown renderer：**沿用既有报告已还原的 `renderReadOnlyMarkdown`：heading id 为 `jingye-heading-N`，TOC 项为 title/path/document.html/fragment/depth，HTML、链接、图片按原 renderer 限制处理。
3. **通用 Web 文档 fragment/进度算法：**可以实现 `scrollTo(0, element.top+scrollY)` 与 `clamp(scrollY/max(scrollHeight-innerHeight,0),0,1)`；但接入时应明确归属格式，不能宣称与原 app Markdown 保存链等价。
4. **PDF 禁止直接交互的包装层：**创建 PDFView 后可复现 `alpha=0`、`userInteractionEnabled=false`、`accessibilityElementsHidden=true`、背景色注入和前述 PDFKit 配置；外层覆盖/手势处理并未还原。

## 下一步建议

1. 对 `0x1000787f0` 的调用者与 P4 的 `blr x21` 捕获对象做 Swift metadata offset/closure descriptor 回溯，闭合“位置结果→ReadOnlyPDFView.onMove→EbookReaderView/Writer”。
2. 从 `pageCount`、`goToPage:`、`goToDestination:` selref 建可靠 ARM64 ADRP+LDR xref（或在真机 hook objc_msgSend，过滤 selector），捕获 receiver、页号/目标和 LR，闭合 PDF 写入/恢复。
3. 以 `0x1009a99a0` 等字符串常量为目标扫描 ADRP+ADD materialization，再沿调用函数找 `WKWebView` receiver；只有得到模板/脚本实参后才可认定 Markdown bridge。
4. 真机 hook `WKWebView evaluateJavaScript`、`loadHTMLString`、`ReaderProgressWriter` 分配后 vtable/Swift closure调用，记录 LR 和脚本文本 hash；这是区分 Markdown 与 EPUB 共享脚本并确定保存链的最短路径。
