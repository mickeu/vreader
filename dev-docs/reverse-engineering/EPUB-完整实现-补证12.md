# 静页阅读（txt-reader 1.2.10）：EPUB 完整实现补证 12

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；Mach-O image base=`0x100000000`，下文地址均为 vaddr。本轮先复核补证 1–11，然后对 `full.asm`、`blrefs.txt`、Swift field descriptor/metadata 和关键函数重新反汇编。术语“字段名”只来自 descriptor；运行时 field-offset vector 未落入静态文件的，明确不作物理偏移映射。

## 一、跨章 CFG：章节/分页/WebView 状态及 UI 章际回调均已证；“页边界→spine±1→href/URL→新章节加载”的连续机器码仍未闭合

### 1. EPUB 页面控制器同时持有 section、页面状态、资源与 WebView；这是章节内页面管线的直接结构事实

**事实。** `EPUBPageController` type descriptor=`0x1009d814c`，field descriptor=`0x100aa3938`。字段声明顺序包含：

```text
section, requestedPage, initialLocation, search, configuration, viewport,
safeArea, resources, webView, task, timeout, ... activeNavigation, source,
... chapterTitleLabel, page, count, ready, preservingVisiblePage,
needsFreshPage, preparationTimedOut, ... onPrepared, ... onFailure,
onInPlaceTurnFailure, onTap, onSwipe, curlPresentationActive
```

**中文解释。** 同一控制器声明了章节 `section`、请求页 `requestedPage`、当前 `page`、总数 `count`、资源 `resources`、`webView` 和加载 task。因此“EPUB 章节内分页由一个同时持有 WebView/资源/页号状态的控制器处理”已证实。descriptor 不含实际实例地址、字段物理 offset 或调用次序，不能由此推出跨章节时必新建还是复用控制器。

**事实。** 分页 continuation 在 `0x1000e57a0–0x1000e5ab8` 组装几何结果并提交给后续函数：

```asm
0x1000e5a9c  str d9, [x22,#0x770]
0x1000e5aa0  str d10,[x22,#0x778]
0x1000e5aa4  str d12,[x22,#0x780]
0x1000e5aa8  str d11,[x22,#0x788]
0x1000e5aac  str d0, [x22,#0x790]
0x1000e5ab0  add x20,x22,#0x770
0x1000e5ab4  bl  0x1000c96d4
0x1000e5ab8  str x0,[x22,#0xb30]
```

**中文解释。** 该路径实际构造 5 个 Double aggregate，交给 `0x1000c96d4` 并将返回对象保存到 owner 的 `+0xb30`。这是已观测的章节内布局/分页异步结果通路；不是 spine 切换证据。

### 2. `ReaderChapterProgress` 的前后章动作是明确字段接口，但静态样本没有其 invoke/store 对应的机器码

**事实。** `ReaderChapterProgress`：type descriptor=`0x1009db9ac`，field descriptor=`0x100aa937c`，字段依序含：

```text
canGoPreviousChapter, canGoNextChapter,
previousChapterTitle, nextChapterTitle,
onPreviousChapter, onNextChapter,
onPreviousPage, onNextPage
```

**中文解释。** UI 模型明确区分“前/后章”与“前/后页”动作，且有章际可用性与标题数据。该事实证明章际导航接口存在，不证明其一定由“页尽/页首”自动触发。

**事实。** OPF spine 解析文字资源存在：

```text
0x1009d4dc0  /opf:package/opf:readingOrder|/opf:package/opf:spine
0x1009d5770  /opf:package/opf:spine/opf:itemref
0x1009d53d0  _TtC15ReadiumStreamer10EPUBParser
```

**中文解释。** 二进制含 Readium 的 EPUB spine 解析实现资源。但 XPath/类名只证明依赖能力，不能当作应用层某回调已经执行 `index±1` 的调用边。

### 3. 本轮对“跨章 CFG”的结论边界

**未证实。** 对 `full.asm`、`blrefs.txt`、字段元数据、`EPUBPageController`/`EPUBPagingController` 已定位代码块复查，未取得以下必须连续出现的指令链：

1. 当前 `page` 与 `count`（或 Web scroll/JS 返回值）比较并判定“页首/页尽”；
2. spine/section 索引进行 `+1` 或 `-1`；
3. 从相邻 item 取得 href、资源 URL 或 locator；
4. 将该结果写入/传给 `EPUBPageController.section`、`resources`、`webView` 或创建章节控制器；
5. 随切换把 `page`/`requestedPage`/offset 明确复位并加载 WKWebView。

