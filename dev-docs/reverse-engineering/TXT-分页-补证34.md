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
| 2 `0x1002b6b54` 第三调用者语义（补证33 §四-3） | **闭合**：= **`.onSubmit(of: .text)` 键盘 return / 搜索键动作**。链：`0x1002b6b54` 读 `_inputDraft`（FOV idx 10）→ @Observable 属性内联（`0x1002b6bf0 bl 0x100972b48` = `ObservationRegistrar.access`）取 `draft.text` → `0x1002b6c10..c20 mov w2,#0x1` → `bl 0x1002b5c40(query, markSubmitted:true, self)`；唯一上游 `0x1002c6308 bl`（跳板 `0x1002c62e4`，从闭包盒 x20 重算 self）← `0x1002c65c4 b`（fstart）← fn `0x1002b4660`（搜索输入框构造器）`0x1002b5298/9c adrp+add #0x5c4` + `0x1002b526c bl 0x100973190`（`SubmitTriggers.text`）+ `0x1002b52d0 bl 0x100973f70`（`View.onSubmit(of:_:)`）。**不是提交按钮**：同函数里的 Button（`0x1002b54a0 bl 0x10097412c` = `Button(action:label:)`，action = `0x1002c65c8` → `0x1002b60bc`）把 `draft.text` 置空 + `0x1002b58bc(self,"")`，是**清空按钮**。（§2-2） |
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

### 2-2 点名项 2：`0x1002b6b54` = `.onSubmit(of: .text)`（键盘 return / 提交键）动作（闭合）

**（a）fn `0x1002b6b54`（`0x1002b6b54..0x1002b6c40`，236 B / 59 指令）：取 `_inputDraft.text` 后 `markSubmitted = true` 发起检索**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b6b68` | `mov x19, x0` | x19 = self（闭包盒里取出的 BookTextSearchView 值指针） |
| `1002b6b6c..b70` | `mov x0,#0x0` / `bl 0x1002acb1c` | BookTextSearchView 元数据 |
| `1002b6b74` | **`ldrsw x8, [x0, #0x38]`** | FOV 下标 (0x38−0x10)/4 = **10 = `_inputDraft`**（`State<BookSearchInputDraft>`，class / @Observable） |
| `1002b6b7c..b80` | `ldp x9, x8, [x8]` / `stp x9, x8, [sp, #0x10]` | 拷 State 结构（16 B） |
| `1002b6b84..b94` | `0x1000260c8(0x100b787c0, 0x100987bf0)` | `State<BookSearchInputDraft>` 元数据（缓存解得） |
| `1002b6ba0..ba4` | `bl 0x1009740e4` / `ldr x21, [sp, #0x8]` | `State.wrappedValue.getter` → **x21 = BookSearchInputDraft 对象**（类实例引用） |
| `1002b6ba8..bb4` | `mov x0, 0x100987bf8` / `bl 0x100976e98` | `swift_getKeyPath(keypath 记录 0x100987bf8)` → x22 |
| `1002b6bb8..bbc, be8` | `ldr x20,[0x100b77bb0]` / `add x20, x21, x20` | 对象内字段偏移（rebase 常量） |
| `1002b6bc4..bdc` | `0x100026200(0x100b787c8, 0x10029f244, 0x100986ed0)` | 缓存版 `swift_getWitnessTable` → Observable 一致性见证 |
| `1002b6bf0` | `bl 0x100972b48` | **`Observation.ObservationRegistrar.access(_:keyPath:)`**（`_$s11Observation0A9RegistrarV6access_7keyPathyx_s03KeyE0Cyxq_GtAA10ObservableRzr0_lF`）⇒ 这段就是 **@Observable 类的属性 getter 内联体** |
| `1002b6bfc` | `ldp x20, x22, [x21, #0x10]` | 读对象 `+0x10` 的 **String**（草稿文本；x20/x22 = 两字） |
| `1002b6c04` | `bl 0x100976d18` | `swift_bridgeObjectRetain`（保活该串） |
| `1002b6c10..c20` | `mov x0, x20` / `mov x1, x22` / **`mov w2, #0x1`** / `bl 0x1002b5c40` | 调父函数：**(query = 草稿文本, markSubmitted = true, self)** |

