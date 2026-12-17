# PDF 与 Markdown 补证 17：ReadOnlyPDFView.onMove 闭包体专项（第 158 轮）

> 轮次：158。素材：`/tmp/txtr/full.asm`（全量反汇编）、`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳，VA = 0x100000000 + fileoff）、`/tmp/txtr/funcstarts.json`（函数边界）、`/tmp/txtr/fieldmd.txt`。
> 目标：拿到 `ReadOnlyPDFView.onMove: (Int, Int) -> Void` 的闭包体（fn 指针 + 前 40 条指令），判定它是否写阅读进度。
> 上游结论（补证 16）：`PDFView 页变 → changed(0x10007b3f4) → 0x10007ac58 → block 0x1001ffa5c → 0x1000a0c2c → 0x10007b0c8 → blr x19(self+0xd78 闭包) = onMove(pageIndex, pageCount)`；前 7 个函数约 600 条指令已穷举，内部 0 条进度写入边；唯一未闭合的一跳是 onMove 闭包体。
> 规则：每条结论给地址 + 指令原文；证不实的进「本轮未证实及已查范围」。
> （流式落盘：先写已确认的骨架，随查随补。）

## 0. 结论速览（先写，随后逐节给依据）

1. **找到了 `ReadOnlyPDFView` 的两个构造点**（都是 SwiftUI 视图 body 里的成员逐一初始化）：`func.10005e498`（0x10005e498，父视图 = `EbookPreviewView`）与 `func.100034a64`（0x100034a64，父视图 = `EbookReaderView`）。二者都用 ReadOnlyPDFView 元数据访问器 `0x1000b66e8` 取元数据，再按「metadata + 0x10 + 4*index」的字段偏移向量逐个写 12 个字段（详表见第 2 节）。
2. **构造点 A（func.10005e498，EbookPreviewView）把 onMove 写成空闭包**：`stp x9, xzr, [x8]`，x9 = `0x100026be8`（`ret`，见第 3.1 节）、ctx = xzr（nil）。即该处传的是 `{ _, _ in }`（**什么都不做**）。
3. **构造点 B（func.100034a64，EbookReaderView）把 onMove 写成 `(fn=0x1000b6730, ctx=allocObject(0x100b21888))`**（0x100034f40..0x100034f50）。`0x1000b6730` 是一层闭包上下文适配 thunk：
   `adrp x2,0x100035000; add x2,x2,#0xe34; b 0x1000ac5a0` → 0x1000ac5a0 把 x20（闭包上下文）按头部大小上调后 `br x3` 到 **`0x100035e34`**（见第 3.2/3.3 节）。
4. **onMove 闭包体 = `0x100035e34`（40 条指令，0x100035e34..0x100035ed0）**，完整反汇编见 3.4 节：它只做「读 ctx 里捕获的 16 字节值 → 在栈上拼一个 4 字结构 → `bl 0x100035ed4`」。**它自己不写进度**，全部动作在 440 条指令的 `0x100035ed4` 里（见第 4 节）。
5. **`0x100035ed4` = 页变处理主体**：合法性校验 → 按 `Book.format` 字符串 == `"PDF"` 分派 → 读多个 `@State` → 进度钳位 [0,1] → 写 `@State`（4 次 setter）→ **取消旧 `_saveTask` 并 `swift_task_create` 新 Task**（0x100036570 `bl 0x1000c8334`）。
6. **异步链闭合**：async 函数指针 `0x10097c810` → `0x1000b67ec` → `0x10005b664`（切换到 MainActor）→ 睡眠 0.5 秒 → `0x10005b83c` → 未取消则 **`bl 0x100049a6c`** → **`bl 0x100030164`**（按格式分派进度，补证 2 已定性）。
7. **判定：onMove 写进度（条件性）。** 直接层写的是 SwiftUI `@State`；落盘层是 0.5 秒延迟后的异步 Task（`Task.isCancelled == false` 才执行），进入补证 2 已证实的 `0x100049a6c`（JSON 落盘 + onProgressChange 回调）与 `0x100030164`（格式分派进度）。
8. 另一条支路：`onLocationProvider/onToggleControls/onReady/onEndAttempt` 也在这个构造点里被写成 4 个闭包（第 2.3 节表格）。

## 1. 方法与工具

- 用 `rg -n '^100034bac:' full.asm` 把 vaddr 换成行号，再用 `sed -n 'a,bp' full.asm` 取反汇编（python 助手 `/tmp/txtr/r158.py`，内含 `funcstarts.json` 的二分查函数边界）。
- 函数边界取 `funcstarts.json`（30460 个入口）。

## 2. ReadOnlyPDFView 的两个构造点

### 2.1 定位依据：元数据访问器 `0x1000b66e8` 的全部调用点

`rg -c '1000b66e8' full.asm` = 14 行（含函数自身 1 行）。去除自身定义后 13 个 `bl 0x1000b66e8` 调用点，按所在函数归类：

