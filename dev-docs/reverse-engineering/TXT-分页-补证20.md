# TXT 分页 补证 20：`0x100223398` 定名（全书中检索→`BookTextSearchResult` 数组）+ `0x1002b87d4` 是 async 续体半段

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次/时间**：第 247 轮，2025-12-18 18:26–19:10 LCL。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条；本轮一律用 `bisect` 取「本 start → 下一条 start」作区间）。
**本轮主攻**（补证 19 §四「未证实」7 条中取 3 条最可行者）：
- **A.** `0x100223398` 语义（补证 19 §四-2；调用点 `0x1002b9034 mov w4,#0xc8`）。→ **已闭合**（§一）。
- **B.** `0x1002b87d4` 的语义 / 源级名可得性（补证 19 §四-3）。→ **语义结构闭合**（它是 async 函数 `0x1002b8738` 的**续体半段**）；**源级名仍不可得**（§二）。
- **C.** `0x1002b77c4` 是否 `body.getter`（补证 19 §四-4）。→ **"是 BookTextSearchView 的成员 getter（self 间接传入）"已闭合；"恰为 `View.body` 见证"未证实**（§三）。

**方法**（本轮新增工具）：
- 函数体 dump：`python3 /tmp/txtr/r236_annot.py <vaddr>` 或 `lo:hi`（adrp/add 折叠 + GOT→bind 名 + bl 标签 + `fn` 边界）。
- GOT 槽解名：`r172_symref.slot_decode(va)`；ObjC selector = GOT rebase 目标落在 `__objc_methname` ⇒ 直接读 ASCII。
- Swift 类型/字段：`r238_fields.py <descriptor>`；typeref 记录 `r172_symref.rec()/resolve_symref()`。
- **新增 `r247_scanptr.py`**（chained-fixup 数据指针扫描，numpy 版直接内联在命令里）：对全文件 8 字节字 `w`，`(w & 0xFFFFFFFFF) == target-BASE` ⇒ 数据指针命中（已用已知实例校准：`0x100b18210 → 0x1009d9214` 命中 2 处，见 §六）。
- **新增 rel32 记录扫描**：`recva + s32(recva) == 目标`（AsyncFunctionPointer 记录判据）。

---

## 一、A 线：`0x100223398` = 「在全书文本里按子串检索，产出 `[BookTextSearchResult]`，上限由 w4 给」（闭合）

### A-1 函数身份与调用点（事实）

| 事实 | 证据（地址 / 指令原文） |
|---|---|
| r176 区间 `0x100223398..0x100223900`；`r236_annot` 输出 348 行（函数头 1 行 + 上一条 `ret` 1 行 + 本体） | `bisect(r176_fstarts)` + `/tmp/txtr/r247_f223398.txt` |
| 入参：`x0=arg0`（指针）、`x1:x2`（一个 Swift `String` 的低/高字）、`x3`（指针）、`w4`（整数限额） | `1002233c4 mov x20,x1` / `1002233c0 mov x19,x2` / `10022351c stp x20,x19,[x29,#-0x68]`（把 x1:x2 当一个 16 B String 存栈）/ `1002233bc stur x3,[x29,#-0xc0]` / `1002233b8 mov x22,x4` |
| 返回 1 个数组（`x0`） | `1002238d4 mov x0,x28` → `1002238f4 ret` |
| **全镜像只有 1 个调用点** | `rg 'bl\s+0x100223398'` = 1 行：`1002b9038: bl 0x100223398`（即补证 19 §1.4 的闭包体，`mov w4,#0xc8` 在 `1002b9034`） |

### A-2 主循环：`rangeOfString:options:range:locale:` 的「逐次向后找全部命中」

selector 解名（`slot_decode` + 直接读 ASCII）：

| GOT 槽 | rebase 目标 | 串原文 |
|---|---|---|
| `0x100b645c0` | `0x100ab7381` | `length`（`NSString.length`） |
| `0x100b64e88` | `0x100ab80f7` | `rangeOfString:options:range:locale:` |

