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

2. **静态唯一引用点**：`0x10020ded8` + `0x10020dedc`（`adrp x3,0x100984000` / `add x3, x3, #0xf28`），位于函数 `0x10020dd28..0x10020df98`（0x270 B，r176 边界）内，紧跟 `0x10020deec bl 0x1009770cc`（`stubmap.json` 名字 = `swift_task_create`，补证 10 写作 `_swift_task_create`，同一符号）。全镜像仅此 1 处 `add` 命中，`ldr` 类 0 命中；4 字节相对指针 0 命中；chained fixup 0 命中。

3. **落点链**（本轮闭合）：`0x100984f28`（记录）→ `0x10024d0d0`（Task 闭包引导 trampoline，async 入口）→ `0x100168cc4`（通用 async 尾调转发器）→ 用调用方在 `x3` 传入的第二枚记录 `0x100987c50`（`{→0x1002c30a8, 0x20}`）→ `0x1002c30a8`（async 捕获展开 thunk，末尾 `0x1002c3164 b 0x1002b8ff4`）→ `0x1002b8ff4`（真正的分页子 Task async 入口）→ `0x1002b9014`（resume）→ `0x100223398` → `0x100245ddc`（真分页）。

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
| w1 | `0x00000020` = **32** | `ExpectedContextSize`（async 上下文帧尺寸，8 字节对齐） | 同区 `0x100984f18` 同目标、同 0x20；本区多枚 async 入口都在 `adrp+add` 拿到「自己那枚记录」后紧跟 `ldr w0,[xN, #0x4]` 再 `bl 0x1009770c0`（`swift_task_alloc`）——例 `0x10024d0f0/0x10024d0f4/0x10024d0f8`（xN=0x100984f10，取到 0x30）与 `0x10024d080/0x10024d084/0x10024d088`（xN=0x10097d538，取到 0x20）。⇒ 第 2 字就是分配尺寸字段 |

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

**交叉验证（尺寸自洽）**：`0x10020dd28` 两个分支都用 `swift_allocObject` 建 **0x20 字节**闭包上下文盒（`0x10020de84 mov w1,#0x20` / `0x10020df20 mov w1,#0x20`，`w2=#7` 对齐），而 `0x100984f28` 的 `ExpectedContextSize` 正是 **0x20** —— 记录里的尺寸 = 该 Task 闭包上下文盒的尺寸，两者相等。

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

**同族对照**：`0x10024d060..0x10024d0d0`（size 0x70）是**完全同构**的另一枚引导 trampoline（同样 `orr x29` + `ldp x21,x20,[x20,#0x10]` + `ldr w0,[x23,#0x4]` + `bl 0x1009770c0` + `stp x22,0x1000c63ac,[x0]` + `ldrsw/add/br x3`），差别只在它取的是另一页的记录 `0x10097d538`（`0x10024d080 adrp x23,0x10097d000; 0x10024d084 add x23,x23,#0x538`），该记录字节 `f0 fb 76 ff 20 00 00 00` = `{rel32 −8979472 → 0x1000ed128, size 0x20}`（`0x1000ed128` 是 r176 函数起点，首指令 `orr x29,x29,#0x1000000000000000`）。⇒ 这类 trampoline 在镜像里成批生成、共享 resume thunk `0x1000c63ac`（本体 `0x1000c63ac: b 0x1000ad294`，跳板表项）。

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

## 四、与既有结论的对账（含「更正」）

