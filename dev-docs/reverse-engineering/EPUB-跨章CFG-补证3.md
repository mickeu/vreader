# EPUB 跨章 CFG 补证 3（第 129b 轮）：ReaderChapterProgress 前后章闭包物理槽 / 写点 / 读点

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（Mach-O arm64，未加壳，image base `0x100000000`）。文中全为 vaddr，文件偏移 = `vaddr-0x100000000`。
> 工具链：Python 直读文件字节（`struct`/`chained fixup` 解码）+ `llvm-objdump -d --start-address/--stop-address` + 自建函数表 `/tmp/txtr/funcstarts.json`（解析 `LC_FUNCTION_STARTS`，30460 个函数）+ 对 `full.asm`（2,477,266 条指令）的流式偏移扫描。
>
> **结论先行：**
> 1. `ReaderChapterProgress` 20 个字段的**物理偏移全部取出**（元数据对象 `0x100b30160`，偏移向量在 `0x100b30170`，20×uint32）；
>    `onPreviousChapter` = **index 12 → +0x118(invoke)/+0x120(context)**；`onNextChapter` = **index 13 → +0x128/+0x130**。
> 2. 找到**真实成对写入**：函数 `0x10003fde0` 内 `0x100040e6c stp x9,x8,[x22,#0x118]` 与 `0x100040e7c stp x9,x8,[x22,#0x128]`，写入的 invoke 是 `0x1000b2d68`/`0x1000b2d78`——两个只把常量 **−1 / +1** 传给同一函数 `0x100051554` 的跳板，即「上一章 / 下一章」。
> 3. 找到**读点**：`0x1003b4c5c`（View body 形态，`self` 在 x0→x26）在 `0x1003b4f84 ldp x20,x28,[x26,#0x118]` 与 `0x1003b5418 ldp x20,x21,[x26,#0x128]` 读两个闭包对，随后把 **(x0=invoke, x1=context)** 直接交给 `0x10097412c`（`SwiftUI.Button.init(action:label:)`，is_dump.txt:801）。**因此本二进制内不存在这对槽的 `blr`：调用发生在 SwiftUI Button 内部**。

## 已闭合（带证据）

### 1. 类型与 20 字段偏移向量

**1.1 descriptor `0x1009db9ac`（原始字节解码，±0 都核对过）**

```text
0x1009db9ac  51 00 00 00   Flags = 0x51
0x1009db9b0  b4 b8 ff ff   Parent  rel32 → 0x1009db9b0-0x474c = 0x1009d7264
0x1009db9b4  7c 1a fb ff   Name    rel32 → 0x1009db9b4-0x4e584 = 0x10098d430 = "ReaderChapterProgress"
0x1009db9b8  64 4d a2 ff   AccessFunctionPtr rel32 → 0x1009db9b8-0x5db29c = 0x10040071c
0x1009db9bc  c0 d9 0c 00   Fields  rel32 → 0x1009db9bc+0xcd9c0 = 0x100aa937c（=上一轮 field descriptor）
0x1009db9c0  14 00 00 00   NumFields = 20
0x1009db9c4  02 00 00 00   FieldOffsetVectorOffset = 2（words）
```
字节原文（`xxd` 等价）：
```text
0x1009db9ac  51 00 00 00 b4 b8 ff ff 7c 1a fb ff 64 4d a2 ff
0x1009db9bc  c0 d9 0c 00 14 00 00 00 02 00 00 00 ...
```

**1.2 field descriptor `0x100aa937c`（record size 12，NumFields 20，记录区 `0x100aa938c` 起）**

```text
0x100aa937c  1e f7 fc ff  # MangledTypeName(自身)
0x100aa9380  00 00 00 00  # Superclass = null
0x100aa9384  00 00 0c 00  # kind=0x0000, recordSize=0x000c(12)
0x100aa9388  14 00 00 00  # NumFields = 20
0x100aa938c: FieldRecord[0]
```
记录解析规则（实测成立）：`+0:flags(u32)`, `+4:MangledTypeName rel32（基址=该 4 字节自身）`, `+8:FieldName rel32（基址=该 4 字节自身）`。
示例（index 12）：`rec=0x100aa941c, +8 rel = 0xfffef07f → 0x100aa9424-0x10f81 = 0x100a98560 = "onPreviousChapter"`。

**1.3 元数据对象 `0x100b30160` 与 20 项偏移向量 `0x100b30170`**

