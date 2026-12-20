# EPUB 完整实现 · 补证48（第 414 轮 b 支）

目标：静页阅读（txt-reader 1.2.10，arm64）反汇编取证 —— **只做点名的 4 条**（补证47 §四 未证实 5 / 6 / 7 + 未证实 1–4 一行判定）。

素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（vaddr = 0x100000000 + fileoff）；`/tmp/txtr/full.asm`、`r176_fstarts.json`、`r358_binds.json`、`r171_fixups.pkl`、`r368_stubmap.json`、`r393a_mangling.rst`；源码副本 `/tmp/r380/swift_Metadata.h`（= `/tmp/r380/Metadata.h`）、`/tmp/r380/swift_MetadataValues.h`、`/tmp/txtr/r267_GenericContext.h`、`/tmp/txtr/r267_RelativePointer.h`、`/tmp/rt_dl/Metadata.cpp`、`/tmp/rt_dl/MetadataLookup.cpp`。本轮新脚本前缀 **`r414b_`**，全部在 `/tmp/txtr/`。

---

## 一、本轮点名条目结论（逐条）

### 1（主攻 · 未证实 5）`.body` 不透明类型的第 3 个泛型参数 —— **闭合**

**结论**：第 3 条泛型需求的 `Param` 字段（0x1009dbe30 的 `b0 e5 00 00`）解到 **0x1009ea3e0**，那里是裸 C 串 **`"qd__"`**，按 `r393a_mangling.rst:1089 / :1291` 解为 **`τ_1_0`（depth=1, idx=0）**；它的约束（0x1009dbe34 的 `c5 5b 15 00`）解到 **0x100B319F9 → 槽 0x100B319F8 → bind `_$s7SwiftUI4ViewMp`**（SwiftUI.**View** 协议）。

⇒ **`ReaderCatalogList.body` 的不透明类型描述符（OpaqueTypeDescriptor @ 0x1009dbe00）完整泛型签名**：

```
ReaderCatalogList<Item, Content>.body : some View
  OpaqueTypeDescriptor @0x1009dbe00  flags=0x000200c4（kind=4 OpaqueType, isGeneric=0x80, isUnique=0x40, kindSpecificFlags=0x0002）
  parent = 0x1009dbe04 rel −0x420 → 0x1009db9e4 = ReaderCatalogList
  NumParams=3  NumRequirements=3  NumKeyArguments=6  GenericContextFlags=0x0000
  params(1B/个，对齐 4B): 0x80, 0x80, 0x80   ← 3 个都带 hasKeyArgument(0x80)
  req0 flags=0x00000080 kind=0(Protocol) key=1  Param "x"   (0x100a78a64) = τ_0_0 : Identifiable (0x100b319b1→槽 0x100b319b0, bind _$ss12IdentifiableMp)
  req1 flags=0x00000080 kind=0(Protocol) key=1  Param "q_"  (0x100a4458e) = τ_0_1 : View         (0x100b319f9→槽 0x100b319f8, bind _$s7SwiftUI4ViewMp)
  req2 flags=0x00000080 kind=0(Protocol) key=1  Param "qd__"(0x1009ea3e0) = τ_1_0 : View         (0x100b319f9→槽 0x100b319f8, bind _$s7SwiftUI4ViewMp)
  尾部：nUnd=(flags>>16)=2 个 RelativeDirectPointer<const char>（下层类型实参 mangled name）
        0x1009dbe38 → 0x100a796cc（巨型 symbolic mangled name：ModifiedContent/View.onTapGesture/VStack/TupleView/HStack/Text/Spacer/ConditionalContent/… ）
        0x1009dbe3c → 0x100a7f710（symbolic reference 0x09 → 0x10040fc44）
```

**签名文本**：`<Item = τ_0_0, Content = τ_0_1, τ_1_0> where τ_0_0: Identifiable, τ_0_1: SwiftUI.View, τ_1_0: SwiftUI.View`。
**读法依据**：`GenericContext.h`（`/tmp/txtr/r267_GenericContext.h`）里 `TargetGenericContextDescriptorHeader{uint16 NumParams; uint16 NumRequirements; uint16 NumKeyArguments; GenericContextDescriptorFlags Flags;}` 共 8 B（0x1009dbe08..0x1009dbe0f = `03 00 03 00 06 00 00 00`）；`GenericParamDescriptor` 1 B/个（0x1009dbe10..0x1009dbe13 = `80 80 80 00`，`00` 是对齐填充）；`TargetGenericRequirementDescriptor` = `GenericRequirementFlags(4) + Param(4) + union(4)` = 12 B（`GenericContext.h:161-207`，与 r380 同）；`OpaqueTypeDescriptor` 尾部 = `RelativeDirectPointer<const char>[getNumUnderlyingTypeArguments()]`（`swift_Metadata.h:3410-3455`，count = `Flags.getKindSpecificFlags()` = 0x0002），再后接 `InvertibleProtocolSet`（仅当 `hasInvertibleProtocols`=0x20 位；这里 0）。整段 0x1009dbe00..0x1009dbe3f 共 0x40 B，恰好接到下一个同族描述符 0x1009dbe40 ⇒ **字节级自洽**。

