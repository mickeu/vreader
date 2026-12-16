# 静页阅读（txt-reader 1.2.10）：EPUB 完整实现补证 11

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；Mach-O image base=`0x100000000`，地址均为 vaddr。本轮复核补证 1–10，并按“指令可复现的数据流”写结论；Swift runtime field-offset vector 未取到实际运行时值的地方，均明确保留为**未证实**。

## 一、跨章：已证实 EPUB 页面控制器按 section/page 工作；“页尽→spine±1→章节 URL→落盘”的完整边仍未取得

### 1. EPUB 分页控制器具备 section、请求页与页数状态；这是本轮能闭合的章节粒度事实

**事实。** `EPUBPageController` 的 Swift field descriptor 是 `0x100aa3938`（type descriptor `0x1009d814c`）。字段顺序含：

```text
section, requestedPage, initialLocation, search, configuration, viewport,
safeArea, resources, webView, task, timeout, ... chapterTitleLabel, page,
count, ready, preservingVisiblePage, needsFreshPage, preparationTimedOut, ...
```

**中文解释：** 二进制的分页 EPUB 控制器确实同时保存章节/资源层级的 `section`、页请求 `requestedPage`、当前 `page` 与总数 `count`。这是“章节内分页”的直接结构证据；但 descriptor 不含字段物理 offset 或控制流，不能单独推出跨章节切换算法。

**事实。** EPUB 分页异步任务在 `0x1000e5020` 开始；其 owner/context 在 `x22`。当状态字节允许时，`0x1000e5074–0x1000e50b8` 将 `[x22+0x328]` / `[x22+0x330]` 作为 Swift String pair 参与字符串 switch：

```asm
0x1000e5074  ldr x19,[x22,#0x328]
0x1000e5078  ldr x21,[x22,#0x330]
0x1000e50a0  mov x0,x21
0x1000e50ac  mov x1,x19
0x1000e50b0  mov x2,x21
0x1000e50b4  bl  _findStringSwitchCase.cases.string__String...
```

随后在 `0x1000e5118–0x1000e5168`，该任务从同一 context 取 `[x22+0xa98]`、`[x22+0xaa0]`、`[x22+0xab0]`，经 closure `blr x8` 和 `bl 0x100096f00` 继续异步路径。

**中文解释：** 已证明 EPUB 分页任务存在以 String 分类的分支及异步 continuation；未证明这两个 machine offset 就是 spine/章节路径，亦未证明任一分支是“本章最后一页”。原因是此对象的静态字段名/offset 对应关系没有在指令中恢复。

### 2. OPF spine 解析能力与 UI 章际回调字段均存在，但不能替代章末 CFG

**事实。** EPUB 解析库包含 OPF spine XPath 字面量：

```text
0x1009d4dc0  /opf:package/opf:readingOrder|/opf:package/opf:spine
0x1009d5770  /opf:package/opf:spine/opf:itemref
```

并包含 Readium 类型字符串 `EPUBParser`（`0x1009d53d0`）及 `EPUBPositionsService`（`0x1009d5c70`）。这说明包内具有按 OPF spine 解析 publication 的实现资源。

**事实。** `ReaderChapterProgress` descriptor 的 field descriptor `0x100aa937c` 有明确章际 UI 数据/回调字段：

```text
canGoPreviousChapter, canGoNextChapter,
previousChapterTitle, nextChapterTitle,
onPreviousChapter, onNextChapter
```

对应类型 descriptor 为 `0x1009db9ac`。

**中文解释：** 应用的数据模型/界面设计确实预留“可上一章/下一章”和两方向回调；这不是对 pager 在页边界自动跨章节的证明。

**未证实。** 本轮对 `full.asm`、string/type/metadata 索引及 EPUB/PageCurl 已定位地址簇复核，仍未取得下列不可缺少的连续指令链：

1. 当前 `page` 与 `count`（或 scroll domain）比较，判定章末/章首；
2. 当前 spine/section index 作 `+1` 或 `-1`；
3. 取相邻 spine item 的 href/资源 URL；
4. 将该 URL/section 传入新 `EPUBPageController`/WebView；
5. 与进度持久化或章节目录落盘相连。

因此以下命题均为**未证实**：翻到章末自动下一 spine item、翻到章首自动上一 spine item、边界以 page index/scroll offset/JS domain 何者判定、章节 href 如何解析为文件路径、以及章节文件是否由此链“落盘”。`contentForSpineItem` 未在可定位符号/字符串中出现，不能虚构调用点。

## 二、EPUB→ReaderProgressWriter：Writer 的读取/串行队列和通用上报 caller 已复核；没有 EPUB closure 到该链的调用边

