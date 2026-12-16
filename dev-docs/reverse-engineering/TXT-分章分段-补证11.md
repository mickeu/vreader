# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 11

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）。地址均为 Mach-O vaddr（`0x100000000 + fileoff`）。本轮先复核补证 1–10，重点收紧 type、kind、三源分类、sequence 谓词、第二正则表和 `0x10023faf0`。以下“已证实”仅覆盖指令/字节所能闭合的事实；未取得的源码业务名明确标为**未证实**。

## 一、TextBlock.type、kind 特殊路径与 title 数据流

### 1. `TextBlock.type=3/7/8/9` 的源码 enum case 名仍未取得；反射可见的 `BlockType` 不能混用

**证据（Swift nominal / field descriptor）：**

```text
TextBlock metadata  0x100ac536c; descriptor 0x1009d8ecc
field descriptor    0x100aa5114
fields: id, bookId, title, startOffset, endOffset, index, type,
        chapterStartOffset, continuesParagraph

BlockType metadata  0x100ac53b4; descriptor 0x1009d90fc
field descriptor    0x100aa5474
fields: chapter, autoBlock
```

`TextBlock.encode(to:)` 对字段 #6（`type`）确实按 byte 编码：

```asm
0x1001aea50  ldrsw x8,[x25,#0x28]
0x1001aea54  ldrb  w8,[x24,x8]
0x1001aea58  sturb w8,[x29,#-0x47]
0x1001aea5c  mov   w8,#6
```

**中文解释。** `3/7/8/9` 是 `TextBlock.type` 的持久化数值这一点不变；但 `BlockType.chapter/autoBlock` 是另一个独立 nominal type 的反射字段，不能拿来给 `TextBlock.type` 的 3/7/8/9 命名。对 `meta_all.json`、`types.json`、`descriptors.out` 和二进制字符串复核后，未发现声明 `TextBlock.type` 所属 enum 的 nominal descriptor/case descriptor。因此 3、7、8、9 的业务 case 名为**未证实**。

### 2. kind=2、kind=3 的 special path 已闭合到“候选记录选择”，未闭合到独立 title 写入源

主循环消费 Rule（stride `0x20`）：

```asm
0x10022c2f4  add  x8,x8,x24,lsl #5
0x10022c2f8  ldrb w27,[x8]        ; Rule.kind
0x10022c2fc  ldp  x9,x23,[x8,#8]
0x10022c300  ldrb w25,[x8,#0x18]
...
0x10022c3a8  cmp  w22,#2
0x10022c3ac  b.ne 0x10022c470
```

kind=2 分支：

```asm
0x10022c3b0  mov x28,x0
0x10022c3bc  mov x0,x20
0x10022c3c0  bl  0x100976964
0x10022c3c4  cmp x0,#3
0x10022c3c8  b.lt 0x10022c3f0
0x10022c3d8  mov w2,#2
0x10022c3dc  bl  0x100976964
0x10022c3e8  bl  0x100975368
0x10022c3ec  tbz w2,#0,0x10022c674
```

kind=3 分支：

```asm
0x10022c47c  cmp w22,#3
0x10022c480  b.ne 0x10022c6fc
0x10022c484  cbz x0,0x10022c6cc
0x10022c498  ldr x23,[x19,#0x88]  ; 当前行
0x10022c4b8  mov x0,x23
0x10022c4c8  bl  0x100975638       ; trimmingCharacters(in:)
...
0x10022c540  mov x8,#0x5c5e
0x10022c544  movk x8,#0x7b70,lsl#16
0x10022c548  movk x8,#0x6148,lsl#32
0x10022c54c  movk x8,#0x7d6e,lsl#48 ; bytes "\\^p{Han}" 的寄存器拼装
```

最终统一构造器仍在 `0x100242f2c..0x100242f34` 写 `TextBlock.title`：

```asm
0x100242f2c  ldrsw x8,[x21,#0x18] ; TextBlock field #2 = title
0x100242f30  add   x8,x28,x8
0x100242f34  stp   x20,x25,[x8]   ; Swift String 两 word
```

且 type=3/type=7 已证实的输入均为当前行 whitespace-trim 后字符串（补证10的 `0x10022c794..c818` 与 `0x10022cb1c..cb40`）。

