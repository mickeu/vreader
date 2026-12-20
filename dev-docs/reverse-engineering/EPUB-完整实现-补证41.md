# 静页阅读反汇编取证 · EPUB 完整实现 补证41（第 386 轮 B 支）

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（上界 0x100977344）；函数边界只用 `/tmp/txtr/r176_fstarts.json`
- 承接：`EPUB-完整实现-补证40.md` §四 未证实 1 / 2 / 3 / 4 / 5 / 6
- 本轮点名（4 条，只做这 4 条）：
  1. `FUNCTION_MANGLING` 宏字面值 + `ValueWitness` 枚举顺序 + `addGenericArgument` 顺序
  2. R0 只计 kind 0 的源码依据
  3. 2 条无 completer 引用记录（0x100995f18、0x1009a3af0）的字段型来源
  4. `_epubSnapshot` 的 `<ref>y<ref>SgG` 完整解名

---

## 方法

- 每条结论给「地址 + 指令/字节原文 + 中文解释」，分入「闭合 / 强推断 / 未证实」。
- 源码：Swift 6.2.1 副本 `/tmp/irgen_dl/`（lib/IRGen）、`/tmp/rt_dl/`（stdlib + include）。缺的头文件先本地 grep，再 `curl --max-time 20` 试 GitHub raw。
- 新脚本前缀 `r386b_`，产物 `/tmp/txtr/r386b_*`。不碰 `/tmp/vr-tools`，不改 `进度.md`。

（草稿：以下各节随取证进度即时补写。）

---

## 一、结论汇总

| # | 点名条目 | 结论 | 节 |
|---|---|---|---|
| 1 | `FUNCTION_MANGLING` 宏字面值 + `ValueWitness` 枚举顺序 + `addGenericArgument` 顺序 | **闭合**。`FUNCTION_MANGLING` = `yyc`（`ManglingMacros.h:55-56` + :48/:49），`VALUE_WITNESS_SYM(Ty)` = `$s…WV`（:79-80）⇒ `_$syycWV`；`enum class ValueWitness`（`IRGen/ValueWitness.h:66-72`）index 8 = `Size` → `+0x40`，`flags` @`+0x50`、`extraInhabitantCount` @`+0x54`（均 4 B，基础 VWT 0x58 B）；`addGenericArgument` 即 6.2.1 的 `addGenericRequirement`，顺序 = 泛型区（P 个字 + R 个字）→ 字段偏移向量（4 B/项）。 | §2.1 |
| 2 | R0 只计 kind 0 的源码依据 | **闭合**。`GenProto.cpp:298-317` 对 `SameType/Superclass/SameShape/Layout` 直接 `continue`，只有 `Conformance`（且 `protocolRequiresWitnessTable`）产生槽；`GenericTypeRequirements` 无二次过滤。镜像侧 13/13：`FOVOff == 2 + NumKeyArguments == 2 + NumParams + #kind0`；`Units` 的 kind 1 描述符 `raw=0x00000001` key 位=0。 | §2.1.4 / §2.2 |
| 3 | `0x100995f18`、`0x1009a3af0` 的字段型来源 | **强推断（主体闭合）**。两条都是 24 B `TypeLayout` 记录，作 **enum 多载荷补全函数**（`Role` desc 0x1009ddd50 / `ReadiumWebPubParserError` desc 0x1009e8ad4）里 `_swift_getTupleTypeLayout2` 的第 2 元素；`0x100995f18` 另被 struct 补全函数 `0x1004f4c30` 当 `fieldTypes[3]`（4 字段 struct 的第 4 属性）。与 `Optional<…>` 同族但具体类型未解；`0x1004f4c30` 宿主未定位。 | §2.3 |
| 4 | `_epubSnapshot` 的 `<ref>y<ref>SgG` | **闭合**。= **`SwiftUI.State<Optional<EPUBCanvasSnapshot>>`**（`y` = bound-generic-args 起点，`Sg` = Optional，`G` = 收尾）；`EPUBCanvasSnapshot`（0x1009d82b8，2 字段）= `{ image: UIImage, frame: CGRect }`。 | §2.4 |

**未证实共 4 条**（§四）：`0x1004f4c30` 的宿主 struct、`protocolRequiresWitnessTable` 本体、两条记录的具体类型、3 个 runtime 符号的参数序。

---

## 二、逐条证据

### 2.1 条目 1：`FUNCTION_MANGLING` 宏字面值 + `ValueWitness` 枚举顺序 + `addGenericArgument` 顺序（闭合）

#### 2.1.1 `FUNCTION_MANGLING` = `yyc`（宏定义逐字命中，补证40 §四-1 转闭合）

文件：`include/swift/Demangling/ManglingMacros.h`（本轮下载，存 `/tmp/txtr/r386b_ManglingMacros.h`，与 swift-6.2.1-RELEASE 同一 tag）：

```
:37  #define MANGLING_CONCAT2_IMPL(a, b) a##b
:40  #define MANGLING_CONCAT2(a, b) MANGLING_CONCAT2_IMPL(a, b)
:42  #define MANGLE_SYM(Ops) MANGLING_CONCAT2(MANGLING_PREFIX, Ops)
:24  #define MANGLING_PREFIX $s
:48  #define NO_ARGS_MANGLING yy
:49  #define FUNC_TYPE_MANGLING c
:55  #define FUNCTION_MANGLING \
:56            MANGLING_CONCAT2(NO_ARGS_MANGLING, FUNC_TYPE_MANGLING)
:79  #define VALUE_WITNESS_SYM(Ty) \
:80            MANGLE_SYM(MANGLING_CONCAT2(Ty, WV))
```

逐层展开：`FUNCTION_MANGLING` = `MANGLING_CONCAT2(yy, c)` = `yyc`（:55-56 + :48 + :49 + :37）；
`VALUE_WITNESS_SYM(FUNCTION_MANGLING)` = `MANGLE_SYM(yyc ## WV)` = `$s` `yyc` `WV`（:79-80 + :42 + :24）= **`$syycWV`**，Mach-O 加前导下划线 ⇒ **`_$syycWV`**。

`/tmp/rt_dl/KnownMetadata.cpp:258-261` 用的正是这个宏：

```cpp
/// The basic value-witness table for escaping function types.
const ValueWitnessTable
  swift::VALUE_WITNESS_SYM(FUNCTION_MANGLING) =
    ValueWitnessTableForBox<ThickFunctionBox>::table;
```

