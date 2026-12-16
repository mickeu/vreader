# TXT 分页补证 6：快照 producer、任务/缓存闭合增量

**对象**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base `0x100000000`）。地址均为 vaddr。  
**证据口径**：仅把可由本轮指令、已解析 Swift metadata、ObjC selector/import 直接支持的事实列为「已闭合」。未达到 caller→callee→数据流闭环者，明确列为未证实。

## 已闭合（带证据）

### 1. StateSnapshot 的一个真实 producer 已定位：`0x1003a5a70`，三签名在此按 16-byte Swift String 值落入 `+0x120/+0x130/+0x140`

**结论。** 上轮只确认 `0x1003a207c` 消费 0x150-byte snapshot；本轮已定位一条实际构造/返回该值的 producer：`0x1003a5a70`（其 thunk 为 `0x1003a5cfc`）。它以 `x19` 作结果基址，最后把三个两机器字值分别写到 `x19+0x120/+0x130/+0x140`。因此「三 slot 是 producer 产出的 16-byte Swift String ABI 值」已闭合，而非 installer 在目的对象侧临时产生。

**原始指令与解释：**

```asm
0x1003a5a94  mov x22,x20          ; 输入 aggregate 基址
0x1003a5a98  mov x19,x8           ; 返回 StateSnapshot 基址
...
0x1003a5ba0  ldp x25,x26,[x22,#0x120]
0x1003a5ba4  ldp x27,x28,[x22,#0x130]
0x1003a5ba8  ldp x23,x22,[x22,#0x140]
...
0x1003a5bdc  mov x0,x25
0x1003a5be0  mov x1,x26
0x1003a5be4  bl  0x1000c20e0     ; 对 +0x120 值执行所有权处理
0x1003a5be8  mov x0,x27
0x1003a5bec  mov x1,x28
0x1003a5bf0  bl  0x1000c20e0     ; 对 +0x130 值执行所有权处理
0x1003a5bf4  mov x0,x23
0x1003a5bf8  mov x1,x22
0x1003a5bfc  bl  0x1000c20e0     ; 对 +0x140 值执行所有权处理
...
0x1003a5cb8  stp x25,x26,[x19,#0x120]
0x1003a5cbc  stp x27,x28,[x19,#0x130]
0x1003a5cc0  stp x23,x22,[x19,#0x140]
```

- 三个 `ldp` 从输入 aggregate 同偏移取两字，三个 `stp` 原样写到 output snapshot；中间对每一对调用同一 Swift 值所有权 helper。这是值复制而非 Hash 的证据。
- `0x1003a5cfc b 0x1003a5a70` 证明这是同一实现的入口 thunk，不是邻近代码巧合。
- 已闭合的安装链仍为：`0x1003a2fcc` 以 `memcpy(...,0x150)` 把调用值拷到栈，`0x1003a3004 bl 0x1003a207c`；后者读取 snapshot `+0x130/+0x140` 并安装到 TextReaderPageView.Coordinator 的 slot `+0x38/+0x48`（补证5）。

**重要边界。** 此 producer 是**复制**输入 aggregate 的三签名，不是它们的首次计算点：在该函数内未见 `String.append`、`Hasher`/`hash(into:)`、String equality、或对 layout/attributed/color 源字段的格式化调用。故三签名的最初格式、分隔符、是否含 hash，仍未证实。

### 2. `+0x120` 不再是“完全找不到生产点”：本轮闭合其与 `+0x130/+0x140` 一起由同一 producer 按值搬运；首次来源仍未闭合

**证据。** 同第 1 节的 `ldp/stp` 三元组：`0x1003a5ba0→0x1003a5cb8`（+0x120）、`0x1003a5ba4→0x1003a5cbc`（+0x130）、`0x1003a5ba8→0x1003a5cc0`（+0x140）。三组之间结构完全同构，且都有 `0x1000c20e0` 所有权处理。

**中文解释。** 可安全实现的最低语义是：snapshots 在此路径会保留三组 16-byte 值并逐字复制；不能把 +0x120 伪造成数值 layout hash，也不能把另两个伪造成字符串插值输出。

### 3. `ReaderPaginationJobs` 调度链进一步闭合：分页协程会生成 UUID 并进入 actor `0x100230ab8`，但该链本身未抵达真分页 `0x100245ddc`

