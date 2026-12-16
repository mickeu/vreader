# PDF 与 Markdown 补证报告

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64；vaddr=`0x100000000+fileoff`）。
> 取证原则：下列“已证实”均附直接指令或原始 C 字符串字节位置；无法由当前静态控制流闭合者一律标为“未证实”。既有报告中已闭合的 PDF 配置经本轮再次核对。

## A. PDF

### A1. `ReadOnlyPDFView` 包装和 `0x100078xxx` 控制流

**已证实：PDF UI 是 SwiftUI `UIViewRepresentable` 包装出的 `PDFView`，创建/更新路径在 `0x1000781c4` 开始的一组代码中；Coordinator 被写入 PDFView 弱引用，且随后注册观察者。**

* 类型原文：`0x10097b1d1` 为 `ReadOnlyPDFView\0`；`0x1009aab00` 为 `_TtCV10txt_readerP33_33470547BB55D77A6BC4CCCD5EDD896315ReadOnlyPDFView11Coordinator\0`。
* 创建段 `0x1000782ac..0x1000782d4`：`objc_allocWithZone` 后 `objc_msgSend` 初始化对象；`0x100078318..0x100078330` 从包装输入取文档对象并以 `x0=x24,x2=x21` 发消息；`0x100078334..0x100078374` 通过 `UIViewRepresentableContext.coordinator` 取 Coordinator，在其偏移（由 `0x100b6d000+0xd58` 给出）保存文档对象。
* `0x1000783b4..0x1000783d0` 再取 Coordinator，把状态值写入其 `+0xd60` 字段；`0x100078424..0x10007844c` 取 Coordinator 后调用 `swift_unknownObjectWeakAssign`，实参为 `x0=Coordinator+weak-field, x1=x24`。故 Coordinator 持有 PDFView 的**弱引用**。

**已证实：创建时对同一 `PDFView` 的四个 PDFKit 配置调用顺序、selector 和实参如下。** selector 指针经 `__DATA` 间接/链式重定位解析，原 selector 字节在 `__TEXT.__objc_methname`：

|地址（指令）|等价调用|结论|
|---|---|---|
|`0x1000783d4: adrp; 0x1000783d8: ldr x1,[x8,#0xb78]; 0x1000783dc: mov x0,x24; 0x1000783e0: mov w2,#1; 0x1000783e4: bl objc_msgSend`|`[pdfView setAutoScales:YES]`，selector 原字节 `0x100ab874a`=`setAutoScales:\0`|自动缩放开启。|
|`0x1000783e8..0x1000783f8`，其中 `mov w2,#1`；selector `0x100ab52bd`=`setDisplayMode:\0`|`[pdfView setDisplayMode:1]`|实参为整数 1。按 PDFKit 枚举该值通常为单页模式，但“枚举名称”来自 SDK 头文件而非本二进制；二进制事实是数值 1。|
|`0x1000783fc..0x10007840c`，其中 `mov x2,#0`；selector `0x100ab89af`=`setDisplayDirection:\0`|`[pdfView setDisplayDirection:0]`|实参为整数 0。按 PDFKit 枚举该值通常为垂直方向；二进制事实是数值 0。|
|`0x100078410: ldr x2,[x27]; 0x100078414..0x100078420`; selector `0x100ab89c4`=`setDocument:\0`|`[pdfView setDocument:*(x27)]`|文档对象来自 `x27` 所指槽位，而非硬编码 URL。|

**已证实：此段后紧接着异步/主队列观察者注册准备。** `0x100078454..0x100078468` 形成闭包/队列参数；`0x1000784d8..0x100078518` 建立并复制 Block；`0x100078520..0x10007855c` 配置 Dispatch/main queue。实际的 `NotificationCenter.addObserver` 消息发出在后续同一实现范围（`0x1000786c0..0x100078738`）：对象 `x26` 收到 selector-ref，且 `x2=x19`（block）、`x5=x26` 传给 `objc_msgSend`。

**未证实：背景色、`PDFView` 文档边距/页面间隙、旋转开关、是否隐藏水平滚动条、SwiftUI 外层导航栏/进度控件。**
* 检索范围：`0x1000781c4..0x100079620` 全部 PDF 包装创建/更新代码、`cstring_addr.txt` 的 `ReadOnlyPDFView`/`PDFView`/`backgroundColor`/`pageBreakMargins`/`displaysPageBreaks`/`displayBox`/`rotation` 字符串，以及 `full.asm` 对应片段；未取得能将上述 UI 属性 selector 同该包装路径连接的实参调用。不能由 `PDFView` 类导入推出这些配置。

