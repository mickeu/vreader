# EPUB 跨章 CFG 补证 4（第 137 轮）：0x100051554 非越界分支落地 + 0x329「结构体」类型追源

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（Mach-O arm64，image base `0x100000000`，全为 vaddr；fileoff = vaddr-0x100000000）。
> 工具：`r2 -e bin.cache=true -c 'e asm.bytes=true; s <addr>; pd N'`（带字节原文，本轮所有指令行均取自 r2 字节级输出）、Python 直读文件字节（chained fixup / rel32 descriptor / `__swift5_typeref` 记录）、`ir` 重定位表（`/tmp/txtr/r137_relocs.txt`，GOT 绑定符号名）。
> 结构：`funcstarts.json`（LC_FUNCTION_STARTS，30460 函数）确认 `0x100051554..0x1000517b0`（0x25c 字节）、`0x100051260..0x1000513f0`（0x190 字节）、`0x100043d44..0x1000440e8`（0x3a4 字节）、`0x10003fde0..0x100040fb0`。

---

## 已闭合（带证据）

### A. 0x100051554 的身份与入参（闭）

**A.1 跳板（谁把 ±1 传进来）—— 0x1000b2d68 / 0x1000b2d78 / 0x1000b2d88**

```asm
0x1000b2d68  adrp x1, 0x100051000
0x1000b2d6c  add  x1, x1, #0x554     ; x1 = 0x100051554   ← onPreviousChapter 的 invoke
0x1000b2d70  mov  x0, #-1            ; x0 = delta = -1
0x1000b2d74  b    0x1000b2d88
0x1000b2d78  adrp x1, 0x100051000
0x1000b2d7c  add  x1, x1, #0x554     ; 同一目标 0x100051554 ← onNextChapter 的 invoke
0x1000b2d80  mov  w0, #1             ; x0 = delta = +1
0x1000b2d84  b    0x1000b2d88
0x1000b2d88  stp  x22, x21, [sp, #-0x30]!
0x1000b2d98  mov  x19, x1            ; x19 = 目标函数 0x100051554
0x1000b2d9c  mov  x21, x0            ; x21 = delta
0x1000b2da0  mov  x0, #0
0x1000b2da4  bl   0x1000a1a40        ; ★ EbookReaderView metadata accessor（见 A.3）
0x1000b2da8  ldur x8, [x0, #-8]      ; x8 = [metadata-8]（VWT 指针，见 §证据索引 E2）
0x1000b2dac  ldrb w8, [x8, #0x50]    ; w8 = VWT+0x50 的 low byte（对齐掩码，读作 alignment-1）
0x1000b2db0  add  x9, x8, #0x10
0x1000b2db4  bic  x8, x9, x8         ; x8 = (align+0x10) & ~align  → 典型值 0x10
0x1000b2db8  add  x20, x20, x8       ; ★ self = closure context x20 + 0x10（闭包捕获盒内偏移）
0x1000b2dbc  mov  x0, x21            ; delta
0x1000b2dc0  blr  x19                ; → 0x100051554(delta)
```
- **事实**：`0x100051554` 只被这一对跳板引用；`x0` 入参就是常量 −1 / +1；`x20`（Swift 闭包上下文寄存器）在跳板内被**加上由 EbookReaderView 的 value-witness 推出的 0x10**，因此函数体内的 `self`（`x19=x20`）是 **EbookReaderView 值指针**（非 RCP 指针）。
- 依据：上述指令原文；`0x1000a1a40` = `adrp x1,0x100b6e000+0x7b8 / adrp x2,0x1009d7000+0xd74 / b 0x10002aad8`（→ `swift_getSingletonMetadata`）；descriptor `0x1009d7d74` 的 name 解出为 **`EbookReaderView`**（flags 0x10051，kind 17=Struct，parent 0x1009d7264=`txt_reader` module）。

**A.2 0x100051554 形参约定（闭）**

```asm
0x100051554  stp x28, x27, [sp, -0x60]! ... (保存 x20..x28, x29/x30)
0x100051574  mov x19, x20            ; x19 = self（EbookReaderView 值指针）
0x100051578  mov x22, x0             ; x22 = delta（-1/+1）
```
即签名等价：`closure (delta: Int) -> Void`，`self` 经 x20 进入（本二进制内的 Swift 闭包约定）。

**A.3 当前索引与 `newIndex = current + delta`（闭）**

