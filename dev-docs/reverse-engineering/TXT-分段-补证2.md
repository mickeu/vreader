# TXT 分段补证 2：`continuesParagraph`、扫描上下文 `+0x40` 的置位闭环

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）；vaddr=`0x100000000 + fileoff`。  
> 取证原则：下列“事实”均有地址和指令/机器码；不能从静态证据推出的业务命名明确写作“未证实”。

## 结论

1. **闭环成立：`TextBlock.continuesParagraph` 的一般记录值，确为当前扫描上下文栈对象 `ctx+0x40` 的低位；而 `ctx+0x40` 的非零写唯一在该扫描函数内定位为 `0x10022c478: str w8,[x19,#0x40]`，且此前 `0x10022c474: mov w8,#1`。**数据链：`0x10022c478`（置 1）→ `0x10022c6d8/0x10022c6fc`（读至 `w27`）→ `0x10022c964: and w24,w27,#1` → `0x10022cbd4: strb w24,[TextBlock,#0x50]`。
2. **置 1 的直接控制条件已闭合，但不等同于“上一行末尾标点”。**置位块 `0x10022c470..c478` 由两个已证实的前驱进入：
   - `0x10022c390: tbz w25,#0,0x10022c3fc` 的未跳转路径，仅当当前 `Rule.flagB` 低位为 1；且仅当 `Rule.kind != 2`（`0x10022c3a4..c3ac`）才直达置位。
   - 或 `flagB==0` 分支中，`0x10022c410: b.ge 0x10022c458`（比较 `x23` 与 `-[NSString length]` 的返回 `x0`）的到达路径；随后只有 `Rule.kind != 2`（`0x10022c468..c46c`）才直达置位。
   两条路径最终均在 `0x10022c474..c478` 写常数 `1`。`flagB` 与“匹配结果长度”分别来自规则表/Objective-C 字符串操作；**该置位条件是 TXT 章节规则处理条件，不是已经证实的正文末字符判定。**
3. **清零条件已闭合：**`0x10022c6e0: str wzr,[x19,#0x40]`（字节 `7f4200b9`）仅由 `0x10022c654: tbz w20,#0,0x10022c6e0` 进入；`w20` 是 `0x10022c620: cset w20,eq`，比较是 `0x10022c61c: cmp w28,#1`。因此该条清零发生在 `w28 != 1` 时；但 `w28` 的业务意义、以及 `ctx+0x40` 是否应名为“上一记录续段状态”，**未证实**。
4. **`x19` 是栈上上下文，不是 Swift heap 对象。**函数入口 `0x10022b890`：`0x10022b8ac: sub sp,sp,#0x270`、`0x10022b8b0: mov x19,sp`，故 `[x19+0x40]` 是该调用栈帧内偏移 `0x40` 的 32-bit 临时状态槽。没有 `swift_allocObject` 为它分配对象的证据；不能把它强称为类/结构体实例。
5. `TextBlock` 的 `+0x40/+0x44/+0x48/+0x50/+0x51` 是**另一个对象**的内联数组元素布局，不能同 `ctx+0x40` 混为同一类型。`+0x50` 可由 field metadata 和写指令确认为 `continuesParagraph` Optional 的值槽；`+0x40` 为字段 `type`；`+0x44/+0x48/+0x51` 无法由现有 field metadata 单独命名，详见“布局”。

## 1. `ctx+0x40 → continuesParagraph` 的逐指令 SSA 链

### 1.1 置 1

```asm
0x10022c470  mov  x23, #0
0x10022c474  mov  w8, #1              ; bytes: 28 00 80 52
0x10022c478  str  w8, [x19,#0x40]     ; bytes: 68 42 00 b9
```

故事实为 `*(uint32_t *)(ctx+0x40) = 1`，不是 `strb`，也不是由 `bl` 的 `w0` 直接写入。

### 1.2 读取、掩码、写入 TextBlock

```asm
0x10022c6d8  ldr  w27,[x19,#0x40]     ; bytes: 7b 42 40 b9
; 或清零支路后的相同读取：
0x10022c6fc  ldr  w27,[x19,#0x40]     ; bytes: 7b 42 40 b9
...
0x10022c964  and  w24,w27,#1          ; bytes: 78 03 00 12
...
0x10022cba4  mov  w8,#0x38
0x10022cba8  madd x8,x26,x8,x21       ; x8 = 当前 0x38-byte TextBlock 元素
...
0x10022cbd4  strb w24,[x8,#0x50]      ; bytes: 18 41 01 39
```

