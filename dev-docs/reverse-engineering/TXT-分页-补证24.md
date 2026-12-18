# TXT 分页 补证 24：`_userSubmittedSearch`（字段 #20）全读点闭合 + `w2` 名义类型 ABI 判定 + 闭包 `0x1002c6574` 消费方定性（负结果）

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次**：第 282 轮（2025-12-19 03:54–05:0x LCL）。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）；本轮新增 `r282_fn` 复用 `r276_fn.py`。
**主攻**：补证 23 未证实 **U1**（`w2` 名义类型）、**U2/U3**（闭包 `0x1002c6574` 的消费方 / 反查 bl 与相对引用）、**U4**（`_userSubmittedSearch` 全部读点）。
**次级**：U8（`0x1002b58bc` 与 `0x1002b5c40` 的重叠段，本轮已可定性）。

---

## 结论速览

| 补证 23 未证实项 | 本轮结论 | 关键证据（地址 / 原文） |
|---|---|---|
| **U4** `_userSubmittedSearch` 读点 | **闭合**：全部 **2 个纯读点** + **2 个写点**（另 1 个「读后条件清零」写点）= 全工程 4 个真实访问点；纯读点 R1 的语义 = 「查询串为空 + 已提交过搜索 ⇒ 渲染提示 `Text`，否则 `ScrollView`+`LazyVStack`+`ForEach` 结果列表」（§1-3b） | 读① `1002afcf4 ldrsw x8,[x21,#0x60]`（fn `0x1002af310`，body）；读②+写 `1002b5bd4`（fn `0x1002b58bc`）；写 `1002b5e30`/`1002b6074`（fn `0x1002b5c40`）。扫描方法：70 个 `bl 0x1002acb1c` → 65 fn → 36 条 `ldrsw …,#0x60` → 剔除 32 条同类名/析构伪命中 |
| **U1** `w2` 名义类型 | **闭合到「Bool（推断，高置信）」**：ABI 判据 = 只测 bit0（`tbz w8,#0x0`）、4 B 槽、3 个调用点只物化 0/1；`Int/Int32/2 值 enum/Bool?` 全部可排除。**仍不可恢复**：mangled 符号名（函数地址从未被物化） | `1002b5c64 stur w2,[x29,#-0xa4]`；`1002b5e28 ldur w8,[x29,#-0xa4]`；`1002b5e2c tbz w8,#0x0,0x1002b5e70`；`1002b1150 mov w2,#0x0` / `1002b6c18 mov w2,#0x1` / `1002ba6b8 mov w2,#0x1` |
| **U2** 闭包 `0x1002c6574` 消费方 | **部分闭合（负结果）**：在 fn `0x1002b4660` 内**没有任何** `bl`/`blr` 消费它；唯一读取是 48 B 块搬运（`1002b50c4`），搬到 `[x29,#-0x90]` 后该区块**再无读也无写** ⇒ 消费方不在本函数、不在本函数内任何 SwiftUI 调用点上。它的载体是一个含 `_EnvironmentKeyWritingModifier<Font?>` 的视图值（typeref 解码证据见 §三） | `1002b5014 add x8,x8,#0x574`（唯一物化）；`1002b5024 stp x8,x20,[x29,#-0xf8]`；`1002b50c4 ldp q0,q1,[x29,#-0x100]`；`1002b50c8 stp q0,q1,[x29,#-0x90]`；`1002b50fc bl 0x100029a38`（x0 = `&[-0xd0]`） |
| **U8** `0x1002b58bc` vs `0x1002b5c40` 空分支 | **闭合（定性）**：`0x1002b58bc` = 「输入变化的轻量路径」，全部 State 写都是**先读后比、变了才写**（去重写，避免 SwiftUI 重复刷新）；`0x1002b5c40` 的空 needle 分支 = 「提交入口的强制复位」，**无条件写** 4 个 State。二者并存不是重复实现，而是两条不同语义路径 | `1002b59cc cmp w26,w8` / `1002b59d0 b.eq 0x1002b59f4`（#11 去重）；`1002b5b34 cbz x20,0x1002b5b58`（#12）；`1002b5bb0 cbz x8,0x1002b5bd4`（#19）；`1002b5c00 cmp w8,#0x1` / `1002b5c04 b.ne 0x1002b5c20`（#20） |
| **U3** `0x1000c8334` 实参表 | 未动（本轮未复核），仍为未证实 | — |
| **U7** 内层 Task 目标 AF `0x100987cc0` | **闭合**：Task 闭包 `0x1002c4820`（aux 0x20）→ async 入口 **`0x1002bab34`**（AF 记录 `0x100987cb8`，aux 0x150，size 0x188）；抓取一个 Optional（payload 8 B + tag 1 B）；入口段分配 `Locale`/`URL`×2/`CharacterSet` 局部量 ⇒ 「编辑结果落盘」（推断） | 详见 §八：`rec 0x100987cc0 rel=-7091360 -> 0x1002c4820`；`rec 0x100987cb8 rel=-7131524 -> 0x1002bab34 aux=0x150`；`1002c4880 ldr w0,[x8,#0xcbc]`；`1002c48d0 b 0x1002bab34` |

---

## 一、U4：`_userSubmittedSearch`（`BookTextSearchView` 字段 #20，`State<Bool>`）全读点（闭合）

### 1-1 扫描方法与覆盖性论证

字段 #20 的地址在代码里只以「元数据 + 字段偏移向量」形式出现：

```text
offset(index) = [ BookTextSearchView_metadata + 0x10 + 4*index ]
index 20 → metadata + 0x10 + 80 = metadata + 0x60
```

因此任何访问都必须具备两个条件之一：**(a)** 手上有 `BookTextSearchView` 元数据（唯一来源 = 类型元数据访问器 `0x1002acb1c`，`localfn`，size 0x14）；**(b)** 手上有别人传进来的、由 `0x1002acb1c` 派生的元数据。

本轮做法（3 步，全部一次扫完 101 MB，单次 rg 0.25 s）：

```text
1) rg -n 'bl\s+0x1002acb1c\b' full.asm          → 70 条 bl（r282_bl_acb1c.txt）
2) 按 r176_fstarts.json 归并                      → 65 个函数
3) rg -n 'ldrsw\s+x[0-9]+, \[x[0-9]+, #0x60\]' full.asm   → 614 条
   与上一步的 65 个函数求交                        → 36 条命中，分属 13 个函数
```

（`ldrsw` 是唯一可能的取法：字段偏移向量元素是 `int32_t`，`ldr w` 无符号、`ldr x` 会一次吃掉 index 20 与 21 两个槽，均不成立。另有 10 处 `adrp+add 0x1002acb1c`（`adrp_index.txt` 行 45955/45986/46320/46388/46394/46472/46541/46557/46606/46612）把这些站点只当作**元数据访问器函数指针**传递，不会额外产生字段访问。）

### 1-2 36 条命中逐条判定

**真命中（4 条，全部落在 `BookTextSearchView` 家族内，基址 = `0x1002acb1c` 的返回值）**

| # | 站点 | 指令原文 | 角色 | 归属函数（`r276_fn`） |
|---|---|---|---|---|
| R1 | `0x1002afcf4` | `ldrsw x8, [x21, #0x60]` / `1002afcf8 add x8, x22, x8` / `1002afcfc ldrb w9,[x8]` / `1002afd00 ldr x8,[x8,#0x8]` | **纯读**（把 `State<Bool>` 16 B 抄进 `[x29,#-0x100]`，再 `1002afd14 bl 0x1009740e4 State.wrappedValue.getter`，结果在 `1002afd1c ldrb w8,[x19,#0x1d8]` 取回，`1002afd20 cmp w8,#0x1` 判真假） | fn `0x1002af310`（size 0x13f0，视图 body 构建体） |
| W1 | `0x1002b5e30` | `ldrsw x8, [x21, #0x60]` → `1002b5e6c bl 0x1009740f0`（`State.wrappedValue.setter`） | **写 true**，被 `1002b5e2c tbz w8,#0x0`（`w2`）闸住 | fn `0x1002b5c40`（size 0x47c） |
| W2 | `0x1002b6074` | `ldrsw x8, [x21, #0x60]` → `1002b608c sturb wzr,[x29,#-0x78]` → `1002b6098 bl 0x1009740f0` | **写 false**（空 needle 的 reset 分支，无条件） | fn `0x1002b5c40` |
| R2+W3 | `0x1002b5bd4` | `ldrsw x8, [x22, #0x60]` → `1002b5bdc ldrb w22,[x8]` / `1002b5be0 ldr x19,[x8,#0x8]` → `1002b5bf8 bl 0x1009740e4`（读）→ `1002b5c00 cmp w8,#0x1` → `1002b5c04 b.ne 0x1002b5c20`（不是 true 就跳过）→ `1002b5c10 sturb wzr,[x29,#-0x80]` → `1002b5c1c bl 0x1009740f0`（写 false） | **读后条件清零**（`if _userSubmittedSearch { _userSubmittedSearch = false }`） | fn `0x1002b58bc`（size 0x384） |