### A2. 翻页方式与 `PDFViewPageChangedNotification`

**已证实：画面翻页/位置变更的底层机制是同一个 `PDFView` 的 `displayDirection=0` 配置；没有取得该包装层构造 `UIPageViewController` 或调用 page-curl API 的证据。**
* 直接依据是 A1 的 `0x1000783fc..0x10007840c`，向 `PDFView` 发送 `setDisplayDirection:`、`x2=0`；及 `0x1000783e8..0x1000783f8` `setDisplayMode:`、`x2=1`。
* **限定**：这证明 PDFView 配置存在，不等同于证明整个应用其它路径永不使用 `UIPageViewController`；在 `ReadOnlyPDFView` 已定位范围内，未见其构造/赋给 `UIPageViewController` 的证据。

**已证实：此包装路径确实为 PDFView 通知建立 Block observer，但通知常量的链式绑定值未能从静态文件中直接解开到 `PDFViewPageChangedNotification` 名称。**
* `0x1000784d8..0x100078518` 写入 Block descriptor/invoke 指针，`0x1000786c0..0x1000786d0` 将 block `x19` 送入 `objc_msgSend`；`0x100078710..0x100078738` 取 `NotificationCenter.default` 并向它发消息。
* `0x1000787f0` 是被该类闭包使用的页面几何计算函数：先弱取宿主 `0x100078834..0x100078840`，再取对象；`0x100078894` 调 `bounds`（selector-ref），`0x100078898` 调 `CGRectGetMidX`；`0x1000788e0..0x1000788f0` 向 PDFView 发消息并带 `x0=midX, d1=minY+1, x2=document`；`0x100078904..0x100078910` 再带 `w2=1` 发消息。它产生一个包含页面/矩形的值，成功分支 `0x100078a08..0x100078a18` 把该结果送入另一 ObjC 调用。
* **未证实**：该 observer 的通知名、回调是否就是 `_PDFViewPageChangedNotification`、以及它是否直接更新 `currentPage`/阅读进度。检索范围：`0x1000781c4..0x100079620`、全部 `PDFViewPageChangedNotification` 导入/绑定表、`addObserver` selector-ref；链式 fixup 尚未解出为可复核 selector/常量实值，故不能把 block 直接命名为页面变更 observer。

### A3. PDF 进度、持久化、恢复

**未证实：PDF 当前页/总页数公式、存储字段和重开恢复页。**
* 已有 API 存在证据不是调用链证据：`0x100ab62ac` 原字节 `currentPage\0`、`0x100ab76c0`=`pageCount\0`、`0x100ab69ec`=`goToPage:\0`、`0x100ab69db`=`goToDestination:\0`。既有报告还已记录 Readium 进度字符串 `0x1009c3ee0`=`totalProgression`、`0x1009c40b0`=`readingProgression` 和写入器类型 `0x1009b9a10`=`_TtC10txt_reader20ReaderProgressWriter`。
* 本轮已定位的 `0x1000787f0` 只可严格证明“由 PDFView 几何和 document 计算目标/范围”；它没有出现已解出的 `currentPage/pageCount/goToPage:` selector 实参，也没有可识别 `ReaderProgressWriter` 直接调用。
* 检索范围：`full.asm`、`cstring_addr.txt` 中 `currentPage/pageCount/indexForPage/goToPage/ReaderProgressWriter/readingOffset/progress`；PDF 包装全范围 `0x1000781c4..0x100079620`。未得到“页号÷页数”、Book 字段写入或恢复调用的可核验链，结论保持未证实。

### A4. PDF 目录

**未证实：应用是否构造目录树、递归子项、点击后 `goToDestination:`。**
* 仅能确认依赖存在：`0x100ab7687` 为 `outlineRoot\0`，`0x100ab69db` 为 `goToDestination:\0`；既有导入证据包括 `CGPDFDocumentGetOutline`、`kCGPDFOutlineChildren`/`Destination`/`Title`，及 Readium 类型 `0x1009d5fc0` `LCPDFTableOfContentsService`。
* 本轮在 `ReadOnlyPDFView` 范围未取得 `outlineRoot`、`numberOfChildren`、`childAtIndex:`、`destination`、`page` 或 `goToDestination:` 的已解 selector 调用；因此不能将库能力写成应用目录 UI。
* 检索范围：PDF 包装 `0x1000781c4..0x100079620`、`full.asm`/`cstring_addr.txt` 上述 selector 与 CGPDF symbol；未取得目录构造/点击闭环。

