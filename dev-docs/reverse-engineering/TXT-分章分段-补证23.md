# TXT 分章分段 补证 23 —— ReaderView 尺寸、两处 Task.create、`_contentLoadTask` retain 与 `LibraryTXTSearchTarget` extra-inhabitant

> 范围严格限于本轮四条点名静态补证，以及任务书要求各一行挂起项；二进制为 `/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64）。虚拟地址换算：`vaddr = fileoff + 0x100000000`。函数边界只采用 `r176_fstarts.json`；反汇编文本为 `/tmp/txtr/full.asm`，其中 `ret (0xd65f03c0)` 有已知漏列，本文不以它判断函数边界。
>
> 证据继承：`TXT-分章分段-补证22.md`、`TXT-分页-补证38.md`、`阅读位置恢复流程-补证36.md`；运行时源码 `/tmp/rt_dl`，IRGen 源码 `/tmp/irgen_dl`。本轮临时脚本一律以 `r427d_` 前缀置于 `/tmp/txtr/`。

## 一、结论汇总

|项|结论|状态|
|---|---|---|
|1|`ReaderView` 有 119 个 FieldRecord，completion function 对应 119 个 TypeLayout 槽已逐项审计；但至少 #0/#1/#118 是外部 SwiftUI 泛型 metadata 的运行时 VWT，主二进制不能推出总 `sizeof/align/stride` 数值。|**未证实**（静态阻断已闭合）|
|2|`0x100357eb8→0x1000c8334`、`0x10035cda0→0x10005b280` 都是 Task API specialized 路径；x0..x4 和 AFP/context 已闭合，strip 后的完整 mangled 名未证实。|部分闭合|
|3|slot `0xfc` 是 ReaderView 字段 #59 `_contentLoadTask`；两次 retain 是其加载出的 x23、x21 两 word，绝非 ReaderView*。|闭合（对象细分未证实）|
|4|VWT `+0x54=0x7fffffff` 是 Max/unknown XI 编码，不能宣称实际 XI 数为该值；需要 lldb。|未证实|

## 二、逐条静态取证

### 2.1 ReaderView：119 字段、总尺寸与 `D+8` 约束

**裁定：本轮不能给出 `sizeof(ReaderView)` 的静态数值真值；状态为「未证实（外部 SwiftUI 泛型布局阻断）」；但 119 个字段的字段序、每个布局槽来源、可静态读出的尺寸记录和阻断点已经全数闭合。** 任何把下列局部信息直接相加为一个具体 `sizeof` 的说法，均不是静态证据，本文明确不采纳。

`ReaderView` descriptor 为 `0x1009db8fc`。其 FieldDescriptor `0x100aa8c60` 的头 16 B 解为 `Kind=0, FieldRecordSize=12, NumFields=119`；首 record=`0x100aa8c70`，末 record=`0x100aa91f8=0x100aa8c70+118*12`。completion function `0x1003e2f24` 的决定性尾部是：

```asm
1003e3284  add x3,sp,#0x8
1003e3288  add x4,x19,#0x10
1003e328c  mov x0,x19
1003e3290  mov w1,#0x100
1003e3294  mov w2,#0x77
1003e3298  bl  0x100976fb8
```

中文解释：`x3=&fieldTypes[0]`、`x4=metadata+0x10` 的 FOV 基址、`w2=119`；`swift_initStructMetadata` 用 119 个实际 `TypeLayout*` 逐一生成 FOV、size、stride。`/tmp/rt_dl/Metadata.cpp::performBasicLayout` 的规则是 `offset=alignUp(size,fieldAlign); FOV[i]=offset; size=offset+fieldSize`，最后 `stride=alignUp(size,overallAlign)`。故只要一个 TypeLayout 运行期未知，数值总和就不能静态闭合。

#### 2.1.1 固定 TypeLayout 原文

|地址|原始四元组 `{size,stride,flags,xi}`|字段 / 中文解释|
|---|---|---|
|`0x10098c760`|`{0xd2,0xd8,0x02030007,0x7fffffff}`|#13 `_settings`，210/216。|
|`0x10098c778`|`{0x21,0x28,0x02220007,0}`|#14 `transitionSourceFrame`，33/40。|
|`0x10098c790`|`{0x28,0x28,0x02230007,0x7ffffffe}`|#18 `initialSearchTarget`，40/40；补证22已证 `LibraryTXTSearchTarget?`。|
|`0x10098c7a8`|`{0x18,0x18,0x00010007,0x7ffffffe}`|24/24 静态槽。|
|`0x10098c7c0`|`{0x38,0x38,0x00030007,0x7ffffffe}`|56/56 静态槽。|
|`0x10098c7d8`|`{0x18,0x18,0x02010007,0x7fffffff}`|24/24 静态槽。|
|`0x10098c7f0`|`{0x40,0x40,0x02030007,0x7fffffff}`|64/64 静态槽。|
|`0x10098c808`|`{0xd0,0xd0,0x02030007,0x7ffffffe}`|208/208 静态槽。|

例：`0x1003e3010 adrp x25,0x10098c000; 0x1003e3014 add x25,x25,#0x790; 0x1003e3018 stp x25,x20,[sp,#0x98]` 将 #18 的上述 40 B TL 直接放到 fieldTypes[18]，不依赖反射字符串推断。

