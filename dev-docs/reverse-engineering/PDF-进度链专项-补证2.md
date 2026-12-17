# PDF 进度链专项 补证 2（第 130b 轮）

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base=`0x100000000`，`fileoff = VA - 0x100000000`）。以下地址均为 VA。全文只把能被指令、元数据描述符或地址材料直接核对的内容写作已闭合；动态闭包/未解析指针处明确标注未证实并给断点。

## 已闭合（带证据）

### 1. `EbookReaderView._saveTask` 的字段身份、运行时偏移与存储形态

**1.1 字段表身份：第 27 项 `_saveTask`（0-based）**

- 元数据访问器 `0x1000a1a40` 载入描述符 `0x1009d7d74`（类型名 `EbookReaderView`）。
- 字段描述符 `0x100aa3018` 头部原字节：

```text
0x100aa3018: ea 81 f4 ff 00 00 00 00 00 00 0c 00 46 00 00 00
```

其中 `+0x0a = 0x000c`（FieldRecord 宽 12 字节），`+0x0c = 0x0046` = 70 条字段记录，证实是本类型的 70 项声明字段表。

- 逐项解析（record 地址 = `fd + 0x10 + i*12`，name 相对指针位于 record+8）：

```text
#26 record 0x100aa3160 → "_hasRenderedEPUBPage"
#27 record 0x100aa316c → "_saveTask"
#28 record 0x100aa3178 → "_showSettings"
```

即 `_saveTask` 确为 `EbookReaderView` 的第 27 个反射声明字段。

**1.2 运行时字段偏移由 metadata 的 field-offset vector 求出：`_saveTask` 的 metadata 槽是 `[meta, #0x7c]`**

代码 `0x10002d878` 调用 `0x1000a1a40` 后把返回值留在 `x28`：

```asm
0x10002d878  bl   0x1000a1a40
0x10002d87c  mov  x28, x0
...
0x10002de04  ldrsw x21, [x28, #0x7c]   ; 取第 27 字段运行时偏移
0x10002de38  str  q0, [x26, x21]       ; 把 16 字节 State 存储写到 view偏移+该字段偏移
```

计算规则：结构体元数据地址点之后 `+0x10` 起为 4 字节/项的字段偏移向量，索引 `i` 的读取槽为 `0x10 + 4*i`。`0x7c = 0x10 + 4*27`，与字段描述符的第 27 项一致。旁证：同一 `ReadOnlyPDFView` 元数据访问器 `0x1000b66e8` 的代码中，`#7 nightMode`（第 7 项）的字节读取用 `ldrsw x8,[x25,#0x2c]`（`0x10+4*7=0x2c`）；`#8 onToggleControls` 用 `[x25,#0x30]`。因此偏移基址 `0x10` 与索引映射已由两处独立类型同时验证。

**1.3 `_saveTask` 的实际存储是 16 字节的 `SwiftUI.State` 容器，不是裸 Task 指针**

同一个字段偏移 `0x7c` 的多处使用都以 16 字节读写：

```asm
; 1) 取消点 A（0x100035ed4 内）
0x100036434  ldrsw x8, [x25, #0x7c]
0x100036438  add   x8, x24, x8
0x10003643c  ldp   x9, x28, [x8]        ; 16-byte State 拷贝
0x100036440  str   x9, [x19]
0x100036444  stp   x9, x28, [x19, #0xf0]
...
0x100036468  bl    0x1009740e4          ; SwiftUI.State.wrappedValue getter
0x10003646c  ldr   x20, [x19, #0x80]   ; 取出的 Optional<Task> 指针
0x100036470  cbz   x20, 0x1000364a0
0x100036494  bl    0x1009750bc          ; Task.cancel()
0x10003649c  bl    0x100977030          ; swift_release
```

```asm
; 2) 取消点 B（0x10004c180 内）
0x10004c424  ldrsw x8, [x21, #0x7c]
0x10004c428  ldr   q0, [x19, x8]        ; 16-byte State
0x10004c42c  stur  q0, [x29, #-0x80]
...
0x10004c43c  bl    0x1009740e4          ; State.wrappedValue getter
0x10004c444  cbz   x20, 0x10004c474
0x10004c468  bl    0x1009750bc          ; Task.cancel()
0x10004c470  bl    0x100977030          ; swift_release
```

符号表（imports）核对：`0x1009740e4 = $s7SwiftUI5StateV12wrappedValuexvg`（State.wrappedValue getter），`0x1009740f0 = $s7SwiftUI5StateV12wrappedValuexvs`（setter），`0x1009740d8 = $s7SwiftUI5StateV12wrappedValueACyxGx_tcfC`（State.init(wrappedValue:)），`0x1009750bc = $sScT6cancelyyF`（Task.cancel）。故字段内保存的是 SwiftUI `@State` 存储；读取后再取 `wrappedValue` 得可选 Task，随后调用 `Task.cancel()`。

### 2. `_saveTask` 的唯一写入点（含 Task 创建点与 `Task.cancel()` 调用点）

**2.1 初始化为 `State(wrappedValue: nil)` 的 store：`0x10002de38`（成员逐项初始化器 0x10002d5cc 内）**

