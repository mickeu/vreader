# 静页阅读（txt-reader 1.2.10）：EPUB 完整实现补证 7

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64），镜像基址 `0x100000000`。本轮沿用补证 1–6 的地址体系，重点复核 Coordinator 的 46-field metadata、snapshot async continuation、PageCurlReaderView 回调字段、ReaderSettings value layout 与 ReaderProgressWriter 的可达性。下面“事实”均给出指令；“推算”明确标注，未把 Swift 类型布局推算伪装成运行时 dump。

## 一、Coordinator：46 项字段类型、已验证 offsets 与未能伪造的提交/回滚闭合

### 1. 46 个 field record 的类型编码已逐条从 descriptor 解出

**事实。** Coordinator nominal type descriptor 为 `0x1009dc324`，其 `+0x10` 的 signed relative pointer 指向 field descriptor `0x100aaa120`；record 区自 `0x100aaa130` 起，stride `12`、count `46`。第 `i` 条名称和类型分别由 `record+8`、`record+4` 的 signed relative pointer 解析。关键结果如下（编码为 Swift reflection mangled type reference，未强行反编译的私有复合类型保留编码）：

| index | 字段 | record type encoding | 可严格读取的类型结论 |
|---:|---|---|---|
| 0 | `parent` | 私有/组合 typeref | 16-byte 组合值（由初始化 `ldr q0` / `str q0` 证实） |
| 1 | `pageController` | `So20UIPageViewControllerCSgXw` | 可选 `UIPageViewController` 引用 |
| 2 | `displayedPageID` | `SS` | `Swift.String` |
| 3 | `displayedSortKey` | `Si` | `Int` |
| 4 | `styleCacheKey` | `SS` | `Swift.String` |
| 5 / 6 / 7 | `isInteracting` / `isTapLocked` / `sceneIsActive` | `Sb` | `Bool` |
| 8 | `lastAutomaticTurnRequest` | `Si` | `Int` |
| 9 | `usesCustomBackside` | `Sb` | `Bool` |
| 10 | `queuedTapDirections` | `Say…G` | Swift Array（元素私有 typeref） |
| 11 | `programmaticSwipe` | `Sb` | `Bool` |
| 12 | `curlTempo` | 私有 typeref | 未证实具体值类型 |
| 13 | `speedRamp` | `So13CADisplayLinkCSg` | 可选 `CADisplayLink` |
| 14 / 15 / 16 | `speedRampStart` / `speedRampFrom` / `speedRampTo` | `Sd` / `Sf` / `Sf` | `Double` / `Float` / `Float` |
| 17 | `queuedReplayID` | 私有 optional typeref | 未证实具体元素类型 |
| 18 / 19 | `preparedFronts` / `preparedBacks` | `SDySS…` | Dictionary，key 明确为 `String`；value 私有 typeref |
| 20 | `frontPreparationScheduled` | `Sb` | `Bool` |
| 21 | `pendingColdTurn` | `SS6origin_Si9directionSb7isSwipetSg` | optional tuple；可读分量为 `String, Int, Bool` |
| 22 | `pendingLogicalDirection` | `SiSg` | `Optional<Int>` |
| 23 | `pendingGestureTarget` | 私有 optional typeref | 未证实具体类型 |
| 24 / 25 | `pendingGestureOrigin` / `pendingGestureStyle` | `SSSg` | `Optional<String>` |
| 26 / 27 | `nativeTransitionActive` / `nativeCornerPreviewCancelled` | `Sb` | `Bool` |
| 28 | `panGeneration` | 私有 typeref | 未证实具体类型 |
| 29 | `unclaimedPanOrigin` | 私有 optional typeref | 未证实具体类型 |
| 30 / 31 / 32 | `unclaimedPanContinuesPreviousTurn` / `needsForegroundPagerRebuild` / `recoveryFailureReported` | `Sb` | `Bool` |
| 33 | `bookmarkPanOrigin` | `SS4page_SS5style…` | 复合记录，含 `String page`、`String style`；完整类型待验证 |
| 34 | `upwardOriginID` | `SSSg` | `Optional<String>` |
| 35 | `transitionID` | 私有 typeref | 未证实具体类型 |
| 36 | `disconnected` | `Sb` | `Bool` |
| 37 | `suspendedPagingGestures` | `SaySo19UIGestureRecognizerCG` | `[UIGestureRecognizer]` |
| 38 | `subordinatedGestureIDs` | `ShySOG` | `Set<String>` |
| 39 | `curlDimmingView` | 私有 ObjC/reference typeref | 可知为引用槽，具体类未证实 |
| 40 | `curlDimmingActive` | `Sb` | `Bool` |
| 41 | `nightCurlDimmingAlpha` | 私有 typeref | 未证实（不能因字段名断言为 Float/Double） |
| 42 | `$__lazy_storage_$_pagingTapGesture` | 私有 optional typeref | lazy optional gesture 槽 |
| 43 / 44 / 45 | upward/bookmark/unclaimed PanGesture | `So22UIPanGestureRecognizerCSg` | 可选 `UIPanGestureRecognizer` |

