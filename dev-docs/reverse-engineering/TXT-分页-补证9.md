# TXT 分页补证 9：Task 描述符首级解码、真分页调用条件与签名/更新复核

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base `0x100000000`）。

**结论先行。** 本轮将 `0x10097d370/0x10097d378` 的首级相对指针实际解到 `0x1000f6018`、`0x1000f5f44`、`0x1000e2158` 等 async/runtime 入口，但这些入口展开范围内没有 `bl 0x100245ddc`，故 jobs→真分页仍**未闭合**，不得宣称二者相连。真分页的两个直接 caller 均已取得其调用前条件/ABI；它们都以 `w4=0x40` 调 `0x100245ddc`。三签名的首次构造与文字格式仍未证实；Coordinator 更新门复核结果仍是裸对象指针比较，而不是字符串内容比较。

## 一、三签名：复制点、首次构造及更新判定

### 1. `0x1003a5a70` 确是输入 aggregate 的复制者，不是签名首次构造者

**事实（地址、指令）。**

```asm
0x1003a5a94  mov x22,x20             ; 保存输入 aggregate 基址
0x1003a5a98  mov x19,x8              ; 返回 aggregate 基址
...
0x1003a5ba0  ldp x25,x26,[x22,#0x120]
0x1003a5ba4  ldp x27,x28,[x22,#0x130]
0x1003a5ba8  ldp x23,x22,[x22,#0x140]
...
0x1003a5bdc  mov x0,x25; mov x1,x26; bl 0x1000c20e0
0x1003a5be8  mov x0,x27; mov x1,x28; bl 0x1000c20e0
0x1003a5bf4  mov x0,x23; mov x1,x22; bl 0x1000c20e0
...
0x1003a5cb8  stp x25,x26,[x19,#0x120]
0x1003a5cbc  stp x27,x28,[x19,#0x130]
0x1003a5cc0  stp x23,x22,[x19,#0x140]
0x1003a5cfc  b   0x1003a5a70
```

**中文解释。** 三个 16-byte Swift 值均先从输入 `x20`（保存为 `x22`）取出，经同一个所有权 helper 后写到返回值基址 `x8→x19`。尾入口 `0x1003a5cfc` 无条件跳至该实现。此函数内没有把 `String.append`、字符串插值、Hasher 或格式化结果写入这三个 slot 的指令链；它只能证明值被复制，不能证明它们第一次在此生成。

**direct-caller 复核。** 对 `full.asm`、`blrefs/xrefs` 和 r2 `axt` 的检索均没有给出可复核的常规 `bl 0x1003a5a70` 调用者；该函数所在 SwiftUI aggregate 返回约定含隐藏结果地址 `x8`，不能因“没有 direct BL”倒推不存在调用。也不能凭邻近 builder（`0x1003a5d00`）推定为 producer：其中观察到的 aggregate 写入同样是 load/copy 形态。

**未证实。** `x20` 的可命名上游、`+0x120/+0x130/+0x140` 三值的首条非复制 `stp`、每个签名的输入字段、固定文字/分隔符、插值、编码和 hash 算法，均未取得指令级证据。

### 2. Coordinator 的“更新门”是对象身份比较，不是 `String.==` 或 memcmp

**事实（此前已闭合、重核未改）。**

```asm
0x1003a20d8  ldr x24,[x21,#0x110]
0x1003a20e0  ldr x8,[x8,#0x6b8]
0x1003a20e4  ldr x25,[x0,x8]
0x1003a20e8  str x24,[x0,x8]
0x1003a20f4  cmp x24,x25
0x1003a20f8  b.eq 0x1003a2100
0x1003a20fc  bl 0x1003538a0
```

**中文解释。** 这里比较的是两个单机器字对象/引用值；相同则跳过 `0x1003538a0`。它不是两个 16-byte Swift String pair 的逐字比较，也未调用 `memcmp`、`_stringCompareWithSmolCheck`、Swift `String.==` witness 或 Objective-C `isEqual:` selector。因此可严谨表述为：**该更新路径具有一个“引用身份改变才调用 helper”的门**；不可表述成“签名内容相等则不更新”。