```asm
0x10002de04  ldrsw x21, [x28, #0x7c]
0x10002de08  str   xzr, [x19, #0x6d0]     ; wrappedValue 输入槽清零（nil）
...
0x10002de1c  bl    0x1000260c8            ; 解析 State<Value> 的泛型元数据
0x10002de24  str   x0, [x19, #0x110]
0x10002de2c  add   x0, x19, #0x6d0
0x10002de30  bl    0x1009740d8            ; State.init(wrappedValue:)
0x10002de34  ldr   q0, [x27]              ; State 返回值（x27 = 初始化器栈临时 0x210 区）
0x10002de38  str   q0, [x26, x21]         ; 写 EbookReaderView 值 + 偏移(字段27)
```

`0x10002d5cc` 是包含 65 次 field-offset 读取与 60 余次 `State.init` 的成员初始化器；此处 `xzr` 被写入 wrappedValue 输入，即字段初始值为可选 nil。此点只有“初始 nil”语义，不是创建 Task 的 store。

**2.2 真正的非 nil 赋值：`0x100036590`（0x100035ed4 内，调用 State.wrappedValue setter），存的是新建 Task**

同一函数 `0x100035ed4` 先在第 27 字段里读出原 State、取消其中旧 Task，然后创建新 Task 并把结果写回同一 State：

```asm
; 取旧值（同 1.3 取消点 A）
0x100036434  ldrsw x8, [x25, #0x7c]
0x10003643c  ldp   x9, x28, [x8]
0x100036440  str   x9, [x19]
0x100036444  stp   x9, x28, [x19, #0xf0]   ; 旧 State 的 16 字节副本，x20←x19+0xf0

; 构造并启动新 Task
0x1000364a4  bl    0x10097508c              ; TaskPriority 相关
...
0x1000364e8  bl    0x10097505c              ; MainActor metadata
0x1000364f8  bl    0x100975050              ; MainActor.shared
...
0x10003653c  bl    0x100976ca0              ; swift_allocObject(闭包上下文)
0x100036544  stp   x20, x24, [x0, #0x10]
...
0x100036558  adrp  x3, 0x10097c000
0x10003655c  add   x3, x3, #0x810           ; x3 = 0x10097c810（async function pointer record）
0x100036560  mov   x0, #0
0x100036564  mov   x1, #0
0x100036568  mov   x2, x27
0x10003656c  mov   x4, x22                  ; 闭包上下文
0x100036570  bl    0x1000c8334              ; Task 构造封装，返回 Task 单字（Optional 包装）
0x100036580  str   x0, [x19, #0x80]
0x100036584  add   x0, x19, #0x80           ; newValue 地址
0x100036588  add   x20, x19, #0xf0          ; self = 上面从字段27复制的 State
0x10003658c  mov   x1, x25                  ; State<Value> 类型元数据
0x100036590  bl    0x1009740f0              ; SwiftUI.State.wrappedValue setter ⇒ 写 _saveTask
```

`0x1000c8334` 确实调用并发运行时入口 `swift_task_create`（stub `0x1009770cc`）：

```asm
0x1000c8528  stp   x9, x8, [x29, #-0xa8]
0x1000c8534  ldr   x8, [0x100b1d000 + 0x958]
0x1000c8538  adrp  x3, 0x10097d000
0x1000c853c  add   x3, x3, #0x378           ; x3 = 0x10097d378
0x1000c8540  sub   x1, x29, #0xa8
0x1000c8544  add   x2, x8, #0x8
0x1000c8548  mov   x0, x24
0x1000c854c  mov   x4, x27
0x1000c8550  bl    0x1009770cc              ; swift_task_create
```

并且在 `0x1000c84a4` 把调用方传入的 `x3 = 0x10097c810` 与上下文 `x19` 存入闭包上下文：`stp x23, x19, [x0, #0x10]`。async function pointer record 的解析：

```text
0x10097c810 首字 0x0ff739fdc（相对 s32）→ 0x1000b67ec
0x10097d378 首字 → 0x1000f6018
```

**2.3 新 Task 的异步工作体：入口 record `0x10097c810 → 0x1000b67ec → 0x10005b664`，末尾 `Task.isCancelled` 门控后调用 `0x100049a6c`**

- `0x1000b67ec` 是 async 前导：调用 `0x1000a1a40`（EbookReaderView 元数据访问器）、两次 `swift_task_alloc`（0x1009770c0）、把 `0x1000c63ac` 写成 continuation 恢复函数，然后 `b 0x10005b664`（主体）。
- 主体 `0x10005b664`（及其续体入口 `0x10005b71c / 0x10005b7a0 / 0x10005b83c`）实际使用：

```asm
0x10005b684  bl   0x100975a7c   ; ContinuousClock 元数据
0x10005b6a8  bl   0x10097505c   ; MainActor 元数据
0x10005b6c0  bl   0x100975050   ; MainActor.shared
0x10005b718  b    0x100977114   ; swift_task_switch（挂起/等待）
...
; 续体 0x10005b83c：
0x10005b854  bl   0x100977030   ; swift_release
0x10005b858  bl   0x1009750d4   ; $sScTss5NeverORszABRs_rlE11isCancelledSbvgZ（Task.isCancelled）
0x10005b85c  tbnz w0, #0, 0x10005b868   ; 已取消则跳过保存动作
0x10005b860  ldr  x20, [x22, #0x10]
0x10005b864  bl   0x100049a6c   ; 未取消才执行
```

