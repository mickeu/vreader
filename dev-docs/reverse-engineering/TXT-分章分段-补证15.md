# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 15

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，Mach-O vaddr）。本轮仅把地址、指令和可连续追踪的数据流写为事实；不能从当前静态证据闭合者明确列为“未证实”。前轮已闭合的 Rule 表、R1、`0x100241fb0` 与 `0x100241fd0` 的函数边界关系、TextBlock 分配/字段写点、R5/R6/R7 槽读取后果、JSON 读写 API 链不重复立论。

## 已闭合（带证据）

### 1. `BlockType` 的 case 名可由 field descriptor 证实；它不是 `TextBlock.type` 的数值映射表

**事实：`BlockType` 的两个 case 名是 `chapter`、`autoBlock`。**

|地址 / 字节或元数据原文|中文解释|
|---|---|
|`0x100ac53b4`，nominal descriptor=`0x1009d90fc`，`flags=0x52`，name=`BlockType`|`0x52` nominal type 的元数据记录在辅助提取结果中命名为 `BlockType`。|
|`0x100aa5474` 原始 field descriptor 头：`10 f1 f6 ff 00 00 00 00 02 00 0c 00 02 00 00 00`|字段记录大小 `0x0c`、字段数 `2`；不是由 UI 文案猜出的 case 数。|
|`meta_all.json` 对 `0x100ac53b4` 的 fields 原文：`chapter, autoBlock`|这是可恢复的两个 `BlockType` case 名。|
|`0x100ac536c`，descriptor=`0x1009d8ecc`，name=`TextBlock`；`0x100aa5114` field descriptor 头含 `0c 00 09 00`，fields 原文为 `id, bookId, title, startOffset, endOffset, index, type, chapterStartOffset, continuesParagraph`|`TextBlock` 是另一个 nominal type，`type` 在其中只是第 7 个字段名；此元数据没有把该字段的类型指向 `BlockType`。|
|`0x1001aea50 ldrsw x8,[x25,#0x28]`；`0x1001aea54 ldrb w8,[x24,x8]`|`TextBlock.encode(to:)` 将其第 6 个字段作为一个 byte 读取并编码；指令没有携带任何 `BlockType` case 名或 tag 对照。|
|`0x10022c934..0x10022c960`：`mov w8,#9`、`mov w9,#7`、`mov w9,#8`，配合 `csel`|此前已闭合的候选数值只显示 `9/7/8` 的赋值优先级，不含 enum case-name 表。|

**结论。** 本样本能严格恢复的 case-name 只有 `BlockType.chapter` 和 `BlockType.autoBlock`。没有一条 metadata typeref、witness、构造器 store 或 switch 跳表把 `TextBlock.type` 关联至 `BlockType`，更没有把 `3/7/8/9/2` 映射为这两个名字。因此不能写出“`TextBlock.type=N` 对应 chapter/autoBlock”；该数值→case 名映射为**未证实**。

### 2. 三处 `0x100241fb0` 调用的返回值都作为“候选是否可继续/可追加”的门；并非仅计算后丢弃

**第一次调用（`0x100242488`）的效果：成功才进入局部候选追加路径；失败释放候选并走通用路径。**