**结论。** `0x10022fc00` 是一个异步状态机入口；其恢复段 `0x10022ff00` 生成 `Foundation.UUID()`，随后经 continuation/closure 调度到 `0x100230ab8`。`0x100230ab8` 仍是 jobs actor 的 UUID-keyed 管理点。经过本轮完整展开，**该协程可到达 `0x100230ab8` 已闭合**；在已展开的此链内未出现 `bl 0x100245ddc`，因此不得宣称该 jobs actor task body 直接调用 CoreText 真分页函数。

**指令链：**

```asm
0x10022ff40  mov x8,x24
0x10022ff44  bl Foundation.UUID...VACycfC
0x10022ff48  mov x8,x27
0x10022ff4c  bl currentPriority
...
0x10022ffdc  bl 0x10020dab8
...
0x100230a24  mov x0,#0
0x100230a28  mov x1,#0
0x100230a2c  mov x2,x27
0x100230a30  mov x4,x22
0x100230a34  bl 0x1000c8334
...
0x100230a7c  ...
0x100230a90  ldp x2,x3,[x22,#0x28]
0x100230a94  ldp x0,x1,[x22,#0x18]
0x100230a9c  mov w4,#1
0x100230aa0  bl 0x100230ab8
```

- `0x10022fc14..fc1c` 将 async 入参落到 frame `+0x88/+0x90/+0xa0`；`0x10022ff00` 的恢复态载回该 frame 数据。
- `0x10022ff44` 是明确的 Foundation UUID constructor；这闭合了此请求的 key 在该状态机中是新建 UUID（而非从 bookId/styleSignature 直接装载）的事实。
- `0x100230a7c..aa0` 把 frame 的两对字参数和 `w4=1` 交给 actor method `0x100230ab8`。
- `0x100230ab8` 内对 key 的 table lookup 与 `Foundation.UUID.==`（`0x100230d28..d30`，补证5）仍是 UUID 键管理的直接证据。

**未越界的解释。** UUID constructor 的调用只能证明此协程为每次执行创建 UUID；无法据此证明 UUID 的业务含义是 book/chapter/page/style，也无法证明所有 jobs 都走该入口。`0x1000c8334`/`0x10020dab8` 均含多层 task/closure 包装；目前仅闭合到 actor 调度，不把它写成“任务体就是 `0x100245ddc`”。

### 4. 真分页 `0x100245ddc` 的两个 caller 参数协议进一步闭合：均在取消检查/范围计算后以 `w4=0x40` 调用

**结论。** 全二进制仍只有两处 direct call：`0x1002236a0` 与 `0x10035e508`。两处均在传参位上使用 `(x0,x1,x2,x3,w4=0x40)` 并接收三返回寄存器 `(x0,x1,x2)`；第一处有显式 `Task.isCancelled` 检查。这支持其为同一底层分页计算 ABI 的两个同步 caller，**不支持**把任一 caller直接归属 jobs actor。

**caller 1：**

```asm
0x1002235f0  bl Never.bool...isCancelled
0x1002235f4  tbnz w0,#0,0x1002238bc
...
0x100223668  cmp x22,x0              ; NSNotFound 比较
0x10022366c  b.eq 0x1002238c4
0x100223670  cmp x23,#1
0x100223674  b.lt 0x1002238c4
...
0x10022368c  ldur x0,[x29,#-0x90]
0x100223690  mov x1,x22
0x100223694  mov x2,x23
0x100223698  mov x3,x20
0x10022369c  mov w4,#0x40
0x1002236a0  bl 0x100245ddc
0x1002236a4  mov x19,x0
0x1002236a8  mov x26,x1
0x1002236ac  stur x2,[x29,#-0x98]
```

这闭合“取消→NSString/Locale 参与的范围查找→非 NSNotFound 且长度至少 1→真分页”的控制流，不给 x0/x3 强行命名。

**caller 2：**

```asm
0x10035e4f8  mov x1,x24
0x10035e4fc  mov x2,x19
0x10035e500  mov x3,x23
0x10035e504  mov w4,#0x40
0x10035e508  bl 0x100245ddc
0x10035e510  stur x0,[...]
0x10035e514  mov x25,x1
0x10035e51c  stur x2,[...]
...
0x10035e6f4  bl Never.bool...checkCancellation
```

