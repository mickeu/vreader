# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 4

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）。地址均为 Mach-O vaddr。以下严格区分已证实与未证实；“无直接引用”仅表示本轮对静态直接寻址/`BL imm26` 的扫描结果，不等于 Swift 动态派发绝对不可能到达。

## 一、章节识别结果、标题数据流与 Rule 槽复核

### 1. 识别函数的返回值已经闭合到 `x21`，但其元素字段尚不能命名为 title/type

**结论：** `0x10022b890..0x10022df44` 以 `x21` 返回一个 Swift Array（或同形的带 count 的堆对象）；它来自 `0x10020b064` 对临时 0x38-byte 记录数组的投影复制。该返回对象随后由 `0x100243054` 读取 `+0x10` 作为元素数。不能仅由这条链将某一 0x38 记录中的 `+0x20` 宣布为 `TextBlock.title`。

**依据：**

* `0x10022ded4  bl 0x10020b064`，紧接 `0x10022ded8  mov x21,x0`；退出前 `0x10022df24 mov x0,x21`，`0x10022df44 ret`。这是返回寄存器闭环。
* `0x10020b084 ldr x19,[x0,#0x10]` 取输入数组计数；循环中：
  ```asm
  0x10020b0c0 ldp x27,x22,[x25,#-0x10]
  0x10020b0c4 ldr x28,[x25]
  0x10020b0ec madd x8,x24,x26,x20       ; x26=0x18
  0x10020b0f0 stp x27,x22,[x8,#0x20]
  0x10020b0f4 str x28,[x8,#0x30]
  ```
  输入游标每次 `0x10020b0e4 add x25,x25,#0x38`，故它从每个 0x38-byte 输入元素取 `+0x20/+0x28/+0x30` 三个 word，写到新数组元素的 `+0x20/+0x28/+0x30`。该函数未读/未写原记录的 `+0x38` 以后部分。
* 上游 `0x100243214 bl 0x10022b890` 后：`0x100243218 mov x28,x0; 0x10024321c ldr x21,[x0,#0x10]`。所以调用者确实把返回物当作 Swift array-like 对象消费。

**C 风格最小还原（字段名故意保持原始偏移）：**
```c
// 0x10020b064：输入每项步长 0x38；输出数组元素至少使用 +0x20..+0x30。
for (i = 0; i != in->count; ++i) {
    out[i].word20 = in[i].word20;
    out[i].word28 = in[i].word28;
    out[i].word30 = in[i].word30;
}
return out;
```

### 2. 命中记录中两 word 标题候选的落点，可证实到“临时记录 +0x20”，不可证实到最终 `TextBlock.title`

**结论：** 特殊路径把 `0x100975638` 的 Swift String 两 word返回值写进临时 0x38-byte 元素 `+0x20/+0x28`；`0x10020b064` 又复制这两个 word。因此标题候选至少穿过该复制链。但当前证据未将“临时元素 +0x20”与名义类型 `TextBlock.title` 的 ABI field offset 对齐，不能把它称为最终 title 字段。

**依据：**

```asm
0x10022c7a4  mov x0,x23
0x10022c7a8  ldr x1,[...,#0x938]          ; CharacterSet 相关元数据/值
0x10022c7b0  ldr x2,[x19,#0x20]
0x10022c7b4  bl 0x100975638
0x10022c7b8  mov x20,x0
0x10022c7bc  mov x28,x1
...
0x10022c800  madd x8,x26,x9,x8            ; x9=0x38
0x10022c808  stp x20,x28,[x8,#0x20]
0x10022c814  mov w9,#3
0x10022c818  strb w9,[x8,#0x40]
```

`0x10022c7a0` 只是将 `x20` 设为栈中两 word 临时值的地址；`0x10022c7a4..7b4` 才是 `0x100975638` 的实际调用与返回值保存。上游输入来自 `0x10022c788..790`：`[x19,#0x108]` 与 `[x19,#0xc0]` 先被写至栈临时区；没有看到“整行长度”“截断长度”立即作为常数或范围传入该 helper。

**整行/截断结论：未证实。** 该 helper 是一个外部/未命名 Swift 调用，且 `x2=[x19,#0x20]` 的精确语义尚未解析；仅凭 `CharacterSet.whitespaces` 相关准备，不能断言它是 trim、substring 或整行复制。

