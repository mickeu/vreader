# TXT 翻页与卷曲实现取证（第94轮）

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`，arm64，image base=`0x100000000`；以下均为 VA（fileoff=`VA-0x100000000`）。

**结论先行**：

1. **TXT 的 Core Text 静态页渲染链已证实，但“TXT 翻页实际使用 PageCurl / UIPageViewController / UIView.transition / SwiftUI withAnimation 的哪一种”仍未证实。** `TextReaderPageView` 与 `CoreTextPageUIView` 证明 TXT 有 SwiftUI→UIKit/Core Text 页面承载；但没有静态调用边把 `ReaderView` 的 TXT page range/页索引接到 `PageCurlReaderView`，也没有从 `0x100245ddc` 真分页核心接到卷曲提交站。
2. **卷曲实现本身已证实是 `PageCurlReaderView.Coordinator` 驱动的 `UIPageViewController setViewControllers:direction:animated:completion:`。** 其提交发送点在 `0x1004238c8`（另一个同 selector 发送点 `0x1000d27a0`）；但该卷曲视图究竟由 TXT 还是 EPUB/PDF 等阅读模式调用，当前二进制静态证据没有闭合。
3. **此前可见的 `UIPageViewController` 构造簇已被 EPUB 关联证据收紧，不能作为 TXT 卷曲正证。** `0x10041c4e8/0x10041c588` 先出现 `str.EPUBPagingController`，然后 `0x10041c598..610` alloc/init `UIPageViewController`；故不能以“存在 PageCurl 类/存在 UIPageViewController”推出 TXT 默认卷曲。
4. **点击处理可达一个坐标回调 closure，不能静态还原为具体上一页/下一页 API。** `ReaderSelectableTextView.handleReaderTap:`（`0x1003a5150`）→`0x1003a5098`，仅当 recognizer `state==3` 时取 `locationInView:` 的两项浮点坐标，经 `blr x19` 调 callback；`x19` 是运行时 closure invoke，不是静态 `ReaderView` 翻页函数。

---

## 一、TXT 页面承载、分页状态与刷新：已证实边界

### 1. `TextReaderPageView` 是真实 TXT 静态页 SwiftUI 值类型，但 owner 未闭合

| 事实 | 地址 / 原始证据 | 中文解释 |
|---|---|---|
| nominal descriptor | `__swift5_types 0x100ac5660 → 0x1009db754 → fielddesc 0x100aa8af8` | `TextReaderPageView` 在 Swift metadata 中真实存在。descriptor `+0x14=0x0a`；field descriptor 头 `0x100aa8af8` 的字段数亦为 10。|
| 十个声明字段 | `text, settings, blockType, title, layoutWidth, pageTextRange, textColor, backgroundColor, annotations, absoluteStartOffset` | 由 `meta_all.json` 与 field descriptor 记录恢复；`pageTextRange`/`absoluteStartOffset` 是已证实的页面位置输入名称。|
| representable context 使用点 | `0x1003a1dbc mov x8,sp; 0x1003a1dc0 bl SwiftUI.UIViewRepresentableContext.coordinator...vg; 0x1003a1dd8 bl objc_msgSend` | 证实该更新族消费 SwiftUI `UIViewRepresentable` coordinator。尚无 witness 表边把它唯一命名为 `TextReaderPageView.updateUIView`。|
| 弱页面对象 | `0x1003a1f54..1f60 swift_unknownObjectWeakLoadStrong`；缺失分支 `0x1003a1fc8..204c objc_allocWithZone/objc_msgSend → swift_unknownObjectWeakAssign` | Coordinator 缓存/按需创建一个弱 ObjC 页面对象；其精确 class 未由 classref/selector 绑定，不能直接称作 CoreTextPageUIView。|

**严格结论：**谁持有 `TextReaderPageView`（`ReaderView` 是否直接构造它、是否有独立 UIKit 宿主）**未证实**。目前只能确认它的字段声明以及一条 representable coordinator 使用族；不能由同为“reader”的命名补出 owner 边。

### 2. `ReaderView` 的 TXT 分页状态字段确实存在；它们与 `TextReaderPageView` 的物理/调用连接未证实

`ReaderView` metadata：`0x100ac5690 → 0x1009db8fc → 0x100aa8c60`，field descriptor 头的 `0x77` 表示 **119** 个字段。以下为同一 descriptor 中的连续真实字段名（声明顺序，不等于 ABI 偏移）：

```text
_textBlocks, _paginationBlocks, _currentContentVersion, _currentBlockIndex,
_pageRanges, _readerPageSize, _measuredReaderPageSize, _readerContainerSize,
_readerSafeAreaTop, _readerSafeAreaBottom, _paginationTask,
_preloadPaginationTask, _adjacentPaginationRequestKey, ...
_currentReadingOffset, ... _isPageReady, _isSwiftUIPageTurnLocked,
_queuedPageTurnDirection, _pageTurnUnlockTask, ...
_suppressPageCurlUpdateAnimation, _appliedReaderSettings, ... , _page
```

| 结论 | 地址 / 数据 | 解释 |
|---|---|---|
| TXT 分页状态簇存在 | fielddesc=`0x100aa8c60`，上述 field-record 名称 | `_currentBlockIndex/_pageRanges/_paginationTask/_currentReadingOffset` 是样本中的真实 ReaderView 状态名。它们支持“ReaderView 管理 TXT 分页状态”这一**字段层事实**。|
| `_appliedReaderSettings` | 上述 119 项中第 101 项（0-based #100）；既有 offset 证据为 `ReaderView+0x1a0` | 此轮未见从 `+0x1a0` 到 `TextReaderPageView.settings` 的 `ldr/str` 或 Swift witness 参数投影；故“它直接传给 TextReaderPageView”**未证实**。|
| `_page` | 上述 119 项最后一项（0-based #118）；既有 record/offset 索引资料称它为 record 118、`+0x1f8` | 本轮没有 `ReaderView+0x1f8` 的首写 store、type metadata 或消费者闭环，故 `_page` 的 Swift 类型、是否是当前页索引/页面对象均**未证实**。|

### 3. 真 TXT 分页和 Core Text 刷新：各自闭合，之间没有静态边

| 事实 | 地址 / 指令原文 | 解释 |
|---|---|---|
| 真分页核心 | `0x100245ddc`；仅见 direct caller `0x1002236a0` 与 `0x10035e508` | 两 caller 均以 `x0,x1,x2,x3,w4=#0x40` 调用，随后消费 `x0,x1,x2` 返回分量。它们的 Swift owner、是否由 `ReaderPaginationJobs` 调度仍未证实。|
| 页面绘制 | `0x1003d5c6c bl UIGraphicsGetCurrentContext`; `0x1003d5d0c bl CTFramesetterCreateFrame`; `0x1003d5d14 bl CTFrameGetVisibleStringRange`; `0x1003d5da8 bl CTFrameDraw` | `CoreTextPageUIView` 的 `drawRect:` 路径使用 Core Text 创建 frame、取可见 range、绘制。类型字符串为 `0x1009bf160 _TtC10txt_reader18CoreTextPageUIView`。|
| 更新后重绘 | `0x1003a133c bl CTFramesetterCreateWithAttributedString`; `0x1003a1350 str x0,[x20,x8]`; `0x1003a1374 stp x21,x19,[x8]`; `0x1003a137c ldr x1,[...,#0x2b8]`; `0x1003a1394 b objc_msgSend` | selector slot `0x100b652b8` 低 32 位指向 methname `setNeedsDisplay`。即：属性文本变更时新建/替换 framesetter，写 range pair，然后发送 `setNeedsDisplay`。|