metadata accessor（descriptor 的 AccessFunctionPtr）：
```asm
0x10040071c  adrp x0, 0x100b30000
0x100400720  add  x0, x0, #0x160   ; x0 = 0x100b30160（本类型 metadata）
0x100400724  mov  x1, #0x0         ; metadata state = complete
0x100400728  ret
```
`0x100b30160` 原始字节：
```text
0x100b30160  00 02 00 00 00 00 00 00  ; Kind = 0x200 (Struct)
0x100b30168  ac b9 9d 00 00 00 b0 00  ; chained rebase → 0x1009db9ac（本类型 descriptor）
0x100b30170  00 00 00 00  08 00 00 00  18 00 00 00  da 00 00 00   ; fov[0..3]
0x100b30180  db 00 00 00  dc 00 00 00  dd 00 00 00  de 00 00 00   ; fov[4..7]
0x100b30190  e0 00 00 00  f0 00 00 00  00 01 00 00  10 01 00 00   ; fov[8..11]
0x100b301a0  18 01 00 00  28 01 00 00  38 01 00 00  48 01 00 00   ; fov[12..15]
0x100b301b0  58 01 00 00  68 01 00 00  78 01 00 00  88 01 00 00   ; fov[16..19]
0x100b301c0  68 b8 02 00 00 00 10 00                              ; 向量结束(+0x60)
```
（`0x100b30168` 那一 qword 是 dyld chained fixup：低 51 位 = 0x9db9ac = 相对 image base 的目标偏移 → `0x1009db9ac`；高 13 位=next。fov 起始 = `0x100b30160 + 2*8 = 0x100b30170`，与 `FieldOffsetVectorOffset=2` 吻合。）

**1.4 20 字段总表（名字来自 1.2，偏移来自 1.3，两套独立数据完全自洽）**

| # | 字段名 | 名字串 vaddr | 类型串（field record） | 物理偏移 |
|---|--------|--------------|------------------------|----------|
| 0 | pageProgress | 0x100a9848d | `Sd`（Double） | 0x00 |
| 1 | chapterTitle | 0x100a9849a | `SS`（String） | 0x08 |
| 2 | settings | 0x100a976ba | 符号引用（非明串） | 0x18（占 0x18..0xda = 0xc2 字节） |
| 3 | previewEnabled | 0x100a97885 | `Sb`（Bool） | 0xda |
| 4 | canGoPreviousChapter | 0x100a984b0 | `Sb` | 0xdb |
| 5 | canGoNextChapter | 0x100a984d0 | `Sb` | 0xdc |
| 6 | canGoPrevious | 0x100a984e1 | `Sb` | 0xdd |
| 7 | canGoNext | 0x100a984ef | `Sb` | 0xde |
| 8 | previousChapterTitle | 0x100a98500 | `SS` | 0xe0 |
| 9 | nextChapterTitle | 0x100a98520 | `SS` | 0xf0 |
| 10 | identifierPrefix | 0x100a98540 | `SS` | 0x100 |
| 11 | rightToLeft | 0x100a98551 | `Sb` | 0x110 |
| **12** | **onPreviousChapter** | 0x100a98560 | `yyc`（`()->Void`） | **0x118 / 0x120** |
| **13** | **onNextChapter** | 0x100a98572 | `yyc`（`()->Void`） | **0x128 / 0x130** |
| 14 | onPreviousPage | 0x100a98580 | `yyc` | 0x138 / 0x140 |
| 15 | onNextPage | 0x100a9858f | `yyc` | 0x148 / 0x150 |
| 16 | onProgressScrub | 0x100a9859a | `ySdc`（`(Double)->Void`） | 0x158 / 0x160 |
| 17 | onOpenDetail | 0x100a97924 | `yycSg`（可选闭包） | 0x168 / 0x170 |
| 18 | _sliderProgress | 0x100a985aa | 符号引用（**16 字节**） | 0x178（0x178..0x188） |
| 19 | _isScrubbingProgress | 0x100a985c0 | 符号引用 | 0x188（+8 → 结构体总大小 0x190） |