**原始依据。** 例如 index 2：`0x100aaa148` 的 `record+4` 相对指针落到 `0x1009ea5de`，原文 `SS`；index 5：`0x100aaa16c → 0x100a5cd5c`，原文 `Sb`；index 18：`0x100aaa208 → 0x100a8aeba`，原文前缀 `SDySS`。名称 `displayedPageID` 则由 `0x100aaa150` 的 relative pointer 落到 NUL 字符串。

### 2. metadata offset vector 的事实边界，以及 cache 常数不能被误认作整张 vector

**事实。** metadata completion `0x10042a148` 向 runtime 传入：

```asm
0x10042a2d4  mov x3, sp
0x10042a2d8  add x4, x19, #0x50
0x10042a2dc  mov x0, x19
0x10042a2e0  mov w1, #0x100
0x10042a2e4  mov w2, #0x2e          ; 46
0x10042a2e8  bl  swift_updateClassMetadata2
```

所以完成 metadata 的 `+0x50` 是 46 个 field-offset entries 的写入目标，且 index 与上述 field-record 顺序一一对应。

**事实。** 静态数据 cache 中可读取到下列值（均为 little-endian QWORD）：

```text
0x100b7f8f8: 08 00 00 00 00 00 00 00  = 0x08
0x100b7f900: 18 00 00 00 00 00 00 00  = 0x18
0x100b7f908: 20 00 00 00 00 00 00 00  = 0x20
0x100b7f938: 08 00 00 00 00 00 00 00  = 0x08
0x100b7f940: 10 00 00 00 00 00 00 00  = 0x10
0x100b7f948: d2 00 00 00 00 00 00 00  = 0xd2
0x100b7f950: d8 00 00 00 00 00 00 00  = 0xd8
0x100b7f958: e8 00 00 00 00 00 00 00  = 0xe8
0x100b7f960: f0 00 00 00 00 00 00 00  = 0xf0
0x100b7f968: f8 00 00 00 00 00 00 00  = 0xf8
```

其中 `0x100b7f8f8/900` 在 Coordinator 初始化中有可见实际使用：

```asm
0x10042a608  ldr q0,[x26]
0x10042a610  ldr x8,[x8,#0x8f8]
0x10042a614  str q0,[x21,x8]

0x10042a61c  ldr x9,[x26,#0x10]
0x10042a624  ldr x8,[x8,#0x900]
0x10042a62c  str x9,[x21,x8]
```

结合 descriptor index 0/1，可严格命名：`parent=+0x08`（16 bytes），`pageController=+0x18`（1 pointer）。

**事实（修正补证 6 的风险点）。** `0x100b7f938...968` 并非同一 Coordinator metadata 的后续 field-offset vector：`0x100b7f930` 开始是下一个 nominal descriptor/metadata cache 块，且该块的前两项又为 `+0x08/+0x10`。因此仅凭地址邻近不能把 `0xd2/d8/e8/f0/f8` 填进 Coordinator index 2、18、19 等。此前将其作为“Coordinator 后部槽候选”的表述本轮撤回；它们属于相邻类的 cache，不是 Coordinator 46-vector 的证据。

### 3. displayedPageID / prepared 字典 offset 的静态推算：未完成，不能称闭合

**推算（附依据，非运行时事实）。** Swift class 字段在 superclass header 后以各字段 ABI alignment 排列；`String` 通常占 16 bytes，`Int` 8 bytes，`Bool` 1 byte，Dictionary 值在本 ABI 中通常是 8-byte storage 引用。若假设 `parent` 为 16-byte 值、`pageController` 为 8-byte optional reference，则 index 2 不会落在 `+0x20`，而是在 parent/pageController 之后的下一对齐位置。这只说明“通过字段类型可排除不匹配尺寸的 store”，不能给出确切 offset，因为 private typeref、enum/optional payload、ObjC superclass instance size 及 resilient layout 会改变排布。