### A5. 批注、选区和翻译

**未证实：app 用 `PDFAnnotation`/`PDFSelection` 实现选区、高亮或翻译。**
* 已有“类被链接”的证据：PDFKit `PDFAnnotation`、`PDFSelection` 导入/字符串（既有报告）。
* 本轮检索 `full.asm`、`cstring_addr.txt` 中 `PDFAnnotation`、`PDFSelection`、`selection`、`addAnnotation`、`highlight`、`translate`，未得到与 `ReadOnlyPDFView` 调用范围相连的 ObjC 消息链或具体 selector 实参。故只能说库符号存在，不能说功能被使用。

## B. Markdown

### B6. 最终 HTML 模板、CSS、字号与样式

**已证实：Markdown 最终 HTML 前缀模板从 `0x1009a9de0` 开始，`renderReadOnlyMarkdown` 原始 JS 在 `0x1009a99a0`，并使用它的 `{body, headings}` 输出。**

* JS 原文地址 `0x1009a99a0`：`const body = marked.parse(source, {renderer, gfm: true, async: false}); return {body, headings};`；标题 renderer 生成 `id="jingye-heading-" + headingIndex++`，并 `headings.push({title, path:'document.html', fragment:id, depth:token.depth-1})`。
* HTML 模板原文 `0x1009a9de0`（首字节为 `<!doctype html><html><head><meta charset="utf-8">`）内含：`<meta name="viewport" content="width=device-width, initial-scale=1">`。
* 同一模板包含 CSP 原文：`default-src 'none'; style-src 'unsafe-inline'; font-src file:; base-uri 'none'; form-action 'none'`。这明确阻止默认外部资源，且只允许内联样式和 `file:` 字体。
* CSS 原文（均在 `0x1009a9de0` 同一 NUL 结尾字符串）如下：
  * `html{font-size:18px}`；`body{font-family:-apple-system,system-ui,sans-serif;line-height:1.7;margin:0 auto;padding:24px 20px 64px;max-width:760px;overflow-wrap:anywhere;letter-spacing:0;background:Canvas;color:CanvasText}`。
  * `h1{font-size:30px} h2{font-size:25px} h3{font-size:21px} h1,h2,h3{line-height:1.35}`。
  * `pre{overflow-x:auto;padding:14px;background:rgba(128,128,128,.12);border-radius:4px}`；`code{font-family:ui-monospace,monospace;font-size:15px}`。
  * `blockquote{margin:16px 0;padding:0 16px;border-left:3px solid #888}`。
  * `table{display:block;max-width:100%;overflow-x:auto;border-collapse:collapse}`；`th,td{border:1px solid #888;padding:6px 10px}`；`input{pointer-events:none}`。
* **未证实：`body` 在原始模板字符串之后的拼接尾部、是否另插入 runtime CSS。** 原因：模板 C 字符串只直接给出 `<body>` 前缀；本轮还没把该字符串引用处从 Swift 字符串构造完全还原。检索范围：`0x1009a99a0..0x1009aa350` C 字符串区、全 `full.asm` 的该地址 materialize 指令/Swift 拼接调用。

### B7. 布局与 WKWebView 装载

**已证实：Markdown 模板是普通文档流的滚动布局，而非模板 CSS 分栏分页。**
* 证据：`0x1009a9de0` CSS 对 `body` 使用 `max-width:760px`、上下内边距以及 `line-height:1.7`；代码/表格只使用 `overflow-x:auto`。该模板字符串中未含 `column-count`、`column-width`、`page-break-*`、`break-before/after`、`scroll-snap` 或分页 JS 字节。
* **限定**：这只针对定位到的 ReadOnly Markdown 模板；不据此断言 WebKit 本身没有滚动视图。

**已证实：二进制包含两种 WKWebView 装载 API，但 Markdown 最终路径所用哪一个及其 baseURL 未证实。**
* selector 原字节：`0x100ab73cb`=`loadHTMLString:baseURL:\0`、`0x100ab73a6`=`loadFileURL:allowingReadAccessToURL:\0`、`0x100ab66d8`=`evaluateJavaScript:completionHandler:\0`。
* 本轮尚未取得把 `0x1009a9de0` HTML 模板与其中一个装载 selector 连接起来的调用点，因此不能编造 baseURL 或断言 `loadHTMLString` 实际用于 Markdown。
* 检索范围：全 `full.asm`、`cstring_addr.txt` 的 `loadHTMLString/loadFileURL/Markdown/renderReadOnlyMarkdown` 与模板地址；无可核验对象/实参链。

