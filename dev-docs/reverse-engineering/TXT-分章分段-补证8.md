# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 8

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；地址均为 Mach-O vaddr（`0x100000000 + fileoff`）。本轮在补证 1–7 基础上，重点闭合 `CachedTextBlocks` 实际持久化、`v41-txt-chapter-sequences-` 消费链、TextBlock 的编码字段和 `0x100243054` 的 `+0x10` 计数。所有“业务名”均只在有字符串/字段/调用链证据时写出。

## 一、结论：`CachedTextBlocks` 已闭合为 JSON 文件缓存，不是 UserDefaults/AppStorage/SQLite

### 1. 已证实：`CachedTextBlocks` 的唯一字段为 `blocks`，且该类型被实际作为 `JSONEncoder.encode` 的动态泛型实参

**类型元数据/字段描述符证据：**

```text
metadata          0x100ac5444
nominal descriptor 0x1009d97cc
field descriptor   0x100aa636c
nominal name       CachedTextBlocks
field list         ["blocks"]
```

`0x100aa636c` 原始 16 字节：
```text
6c 67 f7 ff fe 41 f4 ff 07 00 0c 00 01 00 00 00
```
其中 `numFields=1`（小端 `01 00 00 00`）；这与 `meta_all.json` 解出的唯一字段 `blocks` 一致。

**构造与编码调用链：**

```asm
0x10021efe0  bl   0x100243054
0x10021efe4  mov  x26,x0                   ; 解析函数返回 blocks 数组
...
0x10021f0b0  bl   0x100164da4              ; 将 x26 插入缓存容器/数组
...
0x10021f1ac  bl   Foundation.JSONEncoder.init()
0x10021f1d0  bl   0x1002499d4              ; 取得本编码目标的 metadata/witness 对
0x10021f1d8  add  x0,x29,#-0xd0            ; 要编码的容器对象地址
0x10021f1e0  bl   Foundation.JSONEncoder.encode(_:)
0x10021f244  mov  w1,#1
0x10021f250  bl   Foundation.Data.write(to:options:)
```

**中文解释。** `0x100243054` 产生 `TextBlock` 数组，调用者在 `0x10021efb0..f1e0` 把其纳入待编码对象，并立即进入 `JSONEncoder.encode`。`0x10021f250` 对编码产生的 `Data` 调用 `Data.write(to:options:)`。这是实调用，不是单纯 import；因此 `CachedTextBlocks` 在该缓存路径上确实经 JSON 编码后写入文件。

### 2. 已证实：写盘路径是 `Data.write(to:options:)`，options 常量为 1；不是 UserDefaults/AppStorage

**写盘原文：**
```asm
0x10021f22c  mov  x23,x0                    ; encode 返回 Data.word0
0x10021f230  mov  x22,x1                    ; encode 返回 Data.word1
0x10021f23c  ldur x0,[x29,#-0x80]           ; 预先得到的 URL
0x10021f244  mov  w1,#1
0x10021f248  mov  x2,x23
0x10021f24c  mov  x3,x22
0x10021f250  bl   Foundation.Data.write(to:options:)
```

**中文解释。** ABI 上 `x0=URL`、`w1=options`、`x2/x3=Data`；写入介质已经精确到 Foundation 文件 URL。`options=1` 的 Foundation 枚举业务名不在此处臆定（待运行时/SDK 常量表核验）。

**反证 UserDefaults/AppStorage：**

* 同一写盘基本块没有调用 `SwiftUI.AppStorage<Data>.wrappedValue`（stub `0x100972d1c`）、`NSUserDefaults setObject:forKey:` 或 `objectForKey:`。
* 虽然二进制全局导入 `AppStorage` 和 `NSUserDefaults`，但本链在 `0x10021f1ac..f250` 的实际 terminal API 是 `Foundation.Data.write`。
* `0x100ab762f`/`0x100ab8c97` 确有 ObjC selector `objectForKey:`/`setObject:forKey:`，但本链并未使用它们。