**自洽性校验（事实）**
- 顺序与类型宽度逐项吻合：Double@0（8B）→ String@8（16B→0x18）→ settings@0x18（到 0xda）→ 5×Bool 0xda..0xde → 3×String 0xe0/0xf0/0x100 → Bool@0x110 → 4×16B 闭包 0x118..0x158 → 16B 闭包@0x158 → 可选闭包@0x168 → 16B@0x178 → Bool@0x188。
- 0x178 是 16 字节字段：在 `0x10003fde0` 内它是**两半写**（`0x100040eb4 str d0,[x22,#0x178]` + `0x100040ebc str x8,[x22,#0x180]`），正好补满到 0x188，与「下一个字段在 0x188」一致。
- 名字串 `onPreviousChapter`/`onNextChapter`/`_sliderProgress` 在**全二进制各只出现 1 次**（0x100a98560 / 0x100a98572 / 0x100a985aa），即只有一个类型声明这两个回调字段。
- 反向验证：函数 `0x1003b4c5c`（见 §4）以 `x26 = self` 为基址读取的偏移恰为 `0x118、0x128、0xda、0xdb、0xdc、0xe0、0xf0、0x100（及 0x63 落在 settings 内）`，全部落在上表内 → 偏移向量就是运行期用的那一套。

### 2. 前/后章两个闭包槽的物理位置（本轮任务 1 的答案）

- `onPreviousChapter`：**index 12**，invoke 槽 = `base+0x118`，context 槽 = `base+0x120`。
- `onNextChapter`：**index 13**，invoke 槽 = `base+0x128`，context 槽 = `base+0x130`。
- 同族相邻槽（防混淆）：onPreviousPage 0x138/0x140、onNextPage 0x148/0x150、onProgressScrub 0x158/0x160、onOpenDetail 0x168/0x170。

### 3. 两个槽的「写」指令（本轮任务 2 的答案）

**3.0 扫描范围与筛选法。** 用 `LC_FUNCTION_STARTS` 把 30460 个函数切好，逐函数收集触达的 `#0xNNN]` 偏移集合；条件 =「含 0x118 且含 0x128 且 0xda..0xde 命中 ≥3」。**全二进制仅 3 个函数命中**：
`0x10003fde0`（5/5）、`0x1004000b0`（5/5）、`0x1003b4c5c`（3/5，是读点，见 §4）。

**3.1【写点 A｜主证据】函数 `0x10003fde0 .. 0x100040fac`（0x1200 字节，sret 返回大结构体）**

```asm
; 入口：0x10003fde0  stp d15,d14,[sp,#-0xa0]!
;       0x10003fe18  mov x22, x8          ; x22 = sret 输出指针
;       0x10003fe14  mov x23, x20         ; 源/参数
...
0x100040e1c  strb wzr, [x22, #0xda]       ; previewEnabled = false
0x100040e20  strb w27, [x22, #0xdb]       ; canGoPreviousChapter
0x100040e24  strb w23, [x22, #0xdc]       ; canGoNextChapter
0x100040e2c  strb w8,  [x22, #0xdd]       ; canGoPrevious
0x100040e34  strb w8,  [x22, #0xde]       ; canGoNext
0x100040e38  stp  x9, x8, [x22, #0xe0]    ; previousChapterTitle
0x100040e44  stp  x9, x8, [x22, #0xf0]    ; nextChapterTitle
0x100040e48  mov  x8, #0x6245             ; "Eb" ...
0x100040e4c  movk x8, #0x6f6f, lsl #16    ; "oo"
0x100040e50  movk x8, #0x6b,   lsl #32    ; "k"  → "Ebook"（小字符串字面量）
0x100040e58  stp  x8, x9, [x22, #0x100]   ; identifierPrefix = "Ebook"
0x100040e5c  strb w21, [x22, #0x110]      ; rightToLeft
0x100040e60  adrp x8, 0x1000b2000
0x100040e64  add  x9, x8, #0xd68          ; x9 = 0x1000b2d68（invoke）
0x100040e68  ldr  x8, [x19, #0x98]        ; context
0x100040e6c  stp  x9, x8, [x22, #0x118]   ; ★★ 写 onPreviousChapter
0x100040e70  adrp x8, 0x1000b2000
0x100040e74  add  x9, x8, #0xd78          ; x9 = 0x1000b2d78（invoke）
0x100040e78  ldr  x8, [x19, #0x90]        ; context
0x100040e7c  stp  x9, x8, [x22, #0x128]   ; ★★ 写 onNextChapter
0x100040e80  adrp x8, 0x1000b2000
0x100040e84  add  x9, x8, #0xdd4
0x100040e8c  stp  x9, x8, [x22, #0x138]   ; onPreviousPage
0x100040e90  adrp x8, 0x1000b2000
0x100040e94  add  x9, x8, #0xde4
0x100040e9c  stp  x9, x8, [x22, #0x148]   ; onNextPage
0x100040ea0  adrp x8, 0x1000b2000
0x100040ea4  add  x8, x8, #0xdf4          ; 0x1000b2df4
0x100040ea8  stp  x8, x25, [x22, #0x158]  ; onProgressScrub
0x100040eac  stp  xzr, xzr, [x22, #0x168] ; onOpenDetail = nil
0x100040eb0  ldr  d0, [x19, #0xc8]
0x100040eb4  str  d0, [x22, #0x178]       ; _sliderProgress 前半（16B 字段）
0x100040eb8  ldr  x8, [x19, #0xc0]
0x100040ebc  str  x8, [x22, #0x180]       ; _sliderProgress 后半
0x100040ec0  ldr  w8, [x19, #0x3c]
0x100040ec4  strb w8, [x22, #0x188]       ; _isScrubbingProgress
```
- 同一函数 0x100040dc0..0x100040e18 用 q 寄存器把 0x18..0xd2 分块写入 `[x22,#0x18]` 起（相当于 settings 的 0xc2 字节块），与 §1.4 的 settings 区间吻合。
- 两处 context 分别取自源 `x19+0x98` 与 `x19+0x90`；这是一次「从源结构搬运并重封装闭包」的构造。