```asm
0x10005157c  adrp x0, 0x100b6e000 ; add x0,x0,#0xf0   ; x0 = 0x100b6ef0（lazy metadata cache 槽）
0x100051584  adrp x1, 0x10097f000 ; add x1,x1,#0x530   ; x1 = 0x10097f530（typeref 记录）
0x10005158c  bl   0x1000260c8     ; getTypeByMangledNameInContext2 → metadata
0x100051590  ldur x8, [x0, #-8]   ; VWT
0x100051594  ldr  x9, [x8, #0x40] ; VWT+0x40 = size
0x100051598  add  x8, x9, #0xf
0x10005159c  and  x8, x8, #~0xf   ; 16 对齐
0x1000515a0  adrp x16, 0x100b19000 ; ldr x16,[x16,#0xf28] ; blr x16   ; __chkstk（栈探测）
0x1000515ac  mov  x9, sp
0x1000515b0  sub  x21, x9, x8
0x1000515b4  mov  sp, x21         ; ★ x21 = 动态栈上缓冲（大小 = 该 typeref 类型的 size）
0x1000515b8  bl   0x100051260     ; ★ 当前索引（返回 x0=Int, w1=Optional 标记）
0x1000515bc  tst  w1, #1
0x1000515c0  csinv x8, x0, xzr, eq  ; (w1&1)==0 → x8 = x0；否则 x8 = -1（nil 视作 -1）
0x1000515c4  adds x24, x8, x22    ; ★ newIndex = current + delta（同时置标志）
0x1000515c8  b.vs 0x1000517a4     ; 溢出 → brk 1（trap）
```
- **typeref 0x10097f530 解出 = `Optional<EbookSearchTarget>`**（闭）：
  记录 8 字节 `lo=0x6b6be, hi=7` → 串地址 `0x10097f530+0x6b6be = 0x1009eabee`，7 字节 = `02 a1 d5 12 00 53 67` =
  `\x02` 符号引用（field@0x1009eabef + 0x12d5a1 = **`0x100b18190`**，__got 槽；chained fixup 原始字 `0x00100000009d84f0` → 低 36 位 0x9d84f0 → **`0x1009d84f0`**）+ 后缀 `Sg`（= Optional）。`0x1009d84f0` descriptor name = **`EbookSearchTarget`**（fields@0x100aa3eb4，5 字段 id/section/range/annotationAnchor/savedLocation）。
- **0x100051260 的语义**（事实+推断）：闭包体，读 `self` 的 **field 12 `_catalog`**（`ldrsw x8,[meta,#0x40]` → offset = fov[(0x40-0x10)/4]=index12）与 **field 13 `_selectedCatalogID`**；先 `bl 0x100030e08` 取得 `Int?` 目标 id；再在 `_catalog` 数组里做线性查找（stride 0x50，比较 `[elem+0x00]`）返回命中下标（`x0=下标, w1=0`）或未命中回头走默认分支（返回 `w1&1` 标记）。
  - 关键指令：`0x1000512d4 ldr x10,[x0,x9]`（x9 从 0x20 起，步进 0x50）= 元素 +0x00；`0x1000512d8 cmp x10,x21`；`0x1000512dc b.eq 0x1000513e4`（命中 → `w19=0`）；`0x1000513c4 and w1,w19,#1; 0x1000513c8 mov x0,x20`（返回）。**索引单位 = `_catalog` 元素下标（0x50 步长）**。

**A.4 越界检查（闭）**

```asm
0x1000515cc  mov x0, #0
0x1000515d0  bl  0x1000a1a40        ; EbookReaderView metadata → x23
0x1000515d8  ldrsw x8, [x0, #0x40]  ; fov[12] = _catalog 偏移
0x1000515dc  add x8, x19, x8
0x1000515e0  ldp x25, x26, [x8]     ; 拷出 _catalog 的 16 字节 State<[EbookCatalogEntry]> 包装值
0x1000515e4  stp x25, x26, [x29, -0x98]
0x1000515e8  adrp x0,0x100b6e000 ; add x0,x0,#0xd08   ; 0x100b6ed08
0x1000515f0  adrp x1,0x10097b000 ; add x1,x1,#0xfa0   ; typeref 0x10097bfa0
0x1000515f8  bl  0x1000260c8        ; metadata of State<[EbookCatalogEntry]> → x22
0x100051600  sub x8, x29, #0xb0     ; sret out
0x100051604  sub x20, x29, #0x98    ; self(&State 包装值)
0x100051608  bl  SwiftUI.State.wrappedValue.getter   ; 0x1009740e4
0x10005160c  ldur x0, [x29, -0xb0]  ; x0 = 数组缓冲
0x100051610  ldr  x20, [x0, #0x10]  ; count
0x100051614  bl  swift_bridgeObjectRelease
0x100051618  tbnz x24, #0x3f, 0x100051784  ; newIndex < 0 → 直接返回（ret）
0x10005161c  cmp  x24, x20
0x100051620  b.ge 0x100051784              ; newIndex >= count → 直接返回（ret）
```
- **typeref 0x10097bfa0 解出 = `SwiftUI.State<[EbookCatalogEntry]>`**（闭）：8 字节记录 → `0x10097bfa0+0x6f280 = 0x1009eb220`，16 字节 = `02 470e1300 79 53 61 79 01 2ecbfeff 47 47`：
  - `\x02`→`0x100b1c068`（GOT SET_64，**`SwiftUI.State...VMn`**，`ir` 第 1687 行）→ 即 `7SwiftUI5StateV`；
  - `y Say` + `\x01`→`0x1009d7d58`（descriptor **`EbookCatalogEntry`**，8 字节中 `field@0x1009eb22a - 0x134d2`）+ `GG` = `State<Array<EbookCatalogEntry>>`。
