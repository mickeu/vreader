# 静页阅读反汇编取证 · EPUB 完整实现 补证35

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（覆盖上界 `0x100977344`）；函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条）
- 承接：`EPUB-完整实现-补证34.md` §三（未证实 4 条：U1 ConformanceFlags 0x30000 / U2 一致性描述符 +0x08 恒 0 / U3 VWT Flags 0x2000000 / U4 fieldTypes[0]/[3] 占位）
- 本轮脚本前缀：`r355_`（`/tmp/txtr/r355_conf.py`、`r355_ablate.py`）
- 关键前置：`/tmp/txtr/swift_MetadataValues.h`、`/tmp/txtr/r262_MV_swift-6.2.1-RELEASE.h`、`/tmp/txtr/swift_Metadata.h`、`/tmp/txtr/swift_Metadata.cpp`（Swift 6.2.1 ABI 头 + libswiftCore 源码本地副本）
- 版本对齐依据：`LC_BUILD_VERSION platform=2(MACOS?iOS) minos=17.0.0 sdk=26.1.0`（Xcode 26.1 / Swift 6.2.x）；本轮比对 `swift_MetadataValues.h`(md5 f8aa1f5b) 与 `r262_MV_swift-6.2.1-RELEASE.h`(md5 108cbf30) 的 `class ConformanceFlags` / `class TargetValueWitnessFlags` 两个块，**逐字符相同**（见 §四 脚本 ①）

## 结论速览

| # | 补证34 未证实项 | 本轮结论 | 节 |
|---|---|---|---|
| 1 | U1 `ConformanceFlags 0x30000` 位含义 | **闭合（含更正）**：`0x30000 = HasResilientWitnesses(bit16) | HasGenericWitnessTable(bit17)`；**且补证32/34「1872/1872 恒 0x30000」是抽样结论，实际有 10 种取值** | §1 |
| 2 | U2 一致性描述符 `+0x08` 恒 0 | **闭合（含更正）**：`+0x08 = WitnessTablePattern`（相对直接指针）。**不是恒 0**：562 条非 0、1310 条为 0；`+0x08 == 0 ⟺ bit16 置位（resilient 路线，1306 条）或 GWT.sizeWords==0（4 条）`，0 例外 | §2 |
| 3 | U3 VWT `Flags 0x02000000` | **闭合**：`TargetValueWitnessFlags::IsAddressableForDependencies = 0x02000000`；同头文件里 `Incomplete = 0x00400000` 被镜像自证（未定尺寸 VWT `0x100b30258` 的 flags 正是 `0x00400000`），四个原值逐位解码后与源码语义自洽 | §3 |
| 4 | U4 `fieldTypes[0]/[3]` builtin VWT 占位 | **未证实（缩小到「选择规则」）**：`0x100400cb8` 逐指令确认 `x3 = sp` 是 6 元指针数组、`[1]` 是运行时 `swift_getAssociatedTypeWitness` 结果、`[0]/[3]` 是常量 `&_$sBbWV+0x40` / `&_$sBi64_WV+0x40`；**`_$sBbWV` = `Builtin.BridgeObject`（8/8 非 POD，不是 `Builtin.Bool`）⇒「1 vs 8 大小不符」矛盾解除**；仅剩「为什么选这个 builtin」无法证实（本地 Swift 源码副本缺 `emitFieldTypes`） | §U4 |

**闭合 3 项、更正 4 项、未证实 1 项（U4 的「大小不符」已解除，仅剩 builtin 选择规则未证实）。**

---

## 一、闭合

### 1. 闭合 补证34 U1：`ConformanceFlags` 位语义（`0x30000` = bit16 + bit17）

#### 1.1 源码侧定义（Swift 6.2.1 ABI，`swift_MetadataValues.h:814` 起）

```cpp
class ConformanceFlags {
public:
  typedef uint32_t int_type;
private:
  enum : int_type {
    UnusedLowBits = 0x07,      // historical conformance kind
    TypeMetadataKindMask = 0x7u << 3, // 8 type reference kinds
    TypeMetadataKindShift = 3,
    IsRetroactiveMask = 0x01u << 6,
    IsSynthesizedNonUniqueMask = 0x01u << 7,
    NumConditionalRequirementsMask = 0xFFu << 8,
    NumConditionalRequirementsShift = 8,
    HasResilientWitnessesMask = 0x01u << 16,
    HasGenericWitnessTableMask = 0x01u << 17,
    IsConformanceOfProtocolMask = 0x01u << 18,
    HasGlobalActorIsolation = 0x01u << 19,
    NumConditionalPackDescriptorsMask = 0xFFu << 24,
    NumConditionalPackDescriptorsShift = 24
  };
  int_type Value;
```
⇒ `0x30000 = 0x10000 | 0x20000 = HasResilientWitnesses | HasGenericWitnessTable`。低 3 bit 0、bits3-5 = 0（`TypeReferenceKind::DirectTypeDescriptor`）、bit6/7 = 0（非 retro、非合成）、bits8-15 = 0（无条件需求）、bit18/19 = 0、bits24-31 = 0。

#### 1.2 更正：镜像 1872 条描述符的 flags **有 10 种取值**，不是恒 `0x30000`

