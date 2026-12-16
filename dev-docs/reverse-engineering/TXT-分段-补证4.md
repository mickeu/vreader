# TXT 分段补证 4

> 分析时间：2026-12-16。原则：仅记录已由二进制指令、反汇编或已有证据直接支持的事实；未能闭合处明确标为“未证实”。
>
> 本轮进行中；发现将持续追加。

## 一、行 token 化：caller 入参与候选数组

### 结论（已证实）

1. `0x10022b8ac` 只是函数 `0x10022b890` 的栈帧分配指令，不是 BL 目标入口；真正调用为 `0x100243214: bl 0x10022b890`。调用时 `x0=x23`、`x1=x25`：
   ```asm
   0x10024320c  mov x0,x23
   0x100243210  mov x1,x25
   0x100243214  bl  0x10022b890
   ```
   识别函数入口立即保存为 `x21=x0`、`x20=x1`（`0x10022b8b4..b8`）。这是 ABI 事实。

2. `x1=x25` 是一个 Swift 形式的二 word 字符串值，而**不是数组**：在 recognizer 中 `0x10022b8b4: mov x20,x1`；后续以 `x20` 作为该值的第二 word/所有权参与 String 操作。反之，候选数组在函数内部从 `x21` 派生：`0x10022bb20` 附近取数组对象、`0x10022bb28: ldr x8,[x24,#0x10]` 取 count、`0x10022bb44: add x22,x0,#0x28` 取 elements、`0x10022bb68: add x22,x22,x9,lsl#4` 用 16-byte 步长、`0x10022bb90: ldp x28,x27,[x22,#-8]` 取一个二 word 文本元素。

3. caller 内 `x25` 的直接来源是在 `0x10024319c..1b0` 的 helper 返回：当 `x21==0` 时，先以 `x0=x23,x1=x25` 调 `0x1001cfb80`，随后 `0x1002431b4/1b8` 从临时结构取 `q0/q1`，并于 `0x1002431c4..1e4` 保存；至 `0x10024320c..214` 仍以 `x25` 传入。另一分支直接从 `x3` 复制两个 16-byte 值（`0x10024308c..0a8`、`0x100243188..198`）。这些指令只能证明字符串值来自上层参数结构/`0x1001cfb80` 的返回路径，**不能证明 x0 是按换行切出的行数组、也不能证明 x1 是全文字符串或 bookId**。

4. recognizer 的实际消费对象是一个已存在的 16-byte stride 文本候选数组；它本身没有逐字扫描 `\n` 建数组的代码。已覆盖 `0x10022b890..0x10022cdf0`：未发现 `CharacterSet.newlines`、`components(separatedBy:)`、U+000A/U+000D/U+3000 的直接常量构造/比较。故：CRLF 是否合并、空行是否保留为 token、连续普通/全角空格是否 trim，均**未证实**（检索范围即上述 recognizer 全函数和 caller `0x100243054..0x243214`）。

5. 唯一直接可见的空白处理仅发生在特殊 type=3 记录的路径：`0x10022c794..7b4` 取 `[x19,#0x88]` 的值、取 whitespace CharacterSet（调用 `0x100971e40`）、随后 `0x100975638`；一般 append 在 `0x10022c900..92c` 也调用同一类范围/字符串 helper。由于静态名称未全部复原且前后均有回调 `blr [x19,#0x80]`，这不足以称为“按行 trim”，更不足以推断 U+3000 规则。

### 明确排除

`0x100247458` 的 `CharacterSet("\\n。！？!?；;")` 是另一个 helper 的边界搜索字符集；它没有被 `0x10022b890..0x10022cdf0` 直接调用，不能冒充上述候选数组的换行 tokenizer。

## 二、`TextBlock.type`：生产值与全局业务文案消费者

### 结论（已证实到枚举文案）

1. recognizer 的特殊 append 直接写入 `type=3`：
   ```asm
   0x10022c814  mov  w9,#3
   0x10022c818  strb w9,[x8,#0x40]
   ```
   `x8` 为以 0x38 步长计算的当前 TextBlock 元素（`0x10022c800..804`）。

