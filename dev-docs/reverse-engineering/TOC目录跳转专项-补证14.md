# TOC 目录跳转专项 · 补证 14（第 330 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证13.md`（第 322 轮）§6「未证实」U-1..U-7。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（唯一可信）。反汇编：`/tmp/txtr/full.asm`（列序：地址\t助记符\t操作数，漏所有 ret 行）。
> 本轮脚本前缀 `r330_`，全部在 `/tmp/txtr/`。

## 轮次与时间

- 轮次：第 330 轮（TOC 目录跳转专项 补证 14）。
- 主攻（两件，取自本轮任务书）：
  1. **U-3**：`0x100035ed4`（`onMove` 本体，fn `0x100035ed4..0x1000365b4`，size 0x6e0，439 条非 ret 指令）内部全语义逐块归档。
  2. **U-5**：LPV 三个真闭包实体 `0x1000c667c`（`b 0x1000c2eb0`）、`0x1000c288c`（`b 0x1000c2a94`）、`0x1000c2890` 各自本体反编译。

## 0. 结论先行

| # | 项 | 结论 | 关键地址 |
|---|---|---|---|
| 1 | **onMove 三护栏** | `guard loc.index >= 0`（`tbnz x27,#0x3f`）→ `guard loc.index < view.pageCount`（`bl 0x10002fe8c`，该函数本体已确认是 `EbookReaderView.pageCount`）→ `guard !loc.fraction.isNaN/isInf`（清符号位后 `cmp #0x7fefffffffffffff; b.gt`）。三者任一不过直接 `b 0x100036590`（尾声）。 | §1.2 |
| 2 | **格式门（PDF）** | `bl 0x1001bf3b0` = **`Book` 元数据访问器**（描述符 `0x1009d8f2c`，27 字段）；`ldrsw x8,[x0,#0x5c]` = 槽位 19 = **`Book.format`**；`ldrb w8,[x24,x8]` = `view.book.format.rawValue`（`EbookReaderView.book` 是字段 0，偏移 0，故无需 `add`）。枚举 0..5 映射 smol 串 `"TXT"`(0)/空(1)/`"EPUB"`(2)/`"MD"`(3)/`"MOBI"`(4)/`"AZW"`(5)/`"AZW3"`(其它)，再 `_stringCompareWithSmolCheck(lhs, "PDF")`；**rawValue==1 不做比较直接进 A 段**（其余分支的常量串比较恒 false）⇒ `rawValue 1 ⟺ PDF`（推断）。 | §1.3 |
| 3 | **A 段（PDF 分支）** | 读 `view._pageCount`（`State<Int>`，字段 23，槽 `md+0x6c`）→ `wrappedValue`；`bl 0x10002d448` 用 `view._searchReturnWindow`（字段 47，0x38 B）建一个 0x110 B 对象并返回闭包 `(fn 0x10002d510, ctx obj+0x70)`；`ldr x8,[ctx,#0x28]` 非空时 `bl 0x1001a5010(0, loc.index, max(pageCount,1))` = **进度增量限流判据（\|累计 Δ\| < 6.0 → true）**，再 `blr x28`；返回值为 0 时调 `0x100043bfc`（把 `view._state` 的一段快照走 State 语义重建一次）。 | §1.4 |
| 4 | **B 段（就绪门）** | `view._readerReady`（字段 25，`State<Bool>`，槽 `md+0x74`）必须为 `1`；随后把 `view._state`（字段 15，槽 `md+0x4c`）的 0x68 B 快照与 `EbookLocation` 逐字段比较（`bl 0x10001b9c4`：+0 index、+8 Double、+0x18 标志位、+0x10 Double）；**不等则把 `_openingPageHasChanged`（字段 51，槽 `md+0xdc`）置 true**。 | §1.5 |
| 5 | **C 段（fraction 夹取 + state 装配）** | `fcmp d8,#0.0; fcsel d0,d0(=0),d8,ls` + `fmov d3,#1.0; cmp d0,d3; fcsel d8,d3,d0,gt` ⇒ **`fraction = min(max(fraction, 0.0), 1.0)`**（`d8` 就是 `loc.fraction`）。 | §1.6 |
| 6 | **D 段（保存任务）** | 读 `view._saveTask`（字段 27，槽 `md+0x7c`，`State<Task…>`）：旧值非空 → `0x1009750bc`（`$sScT6cancelyyF` = `_Concurrency.Task.cancel()`）+ `swift_release`；再用 `bl 0x10097508c`（`$sScPMa`）取其元数据、`VWT+0x38 storeEnumTagSinglePayload(buf,1,1)` 把 alloca#2 置空；`bl 0x100029670`（`VWT+0x10 initializeWithCopy`）把整份 `EbookReaderView` 拷进 x23；`MainActor.shared` + witness + `swift_allocObject` 建闭包上下文，`bl 0x10002962c`（`VWT+0x20 assignWithCopy`）写入；`bl 0x1000c8334(0,0,alloca#2,0x10097c810,ctx)` 启动任务，结果经 State setter 写回 `view._saveTask`。 | §1.7 |
| 7 | **LPV.onReady 闭包** | `0x1000c667c` → `0x1000c2eb0`（`mov w0,#1`，把常量 1 灌成实参）→ 闭包体 `0x1000c2eb8` → 捕获类型是 **`EbookPreviewView`**（md 访问器 `0x1000b7a60`，描述符 `0x1009d7e5c`，8 字段）→ `bl 0x10005e7d0(view, true)` = **`previewView._ready = true`**（字段 7，槽 `md+0x2c`，`State<Bool>` setter `0x1009740f0`）。 | §2.1 |
| 8 | **LPV.onNavigate 闭包** | `0x1000c288c` → `0x1000c2a94`（本体 0x40 B）→ `bl 0x10005e840`（0x86c B，`EbookPreviewView` 的方法；x0=实参、x20=&捕获的 EbookPreviewView）。 | §2.2 |
| 9 | **LPV.onError 闭包** | `0x1000c2890` 是重抽象跳板：`x2=0x1000b7a60`(EbookPreviewView md 访问器)、`x3=0x10005f0ac`，`b 0x1000c2ad4`；`0x1000c2ad4` 解析 md、算内联偏移后 `blr x3`（x2 = &捕获的 EbookPreviewView）⇒ **`0x10005f0ac(arg0, arg1, previewView)`**。 | §2.3 |
| 10 | **三闭包共同结论（重要）** | LPV 的三个「真闭包」捕获的**不是** `LocalPublicationView`，而是 **`EbookPreviewView`** 值（三处都在闭包体里 `bl 0x1000b7a60` 拿 `EbookPreviewView` 元数据并算内联偏移）。⇒ 这三个回调在语义上是「预览视图的就绪/导航/错误」处理器，挂在 LPV 的 `onReady/onNavigate/onError` 字段上。**构造侧同样证实**：LPV 构造现场 `0x10005c9b4` 里 `10005cce0 bl 0x1000b7a60`、`10005d538 adrp x20→0x1000b7a60`，随后 7 个 `swift_allocObject`（`0x100b22108/130/158/180/1a8/1d0/1f8`）都用 `assignWithCopy(x2=EbookPreviewView md)` 把 `EbookPreviewView` 塞进上下文，其中 #1/#2 分别落到槽 `[x19,#0xc8]`/`[x19,#0xd0]`（= onReady/onNavigate 的 ctx）。 | §2.1–§2.5 |

---

## 1. `0x100035ed4`（onMove 本体）逐块归档

### 1.1 方法与已解析的调用目标

- `r326_dump.py 0x1000355ed4 0x1000365b4` → `r330_onmove.txt`（439 行 = 440 指令 − 1 条 ret；`ret` 在 `0x1000365b0`，原字 `d65f03c0`）。
- `r330_ann.py` 对新写的 dump 做符号标注：`bl 0x…` 目标 → `stubmap.json` / GOT thunk 解绑定名 / `r176_fstarts` 判定。
- 元数据访问器 / 字段槽判定按本轮规则：**槽位 i 在 `md + 0x10 + 4*i`**（本类型 `FieldOffsetVectorOffset = 2`，即 FOV 基址 `md + 8*2 = md+0x10`）。

