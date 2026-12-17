# PDF 与 Markdown 补证 18：PDF 杂项补证（第 164 轮）

> 轮次：164。素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，基址 0x100000000）、`/tmp/txtr/full.asm`、`cstring_addr.txt`、`fieldmd.txt`、`stubmap.json`。
> 目标（只做两件 + 一件余力）：
> 1. 解 `0x10002d448` 所在对象的**类型名**（descriptor `0x1000260c8` 的名称，走 `__swift5_types` / field descriptor 名解码），并说清 `0x10002d448` 是什么函数/访问器。
> 2. 查 `0x10097508c` 这个 stub 的导入符号身份（stub 表 → `__la_symbol_ptr` / `__got` 的 rebase 名，或 stubmap）。
> 3. 余力：`EbookPreviewView`（元数据访问器 `0x1000b7a60`）的调用者清单。
>
> 上游已定（补证 17 / 158 轮）：
> - `0x100035e34`（onMove 闭包体）→ `bl 0x100035ed4`（440 条主体）；PDF 分支里有 `blr x28` 与 `0x10002d448` 返回的两个指针（x0=fn，x1=带 +0x28 字段的对象）；非 PDF 分支有 `0x10097508c`（stub 不在补证 17 用的 stubmap 1860 条里）。
> - 已知命名：`0x1000a1a40`=EbookReaderView、`0x1000b7a60`=EbookPreviewView、`0x1001bf3b0`=Book、`0x1000b66e8`=ReadOnlyPDFView、`0x100026be8`=`ret` 空闭包。
> - 补证 17「未证实 A/B」原文：`0x10002d448` 分配 0x110 字节对象、拷 6 组 16 字节（State 快照），调 `0x100976e98`（swift_getKeyPath）/`0x10097709c`（swift_storeEnumTagMultiPayload）/`0x1009740d8`（State.init(wrappedValue:)）；`0x1001a5010` 是 index/count→Double 钳位计算。

（流式落盘：先写骨架，逐节补结论。）

## 0. 结论速览

1. **`0x10097508c` = `_$sScPMa`（Swift.TaskPriority 的 metadata accessor），来自 `libswift_Concurrency.dylib`**（dylib ordinal 51，非 weak）。路径：stub `adrp x16,0x100b1e000; ldr x16,[x16]; br x16` → GOT 槽 `0x100b1e000` → LC_DYLD_CHAINED_FIXUPS 的 bind #2692 → `_$sScPMa`。解析器用 `stubmap.json` 的 1860 条做了 1860/1860 全量交叉验证通过（第 3 节）。
2. **`0x1000260c8` 不是 descriptor，而是本文件里被 9275 处 `bl` 复用的「惰性类型元数据查找 thunk」**：缓存槽 `[x0]` → 非空即返回；空则把 `x1` 当 `(rel32 指向 mangled name, uint32 长度)` 解释，尾部 `bl 0x100976f40 = swift_getTypeByMangledNameInContext2`。因此「0x1000260c8 的名称」= 看**调用点的 x1**：`0x10002d448` 传 `0x10097ff18`，onMove 闭包体 `0x100035e34` 传 `0x1009895a0`（第 2.1 节）。
3. **`0x10002d448` 里的类型名 = `_ContiguousArrayStorage<BookNoteGroup>`**（`[BookNoteGroup]` 的数组堆存储类）。链：holder `0x10097ff18`（rel 0x93d84/len 12）→ 名字 `0x100a13c9c` → symref→GOT `0x100b2d548` = bind #2349 `_$ss23_ContiguousArrayStorageCMn` + 'y' + symref→GOT `0x100b18080`（rebase）→ `0x1009da628`（descriptor，kind 17 struct，name="BookNoteGroup"）+ 'G'。
   `0x10002d448` 本身 = **编译器生成的「闭包上下文构造 + 析构闭包」对**（返回厚闭包 `(fn=0x10002d510, ctx=obj+0x70)`，`swift_coroFrameAlloc(0x110,0x3b36)` 分配）；不是命名类型的访问器。详见第 2 节。
4. **`0x10097508c` = `_$sScPMa`（Swift.TaskPriority 的 type metadata accessor，libswift_Concurrency.dylib）**；用途是 `Optional<TaskPriority>` 的 tag 读写（vwt[0x30]/[0x38]），与进度无关。详见第 3 节。
5. **EbookPreviewView（`0x1000b7a60`）引用全景**：`bl` 14 处（14 个函数，各 1 处）+ `adrp+add` 7 处 + 数据引用 0 处；唯一上层 `0x1000601f4 → 0x10005c9b4`。详见第 4 节。

## 1. 方法与工具

- **读段**：`/tmp/txtr/r164_lib.py`（自写，含 Mach-O 段表与 `rd/u32/u64/cstr`）。本二进制 5 段：
  `__PAGEZERO 0x0`（vmsize 0x100000000）、`__TEXT 0x100000000 vmsize 0xb18000 file 0`、`__DATA_CONST 0x100b18000 vmsize 0x34000 file 0xb18000`、`__DATA 0x100b4c000 vmsize 0x90000 file 0xb4c000 filesize 0x64000`、`__LINKEDIT 0x100bdc000 file 0xbb0000 filesize 0x11b240`。