#### 2.1.2 阻断总尺寸的原始机码

|字段|TL 槽|地址 / 指令原文|阻断理由|
|---:|---|---|---|
|#0 `_dismiss`|`[sp,#8]`|`0x1003e2f44..f60 bl 0x100077fe4; 0x1003e2f6c ldur x8,[x0,#-8]; 0x1003e2f70 add x8,x8,#0x40`|local metadata accessor 返回的 SwiftUI 泛型 VWT，主镜像没有运行时 size。|
|#1 `_scenePhase`|`[sp,#0x10]`|同形 `0x1003e2f78..fa4`|同样外部 VWT。|
|#2/#3|`[sp,#0x18]/[sp,#0x20]`|`0x1003e2fa8 adrp x24; 0x1003e2fac ldr x24,[...,#0x548]; 0x1003e2fb0 add x9,x24,#0x40`|可按 Builtin.NativeObject=8/8 处理，但证明 completion 确实混入动态 VWT。|
|#10 `book`|`[sp,#0x58]`|`0x1003e2fd4 bl 0x1001bf3b0; ... add #0x40`|非阻断：分页补证38已定 Book size=321、stride=328、align=8。|
|#118 `_page`|`[sp,#0x3b8]`|`0x1003e3278 ldur x8,[x0,#-8]; 0x1003e327c add x8,x8,#0x40; 0x1003e3280 str x8,[sp,#0x3b8]`|又一个 local metadata accessor VWT。|

已排除：不能从 mangling 长度算尺寸；不能把所有 `State<T>` 当 16 B（本函数静态记录已有 16/24/56/64/208 五种）；不能由 `0x100357e20 and x27,x22,#~7` 反推具体 ReaderView 总 size；不能把 Book 321/328 套到 ReaderView。

#### 2.1.3 与 `D+8` 的互证（只给可成立的约束）

补证22的盒构造：`0x100357e18 add x22,x21,x10`（`C=B+sizeof(ReaderView)`）、`0x100357e20 and x27,x22,#0xfffffffffffffff8`（`D=alignDown(C,8)`）、`0x100357e2c add x1,x27,#0x30`（盒 size=`D+0x30`），以及 `0x100357e7c strb w8,[x28,x22]`、`0x100357e8c stp ...,[x8,#8]`（40 B payload 从 `D+8` 起）。

这些指令可证闭包盒在这里把 `initialSearchTarget` 放在 8-byte 对齐位置，且 Bool 后有填充；**不能独立证明 `sizeof(ReaderView)%8==0`**，因为 `D=alignDown(C,8)` 在任意 C 都成立。补证22将 `D+8=alignUp(C+1,8)` 等同于 C 已 8 对齐需要额外前提；而本轮目标正是 ReaderView align/size 真值，该前提不能反向作为结论。本报告将它保留为布局交叉约束，而非数值证明。

#### 2.1.4 119 字段 completer 审计表


### 2.1.4 119 字段的 completer 槽逐项审计表（上半 #0–84）

表中 `TL` 是 `0x1003e2f24` 写入 `[sp+8+8*i]` 的 TypeLayout 来源。表内 size/stride 仅在该槽静态可读或已有本镜像定案时填写；“动态”不是猜测，恰是最终总尺寸未证实的原因。

