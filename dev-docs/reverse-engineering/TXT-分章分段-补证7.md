# 静页阅读（txt-reader 1.2.10）TXT 分章分段补证 7

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；本文所有地址均为 Mach-O vaddr（`0x100000000 + fileoff`）。本轮先复核补证 1–6，重新反汇编 `0x1000126a4`、`0x10022b890` 的候选生成/消费链，并复核 `CachedTextBlocks` metadata、缓存键构造器及导入 stub。结论按“已证实 / 未证实”严格区分。

## 一、LF 分割 helper 的精确语义、CRLF 和空项

### 1. 已证实：`0x1000126a4` 是 Swift 标准库 `String.split`/`Collection.split` 同形的泛型“按 predicate 切分并收集 subsequence”实现；不是 Foundation `components(separatedBy:)`

**结论。** `0x10022b890` 传入的 `x0=Int.max`、`w1=0`、`x2=0x100028410`（predicate/closure）、`x3=输出 context`、`x4/x5=输入 String`，与 `0x1000126a4` 的内部控制流一一对应：它反复取得下一边界，调用 `x2` 中的 predicate，按 0x20-byte `Substring` 元素追加到 native Swift Array。这里不是 Foundation `String.components(separatedBy:)`：后者应以 Foundation/String API stub 调用出现；此处是 app 内泛型函数与 closure 间接调用。

**调用点原文：**
```asm
0x10022b974  mov  w8,#0xa
0x10022b978  mov  x9,-0x1f00000000000000
0x10022b97c  stp  x8,x9,[x29,#-0xa0]       ; Swift small String "\n"
0x10022b990  adrp x2,0x100028000
0x10022b994  add  x2,x2,#0x410             ; 分割 predicate/closure
0x10022b998  add  x3,x19,#0x120
0x10022b99c  mov  x0,#0x7fffffffffffffff  ; maxSplits
0x10022b9a0  mov  w1,#0                    ; omittingEmptySubsequences=false（见下）
0x10022b9a4  mov  x4,x21
0x10022b9a8  mov  x5,x20                    ; 输入 String
0x10022b9b0  bl   0x1000126a4
0x10022b9b4  ldr  x23,[x0,#0x10]           ; 返回 Array 的 count
```

**helper 内部的通用 split 证据：**
```asm
0x1000126c4  stur x2,[x29,#-0x48]           ; 保存 predicate closure
0x1000126f4  str  w1,[sp,#0x2c]             ; 保存 empty-policy 标志
0x100012750  mov  x2,x22                    ; 原 String 第二 word
0x100012754  bl   0x100974dc8               ; 取当前位置/边界索引
0x100012760  add  x0,sp,#0x40
0x100012768  ldur x8,[x29,#-0x48]
0x10001276c  blr  x8                         ; 对当前 Character/边界调用 predicate
...
0x1000127f0  mov  x1,x28
0x1000127f4  mov  x2,x24
0x1000127f8  mov  x3,x22
0x1000127fc  bl   0x100974e04               ; 构造该段 Substring
...
0x100012834  add  x8,x9,x26,lsl #5
0x100012838  stp  x23,x10,[x8,#0x20]
0x100012840  stp  x11,x10,[x8,#0x30]        ; Array 元素为 0x20-byte Substring
```

**中文解释。** `0x1000126a4` 的参数/控制流不是“给一个 separator String 调 Foundation components”，而是标准库风格的 `split(maxSplits:omittingEmptySubsequences:whereSeparator:)`：`x2` 是逐元素 predicate，命中后按边界构造 `Substring`，并将它按 32-byte stride 追加。

### 2. 已证实：本调用的 `w1=0` 使空 subsequence **不省略**；连续 LF 和首/尾 LF 都会形成候选

**证据（空项判断分支）：**
```asm
0x1000127b0  lsr  x8,x0,#0xe                ; 当前边界/结束位置
0x1000127b4  cmp  x8,x26                    ; 是否零长度段
0x1000127b8  b.ne 0x1000127e8               ; 非空：必走追加路径
0x1000127bc  ldr  w9,[sp,#0x2c]             ; w1 = omittingEmptySubsequences
0x1000127c0  tbz  w9,#0,0x1000127e8         ; bit0=0：零长度段也走追加
0x1000127c4  ...                             ; bit0=1：跳过至下一边界
...
0x100012974  lsr  x8,x10,#0xe
0x100012978  cmp  x8,x27                    ; 收尾段是否零长
0x10001297c  b.ne 0x1000129b8
0x100012980  ldr  w9,[sp,#0x2c]
0x100012984  tbz  w9,#0,0x1000129b8         ; bit0=0：收尾空段也追加
0x100012988  ...                             ; bit0=1：丢弃
```