| 调用点 | 所在函数 | 函数大小 | 性质 |
|---|---|---|---|
| 0x100034bac | **func.100034a64** | 0x740 | **构造点 B**（见 2.3） |
| 0x10005e50c | **func.10005e498** | 0x338 | **构造点 A**（见 2.2） |
| 0x100078270 | func.1000781c4 | 0x5a8 | ReadOnlyPDFView 自身方法区（UIViewRepresentable 见证实现） |
| 0x100078788 | func.10007876c | 0x84 | 同上（小 thunk） |
| 0x100078c34 | func.100078b78 | 0xb80 | 同上 |
| 0x100079808 | func.1000796f8 | 0x870 | 同上 |
| 0x10007a050 | func.100079f68 | 0x338 | 同上 |
| 0x10007a428 | func.10007a2a0 | 0x610 | 同上 |
| 0x1000c1ca4 | func.1000c1c84 | 0x178 | thunk 区 |
| 0x1000c1eac | func.1000c1e5c | 0x1d8 | thunk 区 |
| 0x1000c2084 | func.1000c2040 | 0x90 | thunk 区 |
| 0x1000c2110 | func.1000c20f0 | 0x184 | thunk 区 |
| 0x1000c2280 | func.1000c2274 | 0x40 | thunk 区 |

（函数边界由 `funcstarts.json` 二分求得，如 0x100034bac → 起点 0x100034a64、下一个入口 0x1000351a4，故大小 0x740。）

只有前两个（0x100034a64 / 0x10005e498）是「整struct 12 字段一次性写满」的构造点：它们在拿元数据后连续用 `ldrsw xN,[meta,#0x24]`…`[meta,#0x3c]` 取 5..11 号字段偏移，正是任务给的「动态槽公式 metadata + 0x10 + 4*index」。

### 2.2 构造点 A：func.10005e498 —— onMove = 空闭包

取元数据与写字段的指令（0x10005e508..0x10005e740）：

```
10005e508  mov x0,#0
10005e50c  bl  0x1000b66e8            ; ReadOnlyPDFView 元数据访问器 → x0 = meta
10005e510  mov x24,x0                 ; x24 = meta（以下所有字段偏移都从 [x24, #off] 取）
...
10005e6d0  ldrsw x8,[x24,#0x24]       ; index 5  onLocationProvider 偏移
10005e6d8  adrp x9,0x100026000
10005e6dc  add x9,x9,#0xbe8           ; x9 = 0x100026be8
10005e6e0  stp x9,xzr,[x8]            ; onLocationProvider = (0x100026be8, nil)
10005e6e4  ldrsw x8,[x24,#0x28]       ; index 6  background
10005e6e8  str x20,[x25,x8]           ; background = UIColor
10005e6ec  ldrsw x8,[x24,#0x2c]       ; index 7  nightMode
10005e6f0  strb w22,[x25,x8]          ; nightMode = Bool
10005e6f4  ldrsw x8,[x24,#0x30]       ; index 8  onToggleControls
10005e6fc  adrp x9,0x100026000
10005e700  add x9,x9,#0xbe8
10005e704  stp x9,xzr,[x8]            ; onToggleControls = (0x100026be8, nil)
10005e708  ldrsw x8,[x24,#0x34]       ; index 9  onReady
10005e710  adrp x9,0x1000c2000
10005e714  add x9,x9,#0xeb0           ; x9 = 0x1000c2eb0
10005e718  stp x9,x21,[x8]            ; onReady = (0x1000c2eb0, ctx=x21)
10005e71c  ldrsw x8,[x24,#0x38]       ; index 10 onEndAttempt
10005e724  adrp x9,0x100026000
10005e728  add x9,x9,#0xbe8
10005e72c  stp x9,xzr,[x8]            ; onEndAttempt = (0x100026be8, nil)
10005e730  ldrsw x8,[x24,#0x3c]       ; index 11 = onMove
10005e734  add x8,x25,x8
10005e738  adrp x9,0x100026000
10005e73c  add x9,x9,#0xbe8           ; x9 = 0x100026be8
10005e740  stp x9,xzr,[x8]            ; 【关键】onMove = (0x100026be8, nil)
```

`0x100026be8` 的全文：`100026be8: ret`（下一条 0x100026bec 属于另一个函数）。⇒ **此处的 onMove 是空闭包 `{ _, _ in }`，收到 (pageIndex, pageCount) 后立即返回，不写任何东西。**

### 2.3 构造点 B：func.100034a64 —— onMove = 真闭包 (0x1000b6730, ctx)

x10 保存 ReadOnlyPDFView 元数据（0x100034bac 取回后 `str x0,[x19,#0x40]`，0x100034ec4 `ldr x10,[x19,#0x40]`）。字段写入段 0x100034ec8..0x100034f50：

