# TXT 分页 补证 23：捕获 #3（needle String）上游链路闭合 + `0x1002b5c40` 的 `w2` = `_userSubmittedSearch` 置位开关 + 3 个调用点身份

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次**：第 276 轮（2025-12-19 02:14–03:1x LCL）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）+ `bisect`（本轮 `r276_fn.py`）。
**主攻**：补证 22「未证实」节 A / B 两件，均收口。

## 结论速览

| 补证 22 未证实项 | 本轮结论 | 关键证据（地址 / 原文） |
|---|---|---|
| **B.** 捕获 #3 = `(ctx+0x68, ctx+0x70)` 的上游 | **闭合**：= `needle.trimmingCharacters(in: .whitespacesAndNewlines)`；在 `0x1002b5db4` 生成，`0x1002b5f74` 写进闭包箱，经 `0x1002c2e38` 的 `ldp x24,x25,[x8]` 送到 `0x1002b8738` 的 `x4:x5` | `1002b5db4 bl 0x100975638 $sSy10FoundationE18trimmingCharacters2inSSAA12CharacterSetV_tF`；`1002b5f74 stp x28, x27, [x8]`；`1002c2e8c ldp x24, x25, [x8]`；`1002b8750 stp x4, x5, [x22, #0x68]` |
| **A.** `0x1002b5c40` 的 `w2` 语义 | **闭合**：`w2 & 1 != 0` ⇒ `BookTextSearchView._userSubmittedSearch = true`；`== 0` ⇒ 不写该 State（只在 `w2&1` 时置位） | 唯一落栈 `1002b5c64 stur w2,[x29,#-0xa4]`；唯一读点 `1002b5e28 ldur w8,[x29,#-0xa4]` → `1002b5e2c tbz w8,#0x0,0x1002b5e70`；被闸住的 `1002b5e30..6c` 写字段 #20（`_userSubmittedSearch`，`State<Bool>`） |
| **A.** 3 个调用点身份 | **闭合（3/3）**：① `0x1002b1158` = fn `0x1002b0c20`「套用 `initialQuery`」；② `0x1002b6c20` = fn `0x1002b6b54`，挂 `.onSubmit(of: .text)` 动作；③ `0x1002ba6c0` = fn `0x1002ba140`，async「应用编辑」流程的续体 | 见 §三 |

---

## 一、B 线：捕获 #3 = 修剪后的 needle String（闭合）

### 1-1 全链一眼图

```text
调用者（§三）──(x0:x1 = 未修剪的 String, w2 = userSubmitted)
   │
0x1002b5c40  (BookTextSearchView 的方法；x20 = swiftself = 视图值)
   ├ 1002b5c64  stur  w2, [x29, #-0xa4]           ; w2 落栈（§二 用它）
   ├ 1002b5d24  ldrsw x8, [x21, #0x54]            ; 字段索引 17 = _searchTask
   ├ 1002b5d58  bl 0x1009740e4                    ; State<Task<Void,Never>?>.wrappedValue.getter
   ├ 1002b5d5c  ldur x20, [x29, #-0x78]           ; Optional 第 1 字（Task 句柄）
   ├ 1002b5d60  cbz  x20, 0x1002b5d90             ; 非 nil → 1002b5d84 bl 0x1009750bc Task.cancel()
   ├ 1002b5d90  stp  x28, x27, [x29, #-0x68]      ; 入参 String（x28 = 低字, x27 = 高字）→ 栈
   ├ 1002b5d98  bl 0x100971eac                    ; CharacterSet.whitespacesAndNewlines（x8 = x25 间接返回）
   ├ 1002b5db4  bl 0x100975638                    ; ★ String.trimmingCharacters(in:) → x0:x1
   ├ 1002b5db8  mov x28, x0 / 1002b5dbc mov x27, x1   ; ★ x28:x27 = 修剪后的 needle
   ├ 1002b5e24  and x9, x22, #0xffffffffffff / 1002b5e28 tst x20, #0x2000000000000000 / csel
   ├ 1002b5e30  cbz  x8, 0x1002b5fb0              ; 空串判定（smol 长度模板）→ 空串走 reset 分支，不建 Task
   ├ 非空：1002b5de4 ldrsw x8, [x21, #0x5c]       ; 字段 19 = _searchedQuery（State<String>）= 修剪后的 needle
   │      1002b5e2c tbz  w8, #0x0, 0x1002b5e70    ; w2 闸门（§二）
   │      1002b5e70 ldrsw x8, [x21, #0x4c]        ; 字段 15 = _isSearching（State<Bool>）→ 无条件置 true
   │      1002b5eb0..ed0  建 (any Actor)? = .none（storeEnumTagSinglePayload tag=1）
   │      1002b5f54 bl 0x100976ca0                 ; swift_allocObject(闭包箱, size = alignUp(0x20+Size,8)+0x10)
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
1002b5d9c  bl   0x1000282d0                 ; 值通道 thunk（size 0x40，CharacterSet 传递用）
1002b5da0  mov  x2, x0
1002b5da4  adrp x1, 0x100b1c000
1002b5da8  ldr  x1, [x1, #0x938]            ; [0x100b1c938] _$sSSN = Swift.String 元数据
1002b5dac  sub  x20, x29, #0x68             ; swiftself = 入参 String 的栈副本
1002b5db0  mov  x0, x25
1002b5db4  bl   0x100975638                 ; ★ $sSy10FoundationE18trimmingCharacters2inSSAA12CharacterSetV_tF
1002b5db8  mov  x28, x0                     ; ★ 返回值第 1 字
1002b5dbc  mov  x27, x1                     ; ★ 返回值第 2 字
```

中文解释：`0x100975638` 在 `stubmap.json` 里就是 `String.trimmingCharacters(in: CharacterSet) -> String`（IMPORT 名原文见上）。它的两个返回值字立刻放进 `x28/x27`，而这两个字正是稍后写进闭包箱的那对字（见（3））。中间 `1002b5dc0..e18` 只做 CharacterSet 临时值销毁（`ldr x8,[x22,#0x8]; blr x8`，VWT[0x08] = destroy），不碰 `x28/x27`。

**（2）空串判定 = Swift 小字符串长度读法**

```text
1002b5e1c  ubfx x8, x27, #56, #4            ; 高字最高半字节（0xE = ASCII smol, 0xA = 非 ASCII smol）
1002b5e20  stp  x22, x20, [x29, #-0x80]     ; 修剪结果 (x22, x20) 另存一份（非空分支做值来源）
1002b5e24  and  x9, x22, #0xffffffffffff    ; 大串：低 48 位 = 长度
1002b5e28  tst  x20, #0x2000000000000000    ; bit61：0xE / 0xA 两个 smol 判别半字节都置位
1002b5e2c  csel x8, x9, x8, eq              ; bit61 == 0（大串）→ 用低 48 位；否则用半字节
1002b5e30  cbz  x8, 0x1002b5fb0             ; ★ 长度 == 0 → 「空 needle」reset 分支
```

