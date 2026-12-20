# TXT 分章分段 补证 19 —— 勘旧线（4 条点名补证）

> 目标（窄范围，只做 4 条）：① 调用点 2 的 `T` 类型名与 `[metadata_T+0x30]` 字段名；② 调用点 3 的 continuation 入口 `0x1000c63ac` 的调用者与 `[ctx+0x48]` 结果槽身份；③ 调用点 4 的 `w1` 开关来源 + `[0x100b1d970]` 全局值；④ `PreparedTXTReader` 符号引用类型补全（含 `TextBlock` 各字段类型、调用点 2 `x23` 是否对象指针）。
> 证据基线：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，txt-reader 1.2.10）；全量反汇编 `/tmp/txtr/full.asm`（pc=vaddr，上界 0x100977344，漏 ret 已回补）；函数边界只用 `/tmp/txtr/r176_fstarts.json`。
> 前置：`TXT-分章分段-补证18.md`（§未证实 1–8、§下一步建议、§6 类型事实）；`任务书-下一会话续跑.md`「关键 ABI / 解码规则」「379 起新增/更正规则」。
> 状态：**进行中**（草稿，边查边写）。

## 方法

- 符号引用（symref）解码沿用既有互证规则：`0x01`+rel32 = 直接指本镜像描述符（rel 基准 = 该 rel32 字段自身地址）；`0x02`+rel32 = 间接（→GOT 槽，fixup bind/rebase）。
- 小串（Swift 小字符串）最高字节 = `(判别<<4)|长度`；常量字符串对象指针 = 字符起点 − 0x20。
- 工具：`r385b_ty.py`（mangled 流解码）、`r389a_ty2.py`（FieldDescriptor 解码）、`r385a_gen.py`、`r382b_bytes.py`、`r387f_fov.py`、`r171_fixups.pkl`、`r358_binds.json`、`r371_who.py`、`r369_callgraph.py`。

## 结论汇总

|#|点名项|结论|强度|
|---|---|---|---|
|1|调用点 2 的 `T` 类型名（`0x100987cb0` → `0x100a07da8` 16 B）|**`T = (TextEditResult, [TextBlock])`**（元组）。流原文 `02 3f031100 "_Say" 02 2e061100 "Gt"` = `SR2(TextEditResult)` + `_` + `Sa y SR2(TextBlock) G` + `t`；`[metadata_T+0x30]` = **元组元素 #1 的字节偏移** ⇒ 该槽就是 `[TextBlock]` 元素，`str x25,[x23,x20]` = 把 `[TextBlock]` 写进元组第二元素|闭合|
|2|continuation 入口 `0x1000c63ac`|`0x1000c63ac` = **4 字节 thunk `b 0x1000ad294`**；`0x1000ad294` = 通用「释放子任务 ctx + 回父 ctx 续跑」跳板（`swift_task_dealloc([parent+0x10])` → `x22=[ctx]` → `br [x22+8]`）。调用点 3 所属 async 链：`F 0x1002d5110`（`Task.init` 0x10020df98，AF 记录 `0x100988d88`）→ 任务 trampoline `0x10024d214` → 任务体 h `0x1002f30d8`（AF 记录 0x100988d88 → 0x1002d5380，ctxSize 32）→ g `0x1002d5380`（AF 记录 0x100988d80，ctxSize 96）。`[ctx+0x48]` = **任务结果槽**（`Task<[TextBlock], …>` 的 result buffer），写进去的就是 `[TextBlock]`，F 之后用 `Task.value` getter（`_$sScTss5NeverORs_rlE5valuexvg`）取回|闭合|
|3|`w1` 开关来源 + `[0x100b1d970]`|`[0x100b1d970]` = **`__swiftEmptyArrayStorage`**（GOT bind，`r358_binds.json` / `r171_fixups.pkl ('bind',2482,…)`）→ 空数组兜底，不是空 Optional。`w1` 位 0 = 外层 async 函数 `0x10035c564` 的上下文 **`[ctx+0xe6]` 这个 Bool**：`0x10035c720 ldrb w20,[x22,#0xe6]` → `0x10035c800 strb w20,[x25,x21]`（写进 Task 闭包盒）→ 桩 `0x1003e9ed8` `0x1003e9f24 ldrb w24,[x20,x8]`＋`0x1003e9f64 mov x4,x24` → `0x10035db10 strb w4,[x22,#0x28]` → `0x10035db48 ldrb w1`|闭合（到“哪个字节”）；该 Bool 的语义名未证实|
|4|`PreparedTXTReader` 符号引用类型补全|`content = CachedBookText`(class)、`index = ReaderTextIndex`(struct,0x38)、`scrollItems = [ReaderScrollTextItem]`(SR1→0x1009db814)、`bookmarks = [Bookmark]`、`annotations = [TextAnnotation]`、`initialMatch = Optional<BookSearchResult>`；`TextBlock.id/bookId = Foundation.UUID`。`x23 = [ctx+0x88]` 是**元组 `(TextEditResult,[TextBlock])` 的值缓冲**（非对象指针）；其赋值点不在 `0x1002bacbc` 函数体内|闭合（类型全解）；`ctx+0x88` 写入点未证实|

## 逐条证据

### 1. 调用点 2 的 `T` = `(TextEditResult, [TextBlock])`

**1.1 记录 → 流（指令级）**

`0x1002bb3d0..0x1002bb3e4`（承补证18 §3.1）：

```asm
0x1002bb3d0  adrp x0, 0x100b6f000
0x1002bb3d4  add  x0, x0, #0xd40       ; x0 = 0x100b6f0d40  内联缓存槽
0x1002bb3d8  adrp x1, 0x100987000
0x1002bb3dc  add  x1, x1, #0xcb0       ; x1 = 0x100987cb0  {rel32,len} 记录
0x1002bb3e0  bl   0x1000260c8
0x1002bb3e4  ldrsw x20, [x0, #0x30]    ; x20 = [metadata_T + 0x30]
```

