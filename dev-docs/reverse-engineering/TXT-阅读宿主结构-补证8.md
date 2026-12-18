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