故本项结论是：**章节块缓存的已证实持久化介质为 JSON 文件；并非本路径上的 UserDefaults/AppStorage/SQLite。**

### 3. 已证实：缓存命中/失效后回落到解析，且落盘失败会走错误传播路径

**命中比较与读取入口：**
```asm
0x10021e8f0  ; 缓存表按 key 查找
0x10021e930  ldr  x20,[x20,#0x30]
0x10021e934  ldr  x8,[x20,#0x10]            ; bucket/entries count
0x10021e944  mov  x0,x21                    ; key
0x10021e948  bl   0x10018c4e4               ; 查找
0x10021e950  ldr  x8,[x20,#0x38]
0x10021e954  ldr  x21,[x8,x0,lsl #3]        ; 命中对象
```

**解析或取缓存后的写盘 gate：**
```asm
0x10021f188  cbz  w23,0x10021f204           ; 条件失败：转错误路径
0x10021f190  bl   Foundation.JSONEncoder...Ma
0x10021f1ac  bl   Foundation.JSONEncoder.init()
0x10021f1e0  bl   Foundation.JSONEncoder.encode(_:)
0x10021f1e4  cbz  x21,0x10021f22c           ; 无 Swift Error 才写文件
...
0x10021f250  bl   Foundation.Data.write(to:options:)
0x10021f25c  cbz  x21,0x10021f378           ; 有 Error 转错误处理
```

**中文解释。** 缓存查找的非空对象会沿调用方直接作为返回/命中结果；未命中或不满足前置验证则继续分章解析（最终调用 `0x100243054`）。JSON 编码及文件写均检查 Swift error 寄存器 `x21`，失败不伪装为成功。

### 4. 未证实：`CachedTextBlocks` 的独立 Decodable witness、具体 JSON 文件名/目录、SQLite 路径

`TextBlock` 的 `Encodable`/`Decodable` 具体函数已见于 `0x1001ae860` / `0x1001aeb24`；本轮未从 Swift protocol conformance section 解出 `CachedTextBlocks` 自身 witness 表条目，也未在已提取的范围内命中直接 `JSONDecoder.decode` 的 `CachedTextBlocks` 实参。该类型在此链上的 JSON 编码事实由动态容器/上游 blocks 数据流与 `JSONEncoder` 实调用闭合，但“其 witness table 的精确虚拟地址”仍为**未证实**。

文件 URL 来自调用前构造：`0x10021f124..f174` 先对 `x27`（目标 URL）执行 `Foundation.URL.deletingLastPathComponent`，随后经 `FileManager` ObjC 调用创建父目录；但本轮未将最终 filename 的完整 Swift String 还原成文本，故**完整磁盘相对路径未证实**。同样，没有该链调用 SQLite API，因而 SQLite 作为此缓存介质为**未证实且无正向证据**。

## 二、`v41-txt-chapter-sequences-`：真实消费者、缓存 key 构造与文件缓存链

### 1. 已证实：literal 的直接消费者是 key 生成器 `0x10022f824`

**literal 与指令：**
```text
0x1009bbb40: "v41-txt-chapter-sequences-"
```

```asm
0x10022f860  adrp x8,0x1009bb000
0x10022f864  add  x8,x8,#0xb40              ; x8=0x1009bbb40
0x10022f868  sub  x8,x8,#0x20
0x10022f86c  orr  x1,x8,#0x8000000000000000 ; small/constant String representation
0x10022f874  mov  x0,#0x1a                  ; 26 bytes
0x10022f87c  bl   String.append(_:)
```

**中文解释。** 这里直接将 26-byte 常量前缀追加到临时 Swift `String`，已经是 `chapter-sequences` literal 的真实机器级消费者，不依赖字符串扫描猜测。

### 2. 已证实：key 还纳入至少四组调用参数及 `-indent`、`-paragraph` 设置