- **解链式 fixup**（`/tmp/txtr/r164_fixups.py`）：`LC_DYLD_CHAINED_FIXUPS` 命令在 file offset 0xef8，`dataoff=0xbb0000 datasize=0x25f18`。头部解出：
  `fixups_version=0, starts_offset=0x20, imports_offset=0xb0, symbols_offset=0x334c, imports_count=3239, imports_format=1 (DYLD_CHAINED_IMPORT), symbols_format=0`。
  `seg_count=5`；有 fixup 的段：`__DATA_CONST`（page_size 0x4000，pointer_format **6 = DYLD_CHAINED_PTR_64_OFFSET**，segment_offset 0xb18000，page_count 13）与 `__DATA`（同 page_size/ptrfmt，segment_offset 0xb4c000，page_count 25）。共解出 **35312** 个 fixup 位置（存 `/tmp/txtr/r164_fixmap.json`）。
  64_OFFSET 位域：bit63=bind；bits51..62=next（单位 4 字节）；bind 时 bits0..23=import ordinal、bits24..31=addend；rebase 时 bits0..35=镜像内相对地址（VA = 0x100000000 + 值）。
- **stub → GOT → 符号**：stub 三条指令 `adrp x16,page; ldr x16,[x16,#imm12]; br x16`，按位域解 adrp（immlo=bits29..30, immhi=bits5..23）与 ldr imm12，得 GOT 槽 VA。
- **方法硬验证**（`/tmp/txtr/r164_verify.py`）：取 `/tmp/txtr/stubmap.json` 的 **1860** 条 (stubVA → 符号)，全部按「stub → GOT → fixup bind → imports[ordinal]」独立重解：**1860 中 1860，0 不匹配，0 解析失败**。⇒ 本报告用该方法解出的 `0x10097508c` 可信。
- **扫 0x1000260c8 的调用点**（`/tmp/txtr/r164_names.py`）：逐行扫 full.asm，维护 `adrp/add/mov` 的「寄存器 → 常量」表；遇 `bl 0x1000260c8` 时取该处 x0（缓存槽）与 x1（name holder），再按 holder 的 `(int32 rel, uint32 len)` 解出 mangled name 字节。**命中 9275 处**（存 `/tmp/txtr/r164_namehits.json`）。
- **mangled name 里的符号引用解码**：名字字节里出现 `01` 或 `02` 后跟 4 字节 LE 相对偏移（共 5 字节）时，`target = （该 4 字节字段的地址）+ offset`。实测 target 落在 `__DATA_CONST` 的 GOT 槽上：槽的 fixup 若是 **bind**，则是 `...Mn`（nominal type descriptor）符号；若是 **rebase**，则指向本镜像自有的类型上下文描述符（按 `<flags, parent, nameRel>` 可直接读出名字）。文本片段就是普通的 mangled 字符（`y`=泛型实参表开始、`G`=泛型实参表结束、`Si`=Swift.Int）。

## 2. 0x10002d448 的类型名与身份

### 2.1 先纠正一个前提：`0x1000260c8` 不是 descriptor，是全文件共用的「惰性类型元数据查找 thunk」

`0x1000260c8` 全文（13 条，0x1000260c8..0x100026108）：

```
1000260c8  stp x20,x19,[sp,#-0x20]!
1000260cc  stp x29,x30,[sp,#0x10]
1000260d0  add x29,sp,#0x10
1000260d4  mov x19,x0              ; x19 = 缓存槽地址
1000260d8  ldr x0,[x0]             ; 已缓存？
1000260dc  cbnz x0,0x100026100      ; 有 → 返回
1000260e0  ldr x9,[x1]             ; x1 = name holder：(int32 rel | uint32 len)
1000260e4  asr x8,x9,#32           ; x8 = len
1000260e8  add x0,x1,w9,sxtw        ; x0 = holder + (int32)rel = mangled name 地址
1000260ec  mov x1,x8               ; x1 = len
1000260f0  mov x2,#0x0
1000260f4  mov x3,#0x0
1000260f8  bl 0x100976f40          ; swift_getTypeByMangledNameInContext2(name,len,0,0)
1000260fc  str x0,[x19]            ; 写入缓存槽
100026100  ldp x29,x30,[sp,#0x10] ; ret
```

- 它是本二进制里 **9275 处 `bl 0x1000260c8`** 复用的共享入口（stubmap：`0x100976f40 = swift_getTypeByMangledNameInContext2`）。「0x1000260c8 的名称」这说法不成立，名字取决于**调用点的 x1**。
- 已确认的两个相关调用点：
  - `0x10002d4e0`：`x0=0x100b7d130`（缓存槽）、`x1=0x10097ff18` → 见 2.2。
  - `0x100035e7c`（onMove 闭包体 `0x100035e34` 内）：`x0=0x100b6eca8`、`x1=0x1009895a0` → 见 2.3。

