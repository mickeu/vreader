# TXT 分页补证 17：两枚 async 记录的真实类型判定（0x100987c28 / 0x100984f20）

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）。
**本轮口径**：直接读二进制 + `full.asm` 检索 + `adrp_index.txt` + `stubmap.json` + `r171_fixups.pkl`；不用 r2 批量命令。
**收口目标**：补证 16 §六 未证实 1（`0x10020dd28` 源级 API）、未证实 3（`0x100984f20` 类型）、未证实 4（闭包盒类型 0x100b29098/29070）—— 本轮动作范围限定为「`0x100987c28` 与 `0x100984f20` 两枚记录的真实类型」。
**收口状态**：未证实 3 **已闭合**（§二，`0x100984f20` = mangled 名 holder → `[BookTextSearchResult]`，既不是 type metadata 也不是 conformance descriptor）；未证实 1 **部分推进**（x2 定名 `futureResultType`，源级 API 名仍待证）；未证实 4 **未动**；另把补证 16 §四-5 / §八-3 的「`0x100987c28` 无消费者」**推翻**（§1.4）。

## 结论先行

1. **`0x100987c28` 是 AsyncFunctionPointer 记录（证实）**：`{int32 rel32 → 0x1002b8738; uint32 ExpectedContextSize = 0x110}`。目标 `0x1002b8738` 首指令 `0xb24403bd` = `orr x29, x29, #0x1000000000000000`（swiftasync 入口标记），是 `r176_fstarts.json` 里的函数起点（`0x1002b8738..0x1002b87d4`，0x9c B），且登记在 `__swift_as_entry` 表 `0x100ac7cb8`。记录本体被 `0x1002c2e38` 号 thunk 读取 aux 字（`0x1002c2e94 ldr w0, [x8, #0xc2c]` → `swift_task_alloc(0x110)`），再 `0x1002c2ee4 b 0x1002b8738` 尾跳。
2. **`0x100984f20` 不是 type metadata，也不是 conformance descriptor**：它是 **8 字节「mangled 名 holder」** `{int32 rel32 → 0x100a6d34c; uint32 length = 9}`，被 `0x1000260c8` 读成「(名字指针, 名字长度)」后喂给 `swift_getTypeByMangledNameInContext2`；`0x100a6d34c` 处的 9 字节是 **typeref 编码的 mangled 类型名**，解出来是 **`Swift.Array<BookTextSearchResult>`**（`BookTextSearchResult` 描述符 `0x1009d9214`，8 字段）。所以它的**语义是「[BookTextSearchResult] 的元数据懒缓存加载器」**，返回值（`Array<BookTextSearchResult>` 元数据）在 `0x10020deec / 0x10020df78` 作为 `swift_task_create` 的**第 3 实参 `futureResultType`** 传入。
3. **由此产生一处对补证 16 的重要提示（待验证，非本轮结论）**：`0x10020dd28` 这个 Task 创建站点的 **结果类型是 `[BookTextSearchResult]`**（TXT 全文搜索结果数组），不是分页句柄。⇒ 补证 15/16 把这条链读作「分页子 Task」可能需要复核（下文 §六）。

---

## 一、`0x100987c28` = AsyncFunctionPointer 记录（判定：证实）

### 1.1 记录本体与所在节

`0x100987c28` 在 `__TEXT,__const`（`0x100979200` 起、size `0x2f503`），节内偏移 `0xc28`。

```text
0x100987c28: 10 0b 93 ff 10 01 00 00
0x100987c30: 08 b2 93 ff 20 00 00 00     <-- 下一枚记录（本记录的唯一消费者，见 1.4）
```

| 字 | 原值 | 解读 |
|---|---|---|
| w0 | `0xff930b10` = **−7,140,592**（`−0x6cf4f0`） | `0x100987c28 − 0x6cf4f0 = 0x1002b8738` |
| w1 | `0x00000110` = **272** | `ExpectedContextSize`（async 上下文帧大小；8 的倍数） |

### 1.2 目标 `0x1002b8738` 是 async 函数入口（四条独立证据）

1. **首指令 = swiftasync 标记**。文件字节 `bd 03 44 b2` → 字 `0xb24403bd`：
   `sf=1, opc=01(ORR imm), bits28-23=100100, N=1, immr=4, imms=0, Rn=29, Rd=29`
   → 逻辑立即数 = `ror(1, 4)`（64 位元素） = `0x1000000000000000` → **`orr x29, x29, #0x1000000000000000`**。
   这与 `full.asm` 第 709077 行逐字一致：`1002b8738: orr x29, x29, #0x1000000000000000`。
2. **是 r176 函数起点**：`r176_fstarts.json` 含 `0x1002b8738`，前一条 = `0x1002b87d4`（本函数 size 0x9c）。
3. **标准 async 序言**（`full.asm`）：
   ```asm
   1002b8738:  orr  x29, x29, #0x1000000000000000
   1002b873c:  sub  sp, sp, #0x30
   1002b8740:  stp  x21, x19, [sp]
   1002b8744:  stp  x29, x30, [sp, #0x20]
   1002b8748:  str  x22, [sp, #0x18]
   1002b874c:  add  x29, sp, #0x20
   ```
   （字：`0xd100c3ff` / `0xa900cff5` / `0xa9027bfd` / `0xf9000ff6` / `0x910083fd`）
