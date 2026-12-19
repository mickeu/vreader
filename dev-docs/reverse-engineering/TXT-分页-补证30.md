# 静页阅读反汇编取证 · TXT 分页 补证30

（第 367 轮，脚本前缀 `r367_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证29.md` §三「未证实」2 条：①`0x1002b1bb0` / `0x1002b1cd4` / `0x10020dd28` 的源码名；②`0x1002b5c40` 的源码方法名 + `VWT+0x54` 字名。二进制 `Payload/txt-reader.app/txt-reader`，13,414,976 B，vaddr = 0x100000000 + fileoff；函数边界一律取 `r176_fstarts.json`（30460 条）。本轮开工 00:25、草稿落盘 00:40、定稿 00:44（约 19 分钟）。）

## 一、结论汇总

| 补证 29 未证实项 | 本轮结论 |
|---|---|
| ① 三函数源码名：`0x1002b1bb0` / `0x1002b1cd4` / `0x10020dd28` | **源码名 = 静态不可证（结构性无载体）**，判据由「未找到」升级为「枚举完 7 类载体后全 0」；**业务语义三条全部定出**（见 §2-2） |
| ② `0x1002b5c40` 源码方法名 | **仍不可证**（判据同 ①，7 类载体全 0，含 3 个直调点均无名字载体）；**语义**沿用补证 24–27：`BookTextSearchView` 的搜索提交入口 `(query: String, userSubmitted: Bool)` |
| ② `VWT+0x54` 字名 | **闭合 = `extraInhabitantCount`（`uint32_t`）**；同表 `+0x50 = flags`（`TargetValueWitnessFlags`，内部 `uint32_t Data`）——本地 ABI 头原文 + 本镜像 455 个「已填完」VWT 的宽度实证，双向钉死（见 §2-3） |
| （顺手，≤8 分钟的补证 29 §四 小项）`0x1002b5c40` 三个调用点的 `w2`（`userSubmitted`）取值 | **闭合**：`0x1002b1150 mov w2,#0x0` / `0x1002b6c18 mov w2,#0x1` / `0x1002ba6b8 mov w2,#0x1`（§2-4）|

**本轮新增的硬事实（不含推测）**

1. `0x1002b1cd4` 的实参来自 **`PendingTXTEdit`（desc `0x1009da38c`）指针**：`0x1002b1bb0` 尾调用 `mov x0, x21 ; bl 0x1002b1cd4`（`0x1002b1cac..cb4`），进入后被 `stur x0,[x29,#-0x88]` 存下；函数内 `ldp x8,x9,[x29,#-0x90]` + `ldrsw x8,[x8,#0x14]`（= `PendingTXTEdit` 字段 #1 的偏移）算出 `arg0 + FOV[1]`（`0x1002b1fc0..1fc8`）——`PendingTXTEdit` 字段表 `[0] id: UUID / [1] book: Book / [2] query / [3] replacement / [4] result: BookTextSearchResult? / [5] matchCount: Int`（`r255_layout.py 1009da38c`）。⇒ `0x1002b1cd4` 的签名是 `(self: BookTextSearchView, pendingEdit: PendingTXTEdit) -> Void`。
2. `0x10020dd28` 是 **`swift_task_create` 的「二次包装」型 partial-apply 适配体**：它把调用方给的 `(async函数指针记录, 闭包上下文)` 再包进一个 `swift_allocObject` 出来的新对象（`+0x10`=AF 记录、`+0x18`=原上下文），自己再以 AF 记录 `0x100984f18 / 0x100984f28 → 0x10024d0d0` 去 `swift_task_create`；`Task.Success = [BookTextSearchResult]`（typeref `0x100984f20` 解出）。这条正好解释补证 29 §1-1 环 1 的 `ldp x21,x20,[x20,#0x10]`（= 从新对象取 AF 记录与原上下文）。
3. `0x1002b1bb0` 是 **`BookTextSearchView._pendingEdit = nil` + 尾调 `0x1002b1cd4`** 的 72 指令薄壳：`ldrsw x20,[md,#0x64]`（FOV[21] = `_pendingEdit` 偏移）→ `storeEnumTagSinglePayload(.none)` → `State.wrappedValue.setter`（GOT `0x100b1c050` → `_$s7SwiftUI5StateV12wrappedValuexvs`）→ `bl 0x1002b1cd4`。
4. 全文件唯一的「取 `0x1002b1bb0` 地址」物化点是 `0x1002c3b90` 一枚 28 B thunk（`adrp x2,0x1002b1000 ; add x2,x2,#0xbb0 ; b 0x1002c0354`，`0x1002c3ba4`），`0x1002c0354` 是「按两个类型的 align 计算偏移后 `br x2`」的通用 reabstraction thunk（30 指令）——**这是闭包/函数值转接，不是名字载体**（指令里没有任何符号名）。
5. 符号面孔径（`r367_chan.py` 实测）：43 个 section 中 **`__debug*` / `__DWARF` = 0 个**；`LC_SYMTAB nsyms=3263` 里 **N_UNDF 3261 条、有定义的只有 2 条**：`radr://5614542`（n_type 60，N_ABS）与 `__mh_execute_header`（n_type 15，N_SECT，值 `0x100000000`）⇒ **`__text` 内的本地符号 0 条**。30460 个函数起点里 0 个有名字（唯一有名字的 1860 个地址都是 `__stubs` 的导入桩，占 6.1%）。

## 二、逐条证据

### 2-1 「源码名不可证」的七类载体普查（`r367_chan.py`，可直接复现）

**口径**：Swift/ObjC 二进制里能承载「函数源码名」的静态载体只有 7 类；本轮对 4 个目标逐类实测：