```asm
1002235a4  adrp x8, 0x100b64000
1002235a8  ldr  x1, [x8, #0x5c0]   ; SEL = "length"
1002235b0  mov  x0, x21            ; self = haystack NSString（由 arg0 经 0x10021b5dc 得到后再 bridge）
1002235b4  bl   0x100976964        ; objc_msgSend
1002235b8  mov  x19, #0x0          ; ★ 起点 location = 0
1002235bc  cmp  x22, #0x1
1002235c8  csinc x8, x22, xzr, gt  ; x8 = (w4 > 1) ? w4 : 1      ← 限额（下限 1）
1002235cc  stp  x20, x8, [x29, #-0xe0]
1002235d0  mov  x21, x0            ; x21 = 剩余长度（首轮 = 总长）
1002235d4  stp  x0, x27, [x29, #-0xf0]   ; [x29,-0xf0] = 总长
1002235d8  cmp  x21, #0x1          ; ← 循环头：剩余长度 < 1 → 退出
1002235dc  b.lt 0x1002238bc
1002235e0  ldr  x8, [x28, #0x10]   ; 结果数组 count
1002235e4  ldur x9, [x29, #-0xd8]  ; = max(w4,1)
1002235e8  cmp  x8, x9
1002235ec  b.hs 0x1002238bc        ; ★ count >= 限额 → 退出
1002235f0  bl   0x1009750d4        ; $sScTss5NeverORszABRs_rlE11isCancelledSbvgZ (Task.isCancelled)
1002235f4  tbnz w0, #0x0, 0x1002238bc  ; ★ 每轮先查取消 → 可被取消
100223600  bl   0x100974948        ; needle String → NSString
100223610  bl   0x1009728fc        ; $s10Foundation6LocaleV7currentACvgZ  (Locale.current)
100223618  bl   0x10097289c        ; Locale → NSLocale
100223634  ldr  x1, [x8, #0xe88]   ; SEL = "rangeOfString:options:range:locale:"
100223638  ldur x0, [x29, #-0x90]  ; self  = haystack NSString
10022363c  mov  x2, x26            ; arg2  = needle NSString
100223640  mov  w3, #0x101         ; arg3  = options = 257 = NSCaseInsensitiveSearch(1) | NSWidthInsensitiveSearch(0x100)
100223644  mov  x4, x19            ; arg4  = range.location
100223648  mov  x5, x21            ; arg5  = range.length
10022364c  mov  x6, x20            ; arg6  = locale
100223650  bl   0x100976964
100223654  mov  x22, x0            ; x22 = 命中 location
100223658  mov  x23, x1            ; x23 = 命中 length
100223664  bl   0x100971d20        ; $s10Foundation10NSNotFoundSivg
100223668  cmp  x22, x0
10022366c  b.eq 0x1002238c4        ; ★ NSNotFound → 退出
100223670  cmp  x23, #0x1
100223674  b.lt 0x1002238c4        ; ★ length < 1 → 退出
...
10022383c  adds x19, x22, x23      ; 下一轮 location = location + length
100223840  b.vs 0x1002238f8        ; 溢出 → brk #1
100223844  ldur x23, [x29, #-0xf0] ; 总长
100223848  cmp  x19, x23
10022384c  b.ge 0x1002238c4        ; 到尾部 → 退出
100223850  subs x21, x23, x19      ; 剩余 = 总长 - 新起点
100223858  b.vc 0x1002235d8        ; → 循环头
```

**中文解释**：这是一个「后向逐次查找」的教科书循环（`NSNotFound` / 剩余长度 < 1 / 到达串尾 / 结果数到限额 / `Task.isCancelled` 五个出口）。⇒ **`w4 = 0xc8`（200）= 最大命中条数**（`max(w4,1)`），**不是**范围、页数或字符数。

### A-3 每个命中构造一条 `BookTextSearchResult`（8 字段逐字段对应）

元素类型访问器 `0x1001da4e4`（size 0x14）：

```asm
1001da4e4  adrp x1, 0x100b74000
1001da4e8  add  x1, x1, #0x10      ; 元数据缓存槽 0x100b74010
1001da4ec  adrp x2, 0x1009d9000
1001da4f0  add  x2, x2, #0x214     ; ★ 类型描述符 0x1009d9214
1001da4f4  b    0x10002aad8        ; singletonMetadata accessor
```

`python3 r238_fields.py 0x1009d9214` 原文：

```text
descriptor 0x1009d9214 flags=0x10051 kind=17 name='BookTextSearchResult' accessFn=0x1001da4e4 fields=0x100aa5cc8
  [0] 'id'                flags=0x0  type@0x1009eaae4  (符号引用 → 绑定 _$s10Foundation4UUIDVMn = Foundation.UUID)
  [1] 'bookId'            flags=0x0  type@0x1009eaae4  (同上 = Foundation.UUID)
  [2] 'matchOffset'       flags=0x0  type@0x1009ea59c  'Si' = Int
  [3] 'matchLength'       flags=0x0  type@0x1009ea59c  'Si'
  [4] 'chapterTitle'      flags=0x0  type@0x1009ea5de  'SS' = String
  [5] 'snippet'           flags=0x0  type@0x1009ea5de  'SS'
  [6] 'highlightLocation' flags=0x0  type@0x1009ea59c  'Si'
  [7] 'highlightLength'   flags=0x0  type@0x1009ea59c  'Si'
```
（`0x1009eaae4` 字节原文 `02 53 ec 12 00 00 ff 07`：首字节 `0x02` = 符号引用、`at=0x1009eaae5`、`value=0x0012ec53` ⇒ `0x1009eaae5+0x12ec53 = 0x100b1d738`（GOT）→ `slot_decode = ('bind','_$s10Foundation4UUIDVMn')`。）

**构造序列（事实，`100223774..1002237cc`）**：

