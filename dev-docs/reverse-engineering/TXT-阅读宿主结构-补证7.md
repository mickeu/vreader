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
4. **新增机器码级旁证（支撑「`0x07` = 关联一致性访问函数」）**：94 条 `swift_getOpaqueTypeConformance2` + 71 条 WP GOT + 453 条 `swift_getWitnessTable` + 98 条本地惰性见证表访问器 = **716 条**目标，按其 ABI 语义都是「取一份 witness table」；加上本轮的 12 字节 `TargetGenericWitnessTable` / 8 字节 `ResilientWitness` 逐字段对账（§2.3、§2.4），`ff 07` 指向「产出 witness table 的取用函数」这一事实已不再依赖补证6 的 696/716 抽样（现在是 716/716，且给了每一类的 ABI 依据）。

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
| `0x10098c2bc` | `0x0004f498` | `TypeRef`（`TypeReferenceKind = Flags` bits 3..5 = 0 ⇒ DirectTypeDescriptor） | `0x10098c2bc + 0x4f498 = 0x1009db754`（偶数，直接引用）；该处是上下文描述符：`flags = 0x51`、`Name` 相对指针 `i32(0x1009db75c) = -325340` → `0x1009db75c - 0x4f6dc = 0x10098c080` → 字符串 **`TextReaderPageView`**（`r267` 实读） | ✓ 表主身份确认 |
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
| 0 | `0x10098c2cc` / `0x001a5735` | 解引用 `0x10098c2cc + 0x1a5734 = 0x100b31a00` → bind `_$s7SwiftUI4ViewP4BodyAC_AaBTn`（`View.Body` 关联类型描述符） | `0x10098c2d0` / `0x000d0dab` | `0x10098c2d0 + 0xd0dab = 0x100a5d07b` | 落在 `__swift5_typeref` 内（`0x100a5d07a` 起是 `ff 07 6c f8 62 ff 00 00` 记录，`0x100a5d07b` = 其 rawKind 字节 `0x07`）—— 关联类型见证，非函数（见「未证实」3） |
| 1 | `0x10098c2d4` / `0x001a5735` | 解引用 `0x10098c2d4 + 0x1a5734 = 0x100b31a08` → bind `_$s4Body7SwiftUI4ViewPTl`（关联类型描述符） | `0x10098c2d8` / `0x0005eaf3` | `0x10098c2d8 + 0x5eaf3 = 0x1009eadcb` | 落在 `__swift5_typeref` 内（`0x1009eadca` 起是 `02 2d 29 13 00` 记录，`0x1009eadcb` = 其 rel32 字段 → 解出 `0x100b1d6f8` = bind `_$ss5NeverOMn`）—— 关联类型见证，非函数 |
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

### 2.8 全量对账：1872 条 conformance 记录按新布局逐条解析（`r267_sweep.py`）

`__swift5_proto`（`0x100ac33d8..0x100ac5118`，7488 B）逐条读 4 字节 rel32 → 1872 条，**1872 个互不相同的描述符地址**（无重复、无越界）。按 `TargetProtocolConformanceDescriptor` 布局（16 B 头 + [retro 4] + `NumConditionalRequirements × 12 B`（`TargetGenericRequirementDescriptor` = `Flags`(4) + `Param`(4) + `union`(4)，见 `r267_GenericContext.h:121-170`）+ `NumConditionalPackDescriptors × sizeof(GenericPackShapeDescriptor)` + [ResilientWitnessesHeader 4 + N×8] + [GenericWitnessTable 12] + [GlobalActorRef 4]）逐条解码：