### 2.2 0x10002d448 侧：`0x10097ff18` → `_ContiguousArrayStorage<BookNoteGroup>`

**（a）取 holder**（0x10002d4d0..0x10002d4e4）：

```
10002d4d0  adrp x0,0x100b7d000 ; add x0,x0,#0x130   → 缓存槽 0x100b7d130（u64 = 0，未初始化）
10002d4d8  adrp x1,0x10097b000 ; add x1,x1,#0xf18   → holder 0x10097ff18
10002d4e0  bl  0x1000260c8                          → x0 = 类型元数据
10002d4e4  str x0,[x19,#0x108]                      → 存进刚分配的对象的 +0x108
```

**（b）holder 字节**：`0x10097ff18: 84 3d 09 00 0c 00 00 00 | …` ⇒ `rel=0x93d84 (605572), len=12` ⇒ 名字地址 `0x10097ff18+0x93d84 = 0x100a13c9c`。

**（c）名字 12 字节**：`0x100a13c9c: 02 ab 98 10 00 79 02 dd 43 10 00 47`，逐段：

| 片段 | 地址 | 解释 | 结果 |
|---|---|---|---|
| `02 ab 98 10 00` | 0x100a13c9c | kind=2，off=0x001098ab，target = 0x100a13c9d+0x1098ab | 0x100b2d548，GOT 槽，fixup = **bind #2349** → `_$ss23_ContiguousArrayStorageCMn`（Swift._ContiguousArrayStorage 的 nominal type descriptor） |
| `79` | 0x100a13ca1 | 'y' = 泛型实参表开始 | — |
| `02 dd 43 10 00` | 0x100a13ca2 | kind=2，off=0x001043dd，target = 0x100a13ca3+0x1043dd | 0x100b18080，GOT 槽，fixup = **rebase** → 0x100000000+0x9d9be8 = **0x1009da628** |
| `47` | 0x100a13ca7 | 'G' = 泛型实参表结束 | — |

**（d）0x1009da628 是类型上下文描述符**：字节 `51 00 01 00 38 cc ff ff 48 db fa ff …` ⇒
`flags=0x00010051`（低 5 位 = 0x11 = **17 = struct**）、`parent=0xffffcc38`、`nameRel=0xfffa db48 = −337080` ⇒ 名字地址 `0x1009da628+8−0x524b8 = 0x100988178`，`cstr(0x100988178) = "BookNoteGroup"`。

**（e）结论（类型名）**：`0x10002d448` 里取的元数据 = **`_ContiguousArrayStorage<BookNoteGroup>`**，即 Swift 数组 `[BookNoteGroup]` 的堆存储类（`_ContiguousArrayStorage<Element>`，Swift 数组缓冲区类）。
依据链：holder(0x10097ff18) → 名字(0x100a13c9c) → 符号引用 → `_$ss23_ContiguousArrayStorageCMn` + 'y' + BookNoteGroup 描述符(0x1009da628) + 'G'。

### 2.3 对照：同一 thunk 在 onMove 闭包体里解出的是 `SwiftUI.State<Int>`

holder `0x1009895a0`: `b8 1c 06 00 09 00 00 00` ⇒ rel=0x61cb8、len=9 ⇒ 名字 `0x1009eb258: 02 0f 0e 13 00 79 53 69 47`：
- `02 0f 0e 13 00` → target 0x1009eb259+0x130e0f = 0x100b1c068 → fixup **bind #1681** = `_$s7SwiftUI5StateVMn`（SwiftUI.State 的 nominal type descriptor）
- `79 53 69 47` = `y` `Si` `G` ⇒ 泛型实参 `Swift.Int`。
⇒ **`SwiftUI.State<Swift.Int>`**。这正好印证补证 17 的 3.4 节：`0x100035e34` 随后 `bl 0x1009740f0 = $s7SwiftUI5StateV12wrappedValuexvs`（State.wrappedValue 的 setter），写的就是一个 `State<Int>`（页号类状态）。

### 2.4 `0x10002d448` 是什么函数：编译器生成的「闭包上下文 + 销毁闭包」生成器（非命名类型的访问器）

调用约定（由 5 个调用点归纳）：`x0 = 调用方栈上临时槽（传 mov x0,sp）`，`x20 = 外层闭包上下文（EbookReaderView 的值捕获区）`；返回**厚闭包两字** `x0 = 闭包函数指针 0x10002d510`、`x1 = 上下文指针 obj+0x70`。

`0x10002d448` 全文（0x10002d448..0x10002d50c，49 条）关键段：

