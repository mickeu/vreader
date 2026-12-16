# 静页阅读 txt-reader 1.2.10：TXT 分页补证

**证据口径**：二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`，arm64；下列地址均为 vaddr。仅把反汇编能直接支持的事实写为结论；无法由本轮素材闭合者明确标为「未证实」。

## 1. 零可见长度分支 `0x100245a14`：已闭合——不强制 cursor +1，而是追加一个零长度尾页后结束本次分页

### 结论
`min(visible.length, remaining) < 1` 后，控制流跳至 `0x100245a14`，**没有回到 `0x10024553c` 的分页循环，也没有对 x25（cursor）做 `add #1`**。它构造并追加一条页记录：其起点为 `task+0xe8 + cursor`，长度字段写 `x27`；在该分支入口 x27 是候选剩余长度（此前由 `0x100245770..794` 计算），且分支条件保证 `min(x27, visibleLength)<1`。追加后 `0x100245b24..bf8` 清理对象并跳往外层 continuation（`0x100244adc`）。

### 指令证据与数据流
- 分支条件：`0x100245798 cmp x27,x21; 0x10024579c csel x24,x27,x21,lt; 0x1002457a0 cmp x24,1; 0x1002457a4 b.lt 0x100245a14`。`x21` 来自 `CTFrameGetVisibleStringRange` 的 length；`x24=min(x27,x21)`。
- 入口至记录首字段：`0x100245a60 ldr x8,[x19,0xe8]`、`0x100245a64 adds x8,x8,x25`、`0x100245a80 str x8,[x24,x9]`。即写 absolute start = base + cursor。
- 长度字段：`0x100245a84 ldrsw x8,[x10,0x1c]`、`0x100245a88 str x27,[x24,x8]`。与正常路径的页记录布局同一 metadata-offset vector（`x10`），故这是同类型记录的 length slot。
- 追加：`0x100245ad0 bl swift_isUniquelyReferenced_nonNull_native`；`0x100245adc ldp x21,x8,[x27,0x10]`；`0x100245ae0 add x20,x21,1`；`0x100245aec str x20,[x27,0x10]`；`0x100245b08 madd x1,x9,x21,x8`；`0x100245b18 bl 0x10002962c`（把新记录写入 native Swift Array 元素位置）。
- 退出而非推进：追加后 `0x100245b1c cbnz x8,0x100245990`；空数组/收束路径 `0x100245b24..0x100245bf8` 释放 `task+0x98/+0x58/+0xa0/+0x48`，再 `0x100245bf8 b 0x100244adc`。该段不存在写 x25 或跳回 `0x10024553c` 的指令。

### 可实现伪代码（证据限定）
```c
if (min(visible.length, candidateRemaining) < 1) {
    pages.append(Page(/* start */ baseOffset + cursor,
                      /* length */ candidateRemaining,
                      /* 其余字段由 task slots 写入 */));
    return pages; // 经 continuation 返回；不是 cursor += 1
}
```
**边界**：`x27` 在此分支若为负值是否可达，单从已截取块不能排除；事实只是写入 x27 原值，不存在钳制为 0 或 +1 的指令。

## 2. `0x100245530` 的归属、调用者与输入：函数体和调用点已证实；TextPaginator 方法表归属未证实

### 已证实
- 分页循环属于函数入口 **`0x100245ddc`** 内部，而非 `0x100245530` 为独立函数入口。入口序言为 `0x100245ddc stp x28,x27,[sp,-0x60]!`；循环块的 `0x100245530` 是其内部 basic block（此前 `0x100245448..514` 建 path，随后进入循环）。
- 全量反汇编中对该函数的直接 `bl` 只有两处：
  1. `0x1002236a0 bl 0x100245ddc`；调用前 `0x100223690..69c` 置 `x0=attributed NSString/NSAttributedString bridge`、`x1=x22`、`x2=x23`、`x3=x20`、`w4=0x40`。
  2. `0x10035e508 bl 0x100245ddc`；`0x10035e4e4..500` 置 `x0=x28`、`x1=x23`、`x2=x24`、`x3=x23`、`w4=0x40`，其中 `0x10035e4f0` 先以 `Foundation._bridgeToObjectiveC` 将 x28 bridge 到 ObjC 文本对象。
