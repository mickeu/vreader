# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 16

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，vaddr=`0x100000000+fileoff`）。本轮只补三条：`TextBlock.type` 枚举 case-name 证据、`v41-txt-chapter-sequences-` 拼接与缓存文件名、`0x100243054` 重建数组去向。前轮已闭合的规则表、R1/R5/R6/R7、`0x100241fb0` 三 caller 后果不重复。

## 已闭合（带证据）

### 一、`TextBlock.type` 的声明类型已被 field descriptor 直接证明为 `BlockType`

#### 1. TextBlock 第 7 个字段（index 6）的 typeref 指向 `BlockType` 的 context descriptor

**事实。** `TextBlock` 的 nominal descriptor=`0x1009d8ecc`，field descriptor=`0x100aa5114`。其头 16 字节：

```text
0x100aa5114: 24 82 fc ff 00 00 00 00 00 00 0c 00 09 00 00 00
                                      ^^^^^ ^^^^^ ^^^^^^^^^^^
                                      kind=0 struct, recordSize=0x0c(12), numFields=9
```

字段记录每条 12 字节：`+0` flags(u32)、`+4` MangledTypeName 相对指针、`+8` FieldName 相对指针。第 6 条记录（`type`）：

|地址 / 字节原文|中文解释|
|---|---|
|`0x100aa516c`：`00000000 14f4f6ff 34fffeff`|记录的 flags=0；type 相对字在 `0x100aa5170`，name 相对字在 `0x100aa5174`。|
|`0x100aa5170 + 0xfff6f414` = `0x100a14584`；`0x100aa5174 + 0xfffefd34` = `0x100a950a8`|type 的 typeref entry 位于 `0x100a14584`；字段名解析为 ASCII `type`（`0x100a950a8`）。|
|`0x100a14584`：`01 77 4b fc ff 00 …`|typeref 记录首字节 `0x01`（symbolic reference kind），随后 4 字节 rel32=`0xfffc4b77`。|
|`0x100a14585 + 0xfffc4b77` = `0x1009d90fc`|符号引用解析到 `0x1009d90fc`。|
|`0x1009d90fc`：`52 00 00 00 64 e1 ff ff …`|该地址是 context descriptor，flags=`0x52`（kind=`0x52&0x1f=0x12`=enum）；`meta_all.json` 记录其为 `BlockType`（ptr=`0x100ac53b4`，desc=`0x1009d90fc`，flags=`0x52`）。|

**交叉验证同一 typeref。** `ReaderScrollTextItem`（field descriptor=`0x100aa86a8`）的 `blockType` 字段（index 4，记录地址 `0x100aa86e8`）其 `+4` 相对字同样解析到 `0x100a14584`：

```text
0x100aa86e8: flags=0，type指针目标=0x100a14584，name=0x100a953?? -> "blockType"
```

即编译器对 `TextBlock.type` 与 `ReaderScrollTextItem.blockType` 复用了同一个 `BlockType` 类型引用 entry；这排除了“只是字段名意外叫 type”的可能。

#### 2. `BlockType` 只有两个无 payload case，声明顺序为 `chapter`、`autoBlock`

|地址 / 原始字节|中文解释|
|---|---|
|`0x100aa5474`：`10 f1 f6 ff 00 00 00 00 02 00 0c 00 02 00 00 00`|`BlockType` field descriptor：kind=`2`（enum），recordSize=`0x0c`，numFields=`2`。|
|record0 `0x100aa5484`：`flags=0`，type 相对字=0（无 payload），name → `0x100a95379`=`chapter`|第 1 个 case 名为 `chapter`，无关联值。|
|record1 `0x100aa5490`：`flags=0`，type 相对字=0（无 payload），name → `0x100a95381`=`autoBlock`|第 2 个 case 名为 `autoBlock`，无关联值。|

**ABI 结论。** 无 payload 的两-case Swift enum 以单字节 tag 存储，tag 为 case 在 field descriptor 中的声明顺序：`0=chapter`、`1=autoBlock`。这不是 UI 文案猜测，而是由 descriptor 的 2-record 顺序 + 无 payload 记录直接给出。

#### 3. 代码把 `TextBlock.type` 当 1 字节 tag 读写，并且确有写入 tag=1 的构造路径

