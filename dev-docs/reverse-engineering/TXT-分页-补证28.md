# TXT 分页 补证 28：三函数本体反编译取证（`0x1002b1cd4` / `0x1002b1bb0` / `0x10020dd28`）+ 314 遗留可闭合项

（第 324 轮，脚本前缀 `r324_`，均在 `/tmp/txtr/`。本轮换判据：不再找源码名，改逐块反编译本体，用「入参 / 分支 / 调的 stub / 读写的字段槽 / 闭包上下文布局」定业务语义。）

## 〇、进度看板

- 状态：成稿（§一~§五 均为本轮指令级取证；§七 列未证实）
- 闭合：**5 项**
  1. `0x1002b1bb0` 业务语义（SwiftUI Button 的 action 闭包体：清空 `_pendingEdit` 后转调 `0x1002b1cd4`）—— 闭合
  2. `0x1002b1cd4` 业务语义（`_isApplyingEdit` 守卫 + `_workingBook` 判空后对 `PendingTXTEdit` 逐字段比对 + `_searchTask` 取消 + `_isSearching=false` + 起 `Task<Void, Never>`）—— 闭合
  3. `0x10020dd28` 业务语义（`swift_task_create` 工厂：`Task<[BookTextSearchResult], Never>` 起任务）—— 闭合
  4. `TextBlock` 字段 #6 `type` 的类型 = `txt_reader.BlockType`（enum，两个空 case `chapter` / `autoBlock`）—— 闭合（314 遗留）
  5. 三函数「引用面」重扫：`0x1002b1bb0` 有 1 条 `adrp+add` 引用（此前记为 0 引用）—— 闭合（含更正 1）
- 更正：**2 项**（§六）
- 未证实：**6 项**（§七）

## 一、判据换轨：三路引用面重扫（先排除「死代码」这个可能）

**结论**：三者都不是死代码。`0x1002b1cd4` 与 `0x10020dd28` 各被 1 个 `bl` 直调（恰好各 1 处）；`0x1002b1bb0` 没有任何 `bl` 调用者，但**有 1 条 `adrp+add` 取址**（0x1002c3ba4），被当作闭包函数指针装进 `SwiftUI.Button` 的 action。

| 目标 | bl/b 直调站点（`r323_xref_stubs.py`） | adrp+add 取址（`adrp_index.txt` 折叠） | rel32（补证 27 §5-2(b) 实测） | 判定 |
|---|---|---|---|---|
| `0x1002b1bb0` | 0 条 | **1 条：`0x1002c3ba4`**（`add x2, x2, #0xbb0`，在 `0x1002c3b90` 内） | 0 条 | 活代码（闭包函数指针） |
| `0x1002b1cd4` | **1 条：`0x1002b1cb4`**（在 `0x1002b1bb0` 内） | 0 条 | 0 条 | 活代码（方法体，只有单一调用点） |
| `0x10020dd28` | **1 条：`0x1002b8aa0`**（在 `0x1002b87d4` 内） | 0 条 | 0 条 | 活代码（async 任务工厂） |
| （对照）`0x1002b5c40` | 补证 27 §二 已用 | 0 条 | 0 条 | 活代码 |

三个函数的边界（`r176_fstarts.json`，唯一可信）：

```text
0x1002b1bb0  size 0x124  ( 73 条)   下界 0x1002b1cd4
0x1002b1cd4  size 0x600  (383 条)   下界 0x1002b22d4
0x10020dd28  size 0x270  (155 条)   下界 0x10020df98
```

## 二、闭合：`0x1002b1bb0` = `BookTextSearchView` 里那个 Button 的 action 闭包体（先 `_pendingEdit = nil`，再转调 `0x1002b1cd4`）

### 2-1 结论（业务语义）

`0x1002b1bb0` 是 `BookTextSearchView` 内某个 `SwiftUI.Button(...)` 的 `action: () -> Void` 闭包（`{ }` 无参，上下文在 **x20**）。它的函数体只有两件事，且顺序固定：

1. `self._pendingEdit.wrappedValue = <空 case>`（字段槽 #21 = `State<PendingTXTEdit?>`，写入值为「1 个空 case」的 Optional，即 `.none`）；
2. 把「捕获到的 `PendingTXTEdit` 值」（x1）与 `self` 一起交给 `0x1002b1cd4`。

⇒ 业务读法：**「点按钮 → 先清掉待应用的编辑（`_pendingEdit` 置空），再进入 0x1002b1cd4 去做真正的提交/比对流程」**。

### 2-2 调用面（硬数据，逐步）

```text
(1) 0x1002b1948  adrp x2, 0x1002c3000 / add x2, x2, #0xb90   ; x2 = 0x1002c3b90（转接体）
(2) 0x1002b1950  adrp x4, 0x100b1c000 / ldr  x4, [x4, #0x938] ; x4 = _$sSSN（String 元数据）
(3) 0x1002b1958  sub  x0, x29, #0x60                          ; x0 = sret 缓冲（Button 值）
(4) 0x1002b1960  mov  x1, x25 / mov x3, x22 / bl 0x100974138
    ; $s7SwiftUI6ButtonVA2A4TextVRszrlE_4role6actionACyAEGqd___AA0C4RoleVSgyyctcSyRd__lufC
    ; = SwiftUI.Button.init(_:role:action:)（Label == Text）
⇒ 0x1002c3b90 就是 action 闭包的函数指针，x22 = 0x1002b1914 处 swift_allocObject 出来的闭包上下文
```

转接体 `0x1002c3b90`（size 0x1c，7 条，逐条）：

```text
1002c3b90 adrp x0, 0x1002ac000 / add x0, x0, #0xb1c   ; x0 = 0x1002acb1c = 元数据访问器(BookTextSearchView)
1002c3b98 adrp x1, 0x1002a1000 / add x1, x1, #0x1b0   ; x1 = 0x1002a11b0 = 元数据访问器(PendingTXTEdit)
1002c3ba0 adrp x2, 0x1002b1000 / add x2, x2, #0xbb0   ; x2 = 0x1002b1bb0（闭包体）
1002c3ba8 b    0x1002c0354
```