```asm
100223774  mov  x8, x25
100223778  bl   0x100972818         ; $s10Foundation4UUIDVACycfC = UUID.init()   → 写元素 +0x00
10022377c  ldrsw x8, [x24, #0x14]   ; 字段偏移向量[?]（见下注）
100223780  ldp  x1, x9, [x29, #-0x80]
100223784  ldr  x9, [x9, #0x20]     ; VWT[0x20] = initializeWithTake
100223788  add  x0, x25, x8
10022378c  ldur x2, [x29, #-0x70]   ; = UUID 元数据（1002233d8 stp x8,x0,[x29,#-0x78]）
100223790  blr  x9                  ; 拷入一个 UUID
100223794  ldrsw x8, [x24, #0x18]
100223798  str  x22, [x25, x8]      ; matchOffset = 命中 location
10022379c  ldrsw x8, [x24, #0x1c]
1002237a0  str  x23, [x25, x8]      ; matchLength = 命中 length
1002237a4  ldrsw x8, [x24, #0x20]
1002237a8  add  x8, x25, x8
1002237ac  stp  x21, x27, [x8]      ; chapterTitle = String(x21,x27)
1002237b0  ldrsw x8, [x24, #0x24]
1002237b4  add  x8, x25, x8
1002237b8  stp  x19, x26, [x8]      ; snippet     = String(x19,x26)
1002237bc  ldrsw x8, [x24, #0x28]
1002237c0  ldur x9, [x29, #-0x98]   ; = 0x100245ddc 的第 3 返回值（1002236ac stur x2,[x29,#-0x98]）
1002237c4  str  x9, [x25, x8]       ; highlightLocation
1002237c8  ldrsw x8, [x24, #0x2c]
1002237cc  str  x23, [x25, x8]      ; highlightLength = 命中 length
```

> 注：`x24` = `0x1001da4e4` 返回的元数据；7 次 `ldrsw` 的偏移 `0x14..0x2c` 表明字段偏移向量首项在 `metadata+0x10`（`+0x14` = 字段 1 … `+0x2c` = 字段 7），字段 0 (`id`) 不走向量、在元素首址由 `UUID.init()` 原位写入。偏移**数值**是运行时 metadata 里的向量（文件内不固化），故上表按「来源指令」表述而不硬编码数值。
> 追加路径（`1002237d0..100223824`）：`swift_isUniquelyReferenced_nonNull_native` → `100223800 ldrb w8,[x10,#0x50]` / `100223810 ldr x9,[x10,#0x48]`（VWT.stride）/ `100223814 madd x1,x9,x20,x8` → `100223824 bl 0x10002962c ; VWT[0x20]take`：即「按 0x20 步长追加到数组 `x28`」（`x28` 初值来自 `1002235c0 ldr x28,[x28,#0x970]` = `__swiftEmptyArrayStorage`，GOT `0x100b1d970` → bind `__swiftEmptyArrayStorage`）。

### A-4 三处辅助（semantics 补充）

| 地址 | 事实（原文） | 中文解释 |
|---|---|---|
| `0x10021b5dc`（size 0x728） | 入参 `x0` 当指针用：`10021b5fc mov x24,x0` + `10021b6b4 ldrb w26,[x24,x8]`（x8 来自类型元数据字段偏移）；体内 `bl 0x1001bf3b0`（Book 元数据访问器，补证 19 §1.6 定名）、`0x100974af8`=`String.Encoding.Ma`、`0x1009724e8`=`Foundation.URL.Ma`、`0x1009727dc`=`UUID.uuidString`、`0x100974c60`=`String.append`、`0x100975ddc`=`CustomStringConvertible.description`、`0x100974948/.0x10097496c` = String↔NSString 桥接 | 它是「**把 arg0（Book 结构体指针）变成一段可检索文本 String**」的取文本函数（含 URL/编码/uuidString 分支；具体是哪条属性/哪条回退路径本轮未逐分支读，见未证实 4） |
| `0x100245ddc`（size 0x818） | 入参 `x0`=haystack NSString（`100245ed8 mov x0,x22` + `100245edc bl objc_msgSend` SEL `length`）、`x1`=location、`x2`=length、`x3`=缓冲、**`w4=0x40`（`10022369c mov w4,#0x40`）**；体内 `bl 0x1001bdce0`（= descriptor `0x1009d8ecc` = **TextBlock** 的元数据访问器）、`100245f04 ldur x8,[x0,#-0x8]` + `ldr x26,[x8,#0x30]`（VWT[0x30] = `getEnumTagSinglePayload`）→ 对 `Optional<TextBlock>` 判空 | **snippet 生成器**：给定 haystack 与命中 range，产出（x0,x1 = snippet String, x2 = highlightLocation）；`w4=0x40`=64 为截取窗口长度参数（语义按常数事实记录） |
| `0x1002230b8`（size 0x2e0） | `mov x27,x1`；`100223174 ldr x21,[x27,#0x10]`；`cbz x21`；`100223180 ldrb w8,[x26,#0x50]`（VWT flags）+ `add x9,x8,#0x20` + `bic x24,x9,x8`（`_StringObject` 判别式算法） | 「由 (location, arg3) 求一个 **String/Location 相关句柄**」的辅助（arg3 的真实类型未证实，见未证实 4） |
| `0x100223714..0x100223748` | 当 `Optional<TextBlock>` 为空时：`100223724 mov x0,#0xade6` / `movk x0,#0xe6a3,lsl16` / `movk x0,#0x8796,lsl32` ⇒ x0 = `0x0000_8796_e6a3_ade6`；`x1 = -0x5a00000000000000`；`x2 = 0x7478_6554`；`x3 = -0x1c00000000000000`；`bl 0x10019c810` | 两组 **Swift 小串（SmallString）** 立即数：x0 的小端字节 `e6 ad a3 e6 96 87` = UTF-8 **「正文」**（标志字 x1 低位 6 = 长度 6）；x2 小端字节 `54 65 78 74` = ASCII **「Text」**（标志字 x3 低位 4 = 长度 4）。⇒ **无 TextBlock 时章节标题回退为「正文」**（`0x10019c810` 的具体拼接语义未证实，见未证实 5） |