同文件 `:263-265` 是 `DIFF_FUNCTION_MANGLING`、`@noescape` 与 `@convention(thin)` 各有独立宏（`:58-65`）：
`DIFF_FUNCTION_MANGLING` = `yy` + `Yjrc`（:51）= `yyYjrc`；`NOESCAPE_FUNCTION_MANGLING` = `yy` + `XE`（:50）= `yyXE`；
`THIN_FUNCTION_MANGLING` = `yy` + `Xf`（:64-65）= `yyXf`。**四条互不相同** ⇒ `_$syycWV` 只能是 escaping(thick) 的 `() -> ()`，补证40 §四-1 的「强推断」升级为**闭合**。
顺带：`:45 #define EMPTY_TUPLE_MANGLING yt` ⇒ `_$sytN` / `_$sytWV` = 空元组 `()`，与该符号在 `Task<Void,Never>` 泛型实参三件套里的用途一致。

#### 2.1.2 `enum class ValueWitness` 的完整顺序（补证40 §四-2 转闭合）

定义本体：`include/swift/IRGen/ValueWitness.h:66-72`（本轮下载，存 `/tmp/txtr/r386b_IRGen_ValueWitness.h`；`/tmp/irgen_dl/IRGenModule.h:167` 只是前置声明）：

```cpp
enum class ValueWitness : unsigned {
#define WANT_ALL_VALUE_WITNESSES
#define VALUE_WITNESS(lowerId, upperId) upperId,
#define BEGIN_VALUE_WITNESS_RANGE(rangeId, upperId) First_##rangeId = upperId,
#define END_VALUE_WITNESS_RANGE(rangeId, upperId) Last_##rangeId = upperId,
#include "swift/ABI/ValueWitness.def"
};
```

展开次序由 `include/swift/ABI/ValueWitness.def` 的书写顺序决定（本轮下载，存 `/tmp/txtr/r386b_ValueWitness.def`；`FUNCTION_VALUE_WITNESS`/`DATA_VALUE_WITNESS` 缺省都退化成 `VALUE_WITNESS(lowerId,upperId)`，见 def:`70-71`、`79-80`）：

| index | 枚举名（upperId） | def:行 | 表内偏移 |
|---|---|---|---|
| 0 | `InitializeBufferWithCopyOfBuffer` | `:102-105` | +0x00 |
| 1 | `Destroy` | `:120-123` | +0x08 |
| 2 | `InitializeWithCopy` | `:129-132` | +0x10 |
| 3 | `AssignWithCopy` | `:138-141` | +0x18 |
| 4 | `InitializeWithTake` | `:148-151` | +0x20 |
| 5 | `AssignWithTake` | `:158-161` | +0x28 |
| 6 | `GetEnumTagSinglePayload` | `:167-170` | +0x30 |
| 7 | `StoreEnumTagSinglePayload` | `:177-180` | +0x38 |
| **8** | **`Size`** | `:188-190` | **+0x40** |
| 9 | `Stride` | `:202-204` | +0x48 |
| 10 | `Flags` | `:231-233` | +0x50 |
| 11 | `ExtraInhabitantCount` | `:238-240` | +0x54 |
| 12 | `GetEnumTag` | `:263-266` | +0x60 |
| 13 | `DestructiveProjectEnumData` | `:274-277` | +0x68 |
| 14 | `DestructiveInjectEnumTag` | `:283-286` | +0x70 |

区间哨兵由同一 x-macro 生成：
- `:192-193` `BEGIN_VALUE_WITNESS_RANGE(TypeLayoutWitness, Size)` ⇒ **`First_TypeLayoutWitness = Size = 8`**；
- `:195-196` `BEGIN_VALUE_WITNESS_RANGE(RequiredTypeLayoutWitness, Size)` ⇒ `First_RequiredTypeLayoutWitness = 8`；
- `:242-243` `END_VALUE_WITNESS_RANGE(RequiredTypeLayoutWitness, ExtraInhabitantCount)` ⇒ `Last_RequiredTypeLayoutWitness = 11`；
- `:245-246`/`:248-249` ⇒ `Last_RequiredValueWitness = 11`、`Last_TypeLayoutWitness = 11`；
- `:268-269`/`:288-292` ⇒ 枚举见证 12..14，`Last_ValueWitness = 14`。

`ValueWitness.h:80-85` 由此算出 `MaxNumValueWitnesses = 15`、`MaxNumTypeLayoutWitnesses = 11-8+1 = 4`。
⇒ **index 8 = Size**，且这张表与镜像实测（补证40 §2.1(e) `ldr x12,[x25,#0x40]` 取 size、`ldp w9,w10,[x25,#0x50]` 取 flags/xi）逐槽对齐。

#### 2.1.3 `+0x50` / `+0x54` 的字段名与宽度（为什么是 4 B 间隔）

表体定义：`include/swift/ABI/ValueWitnessTable.h:132-142`（本轮下载，存 `/tmp/txtr/r386b_ValueWitnessTable.h`）：

```cpp
template <typename Runtime> struct TargetValueWitnessTable {
#define WANT_ONLY_REQUIRED_VALUE_WITNESSES
#define VALUE_WITNESS(LOWER_ID, UPPER_ID) \
  typename TargetValueWitnessTypes<Runtime>::LOWER_ID LOWER_ID;
#define FUNCTION_VALUE_WITNESS(LOWER_ID, UPPER_ID, RET, PARAMS) \
  typename TargetValueWitnessTypes<Runtime>::LOWER_ID LOWER_ID;
#include "swift/ABI/ValueWitness.def"
```

字段名 = def 的 **lowerId**（小写），所以 `+0x40 size` / `+0x48 stride` / `+0x50 flags` / `+0x54 extraInhabitantCount`（`WANT_ONLY_REQUIRED_VALUE_WITNESSES` 只展开 :97-251 的 12 项，枚举 3 项不进基础 VWT）。

宽度差异的源码根据（`ValueWitnessTable.h:122-125`）：

```cpp
typedef typename Runtime::StoredSize size;        // 8 B
typedef typename Runtime::StoredSize stride;      // 8 B
typedef TargetValueWitnessFlags<typename Runtime::StoredSize> flags;
typedef uint32_t extraInhabitantCount;            // 4 B
```

而 `TargetValueWitnessFlags` 的唯一存储成员是 32 位（`include/swift/ABI/MetadataValues.h:161-186`，本轮下载存 `/tmp/txtr/r386b_MetadataValues.h`）：

```
:167  enum : uint32_t {
:168    AlignmentMask = 0x000000FF,
:170    IsNonPOD = 0x00010000,   :171 IsNonInline = 0x00020000,
:173    HasSpareBits = 0x00080000, :174 IsNonBitwiseTakable = 0x00100000,
:175    HasEnumWitnesses = 0x00200000, :176 Incomplete = 0x00400000,
:177    IsNonCopyable = 0x00800000, :178 IsNonBitwiseBorrowable = 0x01000000,
:179    IsAddressableForDependencies = 0x02000000,
:183  static constexpr const uint32_t MaxNumExtraInhabitants = 0x7FFFFFFF;
:186  uint32_t Data;
```

