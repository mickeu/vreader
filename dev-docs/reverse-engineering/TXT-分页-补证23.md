# TXT 分页 补证 23：捕获 #3（needle String）上游链路闭合 + `0x1002b5c40` 的 `w2` = `_userSubmittedSearch` 置位开关

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次**：第 276 轮（草稿，施工中，⌛ 后续节持续追加）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）+ `bisect`（`r276_fn.py`）。

## 结论速览

| 补证 22 未证实项 | 本轮结论 | 关键证据 |
|---|---|---|
| **B.** 捕获 #3 = `(ctx+0x68, ctx+0x70)` 的上游 | **闭合**：= `needle.trimmingCharacters(in: .whitespacesAndNewlines)`；生成于 `0x1002b5db4`，写入闭包箱 `0x1002b5f74`，经 `0x1002c2e38` 的 `ldp x24,x25,[x8]` 送到 `0x1002b8738` 的 `x4:x5` | `1002b5db4 bl 0x100975638 $sSy10FoundationE18trimmingCharacters2inSSAA12CharacterSetV_tF`；`1002b5f74 stp x28, x27, [x8]`（`x8 = 箱 + alignUp(0x20+Size,8)`）；`1002c2e8c ldp x24, x25, [x8]`；`1002b8750 stp x4, x5, [x22, #0x68]` |
| **A.** `0x1002b5c40` 的 `w2` 语义 | **闭合**：`w2 & 1` 非 0 ⇒ `BookTextSearchView._userSubmittedSearch = true`（字段 #20，`State<Bool>`）；`w2 & 1 == 0` ⇒ 该 State 不写 | `1002b5c64 stur w2,[x29,#-0xa4]`（唯一读点 `1002b5e28 ldur w8,[x29,#-0xa4]`）→ `1002b5e2c tbz w8,#0x0,0x1002b5e70` → `1002b5e70` 之后跳过 `1002b5e30..1002b5e6c`（写字段 #20 = true） |
| **A.** 3 个调用点身份 | **部分闭合**（3 处所在函数 + 各自的 needle 来源 + 上游 API 已定，见 §二） | 见 §二 表 |

---

## 一、B 线：捕获 #3 = 修剪后的 needle String（闭合）

### 1-1 全链一眼图

