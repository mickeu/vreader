# TXT 分段补证：`w27` / `w26`、字符集、缓存与行迭代

> 样本：`txt-reader` arm64；地址均为 vaddr。结论只采纳直接机器码数据流；未能闭合者明确标为“未证实”。

## 结论

1. **`w27 → TextBlock.+0x50` 已闭合到状态字段 `[x19,#0x40]`，而非某个 `bl` 的 Bool 返回。** 一般 append 路径的值是 `([x19,#0x40] & 1)`：`0x10022c6d8` / `0x10022c6fc` 读该字段到 `w27`，`0x10022c964` 取低位到 `w24`，`0x10022cbd4` 写 `+0x50`。本轮在 `0x10022bb64..0x10022cdf0` 覆盖范围内，未见这条 SSA 链中由 `0x10023f7bc`、`0x10023fc50` 或其他 `bl` 直接返回并赋给 `w27` 的指令。
2. **`w26 → TextBlock.+0x51` 已闭合为路径常量，不是同一状态字段。** 到达 `0x10022c710` 的两个前驱均执行 `0x10022c708: mov w26,0` 或 `0x10022c6cc: mov w26,0`；随后 `0x10022c968: and w23,w26,#1`、`0x10022cbd8: strb w23,[x8,#0x51]`，故该一般 append 路径实际写 `+0x51 = 0`。字段名未证实。
3. **状态 `[x19,#0x40]` 的布尔语义仍未证实。** 已知它在一条分支被清零：`0x10022c6e0: str wzr,[x19,#0x40]`；另两条读取路径将其用于 `continuesParagraph`。本函数片段中没有发现对该偏移的非零写入；其初始化/置一在本函数前序或被调函数之外，故不能宣布为“上一行未以标点结尾”或任何特定判断。
4. `0x100247480` 的实际入口是 `0x100247458`（其 prologue 从 `0x100247458` 开始，`0x100247480` 是内部指令）。它构造 `CharacterSet("\\n。！？!?；;")` 并按 Unicode scalar 扫描，**但调用者在 TXT 章节扫描函数之外**（已定位 `0x1002262cc`、`0x10035f9cc`）；没有到 `TextBlock.+0x50` 的调用链，不能认定为正文续段、标题或 TTS。
5. `0x100240a60` 是被尾跳转进入的例程：`0x100240e94: b 0x100240a60`；其内部 `0x100240af0/af4` 取 `"；;！？!?：:"`。其直接 caller 仅证实为 `0x100240e80..e94` 的 `swift_once` 初始化后尾跳转；未连回 `TXTChapterRecognizer`，用途未证实。
6. `TextBlock` 的 Codable encode/decode 已证实（`0x1001ae860`、`0x1001aeb24`），但仅有 wrapper `0x1001af06c -> 0x1001ae860` 与 `0x1001af050 -> 0x1001aeb24` 的内部引用；未找到外部 `bl` 到 wrapper。因此**未证实** `CachedTextBlocks` 是否被实际持久化、是否跨次打开复用、以及落盘介质。

## 证据与数据流

### 1. `w27` 的完整可证实链

一般记录 append 前的合流块：

```asm
0x10022c6cc  1a008052  mov  w26, 0
0x10022c6d0  39008052  mov  w25, 1
0x10022c6d4  688640f9  ldr  x8, [x19,#0x108]
0x10022c6d8  7b4240b9  ldr  w27,[x19,#0x40]
0x10022c6dc  0d000014  b    0x10022c710
...
0x10022c6e0  7f4200b9  str  wzr,[x19,#0x40]
...
0x10022c6fc  7b4240b9  ldr  w27,[x19,#0x40]
0x10022c700  80291d94  bl   swift_bridgeObjectRelease
0x10022c704  19008052  mov  w25,0
0x10022c708  1a008052  mov  w26,0
0x10022c70c  688640f9  ldr  x8,[x19,#0x108]
...
0x10022c964  78030012  and  w24,w27,#1
...
0x10022cbd4  18410139  strb w24,[x8,#0x50]
```

因此仅可实现为：

```c
uint32_t state40 = *(uint32_t *)(ctx + 0x40);       // 0x10022c6d8 / 0x10022c6fc
block->continuesParagraph_byte = state40 & 1;       // 0x10022c964 / 0x10022cbd4
```