**A 线结论（事实 + 命名）**：`0x100223398` = **「按子串在全书文本中检索：忽略大小写（`NSCaseInsensitiveSearch|NSWidthInsensitiveSearch`）+ 当前 Locale，逐次 `rangeOfString:options:range:locale:` 后向遍历，跳过 `whitespacesAndNewlines` 首尾，用 `CharacterSet.whitespacesAndNewlines` 修剪查询词，为每个命中构造 `BookTextSearchResult{id:UUID(新), bookId:UUID, matchOffset, matchLength, chapterTitle, snippet, highlightLocation, highlightLength}`，最多 `max(w4,1)` 条（本镜像 = 200），可被 `Task.isCancelled` 中断，返回 `[BookTextSearchResult]`」**。
⇒ 与展开已知的 Task 返回类型 `[BookTextSearchResult]`（补证 19 §二：cache `0x100b76060` + typeref `0x100984f20`）**完全一致**，补证 19 §四-2 闭合。（给源码级锚点名：`BookTextSearch.index(_:in:limit:)` 一类；字面 mangled 名不可得，见 §五。）

---

## 二、B 线：`0x1002b87d4` 不是独立函数，它是 async 函数 `0x1002b8738` 的**续体半段**（语义结构闭合；源级名未证实）

### B-1 硬证据：`swift_task_switch` 的 resume 函数

函数 `0x1002b8738`（r176 `0x1002b8738..0x1002b87d4`，size **0x9c**）尾部：

```asm
1002b87b4  adrp x0, 0x1002b8000
1002b87b8  add  x0, x0, #0x7d4     ; ★ x0 = 0x1002b87d4（续体入口）
1002b87bc  mov  x1, x8
1002b87c0  ldp  x29, x30, [sp, #0x20]
1002b87cc  add  sp, sp, #0x30
1002b87d0  b    0x100977114        ; swift_task_switch(resumeFn=x0, ctx=x1)
```
（`rg '#0x7d4'` 全镜像 12 行，其中唯一落在 `0x1002b8xxx` 的就是 `1002b87b8`；`0x1002b87d4` 首指令 `orr x29,x29,#0x1000000000000000` 是 Swift async 入口标志。）

### B-2 async 函数指针记录 = `0x100987c28`

```text
rec 0x100987c28: rel = -7140592 (0xff930b10) , aux = 0x110
  0x100987c28 + (-7140592) = 0x1002b8738  ← r176 函数起点（size 0x9c）
```
（扫描判据 `recva + s32(recva) == 目标`；`r247_asyncptr` 口径见 §六。`aux = 0x110` = 该 async 上下文的期望大小。）
⇒ **整个 async 函数的入口是 `0x1002b8738`，记录 `0x100987c28` 是它的 AsyncFunctionPointer；`0x1002b87d4` 只是它的第 1 个恢复点。** 故「`0x1002b87d4` 的源级名」=「`0x1002b8738` 那个函数的源级名」。

### B-3 前半段在干什么（事实）