| # | 载体 | 本镜像实测（全文件） | 0x1002b1bb0 | 0x1002b1cd4 | 0x10020dd28 | 0x1002b5c40 |
|---|---|---|---|---|---|---|
| 1 | `LC_SYMTAB` 本地/外部 nlist | nsyms=3263；N_UNDF 3261；定义 2（`radr://5614542` + `__mh_execute_header`，均在 `__TEXT` 头，无一处 = 目标） | 0 | 0 | 0 | 0 |
| 2 | `__debug_*` / DWARF（含 `.debug_str` 名） | **0 个 section** | 0 | 0 | 0 | 0 |
| 3 | chained-fixup 指针（`r171_fixups.rev`：函数指针槽 / vtable / 协议见证表） | 35312 条 fixup | 0 | 0 | 0 | 0 |
| 4 | 4 字节 rel32（相对指针：类型描述符 / 方法描述符 / typeref） | 全文件 4B 对齐扫描 | 0 | 0 | 0 | 0 |
| 5 | 4 字节绝对低 32 位（老式指针） | 全文件 4B 扫描 | 0 | 0 | 0 | 0 |
| 6 | `adrp+add` 字面量物化（取函数地址，`adrp_index.txt`） | 132022 条索引 | 1（`0x1002c3ba4`，闭包 thunk） | 0 | 0 | 0 |
| 7 | `bl/b` 直调点 | `r352_bl.py` | 0（仅经 thunk） | 1（`0x1002b1cb4`，在 `0x1002b1bb0` 内） | 1（`0x1002b8aa0`，在 `0x1002b87d4` 内） | 3（`0x1002b1158` / `0x1002b6c20` / `0x1002ba6c0`） |

**为什么这 7 类就够**：Swift 里「本地函数名」只有 4 种静态出口——(a) 符号表（被 strip，见 #1）；(b) DWARF（无，见 #2）；(c) 运行期查名的元数据里挂 mangled 名（class vtable / method descriptor / protocol requirement / keypath / 泛型特化记录，它们都要用指针或相对指针引用函数体，见 #3–#6，全 0）；(d) 反射串（`__swift5_reflstr` / `__swift5_fieldmd` 只记**类型名与字段名**，不记函数名，且它们以描述符为锚点，不引用函数地址）。本镜像 `BookTextSearchView` 是 **struct**（desc `0x1009da400` flags `0x10051` → kind 17 = Struct，`r255_layout.py`），struct 没有 vtable、没有 method descriptor ⇒ 它的方法天生无名字载体。

**补一条「虽然多但不是函数引用」的量化**（`r367_symscan.py` 三轮跑）：`__swift5_typeref` 区（`0x1009ea3e0..0x100a92830`，0xa8450 B）里 symbolic-mangled 记录 **27910** 条：`bind:+Mn` 22780（类型描述符）、`bind:+MQ` 2958（协议描述符/协议见证）、`bind:+Mp` 48（协议）、`rebase` 2124；把 rebase 目标逐个定位（`r367` 第三段扫描，27559 条命中里有 fixup 的）：**2074 / 2074 全落在描述符区（`__constg_swiftt` / `__swift5_types` 侧），落在 `__text` 的 0 条**；bind 侧名字 100% 是 `…Mn`/`…MQ`/`…Mp` 结尾（类型/协议描述符），**没有一条是函数名**。⇒ 该区虽大，对「函数源码名」贡献恒为 0。

**直方图证据（`r367_chan.py` + `r176_fstarts.json`）**

- `LC_FUNCTION_STARTS` 解出 **30460** 个函数起点（`0x100004000..0x100971be0`，全部落在 `__TEXT,__text` 0x96dbf4 字节内；`__stubs` 起点 `0x100971bf4` 之后无条目）。
- 有静态名字的代码地址：**1860 个**（`stubmap.json`，全在 `__TEXT,__stubs` 0x5754 字节内，一桩 8 B：`adrp x16,…; ldr x16,[x16,#imm]; br x16`），即 **1860 / 30460 = 6.1%**，其余 **30460 个本地函数 = 0 个名字**。
- 有绑定的 GOT 槽 **9546** 条 → 唯一导入符号 **3239** 个（`r349_imports.json` / `r358_binds.json`）。全文件字符串里 `BookTextSearchView` 只出现 **1** 次、`PendingTXTEdit` **1** 次（都在 `__swift5_reflstr` 类型名区），mangled 形式（`…BookTextSearchView…`）在 3239 个导入名里 **0** 次（本 App 自己的符号不会被自己 import）。
- 结论口径：4 个目标**不属于「还没找到」**，而是「被 strip 之后，任何静态可读的载体都没有它的名字」。要拿源码名只剩 dSYM 原件 / 共享缓存符号 / 运行期反射（本机无 dyld shared cache，**不可静态证**）。

### 2-2 三个目标的业务语义（由被调符号 + 常量指针 + 元数据反推，全部可复核）

#### (a) `0x1002b1bb0`（fn `0x1002b1bb0..0x1002b1cd4`，0x124 B，72 指令 + `ret 0xd65f03c0`@`0x1002b1cd0`）

