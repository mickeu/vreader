# 静页阅读反汇编取证 · TXT 分页 补证29

（第 343 轮，脚本前缀 `r343_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证28.md` §七「未证实」6 条，逐条深挖。二进制 `Payload/txt-reader.app/txt-reader`，vaddr = 0x100000000 + fileoff；函数边界一律取 `r176_fstarts.json`。）

| 补证 28 §七 未证实项 | 本轮结论 |
|---|---|
| 1. 三函数源码名 | **未证实**（判据收紧：三类引用面全 0，结构性不可得） |
| 2. struct 元数据 +1 空 case enum-tag 见证「不一致」 | **闭合**（现象不存在：`VWT+0x30/+0x38` 对非 enum 类型就是 runtime 通用算法，带 `numEmptyCases` 参数） |
| 3. `0x10024d0d0` async 体 | **闭合**（它不是本体，是 4 环 async 转发链的首环，链尾 = `0x100223398`） |
| 4. `ScP` 源码名 | **闭合** = `Swift.TaskPriority` |
| 5. `BookTextSearchView` 字段 #0 `book` 偏移 0 | **闭合**（现场指令 + Swift 布局规则 + 字段表 25 项） |
| 6. `0x1002b5c40` 遗留 | **部分闭合**：`ScPSg`（`Optional<TaskPriority>`）定名闭合；V2 源码名判据收口为「结构性不可得」 |

## 一、闭合

### 1-1 闭合（项 3）：`0x10024d0d0` 是 async 转发链首环，链尾 = `0x100223398`（补证 20 A-1 已定名的「全书子串检索」）

**结论**：`0x10024d0d0`（size 0x70，28 条）**不是搜索本体**，它是编译器为「async 闭包 → 真实 async 函数」生成的 **3 级转发/重抽象体（forwarder thunk）链的第一环**。真实业务体是链尾的 `0x100223398`（size 0x568，345 条），本轮从 AF 记录一路推到它的实参表。整链无一处业务逻辑，只有 `swift_task_alloc` + 子上下文头 `{parent, resumeFn}` 组装 + `br`/`b` 尾调。

**转发链（逐环硬证据）**

