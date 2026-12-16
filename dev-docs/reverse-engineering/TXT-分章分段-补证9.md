# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 9

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）。地址均为 Mach-O vaddr。分析基于补证 1–8，并重新以 `r2 -e bin.relocs.apply=true` 取指令。本轮闭合重点：`CachedTextBlocks` 的**读写同一文件链**、解码 witness、三状态置位 predicate、以及 `TextBlock.title` 物理写点的真实数据源范围。凡未由指令/元数据直接支持者均标为“未证实”。

## 一、CachedTextBlocks：文件名、JSONDecoder 读取点、witness 与消费链闭合

### 1. 已证实：章节块缓存文件名为 `textBlocks-v12.json`，由同一 filename helper 同时服务读、写两端

**写端（此前只还原为被拼出的字符串，本轮补全文字）：**

```asm
0x10021f0bc  mov  x1,#0x6574
0x10021f0c0  movk x1,#0x7478,lsl #16
0x10021f0c4  movk x1,#0x6c42,lsl #32
0x10021f0c8  movk x1,#0x636f,lsl #48     ; 小端字节："textBloc"
0x10021f0cc  mov  x3,#0x762d
0x10021f0d0  movk x3,#0x3231,lsl #16
0x10021f0d4  movk x3,#0x6a2e,lsl #32
0x10021f0d8  movk x3,#0x6f73,lsl #48     ; 小端字节："-v12.jso"
0x10021f0ec  mov  x2,#0x736b
0x10021f0f0  movk x2,#0xea00,lsl #48     ; "ks" + Swift String 标记
0x10021f0f4  mov  x4,#0x6e               ; "n"
0x10021f0fc  bl   0x10022854c
```

字符串片段按 little-endian 顺序合并为 `textBlocks-v12.json`。`0x10022854c` 的返回 URL 保存在调用者 `x27`；随后 `0x10021f124` 对该 URL 调用 `Foundation.URL.deletingLastPathComponent`，而 `0x10021f250` 将编码数据写回该 URL（见下）。

**读端：**

```asm
0x10020f690  bl   Foundation.URL.deletingLastPathComponent
0x10020f698  adrp x8,0x1009aa000
0x10020f69c  add  x8,x8,#0x590
0x10020f6a0  sub  x8,x8,#0x20              ; x8=0x1009aa570
0x10020f6a4  orr  x1,x8,#0x8000000000000000
0x10020f6ac  mov  x0,#0x1b                 ; 27 字节 filename
0x10020f6b8  bl   Foundation.URL.appendingPathComponent(_:)
```

`0x1009aa570` 是该 27-byte small String 的常量起点；读端得到的 `x27` 即缓存文件 URL，后续在 `0x10020f754..f760` 传给 `Data(contentsOf:options:)`。结合写端同一版本化 filename 的机器级字节，本项可以确认：**写入和读取的是 `textBlocks-v12.json`。**

### 2. 已证实：`CachedTextBlocks` 有实际 Decodable witness；读取为 `Data(contentsOf:) → JSONDecoder.decode`，成功后取 `blocks` 消费

**读取 API 和错误 gate：**

```asm
0x10020f738  bl   Foundation.JSONDecoder...Ma
0x10020f74c  bl   Foundation.JSONDecoder.init()
0x10020f754  mov  x0,x27                   ; 上项构造的 .../textBlocks-v12.json URL
0x10020f758  mov  x1,#0
0x10020f760  bl   Foundation.Data.contentsOf(options:)
0x10020f764  mov  x26,x21                  ; Swift Error
0x10020f768  cbnz x21,0x10020f7b0          ; 文件读取失败
...
0x10020f774  bl   0x1000ae180              ; witness lazy accessor
0x10020f778  mov  x4,x0                    ; Decodable witness
0x10020f77c  adrp x0,0x100b1f000
0x10020f780  add  x0,x0,#0x2c0             ; CachedTextBlocks metadata 参数
0x10020f788  mov  x1,x24                    ; Data.word0
0x10020f78c  mov  x2,x22                    ; Data.word1
0x10020f790  mov  x3,x0                     ; type metadata
0x10020f798  bl   Foundation.JSONDecoder.decode(_:from:)
0x10020f7a8  cbz  x21,0x10020fb8c          ; 无 Error = decode 成功
```