|地址 / 指令原文|中文解释|
|---|---|
|`0x10024247c mov x0,0; 0x100242480 mov x1,x20; 0x100242484 ldr x2,[sp,#0x30]; 0x100242488 bl 0x100241fb0`|第一次谓词实参是索引 `0`、候选序列/数组 `x20` 和栈上上下文。|
|`0x10024248c tbz w0,0,0x100242568`|返回 bit0 为 0 时跳到 `0x100242568`。|
|`0x100242568 mov x0,x22; 0x10024256c bl swift_bridgeObjectRelease`|失败支释放 `x22` 持有的桥接对象，不落入该局部候选的写入序列。|
|成功支 `0x100242490 cbz x22,0x100242570`；其后经 `0x1002424a0 cmp x28,#0x27`、`0x1002424a8 cmp x27,#0x400`、`0x1002424bc cmp x8,#7`、`0x1002424cc cmp x8,#0x12b`、`0x1002424f8 cmp x8,x9` 等门|谓词成功不是无条件保留；只有后续长度/距离/比例门也通过，才会写候选。|
|`0x100242524 ldp x25,x8,[x0,#0x10]`; `0x100242528 add x19,x25,1`; `0x100242538 str x19,[x23,#0x10]`; `0x100242540 madd x8,x25,#0x38,x23`; `0x100242544..560`|此路径的最终可见效果是目标原生数组 count 加一，并按 `0x38` stride 写入新记录。故第一次调用成功可使候选留下；失败则不通过这一局部追加路径。|

**第二、第三次调用（`0x1002426d4`、`0x1002426e8`）构成 OR 门：第二次成功短路；第二次失败才试第三次；两者皆失败则丢弃当前工作候选。**

|地址 / 指令原文|中文解释|
|---|---|
|`0x1002426c8 sub x0,x22,#2; 0x1002426cc mov x1,x20; 0x1002426d0 ldr x2,[sp,#0x30]; 0x1002426d4 bl 0x100241fb0`|第二次以 `x22-2` 为首参调用。|
|`0x1002426d8 tbnz w0,0,0x1002426f0`|第二次返回真立即到共同成功块，第三次不执行，故这是短路 OR 的左项。|
|`0x1002426dc mov x0,x28; 0x1002426e0 mov x1,x20; 0x1002426e4 ldr x2,[sp,#0x30]; 0x1002426e8 bl 0x100241fb0`|仅左项失败时，以 `x28` 为首参求第三次。|
|`0x1002426ec tbz w0,0,0x100242838`; `0x100242838 add x0,sp,#0x70; 0x10024283c bl 0x100249adc`; `0x100242840 ...; 0x100242858 b 0x100242728`|第三次也假时，先清理当前工作候选；控制流绕过两份 count++/record-copy 站，随后回到循环更新区。因此该轮候选不会由这条 OR 分支追加。|
|`0x1002426f0` 共同成功块；`0x10024272c ldp x27,x8,[x23,#0x10]`; `0x100242730 add x26,x27,1`; `0x10024273c str x26,[x23,#0x10]`; `0x100242740 madd x8,x27,#0x38,x23`; `0x100242748..75c`|距离较小的成功支将 count 加一并复制一项 `0x38` 记录。|
|大距离成功支：`0x1002427f4 ldp x28,x8,[x23,#0x10]`; `0x1002427f8 add x26,x28,1`; `0x100242808 str x26,[x23,#0x10]`; `0x100242810 madd x8,x28,#0x38,x23`; `0x100242818..830`|大距离条件亦全部通过时，另一份等价的 count++/记录复制发生。|

**结论。** 三个 caller 的可证实筛选效果是：谓词假会使对应路径不进行该候选记录追加；`0x1002426d4/0x1002426e8` 中只要一个真才进入共同成功块。目标容器在机器层面只能严谨称为“0x38-stride 候选/工作记录数组”；该数组在这里是否就是最终 `TextBlock` 数组，不能仅据此命名。

### 3. 连续性成功后的二次距离/比例筛选：阈值、比较方向和保留后果已完整可读

#### 3.1 小距离分支

|地址 / 指令原文|中文解释|
|---|---|
|`0x1002426f0 ldr x8,[sp,#0x88]`; `0x1002426f4 ldr x28,[sp,#0x18]`; `0x1002426f8 subs x8,x28,x8`|计算一个有符号差值 `d=x28-[sp,#0x88]`。两操作数的业务字段名未证实。|
|`0x100242700 cmp x8,#7`; `0x100242704 b.gt 0x100242784`|当 `d<=7` 时不跳转，落入 `0x100242708..75c` 的直接追加；`d>7` 才进入大距离二次门。比较方向为 signed `>`。|
|`0x10024272c..0x10024275c`（见上一节）|`d<=7` 的效果是追加一项 0x38-stride 工作记录。|