- `0x100049a6c`（219 指令，含 6 次类型解析/4 次 State getter/1 次 State setter，并调用 `0x100030164`）。它执行到：

```asm
0x100049d84  ldrb  w8, [x19, #0x8]
0x100049d8c  tbnz  w8, #0x0, 0x100049d98
0x100049d90  mov   x20, x24
0x100049d94  bl    0x100030164
```

即异步体的实际业务动作最终落到格式分派函数 `0x100030164`（见下节）。因此可以闭合的最小链条：

```text
_saveTask = State(wrappedValue: nil)          // 0x10002de38 初始化
_saveTask = Task { await ...; if !cancelled { 0x100049a6c(...) } }   // 0x100036590 赋值，Task 由 0x1000c8334/swift_task_create 创建（record 0x10097c810→0x1000b67ec→0x10005b664）
_saveTask.wrappedValue?.cancel()               // 0x100036494 与 0x10004c468 两处
```

`await` 的证据在异步体内部：`0x10005b718 b 0x100977114`（swift_task_switch）与恢复函数 `0x10005b83c`/`0x10005b7a0` 的存在证明该 Task 至少有一次挂起等待；由于主体只加载了 `ContinuousClock` 与 `MainActor`，且没有调用任何业务 API 就进入 `swift_task_switch`，可推断为定时/防抖等待（推断依据见下，未证实具体毫秒数）。对 `_saveTask` 字段本身的外层 `await`（即别处 `await saveTask.value`）未找到导入符号或调用点。

### 3. 格式分派进度函数 `0x100030164` 与 `0x10002fe8c` 的真实身份（修正旧称）

**3.1 `0x10002fe8c` 是「按 Book.format 分派返回页数」的访问器，不是进度函数**

```asm
0x10002fe8c: ...
0x10002fea4  mov  x0, #0
0x10002fea8  bl   0x1001bf3b0        ; Book 元数据访问器（描述符 0x1009d8f2c，类型名 Book）
0x10002feac  ldrsw x8, [x0, #0x5c]   ; 0x10 + 4*19 = Book 第19字段 format
0x10002feb0  ldrb  w8, [x20, x8]     ; 读 Book.format tag
0x10002feb4  cmp   w8, #2 ... 0..5 六路分支，构造 "TXT"/"EPUB"/"MOBI"/"PDF"/"AZW3"（小字符串立即数 0xE3..0xE4 高字节 + ASCII）
...
0x10002ff44  mov  x1, x19            ; 格式名字符串
0x10002ff48  mov  w2, #0x4450; movk w2,#0x46,lsl#16   ; "PDF"
0x10002ff58  bl   0x100975ea8        ; _stringCompareWithSmolCheck / String 比较
0x10002ff68  tbz  w21, #0, 0x10002ffa8   ; 不是 PDF → 走 _publication 分支
; PDF 分支：
0x10002ff70  bl   0x1000a1a40        ; EbookReaderView metadata
0x10002ff74  ldrsw x8, [x0, #0x6c]   ; 0x10+4*23 → 第23字段 _pageCount
0x10002ff78  ldr  q0, [x20, x8]      ; 读 State<_pageCount>
0x10002ff80..9c 解析 State<Int?> 元数据 → State.wrappedValue getter
0x10002ffa0  ldur x0, [x29, #-0xc0]
0x10002ffa4  b    0x10003014c         ; ret x0（页数）
; 非 PDF 分支：0x10002ffa8 起读 EbookReaderView 第11字段 _publication（偏移槽 0x3c），再取 State.wrappedValue
```

**结论：** `0x10002fe8c` 的返回整数 = 页数（PDF 分支直接取 `_pageCount` State 的 wrappedValue；非 PDF 分支取自 `_publication`）；调用它 3 次的 `0x100030164` 才是格式分派的进度函数。

**3.2 `0x100030164` 返回 `Double` 进度并按格式分派（调用 `0x10002fe8c`）**

```asm
0x100030180  mov  x19, x20           ; 参数：x20 = EbookReaderView 值指针
0x100030184  bl   0x10002fe8c        ; 取总数，x0=count
0x10003018c  cmp  x0, #0x1
0x100030190  b.lt 0x100030568        ; count<1 → 返回 0.0
...
0x1000302d4  bl   0x10002fe8c        ; 二次取 count
0x1000302e8  adds x8, x21, #0x1      ; 分子 = x21 + 1
0x1000302f0  ucvtf d0, x8
0x1000302f4  ucvtf d1, x0
0x1000302f8  fdiv  d0, d0, d1        ; (x21+1)/count
0x1000302fc  b    0x10003055c
...
0x100030544  bl   0x10002fe8c        ; 非 PDF 分支再次取 count
0x100030548  scvtf d0, x0
0x10003054c  fdiv  d0, d8, d0        ; d8（累计值）/count
0x100030550  fcmp  d0, #0.0
0x100030558  fcsel d0, d1, d0, ls    ; clamp 下界 0
0x10003055c  fmov  d1, #1.0
0x100030560  fcmp  d0, d1
0x100030564  fcsel d8, d1, d0, gt    ; clamp 上界 1
0x100030568  fmov  d0, d8
0x100030584  ret
```

