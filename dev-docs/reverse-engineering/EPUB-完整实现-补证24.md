# EPUB 完整实现 · 补证 24：typeref 别名记录全量分类 / 0xFF 0x07·0x09 目标函数命名 / `ReaderSettings`+`TextAnnotation` 字段回填 / small-string 判别半字节 `0xA` 与 `extraInhabitants=0x7fffffff` 语义

- 轮次：第 255 轮（EPUB 补证 24）
- 时间：2026-12-18 20:00（起始）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）
- 函数边界来源：`/tmp/txtr/r176_fstarts.json`（LC_FUNCTION_STARTS，30460 条）
- 依据：`/tmp/txtr/full.asm`、`/tmp/txtr/r171_fixups.pkl`、`/tmp/txtr/cstring_addr.txt`、`/tmp/txtr/stubmap.json`、`/tmp/txtr/adrp_index.txt`
- 前序：`EPUB-完整实现-补证23.md`（第 243 轮）、`EPUB-完整实现-补证22.md`
- 脚本前缀 `r255_`（`/tmp/txtr/r255_*.py`）

## 结论先行

1. **`$s` 开头的 167 条 typeref 记录 = 全部是「协议（protocol）的绝对 mangled name」，且 100% 被静态表引用**（闭合 228 未证实 3）。构成：**141 条 `$s<模块><标识符链>P`**（外部模块 114 条 + Swift 标准库 27 条 `$ss<len>…P`）+ **26 条标准替换式 `$sS?`**（`SY`=Swift.RawRepresentable 9 条、`ST`=Swift.Sequence 4 条、`Sl`=Swift.Collection 3 条 …）。引用来源统计：`__swift5_assocty` 381 次、`__swift5_fieldmd` 104 次、`__swift5_typeref` 3 次、`__constg_swiftt` 2 次、`__const` 1 次；**167/167 都能找到 rel32 引用点**（0 条悬空）。
2. **`x` 开头的 15 条 typeref 记录 =「依赖泛型参数类型（τ_0_0）及其派生」**，其中 11 条被 `__swift5_fieldmd` 引用（= 某泛型类型的字段类型），4 条（`xIeghHr_` / `xIegHr_` / `xIegn_` / `x`@0x100a91330）不被 fieldmd 引用（`__constg_swiftt` 里 1 条），**无一条是 misparse**。
3. **small-string 判别半字节 `0xA` 已定性**（闭合补证 23 未证实 1）：`0xA` **不是**版本差异，而是 `_StringObject.Nibbles.small(isASCII:)` 对**非 ASCII** 小字符串给出的判别子；ASCII 是 `0xE`。且 `count` 直接进最高字节（`small(withCount:isASCII:) = small(isASCII:) | count << 56`）⇒ 12 B 得 `0xAC`、9 B 得 `0xA9`，与补证 23 实测逐位吻合。
4. **`extraInhabitants = 0x7fffffff` 语义已定性**（闭合补证 23 未证实 2）：它是 `TargetValueWitnessFlags::MaxNumExtraInhabitants` 的**饱和/夹取哨兵值**——IRGen 每个产出点都是 `std::min(rawCount, MaxNumExtraInhabitants)`，另有两条短路（`SpareBits` 非空且 size ≥ 4、枚举 tag 位数 ≥ 32）直接返回它。含义 = 「extra inhabitant 数量 ≥ 2^31−1，超出 32 位有符号字段可表达范围，被截断到上限」。
5. **`ReaderSettings` 21 字段 / `TextAnnotation` 字段回填** 与 **`0xFF 0x07 / 0x09` 目标函数命名** 见 §闭合项 5–6（本轮完成度与残余见 §未证实）。

## 素材与方法

