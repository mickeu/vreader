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

## 未证实

（本轮残余，随进度追加）

## 附：脚本与关键 dump

（随进度追加）

minis_url: minis://shared/vreader-re/EPUB-%E5%AE%8C%E6%95%B4%E5%AE%9E%E7%8E%B0-%E8%A1%A5%E8%AF%8124.md

