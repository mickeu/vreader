# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 10

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）。地址均为 Mach-O vaddr（`0x100000000 + fileoff`）。本轮承接补证 1–9；所有结论均限定在实际指令、字段元数据或静态调用边可闭合的范围。未能从二进制闭合者明确标为**未证实**。

## 一、TextBlock.title 最终映射、type 值与 kind 特殊路径

### 1. 已证实：TextBlock 的字段声明顺序为 `id, bookId, title, startOffset, endOffset, index, type, chapterStartOffset, continuesParagraph`

**证据（metadata / field descriptor）：**

```text
TextBlock metadata          0x100ac536c
nominal descriptor          0x1009d8ecc
field descriptor            0x100aa5114
field count                 9
fields (metadata extractor):
id, bookId, title, startOffset, endOffset, index, type,
chapterStartOffset, continuesParagraph
```

`0x100aa5114` 的头部中 `000c0000 00000009` 即 field-record-size `0x0c` 与 field-count `9`；该 descriptor 被 metadata `TextBlock` 直接引用。故字段名及顺序为机器元数据事实，不是按 UI 文案猜测。

### 2. 已证实：`TextBlock.title` 的最终实例偏移由 metadata offset-vector 的 `+0x18` 取得；`0x100242f2c..f34` 是其最终写点，值来自解析结果中的两-word Swift String

补证 9 只确认 `0x100242f34` 是“某个 String 字段”。本轮通过 `TextBlock.encode(to:)` 的编码次序，把 metadata vector 和字段顺序对齐，闭合为 `title`：

```asm
; TextBlock.encode(to:)：0x1001ae860
0x1001ae99c  ldrsw x8,[x25,#0x18]      ; metadata field-offset vector slot +0x18
0x1001ae9a0  add   x8,x24,x8
0x1001ae9a4  ldp   x0,x1,[x8]          ; 取两 word String
0x1001ae9a8  mov   w8,#2
0x1001ae9ac  sturb w8,[x29,#-0x43]     ; CodingKey raw value 2
0x1001ae9c0  bl    0x100975d28         ; 对该 String 编码
```

该 encode 函数此前已从 `TextBlock` conformance 进入；字段 0/1/2 的编码顺序与 metadata 的 9 个字段顺序一致。第 0 项在 `0x1001ae950`，第 1 项在 `0x1001ae990`，而上列第 2 项使用 vector `+0x18`、key raw value `2`，且为两 word Swift String。因此：**metadata vector `+0x18` 是 `title` 实例字段偏移。**

同一 slot 在构造函数 `0x100243054` 内被写入：

```asm
0x100242f2c  ldrsw x8,[x21,#0x18]      ; x21=TextBlock metadata，取 title offset
0x100242f30  add   x8,x28,x8            ; x28=新 TextBlock 实例
0x100242f34  stp   x20,x25,[x8]         ; 写 title 的 Swift String(word0, word1)
```

**中文解释。** 这纠正补证 9 的保守边界：`0x100242f34` 现已闭合为**最终 `TextBlock.title` 物理写点**。与之相邻的

```asm
0x100242f3c  ldrsw x8,[x21,#0x1c]
0x100242f40  str   x22,[x28,x8]
```

则是字段序号 3（`startOffset`）的整数写入；`x22` 是块起始索引，绝非 title。

### 3. 已证实：最终 title 的直接值源是投影数组元素 `+0x20/+0x28`，而该投影由临时 0x38-stride record 同偏移复制；type=3 与 type=7 进入此前均为 whitespace-trim 后的当前行

**投影复制：**

```asm
; 0x10020b064，输入记录步长 0x38
0x10020b0e4  add x25,x25,#0x38
0x10020b0f0  stp x27,x22,[x8,#0x20]
0x10020b0f4  str x28,[x8,#0x30]
```

其输入侧从 0x38-stride 临时记录的 `+0x20/+0x28/+0x30` 取值（补证 4 已逐指令确认），输出元素保存到 `+0x20/+0x28/+0x30`。`0x100242110` 读取该投影时先拷贝元素，随后在 type==3 情形执行 title/正则相关检查；最终构造循环再把该 String 送入上项 `0x100242f34`。