### 1. Writer 单例和 queue 使用是实际机器指令，不是仅有类名

**事实。** `ReaderProgressWriter` descriptor 为 `0x1009d8da8`，field descriptor 为 `0x100aa4eb0`，字段为 `directory / journalLock / queue`。单例槽为 `0x100bd8cf8`。

**事实。** Writer 操作点从全局槽取实例、再用动态 queue offset 取 queue，并提交 block。例如 `0x100151f5c–0x100151fbc`：

```asm
0x100151f5c  adrp x8,0x100bd8000
0x100151f60  ldr  x20,[x8,#0xcf8]       ; x20 = *(0x100bd8cf8)
0x100151f64  adrp x8,0x100b73000
0x100151f68  ldr  x8,[x8,#0x3d8]        ; runtime queue offset
0x100151f6c  ldr  x21,[x20,x8]          ; queue
...
0x100151fa0  sub  x0,x29,#0xb0
0x100151fa4  bl   _Block_copy
0x100151fb4  mov  x0,x21
0x100151fb8  mov  x1,x25
0x100151fbc  bl   dispatch_sync
```

另一个同构读取点在 `0x1001a5f10–0x1001a5f80`；`0x1001b656c–0x1001b65c8` 则在保存 closure context 后同样取 `0x100bd8cf8` 及 queue。故“Writer 通过其 queue 串行执行工作块”已证实。

### 2. 第 70 轮的 `0x10013ecb0 → 0x1001a696c` 上报调用存在，但其 caller 不能归为 EPUB

**事实。** 调用点 `0x10013ecb0`：

```asm
0x10013ec94  ldr  x0,[x24]
0x10013ec98  ldrb w1,[x24,#8]
0x10013ec9c  bl   0x10043a764
0x10013eca0  mov  x23,x0
0x10013eca4  mov  x0,x25
0x10013eca8  mov  x1,x23
0x10013ecb0  bl   0x1001a696c
```

被调函数 `0x1001a696c` 内也实际读取 Writer：

```asm
0x1001a6aa4  adrp x8,0x100bd8000
0x1001a6aa8  ldr  x27,[x8,#0xcf8]       ; Writer singleton
0x1001a6ab8  mov  x0,x24
0x1001a6abc  mov  x1,x25
0x1001a6ac8  bl   0x1001b5118
```

**中文解释：** `0x10013ecb0` 是一条已证实的通用上报/持久化相关调用入口，`0x1001a696c` 的确会读 Writer 单例；但前者所在函数没有被静态符号、字段 capture 或 EPUB owner 链绑定为 EPUB/PageCurl/ContinuousEPUB/PagedEPUB closure。因此不能将它写成“EPUB 侧 caller”。

**未证实。** 在已定位 EPUB 分页与 PageCurl 代码区域（包括 `0x1000e5020`、`0x1000e57a0`、`0x1000f5c98`）未发现对 `0x100bd8cf8` 的 ADRP+LDR 读取，亦未发现 `bl 0x1001a696c`。所以 **EPUB reader closure → `0x10013ecb0`/`0x1001a696c` → ReaderProgressWriter** 调用边仍未闭合；“EPUB 翻页一定落盘”亦未证实。

## 三、padding 五元组：寄存器级来源、算式及未知边界已重新闭合；不能将其命名为 settings 或 safe area

### 1. 五元组生产/消费的数据流与公式

**事实。** EPUB continuation `0x1000e57a0–0x1000e5ab4` 构造五个 Double 并存至 owner `x22`：

```asm
0x1000e57a0  adrp x10,0x100b70000
0x1000e57a4  ldr  x10,[x10,#0x430]
0x1000e57a8  add  x10,x23,x10
0x1000e57ac  ldp  d9,d10,[x10]

0x1000e5844  adrp x8,0x100b70000
0x1000e5848  ldr  x8,[x8,#0x438]
0x1000e584c  add  x8,x23,x8
0x1000e5850  ldp  d11,d0,[x8]
0x1000e5854  ldp  d8,d1,[x8,#0x10]
0x1000e5858  fcmp d0,d1
0x1000e585c  fcsel d0,d1,d0,ls           ; d0=min(原 d0,d1)
0x1000e5860  ldr  d13,[x22,#0x298]
0x1000e5864  fadd d0,d13,d0
0x1000e5868  fadd d0,d0,d0
0x1000e586c  fsub d0,d9,d0
...
0x1000e5884  fsub d12,d9,d0              ; 仅该条件分支重写 d12
...
0x1000e5a5c  tst  w21,#1
0x1000e5a60  fmov d0,24.0
0x1000e5a64  fmov d1,8.0
0x1000e5a68  fcsel d0,d1,d0,ne           ; 8 或 24
0x1000e5a6c  fadd d11,d11,d13
0x1000e5a70  fmov d1,0.5
0x1000e5a74  fmul d12,d12,d1
0x1000e5a80  fadd d13,d8,d0
0x1000e5a84  bl   0x10023b9b0
0x1000e5a94  bl   0x10009c7b8
0x1000e5a98  fadd d0,d13,d8
0x1000e5a9c  str d9, [x22,#0x770]
0x1000e5aa0  str d10,[x22,#0x778]
0x1000e5aa4  str d12,[x22,#0x780]
0x1000e5aa8  str d11,[x22,#0x788]
0x1000e5aac  str d0, [x22,#0x790]
0x1000e5ab0  add x20,x22,#0x770
0x1000e5ab4  bl  0x1000c96d4
```