1. **更正（补证 10/15 的措辞，非结论错误）**：补证 10 记「`0x100984f18 / 0x100984f28`（两者都在 `__const`，指向 Task closure 描述）」。本轮更正为：它们**不是"Task closure 描述符"**，而是两枚独立的 **`AsyncFunctionPointer` 记录**（`{int32 OffsetToAsyncFunction; uint32 ExpectedContextSize}`），且**两枚指向完全相同的目标**（`0x10024d0d0`，size 0x20）——**推断**（依据：两分支的闭包上下文盒类型元数据不同，`0x100b29098`/`0x100b29070`，而记录尺寸都是 0x20）是「同一个闭包体在两个分支各生成一枚记录」。
2. **确认（补证 15）**：`0x1002b8aa0 bl 0x10020dd28` 是 `0x10020dd28` 的**全局唯一 caller**（`rg '(bl|b) 0x10020dd28' full.asm` 命中 1 条）。所以 `0x100984f28` 在业务上只服务 TXT 分页这条线（`0x1002b87d4` 的 resume 半部）。
3. **确认（补证 15）**：`0x1002c30a8` 是 thunk，`0x1002c3164 b 0x1002b8ff4`；本轮补上「谁把 `x1` 设为 `0x100987c50`」这一环 —— `0x100168ce0 ldp w8,w0,[x1]` 读的正是这枚记录，`x1` 来自闭包盒 `+0x10`（见 3.1/3.2/3.3）。
4. **新增**：`0x1002b8ff4`（0x20 B）是「**入口半部**」：`stp x5,x6,[x22,#0x28]; stp x3,x4,[x22,#0x18]; str x0,[x22,#0x10]; x0=0x1002b9014; b swift_task_switch` —— 即它不分配帧（帧由上游 `0x1002c30a8` 用记录 `0x100987c48` 的 size `0x40` 分配），只是把 5 个实参落进 `ctx+0x10..+0x30` 然后挂起；resume 半部 `0x1002b9014` 才是 `mov w4,#0xc8; bl 0x100223398` 那条线。
5. **旁证 + 与补证 15 的冲突点（待验证，只作观察）**：`0x100987c28` 的 8 字节实测为 `10 0b 93 ff 10 01 00 00` = `{rel32 −7140592 → 0x1002b8738, aux = 0x110}`，布局与 1.2/1.3 的 `AsyncFunctionPointer` 记录**逐字一致**（rel32 落在 async entry、aux 为 8 的倍数），最自然的读法是「`0x1002b8738` 的记录，`ExpectedContextSize = 0x110`」。但 `adrp_index.txt` 对 `0x100987c28` **零命中**（无任何 `adrp+add/ldr` 读到它），且补证 15 已证明同区段（`0x100987bf8` 一带）是 `swift_getKeyPath` 的 keypath/Observation 数据。⇒ **本轮只记录这个"字节形如记录但无消费者"的观察，不改判补证 15**；要定论需动态确认 `0x1002b8738` 的帧尺寸是否为 0x110（见第八节建议 3）。
   同区另两枚（本轮实测，供后续轮次对照）：`0x100987c48 = ac 13 93 ff 40 00 00 00` = `{→0x1002b8ff4, 0x40}`、`0x100987c50 = 58 b4 93 ff 20 00 00 00` = `{→0x1002c30a8, 0x20}`（补证 15 记的这两组数值本轮复核一致）。

---

## 五、顺带闭合：补证 15「未证实 5」（`0x10020dd28` 的 Swift API 形态）

**闭合程度：形态已闭合（是编译器 `Task { }` 造任务惯用式的 out-of-line 实例 + 泛型优先级入参）；标准库 API 名仍未证实。**

### 5.1 入参与作用（逐条指令原文）

