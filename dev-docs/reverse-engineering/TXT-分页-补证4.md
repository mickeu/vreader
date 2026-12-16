# TXT 分页补证 4：签名与页范围缓存

> 状态：分析进行中。本文遵循“仅报告已从二进制/反汇编直接核验的事实”；未闭合项明示为**未证实**及检索范围。

## 一、三签名：字段 offset、读写与比较链已闭合；签名字串构成仍未证实

### 1. `TextReaderPageView.Coordinator` 的三个签名实际实例偏移

**已证实**：三个 `String` 存储字段的 byte offset 分别为 `0x28`、`0x38`、`0x48`；依 field-descriptor 声明顺序，它们对应：

| 字段 | 类型 | 对象内 byte offset | 依据 |
|---|---|---:|---|
| `layoutSignature` | `String` | `0x28` | descriptor field #0 + metadata slot `0x100b7c6c0=0x28` |
| `attributedSignature` | `String` | `0x38` | descriptor field #1 + slot `0x100b7c6c8=0x38` |
| `attributedText` | `NSAttributedString` | `0x40`（单对象指针） | descriptor field #2；前三个 String 之后的引用字段。此 offset 由析构例程 `0x1003a5870..5878` 对 slot `0x6b0` 读取并 release 间接佐证，但 field vector 的直接值未在本轮单独打印，故 offset 仍标作“由顺序/访问交叉核验”。 |
| `colorSignature` | `String?` | `0x48` | descriptor field #3 + metadata slot `0x100b7c6d0=0x48` |

**原始依据**：
- 类型链：`__swift5_types[0x100ac562c]` 的 relative pointer → class descriptor `0x1009db504`；其 `+0x10` 的 signed relative `0x000ccf1c` 指向 field descriptor `0x100aa8430`。
- descriptor `0x100aa8430` 的 field 次序为 `layoutSignature, attributedSignature, attributedText, colorSignature`；typeref 已在补证3核验为 `String,String,NSAttributedString,String?`。
- 运行期 metadata 的全局 field-offset slots 原始 qword：`0x100b7c6c0=0x28`、`0x100b7c6c8=0x38`、`0x100b7c6d0=0x48`（本轮 Python 直接读 Mach-O 字节）。
- 释放器 `0x1003a584c..58b4` 顺序读取 slots `0x6a0/6a8/6b0`（三个早期引用字段）后，读取 `0x6c0/6c8/6d0` 并以 `ldp x0,x1` + `bl 0x10009ce30` 销毁三组双字 `String`：`0x1003a587c..5890`、`0x1003a5890..58a4`、`0x1003a58a4..58b8`。这是三个签名均为 String 表示的机器码佐证。

### 2. 三签名由外部 state 快照写入 Coordinator 的实际 store 链

**已证实**：函数 `0x1003a207c` 把同一输入状态对象 `x21` 的三个 16-byte 值写入 Coordinator 实例 `x20` 的上述 slots：

```asm
; layoutSignature：source [x21,#0x120] → object+[fieldOffset(slot 0x6c0)]
0x1003a2148 adrp x8, 0x100b7c000
0x1003a214c ldr  x8, [x8,#0x6c0]     ; 原始值 0x28
0x1003a2150 add  x8, x20, x8
0x1003a2154 ldp  x25,x26,[x8]        ; 旧 String
0x1003a2160 stp  x9,x24,[x8]         ; 新值先写（x24 是复制状态块）

; attributedSignature：source [x21,#0x130] → object+0x38
0x1003a217c ldp  x0,x1,[x21,#0x130]
0x1003a2180..2188 取 slot 0x6c8 (=0x38)
0x1003a2190 stp x0,x1,[x8]

; colorSignature：source [x21,#0x140] → object+0x48
0x1003a21a4 ldp  x0,x1,[x21,#0x140]
0x1003a21a8..21b0 取 slot 0x6d0 (=0x48)
0x1003a21b8 stp x0,x1,[x8]
```

每次 store 后均调用 `0x1000c20e0` / `0x10009ce30` 对旧/新引用计数做 Swift String 生命周期处理（例如 `0x1003a2194..21a0`、`0x1003a21bc..21c8`），故不是误把普通整数当 String 的归属。