调用 `0x10002fe8c` 3 次后分别：`0x100030184`（总页数基准/提前返回）、`0x1000302d4`（PDF/单值分支 `(x21+1)/count`）、`0x100030544`（累计分支 `d8/count`）。PDF 分支的 `x21` 来自 `0x1000302cc ldr x21,[sp,#0x2d0]`，其前置数据来自 `0x100030264 ldrsw x8,[x0,#0x4c]`（EbookReaderView 第15字段 `_state`）经 State getter 拷贝的 0x90 字节结构；并非 PDF 采样 aggregate。

### 4. PDF 采样函数 `0x1000787f0` 的 ABI、产物布局与静态入口/去返边界

**4.1 入口与参数**

```asm
0x1000787f0: sub sp, sp, #0xb0
...
0x100078818  mov  x20, x0         ; x0 = 闭包上下文对象（24字节弱引用盒子）
0x10007881c  mov  x19, x8         ; x8 = 间接返回缓冲（sret），0x41 字节
0x100078820  add  x0, x0, #0x10
...
0x100078830  bl   swift_beginAccess
0x100078838  bl   swift_unknownObjectWeakLoadStrong   ; 从盒子+0x10 弱引用取出 PDFView
0x100078840  cbz  x0, 0x10007894c                      ; 无 PDFView → 失败路径
```

唯一静态入口是 thunk：

```asm
0x1000c2310  mov x0, x20          ; 闭包 ABI：上下文在 x20
0x1000c2314  b   0x1000787f0
```

该 thunk 的地址在 `0x1000787c4..c8` 被物化（`adrp x0,0x1000c2000; add x0,x0,#0x310`），作为闭包值的一部分传给 `0x1000787d0 blr x22`；`x22` 来自 `ReadOnlyPDFView` 第 5 字段 `onLocationProvider`（`0x10007878c ldrsw x8,[x0,#0x24]; 0x100078794 ldp x22,x20,[x8]`，`0x24 = 0x10+4*5`）。`0x1000787d0` 前的显式参数：`x0=0x1000c2310`（函数指针），`x1=x21`（24 字节弱引用盒子，由 `0x1000787a8 swift_allocObject` 分配，`+0x10` 经 `0x1000787b8 swift_unknownObjectWeakInit` 弱引用 `x1` 传入的对象）。此即 `_pdfLocationProvider` 候选闭包提供者。

**4.2 PDFKit 调用与 0x41 字节 aggregate 的逐字段写入**

```asm
0x10007884c  ldr x1,[0x100b64000,#0x9b0] ; "currentPage"
0x100078850  bl objc_msgSend → x21=PDFView
...
0x100078868  ldr x1,[0x100b64000,#0x9a8] ; "document"
0x100078870  bl objc_msgSend → x22=document
...
0x100078890  ldr x1,[x23,#0x738]         ; CGRect ("bounds" slot 0x100b64738)
0x100078894  bl objc_msgSend; bl CGRectGetMidX → d8
...          再取 CGRect; bl CGRectGetMinY → d0; fadd d1, d0, #1.0
0x1000788e0  ldr x1,[0x100b64000,#0xba8] ; "convertPoint:toPage:"
0x1000788e4  mov x0,x21; mov x2,x20; bl objc_msgSend  ; PDFView convert point→page
0x100078904  ldr x1,[0x100b64000,#0xbb0] ; "boundsForBox:"
0x100078908  mov x0,x20; mov w2,#1; bl objc_msgSend   ; page.bounds(for: 1)
0x1000789a8  bl CGRectGetMinX; fcsel d9,d0,d9,ls
0x1000789c4  bl CGRectGetMaxX; fcsel d14,d0,d9,mi
0x1000789e0  bl CGRectGetMinY; fcsel d8,d0,d8,ls
0x1000789fc  bl CGRectGetMaxY; fcsel d8,d0,d8,mi
0x100078a0c  ldr x1,[0x100b64000,#0x9b8] ; "indexForPage:"
0x100078a10  mov x0,x22 (document); mov x2,x20 (page); bl objc_msgSend → x23
```

成功路径（0x100078a2c 起）把 `x23=Boolean?` 写 `w8=1`，`x9=0`，`d14`=钳位后 X，`d8`=钳位后 Y，跳回公共落盘点；失败路径 `0x10007894c` 设 `x23=0, x8=0, w9=1, d8=0, d14=0`。公共落盘 `0x10007895c`：

```asm
0x10007895c  stp x23, xzr, [x19]        ; +0x00: indexForPage 结果（page index）
0x100078960  stp xzr, x8,  [x19, #0x10] ; +0x10 = 0, +0x18 = 成功标志(1/0)
0x100078964  stp xzr, x9,  [x19, #0x20] ; +0x20 = 0, +0x28 = x9（成功=0/失败=1，原始字节）
0x100078968  stp d14, d8,  [x19, #0x30] ; +0x30 双精度 X、+0x38 双精度 Y
0x10007896c  strb wzr, [x19, #0x40]     ; +0x40 = 0
```