**结论。** kind=2 和 kind=3 确实分别实施“匹配结果至少三项、取索引2再比较”和“当前行 trim 后汉字正则相关判定”，它们影响候选记录/控制流。静态代码没有显示二者各自给 `TextBlock.title` 另写一个值；最终已定位的 title 写点是统一构造器。因此“kind=2/3 有独立 title 源”及“仅 kind=2/3 会写 title”均为**未证实**。

## 二、`ctx+0x44`、a8/b0/d0 与 `0x10023faf0` 最终收紧

### 1. `ctx+0x44` 是三检测器结果的汇合 gate；不是已命名的正文/空行/标题标签

回写三源：

```asm
0x10022c2ac  ldr w8,[x19,#0xd0]
0x10022c2b0  ldr w9,[x19,#0xb0]
0x10022c2b4  orr w8,w8,w9
0x10022c2b8  ldr w9,[x19,#0xa8]
0x10022c2bc  orr w8,w9,w8
0x10022c2c0  str w8,[x19,#0x44]
...
0x10022c710  ldr w9,[x19,#0x44]
0x10022c714  tbnz w9,#0,0x10022c8c8
```

三源至 type 的确定优先级：

```asm
0x10022c934  ldr w8,[x19,#0xa8]
0x10022c93c  mov w8,#9
0x10022c940  csel w8,w8,w24,ne
0x10022c944  ldr w9,[x19,#0xb0]
0x10022c94c  mov w9,#7
0x10022c950  csel w8,w9,w8,ne
0x10022c954  ldr w9,[x19,#0xd0]
0x10022c95c  mov w9,#8
0x10022c960  csel w22,w9,w8,ne
```

**结论。** 严格结果为 `d0!=0 → type 8`，否则 `b0!=0 → type 7`，否则 `a8!=0 → type 9`，再否则沿用 `w24`；`ctx+0x44 = (a8|b0|d0)` 并使控制流跳过常规路径。a8/b0/d0 的具体文本模式仍未从 ObjC selector/被调实现恢复，故“a8=正文、b0=空行、d0=标题”等业务命名均为**未证实**。

### 2. `0x10023faf0` 不是 `ctx+0x44` 三源之一；它是额外 Unicode/字符集条件的 boolean gate

调用和合并点：

```asm
0x10022c1bc  bl   0x10023fbac
0x10022c1c0  ldr  w8,[x19,#0xa8]
0x10022c1c4  ldr  w9,[x19,#0xd0]
0x10022c1cc  ldr  w9,[x19,#0xb0]
0x10022c1d4  orr  w8,w8,w0
0x10022c1d8  tbnz w8,#0,0x10022c278
```

`0x10023fbac` 首先调用 `0x10001a554`，随后按 Unicode 标量范围做判定：

```asm
0x10023fbb8  bl   0x10001a554
0x10023fbbc  tbnz x0,#0x20,0x10023fc1c
0x10023fbe0  sub  w8,w19,#0x30
0x10023fbe4  mov  w9,#-0xff10
0x10023fbe8  add  w9,w19,w9
0x10023fbf0  mov  w10,#1
0x10023fbf4  mov  w11,#-0x2460
0x10023fbf8  add  w11,w19,w11
0x10023fbfc  cmp  w11,#0x14
```

**中文解释。** `0x10023fbac` 的返回值被与 a8/b0/d0 以 OR 合并，但并未写入 `ctx+0x44`；后者随后只由 a8/b0/d0 回写。因此它是“额外 gate”，不是这三个 ctx 字段之一。范围常数足以证明其包含 ASCII `0x30..`、全角数字基址 `0xff10` 以及 `0x2460` 附近带长度 `0x14` 的编号字符范围；但因 `0x10001a554`、后续完整分支和调用时输入语义未全部命名，不能把它严格称为“章号检测器”。最终业务名：**未证实**。

## 三、sequence key、`0x100241fd0` 与第二正则表的用途

### 1. `v41-txt-chapter-sequences-`：仍只闭合到 key 生成/字段保存，未找到 JSON 读取

