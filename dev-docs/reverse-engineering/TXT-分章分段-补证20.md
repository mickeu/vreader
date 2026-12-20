# TXT 分章分段 补证 20 —— 四条点名补证（ctx 槽位写入 / 外层 async 函数 / Bool 分支 / 闭包盒尾部结构体）

> 目标（窄范围，只做 4 条）：
> ①「`ctx+0x88`（x23 元组值缓冲）的写入指令」——补证19 §未证实-1；
> ②「`0x10035c564` 身份 + `[ctx+0xe6]` Bool 语义名」——补证19 §未证实-2；
> ③「`[ctx+0xe5]==1` 分支链」——补证19 §未证实-3；
> ④「闭包盒尾 0x28 字节结构体（`x24=[ctx+0x548]`）类型名」——补证19 §未证实-5。
>
> 证据基线：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，txt-reader 1.2.10）；
> 全量反汇编 `/tmp/txtr/full.asm`（pc=vaddr，上界 0x100977344，漏 ret 已用 r308_raw.py 回补 0xd65f03c0）；
> 函数边界只用 `/tmp/txtr/r176_fstarts.json`。
> 前置：`TXT-分章分段-补证19.md`（§未证实 1–5 / §更正 / §脚本）、`TXT-分章分段-补证18.md`、`任务书-下一会话续跑.md`「关键 ABI / 解码规则」「379 起新增/更正规则」。
> 状态：**进行中**（草稿，边查边写）。

## 方法

- **ctx 基址寄存器**：Swift async 函数体内 `x22` 恒为当前 async 上下文（ctx）指针（ramp `stp x22,x9,[x0]` 之后由 runtime 恢复）。因此「ctx 槽写入」= `str/strb/stp ... [x22, #off]`，或 `add xA, x22, #off` 后再写 `[xA]`。跨段续体共享同一 ctx，所以写入点可能落在**同函数的其它分段**（各自是 `r176_fstarts.json` 里的独立函数起点）。
- **AF 记录（async function pointer）** = `{i32 rel32→ramp, u32 初始上下文尺寸}`，`rel32` 基准 = 记录自身地址；读 ctxSize 有两种形态：`ldr w0,[rec,#4]` 与 `adrp+ldr w0,[page,#low12]`（后者需靠 `r391a_fold.py` 折叠）。
- **tuple 元组**：元素偏移槽 = `md+0x20+0x10i`（359/370 规则）。
- **symref**：`0x01`+rel32 = 直接指本镜像描述符；`0x02`+rel32 = 间接（→GOT 槽，fixup bind/rebase）；rel32 基准 = 该 rel32 字段自身地址。
- 工具：`r391a_afrec.py`（AF 记录扫描/引用反查）、`r391a_fold.py`（adrp+add / adrp+ldr 折叠）、`r391a_who2.py`（四合一反查）、`r391a_tuple.py`、`r385a_gen.py`、`r385b_ty.py`、`r389a_ty2.py`、`r368_stubmap.json`、`r358_binds.json`、`r171_fixups.pkl`、`r176_fstarts.json`。

---

## 结论汇总