2. 一般 append 选择 7/8/9：
   ```asm
   0x10022c934..940  [ctx+0xa8]!=0 => 候选 9
   0x10022c944..950  [ctx+0xb0]!=0 => 覆盖为 7
   0x10022c954..960  [ctx+0xd0]!=0 => 覆盖为 8
   0x10022cbb8        strb w22,[x8,#0x40]
   ```
   因此优先级（后三个槽都非零时）是 `8 > 7 > 9 > 既有w24`。三个槽业务来源本轮未恢复。

3. 全程序已定位一个枚举值→英文文案的消费者 `0x1000dcf54..0x1000dd0cc`。其先从运行时对象字段读取一个 byte（`0x1000dcf58..6c`），再以 `cmp/csel` 选择 literal，最后同 `"solid"` 比较。对本轮相关值，机器构造的 ASCII 可还原为：
   - `w8==3`：`"paragraph"`，证据 `0x1000dd050..0x1000dd0b0`；
   - `w8==7`：`"constantPlayer"`，证据 `0x1000dcff4..0x1000dd03c`；
   - `w8==8`：`"mist"`，同窗口 `0x1000dd010..048`；
   - `w8==9`：`"image"`，`0x1000dcfc0..0x1000dcff0`。

   这些是该消费者使用的枚举/配置标签。**未证实它读取的 byte 就是 `TextBlock.type`**：当前指令取的是 `[x22 + (0xb8或0xe0)]`，而 TextBlock 固定 append 中 type 位于元素 `+0x40`；尚未恢复两对象之间的数据流。因此不能据该文案把 TextBlock 的 3/7/8/9 业务含义宣布为“正文/播放器/雾/图片”。

## 三、标题块与 title 字段

1. `TextBlock.title` 是 Swift 两 word String，而不是 `String?`：编码器 `0x1001ae99c..9a4` 先经 field-offset vector 得地址，再 `ldp x0,x1,[x8]`，随后以 CodingKey ordinal 2 编码。反射字段序列（`0x100aa5114`）将 ordinal 2 对应 `title`；没有 `encodeIfPresent` 路径。

2. 特殊 type=3 append 的两个 String word 来自 `0x10022c7a0..7cc` 的结果：`0x10022c7b4: bl 0x100975638` 后 `x20=x0,x28=x1`，并在 `0x10022c808: stp x20,x28,[x8,#0x20]` 存入当前元素的两个 word。此路径还在 `0x10022c7c0..7cc` 调一次经 `[ctx+0x80]` 的回调。**未证实 `+0x20` 恰是 title 的物理 offset**（Swift field offset 是运行时 vector），亦未闭合该 helper 输入/输出是否为整行、trim 后行、或 substring；因此“type=3 的 title 是整行还是截断”仍未证实。

3. 特殊记录的 `type=3` 路径在 `0x10022c780: tbz w0,#0,0x10022c850` 的真分支内；`w0` 是此前调用结果。该路径确为 recognizer 产出之一，但“标题块/章节标题”业务名尚未由 UI 或消费者调用链证实。

## 四、`ctx+0x40/+0x44`：状态槽与 `w28` 的精确来源

### 结论（已证实）

1. `ctx` 是 `0x10022b890` 的栈帧，非堆对象：`0x10022b8ac: sub sp,sp,#0x270`，`0x10022b8b0: mov x19,sp`。因而 `[x19,#0x40]` 与 `[x19,#0x44]` 是同一 frame 中相邻的两个 32-bit 槽；它们和 TextBlock 元素的 `+0x40/+0x44` 无关。

2. `ctx+0x40` 已完整闭环至一般记录写出的最后一字节字段：
   ```asm
   0x10022c474  mov  w8,#1
   0x10022c478  str  w8,[x19,#0x40]       ; 置一
   ...
   0x10022c6d8 / 0x10022c6fc  ldr w27,[x19,#0x40]
   0x10022c964  and  w24,w27,#1
   0x10022cbd4  strb w24,[x8,#0x50]
   ```
   清零路径为 `0x10022c654: tbz w20,#0,0x10022c6e0` → `0x10022c6e0: str wzr,[x19,#0x40]`。所以可证实的是：此 slot 的低位被传到一般 TextBlock 的该 byte。该 byte 是不是 `continuesParagraph` 的最终 ABI 物理存储，在已有补证 3 已收窄为**未证实**（因为 Codable 的 runtime field-offset 访问与固定 append 物理字节尚未对齐）。