`0x1002c0354`（size 0x78）按两枚元数据**现场算闭包上下文布局**（x20 = 上下文基址，由调用方/ SwiftUI 传入）：

```text
1002c0378 blr x8                      ; 调 x0 = 元数据访问器(BookTextSearchView) → 元数据
1002c0380 ldrb w9, [x8, #0x50]        ; VWT+0x50 = Flags（对齐掩码）
1002c0384 add  x10, x9, #0x10
1002c0388 bic  x21, x10, x9           ; x21 = alignUp(0x10, align(BookTextSearchView)) = 捕获字段0偏移
1002c038c ldr  x22, [x8, #0x40]       ; x22 = VWT+0x40 = Size(BookTextSearchView)
1002c0394 blr x19                     ; 调 元数据访问器(PendingTXTEdit)
1002c039c ldrb w8, [x8, #0x50]        ; align 掩码(T)
1002c03a0 add  x9, x22, x8
1002c03a4 add  x9, x21, x9
1002c03a8 bic  x8, x9, x8             ; x8 = alignUp(0x10+Size(Host), align(T)) = 捕获字段1偏移
1002c03ac add  x0, x20, x21           ; x0 = &ctx.BookTextSearchView
1002c03b0 add  x1, x20, x8            ; x1 = &ctx.PendingTXTEdit
1002c03b4 ldr  x2, [sp, #0x8]         ; x2 = 0x1002b1bb0
1002c03c8 br   x2
```

⇒ **闭包上下文的两个捕获字段 = { `BookTextSearchView`, `PendingTXTEdit` }**；`0x1002b1bb0` 的入参即 `x0 = &ctx.BookTextSearchView`、`x1 = &ctx.PendingTXTEdit`、`x20 = ctx`。

### 2-3 函数体逐段（`r324_f_1bb0.txt`，72 条）

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `1002b1bc8` | `mov x21, x1` / `mov x19, x0` | x21 = 捕获的 `PendingTXTEdit` 值指针；x19 = self（`BookTextSearchView` 值指针） |
| `1002b1bd0..bdc` | `adrp x22, 0x100b77000 / add x22, #0xe10`、`adrp x23, 0x10098c000 / add x23, #0xcc0` | 泛型缓存槽 `0x100b77e10` + mangled 名记录 `0x10098ccc0` |
| `1002b1be8` | `bl 0x1000260c8` | `swift_getTypeByMangledNameInContext2` 折叠体（取 `0x10098ccc0` 的类型元数据） |
| — | `r324_mname.py 10098ccc0` → `<DESC(PendingTXTEdit)>Sg` | **类型 = `PendingTXTEdit?`** |
| `1002b1bf0..c14` | `ldr x8,[x8,#0x40]`（VWT+0x40=Size）+ `___chkstk_darwin` | x24 = 栈上 VLA，宽 `Size(PendingTXTEdit?)` |
| `1002b1c18..c30` | 同上再来一次 | x25 = 第二块同宽 VLA |
| `1002b1c38` | `bl 0x1002a11b0` | 元数据访问器 → 描述符 `0x1009da38c` = **`PendingTXTEdit`**（struct，flags `0x10051`，NumFields 6，FOVOffset 2） |
| `1002b1c40..c54` | `ldur x8,[x0,#-8]; ldr x8,[x8,#0x38]` 然后 `mov x0,x25 / mov w1,#1 / mov w2,#1 / blr x8` | VWT+0x38 = `StoreEnumTagSinglePayload(value=x25, whichCase=1, numEmptyCases=1, md)` → 在 x25 上写「1 个空 case」的标签（即空 case/`.none`） |
| `1002b1c5c..c60` | `mov x0,#0; bl 0x1002acb1c; ldrsw x20,[x0,#0x64]` | 元数据访问器(BookTextSearchView) → `x20 = md+0x64` = 字段槽 `#(0x64-0x10)/4 = #21`，按补证 27 §5-2(c) 字段全表 = **`_pendingEdit`** |
| `1002b1c68..c74` | `mov x0,x25 / mov x1,x24 / mov x2,x22 / mov x3,x23 / bl 0x100029c5c` | 0x100029c5c 是 `VWT+0x10` 折叠体（`ldr x8,[x8,#0x10]`）：`InitializeWithCopy(dest=x24, src=x25, md=PendingTXTEdit?)` |
| `1002b1c78..c88` | `0x100b77e18` + `0x100987010` → `bl 0x1000260c8` | `r324_mname.py 100987010` → `<State>y<DESC(PendingTXTEdit)>SgG` = **`SwiftUI.State<PendingTXTEdit?>`** |
| `1002b1c90..c98` | `add x20, x19, x20` / `mov x0, x24` / `mov x1, x0` / `bl 0x1009740f0` | `State.wrappedValue.setter`（`$s7SwiftUI5StateV12wrappedValuexvs`）：x20 = `&self._pendingEdit`、x0 = 新值缓冲、x1 = 元数据 —— 与补证 26 §三 的 ABI 约定一致 |
| `1002b1c9c..ca8` | `mov x0,x25 / mov x1,x22 / mov x2,x23 / bl 0x100029a38` | 0x100029a38 是 `VWT+0x08` 折叠体：`Destroy(x25, md=PendingTXTEdit?)`（释放临时缓冲） |
| `1002b1cac..cb4` | `mov x0, x21` / `mov x20, x19` / `bl 0x1002b1cd4` | 转调：**x0 = 捕获的 `PendingTXTEdit` 值指针、x20 = self（`BookTextSearchView`）** |
| `1002b1cb8..ccc` | `sub sp, x29, #0x40` + 恢复寄存器 + （`ret`，full.asm 漏行） | 收尾（`0x1002b1cd4` 的返回原样返回） |

**注**：`0x1002b1bb0` 里 `x1`（捕获的 `PendingTXTEdit` 值）只被当指针转交，从不解引用；值的读取发生在 `0x1002b1cd4` 内。

## 三、闭合：`0x1002b1cd4` = 「应用一条待处理编辑」流程（守卫 → 取 `_workingBook` → UUID 比对 → 取消搜索任务 → 退出搜索态 → 起新 Task）

### 3-1 结论（业务语义）