`0x10022b9a0` 明确传 `mov w1,#0`；因此两处 `tbz w9,#0` 都跳到“构造/追加”分支，而不会走 skip 路径。

**可实现伪代码（已还原参数语义）：**
```swift
let pieces = input.split(
    maxSplits: .max,
    omittingEmptySubsequences: false,
    whereSeparator: predicateFrom_0x100028410
)
```

**中文解释。** 对 `"A\n\nB\n"`，本 helper 的候选序列含中间空项和最后空项；对 `"\nA"`，首项也是空候选。此结论来自 helper 对 `w1` 的机器分支和 caller 的常量 0，不是由 Swift API 名字反推。

### 3. 已证实：predicate 的输入就是 small String `"\n"`；因此 separator 是 LF（U+000A），不是 `.newlines`

**证据：** `0x10022b974..b97c` 构造 small String 的 payload 为 `0x0a`；`0x10022b984` 将其地址保存至 context，`x2=0x100028410` 作为 predicate 传入 helper。没有经过 `Foundation.CharacterSet.newlines` stub（该 import 为 `0x100971ef8`）。

**中文解释。** 分割边界是单个 LF。既不使用 `CharacterSet.newlines`，也没有本路径上对 CR（U+000D）另作 separator 的指令。

### 4. 已证实：CRLF 中的 CR 会留在 LF 前的候选中；后续候选消费没有全局 CR trim

**依据一（边界限定）。** 该 split predicate 只由 `"\n"` 构造物触发；`\r` 不是 separator。故对字节/字符序列 `A\r\nB`，前段开始/结束边界落在 LF 前，`\r` 落在第一个 Substring 的范围内。

**依据二（候选转换和收集）。** 生成结果在 `0x10022b9f4..ba14` 逐个转成 String，再以 16-byte String stride 写入中间数组：
```asm
0x10022b9f4  ldp x20,x24,[x28,#-0x18]
0x10022b9f8  ldp x25,x27,[x28,#-8]          ; 0x20-byte Substring
0x10022ba04  mov x0,x20
0x10022ba08  mov x1,x24
0x10022ba0c  mov x2,x25
0x10022ba10  mov x3,x27
0x10022ba14  bl   _fromSubstring...SSSshFZ  ; Substring -> String
...
0x10022ba6c  add  x8,x20,x27,lsl #4
0x10022ba70  stp  x24,x26,[x8,#0x20]        ; 16-byte String 元素
```
循环没有在该 String 进入中间数组前调用 `trimmingCharacters(in:)` 或检查 `\r`。

**边界。** 后续“分类成功的特殊记录”会以 `.whitespaces` 修剪文本（见第二节）；该 CharacterSet 是否包含 CR 不应由这份静态指令单独宣布为 Foundation 语义。因此可严格结论是：**CR 保留在初始候选 String；是否在某个具体分类分支的 whitespace trim 中被移除，需按该 Foundation CharacterSet 的运行时语义另测，本文不越界断言。**

## 二、候选消费循环、空行、`ctx+0x44` 与 type=3 关系

### 1. 已证实：分割后的每个候选（包括 helper 保留的空项）均先进入长度门；空字符串不会进入标题/分类判定

**候选消费循环：** 中间 16-byte String array 由 `x24` 起始、count 存在 `+0x10`；每次从 `x22` 取一个 String：
```asm
0x10022bb44  add  x22,x0,#0x28
0x10022bb54  mov  w26,#7
0x10022bb68  add  x22,x22,x9,lsl #4        ; 16-byte stride
...
0x10022bb90  ldp  x28,x27,[x22,#-8]        ; 当前候选 String
0x10022bb9c  ubfx x23,x27,#0x38,#4
...
0x10022bbbc  bl   UTF16View._nativeGetOffset.for.Index
0x10022bbc0  cmp  x0,#0x200
0x10022bbc4  b.le 0x10022bc14
...
0x10022bc14  stp  x25,x28,[x19,#0x100]     ; 仅 <=0x200 才继续
```

**空字符串的精确分支：**
```asm
0x10022bc5c  ubfx x8,x26,#0x38,#4
0x10022bc60  and  x9,x25,#0xffffffffffff
0x10022bc64  tst  x26,#0x2000000000000000
0x10022bc68  csel x8,x9,x8,eq              ; 得 Swift String 字符/字节长度
0x10022bc6c  cbz  x8,0x10022bda4
0x10022bda4  mov  x0,x26
0x10022bda8  bl   swift_bridgeObjectRelease
0x10022bdac  ...                            ; 直接转到普通长度累计/下一个候选
```

**中文解释。** split 产生的空候选没有在 split helper 内被丢掉，却会在分类步骤的 `cbz x8` 被绕过：它不会执行标题前缀、正则等识别，也不会走 type=3 append。其仍可影响一般文本累计的精确最终行为，尚需把 `0x10022bda4..be20` 的上层状态全部还原，故不宣称“空行完全无效果”。