**未证实。** 本轮未取得完成 metadata 实例 `metadata+0x50` 的 46 个 32-bit words，也未找到每一个 Coordinator offset cache 初始化时由 `metadata+0x50+4*i` 读取的代码。因此：

* index 2 `displayedPageID` 的实际 byte offset：**未证实**；
* index 5/6 `isInteracting/isTapLocked` 的实际 byte offset：**未证实**；
* index 18/19 `preparedFronts/preparedBacks` 的实际 byte offset：**未证实**；
* 以这些真实 offsets 为锚的全 binary `ldr/str/stp` 搜索：**不能可靠进行**。

**结论。** 没有获取到「翻页完成路径 → 对 Coordinator 的已命名 displayedPageID 槽写入」的指令，亦没有获取到「取消路径恢复旧 displayedPageID」的指令；所以 displayedPageID 提交和取消/回滚均为**未证实**。

## 二、snapshot image：continuation、完成释放与最终 page 属性消费

### 1. snapshot await 的 producer、success 搬运和 cancellation gate 已闭合到 task frame

**事实。** async task 在 `0x1000c7cd4` 为 continuation 设置 result buffer 和 resume entry：

```asm
0x1000c7cf8  add x8,x22,#0x158             ; result buffer
0x1000c7d14  str x8,[x22,#0x38]
0x1000c7d18  adrp x8,0x1000c7000
0x1000c7d1c  add x8,x8,#0xec4              ; continuation callback
0x1000c7d20  stp x22,x8,[x22,#0x10]
0x1000c7d24  add x0,x22,#0x10
0x1000c7d2c  bl swift_continuation_init
```

它随后把 block (`0x10007c6b0` invoke) 作为 `objc_msgSend` 的第三参数交给 Objective-C receiver：

```asm
0x1000c7e68  ldr x1,[x8,#0xc40]
0x1000c7e70  mov x0,x19
0x1000c7e74  ldr x2,[sp]
0x1000c7e78  mov x3,x25
0x1000c7e7c  bl  objc_msgSend
```

block invoke `0x10007c6b0` 取 closure context 的 function/context，再 `blr x23`：

```asm
0x10007c6d0  ldp x23,x21,[x0,#0x20]
0x10007c6ec  mov x0,x20
0x10007c6f0  mov x1,x19
0x10007c6f8  blr x23
```

这证明图像完成回调经 Swift continuation 返回，而不是同步直接写 PageController field。

**事实。** resume `0x1000c7ec4` 的无错误分支执行：

```asm
0x1000c7ef0  ldr x20,[x23,#0x30]
0x1000c7ef8  cbz x20,0x1000c7f30
...
0x1000c7f38  ldr x8,[x23,#0x158]
0x1000c7f3c  str x8,[x23,#0x150]
0x1000c7f40  ldr x9,[x23,#0x210]
0x1000c7f44  str x9,[x23,#0x238]
0x1000c7f78  b   swift_task_switch
```

即 image object 从 `[task+0x158]` 转移到 `[task+0x150]`；后者仍是 task frame 槽。

下一 continuation `0x1000c7f7c` 先做 cancellation check：

```asm
0x1000c7f98  ldr x21,[x22,#0x238]
0x1000c7f9c  bl Never.bool...checkCancellationyyKFZ
```

### 2. 本轮新闭合：success 后该 image 在完成 continuation 中被释放；未发现 PageController setter

**事实。** 经后续 task switch 的 completion entry `0x1000c7c30`：

```asm
0x1000c7c60  ldr x19,[x21,#0x220]
0x1000c7c64  cbz x20,0x1000c7c94          ; x20=error status
...
0x1000c7c94  mov x0,x19
0x1000c7c98  bl  swift_release
0x1000c7c9c  ldr x8,[x21,#0x150]
0x1000c7ca0  str xzr,[x21,#0x238]
0x1000c7ca8  bl  objc_release_x8
```

在该 success completion 内，`[task+0x150]` 的对象被 `objc_release_x8` 释放。也就是说，本条 async 链的**可见终点是 task-frame image 的生命周期结束**。

**事实。** 所有可见使用 `[task+0x150]` 的点为：生产 `0x1000c7f38–0x1000c7f3c`、调用下游 async 时以 `add x0,x22,#0x150` 传入 `0x1000c8188`，以及 completion 释放 `0x1000c7c9c–0x1000c7ca8`。后段没有 `ldr [task+0x150]` 后以 `EPUBPageController` 为 receiver 的 `str`，没有 metadata-offset indexed store，也没有可验证的 `curlSnapshot` / `frontPreview` / `onSnapshotReady` invoke。

