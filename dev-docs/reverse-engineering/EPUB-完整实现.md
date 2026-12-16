# 静页阅读 1.2.10：EPUB 阅读完整实现（可取证部分）

> 取证口径：二进制 `txt-reader` 为 arm64 Mach-O，`vaddr = 0x100000000 + fileoff`。以下“事实”均限定为能由 C-string 原始字节、已给全量反汇编索引或导入 ObjC selector 证明的内容；不能从现有材料闭环的地方明确写为**未证实**，不补写实现。

## 结论

1. **EPUB 显示主链不是 Readium Navigator 的现成分页，而是 app 私有 `EPUBPagingController` / `EPUBPageController` 驱动的 WKWebView 横向 CSS 多栏分页。**Readium 的 `NCXParser`、`NavigationDocumentParser` 和 OPF spine XPath 证明它解析 EPUB 出版物与导航；私有控制器、注入脚本与 `scrollTo(page*width,0)` 证明显示/逐页定位由 app 自己完成。
2. **章内页数由 JS 可见内容最右端计算，而非 `scrollWidth/pageWidth`。**精确公式为 `max(1, ceil((contentRight - 1) / pageWidth))`；随后写入 1 px 的透明 extent，保证末页 `scrollTo` 不被 WebKit 截断。
3. **章节切换、跨章滑动、TOC 点击至 `(spineIndex,page)` 的 Swift 控制流尚未从当前二进制材料逐指令恢复。**可以确证：每章分页页对象持有 `section/resources/viewport/pageID/requestedPage/initialLocation` 等字段名，且有 `EPUBPagingController`；但不能把字段存在误写成“按章各一个 WKWebView”或“相邻章必预载”。
4. **目录标题页内解析脚本已完整可证：TOC fragment → DOM id/name → 元素横向坐标/页宽取 `floor`；若失效则 h1/h2/h3/role=heading；再退化到 document.title/fallback/sectionLabel，并过滤技术文件名。**这证明章内标题与页号映射，不足以证明 Swift 侧 nav/NCX 项如何转换/持久化。
5. **卷曲使用系统 `UIPageViewController` 的 page-curl 通道，EPUB 页有 `curlSnapshot` / `frontPreview` / `onSnapshotReady`，并有 `EPUBBackPageController(front,mirror)`。**二进制还导入 `WKSnapshotConfiguration`、`takeSnapshotWithConfiguration:completionHandler:`、`UIGraphicsImageRenderer`、`renderInContext:`；但本次无法把任一 selector 调用点归属到 EPUB，因此截图 API 的实际优先级/条件为**未证实**。
6. **可确认的阅读持久化 key 很少；字体、字号、行距、边距、翻页模式等“默认值”没有在当前可取证常量中恢复，均未证实。**不要把 UI 文案或 CSS 默认值混同为 UserDefaults 默认值。
7. **支持 AZW/AZW3/MOBI：文件格式枚举的连续原始字节确实包含三者。**仅凭枚举字符串不能证明其实际解码/阅读管线完整可用。

---

## 1. 出版物、spine、章节与页列表

### 1.1 Readium 解析层（事实）

**证据（C-string）：**

```text
0x1009d54a0  _TtC15ReadiumStreamer9NCXParser
0x1009d54c0  _TtC15ReadiumStreamer24NavigationDocumentParser
0x1009d4dc0  /opf:package/opf:readingOrder|/opf:package/opf:spine
0x1009d5770  /opf:package/opf:spine/opf:itemref
0x1009d58c0/0x1009d58e0/0x1009d5900  page-spread-left/right/center
```

**解释：**`NCXParser`、`NavigationDocumentParser` 与上述 OPF XPath 共同证明二进制包含 Readium Streamer 对 NCX、导航文档及 OPF `readingOrder/spine/itemref` 的解析代码。它证明 EPUB 的可读顺序来自 OPF spine/readingOrder，目录候选来自 nav/NCX；它**不证明** app Swift 层的具体 `Publication` 调用点、spine item 模型字段或 nav/NCX 的优先级。