**同族其余 3 个 OpaqueTypeDescriptor**（同段）：`0x1009dbe40`（NumParams=1, NumRequirements=1, NumKeyArguments=2，req `x : View`，parent → 0x1009d7264）、`0x1009dbe68`（1/1/2，req `x : View`，parent → 0x1009d7260）、`0x1009dbe90`（1/1/2，req `x : View`，parent → 0x1009d7260）。三者 `kindSpecificFlags` 也都是 2（各 2 个下层类型实参）。`txt_reader` 模块级 `some View`（非泛型）用的就是这些。

---

### 2（次攻 · 未证实 6）`__swift5_proto` 完整性 —— **闭合，且推翻补证47 的「只有 3 个 Identifiable 一致性」**

**结论**：`__swift5_proto`（0x100ac33d8，size 0x1d40 = **1872** 个 4B 相对记录）**1872/1872 全部是 protocol conformance descriptor**，**没有一条**「flags 形态不同 / 非一致性记录 / TypeRef 解不出」：

| 分类（r414b_proto2.py 全量 1872） | 条数 | 判据 |
|---|---|---|
| 一致性记录（conf 在 `__TEXT __const` 0x1009793e0..0x10099xxxx） | **1872** | `conf = rec + s32(rec)`，全部落在 `__const`（0x100979200..0x1009a8710） |
| 其中 conf < 0x100980000（= 旧 r404b_proto.py 被窗口过滤掉的 190 条） | **190**（0x1009793e0..0x10097fd88） | 旧窗口下界 0x100980000 卡掉，**不是**「解不出」 |
| 其中 Protocol 指针走「间接槽」 | 1872 全部（bit0=1 的 RelativeIndirectablePointer） | 槽里是 chained fixup |
| ↳ 槽由 `r358_binds.json` 解出符号名（外部协议，如 `_$sSQMp`/`_$s7SwiftUI4ViewMp`/`_$ss12IdentifiableMp`） | **1414** | bind 表 |
| ↳ 槽是 `rebase`（本镜像内本地协议，如 `Loggable`/`Closeable`），**必须**查 `r171_fixups.pkl` 才解得出 | **458** | `fix[0x100b23d68] = ('rebase', 4305316424)` |
| TypeRef 形态 `typerefkind`（flags bits 3..5） | 0=DirectTypeDescriptor **1795** / 1=Indirect **72** / 2=DirectObjCClassName **5** | `ConformanceFlags`（`swift_MetadataValues.h:773-777`） |
| Flags 结构位：retro(0x40)=124 / resilient(0x10000)=1306 / genwt(0x20000)=1330 / glactor(0x80000)=0 / ncond>0=10 / npacks>0=0 | — | 同上 |
| Flags 取值 Top: `0x30000`×1153、`0x0`×499、`0x300c0`×122、`0x8`×34、`0x30008`×28、`0x20000`×20 | — | flags=0x0 的 499 条全是「无 resilient/generic 表」的静态一致性（本地协议多，见 458） |

**Identifiable 一致性 = 43 条（不是 3 条）**，存在**字面 proto 字段 == 0x100b319b0** 的只有 3 条（idx 513 `ReaderScrollTextItem` / 528 `ReaderPageRenderData` / 529 `ReaderSearchPresentation`）——补证47 的「3 条」正是这样来的（**按槽地址精确匹配**），但同一个协议在其余 40 条里走的是**各自私有的协议引用槽**（槽 bind 符号同样 = `_$ss12IdentifiableMp`）：

```
槽复用统计（Identifiable 43 条）：0x100b27598 ×12, 0x100b35c60 ×9, 0x100b22400 ×3, 0x100b2c4f0 ×3,
                                  0x100b319b0 ×3, 0x100b1f668 ×2, 其余 1 条/槽
按符号名归并：_$ss12IdentifiableMp = 43 条 ；_$s7SwiftUI4ViewMp = 108 条（槽 0x100b319f8 ×30 + 0x100b2aa48 ×14 + 0x100b2c588 ×13 + 0x100b2cf98 ×13 + …）
全协议 Top：_$sSQMp 333 / _$sSHMp 244 / _$s7SwiftUI4ViewMp 108 / _$ss5ErrorMp 82 / _$sSYMp 78 / local:Loggable 46 / local:Closeable 45 / _$ss12IdentifiableMp 43
```

**43 个 Identifiable 类型全表**（`r414b_proto2.txt` 逐条）：AccessibilityDisplayStatement, AccessibilitySummary, AdditionalInformation, AppAppearance, AppLanguage, ArchivedReadingBook, BackgroundCropPhoto, Book, BookNoteGroup, BookShareOption, BookShareRequest, BookTextSearchResult, Bookmark, Conformance, DailyReadingSummary, DayCell, EPUBNoteRequest, EPUBTextAnnotation, EbookBookmark, EbookCatalogEntry, EbookSearchMatch, EbookSection, Hazards, Legal, MainTab, Navigation, PendingDuplicateBatch, PendingTXTEdit, ReaderBackgroundStyle, ReaderFontFamily, ReaderMarkTab, ReaderPageMode, ReaderPageRenderData, ReaderScrollTextItem, ReaderSearchPresentation, ReadingSessionRecord, RecordsSection, RichContent, StoredBookModel, TextAnnotation, **TextBlock**, TextEditHistoryItem, WaysOfReading。

