# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证17

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（上界 `0x100977344`，**漏所有 `ret`** = `0xd65f03c0`）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。
承接：`TXT-阅读宿主结构-补证16.md` §四「未证实」3/4/5/6/7。本轮脚本前缀 `r386a_`，全部放 `/tmp/txtr/`。

> 状态：**第 386 轮 A 支 · 完成**（4 条点名条目：1 闭合、2 口径闭合主体未证实、3 标定闭合 + mangled 未证实、4 闭合 4/5）
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证17.md`
> 范围：4 条点名条目（1 `GenericRequirementDescriptor` 逐条解码；2 96 个 delta>0 类尾随对象建模；3 `TargetGenericWitnessTable` 尾随块标定 + Hashable witness 第 0 条 mangled name；4 一致性运行时落表验证）

## 一、结论汇总

| # | 点名条目 | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | `GenericRequirementDescriptor` 逐条解码（12 个泛型类） | **闭合** | 12 类共 **8 条** requirement：`Layout`(Flags=`0x1f`,Layout=0=Class) **5 条**（`Cache`×2 / `Weak`×2 / `_Strong`×1）、`Protocol`(Flags=`0x80`= kind 0 + **hasKeyArgument bit7**) **3 条**（`LRUCache` / `Container` / `OrderedSet`，**全部指向 `_$sSHMp` = Swift.Hashable**）。Params 解出 2 个 mangled 短串：`x`(0x78)=depth0/idx0、`q_`(0x71 0x5f)=depth0/idx**1**（`Cache` 的 2 条 requirement 各对一个参数）。逐类表见 §2.1 |
| 2 | 96 个 `delta>0` 类的尾随对象建模 | **部分闭合 / 主体未证实** | 游走器补 3 处口径后：`delta` 分布 = **zero 236 / pos 96 / last 1 / neg 0**（Σ槽仍 2350）。96 个正 delta 类的尾随首 u32 **恰是 `MethodDescriptorFlags` 取值域**：`0x42`(Getter\|IsAsync) **55**、`0x10043`(ExtraDisc=1,Setter\|IsAsync) **22**、`0x0` **12**、`0x43`(Setter\|IsAsync) **3**、`0xc2` **2**、`0x41`(Init\|IsAsync) **1**、`0x52`(Getter\|Instance\|IsAsync) **1**；即 vtable 之后是**额外的 8 B 方法描述符形记录**（与 GenMeta `emitNonoverriddenMethod` 的「freestanding method descriptor」模板同形）。但 `delta=8` 的 54 类中 **28 个**第 2 字段的解算目标落在**类型描述符**上（如 `0x1009d7410` = enum `EbookLoader`）、**26 个**落非描述符地址，**不能**解释为 `Impl` 函数指针 ⇒ 尾部对象**逐类定性未证实**（§2.2） |
| 3 | `TargetGenericWitnessTable` 尾随块标定 + Hashable witness#0 mangled name | 标定**闭合**（更正 2 处）；mangled name **未证实** | 5 条记录的 GWT 块**定长 12 B**（`u16 SizeInWords` + `u16 PrivSizeAndReqInst` + `rel32 Instantiator` + `rel32 PrivateData`，`r255_ABI_Metadata.h:2735-2773` + `GenProto.cpp:2411-2450`），位于 `rec+0x10+4+8*NumWitnesses`：**5 条全部 `SizeInWords=0`、`PrivSizeAndReqInst=0x0001`（priv=0 / requiresInstantiation=1）、`Instantiator` rel=0（null）**。补证16 的 `0x0100` 是**u32 字词打印错位**（字节 `00 00 01 00` 的两半被读反）。`PrivateData` 解出的 5 个目标全是 **ASCII 符号名文本**（非零初始化数组）⇒ 该字段语义仍**未证实**。Hashable witness#0：requirement 解出 `_$sSHSQTb`（GOT 槽 `0x100b27600`），witness rel 奇数 → `0x100a14785`（清低位 `0x100a14784`），该处**不在**可读 mangled 流起点（首字节 `ff`），**未证实**（§2.3） |
| 4 | 5 条一致性描述符的运行时落表验证 | **闭合（4/5）** | `0x100981818`(RawRepresentable) / `0x100981890`(Equatable) / `0x100982118`(Encodable) / `0x100982140`(Decodable) **各有一处** `adrp+add` 代码引用，落在 4 个「缓存式 witness table 取用器」里：`ldr x0,[x8,#slot]; cbz` 命中缓存即返回，未命中走 `bl 0x100976f64` = **`_swift_getWitnessTable`**（stub→GOT `0x100b1db50`），`stlr x0,[x8]` 回写缓存 ⇒ **resilient 一致性确实走运行时查表并落缓存**。**`0x100981850`（Hashable）零代码引用**，只有 `__swift5_proto` 槽 `0x100ac3784` 指向它 ⇒ 该条落表路径**未证实**（§2.4） |

## 一附、方法

- 只读 `/tmp/txtr/full.asm`、二进制原字节、`/tmp/txtr/r176_fstarts.json`、`r171_fixups.pkl`、`r358_binds.json`、`r156_chain.json`、`r370_adrpx.json`、`r368_stubmap.json`；不改 `进度.md`、不碰 `/tmp/vr-tools`。
- 地址换算 `fileoff = vaddr - 0x100000000`（Python 算）。反汇编 `python3 /tmp/txtr/r326_dump.py <start> <end>`。
- ABI 依据（全部本机源码副本）：`r255_ABI_Metadata.h`（`TargetProtocolConformanceDescriptor` 2875-3120、`TargetGenericWitnessTable` 2735-2774、`TargetResilientWitness` 2673-2688、`TargetClassDescriptor` 4385-4520、`TargetClassInstancePrefixDescriptor` 4370-4379、`TargetMethodDefaultOverrideDescriptor` 684-706）、`r235_MetadataValues.h`（`ConformanceFlags` 814-838、`MethodDescriptorFlags` 444-514、`GenericRequirementKind` 2493-2513、`GenericRequirementFlags` 2515-2596、`TypeContextDescriptorFlags` 2113-2193）、`r267_GenericContext.h`（`TargetGenericRequirementDescriptor` 124-262、`GenericPackShapeDescriptor` 293-310）、`/tmp/irgen_dl/GenProto.cpp:2411-2450`（GWT 发射）、`r366_GenMeta_upstream.cpp:2123-2219`（vtable / freestanding method descriptor）、`r321_mangling.rst:849-850, 1150-1153, 1355-1356`（泛型参数 mangling）。

---

## 二、逐条证据

### 2.1 条目 1：12 个泛型类的 `GenericRequirementDescriptor` 逐条解码（**闭合**）

**结论先行**：12 个泛型类合计 **8 条** requirement（`NumRequirements`：0×5 类、1×6 类、2×1 类）。全部只用两种 kind：**`Layout`（Flags=`0x0000001F`，Layout 值 0 = Class 约束）5 条**、**`Protocol`（Flags=`0x00000080` = kind 0 + hasKeyArgument bit7）3 条**，3 条 Protocol 的 `Type` 字段**全部**指向 `Swift.Hashable`（GOT 槽 `0x100b40670` / `0x100b40a58`，bind `_$sSHMp`）。

#### A. 布局与位定义（源码级）

| 项 | 值 | 原文出处 |
|---|---|---|
| 结构 | 12 B = `{ GenericRequirementFlags Flags(u32); rel32 Param; union{ rel32 Type / rel32 Protocol / u32 Layout / {u16 idx, u16 InvertibleProtocolSet} } }` | `r267_GenericContext.h:124-141` |
| Flags.kind | `Value & 0x1F`；0=Protocol、1=SameType、2=BaseClass、3=SameConformance、4=SameShape、5=InvertedProtocols、**0x1F=Layout** | `r235_MetadataValues.h:2493-2513` + `2571-2573` |
| 其它位 | bit5=`isPackRequirement`(0x20)、**bit7=`hasKeyArgument`(0x80)**、bit8=`isValueRequirement`(0x100) | `r235_MetadataValues.h:2544-2569` |
| `Param` / `Type` | `RelativeDirectPointer`，**基准 = 字段自身地址**（无 +4） | `r267_GenericContext.h:130-134`、补证16 §2.2 E |
| `Protocol` | `TargetRelativeTargetProtocolDescriptorPointer`，**bit0=1 ⇒ 间接**（落到 GOT 槽，槽内 bind 出协议符号名） | `r267_GenericContext.h:137-140`、`r371_symref.py` 口径 |
| `Layout` | `GenericRequirementLayoutKind`，**`Class = 0`** | `r235_MetadataValues.h:2576-2579` |
| 参数描述符 | `GenericParamDescriptor` 1 B/个；本镜像全部 `0x80` = kind 0(Type) + **hasKeyArgument** | `r267_GenericContext.h:82-100` |

#### B. 逐类表（`r386a_genreq.py`，原始字节与解算目标均为实读）

| # | 类 | desc | NumParams / NumReq | 参数描述符字节 | req# | Flags | kind | Param(rel → 目标, mangled) | Type / Layout 目标 |
|---|---|---|---|---|---|---|---|---|---|
| 1 | `AsyncMemoizer` | `0x1009ded4c` | 1 / **0** | `80` | — | — | — | — | — |
| 2 | `Atomic` | `0x1009dedbc` | 1 / **0** | `80` | — | — | — | — | — |
| 3 | `Cache` | `0x1009dee0c` | 2 / **2** | `80 80` | 0 | `0x0000001f` | Layout | `0x1009dee4c`: rel=708654 → **`0x100a8be7e`** `78 00` = `x` | **Layout = 0 (Class)** |
| | | | | | 1 | `0x0000001f` | Layout | `0x1009dee58`: rel=717660 → **`0x100a8e1b8`** `71 5f 00` = `q_` | **Layout = 0 (Class)** |
| 4 | `Weak` | `0x1009e0e28` | 1 / **1** | `80` | 0 | `0x0000001f` | Layout | `0x1009e0e68` → `0x100a8be7e` = `x` | **Layout = 0 (Class)** |
| 5 | `_Strong` | `0x1009e0ea4` | 1 / **1** | `80` | 0 | `0x0000001f` | Layout | `0x1009e0ee4` → `0x100a8be7e` = `x` | **Layout = 0 (Class)** |
| 6 | `LRUNode` | `0x1009e290c` | 1 / **0** | `80` | — | — | — | — | — |
| 7 | `Storage` | `0x1009e295c` | 1 / **0** | `80` | — | — | — | — | — |
| 8 | `LRUCache` | `0x1009e4850` | 2 / **1** | `80 80` | 0 | `0x00000080` | **Protocol**（key=1） | `0x1009e4890` → `0x100a8f624` = `x` | rel=1424857 → `0x100b40671`（bit0=1 间接）→ 槽 **`0x100b40670`** bind **`_$sSHMp`** = **Swift.Hashable** |
| 9 | `Container` | `0x1009e48cc` | 2 / **1** | `80 80` | 0 | `0x00000080` | **Protocol**（key=1） | `0x1009e490c` → `0x100a8f624` = `x` | rel=1424733 → `0x100b40671` → 槽 **`0x100b40670`** = **Swift.Hashable** |
| 10 | `Weak` | `0x1009e4964` | 1 / **1** | `80` | 0 | `0x0000001f` | Layout | `0x1009e49a4` → `0x100a8f624` = `x` | **Layout = 0 (Class)** |
| 11 | `OrderedSet` | `0x1009e4f6c` | 1 / **1** | `80` | 0 | `0x00000080` | **Protocol**（key=1） | `0x1009e4fac` → `0x100a8f624` = `x` | rel=1424037 → `0x100b40a59`（bit0=1）→ 槽 **`0x100b40a58`** bind **`_$sSHMp`** = **Swift.Hashable** |
| 12 | `SharedMutableValue` | `0x1009e7fd4` | 1 / **0** | `80` | — | — | — | — | — |

原始 12 B 记录（`r386a_genreq.py` 逐条 dump；每条紧跟 `VTableHdr` 8 B 前结束）：

```
Cache  req0 @0x1009dee4c: 1f 00 00 00  2e d0 0a 00  00 00 00 00
Cache  req1 @0x1009dee58: 1f 00 00 00  5c f3 0a 00  00 00 00 00
Weak   req0 @0x1009e0e68: 1f 00 00 00  12 b0 0a 00  00 00 00 00
_Strong req0 @0x1009e0ee4: 1f 00 00 00 96 af 0a 00  00 00 00 00
LRUCache req0 @0x1009e4890: 80 00 00 00 90 ad 0a 00 d9 bd 15 00
Container req0 @0x1009e490c: 80 00 00 00 14 ad 0a 00 5d bd 15 00
Weak2  req0 @0x1009e49a4: 1f 00 00 00  7c ac 0a 00  00 00 00 00
OrderedSet req0 @0x1009e4fac: 80 00 00 00 74 a6 0a 00 a5 ba 15 00
```

中文解释（以 `Cache` 为例）：`1f 00 00 00` = Flags `0x1f` ⇒ `GenericRequirementKind::Layout`（`r235_MetadataValues.h:2512`）；`2e d0 0a 00` = rel32 `708654`，基准 = 字段自身地址 `0x1009dee50`，目标 `0x100a8be7e`，该地址 2 字节 `78 00` 即 mangled 参数名 `x`；`00 00 00 00` = Layout 值 0 ⇒ **`Class` 约束**（`GenericRequirementLayoutKind::Class = 0`）。即 `Cache<T: AnyObject, U: AnyObject>`。

以 `LRUCache` 为例：`80 00 00 00` = Flags `0x80` ⇒ kind 0 (`Protocol`) + bit7 `hasKeyArgument`；`90 ad 0a 00` = rel `699792` → 参数名 `x`；`d9 bd 15 00` = rel `1424857`，**为奇数** ⇒ 低 bit 是「间接」标志，实际槽 = `0x100b40670`，GOT fixup 解出 bind 名 `_$sSHMp`（Swift 标准库 `Hashable` 协议描述符的 protocol conformance 间接符号）⇒ `LRUCache<T, U: Hashable>`。

#### C. `Param` 两个 mangled 短串的定性（mangling.rst 逐条对照）

| 串 | 原始字节 | mangling 规则 | 解释 |
|---|---|---|---|
| `x` | `78 00` @`0x100a8be7e`（与 `0x100a8f624` 同一串） | `type ::= 'x'  // generic param, depth=0, idx=0`（`r321_mangling.rst:849`） | **第 1 个泛型参数**（depth 0, idx 0） |
| `q_` | `71 5f 00` @`0x100a8e1b8` | `type ::= 'q' GENERIC-PARAM-INDEX`（`:850`）；`GENERIC-PARAM-INDEX ::= INDEX // depth=0, idx=N+1`（`:1151`）；`INDEX ::= '_'  // 0`（`:1355`） | `q` + `_`(=0) ⇒ depth 0、**idx = 1** ⇒ **第 2 个泛型参数** |

⇒ `Cache` 的 2 条 requirement 分别约束 T 与 U（各为 `AnyObject`），与 2 个参数一一对应；其余类的 `x` 都指各自的第 1 个参数。**自洽**。

#### D. 与 vtable 头的衔接校验（12/12 命中）

每条 requirement 之后紧跟 `TargetVTableDescriptorHeader`（8 B）：`r386a_genreq.py` 打印的 `VTableHdr` 与补证16 §2.3 B 的 12 类 `hdr` **逐类一致**，例如 `Cache` `0x1009dee64` = `0d 00 00 00 01 00 00 00`（VTableOffset 13 / VTableSize 1）、`OrderedSet` `0x1009e4fb8` = `0e 00 00 00 18 00 00 00`（14 / 24）。⇒ 「16 B 头 + align4(NumParams) + 12×NumReq」的泛型头公式**二次验证通过**。

#### E. 泛型头里 `NumKeyArguments` 的旁证

- `Cache` / `LRUCache` / `Container` NumParams=2，NumKey 分别 2 / 3 / 3；
- `OrderedSet` NumParams=1、NumKey=2。
⇒ `NumKeyArguments > NumParams` 说明存在「同一参数被多条 key requirement 引用」或「requirement 也可标 key（`GenericRequirementFlags.hasKeyArgument`）」——本镜像 Protocol 类 requirement 3 条**全部** bit7=1（与 NumKey 计数一致）。

---

### 2.2 条目 2：96 个 `delta>0` 类的尾随对象建模（**口径闭合，逐类定性主体未证实**）

#### A. 游走器 v2 补的三处口径（`r386a_walk2.py`）

| 项 | 旧（`r382c_vt2.py`） | **新（本轮）** | 依据 |
|---|---|---|---|
| `TargetMethodDefaultOverrideDescriptor` 每条的尺寸 | `8 B`（`p += 4 + 8*n`） | **`12 B`** = `{rel32 Replacement, rel32 Original, rel32 Impl}` | `r255_ABI_Metadata.h:684-695` |
| `TargetClassInstancePrefixDescriptor` | 8 B（正确），但注释写 12 | **8 B** = `{u16 Version, u16 PrefixSizeInWords, rel32 PrefixTemplate}` | `r255_ABI_Metadata.h:4370-4379` |
| `InvertibleProtocolSet` | 未建模 | 参数化开关（u16） | `TargetClassDescriptor` 的 `TrailingGenericContextObjects` 列表 `r255_ABI_Metadata.h:4388-4411` |

**修后 delta 分布不变**：`zero 236 / pos 96 / last 1 / neg 0`，Σ VTableSize 仍 **2350**、HasVTable 类仍 **333**。

#### B. 为什么「不变」：333 个类的 kind 位里，可选项**一个都没开**

`r386a_walk2.py` 对 333 类统计 `ks = flags>>16`（`TypeContextDescriptorFlags`，`r235_MetadataValues.h:2113-2193`）：

| 位 | 语义 | 333 类中置位数 |
|---|---|---|
| bit3 | `HasCanonicalMetadataPrespecializationsOrSingletonMetadataPointer` | **0** |
| bit5 | `Class_HasInstancePrefix` | **0** |
| bit6 | `Class_HasDefaultOverrideTable` | **0** |
| bit13 | `Class_HasResilientSuperclass` | **0** |
| bit14 | `Class_HasOverrideTable` | **51**（walker 已建模：`4 + 12n`） |
| `ks & 3` | `MetadataInitialization` | `mi=1`(Singleton, 12 B) **67** / `mi=0` **266** / `mi=2` **0** |

⇒ **12 个泛型类以外的 321 类，其 trailing 可选对象集合 = {OverrideTable(51), SingletonMetadataInit(67)} 两项**，游走器已 100% 覆盖。**残余的 96 个正 delta 不可能是「class descriptor 的 trailing object」**（已经是补证16 §四-3 猜想的那几个：`GenericPackShapeDescriptor` / `InvertibleProtocolSet` / `TargetMethodDefaultOverrideDescriptor` / `TargetClassInstancePrefixDescriptor` —— 它们要么只在**泛型头**里（`gfl & 1/2/4`，12 个泛型类全为 0），要么由 b5/b6 网关，本镜像**全为 0**）。

#### C. 残余 delta 的首 u32 = **`ContextDescriptorFlags`（kind 1/2/3/16/17/18）**，不是 `MethodDescriptorFlags`

96 类按 `(delta, 尾随首 u32)` 分组（`r386a_walk2.py`）：

| delta | 首 u32 | 类数 | 首 u32 的 kind 读法（`u32 & 0x1F`） |
|---|---|---|---|
| 8 | `0x42` | 54 | **kind 2 = Anonymous**（+ bit6 0x40） |
| 8 | — | — | — |
| 16 | `0x42` | 1 | Anonymous |
| 12 | `0x0` | 7 | （8 B 全零的「占位/保留」+ rel32） |
| 20 | `0x0` | 5 | 同上 |
| 12 | `0x41` | 1 | **kind 1 = Extension**（+0x40） |
| 36 | `0x52` | 1 | **kind 18 = Enum**（+0x40 +0x10） |
| 32 | `0xc2` | 1 | **kind 2 = Anonymous** + bit7 `IsGeneric`?（0x80）+0x40 |
| 88 | `0xc2` | 1 | 同上 |
| 52 / 100 / 156 | `0x43` | 3 | **kind 3 = Protocol**（+0x40） |
| 32/40/48/52×2/60×2/68×4/72/84/92/104/124/168 | `0x10043` | 22 | **kind 3 = Protocol**，高 16 位 = 1（`ContextDescriptorFlags` 的 kind-specific 位） |
| 合计 | | **96** | |

中文解释：`0x42` / `0x43` / `0x41` / `0xc2` / `0x10043` 的**低 5 位分别是 2 / 3 / 1 / 2 / 3**，正对 `ContextDescriptorKind` 的 `Anonymous / Protocol / Extension`；`0x52` 的低 5 位 = 18 = `Enum`。这些值同时**也是** `MethodDescriptorFlags` 的合法取值（0x42=Getter|IsAsync 等），因此单看首字不能定案——**决定性判据是后继字段**：`(0x42, rel32)` 的 rel32 解算目标 **28/54 落在类型描述符上**（12 个恰好指回本类自身 desc，如 `ReaderPageRangeMemoryCache` 尾 `42 00 00 00 c0 ff ff ff` → 目标 = 自己的 `0x1009d9910`；另 16 个指向别的类型：PublicationCache → enum `EbookLoader` `0x1009d7410`、BookSearchInputDraft → struct `BookTextSearchView` `0x1009da400`、HTTPTaskManager → class `DefaultHTTPClient` `0x1009dff18` …），**若按 `TargetMethodDescriptor` 读则 Impl 指向「一个类型描述符」，不可能**；按 `ContextDescriptor`（`{Flags, Parent rel32}`，`r255_ABI_Metadata.h:4130-4140` 的 `TargetContextDescriptor`）读则 `Parent` 恰好指父上下文，**自洽**。

#### D. 逐类表（覆盖 26 类，含点名的 3 个）

| 类 | desc | ks | **delta** | 尾随字节（原文） | 解释 |
|---|---|---|---|---|---|
| `Cache` | `0x1009dee0c` | `0x8000` | **+32** | `@0x1009dee74` `43 00 01 00 a8 da ff ff 3e 8b fb ff 00 00 00 00 01 00 00 00 11 00 00 00 00 00 00 00`（前 32 B） | `{Flags=0x00010043 kind=3 Protocol, Parent rel=-0x2558}` + `{MangledName?=rel -0x474c2}` + 计数 0/1 + `11 00 00 00`…（**未证实**：多描述符复合） |
| `LRUCache` | `0x1009e4850` | `0x8000` | **+32** | `@0x1009e48ac` `c2 00 00 00 a0 ff ff ff 02 00 01 00 03 00 00 00 80 80 00 00 80 00 00 00 60 ad 0a 00 a9 bd 15 00` | `{Flags=0xc2 kind=2 Anonymous+0x80+0x40, Parent rel=-0x60}` + `02 00 01 00`… + 尾部 `60 ad 0a 00 a9 bd 15 00`（两 rel32，疑为 **generic requirement 记录**）**未证实** |
| `SharedMutableValue` | `0x1009e7fd4` | `0x8180` | **+20** | `@0x1009e804c` `00 00 00 00 00 00 00 00 a4 a0 fb ff 42 00 00 00 f0 ff ff ff` | 8 B 零 + rel32 + `{Flags=0x42 kind=2 Anonymous, Parent rel=-16}`（父 = 前一上下文） |
| `PublicationCache` | `0x1009d71e4` | `0x8000` | +8 | `@0x1009d7220` `42 00 00 00 ec 01 00 00` | Anonymous(Parent → `0x1009d7410` enum EbookLoader) |
| `EbookCatalogAnchorTracker` | `0x1009d7884` | `0x8001` | +8 | `42 00 00 00 94 f9 ff ff` | Anonymous(Parent → `0x1009d7264`) |
| `EbookEndDragObserver` | `0x1009d78d4` | `0x8000` | +8 | `42 00 00 00 50 f9 ff ff` | 同上 |
| `EbookControlsTap` | `0x1009d7918` | `0x8000` | +8 | `42 00 00 00 0c f9 ff ff` | 同上 |
| `Coordinator` | `0x1009d7a0c` | `0x8001` | +8 | `42 00 00 00 44 02 00 00` | Anonymous(Parent → `0x1009d7c9c`, kind 18 Enum) |
| `Coordinator` | `0x1009d8020` | `0x8001` | +8 | `42 00 00 00 f8 f1 ff ff` | Anonymous(→ `0x1009d7264`) |
| `EPUBBackPageController` | `0x1009d8194` | `0x8000` | +8 | `42 00 00 00 90 f0 ff ff` | Anonymous(→ `0x1009d7264`) |
| `EPUBSearchTextCache` | `0x1009d82d4` | `0x8181` | +8 | `42 00 00 00 8c ee ff ff` | Anonymous(→ `0x1009d7264`) |
| `EPUBFirstResultGate` | `0x1009d83dc` | `0x8000` | +8 | `42 00 00 00 48 ee ff ff` | Anonymous(→ `0x1009d7264`) |
| `BookPreviewChunkCache` | `0x1009d88a4` | `0x8180` | +8 | `42 00 00 00 40 e9 ff ff` | Anonymous(→ `0x1009d7264`) |
| `BookShareCache` | `0x1009d9674` | `0x8001` | +8 | `42 00 00 00 6c ff ff ff` | Anonymous(Parent → `0x1009d962c` class `ReaderCacheMaintenance`) |
| `CachedBookText` | `0x1009d977c` | `0x8001` | +8 | `42 00 00 00 9c da ff ff` | Anonymous(→ `0x1009d7264`) |
| `CachedTextBlocks` | `0x1009d97cc` | `0x8000` | +8 | `42 00 00 00 58 da ff ff` | Anonymous(→ `0x1009d7264`) |
| `ReaderTextHandoff` | `0x1009d9810` | `0x8000` | +8 | `42 00 00 00 20 02 00 00` | Anonymous(Parent → `0x1009d9a70` enum `BookStore`) |
| `CachedPageRanges` | `0x1009d9854` | `0x8000` | +8 | `42 00 00 00 dc 01 00 00` | Anonymous(Parent → `0x1009d9a70` enum BookStore) |
| `ReaderPageRangeMemoryCache` | `0x1009d9910` | `0x8000` | +8 | `42 00 00 00 c0 ff ff ff` | Anonymous(Parent → **自身 desc** `0x1009d9910`) |
| `ReaderPaginationJobs` | `0x1009d9990` | `0x8180` | +8 | `42 00 00 00 90 ff ff ff` | Anonymous(Parent → 自身 `0x1009d9990`) |
| `BookSearchInputDraft` | `0x1009da33c` | `0x8001` | +8 | `42 00 00 00 78 00 00 00` | Anonymous(Parent → `0x1009da400` struct `BookTextSearchView`) |
| `BookNotesIndex` | `0x1009da550` | `0x8180` | +8 | `42 00 00 00 48 ff ff ff` | Anonymous(Parent → 自身 `0x1009da550`) |
| `PageCurlContentUIView` | `0x1009dc3a8` | `0x8000` | +8 | `42 00 00 00 3c ff ff ff` | Anonymous(Parent → `0x1009dc324` class `Coordinator`) |
| `_FallbackContentProtection` | `0x1009dd874` | `0x8000` | +8 | `42 00 00 00 c0 ff ff ff` | Anonymous(Parent → 自身) |
| `DefaultContentService` | `0x1009ddefc` | `0x8000` | +8 | `42 00 00 00 b8 ff ff ff` | Anonymous(Parent → 自身) |
| `Factory` | `0x1009de038` | `0x8000` | +8 | `42 00 00 00 18 ff ff ff` | Anonymous(Parent → `0x1009ddf98` `HTMLResourceContentIterator`) |
| `StreamReader` | `0x1009e5690` | `0x8001` | **+12** | `@0x1009e5738` `41 00 00 00 3c bf ff ff 2c 9e 0a 00` | `{Flags=0x41 kind=1 Extension, Parent rel}` + 4 B（**未证实**） |
| `XmlTreeBuilder` | `0x1009e7024` | `0xc000` | **+12** | `@0x1009e7100` `00 00 00 00 00 00 00 00 78 93 fb ff` | 8 B 零 + rel32（**未证实**） |
| `HTMLDocument` | `0x1009e7388` | `0xc001` | **+12** | `@0x1009e73fc` `00 00 00 00 00 00 00 00 91 95 fb ff` | 同上 |
| `BundleFinder` ×4 | `0x1009dc510/0x1009dc934/0x1009e79ac/0x1009e8060` | `0x8000` | **+12** | `00 00 00 00 00 00 00 00 d7 35 fb ff` | 8 B 零 + rel32（父指向 `0x1009dc920` 等） |
| `Attribute` | `0x1009e1684` | `0x8000` | +12 | `00 00 00 00 00 00 00 00 ac bc fb ff` | 同上 |
| `OpenLocks` | `0x1009d7228` | `0x8000` | **+20** | `@0x1009d7264` `00 00 00 00 00 00 00 00 66 20 fa ff 42 00 00 00 f0 ff ff ff` | 与 `SharedMutableValue` 同构：8 B 零 + rel32 + `{0x42, Parent=-16}` |
| `ResourceBundleClass` | `0x1009dc4c0` | `0x8000` | +20 | `00×8 | 0c 36 fb ff | 42 00 00 00 f0 ff ff ff` | 同上 |
| `RegexConstants` | `0x1009e795c` | `0x8000` | +20 | `00×8 | b0 95 fb ff | 42 00 00 00 f0 ff ff ff` | 同上 |
| `XChaCha20Worker` | `0x1009ea33c` | `0x8000` | +20 | `00×8 | 38 e3 fb ff | 42 00 00 00 f0 ff ff ff` | 同上 |
| `LiteralCandidates` | `0x1009d85f4` | `0x8000` | **+36** | `@0x1009d8618` `52 00 00 00 30 ec ff ff e8 59 fa ff 00 00 00 00 14 bb 0c 00 …` | `{Flags=0x52 kind=18 Enum, Parent rel=-0x13d0}` + Name/AccessFn/Fields rel32（**enum 描述符**）+ … |

其余 60+ 类同族（`delta≥32` 的 27 个类全部以 `43 00 01 00` / `43 00 00 00` / `c2 00 00 00` 开头，另有 `0x1009e4f00 NodeTraversor +40`、`0x1009e0344 HTTPResourceFactory +48`、`0x1009dde84/0x1009deb00 Iterator +52`、`0x1009e548c QueryParser +52`、`0x1009de7f4/0x1009df6cc +60`、`0x1009de5ec/0x1009de678/0x1009de774/0x1009df004 +68`、`0x1009e7824 XPathNodeSet +72`、`0x1009deed0 MediatorCancellable +84`、`0x1009e85b4 EPUBDeobfuscatingResource +88`、`0x1009ddb4c AllRestrictedUserRights +92`、`0x1009e05f8 ListWarningLogger +100`、`0x1009e3104 IndexBuilderVisitor +104`、`0x1009df400 FailureResource +124`、`0x1009e09c4 CompositePDFDocumentFactory +156`、`0x1009e9c6c MD5 +168`）。

#### E. 表格化的统计（96 个正 delta 类）

| 指标 | 数 |
|---|---|
| delta>0 类 | **96**（另有 1 个是 `__swift5_types` 末尾描述符，无后继可比 = `last`） |
| delta=8 | **54**（全部为 `42 00 00 00 <rel32>` 的 Anonymous 上下文 8 B 记录） |
| delta=12 | 8（7 个 `00×8 + rel32`、1 个 `41 00 00 00` Extension） |
| delta=16 / 20 | 1 / 5 |
| delta≥32 | 27（`0x10043` Protocol 族 22、`0x43` 3、`0xc2` 2） |
| 首 u32 kind 直方图 | Anonymous 57 / Protocol 25 / Extension 1 / Enum 1 / 全零 12 |
| 54 个 delta=8 类的 rel32 目标 | **类型描述符 28**（其中 12 个指回自身 desc）、非 `__swift5_types` 登记地址 26（8 个类共用 `0x1009dc920`） |

**结论（分事实/推断）**：**事实**——上述字节与 `delta` 分布、以及 333 类中 b3/b5/b6/b13 全 0。**强推断**——残余正 delta 是**紧随其后、未登记在 `__swift5_types` 的其它 context descriptor**（Anonymous / Protocol / Extension / 嵌套 Enum），而非 class 的 trailing object。**未证实**——`Cache`/`LRUCache`/`SharedMutableValue` 三个点名的正 delta 内部结构（尤其 `LRUCache` 尾部的两个 rel32 与 `Cache` 尾部 `11 00 00 00` 之后的内容）无法仅靠字节定案，需要 lldb 或 demangler 对照。

**「更正」意义**：补证16 §四-3 把正 delta 归因为「未建模的 `GenericPackShapeDescriptor` / `InvertibleProtocolSet` / `TargetMethodDefaultOverrideDescriptor` / `TargetClassInstancePrefixDescriptor`」——**不成立**（相关位全 0，见 §B）。

---

### 2.3 条目 3：`TargetGenericWitnessTable` 尾随块标定（**闭合**）+ Hashable witness#0 mangled name（**未证实**）

#### A. 结构定义与发射顺序（源码级）

| 项 | 原文 | 出处 |
|---|---|---|
| 结构 | `uint16_t WitnessTableSizeInWords; uint16_t WitnessTablePrivateSizeInWordsAndRequiresInstantiation; TargetCompactFunctionPointer<...> Instantiator; TargetRelativeDirectPointer<Runtime, PrivateDataType> PrivateData;` = **12 B** | `r255_ABI_Metadata.h:2735-2773` |
| 位语义 | `getWitnessTablePrivateSizeInWords() = value >> 1`；`requiresInstantiation() = value & 0x01` | 同上 `2764-2772` |
| 发射 | `B.addInt(Int16Ty, Description.witnessTableSize); B.addInt(Int16Ty, (Description.witnessTablePrivateSize << 1) \| Description.requiresSpecialization); B.addCompactFunctionReferenceOrNull(Description.instantiationFn); B.addRelativeAddress(privateData);` | `/tmp/irgen_dl/GenProto.cpp:2411-2450`（函数 `addGenericWitnessTable`） |
| Trailing 位置 | `TargetProtocolConformanceDescriptor` 的 TrailingObjects 次序：`[retro] → [condreq 12B×n] → [packshape] → ResilientWitnessesHeader(4) → ResilientWitness(8×n) → **GenericWitnessTable(12)** → GlobalActorRef(4)` | `r255_ABI_Metadata.h:2881-2905` |

#### B. 5 条记录的逐条标定（`r386a_proto2.py` + 逐字节脚本）

| 一致性 | rec | Flags | NumWit | witnesses @ | **GWT @** | GWT 12 B 原文 | SizeInWords | Priv/ReqInst | Instantiator | PrivateData |
|---|---|---|---|---|---|---|---|---|---|---|
| RawRepresentable | `0x100981818` | `0x00030000` | 3 | `0x10098182c` | **`0x100981844`** | `00 00 01 00 00 00 00 00 54 47 23 00` | **0** | `0x0001` → priv 0 / reqInst **1** | rel=0（null） | rel=2312020 → `0x100bb5fa0` |
| Hashable | `0x100981850` | `0x00030000` | 4 | `0x100981864` | **`0x100981884`** | `00 00 01 00 00 00 00 00 94 47 23 00` | **0** | `0x0001` | rel=0 | rel=2312084 → `0x100bb6020` |
| Equatable | `0x100981890` | `0x00030000` | 1 | `0x1009818a4` | **`0x1009818ac`** | `00 00 01 00 00 00 00 00 ec 47 23 00` | **0** | `0x0001` | rel=0 | rel=2312172 → `0x100bb60a0` |
| Encodable | `0x100982118` | `0x00030000` | 1 | `0x10098212c` | **`0x100982134`** | `00 00 01 00 00 00 00 00 e4 54 23 00` | **0** | `0x0001` | rel=0 | rel=2315492 → `0x100bb7620` |
| Decodable | `0x100982140` | `0x00030000` | 1 | `0x100982154` | **`0x10098215c`** | `00 00 01 00 00 00 00 00 3c 55 23 00` | **0** | `0x0001` | rel=0 | rel=2315580 → `0x100bb76a0` |

**边界自洽校验（决定性）**：`RawRepresentable` 的 GWT = `0x100981844 .. 0x100981850`，**恰好顶到下一条记录 `0x100981850` 的起点**；`Hashable` 的 GWT = `0x100981884 .. 0x100981890` 顶到 `0x100981890`；`Encodable` 的 `0x100982134 .. 0x100982140` 顶到 `0x100982140`。⇒ 12 B 的块长与位置**闭合**。

**字段值解释**：`SizeInWords = 0` 与 `Metadata.cpp:6307-6313`（`numPatternWitnesses = genericTable->WitnessTableSizeInWords; assert(numPatternWitnesses <= numRequirements)`）自洽——这 5 条的表**没有静态模板字**，全部 witness 由 resilient witness 列表在运行时填。`requiresInstantiation()` 位为 1 ⇒ `Metadata.cpp:6085-6114` 的 `doesNotRequireInstantiation()` 直接返回 false（「If the table says it requires instantiation, it does」），**必然走运行时实例化**。

**补证16 的 `0x0100` 是打印错位**：字节是 `00 00 01 00`，u16 读 = `0x0000`（SizeInWords）与 `0x0001`（Priv/ReqInst）。补证16 把 u32 `0x00010000` 的字词写成 `0100` 再按 u16 切成 `0x0100`，并且把 `0x0001`（requiresInstantiation）当成了 `0x0000`。**更正见 §三-2**。

**PrivateData 的语义未能证实**：按 `GenProto.cpp:2433-2447`，`privateData` 应是 `void*[NumGenericMetadataPrivateDataWords]` 的**零初始化、internal linkage 可写全局**；但 5 个解算目标的内容都是 **ASCII 符号名文本**：

```
0x100bb5fa0: 63 66 43 00 5f 24 73 31 30 46 6f 75 6e 64 61 74   "cfC\0_$s10Foundat…"
0x100bb6020: 32 34 46 6c 6f 61 74 69 6e 67 50 6f 69 6e 74 46   "24FloatingPointF"
0x100bb60a0: 6c 75 65 43 6f 64 69 6e 67 41 6e 64 4f 62 73 65   "lueCodingAndObse"
0x100bb7620: 76 61 6c 53 69 6e 63 65 79 53 64 41 43 46 00 5f   "valSinceydACF\0_"
0x100bb76a0: 61 74 69 6f 6e 34 44 61 74 65 56 31 67 6f 69 79   "ation4DateV1goiy"
```

⇒ 该 rel32 指向的是 `__DATA_CONST` 的符号名字符串池（mangled 名区），**不是**私有大数组。且 5 个目标两两相差 `0x80`（Equatable→Encodable 除外）与 `0x40`（Hashable 与 RawRepresentable 差 `0x40`、Equatable 与 Hashable 差 `0x80`）。**事实**：字段位序与 12 B 块长按源码标定正确且边界自洽。**未证实**：`PrivateData` 字段实际指向什么（需 lldb 或比对 `swift_getGenericWitnessTablePrivateData` 相关符号）。

#### C. Hashable witness#0 的 requirement 与 mangled name（**部分闭合 + 未证实**）

**requirement 侧（闭合）**：`Hashable` 记录 `0x100981850` 的 4 条 resilient witness（`@0x100981864` 起，每条 8 B = `{rel32 Requirement, rel32 Witness}`）：

| # | 槽地址 | Requirement rel → 目标（bit0=1 ⇒ 间接槽） | 槽 bind 名 | Witness rel → 目标 |
|---|---|---|---|---|
| 0 | `0x100981864` | 1727901 → `0x100b27601` → 槽 **`0x100b27600`** | **`_$sSHSQTb`** | **601885 → `0x100a14785`（奇数）** |
| 1 | `0x10098186c` | 同上 → 槽 `0x100b27608` | `_$sSH9hashValueSivgTq` | −8205664 → `0x1001ae310`（hashValue） |
| 2 | `0x100981874` | 同上 → 槽 `0x100b27610` | `_$sSH4hash4intoys6HasherVz_tFTq` | −8205540 → `0x1001ae394`（hash(into:)） |
| 3 | `0x10098187c` | 同上 → 槽 `0x100b27618` | `_$sSH13_rawHashValue4seedS2i_tFTq` | −8205452 → `0x1001ae3f4`（_rawHashValue(seed:)） |

（补证16 列的 Hashable witness 目标 4 项里只给了 3 个函数 + 「第 0 条未知」，本轮把第 0 条的 **requirement** 符号名解出 = `_$sSHSQTb`；`SQ` 段 = Equatable 协议、`Tb` = 关联类型 witness 的 requirement 描述子，与「第 0 条是关联类型/基协议一致性 witness」一致。）

**mangled name 侧（未证实）**：`Witness` 的 rel 为**奇数** ⇒ 低 bit 是「associated-type witness 标记」，实际目标 = `field+rel` 清低位 = **`0x100a14784`**。同一公式在 `RawRepresentable` witness#0 上**成立**（rel 429487 → `0x1009ea5df` → 清位 `0x1009ea5de`，字节 `53 53 00` = `SS` = **Swift.String**，即 `RawValue == String`）。但 `0x100a14784` 处：

```
0x100a14784  ff 07 16 ec 7b ff 00 00 53 61 79 01 50 49 fc ff 47 00
0x100a14794  ff 07 48 ec 7b ff 00 00 ff 07 74 ec 7b ff 00 00 53 61 79 01 1a 49 fc ff 47 00
```

- 落段：`__TEXT.__swift5_typeref`（`0x1009ea3e0 .. 0x100a92830`，`r379b_sections.txt:8`）。
- 该区**每 26 B 一个循环**：`10 B` 符号化 mangled 名（`53 61 79 01 <rel32> 47 00` = `Say` + `SR1` + `G` + `\0`，即 `[X]\0` 的 Array 形）+ `8 B` 块 `ff 07 XX ec 7b ff 00 00` + 再 `8 B` 同形块。
- 首字节 `ff` **不是** Swift mangled 流的合法起点（流只允许 ASCII、`0x01`/`0x02` 符号引用、`0x00` 结束），`r385b_ty.py` 的流解码在此地址**读不出任何名字**（`r377_dec.py` 的类型串解码同理，非 C 串）。
- ⇒ **未证实**：`0x100a14784` 处 8 B 块的语义。两种候选：(a) Hashable 的 witness#0 不是「associated type → mangled type name」，而是别的 witness 形态，奇数位不是「clean bit」而是别的标记；(b) 该 8 B 块是 `.swift5_typeref` 的「符号化类型引用记录」，需专用解码器。**不影响 5 条一致性的定性**（requirement 名字、witness 目标、flags、GWT 都已闭合）。

---

### 2.4 条目 4：一致性运行时落表验证（**闭合 4/5**）

**结论先行**：`RawRepresentable` / `Equatable` / `Encodable` / `Decodable` **4 条**各有 1 个「缓存式 witness 表取用器」，内部 `bl 0x100976f64` = **`_swift_getWitnessTable`**（stub → GOT `0x100b1db50`）⇒ **resilient 一致性确实走运行时查表，并把结果 `stlr` 进 `__DATA` 缓存槽**。`Hashable`（`0x100981850`）**零代码引用**，只有 `__swift5_proto` 槽 `0x100ac3784` 指它 ⇒ 该条落表路径**未证实**。

#### A. 4 个取用器（`r326_dump.py`，原文）

`RawRepresentable`（fast 路径 `0x1001d6d48`，slow 路径 `0x1001d6d58`）：

```
1001d6d48:  adrp  x8, 0x100b73000
1001d6d4c:  ldr   x0, [x8, #0xc60]        ; 读缓存槽 0x100b73c60
1001d6d50:  cbz   x0, 0x1001d6d58         ; 未命中 → slow path
1001d6d58:  stp   x29, x30, [sp, #-0x10]!
1001d6d5c:  mov   x29, sp
1001d6d60:  adrp  x0, 0x100981000
1001d6d64:  add   x0, x0, #0x818          ; x0 = 0x100981818（RawRepresentable 一致性描述符）
1001d6d68:  adrp  x1, 0x100b26000
1001d6d6c:  add   x1, x1, #0xd78          ; x1 = 0x100b26d78
1001d6d70:  bl    0x100976f64             ; _swift_getWitnessTable
1001d6d74:  adrp  x8, 0x100b73000
1001d6d78:  add   x8, x8, #0xc60
1001d6d7c:  stlr  x0, [x8]                ; 回写缓存（release）
1001d6d80:  ldp   x29, x30, [sp], #0x10
1001d6d88:  ldr   x8, [x0, #0x18]         ; 继续用 witness table（witness 槽 0x18）
```

| 一致性 | fast fn | `add` 的 x0（= 记录地址） | 缓存槽 | 慢路径 `bl` | 调用者（`r369_callgraph.py callers`） |
|---|---|---|---|---|---|
| RawRepresentable | `0x1001d6d48` | `0x100981818` | `0x100b73c60` | `0x100976f64` | 2：`0x1001ae4ec`（fn `0x1001ae4c4` = Decodable `init(from:)`）、`0x1001ae540`（fn `0x1001ae520` = Encodable `encode(to:)`） |
| Equatable | `0x1001d33a0` | `0x100981890` | `0x100b73a98` | 同 | **0** |
| Encodable | `0x1001d2ec4` | `0x100982118` | `0x100b73a68` | 同 | 1：`0x1001aea64`（fn `0x1001ae860`） |
| Decodable | `0x1001d2e84` | `0x100982140` | `0x100b73a58` | 同 | 1：`0x1001aeec4`（fn `0x1001aeb24`） |
| Hashable | — | **无代码引用** | — | — | — |

`Equatable`（`0x1001d33a0`）与 `Encodable`（`0x1001d2ec4`）、`Decodable`（`0x1001d2e84`）三者的反汇编与 RawRepresentable **逐指令同构**（仅 `add #0x818/#0x890/#0x118/#0x140` 与缓存槽偏移 `#0xc60/#0xa98/#0xa68/#0xa58` 不同）：

```
1001d33b8:  adrp x0, 0x100981000 ; add x0, x0, #0x890  → 0x100981890
1001d2edc:  adrp x0, 0x100982000 ; add x0, x0, #0x118  → 0x100982118
1001d2e9c:  adrp x0, 0x100982000 ; add x0, x0, #0x140  → 0x100982140
```

#### B. stub → 符号（`r368_stubmap.json`）

```
0x100976f64  ->  _swift_getWitnessTable     (GOT 0x100b1db50)
```

⇒ 4 个取用器调用的是 stdlib 的 `_swift_getWitnessTable`（**不是** 0x100026200）。**说明**：补证16 提到的「`swift_getWitnessTableCached` 强推断 0x100026200」在本条链路里**没有**出现于这 4 个取用器（0x100026200 的部分谱系是「缓存槽检查 + 间接调用」的另一个 helper，共 1484 个 `bl` 调用点，`r369_callgraph.py callers 0x100026200` = 1484，本条的 4 个取用器**都不在其中**）。本轮把「resilient 一致性走运行时查表」**直接钉在 `_swift_getWitnessTable` 上**，不再依赖 0x100026200 的强推断。

#### C. 缓存槽初值（file 内容）与 `__swift5_proto` 引用

- 4 个缓存槽在文件镜像里都是 **0**（`0x100b73c60/0x100b73a98/0x100b73a68/0x100b73a58` 均 `u64 = 0`，属 `__DATA`）⇒ 首次调用必然走 slow path 并落表。
- 全镜像 4 B rel32 扫描（本轮自写）对 5 条记录地址的命中**只有 5 个 `__swift5_proto` 槽**：`0x100ac3780 → 0x100981818`、`0x100ac3784 → 0x100981850`、`0x100ac3788 → 0x100981890`、`0x100ac3834 → 0x100982118`、`0x100ac3838 → 0x100982140`（与补证16 §2.2 D 完全一致）。
- `r371_who.py` 数据槽（rebase→地址）统计：5 条记录 **0 个**数据槽引用；代码 `adrp/add` 命中 `0x100981818`(1)、`0x100981890`(1)、`0x100982118`(1)、`0x100982140`(1)、**`0x100981850`(0)**。

#### D. 未定性点

`x1 = 0x100b26d78`（4 个取用器完全相同）：该地址 `u64 = 0x201`，既不是类型元数据指针也不是 `__swift5_typeref` 表内容，**未证实**（候选：条件要求的 instantiation args、或 `swift_getWitnessTable` 的第三个参数占位；不影响「x0 = 一致性描述符 → `_swift_getWitnessTable`」的事实）。

#### E. Hashable 的落表路径

`0x100981850` 无任何代码/数据引用，仅 `__swift5_proto` 槽 `0x100ac3784` 收录。可能路径（**推断**）：经 `swift_conformsToProtocol` / `swift_getWitnessTable` 的 **slow path 扫 `__swift5_proto` 运行时找一致性**（该路径不需要静态引用），或在别处通过通用 `swift_getWitnessTable(descriptor-from-scan, ...)`。**未证实**，判据：lldb 断 `0x100981850` 被读或 `swift_conformsToProtocol` 返回非空。

---

## 三、更正（旧报告修正）

| 编号 | 旧口径（出处） | **本轮更正** | 依据 |
|---|---|---|---|
| **更正 1** | 补证16 §四-4「12 个泛型类 `NumRequirements` 只读到 0/1/2，未逐条解码」 | **逐条解码闭合**：12 类合计 **8 条**（Layout 5 / Protocol 3，Protocol 全指 `Swift.Hashable`），Params = `x`(idx0) 与 `q_`(idx1)，逐类表见 §2.1 B | §2.1 |
| **更正 2** | 补证16 §2.2 B / §四-6「每记录尾部 12 B = `TargetGenericWitnessTable`：`u16 WitnessTableSizeInWords=0x0100`、`u16 private=0x0000`、`Instantiator rel=0`、`PrivateData rel`」 | **字节序读反**：`u16@+0 = 0x0000`（`SizeInWords = 0`）、`u16@+2 = 0x0001`（`PrivateSizeInWords = 0`，**`requiresInstantiation = 1`**）；`Instantiator rel = 0`（null）保持正确 | §2.3 A/B + `r255_ABI_Metadata.h:2764-2772` |
| **更正 3** | 补证16 §四-3「`Cache+32 / LRUCache+32 / SharedMutableValue+20` 等 97 个 `delta>0` 来自未建模的 `GenericPackShapeDescriptor` / `InvertibleProtocolSet` / `TargetMethodDefaultOverrideDescriptor` / `TargetClassInstancePrefixDescriptor`」 | **归因不成立**：333 类的 b3/b5/b6/b13 **全为 0**（泛型头 `gfl` 亦全 0），这 4 类尾随对象在本镜像**一个都没发射**。且正 delta 类应为 **96** 个（原 97 是把 `__swift5_types` 末尾那个无后继可比的 `last` 计进去了）。残余 delta 的首 u32 低 5 位 = `ContextDescriptorKind`（22 Anonymous/3 Protocol/1 Extension + 全零），强推断为紧随其后的**未登记 context descriptor** | §2.2 B/C/E |
| **更正 4** | 补证16 §2.3 B 表「`delta==0 / >0 / <0` = 236 / 97 / 0」 | **236 / 96 / 0 + 1 个 `last`**（末描述符无后继）；Σ槽 2350、HasVTable 333 不变 | §2.2 A/E |
| **更正 5** | 补证16 §四-7「未逐条跑 `swift_getWitnessTable` 的调用点验证运行时落表」 | **4/5 已落表**：4 个缓存式取用器 `bl 0x100976f64` = `_swift_getWitnessTable`，缓存槽在 `__DATA` 且初值为 0；`Hashable` 无代码引用 | §2.4 |
| **更正 6** | 补证16 §四-5「`0x100a14784` 疑为带前缀的 mangled name 区」 | 确认**非** C 串、且**非**合法 mangled 流起点（首字节 `0xff`）；该地址落 `__TEXT.__swift5_typeref` 的 26 B 循环中的 8 B 块。维持「未证实」，但把 Hashable witness#0 的 **requirement 符号名** 补上：`_$sSHSQTb` | §2.3 C |
| **更正 7** | `r382c_vt2.py` 内的两条注释性口径：`TargetMethodDefaultOverrideDescriptor` 按 8 B、`Class_HasInstancePrefix` 注释写 12 B | 分别应为 **12 B** 与 **8 B**（`r255_ABI_Metadata.h:684-695 / 4370-4379`）。本镜像相关位未置，不影响既有统计 | §2.2 A |

---

## 四、未证实

1. **Hashable `witness#0` 的 witness 目标语义**（`0x100a14784`）：该地址处 8 B 块（`ff 07 16 ec 7b ff 00 00`）既非 mangled 流也非 C 串（字节与 26 B 循环结构见 §2.3 C）。判据：用 Swift demangler 以「符号化 mangled name」模式解该块，或 lldb 断 `_swift_getWitnessTable` 看 `Metadata.cpp` 的 `instantiateWitnessTable` 如何消费它。
2. **`TargetGenericWitnessTable.PrivateData` 字段真义**：5 个解算目标（`0x100bb5fa0 / 0x100bb6020 / 0x100bb60a0 / 0x100bb7620 / 0x100bb76a0`）内容均为 ASCII 符号名文本，与 `GenProto.cpp:2433-2447` 期望的「零初始化 `void*[N]` 可写全局」不符。判据：查 `NumGenericMetadataPrivateDataWords` 常量并反查这 5 个地址所在的 `__DATA_CONST` 子段类型。
3. **`swift_getWitnessTable` 的 x1 = `0x100b26d78`**（4 个取用器相同，`u64 = 0x201`）：未定性（§2.4 D）。
4. **Hashable 一致性（`0x100981850`）的运行时落表路径**：零代码/数据引用，仅 `__swift5_proto` 槽 `0x100ac3784`（§2.4 E）。
5. **`Cache`(+32) / `LRUCache`(+32) / `SharedMutableValue`(+20) 尾随字节的内部结构**：已定性到「非 class trailing object、首字为 ContextDescriptorFlags 形态」，但字节拆解未定案（§2.2 D 表已列原文，供下轮用 demangler/描述符解析器接续）。
6. **12 个 delta=12/20 类中「8 B 全零 + rel32」的 8 B 零块**含义（`BundleFinder`×4、`Attribute`、`XmlTreeBuilder`、`HTMLDocument`、`OpenLocks`、`ResourceBundleClass`、`RegexConstants`、`SharedMutableValue`、`XChaCha20Worker`）：疑为保留槽或 0 值 rel（`rel32==0` ⇒ 目标 = 字段自身，与补证16 §2.4 C 的「空槽」同构），未证实。

---

## 五、本轮新脚本清单（均放 `/tmp/txtr/`，前缀 `r386a_`）

| 文件 | 说明 | 关键产物 |
|---|---|---|
| `r386a_genreq.py` | 12 个泛型类的 `GenericRequirementDescriptor`(12 B) 逐条解码（Flags kind/位、Param/Type rel32、Protocol 间接槽 bind 名、Layout 值、mangled 流）；同时打印参数描述符字节与紧随的 `VTableHdr` | 12 类 / 8 条 requirement；Layout 5、Protocol 3(全 `Swift.Hashable`)；Param `x` / `q_` |
| `r386a_proto2.py` | `TargetProtocolConformanceDescriptor` **严格布局**解码器（Protocol/TypeRef/WTP/Flags + `ConformanceFlags` 位域 + resilient witness 列表 + GWT 12 B 字段） | 5 条 BlockType 一致性的 witness / GWT 全字段 |
| `r386a_walk2.py` | Class 描述符 trailing 游走器 **v2**（修正 `TargetMethodDefaultOverrideDescriptor` 12 B、`InstancePrefix` 8 B、加 `InvertibleProtocolSet` 开关；输出 `delta>0` 分组直方图 + 尾随字节 + ks 位统计） | `zero 236 / pos 96 / last 1 / neg 0`；ks 位统计（b3/b5/b6/b13 全 0）；96 类按 (delta, 首 u32) 分组 |
| `r386a_vt2.out` | `r382c_vt2.py` 原始输出留档（本轮基线：333 类 / 2350 槽 / 12 泛型类） | 基线对账 |

```bash
cd /tmp/txtr
python3 r386a_genreq.py                              # 条目1：12 泛型类 requirement 逐条
python3 r386a_walk2.py summary                       # 条目2：delta 分布 + (delta,首u32) 分组
python3 r386a_proto2.py at 0x100981818 0x100981850   # 条目3：记录头/witness/GWT 标定
python3 r371_who.py 0x100981818 0x100981850 0x100981890 0x100982118 0x100982140   # 条目4：谁引用
python3 r369_callgraph.py callers 0x1001d6d48        # 条目4：取用器调用者
python3 r326_dump.py 0x1001d6d48 0x1001d6d90         # 条目4：缓存式 witness 取用器原文
```

（报告完 · 第 386 轮 A 支 · 补证17）

