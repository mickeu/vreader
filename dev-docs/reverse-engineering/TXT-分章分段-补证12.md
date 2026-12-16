# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 12

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；所有地址均为 Mach-O vaddr（`0x100000000 + fileoff`）。本轮依补证 11 的四项待办推进。结论严格区分已由指令闭合的事实和未证实事项。

## 一、a8 / b0 / d0：三个检测器的 selector、接收对象与可命名边界

### 1. 三处 selector 已闭合为同一个 `NSRegularExpression` 匹配 API

**事实：三个给 a8、d0、b0 赋值的 `objc_msgSend` 都装载同一 selector：`firstMatchInString:options:range:`。**

`__objc_selrefs` 槽 `0x100b64eb0` 中的 64 位内容为 `d3 67 ab 00 00 00 10 00`；取低 32 位并复原 Mach-O 基址，得到 `0x100ab67d3`，其 `__objc_methname` 字节串为：

```text
0x100ab67d3: "firstMatchInString:options:range:"
```

三个调用点均使用该槽作为 x1：

```asm
; a8
0x10022bd5c  adrp x8, 0x100b64000
0x10022bd60  ldr  x1, [x8,#0xeb0]       ; [0x100b64eb0]
0x10022bd64  mov  x0, x20
0x10022bd68  mov  x2, x23               ; NSString(line)
0x10022bd6c  mov  x3,#0
0x10022bd70  mov  x4,#0
0x10022bd74  bl   objc_msgSend
0x10022bd90  cbz  x20, 0x10022be30
0x10022bd98  mov  w8,#1
0x10022bd9c  str  w8,[x19,#0xa8]

; d0
0x10022bf24  adrp x8, 0x100b64000
0x10022bf28  ldr  x1,[x8,#0xeb0]
0x10022bf2c  mov  x0,x20
0x10022bf30  mov  x2,x23
0x10022bf3c  bl   objc_msgSend
0x10022bf50  cbz  x20,0x10022bf64
0x10022bf58  mov  w8,#1
0x10022bf5c  str  w8,[x19,#0xd0]

; b0
0x10022bfc4  adrp x8,0x100b64000
0x10022bfc8  ldr  x1,[x8,#0xeb0]
0x10022bfcc  mov  x0,x20
0x10022bfd0  mov  x2,x23
0x10022bfdc  bl   objc_msgSend
0x10022bff0  cbz  x20,0x10022c004
0x10022bff8  mov  w8,#1
0x10022bffc  str  w8,[x19,#0xb0]
```

**中文解释。** `x0` 是由相应全局槽加载的 ObjC 对象，`x2` 是当前 Swift `String` bridge 出来的 `NSString`，`x3/x4` 是 `options=0` 和 `{location=0,length=UTF16View.count}`。返回的 `NSTextCheckingResult *` 是否为 NULL 决定相应 ctx flag。因此 a8/b0/d0 不是空白判断、前缀判断或一般字符串比较本身，而是**三个不同正则实例对当前行作“存在首个匹配”的结果**。

### 2. 接收对象类型已闭合为 `NSRegularExpression`；三项文本类别只可按 pattern 命名，不能凭 flag 数值臆定

初始化器共同使用的 ObjC 类对象来自 `0x100b65f78`，其后调用本地包装 `0x100231f10`；后者以 `initWithPattern:options:error:` 初始化。该 selector 在 `__objc_methname` 为：

```text
0x100ab6cbe: "initWithPattern:options:error:"
```

实证初始化链（以 d0 所用槽为例）：

```asm
0x10022e508  adrp x8,0x1009bb000
0x10022e50c  add  x8,x8,#0x60            ; pattern 0x1009bb060
0x10022e51c  bl   objc_allocWithZone
0x10022e538  bl   0x100231f10             ; initWithPattern:options:error:
0x10022e540  adrp x8,0x100b75000
0x10022e544  str  x0,[x8,#0x290]          ; 0x100b75290
```

并且 d0 调用前从该槽取 receiver：

```asm
0x10022befc  adrp x8,0x100b75000
0x10022bf00  ldr  x20,[x8,#0x290]
```

对应模式为：

```text
0x1009bb060: "章节编号\\s*[:：]\\s*[0-9]+\\s*$"
```

