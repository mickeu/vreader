# 静页阅读（txt-reader 1.2.10）EPUB 跨章 CFG 取证（第100轮）

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，Mach-O image base=`0x100000000`；下列均为 vaddr，`fileoff=vaddr-0x100000000`）。本轮按“回调→store/invoke→章节控制器→spine/href→页号复位”的方向复查。**结论先行：静态样本能确认章际 UI 接口、EPUB 页面控制器、其初始化默认状态和 Readium OPF/href 能力；尚未取得把这些参与者连成“页首/页尽→spine±1→相邻 href/URL→装载新章节→页号复位”的连续 CFG。** 绝不以字段名或库字符串补造调用边。

## 一、`ReaderChapterProgress`：接口/布局事实与回调调用边审计

### 1. 章际动作是 `ReaderChapterProgress` 的声明字段，且与逐页动作分离

**事实（descriptor/field metadata）。** `ReaderChapterProgress` type descriptor=`0x1009db9ac`，field descriptor=`0x100aa937c`；field metadata 的声明顺序为：

```text
pageProgress, chapterTitle, settings, previewEnabled,
canGoPreviousChapter, canGoNextChapter, canGoPrevious, canGoNext,
previousChapterTitle, nextChapterTitle, identifierPrefix, rightToLeft,
onPreviousChapter, onNextChapter, onPreviousPage, onNextPage,
onProgressScrub, onOpenDetail, _sliderProgress, _isScrubbingProgress
```

**中文解释。** 该进度模型明确有两个章际可用性字段、两个相邻章节标题、两个章际闭包，且 `onPreviousPage/onNextPage` 是另外两项；因此“章”和“页”在 UI 模型层是独立动作接口。

**事实（原始字符串位置）。** `canGoPreviousChapter/canGoNextChapter/previousChapterTitle/nextChapterTitle/onPreviousChapter/onNextChapter` 的 reflection 字符串位于 `0x100a984b0/0x100a984d0/0x100a98500/0x100a98520/0x100a98560/0x100a98572`。它们由 field descriptor 引用，不能当作可执行函数地址。

### 2. 本静态镜像未闭合 `onPreviousChapter/onNextChapter` 的物理槽、store 或 invoke

**未证实。** Swift class/value field descriptor 给出**声明顺序**，不含实例物理 offset；本程序的 Swift 类元数据在运行时以 field-offset vector 完成。故 `onPreviousChapter`、`onNextChapter` 的 closure pair 不能由 index 12/13 直接换算到某个 `[xN,#imm]`。

**依据。** 已确认的 EPUB 动态 closure 模式为 `EPUBPagingController.tappedCanvas:`：

```asm
0x1000d9a18  adrp x8, 0x100b70000
0x1000d9a1c  ldr  x8, [x8,#0x368]     ; runtime offset
0x1000d9a20  add  x8, x0, x8
0x1000d9a24  ldr  x19,[x8]            ; invoke
0x1000d9a30  ldr  x21,[x8,#8]         ; context
...
0x1000d9a6c  blr  x19
```

这里的 `0x100b70368` 是运行时 offset 槽；没有与 `ReaderChapterProgress` index 12/13 的对照。因此不能把任何同类 `blr` 命名为章际回调。

**审计结果。** 对 `full.asm`、`blrefs.txt`、`meta_all.json`、`fieldmd.txt`、`types.json` 与 descriptor 索引检索，未得到：

1. `ReaderChapterProgress` 的 closure-pair store；
2. 一个可由静态类型元数据归属到该模型的 `blr`；
3. 回调显式参数中携带 section/spine index、href 或 URL 的寄存器数据流。

所以“哪个函数调用 `onNextChapter` / `onPreviousChapter`、参数是什么、是否由页尽/页首触发”均为**未证实**。

### 3. 已观测到的 PageCurl 动态回调不是章际回调证据

**事实。** `0x1000f5c98` 先 dynamic-cast，再 weak-load 一个 owner；若状态字节不等于 1，则写入 byte、读取可选 closure pair 并以唯一显式实参 `x19` 调用：

```asm
0x1000f5d14  ... ldr x8,[...,#0x490]       ; runtime offset
0x1000f5d1c  ldrb w8,[x0,x8]
0x1000f5d24  b.eq 0x1000f5d74
0x1000f5d28  adrp x8,0x100bd8000
0x1000f5d2c  ldr  x8,[x8,#0xbd8]
0x1000f5d30  strb w19,[x0,x8]
0x1000f5d34  adrp x8,0x100bd8000
0x1000f5d38  ldr  x8,[x8,#0xbe8]
0x1000f5d3c  add  x8,x0,x8
0x1000f5d40  ldr  x21,[x8]
0x1000f5d48  ldr  x20,[x8,#8]
0x1000f5d58  mov  x0,x19
0x1000f5d5c  blr  x21
```