`0x1000260c8` 本体（本轮重读，4 条指令定死语义）：

```asm
0x1000260d4  mov  x19, x0
0x1000260d8  ldr  x0, [x0]              ; 缓存命中即返回（0x1000260dc cbnz → 0x100026100 ldp/ret）
0x1000260e0  ldr  x9, [x1]              ; x9 = 0x00000010_000800f8（高 32 = len，低 32 = rel）
0x1000260e4  asr  x8, x9, #32           ; x8 = 16 = len
0x1000260e8  add  x0, x1, w9, sxtw      ; x0 = 0x100987cb0 + 0x800f8 = 0x100a07da8（mangled 流）
0x1000260ec  mov  x1, x8
0x1000260f0  mov  x2, #0x0              ; context = 0（自包含 mangled 名，无上下文类型）
0x1000260f4  mov  x3, #0x0              ; genericArgs = 0
0x1000260f8  bl   0x100976f40           ; swift_getTypeByMangledNameInContext2(name,len,0,0)
0x1000260fc  str  x0, [x19]             ; 回填缓存槽 0x100b6f0d40
```

字节取证（`python3` 直读二进制）：

```
0x100987cb0: f8 00 08 00 10 00 00 00   → rel=0x800f8 len=16 → 0x100987cb0+0x800f8 = 0x100a07da8
0x100a07da8: 02 3f 03 11 00 5f 53 61 79 02 2e 06 11 00 47 74 | 00 00 02 65 …（后面是别的记录）
```

**1.2 16 字节逐段解码（`r385b_ty.py 0x100a07da8`）**

|偏移|字节|解|依据|
|---|---|---|---|
|0..4|`02 3f 03 11 00`|`SR2`：rel32 = `0x0011033f`（基准 = 该 rel32 字段自身 `0x100a07da9`）→ `0x100b180e8` = `__DATA_CONST` GOT 槽 → fixup **rebase → `0x1009d91ec`**，`flags&0x1F = 17` = struct，名字串 = **`TextEditResult`**|`r321_mangling.rst:88-91`：`\x02 .{4}` = 间接指向 context descriptor；`r358_binds.json`/`r171_fixups.pkl`|
|5|`5f`|`_` = 元组元素分隔符|`r321_mangling.rst:847` `type ::= type-list 't' // tuple`|
|6..8|`53 61 79`|`Sa` = **Swift.Array**；`y` = 绑定泛型实参开始|`S`=模块 Swift，`a`=Array，`y` = bound-generic args|
|9..13|`02 2e 06 11 00`|`SR2`：rel32 = `0x0011062e`（基准 `0x100a07da8+10 = 0x100a07db2`）→ `0x100b183e0` GOT 槽 → fixup **rebase → `0x1009d8ecc`** = struct **`TextBlock`**|同上|
|14|`47`|`G` = 泛型实参表结束 ⇒ 该段类型 = `Array<TextBlock>`|mangling `G` = end of bound generic args|
|15|`74`|`t` = 元组结束符 ⇒ 整条流 = `(<elem0>) _ (<elem1>) t` = **`(TextEditResult, [TextBlock])`**|`r321_mangling.rst:847`|

工具输出原文：

```
$ python3 r385b_ty.py 0x100a07da8
0x100a07da8  <SR2 0x100b180e8 REBASE->0x1009d91ec(struct,TextEditResult)>_Say<SR2 0x100b183e0 REBASE->0x1009d8ecc(struct,TextBlock)>Gt

$ python3 r385a_gen.py 0x100987cb0
0x100987cb0 -> 0x100a07da8 len=16  02 3f 03 11 00 5f 53 61 79 02 2e 06 11 00 47 74
    LOCAL:TextEditResult(kind=17,desc=0x1009d91ec) + LIT:'_Say' + LOCAL:TextBlock(kind=17,desc=0x1009d8ecc) + LIT:'Gt'
```

注：两个 GOT 槽（`0x100b180e8` / `0x100b183e0`）是 **rebase（本地）** 而非 bind（导入）：它们指向本镜像内的 `TextEditResult`/`TextBlock` 描述符，正是「本地定义类型在 mangled 名里用符号引用代替明文」的形态。这也解释了为什么 `context=0` 仍能解出类型（两个元素都自带描述符，不依赖名字查找）。

**1.3 `[metadata_T + 0x30]` 是元组元素 #1 的偏移（不是 struct 字段偏移）**

元组元数据布局（`/tmp/rt_dl/ABIMetadata.h:1744-1785`，`TargetTupleTypeMetadata`）：

```
+0x00  TargetMetadata（Kind 字，8B）
+0x08  StoredSize NumElements
+0x10  const char *Labels
+0x18  Element[0].Type      +0x20  Element[0].Offset
+0x28  Element[1].Type      +0x30  Element[1].Offset
...（Element = {Type 8B, Offset 8B} = 0x10B；static_assert(sizeof(Element)==2*StoredSize)）
```

与既有规则一致（任务书「379 起新增/更正规则」：元组元素偏移槽 = `md+0x20+0x10i`，只读 `{0x30,0x40,0x50}`）。`0x1002bb3e4 ldrsw x20,[x0,#0x30]` = **i=1（第二元素）的字节偏移**。

因此：

- `x20 = offsetof((TextEditResult, [TextBlock]).1)`
- `0x1002bb3f4 initializeWithCopy(dest=x23, src=x21, acc=TextEditResult)` 写的是元组 **元素 #0**（偏移 0）
- `0x1002bb458 str x25,[x23,x20]` 写的是元组 **元素 #1** = `[TextBlock]`

即：`x23` 是一个**元组值缓冲**（大小 = sizeof(TextEditResult) 向上对齐 + 8），不是「对象」。

