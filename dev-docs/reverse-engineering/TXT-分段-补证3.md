# TXT 分段补证 3（排队）

> 分析启动时间：2026-12-16。证据标准：仅记录可由 Mach-O 文件偏移/虚拟地址、反汇编指令及交叉引用直接支持的结论；未闭合处显式标为“未证实”。

## 一、`w28`、清零路径与一次一般 TextBlock append 的状态序列

### 结论

1. **`w28` 不是数组下标，也不是 `ctx+0x40` 的值；到达清零比较 `0x10022c61c` 时，它来自前一调用链保存的 `x22`，而不是紧接着的 `0x10023fc50` 返回。** 证据是：`0x10022c608: bl 0x100974b40` 后 `0x10022c60c: mov x23,x0; 0x10022c610: mov x22,x1`；其后 `0x10022c63c: bl 0x10023fc50`，返回被存为 `x23=x0,x20=x1`（`0x10022c640..644`），再 `0x10022c648: mov x28,x22`。因此此处 `w28` 最终来自前一 `0x100974b40` 的返回第二 word，非 `0x10023fc50` 返回。其源级类型/业务含义**未证实**。
2. **清零的机器条件完整为：前一对返回第二 word的 `w28` 与常数 1 不相等时，清 `ctx+0x40`。** `0x10022c61c: cmp w28,#1`（bytes `9f070071`）→ `0x10022c620: cset w20,eq`（`f4179f1a`）→ 中间调用未覆写保存的 `w20` → `0x10022c654: tbz w20,#0,0x10022c6e0`（`74040036`）→ `0x10022c6e0: str wzr,[x19,#0x40]`（`7f4200b9`）。所以“何时清零”的寄存器条件已证实；`w28==1` 的文本业务语义未证实。
3. **对一般 append，`ctx+0x40` 的读写全序列可还原为：规则匹配路径可置 1；随后按 `w28 != 1` 清 0；最后低位写入新 TextBlock 的 `continuesParagraph` payload。** 它不是“置 1 后跳过 append”：置位后 `0x10022c47c: cmp w22,#3`，`0x10022c480: b.ne 0x10022c6fc`，而 `0x10022c6fc` 直接读取状态并流向后续一般 append；append 在 `0x10022cb84..cbd8`。

### 逐指令数据流

`x19` 为扫描函数 `0x10022b890` 的栈帧基址：`0x10022b8ac: sub sp,sp,#0x270`（`ffc309d1`），`0x10022b8b0: mov x19,sp`（`f3030091`）。所以 `ctx+0x40` 是 frame-local 32-bit 槽，不是 TextBlock 的 `+0x40`。

规则表每项 0x20 bytes：`0x10022c2f0: ldr x8,[x19,#0x50]`，`0x10022c2f4: add x8,x8,x24,lsl#5`，`0x10022c2f8: ldrb w27,[x8]`（kind），`0x10022c300: ldrb w25,[x8,#0x18]`（flagB）。置位块为：

```asm
0x10022c470  mov  x23,#0
0x10022c474  mov  w8,#1                 ; 28 00 80 52
0x10022c478  str  w8,[x19,#0x40]         ; 68 42 00 b9
```

清零后的读与写入为：

```asm
0x10022c6e0  str  wzr,[x19,#0x40]        ; w28 != 1 的路径
0x10022c6fc  ldr  w27,[x19,#0x40]
...
0x10022c964  and  w24,w27,#1
...
0x10022cbd4  strb w24,[x8,#0x50]         ; x8=当前 0x38-byte TextBlock
```

### 严格伪代码

```c
// 仅为寄存器/控制流等价物；w28 的业务命名未证实。
if (((rule.flagB & 1) && rule.kind != 2) ||
    (!(rule.flagB & 1) && x23 >= objc_message_result && rule.kind != 2)) {
    ctx->state40 = 1;                         // 0x10022c470..c478
}

// 路径 0x10022c5f0..c670：w28 = 前一 String/helper 返回的 x1；
// 不能将它命名为“行号”“匹配数”或“是否标题”。
if ((uint32_t)w28 != 1) ctx->state40 = 0;     // 0x10022c61c..c620,c654,c6e0
block->continuesParagraph_payload = ctx->state40 & 1; // c6fc,c964,cbd4
```