|#|字段|TL 槽证据|静态可读 size/stride|
|---:|---|---|---|
|0|`_dismiss`|VWT+0x40 local `0x100077fe4`|动态|
|1|`_scenePhase`|VWT+0x40 local `0x100077fe4`|动态|
|2|`_autoReadingInterval`|VWT+0x40 `_$sBoWV`|8/8|
|3|`_autoScrollSpeed`|VWT+0x40 `_$sBoWV`|8/8|
|4–9|`_autoScrollLastItemVisible`…`_automaticSimulationTurnRequest`|static TL|各 16/16|
|10|`book`|VWT+0x40 local `0x1001bf3b0`|321/328（Book，补证38）|
|11–12|`previewEnabled`,`previewMode`|static TL|各 1/1|
|13|`_settings`|static TL `0x10098c760`|210/216|
|14|`transitionSourceFrame`|static TL `0x10098c778`|33/40|
|15|`onRequestClose`|static TL|16/16|
|16|`wrapsInNavigationStack`|static TL|1/1|
|17|`onRecoveryExit`|static TL|16/16|
|18|`initialSearchTarget`|static TL `0x10098c790`|40/40|
|19|`onOpenDetail`|static TL|16/16|
|20–23|`onProgressChange`…`onBookContentEdited`|`() -> ()` VWT+0x40|各 16/16|
|24|`onUnfinish`|static TL|16/16|
|25|`onFinish`|`() -> ()` VWT+0x40|16/16|
|26–30|`_controlsVisible`…`_activePanel`|static TL|各 16/16|
|31|`_searchPresentation`|VWT+0x40 local `0x1000aab04`|动态|
|32|`_marksVisible`|static TL|16/16|
|33|`_searchReturnOffset`|static TL|24/24|
|34|`_searchReturnWindow`|static TL|56/56|
|35–36|`_isBookmarked`,`_bookmarkPullOffset`|static TL|各 16/16|
|37|`_lastPageTurnSource`|static TL|24/24|
|38–39|`_bookmarks`,`_annotations`|static TL|各 16/16|
|40|`_annotationSaveError`|static TL|24/24|
|41|`_didApplyInitialSearchTarget`|static TL|16/16|
|42|`_searchHighlightAnnotation`|VWT+0x40 local `0x1000aab04`|动态|
|43|`_pendingNoteSelection`|static TL|40/40|
|44|`_noteText`|static TL|24/24|
|45|`_noteEditorVisible`|static TL|16/16|
|46|`_selectedAction`|static TL|24/24|
|47|`_autoFinish`|VWT+0x40 `_$sBoWV`|8/8|
|48–49|`_pageTurnDirection`,`_pageHistory`|static TL|各 16/16|
|50|`_readerBookOverride`|VWT+0x40 local `0x1000aab04`|动态|
|51|`_preparedBookText`|static TL|16/16|
|52|`_fullText`|static TL|24/24|
|53|`_fullTextLength`|static TL|16/16|
|54|`_textIndex`|static TL|64/64|
|55–59|`_usesChineseColumns`…`_contentLoadTask`|static TL|各 16/16|
|60–64|`_textBlocks`…`_pageRanges`|static TL|各 16/16|
|65–67|三个 Reader Page Size|static TL|各 24/24|
|68–71|safe area / Task|static TL|各 16/16|
|72|`_adjacentPaginationRequestKey`|static TL|24/24|
|73|`_settingsRepaginationTask`|static TL|16/16|
|74|`_paginationRequestID`|VWT+0x40 local `0x100077fe4`|动态|
|75–79|五个 offset/index|static TL|各 24/24|
|80|`_scrollTrackingSuppressed`|static TL|16/16|
|81–82|`_scrollRestoreToken`,`_scrollLayoutGeneration`|VWT+0x40 local `0x100077fe4`|动态|
|83–84|`_scrollWindowRebaseTask`,`_scrollRestoreTargetY`|static TL|各 16/16|

### 2.1.5 119 字段审计表（下半 #85–118）

