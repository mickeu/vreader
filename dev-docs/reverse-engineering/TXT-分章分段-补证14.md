# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 14

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；地址均为 Mach-O vaddr（`0x100000000 + fileoff`）。本轮以补证 12、13 为基线，补齐 R5/R6/R7 的实际读取/命中后果，闭合 `v41-txt-chapter-sequences-` 所在缓存的 JSON 读写链，并继续限定 `TextBlock.type`、连续性谓词和 `0x100243054` 的证据边界。

## 一、七规则 × 记录 flag/type：R5/R6/R7 已证实为“排除/拒绝”规则，不是 R1/R2/R4 的 type selector

### 1. 七条规则的已证实映射总表

`firstMatchInString:options:range:` 的 selector 槽为 `0x100b64eb0`（补证 12）。因此下表所有 `objc_msgSend` 均是相应 `NSRegularExpression` 对当前行作首个匹配。R1/R2/R4 的 type 选择仍来自同一函数 `0x10022b890`；R5/R6/R7 的消费发生在后续候选整形函数 `0x10023fbac..0x100242304`，不能混为“第 12 条合法规则表”的 type 表。

|规则|pattern 地址 / 全局槽|实际读取与命中后的机器级效果|与记录 type/flag 的可证实结论|
|---|---|---|---|
|R1|`0x1009bb060` / `0x100b75290`|补证12：命中写 `[sp,#0xd0]=1`|`0x10022c954..c960`：d0 非零最终选 `type=8`。|
|R2|`0x1009bb090` / `0x100b75298`|补证12：命中写 `[sp,#0xb0]=1`|`0x10022c944..c950`：b0 非零选 7，但 R1 可覆盖。|
|R3|`0x1009bb360` / `0x100b752a0`|补证13：`0x10022ca64 ldr x20,[x8,#0x2a0]` 后走正则匹配|未取得写入 a8/b0/d0 或直接 type 常数的指令；**type/flag 未证实**。|
|R4|`0x1009bb020` / `0x100b752a8`|补证12：命中写 `[sp,#0xa8]=1`|`0x10022c934..c940`：a8 非零选 9，后续 R2/R1 可覆盖。|
|R5|`0x1009baf40` / `0x100b752b0`|本节第4项|不写 type；命中后走“plainChild/titleChild”返回分支。|
|R6|`0x1009bb2e0` / `0x100b752b8`|本节第3项|不写 type；命中即跳过当前候选的后续接受路径。|
|R7|Swift 小字符串（补证13已撤回 C-string 文本还原）/ `0x100b752c0`|本节第2项及第5项|不写 type；在不同候选阶段命中均使候选被拒绝或标记为拒绝。|

### 2. R7：槽读取、匹配调用和“命中即拒绝”的两处闭环

**事实。** 第一读取点在 `0x100240a60`：

```asm
0x100240a60  adrp x8,0x100b75000
0x100240a64  ldr  x20,[x8,#0x2c0]       ; 0x100b752c0, R7
0x100240a88  adrp x8,0x100b64000
0x100240a8c  ldr  x1,[x8,#0xeb0]        ; firstMatchInString:options:range:
0x100240a90  mov  x0,x20
0x100240aa0  bl   objc_msgSend
0x100240ab4  cbz  x20,0x100240d98
0x100240ab8  ...
0x100240abc  bl   objc_release_x20
0x100240ac0  mov  x0,x24
0x100240ac8  bl   0x10023a464
```

解释：`x20` 接收 `NSTextCheckingResult *`；为零才跳到 `0x100240d98`，非零则释放 match 后跳过该落点，进入另一条处理链。因此 **R7 命中会否决这一次“继续到 0x100240d98”的候选路径**。

**事实。** 在后续将 0x38 工作记录压缩成 `{String, Bool}` 的循环中，同一 R7 又被读取：

```asm
0x1002421c4  adrp x8,0x100b75000
0x1002421c8  ldr  x26,[x8,#0x2c0]       ; R7
0x100242210  mov  x0,x26
0x100242220  bl   objc_msgSend
0x100242234  cbz  x26,0x10024225c
0x100242238  bl   objc_release_x26
0x100242240  bl   0x100249adc
0x100242244  ...
0x100242248  ldurb w28,[x29,#-0x90]
0x100242250  mov  x27,#0
0x100242254  mov  w28,#1
...
0x100242290  str  x27,[x8]
0x100242294  strb w28,[x8,#8]
```

