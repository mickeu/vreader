# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 6

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；地址均为 Mach-O vaddr（`0x100000000 + fileoff`）。本轮已先复核补证 1–5，重点重新解析识别器 `0x10022b890`、Foundation stub/GOT、缓存 nominal metadata 及静态地址引用。结论严格区分“已证实”与“未证实”。

## 一、行分割、CR/LF、空行与缩进：闭合到真实产生者

### 1. 已证实：`0x10022b890` 先以 LF（U+000A）为唯一显式分隔符生成候选行数组；真实分割 helper 是 `0x1000126a4`

**结论：** 此 TXT 识别入口并非由 `0x100243054` 内的 value-witness copy 产生行数组。`0x10022b890` 在调用 `0x1000126a4` 前，构造 Swift small String `"\n"`，并把输入 String 放在 `x4/x5`；返回对象在 `+0x10` 的 count 被读入 `x23`，随后每个元素按 0x20 bytes 读取为 Substring，转成 String 后进入章节/段落识别。因此，**已证实该调用链按 LF 分段并遍历每段**。

**证据（调用点）：**
```asm
0x10022b974  mov  w8,#0xa
0x10022b978  mov  x9,-0x1f00000000000000
0x10022b97c  stp  x8,x9,[x29,#-0xa0]     ; Swift small String "\n"
0x10022b980  sub  x8,x29,#0xa0
0x10022b984  str  x8,[x19,#0x130]
...
0x10022b990  adrp x2,0x100028000
0x10022b994  add  x2,x2,#0x410           ; 泛型/closure metadata
0x10022b998  add  x3,x19,#0x120          ; 输出/上下文
0x10022b99c  mov  x0,#0x7fffffffffffffff
0x10022b9a0  mov  w1,#0
0x10022b9a4  mov  x4,x21                 ; 输入 String word 0
0x10022b9a8  mov  x5,x20                 ; 输入 String word 1
0x10022b9b0  bl   0x1000126a4
0x10022b9b4  ldr  x23,[x0,#0x10]         ; 返回 Array count
```

**证据（分割结果被逐项消费）：**
```asm
0x10022b9dc  bl   0x10042d84c             ; 数组容量/规范化，不是分割器
0x10022b9e4  add  x28,x21,#0x38
0x10022b9e8  ldr  x8,[x21,#0x10]
...
0x10022b9f4  ldp  x20,x24,[x28,#-0x18]
0x10022b9f8  ldp  x25,x27,[x28,#-8]       ; 一个 0x20-byte Substring 元素
0x10022ba04  mov  x0,x20
0x10022ba08  mov  x1,x24
0x10022ba0c  mov  x2,x25
0x10022ba10  mov  x3,x27
0x10022ba14  bl   _fromSubstring...        ; Substring -> String
```

**证据（`0x1000126a4` 是泛型 sequence/string 分割实现而非 `0x100243054`）：**
```asm
0x1000126c4  stur x2,[x29,#-0x48]         ; 保存 closure/function 参数
0x1000126d0  mov  x22,x5                   ; 输入 String word 1
0x1000126d4  mov  x24,x4                   ; 输入 String word 0
...
0x100012750  mov  x2,x22
0x100012754  bl   0x100974dc8              ; 取得下一个边界/索引
0x100012760  add  x0,sp,#0x40
0x100012768  ldur x8,[x29,#-0x48]
0x10001276c  blr  x8                       ; 对候选调用闭包
...
0x100012834  add  x8,x9,x26,lsl #5
0x100012838  stp  x23,x10,[x8,#0x20]
0x100012840  stp  x11,x10,[x8,#0x30]       ; 以 0x20-byte 元素追加结果
```
这与 `0x100243054` 的 value-witness copy 完全不同；后者不能再被视为候选数组生成者。

### 2. CR、CRLF 与空行的精确规则：部分闭合，不能越界宣称

**已证实：** 分隔符 literal 是单字符 LF；本段代码未调用 `Foundation.CharacterSet.newlines`（该 stub 在 `0x100971ef8`，而 `0x10022b890` 的上述分割调用不是经此 stub）。所以“这里用 Foundation `.newlines` 集合”是错误说法。