4. **登记在 `__swift_as_entry` 表**。`__TEXT,__swift_as_entry`（`0x100ac7a90`，size `0xc10` = 772 条 4 字节自相对偏移）逐条解码，命中：
   - 表项 `0x100ac7cb8`，值 `−8451456` → **`0x1002b8738`**（本目标）
   - 表项 `0x100ac7cbc`，值 `−8449224` → `0x1002b8ff4`（补证 15/16 记过的另一枚）
   `__swift_as_ret`（`0x100ac86a0`，size `0xe78` = 926 条）里没有 `0x1002b8738`（该函数不是「被 await 的异步返回点」，是入口）。

### 1.3 谁「引用」`0x100987c28` / `0x1002b8738`

| 扫描口径 | 命中数 | 命中点 |
|---|---|---|
| `adrp+add` 折叠到 `0x100987c28`（`adrp_index.txt` 全 83,339 条 add；另本轮独立复扫） | **0** | — |
| `adrp+ldr` 折叠到 `0x100987c28`/`0x100987c2c`（`adrp_index.txt` ldr/ldr0） | 0（见 1.4 的唯一读取） | — |
| 4 字节相对指针全文件扫（`P + int32(P) == target`，逐字节） | **1** | `0x100987c28` 自身（即记录是被谁读的不在表内） |
| 指向 `0x1002b8738` 的 4 字节自相对指针 | **4** | `0x100987c28`（本记录）、`0x100ac7cb8`（`__swift_as_entry` 表项）、`0x100aef29c`（`__eh_frame` FDE `pc_begin`）、`0x1000a84ca`（正文里的字面量，待验证：见 §五-2） |
| `full.asm` 里指向 `0x1002b8738` 的 `b/bl` | **1** | `0x1002c2ee4: b 0x1002b8738` |
| `full.asm` 文本里出现 `100987c28` | **0** | — |

### 1.4 真正的消费者：thunk `0x1002c2e38`（读 aux 字 → `swift_task_alloc(0x110)` → `b 0x1002b8738`）

`0x1002c2e38` 是 r176 函数起点（`0x1002c2e38..0x1002c2ee8`，0xb0 B），首指令同样是 `orr x29, x29, #0x1000000000000000`（async 入口）。全文（关键段）：

```asm
1002c2e38:  orr  x29, x29, #0x1000000000000000
1002c2e5c:  mov  x0, #0x0
1002c2e60:  bl   0x1002acb1c            ; 取捕获类型元数据（x0 = 0）
1002c2e64:  ldur x8, [x0, #-0x8]        ; 类型上下文描述符
1002c2e68:  ldrb w9, [x8, #0x50]        ; flags
1002c2e6c..1002c2e80                     ; 由 flags / VWT size 算捕获槽偏移
1002c2e84:  ldp  x21, x23, [x20, #0x10] ; 从 async 上下文 x20 取两个捕获字
1002c2e88:  add  x8, x20, x8
1002c2e8c:  ldp  x24, x25, [x8]         ; 再取两个捕获字
1002c2e90:  adrp x8, 0x100987000
1002c2e94:  ldr  w0, [x8, #0xc2c]       ; ★ 读本记录的 aux 字 = 0x110（ExpectedContextSize）
1002c2e98:  bl   0x1009770c0            ; swift_task_alloc(0x110)
1002c2e9c:  mov  x8, x0
1002c2ea0:  str  x0, [x22, #0x10]       ; 挂到父帧 +0x10
1002c2ea4:  adrp x9, 0x1000c6000
1002c2ea8:  add  x9, x9, #0x3ac         ; 0x1000c63ac（同族共享 resume thunk）
1002c2eac:  stp  x22, x9, [x0]
1002c2eb0:  add  x3, x20, x26           ; 第 3 实参
1002c2eb4:  mov  x0, x19
1002c2eb8:  mov  x22, x8
1002c2ebc:  mov  x1, x21
1002c2ec0:  mov  x2, x23
1002c2ec4:  mov  x4, x24
1002c2ec8:  mov  x5, x25
1002c2edc:  and  x29, x29, #0xefffffffffffffff
1002c2ee0:  add  sp, sp, #0x50
1002c2ee4:  b    0x1002b8738           ; ★ 尾跳到本记录指向的 async 入口
```

**中文解释**：`0x1002c2e38` 是「**async 捕获展开 thunk + 按记录分配子帧**」这一个家族（与补证 16 §3.3 的 `0x1002c30a8` 完全同构，差异只在取哪个记录的 size、尾跳到哪个入口）。它读的正是 `0x100987c28` 的**第二个字**（`+0x4`）作为 `swift_task_alloc` 的尺寸 —— 这就是 ASYNC 记录 aux 字为 `ExpectedContextSize` 的直接证据（补证 16 §1.2 的推断口径在此得到第二条独立样本）。

**同族对照（同一 8 字节步进的记录表）**：

| 记录地址 | 字节 | rel32 → 目标 | aux | 目标性质 |
|---|---|---|---:|---|
| `0x100987c28` ★ | `10 0b 93 ff 10 01 00 00` | `0x1002b8738` | **0x110** | r176 函数起点，async 入口（`__swift_as_entry` 0x100ac7cb8） |
| `0x100987c30` | `08 b2 93 ff 20 00 00 00` | `0x1002c2e38` | **0x20** | r176 函数起点，async thunk（= §1.4 的消费者） |
| `0x100987c38` | `98 1c 0a 00 10 00 00 00` | `0x100a298d0`（`+0xa1c98`） | 0x10 | 不是可选区（`__swift5_*` 数据），本表里混排其它种类记录 |
| `0x100987c48` | `ac 13 93 ff 40 00 00 00` | `0x1002b8ff4` | **0x40** | 补证 15/16 已记；`__swift_as_entry` 0x100ac7cbc |
| `0x100987c50` | `58 b4 93 ff 20 00 00 00` | `0x1002c30a8` | **0x20** | 补证 15/16 已记（thunk） |
| `0x100987c60` | `1c 14 93 ff 30 00 00 00` | `0x1002b99e4`? | **0x30** | 由 `0x1002b8b38`/`0x1002b8ca0` 等站点引用（`adrp_index`） |