`r355_conf.py` 遍历 `__TEXT,__swift5_proto`（`0x100ac33d8`，size `0x1d40` = 1872 个 rel32）→ 1872 个描述符（去重后仍 1872，无重复目标）：

| flags | 条数 | 位解码（按 §1.1 掩码） |
|---|---|---|
| `0x30000` | 1153 | kind0 / 无条件需求 / **resilient + GWT** |
| `0x0` | 499 | kind0 / 全 0 / 尾部只有 `+0x08` 的 witness table pattern |
| `0x300c0` | 122 | kind0 / **IsRetroactive(bit6) + IsSynthNonUnique(bit7)** / resilient + GWT |
| `0x8` | 34 | **kind1 = IndirectTypeDescriptor** |
| `0x30008` | 28 | kind1 / resilient + GWT |
| `0x20000` | 20 | **只有 GWT**（无 resilient 见证） |
| `0x10` | 5 | **kind2 = DirectObjCClassName** |
| `0x208` | 4 | kind1 / **NumConditionalRequirements = 2** |
| `0x20108` | 4 | kind1 / NumCondReq = 1 / GWT |
| `0x30148` | 2 | kind1 / retro(bit6) / NumCondReq = 1 / resilient + GWT |
| `0x30080` | 1 | kind0 / **只有 IsSynthNonUnique(bit7)** / resilient + GWT |

⇒ 补证32 §3 / 补证34 §U1 的「`+0x0c` 恒 `0x00030000`（1872/1872）」只对**抽样**成立；全量为 `0x30000` 1153 条 + 其余 719 条。**更正见 §二.1。**

（`TypeReferenceKind` 枚举值取自 `swift_MetadataValues.h:555-563`：`DirectTypeDescriptor = 0x00` / `IndirectTypeDescriptor = 0x01` / `DirectObjCClassName = 0x02` / `IndirectObjCClass = 0x03`，与 `flags>>3 & 7` 的实测取值一一对应。）

#### 1.3 镜像内自证：把 flags 当「尾部长度指令」做平铺消融（`r355_ablate.py`）

ABI 尾部布局（`swift_Metadata.h:2881` `TargetProtocolConformanceDescriptor` 的 TrailingObjects 列表 + `numTrailingObjects` 5 个重载）：
`+0x10` 起依次 `[retro 4B] [NumCondReq × 12B] [NumCondPack × 8B] [ResilientWitnessesHeader 4B + NumWitnesses × 8B] [GenericWitnessTable 12B] [GlobalActorRef 8B]`，每项的开关位就是 `Flags` 里的对应 bit。

以「1871 对相邻描述符中 `desc_i + size(Flags_i) == desc_{i+1}` 的条数（exact-tile）」为判据，逐项做**消融**（只去掉一项）：

| 模型 | exact-tile /1871 | overlap | gap |
|---|---|---|---|
| **A 全项（ABI 原样）** | **1419** | **0** | 452 |
| B 去掉 retro 4B（bit6） | 1306 | **124** | 441 |
| C 去掉 ResilientWitnesses 头 4B | 330 | 0 | 1541 |
| D 无 GWT 12B（bit17） | 311 | 0 | 1560 |
| E GWT 按 8B | 311 | 0 | 1560 |
| F 无 condReq 12B/条 | 1411 | 0 | 460 |
| G 无 condPack 8B/条 | 1419 | 0 | 452 |
| H 无 resilient 整块（bit16） | 330 | 0 | 1541 |
| I 见证按 4B/条 | 330 | 0 | 1541 |
| J 无 GlobalActor 8B（bit19） | 1419 | 0 | 452 |
| K 只按 16B 头 | 308 | 0 | 1563 |

读法：
- **A 无重叠、1419 条精确相接** ⇒ ABI 尾部布局与 flags 位语义在镜像里**自洽**（452 处 gap 是描述符之间夹着别的常量/字符串，如 `0x10097e034`（flags=0x0）末址 `0x10097e044`、下一描述符 `0x10097e0d4`）。
- **B 的 124 处 overlap = 恰好 124 条 bit6 置位描述符（122 + 2）**：去掉 retro 4B 后，resilient 头会读错位（把 retro rel32 当 `NumWitnesses`），尺寸爆炸 ⇒ **bit6（IsRetroactive）的 4B 尾部槽位在镜像里被证实**。
- **C/D/E/H/I 让 exact-tile 从 1419 掉到 ~310–330** ⇒ bit16 的「4B 头 + 8B×N 见证」与 bit17 的「12B GenericWitnessTable」都是**真实存在且尺寸正确**。
- **F 掉 8 条** = 10 条带 `NumConditionalRequirements` 的描述符（`0x208`×4 + `0x20108`×4 + `0x30148`×2）中命中平铺的部分 ⇒ 12B/条成立。
- **G/J 与 A 完全相同** ⇒ 本镜像**无** `NumConditionalPackDescriptors≠0`、无 `HasGlobalActorIsolation=1` 的样本，这两位**镜像内无法验证**（只能引源码）。
- 唯一一条 bit7 单独置位的 `0x1009a09e4`（flags=0x30080，`NumWitnesses=3`）推演末址 `0x1009a0a1c` < 下一描述符 `0x1009a0b10`，**不因 bit7 多算 4B**（与「bit7 无尾部对象」一致）。