直接可实现的数据流：

```c
uint32_t state40 = *(uint32_t *)((uint8_t *)ctx + 0x40);
textBlock->continuesParagraph_payload = (uint8_t)(state40 & 1);
```

### 1.3 清零块与其条件

```asm
0x10022c61c  cmp  w28,#1
0x10022c620  cset w20,eq
...
0x10022c654  tbz  w20,#0,0x10022c6e0
...
0x10022c6e0  str  wzr,[x19,#0x40]     ; bytes: 7f 42 00 b9
0x10022c6fc  ldr  w27,[x19,#0x40]
```

等价控制流（只陈述寄存器层面）：

```c
if (w28 != 1) ctx->state40 = 0;
w27 = ctx->state40;
```

`w28` 在此前支路来自 `mov x28,x0` 或由规则/匹配路径保存；其业务语义尚未恢复。因此“何时清零”的机器条件已证实，“为什么从文本角度清零”未证实。

## 2. `ctx+0x40 = 1` 的前驱与条件

扫描函数的规则循环从 `0x10022c288` 起；每项规则为 0x20 字节：

```asm
0x10022c2f0  ldr  x8,[x19,#0x50]
0x10022c2f4  add  x8,x8,x24,lsl #5
0x10022c2f8  ldrb w27,[x8]            ; Rule.kind
0x10022c2fc  ldp  x9,x23,[x8,#8]      ; rule regex / 对象
0x10022c300  ldrb w25,[x8,#0x18]      ; Rule.flagB
```

### 前驱 A：`flagB` 低位为 1，且 `kind != 2`

```asm
0x10022c390  tbz  w25,#0,0x10022c3fc
0x10022c394  mov  x28,#0
0x10022c398  mov  x0,#0
0x10022c3a4  mov  x22,x27
0x10022c3a8  cmp  w22,#2
0x10022c3ac  b.ne 0x10022c470
```

因此此路径满足：`(Rule.flagB & 1) != 0 && Rule.kind != 2`，即到达 `state40=1`。若 `kind==2`，转去 `0x10022c3b0`，不会直接进入置位块。

### 前驱 B：`flagB` 低位为 0，且比较满足 `x23 >= [objc object length]`，且 `kind != 2`

```asm
0x10022c3fc  ... objc_msgSend          ; 调 selector（地址经 GOT）
0x10022c408  bl   objc_msgSend
0x10022c40c  cmp  x23,x0
0x10022c410  mov  x22,x27
0x10022c414  b.ge 0x10022c458
...
0x10022c458  mov  x28,#0
0x10022c45c  mov  x0,#0
0x10022c468  cmp  w22,#2
0x10022c46c  b.ne 0x10022c470
```

这条路径的可证实条件为：进入 `0x10022c458` 的比较分支 + `Rule.kind != 2`。由于 selector 名在当前无重定位应用的静态输出中未恢复，且 `x23` 来源是前面分支保存的值，不能把该比较虚构为“行长度”“末尾标点”或“段落长度”。

### 置位后的路径并非立即写 TextBlock

```asm
0x10022c47c  cmp  w22,#3
0x10022c480  b.ne 0x10022c6fc
0x10022c484  cbz  x0,0x10022c6cc
```

置位后会继续走规则类型/字符串处理；最终 `0x10022c6d8` 或 `0x10022c6fc` 才将状态装入 `w27`。因此不能把 `ctx+0x40=1` 与一次无条件的 block append 等同。

## 3. `x19` / 上下文类型与分配点核查

### 3.1 这是 0x270-byte 栈帧中的地址，不是分配对象

```asm
0x10022b890  stp x28,x27,[sp,#-0x60]!
...
0x10022b8a8  add x29,sp,#0x50
0x10022b8ac  sub sp,sp,#0x270
0x10022b8b0  mov x19,sp
0x10022b8b4  mov x20,x1
0x10022b8b8  mov x21,x0
```

`x19=sp` 后，所有 `[x19,#...]` 都是本函数 frame-local slots。所谓“在 `0x10022bb64` 附近为 x19 指向对象找 `swift_allocObject`”的前提不成立：`0x10022bb64` 之前已在 `0x10022b8b0` 直接赋 `x19=sp`；该函数没有为 ctx 调用 `swift_allocObject`。

### 3.2 该大函数的入参和调用者

函数入口为 `0x10022b890`。调用者已定位：

