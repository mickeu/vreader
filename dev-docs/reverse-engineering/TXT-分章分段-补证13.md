# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 13

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；地址均为 Mach-O vaddr。本轮在补证 12 的基础上，重新追踪 `0x10022b890` 的返回值消费、R3 的真实读取链、章节序列键的两处调用，并校验 `TextBlock` 反射元数据。严格以指令为准。

## 一、结论：0x10022b890 的输出已被实际消费为候选章节块的“行内分段”筛选结果

### 1. 调用者取得投影数组，并以其 count 决定是否继续拆分

**事实。** `0x100243214` 调用 `0x10022b890` 后，立即把返回对象保存在 `x28`、读取 `[x0,#0x10]` 为 `x21`，零 count 直接跳过后续处理：

```asm
0x10024320c  mov x0,x23
0x100243210  mov x1,x25
0x100243214  bl  0x10022b890
0x100243218  mov x28,x0
0x10024321c  ldr x21,[x0,#0x10]
0x100243220  mov x20,x23
0x100243224  cbz x21,0x100243344
```

中文解释：`0x10022b890` 不是死代码或仅作日志；其 Swift 数组式返回对象的 count 为零时，调用者释放 `x28` 后走 `0x100243344..0x10024335c`，不执行后续候选片段处理。

### 2. 非空输出的每一个元素被复制为 0x38 字节候选记录，并进入文本非空筛选

**事实。** 非零 count 后，调用者从返回数组首元素（数组元素区起点 `[x28,#0x20]`）取三组字，并分配 0x38 字节对象：

```asm
0x10024322c  ldp x20,x19,[x28,#0x20]
0x100243230  ldr x23,[x28,#0x30]
...
0x10024326c  mov w1,#0x38
0x100243270  mov w2,#7
0x100243274  bl  swift_allocObject
0x100243280  ldr q0,[x8,#0x200]
0x100243284  str q0,[x0,#0x10]
0x100243284  stp x20,x19,[x0,#0x20]
0x100243290  str x23,[x0,#0x30]
```

接着代码调用 `CharacterSet.whitespacesAndNewlines` 与其 inverted 集合，并通过函数指针处理候选文本；计数为 1 时（`x21-1 == 0`）在 `0x1002432f4..0x100243318` 释放临时对象，之后比较原投影数组 count 是否小于 3：

```asm
0x10024329c  ... CharacterSet.whitespacesAndNewlines
0x1002432ac  ... CharacterSet.inverted
0x1002432c8  blr x8
0x1002432cc  subs x8,x21,#1
0x1002432e0  b.ne 0x100243360
...
0x100243328  cmp x19,#3
0x10024332c  b.hs 0x1002434ac
```

中文解释：投影的元素先成为 0x38 字节工作候选，并经过“是否包含非空白字符”的筛选路径；并且 count `<3` 与 `>=3` 进入不同后续路径。**这闭合了“投影复制链会影响章节块候选筛选”的实际效果。**

### 3. 仍不能把 type 9/7/8 直接等同于该投影输出的分支类型

**未证实。** 在当前调用边中，`0x10022b890` 的入参仅为 `x0=x23,x1=x25`（一对 Swift String 值），而 type 选择寄存器/字段的直接生成在函数内部 `0x10022c934..0x10022c960`。尚未取得调用者把 `type=7/8/9` 作为投影元素字段传入的指令。因此“type 9/7/8 的某一路必定对应投影数组中某一种固定 flag 组合”不可作为事实。

## 二、七规则补证：R3 已闭合到执行读取；R5/R6/R7 仍未证实读取点

### 1. R3（带“第…章回节”的连字符标题）确实在同一识别函数执行

R3 初始化和全局槽写入（补证 12 已列）为 `0x100b752a0`。本轮取得其实际读取及匹配调用：

```asm
0x10022ca64  adrp x8,0x100b75000
0x10022ca68  ldr x20,[x8,#0x2a0]       ; [0x100b752a0]，R3 receiver
0x10022ca6c  mov x0,x26
0x10022ca70  mov x23,x21
0x10022ca74  mov x1,x21
0x10022ca78  bl Foundation...bridgeToObjectiveC... ; String -> NSString
```

R3 原 pattern 字节串起始于 `0x1009bb360`：

```text
^.{1,60}[-－—]第\s*([0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+)\s*[章回节].*$
```