#### 1.4 位语义的逐点旁证（`r355_conf.py` 输出，逐字节）

| flags | 描述符 | `+0x04` 目标 | 字节/解 |
|---|---|---|---|
| `0x10`（kind2） | `0x10099acb8` | `0x10099acc8` | `+0x04 = 0c 00 00 00` → 目标处是 C 字符串 **`NSNumber`** ⇒ `DirectObjCClassName` 语义成立 |
| `0x8`（kind1） | `0x100994670` | `0x100b1c930`（`__DATA_CONST`） | 槽内容 `0x80100000000007aa` = dyld chained-fixup ⇒ **间接**类型描述符指针成立 |
| `0x208`（NumCondReq=2） | `0x100994690` | — | `+0x10` 起 24B：`01 00 00 00 | da 77 0f 00 | 0c 9b 0f 00` / `01 00 00 00 | 08 9b 0f 00 | 00 9b 0f 00` = 2 个 12B `GenericRequirementDescriptor`（flags + 2 个 rel32） |
| `0x20000`（仅 GWT） | `0x10097e328` | `+0x08 = 0` | `+0x10` 起 12B = `00 00 | 01 00 | 00 00 00 00 | b0 52 23 00` ⇒ `sizeWords=0`、`privSizeAndRequires=0x0001`（requiresInstantiation=1，源码注释「编译器总是置该位」）、`Instantiator` rel32=0（**null，合法**：`TargetCompactFunctionPointer<..., /*nullable*/ true>`）、`PrivateData → 0x100bb35f0` |
| `0x30000` | `0x1009793e0` | `+0x08 = 0` | `+0x10`：`01 00 00 00` = NumWitnesses=1；`+0x14` 见证 `{req rel32=0x1a615d(奇=间接), impl rel32=0xff68c490 → 0x100005888}`（`__text` 内）；`+0x1c` GWT `{0, 0x0001, inst=null, pd rel32}` |

#### 1.5 全量统计（`r355_conf.py`）

- `GenericWitnessTable`（1330 条）：`WitnessTableSizeInWords` 直方图 `{0:1310, 7:8, 2:4, 4:3, 5:5}`；`PrivSizeAndRequires` `{1:1326, 3:4}`（低 bit 全 1 = requiresInstantiation，源码「无意义、编译器总置位」逐条吻合）；`PrivateData` 1330/1330 落在 `0x100b00000..0x100e00000`。
- `Instantiator`：16/1330 落在 r176 函数起点，其余为 **null（rel32=0）**（nullable 合法）—— 与 §1.4 的第 4 行样本一致。
- `ResilientWitness`（4280 条）：`NumWitnesses` 直方图 `{1:541, 2:26, 3:160, 4:344, 5:30, 6:150, 7:2, 8:5, 9:14, 10:5, 13:14, 21:5, 24:8, 36:2}`；`Impl` 目标 3148/4280 落在 r176 函数起点，其余 1132 条落在 `__TEXT,__swift5_typeref`（`0x1009ea3e0` 起，如 `0x1009ea633`/`0x1009ea59d`）= 非函数类见证（关联类型见证等），与 `TargetResilientWitness::getWitness()` 按 `ProtocolRequirementFlags.isFunctionImpl()` 二分一致。

**可直接实现**：解析一条协议一致性描述符 = 读 16B 头 → 按 `Flags` 掩码逐层推进（见 §1.3 表 A）→ `bit16` 取 `[u32 N][N×{rel32 req, rel32 impl}]`、`bit17` 取 12B GWT。`0x08` 为 0 时不要去解 witness table pattern（见 §2）。

---

### 2. 闭合 补证34 U2：`+0x08` = `WitnessTablePattern`，**非恒 0**

#### 2.1 字段名与语义（`swift_Metadata.h:2919-2926`）

```cpp
  /// The witness table pattern, which may also serve as the witness table.
  TargetRelativeDirectPointer<Runtime, const TargetWitnessTable<Runtime>>
      WitnessTablePattern;

  /// Various flags, including the kind of conformance.
  ConformanceFlags Flags;
```
⇒ 头 16B 的四个字段顺序：`+0x00 Protocol`（rel32）、`+0x04 TypeRef`、`+0x08 WitnessTablePattern`（rel32）、`+0x0c Flags`。`getWitnessTablePattern()` 直接返回它。

#### 2.2 更正：`+0x08` 有 562 条非 0、1310 条为 0，且与 bit16 **完全互斥**

`r355_ablate.py` 交叉表（1872 条全量）：

| flags | `+0x08 != 0` | `+0x08 == 0` |
|---|---|---|
| `0x0` | 499 | 0 |
| `0x8` | 34 | 0 |
| `0x10` | 5 | 0 |
| `0x20000` | 16 | **4** |
| `0x20108` | 4 | 0 |
| `0x208` | 4 | 0 |
| `0x30000` | 0 | 1153 |
| `0x30008` | 0 | 28 |
| `0x30080` | 0 | 1 |
| `0x300c0` | 0 | 122 |
| `0x30148` | 0 | 2 |

