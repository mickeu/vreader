# TXT 分页补证 16：子 Task 描述符 `0x100984f28` 的落点（AsyncFunctionPointer → 0x10024d0d0 → 0x100168cc4 → 0x1002c30a8 → 0x1002b8ff4）

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，`VA = 0x100000000 + fileoff`）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）。
**本轮口径**：`full.asm` 全文检索 + `/tmp/txtr/adrp_index.txt`（adrp+add/ldr 预建索引，83,339 `add` / 45,780 `ldr` / 2,903 `ldr0` 条）+ 直接读二进制。

## 结论先行

1. **`0x100984f28` 不是代码、不是元数据，是一枚 8 字节的 Swift「async function pointer 记录」（`AsyncFunctionPointer`）**，位于 `__TEXT,__const`（段基 `0x100979200`，size `0x2f503`，段内偏移 `0xbd28`，fileoff `0x984f28`）。
   原文：`0x100984f28: a8 81 8c ff 20 00 00 00`
   - 第 1 字 `0xff8c81a8` = **−7,568,984**（相对自身），`0x100984f28 + (−7568984) = 0x10024d0d0` → 目标 async 入口。
   - 第 2 字 `0x00000020` = **32**，即 `ExpectedContextSize`（async 上下文帧大小）。
   - 校验口径：同区 `0x100984f00/0x100984f08/0x100984f10/0x100984f18/0x100984f40/0x100984f48/0x100984f50` 等记录的目标全部落在 `__TEXT.__text` 且首条指令都是 `orr x29, x29, #0x1000000000000000`（async 函数入口标记），第 2 字全部是 8 的倍数（0x20/0x30/0x80）→ 该 8 字节布局就是 `{int32 rel32 → async entry; uint32 expectedContextSize}`。

2. **静态唯一引用点**：`0x10020ded8` + `0x10020dedc`（`adrp x3,0x100984000` / `add x3, x3, #0xf28`），位于函数 `0x10020dd28..0x10020df98`（0x270 B）内，紧跟 `0x10020deec bl 0x1009770cc`（stubmap = `_swift_task_create`）。全镜像仅此 1 处 `add` 命中，`ldr` 类 0 命中。

3. **落点链**（本轮闭合）：`0x100984f28`（记录）→ `0x10024d0d0`（Task 闭包引导 trampoline，async 入口）→ `0x100168cc4`（通用 async 尾调转发器）→ 用调用方在 `x3` 传入的第二枚记录 `0x100987c50`（`{→0x1002c30a8, 0x20}`）→ `0x1002c30a8`（`b 0x1002b8ff4` 的 thunk）→ `0x1002b8ff4`（真正的分页子 Task async 入口）。

（下节起逐条给指令原文与扫描数字；未证实项单列。）

---

## 一、`0x100984f28` 的字节与类型判定（实证）

### 1.1 所在段

Mach-O 段落表（`LC_SEGMENT_64` 解析，`__TEXT` vm 0x100000000 size 0xb18000）：

| 段 | 节 | 起始 | 大小 | fileoff | 目标相对节内偏移 |
|---|---|---|---:|---:|---:|
| `__TEXT` | **`__const`** | `0x100979200` | `0x2f503` | `0x979200` | `0xbd28` |

即 `0x100984f28` 落在 `__TEXT,__const`（常量数据区），不是 `__text`（代码），也不是 `__swift5_typeref`／`__cstring`。

### 1.2 8 字节原文与解读

```text
0x100984f28: a8 81 8c ff 20 00 00 00
0x100984f30: 9e 7b 08 00 09 00 00 00      (下一条记录的边界，见 1.3)
```

| 字 | 原值 | 解读 | 依据 |
|---|---|---|---|
| w0 | `0xff8c81a8` = **−7,568,984** | 相对自身的有符号偏移，`0x100984f28 + (−7568984) = 0x10024d0d0` | ARM64 `adrp+add` 把 `0x100984f28` 作为**记录地址**传给 `_swift_task_create`（见第二节），Swift 的 `AsyncFunctionPointer` 记录第 1 字即 `OffsetToAsyncFunction`（相对记录自身） |
| w1 | `0x00000020` = **32** | `ExpectedContextSize`（async 上下文帧尺寸，8 字节对齐） | 同区 `0x100984f18` 同目标、同 0x20；async 入口 `0x10024d0d0` 在 `0x10024d0f8 ldr w0,[x23,#0x4]` 处正是取这个字当 `swift_task_alloc` 的尺寸（同族入口 `0x10024d088` 同型指令取 `0x100984f00` 的 +4 字） |