三个签名安装仍为：

```asm
0x1003a217c  ldp x0,x1,[x21,#0x130]
0x1003a2190  stp x0,x1,[x8]          ; metadata field offset slot +0x6c8
...
0x1003a21a4  ldp x0,x1,[x21,#0x140]
0x1003a21b8  stp x0,x1,[x8]          ; metadata field offset slot +0x6d0
0x1003a21cc  bl  0x1003a1f34
```

结合既有 metadata 解码，`+0x120/+0x130/+0x140` 对应源 snapshot 中的 layout/attributed/color 三个 string ABI pair；目的字段由运行时 metadata slot 计算。`0x1003a1f34` 内无直接 `bl 0x100245ddc`。

### 3. 更新后的 UI 链存在，但三种具体动作均未证实

```asm
0x1003a21cc  bl 0x1003a1f34
0x1003a2214  bl 0x1003a234c
0x1003a2224  bl swift_dynamicCastClass
0x1003a223c  bl 0x10039d74c
```

**中文解释。** 这闭合了“签名安装后进入 helper/动态转换/UI 相关调用链”。对 `0x1003a1f34` 和本函数复核：没有直接 `bl 0x100245ddc`，也没有已解析为 `setNeedsDisplay`、`CTFramesetterCreateFrame`、`CTFrameDraw` 或 attributed-string 构造的 selector/调用。因此下列说法均为**未证实**：

1. 任何一个签名变化会重建 attributed text；
2. 任何一个签名变化会 `setNeedsDisplay`；
3. 任何一个签名变化会重分页，或间接到达 `0x100245ddc`；
4. 此路径使用 `memcmp`、`isEqual:`、pointer equality 以外的内容比较来抑制更新。

## 二、ReaderPaginationJobs → Task 描述符：已解一级入口，未抵达真分页

### 1. `swift_task_create` 的描述符常量及相对指针解码

任务包装器的既有事实：

```asm
0x1000c8538  adrp x3,0x10097d000
0x1000c853c  add  x3,x3,#0x378       ; x3=0x10097d378
0x1000c8550  bl swift_task_create
...
0x1000c859c  adrp x3,0x10097d000
0x1000c85a0  add  x3,x3,#0x370       ; x3=0x10097d370
0x1000c85ac  bl swift_task_create
```

**原始字节 / 解码事实。** 从 fileoff=`vaddr-0x100000000` 读取 32-bit signed relative words：

```text
0x10097d370: 0xff778ca8  -> 0x1000f6018
0x10097d378: 0xff778ca0  -> 0x1000f6018
0x10097d380: 0xff778bc4  -> 0x1000f5f44
0x10097d3a0: 0xff764db8  -> 0x1000e2158
```

**中文解释。** `0x10097d370` 与 `0x10097d378` 是相邻、重叠读取的 Swift async/runtime 描述数据，而不是可直接当作普通函数入口的代码地址。其可解析的首级 relative targets 包括 `0x1000f6018`、`0x1000f5f44`、`0x1000e2158`；描述结构其余字段尚未完成 ABI 类型化，故不把每个 word 武断命名为 invoke/resume。

### 2. 首级 target 的真实控制流：均为 task/continuation 包装，不是分页 direct caller

**`0x1000f6018`：**

```asm
0x1000f6034  ldp x21,x20,[x20,#0x10]
0x1000f6044  bl  swift_task_alloc
0x1000f6058  stp x22,x9,[x0]
0x1000f605c  ldrsw x9,[x23]
0x1000f6060  add x3,x9,x23
...
0x1000f6084  br  x3
```

它通过描述符相对偏移算出 `x3` 后 tail-branch；该块自身没有 `bl 0x100245ddc`、`bl 0x1002236a0` 或 `bl 0x10035e508`。

**`0x1000f5f44`：**

```asm
0x1000f5f90  ldp x21,x23,[x20,#0x10]
0x1000f5f94  ldr x24,[x20,#0x20]
0x1000f5fa4  bl  swift_task_alloc
...
0x1000f5ff0  b   0x1000dff50
```