| 环 | 入口 / 记录 | 关键指令原文 | 中文解释 |
|---|---|---|---|
| 0 | AF 记录 `0x100984f18` / `0x100984f28` | `rel=-7568968 → 0x10024d0d0`，`aux=32` | `swift_task_create` 的目标（补证 28 §4-3；本轮 `r324_sym.py` 复算） |
| 1 | `0x10024d0d0`（`r343_f_4d0d0.txt`） | `10024d0ec ldp x21, x20, [x20, #0x10]` | 从闭包上下文 x20 取 `0x10020dd28` 的两枚捕获值（`x21 = x3`、`x20 = x4`） |
| | | `10024d0f0 adrp x23,0x100984000` + `10024d0f4 add x23,x23,#0xf10` + `10024d0f8 ldr w0,[x23,#0x4]` | x23 = 下一条 AF 记录 `0x100984f10`；`w0 = aux = 48`（= 子 async 上下文大小） |
| | | `10024d0fc bl 0x1009770c0`（bind `_swift_task_alloc`） | 分配 48 B 子 async 上下文 |
| | | `10024d104 str x0,[x22,#0x10]` / `10024d108..110 adrp x9,0x1000c6000+0x3ac` / `stp x22,x9,[x0]` | 把子上下文挂到父上下文 `+0x10`；子头 = `{parent = x22, resumeFn = 0x1000c63ac}`（`0x1000c63ac: b 0x1000ad294`，是一枚尾跳转发） |
| | | `10024d114 ldrsw x9,[x23]` + `10024d118 add x3,x9,x23` | x3 = `0x100984f10 + rel32` = **`0x100168cc4`**（`r343_scan` 实读 `rel=-8503884`） |
| | | `10024d11c..128 mov x0,x19 / mov x22,x8 / mov x1,x21 / mov x2,x20` + `10024d13c br x3` | 尾调 0x100168cc4：`x0` 原样转发、`x1 = 捕获值1`、`x2 = 捕获值2`、`x22 = 新子上下文` |
| 2 | `0x100168cc4`（23 条，`r343_f_68cc4.txt`） | `100168ce0 ldp w8, w0, [x1]` + `100168ce4 sxtw x8,w8` + `100168ce8 add x1,x8,x1` | **x1 = 一个 AF 记录指针**；`w8 = rel32 → 目标`、`w0 = aux → 分配大小` |
| | | `100168cf0 bl 0x1009770c0` + `100168cfc..d04 adrp x9,0x100168000+0xd24 / stp x22,x9,[x0]` + `100168d08 add x0,x22,#0x10` + `100168d20 br x1` | 再分配子上下文，`resumeFn = 0x100168d24`（自身续体），尾调到记录目标。**此环的 x1 = 环 1 转发的捕获值 1 = `0x100987c50`（AF 记录）**，解出目标 `0x1002c30a8`、`aux = 32`（`r324_sym.py` 实算 `hr=0x100987c50 rel=-7097256 → 0x1002c30a8`） |
| 3 | `0x1002c30a8`（47 条，`r343_f_c30a8.txt`） | `1002c30d0 bl 0x1001bf3b0`（Book 元数据访问器）+ `1002c30d8 ldrb w9,[x8,#0x50]` + `1002c30e4 ldr x8,[x8,#0x40]` | 按 `Book` 的 VWT 算闭包上下文布局：`x27 = alignUp(0x20, align(Book))`；`x9 = align8(x27 + Size(Book)) + 0x10` |
| | | `1002c30fc ldp x21,x23,[x20,#0x10]` / `1002c3104 ldp x24,x25,[x8]`（`x8 = x20+x27`）/ `1002c3108 ldr x26,[x20,x9]` | 6 个捕获槽：`x21,x23`（16 B = 一整个 String）、`x24,x25`（16 B）、`x26`（8 B）、以及 `x20+x27` 处的 `Book` |
| | | `1002c3110 ldr w0,[0x100987c4c]` + `bl 0x1009770c0` | 记录 `0x100987c48` 的 `aux = 64` → 子上下文 |
| | | `1002c3120..3128 adrp x9,0x1000c6000+0x3ac / stp x22,x9,[x0]` / `1002c312c add x3,x20,x27` / `1002c3130..3148` / `1002c3164 b 0x1002b8ff4` | 尾调 `0x1002b8ff4`（记录 `0x100987c48` 的 rel32 目标），`x3 = &ctx.Book`、`x4=x24`、`x5=x25`、`x6=x26` |
| 4 | `0x1002b8ff4`（7 条）+ `0x1002b9014`（15 条，`r343_f_b9014.txt`） | `1002b8ff4..9008`：把 `x0,x3,x4,x5,x6` 存进 `[x22+0x10..0x30]`，`x0 = 0x1002b9014`，`b 0x100977114`（bind `_swift_task_switch`） | 标准 async 入口：存参 → 挂起切回续体 `0x1002b9014` |
| | | `1002b9028 ldp x2,x3,[x22,#0x28]` / `1002b902c ldp x0,x1,[x22,#0x18]` / `1002b9030 ldr x20,[x22,#0x10]` / `1002b9034 mov w4,#0xc8` / `1002b9038 bl 0x100223398` / `1002b903c str x0,[x20]` | **实参表 = `0x100223398(x0 = &ctx.Book, x1 = x4, x2 = x5, x3 = x6, w4 = 200)`**；返回值（`[BookTextSearchResult]`）经 `sret` 写回 `*x20`，随后 `br x0` 返回（`x0` 取自 `[x22,#0x8]` 继续点） |

