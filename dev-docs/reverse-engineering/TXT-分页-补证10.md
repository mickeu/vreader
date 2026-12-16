# TXT 分页补证 10：签名 producer 负证据、Jobs 异步入口展开与 Pager owner 边界

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base=`0x100000000`；fileoff=`vaddr-0x100000000`）。  
**结论先行**：本轮没有把 `ReaderPaginationJobs` 的 task 描述符入口接到 `TextPaginator` 真分页函数；但首次展开后可将其三条首级 target 明确归入一组带 `EPUBPagingController` 常量的 Swift async 路径，且这一路径可见 UUID、`NativeSet`、executor、continuation/task-switch 操作。二进制中仍只有两条直接 `bl 0x100245ddc`，故 jobs→真分页不能闭合。三签名也仍只闭合到复制/安装，未取得第一条 producer store。两个 UIKit pager 分配点的精确 Swift nominal owner 都未证实；`0x10041c598` 有 EPUB 关联文本，`0x1000eec50` 没有 TXT 类型闭环。

## 一、三签名首次构造：搜索结果与负证据

### 1. `0x1003a5a70` 仍只能定性为 aggregate copy

**事实（指令/字节）。**

```asm
0x1003a5a94  aa1403f6  mov x22,x20
...
0x1003a5ba0  59...     ldp x25,x26,[x22,#0x120]
0x1003a5ba4  5b...     ldp x27,x28,[x22,#0x130]
0x1003a5ba8  57...     ldp x23,x22,[x22,#0x140]
...
0x1003a5bdc            mov x0,x25; mov x1,x26; bl 0x1000c20e0
0x1003a5be8            mov x0,x27; mov x1,x28; bl 0x1000c20e0
0x1003a5bf4            mov x0,x23; mov x1,x22; bl 0x1000c20e0
...
0x1003a5cb8            stp x25,x26,[x19,#0x120]
0x1003a5cbc            stp x27,x28,[x19,#0x130]
0x1003a5cc0            stp x23,x22,[x19,#0x140]
0x1003a5cfc  5dffff17  b 0x1003a5a70
```

**解释。** 输入基址由 `x20→x22` 保存；三对 16-byte Swift 值从输入的 `+0x120/+0x130/+0x140` 读取，经过同一所有权 helper，再写入结果基址（此前已证 `x8→x19`）的同偏移。这是 copy/retain-then-store 数据流，**不是**字符串拼接、插值、哈希计算或第一次构造。

### 2. direct caller 链：本轮全量文本检索仍为负

**搜索范围与结果（事实）。** 对 `/tmp/txtr/full.asm` 中所有直接分支文本检索：

```text
目标 0x1003a5a70：唯一命中
0x1003a5cfc  b 0x1003a5a70

目标 0x1003a2fcc：无 “bl/b 0x1003a2fcc” 命中
目标 0x1003a207c：
0x1003a3004  bl 0x1003a207c
```

`0x1003a5cfc` 是该函数自己的无条件尾入口，不是外层 producer。`0x1003a5a70` 在这份反汇编中没有可直接复核的普通 `bl` caller；Swift 可能经函数表、witness、closure 或间接分支到达，但这些机制未在本轮完成反解，不能把“未见 direct BL”误写成“没有 caller”。

**未证实。** `x20` 的命名来源、三个 slot 的**首条非复制** `stp`、其前的 String append/interpolation/Hasher、固定文本及编码，均未取得指令级证据。本轮没有发现可替代这些证据的字符串交叉引用或直接写入链。

### 3. 安装函数的 wrapper 再向上：只闭合一层

```asm
0x1003a2fcc  ...
0x1003a2fe8  mov x0,sp
0x1003a2fec  mov x1,x20
0x1003a2ff0  mov w2,#0x150
0x1003a2ff4  bl memcpy
0x1003a2ffc  mov x0,x21
0x1003a3000  mov x1,x19
0x1003a3004  bl 0x1003a207c
```

