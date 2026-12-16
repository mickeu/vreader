# TXT 章节识别补证 4（arm64 / txt-reader 1.2.10）

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`；全部地址是 Mach-O vaddr（`0x100000000+fileoff`）。本报告只把指令和可追踪的数据流能证明的内容写为事实；不能从静态数据闭合的点明确标作“未证实”。已按《TXT-分章分段-补证7》纠正：初筛临时 record 的 `type=3` 写在 `record+0x40`，不是 `+0x30`。

## 一、识别命中到 `TextBlock`：调用链、字段写入与 title

### 1. 调用链已闭合到 `TextBlock` 的实际分配/逐字段初始化

**结论。** `0x10022b890` 的返回 `x21` 不是最终 `TextBlock` 数组；它被 `0x100243054` 接收并逐项转换为 `TextBlock`。可确认链为：

```text
0x100243054
  └─ 0x100243214 bl 0x10022b890       // 初筛函数
       └─ 0x10022df24 mov x0,x21; ret // 返回初筛数组
  └─ 0x10024321c ldr x21,[x0,#0x10]  // 读初筛数组 count
  └─ 0x10024322c ldp x20,x19,[x28,#0x20]
     0x100243230 ldr x23,[x28,#0x30] // 取初筛数组的首个三字字段
  └─ 0x100243274 swift_allocObject(size=0x38,align=7)
  └─ 0x100243284 stp x20,x19,[x0,#0x20]; 0x100243290 str x23,[x0,#0x30]
     // 包装初筛数组/其类型元数据，供后续索引
  └─ 0x1002434d4 ldr x19,[x0,#0x30]  // 遍历该包装对象的 count
  └─ 0x1002434ec bl 0x1001b975c      // 分配循环输出 Array 存储
  └─ 0x100242e68 bl 0x100242974      // 对每段计算分段末点/边界
  └─ 0x100242e70..f78                 // 每轮直接初始化一个对象
  └─ 0x100242f7c..fc8                 // append 到结果 Array
```

**依据与解释。** `0x10022b890` 尾部确为 `0x10022df24 mov x0,x21; 0x10022df44 ret`。caller 的 `0x100243214 bl 0x10022b890; 0x100243218 mov x28,x0; 0x10024321c ldr x21,[x0,#0x10]` 直接读取返回 Array 的 count。随后 `0x1002434d4 ldr x19,[x0,#0x30]` 进入逐项生成；在 `0x100242e50..0x10024304c` 的循环里创建对象并追加。因此“识别返回数组被 caller 消费来生成对象数组”已证实。

### 2. 最终对象确为 fieldmd 所列 `TextBlock`，且每轮设置其全部九个字段

**结论。** `0x100242e70` 起建立的是 `TextBlock` 实例；它的字段偏移由 `TextBlock.encode(to:)`（`0x1001ae860`）与初始化写入点交叉闭合。最终对象布局/写值如下；字段名来自题给 `fieldmd.txt`，偏移由同一 metadata 的 runtime offset load 取得。

|`TextBlock` 字段|运行时 offset 的取法|构造写入（`0x100242e70..f78`）|已证实值来源|
|---|---|---|---|
|`id`|`0x100242f18 ldrsw x8,[x21,#0x14]`|`0x100242f1c..f28` 间接 `blr x23` 写 UUID|新 UUID：`0x100242e70..e8c` 取 `Foundation.UUID` value witness，`x0=x24`（分配对象）|
|`bookId`|`0x100242f2c ldrsw x8,[x21,#0x18]`|`0x100242f30..f34 stp x20,x25,[x8]`|caller 入参双字：`0x100242e58 ldp x0,x1,[x29,#-0x90]` 经 `0x100242974` 返回 `x20/x25`；**其上游字段名/值未证实**|
|`title`|`0x100242f3c ldrsw x8,[x21,#0x1c]`|`0x100242f40 str x22,[x28,x8]`|`x22` 是循环前的 `x22`（`0x100242e2c mov x22,0`，每轮 `0x100242fd0 ldr x22,[x19,x8]` 更新）。它作为第 4 个参数 `x3=x22` 传给 `0x100242974`（`0x100242e60`），但该 helper 返回给此写点的完整 String 数据流未闭合。|
|`startOffset`|`0x100242f44 ldrsw x8,[x21,#0x20]`|`0x100242f48 str x19,[x28,x8]`|`x19=0x100242e68` 调用 `0x100242974` 的返回值；该 helper 以输入数组 `x2` 的 `+0x10` 比较 `x4`（`0x1002429e0..9e8`），并搜索字符边界。故是该 helper 计算出的整数；它究竟是 UTF-16/UTF-8/字符索引，静态证据未证实。|
|`endOffset`|`0x100242f4c ldrsw x8,[x21,#0x24]`|`0x100242f50 str x9,[x28,x8]`|当前循环上界：`0x100242ea4 ldr x8,[x25,#0x10]; 0x100242eac add x8,x8,#1`，再由 `0x100242f38 ldp x9,x25,[x29,#-0x78]` 取回；即 `x25` 的原 `+0x10` 值。精确业务单位未证实。|
|`index`|`0x100242f54 ldrsw x8,[x21,#0x28]`|`0x100242f58..f5c strb w9,[x28,x8]`，`w9=1`|每轮固定写 1。若 fieldmd 的 `index` 类型/语义与此存在冲突，应以 metadata 和运行时类型再核；本轮只证实写入字节 1。|
|`type`|`0x100242f70 ldrsw x8,[x21,#0x30]`|`0x100242f74..f78 strb w9,[x28,x8]`，`w9=2`|每轮固定写 2。**这不是初筛 record 的 `+0x40=3`。**|
|`chapterStartOffset`|`0x100242f60 ldrsw x8,[x21,#0x2c]`|`0x100242f64..f6c str xzr,[x8]; strb w9,[x8,#8]`，`w9=1`|Swift Optional<Int> 的 nil 表示：payload 0、tag 1。|
|`continuesParagraph`|同表最后字段（编码验证见下）|本构造路径只见上述 `type=2` 后直接 append；此循环内写入点**未证实**|不能以“未看到”推出默认值。|

**`TextBlock` 身份的独立核验。** `0x1001ae860` 是 fieldmd 已标出的 `TextBlock.encode(to:)`。它按 metadata 偏移顺序读取并编码字段：

* `0x1001ae968 ldrsw x8,[x0,#0x14]`、`0x1001ae974 add x0,x24,x8`，编码 key 1；
* `0x1001ae99c ldrsw x8,[x25,#0x18]`，随后 `ldp x0,x1,[x8]`，编码 key 2；
* `0x1001ae9cc ldrsw x8,[x25,#0x1c]; ldr x0,[x24,x8]`，key 3；
* `0x1001ae9f8 / ea24 / ea50` 依序读取 `+0x20/+0x24/+0x28`，key 4/5/6；
* `0x1001aea94..eabc` 读取 `+0x2c` 处 payload+tag，以 `encodeIfPresent` 编码 key 7；
* `0x1001aeac8..eae8` 读取 `+0x30` byte，编码 key 8。

所以这不是相似形态的匿名对象：其字段顺序/类型与 `TextBlock` 的编码函数一致。

### 3. title 的最终来源：**未证实，不能写为 regex group 或整行**

**已证实的边界。** 初筛规则命中后，type=3 临时 record 在 `0x10022c800..c818` 只写：

```asm
0x10022c804  madd x8,x26,x9,x8       ; 0x38 stride record
0x10022c808  stp x20,x28,[x8,#0x20]  ; trim 后 Swift String
0x10022c80c  ldr x9,[x19,#0xb8]
0x10022c810  stp x9,x10,[x8,#0x30]
0x10022c814  mov w9,#3
0x10022c818  strb w9,[x8,#0x40]
```

而最终 `TextBlock.title` 写入是 `0x100242f3c..f40` 的 `str x22,[x28,x8]`。本轮反汇编 `0x10022b890..0x10022df44`、`0x100243054` 与构造循环，未得到从 `NSTextCheckingResult` 的指定 group（或 record `+0x20` 的整行）到该 `x22` 的可连续追踪链。故：

* “title 是整行”——**未证实**；
* “title 是规则 1 `(.*)` 的尾部捕获组”——**未证实**；
* “title 是 group 1”——**未证实**。

这三个结论都不能替代上述已证实的“`TextBlock.title` 在 `0x100242f40` 由 `x22` 写入”。

### 4. 附加：识别函数返回 `x21` 在 `0x100243054` 的用途

**结论。** 返回数组用于两个分支：非空时在 `0x10024322c..248` 提取/桥接其开头字段，再构造包装对象；之后在 `0x1002434d4` 的 count 驱动循环中，产出一个 `TextBlock` Array 并于 `0x100243724` 以 `x0=x23` 返回。`0x1002436a0..724` 是 `count<1` 或 title-trim 为空时的备用结果返回路径，不能把它误读为 `TextBlock` 构造路径。

## 二、Rule 字段、kind 及 12 条规则的可证实语义

### 1. `Rule+0x10`：应用重定位视角复核结果

**结论：未定位读取；语义未证实。** 应用 relocs（`r2 -e bin.relocs.apply=true`）重看构造与消费后，rule-loop 的 base 明确是：

```asm
0x10022c2f4  add  x8,x8,x24,lsl #5
0x10022c2f8  ldrb w27,[x8]          ; Rule+0x00 kind
0x10022c2fc  ldp  x9,x23,[x8,#8]    ; Rule+0x08 regex, Rule+0x10 flagA
0x10022c300  ldrb w25,[x8,#0x18]    ; flagB
0x10022c390  tbz  w25,#0,0x10022c3fc
```

这里 `ldp` 确实把 `Rule+0x10` 装入 `x23`；但从 `0x10022c2fc` 往后，`x23` 参与 Swift/ObjC 临时对象与调用保存，**本轮没有得到一条以该值作条件、参数或写入的可证实 use**。因此不能再写“未读”：硬事实是**与 regex 指针共同被 `ldp` load**；但“flagA 被业务读取/它等于 enabled/heading”仍均未证实。

构建侧值也需纠正旧表：前十条的 `+0x10=1`，最后两条 `+0x10=0`；如 `0x10022e0ec mov w22,1; 0x10022e0f0 stp x0,x22,[x19,#0x28]`，与 `0x10022e464..e468 stp x0,xzr,[x19,#0x168]`。该字段的真实类型（Bool/Int/enum）未证实。

### 2. kind 0/1/4/5/6/7/10：只有“共享非 2/3 路径”是事实

**事实。** kind 取自 `0x10022c2f8 ldrb w27,[x8]`；规则消费中独立比较只有：

```asm
0x10022c3a8  cmp w22,#2; b.ne 0x10022c470
0x10022c47c  cmp w22,#3; b.ne 0x10022c6fc
0x10022c6f4  cmp w22,#3; b.eq 0x10022c484
```

kind=2 有 match-count/group-2 选择；kind=3 构造 `^\\p{Han}` 再检验首位（`0x10022c540..c5a4`）。**kind 0/1/4/5/6/7/10 在该循环没有独立分支，均共享“非2、非3”处理。** 不能把正则表的自然语言形状提升为 kind 的已证实 enum 名。

### 3. 规则表与文字模式：能确认“哪一 rule 匹配哪一形式”，不能确认 kind 名

下表是构建常量/`strb kind` 的事实归类（regex 原文已在主报告列全）：

|kind|规则序号|正则的可读匹配形式|证据|
|---:|---:|---|---|
|0|1|`第N章/回/节/小节`，尾部 `(.*)`|`0x10022e0e8 strb wzr,[...+0x20]`；字符串拼接至 `)(.*)$`|
|1|2|`Chapter N`（罗马数/全半角数字）|`0x10022e124 strb w22,[...+0x40]`|
|2|3|`第N卷/部/集` 或 `卷/部/集 N`|`0x10022e1f8 mov w8,2; 0x10022e1fc strb w8`|
|5|4、5|括号包围的卷部集号；`N | 标题`|`0x10022e244 mov w26,5`、`0x10022e2ec strb w26`|
|7|6|数字范围/连号（如 N-M）|`0x10022e328 mov w8,7; strb w8`|
|3|7、8|阿拉伯编号+分隔/汉字后续；中文数字编号+分隔标题|`0x10022e368 mov w22,3`；第8条未重置 w22，`0x10022e3a8 strb w22`|
|4|9、10|独立数字行；星号/五角星引导行|`0x10022e3e4 mov w22,4`；第10条沿用并 `0x10022e424 strb w22`|
|6|11|星号/五角星引导行（同 regex），且 flagB=1、flagA=0|`0x10022e460 mov w8,6; 0x10022e464 strb w8; 0x10022e468 stp x0,xzr; 0x10022e46c strb w22`|
|10|12|番外、序章、楔子、序言、引子、前言、后记、尾声、终章、大结局、序等|`0x10022e49c mov w8,10; 0x10022e4a0 strb w8; 0x10022e4ac strb w8`|

**边界。** 表中“卷部集/Chapter/星号/番外”等是正则字面所匹配的文本形态；“kind 5=括号标题”“kind 6=星号标题”之类 enum 语义未证实。尤其 kind 4 与 kind 6 都可覆盖不同星号/编号表现，却没有可见独立 kind 分支。

## 三、第二组 regex、`bb2e0`/`b751b8` 与 sequence 校验

### 1. `0x10022e4f4` 后不是数组表，而是 7 个单独的懒初始化 regex 单例

**结论。** 每个函数都 `objc_allocWithZone` → 调 `0x100231f10` 编译正则 → `str x0` 写各自全局槽；它们不是以 0x20 stride 消费的 Rule array。首/末项目的机器码样式例如：

```asm
0x10022e7b0  adrp x8,0x1009bb000
0x10022e7b4  add  x8,x8,#0x2e0       ; 0x1009bb2e0
...
0x10022e7e0  bl   0x100231f10
0x10022e7e8  adrp x8,0x100b75000
0x10022e7ec  str  x0,[x8,#0x2b8]     ; 0x100b752b8
```

7 项及槽：

|初始化函数|常量/概况|槽|
|---|---|---|
|`0x10022e4f4`|`章节编号\s*[:：]\s*[0-9]+\s*$`|`0x100b75290`|
|`0x10022e57c`|`^作品...内容$`|`0x100b75298`|
|`0x10022e604`|`0x1009bb360`（长度 0x8b）|`0x100b752a0`|
|`0x10022e68c`|分类目录形 `^(?:耽美|言情|同人|原创)[/／]...`|`0x100b752a8`|
|`0x10022e714`|另一独立常量正则|`0x100b752b0`|
|`0x10022e79c`|数量/日期/单位行：`^[0-9０-９]+(?:年|月|日|个人|名|位|岁|点|分钟|秒|元|米|斤|次|遍|天)...`|`0x100b752b8`|
|`0x10022e824`|`^[0-9０-９]{1,5}、\s*\p{Han}`|`0x100b752c0`|

**用途结论。** 没有找到任一槽的可靠消费者；所以它们可以严格称作“文本过滤/分类候选 regex 单例”，但“用于作品名/作者名解析”**未证实**。

### 2. `0x1009bb2e0` 与 `0x100b751b8`：已修正槽地址混淆

**事实。** `0x1009bb2e0` 的编译结果写的是 **`0x100b752b8`**（见上节 `0x10022e7e8..e7ec`），并非 `0x100b751b8`。`0x100b751b8` 的原始 32 bytes 为：

```text
0x100b751b8: dc a6 20 00 00 00 70 00 00 00 00 00 00 00 00 00
             00 00 00 00 00 00 00 00 00 40 00 00 00 00 00 00
```

首 qword=`0x007000000020a6dc`，非 ObjC/NSRegularExpression 指针的已证实写入目标；本轮未发现对该槽的 load/store 消费者。因此“`0x100b751b8` 初始值为 enum-tag wrapper”与 `bb2e0` regex 无地址关联，**不能作为其消费者或 regex 状态的证据**。该槽自己的类型、初值含义、读写者均**未证实**。

### 3. `0x100241fd0`：独立连续性函数仍无直接 caller；v41 key 也未接上它

**事实。** `0x100241fd0..0x1002420d8` 比较序号数组中相邻项的 `next==current+1`，并检查 0x38-record 的间距；关键指令：

```asm
0x100241fd0  add x11,x1,#0x20
...            // 从 x1 的 0x10-stride 序列读取序号/有效位
0x100242064..080  // 检查 record +0x18 的差阈值 8
0x100242084..098  // 检查 record +0x10 的差阈值 0x12c
0x1002420d0  cset w8,gt
0x1002420d4  mov x0,x8
0x1002420d8  ret
```

对全二进制直接 `B/BL` 目标扫描，未得到 `bl 0x100241fd0`。因此其通过 closure、witness table 或函数指针的间接调用**未排除**，但静态直接 caller **未证实**。

`v41-txt-chapter-sequences-` 仅已闭合为键生成：`0x10022f860 adrp ...; 0x10022f864 add #0xb40` 装载前缀；函数 `0x10022f824..fa10` 返回 Swift String。它的两处直接调用只是 `0x100244d20` 和 `0x10038ac3c`；未出现连接至 `0x100241fd0` 的证据。故“sequence 函数参与该缓存 key 的连续性校验”**未证实**。

## 四、可实现伪代码、结论边界与后续取证

### 1. 已证实的数据流伪代码（只表达证据范围）

```swift
// 0x100243054（参数的精确 Swift 类型未证实）
let preliminary = recognizeTXT(...)       // 0x100243214 -> 0x10022b890, return x21
let n = preliminary.count                 // 0x10024321c
var out: [TextBlock] = []

for ... {                                 // 0x1002434d4 -> 0x100242e50 loop
    let boundary = locateBoundary(...)    // 0x100242e68 -> 0x100242974
    var b = TextBlock()                    // UUID + 9 field stores 0x100242e70..f78
    b.id = UUID()
    b.bookId = valueFromCaller             // value origin beyond caller input not closed
    b.title = x22                          // source not closed: NOT “regex capture”
    b.startOffset = boundary
    b.endOffset = currentUpperBound
    b.index = 1                            // byte store as observed
    b.chapterStartOffset = nil
    b.type = 2                             // byte store as observed
    out.append(b)
}
return out                                 // 0x100243724, x0=x23
```

### 2. 本轮闭合与未证实项

**闭合：** 初筛函数返回数组被 `0x100243054` 消费；后者在循环中实际分配并写入 `TextBlock`；title 的物理写点是 `0x100242f40`；`bb2e0` 被单例初始化为 `0x100b752b8`；`b751b8` 不是该 regex 槽；kind 非 2/3 共享路径；`+0x10` 被 `ldp` 装入但尚未证明有语义 use。

**未证实：**
1. `TextBlock.title` 是整行、group1、还是 `(.*)` group；需从 `x22` 的前驱进一步做 SSA/运行时断点。
2. `TextBlock` 的 `continuesParagraph` 在此构造分支的写入；以及 fieldmd 中 index/type 的静态类型与这里 byte store 的精确关系。
3. `Rule+0x10` 的源码名和业务语义；只能说它随 regex 被 load。
4. 7 个 regex 单例的消费者、是否用于书名/作者解析。
5. `0x100b751b8` 的真实类型/消费者。
6. `0x100241fd0` 的间接调用者及它与 v41 key/缓存值的关系。

### 3. 下一步建议

1. 用 LLDB 在 `0x100242f40` 断下，记录 `x22` 和其定义链；再在 `NSTextCheckingResult rangeAtIndex:`/Swift String slice wrapper 断点比较，闭合 title。
2. 对 `0x100b75290..2c0` 七槽的写后 watchpoint，抓第一次 load 的调用栈，确认分类/书信息用途。
3. 对 `0x100241fd0` 入口设执行断点，记录 LR；这比继续只扫 direct BL 更适合抓 closure/witness 间接调用。
