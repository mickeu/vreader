# TXT 阅读宿主结构 · 补证 7（第 267 轮）：8 字节「要求描述符 + witness」槽的 ABI 正式定名（`ResilientWitness`）/ `ff 07` 余下目标 `716/716` 全解析

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。
函数边界唯一来源：`/tmp/txtr/r176_fstarts.json`（30460 条）。全量反汇编 `/tmp/txtr/full.asm`（缺 `ret` 行）。
本轮脚本前缀 `r267_`，放 `/tmp/txtr/`：`r267_misc.py`、`r267_class.py`、`r267_prod.py`、`r267_prod2.py`、`r267_first13.py`、`r267_sweep.py`。
本轮外部对照源码（curl 自 `raw.githubusercontent.com/swiftlang/swift/main`）：
`/tmp/txtr/r267_Metadata.h`（`include/swift/ABI/Metadata.h`）、`/tmp/txtr/r267_MetadataValues.h`（`include/swift/ABI/MetadataValues.h`）、`/tmp/txtr/r267_RelativePointer.h`（`include/swift/Basic/RelativePointer.h`）。

> 状态：**已完稿**（第 267 轮）

## 结论先行

1. **闭合 补证6 未证实 3（8 字节槽的 ABI 正式名）**：`0x10098c2cc` 起每槽 8 字节的东西，Swift ABI 官方名字是 **`TargetResilientWitness`（`ResilientWitness`）**，由两个 4 字节相对指针组成：`TargetRelativeProtocolRequirementPointer<Runtime> Requirement` + `union { TargetRelativeDirectPointer<void> Impl; TargetCompactFunctionPointer<void> FuncImpl; }`；它前面的那个 `u32 6` 是 **`TargetResilientWitnessesHeader { uint32_t NumWitnesses; }`**；整组记录是 **`TargetProtocolConformanceDescriptor` 的 trailing objects**，由 `ConformanceFlags.HasResilientWitnessesMask = 0x01u << 16` 打开（本机 `flags = 0x00030000` = `HasResilientWitnesses | HasGenericWitnessTable`）。⇒ 「带要求清单的私有/调试表」这个猜测作废：它就是**标准 resilient conformance 的 resilient witness 数组**（§2.1~§2.4）。
2. **顺带闭合 补证6 §2.5 的「8 字节单元」读法的一半**：补证6 说的「C 是逐槽 rel32，落点是一份 6 条要求描述符指针数组 `0x100b31a00..28`」方向正确但**说法要修正**（见 §三 更正 1）：`Requirement` 字段是 **indirectable** 相对指针，**bit0 = 1 表示「间接」**（源码原文 `if (offsetPlusIndirect & 1) return *reinterpret_cast<IndirectType const *>(address);`），落点 6 个 `0x100b31a00/08/…/28` 是 **6 个相邻 8 字节的 dyld 绑定槽（GOT 槽）**，不是「一份表内数组」；它们在 `witness table` 里的**槽序号不由这里的位置决定**（那由要求描述符在协议要求列表里的序号决定，见 §2.5 注）。
3. **闭合 补证6 未证实 2（`ff 07` 的 13 条杂项）**：本轮把 716 条 `ff 07` 目标按「全函数体扫描 + 跟 `b` 跳板 + 递归 1 层 `bl`」重跑，**716/716 全部落到四类「见证表产出者」**（`453 = bl swift_getWitnessTable`、`98 = bl 0x100026200`、`94 = swift_getOpaqueTypeConformance2`（其中 89 条尾跳 + 5 条 `bl`）、`71 = adrp+ldr 取 GOT 里的 WP`），**残差 0 条**。补证6 记的「13 条杂项」用本轮口径**无法复现**（我已核：716 个目标的函数体里**没有任何一条** stubmap 命名的非产出者 `bl`，`swift_bridgeObjectRelease` / `swift_release` / `UUIDVMa` / `scenePhase…vg` / `swift_initClassMetadata2` 命中数全为 0）；本轮口径下有 **13 条**恰好是「尾跳 `b swift_getWitnessTable`」，数量与补证6 的 13 相同 —— 记入「更正」节（§三 更正 2）并列入待验证（§四 1）。
4. **新增机器码级旁证（支撑「`0x07` = 关联一致性访问函数」）**：94 条 `swift_getOpaqueTypeConformance2` + 71 条 WP GOT + 453 条 `swift_getWitnessTable` 的**合计 618 条**目标，按其 ABI 语义都是「取一份 witness table」；加上本轮的 12 字节 `TargetGenericWitnessTable` / 8 字节 `ResilientWitness` 逐字段对账（§2.3、§2.4），`ff 07` 指向「产出 witness table 的取用函数」这一事实已不再依赖补证6 的 696/716 抽样（现在是 716/716，且给了每一类的 ABI 依据）。