```
100034ec8  ldrsw x8,[x10,#0x24]  → stp x11,x9,[x8]   index 5  onLocationProvider = (0x1000b66fc, [x19,#0x28])
100034ee0  ldrsw x8,[x10,#0x28]  → str x9,[x26,x8]   index 6  background          = UIColor([x19,#0x20])
100034eec  ldrsw x8,[x10,#0x2c]  → strb w9,[x26,x8]  index 7  nightMode          = Bool([x19,#0x1c])
100034ef8  ldrsw x8,[x10,#0x30]  → stp x11,x9,[x8]   index 8  onToggleControls   = (0x1000aef58, [x19,#0x10])
100034f10  ldrsw x8,[x10,#0x34]  → stp x11,x9,[x8]   index 9  onReady            = (0x1000b6708, [x19,#0x8])
100034f28  ldrsw x8,[x10,#0x38]  → stp x11,x9,[x8]   index 10 onEndAttempt       = (0x1000b671c, [x19])
100034f40  ldrsw x8,[x10,#0x3c]                      index 11 = onMove
100034f44  add x8,x26,x8
100034f48  adrp x9,0x1000b6000
100034f4c  add x9,x9,#0x730                          ; x9 = 0x1000b6730
100034f50  stp x9,x24,[x8]                           ; 【关键】onMove = (0x1000b6730, ctx=x24)
```

各 ctx（闭包上下文）由 `swift_allocObject`（stub 0x100976ca0）配不同闭包元数据分配：

| 字段 | 闭包 fn | fn 形态 | ctx 元数据 | 分配点 |
|---|---|---|---|---|
| onLocationProvider | 0x1000b66fc | thunk → 0x1000ac5a0 (x2=0x1000351a4) | 0x100b217e8 | 0x100034c40 |
| onToggleControls | 0x1000aef58 | 闭包体直接存 | 0x100b21810 | 0x100034dd8 |
| onReady | 0x1000b6708 | thunk → 0x1000ae360 (x1=0x100035248) | 0x100b21838 | 0x100034e10 |
| onEndAttempt | 0x1000b671c | thunk → 0x1000ae360 (x1=0x100035a90) | 0x100b21860 | 0x100034e48 |
| **onMove** | **0x1000b6730** | thunk → 0x1000ac5a0 (**x2=0x100035e34**) | **0x100b21888** | **0x100034e80** |

（`x24 = swift_allocObject(0x100b21888, size, align)` 在 0x100034e80-0x100034e84，随后 0x100034e88-0x100034e94 用 VWT [x25] 把栈上临时值拷进 ctx；直到 0x100034f50 之前没有再改 x24。）

## 3. onMove 闭包：从 thunk 到函数体

### 3.1 空闭包桩 `0x100026be8`

```
100026be8  ret
```
（`{ _, _ in }` 编译结果；两个 Int 参数与 x20 上下文全部忽略。）

### 3.2 适配 thunk `0x1000b6730`

```
1000b6730  adrp x2,0x100035000
1000b6734  add x2,x2,#0xe34        ; x2 = 0x100035e34（真正的闭包体）
1000b6738  b  0x1000ac5a0
```

### 3.3 适配器 `0x1000ac5a0`（31 条，全文）

```
1000ac5a0  sub sp,sp,#0x40
1000ac5a4  stp x22,x21,[sp,#0x10]
1000ac5a8  stp x20,x19,[sp,#0x20]
1000ac5ac  stp x29,x30,[sp,#0x30]
1000ac5b0  add x29,sp,#0x30
1000ac5b4  str x2,[sp,#0x8]        ; 保存目标函数指针
1000ac5b8  mov x19,x1              ; x1 = 第 2 参
1000ac5bc  mov x21,x0              ; x0 = 第 1 参
1000ac5c0  mov x0,#0x0
1000ac5c4  bl  0x1000a1a40         ; 闭包上下文类型元数据访问器
1000ac5c8  ldur x8,[x0,#-0x8]
1000ac5cc  ldrb w8,[x8,#0x50]      ; 元数据里的 flag 位
1000ac5d0  add x9,x8,#0x10
1000ac5d4  bic x8,x9,x8            ; 头部大小
1000ac5d8  add x2,x20,x8           ; x2 = x20(闭包上下文) + 头部 → 真实捕获区指针
1000ac5dc  mov x0,x21
1000ac5e0  mov x1,x19
1000ac5e4  ldr x3,[sp,#0x8]
1000ac5e8  ldp x29,x30,[sp,#0x30]
1000ac5ec  ldp x20,x19,[sp,#0x20]
1000ac5f0  ldp x22,x21,[sp,#0x10]
1000ac5f4  add sp,sp,#0x40
1000ac5f8  br  x3                  ; 尾调 0x100035e34(x0, x1, x2=ctx 数据区)
```
中文：这是 Swift 的「闭包上下文适配器」模板——忽略 x20 头、把 (Int,Int) 两参原样搬到 x0/x1，把捕获区指针放进 x2，再尾调到真闭包体。

### 3.4 **onMove 闭包体 `0x100035e34` 全文（40 条，0x100035e34..0x100035ed0）**

