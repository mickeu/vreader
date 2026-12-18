# TXT 分页 补证 22：arg3 源码类型名 = `[TextBlock]`（闭合）+ `_$sSayxGSksMc` = `Array : RandomAccessCollection`（闭合）

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，VA = 0x100000000 + fileoff）。
**轮次/时间**：第 264 轮，2025-12-18 22:36–23:2x LCL。
**函数边界**：只用 `/tmp/txtr/r176_fstarts.json`（30,460 条）+ `bisect`（`r256_fn.py` / `r261_dump.py`）。
**本轮主攻**（补证 21 §八 未证实 1 / 2，共两件事，全部闭合）：- **A.** arg3 的**源码类型名**（补证 21 §八-1）→ **`[TextBlock]`**，并把它锚到 `BookTextSearchView` 的存储属性 `_workingTextBlocks` / `textBlocks`（§一）。
- **B.** **`_$sSayxGSksMc` 的协议身份**（补证 21 §八-2）→ **`Swift.Array<A> : Swift.RandomAccessCollection` 一致性描述符**（§二），并把它同族 6 个候选串全部定名（§二 B-4）。

**成稿统计**：33,699 字节；**闭合 2 条**（§八-1、§八-2）、**部分闭合 1 条**（§八-3，附赠）、**未证实 6 条**（§四 A–F）。

**结论速览**

| 补证 21 未证实项 | 本轮结论 | 关键证据 |
|---|---|---|
| §八-1 arg3 源码类型名 | **闭合：`[TextBlock]`**（`Swift.Array<TextBlock>` 的缓冲区指针；来源 `BookTextSearchView._workingTextBlocks: State<[TextBlock]?>` 的 `wrappedValue`，nil 时回退 `textBlocks: [TextBlock]`） | 字段描述符 `0x100aa7314` 字段名 + 类型串；typeref `0x100987c40` = `State<[TextBlock]?>`；元素类型描述符 `0x1009d8ecc` 双处同址 |
| §八-2 `_$sSayxGSksMc` 协议身份 | **闭合：`RandomAccessCollection`** | 本镜像导入的 `_$sSkMp` / `_$sSkSKTb` / `_$sSk5index_8offsetBy…Tq` / `_$sSk8distance4from2to…Tq` / `_$sSksE5index_8offsetBy07limitedC0…` 五条锚点 |
| §八-3 `0x1002b5c40` 上游 | **部分闭合（附赠）**：3 个同步 `bl` 调用点，都在 `BookTextSearchView` 代码里（§二·补）；`w2` 语义未证实 | `rg '0x1002b5c40'` 3 条；`1002b6b70` 起读字段 #10 `_inputDraft` |

---

## 一、A 线：arg3 的源码类型名 = `[TextBlock]`（闭合 补证 21 §八-1）

### A-1 一句话结论

`0x100223398` 的 **arg3** 就是函数 `0x1002c30a8` 的**捕获 #4**（8 字节），它的创建点在 `0x1002b87d4`：

```text
1002b8970  ldr  x24, [x22, #0x40]        ; ★ 取 SwiftUI.State<[TextBlock]?>.wrappedValue 的第 1 个字
1002b8974  cbnz x24, 0x1002b898c         ; 非 0（Optional .some）→ 直接用（就是 Array<TextBlock> 的缓冲区指针）
1002b8978  ldr  x8, [x22, #0x60]         ; 0（.none）→ 回退：视图值（swiftself）
1002b897c  ldrsw x9, [x21, #0x14]        ; 视图字段 index 1 的偏移
1002b8980  ldr  x24, [x8, x9]            ; 视图字段 #1 = textBlocks
1002b8984  mov  x0, x24
1002b8988  bl   0x100976d18              ; swift_bridgeObjectRetain
```

⇒ **arg3 的源码类型 = `[TextBlock]`**（`Swift.Array<TextBlock>`；寄存器里放的是数组缓冲区指针，所以 `0x1002230b8` 能直接读 `[arg3+0x10]` = 元素个数）。
**来源表达式**（源码级）：`_workingTextBlocks ?? textBlocks` 一类（`@State private var _workingTextBlocks: [TextBlock]?` 的 `wrappedValue` 取到值就用它，为 nil 就用存储属性 `textBlocks: [TextBlock]`）。

### A-2 第 1 步：AF 记录 `0x100987c50` 的**唯一**物化点 = `0x1002b8a88`（决定「谁起这个 Task」）

```text
rg -n -A4 'adrp\s+x[0-9]+, 0x100987000' full.asm  →  r264_adrp987.txt（4869 行）
再筛 '#0xc50'  →  唯一命中：
1002b8a88  adrp x3, 0x100987000
1002b8a8c  add  x3, x3, #0xc50          ; ★ x3 = 0x100987c50 = AF 记录（记录 0x100987c50: rel -7097256 → 0x1002c30a8, aux 0x20）
1002b8a90  mov  x0, #0x0
1002b8a94  mov  x1, #0x0
1002b8a98  mov  x2, x25                 ; x25 = TaskPriority 元数据（见下）
1002b8a9c  mov  x4, x19                 ; ★ x4 = 捕获箱 box（A-3）
1002b8aa0  bl   0x10020dd28             ; = Task 创建包装（体内 bl swift_task_create）
```

`0x10020dd28..0x10020df98`（size 0x270）体内两条收尾路径都是 `swift_task_create`：