| 指令 | 解释 |
|---|---|
| `10020dd44 mov x19,x4` / `10020dd48 mov x22,x3` / `10020dd4c mov x21,x2` / `10020dd50 mov x23,x1` / `10020dd54 mov x24,x0` | 5 个入参落寄存器：**x0/x1 = 一个 Swift `String`（两字）**、x2 = 泛型值、x3 = `AsyncFunctionPointer` 记录、x4 = 闭包上下文盒 |
| `10020de68 mov x0,x24` / `10020de6c mov x1,x23` / `10020de70 bl 0x100974b34` | `0x100974b34` = `$sSS11utf8CStrings15ContiguousArrayVys4Int8VGvg`（`String.utf8CString` getter）→ 把「x0/x1 那个 String」转成 C 字符串数组；`0x10020de78 add x26,x0,#0x20` 取到元素首地址。**⇒ x0/x1 是一个 String（任务名）**。分页调用点传的是 `mov x0,#0; mov x1,#0` = 空串（无名） |
| `10020de64 cbz x23, 0x10020df18` | 任务名第二字为 0（空串）→ 走「不加名字选项」的分支 B；否则分支 A 把 C 串指针塞进栈块 |
| `10020dd70 bl 0x1000260c8` + `10020dd84..dd90` | `0x1000260c8(0x100b6e2f0, 0x10097b470)` 取泛型元数据，读 `[meta−8]+0x40` 的 VWT size 做**动态栈分配**（`sub x20,x9,x8; mov sp,x20`）：把 x2 那个泛型值拷进临时缓冲（`10020ddac bl 0x100029c5c`） |
| `10020ddb0 mov x0,#0` / `10020ddb4 bl 0x10097508c` | `0x10097508c` 的 GOT 槽 `0x100b1e000` bind 名 = **`_$sScPMa`**（`Swift.RawRepresentable` 的协议元数据访问器） |
| `10020ddc0 ldr x8,[x26,#0x30]` / `10020ddd0 blr x8` / `10020dde0 cmp w25,#1` | 对临时缓冲做一次协议 witness 调用（返回值与 1 比较，像 tag 判定） |
| `10020de08 bl 0x100975080` | `$sScP8rawValues5UInt8Vvg`（`RawRepresentable.rawValues`，UInt8 版）→ 取到那位 UInt8 |
| `10020de20 mov w21,#0x1000` / `10020de24 bfxil x21,x25,#0,#8` | **flags = 0x1000 且低 8 位被替换成该 UInt8**（`cmp w25,#1` 的相等分支则 flags = 0x1000 纯值，`10020de00`） |
| `10020de28 ldp x26,x25,[x19,#0x10]` | 从调用方闭包盒 `+0x10/+0x18` 取两字：`x26` = 一个对象（**actor 实例**）、`x25` = 另一个字 |
| `10020de44 bl 0x100976ec8`（`swift_getObjectType`）+ `10020de50 bl 0x100975008`（`$sScA15unownedExecutorScevgTj` = `Actor.unownedExecutor`） | x26 非空 ⇒ 取出该 actor 的 `(identity, executor)` 二元组（x20/x25）；`cbz x26 → 0x10020df0c` 时二元组置 0 |
| `10020de8c / 10020df28 bl 0x100976ca0`（`swift_allocObject`） | 两个分支各建一个 **0x20 字节闭包上下文盒**：分支 A 元数据 `0x100b29098`、分支 B 元数据 `0x100b29070`（`w1=#0x20, w2=#7`） |
| `10020de94 / 10020df30 stp x22,x19,[x0,#0x10]` | 盒 `+0x10 = x22`（= 入参 x3 记录）、`+0x18 = x19`（= 入参 x4 盒）—— 正是 `0x10024d0d0` 的 `ldp x21,x20,[x20,#0x10]` 要读的两个字 |
| `10020ded0..10020ded4` / `10020df54..10020df60` | 栈上 `TaskOptionRecord` 形块：分支 A `{w9=7, x8(→执行器二元组), x26(任务名 cstring)}`；分支 B `{0,0,x20,x25}` |
| `10020deec` / `10020df78 bl 0x1009770cc`（`swift_task_create`） | 两次创建：`x0 = flags(0x1000|priority)`, `x1 = 栈块`, `x2 = 0x1000260c8 返回值`, `x3 = 记录`, `x4 = 闭包盒`；返回 task 指针（`10020df04/10020df7c`） |

### 5.2 与全镜像同类站点的比对