解释：match 非空时，执行析构后保留已有 `x27/w28`；match 为空则在 `0x10024225c..268` 强制 `x27=0,w28=1`。所以该二元记录的布尔标记 `w28` 的确被 R7 匹配结果影响；但该 Bool 的源码字段名/真值语义尚无 descriptor 直接边，**不得命名为某个 TextBlock flag**。

### 3. R6：槽读取、匹配和跳过当前候选已闭合

**事实。** R6 的 lazy initializer 写槽是补证12已列的 `0x10022e7ec str x0,[x8,#0x2b8]`。其实际读取及调用：

```asm
0x1002407d8  adrp x8,0x100b75000
0x1002407dc  ldr  x20,[x8,#0x2b8]       ; 0x100b752b8, R6
0x100240804  ldr  x1,[x8,#0xeb0]        ; firstMatchInString:options:range:
0x100240808  mov  x0,x20
0x100240818  bl   objc_msgSend
0x100240824  mov  x20,x0
0x10024082c  cbz  x20,0x100240838
0x100240830  bl   objc_release_x20
0x100240834  b    0x100240764
```

解释：R6 命中时（返回 `NSTextCheckingResult * != 0`）释放结果后无条件回到 `0x100240764`，绕过从 `0x100240838` 开始的后续候选文本/标题处理；未命中才落入 `0x100240838`。故 **R6 是候选排除门，不生成 type=7/8/9，也未见写 a8/b0/d0**。

### 4. R5：槽读取、匹配和 `plainChild/titleChild` 返回路径

**事实。** R5 从 `0x100b752b0` 读取并以同一个 selector 匹配：

```asm
0x100241ba8  adrp x8,0x100b75000
0x100241bac  ldr  x20,[x8,#0x2b0]       ; R5
0x100241bd0  adrp x8,0x100b64000
0x100241bd4  ldr  x1,[x8,#0xeb0]
0x100241bd8  mov  x0,x20
0x100241be8  bl   objc_msgSend
0x100241bfc  cbz  x20,0x100241c68
0x100241c00  bl   objc_release_x20
```

未命中进入 `0x100241c68`；其后返回值使用可读出的 Swift 小字符串是 `titleChild` / `titlePlain`，而命中路径 `0x100241c04..c64` 基于调用前类别选择 `plainChild` / `plainArray`：

```asm
0x100241c10  cmp  w8,#4
0x100241c14  ... ; "plainArray"
0x100241c24  ... ; "plainChild"
0x100241c34  csel x0,x9,x8,eq
...
0x100241c68  ... ; "titleChild"
```

解释：R5 的 match 与非-match 分别返回两组不同标签；这证明它**改变候选分类标签**。但字符串标签并不是 `TextBlock.type` 元数据的枚举名，且此片段没有 `str w?,[TextBlock.type]`，故仅能结论为：R5 影响该内部分类返回值，**未证实 type 数值或任何公开字段 flag**。

### 5. R7 pattern 文本仍未证实；不以伪造文本填表

R7 initializer 仍是：

```asm
0x10022e824  ... ; initializer
0x10022e868  bl  0x100231f10
0x10022e870  str x0,[x8,#0x2c0]
```

其构造的 Swift String 不是可安全按 NUL 字符串读取的 `0x1009b9e10`。补证13所记录的 `0x10022e854 mov x0,#0x1f` 说明长度为 31，但原始字节跨 Swift 存储边界的精确解码尚未完成。因此 R7 **pattern 原文未证实**；本轮仅对其槽、读取、match 返回和控制流下游作结论。

## 二、`v41-txt-chapter-sequences-`：缓存读侧已闭合为文件 JSONDecoder；与 key 的直接相等性尚未证实

### 1. 章节序列 key 仍由 `0x10022f824` 构造

补证13已闭合前缀和字段追加。关键开头仍是：

```asm
0x10022f860..0x10022f87c  append "v41-txt-chapter-sequences-"
```

本轮没有取得该返回 `(String,Object)` 与下述 JSON 文件路径实参的逐寄存器直连，因此不能声称该 key 就是 `0x100247840` 所读取文件的完整文件名。

### 2. 已找到实际“读 JSON → decode”的缓存函数

**事实。** `0x100226634` direct call `0x100247840`；调用前由 `0x10022854c` 构造以 `.json` 结尾的 URL：

