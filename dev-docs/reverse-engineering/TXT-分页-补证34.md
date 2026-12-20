# 静页阅读反汇编取证 · TXT 分页 补证34

（第 391 轮，脚本前缀 `r391b_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证33.md` §四 未证实 1–3 与其附带项。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`，vaddr = 0x100000000 + fileoff；函数边界只取 `r176_fstarts.json`；全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344，含 r308 回补 ret，地址列冒号后带空格）。）

## 方法

- `r326_dump.py <lo> <hi>` 取区间反汇编；`r388c_mn.py` 解码 0x1000260c8 型 mangled-name 记录；`r369_blprof.py` 列 bl/b 目标语义；`r377_tbl.py <desc>` 出字段表；`r358_binds.json` / `r156_chain.json` 取 GOT 槽名（bind 名 / rebase 目标）。
- **本轮新增 `r391b_slot.py <fstart> <off…>`**：把 full.asm 内某函数的全部 `x29` 相对访存折算成**有效偏移**（含「`sub xN,x29,#k` + `ldur [xN,#-0x100]`」这条大栈帧惯用法：有效 = −k−0x100；`stp/ldp` 第二寄存器按 +8 展开），用于「谁写了这个槽」这类问题。
- 每条结论按「地址 + 指令/字节原文 + 中文解释」给出，闭合 / 强推断 / 未证实分节。

（本报告在 391 轮开工 10 分钟内建草稿，此后每条结论一经确定即以 file_edit 追加。）

## 一、结论汇总

| 点名项 | 本轮结论 |
|---|---|
| 1 `onChange(of:)` 观察值字段（补证33 §四-1） | **闭合**：观察值 V = **`BookTextSearchView.initialQueryID : Foundation.UUID`**（字段 #5）。三条独立实据：① `[x29,#-0xf8]` 的**唯一**写点 = `0x1002ade98 stp x8, x0, [x29, #-0x100]`（写 x0 = 函数体尾 `bl 0x1000260c8(0x100b78748, 0x100987b98)` 解得 = **body 返回类型（那个巨型 `some View`）的元数据**）⇒ **x4 = 返回类型元数据，不是观察值**；② `0x1002ae7a0 mov x0,#0; bl 0x100972824` → GOT `0x100b19730` = `_$s10Foundation4UUIDVMa` ⇒ **x5 = UUID 元数据**；`0x1002ae818..82c` 取 GOT `0x100b19750` = `_$s10Foundation4UUIDVSQAAMc`（UUID: Equatable 一致性描述符）+ x1 = UUID.Ma ⇒ `0x100026200` 得 **x7 = UUID: Equatable 见证表**；③ `0x1002ae83c add x0, x23, x28`，x23 = **self（BookTextSearchView 值）**、x28 = `0x1002ae74c ldrsw x28, [md,#0x24]` = FOV 下标 **5**（FOV 基址 md+0x10，见 §2-1(e) 校准）⇒ x0 = **&self.initialQueryID**。（§2-1） |
| 2 `0x1002b6b54` 第三调用者语义（补证33 §四-3） | 见 §2-2 |
| 3 `_AppearanceActionModifier` 两字段次序（补证33 §四-2） | 见 §2-3 |
| 4 `0x1002b5c40` State 读写全表 + View 归属 | 见 §2-4 |

## 二、逐条证据

### 2-1 点名项 1：`onChange(of:)` 的观察值 = `initialQueryID: UUID`（闭合）

调用点仍为 body `0x1002ada84` 尾部：`0x1002ae860 bl 0x100973f64`（stub → GOT `0x100b1bea0` = `_$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lF`）。

**（a）`[x29,#-0xf8]` 的全部写点（`r391b_slot.py`，全函数 929 条指令，含分裂寻址形与 stp 对）**

```
$ python3 r391b_slot.py 1002ada84 -0xf8 -0x100 -0xf0
# fn 0x1002ada84..0x1002ae908 ins=929  hits=6
1002adae4:  stur x8, [x29, #-0xf0]        eff=-0xf0 W
1002ade98:  stp  x8, x0, [x29, #-0x100]   eff=-0x100 W
1002ade98:  stp  x8, x0, [x29, #-0x100]   eff=-0xf8  W   <== 唯一写点（第二寄存器 x0）
1002ae5b4:  ldur x23, [x29, #-0xf0]       eff=-0xf0 R
1002ae84c:  ldur x21, [x29, #-0xf8]       eff=-0xf8 R   <== 补证33 找到的读点
1002ae86c:  ldur x8, [x29, #-0x100]       eff=-0x100 R
```

补证33「929 行 dump 内找不到写点」的根因 = 写点用了**成对存**（`stp x8, x0, [x29,#-0x100]` 的第二寄存器落在 −0xf8），按 `#-0xf8]` 字面 grep 必然漏掉。