**结论边界：**`0x100245ddc → 0x1003a1308`、`0x100245ddc → TextReaderPageView`、`ReaderView._pageRanges → 0x1003a1308` 的直接静态 call/data edge 均未取得；所以“分页完成即调用 setNeedsDisplay”的完整链条为**未证实**。可确认的仅是：**页面状态更新函数会 setNeedsDisplay，且 Core Text view 会在 draw 中绘制。**

### 4. 忠实伪代码（不补 owner）

```c
// 只对应 0x1003a1308 的可见机器动作；receiver 的精确 selector/class 仍待绑定。
void updateCoreTextPage(Object *page, NSAttributedString *text, RangePair range) {
    if (page->attributedText != text)
        page->cachedFramesetter = CTFramesetterCreateWithAttributedString(text);
    page->attributedText = text;
    page->visibleRange = range;
    [page setNeedsDisplay];       // 0x1003a137c..1394
}
```

---

## 二、卷曲实现：`PageCurlReaderView`、UIKit 提交和归属证据

### 1. `PageCurlReaderView` 与其 Coordinator 是完整真实类型簇

| 项 | 地址 / 原始证据 | 中文解释 |
|---|---|---|
| View descriptor | `0x100ac5744 → 0x1009dc408 → 0x100aaa474` | `PageCurlReaderView` 是 26-field Swift 值类型。|
| 页面输入字段 | `pageMode,currentPage,previousPage,nextPage,settings,textColor,backgroundColor,annotations` | field descriptor 的前 8 个名字。它有当前/前/后页输入，但没有静态边指明这些页等于 TXT `pageRanges`。|
| 页转 closure 字段 | `onPreviousPage,onNextPage,onPullDownOffset,onPullDownBookmark,onToggleControls,isAtEnd,isPageReady,isSceneActive,onForegroundRecoveryFailure,onManualInteraction,onMissingAdjacentPage,onCommitPreparedPage` | 都是实际 field record 名；表明此 view 具备前后页、手势、准备页提交的接口面。字段存在不等于它在 TXT 模式被使用。|
| Coordinator descriptor | `0x100ac5734 → 0x1009dc324 → 0x100aaa120` | Coordinator 真实字段包括 `parent,pageController,displayedPageID,preparedFronts,preparedBacks,pendingColdTurn,nativeTransitionActive,transitionID` 和 4 个 lazy gesture。|
| 关联 UIKit 容器 | `0x1009c0a70 _TtC10txt_reader29ReaderCurlContainerController`；其 descriptor `0x100ac5730→0x1009dc2dc→0x100aaa0bc` | 容器字段明确为 `pageController,canRevealRotatedPage,onRotationComplete,rotationTask,rotationSnapshot,rotationID,backdropKey`。这是卷曲容器类型事实，**不是 TXT owner 证明**。|