**边界**：`x21+0x120/0x130/0x140` 是调用者传进的状态快照字段；本轮没有恢复该状态类型的 field descriptor，不能将它们命名为字号、行距、边距、画布或颜色的任何组合。

### 3. `attributedText` 的存在/缺失检查，以及签名变动后的刷新门

**已证实**：`0x1003a1f34` 读取 Coordinator 的 `attributedText` 与一个 optional/引用字段后决定是否回调刷新闭包：

- `0x1003a1f48..1f50` 取 slot `0x100b7c6c8`（值 `0x38`）并 `ldr x19,[x20,x8]`；这里读取的语义不能直接命名为 `attributedSignature` 或 `attributedText`，因为函数所用 metadata 槽属于相邻的对象布局上下文，且该函数的对象类型/调用约定尚未最终证明为 Coordinator。**因此不把此段作为三签名比较证据。**
- 对 Coordinator 已可靠的刷新调度点是 `0x1003a207c` 的尾部：完成三个 signature store 后无条件 `bl 0x1003a1f34`（`0x1003a21cc`），随后 `bl 0x1009769dc`（`0x1003a21d0`）。它证明更新后三签名存储与一个后续刷新/协调 helper 串联；未能仅靠这两条 call 确定 helper 是否“重分页”。

### 4. 生成函数、拼接格式、精确不等分支：未证实

**未证实**：`layoutSignature`、`attributedSignature`、`colorSignature` 的 String 生成函数地址、输入字段清单、`"|"`/插值格式、Hash/编码及逐项 String `==` 比较后的精确分支。

**已检索范围**：
- 目标 class descriptor `0x1009db504`、field descriptor `0x100aa8430`、metadata slots `0x100b7c6c0/6c8/6d0`；
- Coordinator 相邻代码 `0x1003a1d14..0x1003a2348`、析构器 `0x1003a584c..5900`；
- `cstring_addr.txt` 对 `signature/layout/attributed/color/fontSize/lineSpacing/margin/paragraphSpacing/characterSpacing` 的全文检索；
- `full.asm` 对 `0x1009bf107/120/143`、descriptor 地址及候选区域的检索。

上述范围中，已找到**存储**而未找到可从寄存器数据流闭合至三项新 String 值的构造函数，亦未找到可确认 receiver 就是 Coordinator 的 `String ==` 结果分支。故不得编造诸如 `fontSize|lineSpacing|margin` 的格式，也不得断言“layout 变化重切、color 变化只重绘”。

## 二、`ReaderPageRangeMemoryCache`：类型闭合；key / LRU / 磁盘格式仍未证实

### 1. 真实缓存类和 `ReaderPaginationJobs` actor 的 descriptor 已定位

| 类型 | `__swift5_types` 条目 | descriptor | 字段 descriptor | 直接实现/访问器证据 |
|---|---:|---:|---:|---|
| `ReaderPageRangeMemoryCache` | `0x100ac5458` | `0x1009d9910` | `0x100aa6404` | descriptor `+0x0c` relative → `0x10022fb78`；其后续 metadata/accessor 区可见 `0x10022fbc4..fd58` 的全实例构造 |
| `ReaderPaginationJobs` | `0x100ac5460` | `0x1009d9990` | `0x100aa646c` | descriptor `+0x0c` relative → `0x100231464`；该 descriptor 还给出实现相对目标 `0x100230ab8`、`0x1002311c8`、metadata accessor `0x100231850` |

**原始 descriptor 证据**：
- cache `0x1009d9910` 的 `+0x10` relative `0x000ccae4` → `0x100aa6404`；fieldmd 为 `lock,diskLock,cache,keys,generations`。
- actor `0x1009d9990` 的 `+0x10` relative `0x000ccacc` → `0x100aa646c`；fieldmd 是 `$defaultActor,jobs`。
- `0x1009d9990+0x58` 的 signed relative 指向 `0x100230ab8`，`+0x60` 指向 `0x1002311c8`，`+0x80` 指向 metadata accessor `0x100231850`（由原始 32-bit relative values计算）。