```
100035e34  sub sp,sp,#0x90
100035e38  stp x22,x21,[sp,#0x60]
100035e3c  stp x20,x19,[sp,#0x70]
100035e40  stp x29,x30,[sp,#0x80]
100035e44  add x29,sp,#0x80
100035e48  mov x19,x2              ; x19 = ctx（捕获区）
100035e4c  mov x20,x1              ; x20 = 第 2 参 (pageCount)
100035e50  mov x21,x0              ; x21 = 第 1 参 (pageIndex)
100035e54  mov x0,#0x0
100035e58  bl  0x1000a1a40         ; 闭包上下文类型元数据访问器
100035e5c  ldrsw x8,[x0,#0x6c]     ; ctx 里被捕获字段的偏移
100035e60  ldr q0,[x19,x8]        ; 读 16 字节捕获值
100035e64  str q0,[sp,#0x10]
100035e68  str x20,[sp,#0x8]       ; 存 pageCount
100035e6c  adrp x0,0x100b6e000
100035e70  add x0,x0,#0xca8
100035e74  adrp x1,0x100989000
100035e78  add x1,x1,#0x5a0
100035e7c  bl  0x1000260c8         ; 某类型的元数据（惰性缓存）
100035e80  mov x1,x0
100035e84  add x0,sp,#0x8
100035e88  add x20,sp,#0x10
100035e8c  bl  0x1009740f0         ; 类型转换/拷贝 helper
100035e90  mov w8,#0x1
100035e94  strb w8,[sp,#0x8]       ; 旗标 1
100035e98  sturb w8,[x29,#-0x28]
100035e9c  stp xzr,xzr,[sp,#0x18]  ; 16 字节清零（含 Double = 0.0）
100035ea0  str x21,[sp,#0x10]      ; 【关键】结构第 1 字 = pageIndex
100035ea4  strb w8,[sp,#0x28]      ; 旗标 1
100035ea8  movi.16b v0,#0x0
100035eac  stp q0,q0,[sp,#0x30]    ; 32 字节清零
100035eb0  strb w8,[sp,#0x50]      ; 旗标 1
100035eb4  add x0,sp,#0x10         ; x0 = &栈上结构
100035eb8  mov x20,x19             ; 还原闭包上下文的 x20
100035ebc  bl  0x100035ed4         ; 【关键】唯一动作：调 440 条指令的分派函数
100035ec0  ldp x29,x30,[sp,#0x80]
100035ec4  ldp x20,x19,[sp,#0x70]
100035ec8  ldp x22,x21,[sp,#0x60]
100035ecc  add sp,sp,#0x90
100035ed0  ret
```

**要点**：闭包体自身 0 次进度写入、0 次 objc_msgSend、0 次文件 IO；它只把 (pageIndex, pageCount) 与 ctx 里捕获的 16 字节值一起打包，交给 `0x100035ed4`。

## 4. `0x100035ed4`（440 条指令，0x100035ed4..0x1000365b0）分段还原

这是 onMove 闭包体唯一调用的业务函数。入口约定：`x0` = 闭包体在栈上拼的 4 字结构指针（`[x0]=pageIndex`、`[x0+8]=Double`），`x20` = 该闭包的捕获区（= 被捕获的 `EbookReaderView` 值拷贝，见 4.1）。

### 4.1 捕获上下文 = `EbookReaderView`（不是 ReadOnlyPDFView）

`0x1000a1a40` 是**类型元数据访问器**：`adrp x1,0x100b6e000; add x1,x1,#0x7b8; adrp x2,0x1009d7000; add x2,x2,#0xd74; b 0x10002aad8`（0x1000a1a40..0x1000a1a50）。按 `desc+8+rel` 解引用 0x1009d7d74 的 name 得字符串 **`EbookReaderView`**（kind=17 struct）。闭包体 `0x100035e34` 与 `0x100035ed4` 里所有 `ldrsw x8,[x25,#0xNN]` 都是拿它的字段偏移去索引 ctx；`0x1001bf3b0` 则是 **`Book`** 的元数据访问器（descriptor 0x1009d8f2c → name `Book`），用来取 Book 字段偏移（`#0x5c` = 第 19 个字段 = 格式枚举字节）。

### 4.2 段 1：页号合法性（0x100035f78..0x100035f8c）

```
100035f78  ldr x27,[x26]          ; pageIndex
100035f7c  tbnz x27,#0x3f,→0x100036590  ; <0 → return
100035f84  bl 0x10002fe8c         ; 页数（补证2 已定性：按 Book.format 返回页数）
100035f88  cmp x27,x0
100035f8c  b.ge →0x100036590      ; pageIndex >= 页数 → return
```

### 4.3 段 2：进度 Double 合法性（0x100035f90..0x100035fa4）

```
100035f90  ldr d8,[x26,#0x8]      ; 第 2 字 = Double
100035f98  and x8,x8,#0x7fffffffffffffff
100035f9c  mov x9,#0x7fefffffffffffff
100035fa0  cmp x8,x9
100035fa4  b.gt →0x100036590      ; NaN / Inf → return
```

### 4.4 段 3：按 Book.format 字符串比较 `"PDF"`（0x100035fa8..0x100036074）