`x23 >= objc_message_result` 的比较可证实在 `0x10022c40c: cmp x23,x0`、`0x10022c414: b.ge 0x10022c458`；但 selector 经 GOT 取址（`0x10022c3fc..c408`），本轮未由 Mach-O bind 信息复原，故“matches 数/章节标题/上一候选”的解释均**未证实**。

## 二、行 token 化：能证实的入口、候选来源与未闭合的换行规则

### 结论

1. **`0x10022b8ac` 不是可被 BL 调用的函数入口；它是函数 `0x10022b890` 的栈帧分配指令。** 入参由 ARM64 ABI 在入口保存：`0x10022b8b4: mov x20,x1`、`0x10022b8b8: mov x21,x0`。唯一已定位直接 BL caller 是 `0x100243214: bl 0x10022b890`，其前两条为 `0x10024320c: mov x0,x23`、`0x100243210: mov x1,x25`。故“谁传入 x0/x1”已闭合到该 caller 的寄存器值；`x23/x25` 的源级类型未证实。该函数未以 x2..x8 作为该入口的已证实形参保存；不能虚构 x0..x8 全部参数表。
2. **候选并非在该函数内逐字符扫描换行产生，而是函数一开始已收到一个 16-byte stride 的 Swift 文本值数组。** `0x10022bb28: ldr x8,[x24,#0x10]`（count）→ `0x10022bb44: add x22,x0,#0x28`（elements 起点）→ `0x10022bb50: stp x8,x22,[x19,#0x30]` → `0x10022bb68: add x22,x22,x9,lsl#4`（16-byte stride）→ `0x10022bb90: ldp x28,x27,[x22,#-8]`。此函数消费的是已切分候选，不能把这里宣布为 `components(separatedBy:)` 或 newline scanner。
3. **本轮未在 `0x10022b890..0x10022cdf0` 找到 CR/LF、`CharacterSet.newlines`、`components(separatedBy:)` 或 U+3000 的直接构造/比较指令。** 已证实仅有标题/候选处理使用 `CharacterSet.whitespaces`：`0x10022c79c`/`0x10022c8e8` 调其 getter，随后 `0x100975638`。这不足以推出 CRLF 合并、空行切段、普通正文缩进 trim 或全角空格处理；四项均**未证实**。
4. **该消费循环确有 UTF-16 长度阈值 0x200：** native 值走 `0x10022bbb8: bl UTF16View._nativeGetOffset.for.Index`、`0x10022bbc0: cmp x0,#0x200`；foreign 值走 `0x10022bbf8: bl UTF16View._foreignCount`、`0x10022bbfc: cmp x0,#0x200`。超过阈值进入累计/推进路径（`0x10022bbd8..bbe8`），但该行为是否等于“跳过一整行”未证实，因为候选切分者尚未定位。

### 检索范围

已线性反汇编并审阅 `0x10022b890..0x10022cdf0`；并扫描其唯一直接 caller `0x100243214`。未向该 caller 的上游恢复 `x23/x25` 的构造，亦未找到候选数组的建立点，故不得为 CRLF/空行/缩进/U+3000 编造规则。

## 三、`v41-txt-chapter-sequences-` key：各字段的机器类型线索

### 结论

`0x10022f824` 的参数实际由 `x20` 取得（`0x10022f840: mov x19,x20`），并按下面序列拼接；字段业务名除字符串字面可直接确认的 `indent`/`paragraph` 标签外均**未证实**：

