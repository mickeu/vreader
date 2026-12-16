# TXT 分页补证 11：签名类型闭合、async 间接续体与 UIKit pager 的 EPUB 归属

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`，arm64，image base=`0x100000000`，故 `fileoff=vaddr-0x100000000`。  
**结论先行**：三组 `+0x120/+0x130/+0x140` 值**不能**命名为 `AttributedSignature` / `LayoutSignature` / `Snapshot` 中任一者：字段描述符给出的字段数分别为 11、4、6，而该 aggregate 是 `0x150` 字节并且三个槽各为 16 字节；只证明其为含三组双字值的 336-byte aggregate copy。`0x10041c598` 和 `0x1000eec50` 所在路径则已能从两处 `str.EPUBPagingController`、同一 UIKit 构造序列、SwiftUI coordinator getter，收紧为 **EPUBPagingController 相关的 UIPageViewControllerRepresentable 构造/更新路径**，不是 TXT pager 证据。jobs 路径展开到 task-switch 和 UUID/generation 字符串，但所有可见直接调用中仍无 `0x100245ddc`；jobs→真 TXT 分页未闭合。

## 一、三签名 aggregate：类型候选排除、字段描述符与构造链边界

### 1. 可复核的 nominal type 候选

`meta_all.json` 中与分页/签名最相关的真实 nominal metadata 如下；括号内为 descriptor 与字段描述符地址：

```text
Snapshot                    desc=0x1009d91d0, fielddesc=0x100aa5848
  classificationVersion, length, checkpointStride, paragraphs, fullContext, strictContext
TextPaginator               desc=0x1009d98d4, fielddesc=0x100aa63f4, fields=[]
ReaderPageRangeMemoryCache  desc=0x1009d9910, fielddesc=0x100aa6404
  lock, diskLock, cache, keys, generations
ReaderPaginationJobs        desc=0x1009d9990, fielddesc=0x100aa646c
  $defaultActor, jobs
AttributedSignature         desc=0x1009db730, fielddesc=0x100aa881c
  text, title, fontSize, fontFamily, lineSpacing, characterSpacing, blockType,
  visibleRangeLocation, visibleRangeLength, layoutWidth, annotationSignature
LayoutSignature             desc=0x1009db770, fielddesc=0x100aa87dc
  pageRangeLocation, pageRangeLength, width, height