3. 到达清零比较处的 `w28` 确实来自 `0x100974b40` 返回的第二 word：
   ```asm
   0x10022c608  bl  0x100974b40
   0x10022c60c  mov x23,x0
   0x10022c610  mov x22,x1
   0x10022c63c  bl  0x10023fc50
   0x10022c640  mov x23,x0
   0x10022c644  mov x20,x1
   0x10022c648  mov x28,x22
   0x10022c61c  cmp w28,#1
   ```
   （地址顺序在反汇编线性输出中会被基本块重排；寄存器定义—使用链如上。）它不是 `0x10023fc50` 的返回第二 word。清零的机器谓词即 `(uint32_t)return2_of_0x100974b40 != 1`。

4. `ctx+0x44` 在特殊 append 初始化中没有独立语义：`0x10022c7f4: sturb wzr,[x29,#-0xe0]` 写的是 frame 相对地址 `x29-0xe0`，随后 `0x10022c820: ldur w9,[x29,#0x43]` 读该临时区并写入 TextBlock `+0x44`（`0x10022c82c`）。这**不是** `[x19,#0x44]` 的读写证据。对识别函数 frame 的 `[x19,#0x44]`，本轮覆盖 `0x10022b890..0x10022cdf0` 未找到直接 `ldr/str [x19,#0x44]`；题中“`ldr w9,[x19,0x44]`、`str w8,[x19,0x44]`”若指其它函数/对象，未在这个 recognizer 中证实。

5. 因此状态组只能写成：`ctx+0x40` 是识别流程中可置1、条件清0、并输出低位的 32-bit 临时槽；`ctx+0x44` 的业务含义**未证实**。特别禁止将 `w28==1` 扩展为“行末有/无标点”“连续缩进”“空行”等文本语义。

## 五、缓存、`CachedTextBlocks` 与 `v41-txt-chapter-sequences-`

### 已证实

1. `CachedTextBlocks` 类型名确实存在：mangled 类名 `0x1009baab0`，展示名 `0x1009bad90`。`TextBlock` 本身具有 Codable encode/decode：`0x1001ae860`、`0x1001aeb24`，薄 wrapper 分别为 `0x1001af064..074`、`0x1001af050..060`。

2. 对 `TextBlock` 编码 wrapper 的直接调用关系：
   ```asm
   0x1001af06c  bl 0x1001ae860
   0x1001af058  bl 0x1001aeb24
   ```
   在本轮以完整 `BL imm26` 目标扫描，未发现外部直接 `bl` 到两个 wrapper。Swift Codable witness 间接调用没有完成解析，故不能据此否定落盘，只能结论为：**没有获得 `CachedTextBlocks -> JSONEncoder/PropertyListEncoder/UserDefaults/FileManager` 的直接调用链。**

3. key 构造器 `0x10022f824` 的参数基址是 `x20`，开头 `0x10022f840: mov x19,x20`。两个调用点均传入连续的本地 0x48-byte 记录：
   - `0x100244d1c: add x20,x29,#-0xe0; bl 0x10022f824`；
   - `0x10038ac38: add x20,sp,#0x38; bl 0x10022f824`。