```
10002d458  mov x21,x0                     ; x21 = 调用方临时槽（也是 out 参数）
10002d45c  mov w0,#0x110                  ; 0x110 = 272 字节
10002d460  adrp x8,0x100b1d000 ; ldr x8,[x8,#0xa18]   ; GOT 0x100b1da18 → bind#2503 _swift_coroFrameAlloc
10002d468  cbz x8,0x10002d478
10002d46c  mov w1,#0x3b36
10002d470  bl  0x100976d6c                ; swift_coroFrameAlloc(size=0x110, 0x3b36)
10002d474  b   0x10002d47c
10002d478  bl  0x1009768a4                ; malloc（弱符号缺失时的回退）
10002d47c  mov x19,x0
10002d480  str x0,[x21]                   ; 调用方临时槽 ← 新对象指针
10002d484  mov x0,#0x0
10002d488  bl  0x1000a1a40                ; EbookReaderView 元数据访问器
10002d48c  ldrsw x8,[x0,#0xcc]            ; EbookReaderView 字段偏移向量 [meta+0xcc]
10002d490  add x8,x20,x8                  ; = 外层闭包上下文里该字段的地址
10002d494  ldp x9,x10,[x8]                ; 读 56 字节（7 个字）
10002d498  stp x9,x10,[x19,#0xd0]         ; 拷到 obj+0xd0 起
10002d49c  ldp x11,x12,[x8,#0x10]
10002d4a0  stp x11,x12,[x19,#0xe0]
10002d4a4  ldp x13,x20,[x8,#0x20]         ; x20 = [x8+0x28]（第 6 字）
10002d4a8  stp x13,x20,[x19,#0xf0]
10002d4ac  ldr x0,[x8,#0x30]              ; 第 7 字
10002d4b0  str x0,[x19,#0x100]
10002d4b4  stp x9,x10,[x19]               ; 同一份再拷到 obj+0x00 起
10002d4b8  stp x11,x12,[x19,#0x10]
10002d4bc  stp x13,x20,[x19,#0x20]
10002d4c0  str x0,[x19,#0x30]
10002d4c4  bl  0x100977048                ; swift_retain(第 7 字)
10002d4c8  mov x0,x20
10002d4cc  bl  0x100976d18                ; swift_bridgeObjectRetain(第 6 字)
10002d4d0..10002d4e4                     ; 取 _ContiguousArrayStorage<BookNoteGroup> 元数据 → [obj+0x108]
10002d4e8  add x8,x19,#0x70
10002d4ec  mov x20,x19
10002d4f0  bl  0x1009740e4                ; $s7SwiftUI5StateV12wrappedValuexvg（getter，self=x19，结果写到 x19+0x70）
10002d4f4  adrp x0,0x10002d000 ; add x0,x0,#0x510   ; x0 = 0x10002d510（闭包函数）
10002d4fc  add x1,x19,#0x70               ; x1 = 闭包上下文
10002d500..10002d50c                      ; 恢复现场并 ret
```

对应的 C 级伪代码（可直接照着实现）：

```c
// 0x10002d448(out_slot *x0, ctx *x20) -> thick_closure{x0=fn, x1=ctx}
obj = swift_coroFrameAlloc(0x110, 0x3b36);   // 无类型元数据的“裸”上下文（非 swift_allocObject）
*x0  = obj;                                  // 调用方的临时槽记住对象（销毁闭包靠它找回来）
field = ctx + EbookReaderView.metadata.fieldOffset(0xcc);   // 字段偏移 = meta[0xcc]
memcpy(obj+0xd0, field, 56);                 // 捕获副本（供销毁用）
memcpy(obj+0x00, field, 56);                 // 捕获副本（供使用）
swift_retain(*(void**)(field+0x30));
swift_bridgeObjectRetain(*(void**)(field+0x28));
*(Metadata**)(obj+0x108) = _ContiguousArrayStorage<BookNoteGroup>.metadata;  // 惰性查找
SwiftUI.State<Int>.wrappedValue.getter(self=obj, out=obj+0x70);
return (fn = 0x10002d510, ctx = obj+0x70);
```

配套销毁闭包 `0x10002d510`（入口 x0 = 调用方临时槽、w1 = 0/1 标志）关键段：

```
10002d524  ldr x19,[x0]              ; 取回对象
10002d52c  ldp q0,q1,[x19,#0xd0]     ; 把 +0xd0 的副本搬回 +0x38 区
10002d530  str q0,[x20,#0x38]!
10002d538  ldr q0,[x8,#0x70]!        ; +0x70 → +0xa0
10002d544  ldp x8,x0,[x19,#0x90]
10002d548  ldp x21,x24,[x19,#0x100]  ; x21=[+0x100]，x24=[+0x108]= _ContiguousArrayStorage<BookNoteGroup> 元数据
10002d568  tbz w1,#0x0,0x10002d598   ; 标志位分流
  (w1=1) 10002d56c bl 0x100976d18 (swift_bridgeObjectRetain) → 0x1009740f0 (State.wrappedValue.setter) → 3× release
  (w1=0) 10002d598 mov x0,x23; mov x1,x24; bl 0x1009740f0 → 2× release
10002d5b4  mov x0,x19
10002d5c8  b   0x1009767b4           ; 尾调销毁/释放对象
```