**伪命中（32 条，剔除）**：7 个函数 `0x1002c16d8` / `0x1002c1e34` / `0x1002c26f8` / `0x1002c3284` / `0x1002c3bc0` / `0x1002c4b68` / `0x1002c5ac8`（每函数 4~5 条）+ fn `0x100364634`（1 条）。判别依据是**指令邻域形态**——它们的 `ldrsw …, #0x60` 后面固定是：

```text
1002c17fc ldrsw x8, [x23, #0x60]
1002c1800 add   x8, x21, x8
1002c1804 ldr   x0, [x8, #0x8]
1002c1808 bl    0x100976d00          ; swift_bridgeObjectRelease
1002c180c ldrsw x8, [x23, #0x64]     ; 紧接着继续 #0x64
```

即「按字段表顺序逐字段 release」的**结构体析构（destroy）序列**（`+0x8` = String 的堆指针字），基址 `x23` 是另一类型（字段 0x50/0x58/0x60/0x64 连续）的元数据，不是 `BookTextSearchView`；`0x100364f4c ldrsw x8,[x20,#0x60]` 同理（后面是 `sturb wzr,[x8,#-0x100]` 的清零写，属别的类型）。这也解释了「为什么一个函数里会有 4~5 条 `#0x60`」——它们不是对同一个 State 的多次访问。

⇒ **结论（闭合）**：`_userSubmittedSearch` 在全工程只有 **1 个纯读点**（`0x1002afcf4`）+ **1 个读后清零**（`0x1002b5bd4`）；写点 3 处（`0x1002b5e6c` true / `0x1002b6098` false / `0x1002b5c1c` false）。补证 23 §五 U4 的「读点未查」由此收口。

### 1-3 R1：唯一的纯读点决定什么（UI 语义）

`0x1002af310` 是 `BookTextSearchView` 的视图 body 构建体（size 0x13f0；含 `_ConditionalContent.storage` `0x100973628`、`ScrollView.init(_:showsIndicators:content:)` `0x100972e54`、`LazyVStack` `0x100972e18`、`ForEach` `0x100974264` 等）。R1 所在的判定链：

```text
1002afce0 bl 0x1009740e4            ; State.wrappedValue.getter（某个 State<String>，结果落到 [x19+0x1d8]）
1002afce4 ldr x0, [x19, #0x1d8]     ; String 第 1 字（大串 → 堆对象指针）
1002afce8 ldr x20, [x0, #0x10]      ; 堆对象 +0x10 = 字符数（count）
1002afcec bl 0x100976d00            ; swift_bridgeObjectRelease
1002afcf0 cbnz x20, 0x1002aff34     ; ★ 非空 → 走「另一支」
1002afcf4 ldrsw x8, [x21, #0x60]    ; ★★ R1：字段 #20 _userSubmittedSearch
1002afcf8 add x8, x22, x8
1002afcfc ldrb w9, [x8]             ; State<Bool> 的 value 字节（同函数 1002b5e38 同形态）
1002afd00 ldr  x8, [x8, #0x8]       ; State<Bool> 的 location
1002afd04 sturb w9, [x29, #-0x100]  ; 抄到栈（16 B）
1002afd08 stur x8, [x29, #-0xf8]
1002afd0c add x8, x19, #0x1d8       ; x8 = 间接返回槽
1002afd10 sub x20, x29, #0x100
1002afd14 mov x0, x25
1002afd18 bl 0x1009740e4            ; State.wrappedValue.getter → 写到 x8
1002afd1c ldrb w8, [x19, #0x1d8]    ; 取回 Bool
1002afd20 cmp w8, #0x1
1002afd24 b.ne 0x1002aff34          ; ★★ false → 0x1002aff34
1002afd28 ...                       ; ★★ true 分支
```

**true 分支（`0x1002afd28` 起）**：

```text
1002afd28..d50  把两个 Swift 字符串字面量拼成调参（x1 = 0x8000000000000000|0x1009b7a0, x3 = …|0x1009b7c0）
1002afd64 bl 0x10019c810            ; 本地 helper，返回一段 String（见下「helper 身份」）
1002afd68 mov x21, x1
1002afd74 bl 0x1002b739c            ; ★ 用返回的 String 构建「样式化 Text」（.font/.foregroundStyle/.frame）
1002afd7c bl 0x100976d00            ; release
1002afd80..f4  把结果写进视图值（x19+0x270 … x19+0x390）
1002afe14 bl 0x100029c5c / 1002afe44 bl 0x100973628   ; _ConditionalContent.storage
```

**else 分支（`0x1002aff34` 起）**：

```text
1002aff40 bl 0x1009740e4            ; 同一个 State<String> 再取一次
1002aff48 ldr x0, [x19, #0x1d8]
1002aff4c ldr x20, [x0, #0x10]
1002aff50 bl 0x100976d00
1002aff54 cbz x20, 0x1002b027c      ; 空 → 另一处
1002aff7c bl 0x100973994            ; Axis.Set.vertical
1002aff9c bl 0x1002c5930            ; 取内容闭包（thunk：1002affa4 处 adrp+add → 0x1002c5928）
1002affc4 bl 0x100972e54            ; ScrollView.init(_:showsIndicators:content:)，w1 = #0x1
```

**结论（事实 + 推断）**

- 事实：`_userSubmittedSearch == true`（且上面那个 `State<String>` 为空）时，走 `0x1002afd28` 分支 —— 调用 `0x10019c810` 生成一段 String，再调 `0x1002b739c` 把它渲染成 **一段样式化 `Text`**（`.font(Font.system(size:…))` + `.foregroundStyle(…)` + `.frame(…)`，见下条）；`false` 时走 `0x1002aff34` —— 构建 **`ScrollView(.vertical, showsIndicators: true)`**（内容闭包 `0x1002c5928`）。
- 事实（**本轮更正 4**，逐条按 `r176_fstarts` 边界 `0x1002b739c..0x1002b7668` 重取）：fn `0x1002b739c`（size 0x2cc）的 import 只有 `Text.init(_:)`(0x100973bb0) / `Font.Design.Ma`(0x100973a3c) / `Font.system(size:weight:design:)`(0x100973a9c) / `Text.font`(0x100973b8c) / `Text.foregroundStyle`(0x100973b74) / `Alignment.center`(0x100974360) / `_FlexFrameLayout`(0x1009732e0，即 `.frame(minWidth:idealWidth:maxWidth:minHeight:idealHeight:maxHeight:alignment:)`) ⇒ **一段样式化 `Text`**（文案 = `0x10019c810` 的返回值），**不是**结果列表。`LazyVStack`(0x100972e18)/`EdgeInsets`(0x100972db8)/`Edge.Set.horizontal`(0x1009739a0)/`PinnedScrollableViews.Ma`(0x100973718)/`HorizontalAlignment.leading`(0x100973574) 其实属于**下一个函数** `0x1002b7668`（size 0x15c）；`ForEach`(0x100974264)/`UUID.Ma`(0x100972824) 属于再下一个 `0x1002b77c4`（size 0x1bc）。这两个「列表」函数在本函数内**没有** `bl` 直调（`rg 'bl\s+0x1002b7668|bl\s+0x1002b77c4'` → 0 条），即结果列表不走 R1 的 true 分支。
- 推断（依据：上两条 + 字段名 `_userSubmittedSearch`）：`_userSubmittedSearch` 是「用户主动提交过一次搜索」的黏性标记——它决定「**输入框为空**时是否显示这段样式化提示文案（`0x19c810` 生成、`0x1002b739c` 渲染）」；为 `false`（或那个 `State<String>` 非空）时改走 `0x1002aff34`，走 `ScrollView` + 闭包 `0x1002c5928` —— 该闭包尾跳 `0x1002b7668`（`LazyVStack`）再 `0x1002c59c8` → `0x1002b77c4`（`ForEach`），即**结果列表**（见 §1-3b）。**未证实**：`0x10019c810` 产出的具体文案文字、以及那个 `State<String>` 的字段号（本轮未逐条钉死）。
- `0x10019c810`（size 0x2f8）的身份：import 集合含 `String.init(format:locale:arguments:)`(0x100974990)、`Locale.init(identifier:)`(0x100972830)、`Locale.Ma`(0x100972938)、`String._bridgeToObjectiveC()`(0x100974948)、`String._unconditionallyBridgeFromObjectiveC(_:)`(0x10097496c)、`objc_msgSend`(0x100976964)、`View.modifier(_:)`(0x100973f4c)、`Hasher._seed`(0x10097601c) ⇒ 一个「本地格式化/文案」helper（返回 String 在 x0:x1，调用侧 `1002afd68 mov x21, x1` 后 `1002afd7c bl swift_bridgeObjectRelease` 证实返回值是 String）。