* `full.asm` 里 `bl 0x1009770cc`（`swift_task_create`）共 **63 处**（`bl` 站点计数）：其中 **29 处**在调用前 14 条指令内出现 `mov w9, #0x7` + `stp x9, x8, [x29, #-0xa8]` 这种 **`TaskOptionRecord` 形栈块**（即 x1 指向 `{kind=7, ptr, value}`，与 `0x10020dd28` 内 `0x10020ded0..0x10020ded4` 完全同形）；另有 **33 处**直接 `mov x1, #0x0`（无选项块）；两类互不重叠（0 处同时出现）。⇒ 该「`{kind=7,…}` 栈块 + `x3=记录` + `x4=闭包盒`」是全镜像通用的 **Task 创建惯用式**，`0x10020dd28` 只是它的一个 out-of-line 实例。
  ⇒ **`0x10020dd28` 不是标准库里的 `Task.init` 本体，也不像 `TaskGroup.addTask`（后者要 TaskGroup 实例入参，本函数 5 个入参里没有）**；唯一特殊点是把「优先级」做成泛型 `RawRepresentable where RawValue == UInt8` 入参（因此多了 VWT 动态栈缓冲 + `rawValues` 取字节 + `bfxil` 拼 flags 三段）。
* 由此可得**事实**：`0x100984f18/0x100984f28` 这两枚记录就是该「子 Task 创建」惯用式的闭包入口登记，落到 `0x10024d0d0`。
* **仍未证实**：该「子 Task」在 Swift 源级是 `Task { }`、`Task.detached { }` 还是别的包装（`flags` 常值 `0x1000` 对应的 bit 语义没有可查符号，无 `swift-demangle`/stdlib 可对照）。

---

## 六、本轮未证实

1. **`0x10020dd28` 的源级 API 名**（`Task { }` / `Task.detached` / 其它）：形态已定（5.1/5.2），但 `flags` 的 `0x1000` 位语义、栈块 `kind=7` 的 `TaskOptionRecord` 枚举含义没有可对照的符号或常量表，无法判定是哪种 Task 构造。已查：`stubmap.json`（该地址无名字，属内部函数）、`r171_fixups.pkl`（非 bind）、全部 63 个 `bl swift_task_create` 的上下文。
2. **`0x10097508c` → `_$sScPMa` 那次 witness 调用的语义**（`ldr x8,[x26,#0x30]` + `blr x8(x0=缓冲, w1=1, x2=…)` 返回值与 1 比较）：只确认了 stub 的 GOT 绑定名，没有还原它到底在判定什么（推测与「优先级是否为某特殊值」有关，推断依据：紧随其后就是 `rawValues` 取 UInt8 并写入 flags 低 8 位）。
3. **`0x1000260c8`（`(0x100b76060, 0x100984f20)`）的返回值**：作为 `swift_task_create` 的 x2 传入。顺带观测：`0x100984f20` 的 8 字节是 `{rel32 → 0x100a6d34c, aux = 0x9}`，目标字节 `53 61 79 02 c0 ae 0a 00 47` 既不是 async 入口（首指令不是 `orr x29`）也不是合法 conformance descriptor 字段布局，**其类型未证实**。
4. **两个闭包上下文盒类型 `0x100b29098` / `0x100b29070` 的源级名**：只知是 0x20 字节、align 7 的编译器生成闭包上下文类型（无名字表可查）。
5. **`0x1000c63ac`（`b 0x1000ad294`）与 `0x100168d24`（resume 跳板）的内部**：本轮只按「跳板表项 / resume 入口」记录，未展开。
6. `0x10024d0d0` 家族（`0x10024d060 / 0x10024d0d0 / 0x10024d214 / 0x10024d344`，均 0x70 B、均 `orr x29` + `ldp x21,x20,[x20,#0x10]` + `bl swift_task_alloc` + `br x3`）除本链用到的 `0x10024d0d0` 外，其余成员的创建点未逐一回查。

---

## 七、证据索引（可复核）