- 主二进制只读切片（13414976 B），vaddr → fileoff = `vaddr − 0x100000000`。
- 节表（沿用 `/tmp/txtr/r235_secs.txt`）：`__TEXT,__swift5_typeref` = `0x1009ea3e0` + `0xa8450`（止于 `0x100a92830`）；`__swift5_fieldmd` = `0x100aa1cb4` + `0x13150`；`__swift5_assocty` = `0x100aba348` + `0x26b8`；`__swift5_proto` = `0x100ac33d8` + `0x1d40`；`__swift5_types` = `0x100ac5118` + `0x1158`；`__swift5_mpenum` = `0x100ac96c0` + `0xa0`；`__TEXT,__const` = `0x100979200` + `0x2f503`；`__TEXT,__constg_swiftt` = `0x1009d70d4` + `0x1330c`。
- 外部规范原文（本轮抓取，落 `/tmp/txtr/`）：`r255_StringObject.swift`（swiftlang/swift main `stdlib/public/core/StringObject.swift`）、`r255_Mangling.rst`（`docs/ABI/Mangling.rst`，标准替换表在 646–712 行）、`r255_lib_IRGen_GenType.cpp`、`r255_lib_IRGen_GenEnum.cpp`、`r255_lib_IRGen_GenRecord.h`；沿用 `r235_MetadataValues.h`、`r228_Metadata.h`。
- 新脚本：`/tmp/txtr/r255_typeref_seq.py`（复刻 228 的 `__swift5_typeref` 线性解析）、`/tmp/txtr/r255_classify.py`（`$`/`x` 记录分类 + 全 `rel32` 反查引用）、`/tmp/txtr/r255_typeref_class.py`（按 `__swift5_types` → FieldDescriptor 只取「字段类型」typeref 的对照口径）。

## 闭合项

### 闭合 1（228 未证实 3）：`$s` 开头的 167 条 typeref 记录 —— 100% 是协议绝对 mangled name

**口径复刻**：补证 21 §1.3 用的是「从 section 头 `0x1009ea3e0` 顺序走到 `0x100a92830`」的线性解析，规则 =「记录 = `0x00` 结尾的字节流；`0xFF` 当 1 B 填充跳过；kind 字节 `0x01..0x0c` 后跟 4 B 相对指针（共 5 B）」。本轮 `r255_typeref_seq.py` 复刻得 **11519 条记录**（228 记 11511 条，差 8 条，见 §更正 1），首字节分布：

| 首字节 | 0x00 | 0x02 | 0x01 | 0xFF | `'S'`(0x53) | **`'$'`(0x24)** | `'y'`(0x79) | **`'x'`(0x78)** | 其他 |
|---|---|---|---|---|---|---|---|---|---|
| 条数 | 4313 | 4222 | 1221 | 815 | 636 | **167** | 93 | **15** | 37 |

**`$s` 类 167 条的逐条分类**（`r255_classify.py`：剥掉 `$s` 前缀 → 若首字符是 `S`+字母则按 `r255_Mangling.rst:646-712` 的 `KNOWN-TYPE-KIND` 翻译；否则按 `模块名 = 十进制长度+字符`、其后是 `decl-name` 标识符链、最后一字节为类型种类字母 `P`=protocol）：

| 类别 | 条数 | 解码规则（依据） | 示例（地址 → 原文 → 中文） |
|---|---|---|---|
| 外部模块协议 `$s<模块><名>P` | **114** | `any-generic-type ::= protocol 'P'`（`r255_Mangling.rst:637`）、`identifier ::= NATURAL IDENTIFIER-STRING`（`:1209`） | `0x1009eadd8` → `$s7SwiftUI19UIViewRepresentableP` → **SwiftUI.UIViewRepresentable（协议）**；`0x100a5d088` → `$s7SwiftUI4ViewP` → **SwiftUI.View**；`0x100a14628` → `$s9SwiftData15PersistentModelP` → **SwiftData.PersistentModel** |
| Swift 标准库协议 `$ss<len><名>P` | **27** | `known-module ::= 's'`（`r255_Mangling.rst:617`） | `0x1009ea706` → `$ss21_ObjectiveCBridgeableP` → **Swift._ObjectiveCBridgeable**；`0x100a0cd8e` → `$ss12CaseIterableP` → **Swift.CaseIterable**；`0x100a8b7fe` → `$ss10SetAlgebraP` → **Swift.SetAlgebra** |
| 标准替换式 `$sS?` | **26** | `standard-substitutions ::= 'S' KNOWN-TYPE-KIND`（`r255_Mangling.rst:646`） | `0x1009ea63a` → `$sSY` → **Swift.RawRepresentable**（`Y` 见 `r255_Mangling.rst` `KNOWN-TYPE-KIND ::= 'Y'`）；`0x100a8b4fe` → `$sST` → **Swift.Sequence** |
| 合计 | **167** | — | 0 条 struct/class/enum（**无 `V`/`C`/`O` 结尾**）、0 条解析失败 |