|#|字段|TL 槽证据|静态可读 size/stride|
|---:|---|---|---|
|85|`_scrollRestoreGeneration`|static TL|16/16|
|86|`_scrollRestoreObservation`|static TL|24/24|
|87–88|`_lastScrollCommitOffset`,`_scrollModeEntryOffset`|static TL|各 24/24|
|89–91|三个 scroll/page Bool 状态|static TL|各 16/16|
|92|`_queuedPageTurnDirection`|static TL|24/24|
|93|`_pageTurnUnlockTask`|static TL|16/16|
|94–95|两个 animation Bool 状态|static TL|各 16/16|
|96|`_appliedReaderSettings`|static TL `0x10098c808`|208/208|
|97–98|`_scrollTextItemCache`,`_scrollBaseItems`|static TL|各 24/24|
|99–101|`_scrollAnchorOffset`,`_readingSessionID`,`_readingSessionAccumulator`|static TL|各 16/16|
|102|`_readingActivityClock`|static TL|24/24|
|103–104|`_readingSessionStartOffset`,`_readingSessionStartProgress`|static TL|各 16/16|
|105–106|`_readingSessionOpenRecorded`,`_bookTransitionVisible`|static TL|各 16/16|
|107–108|`_bookTransitionProgress`,`_bookTransitionOpacity`|static TL|各 16/16|
|109|`_bookTransitionClosing`|static TL|16/16|
|110|`_bookTransitionSnapshot`|static TL|16/16|
|111|`_didRunBookOpeningTransition`|static TL|16/16|
|112|`_bookOpeningTask`|static TL|16/16|
|113–115|三个 opening Bool 状态|static TL|各 16/16|
|116|`_openingTextPreview`|static TL|24/24|
|117|`_didLogFirstStablePage`|static TL|16/16|
|118|`_page`|VWT+0x40 local `0x100077fe4`|动态|

表中“Bool 状态”为属性名分类，不是声称 SwiftUI `State<Bool>` 的存储是 1 B；恰恰相反，completer 给它们的 concrete TypeLayout 是 16/16。字段 #11 与 #16 才是裸 Bool 1/1。

### 2.2 两处 Task.create 的符号/API 层实参

**裁定：两个入口的完整 Swift mangled 符号名均已被 strip，故「精确符号名」未证实；但二者都能静态闭合为 `Task<Void,Never>` 的 app 内 specialized `Task.init(name:priority:executorPreference:operation:)` 路径。**

#### 2.2.1 `0x100357eb8 → 0x1000c8334`

```asm
100357ea0 adrp x3,0x10098c000
100357ea4 add  x3,x3,#0xce0        ; AFP=0x10098cce0
100357ea8 mov  x0,#0
100357eac mov  x1,#0
100357eb0 ldr  x2,[x19,#0x80]
100357eb4 mov  x4,x28              ; 刚分配的 closure box
100357eb8 bl   0x1000c8334
```

|API 层寄存器|值|中文含义|
|---|---|---|
|x0/x1|0/0|`name: String? = nil` 的两字表示。|
|x2|`[x19,#0x80]`|调用点的 `TaskPriority?`。|
|x3|`0x10098cce0`|operation 的 async function pointer record。|
|x4|`x28`|闭包 context box（已装入 Book、ReaderView、Bool、40 B target）。|

helper 的一一保存：`0x1000c8354 mov x19,x4`、`...8358 mov x23,x3`、`...835c mov x22,x2`、`...8360 mov x21,x1`、`...8364 mov x25,x0`。`0x1000c84ec..fc bl 0x100976ca0` 分配 0x20 B bridge，`0x1000c8500 mov x4,x0; 0x1000c8504 stp x23,x19,[x0,#0x10]` 写入 AFP/context，随后 `0x1000c8550 bl 0x1009770cc` 调 `_swift_task_create`。因此 AFP 在 bridge 内，并非 runtime 调用的裸 x3。

#### 2.2.2 `0x10035cda0 → 0x10005b280`

```asm
10035cd88 adrp x3,0x10098c000
10035cd8c add  x3,x3,#0xcf0        ; AFP=0x10098cf0
10035cd90 mov  x0,#0
10035cd94 mov  x1,#0
10035cd98 mov  x2,x23
10035cd9c mov  x4,x25              ; 第二层 closure box
10035cda0 bl   0x10005b280
```

x0/x1 仍为 nil name；x2=x23 为调用点 priority；x3=`0x10098cf0`；x4=x25 为第二层 box。`0x10005b280..b288` 先固定 `x5=0x1003e9f84` 再跳公共体；公共体 `0x10005b2b0 mov x19,x4`、`...b2b4 mov x21,x3`、`...b2b8 mov x24,x2`、`...b2bc mov x23,x1`、`...b2c0 mov x25,x0`，故五个 API 实参未歧义。`0x10005b3f8 mov x0,x19; 0x10005b3fc bl 0x100977048` retain context，符合创建路径。

**边界：** A 明确静态落 `_swift_task_create`；B 是带固定 x5 的 specialization veneer，公开实参形态同构。B 后续 runtime 内部 exact call 与两个 stripped mangled 名均**未证实**，不得把 label `Task.create` 当符号真名。

### 2.3 `ctx+0x540`、slot `0xfc` 与 retain 对象