- **1306 条 bit16 置位（resilient 路线）→ `+0x08` 全部为 0**（1153+28+1+122+2 = 1306，0 例外）。
- **566 条 bit16 清零 → 562 条 `+0x08` 非 0**（目标全部落在 `__DATA_CONST` 的 `0x100b23xxx..0x100b3xxxx`，如 `0x10097e034 +0x08` → `0x100b23cb0`，即 witness table pattern 本体）；唯一 4 条例外是 `flags=0x20000` 且 `WitnessTableSizeInWords == 0`、`Instantiator == null`（`0x10097e328`/`0x10097fd88`/`0x100981038`/`0x100986ed0`）。
- 判据合起来即：`+0x08 == 0 ⟺ (bit16 置位) ∨ (GWT.sizeWords == 0)` —— **本质是「没有内联 witness table pattern」**：resilient 路线的见证放在 §1.3 的 resilient 见证数组里；4 条例外由运行期完全生成。

#### 2.3 libswiftCore 消费侧源码（解释「为什么可以为 0」）

`swift_Metadata.cpp:7009-7045`（`instantiateWitnessTable`）：

```cpp
  size_t numPatternWitnesses = genericTable->WitnessTableSizeInWords;
  ...
  if (auto pattern = reinterpret_cast<void * const *>(
            &*conformance->getWitnessTablePattern())) {
    auto requirements = protocol->getRequirements();
    for (size_t i = 0, e = numPatternWitnesses; i < e; ++i) { ... }
  } else {
    // Put the conformance descriptor in place. Instantiation will fill in the
    // rest.
    assert(numPatternWitnesses == 0);
    table[0] = (void *)conformance;
  }
```
⇒ 运行期把 `WitnessTablePattern == nullptr` 当作「无 pattern」的合法状态，并 `assert(numPatternWitnesses == 0)`；本镜像 1310 条 `+0x08==0` 的描述符里，`WitnessTableSizeInWords` 确实为 **0**（1306 条 resilient 的 GWT.sizeWords 全 0 + 4 条例外 0）——与 `assert` 完全吻合。

**可直接实现**：`if (u32(desc+8) == 0)` 则该一致性无可内联见证表；有 bit17 时用 12B GWT 的 `sizeWords`（应为 0）确定 pattern 见证数。

---

### 3. 闭合 补证34 U3：VWT `Flags 0x02000000` = `IsAddressableForDependencies`

#### 3.1 源码定义（`swift_MetadataValues.h:222-249`，`class TargetValueWitnessFlags`）

```cpp
  enum : uint32_t {
    AlignmentMask =                0x000000FF,
    // unused                      0x0000FF00,
    IsNonPOD =                     0x00010000,
    IsNonInline =                  0x00020000,
    // unused                      0x00040000,
    HasSpareBits =                 0x00080000,
    IsNonBitwiseTakable =          0x00100000,
    HasEnumWitnesses =             0x00200000,
    Incomplete =                   0x00400000,
    IsNonCopyable =                0x00800000,
    IsNonBitwiseBorrowable =       0x01000000,
    IsAddressableForDependencies = 0x02000000,
    // unused                      0xFC000000,
  };
```
并带 doc：
```cpp
  /// True if values of this type are addressable-for-dependencies, meaning
  /// that values of this type should be passed indirectly to functions that
  /// produce lifetime-dependent values that could possibly contain pointers
  /// to the inline storage of this type.
  bool isAddressableForDependencies() const { return Data & IsAddressableForDependencies; }
```
同文件 `MaxNumExtraInhabitants = 0x7FFFFFFF`；`r235_ValueWitnessTable.h:153` `isValueInline(isBT,size,align) = isBT && size <= sizeof(TargetValueBuffer) && align <= alignof(TargetValueBuffer)`，`NumWords_ValueBuffer = 3`（`swift_MetadataValues.h:46`）⇒ 内联缓冲 24 B。
另 `r235_ValueWitnessTable.h:179` 有访问器 `bool isAddressableForDependencies() const`，证明这是运行期/反射可读的正式位。

#### 3.2 镜像内四个原值逐位解码（`r335_vwt.py` 实测字节）

| VWT 地址 | Size | Stride | Flags | ExtraInhabitants | 逐位解（按 §3.1 掩码） |
|---|---|---|---|---|---|
| `0x100b26410`（`ReaderSettings`） | `0xc2` | `0xc8` | `0x02030007` | `0x7fffffff` | **AFD** \| IsNonPOD \| IsNonInline \| alignMask 7（align 8） |
| `0x100b302d0` | `0x38` | `0x38` | `0x00030007` | `0x7fffffff` | IsNonPOD \| IsNonInline \| alignMask 7（**无 AFD**） |
| `0x100b30258`（`ReaderCatalogList` 泛型 VWT） | `0` | `0` | `0x00400000` | `0` | **Incomplete** |
| `0x10098bea0`（`__const` 静态 4 字布局，`fieldTypes[5]`） | `0x10` | `0x10` | `0x02100007` | `0x7ffffffe` | **AFD** \| IsNonBitwiseTakable \| alignMask 7 |

字节原文（`r335_vwt.py`）：
```
+0x40 Size @100b26450 = 00000000000000c2
+0x48 Stride @100b26458 = 00000000000000c8
+0x50 Flags|ExtraInhabitants @100b26460 = 7fffffff02030007
+0x50 Flags|ExtraInhabitants @100b30320 = 7fffffff00030007
+0x50 Flags|ExtraInhabitants @100b302a8 = 0000000000400000
```