```asm
1002b8738  orr  x29, x29, #0x1000000000000000
1002b873c  sub  sp, sp, #0x30
1002b8750  stp  x4, x5, [x22, #0x68]     ; 入参 x4,x5 → async ctx 槽 +0x68
1002b8754  str  x3, [x22, #0x60]         ; 入参 x3      → async ctx 槽 +0x60（后为 self 指针）
1002b875c  bl   0x10097505c              ; $sScMMa   = MainActor 元数据访问器
1002b876c  str  x0, [x22, #0x78]
1002b8774  bl   0x100975050              ; $sScM6sharedScMvgZ = MainActor.shared
1002b877c  str  x0, [x22, #0x80]
1002b8780  adrp x0, 0x100b70000
1002b8784  add  x0, x0, #0xe00           ; lazyConformance cache 0x100b70e00
1002b8788  adrp x2, 0x100b1d000
1002b878c  ldr  x2, [x2, #0xfe0]         ; 协议槽（GOT）
1002b8790  mov  x1, x21
1002b8794  bl   0x100026200              ; lazyConformance(cache, acc, proto) → x0
1002b879c  str  x0, [x22, #0x88]
1002b87a0  mov  x0, x19
1002b87a4  bl   0x100975008              ; $sScA15unownedExecutorScevgTj = Actor.unownedExecutor 见证
1002b87b0  stp  x0, x1, [x22, #0x90]
```
**中文解释**：这是编译器为「**`@MainActor` 隔离的 async 函数**」生成的**为切换执行器而设的前半段**：取 `MainActor` 元数据 / `MainActor.shared` / `lazyConformance` / `Actor.unownedExecutor`，把入参 `x3,x4,x5` 与 `MainActor` 相关值存进 async 上下文槽，然后 `swift_task_switch(resumeFn=0x1002b87d4)` 挂起并切到 MainActor 执行器。
⇒ 与「`0x1002b87d4` 里全部工作都在 MainActor 上跑」自洽（补证 19 §1.6 已记录它调 `0x100975050 MainActor.shared` 并 `str x0,[x22,#0xb8]`）。

### B-4 后半段语义（`0x1002b87d4`，size 0x404；本轮复核补证 19 §1.6 并补 3 条新事实）

```asm
1002b87f8  bl   0x1009750d4          ; Task<_,Never>.isCancelled
1002b87fc  tbz  w0, #0x0, 0x1002b882c
1002b8800  ldr  x0, [x22, #0x80]     ; 取消 → 释放 MainActor.shared 槽后直接返回
1002b8804  bl   0x100977030          ; swift_release
1002b8808  ldr  x0, [x22, #0x8]      ; 续体返回函数
1002b8828  br   x0
1002b882c  ldr  x20, [x22, #0x60]    ; ★ x20 = 入参 x3 = self 指针（见 1002b8754）
1002b8834  bl   0x1001bf3b0          ; Book 元数据访问器
1002b885c  lazyGetMeta(cache 0x100b6e650, typeref 0x10097e4f0)
1002b888c  bl   0x1002acb1c          ; BookTextSearchView 元数据访问器
1002b8898  ldrsw x25, [x0, #0x44]    ; ★ BookTextSearchView 的字段偏移（@State 字段）
1002b889c  lazyGetMeta(cache 0x100b7cac0, typeref 0x10097ed10)
1002b88b0  add  x20, x20, x25        ; self + 字段偏移 → @State 字段地址
1002b88b8  bl   0x1009740e4          ; $s7SwiftUI5StateV12wrappedValuexvg (State.wrappedValue)
1002b88c0  ldr  x20, [x26, #0x30]    ; VWT[0x30] = getEnumTagSinglePayload（Optional 判空）
1002b88d0  blr  x20 ; 1002b88d4 cmp w0,#0x1 ; b.ne 0x1002b8924
```
**新增事实（补证 19 未列）**：
1. `1002b882c ldr x20,[x22,#0x60]` ⇒ **入参 x3 就是 `self` 指针**（不是猜测：`0x1002b8754 str x3,[x22,#0x60]` 把它存进上下文槽，这里取回后与 `BookTextSearchView` 的字段偏移相加）。
2. `1002b8898 ldrsw x25,[x0,#0x44]` ⇒ 取 `BookTextSearchView` 元数据的字段偏移（`+0x44`，与 `0x1002b77c4` 里 `ldrsw x8,[x0,#0x40]` 是**同一个 @State 字段**的不同表项/下标，见 §五-6）。
3. 之后 `str x0,[x22,#0xb0]` / `+0xb8` 等：**`x22` 是 swiftasync 上下文**，`+0xb0/+0xb8` 只是上下文局部槽（见 §四 更正 1）。