中文解释：这是 Swift 小字符串（smol）判空模板（判别半字节 0xE / 0xA、最高字 bit61 见任务书「关键 ABI」）。⇒ **空串不会创建 Task**（`0x1002b5f90` 只在非空分支），所以 `0x1002b8738` 拿到的 needle 一定非空。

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

**（4）`0x1002c2e38` 如何把这两个字送进被调**

```text
1002c2e84  ldp  x21, x23, [x20, #0x10]  ; x1:x2 = 箱+0x10 = (MainActor.shared, 见证表)
1002c2e88  add  x8, x20, x8             ; x8 = 箱 + alignUp(0x20 + Size, 8)（1002c2e64..e80 算出）
1002c2e8c  ldp  x24, x25, [x8]          ; ★★ x4:x5 = 箱尾 = 修剪后的 needle
1002c2eb0  add  x3, x20, x26            ; x3 = 箱 + alignUp(0x20, align) = &视图值
1002c2ec4  mov  x4, x24
1002c2ec8  mov  x5, x25
1002c2ee4  b    0x1002b8738
```

（`1002c2e58 mov x19, x0` = 闭包入参，原样转给被调 `x0`；`0x1002c2e38` 自己不读 x0。`x26 = (flags+0x20)&~flags = 0x20`，与创建侧 `x22` 同一公式；两侧偏移公式逐个对齐。）

**（5）`0x1002b8738` 落进 async ctx，`0x1002b87d4` 再搬进下一个 Task 的箱**

```text
1002b8750  stp x4, x5, [x22, #0x68]     ; ★ 捕获 #3 → async ctx +0x68 / +0x70
1002b8754  str x3, [x22, #0x60]         ; &self → async ctx +0x60
...（续体 0x1002b87d4，补证 22 §A-7）
1002b898c  ldp x26, x9, [x22, #0x70]    ; 读回 ctx+0x68/+0x70
1002b8990  ldr x8, [x22, #0x68]
1002b8994  stp x8, x9, [sp, #0x8]       ; → 之后 1002b8a70 stp x9, x26, [x8]（= box + x21）
```

⇒ 「捕获 #3」在下一层（`0x1002c30a8` 的箱）仍是同一对字（补证 22 §A-7 已记）；本轮把它的**内容**钉死为 `trimmingCharacters(in: .whitespacesAndNewlines)` 的返回值。

### 1-3 唯一性核对

- AF 记录 `0x100987c28`（→ `0x1002b8738`, aux 0x110）的**唯一**物化点：`rg -n '#0xc2c\b' full.asm` 共 10 条，其中只有 `1002c2e94 ldr w0, [x8, #0xc2c]` 落在 0x100987000 页；其余 9 条是 `add x?,x?,#0xc2c`，逐条看 adrp 页为 `0x1000a0000 / 0x10011f000 / 0x1009d9000 / 0x100322000 / 0x10055c000 / 0x1005ac000 / 0x10087f000`，**没有** 0x100987000。⇒ `0x1002b8738` 只从 `0x1002c2e38` 这一个闭包进入。
- `0x1002c2e38`（AF 记录 `0x100987c30`）的物化：`adrp_index.txt` 只有一条 `1002b5f7c 100987000 c30 add 100987c30` ⇒ 这个 Task 闭包只在 `0x1002b5c40` 里造。
- 另查 `adrp_index.txt` 与 `rg '100987ca0|100987ca4'`：无 adrp+add 命中；AF 记录 `0x100987ca0` 的 aux 由 `1002c4560 ldr w0,[x8,#0xca4]` 取（见 §三-3），与本链无关。

---

## 二、A 线（一）：`w2` = `_userSubmittedSearch` 置位开关（闭合）

### 2-1 `0x1002b5c40` 里用到的字段号 ↔ 名字（FieldDescriptor `0x100aa7314`，父描述符 `0x1009da400` = `BookTextSearchView`）

`r264_fields.py 1009da400` 原文（摘本轮用到的 6 条）：

```text
[12] flags=0x2  name=_results                typeptr=0x100a298d0 raw=02 97 27 0f 00 79 53 61 79 02 36 e9 0e 00 47 47
[15] flags=0x2  name=_isSearching            typeptr=0x1009eb240 raw=02 27 0e 13 00 79 53 62 47 ...
[17] flags=0x2  name=_searchTask             typeptr=0x100a5d3c8 raw=02 9f ec 0b 00 79 53 63 54 79 79 74 02 23 03 0c 00 47 53 67 47 00
[19] flags=0x2  name=_searchedQuery          typeptr=0x1009eb296 raw=02 d1 0d 13 00 79 53 53 47 ...
[20] flags=0x2  name=_userSubmittedSearch    typeptr=0x1009eb240 raw=02 27 0e 13 00 79 53 62 47 ...
```

字段偏移公式：`offset = [metadata + 0x10 + 4*index]`（偏移向量基址 `md+0x10`，已与补证 22 一致）。`0x1002b5c40` 里的 5 个 `ldrsw` 与上述编号逐一对上：

| 指令原文 | 立即数 | index = (imm-0x10)/4 | 字段名 | 本轮 lazyGetMeta 的 typeref 原文（`r251_typeref.py`） |
|---|---|---|---|---|
| `1002b5d24 ldrsw x8, [x21, #0x54]` | 0x54 | 17 | `_searchTask` | `0x10097be80` → `<State>yScTyyt<Never>GSgG` = `State<Task<Void, Never>?>` |
| `1002b5de4 ldrsw x8, [x21, #0x5c]` | 0x5c | 19 | `_searchedQuery` | `0x10097bf50` → `<State>ySSG` = `State<String>` |
| `1002b5e30 ldrsw x8, [x21, #0x60]` | 0x60 | 20 | `_userSubmittedSearch` | `0x10097be70` → `<State>ySbG` = `State<Bool>` |
| `1002b5e70 ldrsw x8, [x21, #0x4c]` | 0x4c | 15 | `_isSearching` | 同上 `State<Bool>` |
| `1002b5fb8 ldrsw x8, [x21, #0x40]` | 0x40 | 12 | `_results` | `0x100987c38` → `<State>ySay<BookTextSearchResult>GG` |

对照 `FieldDescriptor` 的 `typeptr` 与上表 typeref：`#17` 的 `0x100a5d3c8`、`#19` 的 `0x1009eb296`、`#20/#15` 的 `0x1009eb240`、`#12` 的 `0x100a298d0` —— **逐字节同一记录**（`r251_typeref.py` 解 `0x10097be80` 得 `0x100a5d3c8`，解 `0x10097bf50` 得 `0x1009eb296`，解 `0x10097be70` 得 `0x1009eb240`，解 `0x100987c38` 得 `0x1009a28d0` 即 `0x100a298d0` 同址）。

### 2-2 `w2` 的唯一读点与闸门

