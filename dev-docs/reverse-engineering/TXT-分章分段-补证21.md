# TXT 分章分段 补证 21 —— 四条点名补证（闭包盒第二类型 / 调用方宿主 / 0x28B 结构 / 路径 A Task 结果类型）

> 目标（窄范围，只做 4 条）：
> ① 闭包盒「第二类型」= `0x1003d7444` 转发（补证20 §未证实-5）：确认 `0x1003e9c98` 那处调用把 `md(ReaderView)` 当「元数据」用还是别的（读 `0x1003e9c74..0x1003e9ccc` 对 x0 的消费），给结论与盒布局更新；
> ② 调用方 `0x1003575bc` 的宿主视图/函数（补证20 §未证实-2）：读所在 fstart / 调用者、看构造闭包盒时取 `[x19+0x14]、+0x8、+0x68、+0x20、+0x28、+0x18` 的 md 访问器（函数前部 `bl` 何型号 Ma）⇒ 定宿主类型；
> ③ 0x28 字节结构体类型（补证20 §未证实-4）：`0x100357d2c..0x100357d40` 里 `x8 = x23 + md 偏移 [x27,#0x58]`：读 x23/x27 来源与 md 访问器，解 `[md,#0x58]` 字段名/类型（用 desc 字段表）；
> ④ 路径 A 另一条 Task（`0x10020e944`，AF `0x10098cd28` ctxSize 32）结果类型 + `0x10035c9ac` 续体（补证20 §未证实-3）：读 `0x10035c688` 的参数 x2..x4，读 `0x10035c9ac` 续体 fstart 区间 dump ⇒ 给 Task<…> 的 Success 类型与语义。
>
> 证据基线：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，txt-reader 1.2.10）；
> 全量反汇编 `/tmp/txtr/full.asm`（pc=vaddr，上界 0x100977344，漏 ret 已回补 0xd65f03c0，地址列冒号后带空格）；
> 函数边界只用 `/tmp/txtr/r176_fstarts.json`。
> 前置：`TXT-分章分段-补证20.md`（§未证实 1–5 / §脚本）、`TXT-分章分段-补证19.md`、`任务书-下一会话续跑.md`「关键 ABI / 解码规则」「379 起新增/更正规则」。
> 新已闭（直接引用）：**`0x1003d7444` = ReaderView metadata accessor（desc `0x1009db8fc`，119 字段，FOVOff=2）**（出自设置应用链补证48）；`0x10035c564` = ramp `0x10035c4b8`（AF `0x10098ccd8` ctxSize 1536）首体段入口。
> 状态：**进行中**（草稿，边查边写）。

## 方法

- **元数据访问器（Ma）识别**：Swift 里 `bl <Ma>` 返回类型元数据指针（x0）或 VWT 指针；`0x1003d7444` 已由设置应用链补证48 落名 `ReaderView`。
- **字段偏移解码**：`ldr x8,[x27,#0x58]` 这类「从 desc 取字段偏移」读法：x27 = 类型描述符记录指针（field offset vector 基址相关）；字段名/类型从 desc 字段表按序号取。
- **函数边界**：只用 `r176_fstarts.json`；续体/体段（swift_task_switch 目标）在 fstarts 里是独立记录。
- 工具：`r396c_closure.py`、`r396c_fieldowner.py`、`r387c_fov.py`、`r385b_ty.py`、`r388c_adrp2.py`、`r388c_adrp3.py`、`r369_callgraph.py`、`r391a_afrec.py`、`r391a_who2.py`、`r377_tbl.py`、`r326_dump.py`、`r387b_fstart.py`。

---

## 结论汇总

|#|点名项|结论|强度|
|---|---|---|---|
|1|闭包盒「第二类型」`0x1003d7444` 转发|`0x1003e9c98 bl 0x1003d7444` 取到的 **ReaderView 元数据只用于「闭包盒布局计算」**：`ldur x8,[x0,#-8]`→VWT，`ldrb w9,[x8,#0x50]`=alignMask（VWT.Flags 低 8 位），`ldr x8,[x8,#0x40]`=sizeof(ReaderView)。⇒ 闭包**按值捕获整个 ReaderView 结构体**（第二捕获），盒布局见 §1.3（含 x20+0x20 与 x25 的位置）|闭合|
|2|调用方 `0x1003575bc` 宿主|宿主 = **`ReaderView`**（struct，SwiftUI View）：`0x100357620 bl 0x1003d7444`→`mov x27,x0`，全函数字段访问一律 `ldrsw x8,[x27,#slot]; add x8,x23,x8`（x23 = swiftself x20 = ReaderView self）。函数名/角色：**ReaderView 的同步方法（建 Task 的启动器）**，fstart `0x1003575bc` size 0x948；两个调用点 `0x10035753c`（置 `_readerIsVisible=true` 后调用）与 `0x100393560`（置 `_contentReady=false` 后调用）|闭合（宿主类型）/强推断（方法角色）|
|3|0x28 字节结构体类型|`x27` = ReaderView md，`ldrsw x8,[x27,#0x58]` 的 `0x58 = 0x10+4*18` = **字段 #18 `initialSearchTarget`**；其类型流 `0x100a5d41c` = `SR2→LibraryTXTSearchTarget`（+ 尾随 `Sg`，读法见 §3.1），结构体实测 **size=0x28=40 B**（VWT `0x100b24048`：Size 0x28 / Stride 0x28 / Flags 0x02030007），3 字段 `keyword: String@0`、`sourceContext: String@0x10`、`contentVersion: Int@0x20` ⇒ 0x28B 结构 = **`initialSearchTarget` 整体值拷贝**|闭合（类型名+布局）/强推断（非 Optional）|
|4|路径 A 的 Task 结果类型 + `0x10035c9ac` 续体|`0x10020e944` = **`Task.init(name:priority:operation:)` 专用化，Success = `String?`**（mangled `SSSg`，记录 `0x10097b9a0`，缓存槽 `0x100b6e6b0`）；x0/x1 = name `String?`（调用方传 0/0 = nil），x2 = `&TaskPriority?`（=`.userInitiated`），x3 = AF 记录 `0x10098cd28`（→ ramp `0x1003ea18c`，ctxSize 32），x4 = 闭包盒。`0x10035c9ac` = `await task.value` 的续体（释放 ctx+0x580 的 await 上下文 → `swift_task_switch(0x10035c9f8)`）；体段 `0x10035c9f8` 读回 `ctx+0x420/+0x428` 的 `String?`，`Task.isCancelled` 为假时经 `State.wrappedValue.set` 写入 **ReaderView 字段 #116 `_openingTextPreview: State<String?>`**|闭合|