它从 capture 解出多个参数、分配 task storage 后 tail-branch 至 `0x1000dff50`。在对该 target 的展开检索范围内，未见上述两个真分页 caller 或 `0x100245ddc` 直接调用。

**`0x1000e2158`：** 已作为 descriptor 可达的首级 target 记录；在已展开/检索范围内同样未出现到 `0x100245ddc`、`0x1002236a0`、`0x10035e508` 的 direct call。

**严格结论。** 已证明 task descriptor 能解到运行时/async 包装入口；尚未证明任何一个 `ReaderPaginationJobs` task 最终调用 `TextPaginator` 真分页 ABI。并发数、UUID 去重语义、同一 UUID 的互斥关系仍**未证实**；`swift_task_create` 出现两条分支不足以推出“并发数为 2”。

## 三、真分页 caller：调用条件、ABI 与 cache/jobs 关系边界

### 1. 全二进制可复核的两个直接 caller

`full.asm` 中 `bl 0x100245ddc` 仅见两处：`0x1002236a0`、`0x10035e508`。

#### A. `0x1002236a0` 的前置条件与参数

```asm
0x1002235d8  cmp x21,#0x1
0x1002235dc  b.lt 0x1002238bc
0x1002235e0  ldr x8,[x28,#0x10]
0x1002235e4  ldur x9,[x29,#-0xd8]
0x1002235e8  cmp x8,x9
0x1002235ec  b.hs 0x1002238bc
0x1002235f0  bl 0x1009750d4
0x1002235f4  tbnz w0,#0,0x1002238bc
...
0x100223668  cmp x22,x0
0x10022366c  b.eq 0x1002238c4
0x100223670  cmp x23,#0x1
0x100223674  b.lt 0x1002238c4
...
0x10022368c  ldur x0,[x29,#-0x90]
0x100223690  mov x1,x22
0x100223694  mov x2,x23
0x100223698  mov x3,x20
0x10022369c  mov w4,#0x40
0x1002236a0  bl  0x100245ddc
0x1002236a4  mov x19,x0
0x1002236a8  mov x26,x1
0x1002236ac  stur x2,[x29,#-0x98]
```

**中文解释。** 真分页调用只在多重检查通过后发生：`x21>=1`、某容器/界限比较未越界、helper 返回 bit0 未置、另一个结果与 `x22` 不相等、且 `x23>=1`。但没有对应 Swift nominal type / 参数签名的符号，所以不得把任一检查命名为页码、文本长度、cache miss 或取消状态（尽管 `0x1009750d4` 在早轮上下文被认为是取消相关，单靠此段仍不改变 ABI 未命名边界）。调用 ABI 可确定为 `x0,x1,x2,x3,w4=0x40`，返回至少使用 `x0,x1,x2`。

#### B. `0x10035e508` 的参数准备

```asm
0x10035e4e4  mov x0,x28
0x10035e4e8  mov x1,x23
0x10035e4ec  mov x23,x20
0x10035e4f0  bl  0x100974948       ; ObjC bridge helper
0x10035e4f4  mov x20,x0
0x10035e4f8  mov x1,x24
0x10035e4fc  mov x2,x19
0x10035e500  mov x3,x23
0x10035e504  mov w4,#0x40
0x10035e508  bl  0x100245ddc
0x10035e50c  ...保存 x0
0x10035e514  mov x25,x1
0x10035e51c  ...保存 x2
```

**中文解释。** 此处先对 `x28` 经 Foundation bridge helper，再以 bridge 结果作为 `x0`，其余参数置入 `x1..x3`，同样的 mode/常量为 `0x40`。该点前的调用流没有本地可见的 `ReaderPaginationJobs` actor selector/metadata，也没有直接 `ReaderPageRangeMemoryCache` 命名引用。

### 2. 与 `ReaderPageRangeMemoryCache` / `ReaderPaginationJobs` 的关系：当前只能证明并存，不能嫁接调用图

**已证实的类型文本。** `cstring_addr.txt` 中：

