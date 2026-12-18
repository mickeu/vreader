# TXT 分页补证 19：闭包盒源级名（TargetCaptureDescriptor 全解）+ `0x1002b78b0` 元数据用途

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）。
**本轮口径**：`full.asm` + `r197_dump2.py` + `r214_fast.py` + `r201_objc.py` + `r213_idx.py` + `stubmap.json` + `fieldmd.txt` + `cstring_addr.txt` + 二进制直读；不用 r2 批量命令。
**收口目标**（补证 18 §六「未证实」6 条中指定的两条）：
- A. 闭包盒 `0x100b29098` / `0x100b29070` 的**源级名**（闭包 #N in 哪个函数）：把 `__swift5_capture` 描述符 `0x100abf8f4` / `0x100abf904` 做 `TargetCaptureDescriptor` 全解，并把 `0x10024d7f4 → 0x10024c0e4` 读掉。
- B. `0x1002b78b0` 元数据用途（补证 17 §五-8 原观察：`bl 0x100972824` = `Foundation.UUID.Ma`）。

**收口状态**：
- A 闭包盒 `0x100b29098`/`0x100b29070`：**结构与调用链已闭合**（§1.1–§1.5：销毁函数、async 入口前转、外层闭包盒、真闭包、闭包体）；**「源级名（closure #N in F）」判定为结构性不可得（未证实）**，依据是 mangled 名字面串 0 次出现 + 本地符号已 strip（§1.6）。
- B `0x1002b78b0`：**已闭合** —— `lazyGetMeta(cache 0x100b76060, typeref 0x100984f20)` = `Swift.Array<BookTextSearchResult>` 元数据，用途是 `SwiftUI.ForEach<[BookTextSearchResult], UUID, BookTextSearchResultRow>` 的 `Data` 泛型实参（§二）。

---

## 一、A 线：闭包盒 `0x100b29098` / `0x100b29070` 的源级名取证

### 1.1 `0x10024d7f4 → 0x10024c0e4` = 盒 `0x100b29070` 的销毁函数（闭合补证 18 §六-8）

**`0x10024d7f4`**（r176 `0x10024d7f4..0x10024d7f8`，size 0x4）只有一条 `b 0x10024c0e4`（4 字节跳板，与补证 18 §4.2 记录的「`+0x18 → 0x10024d7f4`」对应）。

**`0x10024c0e4`**（r176 `0x10024c0e4..0x10024c108`，size 0x24，8 条指令）：

```asm
10024c0e4:  stp  x29, x30, [sp, #-0x10]!
10024c0e8:  mov  x29, sp
10024c0ec:  ldr  x0, [x20, #0x18]        ; ★ 捕获槽 +0x18（对象引用）
10024c0f0:  bl   0x100977030             ; swift_release
10024c0f4:  mov  x0, x20
10024c0f8:  mov  w1, #0x20               ; 大小 0x20
10024c0fc:  mov  w2, #0x7                ; 对齐 2^7
10024c100:  ldp  x29, x30, [sp], #0x10
10024c104:  b    0x100976d84             ; swift_deallocObject
```

**中文解释**：`x20` 是 Swift 的闭包上下文（self 寄存器）约定；本函数无条件 `swift_release([x20,#0x18])` 再 `swift_deallocObject(x20, 0x20, 7)`，与 `swift_allocObject(metadata, 0x20, 7)`（`0x10020df28`，见补证 18 §4.1）逐字对应。
⇒ **`0x10024c0e4` = 盒 `0x100b29070` 的销毁函数（`destroy`）**，补证 18 §六-8 闭合。
**与盒 `0x100b29098` 的销毁函数 `0x10024d140` 的差别**（事实）：`0x10024d148 ldr x8,[x20,#0x10] / cbz x8, skip / ldr x0,[x20,#0x18]; bl swift_release` —— `0x10024d140` 对 `+0x10` 做**非空判定**后才释放 `+0x18`；`0x10024c0e4` **不判**，直接释放 `+0x18`。⇒ 两盒的 `+0x10` 语义不同：一为「可选对象/标志」（`0x100b29098`，`+0x10` 处放的是 AsyncFunctionPointer 记录指针，恒非空 ⇒ 恒释放），一为「纯捕获对象」（`0x100b29070`，`+0x10` 不参与销毁，即无对象引用标记）。

### 1.2 盒 `0x100b29098` 的 async 入口：`0x100984f28` 记录 → `0x10024d0d0`（forwarder）

**记录 `0x100984f28`**（`__TEXT,__const`，8 字节，`0x100984f28` 起）：

```text
0x100984f28:  a8 81 8c ff 20 00 00 00   →  rel32 = -0x0737e58 ; aux = 0x20
   0x100984f28 + (-0x0737e58) = 0x10024d0d0  ← r176 函数起点（size 0x70）
```

**`0x10024d0d0`**（r176 `0x10024d0d0..0x10024d140`，size 0x70）关键段：