第二路径也将结果交后续处理，并在稍后显式 cancellation check；其前段可见 `_NSRange` 构造（`0x10035e4b8`）及同样的 `0x1002230b8` helper（`0x10035e4d8`）。

### 5. `ReaderPageRangeMemoryCache` 的 object field offset 已闭合，且已闭合磁盘为 JSON 文件、扩展名 `.json`

**结论。** `ReaderPageRangeMemoryCache` 的五个字段不仅有 declaration order；其 init `0x10022fa80` 已将五字段绑定到真实 object offsets：`lock=+0x10`、`diskLock=+0x18`、`cache=+0x20`、`keys=+0x28`、`generations=+0x30`。磁盘持久化路径由 UUID 文本、`-`、另一格式化成分、`.json` 组成，并用 `JSONDecoder.decode` 读取；这部分已跨越“可能为 JSON”的推测，达到调用证据闭合。

**初始化证据（字段顺序来自 descriptor `0x1009d9910 → 0x100aa6404`）：**

```asm
0x10022fa98..faa8  objc_alloc/init; str x0,[x20,#0x10]
0x10022faac..fabc  objc_alloc/init; str x0,[x20,#0x18]
0x10022fac0..fad4  objc_alloc/init; str x0,[x20,#0x20]
0x10022fae0  mov x0,x19; bl 0x1001a13c0; str x0,[x20,#0x28]
0x10022faec  mov x0,x19; bl 0x1001a10b8; str x0,[x20,#0x30]
0x10022faf8  ldr x0,[x20,#0x20]
0x10022fb04  mov w2,#0x60; bl objc_msgSend
0x10022fb0c  ldr x0,[x20,#0x20]
0x10022fb18  mov w2,#0x7530; bl objc_msgSend
```

- `+0x10/+0x18` 是两个 ObjC alloc/init 结果；只从机器码可确认它们是两把对象锁/锁样对象，结合已解析字段名才命名为 `lock/diskLock`。
- `+0x20` 收到第三个对象；随即两个 ObjC message 接收 `0x60` 与 `0x7530`，故这是被配置的 cache 容器。具体 ObjC class/两个 selector 名在本轮未解析，不能断言 `0x60` 是容量或 `0x7530` 是时长。
- `+0x28/+0x30` 来自不同 Swift native-container factory (`0x1001a13c0`、`0x1001a10b8`)；因 descriptor 声明顺序，分别绑定 `keys/generations`。

**缓存访问与 generations 字段的直接使用：**

```asm
0x10021fc68  add x0,x20,#0x30
0x10021fc78  bl swift_beginAccess
0x10021fc7c  ldr x20,[x20,#0x30]
0x10021fc80  ldr x8,[x20,#0x10]
...
0x10021fca0  ldr x8,[x20,#0x38]
0x10021fcb0  ldr x19,[x8,x0,lsl #3]
...
0x10021fd70  add x0,x22,#0x28
0x10021fd80  bl swift_beginAccess
0x10021fd84  ldr x0,[x22,#0x28]
```

这闭合 `+0x30` 与 `+0x28` 分别被作为受独占访问保护的 Swift 哈希容器访问；查表的 helper `0x10018c4e4` 返回槽/标记，命中值再从 native storage 的 `+0x38[index*8]` 取出。`generations` 名称虽已知，但 map 的 key/value 精确类型、其是否构成失效 generation，仍未证实。

**磁盘 JSON 与文件名证据：**

```asm
0x10021f6c8  bl CustomStringConvertible.description...String
0x10021f6d4  bl String.append
0x10021f6e0  mov w0,#0x2d                 ; '-'
0x10021f6e8  bl String.append
0x10021f6f4  bl 0x100243d70               ; 第二格式化成分
0x10021f6fc  bl String.append
0x10021f708  mov x0,0x6a2e; movk ...      ; 小端 ASCII “.json”
0x10021f718  bl String.append
0x10021f73c  bl Foundation.URL.appendingPathComponent
...
0x10021f8e0  bl Foundation.Data.contentsOf
0x10021f904  bl JSONDecoder.alloc
0x10021f918  bl JSONDecoder.init
0x10021f958  bl JSONDecoder.decode
```