**⚠ 直接后果**：**`TextBlock` conform `Identifiable`**（idx 209，`conf=0x100980e00`，proto 槽 `0x100b27598` → bind `_$ss12IdentifiableMp`，`flags=0x30000`）。补证47 里「TextBlock 4 条一致性里没 Identifiable（0x100b27621/631/641/599）」是**读漏**：第 4 条就是它（0x100b27599 = 槽 0x100b27598 的间接位）。⇒ 补证47「`TextBlock` 不許当 `Item`」的排除理由**不成立**，`ReaderCatalogPanel.blocks: [TextBlock]` 与 `ReaderCatalogList.items: [Item]` **可以直通**。

---

### 3（次攻 · 未证实 7）`0x10098df5c` 起的 GenericWitnessTable 逐条解码 —— **闭合（并否定「2 字节相对字段」假设）**

`ReaderCatalogList: View` 一致性描述符 `0x10098df54`（`__swift5_proto` 第 557 项，rec @0x100ac3c8c）：

```
0x10098df54 Protocol   rel +0x1a3aa5 (indirect) → slot 0x100B319F8 = bind _$s7SwiftUI4ViewMp (View)
0x10098df58 TypeRef    rel +0x4da8c            → 0x1009DB9E4 = ReaderCatalogList (flags 0xd1)
0x10098df5c WTPattern  rel +0x0                → 0x10098df5c（= 自身；且 WitnessTableSizeInWords=0，运行期不拷贝任何 pattern 项）
0x10098df60 Flags      = 0x00030000  → typerefkind=0(DirectTypeDescriptor), retro=0, ncond=0,
                                       hasResilientWitnesses=1(0x10000), hasGenericWitnessTable=1(0x20000), npacks=0
--- trailing（顺序按 swift_Metadata.h:2824-2840 的 TrailingObjects 列表）---
0x10098df64 ResilientWitnessesHeader：NumWitnesses = 6                     (uint32)
0x10098df68..0x10098df97  6 × TargetResilientWitness (8B：Requirement(4,间接位) + Impl/FuncImpl(4))
0x10098df98 GenericWitnessTable (12B)：
  +0  uint16 WitnessTableSizeInWords                     = 0
  +2  uint16 PrivateSizeInWordsAndRequiresInstantiation   = 0x0001 → privateWords=0，requiresInstantiation=1
  +4  TargetCompactFunctionPointer Instantiator           = 0x00000000（nullable ⇒ 空）
  +8  RelativeDirectPointer<PrivateDataType> PrivateData  = +0x232550 → 0x100BC04F0（__DATA __bss，4-word 私有缓存）
--- 直到下一个一致性描述符 0x10098dfa4（Protocol rel +0x1a3a55 → 槽 0x100B319F8，View）---
```

**6 条 ResilientWitness 逐条**（Requirement 全用同一个相对值 `+0x1a3a98`，随字段地址步进 8 → 槽 0x100b31a00/08/10/18/20/28，依次是 View 协议的 6 条 requirement）：

| # | 字段 | Requirement 槽 | 槽 bind 符号 | Impl 相对值 → 目标 |
|---|---|---|---|---|
| 0 | 0x10098df68 | 0x100b31a00 | `_$s7SwiftUI4ViewP4BodyAC_AaBTn` | +0xeb759 → 0x100a796c5（__swift5_typeref；按 symbolic ref `\x07` 解到 0x100409dec = fstart ✔） |
| 1 | 0x10098df70 | 0x100b31a08 | `_$s4Body7SwiftUI4ViewPTl` | +0xeb759 → 0x100a796cd（落在 undArg0 串内部 ⇒ 解不通，见 §四-6） |
| 2 | 0x10098df78 | 0x100b31a10 | `_$s7SwiftUI4ViewP05_makeC04view6inputs…Tq` | −0x8c785c → 0x1000c6720（__text fstart） |
| 3 | 0x10098df80 | 0x100b31a18 | `_$s7SwiftUI4ViewP05_makeC4List4view6inputs…Tq` | −0x8c7860 → 0x1000c6724（__text fstart） |
| 4 | 0x10098df88 | 0x100b31a20 | `_$s7SwiftUI4ViewP14_viewListCount6inputs…Tq` | −0x8c7bdc → 0x1000c63b0（__text fstart） |
| 5 | 0x10098df90 | 0x100b31a28 | `_$s7SwiftUI4ViewP4body4BodyQzvgTq` | −0x5dd918 → 0x1003b067c（__text fstart） |

⇒ **`ReaderCatalogList: View` 的见证表 pattern 静态形态闭合**：静态表 0 项（全由 resilient witness 补），6 条 resilient witness 一一对上 View 的 6 条 requirement（Body associated type、Body descriptor、_makeView、_makeList、_viewListCount、body），要求 instantiate（`requiresInstantiation=1`、`Instantiator=null`、`PrivateData` 指向 __bss 缓存）。