```asm
0x10022660c..618  组装 ".json"
0x10022661c..624  bl 0x10022854c          ; URL 构造
0x100226628  mov x0,x25
0x10022662c  mov x1,x24                   ; URL 值
0x100226634  bl  0x100247840
```

`0x100247840` 自身先检查该 URL 的文件存在性，再读取 Data、解码：

```asm
0x1002478f8..908  objc_msgSend 文件存在性检查
0x100247918          cbz w20,0x1002479bc  ; 不存在走恢复/新建路径
0x10024791c..934    JSONDecoder() 构造
0x10024793c          mov x0,x23           ; URL
0x100247940          mov x1,#0
0x100247948          bl Foundation.Data.contentsOf(options:)
0x100247998          bl Foundation.JSONDecoder.decode(_:from:)
0x1002479a0          cbz x21,0x100247b7c  ; decode 成功/失败分流
```

中文解释：这不是泛泛的 JSON 导入符号，而是一条具体的 **文件存在 → `Data(contentsOf:)` → `JSONDecoder.decode`** 读侧。decode 失败转 `0x100247b7c`，最终进入回退构造路径；因此该函数是持久缓存的 load-or-rebuild 逻辑。

### 3. 同一函数中也确证 JSONEncoder + Data.write

**事实。** decode/回退后的保存尾段为：

```asm
0x100247ad0  bl Foundation.JSONEncoder.encode(_:)
0x100247af0  cbnz x19,0x100247b40         ; encode error 则跳过 write
0x100247af4  ldur x0,[x29,#-0x68]          ; URL
0x100247af8  mov  w1,#1
0x100247b08  bl Foundation.Data.write(to:options:)
```

中文解释：读、解码、编码、写回均在同一 `0x100247840` 闭合；这比第62轮仅见 write 的结论更完整。

### 4. “它是否就是 `v41-txt-chapter-sequences-` 的读侧”仍须保留一个证据缺口

**未证实。** 虽然 `0x10022f824` 的 key 和本节 `.json` URL 均处于 TXT/章节附近代码簇，且 `0x100247840` 是唯一已定位到的 JSON 缓存 read/write 函数，但尚未在已展开的调用链中取得 `0x10022f824` 返回值直接作为 `0x10022854c` filename 参数、或字符串比较该前缀的指令。因此严格表述是：**已证实一个 JSON 文件缓存读写链；未证实它与 `v41-txt-chapter-sequences-` key 的同一性。**

## 三、TextBlock.type、连续性谓词与 `0x10022b890` 输出的其余字段

### 1. `BlockType` case 名已恢复，但仍不能替代 `TextBlock.type=7/8/9`

**事实。** 元数据：

```text
0x100ac53b4 / descriptor 0x1009d90fc
name: BlockType
fields: chapter, autoBlock
fielddesc: 0x100aa5474
```

以及：

```text
0x100ac536c / descriptor 0x1009d8ecc
name: TextBlock
fields: id, bookId, title, startOffset, endOffset, index, type,
        chapterStartOffset, continuesParagraph
```

中文解释：`BlockType` 的两个 case 名确实是 **`chapter`、`autoBlock`**。但 `TextBlock.type` 仅是字段名；当前没有 metadata/构造器指令显示其字段类型就是 `BlockType`，更没有 `7/8/9 → chapter/autoBlock` 的映射。故该映射**未证实**。

### 2. `0x10022b890` 的 type 7/8/9 以外 flag 组合：仍未闭合为返回元素字段

**事实。** 已知 type 优先级：

```asm
0x10022c934..c940  [sp,#0xa8] != 0 → 候选 type 9
0x10022c944..c950  [sp,#0xb0] != 0 → 覆盖为 7
0x10022c954..c960  [sp,#0xd0] != 0 → 覆盖为 8
```

**未证实。** `0x10022b890` 返回数组元素为 0x18 stride；消费者 `0x10024322c..230` 只可机械确认取出三 word：

```asm
0x10024322c  ldp x20,x19,[x28,#0x20]
0x100243230  ldr x23,[x28,#0x30]
```

随后复制到 0x38 对象的 `+0x20/+0x28/+0x30`：

```asm
0x100243284  stp x20,x19,[x0,#0x20]
0x100243290  str x23,[x0,#0x30]
```

没有发现 caller 将 type 7/8/9 或 a8/b0/d0 以可识别字段形式从返回元素读取。因此“x21 其余字段对应 type 9/7/8 的 flag 组合”**未证实**。

### 3. 连续性谓词通过后的筛选效果：通过不等于无条件保留