```text
1002b5c64  stur w2, [x29, #-0xa4]      ; ★ w2 落栈（全函数唯一写）
...
1002b5e28  ldur w8, [x29, #-0xa4]      ; ★ 全函数唯一读（rg '0xa4' r276_b5c40.txt 只有这两行）
1002b5e2c  tbz  w8, #0x0, 0x1002b5e70  ; ★ bit0 == 0 → 跳过 1002b5e30..1002b5e6c
1002b5e30  ldrsw x8, [x21, #0x60]      ; 字段 #20 _userSubmittedSearch
1002b5e34  add  x8, x19, x8
1002b5e38  ldrb w9, [x8]               ; State<Bool> 的 16 B：{value@0, location@8}
1002b5e3c  ldr  x8, [x8, #0x8]
1002b5e40  sturb w9, [x29, #-0x68]     ; 复制 self（State 存储）
1002b5e44  stur x8, [x29, #-0x60]
1002b5e48  mov  w8, #0x1
1002b5e4c  sturb w8, [x29, #-0x78]     ; 新值 = true
1002b5e50..e60  lazyGetMeta(cache 0x100b70ff0, typeref 0x10097be70) = State<Bool>
1002b5e6c  bl   0x1009740f0             ; State.wrappedValue.setter → _userSubmittedSearch = true
```

⇒ **`w2` 的语义（闭合）**：`w2 & 1` 为 1 时把 `BookTextSearchView._userSubmittedSearch`（`@State private var _userSubmittedSearch: Bool`，字段 #20）写成 `true`；为 0 时该 State 一个字都不写。`w2` 只测 bit0（`tbz w8, #0x0`），其余位无观察效果（未见其它读点）。

### 2-3 `0x1002b5c40` 全景伪代码（本轮已逐段核过）

```swift
// 0x1002b5c40  BookTextSearchView.<method>(needle: String, userSubmitted: Bool)   // w2 → Bool
func <method>(_ needle: String, _ userSubmitted: Bool) {
  // A. 先取消上一次搜索任务（字段 #17）
  if let t = _searchTask.wrappedValue { Task.cancel(t); _ = t /* swift_release */ }        // 1002b5d24..d8c

  // B. 修剪 needle
  let q = needle.trimmingCharacters(in: .whitespacesAndNewlines)                            // 1002b5db4

  if !q.isEmpty {                                                                          // 1002b5e30 cbz
    _searchedQuery = q                                                                     // #19 1002b5de4..e24
    if userSubmitted { _userSubmittedSearch = true }                                       // #20 1002b5e28..e6c  ★ w2
    _isSearching = true                                                                    // #15 1002b5e70..eac
    var isolation: (any Actor)? = nil                                                      // 1002b5eb0..ed0
    _searchTask = Task(isolation: isolation) { [self, q] in                                // 1002b5f28..f90 + AF 0x100987c30
      await <async fn 0x1002b8738>(self, …, q)                                            // 捕获 #3 = q
    }
  } else {
    _results = []                                                                          // #12 1002b5fb8..ff0
    _isSearching = false                                                                   // #15 1002b5ff4..6030
    _searchedQuery = ""                                                                    // #19 1002b6034..6070（空 smol：xzr, 0xE000…）
    _userSubmittedSearch = false                                                           // #20 1002b6074..6098
  }
}
```

中文解释：这是一个「（重新）发起搜索」的同步入口：先杀掉旧 Task，再按修剪后的文本分流——非空就记 `_searchedQuery`、置 `_isSearching`、建 Task 跑 `0x1002b8738`；空串就把 `_results/_isSearching/_searchedQuery/_userSubmittedSearch` 四个 State 复位。**`w2` 只控制 `_userSubmittedSearch` 是否被写成 true**。

---

## 三、A 线（二）：3 个调用点各自函数身份（3/3 闭合）

三个调用点都已在补证 22 §二·补 找到（`rg '0x1002b5c40'` 3 条，全是同步 `bl`）。本轮把各自的**上游 API** 与 **needle 来源**追通：

| 调用点 | 所在 fn（`r276_fn.py`） | w2 | needle 来源 | 上游 API（源码身份） |
|---|---|---|---|---|
| `1002b1158 bl 0x1002b5c40` | `0x1002b0c20..0x1002b1334`（size 0x714） | **0** | `initialQuery`（字段 #4，String）修剪后的值 | ① `View.onChange(of: <UUID>, initial: false) { … }` 的动作闭包 `0x1002c26b0`；② 经通用 thunk `0x1000c0bfc` 生成的闭包 `0x1002b0b54`（先置 `_searchViewIsVisible=true`、`_searchFocused=true`） |
| `1002b6c20 bl 0x1002b5c40` | `0x1002b6b54..0x1002b6c40`（size 0xec） | **1** | `_inputDraft._query`（`@Observable` 类 `BookSearchInputDraft` 的第 0 字段，对象偏移 +0x10） | `.onSubmit(of: .text) { … }` 的动作闭包 `0x1002c65c4`（→ `0x1002c62e4` → `0x1002b6b54`） |
| `1002ba6c0 bl 0x1002b5c40` | `0x1002ba140..0x1002ba81c`，**async 续体**（入口 `0x1002b9dec`） | **1** | `_inputDraft._query`（同一 `swift_getKeyPath(0x100987bf8)` + `Observation.Registrar.access`） | async「应用编辑」流程：`await 内层 Task.value`（do/catch）→ 回调 `onEditResult`（字段 #7）→ 最后重新发起搜索 |

### 3-1 调用点 1：`0x1002b1158` —— fn `0x1002b0c20`「套用 `initialQuery`」

**（a）入参 String = 修剪后的 `initialQuery`（字段 #4）**

```text
1002b0db0  mov  x0, #0x0
1002b0db4  bl   0x1002acb1c              ; BookTextSearchView 元数据访问器
1002b0db8  mov  x27, x0
1002b0dbc  ldrsw x8, [x0, #0x20]         ; ★ index (0x20-0x10)/4 = 4 = initialQuery（typeptr 0x1009ea5de = "SS" = String）
1002b0dc0  stur x20, [x29, #-0x88]
1002b0dc4  add  x8, x20, x8
1002b0dc8  ldp  x9, x25, [x8]            ; String 16 B
1002b0dcc  stp  x9, x25, [x29, #-0x68]
1002b0dd0  mov  x0, x25
1002b0dd4  bl   0x100976d18              ; swift_bridgeObjectRetain
1002b0dd8  mov  x8, x19
1002b0ddc  bl   0x100971eac              ; CharacterSet.whitespacesAndNewlines
1002b0de0  bl   0x1000282d0
1002b0de4  mov  x2, x0
1002b0de8  adrp x1, 0x100b1c000 / 1002b0dec ldr x1,[x1,#0x938]   ; Swift.String 元数据
1002b0df0  sub  x20, x29, #0x68
1002b0df4  mov  x0, x19
1002b0df8  bl   0x100975638              ; trimmingCharacters(in:)
1002b0dfc  mov  x22, x0
1002b0e00  mov  x20, x1
...
1002b0e1c  ubfx/and/tst/csel             ; smol 判空模板（与 §1-2 (2) 同形）
1002b0e20  stp  x22, x20, [x29, #-0x80]  ; ★ 修剪结果存 [x29-0x80]
...
1002b0fe8  ldur x27, [x29, #-0x80]       ; ← needle 低字
1002b1004  ldur x26, [x29, #-0x78]       ; ← needle 高字
...
1002b1148  mov  x0, x27
1002b114c  mov  x1, x26
1002b1150  mov  w2, #0x0
1002b1154  mov  x20, x25                 ; swiftself = 视图
1002b1158  bl   0x1002b5c40              ; ★ 调用点 1（w2 = 0）
```