（上表后三行本轮仅用于「同族成立」的对照，未逐个展开。）

### 1.5 结论

`0x100987c28` = **AsyncFunctionPointer 记录**（`{int32 OffsetToAsyncFunction; uint32 ExpectedContextSize}`），指向 `0x1002b8738`，期望上下文 0x110。
它与补证 16 §1 判定的 `0x100984f28`（→`0x10024d0d0`, 0x20）**同一类型**，只是落在另一枚 async 函数上。
「无消费者」的旧观察（补证 16 §四-5、§八-3）**已被推翻**：它的 aux 字被 `0x1002c2e94` 读走，用于 `swift_task_alloc(0x110)`。

---

## 二、`0x100984f20` = mangled 名 holder（`[BookTextSearchResult]`），不是 type metadata / conformance descriptor

### 2.1 记录本体与所在节

```text
0x100984f20: 2c 84 0e 00 09 00 00 00     ; {rel32 = +0xe842c = 951340 → 0x100a6d34c; len = 9}
```

`0x100984f20` 在 `__TEXT,__const`（节内偏移 0xc20）；目标 `0x100a6d34c` 在 **`__TEXT,__swift5_typeref`**（`0x1009ea3e0`，size `0xa8450`；节内偏移 `0x82f6c`），不是 `__const`、不是 `__swift5_proto`、不是 `__swift5_types`。

### 2.2 消费者 `0x1000260c8` 逐指令还原（决定记录语义的关键）

```asm
1000260c8:  stp  x20, x19, [sp, #-0x20]!
1000260cc:  stp  x29, x30, [sp, #0x10]
1000260d0:  add  x29, sp, #0x10
1000260d4:  mov  x19, x0                ; x0 = 元数据缓存槽（8 字节全局变量）
1000260d8:  ldr  x0, [x0]               ; 已缓存？
1000260dc:  cbnz x0, 0x100026100        ; 有 → 直接返回缓存值
1000260e0:  ldr  x9, [x1]               ; ★ 读 8 字节 holder 整个字
1000260e4:  asr  x8, x9, #32            ; ★ 高 32 位 = 名字长度
1000260e8:  add  x0, x1, w9, sxtw       ; ★ x0 = holder + (int32 低 32 位) = mangled 名指针
1000260ec:  mov  x1, x8                 ; 第 2 实参 = 长度
1000260f0:  mov  x2, #0x0               ; 第 3 实参 = 类型上下文 = NULL
1000260f4:  mov  x3, #0x0               ; 第 4 实参 = 泛型参数 = NULL
1000260f8:  bl   0x100976f40            ; stubmap = swift_getTypeByMangledNameInContext2
1000260fc:  str  x0, [x19]              ; 写回缓存槽
100026100:  ldp  x29, x30, [sp, #0x10]
100026104:  ldp  x20, x19, [sp], #0x20
100026108:  ret
```

**中文解释**：`0x1000260c8(cacheSlot, holder)` = 「把 8 字节 holder 拆成 `(mangledNamePtr, mangledNameLength)`，调用 `swift_getTypeByMangledNameInContext2`，结果写进 8 字节全局缓存槽」。所以 **holder 的第二个字是「名字长度」，不是泛型参数数、不是 flags、不是 conformance kind**（`asr x9,#32` + `mov x1,x8` 直接证明）。

`0x100976f40` 的 stub 名：`stubmap.json` = `swift_getTypeByMangledNameInContext2`；相邻 `0x100976f58` = `swift_getTypeByMangledNameInContextInMetadataState2`（被 `0x10002610c` 的兄弟函数用，`w0=0xff` = metadata state 完整态）。

### 2.3 9 字节 mangled 名解出来是 `Array<BookTextSearchResult>`

`0x100a6d34c` 起 9 字节（= holder 报的长度 9）：`53 61 79 02 c0 ae 0a 00 47` = `'S' 'a' 'y' 0x02 <rel32> 'G'`。

| 字节 | 含义 |
|---|---|
| `S` (`0x53`) | mangling 模块前缀：Swift 标准库 |
| `a` (`0x61`) | `Swift.Array` |
| `y` (`0x79`) | 泛型实参表开始 |
| `0x02`（typeref 语境 = symbolic reference）+ rel32 `0x000aaec0`（字段自身地址 `0x100a6d350` 为基准） | `0x100a6d350 + 0xaaec0 = 0x100b18210` |
| `G` (`0x47`) | 泛型实参表结束（GenericArgs end） |

`0x100b18210` 在 `__DATA_CONST,__got`（`0x100b18000`，size `0x6460`）；`r171_got.py` 解 chained fixup：`('rebase', 0x1009d9214)` → 指向 **`0x1009d9214`**（`__TEXT,__constg_swiftt`，Swift 类型描述符区）。

描述符 `0x1009d9214`（**StructDescriptor，kind = 17**，8 字段）：