```
100035fac  bl 0x1001bf3b0          ; Book 元数据
100035fb0  ldrsw x8,[x0,#0x5c]     ; Book 第 19 字段偏移
100035fb4  ldrb w8,[x24,x8]        ; format 枚举字节
100035fb8  cmp w8,#0x2 …            ; 0..5 → 4 字符小串
```
小串常量（`mov w0,#imm; movk w0,#imm,lsl16`）逐条解码：
| format 值 | 立即数 | 小端字节 | 字符串 |
|---|---|---|---|
| 0 | 0x5854 / 0x54 | 54 58 54 | `TXT` |
| 1 | —（走 0x100035ff0，直接跳到「相等」分支） | — | — |
| 2 | 0x5045 / 0x4255 | 45 50 55 42 | `EPUB` |
| 3 | 0x444d | 4d 44 | `MD` |
| 4 | 0x4f4d / 0x4942 | 4d 4f 42 49 | `MOBI` |
| 5 | 0x5a41 / 0x3357 | 41 5a 33 57 | `AZW3` |
| 其它 | 0x5a41 / 0x57 | 41 5a 57 | `AZW` |

```
100036050  mov x1,x20
100036054  mov w2,#0x4450 ; movk w2,#0x46,lsl16   ; w2 = 0x00464450 → 小串 "PDF"
10003605c  mov x3,#-0x1d00000000000000            ; 小串标记
100036064  bl 0x100975ea8                          ; _stringCompareWithSmolCheck(expecting:)
100036074  tbz w28,#0x0,0x100036104                ; 不等 → 非 PDF 分支
```
⇒ **段 3 = `if book.format.description == "PDF"` 的分派**（0x100975ea8 在 `stubmap.json` 里绑定为 `$ss27_stringCompareWithSmolCheck__9expectingSbs11_StringGutsV_ADs01_G16ComparisonResultOtF`）。

### 4.5 段 4：PDF 分支（0x100036078..0x1000360f8）

```
100036078  ldrsw x8,[x25,#0x6c]        ; EbookReaderView 第 27? 字段（偏移 [meta+0x6c]）
10003607c  ldr q0,[x24,x8]             ; 读 16 字节 = 一个 SwiftUI.State<T>
100036094  bl 0x1000260c8              ; State<…> 的元数据
1000360a0  bl 0x1009740e4              ; State.wrappedValue.getter
1000360a4  ldr x21,[x19,#0x2a0]        ; 取出其中的 Int（页数/上限）
1000360b0  bl 0x10002d448              ; 构造一个带 ctx 捕获的对象（把若干 State 快照进去）
1000360b8  ldr x8,[x1,#0x28]
1000360bc  cbz x8,0x1000360f8
1000360c4  cmp x21,#0x1
1000360c8  csinc x2,x21,xzr,gt         ; x2 = max(x21,1)
1000360d0  mov x1,x27                  ; pageIndex
1000360d4  bl 0x1001a5010              ; 0x1001a5010：index/count → 0…1 的 Double（含边界钳位）
1000360e4  blr x28                     ; 通过返回的函数指针写回
1000360f0  bl 0x100043bfc              ; 兜底：再写一次 State（82 条，0x100043bfc）
```

### 4.6 段 5：非 PDF 分支（0x100036104..0x100036334）

同样从 ctx 读 `EbookReaderView` 的若干 `State`（`[meta#0x74]`、`[meta#0xdc]`、`[meta#0x4c]`…），与 `pageIndex` 做 `Equatable` 比较（`0x10001b9c4` = 匿名结构 `{Int, Double, Double?, String}` 的 `==`，内部调 0x100975ea8）、按需写回 State。**不含任何 IO / 不调 0x100030164**。

### 4.7 段 6：进度钳位与写 State（0x100036338..0x100036430）

```
100036338  fcmp d8,#0.0
100036340  fcsel d0,d0(xzr),d8,ls       ; max(0, d8)
100036348  fmov d3,#1.0
10003634c  fcmp d0,d3
100036350  fcsel d8,d3,d0,gt            ; min(1, …)          → 钳位到 [0,1]
1000363b4  bl 0x1009740e4               ; State.wrappedValue.getter
1000363b8  str d8,[x19,#0x178]          ; 把钳位后的进度写进值里（值内偏移 0x18）
100036400  bl 0x1009740f0               ; State.wrappedValue.setter（第 1 次）
100036430  bl 0x100029a38               ; 结束访问/销毁临时值
```

### 4.8 段 7：取消旧 Task + 建新 Task（0x100036434..0x100036590）【关键】本轮关键出口

```
100036434  ldrsw x8,[x25,#0x7c]         ; EbookReaderView 字段偏移 0x7c（= 进度.md 记的 #27 _saveTask，16 字节 State<Task?>）
100036438  add x8,x24,x8
10003643c  ldp x9,x28,[x8]              ; 取 State<Task?> 的 16 字节
100036468  bl 0x1009740e4               ; State.wrappedValue.getter
10003646c  ldr x20,[x19,#0x80]          ; 旧 Task 句柄
100036470  cbz x20,0x1000364a0
100036494  bl 0x1009750bc               ; ScT6cancelyyF = Task.cancel()   【关键】取消上一次的保存任务
10003649c  bl 0x100977030               ; swift_release
1000364a4  bl 0x10097508c               ; （内部 stub，取到某对象后 blr [x8,#0x38]）
...
1000364e8  bl 0x10097505c ; 1000364f8 bl 0x100975050   ; MainActor 元数据 + MainActor.shared
100036514  bl 0x100026200                ; 取 MainActor 的 executor 见证表
10003653c  bl 0x100976ca0                ; swift_allocObject(0x100b218b0) → 新闭包 ctx
100036544  stp x20,x24,[x0,#0x10]        ; ctx 里存 (MainActor.shared, 见证表)
100036558  adrp x3,0x10097c000 ; add x3,x3,#0x810   ; x3 = 0x10097c810（async 函数指针结构）
100036564  mov x1,#0 ; 100036568 mov x2,x27 ; 10003656c mov x4,x22
100036570  bl 0x1000c8334                ; 【关键】建 Task（内部 0x1009770cc = swift_task_create）
100036574..10003658c  bl 0x1009740f0     ; 把新 Task 写回 State（_saveTask = task）
```
`0x1000c8334` 的 bl 目标里含 `0x1009770cc = swift_task_create`（stubmap 绑定），故它是 **Task 创建包装器**（`Task { @MainActor in … }`）。

