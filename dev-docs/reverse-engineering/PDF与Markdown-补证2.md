# 静页阅读 txt-reader 1.2.10：PDF 与 Markdown 补证 2

> 状态：已创建；以下内容仅记录经二进制/反汇编核验的事实。分析进行中，未证实项会明确标注检索范围。

## 新增闭合：Markdown 的目录定位与滚动进度 JS

### M1. 已证实：二进制内存在“按 fragment 定位”的 JS，定位动作是绝对纵向 `scrollTo`，不是 `location.hash` 或 `scrollIntoView`。

* 原始 C 字符串起点 `0x1009ab9b0`，直接字节/源码为：
  ```js
  if (targetFragment !== null) {
    const target = document.getElementById(targetFragment) || document.getElementsByName(targetFragment)[0];
    if (target) scrollTo(0, target.getBoundingClientRect().top + scrollY);
  }
  ```
* 数据流：输入变量 `targetFragment` → `getElementById`（失败再 `getElementsByName()[0]`）→ 目标相对视口 top 加当前 `scrollY` → `scrollTo(0, absoluteY)`。
* 与 Markdown renderer 的可连接事实：`0x1009a99a0` 生成 heading `id='jingye-heading-'+headingIndex++`，并输出 TOC 条目 `fragment:id`。因此该定位 JS **接受与 Markdown headings 相同语义的 fragment/DOM id**。但“Swift 的 TOC 点击一定调用此段”尚未证实：该 JS 同时可供 EPUB/HTML 等阅读路径复用。

### M2. 已证实：二进制内存在纵向滚动百分比计算，公式为 `clamp(scrollY / max(scrollHeight-innerHeight,0), 0,1)`。

* 原始 C 字符串 `0x1009acbe0`：
  ```js
  await new Promise(resolve => setTimeout(resolve, 20));
  const distance = Math.max(document.documentElement.scrollHeight - innerHeight, 0);
  return distance > 0 ? Math.min(Math.max(scrollY / distance, 0), 1) : 0;
  ```
* 事实：可滚动距离为 `document.documentElement.scrollHeight - innerHeight`，低限 0；有距离时将 `scrollY/distance` 截断到 `[0,1]`，无距离返回 `0`。
* **未证实**：该返回值由 Markdown 而非 EPUB/通用 Web 阅读路径调用；返回值是否被 `ReaderProgressWriter` 写入 `Book.progress` 或 `readingOffset`。检索范围：`cstring_addr.txt` 中该 JS 常量及 `ReaderProgressWriter`（`0x1009b9a10`），`full.asm` 的 Swift JS bridge 调用；尚未获得“脚本对象→writer 方法→Book 字段”连续指令链。

### M3. 已证实：外观重排脚本能按传入 `restoreFraction` 恢复纵向位置；恢复动作仍是 `scrollTo`。

* 脚本主体从 `0x1009ace00` 开始，先计算 `oldFraction=scrollY/max(scrollHeight-innerHeight,0)`；收尾 `0x1009af220` 原文：
  ```js
  if (restoreFraction !== null) {
    scrollTo(0, Math.max(document.documentElement.scrollHeight - innerHeight, 0) * restoreFraction);
  } else if (anchor && anchor !== body && anchor !== document.documentElement) {
    scrollBy(0, anchor.getBoundingClientRect().top - anchorTop);
  } else {
    scrollTo(0, Math.max(document.documentElement.scrollHeight - innerHeight, 0) * oldFraction);
  }
  ```
* 事实：非空 `restoreFraction` 优先级最高，恢复坐标为最大滚动距离乘该 fraction；未传入时尝试保持可见 anchor，否则保留重排前 fraction。
* **未证实**：该脚本的 `restoreFraction` 由持久化进度加载所得，以及其在 Markdown 首次装载时是否执行；检索范围同 M2。

### M4. 已证实：另有 fragment→绝对 Y 坐标查询脚本。

* `0x1009af850` 原文：
  ```js
  const target = document.getElementById(fragment) || document.getElementsByName(fragment)[0];
  return target ? Math.max(0, target.getBoundingClientRect().top + scrollY) : 0;
  ```