```asm
0x10022f880  ldr d0,[x19]                   ; 参数字段 0
0x10022f894  add x0,sp,#0x10
0x10022f8a0  bl  write(to: TextOutputStream)
...
0x10022f8a4..0x10022f8b0                    ; append "-"
0x10022f8b4  ldp x0,x1,[x19,#8]             ; 参数字段 +0x08/+0x10
0x10022f8bc  bl  String.append(_:)
...
0x10022f8d0  ldr d0,[x19,#0x18]
0x10022f8e0  bl  write(to: TextOutputStream)
0x10022f8f4  ldr d0,[x19,#0x20]
0x10022f904  bl  write(to: TextOutputStream)
0x10022f908..0x10022f920                    ; append "-indent"
0x10022f924  ldr d0,[x19,#0x28]
0x10022f934  bl  write(to: TextOutputStream)
...
0x10022f9c0..0x10022f9dc                    ; append "-paragraph"
0x10022f9e0  ldr d0,[x19,#0x40]
```

**中文解释。** 此函数的返回值是配置/文档 identity 与 `indent`、`paragraph` 参数共同确定的版本化 cache key。此前“prefix 仅孤立存在”的未闭合点至此闭合为：**prefix → String key 生成器 → 缓存 lookup → JSON/Data 文件写盘**。

### 3. 已证实：key 不在本路径交给 `UserDefaults.string(forKey:)` / `data(forKey:)`

key lookup 函数 `0x10021e8f0` 是内存表匹配：取 `x20+0x30` 的容器、`+0x10` count、调用 `0x10018c4e4` 查询、再从 `+0x38` indexed load 取得结果。写入端最终为 `Data.write`（第一节）。全链没有 `NSUserDefaults` key-value selector。

**结论边界。** 已证实它是“文件缓存 identity”；是否还被别的模块复用为 UserDefaults key，本轮没有第二消费者证据，故**未证实**。

## 三、TextBlock：字段、type 数值、标题数据流与 `ctx+0x44` 三来源

### 1. 已证实：TextBlock 的 CodingKey 文本包含 `id`、`title`、`endOffset`，`title` 参与 Codable 编码

`0x100aa5114` 是 TextBlock 字段描述符附近而不是类型名本体；其相对指针解码命中 CodingKey reflstr：

```text
0x100aa512c + (-0x10273) = 0x100a94eb9  "id"
0x100aa5144 + (-0x10288) = 0x100a94ebc  "title"
0x100aa515c + (-0x100c4) = 0x100a95098  "endOffset"
```

`TextBlock.encode(to:) @ 0x1001ae860` 的首个 key 对应 `id`，随后字段偏移由 metadata 取出后编码：

```asm
0x1001ae950  bl   KeyedEncodingContainer.encode(_:forKey:) ; key=0
0x1001ae960  bl   0x1001bdce0              ; TextBlock metadata/field offsets
0x1001ae968  ldrsw x8,[x0,#0x14]
0x1001ae974  add  x0,x24,x8                ; 读取下一个实际字段
0x1001ae990  bl   KeyedEncodingContainer.encode(_:forKey:) ; key=1
```

**中文解释。** `title` 是该 Codable 结构的一等字段，不是 UI 临时文字。`0x100aa5114` 周围可证实字段文字，但该区域没有 enum case 名文本；不得将其误报为类型名或 case 表。

### 2. 已证实：type=3 的临时 record `+0x20/+0x28` 为经 whitespace trim 后的 Swift String；它在最终 `TextBlock` 构造前被完整复制

**type=3 生成：**
```asm
0x10022c79c  bl   Foundation.CharacterSet.whitespaces.getter
0x10022c7b4  bl   String.trimmingCharacters(in:)
...
0x10022c804  madd x8,x26,x9,x8              ; 0x38-stride temporary record
0x10022c808  stp  x20,x28,[x8,#0x20]        ; record +0x20/+0x28 = trimmed String
0x10022c814  mov  w9,#3
0x10022c818  strb w9,[x8,#0x40]             ; record type=3
```