```text
调用者（§二）──(x0:x1 = 未修剪的 String, w2 = userSubmitted)
   │
0x1002b5c40  (BookTextSearchView 的方法；x20 = swiftself = 视图值)
   ├ 1002b5c64  stur  w2, [x29, #-0xa4]           ; w2 落栈（§三 用它）
   ├ 1002b5d24  ldrsw x8, [x21, #0x54]            ; 字段索引 17 = _searchTask
   ├ 1002b5d28..2c  ldp x9, x8, [视图 + off]      ; 取 State<Task<Void,Never>?> 16 B
   ├ 1002b5d58  bl 0x1009740e4                    ; State.wrappedValue.getter
   ├ 1002b5d5c  ldur x20, [x29, #-0x78]           ; Optional 第 1 字（Task 句柄）
   ├ 1002b5d60  cbz  x20, 0x1002b5d90             ; 非 nil → 1002b5d84 bl 0x1009750bc Task.cancel()
   │                                              ;          → 1002b5d8c swift_release
   ├ 1002b5d90  stp  x28, x27, [x29, #-0x68]      ; 入参 String（x28 = 低字, x27 = 高字）→ 栈
   ├ 1002b5d98  bl 0x100971eac                    ; CharacterSet.whitespacesAndNewlines（x8 = x25 间接返回）
   ├ 1002b5db4  bl 0x100975638                    ; ★ String.trimmingCharacters(in:) → x0:x1
   ├ 1002b5db8  mov x28, x0 / 1002b5dbc mov x27, x1   ; ★ x28:x27 = 修剪后的 needle
   ├ 1002b5e1c..e20 修尾（CharacterSet 销毁：ldr x8,[x22,#0x8]; blr x8）
   ├ 1002b5e1c ubfx x8, x27, #56, #4 / and x9, x28, #0xffffffffffff
   │             tst x27, #0x2000000000000000 / csel / cbz x8, 0x1002b5fb0   ; 空串判定（smol 长度）
   ├ 非空：1002b5de4 ldrsw x8, [x21, #0x5c]       ; 字段 19 = _searchedQuery（State<String>）→ = 修剪后的 needle
   │      1002b5e28 ldur w8, [x29, #-0xa4] ; tbz w8, #0x0, 0x1002b5e70
   │      1002b5e30 ldrsw x8, [x21, #0x60]        ; 字段 20 = _userSubmittedSearch（State<Bool>）→ 仅 w2&1 时置 true
   │      1002b5e70 ldrsw x8, [x21, #0x4c]        ; 字段 15 = _isSearching（State<Bool>）→ 无条件置 true
   │      1002b5eb0..ed0  建 (any Actor)? = .none（storeEnumTagSinglePayload tag=1）
   │      1002b5f28..f54  建闭包箱：swift_allocObject(size = alignUp(0x20+Size,8)+0x10)
   │      1002b5f5c stp x20, x19, [x0, #0x10]     ; 箱+0x10 = (MainActor.shared, MainActor:Actor 见证表)
   │      1002b5f6c bl 0x10002962c                 ; initializeWithTake(箱+0x20, 视图值副本)
   │      1002b5f74 stp x28, x27, [x8]            ; ★★ 箱 + alignUp(0x20+Size,8) = 修剪后的 needle String
   │      1002b5f7c add x3, x3, #0xc30             ; AF 记录 0x100987c30 → 0x1002c2e38, aux 0x20
   │      1002b5f90 bl 0x1000c8334                 ; swift_task_create_common（x4 = 箱）
   └ 空串：1002b5fb0..6098 → _results = [] / _isSearching = false / _searchedQuery = "" / _userSubmittedSearch = false
   │
0x1002c2e38  （闭包体，x20 = 上一行的箱；AF 记录 0x100987c30，aux 0x20）
   ├ 1002c2e84  ldp  x21, x23, [x20, #0x10]        ; → 被调 x1:x2 = (MainActor.shared, 见证表)
   ├ 1002c2e8c  ldp  x24, x25, [x8]               ; ★ x8 = x20 + alignUp(0x20+VWT.Size, 8) → 被调 x4:x5 = 捕获 #3
   ├ 1002c2e94  ldr  w0, [x8, #0xc2c]              ; = 0x110 = 0x1002b8738 的 async ctx 大小
   ├ 1002c2e98  bl   0x1009770c0                    ; swift_task_alloc
   ├ 1002c2eac  stp  x22, x9, [x0]                 ; (parent ctx, 0x1000c63ac)
   ├ 1002c2eb0  add  x3, x20, x26                  ; x3 = 箱+0x20（视图值）
   ├ 1002c2eb4..c8 x0=x19 / x1=x21 / x2=x23 / x4=x24 / x5=x25
   └ 1002c2ee4  b    0x1002b8738
   │
0x1002b8738  （async 入口）
   ├ 1002b8750  stp x4, x5, [x22, #0x68]           ; ★★ ctx+0x68/+0x70 = 捕获 #3 = 修剪后的 needle
   └ 1002b8754  str x3, [x22, #0x60]               ; ctx+0x60 = &self（视图值的箱内地址）
```

### 1-2 逐条证据（地址 / 原文 / 中文解释）

**（1）`0x1002b5db4` —— needle 在这里被修剪**

```text
1002b5d90  stp  x28, x27, [x29, #-0x68]     ; 入参 String 落栈（x28 = 低字、x27 = 高字，见 1002b5c68/c6c）
1002b5d94  mov  x8, x25                     ; CharacterSet 间接返回槽
1002b5d98  bl   0x100971eac                 ; IMPORT $s10Foundation12CharacterSetV22whitespacesAndNewlinesACvgZ
1002b5d9c  bl   0x1000282d0                 ; 同名 thunk（CharacterSet 值通道）
1002b5da0  mov  x2, x0
1002b5da4  adrp x1, 0x100b1c000
1002b5da8  ldr  x1, [x1, #0x938]            ; [0x100b1c938] _$sSSN = Swift.String 元数据
1002b5dac  sub  x20, x29, #0x68             ; swiftself = 入参 String 的栈副本
1002b5db0  mov  x0, x25
1002b5db4  bl   0x100975638                 ; ★ $sSy10FoundationE18trimmingCharacters2inSSAA12CharacterSetV_tF
1002b5db8  mov  x28, x0                     ; ★ 返回值第 1 字
1002b5dbc  mov  x27, x1                     ; ★ 返回值第 2 字
```