**B 线结论**：
- 事实：`0x1002b87d4` = async 函数 `0x1002b8738`（记录 `0x100987c28`，aux 0x110）的续体；前半段只做 MainActor 执行器切换，后半段 = **「`@MainActor` 隔离的、以 `BookTextSearchView` 为 self 的 async 成员方法」**：先查 `Task.isCancelled`，取 `Book` 与 `BookTextSearchView` 元数据、读 `self.@State (State<[BookTextSearchResult]>)` 的 `wrappedValue`，随后 `swift_allocObject(0x100b2b320)` 造 Task 闭包盒并调 `0x10020dd28`（`swift_task_create` 的封装，`x1 = 0` 任务名 = nil）启动 `Task<[BookTextSearchResult], Never>`（补证 19 §1.2–§1.6），最后做 `if #available(iOS 18,*)`（`bl 0x10096f8c8`）。
- 源级名：**未证实**（结构性不可得）。本轮额外验证了 4 条可能带名字的通道，全部为空：
  1. `rg 'bl\s+0x1002b87d4'` = **0**；`rg 'b\s+0x1002b87d4'` = **0**；
  2. 全文件 chained-fixup **数据指针扫描**（numpy，mask `0xFFFFFFFFF`）：目标 `0x2b87d4` **0 命中**（同法对已知实例 `0x9d9214` 命中 2 处，故扫描有效）；
  3. rel32 记录扫描：仅 1 条伪命中 `rec@0x100aef2c4 rel=-8612592 aux=0xffffffff`（aux 不是合法上下文大小，且位于 `0x100aef29c/0x100aef2c4` 同一数据块的噪声，非 AsyncFunctionPointer）；
  4. 它所属 async 函数的唯一「官方入口」记录 `0x100987c28` 在 `adrp_index.txt` 里**没有** `100987c28` 的 adrp/add 物化条目（只有 8 B 之后的 `100987c30`，那是另一条记录 → `0x1002c2e38`, aux 0x20，被 `1002b5f90 bl 0x1000c8334` 使用）。
  ⇒ 本镜像内**没有 mangled 名字面串**（补证 19 §1.6：`$s10txt_reader`/`$s11txt_reader` 字节串各 0 次），本地符号已 strip ⇒ 「`closure #N in F`」式的源码名结构性不可得。**可给出的锚点身份**：「`0x1002b8738`（AsyncFunctionPointer 记录 `0x100987c28`，aux 0x110）的续体 `0x1002b87d4`；`@MainActor` async 方法；self = `BookTextSearchView`；读其 `@State [BookTextSearchResult]`；启动 `Task` 调 `0x100223398`（本轮 A 线定名的检索函数），限额 200」。

---

## 三、C 线：`0x1002b77c4` —— 是「以 `BookTextSearchView` 为 self 的成员 getter（间接 self）」；「恰为 `View.body` 见证」未证实

### C-1 唯一 xref：一个 partial-apply 前转（事实）

```asm
; r176 函数 0x1002c59d4..0x1002c59dc（size 0x8，2 条指令）
1002c59d4  ldr  x0, [x20, #0x10]     ; x20 = 闭包上下文；捕获槽 0 → x0 实参
1002c59d8  b    0x1002b77c4          ; 尾跳（唯一的 0x1002b77c4 引用）
```
（`rg '0x1002b77c4'` 全 `full.asm` = 1 行：`1002c59d8`。`rg 'bl\s+0x1002b77c4'` = 0；数据指针扫描 `0x2b77c4` = 0 命中；`rg '0x1002c59d4'` = 0 引用 ⇒ 这个前转本身在本镜像内也是**零引用**的。）

**中文解释**：`ldr x0,[x20,#0x10]; b F` 是 Swift 编译器为「**捕获 1 个值的闭包**」生成的 *partial apply forwarder* 形状：把闭包上下文里的捕获值装进 `x0`，再尾跳闭包体 `F`（闭包体把捕获值当显式实参接）。⇒ `0x1002b77c4` 的 `x0` = **该捕获值**。

### C-2 `0x1002b77c4` 对 `x0` 的用法：`x0` 就是 self（事实，决定性）

```asm
1002b77c4  stp  x26, x25, [sp, #-0x50]!  ...  （prologue）
1002b77e0  mov  x22, x0              ; ★ 入参 x0 → x22（self）
1002b77e4  mov  x19, x8              ; ★ 入参 x8 = 间接返回槽（大返回值）
1002b77ec  bl   0x1002acb1c          ; BookTextSearchView 元数据访问器 → x0 = metadata
1002b77f8  ldur x25, [x0, #-0x8]     ; VWT
1002b77fc  ldr  x23, [x25, #0x40]    ; VWT.size → alloca
...
1002b7824  ldrsw x8, [x0, #0x40]     ; ★ BookTextSearchView 的字段偏移
1002b7828  add  x8, x22, x8          ; ★ self + 字段偏移 = @State 字段地址
1002b782c  ldp  x9, x8, [x8]         ; 取出 16 B（SwiftUI.State 的 2 字）
1002b7830  stp  x9, x8, [x29, #-0x50]
1002b7834  adrp x0, 0x100b78000
1002b7838  add  x0, x0, #0x7d0       ; lazyGetMeta cache 0x100b787d0
1002b783c  adrp x1, 0x100987000
1002b7840  add  x1, x1, #0xc38       ; typeref 0x100987c38（= SwiftUI.State<[BookTextSearchResult]>，补证 19 §2.2）
1002b7844  bl   0x1000260c8          ; lazyGetMeta
1002b7848  sub  x8, x29, #0x58
1002b784c  sub  x20, x29, #0x50
1002b7850  bl   0x1009740e4          ; SwiftUI.State.wrappedValue.getter
```
**结论（事实层）**：`0x1002b77c4` 的 `x0` 被当作 **`BookTextSearchView` 结构体指针（间接 self）**，与元数据的字段偏移（`metadata+0x40` = 0x30 项）相加后 `ldp` 取出 16 B 的 `SwiftUI.State`，再调 `State.wrappedValue`；`x8` 是间接返回槽。其后（补证 19 §2.2 已核）：`lazyGetMeta(cache 0x100b76060, typeref 0x100984f20)` → `[BookTextSearchResult]` 元数据、`0x100972824` = `Foundation.UUID.Ma`、`0x1002c5a64` = `BookTextSearchResultRow` 访问器、`0x100974264` = `SwiftUI.ForEach.init(_:content:)`。
⇒ **它是「`BookTextSearchView` 的成员 getter（self 间接传入，返回大对象经 x8）」，体内读 `@State` 并构造 `ForEach<[BookTextSearchResult], UUID, BookTextSearchResultRow>`**。这比补证 19 §三-1 的「视图体（推断）」更硬：**补证 19 说的「首条调用取 BookTextSearchView 元数据」→ 本轮补上「x0 = self 指针且与字段偏移相加」的实证**。