| 地址 | 指令 / 字面量原文 | 解释 |
|---|---|---|
| `1002b1bc8..bcc` | `mov x21, x1` / `mov x19, x0` | 形参：x0 = `BookTextSearchView`（swiftself 由 prologue 存 x20→此处 x19），x1 = 待转交实参 |
| `1002b1bd0..be8` | `adrp x22,0x100b77000; add x22,#0xe10` / `adrp x23,0x10098c000; add x23,#0xcc0` / `bl 0x1000260c8` | `0x1000260c8` = 缓存式 `swift_getTypeByMangledNameInContext2`（`0x100976f40` 的 stub 绑定名）；`r367_typeref.py 10098ccc0` → `<DESC:PendingTXTEdit>Sg` = **`Optional<PendingTXTEdit>`** 元数据 |
| `1002b1bec..c14` | `ldur x8,[x0,#-8]` / `ldr x8,[x8,#0x40]` / `___chkstk_darwin`（GOT `0x100b19f28`） / `sub x24,x9,x12` | VWT `+0x40` = Size → 动态 alloca 一块 `Optional<PendingTXTEdit>` 缓冲（x24） |
| `1002b1c18..c30` | 同法再来一次（`x25`） | 第二块同型缓冲 |
| `1002b1c34..c54` | `mov x0,#0; bl 0x1002a11b0` / `ldr x8,[x8,#0x38]` / `mov x0,x25; mov w1,#1; mov w2,#1; blr x8` | `0x1002a11b0` = `PendingTXTEdit` 元数据访问器（`b 0x10002aad8`，desc `0x1009da38c`）；VWT `+0x38` = `storeEnumTagSinglePayload` → 往 x25 写 tag=1、`numEmptyCases=1` ⇒ **`Optional<PendingTXTEdit>.none`** |
| `1002b1c58..c60` | `mov x0,#0; bl 0x1002acb1c` / `ldrsw x20,[x0,#0x64]` | `0x1002acb1c` = `BookTextSearchView` 元数据访问器（desc `0x1009da400`）；`md+0x64` → 字段偏移向量第 (0x64-0x10)/4 = **21** 项 = `_pendingEdit: State<PendingTXTEdit?>`（`r255_layout.py 1009da400 [21]`） |
| `1002b1c64..c74` | `bl 0x100029c5c`（x0=x25, x1=x24, x2=0x100b770e10, x3=0x10098ccc0） | `0x100029c5c` = 薄 thunk（17 指令 + `ret`）：`swift_getTypeByMangledName` → VWT`+0x10` = `initializeWithCopy(dest=x24, src=x25)` ⇒ 把 `.none` 拷一份 |
| `1002b1c78..c98` | `bl 0x1000260c8`（0x100b770e18 ← `0x100987010`）→ `r367_typeref.py` = `<DESC:SwiftUI.State>y<DESC:PendingTXTEdit>SgG` = **`State<PendingTXTEdit?>`** / `add x20,x19,x20` / `mov x0,x24; mov x1,x0(md); bl 0x1009740f0` | `0x1009740f0` = stub `_$s7SwiftUI5StateV12wrappedValuexvs`（GOT `0x100b1c050`）= **`State.wrappedValue` setter** ⇒ **`self._pendingEdit = nil`** |
| `1002b1c9c..ca8` | `bl 0x100029a38`（x0=x25, x1=0x100b770e10, x2=0x10098ccc0） | `0x100029a38` = `destroy` thunk（VWT`+0x08`） |
| `1002b1cac..cb4` | `mov x0,x21` / `mov x20,x19` / `bl 0x1002b1cd4` | **尾调用**同文件大函数，把入参原样转发 |

**语义（事实级）**：`0x1002b1bb0(self, pendingEdit) = { self._pendingEdit = nil; 0x1002b1cd4(self, pendingEdit) }`。它在 SwiftUI 闭包里的角色是「**清空待定编辑 + 立刻走应用编辑流程**」（`0x1002b1cd4` 才是主体，见 (b)）。名字不可证（§2-1）。

#### (b) `0x1002b1cd4`（fn `0x1002b1cd4..0x1002b22d4`，0x600 B，383 指令 + `ret`@`0x1002b22d0`）

被调符号（`r361_name.py` / `stubmap.json` / `r358_binds.json`）：`0x1002a11b0`(PendingTXTEdit md)、`0x1002acb1c`(BookTextSearchView md)、`0x100972824`($s10Foundation4UUIDVMa)、`0x1001bf3b0`(Book md)、`0x1009740e4`(State.wrappedValue getter, GOT `0x100b1c048`)、`0x1009740f0`(同上 setter)、`0x1009727f4`($s10Foundation4UUIDV2eeoiySbAC_ACtFZ = UUID.==)、`0x10097508c`($sScPMa = TaskPriority md)、`0x10097505c`($sScMMa = MainActor md)、`0x100975050`($sScM6sharedScMvgZ = MainActor.shared)、`0x1009750bc`($sScT6cancelyyF = Task.cancel)、`0x100026200`(缓存式 `swift_getWitnessTable` 包装，内调 `0x100976f64`)、`0x100976ca0`(swift_allocObject)、`0x1000c8334`(swift_task_create_common 内联体)、`0x100977030`(swift_release)。

类型记录（`r367_typeref.py`，全部实解）：`0x10098ccc0`=`Optional<PendingTXTEdit>`；`0x100987010`=`State<PendingTXTEdit?>`；`0x10097b470`=`ScPSg`=`Optional<TaskPriority>`；`0x10097e4f0`=`Optional<Book>`；`0x10097be70`=`State<Bool>`；`0x10097ed10`=`State<Book?>`；`0x10097be80`=`State<Task<(), Never>?>`。

**控制流（按块，地址逐一对应）**

1. `1002b1cf4..1d10`：`mov x22,x20`（x20 = swiftself）；存 `arg0`（`PendingTXTEdit*`）到 `[x29,#-0x88]`；取 `PendingTXTEdit` 元数据（`-0x90`）与 VWT（`-0xb8`）→ 动态 alloca（`-0xb0` 大小 / `-0xa8` 缓冲）。
2. `1002b1d40..1db8`：取 `BookTextSearchView` 元数据（x20，`-0x80` 存副本）→ alloca（`-0xd0/-0xc0`）；取 `Optional<TaskPriority>` 元数据 → alloca（`-0xc8`）。
3. `1002b1dc0..1ea8`：`UUID` md（x21 / VWT x27）→ UUID 缓冲 x24；`Optional<Book>` md → 缓冲（`-0xa0`）与 x28；`Book` md（x19）→ Book 缓冲 x23、x26。
4. `1002b1eac..1ec8`：`ldrsw x8,[md,#0x6c]`（FOV[23] = `_isApplyingEdit`）→ 读该 `State<Bool>` 原始字节并拷到栈（`-0x70`/`-0x68`，另存 `-0xec`/`-0xe8`）。
5. `1002b1ed0..1ef8`：取 `State<Bool>` md（`0x10097be70`）→ `bl 0x1009740e4`（getter）→ `ldurb w8,[x29,#-0x78]; tbnz w8,#0, 0x1002b22b4` ⇒ **`if _isApplyingEdit { return }`**。
6. `1002b1efc..1f4c`：`ldrsw x20,[md,#0x44]`（FOV[13] = `_workingBook`）→ `State<Book?>` getter（`0x10097ed10`）→ `ldr x25,[x25,#0x30]`（Book VWT `+0x30` = `getEnumTagSinglePayload`）→ `cmp w0,#1`：
   - `1002b1f50..1f58` tag==1（nil）：`initializeWithCopy(Book)`（`0x100029670` → VWT`+0x10`）从 `x22=self` 直接拷 → **`self.book`**（字段 #0 偏移 0，与 `self` 同址；补证 29 §1-4）
   - `1002b1f90..1f98` tag!=1：`0x10002962c`（VWT`+0x20` = `initializeWithTake`）把 `_workingBook` 搬进 x26
   ⇒ **`let book = _workingBook ?? self.book`**（`x26`）