| 输入偏移 | 指令 | 直接可证实的载入形态 | 结论边界 |
|---|---|---|---|
| `+0x00` | `0x10022f880: ldr d0,[x19]` | 8-byte scalar，传给 `0x100975158` 追加 | 不是已证实的书 ID/字号等 |
| `+0x08,+0x10` | `0x10022f8b4: ldp x0,x1,[x19,#8]` | 两 word Swift String 后追加 | 字符串内容/意义未证实 |
| `+0x18` | `0x10022f8d0: ldr d0,[x19,#0x18]` | 8-byte scalar | 未证实 |
| `+0x20` | `0x10022f8f4: ldr d0,[x19,#0x20]` | 8-byte scalar | 未证实 |
| `+0x28` | `0x10022f920..934` 先 append literal `"-indent"`，再 `ldr d0,[x19,#0x28]` | 8-byte scalar | 它是 `-indent` 标签后的值；值的单位/源字段未证实 |
| `+0x30` | `0x10022f948: ldr x8,[x19,#0x30]`，经 `[sp,#8]` 与 `0x100975ddc` 格式化 | word-sized 整数/格式化值 | 未证实 |
| `+0x38` | `0x10022f994: ldr x8,[x19,#0x38]`，同样格式化 | word-sized整数/格式化值 | 未证实 |
| `+0x40` | `0x10022f9c0..9dc` append literal `"-paragraph"`；`0x10022f9e0: ldr d0,[x19,#0x40]` | 8-byte scalar | 仅为 key 标签 `paragraph` 后的参数；**不得等同 TextBlock.continuesParagraph** |

前缀直接由 `0x10022f860..868` 取 `0x1009bbb40`，即 `v41-txt-chapter-sequences-`。两个已定位调用点均将一个本地连续结构地址放进 `x20` 再调用：`0x100244d1c: add x20,x29,#-0xe0; bl 0x10022f824`，及 `0x10038ac38: add x20,sp,#0x38; bl 0x10022f824`。这证明两者传入同形布局的 0x48-byte 参数记录，尚不证明持久化介质。

## 四、缓存/落盘：当前证据与结论边界

1. 二进制确实导入 `NSUserDefaults`、`standardUserDefaults`、`objectForKey:`、`setObject:forKey:`、`removeObjectForKey:` 字符串，也导入 `JSONEncoder`/`JSONDecoder`、`PropertyListEncoder`/`PropertyListDecoder`、`NSFileManager`。这是二进制级“应用包含这些 API”的事实，**不是** `CachedTextBlocks` 或上述 key 调用了它们的证据。
2. 对 `TextBlock` Codable wrapper 的全量直接 `BL imm26` 扫描，既有结论仍成立：未见外部直接 BL 使用 `0x1001af06c/0x1001af058` wrapper；Swift protocol witness 间接调用没有在本轮完整解析。因此 `CachedTextBlocks` 是否落 UserDefaults、文件、plist、SQLite，及其是否跨启动复用，均**未证实**。
3. 对上述 API 名、`CachedTextBlocks`、`v41-txt-chapter-sequences-`、JSON/PropertyList/NSFileManager 的 cstring、符号表及反汇编 BL 扫描已经检索；未获得从 `0x10022f824` 返回 key 到具体存/取 API 的直接链。

## 五、标题→正文边界：`TextBlock.type`、title 及 Optional 布局

### 已证实

1. **`TextBlock.type` 是反射字段序列第 7 个字段，编码/解码 key ordinal 为 6；`chapterStartOffset` 为 ordinal 7；`continuesParagraph` 为 ordinal 8。** `TextBlock` 的 `encode(to:)` 位于 `0x1001ae860`。其中：
   - `0x1001aea50: ldrsw x8,[x25,#0x28]`、`0x1001aea54: ldrb w8,[x24,x8]` 读取 type，`0x1001aea5c: mov w8,#6` 设置 CodingKey，再调用 encode；
   - `0x1001aea94..aa0` 读 `{payload,tag}`，`0x1001aeaa4: mov w8,#7` 后 `encodeIfPresent`；
   - `0x1001aeac8..acc` 读一字节，`0x1001aead0: mov w8,#8` 后编码。
   结合 `__swift5_fieldmd @ 0x100aa5114` 的字段顺序，这直接确认 ordinal 映射。
