# 静页阅读（txt-reader 1.2.10）EPUB 翻页状态机专项（第 89 轮）

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`，arm64 Mach-O，image base=`0x100000000`，下文均为 vaddr；`fileoff=vaddr-0x100000000`。本报告只把 descriptor、原始 JS、反汇编和直接调用边已闭合的事实写为结论。Swift class 的运行时 field-offset vector 不在静态文件中，故**字段声明顺序不是物理槽偏移**。

## 一、对象、全字段表与状态边界

### 1. `EPUBPagingController`：没有声明 `currentPage/pageCount/generation/isTurning`

**事实。** type descriptor=`0x1009d8104`，field descriptor=`0x100aa385c`（`meta_all.json` / `meta_selected.txt`）。字段声明顺序如下：

|序号|字段名|可确认含义边界|
|---:|---|---|
|0|`pager`|持有 pager；具体类型及物理槽未证实。|
|1|`onResize`|可选回调字段。|
|2|`onRotationComplete`|可选回调字段。|
|3|`onCanvasTap`|画布点击回调字段。|
|4|`onCanvasSwipe`|画布滑动回调字段。|
|5|`onCanvasDragBegin`|画布拖动开始回调字段。|
|6|`canBeginBookmarkPull`|书签下拉准入回调/状态字段。|
|7|`onToggleBookmark`|切换书签回调字段。|
|8|`bookmarkOrigin`|书签手势起点/来源字段；精确类型未证实。|
|9|`$__lazy_storage_$_bookmarkPan`|惰性 `EPUBBookmarkPanGesture` 存储。|
|10|`rotationCanvas`|旋转期间画布字段。|
|11|`rotationID`|旋转 ID。|
|12|`isRotating`|旋转布尔状态。|
|13|`holdsRotationCanvas`|是否保留旋转画布的布尔状态。|
|14|`neighboursDrawable`|相邻页可绘制状态。|
|15|`selectionActive`|文本选择活动状态。|
|16|`mode`|模式字段；枚举值含义未证实。|

**依据（字段原文）：**`meta_selected.txt`：

```text
0x100ac5268 0x1009d8104 0x80010050 EPUBPagingController
pager,onResize,onRotationComplete,onCanvasTap,onCanvasSwipe,onCanvasDragBegin,
canBeginBookmarkPull,onToggleBookmark,bookmarkOrigin,$__lazy_storage_$_bookmarkPan,
rotationCanvas,rotationID,isRotating,holdsRotationCanvas,neighboursDrawable,
selectionActive,mode
```

**结论。** `currentPage/pageCount/generation/isTurning` **不是**该 controller 的 nominal field 名。页号/页数/渲染代际属于 `EPUBPageController`（见下）；“正在翻页”在本类没有名为 `isTurning` 的字段。不得把 `rotationID/isRotating` 改名为翻页 generation/isTurning。

### 2. `EPUBPageController`：实际承载章节、页号、总数、WebView 与 render generation

**事实。** type descriptor=`0x1009d814c`，field descriptor=`0x100aa3938`。完整声明字段：

```text
section, requestedPage, initialLocation, search, configuration, viewport,
safeArea, resources, webView, task, timeout, appearanceTask, appearanceKey,
appearancePending, snapshotPending, curlSnapshot, activeNavigation, source,
stopped, frontPreview, isOnScreen, renderGeneration, spinner, chapterTitleLabel,
page, count, ready, preservingVisiblePage, needsFreshPage, preparationTimedOut,
hasTextSelection, onPrepared, onSelection, onSnapshotReady, onFailure,
onInPlaceTurnFailure, onTap, onSwipe, curlPresentationActive
```

**中文解释。** `section/resources/webView`、`requestedPage/page/count`、`renderGeneration` 同在一个页面控制器声明中，故可确认 EPUB 章节内页状态由该对象簇保存；但未取得 runtime offset vector，不能报出上述每项的实例字节偏移。

**补充状态含义（严格限于名称）：**

* `page` 是当前显示/操作页字段名，`count` 是总页数字段名，`requestedPage` 是请求页字段名；
* `renderGeneration` 是渲染代际字段名；
* `appearancePending/snapshotPending/preparationTimedOut/needsFreshPage/preservingVisiblePage/curlPresentationActive` 是显式的异步/刷新/卷曲状态字段；
* 是否存在 `page` 与 `requestedPage` 的提交、取消、回滚比较，**未证实**。

### 3. 手势观察对象和自动阅读桥

**事实。** descriptor 直接给出：

```text
0x1009d8070 / 0x100aa37a8 EPUBPagingTapObserver:
trackedTouch,startPoint,startedAt,endPoint