**结论（事实）**：`0x100984f28` 是 **Swift `AsyncFunctionPointer` 记录（async function pointer record）**，8 字节，内容为「async 入口 = `0x10024d0d0`；期望上下文大小 = 0x20」。它**不是**元数据描述符（不是 `ContextDescriptor`／`ProtocolConformanceDescriptor`），也**不是**函数指针本体。

### 1.3 同区邻居（证明「该 8 字节布局 = {rel32→async 入口; size}」）

把 `0x100984f00..0x100984f80` 按 8 字节步进解码，目标的**首条指令**全部是 `orr x29, x29, #0x1000000000000000`（Swift `swiftasync` 函数入口标记，置 x29 bit60），且目标都在 `r176_fstarts.json` 里是**函数起点**：

| 记录地址 | 字节 | rel32 → 目标 | size | 目标首指令 | 目标函数边界（r176） |
|---|---|---|---:|---|---|
| `0x100984f00` | `60 81 8c ff 20 00 00 00` | `0x10024d060` | 0x20 | `orr x29,x29,#0x1000000000000000` | `0x10024d060..0x10024d0d0` |
| `0x100984f08` | `4c 65 88 ff 80 00 00 00` | `0x10020b454` | 0x80 | 同上 | `0x10020b454..0x10020b55c` |
| `0x100984f10` | `b4 3d 7e ff 30 00 00 00` | `0x100168cc4` | 0x30 | 同上 | `0x100168cc4..0x100168d24` |
| `0x100984f18` | `b8 81 8c ff 20 00 00 00` | **`0x10024d0d0`** | 0x20 | 同上 | `0x10024d0d0..0x10024d140` |
| `0x100984f28` ★ | `a8 81 8c ff 20 00 00 00` | **`0x10024d0d0`** | 0x20 | 同上 | 同上 |
| `0x100984f40` | `38 49 8b ff 30 00 00 00` | `0x100239878` | 0x30 | 同上 | `0x100239878..0x1002398d8` |
| `0x100984f48` | `cc 82 8c ff 20 00 00 00` | `0x10024d214` | 0x20 | 同上 | `0x10024d214..0x10024d284` |
| `0x100984f50` | `c4 82 8c ff 20 00 00 00` | `0x10024d214` | 0x20 | 同上 | 同上 |

**注**：同位区间里还混着 `0x100984f20 / 0x100984f30 / 0x100984f38 / 0x100984f58 …` 这些 `{rel32 → 0x100a1xxxx, 小整数 0x9/0xc}` 的条目：它们的目标字节是 `53 61 79 02 …` / `02 1f 06 10 …`，不是 async 入口（前 4 字节不是 `orr x29` 编码），说明 `__const` 同一段是**多种相对指针记录混排**，判型必须看目标首指令 —— 这也是本轮把 `0x100984f28` 判定为 AsyncFunctionPointer（而非「__const 里某个描述符」）的关键对照。

---

## 二、谁引用 `0x100984f28`（全镜像四类扫描）

| 扫描口径 | 命中数 | 命中点 |
|---|---:|---|
| `adrp+add`（`/tmp/txtr/adrp_index.txt`，全量 83,339 条 `add`） | **1** | `0x10020dedc`（`adrp` 在 `0x10020ded8`） |
| `adrp+add` / `adrp+ldr`（本轮独立流式重扫 `full.asm`，自建 adrp 寄存器跟踪） | **1** | 同上，`10020dedc: add x3, x3, #0xf28` |
| `adrp+ldr`（`adrp_index.txt` 的 `ldr`/`ldr0` 两类，45,780 + 2,903 条） | **0** | — |
| 全文件 4 字节相对指针（`P + int32(P) == target`，含 target−1 的 indirectable 形式，4 字节步进全扫 13.4 MB） | **0** | — |
| Chained fixups（`r171_fixups.pkl` 的 `rev` 反查表，16,744 条 rebase/bind 目标） | **0** | — |
| 文本 `bl/b 0x100984f28` | 0（该地址非代码） | — |

对照（同一扫描器对同族记录的结果，说明扫描不是空跑）：