其调用继续在 `0x10022ca80` 后，从集合取 range/参数并汇聚到 `0x10022cc50`；该路径与 R3 槽读取处于同一控制流块。故可确定：**R3 不只是被初始化；它是 TXT 分章识别函数 `0x10022b890` 内实际读取、用于后续候选处理的正则。**

### 2. R3 的触发前置条件是 a8=0、且 e8 位 0 为 1

```asm
0x10022ca24  ldr w8,[x19,#0xa8]
0x10022ca28  cbz w8,0x10022ca44
...
0x10022ca4c  ldr w8,[x19,#0xe8]
0x10022ca50  tbz w8,#0,0x10022cc34
0x10022ca64  ldr x20,[x8,#0x2a0]        ; R3
```

中文解释：R3 路径仅在 a8 为零并且 `e8 & 1 != 0` 时进入。`e8` 的业务语义、本位是否为“允许 R3 规则”的配置，尚未从字段描述符闭合，故不能命名该 bit。

### 3. R1/R2/R4/R3 与记录 type 的可证实关系表

|规则|全局槽|读取/命中标记|与 type 的可证实关系|
|---|---|---|---|
|R1 `章节编号...`|`0x100b75290`|`d0=1`（补证12）|`0x10022c954..c960`：d0 非零覆盖为 `w22=8`。|
|R2 `^作品...内容$`|`0x100b75298`|`b0=1`（补证12）|`0x10022c944..c950`：b0 非零覆盖为 7，但 d0 再覆盖为 8。|
|R4 分类斜杠行|`0x100b752a8`|`a8=1`（补证12）|`0x10022c934..c940`：a8 非零选择 9；R2/R1 可覆盖。|
|R3 `...-第...章回节`|`0x100b752a0`|本轮证实读取和后续候选路径|没有发现直接 `str` 到 a8/b0/d0 或 `mov w22,#常数` 的边；**type 映射未证实**。|
|R5 数字段范围|`0x100b752b0`|未证实读取点|未证实。|
|R6 数字量词行|`0x100b752b8`|未证实读取点|未证实。|
|R7|`0x100b752c0`|未证实读取点|未证实。|

### 4. R7 pattern 文本修正：此前“31 字节 pattern”结论错误

**事实修正。** `0x1009b9e10` 的首个 NUL 前只有单字节 `0x74`（ASCII `t`），其后是零填充和别的字符串：

```text
0x1009b9e10: 74 00 00 00 ... 63 68 61 70 74 65 72 53 74 61 72 74 4f 66 66 73 65 74 ...
```

而 initializer `0x10022e854..0x10022e860` 传给 `initWithPattern:` 的 Swift String length 是 `0x1f`：

```asm
0x10022e854  orr x1,x19,#0x8000000000000000
0x10022e858  mov x0,#0x1f
0x10022e85c  movk x0,#0x1000,lsl #48
0x10022e868  bl 0x100231f10
```

所以不能把 `0x1009b9e10` 简单当成一个 NUL 终止 C 字符串来还原 R7 文本；此前“直接字节提取长度 31”的表述撤回。R7 的实际 Swift 小字符串/跨边界取值仍**未证实**，需要以 `x19=0x1009b9df0`（`0x1009ba e10 - 0x20`）的 31 字节 Swift 字符串存储语义继续解码。

## 三、`v41-txt-chapter-sequences-`：key 组成与第二调用者已补闭；读/写媒介仍未证实

### 1. key 的完整、可证实拼接字段顺序

`0x10022f824` 的输入是指向至少 `0x48` 字节结构的 `x20`；它按如下顺序 append：

```asm
0x10022f860..f87c  append "v41-txt-chapter-sequences-"
0x10022f880          ldr d0,[x19]          ; 写入流
0x10022f8b4          ldp x0,x1,[x19,#8]    ; append
0x10022f8d0          ldr d0,[x19,#0x18]    ; 写入流
0x10022f8f4          ldr d0,[x19,#0x20]    ; 写入流
0x10022f908..f920    append "-indent"
0x10022f924          ldr d0,[x19,#0x28]    ; 写入流
0x10022f948          ldr x8,[x19,#0x30]    ; CustomStringConvertible.description 后 append
0x10022f984..f990    append "x"
0x10022f994          ldr x8,[x19,#0x38]    ; description 后 append
0x10022f9c0..f9dc    append "-paragraph"
0x10022f9e0          ldr d0,[x19,#0x40]    ; 写入流
```

