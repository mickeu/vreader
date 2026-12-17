# EPUB 完整实现 · 补证 18 —— `PageCurlReaderView` 的 `+0x3a8/+0x3b0`（`onCommitPreparedPage`）store 站点（构造点）

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳，image base `0x100000000`，**VA = 0x100000000 + fileoff**）。
> 工具：python3 直读二进制 + `/tmp/txtr/full.asm`（101MB 文本反汇编）。**本轮未用 r2 批量命令**（全程 python 流式扫描）。
> 前序依赖：补证 15（`0x1004264b8 blr x21` = `onCommitPreparedPage` 运行时调用点）、补证 16（`0x1004229a0` Coordinator 构造，整块 `memcpy 0x3b8`；`0x10042a474` = `makeCoordinator()` 见证实现）、补证 17（无闭包捕获 `PageCurlReaderView`；`0x10042a474` 身份闭合）。
> 本轮专攻（窄）：在 `__text` 里找对 `PageCurlReaderView` 结构体字段 `+0x3a8`（invoke 函数指针）/`+0x3b0`（context 指针）的 **store**（含整块 `0x3b8` 的 memcpy 复制点），逐个判定是否为「视图值构造点」。

## 0. 结论先行

1. **全 `__text` 只有 3 个函数会写 `PageCurlReaderView` 的 `+0x3a8/+0x3b0`，且三者都是「值见证表（value witness）」拷贝函数，不是构造点**：
   - `0x10042c248` = `initializeWithCopy`（对 `0x10042d80c` 被调，`0x10042c6bc/0x10042c6c0` 写闭包对）
   - `0x10042c700` = `assignWithCopy`（`0x10042cf78/0x10042cf80` 与 `0x10042cf9c/0x10042cfa0` 两条分支）
   - `0x10042cfdc` = `assignWithTake`（`0x10042d45c/0x10042d464`、`0x10042d478/0x10042d47c`）
   三处写入的值**全部来自另一个已存在的 `PageCurlReaderView` 值**（`ldr x8,[x20,#0x3a8]` / `ldr x9,[x20,#0x3b0]`，源指针 `x20`），**没有一处用 `adrp+add` 取代码地址**，也没有一处写 `xzr`（nil）。
2. **不存在「视图值构造点」的直接 store**：全二进制对 `#0x3a8]` / `#0x3b0]` 的 `str/stp/strb/strh/stur…` 全量命中 **178 条**，覆盖 **85 个函数**；其中「同一基址寄存器上同时出现 0x3a8 与 0x3b0 两个偏移」的函数 **27 个**，逐个核对后**没有一个是 `PageCurlReaderView` 的构造点**（判据：同函数还写 `>= 0x3b8` 的偏移 = 超出本类型 0x3b8 大小；或写入宽度/值类型不符，如 `strb`/`strh`/`d` 寄存器/`q` 16 字节）。
3. **`0x3b8` 整块拷贝点共 6 处**（`mov w2, #0x3b8; bl memcpy`），全部是「复制已存在的值」，**没有一处是从常量/模板构造**：
   `0x100421780`、`0x100422cf8`（Coordinator.init）、`0x100429edc`、`0x10042a3ac`（makeUIViewController 见证）、`0x10042a3f8`（updateUIViewController 见证）、`0x10042a494`（makeCoordinator 见证）。另 3 处 `add x0, sp, #0x3b8`（`0x10042a490`/`0x10042a4ac`/`0x10042a4b8`）是 makeCoordinator 见证里的栈上临时量，不是字段写下。
4. **结论（事实）**：`onCommitPreparedPage` 的 (invoke, context) 闭包对，在 App 的 `__text` 里**没有任何一处「用静态偏移直接写入视图值」的构造点**。所有静态偏移 store 都是拷贝链上的复制点。因此该闭包对的唯一可能来源只剩两条路，本轮已把其中一条排除、另一条给出扫描入口（见 §5）：
   - （已排除）闭包捕获 `PageCurlReaderView` → 补证 17 §2.2 全量否定。
   - （未闭合）**动态字段偏移**（`metadata + 0x10 + 4*index`，index 25 → `metadata + 0x74`）路径，或**值从泛型/反射代码经 memcpy 注入**。