**定性**：`0x10002d448` 不是 SwiftUI/SwiftData 的访问器，也不是任何命名类型的方法；它是 **编译为 onMove→`0x100035ed4` 这一批 Swift 代码时生成的「捕获上下文构造 + 析构闭包」对**（`0x10002d448` 建对象并返回 (fn=0x10002d510, ctx=obj+0x70)）。它唯一牵涉到的**命名类型**就是 2.2 节解出的 `_ContiguousArrayStorage<BookNoteGroup>`。
5 个调用点（都是同一生成模式的重复展开）：`0x1000360b0`（在 `0x100035ed4` 的 PDF 分支内）、`0x10003729c`、`0x100038c0c`、`0x10003aec8`、`0x10004c94c`。
调用方的统一形态（以 0x1000360a0..0x1000360f4 为例）：`mov x0,sp; mov x20,ctx; bl 0x10002d448; mov x28,x0; ldr x8,[x1,#0x28]; cbz x8,… ; bl 0x1001a5010(…钳位…) ; add x0,x19,#0x310; mov w1,#0; blr x28`。

### 2.5 `0x100035ed4` 的 PDF 分支中这段上下文在做什么（补证 17 未证实 B 的落点）

```
100036078  ldrsw x8,[x25,#0x6c]        ; EbookReaderView 字段 #（meta 偏移 0x6c）
10003607c  ldr q0,[x24,x8]             ; 取 16 字节 = 一个 SwiftUI.State<Int> 快照
100036080  str q0,[x19,#0x310]
100036094  bl 0x1000260c8              ; 取 State<Int> 元数据（holder 0x1009895a0，见 2.3）
1000360a0  bl 0x1009740e4              ; State<Int>.wrappedValue.getter → x21 = Int（当前页号/总数）
1000360b0  bl 0x10002d448              ; 造 (fn=0x10002d510, ctx) —— 本节主角
1000360b8  ldr x8,[x1,#0x28]           ; 新 ctx 的 +0x28
1000360bc  cbz x8,0x1000360f8
1000360c4  cmp x21,#0x1
1000360c8  csinc x2,x21,xzr,gt         ; x2 = max(x21,1)
1000360d4  bl 0x1001a5010              ; 钳位/比例计算（补证17已证：scvtf d0,…）
1000360e4  blr x28                     ; 调 0x10002d510(&sp, 0)
1000360e8  tbnz w20,#0x0,0x100036104   ; 结果标志
1000360f0  bl 0x100043bfc              ; 另一段 State 读写
```

## 3. stub `0x10097508c` 的导入符号身份

### 3.1 stub 本体（3 条）

```
10097508c  adrp x16,0x100b1e000
100975090  ldr  x16,[x16]          ; GOT 槽 = 0x100b1e000
100975094  br   x16
```
（`0x10097508c` 不在 stubmap.json 的 1860 条里，这解释了补证 17「不在 stubmap」的现象——该表只覆盖部分 stub，不是全量。）

### 3.2 GOT 槽 → chained fixup → import

| 步骤 | 数据 |
|---|---|
| GOT 槽 VA | 0x100b1e000（在 `__DATA_CONST` 第 0 页） |
| 该槽的链式 fixup | `bind=1, ordinal=2692, addend=0` |
| `imports[2692]` | `lib_ordinal=51, weak_import=0, name = _$sScPMa` |
| dylib #51（LC_LOAD_DYLIB 顺序） | `/usr/lib/swift/libswift_Concurrency.dylib` |

⇒ **`0x97508c` = `_$sScPMa`，来自 libswift_Concurrency.dylib 的强绑定导入**。

### 3.3 `$sScPMa` 是谁的 metadata accessor：`Swift.TaskPriority`

同一 imports 表里，`ScP` 这个「标准替换」的伴生符号可直接定性（同一 lib_ordinal=51）：

| import # | 符号 | 读法 |
|---|---|---|
| 2692 | `_$sScPMa` | 类型元数据访问器（type metadata accessor for ScP） |
| 2693 | `_$sScPMn`（weak） | ScP 的 nominal type descriptor |
| 2689 | `_$sScP13userInitiatedScPvgZ` | `static var userInitiated: ScP` |
| 2690 | `_$sScP7utilityScPvgZ` | `static var utility: ScP` |
| 2691 | `_$sScP8rawValues5UInt8Vvg` | `var rawValue: UInt8` |
| 2703 | `_$sScTss5NeverORszABRs_rlE15currentPriorityScPvgZ` | `Task.currentPriority: ScP`（static，`Success==Never, Failure==Never`） |

`static let userInitiated` / `utility` + `rawValue: UInt8` + `Task.currentPriority` 的返回类型 ⇒ `ScP` = **`_Concurrency.TaskPriority`**（`Swift.TaskPriority`）。同行还有 `ScA`=Actor（#2678/2679/2685…）、`ScT`=Task（#2694..2708）、`ScC`=CheckedContinuation（#2680..2683）、`ScM`=MainActor（#2688 `_$sScMScAsMc` = MainActor:Actor 一致性）、`ScI`=AsyncIteratorProtocol（#2978），可交叉印证 `Sc*` 表就是 concurrency 标准替换表。