## 5. 异步 Task 的落地：异步函数 `0x1000b67ec` → `0x10005b664` → `0x100049a6c` → `0x100030164`

### 5.1 async 函数指针 0x10097c810 → `0x1000b67ec`

读文件（fileoff = va-0x100000000）`0x10097c810` 起的 8 字节：`dc9f73ff 20000000`，首 4 字节小端 `0xff739fdc`（有符号 -0x8c6024）。Swift 的 async function pointer 记录是「相对自身地址的 int32 偏移」：
`0x10097c810 - 0x8c6024 = 0x1000b67ec`。

```
1000b67ec  orr x29,x29,#0x1000000000000000     ; async 函数序言标记
1000b6810  bl  0x1000a1a40                     ; EbookReaderView 元数据
1000b6824  ldp x21,x23,[x20,#0x10]             ; ctx+0x10 = (MainActor.shared, 见证表)
1000b682c  ldr w0,[0x10097c80c]
1000b6830  bl  0x1009770c0                     ; swift_task_alloc
1000b6844  stp x22,x9,[x0]                     ; 挂 (async 上下文, resume 函数 0x1000c63ac)
1000b6848  add x3,x20,x24
1000b6870  b   0x10005b664                     ; 【关键】唯一尾调（全 asm 中 `b 0x10005b664` 只此 1 处）
```

### 5.2 `0x10005b664`（async 主体，0xb8 字节）

```
10005b67c  str x3,[x22,#0x10]        ; 存下 swift_task_create 传进来的捕获区指针
10005b684  bl  0x100975a7c           ; ContinuousClock 元数据
10005b6a0  bl  0x1009770c0           ; swift_task_alloc
10005b6ec  bl  0x100975008           ; MainActor.unownedExecutor
10005b6fc..10005b718  swift_task_switch(resume=0x10005b71c)  ; 切到 MainActor 执行器
```

`0x10005b71c`（切回来后的续体）：

```
10005b734  bl  0x100975fa4           ; ContinuousClock.continuous
10005b740  ldp w9,w0,[0x10097d418]
10005b750  bl  0x1009770c0           ; swift_task_alloc
10005b760  stp x22,x8,[x0]           ; (ctx, resume 0x10005b7a0)
10005b768  mov x8,#0xd3b20000 ; movk x8,#0x5b59,lsl32 ; movk x8,#0x6f0,lsl48
10005b778  mov x0,x8                 ; x0 = 0x06f05b59d3b20000 = 5e17 attoseconds = 0.5 秒
10005b78c  ldr x5,[sp]
10005b790  br  x5                    ; 调「睡眠」的 async 函数指针
```

`0x10005b7a0`（睡眠结束续体）：

```
10005b7d0  bl  0x1009770d8           ; swift_task_dealloc
10005b7f4  blr x8                    ; 调用操作闭包
10005b7fc  add x0,x0,#0x7e8 → 0x1000c67e8
10005b804  b   0x10005b824 → b 0x100977114   ; swift_task_switch(resume=0x1000c67e8)
```

`0x1000c67e8` 的全文只有一条：`1000c67e8: b 0x10005b83c`。

### 5.3 `0x10005b83c`：0.5 秒后，未取消则调 `0x100049a6c`

```
10005b850  ldr x0,[x22,#0x30]
10005b854  bl  0x100977030           ; swift_release
10005b858  bl  0x1009750d4           ; ScT…isCancelled = Task.isCancelled
10005b85c  tbnz w0,#0x0,0x10005b868  ; 已取消 → 跳过
10005b860  ldr x20,[x22,#0x10]       ; x20 = 4.8 段 Task 的捕获区（EbookReaderView 拷贝）
10005b864  bl  0x100049a6c           ; 【关键】落盘/进度函数
10005b868  bl  0x1009770d8           ; swift_task_dealloc
10005b870  ldr x0,[x22,#0x8] ; … br x0 ; 返回上层 async frame
```

### 5.4 `0x100049a6c` → `0x100030164`（0x100049d84..0x100049d94）