|#|点名项|结论|强度|
|---|---|---|---|
|1|`ctx+0x88`（x23 元组值缓冲）写入指令|**写点 = `0x1002bab50 str x0,[x22,#0x88]`**，属 ramp `0x1002bab34`（0x188 B，AF 记录 `0x100987cb8` {ramp, ctxSize=**336**}）。写入值 x0 = **Task 的 futureResult 结果缓冲指针**（T = `(TextEditResult, [TextBlock])`），由任务体 thunk `0x1002c4820`（AF 记录 `0x100987cc0`, ctxSize 32）`0x1002c4840 mov x19,x0` → `0x1002c48a0 mov x0,x19` → `0x1002c48d0 b 0x1002bab34` 原样透传；该 Task 由 `0x1002b9f68` 内 `0x1002ba048 bl 0x10005b26c`（T metadata 记录 `0x100987cb0`）创建|闭合|
|2|`0x10035c564` 身份 + `[ctx+0xe6]` Bool 语义|**0x10035c564 = ramp `0x10035c4b8`（AF `0x10098ccd8`，ctxSize 1536）首个体段入口**（`0x10035c560 b 0x100977114 swift_task_switch`）；`ctx+0xe5/0xe6` 是调用方 `0x1003575bc` 闭包盒捕获的两个 Bool（`0x1003e9c50` 转发 `盒[0x20]`/盒尾字节 bit0）；业务名未证实|闭合（形态）/未证实（语义名）|
|3|`[ctx+0xe5]==1` 分支链|`0x10035c588 ldrb w8,[x22,#0xe5]; cmp w8,#1; b.ne 0x10035c714`：`==1` 落空路径 A = 建另一条 Task（0x10020e944，AF 0x10098cd28）存 ctx+0x578 并 `b 0x1009750c8` await，跳过 Block 阶段；`!=1` 路径 B 进 Block 生成（补证19 归属写反已更正）|闭合|
|4|闭包盒尾 0x28 字节结构体（`x24=[ctx+0x548]`）类型名|来源闭合：调用方 `0x1003575bc` 栈帧 5 槽 {+0x68,+0x8,+0x28,+0x20,+0x18} 值拷贝（`0x100357e8c/94/9c`），经 `0x1003e9cf4 add x7,x28,#8` 传来；内联值类型非对象；类型名未证实|闭合（来源）/未证实（类型名）|

## 逐条证据

### 1. `ctx+0x88` 的写入指令 = ramp `0x1002bab34` 的 `str x0, [x22, #0x88]`

**1.1 写点原文（`0x1002bab34` 是 async 函数的 ramp，0x188 B）**

补证19 只在续体 `0x1002bacbc` 里找（该函数体内确实只有 `0x1002bb384 ldr x23,[x22,#0x88]` 一处读）；写入点在同族的 **ramp 段** `0x1002bab34`（`r176_fstarts` 把它单列为独立“函数”，size = 0x188）：

```asm
0x1002bab34  orr  x29, x29, #0x1000000000000000   ; swiftasync 帧标记
0x1002bab38  sub  sp, sp, #0x20
...
0x1002bab48  strb w5, [x22, #0x140]               ; ctx+0x140 = 参数 w5（1 字节 Bool）
0x1002bab4c  stp  x3, x4, [x22, #0x90]            ; ctx+0x90 = x3（&Book）、ctx+0x98 = x4
0x1002bab50  str  x0, [x22, #0x88]                ; ★★ ctx+0x88 = x0（参数 0）
0x1002bab54  mov  x0, #0x0
0x1002bab58  bl   0x100972938                     ; Foundation.Locale 元数据访问器（_$s10Foundation6LocaleVMa）
0x1002bab5c  str  x0, [x22, #0xa0] ...            ; 后续一路 swift_task_alloc 16 字节对齐缓冲（+0xa8..+0x140）
...
0x1002bac9c  adrp x0, 0x1002ba000
0x1002baca0  add  x0, x0, #0xcbc                  ; x0 = 0x1002bacbc（续体）
0x1002baca4  mov  x1, #0x0 ; mov x2, #0x0
0x1002bacb8  b    0x100977114                     ; swift_task_switch(0x1002bacbc, 0, 0)
```

- AF 记录：`python3 r391a_afrec.py scan 0x1002bab34` → `0x100987cb8 -> ramp 0x1002bab34 ctxSize=336`（= 0x150，与 ctx 最高槽 +0x140 相符）。
- 该 ctx 的其余槽都是 ramp 里分配的缓冲（+0xa0 Locale、+0xb0 URL、+0xb8 CharacterSet、+0xc8/+0xd0 …），所以 **ctx+0x88 是唯一一个“调用方透传指针”槽**。

**1.2 x0 是谁给的 = 任务体 thunk `0x1002c4820` 透传的 futureResult**