### 3. `0x10023faf0` 的分支是“保留原 String 或替换为 whitespace 处理后的 String”

**结论：** `0x10023faf0` 以后对常量 `0x1009bb8a0` 表示的 String 执行区分大小写/本地化比较（`Foundation` 的 range/compare helper），并依据比较结果二选一：位 0 为 1 时保留 `x19` 所代表的原字符串；为 0 时选 `x26/x25`（前面由 `0x100975638` 产出的 String）。至于该结果是否专用于章节 title、比较 literal 的全文语义、以及“命中”的业务含义，未证实。

**依据：**

```asm
0x10023faec  adrp x8,0x1009bb000
0x10023faf0  add  x8,x8,#0x8a0
0x10023faf8  sub  x8,x8,#0x20
0x10023fafc  orr  x8,x8,#0x8000000000000000   ; Small/String literal 表示
...
0x10023fb38  sub x0,x29,#0x70
0x10023fb58  bl  Foundation....NSStringCompareOptions... ; 返回状态在 x2
0x10023fb64  mov x20,x2
...
0x10023fb80  tbz w20,#0,0x10023fb98
0x10023fb84  mov x0,x19
0x10023fb88  bl swift_bridgeObjectRetain
0x10023fb8c  mov x0,x25
0x10023fb90  bl swift_bridgeObjectRelease
0x10023fb94  b 0x10023f98c
0x10023fb98  mov x21,x26
0x10023fb9c  mov x19,x25
```

所以可精确陈述为：该分支决定最终使用的两-word String；不能把它误述为单纯 Bool regex 匹配。

### 4. `Rule.+0x10`：复核结果为本二进制没有已解析的直接消费者，动态/反射路线未证实

**结论：** Rule 构建处持续写入 `+0x10`，但本轮以全量反汇编中的显式内存操作与核心消费者循环复核，未找到 `ldr/ldrb/ldrs* [ruleBase + index*0x20 + #0x10]` 的直接读取；核心循环只读取 `+0`、`+8/+0x10`（pair load 中第二 word）、`+0x18`，其中 `+0x10` 仅被带入 `ldp x9,x23,[x8,#8]` 的 `x23`，而后续它是 Swift bridge object（regex 对象所有权）而不是条件字段。故“+0x10 没有独立消费者”的静态结论维持。

**依据：**

```asm
; Rule 消费循环
0x10022c2f4 add  x8,x8,x24,lsl #5
0x10022c2f8 ldrb w27,[x8]          ; +0x00
0x10022c2fc ldp  x9,x23,[x8,#8]    ; +0x08 regex、+0x10 accompanying word
0x10022c300 ldrb w25,[x8,#0x18]    ; +0x18
0x10022c304 mov  x0,x9
0x10022c308 bl   swift_retain
```

构建端示例为 `0x10022e0f0 stp x0,x22,[x19,#0x28]`，即 `+0x08=regex`、`+0x10=x22`。在该消费路径中，`x23` 随后被 retain/release，符合 Swift 引用对象伴随字/所有权处理，但其精确源级类型仍未证实。

**反射/间接调用限制：** Swift 元数据、witness table、`blr` 动态调用可绕过直接 `BL`/寻址扫描。本轮未解析出指向 Rule `+0x10` 的反射 offset getter 或 witness accessor，因此“绝无消费者”不能证实；只能称“无已定位的直接消费者”。

### 5. `0x1009bb2e0` 与 regex 槽 `0x100b751b8`：无静态直接 xref 的结论复核

**结论：** 全量文本反汇编、`xrefs*.txt` 与 r2 未完成全分析前的 `axt` 均未给出 `0x1009bb2e0`、`0x100b751b8` 的直接 xref；因此本轮仍没有能证明此 regex 被执行、也没有能证明该全局槽被读取/写入的指令。它们的“无消费者”只能限定为**无已恢复的静态直接消费者**。

**依据：**