| 字段 | 值 | 解读 |
|---|---|---|
| `+0x00 flags` | `0x00010051` | kind = `0x11` = **17（Struct）**，bit6 置位（IsUnique/generic 位按本 SDK） |
| `+0x04 parent rel` | `0xffffe04c` | `0x1009d9218 − 0x1fb4 = 0x1009d7264`（父上下文） |
| `+0x08 name rel` | `0xfffa9574` | `0x1009d921c − 0x56a8c = 0x100982790` → ASCII **`BookTextSearchResult`** |
| `+0x0c accessFunction rel` | `0xff8012c4` | `0x1009d9220 − 0x7fed3c = 0x1001d64e4`（元数据访问器） |
| `+0x10 fields rel` | `0x000ccaa4` | `0x1009d9224 + 0xccaa4 = 0x100aa5cc8`（`__swift5_fieldmd`） |
| `+0x14 numFields` | `8` | — |
| `+0x18 fieldOffsetVectorOffset` | `2` | 偏移向量在 `metadata+0x10` |

`FieldDescriptor 0x100aa5cc8`（头 `30 ee f6 ff | 00 00 00 00 | kind=0 | recSize=0x0c | numFields=8`）8 个字段全部解出：

| # | flags | 类型串 | 字段名 |
|---|---|---:|---|
| 0 | 0 | `\x02Sel...`（`0x1009eaae4`，UUID 记录） | `id` |
| 1 | 0 | 同上 | `bookId` |
| 2 | 0 | `Si` | `matchOffset` |
| 3 | 0 | `Si` | `matchLength` |
| 4 | 0 | `SS` | `chapterTitle` |
| 5 | 0 | `SS` | `snippet` |
| 6 | 0 | `Si` | `highlightLocation` |
| 7 | 0 | `Si` | `highlightLength` |

⇒ mangled 名 = **`Swift.Array<BookTextSearchResult>` = `[BookTextSearchResult]`**。

### 2.4 两个调用点：传入实参与用途（`futureResultType`）

`full.asm` 里 `0x100984f20` 被 `adrp+add` 物化的站点共 8 处（`adrp_index.txt`）：`0x10020deac`、`0x10020df40`、`0x1002b78a4`、`0x1002b8b1c`、`0x1002b8ca0`、`0x1002b90b0`、`0x1002c31d0`、`0x100364cd8`。本轮逐条看其中两处（都在函数 `0x10020dd28` 内，是本记录的两个分支）：

```asm
; 分支 A（任务名非空）
10020dea0:  adrp x0, 0x10076000
10020dea4:  add  x0, x0, #0x60          ; x0 = 0x100b76060  ← 元数据缓存槽（__DATA）
10020dea8:  adrp x1, 0x100984000
10020deac:  add  x1, x1, #0xf20         ; x1 = 0x100984f20  ← 本 holder
10020deb0:  bl   0x1000260c8            ; → Array<BookTextSearchResult> 元数据
10020deb4:  mov  x2, x0                 ; ★ 成为 swift_task_create 的第 3 实参
10020deb8..10020ded4                     ; 组 TaskOptionRecord 栈块 {kind=7, ...}
10020ded8:  adrp x3, 0x100984000
10020dedc:  add  x3, x3, #0xf28         ; x3 = 0x100984f28（补证 16 的 AsyncFunctionPointer 记录）
10020dee0:  sub  x1, x29, #0x98
10020dee4:  mov  x0, x21                ; flags
10020dee8:  mov  x4, x24                ; 闭包上下文盒
10020deec:  bl   0x1009770cc            ; swift_task_create(flags, options, x2, function, context)

; 分支 B（任务名为空）——同一 holder、同一缓存槽
10020df34:  adrp x0, 0x100b76000
10020df38:  add  x0, x0, #0x60
10020df3c:  adrp x1, 0x100984000
10020df40:  add  x1, x1, #0xf20         ; 0x100984f20
10020df44:  bl   0x1000260c8
10020df48:  mov  x2, x0                 ; 同上，第 3 实参
10020df68/df6c: x3 = 0x100984f18
10020df78:  bl   0x1009770cc            ; swift_task_create
```

**第 3 个实参是什么**：查 Swift 官方头文件（`include/swift/Runtime/Concurrency.h`，本轮在线核对）：

```c
SWIFT_EXPORT_FROM(swift_Concurrency) SWIFT_CC(swift)
AsyncTaskAndContext swift_task_create(
    size_t taskCreateFlags,
    TaskOptionRecord *options,
    const Metadata *futureResultType,
    void *closureEntry, HeapObject *closureContext);
```

⇒ **x2 = `futureResultType`（新建 Task 的 `Success` 结果类型元数据）**。
（顺带**更正**补证 16 §六-3 里「x2 = `0x1000260c8` 的返回值，类型未证实」的模糊表述：这里返回值就是 `Array<BookTextSearchResult>` 的元数据；同时补证 16 §5.1 把该形参读作「泛型优先级值」的 `x2` 是**另一个** x2 —— `0x10020dd70` 那次 `0x1000260c8(0x100b6e2f0, 0x10097b470)` 取的是**优先级泛型参数**的元数据，用于 VWT 拷进栈缓冲；两个 x2 不是同一路，见 §三。）

### 2.5 同区同型记录对照（证明「{rel32→__swift5_typeref 里的名字, len}」这一族就是 mangled 名 holder）

`0x100984f00..0x100984f80` 按 8 字节步进：