其 ObjC bridge caller 是 `0x1000e993c`：`mov x0,x19; mov x1,x20; bl 0x1000f5c98`。

**边界。** `0x100bd8be8` 是 runtime offset，没有取得其值/closure store，也未与 `ReaderChapterProgress` 字段或 PageCurl descriptor 的具体 index 对齐；故上述 invoke **不能**标为 `onNextChapter`、`onPreviousChapter` 或 `onCommitPreparedPage`。

## 二、spine / href / URL：已确认的解析能力与缺失的应用层相邻项取值

### 1. Readium OPF spine 与 manifest item XPath 确在二进制中

**事实（C-string 原文）。**

```text
0x1009d4dc0  /opf:package/opf:readingOrder|/opf:package/opf:spine
0x1009d5770  /opf:package/opf:spine/opf:itemref
0x1009d57a0  /opf:package/opf:manifest/opf:item
0x1009d57d0  Manifest item MUST have an id, item ignored.
0x1009d6240  The manifest reading order is empty
```

并有 `EPUBManifestParser` C-string=`0x1009d49c0`、`EPUBParser`=`0x1009d53d0`；`href` 相关校验字符串包括：

```text
0x1009c38c0  `href` is required
0x1009c38e0  `href` is not a valid percent-encoded URL
0x1009c45f1  baseHREF
0x1009c4fd2  currentHREF
0x1009c7290  cachedHREF
```

**中文解释。** 包内 Readium 解析层具备从 OPF `spine/itemref` 与 `manifest/item` 建立阅读顺序及 href 校验/规范化的能力。这是依赖库能力证据，**不是**应用章节翻转时已经读取相邻 item 的 CFG。

### 2. `href` 与 Web 链接处理不能代替 spine 章际 URL 构造

**事实。** 应用的 Web document 内链接探测 JS 位于 `0x1009b1050`：

```js
const link = document.elementFromPoint(x * innerWidth, y * innerHeight)?.closest('a[href]');
return link?.href ?? null;
```

这仅返回用户命中 HTML `<a>` 的 `href`；它不含 `page/count` 比较、spine 下标运算或 `EPUBPageController` 初始化。

**事实。** 二进制含 Foundation `URL.appendingPathComponent` 符号字符串：`0x100bb64af`（`appendingPathComponent(_:isDirectory:)`）及 `0x100bb64f3`（`appendingPathComponent(_:)`），另有 ObjC selector `stringByAppendingPathComponent:`=`0x100ab5983`。

**边界。** 符号/selector 在静态镜像中只说明路径拼接可用。未得到“相邻 spine item.href → `URL.appendingPathComponent` 参数 → 章节 WebView/资源 load”的同函数数据流，故下一章文件名来源与 URL 拼接实现均为**未证实**。

### 3. 本轮未找到应用层 `section±1` 或从相邻 spine item 取 href 的指令链

**未证实。** 对可定位 EPUB 代码段（`EPUBPageController` ObjC class text range=`0x1000dae08..0x1000e9120`、`EPUBPagingController`=`0x1000d8034..0x1000dac34`）、已知分页 continuation `0x1000e5020` 和 PageCurl 回调 `0x1000f5c98`，未发现下列完整序列：

```text
当前 page/count 或 scroll 边界比较
→ section/spine 有符号 +1 / -1
→ readingOrder/itemref 的相邻元素
→ href / URL / resource
→ 交给新章节控制器或现有 WebView
```

尤其：`contentForSpineItem` 不在此样本可定位符号/字符串中；不得伪造该调用点。

## 三、`EPUBPageController` 创建、加载与页号复位审计

### 1. 页面控制器的字段角色已证；但 `section` 的具体物理偏移仍不可静态命名

**事实（metadata）。** `EPUBPageController` type descriptor=`0x1009d814c`、field descriptor=`0x100aa3938`。声明字段含：

