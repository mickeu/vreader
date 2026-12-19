# 静页阅读反汇编取证 · EPUB 完整实现 补证37

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff；`LC_BUILD_VERSION minos=17.0.0 sdk=26.1.0`）
- 全量反汇编：`/tmp/txtr/full.asm`；函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条）；GOT bind/rebind：`r358_binds.json` + `r171_fixups.pkl`（`fix`: 35312 条 = 25766 rebase + 9546 bind）
- 承接：`EPUB-完整实现-补证36.md` §四（U1 / U2）+ §六（残线 1 / 2）；外加 366 轮遗留「`$sBbWV` 身份待定」
- 本轮点名（只做这 3 条）：① U1 `xi = 0x7ffffffe` 的产生式 ② U2 FieldRecord 符号引用 `\x02\x87\xb0\x0b` / `\x02\xf7\xeb\x0b` ③ `_$sBbWV` 归属复核
- 本轮新增源码副本：`swiftlang/swift` **swift-6.2.1-RELEASE** 的 `stdlib/public/runtime/{KnownMetadata.cpp,HeapObject.cpp,Enum.cpp,Metadata.cpp,MetadataLookup.cpp}` + `include/swift/Runtime/BuiltinTypes.def` + `include/swift/ABI/Metadata.h`（落 `/tmp/rt_dl/`）；IRGen 163 文件在 `/tmp/irgen_dl/`（363 轮取回）
- 轮次：第 371 轮（EPUB 补证37） / 开始 2026-12-20 01:18 / 耗时：约 45 分钟

---

## 一、结论汇总

| # | 点名条目 | 结论 | 节 |
|---|---|---|---|
| 1 | U1 `xi = 0x7ffffffe` 的产生式 | **闭合（源码级 + 全镜像统计交叉印证）**。唯一产生式是「**单 payload 枚举**：`payloadXIs - numEmptyCases`」（`lib/IRGen/TypeLayout.cpp:2635-2646`，`EnumTypeLayoutEntry::fixedXICount`）。当 payload 的 xi 已饱和到 `MaxNumExtraInhabitants = 0x7fffffff`（`GenType.cpp:254-259`：`getFixedSize() >= 4 && SpareBits.any()` 的固定类型直接返回 Max）且 `numEmptyCases == 1`（`Optional<T>` 的 `.none` 或「1 个无 payload case + 1 个 payload case」）时，得 `0x7fffffff - 1 = 0x7ffffffe`。全镜像 341 条 24 B `TypeLayout` 记录（`r371_typelayout_scan.py`）：xi=`0x7fffffff` 的 **105 条全部是非枚举**（105/105 `HasEnumWitnesses=0`，flags ∈ {`0x00010007`×42, `0x02030007`×34, `0x00030007`×24, `0x02010007`×5}）；xi=`0x7ffffffe` 的 101 条里 **66 条是枚举**（`0x00210007`×36, `0x02210007`×13, `0x00230007`×11, `0x02230007`×6），另 35 条是非枚举结构体（结构体 xi = 字段 xi 的最大值，`TypeLayout.cpp:1684-1697` / `GenRecord.h:670-676`）。同批还出现 xi=`0x7ffffffd` = Max−2（12 条，**全部**是枚举）⇒ 与 `Max − k`（k ＝ 无 payload 的 case 数）算式完全一致。**补证36 的候选解释被证伪**：6.2.1 的运行时 `KnownMetadata.cpp` 里没有 `getHeapObjectExtraInhabitantCount`，且 `ExtraInhabitants.cpp:50-60` 的指针 extra inhabitant 是 `min(Max, LeastValidPointerValue>>lowBits (−1 if Nullable))`，永远到不了 `0x7ffffffe` | §2.1 |
| 2 | U2 FieldRecord 符号引用 | **闭合（字节级）**。两个字节串都是 mangling 的 `<symbolic-reference>` 操作码 `\x02`（**间接**引用上下文描述符，`r321_mangling.rst:76-113`），rel32 基准＝该 rel32 字段自身地址（`r321_mangling.rst:129-137`；运行时 `MetadataLookup.cpp:86-121` × `applyRelativeOffset`；本文用「目标必须 8 字节对齐落在 __got」二次验证）。<br>· `\x02\x87\xb0\x0b`（blob `02 87 b0 0b 00` @`0x100a5d040`）→ `0x100b180c8`（`__DATA_CONST,__got`，fixup=`rebase 0x1009d8e38`）→ `__TEXT,__constg_swiftt` 0x1009d8e38，`flags=0x00000051`（kind=17=Struct），Name rel `0xfffa7c45` → `0x100980a85` = **`ReaderSettings`**。<br>· `\x02\xf7\xeb\x0b` 只是**更长 mangled name 的前缀**（补证36 只抄了前 4 字节）：`02 f7 eb 0b 00` + `79`('y' 泛型实参表) + `02 79 08 0c 00` + `47`('G') + `00`，两个 symref 分别 bind `_$s7SwiftUI5StateVMn`（GOT 0x100b1c068，ord 1681）与 `_$s12CoreGraphics7CGFloatVMn`（GOT 0x100b1dcf0，ord 2594）⇒ **`SwiftUI.State<CoreGraphics.CGFloat>`**。<br>⇒ 字段 2 `settings : ReaderSettings`；字段 5 `_contentHeight : SwiftUI.State<CoreGraphics.CGFloat>`（即 `@State var _contentHeight: CGFloat` 的**存储类型**），FieldRecord flags=`0x00000002` | §2.2 |
| 3 | `_$sBbWV` 归属复核（366 轮遗留「身份待定」） | **闭合（源码级）**：`_$sBbWV` = **`Builtin.BridgeObject`**，**不是** Builtin.Bool。三处独立证据：`include/swift/Runtime/BuiltinTypes.def:55` `BUILTIN_POINTER_TYPE(Bb, "Builtin.BridgeObject")`；`stdlib/public/runtime/KnownMetadata.cpp:119-120` `using Bb = BridgeObjectBox;` + 宏 `BUILTIN_POINTER_TYPE(Symbol,Name)` 展开为 `const ValueWitnessTable swift::VALUE_WITNESS_SYM(Symbol) = ValueWitnessTableForBox<pointer_types::Symbol>::table;`；`r321_mangling.rst:721` `type ::= 'Bb'  // Builtin.BridgeObject`。**Swift 根本没有 `Builtin.Bool`**：`BuiltinTypes.def` 无 Bool 条目（1 bit 的是 `Bi1_` = `Builtin.Int1`），而 `Swift.Bool` 是标准库结构体、mangling 走 `Sb` / `KNOWN-TYPE-KIND 'b'`（`r321_mangling.rst:652`）。「8/8 非 POD」与 `BridgeObjectBox` 语义一致（8 B tagged pointer，需 destroy）| §2.3 |