消费者 `0x1000c9744/0x1000c976c/0x1000c979c`（此前已逐键复核）将该 aggregate 的 `+0x10/+0x18/+0x20` 映射到 JS bridge 的 `sidePadding/topPadding/bottomPadding`。所以严格可写为：

* `sidePadding = 0.5 × d12`，其中 `d12` 至少在一条条件路径由 `d9-d0` 得到；
* `topPadding = d11+d13`；
* `bottomPadding = (d8 + (w21&1 ? 8.0 : 24.0)) + return(0x10023b9b0)`，以最后 `fadd d0,d13,d8` 的寄存器流表达；
* `8.0/24.0` 是 bottom 路径加数，绝非凭此可命名为 page setting 或 safe-area 数值。

### 2. 来源边界：metadata 动态 offset 与 ReaderSettings ABI 已分别证实，但二者没有连接指令

**事实。** `d9/d10` 由 `x23 + global[0x100b70430]` 的两个 Double 来；`d11`、中间 `d0`、`d8/d1` 来自 `x23 + global[0x100b70438]` 的四个 Double。两个 global 内装的都是运行时 metadata field offset，静态样本没有其实际数值/字段序号。

**事实。** `ReaderSettings.pageSidePadding` 在 value ABI `+0x40`，证据为 copy/assign 中：

```asm
0x1001bc0ac  ldr q0,[x20,#0x30]
0x1001bc0b0  str q0,[x19,#0x30]
0x1001bc0b4  ldr d0,[x20,#0x40]
0x1001bc0b8  str d0,[x19,#0x40]
```

其字段身份来自 `ReaderSettings` descriptor 的 field list `0x100aa5304`（第 8 个相关 Double 字段为 `pageSidePadding`）。

**未证实。** 没有一条 `ldr d?,[ReaderSettings+0x40] → d12/d11/d8/d13 → [x22+0x780/788/790]` 的连续数据流；也没有可以命名为 UIKit `safeAreaInsets` getter 的 selector/call 返回到这些寄存器。故下列均未证实：`d12=pageSidePadding`、`d11/d8/d13=safe area`、`d13=[x22+0x298]` 的字段名，及 `0x10023b9b0` 的语义返回值。

## 四、宿主关系、PageCurl 回调和 displayedPageID：字段所有权可证，closure 命名/提交回滚仍被 runtime offset vector 阻塞

### 1. PagedEPUBView、ContinuousEPUBView 与 EbookReaderView 的静态所有权边界

**事实。** 三个 SwiftUI view 的 descriptor field list 给出了下列平行接口：

* `ContinuousEPUBView`：descriptor `0x1009d7c58`、fields `0x100aa2db4`；拥有 `publication/root/location/settings/navigationID/searchTarget/pageTurnRequest`，并有 `onChapterAnchor/onEndAttempt/onMove/onNavigate/onError/canvasReference/selectionContext`。
* `PagedEPUBView`：descriptor `0x1009d8290`、fields `0x100aa3c54`；同样拥有 `publication/root/location/settings/mode/navigationID/searchTarget/pageTurnRequest`，并有 `onReady/onMove/onToggleControls/onEndAttempt/onNavigate/onError/canvasReference/selectionContext/onLoading/isSuspended`。
* `EbookReaderView`：descriptor `0x1009d7d74`、fields `0x100aa3018`；拥有私有 `_publication/_source/_state/_navigationID/_pageTurnRequest`，及 EPUB 侧 `_hasRenderedEPUBPage/_pendingEPUBNote/_epubCanvas/_epubSnapshot/_continuousWebSession`。

