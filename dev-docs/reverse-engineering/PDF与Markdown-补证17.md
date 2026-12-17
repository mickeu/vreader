# PDF 与 Markdown 补证 17：ReadOnlyPDFView.onMove 闭包体专项（第 158 轮）

> 轮次：158。素材：`/tmp/txtr/full.asm`（全量反汇编）、`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳，VA = 0x100000000 + fileoff）、`/tmp/txtr/funcstarts.json`（函数边界）、`/tmp/txtr/fieldmd.txt`。
> 目标：拿到 `ReadOnlyPDFView.onMove: (Int, Int) -> Void` 的闭包体（fn 指针 + 前 40 条指令），判定它是否写阅读进度。
> 上游结论（补证 16）：`PDFView 页变 → changed(0x10007b3f4) → 0x10007ac58 → block 0x1001ffa5c → 0x1000a0c2c → 0x10007b0c8 → blr x19(self+0xd78 闭包) = onMove(pageIndex, pageCount)`；前 7 个函数约 600 条指令已穷举，内部 0 条进度写入边；唯一未闭合的一跳是 onMove 闭包体。
> 规则：每条结论给地址 + 指令原文；证不实的进「本轮未证实及已查范围」。
> （流式落盘：先写已确认的骨架，随查随补。）

## 0. 结论速览（先写，随后逐节给依据）

1. **找到了 `ReadOnlyPDFView` 的两个构造点**（都是 SwiftUI 视图 body 里的成员逐一初始化）：`func.10005e498`（0x10005e498）与 `func.100034a64`（0x100034a64）。二者都用 ReadOnlyPDFView 元数据访问器 `0x1000b66e8` 取元数据，再按「metadata + 0x10 + 4*index」的字段偏移向量逐个写 12 个字段（详表见第 2 节）。
2. **构造点 A（func.10005e498）把 onMove 写成空闭包**：`stp x9, xzr, [x8]`，x9 = `0x100026be8`（`ret`，见第 3.1 节）、ctx = xzr（nil）。即该处传的是 `{ _, _ in }`（**什么都不做**）。
3. **构造点 B（func.100034a64）把 onMove 写成 `(fn=0x1000b6730, ctx=allocObject(0x100b21888))`**（0x100034f40..0x100034f50）。`0x1000b6730` 是一层闭包上下文适配 thunk：
   `adrp x2,0x100035000; add x2,x2,#0xe34; b 0x1000ac5a0` → 0x1000ac5a0 把 x20（闭包上下文）按头部大小上调后 `br x3` 到 **`0x100035e34`**（见第 3.2/3.3 节）。
4. **onMove 闭包体 = `0x100035e34`（40 条指令，0x100035e34..0x100035ed0）**，完整反汇编见 3.4 节：它只做「读 ctx 里捕获的 16 字节值 → 在栈上拼一个 4 字结构 → `bl 0x100035ed4`」。**它自己不写进度**，全部动作在 440 条指令的 `0x100035ed4` 里（正在定性，见第 4 节）。
5. 另一条支路：`onLocationProvider/onToggleControls/onReady/onEndAttempt` 也在这个构造点里被写成 4 个闭包（第 2.3 节表格）。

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
10005e740  stp x9,xzr,[x8]            ; ★ onMove = (0x100026be8, nil)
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
100034f50  stp x9,x24,[x8]                           ; ★ onMove = (0x1000b6730, ctx=x24)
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
100035ea0  str x21,[sp,#0x10]      ; ★ 结构第 1 字 = pageIndex
100035ea4  strb w8,[sp,#0x28]      ; 旗标 1
100035ea8  movi.16b v0,#0x0
100035eac  stp q0,q0,[sp,#0x30]    ; 32 字节清零
100035eb0  strb w8,[sp,#0x50]      ; 旗标 1
100035eb4  add x0,sp,#0x10         ; x0 = &栈上结构
100035eb8  mov x20,x19             ; 还原闭包上下文的 x20
100035ebc  bl  0x100035ed4         ; ★ 唯一动作：调 440 条指令的分派函数
100035ec0  ldp x29,x30,[sp,#0x80]
100035ec4  ldp x20,x19,[sp,#0x70]
100035ec8  ldp x22,x21,[sp,#0x60]
100035ecc  add sp,sp,#0x90
100035ed0  ret
```

**要点**：闭包体自身 0 次进度写入、0 次 objc_msgSend、0 次文件 IO；它只把 (pageIndex, pageCount) 与 ctx 里捕获的 16 字节值一起打包，交给 `0x100035ed4`。

（以下各节随查随补。）