`0x1002b1cd4(x0 = &PendingTXTEdit, x20 = &BookTextSearchView)`，**唯一调用者是 `0x1002b1bb0` 的末句**（§一表）。它按下列顺序做：

1. **守卫**：`if self._isApplyingEdit.wrappedValue { return }`（字段槽 #23，`State<Bool>`）—— 重入保护；
2. 取 `self._workingBook.wrappedValue`（字段槽 #13，`State<Book?>`）并做「1 个空 case」的 enum-tag 检查，得到 `effectiveBook = _workingBook ?? self.book`（两句 `InitializeWithXxx` 就是 `??` 的两支：`tag==1` ⇒ 从 `&self.book` 拷、否则 ⇒ 搬 `_workingBook` 的值）；
3. **陈旧编辑守卫 A**：`effectiveBook.id`（`Book` 字段 #0 = `id : UUID`）与入参 `PendingTXTEdit.book.id` 做 `Foundation.UUID.==`（`0x1009727f4`）；不等直接 `return`；
4. **陈旧编辑守卫 B**：再算一次 `effectiveBook`，比 `effectiveBook.contentVersion`（`Book` 字段 #22，槽 `md+0x68`）与 `arg.book.contentVersion`；不等 `return`；
5. `self._isApplyingEdit.wrappedValue = true`（`sturb w8=1` → `bl 0x1009740f0` setter）；
6. `self._searchTask`（字段槽 #17，`md+0x54`；`ldr q0,[x21,x8]` 一次搬 16B = `State<Task<Void, Never>?>`）/ 取 `State<Task<Void, Never>?>.wrappedValue`，非空则 `Task.cancel()`（`$sScT6cancelyyF`）+ `swift_release`；
7. `self._isSearching.wrappedValue = false`（字段槽 #15，`ldrsw x8,[x19,#0x4c]`，`sturb wzr` → setter）；
8. 读 `self.currentReadingOffset`（字段槽 #3，`ldrsw x8,[x19,#0x1c]`；`State<Int>` 两段：`ldr x9,[x8]` 8B + `ldrb w8,[x8,#0x8]` 1B）留作异步任务的捕获值；
9. 在 VLA#3（`Optional<ScP>`）上 `StoreEnumTagSinglePayload(空 case)`（`0x10097508c` 取 Optional 元数据 + `VWT+0x38`），即**执行器偏好 = nil**；
10. 把 self 与入参 `PendingTXTEdit` 各 `InitializeWithTake` 进 VLA#2 / VLA#1（供异步体捕获）；
11. 新建 `MainActor` 相关元数据（`$sScMMa` / `$sScM6sharedScMvgZ` = `MainActor.shared`）、构造泛型元数据（`0x100026200`），分配闭包上下文（`swift_allocObject`，metadata `0x100b2b398`），写入 `{MainActor.shared, 元数据}` 与 `{currentReadingOffset(8B+1B)}` 捕获；
12. `bl 0x1000c8334`（= 补证 26 §七 已定稿的 **async task 启动器**）：`x0 = 0`、`x1 = 0`、`x2 = x19`（VLA#3 = `Optional<ScP>` 的空 case）、`x3 = 0x100987ca8`（async 函数记录）、`x4 = x23`（新上下文）⇒ 起一个 `Task`；
13. `swift_release` → 尾声。

⇒ 业务读法：**这是一次「确认应用编辑」的入口：只有在没有正在应用中的编辑、且 `_workingBook` / 预览任务与入参 `PendingTXTEdit` 的 book 对得上时才继续；进入时置 `_isApplyingEdit=true`、取消现有 `_searchTask`、退出 `_isSearching`，然后起一个 MainActor 上的异步任务去真正落盘**（异步体不在本函数内）。

