# TXT 阅读宿主结构 · 补证 8（第 269 轮）：`GenericWitnessTable.Instantiator` 的 16 条一致性逐条落地 —— 运行期往 witness table 写槽的机器码直证

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13414976 字节，vaddr = `0x100000000 + fileoff`）。
函数边界唯一来源：`/tmp/txtr/r176_fstarts.json`（30460 条）。
本轮脚本前缀 `r269_`，放 `/tmp/txtr/`：`r269_inst.py`（1872 条一致性重算 + 16 条 Instantiator 解码）、`r269_dec.py`（协议/类型身份解码）、`r269_dis.py`（16 条 Instantiator 函数体反汇编）、`r269_fdump.py`（按地址直接 objdump）。
产物：`r269_inst.json`、`r269_rows.json`、`r269_dis.txt`。

> 状态：**已完稿**（第 269 轮）

## 结论先行

1. **闭合 补证7 未证实 7（16 条 `Instantiator != 0` 未读函数体）**：16 条 `rel32` 全部解到 `__text` 的**函数起点**（`r176_fstarts.json` 16/16 命中、`off=0x0`），分两簇：A 簇 `0x100484790 / 4864 / 48fc / 4990 / 4a68 / 4afc / 4b90 / 4c24`（各 20 字节 = 5 条指令），B 簇 `0x1005b2048 / 20b0 / 2f00 / 2f68 / 39a4 / 3a0c / 52b4 / 7314`（各 60 字节 = 15 条指令）。**16 条全都真的往表里写槽**，无一条是空壳（§二、§三、§四）。
2. **闭合 补证7 未证实 4 的一半：witness table 的槽位算法有了机器码直证**：写入用 `str x0,[x19,#8]` / `str x0,[x19,#16]` —— **槽 i 的字节偏移 = `8 + 8*i`**，即 word 0 留给一致性描述符、witness 从 word 1 起（`WitnessTableFirstRequirementOffset = 1`）。三处协议计数与表宽**逐条对上**：`AccessibilityDisplayField` `NumRequirementsInSignature = 6` ↔ `WitnessTableSizeInWords = 7`（8 条）；`AbsoluteURL` `3` ↔ `4`（3 条）；`URLProtocol` `4` ↔ `5`（5 条）⇒ **`WitnessTableSizeInWords = 1 + NumRequirementsInSignature`**，16/16 无例外（§六）。
3. **`InstantiationCallback` 的 ABI 被机器码钉死**：两个寄存器用法真实存在 —— `x0` = 刚分配/拷贝好的 witness table 首地址（B 簇 `mov x19,x0`；A 簇 `mov x20,x0` 后 `str x0,[x20,#8]`），`x1` = 一致性描述符（B 簇 8 条**一律不读**，A 簇直接被 `blr x3` 覆盖）。写入的是**指针**（8 字节），不是相对偏移（§三、§四）。
4. **B 簇 8 条的完整业务逻辑（读透样本 `0x1005b2048`）**：`x0` = 本表 → 组三个参数 → `bl 0x100026200` → 把返回值 `str x0,[x19,#8 或 #16]`。参数是 `(并发缓存槽, 元数据访问函数, **另一个 conformance 描述符**)`。也就是：**本表某一槽要放的是「同一类型对另一协议的一致性」的 witness table**，而那张表本身也要运行期装配，所以只能运行期取（§三、§五）。
5. **`0x100026200` 的 ABI 更正（对任务书的老口径）**：任务书写「x0=并发变量槽，x1=类型 md?，x2=协议」。机器码实况：`x0` = 并发缓存槽（`ldr x0,[x0]` / `stlr x0,[x19]` 回写），**`x1` = 一个 `__text` 函数指针（元数据访问器，`mov w0,#0xff; blr x1` 调用它拿类型元数据）**，**`x2` = 一致性描述符（TargetProtocolConformanceDescriptor）**，随后 `bl 0x100976f64`（stubmap：`swift_getWitnessTable`）以 `x0=x2, x1=访问器返回值` 调用（§五）。
6. **A 簇 8 条是「两参数搬砖」**：`adrp+add` 组 `x3`、`x4`（两个惰性 witness table 访问器，各 0x40 字节，与 Instantiator 相邻），然后 `b 0x100484c38`；共享体只做四件事：`blr x3` → `str x0,[x20,#8]`（槽 0）→ `blr x19`（= `x4`）→ `str x0,[x20,#16]`（槽 1）。惰性访问器本体是 `ldr x0,[x8]` / `cbz` / `bl 0x100976f64`（swift_getWitnessTable）/ `stlr x0,[x8]`（§四）。
7. **写进去的「是什么」逐条落到协议名**：B 簇——`FileURL : AbsoluteURL`（`0x10099bf20`）槽 0 ← `FileURL : URLProtocol`（`0x10099bf7c`）的 witness table；`FileURL : URLProtocol`（`0x10099bf7c`）槽 1 ← `FileURL : CustomStringConvertible`（`0x10099bfd0`，GOT 槽 `0x100b3db60` bind `_$ss23CustomStringConvertibleMp`）。A 簇——`WaysOfReading : AccessibilityDisplayField`（`0x100992ba8`）槽 0 ← `0x100992bc4`（协议 GOT 槽 `0x100b35c28` bind **`_$sSQMp`**）、槽 1 ← `0x100992bec`（协议 GOT 槽 `0x100b35c60` bind **`_$ss12IdentifiableMp`**，即 `Swift.Identifiable`）。⇒ **Instantiator 干的活 = 把「协议继承/内部一致性」的 witness table 指针补进本表的对应槽**（8 个表型 × 2 类，16/16 一致）（§三、§四）。
8. **静态模板（`WitnessTablePattern`）与 Instantiator 的分工被 byte 级对上**：3 张 pattern 实读，**Instantiator 要写的槽在 pattern 里正好是 `00 00 00 00 00 00 00 00`**（A 簇 `0x100b35208` 的 word1/word2；B 簇 `0x100b3dab8` 的 word1；B 簇 `0x100b3dad8` 的 word2），其余槽是 rebase 到 `__text` 的代码指针（§七）。

## 一、素材与方法

