# 静页阅读反汇编取证 · TXT 分页 补证33

（第 388 轮，脚本前缀 `r388c_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证32.md` §四 未证实 1–4。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`，vaddr = 0x100000000 + fileoff；函数边界只取 `r176_fstarts.json`；全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344，含 r308 回补 ret，地址列冒号后带空格）。）

## 方法

- `r326_dump.py <lo> <hi>` 取区间反汇编（含符号化 bl 目标）；`r383c_relref.py` 扫全镜像 rel32 引用；`r370_adrpx.json` 查 adrp+add 目标；`r310_findptr.py` 扫指针表；`r369_callgraph.py callers` 反查 `bl`；`r371_who.py` 查 rebase 槽；`r176_fstarts.json` 定函数边界。
- 符号名口径：`r368_stubmap.json` / `r358_binds.json` / `r361_name.py`。
- 每条结论按「地址 + 指令/字节原文 + 中文解释」给出，闭合 / 强推断 / 未证实分节。

（本报告在 388 轮开工 10 分钟内建草稿，此后每条结论一经确定即以 file_edit 追加；§一 为汇总表，§二 为逐条证据，§三 更正，§四 未证实，§五 脚本清单。）

## 一、结论汇总

| 补证32 §四 编号 | 本轮结论 |
|---|---|
| 1 `0x1002b0b54` 触发者 | **闭合**：= SwiftUI `.onAppear(perform:)` 的 action 闭包。闭包值由 View body `0x1002ada84` 在 `0x1002ae3b0..0x1002ae3b8` 构造（thunk `0x1002c16c4` → 通用跳板 `0x1000c0bfc` → `0x1002b0b54`），写入 **`ModifiedContent<…, _AppearanceActionModifier>` 的 `modifier` 字段（FOV 下标 1，`ldrsw [md,#0x24]`）**，32B 值 = `Optional<() -> Void>`(some) + 16B 全 0(.none)。（§2-1） |
| 2 `0x1002b8738` 发起者 | **闭合**：`0x2b8738` 的**唯一 b/bl 入口 = `0x1002c2ee4 b 0x1002b8738`**（在 fn `0x1002c2e38` 内）。`0x1002c2e38` 是一枚**异步闭包 partial-apply 跳板**（读出捕获的 `self` → 以 word1=0x110 调 `swift_task_alloc` → 重排实参 → 尾调 `0x1002b8738`），其自身由 **AFP 记录 `0x100987c30`**（ctx 0x20）启动；该记录的唯一物化点 = **`0x1002b5f7c`（fn `0x1002b5c40`）**，与 `0x1002b5f90 bl 0x1000c8334`（Task 创建助手）配成一次 `Task { }` 创建。父函数 `0x1002b5c40` = **「按当前查询词发起检索」**（trim `whitespacesAndNewlines` → 写 6 处 State → 起 Task），3 个 `bl` 调用者：`0x1002b1158`(fn `0x1002b0c20`，即 `.onAppear` 那条链) / `0x1002b6c20`(fn `0x1002b6b54`) / `0x1002ba6c0`(fn `0x1002ba140` 段5 的成功后重搜)。补证32 三个探针**漏掉的原因 = 入口是 `b`（尾调）不是 `bl`**，`r369_callgraph` 只建 BL 边。（§2-2） |
| 3 段5 `0x1002ba294..0x1002ba458` 可达性 | **部分闭合 / 结论翻转**：该区间**没有任何 b/bl/b.cond/tbz/tbnz 跳入源**（全镜像扫描 = 0），唯一入口是 **`0x1002ba290 cbz x21, 0x1002ba45c` 的直落（fall-through）**。而 x21 = `[sp,#0x8]`，由 `0x1002ba164 ldr x8,[x22,#0x1b0]` / `0x1002ba168 str x8,[sp,#0x8]` 灌入 = **段4 写过的「错误槽」**。⇒ 它是「`if error != nil`」的**真守卫块**（CFG 可达，不是编译器死代码）；只有在错误槽 ≠ 0 时才会直落进入。由于段4 `0x1002ba118 cbz x20` 已把错误分支分派给段6（成功路径里该槽恒 0），运行期恒走 `cbz` 跳走 → **实际上不执行**（§2-3） |
| 4 `0x1002c26b0` 的 `onChange(of:)` 观察值 | **部分闭合**：`0x1002ae844 mov w1,#0x0` ⇒ **`initial: false` 闭合**；闭包 = `x2=0x1002c26b0`、`x3=x19`（上下文）。观察值 V 以 **x4/x5 两个字（≥16B，非 1 字节 Bool）** 传入（`0x1002ae84c ldur x21,[x29,#-0xf8]` / `0x1002ae850 mov x4,x21` / `0x1002ae854 mov x5,x20`），故**不是** `_searchViewIsVisible`/`_searchFocused` 这类 `State<Bool>`；`x6=x22`（`0x1002ae810 bl 0x100976ed4 swift_getOpaqueTypeConformance2` 结果）、`x7`（`0x100026200` lazyWitnessTable 结果）= 泛型见证。**具体 State 字段名未定**（`[x29-0xf8]` 槽在本 fn 的 929 行 dump 内找不到写点）→ §四-2 |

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

### 2-2 补证32 §四-2：`0x1002b8738` 的发起者闭环（`.onAppear → 0x1002b5c40 → Task(0x100987c30) → 0x1002c2e38 → b 0x1002b8738`）

**（a）为什么补证32 找不到「创建者」**：`0x1002b8738` 的真正入口是**尾调 `b`**，`r369_callgraph` 只建 `bl` 边所以报 0。新脚本 `r388c_bltgt.py`（覆盖 `b` / `bl` / `b.cond` / `tbz`，命中目标型查询）：

```
$ python3 r388c_bltgt.py 1002b8738 1002b87d4
== target 0x1002b8738
   0x1002c2ee4  b      fn 0x1002c2e38
   total 1
== target 0x1002b87d4
   total 0
```

**（b）跳板 `0x1002c2e38`（44 指令，`0x1002c2e38..0x1002c2ee8`）= 异步闭包的 partial-apply 转发器**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002c2e38` | `orr x29, x29, #0x1000000000000000` | **swiftasync 帧标记**（异步函数指纹） |
| `1002c2e58` | `mov x19, x0` | x19 = 传入的 async 上下文 |
| `1002c2e5c..e60` | `mov x0,#0x0` / `bl 0x1002acb1c` | BookTextSearchView 元数据 |
| `1002c2e64..e70` | `ldur x8,[x0,#-0x8]` / `ldrb w9,[x8,#0x50]` / `add x10,w9,#0x20` / `bic x26,x10,x9` | w9 = alignMask；**x26 = alignUp(0x20, align)** = 0x20（注意基数是 **0x20** 而非 0x10 ⇒ 这是两字头的闭包盒） |
| `1002c2e74..e80` | `ldr x8,[x8,#0x40]` / `add x8,x8,x26` / `add x8,x8,#7` / `and x8,x8,#~7` | 捕获区偏移 = alignUp(sizeof(self)+0x20, 8) |
| `1002c2e84` | `ldp x21, x23, [x20, #0x10]` | **x20 = 闭包盒**；捕获 #1/#2 在 `box+0x10`（各 1 字） |
| `1002c2e88..e8c` | `add x8, x20, x8` / `ldp x24, x25, [x8]` | 捕获 #3/#4 在 self 之后 |
| `1002c2e90..e94` | `adrp x8,0x100987000` / **`ldr w0, [x8, #0xc2c]`** | **读 AFP 记录 `0x100987c28` 的 word1（= 0x110）** ⇒ async 上下文尺寸（任务书 359 起规则：「AF 记录 word1 直接被 `ldr w0,[rec,#4]` 喂 `swift_task_alloc`」） |
| `1002c2e98` | `bl 0x1009770c0` | `swift_task_alloc(0x110)`（x0 返回值 → 亦存入 `[x22,#0x10]`） |
| `1002c2ea4..eac` | `adrp x9,0x1000c6000` / `add x9,x9,#0x3ac` / `stp x22, x9, [x0]` | 帧头 `{asyncCtx=x22, resumeFn=0x1000c63ac}`（= 该子任务的续体分派器） |
| `1002c2eb0` | `add x3, x20, x26` | **x3 = box + alignUp(0x20, align) = &self** |
| `1002c2eb4..ec8` | `mov x0,x19` / `mov x1,x21` / `mov x2,x23` / `mov x4,x24` / `mov x5,x25` | 实参重排：(x0=ctx, x1,x2=捕获#1/#2, **x3=self**, x4,x5=捕获#3/#4) |
| `1002c2ee4` | **`b 0x1002b8738`** | 尾调真正的 @MainActor async 体 |

对照 `0x1002b8738` 的入口（39 指令）：`1002b8750 stp x4, x5, [x22, #0x68]` / `1002b8754 str x3, [x22, #0x60]` —— 正好把 **x3(self)、x4、x5** 存进 async 上下文（x1/x2 未被使用 ⇒ 捕获 #1/#2 在该函数里是死值，属泛型闭包签名残留）。`1002b875c bl 0x10097505c`(`$sScMMa`) / `1002b8774 bl 0x100975050`(`MainActor.shared`) / `1002b8794 bl 0x100026200`(lazyWitnessTable) / `1002b87a4 bl 0x100975008`(`Actor.unownedExecutor`) ⇒ **入口是标准「@MainActor async」序言**，`1002b87d0 b 0x100977114`(`swift_task_switch`) 的 resume = `0x1002b87d4`（= 补证32 §2-4 已闭合的「提交编辑」主体）。

**（c）谁创建了这个 Task：fn `0x1002b5c40` 的 `0x1002b5f78..0x1002b5f90`**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b5f44..f54` | `adrp x0,0x100b2b000` / `add x0,x0,#0x2f8` / `add x1, x25, #0x10` / `orr x2, x8, #7` / `bl 0x100976ca0` | `swift_allocObject(0x100b2b2f8, 0x10+captureArea, alignMask\|7)` → **x24 = 闭包盒** |
| `1002b5f5c` | `stp x20, x19, [x0, #0x10]` | 捕获 #1/#2 |
| `1002b5f60..f6c` | `add x1, x0, x22` / `mov x0,x26` / `mov x2,x21` / `bl 0x10002962c` | `initializeWithCopy(dst=box+alignUp(0x20,align), src=&self, md=BookTextSearchView)` ⇒ **self 拷进盒** |
| `1002b5f70..f74` | `add x8, x24, x25` / `stp x28, x27, [x8]` | 捕获 #3/#4 |
| `1002b5f78..f7c` | `adrp x3,0x100987000` / **`add x3, x3, #0xc30`** | **x3 = AFP 记录 `0x100987c30` → `0x1002c2e38`（word1 = 0x20 = 该 slot 的初始上下文尺寸）** |
| `1002b5f80..f8c` | `mov x0,#0` / `mov x1,#0` / `mov x2, x23` / `mov x4, x24` | flags=0、priority=0、x2=x23、**x4=闭包盒**（与 `0x10020dd28`「子任务发射器」同一套实参形态） |
| `1002b5f90` | `bl 0x1000c8334` | **Task 创建助手**（0x29c B，内部 `$sScPMa`(TaskPriority) / `$sScP8rawValues` / `swift_getObjectType` / `$sScA15unownedExecutor` —— 即「`Task { }` / `Task.detached` 的初始化 + 隔离域判定」） |

**（d）父函数 `0x1002b5c40` 的语义与调用链**（287 指令，`0x1002b5c40..0x1002b60bc`）

- `r369_blprof 1002b5c40 1002b60bc` 的关键目标：`CharacterSet`(0x1002b5cf0) → `CharacterSet.whitespacesAndNewlines`(0x1002b5d98) → **`String.trimmingCharacters(in:)`**(0x1002b5db4)、`State.wrappedValue.getter`(0x1002b5d58)、**`Task.cancel()`**(0x1002b5d84)、`State.wrappedValue.setter` ×6、`$sScPMa`(0x1002b5eb4)、`swift_allocObject`(0x1002b5f54)、`0x1000c8334`(0x1002b5f90)。
- 读/写的 State 字段（`ldrsw x8,[x21,#off]`，非泛型 BookTextSearchView FOV：index=(off−0x10)/4）：`#0x54`→**17**、`#0x5c`→**19**、`#0x60`→**20**、`#0x4c`→**15**、`#0x40`→**12**。
- 其中 `State` 类型记录解码（`r388c_mn.py`）：`0x10097be80` → **`State<Task<(), Never>?>`**（= 保存中的任务句柄，`0x1002b5d58` 读取、同函数内 `Task.cancel()` 取消）；`0x10097bf50` → **`State<String>`**（`0x1002b5e24` 写回 trim 后的串）；`0x10097be70` → `State<Bool>`（2 处写，`0x1002b5e6c`/`0x1002b5eac`）；`0x100987c38` → **`State<[T]>`**（`0x1002b5ff0` 写，T = GOT 0x100b1c2d4 所绑定类型）。
- **调用者（3 处，`r388c_bltgt` / `r369_callgraph` 一致）**：
  - `0x1002b1158`（fn `0x1002b0c20` = 补证32 §2-4 的「注入初始查询并检索」）——它由 `0x1002b0b54`（`.onAppear`）与 `0x1002c26b0`（`.onChange` 闭包）调用；
  - `0x1002b6c20`（fn `0x1002b6b54`）；
  - `0x1002ba6c0`（fn `0x1002ba140` = 段5 成功续体，即补证32 的「B 路重搜」）。

⇒ **父函数语义 = 「以当前编辑/查询文本发起一次检索/应用」**（trim → 取消旧任务 → 置标志 → 清结果 → 起 `Task`），**它是 `.onAppear`（0x1002b0b54）→ 0x1002b0c20 → 0x1002b5c40 → Task 这条链上的第三环**。

**（e）微笑点：同一批 AFP 记录的引用图（`r388c_adrp3.py` 0-hit 结果）**：`0x100987c28`（→0x1002b8738）**全镜像 0 引用**（stride-1 rel32 扫描亦 0），`0x100987c48`（→0x1002b8ff4）同样 0 引用 —— 因为它们分别被跳板 `0x1002c2e38`（读 word1=0x110）与 `0x1002b87d4` 的 `0x100987c50` 链**间接**消费；`0x100987c30` 的引用点 `0x1002b5f7c` 是唯一直接引用（于是「发起者」问题只在 `0x1002b5c40` 一处闭合）。另：`0x2b8738` 还出现在 `__swift5_as_entry` 第 138 项（`0x100ac7cb8`，与 139/140 项 `0x1002b8ff4`/`0x1002b9054` 相邻；该表 772 项 = LLVM `AsyncEntryReturnMetadataPass` 的 async 入口表，无代码 xref）与 `__eh_frame`（`0x100aef29c`）。

### 2-3 补证32 §四-3：段5 `0x1002ba294..0x1002ba458` 的可达性**

**（a）全镜像分支源扫描（`b`/`bl`/`b.cond`/`tbz`/`tbnz`，命中目标落在区间内）**：

```
whole-image branch sources into [0x1002ba294, 0x1002ba458): 0
tbz/tbnz into range: 0
```

⇒ 区间内**没有任何跳转入口**（既无 `bl` 调用，也无条件/无条件跳转），唯一可能入口是**直落**。

**（b）直落点**：

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ba288` | `ldr x21, [sp, #0x8]` | 取守卫值 |
| `1002ba28c` | `blr x9` | 值见证调用（x9 来自 `0x1002ba280 ldp x9, x20, [x8]`） |
| `1002ba290` | **`cbz x21, 0x1002ba45c`** | x21 == 0 → 跳到 0x1002ba45c；**x21 != 0 → 直落 0x1002ba294**（即错误副本块） |
| `1002ba164..168` | `ldr x8, [x22, #0x1b0]` / `str x8, [sp, #0x8]` | **守卫值来源 = async 上下文槽 `0x1b0`**（本函数入口处灌入；`[sp,#0x8]` 全函数只此一处写） |

**（c）结论**：`0x1002ba294..0x1002ba458` 是 **`if (errorSlot != nil)` 的 catch 副本块**（块内 `0x1002ba29c bl 0x100249cf8` = 错误对象构造、`0x1002ba380/3f0 bl 0x10019c810` = 双语本地化文案、`0x1002ba43c bl 0x1009740f0` = State setter、`0x1002ba3a0 b 0x1002ba74c` 汇入公共尾段；块内两条 `b.cond` 的出边 `0x1002c1a28` / `0x1002bb1b4` 都跳到**别的函数**，属冷路径外提）。

- **不是编译器死代码**：CFG 上由 `0x1002ba290 cbz` 直落可达，编译器是照「`error` 变量再判一次非空」生成的。
- **运行期不可达**：槽 `0x1b0` 的写点是段4 的 `0x1002ba104 str x20, [x19, #0x1b0]`，而段4 紧接着用 `0x1002ba118 cbz x20, 0x1002ba128` 把「x20 != 0（有错误）」分派给段6 ⇒ 进入段5 时该槽恒为 0 ⇒ `0x1002ba290 cbz` 恒跳 `0x1002ba45c`。

⇒ **补证32 §四-3 的疑问（「是否只有某类型转换分支能进 / 是否编译器不可达副本」）裁定为：入口是「错误槽非空」这一条件守卫的直落，形式上可达、实跑恒不进入；不是类型转换分支**。此条从「未证实」降为「**闭合（静态可达、运行期恒不取）**」，仅「为何 LLVM 未删掉该守卫」属编译器行为解释（不再追）。

### 2-4 补证32 §四-4：`0x1002c26b0` 的 `onChange(of:initial:_:)` 实参（部分闭合）

调用点（在 View body `0x1002ada84` 尾部）：

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ae810` | `bl 0x100976ed4` | `swift_getOpaqueTypeConformance2` → x22（= `x6` 实参） |
| `1002ae818..82c` | `adrp x0,0x100b6e000` / `add x0,x0,#0x340` / `ldr x2,[0x100b1c750]` / `mov x1,x21` / `bl 0x100026200` | lazyWitnessTable → x7 实参 |
| `1002ae834..838` | `adrp x2,0x1002c2000` / `add x2, x2, #0x6b0` | **x2 = `0x1002c26b0`（闭包体）** |
| `1002ae83c` | `add x0, x23, x28` | x0 = 视图值（被修饰的 self） |
| `1002ae844` | **`mov w1, #0x0`** | **`initial: false`（闭合）** |
| `1002ae848` | `mov x3, x19` | x3 = 闭包上下文（`0x1002c26b0` 从 `x20`/盒取 `self`） |
| `1002ae84c..850` | `ldur x21, [x29, #-0xf8]` / **`mov x4, x21`** | **观察值 V 的第一个字** |
| `1002ae854` | **`mov x5, x20`** | **观察值 V 的第二个字** |
| `1002ae858` | `mov x6, x22` | V 的 opaque 一致性见证 |
| `1002ae860` | `bl 0x100973f64` | `$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lF` |

推断（**强推断**，依据 = 实参形态）：V 以 **两个字（8+8=16 B）寄存器值** 传入 ⇒ sizeof(V) ≤ 16 且 > 8；**排除** `State<Bool>`（1B，会走 `w4`）⇒ 观察值**不是** `_searchViewIsVisible`(字段 24) / `_searchFocused`(字段 9)。候选（按 16B 宽度 + 「onChange 里重新调 `0x1002b0c20` 注入初始查询并检索」这一动作）：`State<String>` 的 wrappedValue（查询串，16B）或 `State<String?>`（16B）。**未证实**：`x4` 的来源槽 `[x29,#-0xf8]` 在本 fn 的 929 行全量 dump 内**找不到写点**（`rg '#-0xf8]'` 仅命中读点 0x1002ae84c；该 body 是带 `w22` 状态机的分段函数，`0x1002ae8a0 mov w22,#0x0; b 0x1002adf8c` 回边表明存在多入口），需按「分段 body 的所有入口」重放才能定槽值。已在 §四 列为唯一未证实项。

## 三、更正

1. **更正补证32 §四-2 的「AF 记录 `0x100987c28` 在代码中找不到引用」**：不是「没引用 ⇒ 无从判定发起者」。`0x100987c28` 确实**全镜像 0 引用**（本轮的 stride-1 rel32 + adrp/adrp+ldr/movz-movk 值跟踪扫描均 0），但它是被**跳板 `0x1002c2e38`** 以 `ldr w0,[0x100987c28+4]`（读 word1 = 0x110 上下文尺寸）消费的；真正**被物化**的是**上一枚记录 `0x100987c30`**（`0x1002b5f7c`）→ 该记录指向 `0x1002c2e38`，后者尾调 `0x1002b8738`。⇒ 「谁创建 Task」的答案是 `0x1002b5c40`（0x1002b5f78..f90，经 `0x1000c8334`），**不是** `swift_task_create` 直接调用点（本镜像的 Task 创建全部经 `0x1000c8334` / `0x10020dd28` 两个助手，无 `swift_task_create` 桩调用）。
2. **更正补证32（及任务书）「async 入口只能用 adrp+add / rel32 / rebase 定位」的方法学**：本轮实证 **async 函数入口可经 `b`（尾调）到达**，`r369_callgraph callers`（只建 BL 边）会漏报为 0；必须同时扫 `b`/`b.cond`（新脚本 `r388c_bltgt.py`）。同理「`0x1002b0b54` 无引用」的根因是 `adrp+add` 立即数（新脚本 `r388c_adrp2.py`/`r388c_adrp3.py`）。
3. **更正补证32 §四-3 的表述「静态看不可达」**：准确说法 = **静态可达（`cbz` 直落）、运行期恒不进入**；入口条件 = `[x22,#0x1b0]`（错误槽）非空，非类型转换分支，也不是编译器死代码副本。
4. **更正补证32 §2-4(c) 对 `0x1002b87d4` 所属 async 函数的定位**：其入口 `0x1002b8738` 的形参口径为 **(x0=async 上下文, x1/x2=死捕获, x3=self, x4/x5=另两个捕获)**（据 `0x1002c2e38` 的重排 + `0x1002b8750/8754` 的落槽），并非无参或 `(self)` 单参。

## 四、未证实

1. **`0x1002c26b0` 的 `onChange(of:)` 观察值具体字段**（补证32 §四-4 未完）：V = `(x4,x5)` 16B，`initial: false` 已闭合（`0x1002ae844`）。未定项 = `x4` 来源槽 `[x29,#-0xf8]` 的写点（本 fn 全量 dump 内无写点；该 body 有 `w22` 分段状态机多入口，需按入口重放）。下一步：用 `r384a_skel.py` 式的分段重放，或对 `0x1002ada84` 所有 `swift_task_switch`-式回边入口逐个 dump 到 `[x29-0xf8]`。
2. **`_AppearanceActionModifier` 两字段的「出现/消失」次序**：强推断（类型名 + 两闭包体动作语义），SwiftUI 接口源码不在本机。
3. **`0x1002b5c40` 为何同时被 `0x1002b6b54` 调用**（第三个调用者语义未读）：不影响 `0x1002b8738` 的发起者结论。

## 五、脚本清单（本轮新增，均在 `/tmp/txtr/`，前缀 `r388c_`）

| 脚本 / 产物 | 作用 | 关键输出 |
|---|---|---|
| `r388c_adrptgt.py <target…>` | **新增**：全镜像「地址物化」扫描（`adrp+add` / `adrp+ldr` / `adr` / `b` / `bl`；一次 70 s） | `0x1002b0b54` ← `0x1002c16d0 add`（fn `0x1002c16c4`） |
| `r388c_adrp2.py <target…>` | **新增**：只扫 target 所在页的 adrp，前瞻 80 指令 + 寄存器失效，支持 `add (sh)` / `ldr` / `adr`（3 s） | `0x100987c50` ← `0x1002b8a8c`；`0x100987c30` ← `0x1002b5f7c`；`0x100987c28/100987c48` = 0 |
| `r388c_adrp3.py <target…>` | **新增**：带值跟踪（adrp → add/sub imm → add reg → ldr → movz/movk 常量）的物化扫描，窗 120 指令 | 复核 `0x100987c28/100987c30/100987c50` 等同一结论 |
| `r388c_bltgt.py <target…>` | **新增**：`b` / `bl` / `b.cond`（imm26/imm19）命中目标扫描，弥补 `r369_callgraph` 只建 BL 边的缺口 | `0x1002b8738` ← `0x1002c2ee4 b`（fn `0x1002c2e38`）；`0x1002b5c40` ← 3 个 `bl` |
| `r388c_mn.py <record…>` | **新增**：解码 `0x1000260c8` 型 mangled-name 记录（`[i32 rel32][u32 len]`），展开串内 `\x02 <rel32>` 间接符号引用 → `r358_binds.json` 取名 | `0x10097be80→State<Task<(),Never>?>`、`0x10097bf50→State<String>`、`0x100987b88→ModifiedContent<…,_AppearanceActionModifier>`、`0x100987b80→…（无该修饰符）` |
| `r388c_mn_out.txt` / `r388c_mn_b90.txt` | 两枚 View 类型 mangled 名展开结果（3232 / 3200 字符） | §2-1(f) |
| `r388c_body_ada84.txt` | fn `0x1002ada84` 全量 dump（929 行） | §2-1(d)(e)、§2-4 |
| `r388c_f_b5c40.txt` | fn `0x1002b5c40` 全量 dump（287 行） | §2-2(d) 字段索引 |
| `r388c_f_ba140.txt` | fn `0x1002ba140`（段5）全量 dump（439 行） | §2-3 |
| 复用 `r326_dump.py` / `r380b_fn.py` / `r380b_states.py` / `r369_blprof.py` / `r369_callgraph.py` / `r383c_relref.py` / `r310_findptr.py` / `r371_who.py` / `r361_name.py` / `r358_binds.json` | 区间 dump / 函数边界 / State 站点 / bl 目标语义 / BL 反向查询 / rel32 / 指针 / rebase 槽 / 符号 | 见各节 |

复现命令：

```sh
cd /tmp/txtr
python3 r388c_adrptgt.py 1002b0b54
python3 r388c_adrp2.py 100987c28 100987c30 100987c48 100987c50
python3 r388c_bltgt.py 1002b8738 1002b5c40 1002ba140
python3 r388c_mn.py 100987b80 100987b88 100987b90 10097be70 10097be80 10097bf50 100987c38
python3 r326_dump.py 1002b0b54 1002b0bcc
python3 r326_dump.py 1002c16c4 1002c16d8
python3 r326_dump.py 1002ae328 1002ae440
python3 r326_dump.py 1002c2e38 1002c2ef0
python3 r326_dump.py 1002b8738 1002b87d4
python3 r326_dump.py 1002b5f40 1002b5fdc
python3 r326_dump.py 1002ba140 1002ba2a4
```