### 1-3b 补：else 分支（`0x1002aff34`）里的 ScrollView 就是结果列表（本轮追加证据）

```text
1002affa4 adrp x2, 0x1002c5000 / add x2, x2, #0x928      ; ScrollView 内容闭包 = 0x1002c5928
1002affc4 bl   0x100972e54                                ; ScrollView.init(_:showsIndicators:content:)（w1 = #0x1）
1002c5928 ? → 1002c592c b 0x1002b7668                      ; ★ 该闭包（thunk）直接尾跳 LazyVStack 构建体
1002b7668 (size 0x15c)  LazyVStack(alignment:spacing:pinnedViews:content:) 0x100972e18 / EdgeInsets 0x100972db8
                        / Edge.Set.horizontal 0x1009739a0 / PinnedScrollableViews.Ma 0x100973718
                        / HorizontalAlignment.leading 0x100973574
1002c59c8 (size 0xc) → 1002c59d8 b 0x1002b77c4             ; ★ ForEach 构建体
1002b77c4 (size 0x1bc)  ForEach.init(_:id:content:) 0x100974264 / UUID.Ma 0x100972824 / OptionSet.rawValue 0x100976154
```

（`rg -N '1002b7668|1002b77c4' full.asm | rg -v '^1002b(7668|77c4):'` → 仅两条：`1002c592c: b 0x1002b7668` 与 `1002c59d8: b 0x1002b77c4`；`adrp_index.txt` 里无 0x1002b7668 / 0x1002b77c4 的直接物化 ⇒ 二者只经这两个 thunk 被用。）

⇒ 修正后的 R1 分支语义（**事实**）：

| 条件 | 分支 | 渲染内容 |
|---|---|---|
| `<State<String>> 非空`（`1002afcf0 cbnz x20`） | `0x1002aff34` | `ScrollView(.vertical, showsIndicators: true) { LazyVStack { ForEach(…) } }` = **结果列表** |
| `<State<String>> 为空` 且 `_userSubmittedSearch == true` | `0x1002afd28` | 样式化 `Text`（`0x10019c810` 生成的文案） |
| 其余 | `0x1002aff34` | 同上「结果列表」 |

**推断**：`_userSubmittedSearch` 的作用 = 「**用户主动提交过搜索**」时，即使当前查询串为空也**不再**显示结果列表，而是换成一段提示文案（`ScrollView`/`LazyVStack`/`ForEach` 只在 else 分支构建）。这正好解释了它为什么只在「用户提交」这条链上被置 true（`w2=1` 的两个调用点：`.onSubmit` 与 async 应用编辑），而程序化套用 `initialQuery` 传 `w2=0`。

### 1-4 R2+W3：`0x1002b58bc` 里的读后清零（上下文原文）

```text
1002b5bd4 ldrsw x8, [x22, #0x60]      ; ★ 字段 #20 _userSubmittedSearch（此函数 x22 = 元数据）
1002b5bd8 add   x8, x19, x8           ; x19 = self
1002b5bdc ldrb  w22, [x8]             ; State<Bool>.value
1002b5be0 ldr   x19, [x8, #0x8]       ; State<Bool>.location
1002b5be4 sturb w22, [x29, #-0x70]
1002b5be8 stur  x19, [x29, #-0x68]
1002b5bf4 mov   x0, x21
1002b5bf8 bl    0x1009740e4           ; State.wrappedValue.getter → [x29,#-0x80]
1002b5bfc ldurb w8, [x29, #-0x80]
1002b5c00 cmp   w8, #0x1
1002b5c04 b.ne  0x1002b5c20           ; 不是 true → 直接返回（不写）
1002b5c08 sturb w22, [x29, #-0x70]
1002b5c0c stur  x19, [x29, #-0x68]
1002b5c10 sturb wzr, [x29, #-0x80]    ; 新值 = false
1002b5c14 sub   x0, x29, #0x80
1002b5c18 mov   x1, x21
1002b5c1c bl    0x1009740f0           ; State.wrappedValue.setter → _userSubmittedSearch = false
1002b5c20 sub   sp, x29, #0x50        ; 收尾
```

⇒ 语义：**只在原值为 `true` 时才写 `false`**（去重写）。这与 §四（U8）的「轻量路径全部去重写」一致。

---

## 二、U1：`w2` 的名义类型（`Bool`，ABI 级闭合；符号名不可恢复）

### 2-1 参数面事实（本轮复核，逐条给原文）

`0x1002b5c40`（fn 大小 0x47c，下一函数起点 `0x1002b60bc`）的序言：

```text
1002b5c40 stp  x28, x27, [sp, #-0x60]!
1002b5c48 stp  x24, x23, [sp, #0x20]
1002b5c50 stp  x20, x19, [sp, #0x40]
1002b5c58 add  x29, sp, #0x50
1002b5c5c sub  sp, sp, #0x60
1002b5c60 mov  x19, x20                  ; self 先保存到 x19（后面 x19 + 字段偏移 = 视图值）
1002b5c64 stur w2, [x29, #-0xa4]         ; ★ 唯一的入参 w2 落栈（4 字节）
1002b5c68 mov  x27, x1                   ; String 第 2 字
1002b5c6c mov  x28, x0                   ; String 第 1 字
```

调用约定（三条独立证据）：`x20 = self`（Swift `swiftself`，因为 `1002b5d28 add x8, x20, x8` 直接把字段偏移加到 `x20` 上，且 `1002b5c60` 之前没有任何对 `x20` 的写）；`x0:x1 = String`；`w2 = 标志位`。

`w2` 的读写完全闭合在两点（`rg '#-0xa4'` 在该函数 dump 内只有两行）：

```text
1002b5c64 stur w2, [x29, #-0xa4]         ; 写
1002b5e28 ldur w8, [x29, #-0xa4]         ; 读（全函数唯一）
1002b5e2c tbz  w8, #0x0, 0x1002b5e70     ; ★ 只测 bit0，== 0 就跳过 1002b5e30..0x1002b5e6c
```

被闸住的块（写 `_userSubmittedSearch = true`）：

```text
1002b5e30 ldrsw x8, [x21, #0x60]         ; 字段 #20
1002b5e34 add  x8, x19, x8
1002b5e38 ldrb w9, [x8]                  ; State<Bool>.value（1 字节）
1002b5e3c ldr  x8, [x8, #0x8]            ; State<Bool>.location
1002b5e40 sturb w9, [x29, #-0x68]
1002b5e44 stur x8, [x29, #-0x60]
1002b5e48 mov  w8, #0x1
1002b5e4c sturb w8, [x29, #-0x78]        ; 新值 = true（1 字节 sturb）
1002b5e50..e60  lazyGetMeta(cache 0x100b70ff0, typeref 0x10097be70) = State<Bool>
1002b5e6c bl   0x1009740f0                ; State.wrappedValue.setter
```

三个调用点（`rg 'bl\s+0x1002b5c40'` 全二进制仅 3 条，本轮逐条看前一条指令）：

| 调用点 | 指令原文 | 上游语义（补证 23 §三） |
|---|---|---|
| `0x1002b1158` | `1002b1150 mov w2, #0x0` | fn `0x1002b0c20`「套用 `initialQuery`」：**程序化**发起的搜索，不算用户提交 |
| `0x1002b6c20` | `1002b6c18 mov w2, #0x1` | fn `0x1002b6b54`，挂在 `.onSubmit(of: .text)` 的动作闭包上 |
| `0x1002ba6c0` | `1002ba6b8 mov w2, #0x1` | fn `0x1002ba140`，async「应用编辑」流程的续体 |

**「符号名不可恢复」的证明**（决定了 U1 只能做到 ABI 级）：