### 1.2 app 显示层对象（事实）

```text
0x1009b2fe0  _TtCV10txt_reader13PagedEPUBView11Coordinator
0x1009b3380  _TtC10txt_reader20EPUBPagingController
0x1009b3520  _TtC10txt_reader18EPUBPageController
0x1009b3730  _TtC10txt_reader22EPUBBackPageController
0x1009b6d30  txt_reader.EPUBPagingController
0x1009b46f0  txt_reader.EPUBBackPageController
0x1009b4790  txt_reader.EPUBPageController
```

`r2 px` 对 `0x1009b35a0` 的原始字节还连续给出 EPUB 页状态字段：

```text
0x1009b35b0  617070656172616e636550656e64696e6700  appearancePending\0
0x1009b35c1  736e617073686f7450656e64696e6700      snapshotPending\0
0x1009b35d2  6375726c536e617073686f7400            curlSnapshot\0
0x1009b35f0  66726f6e745072657669657700            frontPreview\0
0x1009b3610  72656e64657247656e65726174696f6e00    renderGeneration\0
0x1009b3630  636861707465725469746c654c6162656c00  chapterTitleLabel\0
0x1009b3642  7061676500                              page\0
0x1009b3650  70726573657276696e6756697369626c655061676500 preservingVisiblePage\0
0x1009b3665  6e6565647346726573685061676500        needsFreshPage\0
```

另由用户提供的字段表可复核同一 EPUB 对象簇内名称：`section`、`resources`、`viewport`、`pageID`、`requestedPage`、`initialLocation`、`displayedPageID`、`displayedSortKey`、`styleCacheKey`。字段名只能证明对象保存这些状态；对象内存偏移、所有权和调用顺序**未证实**。

### 1.3 spine item 如何加载、href/fragment 如何处理（边界）

**已证实的章内 fragment 处理**见第 4 节：JS 使用 `document.getElementById(fragment) || document.getElementsByName(fragment)[0]`，并把元素横向坐标换算成页号。

**未证实：**

* 每个 spine item 是否各有一个长期存活的 `WKWebView`；
* `EPUBPagingController` 是否以一个 `WKWebView` 复用加载当前章，或同时保留多个章；
* spine href 在 Swift/Readium 资源层的解析、URL 编码、相对路径、`#fragment` 拆分实现；
* 页列表在 Swift 中是 `[EPUBPageController]`、惰性索引，还是由 WebView 直接按页定位。

现有字符串/类名不能成为上述实现细节的证据。

---

## 2. 分页脚本：参数、返回值、定位与页数

### 2.1 CSS 分页入口与参数（事实）

**证据：`0x1009b5630`，原始 C-string。**开头字节/源码包含：

```js
if (typeof viewportWidth === 'number' && typeof viewportHeight === 'number') {
  for (let attempt = 0; attempt < 40; attempt++) {
    if (Math.abs(innerWidth - viewportWidth) < 1 &&
        Math.abs(innerHeight - viewportHeight) < 1) break;
    await new Promise(resolve => setTimeout(resolve, 50));
  }
  if (Math.abs(innerWidth - viewportWidth) >= 1 ||
      Math.abs(innerHeight - viewportHeight) >= 1) {
    throw new Error('EPUB viewport has not settled');
  }
}
const pageWidth = typeof viewportWidth === 'number' ? viewportWidth : innerWidth;
const canvasHeight = typeof viewportHeight === 'number' ? viewportHeight : innerHeight;
window.jingyeEPUBPageWidth = pageWidth;
const pageTop = typeof topPadding === 'number' ? topPadding : 32;
const pageBottom = typeof bottomPadding === 'number' ? bottomPadding : 12;
const pageHeight = Math.max(canvasHeight - pageTop - pageBottom, 1);
```

同一字符串的 CSS 插值：