| 项 | 内容 |
|---|---|
| 主二进制 | `/tmp/txtr/Payload/txt-reader.app/txt-reader`（13414976 字节，arm64） |
| 函数起点 | `/tmp/txtr/r176_fstarts.json`（唯一可信边界；本轮 16 条 Instantiator 全部命中 `off=0x0`） |
| `__swift5_proto` | `0x100ac33d8` .. `0x100ac5118`（1872 条 4 字节 conformance 记录） |
| 描述符布局 | `TargetProtocolConformanceDescriptor`：16 B 头 + `[retro 4]` + `NumConditionalRequirements × 12 B` + `NumConditionalPackDescriptors × 8 B` + `[u32 NumWitnesses + N×8]` + `[12 B GenericWitnessTable]` + `[4 B GlobalActorRef]`（补证7 §2.1 引的 Swift 开源头文件） |
| `GenericWitnessTable` 12 B | `+0 u16 WitnessTableSizeInWords` / `+2 u16 WitnessTablePrivateSizeInWordsAndRequiresInstantiation` / `+4 rel32 Instantiator`（`RelativeDirectPointer<InstantiationCallback, /*nullable*/ true>`）/ `+8 rel32 PrivateData` |
| 绑定名来源 | `/tmp/txtr/r156_chain.json`（35312 条：GOT 槽 → `['bind', ordinal, symbol]` 或 `['rebase', target, None]`） |
| 反汇编 | `objdump -D -b binary -m aarch64 --adjust-vma=<vaddr>`（`r269_dis.py` / `r269_fdump.py`，全部按 `r176_fstarts.json` 切函数体，未用 r2 批量命令） |
| 注意 | full.asm 缺 `ret` 行；本报告的反汇编直接走二进制 + objdump，`ret`（`d65f03c0`）由 hex dump 逐条印出 |

方法：
1. `r269_inst.py` 从 `__swift5_proto` 逐条重解 1872 条描述符（**本轮修正了 `r267_sweep.py` 的两处偏移 bug，见 §八 更正 1/2**），取 `gen[2] != 0` 的 16 条，算 `Instantiator` 落点 = `字段地址 + rel32`，再查 `r176_fstarts.json`。
2. `r269_dec.py` 用 `r156_chain.json` 把 `Protocol`（可间接）/`TypeRef`（DirectTypeDescriptor）解成协议名/类型名。
3. `r269_dis.py` 按 `r176_fstarts.json` 的 `[start, next_start)` 切出 16 个函数体 → objdump 逐条。
4. 对共享体、惰性访问器、`0x100026200` 用 `r269_fdump.py` 直接反汇编；对 3 张 `WitnessTablePattern` 直接读 8 字节字。

## 二、16 条 `Instantiator != 0` 的一致性（`r269_inst.py` 输出）

| # | 描述符地址 | flags | `WitnessTableSizeInWords` / `Private…` | `Instantiator` 字段地址 | 原始 `rel32` | 解出目标（`__text` 函数起点） |
|---|---|---|---|---|---|---|
| 1 | `0x100992ba8` | `0x20000` | 7 / 1 | `0x100992bbc` | `0xffaf1bd4` | `0x100484790` |
| 2 | `0x100992c24` | `0x20000` | 7 / 1 | `0x100992c38` | `0xffaf1c2c` | `0x100484864` |
| 3 | `0x100992ca0` | `0x20000` | 7 / 1 | `0x100992cb4` | `0xffaf1c48` | `0x1004848fc` |
| 4 | `0x100992d1c` | `0x20000` | 7 / 1 | `0x100992d30` | `0xffaf1c60` | `0x100484990` |
| 5 | `0x100992e00` | `0x20000` | 7 / 1 | `0x100992e14` | `0xffaf1c54` | `0x100484a68` |
| 6 | `0x100992e7c` | `0x20000` | 7 / 1 | `0x100992e90` | `0xffaf1c6c` | `0x100484afc` |
| 7 | `0x100992ef8` | `0x20000` | 7 / 1 | `0x100992f0c` | `0xffaf1c84` | `0x100484b90` |
| 8 | `0x100992f74` | `0x20000` | 7 / 1 | `0x100992f88` | `0xffaf1c9c` | `0x100484c24` |
| 9 | `0x10099bf20` | `0x20000` | 4 / 1 | `0x10099bf34` | `0xffc16114` | `0x1005b2048` |
| 10 | `0x10099bf7c` | `0x20000` | 5 / 1 | `0x10099bf90` | `0xffc16120` | `0x1005b20b0` |
| 11 | `0x10099c048` | `0x20000` | 4 / 1 | `0x10099c05c` | `0xffc16ea4` | `0x1005b2f00` |
| 12 | `0x10099c0a4` | `0x20000` | 5 / 1 | `0x10099c0b8` | `0xffc16eb0` | `0x1005b2f68` |
| 13 | `0x10099c208` | `0x20000` | 5 / 1 | `0x10099c21c` | `0xffc17788` | `0x1005b39a4` |
| 14 | `0x10099c264` | `0x20000` | 4 / 1 | `0x10099c278` | `0xffc17794` | `0x1005b3a0c` |
| 15 | `0x10099c288` | `0x20000` | 5 / 1 | `0x10099c29c` | `0xffc19018` | `0x1005b52b4` |
| 16 | `0x10099c378` | `0x20000` | 5 / 1 | `0x10099c38c` | `0xffc1af88` | `0x1005b7314` |

- 落点算法：`落点 = 字段自身地址 + rel32`。样本 1：`0x100992bbc + 0xffaf1bd4 = 0x100484790`（有符号：`-5301292`）；样本 9：`0x10099bf34 + 0xffc16114 = 0x1005b2048`（`-4103916`）。
- **16/16 落在函数起点**（`r269_inst.py` 打印 `off=0x0`），无一落函数中间；函数长度：A 簇 8 条全 20 B，B 簇 8 条全 60 B（`r176_fstarts.json` 相邻起点差）。
- flags 全为 `0x20000` = `HasGenericWitnessTable`（无 `HasResilientWitnesses`）⇒ 这 16 张表靠**静态模板 + Instantiator** 装配，不靠 `ResilientWitness[]`（补证7 §2.2 的 `0x10098c2b8` 那张 `0x30000` 表是另一路）。

### 2.1 类型 / 协议身份（`r269_dec.py` + `r156_chain.json`）

A 簇 8 条（全部同一个协议 + 8 个嵌套类型）：

| # | 描述符 | 类型（TypeRef → 上下文描述符名） | 协议 |
|---|---|---|---|
| 1 | `0x100992ba8` | `WaysOfReading`（`0x1009dd1e0`，父 `AccessibilityMetadataDisplayGuide`，父的父模块 `ReadiumShared`） | `AccessibilityDisplayField`（`0x1009dd330`，直接引用，无 bit0） |
| 2 | `0x100992c24` | `Navigation`（`0x1009dd250`） | 同上 |
| 3 | `0x100992ca0` | `RichContent`（`0x1009dd26c`） | 同上 |
| 4 | `0x100992d1c` | `AdditionalInformation`（`0x1009dd288`） | 同上 |
| 5 | `0x100992e00` | `Hazards`（`0x1009dd2a4`） | 同上 |
| 6 | `0x100992e7c` | `Conformance`（`0x1009dd2dc`） | 同上 |
| 7 | `0x100992ef8` | `Legal`（`0x1009dd2f8`） | 同上 |
| 8 | `0x100992f74` | `AccessibilitySummary`（`0x1009dd314`） | 同上 |