故 **d0 可确定命名为“`章节编号:` / `章节编号：` 加十进制数、位于行尾”的正则命中标志**；不能扩张为所有“标题”或所有“章节号”。

a8 调用前接收对象来自：

```asm
0x10022bd28  adrp x8,0x100b75000
0x10022bd2c  ldr  x20,[x8,#0x2a8]         ; 0x100b752a8
```

该槽由：

```asm
0x10022e6a0  adrp x8,0x1009bb000
0x10022e6a4  add  x8,x8,#0x20
0x10022e6d8  adrp x8,0x100b75000
0x10022e6dc  str  x0,[x8,#0x2a8]
```

初始化，模式为：

```text
0x1009bb020: "^(?:耽美|言情|同人|原创)[/／].+[/／].+$"
```

故 **a8 可确定命名为“以耽美/言情/同人/原创之一开头、以半角或全角斜杠分隔三段以上的分类行”正则命中标志**。

b0 调用前接收对象来自：

```asm
0x10022bf9c  adrp x8,0x100b75000
0x10022bfa0  ldr  x20,[x8,#0x298]         ; 0x100b75298
```

该槽由：

```asm
0x10022e590  adrp x8,0x1009bb000
0x10022e594  add  x8,x8,#0x90
0x10022e5c8  adrp x8,0x100b75000
0x10022e5cc  str  x0,[x8,#0x298]
```

初始化，模式为：

```text
0x1009bb090: "^作品\\s*.{1,160}?[-－—]\\s*\\S.{0,300}?内容\\s*$"
```

故 **b0 可确定命名为“从‘作品’开始、含连字符（半角/全角/破折号）并以‘内容’结尾的行”正则命中标志**。

这也解释前轮已证实的类型优先级：

```asm
0x10022c934  ldr w8,[x19,#0xa8]
0x10022c93c  mov w8,#9
0x10022c944  ldr w9,[x19,#0xb0]
0x10022c94c  mov w9,#7
0x10022c954  ldr w9,[x19,#0xd0]
0x10022c95c  mov w9,#8
```

严格结果仍为 `d0 → type 8`、否则 `b0 → type 7`、否则 `a8 → type 9`。但 `TextBlock.type` 的源码 enum case 名仍**未证实**；这里的模式描述不是 enum case 名。

## 二、`0x10022e4f4` 起的七规则表：pattern—槽—已证实用途

### 1. 七个 lazy initializer 的完整枚举

以下七项均具同一机器级模板：取常量字符串地址 → `objc_allocWithZone` → `0x100231f10` → `str x0,[global slot]`。`x0` 是已初始化的 `NSRegularExpression *`。

|序号|initializer / pattern 地址（原文）|全局槽写入（原文）|模式文本（已证实）|当前能闭合的记录 flag/type 对应|
|---|---|---|---|---|
|R1|`0x10022e4f4`; `0x1009bb060`|`0x10022e544 str x0,[x8,#0x290]` → `0x100b75290`|`章节编号\\s*[:：]\\s*[0-9]+\\s*$`|d0：在 `0x10022bf00 ldr x20,[...#0x290]`、`0x10022bf5c str ...#0xd0` 闭合；随后 d0 非零选 `type=8`。|
|R2|`0x10022e57c`; `0x1009bb090`|`0x10022e5cc str x0,[x8,#0x298]` → `0x100b75298`|`^作品\\s*.{1,160}?[-－—]\\s*\\S.{0,300}?内容\\s*$`|b0：`0x10022bfa0 ldr ...#0x298`、`0x10022bffc str ...#0xb0`；随后 b0 非零选 `type=7`（若 d0=0）。|
|R3|`0x10022e604`; `0x1009bb360`|`0x10022e654 str x0,[x8,#0x2a0]` → `0x100b752a0`|`^.{1,60}[-－—]第\\s*([0-9０-９零〇一二三四五六七八九十百千万两壹贰叁肆伍陆柒捌玖拾佰仟]+)\\s*[章回节].*$`|本轮在 a8/b0/d0 三支及已展开的调用区未取得该槽读取点；与具体 record flag/type 的映射**未证实**。|
|R4|`0x10022e68c`; `0x1009bb020`|`0x10022e6dc str x0,[x8,#0x2a8]` → `0x100b752a8`|`^(?:耽美|言情|同人|原创)[/／].+[/／].+$`|a8：`0x10022bd2c ldr ...#0x2a8`、`0x10022bd9c str ...#0xa8`；随后 a8 非零选 `type=9`（若 b0/d0=0）。|
|R5|`0x10022e714`; `0x1009baf40`|`0x10022e764 str x0,[x8,#0x2b0]` → `0x100b752b0`|`^[0-9０-９]{1,5}(?:[.．、/－—~～至-][0-9０-９]{1,5}){1,4}(?:\\s*(?:全修|合章|合并|修订|重修|章|[（(]).*)?$`|本轮未取得槽读取点；与具体 flag/type 映射**未证实**。|
|R6|`0x10022e79c`; `0x1009bb2e0`|`0x10022e7ec str x0,[x8,#0x2b8]` → `0x100b752b8`|`^[0-9０-９]+(?:年|月|日|个人|名|位|岁|点|分钟|秒|元|米|斤|次|遍|天)(?:\\p{Han}|[0-9０-９]|$)`|本轮未取得槽读取点；与具体 flag/type 映射**未证实**。|
|R7|`0x10022e824`; `0x1009b9e10`|`0x10022e874 str x0,[x8,#0x2c0]` → `0x100b752c0`|该 pattern 的直接字节提取长度为 31；但本轮未完整导出可安全转写的 UTF-8 文本，故文本内容**未证实**。|本轮未取得槽读取点；与具体 flag/type 映射**未证实**。|