0x1009d80a4 / 0x100aa37e8 EPUBPagingDragObserver:
nativeAtTouchDown,readNativeAvailability,touch,origin,beganAt,movementDelay,direction

0x1009d8274 / 0x100aa3c08 EPUBAutoScrollBridge:
canvas,running,speed,onInteraction,onBottom
```

另有类名 C-string：`0x1009b31e0 EPUBPagingTapObserver`、`0x1009b3270 EPUBPagingDragObserver`、`0x1009b3330 EPUBBookmarkPanGesture`、`0x1009b37d0 EPUBAutoScrollBridge.Coordinator`；偏好 key `0x1009b29b0 reader.epub.autoScrollSpeed`。

**结论。** 自动阅读桥的 declared state 是 `canvas/running/speed`，事件出口是 `onInteraction/onBottom`；这能确认“自动阅读组件”存在，**不能**从字段名推定其用 JS 连续 `scrollBy`、DisplayLink，或在底部自动调用下一章。

---

## 二、手势/点击到翻页出口：已闭合的调用链与未闭合的最终消费者

### 1. `tappedCanvas:` 只负责把 CGPoint 转交给 `onCanvasTap`；它本身不执行 JS 翻页

**事实。** ObjC 方法入口 `-[EPUBPagingController tappedCanvas:]`=`0x1000d9a00`（首 32 字节：`e923bb6df85f01a9f65702a9f44f03a9fd7b04a9fd030191a85400f008b541f9`）。关键指令：

```asm
0x1000d9a18  adrp x8, 0x100b70000
0x1000d9a1c  ldr  x8, [x8,#0x368]       ; runtime offset
0x1000d9a20  add  x8, x0, x8
0x1000d9a24  ldr  x19,[x8]              ; closure invoke
0x1000d9a28  cbz  x19,0x1000d9a98       ; nil 则返回
...
0x1000d9a34  adrp x8, 0x100b70000
0x1000d9a38  ldr  x8, [x8,#0x298]       ; 参数对象中 CGPoint 的动态偏移
0x1000d9a3c  add  x8, x2,x8
0x1000d9a40  ldp  d8,d9,[x8]            ; CGPoint.x/y
...
0x1000d9a54  mov  x0,x19
0x1000d9a58  mov  x1,x21
0x1000d9a5c  bl   0x1000c20e0           ; retain closure pair
0x1000d9a60  fmov d0,d8
0x1000d9a64  fmov d1,d9
0x1000d9a6c  blr  x19                   ; 以 d0/d1 调 closure
```

**中文解释。** x0 是 controller，x2 是触摸/画布参数；函数抽取两个 Double 后调用一个可选 closure。因此已闭合链是：`tappedCanvas:` → **动态 closure**（字段名在 descriptor 中最可能的候选是 `onCanvasTap`，但没有运行时 offset 对照，故此名称对应关系仍未证实）。函数内不存在 `evaluateJavaScript:`、`setViewControllers:direction:animated:completion:` 或 `scrollTo` 字符串构造调用。

### 2. 画布点击的上一层 gate：选中文本与模式状态可阻断，但字段实名未闭合

**事实。** `0x1000d9804` 从 weak owner 取一个 closure pair 并直接调用：

```asm
0x1000d9830  add x0,x19,#0x10
0x1000d9834  bl  swift_unknownObjectWeakLoadStrong
0x1000d9838  cbz x0,0x1000d9884
0x1000d9840  adrp x8,0x100b70000
0x1000d9844  ldr  x8,[x8,#0x378]
0x1000d9848  add  x8,x0,x8
0x1000d984c  ldr  x21,[x8]
...
0x1000d9858  mov x0,x21
0x1000d985c  mov x1,x22
0x1000d9860  bl  0x1000c20e0
0x1000d986c  blr x21
```

该函数随后读取两个 byte runtime-offset 状态：

```asm
0x1000d98a4  adrp x8,0x100b70000
0x1000d98a8  ldr  x8,[x8,#0x3c0]
0x1000d98ac  ldrb w8,[x0,x8]
0x1000d98b0  cmp  w8,#1
0x1000d98b4  b.ne 0x1000d98c8
0x1000d98b8  adrp x8,0x100b70000
0x1000d98bc  ldr  x8,[x8,#0x3c8]
0x1000d98c0  ldrb w8,[x0,x8]
0x1000d98c4  tbz  w8,#0,0x1000d98e8
```

**中文解释。** 可确认在某 owner 上有两个 byte 状态 gate；不能把 `0x3c0/0x3c8` 直接命名为 `selectionActive/isRotating`，因为这两个值是 runtime metadata offset，静态文件未提供 index→offset 对照。后续只生成一个 Bool，并无 page 算术或 WKWebView 调用，故不构成翻页落地。

### 3. 拖动/书签路径：状态枚举分支、`canBeginBookmarkPull` gate 与视觉平移已证；不是页号翻转实现

**事实。** `pulledBookmark:`=`0x1000da1cc`，直接调用 `0x1000d9f60`：

```asm
0x1000da1e0  mov x19,x0
0x1000da1e4  bl  objc_retain_x2
...
0x1000da1f8  mov x0,x21
0x1000da1fc  mov x20,x1
0x1000da200  bl  0x1000d9f60
```

`0x1000d9f60` 取手势 location 和 state，并按 state 分支：

```asm
0x1000d9f98  ... objc_msgSend            ; 取 location，d0/d1→d9/d8
0x1000d9fbc  ... objc_msgSend            ; 取 state
0x1000d9fc8  cmp x0,#3
0x1000d9fd0  cmp x0,#1
0x1000d9fd4  b.eq 0x1000da0e0
0x1000d9fd8  cmp x0,#2
0x1000d9fdc  b.eq 0x1000da11c
0x1000d9fe0  cmp x0,#3
0x1000d9fe4  b.ne 0x1000da1b0
0x1000da008  b    0x1000d9c5c
```

在 state=1 路径，`0x1000da0e0 bl 0x1000d9ab0`；被调函数读取可选 closure、要求其 Bool 结果为真：

```asm
0x1000d9ae0  ... runtime offset #0x380
0x1000d9aec  ldr x19,[x8]
0x1000d9af0  cbz x19,0x1000d9c30
...
0x1000d9b04  blr x19
0x1000d9b18  tbz w21,#0,0x1000d9c30
```

然后取当前 UIView，最终把横向平移交给 UIKit：

```asm
0x1000da150  ldr d0,[...,#0xe38]
0x1000da158  fmul d0,d8,d0
0x1000da168  fcmp d0,d1                  ; 上限钳制
0x1000da170  fcmp d8,0.0
0x1000da178  fcsel d1,d1,d0,ls           ; 按符号选平移
0x1000da184  bl   CGAffineTransformMakeTranslation
0x1000da1a4  mov  x0,x19
0x1000da1a8  bl   objc_msgSend
```

**中文解释。** 本路径是书签 pull 手势的 UIKit 横向 transform。它没有读 `EPUBPageController.page/count`、没有 `renderGeneration` 比较，也没有 `scrollTo` JS。因此不能把它当作章节内翻页实现；其 `canBeginBookmarkPull` 的字段身份虽与 descriptor 名高度吻合，但 closure physical slot 未对齐，仍严格记为**未证实**。

### 4. `onCanvasSwipe/onCanvasDragBegin` 是已声明出口；本轮未得到其 invoke→翻页消费者的连续边

**事实。** `EPUBPagingController` descriptor 含 `onCanvasSwipe,onCanvasDragBegin`（`0x100aa385c`），而 `EPUBPagingDragObserver` 有 `origin/beganAt/movementDelay/direction`（`0x100aa37e8`）。

**未证实。** 未取得：`EPUBPagingDragObserver.direction` 的阈值判定指令、对 `onCanvasSwipe` 或 `onCanvasDragBegin` 的 closure store/invoke、及其进一步到 `EPUBPageController.page`、JS 或 `UIPageViewController` 的调用边。故“拖动结果直接改页”的命题未证实。

---

## 三、实际页内定位、generation 校验、页边界与数据源

### 1. 页内翻页最终定位手段已证：WebView 内横向 `scrollTo(page*width,0)`

**事实（原始 JS C-string）。**

* `0x1009b48d0`：

```js
scrollTo(page * (window.jingyeEPUBPageWidth || innerWidth), 0); return true;
```

* `0x1009b3d20`：

```js
window.jingyeViewportAlignment = generation; getSelection()?.removeAllRanges();
window.jingyeHadSelection = false;
scrollTo(page * (window.jingyeEPUBPageWidth || innerWidth), 0); return true;
```

**中文解释。** 对已加载章节内的页面定位，二进制确有按页宽横向滚动的 JS。该 JS 执行后只在 Web document 内更新 `scrollX`；静态证据尚未把某一 `onCanvasTap/onCanvasSwipe` closure 与该脚本构造调用连起来。

### 2. generation/alignment 状态机已由 JS 闭合

**事实（`0x1009b3950` 原文）。**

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

**中文解释（可直接实现的伪代码）：**

```c
bool align(page, generation, viewportWidth?, viewportHeight?) {
    window.jingyeViewportAlignment = generation;
    width = viewportWidth ?? window.jingyeEPUBPageWidth ?? innerWidth;
    repeat (40) {
        if (window.jingyeViewportAlignment != generation) return false;
        if (!viewportMatchesWithin1px()) { await 50ms; continue; }
        if (abs(scrollX-page*width) >= 1 || abs(scrollY) >= 1) scrollTo(page*width, 0);
        await 30ms;
        if (window.jingyeViewportAlignment != generation) return false;
        if (viewportMatchesWithin1px() && abs(scrollX-page*width)<1 && abs(scrollY)<1)
            return true;
    }
    throw Error("EPUB page viewport is not aligned");
}
```

**状态结论。** 新 generation 覆盖 `window.jingyeViewportAlignment` 时旧请求返回 `false`；成功条件是 viewport 和两个 scroll 坐标均在 1 px 内；40 次失败抛异常。Swift 对 `false`/异常是否复位 `page/requestedPage`、是否重新加载或提示错误，**未证实**。

### 3. 页数与章节内右边界已证；跨章节边界未证实

**事实（`0x1009b6500` 原始 JS）。**

```js
const count = Math.max(1, Math.ceil((contentRight - 1) / pageWidth));
const extent = document.createElementNS('http://www.w3.org/1999/xhtml', 'div');
extent.id = 'jingye-epub-extent';
extent.style.cssText = `position:absolute!important;left:${count * pageWidth - 1}px!important;top:0!important;width:1px!important;height:1px!important;opacity:0!important;pointer-events:none!important;`;
document.documentElement.appendChild(extent);
return count;
```

`contentRight` 来自非隐藏文本 Range 与 `img,svg,video,canvas,object,iframe,hr` 的最大 `rect.right+scrollX`；`excluded` 为：

```js
'script,style,noscript,template,[hidden],[data-jingye-search],[data-jingye-annotation]'
```

**中文解释。** 章内总页数 `count=max(1,ceil((contentRight-1)/pageWidth))`。透明 1px extent 在 `count*pageWidth-1`，目的是避免末页 `scrollTo((count-1)*pageWidth,0)` 被 WebKit clamp。这个机制只保证**当前章节最后一页可达**，没有任何 `section/spine +1` 指令。

**未证实（章首/章末）。** 本轮没有观察到下列连续链：`page==0 / page==count-1` 判定 → `section/spine ±1` → 相邻 href/resource → 新 `EPUBPageController.section/resources/webView` → page/reset/对齐。因此“到章末自动下一章”及“到章首自动上一章”均未证实。存在 `ReaderChapterProgress.onPreviousChapter/onNextChapter` 字段和 Readium OPF spine XPath，只能证明 UI/API 与解析能力存在，不能替代 CFG。

### 4. `UIPageViewController`：卷曲容器 API 存在；数据源实现类/返回 controller 未闭合

**事实。** 先前材料已定位 UIKit selector/导入：

```text
initWithTransitionStyle:navigationOrientation:options:
setDataSource:
setDelegate:
setViewControllers:direction:animated:completion:
UIPageViewControllerDataSource
UIPageViewControllerDelegate
```

另有 PageCurl 对象状态 `preparedFronts/preparedBacks/pendingColdTurn/pendingLogicalDirection/pendingGestureTarget/nativeTransitionActive`（见既有 `EPUB-完整实现.md`）。

**未证实。** 本轮没有命中 `pageViewController:viewControllerBeforeViewController:` / `...After...:` 实现函数、也没有 `setDataSource:` 的 EPUB-owned caller 与返回 `EPUBPageController` 的直接数据流。因此不能把 `EPUBPagingController` 认定为 `UIPageViewControllerDataSource`，不能报告 before/after 返回什么控制器，也不能声称 `setViewControllers` 是本页内点击翻页的实际调用。

### 5. 创建/复用、预取队列：只有字段可证，策略未证

**事实。** `EPUBPageController` 声明 `task/timeout/appearanceTask/appearancePending/snapshotPending/curlSnapshot/frontPreview/needsFreshPage/preparationTimedOut/onPrepared/onSnapshotReady/onInPlaceTurnFailure`；这些字段说明其具有加载、外观、快照与就地翻页失败的状态接口。

**未证实。** 没有名为 `reusedPageCount`、reuse queue、prefetch queue 的字段；也没有 `EPUBPageController` alloc/init 调用链与“回收旧 controller/预热相邻 controller”的完整循环。因此复用队列、预取数、`preparedFronts/Backs` 是否指相邻章，均未证实。

---

## 四、可复现的状态机、自动阅读结论、待验证项

### 1. 已证范围内的状态机（非补全版）

```text
[章节 WebView 已布局]
    │  JS 计算 count=max(1,ceil((contentRight-1)/pageWidth)) @0x1009b6500
    ▼
[EPUBPageController: page/count/renderGeneration/ready ...]
    │  外部请求定位（Swift caller 未闭合）
    ▼
[JS 对齐请求]
    ├─ generation 改变 → return false
    ├─ viewport/scroll 40 次内达 <1px → return true
    └─ 40 次失败 → throw “EPUB page viewport is not aligned”
    │
    └─ 对齐方式：scrollTo(page*width,0) @0x1009b3950/0x1009b48d0

[canvas tap] --0x1000d9a00--> 取 CGPoint(d0,d1) --> 动态 closure `blr x19`
[bookmark pull] --0x1000da1cc--> 0x1000d9f60 状态分支 --> CGAffineTransform translation
```

**边界声明。** 图中的“外部请求定位”到 JS 的 Swift 调用边、tap/swipe closure 的实际 consumer、UIPageViewController data source、跨章转换和提交/回滚均未证实，不能填为实现事实。

### 2. `EPUBAutoScrollBridge` 的可确认职责

**事实。** `EPUBAutoScrollBridge` 字段=`canvas,running,speed,onInteraction,onBottom`（descriptor=`0x1009d8274`，field descriptor=`0x100aa3c08`）；`reader.epub.autoScrollSpeed` 字符串=`0x1009b29b0`。

**中文解释。** 它是把 EPUB canvas 接入自动阅读状态（启停、速度）并向外报告 interaction/bottom 的 bridge。`onBottom` 表明它具有“到达底部”事件出口；并不证明该事件会自动翻下一页或下一章，亦不证明滚动算法是 JS、WKScrollView 或 DisplayLink。

### 3. 待验证项与下一步建议

1. 真机在 `EPUBPagingController` metadata 初始化后 dump 17 项 field-offset vector，先对齐 `onCanvasTap/onCanvasSwipe/onCanvasDragBegin`；对 closure pair store 与 `0x1000d9a00` 的 `blr x19` 下断，闭合 tap→consumer。
2. 对 `EPUBPageController` 的 `page/count/requestedPage/renderGeneration` runtime offset 设 watchpoint；同时 hook `WKWebView evaluateJavaScript:completionHandler:`，记录 script 是否为 `0x1009b3950/0x1009b48d0`，以获得 Swift→JS 定位调用边和成功/失败写回。
3. hook `EPUBAutoScrollBridge.onBottom` closure store/invoke，记录 callback stack 是否命中 `onCanvasSwipe`、page request 或 chapter callback；在未命中前禁止宣称自动翻章。
4. 在 `UIPageViewController setDataSource:`、before/after datasource selector 和 `setViewControllers:direction:animated:completion:` 上断点，记录 receiver class 及返回 controller，才可闭合 data source 与卷曲转场。
5. 对 `ReaderChapterProgress.onPreviousChapter/onNextChapter` 的生产/调用处记录 section/spine、href/resource、旧/新 `page/count`，以取得章界比较及 `section±1` 的首条真实 CFG。
