# TXT 分页补证 5：三签名、页范围缓存与分页任务调度

**取证对象**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base `0x100000000`）；地址均为 vaddr。  
**口径**：本轮只把指令、ABI 调用和已解析 metadata 能直接支持的内容写为「已闭合」。字段名、相邻函数或容器外形不替代调用链证据。

## 已闭合（带证据）

### 1. 三个 signature 并非在 `0x1003a207c` 内生成；该函数执行的是「拷贝 0x150-byte 输入快照 → 安装三值」

**结论。** `0x1003a207c` 的入参快照基址是 `x21`（函数开头 `mov x21,x20`），它不构造 layout / attributed / color 三个 String，而是把 `x21+0x120/+0x130/+0x140` 的现成 String 值安装到动态转换成功的目标对象。对 layout，目标 slot 被写成一个**由整份快照复制出的 heap object 的固定 String**，不是把 `x21+0x120` 直接搬入；attributed 与 color 则直接搬入快照的两个 16-byte String 表示。

**原始指令与数据流：**

- `0x1003a20a4 mov x21,x20`：保存输入状态快照基址。
- `0x1003a20b8 bl objc_msgSend; 0x1003a20bc bl 0x1003a5904; 0x1003a20c4 mov x0,x19; 0x1003a20c8 mov x1,x22; 0x1003a20cc bl swift_dynamicCastClass`：`x19` 是待更新对象，只有 dynamic cast 成功（`0x1003a20d0 cbz x0,0x1003a21d4` 未跳）才以转换结果 `x20` 写字段。因此不能把 x19 的静态类型擅自命名；本轮仅能确认此处接收可转换的对象。
- `0x1003a2130 bl swift_allocObject`，实参 `w1=0x160`；`0x1003a2138 add x0,x0,#0x10; 0x1003a213c mov x1,x21; 0x1003a2140 mov w2,#0x150; 0x1003a2144 bl memcpy`：新对象从 `+0x10` 起复制输入快照完整 **0x150 bytes**。这给出状态快照有效载荷至少为 0x150 字节的硬证据。
- `0x1003a2148 adrp x8,0x100b7c000; 0x1003a214c ldr x8,[x8,#0x6c0]` 取 slot 值 `0x28`；`0x1003a2150 add x8,x20,x8`；`0x1003a2160 stp x9,x24,[x8]`。其中 `0x1003a2158 adrp/add x9,0x100416034`，`x24` 来自刚分配的复制对象。因此 layoutSignature 被置为一个 String 表示 `(0x100416034, copiedSnapshot)`；这是编译器生成的固定小/静态字符串首字 + bridge object 的组合，但其**文字内容及它是否是空串/固定 token，未证实**。
- `0x1003a217c ldp x0,x1,[x21,#0x130]`，随后 `0x1003a2180..2188` 取 metadata slot `0x100b7c6c8=0x38`，`0x1003a2190 stp x0,x1,[x8]`：attributedSignature 接收快照 `+0x130` 的完整 16-byte String。
- `0x1003a21a4 ldp x0,x1,[x21,#0x140]`，随后 `0x1003a21a8..21b0` 取 slot `0x100b7c6d0=0x48`，`0x1003a21b8 stp x0,x1,[x8]`：colorSignature 接收快照 `+0x140` 的完整 16-byte `String?` 表示。
- 三次 String 存储均有所有权处理：layout 后 `0x1003a216c bl 0x100413f98` 与 `0x1003a2178 bl 0x10009ce30`；attributed 后 `0x1003a2194 bl 0x1000c20e0` 与 `0x1003a21a0 bl 0x10009ce30`；color 后 `0x1003a21bc bl 0x1000c20e0` 与 `0x1003a21c8 bl 0x10009ce30`。这是 Swift String 值而非普通整数的机器码佐证。

**可直接实现的、证据限定的伪代码：**

```c
// StateSnapshot 的其它字段、三个签名的「源代码含义」不在本轮擅自命名。
void installSnapshot(UnknownTarget *target, StateSnapshot *s) {
    Coordinator *c = dynamicCastToExpectedCoordinator(target);
    if (!c) return;

    void *copy = swift_allocObject(/* metadata 0x100b3108b8 */, 0x160, 7);
    memcpy((char *)copy + 0x10, s, 0x150);
    c->layoutSignature = String{ .word0 = 0x100416034, .word1 = (uintptr_t)copy };
    c->attributedSignature = *(String *)((char *)s + 0x130);
    c->colorSignature = *(OptionalString *)((char *)s + 0x140);
    helper_1003a1f34(c);
}
```