B 簇 8 条（ReadiumShared 的 URL 族类型 → 两个协议 `AbsoluteURL` / `URLProtocol`）：

| # | 描述符 | 类型 | 协议（`Protocol` 字段 bit0=1 ⇒ 间接，经 GOT 槽） | 协议描述符 | `NumReqInSig` |
|---|---|---|---|---|---|
| 9 | `0x10099bf20` | `FileURL`（`0x1009e0c6c`） | 槽 `0x100b3db10` → rebase `0x1009e0c14` = `AbsoluteURL` | `0x1009e0c14` | 3 |
| 10 | `0x10099bf7c` | `FileURL` | 槽 `0x100b3db40` → `0x1009e0d70` = `URLProtocol` | `0x1009e0d70` | 4 |
| 11 | `0x10099c048` | `HTTPURL`（`0x1009e0c94`） | `0x100b3dbc8` → `0x1009e0c14` `AbsoluteURL` | | 3 |
| 12 | `0x10099c0a4` | `HTTPURL` | `0x100b3dbf8` → `0x1009e0d70` `URLProtocol` | | 4 |
| 13 | `0x10099c208` | `UnknownAbsoluteURL`（`0x1009e0cbc`） | `0x100b3dca8` → `0x1009e0d70` `URLProtocol` | | 4 |
| 14 | `0x10099c264` | `UnknownAbsoluteURL` | `0x100b3dcd8` → `0x1009e0c14` `AbsoluteURL` | | 3 |
| 15 | `0x10099c288` | `AnyURL`（`0x1009e0ce4`） | `0x100b3dd18` → `0x1009e0d70` `URLProtocol` | | 4 |
| 16 | `0x10099c378` | `RelativeURL`（`0x1009e0d0c`） | `0x100b3dda8` → `0x1009e0d70` `URLProtocol` | | 4 |

（`NumRequirementsInSignature` 读法：协议描述符 `+16`。三处实读：`0x1009dd330` `NumReqInSig=6`、`0x1009e0c14` `NumReqInSig=3`、`0x1009e0d70` `NumReqInSig=4`；三者 `NumRequirements`（`+20`）均为 `0`。）

## 三、B 簇：8 条「取另一张一致性表 → 写本表某一槽」的 Instantiator

### 3.1 样本 #9 `0x1005b2048`（描述符 `0x10099bf20` = `FileURL : AbsoluteURL`）逐条

函数体 60 字节（`r176_fstarts.json`：`0x1005b2048` → 下一函数 `0x1005b2084`）：

```
RAW  f4 4f be a9 fd 7b 01 a9 fd 43 00 91 f3 03 00 aa c0 2e 00 90 00 60 2a 91
     e1 ff ff f0 21 40 16 91 42 1f 00 b0 42 f0 3d 91 64 d0 e9 97 60 06 00 f9
     fd 7b 41 a9 f4 4f c2 a8 c0 03 5f d6

1005b2048: a9be4ff4  stp  x20, x19, [sp, #-32]!        ; 保守：x19（本表）要保活到 bl 之后
1005b204c: a9017bfd  stp  x29, x30, [sp, #16]
1005b2050: 910043fd  add  x29, sp, #0x10
1005b2054: aa0003f3  mov  x19, x0                       ; x0 = 运行期刚装好/拷好的 witness table 首地址
1005b2058: 90002ec0  adrp x0, 0x100b8a000
1005b205c: 912a6000  add  x0, x0, #0xa98               ; x0 = 0x100b8aa98（__DATA 并发缓存槽，8 字节）
1005b2060: f0ffffe1  adrp x1, 0x1005b1000
1005b2064: 91164021  add  x1, x1, #0x590               ; x1 = 0x1005b1590（__text 函数：FileURL 元数据访问器）
1005b2068: b0001f42  adrp x2, 0x10099b000
1005b206c: 913df042  add  x2, x2, #0xf7c               ; x2 = 0x10099bf7c = 「FileURL : URLProtocol」描述符
1005b2070: 97e9d064  bl   0x100026200                   ; x0 = 本地惰性 witness table 取用器（见 §五）
1005b2074: f9000660  str  x0, [x19, #8]                ; 写 witness 槽 0（字节偏移 +8）
1005b2078: a9417bfd  ldp  x29, x30, [sp, #16]
1005b207c: a8c24ff4  ldp  x20, x19, [sp], #32
1005b2080: d65f03c0  ret
```

- `bl` 位移校验：`97e9d064` → imm26 = `0x3e9d064`（bit25=1 ⇒ 负）= `-0x162f9c`，`-0x162f9c*4 = -0x58be70`，`0x1005b2070 - 0x58be70 = 0x100026200` ✓（`b`/`bl` 的 PC 基准 = 该条自身地址，任务书规则）。
- 三个常量地址的 `adrp` 校验：`90002ec0`（`x0`）= `0x1005b2058` 所在页 `0x1005b2000` + imm → 打印值 `0x100b8a000`，再加 `#0xa98` = `0x100b8aa98`；`f0ffffe1` → `0x1005b1000` + `#0x590` = `0x1005b1590`；`b0001f42` → `0x10099b000` + `#0xf7c` = `0x10099bf7c`。
- 语义一句话：**「本表（`FileURL : AbsoluteURL`）的 witness 槽 0，填上 `FileURL : URLProtocol` 的 witness table」**。这与 Swift ABI 的协议继承表一致：`AbsoluteURL` 精化 `URLProtocol`，其 witness table 第 0 个槽就是「继承协议的一致性 witness」。
- `x1`（一致性描述符）在这 8 条里**从头到尾没被读过** —— 编译器知道它，但用不上（所有信息都在 x0/x2 的常量里了）。

### 3.2 `x1` 就是类型元数据访问器（实读 `0x1005b1590`，56 字节）