7. `1002b1f9c..1fe8`：`0x100029670`（`initializeWithCopy`，md=`UUID`）`dest=x24, src=x26` ⇒ `x24 = book.id`；`destroy(x26)`；`ldrsw x8,[PendingTXTEdit md,#0x14]`（FOV[1] = `book` 字段）→ `x26 = arg0 + FOV[1]` = `&pendingEdit.book`；`bl 0x1009727f4`（`UUID.==`，x0=`&book.id`, x1=`&pendingEdit.book`）⇒ **`book.id == pendingEdit.book.id`**；`tbz w20,#0,0x1002b22b4` ⇒ 不等就 return（↓ 注意：按 A64，`tbz w20,#0` 跳的是「bit0==0」即「不相等」）。
8. `1002b1ff4..20a4`：再来一遍 `_workingBook` 取值（`-0x100` 里存着 `State<Book?>` md 与 FOV[13]）→ `x23 = book`；`ldrsw x8,[Book md,#0x68]`（FOV[22] = `contentVersion`）→ `x20 = book.contentVersion`；`destroy(x23)`；`ldrsw x8,[Book md,#0x68]; ldr x8,[x26,x8]` ⇒ `x8 = pendingEdit.book.contentVersion`；`cmp x20,x8; b.ne 0x1002b22b4` ⇒ **`book.contentVersion == pendingEdit.book.contentVersion`**。
9. `1002b20a8..20cc`：把上文的 `_isApplyingEdit` 字节写回并置 `tag=1`→ setter（`0x1009740f0`，md = `State<Bool>`）⇒ **`_isApplyingEdit = true`**。
10. `1002b20d0..212c`：`ldrsw x8,[md,#0x54]`（FOV[17] = `_searchTask`）→ 取 `State<Task<(),Never>?>` md（`0x10097be80`）→ getter → `cbz x19,0x1002b2130`：非 nil 时 `Task.cancel`（`0x1009750bc`，x1/x2/x3 = GOT `0x100b1d958`=`$sytN` / `0x100b1d700`=`$ss5NeverON` / `0x100b1d708`=`$ss5NeverOs5ErrorsWP`）→ `swift_release`。
11. `1002b2130..2158`：`ldrsw x8,[md,#0x4c]`（FOV[15] = `_isSearching`）→ 读 State 原始字节 → 以 `wzr` 为 tag → setter ⇒ **`_isSearching = false`**。
12. `1002b215c..2170`：`ldrsw x8,[md,#0x1c]`（FOV[3] = `currentReadingOffset: UInt64?`）→ `ldr x9,[x8]`（8B payload）/ `ldrb w8,[x8,#8]`（tag）→ 存 `-0x80` / `-0x90` ⇒ 读 **`self.currentReadingOffset`**。
13. `1002b2174..2198`：`$sScPMa`（TaskPriority md）→ VWT`+0x38`（`storeEnumTagSinglePayload`）写 `tag=1, n=1` 到 `-0xc8` 缓冲 ⇒ **`Optional<TaskPriority>.none`**（Task 优先级 = nil）。
14. `1002b219c..21cc`：`initializeWithCopy(dest=x25, src=self, md=BookTextSearchView)` + `initializeWithCopy(dest=x24, src=arg0, md=PendingTXTEdit)` ⇒ 把**整个视图值 + 待定编辑**各拷一份进闭包捕获。
15. `1002b21d4..2204`：`$sScMMa`→`$sScM6sharedScMvgZ`（`MainActor.shared`）+ `swift_getWitnessTable($sScMScAsMc, MainActor md)`（经 `0x100026200` 缓存）⇒ 为 `@MainActor` 闭包取 actor 与见证表。
16. `1002b2208..223c`：按 `BookTextSearchView` / `PendingTXTEdit` 的 VWT`+0x50`（flags 低字节 = alignMask）算闭包上下文布局（`x26 = alignUp(0x20, align(view))`，`x27`、`x28`）。
17. `1002b2240..2258`：`swift_allocObject(md=0x100b2b398, size=x28+9, align)` → 新对象；`stp x20,x22,[x0,#0x10]`（MainActor.shared + 见证表）。
18. `1002b225c..2290`：`initializeWithTake` 搬 view 与 pendingEdit；`str x9,[x8]; strb w9,[x8,#8]` 写 `currentReadingOffset`。
19. `1002b2294..22ac`：`x3 = 0x100987ca8`（async 函数指针记录：`s32 → 0x1002c44e0`，word1 = `0x20`）；`x2 = Optional<TaskPriority>.none`；`x4 = 新对象`；`bl 0x1000c8334`（`swift_task_create_common` 内联体，补证 27 §2）→ 建 Task；`bl 0x100977030`（swift_release）。

**语义（事实级）**：`0x1002b1cd4` = 「**应用待定 TXT 编辑**」的发起者：
> 若正在应用编辑则返回；取 `book = _workingBook ?? self.book`；仅当 `book.id == pendingEdit.book.id` 且 `book.contentVersion == pendingEdit.book.contentVersion` 才继续；随后 `_isApplyingEdit = true`、取消旧 `_searchTask`、`_isSearching = false`，用 `Task(priority: nil)` 在 `@MainActor` 上启动异步体 `0x1002c44e0`（捕获 view 副本、pendingEdit 副本、currentReadingOffset）。

`0x1002c44e0`（54 指令）：`0x1002acb1c`(BookTextSearchView md) / `0x1002a11b0`(PendingTXTEdit md) / `swift_task_alloc` ×3 / `0x1001d9efc` = **`TextEditResult` 元数据访问器**（desc `0x1009d91ec`，`r367` 实解） / `MainActor` / `b 0x1002b9dec`（首段 `MainActor` hop，末 `b 0x100977114` = `swift_task_switch`）。⇒ 异步体要产出/用到 `TextEditResult`（补证 26/24 的 `onEditResult` 走的是 `TextEditResult`）。**异步体后续 resume 点未读**（列 §四-3）。

#### (c) `0x10020dd28`（fn `0x10020dd28..0x10020df98`，0x270 B，155 指令 + `ret`@`0x10020df94`）