type=3 临时记录的 String 产生：

```asm
0x10022c794  ldr x23,[x19,#0x88]         ; 当前行 String
0x10022c79c  bl  Foundation.CharacterSet.whitespaces.getter
0x10022c7a4  mov x0,x23
0x10022c7b4  bl  0x100975638              ; String.trimmingCharacters(in:)
0x10022c7b8  mov x20,x0
0x10022c7bc  mov x28,x1
0x10022c808  stp x20,x28,[x8,#0x20]
0x10022c814  mov w9,#3
0x10022c818  strb w9,[x8,#0x40]
```

type=7 路径同样以当前行 `ctx+0x88` 做 whitespace trim：

```asm
0x10022cb1c  ldr x21,[x19,#0x88]
0x10022cb24  bl  Foundation.CharacterSet.whitespaces.getter
0x10022cb2c  mov x0,x21
0x10022cb38  bl  0x100975638              ; trimmingCharacters(in:)
0x10022cb3c  mov x20,x0
0x10022cb40  mov x25,x1
```

**结论。** 对可达上述 record→projection→TextBlock 构造链的 type=3/7 记录，最终 `TextBlock.title` 的值源是**当前行经 `CharacterSet.whitespaces` 的 `trimmingCharacters(in:)` 后的完整 String**，而不是 `0x100242f40` 中的循环索引。是否存在另一条为 type=3/7 覆盖该 String 的路径，当前静态范围内**未证实**。

### 4. 已证实：`type=3/7/8/9` 是持久化到 `TextBlock.type` 的数值；源码 enum case 名只对 `BlockType` 可见，不能移植给 `TextBlock.type`

TextBlock 编码器对第 6 个字段（metadata vector `+0x28`）读取一个 byte：

```asm
0x1001aea50  ldrsw x8,[x25,#0x28]
0x1001aea54  ldrb  w8,[x24,x8]            ; TextBlock field #6
0x1001aea58  sturb w8,[x29,#-0x47]
0x1001aea5c  mov   w8,#6                  ; CodingKey raw value 6
0x1001aea88  bl    KeyedEncodingContainer.encode(...)
```

结合字段顺序，第 6 项为 `type`，所以 parser 写进临时记录的 `3/7/8/9` 经后续构造会成为 `TextBlock.type` 的数值。

**反证 case-name。** metadata 中另有 `BlockType`（`0x100ac53b4`）且其字段/case 名为 `chapter, autoBlock`；它不是 `TextBlock.type` 的 nominal type。`TextBlock.type` 对应的独立 enum nominal descriptor、以及 3/7/8/9 的源码 case-name，在 `meta_all.json`、`types.json`、`descriptors.out` 与该编解码器中均未取到。因此：

* `type=3/7/8/9` 的**数值写入、存盘与读取**：已证实；
* 把它们命名为“正文/标题/空行/章节”等：**未证实**；
* `type=3` 的客观特殊性：已证实——`0x10024219c cmp w8,#3` 后仅 type 3 进入 `0x1002421a8..24224c` 的 NSString/Unicode-offset 查询路径；其业务名仍未证实。

### 5. kind 2 / kind 3：已证实两者驱动不同 special path；“只有 kind2/3 写 title”未证实

Rule 消费处：

```asm
0x10022c2f8  ldrb w27,[x8]                ; rule kind
0x10022c2fc  ldp  x9,x23,[x8,#8]          ; regex + accompanying object
0x10022c300  ldrb w25,[x8,#0x18]          ; flag
...
0x10022c3a4  mov x22,x27
0x10022c3a8  cmp w22,#2
0x10022c3ac  b.ne 0x10022c470
```

kind=2 进入 `0x10022c3b0..c3ec`，其中对 match object 先取长度，只有 `length >= 3` 时取 index 2 并将其与当前 Swift String 作桥接/比较；失败转 `0x10022c674`。kind≠2 落入 `0x10022c470`：