已解析的关键目标（全部为本轮实测）：

| 地址 | 形态（原文/依据） | 语义 |
|---|---|---|
| `0x1000a1a40` | `adrp x1,0x100b6e000; add x1,#0x7b8; adrp x2,0x1009d7000; add x2,#0xd74; b 0x10002aad8` | **`EbookReaderView`** 元数据访问器（描述符 `0x1009d7d74`，flags `0x00010051`，**70 字段**） |
| `0x1001bf3b0` | `adrp x1,0x100b73000; add x1,#0x880; adrp x2,0x1009d8000; add x2,#0xf2c; b 0x10002aad8` | **`Book`** 元数据访问器（描述符 `0x1009d8f2c`，**27 字段**，`FieldOffsetVectorOffset=2`） |
| `0x1000b7a60` | `adrp x1,0x100b6f000; add x1,#0xba8; adrp x2,0x1009d7000; add x2,#0xe5c; b 0x10002aad8` | **`EbookPreviewView`** 元数据访问器（描述符 `0x1009d7e5c`，**8 字段**） |
| `0x1000260c8` | 本体 0x44 B：`ldr x0,[x0]; cbnz` → 空则 `ldr x9,[x1]; add x0,x1,w9,sxtw; mov x1,(x9>>32); bl 0x100976f40(swift_getTypeByMangledNameInContext2)` → `str x0,[x19]` | **符号引用/被 mangle 的类型 → 元数据**（带缓存槽：x0 = 缓存槽地址，x1 = 记录地址 `{rel32, len}`） |
| `0x1009740e4` / `0x1009740f0` | stubmap：`$s7SwiftUI5StateV12wrappedValuexvg` / `…xvs` | `SwiftUI.State.wrappedValue` 的 **getter / setter**（getter 结果走 x8 间接返回） |
| `0x1009726ca0`→`0x100976ca0` | stubmap：`swift_allocObject` | 分配对象（闭包上下文/盒） |
| `0x100976d00` | stubmap：`swift_bridgeObjectRelease` | 释放字符串对象 |
| `0x100975ea8` | stubmap：`_$ss27_stringCompareWithSmolCheck__9expectingSbs11_StringGutsV_ADs01_G16ComparisonResultOtF` | 小串字符串比较（`String == "字面量"` 的编译器降级） |
| `0x100b19f28` | 槽解码 `('bind','___chkstk_darwin')` | 变长栈探测；紧接 `sub x23,sp,align(VWT.Size)` 型 alloca |
| `0x100029670` | `mov x0,#0; blr x2`(取 md) → `ldr x8,[md-8]; ldr x8,[x8,#0x10]` | `VWT+0x10 = initializeWithCopy`，外层签名 **(x0=src, x1=dst, x2=md 访问器)** |
| `0x10002962c` | 同上，`ldr x8,[x8,#0x20]` | `VWT+0x20 = assignWithCopy`，**(x0=src, x1=dst, x2=md 访问器)** |
| `0x100029c5c` | `bl 0x1000260c8(x2,x3)` → `ldr x8,[x8,#0x10]` | `VWT+0x10`，**(x0=src, x1=dst, x2=缓存槽, x3=记录)** |
| `0x100029a38` | `bl 0x1000260c8(x1,x2)` → `ldr x8,[x8,#0x8]` | `VWT+0x08`（`initializeBufferWithCopyOfBuffer` 位），**(x0=dst 侧缓冲, x1=缓存槽, x2=记录)** |
| `0x100028350` | 逐段拷贝 0x41+ B 结构（`ldr q0`/`ldr x8,+0x10`/`ldrb +0x18`/`ldp +0x20`/`ldr q0,+0x30`/`ldrb +0x40`），末尾 `mov x0,x8(=src+0x28); bl 0x100976d18` | **复制一个 0x48 B 结构体（并把 +0x28 的引用计数 +1，`0x100976d18 = swift_bridgeObjectRetain`）** |
| `0x1000283a8` | `ldr x0,[x0,#0x28]; bl swift_bridgeObjectRelease` | 释放上述结构的 +0x28 字段（对应 0x1009740f0 之后的收尾） |
| `0x10002aa54` | `ldr x0,[x0,#0x38]; bl rel` + `ldr x0,[x0,#0x58]; bl rel` | 析构（释放 +0x38 / +0x58 两个字段） |
| `0x10002fe8c` | 见 §1.2 细则 | **`EbookReaderView.pageCount`**（PDF 走 `_pageCount` State，否则走 `_publication`） |
| `0x10001b9c4` | 见 §1.5 细则 | **结构体 × `EbookLocation` 的相等判据** |

### 1.2 P 段（序言 + 栈分配）与 G1 段（三道护栏）`0x100035ed4..0x100035fa4`

原文（节选，逐条）：

```
100035ef8  mov x19, sp              ; x19 = 临时区基址（后面所有 [x19,#…] 都是帧内临时）
100035efc  mov x24, x20             ; x24 = 闭包上下文内联值 = &EbookReaderView 副本
100035f00  mov x26, x0              ; x26 = 实参 = EbookLocation*
100035f04  mov x0, #0x0
100035f08  bl  0x1000a1a40          ; EbookReaderView 元数据 → x25
100035f0c  mov x25, x0
100035f10  ldur x21, [x0, #-0x8]    ; x21 = VWT
100035f14  ldr x22, [x21, #0x40]    ; x22 = VWT.Size
100035f1c/20  ldr x16,[0x100b19f28] ; ___chkstk_darwin
100035f24  blr x16
100035f28  mov x8, sp
100035f2c  add x9, x22, #0xf
100035f30  and x9, x9, #0xfffffffffffffff0
100035f34  sub x23, x8, x9          ; alloca#1 : VWT.Size(EbookReaderView) 字节
100035f38  mov sp, x23
100035f3c  adrp x0, 0x100b6e000 ; add x0,#0x2f0   ; x0 = 0x100b6e2f0（缓存槽）
100035f44  adrp x1, 0x10097b000 ; add x1,#0x470   ; x1 = 0x10097b470（记录 → 名 "ScPSg"）
100035f4c  bl  0x1000260c8          ; → x0 = 该类型元数据
100035f50  ldur x8, [x0, #-0x8]     ; VWT
100035f54  ldr x9, [x8, #0x40]      ; Size
100035f60/64  ldr x16,[0x100b19f28] ; ___chkstk_darwin
100035f68  blr x16
100035f6c  mov x9, sp
100035f70  sub x28, x9, x8          ; alloca#2（x28）
100035f74  mov sp, x28
100035f78  ldr x27, [x26]           ; x27 = loc.index
100035f7c  tbnz x27, #0x3f, 0x100036590   ; ★护栏1：index < 0 → 退出
100035f80  mov x20, x24             ; swiftself = &EbookReaderView
100035f84  bl  0x10002fe8c          ; x0 = pageCount
100035f88  cmp x27, x0
100035f8c  b.ge 0x100036590         ; ★护栏2：index >= pageCount → 退出
100035f90  ldr d8, [x26, #0x8]      ; d8 = loc.fraction（Double）
100035f94  fmov x8, d8
100035f98  and  x8, x8, #0x7fffffffffffffff   ; 清符号位
100035f9c  mov  x9, #0x7fefffffffffffff       ; DBL_MAX
100035fa0  cmp  x8, x9
100035fa4  b.gt 0x100036590         ; ★护栏3：|fraction| > DBL_MAX（NaN/±Inf）→ 退出
```

**`0x10002fe8c`（= `EbookReaderView.pageCount`）要点（本轮实测）**：
- `10002fea8 bl 0x1001bf3b0`（Book md）→ `10002feac ldrsw x8,[x0,#0x5c]`（Book 字段 19 `format`）→ `10002feb0 ldrb w8,[x20,x8]`（x20 = swiftself = `&EbookReaderView`，因 `book` 在偏移 0）。
- 与 onMove **同一套** 0..5 smol 串梯形 + 与 `"PDF"` 比较；命中 `"PDF"` 时：`10002ff6c..10002ffa4` 取 `EbookReaderView._pageCount`（`ldrsw x8,[md,#0x6c]` = 字段 23）→ `State.wrappedValue.getter` → `ldur x0,[x29,#-0xc0]`（= Int）返回。
- 未命中时走 `10002ffa8..`：取 `EbookReaderView._publication`（`ldrsw x8,[md,#0x3c]` = 字段 11，见下「更正 C1」）→ State getter → `bl 0x100029538` → 按其结果分支，最终也落到 `0x10003014c` 返回一个指针/整数。

