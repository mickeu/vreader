# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 5

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`，arm64；所有地址均为 Mach-O vaddr（`0x100000000 + fileoff`）。本轮复核采用已应用 relocation 的 r2 反汇编、全量 `BL` 索引、原始全局槽字节及 Swift nominal metadata。结论分为“已证实”与“未证实”；未取得调用/数据流闭环的事项不作业务推断。

## 一、分段入口、`0x100029c5c` 与 CR/LF 规则

### 1. `0x100029c5c` 已排除为“产生候选数组”的函数；它是泛型 value witness 的 out-of-line copy/initialize 转发器

**结论（已证实）：** `0x100029c5c` 不返回候选数组，也不解析字符。其 ABI 是 `x0=destination, x1=source, x2/x3=type/metadata 形参`；它先以 `x2/x3` 调 `0x1000260c8` 取得 metadata，再取 value-witness-table 的 `+0x10` 函数指针，以 `x0=source、x1=destination` 经 `blr` 调用。调用返回后仅把 `x0` 设回 destination 并 `ret`。因此在 `0x100243054`，它的作用是把局部值/记录从 `x29-0x108` 复制或初始化到 `x20` 所指位置；它不是字符串 tokenizer，不能由它推出 16-byte CR/LF 候选数组。

**证据：**
```asm
0x100029c68  mov x19,x1                 ; 保存 source
0x100029c6c  mov x20,x0                 ; 保存 destination
0x100029c70  mov x0,x2
0x100029c74  mov x1,x3
0x100029c78  bl  0x1000260c8             ; metadata helper
0x100029c7c  mov x2,x0
0x100029c80  ldur x8,[x0,#-8]
0x100029c84  ldr x8,[x8,#0x10]           ; VWT +0x10
0x100029c88  mov x0,x19
0x100029c8c  mov x1,x20
0x100029c90  blr x8                      ; 间接 value-witness
0x100029c94  mov x0,x19                  ; ABI/副作用返回 destination
0x100029ca0  ret
```

`0x100243054` 的实参亦可直接核对：
```asm
0x1002431f0  adrp x2,0x100b75000
0x1002431f4  add  x2,x2,#0xa50
0x1002431f8  adrp x3,0x100984000
0x1002431fc  add  x3,x3,#0x720
0x100243200  sub  x1,x29,#0x108          ; source 局部区
0x100243204  mov  x0,x20                  ; destination
0x100243208  bl   0x100029c5c
```

**C 风格最小还原：**
```c
void *generic_copy_or_init(void *dst, const void *src, void *typeArg, void *ctxArg) {
    Metadata *m = resolveMetadata(typeArg, ctxArg);
    m[-1].valueWitnesses.copy_or_initialize(src, dst);
    return dst;
}
```
`copy_or_initialize` 的准确 VWT 槽名需以该 metadata 的 witness layout 验证；“经 metadata `+0x10` 间接派发、函数本体无字符扫描”已证实。

### 2. `0x100243054` 的局部记录流闭合到识别器，但记录元素大小与 CR/LF 含义仍未证实

**结论（已证实）：** 当 `x21==0` 时，`0x100243054` 调用 `0x1001cfb80(x23,x25)`，将其返回相关寄存器/局部值布置到 `x29-0x108`、`x29-0x98`、`x29-0x88`，再通过上述 generic copy 进入 `x20`；随即把输入 String 两 word 原样作为 `x0/x1` 调 `0x10022b890`。即：此局部值是 recognizer 的附带上下文，而 recognizer 的直接字符串输入仍是 `x23/x25`。

**证据：**
```asm
0x1002431a8  mov x0,x23
0x1002431ac  mov x1,x25
0x1002431b0  bl  0x1001cfb80
...
0x1002431cc  stp x24,x21,[x29,#-0x98]
0x1002431d8  stur x26,[x29,#-0x88]
0x1002431e4  stp q1,q0,[x19,#0x50]
...
0x100243208  bl  0x100029c5c
0x10024320c  mov x0,x23
0x100243210  mov x1,x25
0x100243214  bl  0x10022b890
```

**未证实：** 上述局部值的静态类型、元素步长是否 16 bytes、以及它是否为“行边界候选”。`0x100029c5c` 只复制，不提供其类型语义。

### 3. 现有直接证据不能闭合 CR、LF、CRLF、空行、全角空格缩进规则

**结论（未证实）：** 本轮没有在该 `0x100243054 → 0x10022b890` 数据流中恢复出 `CharacterSet.newlines`、`U+000A`/`U+000D` 比较、CRLF 合并、或 `U+3000` 比较指令。因而不得声称 TXT 分段规则按 CR/LF、如何处理 CRLF、是否跳过空行、或如何处理普通/全角空格缩进。

**证据与排除依据：**

* 已知辅助函数 `0x1001cfb80` 的可见 CharacterSet 调用为 `Foundation.CharacterSet.nonBaseCharacters`（前轮已定位），而非 `newlines`；故其不能被命名为按行分割器。
* 本轮对 recognizer 的标题路径确实看到 `Foundation.CharacterSet.whitespaces`：
  ```asm
  0x10022c8e8  bl Foundation.CharacterSet.whitespaces...vgZ
  0x10022c8f4  mov x0,x21
  0x10022c8f8  ... ldr x1,[...,#0x938]
  0x10022c900  ldr x2,[x19,#0x20]
  0x10022c904  bl  0x100975638
  ```
  这是章节识别命中后对 String 的 helper 调用，不等同于换行分段规则。
* `full.asm` 中可出现全程序其他函数的 `cmp w*,#0xa/#0xd`，但未恢复其与本条 TXT 识别数据流的调用关系；跨函数搜到常量不能作为本功能证据。

## 二、`0x100975638` 精确签名、type=3 字符串和 `TextBlock.title`

### 1. `0x100975638` 是 Foundation 的可重定位间接 thunk；当前可精确到“接收 String + CharacterSet + 第三参数、返回 Swift String 两 word”，不能命名为 trim/substring

**结论（已证实）：** `0x100975638` 不是应用自定义实现，而是一个三指令 Foundation thunk：从 `0x100b19000+0xc78` 装载绑定目标并 `br x16`。在 `0x10022b890` 的两处调用中，`x0` 为 String 第一 word、`x1` 为 CharacterSet 值/对象槽、`x2=[ctx+0x20]`，返回值被当作 Swift String 的 `x0/x1` 两 word 保存。

**证据：**
```asm
0x100975638  adrp x16,0x100b19000
0x10097563c  ldr  x16,[x16,#0xc78]
0x100975640  br   x16
```
特殊记录路径：
```asm
0x10022c7a4  mov x0,x23
0x10022c7a8  ldr x1,[...,#0x938]
0x10022c7b0  ldr x2,[x19,#0x20]
0x10022c7b4  bl  0x100975638
0x10022c7b8  mov x20,x0
0x10022c7bc  mov x28,x1
0x10022c808  stp x20,x28,[x8,#0x20]
```
另一条路径明确由 `CharacterSet.whitespaces` 供给 `x0` 所指的 CharacterSet 临时值，随后同样把返回 `x0/x1` 保存到 `x20/x25`：
```asm
0x10022c8e8  bl  Foundation.CharacterSet.whitespaces...vgZ
0x10022c900  ldr x2,[x19,#0x20]
0x10022c904  bl  0x100975638
0x10022c908  mov x20,x0
0x10022c90c  mov x25,x1
```

**未证实：** GOT bind target 的原始符号名在样本中没有被恢复，且 `x2=ctx+0x20` 的 source type 未闭合。因此不能把该 API 命名为 `trimmingCharacters(in:)`、`substring(...)`、整行复制或其他具体 Foundation String 方法。即使其接收 `whitespaces`，也不足以在无 bind symbol 的情况下把源级签名写死。

### 2. type=3 记录中的 String 已证实为 helper 返回值；“整行/trim 后整行/子串”三选一均未证实

**结论（已证实范围）：** type=3 临时元素的 `+0x20/+0x28` 确为 `0x100975638` 返回的两 word String，而该元素还写入 type byte `3`。这证明 type=3 的字符串源自该 Foundation helper；不证明它是完整行、去空白整行或子串。

**证据：**
```asm
0x10022c808  stp x20,x28,[x8,#0x20]
0x10022c814  mov w9,#3
0x10022c818  strb w9,[x8,#0x40]
```
随后投影复制函数 `0x10020b064` 以输入步长 `0x38` 取原记录 `+0x20/+0x28/+0x30`，写入输出元素：
```asm
0x10020b0e4  add x25,x25,#0x38
0x10020b0f0  stp x27,x22,[x8,#0x20]
0x10020b0f4  str x28,[x8,#0x30]
```

### 3. 尚不能把临时记录 `+0x20/+0x28` 宣告为最终 `TextBlock.title`

**结论（未证实）：** 名义类型 `TextBlock` 的 field descriptor 确实列出 `title`，但目前没有该类型固定 field offset、构造 initializer 或 Codable CodingKey-2 与 `0x10022c808` 的实指令对齐。因此“type=3 字符串最终写入 `TextBlock.title`”未证实。

**证据：** `meta_all.json` 的 nominal metadata 解析结果为：`TextBlock` descriptor `0x1009d8ecc`、field descriptor `0x100aa5114`，字段顺序为 `id, bookId, title, startOffset, endOffset, index, type, chapterStartOffset, continuesParagraph`。但识别器临时记录在此路径中以 `0x38` 步长、`+0x40` 写 type；二者布局显然不能直接等同。唯一已闭合的是“临时记录标题候选 → `0x10020b064` 输出数组的 `+0x20/+0x28`”。

## 三、`CachedTextBlocks` 持久化、chapter-sequences 与 regex 静态消费者复核

### 1. `CachedTextBlocks` 的类型存在和字段 `blocks` 已证实；其 Codable witness 与任何落盘介质仍未证实

**结论：** `CachedTextBlocks` 是真实 Swift nominal type，metadata record `0x100ac5444`、nominal descriptor `0x1009d97cc`、field descriptor `0x100aa636c`；解析出的唯一字段名是 `blocks`。本轮未找到它的 Encodable/Decodable witness 到 `JSONEncoder`、PropertyList、UserDefaults、SQLite 或文件 API 的可验证调用链，故“CachedTextBlocks 已持久化”未证实。

**证据：**
```text
meta_all.json:
ptr=0x100ac5444, desc=0x1009d97cc, flags=0x80000050,
name=CachedTextBlocks, fields=["blocks"], fielddesc=0x100aa636c
```
原始 descriptor 亦可读到其 nominal descriptor header：
```text
0x1009d97cc  0xfffffff480000050 ...
```
这能证明类型元数据存在，不能证明协议采用或 I/O。

**检索结果（反证边界）：** 对 `CachedTextBlocks` descriptor/metadata/field descriptor 的静态直接地址扫描未恢复到编码器、解码器或介质 API。二进制虽含 `fileManager`、`CFPropertyListCreateWithData` 等全局字符串，但未建立同 `CachedTextBlocks` 的 caller/参数链，不能据此归因。

### 2. `v41-txt-chapter-sequences-` 仍仅是 cstring；链式 fixup 不提供其反向引用

**结论：** `0x1009bbb40` 原始字节确为 `v41-txt-chapter-sequences-\0`；未恢复直接 ADRP/ADD、literal pointer 或 chained-fixup 指针引用至该地址。该 key 是否被 UserDefaults/文件/数据库使用、是否拼接 book id、值格式为何，均未证实。

**证据：**
```text
0x1009bbb40  0x2d7478742d313476 0x2d72657470616863
             "v41-txt-chapter-"
0x1009bbb50  0x65636e6575716573 0x0000000000002d73
             "sequences-\0"
```
Mach-O 包含 `LC_DYLD_CHAINED_FIXUPS`（`dataoff=12255232, datasize=155416`），其 rebase 页仅覆盖 `__DATA_CONST`/`__DATA` 指针页；对解码的链中没有得到指向 `0x1009bbb40` 的 pointer entry。此结果只能排除“该地址作为已解出的 fixup rebase target”，不能排除运行时 String construction、PC-relative 地址计算、或动态派发消费者。

### 3. regex literal `0x1009bb2e0` 与全局槽 `0x100b751b8`：槽的初始内容已推进，但执行消费者仍未证实

**结论：** `0x1009bb2e0` 是题述正则 cstring；`0x100b751b8` 的镜像初始 word 为函数地址 `0x10020a6dc`，而非正则对象本身。`0x10020a6dc` 仅是一个对 `swift_storeEnumTagSinglePayloadGeneric` 的跳板，不是 regex 编译/执行代码。故“`0x100b751b8` 是 regex 槽”这一旧称只能保留为待验证标签，不能表述为已证实；亦未找到该槽或 literal 的静态直接消费者。

**证据：**
```text
0x1009bb2e0: ^[0-9０-９]+(?:年|月|日|个人|名|位|届|点|分钟|秒|元|米|斤|次|遍|天)(?:\p{Han}|[0-9０-９]|$)

0x100b751b8  0x000000010020a6dc  0x0000000000000000
```
`0x10020a6dc`：
```asm
0x10020a6dc  adrp x4,0x10020a000
0x10020a6e0  add  x4,x4,#0x6e8
0x10020a6e4  b    swift_storeEnumTagSinglePayloadGeneric
```
该 word 指向 enum-tag generic helper 的 wrapper。对 `full.asm`、`xrefs*.txt` 的 `0x1009bb2e0/0x100b751b8` 直接地址扫描没有得到 load/store/BL consumer；chained-fixup 解码也没有提供指向该 cstring 的间接 pointer。静态结论应准确表述为：**没有已恢复的直接消费者；动态派发/运行时构造路径未证实。**

## 四、`-indent/-paragraph` 上游类型、type 值与收口状态

### 1. `-indent/-paragraph` 的入参记录并非可直接映射的 `ReaderSettings`；上游已可证实为排版配置对象/临时 record

**结论（已证实）：** `0x10022f824` 把 `x20` 作为记录地址，读取 `+0x28` 和 `+0x40` 的 `Double` 并拼入 key 的 `-indent`、`-paragraph` 段。其两个已定位 caller（`0x100244d20`、`0x10038ac3c`）都从各自的上游对象 `x21/x20` 读取多项 doubles、整数和 String，重新在栈上造出临时 record 后才令 `x20` 指向它。因此 key-builder 的 `+0x28/+0x40` 是**临时配置 record ABI offset**，不是已经对齐的 `ReaderSettings` 实例 field offset。

**证据：** key builder：
```asm
0x10022f920  bl  append(_: String)       ; "-indent" 前缀已构造
0x10022f924  ldr d0,[x19,#0x28]
...
0x10022f9dc  ...                         ; "-paragraph" 前缀
0x10022f9e0  ldr d0,[x19,#0x40]
```
第一 caller 在调用前：
```asm
0x100244c24  ldr d0,[x21]                ; 多个上游布局字段
0x100244c2c  ldr d1,[x21,#0x18]
0x100244cf0  ldr q4,[x21,#0x30]
0x100244cfc  ldr d2,[x21,#0x20]
...
0x100244d00..d18  在 x29-0xe0..-0xa0 建临时 record
0x100244d1c  sub x20,x29,#0xe0
0x100244d20  bl  0x10022f824
```
第二 caller重复同构建模式：
```asm
0x10038abd8  ldr q4,[x20,#0x30]
0x10038ac08  ldr d2,[x20,#0x20]
0x10038ac1c..34  写入 sp+#0x38..#0x78 的临时 record
0x10038ac38  add x20,sp,#0x38
0x10038ac3c  bl  0x10022f824
```

**未证实：** `ReaderSettings` nominal field 列表确含 `paragraphSpacing`、`firstLineIndentCharacters`（descriptor `0x1009d8e38`，field descriptor `0x100aa5304`），但尚未把 `ReaderSettings` 的 runtime layout/访问器与上述 `x21/x20` 上游对象对齐。故不得将 `+0x28 → firstLineIndentCharacters`、`+0x40 → paragraphSpacing` 当作事实。

### 2. type=3/7/8/9 只能报告为生产值与优先级，业务名未证实

**结论：** type=3 由特殊记录路径写入；另一处从 `ctx+0xa8/+0xb0/+0xd0` 状态槽选择 9/7/8，优先级为 `8 > 7 > 9 > 默认 w24`。没有 enum case 字符串、UI 消费或 Codable key 对应证据，故不得把它们命名为 paragraph/chapter/image 等。

**证据：**
```asm
0x10022c814  mov w9,#3
0x10022c818  strb w9,[x8,#0x40]

0x10022c934  ldr w8,[x19,#0xa8]; cmp w8,#0; mov w8,#9; csel w8,w8,w24,ne
0x10022c944  ldr w9,[x19,#0xb0]; cmp w9,#0; mov w9,#7; csel w8,w9,w8,ne
0x10022c954  ldr w9,[x19,#0xd0]; cmp w9,#0; mov w9,#8; csel w22,w9,w8,ne
```

### 3. `ctx+0x44` 特殊记录来源仍未闭合

**结论（未证实）：** 特殊记录 `+0x44` 的写入源是 frame-local `x29-0x9d`，并非 `[x19,#0x44]`；尚未倒推该局部字节/word的生产者，不能赋予段落或章节语义。

**证据：**
```asm
0x10022c81c  sub  x9,x29,#0xe0
0x10022c820  ldur w9,[x9,#0x43]          ; 即 [x29-0x9d]
0x10022c82c  str  w9,[x8,#0x44]
```

### 本轮收口与下一步

1. **已闭合升级：** `0x100029c5c` 的角色从“未知局部记录处理”收口为 metadata/value-witness 间接 copy/initialize；它不生成 CR/LF 候选。`0x100975638` 收口为 Foundation GOT thunk，且 type=3 String 的两 word写入链已实证。
2. **已推翻旧强断言：** `0x100b751b8` 的镜像初始值指向 enum-tag wrapper，而非直接 regex 对象；不能继续把它确定称作 regex 槽。
3. **仍待验证：**
   * 解析 `0x1001cfb80` 返回 record 的精确 Swift type/witness metadata，才可判断其元素布局及是否为分段候选；随后以运行时断点/输入含 CR、LF、CRLF、空行、U+3000 的样本观察数据。
   * 从 dyld bind info/GOT `0x100b19000+0xc78` 还原 `0x100975638` 的实际 Foundation 符号，才可确认 trim、substring 或其他 String API。
   * 解析 `TextBlock` 的 field-offset vector、CodingKeys/witness 和构造调用，才能将临时记录 title candidate 同最终 `TextBlock.title` 对齐。
   * 对 `CachedTextBlocks` metadata/conformance 的 relative pointers 与运行时 witness 调用做专门解析；只接受能连到具体 UserDefaults/SQLite/URL/FileHandle 参数的链作为持久化证据。
   * 对 chapter-sequences/regex 采用运行时 xref 或对所有 PC-relative materialization 做反汇编索引；当前仅能结论“无已恢复直接消费者”。