**闭合 3 项；更正前轮 5 项（其中 1 项是本轮新查出的**冲突**：补证36 把 0x10098bea0 记为 `_contentHeight` 的静态布局，而 `_contentHeight` 的类型已证实是 `SwiftUI.State<CGFloat>` 结构体，与 0x10098bea0 的 `HasEnumWitnesses` 位冲突，见 §三 #4）；未证实 5 小项（§四）。**

---

## 二、逐条证据

### 2.1 U1：`xi = 0x7ffffffe` 的产生式

#### 2.1.1 产生式（源码原文，6.2.1-RELEASE 副本）

`/tmp/irgen_dl/TypeLayout.cpp:2628-2646`（`EnumTypeLayoutEntry::fixedXICount`）——**单 payload 枚举分支**就是唯一能给出「Max−1」的地方：

```cpp
EnumTypeLayoutEntry::fixedXICount(IRGenModule &IGM) const {          // :2628
  if (_fixedXICount) return *_fixedXICount;                          // :2629
  assert(!cases.empty());                                           // :2631
  if (cases.size() == 1 && numEmptyCases == 0) {                     // :2633
    return cases[0]->fixedXICount(IGM);                              // :2634
  } else if (cases.size() == 1) {                                    // :2635
    // Single payload enum.
    // unsigned unusedExtraInhabitants =
    //   payloadNumExtraInhabitants >= emptyCases ?
    //     payloadNumExtraInhabitants - emptyCases : 0;
    auto payloadXIs = cases[0]->fixedXICount(IGM);                   // :2640
    if (!payloadXIs) return *(_fixedXICount = std::optional<uint32_t>(std::nullopt));  // :2641-2643
    return *(_fixedXICount =
                 payloadXIs >= numEmptyCases ? *payloadXIs - numEmptyCases : 0);       // :2644-2645
  }
  ...
```

**算式**：`xi = payloadXIs − numEmptyCases`。取 `payloadXIs = 0x7fffffff`、`numEmptyCases = 1` ⇒ **`0x7ffffffe`**（`0x7fffffff - 1`；`MaxNumExtraInhabitants = 0x7FFFFFFF` 见 `swift_MetadataValues.h:244`）。

#### 2.1.2 `payloadXIs = 0x7fffffff` 的两个来源

| 通道 | 源码 | 判据 |
|---|---|---|
| ① 固定类型 spare bit（**主通道**） | `GenType.cpp:254-267` `FixedTypeInfo::getSpareBitExtraInhabitantCount()`：`if (SpareBits.none()) return 0; if (getFixedSize().getValue() >= 4) return ValueWitnessFlags::MaxNumExtraInhabitants;`（`:255-259`）| 任意 `size ≥ 4 B` 且带 spare bit 的固定类型（典型：含强引用字段的 struct / 带 spare bit 的 enum payload）⇒ payloadXIs 直接饱和到 `0x7fffffff`，**不做任何 −1** |
| ② 多 payload 枚举的 tag 字节 | `TypeLayout.cpp:2664-2671` `if (extraTagBytes == 4) return *(_fixedXICount = 0x7FFFFFFF); else numXIs = (1 << extraTagBytes*8) - numTags;`（同式在 `GenEnum.cpp:5854-5866`：`totalTagBits >= 32 ⇒ Max`，否则 `1u<<totalTagBits − cases`）| 只能产出 2^8/2^16/2^24 减 cases 或整 Max；要得 `0x7ffffffe` 需 `totalTagBits = 31` 且 3… 不可能（tag bits 来自 spare bit 之和，在 arm64 Darwin 上是 16 的倍数）。**不是本轮 3 枚记录的来源** |

**其它 producer 全部排除**（补证36 已把本地副本里所有 `…getFixedExtraInhabitantCount` 列出，本轮复核一致）：

| 位置 | 产出值域 | 能否给 `0x7ffffffe` |
|---|---|---|
| `GenType.cpp:260-266`（size < 4 的 spare bit 路径）`rawCount = ((1U<<spareBitCount)-1U) << inhabitedBitCount` | ≤ `0xFF`（1 B）/ `0xFFFF`（2 B）/ `0xFFFFFF`（3 B）| 否（远小于 Max−1）|
| `GenEnum.cpp:5854-5866`（`totalTags − ElementsWithPayload.size() − NumEmptyElementTags`）| 2 的幂减 case 数，或 Max | 需 2^31 − 2；需 `totalTagBits = 31`（见 ② 表）——**理论式存在，镜像里 0 例，见 §四 U1-b** |
| `GenType.cpp:1046-1048`（`AlignedRawPointerTypeInfo`）/ `ExtraInhabitants.cpp:50-60`（指针类）| `min(Max, LeastValidPointerValue>>NumReservedLowBits (−1 if Nullable))` | 否（见 2.1.3）|
| `GenType.cpp:1091-1093`（`Builtin.RawPointer`）| 恒 `1` | 否 |
| `GenRecord.h:670-676`（定长结构体）| 取「提供 xi 的那个字段」的 xi（`cast<FixedTypeInfo>(field->getTypeInfo()).getFixedExtraInhabitantCount(IGM)`）| **继承**，不新造（这正是 35 条非枚举记录 xi=`0x7ffffffe` 的来源）|
| `TypeLayout.cpp:1684-1697`（`AlignedGroupEntry::fixedXICount`）| 字段 xi 的最大值 `currentMaxXICount = std::max(*entryXICount, currentMaxXICount)` | 同上 |