- **越界分支=空操作（闭）**：`b.vs`（brk）、`tbnz`（ret）、`b.ge`（ret）、`0x100051644 b.hs 0x1000517a8`（brk 1，越界陷阱）、`0x1000516c4 b.hs 0x1000517ac`（brk 1）。

### B. 非越界分支逐条（本轮任务 1 的答案）

**B.1 读 `_catalog[newIndex]`（第一步）**

```asm
0x100051624  stp x25, x26, [x29, -0x98]   ; 再拷一份 State 包装值
0x100051628..0x100051634  / x0=x22 / sret=[x29-0xb0] / bl State.wrappedValue.getter   ; 取数组
0x100051638  ldur x0, [x29, -0xb0]        ; 数组缓冲
0x10005163c  ldr  x8, [x0, #0x10]         ; count
0x100051640  cmp  x24, x8
0x100051644  b.hs 0x1000517a8             ; → brk 1（编译器知道这里不越界）
0x100051648  add  x8, x24, x24, lsl #2    ; 5*i
0x10005164c  lsl  x27, x8, #4             ; ★ stride 0x50 → x27 = 0x50*newIndex
0x100051650  add  x8, x0, x27
0x100051654  ldr  x20, [x8, #0x20]        ; ★ element+0x00 = EbookCatalogEntry.id（Int）
0x100051658  bl   swift_bridgeObjectRelease
```

**B.2 `_selectedCatalogID = element.id`（写 @State）**

```asm
0x10005165c  ldrsw x8, [x23, #0x44]       ; fov[13] = _selectedCatalogID 偏移
0x100051660  add  x8, x19, x8
0x100051664  ldr  x9, [x8]                ; State 包装值（24B 原始拷贝）
0x100051668  ldrb w10, [x8, #8]
0x10005166c  ldr  x8, [x8, #0x10]
0x100051670  stur x9, [x29, -0x98]
0x100051674  sturb w10, [x29, -0x90]
0x100051678  stur x8, [x29, -0x88]
0x10005167c  stur x20, [x29, -0xb0]       ; newValue.isome = element.id
0x100051680  sturb wzr, [x29, -0xa8]      ; Optional<Int> 标记字节 = 0
0x100051684  adrp x0,0x100b6f000+0x440    ; 0x100b6f440
0x10005168c  adrp x1,0x10097c000+0x4b8    ; typeref 0x10097c4b8
0x100051694  bl   0x1000260c8             ; metadata of State<Int?>
0x100051698  mov  x1, x0
0x10005169c  sub  x0, x29, #0xb0
0x1000516a0  sub  x20, x29, #0x98
0x1000516a4  bl   SwiftUI.State.wrappedValue.setter  ; 0x1009740f0
```
- typeref 0x10097c4b8 解出 = **`SwiftUI.State<Int?>`**（闭）：串 11 字节 `02 43eb0b00 79 53 69 53 67 47`；`\x02`→`0x100b1c068`（SwiftUI.State…VMn）→ `y SiSg G`。

**B.3 重新取 catalog[newIndex]，拷出条目字段**

```asm
0x1000516a8  stp x25, x26, [x29, -0x98]   ; State 包装值复位
0x1000516ac..0x1000516b4  getter → 数组
0x1000516b8  ldur x20, [x29, -0xb0]
0x1000516bc  ldr  x8, [x20, #0x10]
0x1000516c0  cmp  x24, x8
0x1000516c4  b.hs 0x1000517ac             ; brk 1
0x1000516c8  add  x8, x20, x27            ; &element[i]
0x1000516cc  ldp  x22, x24, [x8, #0x30]   ; element+0x10 = title 第 2 字；element+0x18 = section(Int)
0x1000516d0  ldrb w25, [x8, #0x68]        ; element+0x48 = pdfPoint 的 Optional 标记字节
0x1000516d4  ldur q1, [x8, #0x58]         ; element+0x38..0x47（pdfPoint 16 字节载荷）
0x1000516d8  ldur q0, [x8, #0x48]         ; element+0x28..0x37（fragment：String 16 字节）
0x1000516dc  stp  q0, q1, [x29, -0xd0]
0x1000516e0  mov  x23, v0.d[1]            ; element+0x30 = fragment 的 String 对象字
0x1000516e8  bl   swift_bridgeObjectRetain   ; retain(fragment.obj)
0x1000516f0  bl   swift_bridgeObjectRetain   ; retain(title.obj)
0x1000516f8  bl   swift_bridgeObjectRelease  ; release(数组临时)
0x100051700  bl   swift_bridgeObjectRelease  ; release(title.obj)
```
**据此还原 `EbookCatalogEntry` 的**（闭，来自代码读偏移 + 描述符字段表 0x100aa2f74）：

