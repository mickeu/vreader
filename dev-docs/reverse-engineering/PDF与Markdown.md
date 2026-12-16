# 静页阅读 1.2.10：PDF 与 Markdown 阅读实现取证报告

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`，arm64；文中地址均为 Mach-O vaddr（`0x100000000 + fileoff`）。结论只列已取得的字节、导入符号、字符串或 plist 证据；没有得到调用处实参/控制流的项目明确标为“未证实”。

## 结论

### 一、PDF

1. **PDF 阅读层确实使用 Apple PDFKit 的 `PDFView` / `PDFDocument`，不是仅由自定义 CGPDF 绘制器构成。**
   * 证据（导入符号）：`llvm-nm -m` 输出 `_OBJC_CLASS_$_PDFView`、`_OBJC_CLASS_$_PDFDocument`、`_OBJC_CLASS_$_PDFDestination`、`_OBJC_CLASS_$_PDFActionGoTo`、`_OBJC_CLASS_$_PDFSelection`、`_OBJC_CLASS_$_PDFAnnotation`，来源均为 `PDFKit`。
   * 证据（链接库路径字节）：`0x100001628` 为 ASCII `"/System/Library/Frameworks/PDFKit.framework/PDFKit\0"`。
   * 证据（应用本地类型）：`0x10097b1d1` 为 ASCII `ReadOnlyPDFView\0`；`0x1009aab00` 为 Swift 嵌套类型名 `_TtCV10txt_readerP33_33470547BB55D77A6BC4CCCD5EDD896315ReadOnlyPDFView11Coordinator\0`。这证明 app 自己有 PDFView 的 SwiftUI/协调器包装层。
   * 证据（运行时类型引用）：`0x1009eac78` 字节为 ASCII `So7PDFViewCSgXw\0`，`0x1009ead6c` 为 `So11PDFDocumentC\0`（Swift ObjC bridging type mangling）。

2. **同时打包并链接 Readium 的 PDF 管线及 CoreGraphics CGPDF 实现；PDF 书籍解析/位置/目录服务不等同于画面控件。**
   * 证据（Readium 类型字符串）：`0x1009c72c0` `_TtC13ReadiumShared24PDFKitPDFDocumentFactory`；`0x1009d5e20` `_TtC15ReadiumStreamer9PDFParser`；`0x1009d5e50` `_TtC15ReadiumStreamer21LCPDFPositionsService`；`0x1009d5fc0` `_TtC15ReadiumStreamer27LCPDFTableOfContentsService`；`0x1009d6080` `_TtC15ReadiumStreamer19PDFPositionsService`。
   * 证据（CoreGraphics 导入）：`llvm-nm -m` 输出 `_CGPDFDocumentCreateWithURL`、`_CGPDFDocumentGetNumberOfPages`、`_CGPDFDocumentGetPage`、`_CGPDFDocumentGetOutline`、`_CGPDFPageGetBoxRect`、`_CGPDFPageGetRotationAngle`、`_CGContextDrawPDFPage`，均来源 CoreGraphics。
   * 解释：前者足以证明 PDFKit 参与 UI；后者足以证明 Readium/CGPDF 同时参与 PDF 文档服务、页数/位置、目录或低层页面处理。尚不能仅凭导入断言每一个 API 都在 app PDF 阅读路径被调用。

3. **PDFView 的配置 selector 在最终二进制内存在：`setAutoScales:`、`setDisplayMode:`、`setDisplayDirection:`、`setDocument:`；但本轮尚未完成每个 selector-ref 的代码 xref，因此设置值及显示模式未证实。**
   * 证据（`__TEXT.__objc_methname` 原文）：`0x100ab874a` `setAutoScales:`；`0x100ab52bd` `setDisplayMode:`；`0x100ab89af` `setDisplayDirection:`；`0x100ab89c4` `setDocument:`。
   * 解释：这些是 ObjC 方法名段中的零结尾 ASCII，不是搜索命中臆测；结合 `PDFView` 类导入，证明二进制包含这些调用所需 selector。**未证实**：是否由 `ReadOnlyPDFView` 调用、调用顺序、布尔/枚举实参、单页/双页、水平/垂直、是否 `autoScales=YES`。

4. **PDF 页面变更通知、当前页/总页数与跳转 selector 都被链接；可确认具备 API 依赖，不能据此写出进度公式。**
   * 证据（PDFKit 常量导入）：`_PDFViewPageChangedNotification`。
   * 证据（selector 字节）：`0x100ab62ac` `currentPage`，`0x100ab76c0` `pageCount`，`0x100ab69ec` `goToPage:`，`0x100ab69db` `goToDestination:`。
   * 证据（Readium 页数错误字符串）：`0x1009d5ef0` `Can't get the number of pages from PDF document at `；`0x1009c4b30` `Progression must be between 0.0 and 1.0, received `；`0x1009c3ee0` `totalProgression`；`0x1009c40b0` `readingProgression`。
   * 解释：存在“总页数”“0..1 progression”“PDFView 当前页与跳转”的代码依赖。**未证实**：app 进度显示/持久化究竟为 `(pageIndex / pageCount)`、`(pageIndex+1)/pageCount`，还是 Readium Locator 的 progression；PDF 页码标签是否参与。