⇒ **`0x10097508c` = `Swift.TaskPriority` 的 type metadata accessor**。

### 3.4 为什么要取 TaskPriority 元数据：`Optional<TaskPriority>` 的 tag 操作

Swift ABI 约定：`Optional<T>` 不单独造 vwt，`getEnumTagSinglePayload / storeEnumTagSinglePayload` 走 `T` 自己的 vwt（vwt 在 `[metadata#-8]`；offset 0x30 = getEnumTagSinglePayload(value, numEmptyCases, self)、0x38 = storeEnumTagSinglePayload(value, whichCase, numEmptyCases, self)）。

- 全文件 `0x10097508c` 共 **162 处 `bl`**，形态高度一致。两个实例：
  - `0x1000c83c4`（getter 路径）：`bl 0x10097508c; mov x24,x0; ldur x27,[x0,#-8]; ldr x8,[x27,#0x30]; mov x0,x20; mov w1,#0x1; mov x2,x24; blr x8` ⇒ `getEnumTagSinglePayload(value,1,TaskPriority.self)`。
  - `0x1000364a4`（就在本轮关注的 `0x100035ed4` 内）：`bl 0x10097508c; mov x3,x0; ldur x8,[x0,#-8]; ldr x8,[x8,#0x38]; ldr x27,[x19,#0x10]; mov x0,x27; mov w1,#0x1; mov w2,#0x1; blr x8` ⇒ `storeEnumTagSinglePayload(value, 1, 1, TaskPriority.self)`，即把该处的 `TaskPriority?` 置 **nil**。
- 语义解释：这些点对应 SwiftUI 的 `.task(priority: TaskPriority? = nil, …)` / `Task.priority` 一类接口的默认参数（`Optional<TaskPriority>`）初始化。**与进度写入无关**，只是「杂项」。
- 附带修正：补证 17 说的 `0x1000364c4 blr x8` 不是「未知对象 vtable[0x38]」，而是 `storeEnumTagSinglePayload(…TaskPriority.self)`（指向的是 vwt 的 0x38 槽，不是类 vtable）。

## 4. 余力：EbookPreviewView（0x1000b7a60）调用者清单

### 4.1 访问器本体与描述符自证

`0x1000b7a60`（5 条，0x1000b7a60..0x1000b7a70）：

```
1000b7a60  adrp x1,0x100b6f000 ; add x1,x1,#0xba8   ; 元数据缓存槽 0x100b6fba8
1000b7a68  adrp x2,0x1009d7000 ; add x2,x2,#0xe5c   ; 类型上下文描述符 0x1009d7e5c
1000b7a70  b  0x10002aad8                            ; 共享访问器 thunk
```

描述符 `0x1009d7e5c`：`flags=0x00010051`（kind=0x11=17，struct）、`name = "EbookPreviewView"`、`accessFunction` 字段（+0xc 相对）= 0x1000b7a60（回指自身）⇒ 确认 `0x1000b7a60` = **EbookPreviewView 的类型元数据访问器**。

### 4.2 text 引用点：`bl 0x1000b7a60` 共 14 处（函数边界取 `/tmp/txtr/funcstarts.json`）

| # | bl 点 | 所在函数 | 函数大小 | 函数内偏移 | 该函数另外调到的相关访问器 |
|---|---|---|---|---|---|
| 1 | 0x10005cce0 | 0x10005c9b4 | 0x1ae4 | 0x32c | Book（1 次 bl）；该函数另把访问器当函数指针用 3 次（见 4.3） |
| 2 | 0x10005e4d0 | **0x10005e498** | 0x338 | 0x38 | EbookPreviewView + **ReadOnlyPDFView**（= 补证 17 的构造点 A） |
| 3 | 0x10005e7ec | 0x10005e7d0 | 0x70 | 0x1c | EbookPreviewView |
| 4 | 0x10005e97c | 0x10005e840 | 0x86c | 0x13c | EbookPreviewView |
| 5 | 0x10005f0d0 | 0x10005f0ac | 0x84 | 0x24 | EbookPreviewView |
| 6 | 0x10005f2dc | 0x10005f1cc | 0x3b8 | 0x110 | EbookPreviewView + Book |
| 7 | 0x10005f978 | 0x10005f834 | 0x3a0 | 0x144 | EbookPreviewView |
| 8 | 0x10005fc74 | 0x10005fbd4 | 0x14c | 0xa0 | EbookPreviewView |
| 9 | 0x10005ff8c | 0x10005fe7c | 0x378 | 0x110 | EbookPreviewView |
| 10 | 0x1000c2334 | 0x1000c231c | 0x64 | 0x18 | EbookPreviewView |
| 11 | 0x1000c25a4 | 0x1000c2580 | 0x30c | 0x24 | EbookPreviewView + Book |
| 12 | 0x1000c2aa8 | 0x1000c2a94 | 0x40 | 0x14 | EbookPreviewView |
| 13 | 0x1000c2b4c | 0x1000c2b28 | 0x314 | 0x24 | EbookPreviewView + Book |
| 14 | 0x1000c2ecc | 0x1000c2eb8 | 0x40 | 0x14 | EbookPreviewView |