**1.4 语义复述（可直接实现）**

```c
// 0x1002bacbc（async）在 0x1002bb430 附近做的事
typedef struct { TextEditResult r; TextBlockArray blocks; } Tuple_T;   // T = (TextEditResult, [TextBlock])
Tuple_T *buf = *(Tuple_T **)(ctx + 0x88);      // x23 = [x22+0x88]
Metadata *md  = getTypeByMangledNameInContext2("…(TextEditResult,[TextBlock])…", 16, NULL, NULL);
size_t off1   = *(int32_t *)((char *)md + 0x30);   // 元素 #1 偏移
buf->r        = *src;                              // initializeWithCopy(dest=buf, src=x21, VWT=TextEditResult)
buf->blocks   = TextBlockList_takeFromJSON(...);   // 0x10021ebac 的返回（x25）
*(TextBlockArray *)((char *)buf + off1) = blocks;  // 0x1002bb458 str x25,[x23,x20]
```

**1.5 顺带结论**

- `0x100b6f0d40` 是**每调用点独立的内联缓存槽**（`0x1000260c8` 只写 `[x19]`），初值 0；元组元数据是运行期由 `swift_getTypeByMangledNameInContext2` 现造并缓存的（因此 `Labels` 字段无法静态读，元组元素在本例无标签）。
- 补证18 里「按 `metadata+0x10+4*index` 反推 index=8」的猜测**作废**：该公式只适用于非泛型 struct，元组走 `md+0x20+0x10i`（见「更正」节）。

### 2. continuation 入口 `0x1000c63ac` 与调用点 3 的 async 链

**2.1 `0x1000c63ac` 是什么**

它是 `__text` 里的一个 4 字节跳板（r176_fstarts 把它记成 size=4 的“函数”，下一个函数 0x1000c63b0）：

```asm
0x1000c63ac  b 0x1000ad294              ; ★ 唯一实质内容
0x1000c63ac 所在区段：0x1000c635c.. 全是 `b <某地址>` 的 4 字节跳板串（0x1000c63b0 → 0x10005bce0 等）
```

`0x1000ad294..0x1000ad2d4`（0x40 字节，整函数）：