| holder | rel32 → 目标 | len | 内容 | 解析 |
|---|---|---:|---|---|
| `0x100984f20` ★ | `0x100a6d34c` | 9 | `Say\x02\xc0\xae\x0a\x00G` | `Array<BookTextSearchResult>`（symbolic ref → GOT `0x100b18210` → 描述符 `0x1009d9214`） |
| `0x100984f30` | `0x100a0cace` | 9 | `Say\x02f\x0c\x11\x00G` | `Array<Swift.UInt8>` = `[UInt8]`（symbolic ref → GOT `0x100b1d738` = bind `_$ss5UInt8VMn` = `Swift.UInt8` 描述符） |
| `0x100984f38` | `0x100a1ced8` | 12 | `\x02\x1f\x06\x10\x00y\x01\x15\xce\xfb\xffG` | 泛型类型符号引用 + 泛型实参（`\x02` symbolic ref、`y` 参数表、`\x01` 相对直接指针、`G` 收尾） |
| `0x100984f58/f60/f68/f70/f78/f80` | `0x100a1cef6` / `0x100a1cf04` / `0x100a1ce26` / `0x100a1cf12` / `0x100a1cf20` / `0x100a1cf2e` | 12/12/9/12/12/12 | 同上族 | 同类 mangled 名 |

⇒ 同一张 `__const` 表里 `{rel32, len}` 型 8 字节条目是 **mangled 名 holder**；`{rel32, size}` 型 8 字节条目（`0x100984f00..0x100984f18`、`0x100984f28`、`0x100984f40..0x100984f50`）是 **AsyncFunctionPointer 记录**。两者判型只看「第二字是 8 的倍数且目标首指令为 `orr x29`」还是「目标在 `__swift5_typeref` 且第二字 < 64」。

---

## 三、点一下 `0x10020dd28` 的两路元数据（避免混淆）

| 站点 | 缓存槽 | holder | 解出的类型 | 用途 |
|---|---|---|---|---|
| `0x10020dd70` | `0x100b6e2f0` | `0x10097b470` | 优先级泛型参数（补证 16 §5.1 已记） | VWT 把 x2 拷进动态栈缓冲（`0x10020ddac bl 0x100029c5c`） |
| `0x10020deb0` / `0x10020df44` | `0x100b76060` | **`0x100984f20`** | **`[BookTextSearchResult]`** | `swift_task_create` 的 `futureResultType` |

两处互不冲突：`0x10020dd28` 是「带泛型优先级的 Task 创建」out-of-line 实例，且**这个 Task 的结果类型固定为 `[BookTextSearchResult]`**。

---

## 四、补齐：`0x1002b8738` 体内是什么（补 §1.2，回答「是否 async 函数体」）

`0x1002b8738`（0x9c B）+ 它的 resume 半部 `0x1002b87d4`（0x404 B）构成**同一个 async 函数**（Swift 把 async 函数拆成「入口半部 → `swift_task_switch` → resume 半部」两段；此处两段在 r176 里各是一个函数起点）：

```asm
1002b8738:  orr  x29, x29, #0x1000000000000000     ; async 入口标记
1002b873c:  sub  sp, sp, #0x30
1002b8750:  stp  x4, x5, [x22, #0x68]              ; 实参 x4/x5 → async 上下文(x22)+0x68
1002b8754:  str  x3, [x22, #0x60]                 ; 实参 x3 → 上下文+0x60
1002b8758:  mov  x0, #0x0
1002b875c:  bl   0x10097505c                       ; stubmap = $sScMMa  → Swift.MainActor 元数据
1002b8764:  adrp x21, 0x100b1d000
1002b8768:  ldr  x21, [x21, #0xfd8]                ; GOT 0x100b1dfd8 = bind _$sScMMa
1002b8774:  bl   0x100975050                       ; stubmap = $sScM6sharedScMvgZ → MainActor.shared
1002b8794:  bl   0x100026200                       ; 泛型/绑定元数据（x0=0x100b70e00, x1=MainActor元数据, x2=GOT 0x100b1dfe0=C: MainActor:Actor 见证表）
1002b87a4:  bl   0x100975008                       ; $sScA15unownedExecutorScevgTj → Actor.unownedExecutor
1002b87b4:  adrp x0, 0x1002b8000
1002b87b8:  add  x0, x0, #0x7d4                    ; x0 = 0x1002b87d4（resume 函数）
1002b87d0:  b    0x100977114                       ; swift_task_switch
```

resume 半部 `0x1002b87d4` 的 `bl` 名单（35 条，stubmap 命名后）：

| 站点 | 目标 | 名称 / 作用 |
|---|---|---|
| `1002b87f8` | `0x1009750d4` | `Task.isCancelled`（`$sScTss5NeverORszABRs_rlE11isCancelledSbvgZ`） |
| `1002b886c`/`1002b88ac`/`1002b8960`/`1002b89a8` | `0x1000260c8` | 4 次元数据懒加载（含 holder `0x100987c40` @1002b895c、`0x10097b470` @1002b89a4） |
| `1002b88b8`/`1002b896c` | `0x1009740e4` | `SwiftUI.State.wrappedValue` getter（读 `State<[BookTextSearchResult]>`） |
| `1002b89c8` | `0x100975068` | `$sScP13userInitiatedScPvgZ` → **`TaskPriority.userInitiated`** |
| `1002b8a4c` | `0x100976ca0` | `swift_allocObject`（类型 `0x100b2b320`，尺寸 `add x1, x20, #0x8` 可变、由 VWT size 算出） |
| **`1002b8aa0`** | **`0x10020dd28`** | **唯一 caller（补证 16 已记）**；`x3 = 0x100987c50`（@1002b8a8c）、`x2 = x25`（优先级缓冲） |
| `1002b8afc`→`1002b8b04` | GOT `0x100b1e118` | `_$ss27withTaskCancellationHandler…`（取消处理器） |
| `1002b8ad0` | `0x100975050` | `MainActor.shared`（第二次） |
| `1002b8b20` | `0x1000260c8` | 再取 `[BookTextSearchResult]` 元数据（holder `0x100984f20` @1002b8b1c） |