典型形态（以第 2 处为例，0x10005e4bc..0x10005e4e4）：

```
10005e4cc  mov x0,#0x0
10005e4d0  bl  0x1000b7a60          ; EbookPreviewView 元数据
10005e4d4  mov x21,x0
10005e4d8  ldur x8,[x0,#-0x8]
10005e4dc  str x8,[x19,#0x8]
10005e4e0  ldr x23,[x8,#0x40]       ; vwt[0x40]
```

### 4.3 `adrp+add` 引用点：7 处（把访问器当**函数指针/元数据参数**用，不是调用）

| adrp+add 点 | 所在函数 | 函数内偏移 | 紧随其后的用法 |
|---|---|---|---|
| 0x10005d0fc | 0x10005c9b4 | 0x748 | `add x21,x21,#0xa60` → `mov x2,x21` → `bl 0x100029670` |
| 0x10005d53c | 0x10005c9b4 | 0xb88 | → x20（同上模板） |
| 0x10005dcd8 | 0x10005c9b4 | 0x1324 | → x25 |
| 0x10005e65c | 0x10005e498 | 0x1c4 | → x27 |
| 0x100060268 | 0x1000601f4 | 0x74 | → x23 |
| 0x1000c2894 | 0x1000c2890（0x14 字节小转发） | 0x4 | `x2=accessor; x3=0x10005f0ac; b 0x1000c2ad4` |
| 0x1000c2e40 | 0x1000c2e3c（0x14 字节小转发） | 0x4 | `x1=accessor; x2=0x10005e498; b 0x1000c2e50` |

### 4.4 数据引用点：0 处

在 `r164_fixmap.json` 的 35312 个链式 fixup 里按「rebase target == 0xb7a60」检索：**空**。⇒ 没有静态函数指针表/常量池直接存 `0x1000b7a60`（除上面 7 条 `adrp+add` 的代码内计算）。

### 4.5 一层向上（谁在调用这些调用者）

- `0x10005c9b4`（最大那个，0x1ae4 字节，自身 4 次调访问器 + 1 次 Book）：**唯一** `bl` 调用者是 `0x100060260`，落在 `0x1000601f4`（0x144 字节）内。
- `0x1000601f4` 本身在 full.asm 里 **0 条 text 引用**（无 `bl`）⇒ 它只能被函数指针（协议见证表 / SwiftUI 视图构建器 / 反向 ptr-auth）调用。
- `0x10005e498`（ReadOnlyPDFView 构造点 A）在 full.asm 里同样 **无 `bl` 引用**（只被 `0x1000c2e40` 那条 `x2=0x10005e498` 的转发带出）⇒ 同样属于「经函数指针/见证表」到达。
- 14 个 `bl` 点里，0x10005cxxx / 0x10005exxx / 0x10005fxxx 段是**视图实现本体**；0x1000c2xxx 段是**thunk/见证表垫片**（同一套 `adrp+add accessor; b …` 模板）。

## 5. 本轮闭合

1. **修正前提**：`0x1000260c8` 不是类型描述符，而是全文件 9275 处共用的「惰性 type metadata 查询 thunk」（`swift_getTypeByMangledNameInContext2`）；名字由调用点 `x1`（holder）决定。
2. **`0x10002d448` 侧类型名 = `_ContiguousArrayStorage<BookNoteGroup>`**（= `[BookNoteGroup]` 的数组存储类）。链：holder `0x10097ff18`（rel 0x93d84 / len 12）→ 名字 `0x100a13c9c` `02 ab 98 10 00 79 02 dd 43 10 00 47` → symref→GOT `0x100b2d548` = bind #2349 `_$ss23_ContiguousArrayStorageCMn`；'y'；symref→GOT `0x100b18080` = rebase → `0x1009da628`（descriptor，flags 0x10051 kind 17 struct，name `0x100988178` = "BookNoteGroup"）；'G'。
3. **`0x10002d448` = 编译器生成的「闭包上下文构造 + 析构闭包」对**（返回 `(fn=0x10002d510, ctx=obj+0x70)`，对象经 `swift_coroFrameAlloc(0x110, 0x3b36)` 分配，捕获 EbookReaderView 字段向量 `[meta+0xcc]` 的 56 字节，并取 `_ContiguousArrayStorage<BookNoteGroup>` 元数据存 `obj+0x108`）；不是命名类型的访问器。5 个调用点：0x1000360b0 / 0x10003729c / 0x100038c0c / 0x10003aec8 / 0x10004c94c。
4. **补齐补证 17「未证实 B」的交叉证据**：PDF 分支 0x100036094 的 `bl 0x1000260c8` 解出 `SwiftUI.State<Int>`（symref→0x100b1c068 = bind #1681 `_$s7SwiftUI5StateVMn` + "ySiG"），与 0x1000360a0 的 State getter、0x100036078 的 `[x25,#0x6c]` 16 字节快照一致。
5. **`0x10097508c` = `_$sScPMa`（Swift.TaskPriority 的 type metadata accessor）**，来自 libswift_Concurrency.dylib（ordinal 51，强绑定）。依据：GOT 槽 0x100b1e000 的 chained fixup bind #2692 → `_$sScPMa`；配套 import #2689/#2690/#2691/#2703 直接给出 `userInitiated` / `utility` / `rawValue: UInt8` / `Task.currentPriority: ScP`。语义 = `Optional<TaskPriority>` 的 tag 读写（vwt[0x30]/vwt[0x38]），与进度写入无关。
6. **修正补证 17 的一处措辞**：0x1000364c4 的 `blr x8` 调的是 **TaskPriority 的值见证表项 storeEnumTagSinglePayload**（`[meta#-8]` 就是 vwt），不是「某未知对象的 vtable[0x38]」。
7. **EbookPreviewView（0x1000b7a60）的引用全景**：`bl` 14 处（14 个不同函数，每函数 1 处）、`adrp+add` 7 处（5 个函数，含 2 个 0x14 字节的转发垫片）、数据/指针表引用 0 处；唯一再上一层是 `0x1000601f4 → 0x10005c9b4`。