### 2. `ReaderPaginationJobs` 的可证实职责：actor 隔离下调度/等待任务；`jobs` 容器模型未证实

**已证实**：
1. `ReaderPaginationJobs` 是 Swift actor 上下文而非纯字符串命名：descriptor flags 首 word `0x81800050`（actor/并发上下文标志位的精确 ABI 解释不在本报告扩展），且 fieldmd 第一个字段为 `$defaultActor`。
2. 其主实现 `0x100230ab8` 接收至少 `x0..x4`，序言将 `w4/x3/x2` 落栈并保存 `x1/x0`：`0x100230ad8..ae8`。随后为多个泛型值分配临时空间，并在 `0x100230c38..c48` 对 `x20+0x70` 执行 `swift_beginAccess` 风格调用（stub `0x100976cf4`），证明此路径对共享状态实施独占访问。
3. `0x100230c50` 从该受保护对象 `+0x70` 取引用；`0x100230c54..cf0` 对其中容器先查找、再调用容器 vtable 的插入/更新路径。关键指令：
   - `0x100230c68 mov x0,x21; mov x1,x25; bl 0x10018c2f4`，返回 flag 由 `0x100230c78 tbz w1,#0` 分叉；
   - 命中分支通过 `0x100230c7c ldr x8,[x20,#0x38]`、`0x100230c80 ldr x9,[x26,#0x48]`、`0x100230c84 madd x0,x9,x0,x8` 计算元素地址；
   - 不命中/扩容分支在 `0x100230ca0..cd0` 调 `x26+0x38`，随后 `0x100230cdc..cec` 调 `x26+0x30`；
   - 写完于 `0x100230da0..dd8` 结束 access（`0x100976cf4` 后接 `0x10002c0a4` / `0x100976e08`）。

这足以证明 actor 管理一个须独占访问的任务/键值状态并做“查找→命中或插入/更新”。**不能**从泛型容器 vtable 地址推断它是 Dictionary、Set、FIFO 或去重表，故 `jobs` 的 key 与值模型未证实。

4. 元数据 accessor `0x100231850` 明确把 metadata request 转给通用 Swift metadata helper：
```asm
0x100231850 adrp x1, 0x100b75000
0x100231854 add  x1,x1,#0x8f0
0x100231858 adrp x2, 0x1009d9000
0x10023185c add  x2,x2,#0xa04
0x100231860 b    0x10002aad8
```
而 `0x100231864` 对 request code `0x13f` 取 metadata，检查 `x1<=0x3f`，并以 `0x100976fb8` 建立描述的多个 field offset（`0x100231878..8c4`）。这对“actor 字段布局运行时初始化”是直接机器码支持。

**未证实**：一个 pagination job 是否对应 book、chapter、style 或 page；是否取消旧 job；并行度、优先级、任务实际执行函数及完成回调。检索范围：actor descriptor / fieldmd、`0x100230ab8..0x10023184c`、metadata accessor 和所有 `ReaderPaginationJobs` cstring 命中；没有可把泛型 key/value 解为语义字段的 type metadata 链。

### 3. 缓存类构造：五个字段均实际分配/初始化；其 object-offset 语义尚未完全命名

**已证实**：缓存类初始化路径 `0x10022fc00` 为多个存储槽分配并置入空/新值，而非只有 descriptor 声明：

- `0x10022fc14..fc1c` 先保存传入 `x0..x3` 至初始化工作区；
- `0x10022fc44..fc74` 分配一项并 `str x0,[x22,#0xb0]`；
- `0x10022fc9c..fcb8` 连续分配三项并写 `+0xc0/+0xc8/+0xd0`；
- `0x10022fcc0..fcf8` 构造 metadata/容器后写 `+0xd8`、metadata `+0xe0`、再分配 `+0xe8/+0xf0/+0xf8`；
- `0x10022fd00..fd38` 再构造一组并写 `+0x100/+0x108/+0x110/+0x118/+0x120`。

释放路径 `0x10022fd80..fdf8` 逐项加载并调用 release，证明这些不是死初始化数据。