```asm
0x10024320c  mov x0,x23
0x100243210  mov x1,x25
0x100243214  bl  0x10022b890
0x100243218  mov x28,x0
```

所以 ABI 层事实是：调用时 `x0=x23`、`x1=x25`；调用后 `x0` 为返回对象/值的第一 word，立即保存为 `x28` 并在 `0x10024321c: ldr x21,[x0,#0x10]` 使用。`x0/x1` 的 Swift 源级类型及 `x23/x25` 的具体来源，在本轮未恢复，**未证实**。

## 4. TextBlock 类型、字段元数据与写布局

### 4.1 字段描述符事实

`__swift5_fieldmd` 描述符在 `0x100aa5114`，头 16 bytes：

```text
24 82 fc ff 00 00 00 00 00 00 0c 00 09 00 00 00
```

即 `FieldDescriptor` 的 record size=`0x0c`、numFields=`9`。9 个 record 每个 12 bytes；字段名相对地址必须按题给规则 `record_addr + 12 + FieldNameRel` 计算。该描述符对应的字段名完整字符串依次为：

```text
id, bookId, title, startOffset, endOffset, index, type,
chapterStartOffset, continuesParagraph
```

相关反射字符串地址（完整字段名起点，而不是 record 的 rel 目标中间地址）包括：

```text
0x100a95085 "bookId\0"
0x100a9508c "startOffset\0"
0x100a95098 "endOffset\0"
0x100a950a2 "index\0"
0x100a950a8 "type\0"
0x100a950b0 "chapterStartOffset\0"
0x100a950d0 "continuesParagraph\0"
```

类型 context descriptor `0x1009d8ecc` 的 type name 指向 `0x100980b48 "TextBlock\0"`；它的 field descriptor 指向 `0x100aa5114`。所以 `TextBlock` 和字段名均为元数据直接证据。

### 4.2 0x38-byte 元素中的已证实布局

一般 append 块：

```asm
0x10022cba4  mov  w8,#0x38
0x10022cba8  madd x8,x26,x8,x21
0x10022cbac  stp  x20,x25,[x8,#0x20]
0x10022cbb4  stp  x9,x10,[x8,#0x30]
0x10022cbb8  strb w22,[x8,#0x40]      ; type
0x10022cbc8  stur w10,[x8,#0x41]
0x10022cbcc  str  w9,[x8,#0x44]
0x10022cbd0  str  x27,[x8,#0x48]
0x10022cbd4  strb w24,[x8,#0x50]      ; continuesParagraph payload
0x10022cbd8  strb w23,[x8,#0x51]
```

字段顺序与已见写入足以确定：

| TextBlock 偏移 | 已证实内容 | 对应反射字段/限制 |
|---|---|---|
| `+0x40` | `strb w22`；特殊记录路径 `0x10022c818: mov w9,#3; strb w9,[x8,#0x40]` | `type`，已证实 |
| `+0x41` | `stur w10,[x8,#0x41]` | `type` 后的 ABI 填充/相邻存储，未证实字段名 |
| `+0x44` | `str w9,[x8,#0x44]` | 未证实字段名 |
| `+0x48` | `str x27,[x8,#0x48]` | `chapterStartOffset` 的 payload/Optional 存储区这一解释与字段顺序相符，但精确 Optional ABI 未证实 |
| `+0x50` | `strb w24`；字段 metadata 最后一字段 | `continuesParagraph` 的 payload byte，已证实 |
| `+0x51` | `strb w23` | `continuesParagraph` 的相邻 Optional tag / ABI byte 的可能性存在，但**未证实**；不得另命名 |

特别注意：`TextBlock+0x40`（type）与 `ctx+0x40`（栈帧状态槽）地址偏移相同、对象不同。

## 5. 与行/分页字符集函数的旁证

### 5.1 `0x100247458` / `0x100247480`：字符集位置搜索，不在 TXT recognizer 调用链内

函数入口是 `0x100247458`（`0x100247480` 为其内部指令）；它构造字符串 `"\\n。！？!?；;"` 的 `CharacterSet` 并扫描 Unicode scalar：

```asm
0x10024751c  adrp x8,0x1009bb000
0x100247520  add  x8,x8,#0xc10       ; "\\n。！？!?；;"
0x100247530..538  CharacterSet.charactersIn
0x100247674..67c  CharacterSet.contains(UnicodeScalar)
```