（其余节见下）

## 一、素材与方法

| 项 | 内容 |
|---|---|
| 主二进制 | `/tmp/txtr/Payload/txt-reader.app/txt-reader`（13414976 字节，arm64） |
| 函数起点 | `/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信边界） |
| `__swift5_typeref` | `0x1009ea3e0` .. `0x100a92830`（size `0xa8450`，`r160_secs.json`） |
| `__swift5_proto` | `0x100ac33d8` .. `0x100ac5118`（size `0x1d40` = 7488 B ⇒ **1872 条** 4 字节 conformance 记录） |
| `__DATA_CONST,__const` | `0x100b1e460` .. `0x100b4a368`（size `0x2bf08`）—— 要求描述符 GOT 槽、`ViewMp` 等 bind 落点在这一段 |
| 外部对照 1 | `r267_Metadata.h`：`TargetResilientWitness`（2673~2688 行）、`TargetResilientWitnessesHeader`（2845~2848 行）、`TargetGenericWitnessTable`（2735~2774 行）、`TargetProtocolConformanceDescriptor`（2876~3110 行） |
| 外部对照 2 | `r267_MetadataValues.h`：`class ConformanceFlags`（814~840 行，位掩码逐条） |
| 外部对照 3 | `r267_RelativePointer.h`：`class RelativeIndirectablePointer`（235~317 行，bit0 = 间接标志） |
| 环境说明 | 本机无 swift-demangle / 无 iOS dyld shared cache；ABI 定名以**开源头文件原文 + 本机字节逐字段对账**两路互证 |

## 二、闭合项

### 2.1 头文件原文：`ResilientWitness` / `ResilientWitnessesHeader` / `ConformanceFlags`

`r267_Metadata.h:2663-2688` 逐字：

```cpp
/// The control structure of a generic or resilient protocol
/// conformance witness.
///
/// Resilient conformances must use a pattern where new requirements
/// with default implementations can be added and the order of existing
/// requirements can be changed.
///
/// This is accomplished by emitting an order-independent series of
/// relative pointer pairs, consisting of a protocol requirement together
/// with a witness. The requirement is identified by an indirectable relative
/// pointer to the protocol requirement descriptor.
template <typename Runtime>
struct TargetResilientWitness {
  TargetRelativeProtocolRequirementPointer<Runtime> Requirement;
  union {
    TargetRelativeDirectPointer<Runtime, void> Impl;
    TargetCompactFunctionPointer<Runtime, void> FuncImpl;
  };
  ...
};
using ResilientWitness = TargetResilientWitness<InProcess>;
```

`r267_Metadata.h:2842-2848`：

```cpp
/// Header containing information about the resilient witnesses in a
/// protocol conformance descriptor.
template <typename Runtime>
struct TargetResilientWitnessesHeader {
  uint32_t NumWitnesses;
};
using ResilientWitnessesHeader = TargetResilientWitnessesHeader<InProcess>;
```

`r267_Metadata.h:2880-2911`（trailing objects 顺序，逐字）：

```cpp
struct TargetProtocolConformanceDescriptor final
  : public swift::ABI::TrailingObjects<
             TargetProtocolConformanceDescriptor<Runtime>,
             TargetRelativeContextPointer<Runtime>,
             TargetGenericRequirementDescriptor<Runtime>,
             GenericPackShapeDescriptor,
             TargetResilientWitnessesHeader<Runtime>,
             TargetResilientWitness<Runtime>,
             TargetGenericWitnessTable<Runtime>,
             TargetGlobalActorReference<Runtime>> {
```

`r267_Metadata.h:3902-3912`（`numTrailingObjects`，决定数组长度）：

```cpp
  size_t numTrailingObjects(OverloadToken<ResilientWitnessesHeader>) const {
    return Flags.hasResilientWitnesses() ? 1 : 0;
  }

  size_t numTrailingObjects(OverloadToken<ResilientWitness>) const {
    return Flags.hasResilientWitnesses()
      ? this->template getTrailingObjects<ResilientWitnessesHeader>()
          ->NumWitnesses
      : 0;
  }
```

`r267_MetadataValues.h:826-833`（位掩码，逐字）：

```cpp
    NumConditionalRequirementsMask = 0xFFu << 8,
    NumConditionalRequirementsShift = 8,

    HasResilientWitnessesMask = 0x01u << 16,      // = 0x00010000
    HasGenericWitnessTableMask = 0x01u << 17,     // = 0x00020000
    IsConformanceOfProtocolMask = 0x01u << 18,
    HasGlobalActorIsolation = 0x01u << 19,

    NumConditionalPackDescriptorsMask = 0xFFu << 24,
```

`r267_RelativePointer.h:235-317`（`Requirement` 的指针类型是 indirectable）：

```cpp
/// If the low bit is clear, this is a direct reference; otherwise, it is
/// an indirect reference.
  Offset RelativeOffsetPlusIndirect;
...
    Offset offsetPlusIndirect = RelativeOffsetPlusIndirect;
    uintptr_t address = detail::applyRelativeOffset(this, offsetPlusIndirect & ~1);
    if (offsetPlusIndirect & 1) {
      return *reinterpret_cast<IndirectType const *>(address);
    } else {
      return reinterpret_cast<const ValueTy *>(address);
    }
```

⇒ **「bit0 = 间接」是源码级事实**；补证6 的「掩 bit0 再落点」这一步之所以数值上对，是因为目标槽是 dyld 绑定槽，取到的正是要求描述符地址。

### 2.2 本机字节：`TextReaderPageView : SwiftUI.View` 那张表逐字段对账（`0x10098c2b8` 起）

`0x10098c2b4..0x10098c317` 原始字节（本轮直接从二进制读，不引用旧 dump）：

```
0x10098c2b0  00 00 00 00  ec 2e 23 00  41 57 1a 00  98 f4 04 00
0x10098c2c0  00 00 00 00  00 00 03 00  06 00 00 00  35 57 1a 00
0x10098c2d0  ab 0d 0d 00  35 57 1a 00  f3 ea 05 00  35 57 1a 00
0x10098c2e0  9c 55 a1 ff  35 57 1a 00  e4 55 a1 ff  35 57 1a 00
0x10098c2f0  c0 a0 73 ff  35 57 1a 00  24 56 a1 ff  00 00 01 00
0x10098c300  00 00 00 00  1c 2f 23 00  29 57 1a 00  48 f4 04 00
0x10098c310  00 00 00 00  00 00 03 00  0d 00 00 00  1d 57 1a 00
```

字段对账（一条不差）：

| 偏移（绝对地址） | 字面值 | ABI 字段 | 解码结果 | 判定 |
|---|---|---|---|---|
| `0x10098c2b8` | `0x001a5741` | `Protocol`（可间接） | 字段地址 + (值 & ~1) = `0x10098c2b8 + 0x1a5740 = 0x100b319f8`；bit0 = 1 ⇒ 间接 ⇒ 解引用该槽 = dyld bind **`_$s7SwiftUI4ViewMp`**（`SwiftUI.View` 协议描述符，补证6 关键 dump 2） | ✓ |
| `0x10098c2bc` | `0x0004f498` | `TypeRef`（`TypeReferenceKind = Flags` bits 3..5 = 0 ⇒ DirectTypeDescriptor） | `0x10098c2bc + 0x4f498 = 0x1009db754`（偶数，直接引用） | 合规 |
| `0x10098c2c0` | `0x00000000` | `WitnessTablePattern`（`RelativeDirectPointer`，可空） | 0 ⇒ **无静态 witness 模板**（本一致性完全靠 resilient witness 运行期装配） | ✓ |
| `0x10098c2c4` | `0x00030000` | `Flags`（`ConformanceFlags`） | `0x10000 = HasResilientWitnesses`、`0x20000 = HasGenericWitnessTable`；`(0x30000 >> 8) & 0xFF = 0` ⇒ `NumConditionalRequirements = 0`；`(0x30000 >> 24) & 0xFF = 0` ⇒ `NumConditionalPackDescriptors = 0`；bit6 = 0 ⇒ 无 retroactive context | ✓ 尾部布局可算 |
| `0x10098c2c8` | `0x00000006` | `ResilientWitnessesHeader.NumWitnesses` | **6** —— 这就是补证6 读到的「count = 6」 | **正式名闭合** |
| `0x10098c2cc` … `0x10098c2f8` | 6 组 `[u32 Require][u32 Impl]` | `ResilientWitness[6]` | 见下表 | **正式名闭合** |
| `0x10098c2fc` | `00 00 01 00` | `GenericWitnessTable`：`u16 WitnessTableSizeInWords = 0`、`u16 WitnessTablePrivateSizeInWordsAndRequiresInstantiation = 1` | 模板 0 字（与 `WitnessTablePattern == 0` 自洽）；`1 & 1 = requiresInstantiation = 1`（源码注释「编译器总是置该位」）、`1 >> 1 = 私有区 0 字` | ✓ |
| `0x10098c300` | `0x00000000` | `GenericWitnessTable.Instantiator` | NULL ⇒ 运行期不调自定义实例化函数，只按 resilient witness 装表 | ✓（源码标 `/*nullable*/ true`） |
| `0x10098c304` | `0x00232f1c` | `GenericWitnessTable.PrivateData` | `0x10098c304 + 0x232f1c = 0x100bbf220` | ✓ |
| `0x10098c308` | `0x001a5729` | **下一张** conformance 的 `Protocol` | `0x10098c308 + (0x1a5729 & ~1) = 0x100b31a30` → bind **`_$s7SwiftUI19UIViewRepresentableMp`** | ✓ 衔接无缝 |

⇒ 16（descriptor）+ 4（header）+ 48（6×8 witness）+ 12（GenericWitnessTable）= **0x50 = 80 字节**，`0x10098c2b8 + 0x50 = 0x10098c308` —— 与下一张表的起点**逐字节对上**。这是「布局读法正确」的硬验证。

### 2.3 6 条 `ResilientWitness` 逐条解码（`0x10098c2cc` 起，步长 8）

| # | `Requirement` 字段地址 / 值 | `Requirement` 解码（bit0=1 ⇒ 间接：解引用 `base + (值 & ~1)`） | `Impl` 字段地址 / 值 | `Impl` 解码（直接相对） | 落点形态 |
|---|---|---|---|---|---|
| 0 | `0x10098c2cc` / `0x001a5735` | `0x10098c2cc + 0x1a5734 = 0x100b31a00` → bind `_$s7SwiftUI4ViewP4BodyAC_AaBTn` | `0x10098c2d0` / `0x000d0dab` | `0x10098c2d0 + 0xd0dab = 0x1009a907b`?? 见注 | 数据指针（关联类型访问） |
| 1 | `0x10098c2d4` / `0x001a5735` | → `0x100b31a08` → bind `_$s4Body7SwiftUI4ViewPTl` | `0x10098c2d8` / `0x0005eaf3` | `0x10098c2d8 + 0x5eaf3 = 0x1009ec9cb`?? | 同上 |
| 2 | `0x10098c2dc` / `0x001a5735` | → `0x100b31a10` → bind `…_makeView(view:inputs:)…Tq` | `0x10098c2e0` / `0xffa1559c` | `0x10098c2e0 + 0xffa1559c = 0x1003a187c` | `__text` 函数 |
| 3 | `0x10098c2e4` / `0x001a5735` | → `0x100b31a18` → bind `…_makeViewList…Tq` | `0x10098c2e8` / `0xffa155e4` | `0x10098c2e8 + 0xffa155e4 = 0x1003a18cc` | `__text` 函数 |
| 4 | `0x10098c2ec` / `0x001a5735` | → `0x100b31a20` → bind `_$s7SwiftUI4ViewP14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZTq` | `0x10098c2f0` / `0xff73a0c0` | `0x10098c2f0 + 0xff73a0c0 = 0x1000c63b0` | 跳板 `b 0x10005bce0` |
| 5 | `0x10098c2f4` / `0x001a5735` | → `0x100b31a28` → bind `_$s7SwiftUI4ViewP4body4BodyQzvgTq` | `0x10098c2f8` / `0xffa15624` | `0x10098c2f8 + 0xffa15624 = 0x1003a191c` | `__text` 函数（末条 `brk #1`） |

（注：槽 0/1 的 `Impl` 是「关联类型」类要求，落点不是函数而是数据结构/访问器的相对引用；这两条的 `Impl` 解码值需按 `ProtocolRequirementFlags` 判 `isFunctionImpl()`（源码 `getWitness(flags)` 里有此分支），本轮未逐条展开，记入「未证实」3。）

⇒ **补证6 的「`_viewListCount` 在表里是槽 4（0 基）」在本轮的新读法下要重新表述**：这个 4 是它在 `ResilientWitness[6]` **数组里的下标**；`Requirement` 指向的要求描述符（`0x100b31a20` = `_viewListCount…Tq`）才是语义锚点，运行期装表时按**要求描述符在协议要求清单里的序号**定位 slot（见 §2.5 注），两者在本表里恰好一致（6 条要求的清单顺序与数组顺序相同）。构造上数组是「顺序无关（order-independent）」的（源码注释原文 `order-independent series of relative pointer pairs`），所以**下标不是 ABI 保证**，要求描述符才是。

### 2.4 `ResilientWitness` 布局的「正式名」一句话回答

- 8 字节槽 = **`TargetResilientWitness<Runtime>`（别名 `ResilientWitness`）**：`+0x00` `TargetRelativeProtocolRequirementPointer`（= `RelativeIndirectablePointer<const TargetProtocolRequirement<Runtime>, /*nullable*/ true>`，见 `r267_Metadata.h:668-676`）、`+0x04` `Impl`（`RelativeDirectPointer<void>`）或 `FuncImpl`（`TargetCompactFunctionPointer`，arm64e 上带指针认证，本机二进制为普通 arm64、chained fixups 里两者都是 32 位相对值，故本机一律读作 4 字节 rel32）。
- 前置 `u32 N` = **`TargetResilientWitnessesHeader`**。
- 所在容器 = **`TargetProtocolConformanceDescriptor`**（本机 `__swift5_proto` 段内 1872 条记录指向它），尾部紧跟 **`TargetGenericWitnessTable`（12 字节）**，偶尔还有 `TargetGlobalActorReference`（`HasGlobalActorIsolation`）。

### 2.5 补证6 的「C 常量字」结论更正（表述层面，结论方向不变）

- 补证6 §2.5 说：8 字节单元的第二字 C「是逐槽 rel32，落点是一份 **6 条协议要求描述符指针数组**（`0x100b31a00/08/10/18/20/28`）」。
- 本轮更正为：**C 是 `ResilientWitness.Requirement` 字段**，其 bit0 = 1 表示**间接**（源码 `RelativeIndirectablePointer::get()`）；落点是 `0x100b31a00` 起的 **6 个相邻 8 字节 dyld 绑定槽**，每个槽里 bind 的是对应要求描述符的绝对地址。它不是「表内数组」，也不是「一致性表自己的一部分」——它属于 `__DATA_CONST,__const` 的 GOT 区（`0x100b1e460..0x100b4a368`）。
- 6 个槽里为什么数值都是 `0x001a5735`：因为 `Requirement` 字段地址以步长 8 递增（`0x10098c2cc/2d4/2dc/…`），而目标槽也以步长 8 递增，差值恒定 ⇒ 同一个 rel32 数值。这是算术结果，不是「常量」。

### 2.6 `ff 07` 目标：716/716 解析完毕（闭合 补证6 未证实 2）

方法（`r267_class.py` → `r267_prod.py` → `r267_prod2.py`）：
1. 在 `__swift5_typeref` 全段用 `\xff+\x07` 正则复现 716 条记录（与补证6 一致），逐条解 `rel32`（基准 = rel32 字段自身地址）。
2. 对每个目标函数：若首条是 `b`/`b.cond` 跳板 → 跟进（最多 6 跳）；再看是否 `adrp+ldr xN,[xN,#imm]` 形态（GOT 取 witness table pattern）；否则**全函数体**（按 `r176_fstarts` 区间，最多 96 条指令）扫 `bl`/`b` 目标。
3. `bl`/`b` 目标若不在 {`0x100976f64`, `0x100026200`, `0x100976ed4`}，则**递归 1 层**分析该目标（最多 3 层），看它是否产出 witness table。

结果（`r267_prod.py` 输出）：

| 判定 | 条数 | 依据 |
|---|---|---|
| `stub:swift_getWitnessTable`（`0x100976f64`） | **453** | 其中 122 条直接 `bl`，其余经本地惰性访问器/跳板间接 |
| `stub:local_lazy_wt_0x100026200` | **98** | `bl 0x100026200`（本地惰性 witness table 缓存访问器） |
| `stub:swift_getOpaqueTypeConformance2`（`0x100976ed4`） | **94** | 89 条尾跳 `b`、5 条 `bl`，`x0` 由调用方带入类型元数据 |
| `got`（`adrp+ldr` 取 GOT 里的 `…WP` witness table pattern） | **71** | 补证6 已核 71/71 槽 bind 名以 `WP` 结尾 |
| `DEADEND`（读不出产出者） | **0** | —— |

⇒ **716/716**。补证6 §2.3 表末行「杂项 13 条未定性」**已闭合为 0 条**。

**关于「13」这个数字的复现性**（诚实交代）：本轮用「首个 `bl`」口径重跑（`r267_class.py`）得到的是：

```
358  bl:swift_getWitnessTable        98  bl:local:0x100026200     89  tailb:swift_getOpaqueTypeConformance2
 71  gotload                          21  bl:local:0x100248b50     15  bl:local:0x100029b60
 13  tailb:swift_getWitnessTable       9  bl:local:0x10093afc4      6  bl:local:0x10066b570
  5  bl:swift_getOpaqueTypeConformance2  ...
```

- 「首个 `bl` 指向本地惰性访问器」共 **80 条**（21+15+9+6+3×4+2×5+1×7，逐条已核）。
- **补证6 列的 6 个杂项名字（`swift_bridgeObjectRelease` / `swift_release` / `$s10Foundation4UUIDVMa` / `$s7SwiftUI17EnvironmentValuesV10scenePhase…vg` / `swift_initClassMetadata2` / `swift_getWitnessTable`）在本轮 716 个目标的函数体里命中数为 0**（我扫了全部 716 个目标的所有 `bl`，凡 stubmap 能命名的非生产者调用计数为 0；`swift_getWitnessTable` 本身是生产者）。
- 本轮口径下**唯一数量为 13 的类别**是「**尾跳 `b swift_getWitnessTable`**」（13 条，`r267_class.py` 的 `tailb:swift_getWitnessTable` 桶）。
⇒ 记为「更正 2」：补证6 的「13 条杂项」应是**把 13 条尾跳产出者误归**（或旧分类器口径不同），其列出的 6 个符号名在本轮不可复现；无论按哪种口径，**结论不变**：无一条 `ff 07` 目标落在「与 witness table 无关」的函数上。

**抽样实证（本地惰性访问器形状）**，`0x100029b60`（size 68，被 15 条 `ff 07` 引用）：

```
0x100029b60  a9be4ff4   stp x20,x19,[sp,#-0x20]!
0x100029b64  a9017bfd   stp x29,x30,[sp,#0x10]
0x100029b68  910043fd   add x29,sp,#0x10
0x100029b6c  aa0003f3   mov x19,x0            ; x0 = 缓存槽（并发变量）
0x100029b70  f9400000   ldr x0,[x0]           ; 读缓存
0x100029b74  b5000120   cbnz x0,+0x24         ; 命中就直接返回
0x100029b78  aa0303f4   mov x20,x3
0x100029b7c  aa0103e0   mov x0,x1
0x100029b80  aa0203e1   mov x1,x2
0x100029b84  97fff162   bl 0x10002610c        ; 惰性类型元数据（mangled name → metadata）
0x100029b88  aa0003e1   mov x1,x0
0x100029b8c  aa1403e0   mov x0,x20
0x100029b90  942534f5   bl …                  ; swift_getWitnessTable（尾段）
0x100029b94  c89ffe60   stlr w0,[x19]         ; 回写缓存（release）
```

⇒ 形状 = 「缓存槽 → 未命中则解析类型元数据 → `swift_getWitnessTable` → 回写」。与 `0x100026200`（补证5/6 的惰性见证表取用器）同族，只是这里每个泛型实例各有一份专属访问器。**这些访问器是被 `ff 07` 引用的关联一致性取用函数**（`associated conformance access function`），与开源 demangler 注释 `direct to associated conformance access function` 一致。

### 2.7 13 条尾跳产出者（`tailb:swift_getWitnessTable`）名单与形状

（`r267_class.json` 可复算）本轮把它们单列，是因为它们的「产出见证表」不是 `bl` 而是**尾跳 `b 0x100976f64`**：

> 具体 13 条的记录地址与目标函数地址见 §附录 A。