**裁定：两处 retain 是 `_contentLoadTask` 二字存储的 x23、x21，不是 ReaderView*；两个 word 的 ABI 内部角色未证实。**

`0x10035d860 ldr x8,[x22,#0x540]` 取 ReaderView*；`0x10035d864 ldrsw x9,[x21,#0xfc]` 取 FOV。`(0xfc-0x10)/4=59`，而 `0x100aa8c70+59*12=0x100aa8f34` 的 FieldRecord 名为 `_contentLoadTask`。接着：

```asm
10035d868 add x8,x8,x9
10035d86c ldp x21,x23,[x8]
10035d870 str x21,[x22,#0x3e0]
10035d874 str x23,[x22,#0x3e8]
10035d87c mov x0,x23
10035d880 bl  0x100977048            ; retain x23
10035d884 mov x0,x21
10035d888 bl  0x100977048            ; retain x21
```

后续 `0x10035d8b8 mov x0,x21; bl 0x100977030`、`0x10035d8c0 mov x0,x23; bl 0x100977030` 配对释放。同形副本为 `0x10035da34..da64`：再读 FOV `#0xfc`、再 ldp x21/x23、按相同顺序 retain。由于 retain 前 x0 明确被 `mov x0,x23` 和 `mov x0,x21` 覆盖，读自 `ctx+0x540` 的 ReaderView* 不可能是 retain 实参。

Field #59 typeref `0x100a5d3c8` 原字节为 `02 9f ec 0b 00 79 53 63 54 79 79 74 02 23 03 0c 00 47 53 67 47 00`，有 `State<…?>` 外包装；SwiftUI.State/Task 内部 representation 不在主镜像。所以“word0=Task 实例、word1=witness”等进一步命名为**未证实**。

### 2.4 `LibraryTXTSearchTarget` extra inhabitants 与挂起项

**裁定：`+0x54=0x7fffffff` 是 Max/unknown XI 编码，不是可报告为“实际 2,147,483,647 个 extra inhabitants”的数。实际 extra-inhabitant 数未证实。**

|证据层|地址 / 原文|中文解释|
|---|---|---|
|descriptor|`0x1009d8788 flags=0x00000051`|kind=17，`struct LibraryTXTSearchTarget`。|
|自身 VWT|`0x100b24048`: `+0x40=0x28,+0x48=0x28,+0x50=0x02030007,+0x54=0x7fffffff`|payload size=stride=40、align 8、XI 最大编码。|
|Optional TL|`0x10098c790={0x28,0x28,0x02230007,0x7ffffffe}`|Optional 仍 40 B；`Max-1` 是单载荷 enum 扣掉 `.none` 后的布局值。|

不能把 Optional TL 的 `0x7ffffffe` 当 payload XI；不能由 Optional 没长一字节推出准确 XI；也不能将 Max 编码当实际可枚举数。静态只闭合“编译器可利用至少一个 extra inhabitant 省略独立 tag”。

## 三、交叉验证、排除路径与待验证

### 3.1 ReaderView 数值真值的 lldb 判据

在 metadata 完成之后停住 `0x1003e3298` 的下一条，读取 `x19` 的 VWT。建议单行：

```lldb
br s -a 0x1003e329c; c; register read x19; memory read -fx -s8 -c4 ($x19-8)+0x40
```

期望连续四项为 `{size,stride,flags,xi}`；其中 `flags & 0xff` 给 alignMask，align=alignMask+1。若要逐字段打印 FOV，执行 `memory read -f d -s4 -c119 $x19+0x10`。这是唯一能同时消除 #0/#1/#31/#42/#50/#74/#81/#82/#118 等动态 TL 歧义的直接判据。

### 3.2 LibraryTXTSearchTarget XI 的 lldb 判据

实际 XI 的语义由运行时 VWT witness 而非静态 Max encoding 才能确定。先断 `0x1003e3018`（#18 TL 已入栈）或任意取得类型 metadata 的调用点，读取 `LibraryTXTSearchTarget` VWT 后，以 runtime 的 `getExtraInhabitantCount` / `storeExtraInhabitant` 行为验证；仅 `memory read` 的 `+0x54` 会再次看到 Max，不能解决问题。可执行的最小记录命令：

```lldb
br s -a 0x1003e3018; c; memory read -fx -s8 -c4 0x100b24088
```