因此，下列命题全部仍为**未证实**：页尽自动切下一 spine item、页首自动切上一 spine item、章际回调的实际 caller、相邻 href 如何变为 URL、章节控制器创建/复用策略、跨章后页码与 offset 的复位值、以及“由该链落盘”。不能用 `onNextChapter` 字段名或 OPF XPath 补齐缺失 CFG。

## 二、EPUB→ReaderProgressWriter：Writer 读取与通用上报调用已复核；本轮仍未找到 EPUB caller

### 1. `0x10013ecb0 → 0x1001a696c` 是可复现的直接调用，但 caller 的静态身份不能归为 EPUB

**事实。** `0x10013ec94–0x10013ecb0` 的参数流和调用如下：

```asm
0x10013ec94  ldr  x0,[x24]
0x10013ec98  ldrb w1,[x24,#8]
0x10013ec9c  bl   0x10043a764
0x10013eca0  mov  x23,x0
0x10013eca4  mov  x0,x25
0x10013eca8  mov  x1,x23
0x10013ecb0  bl   0x1001a696c
```

调用前还可见 SwiftUI `State.wrappedValue` 访问：

```asm
0x10013ec2c  mov x1,x28
0x10013ec30  bl  SwiftUI.State.wrappedValue...s
...
0x10013ec64  bl  SwiftUI.State.wrappedValue...g
```

**中文解释。** 这是一个读取 SwiftUI State 后构造参数并调用 `0x1001a696c` 的真实上报相关路径。现有静态反汇编没有将这段函数的 capture/owner/类型 metadata 绑定为 `EbookReaderView`、`PagedEPUBView`、`ContinuousEPUBView` 或 `EPUBPageController`，故不能称为 EPUB caller。

### 2. 被调函数实际读取 Writer 单例并进入后续写入路径

**事实。** `ReaderProgressWriter` descriptor=`0x1009d8da8`，field descriptor=`0x100aa4eb0`，字段为：

```text
directory, journalLock, queue
```

其单例槽在 `0x100bd8cf8`。`0x1001a6a94–0x1001a6ac8`：

```asm
0x1001a6a94  adrp x8,0x100b6a000
0x1001a6a98  ldr  x8,[x8,#0x9e8]
0x1001a6a9c  cmn  x8,1
0x1001a6aa0  b.ne 0x1001a6c90
0x1001a6aa4  adrp x8,0x100bd8000
0x1001a6aa8  ldr  x27,[x8,#0xcf8]       ; *(0x100bd8cf8)
...
0x1001a6ab8  mov  x0,x24
0x1001a6abc  mov  x1,x25
0x1001a6ac0  mov  x20,x27
0x1001a6ac4  mov  x21,x19
0x1001a6ac8  bl   0x1001b5118
```

**中文解释。** 这条分支确实读取 Writer singleton，并以保存在 `x20` 的该实例进入 `0x1001b5118`。这是 Writer 参与的机器码证据；不等价于“每次 EPUB 翻页都会写”。

**事实。** 全量直接 `bl` 扫描只命中一个到 `0x1001a696c` 的调用点：`0x10013ecb0`；`blrefs.txt` 亦记录 `0x10013ecb0 #0x1001a696c`。

**未证实。** 在已定位 EPUB 分页/页面控制器代码（含 `0x1000e5020`、`0x1000e57a0`、`0x1000f5c98`）未发现直接 `bl 0x1001a696c`，也没有同一 closure 同时出现 EPUB `section/page` payload 与 Writer singleton `0x100bd8cf8` 读取。因此 **EPUB closure → `0x10013ecb0`/`0x1001a696c` → Writer** 调用边仍未闭合。

## 三、padding 来源：五元组生产寄存器流可闭合；入口 geometry/settings/safe-area 的字段身份仍被动态 offset 阻塞

### 1. 本轮复核的精确生产路径

**事实。** `0x1000e57a0–0x1000e5850` 从 `x23` 加两个 runtime metadata offset 取值：

```asm
0x1000e57a0  adrp x10,0x100b70000
0x1000e57a4  ldr  x10,[x10,#0x430]
0x1000e57a8  add  x10,x23,x10
0x1000e57ac  ldp  d9,d10,[x10]
...
0x1000e5844  adrp x8,0x100b70000
0x1000e5848  ldr  x8,[x8,#0x438]
0x1000e584c  add  x8,x23,x8
0x1000e5850  ldp  d11,d0,[x8]
0x1000e5854  ldp  d8,d1,[x8,#0x10]
```

**事实。** 中间可见的算术及条件选择：