#### 3.3 三条自洽性检验（镜像内）

1. **`Incomplete = 0x00400000` 被镜像自证**：`0x100b30258` 的 `size=0, stride=0` 且 flags 恰为 `0x00400000`；源码 `isIncomplete()` 的 doc「its external layout (size, etc.) is meaningless pending completion of the metadata layout」逐字对上。这是本轮**唯一不依赖版本猜测的位级自证**（说明本镜像的 flags 位编号与 6.2.1 头一致）。
2. **`IsNonInline = 0x00020000` 与 `isValueInline` 公式一致**：24 B 阀值下 `0x38`(56 B) 与 `0xc2`(194 B) 都置了 NonInline；`0x10`(16 B) 未置。
3. **`IsNonPOD = 0x00010000`**：`ReaderSettings`、`0x38` 类型置位（含引用/字符串），`0x10` 类型未置（POD）。

残留不自洽（已记入 §U4.3 旁证待验证）：`0x02100007` 的 `IsNonBitwiseTakable` 置位但 `IsNonInline` 未置，按 §3.1 的 `isValueInline` 公式应非内联。可能因为 `0x10098bea0` 是**编译器占位布局**而非真实 VWT 尾。

#### 3.4 结论

- `0x02000000` = **`IsAddressableForDependencies`**（Swift ABI 位名，SDK 26.1 / Swift 6.2.x 与本地头文件同代，见文首版本对齐）。
- 消费侧：补证34 §U3 的判断（镜像内无消费者）**维持**——本镜像 `__text` 不读该位；读它的只有 libswiftCore（如 `swift_getTypeLayout`/反射）。编译器侧置位规则 `SILType::isAddressableForDeps(SILModule, TypeExpansionContext)`（`r255_lib_IRGen_GenType.cpp:622-627` `FixedTypeInfo::getIsAddressableForDependencies`）**不在本地源码副本内**，故「哪些类型会置位」仍属外部依赖（本条不影响位名闭合）。
- 镜像内分布：4 个样本中 2 置位（`ReaderSettings`、`0x10` 静态布局）、1 清零（`0x38`）、1 为 Incomplete（该位另算）。

---

## 二、更正

| # | 原表述（位置） | 新证据 | 改判 |
|---|---|---|---|
| 1 | 补证32 §3 / 补证34 §U1「`__swift5_proto` 1872 条所指向描述符 `+0x0c` **恒** `0x00030000`（1872/1872）」 | §1.2 全量直方图：`0x30000` 1153、`0x0` 499、`0x300c0` 122、`0x8` 34、`0x30008` 28、`0x20000` 20、`0x10` 5、`0x208` 4、`0x20108` 4、`0x30148` 2、`0x30080` 1 | 「恒 0x30000」**不成立**（仅 1153/1872 = 61.6%）。前轮结论应是在 `TextAnnotation` 等少数样本上外推 |
| 2 | 补证32 §7.2 / 补证34 §U2「1872/1872 该字（`+0x08`）= 0」 | §2.2 交叉表：562 条非 0（目标全在 `__DATA_CONST`），1310 条为 0；且与 bit16 完全互斥 | 「恒 0」**不成立**；正名为 `WitnessTablePattern`，为 0 只出现在 resilient 路线（或 GWT.sizeWords==0） |
| 3 | 补证34 §U2「判据：须知道本镜像链接的 libswiftCore 的 `TargetConformanceDescriptor` 版本布局……本机不可静态证，建议降级为外部依赖项」 | 本地已有 `swift_Metadata.h` / `swift_MetadataValues.h`（Swift 6.2.1，与 `LC_BUILD_VERSION sdk=26.1.0` 同代），`+0x08` 字段定义与 `instantiateWitnessTable` 消费代码俱在 | **不必降级**：`+0x08` 已闭合（§2）。真正的外部依赖只剩「运行期实际加载的 libswiftCore build 是否与本头文件逐字一致」，这对本镜像已由 §1.3 平铺实验间接验证（1419 tile / 0 overlap） |
| 4 | 补证34 §U4「`fieldTypes[0] = &VWT(_$sBbWV)+0x40`（`Builtin.Bool`，**1/1**）」 | `r321_mangling.rst:721`：`'Bb' // Builtin.BridgeObject`；`$s` + `Bb` + `WV` = `Builtin.BridgeObject` 的 VWT（指针宽 8/8、非 POD） | 符号是 **`Builtin.BridgeObject`（8/8，非 POD）**，不是 `Builtin.Bool`（1/1）。`items: Array<ID>` 是 8/8 非 POD ⇒ 尺寸与 POD 性**吻合**，「大小不符」的矛盾消失（详见 §U4） |

---

## 三、未证实

### U3 已移入 §3（VWT `Flags 0x02000000` = `IsAddressableForDependencies`）；本节只剩 U4。

### U4 `ReaderCatalogList` 的 `fieldTypes[0]/[3]` 为何是 builtin VWT 占位 —— **未证实（但「大小对不上」的矛盾已解除，见 §二.4）**

#### U4.1 完成函数逐指令（`0x100400cb8`，51 条，`r326_dump.py 0x100400cb8 0x100400d90`）