**解释。** `0x1003a2fcc` 先复制 `0x150` bytes 到栈，再调用安装函数 `0x1003a207c`；这确认它是安装 wrapper。向上的 direct `bl/b 0x1003a2fcc` 在 `full.asm` 无命中，因而 wrapper 再上一级**未证实**。邻近 `0x1003a301c` 是独立的 ObjC alloc/init 小函数（`0x1003a3030 bl 0x1003a2f64; 0x1003a3034 bl objc_allocWithZone`），没有调用 `0x1003a2fcc`，不能串接。

## 二、ReaderPaginationJobs → async target：展开结果与未闭合边界

### 1. descriptor 首级 target 的入口性质

第 9 轮已从 `0x10097d370/378` 的相对字解得 `0x1000f6018`、`0x1000f5f44`、`0x1000e2158`。本轮将三点展开：

```asm
; 0x1000f6018
0x1000f6034  ldp x21,x20,[x20,#0x10]
0x1000f6038  adrp x23,0x10097d000
0x1000f603c  add  x23,x23,#0x348
0x1000f6040  ldr w0,[x23,#4]
0x1000f6044  bl swift_task_alloc
0x1000f6058  stp x22,x9,[x0]
0x1000f605c  ldrsw x9,[x23]
0x1000f6060  add x3,x9,x23
0x1000f6084  br x3

; 0x1000f5f44
0x1000f5f6c  bl Foundation.UUID...VMa
0x1000f5f90  ldp x21,x23,[x20,#0x10]
0x1000f5f94  ldr x24,[x20,#0x20]
0x1000f5fa4  bl swift_task_alloc
0x1000f5fb8  stp x22,x9,[x0]
0x1000f5ff0  b 0x1000dff50

; 0x1000e2158
0x1000e2170  stp x3,x4,[x22,#0x160]
0x1000e2188  str x0,[x22,#0x170]
0x1000e2198  str x0,[x22,#0x178]
0x1000e21c0  bl unownedExecutor...cevgTj
0x1000e21cc  stp x0,x1,[x22,#0x188]
0x1000e21ec  b swift_task_switch
```

**解释。** `0x1000f6018` 建 task storage 后按描述符内 signed-relative offset 间接尾跳；`0x1000f5f44` 显式触及 `Foundation.UUID`，保留 capture 后尾跳至 `0x1000dff50`；`0x1000e2158` 保存上下文、取 unowned executor 后进入 `swift_task_switch`。它们都是 Swift concurrency/control-flow 入口，而不是已见 `TextPaginator` direct call。

### 2. EPUB 关联已证实，但不能误称 TXT jobs

```asm
0x1000f6038  adrp x23,0x10097d000
0x1000f603c  add  x23,x23,#0x348

0x1000f5f9c  adrp x8,0x10097d000
0x1000f5fa0  ldr w0,[x8,#0x33c]
```

r2 对该区的符号注释为 `str.EPUBPagingController`；此外 `0x1000e2158` 的 continuation path 在 `0x1000e2308` 分配 task 后以 `ldr x8,[x19,#0x10] ; blr x8` 调用泛型/间接函数，不能静态还原其目标。

**严格解释。** 三个 descriptor-first-level target 落在含 EPUBPagingController 常量的异步代码簇，且至少一个簇包含 UUID/executor/task switch；这为“任务描述符指向 async 实现”提供了新证据。它**不**证明这些 descriptor 就是 `ReaderPaginationJobs` 的方法，也不证明它们执行 TXT 分页。

### 3. jobs → 真分页仍未闭合

**检索事实。** 在本轮展开的 `0x1000f6018`、`0x1000f5f44→0x1000dff50`、`0x1000e2158` 及其可见 continuation 段中，没有 `bl 0x100245ddc`、`bl 0x1002236a0`、`bl 0x10035e508`。`0x1000e2158` 的关键后继是 `swift_task_switch` 或 `blr x8` / `br x0` 间接转移，尚未做运行时目标恢复。