**结论。** snapshot image 的**终态消费为“作为后续 async 调用的 inout/result 参数”**可证；其是否被该下游调用设置到 `EPUBPageController.curlSnapshot` 或 `frontPreview`，在当前静态证据下仍是**未证实**。特别是不能从 `EPUBPageController` field descriptor 存在 `curlSnapshot`（index 15）、`frontPreview`（index 19）、`onSnapshotReady`（index 33）反推这里已经写入。

## 三、PageCurlReaderView 的 onCommitPreparedPage、ReaderProgressWriter 与 EPUB 进度提交

### 1. `onCommitPreparedPage` 只有声明层证据；closure store/invoke 仍未定位

**事实。** `PageCurlReaderView` descriptor 是 `0x1009dc408`，field descriptor 是 `0x100aaa474`，field record 起始 `0x100aaa484`，stride `12`，count `26`。最后一条（index 25）地址：

```text
0x100aaa484 + 25 * 12 = 0x100aaa5b0
```

其字段名相对指针解析为 `onCommitPreparedPage`，type encoding 开头为 `y…`，即闭包/函数类型编码。

**事实。** 该类的 26 字段顺序中 index 24 是 `onMissingAdjacentPage`，index 25 才是 `onCommitPreparedPage`；因此不能把前一个回调的 closure 当作提交回调。

**未证实。** field descriptor 只储存 type/name 相对指针，不储存闭包 invoke 函数地址。当前 full.asm 和现有 xref 材料没有提供从 `0x100aaa5b0` 到具体 metadata offset cache、closure context allocation、closure pair store 或 `blr invoke` 的可验证链。因此 `onCommitPreparedPage` 的 setter 与 invoke：**未证实**。

### 2. ReaderProgressWriter 的存在、构造站点和 EPUB 直接 dispatch 必须分开

**事实。** `ReaderProgressWriter` metadata accessor 为 `0x1001bbbe8`，descriptor 为 `0x1009d8da8`，field descriptor 有三项 `directory/journalLock/queue`。其 completion：

```asm
0x1001bbc3c  add x3,sp,#8
0x1001bbc40  add x4,x19,#0x50
0x1001bbc44  mov x0,x19
0x1001bbc48  mov w1,#0x100
0x1001bbc4c  mov w2,#3
0x1001bbc50  bl swift_updateClassMetadata2
```

**事实。** `0x10002dee4` 调 `0x1001bbcf0` 取得 **另一类型**的 metadata accessor，随后依据 `metadata+0x30/0x34` 分配对象：

```asm
0x10002dee4  bl 0x1001bbcf0
0x10002deec  ldr w1,[x0,#0x30]
0x10002def0  ldrh w2,[x0,#0x34]
0x10002def4  bl swift_allocObject
```

而 `0x1001bbcf0` 的 descriptor 是 `0x1009d8df0`，不是 Writer descriptor `0x1009d8da8`。所以它不能作为“Writer 实例构造”证据；这一点排除了把地址相邻函数错认进度写入器的风险。

**未证实。** 本轮仍未取得下列任一必要边：

1. PageCurlReaderView/Coordinator closure 内 `bl` 到 Writer 方法；
2. Writer instance + method-table/vtable load 后 `blr` 的可追踪动态分发；
3. 同一函数中可命名的 `displayedPageID` 写入与 Writer enqueue/write 的顺序关系。

故“EPUB 翻页完成经 onCommitPreparedPage 提交 ReaderProgressWriter 并写盘”的完整链：**未证实**。字符串 `reader.progress-persistence`（`0x1009b9dc0`）和错误文案（`0x1009b9290`）只能证明程序有阅读进度持久化功能，不能证明由 EPUB 这条回调触发。

## 四、ReaderSettings 默认值与 EPUB padding 原生生产链

### 1. ReaderSettings 21 个字段及 value ABI offsets 已得到；默认值没有得到

**事实。** field descriptor `0x100aa5304` 的 21 项中：`fontSize:Sd`、`fontFamily:SS`、`lineSpacing:Sd`、`paragraphSpacing:Sd`、`usesTXTSpacing:Sb`、`characterSpacing:Sd`、`firstLineIndentCharacters:Sd`、`pageSidePadding:Sd` 等均由 record 的 type typeref 解出。

**事实。** value copy/destroy 代码给出该 value 的确定 ABI field 位移，但它们**不是默认构造器**。例如 copy `0x1001bc070`：