---

## 逐条证据

### 1. 闭包盒「第二类型」= ReaderView 元数据，且只用于盒布局（VWT size/align）

**1.1 原文（thunk `0x1003e9c50`，0xe0 B，AF 记录 `0x10098cce0` ctxSize 32）**

```asm
1003e9c78  mov  x0, #0x0
1003e9c7c  bl   0x1001bf3b0              ; Book 元数据访问器 → x0 = md(Book)
1003e9c80  ldur x8, [x0, #-0x8]          ; x8 = md[-8] = VWT(Book)          （ABI：md[-8]→VWT）
1003e9c84  ldrb w9, [x8, #0x50]          ; w9 = VWT.Flags 低 8 位 = alignMask(Book)
1003e9c88  add  x10, x9, #0x21           ; 0x21 = 盒头 0x20 + 已放的 1 字节 Bool
1003e9c8c  bic  x26, x10, x9             ; x26 = alignUp(0x21, align(Book))   ← 捕获① Book 的盒内偏移
1003e9c90  ldr  x21, [x8, #0x40]         ; x21 = VWT+0x40 = Size(Book)
1003e9c94  mov  x0, #0x0
1003e9c98  bl   0x1003d7444              ; ★ ReaderView 元数据访问器 → x0 = md(ReaderView)
1003e9c9c  ldur x8, [x0, #-0x8]          ; x8 = VWT(ReaderView)
1003e9ca0  ldrb w9, [x8, #0x50]          ; w9 = alignMask(ReaderView)
1003e9ca4  add  x10, x21, x9             ; Size(Book) + alignMask(RV)
1003e9ca8  add  x10, x26, x10            ; + 捕获①偏移
1003e9cac  bic  x27, x10, x9             ; x27 = alignUp(x26 + sizeof(Book), align(RV)) ← 捕获② ReaderView 的偏移
1003e9cb0  ldr  x8, [x8, #0x40]          ; x8 = Size(ReaderView)
1003e9cb4  add  x8, x27, x8              ; x8 = 捕获②结束 = 捕获③(Bool) 的偏移
1003e9cb8  and  x9, x8, #0xfffffffffffffff8   ; x9 = align8(x8) = 0x28B 结构之前的槽位
1003e9cbc  ldp  x21, x23, [x20, #0x10]   ; 盒+0x10/+0x18 = 两个捕获字（MainActor.shared + witness）
1003e9cc0  ldrb w24, [x20, #0x20]        ; 盒+0x20 = Bool#1 → 实参 x3 → ctx+0xe5
1003e9cc4  ldrb w25, [x20, x8]           ; 盒+x8   = Bool#2 → 实参 x6 → ctx+0xe6
1003e9cc8  add  x28, x20, x9             ; x28 = 盒 + align8(捕获②结束)
1003e9cec  add  x4, x20, x26             ; x4 = &捕获①(Book)
1003e9cf0  add  x5, x20, x27             ; x5 = &捕获②(ReaderView)
1003e9cf4  add  x7, x28, #0x8            ; x7 = 盒 + align8(...) + 8 = &0x28B 结构（见 §3）
1003e9d2c  b    0x10035c4b8              ; → ramp（ctx+0x548=x7, +0xe6=w6, +0xe5=w3）
```

**1.2 结论（闭合）**：`0x1003d7444` 的返回值**只被消费为元数据**：
- `ldur x8,[x0,#-8]` 取 VWT（`md[-8] → VWT`，任务书「metadata 锚定法」）；
- `ldrb w9,[x8,#0x50]` = **VWT.Flags 低 8 位 = 对齐掩码 alignMask**（任务书：`0x00010007 = IsNonPOD+align7(String)`，即 align = mask+1）；
- `ldr x8,[x8,#0x40]` = **VWT+0x40 = Size**（任务书 VWT 全表 319/336）。

它**没有**被传进任何函数、没有 store、没有 retain/release、没有 `initializeWithCopy/Take`（捕获②的拷贝由 `0x100357e64..0x100357e74 bl 0x10002962c` 完成，VWT 由 `0x1003d7444` 现场给出）。

⇒ **「第二类型」= ReaderView 结构体整体（按值捕获）**，不是类、不是协议存在、不是泛型参数。所以闭包盒尺寸由 `sizeof(ReaderView)` 主导（ReaderView 是 119 字段的 SwiftUI View struct，静态 FOV 全 0 / VWT 占位 0x400000 ⇒ 尺寸运行期由 `swift_getSingletonMetadata` 回填，静态不可得；见「未证实」）。

**1.3 盒布局（更新，替换补证20 §4 的粗略版）**