#### 3.2 大距离分支的绝对阈值

|地址 / 指令原文|中文解释|
|---|---|
|`0x100242794 subs x8,x12,x8`; `0x10024279c cmp x8,#0x12b`; `0x1002427a0 b.le 0x100242840`|第一个差值必须严格大于 `0x12b`（299）；小于等于 299 跳转到拒绝/清理块 `0x100242840`。|
|`0x1002427a4 ldr x9,[sp,#0xc8]`; `0x1002427a8 subs x9,x9,x28`; `0x1002427b0 cmp x9,#7`; `0x1002427b4 b.le 0x100242840`|第二个差值必须严格大于 7；`<=7` 拒绝。|
|`0x1002427b8 subs x9,x26,x12`; `0x1002427c0 cmp x9,#0x12b`; `0x1002427c4 b.le 0x100242840`|第三个差值也必须严格大于 299；`<=299` 拒绝。|

#### 3.3 比例门（真实机器实现为 `floor(min/3)` 与最大值比较）

|地址 / 指令原文|中文解释|
|---|---|
|`0x1002427c8 cmp x9,x8`; `0x1002427cc csel x10,x9,x8,lo`|以 unsigned lower 选择 `x10=min(x9,x8)`。此前两个差值已经被 signed 下界门限制为正的大数，因此这里得到两者较小值。|
|`0x1002427d0 mov w11,3`; `0x1002427d4 smulh x11,x10,x11`; `0x1002427d8 add x10,x10,x10,lsl #1`; `0x1002427dc cmp x11,x10,asr #63`; `0x1002427e0 b.ne 0x100242940`|这是编译器为有符号除以 3 生成的常数乘法/修正序列；若溢出/异常检查失败，转异常块而非保留。该序列结束后 `x10` 表示 `min(x8,x9)/3` 的商。|
|`0x1002427e4 cmp x9,x8`; `0x1002427e8 csel x8,x9,x8,hi`|当 `x9>x8` 时取 `x9`，否则取 `x8`，即 `x8=max(x8,x9)`。|
|`0x1002427ec cmp x10,x8`; `0x1002427f0 b.lo 0x100242840`|若 `floor(min/3) < max` 则拒绝，只有 `floor(min/3) >= max` 才继续追加。注意：由于正常正值下 `min<=max`，此条件对普通正距离无法成立；报告仅陈述机器级比较，不能据此替代码作者虚构业务意图或修正公式。|
|`0x1002427f4..0x100242834`|仅所有前述门均未跳转时，count++ 并复制 0x38 记录；所有 `b.le/b.lo -> 0x100242840` 路径都清理后回循环。|

**结论。** 连续性谓词的真值是必要条件，绝非最终保留的充分条件。小距离（`d<=7`）直接追加；大距离会再过三个严格下界（299、7、299）及一个由 `min/3` 与 `max` 的 unsigned 比较构成的门。业务量纲和三种差值分别代表什么，静态证据未给字段名。

### 4. 章节 JSON 缓存的读侧确实会消费“已解码对象”：成功 decode 直接返回；失败/不存在才构建、编码并写回

本节只陈述 `0x100247840` 这一实际 JSON 文件 cache 函数的消费语义；**没有把它冒充为 `v41-txt-chapter-sequences-` 对应 cache。**