```asm
10024d0d0:  orr  x29, x29, #0x1000000000000000  ; ★ Swift async 标记（async context 位）
10024d0d4:  str  x23, [sp, #-0x30]!
10024d0d8:  stp  x21, x19, [sp, #0x8]
10024d0dc:  stp  x29, x30, [sp, #0x20]
10024d0e0:  str  x22, [sp, #0x18]               ; ★ x22 = swiftasync 上下文（调用者 async ctx）
10024d0e4:  add  x29, sp, #0x20
10024d0e8:  mov  x19, x0                        ; x0 = initialContext（swift_task_create 第 5 实参）
10024d0ec:  ldp  x21, x20, [x20, #0x10]         ; ★ 从盒（x20=self）取 +0x10 → x21、+0x18 → x20
10024d0f0:  adrp x23, 0x100984000
10024d0f4:  add  x23, x23, #0xf10               ; x23 = 0x100984f10（子上下文记录）
10024d0f8:  ldr  w0, [x23, #0x4]                ; w0 = *(0x100984f14) = 0x30（子 async 上下文大小）
10024d0fc:  bl   0x1009770c0                     ; swift_task_alloc(0x30)
10024d100:  mov  x8, x0
10024d104:  str  x0, [x22, #0x10]               ; 挂到父 async ctx 的 +0x10（续体保存槽）
10024d108:  adrp x9, 0x1000c6000
10024d10c:  add  x9, x9, #0x3ac                 ; x9 = 0x1000c63ac（await 续点，r176 size 0x4 起）
10024d110:  stp  x22, x9, [x0]                  ; 子 ctx: +0x00=父ctx, +0x08=续点 0x1000c63ac
10024d114:  ldrsw x9, [x23]                     ; x9 = *(0x100984f10) = -0x081c24c
10024d118:  add  x3, x9, x23                    ; x3 = 0x100168cc4（真实实现，r176 start，size 0x60）
10024d11c:  mov  x0, x19                        ; x0 = 盒
10024d120:  mov  x22, x8                        ; x22 = 子 async ctx
10024d124:  mov  x1, x21                        ; x1 = 盒+0x10 的内容
10024d128:  mov  x2, x20                        ; x2 = 盒+0x18 的内容
10024d12c:  ldp  x29, x30, [sp, #0x20]
10024d130:  ldp  x21, x19, [sp, #0x8]
10024d134:  ldr  x23, [sp], #0x30
10024d138:  and  x29, x29, #0xefffffffffffffff  ; ★ 清 async 标记后尾跳（同步尾调用）
10024d13c:  br   x3
```

**中文解释（事实层）**：
- `0x100984f28` 是编译器生成的 **AsyncFunctionPointer 记录** `{rel32 → 入口, aux = 0x20}`：`aux 0x20` = 闭包盒（initialContext）大小，与 `0x10020de84 mov w1,#0x20` 的 `swift_allocObject` 大小一致。
- `0x10024d0d0` 是 **async 闭包入口/前转 thunk**：`orr x29,#0x1000000000000000` 是 Swift async 函数入口的标志指令；它把盒（x20=self，x0=initialContext）里的两个捕获槽 `+0x10`/`+0x18` 拆出来，分配 0x30 字节**子 async 上下文**（大小取自记录 `0x100984f10` 的 `aux`），把 `{父 ctx, 续点 0x1000c63ac}` 写入子 ctx 头，清 async 位后**尾跳**真实实现 `0x100168cc4`（x0=盒，x1=盒+0x10，x2=盒+0x18）。
- 记录 `0x100984f10`（`__TEXT,__const`，8 B）：`2c c2 81 08?`→ 实为 `rel=-0x081c24c, aux=0x30`；`0x100984f10 + (-0x081c24c) = 0x100168cc4`。

⇒ **盒 `0x100b29098` 的 `+0x10` 槽实际承载「本身又是一枚 AsyncFunctionPointer 记录指针」「本身又是一枚 AsyncFunctionPointer 记录指针」（`0x100987c50`，见 §1.3），而不是补证 18 §8.2 所推断的「捕获 `[BookTextSearchResult]` 值槽」** —— 详见 §三「更正」。

### 1.3 `0x10020dd28` 的实参来源：`0x1002b8aa0`（唯一调用点）

`grep 'bl.*10020dd28' full.asm` 全镜像 **1 条**：`1002b8aa0: bl 0x10020dd28`（位于函数 `0x1002b8???`，见 §1.4）。该调用点上下文（`r236_annot.py 1002b8a20:1002b8b00`）：

```asm
1002b8a3c:  adrp x0, 0x100b2b000
1002b8a40:  add  x0, x0, #0x320          ; 元数据 0x100b2b320（另一枚闭包盒元数据）
1002b8a44:  add  x1, x20, #0x8           ; 盒大小
1002b8a48:  orr  x2, x8, #0x7            ; 对齐
1002b8a4c:  bl   0x100976ca0             ; swift_allocObject → x19（外层盒）
1002b8a50:  mov  x19, x0
1002b8a54:  stp  xzr, xzr, [x0, #0x10]
...
1002b8a88:  adrp x3, 0x100987000
1002b8a8c:  add  x3, x3, #0xc50          ; x3 = 0x100987c50（AsyncFunctionPointer 记录）
1002b8a90:  mov  x0, #0x0                 ; 实参 0 = 0
1002b8a94:  mov  x1, #0x0                 ; 实参 1 = 0（任务名 = nil）
1002b8a98:  mov  x2, x25                  ; 实参 2 = TaskPriority? 临时量
1002b8a9c:  mov  x4, x19                  ; 实参 4 = 外层盒
1002b8aa0:  bl   0x10020dd28              ; 唯一的 Task 创建体调用
1002b8aa4:  mov  x19, x0
1002b8aa8:  str  x0, [x22, #0xb0]         ; 存进某对象 +0xb0
```

⇒ `0x10020dd28` 的实参：`x0=0, x1=0`（任务名为 nil ⇒ 走「名为空」分支 `0x10020df18` 分配盒 `0x100b29070`；这也解释了**为什么本轮看到的是盒 `0x100b29070`**，而「有名分支」的盒 `0x100b29098` 由 `0x10020de80` 在该分支内分配）、`x2=TaskPriority?`、`x3=0x100987c50`、`x4=0x100b2b320` 盒实例（`swift_allocObject(0x100b2b320, …)` 于 `0x1002b8a4c`）。