- 文本和 path 的函数内部流：`0x100245518 str x0,[x19,0x58]` 保存 `CGPathCreateWithRect` 的结果；`0x1002455f8 ldr x0,[x19,0x98]` 后 `0x100245608 bl CTFramesetterCreateWithAttributedString`；`0x100245614 mov x1,x25; 0x100245618 mov x2,0; 0x10024561c ldr x3,[x19,0x58]; 0x100245624 bl CTFramesetterCreateFrame`。
- 起始 cursor：`0x100245524 mov x25,0`。因此本函数的 CoreText frame range 从**相对 offset 0**开始；绝对位置在写记录时以 `task+0xe8` 加上 x25（如第1项证据）。
- 候选剩余长度：可见长度取于 `0x10024562c bl CTFrameGetVisibleStringRange; 0x100245630 mov x21,x1`；参与最小值的是 x27（`0x100245798..7a4`），其上游精确计算块在本次已读区之外，故“候选剩余长度具体来自哪个调用者参数/切块”仍未证实。

### 未证实：`TextPaginator` 的方法归属
`_TtC10txt_reader13TextPaginator` 字符串位于 `0x1009bac20`，但在本轮获取的 `__swift5_types`/class descriptor 数据中，没有完成该类 descriptor → vtable/field-offset vector → 函数实现地址的可靠解析。因此不能把 `0x100245ddc` 命名为 `TextPaginator` 的某个 Swift 方法，也不能声称这两个 caller 是其公开 API。

**检索范围**：`full.asm` 对 `0x100245ddc` 的全部文本命中（两条 `bl` 加函数定义），`0x100245ddc..0x100245dd4` 全函数反汇编，cstring `0x1009bac20`。下一步需解析 `__swift5_types` 的 relative pointers、context descriptor 的 vtable offset/size，并把其 method descriptor impl relative pointer 同 `0x100245ddc` 对照。

## 3. `ReaderPageRangeMemoryCache` 与持久页范围：字段存在已证实；cache key、容量、LRU、磁盘实体/文件、generation 比较未证实

### 已证实字段证据
- `0x1009bac40`：类型名 `_TtC10txt_reader26ReaderPageRangeMemoryCache`；其内部 Value 类型串在 `0x1009bac90`。
- field descriptor `0x100aa6404`：header bytes `0c 00 05 00`（record size 12、field count 5）；字段 name-relative 解得 `lock, diskLock, cache, keys, generations`。这只证明该类型声明了这些存储属性。
- 页范围记录 descriptor `0x100aa5190`：字段 `bookId,pageIndex,startOffset,length,styleSignature,layoutStartOffset,layoutEndOffset`；同名 class/持久化布局 descriptor 位于 `0x100aa5768`。故持久项确有这些字段。

### 未证实（禁止补造）
- `styleSignature` 的实际字符串内容、key 是否由 bookId/pageIndex/styleSignature 拼接、`keys` 容器的具体类型；
- 内存容量、淘汰顺序及是否为 LRU；
- 磁盘文件名、Core Data entity 名称、CRUD 函数；
- `generations` 的比较/失效条件。

**检索范围**：fieldmd `0x100aa6404/0x100aa5190/0x100aa5768`、类型名 cstring `0x1009bac40/0x1009bac90`、全量线性汇编；本轮未取得该类 metadata 的 field-offset vector 到具体 `ldr/str` 的映射，不能据字段名反推实现。

## 4. 签名与 CoreText 页字段：字段组和实际 draw 路径已证实；签名构成、失效分工、设置项映射未证实