**上下文尺寸自洽校验**（强化「aux = ExpectedContextSize」的判定）：本函数（入口+resume）对 `x22`（async 上下文）用到的偏移集合 = `{0x8,0x10,0x40,0x60,0x68,0x70,0x78,0x80,0x88,0x90,0xa0,0xa8,0xb0,0xb8,0xc0,0xc8}`，最高槽 +8 = **0xd0** ≤ 记录申报的 **0x110**（16 字节对齐留余量）。⇒ `0x110` 确实是该函数 async 上下文的分配尺寸。

---

## 五、本轮未证实 / 待验证

1. **`0x100987c28` 的 rel32 字（`−0x6cf4f0`）在运行期是否被任何代码读**：静态**零命中**（① `adrp_index.txt` 的 add/ldr 两类都无 `0x100987c28`/`0x100987c2c`；② 本轮独立流式重扫 `full.asm` 折叠 adrp+mem 也只命 `0x1002c2e94` 一处，读的是 **aux 字**；③ 全文件逐字节 4 字节自相对指针扫描无指向 `0x100987c28`；④ `r171_fixups.pkl` 的 rev 反查表无 fixup 指向它）。推断：该字是「记录形态自洽 / `__swift_as_entry` 旁路」用，**待验证**。
2. **`0x1000a84ca` 处 4 字节字面量恰等于 `0x1002c2ee4`**（`P + int32(P) == 0x1002c2ee4`）：可能是字面量池巧合，也可能与跳转表有关，未验证。
3. **`0x100987c38` 的记录类型**（`{rel32 → 0x100a298d0, 0x10}`，目标在 `__swift5_*` 数据区、第二字非 8 的倍数）：属同一张 `__const` 表里「另一类记录」，未判型，只记观察。
4. **`__swift_as_entry` 表项语义**：本轮按「4 字节自相对偏移 → async 入口」读法解全表（772 条）命中 `0x1002b8738`(@`0x100ac7cb8`) 与 `0x1002b8ff4`(@`0x100ac7cbc`)；该表被谁消费未查（`__swift_as_ret` 926 条里两者都没有）。
5. **`0x10096f8c8`（`w0=2, w1=0x12`）**、`0x1000c8334`（另一路 Task 创建 helper，`x3 = 0x100987c30` @`0x1002b5f7c`）、`0x1002acb1c`、`0x1001bf3b0`（两次 `mov x0,#0; bl` 取「类型元数据」）**无 stubmap 名字**，功能未定名。
6. **补证 16 §六「未证实 1」只推进了一半**：本轮把 `0x10020dd28` 的第 3 实参 x2 定名为 `futureResultType = [BookTextSearchResult]`（§2.4），并在 `0x1002b87d4` 里看到优先级泛型参数被赋成 `TaskPriority.userInitiated`（`0x1002b89c8 bl 0x100975068`）——但**源级 API 名（`Task { }` / `Task.detached` / 其它）仍未证实**（`flags` 的 0x1000 位语义、`TaskOptionRecord.kind=7` 的枚举含义依旧无符号可对照）。
7. **补证 16 §六「未证实 4」（闭包盒类型 `0x100b29098` / `0x100b29070` 的源级名）本轮未动**（不在本轮动作范围）。可注意：`0x100b2b320`（`0x1002b8a40` 用的闭包盒类型）与它们是同族。
8. **`0x1002b78b0` 站点**（`x23 = 元数据` 后 `bl 0x100972824 = Foundation.UUID.Ma`）里该元数据的具体用途未逐条读。

---

## 六、更正/提示（重要，依据本轮 §2.4 + §四）

> 本轮只作「提示 + 待下一轮改判」，不改旧报告结论。

**提示**：`0x10020dd28` 建于 `0x10020deec / 0x10020df78` 的两个 Task，其 `futureResultType` = **`[BookTextSearchResult]`**（TXT 全文搜索结果数组；字段 `id/bookId(UUID)、matchOffset/matchLength(Int)、chapterTitle/snippet(String)、highlightLocation/highlightLength(Int)`，见 §2.3）。⇒ 补证 15/16 把「`0x100984f28` → `0x10024d0d0` → `0x100168cc4` → `0x1002c30a8` → `0x1002b8ff4`」称作「**分页子 Task**」需要复核。

三条旁证都指向「**TXT 全文搜索**」而非 CTFramesetter 分页：