**未证实：** 单凭 `"\n"` 不能证明 CRLF 的 CR 必然保留或必然移除：`0x1000126a4` 处理的是泛型分割闭包，且没有在已还原指令中得到“`\r` 是否随 substring 保留”的直接字节比较/测试结果。需要用 `"A\r\nB"` 动态观测分段元素或执行 `0x10022b890` 才能闭合。

**未证实：** 是否保留空行亦未闭合。`0x1000126a4` 参数 `x0=Int.max, w1=0` 已记录，但未从 Swift generic ABI 及执行结果严谨还原其 `omittingEmptySubsequences` 语义；不得将 `w1=0` 直接翻译成“保留”或“丢弃”空项。

### 3. 已证实：标题候选会以 `trimmingCharacters(in: .whitespaces)` 去首尾空白；这不是全局“行分割规则”

`0x10022b890` 构造 `CharacterSet.whitespaces`，随后将待识别 String 和该集合传入 `0x100975638`。本轮已解析该 thunk 的准确符号（见第二节），故这里可准确命名为 `String.trimmingCharacters(in:)`。

```asm
0x10022c794  ldr  x23,[x19,#0x88]
0x10022c79c  bl   Foundation.CharacterSet.whitespaces...vgZ
0x10022c7a4  mov  x0,x23                  ; String
0x10022c7a8  ... ldr x1,[...,#0x938]      ; CharacterSet 临时值
0x10022c7b0  ldr  x2,[x19,#0x20]          ; 隐式 ABI 上下文
0x10022c7b4  bl   0x100975638              ; trimmingCharacters(in:)
```

**中文解释：** 这证明特殊 title/type=3 分支的字符串经过 `.whitespaces` 修剪后才入临时记录；不证明普通文本行、空白行或行边界都按同一规则处理。

### 4. 已证实：本函数中出现两个额外字符集合，分别用于 BOM 与逗号/全角逗号，不是 U+3000 缩进

**BOM 集合：**
```asm
0x10022bad8  bl   Foundation.CharacterSet.whitespaces...vgZ
0x10022bae0  mov  w0,#0xbbef
0x10022bae4  movk w0,#0xbf,lsl #16
0x10022bae8  mov  x1,-0x5d00000000000000
0x10022baec  bl   Foundation.CharacterSet.charactersIn...cfC
0x10022bafc  bl   Foundation.CharacterSet.union...CF
```
`w0` 拼成 UTF-8 bytes `EF BB BF`，即 U+FEFF（BOM）；与 `.whitespaces` union。该集合后被作为 `x26` 传给两个 `blr x22`（`0x10022bb14`、`0x10022bb24`）的初始化/使用路径。可证实对象包含 BOM 和 whitespace；**未证实**它对每一行执行何种具体操作（trim、split predicate 或其他）。

**逗号集合：**
```asm
0x10022c4a0  mov  w0,#0xef2c
0x10022c4a4  movk w0,#0x8cbc,lsl #16
0x10022c4a8  mov  x1,-0x5c00000000000000
0x10022c4ac  bl   Foundation.CharacterSet.charactersIn...cfC
```
small String payload bytes 是 `2C EF BC 8C`，即 `","` 和 U+FF0C `"，"`。这处随后也调用 `0x100975638`，用于 type=3 分支中对某一输入进行 `.trimmingCharacters(in:)`；它不含 U+3000。

**U+3000：未证实。** 本轮已闭合的 TXT 入口无 `mov`/`cmp` 构造 U+3000（UTF-8 `E3 80 80`）的证据，故“全角空格缩进规则”仍不得声明。

## 二、`0x100975638`、type=3/7/8/9 与 `ctx+0x44`

### 1. 已证实：`0x100975638` 精确绑定 `Foundation.String.trimmingCharacters(in:)`

前轮将其限定为 Foundation GOT thunk；本轮由 stub 地址表与实际三指令桩闭合到精确符号：