### C-3 「是否 `body.getter`」——未证实（本轮穷尽了 3 条可查通道）

1. **协议见证表**：若它是 `SwiftUI.View.body` 的见证，则 `BookTextSearchView : View` 的一致性见证表里应有一条数据指针指向它（或指向一个 thunk）。**全文件数据指针扫描 `0x2b77c4` = 0 命中**（同法 `0x9d9214` 有 2 命中，扫描有效）⇒ 见证表里没有直指它的项。
2. **唯一 xref（partial apply 前转 `0x1002c59d4`）本身零引用**（`rg` 0、数据指针 0）⇒ 这条引用也无法说明它是 `body`。
3. 本轮**未**定位到 `BookTextSearchView : View` 的一致性描述符/见证表本体（补证 19 只解了 `BookTextSearchResultRow : View` 的 `0x100987f48` 与 `BookTextSearchResult : Identifiable` 的 `0x100982cf8`）。
⇒ 维持「**推断**：很可能是 `BookTextSearchView.body.getter`（或其 `@ViewBuilder` 闭包体）」的定性，**不写成已证实**；下一步 = 用 `0x1002acb1c` 的元数据/描述符反查它的 conformance 列表，或直接读 `0x1002b7870..0x1002b7980` 的尾段看返回值是否被 `_ViewDebug`/`some View` 包装（见 §五-3）。

---

## 四、更正

1. **更正补证 19 §1.6 表中「`str x0,[x22,#0xb0]` — 把 `Task` 句柄存到 `x22`（某对象/上下文）`+0xb0`」的含糊表述**：本轮证实 **`x22` 是 swiftasync 上下文指针**，不是某个对象。证据：`0x1002b8750 stp x4,x5,[x22,#0x68]` / `0x1002b8754 str x3,[x22,#0x60]`（前半段把入参存进去）、`0x1002b882c ldr x20,[x22,#0x60]`（取回 self）、`0x1002b9014` 闭包体 `ldp x0,x1,[x22,#0x18]`（续体取槽）、`0x1002b8828 br x0`（`ldr x0,[x22,#0x8]` = 续体返回函数）。⇒ `+0x60..+0xb8` 全是**异步上下文局部槽**，**不是类 ivar**，因此不能用 `fieldmd` 给它们起源码名（补证 19 §1.6 曾照 `x22+0xb0/+0xb8` 暗示「某对象字段」，此处更正）。
2. **更正补证 19 §四-3 的题面**：它把 `0x1002b87d4` 当作一个「函数（size 0x404）」来求源级名。本轮证实**它不是独立源级函数**，而是 async 函数 `0x1002b8738`（AsyncFunctionPointer 记录 `0x100987c28`，aux 0x110）的**续体（swift_task_switch 的 resumeFn）**；两段合起来才是同一个源级 `func`。求源级名应针对 `0x1002b8738` + 记录 `0x100987c28` 去查（结论仍是不可得）。
3. **补强（非更正）补证 19 §2.2/§三-1**：`0x1002b77c4` 的 `x0` 是 `self`（BookTextSearchView 指针），有 `1002b77e0 mov x22,x0` + `1002b7828 add x8,x22,x8` + `1002b782c ldp x9,x8,[x8]` 三处硬证据；且 `x8` 是间接返回槽（`1002b77e4 mov x19,x8`）。
4. **补证 19 §四-2 闭合**（见 §一）。

---

## 五、未证实 / 待验证