|地址 / 指令原文|中文解释|
|---|---|
|`0x1001aea50 ldrsw x8,[x25,#0x28]`；`0x1001aea54 ldrb w8,[x24,x8]`；`0x1001aea58 sturb w8,[x29,#-0x47]`|`TextBlock.encode(to:)` 从 TextBlock metadata 取字段 index6（+0x28）的偏移，读取 1 字节 type 作为编码值。|
|`0x1001ae58c ldrsw x8,[x0,#0x28]`；`0x1001ae590 ldrb w8,[x20,x8]`；`0x1001ae594 cmp w8,#1`；`0x1001ae598 b.ne 0x1001ae5ac`|另一个 TextBlock 访问函数同样 `ldrb` type 后仅与 `1` 比较分支。|
|`0x100242de4 bl 0x1001bdce0`|`0x100242d58` 取 TextBlock metadata；`0x1001bdce0` 为 descriptor `0x1009d8ecc` 的 metadata accessor（adrp x2=`0x1009d8ecc`）。|
|`0x100242f04 ldur x21,[x29,#-0xc8]`；`0x100242f54 ldrsw x8,[x21,#0x28]`；`0x100242f58 mov w9,#1`；`0x100242f5c strb w9,[x28,x8]`|在构造 TextBlock 时把字段 index6（type）的 1 字节写为 `1`，按上表即 `.autoBlock`。|
|`0x10023ede0 ldrsw x8,[x10,#0x28]`；`0x10023ede4 ldrb w8,[x25,x8]`；`0x10023ede8 cmp w8,#1`；`0x10023edec b.ne 0x10023ee34`|另一处消费者对 TextBlock.type 只做 `==1` / `!=1` 二分支（`1` 一支落 `w21=0`，另一支 `w21=1`），与两值枚举一致。|

**否定范围（未证实 / 不应写）。** snapshot 中 `0x10022c934..0x10022c960` 的 `9/7/8` 不是 `TextBlock.type`：

```asm
0x10022c934 ldr  w8,[x19,#0xa8]  ; 对象字段
0x10022c940 csel w8,w8,w24,ne    ; 候选值 9
0x10022c948 ldr  w9,[x19,#0xb0]  ; mov w9,#7; csel
0x10022c954 ldr  w9,[x19,#0xd0]  ; mov w9,#8; csel -> w22
...
0x10022cbb8 strb w22,[x8,#0x40]  ; 数组元素基址 = storage+0x20+i*0x38，实为 0x38 记录 +0x20
```

`w22` 写入的是 0x38-stride 工作记录（base `x21`，元素数据起 `+0x20`）内的 `+0x20` 字节，不是 TextBlock 的 metadata 偏移 `+0x28`，也没有任何指令把它复制到 TextBlock.type（TextBlock 构造路径反之把 type 固定写 1）。因此：**`7/8/9 → chapter/autoBlock` 无依据；`TextBlock.type` 只能取 0/1；`7/8/9` 属另一个内部 0x38 记录的未命名分类字段（待验证其字段名）。**

---

### 二、`v41-txt-chapter-sequences-` 的完整拼接与文件缓存 key 的实际组成

#### 1. 拼接函数 `0x10022f824`：逐段指令证据

`0x10022f824` 的输入结构体（调用者栈上 `S`，基址 `x20={x29-0xe0}`，`mov x19,x20`）字段：

|S 偏移|来源（调用者 `0x1002449c8`）|
|---|---|
|`+0x00`|`x21+0x00`（`ReaderSettings.fontSize`，Double）|
|`+0x08`|`x21+0x08`（`ReaderSettings.fontFamily` String）经 `_findStringSwitchCase` 归一后的 String|
|`+0x18`|由 `x21+0x18`（lineSpacing）、`x21+0x28`（usesTXTSpacing）、`x21+0x00`（fontSize）算出的 Double|
|`+0x20`|`x21+0x30`（`characterSpacing`，Double）|
|`+0x28`|`x21+0x38`（`firstLineIndentCharacters`，Double）|
|`+0x30`|`fcvtzs(frinta(d0))`（入参 d0，先经 `0x100244b2c..b38` 与 40.0 比较）|
|`+0x38`|`fcvtzs(frinta(d1))`（入参 d1，先经 `0x100244b3c..b48` 与 80.0 比较）|
|`+0x40`|`x21+0x20`（`paragraphSpacing`，Double）|

调用者写 `S` 的指令：`0x100244d00 stur d0,[x29,#-0xe0]`；`0x100244d08 stp x8,x11,[x29,#-0xd8]`；`0x100244d0c stur d1,[x29,#-0xc8]`；`0x100244d10 stur q4,[x29,#-0xc0]`（q4=`[x21,0x30]`，见 `0x100244cf0`）；`0x100244d14 stp x9,x10,[x29,#-0xb0]`；`0x100244d18 stur d2,[x29,#-0xa0]`（d2=`[x21,0x20]`，见 `0x100244cfc`）。`ReaderSettings` 偏移与字段对应由 `ReaderSettings-字段专项.md` 已闭合表给出（`+0 fontSzie, +8 fontFamily, +0x18 lineSpacing, +0x20 paragraphSpacing, +0x28 usesTXTSpacing, +0x30 characterSpacing, +0x38 firstLineIndentCharacters, +0x40 pageSidePadding`）。