### 2. 已证实：`ctx+0x44` 是三个分类状态位的 OR，不是 type=3 记录的来源

**原文：**
```asm
0x10022c2ac  ldr  w8,[x19,#0xd0]
0x10022c2b0  ldr  w9,[x19,#0xb0]
0x10022c2b4  orr  w8,w8,w9
0x10022c2b8  ldr  w9,[x19,#0xa8]
0x10022c2bc  orr  w8,w9,w8
0x10022c2c0  str  w8,[x19,#0x44]
...
0x10022c710  ldr  w9,[x19,#0x44]
0x10022c714  tbnz w9,#0,0x10022c8c8
```

**中文解释。** `ctx+0x44 = (ctx+0xd0 | ctx+0xb0 | ctx+0xa8)`，并被用作低 bit 的控制门：非零跳 `0x10022c8c8`，零才调用 `0x100240474`。这是本轮对其来源的闭合；它不是“从候选 String 直接读取的缩进/空行标志”。

### 3. 已证实：type=3 是独立的特殊 predicate 成功路径；写入目标为 0x38-stride 临时 record

```asm
0x10022c764  mov  x22,x20
0x10022c768  cmp  x23,#1
0x10022c770  b.lt 0x10022c850               ; 不满足则不 append
0x10022c774  mov  x0,x26
0x10022c778  mov  x1,x21
0x10022c77c  bl   0x1002409d4
0x10022c780  tbz  w0,#0,0x10022c850         ; predicate bit0=0 不 append
...
0x10022c79c  bl   Foundation.CharacterSet.whitespaces...vgZ
0x10022c7b4  bl   0x100975638               ; String.trimmingCharacters(in:)
...
0x10022c800  mov  w9,#0x38
0x10022c804  madd x8,x26,x9,x8              ; record = base + index*0x38
0x10022c808  stp  x20,x28,[x8,#0x20]        ; trim 后 String
0x10022c814  mov  w9,#3
0x10022c818  strb w9,[x8,#0x40]
```

**中文解释。** 空候选早于此路径在 `0x10022bc6c` 被绕开，且 type=3 还要求 `x23 >= 1` 和 `0x1002409d4` bit0 成功。type=3 的业务名称（章节/标题/其他）仍**未证实**。

### 4. 已证实：`0x10022c7fc/c818` 与题述“`+0x30=3`”无关；3 实际写入 `+0x40`

```asm
0x10022c7fc  str  x25,[x8,#0x10]           ; array count
0x10022c800  mov  w9,#0x38
0x10022c804  madd x8,x26,x9,x8              ; 选当前 0x38 stride record
0x10022c808  stp  x20,x28,[x8,#0x20]        ; String
0x10022c80c  ldr  x9,[x19,#0xb8]
0x10022c810  stp  x9,x10,[x8,#0x30]         ; 两个既有字段
0x10022c814  mov  w9,#3
0x10022c818  strb w9,[x8,#0x40]             ; type=3
```

**中文解释。** `0x10022c7fc` 是数组长度更新；`0x10022c818` 才是 type byte 的唯一直接写入。`+0x30` 写的是从 `ctx+0xb8` 和 frame 临时 `x10` 带来的两个 machine words，不能读成常数 3。

### 5. 已证实：type=7/8/9 的选择优先级；业务名未证实

```asm
0x10022c934  ldr  w8,[x19,#0xa8]
0x10022c938  cmp  w8,#0
0x10022c93c  mov  w8,#9
0x10022c940  csel w8,w8,w24,ne
0x10022c944  ldr  w9,[x19,#0xb0]
0x10022c948  cmp  w9,#0
0x10022c94c  mov  w9,#7
0x10022c950  csel w8,w9,w8,ne
0x10022c954  ldr  w9,[x19,#0xd0]
0x10022c958  cmp  w9,#0
0x10022c95c  mov  w9,#8
0x10022c960  csel w22,w9,w8,ne
```

`+0xd0 != 0` 选 8；否则 `+0xb0 != 0` 选 7；否则 `+0xa8 != 0` 选 9；否则沿用 `w24`。metadata/field descriptor 只提供 `TextBlock.type` 字段名，没有 enum case 文本；**3/7/8/9 的业务名称未证实。**

## 三、`CachedTextBlocks`、Codable 及 `v41-txt-chapter-sequences-`

### 1. 已证实：`CachedTextBlocks` 是有唯一字段 `blocks` 的 Swift nominal type；但本轮没有恢复其 Encodable/Decodable witness

**metadata 事实：**
```text
metadata  0x100ac5444
nominal descriptor 0x1009d97cc
field descriptor   0x100aa636c
name               CachedTextBlocks
fields             ["blocks"]
```