**最终数组复制 helper `0x10020b064`：**
```asm
0x10020b084  ldr  x19,[x0,#0x10]            ; 源数组 count
0x10020b0c0  ldp  x27,x22,[x25,#-0x10]      ; 对应源 record 的 +0x20/+0x28
0x10020b0c4  ldr  x28,[x25]                 ; 对应源 record 的 +0x30
...
0x10020b0ec  madd x8,x24,x26,x20            ; 目标 0x38 stride
0x10020b0f0  stp  x27,x22,[x8,#0x20]        ; 原样复制 String 两 word
0x10020b0f4  str  x28,[x8,#0x30]
```

**调用点：**
```asm
0x10022ded4  bl   0x10020b064
0x10022ded8  mov  x21,x0
```

**中文解释。** “type=3 的 trimmed title 文本”在临时 record `+0x20/+0x28` 落地，后被 `0x10020b064` 无变换复制到目标 0x38-stride 元素的相同偏移。该复制是 title 字符串到最终块数组的已证实数据链。

**严格边界。** 本轮未把 `0x10020b064` 输出元素的 runtime metadata 与 `TextBlock.title` 字段偏移做最后一跳同一性证明；因此“该输出元素就是 Codable `TextBlock` 实例、其 `+0x20/+0x28` 必然等于 `TextBlock.title`”为**高度关联但未证实**。已证实的是：临时 type=3 字符串确实在最终 0x38-stride 块数组中保留。

### 3. 已证实：type=3/7/8/9 是数值分类码；业务 case 名仍未证实

```asm
0x10022c814  mov  w9,#3
0x10022c818  strb w9,[x8,#0x40]

0x10022c934  ldr  w8,[x19,#0xa8]
0x10022c93c  mov  w8,#9
0x10022c940  csel w8,w8,w24,ne
0x10022c944  ldr  w9,[x19,#0xb0]
0x10022c94c  mov  w9,#7
0x10022c950  csel w8,w9,w8,ne
0x10022c954  ldr  w9,[x19,#0xd0]
0x10022c95c  mov  w9,#8
0x10022c960  csel w22,w9,w8,ne
```

**中文解释。** 优先级严格为：`ctx+0xd0 != 0 → 8`；否则 `ctx+0xb0 != 0 → 7`；否则 `ctx+0xa8 != 0 → 9`；全零时沿用既有 `w24`。字段描述符只给出 `title` 等 CodingKey，未提供 `TextBlock.type` 的枚举 case 文字。故 **3/7/8/9 的“标题/正文/段落”等业务名全部未证实**。

### 4. 已证实：`ctx+0x44` 是三源非零状态 OR；各源的精确置位 predicate 未闭合

```asm
0x10022c2ac  ldr w8,[x19,#0xd0]
0x10022c2b0  ldr w9,[x19,#0xb0]
0x10022c2b4  orr w8,w8,w9
0x10022c2b8  ldr w9,[x19,#0xa8]
0x10022c2bc  orr w8,w9,w8
0x10022c2c0  str w8,[x19,#0x44]
...
0x10022c710  ldr w9,[x19,#0x44]
0x10022c714  tbnz w9,#0,0x10022c8c8
```

**中文解释。** `ctx+0x44 = ctx+0xd0 | ctx+0xb0 | ctx+0xa8`，其低位为 1 时跳入 `0x10022c8c8` 的后续分类路径。`+0xd0/+0xb0/+0xa8` 已经能分别控制 8/7/9 的选择（上项），但本轮没有从函数入口到三字段每一次 store 的完整 def-use 链。因此三字段的“置位条件/业务含义”为**未证实**，不将它们命名为缩进、标题级别或段落标志。

## 四、`0x100243054 +0x10`：实际为 split 后行数组 count；并非最终 TextBlock 块计数

### 1. 已证实：`0x100243054` 调用 `0x10022b890`，随后读取返回数组 `+0x10` 作为迭代上界