1. **`0x1002b8738`/`0x1002b87d4` 的源码名**：结构性不可得（无 mangled 字面串；本地符号 strip；`0x1002b87d4` 无 bl/b/数据指针/rel32 引用，唯一入口是 `swift_task_switch`）。下一步只剩「带 dSYM 的原始二进制」或从外部（IPA 的 Objective-C 类名/日志串）反推。
2. **`0x100987c28` 的调用者（谁启动这条 async 调用）**：`adrp_index.txt` 里无 `100987c28` 的物化条目；`rg 'add\tx\d+, x\d+, #0xc28'` 有数百条候选，本轮未筛完。建议：用 `adrp_index.txt` 反查 `100987000 + c28` 的成对 `ldp w?, w?` 模式（async 调用的 `ldr w8,[rec]` / `ldr w0,[rec,#4]`），可定位到 `swift_task_create` 调用点。
3. **`0x1002b77c4` 是否 `View.body` 见证**：未证实（§C-3 三条通道全空）。
4. **`0x100223398` 的 `x3`（arg3）真实类型**：仅知被 `0x1002230b8` 以 `[x27+0x10]` 读取（`100223174`）且 `cbz` 判空；`0x100223398` 把 arg3 直接转交，未解出它是 `Book` 还是某个文本载体结构。
5. **`0x10019c810("正文","Text")` 的语义**：只解出两个 SmallString 立即数（`e6 ad a3 e6 96 87` = 「正文」，count 6；`54 65 78 74` = 「Text」，count 4）。它是「拼接/取属性/日志前缀」中的哪一种，未逐指令读完（该函数被 `0x10021b978`、`0x100223748` 两处调用，均在「无 TextBlock / 无文本」的回退分支）。
6. **补证 19 §四-1**（`TargetCaptureDescriptor` 语义）与 **§四-7**（4 捕获 vs 读 5 字）本轮未涉及，不改。
7. **`0x1002b87d4` 的两个 `lazyGetMeta` 目标类型未解**：`cache 0x100b6e650 + typeref 0x10097e4f0`、`cache 0x100b7cac0 + typeref 0x10097ed10`（补证 19 §1.6 表里已列为「未解」）。其中第一个在 `0x1002b885c` 紧接 `Book` 元数据之后、`BookTextSearchView` 元数据之前，建议下一步按 typeref 记录直读 mangled 名（同 §一 A-3 的方法）。

---

## 六、附：脚本与关键 dump

**本轮新增/使用脚本（`/tmp/txtr/`）**
- `r247_scanptr.py`：chained-fixup 数据指针扫描（`(u64 & 0xFFFFFFFFF) == target-BASE`，跳过 bit63=1 的 bind）。**注意**：纯 Python 逐字扫 2 个目标耗时 157 s，改用 numpy 一维化后 <1 s（本轮最终用 numpy 版本，内联在 shell 命令里）。
- `r247_f223398.txt`（348 行）＝ `r236_annot 100223398` 全量；`r247_f245ddc.txt`（520 行）＝ `r236_annot 100245ddc` 全量；`r247_f2b87d4.txt`（259 行）＝ `r236_annot 1002b87d4` 全量；`r247_asyncptr.txt`＝rel32 记录扫描输出。

**扫描有效性校准（必看，否则「0 命中」无意义）**
```text
0x100b18210 word=0x100000009d9214 → mask36=0x9d9214   （GOT → BookTextSearchResult 描述符）
目标 0x9d9214 hits=2 :  at 0x100b18210 word=0x100000009d9214 / at 0x100b74038 word=0x500000009d9214
目标 0x2b87d4 hits=0 ；目标 0x2b77c4 hits=0 ；目标 0x1da4e4 hits=0 ；目标 0x2c5a64 hits=0
```

**关键常量对照表（本轮新解）**

| 项 | 地址 / 值 | 原文或语义 |
|---|---|---|
| `rangeOfString:options:range:locale:` selector | GOT `0x100b64e88` → rebase `0x100ab80f7` | ASCII 原文 |
| `length` selector | GOT `0x100b645c0` → rebase `0x100ab7381` | ASCII `length` |
| `__swiftEmptyArrayStorage` | GOT `0x100b1d970` → **bind** `__swiftEmptyArrayStorage` | 结果数组初值（`1002235c0 ldr x28,[x28,#0x970]`） |
| `$sSSN`（String 的名义类型描述符？） | GOT `0x100b1c938` → **bind** `_$sSSN` | `100223534` 传给 `trimmingCharacters(in:)` 的协议/泛型实参槽 |
| `BookTextSearchResult` 描述符 | `0x1009d9214`（flags `0x10051`, kind 17） | 字段表 `0x100aa5cc8` |
| `BookTextSearchResult` 访问器 | `0x1001da4e4` → `0x10002aad8 singletonMetadata(cache 0x100b74010, desc 0x1009d9214)` | 元素类型 |
| `TextBlock` 访问器 | `0x1001bdce0` → `singletonMetadata(cache 0x100b737d0, desc 0x1009d8ecc)` | snippet 里的 `Optional<TextBlock>` |
| `Book` 访问器 | `0x1001bf3b0` | 取文本函数 `0x10021b5dc` 与 B 线后半段都用 |
| `BookTextSearchView` 访问器 | `0x1002acb1c`（metadata `+0x40`/`+0x44` → 字段偏移） | C 线 self 字段 |
| async 记录 | `0x100987c28` rel `-7140592` aux `0x110` | → `0x1002b8738` |
| 邻接记录（非本函数） | `0x100987c30` rel `-7097848` aux `0x20` | → `0x1002c2e38`（被 `1002b5f90 bl 0x1000c8334` 使用） |
| 回退小串 | `0x100223724..0x100223740` | 「正文」(6B) / 「Text」(4B) |