4. `0x10038ac00..034` 给第二个调用点的 0x48-byte记录逐槽赋值，故可精确说明**来源形态**：
   | key 入参偏移 | 在 `0x10038ac00..034` 的来源 | 构造器的消费 |
   |---|---|---|
   | `+0x00` | `str d0,[sp,#0x38]`；此前来自 `[x20]` (`0x10038ab0c`) | `0x10022f880: ldr d0,[x19]` |
   | `+0x08/+0x10` | `stp x8,x11,[sp,#0x40]`；`x8` 是由 `x22` 与 1/2 比较选出的内嵌小 String，`x11` 为 tag | `0x10022f8b4: ldp x0,x1,[x19,#8]` |
   | `+0x18` | `str d1,[sp,#0x50]` | `0x10022f8d0: ldr d0,[x19,#0x18]` |
   | `+0x20/+0x28` | `stur q4,[sp,#0x58]`（`q4=[x20,#0x30]`） | `0x10022f8f4` 消费 +0x20，`0x10022f920..934` 消费 +0x28 |
   | `+0x30/+0x38` | `stp x9,x10,[sp,#0x68]`，二者由 `frinta d2/d3` 后 `fcvtzs` 得到 | `0x10022f948`、`0x10022f994` 格式化并追加 |
   | `+0x40` | `str d2,[sp,#0x78]`，来源 `[x20,#0x20]` | `0x10022f9e0: ldr d0,[x19,#0x40]` |

   其中 `+0x28` 紧跟 key literal `"-indent"`，`+0x40` 紧跟 `"-paragraph"`；机器码分别为 `0x10022f920..940`、`0x10022f9c0..9f0`。数值单位、上层属性名及是否为阅读设置仍**未证实**；不得将 `-paragraph` 等同 `TextBlock.continuesParagraph`。

5. `0x10038ac48..ac9c` 显示 key 建成后立即作为 Swift String 放入栈上 optional/容器，再调未命名 helper；而 `0x100244d20..d30` 也保存 key 两 word 后继续流程。二者均不是可直接识别为 `UserDefaults`、`FileManager`、`JSONEncoder` 或 `PropertyListEncoder` 的已解析 selector/BL 目标。

### 未证实及检索范围

- `CachedTextBlocks` 容器的字段、encode/decode 方法、实际读写 caller、存储介质、跨启动复用：未证实。已检索范围：cstring 中 `CachedTextBlocks`/key/API 名、TextBlock encode/decode wrappers 的直接 BL 引用、`0x10022f824` 两个已知 caller。未解析 Swift protocol witness 间接调用与全部 ObjC bind/selector 表。
- 实际 `UserDefaults` / `FileManager` / `JSONEncoder` 的具体 selector/BL 地址：本轮没有得到能与该 key 或 `CachedTextBlocks` 连通的证据，因此没有可报告的地址；不得编造。

## 六、严格可实现伪代码（仅机器层事实）

```c
// 不对 token 字符串、Rule、字段的源级业务名作虚构命名。
void recognizer_general_append(Frame *ctx, RawTextBlock *out) {
    // 置1存在于规则处理路径：0x10022c474..478
    // 若 uint32(return2_of_0x100974b40) != 1 则清零：c61c..c620,c654,c6e0
    uint32_t state = ctx->slot40;
    out->byte50 = state & 1;             // c6fc,c964,cbd4
}

// type 选择（此处只有赋值优先级是事实）。
uint8_t select_type(Frame *ctx, uint8_t fallback_w24) {
    uint8_t r = ctx->slot_a8 ? 9 : fallback_w24; // c934..c940
    r = ctx->slot_b0 ? 7 : r;                    // c944..c950
    return ctx->slot_d0 ? 8 : r;                 // c954..c960
}
```

## 结案状态 / 下一步

1. 已补强：caller 传参、候选数组在 recognizer 内的真实消费布局、title 的非 Optional String 编码、type 3/7/8/9 的生产优先级、`w28` 到清零条件、key 参数记录在 `0x10038ac00` 的逐槽来源。
2. 仍未证实：真正按 CR/LF 建候选数组的生成者；CRLF/空行/缩进/U+3000 规则；TextBlock type 的业务名；type=3 title 是整行或截断；缓存真实持久化 API/介质。
3. 下一步应从 `0x100243054` 的上层 caller 和 `0x1001cfb80` 的返回类型恢复开始，找出给 `x23` 供给候选数组的生成代码；同时解析 `CachedTextBlocks` 的 Swift nominal descriptor、protocol conformance/witness table，才能闭合间接 Codable 存取。