```asm
0x100243208  bl   0x100029c5c               ; 准备 parser context
0x10024320c  mov  x0,x23
0x100243210  mov  x1,x25                    ; 输入 Swift String
0x100243214  bl   0x10022b890               ; LF split / 分类前数组生成
0x100243218  mov  x28,x0
0x10024321c  ldr  x21,[x0,#0x10]            ; count
0x100243220  mov  x20,x23
0x100243224  cbz  x21,0x100243344
```

接着处理每个元素：
```asm
0x100243228  mov  x24,x20
0x10024322c  ldp  x20,x19,[x28,#0x20]
0x100243230  ldr  x23,[x28,#0x30]
...
0x100243320  ldr  x19,[x28,#0x10]
0x100243328  cmp  x19,#3
0x10024332c  b.hs 0x1002434ac
```

**中文解释。** `x28` 是 `0x10022b890` 返回的 Swift Array；Swift native Array 的元素 count 在对象 `+0x10`。该 count 用来决定“有无 split 后候选”和后续遍历/分支，故它是**分割/候选行数组的 count**，不是 `0x100243054` 最终返回的 TextBlock 数组 count。

### 2. 已证实：最终 `TextBlock`/块数组的增长另有独立 `+0x10` 写点，元素 stride 为 0x18

在 `0x100243600..0x100243668`：
```asm
0x100243620  mov  x23,x0                    ; 新块数组对象
0x100243624  ldp  x20,x8,[x0,#0x10]         ; oldCount, capacity/word
0x100243628  add  x19,x20,#1
0x10024362c  cmp  x20,x8,lsr #1
0x100243634  str  x19,[x23,#0x10]           ; final array count = oldCount+1
...
0x100243654  madd x1,x9,x20,x8              ; 以旧 count 索引目的元素
0x100243660  mov  x0,x24                    ; TextBlock value
0x100243664  bl   0x10002962c               ; value-witness copy 到新元素
```

**中文解释。** 这里才是最终块数组 append：array `+0x10` 增 1；元素地址计算使用 metadata 中读出的 stride（该路径加载的值为 `0x18`）。因此题述 `0x100243054` 的“`+0x10` 计数”须区分两处：

1. `0x10024321c`：`0x10022b890` 返回的 split/候选行数组 count；
2. `0x100243634`：本函数内部最终 TextBlock/块数组的 count。

二者均为 Swift Array count，但对象不同、业务层不同。

### 3. 可实现伪代码（仅表达已闭合部分）

```swift
// key：由 0x10022f824 构造；完整参数字段名未证实。
let key = "v41-txt-chapter-sequences-" + identityAndSettings

// 缓存命中表与文件 JSON 写入链已证实；读取侧的 JSONDecoder witness 地址未证实。
let blocks = parseTextToBlocks(text)         // 0x100243054
let wrapper = CachedTextBlocks(blocks: blocks)
let data = try JSONEncoder().encode(wrapper)
try data.write(to: cacheURL, options: /* raw 1 */)

// 0x100243054 内：
let candidates = splitAndPreclassify(text)   // 0x10022b890; candidates.count 是 +0x10
for candidate in candidates { ... }
var finalBlocks: [TextBlock] = []
finalBlocks.append(block)                    // finalBlocks.count 另一个 +0x10
```

### 4. 待验证与下一步建议

1. 在运行时对 `Foundation.JSONDecoder.decode(_:from:)` 设断点，记录 metadata/witness 参数，补出 `CachedTextBlocks.Decodable` 的具体 witness 与读盘函数。
2. 对 `0x10022c2ac` 之前的 `ctx+0xa8/+0xb0/+0xd0` 所有 `str w*,[x19,#offset]` 做静态 xref/动态 watchpoint，分别闭合置位 predicate。
3. 在 `0x100243654`/`0x10002962c` 和 `TextBlock.encode @ 0x1001ae860` 同时观察对象字段，验证最终 0x18-stride value 的 `title` 偏移，消除“type=3 title 到 TextBlock.title”最后一跳。
4. 采集实际 cache 文件；以 JSON 反序列化观察顶层是否为 `{"blocks": [...]}`，并比对 key 所派生 filename/目录。