### 已证实
- `0x100aa8430` 的 field descriptor 明确列出 `layoutSignature, attributedSignature, attributedText, colorSignature`；相邻字段名字符串为 `0x1009bf107/120/134/143`。
- `0x100aa8348`（18 fields）列出 `textFrame, canvasSize, baseOffset`；`0x100aa8470`（3 fields）列出 `attributedText, visibleRange, cachedFramesetter`。
- 真实绘制函数 `0x1003d5c50` 使用的是 view bounds：`0x1003d5cc8..cd0` 取 bounds，`0x1003d5cd4 mov x0,0; 0x1003d5cd8 bl CGPathCreateWithRect`；不是在此函数中从上述 `canvasSize` 再计算 inset。
- 该函数将保存的 range 传入 CoreText：`0x1003d5cf0 ldp x20,x23,[x22]`，`0x1003d5cfc mov x1,x20; 0x1003d5d00 mov x2,x23; 0x1003d5d04 mov x3,x21; 0x1003d5d0c bl CTFramesetterCreateFrame`；随后 `0x1003d5d14 bl CTFrameGetVisibleStringRange`，`0x1003d5d18 cmp x1,1`，`0x1003d5da8 bl CTFrameDraw`。

### 未证实
没有取得这三 signature 的**对应 object offset**以及写入 `str` xref；因此字号、行距、字距、首行缩进、页边距、canvas 尺寸、文本/背景色是否参与任一 signature，均未证实。也没有证据证明哪个比较分支“重切”、哪个“只重绘”。

同理，`textFrame/canvasSize/baseOffset`、`attributedText/visibleRange/cachedFramesetter` 已由 descriptor 证实存在，但没有做到 metadata offset→访问函数映射；不能把它们硬套到 `0x1003d5c50` 的 x22/x21。首行高度、上下边距的来源以及是否读 `reader.firstLineIndentCharacters` 等设置 key，均未证实。

**检索范围**：上述三个 field descriptor、draw 函数 `0x1003d5c50..dc8`；字符串层面已见设置 key（如 `0x1009b9ad0 paragraphSpacing`、`0x1009b9af0 characterSpacing`、`0x1009b9b10 reader.firstLineIndentCharacters`），但没有连接到 signature 构建/field store 的指令链。

## 5. `UIPageViewController`：selector 在二进制中存在，但本轮不能证明有实际发送；不能确认 `.pageCurl` 或 CoreText child VC

### 已证实
Objective-C method-name 段确含：
- `0x100ab6d8d` `initWithTransitionStyle:navigationOrientation:options:`；
- `0x100ab8929` `setDataSource:`；
- `0x100ab58ed` `setDoubleSided:`；
- `0x100ab900e` `setViewControllers:direction:animated:completion:`；
并有 `UIPageViewController` class import（`rabin2 -i`）和 `UIPageViewControllerDataSource/Delegate` protocol class-name（`0x100ac62f8/0x100ac6317`）。

### 未证实
Mach-O 的 selector reference 在此文件使用绑定/重定位表示；本轮 r2 `axt` 对上述 methname 地址为空，且直接扫描原始文件没有绝对地址指针，不能把“字符串存在”误报为 `objc_msgSend` 调用存在。因此：
- 未证实任何 `initWithTransitionStyle...` 实参；尤其**未证实** transitionStyle 为 `.pageCurl`（数值 1）；
- 未证实 `setDataSource:`、`setDoubleSided:`、`setViewControllers...` 的发送地址与实参；
- 未证实 CoreText page 是否为该 pager 的 child VC。

**检索范围**：`__TEXT.__objc_methname` 和 import 表；应以 dyld bind/rebase 解析后的 `__objc_selrefs`（`0x100b64528..0x100b65e98`）恢复 selector→stub，再找 `objc_msgSend` 前的 `ldr x1,[selref]` 模式。

## 6. `PageCurlPageController`/卷曲容器状态机：字段状态已证实，置位清除和跨章消费未证实