**3.2【写点 A 的语义】invoke 跳板 = 「上一章(−1) / 下一章(+1)」**

```asm
; 0x1000b2d68（onPreviousChapter 的 invoke）
0x1000b2d68  adrp x1, 0x100050000
0x1000b2d6c  add  x1, x1, #0x554    ; x1 = 0x100051554
0x1000b2d70  mov  x0, #-0x1         ; delta = -1
0x1000b2d74  b    0x1000b2d88
; 0x1000b2d78（onNextChapter 的 invoke）
0x1000b2d78  adrp x1, 0x100050000
0x1000b2d7c  add  x1, x1, #0x554    ; 同一函数 0x100051554
0x1000b2d80  mov  w0, #0x1          ; delta = +1
0x1000b2d84  b    0x1000b2d88

0x1000b2d88  stp x22,x21,[sp,#-0x30]!
0x1000b2d8c  stp x20,x19,[sp,#0x10]
0x1000b2d90  stp x29,x30,[sp,#0x20]
0x1000b2d98  mov x19, x1                  ; 目标函数
0x1000b2d9c  mov x21, x0                  ; delta
0x1000b2da0  mov x0, #0
0x1000b2da4  bl  0x1000a1a40
0x1000b2da8  ldur x8, [x0, #-0x8]
0x1000b2dac  ldrb w8, [x8, #0x50]
0x1000b2db0  add  x9, x8, #0x10
0x1000b2db4  bic  x8, x9, x8
0x1000b2db8  add  x20, x20, x8            ; 修正上下文（x20 = Swift 闭包上下文寄存器）
0x1000b2dbc  mov  x0, x21
0x1000b2dc0  blr  x19                     ; → 0x100051554(delta)
```
- 同族（不是本题字段，但同一处一起写入，可作指纹）：
  `0x1000b2dd4`(w0=−1) / `0x1000b2de4`(w0=+1) → `0x1000517b0`（翻页语义，对应 onPreviousPage/onNextPage）；
  `0x1000b2df4` → `0x100051ae8`（onProgressScrub）。
- **`0x100051554` 的结构（已读到的部分，函数范围 0x100051554..0x1000517b0，604 字节）**
```asm
0x100051574  mov  x19, x20        ; self（class 实例）来自 x20
0x100051578  mov  x22, x0         ; delta（-1/+1）
0x1000515b8  bl   0x100051260     ; 取当前索引
0x1000515bc  tst  w1, #0x1
0x1000515c0  csinv x8, x0, xzr, eq
0x1000515c4  adds x24, x8, x22    ; ★ newIndex = current + delta
0x1000515c8  b.vs 0x1000517a4     ; 溢出分支
0x100051618  tbnz x24, #0x3f, 0x100051784   ; newIndex < 0 分支
0x10005161c  cmp  x24, x20
0x100051620  b.ge 0x100051784               ; newIndex >= count 分支
```
  另：该函数 19 次 `bl`，其中 `0x1009740e4` = `SwiftUI.State.wrappedValue.getter`（is_dump.txt:790）、`0x1009740f0` 为同族；`0x9740e4` 出现 3 次 → 说明 `goTo(delta:)` 走的是 `@State wrappedValue` 的索引/count 读写，与 §1 里 `_sliderProgress/_isScrubbingProgress` 那些 `@State` 包装字段属同一 View 家族。其余 callee：`0x10010ee48`（witness/conformance thunk，`b 0x10002aad8`，引用 0x1009d84f0 协议描述符）、`0x100043d44`。

