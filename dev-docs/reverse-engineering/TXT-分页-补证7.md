# TXT 分页补证 7：三签名、Coordinator 更新、jobs 闭包与磁盘写入

**对象**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base `0x100000000`）；地址均为 vaddr。  
**口径**：下列「已闭合」均以指令/导入符号/已解析类型描述符为证；未形成控制流及数据流闭环的项保留为「未证实」。

## 已闭合（带证据）

### 1. 三签名不是在 `0x1003a5a70` 首次计算；该函数只逐字复制，且其 caller 未由 direct-xref 复原

**结论。** `0x1003a5a70` 从入参 aggregate（进入时 `x20`，保存为 `x22`）读取 `+0x120/+0x130/+0x140`，向结果（`x8→x19`）原样写回；它不是三签名的首次构造点。

```asm
0x1003a5a94  mov x22,x20
0x1003a5a98  mov x19,x8
0x1003a5ba0  ldp x25,x26,[x22,#0x120]
0x1003a5ba4  ldp x27,x28,[x22,#0x130]
0x1003a5ba8  ldp x23,x22,[x22,#0x140]
0x1003a5bdc..5bfc  三次以各 pair 为 x0/x1 调 0x1000c20e0
0x1003a5cb8  stp x25,x26,[x19,#0x120]
0x1003a5cbc  stp x27,x28,[x19,#0x130]
0x1003a5cc0  stp x23,x22,[x19,#0x140]
```

**解释。** 三个 16-byte Swift 值在该点仅作所有权处理和复制。`0x1003a5cfc: b 0x1003a5a70` 是同实现 thunk。以 r2 `axt` 和全量 `bl` 检索均未取得可直接命名的 caller；故本轮没有把邻近 SwiftUI builder 的复制路径误报为首次构造。

**额外排除证据。** 紧邻的 `0x1003a5d00` 是另一个巨型 SwiftUI builder；其局部聚合 `x25` 的 `+0x130` 写入均为块复制，例如：

```asm
0x1003a6374 ldp q0,q1,[x24,#0xa0]
0x1003a6378 stp q0,q1,[x25,#0x170]
0x1003a638c ldp q0,q1,[x24,#0x60]
0x1003a6390 stp q0,q1,[x25,#0x130]
```

另两处同型写入为 `0x1003a6474..6478`、`0x1003a65ac..65b0`；前面都是 `ldp`，并非 `String.append`/interpolation/Hasher 后的第一写。因此**三签名的文字格式、输入字段、hash 与分隔符仍未闭合**。

### 2. Coordinator 的三个实际 slot 由 snapshot `+0x120/+0x130/+0x140` 覆盖安装；此段未执行 `String.==`，也未 direct-call 真分页

**结论。** `0x1003a207c` 将 snapshot 尾部三个 pair 写入 coordinator 的三个 metadata-offset field；旧值随后以相同 helper 销毁/释放。可闭合「安装」而不能闭合「按相等性决定是否更新」。

```asm
0x1003a217c ldp x0,x1,[x21,#0x130]
0x1003a2180..2188  取 coordinator field-offset vector entry
0x1003a218c ldp x24,x25,[x8]
0x1003a2190 stp x0,x1,[x8]
0x1003a2194 bl 0x1000c20e0
0x1003a2198..21a0  旧值 x24/x25 → 0x10009ce30

0x1003a21a4 ldp x0,x1,[x21,#0x140]
0x1003a21a8..21b0  取下一 field offset
0x1003a21b4 ldp x24,x25,[x8]
0x1003a21b8 stp x0,x1,[x8]
0x1003a21bc bl 0x1000c20e0
0x1003a21c0..21c8  旧值 → 0x10009ce30
```

此前已闭合的 wrapper：`0x1003a2fcc..3004` 先 `memcpy(...,0x150)` 到栈再调 `0x1003a207c`。该更新函数内检索不到 `bl 0x100245ddc`；全二进制亦仅有 `0x1002236a0`、`0x10035e508` 两个 direct `bl 0x100245ddc`。因此不能称这三 slot 变化会直接触发真分页。

**下游 UI 动作的有限闭合。** 三签名安装之后立即 `bl 0x1003a1f34`（`0x1003a21cc`），然后对 holder/控制器做 ObjC 消息；可见：

```asm
0x1003a21d4..220c  objc_opt_self / objc_msgSend / retainAutoreleasedReturnValue
0x1003a2214 bl 0x1003a234c
0x1003a2220..2244  dynamicCastClass 成功后 bl 0x10039d74c
```

这闭合「安装后有 UI/对象更新链」，但 selector relocation 未在本轮解析为 `setNeedsDisplay`，`0x10039d74c` 也未被证实为重新分页或 attributed-text 重建；不可进一步命名。