拼接段（按执行顺序）：

|地址 / 指令原文|追加内容|对应 S 字段|
|---|---|---|
|`0x10022f850 mov w0,#0x40`；`0x10022f854 bl _StringGuts.grow`|预分配 0x40 容量|—|
|`0x10022f860 adrp x8,0x1009bb000`；`0x10022f864 add x8,x8,#0xb40`；`0x10022f868 sub x8,x8,#0x20`；`0x10022f874 mov x0,#0x1a`；`0x10022f878 movk x0,#0xd000,lsl#48`；`0x10022f87c bl append`|`"v41-txt-chapter-sequences-"`（0x1a=26 字节；payload 在 `0x1009bbb40`）|常量|
|`0x10022f880 ldr d0,[x19]`；`0x10022f8a0 bl write.to…`|值1|`+0x00` fontSize|
|`0x10022f8a4 mov w0,#0x2d`；`0x10022f8b0 bl append`|`"-"`|—|
|`0x10022f8b4 ldp x0,x1,[x19,8]`；`0x10022f8bc bl append`|归一 fontFamily String|`+0x08`|
|`0x10022f8c0..8cc` (`mov w0,#0x2d` + append)|`"-"`|—|
|`0x10022f8d0 ldr d0,[x19,0x18]`；`0x10022f8e0 bl write.to…`|值2|`+0x18` 行高衍生值|
|`0x10022f8e4..8f0`|`"-"`|—|
|`0x10022f8f4 ldr d0,[x19,0x20]`；`0x10022f904 bl write.to…`|值3|`+0x20` characterSpacing|
|`0x10022f908 mov x0,#0x692d`；`0x10022f90c movk #0x646e`；`0x10022f910 movk #0x6e65`；`0x10022f914 movk #0x74`；`0x10022f920 bl append`|`"-indent"`（7 字节）|—|
|`0x10022f924 ldr d0,[x19,0x28]`；`0x10022f934 bl write.to…`|值4|`+0x28` firstLineIndentCharacters|
|`0x10022f938..944`|`"-"`|—|
|`0x10022f948 ldr x8,[x19,0x30]`；`0x10022f94c str x8,[sp,8]`；`0x10022f96c bl CustomStringConvertible.description`；`0x10022f978 bl append`|值5 的十进制文本|`+0x30` round(d0)|
|`0x10022f984 mov w0,#0x78`；`0x10022f990 bl append`|`"x"`|—|
|`0x10022f994 ldr x8,[x19,0x38]`；`0x10022f9a8 bl description`；`0x10022f9b4 bl append`|值6 的十进制文本|`+0x38` round(d1)|
|`0x10022f9c0 mov x0,#0x702d`；`0x10022f9c4 movk #0x7261`；`0x10022f9c8 movk #0x6761`；`0x10022f9cc movk #0x6172`；`0x10022f9d4 mov x1,#0x6870`；`0x10022f9dc bl append`|`"-paragraph"`（10 字节）|—|
|`0x10022f9e0 ldr d0,[x19,0x40]`；`0x10022f9f0 bl write.to…`|值7|`+0x40` paragraphSpacing|
|`0x10022f9f4 ldp x0,x1,[sp,0x10]`；`0x10022f9f8..fa10` epilogue/`ret`|返回 String（x0/x1）|—|

因此 `0x10022f824` 生成的完整字符串为：

```text
v41-txt-chapter-sequences-<fontSize>-<normalizedFontFamily>-<lineMetric>-<characterSpacing>-indent<firstLineIndentCharacters>-<round(d0)>x<round(d1)>-paragraph<paragraphSpacing>
```

#### 2. 这个 v41 key 实际写入 `PageRange.styleSignature`，不是缓存文件名

**事实。** 调用者 `0x1002449c8` 在 `0x100244d20 bl 0x10022f824` 后：

```asm
0x100244d24 str x0,[x19,#0xf0]
0x100244d28 str x1,[x19,#0x90]
```

`x19` 是函数栈帧基址（`0x1002449f8 mov x19,sp`），这两槽是局部 String。后续读取点：

