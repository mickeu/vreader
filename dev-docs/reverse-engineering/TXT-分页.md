# 静页阅读 txt-reader 1.2.10：TXT 分页（Core Text）取证报告

## 结论

### 1. 已证实：TXT 分页核心位于 `0x100245530` 起的后台任务循环，以 `CTFramesetterCreateFrame` + `CTFrameGetVisibleStringRange` 切出连续 UTF-16 范围

**证据（可复核指令）**

- `0x10024553c: cmp x25,x23`；`0x100245540: b.ge 0x10024594c`：`x25` 是循环当前相对偏移，`x23` 是总长度，达到末尾退出。
- `0x1002455f8: ldr x0,[x19,0x48]`，`0x100245600: cbnz x0,0x100245610`，空时：`0x100245604: ldr x0,[x19,0x98]`，`0x100245608: bl CTFramesetterCreateWithAttributedString`，随后 `0x100245610: str x0,[x19,0x48]`。故任务对象工作区 `+0x48` 保存并复用 framesetter；为空才由其 attributed string（工作区 `+0x98`）重建。
- `0x100245614: mov x1,x25`（CFRange.location）、`0x100245618: mov x2,0`（CFRange.length=0）、`0x10024561c: ldr x3,[x19,0x58]`（path）、`0x100245624: bl CTFramesetterCreateFrame`。
- 紧接 `0x10024562c: bl CTFrameGetVisibleStringRange`，返回 `x0=location,x1=length`；`0x100245630: mov x21,x1` 保存可见长度。正常/重建 framesetter 两条路径均如此；另一条路径在 `0x100245728..0x100245748` 完全重复。
- 页记录写入：`0x1002457bc: ldr x8,[x19,0xe8]` 后，`0x1002457c0: adds x23,x8,x25`，`0x1002457c8: adds x27,x8,x28`，`0x1002457d0: adds x26,x8,x26`；`0x100245804/808/810` 将这三个数写入新数组元素的三个字段；`0x100245830` 写第四字段；`0x100245844` 写第五字段。紧后 `0x1002458a4: adds x25,x25,x24`，并跳回 `0x10024553c`。其中 `x24` 在 `0x100245798..7a0` 被设为 `min(x27,x21)`，因此下一页推进量为可见长度和剩余候选长度的较小值。
- 可见长度为零的保护是明确存在的：`0x100245798: cmp x27,x21; 0x10024579c: csel x24,x27,x21,lt; 0x1002457a0: cmp x24,1; 0x1002457a4: b.lt 0x100245a14`。即在长度 `<1` 时不执行 `x25 += x24` 的正常入页路径，跳至特殊处理；该特殊分支最终语义（是强制推进还是结束）本轮未完全恢复，不能声称具体兜底公式。

**已证实的伪代码（未填入未证实字段语义）**
```c
framesetter = task.framesetter;             // task + 0x48
while (current < totalLength) {
    if (framesetter == NULL) {
        framesetter = CTFramesetterCreateWithAttributedString(task.attributedString /* +0x98 */);
        task.framesetter = framesetter;
    }
    frame = CTFramesetterCreateFrame(framesetter,
             CFRangeMake(current, 0), task.path /* +0x58 */, NULL);
    visible = CTFrameGetVisibleStringRange(frame);
    n = min(visible.length, candidateRemaining);
    if (n < 1) goto special_zero_or_negative_path;  // 0x1002457a0/7a4
    appendPageRecord(/* absolute offsets based on task+0xe8 and current */);
    current += n;                         // 0x1002458a4
}
```

### 2. 已证实：分页有一个 `TextPaginator` 类型、一个内存/磁盘页范围缓存类型和一个 actor 工作队列；但它们的具体调用入口、缓存 key、容量及失效条件未证实

**类型与字段证据**