**关于「2 字节相对字段」**：`r414b_gwt.py` 里实现了 `rel16(field, base, 'table'|'entry')`（以表首 / 以表项自身为基准两种），对 `g+4 / g+8` 实际跑过：`raw16=0x0`（Instantiator）与 `raw16=0x2550`（PrivateData 低 16 位），两种基准都得不出有意义目标。**实测结论**：`TargetGenericWitnessTable`（及 resilients 表）里**没有 2 字节相对字段**；2 字节字段只有 `WitnessTableSizeInWords` / `PrivateSizeInWordsAndRequiresInstantiation` 这种**计数**（`swift_Metadata.h:2679-2717`），所有相对指针都是 **4 字节、基准 = 字段自身地址、bit0=1 表间接**（`r267_RelativePointer.h:235-310` `RelativeIndirectablePointer::get()`）。

---

### 4（一行判定 · 未证实 1–4）

1. **`Item` 取 43 个 Identifiable 候选中的哪一个 ⇒ FOV 0x108 还是 0x110**：**静态不可证**，判据 = lldb 断点 `0x100401edc`（`bl` 站点）读 `x1` 指向的 4 word key-args 的 `word0`（= Item 元数据），或运行期看 `ReaderCatalogPanel.body` 是否 `ReaderCatalogList<TextBlock, …>`。本轮仅把「3 候选」更正为「43 候选」，且 **TextBlock（id: UUID）现在是合法候选**（与 Panel.blocks 直通）。
2. **`ReaderCatalogPanel` → `ReaderCatalogList` 映射**：**静态不可证（但排除理由已被本轮撤销）**，判据 = 同上运行期证据；`TextBlock` 已证 conform Identifiable（§一-2），故 `blocks: [TextBlock] → items: [Item]` 可直通，不需要中间映射。
3. **`Optional<UUID> = 17 B` 本地直读**：**静态不可读**（无 libswiftCore/Foundation dylib，且 `__swift5_types` 里含 `UUID?` 的类型全 mi=1 lazy metadata，无静态 FOV）；判据 = `Foundation.UUID` 的 VWT（+0x40 size / +0x48 stride）或 `MemoryLayout<UUID?>.size`。
4. **`Content` 的具体 View 类型**：**静态不可证**，判据 = 同 1（`word1` = Content 元数据）；形状最见 `ReaderCatalogItemRow`（`0x1009db9c8`，8 字段），但其访问器 `0x100400ca0` 仍 0 调用。

---

## 二、证据（地址 / 字节原文 / 中文解释）

### 2.1 条目 1（`.body` 不透明类型第 3 参数）

**（a）OpaqueTypeDescriptor 头（0x1009dbe00..0x1009dbe0f）**

```
0x1009dbe00: c4 00 02 00   e0 fb ff ff   03 00 03 00   06 00 00 00
             └ flags        └ Parent      └ NumParams=3 └ NumKeyArgs=6
               =0x000200c4    rel −0x420      NumReq=3
               kind=4(OpaqueType) → 0x1009dbe04−0x420=0x1009db9e4 (ReaderCatalogList)
               isGeneric(0x80)=1, isUnique(0x40)=1, hasInvertibleProtocols(0x20)=0
               kindSpecificFlags = flags>>16 = 0x0002 = getNumUnderlyingTypeArguments() = 2
```
字节原文（`r414b_rd.py 0x1009dbdf0 0xb0`）：`c4 00 02 00 e0 fb ff ff 03 00 03 00 06 00 00 00 | 80 80 80 00 | 80 00 00 00 4c cc 09 00 95 5b 15 00 | 80 00 00 00 6a 87 06 00 d1 5b 15 00 | 80 00 00 00 b0 e5 00 00 c5 5b 15 00 | 94 d8 09 00 d4 38 0a 00 | c4 00 02 00 …`

**（b）3 条需求（每条 12 B = Flags(4)+Param(4)+union(4)）**

| # | 字段地址 | Flags | Param 字段 | → 名字 | union 字段 | → 目标 |
|---|---|---|---|---|---|---|
| 0 | 0x1009dbe14 | `80 00 00 00` = 0x80 → kind=0 Protocol, hasKeyArgument=1 | 0x1009dbe18 `4c cc 09 00` = +0x9cc4c | 0x100a78a64 = **`"x"`** | 0x1009dbe1c `95 5b 15 00` = +0x155b95 | 0x100B319B1（间接位）→ 槽 0x100B319B0 = bind `_$ss12IdentifiableMp` |
| 1 | 0x1009dbe20 | `80 00 00 00` | 0x1009dbe24 `6a 87 06 00` = +0x6876a | 0x100a4458e = **`"q_"`** | 0x1009dbe28 `d1 5b 15 00` = +0x155bd1 | 0x100B319F9 → 槽 0x100B319F8 = bind `_$s7SwiftUI4ViewMp` |
| 2 | **0x1009dbe2c** | `80 00 00 00` | **0x1009dbe30 `b0 e5 00 00` = +0xe5b0** | **0x1009ea3e0 = `"qd__"`** | 0x1009dbe34 `c5 5b 15 00` = +0x155bc5 | 0x100B319F9 → 槽 0x100B319F8 = bind `_$s7SwiftUI4ViewMp` |