**事实。** `0x100241fb0` 成功后首先进入 `0x1002426f0`，但随后仍有距离筛选：

```asm
0x1002426d4  bl 0x100241fb0
0x1002426d8  tbnz w0,#0,0x1002426f0
...
0x1002426ec  tbz  w0,#0,0x100242838
0x100242700  cmp  x8,#7
0x100242704  b.gt 0x100242784
```

`x8<=7` 时直接追加 0x38 记录；`x8>7` 时还必须通过两侧 `0x12b` 阈值及比例条件：

```asm
0x10024279c  cmp x8,#0x12b
0x1002427a0  b.le 0x100242840
0x1002427b0  cmp x9,#7
0x1002427b4  b.le 0x100242840
0x1002427c0  cmp x9,#0x12b
0x1002427c4  b.le 0x100242840
0x1002427ec  cmp x10,x8
0x1002427f0  b.lo 0x100242840
```

`0x100242840` 回到循环而不执行追加。中文解释：**连续性谓词成功是必要条件而非充分条件**；它通过后仍会被距离/比例规则筛掉。仅满足分支时，`0x10024273c` 或 `0x100242808` 使数组 count 加一并写 0x38 条目。

## 四、`0x100243054` 对识别结果的消费：除 `+0x10 count` 外的已证实字段与未证实边界

### 1. 元素字段的实际消费：文字范围、非空白查找、再建 0x18 结果数组

识别结果非空时，`0x100243054` 先取第一个 0x18 元素三 word，复制进 0x38 工作对象（见上节）。当 count 大于 1，它遍历后续元素，逐项取：

```asm
0x1002433c4  ldp x19,x25,[x23,#-0x18]
0x1002433c8  ldp x24,x21,[x23,#-8]
```

并以 `x19/x25` 作为 `rangeOfString:` 的字符串/range 参数、以 inverted whitespace character set 查找非空白内容：

```asm
0x1002433e4  mov x1,x20
0x1002433e8  mov x2,x19
0x1002433ec  mov x3,#0
0x1002433f0  bl  objc_msgSend
...
0x100243424  mov x0,... NSString
0x100243428  mov x2,... inverted CharacterSet
0x100243434  bl  objc_msgSend
0x100243440  bl  Foundation.NSNotFound.getter
0x100243444  cmp x19,x0
0x100243448  b.eq 0x100243380         ; 未发现非空白，跳过
```

找到非空白时，追加一个 0x18 stride 项：

```asm
0x100243454  ldp x19,x8,[x8,#0x10]     ; old count/capacity
0x100243458  add x20,x19,#1
0x10024346c  str x20,[x0,#0x10]
0x10024347c  madd x8,x19,#0x18,x0
0x100243480  stp x25,x24,[x8,#0x20]
0x100243484  str x21,[x8,#0x30]
```

中文解释：`0x100243054` 不只读 count；它把投影元素作为**可用于 NSString range 运算的三-word 记录**，用“是否存在非空白字符”过滤，并把通过者放入另一 0x18 stride 数组。

### 2. 仍不能给三个 word 赋源码字段名，亦不能直接称为 TextBlock

**未证实。** 该记录的 three-word 内存布局、`x19/x25/x24/x21` 分别是不是 Swift `String` 的 guts、UTF-16 range 或业务 offset，尚无类型 metadata/构造器边闭合。虽然其被 `rangeOfString:` 和 character-set 检查消费，但不能据此把它命名为 `TextBlock.title/startOffset/endOffset`，更不能宣布它是最终 `TextBlock`。现有证据只允许称为“投影/中间候选记录”。

### 3. 待验证项与下一步建议

1. 以 `0x10022f824` 的返回寄存器追到 `0x10022854c` 的 filename 实参，或在 `0x100247840` 解码泛型 metadata 中恢复缓存类型，才能把 JSON 缓存与 `v41-txt-chapter-sequences-` 断言为同一对象。
2. 从 `0x10023fbac` 的入口向上还原调用参数及 `plainChild/titleChild` 结果消费者，给 R5/R6/R7 内部 Bool/标签找到结构体字段名。
3. 找 `TextBlock` initializer、`type` 的 store 以及 `BlockType` witness/metadata 引用，验证 `TextBlock.type` 的真实声明类型及整数编码。
4. 继续解码 R7 的 Swift 31-byte pattern 存储；在获得完整原始字符串前维持“pattern 文本未证实”。