**（b）写进去的是什么：body 返回类型的元数据**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ade80..88` | `adrp x0,0x100b78000` / `add x0,x0,#0x748` / `adrp x1,0x100987000` / `add x1,x1,#0xb98` | 参数：缓存槽 `0x100b78748`、mangled 记录 `0x100987b98` |
| `1002ade90` | `bl 0x1000260c8` | 类型元数据解析（见下） |
| `1002ade94` | `ldur x8, [x0, #-0x8]` | VWT |
| `1002ade98` | `stp x8, x0, [x29, #-0x100]` | 存 (VWT, **元数据**) ⇒ `[x29,#-0xf8] = x0` |

`0x1000260c8`（本地 32 条指令）语义：`ldr x0,[x0]` 非零直接返回（缓存）；否则 `ldr x9,[x1]` → `asr x8,x9,#32`（长度）、`add x0,x1,w9,sxtw`（串址），→ `bl 0x100976f40`（stub → `swift_getTypeByMangledNameInContext(name,len,0,0)`）⇒ 返回值是**类型元数据**。随后 `1002ade9c ldr x9,[x8,#0x40]`（VWT+0x40 = size）→ `alloca` 出 sret 缓冲（`1002adebc..c4`，写入 `[x29,#-0x108]`）。

记录 `0x100987b98`（`r388c_mn.py` 展开，760 B）开头即 `…alert_11isPresented… QOMQ> … ModifiedContent … VStack … TupleView … HStack … Image … _AppearanceActionModifier … ColorScheme …`，即**整个 body 的 `some View` 返回类型**（含 Tarjan/alert/VStack/ScrollView/ForEach<UUID>/_AppearanceActionModifier 等全链）。

⇒ **`0x1002ae84c ldur x21,[x29,#-0xf8] / 0x1002ae850 mov x4, x21` 的 x4 = 返回类型元数据**，与补证33「x4/x5 = 16B 观察值」的假设**不符**：x4 不是观察值。

**（c）x5 = UUID 元数据（stub 溯源）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ae79c..a0` | `mov x0,#0x0` / `bl 0x100972824` | stub `0x100972824` = `adrp x16,0x100b19000 / ldr x16,[x16,#0x730] / br x16` → GOT `0x100b19730` = **`_$s10Foundation4UUIDVMa`**（`r358_binds.json`）⇒ x0 返回 **Foundation.UUID 类型元数据** |
| `1002ae7a4` | `mov x20, x0` | x20 = UUID 元数据 |
| `1002ae854` | `mov x5, x20` | **x5 = UUID 元数据** |