|环节|地址|指令|说明|
|---|---|---|---|
|①|`0x1002c4820`|`orr x29,x29,#0x1000000000000000`|thunk 本体（0xb4 B）；AF 记录 `0x100987cc0` → `0x1002c4820`，ctxSize=32|
|②|`0x1002c4840`|`mov x19, x0`|★ 记下入口 x0（= runtime 传入的 futureResult）|
|③|`0x1002c486c`|`ldp x21, x23, [x20, #0x10]`|x20 = 闭包盒（swiftself 携带）→ 取盒 +0x10/+0x18 = 两个捕获字|
|④|`0x1002c4874/878`|`ldr x24,[x8]` / `ldrb w25,[x8,#8]`|x8 = 盒 + align8(x26 + sizeof(Book)) → 取盒尾 8 字节 + 1 字节（第二捕获）|
|⑤|`0x1002c487c/880`|`adrp x8,0x100987000` / `ldr w0,[x8,#0xcbc]`|★ ctxSize = **[0x100987cbc] = 336**（就是 1.1 那份 AF 记录）|
|⑥|`0x1002c4884`|`bl 0x1009770c0`|swift_task_alloc(336)|
|⑦|`0x1002c4890/894/898`|`add x9,x9,#0x3ac` / `stp x22,x9,[x0]`|{thunk ctx, **0x1000c63ac**}（补证19 §2.2 的共享收尾跳板）|
|⑧|`0x1002c489c`|`add x3, x20, x26`|x3 = 盒 + align_up(0x20, align) = **&Book**（捕获值地址）|
|⑨|`0x1002c48a0`|`mov x0, x19`|★★ x0 原样透传（**= 入口 x0**）|
|⑩|`0x1002c48a8..8b4`|`mov x1,x21 / mov x2,x23 / mov x4,x24 / mov x5,x25`|x1,x2,x4,x5 = 盒里捕获的两个字 + 盒尾 8 字节 + 1 字节|
|⑪|`0x1002c48d0`|`b 0x1002bab34`|尾跳进 1.1 的 ramp ⇒ `0x1002bab50 str x0,[x22,#0x88]`|

**1.3 谁创建这个 Task = `0x1002b9f68` 的 `bl 0x10005b26c`（T = `(TextEditResult, [TextBlock])`）**

```asm
0x1002b9ff4  adrp x0, 0x100b2b000 ; add x0,x0,#0x3c0   ; 闭包盒类元数据 0x100b2b3c0
0x1002b9ffc  add  x1, x24, #0x9                        ; 盒大小 = x24 + 9
0x1002ba004  bl   0x100976ca0                          ; swift_allocObject → 盒
0x1002ba010  add  x1, x0, x25                          ; dest = 盒 + align_up(0x20, align)
0x1002ba014  mov  x0, x19 ; mov x2, x23
0x1002ba01c  bl   0x10002962c                          ; initializeWithTake(盒+off, src, Book VWT) → 捕 Book
0x1002ba020  add  x8, x21, x24
0x1002ba024  str  x27, [x8]                            ; 盒尾 = x27（8B）
0x1002ba02c  strb w9, [x8, #8]                         ; 盒尾 +8 = Bool（w26&1）
0x1002ba030  adrp x3, 0x100987000 ; add x3,x3,#0xcc0   ; x3 = AF 记录 0x1009877cc0→ 0x1002c4820
0x1002ba038  mov  x0, #0x0 ; mov x1, #0x0              ; flags=0, priority=nil
0x1002ba040  mov  x2, x20  ; mov x4, x21
0x1002ba048  bl   0x10005b26c                          ; ★ Task.init 专用化（含 T 记录与缓存槽）
```

`0x10005b26c`（0x14 B 桩）：

```asm
0x10005b26c  adrp x5, 0x100b6f000 ; add x5,x5,#0xd40     ; x5 = 0x100b6f0d40（内联缓存槽，同 0x1002bb3d0）
0x10005b274  adrp x6, 0x100987000 ; add x6,x6,#0xcb0     ; x6 = 0x100987cb0 = {rel=0x800f8,len=16} = T 的 mangled 记录
0x10005b27c  b    0x10005afc8
```

⇒ 与补证19 §1.2 的 `T = (TextEditResult, [TextBlock])` **同一条记录、同一个缓存槽**。

`0x10005afc8`（Task.init 专用化本体，0x230 B）尾部：