| 地址 | 原文 | 解释 |
|---|---|---|
| `10020dd44..dd54` | `mov x19,x4 / mov x22,x3 / mov x21,x2 / mov x23,x1 / mov x24,x0` | 5 个形参全部落 callee-saved：x0/x1 = 一对（见下），x2 = `Optional<TaskPriority>`，x3 = **async 函数指针记录**，x4 = **捕获上下文对象** |
| `10020dd58..dd70` | `0x100b6e2f0` / `0x10097b470`(`ScPSg`) → `bl 0x1000260c8` | 取 `Optional<TaskPriority>` 元数据 |
| `10020dd74..dda8` | VWT`+0x40` → `___chkstk_darwin` → alloca → `bl 0x100029c5c`（x0=x21, x1=x20, x2/x3 同上） | 把调用方给的 `Optional<TaskPriority>` 拷进栈缓冲 |
| `10020ddb0..ddd0` | `bl 0x10097508c`(=`$sScPMa`) / `ldr x8,[x8,#0x30]` / `mov w1,#1; mov x2,x21; blr x8` | `getEnumTagSinglePayload(priority, 1, TaskPriority md)` → `w25 = tag`（1 = nil） |
| `10020ddd8..dde4` | `mov x0,x19; bl 0x100977048`(=`swift_retain`) / `cmp w25,#1` | 先 retain 上下文 |
| `10020dde8..de00` | tag==1（nil）：`destroy` + `mov w21,#0x1000` | **优先级 nil → flags = 0x1000**（`TaskPriority` 位为 0） |
| `10020de08..de24` | tag!=1：`bl 0x100975080`(`$sScP8rawValues5UInt8Vvg` = `TaskPriority.rawValue : UInt8`) → `w21 = 0x1000 \| (rawValue & 0xff)` → `destroy` | **优先级非 nil → flags = 0x1000 \| rawValue**（`bfxil x21,x25,#0,#8`） |
| `10020de28..de3c` | `ldp x26,x25,[x19,#0x10]` / `bl 0x100977144`(=`swift_unknownObjectRetain`) / `bl 0x100977030`(=`swift_release`) / `cbz x26,0x10020df0c` | 从上下文对象的 `+0x10/+0x18` 取捕获的 `(执行器?, …)` 并 retain |
| `10020de40..de78` | `bl 0x100976ec8`(=`swift_getObjectType`) / `bl 0x100975008`(`$sScA15unownedExecutorScevgTj`) / `bl 0x10097712c`(=`swift_unknownObjectRelease`) / `cbz x23,0x10020df18` / `bl 0x100974b34`(`$sSS11utf8CStrings15ContiguousArrayVys4Int8VGvg`) | 分支 A（x23≠0，即 x1 非 0）：取 `String.utf8CString`（x0=x24, x1=x23 ⇒ **x0/x1 是一整个 `String`**） |
| `10020de7c..de94` | `swift_allocObject(md=0x100b29098, 0x20, 7)` / `stp x22,x19,[x0,#0x10]` | 新对象（**+0x10 = 原 async 函数指针记录 x22，+0x18 = 原上下文 x19**） |
| `10020dea0..deec` | `0x100b76060` / `0x100984f20` → `bl 0x1000260c8` → `x2 = Task.Success 元数据`；`orr x8,x25,x20`；`0x100984f28` 作为 x3；`x0=x21(flags)`；`x4=新对象`；`bl 0x1009770cc`(=`swift_task_create`) | 分支 A 的 `swift_task_create`（x3 = AF 记录 **`0x100984f28` → 0x10024d0d0**，aux `0x20`；x2 元数据见下） |
| `10020df18..df78` | 同上但 `md=0x100b29070`、x1=0（无 taskOptions）、x3 = **`0x100984f18` → 0x10024d0d0** | 分支 B（x23==0，空 String）：`swift_task_create(flags=x21, options=null, md, AF=0x100984f18, ctx=新对象)` |
| `10020def0..df04` | `swift_release(x19)` / `swift_release(x23)` / `mov x0,x20` → 返回 | 释放并返回 Task 引用 |

**关键解码**（`r367_typeref.py 100984f20`）：`<DESC:BookTextSearchResult>` + `Say…G` ⇒ **`[BookTextSearchResult]`**，即本 Task 的 `Success` 类型。⇒ `0x10020dd28(队列参数, priority: TaskPriority?, asyncFnRecord, capturedCtx)` 抛出的 Task 产出 **`[BookTextSearchResult]`**；它自己包的 AF 记录指向 **`0x10024d0d0`**（补证 29 §1-1 的四环转发链首环），而 `0x10024d0d0` 第一件事就是从 `x20+0x10` 取 `(x3=AF 记录, x4=上下文)` 再尾调（与 `stp x22,x19,[x0,#0x10]` 完全对上）。

**唯一调用点**：`0x1002b8aa0`（fn `0x1002b87d4..0x1002b8bd8`，257 指令）。
```
1002b8a88 adrp x3,0x100987000 ; add x3,x3,#0xc50   ; x3 = 0x100987c50（AF 记录 → 0x1002c30a8, aux 0x20）
1002b8a90 mov x0,#0                                       ; flags/字符串字面量首字 = 0
1002b8a94 mov x1,#0                                       ;                   次字 = 0（空 String）
1002b8a98 mov x2,x25                                      ; Optional<TaskPriority>
1002b8a9c mov x4,x19                                      ; 新闭包上下文（0x1002b8a4c swift_allocObject 造）
1002b8aa0 bl 0x10020dd28
1002b8aa8 str x0,[x22,#0xb0]                              ; 存回 BookTextSearchView 某字段
```
⇒ 语义：`0x1002b87d4` 是 `0x1002b8738` 那条 async 函数的**挂起后续体**（补证 21 A-3 链：`0x1002b5c40 → 0x1000c8334 → 0x1002c2e38 → 0x1002b8738 → 1002b87d0 b swift_task_switch(0x1002b87d4)`），它在续体里读 `_searchTask.isCancelled`（`0x1002b87f8 bl 0x1009750d4`）、`Book`、`_queryIsEmpty`、`_isSearching`… 然后用 `0x10020dd28` 以 `Task(priority: nil)` 启动 `0x1002c30a8 → 0x1002b8ff4 → 0x1002b9014 → 0x100223398(&Book, x4, x5, x6, 200)`（补证 29 §1-1）的**全书子串检索**，`Success = [BookTextSearchResult]`，并把返回的 Task 存回 `[x22,#0xb0]`。`0x10020dd28` 本身是**编译器生成的 async partial-application 适配体**（不是业务函数；源码里没有对应的一行代码，只是调用点的语法糖）。