它复核静态 `{40,40,flags,0x7fffffff}`；若目标是“实际数量”，必须在 `swift_getExtraInhabitantIndex` 或该 VWT enum witness 处对真实非 nil / nil payload 实测，当前纯静态范围**未证实**。

### 3.3 点名的其他 lldb 域项（一行挂起）

- **`0x10021d9a0` 业务名：未证实。** 静态应在该函数入口停住、记录 x0..x7 与返回值，再按调用者语义定名；仅地址与 call graph 不能产生业务名。
- **ReaderView runtime align：未证实。** 与 3.1 同一 VWT `+0x50` 可直接给出；不接受模板 flags 替代 runtime 值。
- **`_contentLoadTask` 二 word 各自对象角色：未证实。** 在 `0x10035d87c` / `0x10035d884` 断下，分别观察 x0 的 isa/metadata；不得从 ldp 次序猜 Task/witness。
- **两个 Task helper 的完整 mangled 符号：未证实。** 只能用 dSYM、未 strip 构建或运行时 backtrace 的符号服务器；本二进制静态符号表已排除该路径。

## 四、更正与边界

1. **更正 D+8 的推理力度。** `0x100357e20 and x27,x22,#~7` 是向下 8 对齐，单独只证明 `D=floor(C/8)*8`。它不能反推出 C 已 8 对齐，也就不能单独证明 ReaderView size 是 8 的倍数。此前将盒内 `D+8` 布局用于推导此数值性质的表述，本轮降级为“布局兼容约束”。
2. **更正“VWT +0x54 等于实际 extra inhabitants”的表述。** 对 LibraryTXTSearchTarget，此值 `0x7fffffff` 必须报作 Max/unknown 编码；静态只能证明 Optional 布局不增字节。
3. **边界。** `State` 字段的 16/24/56/64/208 B 是 completer 传入的 concrete TypeLayout 数，不是属性源码语义；表内绝不把属性名中的 Bool/Task 当作其存储尺寸。

## 五、本轮新脚本与产物清单

|文件|作用|关键输出|
|---|---|---|
|`/tmp/txtr/r427d_readerv.py`|从 FieldDescriptor `0x100aa8c60` 枚举 119 FieldRecord，打印字段名、type stream 地址与原始 bytes|`r427d_reader_fields.txt`，#0–118 完整字段序。|
|`/tmp/txtr/r427d_layout.py`|直读关键 24 B TypeLayout 四元组|核对 `0x10098c760/778/790/7a8/7c0/7d8/7f0/808`。|
|`/tmp/txtr/r427d_calc.py`|一次性布局和的**反例脚本**|演示任意硬塞动态尺寸会得到伪数值，因此不作为结论。|
|`/tmp/txtr/r427d_reportgen.py`|把 `r399a_symrun.py` 的 completer 槽与 FieldRecord 名字联结，生成 119 字段审计表|`r427d_fieldtable.md`。|
|`r427d_completer.raw`|`0x1003e2f24..32c8` 原始布局 completer dump|119 TL 槽 + `swift_initStructMetadata` call。|
|`r427d_task1.raw`|`0x1000c8334..85d0` 原始 Task helper dump|A 的 bridge `+0x10/+0x18` 与 `_swift_task_create`。|
|`r427d_task2.raw`|`0x10005b280..b414` specialized veneer dump|B 的 x5 固定、x0..x4 保存。|
|`r427d_d8ec.asm`|`0x10035d830..dab0` 读体 dump|#59 field load、x23/x21 retain/release。|

**复现命令：**

```sh
cd /tmp/txtr
python3 r425b_field2.py 0x100aa8c60
python3 r399a_symrun.py 1003e2f24 1003e32a8
python3 r326_dump.py 1003e2f24 1003e32c8
python3 r326_dump.py 1000c8334 1000c85d0
python3 r326_dump.py 10005b280 10005b414
python3 r326_dump.py 10035d830 10035dab0
python3 r427d_readerv.py
python3 r427d_layout.py
python3 r427d_reportgen.py
```

### 闭合统计

- 点名主条目 4 项中：**1 项闭合**（#3 的“retain 不是 ReaderView、而是字段二 word”）；**3 项含未证实成分**（#1 数值总 size、#2 exact mangled symbols/B runtime 内部终点、#4 实际 XI）。
- 独立的静态子结论已闭合：119 FieldRecord/fieldTypes 逐项映射、#59 slot/FOV、两 Task API x0..x4、A 的 AFP bridge、VWT/TL 四元组、Max/unknown XI 语义、D+8 不足以倒推 ReaderView 总 size。