**中文解释：** 静态字段证实 `EbookReaderView` 是持有 publication、source、导航 ID/请求及 EPUB canvas/session 状态的总宿主；Paged/Continuous 是各自接收 `publication/root/location/settings` 与导航/回调输入的阅读 surface。它们之间存在明确的“状态接口重合/传递设计”。

**边界。** SwiftUI view 为值类型，field descriptor 只记录声明字段，不记录对象图的指针 owner；因此“EbookReaderView 在某一函数中实例化/直接持有某个特定 PagedEPUBView 或 ContinuousEPUBView 实例”的构造调用边，本轮**未证实**。不能把字段同名写成已观测的 heap ownership。

### 2. PageCurl closure invoke 已证实，但不能命名为 onCommitPreparedPage

**事实。** `PageCurlReaderView` descriptor=`0x1009dc408`、field descriptor=`0x100aaa474`，字段 index 25（0-based）确实名为 `onCommitPreparedPage`；index 24 为 `onMissingAdjacentPage`。

**事实。** `0x1000f5c98` 中存在一个从运行时 offset slot 读取、retain、`blr` 调用、再销毁 closure pair 的完整序列：

```asm
0x1000f5d34  adrp x8,0x100bd8000
0x1000f5d38  ldr  x8,[x8,#0xbe8]          ; runtime field offset
0x1000f5d3c  add  x8,x0,x8
0x1000f5d40  ldr  x21,[x8]                ; invoke function
0x1000f5d48  ldr  x20,[x8,#8]             ; closure context
0x1000f5d50  mov  x0,x20
0x1000f5d54  bl   swift_retain
0x1000f5d58  mov  x0,x19
0x1000f5d5c  blr  x21
0x1000f5d64  mov  x0,x21
0x1000f5d68  mov  x1,x20
0x1000f5d6c  bl   0x10009ce30             ; release/destroy pair
```

并且 `0x1000e993c` 是其 Objective-C bridge caller：

```asm
0x1000e9928  bl  objc_retain_x20
0x1000e9934  mov x0,x19
0x1000e9938  mov x1,x20
0x1000e993c  bl  0x1000f5c98
```

**未证实。** `0x100bd8be8` 的 runtime offset 没有与 field descriptor 的 index 25 对齐；同样未获 closure pair 的 store/生产处。因此该 `blr x21` 只能称为“PageCurl 协调器的一个动态 closure invoke”，不能标为 `onCommitPreparedPage`，也不能标为任何其他具体字段。

### 3. displayedPageID 提交/回滚：明确阻塞说明

**事实。** `PageCurlReaderView.Coordinator` 的 metadata completion 调用 `swift_updateClassMetadata2` 时 `w2=46`；这意味着其 46 项 field-offset vector 在运行时完成。`displayedPageID` 在 descriptor 中为 index 2，类型为 Swift `String`（两机器字）。

**事实。** 在上述 PageCurl 回调附近，实际可见的是单字节 store：

```asm
0x1000f5d28  adrp x8,0x100bd8000
0x1000f5d2c  ldr  x8,[x8,#0xbd8]
0x1000f5d30  strb w19,[x0,x8]
```

这不可能是 String pair 的 `displayedPageID` 写入。

**未证实（明确阻塞）。** 没有该 metadata vector 的运行时 `vector[2]` 数值，也没有任一已对齐 offset 上连续的 `str x/str x`（或 `stp x,x`）String store；更没有成功提交分支与取消/失败分支写回旧值的配对。因此 `displayedPageID` 的提交/回滚状态机仍不能从静态二进制闭合。

### 待验证项与下一步建议

1. 在真机/调试环境于 `swift_updateClassMetadata2` 返回后 dump PageCurl coordinator 的 46 项 offset vector，至少记录 index 2 和 PageCurlReaderView index 25 的实际偏移；对 closure pair store 与 `displayedPageID` String pair store 加 watchpoint。
2. 对 `0x1000e5ab4` 前的 `x23`、`x22`、`d8–d13` 采样，并将 `global[0x100b70430/438]` 解引用为数值 offset，才能把 padding 动态字段命名。
3. 对 `ReaderChapterProgress.onNextChapter/onPreviousChapter` closure store/invoke 设断点，捕获 section/spine index 与资源 URL，才可关闭跨章链；不要由 OPF XPath 或字段名外推。
4. 对 `0x100bd8cf8` 的全部读点、`0x1001a696c` caller 与 PageCurl closure invoke 同时跟踪；只有同一调用栈同时出现 EPUB page/section payload 与 Writer queue block，才能确认 EPUB→落盘。