⇒ onMove 的前两道护栏语义 = **`guard loc.index ∈ [0, view.pageCount)`**；第三道 = **`guard loc.fraction.isFinite`（非 NaN/非 ±Inf）**。

### 1.3 G2 段（格式门 = PDF）`0x100035fa8..0x100036074`

```
100035fa8  mov x0, #0x0
100035fac  bl  0x1001bf3b0          ; Book 元数据
100035fb0  ldrsw x8, [x0, #0x5c]    ; 槽 (0x5c-0x10)/4 = 19 → Book.format 的字节偏移
100035fb4  ldrb w8, [x24, x8]       ; ★ view.book.format.rawValue（EbookReaderView.book 偏移 0）
100035fb8  cmp w8, #0x2
100035fc4  b.le 0x100035fe4         ; ≤2 → 0/1/2
100035fc8  cmp w8, #0x4
100035fcc  b.gt 0x100035ffc         ; >4 → 5 或其它
100035fd0  cmp w8, #0x3
100035fd4  b.ne 0x100036034         ; ==4 → "AZW3" 分支
100035fd8  mov x20, #-0x1e00000000000000   ; 0xE2…（smol 长度标记 2）
100035fdc  mov w0, #0x444d                 ; 小端字节 'M','D' → "MD"
100035fe0  b 0x100036050
100035fe4  cbz w8, 0x100036014             ; 0 → "TXT"
100035fe8  cmp w8, #0x1
100035fec  b.ne 0x100036024                ; 2 → "EPUB"
100035ff0  mov x0, #-0x1d00000000000000    ; 0xE3…（case 1：直接释放并跳到 0x100036078）
100035ff4  bl  0x100976d00                 ; swift_bridgeObjectRelease
100035ff8  b 0x100036078
100036014  mov x20, #-0x1d00000000000000 ; 0xE3…; mov w0,#0x5854; movk w0,#0x54,lsl16 → "TXT"
100036024  mov x20, #-0x1c00000000000000 ; 0xE4…; w0 = 0x5045 + 0x4255<<16 → "EPUB"
100036034  mov x20, #-0x1c00000000000000 ; 0xE4…; w0 = 0x4f4d + 0x4942<<16 → "M","O","B","I" = "MOBI"
100036044  mov x20, #-0x1d00000000000000 ; 0xE3…; w0 = 0x5a41 + 0x3357<<16 → "AZW3"
100036004  mov x20, #-0x1d00000000000000 ; 0xE3…; w0 = 0x5a41 + 0x0057<<16 → "AZW"
100036050  mov x1, x20
100036054  mov w2, #0x4450 ; movk w2,#0x46, lsl #16     ; 0x00464450 → "PDF"
10003605c  mov x3, #-0x1d00000000000000                ; 0xE3…（长度 3）
100036060  mov w4, #0x0                                 ; expecting = false
100036064  bl  0x100975ea8        ; _stringCompareWithSmolCheck
100036068  mov x28, x0
10003606c  mov x0, x20
100036070  bl  0x100976d00
100036074  tbz w28, #0x0, 0x100036104   ; 不相等 → 跳到 B 段
```

smol 串判读（半字节规则：末端 0xE0|len 标记在 pair 的高位寄存器）：`0xE3…`=长度 3、`0xE4…`=长度 4、`0xE2…`=长度 2；低 32 位按小端给出 ASCII 字节。
⇒ 枚举值 0..5 的字符串映射 = **0 "TXT" / 1 空串 / 2 "EPUB" / 3 "MD" / 4 "MOBI" / 5 "AZW" / 其它 "AZW3"**。

**关键事实：只有 rawValue == 1 能进 A 段（PDF 分支）**。
- rawValue 1 走 `100035ff0`：不构造任何 smol 串、不做比较，直接 `b 0x100036078`（A 段入口）。
- rawValue 0/2/3/4/5/其它 都走 `100036050..100036074`：拿各自的常量串与 `"PDF"` 做 `_stringCompareWithSmolCheck`；由于常量串必不等于 `"PDF"`，该比较在运行时恒为 false → `tbz w28,#0x0,0x100036104` 恒跳到 B 段。
- ⇒ **推断（依据同上）**：`Book.format.rawValue == 1` ⟺ `"PDF"`（即 PDF 是枚举第 1 个 case）；同一结论在 `0x10002fe8c` 的逐字节同构阶梯里再次出现（`10002fee4..10002feec` 同样对 w8==1 直接落到 `0x10002ff6c` 的 `_pageCount` 分支）。Swift 枚举 rawValue 是 Int 还是 String 未从 bin 内证实（列入未证实 U-10）。

> 事实补充：`0x10002fe8c` 里有**逐字节相同**的同一段梯形（`0x10002fea8..0x10002ff68`）。⇒ 这里是 Swift 编译器对 `book.format == .pdf` 的**内联展开**（同一表达式在两处各自内联）。

### 1.4 A 段（PDF 分支）`0x100036078..0x100036104`

```
100036078  ldrsw x8, [x25, #0x6c]   ; 槽 23 → EbookReaderView._pageCount（State<Int>）
10003607c  ldr q0, [x24, x8]        ; 拷 16 B 的 State<Int> 存储
100036080  str q0, [x19, #0x310]
100036084/88  adrp x0,0x100b6e000; add x0,#0xca8   ; 缓存槽 0x100b6eca8
10003608c/90  adrp x1,0x100989000; add x1,#0x5a0   ; 记录 0x1009895a0 = "02 0f 0e 13 00 79 53 69 47 00"（与字段 23 的 typeref 逐字节相同 ⇒ State<Int>）
100036094  bl 0x1000260c8
100036098  add x8, x19, #0x2a0      ; getter 结果缓冲
10003609c  add x20, x19, #0x310     ; self = &State 副本
1000360a0  bl 0x1009740e4           ; State.wrappedValue.getter
1000360a4  ldr x21, [x19, #0x2a0]   ; x21 = pageCount（Int）
1000360a8  add x0, x19, #0x310
1000360ac  mov x20, x24             ; swiftself = &EbookReaderView
1000360b0  bl 0x10002d448           ; → (x0 = fn 0x10002d510, x1 = ctx = 新对象+0x70)
1000360b4  mov x28, x0
1000360b8  ldr x8, [x1, #0x28]      ; ctx+0x28（可选字段）
1000360bc  cbz x8, 0x1000360f8      ; 空 → 只调闭包
1000360c0  mov x20, x1              ; swiftself = ctx
1000360c4  cmp x21, #0x1
1000360c8  csinc x2, x21, xzr, gt   ; x2 = max(pageCount, 1)
1000360cc  mov x0, #0x0             ; “代次/归属 id” = 0
1000360d0  mov x1, x27              ; x1 = loc.index
1000360d4  bl 0x1001a5010           ; → Bool（累计 Δ 的限流判据）
1000360d8  mov x20, x0
1000360dc  add x0, x19, #0x310
1000360e0  mov w1, #0x0
1000360e4  blr x28                  ; 调 0x10002d510(&state 副本, false, ctx 隐式)
1000360e8  tbnz w20, #0x0, 0x100036104   ; 限流命中(未超阈值) → 跳过重建
1000360ec  mov x20, x24
1000360f0  bl 0x100043bfc           ; 重建 / 落盘触发
1000360f4  b 0x100036104
1000360f8  add x0, x19, #0x310 ; mov w1,#0 ; blr x28
```