### 2-3 `VWT+0x54` = `extraInhabitantCount`（**闭合**）

**对象**：`0x1002b5c40` 所属类型 = `BookTextSearchView`（desc `0x1009da400`）。
- 元数据地址：`r255_layout.py 1009da400` → `metadata = 0x100b77ea0`。
- 直接读（`r367` 实测）：`[0x100b77ea0] = 0x0000000000000200`（MetadataKind=Struct）；`[0x100b77ea8] = rebase → 0x1009da400`（Description）；**`[0x100b77e98] (md-8) = 0x0020000000b77e20`（chained fixup rebase → `0x100b77e20`）= VWT 指针**。
- VWT `0x100b77e20` 全表（`r367` 直读 + fixup 解）：

```text
+0x00 0010_0000_002a58a4  rebase→0x1002a58a4  initializeBufferWithCopyOfBuffer
+0x08 0010_0000_002a6950  rebase→0x1002a6950  destroy
+0x10 0010_0000_002a7014  rebase→0x1002a7014  initializeWithCopy
+0x18 0010_0000_002a80a0  rebase→0x1002a80a0  assignWithCopy
+0x20 0010_0000_002aa048  rebase→0x1002aa048  initializeWithTake
+0x28 0010_0000_002aacfc  rebase→0x1002aacfc  assignWithTake
+0x30 0010_0000_002ac838  rebase→0x1002ac838  getEnumTagSinglePayload
+0x38 0080_0000_002ac9ac  rebase→0x1002ac9ac  storeEnumTagSinglePayload
+0x40 0000_0000_0000_0000  u64 size   = 0        （静态 pattern 未填）
+0x48 0000_0000_0000_0000  u64 stride = 0
+0x50 0000_0000_0040_0000  u32 flags  = 0x00400000 = Incomplete
+0x54 0000_0000_0000_0000  u32 extraInhabitantCount = 0
```

**ABI 依据（本地头原文，逐字）**
- `r235_ValueWitnessTable.h:121-125`：
  ```cpp
  // Handle the data witnesses explicitly so we can use more specific
  // types for the flags enums.
  typedef typename Runtime::StoredSize size;
  typedef typename Runtime::StoredSize stride;
  typedef TargetValueWitnessFlags<typename Runtime::StoredSize> flags;
  typedef uint32_t extraInhabitantCount;
  ```
  ⇒ 紧跟在 8 个函数见证之后的 4 个字段：`size`(StoredSize=8B) `stride`(8B) `flags`(4B) `extraInhabitantCount`(4B)；`+0x40 / +0x48 / +0x50 / +0x54`。
- `r235_ValueWitness.def:235-238`：
  ```
  ///   UINT_TYPE extraInhabitantCount;
  ///
  /// The number of extra inhabitants in the type.
  DATA_VALUE_WITNESS(extraInhabitantCount, ExtraInhabitantCount, UINT_TYPE)
  ```
  （同文件 188 `size`、202 `stride`、231 `flags` 三条 `DATA_VALUE_WITNESS` 依次排在其前。）
- `r235_ValueWitnessTable.h:212-215`：
  ```cpp
  /// The number of extra inhabitants, that is, bit patterns that do not form
  /// valid values of the type, in this type's binary representation.
  unsigned getNumExtraInhabitants() const { return extraInhabitantCount; }
  ```
- `swift_MetadataValues.h:237`：`Incomplete = 0x00400000,`（`TargetValueWitnessFlags::Data` 为 `uint32_t`，同文件 222–249）⇒ 本镜像 `+0x50` 恰好读到 `0x00400000`，**同时证明了两件事**：`+0x50=flags`、`+0x54=extraInhabitantCount`，以及「静态 pattern 的 size/stride/extraInhabitant 为 0 是因为 `Incomplete` 位」。
- 写入方（编译器静态发射）：`/tmp/irgen_dl/GenValueWitness.cpp:1235-1253`
  ```cpp
  case ValueWitness::Flags: … return B.addInt32(getValueWitnessFlags(...).getOpaqueValue());
  case ValueWitness::ExtraInhabitantCount: … return B.addInt32(getExtraInhabitantCount(&concreteTI, IGM));
  ```
  （`size/stride` 走 `addSize/addStride`，静态不可知时填 `B.addSize(Size(0))`，同文件 895–908）⇒ 说明静态 0 是「布局未完成」占位，运行时由 `swift_initStructMetadata` 回填（本镜像无 libswiftCore 字节，回填值不可静态读）。

**宽度实证（本镜像 455 个「已填完」的 VWT，`r367` 扫描）**：`size/stride` 必须按 8 字节读、`flags/extraInh` 必须按 4 字节读，否则对不上。样本：

| VWT | size(+0x40) | stride(+0x48) | flags(+0x50) | extraInh(+0x54) |
|---|---|---|---|---|
| `0x100b1e790` | 65 | 72 | `0x02030007` | **2147483646**（0x7FFFFFFE） |
| `0x100b1e640` | 144 | 144 | `0x02030007` | 2147483647（0x7FFFFFFF） |
| `0x100b1e920` | 1 | 1 | `0x00200000` | **239** |
| `0x100b1f1c8` | 1 | 1 | `0x00200000` | 254（0xFE，1 字节类型的上限） |
| `0x100b1e540` | 16 | 16 | `0x02000007` | 0 |

**给定输入即可直接实现**（伪代码）：
```c
// 读某 struct 的 extraInhabitantCount（静态）
uint64_t vwt = *(uint64_t*)(md - 8) & 0xFFFFFFFFFULL;   // md-8 是 chained fixup（低 36 位 = 目标低 36 位）
uint32_t flags = *(uint32_t*)(vwt + 0x50);              // TargetValueWitnessFlags::Data
uint32_t extra = *(uint32_t*)(vwt + 0x54);              // extraInhabitantCount
if (flags & 0x00400000) { /* Incomplete：静态 size/stride/extra 均无意义，需运行期 swift_initStructMetadata */ }
```