中文解释：`0x100975638` 在 `stubmap.json` 里就是 `String.trimmingCharacters(in: CharacterSet) -> String`；它的两个返回值字立刻被放进 `x28/x27`，而这两个字正是稍后写进闭包箱的那对字（见（3））。
（附：`0x1000282d0` 是与 `0x100971eac` 配对的 CharacterSet 值通道 thunk，size 0x40；本轮只按「被 `bl` 于 CharacterSet 取值之后、其一输出作为 `x2`」记录，未单独立名。）

**（2）空串判定 = Swift 小字符串长度读法**

```text
1002b5e1c  ubfx x8, x27, #56, #4            ; x8 = 高字最高半字节（0xE = ASCII smol, 0xA = 非 ASCII smol）
1002b5e20  stp  x22, x20, [x29, #-0x80]     ; ★ (x22, x20) = (trim 结果低字, 高字) 存栈（后文 1002b0? 用到）
1002b5e24  and  x9, x22, #0xffffffffffff    ; 大串：低 48 位 = 长度
1002b5e28  tst  x20, #0x2000000000000000    ; bit61：0xE / 0xA 两个 smol 判别半字节都置位
1002b5e2c  csel x8, x9, x8, eq              ; bit61 == 0（大串）→ 用低 48 位；否则用半字节
1002b5e30  cbz  x8, 0x1002b5fb0             ; ★ 长度 == 0 → 「空 needle」分支
```

中文解释：这段就是 Swift 小字符串（smol）判空模板（判别半字节 0xE / 0xA 见任务书「关键 ABI」，位 `0x2000000000000000` = 半字节 bit1）。⇒ **捕获 #3 可能是空串**，但空串走的是 `0x1002b5fb0` 分支、**根本不会创建 Task**（`0x1002b5f90` 只在非空分支），所以下游 `0x1002b8738` 拿到的 needle **非空**。

**（3）`0x1002b5f74` —— 修剪结果写进闭包箱**

```text
1002b5f28  ldur x8, [x29, #-0x88]       ; BookTextSearchView 的 VWT（1002b5c7c ldur x8,[x0,#-8] 存下的）
1002b5f2c  ldrb w8, [x8, #0x50]         ; VWT.flags（低 8 位对齐掩码）
1002b5f30  add  x9, x8, #0x20
1002b5f34  bic  x22, x9, x8             ; x22 = alignUp(0x20, align) = 0x20（值区起点）
1002b5f38  add  x9, x24, x22            ; x24 = VWT.Size（1002b5c84 ldr x24,[x8,#0x40]）
1002b5f3c  add  x9, x9, #0x7
1002b5f40  and  x25, x9, #0xfffffffffffffff8   ; x25 = alignUp(0x20 + Size, 8)
1002b5f44  adrp x0, 0x100b2b000 / add x0, x0, #0x2f8   ; 闭包箱类型元数据
1002b5f4c  add  x1, x25, #0x10          ; size = x25 + 0x10
1002b5f50  orr  x2, x8, #0x7
1002b5f54  bl   0x100976ca0             ; IMPORT swift_allocObject
1002b5f58  mov  x24, x0                 ; x24 = 箱
1002b5f5c  stp  x20, x19, [x0, #0x10]   ; 箱+0x10 = (MainActor.shared, MainActor : Actor 见证表)
1002b5f60  add  x1, x0, x22             ; dst = 箱+0x20
1002b5f64  mov  x0, x26                 ; src = 视图值副本（1002b5ee0 ldur x26,[x29,#-0x80]）
1002b5f68  mov  x2, x21                 ; BookTextSearchView 元数据
1002b5f6c  bl   0x10002962c             ; VWT[0x20] = initializeWithTake(dst=箱+0x20, src=视图副本)
1002b5f70  add  x8, x24, x25            ; 箱 + x25
1002b5f74  stp  x28, x27, [x8]          ; ★★ 箱 + alignUp(0x20+Size,8) = 修剪后的 needle String（16 B）
1002b5f78  adrp x3, 0x100987000
1002b5f7c  add  x3, x3, #0xc30          ; ★ AF 记录 0x100987c30（→ 0x1002c2e38, aux 0x20）
1002b5f80  mov  x0, #0x0
1002b5f84  mov  x1, #0x0
1002b5f88  mov  x2, x23                 ; (any Actor)? = .none（1002b5eb0..ed0 造出来的）
1002b5f8c  mov  x4, x24                 ; context = 箱
1002b5f90  bl   0x1000c8334             ; swift_task_create_common（内联体）
```