```
100049d84  ldrb w8,[x19,#0x8]        ; 一个 Optional/Bool 标志
100049d88  fmov d0,#1.0              ; 进度参数 d0 = 1.0
100049d8c  tbnz w8,#0x0,0x100049d98  ; 标志为真 → 跳过
100049d90  mov x20,x24               ; x20 = 闭包上下文（EbookReaderView 拷贝）
100049d94  bl  0x100030164           ; 【关键】按 Book.format 分派的进度函数
```
`0x100030164`（268 条，头部）：
```
100030180  mov x19,x20
100030184  bl  0x10002fe8c           ; 页数
100030188  fmov d8,xzr
10003018c  cmp x0,#0x1 ; b.lt 0x100030568
100030194  bl  0x1001bf3b0           ; Book 元数据
10003019c  ldrsw x8,[x0,#0x5c] ; ldrb w8,[x19,x8]   ; Book.format
```
——与补证 2（第 130b 轮）已定性的一致：**格式分派进度函数，PDF 分支 `(index+1)/pageCount` 钳位 [0,1]**。

**因此补证 16 里 0x100030164 的「9 个调用点、7 个函数」中的 `func.100049a6c`（调用点 0x100049d94），现在已经通过本轮找到的 onMove 闭包链接上了。**

## 6. 判定：onMove 是否写进度

### 6.1 结论

**写。** 但分两层，且都带条件：

| 层 | 位置 | 性质 | 条件 |
|---|---|---|---|
| 直接层 | `0x100035ed4` 段 4/5/6 | 只写 SwiftUI `@State`（`0x1009740f0` = `State.wrappedValue.setter`，4 次；配套 getter 6 次），以及把 progress 钳位到 [0,1] | 页号合法、Double 有限 |
| 落盘层 | 段 7 `bl 0x1000c8334` → async `0x1000b67ec` → `0x10005b664` → 睡眠 0.5s → `0x10005b83c` → `bl 0x100049a6c` → `bl 0x100030164` | 进入进度写入链（补证 2 已证 `0x100049a6c` 内含 JSON 落盘与 onProgressChange 回调） | `Task.isCancelled == false` |

### 6.2 两个构造点的行为差

| 构造点 | 所在父视图 body | onMove 值 | 结果 |
|---|---|---|---|
| `func.10005e498` | `EbookPreviewView`（元数据访问器 `0x1000b7a60`，descriptor 0x1009d7e5c） | `(0x100026be8, nil)` = `ret` 空闭包 | **页变不写进度** |
| `func.100034a64` | `EbookReaderView`（元数据访问器 `0x1000a1a40`，descriptor 0x1009d7d74） | `(0x1000b6730, ctx@0x100b21888)` | **页变 → @State → 0.5s 后异步落盘** |

⇒ 补证 16 的「无边」结论在本轮被**向下修正**：`PDFView 页变 → changed → 0x10007ac58 → block → 0x1000a0c2c → 0x10007b0c8 → onMove` 这一串内部确实没有进度写入，但 **onMove 闭包体本身通向了 0x100030164**，整条链接上了。唯一例外是 `EbookPreviewView` 用空闭包的那一份实例。

### 6.3 完整调用链总表（本轮闭合，逐跳有地址）

| # | 从哪里 | 到哪里（地址） | 指令/依据 |
|---|---|---|---|
| 1 | PDFView 页变 | `changed` 0x10007b3f4 | 补证16 3.1 节 |
| 2 | changed | 0x10007ac58 | `bl 0x10007ac58` |
| 3 | 0x10007ac58 | block 0x1001ffa5c → 闭包转发 0x1000a0c2c | 补证16 4.x/3.4 节 |
| 4 | 0x1000a0c2c | 0x10007b0c8（异步体） | 补证16 6 节 |
| 5 | 0x10007b0c8 | `blr x19` = `self+0xd78` 闭包，参数 (pageIndex, pageCount) | 补证16 6.6 节 0x10007b3d0 |
| 6 | onMove 闭包 | (0x1000b6730, ctx) → thunk → 0x100035e34 | 本报告 2.3 / 3.2 / 3.3 |
| 7 | 0x100035e34 | 0x100035ed4（唯一动作） | 0x100035ebc `bl 0x100035ed4` |
| 8 | 0x100035ed4 | 写 `@State`（4 次 setter） | 0x1009740f0 |
| 9 | 0x100035ed4 | Task: `swift_task_create` | 0x100036570 `bl 0x1000c8334` |
| 10 | async fn 指针 0x10097c810 | 0x1000b67ec | 相对偏移 0xff739fdc |
| 11 | 0x1000b67ec | 0x10005b664 | 0x1000b6870 `b 0x10005b664`（全 asm 仅 1 处） |
| 12 | 0x10005b664 | 0x10005b71c（MainActor 切换后） | 0x10005b6fc/0x10005b718 `swift_task_switch` |
| 13 | 0x10005b71c | 睡眠 0.5 秒 → 0x10005b7a0 | 0x10005b768 常数 0x06f05b59d3b20000 |
| 14 | 0x10005b7a0 | 0x1000c67e8 → `b 0x10005b83c` | 0x10005b7fc/0x10005b804 |
| 15 | 0x10005b83c | `Task.isCancelled` 假则 `bl 0x100049a6c` | 0x10005b858 / 0x10005b864 |
| 16 | 0x100049a6c | `bl 0x100030164`（d0=1.0，x20=ctx） | 0x100049d88 / 0x100049d94 |