| 元素偏移 | 字段（fielddesc 顺序 0..5） | 类型 | 本轮证据 |
|---|---|---|---|
| 0x00 | `id` | `Si` Int | `0x100051654 ldr x20,[x8,#0x20]`；`0x1000512d4/2d8` 与 Int 比较 |
| 0x08 | `title` | `SS` String | `0x1000516cc ldp …,[x8,#0x30]`（title 第 2 字在 +0x10） |
| 0x18 | `section` | `Si` Int | `0x1000516cc` 的 x24；`0x100051714` 落 [x29-0x98] |
| 0x20 | `depth` | `Si` Int | 本闭包未读（未证实用途，字段表已证存在） |
| 0x28 | `fragment` | `SSSg` String? | `0x1000516d8 ldur q0,[x8,#0x48]` |
| 0x38 | `pdfPoint` | 16B 载荷 + 0x48 字节标记（= 17B→对齐） | `0x1000516d4 ldur q1,[x8,#0x58]` + `0x1000516d0 ldrb w25,[x8,#0x68]` |
| 合计 0x49 | → stride 0x50 | | `0x100051648..64c`（5*i << 4） |

**B.4 构造两个参数并调 `0x100043d44`（本函数唯一「动作」出口）**

```asm
0x100051704  mov  w8, #1
0x100051708  sturb w8,  [x29, -0xb0]      ; L+0x00 = 1
0x10005170c  sturb w25, [x29, -0xa0]      ; L+0x10 = pdfPoint 标记
0x100051710  stp  xzr, xzr, [x29, -0x90]  ; L+0x20/L+0x28 = 0
0x100051714  stur x24, [x29, -0x98]       ; L+0x18 = section
0x100051718  sturb w8,  [x29, -0x80]      ; L+0x30 = 1
0x10005171c  ldp  q0, q1, [x29, -0xd0]
0x100051720  stur q1, [x29, -0x68]        ; L+0x48 = pdfPoint 16B
0x100051724  stur q0, [x29, -0x78]        ; L+0x38 = fragment 16B
0x100051728  sturb w25, [x29, -0x58]      ; L+0x58 = pdfPoint 标记
0x10005172c  mov  x0, #0
0x100051730  bl   0x10010ee48             ; EbookSearchTarget metadata（desc 0x1009d84f0）
0x100051734  mov  x3, x0
0x100051738  ldur x8, [x0, #-8]           ; VWT
0x10005173c  ldr  x8, [x8, #0x38]         ; ★ VWT 第 7 槽（0x38）
0x100051740  mov  x0, x21                 ; 目的 = 栈上 Optional<EbookSearchTarget>（B/A.3 的 x21）
0x100051744  mov  w1, #1
0x100051748  mov  w2, #1
0x10005174c  blr  x8                      ; 递推式间接调用（VWT 槽，见 E2）
0x100051750  sub  x0, x29, #0x98          ; ★ 参数 1 = &L[0x18]（上面拼出的局部值）
0x100051754  mov  x1, x21                 ; ★ 参数 2 = Optional<EbookSearchTarget>
0x100051758  mov  w2, #0                  ; ★ 参数 3 = false
0x10005175c  mov  x20, x19                ; 恢复 self 到 x20
0x100051760  bl   0x100043d44             ; ★★ 出口：EbookReaderView 内部跳转例程
0x100051764  mov  x0, x23
0x100051768  bl   swift_bridgeObjectRelease
0x10005176c  adrp x1,0x100b6e000+0xf0     ; cache 0x100b6ef0
0x100051774  adrp x2,0x10097f000+0x530    ; typeref 0x10097f530
0x10005177c  mov  x0, x21
0x100051780  bl   0x100029a38             ; 销毁 x21（内部：VWT[1] = destroy，见 E2）
0x100051784  … 收尾 ret
```

**B.5 本函数全部 `bl/blr` 清单（证明「没有 spine / href / URL / 加载」）**

本轮对该函数 0x25c 字节扫出的全部 21 条调用：