中文解释：此前仅知前缀；现在已能确认 key 包含 `-indent`、一个 `x` 分隔的两个 description 值、`-paragraph` 和最后字段。各数值字段的源码属性名尚未由 descriptor 对应，不能擅自命名。

### 2. 第二调用点属于另一配置/状态结构，而非读侧

第二处 direct call：

```asm
0x10038ac38  add x20,sp,#0x38
0x10038ac3c  bl  0x10022f824
0x10038ac40  mov x22,x0
0x10038ac44  mov x23,x1
```

返回 key 紧接着被拼接更多后缀，而不是作为 decoder/defaults 参数：

```asm
0x10038ac6c  stp x22,x23,[sp,#0x28]
0x10038ac74  mov w0,#0x2d ; '-'
0x10038ac7c  bl append
0x10038ac80..ac9c  append 常量（反汇编注释给出 `-content`）
0x10038ad24..ad38  append `-block`
```

中文解释：`0x10038ac3c` 是该函数的**第二个 key 生成/扩展使用者**。直到 `0x10038ae14 ret`，所见操作均为 `append`、`State.wrappedValue`、`CustomStringConvertible.description` 和 bridge/release，未出现 `JSONDecoder.decode`、`Data(contentsOf:)`、`UserDefaults object/ set` 或 `Data.write` 调用。因此它不是已证实的读取/解码侧。

### 3. `0x100244d24` 的保存仍仅能证明缓存 key 字段

```asm
0x100244d20  bl  0x10022f824
0x100244d24  str x0,[x19,#0xf0]
0x100244d28  str x1,[x19,#0x90]
```

结论：键值生成、保存和第二处扩展调用均已证实；**该 key 的持久化后端、读取时机、是否命中章节序列缓存仍未证实。**

## 四、TextBlock 元数据、当前边界与下一步

### 1. `TextBlock.type` 只是字段名；源码 enum case 名未恢复

`meta_all.json` 中 `TextBlock` nominal metadata（ptr `0x100ac536c`、desc `0x1009d8ecc`）列出的字段原文为：

```text
id, bookId, title, startOffset, endOffset, index, type,
chapterStartOffset, continuesParagraph
```

相邻独立 nominal type `BlockType`（ptr `0x100ac53b4`、desc `0x1009d90fc`）字段为：

```text
chapter, autoBlock
```

中文解释：这证明 `TextBlock` 确有 `type`、`chapterStartOffset`、`continuesParagraph` 三个字段，也证明 `BlockType` 是另一个声明；但 metadata 没有给出 `TextBlock.type` 的 enum declaration/case 名。故不得将 `BlockType.chapter/autoBlock` 当作 `TextBlock.type=7/8/9` 的名称。

### 2. 可实现的局部伪代码（仅已证实控制流）

```c
Array<Projection> p = projectLine(inputString); // 0x10022b890
if (p.count != 0) {
    for (Projection e : p) {
        Candidate38 tmp = copyTo38ByteObject(e);
        // 使用 whitespacesAndNewlines 的 inverted 集合筛除/处理空白候选
    }
    if (p.count >= 3) goto alternate_path;
}
```

以及优先级：

```c
int t = default_w24;
if (ctx.a8 != 0) t = 9;
if (ctx.b0 != 0) t = 7;
if (ctx.d0 != 0) t = 8;
```

依据是 `0x10022c934..0x10022c960` 的三个 `csel`；`default_w24` 在该片段外初始化，具体默认数值本轮未证实。

### 3. 待验证项与建议

1. 从 `0x10022cc50` 继续完整反汇编，找 R3 `NSTextCheckingResult` 的 nil/非 nil 分支及是否写独立 flag，补 R3 到最终 type/候选字段的闭环。
2. 以 ADRP+LDR 指令编码而非 64 位绝对地址搜索 R5/R6/R7 槽，分别找 `0x100b752b0/b8/c0` 的读取点；本轮仅确认 R3。
3. 从 `[x19,#0xf0]/[x19,#0x90]` 所属对象的所有 offset access 追到 `Data.write`、decoder 或 defaults API，才可宣称 chapter-sequences 的读写后端。
4. 若可取得 Swift reflection strings、interface 或运行时镜像，继续恢复 `TextBlock.type` 的真实 enum 类型；当前 metadata 只足以恢复字段，不能恢复 case 名。