```
100400ccc: adrp x8, 0x100b1c000 ; 100400cd0: ldr x8, [x8, #0x528]  ; → GOT 槽 0x100b1c528 bind = _$sBbWV
100400cd4: add  x8, x8, #0x40                                       ; &VWT+0x40 = 该类型的 4 字 TypeLayout
100400cd8: str  x8, [sp]                                            ; fieldTypes[0]
100400cdc: ldr  x1, [x0, #0x20]                                     ; x1 = md+0x20（泛型实参区）
100400ce0: ldr  x2, [x0, #0x10]                                     ; x2 = md+0x10
100400ce4: adrp x3, 0x100b1d000 ; 100400ce8: ldr x3, [x3, #0x158]   ; x3 = _$ss12IdentifiableTL
100400cec: adrp x4, 0x100b1c000 ; 100400cf0: ldr x4, [x4, #0x4d8]   ; x4 = _$s2IDs12IdentifiablePTl
100400cf4: mov  w0, #0xff                                           ; 0xff = 需求序号/种类
100400cf8: bl   0x100976e38                                         ; swift_getAssociatedTypeWitness
100400cfc: mov  x1, x0 ; 100400d00: mov w0, #0x13f
100400d04: bl   0x10097556c                                         ; 状态查询（GenericRequirement 求值）
100400d08: cmp  x1, #0x3f ; 100400d0c: b.hi 0x100400d70              ; 未就绪 → 返回依赖（不写 offsets）
100400d10: ldur x8, [x0, #-0x8]                                     ; x8 = 该 metadata 的 VWT
100400d14: add  x8, x8, #0x40
100400d18: adrp x9, 0x10098d000 ; 100400d1c: add x9, x9, #0x488      ; x9 = 0x10098d488（__const 静态 4 字布局）
100400d20: stp  x8, x9, [sp, #0x8]                                  ; fieldTypes[1]=运行时 ID 布局, [2]=0x10098d488
100400d24: adrp x8, 0x100b1c000 ; 100400d28: ldr x8, [x8, #0x538]   ; → 0x100b1c538 bind = _$sBi64_WV
100400d2c: add  x8, x8, #0x40                                       ; fieldTypes[3] = Builtin.Int64 布局
100400d30: adrp x9, 0x100b1d000 ; 100400d34: ldr x9, [x9, #0x968]   ; → 0x100b1d968 bind = _$syycWV
100400d38: add  x9, x9, #0x40                                       ; fieldTypes[4] = () -> () 布局
100400d3c: stp  x8, x9, [sp, #0x18]
100400d40: adrp x8, 0x10098b000 ; 100400d44: add x8, x8, #0xea0      ; fieldTypes[5] = 0x10098bea0
100400d48: str  x8, [sp, #0x28]
100400d4c: mov  x3, sp                                              ; x3 = 6 元指针数组
100400d50: add  x4, x19, #0x30 ; 100400d58: mov x1, #0x0 ; 100400d5c: mov w2, #0x6
100400d60: bl   0x100976fb8                                         ; swift_initStructMetadata(md,0,6,fieldTypes,md+0x30)
```
（`x0 = x19 = md`；`w2 = 6 = NumFields`；`x4 = md+0x30 = md + 8*FOVOff(6)` —— 与补证34 §3.3 恒等式一致。）

字段名与字段类型（`FieldDescriptor @ 0x100aa94ec`，`FieldRecordSize=12, NumFields=6`）：

| i | field name | FieldRecord 的 mangledTypeName（原始串，长度前缀保留） |
|---|---|---|
| 0 | `items` | `SayxG` = `Array<τ_0_0>` |
| 1 | `currentID` | `\x02ID` = 符号引用「ID」（泛型参数） |
| 2 | `settings` | `\x02\x87\xb0\x0b`（分段符号引用，未解） |
| 3 | `maximumListHeight` | `\x02\x0b\r\x0c`（分段符号引用，未解） |
| 4 | `row` | `q_xc`（函数类型，`() -> ()` 类） |
| 5 | `_contentHeight` | `\x02\xf7\xeb\x0b`（`FieldRecord.Flags = 0x2` = var） |

#### U4.2 fieldTypes[0]/[3] 的符号身份（**更正 补证34 §U4 的「Builtin.Bool(1/1)」**）

- `r321_mangling.rst:721`：`type ::= 'Bb'                              // Builtin.BridgeObject`。`$s` + `Bb` + `WV` ⇒ **`_$sBbWV` = `Builtin.BridgeObject` 的 VWT**，不是 `Builtin.Bool`（`Sb` 才是 Swift.Bool；`Bi1_` 是 Builtin.Int1）。
- `Builtin.BridgeObject` 是**指针宽**（8 B / align 8）对象引用类型，非 POD（带 side table）；与 `items: Array<ID>`（8 B / align 8，含 refcount 缓冲区 ⇒ 非 POD）**尺寸与 POD 性都吻合**。
- `_$sBi64_WV` = `Builtin.Int64`（8 B / align 8，POD），与 `maximumListHeight: CGFloat`（arm64 上 CGFloat = 8 B / align 8，POD）**尺寸与 POD 性都吻合**。
- 影像内 `__TEXT,__swift5_builtin`（`0x100ab9e20`，size `0x528`，66 条 20 B `{rel32 TypeName, u32 Size, u16 Alignment, u16, u32 Stride, u32 NumExtraInhabitants}`）证实存在大量 8/8/8 与 16/16/8 的 builtin 布局（例：`0x100ab9e48` 处 `size=8 stride=8 align=8`，`0x100ab9e34` 处 `size=16 stride=16 align=8`）；`Builtin.BridgeObject` 与 `Builtin.Int64` 均在此列。