- 0x1009dbe30 相对值验算：`0x1009dbe30 + 0xe5b0 = 0x1009EA3E0`；该处正是 `__swift5_typeref` 段首（`r404b_descs.py sections`：`__swift5_typeref 0x1009ea3e0 0xa8450`），字节 `71 64 5f 5f 00 00 71 64 30 5f 5f 00` = `"qd__\0\0qd0__\0"` ⇒ 名字 = **`qd__`**（紧随其后是另一个泛参名 `qd0__`，同段落排布）。
- 名字语法（`r393a_mangling.rst`）：`:798 type ::= 'q' GENERIC-PARAM-INDEX`；`:1089 GENERIC-PARAM-INDEX ::= 'd' INDEX INDEX // depth = M+1, idx = N`；`:1291 INDEX ::= '_' // 0` ⇒ **`qd__` = depth 1, idx 0 = `τ_1_0`**。（对照 `x` = `:797` depth 0 idx 0 = τ_0_0 = Item；`q_` = `q`+INDEX(`_`=0) = `:1088` depth 0 idx N+1 = 1 = τ_0_1 = Content。）
- 约束语法：`GenericRequirementKind : Protocol = 0`（`swift_MetadataValues.h:2298`），`hasKeyArgument` = `Value & 0x80`（`:2343-2345`）⇒ Flags=0x80 就是「Protocol 需求，带 key 参数」。
- key 参数计数自洽：`NumKeyArguments = 6 = 3 个带 0x80 位的 param（τ_0_0, τ_0_1, τ_1_0 的元数据）+ 3 条带 0x80 位的 Protocol 需求的见证表`，与 `GenericContext.h:46-66` 的注释（key 区顺序：params 的 metadata 先、requirements 的 witness table 后）完全吻合。

**（c）为什么这个第 3 参数是 `τ_1_0`（而不是第 3 个父泛参）**

`ReaderCatalogList` 自身只有 2 个泛参（补证46/47：NumParams=2）。不透明类型描述符的 `NumParams = 父泛参数 + 1`：多出来的那一个就是 Swift 给 `some View` 的**合成参数**（depth=1, idx=0），把「opaque type 自身」也当成一个受约束的泛参来表达 ⇒ 这里它带 `: View` 约束，正是 `some View` 的语法含义。所以 `.body` 的返回类型不是「别的第 3 个类型参数」，而是 `τ_1_0 : View`。

**（d）尾部 2 个下层类型实参（bonus，补证47 未做）**

```
0x1009dbe38: 94 d8 09 00 → +0x9d894 → 0x100a796cc（__swift5_typeref）
0x1009dbe3c: d4 38 0a 00 → +0xa38d4 → 0x100a7f710（__swift5_typeref）
```
`r414b_opaque.py` 按 `r393a_mangling.rst:50-110` 的 symbolic-reference 语法（`[0x01..0x17]` + 4B 相对偏移，基准 = 偏移字段自身地址；0xFF = 对齐填充；`0x01`/`0x02` = 直指/间指 context descriptor）解 undArg0 @0x100a796cc，得到一条巨型 mangled type name，其中 symbolic 引用逐条落到（槽 bind 名）：`ModifiedContent`、`View.onTapGesture(count:perform:)`、`VStack`、`TupleView`、`HStack`、`Text`、`Spacer`、`_ConditionalContent`、`_FlexFrameLayout`、`_PaddingLayout`、`ScrollViewReader`、`View.onChange(of:initial:)`、`ScrollView`、`LazyVStack`、`ForEach`（`ySayxG2ID` 段内含 `x`=τ_0_0）、`Identifiable`、`IDView`（`yq_AUGGG` 段内含 `q_`=τ_0_1）、`_BackgroundModifier`、`GeometryReader`、`Color`、`_PreferenceWritingModifier`、`_FrameLayout`、`_PreferenceActionModifier`、`_AppearanceActionModifier`、`_InsettableBackgroundShapeModifier`、`RoundedRectangle`、`AccessibilityAttachmentModifier`，以及 1 处 `sym01` 直指本镜像类型 `ReaderCatalogContentHeightKey`（0x1009dbd24）。⇒ **`.body` 的实际实现返回的是这些 SwiftUI 视图嵌套的组合体，并引用了两个父泛参 x / q_**。
`undArg1` @0x100a7f710 = `ff 09 32 05 99 ff 00 00`：0xFF 填充 + `sym09`（metadata-access-function）→ 0x10040fc44。

### 2.2 条目 2（`__swift5_proto` 完整性）证据