```asm
0x10022f860  adrp x8,0x1009bb000
0x10022f864  add  x8,x8,#0xb40 ; "v41-txt-chapter-sequences-"
0x10022f86c  orr  x1,x8,#0x8000000000000000
0x10022f874  mov  x0,#0x1a
0x10022f87c  bl   String.append(_:)

0x100244d20  bl   0x10022f824
0x100244d24  str  x0,[x19,#0xf0]
0x100244d28  str  x1,[x19,#0x90]
```

全量 BL/xref 复核只见 `0x100244d20`、`0x10038ac3c` 两个对 key 生成器的直接调用；未见以该 key 为实参的 `JSONDecoder.decode`、`JSONSerialization` 或 `Data(contentsOf:)` 读取边。

**结论。** key 的“存在、拼接、对象字段保存”已证实；“该 key 是 JSON 文件”“用于序列连续性/重检”仍为**未证实**。

### 2. `0x100241fd0` 不是独立函数入口，而是 `0x100241fb0` 的内部 basic block；direct call 已闭合

补证10把 `0x100241fd0` 独立称为无 direct call 的函数，本轮纠正。其前两条不是 prologue，而是同一函数入口 `0x100241fb0` 的顺序执行：

```asm
0x100241fb0  tbnz x0,#0x3f,0x100241fe0
0x100241fb4  adds x9,x0,#2
0x100241fbc  ldr  x8,[x1,#0x10]
0x100241fc0  cmp  x9,x8
0x100241fcc  b.ls 0x1002420e0
0x100241fd0  add  x11,x1,#0x20       ; 旧称“0x100241fd0函数”实为内部块
```

真实 direct call：

```asm
0x100242488  bl 0x100241fb0
0x1002426d4  bl 0x100241fb0
0x1002426e8  bl 0x100241fb0
```

其中 `0x1002426d4/6e8` 的调用上下文可直接见到相邻项比较和阈值：

```asm
0x1002426c8  sub x0,x22,#2
0x1002426cc  mov x1,x20
0x1002426d4  bl  0x100241fb0
0x1002426d8  tbnz w0,#0,0x1002426f0
0x1002426dc  mov x0,x28
0x1002426e8  bl  0x100241fb0
0x1002426ec  tbz w0,#0,0x100242838
```

谓词内部逐项检查 flag、相邻 value 加一，并比较关联 offset 距离：

```asm
0x100241fd8  ldrb w10,[x12,#8]
0x100241fdc  tbz  w10,#0,0x100241fe8
0x100241ff4  ldr  x12,[x12]
0x100241ff8  adds x13,x12,#1
0x100242010  ldr  x14,[x14]
0x100242014  cmp  x14,x13
...
0x100242074  subs x14,x10,x14
0x10024207c  cmp  x14,#8
0x100242094  cmp  x13,#0x12c
```

**结论。** “`0x100241fd0` 无 direct call”是先前切分入口错误，应废止。已证实的调用链为：`0x100242488/0x1002426d4/0x1002426e8 → 0x100241fb0 → 0x100241fd0内部块`。它是序列/相邻记录的连续性及距离阈值谓词；是否等同于持久化 key `v41-txt-chapter-sequences-` 的用途，仍因二者无数据流边而**未证实**。

### 3. `0x10022e4f4` 所在的第二表：实际是 7 个静态 `NSRegularExpression` lazy initializer；它们是 TXT 分章识别候选规则，非 Book metadata/作品名解析

以表首 `0x10022e4f4` 为例，代码从 `0x1009bb060` 取 pattern，创建 ObjC 正则并写全局槽：

```asm
0x10022e508  adrp x8,0x1009bb000
0x10022e50c  add  x8,x8,#0x60
0x10022e510  sub  x19,x8,#0x20        ; Swift String 指向 0x1009bb060
0x10022e51c  bl   objc_allocWithZone
0x10022e538  bl   0x100231f10          ; 正则初始化
0x10022e540  adrp x8,0x100b75000
0x10022e544  str  x0,[x8,#0x290]
```

同组紧随的 initializer 依次使用 `0x1009bb090`、`0x1009bb360`、`0x1009bb020`、`0x1009bbf20`、`0x1009bba20`、`0x1009bb2e0` 等 pattern，并保存到连续全局槽 `0x100b75290...`；每个均为 `objc_allocWithZone → 0x100231f10 → str x0, global`。

字节/字符串内容直接反证“书信息/书名解析”：