```asm
0x1000e5858  fcmp d0,d1
0x1000e585c  fcsel d0,d1,d0,ls          ; d0=min(原d0,d1)
0x1000e5860  ldr d13,[x22,#0x298]
0x1000e5864  fadd d0,d13,d0
0x1000e5868  fadd d0,d0,d0
0x1000e586c  fsub d0,d9,d0
...
0x1000e5884  fsub d12,d9,d0             ; 仅该分支重写 d12
...
0x1000e5a5c  tst  w21,1
0x1000e5a60  fmov d0,24.0
0x1000e5a64  fmov d1,8.0
0x1000e5a68  fcsel d0,d1,d0,ne
0x1000e5a6c  fadd d11,d11,d13
0x1000e5a74  fmul d12,d12,d1            ; ×0.5
0x1000e5a80  fadd d13,d8,d0
0x1000e5a84  bl   0x10023b9b0
0x1000e5a8c  fmov d8,d0
0x1000e5a94  bl   0x10009c7b8
0x1000e5a98  fadd d0,d13,d8
```

随后如第一节所示存入 `[x22+0x770..0x790]`。

**中文解释。** 可以严格陈述：输出五元组中的第三项为 `0.5*d12`；第四项为 `d11+d13`；第五项为 `(旧d8 + (w21&1 ? 8.0 : 24.0)) + ret(0x10023b9b0)`。`d12` 在 `0x1000e5884` 的特定条件分支为 `d9-d0`，而非每条路径必然如此。

### 2. 传入分页/JS bridge 的边已经存在，但不改变来源不明的结论

**事实。** `0x1000e5ab0` 将 aggregate 地址放入 `x20` 再调用 `0x1000c96d4`；补证 11 已逐键核对其消费者把 aggregate 的 `+0x10/+0x18/+0x20` 用到 JS bridge 的 `sidePadding/topPadding/bottomPadding`。

**未证实。** `0x100b70430`、`0x100b70438` 所载为运行时 metadata field offset，静态镜像未给出其解引用后的数值或所属字段 index；`x22+0x298` 也无 field-name 对齐。因此下列说法均不能成立为事实：

* `d9/d10/d11/d8/d1` 分别是哪一个 viewport、settings 或 safe-area 字段；
* `d13=[x22+0x298]` 是 safe-area；
* `d12` 等于 `ReaderSettings.pageSidePadding`；
* 8/24 是某个具名 setting 的值；
* `0x10023b9b0` 返回值的业务含义。

**事实（独立 ABI 证据）。** `ReaderSettings.pageSidePadding` 的 value ABI copy 可见 `+0x40`：

```asm
0x1001bc0ac  ldr q0,[x20,#0x30]
0x1001bc0b0  str q0,[x19,#0x30]
0x1001bc0b4  ldr d0,[x20,#0x40]
0x1001bc0b8  str d0,[x19,#0x40]
```

但未观察到从该 `+0x40` 连续流向上述 `d8–d13`，所以它不能用来命名五元组输入。

## 四、宿主/回调与 displayedPageID：接口所有权和动态 closure invoke 均已证；closure 名称、宿主实例边、提交回滚仍未证实

### 1. Paged/Continuous/Ebook 的声明接口说明“总宿主—阅读 surface”分层，不等价于对象图

**事实。** descriptor 字段如下：

* `EbookReaderView`（descriptor=`0x1009d7d74`、fields=`0x100aa3018`）声明 `_publication/_source/_state/_navigationID/_pageTurnRequest`，并声明 `_hasRenderedEPUBPage/_epubCanvas/_epubSnapshot/_continuousWebSession`。
* `PagedEPUBView`（`0x1009d8290` / `0x100aa3c54`）声明 `publication/root/location/settings/mode/navigationID/searchTarget/pageTurnRequest`，以及 `onReady/onMove/onEndAttempt/onNavigate/onError/canvasReference/...`。
* `ContinuousEPUBView`（`0x1009d7c58` / `0x100aa2db4`）声明 `publication/root/location/settings/navigationID/searchTarget/pageTurnRequest`，以及 `onChapterAnchor/onEndAttempt/onMove/onNavigate/onError/canvasReference/...`。

**中文解释。** `EbookReaderView` 在声明层持有 publication/source/navigation/page-turn 和 EPUB canvas/session 状态；两种 EPUB surface 均接收 publication/root/location/settings/navigation/page-turn 以及事件回调。这证实了接口分层和数据接口重合。