### 2. 表的统一类型和初始化事实

`R1` 模板的原始指令已在上一节列出；R2/R3/R4/R5/R6/R7 分别在 `0x10022e5c0 / e648 / e6d4 / e758 / e7e0 / e868` 调 `0x100231f10`，并在 `0x10022e5cc / e654 / e6dc / e764 / e7ec / e874` 写槽。故“七项均为懒初始化的 ObjC 正则单例”是事实。

`0x10022e8ac` 是后续处理 0x38 stride 记录的函数；入口明确读取数组：

```asm
0x10022e8ec  ldr x23,[x27,#0x10]
0x10022e8f0  ldr x26,[x23,#0x10]
0x10022e8f4  cmp x26,#3
```

且上游在 `0x10022d004`、`0x10022d0d0` 直接调用它。因此七规则处于 TXT 识别代码簇，而非 UI 元数据路径。但除 R1/R2/R4 外，“某条规则在 `0x10022e8ac` 内直接消费并写某特定 type/flag”尚没有同一条数据流证据，不能补造逐行映射。

## 三、`0x100241fb0` 三处调用：返回分支到 0x38 记录追加已经闭合

### 1. 三处谓词调用及其短路语义

`0x100241fb0` 是连续性谓词入口。三个 direct call：

```asm
0x100242488  mov x0,#0; mov x1,x20; ldr x2,[sp,#0x30]
0x100242488  bl  0x100241fb0
0x10024248c  tbz w0,#0,0x100242568

0x1002426c8  sub x0,x22,#2; mov x1,x20; ldr x2,[sp,#0x30]
0x1002426d4  bl  0x100241fb0
0x1002426d8  tbnz w0,#0,0x1002426f0

0x1002426dc  mov x0,x28; mov x1,x20; ldr x2,[sp,#0x30]
0x1002426e8  bl  0x100241fb0
0x1002426ec  tbz w0,#0,0x100242838
```

谓词自身的失败快速返回：

```asm
0x100241fd8  ldrb w10,[x12,#8]
0x100241fdc  tbz  w10,#0,0x100241fe8
0x100241fe0  mov  w0,#0
0x100241fe4  ret
```

因此 `0x1002426d4` 成功时跳过第三次调用，直入 `0x1002426f0`；失败才求 `x28` 的谓词，第三次也失败则跳 `0x100242838`。该点调用 `0x100249adc` 释放/清理临时记录后进入 `0x100242840`，最终回到循环，并不执行本轮定位的追加写入。

### 2. 通过谓词后的具体写入：追加一个 0x38 字节记录

当第二或第三次谓词有一个通过，控制流进入 `0x1002426f0`。在差值 `<=7` 时：