```asm
0x1002457f8 ldr  x9,[x19,#0xd0]      ; PageRange metadata（0x1001bd65c 返回）
0x1002457fc ldrsw x8,[x9,#0x14]      ; 字段1
0x100245804 ldrsw x8,[x9,#0x18]      ; 字段2
0x10024580c ldrsw x8,[x9,#0x1c]      ; 字段3
0x100245814 ldrsw x8,[x9,#0x20]      ; 字段4 styleSignature 的偏移
0x100245818 add  x8,x28,x8
0x10024581c ldr  x10,[x19,#0xf0]
0x100245820 ldr  x0,[x19,#0x90]
0x100245824 stp  x10,x0,[x8]         ; 把 v41 key 写进 PageRange.styleSignature
```

第二写点同样：`0x100245a98 ldr x9,[x19,#0xf0]`；`0x100245a9c ldr x0,[x19,#0x90]`；`0x100245aa0 stp x9,x0,[x8]`。`0x1002457f8` 前 `0x100244a68 stp x0,x8,[x19,#0xd0]` 保存的是 `0x1001bd65c` 返回的 metadata；`0x1001bd65c` 指向 descriptor `0x1009d8ea4`=`PageRange`（fieldmd=`0x100aa5190`，字段顺序 `bookId,pageIndex,startOffset,length,styleSignature,layoutStartOffset,layoutEndOffset`）。

**结论。** `v41-txt-chapter-sequences-…` 的落点是 `PageRange.styleSignature`（字段 index4，metadata 偏移 `[meta+0x20]`），它是页/章节范围记录里的样式签名（用于区分排版参数），不是文件名。另一次调用 `0x10038ac3c` 之后在 v41 key 上继续追加 `"-paragraph-context-20-txt-bounded-sections"`（常量 `0x1009bfca0`，长度 0x29）以及 `"-"`、当前 State 值、`"-block"`、TextBlock index/startOffset/endOffset（`0x10038ad40 bl 0x1001bdce0`；`0x10038ad48 ldrsw x8,[x0,0x24]`=index，`0x10038ad88 ldrsw x8,[x23,0x1c]`=startOffset，`0x10038adc8 ldrsw x8,[x23,0x20]`=endOffset）；这是另一条内存/上下文 key，未见写入文件路径。

#### 3. 真正的 JSON 文件缓存路径：`0x10022854c` 的逐段证据

`0x10022854c` 是缓存 URL 构造器，输入：`x0`=UUID 值（后面送 `UUID.uuidString`）、`x1/x2`=子目录 String、`x3/x4`=后缀 String、`x8`=返回 URL 的 sret。执行顺序：

|地址 / 指令原文|中文解释|
|---|---|
|`0x1002285f0 objc_opt_self`；`0x100228604 objc_msgSend(sel@0x100b64528)`；`0x100228624 objc_msgSend(sel@0x100b64a20, w2=9, w3=1)`；`0x100228638..64c` bridge NSArray→Swift Array 并取首元素|取系统文件管理器的 Documents 目录 URL。selector 名未在动态日志中还原；`9/1` 对应 `NSDocumentDirectory/NSUserDomainMask` 为常量级推断。|
|`0x10022867c..688 mov x0=0x6174614465727355`（`"UserData"`）；`0x100228690 mov x1,-0x1800000000000000`；`0x100228698 bl URL.appendingPathComponent(_:isDirectory:)`|Documents URL 追加目录 `UserData`（isDirectory=true）。|
|`0x1002286b0 mov x0,x27; 0x1002286b4 mov x1,x26; w2=1; 0x1002286c0 bl URL.appendingPathComponent(_:isDirectory:)`|再追加调用方传入的子目录 String（`x1/x2`）。|
|`0x1002286d0 mov x20,x25`；`0x1002286d4 bl Foundation.UUID.uuidString`；`0x1002286d8 stp x0,x1,[x29,#-0x60]`|以 x0 传入的 UUID 生成标准 UUID 字符串（形如 `XXXXXXXX-XXXX-XXXX-XXXX-XXXXXXXXXXXX`）。|
|`0x1002286dc sub x20,x29,#0x60`；`0x1002286e0 ldp x0,x1,[x29,#-0x78]`（x3/x4 后缀）；`0x1002286e4 bl append`|在 UUID 字符串后追加版本后缀（例如 `-v12`）。|
|`0x1002286e8 ldp x0,x21,[x29,#-0x60]`；`0x1002286ec ldur x8,[x29,#-0x68]`（sret）；`0x1002286f0 mov x1,x21`；`0x1002286f8 bl URL.appendingPathComponent`|把 `UUID字符串+后缀` 作为最后一级路径分量，得到最终文件 URL。|

**实际文件名（已抓到调用点）。**