（以下各节给出扫描方法、地址、指令与判定依据；末两节为「本轮闭合」「本轮未证实及已查范围」。）

---

## 一、字段偏移复核（把 0x3a8 / 0x3b0 钉死在代码证据上）

补证 15/16 给的 `+0x3a8/+0x3b0` 在本轮由**运行时读取点**再次确认（`__text` 内唯一读这两字段的地方，`0x100425ee4` 函数内的 `0x100426494` 起）：

```asm
100426494: ldr  x8, [x22, #0x730]    ; x22 = PageCurlReaderView 类型元数据；0x100b7f730 动态槽 = 0x8
100426498: add  x8, x19, x8          ; x8 = Coordinator + 8 → 内嵌的那份 PageCurlReaderView 值
10042649c: ldr  x21, [x8, #0x3a8]    ; ★ invoke（函数指针）
1004264a0: cbz  x21, 0x1004264cc     ; nil 则走兜底分支（x25 指向的默认闭包）
1004264a4: ldr  x20, [x8, #0x3b0]    ; ★ context
1004264a8: mov  x0, x20
1004264ac: bl   0x100977048          ; swift_retain(context)
1004264b0: mov  x0, x28
1004264b4: mov  x1, x27
1004264b8: blr  x21                  ; ★ onCommitPreparedPage 调用（补证 15 结论）
1004264bc: mov  x0, x21
1004264c0: mov  x1, x20
1004264c4: bl   0x10009ce30          ; 闭包销毁/释放
```

同一组偏移在三个值见证函数里也是 `0x3a8`/`0x3b0`（§2），四条独立证据一致，字段偏移**无歧义**。

**类型描述符侧复核（本轮新做，非引用）**：`0x1009dc408` 是 `PageCurlReaderView` 的**类型上下文描述符**（不是元数据本体）：

| 字段 | 地址 | 值 | 解出 |
|---|---|---|---|
| Flags | `0x1009dc408` | `0x00000051` | kind = `0x11` = struct |
| Parent | `0x1009dc40c` | `0xffffae58` | `0x1009d7264`（模块 `txt_reader`） |
| Name | `0x1009dc410` | `0xfffb33c0` | `0x10098f7d0` = `"PageCurlReaderView"` |
| AccessFunction | `0x1009dc414` | `0xffa51218` | `0x10042d62c`（元数据访问器：`adrp x0,0x100b31000; add x0,x0,#0xc48; ret` → 返回 `0x100b310c48`） |
| Fields | `0x1009dc418` | `0x000ce05c` | `0x100aaa474`（field descriptor） |
| NumFields | `0x1009dc41c` | `0x1a` | **26 个字段**（index 0..25，index 25 = `onCommitPreparedPage`） |
| FieldOffsetVectorOffset | `0x1009dc420` | `0x2` | 以字为单位 → `metadata + 2*8 = metadata + 0x10`（与既有「动态槽公式 `metadata + 0x10 + 4*index`」吻合） |

→ index 25 的动态槽地址 = `metadata + 0x10 + 4*25` = **`metadata + 0x74`**。

---

## 二、`+0x3a8/+0x3b0` 的 store 全量扫描（方法 + 命中）

### 2.1 扫描方法（可复现）

1. 流式读 `/tmp/txtr/full.asm`（2,477,276 行），逐行 `^([0-9a-f]+):\s+(.*)$` 取 VA + 指令文本。
2. 过滤条件：指令助记符以 `st` 开头（`str/stp/strb/strh/stur/stlr/stxr/swp…`）**且**操作数含 `#0x3a8]` 或 `#0x3b0]`（即立即数偏移写）。
   - 依据：`0x3a8` 的 `#imm]` 形态在全文件共 147 处、`0x3b0` 共 261 处（`rg -o '0x3a8[^ ]{0,3}' | sort | uniq -c` 复核），其中 store 类 178 条。