```asm
0x1000ad294  orr  x29, x29, #0x1000000000000000   ; swiftasync 帧标记
0x1000ad298  sub  sp, sp, #0x20
0x1000ad29c  stp  x29, x30, [sp, #0x10]
0x1000ad2a0  str  x22, [sp, #0x8]
0x1000ad2a4  add  x29, sp, #0x10
0x1000ad2a8  ldr  x8, [x22]              ; x8 = [ctx+0] = 父 ctx（由 ramp 的 stp 写入）
0x1000ad2ac  stur x8, [x29, #-0x8]
0x1000ad2b0  ldr  x0, [x8, #0x10]        ; x0 = [父ctx+0x10] = 子任务 ctx 指针（ramp 里 `str x0,[x22,#0x10]`）
0x1000ad2b4  ldr  x22, [x22]             ; x22 = 父 ctx
0x1000ad2b8  stur x22, [x29, #-0x8]
0x1000ad2bc  bl   0x1009770d8            ; swift_task_dealloc(子 ctx)  ★ 释放 awaited 子任务的上下文
0x1000ad2c0  ldr  x0, [x22, #0x8]        ; x0 = [父ctx+0x8] = resumeParent
0x1000ad2c4  ldp  x29, x30, [sp, #0x10]
0x1000ad2c8  and  x29, x29, #0xefffffffffffffff
0x1000ad2cc  add  sp, sp, #0x20
0x1000ad2d0  br   x0                     ; 尾跳回父 ctx 的续跑入口
```

→ 语义：**"await 完了：释放子任务上下文，切回父上下文继续跑"** 的通用收尾跳板。因为它与具体 await 点无关，所以被 26 处 `stp x22,x9,[x0]` 复用（见 2.2）。

**2.2 谁把 `0x1000c63ac` 当 continuation 写进子 ctx（`stp x22,x9,[x0]`）**

`r371_who.py 0x1000c63ac` 在 `r370_adrpx.json` 里折出 **26 个 `add` 站点**，全部是同一模板（取 5 例原文）：

```asm
0x10009a590  adrp x9, 0x1000c6000
0x10009a594  add  x9, x9, #0x3ac
0x10009a598  stp  x22, x9, [x0]        ; {父 ctx, 续跑入口=0x1000c63ac}
```
站点：`0x10009a590 / 0x10009c774 / 0x10009c99c / 0x10009ccec / 0x10009d2ac / 0x10009d46c / 0x10009e22c / 0x10009e378 / 0x10009e504 / 0x10009e5b8 / 0x10009e6a0 / 0x1000a0d0c / 0x1000a0dd0 / 0x1000ad19c / 0x1000ad350 / 0x1000adff0 / 0x1000ae088 / 0x1000ae0f0 / 0x1000aeeec / 0x1000b0810 + 6 处`（由 r371_who 汇总；本次逐条验证 5 处原文一致）。

每处前面都是 `ldr w0,[<AF 记录>+4]; bl 0x1009770c0 (swift_task_alloc)`，即：**这些 async 函数体都在末尾 `await` 一个被调者，然后直接返回**，所以共用同一个“释放子 ctx + 回父”跳板。→ 0x1000c63ac 不是某个函数的专属续体，而是 **共享收尾跳板**。

**2.3 调用点 3 所属的那一条 async 链（逐段闭合）**

调用点 3 在 g 的续体 0x1002d5398。g 的入口 `0x1002d5380` 由 h（0x1002f30d8）尾跳进入。逐步：

① **F = 0x1002d5110**（0x1002d5110..0x1002d52b8，0x1a8 B，async）创建 Task：

```asm
0x1002d51fc  bl   0x100976ca0          ; swift_allocObject(metadata=0x100b2c070, size, align=7) → 闭包盒
0x1002d5200  mov  x23, x0
0x1002d5204  stp  xzr, xzr, [x0, #0x10]        ; 盒子 +0x10/+0x18 清零
0x1002d5208  add  x1, x0, x24                  ; dest = 盒 +x24(=0x20)
0x1002d520c  mov  x0, x21                      ; src = Book 值
0x1002d5210  mov  x2, x20                      ; VWT = 0x1001bf3b0 = Book 访问器
0x1002d5214  bl   0x10002962c                  ; initializeWithTake(dest=盒+0x20, src=Book)
0x1002d5218  adrp x3, 0x100988000
0x1002d521c  add  x3, x3, #0xd88       ; ★ x3 = 0x100988d88 = AF 记录 {rel32→0x1002f30d8, ctxSize=32}
0x1002d5220  mov  x0, #0x0
0x1002d5224  mov  x1, #0x0
0x1002d5228  mov  x2, x19
0x1002d522c  mov  x4, x23                      ; x4 = 闭包盒
0x1002d5230  bl   0x10020df98                  ; ★ Task.init 专用化（内部 bl 0x1009770cc = _swift_task_create）
0x1002d5234  mov  x20, x0
0x1002d5238  str  x0, [x22, #0xa0]             ; Task 句柄存 F 的 ctx +0xa0
...
0x1002d5290  add  x0, x22, #0x38
0x1002d5294  mov  x22, x19
0x1002d5298  mov  x1, x20                      ; x1 = Task 句柄
0x1002d52b4  b    0x1009750c8                  ; ★ _$sScTss5NeverORs_rlE5valuexvg = Task.value getter（await）
```

`0x10020df98` 内的关键三条（用 `r368_stubmap.json` 定名）：

```asm
0x10020e0fc  bl 0x100976ca0            ; 再造一个闭包盒（+0x10/+0x18 存 AF 记录与内层 ctx）
0x10020e104  stp x22, x19, [x0, #0x10] ; x22 = x3 = 0x100988d88，x19 = x4 = 内层盒
0x10020e15c  bl 0x1009770cc            ; _swift_task_create(flags=x0, …, function=AF 记录 0x100984f50, context=x4)
```

② **任务 trampoline = 0x10024d214**（AF 记录 `0x100984f50`/`0x100984f48` 均 → 它，ctxSize=32）：

```asm
0x10024d22c  mov  x19, x0               ; ★ 记住 runtime 给的 x0
0x10024d230  ldp  x21, x20, [x20, #0x10] ; x21 = 闭包盒+0x10 = AF 记录 0x100988d88；x20 = 内层盒（Book）
0x10024d234  adrp x23, 0x100984000
0x10024d238  add  x23, x23, #0xf40      ; AF 记录 0x100984f40（它指向 h 的 ramp）
0x10024d23c  ldr  w0, [x23, #0x4]        ; ctxSize = 32
0x10024d240  bl   0x1009770c0           ; swift_task_alloc
0x10024d248  str  x0, [x22, #0x10]
0x10024d24c  adrp x9, 0x1000c6000
0x10024d250  add  x9, x9, #0x3ac        ; ★ 又是 0x1000c63ac
0x10024d254  stp  x22, x9, [x0]         ; {trampoline ctx, 0x1000c63ac}
0x10024d258  ldrsw x9, [x23]
0x10024d25c  add  x3, x9, x23           ; x3 = ramp 目标 = 0x1002f30d8（h）
0x10024d260  mov  x0, x19               ; ★ x0 原样透传
0x10024d264  mov  x22, x8               ; x22 = 新 ctx（h 的 ctx）
0x10024d268  mov  x1, x21               ; x1 = 0x100988d88
0x10024d26c  mov  x2, x20               ; x2 = 内层盒
0x10024d280  br   x3                    ; → h
```

③ **h = 0x1002f30d8**（AF 记录 0x100988d88，ctxSize=32）——即补证18 §4.1 的那个“上游 thunk”：

```asm
0x1002f30f4  mov  x19, x0                      ; ★ 保存 x0
0x1002f3118  ldr  w0, [x8, #0xd84]             ; = [0x100988d84] = 96（g 的 AF 记录的 ctxSize）
0x1002f311c  bl   0x1009770c0                  ; swift_task_alloc(96)
0x1002f3124  str  x0, [x22, #0x10]             ; 存子 ctx 到 h 的 ctx+0x10
0x1002f3128  adrp x9, 0x1000c6000
0x1002f312c  add  x9, x9, #0x3ac               ; ★ 同一个 0x1000c63ac
0x1002f3130  stp  x22, x9, [x0]                ; {h 的 ctx, 0x1000c63ac}
0x1002f3134  add  x3, x20, x24                 ; x3 = 内层盒+0x20 = &Book（x20 = 透传下来的内层盒）
0x1002f3138  mov  x0, x19                      ; ★ x0 再次原样透传
0x1002f315c  b    0x1002d5380                  ; → g 的入口
```

④ **g 的入口 0x1002d5380**：`stp x0, x3, [x22, #0x48]` → **`[ctx+0x48] = 透传三手的 x0`**，`[ctx+0x50] = &Book`；随即 `b 0x100977114 (swift_task_switch(0x1002d5398,0,0))`。

**2.4 `[ctx+0x48]` 身份 = `Task<[TextBlock], …>` 的结果槽**

- 类型取证：F 结尾 `0x1002d52b4 b 0x1009750c8`，`r368_stubmap.json` 定名 **`_$sScTss5NeverORs_rlE5valuexvg` = `Task.value` getter**；其 `x2`（结果类型元数据）来自 `0x1002d526c..0x1002d5280`（缓存槽 `0x100b75a58` + 记录 `0x100988d90`），`r385a_gen.py 0x100988d90` → **`Sa y <TextBlock> G` = `[TextBlock]`**。同一对（缓存 `0x100b75a58`、记录 `0x100988d90`）也出现在 `0x10020df98` 的 `0x10020e110..0x10020e120` —— 即 `swift_task_create` 拿到的是同一个 `[TextBlock]` 元数据。
- 结论：`x0`（任务体入口第一寄存器）= Swift runtime 交给 task body 的 **结果缓冲指针**；它被 trampoline（`mov x19,x0`→`mov x0,x19`）→ h（`mov x19,x0`→`mov x0,x19`）两次原样转发，最后落在 g 的 `[ctx+0x48]`。
- 调用点 3 的 `0x1002d53fc str x20,[x21]`（`x21=[ctx+0x48]`）= **把 `0x10021ebac` 返回的 `[TextBlock]` 写进这个 Task 的结果槽**。F 之后 `await task.value` 取回同一数组。

**2.5 一句话数据流**

```
F 0x1002d5110 ── Task.init(0x10020df98, x3=AF 0x100988d88) ──┐
  │                                                          ├─ _swift_task_create(function=0x10024d214 任务 trampoline)
  └─[最后] b 0x1009750c8 = Task.value getter（Success=[TextBlock]）
                                                             ↓
0x10024d214（x0=futureResult 透传）→ h 0x1002f30d8（x0 透传）→ g 0x1002d5380（stp x0,x3,[x22,#0x48]）
   → 续体 0x1002d5398：0x10021b5dc(Book) → 0x10021ebac(...) → str x20,[ctx+0x48]（★调用点 3）
   → ldr x0,[x22,#8]; br x0  → 0x1000c63ac → b 0x1000ad294（释放子 ctx、切回父 ctx、br [父+8]）
```

### 3. 调用点 4 的 `w1` 开关来源 + `[0x100b1d970]` 全局值

**3.1 `[0x100b1d970]` = `__swiftEmptyArrayStorage`（闭合）**

```
r358_binds.json  ["0x100b1d970"] = ["__swiftEmptyArrayStorage", 0]
r171_fixups.pkl  fix[0x100b1d970] = ('bind', 2482, '__swiftEmptyArrayStorage')
二进制原文（8 字节）：b2 09 00 00 00 00 10 80   （chained-fixup 编码，非绝对地址）
```

即它是 **`swift` 标准库导出的空数组单例 `_swiftEmptyArrayStorage`**（bind 到导入符号）。这解释了补证18 §未证实-5：两处（调用点 4 的 `0x10035dfe0 ldr x19,[x19,#0x970]`、`0x1001b8af4` 取消路径 `0x1001b9090`）都是在「不走重建逻辑」时用 **空数组** 兜底 —— 不是“空值/空 Optional”，就是 `[TextBlock]` 的空数组实例。

第三处用法（本轮新发现，顺手闭合）：`F = 0x1002d5110` 的 `0x1002d5168..0x1002d5198`：

```asm
0x1002d5168  adrp x8, 0x100b1d000
0x1002d516c  ldr  x8, [x8, #0x970]      ; x8 = _swiftEmptyArrayStorage
0x1002d5170  mov  x24, x22
0x1002d5174  str  x8, [x24, #0x30]!     ; 写进 F 的 ctx+0x30（State 的存储槽）
...
0x1002d5180  adrp x1, 0x100988000 ; add x1,x1,#0xd78   ; 记录 0x100988d78 = State<[TextBlock]>（见下）
0x1002d5188  bl   0x1000260c8
0x1002d5194  mov  x0, x24
0x1002d5198  bl   0x1009740f0           ; _$s7SwiftUI5StateV12wrappedValuexvs = State.wrappedValue setter
```

`r385a_gen.py 0x100988d78` → `BIND:_$s7SwiftUI5StateVMn + 'ySay' + LOCAL TextBlock + 'GG'` = **`SwiftUI.State<[TextBlock]>`**。→ `[0x100b1d970]` 在该处被当作 `State<[TextBlock]>` 的初值（空数组）。

**3.2 `w1`（位 0 开关）的完整来源链（闭合到“哪个字节”）**

补证18 已证：`0x10035db0c stp x3,x5,[x22,#0x18]; strb w4,[x22,#0x28]` → `0x10035db2c ldrb w1,[x22,#0x28]` → `bl 0x10035db80`。本轮把 `w4` 一路追到源头：

① **等待侧的桩（真身）= `0x1003e9ed8`**（AF 记录 `0x10098ccf0` → 0x1003e9ed8，ctxSize=32；引用点在 `0x10035c840..0x10035c858`）：

```asm
0x1003e9ef8  mov  x19, x0                      ; ★ 透传 x0（= 任务结果槽，见 3.3）
0x1003e9efc  mov  x0, #0x0
0x1003e9f00  bl   0x1001bf3b0                  ; Book 元数据访问器
0x1003e9f04  ldur x8, [x0, #-0x8]              ; Book 的 VWT
0x1003e9f08  ldrb w9, [x8, #0x50]              ; flags（低字节 = align mask）
0x1003e9f0c  add  x10, x9, #0x20
0x1003e9f10  bic  x25, x10, x9                 ; x25 = align_up(0x20, align) = 闭包里 Book 的起始偏移
0x1003e9f14  ldr  x8, [x8, #0x40]              ; x8 = sizeof(Book)
0x1003e9f18  add  x8, x25, x8                  ; x8 = Book 结束偏移
0x1003e9f1c  and  x9, x8, #0xfffffffffffffff8  ; x9 = align8(Book 结束)
0x1003e9f20  ldp  x21, x23, [x20, #0x10]       ; x21 = 盒+0x10，x23 = 盒+0x18（闭包捕获的两个字）
0x1003e9f24  ldrb w24, [x20, x8]               ; ★★ w24 = 盒[Book 结束偏移] = 捕获的 Bool
0x1003e9f28  add  x26, x20, x9                 ; x26 = 盒 + align8(Book 结束)
0x1003e9f2c  adrp x8, 0x10098c000
0x1003e9f30  ldr  w0, [x8, #0xcec]             ; ★ = [0x10098ccec] = 48（0x10098cce8 这份记录的 ctxSize）
0x1003e9f34  bl   0x1009770c0                  ; swift_task_alloc(48)
0x1003e9f38  mov  x8, x0
0x1003e9f3c  str  x0, [x22, #0x10]
0x1003e9f40  adrp x9, 0x1000c6000
0x1003e9f44  add  x9, x9, #0x3ac               ; 0x1000c63ac（同一条收尾跳板）
0x1003e9f48  stp  x22, x9, [x0]
0x1003e9f4c  add  x3, x20, x25                 ; x3 = 盒 + x25 = &Book
0x1003e9f50  add  x5, x26, #0x8                ; x5 = 盒 + align8(Book结束) + 8
0x1003e9f54  mov  x0, x19                      ; x0 = 透传
0x1003e9f58  mov  x22, x8
0x1003e9f5c  mov  x1, x21
0x1003e9f60  mov  x2, x23
0x1003e9f64  mov  x4, x24                      ; ★★ x4 = 捕获的 Bool
0x1003e9f80  b    0x10035db0c                  ; 进 0x10035db80 的 async 入口
```

（`0x1003e9f80` 就是补证18 提到的那个 `b 0x10035db0c`：它其实是**上面这段桩的尾巴**，r176_fstarts 把它单列成一个 4 字节“函数”。同理 `0x1003e9f30 ldr w0,[x8,#0xcec]` 也是本轮找到 `0x10098cce8` 这份 AF 记录的唯一凿孔——此前 adrp+add 折叠索引找不到它，因为它以 `ldr w0,[page+#0xcec]` 形式读取 ctxSize。）

② **闭包盒 `x20` 里那个 Bool 是谁写的 = `0x10035c800`**（外层 async 函数 `0x10035c564..0x10035c9ac`，0x448 B）：

```asm
0x10035c720  ldrb w20, [x22, #0xe6]             ; ★★ w20 = 外层 async 上下文 +0xe6 的字节
0x10035c724  ldr  x25, [x22, #0x538]            ; 被捕获的 Book
...
0x10035c7dc  add  x1, x28, #0x30
0x10035c7e4  bl   0x100976ca0                   ; swift_allocObject(0x100b2e0de0, size=x28+0x30) = 闭包盒
0x10035c7e8  mov  x25, x0
0x10035c7ec  stp  xzr, xzr, [x0, #0x10]         ; 盒 +0x10/+0x18 清零（后来是 x1/x2）
0x10035c7f0  add  x1, x0, x19                   ; dest = 盒 + x19(= 上面 0x1003e9f10 同款 align_up(0x20,align))
0x10035c7f4  mov  x0, x27
0x10035c7f8  mov  x2, x26                       ; Book VWT
0x10035c7fc  bl   0x10002962c                   ; initializeWithTake → 把 Book 写进盒
0x10035c800  strb w20, [x25, x21]               ; ★★ 把 [ctx+0xe6] 的字节写进盒[align8(Book 结束)]
0x10035c804  add  x8, x25, x28
0x10035c808  ldr  x9, [x24, #0x20]
0x10035c80c  ldp  q1, q0, [x24]
0x10035c810  stur q1, [x8, #0x8]
0x10035c814  stur q0, [x8, #0x18]
0x10035c818  str  x9, [x8, #0x28]               ; 再拷一份 0x28 字节结构体到盒尾（= x5 的指向）
0x10035c840  adrp x3, 0x10098c000 ; add x3,x3,#0xcf0   ; AF 记录 0x10098ccf0 → 桩 0x1003e9ed8
0x10035c858  bl   0x10005b280                  ; Task.init 专用化（内部 _swift_task_create）
0x10035c860  str  x0, [x22, #0x598]            ; Task 句柄存外层 ctx+0x598
```

③ 外层函数自身的 `ctx+0xe6`（与 `+0xe5`）写入点在 **`0x10035c4d4 / 0x10035c4e0`**：

```asm
0x10035c4d4  strb w6, [x22, #0xe6]
0x10035c4e0  strb w3, [x22, #0xe5]
```
（同型还有 `0x1008728a0 strb w9,[x22,#0xe5]` / `0x1008728a8 strb w8,[x22,#0xe6]`，另一函数的同构写法。）

**结论**：调用点 4 的 `w1` 位 0 = **外层 async 函数（0x10035c564）上下文 `+0xe6` 的 Bool**，经「闭包盒 → 桩 0x1003e9ed8 读出 → x4 → ctx+0x28 → `ldrb w1`」四级传递：
`[ctx_outer+0xe6]` →(`0x10035c800 strb`)→ 闭包盒[align8(Book 尾)] →(`0x1003e9f24 ldrb`/`0x1003e9f64 mov x4,x24`)→ `0x10035db10 strb w4,[x22,#0x28]` →(`0x10035db48 ldrb w1`)→ `0x10035db80`。
即语义 = 「是否要走 0x10021a898（把 [TextBlock] 转成 scrollItems）这条分支」的调用方开关（由外层 async 函数决定，不是常量）。

**3.3 顺带闭合：调用点 4 所属函数的 Task 结果类型 = `PreparedTXTReader`**

桩 `0x1003e9ed8` 的 `x0`（`0x1003e9ef8 mov x19,x0` → `0x1003e9f54 mov x0,x19`）最后成为 `0x10035db0c str x0,[x22,#0x10]` → `0x10035db4c ldr x8,[x22,#0x10]` = **`0x10035db80` 的 sret（x8）**。而 `x0` 来自 `Task.init`（`0x10005b280`）创建的任务体入口第一寄存器=`任务结果缓冲`（与 §2.4 同一 ABI 槽）。⇒ 该 Task 的 `Success = PreparedTXTReader`（大结构体，故走 x8 间接返回）。

### 4. `PreparedTXTReader` / `TextBlock` 字段类型补全 + 调用点 2 的 `x23` 性质

**4.1 `PreparedTXTReader` 10 字段完整类型（`r389a_ty2.py --fields 0x1009db92c`，描述符名 `PreparedTXTReader`，flags 0x10051，kind=struct，FD=0x100aa9204，NumFields=10）**

|idx|字段名|类型流|解出的类型|
|---|---|---|---|
|0|`book`|`<SR2 0x100b183a8>` → rebase `0x1009d8f2c` struct|**`Book`**|
|1|`content`|`<SR2 0x100b180b0>` → rebase `0x1009d977c` class|**`CachedBookText`**（class，非 struct！）|
|2|`text`|`SS`|`String`|
|3|`index`|`<SR2 0x100b18120>` → rebase `0x1009d8ef4` struct|**`ReaderTextIndex`**（0x38 字节，印证补证18“0x38 字节结构体”）|
|4|`blocks`|`Say<SR2 0x100b183e0>G`|**`[TextBlock]`**|
|5|`paginationBlocks`|同上|**`[TextBlock]`**|
|6|`bookmarks`|`Say<SR2 0x100b183b8>G` → `0x1009d91a8`|**`[Bookmark]`**|
|7|`annotations`|`Say<SR2 0x100b180e0>G` → `0x1009d8e54`|**`[TextAnnotation]`**|
|8|`scrollItems`|`Say<SR1 0x1009db814>G`|**`[ReaderScrollTextItem]`**（SR1 直接指本镜像描述符 `0x1009db814`，名字串 `ReaderScrollTextItem`）|
|9|`initialMatch`|`<SR2 0x100b18210>` → `0x1009d9214` + `Sg`|**`Optional<BookTextSearchResult>`**|

→ 补证18 §6.2 里 4 个「符号引用型」全部落名：`content = CachedBookText`、`index = ReaderTextIndex`、`scrollItems = [ReaderScrollTextItem]`、字段 6/7 = `[Bookmark]`/`[TextAnnotation]`。

**4.2 `TextBlock` 9 字段类型（`r389a_ty2.py --fields 0x1009d8ecc`，FD=0x100aa5114，NumFields=9）**

|idx|字段名|flags|类型流|解出的类型|
|---|---|---|---|---|
|0|`id`|0|`<SR2 0x100b19738 _$s10Foundation4UUIDVMn>`|**`Foundation.UUID`**|
|1|`bookId`|0|同上|**`Foundation.UUID`**|
|2|`title`|0|`SS`|`String`|
|3|`startOffset`|0|`Si`|`Int`|
|4|`endOffset`|0|`Si`|`Int`|
|5|`index`|0|`Si`|`Int`|
|6|`type`|0|`<SR1 0x1009d90fc>` = enum `BlockType`|**`BlockType`**（`{chapter=0, autoBlock=1}`）|
|7|`chapterStartOffset`|**0x0002**|`SiSg`|**`Optional<Int>`**|
|8|`continuesParagraph`|**0x0002**|`SbSg`|**`Optional<Bool>`**|

（flags 0x2 = `FieldRecordFlags.IsVar`，与补证18 §6.1 的推断一致；本轮把两个 `Sg` 后缀与 idx0/1 的 `Foundation.UUID` 名称核实到字节。）

**4.3 调用点 2 的 `x23 = [ctx+0x88]` 是不是对象指针**

- 由 §1，`x23` 被 `0x1002bb458 str x25,[x23,x20]`（`x20 = [md_tuple+0x30]` = 元素 #1 偏移）与 `0x1002bb3f4 initializeWithCopy(dest=x23, acc=TextEditResult)`（元素 #0）同时使用 ⇒ **`x23` 是元组值缓冲的基址**（`(TextEditResult, [TextBlock])`），**不是对象指针**（若为对象指针，写 `[x23+x20]` 会写进对象字段而非元组元素）。
- 写入点核查：在 `0x1002bacbc..0x1002bb4cc`（517 条指令）内 **没有** `str …, [x22,#0x88]`；函数内只有 `0x1002bb384 ldr x23,[x22,#0x88]` 一处引用该槽（另有 `stp/ldp [sp,#0x88]` 两处与 ctx 无关的栈访问）。⇒ 该槽的赋值在**同函数另一分段（续体）**里。
- 结论：`x23` = 上一分段放进 `ctx+0x88` 的 **元组缓冲指针**（值语义存储），非堆对象；本轮**未**定位到 `ctx+0x88` 的具体赋值指令（见「未证实」）。

## 更正（对旧报告的修正）

1. **补证18 §3.2 / §未证实-1**：「`[metadata_T+0x30]` 的字段编号按 `metadata+0x10+4*index` 反推 index=8」——**作废**。`T = (TextEditResult, [TextBlock])` 是**元组**，元组偏移槽是 `md+0x20+0x10i`（`ABIMetadata.h` `TargetTupleTypeMetadata`：`Kind(8)+NumElements(8)+Labels(8)` 后紧跟 `Element{Type,Offset}` 各 0x10B），`md+0x30` = **元素 #1**（= `[TextBlock]`），不是第 8 个 struct 字段。
2. **补证18 §未证实-1 的“T 未还原”**：已闭合为 `(TextEditResult, [TextBlock])`（流原文见 §1.2）；`context=0` 也能解，因为两个元素都是**本地描述符的符号引用（rebase，非 bind）**。
3. **补证18 §4.1** 把 `0x1002f30d8` 称作“上游 thunk”：正名 —— 它是**被 `Task.init` 拉起的 async 任务体闭包**（AF 记录 `0x100988d88`，ctxSize 32），其内部 await 了 `0x1002d5380`（AF 记录 `0x100988d80`，ctxSize 96）。补证18 对寄存器流向的记录（x0/x3 → ctx+0x48/+0x50）**仍然成立，无需改**。
4. **补证18 §未证实-5**：`[0x100b1d970]` 已定为 `__swiftEmptyArrayStorage`（GOT bind），非“空 Optional/空值”。
5. **补证18 §6.2** 的「`content`/`index`/`scrollItems` 符号引用型未落名」已补全（§4.1）。其中 `scrollItems` 的旧猜测方向（`0x10021a898` 的返回）与类型 `[ReaderScrollTextItem]` 相容。
6. **补证18 §未证实-2**「`x23` 是对象还是缓冲」：已定为**元组值缓冲**（§4.3）。

## 未证实

1. **`ctx+0x88`（调用点 2 的 `x23`）的赋值指令**未定位：`0x1002bacbc..0x1002bb4cc` 内 0 处 `str` 到该槽，需到同 async 函数的其它分段/续体里找（下一步）。
2. **`0x10035c564` 这个外层 async 函数的身份**（它读 `ctx+0xe5`/`+0xe6`、`+0x538`/`+0x548`/`+0x550`/`+0x598`）未命名；`0x10035c4d4/0x10035c4e0` 写入的 `w6`/`w3` 又来自更上游（该函数的分段入口或调用方）。→ `w1` 已闭合到「`[外层ctx+0xe6]` 这个 Bool」，但该 Bool 的**语义名**（例如某“是否重建 scrollItems/是否首章”标志）仍待验证。
3. **`0x10035c714` 分支（`[ctx+0xe5]==1` 路径）**只读到结尾 `b 0x1009750c8`（Task.value）与另一条 Task 创建链，未逐条核对其 AF 记录与结果类型。
4. **元组元数据运行期取值**（元素 #1 的实测偏移）不可静态读：`swift_getTypeByMangledNameInContext2(context=0)` 运行期造表并缓存在 `0x100b6f0d40`；`Labels` 字段同理（本例 mangled 名不含标签）。
5. **`x5`（0x10035db80 的 `x2`）指向的 0x28 字节结构体身份**：来自闭包盒尾部拷贝（`0x10035c808..0x10035c818`，源 `[x24]`），本轮未追到 `x24 = [ctx+0x548]` 的结构体类型名。

## 脚本清单（本轮新增，前缀 `r391a_`）

|脚本|作用|
|---|---|
|`/tmp/txtr/r391a_afrec.py`|扫描 `__TEXT.__const` 区（0x100970000 起）里所有 `{rel32→ramp, u32 ctxSize}` 的 **AF 记录**，按目标地址反查；`--refs <rec>` 再用「adrp+add / adrp+ldr / 原始字节 rel32 / abs8」四种方式找引用点（本轮用它发现 `0x10098cce8` 以 `ldr w0,[x8,#0xcec]` 形式被 `0x1003e9f30` 引用）。|
|`/tmp/txtr/r391a_fold.py`|对 `full.asm` 做 adrp+add / adrp+ldr 逐条折叠（含 `ldr wN,[xM,#imm]`），`--near <addr> <±d>` 列出命中；本轮用它定位 `0x10098cce8` 的 ctxSize 读取点。|
|`/tmp/txtr/r391a_who2.py`|对任意地址做「bl/b 直接引用 + adrp 折叠 + 数据槽 rebase + rel32/abs8 原始扫描」四合一反查（补 `r371_who.py` 不查 bl/b 与 raw rel32 的缺口）。|
|`/tmp/txtr/r391a_tuple.py`|解「symref + 元组」型 mangled 流：识别 `SR2`→GOT→描述符名、`_` 分隔、末 `t`，输出 `(T1, T2)` 形式并把 `md+0x20+0x10i` 槽表列出来。|

（工具沿用：`r385b_ty.py`、`r389a_ty2.py --fields`、`r385a_gen.py`、`r382b_bytes.py`、`r371_who.py`、`r368_stubmap.json`、`r358_binds.json`、`r171_fixups.pkl`。）

### 脚本自检（本轮实跑输出）

```
$ python3 r391a_afrec.py scan 0x1003e9f80 0x10035db0c 0x1002f30d8 0x1002d5380 0x1003e9ed8
0x100988d80 -> ramp 0x1002d5380 ctxSize=96
0x100988d88 -> ramp 0x1002f30d8 ctxSize=32
0x10098cce8 -> ramp 0x10035db0c ctxSize=48      ← 调用点 4 所属函数的 AF 记录
0x10098ccf0 -> ramp 0x1003e9ed8 ctxSize=32      ← 等待它的桩

$ python3 r391a_tuple.py 0x100a07da8
SR2(struct TextEditResult) + '_Say' + SR2(struct TextBlock) + 'Gt'

$ python3 r391a_fold.py 0x10098ccec            # 记录+4 = ctxSize 的读取点
('1003e9f30', 'ldr', '0x10098ccec')
$ python3 r391a_fold.py 0x100988d84
('1002f3118', 'ldr', '0x100988d84')
$ python3 r391a_fold.py 0x100b1d970            # __swiftEmptyArrayStorage 引用点 2000+ 处（全镜像通用单例）
（输出 3880 行，已截断）

$ python3 r391a_who2.py 0x1003e9f80            # 无任何静态引用（= 只在 0x1003e9ed8 这段桩的尾巴上被“落到”）
```

`0x100b1d970` 被 2000+ 处引用，与「`__swiftEmptyArrayStorage` 是全镜像通用空数组单例」的判断一致。