这里 `Coordinator` 仅指已有 metadata 链已闭合的 `TextReaderPageView.Coordinator`；layout 的固定 String 的**源码文字、hash、分隔符**并未从该两字表示还原，故伪代码不把它伪造为具体文本。

### 2. 已闭合：两个安装入口是对同一 0x150-byte 快照的 `make/updateUIView` 风格包装；三签名的生产函数尚未到达

**证据。** 全量反汇编对 `0x1003a207c` 仅有一处直接 `bl`：`0x1003a3004 bl 0x1003a207c`。其包装函数 `0x1003a2fcc` 在调用前执行：

```asm
0x1003a2fe0  mov x19,x1
0x1003a2fe4  mov x21,x0
0x1003a2fe8  mov x0,sp
0x1003a2fec  mov x1,x20
0x1003a2ff0  mov w2,#0x150
0x1003a2ff4  bl memcpy
0x1003a2ff8  mov x20,sp
0x1003a2ffc  mov x0,x21
0x1003a3000  mov x1,x19
0x1003a3004  bl 0x1003a207c
```

中文解释：wrapper 自身也把 `x20` 所指 0x150-byte 值复制到栈，再以该栈副本为 `x20` 调入安装函数。这闭合了「快照按值传递」这一层；**没有闭合**该快照是谁构造、+0x130/+0x140 的 producer、String interpolation / append / Hasher 调用。

同一区的另一包装入口 `0x1003a2f84..2fb4` 也 `memcpy(...,0x150)` 后调用 `0x1003a1c6c`（`0x1003a2fb4`）；后者用相同的写入协议创建/配置目标对象：`0x1003a1d48 ldp x0,x1,[x21,#0x130]` → `stp` 到 `+0x38`，`0x1003a1d74 ldp x0,x1,[x21,#0x140]` → `stp` 到 `+0x48`。因此这两个路径共同消费同一尺寸、同一布局的状态值。

### 3. `0x1003a1f34` 的真实行为已闭合为「持有的页面对象缺失时构建并弱缓存」；它不是三 String equality 比较器，也没有调用 CoreText 分页函数

**结论。** `0x1003a1f34` 并未读取 layoutSignature（+0x28）、attributedSignature（+0x38）和 colorSignature（+0x48）的两字 String 内容并作 equality；其控制条件是一个强引用/optional 槽是否为零和一个 weak 槽是否可取回对象。weak 为空时它 alloc/init 一个 ObjC 对象并写回 weak slot。函数内无对 `0x100245ddc` 的 `bl`，也无 `CTFramesetterCreateFrame`、`CTFrameDraw` 或 `setNeedsDisplay` 的直接调用，因此不能把它报告为「签名改变后的重分页/重绘分支」。

**原始指令：**

- `0x1003a1f48 adrp ...; 0x1003a1f4c ldr x8,[x8,#0x6c8]; 0x1003a1f50 ldr x19,[x20,x8]`：取 metadata slot `0x100b7c6c8`（值为 `0x38`）处的首 word 到 x19。这里的 slot 与既有 Coordinator 的 attributedSignature offset 相同；但**只读取首 word 并作零判断，不是调用 String equality**。
- `0x1003a1f54..1f60` 取 slot `0x100b7c6d8` 并对 `x20+slot` 执行 `swift_unknownObjectWeakLoadStrong`；结果在 x2。
- `0x1003a1f68 cbz x19,0x1003a1f84`；`0x1003a1f6c cbz x2,0x1003a1fc0`：若前一槽非零且 weak 对象非空则直接 release/return（`0x1003a1f70..1f80`）。
- 前一槽为零、weak 非空时：`0x1003a1f88..1f98` 以 x20 为 receiver 发 ObjC 消息，随后 `0x1003a1fa4..1fbc swift_unknownObjectWeakAssign(...,NULL)` 清空 weak。
- 前一槽非零、weak 为空时：`0x1003a1fc8..1fe4 objc_allocWithZone` 后 `objc_msgSend` init；`0x1003a1ff4 mov w2,#1`、`0x1003a200c mov w2,#0` 是两个 ObjC setter 的 Bool 实参；`0x1003a2044..204c swift_unknownObjectWeakAssign` 写入新对象。
- 通过 `rg` 全文件核对，`0x100245ddc` 的直接 `bl` 只有 `0x1002236a0`、`0x10035e508` 两处；`0x1003a1f34` 不在其中。故「`0x1003a1f34` 触发 CoreText 分页」被**排除为本函数的直接调用事实**。