记 `amB = alignMask(Book) = VWT_Book.Flags & 0xff`，`amR = alignMask(ReaderView)`，`szB = sizeof(Book)`，`szR = sizeof(ReaderView)`。

|盒内偏移|内容|写入点|消费点|
|---|---|---|---|
|`+0x00..+0x10`|HeapObject（类元数据 `0x100b2edb8` + refcount）|`0x100357e34 bl 0x100976ca0`（swift_allocObject）|runtime|
|`+0x10`,`+0x18`|`MainActor.shared` + `MainActor` witness（两个捕获字）|`0x100357e40 stp x8,x23,[x0,#0x10]`（x8=`[x19]`=0x100357dcc MainActor.shared，x23=0x100357de4 的 witness）|`0x1003e9cbc ldp x21,x23,[x20,#0x10]` → 实参 x1/x2|
|`+0x20`|Bool#1（1 B）|`0x100357e48 strb w8,[x0,#0x20]`（w8=`[x19+0x14]`）|`0x1003e9cc0 ldrb w24,[x20,#0x20]` → x3 → `ctx+0xe5`|
|`+A`（`A = (amB+0x21)&~amB`）|**Book**（`szB` B）|`0x100357e60 bl 0x10002962c`（initializeWithTake，VWT=Book Ma `0x1001bf3b0`）|`0x1003e9cec x4 = 盒+A` → ramp `ctx+0x538`|
|`+B`（`B = (A+szB+amR)&~amR`）|**ReaderView**（`szR` B）|`0x100357e74 bl 0x10002962c`（VWT=ReaderView Ma `0x1003d7444`）|`0x1003e9cf0 x5 = 盒+B` → ramp `ctx+0x540`|
|`+C`（`C = B+szR`）|Bool#2（1 B）|`0x100357e7c strb w8,[x28,x22]`（`and w8,w20,#1`）|`0x1003e9cc4 ldrb w25,[x20,x8]` → x6 → `ctx+0xe6`|
|`+D`（`D = align8(C)`）|**8 字节空洞（全函数无写点、无读点）**|—|—|
|`+D+8`|**`initialSearchTarget`（0x28 B，见 §3）**|`0x100357e8c/e94/e9c` 三次写（5 字）|`0x1003e9cf4 x7 = 盒+D+8` → ramp `ctx+0x548`|

盒总尺寸：`0x100357e2c add x1, x27, #0x30`（x27 = D）⇒ **size = D + 0x30 = align8(C) + 0x30**；对齐掩码 `0x100357e30 orr x2, x8, #0x7`（x8 = `amB|amR`）。`0x100357e14 ldr x10,[x19,#0x58]` 取的就是 `0x100357630 ldr x12,[x8,#0x40]` 缓存的 `szR`。

**1.4 修正点**：补证20 §4 写「0x28B 结构 @+0x00/+0x08」不准确——真实起点是 `盒+D+8`（`D=align8(C)`），前面 `[D, D+8)` 是 8 字节空洞；`x20+0x20` 处的 Bool#1 与 `x25`（Bool#2，位于 `盒+C`，C 依赖 `szR`）的语义不变。

### 2. 调用方 `0x1003575bc` 的宿主 = ReaderView（结构体方法）

- `r387b_fstart.py`：`0x1003575bc FSTART size=0x948 next=0x100357f04`。
- 函数前部元数据访问器一览（按地址顺序）：

|地址|指令|落名|
|---|---|---|
|`0x1003575e8`|`bl 0x1009727c4`|`_$s10Foundation4DateVMa` = Foundation.Date 元数据访问器|
|`0x100357620`|`bl 0x1003d7444`|**ReaderView 元数据访问器** → `0x100357624 mov x27,x0`|
|`0x10035766c`|`bl 0x1000260c8`（x0=`0x100b6e2f0`，x1=`0x10097b470`）|缓存槽+名字记录 → `TaskPriority?`（mangled `ScPSg`，§4.2 解码）|
|`0x1003576ac`|`bl 0x1000260c8`（`0x100b6e650`/`0x10097e4f0`）|`Book?`（`0x1009eb0e8` → `<SR2 …Book>Sg`）|
|`0x1003576dc`|`bl 0x1001bf3b0`|Book 元数据访问器 → `0x1003576e0 mov x22,x0`|
|`0x10035787c`|`bl 0x1000260c8`（`0x100b6e6f0`/`0x10097b9e0`）|`Binding<ReaderSettings>`（`0x100a5d3f4`）|
|`0x100357db8` / `0x100357dc8`|`bl 0x10097505c` / `bl 0x100975050`|`_$sScMMa` MainActor 元数据 / `_$sScM6sharedScMvgZ` MainActor.shared|
|`0x100357de4`|`bl 0x100026200`|swift_getWitnessTable（MainActor 一致性）|

- swiftself：`0x1003575e0 mov x23, x20` ⇒ **x23 = swiftself = ReaderView self**；全函数字段访问都是 `ldrsw x8,[x27,#slot]; add x8,x23,x8`（slot = `0x10+4*index`，如 `0x100357cd4 #0xb4`=#41、`0x100357d18 #0x58`=#18、`0x100357d44 #0x3c`=#11、`0x1003577a4 #0xfc`=#59、`0x1003577f4 #0x18c`=#95、`0x100357824 #0x44`=#13、`0x100357918 #0x190`=#96、`0x100357a6c #0xd8`=#50）。
- 调用者（`r369_callgraph.py callers 0x1003575bc` → 2 处）：
  - `0x1003575a0`（fn `0x10035753c`，size 0x80）：先 `bl 0x1003d7444` 取 ReaderView md，`ldrsw x8,[x0,#0xf8]` = 字段 #58 `_readerIsVisible: State<Bool>`，把它 9 字节读进栈、`strb w8(=1),[sp,#0xf]`、`bl 0x1009740f0`（State.wrappedValue.set，swiftself=sp+0x10）⇒ **`_readerIsVisible = true`**，随后 `mov x20,x19; bl 0x1003575bc` → `bl 0x100357f04` → `bl 0x100358778`。形态 = 「出现/可见」时的一次性启动器。
  - `0x100393988`（fn `0x100393560`，size 0x44c）：`ldrsw x8,[x21,#0xf4]` = 字段 #57 `_contentReady: State<Bool>`，`sturb wzr,[x29,#-0x80]` ⇒ **`_contentReady = false`**，随后 `mov x20,x19; bl 0x1003575bc`。