中文解释：这不是泛泛的字符串命中，而是同一函数内对 path component 连续 append，随后 `URL.appendingPathComponent`，读出 `Data`，再由 `JSONDecoder.decode` 解码。故磁盘格式为 JSON 已闭合；绝对基目录、第二成分的源码语义、JSON schema/version 仍未证实。

### 6. UIPageViewController 三处 init 中两处已可排除为 TXT：`0x1000d7f74` 属 EPUBPagingController；`0x10041c598` 与 `0x1000eec50` 仍不确定

**闭合的 EPUB 归属。** `0x1000d8034` 紧随 `0x1000d7f74` 所在构造路径，r2 识别其 ObjC 方法名为：

```asm
; method.txt_reader.EPUBPagingController.initWithCoder:
0x1000d8034 ...
```

且 `0x1000d7f74..7f94` alloc `UIPageViewController` 并以 `x2=x23,x3=0,x4=x21` 调 `initWithTransitionStyle:navigationOrientation:options:` selector。因此 `0x1000d7f74` 属 EPUBPagingController，不能用作 TXT pager 的证据。

**三处 init 共同的实参事实：**

```asm
0x10041c600  mov x0,x21; mov x2,x20; mov x3,#0; mov x4,x23
0x10041c610  bl objc_msgSend

0x1000d7f88  mov x2,x23; mov x3,#0; mov x4,x21
0x1000d7f94  bl objc_msgSend

0x1000eec64  mov x2,x22; mov x3,#0; mov x4,x19
0x1000eec70  bl objc_msgSend
```

因此三个调用的 navigationOrientation（`x3`）均为 0；transitionStyle（`x2`）均不是本地立即数，来自函数活跃寄存器，不能据此写成 `.pageCurl=1` 或 `.scroll=0`。`0x10041c598` 与 `0x1000eec50` 未取得与 TextReaderPageView/TXT 的类型或调用链连接，仍未证实其功能归属。

## 未证实

1. `StateSnapshot` 的 nominal type descriptor/源码类型名；`0x1003a5a70` 只闭合为一个真实三签名搬运 producer，未找到三个值的首次构造点。
2. `+0x120/+0x130/+0x140` 的字符串格式、常量文本、分隔符、插值 ABI、哈希算法。`0x1003a5a70` 的 `ldp/stp` 反而证明该函数不是首次算 hash 的现场。
3. Coordinator `+0x28/+0x38/+0x48` 三字段的 equality 分支及变化后的下游动作；layout/attributed/color 任一变化是否触发 `0x100245ddc`、重建 attributed text 或 `setNeedsDisplay` 均未证实。
4. `ReaderPaginationJobs` 是否保证同 UUID 同时仅一个任务、并发上限、UUID 的业务含义；本轮只确认一个 async 链新建 UUID 并进入 actor。
5. actor jobs 链是否间接（经尚未展开的 function pointer/closure）触发 `0x100245ddc`。本轮只证实已展开路径未有 direct `bl 0x100245ddc`。
6. `ReaderPageRangeMemoryCache`：cache 的 ObjC 类、`0x60/0x7530` 的精确参数语义、内存 key 的字段、keys 容器的顺序/LRU/FIFO、容量淘汰、generations 的递增/失效公式。
7. JSON 文件完整路径、路径第二格式化成分的业务语义、JSON schema 和写入 API（本轮闭合读取 `Data.contentsOf + JSONDecoder.decode`，未闭合写出调用）。
8. `0x10041c598`、`0x1000eec50` 的功能归属；三者 transitionStyle 的运行时值；TXT 是否使用其中任一 UIPageViewController。

## 证据索引