```text
$ rg -n '1002b5c40' adrp_index.txt          → 0 条（地址从未被 adrp+add 物化）
$ rg -N '1002b5c40' full.asm | rg -v 'bl\s+0x1002b5c40'
1002b5c40:  stp x28, x27, [sp, #-0x60]!     → 仅函数自身定义行
```

⇒ 该函数**从未作为函数值/闭包/协议见证被传递**，因此：
- 不会有 `partial apply forwarder for …` 之类的 mangled 名字点；
- 不会有「函数类型」（`ySS_Sbtc` 之类）的 typeref 记录把它和 `Sb` 绑在一起烤进二进制（本轮顺手查了全二进制里 `SS_Sb` 片段：`SS_SbtF`×3、`SS_SbtcfC`×1、`SS_Sbtcf`×1、`SS_Sbtc`×2 —— 没有任何一条能追到 `0x1002b5c40`，因为该函数不取地址）。

### 2-2 ABI 判据表（逐候选排除）

| 候选名义类型 | 该类型在 arm64 Swift ABI 下的 callee 侧代码形态 | 本函数实测 | 判定 |
|---|---|---|---|
| **`Swift.Bool`**（IR 里是 `i1`，ABI 只保证 bit0） | `tbz w?, #0` 或 `tst w?, #1`；**不会**用 `cbz` 整字判（高位是垃圾） | `1002b5e2c tbz w8, #0x0, …` | **命中** |
| `Swift.Int`（i64） | `cbz x?` / `cbnz x?` / `cmp x?, #0` | 无（是 `w` 寄存器 + `tbz`） | 排除 |
| `Swift.Int32` / `UInt32` | `cbz w?` / `cmp w?, #0`（整字判非零） | 无 | 排除 |
| `Swift.Int8` / `UInt8` | `ldrb`/`sturb` + `cbz w?` | 落栈是 `stur w`（4 B），测试是 `tbz` | 排除 |
| 无载荷 2 值 `enum` | tag 走 `ldrb`，判等走 `cmp w?, #1`（或 `cbz`） | 无 `cmp`，是 `tbz #0` | 排除 |
| `Bool?`（`Optional<Bool>`） | 2 字节（value+tag），先测 tag：`tbnz w?, #1` / `tbz`+`cmp` | 只有 1 个 4 B 槽、只测 bit0、无 tag 判定 | 排除 |
| 位掩码 `OptionSet` | 底层是 `Int`（8 B），`tst x?, #1` | `w` 寄存器 | 排除 |

### 2-3 落栈宽度疑点（诚实记录 + 全样本统计）

反直觉的一点：Swift 里 `Bool` 局部量在本二进制里确实是 **1 字节**写（同函数 `1002b5e4c sturb w8, [x29, #-0x78]` 写 true；`1002b5a88 / 1002b5c10 / 1002b608c sturb wzr` 写 false），但**入参 w2 却用 `stur w`（4 字节）落栈**。若只拿这条对比，会误判成「不是 Bool」。

本轮为此做了**全样本统计**（新脚本 `r282_prologue.py`：一次流式读 `full.asm`，对 `r176_fstarts.json` 里 30,460 个函数各取前 16 条指令，统计「序言里对入参寄存器的落栈宽度」）：

```text
fns seen 30460
prologue byte-spill fns (sturb/str w): 21      ← 其中 sturb 只有 1 个（0x1005253e8 sturb w0,[x29,#-0x38]），其余 20 个是 str wN,[sp,…]
prologue word-spill fns (stur w):      34      ← 本函数在列：1002b5c40 1002b5c64 stur w2, [x29, #-0xa4]
prologue dword-spill fns (stur x):    338
```

⇒ 结论：**这个编译器在序言里溢出入参时以 `stur w`（4 B）/`stur x`（8 B）为主，1 字节 `sturb` 溢出几乎不存在（30,460 个函数里只有 1 例）**。所以「4 字节落栈」不能作为非 Bool 的证据，宽度判据在本样本上**中性**，判定按 §2-2 的 bit0-only 测试来下。

### 2-4 U1 结论

- **事实**：`w2` 只测 bit0；被它闸住的是 `BookTextSearchView._userSubmittedSearch = true`（字段 #20）这一条写；三个调用点全部只物化 `0`/`1`。
- **推断（高置信）**：`w2` 的名义类型是 `Swift.Bool`。依据：Swift `if flag { … }` 对 `Bool` 形参的固定代码生成就是 `tbz w?, #0`（ABI 只保证 bit0），而 `Int/Int32/enum/Bool?/OptionSet` 各自的形态（§2-2）全不匹配。
- **未证实**：源码方法名与参数名（mangled 名不可得，§2-1）；`0x1002b5c40` 是否带默认参数（三个调用点无一省略 w2，看不出默认值）。

---

## 三、U2/U3：闭包 `0x1002c6574` 的消费方 —— 负结果（本函数内无消费者）

### 3-1 闭包本体全文（size 0x50，`r176_fstarts`：0x1002c6574..0x1002c65c4）

```text
1002c6574 stp  x22, x21, [sp, #-0x30]!
1002c6578 stp  x20, x19, [sp, #0x10]
1002c657c stp  x29, x30, [sp, #0x20]
1002c6580 add  x29, sp, #0x20
1002c6584 mov  x19, x1                 ; 入参 String 第 2 字
1002c6588 mov  x21, x0                 ; 入参 String 第 1 字
1002c658c mov  x0, #0x0
1002c6590 bl   0x1002acb1c             ; BookTextSearchView 元数据
1002c6594 ldur x8, [x0, #-0x8]         ; VWT
1002c6598 ldrb w8, [x8, #0x50]         ; 对齐掩码（低 8 位）
1002c659c add  x9, x8, #0x10
1002c65a0 bic  x8, x9, x8              ; ★ alignUp(0x10, align)
1002c65a4 add  x20, x20, x8            ; self = 闭包上下文(box) + alignUp(0x10, align)
1002c65a8 mov  x0, x21
1002c65ac mov  x1, x19                 ; 把入参 String 原样转交
1002c65b0 bl   0x1002b58bc             ; 「文本变化处理」（本报告 §1-4）
1002c65b4 ldp  x29, x30, [sp, #0x20]
1002c65b8 ldp  x20, x19, [sp, #0x10]
1002c65bc ldp  x22, x21, [sp], #0x30
1002c65c4 b    0x1002c62e4             ; ★ 尾跳：同一个包装器 → 同一个调用点 2
```

⇒ 语义（事实）：`(String) -> Void`；先 `0x1002b58bc(newText)`（trim → 去重更新 `_queryIsEmpty`，若在搜索则 `Task.cancel` + `_isSearching=false`，清 `_editMessage/_results/_searchedQuery/_userSubmittedSearch`），再尾跳 `0x1002c62e4` → `0x1002b6b54`（读 `_inputDraft._query` 后 `0x1002b5c40(query, userSubmitted: true)`）。

### 3-2 物化点唯一性（事实）

```text
adrp_index.txt:46721   1002b5014  1002c6000  574  add  1002c6574
$ rg -N '1002c6574' full.asm
1002c6574:  stp x22, x21, [sp, #-0x30]!        ← 只有函数自身定义行，无 bl、无第二处物化
```

物化现场（fn `0x1002b4660`，size 0x125c，帧 `sub sp, sp, #0x2c0`，`x29 = sp_after + 0x50`）：

```text
1002b4ea8 add  x8, x26, #0x10           ; x26 = 对齐掩码
1002b4eac bic  x27, x8, x26             ; x27 = alignUp(0x10, align)
1002b4eb0 add  x23, x27, x23            ; 箱 size = alignUp(0x10) + Size(视图值)
1002b4eb4 adrp x0, 0x100b2b000 / add x0, x0, #0x690     ; 闭包上下文类元数据
1002b4ecc bl   0x100976ca0              ; swift_allocObject → x20 = box
1002b4ed4 add  x1, x0, x27              ; dst = box + alignUp(0x10)
1002b4ee4 bl   0x10002962c              ; VWT[0x20] = initializeWithTake(box+0x10 ← 视图值副本)
...
1002b5010 adrp x8, 0x1002c6000
1002b5014 add  x8, x8, #0x574           ; ★ x8 = 0x1002c6574（闭包 fn）
1002b5024 stp  x8, x20, [x29, #-0xf8]   ; ★ 厚闭包 (fn, ctx) 存 [x29-0xf8]
1002b5028 stp  x22, x19, [x29, #-0xe8]  ; keyPath(x22) + Font(x19)
1002b502c stur x0, [x29, #-0xd8]        ; 一个 retained 对象
```