⇒ `flags`（4 B @0x50）+ `extraInhabitantCount`（4 B @0x54）是**两个独立 32 位字段**，基础 VWT 总长 = 0x40 + 0x18 = **0x58 B**（与 372 轮「不完整元数据模板 0x58B」完全吻合）。补证40 §四-2「枚举本体未见」在此闭合；镜像侧 `flags & 0xFF` = AlignmentMask、`0x00200000` = HasEnumWitnesses、`0x00400000` = Incomplete、`xi == 0x7ffffffe` ≤ `MaxNumExtraInhabitants`（0x7FFFFFFF）全部有源码位名。

#### 2.1.4 `addGenericArgument` 的等价物与先后顺序（补证40 §四-4 转闭合）

Swift 6.2.1 里 visitor 方法名是 `addGenericRequirement`（旧名 `addGenericArgument` 已不在源码，`rg addGenericArgument /tmp/irgen_dl` 0 命中）。三段调用链：

**(a) struct 元数据整体排布** — `/tmp/irgen_dl/StructMetadataVisitor.h:46-76`：

```
:50  asImpl().addLayoutStringPointer();
:53  super::layout();                       // Flags + ValueWitnessTable
:56  asImpl().addNominalTypeDescriptor();   // → md+0x00..0x10
:59  asImpl().noteStartOfTypeSpecificMembers();
:61  // Generic arguments.
:62  // This must always be the first piece of trailing data.
:63  asImpl().addGenericFields(Target);
:65  // Struct field offsets.
:66  asImpl().noteStartOfFieldOffsets();
:67  for (VarDecl *prop : Target->getStoredProperties())
:68    if (isExportableField(prop)) asImpl().addFieldOffset(prop);
:72  asImpl().noteEndOfFieldOffsets();
:74  if (asImpl().hasTrailingFlags()) asImpl().addTrailingFlags();
```

即：**先泛型参数数组，再字段偏移数组**；扫描器每遇到一个 requirement 就 `addPointer()`（`StructMetadataVisitor.h:108`：`void addGenericRequirement(GenericRequirement requirement) { addPointer(); }`），每个字段偏移 `addInt32()`（:107）⇒ 槽距 4 B 是字段偏移向量自己的属性，泛型区是 8 B/字。

**(b) 泛型区的内容与顺序** — `/tmp/irgen_dl/NominalMetadataVisitor.h:46-60` + `/tmp/irgen_dl/GenProto.cpp:278-318`：

```
NominalMetadataVisitor.h:54   GenericTypeRequirements requirements(super::IGM, typeDecl);
NominalMetadataVisitor.h:55   for (auto reqt : requirements.getRequirements())
NominalMetadataVisitor.h:56     asImpl().addGenericRequirement(reqt, args...);
```

`GenericTypeRequirements` 的构造函数（`GenProto.cpp:4025-4053`）把 `PolymorphicConvention::enumerateUnfulfilledRequirements`（:4047-4050）吐出的要求逐条 push 进 `Requirements`，而该枚举的最终实现是
`GenProto.cpp:279-318`：

```
:283  for (auto type : signature->getShapeClasses())       callback(forShape(type));      // ① pack 形状
:287  signature->forEachParam([&](GenericTypeParamType *gp, bool canonical) {
:288      if (gp->isValue() && canonical) { callback(forValue(gp)); return; }
:293      if (canonical) callback(forMetadata(CanType(gp)));                               // ② 每个泛型参数的 type metadata
:295  });
:298  for (auto &reqt : signature.getRequirements()) {
:301      case RequirementKind::SameShape: case RequirementKind::Superclass:
:303      case RequirementKind::SameType:  case RequirementKind::Layout:  continue;       // ③ 不占槽
:307      case RequirementKind::Conformance: {
:310        if (Lowering::TypeConverter::protocolRequiresWitnessTable(protocol))
:311          callback(GenericRequirement::forWitnessTable(type, protocol));               // ④ 一致性见证表
```

⇒ 泛型区 = **[① 形状(pack) 0 条] + [② P 个类型元数据指针] + [④ R 个见证表指针]**，顺序固定为「先类型元数据、后见证表」。

**(c) 该区起址与字数** — `include/swift/ABI/Metadata.h`（存 `/tmp/txtr/r386b_ABI_Metadata.h`）：

```
:1366  // The first trailing field of struct metadata is always the generic
:1367  // argument array.
:1418  static constexpr int32_t getGenericArgumentOffset() {
:1419    return sizeof(TargetStructMetadata<Runtime>) / sizeof(StoredPointer);   // = 0x10/8 = 2 字
:1420  }
```

runtime 侧 `/tmp/rt_dl/Metadata.cpp:200-217`（`installGenericArguments`，由 `swift_allocateGenericValueMetadata` :672-706 在 :703 调用）：

```
:203  const auto &genericContext = *description->getGenericContext();
:204  const auto &header = genericContext.getGenericContextHeader();
:206  auto dst = (reinterpret_cast<const void **>(metadata) +
:207                    description->getGenericArgumentOffset());
:212  MetadataCacheKey::installGenericArguments(header.NumKeyArguments, ...);
```

⇒ 运行期就是把 **`header.NumKeyArguments` 个字**拷到 `md + 0x10`。
所以结构体元数据的字数账是：`2（头） + NumKeyArguments（泛型区） + ceil(4×NumFields/8) 等`，字段偏移向量起点 = `md + 0x10 + 8×NumKeyArguments`。

**(d) `NumKeyArguments` 的生成** — `/tmp/irgen_dl/GenMeta.cpp:7243-7289`（`addGenericParameters`）与 `:7305-7328`（`addGenericRequirement`）：

```
:7284  if (descriptor.hasKeyArgument()) ++metadata.NumGenericKeyArguments;      // 每个 key 的 GenericParamDescriptor
:7312  // Only key arguments (ie, conformance requirements) count toward NumGenericPackArguments.
:7322  if (flags.hasKeyArgument()) ++metadata.NumGenericKeyArguments;           // 每个 key 的 GenericRequirementFlags
```

`hasKeyArgument` 位 = `GenericRequirementFlags::Value & 0x80`（`MetadataValues.h:2343-2345`），kind = `Value & 0x1F`（:2356-2358）。**同类型要求（kind 1）的 key 位在镜像里就是 0**，见 2.2 的 `Units` 实证。