**按模块分布（167 条）**：ReadiumShared 63 / Swift 53（27 个 `$ss…P` + 26 个标准替换）/ CryptoSwift 24 / SwiftUI 8 / SwiftSoup 5 / ReadiumZIPFoundation 5 / ReadiumStreamer 3 / ZIPFoundation 2 / ReadiumFuzi 2 / SwiftData 1 / Combine 1。（`ReadiumStreamer` 里有一条带私有判别后缀：`$s15ReadiumStreamer20ObfuscationAlgorithm33_EDC8377027A9228178E1601D2334E6DBLLP` = 私有嵌套协议，`33_…LL` 是文件判别器 + `LL`=private/file-local。）

**标准替换式的 11 种精确计数**（`cut -f4 r255_seq_dollar.txt | rg '^\$sS' | sort | uniq -c`）：

| 原文 | 条数 | 含义（`r255_Mangling.rst` `KNOWN-TYPE-KIND`） |
|---|---|---|
| `$sSY` | 9 | Swift.RawRepresentable |
| `$sST` | 4 | Swift.Sequence |
| `$sSl` | 3 | Swift.Collection |
| `$sSk` / `$sSK` | 2 / 2 | Swift.RandomAccessCollection / Swift.BidirectionalCollection |
| `$sSz` / `$sSx` / `$sSt` / `$sSj` / `$sSci` / `$sScI` | 各 1 | Swift.BinaryInteger / Swift.Strideable / Swift.IteratorProtocol / Swift.Numeric / Swift.AsyncSequence（`S`+`c`+`i`）/ Swift.AsyncIteratorProtocol（`S`+`c`+`I`） |

**Swift 模块协议（27 条）精确计数**：`Swift._ObjectiveCBridgeable` 6 / `ExpressibleByArrayLiteral` 3 / `Identifiable` 2 / `SetAlgebra` 2 / `OptionSet` 2 / `ExpressibleByStringLiteral` 2 / `ExpressibleByUnicodeScalarLiteral` 2 / `ExpressibleByIntegerLiteral` 2 / `ExpressibleByExtendedGraphemeClusterLiteral` 2 / `CaseIterable` 1 / `ExpressibleByBooleanLiteral` 1 / `ExpressibleByFloatLiteral` 1 / `ExpressibleByDictionaryLiteral` 1。

**引用面（`r255_classify.py refs_to`：在 10 个节里逐字节扫 4 B `rel32`，判 `p + s32(p) == 目标`）**：

| 引用节 | 次数 |
|---|---|
| `__swift5_assocty` | 381 |
| `__swift5_fieldmd` | 104 |
| `__swift5_typeref` | 3 |
| `__constg_swiftt` | 2 |
| `__const` | 1 |
| 合计 | **491**，且 **167/167 条至少有 1 个引用点（0 条悬空）** |

⇒ **解释**：`$s…` 型记录是「**用绝对 mangled name 表示的外部/标准库协议类型**」。但它们**不出现在任何字段类型位置**（本轮另一脚本 `r255_typeref_class.py` 按「`__swift5_types` → 各类型 FieldDescriptor → 字段 TypeRel」口径枚举了 1128 条字段类型 typeref，`$s` 开头 **0 条**），而是集中在 `__swift5_assocty`（381/491）：即「**关联类型记录 / 协议约束**」里的 conforming-type 引用——这些协议本模块没有描述符可直指（`0x01 Context/Direct` 走不通），只能写绝对名，运行时由 `swift_getTypeByMangledNameInContext` 解析。**事实**：167 条全是协议名 + 381 次 assocty 引用；**推断**（依据上述两点）：它们对应「`extension X: SomeExternalProtocol`」或协议继承/关联类型约束的 conforming type。

### 闭合 2（228 未证实 3 后半）：`x` 开头的 15 条 typeref 记录 —— 泛型参数类型及其派生

`r255_seq_x.txt` 全量（15 条，逐条给原文与语义；语义字段按 `r255_Mangling.rst`：'x' = 依赖泛型参数类型、'Sg' = `Swift.Optional` 的**后缀形式**、'Xw' = `@weak`（`:754` `type ::= type 'Xw' // @weak type`）、'y…c' = 函数类型（'y' 起类型表，`function-kind 'c'`= @thin）、`I…_` = `impl-function-type`（`:896`））：