同一个 48 字节块 = `{ byte@-0x100, fn@-0xf8, ctx@-0xf0, keyPath@-0xe8, Font@-0xe0, obj@-0xd8 }`，其中 `x22 = swift_getKeyPath(0x100987438)`（`1002b4f48 bl 0x100976e98`）、`x19 = Font.system(size:18, weight:design:)`（`1002b4f20 bl 0x100973a9c`，`1002b4f10 fmov d0,#18.0`）。

### 3-3 全函数内**没有**消费者（事实，三层验证）

1. **无 `bl`**：该函数 106 个 `bl` 已全量列出（`rg -n 'bl( |\t)' r276_b4660.txt`）。带「一个 `(String) -> Void` 形参」的 SwiftUI API 一个都没有；唯一带闭包形参的调用是 `.onSubmit(of:_:)`（`1002b52d0 bl 0x100973f70`，其动作闭包 = `0x1002c65c4`，`() -> Void`，见补证 23 §三-2）、`Button(action:label:)`（`1002b54a0 bl 0x10097412c`）、`Binding(get:set:)`（`1002b4df8 bl 0x100974204`，get/set = `0x1002c64b8`/`0x1002c6514`）。
2. **无 `blr`**：11 处 `blr` 全是值见证/协议见证调用（`x8` = `[metadata-8]` 表项），没有一处把该闭包装进 x1/x2。
3. **唯一读取 = 一次 32 B 向量读，且读到的区块此后既无读也无写**：

```text
1002b50c4 ldp  q0, q1, [x29, #-0x100]   ; q0 = {byte, fn}，q1 = {ctx, keyPath}
1002b50c8 stp  q0, q1, [x29, #-0x90]    ; → [x29-0x90 .. x29-0x70)
1002b50cc ldur q0, [x29, #-0xe0]        ; {Font, obj}
1002b50d0 stur q0, [x29, #-0x70]        ; → [x29-0x70 .. x29-0x60)
```

用 `r282_u2_slot.py`（本轮新脚本）枚举该函数 1174 行内所有形如 `[x29, #-0xNN]` / `sub x?, x29, #NN` 的栈引用，取 NN ∈ [0x58, 0x98] 且地址 > `0x1002b50c8` 的命中：**只有 1 条，就是上面那个 `stur q0, [x29, #-0x70]` 自己**；同时检查 `sp` 基址（`rg 'sp, #0x(1|2|3)'`）与 `x29±` 形式的取址，也**没有**任何寄存器被算成 `&[-0x90]`（唯一的 `sub x?, x29, #0x90` 在 `0x1002b56a4`，紧随其后 `ldur x8,[x8,#-0x100]` 读的是 `[x29-0x190]`，与本案无关）。

### 3-4 但该区块并没被「丢弃」：它与相邻 64 B 拼成一个 0x70 B 的值

```text
1002b50d4 sub  x8, x29, #0x40 / 1002b50d8 ldur q0,[x8,#-0x100]   ; 读 [x29-0x140]（16 B）
1002b50dc sub  x8, x29, #0x30 / 1002b50e0 ldur q1,[x8,#-0x100]   ; 读 [x29-0x130]
1002b50e4 stp  q0, q1, [x29, #-0xd0]                             ; → [-0xd0 .. -0xb0)
1002b50e8 sub  x8, x29, #0x10 / 1002b50ec ldur q0,[x8,#-0x100]   ; 读 [x29-0x110]
1002b50f0 sub  x8, x29, #0x20 / 1002b50f4 ldur q1,[x8,#-0x100]   ; 读 [x29-0x120]
1002b50f8 stp  q1, q0, [x29, #-0xb0]                             ; → [-0xb0 .. -0x90)
1002b50fc sub  x0, x29, #0xd0
1002b5100 mov  x1, x21        ; 0x100b788d8（lazy 缓存槽）
1002b5104 mov  x2, x22        ; 0x100987db8（typeref）
1002b5108 bl   0x100029a38    ; ★ 通用「按 typeref 取表 → 调表项[0x08](x0 = 值指针)」
```

数值对得上：`0x40 + 0x30 = 0x70`，即 **`[-0xd0 .. -0x60)` 正好是一个 0x70 字节的 Swift 值**，其后 0x30 字节就是 §3-2 的闭包块。⇒ 对「唯一读取」的正确解释是：**闭包被当成这个 0x70 B 值的一个存储字段，整体以指针形式交给 `0x100029a38` 的表项调用**（函数自己不读字段，callee 读）。

**这个 0x70 B 值是什么类型**（typeref 解码，`r251_typeref.py` 原文）：

```text
0x100987db8 -> 0x100a3c454 len=42  02 83 ea 0d 00 79 41 41 79 01 02 e0 f9 ff 02 6d f3 0d 00 79 02 2f f5 0d 00 53 67 47 47 02 f6 f1 0d 00 79 02 f8 fa 0d 00 47 47
  <02 0x100b1aed8 _$s7SwiftUI15ModifiedContentVMn>y
   AA y <01 0x1009da460 …> <>
   <02 0x100b1b7d0 _$s7SwiftUI30_EnvironmentKeyWritingModifierVMn> y <02 0x100b1b998 _$s7SwiftUI4FontVMn> Sg> G
   G
   <02 0x100b1b668 _$s7SwiftUI24_ForegroundStyleModifierVMn> y <02 0x100b1bf70 _$s7SwiftUI5ColorVMn> G
   G
```

即 `ModifiedContent<ModifiedContent<A, _EnvironmentKeyWritingModifier<Font?>>, _ForegroundStyleModifier<Color>>` —— **`.font(_:)` + `.foregroundStyle(_:)` 之后的视图类型**，与同区块里的 `KeyPath(0x100987438)`、`Font.system(size:18,…)` 字段完全吻合（`_EnvironmentKeyWritingModifier` 就是「一个 KeyPath + 一个值」）。同一对 (cache,typeref) 也在 `1002b507c bl 0x1000260c8` 出现过一次（`x0=0x100b788d8, x1=0x100987db8`）。

**`0x100029a38` 的身份**（`r282_lookup` 反查）：

```text
100029a38 …mov x19,x0 / mov x0,x1 / mov x1,x2 / bl 0x1000260c8 / mov x1,x0
100029a58 ldur x8, [x0, #-0x8] / 100029a5c ldr x8, [x8, #0x8] / 100029a60 mov x0,x19 / 100029a64 blr x8
```

`$ rg -N -c 'bl\s+0x100029a38' full.asm` → **3208** 处；且它的 `x1/x2` 实参在别处是对 `Font.Design?` 这种「无析构意义」的类型（`r251_typeref.py 100985360` → `<02 0x100b1b918 Font.DesignO>Sg` = `Font.Design?`）。⇒ 它是**按 typeref 解析出类型/一致性表、再调表项 `[+0x08]`、`x0 = 值指针`**的通用小 thunk；**推断**：最可能是「对该值执行某一固定见证槽（在 SwiftUI 视图值上常见的是 destroy / `_makeView` 类调用）」，而不是 `(String)->Void` 闭包的调用者。

### 3-5 U2/U3 结论

- **事实**：`0x1002c6574` 的消费方**不在** fn `0x1002b4660` 的任何 `bl`/`blr` 实参里；在函数体内它以「视图值的闭包字段」身份被拼进一个 0x70 B 的 `ModifiedContent<…_EnvironmentKeyWritingModifier<Font?>…_ForegroundStyleModifier<Color>>` 值，然后整值交给 `0x1002b5108 bl 0x100029a38`（表项 `[+0x08]` 调用，x0 = 值指针）。
- **推断（两条，都无法在本函数内进一步收敛）**：
  1. 若 `0x100029a38` 的表项是值见证（destroy 类），则该 0x70 B 值是**临时值**：闭包「构造 → 装入视图值 → 随值析构」后即消失，即本函数里的闭包是**从未被调用过的死值**（编译器没消掉是因为它落进了存储字段）。
  2. 若表项是某种「送交给 SwiftUI 的登记/渲染」入口，则消费方 = 该表项的实现（在 SwiftUI 侧，本二进制内不可见）。
- **可验证的下一步**（下轮建议，1 条命令）：解析 `0x1009da460` 那个符号引用（typeref 里的 `<01 …>`）确认 A 是哪个「内层视图」；若 A 是本 App 自己的 `View` 结构（例如某个 `SearchFieldView`），就能顺着它的 `body` 找到「读闭包字段 → `blr`」的调用点，从而给出闭包的最终消费者。本轮**未证实**该消费者的具体 API 名。