```text
0x1009bb060: "章节编号\\s*[:：]\\s*[0-9]+\\s*$"
0x1009bb2e0: "^[0-9０-９]+(?:年|月|日|个人|名|位|岁|点|分钟|秒|元|米|斤|次|遍|天)..."
0x1009bb360: "^.{1,60}[-－—]第\\s*(...)[章节回].*$"
```

真正消费者不是 UI metadata 路径，而是 TXT 解析主循环的 `0x10022e8ac`：

```asm
0x10022d004  bl  0x10022e8ac
0x10022d0d0  bl  0x10022e8ac

0x10022e8ac  sub sp,sp,#0x120
0x10022e8d8  add x0,x0,#0x10
0x10022e8ec  ldr x23,[x27,#0x10]       ; 输入 0x38-stride TXT record array
0x10022e8f0  ldr x26,[x23,#0x10]
0x10022e8f4  cmp x26,#3
```

`0x10022d004` 调用前，`x0/x2` 来自 `ldp x0,x2,[x19,#0xb0]`，而 `x1=x20`；函数返回后继续把 0x38-stride 记录复制回工作数组：

```asm
0x10022d000  e10314aa  mov x1,x20
0x10022d004  bl 0x10022e8ac
...
0x10022d050  madd x8,x22,x28,x24
0x10022d054  ldp q0,q1,[x29,#-0xa0]
0x10022d060  strh w9,[x8,#0x50]
0x10022d064  stp q1,q2,[x8,#0x30]
0x10022d068  str q0,[x8,#0x20]
```

**结论。** 第二表是章节/序号样式的正则单例初始化集合，且其消费函数 `0x10022e8ac` 被 TXT 记录处理主链直接调用；“Book metadata/作品名解析”被字节内容和调用位置否定。每条规则的精确源码变量名、每个 pattern 对最终 type 的逐一映射，当前未完全恢复，故为**未证实**。

## 四、可实现边界、纠错与待验证项

### 1. 本轮可落地的收紧模型

```swift
// enum 名不可见；不得把 BlockType.chapter/autoBlock 挪用给 type。
if ctx.d0 != 0 { type = 8 }
else if ctx.b0 != 0 { type = 7 }
else if ctx.a8 != 0 { type = 9 }
else { type = inheritedType }
ctx.specialGate = (ctx.a8 | ctx.b0 | ctx.d0) != 0

// 额外 gate：0x10023fbac 的返回值仅参与早期 OR，不写 ctx.specialGate。
let earlyGate = ctx.specialGate || extraUnicodeGate(line)

// 连续性谓词真正入口：0x100241fb0，0x100241fd0 是其内部块。
let ok = sequencePredicate(index, sequenceRecords)
```

### 2. 本轮纠错

1. **纠正补证10：** `0x100241fd0` 不是函数入口；入口是 `0x100241fb0`，存在 `0x100242488/6d4/6e8` 三个 direct `bl` 调用。此前“无 direct call / 需找间接引用”的结论作废。
2. `0x10023fbac` 的结果虽进入早期 gate，却不写 `ctx+0x44`；后者仅由 a8/b0/d0 回写。
3. `0x10022e4f4` 第二表并非书名/书信息规则：其常量已直接显示章节编号、数值单位、`第…章/回/节` 样式，且消费者处于 TXT 0x38-record 处理链。
4. `TextBlock.type` 的 case 名仍无反射闭合，不能通过 pattern 内容反推成事实。

### 3. 待验证项与下一步建议

1. 解析 a8/b0/d0 所调用 Objective-C selector（含 `0x100b64eb0`、`0x100b650c8`、`0x100b645d8` 指向对象）及其实现，才能将三个检测器命名为具体文本类别。
2. 完整枚举 `0x10022e4f4` 后续所有 lazy initializer 的 pattern 地址—全局槽—读取点，制作七规则与记录 flag/type 的逐条对应表。
3. 追 `0x100241fb0` 三处调用后的 `w0` 分支至具体记录写入，闭合“连续性谓词通过”对章节块筛选的实际效果。
4. 继续从 `0x100244d24` 保存的 key 字段反查读取点；只有连接到 UserDefaults/文件/decoder 才可确定 `v41-txt-chapter-sequences-` 的存储和用途。