- `textBlocks` 缓存：`0x10021f0bc..f0` 构造 `x1/x2="textBlocks"`（`0x10021f0bc mov x1=0x74786574`/`0x6c42`/`0x636f`；`0x10021f0f0 mov x2=0x736b`+tag）、`x3/x4="-v12.json"`（`0x10021f0cc..d8 mov x3=0x762d/-v/-12/.j/so`；`0x10021f0f4 mov x4=0x6e`+tag）；`0x10021f0e8 mov x0,x28`；`0x10021f0fc bl 0x10022854c`。结合上表，文件完整路径为：
  `Documents/UserData/textBlocks/<UUID>-v12.json`。
- `annotations` 缓存：`0x100226514` 尾跳转 `0x100226540 b 0x10022854c`，此前 `0x100226514..538` 放 `x1/x2="annotations"`、`x3/x4=".json"`；wrapper `0x100226544` 的 `0x1002265f0..620` 亦同样放 `"annotations"`/`".json"`。文件名为 `Documents/UserData/annotations/<UUID>.json`。
- 同一批目录还包含 `bookmarks`/`scrollPositions`/`editHistory`/`pendingTXTEdits`/`readingSessions`（`0x10021c650` 起连续调用同一构造器）等；`0x10021c5b8` 还有内联的 `pageRanges` 目录段（`0x10021c5b8..604`），其后续文件名后缀在本片段未闭合。

**关键否定。** 从 `0x10022f824` 返回值出发，没有一条寄存器/内存存取值被送入 `0x10022854c` 的 x0..x4 或任何 filename 拼接点；`0x100247840` 的调用链也不消费 v41 key。故不能把 `v41-txt-chapter-sequences-…` 当作上述 JSON 缓存文件名的一部分。文件名里也没有 hash 计算：首段是直接 `UUID.uuidString`，随后是字面版本后缀和字面扩展名。

---

### 三、`0x100243054` 重建数组的返回与下游去向

#### 1. 返回的是 TextBlock 数组（由 0x100242d58 按 TextBlock metadata 构造）

`0x100243054` 尾部：

```asm
0x10024366c bl  swift_bridgeObjectRelease
0x100243670 sub x3,x29,#0x98
0x100243674 mov x0,x22
0x100243678 mov x1,x20
0x10024367c mov x2,x25
0x100243680 bl  0x100242d58          ; 重建数组的真正构造器
0x100243684 mov x23,x0
...
0x100243704 mov x0,x23               ; 返回数组
0x100243724 ret
```

`0x100242d58` 内 `0x100242de4 bl 0x1001bdce0` 取 TextBlock metadata（`0x1001bdce0` 的 adrp x2=`0x1009d8ecc`），随后用 `[x21+0x14..0x30]` 的字段偏移写 TextBlock 字段（`0x100242f18..f78`），并在 `0x100242f54..f5c` 将 type 写为 1。因此 `0x100243054` 的返回值是一个 **`[TextBlock]` 数组**（前轮已闭合的“0x38 工作记录→非空白过滤→0x18 中间项→再重建”就是这一步的前置）。

#### 2. 直接调用者：`0x10021efe0`（函数 `0x10021ebac`），返回后同时写 JSON 缓存并作为函数返回值

```asm
0x10021efe0 bl 0x100243054
0x10021efe4 mov x26,x0
...
0x10021f080..0x10021f094  stur x26,[x29,#-0xd0]; mov x0,x26; bl swift_bridgeObjectRetain; ...
0x10021f0bc..0x10021f0fc  组装 "textBlocks"/"-v12.json" 并 bl 0x10022854c（URL 构造）
0x10021f1d4..0x10021f1e0  设 JSONEncoder 参数并 bl Foundation.JSONEncoder.encode
0x10021f23c..0x10021f250  bl Foundation.Data.write(to:options:)（写回该 URL）
...
0x10021f354 mov x0,x26
0x10021f374 ret                ; 把同一数组返回给 0x10021ebac 的调用者
```

即：`0x100243054` 的数组在 `0x10021ebac` 内一方面被 `JSONEncoder` 编码写入 `Documents/UserData/textBlocks/<UUID>-v12.json`（持久缓存），另一方面原样作为 `0x10021ebac` 的返回值。

#### 3. `0x10021ebac` 的四个调用点与消费方式

