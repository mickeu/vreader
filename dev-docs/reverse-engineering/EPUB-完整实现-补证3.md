# EPUB 完整实现补证 3

> 分析开始：2026-12-16。证据标准：仅记录已由 arm64 指令、可复现字节或既有素材交叉确认的结论；无法闭合处明确标为“未证实”。

## 1. 已确认：几何链并非在参数字典处硬编码 padding

### 1.1 分页五元组仍是 `x20` 的五个连续 Double

**事实。** 在 `0x1000c96d4`，`side/top/bottom/width/height` 的字典值分别来自 `[x20+0x10]`、`[x20+0x18]`、`[x20+0x20]`、`[x20]`、`[x20+8]`（详见补证（二）表 1.1）。这是从 `ldr/ldp dN,[x20,#imm]` 后直接 `str dN,[dictionary-slot]` 得到的，不是 JS 的 32/12 fallback。

### 1.2 上游调用与坐标转换证据

**事实。** `0x1000c9e4c` 是一个接受两枚 FP 入参的闭包/函数入口：

```asm
0x1000c9e70  mov  x20,x1
0x1000c9e74  mov  x22,x0
0x1000c9e78  fmov d8,d1
0x1000c9e7c  fmov d9,d0
```

其后该函数经 `0x1000c9f50/0x1000c9f54: bl 0x1000ca0ac` 取几何对象并传给五元组构造（此前报告已逐点复核）。几何支路 `0x1000ca45c` 内，`0x1000ca4fc–0x1000ca51c` 以 WebView/来源 View 及 FP point 调 Objective-C 消息；此前 selector-ref 已解析为 `convertPoint:fromView:`；返回后：

```asm
0x1000ca520  fmov d11,d0
0x1000ca524  fmov d10,d1
```

且 `0x1000ca564–0x1000ca5a0` 用这两个返回浮点值组装键 `x`/`y` 的字典。因此可证实：分页几何路径确实包含来源坐标到 WebView 局部坐标的转换。

### 1.3 padding 算式结论

**未证实。** 尚未取得把最终五 Double 的 `+0x10/+0x18/+0x20` 与 `ReaderSettings.pageSidePadding`、`safeAreaInsets` 或固定数值关联的 `fadd/fsub/fmov/str` 闭环。上述 `convertPoint:` 只证明坐标变换，不能推出边距来源或公式。检索范围：`full.asm` 中 `0x1000c9e4c–0x1000ca6dc`，以及 `ReaderSettings` 描述符/字段表；本轮未找到可命名的 Swift field offset。

## 2. generation 与定位失败续体

### 2.1 `renderGeneration` 是 EPUBPageController 的字段名；本调用取值字段偏移未证实

**事实（字段归属）。** C-string 连续对象簇中，`0x1009b3520` 为 `_TtC10txt_reader18EPUBPageController`，后续 `0x1009b3610` 是 `renderGeneration`；同簇还含 `requestedPage/viewport/curlSnapshot/frontPreview/page/onFailure`。这可证明 `renderGeneration` 被编译进 EPUB 页控制器元数据/字段命名簇。

**事实（定位调用参数）。** `0x1000e1208–0x1000e140c` 建四项字典，其中 `0x1000e1228–0x1000e1244` 写 `generation`，值在该点已位于 `x27`；脚本位于 `0x1009b3950`，第一句 `window.jingyeViewportAlignment = generation`。每次脚本启动均无条件覆写同一窗口全局；旧 invocation 在循环前、scroll 后各比较一次该值，不同即 `return false`。因此“新调用覆盖全局、旧调用由 generation 不等取消”已闭合。

**未证实。** `x27` 是否直接由 `EPUBPageController.renderGeneration` load、该字段内存偏移、递增/赋新值指令和 generation 生命周期；检索了定位任务窗口 `0x1000e1208–0x1000e1a64`、字段表及字符串索引，未取得可将寄存器来源回溯到命名字段的稳定偏移链。

### 2.2 40 次失败：错误从 `+0x218` 被消费并作为 continuation 的第二个参数转发

**事实。** 异步定位错误支路此前已定位：错误对象写入任务状态 `[task+0x218]` 后转 `0x1000e19f4`。该地址后的 thunk 为：