调用前它还顺手做了两件事（同一函数的早段）：`1002b10d0 bl 0x10029ee74`（`BookSearchInputDraft._query` 的 setter，同一 stub 亦被 `.onSubmit` 那条链的 `Binding.set` 闭包调用，见 3-2）与 `1002b1108 ldrsw x8,[x28,#0x3c]`（index 11 = `_queryIsEmpty`）+ `1002b1144 bl 0x1009740f0` 把它写 `false`。⇒ 语义就是「把外部给的 `initialQuery` 灌进草稿、清掉『查询为空』标记、然后以 `userSubmitted = false` 起搜」。

**（b）上游 1：`View.onChange(of:initial:_:)`，V = UUID**

```text
1002ae818  adrp x0, 0x100b6e000 / 1002ae81c add x0, x0, #0x340        ; 惰性见证表缓存槽
1002ae820  adrp x2, 0x100b19000
1002ae824  ldr  x2, [x2, #0x750]          ; [0x100b19750] _$s10Foundation4UUIDVSQAAMc   ← ★ V : Equatable 见证
1002ae828  mov  x1, x21
1002ae82c  bl   0x100026200               ; 惰性见证表缓存
1002ae830  mov  x7, x0                    ; x7 = 见证表
1002ae834  adrp x2, 0x1002c2000
1002ae838  add  x2, x2, #0x6b0            ; ★ x2 = 0x1002c26b0 = 动作闭包 fn（→ 0x1002b0c20）
1002ae83c  add  x0, x23, x28
1002ae840  ldur x8, [x29, #-0xe0]
1002ae844  mov  w1, #0x0                  ; initial: false
1002ae848  mov  x3, x19                   ; 闭包上下文
1002ae850  mov  x4, x21
1002ae854  mov  x5, x20
1002ae858  mov  x6, x22
1002ae860  bl   0x100973f64               ; ★ $s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lF
```

闭包本体 `0x1002c26b0`（0x38，`r276_w_c26b0.txt`）：

```text
1002c26bc  mov  x0, #0x0
1002c26c0  bl   0x1002acb1c               ; BookTextSearchView 元数据
1002c26c4  ldur x8, [x0, #-0x8] / ldrb w8, [x8, #0x50] / add x9,x8,#0x10 / bic x8,x9,x8   ; alignUp(0x10, align)
1002c26d4  add  x20, x20, x8              ; self = 闭包上下文 + alignUp(0x10)
1002c26d8  bl   0x1002b0c20               ; ★ 转发（入参 x0/x1 = onChange 的 (old,new) 原样传入，被调不读）
```

中文解释：没显式写 `initial:` 时默认值就是 `false`（这里编译器直接传 `w1 = #0x0`）；`of:` 的值的类型是 **UUID**（Equatable 见证来自 `$s10Foundation4UUIDVSQAAMc`）。⇒ 该 onChange 监听某个 UUID 值变化就「重新套用 `initialQuery`」。

**（c）上游 2：通用闭包 thunk `0x1000c0bfc`（metadata 访问器 + 函数指针）→ 闭包 `0x1002b0b54`**

```text
1002c16c4  adrp x0, 0x1002ac000 / 1002c16c8 add x0, x0, #0xb1c      ; x0 = 0x1002acb1c（BookTextSearchView 元数据访问器）
1002c16cc  adrp x1, 0x1002b0000 / 1002c16d0 add x1, x1, #0xb54      ; x1 = 0x1002b0b54（闭包 fn）
1002c16d4  b    0x1000c0bfc                                          ; 通用 thunk（见下）
```

```text
1000c0c08  str  x1, [sp, #0x8]
1000c0c0c  mov  x8, x0
1000c0c10  mov  x0, #0x0
1000c0c14  blr  x8                        ; 调元数据访问器
1000c0c18  ldur x8, [x0, #-0x8] / ldrb w8, [x8, #0x50] / add x9,x8,#0x10 / bic x8,x9,x8
1000c0c28  add  x0, x20, x8               ; x0 = 闭包上下文 + alignUp(0x10) = self
1000c0c2c  ldr  x1, [sp, #0x8]            ; 函数指针
1000c0c38  br   x1                        ; 尾跳
```

闭包 `0x1002b0b54`（0xcc，`r276_w_b0b54.txt`）关键三句：

```text
1002b0b78  ldrsw x8, [x0, #0x70]          ; index (0x70-0x10)/4 = 24 = _searchViewIsVisible（State<Bool>）
1002b0b80..b8  ldrb/strb/str + lazyGetMeta(0x100b70ff0, 0x10097be70) + 1002b0bb8 bl 0x1009740f0
                                          ; → _searchViewIsVisible = true
1002b0bc4  ldrsw x8, [x21, #0x34]         ; index 9 = _searchFocused（FocusState<Bool>）
1002b0be8..c08  lazyGetMeta(0x100b710100, 0x1009872e0) + 1002b0c08 bl 0x100972dd0
                                          ; $s7SwiftUI10FocusStateV12wrappedValuexvs → _searchFocused = true
1002b0bbc  mov  x20, x19
1002b0bc0  bl   0x1002b0c20               ; ★ 调用 fn 本体
```

该 thunk 指针的存放点（fn `0x1002ada84`，size 0xe84）：

```text
1002ae3a0  sub  x8, x29, #0x58 / 1002ae3a4 ldur x8, [x8, #-0x100]
1002ae3a8  ldrsw x8, [x8, #0x24]          ; index 5（该 metadata 的偏移向量）
1002ae3b0  adrp x9, 0x1002c1000 / 1002ae3b4 add x9, x9, #0x6c4     ; 0x1002c16c4
1002ae3b8  stp  x9, x20, [x8]             ; ★ thick closure = (0x1002c16c4, ctx)
1002ae3bc  stp  xzr, xzr, [x8, #0x10]     ; 紧随 16 B 清零
```

（◇ 该 metadata 是否就是 `BookTextSearchView` 本轮未逐条回验 → 见 §五 U5；闭包体自身的行为是确定的：置两个可见性/焦点 State，再调 `0x1002b0c20`。）

### 3-2 调用点 2：`0x1002b6c20` —— fn `0x1002b6b54`，挂 `.onSubmit(of: .text)`

**（a）fn 本体（0xec）**