#### 2.1.3 补证36 的候选（`KnownMetadata.cpp/getHeapObjectExtraInhabitantCount` 返回 `Max-1`）**被证伪**

- `swiftlang/swift@swift-6.2.1-RELEASE` **没有 `lib/Runtime/` 目录**（GitHub `contents/lib/Runtime` → HTTP 404；根目录 33 项里只有 `Runtimes Core Overlay Readme.md Resync.cmake Supplemental` 与 `stdlib`）。运行时源码在 **`stdlib/public/runtime/`**（110 个文件）。
- 已取回 `stdlib/public/runtime/KnownMetadata.cpp`（9883 B）：全文对 `MaxNumExtraInhabitants`、`getHeapObjectExtraInhabitantCount`、`getHeapObjectExtraInhabitantCount` 的命中 **0 条**（`rg -n 'MaxNumExtraInhabitants|ExtraInhabitantCount|ExtraInhabitants' KnownMetadata.cpp` 只命中 6 行 `numExtraInhabitants = FunctionPointerBox::numExtraInhabitants` 等，即 `ThickFunctionBox`/`TrivialThickFunctionBox`/`DiffFunctionBox` 复用 `FunctionPointerBox::numExtraInhabitants`）。同批取回的 `HeapObject.cpp`（38488 B）、`Enum.cpp`（28407 B）、`Metadata.cpp`（310467 B）、`MetadataLookup.cpp`（143800 B）对 `getHeapObjectExtraInhabitantCount` 也是 **0 命中**。
- 该函数是 **IRGen 侧**的：`ExtraInhabitants.cpp:63-68` `unsigned irgen::getHeapObjectExtraInhabitantCount(IRGenModule &IGM) { return PointerInfo::forHeapObject(IGM).getExtraInhabitantCount(IGM); }`（注释明写「This must be consistent with … the runtime's … function in KnownMetadata.cpp」，但 6.2.1 的 KnownMetadata.cpp 已无此符号 —— **这是补证36 的误配根源**）。
- `PointerInfo::getExtraInhabitantCount`（`ExtraInhabitants.cpp:50-60` 原文）：

```cpp
unsigned PointerInfo::getExtraInhabitantCount(const IRGenModule &IGM) const {
  uint64_t rawCount = IGM.TargetInfo.LeastValidPointerValue >> NumReservedLowBits;   // :54
  if (Nullable) rawCount--;                                                          // :56
  return std::min(uint64_t(ValueWitnessFlags::MaxNumExtraInhabitants), rawCount);     // :59
}
```
  `LeastValidPointerValue` 在 arm64 Darwin 上是 `SWIFT_ABI_DARWIN_ARM64_LEAST_VALID_POINTER`（`SwiftTargetInfo.cpp:52-55`，`configureARM64` 的 `if (triple.isOSDarwin())` 分支），量级是「最小有效指针值」而不是 `0x80000000` ⇒ 指针类 xi 只可能是几百/几千，**与 `0x7ffffffe` 无关**。
- 结论：`0x7ffffffe` 与运行时无关，**百分百是 IRGen 在编译期按 2.1.1 的算式算出的常量**。

#### 2.1.4 全镜像 24 B `TypeLayout` 记录统计（`r371_typelayout_scan.py`）

扫描范围：`__TEXT` 的 `__const` / `__constg_swiftt` / `__swift5_{typeref,fieldmd,reflstr,types,proto,assocty,builtin,mpenum,capture}`；判据：
`align = (flags & 0xFF) + 1` 必须是 2 的幂、**`stride == roundUp(size, align)`（0 → 1）**（`FixedTypeInfo.h:129-136` `getFixedStride()`）、`flags & ~0x03FB00FF == 0`（只用 `swift_MetadataValues.h:222-249` 定义的位）、`xi ≤ 0x7fffffff`、剔除全零。步长 8 B、地址重叠去重。

**候选记录 341 条**（输出 `/tmp/txtr/r371_scan_out.txt`，227 行）。`(flags, xi)` 直方图（前 20）：

| flags | xi | 条数 | align | enum? | 样例 size/stride |
|---|---|---|---|---|---|
| `0x00010007` | `0x7fffffff` | 42 | 8 | n | 0x8 / 0x8 |
| `0x00210007` | `0x7ffffffe` | 36 | 8 | **Y** | 0x8 / 0x8 |
| `0x02030007` | `0x7fffffff` | 34 | 8 | n | 0x90 / 0x90 |
| `0x00030007` | `0x7fffffff` | 24 | 8 | n | 0x20 / 0x20 |
| `0x00000001` | `0x00000000` | 21 | 2 | n | 0x0 / 0x1 |
| `0x00000000` | `0x000000fe` | 17 | 1 | n | 0x1 / 0x1 |
| `0x0002000f` | `0x00000000` | 16 | 16 | n | 0x60 / 0x60 |
| `0x02030007` | `0x7ffffffe` | 14 | 8 | n | 0x41 / 0x48 |
| `0x02210007` | `0x7ffffffe` | 13 | 8 | **Y** | 0x10 / 0x10 |
| `0x00200007` | `0x00000000` | 12 | 8 | **Y** | 0x9 / 0x10 |
| `0x00230007` | `0x7ffffffe` | 11 | 8 | **Y** | 0x30 / 0x30 |
| `0x00010007` | `0x7ffffffe` | 11 | 8 | n | 0x18 / 0x18 |
| `0x00210007` | `0x0000000c` | 8 | 8 | **Y** | 0x10 / 0x10 |
| `0x02010007` | `0x7ffffffe` | 7 | 8 | n | 0x18 / 0x18 |
| `0x00200000` | `0x000000fd` | 6 | 1 | **Y** | 0x1 / 0x1 |
| `0x02230007` | `0x7ffffffe` | 6 | 8 | **Y** | 0x38 / 0x38 |
| `0x00130007` | `0x00000000` | 5 | 8 | n | 0x8 / 0x8 |
| `0x02010007` | `0x7fffffff` | 5 | 8 | n | 0x18 / 0x18 |
| `0x02230007` | `0x7ffffffd` | 4 | 8 | **Y** | 0x41 / 0x48 |
| `0x00210007` | `0x7ffffffd` | 4 | 8 | **Y** | 0x8 / 0x8 |