**中文解释（业务）**：`0x10020dd28` 造出的 `Task` 一路被 3 层编译器转发体送到 `0x100223398`（补证 20 A-1：以 `limit = 200` 在全书中检索，产出 `[BookTextSearchResult]`），中间 3 层不含任何业务判断，唯一的“数据动作”是**按 `Book` 的 VWT 重算闭包上下文布局并逐个搬 6 个捕获槽**（`0x1002c30a8`）。因此「`0x10024d0d0` 才是真正跑搜索的地方」这个挂账**取消**：搜索在 `0x100223398`。

**顺带闭合的两点**
- 本轮把补证 21 §二 的「`0x100223398` 的 arg0..arg3 = `0x1002b8ff4` 的 `(x3,x4,x5,x6)`」和补证 21 §五 U 里「`x1/x2` 被丢弃（未解读）」两件事合并成一条完整实参表：`x0 = &ctx.Book`（**指针**，不是 Book 值拷贝）、`x1 = 捕获槽 x4`、`x2 = 捕获槽 x5`、`x3 = 捕获槽 x6`、`w4 = 200`；入口 `0x1002b8ff4` 的 `x1/x2` 确实不被保存（`1002b8ff4..9008` 只写 `x0,x3,x4,x5,x6`）。
- AF 记录 word1 的语义在本链上被 4 次实证：`w = 分配大小`（`0x100984f10→48`、`0x100984f18/28→32`、`0x100987c50→32`、`0x100987c48→64`，每次都被 `ldr w0,[rec,#4]` 直接喂给 `_swift_task_alloc`）⇒ 该字 = **async 上下文尺寸**（与补证 28 记的 `aux` 一致，语义坐实）。

### 1-2 闭合（项 2）：struct 元数据上取 `VWT+0x30/+0x38` 并非「与 `Optional<T>` 元数据不一致」，那是非 enum 类型的标准见证

**结论**：`PendingTXTEdit` 的 VWT 里 `+0x30` / `+0x38` **本来就有值**，它们指向 `swift_getEnumTagSinglePayloadGeneric` / `swift_storeEnumTagSinglePayloadGeneric` 的编译器 thunk，并且这两个 runtime 通用算法的契约是「**载荷类型元数据 + `numEmptyCases` 参数**」。所以「用 `PendingTXTEdit` 自己的元数据 + `w1 = 1`、`w2 = 1`」不是异常，`Optional<T>` 的 tag 运算**设计上就不取 Optional 的元数据**；补证 28 §七-2 设的「常规读法应是 Optional 元数据」被推翻。

**硬证据 A：`PendingTXTEdit` 的 VWT 与本元数据对象（静态 pattern）**

```text
metadata 对象基址 0x100b77d00（r343_scanptr.py 9da38c / r343_mdpat.py）
  0x100b77cf8: 0020000000b77c80   ; metadata[-8] = VWT 指针 → 0x100b77c80
  0x100b77d00: 0000000000000200   ; Kind = 0x200（MetadataKind::Struct）
  0x100b77d08: 00400000009da38c   ; Description → 0x1009da38c（r172_symref.desc_name = 'PendingTXTEdit'，flags 0x10051 kind 17）
  0x100b77d10..0x100b77d24: 全 0  ; FOV（6 项，FOVOffset=2 → md+0x10），运行时填
VWT 0x100b77c80:
  +0x00 0x10029f2d0  initializeBufferWithCopyOfBuffer
  +0x08 0x10029f7d4  destroy
  +0x10 0x10029fa08  initializeWithCopy
  +0x18 0x10029fedc  assignWithCopy
  +0x20 0x1002a05cc  initializeWithTake
  +0x28 0x1002a09dc  assignWithTake
  +0x30 0x1002a0fe4  getEnumTagSinglePayload      ← 本轮新证
  +0x38 0x1002a10cc  storeEnumTagSinglePayload    ← 本轮新证
  +0x40 0x0 (Size)  +0x48 0x0 (Stride)  +0x50 0x00400000 (Flags)  +0x54 0x0
```