### 3-2 逐段（`r324_f_1cd4.txt`，383 条）

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `1002b1cf4` | `mov x22, x20` | **x20 = swiftself = `&self`（`BookTextSearchView` 值指针）**，落到 x22 贯穿全函数 |
| `1002b1cf8` | `stur x0, [x29, #-0x88]` | 入参 x0（`&PendingTXTEdit`）存栈 |
| `1002b1d00..d38` | `bl 0x1002a11b0` → `ldr x12,[x8,#0x40]` → chkstk | VLA#1 = `PendingTXTEdit`（size 存 `[x29-0xb0]`，基址 `[x29-0xa8]`） |
| `1002b1d40..d7c` | `bl 0x1002acb1c` → chkstk | VLA#2 = `BookTextSearchView`（size `[x29-0xd0]`，基址 `[x29-0xc0]`） |
| `1002b1d80..dbc` | `0x100b6e2f0` + `0x10097b470` → chkstk | VLA#3，类型 = `r324_mname.py 10097b470` → `ScPSg` = **`Swift.Optional<ScP>`** |
| `1002b1dc0..df4` | `bl 0x100972824`（`$s10Foundation4UUIDVMa`）→ chkstk | VLA#4 = `Foundation.UUID`（基址 x24，VWT x27） |
| `1002b1df8..e54` | `0x100b6e650` + `0x10097e4f0` → chkstk ×2 | VLA#5（基址 `[x29-0xa0]`）与 VLA#6（基址 x28），类型 = `r324_mname 10097e4f0` → `<DESC(Book)>Sg` = **`Book?`** |
| `1002b1e58..ea8` | `bl 0x1001bf3b0` → chkstk ×2 | VLA#7（x23）与 VLA#8（x26），类型 = 描述符 `0x1009d8f2c` = **`Book`**（struct） |
| `1002b1eac` | `stur x20, [x29, #-0x80]` | md(BookTextSearchView) 存栈（后面反复用） |
| `1002b1eb0..ecc` | `ldrsw x8,[x20,#0x6c]; add x8,x22,x8; ldrb w9,[x8]; ldr x8,[x8,#0x8]` | 字段槽 `#(0x6c-0x10)/4 = #23` = **`_isApplyingEdit`**；按 `State<T> = {_value@0, _location@alignUp(size,8)}` 读 1B + 8B（`State<Bool>` 16B，此处只搬 9 个语义字节） |
| `1002b1ed0..ee0` | `0x100b710f0` + `0x10097be70` → `bl 0x1000260c8` | `r324_mname 10097be70` → `<State>ySbG` = **`State<Bool>`** |
| `1002b1ee4..ef0` | `sub x8,x29,#0x78`（结果缓冲）/ `sub x20,x29,#0x70`（&State）/ `bl 0x1009740e4` | `State.wrappedValue.getter`（`$s7SwiftUI5StateV12wrappedValuexvg`）→ 结果写 `[x29-0x78]` |
| `1002b1ef4..ef8` | `ldurb w8,[x29,#-0x78]; tbnz w8, #0x0, 0x1002b22b4` | **守卫：`_isApplyingEdit == true` ⇒ 直接 `return`**（`0x1002b22b4` 是尾声） |
| `1002b1efc..f04` | `ldur x8,[x29,#-0x80]; ldrsw x20,[x8,#0x44]` | 字段槽 `#(0x44-0x10)/4 = #13` = **`_workingBook`** |
| `1002b1f04..f1c` | `0x100b7cac0` + `0x10097ed10` → md；`stp x0, x20, [x29,#-0x100]`；`add x20,x22,x20` | md = `State<Book?>`（`r324_mname 10097ed10` = `<State>y<DESC(Book)>SgG`）；x20 = `&self._workingBook` |
| `1002b1f20..f24` | `mov x8, x28; bl 0x1009740e4` | 取 `_workingBook.wrappedValue` → `Book?` 落 x28（VLA#6） |
| `1002b1f28..f38` | `ldr x25,[x25,#0x30]`（VWT+0x30）+ `mov x0,x28 / mov w1,#1 / mov x2,x19 / blr x25` | **`GetEnumTagSinglePayload(Book? 值, numEmptyCases=1, md)`** → w0 = tag |
| `1002b1f3c..f4c` | `cmp w0,#1` / `stur x22,[x29,#-0x98]` / `adrp x2, 0x1001bf000+0x3b0`（= 0x1001bf3b0）/ `b.ne 0x1002b1f90` | 分两支：`tag == 1` ⇒ 走 `0x1002b1f50`；否则 `0x1002b1f90` |
| `1002b1f50..f58` | `mov x0,x22; mov x1,x26; bl 0x100029670` | 0x100029670 = `VWT+0x10` 折叠体 → `InitializeWithCopy(dest=x26, src=self, md=Book)`。**源写的是 self（没有加偏移）= `&self.book`（`BookTextSearchView` 字段 #0，偏移 0）** ⇒ `??` 的「无 workingBook」支 |
| `1002b1f90..f98` | `mov x0,x28; mov x1,x26; bl 0x10002962c` | 0x10002962c = `VWT+0x20` 折叠体 → `InitializeWithTake(dest=x26, src=x28, md=Book)`（搬 `_workingBook` 的值）⇒ `??` 的「有 workingBook」支 |
| `1002b1f9c..fac` | `ldr x8,[x27,#0x10]`（VWT(UUID)+0x10）+ `mov x0,x24 / mov x1,x26 / mov x2,x21 / blr x8` | `InitializeWithCopy(dest=x24(UUID 缓冲), src=x26(Book), md=UUID)` → **取 `Book` 头 16 字节 = `Book.id`**（`Book` 字段 #0 = `id : UUID`） |
| `1002b1fb0..fbc` | `mov x0,x26; mov x1,0x1001bf3b0; bl 0x1000295f0` | 0x1000295f0 = `VWT+0x08` 折叠体 → `Destroy(x26, md=Book)` |
| `1002b1fc0..fc8` | `ldp x8,x9,[x29,#-0x90]; ldrsw x8,[x8,#0x14]; add x26,x9,x8` | x8 = md(`PendingTXTEdit`)、x9 = 入参 x0 ⇒ 字段槽 `#(0x14-0x10)/4 = #1` = **`book : Book`**（FD `0x100aa72bc`，`r320_typeref.py 1009da38c` 输出 `[1] book DESC(Book kind=17)`）；x26 = `&arg.book`；因 `Book` 字段 #0 `id` 偏移 0，`&arg.book` 即 `&arg.book.id` |
| `1002b1fcc..fd4` | `bl 0x1009727f4`（`$s10Foundation4UUIDV2eeoiySbAC_ACtFZ`） | **`Foundation.UUID.==`**：x0 = `effectiveBook.id` 副本、x1 = `&arg.book`（头部 16B = `arg.book.id`）⇒ 比较「当前书的 id」与「待应用编辑的目标书 id」 |
| `1002b1fdc..fe8` | `ldr x8,[x27,#0x8]`（VWT+0x08 = Destroy）+ `blr x8` | 销毁 UUID 临时值 |
| `1002b1fec..ff0` | `ldur x21,[x29,#-0x98]; tbz w20,#0x0, 0x1002b22b4` | **比对不等 ⇒ `return`** |
| `1002b1ff4..ffc` | `ldp x0,x8,[x29,#-0x100]; add x20,x21,x8` | x20 = `&self._workingBook`（md 与偏移来自前面 `stp`）；`ldur x22,[x29,#-0xa0]` = VLA#5 基址 |
| `1002b2000..2014` | `mov x8,x22; bl 0x1009740e4` + 又一次 `blr x25`（VWT+0x30） | 再取一次 `_workingBook.wrappedValue` → `Book?` 落 VLA#5，并再判一次 tag |
| `1002b2020..2090` | 同样两支 `InitializeWithCopy(self→x23)` / `InitializeWithTake(x22→x23)`、`Destroy(x23)` | 第二轮 `effectiveBook`（落在 VLA#7，x23） |
| `1002b207c..20a4` | `ldrsw x8,[x19,#0x68]; ldr x20,[x23,x8]; …; ldrsw x8,[x19,#0x68]; ldr x8,[x26,x8]; cmp x20,x8; b.ne 0x1002b22b4` | **x19 = md(`Book`)**（0x1001bf3b0），故槽 `md+0x68` = 字段 `#(0x68-0x10)/4 = #22` = **`contentVersion : Int`**（`r320_typeref 1009d8f2c` 输出 `[22] contentVersion Si`）；比 `effectiveBook.contentVersion` 与 `arg.book.contentVersion`，不等 ⇒ `return` |
| `1002b20a8..20cc` | `ldur w8,[x29,#-0xec]; sturb w8,[x29,#-0x70]` … `mov w8,#1; sturb w8,[x29,#-0x78]` → `bl 0x1009740f0` | 把先前读到的 `State<Bool>` 拷到 `[x29-0x70]`，把新值 **1** 写 `[x29-0x78]`，调 `State.wrappedValue.setter` ⇒ **`self._isApplyingEdit.wrappedValue = true`** |
| `1002b20d0..20dc` | `ldrsw x8,[x8,#0x54]; ldr q0,[x21,x8]; stur q0,[x29,#-0x70]` | 字段槽 `#(0x54-0x10)/4 = #17` = **`_searchTask`**；`ldr q0` 一次搬 16B = `State<Task<Void, Never>?>` 整体 |
| `1002b20e0..20f0` | `0x100b6ec50` + `0x10097be80` → `bl 0x1000260c8` | `r324_mname 10097be80` → `<State>yScTyyt<Never>GSgG` = **`State<Task<Void, Never>?>`** |
| `1002b20f4..20f8` | `sub x8,x29,#0x78; bl 0x1009740e4` | 取 `_searchTask.wrappedValue` → x19 |
| `1002b2100..212c` | `cbz x19, 0x1002b2130`；否则 `bl 0x1009750bc`（`$sScT6cancelyyF` = `Task.cancel()`）+ `swift_release` | **非空则取消正在跑的搜索任务** |
| `1002b2130..2158` | `ldrsw x8,[x19,#0x4c]; … ldrb w9,[x8]; ldr x8,[x8,#0x8]; sturb wzr,[x29,#-0x78]; bl 0x1009740f0` | 字段槽 `#(0x4c-0x10)/4 = #15` = **`_isSearching`**；新值 **0** ⇒ **`self._isSearching.wrappedValue = false`** |
| `1002b215c..2170` | `ldrsw x8,[x19,#0x1c]; add x8,x21,x8; ldr x9,[x8]; ldrb w8,[x8,#0x8]` | 字段槽 `#(0x1c-0x10)/4 = #3` = **`currentReadingOffset`**（`State<Int>` 两段：8B + 1B） |
| `1002b2174..2198` | `bl 0x10097508c` + `ldur x8,[x0,#-8]; ldr x8,[x8,#0x38]` + `mov x0,x19; w1=1; w2=1; blr x8` | 又一次 `StoreEnumTagSinglePayload(空 case)`，缓冲 = VLA#3（`Optional<ScP>`） |
| `1002b219c..21cc` | `bl 0x100029670` ×2（0x1002acb1c / 0x1002a11b0） | 把 self 拷进 VLA#2、把入参 `PendingTXTEdit` 拷进 VLA#1 |
| `1002b21d0..2200` | `bl 0x10097505c`（`$sScMMa` = MainActor 元数据）+ `bl 0x100975050`（`$sScM6sharedScMvgZ` = `MainActor.shared`）+ `bl 0x100026200` | 泛型元数据实例化（`x2 = 0x100b1dfe0 _$sScMScAsMc`） |
| `1002b2208..2254` | 用 VWT+0x50（对齐掩码）/VWT+0x40（Size）算两段偏移；`swift_allocObject(0x100b2b398, x28+9, mask)` | 分配闭包上下文 x23，`stp x20,x22,[x0,#0x10]` 写入 `{MainActor.shared, 泛型元数据}` |
| `1002b225c..2280` | `bl 0x10002962c` ×2 | `InitializeWithTake` 把 self、入参写入上下文的两个捕获槽 |
| `1002b2280..2290` | `add x8,x23,x28; str x9,[x8]; strb w9,[x8,#0x8]` | 把 `currentReadingOffset` 的 8B+1B 写进上下文第三槽 |
| `1002b2294..22b0` | `adrp x3, 0x100987000 + 0xca8`；`mov x0,#0; mov x1,#0; mov x2,x19; mov x4,x23; bl 0x1000c8334` + `swift_release` | **`0x1000c8334` = 补证 26 §七 定稿的 async task 启动器**：x0/x1 = 0（flags/priority 走零值路径）、x2 = `TaskPriority?` 缓冲（此处 x19 = 上一处 VLA 缓冲）、x3 = async 函数指针记录 `0x100987ca8`、x4 = 闭包上下文 x23 ⇒ **起一个 `Task`** |
| `1002b22b4..22cc` | `sub sp,x29,#0x50` + 恢复 + （`ret`） | 尾声 |