- 段表（`r404b_descs.py sections`）：`__swift5_proto 0x100ac33d8 0x1d40` ⇒ 4B 记录数 = 0x1d40/4 = **1872**。
- 逐条记录 = 4B 相对指针（`conf = rec + s32(rec)`）；全部 1872 条落 `__const`（0x100979200..0x1009a8710）；其中最低 0x1009793e0、最高的 190 条（<0x100980000）正是旧脚本被窗口卡掉的。
- 旧脚本（补证47 `r404b_proto.py`）的**三重漏检**：① 窗口 `0x100980000 <= c < 0x100ad0000` 挡掉 190 条；② 只认 `proto == 0x100b319b1` 这一个槽（实测字面等于 0x100b319b0 的只有 3 条；108 条 View 里也只有 30 条用共享槽 0x100b319f8）；③ 间接槽只查 `r358_binds.json`，本地协议的 458 条（`rebase`）全判为「解不出」。
- 本轮修正：`r414b_proto2.py` 先 `ptr4()` 判 bit0（间接位），再 `r358_binds` → 回退 `r171_fixups['fix']` 的 `('bind',ord,sym)` / `('rebase',target)` 两级解析 ⇒ 1872/1872 全解。（`fix[0x100b23d68]=('rebase',4305316424)`、`fix[0x100b27598]=('bind',2219,'_$ss12IdentifiableMp')`、`fix[0x100b319f8]=('bind',2763,'_$s7SwiftUI4ViewMp')`。）
- 抽样原始字节（TextBlock 的 4 条一致性，conf 0x100980d88/0x100980db0/0x100980dd8/0x100980e00，每条 16B + 紧随 4B 的 witness table 指针）：

```
0x10098df.. 见 §2.1（ReaderCatalogList:View）
TextBlock 第 4 条（Identifiable） conf=0x100980e00:
   Protocol  rel → 槽 0x100b27598 (bind _$ss12IdentifiableMp)
   TypeRef   rel → 0x1009d8ecc = TextBlock (flags=0x10051, nf=9, mi=1)
   WTPattern 0x100980e08, flags=0x30000 (hasResilientWitnesses|hasGenericWitnessTable)
TextBlock 第 1..3 条：proto 槽 0x100b27620/630/640 = _$sSQMp / _$sSEMp / _$sSeMp (Equatable/Error/Codable)
```

### 2.3 条目 3（GenericWitnessTable）证据

- `swift_Metadata.h:2679-2717` `TargetGenericWitnessTable{uint16 WitnessTableSizeInWords; uint16 WitnessTablePrivateSizeInWordsAndRequiresInstantiation; TargetCompactFunctionPointer Instantiator; RelativeDirectPointer<PrivateDataType> PrivateData;}` = 12 B，与 0x10098df98 的 12 B 逐字段吻合（`00 00 | 01 00 | 00 00 00 00 | 50 25 23 00`）。
- `swift_Metadata.h:2824-2840` TrailingObjects 顺序 + `:3044-3052` `numTrailingObjects` 决定 trailing 布局：retro 0 → 无相对 context 指针；ncond 0、npacks 0 → 无条件需求；`hasResilientWitnesses` → `ResilientWitnessesHeader`(uint32 NumWitnesses) + N×`TargetResilientWitness`；`hasGenericWitnessTable` → 1×`TargetGenericWitnessTable`。我们走完 0x10098df64..0x10098dfa3 正好落在下一条一致性 0x10098dfa4 ⇒ 布局闭环。
- `TargetResilientWitness = { TargetRelativeProtocolRequirementPointer Requirement; union { TargetRelativeDirectPointer<void> Impl; TargetCompactFunctionPointer<void> FuncImpl; } }`（`swift_Metadata.h:2612-2628`），8 B ✔（6×8 = 0x30，0x10098df68..0x10098df97）。
- 运行期语义（`/tmp/rt_dl/Metadata.cpp:6298-6395 instantiateWitnessTable`）：`numPatternWitnesses = genericTable->WitnessTableSizeInWords`（=0，此处不拷贝任何 pattern 项）、`privateSizeInWords = getWitnessTablePrivateSizeInWords()>>1`（=0）、`initializeResilientWitnessTable(...)` 用 6 条 resilient witness 填、`if (!genericTable->Instantiator.isNull())` 调 Instantiator（此处为空）。`PrivateData` 被 `getCache(gen)` 当成 `LazyGenericWitnessTableCache*`（`Metadata.cpp:6067-6078`，`PrivateDataType = void*[NumGenericMetadataPrivateDataWords]`）⇒ 0x100BC04F0 必须在可写段（__bss ✔）。

---

## 三、更正