```css
body {
 width:${pageWidth}px!important;
 max-height:${pageHeight}px!important; height:${pageHeight}px!important;
 margin:${pageTop}px 0 ${pageBottom}px!important;
 padding:0 ${sidePadding}px!important;
 column-width:${Math.max(pageWidth - 2 * sidePadding, 1)}px!important;
 column-gap:${2 * sidePadding}px!important;
 column-fill:auto!important;
}
img,svg,video { max-height:${pageHeight}px!important; object-fit:contain; }
h1,h2,h3,h4,h5,h6 { break-after:avoid; }
p { orphans:2; widows:2; }
```

**结论：**调用 JS 时可传入 `viewportWidth`、`viewportHeight`、`topPadding`、`bottomPadding`、`sidePadding`。width/height 缺失退回 `innerWidth/innerHeight`；top/bottom 缺失退回 CSS px `32/12`；`sidePadding` 在脚本中无 fallback，调用端若不传将按 JS 插值结果执行，调用端保障与实际值**未证实**。

**Swift 参数来源未证实。**当前材料没有已定位的 Swift 函数、`CGRect` 访问指令或 settings-key xref 将这些参数可靠关联到 window bounds、safe area、设置项或常量；不能声称取自任何一者。

### 2.2 页数的精确算法与返回值（事实）

**证据：`0x1009b6500`，原文：**

```js
await new Promise(resolve => setTimeout(resolve, 30));
// Count the last visible text/media fragment, rather than those layout-only columns.
let contentRight = 0;
const include = rect => {
  if (rect.width > 0 && rect.height > 0) contentRight = Math.max(contentRight, rect.right + scrollX);
};
// TreeWalker 遍历可见且非空文本 Range；随后遍历：
for (const media of document.body.querySelectorAll('img,svg,video,canvas,object,iframe,hr')) {
  ... include(media.getBoundingClientRect());
}
const count = Math.max(1, Math.ceil((contentRight - 1) / pageWidth));
const extent = document.createElementNS('http://www.w3.org/1999/xhtml', 'div');
extent.id = 'jingye-epub-extent';
extent.style.cssText = `position:absolute!important;left:${count * pageWidth - 1}px!important;top:0!important;width:1px!important;height:1px!important;opacity:0!important;pointer-events:none!important;`;
document.documentElement.appendChild(extent);
document.documentElement.getBoundingClientRect();
return count;
```

因此函数**返回整数 `count`**；`contentRight` 是可见 text range 与可见 media rect 的最大 `right + scrollX`，排除 `script/style/noscript/template/[hidden]/[data-jingye-search]/[data-jingye-annotation]`。透明 extent 位于 `count*pageWidth-1`，使最后页 `scrollTo((count-1)*pageWidth,0)` 不被浏览器可滚动范围 clamp。

### 2.3 定位脚本、校验失败（事实）

**证据一：`0x1009b48d0` 字节对应：**

```js
scrollTo(page * (window.jingyeEPUBPageWidth || innerWidth), 0); return true;
```

**证据二：`0x1009b3950` 原文：**

```js
window.jingyeViewportAlignment = generation;
const width = typeof viewportWidth === 'number' ? viewportWidth :
  (window.jingyeEPUBPageWidth || innerWidth);
const matchesViewport = () =>
 (typeof viewportWidth !== 'number' || Math.abs(innerWidth - viewportWidth) < 1) &&
 (typeof viewportHeight !== 'number' || Math.abs(innerHeight - viewportHeight) < 1);
for (let attempt = 0; attempt < 40; attempt++) {
 if (window.jingyeViewportAlignment !== generation) return false;
 if (!matchesViewport()) { await new Promise(resolve => setTimeout(resolve, 50)); continue; }
 if (Math.abs(scrollX - page * width) >= 1 || Math.abs(scrollY) >= 1) scrollTo(page * width, 0);
 await new Promise(resolve => setTimeout(resolve, 30));
 if (window.jingyeViewportAlignment !== generation) return false;
 if (matchesViewport() && Math.abs(scrollX - page * width) < 1 && Math.abs(scrollY) < 1) return true;
}
throw new Error('EPUB page viewport is not aligned');
```

另有校验表达式（`js_strings.txt`）：