### 已证实
- cstring `0x1009c0fc0`：`_TtC10txt_reader22PageCurlPageController`；其页对象 field descriptor `0x100aaa358` 为 `pageID, absoluteStartOffset, pageView`。这是“页对象持有绝对起点和 view”的直接字段证据。
- 46-field descriptor `0x100aaa120`（起始 bytes：`66 0d fe ff 4a 04 f4 ff 07 00 0c 00 2e 00 00 00`，count=0x2e）包含 `isInteracting,isTapLocked,preparedFronts,preparedBacks,frontPreparationScheduled,pendingColdTurn,pendingLogicalDirection,pendingGestureTarget,...,nativeTransitionActive`；对应名字串至少有 `isTapLocked=0x1009c0b9d`、`preparedFronts=0x1009c0c7e`、`preparedBacks=0x1009c0c8d`、`frontPreparationScheduled=0x1009c0ca0`、`pendingColdTurn=0x1009c0cba`。
- 章节模型字段 `chapterStartOffset` 见 `0x100aa5114` / `0x100aa57cc`；这只能证明数据模型带该字段。

### 未证实
未取得该 descriptor 的 class metadata field-offset vector 及其访问 xref，故以下均未证实：
- `isTapLocked/isInteracting` 的置 1、清 0 点和触发条件；
- `preparedFronts/preparedBacks` 是 Array/Dictionary/其他容器，及填充函数；
- `pendingColdTurn/frontPreparationScheduled` 的状态转移；
- `chapterStartOffset` 的读取消费点、上一章/下一章按钮 handler、跨章切换调用链。

## 7. 页码/进度 relay 与 pageIndex→offset：未证实完整映射和上报路径

### 已证实
- 页范围持久项 `0x100aa5190` 同时携带 `pageIndex,startOffset,length`，所以数据模型层面有页号到起始 offset 的候选数据；不能由此推出查表实现。
- `PageCurlPageController` 页对象 `0x100aaa358` 携带 `pageID,absoluteStartOffset,pageView`，对应类型名 `0x1009c0fc0`，其中字段名字串 `absoluteStartOffset=0x1009c0ff0`。
- 另有页状态字段名字串 `startPageIndex=0x1009c47f9`、`currentPageIndex=0x1009c4820`、`pageCount=0x1009c47e2`。

### 未证实
本轮 cstring/fieldmd/全量汇编检索未找到名为 `PagePositionRelay` 的类型串；也没有完成 pageIndex/absoluteStartOffset 对应 field offset 的 load/store xref，因此：
- 未证实所谓 PagePositionRelay 是否存在、其类/actor归属；
- 未证实 pageIndex→offset 是使用持久页范围表、内存数组还是即时重分页；
- 未证实向 UI 页码/阅读进度上报的函数、通知、Combine/async 通道。

**检索范围**：cstring 对 `page.*relay|relay|pageIndex|absoluteStartOffset|chapterStartOffset` 的不区分大小写检索、`fieldmd` 对同关键词检索、full.asm 对直接地址文本检索；因 Swift 字段名不以代码地址直接出现，后续必须先恢复 descriptor→field-offset vector，才可可信地搜 `ldr/str`。

## 后续可复核建议
1. 编写 Mach-O `LC_DYLD_INFO(_ONLY)` bind opcode 解析器，填充 `__objc_selrefs`，再从每个 selref 的 `adrp/ldr` 追到 `objc_msgSend`；可闭合第 5 项。
2. 解析 `__swift5_types` relative indirectable pointer、class context descriptor 的 field-offset-vector offset/size 和 vtable；以 `0x100aa6404/8430/aaa120` 为锚建立“字段名→实际对象 offset→所有 ldr/str xref”表，可闭合第 3/4/6/7 项。
3. 从 `0x100245ddc` 调用者 `0x1002236a0` 与 `0x10035e508` 向上恢复函数边界和 Swift metadata dispatch，才能把分页函数可靠归属到 TextPaginator（或排除它）。