1. **补证47 §2.1.4「本镜像只有 3 个 `Identifiable` 一致性（`ReaderScrollTextItem`/`ReaderPageRenderData`/`ReaderSearchPresentation`）」→ 更正为 43 条**（全表见 §一-2）。根因：`r404b_proto.py` 按「协议槽地址」精确匹配（旧表里写作 `proto=0x100b319b1`；本轮实测字面 `proto==0x100b319b1` 命中 **0** 条、`proto==0x100b319b0` 命中 **3** 条），只覆盖「共用协议引用槽 0x100b319b0」的 3 条；其余 40 条每条各有私有槽（0x100b27598×12、0x100b35c60×9、0x100b22400×3 …），槽里 bind 的仍是同一个 `_$ss12IdentifiableMp`。⇒ 补证47 §三-4/§四-1 的「`Item` 只能落在这 3 个里」「档 C 作废」两条**前提作废**。
2. **补证47 §2.1.4「`TextBlock` 只有 4 条一致性（`0x100b27621/631/641/599`），都不是 Identifiable」→ 更正：第 4 条就是 Identifiable**（conf 0x100980e00，间接位后槽 0x100b27598 → bind `_$ss12IdentifiableMp`；前 3 条是 Equatable/Error/Codable）。补证47 把槽地址 `0x100b27599` 当成「未知协议」漏掉了。
3. **补证47 §四-2「`TextBlock` 不 conform Identifiable ⇒ 中间必有一次 `TextBlock→Item` 映射」→ 撤销**：映射缺口不存在，`ReaderCatalogPanel.blocks:[TextBlock]` 可直接喂 `ReaderCatalogList.items:[Item]`（`Item` 是否真取 `TextBlock` 仍属运行期未证实）。
4. **补证47 §四-6「`__swift5_proto` 1872 项中 190 条解不出（flags 形态不同/非一致性记录）」→ 更正为：1872/1872 全是一致性记录**；190 条只是 conf 落在 0x1009793e0..0x10097fd88 的 `__const` 低区（旧窗口下界 0x100980000 卡掉）；另有 458 条协议槽是本地协议 `rebase`（需 `r171_fixups.pkl`）。⇒ 「本镜像 proto=X 有 N 条」这种计数**必须按槽 bind 符号名归并**，不能按槽地址。
5. **补证47 §2.1.6 的 `0x1009dbe04` 定位**：那其实是 `OpaqueTypeDescriptor` 的 **Parent 字段**（`e0 fb ff ff`= −0x420），descriptor 起点/Flags 在 **0x1009dbe00**（`c4 00 02 00`）。补证47 把「flags=0x000200c4」与「0x1009dbe04」写在一起是错位（flags 在 −4）。
6. **补证47 §四-7「需另写真 2/4 B 解码器」→ 本轮结论：不需要 2 字节相对字段**。`TargetGenericWitnessTable` / `TargetResilientWitness` 的所有相对字段都是 4 字节（`RelativeDirectPointer` int32，基准 = 字段自身地址，bit0=1 表间接）；仅有的 u16 字段是计数（`WitnessTableSizeInWords`、`PrivateSizeInWordsAndRequiresInstantiation`）。`r414b_gwt.py` 仍实现了 `rel16(field, base, 'table'|'entry')` 并跑了两种基准，实测都不产生有效目标（§一-3）。
7. **补证47 §三-4「档 C（size 0x100）作废」→ 需回撤一半**：43 个候选里 `Item.ID` 类型**尚未逐一实测**；若 `Item.ID` 是 `Int` 类（9 B）则 `Optional<Item.ID>`=9 → `alignUp(8+9,8)=0x18`，与 String 档同值（仍 0x108）；只有 UUID（17 B）才推到 0x110。故 **FOV 仍只有 0x108 / 0x110 两档**（此结论保留），但「档 A/B 的候选取值范围」由 3 个扩为 43 个，且 `TextBlock`（id: UUID）⇒ 若 `Item=TextBlock` 则 **FOV = 0x110 = [0x00,0x08,0x20,0xe8,0xf0,0x100]**。

---

## 四、未证实 / 待验证

1. **`Item` 最终取 43 候选里的哪一个（⇒ FOV 0x108 还是 0x110）**：静态不可证（无具体实例化点、14 个 `bl 0x100401edc` 站点全转发、`ReaderCatalogPanel`/`ReaderCatalogItemRow` 访问器 0 调用）。判据 = lldb `0x100401edc` 断点读 `x1`→4 word（word0=Item 元数据、word1=Content 元数据），或更高版本二进制里出现真宿主。**倾向（仍非结论）**：`TextBlock`（id: UUID，且与 Panel.blocks 直通）⇒ 0x110 档。
2. **`ReaderCatalogPanel` → `ReaderCatalogList` 的驱动关系**：形状对位已无障碍（§三-3），但「谁 new 了 `ReaderCatalogList`」仍需运行期；判据同上。
3. **`Optional<UUID>` = 17 B 本地直读**：无 Foundation dylib / 含 `UUID?` 的类型全 mi=1 ⇒ 无静态 FOV；判据 = `Foundation.UUID` 的 VWT（+0x40/+0x48）或 `MemoryLayout<UUID?>.size`。
4. **`Content` 的具体 View 类型**：随 `word1`；形状候选 `ReaderCatalogItemRow`（0x1009db9c8，8 字段，访问器 0x100400ca0 仍 0 调用）。
5. **`undArg1` 的目标 0x10040fc44（`sym09` metadata-access-function）**：尚未核该函数属于哪个局部类型（可能是 `.body` 里 `some` 的第二个不透明声明）。
6. **resilient witness #0/#1 的 `Impl` 语义**：`Impl[0]=0x100a796c5` 可按 `r393a_mangling.rst:102` 的 kind `0x07`（associated-conformance-access-function）解到 0x100409dec（`r176_fstarts` 命中 ✔）；`Impl[1]=0x100a796cd` 落在 undArg0 符号串（起点 0x100a796cc）内部，按 `0x0A/0x0B` 解会溢出映像 ⇒ **解不通**，待验证（是否 `FuncImpl`/`TargetCompactFunctionPointer` 语义、或该字段对这两条另有编码）。判据 = lldb 断 `initializeResilientWitnessTable` 看这两条的 `getWitness()` 结果。
7. **`ReaderCatalogList` 一族是否仍为 dead code**：本轮未复核（沿补证47 §三-8）；但 43 条 Identifiable 与 108 条 View 的新计数说明**任何「按槽地址计数」的旧结论都要重算**，建议后续把 §一-2 的归并法（按 bind 符号名）回灌到所有 `__swift5_proto` 相关结论。