```text
1002b6b54  sub  sp, sp, #0x50 / ... / 1002b6b68 mov x19, x0     ; x19 = self（闭包上下文 + alignUp(0x10)，见 (b)）
1002b6b6c  mov  x0, #0x0
1002b6b70  bl   0x1002acb1c              ; BookTextSearchView 元数据
1002b6b74  ldrsw x8, [x0, #0x38]         ; ★ index (0x38-0x10)/4 = 10 = _inputDraft（State<BookSearchInputDraft>）
1002b6b78  add  x8, x19, x8
1002b6b7c  ldp  x9, x8, [x8]             ; State 16 B
1002b6b80  stp  x9, x8, [sp, #0x10]
1002b6b84..94  lazyGetMeta(cache 0x100b787c0, typeref 0x100987bf0)   ; State<BookSearchInputDraft>
1002b6ba0  bl   0x1009740e4              ; State.wrappedValue.getter → draft 对象
1002b6ba4  ldr  x21, [sp, #0x8]
1002b6ba8..b0  adrp x0,0x100987000 / add x0,x0,#0xbf8 / bl 0x100976e98   ; swift_getKeyPath(0x100987bf8)
1002b6be4..f0  Observation.Registrar.access(_:keyPath:)（0x100972b48）
1002b6bfc  ldp  x20, x22, [x21, #0x10]   ; ★ draft + 0x10 = _query（String 16 B）
1002b6c04  bl   0x100976d18              ; swift_bridgeObjectRetain(x22)
1002b6c0c  bl   0x100977030              ; swift_release(draft)
1002b6c10  mov  x0, x20
1002b6c14  mov  x1, x22
1002b6c18  mov  w2, #0x1                 ; ★ w2 = 1
1002b6c20  bl   0x1002b5c40              ; ★ 调用点 2
```

**`BookSearchInputDraft` 的字段（`r276_fd.py 1009da33c`，kind=1 = class，3 字段）**：

```text
desc 0x1009da33c  Fields=0x100aa7124  desc.NumFields=0  fd.num=3  fd.kind=1
[ 0] flags=0x2  name=_query                  typeptr=0x1009ea5de raw=53 53 ...   ← "SS" = String
[ 1] flags=0x2  name=_replacement            typeptr=0x1009ea5de raw=53 53 ...
[ 2] flags=0x0  name=_$observationRegistrar  typeptr=0x100a0c976 ...
```

Swift 类对象头 16 B（metadata + refcount），故 `[x21, #0x10]` 正是第 0 个存储字段 `_query`；与 keypath `0x100987bf8` + `Observation.Registrar.access`（`@Observable` 访问记账）一致。⇒ **needle = `_inputDraft._query`（草稿里当前输入框文本），未再修剪**（修剪在 `0x1002b5c40` 内部做）。

**（b）上游 = `.onSubmit(of: .text)` 的动作闭包（fn `0x1002b4660` = 搜索栏视图构建体，size 0x125c）**

```text
1002b5228  adrp x0, 0x100b2b000 / add x0, x0, #0x6b8     ; 闭包箱元数据
1002b5248  bl   0x100976ca0                               ; swift_allocObject（x1 = 箱 size）
1002b524c  mov  x22, x0                                   ; x22 = 箱
1002b5250..5c  add x1,x0,x27 ; mov x0,x28 ; mov x2,x20 ; bl 0x10002962c   ; initializeWithTake：箱+0x20 = 视图值副本
1002b526c  bl   0x100973190                               ; $s7SwiftUI14SubmitTriggersV4textACvgZ（SubmitTriggers.text）
...
1002b5298  adrp x1, 0x1002c6000
1002b529c  add  x1, x1, #0x5c4                            ; ★ x1 = 0x1002c65c4 = 动作闭包 fn
1002b52b8  mov  x2, x22                                   ; 闭包上下文 = 箱
1002b52c8  mov  x4, x21                                   ; 不透明一致性
1002b52d0  bl   0x100973f70                               ; ★ $s7SwiftUI4ViewPAAE8onSubmit2of_QrAA0E8TriggersV_yyctF
```

`0x1002c65c4` 只有 4 字节（`r276_fn.py`：fn `0x1002c65c4..0x1002c65c8`）：

```text
1002c65c4  b  0x1002c62e4                ; ★ 尾跳包装器
```

包装器 `0x1002c62e4`（0x30）：

```text
1002c62ec  mov  x0, #0x0
1002c62f0  bl   0x1002acb1c              ; BookTextSearchView 元数据
1002c62f4..300  ldur x8,[x0,#-8] / ldrb w8,[x8,#0x50] / add x9,x8,#0x10 / bic x8,x9,x8  ; alignUp(0x10, align)
1002c6304  add  x0, x20, x8              ; self = 闭包上下文 + alignUp(0x10)
1002c6308  bl   0x1002b6b54              ; ★ 调用点 2 所在 fn
```

同一 fn 里还有**第二个**闭包 `0x1002c6574`（96 B，签名 `(String) -> Void`）在 `1002b5014` 物化：

```text
1002b5010/5014  adrp x8,0x1002c6000 / add x8,x8,#0x574   ; 0x1002c6574
1002b5024  stp  x8, x20, [x29, #-0xf8]                   ; (fn, ctx)
1002b5028  stp  x22, x19, [x29, #-0xe8]
1002b502c  stur x0, [x29, #-0xd8]
...
1002c6574  ... 1002c6584 mov x19,x1 / 1002c6588 mov x21,x0     ; 两个入参字 = 一个 String
1002c65a4  add  x20, x20, x8                                   ; self
1002c65b0  bl   0x1002b58bc                                     ; 「文本变空就 reset」 helper
1002c65c4  b    0x1002c62e4                                     ; → 同一个包装器 → 同一个调用点 2
```

`0x1002b58bc`（0x384）用到的字段：`[x0,#0x3c]`=#11 `_queryIsEmpty`、`[x22,#0x4c]`=#15 `_isSearching`、`[x22,#0x54]`=#17 `_searchTask`、`[x22,#0x50]`=#16 `_editMessage`、`[x22,#0x40]`=#12 `_results`、`[x22,#0x5c]`=#19 `_searchedQuery`、`[x22,#0x60]`=#20 `_userSubmittedSearch`，并且同样出现空 smol 串（`1002b5bc0 stp xzr, x8, [x29, #-0x80]`）与 `sturb wzr` ⇒ 语义 =「trim 后为空就复位这些 State」。

**（c）该 fn 用的是哪些 SwiftUI API（`rg IMPORT r276_b4660.txt`，逐条）**：`PlainButtonStyle`（0x100973280）、`SubmitTriggers`（0x10097319c）、`SubmitLabel`（0x100972ef0）、`Image(systemName:)`（0x10097403c）、`Font.system`（0x100973a9c）、`Color.opacity`（0x10097400c）、`Binding(get:set:)`（0x100974204，见下）、`FocusState.projectedValue`（0x100972ddc）、`TextInputAutocapitalization.never`（0x1009738a4）、`.textInputAutocapitalization`（0x100973e08）、`.disableAutocorrection`（0x100973d90）、`SubmitLabel.search`（0x100972ee4）、`.submitLabel`（0x100973c4c）、`SubmitTriggers.text`（0x100973190）、`.onSubmit(of:_:)`（0x100973f70）、`.accessibilityIdentifier`（0x100973dc0 / 0x1009731fc）、`.accessibilityLabel`（0x100973d00）、`Button(action:label:)`（0x10097412c）、`.buttonStyle`（0x100973bf8）⇒ **搜索输入框那一块视图**。

顺带定名：该 fn 的 `Binding<String>`（0x1002b4df8 `bl 0x100974204`）的两个闭包是 `0x1002c64b8`（get → `0x1002ad848`）与 `0x1002c6514`（set → `0x1002c6560 bl 0x1002ad9f8`，其 `x1 = 0x10029ee74` = `BookSearchInputDraft._query` setter）。