2. **`continuesParagraph` 不是“+0x50 的一个独立 bool 且 +0x51 无意义”：编码器把它作为两字节 Optional 值读取。** `0x1001aea94: ldrsw x8,[x25,#0x2c]`（runtime offset）→ `0x1001aea98: add x8,x24,x8` → `0x1001aea9c: ldr x0,[x8]`、`0x1001aeaa0: ldrb w1,[x8,#8]`，并以 ordinal 7 调 `encodeIfPresent`；随后 ordinal 8 的单字节是最后一字段 `continuesParagraph`。这说明先前把 `TextBlock.+0x48/+0x50/+0x51` 机械对应为 chapterStartOffset / continuesParagraph 的断言需要收窄：**运行时物理 offset 由 field-offset vector 决定，必须按动态 offset 取值；固定 append 写入的 `+0x50/+0x51` 具体属于哪一 Optional/字节字段，单凭旧片段不能保持为已证实字段名。**
3. **特殊 append 路径明确给 `type` 写常数 3。** `0x10022c818: mov w9,#3`，`0x10022c81c: strb w9,[x8,#0x40]`；一般 append 在 `0x10022cbb8: strb w22,[x8,#0x40]` 写入从候选状态选择出的值。故“特殊记录 type=3”已证实；type=3 的显示业务名（章节标题/封面/TOC/正文）**未证实**。
4. **一般 append 的 type 来源是 7/8/9 或已有 `w24`，不是固定标题类型。** `0x10022c934..c960`：依次检查 `[x19,#0xa8]`、`[x19,#0xb0]`、`[x19,#0xd0]`，非零时用 `csel` 将候选类型更新为 9、7、8；最终 `0x10022c960: csel w22,w9,w8,ne`，再 `0x10022cbb8` 写入。三个状态槽的源业务语义尚未恢复；不能把 7/8/9 标为正文/TOC/封面。
5. **title 的存储与截断规则未证实。** `TextBlock` 编码器在 key ordinal 2 使用从运行时 field-offset 指向的两个 word：`0x1001ae99c: ldrsw x8,[x25,#0x18]` → `0x1001ae9a0: add x8,x24,x8` → `0x1001ae9a4: ldp x0,x1,[x8]`。这只证明 title 是一个两 word Swift String 值并被编码；没有“整行/截断”长度计算或 substring 范围的直接链。

### 修正后的边界结论

已能证明：扫描器产出至少 type 3、7、8、9 等记录，且 type=3 是 `0x10022c780..c84c` 的特殊 append 路径产物；但“type=3 为章节标题、其它每一类型的显示语义”及“标题 title 是整行还是截断”均**未证实**。检索范围包含 `0x10022c710..cbd8` 的两条 append、`0x1001ae860..aeb20` 的 TextBlock 编码、及 field metadata；未完成 type 消费点到 UI/章节目录的调用链。

## 六、`0x100247458` 与两个 caller 的完整可证实职责

### 1. 公共 helper `0x100247458..0x100247820`

**结论：这是“在给定 UTF-16 开始位置与上限窗口内，逐 Unicode scalar 搜索字符集 `\\n。！？!?；;`，返回最后一个命中位置；若无命中则返回窗口端”的边界选择 helper。** 该结论不把它命名为 TXT 行切分/分页；其两 caller 的上层对象类型未恢复。

证据链：

```asm
0x100247478  mov x19,x3                 ; x3 = 搜索上限
0x10024747c  mov x25,x2                 ; x2 = 起始 UTF-16 offset
0x100247480  mov x21,x1; mov x24,x0     ; Swift String 两 word
0x1002474c0..4c8  String/UTF16 count
0x1002474cc  cmp x0,x19; b.le 0x100247808
0x1002474d4..4e8  x2 = min(x2+1, x3-0xa0)
0x1002474ec..4fc  x3 = min(x19+0x78, UTF16Count)
0x10024751c..538  构造 CharacterSet("\\n。！？!?；;")
0x100247674..67c  CharacterSet.contains(UnicodeScalar)
0x100247680..6a4  命中时以累计 UTF-16 offset 更新候选位置
0x100247734  tbz w28,#0,0x1002477b8    ; 无命中
0x1002477c8  ldur x0,[x29,#-0x70]       ; 有命中返回最后保留的位置
0x1002477b8..7cc                     ; 无命中返回窗口/字符串边界
```