|地址 / 指令原文|中文解释|
|---|---|
|调用站 `0x10022660c..618` 以 Swift small-string 组装 `.json` 后，`0x100226624 bl 0x10022854c`; `0x100226628 mov x0,x25`; `0x10022662c mov x1,x24`; `0x100226634 bl 0x100247840`|`0x100247840` 的第二实参是由 `0x10022854c` 生成的 URL；这是一条实际调用边。|
|`0x1002478e0 bl Foundation.URL.path.getter`; `0x1002478f8 adrp ...`; `0x100247900 ldr x0,[x27]`; `0x100247908 bl objc_msgSend`; `0x100247918 cbz w20,0x1002479bc`|先取 URL path 并通过 ObjC 文件管理对象/selector 检查；`w20==0` 直接去回退构建路径。selector 的源码名在本报告不臆造。|
|`0x10024791c..934` 构造 `JSONDecoder`; `0x10024793c mov x0,x23`; `0x100247948 bl Foundation.Data.contentsOf(options:)`|文件存在时，以该 URL 读入 Data。|
|`0x100247978 bl 0x10024bcbc`; `0x100247980..994` 设置泛型 decode 参数；`0x100247998 bl Foundation.JSONDecoder.decode(_:from:)`|`0x10024bcbc` 的返回用于 decoder 泛型参数；Data 被实际交给 JSONDecoder。当前反汇编未恢复此泛型的源码类型名，故不命名。|
|`0x10024799c mov x19,x21`; `0x1002479a0 cbz x21,0x100247b7c`|Swift throwing ABI 中 error 寄存器 `x21==0` 时走 `0x100247b7c`，即 decode 成功分支。|
|成功分支 `0x100247b7c ldur x0,[x29,#-0x60]`; `0x100247b80 bl swift_bridgeObjectRelease`; `0x100247b84 mov x0,x28`; `0x100247b88 mov x1,x27`; `0x100247b8c bl 0x1000283d0`; `0x100247b98 b 0x1002479c0`|成功 decode 后释放 URL/Data 等临时值，跳回 `0x1002479c0`；该分支没有 `JSONEncoder.encode` 或 `Data.write`，而解码返回的 aggregate 保留在返回寄存器约定中。故它是 cache hit 的“读出并继续使用”路径，而非仅做格式校验后重建。|
|`0x100247950 cbnz x21,0x1002479b0`（读文件失败）与 `0x1002479a0 cbz x21,0x100247b7c`（decode 成功）|读取失败或 decode error 都不会走上述 hit 分支：前者清理后到函数出口，后者经 `0x100247b7c..b98` 转入 `0x1002479c0` 的回退构建路径。|
|回退 `0x1002479c0..a24`：取父 URL、通过 ObjC 调用创建目录；`0x100247a38 cbz w24,0x100247b20`|文件不存在或 decode 失败时转为创建/取得待缓存对象；目录准备失败则将 NSError 转 Swift Error 并抛出。|
|`0x100247a3c..a60` 构造 `JSONEncoder`; `0x100247a64..a90 bl 0x100227910`; `0x100247ad0 bl Foundation.JSONEncoder.encode`; `0x100247af0 cbnz x19,0x100247b40`; `0x100247b08 bl Foundation.Data.write(to:options:)`|回退结果会被编码并写回同一 URL，形成 load-or-rebuild cache。|

**结论。** 对该 JSON 文件缓存，读侧不是“仅加速文件存在性检查”：文件存在、Data 读取及 decode 成功后直接沿成功返回控制流使用已解码值；文件缺失或 decode 失败才走构建/encode/write。因此它可以恢复持久化对象，而不仅是写缓存。

### 5. 该 JSON cache 与 `v41-txt-chapter-sequences-` 仍没有可证明的同一性