**「饱和值」三分统计（本轮 U1 的关键证据）**：

| xi | 条数 | `HasEnumWitnesses`(bit21)=1 | =0 | flags 分布 |
|---|---|---|---|---|
| `0x7fffffff`（Max）| 105 | **0** | 105 | `0x00010007`×42 / `0x02030007`×34 / `0x00030007`×24 / `0x02010007`×5（全 = 非 POD、非枚举、align 8）|
| `0x7ffffffe`（Max−1）| 101 | **66** | 35 | 枚举：`0x00210007`×36 / `0x02210007`×13 / `0x00230007`×11 / `0x02230007`×6；非枚举：`0x02030007`×14 / `0x00010007`×11 / `0x02010007`×7 / `0x00030007`×2 / `0x00000007`×1 |
| `0x7ffffffd`（Max−2）| 12 | **12** | 0 | `0x02230007`×4 / `0x00210007`×4 / `0x02210007`×3 / `0x02030007`×1 |

**读法**：
1. **`0x7fffffff` 从不给枚举**（105/105 bit21=0）——与 2.1.1 吻合：枚举若有多 payload/单 payload，其 xi 一定经「减 case 数」的算式；只有**结构体**（含类引用/带 spare bit 的字段）才能原样继承字段的 Max。这也是 35 条 `0x7ffffffe` 非枚举记录的来源（结构体 pickup 一个 `Optional<…>` 字段的 xi）。
2. **`0x7ffffffe` 的 66 条枚举 = 「payload 的 xi 已饱和 + 1 个无 payload case」**。`xi = Max−1` 与 `Max−2`（12 条，全枚举）并存，且没有任何枚举落 `Max−k`（k≥3）以外的形态 —— 正是 `payloadXIs − numEmptyCases` 的指纹（`numEmptyCases` = 1、2）。
3. 补证36 §2.4 表里的三枚 `0x7ffffffe` 记录均被本轮扫描复现并给出全镜像上下文：`0x10098be70`（`0x8/0x8`，`0x00210007`，枚举）、`0x10098bea0`（`0x10/0x10`，`0x00210007`，枚举）、`0x10098d500`（`0x11/0x18`，`0x00010007`，**非枚举结构体**，继承字段 xi）；补证36 的 `0x10098d488`（`0xc2/0xc8`，`0x02030007`，`0x7fffffff`）、`0x10098d4e8`（`0x20/0x20`，同）也在列。
4. 小值 xi（`0xfc`/`0xfd`/`0xfe`、`0x0b`/`0x0c`…）依旧是「spare bit 精确值」：`0x000000fe`×17 = 1 B 2-case 枚举（`getSpareBitExtraInhabitantCount` 的 size<4 分支，`((1<<7)-1)<<1 = 254`）。

**⇒ U1 闭合。** `0x7ffffffe` ＝ `MaxNumExtraInhabitants − numEmptyCases`（k=1），payload 的 xi 已饱和到 `0x7fffffff`（`GenType.cpp:258-259`）。

---

### 2.2 U2：两条 FieldRecord 符号引用的解码

#### 2.2.1 定位 FieldRecord（先把「哪条记录属于哪个字段」钉死）

从 `补证36 §2.1/§2.4` 继承的 `ReaderCatalogList` 字段描述符（FieldDescriptor）本轮用**向后步进 12 B + 头校验**找到并验证（`r371_symref.py --fd 0x100aa94ec`，输出逐字）：

```
FieldDescriptor @100aa94ec  mangledTypeName@100a78aa6  Kind=0  FieldRecordSize=12  NumFields=6
  fd 自身类型: kind=0x01 rel32=0xfff62f3d -> 0x1009db9e4 | desc flags=0x000000d1 kind=17 name@0x10098d470 = b'ReaderCatalogList'
  rec0 @100aa94fc flags=0x00000000 name='items'             type@100a445e4
  rec1 @100aa9508 flags=0x00000000 name='currentID'         type@100a78aac
  rec2 @100aa9514 flags=0x00000000 name='settings'          type@100a5d040
  rec3 @100aa9520 flags=0x00000000 name='maximumListHeight' type@100a5cfe4
  rec4 @100aa952c flags=0x00000000 name='row'               type@100a445ea
  rec5 @100aa9538 flags=0x00000002 name='_contentHeight'    type@100a5d470
```

**流水线自证（闭环校验）**：`fd` 自己的 mangledTypeName（`0x100a78aa6`）是 kind `0x01` 直接引用 → `0x100a78aa7 + 0xfff62f3d = 0x1009db9e4` → `flags=0x000000d1`（kind=17 Struct + bit6 + bit7=IsGeneric，`swift_MetadataValues.h:1995-2020` `ContextDescriptorKind::Struct = 17`）→ Name@`0x10098d470` = **`ReaderCatalogList`**。这与补证36 判定的「泛型 struct `ReaderCatalogList<ID>`」及其 rec0 的 `SayxG`（`S`+`a`+`y`+`x`(泛型参数)+`G` = `Array<τ>`）完全对上 —— 说明「flex32 基准 / 描述符 Name@+8 / 记录 12 B」三件事在这条链上都对。