* 事实：返回 fragment 对应元素的绝对纵向坐标，找不到返回 0。它与 M1 的元素解析规则相同。
* **未证实**：此函数用于 Markdown TOC 点击、阅读恢复、注释还是其它文档类型；静态素材没有将 Swift 调用点及 `fragment` 实参闭合。

## PDF：本轮复核与未闭合边界

### P1. 已证实：`ReadOnlyPDFView` 内没有 `usePageViewController:withViewOptions:` selector 字节，亦没有 `pageShadowsEnabled` / `displaysPageBreaks` selector 字节。

* 全二进制精确 NUL 终止字符串扫描结果：`usePageViewController:withViewOptions:`、`pageShadowsEnabled`、`displaysPageBreaks` 均为 0 个匹配；因此不存在这些 ObjC selector 作为本 Mach-O 的静态 selector 名。
* 这比“在 ReadOnlyPDFView 范围未见调用”更强：就该脱壳二进制而言，没有直接发送上述 selector 的代码可供调用。
* **限制**：不能由“不存在 selector”断言 PDFKit 内部永远不使用 page view controller；只能证实 app 自身没有直接调用这个 PDFView 开关。

### P2. 已证实：`ReadOnlyPDFView` 创建配置仍仅能确定四个 PDFKit 调用；本轮未取得背景/边距/旋转设置调用。

* `0x1000783d4..0x100078420`：依次加载 selref 并经 `objc_msgSend` 向同一 `x24`（新建 PDFView）发送：`setAutoScales:`（`w2=1`）、`setDisplayMode:`（`w2=1`）、`setDisplayDirection:`（`x2=0`）、`setDocument:`（`x2=[x27]`）。调用指令均为 `bl 0x100976964`（经重定位标注为 `sym.imp.objc_msgSend`）。
* 对 `backgroundColor`：虽有 selector 原文 `0x100ab4e46`，但没有取得将该 selector 与 `0x1000781c4..0x100078768` 的 PDFView 对象相连的 `objc_msgSend` 指令；`pageBreakMargins`、旋转相关 setter 也未在该路径得到已解调用。
* **未证实**：PDFView 背景、页面阴影、页间距、显示 page break、旋转处理的实际配置。检索范围：完整 `0x1000781c4..0x100079620` 解码、全文件 ObjC selector NUL 字符串扫描。

### P3. 已证实：该包装函数内确实建立了 NotificationCenter 的 block observer；但无法把传入 name 参数从当前已解指令精确绑定到 `PDFViewPageChangedNotification`。

* block 构造：`0x1000784d8..0x100078514` 设置 block invoke 为 `0x1000c2274` 并 `bl _Block_copy`；随后 `0x1000785cc..0x1000785dc` 调用 Dispatch queue 的 `async` 变体，将 block 送到队列。
* NotificationCenter 注册调用：`0x1000786e0` 先向 `NotificationCenter.default` 取对象；`0x100078710..0x100078738` 最终 `bl objc_msgSend`，寄存器为 `x0=x19`（NotificationCenter 对象）、`x2=x20`、`x3=[selref @ 0x100b64db98]`、`x4=[global]`、`x5=x26`。这与 `addObserver:selector:name:object:` 的五参消息形状一致，但 **selector/value 的 chained-fixup 高层解名尚未完成**，故不能把它写成已证实的 `addObserver:selector:name:object:`，更不能断言 `name=PDFViewPageChangedNotification`。
* 通知常量本身的导入符号已存在：`rabin2 -i` 显示 `PDFViewPageChangedNotification` 为 `FUNC` 导入（索引 2896）。但导入存在不等于上述调用使用了它。
* 回调 `0x1000c2274` 的具体业务及其与进度写入器关系：**未证实**。检索范围：`0x100078454..0x100078768`、block invoke `0x1000c2274`，以及整个 Mach-O 的 chained fixups/导入 bind；未取得 `currentPage`、`pageCount`、`ReaderProgressWriter` 的已解连续调用。

### P4. PDF 进度、恢复、目录、选区/批注结论仍为“未证实”。