```js
return Math.abs(scrollX - page * (window.jingyeEPUBPageWidth || innerWidth)) < 1;
```

**结论：**定位成功返回 `true`；新 generation 抢占返回 `false`；在 40 次（每次 viewport 不匹配等 50 ms，设置后等 30 ms）仍不能使 `scrollX` 误差 `<1` 且 `scrollY` 误差 `<1` 时抛 `Error('EPUB page viewport is not aligned')`。Swift 对 `false` 或 throw 的捕获、重试、回退 UI **未证实**。

---

## 3. 章节切换、跨章节翻动与转场

### 3.1 可确证的卷曲容器/状态

```text
0x1009c0b20  _TtCV10txt_reader18PageCurlReaderView11Coordinator
0x1009c0a70  _TtC10txt_reader29ReaderCurlContainerController
0x1009c0fc0  _TtC10txt_reader22PageCurlPageController
0x1009c0fe9  pageID
0x1009c1004  pageView
0x1009c0b8f  isInteracting
0x1009c0b9d  isTapLocked
0x1009c0c7e  preparedFronts
0x1009c0c8d  preparedBacks
0x1009c0ca0  frontPreparationScheduled
0x1009c0cba  pendingColdTurn
0x1009c0cd0  pendingLogicalDirection
0x1009c0cf0  pendingGestureTarget
0x1009c0d50  nativeTransitionActive
0x1009c0df0  needsForegroundPagerRebuild
0x1009c0e70  suspendedPagingGestures
0x1009c0af0  rotationSnapshot
```

UIKit ObjC 元数据/导入 selector：

```text
initWithTransitionStyle:navigationOrientation:options:
setDoubleSided:
setDataSource:
setDelegate:
setViewControllers:direction:animated:completion:
UIPageViewControllerDataSource
UIPageViewControllerDelegate
pageViewController:spineLocationForInterfaceOrientation:
```

**结论：**全局页转场使用 `UIPageViewController` 的 page-curl 接口，协调器有交互锁、正/反页预备、冷页等待、逻辑方向/目标和转场 ID 状态。`preparedFronts/Backs` 证明存在转场前表面预备，但**不能证明**“预加载相邻 EPUB chapter”：这些字段可用于相邻页、背面或非 EPUB 页面。

### 3.2 章节边界、上一/下一章、进度位置（未证实）

以下均未能从当前材料找到具体函数入口/分支/`bl` 调用链，故为**未证实**：

* 在本章第 0 页向前或本章末页向后时，控制器如何选相邻 spine item；
* 是手势、点击区、TOC，还是自动阅读触发章节切换；
* 是否并行预加载前后章节；
* `initialLocation` / `requestedPage` / `displayedPageID` / `displayedSortKey` 的具体持久化格式、写库时机与跨章恢复算法；
* `UIPageViewControllerDataSource` 的 before/after 边界 nil 分支及实际 delegate completion；
* `UIPageViewController` 的 transitionStyle/navigationOrientation/spineLocation/isDoubleSided 的具体常量值。

因此不能根据类名输出“完整跨章状态机”。可写的、且不超出证据的轮廓如下：

```swift
// 仅字段关系/接口可证；所有 chapter boundary 条件均未证实。
func requestPage(pageID: Any, direction: Any) {
    coordinator.pendingLogicalDirection = direction
    coordinator.pendingGestureTarget = pageID
    coordinator.isTapLocked = true
    // preparedFronts / preparedBacks / pendingColdTurn 表明存在准备路径；具体调用未证实。
}
// 成功后 displayedPageID/displayedSortKey 的提交点未证实。
```

---

## 4. TOC、href/fragment、页内当前标题

### 4.1 Readium nav/NCX 到 app TOC（可证边界）

第 1.1 的 `NCXParser` 与 `NavigationDocumentParser` 确认解析能力；但没有取得 app 侧消费对象的函数地址，故以下流程**未证实**：nav/NCX item 的 title/href/fragment 如何映射为 `(spine chapter, page)`，点击 TOC 是否先加载资源再调用定位 JS，以及回退策略。