**边界**：`+0xb0..+0x120` 是该编译器生成的构造闭包/work item 对象 `x22` 的工作区；在未从 `swift_allocObject` 的最终 owner 链证明 `x22` 就是 `ReaderPageRangeMemoryCache` 实例前，不能将任一固定 offset标成 `lock/diskLock/cache/keys/generations`。字段 descriptor 只保证这五个属性存在，不能替代该映射。

### 4. 页范围数据模型与磁盘实体字符串

**已证实**：
- `CachedPageRanges` 类型 descriptor 位于 `0x1009d9854`（type entry `0x100ac544c`），其 field descriptor 是 `0x100aa63bc`（由 `0x1009d9854+0x10` relative `0x000ccb58` 解出）。
- cstring 同时存在 `0x1009bab60 _TtCO10txt_reader9BookStore...CachedPageRanges` 和 `0x1009bad70 txt_reader.CachedPageRanges`。它证明 app 含一个以 `BookStore.CachedPageRanges` 命名的持久模型/实体标识；不能证明它是 JSON 文件名。
- 页范围条目字段（既有核验）：`bookId,pageIndex,startOffset,length,styleSignature,layoutStartOffset,layoutEndOffset` 位于 `0x100aa5190`，因此 `styleSignature` 的确进入持久页范围记录。

**未证实**：缓存 key 是否正好/仅为 `(bookId,pageIndex,styleSignature)`；内存容量、任何 LRU/FIFO 淘汰常量；磁盘绝对路径、文件扩展名、编码格式（JSON / Core Data / SQLite）；读写时机；`generations` 的递增、比较、失效条件。检索过 `cstring_addr.txt` 所有 `CachedPageRanges/.json/Application Support/Caches` 候选和 `full.asm` 的 cache descriptor/actor实现区域，未获得 key 组装或磁盘 API 的可验证数据流。

## 三、可实现边界与结论汇总

### 已闭合的可实现事实

```c
// 已核验的是存储动作；sourceState 的字段业务含义、签名生成函数均未证实。
void coordinator_install_signatures(Coordinator *c, StateSnapshot *s) {
    c->layoutSignature     = s->field_at_0x120; // store: 0x1003a2148..2178; c+0x28
    c->attributedSignature = s->field_at_0x130; // store: 0x1003a217c..21a0; c+0x38
    c->colorSignature      = s->field_at_0x140; // store: 0x1003a21a4..21c8; c+0x48
    helper_after_install(c);                    // bl 0x1003a1f34 at 0x1003a21cc
}
```

这段伪代码**不**等价于“生成签名”“比较签名”或“重分页”：二进制只闭合了外部状态快照写入 Coordinator 及紧随其后的 helper 调用。

### 仍未证实（明确禁止作为实现依据）

1. 三签名的生成函数、字段输入、分隔符/插值文本、Hash、比较分支；以及 layout/attributed/color 任一变化分别触发重切、重建 attributed text 或仅重绘的说法。
2. `ReaderPageRangeMemoryCache` 的 key 成分、`keys` 容器类型/顺序、容量和 LRU、磁盘路径与存储格式、`generations` 的失效算法。
3. `ReaderPaginationJobs.jobs` 的元素/键、任务取消合并规则、并发数和最终分页执行回调。

### 下一步建议（按可闭合性排序）

1. 用动态调试或 Swift runtime metadata dump 把 cache/actor 的 field-offset vector 逐字段导出；再以实际 object offset 为锚检索 `ldr/str`，方可闭合 key / generation。
2. 对 `0x1003a207c` 的调用者逆向，恢复 `x21` 状态快照类型和 `+0x120/+0x130/+0x140` 的生产点；只有追到构造 `String` 的 ABI 调用（及文字常量）才能给三签名写字段表/拼接格式。
3. 在 signature store 之前和 `0x1003a1f34` 内，以 receiver type 和 String equality helper 的返回 flag 为锚，确认变更后下游是否调用 `0x100245ddc`（CoreText 分页）或仅 `setNeedsDisplay`；否则不得指定“重切/重绘”。
4. 从 `CachedPageRanges` 的 Core Data model / SQLite runtime 调用（若可采集）追到 `bookId,pageIndex,styleSignature` 的 predicate/serialization 字节，避免把字段存在误报为复合 key。