**关于 `??` 两支的判定**：`tag == 1`（1 个空 case = nil）支的 `InitializeWithCopy(dest=x26, src=self, md=Book)` 源写的是 **self 而不加偏移**——这不可能是「拷整个 `BookTextSearchView`」（VLA#8 只有 `Size(Book)` 宽）。唯一自洽解：`BookTextSearchView` 的字段 #0 就是 `book : Book` 且**偏移为 0**，于是 `&self.book == self`，编译器折叠掉了加偏移那一步（同型证据：第二轮 `ldrsw x8,[x19,#0x68]` 也是只加了 `arg`(PendingTXTEdit) 的字段 #1 偏移就当作 `&arg.book.id` 用）。⇒ 两支即 `self._workingBook ?? self.book`（**推断**，依据是这一条偏移折叠 + `State<Book?>` 的 tag 检查，标注见 §七-2）。

## 四、闭合：`0x10020dd28` = `swift_task_create` 包装（把「TXT 全文搜索」起成一个 `Task<[BookTextSearchResult], Never>`，带执行器偏好 + 非小串 utf8 直传）

### 4-1 结论（业务语义）

`0x10020dd28(x0:x1 = String, x2 = &Optional<ScP>, x3 = 捕获值, x4 = 对象)` 是**唯一一个 async 任务工厂**，包里做三件事：

1. 若 String 不是小串（`x1 != 0`）：调 `String.utf8CString` 拿 `ContiguousArray<Int8>`，取其 `baseAddress`（buffer + 0x20）放进 options 记录；
2. 若 `x4` 的 `+0x10` 槽非空：拿它的对象类型走 `Swift.Actor.unownedExecutor` 取执行器，放进同一个 options 记录（**执行器偏好**）；
3. `swift_task_create(flags = 0x1000 | ScP.rawValue, options, resultType = Array<BookTextSearchResult>, asyncFnRec = 0x100984f18 或 0x100984f28, initialContext = 新分配 0x20B 闭包上下文 {x3, x4})`，返回 `Task`。