```asm
0x10022c47c  cmp w22,#3
0x10022c480  b.ne 0x10022c6fc
0x10022c484  cbz x0,0x10022c6cc
```

kind=3 因而只在非空 `x0` 时进入 `0x10022c488..c5ec`：此路径对当前行执行 whitespace trim，并构造 regex literal `^\\p{Han}`（即时常量字节：`5c 5e 70 7b 48 61 6e 7d`），再做 Foundation compare，最终在 `0x10022c5e4 eor w26,w20,#1` 得到一个反转结果位。

**严格结论。** kind=2 和 kind=3 的确走不同分支，且 kind=3 可见汉字正则及 whitespace-trim；但是从这些 Rule 分支到最终 `TextBlock.title` 的一对一写入条件尚未完成支配关系闭合。尤其 `0x100242f34` 是最终统一构造循环的写点，不能据此断言“仅 kind2/3 写 title”或“其它 kind 写别处”。后二命题均为**未证实**。

## 二、Rule `+0x10`、ctx+0x44 与三来源行分类

### 1. 已证实：Rule `+0x10` 在主循环中为伴随对象 word，被 retain/release；没有已定位的值比较或分支消费

```asm
0x10022c2f4  add x8,x8,x24,lsl #5         ; Rule stride 0x20
0x10022c2f8  ldrb w27,[x8]                ; +0x00 kind
0x10022c2fc  ldp  x9,x23,[x8,#8]          ; +0x08, +0x10
0x10022c300  ldrb w25,[x8,#0x18]          ; +0x18 flag
0x10022c304  bl   objc_retain_x9          ; retain +0x08 object
0x10022c308  bl   objc_retain             ; x0=+0x10 object
0x10022c30c  str  x0,[x19,#0x100]
...
0x10022c740  ldr x8,[x19,#0x100]
0x10022c744  bl  objc_release_x8
```

因此 `Rule+0x10` 的数据流可精确写成：`ldp` 第二 word → `objc_retain` 返回 → `ctx+0x100` → `objc_release`。主路径中随后参与 `cmp` 的是 `w27`（kind）、`w25`（flag）及其它函数结果，**不是** `Rule+0x10` 的数值。

**结论。** `+0x10` 是一个 Objective-C/桥接对象所有权字段这一点由 retain/release 证实；它是否是 flagB、附加正则对象、配置对象，或经其内部方法间接影响分支，均**未证实**。没有证据支持“它与 flagB 组合决定正则分支”。

### 2. 已证实：ctx+0x44 是“特殊分类存在”gate，而不是三源业务名称本身

两次明确写点：