**结论**：宿主类型 = **ReaderView**（不是 Coordinator / 不是别的 View）。`0x1003575bc` 是 ReaderView 上的一个同步方法（建 Task 的启动器，`0x100357eb8 bl 0x1000c8334` = 内联 `swift_task_create_common`）。它构造闭包盒时读的 `[x19+…]` 是**栈帧槽**（`0x1003575dc mov x19, sp`），不是 self 字段；各槽来源：`+0x14` = `0x100357d5c str w8,[x19,#0x14]`（Bool#1，见 §2.1）、`+0x8` = 捕获② 的第 2 字（`0x100357d40 str x20,[x19,#0x8]`）、`+0x68` = 捕获② 第 1 字（`0x100357d2c`）、`+0x20/+0x28` = 捕获② 第 4/3 字（`0x100357d34 stp x3,x2,[x19,#0x20]`）、`+0x18` = 捕获② 第 5 字（`0x100357d38`）。

**2.1 顺带闭合：`ctx+0xe5`（Bool#1）的表达式**

```asm
100357d18  ldrsw x8, [x27, #0x58]        ; 字段 #18 initialSearchTarget 的偏移
100357d1c  add   x8, x23, x8
100357d20  ldp   x0, x20, [x8]           ; x0=字0, x20=字1（String 的 _object）
...
100357d40  str   x20, [x19, #0x8]        ; 存字1（供盒尾拷贝）
100357d44  ldrsw x8, [x27, #0x3c]        ; 字段 #11 previewEnabled 的偏移
100357d48  ldrb  w8, [x23, x8]           ; w8 = previewEnabled
100357d4c  orr   w8, w8, w21             ; w21 = 0x100357cc4 _stringCompareWithSmolCheck 结果（switch 分支判定）
100357d50  cmp   x20, #0x0
100357d54  cset  w9, eq                  ; w9 = (x20 == 0)，x20 = 字1 = initialSearchTarget.keyword._object
100357d58  bic   w8, w9, w8              ; w8 = (字1==0) && !(previewEnabled || w21)
100357d5c  str   w8, [x19, #0x14]        ; → 盒+0x20 → ctx+0xe5
```
⇒ **`ctx+0xe5 = (initialSearchTarget.keyword 的 _object == 0) && !previewEnabled && !w21`**（字1==0 是 Swift String 的「小串/空串」判别位；w21 是 0x100357c10 `bl 0x1001a442c` + `0x100357c1c bl 0x10009c7b8` 之后按 `w20&0xff ∈ {1,2,3}` 选内联常量串做的 `_stringCompareWithSmolCheck`，具体串见「未证实」）。

### 3. 0x28 字节结构体 = ReaderView 字段 #18 `initialSearchTarget`（`LibraryTXTSearchTarget`，40 B）

```asm
100357620  bl    0x1003d7444             ; x27 = ReaderView md（唯一来源）
100357d18  ldrsw x8, [x27, #0x58]        ; ★ 0x58 = 0x10 + 4*18 → 字段 #18 的字节偏移
100357d1c  add   x8, x23, x8             ; &self.initialSearchTarget
100357d20  ldp   x0, x20, [x8]           ; 字0, 字1
100357d24  ldp   x2, x3, [x8, #0x10]     ; 字2, 字3
100357d28  ldr   x4, [x8, #0x20]         ; 字4   （合计 5 字 = 0x28 B）
100357d2c  str   x0, [x19, #0x68]        ; 暂存栈帧
100357d30  mov   x1, x20
100357d34  stp   x3, x2, [x19, #0x20]    ; 注意：x3→+0x20、x2→+0x28（顺序互换）
100357d38  str   x4, [x19, #0x18]
100357d3c  bl    0x1003e8cac             ; ★ retain 两个桥接对象（见下）
100357d40  str   x20, [x19, #0x8]
```
- 字段表（`r397b_fd.py 0x1009db8fc 18`）：`18  fl=0x0002  initialSearchTarget  @0x100aa8d48  typestream=0x100a5d41c  slot=0x58`（`fl & 0x2` = IsVar ⇒ 是存储属性）。
- 类型流字节 `0x100a5d41c`：`02 83 ae 0b 00 53 67 00` = `SR2(0x100b182a0) + 00 + "Sg" + 00`；SR2 解到 GOT 槽 `0x100b182a0` → rebase `0x1009d8788` = **`LibraryTXTSearchTarget`**（`r385b_ty.py 0x100a5d41c` 输出 `<SR2 …LibraryTXTSearchTarget>Sg`）。
- `LibraryTXTSearchTarget` 实测布局（desc `0x1009d8788`，kind 17 struct，NumFields 3，FOVOff 2；静态 metadata `0x100b240b0`，`md[0]=0x200`、`md[8]`=fixup→desc，FOV = **[0, 16, 32]**；VWT `0x100b24048`：`+0x40 Size=0x28`、`+0x48 Stride=0x28`、`+0x50 Flags=0x02030007`（alignMask=7 ⇒ align 8，IsNonPOD+IsNonInline+IsAddressableForDependencies）、`+0x54 ExtraInhabitants=0x7fffffff`）：
  |#|字段名|类型流|解码|偏移|
  |---|---|---|---|---|
  |0|`keyword`|`0x1009ea5de` = `SS`|`String`|0x00|
  |1|`sourceContext`|`0x1009ea5de` = `SS`|`String`|0x10|
  |2|`contentVersion`|`0x1009ea59c` = `Si`|`Int`|0x20|
  ⇒ 结构体本体 **size = 0x28 = 40 B**，与 5 字拷贝、`0x100357e2c add x1,x27,#0x30`（= D + 8 + 0x28）、`0x10035cd24 add x1,x28,#0x30`（第二个盒同形）三处完全吻合。