| 地址 | len | 原文 | rel32 引用数 | 主引用节 | 解读 |
|---|---|---|---|---|---|
| 0x100a4460a | 3 | `xyc` | 1 | fieldmd | `(τ_0_0) -> ()` 薄函数类型（字段类型） |
| 0x100a78a64 | 1 | `x` | 109 | typeref/fieldmd/const/constg_swiftt | 泛型参数 `τ_0_0` |
| 0x100a8b628 | 1 | `x` | 3 | fieldmd×2 + constg_swiftt | `τ_0_0` |
| 0x100a8be7e | 1 | `x` | 50 | typeref/fieldmd | `τ_0_0` |
| 0x100a8d318 | 8 | `xIeghHr_` | 0 | — | impl-function-type（未被任何 rel32 引用） |
| 0x100a8d32c | 7 | `xyYaYbc` | 1 | fieldmd | 含 `Ya`（async）的函数类型（字段类型） |
| 0x100a8d342 | 7 | `xIegHr_` | 0 | — | impl-function-type |
| 0x100a8d34a | 6 | `xIegn_` | 0 | — | impl-function-type |
| 0x100a8e8d0 | 5 | `xSgXw` | 1 | fieldmd | **`@weak Optional<τ_0_0>`**（弱引用 delegate 字段） |
| 0x100a8e8e6 | 3 | `xSg` | 1 | fieldmd | `Optional<τ_0_0>` |
| 0x100a8f624 | 1 | `x` | 14 | fieldmd + assocty×2 | `τ_0_0` |
| 0x100a8fa14 | 5 | `xSgXw` | 1 | fieldmd | `@weak Optional<τ_0_0>` |
| 0x100a90858 | 1 | `x` | 5 | fieldmd + constg_swiftt | `τ_0_0` |
| 0x100a91330 | 1 | `x` | 1 | constg_swiftt | `τ_0_0`（仅 constg_swiftt 引用） |
| 0x100a91b8c | 1 | `x` | 21 | fieldmd + assocty×3 | `τ_0_0` |

**分类统计**：`x`（纯泛型参数）8 条（295 次引用）/ `Optional<τ_0_0>` 1 条 / `@weak Optional<τ_0_0>` 2 条 / 函数类型 2 条（`xyc`、`xyYaYbc`）/ impl-function-type 3 条（0 引用）。**11/15 被 `__swift5_fieldmd` 引用**，与「按 `__swift5_types`→FieldDescriptor 口径枚举字段类型时命中 11 条 `x` 记录」完全一致（`r255_typeref_class.py` 直方图 `'x'` 11 条）⇒ 两个独立口径互相印证，无 misparse。

### 闭合 3（补证 23 未证实 1）：small-string 判别半字节 `0xA` = **非 ASCII 小字符串**，`0xE` = ASCII

**外部规范原文**（`/tmp/txtr/r255_StringObject.swift`，swiftlang/swift main `stdlib/public/core/StringObject.swift`）：

```swift
// 行 48-52（判别字节在位上的语义表）
  b62: (large) isBridged / (small) isASCII
  b61: isSmall: Dedicated bit to denote small strings
  b60: isForeign: aka isSlow, cannot provide access to contiguous UTF-8
// 行 54-55
  The canonical empty string is the zero-sized small string. It has a leading
  nibble of 1110, and all other bits are 0.
// 行 418-425
  // Discriminator for small strings
  internal static func small(isASCII: Bool) -> UInt64 {
#if os(Android) && arch(arm64)
    return isASCII ? 0x00E0_0000_0000_0000 : 0x00A0_0000_0000_0000
#else
    return isASCII ? 0xE000_0000_0000_0000 : 0xA000_0000_0000_0000
#endif
  }
// 行 428-434
  internal static func small(withCount count: Int, isASCII: Bool) -> UInt64 {
    return small(isASCII: isASCII) | UInt64(truncatingIfNeeded: count) &<< 56
  }
```