**边界。** 首 word 为零是否在 Swift String ABI 中恰等同“空字符串”，或这里该 `+0x38` 事实上因对象布局不同不是 attributedSignature，仍需带运行时类型核验；本报告不将该判定升级成业务语义。无论该 slot 具体名字如何，代码未出现 String `==` 调用或两字值比较。

### 4. 三种签名「变化后的差异后果」仍未闭合；但现已排除两种错误归因

1. **未找到**对三个两字 String 的 equality helper 返回 flag，故 layout / attributed / color 各自「是否变化」的比较分支仍未证实。
2. **已排除**把 `0x1003a1f34` 误写为上述比较器或 CoreText 分页触发器：见第 3 节的完整 control flow 和 `0x100245ddc` 唯二 direct caller。
3. **未证实** layout 变是否走 `0x100245ddc`、attributed 变是否重建 NSAttributedString、color 变是否仅 `setNeedsDisplay`。亦未取得任一 `setNeedsDisplay` selector 的 receiver 链与这三个 slot 的数据依赖，禁止作为实现结论。

### 5. `ReaderPaginationJobs`：已闭合「以 UUID 为键的 actor jobs 容器、同键复用/取消、callback、异步任务创建」

**结论。** 这个 actor 的 `jobs` 至少是以 `Foundation.UUID` 值查找的 Swift 原生哈希容器：`0x100230ab8` 先对传入 UUID 查表；命中时直接调用已存元素的函数指针（传入 `w1=0,w2=1`）；不命中时可按入口 flag 决定建立 task 或取消已取出的 job。该结论比「泛型容器」更强，因为机器码直接调用 `Foundation.UUID.==`，并且 key 入参一路传给查表 helper。

**机制证据：**

- actor / jobs 字段：metadata 已闭合 `ReaderPaginationJobs` descriptor `0x1009d9990` → field descriptor `0x100aa646c`（`$defaultActor,jobs`）；主实现 `0x100230ab8`。
- 受 actor 共享状态访问：`0x100230c38 add x0,x20,#0x70; 0x100230c48 bl swift_beginAccess`，随后 `0x100230c50 ldr x20,[x20,#0x70]` 取容器；写回/结束处为 `0x100230da0..0xdd8` 的第二个 `swift_beginAccess`、容器 update helper、`swift_endAccess`。
- 查找：`0x100230c54 ldr x8,[x20,#0x10]; 0x100230c58 cbz x8,0x100230ca0`；非空时 `0x100230c68 mov x0,x21; 0x100230c6c mov x1,x25; bl 0x10018c2f4`。其中 `x21` 是 `0x100230ae8 mov x21,x0` 保存的 key 参数。
- **UUID 比较的硬证据**：插入/查找返回位置以后，`0x100230d28 mov x0,x23; 0x100230d2c ldur x1,[x29,-0x88]; 0x100230d30 bl Foundation.UUID.==`。因此本方法的至少一个匹配条件确为 UUID equality，不是 bookId/styleSignature 字符串比较。
- 命中回调：`0x100230d88 mov x0,x28; 0x100230d8c mov w1,#0; 0x100230d90 mov w2,#1; 0x100230d94 mov x3,x19; 0x100230d98 blr x25`。`x25` 来自入口 `0x100230ae4 mov x25,x1`，所以它是调用者传入的函数/continuation；机器码实参明确包含 `(x28, false, true, x19)`，但四个业务参数名字未证实。
- 未命中且入口 flag bit0=1 的同型回调：`0x100230dec ldur w8,[...]; 0x100230df0 tbz w8,#0,0x100230f48`，真分支在 `0x100230e08..e18` 同样 `blr x25`，实参 `w1=0,w2=1`。
- 取消：flag bit0 为 0 时进入 `0x100230f48`；这里先以受保护 jobs 更新 helper 处理容器，随后 `0x100230f94 ldrsw x8,[x19,#0x14]; 0x100230f98 ldr x19,[x23,x8]` 取一个 job/task 引用，再由 `0x100230fc4 mov x0,x19; 0x100230fc8 bl cancel...yF` 调 Swift Concurrency `cancel`。故「此分支会执行取消」是直接事实；它是否恰为“同 UUID 旧任务合并/替换”，由于该分支的完整调用者语义尚未还原，只能写作**以该容器查找出的任务执行取消**。
- 新建异步任务：`0x100230e5c..e7c` 取 Swift concurrency priority/metadata 后调用任务创建 vtable；接着 `0x100230ed8 bl swift_allocObject`、`0x100230ee0..eef` 写入捕获项，`0x100230f20..f30` 调 `0x1000c8334`。这闭合了 task object / closure 创建这一层，不闭合其业务任务体是否调用 `0x100245ddc`。