| 目标 | 4 字节相对指针命中 | 说明 |
|---|---|---|
| `0x100984f18` | 0 | 记录被 `0x10020df6c` 直接 `add` 取 |
| `0x100984f10` | 0 | 记录被 `0x10024d0f4` 直接 `add` 取 |
| `0x10024d0d0`（本记录指向的入口） | **3** | `0x100984f18`(`0xff8c81b8`)、`0x100984f28`(`0xff8c81a8`)、`0x100aeeb04`(`0xff75e5cc`，`__eh_frame` 的 FDE `pc_begin`) |

**引用点原文（唯一）**：

```asm
10020ded8:  adrp x3, 0x100984000            ; 页基
10020dedc:  add  x3, x3, #0xf28             ; x3 = 0x100984f28  ← 本记录
10020dee0:  sub  x1, x29, #0x98             ; x1 = 栈上 TaskOptionRecord 块
10020dee4:  mov  x0, x21                    ; x0 = flags（0x1000 | priority 低字节）
10020dee8:  mov  x4, x24                    ; x4 = 闭包上下文盒（swift_allocObject 出来的 0x20 字节）
10020deec:  bl   0x1009770cc                ; stub = swift_task_create
```

**中文解释**：唯一使用点就是「创建子 Task」的 `swift_task_create(flags, futureFlags, initialContext?, closureEntryPtr, closureContext)`：`x3` = 本 `AsyncFunctionPointer` 记录地址（运行时读记录里的 rel32 得到闭包体 `0x10024d0d0`、读 size 分配 Task 帧）。它位于函数 **`0x10020dd28..0x10020df98`（0x270 B，r176 边界）** 的第 `0x1b4` 字节处。

**兄弟记录 `0x100984f18` 的引用点**（同一函数的另一个分支，同目标同尺寸）：

```asm
10020df68:  adrp x3, 0x100984000
10020df6c:  add  x3, x3, #0xf18             ; x3 = 0x100984f18
10020df70:  mov  x0, x21
10020df74:  mov  x4, x23
10020df78:  bl   0x1009770cc                ; swift_task_create
```

**两分支的差别只在闭包上下文盒的类型元数据**：`0x10020de7c..0x10020de8c` 用 `0x100b29098`（`swift_allocObject`，size 0x20，align 7）走「`x23 != 0`」分支（`0x10020de64 cbz x23, 0x10020df18` 不跳时）；`0x10020df18..0x10020df28` 用 `0x100b29070` 走「`x23 == 0`」分支。两处都用 `stp x22, x19, [x0, #0x10]` 把「记录指针 `x22`（= 调用方传进来的 `x3`）+ 外层捕获盒 `x19`（= 调用方 `x4`）」写进盒子 `+0x10/+0x18`。这条布局是第四节链路的钥匙。

---

## 三、`0x100984f28` 落到哪里：四级落点链

### 3.1 第一级：`0x10024d0d0`（Task 闭包引导 trampoline，async 入口，0x70 B）

`r176_fstarts.json`：`0x10024d0d0` 是**函数起点**，下一个起点 `0x10024d140`（size 0x70）。全文如下（`full.asm`）：

```asm
10024d0d0:  orr  x29, x29, #0x1000000000000000   ; swiftasync 入口标记（bit60）
10024d0d4:  str  x23, [sp, #-0x30]!
10024d0d8:  stp  x21, x19, [sp, #0x8]
10024d0dc:  stp  x29, x30, [sp, #0x20]
10024d0e0:  str  x22, [sp, #0x18]
10024d0e4:  add  x29, sp, #0x20
10024d0e8:  mov  x19, x0                         ; 保存实参 x0
10024d0ec:  ldp  x21, x20, [x20, #0x10]          ; 闭包上下文盒 +0x10/+0x18 → x21 / x20
10024d0f0:  adrp x23, 0x100984000
10024d0f4:  add  x23, x23, #0xf10                ; x23 = 0x100984f10（同区记录，→0x100168cc4，size 0x30）
10024d0f8:  ldr  w0, [x23, #0x4]                 ; w0 = 0x30 = ExpectedContextSize
10024d0fc:  bl   0x1009770c0                     ; swift_task_alloc(0x30) → 新 async 帧
10024d100:  mov  x8, x0
10024d104:  str  x0, [x22, #0x10]                ; 父帧 +0x10 = 子帧指针（挂起槽）
10024d108:  adrp x9, 0x1000c6000
10024d10c:  add  x9, x9, #0x3ac                  ; 0x1000c63ac = 本层的 resume thunk
10024d110:  stp  x22, x9, [x0]                   ; 子帧头 = { parent=x22, resume=0x1000c63ac }
10024d114:  ldrsw x9, [x23]                      ; x9 = rel32（−8503884）
10024d118:  add  x3, x9, x23                     ; x3 = 0x100168cc4（记录指向的 async 入口）
10024d11c:  mov  x0, x19
10024d120:  mov  x22, x8                         ; x22 = 新帧
10024d124:  mov  x1, x21                         ; x1 = 盒+0x10（Task 创建时传的 x3 记录）
10024d128:  mov  x2, x20                         ; x2 = 盒+0x18（Task 创建时传的 x4 捕获盒）
10024d12c:  ldp  x29, x30, [sp, #0x20]
10024d130:  ldp  x21, x19, [sp, #0x8]
10024d134:  ldr  x23, [sp], #0x30
10024d138:  and  x29, x29, #0xefffffffffffffff
10024d13c:  br   x3                              ; 尾跳到 0x100168cc4
```