### 3. jobs 的 `0x100230a34→0x1000c8334` 已反解为 Task 创建包装；它本身不等于分页回调

**结论。** `0x1000c8334` 接收来自 `0x100230a34` 的 `(x0=0,x1=0,x2=x27,x3未置零,x4=x22)`，构造 capture object，并调用 `swift_task_create`；closure function pointer 不是固定 direct `bl`，而是由 metadata/状态决定的 `x3` 传给 runtime。故不能从 `0x100230a34` 直接嫁接到 `0x100245ddc`。

```asm
0x100230a24 mov x0,#0
0x100230a28 mov x1,#0
0x100230a2c mov x2,x27
0x100230a30 mov x4,x22
0x100230a34 bl 0x1000c8334

0x1000c84a4 stp x23,x19,[x0,#0x10]       ; capture object
0x1000c8550 bl swift_task_create
; 创建调用前：x3 = 0x10097d378，x4 = capture
0x1000c859c..85ac 第二分支同样 swift_task_create
; x3 = 0x10097d370
```

`0x1000c85d0` 是平行包装器，亦在 `0x1000c8798` / `0x1000c885c` 调 `swift_task_create`，其 `x3` 分别为 `0x10097d490` / `0x10097d488`。继续展开的 `0x1000c8880` 也创建 task（`0x1000c8a48` / `0x1000c8b0c`），x3 分别为 `0x10097d520` / `0x10097d510`。这些是 closure entry 的 metadata 地址，**但本轮没有解析到对应代码指针，因此 closure 是否最终抵达两个真分页 caller 未证实**。

### 4. jobs UUID 来源与 actor 入队已闭合；并发数未闭合

```asm
0x10022ff40 mov x8,x24
0x10022ff44 bl Foundation.UUID...VACycfC
...
0x100230a90 ldp x2,x3,[x22,#0x28]
0x100230a94 ldp x0,x1,[x22,#0x18]
0x100230a9c mov w4,#1
0x100230aa0 bl 0x100230ab8
```

**解释。** 一次该 async state-machine 恢复路径显式新建 `Foundation.UUID()`，随后把两对字参数及 `w4=1` 交给 actor method `0x100230ab8`。该 actor 内已有 UUID equality 查找证据（补证6：`0x100230d28..d30`）。这证明 key 在此路径是新 UUID，不证明 UUID 代表何种业务对象、去重规则或最大并发数。

### 5. 磁盘缓存写入已闭合：同一 JSON 文件名构造后，创建目录、`JSONEncoder.encode`，再 `Data.write(..., options: 1)`

**结论。** 补证6只闭合读路径；本轮在 `0x1002202d0..5dc` 闭合了写路径，且它回调进入 `0x10021fbc4`。同一函数把 UUID description、固定 `"v9-"`、`-`、`0x100243d70` 的输出、`.json` 拼为 path component；成功创建目录后编码并写文件。

```asm
0x100220318 mov w9,#0x3976; movk w9,#0x2d,lsl#16
0x100220324 mov x10,-0x1d00000000000000
0x100220328 stur x8,[x29,#-0x80]
0x100220340 bl CustomStringConvertible.description
0x10022034c bl String.append
0x100220358 mov w0,#0x2d
0x100220360 bl String.append
0x100220364 ldp x0,x1,[x29,#-0x98]
0x100220368 bl 0x100243d70
0x100220370 bl String.append
0x10022037c..388  构造小端 ASCII ".json"
0x10022038c bl String.append
0x1002203b0 bl Foundation.URL.appendingPathComponent

0x100220420 bl Foundation.URL.deletingLastPathComponent
0x10022044c..45c objc_msgSend(..., w3=1, x4=0) ; 目录创建调用，selector 名未解析
0x10022047c bl Foundation.JSONEncoder.allocator
0x100220498 bl Foundation.JSONEncoder...init
0x1002204d0 bl Foundation.JSONEncoder.encode
0x10022055c bl Foundation.Data.write.to.options
```

`0x100220550` 置 `w1=1`，随后 `0x10022055c` 调 `Data.write(to:options:)`，故**options 实参为 1**（不把它未经验证地命名为 atomic）。

**文件名增量闭合。** `0x100220318..328` 的立即数形成小端短字符串 `"v9-"`，随后是 UUID description、另一个 `'-'`、`0x100243d70` 格式化结果和 `.json`。准确可实现骨架是：

```swift
let filename = "v9-\(uuid.description)-\(componentFrom_100243d70).json"
```

其中 `componentFrom_100243d70` 的业务字段语义仍未证实；不能命名为 bookId/styleSignature。

### 6. generation 检查至少存在“相等才命中”的直接分支；递增/失效公式未闭合