**结论。** `ReaderPaginationJobs → TextPaginator` 为**未证实**。当前证据只允许说：task descriptor 相对指针能进入一组 Swift async 状态机入口；不能说 jobs 已调用真分页，也不能推出并发数、UUID 去重策略或 cache miss 行为。

## 三、真分页两 caller：统一 ABI、返回值消费与触发边界

### 1. 二进制唯一直接调用点与统一 ABI

`full.asm` 对 `bl 0x100245ddc` 全量检索仅有：

```asm
0x1002236a0  bl 0x100245ddc
0x10035e508  bl 0x100245ddc
```

两点参数准备完全一致的寄存器形态：

```asm
; caller A
0x10022368c  ldur x0,[x29,#-0x90]
0x100223690  mov x1,x22
0x100223694  mov x2,x23
0x100223698  mov x3,x20
0x10022369c  mov w4,#0x40
0x1002236a0  bl 0x100245ddc
0x1002236a4  mov x19,x0
0x1002236a8  mov x26,x1
0x1002236ac  stur x2,[x29,#-0x98]

; caller B
0x10035e4e4  mov x0,x28
0x10035e4e8  mov x1,x23
0x10035e4f0  bl Foundation...bridgeToObjectiveC...NSString
0x10035e4f4  mov x20,x0
0x10035e4f8  mov x1,x24
0x10035e4fc  mov x2,x19
0x10035e500  mov x3,x23
0x10035e504  mov w4,#0x40
0x10035e508  bl 0x100245ddc
0x10035e510  stur x0,[x8,#-0x100]
0x10035e514  mov x25,x1
0x10035e51c  stur x2,[x8,#-0x100]
```

**解释。** 可严谨确认调用 ABI 为 `x0,x1,x2,x3,w4=0x40`；返回至少为三个 machine-word/寄存器分量 `x0,x1,x2`，而非只用一个对象结果。A 将三者分别送 `x19/x26/stack[-0x98]`；B 将 `x0/x2` 保存到局部槽，将 `x1→x25`。B 在调用前明确桥接为 Objective-C `NSString`，但仅凭该桥接不足以给 `x1..x3` 或返回三元组命名。

### 2. A 的触发门与 B 的后续使用

A 之前的已见门：

```asm
0x1002235d8  cmp x21,#1
0x1002235dc  b.lt 0x1002238bc
0x1002235e8  cmp x8,x9
0x1002235ec  b.hs 0x1002238bc
0x1002235f0  bl 0x1009750d4
0x1002235f4  tbnz w0,#0,0x1002238bc
0x100223668  cmp x22,x0
0x10022366c  b.eq 0x1002238c4
0x100223670  cmp x23,#1
0x100223674  b.lt 0x1002238c4
```

**解释。** 只有上述比较和 helper 返回 bit0 未置时，路径才到 `0x1002236a0`。这些条件的 Swift 源级语义（页号、长度、取消、cache hit/miss 等）没有 nominal type 或符号闭合，故一律**未命名**。

B 在拿到三分量后先构造/调用后续间接操作：

```asm
0x10035e528  ldur x8,[x8,#-0x100]
0x10035e548  blr x8
0x10035e580  ldr x8,[x8,#0x30]
0x10035e58c  blr x8
0x10035e590  cmp w0,#1
```

这证明返回值不是死值，随后参与对象/泛型上下文的调用与分支；但 `blr` 的具体动态 target 未恢复，不能将它命名成缓存写回、UI 刷新或页范围提交。

### 3. caller 的 owner / jobs/cache 归属

`meta_all.json` 的 nominal metadata 事实：

```text
TextPaginator                 desc 0x1009d98d4
ReaderPageRangeMemoryCache    desc 0x1009d9910, fields: lock,diskLock,cache,keys,generations
ReaderPaginationJobs          desc 0x1009d9990, fields: $defaultActor,jobs
```