```text
stubmap.json:
0x10097563c -> _$sSy10FoundationE18trimmingCharacters2inSSAA12CharacterSetV_tF
```

```asm
0x100975638  adrp x16,0x100b19000
0x10097563c  ldr  x16,[x16,#0xc78]
0x100975640  br   x16
```

注意：Swift import stub 的起始地址按 12-byte 对齐是 `0x100975638`，符号映射记录的 load 指令地址是 `0x10097563c`；二者是同一个 thunk，不能误作两个 API。

**ABI/数据流证据：** 在 `0x10022c7a4..c7b4`，`x0` 是 String 第 1 word、`x1` 是 `CharacterSet.whitespaces` 返回的值、`x2` 是 Swift ABI 所需隐式参数；返回 `x0/x1` 被保存为 Swift String：
```asm
0x10022c7b4  bl   0x100975638
0x10022c7b8  mov  x20,x0
0x10022c7bc  mov  x28,x1
0x10022c808  stp  x20,x28,[x8,#0x20]
```

故此前“整行/trim/子串三选一未证实”现可升级：**该写入 type=3 临时记录的 String 是 `trimmingCharacters(in:)` 返回值。**

### 2. type=3：已证实为“特殊识别分支产生的、已 trim 的临时记录”；业务名仍未证实

```asm
0x10022c764  mov  x22,x20
0x10022c768  cmp  x23,#1
0x10022c774  mov  x0,x26
0x10022c778  mov  x1,x21
0x10022c77c  bl   0x1002409d4            ; 条件判定
0x10022c780  tbz  w0,#0,0x10022c850      ; 未命中则不产生 type=3
...
0x10022c808  stp  x20,x28,[x8,#0x20]     ; trim 后 String
0x10022c814  mov  w9,#3
0x10022c818  strb w9,[x8,#0x40]
```

**中文解释：** type=3 的生产至少要求 `x23 >= 1` 和 `0x1002409d4` 返回 bit0=1；其文本字段是 whitespace-trim 的结果。没有 enum case 字符串、最终 UI 消费或 `TextBlock.type` Codable 映射，**业务标签（章节/标题/段落等）未证实**。

### 3. type=7/8/9：只闭合为状态优先级/生产值，不命名业务

```asm
0x10022c934  ldr w8,[x19,#0xa8]
0x10022c938  cmp w8,#0
0x10022c93c  mov w8,#9
0x10022c940  csel w8,w8,w24,ne
0x10022c944  ldr w9,[x19,#0xb0]
0x10022c948  cmp w9,#0
0x10022c94c  mov w9,#7
0x10022c950  csel w8,w9,w8,ne
0x10022c954  ldr w9,[x19,#0xd0]
0x10022c958  cmp w9,#0
0x10022c95c  mov w22,#8
0x10022c960  csel w22,w22,w8,ne
```

**已证实：** `+0xd0 != 0` 时最终选 8；否则 `+0xb0 != 0` 选 7；否则 `+0xa8 != 0` 选 9；否则保留 `w24`。这是优先级 `8 > 7 > 9 > default`。

**未证实：** 7/8/9 的业务名。

### 4. `ctx+0x44` 仍未闭合；已纠正其直接来源描述

特殊记录字段 `+0x44` 不是从 `[x19,#0x44]` 直接抄入，而来自 frame-local 的偏移复制链：

```asm
0x10022cb60  ldur w8,[x29,#-0xe0]
0x10022cb64  stur w8,[x29,#-0xa0]
0x10022cb68  sub  x9,x29,#0xe0
0x10022cb6c  ldur w8,[x9,#3]             ; [x29-0xdd]
0x10022cb70  stur w8,[x9,#0x43]          ; [x29-0x9d]
...
0x10022cbbc  sub  x9,x29,#0xe0
0x10022cbc0  ldur w9,[x9,#0x43]          ; [x29-0x9d]
0x10022cbcc  str  w9,[x8,#0x44]
```