⇒ 补证40 的拟合式 `FOV_byte = md + 0x10 + 8×NumParams + 8×R0` 现在可以升级为**源码闭式**：
`FOV_byte = md + 0x10 + 8 × header.NumKeyArguments`（`NumKeyArguments = P + R0`，镜像 13/13 成立，见 2.2）。

---

### 2.2 条目 2：R0 只计 kind 0 的源码依据（闭合）

结论：**不是 `GenericRequirementFlags` 的 layout 分支，而是枚举器 `enumerateGenericSignatureRequirements` 直接 `continue` 掉 SameType**；`GenericTypeRequirements` 只是搬运 `PolymorphicConvention` 的输出，自身不做 kind 过滤。

(a) 跳过点，`/tmp/irgen_dl/GenProto.cpp:298-317`（`irgen::enumerateGenericSignatureRequirements`，函数签名在 `GenericRequirement.h:50-51`）：

```
:299      switch (reqt.getKind()) {
:300      // Ignore these; they don't introduce extra requirements.
:301      case RequirementKind::SameShape:
:302      case RequirementKind::Superclass:
:303      case RequirementKind::SameType:
:304      case RequirementKind::Layout:
:305        continue;
:307      case RequirementKind::Conformance: {
:310        if (Lowering::TypeConverter::protocolRequiresWitnessTable(protocol)) {
:311          callback(GenericRequirement::forWitnessTable(type, protocol));
:312        }
```

⇒ 同类型（`RequirementKind::SameType`，kind 1）、父类、同形状、layout 四种要求**一条都不产生 `GenericRequirement`**，因此 `Requirements` 里没有它们，`NominalMetadataVisitor.h:55-57` 的循环不会对它们调用 `addGenericRequirement`，`StructMetadataVisitor.h:108` 的 `addPointer()` 也就不会发生 ⇒ **不占槽**。

(b) 没有第二层过滤：`GenericTypeRequirements` 构造函数 `/tmp/irgen_dl/GenProto.cpp:4029-4053`：

```
:4027  : GenericTypeRequirements(IGM, typeDecl->getGenericSignatureOfContext()) {}
:4033  if (!ncGenerics || ncGenerics->areAllParamsConcrete()) return;
:4046  PolymorphicConvention convention(IGM, fnType);
:4047  convention.enumerateUnfulfilledRequirements([&](GenericRequirement reqt) {
:4049    Requirements.push_back(reqt);
:4050  });
```

`PolymorphicConvention::enumerateUnfulfilledRequirements`（`GenProto.cpp:325-330`）→ `enumerateRequirements`（:320-323）→ `enumerateGenericSignatureRequirements`（:279）。`getRequirements()` 只是返回该数组（`GenericRequirement.h:103-106`），**无 kind 判别**。

(c) 镜像侧直接证据（`r386b_fov2.py`，`/tmp/txtr/r386b_fov2_out.txt`）：13 个泛型 struct 全量，判据用 descriptor 里的 `GenericRequirementFlags` 原始字读：

```
Units  desc=0x1009e995c  np=2 nk=5 fov=7
   params: 80 80
   req @0x1009e998c raw=0x00000080 kind=0 key=1 pack=0 val=0
   req @0x1009e9998 raw=0x00000080 kind=0 key=1 pack=0 val=0
   req @0x1009e99a4 raw=0x00000080 kind=0 key=1 pack=0 val=0
   req @0x1009e99b0 raw=0x00000001 kind=1 key=0 pack=0 val=0     <-- SameType，key 位为 0
```

- `0x1009e995c` = `Units` 描述符（struct，IsGeneric）。`+0x24 NumParams=2`、`+0x26 NumRequirements=4`、`+0x28 NumKeyArguments=5`、`+0x18 FOVOff=7`。
- 三条 kind 0 的描述符 `raw=0x80`（key=1），一条 kind 1 的 `raw=0x01`（key=0）。`NumKeyArguments = 2(params) + 3(kind0) = 5` ✔，`FOVOff = 2 + 5 = 7` ✔。**编译器在描述符里就没给同类型要求盖 key 位**，与 (a) 的 `continue` 一致。

(d) 全量统计（同上脚本）：

```
FOVOff == 2 + NumKeyArguments : OK=13 BAD=0
NumKeyArguments == NumParams + #kind0 : 13/13
FOVOff == 2 + NumParams + #kind0     : 13/13
requirement kind histogram (generic struct): {0: 15, 1: 1}
```

| 描述符 | 名 | np | nr | nk | k0 | k1 | FOVOff |
|---|---|---|---|---|---|---|---|
| `0x1009ddda0` | ContentAttributeKey | 1 | 0 | 1 | 0 | 0 | 3 |
| `0x1009e0df8` | UncheckedSendable | 1 | 0 | 1 | 0 | 0 | 3 |
| `0x1009da8e8` | SavedMarksPage | 1 | 1 | 2 | 1 | 0 | 4 |
| `0x1009dac20` | DailyMonthStatsView | 1 | 1 | 2 | 1 | 0 | 4 |
| `0x1009db970` | ReaderBookmarkList | 1 | 1 | 2 | 1 | 0 | 4 |
| `0x1009dc8ac` | DataDescriptor | 1 | 1 | 2 | 1 | 0 | 4 |
| `0x1009e5080` | OrderedSetGenerator | 1 | 1 | 2 | 1 | 0 | 4 |
| `0x1009e7ecc` | DataDescriptor | 1 | 1 | 2 | 1 | 0 | 4 |
| `0x1009e8e94` | BatchedCollectionIndex | 1 | 1 | 2 | 1 | 0 | 4 |
| `0x1009e8f18` | BatchedCollection | 1 | 1 | 2 | 1 | 0 | 4 |
| `0x1009da884` | SavedMarksList | 2 | 2 | 4 | 2 | 0 | 6 |
| `0x1009db9e4` | ReaderCatalogList | 2 | 2 | 4 | 2 | 0 | 6 |
| `0x1009e995c` | Units | 2 | 4 | 5 | 3 | 1 | 7 |

（泛型 enum 仅 1 个：`Either` `0x1009df7d0` np=2 nr=0 nk=2，enum 无 FOV。）

(e) `protocolRequiresWitnessTable` 是唯一可能让「kind 0 也不占槽」的条件（`GenProto.cpp:310`）：本镜像 15 条 kind 0 全部 `key=1` 且 13/13 拟合成立 ⇒ **本二进制里不存在无见证表的一致性要求**，R0 = kind 0 条数在实测层面无例外。该函数本体（`SIL/TypeLowering`）未在 `/tmp/irgen_dl` 内，其判定细节列为未证实（见 §四）。


---

### 2.3 条目 3：2 条无 completer 引用记录（`0x100995f18`、`0x1009a3af0`）的字段型来源（强推断 + 部分未证实）