#### U4.3 结论与仍未证实的部分

- **闭合**：补证34 §U4 的「`[0]` 是 `Builtin.Bool`（1/1）vs `items: Array<T>`（8/8），大小不符」**前提错误**（mangling `Bb` 误读）。按正确符号，6 个 `fieldTypes` 的 size/align/POD 性与 6 个字段逐一自洽：`8/non-POD`、`8(运行时 ID)`、`0xc2`、`8/POD`、`8`、`0x10`。
- **经验规则（本镜像内 1 例，标为推断）**：元素/字段类型**无法用静态 VWT 符号引用**时（`Array<ID>` 依赖泛型参数；`CGFloat` 是 CoreGraphics 的 typealias），发射器用一个「**布局等价 builtin**」占位（同 size/stride/alignment + 同 POD 性），因为 `swift_initStructMetadata` 只从 `fieldTypes[i]` 读 `{size, stride, flags.alignmentMask/IsNonPOD/IsBitwiseTakable}` 来算偏移与结构体自身 flags（`swift_Metadata.cpp:2807-2856 performBasicLayout` 逐行只读这些位）。
- **仍未证实**：具体选择哪一个 builtin 的规则（为什么 `Array<ID>` 选 BridgeObject 而不是别的 8 B 非 POD 类型；为什么 `CGFloat` 不直接用 `CGFloat` 的 VWT）。判据缺口：本地 Swift 源码副本**没有**发射 metadata pattern 字段布局数组的函数——`rg -n "fieldTypes" GenMeta.cpp` 只命中 1 处（`6370: Type.getFieldType(field, …)`，那是算固定偏移用的），`r292_GenStruct.cpp` 只有 `performLayout`；`emitFieldTypes` 在全部本地 `.cpp/.h` 中**零命中**。⇒ 需取 `swift/lib/IRGen/GenMeta.cpp` 对应 `TypeMetadataBuilder::emitFieldTypes`（或同代文件）才能定名。
- **旁证待验证**：`0x10098bea0`（字段 5 的静态 4 字布局）为 `{size 0x10, stride 0x10, flags 0x02100007, xi 0x7ffffffe}`，其中 `0x00100000 = IsNonBitwiseTakable` 已置位但 `0x00020000 = IsNonInline` **未**置位；按 `r235_ValueWitnessTable.h:153 isValueInline(isBT, size, align) = isBT && size <= sizeof(TargetValueBuffer) && align <= alignof(...)`（`NumWords_ValueBuffer = 3` ⇒ 24 B）应判「非内联」。该不自洽说明 `0x10098bea0` 可能也是一枚**编译器占位布局**而非真实 VWT 尾（与本节主题呼应）——**待验证**。

---

## 四、本轮脚本与命令（可复现）

```bash
# ① 版本对齐：两个 MetadataValues 副本的 ConformanceFlags / TargetValueWitnessFlags 块是否一致
python3 - <<'EOF'
a=open('/tmp/txtr/swift_MetadataValues.h').read(); b=open('/tmp/txtr/r262_MV_swift-6.2.1-RELEASE.h').read()
for tag in ('class ConformanceFlags','class TargetValueWitnessFlags'):
    ia=a.find(tag); ib=b.find(tag); print(tag, a[ia:ia+2600]==b[ib:ib+2600])
EOF
#   → 两个块 True/True；LC_BUILD_VERSION minos=17.0.0 sdk=26.1.0

# ② 一致性描述符全量结构化解析（flags 直方图 + 平铺检验 + GWT/见证统计）
python3 /tmp/txtr/r355_conf.py
# ③ flags 位消融实验 + +0x08 × flags 交叉表
python3 /tmp/txtr/r355_ablate.py
# ④ 源码依据（逐行）
sed -n '814,840p'  /tmp/txtr/swift_MetadataValues.h   # ConformanceFlags 掩码
sed -n '228,246p'  /tmp/txtr/swift_MetadataValues.h   # TargetValueWitnessFlags 掩码（IsAddressableForDependencies=0x02000000）
sed -n '2919,2926p' /tmp/txtr/swift_Metadata.h        # WitnessTablePattern / Flags
sed -n '7009,7045p' /tmp/txtr/swift_Metadata.cpp      # instantiateWitnessTable 的 nullptr 分支
sed -n '153,157p'  /tmp/txtr/r235_ValueWitnessTable.h # isValueInline 公式
sed -n '46p'       /tmp/txtr/swift_MetadataValues.h   # NumWords_ValueBuffer = 3（24 B 内联阀值）
sed -n '721p'      /tmp/txtr/r321_mangling.rst        # 'Bb' // Builtin.BridgeObject

# ⑤ VWT 尾 4 字直读（§3.2 表）
python3 /tmp/txtr/r335_vwt.py 0x100b26410 0x100b302d0 0x100b30258

# ⑥ ReaderCatalogList 完成函数全函数（51 条，§U4.1）
python3 /tmp/txtr/r326_dump.py 0x100400cb8 0x100400d90
#    对照完成函数（5 字段，另一套 fieldTypes 组装）：
python3 /tmp/txtr/r326_dump.py 0x10045e100 0x10045e180

# ⑦ 字段名/字段类型（FieldDescriptor @0x100aa94ec，FieldRecordSize=12）
python3 - <<'EOF'
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
u32=lambda va: struct.unpack_from('<I',B,va-BASE)[0]
s32=lambda va: struct.unpack_from('<i',B,va-BASE)[0]
da=0x100aa94ec
for i in range(u32(da+12)):
    r=da+16+12*i
    tn=r+4+s32(r+4); fn=r+8+s32(r+8)
    print(i, hex(u32(r)), B[tn-BASE:B.find(b'\0',tn-BASE,tn-BASE+40)],
          B[fn-BASE:B.find(b'\0',fn-BASE,fn-BASE+48)].decode())
EOF

# ⑧ 编译器侧缺口实测（U4 未证实项判据）
rg -n "fieldTypes" /tmp/txtr/GenMeta.cpp /tmp/txtr/r292_GenStruct.cpp   # 无 emitFieldTypes
```