**witness accessor 原文：**

```asm
0x1000ae180  adrp x8,0x100b6e000
0x1000ae184  ldr  x0,[x8,#0xd10]
0x1000ae188  cbz  x0,0x1000ae190
0x1000ae1a0  adrp x1,0x100b1f000
0x1000ae1a4  add  x1,x1,#0x2c0
0x1000ae1a8  bl   swift_getWitnessTable
0x1000ae1b4  stlr x0,[x8]
```

**中文解释。** `0x1000ae180` 不是泛泛“可能有协议”；它调用 `swift_getWitnessTable` 并把结果缓存至 `0x100b6e000+0xd10`，其返回值在 `0x10020f774..f798` 作为 `JSONDecoder.decode` 的 `x4` witness 参数。`x3=0x100b1f2c0` 是 decode 的类型 metadata 参数；此前元数据清单已把 `0x100ac5444` 命名为 `CachedTextBlocks`，字段唯一为 `blocks`。所以可证实：**该缓存包装类型的 Decodable conformance 被实际取得并用于文件 JSON 解码。**

**解码成功后的 blocks 消费：**

```asm
0x10020f7d4  mov  x8,x22
0x10020f7d8  mov  x0,x20
0x10020f7dc  bl   0x10020b2e0
0x10020f7e0  ldr  x8,[x26,#0x30]
0x10020f7e4  mov  x0,x22
0x10020f7e8  mov  w1,#1
0x10020f7ec  ldr  x2,[x19,#0x28]
0x10020f7f0  blr  x8
0x10020f7f4  mov  x23,x0
```

随后 `x23` 被用于缓存有效性/后续流程判断（`0x10020f810 cmp w23,#1`）。这里能严格确认“decode 成功值被立即解包并交给后续消费”；`0x10020b2e0` 的每个字段业务名和 `x26+0x30` 的动态函数语义，本轮**未证实**，不将它们误命名为“blocks getter”。

### 3. 已证实：缓存读取失败或 JSON 解码失败回落；写入端实际把 `CachedTextBlocks` 编成 JSON 后以原子选项写回

**decode 失败分支：**

```asm
0x10020f7a8  cbz  x21,0x10020fb8c          ; success 才跳成功块
0x10020f7ac  bl   0x1000283d0              ; 释放 Data
0x10020f7b0  mov  x0,x20
0x10020f7b4  bl   swift_release             ; release decoder
0x10020f7c4  ldr  x0,[x19,#0x18]
0x10020f7c8  b    0x10020fafc              ; 进入同函数后续回退流程
```

**写端的容器和 API：**

```asm
0x10021efdc  mov  x2,x23
0x10021efe0  bl   0x100243054              ; 产生新 TextBlock 数组
0x10021efe4  mov  x26,x0
...
0x10021f080  stur x26,[x29,#-0xd0]          ; blocks 放入待编码容器
...
0x10021f1d0  bl   0x1002499d4               ; 取得 Encodable metadata/witness 对
0x10021f1d8  sub  x0,x29,#0xd0              ; 容器地址
0x10021f1e0  bl   Foundation.JSONEncoder.encode(_:)
0x10021f244  mov  w1,#1
0x10021f248  mov  x2,x23
0x10021f24c  mov  x3,x22
0x10021f250  bl   Foundation.Data.write(to:options:)
```

**中文解释。** `Data(contentsOf:)` 和 `JSONDecoder.decode` 构成真实读盘链；`JSONEncoder.encode` 与 `Data.write` 构成真实写盘链，且二者使用同名 `textBlocks-v12.json`。这关闭了补证 8 中“读侧 decoder / CachedTextBlocks witness 未定位”的缺口。