```text
0x1009bac20  _TtC10txt_reader13TextPaginator
0x1009bac40  _TtC10txt_reader26ReaderPageRangeMemoryCache
0x1009bacf0  _TtC10txt_reader20ReaderPaginationJobs
```

**边界。** `0x1002236a0` 和 `0x10035e508` 的局部指令确实为唯一真分页调用；jobs 已能创建 task，cache/jobs 类型也确实存在。但本轮没有取得从任一 caller 到这两个 nominal type 的 metadata/field/selector 链，亦未取得 task invoke/resume 的完整最终间接跳转。因此以下命题均为**未证实**：

* 两个 caller 是否直接由 UI layout 调用；
* 是否先查 `ReaderPageRangeMemoryCache` 再调用 paginator；
* 是否由 `ReaderPaginationJobs` 投递/去重后调用；
* cache hit/miss、缓存写回及 job 并发上限。

## 四、UIPageViewController owner 复核、待验证项与下一步

### 1. `0x10041c598` / `0x1000eec50` 的 owner：沿用第 61 轮已闭合/未闭合边界

**共同事实：两点都 alloc UIKit `UIPageViewController`。** classref bind slot `0x100b66100` 解为 `UIPageViewController`；两段都装该 slot、调用 `objc_allocWithZone`，随后向对象发送 init selector：

```asm
0x10041c598  adrp x8,...
0x10041c59c  ldr  x0,[x8,#0x100]      ; UIPageViewController classref
0x10041c5a0  bl   objc_allocWithZone
...
0x10041c600  mov x0,x21; mov x2,x20; mov x3,#0; mov x4,x23
0x10041c610  bl  objc_msgSend
```

```asm
0x1000eec50  adrp x8,...
0x1000eec54  ldr  x0,[x8,#0x100]      ; 同一 UIPageViewController classref
0x1000eec58  bl   objc_allocWithZone
...
0x1000eec64  mov x2,x22; mov x3,#0; mov x4,x19
0x1000eec70  bl  objc_msgSend
```

**中文解释。** 这能证明两处实例化的是 UIKit pager，且 `navigationOrientation` 参数位 `x3=0`。`transitionStyle` 位 `x2` 是活跃寄存器值（分别为 `x20/x22`），不是本地立即数；因此不能断言 `.scroll` 或 `.pageCurl`。

**owner 结论。** `0x10041c598` 邻近代码明确装载 `EPUBPagingController` 文本：

```asm
0x10041c588  adrp x2,0x10097d000
0x10041c58c  add  x2,x2,#0x458       ; r2 注释：EPUBPagingController
```

但这只能证明该函数附近/初始化上下文关联 EPUB 类型文本，尚未取得“外层 Swift function nominal owner = 某个完整类型名”的 method-descriptor 到实现反解。`0x1000eec50` 也未取得回溯到 TextReaderPageView/TXT 的类型调用链。故两个点的**精确 owner 类型名均未证实**，不能归属 TXT；第 61 轮的结论“`0x1000d7f74` 属 EPUBPagingController”不应外推到这两点。

### 2. 待验证项 / 下一步建议

1. 对 `0x10097d370/378` 的 Swift async descriptor 做完整 ABI 解释：分辨 invoke、resume、context descriptor 与 flags；沿每一个最终 `br/blr` 跳转落点继续展开，才可判 jobs 是否到两个真分页 caller。
2. 用运行时 Swift metadata、函数 replacement/thunk 表或动态 trace 回溯 `0x1003a5a70` 的输入 aggregate；目标是三 slot 的第一条非复制 store，以及其前的 append/interpolation/hash 数据流。
3. 反解 `0x1002236a0`、`0x10035e508` 所在 Swift 函数的 nominal context / method descriptor，给 `x0..x3` 赋可验证类型；之后才可判其 UI layout、cache 或 jobs 归属。
4. 从 `0x10041c598`、`0x1000eec50` 向函数开头及 method descriptor 反查，要求取得“实现地址→nominal owner”的闭合证据；仅有附近 EPUB 字符串不能替代该证据。