|调用点|指令原文|中文解释（已证实部分）|
|---|---|---|
|`0x10021eb5c`|`bl 0x10021ebac`; `0x10021eb60 mov x19,x0`; `0x10021eb6c bl swift_bridgeObjectRelease`|返回值只被交给 `swift_bridgeObjectRelease` 后丢弃；此路径不把数组交给后续逻辑（等同刷新/预热后释放）。|
|`0x1002bb430`|`bl 0x10021ebac`; `0x1002bb434 mov x25,x0`; `0x1002bb458 str x25,[x23,x20]`|异步函数恢复点，把数组写入 continuation/await 的结果槽；由等待该 async 调用的上层消费（具体上层视图字段未在本轮闭合）。|
|`0x1002d53ec`|`bl 0x10021ebac`; `0x1002d53f0 mov x20,x0`; `0x1002d53fc str x20,[x21]`; `0x1002d5414 br x0`|另一个 async continuation：结果存入任务结果位置后尾跳恢复；返回给 await 它的代码。|
|`0x10035df40`|`bl 0x10021ebac`; `0x10035df44 mov x24,x0`; `0x10035dfc8 bl 0x10021a898`（条件分支）；`0x10035e024 mov x0,x24; mov w1,#0x8000; 0x10035e02c bl 0x1001b8af4`|异步流程拿到 `[TextBlock]` 后继续处理：若栈标志非零则先 `0x10021a898` 转换/包装，否则置空；随后对数组调用 `0x1001b8af4`（函数语义未闭合，不命名）。|

**结论边界。** 已证实数组流向：`0x100243054 → 0x10021ebac（写 textBlocks-v12.json + 返回）→ 4 处调用点`，其中一处弃用、三处进入异步结果/后续处理。**未证实**它直接进入章节列表或 SwiftUI 视图（`TextReaderPageView`/`ReaderScrollTextList` 等）的具体字段写点；也未见任何指令把该数组直接接到 `ReaderChapterProgress` 或 TOC 列表。

## 未证实

1. **`BlockType` 的原始整数 rawValue**：metadata 只证明 2-case、无 payload 的单字节 tag 与声明顺序（0=chapter,1=autoBlock）；未见 `rawValue` 自定义值表或 `RawRepresentable` 转换函数证据。若源代码给两 case 显式赋了非 0/1 的 rawValue，不能由现有 metadata 排除（但存储 tag 必为 0/1）。
2. **`0x10022c934..c960` 的 7/8/9 对应业务名称**：仅证实写入 0x38 记录 `+0x20` 字节，未取得其字段名、枚举定义或后续消费者语义。
3. **`0x10022f824` 中 `S+0x18` 数值的业务量纲**：由 lineSpacing/usesTXTSpacing/fontSize 的浮点运算生成，未证实单位/名字；`S+0x30/S+0x38` 的 d0/d1 仅知调用点以 40/80 为下界（`0x100244b2c..b48`），未直接证明哪一个一定是宽、哪一个一定是高（只能说与 `ReaderSettings` 无关的布局实参，最终格式化为 `<r0>x<r1>`）。
4. **`0x1002449c8` 里 `x21` 为 `ReaderSettings` 的指针身份来源**：字段偏移与 `ReaderSettings-字段专项.md` 的 21 字段表完全吻合（+0/+8/+0x18/+0x20/+0x28/+0x30/+0x38），但未抓到调用者传参的直接 store 点，因此严格表述为“按偏移与已闭合 ReaderSettings 表对应”。
5. **`0x10022854c` 的两个 ObjC selector 名**：指令只给出 selector 槽地址 `0x100b64528`/`0x100b64a20` 与 w2=9,w3=1；未在运行时日志或 selmap 中闭合名字，因此“Documents 目录/UserDomainMask”为常量推断。
6. **`0x10022854c` 第一个参数是 UUID 值还是指向 UUID 的指针**：证据只到 `0x1002286d0 mov x20,x25; bl UUID.uuidString`（Swift self=x20）及调用者传的是字段地址/栈地址；取到的字符串内容由 `UUID.uuidString` 语义确定，但 x0 具体装载方式未命名字段。
7. **`0x10021c5b8` 内联 `pageRanges` URL 的最终文件名**：只读到追加 `pageRanges` 与 `UUID.uuidString` 的 `URL.appendingPathComponent` 调用，未取得其后是否接 `-v??.json` 或直接使用该 URL 写盘。
8. **`0x10038ac3c` 扩展 key 中 `0x1003d7444` 状态值（State +0x108）的业务名**：只知道是某 SwiftUI State 的 wrappedValue 被 `description` 后拼入 `-<value>-block…`，字段名未证实。
9. **`0x1001b8af4`、`0x10021a898` 的函数语义**：`0x10035df40` 路径中调用但未闭合实现/字段；不据此断言 UI 用途。
10. **`0x100243054` 的数组是否被章节列表/TOC 直接消费**：未找到数组到 `ReaderChapterProgress`/TOC/`ReaderScrollTextList` 的直接写点；仅证实 JSON 缓存与异步返回链。

## 证据索引