（`x28/x27` 到此刻未被改写：`1002b5db8/dbc` 写入后，中间只有 `1002b5e24 and x9,x22,...`、`1002b5e2c csel x8,...` 这类不碰 x28/x27 的指令；`1002b5f34 bic x22,...`、`1002b5f40 and x25,...` 也与他俩无关。）

**（4）`0x1002c2e38` 如何把这两个字送进被调**

```text
1002c2e84  ldp  x21, x23, [x20, #0x10]  ; x1:x2 = 箱+0x10 = (MainActor.shared, 见证表)
1002c2e88  add  x8, x20, x8             ; x8 = 箱 + alignUp(0x20 + Size, 8)（1002c2e64..e80 算出来）
1002c2e8c  ldp  x24, x25, [x8]          ; ★★ x4:x5 = 箱尾 = 修剪后的 needle
1002c2eb0  add  x3, x20, x26            ; x3 = 箱 + alignUp(0x20, align) = &视图值
1002c2ec4  mov  x4, x24
1002c2ec8  mov  x5, x25
1002c2ee4  b    0x1002b8738
```

（`1002c2e58 mov x19, x0` = 闭包入参，原样转给被调 `x0`；`1002c2e2e38` 自己不读 x0。`x26 = (flags+0x20)&~flags = 0x20`，与创建侧 `x22` 同一个公式。）

**（5）`0x1002b8738` 落进 async ctx，`0x1002b87d4` 再搬进下一个 Task 的箱**

```text
1002b8750  stp x4, x5, [x22, #0x68]     ; ★ 捕获 #3 → async ctx +0x68 / +0x70
1002b8754  str x3, [x22, #0x60]         ; &self → async ctx +0x60
...（续体 0x1002b87d4，补证 22 §A-7）
1002b898c  ldp x26, x9, [x22, #0x70]    ; 读回 ctx+0x70 / 已被配对读
1002b8990  ldr x8, [x22, #0x68]
1002b8994  stp x8, x9, [sp, #0x8]       ; → 之后 1002b8a70 stp x9, x26, [x8]（= box + x21）
```

⇒ 「捕获 #3」在 `0x1002c30a8` 那一层仍是同一对字（补证 22 §A-7 已记），本轮把它的**内容**钉死为 `trimmingCharacters(in: .whitespacesAndNewlines)` 的返回值。

### 1-3 唯一性核对（防止还有第二个 needle 来源）

- AF 记录 `0x100987c28`（→ `0x1002b8738`, aux 0x110）的**唯一**物化点：全 binary 里只有 `1002c2e94 ldr w0, [x8, #0xc2c]` 命中（`rg -n '#0xc2c\b' full.asm` 共 10 条，其余 9 条都是 `add x?, x?, #0xc2c`，逐条看过 adrp 页：`0x1000a0000 / 0x10011f000 / 0x1009d9000 / 0x100322000 / 0x10055c000 / 0x1005ac000 / 0x10087f000`，**没有** 0x100987000 页）。⇒ `0x1002b8738` 只从这个闭包进入。
- `0x1002c2e38`（AF 记录 `0x100987c30`）的物化：`adrp_index.txt` 命中 `1002b5f7c 100987000 c30 add 100987c30` —— 全 binary 仅一处 ⇒ 这个 Task 闭包只在 `0x1002b5c40` 里造。

（草稿完：§二 三调用点身份、§三 w2、§四 更正、§五 未证实 继续追加。）