```asm
0x1001bc084  ldr d0,[x1]           ; +0x00 fontSize (Double)
0x1001bc088  str d0,[x0]
0x1001bc08c  ldp x8,x9,[x1,#8]     ; +0x08 String fontFamily
0x1001bc094  stp x8,x9,[x19,#8]
0x1001bc09c  ldur q0,[x20,#0x18]   ; +0x18, +0x20: 两个 Double
0x1001bc0a4  ldrb w8,[x20,#0x28]   ; +0x28 usesTXTSpacing
0x1001bc0ac  ldr q0,[x20,#0x30]    ; +0x30 characterSpacing; +0x38 indent
0x1001bc0b4  ldr d0,[x20,#0x40]    ; +0x40 pageSidePadding
0x1001bc0bc  ldrb w8,[x20,#0x48]   ; +0x48 keepScreenOn
0x1001bc0c4  ldrb w8,[x20,#0x49]   ; +0x49 showReadingStatusBar
0x1001bc0cc  ldrb w8,[x20,#0x4a]   ; +0x4a showReadingProgress
0x1001bc0d4  ldrb w8,[x20,#0x4b]   ; +0x4b nightMode
```

据此，`pageSidePadding` 的 **ReaderSettings value 内 offset 为 `+0x40`（事实）**。其后字段继续从 `+0x50` 起（`pageMode` 的 String），但本轮不需要且未以默认值推断覆盖。

**未证实。** 没有找到“无参/默认 ReaderSettings 构造函数”那种把 immediate double/bool/string 常量写入全新 return value 的调用点。`0x1001bc02c` 是 plain copy，`0x1001bc070` 是 assign-with-release，`0x1001bc228` 等是 generic value-witness 操作；它们均不能用于恢复默认值。因此所有 ReaderSettings 默认值（包括 fontSize、lineSpacing、firstLineIndentCharacters、pageSidePadding、theme/pageMode）仍为**未证实**。

### 2. padding 消费端仍已证实；native side/top/bottom 生产端仍未证实

**事实。** EPUB pagination JS（cstring `0x1009b5630`）含：

```javascript
const pageTop = typeof topPadding === 'number' ? topPadding : 32;
const pageBottom = typeof bottomPadding === 'number' ? bottomPadding : 12;
const pageHeight = Math.max(canvasHeight - pageTop - pageBottom, 1);
...
padding:0 ${sidePadding}px!important;
column-width:${Math.max(pageWidth - 2 * sidePadding, 1)}px!important;
column-gap:${2 * sidePadding}px!important;
```

因此消费公式确定为：

```text
pageHeight  = max(canvasHeight - topPadding - bottomPadding, 1)
columnWidth = max(pageWidth - 2*sidePadding, 1)
columnGap   = 2*sidePadding
```

JS 仅在非数值参数时 fallback 到 `top=32`、`bottom=12`；这不能改写为 native setting 的默认值。

**事实。** `pageSidePadding` 在 ReaderSettings ABI 内位于 `+0x40`（上述 `ldr d0,[x20,#0x40]`）；这是把它追到 native producer 时可用的精确 value-layout 锚。

**未证实。** 仍未抓到 native pagination bridge 中将 `ReaderSettings+0x40` 装入 `x20+0x10`（side），或将 safe-area/setting 装入 `x20+0x18/+0x20`（top/bottom）的生产指令链。因此：

* `sidePadding ← ReaderSettings.pageSidePadding`：未证实；
* `topPadding/bottomPadding ← safe area`：未证实；
* native 覆盖 JS 32/12 fallback 的实际值：未证实。

### 待验证与下一步建议

1. 在运行态调用 Coordinator metadata accessor `0x10042a134`，dump 返回 class metadata 的 `+0x50..+0x50+46*4`，将 index 2/5/6/18/19 的真实 offsets 回填；再对这些 immediates/cache cells 做 CFG 反搜。
2. 在 `0x1000c8188` 调用所指下游 async 函数入口处跟踪 `x0=&task+0x150` 的读取，判定它是否最终写入 `EPUBPageController.curlSnapshot/frontPreview` 或只作为 renderer 输入。
3. 用运行时 method breakpoint 或 Swift metadata/vtable dump 找 PageCurlReaderView 的 index-25 closure slot，记录 closure pair store 和 invoke `blr`；再从 invoke 追到 Writer。
4. 对 `ReaderSettings+0x40` 设置 watchpoint，采样 EPUB pagination bridge 的 side/top/bottom 三参数生产路径；不要由 JS fallback 反推 native 默认值。