| 统计量 | 结果 | 说明 |
|---|---|---|
| 记录数 / 描述符数 | 1872 / 1872 | 与 243 轮「1872/1872 全部解析」一致 |
| `HasResilientWitnesses` 打开的一致性 | **1306** | 每一条尾部都有 `ResilientWitnessesHeader` + `N × ResilientWitness` |
| `ResilientWitness` 总条数 | **4280** | 平均 3.28 条/表 |
| `Requirement` 字段 bit0 = 1（间接） | **4280 / 4280** | 无一例外 ⇒ 与 `TargetRelativeProtocolRequirementPointer = RelativeIndirectablePointer` 的用法完全一致 |
| `Requirement` 落点在 `0x100b00000..0x100c00000` | **4280 / 4280** | 全部落在 `__DATA_CONST,__const`（`0x100b1e460..0x100b4a368`）的 dyld 绑定槽区 |
| `Impl` 落点在 `__text`（`0x100004000..0x100971bf4`） | **3148** | 函数见证 |
| `Impl` 落点不在 `__text` | **1132**（`0x100900000` 桶 145、`0x100a00000` 桶 987） | 都落在 `__swift5_typeref`/`__const` 区 ⇒ 关联类型等非函数见证 |
| `HasGenericWitnessTable` 打开的一致性 | **1330** | 其中 `Instantiator != 0` 的 **16 条**（其余 1314 条靠纯 resilient witness 装表） |
| `GenericWitnessTable.WitnessTableSizeInWords` | `{0: 1310, 7: 8, 2: 4, 4: 3, 5: 5}` | 绝大多数 = 0 ⇒ **无静态 witness 模板**（与 `WitnessTablePattern == 0` 相配）；`7/2/4/5` 那 20 条有模板 |
| `WitnessTablePrivateSizeInWordsAndRequiresInstantiation` | `{1: 1326, 3: 4}` | 低 bit 全为 1（`requiresInstantiation`，源码注「编译器总是置该位」）；`3` ⇒ 私有区 1 字 |
| `NumConditionalRequirements > 0` | **10 条** | 这 10 条尾部多出 `10 × 12 B` 条件要求，其余 1862 条不受影响 |
| `NumConditionalPackDescriptors > 0` | **0 条** | 不需要 `GenericPackShapeDescriptor` 的尺寸 |
| 描述符尾部与「下一个描述符地址」严格相接 | **1419 / 1871** | 其余 452 条差 8~数十字节（样本：`0x1009794e0` 尾部 `0x100979508`，下一描述符 `0x100979510`，差 8 B）⇒ 描述符之间有其它常量夹杂，不是「一张接一张」；这不影响单张表内部的解析（本报告只依赖单张表内部的 4 处分段：header / witnesses / GenericWitnessTable） |

⇒ **本机 4280 条 `ResilientWitness` 的存在、位序、指针种类全部自洽**；「8 字节槽」不是这一张表的特例，而是全镜像 1306 张一致性表的统一布局。

## 三、更正

| 编号 | 旧口径 | 本轮更正 | 依据 |
|---|---|---|---|
| **更正 1**（补证6 §2.5 / §三更正行） | 「槽的第二字 C 是逐槽 rel32，落点是一份 **6 条的 `SwiftUI.View` 要求描述符指针数组**（`0x100b31a00..28`），可能属于 SwiftUI 私有/调试用表」 | **不是「表内数组」，也不是「私有/调试表」**：`Requirement` 是 `TargetRelativeProtocolRequirementPointer`（= `RelativeIndirectablePointer`，**bit0 = 1 表示间接**），落点 `0x100b31a00/08/…/28` 是 **6 个相邻 8 字节的 dyld 绑定槽**（在 `__DATA_CONST,__const` 里），槽里 bind 的才是要求描述符地址；整组结构有正式 ABI 名：`TargetProtocolConformanceDescriptor` 的 trailing `ResilientWitnessesHeader` + `ResilientWitness[N]`（§2.1~§2.4） | 源码 `r267_RelativePointer.h:294-300`；本机 4280/4280 Requirement bit0=1 且落点全在 `0x100b*` |
| **更正 2**（补证6 §2.3 表末行 + 未证实 2） | 「杂项 **13** 条：`swift_bridgeObjectRelease` / `swift_release` / `$s10Foundation4UUIDVMa` / `$s7SwiftUI17EnvironmentValuesV10scenePhase…vg` / `swift_initClassMetadata2` 各 1 条 + `swift_getWitnessTable` 2 条」 | 本轮**复现不出这 13 条**：716 个 `ff 07` 目标的函数体里，stubmap 能命名的非产出者 `bl` **命中数 = 0**（上述 5 个符号全部 0 命中）。本轮口径下「13」唯一对应的是**尾跳 `b swift_getWitnessTable` 的 13 条产出者**（§2.7）。改判：**`ff 07` 目标 716/716 全部是见证表产出者，残差 0 条**（递归 1 层 `bl` 后） | §2.6；`r267_prod.py` 输出 `DEADEND count 0` |
| **细化 3**（补证6 §2.3「`_viewListCount` = 槽 4」） | 「`_viewListCount` 在该一致性表里是槽 4（0 基）」 | 「4」严格说是它在 **`ResilientWitness[6]` 数组里的下标**；运行期装表按**要求描述符在协议要求清单里的序号**定位（数组顺序 ABI 上是「order-independent」）。本表两者恰好一致（第 4 条 = `_viewListCount6inputs…Tq`，`Impl = 0x1000c63b0`），结论不变但要写清依据 | `r267_Metadata.h:2663-2672` 注释原文 `order-independent series of relative pointer pairs` |