```text
10020ded8  adrp x3, 0x100984000 / 10020dedc add x3, x3, #0xf28
10020dee4  mov  x0, x21
10020dee8  mov  x4, x24                 ; context = 调用方给的 box
10020deec  bl   0x1009770cc             ; IMPORT swift_task_create
...
10020df30  stp  x22, x19, [x0, #0x10]   ; 另一条分支：自建 0x20 字节 thunk 盒，存 (记录, box)
10020df78  bl   0x1009770cc             ; IMPORT swift_task_create
```

**中文解释**：`0x100987c50` 这条 AsyncFunctionPointer 记录（= 0x1002c30a8 的异步入口登记）**只在一个地方被物化**：函数 `0x1002b87d4` 里紧跟在「建捕获箱」之后的那次 `swift_task_create`。
⇒ **`0x1002c30a8` 这个 Task 的发起者 = `0x1002b87d4`**，而 `0x1002b87d4` 正是补证 21 §一 A-2/A-3 里那条链的**续体**（`0x1002b8738` 入口 `1002b87d0 b swift_task_switch(0x1002b87d4)`）。
⇒ 也就是说：**同一个 async 函数（入口 `0x1002b8738`、续体 `0x1002b87d4`）在 `await` 恢复之后，又自己起了一个新 Task（0x1002c30a8）去跑 0x100223398 的检索**。这与补证 21 A-3 的「`0x1002b5c40` → Task(0x1002c2e38) → 0x1002b8738/0x1002b87d4」串成一条完整链。

### A-3 第 2 步：捕获箱（box）布局 —— 捕获 #4 是被写进 box 的第 4 个槽

`0x1002b87d4` 建箱的那一段（原文，`0x1002b8a14..0x1002b8a84`）：

```text
1002b8a14  ldr  x8, [sp, #0x18]         ; x8 = Book 的 VWT（0x1002b883c ldur x26,[x0,#-8] 存下的）
1002b8a18  ldrb w8, [x8, #0x50]         ; VWT.flags
1002b8a1c  add  x9, x8, #0x20
1002b8a20  bic  x23, x9, x8             ; x23 = (flags+0x20)&~flags = 0x20（值区起点）
1002b8a24  ldr  x9, [sp, #0x20]         ; x9 = Book 的 size
1002b8a28  add  x9, x9, x23
1002b8a2c  add  x9, x9, #0x7
1002b8a30  and  x21, x9, #0xfffffffffffffff8   ; x21 = alignUp(0x20+Book.size, 8)
1002b8a34  add  x9, x21, #0x17
1002b8a38  and  x20, x9, #0xfffffffffffffff8   ; x20 = x21 + 0x10
1002b8a3c  adrp x0, 0x100b2b000 / add x0, x0, #0x320   ; 箱类型元数据
1002b8a44  add  x1, x20, #0x8           ; size = x20 + 8
1002b8a48  orr  x2, x8, #0x7            ; align/flags
1002b8a4c  bl   0x100976ca0             ; IMPORT swift_allocObject
1002b8a50  mov  x19, x0
1002b8a54  stp  xzr, xzr, [x0, #0x10]   ; ★ box+0x10 = 16 B 全 0（= 捕获 #1）
1002b8a58  add  x1, x0, x23             ; dst = box + 0x20
1002b8a5c  mov  x0, x27                 ; src = 临时 Book 值（1002b89f0..1002b8a10 复制出来的）
1002b8a60  mov  x2, x28                 ; x2 = 0x1001bf3b0 = Book 元数据访问器
1002b8a64  bl   0x10002962c             ; VWT[0x20] initializeWithTake(dst=box+0x20, src=x27)
1002b8a68  add  x8, x19, x21
1002b8a6c  ldr  x9, [sp, #0x8]
1002b8a70  stp  x9, x26, [x8]           ; ★ box + x21 = 16 B（= 捕获 #3 = (ctx+0x68, ctx+0x70)）
1002b8a74  str  x24, [x19, x20]         ; ★ box + x20 = 8 B（= 捕获 #4 = x24，见 A-4）
```

（`0x10002962c` = 内联值见证跳板：`100029644 blr x2`（取元数据）→ `10002964c ldur x8,[x0,#-8]` → `100029650 ldr x8,[x8,#0x20]` → `10002965c blr x8`，即 **VWT[0x20] = initializeWithTake**；对照 `0x100029670` 同一模板取的是 `[x8,#0x10]` = **initializeWithCopy**。这两条与任务书「VWT 8-witness 布局」完全一致。）