**语义（事实）**：`0x10024d0d0` 是 **Task 闭包体的「引导 + 转发」壳**：它把 Task 创建时传进来的闭包上下文盒（`x20`，布局 `{+0x10 记录, +0x18 捕获}`）拆成两个实参，再用同区另一枚记录 `0x100984f10`（size 0x30）为被调函数 `0x100168cc4` 分配 async 帧，然后 `br` 过去。它本身不含业务逻辑。

**同族对照**：`0x10024d060..0x10024d0d0`（size 0x70）是**完全同构**的另一枚 thunk，只是它读的记录是 `0x100984f00`（`0x10024d080 adrp 0x10097d000` → `0x10097d538`，见下注）与 `0x1000c63ac` 同 resume。**注**：`0x10024d060` 取的是 `0x10097d538`（另一页的同类记录），说明这类 trampoline 在镜像里成批生成、共享 resume thunk `0x1000c63ac`。`0x1000c63ac` 本体是 `b 0x1000ad294`（`0x1000c63ac: b 0x1000ad294`，跳板表项）。

### 3.2 第二级：`0x100168cc4`（通用 async 尾调转发器，0x60 B）

`r176` 边界：`0x100168cc4..0x100168d24`。

```asm
100168cc4:  orr  x29, x29, #0x1000000000000000
100168cc8:  sub  sp, sp, #0x20
100168ccc:  stp  x29, x30, [sp, #0x10]
100168cd0:  str  x22, [sp, #0x8]
100168cd4:  add  x29, sp, #0x10
100168cd8:  mov  x20, x2                         ; 闭包上下文（捕获盒）→ x20
100168cdc:  str  x0, [x22, #0x18]                ; 存实参 x0 到帧 +0x18
100168ce0:  ldp  w8, w0, [x1]                    ; 读 x1 处记录的 {rel32, size}
100168ce4:  sxtw x8, w8
100168ce8:  add  x1, x8, x1                      ; x1 = 目标 async 入口
100168cec:  str  x1, [sp]
100168cf0:  bl   0x1009770c0                     ; swift_task_alloc(size)
100168cf4:  mov  x8, x0
100168cf8:  str  x0, [x22, #0x20]
100168cfc:  adrp x9, 0x100168000
100168d00:  add  x9, x9, #0xd24                  ; 0x100168d24 = resume thunk
100168d04:  stp  x22, x9, [x0]                   ; 新帧头 = { parent=x22, resume=0x100168d24 }
100168d08:  add  x0, x22, #0x10                  ; x0 = 新帧 +0x10（实参区）
100168d0c:  mov  x22, x8
100168d10:  ldr  x1, [sp]                        ; x1 = 目标入口
100168d14:  ldp  x29, x30, [sp, #0x10]
100168d18:  and  x29, x29, #0xefffffffffffffff
100168d1c:  add  sp, sp, #0x20
100168d20:  br   x1                              ; 跳进记录指向的 async 入口
```

**语义（事实）**：`0x100168cc4` 是**通用「按记录跳转」的 async 尾调转发器**：`x1` 进来是一枚 `AsyncFunctionPointer` 记录地址，它自己读出 `{rel32, ExpectedContextSize}`、按 size 建帧、把 `x0` 挪到「新帧+0x10」、把捕获盒放进 `x20`，再 `br` 到记录目标。**它没有任何 `bl` caller（`rg '(bl|b) 0x100168cc4' full.asm` 命中 0）**，只能被 3.1 的 `br x3` 这类尾跳进入 —— 与「转发器」定位一致。

### 3.3 第三级：调用方塞进盒子的第二枚记录 `0x100987c50` → thunk `0x1002c30a8`