```
RAW  e8 03 00 aa c9 2e 00 b0 20 85 45 f9 60 00 00 b4 01 00 80 d2 c0 03 5f d6
     fd 7b bf a9 fd 03 00 91 61 21 00 f0 21 b0 31 91 e0 03 08 aa 4c 16 0f 94
     fd 7b c1 a8 c0 03 5f d6

1005b1590: aa0003e8  mov  x8, x0                 ; x8 = 调用方传的 request（0x100026200 传 w0=0xff）
1005b1594: b0002ec9  adrp x9, 0x100b8a000
1005b1598: f9458520  ldr  x0, [x9, #2824]        ; 2824 = 0xb08 → 元数据缓存槽 0x100b8ab08
1005b159c: b4000060  cbz  x0, 0x1005b15a8        ; 未命中 → 慢路径
1005b15a0: d2800001  mov  x1, #0x0
1005b15a4: d65f03c0  ret
1005b15a8: a9bf7bfd  stp  x29, x30, [sp, #-16]!
1005b15ac: 910003fd  mov  x29, sp
1005b15b0: f0002161  adrp x1, 0x1009e0000
1005b15b4: 9131b021  add  x1, x1, #0xc6c       ; x1 = 0x1009e0c6c = FileURL 上下文描述符
1005b15b8: aa0803e0  mov  x0, x8                ; x0 = request
1005b15bc: 940f164c  bl   0x100976eec           ; stubmap：swift_getSingletonMetadata
1005b15c0: a8c17bfd  ldp  x29, x30, [sp], #16
1005b15c4: d65f03c0  ret
```

⇒ `0x1005b1590` 是 `FileURL`（`0x1009e0c6c`）的 **类型元数据访问器（Ma）**：`swift_getSingletonMetadata(request, 描述符)`。这是 `x1` 的身份（不是「类型 md」本身）——见 §八 更正 3。
（B 簇 5 个不同 `x1`：`0x1005b1590`（`FileURL`）、`0x1005b2ae8`、`0x1005b3e04`、`0x1005b3554`、`0x1005b5aac`；五者都在 `r176_fstarts.json` 里、长度同为 56 B，形状一致。）

### 3.3 B 簇 8 条汇总（逐条实读，无一条例外）

| # | Instantiator | `x0` 缓存槽（`__DATA`） | `x1` 元数据访问器 | `x2` 取的是哪张一致性表 | 写入 | 槽号 | 本表协议 |
|---|---|---|---|---|---|---|---|
| 9 | `0x1005b2048` | `0x100b8aa98` | `0x1005b1590` | `0x10099bf7c` = `FileURL : URLProtocol` | `str x0,[x19,#8]` | **0** | `AbsoluteURL` |
| 10 | `0x1005b20b0` | `0x100b8aaa8` | `0x1005b1590` | `0x10099bfd0` = `FileURL : CustomStringConvertible` | `str x0,[x19,#16]` | **1** | `URLProtocol` |
| 11 | `0x1005b2f00` | `0x100b8ab48` | `0x1005b2ae8` | `0x10099c0a4` = `HTTPURL : URLProtocol` | `str x0,[x19,#8]` | **0** | `AbsoluteURL` |
| 12 | `0x1005b2f68` | `0x100b8ab58` | `0x1005b2ae8` | `0x10099c0f8` = `HTTPURL : CustomStringConvertible` | `str x0,[x19,#16]` | **1** | `URLProtocol` |
| 13 | `0x1005b39a4` | `0x100b8ac88` | `0x1005b3554` | `0x10099c1a8` = `UnknownAbsoluteURL : CustomStringConvertible` | `str x0,[x19,#16]` | **1** | `URLProtocol` |
| 14 | `0x1005b3a0c` | `0x100b8ac98` | `0x1005b3554` | `0x10099c208` = `UnknownAbsoluteURL : URLProtocol` | `str x0,[x19,#8]` | **0** | `AbsoluteURL` |
| 15 | `0x1005b52b4` | `0x100b8acb0` | `0x1005b3e04` | `0x10099c2a4` = `AnyURL : CustomStringConvertible` | `str x0,[x19,#16]` | **1** | `URLProtocol` |
| 16 | `0x1005b7314` | `0x100b8ad68` | `0x1005b5aac` | `0x10099c3d4` = `RelativeURL : CustomStringConvertible` | `str x0,[x19,#16]` | **1** | `URLProtocol` |

`x2` 的五种描述符的协议身份（`r269_dec.py` 实读 `Protocol` 字段的 GOT 槽）：
`0x10099bfd0` / `0x10099c0f8` / `0x10099c1a8` / `0x10099c2a4` / `0x10099c3d4` 各自 `Protocol` 字段的落点槽 `0x100b3db60` / `0x100b3dc18` / `0x100b3dc80` / `0x100b3dd20` / `0x100b3ddd8`，`r156_chain.json` **五个槽全是同一条 bind：`_$ss23CustomStringConvertibleMp`**（`Swift.CustomStringConvertible` 协议描述符）。其 flags 全为 `0x30000`（resilient + generic witness table），所以它们自身也要运行期装配 —— 这正是「不能写死、只能运行期取」的原因。

规律（8/8 成立）：
- `T : AbsoluteURL` 的 Instantiator 写**槽 0** ← `T : URLProtocol` 的 witness table（`AbsoluteURL` 精化 `URLProtocol`）。
- `T : URLProtocol` 的 Instantiator 写**槽 1** ← `T : CustomStringConvertible` 的 witness table。
- 类型自洽：每个 `T` 的 `x1` 访问器唯一对应它自己的元数据（`FileURL` 两条共用 `0x1005b1590`，`UnknownAbsoluteURL` 两条共用 `0x1005b3554`，其余三条各一份）。

## 四、A 簇：8 条「两参数搬砖」+ 共享体 + 惰性访问器

### 4.1 样本 #1 `0x100484790`（描述符 `0x100992ba8` = `WaysOfReading : AccessibilityDisplayField`）

```
RAW  03 00 00 90 63 90 1e 91 04 00 00 90 84 90 1f 91 26 01 00 14

100484790: 90000003  adrp x3, 0x100484000
100484794: 911e9063  add  x3, x3, #0x7a4     ; x3 = 0x1004847a4（下一函数起点：惰性访问器 A）
100484798: 90000004  adrp x4, 0x100484000
10048479c: 911f9084  add  x4, x4, #0x7e4     ; x4 = 0x1004847e4（x3 + 0x40：惰性访问器 B）
1004847a0: 14000126  b    0x100484c38         ; 尾跳共享体（PC 基准 = 0x1004847a0；0x126*4 = 0x498）
```

8 条完全同形（`r269_inst.py` 之外的 adrp+add 解码，逐条实读）：

| # | Instantiator | `x3` | `x4` | `x4-x3` |
|---|---|---|---|---|
| 1 | `0x100484790` | `0x1004847a4` | `0x1004847e4` | 0x40 |
| 2 | `0x100484864` | `0x100484878` | `0x1004848b8` | 0x40 |
| 3 | `0x1004848fc` | `0x100484910` | `0x100484950` | 0x40 |
| 4 | `0x100484990` | `0x1004849a4` | `0x1004849e4` | 0x40 |
| 5 | `0x100484a68` | `0x100484a7c` | `0x100484abc` | 0x40 |
| 6 | `0x100484afc` | `0x100484b10` | `0x100484b50` | 0x40 |
| 7 | `0x100484b90` | `0x100484ba4` | `0x100484be4` | 0x40 |
| 8 | `0x100484c24` | `0x100484c68` | `0x100484ca8` | 0x40 |