|地址 / 指令原文|中文解释|
|---|---|
|`0x10022f860..0x10022f87c`：append 原文 `v41-txt-chapter-sequences-`；`0x10022f908..920` append `-indent`；`0x10022f984..990` append `x`；`0x10022f9c0..9dc` append `-paragraph`|`0x10022f824` 的确生成章节序列 key。|
|`0x100244d1c sub x20,x29,#0xe0`; `0x100244d20 bl 0x10022f824`; `0x100244d24 str x0,[x19,#0xf0]`; `0x100244d28 str x1,[x19,#0x90]`|该 key 在已定位调用者中被存进对象的两个 String word 槽。|
|`0x10022660c..624` 为 `.json` 字符串/URL 组装，随后 `0x100226634 bl 0x100247840`|已定位 JSON cache 的 URL 来自另一调用链；现有寄存器数据流没有把 `0x10022f824` 的 x0/x1 接到此 filename/URL 参数。|

**结论。** “`v41-txt-chapter-sequences-` 的 JSON 文件读侧”在本轮仍为**未证实**；已证实的是另一条 load-or-rebuild JSON cache 实际使用解码结果。不得将两者合并为同一缓存。

## 未证实

1. **`TextBlock.type` 数值→case 名表未证实。** 已搜索范围：`TextBlock` descriptor `0x1009d8ecc` / fieldmd `0x100aa5114`、邻近 enum descriptor `0x1009d90fc` / fieldmd `0x100aa5474`、`TextBlock.encode(to:)@0x1001ae860`、type 数值写入 `0x10022c934..c960` 与最终构造 `0x100242f70..f78`。结果仅恢复 `BlockType.chapter/autoBlock`，未出现 `TextBlock.type` 的 enum typeref、switch jump table 或 tag 名表。
2. **`BlockType.chapter/autoBlock` 不能映射给任何 `TextBlock.type` 数值。** 两个 nominal descriptor 独立；当前没有交叉引用把 `TextBlock.type` 的 byte load/store 送入 `BlockType` witness 或 case switch。
3. **`0x100241fb0` 三个调用者中 x0/x1/x2 的源码字段名未证实。** 本报告只陈述可见索引/容器/栈上下文及分支后果，不命名为“章节号”“段落号”等。
4. **二次筛选各差值的业务量纲未证实。** 指令证明 7、`0x12b` 与 `min/3` 比例门，未证明是字符数、UTF-16 offset、行数、像素或其它单位。
5. **`0x100247840` 解码的泛型类型名未证实。** `0x100247978 bl 0x10024bcbc` 提供 decode 类型参数，但本轮未将返回 metadata 恢复成源码类型，不能宣称它是 `[TextBlock]`、章节序列或 `CachedTextBlocks`。
6. **`v41-txt-chapter-sequences-` 是否命中/恢复该 JSON cache 未证实。** 需要从 `0x100244d24/[x19,#0xf0]`、`0x100244d28/[x19,#0x90]` 的读点，或从 `0x10022f824` 返回值，取得到 URL filename 与 `0x100247840` 实参的连续寄存器数据流；当前没有此边。
7. **R5/R6/R7 的既有拒绝/分类后果与本次三处连续性谓词没有已证实的直接调用边。** 两组逻辑同属 TXT 识别簇，但现有代码切片未给出“R5/R6/R7 命中必然改变此三谓词实参或结果”的数据流，不能合并成一条规则。

## 证据索引