来源数据：`/tmp/txtr/r384b_map66_out.txt:250-252`（记录 → 引用点）与 `:388-389`；`r384b_table.md:36`（记录 #34）/ `:68`（记录 #66）。

```
r384b_map66_out.txt:250  == 0x100995f18  size=0x10 stride=0x10 flags=0x02210007 xi=0x7ffffffe
r384b_map66_out.txt:251     code 0x1004f4c6c (adrp:add:0x100995f18)  fn 0x1004f4c30
r384b_map66_out.txt:252     code 0x1004f65b8 (adrp:add:0x100995f18)  fn 0x1004f6580
r384b_map66_out.txt:388  == 0x1009a3af0  size=0x8 stride=0x8 flags=0x00210007 xi=0x7ffffffe
r384b_map66_out.txt:389     code 0x10090ed98 (adrp:add:0x1009a3af0)  fn 0x10090ed70
```

#### (a) `0x100995f18` 的第一个引用点：`0x1004f4c30` = struct 元数据补全函数（`swift_initStructMetadata`），记录是 **fieldTypes[3]**

```
1004f4c50: mov  w0, #0x13f              ; =319  → 取某个嵌套类型元数据（0x1004bdc00 是元数据访问器）
1004f4c54: bl   0x1004bdc00
1004f4c58: cmp  x1, #0x3f               ; 访问器返回 (x0=md, x1=state)：state>0x3f → 失败
1004f4c5c: b.hi 0x1004f4c9c             ; 失败支：w1 = 0x3f 返回
1004f4c60: ldur x8, [x0, #-0x8]         ; md[-8] = VWT
1004f4c64: add  x8, x8, #0x40           ; VWT+0x40 = size 槽 = 该字段类型的 TypeLayout（emitFromValueWitnessTablePointer）
1004f4c68: stp  x8, x21, [sp]           ; fieldTypes[0] = layout(field0)，fieldTypes[1] = x21（= 入参 x3）
1004f4c6c: adrp x8, 0x100995000
1004f4c70: add  x8, x8, #0xf18          ; x8 = 0x100995f18（本记录）
1004f4c74: stp  x20, x8, [sp, #0x10]    ; fieldTypes[2] = x20（= 入参 x4），fieldTypes[3] = 0x100995f18
1004f4c78: mov  x3, sp                  ; x3 = const TypeLayout* const *fieldTypes
1004f4c7c: add  x4, x19, #0x10          ; x4 = md+0x10 = 字段偏移向量（非泛型 FOVOff=2 字）
1004f4c80: mov  x0, x19                 ; x0 = metadata
1004f4c84: mov  w1, #0x100              ; w1 = 0x100（IsVWTMutable 标志位）
1004f4c88: mov  w2, #0x4                ; w2 = 4 个字段
1004f4c8c: bl   0x100976fb8             ; = _swift_initStructMetadata（r368_stubmap.json: 0x100976fb8→_swift_initStructMetadata, GOT 0x100b1db88）
1004f4c90/94: mov x0,#0; mov x1,#0      ; 成功：返回 (0, 0)
```

结论：`0x1004f4c30` 是一个 **4 字段 struct 的元数据补全函数**，`0x100995f18` 被写成 `fieldTypes[3]`，即 **第 4 个存储属性的 TypeLayout 常量**（源码级 `emitFixedTypeLayout` 的共享 24 B 记录，`GenValueWitness.cpp:1586`；非字段偏移、非 VWT）。字段 1、2 的布局由入参 x3/x4 传入（resilient/外部类型），字段 0 由元数据访问器 `0x1004bdc00` 走 `md[-8]+0x40`。⇒ **是「某 struct 的 fieldTypes 数组」引用**（下标 3），补证40 §四-5 的一半在此闭合。

#### (b) `0x100995f18` / `0x1009a3af0` 的第二个用途：enum 多载荷补全函数里作为 **2 元组元素布局**

`0x1004f6580`（`r386b_rec3.py`：宿主 = enum **`Role`**，desc `0x1009ddd50`，flags `0x10052`，mi=1、非泛型，补全函数取 desc+0x24）：

```
1004f6594: adrp x8,0x100b1c000; ldr x8,[x8,#0x538]   ; GOT 0x100b1c538 = bind _$sBi64_WV（r358_binds.json）
1004f659c: add  x8, x8, #0x40                        ; = Bi64_ 的 TypeLayout（8 B 整数）
1004f65a0: str  x8, [sp, #0x20]                      ; payload 元素 A
1004f65a4: mov  w0, #0x13f; bl 0x1004f6608           ; 元数据访问器 → x0=md, x1=state
1004f65b4: ldur x8,[x0,#-0x8]; add x1, x8, #0x40     ; payload 元素 B 的 TypeLayout（VWT+0x40）
1004f65b8: adrp x2,0x100995000; add x2,x2,#0xf18     ; x2 = 0x100995f18（本记录）
1004f65c4: mov x0, sp; bl 0x100976ef8                ; = _swift_getTupleTypeLayout2(dst, layoutA, layoutB)（r368_stubmap.json）
1004f65d0: str  x20, [sp, #0x28]                     ; 结果指针入槽
1004f65d4: add  x3, sp, #0x20                        ; fieldTypes = [Bi64_ 布局, 2 元组布局]
1004f65d8: mov x0,x19; mov w1,#0x100; mov w2,#0x2; bl 0x100976f7c   ; = _swift_initEnumMetadataMultiPayload
```

`0x10090ed70`（宿主 = enum **`ReadiumWebPubParserError`**，desc `0x1009e8ad4`，flags `0x10052`，mi=1）：

```
10090ed84: mov w0,#0x13f; bl 0x1009724e8            ; 元数据访问器
10090ed94: ldur x8,[x0,#-0x8]; add x1, x8, #0x40    ; payload 元素 B 布局
10090ed98: adrp x2,0x1009a3000; add x2, x2, #0xaf0  ; x2 = 0x1009a3af0（本记录）
10090eda4: mov x0,sp; bl 0x100976ef8                ; _swift_getTupleTypeLayout2
10090edb0: adrp x8,0x1009a3000; add x8, x8, #0xb08  ; 第二元素 = 0x1009a3b08（另一条 24 B 记录）
10090edb8: stp x20, x8, [sp, #0x20]
10090edc4: mov w1,#0x100; mov w2,#0x2; bl 0x100976f7c  ; _swift_initEnumMetadataMultiPayload
```

⇒ 两条记录都是 **多载荷 enum 补全函数里的「载荷元素 TypeLayout」**（作为 `swift_getTupleTypeLayout2` 的第 2 元素参与 2 元组布局），**不是** struct 字段偏移、也不是 VWT；`0x100995f18` 另外还被 (a) 的 struct 补全函数当 `fieldTypes[3]` 复用（同一条 24 B 记录被多处共享，符合 `emitFixedTypeLayout` 的 `PrivateFixedLayouts` 去重语义）。