即“页索引 + 成功/标记 + 两个 Double”的 0x41 字节返回，间接写入 `x8` 指向的调用者缓冲。**注意：** 本函数自始至终没有读取 `EbookReaderView._pageCount`、没有 `fdiv`、没有 `_pageCount` 的 metadata 偏移读取，也没有 `_saveTask` 的写访问；页数比例不在本采样函数内完成。

**4.3 “是否进 0x10002fe8c / 0x10013e794” 的静态结论：未进入，缺边**

- `0x1000787f0` 全量 `full.asm` 无任何 `bl 0x1000787f0` 调用点；唯一引用是 `0x1000c2314` 的 `b`。`0x1000c2310/0x1000c2314` 也无任何 `bl` 与地址直接引用（仅 `0x1000787c4` 的 `adrp+add #0x310` 生成函数指针）。
- `0x10013e794` 全量直接 caller 仅两条：

```text
0x10017f4c4 -> 0x10013e794   (0x10017f460 内：d0=入参 d8，x1=0，w2=1)
0x1001801ec -> 0x10013e794   (0x10018017c 内：d0=入参 d8，x1=x21，w2=w19&1)
```

二者均处于 `ContentView` 元数据域（调用 `0x100164fb0`），没有 PDF/0x1000787f0 构成的数据边或调用边；在 `0x1000787f0`、`0x100030164`、`0x100049a6c`、`0x1000b67ec`、`0x10005b664` 任何可达函数中都没有 `bl 0x10013e794`。

- `0x1000787f0` 的返回缓冲 `x8` 与 `0x10002fe8c`/`0x100030164`/`0x10013e794` 没有静态 def-use 边：`0x100030164` 只取 `EbookReaderView` 字段（`0x3c` `_publication`、`0x4c` `_state`、`0x6c` `_pageCount` 经 `0x10002fe8c`），不读取外部传入的 0x41 字节结构。

因此按题目要求：**没有进入 0x10002fe8c（页数函数）与 0x10013e794（通用提交）；0x100030164 虽已确认是格式分派进度计算（内部调用 0x10002fe8c 三次），但与 PDF 采样返回值没有静态数据边。** 断点与现场建议见“未证实”与“可直接实现的部分”。

### 5. 附带纠正（与上轮报告同名结论冲突处）

`ReadOnlyPDFView` 的 field descriptor `0x100aa2d14`（count=12，FieldRecord=12）实际字段顺序解析为：

```text
0 document
1 viewportSize
2 location
3 navigationID
4 searchTarget
5 onLocationProvider
6 background
7 nightMode
8 onToggleControls
9 onReady
10 onEndAttempt
11 onMove
```

按已证实的 `metadata+0x10+4*i` 规则，`updateUIView`（0x100078b78）中：

- `0x100078e80 ldrsw x8,[x25,#0x30]` = 第 8 字段 `onToggleControls`（不是 onLocationProvider）。
- `0x100078ec4 ldrsw x8,[x25,#0x38]` = 第 10 字段 `onEndAttempt`。
- `0x100078ef8 ldrsw x8,[x25,#0x2c]` + `ldrb` 是第 7 字段 `nightMode`（字节，符合）。
- `0x100078f38 ldrsw x8,[x25,#0x28]` 是第 6 字段 `background`。
- 0x10007876c 的 `0x10007878c ldrsw x8,[x0,#0x24]` 才是第 5 字段 `onLocationProvider`。

所以“页变通知 0x100078a44 调用 onLocationProvider”应改为调用 `onToggleControls`（该 closure 被写入 coordinator 动态偏移 `*0x100b6dd80`）。此更正只影响前轮字段命名，不改变本轮结论。

另外，在唯一被发现的 `ReadOnlyPDFView` 成员构造路径（`0x10005e498`）中：

```asm
0x10005e6d8  adrp x9, 0x100026000
0x10005e6dc  add  x9, x9, #0xbe8   ; 0x100026be8 = 单条 `ret`（空闭包）
0x10005e6d0  ldrsw x8, [x24, #0x24] ; 第5字段 off
0x10005e6d4  add  x8, x25, x8
0x10005e6e0  stp  x9, xzr, [x8]     ; onLocationProvider := (ret, nil)
```

即在该构造路径下 `onLocationProvider` 是空闭包；静态上无法证明有非空的 onLocationProvider 接收者。这是 0x1000787f0 是否能被真实调用的关键缺口（见未证实 2）。

## 未证实