`0x10022c6e0` 在 `0x10022c654: tbz w20,0,0x10022c6e0` 的分支上清零该状态；此处 `w20` 来自 `0x10022c620: cset w20,eq`，比较对象为 `0x10022c61c: cmp w28,1`。但 `w28` 是 `0x10022c640..644`（`0x10023fc50` 返回的 x0/x1）之后保存的 `x22`，并非 `w27` 的赋值结果；不足以赋予 state40 文本语义。

特别排除：`0x10022bc48: bl 0x10023f7bc` 后是 `0x10022bc4c: mov x20,x0; 0x10022bc50: mov x26,x1`，没有 `mov/cset/and w27,w0`；`0x10022c63c` / `0x10022c6b0` 调 `0x10023fc50` 后也只把返回值保存至 `x23/x20` 或 `x23/x27` 作为 Swift String 两字，不构成 Bool 直传至 `+0x50`。

### 2. `w26` 至 `+0x51`

```asm
0x10022c6cc  mov w26,0              ; 前驱 A
...
0x10022c708  mov w26,0              ; 前驱 B
...
0x10022c968  and w23,w26,#1
0x10022cbd8  strb w23,[x8,#0x51]
```

所以该块可确定 `block[0x51]=0`。`+0x51` 对应哪个反射字段，未证实；不能命名为继续段、标题或任何业务字段。

### 3. 行迭代的实证边界

`0x10022bb64` 不是函数入口，而是数组元素循环体。上游：

```asm
0x10022bb28  ldr x8,[x24,#0x10]      ; 元素数
0x10022bb38  cbz x8,0x10022cdf8
0x10022bb44  add x22,x0,#0x28        ; 元素区起点
0x10022bb50  stp x8,x22,[x19,#0x30]
0x10022bb54  mov w26,7
0x10022bb60  str x0,[x19,#0x118]     ; 数组对象
0x10022bb68  add x22,x22,x9,lsl #4   ; 16-byte 步长
0x10022bb90  ldp x28,x27,[x22,#-8]   ; 当前元素的两个 word
```

每个元素随后作为 Swift String/SubString 值交给 UTF-16 操作：`0x10022bbb0..bbbc` 调 `UTF16View._nativeGetOffset.for.Index`，`0x10022bbc0: cmp x0,#0x200`；foreign 表示则 `0x10022bbf0..bbf8` 调 `UTF16View._foreignCount`。这只证明“上游已提供 16-byte 文本片段数组”以及大于 512 UTF-16 units 的跳过/累计支路；**未证实** 上游按何字符切片、CRLF 是否统一、空行和缩进如何处理。

### 4. 两个标点字符集函数及 caller

`0x100247458..824`：

```asm
0x100247480  mov  x21,x1             ; String 第二 word
0x100247484  mov  x24,x0             ; String 第一 word
0x1002474c0  mov  x0,x24
0x1002474c4  mov  x1,x21
0x1002474c8  bl   UTF16View.count
0x10024751c  adrp x8,0x1009bb000
0x100247520  add  x8,x8,#0xc10       ; bytes: 5c 6e e3 80 82 ef bc 81 ef bc 9f 21 3f ef bc 9b 3b 00
0x100247530..538  bl CharacterSet.charactersIn
0x100247678  bl CharacterSet.contains(UnicodeScalar)
```

直接调用点（call target 为函数入口 `0x100247458`）：

```asm
0x1002262c0..2c8  mov x0,x20; mov x1,x24; mov x2,x27
0x1002262cc        bl  0x100247458
0x10035f9c0..9c8  mov x0,0; mov x1,-0x2000000000000000; mov x2,x21
0x10035f9cc        bl  0x100247458
```

调用约定可证为前三参数是 Swift String（x0/x1）和整数/offset（x2）；`x3` 亦在入口 `0x100247478: mov x19,x3` 保存。调用者都不在 `0x10022bb64..0x10022cdf0`，而且函数体没有 `strb [*,#0x50]`。业务用途未证实。

`0x100240a60`：

```asm
0x100240af0  adrp x8,0x1009bb000
0x100240af4  add  x8,x8,#0xd0         ; "；;！？!?：:"
```

可找到的入口关系是：