### 2. 卷曲页提交确为 `UIPageViewController` 动画 API

| 事实 | 地址 / 指令或字节原文 | 中文解释 |
|---|---|---|
| selector 原文 | SELREF `0x100b64be8` 原始指针低 32 位=`0x00ab900e`；`__objc_methname` 原文：`setViewControllers:direction:animated:completion:` | selector 文字和 selector reference 闭合。|
| Coordinator 内提交站 | `0x1004238c4 adrp x8,0x100b64000; 0x1004238c8 ldr x1,[x8,#0xc48]; 0x1004238d8 ldr x0,[x19,#0x118]; 0x1004238dc mov w2,#2; 0x1004238e0 mov x3,x22; 0x1004238e4 mov x4,#0; 0x1004238e8 bl objc_msgSend` | 该发送点位于 `PageCurlReaderView.Coordinator` 邻近已命名方法/状态机函数范围，receiver 从对象状态取出；实参 ABI 为 receiver/selector/controllers/direction/animated/completion。`w4=0` 是 `animated=NO`，而 `x3=x22` 是 direction。|
| completion block | `0x100423850 str x21,[x25,x8]`; `0x100423854 add x8,...,#0xbc`（=`0x1004370bc`）；`0x10042385c stp x8,x25,[x19,#0x1f0]`; `0x10042388c bl _Block_copy`; `0x1004238e0 mov x3,x22`; `0x1004238e8 bl objc_msgSend` | 构造并 copy 一个非空 ObjC completion block，随 UIKit 提交传入；completion invoke `0x1004370bc` 再调用 `0x100429724`。|
| 动画提交变体 | `0x1004299f4 ldr x1,[x8,#0xbe8]`（同一 selector）；`0x100429a08 mov x2,x20; 0x100429a10 ldur x3,...; 0x100429a14 mov w4,#1; 0x100429a18 mov x5,x19; 0x100429a1c bl objc_msgSend` | 这是同 selector 的另一发送站，`w4=1`，故此处是 `animated=YES` 的 UIPageViewController 提交。该站不是 TXT 归属证据，但**PageCurl 状态机存在动画提交**已由 ABI 与 selector 文字闭合。|