**硬证据 B：`+0x30` / `+0x38` 两个见证的解（`r343_stub.py` 解 GOT bind）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002a0fe4` | `adrp x3, 0x1002a0000` / `1002a0fe8 add x3,x3,#0xff0` / `1002a0fec b 0x100976e5c` | 每类型通用 thunk：x3 = 本类型的「通用访问器」`0x1002a0ff0`，跳到 `0x100976e5c`，其 GOT 槽 `0x100b1daa0` bind = **`_swift_getEnumTagSinglePayloadGeneric`** |
| `1002a10cc` | `adrp x4, 0x1002a1000` / `1002a10d0 add x4,x4,#0xd8` / `1002a10d4 b 0x1009770a8` | x4 = `0x1002a10d8`（同类的 store 侧通用访问器），GOT 槽 `0x100b1dc30` bind = **`_swift_storeEnumTagSinglePayloadGeneric`** |

⇒ 即：非 enum 类型的 VWT 也把这两个槽填满（填的是通用算法入口），因此对 struct 元数据调 `VWT+0x38` 是**合法且常规**的。`w1 = 1`（`numEmptyCases`）与载荷元数据一起构成完整的 `Optional<T>` 布局描述 —— 这就是为什么编译器**必须**把 `numEmptyCases` 显式当实参传（若真按「Optional 元数据自带布局」的读法，这个参数是多余的）。

**硬证据 C：通用访问器 0x1002a0ff0 的内容 = 该类型自己的字段表**

```text
1002a100c mov x0,#0 / 1002a1010 bl 0x100972824       ; Foundation.UUID 元数据访问器
1002a1014 ldur x8,[x0,#-0x8] / 1002a1018 ldr w9,[x8,#0x54] / 1002a101c cmp w9,w19 / 1002a1020 b.ne 0x1002a1034
1002a1024..1030 mov x2,x0 / ldr x3,[x8,#0x30] / mov x0,x20 / b 0x1002a10b8  ; 命中则转交 UUID 自己的 getEnumTag
1002a1038 bl 0x1001bf3b0                              ; Book 元数据访问器（下一个字段）
1002a1064..107c ... ldrsw x8,[x21,#0x18] ... cmp w19,#0x7fffffff ...
1002a10a0 bl 0x1000260c8（0x100b77c78 + 0x10098cd30 → r324_mname = “BookTextSearchResult?”）
```

⇒ 该函数的访问器逐字段列出 `UUID` / `Book` / `BookTextSearchResult?`（正是 `PendingTXTEdit` 的 #0/#1/#4 字段类型，`r320_typeref.py 1009da38c`）——**它就是「按 PendingTXTEdit 的字段逐个尝试安放 tag」的通用算法骨架**，「+0x54 与 `numEmptyCases` 比较」是它对每个字段做的可行性判定。

**互证（同一形状在 enum 载荷上出现，见 §二-1）**：`Optional<TaskPriority>` 的 tag 运算取的是 `$sScPMa`（**TaskPriority 自己的**元数据访问器）产出的元数据，再用其 `VWT+0x30`，`w1 = 1`。载荷是 struct 还是 enum 不影响这一约定 ⇒ 补证 28 §七-2 的「不一致」判据整体作废。

**仍标未证实的残余（不影响上面结论）**：`VWT+0x54` 那个 4 字节字的 ABI 名称（静态 pattern 里是 0，运行时由 `swift_initStructMetadata` 填；推断为 extra-inhabitant / flags 相邻字），以及 `swift_*EnumTagSinglePayloadGeneric` 的函数体（在 libswiftCore，dyld shared cache，本镜像无）——见 §三-2。

### 1-3 闭合（项 4）：`ScP` = `Swift.TaskPriority`

**结论**：`ScP` 是 Swift 标准库类型 **`TaskPriority`**。三条独立依据：