**3.3【写点 B】函数 `0x1004000b0`（值拷贝，size 0x198）**
```asm
0x1004002b8  ldp  x8, x0, [x20, #0x118]
0x1004002bc  ldr  x21, [x19, #0x120]
0x1004002c0  stp  x8, x0, [x19, #0x118]    ; ★ 写 onPreviousChapter 槽
0x1004002c4  bl   0x100977048               ; swift_retain
0x1004002c8  mov  x0, x21
0x1004002cc  bl   0x100977030               ; swift_release
0x1004002d0  ldp  x8, x0, [x20, #0x128]
0x1004002d4  ldr  x21, [x19, #0x130]
0x1004002d8  stp  x8, x0, [x19, #0x128]    ; ★ 写 onNextChapter 槽
0x1004002dc  bl   0x100977048
0x1004002e4  bl   0x100977030
...
0x1004003dc  mov  w2, #0x198
0x1004003e0  b    0x1009768d4               ; imp.memcpy（is_dump.txt:1642）
```
- 0x1004000b0..0x1004003dc 是「赋值/拷贝」函数，带 memcpy 快路径（size 0x198）；同族 `0x1004003e4 .. 0x10040062c` 是另一份拷贝（也复制 0x118/0x128 与 0xda..0xde，且也处理 `[+0x190]` 引用）。
- 该类型比 ReaderChapterProgress **多 8 字节**（0x190 处还有一个引用字段 → 总 0x198），所以它是「与 RCP 同布局前缀 + 1 个尾字段」的**兄弟类型**，不是 RCP 本身。

### 4. 读点：闭包对在 View body 里被读走并交给 SwiftUI Button（本轮任务 3 的答案）

**4.1 读点函数 `0x1003b4c5c .. 0x1003b5788`（0xb2c 字节）**

```asm
0x1003b4c5c  stp x28,x27,[sp,#-0x60]!
...
0x1003b4c78  sub sp, sp, #0x320
0x1003b4c7c  mov x19, sp
0x1003b4c80  mov x26, x0             ; x26 = self
0x1003b4c84  str x8, [x19, #0xb8]    ; x8 = sret
```
self(x26) 相对偏移读取清单（全函数扫描结果）：
`0x118、0x128、0xda、0xdb、0xdc、0xe0、0xf0、0x100、0x63`。

```asm
; —— onPreviousChapter ——
0x1003b4f84  ldp  x20, x28, [x26, #0x118]   ; x20 = invoke, x28 = context
0x1003b4f8c  mov  x0, x28
0x1003b4f90  bl   0x100977048               ; swift_retain(context)
0x1003b4f94  adrp x0, 0x100b7e000 ; add #0xa0
0x1003b4f9c  adrp x1, 0x100989000 ; add #0xff8
0x1003b4fa4  bl   0x1000260c8               ; 取按钮标签类型 metadata
0x1003b4fac  bl   0x1003219bc               ; 标签构造
0x1003b4fb4  adrp x2, 0x10040a000 ; add #0xd80   ; 标签构建闭包
0x1003b4fbc  add  x3, x19, #0xe0
0x1003b4fc4  mov  x0, x20                   ; x0 = invoke
0x1003b4fc8  mov  x1, x28                   ; x1 = context
0x1003b4fd0  mov  x4, x24
0x1003b4fd8  str  x5, [x19, #0x20]
0x1003b4fdc  bl   0x10097412c               ; ★ SwiftUI.Button.init(action:label:)
0x1003b4fe0  ldrb w28, [x26, #0xdb]         ; canGoPreviousChapter
...
; —— onNextChapter ——
0x1003b5418  ldp  x20, x21, [x26, #0x128]   ; x20 = invoke, x21 = context
0x1003b543c  mov  x0, x21
0x1003b5440  bl   0x100977048               ; swift_retain(context)
0x1003b5444  adrp x2, 0x10040a000 ; add #0xe58   ; 标签构建闭包
0x1003b5450  mov  x0, x20                   ; x0 = invoke
0x1003b5454  mov  x1, x21                   ; x1 = context
0x1003b5458  mov  x3, x23
0x1003b545c  ldr  x4, [x19, #0x68]
0x1003b5460  ldr  x5, [x19, #0x20]
0x1003b5464  bl   0x10097412c               ; ★ SwiftUI.Button.init(action:label:)
0x1003b546c  ldrb w21, [x26, #0xdc]           ; canGoNextChapter
```
- `0x10097412c` 名字（`is_dump.txt:801`）：`imp.$s7SwiftUI6ButtonV6action5labelACyxGyyc_xyXEtcfC` = **`SwiftUI.Button.init(action:label:)`**。
- **传参约定**：Swift 的 `()->Void` 胖函数值 = (invoke, context)，此处以 `x0=invoke(=self+0x118 或 +0x128)`、`x1=context(=+0x120 或 +0x130)` 传入 Button 的 `action:` 位。**所以「点按钮时才真正调用」，`blr` 不在本二进制的 RCP 代码里，而在 SwiftUI 内部。**