⇒ 业务读法：**「把一段搜索（结果类型 `[BookTextSearchResult]`）连同一个捕获的上下文丢到指定执行器上异步跑」**，返回 `Task<[BookTextSearchResult], Never>`。

### 4-2 实参表（由唯一调用点 `0x1002b8aa0` 回填）

```text
1002b8a88  adrp x3, 0x100987000 / add x3, x3, #0xc50   ; x3 = async 函数记录 0x100987c50（补证 26 §七 同型）
1002b8a90  mov x0, #0x0            ; x0 = 0 ┐
1002b8a94  mov x1, #0x0            ; x1 = 0 ┘⇒ String = 空串（两字皆 0 的 small string）
1002b8a98  mov x2, x25             ; x2 = &Optional<ScP>
1002b8a9c  mov x4, x19             ; x4 = 0x1002b8a4c 处 swift_allocObject(0x100b2b320) 的 0x20B 闭包上下文
1002b8aa0  bl 0x10020dd28
1002b8aa4  mov x19, x0 / str x0, [x22, #0xb0]   ; Task 存进 async 帧偏移 0xb0
```

### 4-3 逐段（`r324_f_0dd28.txt`，155 条）

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `10020dd44..dd54` | `mov x19,x4 / x22,x3 / x21,x2 / x23,x1 / x24,x0` | 五参落位：x24:x23 = String，x21 = `&Optional<ScP>`，x22 / x19 = 两个捕获值 |
| `10020dd58..dd70` | `0x100b6e2f0` + `0x10097b470` → `bl 0x1000260c8` | `r324_mname 10097b470` → `ScPSg` = **`Swift.Optional<ScP>`** |
| `10020dd74..dd98` | VWT+0x40（Size）+ `___chkstk_darwin` | x20 = VLA（宽 `Size(Optional<ScP>)`） |
| `10020dd9c..ddac` | `mov x0,x21 / mov x1,x20 / mov x2,x25 / mov x3,x26 / bl 0x100029c5c` | `InitializeWithCopy(dest=x20, src=x2, md=Optional<ScP>)` |
| `10020ddb0..ddd4` | `bl 0x10097508c`（Optional 元数据访问器，未命名桩）+ `ldr x8,[x26,#0x30]`（VWT+0x30）+ `mov x0,x20 / mov w1,#1 / mov x2,x21 / blr x8` | `GetEnumTagSinglePayload(值, numEmptyCases=1, md)` → x25 = tag |
| `10020ddd8..de04` | `swift_retain(x19)`；`cmp w25,#1`；`b.ne 0x10020de08`；`Destroy(x20)`；`mov w21,#0x1000` | **`tag == 1`（空 case）⇒ flags 只留 0x1000，不读 rawValue** |
| `10020de08..de24` | `bl 0x100975080`（`$sScP8rawValues5UInt8Vvg` = `ScP.rawValues`，UInt8）+ `Destroy(x20, md)` + `mov w21,#0x1000` + `bfxil x21, x25, #0, #8` | **非空 ⇒ `flags = 0x1000 \| ScP.rawValues`**（低 8 位塞原始值） |
| `10020de28..de3c` | `ldp x26,x25,[x19,#0x10]` + `swift_unknownObjectRetain(x26)` + `swift_release(x19)` + `cbz x26, 0x10020df0c` | 从 x19 的 `+0x10/+0x18` 取 `{对象, 附加字}`；x26 为空则跳去「无执行器」路径 |
| `10020de40..de60` | `swift_getObjectType(x26)` → `mov x1,x25` → `bl 0x100975008`（`$sScA15unownedExecutorScevgTj` = **`Swift.Actor.unownedExecutor` 取器 thunk**）→ `mov x20,x0 / mov x25,x1` → `swift_unknownObjectRelease(x26)` | **取执行器的 unowned executor（2 字，x20:x25）** |
| `10020de64..de78` | `cbz x23, 0x10020df18`；否则 `bl 0x100974b34`（`$sSS11utf8CStrings15ContiguousArrayVys4Int8VGvg` = `String.utf8CString`）+ `add x26, x0, #0x20` | **非小串分支**：取 `utf8CString` 的 `ContiguousArray` 缓冲，`+0x20` = `baseAddress` |
| `10020de7c..de94` | `swift_allocObject(0x100b29098, 0x20, 0x7)` + `stp x22,x19,[x0,#0x10]` | 新闭包上下文：`{x22(捕获值1) @+0x10, x19(对象) @+0x18}` |
| `10020de98..deb4` | `swift_retain(x19)`；`0x100b76060` + `0x100984f20` → `bl 0x1000260c8` | `r324_mname 100984f20` → `Say<DESC(BookTextSearchResult)>G` = **`Array<BookTextSearchResult>`**（任务结果类型元数据） |
| `10020deb8..ded4` | `orr x8,x25,x20; cbz x8, 0x10020decc`；`stp xzr,xzr,[x29,#-0x80]`；`stp x20,x25,[x29,#-0x70]`；`mov w9,#7`；`stp x9,x8,[x29,#-0x98]`；`stur x26,[x29,#-0x88]` | 组装 options 记录（3 字：`7`、执行器指针（或 0）、utf8 `baseAddress`） |
| `10020ded8..deec` | `adrp x3, 0x100984000 + 0xf28`；`x1 = x29-0x98`；`x0 = x21(flags)`；`x4 = x24(上下文)`；`bl 0x1009770cc` | **`swift_task_create(flags, options, resultType, asyncFnRec=0x100984f28, initialContext)`** |
| `10020def0..df08` | `swift_release(x19)`、`swift_release(x23)`（utf8 缓冲）、`mov x0,x20` | 释放临时物，返回 `Task` |
| `10020df0c..df14` | `mov x20,#0 / mov x25,#0`；`cbnz x23, 0x10020de68` | 无对象 ⇒ 执行器两字置 0，仍走「非小串」分支 |
| `10020df18..df78` | **小串分支**：`swift_allocObject(0x100b29070, 0x20, 0x7)` + `stp x22,x19,[x0,#0x10]` + `0x100b76060`/`0x100984f20` + options（有执行器则建 `[x29-0x60]`，否则 `x1 = 0`）+ `adrp x3, 0x100984000 + 0xf18` + `bl 0x1009770cc` | 同一件事的「无 utf8 直传」版本，用 **async 函数记录 `0x100984f18`** |
| `10020df7c..df90` | 尾声（`ret`） | 返回 `Task`（x0 由 `swift_task_create` 给出） |

