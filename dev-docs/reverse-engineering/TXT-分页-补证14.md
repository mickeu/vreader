# TXT 分页补证 14：三签名首构造、jobs 任务槽与 PageRangeMemoryCache

**样本**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64/arm64e）。下列地址均为 VA；文件偏移在该镜像中为 `VA-0x100000000`。本轮严格区分已复核的机器事实与未证实项；不把 Swift 间接续体、字段名或字符串上下文扩写成调用关系。

## 已闭合（带证据）

### 1. `0x1003a5a70` 是三组 16-byte 值的 retain/copy 消费者，不是首次构造者

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x1003a5a94  mov x22,x20`；`0x1003a5a98 mov x19,x8` | 该段把入参聚合基址保存到 `x22`，把输出地址保存到 `x19`。|
| `0x1003a5ba0 ldp x25,x26,[x22,#0x120]`；`0x1003a5ba4 ldp x27,x28,[x22,#0x130]`；`0x1003a5ba8 ldp x23,x22,[x22,#0x140]` | 先从输入对象读出三个 pair；写入值在此函数之前已经存在。|
| `0x1003a5bdc/0x1003a5be8/0x1003a5bf4  bl 0x1000c20e0` | 三组 pair 分别先交同一所有权 helper。此处没有字符串拼接、哈希或字段投影指令。|
| `0x1003a5cb8 stp x25,x26,[x19,#0x120]`；`0x1003a5cbc stp x27,x28,[x19,#0x130]`；`0x1003a5cc0 stp x23,x22,[x19,#0x140]` | 三个 pair 被写回输出对象相同偏移，故是复制/retain 后的输出，不是可证明的首写。|
| `0x1003a5cfc b 0x1003a5a70` | 该邻接入口只是跳回同一实现，不能提供另一条 producer 边。|

**结论。** `+0x120/+0x130/+0x140` 在 `0x1003a5a70` 的来源是输入 aggregate；该函数不能作为三签名首次构造点。

### 2. 该 aggregate 到 Coordinator 的安装路径已闭合，但它不回答三组值的类型或首写者

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x1003a2fe8 mov x0,sp`；`0x1003a2fec mov x1,x20`；`0x1003a2ff0 mov w2,#0x150`；`0x1003a2ff4 bl memcpy` | wrapper 复制整块 `0x150`（336）字节 aggregate 到当前栈。|
| `0x1003a3004 bl 0x1003a207c` | 上述副本随后交由安装/更新路径消费。|
| `0x1003a217c ldp x0,x1,[x21,#0x130]`；`0x1003a2190 stp x0,x1,[x8]` | 输入 aggregate 的 `+0x130` pair 被替换写入一个由 metadata offset 计算的 Coordinator 字段。|
| `0x1003a21a4 ldp x0,x1,[x21,#0x140]`；`0x1003a21b8 stp x0,x1,[x8]` | 输入 aggregate 的 `+0x140` pair 同样被安装到下一 Coordinator 字段。|
| `0x1003a21cc bl 0x1003a1f34` | 安装完成后进入弱页面对象检查/更新链；此 call 不是 `0x100245ddc`。|

**结论。** 已证实“aggregate 中的 pair 被复制并安装”；未证实 aggregate nominal type、三 pair 的源级字段名、以及它是否等于此前任一 `AttributedSignature` / `LayoutSignature` / `Snapshot`。

### 3. `0x10097d370` / `0x10097d378` 不是直接代码入口，而是 Swift task 创建时交给 runtime 的 descriptor 地址；二者都能解析到同一任务前段

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x1000c8538 adrp x3,0x10097d000; 0x1000c853c add x3,x3,#0x378; ... 0x1000c8550 bl swift_task_create` | 一条分支把 `x3=0x10097d378` 传入 `swift_task_create`。|
| `0x1000c859c adrp x3,0x10097d000; 0x1000c85a0 add x3,x3,#0x370; ... 0x1000c85ac bl swift_task_create` | 另一分支把 `x3=0x10097d370` 传入 `swift_task_create`。|
| 原始字节：`0x10097d370 = a8 8c 77 ff 20 00 00 00 ...` | 以小端有符号相对值解算：`0x10097d370 + signext32(0xff778ca8) = 0x1000f6018`。|
| 原始字节：`0x10097d378 = a0 8c 77 ff 20 00 00 00 ...` | 同理：`0x10097d378 + signext32(0xff778ca0) = 0x1000f6018`。|
| `0x1000f6018...0x1000f6044 bl swift_task_alloc`；`0x1000f6058 stp x22,x9,[x0]` | 共同目标分配 task storage，并在其开头存 continuation/context pair。|
| `0x1000f6038 adrp x23,0x10097d000; 0x1000f603c add x23,x23,#0x348; 0x1000f605c ldrsw x9,[x23]; 0x1000f6060 add x3,x9,x23; 0x1000f6084 br x3` | 共同任务前段再从 `0x10097d348` 取 descriptor-relative 目标并尾跳。原始 `0x10097d348=e0 fd 76 ff`，故目标为 `0x1000ed128`。|

**结论。** `0x10097d370` 与 `0x10097d378` 是同一 Swift concurrency 任务入口描述的相邻相对记录，均导向 `0x1000f6018`，而非两个可直接反汇编的 `Task` 函数地址。`0x1000c8334` 的两条 `swift_task_create` 分支确实选择了两个不同 descriptor 地址，但本轮所见首级执行前段相同。

### 4. jobs 任务路径已能证明进入 UUID/task-switch 间接状态机；仍没有真分页 direct 边

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x1000f5f6c bl Foundation.UUID...VMa`；`0x1000f5fa4 bl swift_task_alloc`；`0x1000f5ff0 b 0x1000dff50` | 另一同簇入口创建 UUID、分配 task storage，再尾跳至状态机。|
| `0x1000dffe8 b swift_task_switch`；`0x1000e00a8 blr x8`；`0x1000e00cc blr x8`；`0x1000e0168 br x0` | 状态机随后依赖 runtime/上下文中的间接函数指针和 continuation 返回地址。机器码证实间接调用，未给出静态被调函数名。|
| `0x1000e2158...0x1000e21ec b swift_task_switch`；`0x1000e231c blr x8`；`0x1000e2340 blr x8`；`0x1000e2410 br x0` | 第二已展开续体也以 task-switch 和间接 `blr/br` 运行。|
| 全量 direct-call 复核：`0x100245ddc` 的 `bl` 仅为 `0x1002236a0` 与 `0x10035e508` | jobs 已展开范围没有 `bl 0x100245ddc`、`bl 0x1002236a0` 或 `bl 0x10035e508`。|

**结论。** `ReaderPaginationJobs` 相关 wrapper 已实证为创建 Swift task，且槽 `0x10097d370/378` 已还原到共同 async 前段；但尚无静态控制流证据证明该任务最终调用真分页。

### 5. 真分页核心的直接调用 ABI 和实参寄存器来源可复核

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x10022368c ldur x0,[x29,#-0x90]`; `0x100223690 mov x1,x22`; `0x100223694 mov x2,x23`; `0x100223698 mov x3,x20`; `0x10022369c mov w4,#0x40`; `0x1002236a0 bl 0x100245ddc` | caller A 以五个机器实参调用核心：`x0` 来自该栈帧负偏移，`x1/x2/x3` 分别来自 `x22/x23/x20`，第五实参是 `0x40`。|
| `0x10035e4e4 mov x0,x28`; `0x10035e4e8 mov x1,x23`; `0x10035e4f0 bl Foundation String bridge helper`; `0x10035e4f4 mov x20,x0`; `0x10035e4f8 mov x1,x24`; `0x10035e4fc mov x2,x19`; `0x10035e500 mov x3,x23`; `0x10035e504 mov w4,#0x40`; `0x10035e508 bl 0x100245ddc` | caller B 的 `x0` 是 bridge helper 返回值（先置入 `x20`），`x1/x2/x3` 来自 `x24/x19/x23`，同样传 `w4=0x40`。|
| `0x1002236a4 mov x19,x0`; `0x1002236a8 mov x26,x1`; `0x1002236ac stur x2,[x29,#-0x98]` | A 消费至少三字返回。|
| `0x10035e510 stur x0,[x8,#-0x100]`; `0x10035e514 mov x25,x1`; `0x10035e51c stur x2,[x8,#-0x100]` | B 同样消费至少三字返回。|

**结论。** 两处直接 caller 的寄存器数据来源已精确到机器层；没有类型 metadata/解码函数签名，因此不得将 `x0..x3` 写成 `TextReaderPageView`、`CTFramesetter`、range 或任意源级 API 实参。

### 6. `ReaderPageRangeMemoryCache` 的已证实读写路径、key 形态和容量限制

#### 6.1 generation 命中守卫

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x10021fc68 add x0,x20,#0x30`; `0x10021fc78 bl swift_beginAccess`; `0x10021fc7c ldr x20,[x20,#0x30]` | 读取 cache object 的 `+0x30` 存储，既有 field descriptor 将该字段名闭合为 `generations`。|
| `0x10021fc98 bl 0x10018c4e4`; `0x10021fca0 ldr x8,[x20,#0x38]`; `0x10021fcb0 ldr x19,[x8,x0,lsl#3]` | 对输入 key 做 Swift native Dictionary 查询，然后按 bucket index 取 value。|
| `0x10021fcc4 cmp x19,x23`; `0x10021fcd4 b.ne 0x10021fe14` | map value 与传入 `x23` 不相等即跳过命中后续。因此等值是这一读取路径继续处理的必要条件。|

#### 6.2 内存 NSCache key 的构造与读写

| 地址 / 指令原文 | 中文解释 |
|---|---|
| `0x10021fcd8 ldp x3,x26,[x29,#-0xa0]`; `0x10021fcdc mov x0,x26`; `0x10021fce0 mov x1,x24`; `0x10021fce4 mov x2,x27`; `0x10021fce8 bl 0x100243bec` | key 生成 helper 接收一个 pair（`x26`）和另一个 pair（`x24/x27`）以及 `x3`；这是已见的实参边界。helper 内部逐字段/拼接算法本轮未恢复。|
| `0x10021fd3c mov x0,x24`; `0x10021fd44 bl Foundation...bridgeToObjectiveCSo8NSString...` | `0x100243bec` 返回的 Swift String pair（保存在 `x24/x27`）被桥接为 `NSString`。|
| `0x10021fd4c ldr x4,[x28,#0x10]`; `0x10021fd54 ldr x1,[...,#0xfb8]`; `0x10021fd58 mov x0,x20`; `0x10021fd5c mov x2,x23`; `0x10021fd60 mov x3,x24`; `0x10021fd64 bl objc_msgSend` | cache object 位于 `x20`，发送的 ObjC 消息携带 ObjC 包装对象 `x23`、桥接后的 `NSString x24`，以及从 `x28+0x10` 取出的值。指令证实一次 NSCache 写/更新调用形态；selector 字符串和 value 的源级类型仍未证实。|
| `0x10021fec0 ldur x20,[x22,#0x28]`; `0x10021fed4 mov x0,x24`; `0x10021fed8 bl 0x10018c4e4`; `0x10021fee0 ldr x8,[x20,#0x38]`; `0x10021fee4 ldr x23,[x8,x0,lsl#3]` | `keys` 字段（既有 descriptor 名）中的 native Dictionary 按 `x24` 查询并取出 value。|
| `0x10021ff00 ldr x19,[x23,#0x10]`; `0x10021ff0c cmp x19,#0xc0`; `0x10021ff10 b.ls 0x10021ff8c` | 命中对象的 `+0x10` 数值不大于 `0xc0` 时走保留路径；大于时走后续替换/回调路径。该数值并未由指令证明是页数、字节数或 LRU 阈值。|

**严格 key 结论。** 已证实 key 最终是一个 Swift String pair 再桥接 `NSString`，且该 String 由 `0x100243bec` 以多个 machine-word 输入构造。**未证实** `0x100243bec` 是否使用分隔符、sanitize、书 ID、页 range、样式签名或 generation；因此本轮不能给出“逐字段/拼接步骤”的伪造答案。

#### 6.3 可确认的容量限制；无 LRU 实证

| 地址 / 指令原文 / 原始 selector | 中文解释 |
|---|---|
| `0x10022faf8 ldr x0,[x20,#0x20]`; `0x10022fafc ...`; `0x10022fb00 ldr x1,[x8,#0xff8]`; `0x10022fb04 mov w2,#0x60`; `0x10022fb08 bl objc_msgSend` | 对同一 cache ObjC 对象发送一个带 `0x60` 的 setter。`selref 0x100b64ff8 → 0x100ab891a: "setCountLimit:"`，故 count limit 是 **96**。|
| `0x10022fb0c ldr x0,[x20,#0x20]`; `0x10022fb10 ...`; `0x10022fb14 ldr x1,[x8,#0xff0]`; `0x10022fb18 mov w2,#0x7530`; `0x10022fb1c bl objc_msgSend` | 第二 setter 的 selector `selref 0x100b64ff0 → 0x100ab8f6b: "setTotalCostLimit:"`，故 total-cost limit 是 **30000**。|
| `0x10021ff00..0x10021ff10` 只有对象 `+0x10` 与 `0xc0` 的比较；`0x10021fd64` 为一次写调用 | 当前静态证据没有手工链表移动、顺序数组移位、时间戳比较、`removeObjectForKey:` 或 `removeAllObjects` 的已归属调用。|

**结论。** 内存缓存使用 NSCache 的 `countLimit=96`、`totalCostLimit=30000`。淘汰具体策略由 NSCache 运行时及系统压力决定；样本当前没有应用层 LRU/FIFO 的指令级证据，不能宣称 LRU。`0xc0` 比较仅证明某个 cache-record 内数值参与路径选择，不能改称容量。

## 未证实

1. **三签名首次构造仍未闭合。** 尚未发现并绑定到同一 `0x150` aggregate 的 `+0x120/+0x130/+0x140` 三处首个非复制 store；因此写者地址、写入值来源、上游调用者链均为未证实。`0x1003a5cb8/5cbc/5cc0` 已被反证为 copy output，不能冒充答案。
2. 三个 pair 的具体 Swift 类型、业务名称，以及与 `AttributedSignature`、`LayoutSignature`、`Snapshot` 的关系未证实。
3. `0x10097d370/378 → 0x1000f6018 → 0x1000ed128` 已闭合，但 `0x1000ed128` 后续 runtime continuation 的实际 target 尚未恢复；故 jobs 是否、何时调用 `0x1002236a0`、`0x10035e508` 或 `0x100245ddc` 未证实。
4. `0x1002236a0` / `0x10035e508` 的 machine ABI 已知；`x0..x3` 是否为 TextReaderPageView、CTFramesetter、文本、range、宽度或其它业务参数未证实。
5. `0x100243bec` 的完整 key 拼接/字段步骤未解；已知仅是其返回 String 被桥接为 NSString，不能把先前“字母/数字/_ sanitizer”概括提升为此 helper 的逐字段算法。
6. cache 的 ObjC 写消息 `0x10021fd64` 所用 selector、value 的精确类型、cost 参数语义以及 `keys`/`generations` 的精确 Swift generic key/value 类型未证实。
7. 应用层不存在 LRU 的结论不能从“暂未看到”推出；严格说法是：**本轮未发现应用层 LRU/FIFO 淘汰实现证据**。

## 证据索引

| 主题 | 地址 | 关键原文 / 可复核事实 |
|---|---:|---|
| 三 pair 输入读取 | `0x1003a5ba0..0x1003a5ba8` | 三次 `ldp` 读取 input `+0x120/+0x130/+0x140` |
| 三 pair copy 输出 | `0x1003a5cb8..0x1003a5cc0` | 三次 `stp` 写 output 同偏移 |
| aggregate wrapper | `0x1003a2fe8..0x1003a3004` | `memcpy` 0x150 后 call `0x1003a207c` |
| Coordinator 安装 | `0x1003a217c..0x1003a21c8` | input `+0x130/+0x140` pair replace-store |
| jobs 创建 task | `0x1000c8538..0x1000c8550`; `0x1000c859c..0x1000c85ac` | `x3=0x10097d378/370` → `swift_task_create` |
| slots 共同入口 | `0x10097d370/378`; `0x1000f6018` | 两 signed-relative 首 word 都解为 `0x1000f6018` |
| descriptor 尾跳 | `0x10097d348`; `0x1000f605c..0x1000f6084` | relative `0xff76fde0` → `0x1000ed128`，`br x3` |
| task switch | `0x1000dffe8`; `0x1000e00a8/cc`; `0x1000e0168` | `swift_task_switch`、`blr x8`、`br x0` |
| 真分页 A | `0x10022368c..0x1002236ac` | `x0..x3,w4=0x40` → `bl 0x100245ddc`，三字返回 |
| 真分页 B | `0x10035e4e4..0x10035e51c` | bridge 得 x0；`x1/x2/x3,w4=0x40` → 同 call |
| generation gate | `0x10021fc68..0x10021fcd4` | Dictionary lookup value 与 `x23` 比较，不等跳走 |
| key helper/bridge | `0x10021fcd8..0x10021fd44` | `0x100243bec` 返回 Swift String → `NSString` |
| NSCache 写 | `0x10021fd4c..0x10021fd64` | ObjC send 含 bridge NSString 与 value/cost 候选寄存器 |
| keys 读取/0xc0 gate | `0x10021fec0..0x10021ff10` | Dictionary lookup，value+0x10 与 `0xc0` 比较 |
| countLimit | `0x10022faf8..0x10022fb08` | selector `setCountLimit:`，`w2=0x60` |
| totalCostLimit | `0x10022fb0c..0x10022fb1c` | selector `setTotalCostLimit:`，`w2=0x7530` |

## 可直接实现的部分

以下代码只实现已被机器码证明的最小行为；key 组件及 value 类型留为调用者显式提供，不能伪造为已还原协议。

```swift
// 已证实：NSCache 限制值。
final class PageRangeMemoryCache<Value: AnyObject> {
    private let memory = NSCache<NSString, Value>()
    // generations / keys 的精确 generic 类型未证，故在移植层由调用者定义。

    init() {
        memory.countLimit = 96                 // 0x10022fb04, setCountLimit:
        memory.totalCostLimit = 30_000         // 0x10022fb18, setTotalCostLimit:
    }

    // 只表达 0x10021fcc4..fcd4 的必要门：generation 不等不得按命中处理。
    func value(for key: NSString,
               requestedGeneration: UInt64,
               cachedGeneration: UInt64?) -> Value? {
        guard cachedGeneration == requestedGeneration else { return nil }
        return memory.object(forKey: key)
    }

    // 真实 app 的 key 由 0x100243bec 生成后桥接 NSString；其字段/拼接尚未恢复，
    // 所以移植实现必须将 key 构造设计为显式、可版本化的外部策略。
    func insert(_ value: Value, for key: NSString, cost: Int) {
        memory.setObject(value, forKey: key, cost: cost)
    }
}
```

```c
// 只表达 0x1003a5a70 可证实的复制行为，不表示首次构造。
void copy_three_pairs(uint8_t *out, const uint8_t *in) {
    retain_pair(load_pair(in + 0x120)); store_pair(out + 0x120, load_pair(in + 0x120));
    retain_pair(load_pair(in + 0x130)); store_pair(out + 0x130, load_pair(in + 0x130));
    retain_pair(load_pair(in + 0x140)); store_pair(out + 0x140, load_pair(in + 0x140));
}
```

下一步应从 `0x1000ed128` 的 async frame/resume descriptor 反解回调 target，或在运行时对 `swift_task_create` 的 entry metadata 与 `0x100245ddc` 下断点；三签名则应以同一 aggregate 的动态地址 watchpoint 捕获三处首写，再回收静态 writer CFG。