---

## 五、本轮新脚本清单（前缀 `r414b_`，全部在 `/tmp/txtr/`）

| 脚本 | 用途 | 本轮产出 |
|---|---|---|
| `r414b_rd.py <addr_hex> <len_dec|0xhex>` | 带地址的原始字节窗口 dump（直读二进制，修 `int(...,0)` 长度解析） | §2.1 的 0x1009dbdf0 / 0x100a796c0 / 0x10098df40 / 0x1009ea3e0 等原始字节 |
| `r414b_opaque.py [addr…]` | 枚举/解析 `OpaqueTypeDescriptor`：flags→kind/isGeneric/isUnique/nUnd，generic header（NumParams/NumRequirements/NumKeyArguments/Flags），1B/参 的 params（4B 对齐），12B requirements（Flags/Param/Protocol），尾部 `RelativeDirectPointer<const char>[nUnd]`；并带 **symbolic mangled name 解码器**（`[0x01..0x17]`+4B 相对，基准=偏移字段自身；`0xFF` 填充；间接槽查 `r358_binds.json`） | §2.1 全表（0x1009dbe00/40/68/90 四个 descriptor）+ undArg0 的 SwiftUI 类型链 |
| `r414b_gwt.py <conf_desc_hex>…` | 一致性描述符逐字段 + trailing 全走查（retro ctx / 条件需求 / pack shape / ResilientWitnessesHeader + N×ResilientWitness / GenericWitnessTable / GlobalActor），含 4B 相对指针（bit0=间接）与 **rel16 双基准解码器**（table / entry） | §一-3 / §2.3 的 `0x10098df54` 完整解码（6 条 resilient witness + GenericWitnessTable 12B） |
| `r414b_proto2.py` | `__swift5_proto`(0x100ac33d8,0x1d40) 1872 条全量一致性验证；`ptr4` 两级解析（`r358_binds` → `r171_fixups['fix']` 的 bind/rebase）；按协议符号归并计数；逐条输出 `/tmp/txtr/r414b_proto2.txt` | §一-2 / §2.2：1872/1872 全解、43 条 Identifiable、108 条 View、458 条本地协议 |

**复用未改**：`r404b_descs.py sections`（段表）、`r404b_proto.py`（对照旧结果）、`r404b_optstr2.py 0x1009d8ecc`（读 TextBlock 字段：`[0] id <SR2 _$s10Foundation4UUIDVMn>`）、`r176_fstarts.json`（fstart 判定）、`r358_binds.json`、`r171_fixups.pkl`。

**源码引用（本轮新）**：`/tmp/txtr/r267_GenericContext.h:37-100`（`TargetGenericContextDescriptorHeader`：NumParams/NumRequirements/NumKeyArguments/Flags 及 key 区顺序注释）、`:161-207`（`TargetGenericRequirementDescriptor`：Flags/Param/union）、`:496-560` / `:660-760`（`TrailingGenericContextObjects` 尾随对象顺序与 `numTrailingObjects`）；`/tmp/txtr/r267_RelativePointer.h:235-310`（`RelativeIndirectablePointer::get()`：`offset & ~1`、bit0=间接）；`/tmp/r380/swift_Metadata.h:2679-2717`（`TargetGenericWitnessTable`）、`:2612-2665`（`TargetResilientWitness`/Header）、`:2824-2840` + `:3044-3052`（一致性描述符 trailing 顺序/计数）、`:3403-3470`（`TargetOpaqueTypeDescriptor`：kindSpecificFlags = 下层类型实参数）；`/tmp/r380/swift_MetadataValues.h:749-870`（ConformanceFlags 位）、`:2296-2357`（`GenericRequirementKind::Protocol=0` / `GenericRequirementFlags::hasKeyArgument=0x80`）；`/tmp/rt_dl/Metadata.cpp:6067-6078`（`PrivateData` → `LazyGenericWitnessTableCache`）、`:6298-6395`（`instantiateWitnessTable`）；`/tmp/rt_dl/MetadataLookup.cpp:85-215`（symbolic reference 解析）、`:1855-1875`（`getUnderlyingTypeArgument(ordinal)` → `swift_getTypeByMangledName`）；`/tmp/txtr/r393a_mangling.rst:50-110`（symbolic-reference 语法）、`:797-798`、`:1087-1091`、`:1291-1292`（GENERIC-PARAM-INDEX / INDEX）。

**纪律**：只做点名 4 条；未改 `进度.md`，未联网，未碰 `/tmp/vr-tools`；未做 TXT/PDF/签名/安装等无关领域。