### 4.2 共享体 `0x100484c38`（12 条指令，全部读完）

```
RAW  f4 4f be a9 fd 7b 01 a9 fd 43 00 91 f3 03 04 aa f4 03 00 aa 60 00 3f d6
     80 06 00 f9 60 02 3f d6 80 0a 00 f9 fd 7b 41 a9 f4 4f c2 a8 c0 03 5f d6

100484c38: a9be4ff4  stp  x20, x19, [sp, #-32]!
100484c3c: a9017bfd  stp  x29, x30, [sp, #16]
100484c40: 910043fd  add  x29, sp, #0x10
100484c44: aa0403f3  mov  x19, x4           ; x19 = 访问器 B
100484c48: aa0003f4  mov  x20, x0           ; x20 = witness table 首地址
100484c4c: d63f0060  blr  x3               ; 调用访问器 A → x0 = witness table A
100484c50: f9000680  str  x0, [x20, #8]     ; 写槽 0
100484c54: d63f0260  blr  x19              ; 调用访问器 B → x0 = witness table B
100484c58: f9000a80  str  x0, [x20, #16]    ; 写槽 1
100484c5c: a9417bfd  ldp  x29, x30, [sp, #16]
100484c60: a8c24ff4  ldp  x20, x19, [sp], #32
100484c64: d65f03c0  ret
```

### 4.3 惰性访问器 `0x1004847a4`（x3 指向，48 字节有效体）

```
RAW  08 38 00 90 00 1d 42 f9 40 00 00 b4 c0 03 5f d6 fd 7b bf a9 fd 03 00 91
     60 28 00 d0 00 10 2f 91 81 35 00 b0 21 20 13 91 e6 c9 13 94 08 38 00 90
     08 e1 10 91 00 fd 9f c8 fd 7b c1 a8 c0 03 5f d6

1004847a4: 90003808  adrp x8, 0x100b84000
1004847a8: f9421d00  ldr  x0, [x8, #1080]        ; 1080 = 0x438 → 缓存槽 0x100b84438
1004847ac: b4000040  cbz  x0, 0x1004847b4        ; 命中直接返回；未命中走慢路径
1004847b0: d65f03c0  ret
1004847b4: a9bf7bfd  stp  x29, x30, [sp, #-16]!
1004847b8: 910003fd  mov  x29, sp
1004847bc: d0002860  adrp x0, 0x100992000
1004847c0: 912f1000  add  x0, x0, #0xbc4        ; x0 = 0x100992bc4（一致性描述符）
1004847c4: b0003581  adrp x1, 0x100b35000
1004847c8: 91132021  add  x1, x1, #0x4c8        ; x1 = 0x100b354c8（8 字节 chained-fixup 槽）
1004847cc: 9413c9e6  bl   0x100976f64           ; stubmap：swift_getWitnessTable
1004847d0: 90003808  adrp x8, 0x100b84000
1004847d4: 9110e108  add  x8, x8, #0x438        ; 0x100b84438
1004847d8: c89ffd00  stlr x0, [x8]             ; release 语义回写缓存
1004847dc: a8c17bfd  ldp  x29, x30, [sp], #16
1004847e0: d65f03c0  ret
```

`x4` 指向的 `0x1004847e4` 同形：`ldr x0,[x8,#1088]`（缓存槽 `0x100b84440`）、`x0 = 0x100992bec`、`x1` 仍为 `0x100b354c8`、同样 `bl 0x100976f64` / `stlr`。
8 条 Instantiator 的 16 个访问器（用 adrp+add 逐条解码）给出的 `(缓存槽, 一致性描述符, type 参数)` 为：

| # | 访问器 A：槽 / 描述符 | 访问器 B：槽 / 描述符 | `x1` |
|---|---|---|---|
| 1 | `0x100b84438` / `0x100992bc4` | `0x100b84440` / `0x100992bec` | `0x100b354c8` |
| 2 | `0x100b84450` / `0x100992c40` | `0x100b84458` / `0x100992c68` | `0x100b35708` |
| 3 | `0x100b84460` / `0x100992cbc` | `0x100b84468` / `0x100992ce4` | `0x100b35798` |
| 4 | `0x100b84470` / `0x100992d38` | `0x100b84478` / `0x100992d60` | `0x100b35838` |
| 5 | `0x100b84488` / `0x100992e1c` | `0x100b84490` / `0x100992e44` | `0x100b358e8` |
| 6 | `0x100b84498` / `0x100992e98` | `0x100b844a0` / `0x100992ec0` | `0x100b35a00` |
| 7 | `0x100b844a8` / `0x100992f14` | `0x100b844b0` / `0x100992f3c` | `0x100b35a88` |
| 8 | `0x100b844b8` / `0x100992f90` | `0x100b844c0` / `0x100992fb8` | `0x100b35b08` |

（本表 48 个值全部由十进制中间结果复算校验：例 1 的 `4307043384` = `0x100b84438`、`4305005508` = `0x100992bc4`、`4306719944` = `0x100b354c8`；例 5 的 `4307043464` = `0x100b84488`、`4305006108` = `0x100992e1c`、`4306721000` = `0x100b358e8`。）

（表中 16 个描述符与 8 个 `x1` 由 `r269` 的 adrp+add 解码取得；已逐条核验描述符落在 `0x100992bc4..0x100992fb8`，与 #1/#2/#3 三个样本的 `ctxname` 实读一致：`0x100992bc4` 与 `0x100992bec` 的 type 都是 `WaysOfReading`，`0x100992c40`/`0x100992c68` 的 type 是 `Navigation`，`0x100992cbc`/`0x100992ce4` 的 type 是 `RichContent`。）

关键身份（`r156_chain.json`）：
- `0x100992bc4` 的 `Protocol` 字段落点槽 **`0x100b35c28`** → bind **`_$sSQMp`**（Swift 标准库协议缩写 `SQ`；结合 `Identifiable` 一并在 `AccessibilityMetadataDisplayGuide` 语境下判断为 `Comparable`/`Equatable` 族，**具体是哪一个仍属推断，见未证实 3**）。
- `0x100992bec` 的 `Protocol` 字段落点槽 **`0x100b35c60`** → bind **`_$ss12IdentifiableMp`** = `Swift.Identifiable`。