### 1.4 两层盒的真实结构：`0x100b29070` / `0x100b29098` 是「Task 闭包上下文」，捕获 = {闭包的 AsyncFunctionPointer 记录, 外层闭包盒}

**外层盒元数据 `0x100b2b320`**（`__DATA_CONST,__const`，0x28 B，`r236_util.rd` 直读）：

```text
0x100b2b320（小端字节）: 00 04 00 00 00 00 00 00  10 00 00 00 00 00 00 00  f0 01 ac 00 00 00 10 00  84 32 2c 00 00 00 40 00  00 00 00 00 00 00 00 00
```

| 偏移 | 值 | 解读 |
|---|---|---|
| `+0x00` | `0x400` | `MetadataKind::HeapLocalVariable`（闭包上下文） |
| `+0x08` | `0x10` | 捕获起始偏移（与 `stp …, [x0,#0x10]` 一致） |
| `+0x10` | `0x100ac01f0` | `__swift5_capture` 捕获描述符（**NumCaptureTypes = 4**，见下） |
| `+0x18` | `0x1002c3284` | 销毁函数 |
| `+0x20` | `0` | — |

**捕获描述符 `0x100ac01f0`**（`__swift5_capture`，逐 4 字节）：

```text
0x100ac01f0: 04 00 00 00 | 00 00 00 00 | 00 00 00 00 | 88 ba fa ff | e8 d1 f9 ff | da a3 f2 ff | e4 d0 f9 ff | 02 00 00 00 ...
             NumCaptureTypes=4   NumMetadataSources=0  NumBindings=0
```

⇒ 外层 closure（`0x1002c30a8`，记录 `0x100987c50`，aux 0x20）**声明 4 个捕获类型**；代码里它从 `x20`（该盒实例）读出 5 个字（`ldp x21,x23,[x20,#0x10]` / `ldp x24,x25,[x8]` / `ldr x26,[x20,x9]`），与「4 捕获 + 变长尾部」一致（推断，见「未证实」）。

**`0x100987c50` / `0x100987c58` 记录复核**（`__TEXT,__const`）：

| 记录 | rel32 | aux | `rec+rel` | r176 | 语义 |
|---|---|---|---|---|---|
| `0x100987c50` | `-0x6c4ba8` | `0x20` | `0x1002c30a8` | 起点 size 0xc0 | **真·异步闭包（被 `Task` 体调用）** |
| `0x100987c58` | `-0x6cec04` | `0x30` | `0x1002b9054` | 起点 size 0x94 | 另一异步闭包（`MainActor` 相关，见 §1.5） |
| `0x100984f18` | `-0x737e48` | `0x20` | `0x10024d0d0` | 起点 size 0x70 | 与 `0x100984f28` **同目标**（两条记录只差 16 B，rel 同步差 16） |
| `0x100984f28` | `-0x737e58` | `0x20` | `0x10024d0d0` | 起点 size 0x70 | 「名为空 / 有名」两分支共用的 Task 入口前转 |

**`0x100168cc4`**（r176 起点，size 0x60）＝ 前转的第二步（**真正发起对闭包的异步调用**）：

```asm
100168cc4:  orr  x29, x29, #0x1000000000000000
100168cc8:  sub  sp, sp, #0x20
100168ccc/d0/d4: stp x29,x30 / str x22
100168cd8:  mov  x20, x2                        ; x20 = 外层闭包盒（self）
100168cdc:  str  x0, [x22, #0x18]               ; 把内层盒存入父 async ctx +0x18
100168ce0:  ldp  w8, w0, [x1]                   ; x1 = 记录 0x100987c50 → w8=rel, w0=aux(0x20)
100168ce4:  sxtw x8, w8
100168ce8:  add  x1, x8, x1                     ; x1 = 0x1002c30a8（被测闭包入口）
100168cec:  str  x1, [sp]
100168cf0:  bl   0x1009770c0                    ; swift_task_alloc(0x20)
100168cf8:  str  x0, [x22, #0x20]
100168cfc:  adrp x9, 0x100168000
100168d00:  add  x9, x9, #0xd24                 ; 续点 0x100168d24
100168d04:  stp  x22, x9, [x0]                  ; 子 ctx 头 = {父 ctx, 续点}
100168d08:  add  x0, x22, #0x10                 ; x0 = 父 ctx + 0x10
100168d0c:  mov  x22, x8                        ; 切到子 ctx
100168d10:  ldr  x1, [sp]
100168d14/d18: 恢复 + and x29,#0xefff…          ; 清 async 标记
100168d20:  br   x1                             ; 尾跳 0x1002c30a8
```

⇒ 两层结构完全还原：
1. `0x10020dd28`（Task 创建体）分配**外层盒**（元数据 `0x100b29098` 或 `0x100b29070`，0x20 B），写入 `+0x10 = 0x100987c50`（被测闭包的 AsyncFunctionPointer 记录）、`+0x18 = x19`（`0x100b2b320` 盒实例（外层闭包盒），即外层闭包上下文）。
2. `swift_task_create` 的第 4 实参是记录 `0x100984f28/0x100984f18` → 入口前转 `0x10024d0d0`（§1.2）。
3. `0x10024d0d0` 拆外层盒的两个捕获（`+0x10` 记录、`+0x18` 盒），分配 0x30 子上下文，尾跳 `0x100168cc4`。
4. `0x100168cc4` 依记录 `0x100987c50` 找到 `0x1002c30a8`，再分配 0x20 上下文并尾跳进去（`x20` = 外层闭包盒）。
5. `0x1002c30a8`（size 0xc0）把外层盒的捕获展开成 `x0..x6`，尾跳 `0x1002b8ff4`（0x20 B，把 `x0..x6` 存进子 ctx 后 `b 0x100977114 = swift_task_switch`，续点 `0x1002b9014`）。
6. **闭包体 `0x1002b9014`**（size 0x40）：