#### 2.2.2 两条符号引用逐字节

**（A）rec2 `settings`：`0x100aa9518` 处 rel32 → mangled name 落在 `0x100a5d040`（`__TEXT,__swift5_typeref`）**

```
字节原文（0x100a5d040，6 B）：02 87 b0 0b 00 00
解析：
  +0  : 0x02                      <- symbolic-reference kind 0x02 = 间接引用 ContextDescriptor
  +1  : 87 b0 0b 00 = 0x000bb087  <- rel32；基准 = rel32 字段自身地址 0x100a5d041
  ⇒ 0x100a5d041 + 0x000bb087 = 0x100b180c8
0x100b180c8 ∈ __DATA_CONST,__got（节区 0x100b18000 size 0x6460）
  r171_fixups.pkl['fix'][0x100b180c8] = ('rebase', 0x1009d8e38)
0x1009d8e38 ∈ __TEXT,__constg_swiftt，字节原文：
  51 00 00 00 | 28 e4 ff ff | 45 7c fa ff | d4 33 7e ff | ...
  +0  flags  = 0x00000051 → kind = 0x51 & 0x1F = 17 = Struct（非泛型：0x80 未置位）
  +4  parent = 0xffffe428 → 0x1009d8e3c + 0xffffe428 = 0x1009d7264
  +8  name   = 0xfffa7c45 → 0x1009d8e40 + 0xfffa7c45 = 0x100980a85 = "ReaderSettings"
  +5  0x00 = mangled name 的 NUL 终止符（补证36 只抄到 \x0b 为止，漏了 0x00 与后续）
```
⇒ **`settings : ReaderSettings`**（`struct`，非泛型；与补证36 从 `fieldTypes[2]`(= 私有记录 `0x10098d488` `{size 0xc2, stride 0xc8, flags 0x02030007, xi 0x7fffffff}`) 反推的结果一致 —— 现在从 mangling 侧独立确认）。

**（B）rec5 `_contentHeight`：`0x100aa953c` 处 rel32 → mangled name 落在 `0x100a5d470`（同一 `__swift5_typeref`）**

```
字节原文（0x100a5d470，13 B）：02 f7 eb 0b 00 79 02 79 08 0c 00 47 00
解析：
  [0]  0x02                      kind 0x02（间接）
  [1..4] f7 eb 0b 00 = 0x000bebf7
  ⇒ 0x100a5d471 + 0x000bebf7 = 0x100b1c068  ∈ __got
     fixup = ('bind', 1681, '_$s7SwiftUI5StateVMn')   ← SwiftUI.State 的 nominal type descriptor（跨镜像导入）
  [5]  0x79 = 'y'                ← 泛型实参表开始（等价于 SayxG 里的 'y'）
  [6]  0x02                      kind 0x02（间接）
  [7..10] 79 08 0c 00 = 0x000c0879
  ⇒ 0x100a5d477 + 0x000c0879 = 0x100b1dcf0  ∈ __got
     fixup = ('bind', 2594, '_$s12CoreGraphics7CGFloatVMn')  ← CoreGraphics.CGFloat
  [11] 0x47 = 'G'                ← 泛型实参表结束
  [12] 0x00                      ← mangled name 的 NUL 终止符
```
⇒ **`_contentHeight : SwiftUI.State<CoreGraphics.CGFloat>`**（= `@State private var _contentHeight: CGFloat` 的**存储类型**；`FieldRecord flags = 0x00000002`，与同型记录一致 —— 见 2.2.3）。

**为什么 base 必须是 rel32 字段自身地址（不是 kind 字节）**：`r321_mangling.rst:129-137` 原文「A relative symbolic reference encodes a symbol by adding the offset integer value contained within the relative symbolic reference to the address in memory of the first byte of the relative symbolic reference」——实现上是 `detail::applyRelativeOffset(base, offset)`（`MetadataLookup.cpp:96, 108`），`base` 传的是 offset 所在位置。字节级旁证：`0x100a5d040 + 0xbb087 = 0x100b180c7`（**奇数**，不可能是 8 字节 GOT 槽）；`0x100a5d041 + 0xbb087 = 0x100b180c8`（8 字节对齐，且槽内 fixup 记录的 rebase 目标正是一枚 flag=0x51 的 struct descriptor）。同理 `0x100a5d471 + 0xbebf7 = 0x100b1c068`。

#### 2.2.3 同型旁证：14 条 `_xxx` 记录都指向 `0x100a5d470` 前缀

`r371_symref.py` 的全镜像 rel32 反查（`0x100a5d470` 的引用者，`__swift5_fieldmd` 内）：

| FieldRecord 地址 | flags | 字段名 | 类型（同一个 `02 f7 eb 0b 00 …` 前缀）|
|---|---|---|---|
| `0x100aa31f0` | `0x2` | `_settingsPanelHeight` | `SwiftUI.State<CoreGraphics.CGFloat>` |
| `0x100aa31fc` | `0x2` | `_readerHeight` | 同 |
| `0x100aa3208` | `0x2` | `_readerWidth` | 同 |
| `0x100aa3274` | `0x2` | `_bottomControlsHeight` | 同 |
| `0x100aa4828` | `0x2` | `_closingBookTransitionProgress` | 同 |
| `0x100aa60b0` | `0x2` | `_zoom` | 同 |
| `0x100aa60bc` | `0x2` | `_zoomAnchor` | 同 |
| `0x100aa8e20` | `0x2` | `_bookmarkPullOffset` | 同 |
| `0x100aa8fa0` | `0x2` | `_readerSafeAreaTop` | 同 |
| `0x100aa8fac` | `0x2` | `_readerSafeAreaBottom` | 同 |
| `0x100aa9060` | `0x2` | `_scrollRestoreTargetY` | 同 |
| `0x100aa9174` | `0x2` | `_bookTransitionProgress` | 同 |
| **`0x100aa9538`** | `0x2` | **`_contentHeight`** | 同（= rec5）|
| `0x100aa9844` | `0x2` | `_measuredPanelHeight` | 同 |