| 证据 | 原文 | 含义 |
|---|---|---|
| 内层 Task 结果类型 | `0x10020deb4 mov x2, x0`（`0x1000260c8(0x100b76060, 0x100984f20)` 返回值） | `swift_task_create` 的 `futureResultType` = `[BookTextSearchResult]` |
| `0x1002b87d4`（内层 Task 的父 resume）调用栈 | `1002b89a8 bl 0x1000260c8`（holder `0x10097b470` = 优先级泛型）→ `1002b89c8 bl 0x100975068` = `TaskPriority.userInitiated` | 该 Task 用 `TaskPriority` 作泛型参数，属「带优先级参数的 Task 创建惯用式」 |
| 下游 `0x100223398` / `0x100245ddc` 的 bl 名单 | `CharacterSet.whitespacesAndNewlines`、`String.trimmingCharacters(in:)`、`String.replacingOccurrences(of:with:options:range:)`、`String.UTF16View.distance(from:to:)`、`NSNotFound`、`CharacterSet.contains(Unicode.Scalar)`、`Foundation.Locale.current`、`UUID.init/metadata` | 全是**字符串搜索/片段(UTF-16 偏移)计算** API，**没有** CTFramesetter / CTFramesetterSuggestFrameSizeWithConstraints / CoreText |
| `0x1002b87d4` 自身 | `1002b8af8 bl 0x1009770c0` 前取 GOT `0x100b1e118` = `_$ss27withTaskCancellationHandler…` | 可取消的长任务（搜索），与「分页」无必然关系 |
| `0x1002b8738` 入口半部 | `1002b875c bl 0x10097505c` = `Swift.MainActor` 元数据；`1002b8774 bl 0x100975050` = `MainActor.shared` | 任务在 MainActor 上跑（UI 结果回填），不是后台分页排版 |

**地址相邻**：`0x1002b8738..0x1002b87d4`（本记录目标）与 `0x1002b87d4..0x1002b8bd8`（内层 Task 的父 resume，含唯一 `bl 0x10020dd28`）**首尾相接**，且同族记录 `0x100987c30`（→ thunk `0x1002c2e38`）的 tail target 正是 `0x1002b8738`，thunk 的 `swift_task_alloc(0x110)` 用的正是本记录 `0x100987c28` 的 aux 字。⇒ 这一簇 `0x1002b87xx..0x1002b90xx` 是一个**「搜索子 Task 嵌套结构」**（外层 Task 体 `0x1002b8738/0x1002b87d4` 创建内层 Task `0x1002b8ff4/0x1002b9014`，内层 Task 返回 `[BookTextSearchResult]`）。
**下一步验证**：补证 15 的「真分页」是否应改判为「TXT 全文搜索」；若改判，则 TXT 分页的真落点需要另找（`0x1002b8ff4` 一族之外的 CTFramesetter 调用点）。

### 追加：CTFramesetter 的真实落点（同一次扫描的副产品，可直接用于改判）

CoreText 相关 stub（`stubmap.json`）：`0x1009764fc` = `CTFramesetterCreateFrame`、`0x100976508` = `CTFramesetterCreateWithAttributedString`、`0x100976514` = `CTLineCreateWithAttributedString`、`0x100976520` = `CTLineGetGlyphRuns`、`0x10097652c/6538/6544/6550` = `CTLineGetOffsetForStringIndex/GetStringIndexForPosition/GetStringRange/GetTypographicBounds`。

全镜像对这 8 个 stub 的 `bl` 命中（逐个扫）：

| stub | 调用点 | 所在函数（r176 边界） |
|---|---|---|
| `CTFramesetterCreateWithAttributedString` | `0x100245608` | **`0x1002449c8..0x100245ddc`**（0x1414 B） |
| 同上 | `0x10039db74` | `0x10039da34..0x10039e110`（0x6dc B） |
| 同上 | `0x1003a1340` | `0x1003a1308..0x1003a1398`（0x90 B） |
| `CTFramesetterCreateFrame` | `0x100245624` | **`0x1002449c8..0x100245ddc`**（0x1414 B） |
| 同上 | `0x10039dbac` | `0x10039da34..0x10039e110` |
| 同上 | `0x1003d5d0c` | `0x1003d5bb8..0x1003d5df0`（0x238 B） |

⇒ **`0x1002449c8..0x100245ddc`（0x1414 B）才是 TXT 分页的 CTFramesetter 排版函数**；它结束的下一字节 `0x100245ddc` 开始的 `0x100245ddc..0x1002465f4`（0x818 B）是**另一个函数**，内部无任何 CoreText 调用，全是 `replacingOccurrences(of:with:options:range:)` / `String.UTF16View.distance(from:to:)` / `CharacterSet.contains(Unicode.Scalar)` / `NSNotFound` —— 即 **搜索片段/高亮区间** 的 helper。

调度链（`bl` 反查，均唯一）：

| 关系 | 事实 |
|---|---|
| `0x1002449c8`（分页）的 caller | 唯一：`0x1002202b0 bl 0x1002449c8`，位于函数 `0x100220090..0x100220640`（0x5b0 B，内含 6 处 `Task.isCancelled` 检查） |
| `0x100220090` 的 caller | 唯一：`0x1003e8be8`（函数 `0x1003e8b30..0x1003e8c00`，0xd0 B） |
| `0x100223398`（搜索）的 caller | 唯一：`0x1002b9038`（= 搜索子 Task `0x1002b8ff4` 的 resume `0x1002b9014`） |
| `0x100245ddc`（搜索 helper）的 caller | `0x100223398`（`0x1002236a0`，补证 15/16 引用的那一处） |

**更正提示（针对补证 15 的表述）**：补证 15 记「`0x1002236a0 bl 0x100245ddc`（真分页 CTFramesetter 循环一侧）」——**`0x100245ddc` 不含 CoreText 调用**，它是搜索片段 helper；真正做 CTFramesetter 的是它**前一个函数** `0x1002449c8`。因此「`0x100984f28` 的落点链最终落在真分页」这一条**应改判为落在 TXT 全文搜索子 Task**（本轮只给证据与改判建议，不动旧报告）。