1. **`_saveTask` 是否仅由 `0x100035ed4` 一处赋值**：全量文本中能定位到对 `[meta,#0x7c]` 的写入只有 `0x10002de38`（State 初始 nil）与 `0x100036590`（State.wrappedValue setter 写入新 Task，self 为 0x100036444 复制到栈的 State 副本）。没有排除通过 `$saveTask` 投影 `Binding`、间接指针或运行时 offset 缓存写入的路径；`0x100035ed4` 的业务名称（是否即 onProgressChange/防抖回调）也未证实。
2. **`0x1000c8334` 最终创建 Task 的确切函数与参数语义**：它内部确实以 `x3=0x10097d378` 调用 `swift_task_create`；其闭包上下文 `+0x10` 保存了 `0x10097c810` 与上下文（`0x1000c84a4 stp x23,x19,[x0,#0x10]`）。`0x10097d378→0x1000f6018` 只是解析出的 async 记录目标；`0x1000f6018` 内又经 `0x10097d348→0x1000ed128` 二次分派，未逐步追完。对 `_saveTask` 任务体（record 0x10097c810→0x1000b67ec→0x10005b664）的关联为“同一次调用传入且被存入闭包上下文”的强关联，但并非从 `swift_task_create` 第一参数直接静态解出。
3. **防抖时长/触发条件**：主体加载 `ContinuousClock`（0x100975a7c）与 `MainActor`（0x10097505c/0x100975050），并在 `0x10005b718 b 0x100977114`（swift_task_switch）挂起、续体 0x10005b83c 检查 `Task.isCancelled`；但挂起前没有出现立即数毫秒/纳秒（未见 `mov/movk` 常量与 Duration 构造），具体等待时长未证实。`0x100035ed4` 的入参字段含义也未证实。
4. **PDF 采样 aggregate 的生产者/消费者身份**：`0x1000787f0` 的 x0 是 24 字节弱引用盒子（由 `0x1000787a8` 分配、`0x1000787b8` 弱引用 `x1`），由 `0x10007876c` 的 `onLocationProvider` 调用把 (thunk 0x1000c2310, box) 交给 `onLocationProvider` 闭包；但 `ReadOnlyPDFView` 唯一成员构造点给 `onLocationProvider` 装的是空闭包 `0x100026be8`（`ret`）。是否有其它构造路径（可能不经过 `0x1000b66e8` 访问器、直接常量偏移）或运行期把非空闭包装进该字段，未证实。
5. **aggregate 到进度的换算**：采样成功返回 `indexForPage:` 结果与钳位后的 X/Y 双精度，但没有任何静态代码读取该 0x41 字节结构后做 `index/pageCount`；`0x100030164` 的 PDF 分支 `(x21+1)/pageCount` 的 `x21` 来自 EbookReaderView 第 15 字段 `_state`（0x100030264/0x1000302cc），无法证明 `_state` 内的值来自 0x1000787f0。
6. **await `_saveTask.value`**：导入表只出现 `$sScT6cancelyyF`、`$sScTss5NeverORszABRs_rlE11isCancelledSbvgZ`、`$sScTss5NeverORszABRs_rlE5sleep...` 等，未出现 Task.value getter；全量也未发现对字段 #27 的 `Task.value` 读取调用。

## 证据索引