形状与 Optional 一致（强推断）：`0x100995f18` size/stride 0x10、flags `0x02210007`（IsAddressableForDependencies 0x02000000 | HasEnumWitnesses 0x00200000 | IsNonPOD 0x00010000 | align 7）、xi `0x7ffffffe`；`0x1009a3af0` size/stride 8、flags `0x00210007`、xi `0x7ffffffe` —— 与补证40 §2.4 统计里那 106 条「字段类型为 Optional」同族；`0x02210007` 亦与任务书「flags 0x02210007 = Optional<String>」同值。**但**本轮未解出两条记录各自的字段/载荷类型串，故只标「与 Optional 同族」不标具体类型（见 §四）。

#### (c) 未定位项：`0x1004f4c30` 的宿主描述符

`r386b_rec3.py` 全量扫描 `__swift5_types`（481 描述符）的补全函数（非泛型 mi==1 取 `desc+0x24`（class 取 +0x34）；泛型取 `DefaultInstantiationPattern+4`），并把 rebase 槽（`r171_fixups.pkl`）与全镜像 rel32 也扫了一遍：

```
== 0x1004f4c30 : 0 hit(s)        # 描述符补全函数表 0 命中
== 0x1004f6580 : 1 hit(s) → Role (desc 0x1009ddd50)
== 0x10090ed70 : 1 hit(s) → ReadiumWebPubParserError (desc 0x1009e8ad4)
completion-fn 候选总数: 243（去重 236）
rebase slots -> []     rel32 refs -> []
```

即 `0x1004f4c30` 既不挂在 `__swift5_types` 任何描述符的补全函数槽上，也没有任何数据指针/相对指针指向它。

**补查：它是被两个 `b` 尾跳 thunk 共用的 helper**（`full.asm:1294343` / `:1295122`，逐字）：

```
1004f3fec: adrp x8, 0x100b1c000
1004f3ff0: ldr  x8, [x8, #0x528]        ; GOT 0x100b1c528 → 某个类型元数据指针
1004f3ff4: adrp x3, 0x100995000
1004f3ff8: add  x3, x3, #0xec8          ; x3 = 0x100995ec8（24B TypeLayout 常量）
1004f3ffc: add  x4, x8, #0x40           ; x4 = md[-8]+0x40 = 该类型的 TypeLayout
1004f4000: b    0x1004f4c30             ; → fieldTypes = [layout(@0x13f), 0x100995ec8, layout(GOT), 0x100995f18]

1004f4c1c: ldr  x8, [x8, #0x528]        ; 同一个 GOT 槽
1004f4c20: adrp x4, 0x100995000
1004f4c24: add  x4, x4, #0xf48          ; x4 = 0x100995f48
1004f4c28: add  x3, x8, #0x40
1004f4c2c: b    0x1004f4c30             ; → fieldTypes = [layout(@0x13f), layout(GOT), 0x100995f48, 0x100995f18]
```

⇒ `0x1004f4c30` 是两个 **4 字段结构体/特化实例**共用的「带两个 resilient 字段布局入参」的补全 helper：两者都把 `0x100995f18` 放在 `fieldTypes[3]`（第 4 个存储属性），只是 x3/x4 两个布局的次序对调。两个 thunk 自身也未出现在 `__swift5_types` 的补全函数槽里（`desc+0x24`/class `desc+0x34`/泛型 `pattern+4` 三路扫描 0 命中；14 个泛型 struct/enum 的 `pattern+4` 值分别为 0x100988ec4 / 0x1002f8e44 / 0x10031f890 / 0x10098d41c / 0x100400cb8 / 0x10045e100 / 0x100995fac / 0x10055339c / 0x1005bc070 / 0x10099f2bc / 0x1008afb48 / 0x100921900 / 0x10092209c / 0x10093a9f0）。其宿主结构体名仍列**未证实**（见 §四-1）。

---

### 2.4 条目 4：`_epubSnapshot` 的 `<ref>y<ref>SgG` 完整解名（闭合）

**结论：`_epubSnapshot : SwiftUI.State<Optional<EPUBCanvasSnapshot>>`**（即 `@State var _epubSnapshot: EPUBCanvasSnapshot?`，外层 bound-generic struct = `SwiftUI.State`，内层 `Sg` 宿主 = 本镜像 struct `EPUBCanvasSnapshot`）。

(a) 字段定位（`r384b_map66_out.txt:50-51`、`r386b_snap.py`）：

```
r384b_map66_out.txt:50  fn 0x1000aa800  slots=['0x1b0','0x1b8','0x1d0']  COMPLETER desc=0x1009d7d74 kind=17 name=EbookReaderView nf=70 fov=2 gen=False
r384b_map66_out.txt:51      idx=54 field=_epubSnapshot type=<ref>y<ref>SgG opt=0

r386b_snap.py:
desc 0x1009d7d74 EbookReaderView  FD=0x100aa3018
field #54 flags=0x2 name='_epubSnapshot' nameptr=0x100a93620 stream=0x1009eb2d2
raw: 02 95 0d 13 00 79 02 cf ce 12 00 53 67 47 00 00
```

`flags=0x2` = `FieldRecordFlags::IsVar`（r378 校准）⇒ 这是 `@State` 的存储包装属性（名字带 `_`）。

(b) 逐段解码（rel 基准 = rel32 字段自身地址，规则见任务书「379 起」）：

| 流偏移 | 字节 | 解释 |
|---|---|---|
| `0x1009eb2d2` | `02 95 0d 13 00` | SR2（间接→GOT）rel=`0x00130d95`，基准 `0x1009eb2d3` ⇒ 槽 `0x100b1c068`；`r358_binds.json`：`_$s7SwiftUI5StateVMn` = **`SwiftUI.State` 名义类型描述符** |
| `0x1009eb2d7` | `79` | **`y`** = bound-generic-args 起点（`r321_mangling.rst:773`：`bound-generic-args ::= 'y' (type* '_')* type* ...`） |
| `0x1009eb2d8` | `02 cf ce 12 00` | SR2 rel=`0x0012cecf`，基准 `0x1009eb2d9` ⇒ 槽 `0x100b181a8`；`r171_fixups.pkl`：`('rebase', 0x1009d82b8)` = **struct `EPUBCanvasSnapshot`**（`0x1009d82b8`，flags `0x51`、kind 0x11、NumFields=2、FOVOff=2） |
| `0x1009eb2dd` | `53 67` | **`Sg`** = `Optional` 后缀（`r321_mangling.rst:751`：`type ::= type 'Sg' // optional type, shortcut for: type 'ySqG'`）⇒ `Optional<EPUBCanvasSnapshot>` |
| `0x1009eb2df` | `47` | **`G`** = `bound-generic-type ::= type bound-generic-args 'G'` 收尾（`:750`/`:771`） |