- `0x1003e8cac` 原文（0x94 B）：`cbz x1, ret; x19=x3; x0=x1; bl 0x100976d18(swift_bridgeObjectRetain); x0=x19; b 0x100976d18` ⇒ **无条件 retain 字1 与字3**（`keyword._object`、`sourceContext._object`）。若类型是 Optional，这里必须先查 tag 再分条件 retain——无 tag 检查 ⇒ 静态类型非 Optional。

**结论（闭合到「结构体 + 类型名」；Optional 与否见下）**：0x28B 结构 = **`LibraryTXTSearchTarget`（40 B，字段 keyword/sourceContext/contentVersion）整体值拷贝**，来源 = `ReaderView.initialSearchTarget`（字段 #18）。

**3.1 关于「Optional」的张力（必须在实现时注意）**
- 读法 A（`0x00` 属于 SR 编码的一部分）：字段类型 = `LibraryTXTSearchTarget?`。但按 Swift ABI，`Optional<40 B 且无 spare bits 的结构体>` = 41 B（stride 48），与实测 40 B 捕获、盒尺寸常量 `#0x30` 冲突。
- 读法 B（`0x00` 是 C 串终止符）：字段类型 = `LibraryTXTSearchTarget`，size 40 B，与捕获尺寸、无条件 retain 一致。
- **判据权重**：盒尺寸常量 `#0x30`（= 8 空洞 + 0x28）+ 无条件 retain + VWT `Size=0x28` 三项独立证据 ⇒ **判读法 B（非 Optional）**，把读法 A 列为「未证实/待复核」。

### 4. 路径 A 的 Task（`0x10020e944`）Success = `String?`；`0x10035c9ac` = await 续体

**4.1 任务创建点原文（`0x10035c594..0x10035c690`，属 fstart `0x10035c564`）**

```asm
10035c5b0  bl   0x1000260c8              ; (0x100b6e2f0, 0x10097b470) → md(TaskPriority?)
10035c5b4  ldur x8, [x0, #-0x8]; ldr x8,[x8,#0x40]; add x8,x8,#0xf; and x0,x8,#~0xf
10035c5c4  bl   0x1009770c0              ; swift_task_alloc(align16(sizeof(TaskPriority?)))
10035c5cc  mov  x8, x0
10035c5d0  bl   0x100975068              ; TaskPriority.userInitiated.getter（sret=x8）
10035c5d8  bl   0x10097508c              ; _$sScPMa（TaskPriority md）
10035c5e4  ldr  x8, [x8, #0x38]          ; VWT+0x38 = storeEnumTagSinglePayload
10035c5ec  mov  w1, #0x0                 ; tag=0 → .some
10035c5f0  mov  w2, #0x1                 ; numEmptyCases=1
10035c5f4  blr  x8                       ; ⇒ x21 = Optional<TaskPriority>.some(.userInitiated)
10035c5fc  bl   0x1001bf3b0              ; Book md
10035c60c  ldr  x27, [x26, #0x40]        ; sizeof(Book)
10035c618  bl   0x1009770c0              ; 临时缓冲
10035c62c  bl   0x100029670              ; copy(&Book)
10035c630  ldrb w8, [x26, #0x50]         ; alignMask(Book)
10035c638  bic  x26, x9, x8              ; x26 = alignUp(0x20, align(Book)) ← 新盒的 Book 偏移
10035c640  x0 = 0x100b2ee08              ; 盒类元数据（闭包盒 2 种：0x100b2ee08 / 0x100b2ede0）
10035c64c  bl   0x100976ca0              ; swift_allocObject → x23 = 新盒
10035c654  stp  xzr, xzr, [x0, #0x10]    ; 盒+0x10/+0x18 = 0
10035c664  bl   0x10002962c              ; initializeWithTake(盒+x26, buf, Book)
10035c668  bl   0x1009770d8              ; swift_task_dealloc(buf)
10035c670  adrp x3,0x10098c000; add x3,x3,#0xd28   ; ★ x3 = AF 记录 0x10098cd28
10035c678  mov  x0, #0x0                 ; flags = 0
10035c67c  mov  x1, #0x0                 ; name.第二字 = 0（String? = nil）
10035c680  mov  x2, x21                  ; ★ x2 = &Optional<TaskPriority>.some(.userInitiated)
10035c684  mov  x4, x23                  ; ★ x4 = 新闭包盒（只捕了 Book）
10035c688  bl   0x10020e944              ; ★ Task.init 专用化
10035c68c  mov  x23, x0
10035c690  str  x0, [x22, #0x578]        ; ctx+0x578 = Task 句柄
10035c6a0  bl   0x100029a38              ; destroy(优先级缓冲)
10035c6ac  ldr  x8, [0x100b1e048]        ; GOT → AF 记录的 ctxSize 槽
10035c6b4  ldr  w0, [x8, #0x4]           ; = 32
10035c6b8  bl   0x1009770c0              ; swift_task_alloc(32) → await 上下文
10035c6c0  str  x0, [x22, #0x580]
10035c6d4  bl   0x1000260c8 (0x100b6e6b0, 0x10097b9a0)   ; → md(String?)（= Task.value 的结果类型）
10035c6e4  stp  x22, x8(=0x10035c9ac), [x20]  ; async ctx = {父 ctx, 续体 0x10035c9ac}
10035c6e8  add  x0, x22, #0x420          ; x0 = &结果槽（Task.value 的 sret）
10035c6f0  mov  x1, x23                  ; x1 = Task 句柄
10035c70c  b    0x1009750c8              ; _$sScTss5NeverORs_rlE5valuexvg = Task.value.getter（await）
```