**box 布局（object base = x19；Swift 堆对象头在 box-0x10..box[0））**

| box 偏移 | 内容 | 谁写 | 谁读 |
|---|---|---|---|
| `+0x00` / `+0x08` | 对象头（metadata / refcount） | `swift_allocObject` 分配 | — |
| `+0x10` | **捕获 #1**（16 B，恒为 0） | `1002b8a54 stp xzr, xzr, [x0, #0x10]` | `1002c30fc ldp x21, x23, [x20, #0x10]` |
| `+0x20` | **捕获 #2** = `Book` 值（按值内联，`Book.size` 字节） | `1002b8a64`（initializeWithTake） | `1002c312c add x3, x20, x27`（当 swiftself 传给被调） |
| `+ alignUp(0x20+Book.size, 8)` = `+x21` | **捕获 #3**（16 B）= 本函数 async ctx 的 `+0x68`/`+0x70` | `1002b8a70 stp x9, x26, [x8]` | `1002c3104 ldp x24, x25, [x8]` |
| `+ x21 + 0x10` = `+x20` | **捕获 #4**（8 B）= `x24` | `1002b8a74 str x24, [x19, x20]` | `1002c3108 ldr x26, [x20, x9]` → `1002c3148 mov x6, x26` → arg3 |

（`0x1002c30xx` 侧的三个读法见补证 21 §二 B-1 第 3 步；本轮复核：`x27` 在被调侧 = `(flags+0x20)&~flags` = 0x20，`x8` = `alignUp(0x20+Book.size,8)` = 创建侧的 `x21`，`x9` = `(x8+0x17)&~7` = `x21+0x10` = 创建侧的 `x20` —— 三处偏移公式与创建侧逐个对齐。）

### A-4 第 3 步：捕获 #4 = `x24` = `_workingTextBlocks.wrappedValue` 的第 1 个字（决定「类型」）

`0x1002b87d4` 里 `x24` 的两条来路（原文）：

```text
1002b8944  ldrsw x8, [x21, #0x48]       ; ★ BookTextSearchView 字段偏移向量 index 14（(0x48-0x10)/4）
1002b8948  ldr  q0, [x20, x8]           ; 取该字段 16 B（= State<[TextBlock]?> 的全部宽度）
1002b894c  str  q0, [x22, #0x10]        ; 存到本函数 async ctx +0x10（临时 State 存储）
1002b8950  adrp x0, 0x100b78000 / add x0, x0, #0x7d8   ; cache 0x100b787d8
1002b8958  adrp x1, 0x100987000 / add x1, x1, #0xc40   ; typeref 0x100987c40
1002b8960  bl   0x1000260c8             ; lazyGetMeta → 元数据
1002b8964  add  x8, x22, #0x40          ; 间接返回槽 = ctx+0x40
1002b8968  add  x20, x22, #0x10         ; self = 上面那 16 B State
1002b896c  bl   0x1009740e4             ; ★ SwiftUI.State.wrappedValue.getter（IMPORT 名见 stubmap）
1002b8970  ldr  x24, [x22, #0x40]       ; ★★ 取 wrappedValue 第 1 字（= Optional<[TextBlock]> 的 payload）
1002b8974  cbnz x24, 0x1002b898c        ; 非 0 → 直接用；0（nil）→ 落到 1002b8978
1002b8978  ldr  x8, [x22, #0x60]        ; swiftself（视图值）
1002b897c  ldrsw x9, [x21, #0x14]       ; ★ 字段偏移向量 index 1（(0x14-0x10)/4）
1002b8980  ldr  x24, [x8, x9]           ; 字段 #1 的第 1 字
1002b8984  mov  x0, x24
1002b8988  bl   0x100976d18             ; IMPORT swift_bridgeObjectRetain
```

**typeref `0x100987c40` 原文解出（`r251_typeref.py`）**：

```text
0x100987c40 -> 0x100a298e2 len=18  02 85 27 0f 00 79 53 61 79 02 f4 ea 0e 00 47 53 67 47
    <02 0x100b1c068 _$s7SwiftUI5StateVMn>ySay<02 0x100b183e0 0x1009d8ecc>GSgG
```

⇒ `State< Array<TextBlock>? >`，其中 `0x1009d8ecc` 的上下文描述符名（`r172_symref.desc_name`）实测为 **`TextBlock`**（`desc_name(0x1009d8ecc) = (65617, 'TextBlock')`）。

**字段名/类型：`BookTextSearchView`（描述符 `0x1009da400`，`desc_name` 输出 `(65617, 'BookTextSearchView')`）的 FieldDescriptor `0x100aa7314`（`r264_fields.py` 原文，摘本轮用到的 4 条）**：

```text
[ 0] flags=0x0  name=book              typeptr=0x100a5d3e8 raw=02 bf af 0b 00 ...
[ 1] flags=0x0  name=textBlocks        typeptr=0x100a5d2ec raw=53 61 79 02 f0 b0 0b 00 47
[12] flags=0x2  name=_results          typeptr=0x100a298d0 raw=02 97 27 0f 00 79 53 61 79 02 36 e9 0e 00 47 47
[13] flags=0x2  name=_workingBook      typeptr=0x100a5d348 raw=02 1f ed 0b 00 79 02 59 b0 0b 00 53 67 47
[14] flags=0x2  name=_workingTextBlocks typeptr=0x100a298e2 raw=02 85 27 0f 00 79 53 61 79 02 f4 ea 0e 00 47 53 67 47
```

**解名（`r264_mn.py`，符号引用见 `<>`）**：

```text
0x100a5d2ec (textBlocks)        → Say<02 0x100b183e0 0x1009d8ecc>G              = [TextBlock]
0x100a298e2 (_workingTextBlocks)→ <02 0x100b1c068 _$s7SwiftUI5StateVMn>ySay<02 0x100b183e0 0x1009d8ecc>GSgG = State<[TextBlock]?>
0x100a298d0 (_results)          → State<Say<02 0x100b18210 0x1009d9214>G>      = State<[BookTextSearchResult]>
0x100a5d348 (_workingBook)      → State<02 0x100b183a8 0x1009d8f2c>Sg>         = State<Book?>（0x1009d8f2c = Book）
```

**中文解释（三条硬对）**：
1. 读字段用的偏移槽 `[x21,#0x48]` / `[x21,#0x14]` / `[x21,#0x44]` 与字段描述符的编号 **14 / 1 / 13** 一一对应（偏移向量起点 `md+0x10`，4 B 一项：`0x1009da400+0x18 = 2` → 向量在 `md+0x10`，已核对）。
2. 字段 #14 的类型串（`State<[TextBlock]?>`）与这段代码取的 typeref `0x100987c40` **逐字节同一个记录**（`0x100a298e2`），⇒ `State.wrappedValue` 取出的就是字段 #14 的 `[TextBlock]?`。
3. 字段 #1 的类型串是 `[TextBlock]`，⇒ nil 回退分支取到的也是同一类型。
⇒ 因此捕获 #4（= arg3）的源码类型是 **`[TextBlock]`**，逻辑值是「Optional 为 .some 时的数组缓冲区指针 / .none 时的 `textBlocks` 缓冲区指针」。

### A-5 第 4 步：和 `0x1002230b8` 的「元素类型 = TextBlock」对上（双处同址）

| 现场 | 指令 | 得到的描述符 |
|---|---|---|
| 类型串 `State<[TextBlock]?>` 里的元素 | `02 0x100b183e0 0x1009d8ecc`（GOT 槽 `0x100b183e0` → 描述符） | **`0x1009d8ecc`** |
| `0x1002230b8` 的元素类型访问器 | `1002230e8 bl 0x1001bdce0` → `1001bdce0 adrp x2,0x1009d8000 / add x2,x2,#0xecc` → `b 0x10002aad8`（`swift_getSingletonMetadata(cache 0x100b737d0, desc 0x1009d8ecc)`） | **`0x1009d8ecc`** |

⇒ 两处是**同一个 0x1009d8ecc = `TextBlock`**。
⇒ arg3 就是「`[TextBlock]` 的缓冲区」，`0x1002230b8` 的两条读法也就是 Swift 数组缓冲区的读法：

```text
100223174  ldr  x21, [x27, #0x10]       ; 数组缓冲区 +0x10 = count（Swift _ContiguousArrayStorage：metadata@0, refcount@8, count@0x10）
100223180  ldrb w8, [x26, #0x50]        ; 元素类型（TextBlock）VWT.flags
100223184  add  x9, x8, #0x20
100223188  bic  x24, x9, x8             ; x24 = alignUp(0x20, align(TextBlock))  ← 本镜像里该常量写作 0x20
100223190  add  x27, x27, x24           ; 元素区起点 = 缓冲区 + x24
100223198  ldr  x28, [x26, #0x48]       ; 元素 stride
...
1002231d8  ldrsw x8, [x19, #0x1c]       ; TextBlock 字段 #3 的偏移（(0x1c-0x10)/4 = 3）
1002231dc  ldr  x8, [x25, x8]
1002231e0  cmp  x8, x22                 ; field#3 与 location 比
1002231e4  b.gt 0x1002231b0             ; field#3 > location → 下一个元素
1002231e8  ldrsw x8, [x19, #0x20]       ; TextBlock 字段 #4 的偏移（index 4）
1002231ec  ldr  x8, [x25, x8]
1002231f0  cmp  x8, x22
1002231f4  b.le 0x1002231b0             ; field#4 <= location → 下一个元素
```

**中文解释**：`[arg3+0x10]` = 数组元素个数、`arg3+alignUp(0x20, align)` = 数组元素区、`[元素类型VWT+0x48]` = stride，完全按 Swift 原生数组缓冲区布局读；匹配判据是「`TextBlock.字段#3 <= location < TextBlock.字段#4`」（区间包含）。⇒ 与补证 21 B 线「arg3 是区间元素容器」的定性一致，本轮把**元素类型与容器类型双双钉到 `[TextBlock]`**。

（说明：`add x9, x8, #0x20` 的 `#0x20` 是编译器按 `alignUp(0x20, align)` 生成的常量，本报告只按指令事实记录，不推断 stdlib 头部字节数。）

### A-6 附带更正（补证 21 §六-1 的源码名）

补证 21 §六-1 写「这一段是 **`self.book`（`@State var book: Book?`）**的取值 + nil 判定」。按本轮字段描述符：
- 字段 **#0** 名 `book`，类型串以 `02 bf af 0b 00`（Book）起，**不是 Optional**（无 `Sg`）；
- 字段 **#13** 名 **`_workingBook`**，MangledTypeName = `State<Book?>`（`0x100a5d348`），而 `0x1002b8898 ldrsw x25, [x0, #0x44]` 取的正是 index 13。
⇒ 该处应读作 **`_workingBook`（`@State var _workingBook: Book?` 的编译器存储名）**的 `wrappedValue` 取值 + nil 判定；`book: Book` 是另一个（非可选）字段。见 §三-1。

### A-7 本轮同时确认的两个上下文常量（供后续引用）

| 项 | 值 | 原文 |
|---|---|---|
| `0x1002b87d4` 自己的 `x22` 槽 `+0x68/+0x70` → 捕获 #3 | 由 `1002b898c ldp x26, x9, [x22, #0x70]` + `1002b8990 ldr x8, [x22, #0x68]` + `1002b8994 stp x8, x9, [sp, #0x8]` 搬进箱 | 捕获 #3 = (ctx+0x68, ctx+0x70)，被调侧当 (x1=x4? 见下) |
| `0x1002230b8` 调用者 0x1002b9014 的 arg 映射 | `1002b9028 ldp x2, x3, [x22, #0x28]`；`1002b902c ldp x0, x1, [x22, #0x18]` | x0 = Book 值址、x1 = 捕获#3 低字、x2 = 捕获#3 高字、x3 = 捕获#4 = arg3、w4 = 0xc8 |
| 捕获 #1（box+0x10）= 恒 0 的 16 B | `1002b8a54 stp xzr, xzr, [x0, #0x10]`；`0x10020dd28` 里 `10020de28 ldp x26, x25, [x19, #0x10]` 取这对字，`10020de3c cbz x26` 为零就跳过；非零路径走 `10020de44 bl 0x100976ec8`（`swift_getObjectType`）+ `10020de50 bl 0x100975008`（`$sScA15unownedExecutorScevgTj`） | 事实：16 B 全零 + 消费侧按「对象+伴随字」处理并以 `cbz` 判空。**推断**（标注）：这是 `isolated (any Actor)?` 形态的 isolation 参数；据此解释补证 21 §八-4「x1/x2 被丢弃」= 它俩就是这对恒 0 槽 |

---

## 二、B 线：`_$sSayxGSksMc` = `Swift.Array<A> : Swift.RandomAccessCollection` 一致性描述符（闭合 补证 21 §八-2）

### B-1 记号拆解

```text
_$s  Sa y x G  Sk  s  Mc
 ^   ^  ^ ^ ^   ^  ^  ^
 |   |  | | |   |  |  +-- Mc  = protocol conformance descriptor（协议一致性描述符）
 |   |  | | |   |  +----- s   = 模块 Swift（标准替换：模块 Swift 编码为 "s"；对照 _$sSSs7CVarArg10FoundationMc = String : CVarArg，一致性声明在 Foundation）
 |   |  | | |   +-------- Sk  = 标准替换码（std，1 个字母 + S 前缀），本轮定名见 B-2/B-3
 |   |  | | +------------ G   = 泛型实参结束
 |   |  | +-------------- x   = 泛型参数 A
 |   |  +---------------- y   = 泛型实参开始
 |   +------------------- Sa  = Swift.Array（标准替换）
 +----------------------- $s  = Swift 符号前缀
```

### B-2 本镜像自身导入表里的锚点（`r172_symref.IMPORTS` = binary bind 表原文；用它定 6 个标准替换码）

```text
_$sSkMp                                              Sk 的协议描述符
_$sSkSKTb                                            "Sk 的父协议是 SK"（Tb = protocol requirements base descriptor）
_$sSKMp                                              SK 的协议描述符
_$sSKSlTb                                            "SK 的父协议是 Sl"
_$sSlMp                                              Sl 的协议描述符
_$sSlSTTb                                            "Sl 的父协议是 ST"
_$sSTMp                                              ST 的协议描述符
_$sSk5index_8offsetBy5IndexQzAD_SitFTq               Sk 的要求：index(_:offsetBy:) -> Index
_$sSk8distance4from2toSi5IndexQz_AEtFTq              Sk 的要求：distance(from:to:) -> Int
_$sSksE5index_8offsetBy07limitedC05IndexQzSgAE_SiAEtF  Sk 扩展：index(_:offsetBy:limitedBy:) -> Index?
_$sSksSx5IndexRpzSnyABG7IndicesRtzSiAA_6StrideRTzrlE7indicesACvg   Sk 快路径扩展（约束 Index: Strideable, Indices == Range<Index>, Index.Stride == Int）的 indices
_$sSksSx5IndexRpzSnyABG7IndicesRtzSiAA_6StrideRTzrlE5index_8offsetByA2B_SitF   同扩展的 index(_:offsetBy:)
_$sSksSx5IndexRpzSnyABG7IndicesRtzSiAA_6StrideRTzrlE8distance4from2toSiAB_ABtF 同扩展的 distance(from:to:)
_$sSK5index6before5IndexQzAD_tFTj                    SK 的要求：index(before:) -> Index
_$sSK9formIndex6beforey0B0Qzz_tFTq                   SK 的要求：formIndex(before:)
_$sSKsE4last7ElementQzSgvg                           SK 扩展：var last: Element?
_$sSKsSS7ElementRtzrlE6joined9separatorS2S_tF        SK 扩展：joined(separator:)（Element == String）
_$sSl10startIndex0B0QzvgTj                           Sl 的要求：startIndex
_$sSl8endIndex0B0QzvgTj                              Sl 的要求：endIndex
_$sSl5IndexSl_SLTn                                   Sl.Index : Comparable（SL = Comparable）
_$sSl9formIndex5aftery0B0Qzz_tFTj                    Sl 的要求：formIndex(after:)
_$sST12makeIterator0B0QzyFTj                         ST 的要求：makeIterator()
```

**判定（只用符号名，不靠外部文档）**：

1. **继承链**：`_$sSkSKTb`（Sk→SK）、`_$sSKSlTb`（SK→Sl）、`_$sSlSTTb`（Sl→ST）⇒ `Sk <: SK <: Sl <: ST`。
2. **`Sk` 的两个要求** `index(_:offsetBy:)`、`distance(from:to:)` 在 Swift 标准库里正是 **`RandomAccessCollection`** 对 `Collection` 默认实现的「重声明（redeclare，为了 O(1) 语义）」；
3. **`Sk` 的扩展方法** `index(_:offsetBy:limitedBy:)`（`_$sSksE...`）也是 `RandomAccessCollection` 上的方法；
4. **`Sk` 的快路径扩展**（约束 `Indices == Range<Index>, Index: Strideable, Index.Stride == Int`，含 indices/index(_:offsetBy:)/index(after:)/index(before:)/distance）是标准库给 `RandomAccessCollection` 的专门化扩展；
5. **`SK`（Sk 的父）的两个要求** `index(before:)`、`formIndex(before:)` 是 `BidirectionalCollection` 的独有要求，且它的扩展 `last` 就是 `BidirectionalCollection.last`；
6. **`Sl`（SK 的父）的两个要求** `startIndex`、`endIndex` 是 `Collection` 的独有要求，`Sl.Index : Comparable` 亦同；`Sl <: ST` 且 `ST` 的要求是 `makeIterator()` = `Sequence`。

⇒ **`Sk = RandomAccessCollection`**、`SK = BidirectionalCollection`、`Sl = Collection`、`ST = Sequence`。

### B-3 调用点复核（`lazyWitnessTable` 的第 4 个实参就是这个一致性）

```text
1002b78e0  adrp x3, 0x100b1c000
1002b78e4  ldr  x3, [x3, #0xb68]     ; ★ GOT 槽 0x100b1cb68
1002b78e8  mov  x1, x21
1002b78ec  mov  x2, x22
1002b78f0  bl   0x100029b60          ; 惰性见证表缓存（x0 = cache 0x100b789a8）
...
1002b7954  mov  x6, x21              ; 见证表 → ForEach.init 第 6 参
1002b795c  bl   0x100974264          ; $s7SwiftUI7ForEachV…7content…cfC
```

`r172_symref.slot_decode(0x100b1cb68) = ('bind', '_$sSayxGSksMc')`（原文）。
⇒ 交给 `SwiftUI.ForEach.init` 的 **Data 见证表 = `Array<A> : RandomAccessCollection`**，与 SwiftUI `ForEach` 的 `Data : RandomAccessCollection` 约束吻合；补证 21 §八-2 的「Sequence 还是 RandomAccessCollection 二选一」结案为 **RandomAccessCollection**。

### B-4 同族 6 个候选串全部定名（补证 21 §八-2 说的「光看字母无法区分」已解决）

| 符号 | 一致性 | 判定锚点 |
|---|---|---|
| `_$sSayxGSTsMc` | `Array : Sequence` | `ST` ← `_$sST12makeIterator…Tj`（makeIterator） |
| `_$sSayxGSlsMc` | `Array : Collection` | `Sl` ← `_$sSl10startIndex…` / `_$sSl8endIndex…`（Collection 要求） |
| `_$sSayxGSKsMc` | `Array : BidirectionalCollection` | `SK` ← `_$sSK5index6before…Tj`（index(before:)）+ `_$sSKsE4last…` |
| **`_$sSayxGSksMc`** | **`Array : RandomAccessCollection`** | `Sk` ← `index(_:offsetBy:)` / `distance(from:to:)` 要求 + `limitedBy` 扩展 |
| `_$sSayxGSMsMc` | `Array : MutableCollection` | `SM` ← `_$sSMsE6swapAtyy5IndexQz_ACtF`（`swapAt(_:_:)`） |
| `_$sSayxGSmsMc` | `Array : RangeReplaceableCollection` | `Sm` ← `_$sSmsE11removeFirst7ElementQzyF`（`removeFirst()`） |

同一批锚点还顺手校准了其它标准替换码（同样只用符号名）：`Sj = BinaryInteger`（`_$sSj1moiyxx_xtFZTj` 的 `%`、`_$sSj6signumxyFTq`）、`Sz = Numeric`（`_$sSz1topyxx_xtFZTq` 的 `+`）、`SU = UnsignedInteger`（`_$sSUSzTb`）、`Sx = Strideable`（`_$sSx8advanced2by…` / `_$sSx8distance2to…`）、`SL = Comparable`（`_$sSLSQTb` 的 `SL : SQ`）、`SQ = Equatable`、`SH = Hashable`（`_$sSH4hash4intoy…`）、`SZ = SignedInteger`（`_$sSZSzTb`）、`Sn = Range`（`_$sSn8containsySbxF`、`_$sSnyxGSls/SKs/Sks…Mc` 三条一致性）、`SN = ClosedRange`（`_$sSNyxGSksSxRzSZ6StrideRpzrlMc`）。

（一致性串里协议码后那一个 `s` = 模块 `Swift`，对照 `_$sSSs7CVarArg10FoundationMc`（String : CVarArg，声明在 Foundation）。）

---

## 二·补、附赠：`0x1002b5c40` 的 3 个直接调用点（补证 21 §八-3 的「上游」，部分闭合）

`rg -n '0x1002b5c40\b' full.asm` → **3 条，全是同步 `bl`**（不是 async 记录/`swift_task_create` 链）：

```text
1002b1158  bl 0x1002b5c40   (在 fn 0x1002b0c20..0x1002b1334, size 0x714 内)
1002b6c20  bl 0x1002b5c40   (在 fn 0x1002b6b54..0x1002b6c40, size 0xec 内)
1002ba6c0  bl 0x1002b5c40   (在 fn 0x1002ba140..0x1002ba81c, size 0x6dc 内)
```

**调用点 2 原文（fn `0x1002b6b54`，size 0xec，最短所以最清楚）**：

```text
1002b6b6c  mov  x0, #0x0
1002b6b70  bl   0x1002acb1c            ; BookTextSearchView 元数据
1002b6b74  ldrsw x8, [x0, #0x38]       ; ★ 字段 index 10（(0x38-0x10)/4）= _inputDraft
1002b6b78  add  x8, x19, x8
1002b6b7c  ldp  x9, x8, [x8]           ; 取该 State 的 16 B
1002b6b80  stp  x9, x8, [sp, #0x10]
1002b6b84..1002b6b94  lazyGetMeta(cache 0x100b787c0, typeref 0x100987bf0)
1002b6b98  add  x8, sp, #0x8           ; sret
1002b6b9c  add  x20, sp, #0x10         ; self = State 存储
1002b6ba0  bl   0x1009740e4            ; State.wrappedValue.getter
1002b6ba4  ldr  x21, [sp, #0x8]        ; 取回 1 个字（引用）
1002b6ba8..b0  adrp x0,0x100987000 / add x0,x0,#0xbf8 / bl 0x100976e98  ; swift_getKeyPath
1002b6be4..bf0  Observation.Registrar.access(_:keyPath:)（0x100972b48）
1002b6bfc  ldp  x20, x22, [x21, #0x10] ; 从该对象 +0x10 起取 2 个字
1002b6c04  bl   0x100976d18            ; swift_bridgeObjectRetain(x22)
1002b6c0c  bl   0x100977030            ; swift_release(x21)
1002b6c10  mov  x0, x20
1002b6c14  mov  x1, x22
1002b6c18  mov  w2, #0x1
1002b6c20  bl   0x1002b5c40            ; ★ 调用
```

- typeref `0x100987bf0` = `State< <01 → 0x1009da33c> >`，`desc_name(0x1009da33c) = (0x80010050, 'BookSearchInputDraft')` ⇒ 字段 #10 `_inputDraft: State<BookSearchInputDraft>`。
- 调用点 1（`0x1002b1158`）紧接 `1002b1144 bl 0x1009740f0`（`SwiftUI.State.wrappedValue.setter`）之后，传 `(x27, x26, w2 = 0)`；
- 调用点 3（`0x1002ba6c0`）与调用点 2 同形（Observation access + `ldp x20, x23, [x24, #0x10]` + `swift_bridgeObjectRetain`），传 `(x20, x23, w2 = 1)`。

**中文解释**：`0x1002b5c40` 是一个**同步函数**（入口不是 async、也没有 AF 记录），实参是「两字值（String 形态，被 `swift_bridgeObjectRetain` 保留）+ 一个 `w2` 开关（0 / 1）」，体内自己 `swift_task_create`（补证 21 A-3 已记）。⇒ 补证 21 §八-3 的「上游」答案：**3 个同步调用点，全部在 `BookTextSearchView` 的代码里**（其中一处紧跟「给 `@State` 赋值」之后，另两处跟在 `@Observable` 的 `Observation.Registrar.access` 之后）。`w2` 的语义本轮未定（0 / 1 两个取值，标未证实）。

---

## 三、更正

1. **更正补证 21 §六-1 的字段名**：那段「`self.book`（`@State var book: Book?`）取值 + nil 判定」应读作 **`_workingBook`**（`BookTextSearchView` 字段 #13，`State<Book?>`，`[x0,#0x44]` → index 13）。
   依据：FieldDescriptor `0x100aa7314`（父描述符 `0x1009da400` = `BookTextSearchView`）第 13 条名字串 = `_workingBook`，类型串 `0x100a5d348` = `State<Book?>`；第 0 条名字串 = `book`，类型串 `0x100a5d3e8` 开头 `02 bf af 0b 00`（Book）无 `Sg` ⇒ `book: Book`（非 Optional）。`book` 的旧读法来自「字段号没落到描述符上」。
2. **补证 21 §八-1 闭合**：arg3 源码类型 = **`[TextBlock]`**（§一）；「是 `Book.pages`/`Book.textBlocks` 这类数组还是某个分页结果结构」二选一，取 **`[TextBlock]`**，且它是 `BookTextSearchView` 的 `@State`（`_workingTextBlocks`）派生值，**不是** `Book` 的字段。
3. **补证 21 §八-2 闭合**：`_$sSayxGSksMc` = `Array : RandomAccessCollection`（§二）；同族 6 串全部定名（§二 B-4）。补证 21 里「它是 `ForEach.init` 唯一的 Data 见证表…标为推断」的推断，现在升级为**结论**。
4. **补证 21 §八-4 附带解释（非更正，含推断）**：`0x1002b8ff4` 丢弃 `x1/x2` 的原因——`0x1002c30a8` 传给它的 `x1/x2` 来自捕获 #1（`box+0x10` 的 16 B，**恒 0**，`stp xzr, xzr` 写入），是恒零的死值，所以不需要保存（**事实层**）。`0x10020dd28` 里同一对字按「对象 + 伴随字」消费并以 `cbz` 判空、非零走 `swift_getObjectType` + `unownedExecutor` ⇒ **推断**它是 `isolated (any Actor)?` isolation 槽（标未证实）。「为何还要 mov 一遍」属代码生成细节，未逐条核对。

---

## 四、未证实 / 待验证

- **A.（补证 21 §八-3）`0x1002b5c40` 的上游**：**已找到全部 3 个直接调用点（§二·补）**，都是同步 `bl`（`0x1002b1158` / `0x1002b6c20` / `0x1002ba6c0`），所以它不是 async 记录链起起来的（与 `r256_rel32.py 0x1002b5c40` = 0 命中一致）。
  **仍未证实**：① `0x1002b5c40` 第 3 个参数 `w2`（调用点 1 传 0，调用点 2/3 传 1）的语义；② 3 个调用点各自所属函数的源码身份（调用点 2 的 fn `0x1002b6b54` 已确认读 `_inputDraft: State<BookSearchInputDraft>`；调用点 1 的 fn `0x1002b0c20` 紧跟 `State.wrappedValue.setter`；调用点 3 的 fn `0x1002ba140` 与调用点 2 同形）——三者是「按钮 action / onSubmit / onChange 闭包」中的哪一个，未定。
- **B.** 捕获 #3 = `(ctx+0x68, ctx+0x70)`（被调侧当 `x1:x2` = 「needle String」）的**上游取值**本轮未追：它来自 `0x1002b87d4` 自己 async 上下文的 `+0x68/+0x70`，需回到 `0x1002b8738` 的 async 入口看 `x4/x5` 是从哪个调用点的哪两个寄存器写进来的（补证 21 A-2 只记到 `0x1002b8738` 的「x3→ctx+0x60, x4/x5→ctx+0x68」）。**下一步建议**：dump `0x1002b8738..0x1002b87d4` 全文 + 找 `0x1002b8738` 的调用点（`0x1002c2ee4 b 0x1002b8738` 那一条已知，回看 `0x1002c2e38` 的 `x1..x5` 来自哪里）。
- **C.** 补充：`0x1002230b8` 里 `add x9, x8, #0x20`（元素区起点常量 0x20）与 `_ContiguousArrayStorage` 头部字节数的对应关系未在镜像内证实（未找到「建一个 `[TextBlock]` 数组」的分配点来比 size 常量）。只按指令事实记录：`count @ +0x10`、元素区 `+ alignUp(0x20, align)`。
- **D.** `0x10020dd28` 的准确源码身份（`Task.init` 还是 `Task.detached` 还是 `_Concurrency` 的某个特化）未定名：它体内两次 `bl swift_task_create`，且从 `x8 = [x0+0x10]`（state dump）分叉；本轮只用到「它就是以 box 为 context 起 Task」这一事实。
- **E.** `TextBlock` 的字段 #3 / #4 名字（区间判据用的两个）本轮未取名（`r264_fields.py 1009d8ecc` 可解得，留给下一轮或按需）。
- **F.** 捕获 #1（`box+0x10` 的恒零 16 B）是 `isolated (any Actor)?` isolation 槽的**推断**未证实（依据只有 `0x10020dd28` 的 `cbz` + `swift_getObjectType` + `unownedExecutor` 三处消费形状）。

---

## 五、附：脚本与扫描原文

**本轮新增脚本（`/tmp/txtr/`）**
- `r264_vwt.py <cache_slot>`：cache 槽 → 静态元数据 → VWT（size@0x40 / stride@0x48 / flags@0x50）。
- `r264_fields.py <type_desc>`：结构体描述符 → FieldDescriptor → 25 条字段名 + 类型串原始 hex。
- `r264_mn.py <name_addr>`：解带符号引用（`01/02` + rel32）的 mangled 类型串。
- 中间产物：`r264_adrp987.txt`（`rg -A4 'adrp xN, 0x100987000' full.asm`，4869 行）、`r264_2230b8.txt`（`python3 r261_dump.py fn 1002230b8`，184 行）。

**校准（本轮踩坑，留给下一轮）**
- `python3 r261_dump.py rg <lo> <hi>` **本机被 OOM 杀掉**（`exit code 137`，它会把 `r261_lineidx.pkl`(12 MB) + `r261_lineaddr.pkl`(17 MB) 两个 pickle 全加载成 Python 列表）；短区间一律改用 `r260_dump.py <lo> <hi>`（流式 rg，稳定）。`r261_dump.py fn <addr>` 本轮也跑过一次成功（1 个函数），但不是稳的路径。
- `rg -U`（multiline）对 101 MB full.asm 可用：本轮用它统计 `add x?,x?,#0x??` + `bic` 两行模板的常量分布（#0x20 924 次 / #0x10 720 次 / #0x18 80 次），说明「值区起点 0x20」是这个工具链最常用的常量；未据此下任何结论。

**关键扫描/解码输出原文**

```text
# 记录 0x100987c50（0x1002c30a8 的 AF 记录）与邻居
0x100987c28  10 0b 93 ff 10 01 00 00  rel=-7140592 -> 0x1002b8738  aux=0x110
0x100987c30  08 b2 93 ff 20 00 00 00  rel=-7097848 -> 0x1002c2e38  aux=0x20
0x100987c48  ac 13 93 ff 40 00 00 00  rel=-7138388 -> 0x1002b8ff4  aux=0x40
0x100987c50  58 b4 93 ff 20 00 00 00  rel=-7097256 -> 0x1002c30a8  aux=0x20   ← 本轮
0x100987c58  fc 13 93 ff 30 00 00 00  rel=-7138308 -> 0x1002b9054  aux=0x30
0x100987c60  08 b5 93 ff 20 00 00 00  rel=-7097080 -> 0x1002c3168  aux=0x20   ← withTaskCancellationHandler 的 operation 闭包记录

# typeref 解码（r251_typeref.py）
0x100987c40 -> 0x100a298e2 len=18  02 85 27 0f 00 79 53 61 79 02 f4 ea 0e 00 47 53 67 47
    <02 0x100b1c068 _$s7SwiftUI5StateVMn>ySay<02 0x100b183e0 0x1009d8ecc>GSgG

# 描述符定名（r172_symref.desc_name）
0x1009d8ecc (65617, 'TextBlock')
0x1009d8f2c (65617, 'Book')
0x1009d9214 (65617, 'BookTextSearchResult')
0x1009da400 (65617, 'BookTextSearchView')

# GOT 槽（r172_symref.slot_decode）
0x100b1cb68 -> ('bind', '_$sSayxGSksMc')
0x100b1cb60 -> ('bind', '_$sSayxGSesSeRzlMc')

# stubmap 点名（本轮核对）
0x100976ca0 swift_allocObject    0x1009770cc swift_task_create   0x1009770c0 swift_task_alloc
0x1009770d8 swift_task_dealloc   0x100977030 swift_release       0x100977048 swift_retain
0x100976d18 swift_bridgeObjectRetain                             0x1009740e4 $s7SwiftUI5StateV12wrappedValuexvg
0x100975eb4 $ss27withTaskCancellationHandler9operation8onCancel9isolation…lF
0x100975068 $sScP13userInitiatedScPvgZ（TaskPriority.userInitiated）
0x100975050 $sScM6sharedScMvgZ（MainActor.shared）
0x100975008 $sScA15unownedExecutorScevgTj
0x100976f64 swift_getWitnessTable
```