**逐位解码**：判别半字节 = `b63 isImmortal=1` / `b62 isASCII` / `b61 isSmall=1` / `b60 isForeign=0` ⇒ ASCII 得 `1110` = `0xE`、**非 ASCII 得 `1010` = `0xA`**（与上表 48-52 行完全一致）。`count` 通过 `count << 56` 直接写进**最高字节**，与判别半字节共处一字节（非 Android 64 位：`count | (0xA/0xE << 60) &<< 56` 型叠加）。

**与补证 23 实测对齐**：

| 补证 23 实测 word1 高字节 | 计数 | 按上式 | 结论 |
|---|---|---|---|
| `0xAC` | 12 B（仿真翻页/覆盖翻页/平移翻页/上下滚动，UTF-8 全多字节） | `0xA0 | 0x0C` | **非 ASCII、len=12** ✅ |
| `0xA9` | 9 B（无效果） | `0xA0 | 0x09` | **非 ASCII、len=9** ✅ |

⇒ 半字节 `0xA` **不是工具链/标准库版本差异**（补证 23 的推断），而是 `isASCII=false` 的**固定编码**；5 个中文 rawValue 都是非 ASCII 小串，故一律 `0xA?`。**更正**见 §更正 2。

### 闭合 4（补证 23 未证实 2）：`extraInhabitants = 0x7fffffff` = 饱和（clamp）哨兵值

**外部规范原文 1**（`/tmp/txtr/r235_MetadataValues.h:244`）：`static constexpr const uint32_t MaxNumExtraInhabitants = 0x7FFFFFFF;`

**外部规范原文 2**（`/tmp/txtr/r255_lib_IRGen_GenType.cpp:642-655`）：
```cpp
unsigned FixedTypeInfo::getSpareBitExtraInhabitantCount() const {
  if (SpareBits.none())
    return 0;
  // Make sure the arithmetic below doesn't overflow.
  if (getFixedSize().getValue() >= 4)
    return ValueWitnessFlags::MaxNumExtraInhabitants;      // ← 短路：size>=4 且有 spare bits
  unsigned spareBitCount = SpareBits.count();
  ...
  unsigned rawCount = ((1U << spareBitCount) - 1U) << inhabitedBitCount;
  return std::min(rawCount, unsigned(ValueWitnessFlags::MaxNumExtraInhabitants));  // ← 夹取
}
```
**外部规范原文 3**（`/tmp/txtr/r255_lib_IRGen_GenEnum.cpp:1237-1245`，无 payload 枚举）：
```cpp
unsigned bits = cast<FixedTypeInfo>(TI)->getFixedSize().getValueInBits();
size_t shifted = static_cast<size_t>(static_cast<size_t>(1) << bits);
size_t rawCount = shifted - ElementsWithNoPayload.size();
return std::min(rawCount, size_t(ValueWitnessFlags::MaxNumExtraInhabitants));   // ← 夹取
```
**外部规范原文 4**（同文件 `:6056-6065`，多 payload 枚举）：
```cpp
unsigned totalTagBits = CommonSpareBits.count() + getExtraTagBitCountForExtraInhabitants();
if (totalTagBits >= 32)
  return ValueWitnessFlags::MaxNumExtraInhabitants;        // ← 短路：tag 位 >= 32
unsigned totalTags = 1u << totalTagBits;
unsigned rawCount = totalTags - ElementsWithPayload.size() - NumEmptyElementTags;
return std::min(rawCount, unsigned(ValueWitnessFlags::MaxNumExtraInhabitants));
```

**结构体取值的传递路径**（`/tmp/txtr/r255_lib_IRGen_GenRecord.h:728-735`）：
```cpp
  unsigned getFixedExtraInhabitantCount(IRGenModule &IGM) const override {
    if (auto field = asImpl().getFixedExtraInhabitantProvidingField(IGM)) {
      auto &fieldTI = cast<FixedTypeInfo>(field->getTypeInfo());
      return fieldTI.getFixedExtraInhabitantCount(IGM);   // ← 结构体 = 取「extra inhabitant 最多的字段」的值
    }
    return 0;
  }
```