```asm
1002b9014:  orr  x29, x29, #0x1000000000000000
1002b9028:  ldp  x2, x3, [x22, #0x28]
1002b902c:  ldp  x0, x1, [x22, #0x18]
1002b9030:  ldr  x20, [x22, #0x10]              ; x20 = 结果数组存放槽
1002b9034:  mov  w4, #0xc8                      ; 第 5 实参 = 200（上限/条数）
1002b9038:  bl   0x100223398                    ; 本地函数（无符号；4 参 + w4=200）
1002b903c:  str  x0, [x20]                      ; 写回结果（x0 = 新值）
1002b9040:  ldr  x0, [x22, #0x8]
1002b9050:  br   x0                             ; 返回调用者（续体）
```

⇒ 该闭包体就是「**调一个本地异步/同步函数，参数 4 个 + `w4 = 200`，把结果写入 `x20` 指向的槽**」。`0x100223398` 是本地函数（非 stub），本轮未展开（见「未证实」）。

### 1.5 同族第二个闭包 `0x1002b9054`（记录 `0x100987c58`，aux 0x30）—— `MainActor` 跳板

```asm
1002b9054:  orr  x29, x29, #0x1000000000000000
1002b906c:  mov  x19, x1
1002b9070:  mov  x21, x0
1002b9074:  mov  x0, #0x0
1002b9078:  bl   0x10097505c                ; _$sScMMa = MainActor metadata accessor
1002b907c:  str  x0, [x22, #0x10]
1002b9084:  bl   0x100975050                ; _$sScM6sharedScMvgZ = MainActor.shared getter
1002b908c:  adrp x8, 0x100b1e000; ldr x8,[x8,#0x48]   ; GOT
1002b9094:  ldr  w0, [x8, #0x4]
1002b9098:  bl   0x1009770c0                ; swift_task_alloc
1002b90a4:  adrp x0, 0x100b76000; add x0,#0x60        ; 缓存槽 0x100b76060
1002b90ac:  adrp x1, 0x100984000; add x1,#0xf20       ; typeref 0x100984f20 = [BookTextSearchResult]
1002b90b4:  bl   0x1000260c8                ; lazyGetMeta → x2 = futureResultType
1002b90bc:  adrp x8, 0x1002b9000; add x8,#0xe8        ; 续点 0x1002b90e8
1002b90c4:  stp  x22, x8, [x20]
1002b90e4:  b    0x1009750c8                ; _$sScTss5NeverORs_rlE5valuexvg = Task<Success,Never>.value
```

⇒ `0x1002b9054` 是编译器为 **`await` 一个非隔离 async 函数并在 `MainActor` 上恢复** 生成的跳板（取 `MainActor.shared`、建 `Task<[BookTextSearchResult], Never>` 并 `await Task.value`）。它**再次**用了同一个类型 `[BookTextSearchResult]`（typeref `0x100984f20`，缓存槽 `0x100b76060`）作为 `futureResultType` —— 这是 §二（B 线）同一元数据被多处引用的直接旁证。

### 1.6 唯一调用点所在函数 `0x1002b87d4`（size 0x404）与「源级名」的极限

`r236_annot.py 1002b87d4` 关键事实（全部可复核）：

| 地址 | 指令/事实 | 中文解释 |
|---|---|---|
| `1002b87d4` | `orr x29, x29, #0x1000000000000000` | **它本身是 async 函数** |
| `1002b87f8` | `bl 0x1009750d4` = `_$sScTss5NeverORszABRs_rlE11isCancelledSbvgZ` | 读 `Task<_, Never>.isCancelled`（取消检查） |
| `1002b8834` | `bl 0x1001bf3b0` | 取 `Book` 元数据（补证 18 §8.1 定名） |
| `1002b888c` | `bl 0x1002acb1c` | 取 `BookTextSearchView` 元数据 |
| `1002b88b8`/`1002b896c` | `bl 0x1009740e4` = `_$s7SwiftUI5StateV12wrappedValuexvg` | 读 SwiftUI `State.wrappedValue` |
| `1002b885c` | cache `0x100b6e650` + typeref `0x10097e4f0`（`lazyGetMeta`） | 一处泛型元数据（未解，见未证实） |
| `1002b889c` | cache `0x100b7cac0` + typeref `0x10097ed10` | 同上 |
| `1002b8950` | cache `0x100b787d8` + typeref `0x100987c40` | 同上 |
| `1002b8a4c` | `swift_allocObject(0x100b2b320, x1, x2)` | 分配**外层闭包盒**（§1.4） |
| `1002b8aa0` | `bl 0x10020dd28`（全镜像**唯一**） | 调 Task 创建体，实参 `x0=0, x1=0`（`String?` 名 = **nil**）、`x3=0x100987c50`、`x4=外层盒` |
| `1002b8aa8` | `str x0, [x22, #0xb0]` | 把 `Task` 句柄存到 `x22`（某对象/上下文）`+0xb0` |
| `1002b8ad0` | `bl 0x100975050` (`MainActor.shared`) → `str x0,[x22,#0xb8]` | 把 `MainActor.shared` 存 `+0xb8` |
| `1002b8adc–0x1002b8aec` | `mov w0,#2; mov w1,#0x12; mov w2,#0; mov w3,#0; bl 0x10096f8c8` | `if #available(iOS 18, *)`（补证 18 §一 的 108 站点之一） |