`02 f7 eb 0b 00 79 02 79 08 0c 00 47 00` 这 13 字节被 14 条记录共享（同一个 typeref 池条目），且 14 条记录 `flags` 全等 `0x2`、名字全以 `_` 开头 —— 典型的一批 SwiftUI `@State` 存储属性。另 `0x100a5d040` 的**有效记录**引用者 34 条（`settings`×33 + `backgroundSettings`×1，flags 全 `0`，含 rec2）——即「`settings: ReaderSettings`」这一字段模式在多个类型中复用（该窗口另有若干 rel32 假命中，其"name"不可读，已剔除）。

**⇒ U2 闭合**：`settings : ReaderSettings`；`_contentHeight : SwiftUI.State<CoreGraphics.CGFloat>`。

---

### 2.3 `_$sBbWV` 归属复核（366 轮遗留「身份待定」关闭）

**结论：`_$sBbWV` ＝ `Builtin.BridgeObject`。**

| # | 证据 | 原文 |
|---|---|---|
| 1 | mangling 定义 | `r321_mangling.rst:721`：`type ::= 'Bb'   // Builtin.BridgeObject`。同文件 `:652` `KNOWN-TYPE-KIND ::= 'b'  // Swift.Bool` —— `Sb` 是 `Swift.Bool`（标准库结构体），与 `Bb`（**Builtin** 命名空间）无任何关系 |
| 2 | 运行时 VWT 实例化表 | `include/swift/Runtime/BuiltinTypes.def:54-55`：`BUILTIN_POINTER_TYPE(Bo, "Builtin.NativeObject")` / `BUILTIN_POINTER_TYPE(Bb, "Builtin.BridgeObject")`。该 `.def` 被 `KnownMetadata.cpp:205` 的 `#include "swift/Runtime/BuiltinTypes.def"` 展开，宏体（同文件 `:194-197`）：`#define BUILTIN_POINTER_TYPE(Symbol, Name) const ValueWitnessTable swift::VALUE_WITNESS_SYM(Symbol) = ValueWitnessTableForBox<pointer_types::Symbol>::table;` ⇒ 由 `Symbol = Bb` 生成的 VWT 符号就是 `…BbWV` |
| 3 | C++ 侧类型绑定 | `stdlib/public/runtime/KnownMetadata.cpp:119-120`：`/// The value-witness table for BridgeObject.` / `using Bb = BridgeObjectBox;` ⇒ `Bb` 这个 box 是 `BridgeObjectBox`（8 B tagged pointer，非 POD，故 VWT flags `IsNonPOD`）|
| 4 | 反向排除 | `BuiltinTypes.def` 全文 4272 B 里 **没有 `Bool`**；1-bit 内建整数叫 `Bi1_`（`KnownMetadata.cpp:61` `using Bi1_ = uint8_t;`）。**Swift 语言没有 `Builtin.Bool` 这个类型**。因此「`_$sBbWV` = Builtin.Bool」在任何源码/头文件里都无立足点 |

**与 366/补证36 §2.3 的关系**：补证36 表中「`_$sBbWV` 41 站点 = `Builtin.BridgeObject`（Array/Slice/String 等解链终点）」的方向是**对的**；本轮把它从「按 359 起规则推定」升级为**源码/头文件三处直证**，「身份待定」条目关闭。`Builtin.BridgeObject` 的 VWT **本体在 libswiftCore.dylib 内**（本镜像只是 `__got` bind），故「8/8 非 POD」的数值字段**不能**在本镜像直读（见 §四 U3-b）。

---

## 三、更正前轮

| # | 原表述（位置） | 本轮新证据 | 改判 |
|---|---|---|---|
| 1 | 补证36 §四 U1 候选：「运行时 `KnownMetadata.cpp/getHeapObjectExtraInhabitantCount` 对堆对象类返回 `Max-1`」 | 6.2.1 无 `lib/Runtime/` 目录；`stdlib/public/runtime/KnownMetadata.cpp`（9883 B）全文 **0 命中** `getHeapObjectExtraInhabitantCount`/`MaxNumExtraInhabitants`；该函数只存在于 IRGen `ExtraInhabitants.cpp:63-68`，其值 = `PointerInfo::getExtraInhabitantCount`（`ExtraInhabitants.cpp:50-60`）| 候选**作废**（不是「运行时破坏 Max」，见 #2） |
| 2 | 同上（U1 现状描述）：「所有产生式只会返回精确值或 `Min(raw, Max)`，没有 `-1`」 | `TypeLayout.cpp:2644-2645` `payloadXIs >= numEmptyCases ? *payloadXIs - numEmptyCases : 0` —— **有 `-`，且是 `-numEmptyCases`**；`GenRecord.h:670-676` / `TypeLayout.cpp:1684-1697` 的结构体取「字段 xi 最大值」会把这个值原样继承 | 更正：**`-1` 写在单 payload 枚举分支**，只是补证36 检索的关键词只落在 `getFixedExtraInhabitantCount` 的**实现**上，而它在 `TypeLayoutEntry` 的镜像实现里（同名函数在 `TypeLayout.cpp` 叫 `fixedXICount`） |
| 3 | 366 轮遗留「`$sBbWV` 身份待定」/ 补证36 §2.3 该行「（按 359 起规则）」 | `BuiltinTypes.def:55` + `KnownMetadata.cpp:119-120` + `r321_mangling.rst:721`；且 `Builtin.Bool` 不存在 | 升为**已证实**：`Builtin.BridgeObject`（非 `Builtin.Bool`） |
| 4 | 补证36 §2.4 表：「`0x10098bea0` `0x10/0x10` `0x00210007` `0x7ffffffe` = **16 B 非 POD enum（`_contentHeight` 的静态布局）**」 | 本轮 U2 证实 `_contentHeight` 的声明类型是 `SwiftUI.State<CoreGraphics.CGFloat>`（**结构体**，`_$s7SwiftUI5StateVMn`）；而 `0x10098bea0` 的 flags bit21 `HasEnumWitnesses` 置位 ⇒ 那是**枚举**的记录（`getValueWitnessFlags` 只对 `getEnumOrBoundGenericEnum()` 置该位，`GenValueWitness.cpp:880-883`）| **冲突，需重核**：`0x10098bea0` 不可能是 `State<CGFloat>` 的静态布局。可能是补证36 把 `0x100400cb8` 的 6 个 `fieldTypes` 槽与记录地址的配对错位（或 `0x10098bea0` 属于该函数里别的字段/别的类型）。本轮**只**给出该冲突证据，**未**改判 0x10098bea0 的归属 —— 列入 §四 U3-a |
| 5 | 补证36 §四 U2：「字段 5 `_contentHeight` = 16 B 非 POD enum」 | 2.2.2（B）：类型 = `SwiftUI.State<CoreGraphics.CGFloat>`（16 B 结构体，含 `Value`(CGFloat) + `AnyLocation` 引用）| 更正：**16 B 对，但不是 enum**；类型名钉死为 `SwiftUI.State<CoreGraphics.CGFloat>` |