3. 用 `rabin_syms.txt` 的 `FUNC` 符号（32,325 条，含 `func.XXXX` 匿名局部函数）建二分查找表，把每条命中归到所属函数。
4. 解析 `[base, #off]` 的基址寄存器，按函数聚合，找「同一函数 + 同一基址寄存器同时出现 0x3a8 与 0x3b0」的候选（27 个）。
5. 对每个候选再判：写入宽度（`x` 寄存器 = 8 字节 / `w` / `b` / `h` / `d` / `q`）、是否写入 `>= 0x3b8` 的偏移（越过本类型大小 ⇒ 不同结构体）、写入值是否来自 `adrp+add`（代码地址）或 `ldr [src+off]`（拷贝）。

### 2.2 `PageCurlReaderView` 相关的 3 个 store 函数（全部是值见证）

#### (1) `0x10042c248` = `initializeWithCopy`（`+0x3a8/+0x3b0` 写入点 `0x10042c6bc / 0x10042c6c0`）

函数头（`0x10042c248`）逐字段按位搬运，闭包字段走"保留 context"分支：

```asm
10042c6b0: ldr  x8, [sp, #0x28]      ; 前面 0x10042c620 `ldr x8,[x20,#0x3a8]; str x8,[sp,#0x28]` 存下的 src.invoke
10042c6b4: cbz  x8, 0x10042c6cc      ; src.invoke == nil → 走"整体拷贝 + 不 retain"
10042c6b8: ldr  x0, [x20, #0x3b0]    ; x0 = src.context
10042c6bc: str  x8, [x19, #0x3a8]    ; ★ dst.invoke = src.invoke
10042c6c0: str  x0, [x19, #0x3b0]    ; ★ dst.context = src.context
...
10042c6cc: add  x8, x19, #0x3a8      ; nil 分支：整 16 字节按位拷
10042c6d0: add  x9, x20, #0x3a8
10042c6d4: ... ldr q0, [x9] ; str q0, [x8]   （见 0x10042c6d4-0x10042c6d8）
```

**判定**：`x8`/`x0` 都来自 `ldr [x20, #imm]`（`x20` = 源值指针），**不是代码地址**。这是拷贝，不是构造。

#### (2) `0x10042c700` = `assignWithCopy`（写入点 `0x10042cf78/0x10042cf80`、`0x10042cf9c/0x10042cfa0`）

```asm
10042cf5c: add  x21, x19, #0x3a8
10042cf60: add  x22, x20, #0x3a8
10042cf64: ldr  x9, [x19, #0x3a8]    ; dst 旧 invoke
10042cf68: ldr  x8, [x20, #0x3a8]    ; src 新 invoke
10042cf6c: cbz  x9, 0x10042cf94
10042cf70: cbz  x8, 0x10042cfac
10042cf74: ldr  x0, [x20, #0x3b0]    ; src context
10042cf78: str  x8, [x19, #0x3a8]    ; ★
10042cf7c: ldr  x20, [x19, #0x3b0]   ; 旧 context 待释放
10042cf80: str  x0, [x19, #0x3b0]    ; ★
...
10042cf94: cbz  x8, 0x10042cfb4
10042cf98: ldr  x0, [x20, #0x3b0]
10042cf9c: str  x8, [x19, #0x3a8]    ; ★ 第二分支（dst 原为空）
10042cfa0: str  x0, [x19, #0x3b0]    ; ★
```

**判定**：同上，源是 `x20`。拷贝/赋值，不是构造。

#### (3) `0x10042cfdc` = `assignWithTake`（写入点 `0x10042d45c/0x10042d464`、`0x10042d478/0x10042d47c`）

```asm
10042d440: add  x21, x19, #0x3a8
10042d444: add  x22, x20, #0x3a8
10042d448: ldr  x9, [x19, #0x3a8]
10042d44c: ldr  x8, [x20, #0x3a8]
10042d450: cbz  x9, ...
10042d458: ldr  x9, [x20, #0x3b0]
10042d45c: str  x8, [x19, #0x3a8]    ; ★
10042d460: ldr  x0, [x19, #0x3b0]
10042d464: str  x9, [x19, #0x3b0]    ; ★
...
10042d474: ldr  x9, [x20, #0x3b0]
10042d478: str  x8, [x19, #0x3a8]    ; ★
10042d47c: str  x9, [x19, #0x3b0]    ; ★
```

**判定**：同上。这三处是**全 `__text` 里唯一**写 `+0x3a8/+0x3b0` 的 `PageCurlReaderView` 站点。

（附带：`0x10042c224/0x10042c22c` 是 `destroy`（`ldr x8,[x19,#0x3a8]; cbz; ldr x0,[x19,#0x3b0]; b swift_release`）；`0x10042c6cc`/`0x10042cfb4`/`0x10042d48c` 处的 `add xN, xBase, #0x3a8` + `ldr q0`/`str q0` 是 16 字节整体拷贝分支，同样只用于拷贝，**且它们不是 `#0x3a8]` 形态**，属于我扫描的补充覆盖，见 §3.3。）

---

## 三、27 个「双偏移同基址」候选的逐个排除

（判据：`0x3b8` = 类型大小，任何写到 `>= 0x3b8` 的函数必然不是 `PageCurlReaderView`。表中"超界"列 = 该函数对同一基址寄存器是否还写 `0x3b8` 及以上的偏移。）

| 函数 | 基址 | 写入点 | 写入形态 | 判定 |
|---|---|---|---|---|
| `0x1000083b0` | x19 | `0x1000097bc/97c0` | `str x8` + `strb w27` | 排除：宽度不符（`+0x3b0` 是 1 字节字段，非 8 字节 context） |
| `0x10001f17c` | x19 | 30 处 | 多为 `str x8,[x19,#0x3b0]`，并写 `#0x3b8` | 排除：超界 |
| `0x100080a60` | x22 | `0x100080ae4/af4` | `str x8` + `str x0` | 排除：同函数写 `#0x3b8`（`0x100080b10`），且 `x8` 来自 `ldr x8,[x8,#0x40]`（malloc 元数据），非代码地址 |
| `0x1001b46b4` | x19 | `0x1001b4a90/ab0` | `str x8` + `str x9` | 排除：同函数写 `#0x3b8`、`#0x3d8`、`#0x3c0`；是别的结构体 |
| `0x1001ccd34` | sp | `0x1001cd434/438` | `str d11` + `str d10` | 排除：浮点，非指针 |
| `0x1001e32b0` | sp | `0x1001e3594/598` | `str x16`/`str x17`（sp 基址），紧接 `0x1001e359c str x15,[sp,#0x3b8]`、`0x1001e35a4 strh w8,[sp,#0x3c0]` | 排除：栈上其它结构体，写超界到 0x3b8/0x3c0；同区还有 `str d0/d1`、`strb` 混排（一个 packed 结构体的赋值） |
| `0x1002524b4` | x19 | `0x100253034/3038` | `str x23` + `strb w20` | 排除：宽度不符，且写 `#0x3b8` |
| `0x10038ae30` | x19 | `0x10038b9e0/ba14` + `stp q` | 有 `stp q0,q1,[x19,#0x3b0]`（16 字节） | 排除：`+0x3b0` 写入 16 字节 ⇒ 越过 0x3b8 |
| `0x1003a5d00` | x19 | `0x1003a67a0/7a4` | `str x8`,`str x22` 相邻 | 排除：紧接 `0x1003a67a8 str x23,[x19,#0x3b8]` 超界；且 `x8` 来自 `ldur x8,[x27,#0x2e]` |
| `0x1003a949c` | x19 | `0x1003a962c/630` | `str d4` + `str d0` | 排除：浮点 |
| `0x1003c3ebc` | x26 | `0x1003c4288/428c` | `str x9` + `str d0` | 排除：混合宽度 |
| `0x1003cc6a8` | x19 | `0x1003ccb20/b28` | `str x20` + `str x8`（x8 = `0x4008000000000000` 双精度 3.0） | 排除：写的是 double 常量，且写 `#0x3b8` |
| `0x1003e2f24` | sp | `0x1003e3248/324c` | `str x21`/`str x20`（sp） | 排除：同一段 `0x1003e3210-0x1003e3244` 用**同一个 x20** 连续填满 `[sp,#0x338..0x3a0]` 共 20 个槽（明显的等值填充/占位数组），随后 `0x1003e3250 adrp x1, <字符串>; mov w0,#0x13f` = 断言/日志路径，不是闭包对 |
| **`0x10042c248`** | x19 | `0x10042c6bc/6c0` | `str x8` + `str x0`（均 `ldr [x20,…]`） | **命中：值见证 `initializeWithCopy`，拷贝** |
| **`0x10042c700`** | x19 | `0x10042cf78/80`、`cf9c/a0` | 同上 | **命中：`assignWithCopy`，拷贝** |
| **`0x10042cfdc`** | x19 | `0x10042d45c/464`、`d478/47c` | 同上 | **命中：`assignWithTake`，拷贝** |
| `0x1004d8454` | x22 | `0x1004d8c38/c50` | `str x27` + `str x0` | 排除：写 `#0x3c8/#0x3d0/#0x3c0` 超界；字符串常量 `"litter"`/`"reter"` 同区（String 拼接） |
| `0x1004fb144` | x19 | `0x1004fc0c8/cc`、`0x1004fc3a0/3a4` | `str x20`+`str xzr` | 排除：紧跟 `strb w12,[x19,#0x3b8]`、`#0x3c0` 等超界（是一个大 struct） |
| `0x10051f620` | x22 | `0x10051f6dc/6e8` | `str x0`+`str x0`（寄存器连续 malloc 循环） | 排除：`and x0,x20,#~0xf; bl 0x1009770c0` 的分配循环，写 `#0x3b8/#0x3c0` |
| `0x100579a14` | sp | `0x100579b2c/b30` | sp 基址，紧接 `0x100579b34 str x23,[sp,#0x3b8]`、`0x100579b38/3c`→`#0x3c0/#0x3c8` | 排除：写超界，是栈上大结构体/数组拷贝（随后 `add x0,sp,#0x350; add x1,sp,#0x310; bl 0x100468290`） |
| `0x1008414b8` | x19 | `0x100841c64/c6c` | `str x0` + `str x8` | 排除：同函数 `0x100841c74 str x23,[x19,#0x3b8]` 超界 |
| `0x1008aa5d8` | x22 | `0x1008aa5e0/5e4` | `str x2`(3b0) 先、`str x1`(3a8) 后，且 `str x3,[x22,#0x3b8]` | 排除：超界 + 逆序 |
| `0x1008b23f0` | x22 | `0x1008b241c/2420` | `str x20`(3b0)、`str x4`(3a8)、`str x0,[x22,#0x3b8]` | 排除：超界 |
| `0x1008dd2f4` | x22 | `0x1008dd4f4/500` | `str x28` + `str x8` | 排除：`0x1008dd34c ldr x21,[x22,#0x3b8]` 超界 |
| `0x1008f1950` | x19 | `0x1008f1e3c/e4c` | `str x23` + `str x8` | 排除：`0x1008f1e50 str x0,[x19,#0x3b8]` 超界 |
| `0x1008f90f4` | x19 | `0x1008faf7c/faf88` | `str x20` + `str x22`，另有 `str q0,[x19,#0x3b0]` | 排除：16 字节写 `+0x3b0` 超界 |
| `0x1008fc4c4` | x22 | `0x1008fc4dc/4e0` | `str x1`(3b0) 先、`str x0`(3a8) 后、`str x20,[x22,#0x3b8]` | 排除：超界 |

**只有 3 个真命中，全部是值见证拷贝函数。**

---

## 四、`0x3b8` 整块 memcpy 的 6 个点（逐个定性）

| 地址 | 所属函数 | 形态 | 性质 |
|---|---|---|---|
| `0x100421780` | `0x10042135c` | `add x0,x19,#0x4b8; mov x1,x24; mov w2,#0x3b8; bl memcpy` | **复制**：`x24 = x21 + [0x100b7f730]`（=`context+8`，即闭包上下文里那份 `PageCurlReaderView`，见 `0x100421560-0x100421568`），目标 `x19+0x4b8`（Coordinator 对象内嵌块）。**源是已存在的值** |
| `0x100422cf8` | `0x1004229a0` Coordinator.init | `add x0,x19,x8; mov x1,x20; mov w2,#0x3b8; bl memcpy` | 复制（补证 16）：入参 `x20` → `Coordinator+8` |
| `0x100429edc` | `0x100429eac` | `add x0,sp,#8; add x1,x19,[0x100b7f730]; mov w2,#0x3b8; bl memcpy` | 复制：Coordinator 内嵌块 → 栈临时（随后 `0x100429ee8 bl 0x100434b74`） |
| `0x10042a3ac` | `0x10042a38c`（makeUIViewController 见证） | `memcpy(sp+0x3b8 ← x20, 0x3b8)` | 复制（补证 16 §2.3） |
| `0x10042a3f8` | `0x10042a3d4`（updateUIViewController 见证） | 同上 | 复制 |
| `0x10042a494` | `0x10042a474`（makeCoordinator 见证） | 同上 | 复制 |

**结论**：6 处都是「已有值的搬运」，源都是 `x20`/`x24` 这类指针；没有一处是从 `__DATA` 常量模板或零初始化"凭空产生" `PageCurlReaderView`（判断依据：全部是 `bl memcpy` 而参数源寄存器都不是 `adrp+add` 的常量地址）。

---

## 五、构造点为何"找不到"：已排除的路径 + 仍存活的两条路

### 5.1 已排除（本轮新增）

1. **无静态偏移构造 store**：§2/§3 全量扫描证明 `__text` 内不存在 `str/stp #0x3a8]` 写代码地址的站点。唯一写入点全在值见证里，且源都是 `ldr [x20+off]`。
2. **无 `stp x?, x?, [xBase, #0x3a8]`**：全文件 `stp` 命中里只有 `stp q*`（16 字节）落在 `+0x3b0`（会越界到 0x3c0），没有 `stp x` 落在 `+0x3a8`。
3. **无 `str q?, [xBase, #0x3a8]`**：16 字节整写 0x3a8/0x3b0 的形态在 `__text` 里 0 条（`rg '#0x3a8\]'` 的 147 条逐条核对，`str q` 无）。
4. **metadata 访问器 `0x10042d62c` 无调用者**：`rg '0x10042d62c' full.asm` **0 命中**（全文件唯一一处是描述符 `0x1009dc414` 里的相对指针本体，不在代码里）。⇒ 代码从不通过该访问器取 `PageCurlReaderView` 元数据，因此"用 `metadata+0x74` 动态槽"的构造路径在 app 代码里也不存在调用点。
5. **符号与数据引用**：对 `0x1009dc408` 的引用补证 17 已全量列举（4 条，均在 `__const`/`__swift5_types`，无 `__text`）。

### 5.2 仍存活、本轮未闭合的两条路（下一轮入口）

1. **值由 SwiftUI 框架侧产生**：`PageCurlReaderView` 的字段里 `onCommitPreparedPage` 可能是 **由父视图通过泛型 SwiftUI API（`UIViewControllerRepresentable` 的 harness 在 SwiftUI 内）以"不透明字节搬运"方式传递**，App 侧只出现 `memcpy`/值见证调用（正是 §4 看到的 6 个点）。若如此，App 的 `__text` 里就**根本不会有**构造 store，闭包对是在闭包表达式所在的那个函数里以**寄存器/栈**形式产出后直接被 `initializeWithCopy` 消费。
   - 下一轮入口：找 `0x10042d80c`（`initializeWithCopy` 包装器）的 5 个调用者 `0x10041e06c`、`0x10041e448`、`0x10042178c`、`0x100422d3c`、`0x10042a4b4`，逐个看被拷贝的"源值"从哪来（是否来自闭包表达式的寄存器对）。
2. **动态槽路径**（`metadata + 0x74`）：本轮只做了粗筛（同一函数内 0x64..0x74 三个以上偏移的 load 有 334 个候选，噪音极大），**未逐一验证**。

---

## 六、补充扫描（本轮追加，用于把"构造点不存在"这个否定结论收紧）

### 6.1 「`adrp+add` 算代码地址 → 6 条指令内 `str` 到偏移 ≥ 0x2f0」全二进制扫描

脚本 `/tmp/txtr/scan_codeptr.py`（流式读 full.asm，匹配 `adrp xN, PAGE` + `add xN, xN, #IMM` 且结果落在 `__text` 区间 `0x100004000..0x100971bf4`，再向后 6 条内找 `str xN, [xM, #off]` 且 `off >= 0x2f0`）。

- 命中 **32 条**，**全部**集中在 `0x10003c564 / 0x100044534 / 0x1000e4bc0 / 0x1002d43c0 / 0x1003598d0 / 0x10036c4a0 / 0x100381d64 / 0x10038ae30 / 0x1003a9418` 这几个函数（vtable 式初始化 / 区块常量表），**无一在 `0x10042xxx`（PageCurl）区域**。
- 32 条里落在 `#0x3b0` 的只有 1 条：`0x10038b9e0 str x8, [x19,#0x3b0]`（函数 `0x10038ae30`）——该函数同段还有 `stp q0,q1,[x19,#0x3b0]`（16 字节写），已按超界排除（§3）。
- **结论**：`PageCurlReaderView` 区域里**不存在**"先 `adrp+add` 取闭包函数地址，再 `str` 到结构体大偏移"的形态。⇒ 没有任何一处把**代码地址**写入 `+0x3a8`。

### 6.2 `updateUIViewController` 实际实现 `0x10041df34`：`PageCurlReaderView` 是**入参**，不是本地构造

`0x10041df34`（被见证 `0x10042a3d4` 调用）里两处 `0x3b8` 拷贝，源都是入参寄存器 `x22`：

```asm
10041e038: ldr  x20, [sp, #0x5c8]     ; Coordinator
10041e03c: adrp x8, 0x100b7f000
10041e040: ldr  x25, [x8, #0x730]     ; = 0x8（Coordinator 内嵌 PageCurlReaderView 偏移）
10041e044: add  x0, sp, #0x5f8
10041e048: add  x1, x20, x25
10041e04c: mov  w2, #0x3b8
10041e050: bl   memcpy                ; 栈临时 ← Coordinator+8
10041e054: add  x0, x20, x25
10041e058: mov  x1, x22               ; ★ x22 = 入参（PageCurlReaderView*）
10041e05c: mov  w2, #0x3b8
10041e060: bl   memcpy                ; Coordinator+8 ← 入参值
10041e064: add  x1, sp, #0x58
10041e068: mov  x0, x22
10041e06c: bl   0x10042d80c           ; initializeWithCopy(dst = sp+0x58, src = x22)
```

同函数 `0x10041e440-0x10041e448` 又一次 `initializeWithCopy(dst = sp+0x58, src = x22)`。**`PageCurlReaderView` 值在该函数里始终是外来值**，函数自身只做搬运 —— 与 §2/§3 的否定结论自洽。

---

## 本轮闭合

1. **字段偏移复核闭合**：`+0x3a8`（invoke）/ `+0x3b0`（context）由运行时读取点 `0x10042649c/0x1004264a4` 与三个值见证写入点交叉确认；`PageCurlReaderView` 上下文描述符 `0x1009dc408` 的 26 个字段、FieldOffsetVectorOffset=2（→ metadata+0x10）、字段描述符 `0x100aaa474` 全部解码（§1）。
2. **store 站点全量枚举闭合**：`__text` 内 `str/stp/strb/strh/…` 写 `#0x3a8]`/`#0x3b0]` 共 **178 条、85 个函数**；双偏移同基址候选 **27 个**，逐个排除表见 §3；**真命中只有 3 个：`0x10042c248`(initializeWithCopy)、`0x10042c700`(assignWithCopy)、`0x10042cfdc`(assignWithTake)**，写入点分别为 `0x10042c6bc/6c0`、`0x10042cf78/80` 与 `0x10042cf9c/cfa0`、`0x10042d45c/464` 与 `0x10042d478/47c`；三者写入值都是 `ldr [x20, off]`（源值拷贝），**没有一个是代码地址**，**没有一个是 nil 写入**。
3. **`0x3b8` 整块 memcpy 全量枚举闭合**：6 处（§4），全部是复制，无一处从常量/模板产生。
4. **否定结论闭合**：`__text` 内**不存在**以静态偏移把 `(invoke, context)` 写入 `PageCurlReaderView` 的"视图值构造点"；`0x10042d62c`（元数据访问器）在代码里 0 调用者，因此动态槽构造路径在 app 代码侧也无调用点。
5. **「代码地址写入大偏移」形态扫描闭合（§6.1）**：`adrp+add` 产生 `__text` 代码地址后 6 条指令内 `str` 到 offset ≥ `0x2f0` 的站点全二进制仅 32 条，全部落在 vtable/常量表式初始化函数（`0x10003c564`、`0x100044534`、`0x1000e4bc0`、`0x1002d43c0`、`0x1003598d0`、`0x10036c4a0`、`0x100381d64`、`0x10038ae30`、`0x1003a9418`），**无一在 `0x10042xxx` PageCurl 区域**；其中落在 `#0x3b0` 的唯一条 `0x10038b9e0` 所在函数同段有 `stp q0,q1,[x19,#0x3b0]`（16 字节），已按超界排除。
6. **`updateUIViewController` 实现 `0x10041df34` 的取值来源闭合（§6.2）**：该函数两处 `initializeWithCopy`（`0x10041e06c`、`0x10041e448`）的**源都是入参 `x22`**，函数自身只搬运 —— 又一个"App 侧不构造、只转发"的实证点。

## 本轮未证实及已查范围

1. **「`onCommitPreparedPage` 闭包对最初在何处产生」仍未定位（本轮最重要未证实项）**。
   - 已查：`__text` 全量 `#0x3a8]`/`#0x3b0]` store（178 条 / 85 函数）；27 个双偏移候选逐条排除；6 个 `mov w2,#0x3b8` + `bl memcpy` 点全部定性为复制；`__text` 内 `#0x3a8`（非括号）119 条、逐条看后继指令（无 `add x?,x?,#0x3a8` 之后紧跟 `str` 的构造形态，除三处值见证的 16 字节整拷分支 `0x10042c6cc/0x10042cfb4/0x10042d48c`）；`0x10042d62c` 元数据访问器 0 引用。
   - 未查（本轮已补一半）：5 个 `0x10042d80c` 调用者里，`0x10041e06c`/`0x10041e448` 已查（§6.2，源 = 入参 `x22`）；`0x10042178c`（源 = `context+8`，§4）、`0x100422d3c`（Coordinator.init 内部）、`0x10042a4b4`（makeCoordinator 见证）也已看过，**5 个点的源全部是"已存在的值"，没有一个是本地新建**。
   - 仍未定位：**父视图 `body` 侧**（即把 `PageCurlReaderView(...)` 这个值第一次造出来的那个函数）——本轮没能定位它，因为静态偏移扫描 0 命中。
2. **动态字段偏移（`metadata + 0x10 + 4*25 = metadata+0x74`）路径**：仅做了粗筛脚本（`/tmp/txtr/scan_dyn.py`，命中 334 个"同基址 0x64..0x74 三连 load"的泛型候选），**未逐一验证是否与 `PageCurlReaderView` 相关**。已确认可用判据：该路径要求代码先拿到元数据指针（`0x100b310c48` 或 `0x100b181b8`/`0x100b31c50` 两个 chained fixup 槽），本轮未在代码里找到这样的取址序列。
3. **字段名字符串**：`0x100aaa474` 的 field descriptor 记录解析存在 4 字节对齐歧义（记录头疑似 0x14 字节而非 Swift ABI 标准的 0x10），**字段名未读出**（属工具性问题，不影响本轮偏移结论；记录于此以备下一轮修正解析器）。
4. **`0x10042a474` 见证的 `x20`（SwiftUI 侧的 closure context）如何被写入**：属 SwiftUI 框架行为，app 二进制内无对应 store，本轮确认「app 侧无此写入」，但 SwiftUI 侧的写入机制**不在样本内，无法验证**。
5. **`onCommitPreparedPage` 是否可能始终为 nil**：本轮确认 `__text` 内没有对 `+0x3a8/+0x3b0` 的 `xzr` 写入（0 条 `str xzr,[x,*#0x3a8/#0x3b0*]` 落在 PageCurl 类型上），但也不能由此推出它非 nil —— 需下一轮通过 `0x10042d80c` 调用者的源值确认。**未证实**。