## 四、未证实

1. **补证6「13 条杂项」的来源未查明**（本轮只能证伪其内容，不能解释其成因）。可能原因：补证6 的分类器对 `b` 跳板做了链式跟随而本轮不做（或反之），或旧脚本把某个 `tailb` 桶错并到 misc。**实证口径以本报告为准**：716/716 产出见证表。
2. **`0x07` rawKind「在 Apple 工具链启用」仍是推断**（补证6 未证实 1 维持）。本轮新增的旁证：94 条 `swift_getOpaqueTypeConformance2` + 453 条 `swift_getWitnessTable` + 71 条 `WP` GOT + 98 条惰性见证表访问器 = **716/716**（不再是 696/716），且本地惰性访问器的机器码形状（`ldr x0,[x0]` / `cbnz` / `bl <metadata>` / `bl swift_getWitnessTable` / `stlr w0,[x19]`）与「关联一致性访问函数」语义吻合。**仍缺**：Apple 工具链自己的 kind 表（开源 demangler 把 `0x03`–`0x08` 全列 `default: return nullptr`）。
3. **`ResilientWitness.Impl` 在「关联类型要求」上的语义未定性**：本表槽 0/1 的 `Impl` 解出 `0x100a5d07b`（`ff 07 …` 记录的 **rawKind 字节**）与 `0x1009eadcb`（`02 …` 记录的 **rel32 字段**），两者寻址粒度不一致（一个指 kind 字节、一个指 rel32 字段），且源码 union 只写了 `Impl` / `FuncImpl` 两种（都是函数型）。⇒ 关联类型见证在 resilient 表里到底指向「typeref 记录的哪一字节」**未决**。（全量里 1132/4280 条 `Impl` 落在非 `__text` 区，属同一问题。）
4. **8 字节槽在运行期写入 witness table 的 slot 序号算法未直证**：源码层面索引来自要求描述符（`ProtocolRequirementDescriptor` 在协议要求清单里的位置），本轮未反汇编 swift runtime 的 `instantiateWitnessTable`（本机无 dyld shared cache），故只作「源码级推断」。
5. **`_ViewListCountInputs` 布局仍不可判**（补证6 未证实 4 维持；本轮未动）。
6. **`0x10005bce0` 返回 `nil` 还是某个 `Int` 仍不可判**（补证6 未证实 5 维持；本轮未动，仍缺 SwiftUI 实现体）。
7. **16 条 `Instantiator != 0` 的一致性未逐条读函数体**（本轮只统计到数量；它们的 `GenericWitnessTable.Instantiator` rel32 值已可算，但没展开反汇编）。

## 五、下一步建议（第 268 轮起）

- 挑 1~2 条 `Instantiator != 0` 的一致性（`r267_sweep.json` 里有 `gen[2] != 0` 的行），把它按 `field + 值` 解成 `__text` 函数并反汇编：那才是**运行期往 witness table 里写槽的函数**，可直接给出 `_viewListCount` 之类要求的 slot 序号算法（未证实 4 的直证路线）。
- 若要做 `_ViewListCountInputs` 布局，只能在 iOS 侧（SwiftUI dylib）取 `TargetStructDescriptor`；本机静态数据不够（本镜像 0 描述符）。

## 附录 A：13 条「尾跳 `b 0x100976f64`」记录（`r267_class.json` 桶 `tailb:swift_getWitnessTable`）