|主题|关键地址|原始指令/字节锚点|可复核结论|
|---|---|---|---|
|TextBlock field descriptor|`0x100aa5114`|`kind=0,recSize=0x0c,count=9`；record6 at `0x100aa516c`|第6字段名为 `type`；typedesc 指针指向 `0x100a14584`。|
|TextBlock.type typeref|`0x100a14584`|`01 77 4b fc ff 00`|rel32 解析到 `0x1009d90fc`。|
|BlockType descriptor|`0x1009d90fc`|`52 00 00 00`（flags `0x52`，kind=enum）|`0x1009d90fc` 为 `BlockType` nominal descriptor。|
|BlockType fieldmd|`0x100aa5474`|`kind=2, recSize=0x0c, count=2`；records `0x100aa5484`=`chapter`,`0x100aa5490`=`autoBlock`|两 case，无 payload，声明顺序 chapter→autoBlock。|
|同型交叉验证|`0x100aa86a8` record4|type→`0x100a14584`，name=`blockType`|`ReaderScrollTextItem.blockType` 与 `TextBlock.type` 同类型。|
|type 编码读取|`0x1001aea50..a58`|`ldrsw x8,[x25,#0x28]`;`ldrb w8,[x24,x8]`|TextBlock.type 以 1 字节读取并编码。|
|type 比较|`0x1001ae58c..598`|`ldrsw …#0x28; ldrb; cmp w8,#1; b.ne`|只测试 tag==1。|
|type 写入|`0x100242f04..f5c`|`ldur x21,[x29,#-0xc8]`;`ldrsw x8,[x21,#0x28]`;`mov w9,#1`;`strb w9,[x28,x8]`|构造 TextBlock 时写入 tag=1（autoBlock）。|
|7/8/9 写入|`0x10022c934..c960`,`0x10022cbb8`|`csel … 9/7/8`;`strb w22,[x8,#0x40]`（元素基址+0x20）|写入 0x38 工作记录内部字段，不是 TextBlock.type。|
|v41 前缀常量|`0x10022f860..87c`,`0x1009bbb40`|`x0=0xd00000000000001a`，指针 `0x1009bbb20`，payload `v41-txt-chapter-sequences-`|前缀长 26，确为 key 前缀。|
|v41 分隔符/标签|`0x10022f8a4`（-），`0x10022f908..914`（-indent），`0x10022f984`（x），`0x10022f9c0..9d4`（-paragraph）|立即数字节拼写|拼接格式已还原。|
|v41 七字段|`0x10022f880/8b4/8d0/8f4/924/948/994/9e0`|依次读 S+0,+8,+0x18,+0x20,+0x28,+0x30,+0x38,+0x40|顺序与分隔符一一对应。|
|v41 落点|`0x100244d24..d28`,`0x10024581c..824`,`0x100245a98..aa0`|`str x0,[x19,#0xf0]`; 后经 `[x9,#0x20]` 写 `PageRange.styleSignature`|key 是 PageRange 字段，不是文件名。|
|第二 key 调用者|`0x10038ac3c`,`0x10038ac80..adf8`|`bl 0x10022f824` 后追加 `-paragraph-context-20-txt-bounded-sections`/`-block` 等|同前缀另一派生 key（内存键）。|
|文件 URL 构造|`0x10022854c`|`NSArray` 首元素→`UserData`→subdir→`UUID.uuidString`→append suffix→`URL.appendingPathComponent`|文件路径 = `Documents/UserData/<subdir>/<UUID><suffix>`。|
|textBlocks 文件名|`0x10021f0bc..0f0`,`0x10021f0fc`|`"textBlocks"` + `"-v12.json"` + `bl 0x10022854c`|`Documents/UserData/textBlocks/<UUID>-v12.json`。|
|annotations 文件名|`0x100226514..540`,`0x1002265f0..624`|`"annotations"` + `".json"`|`Documents/UserData/annotations/<UUID>.json`。|
|0x100243054 返回|`0x100243680..724`|`bl 0x100242d58` → `mov x23,x0` → `mov x0,x23` → `ret`|返回 0x100242d58 构造的数组。|
|TextBlock 数组构造|`0x100242de4`,`0x100242f04..f78`|`bl 0x1001bdce0`（TextBlock metadata）；按偏移写字段；type=1|返回类型是 `[TextBlock]`。|
|数组直接调用者|`0x10021efe0..efe4`|`bl 0x100243054`;`mov x26,x0`|进入函数 0x10021ebac。|
|JSON 写盘|`0x10021f080..094`,`0x10021f1e0`,`0x10021f250`|`stur x26`; `JSONEncoder.encode`; `Data.write`|数组被持久化为 textBlocks-v12.json。|
|返回值|`0x10021f354..374`|`mov x0,x26`; epilogue `ret`|数组原样返回给 0x10021ebac 调用者。|
|调用者 1|`0x10021eb5c..6c`|`bl`→`mov x19,x0`→`bl swift_bridgeObjectRelease`|返回值被释放丢弃。|
|调用者 2|`0x1002bb430..458`|`bl`→`mov x25,x0`→`str x25,[x23,x20]`|写入异步结果槽。|
|调用者 3|`0x1002d53ec..414`|`bl`→`mov x20,x0`→`str x20,[x21]`→`br x0`|异步 continuation 返回。|
|调用者 4|`0x10035df40..e02c`|`bl`→`mov x24,x0`；`bl 0x10021a898`；`bl 0x1001b8af4`|继续异步处理，具体语义未闭合。|

