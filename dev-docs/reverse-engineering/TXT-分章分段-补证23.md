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