* 常量 `0x1009bb2e0` 的原文由 `cstring_addr.txt` 给出：`^[0-9０-９]+(?:年|月|日|个人|名|位|届|点|分钟|秒|元|米|斤|次|遍|天)(?:\p{Han}|[0-9０-９]|$)`。
* 对 `/tmp/txtr/full.asm`、`xrefs*.txt` 的地址文本扫描仅命中该常量定义行；对 `r2 -c 'axt @ ...'` 的直接查询无输出。
* `0x100b751b8` 是题定 regex 槽地址；同样未取到 `ldr/str` xref。因 r2 `aaa` 在 900 秒内未完成，不能用失败的全分析把“无 xref”升级为绝对结论。

## 二、章节序列键、连续性校验与缓存

### 1. `v41-txt-chapter-sequences-`：key 仅证实为 cstring，未证实读写者、值格式或持久化介质

**结论：** `0x1009bbb40` 确实是 UTF-8 cstring `v41-txt-chapter-sequences-`。本轮静态 xref 扫描没有恢复其装载、拼接、存储或读取指令，因此不能证实它对应 UserDefaults、文件或 SQLite，也不能证实值是 Swift String、JSON 或其他编码。

**依据：**

* `cstring_addr.txt`：`00000001009bbb40  v41-txt-chapter-sequences-`。
* `/tmp/txtr/full.asm` 与 `xrefs*.txt` 地址扫描没有出现该 vaddr 的引用行；r2 `axt @ 0x1009bbb40` 未产出 xref。
* 这与先前“值为 Swift String 非 JSON”的说法不构成充分证据：不存在可闭合的 key→setter/getter→编码器调用链，故该格式结论撤回为**未证实**。

### 2. `0x100241fd0` 连续性校验：函数体存在，但未发现直接调用

**结论：** `0x100241fd0` 是相邻元素的整数连续性和位置阈值校验函数；本轮在 `blrefs.txt` 和全量 `BL` 扫描中未找到任何 `bl 0x100241fd0`。因此“它被 chapter-sequences 缓存路径调用”的说法未证实；可能经函数指针/闭包间接调用，但未恢复该路径。

**依据：**

```asm
0x100241fb0 tbnz x0,#0x3f,0x100241fe0
0x100241fb4 adds x9,x0,#2
0x100241fbc ldr  x8,[x1,#0x10]
0x100241fc0 cmp  x9,x8
...
0x100242064 ldr  x8,[x2,x9]
0x100242068 ldr  x9,[x2,x10]
0x10024206c subs x8,x8,x9
0x100242070 cmp  x8,#8
...
0x1002420b8 subs x8,x8,x9
0x1002420bc cmp  x8,#0x12c
```

前段以 `x1+0x20 + index*0x10` 的记录比较相邻编号（前轮已复核）；后段额外要求两类差值不小于 `8` 与 `0x12c`。`blrefs.txt` 无目标 `#0x100241fd0`；全量 `full.asm` 中该地址仅为函数体开头。因此只能把它列为“可用的独立校验例程，调用者未证实”。

### 3. `CachedTextBlocks`：名义描述符与一个字段已证实；Codable witness、读写 caller、介质均未闭合

**结论：** `CachedTextBlocks` 是真实 Swift nominal type，描述符 `0x1009d97cc`，metadata accessor/记录指针 `0x100ac5444`，field descriptor `0x100aa636c`；已提取字段仅为 `blocks`。除此以外，没有得到它的 Codable witness table 到具体编码器/解码器、或到落盘 API 的调用链。

**依据：**

* `meta_all.json`：
  ```json
  {"ptr":"0x100ac5444","desc":"0x1009d97cc",
   "flags":"0x80000050","name":"CachedTextBlocks",
   "fields":["blocks"],"fielddesc":"0x100aa636c"}
  ```
* `types.json` 将 `edTextBlocks` 对应至 `0x1009d97cc`，大小标为 `80`；这是工具的元数据解析输出，能支持“类型存在/一个字段名存在”，不能单独证明持久化。
* 对 `TextBlock` 编解码 wrapper、key 构造器 `0x10022f824` 的 caller、以及 `CachedTextBlocks` 文字/描述符的直接扫描，均未给出 `JSONEncoder`、`PropertyListEncoder`、`UserDefaults`、SQLite selector、`FileManager`/文件 URL 与该类型连通的可验证链路。