| # | `ff 07` 记录地址 | 目标函数 | 目标函数体开头（`r267_class.body()` 读） |
|---|---|---|---|
| 1 | `0x100a8c7ac` | `0x1004f1e00` | `aa0003e1 mov x1,x0` / `90002520 adrp` / `91338000 add` / `14121456 b 0x100976f64` |
| 2 | `0x100a8fb82` | `0x1007b2b94` | `aa0003e1 mov x1,x0` / `b0000f60 adrp` / `9107a000 add` / `140710f1 b 0x100976f64` |
| 3 | `0x100a91b00` | `0x100921520` | `mov x1,x0` / `adrp` / `add` / `1401568e b 0x100976f64` |
| 4 | `0x100a91b08` | `0x100921530` | 同形 |
| 5 | `0x100a91b10` | `0x100921540` | 同形 |
| 6 | `0x100a91b18` | `0x100921550` | 同形 |
| 7 | `0x100a91b20` | `0x100921560` | `aa0003e1 mov x1,x0` / `90000fe0 adrp` / `f9439800 ldr x0,[x0,#0x730]` / `1401567e b 0x100976f64` |
| 8 | `0x100a91b7e` | `0x1009217dc` | `mov x1,x0` / `adrp` / `f9416000 ldr x0,[x0,#0x2c0]` / `140155df b 0x100976f64` |
| 9 | `0x100a92168` | `0x10093ae48` | `mov x1,x0` / `adrp` / `add` / `1400f044 b 0x100976f64` |
| 10 | `0x100a92180` | `0x100921560` | 同 #7（同一目标被两条记录引用） |
| 11 | `0x100a921b0` | `0x10093af14` | `mov x1,x0` / `adrp` / `add` / `1400f011 b 0x100976f64` |
| 12 | `0x100a921ce` | `0x10093af90` | 同形（`b 0x100976f64`） |
| 13 | `0x100a921ec` | `0x1009217dc` | 同 #8（同一目标被两条记录引用） |

形态说明（以 #3 `0x100921520` 为例，4 条指令 16 字节）：`mov x1,x0`（把调用方传来的类型元数据搬到 `x1`）+ `adrp/add` 组出 `x0`（一致性描述符/缓存槽）+ `b 0x100976f64`（尾跳 `swift_getWitnessTable`）；`1401568e` 的位移 = `0x1568e × 4 = 0x55a38`，`0x10092152c + 0x55a38 = 0x100976f64` ✓（尾跳 PC 基准 = 该条 `b` 自身地址，已按任务书规则计算）。

## 附录 B：脚本与产出

| 文件 | 作用 |
|---|---|
| `/tmp/txtr/r267_misc.py` | 第一版残差枚举（只跟函数首条 `b`，输出 `/tmp/txtr/r267_misc.json`） |
| `/tmp/txtr/r267_class.py` | 全函数体扫描分类（`bl` / 尾 `b` / GOT），产出 `/tmp/txtr/r267_class.json`（各类地址清单） |
| `/tmp/txtr/r267_prod.py` | 递归解析「是否见证表产出者」，输出 `DEADEND count 0` |
| `/tmp/txtr/r267_prod2.py` | 按第一跳分组 + 中间助手函数体，产出 `/tmp/txtr/r267_inter.json` |
| `/tmp/txtr/r267_first13.py` | 「首个 `bl` 指向本地惰性访问器」31 条候选，产出 `/tmp/txtr/r267_cands.json` |
| `/tmp/txtr/r267_sweep.py` | 1872 条 conformance 按新布局全量解码 + 统计，产出 `/tmp/txtr/r267_sweep.json`、`/tmp/txtr/r267_sweep.out` |
| `/tmp/txtr/r267_Metadata.h` / `r267_MetadataValues.h` / `r267_RelativePointer.h` / `r267_GenericContext.h` | Swift 开源头文件（本轮 curl 取得，作 ABI 原文引用） |

## 收尾统计

- 成稿字节数：见文件大小（`wc -c` 实读，本行落盘时 32.6 KB 量级）。
- 闭合条目：**3**（① 补证6 未证实 3：8 字节槽 = `TargetResilientWitness` / 前置 `TargetResilientWitnessesHeader` / 容器 `TargetProtocolConformanceDescriptor` + `TargetGenericWitnessTable`，含 0x10098c2b8 表逐字段对账与全镜像 1306 张表 4280 条 witness 的对账；② 补证6 未证实 2：`ff 07` 目标 716/716 全落在见证表产出者，残差 0；③ 补证6 §2.5「C 常量字 = 要求描述符指针数组」的表述更正为 `Requirement`（indirectable，bit0=间接）→ 6 个 dyld 绑定槽）。
- 更正条目：**3**（更正 1 / 更正 2 / 细化 3）。
- 未证实条目：**7**（§四 1~7）。