### 2-4 `0x1002b5c40` 的语义侧补强（源码名仍不可证）

- 调用点 3 处（`r352_bl.py`）：`0x1002b1158`（fn `0x1002b0c20`）、`0x1002b6c20`（fn `0x1002b6b54`，补证 25 §2 的 `onEdit` 尾段）、`0x1002ba6c0`（fn `0x1002ba140`）——与前轮一致（补证 24「全二进制仅 3 条 `bl 0x1002b5c40`」）。
- **3 个调用点的 `w2`（`userSubmitted`）本轮逐条读到**（`r326_dump.py`，各取调用前 4 条）：

| 调用点 | 前一条指令原文 | w2 |
|---|---|---|
| `0x1002b1158` | `1002b1150 mov w2, #0x0` | **false** |
| `0x1002b6c20` | `1002b6c18 mov w2, #0x1` | **true** |
| `0x1002ba6c0` | `1002ba6b8 mov w2, #0x1` | **true** |

  ⇒ 三处全是立即数、无省略、无默认参数参与（补证 24 §「是否带默认参数」这条挂账**闭合**：三个调用点都显式给 w2 = 0/1/1）。
- 它被调前先 `bl 0x1002acb1c`（`0x1002b5c74`）取 `BookTextSearchView` 元数据，随后用 `0x1000260c8` 表缓存做多次动态类型解析 ⇒ 与补证 24 §1 的「无条件写 4 个 State」一致。
- 名字通道：§2-1 表中 7 类全 0（含 nlist 0、fixup 0、rel32 0、adrp+add 0）。

## 三、更正前轮

1. **更正 补证 29 §三-1（「`0x1002b1bb0` … 三类载体全 0」以「转接体」收尾）的粒度**：原记「② adrp+add 取址仅 `0x1002c3ba0 → 0x1002b1bb0`（闭包转接体，补证 28 §二）」。本轮把 `0x1002c3ba0` 精确到指令 `0x1002c3ba4`（`add x2,x2,#0xbb0`），并把所在函数 `0x1002c3b90..0x1002c3bac`（28 B，3 条 `adrp+add` + `b 0x1002c0354`）读通：`0x1002c0354` 是「按两类型 align 求偏移后 `br x2`」的通用 reabstraction thunk（30 指令），其中**不含任何符号名**。故「载体 0」的判断不变，但「转接体」的说法现在是指令级事实，不再是推断。
2. **补全 补证 29 §三-1「`0x1002b1cd4` 是 `BookTextSearchView` 的 struct 方法（struct 方法不进 vtable、无 method descriptor）」**：该函数**不是**自发调用面——它的唯一直接调用者是 `0x1002b1bb0`（`0x1002b1cb4`），而 `0x1002b1bb0` 的唯一调用面是闭包 thunk 链（`0x1002c3b90 → 0x1002c0354 的 br x2`）。另：该函数实参是 `PendingTXTEdit*`（见 §一 新事实 1），签名 `(self: BookTextSearchView, pendingEdit: PendingTXTEdit)`，不是「无参方法」。
3. **收紧 补证 27 §2「flags 恒为 `0x1c00`」的口径（不是推翻，是分层）**：补证 27 观察到的 `0x1c00` 是 `0x1000c8334`（= `swift_task_create_commonImpl` 内联体，`1000c840c` 销毁分支之后）**在公共创建器内部**算出的 flags；本轮在 `0x10020dd28` 读到的是**发起侧**自己算的：`0x10020de00 mov w21,#0x1000`（nil）与 `0x10020de24 bfxil x21,x25,#0,#8`（非 nil，把 `$sScP8rawValues5UInt8Vvg` 返回的 `UInt8` 塞进低 8 位）⇒ `flags = 0x1000 | rawValue&0xff`。两者处于不同调用层（前者直接进 `swift_task_create`，后者进 `swift_task_create_commonImpl`），**不是同一变量**；「nil ⇒ 优先级低 8 位为 0」两处一致。补证 27 的「恒 0x1c00」只对 `0x1000c8334` 的 nil 路径成立，不要外推到发起侧。
4. **取消 补证 29 §三-2 的残余项「`VWT+0x54` 的 ABI 名称未证实」**：已闭合为 `extraInhabitantCount`（§2-3）。

## 四、未证实（逐条）

1. **4 个函数的源码名（`0x1002b1bb0` / `0x1002b1cd4` / `0x10020dd28` / `0x1002b5c40`）—— 静态不可证**
   - 判据：§2-1 七类载体全 0；nlist 有定义符号 2 条均在文件头；`__debug*` 0 section；本 App 自己符号无一被 import（3239 导入名里 `BookTextSearchView` 0 次）。
   - 「`0x10020dd28`」严格说**不是业务函数**：它是编译器为 `0x1002b87d4` 里的 async 调用生成的 partial-application 适配体（源码里没有同名声明），即便有 dSYM 也可能无名或叫 `partial apply for closure #…`。
2. **`0x10020dd28` 的 `x0/x1` 形参语义（是一个 `String`，还是别的 2 寄存器值）—— 待验证**
   - 依据：`0x10020de70 bl 0x100974b34`（`$sSS11utf8CStrings…`，`String.utf8CString.getter`）入参 `x0=x24, x1=x23` 正是 `mov x24,x0 / mov x23,x1` 存下的两个形参 ⇒ 形态上是把 `(x0,x1)` 当 `String` 用；唯一调用点传的是 `mov x0,#0 ; mov x1,#0`（空串）。
   - 存疑点：调用点传常量 0/0 的动机（空 query？还是「占位」），以及它如何与 `Task.Success=[BookTextSearchResult]` 对应，未在 `0x1002b87d4` 内逐条回核。
3. **`0x1002c44e0` 异步体（`0x1002b9dec` 之后）的 resume 链与它到底把 `TextEditResult` 写到哪个 State —— 未读**
   - 已证到：`0x1002c44e0`（54 指令，prologue 型）→ `0x1002b9dec`（MainActor hop，`b 0x100977114`）；其间取 `PendingTXTEdit` / `BookTextSearchView` / `TextEditResult` 元数据（`0x1001d9efc`）。
   - 未读：`0x1002b9dec` 之后各 resume 点的实体（需按 `swift_task_switch` 的 resume 续体地址逐段追）。