| 地址 | 目标 | 说明 |
|---|---|---|
| 0x10005158c | 0x1000260c8 | 取 metadata（Optional\<EbookSearchTarget\>） |
| 0x1000515a8 | blr x16（[0x100b19f28]） | `__chkstk` 型栈探测 |
| 0x1000515b8 | 0x100051260 | 当前目录索引 |
| 0x1000515d0 | 0x1000a1a40 | EbookReaderView metadata |
| 0x1000515f8 | 0x1000260c8 | State<[EbookCatalogEntry]> metadata |
| 0x100051608 / 5? / 0x100051634 / 0x1000516b4 | 0x1009740e4 | `SwiftUI.State.wrappedValue.getter` ×3 |
| 0x1000516a4 | 0x1009740f0 | `SwiftUI.State.wrappedValue.setter` |
| 0x100051694 | 0x1000260c8 | State\<Int?\> metadata |
| 0x100051730 | 0x10010ee48 | EbookSearchTarget metadata |
| 0x10005174c | blr x8 | VWT 第 7 槽（Optional 载荷标签写入） |
| 0x100051760 | 0x100043d44 | ★ 唯一业务出口（见 B.6） |
| 0x100051780 | 0x100029a38 | 销毁栈上 Optional |
| 其余 | swift_bridgeObjectRetain/Release | 引用计数（5 处） |

- **否定结论（闭）**：函数体内**没有任何** spine/章节数组访问、**没有** href / URL / 字符串拼接（无 String 构造/无字面量加载，只有 bridge retain/release）、**没有任何** ObjC 消息发送（无 `objc_msgSend`/selector 引用）与加载函数调用。所谓「spine±1→href→加载」在本函数内**不存在**；`±1` 的落点是 **`_catalog`（目录条目）下标 ±1**。

**B.6 `0x100043d44` 的性质（部分闭合，内部未展开）**

- 函数体 0x3a4 字节（`0x100043d44..0x1000440e8`），共 10 处 `bl` 调用点（全 binary）；本轮只闭合到「它是 EbookReaderView 的内部跳转例程」：
  - `0x100043e0c ldr x22, [x25]` → 取入参 1 的第 1 字（= 我们传的 **section(Int)**）。
  - `0x100043e10 tbnz x22, #0x3f, 0x1000440c8`：负值直接返回。
  - `0x100043e18 bl 0x10002fe8c`（= 按 Book.format 返回页数，见 进度.md 130b 轮）→ `0x100043e1c cmp x22, x0; 0x100043e20 b.ge → 返回`：**section 必须 < pageCount**，否则不动作。
  - 之后：按 w26（=我们传的 0）跳 `0x100043bfc`；读 `[EbookReaderView meta + 0xf0]` → fov[56] = `_foregroundPaintTask`；若 State 值非空则调 `Task.cancel`（`0x100043e9c bl sym.imp.cancel…yF`）；再有 Foundation `UUID()`（`0x100044068`）、数处 State setter（`0x1009740f0`）、`0x100049a6c` 等。
  - 其它调用者（`bl 0x100043d44` 全 10 处）：0x100036cf8、0x100043bb4、0x100048d00、0x100049a3c、0x10004a11c、**0x100051760**、0x100051a10、0x100051e0c、0x100054338、0x100054568 —— 全部落在 `0x10003xxxx..0x10005xxxx` 的 EbookReaderView 闭包区，属同一 View 的多个动作入口。

### C. 0x329 字节对象究竟是什么（本轮任务 2 的答案）

**C.1 `0x10003fde0` 开头：x22 的类型来源（闭）**

```asm
0x10003fde0  stp d15,d14…
0x10003fe0c  sub  sp, sp, #0x730
0x10003fe10  mov  x19, sp
0x10003fe14  mov  x23, x20        ; self（闭包上下文）
0x10003fe18  mov  x22, x8         ; ★ x22 = x8 = sret 输出指针（由调用方给）
0x10003fe2c  mov  x0, #0
0x10003fe30  bl   0x1000a1a40     ; EbookReaderView metadata
0x10003fe34  ldur x8, [x0, #-8]
0x10003fe3c  ldr  x25, [x8, #0x40] ; EbookReaderView 的 size
0x10003fe50..0x10003fee4  6 次「sp -= align16(size)」→ 6 块栈上 EbookReaderView 临时值（[x19+0xc8/0xc0/0xb8/0xa0/0x90…]）
0x10003feec  ldrsw x8, [x0, #0x14] ; fov[1] = _settings
```
- **`0x10003fde0` 不声明返回类型**：它是 sret 函数，返回类型完全由**调用方**决定；`x22`/`x8` 只是「调用方给的 0x329 字节槽」。
- 调用方 = `0x10003c564..0x10003e1a0`（一个 SwiftUI View 组合体 body），实证：
  ```asm
  0x10003d27c  add  x8, x19, #0xb30       ; sret 槽
  0x10003d280  mov  x20, x28              ; self
  0x10003d284  bl   0x10003fde0           ; 写入 0x329 字节
  0x10003d288  add  x1, x19, #0xb30
  0x10003d290  mov  x0, x24
  0x10003d294  mov  w2, #0x329            ; ★ memcpy 长度 = 0x329
  0x10003d298  bl   memcpy
  0x10003d2a0  ldr  x1, [x19, #0x90]      ; ★ 枚举 metadata
  0x10003d2a4  mov  w2, #1
  0x10003d2a8  bl   swift_storeEnumTagMultiPayload  ; ★ tag = 1
  ```