`x29-0x9d` 的 immediate producer 在该片段可追到上述 `stur w8,[x9,#0x43]`，而 `w8` 又由 `[x29-0xe0]` 起始处读出；该局部包的原始赋值来自更早的 Swift/closure 调用结果，尚未解出静态类型与语义。故 `ctx+0x44`（实际临时记录 `+0x44`）**未证实为任何段落/章节标志**。

## 三、`CachedTextBlocks`、`blocks` 字段与 `chapter-sequences` / regex 静态引用

### 1. `CachedTextBlocks`：类型和字段已证实；本轮未取得持久化 caller 闭环

**已证实的 metadata：**
```text
meta_all.json:
metadata record = 0x100ac5444
nominal descriptor = 0x1009d97cc
field descriptor = 0x100aa636c
name = CachedTextBlocks
fields = ["blocks"]
```

原始 descriptor/metadata word：
```text
0x1009d97cc  0xfffffff480000050  0xff84169cfffaab4c
0x100ac5444  0xfff143c8fff14388  0xfff14448fff14408
0x100aa636c  0xfff441fefff7676c  0x00000001000c0007
```
这证明 Swift nominal type 和唯一字段 `blocks` 存在；不等价于其必然 Codable 或持久化。

**已证实二进制具备但未归因的 I/O 能力：** import stub map 中存在：
```text
0x100971dd8  Foundation.JSONDecoder.decode(_:from:)
0x100971e20  Foundation.JSONEncoder.encode(_:)
0x100972d20  SwiftUI.AppStorage<Data>.wrappedValue(_:store:)
```
同时 cstring 有 `fileManager`（`0x1009d3e16`）。

**未证实：** 对 `0x1009d97cc`、`0x100ac5444`、`0x100aa636c`、上述 JSON/AppStorage stubs 的静态地址/BL 扫描，未恢复一个能把 `CachedTextBlocks` metadata 或其 `blocks` 实例参数连到 `JSONEncoder`、`JSONDecoder`、`AppStorage<UserDefaults>`、SQLite 或文件 URL 的 caller。因此不能宣称 `CachedTextBlocks` 已持久化，也不能宣称 `blocks` 已实际读写落盘。

### 2. `v41-txt-chapter-sequences-`：仍只有 literal，applied relocation 未提供消费者

```text
0x1009bbb40: "v41-txt-chapter-sequences-\0"
```
对 `0x1009bbb40` 的指针引用索引、全量 PC-relative/直接地址文本扫描均未得应用代码消费者；前轮已解码 chained fixup 的 rebase 链，本轮复核没有得到以该地址为 target 的 fixup pointer。

**结论：** “无已恢复静态直接消费者”仍成立；key 是否运行时拼接、是否交给 UserDefaults、文件或数据库，**未证实**。该结果不等于“没有消费者”。

### 3. `0x1009bb2e0` 与 `0x100b751b8`：不升级为 regex 使用证据

```text
0x1009bb2e0:
^[0-9０-９]+(?:年|月|日|个人|名|位|届|点|分钟|秒|元|米|斤|次|遍|天)(?:\p{Han}|[0-9０-９]|$)

0x100b751b8 initial word = 0x000000010020a6dc
0x10020a6dc:
  adrp x4,0x10020a000
  add  x4,x4,#0x6e8
  b    swift_storeEnumTagSinglePayloadGeneric
```

**已证实：** `0x100b751b8` 的镜像初值是 enum-tag helper wrapper 地址，不是已编译 regex 对象。

**未证实：** 对 literal/槽地址的静态 direct address 与 chained-fixup target 检索仍没有建立 regex 编译或匹配 caller；不能将该 literal 作为本 TXT 标题判断的已执行规则。

## 四、`-indent/-paragraph` 上游与收口

### 1. 已证实：key builder 的 `-indent` 与 `-paragraph` 取的是临时 record 的两个 Double；caller 从同构上游对象拷贝字段