| 主题 | 地址 | 可复核事实 |
|---|---:|---|
| snapshot producer | `0x1003a5a70`, `0x1003a5cfc` | input/output aggregate；三签名 `ldp/stp` |
| 三签名落盘 | `0x1003a5ba0..5cc0` | `+0x120/+0x130/+0x140` 各两字复制及所有权处理 |
| snapshot installer | `0x1003a2fcc..3004`, `0x1003a207c` | 0x150 memcpy 与 Coordinator 安装 |
| jobs UUID | `0x10022ff40..44`, `0x100230a7c..aa0` | UUID constructor；actor `0x100230ab8` 调用 |
| actor UUID match | `0x100230d28..d30` | `Foundation.UUID.==` |
| true paginator callers | `0x1002236a0`, `0x10035e508` | 唯二 direct BL；统一 `w4=0x40` |
| caller1 guard | `0x1002235f0..674` | cancellation、NSNotFound、length guard |
| cache descriptor | `0x1009d9910→0x100aa6404` | `lock,diskLock,cache,keys,generations` 声明顺序 |
| cache init | `0x10022fa80..fb20` | 五字段 offset：10/18/20/28/30 |
| cache maps access | `0x10021fc68..fcb8`, `0x10021fd70..80` | +30/+28 protected native map access |
| JSON disk path/read | `0x10021f6c8..73c`, `0x10021f8e0..f958` | `.json` append、URL、Data、JSONDecoder |
| EPUB pager init | `0x1000d7f74..7f94`, `0x1000d8034` | UIPageVC init 路径紧邻 EPUBPagingController method |
| other pager init | `0x10041c598..610`, `0x1000eec50..70` | init ABI、orientation x3=0；归属未定 |

## 可直接实现的部分

### A. snapshot 复制 ABI（证据限定）

```c
// 仅表达已闭合的复制；字段来源、文本/Hash 算法均不可由此补写。
void copySignatureTail(StateSnapshot *out, const StateSnapshot *in) {
    out->sig120 = in->sig120; // 16-byte Swift String representation
    out->sig130 = in->sig130;
    out->sig140 = in->sig140;
    swift_value_retain_or_copy(out->sig120);
    swift_value_retain_or_copy(out->sig130);
    swift_value_retain_or_copy(out->sig140);
}
```

注意：真实函数还有大量其它 SwiftUI aggregate 字段构造；该伪代码只应作为三 signature 的 ABI 片段，不应取代原函数。

### B. 页范围磁盘读取文件名和 JSON 读取骨架

```swift
// 已证实：UUID description + "-" + unknownComponent + ".json"，随后 URL + JSONDecoder。
let filename = "\(uuid.description)-\(unknownComponent).json"
let url = baseURL.appendingPathComponent(filename)
let data = try Data(contentsOf: url)
let record = try JSONDecoder().decode(CachedPageRanges.self, from: data)
```

不得把 `unknownComponent` 命名为 bookId/styleSignature，也不得假设 baseURL 的目录；二进制尚未闭合这两点。

### C. 实例字段布局（真实 object offset）

```swift
final class ReaderPageRangeMemoryCache {
    // +0x00 Swift/ObjC object header
    let lock: AnyObject       // +0x10
    let diskLock: AnyObject   // +0x18
    var cache: AnyObject      // +0x20，设置过 0x60 与 0x7530 两个未命名参数
    var keys: Any             // +0x28，Swift native container
    var generations: Any      // +0x30，Swift native container
}
```

此布局来自 descriptor 字段顺序与 init store 的交叉对应；容器具体泛型仍留空以避免伪造。

### 下一步建议

1. 以 `0x1003a5a70` 的输入 `x20` 为锚继续回溯它的 caller；寻找写入该输入 aggregate `+0x120/+0x130/+0x140` 的第一条非复制 `stp`，重点筛 `String.append` / interpolation / Hasher 调用后的两字 store。
2. 对 Coordinator descriptor 的真实 field-offset vector 做 `+0x28/+0x38/+0x48` 精确 xref；以 `String.==` witness 及其后的条件 branch 为唯一准入证据，避免弱引用 helper 误判。
3. 从 `0x100230a34→0x1000c8334` 的 capture metadata（`0x1009845c8` 等）反解 closure function pointer，再确定 jobs 回调是否最终调用两个真分页 caller；目前不能跳过中间 closure 直接嫁接 `0x100245ddc`。
4. 沿 `0x10021fbc4` 的 `+0x28/+0x30` 写入分支继续识别 native Dictionary key/value metadata；同时追 `JSONEncoder`/`Data.write` xref，补齐磁盘写入与 generation 失效。