### 4. `-indent` / `-paragraph` 是缓存 key 的数值组成，不是已证实的上层设置属性名

**结论：** `0x10022f824` 将入参记录中的两个 `Double` 以文本形式并入 key：`+0x28` 后缀 `-indent`，`+0x40` 后缀 `-paragraph`。这些偏移是该 key-builder 的入参 ABI，而非 `ReaderSettings` 或 `TextBlock` 的已命名字段；“对应 firstLineIndentCharacters / paragraphSpacing”的映射未证实。

**依据：**

```asm
0x10022f908..914  mov/movk x0, "-indent"
0x10022f920       bl append(_: String)
0x10022f924       ldr d0,[x19,#0x28]
0x10022f8e0       bl write(to:)             ; 将 double 文本写入
...
0x10022f9c0..9d8  mov/movk x0/x1, "-paragraph"
0x10022f9dc       bl append(_: String)
0x10022f9e0       ldr d0,[x19,#0x40]
0x10022f9f0       bl write(to:)
```

另有 `meta_all.json` 的 `ReaderSettings` 字段列表含 `paragraphSpacing` 与 `firstLineIndentCharacters`，但没有证据显示该对象以相同布局传至 `0x10022f824`。所以只能报告候选关联，不得确认为映射。

## 三、分段候选生成、CR/LF 与 TextBlock 字段

### 1. `0x1001cfb80` 是按“非 base character”遍历字符串并返回索引数组的函数；它不是已证实的 CR/LF 分段器

**结论：** `0x100243054` 确实在其 `x21==0` 分支调用 `0x1001cfb80(x23,x25)`，调用返回值落在调用者的栈记录中；`0x1001cfb80` 内部获取 `Foundation.CharacterSet.nonBaseCharacters`，并以字符串 UTF-16 距离/Unicode scalar 迭代构建 array。可证实它产生某类位置数组，不能证实它按 CR/LF 建立候选 16-byte 数组。

**依据：**

```asm
; 调用链
0x10024319c mov x0,x25
0x1002431a0 bl  swift_bridgeObjectRetain
0x1002431a8 mov x0,x23
0x1002431ac mov x1,x25
0x1002431b0 bl  0x1001cfb80
0x1002431b4 ldur q0,[x19,#0x28]
0x1002431b8 ldur q1,[x19,#0x18]
```

被调函数：
```asm
0x1001cfbd4..cfbe0  为 CharacterSet 值准备动态栈空间
0x1001cfd50          bl Foundation.CharacterSet.nonBaseCharacters
0x1001cfda4          str x25,[x8,#0x20]       ; array append 一个位置/值
0x1001cfdac          add x24,x28,x24
0x1001cfdb0          cmp x24,x19
0x1001cfdc8          bl _StringGuts...UnicodeScalar...
```

`nonBaseCharacters` 是组合附加符类别，不能被解释为 newline CharacterSet。没有出现 `0x0a`、`0x0d`、`U+3000` 常量比较，故 CR、LF、CRLF、空行、连续普通空格/全角空格的分割或 trim 规则均**未证实**。

### 2. `0x100243054` 到 recognizer 的实际调用链已闭合，但“候选数组为 16-byte”未证实

**结论：** `0x100243054` 是 recognizer 的直接上游：准备局部状态后 `0x100243214 bl 0x10022b890`。它传入的 `x0=x23,x1=x25` 是一个 Swift String 两 word；先前 `0x1001cfb80` 的结果被放入局部存储并经 `0x100029c5c` 处理。该过程中没有在已覆盖窗口看到一个“每项 16 byte 的 CR/LF candidate array”被明确构造。

**依据：**

```asm
0x1002431e4 stp q1,q0,[x19,#0x50]
0x1002431f0..1fc 准备 0x100029c5c 的 type/context 参数
0x100243200 add x1,x29,#-0x108
0x100243204 mov x0,x20
0x100243208 bl  0x100029c5c
0x10024320c mov x0,x23
0x100243210 mov x1,x25
0x100243214 bl  0x10022b890
```