⇒ 拼出 `State` + `<` + `Optional<EPUBCanvasSnapshot>` + `>` = **`SwiftUI.State<Optional<EPUBCanvasSnapshot>>`**。

(c) `Sg` 的宿主类型本体（同脚本）：

```
arg struct 0x1009d82b8 EPUBCanvasSnapshot flags=0x51 NumFields=2 FOVOff=2
  field 0 image  flags=0x0 stream=0x100a085e0 raw=53 6f 37 55 49 49 6d 61 67 65 43 00   → 'So7UIImageC' = UIKit.UIImage
  field 1 frame  flags=0x0 stream=0x1009ea626 raw=01 d9 cc fe ff ...                     → SR1 rel=-0x13327 → 0x1009d7300 = struct CGRect
```

字段名取自 FieldDescriptor 的 NUL 结尾 C 串（`0x100a93eb8` = `image`、`0x100a93ebe` = `frame`）⇒ `EPUBCanvasSnapshot = { image: UIImage, frame: CGRect }`（2 字段、FOVOff=2、非泛型、mi=0，大小 0x28 量级；本轮未取 VWT）。

(d) 对 384 轮统计的意义：`_epubSnapshot` 属于记录 `0x10097b018` 的「非 Optional 命中」8 条之一，原因是**判定只看最外层**；本字段的 `Sg` 在泛型实参内部（`State<…>` 的第二层），`State<T>` 自身不是枚举。⇒ 补证40 §2.4「92.5 % 经验相关、不能当判据」的告诫再次被证实：本条记录的类型确实**含 Optional**，但外层是 `State`。宽度按规则 `sizeof(State<T>) = sizeof(T) + 8`（T = `Optional<EPUBCanvasSnapshot>`）。

---

## 三、更正（对旧报告 / 旧脚本的修正）

1. **补证40 §四-1 转闭合**：`FUNCTION_MANGLING` 宏字面值 = `yyc`（`include/swift/Demangling/ManglingMacros.h:55-56`，`yy` = :48、`c` = :49），`VALUE_WITNESS_SYM(Ty)` = `$s` + `Ty` + `WV`（:79-80 + :42 + :24）⇒ `_$syycWV`。「强推断」撤销，改为逐字命中。
2. **补证40 §四-2 转闭合**：`enum class ValueWitness` 定义在 `include/swift/IRGen/ValueWitness.h:66-72`（前置声明只在 `IRGenModule.h:167`），index 8 = `Size` → `+0x40`；`flags` 名 `Flags` @`+0x50`、`extraInhabitantCount` @`+0x54`，二者皆 **4 B**（`ValueWitnessTable.h:124-125` + `MetadataValues.h:186` 的 `uint32_t Data`），基础 VWT 长 0x58 B。
3. **补证40 §四-3 转闭合**：R0 只计 kind 0 的源码根据 = `GenProto.cpp:298-317` 对 `RequirementKind::SameType`/`Superclass`/`SameShape`/`Layout` 直接 `continue`；**不是** `GenericRequirementFlags` 的 layout 分支，也**不是** `getRequirements()` 过滤（`GenericRequirement.h:103-106` 原样返回）。镜像侧：`Units`（`0x1009e995c`）的 kind 1 描述符 `0x1009e99b0 raw=0x00000001` **key 位=0**。
4. **补证40 的 FOV 拟合式升级为源码闭式**：`FOV_byte = md + 0x10 + 8 × header.NumKeyArguments`（`ABI/Metadata.h:1418-1420` 的 `getGenericArgumentOffset()=2 字` + `rt_dl/Metadata.cpp:200-217` 的 `installGenericArguments(..., header.NumKeyArguments, ...)`）。镜像 13/13：`FOVOff == 2 + NumKeyArguments`，且 `NumKeyArguments == NumParams + #kind0`。旧写法 `2 + NumParams + R0` 数值等价，但语义应表述为「key 参数 + key 要求」。
5. **补证40 §四-4 转闭合**：`addGenericArgument` 在 6.2.1 已改名 `addGenericRequirement`（`NominalMetadataVisitor.h:56`），顺序 = `[shape classes] + [P 个类型元数据] + [R 个见证表]`（`GenProto.cpp:283-317`），排在字段偏移向量**之前**（`StructMetadataVisitor.h:61-70`，注释 :62「This must always be the first piece of trailing data」）。
6. **`r384b_fov.py` 的判据写错变量**：该脚本末栏用 `pred = 2 + r['nr']`（`nr` = NumRequirements，含 kind 1）打印 OK/DIFF，与本报告结论口径不同；正确判据是 `2 + nk`（NumKeyArguments）。`r386b_fov2.py` 已改正并重跑（13/13 OK）。
7. **补证40 §四-5 部分闭合**：`0x100995f18` 至少是 **struct 补全函数 `0x1004f4c30` 的 `fieldTypes[3]`**（→ 某 4 字段 struct 的第 4 个存储属性布局）；两条记录同时都是 **enum `Role` / `ReadiumWebPubParserError` 多载荷补全函数里的元组元素布局**（`_swift_getTupleTypeLayout2` 第 2 参数）。「无 completer 引用」应更正为「**未被 r384b 的 completer 表收录**」——两条记录实际都在补全函数体内，只是 `0x1004f4c30` 没被认成 completer、另两个 completer 的引用被折叠成 adrp:add 且不在 fieldTypes 槽位上。
8. **更正 `r385b_ty.py` 的字段名读法**：`fields()` 里用 smol 串规则读 FieldRecord 名字（`l = DATA[np]; DATA[np+1:np+1+(l&0x0F)]`），会把首字符吃掉并少数一位（如 `EPUBCanvasSnapshot` 的 `image`/`frame` 被印成 `magefram`/`ramer`，`_epubSnapshot` 被印成 `epubSnapshot`）。**FieldDescriptor 的字段名是 NUL 结尾 C 串**（`0x100a93eb8` = `image\0frame\0…`、`0x100a93620` = `_epubSnapshot\0`）⇒ 应直接按 C 串读。本报告 §2.4 已按 C 串复核。
9. **`0x1009d7300` = struct `CGRect`**（flags `0x20011`、kind 0x11）——`EPUBCanvasSnapshot.frame` 的 SR1 直接引用目标；`r385b_ty.py` 对 SR1 显示 `?` 是因为它只查 GOT 表，SR1 是纯 rel32 直连本地描述符（按新规则 `0x01` 分支读即可）。