### B8. Markdown 目录与定位

**已证实：JS 向 Swift 返回可用于目录的完整 heading 数据结构，但 Swift TOC UI 和点击定位桥接未证实。**
* 地址 `0x1009a99a0` 原 JS：`return {body, headings}`；每个 heading 的 `{title, path:'document.html', fragment:id, depth:token.depth-1}`；DOM 元素为 `<hN id="jingye-heading-N">...`。
* **未证实：Swift 如何解析 headings、如何呈现 TOC，及点击时是 `scrollIntoView`、`location.hash`、fragment URL 或 `evaluateJavaScript`。**
* 检索范围：JS 字符串、`cstring_addr.txt`、`full.asm` 中 `scrollIntoView`、`location.hash`、`jingye-heading`、`evaluateJavaScript`、`document.html`；未得到对应 JS 字符串/调用实参。不能把 headings 字段存在升级为“目录已可点击”。

### B9. Markdown 位置保存／恢复

**未证实：Markdown 保存 scroll offset、百分比、heading+offset 或其它字段；也未证实它调用 `ReaderProgressWriter`。**
* 可确认全局写入器类型：`0x1009b9a10`=`_TtC10txt_reader20ReaderProgressWriter`；持久化标识：`0x1009b9dc0`=`reader.progress-persistence`；但二者没有在本轮被连接到 Markdown WebView 回调或 scroll JS。
* JS `renderReadOnlyMarkdown`（`0x1009a99a0`）仅处理 source→`body/headings`，原文没有 `scrollY`、`scrollTop`、`scrollHeight`、`localStorage` 或 progression 保存代码。
* 检索范围：`full.asm`、`cstring_addr.txt` 的 `ReaderProgressWriter/reader.progress/scrollY/scrollTop/scrollHeight/progression/Markdown`；未取得写入调用实参和恢复注入脚本。

## C. AZW/AZW3/MOBI

**已证实：字符串表中的格式标签包含 `MOBI`、`AZW`、`AZW3`，但这不是“能打开”的证据。**
* 原始连续字节区域：`0x1009a897f`=`MOBI\0`、`0x1009a8984`=`AZW\0`、`0x1009a8988`=`AZW3\0`；上下文同一 C 字符串还含 `TXT\0PDF\0EPUB\0MD\0MOBI\0AZW\0AZW3\0chapter\0...`。这足以确认应用存在这些格式的展示/标签字串。

**已证实：对外文档类型注册没有 AZW/AZW3/MOBI；故不能说参考 app 实际能打开它们。**
* 既有 `Info.plist` 解析证据：`CFBundleDocumentTypes` 只登记 `public.plain-text`/`public.text`、`com.adobe.pdf`、`org.idpf.epub-container`、`net.daringfireball.markdown`；产品文案在 `0x1009bbe20` 为 `TXT · EPUB · PDF · Markdown`，`0x1009bc040` 为 `TXT, EPUB, PDF, Markdown`。
* 本轮检索范围：`cstring_addr.txt`、`fieldmd.txt`、`full.asm` 中 `mobi|azw|azw3|kindle`（大小写不敏感）及对象/解析器类型；除上述连续标签字串，未得到解析器类、UTI/扩展名声明、导入错误文案或调用链。
* 结论：**“存在标签字符串”已证实；“可打开 AZW/AZW3/MOBI”未证实，并且当前文档类型声明证据与其相反。**

## 复核后的未证实项与建议

1. 解 LC_DYLD_CHAINED_FIXUPS（或让 r2 成功 `bin.relocs.apply=true` 完成所有 selector/notification bind）后，从 `0x1000786c0..0x100078738` 精确标定 `addObserver(forName:object:queue:using:)` 的 notification 实参，再回溯 Block invoke。
2. 对 `currentPage/pageCount/indexForPage:/goToPage:/goToDestination:/outlineRoot` 的 selref 建可用 xref 索引；只在拥有对象、selector、实参三者时补写进度/目录结论。
3. 从 `0x1009a9de0` 模板字符串在 `__TEXT` 的 ADRP+ADD materialization 反查函数，闭合 `body` 拼接、`loadHTMLString:baseURL:` 实参和 heading TOC bridge。
4. 对 `ReaderProgressWriter` Swift metadata 的 method descriptors 建交叉引用，并从 Markdown 路径逆查，避免把统一写入设施误归因于 Markdown。