* selector 原文存在但没有闭合调用链：`currentPage` `0x100ab62ac`、`pageCount` `0x100ab76c0`、`indexForPage:` `0x100ab6ae2`、`goToPage:` `0x100ab69ec`、`goToDestination:` `0x100ab69db`、`outlineRoot` `0x100ab7687`、`numberOfChildren` `0x100ab75de`、`childAtIndex:` `0x100ab5e95`、`destination` `0x100ab63a5`。
* PDF API 类/低层符号亦仍只是依赖证据：`PDFSelection`/`PDFAnnotation` 类导入，`CGPDFDocumentGetOutline` 导入（stub `0x1009763ac`）。本轮没有获得 `selectionForWordAtPoint:`、`addAnnotation:`、`removeAnnotation:` 的 selector 字节匹配，也没有得到它们与阅读器对象的调用。
* 故无法证实：页数公式、写入 `Book.progress` 或 `readingOffset`、重开传给 `goToPage:` 的实参来源、目录递归/点击跳转、PDF 的选区/高亮/翻译。

## Markdown 装载与桥接：本轮结论

### M5. HTML 模板和 CSP 已证实；实际 `WKWebView` 装载 API 未证实。

* 模板起点 `0x1009a9de0`；既有直接字节包括 `<!doctype html><html><head><meta charset="utf-8">`、viewport 以及 CSP：`default-src 'none'; style-src 'unsafe-inline'; font-src file:; base-uri 'none'; form-action 'none'`。
* ObjC selector 原文存在：`loadHTMLString:baseURL:`=`0x100ab73cb`，`loadFileURL:allowingReadAccessToURL:`=`0x100ab73a6`，`evaluateJavaScript:completionHandler:`=`0x100ab66d8`。
* **未证实**：Markdown 路径实际选择了哪个装载 API、baseURL/read-access URL 是什么、`body` 如何与模板拼接、`renderReadOnlyMarkdown` 返回对象如何由 Swift 的 `evaluateJavaScript` 解析。检索范围：`full.asm`、`cstring_addr.txt`、模板和 selector 对应全二进制节区；由于 ObjC selref 使用 chained fixups，尚未获得同时具有 receiver/selector/实参的可复核调用点。

### M6. WKUserContentController 配置未证实。

* `WKWebView`、`WKWebViewConfiguration`、`WKUserScript` 为链接导入（既有报告），但本轮未获得 `WKUserContentController` 类名/selector 与 Markdown 装载路径相连的指令。
* CSP 是 HTML meta 中的应用层限制，不等于 WKWebView 的 user-script/controller 配置。

## 可直接实现的、已证实的 Markdown 位置算法（仅算法，不把调用者归因给 Markdown UI）

```c
// 来自 0x1009acbe0
float scrollProgress(WebDocument d) {
    float distance = max(d.documentElement.scrollHeight - innerHeight, 0);
    return distance > 0 ? clamp(scrollY / distance, 0, 1) : 0;
}

// 来自 0x1009ab9b0
void gotoFragment(const char *id) {
    Element *e = document.getElementById(id) ?: document.getElementsByName(id)[0];
    if (e) scrollTo(0, e.getBoundingClientRect().top + scrollY);
}

// 来自 0x1009af220
void restoreFraction(float f) {
    scrollTo(0, max(document.documentElement.scrollHeight-innerHeight, 0)*f);
}
```

> 边界：这些 JS 字符串已证实在 app 二进制；尚未证实其调用者必为 Markdown 而非通用 Web/EPUB 阅读器，及其返回/传入值是否流向 `ReaderProgressWriter`。

## 待验证项与下一步

1. 解析 `LC_DYLD_CHAINED_FIXUPS`，为 ObjC selref 和 notification/name 常量还原真实地址；重点闭合 `0x100078710..0x100078738` 的 selector、name、object 和 block invoke `0x1000c2274`。
2. 以 `currentPage/pageCount/indexForPage:/goToPage:/goToDestination:` 对应 selref 建反向引用；仅在同一基本块恢复 receiver/实参后写进度、恢复和目录结论。
3. 对 `ReaderProgressWriter` 的 Swift metadata/method descriptor 建 xref，从 writer 反推各阅读器调用点，确定 PDF/Markdown 是否写 Book 的哪一个字段。
4. 反查 `0x1009a9de0`、`0x1009a99a0`、`0x1009ab9b0`、`0x1009acbe0` 的 ADRP+ADD materialization 和 `WKWebView` bridge，区分 Markdown 与 EPUB 共用脚本，并闭合 headings JSON→TOC UI→fragment 注入链。