`w1=1` 是 `Data.WritingOptions` 的 raw value 1。SDK 枚举名通常为 `.atomic`，但本报告只将“raw value=1”作为二进制事实；名称不依赖 SDK 版本，故不作为本样本独立事实。

### 4. 边界：key 与文件名不是同一个字符串；不存在本条链上的 UserDefaults/AppStorage/SQLite 证据

`v41-txt-chapter-sequences-...` 是 `0x10022f824` 生成的缓存 identity；实际文件 basename 是 `textBlocks-v12.json`。写端中 filename helper `0x10022854c` 接收的不是该 literal，而是上述 `textBlocks-v12.json` 字节；读端也直接 append 该 basename。故不能把 key literal 错说成文件名。

在 `0x10020f690..0x10020f798` 读链和 `0x10021f0bc..0x10021f250` 写链中，没有 `NSUserDefaults objectForKey:`、`setObject:forKey:`、SwiftUI `AppStorage` 或 SQLite API 调用。结论限定为：**本章节块磁盘缓存链为 Foundation URL + Data + JSONEncoder/JSONDecoder。**

## 二、`ctx+0x44` 的三来源：每个置位 predicate 与 type 7/8/9 的严格关系

### 1. 已证实：`ctx+0xa8` 的置位 predicate 是“当前行非空、下一元素存在、下一元素以指定 UTF-8 常量前缀开头、且 Objective-C 查询返回非空”

```asm
0x10022bc5c  ...                            ; 计算当前 String 长度
0x10022bc6c  cbz  x8,0x10022bda4           ; 当前行空：不进入检测
0x10022bc98  add  x8,x8,#2
0x10022bca4  mov  x21,x26
0x10022bca8  b.hs 0x10022bdd8              ; 无“下一元素”：清零
0x10022bcb4  ldp  x20,x24,[x22,#0x18]      ; 取下一元素 String
0x10022bc84  bl   String.hasPrefix(_:)
0x10022bd00  tbz  w20,#0,0x10022be24       ; prefix 不匹配：清零
...
0x10022bd74  bl   objc_msgSend
0x10022bd90  cbz  x20,0x10022be30          ; ObjC 查询结果空：清零
0x10022bd98  mov  w8,#1
0x10022bd9c  str  w8,[x19,#0xa8]           ; 命中：置 1
0x10022bdd8  str  wzr,[x19,#0xa8]
0x10022be24  str  wzr,[x19,#0xa8]
0x10022be30  str  wzr,[x19,#0xa8]
```

**中文解释。** `+0xa8` 不是无条件开关：上述三类失败（空串、无下一元素、prefix/查询不命中）均写 0；只有 `0x10022bd98..bd9c` 写 1。前缀常量以及通过 `objc_msgSend` 调用的具体 selector 未从本段的 selector slot 恢复为可读文本，因此“它具体识别什么格式”**未证实**。

### 2. 已证实：`ctx+0xd0` 的置位 predicate 是当前行满足第二个 ObjC 查询；`ctx+0xb0` 先要求一个固定前缀，再满足第三个 ObjC 查询

**`+0xd0`：**

```asm
0x10022bf04  mov  x0,x26
0x10022bf08  mov  x1,x21                    ; 当前行 Swift String
0x10022bf0c  bl   Foundation._bridgeToObjectiveC
...
0x10022bf3c  bl   objc_msgSend
0x10022bf50  cbz  x20,0x10022bf64
0x10022bf58  mov  w8,#1
0x10022bf5c  str  w8,[x19,#0xd0]
0x10022bf64  str  wzr,[x19,#0xd0]
```

**`+0xb0`：**

```asm
0x10022bf68..0x10022bf80  ... ; 构造常量并调用 String.hasPrefix(_:)
0x10022bf84  stp x24,x27,[x19,#0xb8]
0x10022bf88  tbz  w0,#0,0x10022c004         ; prefix 不匹配：清零
...
0x10022bfdc  bl   objc_msgSend
0x10022bff0  cbz  x20,0x10022c004
0x10022bff8  mov  w8,#1
0x10022bffc  str  w8,[x19,#0xb0]
0x10022c004  str  wzr,[x19,#0xb0]
```