循环由 `0x100247588..72c` 覆盖；每 scalar 经 `0x1002475ec..670` 计算 UTF-8/Unicode scalar 与 UTF-16 宽度，故不是字节级 `memchr`。`x2=min(start+1, limit-160)` 与末端 `min(limit+120, stringCount)` 都是直接机器数值；调用者传入的 `x3` 决定整体窗口。

### 2. caller `0x1002262cc` 所在函数（入口 `0x100225fcc`）

该函数为一个**带多个标量输入/对象 callback 的文本区间度量与结果对象构建函数**；可确证其调用 helper 用于在一个计算得到的 UTF-16 区间中寻找边界，并随后把 `[start, boundary]` 交给 `0x100247354` 做子串/区间处理。不能从现有证据命名为 TXT、阅读分页或行分割。

- 函数 prologue：`0x100225fcc`；保存 `x0..x5` 到寄存器/栈（`x20=x0,x26=x1,w2→[x29-0x78],x3→[x29-0xa8],w4→[x29-0x98],x25=x5`），另保存 `x8→x19`；所以它有至少 x0..x5 与 x8 的传入值，未可命名。
- 先取字符串长度：`0x1002260c4..60d4`，`0x1002260d4: bl 0x100974d44`，结果 `x0` 与阈值/比例计算（`0x1002260e4..616c`）。
- 在 caller 自己计算区间后：`0x1002262a4..2bc` 构造 `x3=min(savedEnd, start+savedLength)`；`0x1002262c0..2c8` 设置 `x0/x1=Swift String, x2=x27=start`；`0x1002262cc: bl 0x100247458`。
- 返回的 `x0` 存入 `x25`，立即作为 `x3`：`0x1002262e8..2f8` 调 `0x100247354(string, start=x27, end=x25)`；接着写多个对象运行时 field-offset 槽（`0x100226344..63a0`）。

因此可确认它消费 helper 的“停靠标点/换行边界”来构建区间结果；**未证实**该结果是页面、行、段落、TTS 还是其它业务对象。

### 3. caller `0x10035f9cc` 所在函数（入口 `0x10035faa90`）

`0x10035f9cc` 位于该函数前一个基本块/过程体中；反汇编可恢复的共同职责是**以当前 UTF-16 offset 为起点、上限为 `min(totalCount,start+0x4b0)`（1200），调用同一 helper 后用返回边界取子串/区间并填充一个运行时 field-offset 对象。**

```asm
0x10035f9a8  adds x8,x21,#0x4b0
0x10035f9b4  ldr x9,[x19,#0x138]       ; total UTF-16 count
0x10035f9b8  cmp x9,x8
0x10035f9bc  csel x3,x9,x8,lt          ; x3=min(total,start+1200)
0x10035f9c0  mov x0,#0
0x10035f9c4  mov x1,#-0x2000000000000000 ; empty/constant Swift String
0x10035f9c8  mov x2,x21                ; start
0x10035f9cc  bl 0x100247458
0x10035f9e0..f0  以 (start,returnedBoundary) 调 0x100247354
0x10035fa60..fa74  写入结果对象的三个 field-offset 槽
```

函数上层还包含 UI/对象状态复制与枚举分支（例如 `0x10035f79c..7b8` 检查一个 0..3 值），但未找到可靠 type context/name 将它归属到 TXT reader。故“1200 UTF-16 窗口的字符边界查找与对象构建”是事实；“分页函数/行切分函数/TXT 章节函数”均**未证实**。