**C.2 该 0x329 类型 = 编译器合成的 SwiftUI 组合类型（非用户 nominal 结构体）**

- `[x19+0x90]` 的 metadata 来自 `0x10003c640..0x10003c650`：
  `adrp x0,0x100b6f000+0x250`（cache **0x100b6f250**）/ `adrp x1,0x10097c000+0x398`（**typeref 0x10097c398**）/ `bl 0x1000260c8`。
- typeref 0x10097c398：记录 8 字节 `lo=0xe106c, hi=178` → 串地址 `0x100a03b14`，178 字节。逐个符号引用解析（Python 解 rel32 → GOT 用 `ir` 绑定名 / 非 GOT 用 chained rebase）：

| mangled 内位置 | 种类 | 解出 |
|---|---|---|
| 0x100a03b14 | 02 → GOT 0x100b1b3a0 | `SwiftUI._ConditionalContent.Storage…VMn`（**`_ConditionalContent.Storage` 枚举**） |
| 0x100a03b1a | 02 → GOT 0x100b1aed8 | `SwiftUI.ModifiedContent…VMn` |
| 0x100a03b23 | 02 → GOT 0x100b1bc68 | `SwiftUI.View….FQOMQ`（View 协议一致性描述符） |
| 0x100a03b3e | 02 → 0x100b18198 rebase | `0x1009db9e4` = **`ReaderCatalogList`**（flags 0xd1, kind 17） |
| 0x100a03b44 | 01 → 0x1009d7d58 | **`EbookCatalogEntry`** |
| 0x100a03b49 | 02 → 0x100b18238 rebase | `0x1009db9c8` = **`ReaderCatalogItemRow`** |
| 0x100a03b4f | 02 → GOT 0x100b1ae50 | `SwiftUI._PaddingLayout` |
| 0x100a03b5b | 02 → GOT 0x100b1b028 | `SwiftUI._FlexFrameLayout` |
| 0x100a03b64 | 02 → GOT 0x100b1b648 | `SwiftUI._BackgroundStyleModifier` |
| 0x100a03b6a | 02 → GOT 0x100b1bf70 | `SwiftUI.Color` |
| 0x100a03b71 | 02 → GOT 0x100b1b038 | `SwiftUI._OverlayModifier` |
| 0x100a03b77 | 02 → GOT 0x100b1c208 | `SwiftUI.Divider` |
| 0x100a03b82 | 02 → GOT 0x100b1b800 | `SwiftUI.AccessibilityAttachmentModifier` |
| 0x100a03b88 | 02 → GOT 0x100b1b478 | `SwiftUI._TransactionModifier` |
| 0x100a03ba3 | 02 → 0x100b18270 rebase | `0x1009db9ac` = **`ReaderChapterProgress`** |
| 0x100a03ba8 | 02 → GOT 0x100b1b820 | `SwiftUI._EnvironmentKeyTransformModifier` |

- **结论（闭）**：这 0x329 字节**不是**一个用户声明的结构体，而是 **`SwiftUI._ConditionalContent<…>.Storage`（SwiftUI 视图组合/if-else 的枚举存储）** 的一个具体泛型特化实例；它是编译器合成类型，**没有独立的 nominal descriptor / fieldmd 字段表**（上表的 descriptor 全是它的泛型实参/修饰器）。调用方再用 `swift_storeEnumTagMultiPayload(…, w2=1)` 写入 tag=1，与「`_ConditionalContent` 的第二分支（FalseContent）」一致（推断，标记见未证实 2）。
- 因此前轮「0x329 结构体的类型名」问题的正确答法是：**该名字不存在于用户类型层；对象类型由 typeref 0x10097c398 给出，其顶层 nominal 是 `SwiftUI._ConditionalContent.Storage`**；`0x10003fde0` 写出的前 0x190 字节与 `ReaderChapterProgress`(0x1009db9ac) 逐字段一致 —— 这就是该组合视图里内嵌的 RCP 值（它出现在泛型实参符号表里，0x100a03ba3）。
- 尾部字段（非 RCP 段）本轮只做了写入偏移登记（前轮已列 0x190…0x328）；最后 `0x100040f7c strb w0,[x22,#0x328]` 写 0x329 字节的最后一字节（w0 来源在 0x100040exx 之前的布尔计算，属未证实 3）。