---

## 四、未证实

| # | 条目 | 现状与判据 |
|---|---|---|
| U1-a | 3 枚 `xi=0x7ffffffe` 记录的**具体 payload 类型**（即「哪个 `Optional<T>`」） | 机制已闭合（§2.1.1），但「payload 的 xi 为何恰为 `0x7fffffff`」在实例层面未逐个回溯：`0x10098be70`(8 B)/`0x10098bea0`(16 B) 归属未定（见 U3-a）。可选做法：对每个 `0x00210007` 记录用 `r367_typeref`/`r370_adrpx` 回查引用它的 `emitFixedTypeLayout` 调用点，再从调用点所在 `fieldTypes` 槽反推类型 |
| U1-b | `GenEnum.cpp:5854-5866` 的 `1u<<totalTagBits − cases` 分支能否产出 `0x7ffffffe`（需 `totalTagBits=31`）| 理论式存在、镜像 0 例。arm64 Darwin 的 spare bit 以 16 bit/引用为粒度（`SWIFT_ABI_ARM64_SWIFT_SPARE_BITS_MASK`，`SwiftTargetInfo.cpp:46-47`），31 不可能由和得到 —— 未直读 mask 数值，标「待验证（低风险）」|
| U2-a | `FieldRecordFlags` 的位义（rec5 `flags=0x00000002`；rec0-4 `flags=0`） | 本地/远程 `include/swift/ABI/Metadata.h`（204000 B）里 `rg 'FieldRecord'` **0 命中** —— Swift 6.x 已把该结构移出该头文件（可能在 `include/swift/ABI/TargetMetadata*` 或 `swift/Basic/…`）。0x2 在补证36 里也未定名；**未**据此下任何结论（只作 `@State var` 的旁证）|
| U3-a | `0x10098bea0` 的归属（补证36 记为 `_contentHeight`） | 与 U2 结论冲突（§三 #4）。**未证实**；需要重走 `0x100400cb8` 的 6 个 `fieldTypes` 槽装载顺序（`r355_rcb8` 全 51 条） |
| U3-b | `_$sBbWV` 的 VWT **字段值**（size=8 / stride=8 / flags / xi）| 符号来自 `__got` bind（`_$sBbWV`，libswiftCore 导出），本镜像无该 VWT 字节。补证36 §2.3 的「8/8 非 POD」是语义推断（`BridgeObjectBox`），**未**在本镜像直读验证 |
| U4 | `TypeContextDescriptor` 的 `Fields` 指针（+12）在两枚 descriptor 上落到 `__TEXT,__text` | 0x1009d8e38 的 +12 = `0xff7e33d4` → 0x1001bc218（`__text`）；0x1009db018 的 +12 = `0xff94dcd8` → 0x100329cfc（`__text`）。**与 ABI 布局（Fields 在 +12）不符** ⇒ 说明我对这两枚 descriptor 的字段布局理解还有一处偏差（或它们不是 `TargetTypeContextDescriptor` 的普通实例，而是 `__constg_swiftt` 里的「generic/resilient」变体）。**不影响 §2.2 的结论**：类型名取自 +8 `Name`（两枚都解得有效字符串，且与 `flags&0x1F==17`、与 `r371_symref --fd` 的自身类型 `ReaderCatalogList`(flags 0xD1) 自洽）。下轮可查 `include/swift/ABI/Metadata.h` 的 `TargetTypeContextDescriptor` 模板确认偏移 |

---

## 五、本轮新脚本清单（`/tmp/txtr`）