- **`0x10002d448`**（0xc8 B，实测）：`w0=0x110` → `swift_coroFrameAlloc`/`malloc`（`0x100976d6c` / `0x1009768a4`）分配 0x110 B → `str x0,[x21]`（把新盒写回入参 State 槽）→ `bl 0x1000a1a40`（EbookReaderView md）→ `ldrsw x8,[x0,#0xcc]`（槽 `(0xcc-0x10)/4 = 47` → 字段 47 `_searchReturnWindow`）→ 从 `view._searchReturnWindow` 拷 0x38 B 到盒的 `+0xd0..+0x100` 与 `+0x00..+0x30` → `swift_retain` / `swift_bridgeObjectRetain` → `bl 0x1000260c8(0x100b7d130, 0x10097bf18)`（= 字段 47 的类型）→ `str x0,[x19,#0x108]` → `State.wrappedValue.getter`(x20=x19) → 返回 `x0 = 0x10002d510`（`adrp x0,0x10002d000; add x0,#0x510`）、`x1 = x19+0x70`。
  ⇒ **它是一个「以 `view._searchReturnWindow` 为初值的 State 盒 + 闭包」构造器**；`(fn, ctx)` 里的 ctx+0x28 就是那个可选字段。
- **`0x1001a5010`**（0xc0 B，实测）：swiftself（x20）指向一个 0x28 B 的累加器结构：`+0x00 Double`、`+0x08/+0x10/+0x18` 三个整数、`+0x20` 一个 Bool。判据原文：
  ```
  1001a5014  cmp x2,#0x1 ; b.lt → 返回 1
  1001a501c  tbnz x1,#0x3f ; → 返回 1
  1001a5020  cmp x1,x2 ; b.ge → 返回 1        ; index 越界 → 返回 true（不报告）
  1001a5028  ldrb w8,[x20,#0x20]; cmp w8,#1; b.ne …  ; 若已缓存则直接用旧 Double
  1001a503c  ldp x9,x8,[x20,#0x8]; cmp x9,x0 …       ; 同一“代次”时 x8 = x1 - x8
  …          scvtf d0,x8 ; fadd/fsub            ; 把页差折成百分比增量
  1001a5098  str d0,[x20] ; stp x0,x1,[x20,#8] ; str x2,[x20,#0x18] ; strb wzr,[x20,#0x20]
  1001a50a8  fabs d0,d0 ; fmov d1,#6.0 ; fcmp d0,d1 ; cset w8, mi    ; |Δ| < 6.0 → 1
  ```
  ⇒ **「进度变化不足 6.0 个百分点就不上报」的限流器**（`fabs(Δ) < 6.0` 返回 true）。
- **`0x100043bfc`**（0x148 B，实测）：`bl 0x1000a1a40`（EbookReaderView md）→ `ldrsw x8,[x0,#0xc8]`（槽 `(0xc8-0x10)/4 = 46` → 字段 46 `_searchReturnLocation`）→ 拷 0x50 B 的 State 存储 → `bl 0x100029c5c`（VWT+0x10）、`bl 0x1000260c8(0x100b6ecc0, 0x10097bf10)`（字段 46 的类型）→ `State.wrappedValue.setter`；再取 `ldrsw x8,[x21,#0xcc]`（字段 47 `_searchReturnWindow`，0x38 B）→ `bl 0x1000260c8(0x100b7d130, 0x10097bf18)` → `State.wrappedValue.setter`。
  ⇒ **把 `_searchReturnLocation` 与 `_searchReturnWindow` 两个 State 各写回一次（写回的值来自栈上临时副本）**。

### 1.5 B 段（就绪门）`0x100036104..0x100036210`

```
100036104  ldrsw x8, [x25, #0x74]     ; 槽 25 → 字段 25 _readerReady（State<Bool>）
100036108  add x8, x24, x8
10003610c  ldrb w9, [x8] ; 100036110 ldr x8,[x8,#0x8]
100036114  strb w9, [x19, #0x310] ; 100036118 str x8,[x19,#0x318]   ; 16 B State<Bool> 副本
10003611c..12c  bl 0x1000260c8(0x100b710f0, 0x10097be70)             ; 记录 = 字段 25 的 typeref（State<Bool>）
100036140  bl 0x1009740e4              ; State.wrappedValue.getter → [x19,#0x2a0] = Bool
100036144  ldrb w8, [x19, #0x2a0]
100036148  cmp w8, #0x1
10003614c  b.ne 0x100036210           ; _readerReady != true → 跳过整段
100036150  ldrsw x8, [x25, #0x4c]     ; 槽 15 → 字段 15 _state
100036154  add x8, x24, x8
100036158..174  从 view._state 拷 0x68 B 到 x19+0x310 与 x29-0x90/-0xb0
100036178..188  bl 0x0260c8(0x100b6eca0, 0x10097bed0)   ; = _state 的类型
100036194  bl 0x1009740e4             ; State getter
1000361b0  add x0, x28, #0x10         ; x28 = 目标结构（+0x10 起）
1000361b4  add x1, x19, #0x310
1000361b8  bl 0x100028350             ; 复制 0x48 B 结构（含 retain）
1000361bc  add x0, x19, #0x2a0 ; bl 0x10002aa54   ; 析构临时（释放 +0x38/+0x58）
1000361c4  sub x0, x29, #0xb0
1000361c8  mov x1, x26                ; x1 = EbookLocation*
1000361cc  bl 0x10001b9c4             ; ⇒ 结构体 == EbookLocation ?
1000361d0  mov x20, x0
1000361d4  add x0, x28, #0x10 ; bl 0x1000283a8    ; 释放临时
1000361dc  tbnz w20, #0x0, 0x100036210           ; 相等 → 跳过（不置标志）
1000361e0  ldrsw x8, [x25, #0xdc]     ; 槽 51 → 字段 51 _openingPageHasChanged
1000361e8..1f4  取 16 B State<Bool> 到 x19+0x310
1000361f8  mov w8, #0x1
1000361fc  strb w8, [x19, #0x230]     ; 新值 = true
100036200  add x0, x19, #0x230
100036204  add x20, x19, #0x310
100036208  mov x1, x27                ; md（0x1000260c8 返回的 State<Bool> 元数据）
10003620c  bl 0x1009740f0             ; State.wrappedValue.setter
```

- **`0x10001b9c4`**（0xfc B，实测逐条）：`ldr x8,[x0]` × `ldr x9,[x1]` → `cmp`（**+0：Int 相等**）；`ldr d0,[x0,#8]` × `ldr d1,[x1,#8]` → `fcmp`（**+8：Double 相等**）；`ldrb w9,[x0,#0x18]` / `ldrb w8,[x1,#0x18]` → `tbz w9,#0` 分支（**+0x18：一个 Bool 标志**，置位时要求另一侧也置位）；否则再比 `ldr d0,[x1,#0x10]` × `ldr d1,[x0,#0x10]` → `fcmp`（**+0x10：第二个 Double**）。
  ⇒ 该结构体（存于 `EbookReaderView._state`）与 `EbookLocation` 的字段布局一致：**`+0 index`、`+8 Double`、`+0x10 Double`、`+0x18 Bool`**。`EbookLocation` 因此**大于 16 字节**（见「更正 C2」）。
- 本段语义：**`if view._readerReady && view._state != location { view._openingPageHasChanged = true }`**。

### 1.6 C 段（fraction 夹取 + state 装配）`0x100036210..0x100036434`

```
100036210  ldrsw x8, [x25, #0x4c]     ; 字段 15 _state
100036214  add x28, x24, x8           ; x28 = &view._state
100036218..258  把 0x68 B 的 _state 分两块拷到 x19+0x2a0.. 与 x19+0x230..
10003625c  add x1, x19, #0x310
100036260  mov x0, x26                ; x0 = EbookLocation*
100036264  bl 0x100028350             ; 复制 0x48 B（含 retain）→ x19+0x310
100036268..288  bl 0x100029c5c(dst?, src?, 0x100b6eca0, 0x10097bed0)  ; _state 类型 VWT+0x10
100036294  bl 0x1000260c8(0x100b6eca0, 0x10097bed0)
1000362a8  bl 0x1009740e4             ; State getter
1000362b0  mov x0, x26 ; 1000362b4 bl 0x1000ad2d4   ; 见下
1000362f0..2fc  bl 0x1009740f0        ; State setter
100036320..334  bl 0x100029a38(…, 0x100b6eca0, 0x10097bed0)
100036338  fcmp d8, #0.0
10003633c  fmov d0, xzr
100036340  fcsel d0, d0, d8, ls       ; d0 = (d8 <= 0.0) ? 0.0 : d8
100036348  fmov d3, #1.00000000
10003634c  fcmp d0, d3
100036350  fcsel d8, d3, d0, gt       ; d8 = (d0 > 1.0) ? 1.0 : d0
100036354..430  再一轮 state 装配 + 0x100029a38 / 0x100029a38
```
⇒ 本段 **`fraction = min(max(loc.fraction, 0.0), 1.0)`**（`d8` 全程就是 `loc.fraction`，在 §1.7 D 段以 `str d8,[x19,#0x178]` 写回结构体）。