脚本：`/tmp/txtr/r355_conf.py`（新增）、`/tmp/txtr/r355_ablate.py`（新增）；复用 `r326_dump.py`、`r335_vwt.py`、`r171_fixups.pkl`、`r176_fstarts.json`、`r321_mangling.rst`

---

## 五、统计

| 类别 | 条数 | 条目 |
|---|---|---|
| 闭合 | 3 | §1 ConformanceFlags 位语义（`0x30000` = bit16 `HasResilientWitnesses` | bit17 `HasGenericWitnessTable`）+ 1871 对平铺消融的镜像自证（1419 tile / 0 overlap）；§2 `+0x08` = `WitnessTablePattern`，与 bit16 完全互斥（562 非 0 / 1310 为 0）；§3 VWT `Flags 0x02000000` = `IsAddressableForDependencies` |
| 更正 | 4 | 「flags 恒 0x30000」（§二.1）；「`+0x08` 恒 0」（§二.2）；「`+0x08` 须降级为外部依赖」（§二.3）；「`_$sBbWV` = Builtin.Bool(1/1)」（§二.4） |
| 未证实 | 1 | §U4 的残余：`fieldTypes[0]/[3]` 用「布局等价 builtin」占位的**选择规则**（本地 Swift 源码副本缺 `emitFieldTypes`）；另带 1 条旁证待验证（`0x10098bea0` 的 `IsNonBitwiseTakable`/`IsNonInline` 不自洽） |

**本轮新增可复用规则（可直接进工程实现）**

1. `ConformanceFlags`：`kind=(f>>3)&7`（0=DirectTypeDescriptor / 1=IndirectTypeDescriptor / 2=DirectObjCClassName）、`isRetroactive=(f>>6)&1`（尾部 +4B）、`isSynthNonUnique=(f>>7)&1`、`NumCondReq=(f>>8)&0xFF`（×12B）、`HasResilientWitnesses=(f>>16)&1`（尾部 `[u32 N][N×8B]`）、`HasGenericWitnessTable=(f>>17)&1`（尾部 12B）、`IsConformanceOfProtocol=(f>>18)&1`、`HasGlobalActorIsolation=(f>>19)&1`（尾部 8B）、`NumCondPack=(f>>24)&0xFF`（×8B）；尾部块**顺序固定**为 retro → condReq → condPack → resilientHeader+见证 → GWT → globalActor。
2. `+0x08 = WitnessTablePattern`：为 0 表示「无内联见证表」（resilient 路线或 `GWT.WitnessTableSizeInWords==0`），此时见证在 bit16 尾块里（1306 条 bit16 描述符的 `NumWitnesses` 直方图 `{1:541, 2:26, 3:160, 4:344, 5:30, 6:150, 7:2, 8:5, 9:14, 10:5, 13:14, 21:5, 24:8, 36:2}`，合计 1306，无一条为 0）。
3. `GenericWitnessTable`（12 B）：`+0 u16 WitnessTableSizeInWords`、`+2 u16 (privSizeInWords<<1 | requiresInstantiation)`（本镜像 requiresInstantiation 恒 1）、`+4 rel32 Instantiator`（**可为 0/null**）、`+8 rel32 PrivateData`（本镜像 1330/1330 有效）。
4. `TargetValueWitnessFlags`：`Incomplete=0x00400000`（未定尺寸的泛型 VWT 必置）、`IsNonBitwiseTakable=0x00100000`、`IsNonInline=0x00020000`、`IsNonPOD=0x00010000`、`IsAddressableForDependencies=0x02000000`、`extraInhabitants=0x7fffffff`（`MaxNumExtraInhabitants`）。
5. 泛型 struct 元数据模式的 `fieldTypes[i]`：允许是「`&外部VWT+0x40`」/「`__const` 内 4 字静态布局」/「运行时 `md[-8]+0x40`」/「布局等价 builtin 占位」四种形态；解析时只需读 `{size@+0, stride@+8, flags@+0x10, xi@+0x14}`。