**卷曲实现结论（事实）：**`PageCurlReaderView.Coordinator` 有 `UIPageViewController` 的页面控制器、制作 completion block，并发送 `setViewControllers:direction:animated:completion:`；至少一个路径 `animated=YES`（`0x100429a14`），另一路径 `animated=NO`（`0x1004238e4`）。这不是 `UIView.transition`，也不是仅由 SwiftUI `withAnimation` 完成的页面提交。

### 3. 完成续体有 UUID/状态门，但“当前 TXT 页索引 commit”未闭合

completion 的 `0x1004370bc` 解 capture 后调用 `0x100429724`。后者建立 weak object/UUID 相关 context；进一步函数 `0x100429a4c` 中可见：

```asm
0x100429ad8  bl  swift_unknownObjectWeakLoadStrong
0x100429ae0  cbz x0,0x100429d1c
...
0x100429b48  blr x8                 ; 读取/复制运行时值
0x100429b50  ldr x1,[x19,#0x10]
0x100429b54  bl  Foundation.UUID.==
0x100429b6c  tbz w20,#0,0x100429d18
...
0x100429bb8  strb wzr,[x22,x8]
...
0x100429c24  ... tbz w25,#0,0x100429c98
0x100429c3c  bl  0x100425ee4
...
0x100429d0c  bl  0x10041f9d4
```

这证明 completion 后续存在 weak-owner、UUID 相等 gate、状态字节清零和两条分支续体；**没有**完成 resilient offset→`displayedPageID` field-record #2 的映射，亦没有与 `ReaderView._currentReadingOffset/_pageRanges/_page` 的 edge。因此“卷曲完成提交 TXT 当前页”是**未证实**。

### 4. PageCurl 的 TXT/EPUB 归属：不能越过现有证据

| 检验项 | 证据 | 结论 |
|---|---|---|
| EPUB UIPageViewController 构造簇 | `0x10041c4e8 adrp x1,str.EPUBPagingController`、`0x10041c588 adrp x2,str.EPUBPagingController` 后，`0x10041c598` 取 `UIPageViewController` classref、alloc/init；其后 `0x10041c6cc` 调 `SwiftUI.UIViewControllerRepresentableContext.coordinator` | 此构造簇属于 **EPUBPagingController 关联 representable 路径**，不能充当 TXT pager 正证。|
| TXT→PageCurl 静态边 | 未见 `TextReaderPageView` witness / `ReaderView` field projection / `0x100245ddc` caller 直接调用 `0x1004238c8`、`0x100429a1c` 或 `PageCurlReaderView` 构造 | **未证实**。|
| PageCurl→TXT page object 静态边 | PageCurl 的 `currentPage/previousPage/nextPage` field name 存在，但没有 type metadata 或 producer 证明其元素是 `TextReaderPageView/CoreTextPageUIView` | **未证实**。|

**答复主问题：**本样本中“TXT 页翻到底用何动画”**尚不能以静态证据判定**。已排除把 EPUB 的 UIPageViewController alloc 误用为 TXT 证据；已确认独立 PageCurl 实现使用 UIPageViewController 的 animated/非 animated 提交；但尚无 TXT→PageCurl 接入边。也未发现 TXT 页切换调用 `UIView.transition` 或 SwiftUI `withAnimation` 的闭合调用链，故二者同为**未证实**，不可据“未发现”写成排除结论。

---

## 三、翻页触发：点击/手势分派与动态 closure 的确切边界

### 1. `ReaderPagingTapGestureRecognizer` 的类型与实际可见回调形状