**并发数。** 未证实。`swift_beginAccess` 是 actor 隔离/独占访问，不代表一次只能跑一个 child task；代码中未见容量常量或 semaphore / task-group max 值。

### 6. `ReaderPageRangeMemoryCache`：持久模型的字段与实体名已闭合；key、keys 容器、LRU、磁盘格式、generation 算法均未证实

**已经能确定的边界：**

- 类型链：`__swift5_types 0x100ac5458` → class descriptor `0x1009d9910` → field descriptor `0x100aa6404`；字段原始声明顺序为 `lock, diskLock, cache, keys, generations`。
- 持久页范围模型字段：`0x100aa5190` 为 `bookId,pageIndex,startOffset,length,styleSignature,layoutStartOffset,layoutEndOffset`；cstring `0x1009bab60` 是 `_TtCO10txt_reader9BookStore...CachedPageRanges`，`0x1009bad70` 是 `txt_reader.CachedPageRanges`。所以 `styleSignature` **确实被写入持久页范围记录模型**，但这不等于复合内存 cache key。
- 本轮 cstring 检索未找到该类专属 JSON 路径、文件扩展名或容量/LRU 标记；`CachedPageRanges` 是实体/类型标识，不能报告为文件名。

**为什么不越界命名 `0x10022fc00`。** 该函数是 async task frame：`0x10022fc14..1c` 将参数落在 `x22+0x88..a8`，`0x10022fc44` 起多次 `swift_task_alloc` 写 `x22+0xb0..120`，而取消清理入口 `0x10022fd80` 调 `Never...isCancelled`。这些是 coroutine frame 而非已证明的 `ReaderPageRangeMemoryCache` 实例 ivar；不能将这些偏移冒充 `lock/diskLock/cache/keys/generations`。例如 `0x10022fe34 add x0,x20,#0x70; ... swift_beginAccess` 与 `0x10022fe4c ldr x20,[x20,#0x70]` 是对从 frame `+0xa8` 取出的对象访问，仍不足以将 `+0x70` 命名为 cache 的某个声明字段。

**以下项目均未证实：**

- 内存 key 的成分（不能断言 `(bookId,pageIndex,styleSignature)`）；
- `keys` 的 Swift 容器类型、顺序，是否为 LRU/FIFO；
- 容量阈值和淘汰动作；
- 磁盘绝对路径、Core Data/SQLite/JSON 格式、读写函数；
- `generations` 的递增、比较及失效公式。

### 7. UIPageViewController：初始化确实存在，TXT 路径及 `.pageCurl` 仍未证实

- `__objc_selrefs` slot `0x100b64d08` 经 chained fixup 解为 selector `initWithTransitionStyle:navigationOrientation:options:`（methname `0x100ab6d8d`）。
- 三个 alloc 点都从 classref slot `0x100b66100`（bind import `UIPageViewController`）装 class 后 `objc_allocWithZone`：`0x10041c598..5a0`、`0x1000d7f74..7c`、`0x1000eec50..58`。
- 但 init 实参 transitionStyle 不是直写立即数 1：`0x10041c5f8..610` 的 x2 来自 x20；另两处的 x2 分别来自 x23/x22。已核对三处均未证明关联 TextReaderPageView / TXT Coordinator。因此 `.pageCurl` 以及 TXT 卷曲状态机的实际承载关系仍为**未证实**。

## 未证实