1. **mangling 文法表**：`/tmp/txtr/r321_mangling.rst` 第 712 行 `KNOWN-TYPE-KIND-2 ::= 'P'        // Swift.TaskPriority`（同表 `'M' // Swift.MainActor`、`'A' // Swift.Actor`、`'T' // Swift.Task` —— 与本镜像里已证的 `$sScMMa`（MainActor）、`$sScT…`（Task）完全对上，说明该表对本二进制有效）。`Sc` = 标准库模块 Swift，`ScP` = `Swift.TaskPriority`。
2. **二进制里的同族符号（本轮字符串扫描，`_$sScP…` 共 5 条）**：
   - `$sScPMa`（= 0x10097508c 的 bind，见 §二-1）= `TaskPriority` 元数据访问器
   - `$sScP8rawValues5UInt8Vvg`（= 0x100975080 的 bind）= `TaskPriority.rawValue.getter : Swift.UInt8`
   - `$sScP13userInitiatedScPvgZ` / `$sScP7utilityScPvgZ` = `TaskPriority.userInitiated` / `.utility`（正是 TaskPriority 的公开静态成员）
   - `$sScPMn` = `TaskPriority` 的 nominal type descriptor 符号
3. **位点语义**：`0x10020dd28`（补证 28 §4-3）在 `Optional<ScP>` 上取 tag（`w1 = 1`），非空支读 `ScP.rawValues5UInt8Vvg` 并用 `bfxil x21,x25,#0,#8` 塞进 `w21 = 0x1000` 的低 8 位，作为 `swift_task_create` 的 flags ⇒ 「任务优先级（`Optional<TaskPriority>`）→ 8 位优先级位」的标准降级，与 `TaskPriority?` 完全吻合。

⇒ 补证 26 §七 的候选「`x2 = TaskPriority?`」由候选升为**证实**（见 §二-2）；补证 27 §2 记的 `ScPSg` 也随此定名闭合（§一-5）。

**注意（口径）**：符号名里的属性是 `rawValue`，返回类型是 `UInt8`（`8rawValue` = 8 字符 `rawValue`，其后 `s5UInt8V` 是类型 `Swift.UInt8`）。所以本镜像上被调的是 `TaskPriority` 的 `UInt8` 版 `rawValue`，本轮不把它翻译成对外 API 的 `Int` 版（只按符号原文记）。

### 1-4 闭合（项 5）：`BookTextSearchView` 字段 #0 = `book : Book`，偏移 == 0

**结论**：偏移 0，且现在有「字段表 + 现场指令 + 布局规则」三重依据（补证 28 §七-6 只靠「代码没加偏移」一条）。

1. **字段表（`r320_typeref.py 1009da400`，FD `0x100aa7314`，nf = 25）**：`[ 0] book  DESC(Book kind=17)` → 字段 #0 就是 `book : Book`。（顺带校正补证 28 §5-2 只列到 `Book`，`BookTextSearchView` 本轮实测 **25** 个字段，`[21] _pendingEdit: State<PendingTXTEdit?>`、`[23] _isApplyingEdit: State<Bool>` 与补证 28 的槽号读法一致。）
2. **现场指令（`0x1002b1f50`）**：
   ```text
   1002b1cf4  mov x22, x20            ; x22 = swiftself = &BookTextSearchView 值
   1002b1f4c  b.ne 0x1002b1f90        ; tag == 1（nil）分支走这里
   1002b1f50  mov x0, x22             ; dest 的 src = self，没有任何 add
   1002b1f58  bl 0x100029670          ; VWT+0x10 折叠体 = InitializeWithCopy(dest=x26, src=self, md=Book)
   ```
   源码里写的是 `self.book`，编译结果 `&self.book == self`，即字段偏移已被折叠成 0。
3. **布局规则（Swift ABI，`swift::LayoutEngine`）**：结构体字段按声明顺序放置、起始偏移为 0，且 0 必然满足任意对齐 ⇒ **任何 Swift struct 的字段 #0 偏移恒为 0**。所以「偏移向量静态为 0、运行时才填」不再是障碍（见 §1-2 的 metadata pattern：FOV 6 项全 0，是未初始化的 pattern）。