### 3-3 调用点 3：`0x1002ba6c0` —— async「应用编辑」流程的续体

**（a）fn 本体与所属 async 函数**

- AF 记录 `0x100987ca0` → `0x1002b9dec`（aux `0x1c0`）：「entry」段（把入参写进 ctx 后 `b swift_task_switch`）。
- 同一 async 函数的各续体段（`r176_fstarts.json` 原子）：`0x1002b9f68`（首次恢复）、`0x1002ba0dc`（`await` 之后的 resume 选择器：`1002ba118 cbz x20, 0x1002ba128` → 选 `0x1002ba81c` 或 `0x1002ba140`，然后 `b swift_task_switch`）、**`0x1002ba140`（本轮调用点所在段）**、`0x1002ba81c`。
- 该 async 函数的启动者：闭包 `0x1002c44e0`（AF 记录 `0x100987ca8`，aux 0x20；`1002c4560 ldr w0,[x8,#0xca4]` 取 `0x1c0` → `swift_task_alloc` → `1002c45b4 b 0x1002b9dec`），它在 fn `0x1002b1cd4`（size 0x600）的 `1002b2294/98 add x3,x3,#0xca8` + `1002b22ac bl 0x1000c8334` 里被 `swift_task_create_common` 起成 Task。

**（b）调用点 3 前后的数据流（与调用点 2 同形）**

```text
1002ba614  ldrsw x8, [x28, #0x38]        ; index 10 = _inputDraft
1002ba634  bl 0x1000260c8（lazyGetMeta cache 0x100b7cac0, typeref 0x10097ed10）
1002ba640  bl   0x1009740e4              ; State.wrappedValue.getter → draft
1002ba648/650  adrp/add 0x100987bf8 + bl 0x100976e98   ; swift_getKeyPath(0x100987bf8)（与调用点 2 同一 keypath）
1002ba690  bl   0x100972b48              ; Observation.Registrar.access(_:keyPath:)
1002ba69c  ldp  x20, x23, [x24, #0x10]   ; ★ draft._query
1002ba6a4  bl   0x100976d18              ; swift_bridgeObjectRetain(x23)
1002ba6ac  bl   0x100977030              ; swift_release(draft)
1002ba6b0  mov  x0, x20
1002ba6b4  mov  x1, x23
1002ba6b8  mov  w2, #0x1                 ; ★ w2 = 1
1002ba6bc  mov  x20, x21
1002ba6c0  bl   0x1002b5c40              ; ★ 调用点 3
```

**（c）这一段的身份证据（字段读数 + 回调 + 异常路径）**

| 证据 | 原文 | 中文解释 |
|---|---|---|
| 读 `_workingBook` | `1002ba1d4/1d8 bl 0x1002acb1c`（元数据）+ `1002ba1e0 ldrsw x20, [x0, #0x44]` → index 13 | 取 `BookTextSearchView._workingBook`（`State<Book?>`） |
| 读 `_workingTextBlocks` | `1002ba23c ldrsw x8, [x27, #0x48]` → index 14 | `_workingTextBlocks`（`State<[TextBlock]?>`） |
| 调回调 `onEditResult` | `1002ba278 ldrsw x8, [x27, #0x2c]` → index 7；`1002ba280 ldp x9, x20, [x8]`；`1002ba28c blr x9` | thick closure 取 fn 并调用 = 字段 #7 `onEditResult` |
| do/catch | `1002ba2b8 bl swift_allocError`、`1002ba2cc bl swift_willThrow`、`1002ba30c bl swift_dynamicCast`（错误路径） | 该 async 函数体内有 `try` / `catch` |
| 读 `_editMessage` / `_isApplyingEdit` / `_searchViewIsVisible` | `1002ba580 ldrsw x8,[x27,#0x50]`（16）、`1002ba788 ldrsw x9,[x28,#0x6c]`（23）、`1002ba5c8 ldrsw x8,[x27,#0x70]`（24） | 编辑流程的三个状态字段 |
| 起内层 Task 并 await | `1002ba030/034 add x3,x3,#0xcc0`（AF 记录 `0x100987cc0`）+ `1002ba048 bl 0x10005b26c`；`1002ba06c/070 ldr x8,[0x100b1e028] _$sScT5valuexvgTu` + `1002ba0d8 b 0x1009750b0 $sScT5valuexvg` | `await <内层 Task>.value`（优先级 `$sScP13userInitiatedScPvgZ`，0x1002b9f9c） |
| 启动它的 fn `0x1002b1cd4` | `1002b1eb0 ldrsw [x20,#0x6c]`（23 `_isApplyingEdit`）、`1002b1f00 ldrsw [x8,#0x44]`（13 `_workingBook`）、`1002b207c/2094 [x19,#0x68]`（22 `_editPreviewTask`）、`1002b20d4 [x8,#0x54]`（17 `_searchTask`）、`1002b2124 bl 0x1009750bc Task.cancel`、`1002b2134 [x19,#0x4c]`（15 `_isSearching`）、`1002b215c [x19,#0x1c]`（3 `currentReadingOffset`）、`1002b1fd4 bl 0x1009727f4 UUID.==` | 同一批「编辑/搜索」State + UUID 比较 + 取消旧搜索任务 ⇒ 编辑流程的调度函数 |

⇒ **调用点 3 的身份**：`BookTextSearchView` 里「应用编辑（替换）」的 async 流程（`try await` 内层 Task → 成功则写回 `_workingBook` / `_workingTextBlocks` 并回调 `onEditResult`），流程末尾用**当前草稿文本**再发起一次搜索，且 `w2 = 1`（把 `_userSubmittedSearch` 置 true）。

### 3-4 三个 `w2` 取值的语义对照

| 调用点 | w2 | 场景（源码级） | `_userSubmittedSearch` |
|---|---|---|---|
| `0x1002b1158` | 0 | `initialQuery` 被套用（`onChange(of: <UUID>)` / 通用 thunk 推来的闭包） | 不写（保留原值） |
| `0x1002b6c20` | 1 | 用户按键盘「搜索/回车」（`.onSubmit(of: .text)`） | 置 `true` |
| `0x1002ba6c0` | 1 | 编辑应用完成后自动重搜 | 置 `true` |

（◇ 「用户按下提交键」这一句是从 `.onSubmit(of: .text)` 这个 API 身份直接读出来的；`_userSubmittedSearch` 被谁消费本轮未查，见 §五 U4。）

---

## 四、更正

1. **补证 22 §A-7 / §六-4 的「捕获 #1（`box+0x10`）= 恒 0 的 16 B」只对 `0x1002b87d4` 那只箱成立**，不能推广到 `0x1002b5c40` 造的箱。
   本轮原文：`1002b5f5c stp x20, x19, [x0, #0x10]`，其中 `x20 = MainActor.shared`（`1002b5f04 bl 0x100975050 $sScM6sharedScMvgZ`）、`x19 = MainActor : Actor` 见证表（`1002b5f20 bl 0x100026200`，x1 = MainActor 元数据、x2 = `$sScMScAsMc`）。⇒ 该槽是 **`any Actor` 存在体（实例 + 见证表，16 B）**；「全 0」只出现在创建方显式给 nil 时（`1002b87d4` 的 `stp xzr, xzr, [x0,#0x10]`、`0x1002b9dec` 里内层 Task 的 `1002ba00c stp xzr, xzr, [x0, #0x10]`）。