```asm
0x1000e1a48  ldr x0,[x22,#0x1b8]
0x1000e1a4c  bl  0x100977030        ; release/销毁持有对象
0x1000e1a50  ldr x20,[x22,#0x218]   ; 取保存的 error
0x1000e1a54  ldr x0,[x22,#0x8]      ; continuation/function pointer
0x1000e1a64  br  x0                 ; tail-call
```

按 arm64 ABI，`x20` 非参数寄存器；此 thunk 在 `br x0` 前未把它写入 `x1/x2`。故能严格确认的是：失败 continuation 通过其 capture/context 自行读取/利用 task 的 `+0x218`，而非本 thunk 直接把 error 寄存器传参。其实际目标由 `[x22+8]` 动态取得，静态地址未解析；是否显示错误、重试或回滚均**未证实**。检索范围：`0x1000e19f4–0x1000e1a64`。

## 3. PagedEPUB/EPUBPagingController：字段、回调与预加载边界

### 3.1 可证实的对象状态

* `PagedEPUBView.Coordinator` 字段簇从 `0x1009b2fe0` 起：`lastTurnID(0x1009b3075)`、`pages`、`safeArea(0x1009b309b)`、`pending`、`transitioning`、`turnQueue`、`inputGeneration`、`turnRevision`、`dragOrigin`、`programmaticTarget`、`inPlaceTurnPending`、`queuedPreloads(0x1009b3153)`、`nativeGeneration`、`waitingTurn`、`displayed`、`pendingCurlTarget`、`resources`。
* `EPUBPagingController` 从 `0x1009b3380` 起，字段/闭包命名包括 `pager`、`onResize`、`onRotationComplete`、`onCanvasTap`、`onCanvasSwipe`、`onCanvasDragBegin`、`canBeginBookmarkPull`、`onToggleBookmark`、`rotationCanvas`、`rotationID`、`isRotating`、`holdsRotationCanvas`、`neighboursDrawable(0x1009b34f0)`、`selectionActive`。
* `EPUBPageController` 从 `0x1009b3520` 起，含 `onPrepared`、`onSelection`、`onSnapshotReady`、`onFailure`、`onInPlaceTurnFailure`、`onTap`、`curlPresentationActive`（分别 `0x1009b36b1/36bc/36c8/36d8/36f0/3705/3710`）。
* 卷曲协调器字段簇中可证实 `displayedPageID=0x1009c0b5c`、`displayedSortKey=0x1009c0b70`、`transitionID=0x1009c0e51`。

这证明 Paged EPUB 设计中确有排队预加载、邻居可绘制判断、原生 generation、in-place-turn-failure 与卷曲转换身份状态；不能以字段名替代控制流。

### 3.2 章节切换状态机、取消回滚、相邻章预加载

**未证实。** 目前没有找到 `onMove/onNavigate` 作为 `PagedEPUBView` 字段；全局 `onMove` 字符串位于 `0x1009bf7b8`，与 EPUB 对象簇相距约 `0xc4k`，不能归属。`onEndAttempt` 在 `0x1009aa67b`，邻近 `EbookControlsTap`/连续滚动对象，亦不能归属分页 EPUB。`queuedPreloads/neighboursDrawable` 仅证明存在该命名状态，尚无 BL/分支证明它会预加载前后章节。

同理，未取得 `transitionID/displayedPageID/displayedSortKey` 的 store、completion 比对、取消分支或回滚 store，故取消是否回滚及其算法未证实。检索范围：`cstring_addr.txt` 的字段簇、`fieldmd.txt`、`full.asm` 全文关键字符串/类名交叉；尚需以 metadata field offset 反搜 load/store 才能闭合。

## 4. 进度提交链

**未证实。** 已确证的素材仅有：`Book` 持久化字段 `_readingOffset` 位于 `0x1009b99a6`；`ReaderProgressWriter` 类名位于 `0x1009b9a10`，其邻接字段 `directory/journalLock` 在 `0x1009b9a37/0x1009b9a41`，且 journal/persistence 字符串为 `ReaderProgressJournal` (`0x1009b9da0`) 与 `reader.progress-persistence` (`0x1009b9dc0`)。这只能证明存在阅读进度存储组件。

在本轮已检索的 EPUB 控制器地址簇、`full.asm` 及字符串/字段表中，没有得到 `EbookReaderView/PagedEPUBView → Book._readingOffset` 或 `→ ReaderProgressWriter` 的完整 `bl` 链；也没有可归属的 closure 地址及其 capture。不得把“同二进制中共存”写作调用关系。