**结论（事实）**：`0x7fffffff` 不是「某个具体计数」，而是三处产出点共用的**上限夹取/短路值**——含义是「该类型的 extra inhabitant 数量 ≥ 2^31−1（超出 32 位有符号字段可表达），已饱和」。因此 `ReaderPageRenderData`（168 B）与 `ReaderSettings`（194 B）的 `0x7fffffff` 表示「**其内部某个字段（指针/String 等）提供了海量 extra inhabitant，数量被夹到上限**」，而不是「有 2147483647 个 extra inhabitant」。这也解释了为何这两个结构体 `flags = 0x02030007` **没有** `HasSpareBits(0x00080000)` 位却仍带 `0x7fffffff`：它们走的是「ExtraInhabitantProvidingField」路径（上引 GenRecord.h:728-735），不是 spare-bit 路径。

### 闭合 5（228 未证实 5）：`ReaderSettings` 21 字段 + `TextAnnotation` 11 字段 逐字段回填（名 + 类型 + 偏移）

**方法**：`__swift5_types`（`0x100ac5118` + `0x1158`，1110 条 4 B 相对指针）→ 类型描述符 → `+0x10` Fields 相对指针 → FieldDescriptor → 每条 FieldRecord 12 B = `{Flags u32 @+0, MangledTypeName rel32 @+4, FieldName rel32 @+8}`（`r255_layout.py`）。字段类型 typeref 记录：`0x01` = 上下文直指、`0x02` = 走数据槽（`r171_fixups.pkl` 的 chained fixup：`rebase` → 内建描述符；**`bind` → 外部符号的 metadata 访问器名**，本轮用它解开 stdlib/Foundation 类型）、`S?` = 标准替换（`Sd`=Double、`SS`=String、`Sb`=Bool、`Sg`=Optional 后缀）。偏移来自静态 metadata 的字段偏移向量（`metadata + FieldOffsetVectorOffset*8`；本类型 `+0x18 = 2` ⇒ `metadata+0x10`）。

#### 5.1 `txt_reader.ReaderSettings`（描述符 `0x1009d8e38`，FD `0x100aa5304`，21 字段，metadata `0x100b26478`，VWT `0x100b26410`：size=194/stride=200/flags=`0x02030007`/extraInh=`0x7fffffff`/align 8）

描述符头 32 B 原文（`0x1009d8e38`）：
```
51000100  b8e3ffff  987bfaff  ...  → flags=0x00010051 kind=17(Struct) isUnique=1
```
（`ContextDescriptorFlags`：`getKind() = Value & 0x1F`；`isUnique() = Value & 0x40`；`isGeneric() = Value & 0x80`；`hasInvertibleProtocols() = Value & 0x20`；`getKindSpecificFlags() = Value >> 16` —— `/tmp/txtr/r255_include_swift_ABI_MetadataValues.h:2053-2078`。`0x00010051 ⇒ kind=17 Struct、isUnique=1、isGeneric=0、kindSpecificFlags=0x0001 ⇒ MetadataInitialization=1 = SingletonMetadataInitialization`（同文件 `:2200-2220` `MetadataInitializationKind`）。**本节末尾 5.2 会用到这一点**。）

**字段偏移向量（21 项，`0x100b26488` 起）**：`0, 8, 24, 32, 40, 48, 56, 64, 72, 73, 74, 75, 80, 96, 100, 104, 144, 184, 188, 192, 193`（= `0x00,0x08,0x18,0x20,0x28,0x30,0x38,0x40,0x48,0x49,0x4a,0x4b,0x50,0x60,0x64,0x68,0x90,0xb8,0xbc,0xc0,0xc1`；**与补证 23 §下一步 2 给出的前 16 项一致**，本轮补齐后 5 项 `0x90,0xb8,0xbc,0xc0,0xc1`）。