| 主题 | 地址/原始字节 | 指令或结论 |
|---|---:|---|
| EbookReaderView 元数据访问器 | `0x1000a1a40` | `adrp x1,0x100b6e000; add x1,#0x7b8; adrp x2,0x1009d7000; add x2,#0xd74; b 0x10002aad8`；descriptor `0x1009d7d74` |
| EbookReaderView 字段描述符 | `0x100aa3018` | `ea 81 f4 ff 00 00 00 00 00 00 0c 00 46 00 00 00`；`0x0c=70` 条，FieldRecord 宽 12 |
| `_saveTask` 记录 | `0x100aa316c` | name ptr → `0x100a933b5` = "_saveTask"，第 27 项 |
| 字段 27 偏移读取（初始化） | `0x10002de04` | `ldrsw x21,[x28,#0x7c]`；`x28` ← `0x10002d878 bl 0x1000a1a40` |
| 字段 27 初始 State 写入 | `0x10002de08..0x10002de38` | `str xzr,[x19,#0x6d0]`；`bl 0x1009740d8` State.init；`ldr q0,[x27]`；`str q0,[x26,x21]` |
| State API 符号 | `0x1009740d8/0e4/0f0` | `State.init(wrappedValue:)` / getter / setter |
| 字段 27 取消点 A | `0x100036434..0x100036494` | `ldrsw x8,[x25,#0x7c]`；`ldp x9,x28,[x8]`；`bl 0x1009740e4`；`ldr x20,[x19,#0x80]`；`bl 0x1009750bc` Task.cancel |
| 字段 27 取消点 B | `0x10004c424..0x10004c468` | `ldrsw x8,[x21,#0x7c]`；`ldr q0,[x19,x8]`；State getter；`bl 0x1009750bc` |
| 字段 27 非 nil 赋值（Task） | `0x100036558..0x100036590` | `x3=0x10097c810`；`bl 0x1000c8334`；`str x0,[x19,#0x80]`；self=`x19+0xf0`（从字段 27 复制）；`bl 0x1009740f0` |
| Task 创建调用 | `0x1000c84a4`、`0x1000c8550` | `stp x23,x19,[x0,#0x10]`；`x3=0x10097d378`；`bl 0x1009770cc` swift_task_create |
| Task 异步记录 | `0x10097c810` → `0x1000b67ec` | s32 相对指针解出；`0x1000b67ec` 调 `0x1000a1a40`、`swift_task_alloc`，`b 0x10005b664` |
| 异步主体 | `0x10005b664..` | `bl 0x100975a7c` ContinuousClock；`0x10097505c/0x100975050` MainActor；`0x10005b718 b 0x100977114` swift_task_switch |
| 异步续体取消门 | `0x10005b858..0x10005b864` | `bl 0x1009750d4` Task.isCancelled；`tbnz w0,#0,...`；`bl 0x100049a6c` |
| 保存动作入口 | `0x100049a6c` → `0x100049d94` | `bl 0x100030164`（仅在 `[x19+8]` bit0==0 时） |
| 格式分派进度函数 | `0x100030164` | 入口 `x20`=EbookReaderView 值；三次 `bl 0x10002fe8c`；PDF 分支 `adds x8,x21,#1; ucvtf; fdiv` 得 `(x21+1)/count`；末端 clamp [0,1] 返回 d0 |
| 页数访问器 `0x10002fe8c` | `0x10002fea8..0x10002ff74` | `0x1001bf3b0` Book 元数据；`Book.format`（`[meta,#0x5c]`）；分支构造 "TXT/EPUB/MOBI/PDF/AZW3" 与 "PDF" 比较；PDF 分支读 `EbookReaderView` field #23 `_pageCount` → 返回页数 |
| PDF 采样 thunk | `0x1000c2310/0x1000c2314` | `mov x0,x20; b 0x1000787f0` |
| 采样闭包交接 | `0x1000787c4..0x1000787d0` | `x0=0x1000c2310`、`x1=x21（弱引用盒）`、`blr x22`（来自 onLocationProvider） |
| 采样入口/参数 | `0x1000787f0`、`0x100078818..0x100078838` | `x20=x0`(box)，`x19=x8`(sret)；弱引用取 PDFView（`+0x10`） |
| 采样 PDFKit 调用 | `0x10007884c..0x100078a18` | `currentPage`/`document`/`convertPoint:toPage:`/`boundsForBox:`（w2=1）/`indexForPage:`；CGRect 微调与 Min/Max 钳位 |
| 采样 aggregate 落盘 | `0x10007895c..0x10007896c` | `stp x23,xzr,[x19]`；`stp xzr,x8,[x19,#0x10]`；`stp xzr,x9,[x19,#0x20]`；`stp d14,d8,[x19,#0x30]`；`strb wzr,[x19,#0x40]` |
| 采样失败路径 | `0x10007894c..0x10007895c` | `x23=0,x8=0,w9=1,d8=0,d14=0` 后同落盘 |
| 通用提交 0x10013e794 直接 caller | `0x10017f4c4`、`0x1001801ec` | 仅两处 `bl`；均在 `0x100164fb0` 元数据域 |
| 通用提交 ABI | `0x10013e7b8..0x10013ebec` | `stur w2,[x29,#-0xb8]`; `stur x1,[x29,#-0xb0]`; `fmov d8,d0`; `fabd` vs `0.001`; `str d8,[x23,x8]`; `bl 0x1001a696c` |
| ReadOnlyPDFView 字段表 | `0x100aa2d14` 头部 `...0c 00 0c...` | 12 项：document, viewportSize, location, navigationID, searchTarget, onLocationProvider, background, nightMode, onToggleControls, onReady, onEndAttempt, onMove |
| `ReadOnlyPDFView` `nightMode` 读取 | `0x100078ef8` | `ldrsw x8,[x25,#0x2c]`（`0x10+4×7`）后 `ldrb` + `cmp #0; cinc` |
| onLocationProvider 字段访问 | `0x10007878c` | `ldrsw x8,[x0,#0x24]`（`0x10+4×5`）后 `ldp x22,x20`→`blr x22` |
| onLocationProvider 构造（空闭包） | `0x10005e6d0..0x10005e6e0`、`0x100026be8` | `x9=0x100026be8`（`ret`），`stp x9,xzr,[x8]` 写入第5字段 |
| ES 偏移验证 | `0x100078e80` vs `0x10007878c` | 第8字段 `[#0x30]`、第5字段 `[#0x24]` 语义吻合字段表 |

## 可直接实现的部分

以下只写已闭合语义，不给未证实的跨层边。