**4.2 该读点的上一层调用者**

```asm
0x1003b4800  mov  x0, x22
0x1003b4804  bl   0x1003b4c5c      ; 唯一一处 bl 引用（全 full.asm 只此 1 条）
```
—— 位于函数 `0x1003b411c .. 0x1003b4ac8`（`x22` 为传入的 RCP 值指针，逐层组装 SwiftUI 视图）。

**4.3 关于「ldr 两个 word 后 blr」的否定结论（带扫描范围）**
- 以「8 条指令窗口内同时读 `[reg,#0x118]` 与 `[reg,#0x120]`（或 0x128 与 0x130）＋窗口内有 `blr`」扫全 `full.asm`：**命中 177 个窗口，其中只有 7 个含 `blr`**，逐个核对后**没有一个是 ReaderChapterProgress 的闭包调用**：
  - `0x100059c94`（`ldp x8,x0,[x22,#0x120]; ldr x1,[x22,#0x118]; ldr x8,[x8,#8]; blr x8`）= 调 `[obj+8]` 的 vtable 槽，结构不同（x22+0x120 是对象，+0x118 是它的入参）；
  - `0x100221018`（`ldr x22,[x19,#0x130]; mov x1,x22; blr x21`）= 该函数 `x19 = sp`，是栈帧上的帧内参数复制（函数 0x100220640 把入参 x4/x5/x6 存到 `[x19,#0x118/#0x120]`），不是 RCP；
  - 其余 5 个同为「x19=sp 帧内数组/其它结构」的巧合偏移。
- **结论**：RCP 的两个闭包槽在本二进制内**没有直接 `blr`**；消费方式为 §4.1 的「作为 `action:` 传给 `SwiftUI.Button.init`」。

### 5. 本轮新排除项

- 上一轮线索「`0x100040cb4..cd4` 把 x19+0x6f0/0x700/0x710 拷进 x19+0x220/x19+0x2d8 附近」：经 `LC_FUNCTION_STARTS` 核对，它与写点 A 同属**同一个函数 `0x10003fde0..0x100040fac`**；那一串 `ldr q/add x8,x19,#0x220/stur q0,[x8,#0xef]` 全是 `x19` 自身字段之间的搬移（源码 x19 也是 x19），且偏移（0x220/0x6b0/0x6d0..0x710）都在 RCP 的 0x190 之外 → **与 RCP 的两个回调槽无关，可排除**。
- 函数 `0x1004000b0` / `0x1004003e4` 服务的类型大小 0x198（含 0x190 处引用字段），是「同布局前缀 + 1 尾字段」的兄弟类型 → 它们的 0x118/0x128 写入**只能作为「同布局类型的通用拷贝形态」引用**，不能直接当作 RCP 的写点；RCP 的写点用 §3.1。

## 未证实