```asm
; 早期 gate：a8 | d0 | b0 | helper(0x10023fbac)
0x10022c1c0  ldr w8,[x19,#0xa8]
0x10022c1c4  ldr w9,[x19,#0xd0]
0x10022c1c8  orr w8,w9,w8
0x10022c1cc  ldr w9,[x19,#0xb0]
0x10022c1d0  orr w8,w9,w8
0x10022c1d4  orr w8,w8,w0
0x10022c1d8  tbnz w8,#0,0x10022c278

; 后期回写：仅 d0 | b0 | a8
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

所以 `ctx+0x44!=0` 会绕过常规 `0x100240474` 判定，直接走 `0x10022c8c8` 的 whitespace-trim/分类汇合路径。它语义上可严谨称作**a8/b0/d0 特殊分类命中 gate**；不能称“正文/空行/标题标志”，因为三源 selector/常量尚未恢复为业务名称。

### 3. 已证实：三源与 type 数值优先级；每个源的业务格式名仍未证实

```asm
0x10022c934  ldr w8,[x19,#0xa8]
0x10022c93c  mov w8,#9
0x10022c940  csel w8,w8,w24,ne
0x10022c944  ldr w9,[x19,#0xb0]
0x10022c94c  mov w9,#7
0x10022c950  csel w8,w9,w8,ne
0x10022c954  ldr w9,[x19,#0xd0]
0x10022c95c  mov w9,#8
0x10022c960  csel w22,w9,w8,ne
```

即：`d0!=0 → 8`，否则 `b0!=0 → 7`，否则 `a8!=0 → 9`，否则沿用 `w24`。三个来源的 predicate（补证 9）可复核为：

* `a8`：当前行非空、下一元素存在、下一行 prefix 条件通过、ObjC 查询非空才写 1；失败显式清零（`0x10022bc5c..be30`）。
* `d0`：当前行桥接 NSString 后的 ObjC 查询非空才写 1（`0x10022bf04..bf64`）。
* `b0`：先过 `String.hasPrefix`，再由 ObjC 查询非空写 1（`0x10022bf68..c004`）。

**结论。** a8/b0/d0 是三种可区分的“行满足检测器”状态，且 d0/b0/a8 分别对应最终数值 8/7/9；它们究竟是正文、空行、标题或其它行类，**未证实**。

## 三、`v41-txt-chapter-sequences-` 读取用途与 `0x100241fd0` 间接引用复核

### 1. 已证实：`v41-txt-chapter-sequences-` 只有 key 生成调用点；本样本中未发现以该 key 为实参的 JSONDecoder/JSONSerialization 读取点

key 生成器：

```asm
0x10022f860  adrp x8,0x1009bb000
0x10022f864  add  x8,x8,#0xb40            ; "v41-txt-chapter-sequences-"
0x10022f86c  orr  x1,x8,#0x8000000000000000
0x10022f874  mov  x0,#0x1a
0x10022f87c  bl   String.append(_:)        ; 0x10022f824 内
```

静态 BL xref 仅见：

```text
0x100244d20  bl 0x10022f824
0x10038ac3c  bl 0x10022f824
```

前者把返回 String 存于对象字段：

```asm
0x100244d20  bl  0x10022f824
0x100244d24  str x0,[x19,#0xf0]
0x100244d28  str x1,[x19,#0x90]
```

后者位于 SwiftUI 字符串拼接/描述性路径。全量反汇编中 `Foundation.JSONDecoder.decode` 的已定位章节块读点仍为 `0x10020f798`，其 URL 是 `textBlocks-v12.json`，而不是该 key。针对该前缀的 xref 没有找到 `JSONSerialization`、`Data(contentsOf:)` 或 `JSONDecoder.decode` 调用。

**结论。** 本样本可证实 `v41-...` 是 identity/key 生成产物并被至少一个上层对象存储；“该 key 有 JSON 读取”“用于章节序列连续性校验”均为**未证实**。这也再次排除把该 key 当作 `textBlocks-v12.json` basename 的说法。

### 2. 已证实：`0x100241fd0` 自身是连续/间隔阈值谓词，但没有 direct `BL`；真实调用者走 `0x100242110`，故其直接用途仍未闭合

函数 `0x100241fd0` 对一个 0x10-stride 序列作如下检查：

```asm
0x100241fd4  add  x12,x11,x0,lsl #4
0x100241fd8  ldrb w10,[x12,#8]
0x100241fdc  tbz  w10,#0,0x100241fe8      ; 当前项 flag bit0
0x100241fe0  mov  w0,#0; ret

0x100241ff8  adds x13,x12,#1
0x100242004  add  x14,x11,x10,lsl #4
0x100242008  ldrb w15,[x14,#8]
0x10024200c  tbnz w15,#0,0x1002420d4
0x100242010  ldr x14,[x14]
0x100242014  cmp x14,x13                  ; next.value == current.value+1
...
0x100242064  ldr x14,[x12,#0x18]          ; 0x38-stride record offset
0x100242070  ldr x10,[x13,#0x18]
0x100242074  subs x14,x10,x14
0x10024207c  cmp x14,#8
0x100242080  b.lt 0x100241fe0             ; 差距不足 8，继续失败路径
...
0x10024208c  subs x13,x12,x14
0x100242094  cmp x13,#0x12c
0x100242098  b.lt 0x100241fe0
...
0x1002420cc  cmp x8,#0x12b
0x1002420d0  cset w8,gt
0x1002420d4  mov x0,x8; ret
```

这严格证明它比较相邻序列 value 的 `+1` 连续关系，及关联 0x38-stride 记录中两个 offset 的距离阈值（`8`、`0x12c`、`0x12b`）。但它无函数 prologue，且全量 `full.asm` xref 未见 `bl 0x100241fd0`；在本轮恢复范围也未定位 `blr` 的函数指针指向其入口。

已确认的相邻上层函数调用链是：

```asm
0x10022decc  bl 0x100242110
0x10022ded0  mov x24,x0
0x10022ded4  bl 0x10020b064
```

`0x100242110` 内有 type==3 专用处理（`0x10024219c..24224c`），但这不是 `0x100241fd0` 的 call edge。因此：**`0x100241fd0` 的算法行为可证实，作为“章节序列连续性校验”的直接调用归属未证实。**

## 四、可实现边界、纠错与待验证项

### 1. 已证实部分的最小实现模型

```swift
// TextBlock metadata order 已由 0x100aa5114 取证
struct TextBlock {
    var id: UUID
    var bookId: String
    var title: String          // metadata offset-vector +0x18
    var startOffset: Int       // +0x1c
    var endOffset: Int         // +0x20
    var index: Int             // +0x24
    var type: UInt8            // +0x28
    var chapterStartOffset: Int?
    var continuesParagraph: Bool
}

// parser 对 type 3/7 的已证实 title-input
let candidate = currentLine.trimmingCharacters(in: .whitespaces)
// 临时 0x38-record +0x20/+0x28 -> 0x10020b064 投影 -> 构造器
block.title = candidate        // 物理写点 0x100242f34

if ctx.d0 != 0 { block.type = 8 }
else if ctx.b0 != 0 { block.type = 7 }
else if ctx.a8 != 0 { block.type = 9 }
else { block.type = inheritedType }
```

`id/bookId` 的具体源、`startOffset/endOffset/index` 在本轮未逐个追回，故伪代码不补造它们的赋值公式。

### 2. 本轮纠错/收紧

1. 补证 9 对 `0x100242f34` 只称“未知 String 字段”现可修正为：**最终 `TextBlock.title` 写点**；证据是 `TextBlock.encode(to:)` 的 field vector `+0x18`、CodingKey=2 和字段元数据顺序三者闭合。
2. `0x100242f40` 不是 title；它是 `startOffset` 写点，值为分块循环起始索引 `x22`。
3. `Rule+0x10` 不存在已定位的条件比较消费者；当前能证实的是对象 retain/store/release 生存期，不能命名成 flagB。
4. `TextBlock.type` 的 `3/7/8/9` 源码 case-name 未从元数据获得；不得把另一个 `BlockType.chapter/autoBlock` 的 case 名挪用过来。
5. `0x100241fd0` 没有 direct call 的结论经全量 BL xref 复核仍成立；不得因算法形状就断言它已在本 TXT 主链执行。

### 3. 待验证项与下一步建议

1. 解析 ObjC selector slots `0x100b64eb0`、`0x100b650c8`、`0x100b645d8` 指向的 selector/name，闭合 a8/b0/d0 所检测的实际文本模式，从而为 type 7/8/9 命名。
2. 用运行时断点或 Hook 记录 `0x100242f34` 的 `x20/x25`，分别喂入 kind 2、kind 3 和其它 kind 的文本，验证是否所有最终块皆写 title、以及是否有后续 title 覆盖。
3. 追 `0x100242110` 所调用的 `0x100249a60/0x100249adc` 与其间接函数表，定位是否存在取得 `0x100241fd0` 地址的闭包/函数指针；仅得到 call edge 后才可把它纳入章节连续性链。
4. 追两个 `0x10022f824` 调用返回 key 的后续 consumers（尤其 `0x100244d24` 存储字段的读点），而非以字符串前缀推定 JSON cache；只有出现 Data/decoder 或缓存 API 才能命名其持久化介质。