**⇒ 结论（事实）**：盒 `0x100b29070`（`x1 == nil` 分支）与盒 `0x100b29098`（`x1 != nil` 分支）都是**同一个 Task 创建体 `0x10020dd28` 里的同一个闭包上下文元数据对**，分属「任务名有名 / 无名」两条路径；而**本镜像中 `0x10020dd28` 只有 1 个调用点，且该处 `x1 = 0`（名 = nil）** ⇒ 实际运行只会走 `0x10020df18` 分支，分配盒 **`0x100b29070`**；盒 `0x100b29098`（`+0x18 = 0x10024d140`）在本镜像属**未被走到的分支**（除非存在经函数指针的第二次调用 —— 全镜像仅 1 条 `bl`，未见其他引用）。

**⇒ 「源级名（闭包 #N in 哪个函数）」判定：未证实（结构性不可得）**，依据：
1. `LC_SYMTAB` 3263 条 nlist 仅 2 条有地址（全是 import），本地符号全被 strip；`closure #N in F` 只存在于本地 mangled 符号（`$s10txt_reader…fU_` 之类）。
2. 全镜像**字节串扫描**：`b'$s10txt_reader'` 出现 **0** 次、`b'$s11txt_reader'` **0** 次（`$s10` 共 820 次，全属 Foundation/SwiftUI 等外部模块）⇒ 本 app 模块**没有任何字面 mangled 名**（所有类型引用都是描述符/符号引用），闭包名更没有。
3. `__swift5_capture` 的 `TargetCaptureDescriptor` 只记「捕获类型 + 元数据源 + 绑定」，**不含闭包自身名字**（逐字读 `0x100abf8f4`/`0x100abf904`/`0x100ac01f0` 已确认）。
⇒ 能给出的是**锚点身份**（唯一可验证的等价命名）：**「`Task { }` 体闭包，唯一创建点 `0x10020dd28`（async 函数 `0x1002b87d4` 的 `0x1002b8aa0` 调用），捕获 {闭包 `0x1002c30a8` 的 AsyncFunctionPointer 记录 `0x100987c50`, 外层闭包盒（元数据 `0x100b2b320`）}，声明返回类型 `[BookTextSearchResult]`」**。若要拿「closure #N in F」字面串，只能回到带本地符号的原始 dSYM/未 strip 二进制。

## 二、B 线：`0x1002b78b0` 的元数据用途 —— `Swift.Array<BookTextSearchResult>` 的懒元数据（供 `SwiftUI.ForEach` 泛型实参）

### 2.1 所在函数与逐指令还原

`0x1002b78b0` 属 r176 函数 `0x1002b77c4..0x1002b7980`（size 0x1bc），`0x1002b78b0` 本身是 `bl 0x1000260c8`：

```asm
1002b7898:  adrp x21, 0x100b76000
1002b789c:  add  x21, x21, #0x60        ; 缓存槽 0x100b76060
1002b78a0:  adrp x22, 0x100984000
1002b78a4:  add  x22, x22, #0xf20       ; typeref 记录 0x100984f20
1002b78a8:  mov  x0, x21
1002b78ac:  mov  x1, x22
1002b78b0:  bl   0x1000260c8            ; ★ swift_getTypeByMangledName 型懒元数据（缓存+typeref）
1002b78b4:  mov  x23, x0                ; ★ x23 = 元数据（后面作为 x3 传给 ForEach.init）
1002b78b8:  mov  x0, #0x0
1002b78bc:  bl   0x100972824            ; _$s10Foundation4UUIDVMa  → x24 = UUID 元数据
1002b78c4:  mov  x0, #0x0
1002b78c8:  bl   0x1002c5a64            ; 元数据访问器 → BookTextSearchResultRow（见 §2.3）
```

**`0x100984f20` 记录全解**（8 B）：

```text
0x100984f20: 2c 84 0e 00 | 09 00 00 00     →  rel32 = +0x0e842c ; len = 9
namePtr = 0x100984f20 + 0xe842c = 0x100a6d34c（在 __swift5_typeref 的 mangled 名区）
0x100a6d34c: 53 61 79 02 c0 ae 0a 00 47  =  'S' 'a' 'y'  0x02 <rel32 0x000aaec0> 'G'
                 │  │  │     │              │
                 │  │  │     │              └─ 后续字节（下一条记录）
                 │  │  │     └─ 符号引用（indirect）：0x100a6d350 + 0x000aaec0 = 0x100b18210（GOT 槽）
                 │  │  └─ 'y' = 泛型实参开始
                 │  └─ 'a' = Swift.Array
                 └─ 'S' = Swift 模块
0x100b18210（GOT）→ 0x1009d9214 = BookTextSearchResult 的 StructDescriptor（flags 0x10051）
```

⇒ **`0x1002b78b0` 取到的元数据 = `Swift.Array<BookTextSearchResult>` = `[BookTextSearchResult]` 的元数据**（不是 UUID；UUID 是下一条 `0x1002b78bc`）。

**同一份记录在本镜像的另两处引用**（交叉验证）：
- `0x10020dea0`（Task 创建体，`x2 = futureResultType`）：同 `cache 0x100b76060` + `typeref 0x100984f20`。
- `0x1002b90a4`（`MainActor` 跳板 `Task.value`）：同样 `cache 0x100b76060` + `typeref 0x100984f20`。
⇒ 三处共享同一缓存槽，证实它是**同一个泛型类型 `[BookTextSearchResult]` 的元数据缓存**（`0x100b76060` = 「间接 typeref 缓存」在 `__DATA,__data` 内）。

### 2.2 该元数据的用途：`SwiftUI.ForEach<Data, ID, Content>` 的泛型实参

紧随其后（`0x1002b78f0..0x1002b795c`）：