### 4.2 页内 title 算法（事实）

**证据：`0x1009b4020` C-string，关键原文：**

```js
const clean = value => (value || '').replace(/\s+/g, ' ').trim();
const technical = value =>
 /^(?:part|split|section|chapter|text|index)[_-]?\d+(?:[_-]\d+)?(?:\.x?html?)?$/i.test(clean(value));
const node = entry.fragment ? document.getElementById(entry.fragment) ||
  document.getElementsByName(entry.fragment)[0] : null;
const entryPage = node ? Math.floor((node.getBoundingClientRect().left + scrollX) /
  (window.jingyeEPUBPageWidth || innerWidth)) : 0;
if (entryPage <= page && entryPage >= selectedPage) {
  selected = entry.title; selectedPage = entryPage;
}
for (const node of document.querySelectorAll('h1,h2,h3,[role="heading"]')) {
  const entryPage = Math.floor((node.getBoundingClientRect().left + scrollX) /
    (window.jingyeEPUBPageWidth || innerWidth));
  ...
}
for (const value of [document.title, fallback])
  if (clean(value) && !technical(value)) return clean(value);
```

**结论：**输入 TOC entry 至少有 `title` 与 `fragment`；fragment 指向 id 或 name。其页号为横向 rect 的 `left+scrollX` 除以 page width 后 `floor`。选择不大于当前 `page` 且页号最大的 title；TOC 不可用时扫描 heading；最后从 `document.title/fallback` 选择非 technical 名。技术过滤正则排除如 `part-1`、`chapter_01.xhtml`、`text-02.html`。

### 4.3 `epub.chapterTitle` 与 `chapterTitleLabel`

```text
0x1009b2db0  657075622e636861707465725469746c6500  epub.chapterTitle\0
0x1009b3630  636861707465725469746c654c6162656c00  chapterTitleLabel\0
0x1009bffb0  reader.chapterTitle
```

**事实：**三者均为原始 C-string；`chapterTitleLabel` 位于 `EPUBPageController` 字符串簇中（紧邻 `renderGeneration/page/preservingVisiblePage`），所以该类确有一个同名字段/属性标识。

**未证实：**`epub.chapterTitle` 是 UserDefaults key、JS bridge message 名、accessibility 标识或模型字段；`chapterTitleLabel` 接收第 4.2 返回标题的调用点；以及 UI 显示/更新时机。不能仅以同名推定数据流。

---

## 5. EPUB 卷曲、快照与夜间调暗

### 5.1 快照/背页模型（事实）

```text
0x1009b35c2  snapshotPending
0x1009b35d2  curlSnapshot
0x1009b35f0  frontPreview
0x1009b36c8  onSnapshotReady
0x1009b3730  _TtC10txt_reader22EPUBBackPageController
0x1009b3759  front
0x1009b375f  mirror
0x1009b2fa0  EPUBReopenSnapshotCache
```

并且导入表中存在：

```text
_OBJC_CLASS_$_WKSnapshotConfiguration
selector takeSnapshotWithConfiguration:completionHandler:
_OBJC_CLASS_$_UIGraphicsImageRenderer
selector imageWithActions:
selector renderInContext:
_OBJC_CLASS_$_UIImageView
```

**结论：**EPUB 页面对象具有“快照等待 → curlSnapshot/frontPreview → 快照就绪回调”的明确命名设计；背页控制器有 `front`/`mirror` 两个表面字段，说明卷曲背面不是裸页面 ID。`EPUBReopenSnapshotCache` 进一步证明存在“重开快照”缓存命名。

**截图 API 选择未证实：**虽然二进制同时具备 WK takeSnapshot、UIGraphicsImageRenderer 和 layer `renderInContext:`，但未取得 selector-ref 到 `EPUBPageController` 方法的交叉引用；不能声称程序“使用 takeSnapshot”或“fallback 到 renderer/layer”。

### 5.2 系统卷曲和夜间暗层（事实）