| 项 | 地址 / 指令 | 中文解释 |
|---|---|---|
| nominal 类型 | cstring `0x1009c08b0 _TtC10txt_reader...ReaderPagingTapGestureRecognizer`；metadata `0x100ac571c→0x1009dc1c8→0x100aaa018` | 该手势类真实存在，stored-field 名为 `trackedTouch,startPoint,startedAt,endPoint`。|
| 点击入口 | `0x1003a5150` 被 r2 识别为 `method.txt_reader.ReaderSelectableTextView.handleReaderTap:`；`0x1003a5184 bl 0x1003a5098` | SelectableTextView 的 handler 调用点击处理函数。|
| state gate | `0x1003a50ac adrp x8,0x100b64000; 0x1003a50b0 ldr x1,[x8,#0x9e8]; 0x1003a50b4 bl objc_msgSend; 0x1003a50b8 cmp x0,#3; 0x1003a50bc b.ne 0x1003a5140` | selector slot `0x100b649e8` 指向 methname `state`；只有返回值 3 才继续。|
| 点击坐标 | `0x1003a50c4 ldr x1,[x8,#0x9e0]; 0x1003a50cc mov x2,x20; 0x1003a50d0 bl objc_msgSend; 0x1003a50d4 fmov d8,d0; 0x1003a50d8 fmov d9,d1` | slot `0x100b649e0` 指向 `locationInView:`；其 CGPoint 的 `d0/d1` 被保存。|
| 命中/锁门 | `0x1003a50dc bl 0x1003a4bd0; 0x1003a50e0 cbz x1,0x1003a50fc` | `0x1003a4bd0` 对当前选择/文本范围等多项状态筛选；返回第二 word 非零时退出，不进入页转 callback。它不是明确的“翻页 API”。|
| 动态页转 callback | `0x1003a5100 ldr x8,[...,#0x6c8]; 0x1003a5104 add x8,x20,x8; 0x1003a5108 ldr x19,[x8]; 0x1003a510c cbz x19,...; 0x1003a5110 ldr x20,[x8,#8]; 0x1003a511c fmov d0,d8; 0x1003a5120 fmov d1,d9; 0x1003a5124 blr x19` | callback 是 `{invoke,context}` closure；向其传递两个浮点坐标。实际 invoke 地址只在运行时从对象字段装载，静态样本没有固定 target。|

因此可证实调用图是：

```text
ReaderSelectableTextView.handleReaderTap: @0x1003a5150
  → 0x1003a5098
    → [gesture state] == 3
    → [gesture locationInView:]，保留 CGPoint(d0,d1)
    → 0x1003a4bd0（状态/选择门）
    → 动态 closure invoke @0x1003a5124（坐标作为 d0,d1）
```

**未证实：**该 closure 是 `ReaderView._queuedPageTurnDirection`、`PageCurlReaderView.onPreviousPage/onNextPage`、普通翻页、显示/隐藏 controls 中哪一个；没有 runtime closure target 或安装写点，不得将 `blr x19` 命名为“下一页”。

### 2. PageCurl 手势的已命名方法只可证明其存在，不可反向等同 TXT tap

`PageCurlReaderView.Coordinator` 的 ObjC/Swift bridge 方法名可由 r2 直接识别，例如：

```asm
0x1004223ac  ; method.txt_reader.PageCurlReaderView.Coordinator.applicationWillResignActive:
0x100422500  ; method.txt_reader.PageCurlReaderView.Coordinator.applicationDidBecomeActive:
0x100429d3c  ; method...gestureRecognizer:shouldReceiveTouch:  → mov w0,#1; ret
0x100429e20  ; method...gestureRecognizer:shouldRecognizeSimultaneouslyWithGestureRecognizer:
```

`0x100429d3c` 的 `mov w0,#1; ret` 是该 coordinator 对 `shouldReceiveTouch:` 无条件返回真。其余同时识别逻辑在 `0x100429e20→0x100429d44`，后者比较输入 gesture/对象身份。**这些是 PageCurl 的手势委托事实，不能证明 `ReaderPagingTapGestureRecognizer` 的 callback 静态指向此 Coordinator。**

### 3. `0x100426640` 的正确解释

```asm
0x10042661c  adrp x8,0x100b7f000
0x100426620  ldr  x8,[x8,#0x730]
0x100426624  add  x24,x20,x8
0x100426628  ldr  x26,[x24,#0x388]
0x10042662c  ldr  x23,[x24,#0x390]
0x100426630  mov  x0,x23
0x100426634  bl   swift_retain
0x100426640  blr  x26
0x1004266c4  bl   0x100429210
0x1004266c8  bl   0x100420180
```