```asm
0x100240e80..e90  构造 swift_once 参数
0x100240e90        bl swift_once
0x100240e94        b 0x100240a60
```

这证明 `0x100240e94` 尾调用它，不证明其服务标题、TTS、选区或续段；检索全量线性反汇编中 `0x100240a60` 的直接文本命中仅上述入口/自身，故其外部调用路径未证实。

### 5. 缓存 / Codable / key

`TextBlock` Codable 的机器码事实：

```asm
0x1001ae860  ; encode implementation
0x1001ae900  bl Encoder.container(keyedBy:)
0x1001ae950  bl KeyedEncodingContainer.encode(_:forKey:)
0x1001aeabc  bl KeyedEncodingContainer.encodeIfPresent(_:forKey:)
0x1001aeb24  ; decode implementation
0x1001aec5c  bl Decoder.container(keyedBy:)
0x1001aecb8  bl KeyedDecodingContainer.decode(_:forKey:)
0x1001aef14  bl KeyedDecodingContainer.decodeIfPresent(_:forKey:)
0x1001af06c  bl 0x1001ae860            ; encode wrapper
0x1001af058  bl 0x1001aeb24            ; decode wrapper
```

对二进制所有 `BL imm26` 扫描结果：`0x1001ae860` 仅被 `0x1001af06c` 调用；`0x1001aeb24` 仅被 `0x1001af058` 调用；未发现外部 `bl` 到这两个 wrapper。故**未证实**此 Codable 实现被某落盘 API 使用。

章节 key 构造函数仍为 `0x10022f824`，调用点是：

```asm
0x100244d20  bl 0x10022f824
0x10038ac3c  bl 0x10022f824
```

函数内可直接证实的拼接片段：

```asm
0x10022f860..868  取 "v41-txt-chapter-sequences-" (0x1009bbb40)
0x10022f880        ldr d0,[x19]        ; 追加输入的首段（具体字段未证实）
0x10022f8b4        ldp x0,x1,[x19,#8]  ; 追加第二段 String 值
0x10022f8d0        ldr d0,[x19,#0x18]
0x10022f8f4        ldr d0,[x19,#0x20]
0x10022f920..934  "-indent" + [x19,#0x28]
0x10022f948..9bc  [x19,#0x30] / [x19,#0x38]
0x10022f9c0..9f0  "-paragraph" + [x19,#0x40]
```

各输入字段的类型/业务含义，以及 `-paragraph` 是否等同 `continuesParagraph`，均未证实；因为函数参数/结构体类型尚未恢复，不能按字符串词面推断。

## 可实现伪代码（严格限于证实数据流）

```c
// ctx 是大扫描函数的栈/上下文对象；state40 的业务意义未证实。
void append_general_observed(Ctx *ctx, TextBlockRaw *b) {
    uint32_t state40 = *(uint32_t *)((uint8_t *)ctx + 0x40);
    b->byte_0x50 = state40 & 1;  // 0x10022c964, 0x10022cbd4
    b->byte_0x51 = 0;            // 0x10022c6cc or 0x10022c708, 0x10022c968, 0x10022cbd8
}
```

## 未证实项与检索范围

1. `ctx+0x40` 的**置一/初始赋值**及其业务谓词：已覆盖 `0x10022bb64..0x10022cdf0` 的线性反汇编和其中 `w27` 全部出现点；此范围只找到 `str wzr,[x19,#0x40]`，未找到非零写。需向大函数前序、调用者及可能共享 context 的 helper 扩展。
2. “一行是否并入上一段”的完整条件（长度、末尾标点、引号、空行、缩进）：未证实，因为驱动 `+0x50` 的 state40 定义未闭合。
3. `+0x51` 字段名/Swift Optional ABI 精确语义：未证实；本报告只证明该路径写零。
4. `0x100247458`、`0x100240a60` 的业务归属：caller 参数已给，但未恢复各 caller 所属类型/上层入口；禁止把它们冠为标题、TTS 或正文续段。
5. `CachedTextBlocks` 的真实写入 API、介质和跨启动复用：未证实；检索覆盖 TextBlock Codable wrapper 的全部直接 BL 引用，未找到外部实际调用。需反向恢复 witness-table 间接调用或查运行时动态 dispatch。