```text
0x1009c0920  ...ReaderPageCurlDimmingView
0x1009c0970  ...ReaderPageCurlBackSurface
0x1009c09c0  ...ReaderPageCurlBackController
0x1009c0eb0  curlDimmingView
0x1009c0ec0  curlDimmingActive
0x1009c0ee0  nightCurlDimmingAlpha
```

`r2 px @ 0x1009c0e90` 原始字节：

```text
0x1009c0ea0  757265494473006375726c44696d6d696e675669657700  ...curlDimmingView\0
0x1009c0ec0  6375726c44696d6d696e6741637469766500              curlDimmingActive\0
0x1009c0ee0  6e696768744375726c44696d6d696e67416c70686100      nightCurlDimmingAlpha\0
```

**结论：**卷曲协调器包含独立 DimmingView、启用标识与夜间 alpha 字段。实际 alpha 数值、何时判定夜间、是否施加在 front/back/mirror，以及动画曲线均**未证实**。

---

## 6. `reader.*` 阅读设置键与默认值

### 6.1 确实存在的持久化键（字节证据）

`r2 px @ 0x1009b9a80`：

```text
0x1009b9a90  7265616465722e73657474696e67732e763100             reader.settings.v1\0
0x1009b9ab0  7265616465722e73657474696e67732e6279466f726d61742e763100 reader.settings.byFormat.v1\0
0x1009b9b10  7265616465722e66697273744c696e65496e64656e744368617261637465727300 reader.firstLineIndentCharacters\0
0x1009b9b80  7265616465722e73686f7752656164696e6753746174757342617200 reader.showReadingStatusBar\0
0x1009b9bc0  7265616465722e73686f7752656164696e6750726f677265737300 reader.showReadingProgress\0
0x1009b9be0  7265616465722e6c696768744261636b67726f756e6448657800 reader.lightBackgroundHex\0
0x1009b9c20  7265616465722e6e696768744261636b67726f756e6448657800 reader.nightBackgroundHex\0
0x1009b9ca0  7265616465722e6461795465787448657800 reader.dayTextHex\0
0x1009b9cc0  7265616465722e6e696768745465787448657800 reader.nightTextHex\0
0x1009b9dc0  7265616465722e70726f67726573732d70657273697374656e636500 reader.progress-persistence\0
```

另有：

```text
0x1009b2990  reader.epub.autoReadingInterval
0x1009b29b0  reader.epub.autoScrollSpeed
0x1009ba730  reader.brightness.followSystem
0x1009ba750  reader.brightness.pageLevel
0x1009bbc50  reader.epub-cover-images
0x1009bfa90  reader.autoReadingInterval
0x1009bfab0  reader.autoScrollSpeed
```

### 6.2 与 EPUB 排版存在直接证据的非 `reader.*` 字段

```text
0x1009b9ad0 paragraphSpacing
0x1009b9af0 characterSpacing
0x1009b9b40 firstLineIndentCharacters
0x1009ab6c0  body{--jingye-epub-first-line-indent:
0x1009ab730  :where(p){text-indent:calc(...);text-align:var(--jingye-epub-paragraph-align,justify)
0x1009ab8b0 @font-face{font-family:JingyeReaderFont;src:url('
0x1009c04b0 ReaderLineSpacing.
0x1009c0730 ReaderMarginSlider
0x1009c05f0 Scroll vertically to read
```

这些字符串证明 EPUB 注入样式控制首行缩进、段落对齐、字体、字号/行高（CSS 字符串中存在 `font-size`/`line-height`）、段距及边距 UI；但**没有恢复出它们分别对应的 `reader.*` key，更没有恢复默认数值**。

### 6.3 默认值结论

* **唯一可作为脚本默认值的数值：**分页 CSS 的 `topPadding=32`、`bottomPadding=12`（`0x1009b5630`）。这不是已证实的“阅读设置持久化默认值”。
* `reader.*` 的字体、字号、行距、首行缩进、段落对齐、边距、背景、翻页/滚动模式的**默认值均未证实**。当前对象/字符串材料没有将 `UserDefaults` 读取调用与数值常量绑定；不得编造。
* “Scroll vertically to read”（`0x1009c05f0`）是 UI 文案，证明存在垂直阅读选项的文案，**不证明**它的 key、枚举值、EPUB 是否采用或默认是否开启。