```asm
0x1002426f8  subs x8,x28,x8
0x100242700  cmp  x8,#7
0x100242704  b.gt 0x100242784
0x100242720  bl   0x100249adc
0x10024272c  ldp  x27,x8,[x23,#0x10]      ; array count/capacity
0x100242730  add  x26,x27,#1
0x10024273c  str  x26,[x23,#0x10]          ; count++
0x100242740  mov  w8,#0x38
0x100242744  madd x8,x27,x8,x23            ; dst = array + 0x20 + oldCount*0x38
0x100242754  strh w9,[x8,#0x50]
0x100242758  stp  q1,q2,[x8,#0x30]
0x10024275c  str  q0,[x8,#0x20]
```

若差值大于 7，还需经过 `0x100242784..0x1002427f0` 的额外 0x12b、比例/范围条件；通过后走另一份等价的追加写入：

```asm
0x1002427f4  ldp  x28,x8,[x23,#0x10]
0x1002427f8  add  x26,x28,#1
0x100242808  str  x26,[x23,#0x10]
0x100242810  madd x8,x28,#0x38,x23
0x100242818  stp  x9,x27,[x8,#0x20]
0x100242820  stp  x12,x9,[x8,#0x30]
0x10024282c  strh w9,[x8,#0x50]
0x100242830  str  q0,[x8,#0x40]
```

**结论。** “连续性谓词通过”实际效果已闭合为：令一个 Swift 原生数组的 count 加一，并将候选的 **0x38 字节记录**复制到新末项；不通过则绕过此追加。依据是 `count++`、`madd index*0x38` 和连续的记录字段写入。该数组是否已经是最终 `TextBlock` 数组、各 0x38 字段对应哪一个业务字段，当前没有 descriptor/构造器直接边，故**未证实**；报告只称其为“候选/工作记录数组”。

## 四、`v41-txt-chapter-sequences-`、TextBlock.type 与待验证项

### 1. sequence key：仍只证实生成及字段保存，没有读取/decoder 证据

key 的拼接代码：

```asm
0x10022f860  adrp x8,0x1009bb000
0x10022f864  add  x8,x8,#0xb40          ; "v41-txt-chapter-sequences-"
0x10022f86c  orr  x1,x8,#0x8000000000000000
0x10022f874  mov  x0,#0x1a
0x10022f87c  bl   String.append(_:)
```

保存点：

```asm
0x100244d20  bl   0x10022f824
0x100244d24  str  x0,[x19,#0xf0]
0x100244d28  str  x1,[x19,#0x90]
```

直接调用点静态复核仅有：

```text
0x100244d20  bl 0x10022f824
0x10038ac3c  bl 0x10022f824
```

截至本轮，未从上述 `[x19,#0xf0] / [x19,#0x90]` 字段回查到 `UserDefaults`、`JSONDecoder.decode`、`JSONSerialization`、`Data(contentsOf:)` 或文件 I/O 调用边。故 key 的存储媒介、读取时机和是否服务于连续性谓词均为**未证实**。不能将字符串前缀或函数名臆断为 JSON 文件名。

### 2. `TextBlock.type` case 名仍未证实

仍仅能证实 `type` 是持久化字段并出现数值 `3/7/8/9`；本轮对 a8/b0/d0 的模式取证，只能说明 type 7/8/9 的**赋值条件**，不能恢复源码 enum 名。`BlockType.chapter/autoBlock` 是另一 nominal type，不能冒充 `TextBlock.type` case 名。

### 3. 下一步建议

1. 对 R3/R5/R6/R7 的全二进制 data xref 做重定位感知扫描（不仅依赖文本反汇编），定位各 global 槽加载并串到 `objc_msgSend` 后的 flag 写点，补齐七规则到记录字段的表。
2. 从 `0x100242720` / `0x1002427f4` 写入的 0x38 记录向后追其消费、再与 `TextBlock` 构造器字段写入比对，才可判定它是否是最终章节块。
3. 对持有 `[x19,#0xf0]` 和 `[x19,#0x90]` 的对象析构、方法表与所有 offset access 做字段级 xref，只有找到 decoder、defaults 或文件 API 时再命名 `v41-txt-chapter-sequences-` 的用途。
4. 若取得 Swift interface、dSYM 或运行时反射，优先恢复 `TextBlock.type` 的 enum declaration；静态 pattern 不足以命名 enum case。