---

## 四、U8（次级）：`0x1002b58bc` 与 `0x1002b5c40` 空分支的重叠 —— 两条不同语义路径（定性闭合）

### 4-1 `0x1002b58bc`（size 0x384）逐段解剖

入参：`x0:x1 = String (newText)`（`1002b58e0 mov x20, x1` / `1002b58e4 mov x21, x0`），`x20 = self`（`1002b58dc mov x19, x20`）——**没有 w2**。

| 段 | 地址 / 指令原文 | 语义 |
|---|---|---|
| trim | `1002b5944 bl 0x100975638`（`$sSy10FoundationE18trimmingCharacters2inSSAA12CharacterSetV_tF`） | `let t = newText.trimmingCharacters(in: .whitespacesAndNewlines)` |
| 判空 | `1002b5968 ubfx x8,x21,#56,#4` / `1002b5970 tst x21,#0x2000000000000000` / `1002b5974 csel x23,x9,x8,eq` / `1002b5978 cmp x23,#0x0` / `1002b597c cset w26, eq` | `w26 = t.isEmpty`（smol 串长度模板） |
| 元数据 | `1002b5984 bl 0x1002acb1c` → `1002b5988 mov x22, x0` | `x22 = BookTextSearchView 元数据` |
| **#11 `_queryIsEmpty`（去重写）** | `1002b598c ldrsw x8,[x0,#0x3c]` / `1002b5994 ldrb w25,[x8]` / `1002b59c4 bl 0x1009740e4`（getter）/ `1002b59c8 ldurb w8,[x29,#-0x80]` / **`1002b59cc cmp w26, w8` / `1002b59d0 b.eq 0x1002b59f4`** / 否则 `1002b59d4..59f0` 写回 | `if _queryIsEmpty != t.isEmpty { _queryIsEmpty = t.isEmpty }` |
| **#15 `_isSearching`（只读）** | `1002b59f4 ldrsw x8,[x22,#0x4c]` / getter / **`1002b5a1c cmp w8,#0x1` / `1002b5a20 b.ne 0x1002b5a9c`** | 只有「正在搜索」才继续取消任务 |
| #17 `_searchTask` + cancel | `1002b5a24 ldrsw x8,[x22,#0x54]` / `1002b5a28 ldr q0,[x19,x8]` / getter / `1002b5a50 cbz x20,0x1002b5a80` / **`1002b5a74 bl 0x1009750bc`（`$sScT6cancelyyF` = `Task.cancel()`）** / `1002b5a7c bl 0x100977030`（release） | `_searchTask?.cancel()` |
| **#15 写 false** | `1002b5a88 sturb wzr,[x29,#-0x80]` / `1002b5a98 bl 0x1009740f0` | `_isSearching = false` |
| **#16 `_editMessage`（24 B，去重写）** | `1002b5a9c ldrsw x8,[x22,#0x50]` / `1002b5aa4 ldp x24,x25,[x8]` / `1002b5aa8 ldr x26,[x8,#0x10]` / getter / **`1002b5ad4 ldur x0,[x29,#-0x78]` / `1002b5ad8 cbz x0,0x1002b5af8`** / `1002b5ae8 stp xzr,xzr` + setter | 非空才清空 |
| **#12 `_results`（去重写）** | `1002b5af8 ldrsw x8,[x22,#0x40]` / getter / `1002b5b28 ldur x0,[x29,#-0x80]` / `1002b5b2c ldr x20,[x0,#0x10]` / **`1002b5b34 cbz x20,0x1002b5b58`** / 否则 `1002b5b40 ldr x8,[0x100b1d970 __swiftEmptyArrayStorage]` + setter | 非空才置空数组 |
| **#19 `_searchedQuery`（去重写）** | `1002b5b58 ldrsw x8,[x22,#0x5c]` / getter / `1002b5ba0..bac` smol 长度模板 / **`1002b5bb0 cbz x8,0x1002b5bd4`** / 否则 `1002b5bbc mov x8,#-0x2000000000000000`（= `0xE000…` 空 smol 串）+ setter | 非空才置 `""` |
| **#20 `_userSubmittedSearch`（读后条件清）** | `1002b5bd4 ldrsw x8,[x22,#0x60]` / getter / `1002b5c00 cmp w8,#0x1` / `1002b5c04 b.ne 0x1002b5c20` / `1002b5c10 sturb wzr,[x29,#-0x80]` / `1002b5c1c bl 0x1009740f0` | `if _userSubmittedSearch { _userSubmittedSearch = false }` |

### 4-2 与 `0x1002b5c40` 空分支的差别（三条）

1. **`_queryIsEmpty`（字段 #11）与 `_editMessage`（字段 #16）只由 `0x1002b58bc` 维护**。`0x1002b5c40` 全程只碰 #17/#19/#20/#15/#12（补证 23 §2-1 的字段表：`0x54`=#17、`0x5c`=#19、`0x60`=#20、`0x4c`=#15、`0x40`=#12），**不写 #11、不写 #16**。
2. **写策略相反**：`0x1002b58bc` 的每一次 State 写前都有一次「读 + 比较 + 相等则跳过」（`b.eq`/`cbz` 五处），是**去重写**；`0x1002b5c40` 的空 needle 分支是**无条件写**（`1002b6000` 一带直接 `stp xzr,x8` 造空串 → setter，无比较）。
3. **是否处理任务**：`0x1002b58bc` 只在 `_isSearching == true` 时 `Task.cancel()`；`0x1002b5c40` 在函数最开头**无条件** `Task.cancel()`（补证 23 §2-3 的 A 段，`1002b5d24..d8c`）。

### 4-3 结论（推断 + 依据）

- **推断**：`0x1002b58bc` 是「**输入框文本变化**」这条热路径（每次按键都跑，所以必须去重写以免 SwiftUI 反复失效刷新，并且只在真在搜时才取消任务）；`0x1002b5c40` 是「**发起搜索**」的统一入口（调用者只有 3 个：套用 `initialQuery`、`.onSubmit`、async 应用编辑），它的空 needle 分支表示「提交了一个空查询」→ 必须把 4 个 State 强制归零。
- **依据**：§4-1/§4-2 的指令级差异；`0x1002b58bc` 的唯一上游是闭包 `0x1002c6574`（`(String) -> Void`，见 §三），而 `0x1002c6574` 的形态就是文本变化回调；`0x1002b5c40` 的 3 个调用点在补证 23 §三已定名。
- **未证实**：`0x1002b58bc` 是否就是源码里的 `onChange(of: draft.query)` / `Binding.set` 回调（其唯一入口 `0x1002c6574` 的消费者本身未定，见 §3-5）。

---

## 五、更正

### 更正 1（对补证 23 §三-3 的「闭包 0x1002c64b8 / 0x1002c6514」）

补证 23 写：「该 fn 的 `Binding<String>`（`1002b4df8 bl 0x100974204`）的两个闭包是 `0x1002c64b8`（get → `0x1002ad848`）与 `0x1002c6514`（set → `0x1002c6560 bl 0x1002ad9f8`）」。

**实测**：`0x1002c64b8` 与本轮主攻的 `0x1002c6514` 都是 **12 字节的转发前缀（thunk）**，不是闭包本体：

```text
1002c64b8 adrp x0, 0x1002ad000
1002c64bc add  x0, x0, #0x848
1002c64c0 b    0x1002c64c4            ; 本体起点（size 0x50），x0 = 0x1002ad848 被当成「目标函数」存到 [sp,#0x8]，最后 1002c6510 br x3

1002c6514 adrp x1, 0x10029e000
1002c6518 add  x1, x1, #0xe74
1002c651c b    0x1002c6520            ; 本体起点（size 0x54），x1 = 0x10029ee74（fn 0x10029ee74..0x10029ef98，size 0x124）作为第 4 实参传给 0x1002ad9f8
```

本体 `0x1002c64c4` / `0x1002c6520` 的形态是「取 `Box + alignUp(0x20, align)` 当 self（`1002c64ec add x9,x8,#0x20 / 1002c64f0 bic x8,x9,x8`），把 `box+0x10` 的两个字当参数，再尾跳/调用 `0x1002ad848`（get）/ `0x1002ad9f8`（set）」——即**带 actor-pair（box+0x10 存 `(MainActor.shared, 见证表)`）的转发器**，payload 偏移是 `alignUp(0x20)`；而本轮主攻的 `0x1002c6574` 本体用的是 `alignUp(0x10)`（`1002c659c add x9,x8,#0x10`）——**两类闭包上下文的 payload 偏移公式不同**（有无 actor-pair），这解释了补证 23 观察到的「`0x1002c6574` 的 `self` 偏移与别处不一致」。
影响面：只影响命名精度，不影响补证 23 §三-2 的结论（get/set 目标函数仍是 `0x1002ad848` / `0x1002ad9f8`）。