5. **PDF Outline 的低层读取与 PDFKit outlineRoot selector 均存在，但 app 是否把它展示成目录及其跳转路径未证实。**
   * 证据（CoreGraphics 进口）：`_CGPDFDocumentGetOutline`，以及 `_kCGPDFOutlineChildren`、`_kCGPDFOutlineDestination`、`_kCGPDFOutlineTitle`；同名原始 ASCII 地址分别为 `0x100bbb96b`、`0x100bbbb5c`、`0x100bbbb73`、`0x100bbbb8d`。
   * 证据（PDFKit selector）：`0x100ab7687` 字节 `outlineRoot\0`；跳转 selector 如上 `0x100ab69db` `goToDestination:`。
   * 证据（Readium 专门目录服务）：`0x1009d5fc0` 的 `LCPDFTableOfContentsService`，以及 `0x1009d6030` 的错误文本 `PDFDocumentService is required to use the LCPDFTableOfContentsService`。

6. **PDF 批注类被链接，但“阅读器支持/展示/编辑批注”未证实。**
   * 证据：`llvm-nm -m` 输出 `_OBJC_CLASS_$_PDFAnnotation (from PDFKit)`；Swift/ObjC 类名扫描中 `PDFAnnotation` 出现在 `0x100bd55ff`（绑定/符号字符串区）及 `0x100c72e52`。

### 二、Markdown

1. **Markdown 采用 WebView + JavaScript 的 `marked` v17.0.1，而非 cmark/原生富文本解析。**
   * 证据（资源清单）：`/tmp/txtr/Payload/txt-reader.app/MarkdownEngine/marked.umd.js`，文件大小 41,404 字节；首注释字节为 `* marked v17.0.1 - a markdown parser`。
   * 证据（许可证字符串）：`0x1009be0b0` `Marked 17.0.1 · MIT`，`0x1009be0d0` `https://github.com/markedjs/marked/tree/v17.0.1`。
   * 证据（WebKit 导入）：`llvm-nm -m` 输出 `_OBJC_CLASS_$_WKWebView`、`_OBJC_CLASS_$_WKWebViewConfiguration`、`_OBJC_CLASS_$_WKUserScript`；Swift 扩展导入 `_ $sSo9WKWebViewC6WebKitE19callAsyncJavaScript...`（nm 输出原样见取证日志）。
   * 证据（WebView selector）：`0x100ab73cb` `loadHTMLString:baseURL:`；`0x100ab73a6` `loadFileURL:allowingReadAccessToURL:`；`0x100ab66d8` `evaluateJavaScript:completionHandler:`。

2. **Markdown 的转换 JS、标题目录抽取规则和安全降级策略已可完整还原。**
   * 证据（完整脚本 C 字符串起点）：`0x1009a99a0`：
     ```js
     function renderReadOnlyMarkdown(source) {
       const escape = s => String(s).replace(/[&<>\"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','\"':'&quot;'}[c]));
       const renderer = new marked.Renderer();
       const headings = []; let headingIndex = 0;
       renderer.heading = function(token) {
         const title = tokens => tokens.map(t => t.tokens ? title(t.tokens) : (t.text || '')).join('');
         const id = 'jingye-heading-' + headingIndex++;
         if (headings.length < 6000) headings.push({title: title(token.tokens), path: 'document.html', fragment: id, depth: token.depth - 1});
         return '<h' + token.depth + ' id="' + id + '">' + this.parser.parseInline(token.tokens) + '</h' + token.depth + '>';
       };
       renderer.html = token => escape(token.text);
       renderer.link = function(token) { return this.parser.parseInline(token.tokens); };
       renderer.image = token => '<span>' + escape(token.text || '') + '</span>';
       const body = marked.parse(source, {renderer, gfm: true, async: false});
       return {body, headings};
     }
     ```
   * 证据（函数名字符串）：`0x1009a9dc0` `renderReadOnlyMarkdown`；关键字节 `0x1009a9b86` 为 `headings.push`，`0x1009a9bb8` 为 `document.html`。
   * 解释：`gfm:true` 与 `async:false` 是直接脚本文字；heading 的 `depth` 存为 `token.depth - 1`，最多记录 6000 项；每个 heading 的 DOM id 为单调递增 `jingye-heading-N`。HTML 原文转义；链接只保留其 inline 文本（不产生 `<a>`）；图片只生成含 alt 文本的 `<span>`，不加载图片 URL。

3. **代码块与表格：解析能力来自 marked 的 GFM 默认 parser；应用自定义 renderer 没有重写 `code` 或 `table`。样式、最终 DOM/CSS、阅读布局尚未证实。**
   * 证据（资源代码）：`marked.umd.js` renderer dispatch 字节/文本包含 `case"code"`、`case"table"`，分别调用 `this.renderer.code(i)`、`this.renderer.table(i)`；同文件默认 image renderer 能生成 `<img>`，但 app 的 `renderer.image` 在 `0x1009a99a0` 明确覆盖为 `<span>`。
   * 解释：在该调用 `marked.parse(source,{renderer,gfm:true,async:false})` 范围内，代码块、表格保留 marked 默认 renderer；图片被 app 覆盖禁用；HTML/link 被 app 覆盖限制。**未证实**：app 后续是否加 CSS 隐藏/重排代码表格，是否存在额外 script/CSS 注入。