## 5. `ReaderSettings` / page-mode 默认值

**事实。** 给定的 Swift 描述符地址实际有可复现原始字节：

```text
0x1009d8e38 (ReaderSettings descriptor 起点) 51 00 00 00 28 e4 ff ff 45 7c fa ff ...
0x1009d8f54 (ReaderPageMode descriptor 起点) 52 00 00 00 0c e3 ff ff 64 7c fa ff ...
```

`reader.settings.v1` 和 `reader.settings.byFormat.v1` 分别是 `0x1009b9a90/0x1009b9ab0`；附近 coding/property 字符串可证实 `paragraphSpacing(0x1009b9ad0)`、`characterSpacing(0x1009b9af0)`、`firstLineIndentCharacters(0x1009b9b40)`、背景/文字颜色和设计字段。UI/脚本另可证实 fontSize、lineHeight 被消费，但不能反推 model 初始化值。

**未证实。** 在 `full.asm` 中未得到 `ReaderSettings.init(from:)` 或默认 `init` 的已识别入口与“常量载入 → 对应字段 store”的闭环；故 fontSize、lineSpacing、firstLineIndent、pageSidePadding、pageMode、theme 的默认值/枚举 raw value 全部未证实。检索范围：settings key/字段字符串、两个 descriptor 原始记录、全反汇编的相关 ADRP；JS `top=32/bottom=12` 仍仅为缺参 fallback，不能冒充 settings 默认。

## 6. EPUBBackPageController 与 curl snapshot

### 6.1 已闭合的快照调用路径

`takeSnapshotWithConfiguration:completionHandler:` 的 selref 为 `0x100b64c40`；EPUB 地址簇中的直接 `bl 0x100976964` 调用点含 `0x1000c7e7c/0x1000c907c/0x1000ce0e0/0x1000d32cc/0x1000e06a0/0x1000e1b9c/0x1000e40f0`。以 `0x1000c7954` 分支为已复核样本：此前已证实构造 `WKSnapshotConfiguration`、设置 `afterScreenUpdates=true`、设置 snapshot width，最后在 `0x1000c7e68–0x1000c7e7c` 对 WebView 发送该 selector。因此 EPUB 确实使用 WKWebView snapshot API，不是只有导入声明。

另一路 `0x1000c6f18–0x1000c6f2c` 调图像 renderer selector；该窗口明确存在后续结果分支，但尚未把结果写点映射至命名属性。`curlSnapshot` (`0x1009b35d2`) / `frontPreview` (`0x1009b35f0`) / `onSnapshotReady` (`0x1009b36c8`) 均属于 EPUBPageController 字段簇。

### 6.2 背页装配与翻转矩阵

**已证实的最小结论：**`EPUBBackPageController` 类名在 `0x1009b3730`，紧随其后的字段名为 `front` (`0x1009b3759`) 和 `mirror` (`0x1009b375f`)；所以背页控制器设计中至少保留两表面引用。

**未证实。** 未取得该类初始化/`loadView` 的可识别入口、front/mirror UIView 装配 `bl` 链，亦未取得 `CGAffineTransform`/CATransform3D 赋值常量或矩阵 store；因此不能给出翻转轴、scale 或矩阵。`curlSnapshot` 的具体写入点和 `onSnapshotReady` 调用 closure 同样未闭合。检索范围：`full.asm` 的 EPUB 代码区（含全部 snapshot call）、字符串/字段簇；未能由 selector xref 抵达背页属性 store。

## 待验证与下一步

1. 解析 Swift nominal/type descriptor 的 field offset vector，以 `renderGeneration`、`displayedPageID`、`transitionID` 的真实偏移全二进制反搜 `ldr/str`，恢复提交、取消与回滚 CFG。
2. 对 `ReaderSettings` descriptor 的 relative pointers 解码到函数实体，筛选 `fmov/mov` 后对象字段 store，方可报告默认值。
3. 使用 `ReaderProgressWriter` metadata/vtable 地址和 `_readingOffset` field offset 做反向调用图，必须追到 EPUB closure 的 `bl` 才能宣称提交链。
4. 从 WK snapshot completion block 的 invoke 地址继续反向追 capture，定位 `curlSnapshot/frontPreview/onSnapshotReady` 写入；再定位 `EPUBBackPageController` 的 init/loadView 与 transform selector。