### 更正 2（对补证 23 §三-2 (b) 的「96 B」）

补证 23 写 `0x1002c6574` 为「96 B」。按 `r176_fstarts.json`：`0x1002c6574 .. 0x1002c65c4`，**size = 0x50 = 80 B**（27 条指令，含 4 条 `stp/ldp` 保存恢复）。同段的 `0x1002c65c4`（size 0x4，`b 0x1002c62e4`）是独立函数条目。

### 更正 3（对补证 23 §一-2（2）的补注，非矛盾）

补证 23 把 `1002b5e28 tst x20, #0x2000000000000000` 记为「会 → 空串 reset 分支」。本轮在 `0x1002b58bc` 里读到同一模板的完整形态（`1002b5968 ubfx / 1002b5970 tst #0x2000000000000000 / 1002b5974 csel / 1002b5978 cmp / 1002b597c cset w26, eq`），确认它算出的就是「`trimmed.count == 0`」的 Bool，结论不变。

### 更正 4（本轮自查：`0x1002b739c` 不是「结果列表」）

本轮初稿曾把 `0x1002b739c` 判为「`LazyVStack` + `ForEach` 结果列表」，依据是 `rg '^1002b7[3-9a-f][0-9a-f]{2}.*bl 0x1009'` 的宽前缀命中。按 `r176_fstarts` 精确边界（`0x1002b739c..0x1002b7668`）重取后：该函数只用 `Text(_:)`/`Text.font`/`Text.foregroundStyle`/`Font.system`/`Font.Design.Ma`/`Alignment.center`/`_FlexFrameLayout` ⇒ **一段样式化 `Text`**；`LazyVStack` 等属于 `0x1002b7668`、`ForEach`/`UUID` 属于 `0x1002b77c4`（两个相邻函数），且它们在本函数内无 `bl` 直调。§1-3 已按此修正（结论方向不变：R1 的 true 分支渲染的是提示文案，不是列表）。

---

## 六、未证实 / 待验证（本轮遗留）

- **V1（U2 的终点）**：闭包 `0x1002c6574` 的**实际调用点**（读该视图字段并 `blr` 的那条指令）未找到。已知它被装进 0x70 B 的 `ModifiedContent<…>` 值后交给 `0x1002b5108 bl 0x100029a38`。下一步：解码 typeref `0x100987db8` 里的 `<01 0x1009da460 …>`（内层视图 A 的类型描述符），若 A 是 App 自己的 `View`，就在 A 的 `body` 里找「读闭包字段 → `blr`」。
- **V2（U1 的符号名）**：`0x1002b5c40` 无 mangled 名（地址从未被物化，§2-1）。源码方法名只能靠上游语义猜（**不写进结论**）。
- **V3（U3）**：`0x1000c8334`（内联 `swift_task_create_common`）的实参表本轮未复核；补证 23 的 isolation 结论仍为推断。
- **V4**：`0x10019c810` 产出的具体文案（两个字符串字面量在 `0x1009b7a0` / `0x1009b7c0`，`movk` 拼出的长度字 `0xD000_0000_0000_0019`）未解码；`0x1002c5928`（`ScrollView` 内容闭包）未展开。
- **V5**：`0x10029ee74`（size 0x124）的源码名未定（作为实参传给 `0x1002ad9f8`；形状像 keypath/属性函子）。
- **V6**：补证 23 遗留的 U5/U6/U9 本轮未动（`initialQueryID` 类型串、`0x1002b1cd4`/`0x1002b1bb0` 源码名、`alignUp(0x20)` 的字节级实证、`0x10020dd28` 名、`TextBlock` #3/#4 名）。**U7 本轮已解**（见 §八）。

---

## 七、脚本、命令与关键输出原文

**本轮新增脚本（`/tmp/txtr/`）**

| 脚本 | 用途 |
|---|---|
| `r282_prologue.py` | 一次流式读 `full.asm`，按 `r176_fstarts.json` 取 30,460 个函数的前 16 条指令，统计入参落栈宽度（`stur w` / `sturb` / `stur x`），产物 `r282_prologues.json`、`r282_spill.json` |
| `r282_stub.py <addr…>` | `stubmap.json`（键 `0x1xxxxxxx`）名字查询 |
| `r282_u2_slot.py [after]` | 在 `r276_b4660.txt` 里枚举 `[-0x98,-0x58]` 栈槽的全部引用（本轮输出 1 条） |

**本轮产物（`/tmp/txtr/`）**：`r282_bl_acb1c.txt`（70 行）、`r282_ldrsw60.txt`（614 行）、`r282_u4_wins.txt`（36 个命中点 ±上下文，648 行）、`r282_b5c40_head.txt`、`r282_afcf4.txt`、`r282_aff34.txt`、`r282_afe40.txt`、`r282_af578.txt`、`r282_afc50.txt`、`r282_af310_head.txt`、`r282_b58bc_a.txt` / `_b.txt` / `_c.txt`、`r282_b6074.txt`、`r282_b1158.txt`、`r282_b6c20.txt`、`r282_b4f60.txt`、`r282_b5128.txt`、`r282_b5650.txt`、`r282_b4350.txt`、`r282_c64a0.txt`、`r282_c6574.txt`、`r282_ad0fc.txt`、`r282_19c810_bl.txt`、`r282_29a38.txt`、`r282_2962c.txt`。

**关键命令与输出原文**

```text
$ rg -n 'bl\s+0x1002acb1c\b' full.asm | wc -l          → 70            (0.25 s)
$ rg -n 'ldrsw\s+x[0-9]+, \[x[0-9]+, #0x60\]' full.asm | wc -l → 614  (0.32 s)
$ rg -n 'bl\s+0x1002b5c40' full.asm                   → 3（1002b1158 / 1002b6c20 / 1002ba6c0）
$ rg -N '1002b5c40' full.asm | rg -v 'bl\s+0x1002b5c40' → 只有函数定义行
$ rg -n '1002b5c40' adrp_index.txt                    → 0 条
$ rg -N '1002c6574' full.asm                           → 只有函数定义行（唯一物化在 1002b5014）
$ rg -N -c 'bl\s+0x100029a38' full.asm                 → 3208
$ python3 r282_prologue.py
fns seen 30460 / byte-spill 21 / word-spill 34 / dword-spill 338
  WORD 1002b5c40 1002b5c64 stur w2, [x29, #-0xa4]        ← 本函数在列
$ python3 r282_u2_slot.py
0x1002b50d0 stur q0, [x29, #-0x70]
hits after 0x1002b50c8 in [-0x98,-0x58]: 1
$ python3 r251_typeref.py 100987db8
0x100987db8 -> 0x100a3c454 len=42  … ModifiedContent / _EnvironmentKeyWritingModifier<Font?> / _ForegroundStyleModifier<Color>
$ python3 r251_typeref.py 100985360
0x100985360 -> 0x100a05de2 len=7  02 35 5b 11 00 53 67  = <Font.DesignO>Sg = Font.Design?
$ python3 r276_fn.py 1002afcf4 1002b5bd4 1002b5e30 1002b6074
0x1002afcf4: fn 0x1002af310 .. 0x1002b0700  size 0x13f0
0x1002b5bd4: fn 0x1002b58bc .. 0x1002b5c40  size 0x384
0x1002b5e30: fn 0x1002b5c40 .. 0x1002b60bc  size 0x47c
0x1002b6074: fn 0x1002b5c40 .. 0x1002b60bc  size 0x47c
$ python3 r282_stub.py 100973b74 100973bb0 100973b8c 100974360 1009732e0 100973718 100973574 100976154 100972e18 1009739a0 100972db8 100972824 100974264
0x100973b74 $s7SwiftUI4TextV15foregroundStyleyACxAA05ShapeE0RzlF
0x100973bb0 $s7SwiftUI4TextVyACxcSyRzlufC
0x100973b8c $s7SwiftUI4TextV4fontyAcA4FontVSgF
0x100974360 $s7SwiftUI9AlignmentV6centerACvgZ
0x1009732e0 $s7SwiftUI16_FlexFrameLayoutV8minWidth05idealG003maxG00F6Height0hJ00iJ09alignmentAC12CoreGraphics7CGFloatVSg_A5nA9AlignmentVtcfC
0x100973718 $s7SwiftUI21PinnedScrollableViewsVMa
0x100973574 $s7SwiftUI19HorizontalAlignmentV7leadingACvgZ
0x100976154 $ss9OptionSetP8rawValuex03RawD0Qz_tcfCTj
0x100972e18 $s7SwiftUI10LazyVStackV9alignment7spacing11pinnedViews7contentACyxGAA19HorizontalAlignmentV_12CoreGraphics7CGFloatVSgAA016PinnedScrollableH0VxyXEtcfC
0x1009739a0 $s7SwiftUI4EdgeO3SetV10horizontalAEvgZ
0x100972db8 $s7SwiftUI10EdgeInsetsV4_allAC12CoreGraphics7CGFloatV_tcfC
0x100972824 $s10Foundation4UUIDVMa
0x100974264 $s7SwiftUI7ForEachVAA7Element_2IDQZRs_AA4ViewR0_s12IdentifiableADRpzrlE_7contentACyxq_q0_Gx_q0_AIctcfC
（另：0x100973628 $s7SwiftUI19_ConditionalContentVA2A4ViewRzAaDR_rlE7storage…；0x100972e54 $s7SwiftUI10ScrollViewV_15showsIndicators7content…；
  0x1009743cc $s7SwiftUI9TextFieldVA2A0C0VRszrlE_4text16onEditingChanged0F6Commit…；0x100974990 String.init(format:locale:arguments:)、0x100972830 Locale.init(identifier:)）
```

