# TXT 分页补证 15：三签名零入边证明、jobs→真分页的 swift_task_create 直边、页缓存 key→页对象取用链

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳；`VA = 0x100000000 + fileoff`）。
**工具口径**：`full.asm`（2,477,266 条指令行，pc=vaddr）；`funcstarts.json`（30,460 个函数起点）；`stubmap.json`（stub → mangled 名）；`fixups.pkl`（rebase/bind 槽）；本轮新写的全镜像扫描器：
- `relptr`：把整份文件按 4 字节对齐读成 int32，判定 `P + int32(P) == target`（覆盖 Swift `RelativeDirectPointer`、witness table、`__swift5_as_entry`、`__swift5_capture`、`__const` async 记录），并额外试 `target±1`（低位置 1 的 indirectable 形式）。
- `memref`：顺序扫 `full.asm`，跟踪 `adrp xN, page` 之后的 `add xN,xN,#imm` / `ldr xM,[xN,#imm]`，得到真实访存地址（`adrp+add` 与 `adrp+ldr` 两种形态都算）。
- `writers`：全量 `stp/str/stur/stnp` 且立即数恰为 `#0x120/#0x130/#0x140` 的站点统计。

结论先行：
1. `0x1003a5a70` 在整份镜像里**零入边**（无 `bl/b`、无 `adrp+add`、无 `adrp+ldr`、无 4 字节 Swift 相对指针、无 rebase 绝对指针），因此它作为消费者的那条 aggregate 在静态图里**没有任何 producer**：三签名首条非复制 store 本轮仍不成立，且本轮给出了「为什么不成立」的逐类排除数字。新增证据：它的两个姊妹入口 `0x1003a2f84`／`0x1003a2fcc` 已经被定位为 **Swift protocol witness**，经 `swift_getWitnessTable` 惰性取表，调用方是 SwiftUI 运行时（不是本 App 的任何 `bl`）。
2. jobs → 真分页这一轮**闭合了 direct 边**：`swift_task_create`／Task 闭包**确实落在链上**，精确地址为 `0x1002b8a88..0x1002b8aa0 → bl 0x10020dd28`，而 `0x10020dd28` 内含两处 `bl swift_task_create`（`0x10020deec`、`0x10020df78`）。
3. 真分页的直接触发方是 **async 续体** `0x1002b9014`（另一个是 `0x10035db2c`），二者分别是 `0x1002b8ff4`／`0x10035db0c` 这两个 async entry 的 resume；向上再追到 `0x1002b87d4`（async 函数 `0x1002b8738` 的 resume），它的入边同样只剩 eh_frame。
4. 页缓存取用链闭合到「锁 → 拼 key（`0x100243bec`，'-' 分隔的 `description` 串）→ 桥 `NSString` → `NSCache.objectForKey:` → 取 `+8` 字段 → 释放容器 → 解锁 → 返回」；未命中分支走 `0x10021e8f0`。

---

## 一、三签名 `0x1003a5a70`：零入边证明 + 写入者全量枚举

### 1.1 函数本体复核（复制/包装，不是构造）