```asm
0x10005b130  mov  x0, x23 ; mov x1, x22
0x10005b138  bl   0x1000260c8                        ; getTypeByMangledNameInContext2 → x0 = T 的元数据
0x10005b13c  mov  x2, x0                             ; ★ x2 = T 元数据（决定 futureResult 缓冲大小）
0x10005b140  orr  x8, x27, x20 ; cbz x8, 0x10005b154  ; 优先级/Job 选项打包到 [x29-0xa8]
0x10005b154  mov  w9, #0x7 ; stp x9,x8,[x29,#-0xa8]
0x10005b15c  stur x26, [x29, #-0x98]
0x10005b160  sub  x1, x29, #0xa8                     ; options
0x10005b164  mov  x0, x24                            ; flags
0x10005b168  mov  x3, x21                            ; ★ function = 0x1002c4820（任务体）
0x10005b16c  mov  x4, x19                            ; ★ context = 闭包盒
0x10005b170  bl   0x1009770cc                        ; _swift_task_create(flags, options, x2=T 元数据, fn, ctx)
```

**1.4 闭合后的语义**

- Swift runtime `_swift_task_create(flags, options, futureResultType /*x2*/, function /*x3*/, context /*x4*/)` 会按 `x2`（T 元数据）准备 **futureResult 缓冲**，并在启动任务体时把它作为 **x0** 传入（任务体 thunk `0x1002c4820` 的 `mov x19,x0` 记下的就是它）。
- 该 x0 被 thunk 原样转发到实际干活的 async 函数 `0x1002bab34`，ramp 把它放进 `ctx+0x88`（`0x1002bab50`）。
- 续体 `0x1002bacbc` 里的 `0x1002bb384 ldr x23,[x22,#0x88]` 拿到的就是 **futureResult（`(TextEditResult, [TextBlock])` 结果缓冲）**；`0x1002bb3f4 initializeWithCopy(dest=x23,src=x21,VWT=TextEditResult)` 写元素 #0、`0x1002bb458 str x25,[x23,x20]`（x20 = `[md+0x30]` = 元素 #1 偏移）写元素 #1 —— **即这个 async 函数的返回值落地**，不是局部变量、也不是堆对象。

**1.5 可直接实现的伪代码（补上写点）**

```c
// ramp 0x1002bab34（被任务体 thunk 0x1002c4820 尾跳进入）
void work(ctx336 *c, void *futureResult /*x0*/, ... , void *box+off /*x3=&Book*/, u64 v4, u8 w5) {
    c->f140 = w5; c->f90 = x3; c->f98 = v4;
    c->f88  = futureResult;              // 0x1002bab50  ← 补证19 §未证实-1 找的写点
    ... swift_task_alloc 若干缓冲 ...
    return swift_task_switch(0x1002bacbc, 0, 0);
}
// 续体 0x1002bacbc
Tuple_T *buf = (Tuple_T *)c->f88;        // = futureResult（runtime 造的 T 缓冲）
buf->r = *src;                           // elem0（0x1002bb3f4）
*(TextBlockArray *)((char*)buf + md[0x30]) = blocks;  // elem1（0x1002bb458）
```

（本节写于开工 ~12 分钟。）

### 2. `0x10035c564` 身份 + `[ctx+0xe6]` Bool 语义（闭合到“身份+来源字节”，语义名未证实）

**2.1 `0x10035c564` 不是独立 async 函数，而是 ramp `0x10035c4b8` 的续体体段**

`r391a_afrec.py scan 0x10035c4b8 0x10035c564` → **`0x10098ccd8 -> ramp 0x10035c4b8 ctxSize=1536`**（只有一条 AF 记录，ramp=0x10035c4b8，ctxSize 0x600）。

ramp `0x10035c4b8..0x10035c560`（0xac B，r176_fstarts 单列）：

```asm
0x10035c4b8  orr  x29, x29, #0x1000000000000000
0x10035c4cc  add  x29, sp, #0x20
0x10035c4d0  str  x7, [x22, #0x548]     ; ★ ctx+0x548 = x7（0x28 字节结构体指针，见 §4）
0x10035c4d4  strb w6, [x22, #0xe6]      ; ★ ctx+0xe6 = w6（1 字节 Bool）
0x10035c4d8  str  x5, [x22, #0x540]
0x10035c4dc  str  x4, [x22, #0x538]
0x10035c4e0  strb w3, [x22, #0xe5]      ; ★ ctx+0xe5 = w3（1 字节 Bool）
0x10035c4e8  bl   0x10097505c            ; _$sScMMa（MainActor 元数据访问器）
0x10035c4f8  str  x0, [x22, #0x550]
0x10035c500  bl   0x100975050            ; _$sScM6sharedScMvgZ（MainActor.shared getter）→ +0x558
0x10035c520  bl   0x100026200            ; swift_getWitnessTable 懒表（x0=0x100b7ee00, x1=MainActor md, x2=[0x100b1dfe0]）
0x10035c52c  bl   0x100975008            ; _$sScA15unownedExecutorScevgTj（Actor.unownedExecutor）
0x10035c544  adrp x0, 0x10035c000 ; add x0, x0, #0x564   ; x0 = 续体 0x10035c564（= 本次点名的地址）
0x10035c560  b    0x100977114            ; swift_task_switch(0x10035c564, 0, 0)
```