---

## 四、未证实 / 待验证

1. **`0x1004f4c30` 的宿主 struct**：描述符扫描 0 命中、rebase/rel32 全扫 0 命中；已定位它是 `0x1004f4000` / `0x1004f4c2c` 两个尾跳 thunk 的共用 helper（见 §2.3(c) 补查），两者 x3/x4 = {`0x100995ec8`, `layout(GOT 0x100b1c528)`} 与 {`layout(GOT 0x100b1c528)`, `0x100995f48`}。下一步：用 `r358_binds.json` 解 `0x100b1c528` 的绑定符号 + `r384b_fov/r375_fd` 解 `0x100994ec8`(=`0x100995ec8`)/`0x100995f48` 两条 24 B 记录，并读元数据访问器 `0x1004bdc00`（`w0=0x13f`）定位 `fieldTypes[0]` 类型，即可定名两个宿主 struct。
2. **`protocolRequiresWitnessTable(protocol)` 的判定细节**：函数体在 `SIL/TypeLowering`（未下载），因此「kind 0 恒占槽」只在**本镜像 15/15 实测**层面成立（全部 `key=1`），并非源码层面的普适结论。
3. **两条记录的具体类型**：`0x100995f18`（size 0x10 / flags 0x02210007 / xi 0x7ffffffe）与 `0x1009a3af0`（size 8 / flags 0x00210007 / xi 0x7ffffffe）只判到「与 `Optional<...>` 同族」。下一步：解 `0x1009ddd50`（`Role`）与 `0x1009e8ad4`（`ReadiumWebPubParserError`）的 FieldDescriptor 载荷类型串，以及 `0x1004f4c30` 宿主 struct 的第 4 字段类型串。
4. **条目 4 已在 §2.4 闭合**（`SwiftUI.State<Optional<EPUBCanvasSnapshot>>`）；遗留的只是 `EPUBCanvasSnapshot` 的 VWT（size/stride）未取，不影响本条目结论。
5. **`0x100976ef8`/`0x100976f7c`/`0x100976fb8` 的参数序**：按 `r368_stubmap.json` 的符号名 + 调用点寄存器用法推定（`_swift_getTupleTypeLayout2(dst,a,b)`、`_swift_initEnumMetadataMultiPayload(md,flags,n,types)`、`_swift_initStructMetadata(md,flags,n,types,offsets)`），未逐字核对 runtime 头文件函数原型。

---

## 五、脚本清单（前缀 `r386b_`）与产物

| 脚本 / 产物 | 作用 |
|---|---|
| `/tmp/txtr/r386b_fov2.py` | 按 Swift 6.2.1 源码口径复核泛型 struct FOV：读 13 个泛型描述符的 `NumParams/NumRequirements/NumKeyArguments` + `GenericParamDescriptor[]` + `GenericRequirementDescriptor[]`，统计 kind 直方图与 key 位，验证 `FOVOff == 2 + NumKeyArguments`、`NumKeyArguments == NumParams + #kind0`（13/13） |
| `/tmp/txtr/r386b_fov2_out.txt` | 上者输出（13 条泛型 struct 表 + `Units` 逐条 flags + 1 条泛型 enum `Either`） |
| `/tmp/txtr/r386b_fn.py` | 按 `r176_fstarts.json` 边界从 `full.asm` 抽函数全文或 `--ctx` 上下文（本轮用它读 `0x1004f4c30 / 0x1004f6580 / 0x10090ed70`） |
| `/tmp/txtr/r386b_rec3.py` | 扫描 `__swift5_types` 全量描述符，计算补全函数地址（非泛型 mi==1：struct/enum `desc+0x24`、class `desc+0x34`；泛型：`DefaultInstantiationPattern+4`），反查 `0x1004f4c30 / 0x1004f6580 / 0x10090ed70` 宿主（命中 `Role`、`ReadiumWebPubParserError`） |
| `/tmp/txtr/r386b_snap.py` | 条目 4：读 `EbookReaderView`（0x1009d7d74）FD 第 54 条 FieldRecord（flags/name C 串/类型流地址），逐字节解 `<SR2>y<SR2>SgG` 并递归解 `EPUBCanvasSnapshot` 两字段 |
| `/tmp/txtr/r386b_snap_out.txt` | 上者输出（`SwiftUI.State<Optional<EPUBCanvasSnapshot>>`，`EPUBCanvasSnapshot{image: UIImage, frame: CGRect}`） |
| `/tmp/txtr/r386b_ManglingMacros.h` | 下载 `include/swift/Demangling/ManglingMacros.h`（swift-6.2.1-RELEASE）→ `FUNCTION_MANGLING`、`VALUE_WITNESS_SYM` |
| `/tmp/txtr/r386b_ValueWitness.def` | 下载 `include/swift/ABI/ValueWitness.def` → 见证顺序与 `*_VALUE_WITNESS_RANGE` 哨兵 |
| `/tmp/txtr/r386b_IRGen_ValueWitness.h` | 下载 `include/swift/IRGen/ValueWitness.h` → `enum class ValueWitness` 本体 |
| `/tmp/txtr/r386b_ValueWitnessTable.h` | 下载 `include/swift/ABI/ValueWitnessTable.h` → `TargetValueWitnessTable` 字段序与宽度 |
| `/tmp/txtr/r386b_MetadataValues.h` | 下载 `include/swift/ABI/MetadataValues.h` → `TargetValueWitnessFlags`（0x00200000/0x00400000…）、`GenericRequirementKind`、`GenericRequirementFlags` |
| `/tmp/txtr/r386b_ABI_Metadata.h` | 下载 `include/swift/ABI/Metadata.h` → `TargetStructMetadata` trailing / `getGenericArgumentOffset()` |
| `/tmp/txtr/r386b_Runtime_Metadata.h`、`r386b_ls_runtime.json`、`r386b_IRGen_Linking.h` | 下载的配套头（`VALUE_WITNESS_SYM` 使用点、`include/swift/Runtime` 目录清单、`swift/IRGen/ValueWitness.h` 的 include 链） |

- 复用（未改）：`r176_fstarts.json`、`r368_stubmap.json`、`r358_binds.json`、`r171_fixups.pkl`、`r384b_map66_out.txt`、`r384b_table.md`、`r384b_stats.txt`、`r183_secs.json`；源码 `/tmp/irgen_dl`（未改）、`/tmp/rt_dl`（未改）。
- 本轮未改 `进度.md`，未触碰 `/tmp/vr-tools`。
- 结稿：第 386 轮 B 支（补证41）。条目 1、2 闭合；条目 3 强推断 + 一条未证实；条目 4 未完成（遗留补证42）。