2. **补证 22 §F「捕获 #1 = `isolated (any Actor)?` isolation 槽」的「推断」部分升级**：本轮在 `0x1002b5c40` 拿到该 16 B 缓冲的**类型锚点**。`1002b5cb0/1002b5cb8` 用 `lazyGetMeta(cache 0x100b6e2f0, typeref 0x10097b470)` 取元数据并按其 VWT.Size 开栈缓冲（`1002b5ce4 sub x23, x9, x8`）；`r251_typeref.py 10097b470` 原文解出 **`ScPSg` = `Optional<any Actor>`**；`1002b5eb0..ed0` 对它调 VWT[0x38]（storeEnumTagSinglePayload）`w1 = #0x1 / w2 = #0x1` = 写成 `.none`；`1002b5f88 mov x2, x23` 把它作为 `0x1000c8334` 的第 3 实参。⇒ 「这个 16 B 槽是 `(any Actor)?`」= **事实**；「它就是 `swift_task_create_common` 的 isolation 参数」仍是**推断**（未在 `0x1000c8334` 体内逐条核对，见 §五 U3）。
3. **补证 22 §二·补 对调用点 2 的描述细化（非矛盾）**：`_inputDraft` 不是一个裸 `String` 包装，而是 `@Observable` **类** `BookSearchInputDraft`（`r276_fd.py 1009da33c`：`fd.kind=1`、3 字段 `_query` / `_replacement` / `_$observationRegistrar`；`0x1009ea5de` = `SS` = String）。所以 `1002b6bfc ldp x20, x22, [x21, #0x10]` 读的是「对象 +0x10 = 第 0 个存储字段 `_query`」，并且前一步的 `Observation.Registrar.access(_:keyPath:)` 与 `swift_getKeyPath(0x100987bf8)` 就是 `draft.query` 这次读取的记账（调用点 3 用**同一个** keypath `0x100987bf8`）。
4. **补证 22 §二·补 的「调用点 1 紧跟 `State.wrappedValue.setter`」可读全**：`0x1002b1144` 之前的 setter 写的是字段 #11 `_queryIsEmpty`（`1002b1108 ldrsw x8,[x28,#0x3c]`，index 11）为 `false`，不是任意 State（typeref `0x10097be70` = `State<Bool>`）。

---

## 五、未证实 / 待验证

- **U1**：`w2` 的名义类型未取（只看 `tbz w8, #0x0` 判 bit0；是否 `Bool` 还是 `Int` 未从调用侧签名确认）。三个调用点分别传 `#0x0` / `#0x1` / `#0x1`（事实）。
- **U2**：闭包 `0x1002c6574`（96 B、`(String) -> Void`、`1002b5014` 物化，先调 `0x1002b58bc` 再尾跳 `0x1002c62e4`）的**消费方**（哪个 SwiftUI API 接收它）未定。本轮只确认它与 `.onSubmit` 的动作闭包 `0x1002c65c4` 汇入同一个包装器 → 同一个调用点 2。线索：它被装配进 `[x29-0xf8]` 的栈结构 `(fn, ctx, x22, x19, x0)`，随后以 `ldp q0,q1,[x29,#-0x100]` 的 16 B 块形式被搬走（`1002b50c4`），无法用单点重定位定位其终点。
- **U3**：`0x1000c8334`（内联 `swift_task_create_common`）的实参表（`x0/x1 = 0`、`x2 = (any Actor)?`、`x3 = AF 记录`、`x4 = 闭包箱`）未逐条核对；§四-2 的 isolation 仍为推断。
- **U4**：`_userSubmittedSearch`（字段 #20）的**读点**未查 ⇒ 它对 UI 的作用（是否控制「取消/清除」按钮、是否决定弹回结果列表等）未证实。已证实写侧三处（`0x1002b5e6c` 由 `w2&1` 闸门、`0x1002b6098` 空分支写 false、`0x1002b58bc` 里也写 false）。
- **U5**：`0x1002ae3a0..0x1002ae3bc` 写入 thunk `0x1002c16c4` 时用的 metadata（`ldrsw x8,[x8,#0x24]` index 5）是否就是 `BookTextSearchView` 未逐条回验；字段 #5 名 `initialQueryID`，其类型串 `0x1009eaae4` 以 `02`(间接上下文) + `ff 07`(关联一致性访问函数) 起头，本轮未定名（`r251_typeref.py` 对该地址取值时脚本卡住，改按原始字节记录：`02 53 ec 12 00 00 ff 07 a4 09 64 ff 00 00 ff 07 c8 09 64 ff`）。
- **U6**：fn `0x1002b1cd4`（起「应用编辑」Task 的调度函数，0x600 B）与它的调用者 fn `0x1002b1bb0`（`1002b1cb4 bl 0x1002b1cd4`；`0x1002b1bb0` 的 thunk 在 `1002c3b90..1002c3bac` 物化：`adrp x0=0x1002acb1c; x1=0x1002a11b0; x2=0x1002b1bb0; b 0x1002c0354`）**源码名未定**；只按字段读写定性为「编辑流程调度」。
- **U7**：async 函数（入口 `0x1002b9dec`）的**内层 Task** 的目标（AF 记录 `0x100987cc0` 的 rel32 目标）本轮未追，因此「它在等什么」未定（只知 `await Task.value` + do/catch + 优先级 `userInitiated`）。
- **U8**：`0x1002b58bc`（0x384，trim 为空就 reset）与 `0x1002b5c40` 的空分支**功能重叠**（同一批 4~7 个 State 都复位）；两处为何并存（是否一条是 onChange/typing 路径、一条是通用入口）未定。
- **U9**：补证 22 未证实 C（`alignUp(0x20, align)` 与数组头字节数的对应）、D（`0x10020dd28` 源码名）、E（`TextBlock` 字段 #3/#4 名字）本轮未动。

---

## 六、脚本、命令与关键输出原文

**本轮新增脚本（`/tmp/txtr/`）**
- `r276_fn.py <addr_hex> …`：`r176_fstarts.json` + `bisect` → 打印所属函数 start/end/size/offset。
- `r276_fd.py <type_desc_hex>`：FieldDescriptor 字段表（`desc+0x14` 为 0 时回退用 `fd+0xc` 的计数，用于 class 型描述符 `BookSearchInputDraft`）。
- `r276_af.py <target_hex> [lo] [hi]`：在 `__TEXT` 里按 4 字节步长找「rel32 自身地址 + rel = target」的 AsyncFunctionPointer 记录。