此处是 closure `(invoke=x26, context=x23)` 的动态调用，之后才记录/继续调度。它**不是**可静态识别的 `setViewControllers:` 消息发送；也没有将它连接到 `0x1004238c8` 的 direct edge。任何“0x100426640 直接提交 UIKit 页”表述都不成立。

---

## 四、实现结论、可移植伪代码、待验证项

### 1. 已证实的分层实现模型

```text
TXT 静态页层（已证实）
TextReaderPageView (pageTextRange / absoluteStartOffset 等输入)
  → UIViewRepresentable coordinator 使用点
  → Core Text 页面状态更新：framesetter 替换 + visible range + setNeedsDisplay
  → CoreTextPageUIView.draw：CTFramesetterCreateFrame / CTFrameDraw

TXT 分页计算层（已证实但未接 UI）
0x100245ddc 真分页核心
  ← direct caller: 0x1002236a0 / 0x10035e508

PageCurl 层（已证实但未接 TXT）
PageCurlReaderView.Coordinator
  → 生成 block
  → UIPageViewController setViewControllers:direction:animated:completion:
  → completion UUID/state gate

点击层（已证实但 callback target 未还原）
ReaderSelectableTextView.handleReaderTap:
  → state==3 + locationInView:
  → dynamic closure(d0=x, d1=y)
```

### 2. 可直接实现的、证据保守的伪代码

```c
// PageCurl 提交：仅表达 selector ABI 与 animated 分支，不把页面对象归给 TXT。
void pageCurlSubmit(UIPageViewController *pager, NSArray *controllers,
                    NSInteger direction, bool animated, id completion) {
    [pager setViewControllers:controllers
                     direction:direction
                      animated:animated
                    completion:completion];
    // animated=false: 0x1004238c8..8e8
    // animated=true : 0x100429a08..a1c
}

// Text selection/tap 桥：callback 的业务归属未证实。
void handleReaderTap(UIGestureRecognizer *g, Owner *owner) {
    if ([g state] != 3) return;                    // 0x1003a50b4..50bc
    CGPoint p = [g locationInView:owner];           // 0x1003a50c4..50d8
    if (selectionOrStateGate(owner)) return;        // 0x1003a50dc / 0x1003a4bd0
    Closure cb = loadRuntimeClosure(owner);         // 0x1003a5100..5110
    if (cb.invoke) cb.invoke(cb.context, p.x, p.y); // 0x1003a511c..5124
}
```

### 3. 待验证项与下一步建议

1. **TXT→动画最终闭环（最高优先级）**：从 `ReaderView` 的 body/witness、`_suppressPageCurlUpdateAnimation`、`_queuedPageTurnDirection` 的首写及 closure capture 入手，找 `PageCurlReaderView` value 的构造（26-field aggregate）或 `TextReaderPageView` 分支。只有拿到该边，才可回答 TXT 是否使用 PageCurl。
2. **`ReaderView._page`（`+0x1f8`）类型/写入者**：以所有 `ldr/str [*,#0x1f8]` 和 resilient offset 访问为锚，要求同时取得首 store 来源、destroy/copy witness 或 metadata；当前不可命名为 Int、range 或 controller。
3. **点击 closure target**：找写入 `0x1003a5100` 所读取 closure slot的初始化路径，或运行时在 `0x1003a5124` 断点记录 `x19/x20`；随后才能把坐标映射到左右翻页/中间控件切换/选择菜单。
4. **卷曲 completion 的字段映射**：从 `0x100429a4c` 的 runtime offset table 映射到 field descriptor，优先闭合 `displayedPageID`、`isTapLocked`、`nativeTransitionActive` 与 `transitionID` 的成功/失败写回。
5. **TXT 刷新合流**：沿 `0x1002236a0`、`0x10035e508` 的三个返回分量消费者追踪，验证是否构造 `TextReaderPageView.pageTextRange` 或调用 `0x1003a1308`；在未发现前不得宣称分页自动重绘链已闭合。