| 主题 | 地址 | 关键原文 / 事实 |
|---|---|---|
| 记录本体 | `0x100984f28` | `a8 81 8c ff 20 00 00 00` = `{rel32 −7568984 → 0x10024d0d0, ExpectedContextSize 0x20}` |
| 所在节 | `__TEXT,__const` | `0x100979200 + 0xbd28`，fileoff `0x984f28` |
| 唯一静态引用 | `0x10020ded8/0x10020dedc` | `adrp x3,0x100984000` / `add x3,x3,#0xf28` |
| Task 创建调用 | `0x10020deec` | `bl 0x1009770cc`，stubmap = `swift_task_create`；`x0=flags, x1=栈块, x2=0x1000260c8 结果, x3=记录, x4=闭包盒` |
| 兄弟记录 | `0x100984f18` | `b8 81 8c ff 20 00 00 00` → 同目标 `0x10024d0d0`、同 0x20；引用点 `0x10020df68/0x10020df6c` |
| 引用扫描（3 类 0 命中） | 全镜像 | 4 字节 rel32 = 0；chained fixup rebase/bind = 0；`adrp+ldr` = 0 |
| 落点 1 | `0x10024d0d0`（0x70 B） | `ldp x21,x20,[x20,#0x10]`；用记录 `0x100984f10`（size 0x30）`swift_task_alloc`；`stp x22,0x1000c63ac,[x0]`；`br x3`→`0x100168cc4` |
| 落点 2 | `0x100168cc4`（0x60 B） | `ldp w8,w0,[x1]` 读记录；`add x1,x8,x1`；`swift_task_alloc(w0)`；`stp x22,0x100168d24,[x0]`；`br x1` |
| 第二枚记录 | `0x100987c50` | `{rel32 −7097256 → 0x1002c30a8, 0x20}`；由 `0x1002b8a88/0x1002b8a8c` 物化后经 `0x10020dd28` 写进闭包盒 `+0x10` |
| 落点 3 | `0x1002c30a8` | `ldp x21,x23,[x20,#0x10]`；`ldr w0,[x8,#0xc4c]`（记录 `0x100987c48` 的 size `0x40`）；`b 0x1002b8ff4`（`0x1002c3164`） |
| 落点 4 | `0x1002b8ff4`（0x20 B） | `stp x5,x6,[x22,#0x28]`…`x0=0x1002b9014; b 0x100977114`（`swift_task_switch`） |
| resume | `0x1002b9014`（0x40 B） | `mov w4,#0xc8; bl 0x100223398`；返回 `str x0,[x20]`；`br x0` |
| 真分页 | `0x100223398`（0x568 B） | 内含 `0x1002236a0 bl 0x100245ddc` |
| 脚注 | `0x100aeeb04` | 4 字节 rel32 → `0x10024d0d0`（`__eh_frame` 的 FDE `pc_begin`，非代码引用） |

---

## 八、下一步建议

1. 想确认「`0x10020dd28` 是哪种 Task 构造」，最小成本是在 `0x10020deec / 0x10020df78` 下断点，回读 `x0`（flags）实值：`0x1000` 之外若出现别的 bit（如 0x2000/0x4000），再对照 `swift_task_create` 的 flags 定义即可判定。
2. `0x10024d0d0` 这类「引导 trampoline + 通用转发器 `0x100168cc4`」的家族可以整批归类：凡记录 `{rel32 → 0x10024d0xx, size}` 就是 Task 闭包引导壳，凡被 `0x100168cc4` 用 `ldp w8,w0,[x1]` 读的记录就是闭包真实体。
3. `0x100987c28`（`{→0x1002b8738, 0x110}`）无静态消费者这一点值得在下一轮用「动态读 `0x1002b8738` 的 ctx 大小/帧」确认：若运行时确实按 0x110 分配，则它也是 `AsyncFunctionPointer` 记录，补证 10 未证实 1 随之闭合。