| 地址 | 调用 | 解码 |
|---|---|---|
| `1002b78f0` | `bl 0x100029b60`（`lazyWitnessTable(cache, metaCache, typeref, conf)`） | cache `0x100b789a8`；x1=`0x100b76060`、x2=`0x100984f20`（即 `[BookTextSearchResult]`）；x3=`*(GOT 0x100b1cb68)` = **`_$sSayxGSksMc`**（`Array : Sequence` 一致性）→ 见证表 |
| `1002b790c` | `bl 0x100026200` | cache `0x100b789a0`；x1 = `0x1002c5a64`（访问器）；x2 = `0x100987f48` = 一致性描述符：`BookTextSearchResultRow : SwiftUI.View`（协议槽 `0x100b2b858` = `_$s7SwiftUI4ViewMp`） |
| `1002b792c` | `bl 0x100026200` | cache `0x100b789b0`；x1 = `0x1001da4e4`（访问器）；x2 = `0x100982cf8` = 一致性描述符：`BookTextSearchResult : Identifiable`（协议槽 `0x100b27598` = `_$ss12IdentifiableMp`） |
| `1002b795c` | `bl 0x100974264` | `_$s7SwiftUI7ForEachVAA7Element_2IDQZRs_AA4ViewR0_s12IdentifiableADRpzrlE_7contentACyxq_q0_Gx_q0_AIctcfC` = `SwiftUI.ForEach.init(_:content:)`（`Data: RandomAccessCollection, ID: Hashable, Content: View, Element: Identifiable`） |

调用前实参：`x2 = x20`（`0x100b2b528` 盒）、`x3 = x23 = [BookTextSearchResult]` 元数据、`x4 = x24 = Foundation.UUID` 元数据、`x5 = x25`（访问器 `0x1002c5a64` 返回值）、`x6 = x21`（Array:Sequence 见证表）、`x7 = x22`（View 一致性）、x8（栈）= `BookTextSearchResult : Identifiable` 一致性。

⇒ **`0x1002b78b0` = 为 `ForEach<[BookTextSearchResult], UUID, BookTextSearchResultRow>` 取 `Data` 的泛型实参元数据 `[BookTextSearchResult]`**；同函数内 `0x1002b78bc` 取 `Foundation.UUID` 元数据作为 `ID` 的泛型实参（`BookTextSearchResult.ID == UUID`），`x25` 取 `BookTextSearchResultRow` 作为 `Content`。补证 17 §五-8 的「`bl 0x100972824` = `Foundation.UUID.Ma`」**同址复核成立**，但那是 `0x1002b78bc`，不是 `0x1002b78b0`；`0x1002b78b0` 是 `lazyGetMeta`（`bl 0x1000260c8`）。

**该函数自身的身份佐证**（`0x1002b77ec`）：

```asm
1002b77e8:  mov  x0, #0x0
1002b77ec:  bl   0x1002acb1c            ; BookTextSearchView 元数据访问器（补证 18 §8.1 定名）
1002b77f8:  ldur x25, [x0, #-0x8]
1002b77fc:  ldr  x23, [x25, #0x40]      ; VWT+0x40 = size（整值临时）
1002b7824:  ldrsw x8, [x0, #0x40]       ; 元数据 +0x40 = 字段偏移向量（@State 属性）
1002b782c:  ldp  x9, x8, [x8]           ; 读该 @State（16 B）
1002b7838/40: lazyGetMeta(cache 0x100b787d0, typeref 0x100987c38)
1002b7850:  bl   0x1009740e4            ; SwiftUI.State.wrappedValue
```

`0x100987c38` 记录：`rel +0xa1c98, len 0x10` → `namePtr = 0x100a298d0`，字节 `02 97 27 0f 00 79 53 61 79 02 36 e9 0e 00 47 47`：首字节 `0x02`（符号引用）→ `0x100a298d1 + 0x000f2797 = 0x100b1c068`（GOT，绑定 `_$s7SwiftUI5StateVMn` = `SwiftUI.State` 的 nominal 描述符）＋ `79`('y'=泛型实参) + `53 61 79 02 …`（`Array` + 符号引用 → 同一 `0x100b18210` → `BookTextSearchResult`）⇒ **`SwiftUI.State<[BookTextSearchResult]>`**。

⇒ `0x1002b77c4` = 一个读取 `@State [BookTextSearchResult]`、遍历渲染 `BookTextSearchResultRow` 的 SwiftUI `View` 视图体（`BookTextSearchView` 的 `.body` 或同类视图构建器）。**这是「推断」，依据是它首条调用即取 `BookTextSearchView` 元数据 + 读其 `@State` + 构 `ForEach`**（未被符号名直接证实，见未证实）。

## 三、更正（对被本轮推翻/订正的旧结论）

1. **更正补证 18 §8.2（末段结论）**：该段把两枚闭包盒的 `__swift5_capture` 描述符（`0x100abf8f4`/`0x100abf904`）读出的「1 个捕获类型 = `[BookTextSearchResult]`」据此写成「**该 Task 的闭包捕获类型 = `[BookTextSearchResult]`（1 个捕获）**」。本轮按 §1.2/§1.4 的实际写槽指令核对，**该结论不成立**：
   - 盒实例实写两字：`0x10020de94 stp x22, x19, [x0, #0x10]`（`x22` = 实参 3 = `0x100987c50` 记录指针、`x19` = 实参 4 = 外层闭包盒 `0x100b2b320` 实例）；销毁函数 `0x10024d140` 对 `+0x18` 做 `swift_release`（对象）、对 `+0x10` 只做非空判定；`0x10024c0e4` 无条件 `swift_release([x20,#0x18])`。两槽都是 **8 字节指针**，而 `[BookTextSearchResult]`（Array）也是 8 字节——但**槽内实际值不是数组，而是记录指针/盒指针**（`0x100987c50`、`0x100b2b320` 实例）。
   - 因此更准确的口径（本轮结论）：`0x100abf8f4`/`0x100abf904` 描述的「1 个捕获类型 `[BookTextSearchResult]`」与盒的**实写槽值类型不一致**；`[BookTextSearchResult]` 在整条链上是 **Task 的返回类型**（`futureResultType`，`0x10020dea0` 与 `0x1002b90a4` 两处共享 `cache 0x100b76060 / typeref 0x100984f20`），而不是盒里的捕获值。**对该描述符语义的最终定性见「未证实 1」**（`TargetCaptureDescriptor` 的「capture type」是否就是捕获槽的运行时类型，本轮未在 Swift ABI 头文件里逐字核完）。