|主题|关键地址|原始指令/字节锚点|可复核结论|
|---|---|---|---|
|BlockType 元数据|`0x100ac53b4`, `0x1009d90fc`, `0x100aa5474`|`fields: chapter, autoBlock`；field count `02 00 00 00`|仅 BlockType 的两 case 名已证。|
|TextBlock 元数据|`0x100ac536c`, `0x1009d8ecc`, `0x100aa5114`|`fields: ... type ...`；field count `09 00 00 00`|TextBlock 含 type 字段，不证明其类型是 BlockType。|
|TextBlock.type 编码|`0x1001aea50..a88`|`ldrb w8,[x24,x8]`|type 以 byte 读取编码。|
|数值候选优先级|`0x10022c934..c960`|`mov #9/#7/#8` + `csel`|可见数值而无 case 名。|
|caller 1|`0x10024247c..0x100242488`, `0x10024248c`, `0x100242524..560`|`bl 0x100241fb0`; `tbz`; count++/`madd #0x38`|谓词成功才可能通过后续门追加候选。|
|caller 2/3 OR|`0x1002426c8..6ec`, `0x1002426f0`, `0x100242838..858`|`tbnz` 短路；`tbz` 拒绝|第二或第三为真才继续；皆假清理并跳过追加。|
|小距离门|`0x1002426f8..704`|`subs`; `cmp #7`; `b.gt`|差值 `<=7` 直接进入追加。|
|大距离绝对门|`0x100242794..7c4`|`cmp #0x12b; b.le`; `cmp #7; b.le`; `cmp #0x12b; b.le`|三个严格下界，不满足转拒绝块。|
|比例门|`0x1002427c8..7f0`|`csel min`; `smulh` 除 3；`csel max`; `cmp`; `b.lo`|按机器实现比较 `floor(min/3)` 与 max。|
|JSON 文件读|`0x100226624..634`, `0x100247918..9a0`|`bl 0x100247840`; `Data.contentsOf`; `JSONDecoder.decode`; `cbz x21,0x100247b7c`|存在并可 decode 时走 cache-hit 成功分支。|
|JSON 回退写|`0x1002479c0..a24`, `0x100247ad0`, `0x100247b08`|目录准备；`JSONEncoder.encode`; `Data.write`|miss/decode error 后重建和写回。|
|sequence key|`0x10022f860..f9f0`, `0x100244d20..d28`|前缀 append；`str x0,[x19,#0xf0]`/`str x1,[x19,#0x90]`|key 已生成/保存；未接到 JSON URL。|

## 可直接实现的部分

以下伪代码只复现已证实的控制流和数值门；字段/容器名称均是实现侧名称，不反推原始源码名。

```swift
// 0x1002426d4 / 0x1002426e8 的可见短路结构。
// predicate 的内部实参与业务单位尚未恢复。
let acceptedByContinuity = predicate(indexMinus2, candidates, context)
                        || predicate(alternateIndex, candidates, context)
if !acceptedByContinuity {
    destroyWorkingCandidate()
    continue                 // 0x100242838..858 回循环
}

let d = valueA - valueB      // 0x1002426f8
if d <= 7 {                  // cmp #7; b.gt 0x100242784
    appendRecord38(record)   // 0x10024272c..75c
} else {
    let a = valueC - valueD  // 0x100242794
    let b = valueE - valueA  // 0x1002427a8
    let c = valueF - valueC  // 0x1002427b8
    guard a > 0x12b, b > 7, c > 0x12b else {
        destroyWorkingCandidate()
        continue             // 0x100242840
    }

    // 保留机器级比较，勿替换为臆测出的“合理比例”。
    let lo = min(c, a)       // 0x1002427c8..7cc
    let hi = max(c, a)       // 0x1002427e4..7e8
    guard lo / 3 >= hi else {
        destroyWorkingCandidate()
        continue
    }
    appendRecord38(record)   // 0x1002427f4..834
}
```

JSON cache 的可直接实现边界：

```swift
// 0x100247840 的控制流，不给 decode 类型臆造名字。
func loadOrRebuild<T: Codable>(url: URL, rebuild: () throws -> T) throws -> T {
    if fileExists(url.path),
       let data = try? Data(contentsOf: url),
       let cached = try? JSONDecoder().decode(T.self, from: data) {
        return cached          // 0x1002479a0 -> 0x100247b7c
    }
    try createParentDirectory(url)
    let value = try rebuild()
    try JSONEncoder().encode(value).write(to: url, options: .atomic)
    return value
}
```

实现注意：上例表达的是 `0x100247840` 已闭合的 load-or-rebuild 语义，不应把 URL/key 命名为 `v41-txt-chapter-sequences-`，也不应把 `T` 擅自固定为 `TextBlock` 或章节序列。