| 文件 | 说明 |
|---|---|
| `/tmp/txtr/r371_typelayout_scan.py` | **全镜像 24 B `TypeLayout` 记录扫描 + `(flags, xi)` 直方图**。Mach-O 自解析节区 → 扫 `__TEXT` 的 `__const/__constg_swiftt/__swift5_*` → 步长 8 B，判据 `align=(flags&0xFF)+1` 为 2 的幂、`stride==roundUp(size,align)(0→1)`（`FixedTypeInfo.h:129-136`）、`flags & ~0x03FB00FF == 0`、`xi<=0x7fffffff`、去重叠。产出 341 条候选 + 直方图 + xi∈{`0x7fffffff`,`0x7ffffffe`,`0x7ffffffd`} 三分统计；完整输出落 `/tmp/txtr/r371_scan_out.txt`（227 行）|
| `/tmp/txtr/r371_symref.py` | **符号引用 / FieldDescriptor 解码器**。`python3 r371_symref.py <kindbyte_vaddr>…` 解 kind 0x01（直接）/0x02（间接，经 `__got` + `r171_fixups.pkl` 的 rebase/bind）符号引用并读 descriptor 的 `flags/kind/Name`；`--fd <addr>` 打印整个 `FieldDescriptor`（`Kind/FieldRecordSize/NumFields` + 每条 12 B 记录的 `flags/name/type` 与解析结果）|
| `/tmp/rt_dl/`（本轮新取回）| `KnownMetadata.cpp`(9883 B) `HeapObject.cpp`(38488 B) `Enum.cpp`(28407 B) `Metadata.cpp`(310467 B) `MetadataLookup.cpp`(143800 B) `BuiltinTypes.def`(4272 B) `ABIMetadata.h`(204000 B) —— 全部 `swiftlang/swift@swift-6.2.1-RELEASE`，路径前缀 `stdlib/public/runtime/`、`include/swift/Runtime/`、`include/swift/ABI/` |

### 复现命令

```bash
# ① 取运行时源码（注意：6.2.1 没有 lib/Runtime，运行时在 stdlib/public/runtime）
curl -sS "https://api.github.com/repos/swiftlang/swift/contents/?ref=swift-6.2.1-RELEASE" | python3 -c "import json,sys;print(' '.join(e['name'] for e in json.load(sys.stdin)))"
curl -sS -o /tmp/rt_dl/KnownMetadata.cpp "https://raw.githubusercontent.com/swiftlang/swift/swift-6.2.1-RELEASE/stdlib/public/runtime/KnownMetadata.cpp"
curl -sS -o /tmp/rt_dl/BuiltinTypes.def "https://raw.githubusercontent.com/swiftlang/swift/swift-6.2.1-RELEASE/include/swift/Runtime/BuiltinTypes.def"
rg -n 'MaxNumExtraInhabitants|getHeapObjectExtraInhabitantCount' /tmp/rt_dl/KnownMetadata.cpp   # 0 命中
rg -n 'Bb' /tmp/rt_dl/BuiltinTypes.def                                                          # :55 BUILTIN_POINTER_TYPE(Bb, "Builtin.BridgeObject")

# ② U1 产生式（IRGen 副本 /tmp/irgen_dl）
sed -n '2628,2646p' /tmp/irgen_dl/TypeLayout.cpp        # EnumTypeLayoutEntry::fixedXICount 单 payload 分支：*payloadXIs - numEmptyCases
sed -n '254,267p'   /tmp/irgen_dl/GenType.cpp           # getSpareBitExtraInhabitantCount：size>=4 → Max
sed -n '1684,1697p' /tmp/irgen_dl/TypeLayout.cpp        # AlignedGroupEntry::fixedXICount：字段 xi 取 max
sed -n '50,68p'     /tmp/irgen_dl/ExtraInhabitants.cpp  # PointerInfo::getExtraInhabitantCount / irgen::getHeapObjectExtraInhabitantCount
rg -n 'fixedXICount' /tmp/irgen_dl/TypeLayout.cpp       # :607 :1243 :1685 :2628 等全部实现位置

# ③ U2 解码（一条命令走完全链）
python3 /tmp/txtr/r371_symref.py --fd 0x100aa94ec
python3 /tmp/txtr/r371_symref.py 0x100a5d040 0x100a5d470

# ④ 全镜像 24 B TypeLayout 记录直方图
python3 /tmp/txtr/r371_typelayout_scan.py > /tmp/txtr/r371_scan_out.txt   # 341 条候选
```

---

## 六、下轮可接残线

1. **U3-a（最高优先）**：重走 `0x100400cb8`（`ReaderCatalogList` 的 `emitInitializeFieldOffsetVector`）的 6 个 `fieldTypes` 槽装载顺序，把每个槽的**记录地址**与 FieldRecord 0..5 一一对齐，解决「`_contentHeight`(= `State<CGFloat>` 结构体) vs `0x10098bea0`(枚举标志) 」的冲突；顺带确认 `0x10098bea0` 到底属于哪个字段/哪个类型。工具：`r326_dump.py 0x100400cb8 0x100400e00`、`r367_typeref.py`、`r370_adrpx.json`。
2. **U1-a**：对 66 条 `HasEnumWitnesses=1 & xi=0x7ffffffe` 记录，抽 3-5 条回查其引用者（`r310_findptr.py` 找 `__const` 里指向该记录的 8 B 指针 → 所在函数 → 该函数的 `fieldTypes` 槽），验证「payload = 含类引用的结构体（xi=Max）」。可顺手把 `0x7ffffffd`（12 条）也抽一条，验证 `numEmptyCases=2`。
3. **U3-b**：若要直读 `_$sBbWV` 的 size/stride/flags/xi，需要从 iOS 设备上的 `/usr/lib/swift/libswiftCore.dylib` 取一段（或用 `swift_getTypeByMangledName` 侧的 metadata），本镜像做不到。
4. **U2 延伸（低成本）**：`0x100a5d040` 有 34 个有效引用者、`0x100a5d470` 有 14 个引用者 —— 把 `r371_symref.py` 的 rel32 反查扩成「全 `__swift5_fieldmd` 里所有 symref 的映射表」，可一次性解掉全镜像所有「带符号引用的字段类型」（`settings`、`_contentHeight` 之外还有 ~48 条），把 ReaderSettings/SettingsView 一类**跨模块/本模块类型**的字段类型表全部补全。
5. **`__constg_swiftt` 的描述符布局**（U4）：查 `include/swift/ABI/Metadata.h` 的 `TargetTypeContextDescriptor` 模板（本轮 rg 未命中，需先确认文件位置），核实 +12 `Fields` 为何落到 `__text`；若确认为「generic/resilient 变体」，则 §2.2 的 descriptor 布局说明需补一段。