- `__cstring 0x1009bac20` 是 `_TtC10txt_reader13TextPaginator`；`0x1009bac40` 是 `_TtC10txt_reader26ReaderPageRangeMemoryCache`；`0x1009bacf0` 是 `_TtC10txt_reader20ReaderPaginationJobs`。
- Swift field descriptor `0x100aa6404`：record-size `0x0c`、field-count `5`，逐项 name-relative-offset 解析为：`lock, diskLock, cache, keys, generations`。这是 `ReaderPageRangeMemoryCache` 的确证字段布局（字段偏移仍需从 class metadata 的 field-offset vector 复核）。
- `0x100aa646c`：字段为 `$defaultActor, jobs`，是 `ReaderPaginationJobs` 的字段描述符。说明 jobs 由 actor 隔离，但尚不能由此推出队列类型或并发数。
- `0x100aa5190`（值/持久记录）：`bookId, pageIndex, startOffset, length, styleSignature, layoutStartOffset, layoutEndOffset`；同布局的 class/持久化描述符在 `0x100aa5768`。这证实**页范围持久项至少含 bookId、页号、start、length、styleSignature、布局区间**，不是对缓存 key/唯一索引的完整证明。
- `0x100aa62e4`：`CachedBookText` 字段为 `text,indexLock,cachedIndex,cachedScrollBlocks,cachedScrollItems,textCost,disk,book,cachedIdentity,generation`；其中 generation 字段客观存在。

**未证实**：内存 cache 容量/LRU 阈值；`keys` 内的 key 组合；磁盘读写函数地址；`generations` 与失效的比较逻辑；`ReaderPaginationJobs.jobs` 的实际 element/key；页码到 offset 的完整调用链。不能据类型/字段名编造这些内容。

### 3. 已证实：`CoreTextPageUIView` 把 attributed text、范围和 framesetter 保存为三个字段；绘制时 UIKit 坐标系先翻转，再为整个 bounds 建 path、取指定 range 的 CTFrame，最后 `CTFrameDraw`

**字段布局证据**

- `0x100aa8348`（record-size 12、18 fields）字段依序：`textView, config, interactionState, touchStartPoint, latestPoint, touchStartTime, longPressWorkItem, touchStartedWithSelection, textFrame, canvasSize, baseOffset, onTapLocation, onSwipe, onPullDownOffset, onPullDownBookmark, onSelectionStateChange, lastReportedSelectionState, pendingSelectionState`。这确证 `CoreTextPageUIView`（或其紧邻的手势/文本 UIView 类型）保存 `textFrame/canvasSize/baseOffset`。
- `0x100aa8470`（3 fields）：`attributedText, visibleRange, cachedFramesetter`。这是用于绘制分页 text 的缓存对象/值布局；其具体 Swift 类型名未由 fieldmd 单独给出，故不得断言它就是 `TextPaginator`。
- `0x100aa8430`（4 fields）：`layoutSignature, attributedSignature, attributedText, colorSignature`，属于 `CoreTextPageUIView` 附近的协调器/缓存状态（类型归属需要 metadata 链继续复核）。

**draw 调用点证据：函数 `0x1003d5c50`（入口在此前，以下为核心体）**