**未证实。** SwiftUI view 是值类型；field descriptor 不给出某次 `body` 构建时的实例地址或构造调用。因此“EbookReaderView 直接 heap-own 某一 PagedEPUBView/ContinuousEPUBView 实例”以及两者实际调用边，均未从现有静态证据取得。

### 2. PageCurl 动态 closure invoke 的精确行为；不能根据 descriptor 顺序命名

**事实。** `PageCurlReaderView` descriptor=`0x1009dc408`、field descriptor=`0x100aaa474`。字段 index 24/25（0-based）名称分别为 `onMissingAdjacentPage` / `onCommitPreparedPage`。

**事实。** Objective-C bridge caller `0x1000e993c`：

```asm
0x1000e9928  bl  objc_retain_x20
0x1000e9934  mov x0,x19
0x1000e9938  mov x1,x20
0x1000e993c  bl  0x1000f5c98
```

`0x1000f5c98` 对 dynamic-cast 成功、weak owner 有效且其一个字节状态不等于 1 时，先写一字节，后调用 closure pair：

```asm
0x1000f5d18  ldr  x8,[x8,#0x490]          ; runtime offset
0x1000f5d1c  ldrb w8,[x0,x8]
0x1000f5d20  cmp  w8,1
0x1000f5d24  b.eq 0x1000f5d74
0x1000f5d28  adrp x8,0x100bd8000
0x1000f5d2c  ldr  x8,[x8,#0xbd8]          ; runtime offset
0x1000f5d30  strb w19,[x0,x8]
0x1000f5d34  adrp x8,0x100bd8000
0x1000f5d38  ldr  x8,[x8,#0xbe8]          ; runtime field offset
0x1000f5d3c  add  x8,x0,x8
0x1000f5d40  ldr  x21,[x8]                ; invoke function
0x1000f5d44  cbz  x21,0x1000f5d74
0x1000f5d48  ldr  x20,[x8,#8]             ; closure context
0x1000f5d50  mov  x0,x20
0x1000f5d54  bl   swift_retain
0x1000f5d58  mov  x0,x19
0x1000f5d5c  blr  x21
0x1000f5d64  mov  x0,x21
0x1000f5d68  mov  x1,x20
0x1000f5d6c  bl   0x10009ce30
```

**中文解释。** 这是“以 `x19` 为唯一显式参数调用某个 PageCurl owner 的可选 closure”的完整动态调用证据。回调前有一个独立 byte 状态写入；不能把该 byte 误报为 String 或页 ID。

**未证实。** `0x100bd8be8` 在运行时才是物理 offset；尚未取得其值、closure store 点，或它与 field descriptor index 24/25 的对应关系。故 `blr x21` **不能命名为** `onCommitPreparedPage`，也不能命名为 `onMissingAdjacentPage` 或其他具体闭包。

### 3. displayedPageID：继续明确静态阻塞，不硬凑

**事实。** 补证 11 已确认 PageCurl coordinator 的 metadata completion 使用 `swift_updateClassMetadata2` 且 `w2=46`，即其运行时 field-offset vector 有 46 项；`displayedPageID` 在 descriptor 中是 index 2 的 Swift `String`（两 machine word）。

**事实。** 当前回调邻近的可见写入为 `strb w19,[x0,x8]`（`0x1000f5d30`），仅写一个 byte，不可能是 String pair 的 `displayedPageID` 写入。

**未证实。** 没有 runtime vector[2] 值，也没有已对齐的 `stp x?,x?` 或连续两个 `str x?` 写入该字段，更没有成功/取消分支成对写入旧/新 String 的控制流。所以 `displayedPageID` 的提交、失败、回滚状态机仍无法由本静态样本闭合。

### 待验证项与下一步建议

1. 在真机/调试环境让 `swift_updateClassMetadata2` 返回后 dump PageCurl coordinator 的 46 项 offset vector，并记录 `displayedPageID` index 2；对 String pair 写入设 watchpoint。
2. 对 `ReaderChapterProgress.onPreviousChapter/onNextChapter` 的 closure store 和 invoke 设断点，记录 section/spine index、href/URL、旧/新 `page/requestedPage`；只有同一调用栈出现边界判定与 section 变换，才能闭合跨章 CFG。
3. 在 `0x1000e57a0`、`0x1000e5ab4` 采样 `x22/x23`，解引用 `0x100b70430/438` 获取实际 offset，并向上回溯字段来源；否则禁止把 padding 输入命名为 settings/safe-area。
4. 同时 watch `0x100bd8cf8`、`0x1001a696c`、EPUB section/page payload；仅同栈命中才可证明 EPUB→Writer。