⇒ **`0x10035c564` = 该 async 函数的首个体段入口（被 swift_task_switch 切到）**，不是它自己的函数起点（r176_fstarts 把它列为 fstart 是“任务体入口”，真正的 ramp/函数起点是 0x10035c4b8）。

**2.2 `w6`/`w3` 的来源 = thunk `0x1003e9c50`（AF 记录 `0x10098cce0`，ctxSize 32）转发的闭包盒字节**

`r391a_afrec.py scan 0x1003e9c50` → `0x10098cce0 -> ramp 0x1003e9c50 ctxSize=32`；唯一引用点 `0x100357ea4 add x3, x3, #0xce0`（调用方 `0x1003575bc`，其 `0x100357eb8 bl 0x1000c8334` = Task.init 专用化，x3=AF 记录、x4=闭包盒）。

`0x1003e9c50`（0xe0 B）尾部：

```asm
0x1003e9c74  mov  x19, x0                    ; 透传 futureResult
0x1003e9c7c  bl   0x1001bf3b0               ; Book 元数据访问器
0x1003e9c98  bl   0x1003d7444               ; 第二类型元数据访问器（0x1003d7444 = thunk：x1=0x100b7cb28, x2=0x1009db8fc）
0x1003e9cb8  and   x9, x8, #0xfffffffffffffff8
0x1003e9cbc  ldp   x21, x23, [x20, #0x10]   ; 盒+0x10/+0x18
0x1003e9cc0  ldrb  w24, [x20, #0x20]       ; ★ w24 = 盒[0x20]（捕获 1 字节）
0x1003e9cc4  ldrb  w25, [x20, x8]           ; ★ w25 = 盒[align8(0x20+Book+第二类型)]（捕获尾字节）
0x1003e9cc8  add   x28, x20, x9
0x1003e9ccc  adrp  x8, 0x10098c000
0x1003e9cd0  ldr   w0, [x8, #0xcdc]        ; ★ [0x10098ccdc] = 1536 = AF 记录的 ctxSize（adrp+ldr 读法）
0x1003e9cd4  bl    0x1009770c0             ; swift_task_alloc(1536)
0x1003e9ce0/4  add x9,x9,#0x3ac ; stp x22,x9,[x0]   ; {ctx, 0x1000c63ac}（共享收尾跳板）
0x1003e9cec  add   x4, x20, x26             ; x4 = 盒 + align_up(0x20, align(Book)) = &Book
0x1003e9cf0  add   x5, x20, x27             ; x5 = 盒 + align_up(0x20+sizeof(Book)+…) = 第二类型值
0x1003e9cf4  add   x7, x28, #0x8           ; ★ x7 = 盒尾 + 8（0x28 字节结构，见 §4）
0x1003e9cf8  mov   x0, x19                 ; x0 = futureResult（透传）
0x1003e9d00..d0c  mov  x1,x21 / x2,x23 / x3,x24 / x6,x25
0x1003e9d2c  b     0x10035c4b8              ; → ramp
```

⇒ **`ctx+0xe5 = w3 = 盒[0x20]`**（`ldr w8,[x19,#0x14]; strb w8,[x0,#0x20]`，调用方 `0x100357e44/48` 放入），**`ctx+0xe6 = w6 = 盒尾字节 = and w8, w20, #1; strb w8,[x28,x22]`（`0x100357e78/7c`）= 调用方闭包捕获的 Bool bit0**。

**2.3 语义结论（强推断）**