## 7. 本轮闭合

1. **ReadOnlyPDFView 的构造点全找到 2 个**：`func.100034a64`（EbookReaderView body）与 `func.10005e498`（EbookPreviewView body），依据 = 元数据访问器 `0x1000b66e8` 的 13 个调用点里只有这 2 个连续用 `[meta+0x24]…[meta+0x3c]` 写满 5..11 号字段（动态槽公式 metadata + 0x10 + 4*index，index=11 → 0x3c = onMove）。
2. **onMove 有两种赋值**：`{ _, _ in }`（`0x100026be8`，`ret`）与真闭包 `(0x1000b6730, ctx)`。
3. **onMove 闭包体 = `0x100035e34`**（40 条指令全文，3.4 节），经 thunk `0x1000b6730` → 适配器 `0x1000ac5a0` → `0x100035e34`。
4. **闭包体的唯一动作 = `bl 0x100035ed4`**（440 条指令），它做：页号/进度合法性 → Book.format 字符串 `"PDF"` 分派 → 读多个 `@State` → 进度钳位 [0,1] → 写 `@State` → 取消旧 `_saveTask` 并 `swift_task_create` 新 Task。
5. **异步链闭合**：`0x10097c810`（async 函数指针）→ `0x1000b67ec` → `0x10005b664`（swift_task_switch 到 MainActor）→ `0x10005b71c`（ContinuousClock + 0.5s 睡眠）→ `0x10005b7a0` → `0x1000c67e8`(`b 0x10005b83c`) → `Task.isCancelled` 否 → **`bl 0x100049a6c`** → **`bl 0x100030164`**（按格式分派进度）。
6. **补证 16「未证实 C」的 onMove 闭包体已拿到**：`0x100035e34` + `0x100035ed4`。
7. **命名**：`0x1000a1a40` = `EbookReaderView` 元数据访问器；`0x1000b7a60` = `EbookPreviewView` 元数据访问器；`0x1001bf3b0` = `Book` 元数据访问器；`0x1000b66e8` = `ReadOnlyPDFView` 元数据访问器。

## 8. 本轮未证实及已查范围

**未证实 A：`0x100035ed4` 里 `0x10002d448` / `0x100043bfc` / `0x10001b9c4` 的具体语义与 `0x10003508c`（stub）的身份。**
- 已查：三者头部反汇编（`0x10002d448` 分配一块对象并拷 6 组 16 字节；`0x100043bfc` 82 条只做 `State` 读写；`0x10001b9c4` 63 条是 `{Int,Double,Double?,String}` 的 `==`）；`0x10097508c` 不在 `stubmap.json` 1860 条里。
- 未做：三者的完整调用链与字段命名。

**未证实 B：PDF 分支（0x100036078..0x1000360f8）里 `blr x28` 与 `0x10002d448` 返回的两个指针（x0=fn，x1=带 +0x28 字段的对象）到底是什么对象。**
- 已查：`0x10002d448` 的分配 0x110 字节、拷 `[x20+meta#0xcc]` 起 6 组 16 字节（State 快照）并调用 `0x100976e98`（swift_getKeyPath）/`0x10097709c`（swift_storeEnumTagMultiPayload）/`0x1009740d8`（State.init(wrappedValue:)）；`0x1001a5010` 是 index/count→Double 的钳位计算（`scvtf d0,x8`）。
- 未做：该对象的类名/类型名（要解 0x1000260c8 的 descriptor）。

**未证实 C：非 PDF 分支（0x100036104..0x100036334）写的到底是哪个 `@State`。**
- 已查：分支用到的 ctx 偏移 `0x74`/`0xdc`/`0x4c`/`0x2a0`/`0x310` 与 `0x1009740e4/f0`（State getter/setter）的调用次序已列。
- 未做：`EbookReaderView` 70 字段的名字表逐项对照（本轮只用到元数据偏移，没有解字段名）。

**未证实 D：`EbookPreviewView` 那个空闭包实例在业务上何时被用。**
- 已查：`func.10005e498` 的 body 里 onMove 明确写 `(0x100026be8, nil)`（0x10005e740）。
- 未做：`func.10005e498` 的调用者（谁创建 EbookPreviewView）。

**已查范围（负结果，明确列出）**
- `0x100035e34`（40 条）：0 次 IO / 0 次 objc_msgSend / 0 次 0x100030164。
- `0x100035ed4`（440 条）：共 45 条 `bl`（28 个唯一目标，逐个核过，无 `0x100030164`、无 SwiftData `save`、无 `ReaderProgressWriter`）+ 3 条 `blr`（0x1000360e4、0x100036100 调 0x10002d448 返回的函数指针；0x1000364c4 调 `0x10097508c` 返回对象的 vtable[0x38]）；唯一外部「写」是 4 次 `SwiftUI.State.wrappedValue.setter`（0x1009740f0）和 1 次 `swift_task_create`（0x1009770cc）。
- `0x10005b664`（0xb8 字节）：`b 0x10005b664` 全 asm 仅 1 处（0x1000b6870），即该 async 主体只服务本 Task。