⇒ `self.book` 与 `self` 同址，是 ABI 定理而非巧合；补证 28 §三 关于 `??` 两支的读法（`self._workingBook ?? self.book`）由此得到硬支撑。

### 1-5 闭合（项 6 的正面部分）：`0x1002b5c40` 内的 `Optional<TaskPriority>` 定名，且「V2 源码名」判据收口

- 补证 27 §2-1 记的栈上 `Optional<TaskPriority>` 缓冲（mangled `ScPSg`）**已由 §1-3 定名**（`ScP = Swift.TaskPriority`）：`0x1002b5ed0` 处的 `storeEnumTagSinglePayload(slot,1,1,md)` 写的就是 **`Optional<TaskPriority>.none`** ⇒ 本次 `swift_task_create` 的 flags 不带优先级位（补证 27 §2 的 `0x1c00` 读法一致）。
- **判据收口（不再是「未找到」）**：本轮补扫 **chained-fixup 8B 数据指针**（`r343_scanptr.py`，mask `0xFFFFFFFFF`，同法对已知实例 `0x9da38c` 命中 2 处故扫描有效）：目标 `0x2b5c40` **0 命中**；合并既有两类引用面（`bl/b` 直调 = 3 条同步调用，见补证 23；adrp+add 取址 = 0；rel32 = 0，补证 27 §；本地符号表已 strip）⇒ 三类载体全 0 ⇒ `0x1002b5c40` 的名字**结构性不可得**（它是纯直调的 struct 方法，既无 vtable/method descriptor，也无 protocol witness 表槽位）。

## 二、更正

1. **更正 补证 28 §4-3（「`0x10097508c` = Optional 元数据访问器（未命名桩）」）**
   - 原结论：0x10097508c 是 `Optional<ScP>` 的元数据访问器。
   - 新证据：`r343_stub.py 10097508c` 解 stub 内 GOT 槽 `0x100b1e000` 的 chained bind → **`_$sScPMa`**，即 `ScP`（= `TaskPriority`）**自身**的元数据访问器（`0x100975080` → `_$sScP8rawValues5UInt8Vvg`，同一族）。
   - 改判理由：该处 `w1 = 1` 的 `GetEnumTagSinglePayload` 用的元数据就是 `TaskPriority` 的（不是 Optional 的），与 §1-2 的 `PendingTXTEdit` 完全同形 ⇒ 这是「载荷元数据 + `numEmptyCases`」约定的又一实例，不是桩名缺失。**业务结论（flags 低 8 位 = 优先级）不变**，只是把「未命名」补成源码名并把「Optional 访问器」这个误读改掉。
2. **更正 补证 28 §七-5（`ScP` 源码名「候选，仅列不计入结论」）与 补证 26 §七（`x2 = TaskPriority?` 候选）**
   - 原结论：候选 `Swift.TaskPriority` / 某个执行器种类枚举；不计入结论。
   - 新证据：`r321_mangling.rst:712` + `$sScPMa` / `$sScP8rawValues5UInt8Vvg` / `$sScP13userInitiatedScPvgZ` / `$sScP7utilityScPvgZ` / `$sScPMn` 五条同族符号（§1-3）。
   - 改判理由：三条独立依据同指 `Swift.TaskPriority`；`x2 = TaskPriority?` 升为**证实**。
3. **更正 补证 28 §七-2 的定性（「struct 元数据被当 enum 用的异常，要 dyld 才能定论」）**
   - 原结论：两处「struct 元数据 + enum-tag 见证」是与常规读法不一致的异常，定论需 dyld shared cache。
   - 新证据：§1-2（VWT `+0x30/+0x38` 就是 `swift_getEnumTagSinglePayloadGeneric` / `swift_storeEnumTagSinglePayloadGeneric` 的 per-type thunk；通用算法以「载荷元数据 + `numEmptyCases`」为契约；通用访问器逐个列本类型字段）。
   - 改判理由：**异常不存在**，无需 dyld 即可判定；残留（`VWT+0x54` 字名、两个 Generic 的 runtime 函数体）退为「不可静态证」小项。