---

## 7. AZW/AZW3/MOBI

**证据：`r2 px @ 0x1009a8970`：**

```text
0x1009a8970  5854005044460045505542004d44004d4f424900415a5700415a573300
             XT\0PDF\0EPUB\0MD\0MOBI\0AZW\0AZW3\0
```

且 C-string 地址表为：

```text
0x1009a897f MOBI
0x1009a8984 AZW
0x1009a8988 AZW3
```

**结论：**应用二进制的格式字符串/枚举包含 MOBI、AZW、AZW3，故“格式识别层声明支持”成立。解码器、导入分支、DRM 行为、能否实际阅读及是否转 EPUB 的调用链本次**未证实**；不能升级为“完整支持已验证”。

---

## 关键流程伪代码（严格标注证据边界）

```swift
// Readium spine/nav/NCX 的解析能力：已证实（第 1.1）。
// app 如何把它们接入下列对象：未证实。
struct ChapterLocation { let spineIndex: Int; let fragment: String? } // 推导性占位，非原样类型

func paginateCurrentChapterJS(viewportWidth: Double?, viewportHeight: Double?,
                              topPadding: Double?, bottomPadding: Double?, sidePadding: Double) async throws -> Int {
    // 已证实脚本 0x1009b5630：等 viewport（最多 40*50ms），写 column CSS。
    // 已证实 0x1009b6500：枚举可见 text/media，返回 count。
    let count = try await evaluatePaginationScript(...)
    return count
}

func alignPageJS(_ page: Int, generation: Int, viewport: CGSize?) async throws -> Bool {
    // 已证实 0x1009b3950：generation 变化 -> false；成功 -> true；超时 throw。
    return try await evaluateAlignmentScript(...)
}

func chapterTitleJS(tocEntries: [/* title, fragment */], page: Int,
                    fallback: String?) -> String? {
    // 已证实 0x1009b4020：fragment id/name 的 left+scrollX/pageWidth floor；
    // TOC -> headings -> document.title/fallback/sectionLabel，并过滤 technical 名。
    fatalError("JS 内实现；Swift 调用点未证实")
}

// 下列仅是由字段名/系统接口限定的状态形状；不是已还原的原程序方法体。
func beginCurl(target: Any, direction: Any) {
    coordinator.isTapLocked = true                 // 字段存在：0x1009c0b9d
    coordinator.pendingGestureTarget = target      // 字段存在：0x1009c0cf0
    coordinator.pendingLogicalDirection = direction// 字段存在：0x1009c0cd0
    // preparedFronts/preparedBacks、snapshotPending/curlSnapshot/onSnapshotReady 均存在；
    // 具体编排、相邻章节与 completion 提交未证实。
}
```

## 未证实清单 / 下一步

1. 针对 `WKWebView.load*`、`evaluateJavaScript:completionHandler:`、`takeSnapshotWithConfiguration:` 构造 selector-ref → objc_msgSend xref；这是获得“每个 spine item 怎样加载、截图究竟用哪个 API”的必要条件。
2. 从 Swift 类型 metadata/vtable 反查 `EPUBPagingController`、`EPUBPageController` 方法体，建立字段 offset 表；再恢复 `section/resources/viewport/requestedPage/initialLocation` 的读写点。
3. 以 `ReadiumStreamer` 的 Publication/Locator/nav item 方法调用为锚，提取 OPF href 到 app chapter ID、fragment 到页号的桥接函数。
4. 以 `setViewControllers:direction:animated:completion:`、`UIPageViewControllerDataSource` delegate selector-ref 为锚，恢复跨章 before/after、转场完成、进度写入与取消回滚分支。
5. 为 `reader.settings.v1` / `reader.settings.byFormat.v1` 建 xref，追到 decode/default 常量；在此之前所有设置默认值保持“未证实”。