---

## 七、证据索引（可复核）

| 主题 | 地址 | 关键原文 / 事实 |
|---|---|---|
| 记录 1 本体 | `0x100987c28` | `10 0b 93 ff 10 01 00 00` = `{rel32 −7140592 → 0x1002b8738; aux 0x110}`；`__TEXT,__const` 节内 +0xc28 |
| 记录 1 目标 | `0x1002b8738` | `0xb24403bd` = `orr x29,x29,#0x1000000000000000`；r176 起点（0x1002b8738..0x1002b87d4，0x9c B） |
| 记录 1 目标的 async 登记 | `0x100ac7cb8` | `__TEXT,__swift_as_entry` 表项，值 −8451456 → `0x1002b8738` |
| 记录 1 的消费者 | `0x1002c2e94` | `ldr w0, [x8, #0xc2c]` → 读 aux 0x110 → `0x1002c2e98 bl swift_task_alloc`；`0x1002c2ee4 b 0x1002b8738` |
| 记录 1 的 sibling | `0x100987c30` | `08 b2 93 ff 20 00 00 00` = `{→0x1002c2e38, 0x20}`；由 `0x1002b5f7c` 物化后进 `bl 0x1000c8334`（另一路 Task 创建） |
| 记录 1 的上下文用量 | `0x1002b8738`+`0x1002b87d4` | `x22` 偏移最高 `#0xc8`（+8 = 0xd0）≤ 0x110 |
| 记录 2 holder | `0x100984f20` | `2c 84 0e 00 09 00 00 00` = `{rel32 +951340 → 0x100a6d34c; len 9}` |
| 目标字节 | `0x100a6d34c` | `53 61 79 02 c0 ae 0a 00 47`（9 B，`__TEXT,__swift5_typeref` 节内 +0x82f6c） |
| 消费者 | `0x1000260c8` | `ldr x9, [x1]` / `asr x8,x9,#32` / `add x0,x1,w9,sxtw` / `bl 0x100976f40`（`swift_getTypeByMangledNameInContext2`） |
| 类型解析 | GOT `0x100b18210` | rebase → `0x1009d9214` = `StructDescriptor`(kind 17)，name → `0x100982790` = `BookTextSearchResult`，FieldDescriptor `0x100aa5cc8` 8 字段 |
| 元数据缓存槽 | `0x100b76060` | `0x10020dea4/0x10020df38` 及另 6 站点 `adrp 0x100b76000 + #0x60` |
| `swift_task_create` 实参 | `0x10020deec` / `0x10020df78` | `x0=flags, x1=TaskOptionRecord*, x2=futureResultType(=[BookTextSearchResult]), x3=AsyncFunctionPointer 记录, x4=闭包盒` |
| 官方 ABI 依据 | `include/swift/Runtime/Concurrency.h` | `swift_task_create(size_t, TaskOptionRecord*, const Metadata *futureResultType, void *closureEntry, HeapObject*)` |
| 下游 0x100223398 | `0x100223398` | bl 含 `CharacterSet.whitespacesAndNewlines` / `trimmingCharacters` / `Locale.current` / `Task.isCancelled` / `UUID.Ma` |
| 下游 0x100245ddc | `0x100245ddc` | bl 含 `replacingOccurrences(of:with:options:range:)` / `String.UTF16View.distance` / `CharacterSet.contains` / `NSNotFound` |
| 扫描（4 类，均 0 命中） | 全镜像 | 指向 `0x100987c28`/`0x100987c2c`/`0x100984f20`/`0x100984f24` 的 4 字节自相对指针 = 0；chained fixup = 0；`adrp+add` = 0；`adrp+ldr` = 0 |

---

## 八、下一步建议

1. **改判（建议下一轮正式执行）**：`0x100984f28` 的落点链终点是 **TXT 全文搜索子 Task**（`0x1002b8ff4/0x1002b9014` → `0x100223398` → `0x100245ddc`，bl 名单全是搜索 API）；**TXT 分页真正的 CTFramesetter 落点**已定位在 `0x1002449c8..0x100245ddc`（0x1414 B，`0x100245608 CTFramesetterCreateWithAttributedString` / `0x100245624 CTFramesetterCreateFrame`），调用链 `0x1003e8b30(0xd0B) → 0x100220090(0x5b0B) → 0x1002449c8`（每级都唯一）。下一轮可从 `0x100220090` 往上回溯，找 TXT 分页的调度入口，并补上 `0x10039da34` / `0x1003a1308` / `0x1003d5bb8` 三处 CoreText 使用点（后两处贴近 TextReaderPageView `0x1003a187c`）。
2. `0x100987c28` 的 rel32 字无静态消费者这一点，可在动态侧确认（断 `0x1002c2e94` 读到的 w0 是否恒 0x110、`swift_task_alloc` 返回帧大小）。
3. `0x100987c38`（`{→0x100a298d0, 0x10}`）等「第二字非 8 倍数」记录可归为「另一类 __const 相对记录」，建议单独抽一轮做表级判型（可复用本轮 §2.5 的 8 字节步进扫描法）。
4. `0x1000c8334`（另一路 Task 创建 helper）与 `0x10020dd28` 的差异（是否也带 `futureResultType`）值得一比，用于把「Task 创建惯用式」在镜像里彻底归类。