descriptor 原始首字：
```text
0x1009d97cc: 50 00 00 80 f4 ff ff ff 4c ab fa ff 9c 16 84 ff
0x100aa636c: 6c 67 f7 ff fe 41 f4 ff 07 00 0c 00 01 00 00 00
```

**中文解释。** 这些数据足以证明类型和字段存在，不能凭 `blocks` 一词推出它已 Codable 或已持久化。已知 `TextBlock` 自身确有 encode/decode 主体（`0x1001ae860` / `0x1001aeb24`，内含 `KeyedEncodingContainer.encode`、`KeyedDecodingContainer.decode`）；但这不是 `CachedTextBlocks` witness 的证据。

### 2. 未证实：`CachedTextBlocks` 的 JSON / UserDefaults / AppStorage / 文件 / SQLite 实际持久化链

二进制导入了如下能力：
```text
0x100971dd8  Foundation.JSONDecoder.decode(_:from:)
0x100971e20  Foundation.JSONEncoder.encode(_:)
0x100972600  Foundation.Data.write(to:options:)
0x100972d20  SwiftUI.AppStorage<Data>.wrappedValue(_:store:)
0x1009753cc  NSFileHandle.write(contentsOf:)
0x1009756b4  String.write(to:atomically:encoding:)
```
但对这些 stub、`CachedTextBlocks` metadata/descriptor、以及 key literal 做静态直接引用检查，没有得到将 `CachedTextBlocks` 实例/metadata 连到上述任一 API 的 caller。故：**实际介质与序列化格式未证实。**

### 3. 已证实：`v41-txt-chapter-sequences-` 被 `0x10022f824` 直接拼入 Swift String key；未证实其交给哪个存储 API

```asm
0x10022f860  adrp x8,0x1009bb000
0x10022f864  add  x8,x8,#0xb40             ; 0x1009bbb40 literal
0x10022f870  ...
0x10022f874  mov  x0,#0x1a                 ; 26 bytes
0x10022f87c  bl   append...ySSF
```

随后构造器将入参字段、`-indent`、`-paragraph` 追加进 key：
```asm
0x10022f908..f920  append "-indent"
0x10022f924         ldr d0,[x19,#0x28]
...
0x10022f9c0..f9dc  append "-paragraph"
0x10022f9e0         ldr d0,[x19,#0x40]
```

**中文解释。** key prefix 的消费者已经闭合为“缓存键生成器”，不再是孤立 literal；但是该构造器返回 String 后到 UserDefaults、文件或数据库的实际读取/写入，仍没有静态闭环，故不得称其为某种具体持久化。

## 四、收口、可实现伪代码、待验证

### 1. 本轮闭合的最小实现模型

```swift
// 已证实：predicate 对 LF 命中，空 subsequence 不省略。
let pieces: [Substring] = input.split(
    maxSplits: .max,
    omittingEmptySubsequences: false,
    whereSeparator: { $0 == "\n" }
)

for piece in pieces {
    let line = String(piece)                // CRLF 的 CR 此时仍属于前一候选
    if line.isEmpty {                        // 0x10022bc5c..bda4 绕过分类
        continue                             // “一般累计副作用”未在此伪代码断言
    }
    if specialPredicate(line) {              // x23>=1 且 0x1002409d4 bit0=1
        appendTemp38(text: line.trimmingCharacters(in: .whitespaces), type: 3)
    }
}
```

### 2. 已证实/未证实边界汇总

* **已证实：** LF 是唯一分隔符；`omittingEmptySubsequences=false`；空候选生成后仍入候选数组，但被分类长度/空串门绕开；CR 留在初始 LF 前候选；type=3 写 `record+0x40`；`ctx+0x44` 是 `+0xd0|+0xb0|+0xa8`。
* **未证实：** CR 是否在某一具体 `CharacterSet.whitespaces` trim 分支后被移除；空行是否以其他方式影响段落累计/offset；type 3/7/8/9 的业务 case 名；`CachedTextBlocks` 的 Codable witness 和真实落盘介质。

### 3. 下一步建议

1. 在真机对 `"A\r\n\r\nB\n"` 于 `0x10022ba14`、`0x10022bc6c`、`0x10022c7b4` 观察 String UTF-8/UTF-16，分别验证 CR 在 title trim 后的最终去留及空行对 offset/段落的作用。
2. 对 `0x1009d97cc` 相关 Swift conformance records/witness table 作相对指针解码，再从 witness 的 indirect `blr` 向 JSON/API caller 回溯。
3. 在运行时对 `JSONEncoder.encode`、`JSONDecoder.decode`、`NSUserDefaults setObject:forKey:` / `object(forKey:)`、文件写 API 设断点，记录 key 是否以 `v41-txt-chapter-sequences-` 开头及参数动态类型是否为 `CachedTextBlocks`。