4. **更正 补证 28 §七-3（「`0x10024d0d0` …它才是真正跑搜索的地方，函数体未逐条读」）**
   - 原结论：0x10024d0d0 = 跑搜索的地方，待读本体。
   - 新证据：§1-1 四级链；0x10024d0d0 仅 28 条（`swift_task_alloc` + 头组装 + `br`），链尾 `0x100223398`（补证 20 A-1 已定名，345 条）。
   - 改判理由：0x10024d0d0 是转发链首环，正文在 `0x100223398`；AF 记录 word1 的语义同时被坐实为「async 上下文尺寸」。

## 三、未证实

1. **`0x1002b1bb0` / `0x1002b1cd4` / `0x10020dd28` 的源码名 —— 未证实，判据已收紧为「结构性不可恢复」**
   - 三类引用面本轮全部实测为 0 或已归因：① rel32（补证 27/28）0 条；② adrp+add 取址仅 `0x1002c3ba0 → 0x1002b1bb0`（闭包转接体，补证 28 §二）；③ **chained-fixup 8B 数据指针（本轮新扫）`0x2b1bb0` / `0x2b1cd4` / `0x20dd28` 各 0 命中**；④ 本地符号表已 strip，`__swift5_fieldmd` / `__swift5_reflstr` 只载类型名与字段名。
   - 本轮新增认识：这三者**不是同一类“无载体”**。0x1002b1bb0 是 SwiftUI `Button` 的 action 闭包（闭包没有名字载体）；0x1002b1cd4 是 `BookTextSearchView` 的 struct 方法（struct 方法不进 vtable、无 method descriptor）；0x10020dd28 是同文件内的自由/静态函数（无 witness 槽）。另外本轮新涉及的 3 个转发体（`0x10024d0d0` / `0x100168cc4` / `0x1002c30a8`）chained-fixup 亦 0 命中，只由 `__TEXT,__const` 的 rel32 记录串联 —— 它们是编译器生成物，**本来就没有源码名**。
   - 下一步只剩非静态路径：带 dSYM 的原始二进制、或真机 dyld shared cache + `swift-demangle`/`_typeByName` 反射（本机无共享缓存，**不可静态证**）。
2. **`0x1002b5c40` 的源码方法名（补证 26 V2 / 补证 27 §七-4 挂账）—— 未证实，判据收口为「结构性不可得」**
   - 依据：§1-5 的三类引用面全 0 + 符号表 strip ⇒ 不是「还没找到」而是「无载体」。
   - 同批挂账一并定性为**不可静态证**：`State` / `Binding` 访问器内部与 `$sScP…` / `swift_*EnumTagSinglePayloadGeneric` 的函数体都在 libswiftSwiftUI / libswiftCore（dyld shared cache，本镜像无字节）；191 个 `keypath_once` 槽的读者在 `swift_getKeyPathImpl` 内（补证 27 §七-3，同理）。
   - 另一条小残项：`VWT+0x54` 这个 4 字节字的 ABI 名称未证实（静态 pattern 为 0；只能证到它被通用算法与 `numEmptyCases` 比较）。推断为 extra-inhabitant 计数或 flags 邻字，**不写成事实**。

## 四、本轮脚本与命令（可复现）