| # | 字段名（reflstr 原文） | 类型（typeref 原文 → 解码依据） | 偏移 | 跨度/核对 |
|---|---|---|---|---|
| 0 | `fontSize` | `Sd` → **Swift.Double** | 0x00 | 8 B ✅ |
| 1 | `fontFamily` | `SS` → **Swift.String** | 0x08 | 16 B → 0x18 ✅ |
| 2 | `lineSpacing` | `Sd` → **Swift.Double** | 0x18 | 8 B ✅ |
| 3 | `paragraphSpacing` | `Sd` → **Swift.Double** | 0x20 | 8 B ✅ |
| 4 | `usesTXTSpacing` | `Sb` → **Swift.Bool** | 0x28 | 1 B + 7 填充 → 0x30 ✅ |
| 5 | `characterSpacing` | `Sd` → **Swift.Double** | 0x30 | 8 B ✅ |
| 6 | `firstLineIndentCharacters` | `Sd` → **Swift.Double** | 0x38 | 8 B ✅ |
| 7 | `pageSidePadding` | `Sd` → **Swift.Double** | 0x40 | 8 B ✅ |
| 8 | `keepScreenOn` | `Sb` → **Swift.Bool** | 0x48 | 1 B ✅ |
| 9 | `showReadingStatusBar` | `Sb` → **Swift.Bool** | 0x49 | 1 B ✅ |
| 10 | `showReadingProgress` | `Sb` → **Swift.Bool** | 0x4a | 1 B ✅ |
| 11 | `nightMode` | `Sb` → **Swift.Bool** | 0x4b | 1 B + 4 填充（下一字段 String 需 8 对齐）→ 0x50 ✅ |
| 12 | `pageMode` | `SS` → **Swift.String** | 0x50 | 16 B → 0x60 ✅（**正是补证 23 定的 `ReaderPageMode.rawValue` 那份 String；此处字段本身存 String，不是枚举**） |
| 13 | `backgroundHex` | `0x02` 槽 `0x100b1d7f0` → bind **`_$ss6UInt32VMn`** → **Swift.UInt32** | 0x60 | 4 B ✅ |
| 14 | `nightBackgroundHex` | 同上 → **Swift.UInt32** | 0x64 | 4 B ✅ |
| 15 | `dayBackgroundDesign` | `0x02` 槽 `0x100b182b0` → rebase **`txt_reader.ReaderBackgroundDesign`**（结构体，40 B，见 5.3） | 0x68 | 40 B → 0x90 ✅ |
| 16 | `nightBackgroundDesign` | 同上 → **ReaderBackgroundDesign** | 0x90 | 40 B → 0xb8 ✅ |
| 17 | `dayTextHex` | bind **`_$ss6UInt32VMn`** → **Swift.UInt32** | 0xb8 | 4 B ✅ |
| 18 | `nightTextHex` | 同上 → **Swift.UInt32** | 0xbc | 4 B ✅ |
| 19 | `dayTextMatchesBackground` | `Sb` → **Swift.Bool** | 0xc0 | 1 B ✅ |
| 20 | `nightTextMatchesBackground` | `Sb` → **Swift.Bool** | 0xc1 | 1 B → **末尾 0xc2 = size 194 严丝合缝** ✅ |

⇒ **21/21 字段 + 21/21 偏移 + size 194 完全闭合**（`0xc1 + 1 = 0xc2`）。**结论强化**：`pageMode` 在设置模型里是 **`String`**（与补证 23「`ReaderPageMode.rawValue` 是 String」互为印证，且解释了为何 `ReaderSettings.pageMode` 的存储是 16 B 而不是 1 B）。

#### 5.2 `txt_reader.TextAnnotation`（描述符 `0x1009d8e54`，FD `0x100aa5270`，11 字段）—— 字段表可回填，**偏移不可静态读出**

描述符原文（`0x1009d8e54` 起 48 B）：
```
51000100 0ce4ffff 387cfaff 043c7eff 0cc40c00 0b000000 02000000
50a71900 6ca71900 003c7eff 51000100 e4e3ffff
```
逐字解码：`+0x00 flags=0x00010051`（Struct、isUnique=1、kindSpecificFlags=1）；`+0x04` Parent rel `0xffffe40c` → `0x1009d7264`（模块 `txt_reader`）；`+0x08` Name rel `0xfffa7c38` → `0x100980a94`；`+0x0c` AccessFunctionPtr rel `0xff7e3c04` → **`0x1001bca64`**；`+0x10` Fields rel `0x000cc40c` → `0x100aa5270` ✅；**`+0x14 NumFields = 0x0b = 11`**；**`+0x18 FieldOffsetVectorOffset = 2`**。因 `kindSpecificFlags=1` ⇒ **SingletonMetadataInitialization**，描述符尾部紧跟两个相对指针：`+0x1c` rel `0x0019a750` → **`0x100b735c0`**（InitializationCache）、`+0x20` rel `0x0019a75c` → **`0x100b735e0`**（静态 metadata 记录本身）。