```text
section, requestedPage, initialLocation, search, configuration, viewport,
safeArea, resources, webView, task, timeout, appearanceTask, appearanceKey,
appearancePending, snapshotPending, curlSnapshot, activeNavigation, source,
stopped, frontPreview, isOnScreen, renderGeneration, spinner, chapterTitleLabel,
page, count, ready, preservingVisiblePage, needsFreshPage, preparationTimedOut,
hasTextSelection, onPrepared, onSelection, onSnapshotReady, onFailure,
onInPlaceTurnFailure, onTap, onSwipe, curlPresentationActive
```

**中文解释。** 同一 controller 同时声明 chapter/section、请求页、当前页、页数、资源、WebView 与渲染代际。这是章节内加载/分页参与者的直接类型事实。

**边界。** descriptor 的声明顺序不是 object byte layout。其实际 offset 在 runtime metadata vector；因此下文看到的 `[x20,x8]` 默认写入，不得无证命名为 `requestedPage` 或 `page`。

### 2. 已定位初始化入口和直接创建点；该点创建的是 `EPUBPagingController`，不是已闭合的“相邻章节 EPUBPageController”创建

**事实。** `EPUBPagingController` ObjC class range=`0x1000d8034..0x1000dac34`；`EPUBPageController` ObjC class range=`0x1000dae08..0x1000e9120`。`EPUBPageController.initWithCoder:` 入口为 `0x1000dae08`：

```asm
0x1000dae14  mov x20,x0
0x1000dae18  bl  objc_retain_x2
0x1000dae1c  bl  0x1000f522c
```

`0x1000f522c` 是该类的初始化辅助，使用多个 runtime field-offset 槽清空对象状态；例如：

```asm
0x1000f5240  adrp x8,0x100b70000
0x1000f5244  ldr  x8,[x8,#0x410]
0x1000f5248  add  x8,x20,x8
0x1000f524c  str  xzr,[x8]
0x1000f5250  mov  w19,1
0x1000f5254  strb w19,[x8,#8]
...
0x1000f52fc  ldr x8,[x8,#0x490]
0x1000f5300  strb wzr,[x20,x8]
```

**中文解释。** 这是 `EPUBPageController` 的实际初始化状态清零/默认化代码；由于 offset-to-field 映射缺失，不能声称哪个 store 就是 section/page/requestedPage。

**事实。** `0x1000c9918` 直接分配并初始化 `EPUBPagingController`：

```asm
0x1000c9958  bl  0x1000dad34       ; 取得类对象
0x1000c995c  bl  objc_allocWithZone
0x1000c9960  mov x1,x0
0x1000c9964  mov x0,x20
0x1000c996c  bl  0x1000d7c2c       ; 初始化
```

`0x1000d7c2c` 随后写入一组 `EPUBPagingController` runtime-offset 字段；`0x1000d7f74..0x1000d7fa8` 还创建 `WKUserScript` 并存入该 controller：

```asm
0x1000d7f74  ... ldr x0,[...,#0x100]
0x1000d7f7c  bl  objc_allocWithZone
...
0x1000d7fa4  ldr x8,[x21,#0x350]
0x1000d7fa8  str x22,[x20,x8]
```

**边界。** `0x1000c9918` 是 SwiftUI `UIViewControllerRepresentable` 构造路径中的 pager 创建；未观察到它 alloc/init `EPUBPageController`，也未得到其 caller 输入是相邻 spine section。故它不能被报告为“切章创建页面控制器”。

### 3. 分页 WebView 任务与当前章节页内定位已证；未出现章际装载

**事实。** 分页 async task 入口 `0x1000e5020` 对 context `x22` 的状态进行分支，之后进入 continuation：

```asm
0x1000e5118  ldr x0,[x22,#0xac0]
0x1000e5120  ldr x8,[x22,#0xaa0]
0x1000e5124  ldr x3,[x22,#0xa98]
0x1000e5128  ldr x8,[x8,#0x38]
0x1000e5138  blr x8
...
0x1000e5150  add x0,x22,#0x320
0x1000e5160  bl  0x100096f00
```

`0x1000e57a0..0x1000e5ab8` 生成布局五元组并调用 `0x1000c96d4`；`0x1000c96d4` 将它编码成 JS 参数 `sidePadding/topPadding/bottomPadding/viewportWidth/viewportHeight`，如：

```asm
0x1000c9744  ldp d0,d1,[x20,#0x10]   ; side/top
0x1000c9748  str d0,[x0,#0x30]
0x1000c976c  str d1,[x0,#0x60]
0x1000c9798  ldr d0,[x20,#0x20]      ; bottom
0x1000c979c  str d0,[x0,#0x90]
```