caller `0x1002262cc`：先按 UTF-16 offset 构造位置（`0x100226260..2a0`），随后：

```asm
0x1002262c0  mov x0,x20
0x1002262c4  mov x1,x24
0x1002262c8  mov x2,x27
0x1002262cc  bl  0x100247458
0x1002262f8  bl  0x100247354        ; 紧随以返回 offset 继续切/处理
```

caller `0x10035f9cc`：以常量 Swift String 和一个 UTF-16 offset 调用；窗口上限 `0x4b0`（1200）可直接见于：

```asm
0x10035f9a8  adds x8,x21,#0x4b0
0x10035f9b8  cmp  x9,x8
0x10035f9bc  csel x3,x9,x8,lt
0x10035f9c0  mov  x0,#0
0x10035f9c4  mov  x1,#-0x2000000000000000
0x10035f9c8  mov  x2,x21
0x10035f9cc  bl   0x100247458
```

二 caller 均不位于 `0x10022b890..0x10022cdf0` 的 TXTChapterRecognizer 扫描函数中，且该函数内部不写 `[*,#0x50]` TextBlock 字段。因此它与行分割/分页窗口有关的迹象存在，但**与 `continuesParagraph` 的调用链未证实**，不得把其标点集当作续段判定集合。

### 5.2 `0x10035f9cc` 所在函数的可证实行为

它按 UTF-16 index 计算一个开始位置，再以 `start+0x4b0` 与总 UTF-16 count 取较小值，调用 `0x100247458` 找边界，随后 `0x100247354` 基于该位置继续处理。后续还写入经 Swift runtime field-offset 表取出的对象字段（`0x10035fa60..faac`）。

**事实层结论：这是一个有限 UTF-16 窗口的文本边界搜索/对象构建路径；是否为分页、排版或行分割，因函数所属类型与上层 caller 未恢复，未证实。**

## 6. 严格伪代码

```c
// ctx 为 0x10022b890 的栈帧；不是堆对象。
// 以下仅表达已还原控制流，变量业务名不是事实。
void set_state40_from_rule(/* Rule kind, flagB, and prior values */) {
    if ((rule_flagB & 1) != 0) {
        if (rule_kind != 2) {
            ctx->state40 = 1;                  // 0x10022c474..c478
        }
    } else {
        if (x23 >= objc_msgSend_result && rule_kind != 2) {
            ctx->state40 = 1;                  // 0x10022c40c..c46c, c474..c478
        }
    }
}

void observed_clear_and_append(/*...*/) {
    if (w28 != 1) {                            // 0x10022c61c..c620, c654
        ctx->state40 = 0;                      // 0x10022c6e0
    }
    uint32_t w27 = ctx->state40;               // 0x10022c6d8/c6fc
    block->continuesParagraph_payload = w27 & 1; // 0x10022c964/cbd4
}
```

不允许写成如下未经证实伪代码：

```c
// 未证实，禁止当结论：
continuesParagraph = !terminalPunctuation(lastCharacterOfPreviousLine);
```

## 未证实清单与检索范围

1. **业务语义**：`ctx+0x40==1` 是否应解释为“上一行延续段”“章节/标题记录延续”或其他含义，未证实。已覆盖：`0x10022b890..0x10022cdf0` 的 Capstone/ r2 线性反汇编、全部 `[x19,#0x40]` 读写；该范围内非零写只有 `0x10022c478`。
2. **置一分支中的 selector / `x23` 语义**：`0x10022c3fc..c410` 的 `objc_msgSend` selector 经 GOT 间接读取，当前静态反汇编未还原其名称；`x23` 在多条路径载入/转换，未完成 SSA 到源级 Swift。因此不命名为字符数或末字符。
3. **TextBlock Optional ABI**：`continuesParagraph` 的 `+0x50/+0x51` 两字节如何编码 nil/Some，未证实；本报告只确认一般 append 对 `+0x50` 写 `state40&1`，同一块对 `+0x51` 写 `w26&1`，而该路径已见前驱将 `w26=0`。
4. **`+0x44/+0x48/+0x51` 的字段名**：field metadata 给出字段顺序但不含运行时 physical offsets；除 `type` 和最后字段 payload 外，不能仅按相邻存储强行命名。
5. **`0x100247458` 的业务模块**：已检索其直接 BL caller `0x1002262cc`、`0x10035f9cc` 并恢复 UTF-16 窗口行为；未完成各 caller 的 type context / 最上层入口，故“分页/行分割”仍为未证实。