**4.2 `0x10020e944` 的实参语义（`r397b_dump 0x10020e944`，size 0x270）**

入口 `0x10020e960..0x10020e970`：`x19=x4, x22=x3, x21=x2, x23=x1, x24=x0`。

|实参|消费者|判定|
|---|---|---|
|`x0/x1`|`0x10020ea84 mov x0,x24; mov x1,x23; bl 0x100974b34` = `_$sSS11utf8CStrings15ContiguousArrayVys4Int8VGvg`（String.utf8CString getter），`cbz x23 → 0x10020eb34`（nil 分支）|**name: String?**（`0x10020ea94 add x26,x0,#0x20` 取 C 串指针塞进 option record `stur x26,[x29,#-0x88]`）|
|`x2`|`0x10020e9b8 mov x0,x21; bl 0x100029c5c`（`(src,dst,cache,accessor)` 形 initializeWithCopy）→ 拷进栈临时；`0x10020e9ec blr VWT+0x30`（getEnumTagSinglePayload, numEmptyCases=1）→ `cmp w25,#1` → `.some` 时 `0x10020e9d8 VWT+0x08 destroy` + `0x10020ea24 bl 0x100975080`（`_$sScP8rawValues5UInt8Vvg` TaskPriority.rawValue）+ `0x10020ea40 bfxil x21,x25,#0,#8` 拼进 flags|**priority: TaskPriority?（指针入参）**|
|`x3`|`0x10020eab0 stp x22, x19, [x0, #0x10]`（新 0x20B 盒 `0x100b28c80` / 0x100b28c58）|**operation 的 AF 记录**（调用方给 `0x10098cd28`）|
|`x4`|同上，存到新盒 `+0x18`|**operation 的闭包盒**|
|返回值|`0x10020eb08/0x10020eb94 bl 0x1009770cc` `_swift_task_create(x0=flags, x1=options, x2=md, x3=AF 记录, x4=新盒)` → `mov x0,x20`|Task 句柄|

- **x2（Success 元数据）**：`0x10020eabc..0x10020ead0 bl 0x1000260c8(0x100b6e6b0, 0x10097b9a0)` → `mov x2,x0`。`r397b_tname.py 0x100b6e6b0 0x10097b9a0` → 记录 `{rel, len=4}`，串 = `SSSg`（`0x100a5ce5c`）= **`String?`**。与 `0x10035c6d4` 处（Task.value 的 x2）**同一对 (缓存槽, 名字记录)** ⇒ await 结果类型 = Task 的 Success = `String?`。
- **x3（function）**：`0x10020eaf4 adrp x3,0x100984000; add x3,x3,#0xac0`（x1≠0 分支）或 `0x10020eb84 …#0xab0`（x1==0 分支）。两者都是 **AF 记录**：`0x100984ab0`/`0x100984ac0` → rel32 均为 `0xff8c75c4`/`0xff8c75b4`，**ramp 同为 `0x10024c074`，ctxSize 32**。
- 调用方实参实际取值：`x0=0, x1=0`（name=nil）、`x2=&.some(.userInitiated)`、`x3=0x10098cd28`、`x4=盒` ⇒ 走 `0x10020eb34`（name nil）分支，`_swift_task_create` 的 function = `0x100984ab0`。

**4.3 任务体链路（地址链，逐跳有据）**

|跳|地址|指令/事实|
|---|---|---|
|①|`0x10020eb94 bl 0x1009770cc`|`_swift_task_create(flags=0x1000|prio, options, md(String?), AF 0x100984984ab0, ctx=0x20B 盒{+0x10=0x10098cd28, +0x18=调用方盒})`|
|②|`0x10024c074`（AF `0x100984ab0` 的 ramp，ctxSize 32）|`ldp x21,x20,[x20,#0x10]`（x21=0x10098cd28，x20=调用方盒）；`0x10024c094 adrp x23,0x100984000; add x23,x23,#0xaa8` → AF 记录 `0x100984aa8`；`0x10024c0b8 ldrsw x9,[x23]; add x3,x9,x23` → ramp **`0x10023999c`**（ctxSize 48）；`0x10024c0e0 br x3`（x0=本 ctx，x1=0x10098cd28，x2=调用方盒）|
|③|`0x10023999c`（AF `0x100984aa8` 的 ramp）|`ldp w8,w0,[x1]`（x1=0x10098cd28 → w8=rel32、w0=ctxSize=32）；`add x1,x8,x1` → ramp **`0x1003ea18c`**；`bl 0x1009770c0(32)`；`stp x22,0x1002399fc,[x0]`；`x0=x22+0x10`；`br x1`|
|④|`0x1003ea18c`（AF `0x10098cd28` 的 ramp，ctxSize 32）|`0x1003ea1b0 bl 0x1001bf3b0`（Book md）→ `x24=alignUp(0x20,align(Book))`；`0x1003ea1c4 ldp x21,x23,[x20,#0x10]`（调用方盒 +0x10/+0x18）；`0x1003ea1cc ldr w0,[0x10098cd24]`(=32) → `swift_task_alloc`；`0x1003ea1e8 add x3,x20,x24`(&Book)；`0x1003ea210 b 0x10035dac0`|
|⑤|`0x10035dac0`|`stp x0,x3,[x22,#0x10]`；`b 0x100977114 swift_task_switch(0x10035dad8,0,0)`|
|⑥|`0x10035dad8`（体段）|`ldp x20,x0,[x22,#0x10]`（x20=结果缓冲，x0=&Book）；**`0x10035daf0 bl 0x10021d9a0`**；`0x10035daf4 stp x0,x1,[x20]`（★ 2 字结果写进 futureResult）；`ldr x0,[x22,#0x8]; br x0`|