- 当前 context：`0x1003d5c6c bl UIGraphicsGetCurrentContext`；空指针直接离开：`0x1003d5c78 cbz x0,0x1003d5dc8`。
- 单位文本矩阵：`0x1003d5c80 mov x8,0x3ff0000000000000`，`0x1003d5c84..c90` 在栈上构造 `[1,0,0,1,0,0]`，`0x1003d5c94 bl CGContextSetTextMatrix`。
- 翻转：`0x1003d5ca0 bl CGRectGetHeight` 得 bounds 高；`0x1003d5cac fmov d0,xzr`、`0x1003d5cb0 mov x0,x19`、`0x1003d5cb4 bl CGContextTranslateCTM`，即 translate `(0,height)`；`0x1003d5cb8 fmov d0,1.0`、`0x1003d5cbc fmov d1,-1.0`、`0x1003d5cc4 bl CGContextScaleCTM`，即 scale `(1,-1)`。
- path：`0x1003d5cc8..cd0` 取 bounds；`0x1003d5cd4 mov x0,0`；`0x1003d5cd8 bl CGPathCreateWithRect`。因此本 draw 的 Core Text path 是完整 view bounds，不是在此函数里额外 inset 后的 rect。
- range/frame：`0x1003d5cf0 ldp x20,x23,[x22]`，`0x1003d5cfc mov x1,x20; 0x1003d5d00 mov x2,x23; 0x1003d5d04 mov x3,x21; 0x1003d5d0c bl CTFramesetterCreateFrame`；这里 `x20/x23` 是保存的 range location/length，`x21` 是刚建 path。
- 空可见 range 不画：`0x1003d5d14 bl CTFrameGetVisibleStringRange; 0x1003d5d18 cmp x1,1; 0x1003d5d1c b.lt 0x1003d5dac`。
- 最终绘制：`0x1003d5da0 mov x0,x20; 0x1003d5da4 mov x1,x19; 0x1003d5da8 bl CTFrameDraw`。
- `0x1003d5d20..d98` 在 `CTFrameDraw` 前遍历 `func.1003d5640` 返回数组：每项取 rect（d8..d11）、取颜色并 `CGContextSetFillColorWithColor`/`CGContextFillRect`。这是 selection/highlight 预涂层，但项的业务来源未证实。

**关于 `canvasSize/baseOffset/textFrame`**：字段确实存在（`0x100aa8348`），但本轮尚未把 draw 入参/ivars 与 field-offset vector 逐一对应；不能声称 `canvasSize` 是该 path 的来源，亦不能声称 `baseOffset` 已参与 `CTFrameDraw`。上面 draw 实测使用的是 `bounds` 和保存的 `textFrame` range。

### 4. 已证实：卷曲容器有独立 `PageCurlPageController`，准备态字段存在；是否以 `UIPageViewController(.pageCurl)` 直接承载 Core Text 页、本轮未证实

**证据**

- `0x1009c0fc0`：`_TtC10txt_reader22PageCurlPageController`；`0x100aaa358` 字段为 `pageID, absoluteStartOffset, pageView`。因此卷曲页控制器明确持有逻辑 page ID、绝对起点和 page view。
- `0x100aaa120`（46 fields）确证卷曲容器状态：`parent,pageController,displayedPageID,displayedSortKey,styleCacheKey,isInteracting,isTapLocked,sceneIsActive,...,preparedFronts,preparedBacks,frontPreparationScheduled,pendingColdTurn,pendingLogicalDirection,pendingGestureTarget,pendingGestureOrigin,pendingGestureStyle,nativeTransitionActive,...`，以及各手势和 overlay 字段。字段字符串也位于 `0x1009c0b8f`（isInteracting）、`0x1009c0b9d`（isTapLocked）、`0x1009c0c7e`（preparedFronts）、`0x1009c0c8d`（preparedBacks）、`0x1009c0ca0`（frontPreparationScheduled）、`0x1009c0cba`（pendingColdTurn）。
- `0x100aaa0bc` 另确证旋转相关字段：`pageController,canRevealRotatedPage,onRotationComplete,rotationTask,rotationSnapshot,rotationID,backdropKey`；字符串 `rotationSnapshot` 在 `0x1009c0af0`。
- 二进制导入表确有 Objective-C `UIPageViewController` 类及 `UIPageViewControllerOptionSpineLocationKey`（`rabin2 -i`）；但导入存在不能证明初始化 transitionStyle 是 `.pageCurl`，更不能证明 CoreText 页“直接交给”它。此问的肯定/否定结论为**未证实**。
- 点击、滚动/手势通知、`isTapLocked/isInteracting` 的置位/清除点、prepared front/back 的字典/数组结构、跨章前后切换及 `chapterStartOffset` 消费点均**未证实**。已知章节模型 `0x100aa5114`/`0x100aa57cc` 含 `chapterStartOffset`（可选字段），仅可证明模型携带该数据。

### 5. 设定 key：下列字符串在二进制中已实测存在；“影响签名”的成员集合未证实

**原始字符串地址**