2. **更正补证 18 §4.2/§8.3 关于 `+0x18` 的定性**：`0x100b29098` 的 `+0x18` = `0x10024d140` 已确认（不变）；`0x100b29070` 的 `+0x18` = `0x10024d7f4` → **`0x10024c0e4`（本轮读通，size 0x24）**，是「无条件释放 `[x20,#0x18]` + `swift_deallocObject(x20, 0x20, 7)`」的销毁函数 ⇒ 补证 18 §六-8 闭合。两销毁函数的差异（是否判 `+0x10`）记于此，供后续核对两分支的捕获类型差异来源。
3. **补证 18 §8.3 的猜测 (a)/(b) 作废**：它推测「`+0x10` 槽里放的是 async 上下文而非闭包上下文」「可能整体不是标准闭包上下文」—— 本轮证实：**是标准闭包上下文（`MetadataKind 0x400` + 捕获描述符 + 销毁函数 + `swift_allocObject(0x20,7)`），`+0x10`/`+0x18` 就是两个 8 字节捕获槽**，分别放「被调闭包的 AsyncFunctionPointer 记录指针」与「外层闭包盒指针」；`+0x08 = 0x10` 是捕获起始偏移（三枚盒 `0x100b29098`/`0x100b29070`/`0x100b2b320` 均如此）。
4. **补证 18 §六-5（`0x10096f8c8` 慢路未读全）** 本轮未涉及；不改。

## 四、未证实 / 待验证

1. **`__swift5_capture` 描述符声明类型与盒内实写值不一致的最终解释**：`0x100abf8f4` / `0x100abf904`（两枚 Task 闭包盒）都声明 `NumCaptureTypes = 1, NumMetadataSources = 0, NumBindings = 0`，类型 = `[BookTextSearchResult]`（自相对指针 → `0x100a1ceb0` 附近，与补证 18 §8.2 的 `0x100a1ceac` 差 4 B，需重新对齐基址逐字节核）。而盒内两槽实际是「记录指针 + 盒指针」。本轮**未**在 Swift ABI 头文件（`Metadata.h` 的 `TargetCaptureDescriptor`）里逐字核「capture types 就是槽的运行时类型」这一点，因此**不写死**是「编译器的反射描述（非槽类型）」还是「我的槽位/偏移理解有误」。**下一步**：拉 `swift/include/swift/ABI/Metadata.h` 的 `TargetCaptureDescriptor` 定义 + `docs/ABI/` 的 closure context 一节，并核对 `0x100a1ceb0` 处 mangled 名的首字节（可能不是 `[BTSR]` 而是 `@Sendable () async -> [BTSR]` 的函数类型）。
2. **`0x100223398` 未展开**（闭包体 `0x1002b9014` 的调用目标，4 参 + `w4=200`；很可能是搜索/取结果的方法，如 `Book.search(…)`；本轮未读其体，故不定名）。
3. **函数 `0x1002b87d4`（size 0x404）的源码语义名未定**：已知是 async 函数、读 `Task.isCancelled`、取 `Book`/`BookTextSearchView` 元数据、读 SwiftUI `State.wrappedValue`、分配闭包盒 `0x100b2b320`、调 Task 创建体 `0x10020dd28`、存 `Task` 到 `+0xb0`、取 `MainActor.shared` 存 `+0xb8`、含 `if #available(iOS 18,*)` 分支。**无符号名可证**（mangled 名 0 次出现）。下一步可查它是否被某个 vtable/协议见证引用（`r213_idx` 反查引用点），若被 `BookTextSearchView` 的成员方法表引用则可间接归类。
4. **`0x1002b77c4` 是否就是 `BookTextSearchView.body.getter` 未证实**（推断依据：首调用取 `BookTextSearchView` 元数据 + 读 `@State` + 建 `ForEach<[BookTextSearchResult], UUID, BookTextSearchResultRow>`）。可反查 `BookTextSearchView` 的 `View.body` 协议见证表项来确认。
5. **`0x1002b78b0` 之后的 `lazyWitnessTable` 语义**：`0x100029b60(cache, metaCache, typeref, *(GOT 0x100b1cb68)=_$sSayxGSksMc)` 取到的是 `Array : Sequence` 见证表；而 `ForEach.init` 的形参要求 `Data : RandomAccessCollection`（`_$sSayxGSkR…`? 不确定）。二者关系（是否经派生一致性/运行时 `swift_getWitnessTable` 转换，或该见证表实为 `RandomAccessCollection`）**未证实**。
6. **`0x100168cc4` 之后 `x0 = x22+0x10` 的用途**（尾跳给 `0x1002c30a8` 的 `x0` 并非盒而是 ctx+0x10；`0x1002c30a8` 里 `mov x19, x0` 又被存进 `x22+0x10`）—— 未在 Swift async ABI 层逐字核（属「async 上下文内的『返回槽/续体指针』」推断）。
7. **`0x1002c30a8` 读出 5 个字 vs 捕获描述符声明 4 个捕获类型**（`0x100ac01f0` NumCaptureTypes = 4，但代码 `ldp x21,x23,[x20,#0x10]` + `ldp x24,x25,[x8]` + `ldr x26,[x20,x9]` 取 5 个）—— 第 5 个可能是「变长尾（额外 inhabitation 补齐区）」或「4 捕获之一为 16 B」；未证实。