**成稿统计**：本文件 ~47 KB（`wc -c` 见收尾）。闭合 4 条（U4 / U1 / U8 / U7）+ 1 条负结果（U2：消费者不在本函数内，含 0x70 B 值 = `ModifiedContent<…>` 的证据链）/ 未证实 6 条（V1–V6）/ 更正 4 条。

---

## 附记（本轮计数）

- **闭合 4**：U4（`_userSubmittedSearch` 全读点：2 读 + 3 写，含 UI 语义）；U1（`w2` = `Bool`，ABI 三级判据 + 全样本落栈宽度统计；符号名不可得已证明）；U8（两条路径语义分化定性）；U7（内层 Task 目标 = async `0x1002bab34`，§八）。
- **半闭合 1**：U2/U3（闭包 `0x1002c6574` 的消费方 = 负结果：函数内无 `bl`/`blr` 消费者；载体 = 0x70 B `ModifiedContent<…_EnvironmentKeyWritingModifier<Font?>>` 值；终点未定）。
- **未证实 6 条**：V1–V6。
- **更正 4 条**：§五（更正 4 为本轮自查修正，已在 §1-3 就地标注）。
- 本轮未用 r2、未做 101 MB 级线性扫以外的重活（最大一次 rg 0.32 s）；未触发 900 s 超时。

---

## 八、U7 补（次级）：内层 Task 的目标已解出 = async 入口 `0x1002bab34`

补证 23 §五 U7 问「AF 记录 `0x100987cc0` 的 rel32 目标是谁」。本轮直接读二进制解出：

```text
$ python3 -  （u32 读 4 字节、按 rec+rel 计算）
rec 0x100987cb0  rel=524536   -> 0x100a07da8   aux=0x10     ← 不是函数（指向 __TEXT 数据区，非本链）
rec 0x100987cb8  rel=-7131524 -> 0x1002bab34   aux=0x150    ← ★ async 函数入口 + 上下文大小
rec 0x100987cc0  rel=-7091360 -> 0x1002c4820   aux=0x20     ← ★ 补证 23 里 1002ba030/034 用的那条（Task 闭包）
rec 0x100987cc8  rel=0        -> 0x100987cc8   aux=0x0      ← 空槽
rec 0x100987cd0  rel=981684   -> 0x100a77784   aux=0x11
target 0x1002c4820 in fn 0x1002c4820 .. 0x1002c48d4 (off +0x0)   ← r176_fstarts 边界吻合
```

`0x1002c4820`（size 0xb4）即 `Task { … }` 的闭包体：

```text
1002c4820 orr  x29, x29, #0x1000000000000000        ; arm64 指针认证用「带标签的 x29」（Swift async 帧标记）
1002c4848 bl   0x1002a11b0                          ; 元数据（0x1002a11b0，localfn size 0x14）
1002c4850 ldrb w9, [x8, #0x50] / 1002c4854 add x10,x9,#0x20 / 1002c4858 bic x26,x10,x9   ; x26 = alignUp(0x20, align)
1002c485c ldr  x8, [x8, #0x40]                      ; VWT.Size
1002c4860..4868 add x8,x8,x26 ; add x8,x8,#0x7 ; and x8,x8,#0xfffffffffffffff8           ; x8 = alignUp(0x20+Size, 8)
1002c486c ldp  x21, x23, [x20, #0x10]               ; 闭包上下文 box+0x10 = (actor 对)
1002c4870 add  x8, x20, x8
1002c4874 ldr  x24, [x8]                            ; ★ 捕获值 payload（8 字节）
1002c4878 ldrb w25, [x8, #0x8]                      ; ★ 捕获值 tag（1 字节）⇒ 是个 Optional
1002c487c adrp x8, 0x100987000
1002c4880 ldr  w0, [x8, #0xcbc]                     ; ★ 取 0x100987cbc = 上一条记录的 aux = 0x150（async ctx 大小）
1002c4884 bl   0x1009770c0                          ; swift_task_alloc
1002c4890..4898 adrp/add 0x1000c63ac ; stp x22, x9, [x0]     ; (parent ctx, resume 函数 0x1000c63ac)
1002c489c add  x3, x20, x26                         ; x3 = &self（box + alignUp(0x20)）
1002c48a8..48b4 x1=x21, x2=x23, x4=x24, x5=w25
1002c48d0 b    0x1002bab34                          ; ★ 进入 async 函数入口
```

`0x1002bab34`（size 0x188，async ctx 0x150）的入口段只做「入参落 ctx + 为各局部变量 `swift_task_alloc`」：

```text
1002bab48 strb w5, [x22, #0x140]        ; 捕获 Optional 的 tag → ctx+0x140
1002bab4c stp  x3, x4, [x22, #0x90]     ; &self → ctx+0x90，捕获 payload → ctx+0x98
1002bab50 str  x0, [x22, #0x88]         ; parent/actor → ctx+0x88
1002bab58 bl   0x100972938              ; Foundation.Locale.Ma
1002bab80 bl   0x1009724e8              ; Foundation.URL.Ma        （后面又用了一次 ⇒ 两个 URL 局部量）
1002babd0 bl   0x100971f18              ; Foundation.CharacterSet.Ma
1002babb4 bl   0x1001bf3b0              ; 本地类型元数据（localfn size 0x14）
```

⇒ **结论（事实 + 推断）**：
- 事实：补证 23 §三-3 描述的那次 `await` 的内层 Task，目标 async 函数 = **`0x1002bab34`**（AF 记录 `0x100987cb8`，aux 0x150），启动闭包 = `0x1002c4820`（AF 记录 `0x100987cc0`，aux 0x20），抓取了一个 **Optional** 捕获值（payload 8 B + tag 1 B）。
- 推断（依据：局部量类型 = `Locale`/`URL`×2/`CharacterSet` + 本地类型，且外层是「应用编辑」流程 `0x1002b9dec`）：该 Task 干的是**把编辑后的正文写回书文件**（URL 定位文件 / Locale + CharacterSet 做文本编码与归一），即「apply edit」的落盘阶段。**未证实**：捕获的那个 Optional 具体是 `Date?` 还是别的（未见类型元数据），以及写盘 API 的具体调用点（本轮未展开 0x1002bab34 的其余部分）。

---

## 附记 2（本轮口径统一）

- 本轮对 `0x1002b4660` 的栈布局换算统一用：`x29 = sp_after_prologue + 0x50`，`sp = x29 - 0x310`（`1002b4678 add x29,sp,#0x50` + `1002b467c sub sp,sp,#0x2c0`）。
- 「annotator 的 `sub x8, x29, #A` + `ldur x?, [x8, #-0x100]` 记法」= 槽 `[x29 - (A+0x100)]`（对照 `full.asm` 原始指令 `1002b4fa0 sub x8, x29, #0x180` / `1002b4fa4 ldur x8, [x8, #-0x100]` 校验），本报告所有栈槽换算均按此。