**中文解释。** `+0xd0` 的输入是当前行桥接出的 NSString；返回对象非空即置 1。`+0xb0` 比 `+0xd0` 多一层 `hasPrefix` gate，只有 prefix 成功且 ObjC 查询返回非空才置 1。固定前缀文本和 ObjC selector 的语义本轮没有从 GOT/selector slot 完整复原，故业务格式名仍为**未证实**。

### 3. 已证实：`ctx+0x44` 是三状态与另一个 helper 返回位的 OR；type 选择优先级为 `d0→8 > b0→7 > a8→9 > 原值`

```asm
0x10022c1c0  ldr  w8,[x19,#0xa8]
0x10022c1c4  ldr  w9,[x19,#0xd0]
0x10022c1c8  orr  w8,w9,w8
0x10022c1cc  ldr  w9,[x19,#0xb0]
0x10022c1d0  orr  w8,w9,w8
0x10022c1d4  orr  w8,w8,w0                  ; w0=0x10023fbac 的返回位
0x10022c1d8  tbnz w8,#0,0x10022c278
```

稍后，实际 type 确定为：

```asm
0x10022c934  ldr  w8,[x19,#0xa8]
0x10022c938  cmp  w8,#0
0x10022c93c  mov  w8,#9
0x10022c940  csel w8,w8,w24,ne
0x10022c944  ldr  w9,[x19,#0xb0]
0x10022c94c  mov  w9,#7
0x10022c950  csel w8,w9,w8,ne
0x10022c954  ldr  w9,[x19,#0xd0]
0x10022c95c  mov  w9,#8
0x10022c960  csel w22,w9,w8,ne
```

因此：

```text
if ctx.d0 != 0: type = 8
else if ctx.b0 != 0: type = 7
else if ctx.a8 != 0: type = 9
else: type = 原有 w24
```

`+0x44` 并非仅三个字段的 OR；早期补证 8 的表达应补正为：在这个更早的判定点，它是 `a8 | d0 | b0 | helper(0x10023fbac)`，而 `0x10022c2ac..c2c0` 另一次写入才是仅三字段 OR：

```asm
0x10022c2ac  ldr w8,[x19,#0xd0]
0x10022c2b0  ldr w9,[x19,#0xb0]
0x10022c2b4  orr w8,w8,w9
0x10022c2b8  ldr w9,[x19,#0xa8]
0x10022c2bc  orr w8,w9,w8
0x10022c2c0  str w8,[x19,#0x44]
```

这两次写点的区别是明确机器事实。`0x10023fbac` 的业务语义本轮未解出，故其返回位含义**未证实**。

### 4. `TextBlock.type` 的 case 名：仍未证实；但 type=7 的标题字符串路径可证实

`fieldmd 0x100aa5114` 周边给出的为 CodingKey 文本（如 `id`、`title`、`endOffset`），不是 enum case-name 表。已检索 metadata/descriptors 与 parser 周边常量，未得到 3/7/8/9 对应源码 case 名。因此这些数字不能被命名为“章节/正文/标题”等，**业务 case 名未证实**。

不过 type=7 路径的输入处理已可直接看见：

```asm
0x10022ca24  ldr  w8,[x19,#0xa8]
0x10022ca28  cbz  w8,0x10022ca44
...
0x10022cb0c  mov  w22,#7
0x10022cb1c  ldr  x21,[x19,#0x88]
0x10022cb24  bl   Foundation.CharacterSet.whitespaces.getter
0x10022cb38  bl   String.trimmingCharacters(in:)
0x10022cb3c  mov  x20,x0
0x10022cb40  mov  x25,x1
...
0x10022cbac  stp  x20,x25,[x8,#0x20]
0x10022cbb8  strb w22,[x8,#0x40]
```

它把 `ctx+0x88` 的行 String 做 whitespace trim，作为临时 0x38-stride record 的 `+0x20/+0x28` String，并将 type byte 写为 7。该事实不能推出 type 7 的源码名称。