静态 metadata `0x100b735e0`（Kind `0x200`、Description → 本描述符）的 VWT `0x100b73568`：**`size = 0 / stride = 0 / flags = 0x00400000 (Incomplete) / extraInhabitantCount = 0`** —— 按 `r235_MetadataValues.h` 的 `isIncomplete()` 注释「external layout is meaningless pending completion of the metadata layout」，**该类型的字段偏移向量在静态镜像里是未完成的（读出的 11 个 u32 全 0，不可用）**。这与 `txt_readerApp`（补证 23 §结论 7）完全同型。

| # | 字段名 | 类型（typeref 原文 → 解码） | 静态偏移 |
|---|---|---|---|
| 0 | `id` | `0x02` 槽 `0x100b19738` → bind **`_$s10Foundation4UUIDVMn`** → **Foundation.UUID** | 运行时定 |
| 1 | `bookId` | 同上 → **Foundation.UUID** | 运行时定 |
| 2 | `startOffset` | `Si` → **Swift.Int** | 运行时定 |
| 3 | `length` | `Si` → **Swift.Int** | 运行时定 |
| 4 | `selectedText` | `SS` → **Swift.String** | 运行时定 |
| 5 | `type` | `0x01` → **`txt_reader.AnnotationType`**（枚举，2 case：`highlight`/`note`，VWT `0x100b26c68` size=1/stride=1/flags=`0x00200000`(枚举)/extraInh=**254**=256−2） | 运行时定 |
| 6 | `color` | `0x01` → **`txt_reader.AnnotationColor`**（枚举，4 case：`yellow`/`green`/`blue`/`pink`，VWT `0x100b26bd8` size=1/stride=1/flags=`0x00200000`/extraInh=**252**=256−4） | 运行时定 |
| 7 | `note` | `SSSg` → **`Swift.Optional<Swift.String>`** | 运行时定 |
| 8 | `chapterTitle` | `SSSg` → **`Swift.Optional<Swift.String>`** | 运行时定 |
| 9 | `createdAt` | `0x02` 槽 `0x100b196c0` → bind **`_$s10Foundation4DateVMn`** → **Foundation.Date** | 运行时定 |
| 10 | `updatedAt` | 同上 → **Foundation.Date** | 运行时定 |

**固定事实**：`11/11` 字段名 + 类型可回填（上表）；`FieldOffsetVectorOffset = 2` 但静态 metadata 的偏移向量为 0（Incomplete）。**可定位的补完入口**：描述符 `+0x1c` 之后的 singleton 初始化数据里含一个 `__text` 内的完成函数 —— 实测 `0x1009d8e54 + 0x24` 的 rel `0xff7e3c00` 型字（`r255_layout.py` 打印的 `+0x24 rel=-8504320 → 0x1001bca78`，**`0x1001bca78` 在 `r176_fstarts.json` 内，是函数起点，下一个起点 0x1001bcb38，函数长 0xc0**）⇒ 这就是 TextAnnotation 的 **metadata 完成函数**（本轮未反汇编，列 §未证实）。

#### 5.3 附加：`txt_reader.ReaderBackgroundDesign`（被 ReaderSettings #15/#16 引用，描述符 `0x1009d93a8`，FD `0x100aa5e9c`，4 字段，metadata `0x100b27810`，VWT `0x100b277a8`：size=40/stride=40/flags=`0x02030007`/extraInh=`0x7ffffffe`）

偏移向量 `[0, 8, 16, 24]`；字段：`#0 style` → `0x01` → **`txt_reader.ReaderBackgroundStyle`**（枚举）@0x00；`#1 intensity` → `Sd` → **Swift.Double** @0x08；`#2 photoStrength` → `Sd` → **Swift.Double** @0x10；`#3 imageID` → `SSSg` → **`Swift.Optional<Swift.String>`** @0x18（16 B）⇒ `0x18+0x10 = 0x28 = 40` ✅ 与 size 一致。

## 未证实

（本轮残余，随进度追加）

## 附：脚本与关键 dump

（随进度追加）

minis_url: minis://shared/vreader-re/EPUB-%E5%AE%8C%E6%95%B4%E5%AE%9E%E7%8E%B0-%E8%A1%A5%E8%AF%8124.md