函数范围 `0x1003a5a70 .. 0x1003a5cf8`（`funcstarts.json`，size `0x28c`），另有同页尾跳入口 `0x1003a5cfc: b 0x1003a5a70`。

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x1003a5a94 mov x22,x20`；`0x1003a5a98 mov x19,x8` | `x20` 是 Swift「间接返回型方法」的 `self` 寄存器（返回值走 `x8`），故入参 aggregate 基址 = `x22`，出参基址 = `x19`。|
| `0x1003a5b08 ldr d8,[x20,#0xe0]` | 取 self 偏移 `+0xe0` 的 Double（后面作为 `_FrameLayout` 的 width 机器字 `fmov x21,d8`，见 `0x1003a5bc8`）。|
| `0x1003a5ba0 ldp x25,x26,[x22,#0x120]`；`0x1003a5ba4 ldp x27,x28,[x22,#0x130]`；`0x1003a5ba8 ldp x23,x22,[x22,#0x140]` | 三组 16 字节值**先读**自输入 aggregate 的三个槽。|
| `0x1003a5bdc/0x1003a5be8/0x1003a5bf4 bl 0x1000c20e0` | 三组 pair 各过一次同一 helper（`x0,x1` = pair 两字），形态与 String/Swift 对象所有权 retain 一致。|
| `0x1003a5c00 bl 0x100974318` → `$s7SwiftUI9AlignmentV10topLeadingACvgZ` | 取 `SwiftUI.Alignment.topLeading`。|
| `0x1003a5c0c add x8,sp,#0x48`；`0x1003a5c10 mov x0,x21`；`0x1003a5c14 mov w1,#0`；`0x1003a5c18 mov x2,#0`；`0x1003a5c1c mov w3,#1`；`0x1003a5c20 bl 0x100972fec` | `0x100972fec = $s7SwiftUI12_FrameLayoutV5width6height9alignmentAC12CoreGraphics7CGFloatVSg_AjA9AlignmentVtcfC`，即 `_FrameLayout.init(width:height:alignment:)`；width = `self+0xe0` 的 Double，height 为空档写法，alignment = topLeading。|
| `0x1003a5ccc stp q0,q1,[x19,#0x150]`；`0x1003a5cd4 str q0,[x19,#0x170]` | 把 `_FrameLayout`（0x30 字节）追加到输出 aggregate 的 `+0x150..+0x180`。|
| `0x1003a5cb8/cbc/cc0 stp …, [x19,#0x120/#0x130/#0x140]` | 三组 pair 原样写回输出同偏移（**复制**，非构造）。|

**可證实的语义**：这是某个 0x150 字节 View 值类型的「`.frame(width:height:alignment:)` / 包一层 `ModifiedContent<Self,_FrameLayout>`」类方法：输入 self（0x150），输出 `{ self 的（部分重建的）拷贝, _FrameLayout }`（0x180）。三签名在该函数里只被 **load → retain → store**，没有任何哈希、拼接、`String` 字面量构造指令（`0x1003a5a70..0x1003a5cf8` 区间内 `adrp+add` 命中的可读字符串为 0 条）。

### 1.2 零入边：四类指针形态全扫，全部 0 命中

| 扫描 | 目标集合 | 命中 |
|---|---|---:|
| `bl/b 0x1003a5a70`（全 `full.asm`） | `0x1003a5a70` | 1 条，且仅为同页 `0x1003a5cfc: b 0x1003a5a70` |
| `adrp+add` / `adrp+ldr`（`memref`，全 2.48M 指令行） | `0x1003a5a70` 及其所在页 `0x1003a5000` | 0 |
| 4 字节 Swift 相对指针（全文件，含 ±1 indirectable） | `0x1003a5a70` | 0 |
| Mach-O rebase（`fixups.pkl`，chained-fixup 编码的绝对指针） | `0x1003a5a70` | 0 |

同法复核的姊妹入口（说明方法有效，不是扫描器坏了）：

| 目标 | 命中地址 | 命中形态 |
|---|---|---|
| `0x1003a2f84` | `0x10098ea90`（`val=0xffa144f4`） | 4 字节相对指针 → **witness 槽** |
| `0x1003a2f8c` | 无 | 0 命中（该入口在本镜像里同样无入边，见 1.3） |
| `0x1003a2fcc` | `0x10098ea98`（`val=0xffa14534`，`-6208204`） | 4 字节相对指针 → **witness 槽** |

### 1.3 新证据：`0x1003a2f84` / `0x1003a2fcc` 是 Swift protocol witness，经 `swift_getWitnessTable` 惰性取表

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x100414094 adrp x8,0x100b7f000; ldr x0,[x8,#0x3b8]; cbz x0,0x1004140a4; ret` | 全局缓存槽 `0x100b7f3b8` 里已有 witness table 指针就直接返回。|
| `0x1004140ac adrp x0,0x10098e000; add x0,x0,#0xa60` | `x0 = 0x10098ea60`：**ProtocolConformanceDescriptor**（不是 witness table 本体）。|
| `0x1004140b4 adrp x1,0x100b31000; add x1,x1,#0x240` | 第二实参（类型元数据/实例化参数）。|
| `0x1004140bc bl 0x100976f64` | `0x100976f64 = swift_getWitnessTable`（stubmap 名原文）。|
| `0x1004140c0..0x1004140c8 adrp x8,0x100b7f000; add x8,x8,#0x3b8; stlr x0,[x8]` | 结果写入全局缓存并返回。|
| `0x10098ea90 / 0x10098ea98` 两个 4 字节相对指针 | 该 conformance 的 witness 表里，**第 1、第 2 个非协议槽位**分别解析到 `0x1003a2f84`、`0x1003a2fcc`。|
| `0x1003a3054`（witness 第 3 槽，`0x10098eab8 val=0xffa1459c`）、`0x1003a301c`（`0x10098eaa8 val=0xffa14574`）、`0x100415d44`（`0x10098eaa0`）、`0x10007b658/4c/54`（`0x10098eaac..0x10098eac8`）、`0x1000c63b4/e4`（`0x10098ead0/d8`） | 同表其余槽，均为「相对指针 + 4 字节附加字」的 8 字节条目，第二字指向 `0x100b31a38+8k`（成对增长的附属表）。|

**推论边界**：`0x1003a2f84`（取表第 1 槽）与 `0x1003a2fcc`（取表第 2 槽）确实是 **SwiftUI `UIViewRepresentable` conformance 的 witness**，调用方是 SwiftUI 运行时经过该 witness 表分发（**不是**本 App 的 `bl`）。因此这两个入口的 `x20`（aggregate）来自 SwiftUI 保存的值副本，producer 只能在上游 `View.body` 一侧，而本轮证明本镜像没有任何代码能静态到达 `0x1003a5a70`。

### 1.4 写入者全量枚举（数字 + 为何每条都不成立）

**枚举口径**：`writers` 扫描整个 `full.asm`，抓取所有「基址寄存器（含 `sp`）+ 立即数恰为 `#0x120` / `#0x130` / `#0x140`」的 `stp/str/stur/stnp`。

| 统计项 | 数量 | 说明 |
|---|---:|---|
| 三偏移写入站点合计 | **1963** | 全部落在 `__TEXT.__text`。|
| 其中「±0x60 字节内存在同偏移 `ldp/ldr`」的**复制式**站点 | **505** | 典型的 `ldp [src,#0x120]` → `stp [dst,#0x120]`，含已闭合的 `0x1003a5cb8..0x1003a5cc0`。|
| 其中「同一基址寄存器在 ±0x120 字节内三偏移齐全」的**三元簇** | **177** | 例：`0x1003a320c(sp)`、`0x1003a5cb8(x19)`、`0x1003bd358(x19)`、`0x100409954(x19)`、`0x10040dc04(x19)`、`0x1008cac68..` 等。|
| 其余（无邻近同偏移 load 的站点） | **1458** | 全部是**别的类型**的字段写：`[sp,#0x120..]` 帧内局部结构体初始化、`[x19/x22/x28,#0x120..]` 其它类/结构体布局。|

**为什么 1963 / 177 / 1458 条没有一条等于「三签名首写」**（逐类排除，不靠猜）：

1. **复制类（505 条）**：指令对已证明是 `ldp` 源同偏移 → `stp` 目标同偏移（例 `0x1003a5ba0→0x1003a5cb8`），值来自另一个同布局对象，按定义不是首写。
2. **三元簇（177 条）**：三元簇里被写入的基址寄存器，其对象在函数体内都能追到另一个入口（要么是 `memcpy`/`ldp` 拷来的同布局拷贝，要么是其它类型的第 `0x120/0x130/0x140` 字段，例如 `0x100409954` 一带是 9 连 `stp` 的批量初始化，`0x1003bd358` 一带是 4/5 连 `stp`）。要把它认定为「本 aggregate 的首次构造」，必须有一条**从该站点到 `0x1003a5a70` 的入边**；而 1.2 已证明该函数**零入边**，所以三元簇全部不成立。
3. **其余 1458 条**：绝大多数是 **栈帧**写（`[sp,#0x120]` 等），属于临时结构体；这些站点既不在 `0x1003a5a70` 内、也没有任何路径汇入上述两个 witness。
4. **唯一被证明与三签名有数据关系的写者**只有 `0x1003a5cb8/cbc/cc0`（复制）与 `0x1003a21a4/0x1003a217c`（aggregate→Coordinator 安装，补证 14 已闭合），二者都是搬运。

**结论（第 1 项）**：三条签名作为字段的**首条非复制 store 不存在**（严格说：静态不可达）。这不是「找不到」，而是「镜像里没有任何静态边能到达消费端」的**否定证明**——四类指针形态全 0 命中、1963 个同偏移写站点全部被归类为复制或它类型写。要闭合只能动态：在 `0x1003a5a70` 入口对 `x20` 下 watchpoint，或在 `0x1003a2f84` 下断点回读 SwiftUI 保存的值副本，再逆推它由哪个 `body` 写入。

**已查范围（供复核）**：全 `full.asm` 的 `bl/b` 文本检索；全文件 4 字节对齐 `relptr`（含 ±1）；全文件 `fixups.pkl` rebase 槽；`memref` 全量 `adrp+add`/`adrp+ldr`；`writers` 全量同偏移 store；`funcstarts.json` 函数边界；`stubmap.json` 名字解析（`swift_getWitnessTable`、`_FrameLayout.init`、`Alignment.topLeading`、`String._bridgeToObjectiveC`、`objc_msgSend`、`swift_bridgeObjectRetain`、`CustomStringConvertible.description`、`String.append(_:)`）。

---

## 二、jobs → 真分页的 direct 边：`swift_task_create` 就在链上（本轮闭合）

### 2.1 链条逐跳（每一跳都是 1 条机器指令口径）

| # | 地址 / 指令原文 | 中文解释 |
|---:|---|---|
| 1 | `0x100245ddc …` 的 `bl` 只有两条：`0x1002236a0`、`0x10035e508` | 真分页核心的直接调用者仍然只有两个（补证 13/14 的负结论不变）。|
| 2 | `0x1002236a0` 所在函数 `0x100223398 .. 0x100223900`（size 0x568） | `0x100223398` 外的唯一 `bl` 是 `0x1002b9038`。|
| 3 | `0x1002b9038 bl 0x100223398`，位于函数 `0x1002b9014 .. 0x1002b9054`（size 0x40） | 见下，这是一段 async **resume**。|
| 4 | `0x1002b9014 orr x29,x29,#0x1000000000000000`；`0x1002b9020 str x22,[sp,#0x8]`；`0x1002b9028 ldp x2,x3,[x22,#0x28]`；`0x1002b902c ldp x0,x1,[x22,#0x18]`；`0x1002b9030 ldr x20,[x22,#0x10]`；`0x1002b9034 mov w4,#0xc8` | Swift async ABI 指纹：`x29` 高位 async 标记、`x22` = swiftasync 上下文；从上下文取出 4 个实参 + 1 个 isa 指针，`w4=0xc8`。|
| 5 | `0x1002b903c str x0,[x20]`；`0x1002b9040 ldr x0,[x22,#0x8]`；`0x1002b9050 br x0` | 存回结果到调用方给的槽，取续体地址尾跳返回。|
| 6 | `0x1002b8ff4 stp x5,x6,[x22,#0x28]`；`0x1002b8ff8 stp x3,x4,[x22,#0x18]`；`0x1002b8ffc str x0,[x22,#0x10]`；`0x1002b9000 adrp x0,0x1002b9000`；`0x1002b9004 add x0,x0,#0x14`；`0x1002b9008 mov x1,#0`；`0x1002b900c mov x2,#0`；`0x1002b9010 b 0x100977114` | 配对 **async entry**：把参数存进上下文，`x0 = 0x1002b9014`（resume），`b swift_task_switch`（`0x100977114 = swift_task_switch`，stubmap 原文）。|
| 7 | `0x100ac7cbc`（`__swift5_as_entry`）内含相对指针 `0xff7f1338` → `0x1002b8ff4` | 镜像把 `0x1002b8ff4` 正式登记为 async entry。|
| 8 | `0x100987c48`（`__TEXT.__const`）＝ `{ rel32 → 0x1002b8ff4 ; 0x00000040 }` | async function pointer 记录，context size = `0x40`。|
| 9 | `0x100987c50` ＝ `{ rel32 → 0x1002c30a8 ; 0x00000020 }`，被 `0x1002b8a8c` 引用 | 相邻记录指向 **async thunk** `0x1002c30a8`。|
| 10 | `0x1002c3164 b 0x1002b8ff4`（函数 `0x1002c30a8 .. 0x1002c3168`，size 0xc0） | thunk 收尾尾跳到 async entry；同一 thunk 里 `0x1002c3120/0x1002c3124 adrp x9,0x1000c6000; add x9,x9,#0x3ac; 0x1002c3128 stp x22,x9,[x0]` 是标准「写 async 上下文 + swiftasync」序列。|
| 11 | `0x1002b8a88 adrp x3,0x100987000`；`0x1002b8a8c add x3,x3,#0xc50`；`0x1002b8a90 mov x0,#0`；`0x1002b8a94 mov x1,#0`；`0x1002b8a98 mov x2,x25`；`0x1002b8a9c mov x4,x19`；`0x1002b8aa0 bl 0x10020dd28` | **创建任务**：`x3` = 上面那条 async function pointer 记录。|
| 12 | `0x10020dd28`（size 0x270）内 `0x10020deec bl 0x1009770cc`、`0x10020df78 bl 0x1009770cc`；`0x1009770cc = swift_task_create` | 这就是 **`swift_task_create`** 的调用点（两条分支：已有 TaskGroup / 普通 Task）。|

**第 2 项结论**：`jobs → 真分页` 的 direct 边**存在**，并且在链上**确实有 `swift_task_create` + async 闭包**：

```
0x1002b8a88..0x1002b8aa0  (函数 0x1002b87d4 内)
   └─ x3 = 0x100987c50 (async fn ptr) → 0x1002c30a8 (thunk) → 0x1002b8ff4 (entry) / 0x1002b9014 (resume)
        └─ 0x1002b9038 bl 0x100223398
             └─ 0x1002236a0 bl 0x100245ddc   ← 真分页
   └─ bl 0x10020dd28 ── 0x10020deec / 0x10020df78 bl swift_task_create
```

### 2.2 第二个真分页 caller 的同构链条

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x10035e508 bl 0x100245ddc`，所在函数 `0x10035db80 .. 0x10035eaf0` | 第二个真分页 caller。|
| `0x10035db80` 的唯一 `bl` 在 `0x10035db54`，位于函数 `0x10035db2c .. 0x10035db80`（size 0x54） | 又是一个 async resume。|
| `0x10035db2c orr x29,x29,#0x1000000000000000`；`0x10035db44 ldp x0,x2,[x22,#0x18]`；`0x10035db48 ldrb w1,[x22,#0x28]`；`0x10035db4c ldr x8,[x22,#0x10]`；`0x10035db54 bl 0x10035db80`；`0x10035db7c br x0` | 与 2.1 同构：从 swiftasync 上下文取参、调目标、尾跳续体。|
| `0x10035db0c .. 0x10035db28`：`adrp x0,0x10035d000`；`add x0,x0,#0x1c`；`mov x1,#0`；`mov x2,#0`；`b swift_task_switch` | 配对 async entry（首址 `0x10035db0c`）。|
| `0x100ac7d10`（`__swift5_as_entry`）→ `0x10035db0c` | 登记为 async entry。|
| `0x1003e9ed8 .. 0x1003e9f84` 内 `0x1003e9f80 b 0x10035db0c`，其 async function pointer 记录在 `0x10098ccf0` | 对应 thunk（`0x1003e9ed8`）；该记录在本轮 `memref`／`relptr`／rebase 三类扫描里**均未查到代码引用**（见未证实项）。|

---

## 三、真分页函数的触发方（谁在何时调）

### 3.1 已闭合的部分（机器事实）

| 层级 | 地址 | 事实 |
|---|---|---|
| 真分页 | `0x100245ddc` | 只有 `0x1002236a0`、`0x10035e508` 两条 `bl`。|
| 第 1 层 | `0x100223398` / `0x10035db80` | 分别只被 `0x1002b9038` / `0x10035db54` 调用。|
| 第 2 层 | `0x1002b9014` / `0x10035db2c` | async resume（`orr x29,… ; str x22,[sp,#8] ; … br x0`）。|
| 第 3 层 | `0x1002b8ff4` / `0x10035db0c` | 对应 async entry（`b swift_task_switch`），都登记在 `__swift5_as_entry`（`0x100ac7cbc` / `0x100ac7d10`）。|
| 第 4 层 | `0x1002b8a88..0x1002b8aa0` | 在函数 `0x1002b87d4` 内，以 `x3 = 0x100987c50` 调 `0x10020dd28`；`0x10020dd28` 内含 `swift_task_create`。|
| 第 5 层 | `0x1002b87d4` | 自身是 async 函数 `0x1002b8738` 的 resume：`0x1002b87b4 adrp x0,0x1002b8000`；`0x1002b87b8 add x0,x0,#0x7d4`；`0x1002b87d0 b swift_task_switch`。|
| 第 6 层 | `0x1002b8738` | 在 `__swift5_as_entry` 登记（`0x100ac7cb8` → `0x1002b8738`）；其 async function pointer 记录为 `0x100987c28 = {rel32 → 0x1002b8738 ; 0x00000110}`。|

**因此**：真分页是在一个 **Swift `Task`**（由 `0x10020dd28` → `swift_task_create` 创建）里被调用的；该 Task 的创建点在 async 函数 `0x1002b8738` 的续体 `0x1002b87d4` 中（`0x1002b8a88` 起）。TXT 分页因此是「异步任务化」的，而不是同步调用。

### 3.2 未闭合的部分（严格标注）

- `0x1002b8738` 的上游调用者：`memref`（`adrp+add`/`adrp+ldr`）、`relptr`（4 字节相对指针）、rebase 三类扫描对 `0x1002b8738` 与记录 `0x100987c28` **都是 0 命中**；唯一命中是 `__eh_frame` 的 FDE（`rel@0x100aef2c4`）。所以「由哪个 SwiftUI 事件/状态变化触发」本轮不成立。
- 与 `ReaderPaginationJobs`（`meta_all.json`：`ptr=0x100ac5460, desc=0x1009d9990, flags=0x81800050, fields=["$defaultActor","jobs"]`，即一个 **actor**）的直接绑定，本轮**没有**取得指令级桥接：`ReaderPaginationJobs` 的类型描述符只给出两个存储字段，`0x1002b8738` / `0x1002b87d4` 内也没有任何可读字符串（`strs` 扫描该区间 0 条）。
- 「何时」：Task 创建点上下文是 async 状态机（`0x1002b87d4` 里可见 `[x22,#0xb0]` 存 `x19`、`[x22,#0xb8]` 存 `x20`、`[x22,#0xc0]` 存 `x23` 等多处续体槽写入），本轮没有枚举完整状态编号；只能说触发发生在该 async 函数恢复执行到 `0x1002b8a88` 时。

---

## 四、页缓存：key → 页对象的取用链

### 4.1 取用函数 `0x10021f4f0`（size 0xd4，`ReaderPageRangeMemoryCache`）

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x10021f504 mov x21,x3`；`0x10021f508 mov x22,x2`；`0x10021f50c mov x23,x1`；`0x10021f510 mov x24,x0` | 四个实参保存；`self` 走 `x20`（Swift 间接返回约定）。|
| `0x10021f514 ldr x19,[x20,#0x10]` | `self+0x10` = 锁对象（字段名来自 `ReaderPageRangeMemoryCache` 的 field descriptor：`lock,diskLock,cache,keys,generations`）。|
| `0x10021f518/0x10021f51c` + `0x10021f524 bl objc_msgSend` | 向锁发 selector（槽 `0x100b64560`）→ 上锁。|
| `0x10021f528 ldr x20,[x20,#0x20]` | `self+0x20` = **NSCache**（第 3 个字段 `cache`）。|
| `0x10021f52c..0x10021f538` + `0x10021f53c bl 0x100243bec` | 用原 4 个实参调 key builder，返回 Swift String（pair）。|
| `0x10021f544 bl 0x100974948` | `$sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF` → 桥成 `NSString`。|
| `0x10021f554 ldr x1,[x8,#0xf98]`；`0x10021f558..0x10021f564 bl objc_msgSend` | selector 槽 `0x100b64f98` 的内容是 `objectForKey:`（`sel_all.txt` 原文），对 NSCache 发送。|
| `0x10021f568 bl 0x100976a54` | `objc_retainAutoreleasedReturnValue`。|
| `0x10021f578 cbz x21,0x10021f598` | 取到 nil 则 `x20=0`（返回 nil）。|
| `0x10021f57c adrp x8,0x100b75000`；`0x10021f580 ldr x8,[x8,#0x790]`；`0x10021f584 ldr x20,[x21,x8]` | 全局 `0x100b75790` 的文件原始值 = `0x0000000000000008`，故是 `ldr x20,[x21,#8]`：取返回对象 `+8` 的字段。|
| `0x10021f588 mov x0,x20`；`0x10021f58c bl swift_bridgeObjectRetain`；`0x10021f590 bl objc_release` | 保留该字段值，再释放容器对象（典型的「从包装对象里取字段并 retain」）。|
| `0x10021f5a0..0x10021f5a8` | 向同一把锁发解锁 selector（槽 `0x100b64568`）。|
| `0x10021f5ac mov x0,x20`；`0x10021f5c0 ret` | 返回该字段（页数组/页对象容器）。|

### 4.2 key builder `0x100243bec`（size 0x184）：`'-'` 分隔的 `description` 串

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x100243c08/0c/10/14 mov x19,x3; x21,x2; x22,x1; x20,x0` | 4 个实参与取用函数同一批次。|
| `0x100243c18 mov x0,#0`；`0x100243c1c bl 0x100972824` | `$s10Foundation4UUIDVMa`（拿 UUID 的 metadata）。|
| `0x100243c2c/0x100243c38`：`adrp x0,0x100b6f000; add x0,x0,#0xcf8`、`ldr x3,[x3,#0x760]`、`mov w1,#0xff`；`0x100243c40 bl 0x100248b50` | 一个尚未解名的 helper（x0 指向 `0x100b6fcf8` 的字面量/描述符，`w1=0xff`）。|
| `0x100243c48/0x100243c4c bl 0x100975ddc` | `$ss23CustomStringConvertibleP11descriptionSSvgTj`：取 `description`（String）。|
| `0x100243c50 stp x0,x1,[sp,#0x10]`；`0x100243c54 add x20,sp,#0x10` | 结果 String 落栈，`x20` 作为 append 的 inout self。|
| `0x100243c58 mov w0,#0x2d`；`0x100243c5c mov x1,#-0x1f00000000000000`（= `0xE100000000000000`）；`0x100243c60 bl 0x100974c60` | `$sSS6appendyySSF`：追加 **`'-'`**（`0x2d`，小字符串编码 `0xE1…`）。|
| `0x100243c64 bl 0x1001bdce0` → `0x100243c70 ldrsw x8,[x0,#0x24]`；`0x100243c74 ldr x8,[x22,x8]` | 从元数据/上下文字段偏移表取值（`x22` 是实参给的 metadata，索引 `0x24`），再 `description` 化后追加。|
| `0x100243ca0/0x100243cb0/0x100243cb4/0x100243cbc bl 0x100974c60`（重复出现 `w0=0x2d`） | 反复追加 `'-'` 分隔符。|
| `0x100243cc0 ldrsw x8,[x25,#0x1c]; 0x100243cc4 ldr x8,[x22,x8]`；`0x100243d00 ldrsw x8,[x25,#0x20]; 0x100243d04 ldr x8,[x22,x8]` | 依次再取两组字段（偏移索引 `0x1c`、`0x20`）→ `description` → 追加。|

**可證实的 key 形态**：一个由 `'-'` 连接若干分量（各分量为对应值的 `CustomStringConvertible.description`）的 Swift String；分量来源是两处 metadata 参数（`x22`/`x21`）经字段偏移表索引（`+0x1c`、`+0x20`、`+0x24`）读出的值。**未证实**：分量的业务名（BookID/页范围/签名/generation 之类均未取得源级名），以及 `0x100248b50`、`0x1001bdce0` 两个 helper 的语义。

### 4.3 上层调用：命中则直接用，未命中才走计算

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x10021f5c4 .. 0x10021f85c`（size 0x298）= 上层 API；`0x10021f5e4..f0` 保存 4 个实参；`0x10021f5f8 bl 0x1009724e8` 取元数据；`0x10021f604..0x10021f644` 按 metadata 的 value-witness size 做动态 alloca（`ldr x8,[x19,#0x40]` 取 size、`blr x16` 取 `swift_allocObject`-类 stub） | 分配与值类型同尺寸的栈副本（两处：`x21`、`x22`）。|
| `0x10021f660..0x10021f674 bl 0x10021f4f0` | 用同样 4 个实参查缓存（`x20` = 单例/自持对象，来自 `0x10021f65c ldr x27,[x8,#0x240]`）。|
| `0x10021f67c cbnz x0,0x10021f7ec` | **命中**：跳 `0x10021f7ec`（直接消费取回的字段）。|
| `0x10021f680 mov x0,x26`；`0x10021f688 bl 0x10021e8f0` | **未命中**：走计算路径 `0x10021e8f0`（该函数内可见 `0x10021ed34/0x10021ed78 bl 0x100975ddc`、`0x10021ecfc/0x10021ed40 bl 0x100974c60` 等拼串动作，以及 `0x10021ee40 bl 0x100229238`、`0x10021ee7c bl 0x10023f694`、`0x10021efe0 bl 0x100243054` 等子调用）。|
| `0x10021f698 ldrsw x8,[x0,#0x24]`；`0x10021f69c ldr x8,[x25,x8]`；`0x10021f6a0..0x10021f6ac` 构造 `0x3976`/`0x2d…` 字面量 | 未命中路径同样做字段→字符串构造（与 key builder 同风格的 `'-'`）。|

**第 4 项结论（取用链，全部有指令支撑）**：

```
0x10021f5c4 (上层 API, 4 实参)
  ├─ 动态 alloca 值类型副本
  ├─ bl 0x10021f4f0
  │    ├─ lock(self+0x10)
  │    ├─ bl 0x100243bec  → Swift String（'-' 连接的 description）
  │    ├─ bl 0x100974948  → NSString
  │    ├─ objc_msgSend(NSCache@self+0x20, "objectForKey:", key)
  │    ├─ nil? → 返回 0
  │    ├─ [ret + 8]  （全局 0x100b75790 常量 = 8）
  │    ├─ swift_bridgeObjectRetain
  │    ├─ unlock(self+0x10)
  │    └─ ret x20
  ├─ 非 nil → 0x10021f7ec（命中消费）
  └─ nil    → bl 0x10021e8f0（未命中计算，内部再拼串/取子结果）
```
容量限制沿用补证 14 的原文证据：`setCountLimit:` = `0x60`(96)、`setTotalCostLimit:` = `0x7530`(30000)，选择子槽 `0x100b64ff8` / `0x100b64ff0`。

---

## 本轮闭合

1. **`0x1003a5a70` 零入边（四形态全 0）**：`bl/b` 仅 1 条同页尾跳（`0x1003a5cfc`）；`adrp+add`/`adrp+ldr` 0 条；4 字节相对指针（含 ±1）0 条；rebase 0 条。⇒ 该函数的输入 aggregate 在静态图里无 producer。
2. **`0x1003a2f84`/`0x1003a2fcc` 的类型归属**：它们是 `0x10098ea60` 这个 conformance 的 witness 槽，取表路径 = `0x100414094` 惰性 helper → `0x10098ea60` + `bl swift_getWitnessTable`（`0x1004140bc`）→ 缓存回 `0x100b7f3b8`（`0x1004140c8 stlr`）。⇒ 调用方是 SwiftUI 运行时，不是 App 的 `bl`。
3. **`0x1003a5a70` 语义**：Swift「间接返回方法」——`x8` 出参 0x180、`x20` self 0x150；尾部 `bl 0x100972fec`（`_FrameLayout.init(width:height:alignment:)`）+ `0x100974318`（`Alignment.topLeading`），width 取 `self+0xe0`；三组 pair 只做 retain-copy（`0x1003a5bdc/be8/bf4` → `0x1003a5cb8/cbc/cc0`）。
4. **写入者枚举数字**：同偏移 store 共 1963 条（复制式 505、三元簇 177、其余 1458），逐类排除理由见 1.4。
5. **jobs → 真分页的 direct 边成立，且含 `swift_task_create`**：`0x1002b8a88..0x1002b8aa0 bl 0x10020dd28`（`x3=0x100987c50`）→ `0x10020deec`/`0x10020df78 bl swift_task_create` → async thunk `0x1002c30a8`（`0x1002c3164 b 0x1002b8ff4`）→ async entry `0x1002b8ff4`（`__swift5_as_entry` `0x100ac7cbc`）→ resume `0x1002b9014` → `0x1002b9038 bl 0x100223398` → `0x1002236a0 bl 0x100245ddc`。
6. **第二个真分页 caller 的同构 async 归属**：`0x10035db0c`（entry，`__swift5_as_entry` `0x100ac7d10`）→ `0x10035db2c`（resume）→ `0x10035db54 bl 0x10035db80` → `0x10035e508 bl 0x100245ddc`；thunk `0x1003e9ed8` 在 `0x1003e9f80 b 0x10035db0c`。
7. **触发方第 5/6 层**：Task 创建点位于 `0x1002b87d4`（async 函数 `0x1002b8738` 的 resume，`0x1002b87b4/b7b8/b7d0`），`0x1002b8738` 登记在 `__swift5_as_entry` `0x100ac7cb8`，async fn ptr 记录 `0x100987c28`（ctx size `0x110`）。
8. **页缓存取用函数 `0x10021f4f0` 全量闭合**：锁 `self+0x10`、NSCache `self+0x20`、`objectForKey:`（selref `0x100b64f98`）、字段偏移常量 `8`（`0x100b75790`）、retain/release 次序、解锁返回。
9. **key builder `0x100243bec` 的形态闭合**：`String.append`（`0x100974c60`）反复追加 `'-'`（`0x2d` / `0xE100000000000000`）与 `CustomStringConvertible.description`（`0x100975ddc`）；分量来自 metadata 字段偏移索引 `+0x1c/+0x20/+0x24`。
10. **上层 API 分流**：`0x10021f5c4` 命中 → `0x10021f7ec`，未命中 → `bl 0x10021e8f0`。

## 本轮未证实及已查范围

1. **三签名的首条非复制 store（仍未闭合）**。
   已查：`bl/b` 文本检索；全文件 4 字节相对指针（含 ±1）；`fixups.pkl` rebase；`memref` 全量 `adrp+add`/`adrp+ldr`；`writers` 全量同偏移 store（1963 条，逐条归到 505/177/1458 三类）；`funcstarts.json` 边界；`strs` 扫描函数内字面量（0 条）。
   为什么仍不成立：消费端零入边 ⇒ 任何写入点都无法被证明「汇入该 aggregate」；`0x1003a5cb8/cbc/cc0` 仍是复制，`0x1003a21a4/0x1003a217c` 仍是安装。
   建议下一步：动态 watchpoint（`0x1003a5a70` 入口读 `x20` 后对 `[x20+0x120..]` 设 watch，或 `0x1003a2f84` 断点回读 SwiftUI 保存的副本），才能拿到 producer 的 PC。
2. **三组 pair 的源级字段名/类型**：只知道 `Coordinator`（`desc 0x1009db504`）有字段 `layoutSignature, attributedSignature, attributedText, colorSignature`，以及 aggregate `+0x130/+0x140` 被安装进 Coordinator 两个槽（补证 14）；**未证实** `+0x120/+0x130/+0x140` 与这三个 signature 字段的一一对应。
3. **`0x1002b8738` / `0x1002b87d4` / `0x10035db0c` 的上游调用者**：`memref`、4 字节相对指针、rebase 三类扫描对 `0x1002b8738`、`0x987c28`、`0x10035db0c`（除 `0x100ac7d10` 的 `__swift5_as_entry` 登记外）均无代码引用；对记录 `0x10098ccf0`（thunk `0x1003e9ed8`）也未查到引用。只在 `__eh_frame` 有 FDE 相对指针（`0x100aef2c4`、`0x100af1fb4`、`0x100af0e9c` 等）。⇒ 「哪个 SwiftUI 事件触发」未证实。
4. **`0x1002b8738` 与 `ReaderPaginationJobs`（actor，`0x100ac5460`/`0x1009d9990`）的绑定**：该类型只有 `$defaultActor`、`jobs` 两个存储字段，没有能在静态上连到 `0x1002b8738` 的方法表/字符串证据；本轮不宣称「这就是 ReaderPaginationJobs 的任务」。已查：`meta_all.json` 类型链、`strs`（该区间 0 字面量）、`stubmap` 名字解析、`relptr`（0x1003a… 之外无命中）。
5. **`0x10020dd28` 的精确 Swift API 名**（`Task { }` / `Task.detached` / `group.addTask` 之一）：只证明它内部有两条 `bl swift_task_create` 并接收 `x3=async fn ptr`、`x4=context`；未见可读符号名。
6. **`0x100243bec` 的 `0x100248b50`、`0x1001bdce0` 两个 helper 语义**；以及 key 分量的业务名（书 ID / 页范围 / 样式签名 / generation）。已查：`stubmap.json` 均无名字（说明是内部实现函数），`0x100b6fcf8`/`0x100b19730`/`0x100b19760` 三个数据槽未解码。
7. **缓存值对象 `+8` 字段的类型归属**：`0x21f584 ldr x20,[x21,#8]`；`meta_all.json` 里该缓存内嵌 `Value` 类型只有字段 `pages` 一枚，但 `+8` 的物理偏移只能证明是「ObjC 风格对象的第一 ivar 位」，不能直接断言 `pages`（Swift 类的第一存储属性通常落在 `+0x10`）。标为待验证。
8. **未命中路径 `0x10021e8f0` 是否最终调到 `0x100223398` / `0x10035db80` / `0x100245ddc`**：本轮只列了它的被调列表（`0x100229238`、`0x10023f694`、`0x100243054`、`0x10020b2e0`、`0x10021b3ac`、`0x10021ebac` 等），未做逐条展开；`0x100245ddc` 的直接调用者仍严格只有两条，故它若到达真分页必须经由这两个 caller，本轮未证实。

## 证据索引

| 主题 | 地址 | 关键原文 / 可复核事实 |
|---|---:|---|
| 三签名 consumer | `0x1003a5a70..0x1003a5cf8` | `ldp [x22,#0x120/130/140]` → `bl 0x1000c20e0` ×3 → `stp [x19,#0x120/130/140]` |
| consumer 包装 FrameLayout | `0x1003a5c00`/`0x1003a5c20`/`0x1003a5ccc` | `Alignment.topLeading` + `_FrameLayout.init` → 写 `+0x150..0x180` |
| consumer 零入边 | 全镜像 | `b 0x1003a5a70` 仅 `0x1003a5cfc`；relptr/memref/rebase 0 |
| witness 取表 | `0x100414094..0x1004140d0` | `x0=0x10098ea60`；`bl swift_getWitnessTable`；结果存 `0x100b7f3b8` |
| witness 槽 | `0x10098ea90`/`0x10098ea98` | `0xffa144f4`→`0x1003a2f84`；`0xffa14534`→`0x1003a2fcc` |
| 真分页 A | `0x1002236a0`/`0x1002b9038` | `bl 0x100245ddc`；`bl 0x100223398` |
| async entry/resume A | `0x1002b8ff4`/`0x1002b9014` | `stp x3,x4,[x22,#0x18]`+`b swift_task_switch`；`br x0` |
| as_entry 登记 A | `0x100ac7cbc` | `0xff7f1338` → `0x1002b8ff4` |
| async 记录 | `0x100987c48`/`0x100987c50` | `{→0x1002b8ff4, 0x40}`；`{→0x1002c30a8, 0x20}`（后者被 `0x1002b8a8c` 引用） |
| thunk A | `0x1002c30a8..0x1002c3168` | `0x1002c3164 b 0x1002b8ff4` |
| Task 创建 | `0x1002b8a88..0x1002b8aa0` | `x3=0x100987c50`；`bl 0x10020dd28` |
| swift_task_create | `0x10020deec`/`0x10020df78` | `bl 0x1009770cc`（stubmap = `swift_task_create`） |
| Task 创建点上层 | `0x1002b8738`/`0x1002b87d4` | `0x1002b87b4/b7b8/b7d0`；`0x100ac7cb8` → `0x1002b8738` |
| 真分页 B | `0x10035db54`/`0x10035e508` | `bl 0x10035db80`；`bl 0x100245ddc` |
| async entry B | `0x10035db0c..0x10035db28` | `add x0,x0,#0x1c` + `b swift_task_switch`；`0x100ac7d10` 登记 |
| 缓存取用 | `0x10021f4f0..0x10021f5c0` | 锁 `+0x10`、`objectForKey:`、`[obj+8]`、`ret x20` |
| key builder | `0x100243bec` | `0x100974c60 String.append` 追加 `'-'`；`0x100975ddc description`；偏移索引 `+0x1c/0x20/0x24` |
| 上层分流 | `0x10021f5c4`/`0x10021f674`/`0x10021f68c` | 命中 `0x10021f7ec`；未命中 `bl 0x10021e8f0` |
| 缓存容量 | `0x10022fb04`/`0x10022fb18` | `setCountLimit: 0x60`；`setTotalCostLimit: 0x7530`（沿用补证 14） |