**两条 async 记录的目标**（`r324_sym.py 100984f18 100984f28`）：两条 rel32 都指向 **`0x10024d0d0`** —— 同一个 async 函数（两条记录只是「有/无 utf8 + 执行器」的等价入口）。

**`ScP` 是什么**：本轮只拿到两条硬事实 ——（a）mangled 类型串 `ScPSg`（`ScP` 在 Swift 标准库模块里，`Sg` = Optional）；（b）本函数调 `$sScP8rawValues5UInt8Vvg`（`ScP.rawValues`，`UInt8`），并把它塞进 `swift_task_create` 的 flags 低 8 位。它与补证 26 §七 记的「x2 = `TaskPriority?`」是同一个实参位（`0x1000c8334` 的 x2），但本轮没拿到 `ScP` 的源码名 ⇒ 见 §七-5，**不把 `ScP` 写成 `TaskPriority`**。

## 五、闭合（314 遗留）：`TextBlock` 字段 #6 `type` = `txt_reader.BlockType`（enum，两个空 case）

`TextBlock` 描述符 `0x1009d8ecc`（kind 17 Struct，FD `0x100aa5114`，recSize 12，NumFields 9）字段 #6 的 typeref 是 **direct 符号引用**，`r320_typeref.py 1009d8ecc` 输出 `DIRECT@0x1009d90fc`，`r172_symref.desc_name(0x1009d90fc)` = **`BlockType`**（flags `0x52`，kind 18 = **Enum**，父模块 `txt_reader`）。

```text
desc 0x1009d90fc  flags=0x00000052 (kind 18 = Enum, IsUnique=1)
  +0x14 = 0   (NumPayloadCasesAndPayloadSizeOffset: 0 个载荷 case)
  +0x18 = 2   (NumEmptyCases: 2 个空 case)
  FD    0x100aa5474  recSize=12  NumFields=2
    [0] flags=0  trel=0  name='chapter'     （无载荷）
    [1] flags=0  trel=0  name='autoBlock'   （无载荷）
  FD mangled typename @0x100a14584 = 单条 01 符号引用 → 0x1009d90fc（自指上下文）
```

⇒ `TextBlock.type : BlockType`，`BlockType` 是**无载荷的二值枚举 { `chapter`, `autoBlock` }**（`trel = 0` + `NumEmptyCases = 2` 两条互证：两个 case 都不带载荷）。
⇒ 对分页实现的直接用处：`BlockType.chapter` = 章节边界块、`BlockType.autoBlock` = 自动分块（分页器自造的块）；旧报告里「`TextBlock.type` 待解」可以按源码名写死。

（同一批顺带确认：`0x1009d9118` = `BookFormat`，kind 18 Enum，`NumEmptyCases = 7`，FD `0x100aa5410` 的 7 条记录 = `txt / pdf / epub / markdown / mobi / azw / azw3`，全部无载荷 —— 与 `BookFormat` 语义吻合，同时反向验证了「kind 18 = Enum，`+0x18` = NumEmptyCases」「`+0x14` + FD.NumFields 对应 = Struct」这套字段解码规则。）

### 5-2 同批产出：本轮为定 `0x1002b1cd4` 语义而读出的两张字段表（`r320_typeref.py`，可复算）

```text
PendingTXTEdit   desc 0x1009da38c  flags 0x10051(kind 17 Struct)  FD 0x100aa72bc  nf=6  FOVOffset=2
  #0 id          Foundation.UUID
  #1 book        Book（struct，desc 0x1009d8f2c）
  #2 query       String
  #3 replacement String
  #4 result      BookTextSearchResult?
  #5 matchCount  Int

Book             desc 0x1009d8f2c  flags 0x10051(kind 17 Struct)  FD 0x100aa4f58  nf=27 FOVOffset=2
  #0 id                  Foundation.UUID      #1 title               String
  #2 author              String               #3 intro               String
  #4 progress            Double               #5 fileSizeMB          Double
  #6 importedAt          Date                 #7 lastReadAt          Date
  #8 openCount           Int                  #9 totalMinutes        Int
  #10 longestSession     Int                  #11 isFinished         Bool
  #12 finishedAt         Date?                #13 totalReadingSeconds  Int?
  #14 legacyReadingSeconds Int?               #15 rating              Int
  #16 review             String               #17 accentHex           UInt32
  #18 accent             SwiftUI.Color        #19 format              BookFormat(enum)
  #20 contentPath        String?              #21 originalContentPath String?
  #22 contentVersion     Int  ★              #23 fileSignature      String?
  #24 textEncodingRawValue UInt?              #25 readingOffset      UInt64?
  #26 deletedAt          Date?
```

⇒ 本轮两个守卫用到的 `Book` 字段：`#0 id`（UUID.==）与 `#22 contentVersion`（Int 相等）。`#22 contentVersion` 是「内容版本」，与补证 21/23 里「重新导入/换编码会让 contentVersion 变」的读法一致（本轮只证到「被当作陈旧编辑守卫的比较键」）。

## 六、更正