因此实际顺序是：输入 String →（条件下 `0x1001cfb80`）→ 局部记录/`0x100029c5c` → `0x10022b890`。`0x100029c5c` 的返回/副作用尚未恢复，不能跨过它声称已得到按行候选数组。

### 3. `TextBlock.type=3/7/8/9`：生产值已证实，业务名仍未证实

**结论：** 识别器写出 type 值 `3`，以及按状态槽优先级选出 `7/8/9`；没有形成从这些 byte 到 Swift enum case 名或 UI/持久化业务语义的证据。不得把它们命名为 paragraph/image 等。

**依据：**

```asm
0x10022c814 mov w9,#3
0x10022c818 strb w9,[x8,#0x40]
...
0x10022c934 ldr w8,[x19,#0xa8]
0x10022c93c mov w8,#9
0x10022c940 csel w8,w8,w24,ne
0x10022c944 ldr w9,[x19,#0xb0]
0x10022c94c mov w9,#7
0x10022c950 csel w8,w9,w8,ne
0x10022c954 ldr w9,[x19,#0xd0]
0x10022c95c mov w9,#8
0x10022c960 csel w22,w9,w8,ne
```

当三个状态槽均非零时，机器优先级为 `8 > 7 > 9 > w24`。这是赋值规则，不是业务命名。

### 4. `ctx+0x44` 与 `0x100974b40` 第二返回 word：前者未证实，后者仅能确定机器谓词

**结论：** `ctx+0x44` 在 `0x10022b890` 的栈 frame 中没有获得直接读写证据；不得与元素 `+0x44` 混同。`0x100974b40` 的第二返回 word 被转移至 `w28` 并只以 `==1` 测试，进而决定是否清 `ctx+0x40`，但其文本/分段语义未证实。

**依据：**

```asm
0x10022c608 bl  0x100974b40
0x10022c60c mov x23,x0
0x10022c610 mov x22,x1
...
0x10022c61c cmp w28,#1
...
0x10022c654 tbz w20,#0,0x10022c6e0
0x10022c6e0 str wzr,[x19,#0x40]
```

而特殊记录写 `+0x44` 的指令为：
```asm
0x10022c81c sub x9,x29,#0xe0
0x10022c820 ldur w9,[x9,#0x43]
0x10022c82c str w9,[x8,#0x44]
```
它读取的是 frame-relative 临时区 `x29-0x9d`，并非 `[x19,#0x44]`。两者不能合并解释。

## 四、结案状态、待验证项与下一步

### 本轮新增闭合

1. `0x10022b890` 返回 `x21` 的数据流已闭合：`0x10022ded4 → 0x10020b064 → x21 → ret`；返回对象被 `0x100243054` 的 `+0x10` 计数消费。
2. 命中特殊记录的 String 两 word 已闭合到临时元素 `+0x20/+0x28`，并由 `0x10020b064` 继续复制；但尚不能命名为最终字段。
3. `0x10023faf0` 已精确还原为选择原 String/whitespace-helper String 的分支。
4. `0x1001cfb80` 已排除为显式 CR/LF tokenizer：其可见 CharacterSet 是 `nonBaseCharacters`。
5. `CachedTextBlocks` nominal descriptor、metadata 记录、唯一字段 `blocks` 均已实证；缓存持久化仍未闭合。

### 仍待验证（不得当作结论）

1. `0x100029c5c` 对 `0x100243054` 局部记录的作用，以及真正产生 CR/LF/CRLF/空行候选的函数；应从它的返回 ABI、callers、字符常量交叉引用继续。
2. `0x100975638` 的精确源级签名，才能判断 type=3 String 是整行、trim 后整行、还是子串。
3. `CachedTextBlocks` 的 protocol conformance/witness table 和任何间接 `Encodable/Decodable` 调用；随后把它与 UserDefaults/SQLite/文件 API 的 selector 和参数连通。
4. `v41-txt-chapter-sequences-`、`0x1009bb2e0`、`0x100b751b8` 需做 relocation-applied 的数据 xref/反编译或运行时断点，才能把“无静态直接消费者”升级或推翻。
5. `-indent/-paragraph` 的入参记录上游类型；在无对象 field offset 对齐前，不能映射到 `ReaderSettings.firstLineIndentCharacters` / `paragraphSpacing`。