- 两者都不是从任何 State/Environment 读取，而是 **调用方（SwiftUI View 代码 `0x1003575bc`）在构造任务闭包时捕获的两个 Bool**（闭包捕获 Bool 常规形态：`and w?, x, #1` 归一化后按字节存入盒尾）。
- 因此 `w1`（调用点 4 的 `ldrb w1,[x22,#0x28]`）语义名 = **“调用方传入的 1 个 Bool 开关”**；具体业务名（如 `isReload`/`forceRepaginate`）**未证实**。

### 3. `[ctx+0xe5]==1` 分支链（闭合形态 + 更正补证19 的分支归属）

`0x10035c588..0x10035c590`：

```asm
0x10035c588  ldrb w8, [x22, #0xe5]
0x10035c58c  cmp  w8, #0x1
0x10035c590  b.ne 0x10035c714           ; ★ 不等于 1 → 跳到 0x10035c714
```

- **路径 A（`ctx+0xe5 == 1`，落空即顺序执行 0x10035c594..0x10035c710）**：
  - `0x10035c594 ldr x23,[x22,#0x538]`（调用方传的值）
  - `0x10035c5b0 bl 0x1000260c8`（元数据，x20/x19 = 0x100b6e2f0 / 0x10097b470）
  - `0x10035c5d0..0x10035c5f4` 建闭包盒，`0x10035c62c bl 0x100029670`、`0x10035c64c bl 0x100976ca0`（allocObject）、`0x10035c664 bl 0x10002962c`（initializeWithTake）
  - `0x10035c670 adrp x3,0x10098c000; add x3,x3,#0xd28`（**AF 记录 `0x10098cd28`，ctxSize=32**）→ `0x10035c688 bl 0x10020e944`（Task.init 专用化）→ `0x10035c690 str x0,[x22,#0x578]`（Task 句柄存 ctx+0x578）
  - `0x10035c6b4 bl 0x1009770c0`（swift_task_alloc）→ `0x10035c6dc..6e4` 组盒 `stp x22, 0x10035c9ac, [x20]`（x22=当前 ctx、x8=0x10035c9ac 续体）
  - `0x10035c6f0 mov x1, x23`；`0x10035c70c b 0x1009750c8`（**`_$sScTss5NeverORs_rlE5valuexvg` = Task.value getter**，即 **await 该 Task**）
  ⇒ 路径 A = **创建并 await 另一条 Task（Task.init 0x10020e944），把句柄存 ctx+0x578**；它**跳过**了下面的 Block 生成阶段。
- **路径 B（`ctx+0xe5 != 1`，`0x10035c714` 起）**：
  - `0x10035c714 ldr x8,[x22,#0x550]; 0x10035c718 str x8,[sp]`
  - `0x10035c71c ldr x24,[x22,#0x548]` = **0x28 字节结构体**（§4）
  - `0x10035c720 ldrb w20,[x22,#0xe6]` = Bool（§2）
  - `0x10035c724 ldr x25,[x22,#0x538]`
  - 之后即补证19 §3.2 已闭合的链：`0x10035c7e4 bl 0x100976ca0` → `0x10035c800 strb w20,[x25,x21]` → `0x10035c840/58 adrp x3,#0xcf0`（AF 记录 `0x10098ccf0` → 桩 `0x1003e9ed8`）→ `0x10035c858 bl 0x10005b280`（Task.init）→ 桩 `0x1003e9ed8` 的 `0x1003e9f24 ldrb` → `0x10035db10 strb w4,[x22,#0x28]` → `0x10035db48 ldrb w1`。

**结论**：`ctx+0xe5` 是“**改走另一条 Task（0x10020e944）并 await 它、跳过 Block 生成阶段**”的开关；`ctx+0xe6` 是进入 Block 生成阶段后要传给被调 Thunk 的那个 Bool。

### 4. 闭包盒尾 0x28 字节结构体（`x24 = [ctx+0x548]`）：来源已闭合，类型名未证实

- 写入：ramp `0x10035c4d0 str x7,[x22,#0x548]`；读取：`0x10035c71c ldr x24,[x22,#0x548]`。
- x7 来自 thunk `0x1003e9c50` 的 **`0x1003e9cf4 add x7, x28, #0x8`**（x28 = 闭包盒 + align8(...)，即盒尾值区的起点 +8）。
- 盒尾值区由调用方 `0x1003575bc` 写入（`0x100357e80..0x100357e9c`）：