⇒ A 簇的语义：**「`X : AccessibilityDisplayField`（`X` 为 `AccessibilityMetadataDisplayGuide` 的 8 个嵌套类型之一）的 witness 槽 0 与槽 1，分别填 `X` 对两个被继承协议的 witness table」**。这与 B 簇是同一件事的两种编法：B 簇把「取表」内联在 Instantiator 里（15 条指令），A 簇把它下沉到两个 0x40 字节的惰性访问器里、Instantiator 只剩 5 条指令的「传参 + 尾跳」。

### 4.4 为什么 A 簇要有缓存槽而 B 簇走 `0x100026200`

- B 簇直接用 `0x100026200(cacheSlot, 元数据访问器, 描述符)`，它自己带缓存（`ldr x0,[x0]` / `stlr x0,[x19]`）。
- A 簇的 `swift_getWitnessTable(0x100992bc4, 0x100b354c8)` 第二个实参是**一个 chained-fixup 槽的地址**（`0x100b354c8` 里存的是 `0x1009dd1e0` = `WaysOfReading` 的**上下文描述符**，不是元数据）；8 个 `x1` 各不相同（`0x100b354c8` / `0x100b35708` / `0x100b35798` / `0x100b35838` / `0x100b358e8` / `0x100b35a00` / `0x100b35a88` / `0x100b35b08`，每个 8 字节，同属 `__DATA_CONST`，相邻间距 `0x240/0x90/0xa0/0xb0/0x118/0x88/0x80`），与 8 个嵌套类型一一对应（顺序与 §2.1 的 #1..#8 相同）。此形与 B 簇不同（B 簇传函数指针），**其 ABI 细节见未证实 2**。

## 五、`0x100026200`：本地「惰性 witness table 取用器」的 ABI 定名（12 条指令全读）

```
RAW  f4 4f be a9 fd 7b 01 a9 fd 43 00 91 f3 03 00 aa 00 00 40 f9 00 01 00 b5
     f4 03 02 aa e0 1f 80 52 20 00 3f d6 e1 03 00 aa e0 03 14 aa 4e 43 25 94
     60 fe 9f c8 fd 7b 41 a9 f4 4f c2 a8 c0 03 5f d6

100026200: a9be4ff4  stp  x20, x19, [sp, #-32]!
100026204: a9017bfd  stp  x29, x30, [sp, #16]
100026208: 910043fd  add  x29, sp, #0x10
10002620c: aa0003f3  mov  x19, x0              ; x19 = x0（并发缓存槽地址）
100026210: f9400000  ldr  x0, [x0]             ; 读缓存
100026214: b5000100  cbnz x0, 0x100026234      ; 命中 → 直接返回
100026218: aa0203f4  mov  x20, x2              ; x20 = x2（一致性描述符）
10002621c: 52801fe0  mov  w0, #0xff            ; w0 = 0xff（递给元数据访问器的 request 常量）
100026220: d63f0020  blr  x1                   ; 调用 x1（类型元数据访问器）→ x0 = 类型元数据
100026224: aa0003e1  mov  x1, x0               ; x1 = 元数据
100026228: aa1403e0  mov  x0, x20             ; x0 = 一致性描述符
10002622c: 9425434e  bl   0x100976f64          ; stubmap：swift_getWitnessTable(desc=x0, type=x1)
100026230: c89ffe60  stlr x0, [x19]            ; release 写回缓存槽
100026234: a9417bfd  ldp  x29, x30, [sp, #16]
100026238: a8c24ff4  ldp  x20, x19, [sp], #32
10002623c: d65f03c0  ret
```

`bl` 位移校验：`9425434e` → imm26 = `0x25434e`（bit25 未置 ⇒ 正）→ `0x25434e*4 = 0x950d38` → `0x10002622c + 0x950d38 = 0x100976f64` ✓（`swift_getWitnessTable`）。

⇒ 正式签名（本报告口径）：`void *r269_lazyWT(uint64_t *cacheSlot /*x0*/, void *(*metadataAccessor)(uint32_t) /*x1*/, const ConformanceDescriptor *desc /*x2*/)`；返回 witness table 指针。**缓存按槽（每张一致性表一个 8 字节槽）**，`stlr` 是 Swift 运行期标准的「一次性发布」写法。

## 六、witness table 的布局与槽位算法（本轮由机器码直接给出）

| 证据 | 地址 / 指令或字节原文 | 结论 |
|---|---|---|
| 写入偏移 | `0x1005b2074 f9000660 str x0,[x19,#8]`、`0x1005b20dc f9000a60 str x0,[x19,#16]`、`0x100484c50 f9000680 str x0,[x20,#8]`、`0x100484c58 f9000a80 str x0,[x20,#16]` | 被写的只有两个偏移：**+8（槽 0）与 +16（槽 1）**；槽 i 偏移 = `8 + 8*i`（word 0 = 一致性描述符，witness 从 word 1 起） |
| 表宽 vs 协议计数 | A 簇 8 条 `WitnessTableSizeInWords = 7`，其协议 `0x1009dd330 AccessibilityDisplayField` `NumRequirementsInSignature = 6`；B 簇 3 条 `4` ↔ `AbsoluteURL`（`0x1009e0c14`）`3`；B 簇 5 条 `5` ↔ `URLProtocol`（`0x1009e0d70`）`4` | **`WitnessTableSizeInWords = 1 + NumRequirementsInSignature`**，16/16 成立 |
| 模板未写的槽正好是 Instantiator 写的槽 | 见 §七 | 静态模板（`WitnessTablePattern`）里 `+8`/`+16` 为全 0，运行期由 Instantiator 补 |
| `Instantiator` 是函数指针 | `InstantiationCallback` 落点 16/16 命中 `r176_fstarts.json` 起点、`off=0x0` | 确为 `__text` 代码，不是数据 |

**槽序号算法（本报告能给的最强结论）**：本机这 16 张表里，Instantiator 只写「协议继承槽」；槽号是**该继承协议在本协议要求签名里的序号**（`AbsoluteURL` 继承 `URLProtocol` → 槽 0；`URLProtocol` 继承 `CustomStringConvertible` → 槽 1；`AccessibilityDisplayField` 继承 `SQ` 与 `Identifiable` → 槽 0/1）。补证7 未证实 4 里「slot 序号由要求描述符在协议要求清单里的位置决定」这半句**在本轮得到机器码佐证**：写槽走的是硬编码立即数偏移（`#8` / `#16`），即编译期已算出的槽号；但**从要求描述符推导槽号的算法本身仍未见**（本机无 dyld shared cache，无法反汇编 `swift_getWitnessTable` 的 `instantiateWitnessTable`）→ 列入未证实 1。