⇒ 任务体 = `String?(Book)`：唯一实参是捕获的 Book 值地址，调用 `0x10021d9a0`（fstart `0x10021d9a0`，size 0xd34，开头 `0x10021d9d8 bl 0x100974af8` 取某 Ma）返回 2 字（`String?`）。**不是分页/检索循环，是一次性「由 Book 算出一个 String?」**。

**4.4 续体 `0x10035c9ac`（size 0x4c）原文与后续体段**

```asm
10035c9c0  ldr  x20, [x22]               ; 恢复父 ctx（x22 = await 上下文）
10035c9c8  ldr  x0, [x20, #0x580]        ; await 上下文（0x10035c6b8 分配）
10035c9d4  bl   0x1009770d8              ; swift_task_dealloc
10035c9d8  ldr  x2, [x20, #0x570]        ; 传给下一体段的 x2
10035c9dc  ldr  x1, [x20, #0x568]
10035c9e0  add  x0, …, #0x9f8            ; 下一体段 0x10035c9f8
10035c9f4  b    0x100977114              ; swift_task_switch(0x10035c9f8, x1, x2)
```
```asm
10035ca1c  ldr  x25, [x22, #0x420]       ; ★ await 结果 字0（String 的 _countAndFlags）
10035ca20  ldr  x19, [x22, #0x428]       ; ★ await 结果 字1（String 的 _object）
10035ca24  bl   0x1009750d4              ; _$sScTss5NeverORszABRs_rlE11isCancelledSbvgZ
10035ca28  tbz  w0, #0x0, 0x10035ca6c    ; 未取消 → 继续；已取消 → 释放 Task/结果后返回
…
10035cbec  ldrsw x9, [x21, #0x1e0]       ; ★ 0x1e0 = 0x10+4*116 → ReaderView 字段 #116
10035cbf0  add  x8, x8, x9               ; x8 = ctx+0x540（= ReaderView self）+ 偏移
10035cbf4  ldp  x9, x21, [x8]            ; 拷 State 包装器 3 字
10035cbf8  ldr  x24, [x8, #0x10]
10035cbfc..10035cc04  str 到 ctx+0x348..0x358
10035cc08  str  x25, [x22, #0x3c0]       ; ★ 新值 字0
10035cc0c  str  x19, [x22, #0x3c8]       ; ★ 新值 字1
10035cc20  bl   0x1000260c8 (0x100b6e6c40, 0x10097db80)  ; → md(SwiftUI.State<String?>)
10035cc38  add  x0, x22, #0x3c0          ; x0 = &新值
10035cc3c  add  x20, x22, #0x348         ; x20(swiftself) = &State 拷贝
10035cc40  bl   0x1009740f0              ; State.wrappedValue.set
```
- 字段 #116（`r397b_fd.py 0x1009db8fc 116`）= **`_openingTextPreview`**，类型流 `0x100a5d4ac` = `<SR2 0x100b1c068 SwiftUI.State>ySSSgG` = **`State<String?>`**。
- `r385b_ty.py 0x100a5d4ac` → `SwiftUI.State<String?>`；`0x10035cc20` 处 md 与之逐字相同。

**4.5 语义结论（闭合）**：路径 A = `Task(name: nil, priority: .userInitiated) { … 由 Book 算出 String? … }` → `await task.value` → 若未取消则 **`_openingTextPreview = 结果`**。也就是「**在后台算开卷预览文本（首屏文本）并写回 `_openingTextPreview`**」。与 `ctx+0xe5`（§2.1）的判据 `initialSearchTarget == nil && !previewEnabled && !w21` 互相印证（只有在没有初始搜索目标、且不处于预览禁用态时才去算开卷预览文本）。

## 更正（对旧报告的修正）