## 五、证据索引（本轮，可复核）

| 主题 | 地址 | 关键原文 / 事实 |
|---|---|---|
| 盒 `0x100b29070` 销毁 | `0x10024d7f4` → `0x10024c0e4` | `10024c0ec ldr x0,[x20,#0x18]` / `10024c0f0 bl swift_release` / `10024c0f8 w1=#0x20 w2=#7` / `10024c104 b swift_deallocObject` |
| 盒 `0x100b29098` 销毁 | `0x10024d140` | `10024d148 ldr x8,[x20,#0x10]; cbz` / `10024d150 ldr x0,[x20,#0x18]; bl swift_release` / `b swift_deallocObject(0x20,7)` |
| Task 入口记录（两分支同目标） | `0x100984f18` / `0x100984f28` | 两记录 rel 差 0x10、均 → `0x10024d0d0`；aux = 0x20 |
| async 入口前转 | `0x10024d0d0`（size 0x70） | `orr x29,#0x1000000000000000`；`ldp x21,x20,[x20,#0x10]`；`ldr w0,[x23,#4]`→`swift_task_alloc(0x30)`；`stp x22,0x1000c63ac,[x0]`；`br 0x100168cc4` |
| 子上下文记录 | `0x100984f10` | `rel=-0x081c24c aux=0x30` → `0x100168cc4`(r176 起点 size 0x60) |
| 二段前转 | `0x100168cc4` | `ldp w8,w0,[x1]`(记录 `0x100987c50`) → `x1 = 0x1002c30a8`；`swift_task_alloc(0x20)`；`stp x22,0x100168d24,[x0]`；`br x1` |
| 真·闭包 | `0x1002c30a8`（size 0xc0） | `bl 0x1001bf3b0`(Book.Ma)；`ldp x21,x23,[x20,#0x10]`；`ldr x26,[x20,x9]`；`b 0x1002b8ff4` |
| 挂起入口 | `0x1002b8ff4`（0x20 B） | `str x0,[x22,#0x10]`; `stp x3,x4,[x22,#0x18]`; `stp x5,x6,[x22,#0x28]`; `b 0x100977114 (swift_task_switch)`，续点 `0x1002b9014` |
| 闭包体 | `0x1002b9014`（0x40 B） | `ldp x0,x1,[x22,#0x18]`；`ldp x2,x3,[x22,#0x28]`；`mov w4,#0xc8`；`bl 0x100223398`；`str x0,[x20]` |
| MainActor 跳板 | `0x1002b9054`（0x94 B，记录 `0x100987c58` aux 0x30） | `bl MainActor.Ma` / `MainActor.shared` / `lazyGetMeta(cache 0x100b76060, typeref 0x100984f20)` / `b Task.value` |
| Task 创建体唯一调用 | `0x1002b8aa0` | `x0=0,x1=0(String? = nil),x3=0x100987c50,x4=box`；`str x0,[x22,#0xb0]`；`MainActor.shared`→`+0xb8`；`bl 0x10096f8c8(2,18,0,0)` |
| 外层闭包盒元数据 | `0x100b2b320` | `0x400 / 0x10 / 0x100ac01f0 / 0x1002c3284 / 0`；捕获描述符 `NumCaptureTypes=4` |
| `[BookTextSearchResult]` 元数据 | cache `0x100b76060` + typeref `0x100984f20` | `0x100a6d34c` = `Say` + 符号引用 → `0x100b18210` → `0x1009d9214`(BookTextSearchResult)；三处引用：`0x10020dea0` / `0x1002b78b0` / `0x1002b90b4` |
| `ForEach` 实参 | `0x1002b78f0..0x1002b795c` | `0x100029b60`(conf `_$sSayxGSksMc`) / `0x100026200`(conf `0x100987f48` = `BookTextSearchResultRow : View`；`0x100982cf8` = `BookTextSearchResult : Identifiable`) / `bl 0x100974264` = `SwiftUI.ForEach.init(_:content:)` |
| `State` 引用 | cache `0x100b787d0` + typeref `0x100987c38` | `02 …`(→`0x100b1c068`=`$s7SwiftUI5StateVMn`)+`y`+`Say`+…⇒ `SwiftUI.State<[BookTextSearchResult]>`；`bl 0x1009740e4` = `State.wrappedValue` |
| 一致性描述符解码 | `0x100987f48` / `0x100982cf8` | `+0x00` 间接槽 `0x100b2b858`=`_$s7SwiftUI4ViewMp` / `0x100b27598`=`_$ss12IdentifiableMp`；`+0x04` → `0x1009da430`(BookTextSearchResultRow) / `0x1009d9214`(BookTextSearchResult) |
| 字面 mangled 名扫描 | 全镜像 | `b'$s10txt_reader'`=0，`b'$s11txt_reader'`=0；`b'txt_reader'`=120（多为 objc/元数据名字域） |

**本轮脚本**（`/tmp/txtr/`）：`r236_util.py`（二进制/UTF 读、r176 边界、`Asm` 惰性二分读 full.asm，避免 2.4M 行全载入 OOM）、`r236_annot.py`（adrp/add 折叠 + stubmap/NOTE 注释 + 立即数目标），配合既有 `r172_symref.py`（typeref/一致性描述符/槽解码）。