1. `StateSnapshot` 的类型 descriptor、`+0x120/+0x130/+0x140` 的生产点；三个签名的输入字段、格式字符串、分隔符、插值 ABI、Hasher/编码算法。
2. 三个 String equality 比较的调用点及其变更后动作；layout/attributed/color 任何一项触发 `0x100245ddc`、重建 attributed text、`setNeedsDisplay` 的说法均未证实。
3. `ReaderPageRangeMemoryCache` 的真实实例 field-offset vector 到访问指令的映射，以及 key / LRU / disk / generation 细节。
4. `ReaderPaginationJobs` 的 UUID 来源（book、chapter、style、页范围或其他）、job value 精确类型、是否保证同键只运行一个、并发数量、实际任务体与 `0x100245ddc` 的连接。
5. `UIPageViewController` 三处 init 中哪一处（若有）属于 TXT，及 transitionStyle 的运行时枚举值。

## 证据索引

| 主题 | 关键地址 | 可复核事实 |
|---|---|---|
| Coordinator 三字段 | `0x100aa8430`, `0x100b7c6c0/6c8/6d0` | 字段顺序；slots 为 `0x28/0x38/0x48` |
| 签名安装 | `0x1003a207c..21d0` | dynamic cast、0x150 copy、三次 store、后续 helper |
| wrapper | `0x1003a2fcc..3004` | 按值复制 0x150 bytes 后调用安装函数 |
| helper 行为 | `0x1003a1f34..2068` | weak load/assign 与 ObjC 对象创建；无 String equality / CoreText call |
| 真分页 direct caller | `0x1002236a0`, `0x10035e508` | 全文件仅两处 `bl 0x100245ddc` |
| jobs actor | `0x1009d9990`, `0x100aa646c`, `0x100230ab8` | actor 字段、UUID 查找、callback、cancel、task creation |
| 持久页范围 | `0x100aa5190`, `0x1009bab60`, `0x1009bad70` | 页面持久记录字段与 CachedPageRanges 类型/实体名 |
| UIKit pager | `0x100b64d08`, `0x10041c598`, `0x1000d7f74`, `0x1000eec50` | selector 解码与 UIPageViewController alloc |

## 可直接实现的部分

### A. 可安全复现的签名安装 ABI（仅限二进制所示动作）

```swift
// 不把 Snapshot 的业务字段、layout token 的文字内容写死。
func install(_ snapshot: UnsafeRawPointer, into target: AnyObject) {
    guard let c = target as? TextReaderPageView.Coordinator else { return }
    // 实机代码为 runtime object allocation + memcpy 0x150；高层复刻应保持快照生命周期。
    c.layoutSignature = /* 固定前缀 + 快照副本承载的 ABI String；文字未证实 */
    c.attributedSignature = loadStringRepresentation(snapshot + 0x130)
    c.colorSignature = loadOptionalStringRepresentation(snapshot + 0x140)
    // 只可调用自己的 page-object weak-cache refresh；不可据此调用 paginate。
}
```

### B. 可安全复现的 jobs 最小行为模型

```swift
actor PaginationJobs<Key: Hashable, Job: Cancellable> {
    var jobs: [Key: Job] = [:]

    // 二进制已证实：独占访问、按 UUID equality 查找、存在 cancel 路径及 callback。
    // 未证实：Key 的 UUID 从何而来，何时复用/何时替换，并行限制。
}
```

### 下一步建议

1. 从 `0x1003a2fcc` 的上游 SwiftUI view value construction 逆推 x20 快照首次写入；以 `stp [base,#0x130]`、`stp [base,#0x140]` 为锚，才能闭合字符串生产 ABI 与常量文本。
2. 对 Coordinator `+0x28/+0x38/+0x48` 的所有 `ldp/str` xref 做 def-use，特别搜索 `String.==` 的 witness 调用前后 branch；不要再把 `0x1003a1f34` 当 equality helper。
3. 继续沿 `0x100230f20 -> 0x1000c8334` 与 `0x10022ffdc -> 0x10020dab8` 的 async closure resume 函数追踪，确认 job task body能否抵达 `0x100245ddc`；并从 UUID constructor 的上游恢复 job key。
4. 需动态 metadata 或完整 generic specialization 才可给 `ReaderPageRangeMemoryCache` 的五字段绑定真实 object offsets；之后再查 cache/disk CRUD 和 generation 分支。