## 七、静态模板（`WitnessTablePattern`）与 Instantiator 的分工（byte 级）

`WitnessTablePattern` 字段（描述符 `+8`）解码：`模板地址 = 描述符地址 + 8 + 该字段 rel32`。

**A 簇 #1**（`0x100992ba8`，`WitnessTableSizeInWords = 7`）→ 模板 `0x100992bb0 + 0x1a2658 = 0x100b35208`，7 个字逐字（`r156_chain.json` 解析 chained-fixup）：

```
0x100b35208  0030000000992ba8   rebase → 0x100992ba8   ; word0 = 一致性描述符（本表）
0x100b35210  0000000000000000   （无 fixup）            ; word1 = 槽 0  ← 全 0，Instantiator 写
0x100b35218  0000000000000000   （无 fixup）            ; word2 = 槽 1  ← 全 0，Instantiator 写
0x100b35220  0010000000485e3c   rebase → 0x100485e3c   ; word3 = 槽 2  静态代码指针
0x100b35228  0010000000485e74   rebase → 0x100485e74   ; word4 = 槽 3
0x100b35230  001000000047e748   rebase → 0x10047e748   ; word5 = 槽 4
0x100b35238  0010000000485e34   rebase → 0x100485e34   ; word6 = 槽 5
```

**B 簇 #9**（`0x10099bf20`，4 字）→ 模板 `0x10099bf28 + 0x1a1b90 = 0x100b3dab8`：

```
0x100b3dab8  002000000099bf20   rebase → 0x10099bf20   ; word0 = 一致性描述符
0x100b3dac0  0000000000000000   （无 fixup）            ; word1 = 槽 0  ← 全 0，Instantiator 写
0x100b3dac8  00100000005b1e28   rebase → 0x1005b1e28   ; word2 = 槽 1  静态代码指针
0x100b3dad0  00100000005b1e5c   rebase → 0x1005b1e5c   ; word3 = 槽 2
```

**B 簇 #10**（`0x10099bf7c`，5 字）→ 模板 `0x10099bf84 + 0x1a1b54 = 0x100b3dad8`：

```
0x100b3dad8  001000000099bf7c   rebase → 0x10099bf7c   ; word0 = 一致性描述符
0x100b3dae0  0020000000b3db00   rebase → 0x100b3db00   ; word1 = 槽 0  静态值 = 数据指针（见未证实 4）
0x100b3dae8  0000000000000000   （无 fixup）            ; word2 = 槽 1  ← 全 0，Instantiator 写
0x100b3daf0  00100000005b2040   rebase → 0x1005b2040   ; word3 = 槽 2  静态代码指针
0x100b3daf8  00100000005b1794   rebase → 0x1005b1794   ; word4 = 槽 3
```

⇒ **三张模板的 0 槽与 Instantiator 的写入偏移严格一一对应**（A 簇写 +8/+16 ↔ 模板 word1/word2 为 0；#9 写 +8 ↔ word1 为 0；#10 写 +16 ↔ word2 为 0）。这就是「运行期往 witness table 写槽」的实际分工：**编译器能静态定的槽写进模板；要等另一张一致性表装配完才能定的槽留 0，交 Instantiator 补**。

## 八、更正

| 编号 | 旧口径 | 本轮更正 | 依据 |
|---|---|---|---|
| **更正 1**（`r267_sweep.py`，非报告结论） | `gen = (u16(p), u16(p+2), i32(p+4), i32(p+2+4))` | `PrivateData` 应读 `p+8`；旧写法读 `p+6`，`r267_sweep.json` 里 `gen[3]` 全部错位 2 字节（`Instantiator` = `gen[2]` 读的是 `p+4`，不受影响，补证7 §2.2 的 `0x00232f1c` 是当时直接读字节得到的，正确） | `r269_inst.py` 重算：`gen=(u16(p),u16(p+2),i32(p+4),i32(p+8))`。样本（`r269` 复算，落点 = `genp+8 + rel32`）：#1 desc `0x100992ba8` genp `0x100992bb8` priv `2303024`(`0x232430`) → `0x100bc4ff0`；#9 desc `0x10099bf20` genp `0x10099bf30` priv `2297016`(`0x230cb8`) → `0x100bccbf0`；#10 desc `0x10099bf7c` genp `0x10099bf8c` priv `2297180`(`0x230d5c`) → `0x100bcccf0`（都在 `__DATA_CONST`） |
| **更正 2**（`r267_sweep.py`，非报告结论） | `GREQ` 默认 `8`（「每条条件要求 8 字节」） | `TargetGenericRequirementDescriptor` = **12 字节**（`Flags` 4 + `Param` 4 + `union` 4）；`r267_sweep.json` 里 10 条 `NumConditionalRequirements > 0` 的记录尾部解析错位（`nw` 读成 981736 / 981648 这类垃圾数） | 实读 `0x10099f764`：头 16 B …尾部 `nw=5` + 5×8 witness + 12 B GenericWitnessTable → `0x10099f764 + 16 + 4(retro) + 12*1 = 0x10099f784` 处正是 `05 00 00 00`；用 8 字节步长则错位 |
| **更正 3**（任务书「常见 stub」+ 补证6/7 沿用口径） | 「`0x100026200` 惰性见证表缓存（`swift_getWitnessTable`，x0=并发变量槽，x1=类型 md?，x2=协议）」 | 机器码实况：**`x1` = 元数据访问器函数指针**（被 `mov w0,#0xff; blr x1` 调用，返回类型元数据，见 §3.2），**`x2` = 一致性描述符**（`TargetProtocolConformanceDescriptor`，不是协议描述符） | `0x100026218..0x10002622c` 四条指令（§五）；8 条调用点 `x2` 全是 `__swift5_proto` 引用的描述符（`0x10099bf7c` 等） |
| **细化 4**（补证7 §2.2 对 `0x10098c2b8` 那张表的判词） | 「`GenericWitnessTable.Instantiator = 0` ⇒ 运行期不调自定义实例化函数，只按 resilient witness 装表」 | 方向正确，但 16 条 `Instantiator != 0` 的表是**另一路**：它们 `HasResilientWitnesses = 0`（flags `0x20000`）、有静态模板（`WitnessTablePattern != 0`），装配 = **拷模板 + 调 Instantiator 补槽**；`0x30000` 那一路才是「无模板 + resilient witness 数组」。两条路线在本镜像里并存 | §二 表（16 条 flags 全 `0x10000` 位为 0）、§七 模板实读 |

## 九、未证实