- **`0x1000ad2d4`**（0x3c B，实测）：`mov x19,x1; mov x1,x0; x2 = 0x100b1e7f8-8 → ldur x8,[x2,#-8]; ldr x8,[x8,#0x28]; mov x0,x19; blr x8` ⇒ 按 `0x100b1e7f0` 槽上的元数据取 `VWT+0x28 = assignWithTake`，外层 **(x0=src, x1=dst)** 的「移动赋值」。

### 1.7 D 段（保存任务：cancel 旧任务 → 建新任务 → 写回 `_saveTask`）`0x100036434..0x10003659c`

```
100036434  ldrsw x8, [x25, #0x7c]     ; 槽 27 → 字段 27 _saveTask（State<Task…>）
100036438  add x8, x24, x8
10003643c  ldp x9, x28, [x8]
100036440/444  stp → [x19] / [x19,#0xf0]     ; 16 B State 副本
100036448..458  bl 0x1000260c8(0x100b6ec50, 0x10097be80)   ; 记录 = 字段 27 的 typeref
10003645c  mov x25, x0
100036468  bl 0x1009740e4             ; State getter → 旧 Task
10003646c  ldr x20, [x19, #0x80]      ; x20 = 旧 Task（可选）
100036470  cbz x20, 0x1000364a0
100036474..488  三次 GOT 载入：x8 = [0x100b1d958] = `_$sytN`；x2 = [0x100b1d700] = `_$ss5NeverON`；x3 = [0x100b1d708] = `_$ss5NeverOs5ErrorsWP`
10003648c  add x1, x8, #0x8
100036490  mov x0, x20                ; x0 = 旧 Task
100036494  bl 0x1009750bc             ; 0x1009750bc = `$sScT6cancelyyF` → _Concurrency.Task.cancel()
100036498  mov x0, x20 ; 10003649c bl 0x100977030   ; swift_release
```
（注：那三次 GOT 载入只填了 x1/x2/x3，而 `Task.cancel()` 只吃 x0；它们是同一表达式里 `Task<Void, Never>` 的类型元数据/一致性实参 —— 属**推测**，见未证实 U-12。）
1000364a0  mov x0, #0x0
1000364a4  bl 0x10097508c             ; GOT[0x100b1e000] = _$sScPMa（ScP 元数据访问器）
1000364a8  mov x3, x0
1000364ac  ldur x8, [x0, #-0x8]
1000364b0  ldr x8, [x8, #0x38]        ; VWT+0x38 = storeEnumTagSinglePayload
1000364b4  ldr x27, [x19, #0x10]      ; x27 = alloca#2（ScP/ScPSg 类型）
1000364b8  mov x0, x27
1000364bc  mov w1, #0x1
1000364c0  mov w2, #0x1
1000364c4  blr x8                     ; storeEnumTagSinglePayload(buf, 1, 1) ⇒ 置空（多住户枚举的 none）
1000364c8  adrp x26,0x1000a1000 ; add x26,#0xa40   ; x26 = 0x1000a1a40（EbookReaderView md 访问器）
1000364d0  mov x0, x24                ; src = &EbookReaderView 副本
1000364d4  ldr x23, [x19, #0x8]       ; dst = alloca#1
1000364dc  mov x2, x26
1000364e0  bl 0x100029670             ; VWT+0x10 initializeWithCopy 整份 EbookReaderView
1000364e4  mov x0, #0x0
1000364e8  bl 0x10097505c             ; $sScMMa（MainActor 元数据）
1000364ec/4f0  ldr x24, [0x100b1dfd8] ; x24 = MainActor md 缓存槽
1000364f4  mov x20, x0
1000364f8  bl 0x100975050             ; $sScM6sharedScMvgZ（MainActor.shared）
1000364fc  mov x20, x0
100036500..510  x0=0x100b70e00, x2=[0x100b1dfe0]=MainActor 一致性, x1=x24
100036514  bl 0x100026200             ; witness-table 缓存（x0=槽, x1=?, x2=协议一致性）
100036518  mov x24, x0
10003651c  ldr x8, [x19, #0x18]       ; EbookReaderView VWT
100036520  ldrb w8, [x8, #0x50]       ; VWT.Flags
100036524  add x9, x8, #0x20
100036528  bic x21, x9, x8            ; 闭包上下文内联值偏移
10003652c..53c  swift_allocObject(md=0x100b218b0, size=0x20+stride, alignMask)
100036544  stp x20, x24, [x0, #0x10]  ; ctx+0x10 = MainActor.shared ; ctx+0x18 = witness
100036548  add x1, x0, x21            ; dst = ctx+内联偏移
10003654c  mov x0, x23                ; src = EbookReaderView 副本
100036550  mov x2, x26
100036554  bl 0x10002962c             ; VWT+0x20 assignWithCopy
100036558  adrp x3, 0x10097c000 ; add x3,#0x810   ; x3 = 0x10097c810（函数指针）
100036560  mov x0, #0x0 ; mov x1, #0x0 ; mov x2, x27 ; mov x4, ctx
100036570  bl 0x1000c8334             ; 启动任务（0x29c B，内部复用 ScPSg/`$sScPMa` 与 VWT+0x30 getEnumTagSinglePayload）
100036574..58c  ldr x8,[x19]; stp; str x0,[x19,#0x80]; add x0,x19,#0x80; add x20,x19,#0xf0; mov x1,x25
10003658c  bl 0x1009740f0             ; State.wrappedValue.setter ⇒ 写回 view._saveTask
```
⇒ 两个外层函数各一句：**`if view._readerReady` → 视 `loc` 与 `_state` 是否一致置 `_openingPageHasChanged`**；**无条件收尾：取消旧 `_saveTask`、新建一个 `@MainActor` 任务（捕获整份 `EbookReaderView` + 夹取后的 `fraction`）并写回 `_saveTask`**。

> 注（事实）：`0x10097508c` 的 GOT 槽为 `0x100b1e000`（`ldr x16,[x16]` 无立即数偏移），绑定名 `_$sScPMa`；`0x10097505c` = `_$sScMMa`；`0x100975050` = `_$sScM6sharedScMvgZ`；`0x1009750bc` = `_$sScT6cancelyyF`。`ScP` 的确切 Swift 类型名未能从 bin 内解出（见「未证实 U-2」）。

---

## 2. LPV 三真闭包实体（U-5）

### 2.1 `0x1000c667c` = LPV `onReady`（字段 12，ctx `[x19,#0xc8]`）

```
0x1000c667c  0d f2 ff 17   → b 0x1000c2eb0            （4 字节 thunk）
0x1000c2eb0  52 80 00 52   → mov w0, #0x1              （把常量 1 灌成 x0）
0x1000c2eb4  004…          → b 0x1000c2eb8
0x1000c2eb8  （fn 0x1000c2eb8..0x1000c2ef8，size 0x40，闭包体）
1000c2eb8  stp x20,x19,[sp,#-0x20]! ; 1000c2ebc stp x29,x30,[sp,#0x10] ; 1000c2ec0 add x29,sp,#0x10
1000c2ec4  mov x19, x0              ; x19 = 实参（= 1）
1000c2ec8  mov x0, #0x0
1000c2ecc  bl  0x1000b7a60          ; EbookPreviewView 元数据（描述符 0x1009d7e5c，8 字段）
1000c2ed0  ldur x8,[x0,#-0x8] ; 1000c2ed4 ldrb w8,[x8,#0x50] ; 1000c2ed8 add x9,x8,#0x10 ; 1000c2edc bic x8,x9,x8
1000c2ee0  add x0, x20, x8          ; x0 = ctx + 内联偏移 = &捕获的 EbookPreviewView
1000c2ee4  mov x1, x19              ; x1 = 1 (true)
1000c2ee8  bl  0x10005e7d0          ; ★
```
**`0x10005e7d0(x0 = EbookPreviewView, x1 = Bool)`（0x70 B）**：
```
10005e7e8  mov x0, #0x0 ; 10005e7ec bl 0x1000b7a60      ; EbookPreviewView md
10005e7f0  ldrsw x8, [x0, #0x2c]    ; 槽 (0x2c-0x10)/4 = 7 → 字段 7 _ready（State<Bool>）
10005e7f4  add x8, x20, x8
10005e7f8  ldrb w9, [x8] ; 10005e7fc ldr x8,[x8,#0x8]
10005e800  strb w9, [sp, #0x10] ; 10005e804 str x8,[sp,#0x18]   ; 16 B State 副本
10005e808  strb w19, [sp, #0xf]                                  ; 新值槽 = w1
10005e80c..81c  bl 0x1000260c8(0x100b710f0, 0x10097be70)         ; State<Bool> 元数据
10005e820  mov x1, x0 ; 10005e824 add x0, sp, #0xf ; 10005e828 add x20, sp, #0x10
10005e82c  bl  0x1009740f0           ; SwiftUI.State.wrappedValue.setter
```
⇒ **`0x1000c667c` 的语义 = `{ previewView._ready = true }`**（`EbookPreviewView._ready` = 字段 7）。

### 2.2 `0x1000c288c` = LPV `onNavigate`（字段 16，ctx `[x19,#0xd0]`）

```
0x1000c288c  82 00 00 14   → b 0x1000c2a94            （4 字节 thunk）
0x1000c2a94  （fn 0x1000c2a94..0x1000c2ad4，size 0x40，闭包体本体）
1000c2aa0  mov x19, x0
1000c2aa4  mov x0, #0x0 ; 1000c2aa8 bl 0x1000b7a60     ; EbookPreviewView 元数据
1000c2aac..abc  算内联偏移 → x20 = &捕获的 EbookPreviewView
1000c2ac0  mov x0, x19                                 ; x0 = 实参（原样）
1000c2ac4  bl  0x10005e840                             ; ★ 0x86c B
```
⇒ **闭包体 = `EbookPreviewView.someMethod(arg)`**（`0x10005e840`，x0=实参、x20=&视图 ⇒ 它是一个 swiftself 方法）。

### 2.3 `0x1000c2890` = LPV `onError`（字段 17，ctx `x23`）

```
0x1000c2890  a2 ff ff b0   → adrp x2, 0x1000b7000
0x1000c2894  42 80 29 91   → add  x2, x2, #0xa60        ; x2 = 0x1000b7a60（EbookPreviewView md 访问器）
0x1000c2898  …             → adrp x3, 0x10005f000
0x1000c289c  …             → add  x3, x3, #0xac         ; x3 = 0x10005f0ac（目标函数）
0x1000c28a0  …             → b 0x1000c2ad4              （重抽象跳板）
```
`0x1000c2ad4`（fn 0x1000c2ad4..0x1000c2b28，size 0x54）：
```
1000c2ae4  mov x19, x3                ; x19 = 目标函数 0x10005f0ac
1000c2ae8  mov x21, x1                ; 保留实参 1
1000c2aec  mov x22, x0                ; 保留实参 0
1000c2af0  mov x0, #0x0
1000c2af4  blr x2                     ; 取 EbookPreviewView 元数据
1000c2af8..b04  算内联偏移
1000c2b08  add x2, x20, x8            ; x2 = &捕获的 EbookPreviewView
1000c2b0c  mov x0, x22 ; 1000c2b10 mov x1, x21
1000c2b14  blr x19                    ; 调 0x10005f0ac(x0, x1, x2 = &view)
```
⇒ **`onError` 闭包 = 一个重抽象跳板，最终调用 `0x10005f0ac(arg0, arg1, previewView)`**。

### 2.4 三闭包共同事实与含义

- 三条路径**都**在闭包体里 `bl 0x1000b7a60` 取 **`EbookPreviewView`**（描述符 `0x1009d7e5c`、8 字段：`book` / `settings` / `_prepared` / `_source` / `_navigationID` / `_location` / `_errorMessage` / `_ready`）的元数据并计算上下文内联值偏移 ⇒ **三个闭包捕获的都是 `EbookPreviewView` 值**，与 LPV 自身类型无关。
- 与補証 13 §1.3 的对应：LPV 构造现场 `0x10005c9b4` 里 `onReady`(字段 12)/`onNavigate`(字段 16)/`onError`(字段 17) 分别写的是 `0x1000c667c`/`0x1000c288c`/`0x1000c2890`，ctx 分别是 `[x19,#0xc8]`/`[x19,#0xd0]`/`x23`。⇒ **这三个 ctx 就是三份 `EbookPreviewView` 闭包上下文（每份 = 上下文头 + 内联的 EbookPreviewView 值）**。
- 相邻的 `onChapterAnchor`/`onToggleControls`/`onEndAttempt`/`onScroll` 仍是空闭包 `0x100026be8`（補証 13 K3 不变）；本轮新增：**`onReady` 是「把预览视图的 `_ready` 置 true」**，动作小、语义明确，与「空闭包」不同但也不是把进度上抛。

### 2.5 佐证：LPV 构造现场确实在造 `EbookPreviewView` 闭包上下文（`r330_lpvctor.txt`）

`r326_dump.py 0x10005c9b4 0x10005e4a0 > r330_lpvctor.txt`（1269 行）里：

```
10005ccdc  mov x0, #0x0
10005cce0  bl  0x1000b7a60              ; ★ EbookPreviewView 元数据
10005cce4  mov x26, x0
10005cce8  ldur x8, [x0, #-0x8]
10005ccec  str x8, [x19, #0xc8]         ; 暂存 EbookPreviewView 的 VWT
10005ccf0  ldr x28, [x8, #0x40]         ; x28 = VWT.Size
10005ccf4..ccd8  ___chkstk_darwin + alloca（str x8,[x19,#0xc0]）; 为新 EbookPreviewView 值分配栈缓冲
…
10005d538  adrp x20, 0x1000b7000 ; add x20, x20, #0xa60   ; ★ x20 = 0x1000b7a60（EbookPreviewView md 访问器）
10005d540  mov x0, x24                                    ; src
10005d544  ldr x21, [x19, #0xd0]                          ; dst = 栈上 EbookPreviewView 缓冲
10005d54c  mov x2, x20                                    ; md = EbookPreviewView
10005d550  bl  0x100029670                                ; initializeWithCopy（拷一份 EbookPreviewView）
10005d554  ldr x8, [x19, #0xc8]                           ; EbookPreviewView VWT
10005d558  ldrb w25, [x8, #0x50] ; 10005d55c..560 算内联偏移 → x22
10005d564..574  swift_allocObject(md=0x100b22180, size=x22+x28, alignMask)
10005d578  str x0, [x19, #0xc8]                           ; ★ 闭包上下文 #1 → 槽 0xc8（= LPV onReady 的 ctx）
10005d57c  add x1, x0, x22 ; 10005d580 mov x0, x21 ; 10005d584 mov x2, x20
10005d588  bl  0x10002962c                                ; assignWithCopy（把 EbookPreviewView 写进上下文）
10005d58c..59c  initializeWithCopy 再拷一份到 [x19,#0x78]
10005d5a0..5b0  swift_allocObject(md=0x100b221a8, …)
10005d5b4  str x0, [x19, #0xd0]                           ; ★ 闭包上下文 #2 → 槽 0xd0（= LPV onNavigate 的 ctx）
10005d5c4  bl  0x10002962c
…（10005d5ec / 10005d624 / 10005dd10 / 10005dd4c / 10005dd84 同一形态，md 分别 0x100b221d0 / 0x100221f8 / 0x100b22108 / 0x100b22130 / 0x100b22158）
```
- 与 §1.3 的写点对上：`10005de60 ldr x9,[x19,#0xc8]` → 写 LPV `onReady`(字段 12) 的 ctx；`10005deb4 ldr x9,[x19,#0xd0]` → 写 `onNavigate`(字段 16) 的 ctx；`10005decc stp x9,x23` → 写 `onError`(字段 17) 的 ctx。
⇒ **实证**：这三个 ctx 都是「以 `EbookPreviewView` 元数据分配的闭包上下文（上下文头 + 内联一份 `EbookPreviewView` 值）」；本节的 K10 由此从「闭包体读什么元数据」升级为「构造侧也证实」。另：本构造现场还分配了至少 7 个同族上下文（0x100b22108/130/158/180/1a8/1d0/1f8），其中只有 3 个被写进 LPV 的三个闭包字段，其余去向未跟（列入未证实 U-8）。


---

## 3. 闭合（本轮）

| # | 项 | 内容 | 关键地址 |
|---|---|---|---|
| **K1** | U-3 护栏三道 | index ≥ 0（`tbnz x27,#0x3f`）→ index < `view.pageCount`（`bl 0x10002fe8c`）→ `fraction` 有限（`and #0x7fff…; cmp #0x7fefffffffffffff; b.gt`） | §1.2 |
| **K2** | U-3 格式门 | `bl 0x1001bf3b0`=Book md（`0x1009d8f2c`，27 字段），`ldrsw x8,[x0,#0x5c]`=字段 19 `format`，`ldrb`→ 0..5 → smol 串映射（TXT/空/EPUB/MD/MOBI/AZW/AZW3），与 `"PDF"` 比较 | §1.3 |
| **K3** | U-3 A 段 | `_pageCount`(23) State getter → `0x10002d448`（`_searchReturnWindow`(47) 建 State 盒 + 闭包 `(0x10002d510, ctx+0x70)`）→ `0x1001a5010`（`\|Δ\| < 6.0` 限流器）→ `blr 0x10002d510` → 视返值调 `0x100043bfc`（写回 `_searchReturnLocation`(46) 与 `_searchReturnWindow`(47)） | §1.4 |
| **K4** | U-3 B 段 | `_readerReady`(25) 必须 true；`_state`(15) 与 `EbookLocation` 逐字段比较（`0x10001b9c4`）；不等 → `_openingPageHasChanged`(51) = true | §1.5 |
| **K5** | U-3 C 段 | `fraction = min(max(fraction,0.0),1.0)`（`fcsel` 两条）；`0x1000ad2d4` = `VWT+0x28 assignWithTake`（x0=src,x1=dst） | §1.6 |
| **K6** | U-3 D 段 | 旧 `_saveTask`(27) 非空 → `Task.cancel()`（`0x1009750bc`）+ `swift_release`；`$sScPMa` + `storeEnumTagSinglePayload(buf,1,1)` 置空；`initializeWithCopy` 拷整份 EbookReaderView；`MainActor.shared`+witness+`swift_allocObject`；`assignWithCopy`；`bl 0x1000c8334(0,0,alloca#2,0x10097c810,ctx)`；结果 State setter 写回 `_saveTask` | §1.7 |
| **K7** | U-5 onReady | `0x1000c667c` → `0x1000c2eb0`(mov w0,#1) → `0x1000c2eb8` → `0x10005e7d0(view, true)` = `previewView._ready = true`（字段 7，槽 `md+0x2c`） | §2.1 |
| **K8** | U-5 onNavigate | `0x1000c288c` → `0x1000c2a94` → `bl 0x10005e840`（`EbookPreviewView` 的 0x86c B 方法） | §2.2 |
| **K9** | U-5 onError | `0x1000c2890` → 跳板 `0x1000c2ad4`（x2=EbookPreviewView md 访问器、x3=`0x10005f0ac`）→ `0x10005f0ac(arg0,arg1,previewView)` | §2.3 |
| **K10** | 三闭包捕获类型 | 全部捕获 **`EbookPreviewView`**（md 访问器 `0x1000b7a60`、描述符 `0x1009d7e5c`、8 字段） | §2.4 |
| **K11** | 捕获类型的**构造侧**佐证 | LPV 构造现场 `0x10005c9b4`：`10005cce0 bl 0x1000b7a60`（拿 `EbookPreviewView` md + VWT）、`10005d538 adrp x20 → 0x1000b7a60`、`10005d550 bl 0x100029670`（initializeWithCopy 拷一份）、`10005d564..574 swift_allocObject(0x100b22180)` → `str x0,[x19,#0xc8]` → `10005d588 bl 0x10002962c`（assignWithCopy, x2=EbookPreviewView md）；`10005d5b4 str x0,[x19,#0xd0]` 同形态；共 7 个同族上下文，槽 0xc8/0xd0 与 `onError` 的 ctx 分别被 `10005de60`/`10005deb4`/`10005decc` 读走写进 LPV 三个闭包字段 | §2.5 |

## 4. 更正

| # | 位置 | 更正内容 | 证据 |
|---|---|---|---|
| **C1** | 補証 13 §0 第 4 行 / §1.4 B「`bl 0x10002fe8c` 取上界」 | 上界函数本体已落实：**`0x10002fe8c` = `EbookReaderView.pageCount`**（PDF 分支读 `_pageCount` State，其它格式读 `_publication`(字段 11，槽 `md+0x3c`) → `bl 0x100029538`）。不是泛型「上界」，而是本视图的页数属性。 | §1.2；`10002fea8 bl 0x1001bf3b0`、`10002ff74 ldrsw x8,[x0,#0x6c]` |
| **C2** | 補証 13 §0 第 4 行「x0 = `EbookLocation*`，读 index/fraction」（隐含 16 字节结构） | **`EbookLocation` 不止 16 B**：`0x100028350` 在本体里两次按 **0x48 B** 复制它（`100036260 mov x0,x26; 100036264 bl 0x100028350` 的 x0 = 实参 x26 = `EbookLocation*`）；`0x10001b9c4` 比较时用 `+0`、`+8`、`+0x10`、`+0x18` 四个字段 ⇒ 至少 `+0 index:Int`、`+8 fraction:Double`、`+0x10 第二个 Double`、`+0x18 Bool`。本轮未逐字段定名（见 U-1）。 | §1.5、§1.6 |
| **C3** | 本书 §1.4 初稿推断「`bl 0x1001bf3b0` 返回的东西在 `x24` 上按 Book 偏移取字节 = 布局巧合」 | 结论**不需要**「巧合」：`EbookReaderView` 描述符 `0x1009d7d74` 的字段 0 就是 `book`（flags 0x0，非 `_` 前缀的属性），Swift 结构体不重排存储属性 ⇒ **`book` 在偏移 0**，`&view == &view.book`，故 `[x24 + Book.format 偏移]` 合法。同类现象也出现在 `0x10002fe8c`（x20 同时当 `Book` 与 `EbookReaderView` 用）。 | §1.3；`r264_fields.py 0x1009d7d74` 的输出 `[ 0] flags=0x0 name=book` |
| **C4** | 補証 13 §6 U-5「三闭包未展开」 | 已展开并**改变语义定性**：这三个真闭包捕获的是 `EbookPreviewView`（不是 LPV），`onReady` = 置 `previewView._ready = true`。⇒ 「LPV 的三条真回调」实际上是给子视图 `EbookPreviewView` 的三个处理器，**均不含进度上抛**（进度上抛只在 CEV.onMove 通道）。 | §2.1–§2.4 |
| **C5** | 補証 13 §1.4 B「0x100035ed4 里 `ldrsw x8,[x0,#0x5c]` 按枚举分派、`0x444d` 等 smol 字符串常量」 | 现给出精确映射：`0x444d`="MD"（0x4d 0x44）、`0x5854`(+/0x54<<16)="TXT"、`0x5045`(+/0x4255<<16)="EPUB"、`0x4f4d`(+/0x4942<<16)="MOBI"、`0x5a41`(+/0x0057<<16)="AZW"、`0x5a41`(+/0x3357<<16)="AZW3"；比较对象是 `"PDF"`（`0x4450`+`0x46<<16`）。補証 13 里未列的那条阶梯不是「0..4」而是 **0..5 + 其它**。 | §1.3 |

## 5. 未证实 / 下一步

| # | 项 | 现状 | 下一步 |
|---|---|---|---|
| **U-1** | `EbookLocation` 与 `EbookReaderView._state`（字段 15）的完整字段表 | 已证二者同布局前 4 个字段（`+0 Int`、`+8 Double`、`+0x10 Double`、`+0x18 Bool`），且整体 ≥ 0x48 B（按 0x48 复制）。`+0x20..+0x40` 的字段名未知。 | 找 `EbookLocation` 的类型描述符（在 `__swift5_types` 里按名 `EbookLocation` 搜 `desc_name`），用 `r264_fields.py` 出 12 B 字段表；或 dump `EbookReaderView._state` 的 typeref（字段 15 的 raw 记录 `02 35 0e 13 00 79 02 4f cf 12 00 47 00`）解类型名。 |
| **U-2** | `ScP`（`$sScPMa`、typeref 串 `ScPSg`）的确切 Swift 类型名 | 只证：属 `_Concurrency`（同族 `$sScT6cancelyyF`=Task.cancel、`$sScMMa`/`$sScM6shared`=MainActor）；VWT 用法是 `storeEnumTagSinglePayload(buf,1,1)` / `getEnumTagSinglePayload(buf,1,md)`（多住户枚举 + 1 额外住户），被 `0x1000c8334` 当「任务结果槽」使用。 | 需外部 demangler（本机无 `swift-demangle`）；或用 `0x1000c8334` 内部的 `swift_task_create*` 调用点反推。 |
| **U-3** | `0x10005e840`（onNavigate 目标，0x86c B）、`0x10005f0ac`（onError 目标，0x84 B）的完整语义 | 本轮只定到「EbookPreviewView 的方法 / 被跳板调用的函数」。 | 分别 `r326_dump.py` 全量 + 标注（`0x10005e840` 先用 `r330_ann.py`）。 |
| **U-4** | `0x1000c8334`（0x29c B，「启动任务」）的确切语义与 `0x10097c810`（x3 函数指针） | 只观察到它用同一 `ScPSg` typeref、`$sScPMa`、VWT+0x30 与 `0x100975080`。 | dump 全函数 + `r315_xref.py 0x10097c810` 找它的定义与所属闭包。 |
| **U-5** | `0x10002d510`（A 段 `blr x28` 的目标）本体 | 只知它是 `0x10002d448` 返回的 `(fn, ctx)` 里的 fn。 | dump `0x10002d510`（约 0x100 B）。 |
| **U-6** | `_saveTask` 捕获的 `0x10097c810` 闭包体与 `fraction` 的最终去向 | `str d8,[x19,#0x178]` 写进了临时结构（`x19+0x160..` 区块）后 `bl 0x100029c5c`/`0x100029a38` 搬运；最终是否落盘、落哪个字段未逐条跟。 | 按 `x19+0x178` 的读取点回溯（在 `0x100029a38`/`0x100029c5c` 的 VWT 里看不出字段）。 |
| **U-7** | 補証 13 的 U-1/U-2/U-4/U-6/U-7 仍未处理 | 本轮只做 U-3 与 U-5；flags bit6 官方名、Class 高位 flags、`0x100026be8` 118 处 bl 分类、两处 CEV 构造所属视图定名均**原样留待**。 | 见補証 13 §6。 |
| **U-8** | LPV 构造现场 7 个 `EbookPreviewView` 闭包上下文的去向 | 只有槽 0xc8 / 0xd0 / x23 三个能对上 LPV 的 `onReady`/`onNavigate`/`onError`；`0x100b22108`/`0x100b22130`/`0x100b22158`/`0x100b221f8` 四个在同一个构造函数里被分配，本轮未跟到它们的落点（很可能写进 `EbookPreviewView` 自身的闭包字段或局部临时闭包）。 | 在 `r330_lpvctor.txt` 里按 `str x0,[x19,#0x…]` 的槽号回溯到后续 `stp …`/`str` 写字段的指令对。 |
| **U-9** | `0x1000260c8` 的缓存槽语义细节 | 已证它是「符号引用 → 元数据」的带缓存解析（空则 `swift_getTypeByMangledNameInContext2`，非空直接返回）；缓存槽初值/写入是否 `stlr` 等并发细节未逐条看。 | dump `0x1000260c8..0x10002610c` 已足（见 §1.1），必要时补 `0x100976f40` 的解绑定名。 |
| **U-10** | `Book.format` 枚举的 case 名与 rawValue 类型（Int / String） | 只证：rawValue 取值 0..5 + 其它，0→"TXT"、2→"EPUB"、3→"MD"、4→"MOBI"、5→"AZW"、其它→"AZW3"，且 **1 ⟺ "PDF"**（推断）。字段 `format` 的 typeref 记录 `02 b5 d2 12 00 00 79 02 fe e6 12 00 63 …` 指向的枚举描述符未解名。 | 用 `r228_typeref.py` 解 `0x1009ead52` 那条记录 → 拿枚举描述符地址 → `desc_name` + 字段表（枚举 case 名在 FieldDescriptor 里）。 |
| **U-11** | A 段 `0x10002d510` 闭包 + `0x100043bfc` 的「为什么要重建 state」因果 | 只知 `blr 0x10002d510(&State 副本, w1=0)` 与「限流器返回 0（Δ≥6.0）时调 `0x100043bfc`」。二者与进度落盘的因果链未闭合。 | dump `0x10002d510`；再反查 `0x100043bfc` 的调用者集合（`r315_xref.py`）。 |
| **U-12** | `0x100036474..488` 三次 GOT 载入（`_$sytN` / `_$ss5NeverON` / `_$ss5NeverOs5ErrorsWP`）的作用 | 只知它们填了 x1/x2/x3，而紧接的 `Task.cancel()` 只用 x0。推测是 `Task<Void, Never>` 的类型元数据/协议一致性实参（**推测**）。 | 看 `0x1009750bc` 被其它处调用时的前后指令是否同样带这三个载入；若是，则确认是 `Task<T, E>` 泛型实参。 |

## 6. 脚本（`/tmp/txtr/`，前缀 `r330_`）

| 文件 | 作用 |
|---|---|
| `r330_ann.py` | 给 `r326_dump.py` 的文本 dump 做 `bl` 目标标注（`stubmap.json` → GOT thunk 解绑定名 → `r176_fstarts`）；用法 `python3 r330_ann.py <dump.txt>` |
| `r330_symref.py` | 解 `bl 0x1000260c8(cache, record)` 的记录：打印 `{rel32,len}` 与所指向的 mangled/符号引用字节；用法 `python3 r330_symref.py 0x10097b470 …` |
| `r330_onmove.txt` / `r330_onmove.ann` | 本轮 onMove 本体 dump（439 行）与其标注版 |
| `r330_erv_fields.txt` | `r264_fields.py 0x1009d7d74` 输出（EbookReaderView 70 字段表） |

复算命令：
```
python3 /tmp/txtr/r326_dump.py 0x100035ed4 0x1000365b4 > /tmp/txtr/r330_onmove.txt
python3 /tmp/txtr/r330_ann.py /tmp/txtr/r330_onmove.txt
python3 /tmp/txtr/r264_fields.py 0x1009d7d74 0x1009d8f2c 0x1009d7e5c
python3 /tmp/txtr/r330_symref.py 0x10097b470 0x1009895a0 0x10097be70 0x10097bed0 0x10097be80 0x10097bf18 0x10097bf10
python3 /tmp/txtr/r326_dump.py 0x1000c2eb0 0x1000c2ef8      # onReady thunk + 闭包体
python3 /tmp/txtr/r326_dump.py 0x10005e7d0 0x10005e840      # onReady 目标
python3 /tmp/txtr/r326_dump.py 0x1000c2a94 0x1000c2ad4      # onNavigate 闭包体
python3 /tmp/txtr/r326_dump.py 0x1000c2890 0x1000c28a4      # onError 跳板入口
python3 /tmp/txtr/r326_dump.py 0x1000c2ad4 0x1000c2b28      # onError 跳板体
```