**中文解释。** 这是现章节 WebView 的布局/分页参数通道；未读取 `ReaderChapterProgress`，未证 section 变换，不能替代跨章链。

### 4. 页号复位：只能确认 controller 初始化会写默认状态，复位到 0/末页均未证实

**事实。** `EPUBPageController` 声明了 `requestedPage`、`page`、`count`；其 initializer `0x1000f522c` 对多项 runtime-offset 状态做 `str xzr`/`strb wzr`（上节给出原始指令）。

**未证实。** 未获得 `EPUBPageController` runtime offset vector，使任何一个零写可归属到 `requestedPage`、`page` 或 `count`；也未获得“旧章节最后页/新章节首页”同一 CFG 中的写点。因此：

* 切换下一章是否 `requestedPage=0`、`page=0`；
* 切换上一章是否 `requestedPage=count-1`、`page=count-1`；
* 是否恢复 locator/page 而非复位；
* 新旧 controller 是新建还是复用；

全部**未证实**。

补充已证页内行为：JS `0x1009b3950` 在当前文档执行 `scrollTo(page * width, 0)`，且 generation 改变时 `return false`；JS `0x1009b6500` 算当前章节 `count=max(1,ceil((contentRight-1)/pageWidth))`。两者没有 `spine`、`href` 或章节控制器创建，因此不能推导章界后的页号策略。

## 四、闭合图、未连上的边与后续取证

### 1. 参与者清单与已证边（实线）/未证边（虚线）

```text
Readium EPUB parser
  OPF readingOrder|spine @0x1009d4dc0
  itemref @0x1009d5770；manifest item @0x1009d57a0
       │  （解析能力已证；应用消费边未证）
       ┆
[相邻 spine item / href / URL] ┆──> [EPUBPageController.section/resources]
                                  │     fields: section/requestedPage/page/count/webView
                                  │     descriptor @0x1009d814c / @0x100aa3938
                                  │
[ReaderChapterProgress] ┆ onPreviousChapter/onNextChapter ┆
  @0x1009db9ac/@0x100aa937c                           ┆
       ▲                                               ┆
       ┆                                               ▼
[页首/页尽判定] ┆ section±1 ┆ href/URL ┆ load/reuse/new controller
       │
       └── 已证的仅为当前章内：JS count、scrollTo(page*width,0)、generation 校验
```

**明确已证边：**

1. `EPUBPageController` 具 section/page/count/WebView 等声明字段（metadata 地址如上）。
2. `ReaderChapterProgress` 具前后章 UI 回调字段（metadata 地址如上）。
3. Readium 二进制含 OPF spine/itemref/manifest XPath 与 href 校验资源（`0x1009d4dc0/0x1009d5770/0x1009d57a0`）。
4. `EPUBPageController.initWithCoder:`→`0x1000f522c` 是真实初始化边；`0x1000c9918`→`objc_allocWithZone`→`0x1000d7c2c` 是真实 pager 创建边。
5. 当前章内定位/计数使用 JS page-width scroll 与 count 公式（`0x1009b3950/0x1009b6500`）。

**尚未连上、不可补写的边：**

1. 页首/页尽判定 → 章际 action；
2. `ReaderChapterProgress` 回调 store/invoke → 业务实现；
3. section/spine `±1`；
4. 相邻 reading-order item → href/URL；
5. URL/resource → 新建或复用 `EPUBPageController`；
6. 跨章后 `requestedPage/page` 的复位或恢复写入；
7. 上述调用栈 → `ReaderProgressWriter` 落盘。

### 2. 下一步建议（可使 CFG 收敛的最小动态证据）

1. 在运行时完成 `ReaderChapterProgress` 元数据后 dump field-offset vector；对 index 12/13 的 closure pair store 与 invoke 设置 watchpoint，记录 `x0..x3`、捕获对象及调用栈。
2. 对 `EPUBPageController` vector 中 `section/requestedPage/page/count/resources/webView` 的实际 offset 设 watchpoint；从章首/章末手势复现实例，比较切换前后旧/新值。
3. hook Readium reading-order/spine item 的 href getter、`URL.appendingPathComponent` 与 `WKWebView load*`/`evaluateJavaScript:`；仅当同栈出现 section 变化和 href/URL 时确认跨章装载。
4. 在 `EPUBPageController.initWithCoder:`/`0x1000f522c`、`EPUBPagingController` 创建 `0x1000c9918` 与 `ReaderChapterProgress` 章际 closure 上同时断点，判定控制器是新建还是复用，并记录页号初值。

