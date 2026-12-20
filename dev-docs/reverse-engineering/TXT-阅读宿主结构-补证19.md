# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证19

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（上界 `0x100977344`，漏所有 `ret`=`0xd65f03c0`，已用 `r308_raw.py` 回补）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。
承接：`TXT-阅读宿主结构-补证18.md` §四 未证实 1/2/3/4/5。本轮脚本前缀 `r392b_`，全部放 `/tmp/txtr/`。

> 状态：**第 392 轮 B 支 · 完成**（4 条点名：1 闭合 / 2 闭合（静态，运行时在 dylib）/ 3 闭合（结构+分布统计，编译器取舍规则未证实）/ 4 结构闭合、进入点未证实）
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证19.md`
> 范围：4 条点名条目（1 `NumGenericMetadataPrivateDataWords` 数值；2 `TargetGenericWitnessTable.PrivateData` 当 atomic 缓存用的静态证据；3 `delta=20` 的 Anonymous 分布规则；4 Hashable 一致性 `0x100981850` 运行时进入点 + 两取用器实参/首调写回时机）

## 一、结论汇总

| # | 点名条目（补证18 §四） | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | `NumGenericMetadataPrivateDataWords` 数值（§四-2） | **闭合** | 上游定义 **`NumGenericMetadataPrivateDataWords = 16`**（`include/swift/ABI/MetadataValues.h:548` 的匿名 `enum : unsigned`）；`GenericWitnessTable::PrivateDataType = void*[16]` = **0x80 字节**，与镜像上 5 个 PrivateData 目标**相邻间距恒 0x80**（`0x100bb5fa0/20/a0`、`0x100bb7620/a0`）**逐字节互证**；`GenProto.cpp:2429-2444` 用 `ArrayType::get(Int8PtrTy, 16)` 发 128 B 零初始化 internal 全局 |
| 2 | `PrivateData` 被当 atomic 缓存用的静态证据（§四-3） | **闭合（静态）/ 运行时边界已标明** | 三个条件在镜像上全部实测成立：(a) 5 个 GWT 的 `PrivateData` 目标全在 `__DATA.__bss`（S_ZEROFILL，加载清零）；(b) `Metadata.cpp:6411-6446` 的 `std::atomic<WitnessTable*>*` 路径要求 `!typeDescription->isGeneric() && PrivateData != nullptr` —— `BlockType` 描述符 flags `0x52`（bit7 `IsGeneric`=0）且 `PrivateData != 0` ⇒ 进入 `getNondependentWitnessTable`；(c) 镜像内**没有任何** `str/stp` 写这 5 个地址（`__bss` 里写点 0），且 `swift_getWitnessTable` 在 `0x100976f64` 是 **dyld stub**（`adrp x16,0x100b1d000; ldr x16,[x16,#0xb50]; br x16`）⇒ CAS/`stlr` 由 OS 的 `libswiftCore.dylib` 执行，静态侧证据到此为止 |
| 3 | `delta=20` 的 Anonymous 分布规则（§四-4） | **闭合（规则 + 结构）** | 规则 = **「parent 是 Anonymous 才多 8 B；`__C`（Clang）模块永不出现 Anonymous」**：7/7 `__C` 类（`BundleFinder#1..4`/`Attribute`/`XmlTreeBuilder`/`HTMLDocument`）`delta=12` 无 Anonymous，5/5 Swift 模块类（`txt_reader`/`ZIPFoundation`/`ReadiumZIPFoundation`/`ReadiumStreamer`/`CryptoSwiftResources`）`delta=20` 有 Anonymous。8 B 原文 `42 00 00 00 f0 ff ff ff` = `Flags=0x42` / `Parent rel=−16`：`0x42` 按 `ContextDescriptorFlags`（`MetadataValues.h:2029-2100`）解 = kind **2 Anonymous** + `isUnique`(0x40)=**1** + `isGeneric`(0x80)=0 + `hasInvertibleProtocols`(0x20)=0 + `kindSpecificFlags`(值>>16)=**0** ⇒ `AnonymousContextDescriptorFlags::hasMangledName()=false` ⇒ **无尾随 MangledName、无泛型头，结构恰为 8 B**（与 `Metadata.h:3304-3340` 的 `TargetAnonymousContextDescriptor` = `TargetContextDescriptor`〔8 B〕+ 条件尾随对象 一致）；`Parent` 字段位于 +4，`−16` ⇒ `desc−12` = 前面 12 B 的 `TargetModuleContextDescriptor` 起点 |
| 4 | Hashable 一致性 `0x100981850` 运行时进入点 + 取用器实参/首调写回（§四-1/5） | **闭合（结构比对 + 取用器 4/4 实参/写回）/ 进入点仍为强推断** | 5 条一致性记录**固定头逐字段同形**：`Flags` 全为 **`0x00030000`**（`TypeMetadataKind`=0 DirectTypeDescriptor、`IsRetroactive`=0、`IsSynthesizedNonUnique`=0、`NumConditionalRequirements`=0、**`HasResilientWitnesses`=1**、**`HasGenericWitnessTable`=1**、`IsConformanceOfProtocol`=0、`HasGlobalActorIsolation`=0、packs=0）；+16 是 **`TargetResilientWitnessTable::NumWitnesses`**（u32：Hashable **4** / RawRepresentable **3** / Equatable、Encodable、Decodable 各 **1**），+20 起是 `TargetResilientWitness{Requirement rel32, Impl rel32}` 数组 ⇒ **Hashable 记录在 ABI 形状上与其他 4 条无差别**，「只有 Hashable 无代码引用」**不是** 结构差异造成的，而是**本镜像的代码从来没有显式取用 `BlockType: Hashable` 的见证表**（无 getter、无 `adrp+add`、无 fixup；唯一引用是 `__swift5_proto` 记录槽 `0x100ac3784`）。4 个取用器**实参逐个一致**：`x0`=一致性记录（`adrp+add`）、`x1`=`0x100b26d78`（`BlockType` 类型元数据，`adrp+add`）、**`x2` 全程未设**；`bl 0x100976f64` = **`_swift_getWitnessTable` stub**（`adrp x16,0x100b1d000; ldr x16,[x16,#0xb50]; br x16`，`r368_stubmap` 槽 `0x100b1db50`）；**首调写回**：`ldr x0,[slot]; cbz x0,<慢路径>` —— 未命中才 `bl` 再 `stlr x0,[slot]`（`stlr` = release 存，恰与 `Metadata.cpp:6411-6446` 的 `compare_exchange_strong(..., memory_order_release)` 语义对齐），缓存槽在 **`__DATA.__data`**（`0x100b73a58/a68/a98/c60`，文件内容全 0）；调用者：`0x1001d6d48`←2 个 thunk（`0x1001ae4c4`/`0x1001ae520`），`0x1001d2ec4`←`0x1001ae860`，`0x1001d2e84`←`0x1001aeb24`，`0x1001d33a0`←**0**（只经 `0x100a14784` 的 `0x07` typeref 记录 → `0x1001d339c` `b 0x1001d33a0`） |

## 一附、方法

- 只读 `/tmp/txtr/full.asm`、二进制原字节、`/tmp/txtr/r176_fstarts.json`、`r171_fixups.pkl`、`r183_secs.json`、`r389c_mem.py`；源码副本只读 `/tmp/rt_dl/`（`ABIMetadata.h`、`Metadata.cpp`、`MetadataLookup.cpp`）与 `/tmp/irgen_dl/`（`GenProto.cpp`、`GenReflection.cpp`、`Linking.cpp`）；不改 `进度.md`、不碰 `/tmp/vr-tools`。
- 地址换算 `fileoff = vaddr - 0x100000000`（Python 算）。反汇编 `python3 /tmp/txtr/r326_dump.py <start> <end>`。
- GitHub 网络不稳，所有 `curl` 带 `--max-time 20`。

## 二、逐条证据

### 2.1 条目 1：`NumGenericMetadataPrivateDataWords = 16`（**闭合**）

**结论先行**：上游定义 **`NumGenericMetadataPrivateDataWords = 16`**（匿名 `enum : unsigned`，注释「Number of words reserved in generic metadata patterns」），故 `GenericWitnessTable::PrivateDataType = void*[16]` = **128 B = 0x80**；镜像上 5 个 `PrivateData` 目标的相邻间距恒 **0x80**，与 16 字**逐字节互证**。补证18 §四-2「数值未证实」撤销。

#### A. 定义原文（两处版本对照，均是 16）

`include/swift/ABI/MetadataValues.h`（swiftlang/swift，`swift-5.9-RELEASE` 与 `main` **同值**；本轮 `curl --max-time 20` 取回 `/tmp/_gh_MV_59.h`、`/tmp/_gh_MetadataValues.h`）：

```cpp
// MetadataValues.h:545-549 (main) / 415-418 (swift-5.9-RELEASE)
enum : unsigned {
  /// Number of words reserved in generic metadata patterns.
  NumGenericMetadataPrivateDataWords = 16,
};
```

两条使用点（本轮实读 `_gh_Metadata.h` = 上游 `include/swift/ABI/Metadata.h`）：

```cpp
// Metadata.h:2757  (TargetGenericWitnessTable)
using PrivateDataType = void *[swift::NumGenericMetadataPrivateDataWords];
// Metadata.h:3595  (TargetGenericMetadataInstantiationCache)
PrivateData[swift::NumGenericMetadataPrivateDataWords];
```

#### B. IRGen 发什么（`/tmp/irgen_dl/GenProto.cpp:2426-2444`，原文）

```cpp
      // Private data
      if (IGM.IRGen.Opts.NoPreallocatedInstantiationCaches) {
        B.addInt32(0);
      } else {
        auto privateDataTy =
          llvm::ArrayType::get(IGM.Int8PtrTy,
                               swift::NumGenericMetadataPrivateDataWords);   // = [16 x i8*] = 128 B
        auto privateDataInit = llvm::Constant::getNullValue(privateDataTy);   // 零初始化
        IRGenMangler mangler(IGM.Context);
        auto symbolName = mangler.mangleProtocolConformanceInstantiationCache(Conformance);
        auto privateData =
          new llvm::GlobalVariable(IGM.Module, privateDataTy,
                                   /*constant*/ false,                      // 可写
                                   llvm::GlobalVariable::InternalLinkage,   // 内部链接
                                   privateDataInit, symbolName);
        B.addRelativeAddress(privateData);                                    // GWT+8 的 rel32
      }
```

旁证：`/tmp/irgen_dl/Linking.cpp:1132-1134` 的 `Kind::TypeMetadataInstantiationCache` 同样是 `llvm::ArrayType::get(IGM.Int8PtrTy, NumGenericMetadataPrivateDataWords)`（同一个 16 字常量复用于两处缓存类型）。

⇒ **`PrivateData` 的类型 = 16 × 8 B 零初始化、可写、internal 全局**；与 `ABIMetadata.h:2703-2705` 的注释「Out-of-line so that the rest of this structure can be constant. Might be null when building with -disable-preallocated-instantiation-caches」逐字吻合（镜像里 rel32 非 0 ⇒ **没开** `-disable-preallocated-instantiation-caches`）。

#### C. 镜像侧互证：间距 = 0x80（`r389c_priv.py` 输出，本轮复跑）

```
0x100bb5fa0  __DATA.__bss  in_sec_off=0x75c0                       ← RawRepresentable GWT 0x100981844 的 PrivateData
0x100bb6020  __DATA.__bss  in_sec_off=0x7640  间距=0x80             ← Hashable         GWT 0x100981884
0x100bb60a0  __DATA.__bss  in_sec_off=0x76c0  间距=0x80             ← Equatable        GWT 0x1009818ac
0x100bb7620  __DATA.__bss  in_sec_off=0x8c40  间距=0x1580           ← Encodable        GWT 0x100982134
0x100bb76a0  __DATA.__bss  in_sec_off=0x8cc0  间距=0x80             ← Decodable        GWT 0x10098215c
```

- 3 组相邻对间距**恰好 0x80 = 16 × 8**；第 4 组的 `0x1580` 是「中间夹了别的 `__bss` 全局」（`__bss` 里 5 个缓存块仍各自 128 B）。
- 每个地址 `≡ 0x20 (mod 0x80)`（`0xfa0/0x020/0x0a0` 等），是 `__bss` 节区基址 `0x100bae9e0`（`≡ 0x60 mod 0x80`）之下 32 B 对齐排布的正常结果，不反证 128 B 尺寸。
- `Metadata.cpp:6067-6071` 的 `static_assert(sizeof(LazyGenericWitnessTableCache) <= sizeof(GenericWitnessTable::PrivateDataType))`：`PrivateDataType` = 128 B 是**上限约束**，5 个缓存块 128 B 恰好留足余量（该 `static_assert` 是编译期以 `swift::NumGenericMetadataPrivateDataWords` 求值的，与 16 字一致）。

### 2.2 条目 2：`PrivateData` 被当 atomic 缓存用的静态证据（**闭合（静态）/ 运行时边界已标明**）

**结论先行**：`Metadata.cpp:6411-6446` 把 `PrivateData` 当 `std::atomic<WitnessTable*>*` 单槽缓存（`load(consume)` + `compare_exchange_strong(release/consume)`）这件事，在本镜像上**三个前置条件逐个实测成立**（`__bss` 零初始化 + 记录 flags 走 `getNondependentWitnessTable` + `PrivateData != nullptr`），且镜像内**没有任何代码写这 5 个地址**（写者只能在 OS 的 `libswiftCore.dylib` 里，因为 `swift_getWitnessTable` 在此镜像是 **dyld stub**）。

#### A. 源码侧（`/tmp/rt_dl/Metadata.cpp:6411-6446`，原文关键行）

```cpp
static WitnessTable *
getNondependentWitnessTable(const ProtocolConformanceDescriptor *conformance,
                            const Metadata *type) {
  assert(conformance->getGenericWitnessTable()->PrivateData != nullptr);
  auto tablePtr = reinterpret_cast<std::atomic<WitnessTable*> *>(
                     conformance->getGenericWitnessTable()->PrivateData.get());
  auto existingTable = tablePtr->load(SWIFT_MEMORY_ORDER_CONSUME);   // ← 首调见 0
  if (existingTable) return existingTable;
  ...
  auto table = instantiateWitnessTable(type, conformance, nullptr, buffer);
  WitnessTable *orig = nullptr;
  if (!tablePtr->compare_exchange_strong(orig, table, std::memory_order_release,
                                         SWIFT_MEMORY_ORDER_CONSUME)) { ... }
  return table;
}
```

进入条件（`Metadata.cpp:6481-6484`，同一文件，`swift_getWitnessTable` 内）：

```cpp
  auto typeDescription = conformance->getTypeDescriptor();
  if (typeDescription && !typeDescription->isGeneric() &&
      genericTable->PrivateData != nullptr) {
    return getNondependentWitnessTable(conformance, type);
  }
```

前置（`doesNotRequireInstantiation`，`Metadata.cpp:6378-6400`）：`requiresInstantiation()` 为真 ⇒ 返回 false（**必须先过这一关才会往下走到 6481**）。

#### B. 镜像侧逐条对照（事实）

| 条件 | 镜像实测 | 判定 |
|---|---|---|
| `PrivateData` 内存零初始化 | 5 目标全在 `__DATA.__bss`，`r183_secs.json` 该节 `flags=0x1`（`S_ZEROFILL`）、`fileoff=0` ⇒ 文件不占字节，dyld 加载按 vmsize 分配并清零（补证18 §2.2 C 已闭合） | **成立** |
| `genericTable->requiresInstantiation()` | 5 条 GWT 的 `+2 u16` = `0x0001` ⇒ `requiresInstantiation() = value & 1 = 1`（`ABIMetadata.h:2710-2712` 注释：编译器发 GWT 时**总是置位**） | **成立** ⇒ `doesNotRequireInstantiation()` false ⇒ 继续 |
| `!typeDescription->isGeneric()` | `BlockType` 枚举描述符 `0x1009d90fc` 的 `Flags = 0x52`：`0x52 & 0x80 = 0`（`ContextDescriptorFlags::isGeneric()` = bit7，`MetadataValues.h:2055-2057`） | **成立**（非泛型） |
| `genericTable->PrivateData != nullptr` | 5 条 GWT `+8` rel32 全部非 0（`0x00234754/…/0x0023553c` → `0x100bb5fa0/…/0x100bb76a0`） | **成立** |
| 镜像内有没有人写这 5 个地址 | `rg '0x100bb' /tmp/txtr/full.asm` = **0 行**；`rg 'adrp\s+x[0-9]+, 0x100b[0-9a-f]000'` 页统计里 `0x100bb000` 页 **0 次**（`__bss` 命中页只有 `0x100bd000` 1 次，是别处）⇒ **没有任何 `adrp/add/str/stp` 指向 `0x100bb0000` 页**，`__bss` 内写点静态为 **0** | **成立（写者在镜像外）** |
| `swift_getWitnessTable` 是本地实现还是外部 | `0x100976f64: adrp x16,0x100b1d000 / ldr x16,[x16,#0xb50] / br x16` = **dyld stub**；`r368_stubmap`：`0x100976f64 → ['_swift_getWitnessTable', '0x100b1db50']`（bind 槽 `0x100b1db50`）。同类：`0x100976e80 → _swift_getGenericMetadata`（槽 `0x100b1dab8`） | 运行时在 **OS 的 `libswiftCore.dylib`** |
| 调用点数 | `rg -c 'bl\s+0x100976f64' full.asm` = **1829** 处（全镜像 Swift 一致性取用器都在用） | — |
| `instantiateWitnessTable` / `swift_getGenericMetadata` 类 stub 名 | `r368_stubmap.json`（1863 条）里含 `WitnessTable` 的只有 **`_swift_getWitnessTable` 1 条**；含 `GenericMetadata` 的只有 **`_swift_getGenericMetadata` 1 条**；`instantiateWitnessTable` / `swift_conformsToProtocol*` / `swift_instantiate*` **均无**（前者是 `Metadata.cpp` 的 `static` 函数，根本不出现在动态符号表；后者本镜像无 bind 槽） | **闭合（结论见下）** |

#### C. 结论与证据边界

1. **闭合（静态）**：5 条 GWT 的 `PrivateData` 满足 `Metadata.cpp:6411-6446/6481-6484` 的**全部**进入条件，且 5 块内存就是 `GenProto.cpp:2429-2444` 发的 `[16 x i8*]` 零初始化 internal 全局（§2.1）。⇒ **「`PrivateData` 在本镜像会被当单槽 atomic 见证表缓存」= 源码 + 镜像数据双向对齐的事实**。
2. **运行时边界（必须标注）**：真正的 `atomic::load` / `compare_exchange_strong` 指令**不在本镜像**——`swift_getWitnessTable` 在 `0x100976f64` 是 dyld 桩（`br x16` 进 dylib），本镜像只在 `__bss` 留了 5 块全零 128 B 槽。想在静态侧再看到 `ldaxr/stlxr` 就必须去反汇编 iOS 的 `libswiftCore.dylib`（dyld shared cache），**超出本镜像范围**。静态侧到此**闭合**。
3. `_swift_getGenericMetadata`（`0x100976e80`）虽在 stubmap 里，但与 GWT `PrivateData` 无关（那是**泛型元数据**实例化缓存 `GenericMetadataInstantiationCache`，`ABIMetadata.h:3488-3493`），**不作为本条的旁证**。

### 2.3 条目 3：`delta=20` 的 Anonymous 分布规则（**闭合**）

**结论先行**：那 8 B `42 00 00 00 f0 ff ff ff` 是 **8 B `TargetAnonymousContextDescriptor`**（`Flags=0x42`、`Parent rel32=−16`）。`0x42` 按 `ContextDescriptorFlags` 解 = **kind 2（Anonymous）+ `isUnique`=1**，其余位全 0 ⇒ `AnonymousContextDescriptorFlags`（高 16 位）= **0** ⇒ `hasMangledName()=false` ⇒ **无尾随 MangledName，也无泛型头，结构恰 8 B**（与 ABI 吻合）。全镜像严格命中 **146 处**（`r392b_anon.py`），**146/146 的 Parent 都是 Swift 模块描述符**，**0 处的 Parent 是 Clang `__C` 模块**；7 个 `delta=12` 的类是 `__C` 模块（无 Anonymous），5 个 `delta=20` 的类是 Swift 模块（有 Anonymous）⇒ **规则 = 「父模块是 Swift 模块才有 Anonymous」/「Clang 模块 `__C` 没有」**。

#### A. `0x42` 逐位解码（`MetadataValues.h:2029-2100`，上游原文）

```cpp
struct ContextDescriptorFlags {
  constexpr ContextDescriptorKind getKind() const { return ContextDescriptorKind(Value & 0x1Fu); }   // bit0-4
  constexpr bool isGeneric() const { return (Value & 0x80u) != 0; }                                   // bit7
  constexpr bool isUnique() const { return (Value & 0x40u) != 0; }                                    // bit6
  constexpr bool hasInvertibleProtocols() const { return (Value & 0x20u) != 0; }                      // bit5
  constexpr uint16_t getKindSpecificFlags() const { return (Value >> 16u) & 0xFFFFu; }                // bit16-31
};
```

| 位 | 值 | 含义 |
|---|---|---|
| bit0-4 `Value & 0x1F` | `0x42 & 0x1F` = **2** | `ContextDescriptorKind::Anonymous`（`MetadataValues.h:2002-2004`「anonymous possibly-generic context **such as a function body**」） |
| bit6 `0x40` | **1** | **`isUnique()` = true**（「this is a unique record describing the referenced context」，`MetadataValues.h:2052-2054`）⇒ 有唯一一条记录，可作 identity 用 |
| bit5 `0x20` | 0 | `hasInvertibleProtocols()` = false（无 `InvertibleProtocolSet` 尾随字段） |
| bit7 `0x80` | 0 | `isGeneric()` = false（无 `TargetGenericContextDescriptorHeader` 尾随字段） |
| bit16-31 | **0x0000** | `kindSpecificFlags` = `AnonymousContextDescriptorFlags` = 0 ⇒ `HasMangledName`(bit0) = **0** ⇒ `hasMangledName() = false` ⇒ **无 `TargetMangledContextName` 尾随对象** |

#### B. ABI 布局对照（上游 `include/swift/ABI/Metadata.h:3304-3371`，原文）

```cpp
template <typename Runtime>
struct TargetAnonymousContextDescriptor final
    : TargetContextDescriptor<Runtime>,                                     // = {Flags:u32, Parent:rel32} = 8 B
      TrailingGenericContextObjects<TargetAnonymousContextDescriptor<Runtime>,
                                    TargetGenericContextDescriptorHeader,   // 仅 isGeneric() 时存在
                                    TargetMangledContextName<Runtime>> {    // 仅 hasMangledName() 时存在
  ...
  ConstTargetPointer<Runtime, char> getMangledName() const {
    if (!hasMangledName()) return ConstTargetPointer<Runtime, char>();      // ← 本镜像走这条：返回 null
    return this->template getTrailingObjects<MangledContextName>()->name;
  }
};
```

⇒ **两字段（Flags / Parent）固定 8 B**，`MangledName` 是**可选尾随对象**而非固定字段；本镜像 146 处 `kindSpecificFlags=0` ⇒ `hasMangledName()=false` ⇒ **实体长度 = 8 B**，与 `0x1009d7270` 之后紧跟下一个描述符（`0x1009d7278`）**逐字节吻合**（不吻合就说明还有尾随字段）。

#### C. `Parent` 字段（`0xfffffff0` = −16）：相对基址 = 该字段自身地址

`Parent` 是 `RelativeDirectPointer`，基准 = 字段自身地址 = `desc + 4`。`desc + 4 + (−16) = desc − 12` = **前面 12 B 的 `TargetModuleContextDescriptor` 起点**（`Flags=0` kind 0 Module / `Parent=0` / `Name` rel32）。例：

```
0x1009d7264: 00 00 00 00 00 00 00 00 66 20 fa ff   ← Module：Flags=0(kind 0) Parent=0 Name rel=-384922 -> 0x1009792d2 "txt_reader"  (12 B)
0x1009d7270: 42 00 00 00 f0 ff ff ff               ← Anonymous：Flags=0x42(kind 2, unique) Parent rel=-16 -> 0x1009d7264            (8 B)
0x1009d7278: 50 00 00 00 f4 ff ff ff ...           ← PublicationXML（class）：Parent rel=-12 -> 0x1009d7270（回指该 Anonymous）
```

#### D. 全镜像分布统计（`r392b_anon.py`，严格过滤：`flags==0x42` 且 Parent 解出「kind 0 Module + Flags=0 + Parent=0 + Name 指向合法标识符串」）

```
strict hits: 146   （全在 __TEXT.__constg_swiftt  0x1009d70d4..0x1009ea3e0）
按模块: txt_reader 121, ReadiumShared 13, ReadiumStreamer 4, SwiftSoup 2, ReadiumZIPFoundation 2,
        ZIPFoundation 1, ReadiumFuzi 1, CryptoSwift 1, CryptoSwiftResources 1        （__C = 0）
紧随描述符(desc+8)的 Parent 回指本 Anonymous：145/146 = True（唯一例外 0x1009d7cb8 → 回指 Module）
```

| 类（`r386a_walk2.py` 的 12 个） | desc | delta | 8 B Anonymous | Parent 目标 | 父模块 / 来源 | 有 Anonymous？ |
|---|---|---|---|---|---|---|
| `BundleFinder#1` | `0x1009dc510` | 12 | 无 | — | `__C`（Clang） | **否** |
| `BundleFinder#2` | `0x1009dc934` | 12 | 无 | — | `__C` | 否 |
| `BundleFinder#3` | `0x1009e79ac` | 12 | 无 | — | `__C` | 否 |
| `BundleFinder#4` | `0x1009e8060` | 12 | 无 | — | `__C` | 否 |
| `Attribute` | `0x1009e1684` | 12 | 无 | — | `__C` | 否 |
| `XmlTreeBuilder` | `0x1009e7024` | 12 | 无 | — | `__C` | 否 |
| `HTMLDocument` | `0x1009e7388` | 12 | 无 | — | `__C` | 否 |
| `OpenLocks` | `0x1009d7228` | **20** | `42 00 00 00 f0 ff ff ff` @`0x1009d7270` | `0x1009d7264` | **`txt_reader`**（Swift） | **是** |
| `ResourceBundleClass` | `0x1009dc4c0` | **20** | 同 @`0x1009dc508` | `0x1009dc4fc` | **`ZIPFoundation`** | 是 |
| `RegexConstants` | `0x1009e795c` | **20** | 同 @`0x1009e79a4` | `0x1009e7998` | **`ReadiumZIPFoundation`** | 是 |
| `SharedMutableValue` | `0x1009e7fd4` | **20** | 同 @`0x1009e8058` | `0x1009e804c` | **`ReadiumStreamer`** | 是 |
| `XChaCha20Worker` | `0x1009ea33c` | **20** | 同 @`0x1009ea39c` | `0x1009ea390` | **`CryptoSwiftResources`** | 是 |

⇒ 补充统计（本轮同法严格扫 `__TEXT.__constg_swiftt` 全部类型描述符的 Parent 解算结果，`r392b_anon.py` 同款过滤）：

```
Parent = Anonymous（→Swift 模块）: txt_reader 121, ReadiumShared 13, ReadiumStreamer 4, SwiftSoup 2,
                                   ReadiumZIPFoundation 2, ZIPFoundation 1, ReadiumFuzi 1, CryptoSwift 1,
                                   CryptoSwiftResources 1                              合计 146   （__C = 0）
Parent = Module（直连）           : ReadiumShared 195, txt_reader 173, SwiftSoup 75, __C 60, CryptoSwift 57,
                                   ReadiumStreamer 41, ReadiumFuzi 8, ReadiumZIPFoundation 6, Zip 5,
                                   ZIPFoundation 4, ReadiumInternal 3, UIKit 1          合计 628
```

⇒ **规则（闭合的部分 + 边界）**：
1. `delta=20 = 12(Module) + 8(Anonymous)`；`delta=12 = 12(Module)` 直接接类型描述符。二者差 8 B **正是 Anonymous**。
2. **`__C` 永不出现 Anonymous**（60 个 `__C` 类型的 Parent 全部直连 Module，0 个 Anonymous 的 Parent 是 `__C`）；7 个 `delta=12` 类因此都是 `__C`。5 个 `delta=20` 类都是 Swift 模块且走 Anonymous。
3. **「Swift 模块类型都用 Anonymous」不成立**：146 个走 Anonymous，628 个与 Module 直连（其中 `txt_reader` 173 / `ReadiumShared` 195 等）。⇒ 「哪 146 个类型会被包一层 Anonymous」的编译器判据**未证实**（见 §四）；本轮**只闭合**「Anonymous 的结构 = 8 B / flags=0x42 / Parent=Module」「`__C` 无 Anonymous」「有 Anonymous 才 +8 B（delta 20）」三条。
4. **`isUnique`=1 / `kindSpecificFlags`=0** 的语义：Anonymous 是**无名（`hasMangledName()=false`，无尾随 `MangledContextName`）但唯一（`isUnique`=1）的匿名上下文节点**，把「模块 → 类型」的父链补成「模块 → 匿名节点 → 类型」；145/146 实测其后 8 B 的类型描述符 `Parent` **回指本 Anonymous**（唯一例外 `0x1009d7cb8` → 回指 Module）。类型在运行时沿 `Parent` 链即可拿到模块名（`BlockType` 的 `0x1009d90fc` 就是这形态，见补证18 §2.3）。
5. 为什么 12 个里只有 5 个被 walk2 的「零块」桶抓到 `delta=20`：只有这 5 个的 **Module 描述符紧贴在 Anonymous 前面（`Parent rel = −16`）**——即该模块的第一个被发射的描述符恰好落在这里；其余 141 个 Anonymous 的 `Parent rel` 指向别处的模块描述符（如 `0x1009d787c: Parent rel=+4294965732` → `0x1009d7264`，跨 0x600+ 字节）。

### 2.4 条目 4：Hashable 一致性 `0x100981850` 的结构对比 + 4 取用器实参/首调写回（**结构闭合 / 进入点仅强推断**）

**结论先行**：
- 5 条一致性记录**固定头逐字段同形**（`Flags` 全 `0x00030000`，`TypeDescriptor` 全 0，`+16` 是 `NumWitnesses` 4/3/1/1/1），**Hashable 没有结构上的特殊性**；「只有 Hashable 无代码引用」= **本镜像代码从不显式取用它**（4 个取用器只覆盖 RawRepresentable / Equatable / Encodable / Decodable）。
- **4 个取用器的实参形态完全一致**：`x0` = 一致性记录（`adrp+add`，非 `ldr`）、`x1` = `0x100b26d78`（`BlockType` 元数据，`adrp+add`）、**`x2` 未设**；`bl 0x100976f64` = `_swift_getWitnessTable`（dyld stub）。
- **首调写回**：`ldr x0,[slot]` → `cbz x0,<slow>`；只有**首调**（槽 == 0）才走 `bl` + **`stlr x0,[slot]`**（release 存）。

#### A. 5 条记录原始字节（本轮实读，`fileoff = vaddr − 0x100000000`）

```
RawRep    0x100981818  c1 5d 1a 00 | e0 78 05 00 | 00 00 00 00 | 00 00 03 00 | 03 00 00 00 | b5 5d 1a 00 af 8d 06 00 | ...
Hashable  0x100981850  a9 5d 1a 00 | a8 78 05 00 | 00 00 00 00 | 00 00 03 00 | 04 00 00 00 | 9d 5d 1a 00 1d 2f 09 00 | ...
Equatable 0x100981890  91 5d 1a 00 | 68 78 05 00 | 00 00 00 00 | 00 00 03 00 | 01 00 00 00 | 85 5d 1a 00 c0 c9 82 ff | ...
Encodable 0x100982118  19 55 1a 00 | e0 6f 05 00 | 00 00 00 00 | 00 00 03 00 | 01 00 00 00 | 0d 55 1a 00 f0 c3 82 ff | ...
Decodable 0x100982140  01 55 1a 00 | b8 6f 05 00 | 00 00 00 00 | 00 00 03 00 | 01 00 00 00 | f5 54 1a 00 6c c3 82 ff | ...
```

#### B. 字段对照（`TargetProtocolConformanceDescriptor`，`Metadata.h:2881-2900` + `Metadata.cpp` 尾部尾随对象规则）

| 偏移 | 字段 | RawRep | Hashable | Equatable | Encodable | Decodable |
|---|---|---|---|---|---|---|
| +0 | `Protocol` rel32 | `0x1a5dc1` | `0x1a5da9` | `0x1a5d91` | `0x1a5519` | `0x1a5501` |
| +4 | `TypeRef` rel32 | `0x0578e0` | `0x0578a8` | `0x057868` | `0x056fe0` | `0x056fb8` |
| +8 | `TypeDescriptor`（`TypeMetadataKind=Direct` ⇒ 空） | `0` | `0` | `0` | `0` | `0` |
| +12 | **`ConformanceFlags`** | **`0x00030000`** | **`0x00030000`** | **`0x00030000`** | **`0x00030000`** | **`0x00030000`** |
| +16 | **`NumWitnesses`**（`TargetResilientWitnessTable`，`Metadata.h:2695`） | **3** | **4** | 1 | 1 | 1 |
| +20 | `TargetResilientWitness[NumWitnesses]`（各 8 B：`Requirement rel32` + `Impl rel32`，`Metadata.h:2683-2690`） | 3 条 | 4 条 | 1 条 | 1 条 | 1 条 |

`ConformanceFlags = 0x00030000` 逐位（`MetadataValues.h:814-838`）：

| 位段 | 值 | 含义 |
|---|---|---|
| `0x07` UnusedLowBits | 0 | 历史 conformance kind |
| bits3-5 `TypeMetadataKind` | 0 | `DirectTypeDescriptor`（`TypeRef` 直接指类型描述符 ⇒ 见补证18 §2.3 B：5 条全 → `0x1009d90fc` = `BlockType`） |
| bit6 `IsRetroactive` | 0 | 非追溯一致性 |
| bit7 `IsSynthesizedNonUnique` | 0 | 不是「合成非唯一」 |
| bits8-15 `NumConditionalRequirements` | 0 | 无 `where` 条件要求 |
| bit16 `HasResilientWitnesses` | **1** | 后面跟 `TargetResilientWitnessTable`（本轮 +16/+20 实测命中） |
| bit17 `HasGenericWitnessTable` | **1** | 后面跟 `TargetGenericWitnessTable`（12 B；补证18 §2.2 B 已逐字节解出，位置在各描述符 +0x2c 起） |
| bit18 `IsConformanceOfProtocol` | 0 | 非协议对协议 |
| bit19 `HasGlobalActorIsolation` | 0 | 无全局 actor 隔离记录 |
| bits24-31 `NumConditionalPackDescriptors` | 0 | 无 pack 条件 |

**⇒ 结构差异结论**：Hashable 记录与其余 4 条**只有 `Protocol`/`TypeRef` 目标不同、以及 `NumWitnesses=4` 更大**（Hashable 的要求 = 4：`Self: Equatable` 基协议 + `hashValue` + `hash(into:)` + `_rawHashValue(seed:)`，见补证18 §2.1），**没有任何「不可被代码取用」的 ABI 特征**。也**没有** `IsSynthesizedNonUnique`、没有追溯标志、没有条件要求。所以「为什么只有 Hashable 零代码引用」的答案是**使用面问题**（本镜像的代码只显式要了另外 4 张表），不是编码问题。

#### C. 4 个取用器实参逐条（`r326_dump.py`，原文摘录）

| 取用器 | 缓存槽（`__DATA.__data`，文件内容全 0） | x0（一致性记录） | x1（类型元数据） | x2 | `bl` | 写回 |
|---|---|---|---|---|---|---|
| `0x1001d2e84`（Decodable） | `0x100b73a58` | `adrp x0,0x100982000; add x0,x0,#0x140` → **`0x100982140`** | `adrp x1,0x100b26000; add x1,x1,#0xd78` → **`0x100b26d78`** | 未设 | `bl 0x100976f64` @`0x1001d2eac` | `stlr x0,[x8]` @`0x1001d2eb8` |
| `0x1001d2ec4`（Encodable） | `0x100b73a68` | `adrp 0x100982000; add #0x118` → **`0x100982118`** | 同上 **`0x100b26d78`** | 未设 | `bl` @`0x1001d2eec` | `stlr x0,[x8]` @`0x1001d2ef8` |
| `0x1001d33a0`（Equatable） | `0x100b73a98` | `adrp 0x100981000; add #0x890` → **`0x100981890`** | 同上 **`0x100b26d78`** | 未设 | `bl` @`0x1001d33c8` | `stlr x0,[x8]` @`0x1001d33d4` |
| `0x1001d6d48`（RawRepresentable） | `0x100b73c60` | `adrp 0x100981000; add #0x818` → **`0x100981818`** | 同上 **`0x100b26d78`** | 未设 | `bl` @`0x1001d6d70` | `stlr x0,[x8]` @`0x1001d6d7c` |

（`stlr` = Store-Release；`ldr x0,[x8,#…]` 之后的 `cbz x0,<慢路径>` 就是 `Metadata.cpp` 里 `load(consume)` 各取用器自己手写的等价形式。）

#### D. 取用器的调用者（`r369_callgraph.py callers`，全部 `bl` 边）

```
callers of 0x1001d6d48 (RawRepresentable): 2
   0x1001ae4ec  in fn 0x1001ae4c4      ← thunk：bl getter → mov x3,x0 → 转发（真实现 0x100974ed0）
   0x1001ae540  in fn 0x1001ae520      ← thunk：bl getter → mov x3,x0 → bl 0x100974ed0
callers of 0x1001d33a0 (Equatable): 0           ← 唯一入口 = 0x100a14784 的 0x07 typeref 记录 → 0x1001d339c (b 0x1001d33a0)
callers of 0x1001d2ec4 (Encodable): 1
   0x1001aea64  in fn 0x1001ae860      ← 序列化 thunk（先 bl 0x1000260c8 取 encoder 相关）
callers of 0x1001d2e84 (Decodable): 1
   0x1001aeec4  in fn 0x1001aeb24      ← 反序列化 thunk（先 bl 0x100972824 取 metadata）
```

⇒ 3 个取用器的调用者是**见证 thunk**（`bl getter → mov x3,x0 → bl <真实现>`），与 Swift 里「把协议见证转发给具体实现」的 thunk 形态一致；Equatable 取用器无静态调用者，只能经 `0x07` typeref 记录间接进来（补证18 §2.1 C 已闭合）。

**本轮额外闭合的链条**（`r392b_item4.py` 的 Impl 列 × `r369_callgraph` callers 表交叉）：

| 记录 | witness 槽 | Impl 目标 | 该 Impl 干了什么 |
|---|---|---|---|
| RawRepresentable | `0x10098182c` | `0x1009ea5df`（清 bit → `0x1009ea5de`，`"SS"` = `Swift.String` 关联类型，补证18 §2.1 D） | — |
| RawRepresentable | `0x100981834` | `0x1001ae474` | — |
| RawRepresentable | `0x10098183c` | `0x1001ae480` | — |
| **Encodable** | `0x10098212c` | **`0x1001ae520`** | 正是 `callers of 0x1001d6d48` 的第 2 个调用者（`0x1001ae540: bl 0x1001d6d48` → `mov x3,x0` → `bl 0x100974ed0`）⇒ **Encodable 的 `encode(to:)` 见证实现内部去取 `BlockType: RawRepresentable` 的见证表**（把 `rawValue` 编出去） |
| **Decodable** | `0x100982154` | **`0x1001ae4c4`** | 正是 `callers of 0x1001d6d48` 的第 1 个调用者（`0x1001ae4ec: bl 0x1001d6d48` → `mov x3,x0` → 转发）⇒ **Decodable 的 `init(from:)` 实现内部同样取 RawRepresentable 见证表**（用 `RawValue` 的 `init(rawValue:)`） |
| Equatable | `0x1009818a4` | `0x1001ae268` | — |
| Hashable | 4 槽 | `0x1001d339c`（`Self: Equatable` 基协议访问函数）、`0x1001ae310`、`0x1001ae394`、`0x1001ae3f4` | 其中 `0x1001d339c` 被 4 个 `0x07` typeref 记录中的第 1 条（`0x100a14784`）**直接指向** ⇒ 这解释了为什么 RawRepresentable / Encodable / Decodable / Equatable 都有取用器，而 Hashable 主表没有：**它的第 0 个 witness 是「基协议访问函数」这一间接跳板，其余 3 个要求（`hashValue` / `hash(into:)` / `_rawHashValue(seed:)`）在本镜像无任何取用点** |

（说明：上表 `0x1001ae474 / 0x1001ae480 / 0x1001ae268 / 0x1001ae310 / 0x1001ae394 / 0x1001ae3f4` 这些 Impl 尚未逐个反汇编，只知它们是 `BlockType` 各要求的见证实现地址 — 列在这里便于下一轮直接 `r326_dump.py` 跟进。）

#### E. Hashable `0x100981850` 的进入点（**仍为强推断**）+ 可在下一轮确认的点

- 三路引用扫描（补证18 §2.4 A）：**0 处 `adrp+add`/`ldr`、0 处 fixup、1 处 `__swift5_proto` 记录槽 `0x100ac3784`**。本轮补的结构对比证明：**Hashable 记录的 ABI 形状与另 4 条无差别**（§2.4 B），所以「零代码引用」不是编码缺陷，而是**代码路径缺失**：本镜像的 `BlockType` 代码路径不显式取 Hashable 见证表（Equatable 走 `==` 走的是 `0x100981890` 那张表；`hashValue`/`hash(into:)` 若被用到必须有取用器——**没有**）。
- 因此 **Hashable 一致性要么是「已发射但运行期从未取用」的死元数据（`__swift5_proto` 只为 `swift_conformsToProtocol` 类查询保底），要么走运行期 `__swift5_proto` 扫描**。判据：`swift_conformsToProtocol*` 在本镜像**无 stub/bind 槽**（`r368_stubmap.json` 无该名），故**第一条更可能**；把它定成「死元数据」还需要动态验证（lldb 断 `0x100981850` 被读）。
- **可取用链路里唯一确定存在的一环**：`__swift5_proto` 槽 `0x100ac3784`（`TargetProtocolConformanceRecord`，4 B rel32 = −1318708 → `0x100981850`）。运行时若扫 `__swift5_proto`（dyld/`libswiftCore` 的 `swift_conformsToProtocolCommon` / `_searchConformancesByMangledTypeName`，本机副本 `MetadataLookup.cpp:2346`/`:1042`）就能拿到它——**这一步的调用者不在本镜像内**。

## 三、更正（旧报告修正）

| 编号 | 旧口径（出处） | **本轮更正** | 依据 |
|---|---|---|---|
| **更正 1** | 补证18 §四-2「`NumGenericMetadataPrivateDataWords` 数值**未证实**（由间距 0x80 强推断 16 字；本机源码副本只命中引用、未命中定义）」 | **数值闭合 = 16**：定义在 `include/swift/ABI/MetadataValues.h` 的匿名 `enum : unsigned`（main 版本 :545-549，swift-5.9-RELEASE :415-418，**两版同值 16**）。⇒ `PrivateDataType = void*[16]` = 0x80，与 5 目标 3 组间距 0x80 完全一致。补上 `GenProto.cpp:2426-2444` 的 `ArrayType::get(Int8PtrTy, 16)` 与 `Linking.cpp:1132-1134` 的同常量复用作为第二处使用点 | §2.1 A/B/C |
| **更正 2** | 补证18 §四-3「`PrivateData` 当 atomic 缓存的用法只是**源码强推断**，镜像上无动态证据」 | **静态侧闭合并划清边界**：三条进入条件（`__bss` 零初始化 / `!isGeneric()`：`0x52 & 0x80 = 0` / `PrivateData != 0`）＋ `requiresInstantiation()=1` 全部实测成立；镜像内**没有任何指令引用 `0x100bb0000` 页**（`rg '0x100bb' full.asm` = 0 行）；`swift_getWitnessTable` 在 `0x100976f64` 是 **dyld stub**（`_swift_getWitnessTable` → bind `0x100b1db50`）⇒ **CAS/`ldaxr`/`stlxr` 必在 OS 的 `libswiftCore.dylib`，不在本镜像**，静态侧证据到此为界 | §2.2 B/C |
| **更正 3** | 补证18 §2.1 A「witness 列表 `NumWitnesses = 4`」只当作「见证槽计数」，未标 flags 位的来源 | 该 u32 是 **`TargetResilientWitnessTable::NumWitnesses`**（`Metadata.h:2695`，第 +16 字节），后面跟 `TargetResilientWitness[NumWitnesses]`（各 8 B：`Requirement rel32` + `Impl rel32`，`Metadata.h:2683-2690`）。原因是 5 条记录的 `ConformanceFlags` 全为 `0x00030000`，其中 **`HasResilientWitnesses`(bit16)=1**（`MetadataValues.h:831`）＋ `HasGenericWitnessTable`(bit17)=1 ⇒ 尾随对象顺序 = `ResilientWitnessesHeader` → `ResilientWitness[]` → `GenericWitnessTable`。补证18 的「witness 槽」地址/数值**全部正确**，只是字段名与 flags 依据补全 | §2.4 A/B |
| **更正 4** | 补证18 §四-4「`delta=20` 的 Anonymous 规则未证实；推断与 Swift 侧对 **Clang 模块** / 文件私有上下文的匿名包装有关」 | **推断方向纠正**：Anonymous **只出现在 Swift 模块侧**（146/146 的 Parent 是 Swift 模块描述符），**Clang `__C` 侧永不出现**（60 个 `__C` 类型全部直连 Module；7 个 `delta=12` 类全是 `__C`）。同时「Swift 模块类型都用 Anonymous」**不成立**（146 走 Anonymous vs 628 直连 Module）⇒ 精确规则见 §2.3 D | §2.3 D |
| **更正 5** | 补证18 §2.4 A「Equatable 取用器 `0x1001d33a0` 调用者 0（已解释经 `0x07` typeref 间接调用）」；另 3 个取用器的调用者当时未查 | **补齐 3 个取用器的调用者**：`0x1001d6d48` ← 2 个 thunk（`0x1001ae4c4`@`0x1001ae4ec`、`0x1001ae520`@`0x1001ae540`，均 `bl getter → mov x3,x0 → bl <真实现>`）；`0x1001d2ec4` ← `0x1001ae860`@`0x1001aea64`；`0x1001d2e84` ← `0x1001aeb24`@`0x1001aeec4`；`0x1001d33a0` 仍为 **0**（唯一入口 `0x100a14784` 的 `0x07` typeref → `0x1001d339c: b 0x1001d33a0`，补证18 §2.1 C 已闭合） | §2.4 D |
| **更正 6** | 补证18 §四-1「Hashable 一致性 `0x100981850` 的运行时进入点未证实」 | **未证实项收窄为二分**：结构对比证明 Hashable 记录的 ABI 形状与另 4 条无差别（flags 全 `0x00030000`、+16 计数 4/3/1/1/1、GWT 同形）⇒「只有它零代码引用」是**使用面缺失**（本镜像没有 `hashValue`/`hash(into:)` 的见证取用器）。又因 `r368_stubmap` 里**无 `swift_conformsToProtocol` 之类 bind 槽** ⇒ 「**死元数据**（仅为 `__swift5_proto` 查询保底）」比「运行期扫描 `__swift5_proto` 取用」更可能；**仍需动态/共享缓存反汇编确认** | §2.4 E |

## 四、未证实

1. **Hashable 一致性 `0x100981850` 是否真的被取用**：静态证据 = 零代码引用 / 零 fixup / 只有 `__swift5_proto` 槽 `0x100ac3784`（补证18 §2.4 A）＋ 结构无特殊性（§2.4 B）；`r368_stubmap.json`（1863 条）里**没有** `swift_conformsToProtocol*`、`swift_instantiate*` 之类 bind 槽（只有 `_swift_getWitnessTable` 1 条、`_swift_getGenericMetadata` 1 条）⇒ **倾向「该一致性在本镜像运行期从未被取用（死元数据）」**，但这**未证实**：可能的真相有二：(a) 真死；(b) 运行期由 dyld/shared-cache 里的 `swift_conformsToProtocol` 扫 `__swift5_proto` 命中。判据：lldb watchpoint/断点在 `0x100981850` 读；或 `swift_conformsToProtocol(0x1009d90fc, Hashable)` 返回非空。
2. **`libswiftCore.dylib` 里的 `getNondependentWitnessTable` 实现是否与本机副本 `Metadata.cpp:6411-6446` 一致**：`swift_getWitnessTable` 在本镜像只是 dyld stub（`0x100976f64`，bind 槽 `0x100b1db50`）。`ldaxr/stlxr`（或 `casal`）指令在 OS 的 shared cache 里，**本轮无法从本镜像取证**。5 个 GWT 的 `PrivateData` 槽是否会被 `compare_exchange` 写入属运行时行为（静态只能证「初值 0 + 无镜像内写点」）。
3. **哪 146 个 Swift 模块类型会被包一层 Anonymous**：本轮只闭合「Anonymous = 8 B / `flags=0x42` / `isUnique=1` / 无 mangled name / Parent=Module」「`__C` 无 Anonymous」「有 Anonymous 才 delta+8」。**为什么 146 个类型走 Anonymous 而 628 个直连 Module**（是否与「类型是 local/private/fileprivate」「是否省了 mangled name」等有关）**未证实**；本轮没有去找 IRGen 里发 Anonymous 的代码（`GenDecl.cpp`/`GenType.cpp` 的 `emitAnonymousContextDescriptor` 类）。
4. **`0x1009d7cb8` 的唯一例外**：146 个 Anonymous 里 145 个后继 `+8` 的类型描述符 `Parent` 回指该 Anonymous，**只有这 1 处回指 Module**（`Parent rel` 解析到 `0x1009d7264`）。原因未查（可能该 Anonymous 属于别的类型、或后继描述符是另一种结构）。
5. **首调写回的并发语义等价性**：4 个取用器用 `ldr` + `cbz` + `stlr`（release store），不是 `ldxr`/`ldaxr` 的 acquire load。它与 `Metadata.cpp` 的 `load(consume)` / `compare_exchange_strong(release, consume)` **语义上不完全等价**（取用器侧没有 CAS，两个线程可能都 `bl` 一次、后写者覆盖）。这是编译器对整个「单一致命」经典缓存 idiom 的既定代码形态（本镜像 1829 个 `bl _swift_getWitnessTable` 都长这样），但**「覆盖是否安全」属运行时话题，本轮未验证**。

## 五、本轮新脚本清单（前缀 `r392b_`，均放 `/tmp/txtr/`）

| 文件 | 说明 | 关键产物 |
|---|---|---|
| `/tmp/txtr/r392b_anon.py` | **条目 3**：`__TEXT.__constg_swiftt` 全量扫 `flags==0x42` 的 `TargetAnonymousContextDescriptor`，严格过滤（Parent 解出 `kind 0 Module`、`Flags=0`、`Parent=0`、`Name` 指向合法标识符）→ 输出 146 处、Parent 模块名分布、`+8` 后继描述符是否回指匿名节点 | 146/146 父模块 = Swift 模块；`__C` 0 处；145/146 回指 |
| `/tmp/txtr/r392b_item4.py` | **条目 4**：5 条 `TargetProtocolConformanceDescriptor` 原始 0x34 B 逐字段拆分（`Protocol`/`TypeRef`/`TypeDescriptor`/`Flags`/`NumWitnesses`/`ResilientWitness[0..n]`/GWT 12 B），并把 `ConformanceFlags` 按 `MetadataValues.h:814-838` 逐位解码 | flags 全 `0x00030000`；NumWitnesses 4/3/1/1/1；Impl 表（Encodable→`0x1001ae520`、Decodable→`0x1001ae4c4`） |
| 一次性命令（不落盘，命令见本报告脚注） | `r369_callgraph.py callers 0x1001d6d48|0x1001d33a0|0x1001d2ec4|0x1001d2e84`；`r326_dump.py` 4 个取用器 0x60 B；`rg '0x100bb' full.asm`；`rg -c 'bl\s+0x100976f64' full.asm`；`r389c_priv.py` 复跑；`r389c_mem.py sec/hex` | 见 §2.1 C、§2.2 B、§2.4 C/D |

复现命令（不在 `/tmp/vr-tools`，不改 `进度.md`）：

```bash
cd /tmp/txtr
python3 r392b_anon.py                                   # 条目3：146 处 Anonymous 分布
python3 r389c_priv.py                                   # 条目1/2：5 个 PrivateData 目标 + 间距 0x80 + __bss
python3 r389c_mem.py sec 0x100b73a98 0x100b73a68 0x100b73a58 0x100b73c60   # 取用器缓存槽 = __DATA.__data
python3 r369_callgraph.py callers 0x1001d6d48           # 条目4：取用器调用者
python3 r369_callgraph.py callers 0x1001d33a0
python3 r369_callgraph.py callers 0x1001d2ec4
python3 r369_callgraph.py callers 0x1001d2e84
python3 r326_dump.py 0x1001d2e84 0x1001d2ee4            # 取用器实参 + stlr 写回
python3 r326_dump.py 0x100976f40 0x100976f90            # _swift_getWitnessTable 是 dyld stub
rg -c '0x100bb' /tmp/txtr/full.asm                      # 期望 0：无任何指令引用 PrivateData 页
rg -c 'bl\s+0x100976f64' /tmp/txtr/full.asm             # 1829 处调用点
```

（报告完 · 第 392 轮 B 支 · 补证19）

---

附：上游文件取回记录（GitHub 不稳，均 `curl -sL --max-time 20`）：
`/tmp/_gh_MetadataValues.h`（main 版 `include/swift/ABI/MetadataValues.h`，121126 B，定义在 :548）、`/tmp/_gh_MV_59.h`（`swift-5.9-RELEASE` 同文件，92316 B，定义在 :417）、`/tmp/_gh_Metadata.h`（main 版 `include/swift/ABI/Metadata.h`，209772 B：`PrivateDataType` :2757、`TargetAnonymousContextDescriptor` :3304-3371、`TargetProtocolConformanceDescriptor` :2881-2900、`TargetResilientWitnessTable` :2690-2716、`numTrailingObjects` :3090-3110）、`/tmp/_gh_ContextDescriptor.h` = **404**（该头在 2026 年的 main 上已不存在，`ContextDescriptorFlags` 全在 `MetadataValues.h:2029-2100`、`TargetContextDescriptor` 在 `Metadata.h`）。