- `0x1009b9a90 reader.settings.v1`；`0x1009b9ab0 reader.settings.byFormat.v1`。
- `0x1009b9ad0 paragraphSpacing`；`0x1009b9af0 characterSpacing`；`0x1009b9b10 reader.firstLineIndentCharacters`；`0x1009b9b40 firstLineIndentCharacters`。
- `0x1009b9b80 reader.showReadingStatusBar`；`0x1009b9bc0 reader.showReadingProgress`。
- 颜色：`0x1009b9be0 reader.lightBackgroundHex`、`0x1009b9c20 reader.nightBackgroundHex`、`0x1009b9ca0 reader.dayTextHex`、`0x1009b9cc0 reader.nightTextHex`。
- UI 文本进一步确证存在 `ReaderLineSpacing`（`0x1009c04b0`）、`ReaderFontSizeValue`（`0x1009c06d0`）、`ReaderCharacterSpacingSlider`（`0x1009c0770`）、`ReaderMarginSlider`（`0x1009c0790`）。这些是字符串/类型名证据，不能替代其 UserDefaults key 或签名拼接证据。

### 6. `layoutSignature / attributedSignature / colorSignature`：字段存在，但三个签名的生成函数、拼接字段和失效分工未证实

**证据边界**

- 唯一已证实字段组是 `0x100aa8430`：`layoutSignature, attributedSignature, attributedText, colorSignature`，相邻 name strings 是 `0x1009bf107/120/134/143`。
- 因尚未得到引用这四个 slot 的 class metadata field-offset vector、读写 xref 和字符串插值/Hasher 指令，本报告不能把字号、行距、边距、尺寸、文字色或背景色指派给任一个 signature，不能证明“哪个变化重切、哪个只重绘”。这些全部为**未证实**。

## 可直接实现的、证据限定伪代码

```swift
// 只表达 0x10024553c..8ac 已证实控制流；字段类型/外层 API 未补造。
func paginate(totalLength: Int, start: Int, attributed: NSAttributedString,
              path: CGPath, absoluteBase: Int, candidateRemaining: Int) -> [Page] {
    var framesetter: CTFramesetter? = nil
    var cursor = start
    var result: [Page] = []
    while cursor < totalLength {
        if framesetter == nil {
            framesetter = CTFramesetterCreateWithAttributedString(attributed)
        }
        let frame = CTFramesetterCreateFrame(framesetter!, CFRange(location: cursor, length: 0), path, nil)
        let visible = CTFrameGetVisibleStringRange(frame)
        let amount = min(visible.length, candidateRemaining /*实际由分支计算*/)
        guard amount >= 1 else {
            // 二进制跳至 0x100245a14；其行为尚未恢复，不能杜撰。
            break
        }
        result.append(Page(/* 字段由 0x100245804..844 写入，完整语义待证 */))
        cursor += amount
    }
    return result
}
```

## 未证实清单与下一步建议

1. `0x100245a14` 起的零长度/异常分支：继续反汇编到回收和返回，核实是强制推进、跳过不可排字符还是终止。
2. 从 `TextPaginator` type metadata 的 class descriptor/field-offset vector 反查其方法表，结合 Core Text 调用函数的上级调用者，确定 `0x100245xxx` 的 Swift 方法归属和参数。
3. 对 `0x100aa6404` 的 class metadata 查 field offsets，再对 `lock/diskLock/cache/keys/generations` load/store xref 追踪，取得 key、容量和 disk `CachedPageRanges` CRUD。
4. 以 `0x100aa8430` 四字段的 offset 为锚点追踪写入，取得三 signature 的格式、构成字段和比较后的 invalidation 分支。
5. 对 `PageCurlPageController` 元数据/vtable 和 `UIPageViewController` objc selector 调用点做 xref，确认 transition style、datasource 以及翻页/跨章 callback；在此之前不得断言 `.pageCurl`。
6. 对 `0x100aa8348` 的 field-offset vector 追踪 `textFrame/canvasSize/baseOffset` 的写入和读取，补足首行高度、上下边距来源及命中设置项。