1. **补证20 §4 的 0x28B 结构起点**：不是 `盒+align8(...)`，而是 **`盒+D+8`**（`D = align8(C)`，`C = B + sizeof(ReaderView)`）；`[D, D+8)` 为 8 字节空洞（无写无读）。`0x100357e80 add x8,x28,x27` 里的 x27 即 `D`，随后三次写落在 `[x8+8]`、`[x8+0x18]`、`[x8+0x28]`。
2. **补证20 §4「5 个栈槽 {+0x68,+0x8,+0x28,+0x20,+0x18}」**：它们不是任意 5 个值，而是 **`self.initialSearchTarget`（字段 #18，`LibraryTXTSearchTarget` 40 B）的 5 个字**（`0x100357d18 ldrsw x8,[x27,#0x58]` → `add x8,x23,x8` → `ldp/ldp/ldr` 读 0x28 B）。顺序经 `stp x3,x2,[x19,#0x20]` 互换后仍原样复原。
3. **补证20 §2.3「两个 Bool 的业务名未证实」**：`ctx+0xe5`（Bool#1）已闭合为表达式 `(initialSearchTarget.keyword._object == 0) && !previewEnabled && !w21`（`0x100357d44..0x100357d5c`）。
4. **补证20 §1.3 说 `0x10005b26c` 的 x3 是「function=0x1002c4820（任务体）」**：x3 实为 **AF 记录指针**（`0x100987cc0`），`_swift_task_create` 收的是 AF 记录，不是裸代码地址；`0x1002c4820` 是该记录的 ramp。同型证据：本次 `0x10020e944` 的 x3 = `0x100984ab0`（AF 记录，ramp `0x10024c074`）。
5. **补证19/20 的「`0x1003d7444` 未落名」**：已由设置应用链补证48 落名 `ReaderView` metadata accessor；本轮补上它在 `0x1003e9c50` 处的**唯一用途 = 闭包盒布局的 size/align 来源**。
6. **`r385b_ty.py` 的读法修正（工具级）**：该脚本对 SR2 之后**越过 `0x00` 继续解码**，会把字段 #18 读成 `LibraryTXTSearchTarget?`（多出 `Sg`）。按 §3.1 三条证据（盒尺寸常量 `#0x30`、无条件 retain、VWT `Size=0x28`），字段 #18 判为**非 Optional 的 `LibraryTXTSearchTarget`**；对「长度受限的 typeref 记录」（`0x1000260c8` 用 `len`）越 NUL 读是对的（`Binding<ReaderSettings>` 12 B、`State<String?>` 11 B 均含内嵌 NUL），但对「NUL 终止的字段名串」不可越读。

## 未证实

1. **`sizeof(ReaderView)` / `sizeof(Book)` 的静态真值**：两者都是 resilient/懒布局（ReaderView 静态 FOV 全 0、VWT 占位 `0x400000`；Book 静态 FOV 27 字全 0），盒内偏移 A/B/C/D 只能写成 `alignUp(...)` 公式，数值须运行期读 `VWT+0x40`（或 lldb `MemoryLayout`）。
2. **`w21`（`0x100357cc4 bl 0x100975ea8`）比较的两对串**：路径是 `0x100357c10 bl 0x1001a442c` → `0x100357c1c bl 0x10009c7b8` → 按 `w20&0xff ∈ {1,2,3}` 选三组内联常量（`x26=0xac00a88a0000e59a`、`x0∈{0x00009f9ce7bfbbe4, 0xbfe7969be786a6e8, 0x0000bba7e7b3b9e5}`、`x2=0xbbe68bb8e48ab8e4`）再 `_stringCompareWithSmolCheck`。常量未解成可读文本（非标准 small-string 形态），故 `ctx+0xe5` 第三项只写 `!w21`。
3. **`0x10021d9a0`（任务体算 `String?` 的函数）的业务名**：已定位 fstart `0x10021d9a0`（size 0xd34）、入参 `&Book`、返回 2 字 `String?`、首调 `0x100974af8`（某 Ma）；函数名未落。
4. **字段 #18 是否 Optional**：见 §3.1；本报告按「非 Optional（40 B）」定论，但 `0x100a5d41c` 的字节 `…0b 00 53 67 00` 仍可读成 `…+Sg`。要一锤定音需运行期 `MemoryLayout<ReaderView>.size` 或 lldb 读 `md[18]` 槽值宽度。
5. **盒内 `[D, D+8)` 的 8 字节空洞**：全函数无写点、thunk 无读点，两处盒（`0x100357e2c` / `0x10035cd24`）都留这个空洞且尺寸都按 `D+0x30` 算 ⇒ 疑为被 DCE 的 8 字节捕获槽或 `LibraryTXTSearchTarget` 的 Optional tag 预留位；未证实。
6. **`ctx+0x540`（x5，ReaderView 指针）与 `ctx+0x538`（x4，Book 指针）在体段中的生命周期**：本轮只确认 `0x10035cbec` 用 `ctx+0x540` 作 self 读字段 #116；未见 retain/release 配对，是否借用（borrowed）未追。

## 脚本清单（本轮新增，前缀 `r397b_`）

|脚本|作用|
|---|---|
|`/tmp/txtr/r397b_dump.py <start> [<end>] [--fn]`|按 `full.asm` 地址列（冒号后带空格）dump 区间；只给 start 时用 `r176_fstarts.json` 的下一个边界作 end；`--fn` 打印 fstart/size 头。|
|`/tmp/txtr/r397b_fd.py <desc_hex> [idx…]`|解析 Swift StructDescriptor→FieldDescriptor：**记录布局 = {flags u32 @+0, type_rel i32 @+4, name_rel i32 @+8}（12 B，记录起于 fd+0x10）**，打印 index/字段名/类型流地址/`slot=0x10+4*idx`。修正了旧工具把 flags/name/type 顺序搞反的问题。|
|`/tmp/txtr/r397b_tname.py <cache> <typerec> […]`|解 `0x1000260c8` 的 (缓存槽, 名字记录) 对：`x9=[rec]; len=x9>>32; str=rec+s32(rec)`，打印 mangled 串（如 `ScPSg`=`TaskPriority?`、`SSSg`=`String?`）。|
|`/tmp/txtr/r397b_f575bc.asm`|`0x1003575bc`（0x948 B）整函数 dump 落盘（594 行），供复查。|

（沿用工具：`r391a_afrec.py`、`r369_callgraph.py callers`、`r385b_ty.py`、`r387b_fstart.py`、`r368_stubmap.json`、`r171_fixups.pkl`、`r176_fstarts.json`。）