---

## 未证实

1. **`0x100043d44` 内部是否触发 EPUB 加载/WebView 请求**：本轮只证到「入参 1 首字被当作页/节索引与 pageCount 比较、`_foregroundPaintTask` 被 cancel、多处 State setter、UUID()、末尾 0x100049a6c 调用」；其内部是否最终走到 `EPUBPageController`/WebView/`requestedPage` 未展开。
2. **`_ConditionalContent` 的完整 demangle 名称（哪个分支是 TrueContent/FalseContent）**：仅确认泛型实参/修饰器序列与 tag=1；两支各自的布局未区分（需要 Swift demangler 或 SwiftUI ABI 知识）。
3. **0x328 处 `w0` 的来源与语义**（0x100040f7c 之前未逐条追）。
4. **VWT 槽位语义的最终定性**：本轮用「size@0x40 / flags@0x50」+ 样本表（0x100b1ed60）推断 VWT[0]=initializeBufferWithCopyOfBuffer、VWT[1]=destroy（由 0x100029a38 实证）、VWT[7]=storeEnumTagSinglePayload；`0x10005174c` 那次 `(w1=1,w2=1)` 的具体枚举语义（对 Optional 是 .none / .some 哪一个）未证。
5. **跳板 `0x1000b2db0..b8` 的 `x20 += (align+0x10)&~align` 精确含义**：数值上（对典型 flags 低位 0x7）得 +0x10，等价「闭包盒内 EbookReaderView 值偏移」；未找到对应 Swift 运行时/ABI 定义。
6. **`0x100030e08`（当前索引来源）内部**：只证它会读 `_selectedCatalogID`(State<Int?>) 与 `_catalog`(State<[EbookCatalogEntry]>) 并返回 `Int?`；其「从 id 推到下标」的具体分支逻辑未逐条核。
7. **`0x100051260` 未命中默认分支**（0x1000512f4 之后：`0x100013418` + `0x1002c8788` 两闭包 0x1000b2e00/0x1000b2e1c）的语义未证（看似「按 count 生成下标集合后 first(where:)」）。
8. **EbookReaderView 70 字段中 #12/#13 的字段偏移数值本身**：仍是由 fov 基址 = metadata+0x10（前轮 RCP 元数据实证）+ 索引 12/13 推定，运行时元数据不落盘（`0x100b6e810` 的 fov 全 0），未直接读到 12/13 的数值。类型名字结论不依赖该偏移。

---

## 证据索引

| 项 | 地址/依据 |
|---|---|
| 闭包跳板（±1 → 0x100051554） | `0x1000b2d68`（`mov x0,#-1`）、`0x1000b2d78`（`mov w0,#1`）、公共体 `0x1000b2d88..0x1000b2dd0` |
| 目标函数范围 | `0x100051554..0x1000517b0`（funcstarts，0x25c） |
| `self` 类型 metadata accessor | `0x1000a1a40` → `0x10002aad8`（`swift_getSingletonMetadata`），descriptor `0x1009d7d74` = `EbookReaderView` |
| EbookReaderView 字段表 | `0x1009d7d74` + fields `0x100aa3018`，70 字段：@0 `book`、@1 `_settings`、@2 `onProgressChange`、…、@7 `initialSearchTarget`、@12 **`_catalog`**、@13 **`_selectedCatalogID`**（另有行 15 `_state`、17 `_pageTurnRequest` 等） |
| field 12 typeref | 与 `0x10097bfa0` 同字节串（`State<Array<EbookCatalogEntry>>`） |
| field 13 typeref | 与 `0x10097c4b8` 同字节串（`State<Optional<Int>>`） |
| metadata helper | `0x1000260c8`：`ldr x9,[x1]; asr x8,x9,#0x20; add x0,x1,w9,sxtw; mov x1,x8; bl swift_getTypeByMangledNameInContext2`（typeref 记录 = `[off32][len32]`，串地址 = 记录地址 + off32） |
| typeref 0x10097f530 | 串 7B `02 a1 d5 12 00 53 67` → GOT 0x100b18190 → rebase `0x1009d84f0`（EbookSearchTarget）+ `Sg` |
| typeref 0x10097bfa0 | 串 16B `02 470e1300 79 53 61 79 01 2ecbfeff 47 47` → GOT 0x100b1c068（`SwiftUI.State…VMn`）+ `ySay` + `0x1009d7d58`(EbookCatalogEntry) + `GG` |
| typeref 0x10097c4b8 | 串 11B `02 43eb0b00 79 53 69 53 67 47` → `SwiftUI.State…VMn` + `ySiSgG` |
| typeref 0x10097c398（0x329 类型） | 串 178B @`0x100a03b14`；符号解析表见 §C.2；cache 0x100b6f250 |
| EbookSearchTarget 描述符/字段 | `0x1009d84f0`（name 0x10097d680）、fields `0x100aa3eb4`（id/section/range/annotationAnchor/savedLocation） |
| `0x10010ee48` | `adrp x1,0x100b70000+0xda0`(0x100b70da0) / `adrp x2,0x1009d8000+0x4f0`(0x1009d84f0) → `0x10002aad8` |
| VWT 布局（样本表） | 0x100b1ed60（size 0x50/stride 0x50/flags 0x7fffffff02030007）：[0]=0x10002b868、[1]=0x100028814、[2]=0x10002883c、[3]=0x100028888、[4]=0x100028924、[5]=0x100028940、[6]=0x100028994、[7]=0x1000289dc；size@0x40、stride@0x48、flags@0x50 |
| destroy 槽实证 | `0x100029a38`：metadata→`ldur x8,[x0,-8]; ldr x8,[x8,#8]`，`x0=值, x1=metadata` 调用 |
| 0x329 写入者调用点 | `0x10003c564..0x10003e1a0` 内 `0x10003d27c..0x10003d2a8`（sret → `memcpy 0x329` → `swift_storeEnumTagMultiPayload tag=1`） |
| 0x100051554 的输出出口 | `0x100051760 bl 0x100043d44`（参数 x0=&[x29-0x98]、x1=x21、w2=0） |