## 6. 本轮未证实及已查范围

**未证实 A：`0x10002d448` 在源码里的高层语义/函数名。**
- 已证：它与 `0x10002d510` 是配套的上下文构造+析构闭包；捕获 `EbookReaderView` 字段向量 `[meta+0xcc]`（56 字节，含 +0x28 需 bridgeObjectRetain、+0x30 需 swift_retain 的两个引用型字段）与 `_ContiguousArrayStorage<BookNoteGroup>` 元数据；并在构造时调一次 `State<Int>.wrappedValue.getter`。
- 未做：把该 56 字节字段在 EbookReaderView 的 fieldmd 里定位到字段序号/字段名（`__swift5_fieldmd` 的 FieldRecord 布局本轮未解通：用 `<i4:i4:I4>` 直读 `0x100aa3018` 得到 flags 形如 `0xffff02xx` 的错位值，说明该二进制的 field record 用的是「相对 field descriptor 的 name 指针 + 相对偏移 mangled type」变体，需要再解一轮）。
- 另：`swift_coroFrameAlloc(0x110, 0x3b36)` 的第二个实参 0x3b36 语义未定（不是对齐值）。

**未证实 B：`EbookPreviewView` 的实例由谁创建（谁 `EbookReaderView.body` 里放 EbookPreviewView）。**
- 已证：14 个 bl 点 + 7 个 adrp+add 点的函数清单与边界（第 4 节）；`0x1000601f4 → 0x10005c9b4` 是唯一一条 bl 链；其余（含 0x10005e498）经函数指针/协议见证表到达。
- 未做：遍历 __TEXT,__swift5_proto / 见证表（__DATA_CONST 的 witness table 区）找到指向 0x10005e498 / 0x1000601f4 的槽，再回落到调用方（需要先定位 EbookReaderView 的 View 见证表）。

**已查范围（负结果）**
- stubmap 交叉验证：1860/1860 全部重解成功（0 失败）。
- `0x1000260c8`：13 条指令全文已读；`bl 0x1000260c8` 9,275 处已计数并全量抽出（缓存槽/名字 holder 对存 `/tmp/txtr/r164_namehits.json`）。其中首字节为 0x02（symref）的 7,675 处、0x01 的 174 处、直接文本（'S'）667 处、'y' 开头 3 处。
- `0x10097508c`：stub 3 条 + GOT + fixup + import 链全部指出；162 处调用的两种典型 vwt 形态已核对（0x1000c83c4 / 0x1000364a4）。
- `EbookPreviewView`：`0x1000b7a60` 的 14 个 bl 点、7 个 adrp+add 点、0 个数据引用已穷举（rg 全文 15 行含自身 1 行）。

**脚本清单（/tmp/txtr/）**
- `r164_lib.py`（段表 + rd/u32/u64/cstr）
- `r164_lc.py`（load commands 列表）
- `r164_fixups.py`（LC_DYLD_CHAINED_FIXUPS → `/tmp/txtr/r164_fixmap.json` 35312 条 fixup、`/tmp/txtr/r164_imports.json` 3239 条 import）
- `r164_verify.py`（stub → GOT → import，对 stubmap.json 1860 条全量验证）
- `r164_names.py`（扫 `bl 0x1000260c8` 9275 处，解 holder/mangled name → `/tmp/txtr/r164_namehits.json`）
- 输出：`r164_fixmap.json` / `r164_imports.json` / `r164_namehits.json` / `r164_fixmap_out.txt`