4. **Markdown 单文件导入存在 2 MiB 上限。**
   * 证据：`0x1009a94e0` 中文原文“Markdown 文件超过当前支持的 2 MiB 上限，请拆分后重试。”；`0x1009a9530` 英文同义文本 `The Markdown file exceeds the supported limit of 2 MiB. Split it and try again.`。

5. **Markdown 在书架预览路径中有专门分支；完整阅读入口/位置保存键仍未闭合。**
   * 证据：`0x1009b2f30` ASCII `BookPreviewMarkdown\0`。
   * 证据（全局进度写入设施）：`0x1009b9a10` `_TtC10txt_reader20ReaderProgressWriter`；`0x1009b9da0` `ReaderProgressJournal`；`0x1009b9dc0` `reader.progress-persistence`。
   * 解释：可确认 app 有统一阅读进度写入设施，不能仅凭名字断言 Markdown 保存字段是 scroll ratio、heading fragment 或 pixel offset。

### 三、受声明与资源证实的格式清单

1. **对外文件类型声明仅为 TXT/纯文本、PDF、EPUB、Markdown；未发现 AZW、AZW3、MOBI 的 Info.plist 文档声明。**
   * 证据（`Info.plist` 已解析）：`CFBundleDocumentTypes` 第 1 项 `TXT Text`，`LSItemContentTypes` 为 `public.plain-text`,`public.text`；第 2 项 `Read-only eBooks`，类型为 `com.adobe.pdf`,`org.idpf.epub-container`,`net.daringfireball.markdown`。
   * 证据（Markdown UTI 声明）：`UTImportedTypeDeclarations` 标识 `net.daringfireball.markdown`，扩展名数组仅 `["md"]`，MIME `text/markdown`。
   * 证据（产品文案）：`0x1009bbe20` `TXT · EPUB · PDF · Markdown`；`0x1009bc040` `TXT, EPUB, PDF, Markdown`。
   * 结论：**已证实宣称/注册格式：TXT、EPUB、PDF、Markdown（Markdown 扩展 `.md`）。AZW/AZW3/MOBI：未在 Info.plist 声明中出现，且本轮尚未在可用字符串中取得解析入口证据；“可实际打开”未证实，不能宣称支持。**

## 流程（仅由已证实部件拼合）

### PDF 流程
1. 系统按 `com.adobe.pdf` 文档类型交给 app（Info.plist 证据见上）。
2. Readium `PDFParser` / PDFDocumentFactory 与 CGPDF/PDFKit 文档服务存在，且 Readium 带 positions/TOC 服务类型（地址见 PDF 结论 2、5）。
3. app 自有 `ReadOnlyPDFView` 与 Coordinator；PDFKit `PDFView`、`PDFDocument` 已链接，且 PDFView 配置/跳转 selector 已存在（PDF 结论 1、3、4）。
4. `PDFViewPageChangedNotification`、currentPage/pageCount/goToPage:/goToDestination: 是已链接能力；从通知到 `ReaderProgressWriter` 的实际调用链**未证实**。

### Markdown 流程
1. 系统按 Markdown UTI/`.md` 接收；导入前应用 2 MiB 上限（地址 `0x1009a94e0/0x1009a9530`）。
2. WebView 加载 app 内 `MarkdownEngine/marked.umd.js`；调用 `renderReadOnlyMarkdown(source)`，其执行 `marked.parse`（地址 `0x1009a99a0`）并返回 `body, headings`。
3. 标题 DOM id 是 `jingye-heading-N`，目录条目路径固定 `document.html`、fragment 为该 id、depth 为原始 h1..h6 深度减一；HTML/链接/图片使用上述受限 renderer。
4. `body` 如何装入 HTML、滚动/分页方式、目录点击怎样调用 WebView、位置如何恢复/持久化：**未证实**。

## 未证实清单（禁止据此下结论）

* PDF `displayMode`、`displayDirection`、`autoScales` 的调用点和实参；单/双页、连续/分页、背景/边距、旋转适配。
* PDF 是否进入 app 的 pageCurl/UIPageViewController 路径；手势/翻页的 PDF 专用实现。
* PDF 当前页/总页数到 0..1 progression 的准确公式、持久化 key、恢复及跳页 UI；`goToPage:`/`goToDestination:` 的确切调用路径。
* PDF outline 的 app 侧树遍历、是否在目录界面显示、点击后目标页/目标坐标定位。
* Markdown 最终 HTML 模板、主题 CSS、字体、滚动或分页布局；标题目录显示/点击桥接；位置保存字段、恢复算法。
* AZW/AZW3/MOBI 的“实际可打开”能力：尚没有解析器、UTI、扩展名或调用链证据。
