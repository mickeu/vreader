# 静页阅读 txt-reader 1.2.10：TXT 正文分段 / `continuesParagraph` 取证报告

> 范围：arm64 主二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`；本文只把已由机器码或元数据直接支持的内容写作事实。`EPUB` 打印 JS 的 `length >= 20` / `terminal` 规则未作为 TXT 证据。

## 结论

1. `continuesParagraph` 属于 Swift 值类型 `TextBlock`，不是 Core Data / SwiftData 实体。`TextBlock` 是章节识别产出的 0x38 字节数组元素；该字段在元素偏移 `+0x50`，为一个字节的 Optional/标记位布局的一部分（紧邻 `+0x51` 的另一字节）。**字段名、所属类型和数组元素写入均已证实；该 Optional 的精确 Swift ABI 表示（nil/Some 的每一位含义）未证实。**
2. 已找到的 `continuesParagraph` 写入点有两条，均在 `TXTChapterRecognizer` 的大扫描函数 `0x10022bb64..0x10022cdf0`：
   - `0x10022c838: strb w9,[x8,#0x50]`，其中 `w9` 是此前 `0x10022c7f4: sturb wzr,[x29,#-0xe0]` 清零后再取回的值，因此此路径明确写 0。
   - `0x10022cbd4: strb w24,[x8,#0x50]`，`w24` 在该路径由 `0x10022c964: and w24,w27,#1` 得到；即值取自前面识别循环保存的布尔结果 `w27`。但从当前可恢复片段不能把 `w27` 的来源唯一归约为“上一行末字符”判定，故完整表达式**未证实**。
3. 二进制中存在一个与 TXT 章节标题排除直接相连的谓词 `0x100240474`：调用者 `0x10022c728` / `0x10022ccc4` 在其返回真时跳过/改走非标题分支。该函数显式使用：长度上限 240（`0x1002404ec cmp x0,#0xf0`）、首字符不得为 `；`（`0x10024054c..574`）、首字符集合（静态表）、最大字符数 45（`0x1002406b4 cmp x0,#0x2d`）、以及正则 `0x1009bb270`。这是**标题/非正文过滤**，不是已证实的 `continuesParagraph` 算法。
4. 字符串 `；;！？!?：:`（`0x1009bb0d0`）和 `\n。！？!?；;`（`0x1009bbc10`）分别有已定位消费者 `0x100240af0`、`0x10024751c`；前者所在函数是标题规则构建/检查周边，后者用于按 CharacterSet 找字符位置。由于这两处调用链尚未连到 `TextBlock.+0x50` 写入，**不能把它们宣布为续段标点集合**。
5. 章节扫描的输入按 Swift `String` / UTF-16 offset 运作；单个扫描片段超过 0x200 UTF-16 code units 时会走跳过/累计偏移路径（`0x10022bbc0/0x10022bbfc`）。能确证有 whitespace trimming、首行匹配、章节正则/标题排除；`\r\n` 是否统一为一个逻辑换行、正文缩进如何规范化、空行是否强制断段，均**未证实**。
6. `TextBlock` 的缓存容器确实存在：`CachedTextBlocks`（类名和 Coding 代码均在二进制）；章节序列另用 `v41-txt-chapter-sequences-` 键。但目前没有把 `CachedTextBlocks` 的持久化读写调用与具体落盘介质（UserDefaults/SQLite/plist/文件）连通，因此“正文块/continuesParagraph 是否跨次打开复用”**未证实**。

## 证据

### 1. 模型定义、类型性质与内存布局

**字段描述符及字段名。**

- `__swift5_fieldmd` 描述符：`0x100aa5114`，头字节为：
  ```text
  24 82 fc ff 00 00 00 00 00 00 0c 00 09 00 00 00
  ```
  其中 `0x000c0000` 是 field descriptor kind，`0x00000009` 是 9 个 field records。
- 相邻 `__swift5_reflstr` 的逐项字节（地址为字符串起点）：
  ```text
  0x100a95085  "bookId\0"
  0x100a9508c  "startOffset\0"
  0x100a95098  "endOffset\0"
  0x100a950a2  "index\0"
  0x100a950a8  "type\0"
  0x100a950b0  "chapterStartOffset\0"
  0x100a950d0  "continuesParagraph\0"
  ```
  描述符的字段序列（题给已核验）为 `id, bookId, title, startOffset, endOffset, index, type, chapterStartOffset, continuesParagraph`。
- `__swift5_types` 的正确起点为 `0x100ac5118`（不是线索中误写的 `0x100aa8868`）。表项 `0x100ac536c` 的相对指针落到 type context descriptor `0x1009d8ecc`；该 descriptor 的 name 相对指针落至 `0x100980b48`，原始 ASCII 为 `TextBlock\0`。同 descriptor 的 field descriptor 相对指针落至 `0x100aa5114`。故类型名可直接确认为 `TextBlock`。
- 同一字段描述符还被 `0x1009d8ea4`（名称 `PageRange`）引用为其嵌套/关联类型描述符的一部分；`TextBlock` 本体是 `0x1009d8ecc`。`0x100aa57cc` 也是 9 字段的 kind `0x000c0002` descriptor，并由 `ReaderPageMode.CodingKeys` 侧的描述符引用；它不是第二个独立的 TXT 实体定义。

**它不是 Core Data/SwiftData 实体。**

- `TextBlock` 的 type context flags 原始值 `0x00010051`（`0x1009d8ecc`），并有由 Swift 编译器生成的 `Codable` 的 `CodingKeys` / encode 代码。
- `0x1001ae860` 直接编码字段：例如 `0x1001ae970` 以 key 1 编码、`0x1001ae9a4` 取实例字段、随后连续调用 `KeyedEncodingContainer.encode`；这是普通 Swift value 的 `Encodable` 实现形态。
- 更强的运行时布局证据：章节识别结果的元素以 `0x38`（56）为步长：`0x10022cb a4: mov w8,#0x38; 0x10022cba8: madd x8,x26,x8,x21`。写入字段的地址均是该元素基址 `x8` 加固定偏移。Core Data/SwiftData 托管对象不会以此处的内联数组 element layout 被直接构造。
- **对应数据库表名：未证实。** 本次可证实的是 in-memory `TextBlock` 值类型与 `CachedTextBlocks` Codable 容器，不能据此虚构 SQLite/SwiftData 表名。

**已观察到的 `TextBlock` 写布局。**

以 `0x10022cba4..0x10022cbd8` 为例（`x8` 是当前 0x38-byte element）：
```asm
0x10022cbac  stp x20, x25,[x8,#0x20]
0x10022cbb4  stp x9, x10,[x8,#0x30]
0x10022cbb8  strb w22,[x8,#0x40]      ; type
0x10022cbc8  stur w10,[x8,#0x41]
0x10022cbcc  str  w9,[x8,#0x44]
0x10022cbd0  str  x27,[x8,#0x48]
0x10022cbd4  strb w24,[x8,#0x50]      ; continuesParagraph 所在字节
0x10022cbd8  strb w23,[x8,#0x51]
```
结合字段顺序，`+0x40` 对应 `type`、`+0x48` 对应 `chapterStartOffset` 的可选值槽、`+0x50` 对应 `continuesParagraph` 槽；这也与 `0x10022f9e0` 从 `+0x40` 写入缓存 key 的 `-paragraph-` 片段相互吻合。

### 2. `continuesParagraph` 的全部已定位赋值点

以下结论限于“直接写入元素 `+0x50` 的指令”。在完整 `.text` 扫描中，TXT 扫描区只发现这两条；若存在通过 memcpy/whole-value copy 的间接赋值，本轮**未证实**。

#### A. 标题/特殊记录构建路径：明确写零

```asm
0x10022c7f4  sturb wzr,[x29,#-0xe0]   ; 临时值 = 0
...
0x10022c834  a9035238  ldurb w9,[x29,#-0xe0]
0x10022c838  09410139  strb w9,[x8,#0x50]
0x10022c83c  1f450139  strb wzr,[x8,#0x51]
```

这是 `0x10022c780..0x10022c84c` 记录 append 路径。结论：该路径的 `continuesParagraph` 字节被写为 0。

#### B. 一般记录构建路径：写入 `w27 & 1`

```asm
0x10022c964  78030012  and w24,w27,#1
0x10022c968  57030012  and w23,w26,#1
...
0x10022cbd4  18410139  strb w24,[x8,#0x50]
0x10022cbd8  17450139  strb w23,[x8,#0x51]
```

故此写入等价于 `block.continuesParagraph = BoolBit(w27)`。`w27` 的上游在此大函数多个基本块中跨寄存器传递；仅凭当前已解片段不能给它贴上“末尾标点”标签，完整来源**未证实**。

### 3. “上一行是否延续”算法：可证实边界与不能下结论之处

**没有找到足以证明的完整判定函数；因此下面不是完整 `continuesParagraph` 伪代码。** 已证实的仅是标题过滤和文本扫描所做的操作。

#### 已证实：标题过滤谓词 `0x100240474`

调用点：
```asm
0x10022c728  bl 0x100240474
...
0x10022ccc4  bl 0x100240474
0x10022ccc8  tbz w0,0,#0x10022cd48
```
后者在返回真时进入 `0x10022cccc` 的 substring / 处理路径；故该 bool 影响章节识别流程。

`0x100240474` 中可直接恢复的条件：

```asm
0x1002404e8  bl 0x100974c00       ; String count
0x1002404ec  cmp x0,#0xf0
0x1002404f0  b.gt 0x10024076c     ; 长度 > 240 走拒绝/返回路径
...
0x10024054c  mov w8,#0x3b         ; ';'
0x100240570  bl Foundation...      ; 对首字符/字符串作比较
0x100240574  tbnz w0,0,#0x100240764
...
0x100240690  ldrb w10,[x9],#1     ; 在静态首字集合中扫描
0x100240698  cmp w10,w28
...
0x1002406a0  cmp x20,#1
0x1002406a4  b.lt 0x1002406c0
0x1002406b4  bl 0x100974c00
0x1002406b8  cmp x0,#0x2d         ; 45
0x1002406bc  b.gt 0x100240764
0x1002406c0  adrp/add -> 0x1009bb270
```
`0x1009bb270` 是章节规则正则；函数还扫描规则表/Unicode scalar。此函数是标题相关过滤，不能替代正文续段判定。

#### 相关字符集：只确认“被使用”，不确认用途为续段

- `0x1009bb0d0` 的 UTF-8 原始内容：`EF BC 9B 3B EF BC 81 EF BC 9F 21 3F EF BC 9A 3A 00`，即 `；;！？!?：:`。消费者地址构造：
  ```asm
  0x100240af0 adrp x8,0x1009bb000
  0x100240af4 add  x8,x8,#0xd0
  ```
  后续 `0x100240b18` 起遍历字符。该函数未被证实写 `TextBlock.+0x50`。
- `0x1009bbc10` 原始内容为 `5C 6E E3 80 82 EF BC 81 EF BC 9F 21 3F EF BC 9B 3B 00`，即字面量 `\n。！？!?；;`。消费者：
  ```asm
  0x10024751c adrp x8,0x1009bb000
  0x100247520 add  x8,x8,#0xc10
  0x100247530..538  Foundation.CharacterSet.charactersIn
  0x100247674..67c  CharacterSet.contains(UnicodeScalar)
  ```
  `0x100247480` 遍历 Unicode scalar，记录落在该 CharacterSet 中的 offset；这是“查找该集合字符位置”的事实。它不是 `continuesParagraph` 的已证明赋值调用链。
- `0x1009bb800` 首字集合由 `0x10022f6e8/0x10022f6ec` 装入并缓存；在 `0x100240474` 的规则中可见首字符扫描（`0x100240690..69c`）。用途是标题候选规则的一部分。

#### 未证实（必须保持空白）

- 是否比较“上一行末尾字符”；
- 用于续段判断的确切终止标点集合；
- 是否有长度阈值（尤其 `>=20`）；
- 是否做成对引号 / 括号未闭合判断；
- 是否对行首缩进、空行、标题再作额外断段/合并。

所以不能给出题目所要求的“上一行延续到下一行的完整算法伪代码”；任何把 EPUB JS 的 20 字符阈值移植到这里的说法均无机器码证据。

### 4. TXT 行切分、归一化与带标志记录的产生

#### 已证实的扫描行为

`0x10022bb64` 是文本遍历的一段：

```asm
0x10022bb74  add x22,x22,#0x10       ; 迭代器/元素推进
0x10022bb90  ldp x28,x27,[x22,#-8]   ; 取 Swift String/substring 值
0x10022bb94  str x9,[x19,#0x110]     ; 保存索引
...
0x10022bbb8  bl UTF16View._nativeGetOffset.for.Index
0x10022bbc0  cmp x0,#0x200
0x10022bbc4  b.le 0x10022bc14
...
0x10022bbf8  bl UTF16View._foreignCount
0x10022bbfc  cmp x0,#0x200
```

即它以 Swift UTF-16 view 统计长度；大于 512 的片段不进入紧随的普通处理块，而是于 `0x10022bbd8..bbe8` 累积 offset 并推进。

普通处理块：
```asm
0x10022bc14  stp x25,x28,[x19,#0x100]  ; 保存当前 index/line
0x10022bc30  ldr x0,[x19,#0xc8]
0x10022bc40  bl 0x100975638            ; 与 CharacterSet/范围有关的 Foundation 操作
0x10022bc48  bl 0x10023f7bc            ; 后续归一化/处理 helper
0x10022bc80  bl getter UTF16View.count
0x10022bc88  str x0,[x19,#0xa0]
```

章节候选行还会走 `hasPrefix`：
```asm
0x10022bcc0..bcdc  构造 UTF-8 常量（“第…”前缀）
0x10022bce4        bl String.hasPrefix
0x10022bd00        tbz w20,0,#0x10022be24
```
并调用 `TXTChapterRecognizer` 规则列表 `0x10022c2f0` 起。

当决定产出记录时，`0x10022cb84..cbd8` 扩容数组、以 0x38 步长写入所有字段，再写 `+0x50/+0x51` 标志。故“一条带 `continuesParagraph` 的记录”是在这个 append 块产生，而不是每一个原始行必然产生。

#### 归一化 / CRLF / 空白 / 缩进

- **whitespace 参与标题行处理：已证实。** `0x10022c79c` / `0x10022c8e8` 调用 `Foundation.CharacterSet.whitespaces.getter`，并紧接 `0x100975638`（Foundation 范围/trim 类操作）。
- **CRLF 如何切分：未证实。** 已看到行/片段迭代器的产物，但未完成其创建者至换行 tokenizer 的反向调用链；不能据 `\n` 字符串推断 `\r\n` 规则。
- **一般正文的前导/尾随空白、缩进是否保留：未证实。** 标题支路使用 whitespace 不等于正文支路会 trim。
- **空行是否产生 block 或中断续段：未证实。**
- **标题排除：已证实为章节识别过滤参与者，不足以证明“标题从正文 block 绝不产生”。** `0x100240474` 的返回直接控制 `0x10022c728`、`0x10022ccc4` 的分支；但整个策略（所有 title type 是否全部排除合并）尚未跑通。

### 5. 缓存、读取与落盘

#### 已证实

1. `CachedTextBlocks` 是真实类型而非仅字符串：
   - 类 mangled 名在 `0x1009baab0`：`_TtC10txt_readerP33_516B8C0FD793CB8F18924AD1F8AFEC2516CachedTextBlocks`；
   - 类型展示名 `txt_reader.CachedTextBlocks` 在 `0x1009bad90`；
   - 类初始化/析构代码在 `0x10021ae38` / `0x10021ae64`；
   - `0x1001ae860` 是 `TextBlock` 的 `Encodable` 路径，`0x1001af06c` 调它。
2. TXT 章节序列 cache key 生成函数为 `0x10022f824`：
   ```asm
   0x10022f860..868  -> 0x1009bbb40, "v41-txt-chapter-sequences-"
   0x10022f880        ldr d0,[x19]       ; key 追加输入字段
   0x10022f8b4        ldp x0,x1,[x19,#8]
   0x10022f8d0        ldr d0,[x19,#0x18]
   0x10022f8f4        ldr d0,[x19,#0x20]
   0x10022f920..934  append "-indent" + [x19,#0x28]
   0x10022f948..9bc  append [x19,#0x30] / [x19,#0x38]
   0x10022f9c0..9f0  append "-paragraph" + [x19,#0x40]
   ```
   调用点至少有 `0x100244d20` 与 `0x10038ac3c`。

#### 未证实

- `CachedTextBlocks` 保存介质究竟是 UserDefaults、SQLite、plist 还是应用沙盒文件；
- `TextBlock` / `continuesParagraph` 是否由这个缓存容器跨启动复用；
- cache key 中 `-paragraph` 的具体参数语义（不能仅按词面等同于 `continuesParagraph`）；
- `v41-txt-chapter-sequences-*` 是否存正文块（已知函数名与 key 显示它是 chapter sequences，不能扩大解释）。

## 可实现伪代码（仅表达已证实的数据流，不伪造未解条件）

```c
// TextBlock：字段顺序来自 0x100aa5114；offset 来自 0x10022cba4..cbd8。
struct TextBlock_observed {
    /* +0x00..+0x3f: id, bookId, title, startOffset, endOffset, index 等；未完整复原 */
    uint8_t type;                 // +0x40 (0x10022cbb8)
    /* +0x41..+0x4f: 其它/Optional payload */
    uint8_t continuesParagraph;   // +0x50 (0x10022cbd4 or 0x10022c838)
    uint8_t adjacentFlag;          // +0x51；字段名未由本报告确认
};

void append_special_record(/*...*/) {
    uint8_t tmp = 0;                                      // 0x10022c7f4
    TextBlock_observed *b = append_stride_0x38();         // 0x10022c7e4..c808
    /* 写标题、offset、type 等 */
    b->continuesParagraph = tmp;                          // 0x10022c834..c838
}

void append_general_record(/*..., bool bit_w27, bool bit_w26*/) {
    TextBlock_observed *b = append_stride_0x38();         // 0x10022cb84..cba8
    /* 写 title/offset/type 等，type = w22 at +0x40 */
    b->continuesParagraph = bit_w27 & 1;                  // 0x10022c964, 0x10022cbd4
    b->adjacentFlag = bit_w26 & 1;                        // 0x10022c968, 0x10022cbd8
}

// 不能写成 if (lastChar not in terminalSet) ...：机器码证据尚未闭环。
```

## 未证实清单与下一步

1. **最高优先级：回溯 `w27` 的定义。** 从 `0x10022c964` 逆向 CFG，完整覆盖 `0x10022bb64..0x10022cdf0` 及其被调 helper，找最后一个给 `w27/x27` 赋值的布尔分支；同时把该值与 `+0x50` 写入建立 SSA 链。必须确认是否跨 basic block 被调用约定覆盖。
2. 对 `0x100247480` 和 `0x100240a60` 做 callers / 参数追踪：确认 `\n。！？!?；;`、`；;！？!?：:` 是标题辅助还是正文续段集合。
3. 从 `CachedTextBlocks` 的 `encode/decode` 调用者继续追到 `UserDefaults` / `JSONEncoder` / `FileManager` / SQLite API，才可回答复用与存储表问题。
4. 找逐行 token 创建处（`0x10022bb64` 的入参初始化和 iterator creator），验证 CRLF、空行、缩进处理；不得从字符串表外推。
5. 若需最终可实现算法，应在完成 1–4 后补充输入样本动态断点/日志验证；当前二进制静态证据不足以给出“上一行续到下一行”的确切条件。