`0x10021fbc4` 访问 `generations=+0x30` 后，native storage `+0x38[index*8]` 的值与入参 `x23` 比较；只有相等才进入 cache 取值及后续处理：

```asm
0x10021fc68 add x0,x20,#0x30
0x10021fc78 bl swift_beginAccess
0x10021fc7c ldr x20,[x20,#0x30]
0x10021fc98 bl 0x10018c4e4          ; hash-table lookup
0x10021fca0 ldr x8,[x20,#0x38]
0x10021fcb0 ldr x19,[x8,x0,lsl#3]
0x10021fcc4 cmp x19,x23
0x10021fcd4 b.ne 0x10021fe14
```

**解释。** 该 call-site 的 generation value 不同即绕开命中分支，因此「generation equality 是此读取路径 cache-hit 的必要条件」闭合。`generations` map 如何写入、何时递增、key 的类型和失效算法尚未闭合。

### 7. `keys=+0x28` 的写入是 Swift native Dictionary 更新，且 value 是桥接对象；精确 key/value 类型仍未闭合

当 generation 命中后，函数构造对象并向 `+0x28` 的 native dictionary 进行写入/更新：

```asm
0x10021fd70 add x0,x22,#0x28
0x10021fd80 bl swift_beginAccess
0x10021fd84 ldr x0,[x22,#0x28]
0x10021fd88 bl swift_isUniquelyReferenced_nonNull_native
0x10021fd9c str x8,[x22,#0x28]       ; 暂置 native COW sentinel
0x10021fda4 bl 0x10018c4e4           ; key lookup
...
0x10021fe78 ldr x19,[x20,#0x38]
0x10021fe88 add x20,x19,x23,lsl#3    ; value slot address
0x10021fe98 bl 0x10042dbd8           ; 写 value
```

后段在 `0x10021ff00` 取 bridge object 长度（`ldr x19,[x23,#0x10]`）并以 `0xc0` 比较；大于 `0xc0` 时进入重新构造/更新分支（`0x10021ff0c..220068`）。只能证实该容器保存桥接对象且按其长度触发某种更新，不可命名为 LRU/FIFO 或把 `0xc0` 断言为缓存容量。

### 8. `0x60`、`0x7530` 仍只可确认为 cache 对象两个无名 ObjC 参数

`ReaderPageRangeMemoryCache.init`（补证6）仍是唯一可靠证据：

```asm
0x10022faf8 ldr x0,[x20,#0x20]
0x10022fb04 mov w2,#0x60;   bl objc_msgSend
0x10022fb0c ldr x0,[x20,#0x20]
0x10022fb18 mov w2,#0x7530; bl objc_msgSend
```

selector relocation/缓存 class 本轮仍未解出；故二者不得称 capacity、countLimit、costLimit 或 TTL。

### 9. 两处待定 UIPageViewController 调用的 `transitionStyle` 仍为运行时值；只闭合 orientation 为 0

`0x10041c598` 与 `0x1000eec50` 都 alloc `UIPageViewController`（relocation base 为 `WKUserScript` 是 r2 符号误标，实际消息 selector 由 `x1=[0x100b64000+0xd08]` 间接装载），并以：

```asm
0x10041c600 mov x0,x21; mov x2,x20; mov x3,#0; mov x4,x23
0x10041c610 bl objc_msgSend

0x1000eec64 mov x2,x22; mov x3,#0; mov x4,x19
0x1000eec70 bl objc_msgSend
```

调用 ABI 对应 `initWithTransitionStyle:navigationOrientation:options:`：`x3=0` 是实参事实；`x2` 分别来自活跃寄存器 `x20/x22`，故 transitionStyle 数值不能写死。前者函数入口为 `0x10041c4a4`，后者构造路径在 `0x1000eeb2c` 的字符串条件之后；本轮仍未取到可把其归属唯一连到 TXT/TextReaderPageView 的 type/caller 证据，故归属未证实。

## 未证实

1. 三签名 `+0x120/+0x130/+0x140` 的首次非复制 store、原始字段、文本格式、分隔符和是否使用 Hash；`0x1003a5a70` 明确不是该点。
2. Coordinator 三 signature slot 的精确 nominal field names/真实 byte offsets（本轮为 metadata-offset 间接寻址）；是否以 `String.==` 分支抑制更新未证实。当前安装段不存在该 witness 调用。
3. signature 变化是否重建 attributed string、调用 `setNeedsDisplay`、或间接触发 `0x100245ddc`；只证实安装后进入 `0x1003a1f34` 及 UI/对象消息链。
4. `0x10097d370/378/488/490/510/520` closure metadata 到实际 function pointer 的解析；因此 jobs task 是否抵达 `0x1002236a0` 或 `0x10035e508`、actor 并发上限和 UUID 去重语义均未证实。
5. 文件名中 `0x100243d70` 输出的语义，以及 base directory 的业务位置；仅闭合 `v9-UUID-unknown.json` 与实际 JSON read/write。
6. `generations` 的写入点、递增公式、失效时机；只证实一次读路径要求 map value 等于入参 generation。
7. `keys` native Dictionary 的精确 key/value metadata，`0xc0` 的业务意义，以及 `0x60/0x7530` 两参数含义。
8. `0x10041c598`、`0x1000eec50` 是否属 TXT；transitionStyle 的运行时值。