```swift
// 1. _saveTask 字段的声明形态（已证实为 SwiftUI @State 存储）
@State private var saveTask: Task<Void, Never>? = nil

// 2. 唯一非 nil 赋值点语义（0x100036558..0x100036590）
//    cancel 旧任务；启动一个 MainActor/ContinuousClock 的挂起型任务；把结果写回同一 State
func restartSaveTask() {
    saveTask?.cancel()                       // 0x100036494 (或另一处 0x10004c468)
    saveTask = Task {                        // async record 0x10097c810 -> 0x1000b67ec -> 0x10005b664
        // 主体：取得 ContinuousClock/MainActor，挂起(swift_task_switch)后检查 isCancelled
        if Task.isCancelled { return }       // 0x10005b858..0x10005b85c
        performSaveAction()                  // 0x10005b864 -> 0x100049a6c
    }
}

// 3. 取消点在两个方法/闭包中：
//    0x100035ed4: 0x100036434..0x100036494
//    0x10004c180: 0x10004c424..0x10004c468
func cancelSaveTask() {
    saveTask?.cancel()
}

// 4. 0x10002fe8c = 按 Book.format 的页数访问器（返回整数，不是进度）
func pageCount(for view: EbookReaderView) -> Int {
    switch view.book.format {                // Book field #19, metadata offset [meta,#0x5c]
    case .pdf:
        return view._pageCount.wrappedValue ?? 0  // EbookReaderView field #23, metadata offset [meta,#0x6c]
    default:
        return pageCountFromPublication(view._publication) // field #11, metadata offset [meta,#0x3c]（细节未闭合）
    }
}

// 5. 0x100030164 = 格式分派进度函数（返回 Double，d0；入口 self 在 x20）
func currentProgress(for view: EbookReaderView) -> Double {
    let count = pageCount(for: view)         // 0x100030184
    guard count >= 1 else { return 0.0 }     // 0x10003018c..0x100030190
    if view.book.format == .pdf {             // 0x100030240..0x100030258 比较 "PDF"
        // PDF 分支：x21 取自 view._state（field #15, metadata offset [meta,#0x4c]）经 State getter 的拷贝
        let index = pdfStateIndex(view)       // 0x1000302cc ldr x21,[sp,#0x2d0]
        let candidate = Double(index + 1) / Double(count) // 0x1000302e8..0x1000302f8
        return clamp01(candidate)             // 0x10003055c..0x100030564
    }
    let count2 = pageCount(for: view)         // 0x1000302d4
    let denominator = max(count2, 1)          // 0x1000302c? 分支
    let candidate = accumulatedFraction(view) / Double(denominator) // 0x100030544..0x10003054c
    return clamp01(candidate)
}

func clamp01(_ x: Double) -> Double {         // 0x100030550..0x100030564
    if x <= 0 { return 0 }
    if x > 1 { return 1 }
    return x
}

// 6. PDF 采样函数 0x1000787f0 的返回契约（0x41=65 字节；按字段布局消费）
struct PDFSampleAggregate {                  // 合并前按 offsets 读取
    let pageIndex: Int       // +0x00 (document.indexForPage:currentPage)
    let flagsA: (UInt64, UInt64) // +0x10 = 0, +0x18 = success(1/0)
    let flagsB: (UInt64, UInt64) // +0x20 = 0, +0x28 = 失败标志(成功=0/失败=1)
    let x: Double            // +0x30 钳位后的 X（来自 convertPoint:toPage:/boundsForBox: 派生）
    let y: Double            // +0x38 钳位后的 Y
    let flagByte: UInt8      // +0x40 = 0
}
```

**真机断点与现场清单（按优先级）**

1. `0x1000787d0`（`blr x22`）：记录 `x22`（onLocationProvider 实际实现指针）、`x20`、`x0=0x1000c2310`、`x1=box`。若 `x22==0x100026be8`（空闭包）则采样器永不被调用。
2. `0x1000787dc`（`swift_release_n` 前）与 `0x1000c2310` 入口：若 `0x1000c2310` 命中，记录 `x20`（box，24 字节；`+0x10` 弱引用 PDFView）、`x8`（sret 缓冲地址）。
3. `0x1000787f0 → 0x10007896c` 后 / `0x100078994`（ret 前）：dump `x19[0..0x41)`，现场记录 `x23`（indexForPage 结果）、成功路径标志（`[x19+0x18]`）、`d14/d8`、`[x19+0x28]`。在 `0x100078a0c` 命中时同时确认 `x0=document`、`x2=currentPage`。
4. 对第 3 步的 sret 缓冲设 watchpoint（或在 `0x10007895c` 后对 `x19` 的内存设硬件读 watchpoint），检查谁读取这 0x41 字节；若无人读取，采样结果被丢弃。
5. `0x100030184 / 0x1000302d4 / 0x100030544`（三个 `bl 0x10002fe8c`）与 `0x100030164` 入口：记录 `x20`（EbookReaderView 值指针）与返回 `d0`；若 `x20` 的 EbookReaderView 值与 PDFView 同一文档会话，说明进度在“页数分派”阶段仍由 view 状态而非采样 aggregate 计算。
6. `0x10013e794` 入口：设条件断点仅在 `x1!=0` 或来自 PDF 分支时记录现场；静态仅有 `0x10017f4c4` 与 `0x1001801ec` 两个调用者，若出现第三个 `bl` 目标即推翻“PDF→通用提交无静态边”。
7. `0x1009740f0`（State.wrappedValue setter）对 `_saveTask` 的 watchpoint：在 `0x10002de38` 后对 view 值所在页面设 watch，捕获 16 字节 State 写入；捕获时记录 `x0`（newValue 地址，8 字节 Task 指针/标签）、LR（应指向 0x100036590 或其它赋值点）、`x20`（self=State 副本）。这是最终判定“唯一赋值”是否成立的运行时手段。

**待验证项：** ①`0x1000787d0` 的 `x22` 实际值及是否有非空 onLocationProvider 构造器；②`0x100035ed4` 的调用者与业务名（是否 onProgressChange）、入参字段布局、挂起等待的实际毫秒数；③`0x1000c8334` 创建的 Task 与 record `0x10097c810` 的最终绑定（`0x1000f6018`/`0x1000ed128` 链路）；④0x100049a6c 的业务名与其调用 `0x100030164` 写回的字段；⑤`0x100030164` 的 `x21` 来自 `_state` 的哪一子字段；⑥`_pdfLocationProvider` 是否存在未经过 `0x1000b66e8` 访问器的构造路径。