1. **更正 补证 27 §5-2(b) / §六-6（「`0x1002b1bb0` rel32 引用 0 条 ⇒ 无载体」）**：rel32 扫描确实 0 条，但**「引用面」不止 rel32**。本轮用 `adrp_index.txt` 页基折叠扫出 1 条 `adrp+add` 取址：`0x1002c3ba0 adrp x2, 0x1002b1000` + `0x1002c3ba4 add x2, x2, #0xbb0` → `x2 = 0x1002b1bb0`，该站点在转接体 `0x1002c3b90` 内，经 `0x1002c0354` 的 `br x2` 进入本体（§二-2）。**「源码名无载体」的结论不变**（名字确实不在镜像里），但「0 引用 = 死代码」的读法必须废弃：`0x1002b1bb0` 是活代码。
2. **更正 补证 27 §七-2（未证实 2：三函数「源码名不可恢复」并列为一条）**：本轮把三者分开定性 —— `0x1002b1cd4`（只有 1 个 `bl` 调用点）、`0x10020dd28`（只有 1 个 `bl` 调用点）**无任何取址/表引用**，属"只被直调的方法体"；`0x1002b1bb0` **有取址引用**，是闭包函数指针。前者「名字无载体」成立，后者「名字无载体」也成立，但**成因不同**（前者是 struct 方法不进军表，后者是闭包函数本来就没有名字载体）。

## 七、未证实 / 待验证

1. **`0x1002b1bb0` / `0x1002b1cd4` / `0x10020dd28` 的源码名**：仍为负结果（符号表已 strip；三者的 rel32 引用 0 条）。本轮给出的是**业务语义**，不是名字。要拿名字只剩 Swift 反射/`swift_demangle` 带上下文跑，静态不可得。
2. **两处「struct 元数据 + enum-tag 见证」的异常**（`0x1002b1bb0` 的 `VWT+0x38 StoreEnumTagSinglePayload(md=PendingTXTEdit)`、`0x1002b1cd4` 的 `VWT+0x30 GetEnumTagSinglePayload(md=Book)`）：
   - 事实：`0x1002a11b0` 的描述符 = `0x1009da38c` = `PendingTXTEdit`（struct，kind 17，NumFields 6）；`0x1001bf3b0` 的描述符 = `0x1009d8f2c` = `Book`（struct，kind 17，NumFields 27）；两者只经 `b 0x10002aad8` → `swift_getSingletonMetadata`（`stubmap 0x100976eec`）返回**载荷类型**自己的元数据。而这两份元数据被当成「1 个空 case 的 enum」来用（`w1 = 1`、`w1 = 1 / w2 = 1`）。
   - 常规读法应是 `Optional<PendingTXTEdit>` / `Optional<Book>` 的元数据。**本轮不猜**：要么本镜像的 Swift 版本对「payload 有 spare bits 的 Optional」把 enum-tag 见证挂在载荷类型元数据上，要么这两枚本地访问器还有我没读到的语义。定论要 dyld shared cache 里 `swift_getSingletonMetadata` + IRGen 行为（本机无共享缓存）。
   - **不影响 §二/§三 的业务结论**：这两处只用来判/写「Optional 的空 case」（`w1=1` / `w1=1,w2=1` 是全镜像 988 处同形站点的共识形状，`r324_vwt38.py`），且与 `??` 的整体形状（取 Optional → 判 tag → 两支各搬一遍载荷）自洽。
3. **`0x10024d0d0`（`0x10020dd28` 起出来的 async 函数体）**：本轮只确认「两条 async 记录都指向它」「结果类型 = `Array<BookTextSearchResult>`」，**函数体未逐条读**（它才是真正跑搜索的地方）。
4. **`0x1002b5c40` 相关未闭合小项**：本轮未动（时间全部投在三函数本体 + TextBlock #6），挂账沿用补证 27 §七；`State`/`Binding` 访问器内部仍需 dyld（补证 27 §七-1，不投入）。
5. **`ScP` 的源码名**：`0x10020dd28` 的 flags 低 8 位来自 `ScP.rawValues : UInt8`，类型串 `ScPSg`；与补证 26 §七 的 `TaskPriority?` 同位。候选（未证实，仅列不计入结论）：`Swift.TaskPriority` / 某个执行器种类枚举。要定名需标准库 `.swiftinterface` 或 dyld 共享缓存。
6. **`BookTextSearchView` 字段 #0 `book` 的偏移是否真为 0**：§三 的 `??` 读法依赖这一条（代码里 `&self.book` 折叠成 `self`）。`FOVOffset = 2` ⇒ 字段槽 = `md+0x10+4*i`，但**槽里装的是运行时填的偏移值**（静态镜像里该向量为 0），所以只能靠「代码没加偏移」间接证明，不能直接读到 0。要硬证需在真机/模拟器上 dump 该元数据的字段偏移向量。

## 八、脚本清单（`/tmp/txtr/`，前缀 `r324_`）

| 脚本 / 产物 | 作用 | 本轮关键输出 |
|---|---|---|
| `r324_cstr.py` | 按 VA 读 C 串（初版，__const 段读不到，被 `r324_sym.py` 取代） | — |
| `r324_sym.py <va...>` | 读 Swift typeref 记录（VA 处 4B rel32 → 目标 C 串） | `100984f18/100984f28 → 0x10024d0d0`（async 函数） |
| `r324_mname.py <rec...>` | 读 mangled-name 记录 `{int32 relOff; uint32 len}`，把串内 `0x01/0x02` 符号引用解析成描述符名 | `10098ccc0 → PendingTXTEdit?`；`100987010 → State<PendingTXTEdit?>`；`10097ed10 → State<Book?>`；`10097be70 → State<Bool>`；`10097be80 → State<Task<Void, Never>?>`；`10097e4f0 → Book?`；`10097b470 → ScPSg`；`100984f20 → Array<BookTextSearchResult>` |
| `r324_pairs.py <lo> <hi>` | 列出区间内 `adrp+add` / `adrp+ldr` 合成地址并解析（描述符名 / stub 绑名 / typeref） | 三函数的常量表 |
| `r324_vwt38.py` | 全镜像扫 `VWT+0x38` + `w1=1 / w2=1` 的 4 参 `StoreEnumTagSinglePayload` 形状站点 | **988 处**（形状共识） |
| `r324_f_1bb0.txt` | `0x1002b1bb0..0x1002b1cd4` 全量（72 条） | §二-3 |
| `r324_f_1cd4.txt` | `0x1002b1cd4..0x1002b22d4` 全量（383 条） | §三-2 |
| `r324_f_0dd28.txt` | `0x10020dd28..0x10020df98` 全量（155 条） | §四-3 |
| `r324_xr1.txt` / `.err` | `r323_xref_stubs.py` 对 5 个目标的 bl/b 直调扫描（71 条） | §一 表 |