4. **`BookTextSearchView` 的 `extraInhabitantCount` 运行期真值 —— 静态不可得**
   - 静态 VWT 里 `flags=Incomplete`（§2-3），字段值要 `swift_initStructMetadata` 在 libswiftCore 内算；本镜像无 dyld shared cache 字节。
   - 可给的结构性推断（标注为推断）：该类型最后一个字段是 `_searchViewIsVisible: State<Bool>`，`State<T>` 含指针（`NonPOD/NonInline`），故 `hasSpareBits` 位不置位，`extraInhabitantCount` 预期为 0；**未实证**。
5. **`VWT+0x50` 低字节做 alignMask 的公式在 `0x1002b2208..223c` 处**：本轮只按 `ldrb w8,[x8,#0x50]` + `add #0x20` + `bic` 读作 `alignUp(0x20, alignMask+1)`（与补证 29 §1-1 环 3 的 `alignUp(0x20, align(Book))` 同形），未用两例以上数值交叉验证。

## 五、本轮新脚本清单（均在 `/tmp/txtr/`）

> 前缀撞车说明：`/tmp/txtr/r367_negzone.py`（00:05 修改，类元数据负区，补证 33 的）**不是本轮脚本**；本轮新建 = 3 个脚本（`r367_typeref.py` / `r367_symscan.py` / `r367_chan.py`）+ 3 个 dump 文本（`r367_f_1bb0.txt` / `r367_f_1cd4.txt` / `r367_f_dd28.txt`）。

| 脚本 / 产物 | 作用 | 关键输出 |
|---|---|---|
| `r367_typeref.py <rec_va…>` | 解 Swift 6.2「(rel32→名字缓冲, u32 长度)」类型记录，缓冲里的 `0x02`＝symbolic mangling（`/tmp/irgen_dl/MetadataRequest.cpp:415-455`），把槽解成 bind/rebase → 描述符名 | `<DESC:PendingTXTEdit>Sg` / `<DESC:SwiftUI.State>ySbG` / `<DESC:Book>Sg` / `<DESC:SwiftUI.State>y<DESC:Book>SgG` / `<DESC:SwiftUI.State>yScTyyt<DESC:Never>GSgG` / `Say<DESC:BookTextSearchResult>G` |
| `r367_symscan.py` | 扫 `__swift5_typeref`（0x1009ea3e0..0x100a92830）里全部 symbolic-mangled 记录（27910 条）并按 bind 后缀直方图 | `Mn` 22780 / `MQ` 2958 / rebase 2124 / `Mp` 48 ⇒ 该区**只**引类型/协议描述符，零函数地址 |
| `r367_chan.py <va…>` | Mach-O 普查：段节表、`__debug*`、`LC_SYMTAB` nlist 直方图、`LC_FUNCTION_STARTS`，并对目标做 nlist/rev-fixup/rel32/4B 绝对/adrp 引用计数 | 43 节、`__debug*` 0、nlist 3263（N_UNDF 3261 / 定义 2）、4 目标 4 类引用全 0 |
| `r367_f_1bb0.txt` / `r367_f_1cd4.txt` / `r367_f_dd28.txt` | 三段全量 dump（`r326_dump.py`） | §2-2 的指令行号来源 |
| 复用 | `r326_dump.py`（区间 dump）、`r361_name.py`（stub→mangled）、`r365_fnprof.py`（bl + GOT 槽名）、`r352_bl.py`（bl/b 反查）、`r255_layout.py`（字段表 + 静态 VWT）、`r343_scanptr.py`（fixup 扫描）、`r308_raw.py`（取 4 字节原始字）、`r367` 用到的 `r171_fixups.pkl` / `r358_binds.json` / `r349_imports.json` / `stubmap.json` / `r160_secs.json` | — |

复现命令：

```sh
cd /tmp/txtr
python3 r367_chan.py 1002b1bb0 1002b1cd4 10020dd28 1002b5c40
python3 r367_typeref.py 10098ccc0 100987010 10097b470 10097e4f0 10097be70 10097ed10 10097be80 100984f20
python3 r367_symscan.py | head -3
python3 r255_layout.py 1009da400 1009da38c 1009d8f2c
python3 r308_raw.py 1002b1cd0 1002b22d0 10020df94 1002b60b8   # 四个 ret (c0 03 5f d6)
python3 r361_name.py 1009740e4 1009740f0 10097508c 10097505c 100975050 1009750bc 1009770cc 100976ca0
python3 r326_dump.py 1002b1cd4 1002b22d4 > r367_f_1cd4.txt
```

## 六、下轮可接残线

1. **`0x1002c44e0 → 0x1002b9dec` 起的异步 resume 链**（§四-3）：按 `swift_task_switch`（`0x100977114`）的续体地址逐段读，定位「写 `TextEditResult` 到哪个 State / 调 `onEditResult`」——这是 TXT 编辑闭环的最后一环。
2. **`0x1002b87d4` 全文逐条**（257 指令，§四-2）：它读哪些 State、`x25`（Optional<TaskPriority>）来自哪里、为什么 x0/x1 传 0/0；顺带把「搜索发起者」的入口名（`submitSearch`？）的语义写实。
3. **`0x10020dd28` 的 `0x100b29070 / 0x100b29098` 两个闭包上下文类元数据**（kind=0x400 HeapLocalVariable*）——本轮只读到 kind，未解其附加字（`TargetHeapLocalVariableMetadata` 有 `OuterContext`? 见 `swift_Metadata.h:1238`），可用于反推「未命名捕获槽」。
4. **静页侧仍挂账**：`State` / `Binding` 访问器内部、`swift_*EnumTagSinglePayloadGeneric` 函数体、191 个 `keypath_once` 槽读者——全在 dyld shared cache（不可静态证），除非补 dSYM/共享缓存字节。
5. ~~`0x1002b5c40` 三个调用点的 `w2` 取值~~ —— **本轮 §2-4 已闭合**（0 / 1 / 1，全为立即数）；可顺带看 `0x1002b0c20`（w2=0 的 dry-run 调用者）与 `0x1002ba140`（w2=1）分别是哪条路径的触发者。