| 脚本 / 产物 | 作用 | 本轮关键输出 |
|---|---|---|
| `r343_id.py <va…>` | dump 函数头并折叠 `adrp+add` / `adrp+ldr` 成常量地址、给描述符名/绑定名 | 核对元数据访问器形态（`0x1002a11b0` 等 5 条 4 指令访问器） |
| `r343_stub.py <va…>` | 解 stub 内 `adrp+ldr` 的 GOT 槽 → chained-fixup bind 名 | `10097508c → _$sScPMa`；`100976e5c → _swift_getEnumTagSinglePayloadGeneric`；`1009770a8 → _swift_storeEnumTagSinglePayloadGeneric`；`100976eec → _swift_getSingletonMetadata`；`1009770c0 → _swift_task_alloc`；`100977114 → _swift_task_switch`；`1009750c8 → _$sScTss5NeverORs_rlE5valuexvg`；`1009750d4 → …11isCancelledSbvgZ` |
| `r343_mdpat.py <desc> <nf>` | 按 rel32 引用反查 metadata pattern | `0x1009da38c` → 命中 `0x1009870c4`（typeref 区）/`0x100ac5528`（fieldmd 区），说明 struct metadata 的 Description 是 fixup 指针而非 rel32 |
| `r343_scanptr.py <target>` | 8B 对齐扫描 chained-fixup 指针低 36 位（`base + low36`，故 target 要减 `0x100000000`） | `9da38c`→2 命中（`0x100b1e268`/`0x100b77d08`）；`9d8f2c`→2；`2b1bb0/2b1cd4/20dd28/2b5c40/24d0d0/168cc4/2c30a8` 全 0 |
| `r343_f_4d0d0.txt`（28 行） | `0x10024d0d0..0x10024d140` 全量 | §1-1 环 1 |
| `r343_f_68cc4.txt`（24 行） | `0x100168cc4..0x100168d24` | §1-1 环 2 |
| `r343_f_c30a8.txt`（48 行） | `0x1002c30a8..0x1002c3168` | §1-1 环 3 |
| `r343_f_b9014.txt`（105 行） | `0x1002b9014..0x1002b91b8` | §1-1 环 4（含 `bl 0x100223398` 实参表） |
| 复用 | `r326_dump.py`（区间 dump）、`r340_syms.py`（bl 符号标注）、`r324_mname.py`（mangled name 记录）、`r324_sym.py`（AF rel32）、`r320_typeref.py`（字段表）、`r172_symref.py`（desc_name / slot_decode） |

复现命令示例：

```sh
cd /tmp/txtr
python3 r343_stub.py 10097508c 100976e5c 1009770a8
python3 r343_scanptr.py 2b1bb0; python3 r343_scanptr.py 2b5c40
python3 r326_dump.py 10024d0d0 10024d140 | head -30
python3 r320_typeref.py 1009da400 | head -3      # [0] book DESC(Book kind=17)
rg -n "KNOWN-TYPE-KIND-2 ::= 'P'" r321_mangling.rst
```

## 五、统计

- **闭合：5 条**
  1. 项 3：`0x10024d0d0` = 4 环 async 转发链首环，搜索正文在链尾 `0x100223398(&ctx.Book, x4, x5, x6, 200)`。
  2. 项 2：struct 元数据 + `numEmptyCases` 是 `VWT+0x30/+0x38`（= `swift_get/storeEnumTagSinglePayloadGeneric` thunk）的标准契约，无「与 Optional 元数据不一致」。
  3. 项 4：`ScP` = `Swift.TaskPriority`（mangling 表 `KNOWN-TYPE-KIND-2 'P'` + 5 条同族符号 + flags 低 8 位用法）。
  4. 项 5：`BookTextSearchView` 字段 #0 `book : Book` 偏移 0（字段表 25 项 + `0x1002b1f50` 无偏移 + Swift 布局规则）。
  5. 项 6 正面部分：`0x1002b5c40` 的 `Optional<TaskPriority>` 定名闭合；其源码名判据收口为「结构性不可得」（三类引用面全 0）。
- **更正：4 条**（§二-1 `0x10097508c` 实为 `$sScPMa`；§二-2 `ScP` 定名并使 `x2 = TaskPriority?` 升为证实；§二-3 取消「struct 元数据异常」定性；§二-4 取消「`0x10024d0d0` 是搜索本体」）
- **未证实：2 条**（项 1 三函数源码名；项 6 的 `0x1002b5c40` 源码方法名 + `VWT+0x54` 字名 + dyld shared cache 内函数体 — 后者不可静态证）