1. **写点 A 的目标结构体类型名未确定。** 事实：`0x10003fde0` 是 sret 返回，输出结构体大小 **0x329**（调用点 `0x10003d294 mov w2,#0x329` + 紧随 `bl 0x1009768d4(memcpy)`，且函数末 `0x100040f7c strb w0,[x22,#0x328]`）；其 0x00..0x190 的字段布局与 ReaderChapterProgress 完全一致（10 处以上偏移+类型宽度同时吻合），但 0x190..0x329 还有约 20 个字段（0x190、0x1a0、0x1b0、0x1b8、0x1c8、0x1d0、0x1d8、0x1e0、0x1e8、0x1f8、0x208、0x210、0x218、0x220、0x228、0x230、0x238、0x239..、0x2a8、0x2b0、0x2d0、0x2e0、0x300、0x320、0x328）。两种解释尚未区分：(a) 它是另一个 View 类型，前 0x190 字节与 RCP 同布局（复制声明后加字段）；(b) 它把一个 ReaderChapterProgress 成员放在偏移 0。「0x100040e6c 写的是 index 12 = onPreviousChapter 槽」这一点不受影响，但「该对象是否就是一个独立 RCP 实例」仍需下一轮用 metadata 反查（方法：对 0x329 类型找 `mov w2,#0x329` 处的 `[x19,#0x98]` 元数据来源）。
2. **`0x100051554`（章节步进）分支体尚未走完**：只确认到「current + delta → 负/越界分支 → 非越界路径（含 `0x1009740e4 SwiftUI.State.wrappedValue` 读写）」，未证实其非越界分支是否真去 `spine ±1 → href → URL`（这是本轮 25 分钟预算外的部分）。
3. **`0x1003b4c5c` 的 `self` 归属**：按字段偏移读取集（0x118/0x128/0xda/0xdb/0xdc/0xe0/0xf0/0x100）可判定它读的是 ReaderChapterProgress 布局，但该函数没有直接被任何 witness table 以 chained pointer 引用（数据段 0 命中；rel32 命中 0），仅有一处 text 内 `bl`（0x1003b4804）→ 说明它是被同模块静态调用（很可能是 `body` 里的内联子视图构造器），其符号名未取。
4. `_isScrubbingProgress` 的字段类型（0x188）只确认为 1 字节读取（`0x1004003a8 ldrb w8,[x20,#0x188]`）+ 总大小 0x190 推断，`@State` 包装的精确类型串未解析（符号引用，非明串）。

## 证据索引

| 项 | 地址 | 依据 |
|----|------|------|
| RCP descriptor | 0x1009db9ac | 本轮 §1.1 十六进制 |
| RCP Name "ReaderChapterProgress" | 0x10098d430 | rel32 from 0x1009db9b4 |
| AccessFunctionPtr | 0x10040071c | `adrp x0,0x100b30000; add #0x160; mov x1,#0; ret` |
| metadata 对象 | 0x100b30160 | 同上 |
| 偏移向量（20×u32） | 0x100b30170..0x100b301c0 | §1.3 原始字节 |
| field descriptor | 0x100aa937c（记录区 0x100aa938c） | 上一轮 + 本轮解析 |
| onPreviousChapter 槽 | 0x118 / 0x120（index 12） | 向量 idx12=0x118；名字 0x100a98560 |
| onNextChapter 槽 | 0x128 / 0x130（index 13） | 向量 idx13=0x128；名字 0x100a98572 |
| 写点 A（前章） | `0x100040e6c stp x9,x8,[x22,#0x118]` | 函数 0x10003fde0 |
| 写点 A（后章） | `0x100040e7c stp x9,x8,[x22,#0x128]` | 同上 |
| 跳板（−1） | 0x1000b2d68 → 0x100051554 | `mov x0,#-1` |
| 跳板（+1） | 0x1000b2d78 → 0x100051554 | `mov w0,#1` |
| 公共跳板体 | 0x1000b2d88（`blr x19`） | §3.2 |
| 翻页跳板 | 0x1000b2dd4 / 0x1000b2de4 → 0x1000517b0 | 同行 |
| scrub 跳板 | 0x1000b2df4 → 0x100051ae8 | 同行 |
| 章节步进函数 | 0x100051554..0x1000517b0 | `adds x24,x8,x22`（current + delta） |
| 写点 B（拷贝） | `0x1004002c0` / `0x1004002d8` | 函数 0x1004000b0，size 0x198，memcpy@0x1004003dc |
| 读点（前章） | `0x1003b4f84 ldp x20,x28,[x26,#0x118]` | 函数 0x1003b4c5c |
| 读点（后章） | `0x1003b5418 ldp x20,x21,[x26,#0x128]` | 同上 |
| 消费（Button） | `0x1003b4fdc` / `0x1003b5464` → 0x10097412c | is_dump.txt:801 = SwiftUI.Button.init(action:label:) |
| 读点上层调用 | `0x1003b4804 bl 0x1003b4c5c`（唯一） | 函数 0x1003b411c..0x1003b4ac8 |
| 0x329 目标结构体大小 | `0x10003d294 mov w2,#0x329`；`0x100040f7c strb w0,[x22,#0x328]` | §5/未证实1 |
| 函数表（本轮生成） | `/tmp/txtr/funcstarts.json` | LC_FUNCTION_STARTS，30460 项 |
| 偏移扫描中间结果 | `/tmp/txtr/r129b_scan.pkl` | 每函数 `#0x..]` 偏移集 + 0x118/0x120/0x128/0x130 读写指令 |