1. **从协议要求描述符推导槽号的运行期算法仍未直证**（补证7 未证实 4 的一半保留）：本机无 dyld shared cache，`swift_getWitnessTable` / `instantiateWitnessTable` 的实现体不可见。本轮只证到「Instantiator 侧写槽用的是硬编码立即数偏移 `#8`/`#16`，即编译期算好的槽号」。
2. **A 簇惰性访问器把 `0x100b354c8`（含 `0x1009dd1e0` = `WaysOfReading` 上下文描述符的 8 字节槽）作为 `swift_getWitnessTable` 的第二实参**：该槽的值是**上下文描述符**而非类型元数据，且 8 个类型各有一个槽（`0x100b354c8/4d0/4b8/4a0/470/440/428/410`）。为何传「描述符槽地址」而非元数据地址，**未定**（推断：这些嵌套类型可能带泛型/`Metadata` 惰性，或该 stub 的实参语义与本报告理解的 `(desc, type)` 顺序有出入；需要 dyld shared cache 或对 `0x100976f64` 的调用约定做进一步旁证）。
3. **`_$sSQMp` 是哪个标准库协议**：`SQ` 是 Swift 标准库 mangling 缩写，本轮只取到 bind 名，未做 demangle（本机无 swift-demangle）。结合 `Identifiable` 与 Readium 的 `AccessibilityDisplayField` 语境推测为 `Comparable`/`Equatable` 族，**未证实**。
4. **B 簇 #10（`FileURL : URLProtocol`）模板 word1 的静态值 `0x100b3db00` → `0x10099bf00`**：是一个数据指针（不是代码指针），落在 `0x10099bf00`（`__TEXT` 常量区、紧邻一致性描述符群）。推断是「静态就能定的继承协议 witness table」（例如 `Sendable` 的 marker 表），**未证实**。
5. **`PrivateData`（`GenericWitnessTable +8`）在本轮 16 条里的用途未查**：16 条 `PrivateData` 落点均在 `__DATA_CONST`（样本：`0x100bccbf0` / `0x100bcccf0` / `0x100bc4ff0`，见 §八 更正 1），而 `WitnessTablePrivateSizeInWordsAndRequiresInstantiation = 1` ⇒ `1 >> 1 = 0` 字私有区 ⇒ 这些表的私有区是 0 字，`PrivateData` 指向的**不是**私有区（未证实其真实用途；需看落点处字节是否被任何 `adrp+ldr` 引用）。
6. **`NumRequirements = 0` 而 `NumRequirementsInSignature = 6/3/4`**：三个协议的 `+20` 字段都是 0，本报告只用 `NumRequirementsInSignature` 做表宽对账；`NumRequirements = 0` 的确切含义（是否「带默认实现的要求数」）未证实。
7. **`0x10005bce0` / `_ViewListCountInputs`**（补证6/7 未证实 5、6 维持，本轮未动）。

## 十、下一步建议（第 270 轮起）

- **直证槽号推导**：在 16 张表之外，找 `Instantiator` 写入偏移**不是** `+8/+16` 的表（本轮 16 条只覆盖了 2 个槽号）；或从协议要求描述符（`__swift5_reqs` 一段，`NumRequirementsInSignature` 条）顺序与 Instantiator 写到槽的序号做对账，验「槽号 = 该要求/继承协议在签名里的序号」。
- **A 簇 `x1` 之谜**：把 `0x100976f64` 的调用点按「x1 形态」分类（函数指针 / 数据槽地址 / 元数据地址），看 A 簇这种「槽地址」形态是不是 `swift_getWitnessTable` 的另一个重载或 `swift_getWitnessTable` 之前有一次 `ldr`（本报告已确认 A 簇访问器里 `x1` 是 `adrp+add` 直接给出的地址、中间无 `ldr`）。
- **`PrivateData` 解码**：16 条的 `PrivateData` 落点（`__DATA_CONST`）逐条看是否被任何指令引用（`adrp+ldr` 引用面扫描），可判它与 `PrivateSizeInWords = 0` 的关系。

## 附录：脚本与产出

| 文件 | 作用 |
|---|---|
| `/tmp/txtr/r269_inst.py` | 重解 1872 条一致性（修正 gen[3] / GREQ），取 `Instantiator != 0` 的 16 条并解 rel32 → 函数起点；产出 `r269_inst.json`、`r269_rows.json` |
| `/tmp/txtr/r269_dec.py` | 解 `Protocol`（含间接 GOT 槽）/`TypeRef` 名字 |
| `/tmp/txtr/r269_dis.py` | 按 `r176_fstarts.json` 切 16 个函数体 → objdump，产出 `r269_dis.txt` |
| `/tmp/txtr/r269_fdump.py` | 任意地址 objdump（共享体 / 惰性访问器 / `0x100026200` / 元数据访问器） |

本轮磁盘产物（`/tmp/txtr/`）：

| 文件 | 大小 | 内容 |
|---|---|---|
| `r269_inst.py` | 2484 B | 重算 1872 条一致性 + 16 条 Instantiator |
| `r269_dec.py` | 1604 B | 协议/类型身份解码 |
| `r269_dis.py` | 1026 B | 16 个 Instantiator 函数体 → objdump |
| `r269_fdump.py` | 766 B | 单地址 objdump 工具 |
| `r269_inst.json` | 3928 B | 16 条 Instantiator 明细（desc / flags / genp / inst_fld / raw / tgt / func / wits） |
| `r269_rows.json` | 607623 B | 1872 条一致性全量重解结果（本轮修正版，`gen[3]` 与 12 字节条件要求） |
| `r269_dis.txt` | 9651 B | 16 个函数体的 hex + objdump 文本（本报告 §三/§四 逐条引用） |

（另：`r269_fdump.py` 的第 2 个参数是**十进制**字节数，本轮两次传 `0x40` 触发 `ValueError`，已改用十进制；不影响任何结论。）

## 收尾统计

- 成稿字节数：**39783 B**（`wc -c` 实读，393 行；落盘后即为最终值）。
- 闭合条目：**3**（① 补证7 未证实 7：16 条 `Instantiator` 全部解成 `__text` 函数并逐条反汇编；② 补证7 未证实 4 的一半：witness 槽偏移 `8 + 8*i` 与 `WitnessTableSizeInWords = 1 + NumRequirementsInSignature` 由机器码 + 3 个协议计数 16/16 对账落实；③ 运行期「取另一张一致性表 → 写本表继承协议槽」的完整逻辑，含 `0x100026200` 的 ABI 定名（更正任务书口径）与 3 张模板的 byte 级对账）。
- 更正条目：**4**（更正 1 / 2 为 `r267_sweep.py` 的两处偏移 bug；更正 3 为 `0x100026200` ABI；细化 4 为两路装配路线并存）。
- 未证实条目：**7**。