```asm
0x100357e80  add  x8, x28, x27                ; x8 = 盒 + align8(0x20+Book+第二类型)
0x100357e84  ldr  x10, [x19, #0x68]
0x100357e88  ldr  x9,  [x19, #0x8]
0x100357e8c  stp  x10, x9,  [x8, #0x8]        ; 0x28B 结构 @+0x00/+0x08
0x100357e90  ldp  x9, x10, [x19, #0x20]       ; x9=[x19+0x20], x10=[x19+0x28]
0x100357e94  stp  x10, x9, [x8, #0x18]        ;       @+0x10/+0x18
0x100357e98  ldr  x9, [x19, #0x18]
0x100357e9c  str  x9, [x8, #0x28]             ;       @+0x20
```

⇒ **0x28 字节 = 5 个 64 位字，纯值拷贝，来自调用方 `0x1003575bc` 栈帧 x19 的 5 个槽：{+0x68, +0x8, +0x28, +0x20, +0x18}**。它无 retain/release、无 VWT 访问，是**内联值类型**；类型名未追到（见「未证实」）。

## 更正（对旧报告的修正）

1. **补证19 §未证实-3 的分支归属写反**：`0x10035c588 ldrb w8,[x22,#0xe5]; cmp w8,#1; b.ne 0x10035c714`，**`0x10035c714` 是 `!=1` 的分支（路径 B）**；`==1` 的路径是顺序落入的 `0x10035c594..0x10035c710`（路径 A：`bl 0x10020e944` 建 Task + 尾部 `b 0x1009750c8` await 它）。
2. **补证19 §未证实-2 的「更上游参数 spill」**：正是 **ramp `0x10035c4b8`**，其 AF 记录 `0x10098ccd8`（ctxSize 1536）；`0x10035c564` 是该函数的**首个体段入口**，不是独立函数。
3. **补证19 §未证实-1** 已闭合（§1）。
4. **新增 ctxSize 读法样本**：`0x1003e9cd0 ldr w0,[x8,#0xcdc]` → `[0x10098ccdc]=1536` 是 `ldr w0,[rec,#4]` 之外的第二形态（adrp+ldr 高偏移）。

## 未证实

1. **`ctx+0xe6` 的业务语义名**：已证是调用方闭包捕获 Bool bit0（`and w8,w20,#1`），w20 在 `0x1003575bc` 内的取值来源未追到底。
2. **`ctx+0xe5` 的业务语义名**（“是否改走 0x10020e944 那条 Task”）；源自调用方闭包 `盒[0x20]=[x19+0x14]`。
3. **路径 A 那条 Task 的结果类型**（`0x10020e944` 的 AF 记录 `0x10098cd28`，ctxSize 32）与 `0x10035c9ac` 续体体未读。
4. **0x28 字节结构体的类型名**：5 槽的类型名需从调用方 `x19+0x68/…` 的代表元数据反查，本轮未做。
5. 第二类型元数据访问器 `0x1003d7444`（x1 表 `0x100b7cb28`、x2 描述符 `0x1009db8fc`）未落名。

## 脚本清单（本轮新增，前缀 `r392a_`）

|脚本|作用|
|---|---|
|`/tmp/txtr/r392a_ctx88.py`|扫 full.asm 里「写 async 上下文槽」的站点：识别 `[x22,#off]` 与 `add xR,x22,#imm` 派生的 `[xR, #off2]`（tot=imm+off2==off），可选 `--near <fstart>` 只列该函数；输出 `地址 + 所属 fstart + 指令原文 + 基址寄存器`。`python3 r392a_ctx88.py 0x88` → 262 条，其中 `0x1002b*` 段 4 条（`0x1002b879c/0x1002ba7a0/0x1002baabc/0x1002bab50`），`0x1002b9f68` 族内 `0x1002bab50` 就是 §1 的写点。|

（工具沿用：`r391a_afrec.py scan/refs`、`r391a_fold.py`、`r391a_who2.py`、`r391a_tuple.py`、`r385b_ty.py`、`r389a_ty2.py`、`r368_stubmap.json`、`r358_binds.json`、`r171_fixups.pkl`、`r176_fstarts.json`、`r308_raw.py`。）