## 三、标题来源、Rule `+0x10` 与 kind 特殊路径

### 1. 已证实：`0x100242f40` 写入的值是循环序号 `x22`，不是标题字符串；此前将此处称作“TextBlock.title 物理写点”需要撤正

完整 def-use：

```asm
0x100242e20  ldr  x9,[x19,#0x10]            ; 输入数组 count
0x100242e24  cmp  x9,#1
0x100242e2c  mov  x22,#0                    ; 循环计数起点
...
0x100242e44  mov  w8,#0x7d00
0x100242e48  adds x8,x22,x8                 ; 本轮 [x22, x22+0x7d00)
0x100242e60  mov  x3,x22
0x100242e64  mov  x4,x23
0x100242e68  bl   0x100242974               ; 区间/上限相关 helper
...
0x100242f3c  ldrsw x8,[x21,#0x1c]
0x100242f40  str  x22,[x28,x8]
```

**中文解释。** `x22` 在 `0x100242e2c` 初始化为 0，随后作为每轮的起始索引传入 `0x100242974`；在 `0x100242f40` 直接写到 TextBlock 元数据 `+0x1c` 指定的字段。因此该写点的值源是**分块循环的起始序号/索引**，不是整行、regex group 或 trim 后的 String。此前“title 物理写点”若指 `0x100242f40`，该命名与寄存器数据流不符；本轮以指令纠正。

同一对象中的 String 值写入发生在：

```asm
0x100242f2c  ldrsw x8,[x21,#0x18]
0x100242f30  add  x8,x28,x8
0x100242f34  stp  x20,x25,[x8]              ; 一个两-word Swift String
0x100242f38  ldp  x9,x25,[x29,#-0x78]
0x100242f44  ldrsw x8,[x21,#0x20]
0x100242f48  str  x19,[x28,x8]
0x100242f4c  ldrsw x8,[x21,#0x24]
0x100242f50  str  x9,[x28,x8]
```

但 metadata offsets `+0x18/+0x1c/+0x20/+0x24` 到具体字段名的对应关系尚未用 field-offset vector 与编码函数逐项对齐，故不能把 `0x100242f34` 断言为 `title`，也不能把 `0x100242f48/50` 断言为 `endOffset`。**TextBlock.title 的最终物理字段写点，基于本轮证据仍未证实。**

### 2. 已证实：`0x100242974` 不是 regex group 提取；它在指定 UTF-16 范围内扫描字符集、寻找分隔字符并返回/更新索引

```asm
0x100242994  mov x19,x4                    ; 上限/范围参数
0x100242998  mov x25,x3                    ; 起始索引参数
0x1002429e0  ldr x24,[x20,#0x10]
0x1002429e4  cmp x24,x19
...
0x100242a2c  bl  0x1001b975c               ; 构造子串/范围
0x100242a58  bl  Foundation.CharacterSet.charactersIn
...
0x100242b90  bl  Foundation.CharacterSet.contains(Unicode.Scalar)
0x100242b94  tbz w0,#0,0x100242aa4         ; 未命中则继续扫描
...
0x100242c9c  bl  String.Index(utf16Offset:in:)
0x100242cac  bl  Index.samePosition(in: UTF16View)
```

它从调用者交来的原始输入 String / 范围中扫描 `CharacterSet`，用 UTF-16 offset 和 String.Index 转换计算边界；本段没有 Regex API 或 capture-group 接口。因此“`0x100242f40` 的输入来自 regex group”是**反证为不成立**；其值是前述 loop index。

### 3. Rule `+0x10`：本轮仅确认它被作为规则对象中的一个 word 成对搬运；语义仍未证实

在补证 64 所述 Rule 读取路径之外，本轮重新检查解析核心，未得到 `Rule+0x10` 在 compare / branch 的可归因 def-use 闭环。能保留的事实边界是：`ldp`/复制确会同时携带该 word，但尚缺“其后被何比较消费”的指令链。

**结论：Rule `+0x10` 的业务语义未证实。** 不把它命名为优先级、长度、捕获组或 flags。