---

## 可直接实现的部分

1. **「上一章/下一章」在本二进制里的真实模型 = 目录(_catalog)下标 ±1**，可直接实现为：
   ```swift
   // onPreviousChapter / onNextChapter 的 invoke 落到 0x100051554(delta: Int)
   func stepCatalog(_ delta: Int) {            // 0x100051554
       guard let cur = currentCatalogIndex() else { /* nil → 视作 -1, 见下 */ }
       let target = cur + delta                 // 0x1000515c4
       let catalog: [EbookCatalogEntry] = _catalog.wrappedValue   // 0x100051608
       guard target >= 0, target < catalog.count else { return }  // 0x100051618/620
       let e = catalog[target]
       _selectedCatalogID = e.id                // 0x1000516a4 (State<Int?>)
       // 之后交给内部跳转例程（0x100043d44）
       navigate(section: e.section,             // 第一个参数的首字段 = e.section
                fragment: e.fragment,           // String?（element+0x28）
                pdfPoint: e.pdfPoint,           // Optional<CGPoint 形状 16B+tag>（element+0x38/+0x48）
                searchTarget: Optional<EbookSearchTarget>.none,  // 调用处 storeEnumTag 写 (1,1)
                animated: false)
   }
   // 未命中（currentCatalogIndex nil）时先按 -1 处理：newIndex = -1 + delta，delta=+1 时 → 0
   ```
2. **数据结构（本二进制可证字段/偏移，可直接建模型）**
   ```swift
   struct EbookCatalogEntry {   // desc 0x1009d7d58, fields 0x100aa2f74, stride 0x50
       var id: Int              // +0x00
       var title: String        // +0x08 (16B)
       var section: Int         // +0x18  —— 0x100043d44 把它当「页索引」与 pageCount 比较
       var depth: Int           // +0x20
       var fragment: String?    // +0x28 (16B)
       var pdfPoint: CGPoint?   // +0x38 16B 载荷 + +0x48 标记字节（17B→对齐 24B）
   }
   struct EbookSearchTarget {   // desc 0x1009d84f0, fields 0x100aa3eb4
       var id: Int; var section: Int; var range: NSRange?; var annotationAnchor: String?; var savedLocation: ...
   }
   // EbookReaderView（0x1009d7d74，70 字段）相关槽：
   //   #12 _catalog: SwiftUI.State<[EbookCatalogEntry]>
   //   #13 _selectedCatalogID: SwiftUI.State<Int?>
   //   #56 _foregroundPaintTask（0x100043d44 内会 cancel）
   ```
3. **实现时可安全照抄的两条边界语义**
   - `newIndex` 越界（<0 或 ≥count）→ **空操作**（0x100051784 直接 ret）。
   - `0x100043d44` 的守卫：`section < 0 → 返回；section >= pageCount(format) 返回；` 之后才会有效果（`0x100043e0c..0x100043e20`）。
4. **不要写成**：
   - ❌「0x100051554 读 spine 数组并算 href / 组 URL / 调加载」——本轮全函数调用表否证。
   - ❌「0x329 是某个用户结构体类型」——它是 `SwiftUI._ConditionalContent<…>.Storage` 特化；其前 0x190 字节才对应 `ReaderChapterProgress`。
