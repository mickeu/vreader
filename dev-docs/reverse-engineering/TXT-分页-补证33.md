# 静页阅读反汇编取证 · TXT 分页 补证33

（第 388 轮，脚本前缀 `r388c_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证32.md` §四 未证实 1–4。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`，vaddr = 0x100000000 + fileoff；函数边界只取 `r176_fstarts.json`；全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344，含 r308 回补 ret，地址列冒号后带空格）。）

## 方法

- `r326_dump.py <lo> <hi>` 取区间反汇编（含符号化 bl 目标）；`r383c_relref.py` 扫全镜像 rel32 引用；`r370_adrpx.json` 查 adrp+add 目标；`r310_findptr.py` 扫指针表；`r369_callgraph.py callers` 反查 `bl`；`r371_who.py` 查 rebase 槽；`r176_fstarts.json` 定函数边界。
- 符号名口径：`r368_stubmap.json` / `r358_binds.json` / `r361_name.py`。
- 每条结论按「地址 + 指令/字节原文 + 中文解释」给出，闭合 / 强推断 / 未证实分节。

（草稿建立于 388 轮开工 10 分钟内，后续逐条 file_edit 追加。）

## 一、结论汇总（待补全，逐条追加）

| 补证32 §四 编号 | 本轮结论 |
|---|---|
| 1 `0x1002b0b54` 触发者 | **闭合**：= SwiftUI `.onAppear(perform:)` 的 action 闭包。闭包值由 View body `0x1002ada84` 在 `0x1002ae3b0..0x1002ae3b8` 构造（thunk `0x1002c16c4` → 通用跳板 `0x1000c0bfc` → `0x1002b0b54`），写入 **`ModifiedContent<…, _AppearanceActionModifier>` 的 `modifier` 字段（FOV 下标 1，`ldrsw [md,#0x24]`）**，32B 值 = `Optional<() -> Void>`(some) + 16B 全 0(.none)。（§2-1） |
| 2/3/4 | 追加中 |

## 二、逐条证据

### 2-1 补证32 §四-1：`0x1002b0b54` 的触发者 = `.onAppear(perform:)` 闭包，闭合

**（a）为什么补证32 的三个探针全空**：`0x1002b0b54` 既无 `bl` 调用者、无 rebase 数据槽、无 rel32 引用 —— 因为它的地址**只用 `adrp+add` 立即数**算出来（一次），落在 thunk `0x1002c16c4`。三个探针分别查 rel32 / rebase / bl，恰好都不覆盖 adrp+add。新脚本 `r388c_adrptgt.py`（见 §五）一次扫全镜像：

```
$ python3 r388c_adrptgt.py 1002b0b54
== target 0x1002b0b54
   0x1002c16d0  add    adrp@0x1002c16cc  in fn 0x1002c16c4
   total 1
```

**（b）thunk `0x1002c16c4`（5 指令，`r176_fstarts` 边界 `0x1002c16c4..0x1002c16d8`）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002c16c4` | `adrp x0, 0x1002ac000` | 页基 |
| `1002c16c8` | `add x0, x0, #0xb1c` | x0 = `0x1002acb1c` = **BookTextSearchView 类型元数据访问器**（补证32 已定名） |
| `1002c16cc` | `adrp x1, 0x1002b0000` | 页基 |
| `1002c16d0` | `add x1, x1, #0xb54` | **x1 = `0x1002b0b54`（本函数的地址唯一物化点）** |
| `1002c16d4` | `b 0x1000c0bfc` | 尾调通用跳板（见 (c)） |

**（c）通用跳板 `0x1000c0bfc`（16 指令，`0x1000c0bfc..0x1000c0c3c`）= 「从闭包盒取捕获的 self 再尾调」**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1000c0c08` | `str x1, [sp, #0x8]` | 保存待调函数指针（= `0x1002b0b54`） |
| `1000c0c0c` | `mov x8, x0` | x8 = 元数据访问器（= `0x1002acb1c`） |
| `1000c0c10..c14` | `mov x0, #0x0` / `blr x8` | 取 BookTextSearchView 元数据 → x0 |
| `1000c0c18..c1c` | `ldur x8,[x0,#-0x8]` / `ldrb w8,[x8,#0x50]` | `md[-8]`=VWT，`VWT+0x50` = Flags 低字节 = **alignMask** |
| `1000c0c20..c24` | `add x9, x8, #0x10` / `bic x8, x9, x8` | `alignUp(0x10, align)`（与 `0x1002c26b0` 同型算法，补证32 §2-4 已录） |
| `1000c0c28` | `add x0, x20, x8` | **x0 = x20（swiftself = 闭包上下文盒）+ delta** ⇒ 取出捕获的 `self` |
| `1000c0c2c..c34` | `ldr x1,[sp,#0x8]` / 收栈 / `br x1` | 尾调 `0x1002b0b54(self)` |

⇒ `0x1002c16c4` 是一个 **「捕获 self 的零参闭包」thunk**：`{ self.someAction() }`，self = BookTextSearchView 结构值，被拷进闭包盒（见 (e)）。

**（d）谁把 `0x1002c16c4` 写进视图值：View body `0x1002ada84` 内 `0x1002ae3b0..0x1002ae3bc`**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ae378..380` | `sub x8,x29,#0x48` / `ldur x8,[x8,#-0x100]` / `ldr x8,[x8,#0x20]` | 取 VWT+0x20 = **initializeWithTake** 见证 |
| `1002ae384..388` | `sub x9,x29,#0x38` / `ldur x19,[x9,#-0x100]` | x19 = 栈上视图值缓冲（0x1002ade34 存入，长度 = 类型 A 的 `VWT+0x40 size` 对齐 16） |
| `1002ae39c` | `blr x8` | `initializeWithTake(dst=x19, src=x21, md)`：把**内层视图 B** 拷到 x19（ModifiedContent 的前缀布局） |
| `1002ae3a0..3a4` | `sub x8,x29,#0x58` / `ldur x8,[x8,#-0x100]` | md = **类型 A**（来自 `0x1002ade00 bl 0x1000260c8(0x100b78738, 0x100987b88)`） |
| `1002ae3a8` | `ldrsw x8, [x8, #0x24]` | **FOV 下标 1**（泛型 ModifiedContent，P=2 ⇒ 槽基址 = md+0x20；`+0x24` = 下标 1 = `modifier` 字段） |
| `1002ae3ac` | `add x8, x19, x8` | 定位 `modifier` 字段 |
| `1002ae3b0..3b4` | `adrp x9,0x1002c1000` / `add x9,x9,#0x6c4` | **x9 = `0x1002c16c4`（thunk）** |
| `1002ae3b8` | `stp x9, x20, [x8]` | **写 thick 闭包 `{fn=0x1002c16c4, ctx=x20}`**（x20 = 闭包盒，见 (e)）⇒ `Optional<() -> Void>.some` |
| `1002ae3bc` | `stp xzr, xzr, [x8, #0x10]` | 同结构第二字段 16B 全 0 = `Optional<() -> Void>.none` |

**（e）闭包盒 x20 的建立（`0x1002ae328..0x1002ae374`）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ae328..338` | `…ldur x8,[x8,#-0x100]` / `ldrb w24,[x8,#0x50]` / `add x8,w24,#0x10` / `bic x19, x8, x24` | w24 = BookTextSearchView 的 alignMask；**x19 = alignUp(0x10, align)** = 0x10 |
| `1002ae33c..344` | `adrp x0,0x100b2b000` / `add x0,x0,#0x230` / `ldur x8,[x29,#-0xc8]` | x0 = 盒堆元数据 `0x100b2b230`；`[x29-0xc8]` = BookTextSearchView **Size**（`0x1002adb04 ldr x12,[VWT+0x40]` 存入） |
| `1002ae348..350` | `add x1, x19, x8` / `orr x2, x24, #0x7` | 盒大小 = `0x10 + sizeof(BookTextSearchView)`；alignMask\|7 |
| `1002ae354` | `bl 0x100976ca0`（`swift_allocObject`） | → x20 = 闭包盒 |
| `1002ae35c..374` | `add x1, x0, x19` / `mov x0,x26` / `mov x2,x27` / `bl 0x10002962c` | x26 = 栈上 self 副本（`0x1002adb2c` 的 `[x29-0xe8]`），x27 = `0x1002acb1c`（元数据访问器）；**把 self 拷进盒内 `box+0x10`** |

⇒ 与跳板 (c) 的 `x0 = x20 + alignUp(0x10, align)` 严丝合缝：盒 +0x00 元数据、+0x08 引用计数、+0x10 捕获的 `self`。

**（f）被写入的是什么 SwiftUI 类型：`ModifiedContent<…, _AppearanceActionModifier>`**

`r388c_mn.py`（新，见 §五）解码 `0x1000260c8` 的 mangled-name 记录（`[i32 rel32][u32 len]`，串内 `\x02 <rel32>` = 间接符号引用 → GOT → `r358_binds.json` 取名）：

| 记录 | 长度 | 名字尾段（原文） |
|---|---|---|
| `0x100987b88`（= 类型 A，`0x1002ae3a4` 用的 md） | 709B | `…_Qo_<GOT 0x100b1b6c0 _$s7SwiftUI25_AppearanceActionModifierVMn>G` |
| `0x100987b80`（= 类型 B，`0x1002ae39c` 的 initializeWithTake 元数据） | 700B | `…_Qo_`（**没有** `_AppearanceActionModifier`） |
| `0x100987b90`（第二次写用的 md，槽 `[x29-0xd0]`） | 718B | `…_Qo_<GOT 0x100b1b6c0 _$s7SwiftUI25_AppearanceActionModifierVMn>GA102_G` |

⇒ **A = B + 一层 `_AppearanceActionModifier`**（A 比 B 恰多一个该修饰符），所以 `0x1002ae3b8` 写进去的正是 `_AppearanceActionModifier` 的值；两个 `Optional<() -> Void>` 字段（+0x00 / +0x10，各 16B）也正好吻合 32B 的写入宽度。

**（g）同一 body 里的第二份（对称证据）**：`0x1002ae42c..0x1002ae434` 以同一手法写 `ModifiedContent<…, _AppearanceActionModifier>`（类型 `0x100987b90`）的另一份：`1002ae428 stp xzr,xzr,[x8]`（字段 0 = .none）+ `1002ae434 stp x9,x20,[x8,#0x10]`（字段 1 = `.some`，x9 = `0x1002c1ddc`）。`0x1002c1ddc` 与 `0x1002c16c4` 逐指令同型（`adrp x0,0x1002ac000; add x0,#0xb1c` / `adrp x1,0x1002b1000; add x1,#0x334` / `b 0x1000c0bfc`）⇒ 尾调 **`0x1002b1334`**，`r369_blprof 1002b1334` 显示它写 1 个 State（`State.wrappedValue.setter` @`0x1002b1398`）、读 3 个 State，并在 `0x1002b13f4`/`0x1002b143c` 调 **`Task.cancel()`** 两次（`_$sScT6cancelyyF`）——即「消失时隐藏搜索视图并取消两个任务」的对称收尾。

**结论**：SwiftUI 的 `View.onAppear(perform:)` / `View.onDisappear(perform:)` 都产出 `ModifiedContent<Self, _AppearanceActionModifier>`，该修饰符带两个 `Optional<() -> Void>`（出现动作 / 消失动作）。`0x1002b0b54` 被写入**「字段 0 = .some」**（出现动作）位置，所以：

> **`0x1002b0b54` = `BookTextSearchView` body 里某个 `.onAppear { … }` 的闭包体**：出现时置 `_searchViewIsVisible = true` → 调 `0x1002b0c20`（注入初始查询并检索）→ 置 `_searchFocused = true`（补证32 §2-4 已录其体内三条动作）。**它不是 `.onChange` 也不是 `.task`**（同 body 的 `.onChange(of:initial:)` 闭包是 `0x1002c26b0`，形参不同、走 `bl 0x100973f64` 协议见证，与本次写入无关）。

标注：`_AppearanceActionModifier` 的「字段 0 = 出现 / 字段 1 = 消失」这一**次序**属**强推断**（依据：类型名语义 + 字段 0 的闭包体是「置可见/聚焦/注入并检索」= 出现动作，字段 1 的闭包体是「写 State + 两次 Task.cancel」= 消失动作；SwiftUI 的接口源码不在本机可查范围）。「`0x1002b0b54` 由 `_AppearanceActionModifier` 的出现闭包触发」本身 = **闭合**（(a)–(f) 全为指令级实据）。