```

**字段描述符的机器码/数据依据。**

* `0x100aa881c` 原始头为 `d4 47 fb ff 00 00 00 00 00 00 0c 00 0b 00 00 00`；其中小端 `0x000b` 是 field count。随后的相对 name 指针解得：`text/title/fontSize/fontFamily/lineSpacing/characterSpacing/blockType/visibleRangeLocation/visibleRangeLength/layoutWidth/annotationSignature`。
* `0x100aa87dc` 原始头为 `0e 48 fb ff 00 00 00 00 00 00 0c 00 04 00 00 00`；field count=`4`，相对 name 指针解得 `pageRangeLocation/pageRangeLength/width/height`。
* `0x100aa5848` 的头中 `06 00 00 00`；`meta_all.json` 的对应已解字段为六项 Snapshot 字段。

**结论（事实）。** 这证明 app 内确有 `AttributedSignature` 和 `LayoutSignature` 两个明确命名的值类型，以及分页相关 `Snapshot`、`TextPaginator`、cache、jobs 类型。

### 2. 三个 `+0x120/+0x130/+0x140` 槽的类型：排除而非命名

`0x1003a5a70` 的输出 aggregate 从 `x19` 写入三组各 16 字节：

```asm
0x1003a5cb8  stp x25, x26, [x19, #0x120]
0x1003a5cbc  stp x27, x28, [x19, #0x130]
0x1003a5cc0  stp x23, x22, [x19, #0x140]
```

输入端的对应数据流是：

```asm
0x1003a5ba0  ldp x25, x26, [x22, #0x120]
0x1003a5ba4  ldp x27, x28, [x22, #0x130]
0x1003a5ba8  ldp x23, x22, [x22, #0x140]
0x1003a5bdc  mov x0, x25; mov x1, x26; bl 0x1000c20e0
0x1003a5be8  mov x0, x27; mov x1, x28; bl 0x1000c20e0
0x1003a5bf4  mov x0, x23; mov x1, x22; bl 0x1000c20e0
```

**中文解释。** `0x1003a5a70` 先从输入 aggregate 的三个 16-byte slot 取值，对每组调用同一所有权 helper，再向输出 aggregate 相同偏移存储。它是 retain/copy 实现，不是首构造。

**排除结论（事实）。**

1. wrapper `0x1003a2fcc` 复制长度是 `0x150`：`0x1003a2ff0  mov w2,#0x150; 0x1003a2ff4 bl memcpy`。因此当前观察对象至少是 336 bytes，而非单独一个仅有 4 或 11 个字段的 field-descriptor 值布局。
2. `LayoutSignature` 虽正好有 4 字段，但当前三处是三个连续 **16-byte** 槽，且外层还至少覆盖到 `+0x14f`；字段数与聚合整体尺寸均不匹配。不能把任一槽直接命名为 LayoutSignature。
3. `AttributedSignature` 有 11 个有语义字段；从 descriptor 能证实其字段名，却**没有**证据将 `0x1003a5a70` 的 aggregate metadata/witness 指向 `0x1009db730`。不能因为字段名中带 Signature 就将三个槽命名为它。
4. `Snapshot`、`ReaderPageRangeMemoryCache`、`ReaderPaginationJobs` 字段数分别为 6、5、2，同样没有从 `0x1003a5a70` / `0x1003a2fcc` 到它们的 metadata 或 method descriptor 边。

**所以三签名 aggregate 的 nominal type：未证实。** 本轮把候选清单和字段结构闭合了，但没有得到 aggregate metadata、value-witness 或构造函数映射；严禁把上述类型名写回三个槽。

### 3. 首构造与安装 caller：已验证到哪里、断在哪里

`0x1003a2fcc` 的完整关键骨架：

```asm
0x1003a2fe0  mov x19, x1
0x1003a2fe4  mov x21, x0
0x1003a2fe8  mov x0, sp
0x1003a2fec  mov x1, x20
0x1003a2ff0  mov w2, #0x150
0x1003a2ff4  bl memcpy
0x1003a2ff8  mov x20, sp
0x1003a2ffc  mov x0, x21
0x1003a3000  mov x1, x19
0x1003a3004  bl 0x1003a207c
```

`0x1003a207c` 确实使用栈上 `x20` 指向的 `0x150`-byte 副本：

```asm
0x1003a20a4  mov x21, x20
0x1003a20ac  ldrb w2, [x20, #0xf0]
0x1003a20b8  bl 0x100976964
0x1003a20bc  bl 0x1003a5904
```

**解释。** wrapper 明确把传入 aggregate 拷至当前栈帧，并由 ABI 下的 `x20=sp` 让安装函数读取；它不是 producer。`0x1003a207c` 是该栈副本的消费/安装路径，但这一点不能反推出其 Swift 源级方法名或 Coordinator 类型。

**全量 direct branch 负证据。** 在 `/tmp/txtr/full.asm` 中检索 `bl/b 0x1003a2fcc` 无命中；检索 `bl/b 0x1003a5a70` 只有 `0x1003a5cfc  b 0x1003a5a70`（函数内跳回）；检索 `0x1003a207c` 的唯一普通 direct BL 是上面的 `0x1003a3004`。这排除**普通静态直接分支**上游，不排除 closure、witness、replaceable-function 或 `blr` 间接调用。

**首条非复制 store、String 拼接/常量、aggregate constructor：未证实。** 当前没有一条可复核指令把字符串/哈希/插值结果第一次写到 `+0x120/+0x130/+0x140`。

## 二、ReaderPaginationJobs → async 续体：已展开的控制流与真分页负证据

### 1. `0x1000f6018`：descriptor-relative 的间接尾跳

```asm
0x1000f6038  adrp x23, 0x10097d000
0x1000f603c  add  x23, x23, #0x348
0x1000f6040  ldr  w0, [x23,#4]
0x1000f6044  bl   swift_task_alloc
0x1000f6058  stp  x22, x9, [x0]
0x1000f605c  ldrsw x9, [x23]
0x1000f6060  add  x3, x9, x23
0x1000f6084  br   x3
```

原始 descriptor 字节可复算：`0x10097d348 = e0 fd 76 ff 20 00 00 00 c8 8c 77 ff 20 00 00 00`；`[+8]` 小端有符号值 `0xff778cc8` 加 `0x10097d350` 得 `0x1000f6018`。而本函数读取的 `[0x10097d348]` 相对值解得 `0x1000ed128`，故 `br x3` 的动态目标是 `0x1000ed128`（由 descriptor 决定），不是静态 `bl`。

**解释。** 该入口建立 task storage，保存 continuation/context，再尾跳到 descriptor 内的相对函数地址。它是 Swift async 桥接/状态机前段；尚未看到真分页调用。

### 2. `0x1000f5f44 → 0x1000dff50`：进入 task switch，不是 `TextPaginator` direct call

`0x1000f5f44` 前段出现 UUID metadata 与 task allocation，随后尾跳：

```asm
0x1000f5f6c  bl Foundation.UUID...VMa
...
0x1000f5fa4  bl swift_task_alloc
...
0x1000f5ff0  b 0x1000dff50
```

在 `0x1000dff50` 路径：

```asm
0x1000dffe8  b swift_task_switch
0x1000e00a8  blr x8
0x1000e00cc  blr x8
0x1000e0168  br x0
```

**解释。** 这闭合为 Swift concurrency 的 state transition 与动态函数调用；`blr x8` / `br x0` 的动态 target 本轮未恢复，不能声称该路径已执行 `TextPaginator`。

### 3. `0x1000e2158`：generation / UUID continuation 已取到，但最终仍是间接异步调度

入口保存上下文、取得 executor、进入任务切换：

```asm
0x1000e2170  stp x3, x4, [x22,#0x160]
0x1000e2188  str x0, [x22,#0x170]
0x1000e2198  str x0, [x22,#0x178]
0x1000e21c0  bl unownedExecutor...cevgTj
0x1000e21cc  stp x0, x1, [x22,#0x188]
0x1000e21ec  b swift_task_switch
```

其 resume 区 `0x1000e2270` 以后有明文 inline String 值：

```asm
0x1000e2290  mov w8,#0x6170
0x1000e2294  movk w8,#0x6567,lsl #16       ; little-endian "page"
...
0x1000e22b0..0x1000e22cc                  ; little-endian "generation"
0x1000e22ec  bl Foundation.UUID...VMa
0x1000e2308  bl swift_task_alloc
0x1000e2310  ldr x8,[x19,#0x10]
0x1000e231c  blr x8
0x1000e2328  bl Foundation.UUID.uuidString...vg
0x1000e2334  ldr x8,[x19,#8]
0x1000e2340  blr x8
0x1000e23e4  b swift_task_switch
0x1000e2410  br x0
```

**事实性解释。** 此 async state machine 制作包含键名 `page`、`generation` 以及 UUID string 的数据；它还读写 context 的 `+0x1b0/+0x1b8/+0x1c0` 区域，并再度 `swift_task_switch`。这些字节证实键名与 UUID 操作，不足以证明该 key 属于 TXT 页缓存、也不足以证明 generation 的业务语义。

### 4. jobs → 真分页的结论边界

真分页核心仍定义为 `0x100245ddc`（其两处可见直接 caller 在下一节）。在本轮完整展开的 `0x1000f6018`、其 descriptor target 机制、`0x1000f5f44→0x1000dff50`、`0x1000e2158` 及可见 resume 段内，**没有**：

```text
bl 0x100245ddc
bl 0x1002236a0
bl 0x10035e508
```

**结论：`ReaderPaginationJobs → 0x100245ddc` 未证实。** 已证的是 task descriptor/async 路径、UUID 和 `page/generation` 字符串；需要把 `blr x8`、`br x0` 及 task-switch continuation 的 runtime 目标继续恢复，才有资格连接到真分页。

## 三、真分页 caller：唯一直接边、触发门与归属限制

### 1. 唯一直接调用点及一致 ABI

`full.asm` 对 `bl 0x100245ddc` 仅有两处：

```asm
; caller A（所在函数入口 0x100223398）
0x10022368c  ldur x0,[x29,#-0x90]
0x100223690  mov  x1,x22
0x100223694  mov  x2,x23
0x100223698  mov  x3,x20
0x10022369c  mov  w4,#0x40
0x1002236a0  bl   0x100245ddc
0x1002236a4  mov  x19,x0
0x1002236a8  mov  x26,x1
0x1002236ac  stur x2,[x29,#-0x98]

; caller B（调用点 0x10035e508，位于较大函数的 basic block）
0x10035e4e4  mov x0,x28
0x10035e4e8  mov x1,x23
0x10035e4f0  bl  0x100974948              ; Foundation String bridge helper
0x10035e4f4  mov x20,x0
0x10035e4f8  mov x1,x24
0x10035e4fc  mov x2,x19
0x10035e500  mov x3,x23
0x10035e504  mov w4,#0x40
0x10035e508  bl  0x100245ddc
0x10035e510  stur x0,[x8,#-0x100]
0x10035e514  mov x25,x1
0x10035e51c  stur x2,[x8,#-0x100]
```

**解释。** 两 caller 都以 `x0,x1,x2,x3,w4=0x40` 调用，并消费至少 `x0,x1,x2` 三个返回 machine-word。B 的 `x0` 在 call 前经 Foundation bridge helper 得到，但这只能证明 B 做了 bridge；不能给 `x1..x3` 或返回分量取源级名字。

### 2. A 的到达条件是可见事实，业务命名仍未证实

```asm
0x1002235d8  cmp x21,#1
0x1002235dc  b.lt 0x1002238bc
0x1002235e8  cmp x8,x9
0x1002235ec  b.hs 0x1002238bc
0x1002235f0  bl 0x1009750d4
0x1002235f4  tbnz w0,#0,0x1002238bc
...
0x100223668  cmp x22,x0
0x10022366c  b.eq 0x1002238c4
0x100223670  cmp x23,#1
0x100223674  b.lt 0x1002238c4
```

**解释。** 这是进入 `0x1002236a0` 前的严格门控：低于/越界/bit0 标志/相等或范围比较会跳走。变量的 Swift 语义（页号、长度、取消、cache hit/miss 等）没有 metadata/符号闭合，均**未命名**。

B 则在 call 后以动态 witness/closure 函数消费三分量：

```asm
0x10035e520  bl 0x1009769b8
0x10035e528  ldur x8,[x8,#-0x100]
0x10035e52c  ldr x8,[x8,#0x10]
0x10035e530..0x10035e544  取 x0,x1,x2
0x10035e548  blr x8
```

这证明返回值继续参与后续操作，**不**证明后续操作是写 cache、刷新 UI 或提交页范围。

### 3. caller 的 TXT/jobs/cache owner：未证实

虽然 `meta_all.json` 已给出 `TextPaginator`、`ReaderPageRangeMemoryCache`、`ReaderPaginationJobs` descriptor/字段，现有代码没有任何 `0x100223398` 或 `0x10035e508` 到这些 nominal descriptor 的 method descriptor 映射，也没有 jobs task 到上述两 caller 的 direct edge。

**结论。** `0x1002236a0` 与 `0x10035e508` 是 `0x100245ddc` 的两处直接 caller（这是闭合事实）；谁在何时触发它、其函数属于哪个 Swift nominal type、是否由 ReaderPaginationJobs 投递，均为**未证实**。

## 四、UIPageViewController 归属收紧、安装点上游与待验证项

### 1. `0x10041c598`：EPUBPagingController 相关的 SwiftUI representable 路径（已证实）

函数从 `0x10041c4a4` 开始。它先两次使用 `str.EPUBPagingController`：

```asm
0x10041c4e8  adrp x1,str.EPUBPagingController
0x10041c4ec  add  x1,x1,#0x450
...
0x10041c588  adrp x2,str.EPUBPagingController
0x10041c58c  add  x2,x2,#0x458
0x10041c590  mov x0,x23
0x10041c594  bl  0x100029a38
```

随后分配并初始化 `UIPageViewController`：

```asm
0x10041c598  adrp x8,0x100b66000
0x10041c59c  ldr  x0,[x8,#0x100]        ; classref=UIPageViewController
0x10041c5a0  bl   objc_allocWithZone
...
0x10041c5f8  ldr x1,[x8,#0xd08]
0x10041c600  mov x0,x21
0x10041c604  mov x2,x20
0x10041c608  mov x3,#0
0x10041c60c  mov x4,x23
0x10041c610  bl  objc_msgSend
```

更强的 representable/coordinator 证据在其后：

```asm
0x10041c6cc  bl SwiftUI.UIViewControllerRepresentableContext.coordinator...vg
0x10041c6d8  bl 0x10041be6c
...
0x10041c7c0  bl SwiftUI.UIViewControllerRepresentableContext.coordinator...vg
```

**结论（事实）。** 这是带 `EPUBPagingController` 文本上下文的 SwiftUI `UIViewControllerRepresentable` coordinator 路径，且在该路径中构造 `UIPageViewController`。因此它是 **EPUB 关联 pager**，不是 TXT pager 的正证据。

`x3=0` 仅是发送给 ObjC init 消息的第三个实参位；虽然与已知 page-curl transition enum 的零值相容，但 selector 的文字本轮未从 selref 解出，故“transitionStyle=0”在这里仍应标作**未证实**，不能仅凭寄存器位置命名。

### 2. `0x1000eec50`：同一 EPUB 控制器构造簇的条件分支（已证实）

其到达前分支已经重复使用相同常量与对象搭建：

```asm
0x1000eeb3c  adrp x1,str.EPUBPagingController
0x1000eeb40  add  x1,x1,#0x450
...
0x1000eebdc  adrp x2,str.EPUBPagingController
0x1000eebe0  add  x2,x2,#0x458
...
0x1000eec48  b 0x1000eec50
```

`0x1000eec50` 本身为 UIPageViewController 分配/初始化，然后原子式替换保存槽：

```asm
0x1000eec50  adrp x8,0x100b66000
0x1000eec54  ldr  x0,[x8,#0x100]        ; UIPageViewController classref
0x1000eec58  bl   objc_allocWithZone
0x1000eec60  ldr  x1,[x8,#0xd08]
0x1000eec64  mov  x2,x22
0x1000eec68  mov  x3,#0
0x1000eec6c  mov  x4,x19
0x1000eec70  bl   objc_msgSend
0x1000eec7c  ldr x8,[x24,x25]
0x1000eec80  str x22,[x24,x25]
0x1000eec84  bl  objc_release_x8
```

**结论（事实）。** `0x1000eec50` 是同一个 `EPUBPagingController` 常量簇内部、带条件准备路径的 UIPageViewController 构造/替换点。它不再应写成“owner 未知且无 EPUB 归属”；其**精确 Swift nominal type 名称**仍未由 method descriptor 字符串闭合，但 EPUB 相关 UI 路径已经闭合。它也没有 TXT types/`TextPaginator` 关联边，故不能作 TXT 分页 UI 宿主证据。

### 3. `0x1003a207c` 安装点的上游

* **已证实一层**：`0x1003a3004  bl 0x1003a207c`，且 `0x1003a2fcc` 在此 call 前实施 `memcpy(...,0x150)`，详见第一节。
* **未证实上游类型**：检索未发现 `0x1003a2fcc` 普通 direct `bl/b` caller；没有 method descriptor 将 `0x1003a207c` 或其 wrapper 归到 `UIViewControllerRepresentable.Coordinator.update`。因此“这是 Coordinator update 入口”是**未证实**，不能落为结论。

### 4. 待验证项和下一步建议

1. **三签名首构造**：以 `0x1003a5a70` 的输入 aggregate 地址为锚，恢复其间接 caller（closure invoke、witness table、replaceable function）并找第一条非-copy `stp` 到 `+0x120/+0x130/+0x140`；必须同时拿到 aggregate metadata/field projection，才可命名类型。
2. **jobs→真分页**：解 `0x10097d348` 指向的 `0x1000ed128`，并解析 `0x1000dff50` / `0x1000e2158` 的 `blr x8`、`br x0` 所取 function pointer；重点追 `swift_task_switch` continuation descriptor，不能凭 `page/generation` 字符串推断 TXT cache。
3. **真分页触发方**：为 `0x100223398` 和包含 `0x10035e508` 的大函数恢复函数边界、入口及 Swift async descriptor；再做 implementation-address→nominal-type 的 method descriptor 映射。
4. **Pager 精确 type/selector**：解析 `0x100b64000+0xd08` selector ref 和 Swift method records，取得该 representable 的 Swift nominal type；现阶段只可写“EPUBPagingController 关联 representable 路径”。