## 可直接实现的部分

```swift
// 1) TextBlock.type 的枚举与持久化字节
enum BlockType: UInt8 {           // 仅 0/1 为合法；见 BlockType fieldmd 0x100aa5474
    case chapter = 0              // record0 @0x100aa5484
    case autoBlock = 1            // record1 @0x100aa5490
}
// TextBlock 字段声明已验证：type 的 field record=0x100aa516c，typeref→0x1009d90fc(BlockType)
// 不要用 7/8/9 映射该字段；它们属于 0x38 工作记录 +0x20 的另一个内部标签。

// 2) v41 styleSignature 字符串（0x10022f824 伪代码）
func styleSignature(fontSize: Double, normalizedFontFamily: String,
                    lineMetric: Double, characterSpacing: Double,
                    firstLineIndentCharacters: Double,
                    roundedD0: Int, roundedD1: Int,
                    paragraphSpacing: Double) -> String {
    // 实际各数值写入由 0x10022f880.. 的 write.to / description 完成
    return "v41-txt-chapter-sequences-"
        + "\(fontSize)" + "-"
        + normalizedFontFamily + "-"
        + "\(lineMetric)" + "-"
        + "\(characterSpacing)" + "-indent"
        + "\(firstLineIndentCharacters)" + "-"
        + "\(roundedD0)" + "x" + "\(roundedD1)" + "-paragraph"
        + "\(paragraphSpacing)"
}
// 其中 fontSize<-ReaderSettings+0x00；normalizedFontFamily<-+0x08 经3分支归一；
// lineMetric<-由 lineSpacing(+0x18)、usesTXTSpacing(+0x28)、fontSize 计算；
// characterSpacing<-+0x30；firstLineIndentCharacters<-+0x38；paragraphSpacing<-+0x20；
// roundedD0=Int(round(d0))（入参 d0 需 > 40），roundedD1=Int(round(d1))（d1 > 80）。
// 结果写入 PageRange.styleSignature（PageRange 第5字段，偏移由 PageRange metadata[+0x20] 取）。

// 3) 缓存文件 URL（0x10022854c 的控制流，不是 v41 key 的用途）
func cacheURL(uuid: UUID, subdirectory: String, suffix: String) -> URL {
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    var url = docs.appendingPathComponent("UserData", isDirectory: true)
    url = url.appendingPathComponent(subdirectory, isDirectory: true)
    let name = uuid.uuidString + suffix      // 0x1002286d4 UUID.uuidString + 0x1002286e4 append
    return url.appendingPathComponent(name)  // 0x1002286f8
}
// textBlocks: subdirectory "textBlocks", suffix "-v12.json"
// annotations: subdirectory "annotations", suffix ".json"
// 路径中无 hash：首段为 UUID.uuidString，后缀是字面版本号、扩展名是字面 ".json"。

// 4) 0x100243054 返回数组的消费者边界
let blocks: [TextBlock] = rebuildBlocks(...)      // 0x100243054 -> 0x100242d58 构造
// 在 0x10021ebac 内：
encodeToJSON(blocks).write(to: cacheURL(uuid: bookID,
                                       subdirectory: "textBlocks",
                                       suffix: "-v12.json"))
return blocks                                      // 0x10021f354
// 4 个调用点：0x10021eb5c 直接 release 丢弃；0x1002bb430/0x1002d53ec 交异步结果槽；
// 0x10035df40 进入 0x10021a898/0x1001b8af4 后续异步处理（语义待验证）。
```

实现注意：`PageRange.styleSignature` 与 `textBlocks-v12.json` 是两条不同的链路——前者是排版参数签名（v41 字符串），后者是 `[TextBlock]` 数组的磁盘缓存文件名；不要把 v41 字符串写进文件名，也不要把 `UUID` 换成 hash。