**本轮产物（`/tmp/txtr/`）**：`r276_b8738.txt`（0x1002b8738，39 行）、`r276_c2e38.txt`（0x1002c2e38，0xb0）、`r276_b5c40.txt`（0x1002b5c40，286 行）、`r276_b0c20.txt`（452 行）、`r276_b1158.txt`、`r276_b0c20_head.txt`、`r276_w_a0dc.txt` / `r276_w_c26b0.txt` / `r276_w_c62e4.txt` / `r276_w_b0b54.txt`、`r276_ctx_*.txt`、`r276_b58bc.txt`、`r276_b6b54h.txt`、`r276_b4660.txt`（1174 行）、`r276_b1cd4.txt`（383 行）、`r276_async.txt`（653 行）、`r276_ba140_head.txt`、`r276_ba6c0.txt`、`r276_c44e0.txt`、`r276_b2298.txt`、`r276_c64b8.txt`、`r276_c0bfc.txt`、`r276_c49a4.txt`、`r276_c6574.txt`、`r276_p987.txt`（`rg -n -A8 'adrp xN, 0x100987000'`，7835 行）。

**关键扫描/解码输出原文**

```text
# AF 记录（r276_af.py；lo=0x100970000 hi=0x1009a0000）
rec 0x100987ca0  -> 0x1002b9dec  aux=0x1c0
rec 0x100987c28  -> 0x1002b8738  aux=0x110
# 邻域（二进制原样，4 字节步长）
0x100987c90  ff93b568  rel=-7096984 -> 0x1002c31f8
0x100987c98  000b34fe  rel=734462  -> 0x100a3b196
0x100987c9c  0000001c  rel=28      -> 0x100987cb8
0x100987ca0  ff93214c  rel=-7134900 -> 0x1002b9dec
0x100987ca4  000001c0  rel=448     -> 0x100987e64
0x100987ca8  ff93c838  rel=-7092168 -> 0x1002c44e0
0x100987cac  00000020  rel=32      -> 0x100987ccc
0x100987cb8  ff932e7c  rel=-7131524 -> 0x1002bab34

# typeref 解码（r251_typeref.py）
0x10097b470 -> 0x1009eae36 len=5   53 63 50 53 67                        = ScPSg  = (any Actor)?
0x10097bf50 -> 0x1009eb296 len=9   02 d1 0d 13 00 79 53 53 47            = <State>ySSG      = State<String>
0x10097be70 -> 0x1009eb240 len=9   02 27 0e 13 00 79 53 62 47            = <State>ySbG      = State<Bool>
0x10097be80 -> 0x100a5d3c8 len=21  02 9f ec 0b 00 79 53 63 54 79 79 74 02 23 03 0c 00 47 53 67 47
                                                                          = <State>yScTyyt<Never>GSgG = State<Task<Void,Never>?>
0x100987c38 -> 0x100a298d0 len=16  02 97 27 0f 00 79 53 61 79 02 36 e9 0e 00 47 47
                                                                          = <State>ySay<BookTextSearchResult>GG
# 原始字节（r251_typeref.py 对 0x1009eaae4 卡住，改直接读）
0x1009eaae4  02 53 ec 12 00 00 ff 07 a4 09 64 ff 00 00 ff 07 c8 09 64 ff   (字段 #5 initialQueryID 类型串，未定名)
0x1009ea5de  53 53 00 00 01 f5 cd fe ff 00 01 8b d0 fe ff 00 01 c9 cd fe   = SS = String（字段 #4 initialQuery）

# stubmap 点名（本轮核对）
0x100975638 $sSy10FoundationE18trimmingCharacters2inSSAA12CharacterSetV_tF
0x100971eac $s10Foundation12CharacterSetV22whitespacesAndNewlinesACvgZ
0x100971f18 $s10Foundation12CharacterSetVMa
0x1009740e4 $s7SwiftUI5StateV12wrappedValuexvg      0x1009740f0 $s7SwiftUI5StateV12wrappedValuexvs
0x1009750bc $sScT6cancelyyF                          0x1009750b0 $sScT5valuexvg
0x100975050 $sScM6sharedScMvgZ                       0x10097505c $sScMMa
0x100975068 $sScP13userInitiatedScPvgZ               0x100975008 $sScA15unownedExecutorScevgTj
0x100973f64 $s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lF
0x100973f70 $s7SwiftUI4ViewPAAE8onSubmit2of_QrAA0E8TriggersV_yyctF
0x100974204 $s7SwiftUI7BindingV3get3setACyxGxyc_yxctcfC
0x100972dd0 $s7SwiftUI10FocusStateV12wrappedValuexvs
0x100972b48 $s11Observation0A9RegistrarV6access_7keyPathyx_s03KeyE0Cyxq_GtAA10ObservableRzr0_lF
0x1009727f4 $s10Foundation4UUIDV2eeoiySbAC_ACtFZ
0x100973190 $s7SwiftUI14SubmitTriggersV4textACvgZ    0x1009738a4 $s7SwiftUI27TextInputAutocapitalizationV5neverACvgZ
# 无符号名（stubmap 无条目，按调用形态记录）：0x10097508c、0x1000260c8、0x100026200、0x10002962c、0x100029670、0x10005b26c、0x1000c8334

# 关键 adrp+add 物化点（adrp_index.txt 原文行）
46721:1002b5014  1002c6000 574  add 1002c6574      # 闭包 (String)->Void
45957:1002ae3b4  1002c1000 6c4  add 1002c16c4      # 通用 thunk → 0x1002b0b54
46815:1002b5f7c  100987000 c30  add 100987c30      # AF 记录 → 0x1002c2e38
47233:1002ba12c  1002ba000 140  add 1002ba140      # async 续体（resume 选择器里）
47221:1002b9f4c  1002b9000 f68  add 1002b9f68      # async 首次恢复点
48156:1002c3ba4  1002b1000 bb0  add 1002b1bb0      # 编辑流程外层闭包
# 直接 bl 引用
1002b0bc0 bl 0x1002b0c20   1002c26d8 bl 0x1002b0c20
1002c6308 bl 0x1002b6b54
1002b1158 bl 0x1002b5c40   1002b6c20 bl 0x1002b5c40   1002ba6c0 bl 0x1002b5c40
```

**成稿统计**：本文件 46,785 字节（`wc -c`，收尾时）；闭合 4 条 / 未证实 9 条（U1–U9）/ 更正 4 条。

---

## 附记（本轮闭合/未证实计数）

- **闭合 4 条**：① 补证 22 §八-B（捕获 #3 上游 = `trimmingCharacters(in:.whitespacesAndNewlines)` 的返回值，§一）；② 补证 22 §八-A 前半（`w2` 语义 = `_userSubmittedSearch` 置位开关，§二）；③ 补证 22 §八-A 后半·调用点身份 3/3（§三）；④ 补证 22 §F 的类型面（`(any Actor)?`，§四-2，其中 isolation 语义仍标推断）。
- **未证实 9 条**：U1–U9（§五）。
- **更正 4 条**：§四-1 ~ §四-4。
- 本轮未用 r2、未做整段线性扫（最长一次 rg 结果 7835 行）；`r251_typeref.py` 在本轮对 `0x1009eaae4` 卡住并触发 900s 超时一次（改用直接读字节规避），后续轮次建议改为读固定 24 B 再解，勿对该地址重试。