## 证据索引

| 主题 | 地址 | 可复核事实 |
|---|---:|---|
| 三签名复制 | `0x1003a5a94..5cc0` | 输入 `x20` 的 120/130/140 三 pair 经 helper 后写结果 |
| 相邻 builder 排除 | `0x1003a6374..6390`, `0x1003a6474..6478`, `0x1003a65ac..65b0` | 130 写均为 q-register 块复制 |
| snapshot wrapper | `0x1003a2fcc..3004` | 0x150 memcpy 后调 Coordinator update |
| Coordinator signature 安装 | `0x1003a217c..21c8` | snapshot 130/140 → 两 metadata field；释放旧值 |
| 安装后下游 | `0x1003a21cc..2244` | `0x1003a1f34`、dynamic cast、`0x10039d74c` |
| jobs task wrapper | `0x100230a24..34`, `0x1000c84a4..8550` | capture + `swift_task_create` |
| 平行 task entry | `0x1000c8798`, `0x1000c885c`, `0x1000c8a48`, `0x1000c8b0c` | closure metadata 地址为 490/488/520/510 |
| UUID → actor | `0x10022ff40..44`, `0x100230a90..aa0` | UUID constructor 与 actor 调用 |
| generation hit gate | `0x10021fc68..fcd4` | generations map lookup 后与 x23 相等才命中 |
| keys COW update | `0x10021fd70..fe98`, `0x10022001c..60` | +28 native dictionary 访问和写 slot |
| 磁盘文件名 | `0x100220318..3b0` | `v9-`、UUID description、`-`、未知 component、`.json` |
| JSON 写入 | `0x10022047c..55c` | JSONEncoder init/encode + Data.write(options=1) |
| cache 回调 | `0x1002205c4..5dc` | 写后/路径中回调 `0x10021fbc4` |
| cache 两参数 | `0x10022faf8..fb18` | +20 容器收到 0x60、0x7530 |
| 两个 pager 调用 | `0x10041c598..610`, `0x1000eec50..70` | x3=0，style 来自 x20/x22 |

## 可直接实现的部分

### A. 已证实的磁盘页范围写入骨架

```swift
// unknownComponent 的来源/语义未闭合；options 的常量值已由 w1=1 闭合。
let filename = "v9-\(uuid.description)-\(unknownComponent).json"
let url = baseURL.appendingPathComponent(filename)
try FileManager.default.createDirectory(
    at: url.deletingLastPathComponent(),
    withIntermediateDirectories: true
)
let data = try JSONEncoder().encode(record) // record 的精确 Codable 类型待验证
try data.write(to: url, options: Data.WritingOptions(rawValue: 1))
```

不要把 `rawValue: 1` 擅自改写为 `.atomic`；本报告只承诺 ABI 传入的数值。

### B. generation 守卫的最小行为

```swift
// 仅表达已证实分支；map key 与 value 类型未知。
if generations[key] == requestedGeneration {
    // 才允许进入本次 memory-cache 命中处理
} else {
    // 不能把该项当作命中
}
```

### C. Coordinator 安装的 ABI 片段

```c
// fieldOffset130/140 由 Swift metadata 间接取得；未给 field 命名。
replace_swift_pair_at(coordinator + fieldOffset130, snapshot.sig130);
replace_swift_pair_at(coordinator + fieldOffset140, snapshot.sig140);
post_install_update_chain(coordinator); // 0x1003a1f34；具体 UI API 待验证
```

### 下一步建议

1. 对 `0x10097d370/378/488/490/510/520` 用 Swift async-function metadata 结构解析出 invoke pointer，逐个反汇编，才可判定 jobs 是否走 `0x1002236a0/0x10035e508`。
2. 解 `0x100243d70` 的入参和返回值，收敛 JSON 文件 unknown component；再反向检索 `generations=+0x30` 的所有写入，恢复失效算法。
3. 以 Coordinator field-offset-vector 数据为锚反解 `+0x28/+0x38/+0x48`，仅在找到 `String.== witness + branch` 后再声称比较分支。
4. 对两个 UIPageViewController 调用的 `x1` selector relocation 做 `bin.relocs.apply=true` 解引用，并沿 `0x10041c4a4`、`0x1000eeb2c` caller xref 定位 nominal owner。