## 可直接实现的部分

**（1）数据结构（按物理布局复刻，字段名/顺序/宽度均为实测）**

```swift
struct ReaderChapterProgress {            // size 0x190, align 8
    var pageProgress: Double              // +0x00
    var chapterTitle: String              // +0x08
    var settings: Settings                // +0x18  (0xc2 字节)
    var previewEnabled: Bool              // +0xda
    var canGoPreviousChapter: Bool        // +0xdb
    var canGoNextChapter: Bool            // +0xdc
    var canGoPrevious: Bool               // +0xdd
    var canGoNext: Bool                   // +0xde
    var previousChapterTitle: String      // +0xe0
    var nextChapterTitle: String          // +0xf0
    var identifierPrefix: String          // +0x100  （实测字面量 "Ebook"）
    var rightToLeft: Bool                 // +0x110
    var onPreviousChapter: () -> Void     // +0x118 / +0x120
    var onNextChapter: () -> Void         // +0x128 / +0x130
    var onPreviousPage: () -> Void        // +0x138 / +0x140
    var onNextPage: () -> Void            // +0x148 / +0x150
    var onProgressScrub: (Double) -> Void // +0x158 / +0x160
    var onOpenDetail: (() -> Void)?       // +0x168 / +0x170
    var _sliderProgress: Double           // +0x178 (16 字节包装)
    var _isScrubbingProgress: Bool        // +0x188
}
```

**（2）构造时两个闭包的语义（0x1000b2d68 / 0x1000b2d78 直接翻译）**

```swift
onPreviousChapter = { self.goTo(delta: -1) }     // 跳板 mov x0,#-1 → 0x100051554
onNextChapter     = { self.goTo(delta: +1) }     // 跳板 mov w0,#1 → 0x100051554
onPreviousPage    = { self.turnPage(delta: -1) } // 0x1000b2dd4 → 0x1000517b0
onNextPage        = { self.turnPage(delta: +1) } // 0x1000b2de4 → 0x1000517b0
identifierPrefix  = "Ebook"                      // 0x100040e48..0x100040e58 实测
onOpenDetail      = nil                          // 0x100040eac stp xzr,xzr
```

**（3）消费方式（0x1003b4c5c 的写法，等价伪代码）**

```swift
var body: some View {
    // ...
    Button(action: onPreviousChapter) { label_prev }     // 0x1003b4f84 读 pair → 0x1003b4fdc Button.init
    Button(action: onNextChapter)     { label_next }     // 0x1003b5418 读 pair → 0x1003b5464 Button.init
}
// 读点判定条件（可用于校验复刻）：self 偏移读取集 = {0xda,0xdb,0xdc,0xe0,0xf0,0x100,0x118,0x128}
```

**（4）章节步进函数骨架（0x100051554，只填已证实部分）**

```swift
func goTo(delta: Int) {                       // x0 = delta（±1），self 在 x20
    let current = currentIndex()              // bl 0x100051260（返回值带 tag：tst w1,#1 / csinv）
    let newIndex = current + delta            // 0x1000515c4 adds x24, x8, x22（溢出 → 0x1000517a4）
    if newIndex < 0 { return }                // 0x100051618 tbnz x24,#63 → 0x100051784
    let count = countValue()                  // 0x1000515e0 ldp x25,x26,[x8] / [x20,#0x10]
    if newIndex >= count { return }           // 0x10005161c cmp x24,x20；b.ge 0x100051784
    // ... 其余分支本轮未走完（见「未证实」2）
}
```

**（5）给交叉验证用的硬锚点（可写进自动化断言）**

```text
RCP metadata       = 0x100b30160  (accessor 0x10040071c)
RCP fov            = 0x100b30170  (20 × u32)
idx12 offset       = 0x118        idx13 offset = 0x128
store (prev)       = 0x100040e6c  stp x9,x8,[x22,#0x118]      invoke=0x1000b2d68 ctx=[x19+0x98]
store (next)       = 0x100040e7c  stp x9,x8,[x22,#0x128]      invoke=0x1000b2d78 ctx=[x19+0x90]
load  (prev)       = 0x1003b4f84  ldp x20,x28,[x26,#0x118]
load  (next)       = 0x1003b5418  ldp x20,x21,[x26,#0x128]
consume            = 0x10097412c  SwiftUI.Button.init(action:label:)
step function      = 0x100051554  (delta in x0; adds x24, x8, x22)
```