在两个 caller 的已展开局部和 direct-call 检索中，未得到“实现地址→上述 nominal descriptor”的 method descriptor 映射，也没有从 `0x1002236a0/0x10035e508` 到 `ReaderPaginationJobs` 或 `ReaderPageRangeMemoryCache` 的 direct edge。

**结论。** 两 caller 是真分页核心 `0x100245ddc` 的唯一直接 caller；其函数所属 Swift 类型、其触发源是否为 TXT UI、是否由 jobs 投递、是否查询/写入 memory cache，均**未证实**。

## 四、Pager owner 与结论边界、待验证项

### 1. `0x10041c598`：可证明 EPUB 关联，不可证明精确 owner 或 TXT 宿主

```asm
0x10041c588  adrp x2,0x10097d000
0x10041c58c  add  x2,x2,#0x458     ; r2: str.EPUBPagingController
0x10041c594  bl 0x100029a38
0x10041c598  adrp x8,0x100b66000
0x10041c59c  ldr x0,[x8,#0x100]    ; 已解 classref=UIPageViewController
0x10041c5a0  bl objc_allocWithZone
...
0x10041c600  mov x0,x21
0x10041c604  mov x2,x20
0x10041c608  mov x3,#0
0x10041c60c  mov x4,x23
0x10041c610  bl objc_msgSend
```

**解释。** 此函数上下文读取 EPUBPagingController 文本并实例化 `UIPageViewController`。`x3=0` 是传给 init 消息的一个零参数位；`x2`/`x4` 是运行时值，不能据此确认 transition style、delegate 或具体 reader 类型。尚无 Swift method descriptor 把实现范围正式挂到 `EPUBPagingController`，故精确 owner **未证实**；更不能称为 TXT 宿主。

### 2. `0x1000eec50`：同样分配 UIKit pager，但没有 TXT 归属证据

```asm
0x1000eec50  adrp x8,0x100b66000
0x1000eec54  ldr x0,[x8,#0x100]    ; 同一 UIPageViewController classref
0x1000eec58  bl objc_allocWithZone
0x1000eec60  ldr x1,[x8,#0xd08]
0x1000eec64  mov x2,x22
0x1000eec68  mov x3,#0
0x1000eec6c  mov x4,x19
0x1000eec70  bl objc_msgSend
0x1000eec7c  ldr x8,[x24,x25]
0x1000eec80  str x22,[x24,x25]
```

**解释。** 该点同样 alloc/init UIKit pager，随后将结果写入 `[x24+x25]` 替换旧引用。其前面可以看到 NSDictionary bridge，后面还有数组 bridge 和多条 ObjC 消息，但没有 `PreparedTXTReader`、`TextPaginator`、`ReaderPaginationJobs` 或 TXT nominal metadata 到该实现的闭合边。因此 owner 精确类型和是否 TXT 宿主均**未证实**。

### 3. 待验证项与下一步建议

1. 对 `0x1000f6018` 的 `br x3`（描述符相对 target）、`0x1000e2158` 的 `swift_task_switch` continuation 及 `blr x8/br x0` 做 descriptor/context 解码或动态 trace；这是 jobs→真实执行体唯一未跨越的边。
2. 解析 Swift function/method descriptor、replaceable-function record、closure invoke 表，反向取得 `0x1002236a0`、`0x10035e508` 和两个 pager alloc 点的 nominal owner；只有取得实现→类型映射后才能判断 TXT/EPUB 归属。
3. 对含 `+0x120/+0x130/+0x140` 的所有 aggregate producer 做机器码级 store/xref 扫描，目标必须是第一条非 load/copy `stp`，并向前跟踪 String/Hasher 输入；未找到前保持“三签名内容未证实”。
4. 对 `0x1003a2fcc` 的间接函数表/closure 引用做数据段扫描；当前 direct branch 负证据只排除了普通静态 `bl/b` caller，不能排除间接调用。