`0x100168cc4` 的 `x1` 来自 `0x10024d0d0` 的 `x21` = 闭包盒 `+0x10` = Task 创建时调用方传入的 `x3`。补证 10 已定位该调用点：

```asm
1002b8a88:  adrp x3, 0x100987000
1002b8a8c:  add  x3, x3, #0xc50                  ; x3 = 0x100987c50（第二枚 AsyncFunctionPointer 记录）
1002b8a90:  mov  x0, #0x0
1002b8a94:  mov  x1, #0x0
1002b8a98:  mov  x2, x25
1002b8a9c:  mov  x4, x19                         ; x4 = 捕获盒
1002b8aa0:  bl   0x10020dd28                     ; ← 本轮第三节函数的唯一 caller（全镜像仅此 1 处）
```

由此 `0x100168cc4` 读 `0x100987c50` 得到目标 `0x1002c30a8`（补证 15 已记 `0x100987c50 = {→0x1002c30a8, 0x20}`；本轮复核一致性：`0x1002c30a8` 确实是 r176 函数起点，且首指令 `orr x29,x29,#0x1000000000000000`）。

```asm
1002c30a8:  orr  x29, x29, #0x1000000000000000   ; 函数起点，async 入口
...
1002c30cc:  mov  x0, #0x0
1002c30d0:  bl   0x1001bf3b0                     ; 取捕获类型元数据（x0 = 0）
1002c30d4:  ldur x8, [x0, #-0x8]                 ; *(-8) = VWT/类型上下文
1002c30d8:  ldrb w9, [x8, #0x50]                 ; flags
1002c30dc..1002c30f8  由 flags/size 算两个对齐后的捕获槽偏移 x27 / x9
1002c30fc:  ldp  x21, x23, [x20, #0x10]         ; 捕获两字
1002c3100:  add  x8, x20, x8
1002c3104:  ldp  x24, x25, [x8]                  ; 再捕获两字
1002c3108:  ldr  x26, [x20, x9]                  ; 再捕获一字
1002c310c:  adrp x8, 0x100987000
1002c3110:  ldr  w0, [x8, #0xc4c]                ; 读 0x100987c4c（记录 0x100987c48 的 size 字 = 0x40）
1002c3114:  bl   0x1009770c0                     ; swift_task_alloc(0x40)
1002c3118:  mov  x8, x0
1002c311c:  str  x0, [x22, #0x10]
1002c3120:  adrp x9, 0x1000c6000
1002c3124:  add  x9, x9, #0x3ac                  ; 0x1000c63ac（同族共享 resume thunk）
1002c3128:  stp  x22, x9, [x0]
1002c312c:  add  x3, x20, x27                    ; 第 3 实参 = 捕获区某槽
1002c3130:  mov  x0, x19
1002c3134:  mov  x22, x8
1002c3138:  mov  x1, x21
1002c313c:  mov  x2, x23
1002c3140:  mov  x4, x24
1002c3144:  mov  x5, x25
1002c3148:  mov  x6, x26
1002c3160:  and  x29, x29, #0xefffffffffffffff
1002c3164:  b    0x1002b8ff4                     ; ← 尾跳到真正的分页子 Task async 入口
```

### 3.4 第四级（终落点）：`0x1002b8ff4`

`0x1002c3164: b 0x1002b8ff4`。补证 15 已闭合：`0x1002b8ff4` 是 async entry（`0x100ac7cbc` 的 `__swift5_as_entry` 表项登记它为 async entry），resume 半部 `0x1002b9014`，其 `0x1002b9038 bl 0x100223398`，而 `0x1002236a0 / 0x1002b9038` 这条线上有 `bl 0x100245ddc`（真分页 CTFramesetter 循环一侧）。故**整条链最终落在真分页代码**。

### 3.5 落点链一句话

`0x100984f28`（AsyncFunctionPointer 记录，`__const`）→ `swift_task_create`（`0x10020deec`）→ 运行时以它为闭包体 → `0x10024d0d0`（async 引导 trampoline，0x70 B）→ `0x100168cc4`（通用 async 转发器，0x60 B）→ 读调用方在盒子 `+0x10` 里塞的第二枚记录 `0x100987c50` → `0x1002c30a8`（async 捕获展开 thunk）→ `0x1002b8ff4`（**真分页子 Task 的 async 入口**）→ `0x1002b9014`（resume）→ `0x100223398` → `0x100245ddc`（真分页）。

---

*（本文件为草稿，随后以 file_edit 追加。）*