### 4. kind 2 / kind 3 的最终 title 写入差异：未证实

本轮可确认 parser 临时 record 的 type 7 与 type 3 均存在 trim 后 String：type 3 的生成见补证 8 `0x10022c79c..c818`，type 7 的生成见本报告第二节。但从临时 0x38-stride record 经后续 helper 到 `TextBlock` metadata field 的最后字段映射，尚没有完整同一性证明；并且没有足以把“kind 2/kind 3”精确绑定到两条最终 `TextBlock` 初始化分支的字节级链。

故“kind 2 与 kind 3 special path 相对于普通 path 的最终 title 写入差异”为**未证实**。本轮不以临时 record 的 `+0x20/+0x28` 就替代最终 `TextBlock.title`。

## 四、闭合结论、可实现伪代码、待验证项

### 1. 本轮闭合后的最小可实现模型（只表达已证实事实）

```swift
// identity key 仍由 0x10022f824 生成；它不是磁盘 basename。
let cacheURL = directory
    .deletingLastPathComponent()
    .appendingPathComponent("textBlocks-v12.json")

// 读端：0x10020f754..0x10020f798
if fileExists(cacheURL) {
    let data = try Data(contentsOf: cacheURL, options: [])
    let cached = try JSONDecoder().decode(CachedTextBlocks.self, from: data)
    // 解码结果随后被解包、交给缓存有效性/后续消费；精确 accessor 未证实。
    consume(cached)
}

// 解析、写端：0x10021efe0..0x10021f250
let blocks = parseTextToBlocks(text)
let data = try JSONEncoder().encode(CachedTextBlocks(blocks: blocks))
try data.write(to: cacheURL, options: /* rawValue 1 */)

// 分类优先级：0x10022c934..c960
let t: UInt8
if ctx.flagD0 != 0 { t = 8 }
else if ctx.flagB0 != 0 { t = 7 }
else if ctx.flagA8 != 0 { t = 9 }
else { t = inheritedType }
```

### 2. 本轮纠错清单

1. 补证 8 将 `ctx+0x44` 概括为“三字段 OR”不完整：`0x10022c1c0..c1d8` 的早期判定还 OR 入 `0x10023fbac` 的返回位；但 `0x10022c2ac..c2c0` 的后续写点确实仅 OR 三字段。
2. `0x100242f40` 的 `x22` 由 `mov x22,#0` 的分块循环计数而来；它不可能是 title String 的“物理写点”。应改记为：**一个由 TextBlock metadata field-offset `+0x1c` 定位的整数索引字段写点。**
3. `v41-txt-chapter-sequences-` 不是 `textBlocks-v12.json` 文件名；前者是 identity key 前缀，后者是实际磁盘 basename。

### 3. 待验证项与下一步建议

1. 解码调用 `0x10020f798` 处 dump `x3=0x100b1f2c0` 指向的 metadata 和 `x4` witness 表，解析其 relative pointers，以机器地址最终标定为 `CachedTextBlocks.Decodable`；本轮已由调用 ABI 和 metadata 清单闭合到足以确认类型，但可进一步落到 conformance descriptor。
2. 解开三段 `objc_msgSend` 的 selector slots（`0x100b640000+0xeb0` 等实际装载项），才可为 `a8/b0/d0` 赋予格式业务名；在此之前只能称“prefix + ObjC 查询命中状态”。
3. 从 `TextBlock.encode(to:)` 的 field-offset vector 与 `0x100242f2c..f50` 初始化序列做一一映射，得到 title 的真实 offset、真实物理写点和完整 value source。
4. 追 `0x10020b064`、`0x10020b2e0`、`0x100243054` 内最终 value-witness copy，闭合临时 type 3/7 String 到 `TextBlock.title` 的最后一跳，并据此再判断 kind 2/3 的最终差异。
5. 对 Rule 对象 `+0x10` 所在 ldp 后寄存器作跨基本块 def-use/xref，要求至少找到一次 compare、地址计算或传入具名 API 才命名其语义。