**（d）x7 = UUID: Equatable 见证表**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ae7a8..7ac` | `adrp x21,0x100b19000` / `ldr x21,[x21,#0x730]` | x21 = UUID.Ma（元数据访问器函数指针） |
| `1002ae818..824` | `adrp x0,0x100b6e000` / `add x0,x0,#0x340` / `adrp x2,0x100b19000` / `ldr x2,[x2,#0x750]` | x0 = 缓存槽 `0x100b6e340`；x2 = GOT `0x100b19750` = **`_$s10Foundation4UUIDVSQAAMc`**（`Mc` = 协议一致性描述符 = UUID : Equatable） |
| `1002ae828..82c` | `mov x1, x21` / `bl 0x100026200` | `0x100026200` = 缓存版 `swift_getWitnessTable`：`cbnz` 命中直接返回；未命中 `mov w0,#0xff; blr x1`（取完整元数据）→ `mov x1,x0`（元数据）→ `mov x0,x20`（一致性描述符）→ `bl 0x100976f64`（stub = `swift_getWitnessTable`）|
| `1002ae830` | `mov x7, x0` | **x7 = UUID : Equatable 见证表** |

`onChange<V>` 的唯一条约束就是 `V : Equatable`（mangled 串尾 `SQRd__`）⇒ **V = Foundation.UUID**（非 String、非 Bool、非 Optional）。

**（e）观察值的地址 = `&self.initialQueryID`（FOV 下标 5）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002adaa4` | `mov x21, x20` | x21 = **self**（incoming x20，BookTextSearchView 值指针） |
| `1002adaf0..f4` | `bl 0x1002acb1c` / `mov x22, x0` | x22 = **BookTextSearchView 元数据**（`0x1002acb1c: adrp x1,0x100b77000; add x1,#0xe78; adrp x2,0x1009da000; add x2,#0x400; b 0x10002aad8`） |
| `1002adf4c` | `stp x22, x21, [x29, #-0xc0]` | 存 (元数据, self)（全函数唯一写点） |
| `1002ae748` | `ldp x8, x23, [x29, #-0xc0]` | x8 = 元数据，**x23 = self** |
| `1002ae74c` | `ldrsw x28, [x8, #0x24]` | **FOV 下标 (0x24−0x10)/4 = 5** |
| `1002ae83c` | `add x0, x23, x28` | **x0 = self + FOV[5] = &self.initialQueryID** |
| `1002ae860` | `bl 0x100973f64` | `View.onChange(of:initial:_:)` |

**FOV 基址 = md + 0x10（校准，硬证据）**：同一批 FOV 读点里 `0x1002b0b54`（`.onAppear` 闭包体，补证32 已定名）`1002b0b78 ldrsw x8,[x21,#0x70]` → 取 `State<Bool>`（`0x10097be70`，`r388c_mn` 已解）→ `1002b0bb8 bl 0x1009740f0`（`State.wrappedValue.setter`）写 `true`；若基址 = 0x20 则 (0x70−0x20)/4 = 20 = `_userSubmittedSearch`（与补证32「置 `_searchViewIsVisible = true`」矛盾），基址 = 0x10 则 = **24 = `_searchViewIsVisible`** ✔。同函数 `1002b0bc4 ldrsw x8,[x21,#0x34]` → (0x34−0x10)/4 = **9 = `_searchFocused`**（FocusState<Bool>，17 B，`1002b0c08 bl 0x100972dd0`）✔ 与补证32 §2-4 完全一致。

**BookTextSearchView 字段表（`r377_tbl.py 1009da400`，25 字段，@State 15 / @Environment 1 / 普通 9）**：

| idx | 字段 | 类型 | idx | 字段 | 类型 |
|---|---|---|---|---|---|
| 0 | `book` | `Book` | 13 | `_workingBook` | `State<Book?>` |
| 1 | `textBlocks` | `[TextBlock]` | 14 | `_workingTextBlocks` | `State<[TextBlock]?>` |
| 2 | `settings` | `ReaderSettings` | 15 | `_isSearching` | `State<Bool>` |
| 3 | `currentReadingOffset` | `UInt64?` | 16 | `_editMessage` | `State<String?>` |
| 4 | `initialQuery` | `String` | 17 | `_searchTask` | `State<Task<(),Never>?>` |
| **5** | **`initialQueryID`** | **`Foundation.UUID`** | **18** | **`_appliedInitialQueryID`** | **`State<UUID?>`** |
| 6 | `onSelectResult` | `(BookTextSearchResult) -> ()` | 19 | `_searchedQuery` | `State<String>` |
| 7 | `onEditResult` | `(TextEditResult) -> ()` | 20 | `_userSubmittedSearch` | `State<Bool>` |
| 8 | `_dismiss` | `Environment<DismissAction>` | 21 | `_pendingEdit` | `State<PendingTXTEdit?>` |
| 9 | `_searchFocused` | `FocusState<Bool>` | 22 | `_editPreviewTask` | `State<Task<(),Never>?>` |
| 10 | `_inputDraft` | `State<BookSearchInputDraft>` | 23 | `_isApplyingEdit` | `State<Bool>` |
| 11 | `_queryIsEmpty` | `State<Bool>` | 24 | `_searchViewIsVisible` | `State<Bool>` |
| 12 | `_results` | `State<[BookTextSearchResult]>` | | | |

**结论（闭合）**：`body` 尾部这次调用是

```swift
.onChange(of: initialQueryID, initial: false) { _, _ in   // 0x1002c26b0：忽略旧/新值
    // 重组 self → 0x1002b0c20（注入初始查询并检索）
}
```

- 观察值是 **View 的入参存储属性 `initialQueryID: UUID`（字段 #5）**，**不是** `_appliedInitialQueryID`（字段 #18，`State<UUID?>`）：若走 State 必须看到 `0x1009740e4`（`State.wrappedValue.getter`）且类型令牌会是 `State<UUID?>`/`UUID?`（17 B）。本调用点前后 60 条指令内无 `State.wrappedValue.getter`（body 内 4 处 getter 分别在 `0x1002adf44 / 0x1002adf78 / 0x1002ae2c4 / 0x1002ae5bc`，无一通向 `0x1002ae860`）。
- 闭包 `0x1002c26b0` 自身只有 7 条指令（`0x1002c26b0 stp x20,x19,[sp,#-0x20]!` … `1002c26c0 bl 0x1002acb1c` → `1002c26d4 add x20,x20,x8`（重算 self）→ `1002c26d8 bl 0x1002b0c20` → `1002c26e8 b 0x10029ede4`），**完全不读 (old,new) 两个 UUID** ⇒ 与 `initialQueryID` 只是「父视图换了一本书/一次新检索请求」的触发信号这一用途吻合。
- 语义（强推断）：父视图（`TXTReaderView`/`BookTextView` 侧，见 补证32 §2-4 链）在发起「带 ID 的初始检索」时改 `initialQueryID`；子视图 `BookTextSearchView` 观察到 UUID 变化后调 `0x1002b0c20`（trim 当前查询词 → 写 State → 起 Task = `0x1002b5c40`），即 **「父级重新下发检索指令」的响应口**。

**残留待验证（1 条，不影响字段结论）**：本调用点 x0 = `&V`、x4 = 返回类型元数据、x8 = sret 缓冲，**`self` 的寄存器位未在本次调用里直接看到**（同一形态在 `0x10010f628` 的另一个 `onChange` 调用点复现：x0 = `sub x0,x29,#0x70`（`0x10010f5a4 bl 0x1009740e4` 之后存的 String）⇒ x0 恒为 &观察值）。推测 self 与 sret 缓冲（`[x29,#-0xe0]`，`0x1002ae840 ldur x8,[x29,#-0xe0]`）合一（"self-returned" 就地约定）；本题不依赖该细节。