```asm
0x10022f908..0x10022f920  构造并 append "-indent"
0x10022f924               ldr d0,[x19,#0x28]
0x10022f934               bl  write.to:TextOutputStream
...
0x10022f9c0..0x10022f9dc  构造并 append "-paragraph"
0x10022f9e0               ldr d0,[x19,#0x40]
```
这里的 `x19` 是 `0x10022f824` 入参 record 指针；因此，**仅能确定临时 ABI `+0x28` 参与 indent key、`+0x40` 参与 paragraph key。**

第一 caller：
```asm
0x100244c24  ldr d0,[x21]
0x100244c28  ldrb w22,[x21,#0x28]
0x100244c2c  ldr d1,[x21,#0x18]
...
0x100244cf0  ldr q4,[x21,#0x30]
0x100244cfc  ldr d2,[x21,#0x20]
0x100244d00  stur d0,[x29,#-0xe0]
0x100244d0c  stur d1,[x29,#-0xc8]
0x100244d10  stur q4,[x29,#-0xc0]
0x100244d18  stur d2,[x29,#-0xa0]
0x100244d1c  sub  x20,x29,#0xe0
0x100244d20  bl   0x10022f824
```
第二 caller 的同构复制：
```asm
0x10038abd8  ldr q4,[x20,#0x30]
0x10038ac08  ldr d2,[x20,#0x20]
0x10038ac1c  str d0,[sp,#0x38]
0x10038ac2c  stur q4,[sp,#0x58]
0x10038ac34  str d2,[sp,#0x78]
0x10038ac38  add x20,sp,#0x38
0x10038ac3c  bl  0x10022f824
```

**中文解释：** 两处都把上游对象散字段重新包装为栈临时 record，再传 key builder。`+0x28/+0x40` 是包装 ABI，不能直接当作原对象或 `ReaderSettings` 固定 field offset。

### 2. 与 `ReaderSettings.firstLineIndentCharacters` / `paragraphSpacing` 的对齐：未证实

前轮已确认 `ReaderSettings` descriptor 列出 `firstLineIndentCharacters` 与 `paragraphSpacing`；但本轮没有取得其 field-offset vector/访问器与 `x21/x20` 上游对象的同一性证据。尽管 key 文本是 `-indent`、`-paragraph`，也只能说明缓存键编码了两项浮点布局配置；**不能把前者断言成 `firstLineIndentCharacters`、后者断言成 `paragraphSpacing`。**

### 3. 可直接实现的最小伪代码（只表述已证实行为）

```c
// 已证实的高层数据流；Swift 泛型参数细节未伪造。
Array<Substring> pieces = split_with_literal_LF(input);   // 0x10022b974..b9b0
for (Substring piece : pieces) {
    String line = String(piece);                          // 0x10022ba04..ba14
    // 进入标题/类别判定；判定细节含 ObjC/Swift regex 路径，未完全还原。
    if (special_predicate(/* x23>=1, 0x1002409d4 */)) {
        String t = line.trimmingCharacters(in: .whitespaces);
        append_temp_record(type = 3, text = t);           // 0x10022c7a4..c818
    }
}
```

## 待验证项与下一步建议

1. **CRLF/空行闭合：** 在可调试设备以 `"A\r\n\r\nB\n"` 调用或断点 `0x10022ba14` / `0x10022bb90`，读取每个 Substring 的 UTF-8；这是区分“保留 CR”“空项保留/丢弃”的唯一直接证据路径。
2. **U+3000：** 输入首字符为 U+3000 的行，在 `0x10022c7b4` 前后比较 String 字节；当前静态入口未证明它属于 trim 集。
3. **缓存持久化：** 运行时对 `JSONEncoder.encode`、`JSONDecoder.decode`、`NSUserDefaults setObject:forKey:`/AppStorage 写入，以及 key `v41-txt-chapter-sequences-` 设置断点；记录参数中是否含 `CachedTextBlocks` metadata/`blocks`。
4. **类型命名：** 跟踪临时 `0x38`-stride record 投影至最终 `TextBlock` initializer/Codable witness，或从 UI consumer 取得 type case 显示文案；在此前 type 3/7/8/9 不命名。