**（b）父函数签名（`0x1002b5c40` 序言）**：`1002b5c60 mov x19, x20`（self 走 x20）、`1002b5c64 stur w2, [x29, #-0xa4]`（**w2 = markSubmitted 标志**，在 `1002b5e28 ldur w8,[x29,#-0xa4]` + `1002b5e2c tbz w8,#0x0, 0x1002b5e70` 处决定是否写 `_userSubmittedSearch = true`）、`1002b5c68 mov x27, x1` / `1002b5c6c mov x28, x0`（**x0/x1 = 16 B 的 String 查询串**）。

**（c）唯一上游：`0x1002c62e4` → `0x1002c65c4` → fn `0x1002b4660` 的 `.onSubmit(of:_:)`**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002c62e4..6304` | `stp x29,x30,[sp,#-0x10]!` … `bl 0x1002acb1c` / `ldrb w8,[x8,#0x50]` / `add x9,w8,#0x10` / `bic x8,x9,x8` / `add x0, x20, x8` | 闭包跳板：从闭包盒 x20 重算 self（alignUp(0x10, align)） |
| `1002c6308` | `bl 0x1002b6b54` | **唯一 bl 调用者**（`r388c_bltgt.py 1002b6b54` = 1 命中） |
| `1002c65c4` | `b 0x1002c62e4` | fn `0x1002c65c4` 本体就这一条（纯尾跳） |
| `1002b5298..529c` | `adrp x1, 0x1002c6000` / **`add x1, x1, #0x5c4`** | 在 fn `0x1002b4660` 内物化 **x1 = 0x1002c65c4**（全镜像唯一物化点，`r388c_adrptgt.py`） |
| `1002b5268..526c` | `mov x8, x23` / `bl 0x100973190` | `_$s7SwiftUI14SubmitTriggersV4textACvgZ` = **`SubmitTriggers.text`** |
| `1002b52b4..52cc` | `mov x0, x23` / `mov x2, x22` / `mov x3, x25` / `mov x4, x21` | self、闭包盒、触发条件值、opaque 一致性 |
| `1002b52d0` | **`bl 0x100973f70`** | `_$s7SwiftUI4ViewPAAE8onSubmit2of_QrAA0E8TriggersV_yyctF` = **`View.onSubmit(of:_:)`** |

**（d）宿主 fn `0x1002b4660`（`0x1002b4660..0x1002b58bc`，1175 指令）= 搜索输入框（TextField）视图构造器**：`r369_blprof` 命中 `PlainButtonStyle`(0x100973280)、`Image(systemName:)`(0x10097403c)、`Font.system(size:weight:design:)`(0x100973a9c)、`Color.opacity`(0x10097400c)、`Binding(get:set:)`(0x100974204)、`FocusState.projectedValue`(0x100972ddc)、`TextInputAutocapitalization.never`(0x1009738a4) + `.textInputAutocapitalization`(0x100973e08)、`.disableAutocorrection`(0x100973d90)、`.submitLabel(.search)`(0x100972ee4 + 0x100973c4c)、`SubmitTriggers.text` + `.onSubmit`。⇒ 输入框 + 「搜索」提交标签 + 「return 触发」的完整组合。

**结论（闭合）**：`0x1002b6b54` 不是提交按钮，**是键盘 return / 搜索键**：`TextField` 上挂的 `.onSubmit(of: .text) { applyQuery(draft.text, markSubmitted: true) }`。三条证据链：FOV 10 读 `_inputDraft`（@Observable 属性内联 `ObservationRegistrar.access`）→ `markSubmitted = true`（`mov w2,#0x1`）→ 唯一上游是 `View.onSubmit(of: SubmitTriggers.text, …)`（`0x1002b52d0 bl 0x100973f70`）。

**旁支（部分闭合，见 §四-2）**：同页另有一枚**二参闭包** `0x1002c6574`（物化点 `0x1002b5010/5014`，`stp x8, x20, [x29, #-0xf8]` 存 {fn, ctx}），其体为 `bl 0x1002b58bc(x0,x1)` → `1002c65c4` → 尾调 `0x1002c62e4`（同样走到 `0x1002b6b54`，也带 `markSubmitted = true`）。**x0/x1 = 两字（16 B）值 ⇒ 形参是 `String`**（`0x1002b58bc` 序言 `1002b58dc mov x19,x20`（self）/`1002b58e0 mov x20,x1`/`1002b58e4 mov x21,x0` ⇒ (String, self)）⇒ 这枚闭包是「**文本被改写时**」的回调（String 走 x0/x1），疑为 `Binding(get:set:)` 的 setter 或 `TextField` 的 onEditingChanged 形；**它的消费点仍未定**（值被逐级拷进 `[x29,#-0x90]` / `[x29,#-0x70]` 的大结构，见 §四-2）。

**（e）对照：本函数里的「按钮」不是提交键**（同一 fn `0x1002b4660` 内）

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b5478..547c` | `adrp x0,0x1002c6000` / `add x0,x0,#0x5c8` | **Button action 闭包 = `0x1002c65c8`** |
| `1002b5480..5484` | `adrp x2,0x1002c6000` / `add x2,x2,#0x5dc` | label 闭包 = `0x1002c65dc`（`1002c65dc ldr x0,[x20,#0x10]; b 0x1002b6140`） |
| `1002b54a0` | `bl 0x10097412c` | `_$s7SwiftUI6ButtonV6action5labelACyxGyyc_xyXEtcfC` = **`Button(action:label:)`**（随后 `1002b54b4 bl 0x100973274` = `PlainButtonStyle()` + `buttonStyle`） |
| `1002c65c8..65d8` | `adrp x0,0x1002ac000; add x0,#0xb1c` / `adrp x1,0x1002b6000; add x1,#0xbc` / `b 0x1000c0bfc` | 通用跳板（补证33 §2-1(c)）⇒ 尾调 **`0x1002b60bc`** |
| `1002b60d8..6104` | `ldrsw x8,[x0,#0x38]` / `bl 0x1009740e4` | 读 `_inputDraft`（FOV idx 10）→ draft 对象 |
| `1002b610c..6114` | `mov x0,#0x0` / `mov x1,#-0x2000000000000000` / `bl 0x10029ee74` | 用**空内联串 `""`** 调 draft 的 `text` setter ⇒ **清空输入框** |
| `1002b6120..612c` | `mov x0,#0x0` / `mov x1,#-0x2000000000000000` / `bl 0x1002b58bc` | 再以 `""` 调 `0x1002b58bc(self, "")`（与上表二参闭包同一函数）⇒ **清空检索/重置** |

⇒ **提交键 = `0x1002b6b54`（`.onSubmit(of: .text)`）；本视图里的 Button = 「清空」按钮（`0x1002b60bc`，把 draft.text 置空 + 调 `0x1002b58bc(self,"")`）**。二者路径不同，互不混淆。

**（f）`0x1002b58bc`（`0x1002b58bc..0x1002b5c40`，900 B）是 `0x1002b5c40` 的同族兄弟**：`r369_blprof` 显示它同样走 `CharacterSet.whitespacesAndNewlines` → `trimmingCharacters(in:)`、**7 个 `State.wrappedValue.getter` + 6 个 `State.wrappedValue.setter`**、`Task.cancel()`(0x1002b5a74)；签名同型 `(query: String, self)`。它被「清空按钮」以 `""` 调用、被“文本改写”二参闭包以新文本调用 ⇒ 语义 = **「按给定文本更新草稿/查询状态并重置检索」**（细节未逐站点展开，见 §四-4）。


### 2-3 点名项 3：`_AppearanceActionModifier` 两字段次序（强推断，字段名对应未证实）

**（a）外部接口抓取失败（原样记录）**

```
$ curl -sS --max-time 18 -o /tmp/sui.interface -w '%{http_code} %{size_download}\n' \
   https://raw.githubusercontent.com/swiftlang/swift/main/stdlib/public/SwiftUI/SwiftUI.swiftinterface
404 14
```

**（b）镜像侧没有任何带标签的字段名符号**：`r358_binds.json` / `r368_stubmap.json` 里含 `AppearanceActionModifier` 的只有 3 条（`full.asm` 中 0 处字面量）：

| GOT | 符号 |
|---|---|
| `0x100b1b6b8` | `_$s7SwiftUI25_AppearanceActionModifierVAA04ViewE0AAWP`（`ViewModifier` 一致性见证表） |
| `0x100b1b6c0` | `_$s7SwiftUI25_AppearanceActionModifierVMn`（nominal 描述符） |
| `0x100b1b6c8` | `_$s7SwiftUI25_AppearanceActionModifierVN`（类型元数据符号） |

⇒ 没有 `…V6appear7disappear…cfC` 这类带标签的 init 符号 ⇒ **字段名（appear/disappear）与次序不能从本镜像的符号串读出**。

**（c）字段次序的指令级证据（结构 + 动作语义）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ae3a8..3ac` | `ldrsw x8,[x8,#0x24]` / `add x8, x19, x8` | FOV 下标 1 = `ModifiedContent` 的 `modifier` 字段（泛型类型，FOV 基址 md+0x20） |
| `1002ae3b0..3b4` | `adrp x9,0x1002c1000` / `add x9,x9,#0x6c4` | x9 = `0x1002c16c4`（thunk → `0x1002b0b54`） |
| `1002ae3b8` | `stp x9, x20, [x8]` | **字段 0 = `.some(0x1002b0b54)`**（P=出现动作：置 `_searchViewIsVisible=true` → `0x1002b0c20` 注入检索 → 置 `_searchFocused=true`） |
| `1002ae3bc` | `stp xzr, xzr, [x8, #0x10]` | **字段 1 = `.none`**（16 B 全 0） |
| `1002ae420..428` | `ldrsw x8,[x8,#0x24]` / `add x8,x19,x8` / `stp xzr, xzr, [x8]` | 第二次写入（同 body 的对称修饰符，md 记录 `0x100987b90`）：**字段 0 = `.none`** |
| `1002ae42c..434` | `adrp x9,0x1002c1000` / `add x9,x9,#0xddc` / `stp x9, x20, [x8, #0x10]` | **字段 1 = `.some(0x1002c1ddc → 0x1002b1334)`**（Q=消失动作：写 1 State、调 `Task.cancel()` 两次） |

⇒ 两个 `Optional<() -> Void>` 各 16 B，总 32 B，与 32 B 的 `stp` 宽度吻合；`.onAppear` 型闭包落在 **字段 0**，`.onDisappear` 型闭包落在 **字段 1**。

**（d）次序结论**：**字段 0 = 出现闭包、字段 1 = 消失闭包**（**强推断**：`0x1002b0b54` 的体内动作 = 置可见/聚焦/注入检索，`0x1002b1334` 的体内动作 = `Task.cancel()`×2 的收尾；两处写入前后均未见 `onAppear`/`onDisappear` 专用外部函数，说明 `@inlinable` 的 `onAppear`/`onDisappear` 已被内联成直接写 `_AppearanceActionModifier` 值，随后各调一次本地「`View.modifier(_:)` 形态」封装 `0x1002ae3cc bl 0x100029670` / `0x1002ae418 bl 0x100029998`）。**字段的 SwiftUI 内部字面命名（appear/disappear）未证实**（无接口、无符号）。

### 2-4 点名项 4：`0x1002b5c40` 的 State 读写全表 + View 归属（闭合）

**（a）View 归属 = `BookTextSearchView`**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b5c60` | `mov x19, x20` | self ← x20（Swift 的 x20=self 约定） |
| `1002b5c74` | `bl 0x1002acb1c` | `0x1002acb1c: adrp x1,0x100b77000 / add x1,x1,#0xe78 / adrp x2,0x1009da000 / add x2,x2,#0x400 / b 0x10002aad8` ⇒ 元数据访问器（缓存槽 `0x100b77e78`，**描述符 `0x1009da400`**） |
| — | `r377_tbl.py 1009da400` | `desc 0x1009da400 "BookTextSearchView" kind=17(struct) NumFields=25 FOVOff=2 | FD@0x100aa7314 RecSize=12 NumFields=25`；TALLY `{'普通存储/闭包': 9, '@Environment': 1, '@State': 15}`；字段表见 §2-1(e) |

**（b）State 读写全表**（FOV 基址 = md+0x10，index = (off−0x10)/4；访问器 0x1009740e4 = `State.wrappedValue.getter`、0x1009740f0 = `State.wrappedValue.setter`；类型记录由 `r388c_mn.py` 解码）

| # | 站点（ldrsw → bl） | off | idx | 字段 | State 类型（md 记录） | 读/写与值 |
|---|---|---|---|---|---|---|
| 1 | `1002b5d24` → `1002b5d58` | 0x54 | 17 | `_searchTask` | `State<Task<(),Never>?>`（`0x10097be80`） | **读**：`wrappedValue` → 非 nil（`1002b5d60 cbz x20,0x1002b5d90`）则 `1002b5d84 bl 0x1009750bc` = `Task.cancel()`（`_$sScT6cancelyyF`），`1002b5d8c swift_release` |
| 2 | `1002b5de4` → `1002b5e24` | 0x5c | 19 | `_searchedQuery` | `State<String>`（`0x10097bf50`） | **写**：trim 后的查询串（`1002b5dfc stp x28,x27,[x29,#-0x78]`，x28/x27 = `trimmingCharacters(in:)` 结果） |
| 3 | `1002b5e30` → `1002b5e6c` | 0x60 | 20 | `_userSubmittedSearch` | `State<Bool>`（`0x10097be70`） | **写 true**（`1002b5e48 mov w8,#1` / `sturb w8,[x29,#-0x78]`），**仅当 w2 标志为 1**（`1002b5e28..e2c ldur w8,[x29,#-0xa4]; tbz w8,#0,0x1002b5e70`） |
| 4 | `1002b5e70` → `1002b5eac` | 0x4c | 15 | `_isSearching` | `State<Bool>`（`0x10097be70`） | **写 true**（`1002b5e88 mov w8,#1`） |
| 5 | `1002b5fb8` → `1002b5ff0` | 0x40 | 12 | `_results` | `State<[BookTextSearchResult]>`（`0x100987c38`） | **写 []**（空数组，空串早退路径 `1002b5de0 cbz x8,0x1002b5fb0`） |
| 6 | `1002b5ff4` → `1002b6030` | 0x4c | 15 | `_isSearching` | `State<Bool>`（复用 x22 的 `0x10097be70`） | **写 false**（`1002b600c sturb wzr,[x29,#-0x78]`） |
| 7 | `1002b6034` → `1002b6070` | 0x5c | 19 | `_searchedQuery` | `State<String>`（`0x10097bf50`） | **写空串**（`1002b604c mov x8,#-0x2000000000000000` = `0xE000000000000000` 空内联串 + `1002b6050 stp xzr,x8,[x29,#-0x78]`） |
| 8 | `1002b6074` → `1002b6098` | 0x60 | 20 | `_userSubmittedSearch` | `State<Bool>`（复用 x22） | **写 false**（`1002b608c sturb wzr,[x29,#-0x78]`） |

**汇总**：`0x1002b5c40` 共触及 **5 个 State 字段 / 8 个访问点 = 1 读 + 7 写**：
- 读：`_searchTask`（idx 17）——只为取消旧检索任务。
- 写（**7 处**，非 6 处）：`_searchedQuery`(19) ×2、`_userSubmittedSearch`(20) ×2、`_isSearching`(15) ×2、`_results`(12) ×1。

**（c）全函数其余关键调用（`r369_blprof 1002b5c40 1002b60bc`）**：`CharacterSet.Ma`(0x100971f18) → `CharacterSet.whitespacesAndNewlines`(0x100971eac) → `String.trimmingCharacters(in:)`(0x100975638)；`swift_getWitnessTable` 助手(0x1000282d0 / 0x100026200)；`TaskPriority.Ma`(0x10097508c)；`MainActor.Ma`(0x10097505c) + `MainActor.shared`(0x100975050)；`swift_allocObject`(0x100976ca0) + `initializeWithCopy`(0x10002962c)；**`0x1000c8334`(0x1002b5f90) = Task 创建助手**。

**（d）伪代码（可直接实现）**

```swift
// BookTextSearchView 的方法；FOV 索引见 §2-1(e)
func applyQuery(_ query: String, markSubmitted: Bool) {       // 0x1002b5c40
    if let task = _searchTask.wrappedValue { task.cancel(); }   // idx17 读 + Task.cancel()
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if q.isEmpty {                                             // 1002b5de0 cbz → 0x1002b5fb0
        _results.wrappedValue = []                             // idx12
        _isSearching.wrappedValue = false                      // idx15
        _searchedQuery.wrappedValue = ""                       // idx19
        _userSubmittedSearch.wrappedValue = false              // idx20
        return
    }
    _searchedQuery.wrappedValue = q                            // idx19
    if markSubmitted { _userSubmittedSearch.wrappedValue = true }   // idx20（w2 门控）
    _isSearching.wrappedValue = true                           // idx15
    _searchTask.wrappedValue = Task { @MainActor in            // AFP 0x100987c30 → 0x1002c2e38 → 0x1002b8738
        await self.performSearch(q)   // 0x1002b8738（补证33 §2-2 已闭合：提交编辑主体）
    }
}
```

## 三、更正

1. **补证33 §2-4 / §四-1 的「x4/x5 = 16 B 观察值」不成立**：x4 = **body 返回类型元数据**（`[x29,#-0xf8]` 的唯一写点是 `0x1002ade98 stp x8, x0, [x29, #-0x100]` 的第二寄存器，`x0 = 0x1000260c8(0x100b78748, 0x100987b98)` = 巨型 `some View` 元数据），x5 = **UUID 类型元数据**（`0x100972824` → `_$s10Foundation4UUIDVMa`）。观察值本身以**地址**传入：`0x1002ae83c add x0, x23, x28`（x23=self、x28=FOV[5]）。补证33「929 行 dump 内 `#-0xf8]` 只有读点」的根因 = 写点藏在 `stp` 的**第二寄存器**（`r391b_slot.py` 展开 `stp/ldp` 才对得上）。
2. **补证33 §2-2(d)「`State.wrappedValue.setter` ×6」→ 实为 7 处**：`r380b_states.py` 数出 7 个 setter 站点（`0x1002b5e24 / 5e6c / 5eac / 5ff0 / 6030 / 6070 / 6098`），`r369_blprof` 的站点列表按目标去重后只列前 6 个（第 7 个 `0x1002b6098` 还被打成 `[?? 0x1002b6098]`）。漏掉的正是收尾那处 `_userSubmittedSearch = false`。
3. **FOV 基址口径分开写清**：泛型类型（`ModifiedContent` 等）FOV 基址 = `md + 0x20`；**非泛型 struct（`BookTextSearchView`）FOV 基址 = `md + 0x10`**（本轮用 `0x1002b0b78 ldrsw [md,#0x70]` → idx 24 = `_searchViewIsVisible`、`0x1002b0bc4 ldrsw [md,#0x34]` → idx 9 = `_searchFocused` 两点校准）。凡对 `BookTextSearchView` 用 (off−0x20)/4 换算的旧结论需一律 +4 修正（补证33 §2-2(d) 的 17/19/20/15/12 恰好已是 0x10 基址，无需改）。
4. **补证33 §四-3「`0x1002b6b54` 语义未读」已闭合**：= `.onSubmit(of: .text)` 键盘 return 动作（`0x1002b52d0 bl 0x100973f70`），不是提交按钮。

## 四、未证实

1. **`_AppearanceActionModifier` 字段的 SwiftUI 内部字面命名**（appear/disappear）：SwiftUI swiftinterface 拉不到（HTTP 404），镜像里只有 `Mn`/`N`/`WP` 三个符号、无带标签 init ⇒ 只能证明「字段 0 装出现闭包、字段 1 装消失闭包」（强推断，§2-3(c)(d)），不能证明字段名字面是 `appear`/`disappear`。
2. **二参闭包 `0x1002c6574` 究竟喂给哪个 SwiftUI 形参**：本轮已定 = 形参是 **String（两字，x0/x1）**、体 = `0x1002b58bc(newText, self)` 再尾调 `0x1002c62e4` → `0x1002b6b54`（`markSubmitted = true`）；物化点 `0x1002b5010/5014`（与 `sturb w9,[x29,#-0x100]`、`stp x22,x19,[x29,#-0xe8]`、`stur x0,[x29,#-0xd8]` 同属一个约 40 B 的栈上值，随后 `0x1002b50c4 ldp q0,q1,[x29,#-0x100]` 拷进 `[x29,#-0x90]` / `[x29,#-0x70]`）。**未定** = 这个 40 B 值最终传给哪个 API（候选：`Binding(get:set:)` 的 setter / `TextField` 的 `onEditingChanged` 或 `onCommit` 累加器）。判据：只需在 fn `0x1002b4660` 内追 `[x29,#-0x90]` 之后的大结构到第一个 `bl` 的形参名（`r369_blprof` 里该函数未出现 `TextField` 符号，故要看 `[?? 0x1002b4c60]`/`[?? 0x1002b4c7c]` 这两处被 blprof 误打的目的地）。
3. **本次 `onChange` 调用里 `self` 的寄存器位**（推测与 sret 缓冲合一，见 §2-1 末尾）。不影响字段结论。
4. **fn `0x1002b58bc`（`0x1002b58bc..0x1002b5c40`，900 B）的逐站点 State 表未展开**：已定签名为 `(query: String, self)`、与 `0x1002b5c40` 同族（`trimmingCharacters` + 7 读 / 6 写 State + 1 次 `Task.cancel()` @`0x1002b5a74`），被「清空按钮」以 `""` 调用、被二参闭包 `0x1002c6574` 以新文本调用 ⇒ 语义 = 「按给定文本更新草稿/查询状态并重置检索」。未做的是它的 13 个 State 站点逐条对应字段（用 `r380b_states.py` 对 `r326_dump.py 1002b58bc 1002b5c40` 的输出跑一遍即可补齐）。

## 五、脚本清单（本轮新增，前缀 `r391b_`，均在 `/tmp/txtr/`）

| 脚本 / 产物 | 作用 | 关键输出 |
|---|---|---|
| `r391b_slot.py <fstart> <off…>` / `--all` / `--range lo hi` | **新增**：把 full.asm 内某函数全部 `x29` 相对访存折算成有效偏移。支持直接形（`[x29,#imm]`）、大栈帧分裂形（`sub/add xN,x29,#k` + `ldur [xN,#-0x100]` → 有效 −k−0x100）、`stp/ldp` 第二寄存器 +8、`mov/add/sub xN,x29` 寄存器复制跟踪，遇 `bl/br/blr/b` 清空跟踪 | `[x29,#-0xf8]` 唯一写点 = `0x1002ade98 stp x8,x0,[x29,#-0x100]`；`[x29,#-0xc0/-0xb8]` 唯一写点 = `0x1002adf4c stp x22,x21,[x29,#-0xc0]`；fn `0x1002b4660` 内 `[x29,#-0xf8]` 4 处（1 写 3 读） |

复用：`r326_dump.py`（区间 dump）、`r388c_mn.py`（mangled 记录解码）、`r388c_bltgt.py`（b/bl/b.cond 目标）、`r388c_adrp2.py` / `r388c_adrptgt.py`（地址物化）、`r380b_states.py`（State 站点）、`r369_blprof.py`（bl 目标语义）、`r377_tbl.py`（描述符字段表）、`r371_who.py`（rebase 数据槽）、`r176_fstarts.json`（函数边界）、`r358_binds.json` / `r156_chain.json` / `r368_stubmap.json`（GOT 槽名）。

复现命令：

```sh
cd /tmp/txtr
python3 r391b_slot.py 1002ada84 -0xf8 -0x100 -0xf0
python3 r391b_slot.py 1002ada84 -0xc0 -0xb8
python3 r391b_slot.py 1002b4660 -0xf8
python3 r326_dump.py 1002ade80 1002adea4     # [x29,#-0xf8] 写点 + 0x1000260c8 调用
python3 r326_dump.py 1002ae798 1002ae864     # onChange 实参装配全段
python3 r326_dump.py 1002ae6f0 1002ae760     # x28=FOV[5] 的来源（ldp x8,x23,[x29,#-0xc0]）
python3 r326_dump.py 1002b0b54 1002b0c20     # FOV 基址校准（idx 24 / idx 9）
python3 r377_tbl.py  1009da400               # BookTextSearchView 25 字段表
python3 r388c_mn.py  100987b98               # body 返回类型（巨型 ModifiedContent 链）
python3 r326_dump.py 1002b5c40 1002b60bc     # 或用已有 r388c_f_b5c40.txt
python3 r380b_states.py r388c_f_b5c40.txt --n 6
python3 r369_blprof.py 1002b5c40 1002b60bc
python3 r326_dump.py 1002b6b54 1002b6c40     # 第三调用者
python3 r326_dump.py 1002c62e4 1002c6314
python3 r326_dump.py 1002b5240 1002b52e0     # onSubmit 实参（x1=0x1002c65c4）
python3 r388c_bltgt.py   1002b6b54 1002c62e4 1002c6574
python3 r388c_adrptgt.py 1002c62e4 1002c6574
python3 r326_dump.py 1002ae3b8 1002ae470     # _AppearanceActionModifier 两次写入
```

