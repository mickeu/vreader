# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证21

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（上界 `0x100977344`，漏 `ret`=`0xd65f03c0`，已用 `r308_raw.py` 回补）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。
承接：`TXT-阅读宿主结构-补证20.md` §四 未证实 1/3/4/5/6。本轮脚本前缀 `r398c_`，全部放 `/tmp/txtr/`。

> 状态：**第 398 轮 · 进行中（草稿已落盘，逐节 file_edit 追加）**
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证21.md`
> 范围：4 条点名条目（1 6 条非 0x42 的 kind=2 记录；2 未命中 P33 集合的 89 个类型；3 353 处 `_swift_dynamicCast` 是否投向 Hashable；4 146/629/628 计数复核 + Anonymous `isUnique` 运行时消费）

## 一、结论汇总

| # | 点名条目（补证20 §四） | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | 6 条非 0x42 的 kind=2 记录（§四-3） | **闭合** | **2 个 0xC2 是真 Anonymous（isGeneric，带 0x18 B 泛型签名，子类型在 +0x20）**：`0x1009dac00`→`DailyMonthStatsView<T: View>`（Struct flags 0xd1）、`0x1009e85f0`→`ObfuscationAlgorithm`（Protocol flags 0x10043）；**4 个 0x02 全是假阳性**（`0x1009dc91c`/`0x1009e1674`/`0x1009e7c7c`/`0x1009e8c58`）= 前一条 0x1C 类型描述符的**第 7 字**（Struct 的 `FieldOffsetVectorOffset=2` / Enum 的 `NumEmptyCases=2`），恰好紧跟一个 Module 描述符 ⇒ `Parent rel32=0` 落到 `+4` 即 Module 起点 |
| 2 | 未命中 P33 集合的 89 个类型（§四-4） | **闭合（判据边界已钉死）** | 89 = **83 Struct + 6 Enum**，全镜像内各自**名字只出现 1 次**（就是描述符 Name 的 cstring），**无任何 mangled/ObjC 名** ⇒ 可观测不到判别符；镜像内私有判别符**只有 `P33_<32hex>` 一种形态**（103 个不同 hex）⇒ 「不同判别符」不成立；判别符测试在 Class 上 100% 分辨（Anon 组 **50/50 命中** vs 直连 Module 组 **247/247 不命中**）⇒ 89 个的 private 判定只能靠规则（强推断），不是扫描漏 |
| 3 | 353 处 `_swift_dynamicCast` 是否投向 Hashable（§四-1） | 见 §2.3 | — |
| 4 | 146/629/628 计数复核 + `isUnique` 运行时消费（§四-5/6） | 见 §2.4 | — |

## 一附、方法

- 只读 `/tmp/txtr/full.asm`、二进制原字节、`/tmp/txtr/r176_fstarts.json`、`r171_fixups.pkl`、`r368_stubmap.json`、`r358_binds.json`；源码只读 `/tmp/irgen_dl/`、`/tmp/rt_dl/`。不改 `进度.md`、不碰 `/tmp/vr-tools`。
- 地址换算 `fileoff = vaddr - 0x100000000`（Python 算）。反汇编 `python3 /tmp/txtr/r326_dump.py <start> <end>`。
- 扫描区：`__TEXT.__constg_swiftt`；非泛型类型描述符恰 0x1C B；该版本 ABI 的类型描述符不含 mangled 名。

## 二、逐条证据

### 2.1 条目 1：6 条非 0x42 的 kind=2 记录（**闭合**）

**结论先行**：6 条分成两类，性质完全不同 ——
- **2 个 `0xC2` 是真 Anonymous 描述符**（`isGeneric=1`），因为它们包的是**泛型**私有类型：`GenMeta.cpp:840-845` `AnonymousContextDescriptorBuilder::getGenericSignature()` 直接取 `getInnermostDeclContext()->getGenericSignatureOfContext()`，`GenMeta.cpp:552-561` `addFlags()` 用 `!getGenericSignature().isNull()` 置 bit7 ⇒ flags 0xC2，并在 `layout()`（`GenMeta.cpp:809-812`）里 `addGenericSignature()`（`GenMeta.cpp:564-576`）先发 0x18 B 泛型签名，所以**子类型描述符在 +0x20 而不是 +0x08**。
- **4 个 `0x02` 全是扫描假阳性**：它们根本不是记录起点，而是**前一条 0x1C 类型描述符的第 7 个字**（Struct 的 `FieldOffsetVectorOffset=2` / Enum 的 `NumEmptyCases=2`）——低 5 位正好 =2（Anonymous 的 kind 位），`Parent` 字段读到的却是**紧随其后的下一个字**，偶然解到一个「像 Module 描述符」的地址。

#### A. 6 条清单与位置（`r398c_anon6.py`，`__constg_swiftt` = `0x1009d70d4..0x1009ea3e0`）

```
__constg_swiftt 内 (flags&0x1f)==2 且 Parent 解出严格 Module 的 4B 对齐位置：
  flags 0x00000042 -> 146（真 Anonymous，补证20 已证）
  flags 0x00000002 -> 4    (假阳性)
  flags 0x000000c2 -> 2    (真 Anonymous + isGeneric)
（同区其它 (flags&0x1f)==2 的 4B 位置共 1237 个，绝大多数是数据字噪声，Parent 解不到合法 Module，不计入）
```

| # | vaddr | raw（前 8 B） | flags 解码 | Parent | 真伪 |
|---|---|---|---|---|---|
| 1 | `0x1009dac00` | `c2 00 00 00 60 c6 ff ff` | kind2 isUnique1 **isGeneric1** | rel −14752 → `0x1009d7264`（txt_reader Module） | **真 Anonymous**（泛型） |
| 2 | `0x1009e85f0` | `c2 00 00 00 58 fa ff ff` | kind2 isUnique1 **isGeneric1** | rel −1448 → `0x1009e804c`（ReadiumStreamer Module） | **真 Anonymous**（泛型） |
| 3 | `0x1009dc91c` | `02 00 00 00 00 00 00 00` | kind2 isUnique0 | rel 0 → `0x1009dc920`（ReadiumShared Module） | **假阳性**（= `0x1009dc904` 的第 7 字 `FieldOffsetVectorOffset=2`） |
| 4 | `0x1009e1674` | `02 00 00 00 00 00 00 00` | kind2 isUnique0 | rel 0 → `0x1009e1678`（SwiftSoup Module） | **假阳性**（= `0x1009e165c` 的第 7 字 `NumEmptyCases=2`） |
| 5 | `0x1009e7c7c` | `02 00 00 00 52 00 00 00` | kind2 isUnique0 | rel +82 → `0x1009e7cd2` | **假阳性**（= `0x1009e7c64` 的第 7 字 `FOVOff=2`；且「Module」目标本身也是伪命中，见 D） |
| 6 | `0x1009e8c58` | `02 00 00 00 00 00 00 00` | kind2 isUnique0 | rel 0 → `0x1009e8c5c`（CryptoSwift Module） | **假阳性**（= `0x1009e8c40` 的第 7 字 `FOVOff=2`） |

#### B. `0xC2` #1 `0x1009dac00` 完整解剖（真 Anonymous，泛型）

```
0x1009dac00: c2 00 00 00 | 60 c6 ff ff        Flags=0xC2(kind2,isUnique,isGeneric,kindSpecificFlags=0)
                                              Parent rel32=-14752 -> 0x1009d7264 = txt_reader Module
0x1009dac08: 01 00 01 00 | 02 00 00 00 | 80 00 00 00 | 80 00 00 00 | 4c de 09 00 | 7d 23 15 00
  泛型签名 0x18 B（GenMeta.cpp:564-660 addGenericSignature 序列 = header + params + pad + requirements）:
    +0x00 NumParams=1  NumRequirements=1  NumGenericKeyArguments=2  Flags=0
          （字段序按 GenMeta.cpp:455-465 GenericSignatureHeaderBuilder 的 4 个 u16 占位顺序）
          对照：本镜像 26 个泛型类型里 `[1,1,2,0]` 是常态（SavedMarksPage/ReaderBookmarkList/DataDescriptor 同值），
          故 NumKeyArguments > NumParams 不是异常
    +0x08 param[0] = 0x80  (GenericParamDescriptor: HasKeyArgument) + 3 B 对齐填充
    +0x0c requirement[0]（12 B，TargetGenericRequirementDescriptor）:
          Flags=0x00000080  GenericRequirementFlags: kind=0(Protocol) + hasKeyArgument
          Param rel=0x0009de4c -> 0x100a78a64（__swift5_typeref 区，泛型参数名记法）
          Protocol rel=0x0015237d（奇数=indirect）-> 槽 0x100b2cf98
               r358_binds.json[0x100b2cf98] = _$s7SwiftUI4ViewMp  ⇒ 约束是 SwiftUI.View
子类型（+0x20）:
0x1009dac20: d1 00 00 00 dc ff ff ff b8 ee fa ff 1c 5a 94 ff 80 d0 0c 00
          Flags=0x000000d1 (kind17 Struct, isUnique, isGeneric)；Parent rel32=-36 -> 0x1009dac00（回指本 Anonymous，delta=+0x20）
          Name rel 0xfffaeeb8 -> 0x100989ae0 = 'DailyMonthStatsView'
0x1009dac3c: dc fa 19 00 d0 ee fa ff | 01 00 01 00 02 00 00 00 ...   TypeGenericContextDescriptorHeader:
          InstantiationCache rel=0x0019fadc -> 0x100b7a718；DefaultInstantiationPattern rel=0xfffaeed0 -> 0x100989b10
          Base 头 [1,1,2,0] 与 Anonymous 的签名逐字相同（同一份泛型签名 <T> where T: View）
          该类型在 __swift5_types 表内；同型在 26 个泛型类型清单中 ic=0x19fadc dp=0xfffaeed0 吻合
```

#### C. `0xC2` #2 `0x1009e85f0` 完整解剖（真 Anonymous，泛型协议）

```
0x1009e85f0: c2 00 00 00 | 58 fa ff ff        Flags=0xC2；Parent rel32=-1448 -> 0x1009e804c = ReadiumStreamer Module
0x1009e85f8: 01 00 01 00 02 00 00 00 | 80 00 00 00 | 80 00 00 00 | 28 8d 0a 00 | 04 00 00 00
    header [NumParams=1,NumReq=1,NumKeyArgs=2,Flags=0]；param 0x80；requirement Flags=0x80(Protocol+key)、
    Param rel=0x000a8d28 -> 0x100a91330（typeref）；Protocol rel=4 -> 0x1009e8610（= 子协议自身）
子类型（+0x20）:
0x1009e8610: 43 00 01 00 dc ff ff ff 58 a8 fb ff | 00 00 00 00 03 00 00 00 ...
          Flags=0x00010043 (kind3 = Protocol, isUnique, kindSpecificFlags=0x1)
          Parent rel32=-36 -> 0x1009e85f0（回指本 Anonymous，delta=+0x20）
          Name rel 0xfffba858 -> 0x1009a2e70 = 'ObfuscationAlgorithm'
          在 __swift5_protos（104 条，`0x100ac9520..`）内 ✓ ；不在 __swift5_types（协议不进类型表）
```
⇒ 与补证20 §2.1 的「0xC2 与 `addGenericSignature()` 分支相符」一致，本轮把两条都**落到具体子类型**：一个是泛型私有 Struct（`DailyMonthStatsView`，约束 `T: View`），一个是带泛型签名的私有 Protocol（`ObfuscationAlgorithm`）。**「0xC2 不是 146 组」是因为它们不是「包非泛型私有类型的 Anonymous」，不是假阳性。**

#### D. 4 个 `0x02` 的假阳性机制（逐条字节）

```
#3 0x1009dc91c
  前一条 0x1009dc904: 51 00 00 00 | 6c ff ff ff | 0e 3e fb ff | dc 27 a8 ff | 58 e3 0c 00 | 0e 00 00 00 | 02 00 00 00
       Flags=0x51 Struct；Parent -148 -> 0x1009dc874；Name -> 0x10099071a 'LocalFileHeader'（ReadiumZIPFoundation）
       w5=NumFields=14 ; w6=FieldOffsetVectorOffset=2   ← 被扫到的那个 0x02
  后一条 0x1009dc920: 00 00 00 00 00 00 00 00 98 3f fb ff = Module 'ReadiumShared' 描述符起点
  ⇒ 扫描器把 0x1009dc91c 当 flags、把 0x1009dc920 当 Parent rel32(=0)，解出 0x1009dc920 = 紧邻的 Module
#4 0x1009e1674  前一条 0x1009e165c = Enum 'TagClass'(SwiftSoup, flags 0x52)，w5=NumPayloadCasesAndPayloadSizeOffset=0, w6=NumEmptyCases=2
                后一条 0x1009e1678 = Module 'SwiftSoup' 起点
#5 0x1009e7c7c  前一条 0x1009e7c64 = Struct 'EndOfCentralDirectoryRecord'(ZIPFoundation, NumFields=9, FOVOff=2)
                后一条 0x1009e7c80 = Enum 'CompressionMethod'（flags 0x52）⇒ Parent 字段被读成 0x52=82，rel -> 0x1009e7cd2
                0x1009e7cd2: 00 00 03 00 00 00 00 00 00 00 03 00 (= flags 0x30000, Parent 0, name rel 落 'GG')
                —— 该目标**不是真 Module**（权威表 11 个模块名里没有 'GG'），是 typeref 区数据的二次伪命中
#6 0x1009e8c58  前一条 0x1009e8c40 = Struct 'Adler32'(CryptoSwift, NumFields=1, FOVOff=2)；后一条 0x1009e8c5c = Module 'CryptoSwift' 起点
```
**假阳性的生成条件（可推广）**：一个 4B 字值 == 2（或 0xC2 等 kind 位为 2 的值）且它后面紧跟（或邻近）一个「strict Module 形态」的三字组。本镜像所有假阳性都落在**描述符区尾部紧邻 Module 描述符**的位置，或数据字 == 2。

#### E. 为什么 `0x1009e7cd2` 的「Module」是伪命中（顺手钉一条扫描口径）

```
0x1009e7cd2: 00 00 03 00 00 00 00 00 00 00 03 00 ...  flags=0x00030000, Parent=0, Name rel -> 0x100a17cda
0x100a17cda 位于 __swift5_typeref 区（0x1009ea3e0..0x100a927f0），字符串 'GG' 是那里的字段名记法，不是模块名字符串
__swift5_types 表里实际出现的模块名只有 11 个：ReadiumShared 195 / txt_reader 168 / SwiftSoup 75 / __C 59 /
   CryptoSwift 56 / ReadiumStreamer 41 / ReadiumFuzi 8 / ReadiumZIPFoundation 6 / Zip 5 / ZIPFoundation 4 / ReadiumInternal 3
```

### 2.2 条目 2：未命中 P33 集合的 89 个类型（**闭合：判据边界钉死；private 判定仍属强推断**）

**结论先行**：89 个（= 146 − 57）= **83 个 Struct + 6 个 Enum**，它们在**全镜像里各自的名字只出现 1 次**（就是类型描述符 `Name` 字段的那条 cstring），**没有任何 mangled 名/ObjC 名/符号名**。因此：
1. **「不同判别符」不成立**：全镜像私有判别符**只有 `P33_<32hex>` 一种形态**（`P[0-9A-F]{1,4}_` 扫全镜像：`P33_` 共 90 处字符串命中（后接 32–35 位 hex，长度差异来自类型名首字符也会是 hex），覆盖率 100%，另有 2 处 `PAAE_`（那是 mangled 语法 `PA...` 不是判别符）；去重 hex 103 个，能解出类型名的 77 个）。没有第二种判别符存在。
2. **「P33 命中集合漏扫」不成立**：集合是从**全镜像** `33_<32hex>` 的 ObjC 名里抽的（不是抽样），89 个名字在镜像里根本没被任何 ObjC/mangled 串引用过 ⇒ 不是漏扫，是**无观测面**。
3. **「local 类型」不成立**：local 类型的上下文链是 `类型 → Anonymous(类型) → Anonymous(函数) → …`（`GenDecl.cpp:808-812` 的 AbstractFunctionDecl 分支再套一层），而 146 组的 Anonymous 的 Parent **直接**是 Module（`GenDecl.cpp:850-856` FileUnit→Module 分支）⇒ 只对应 `GenDecl.cpp:904-908` 的私有包装分支。
4. **判别力实测（决定性）**：把 P33 测试按 kind 分层，在 Class 上它是 **100% 敏感 + 100% 特异**：

| 组 | kind | n | 命中 P33 名集合 |
|---|---|---|---|
| Parent=Anonymous（146 组） | Class | 50 | **50 / 50** |
| Parent=Anonymous（146 组） | Struct | 90 | 7 / 90 |
| Parent=Anonymous（146 组） | Enum | 6 | 0 / 6 |
| Parent=Module（权威表 620 条） | Class | 247 | **0 / 247** |
| Parent=Module | Struct | 280 | 0 / 280 |
| Parent=Module | Enum | 93 | 0 / 93 |

   ⇒ 判别符只能从 **ObjC 名字表**（`_TtC…P33_…`）里看到，随 kind=Class（及少量被 ObjC 引用的 Struct）出现；**Struct/Enum 默认没有 ObjC 名**，所以 89 个的 private 属性在本镜像里**不可独立观测**（与补证20 §四-4 同结论，但本轮给了量化边界：93.8% 的 Struct 与 100% 的 Enum 都无观测面）。
5. 反证抽样：57 个命中的名字里，`occ`（全镜像该名字出现次数）≥2（描述符 Name + ObjC 名）；89 个未命中的 `occ` 全 = 1（少数因名字与别的串撞字：`Triangle`=13、`MainTab`/`ReviewEditor`/`DayCell`/`CatalogRow`/`HREFNormalizer`=2，但那些出现处均非 mangled 上下文，`disc` 列全空）。

#### A. 89 个名单（按 kind，`r398c_p33miss.py` 输出，去掉地址列）

```
Struct(83): EPUBNoteEditor EbookSettingsPanel ClosingBookTransition PendingDuplicateBatch ImportedBookResult
 BookPreviewSheet BookClosingTransitionOverlay ImportProgressOverlay CompactMainTabBar PendingDuplicateImport
 AdaptivePageWidth BackgroundCropPhoto ReaderCustomBackgroundEditor ReaderScrollIndexSnapshot Triangle
 BookShareRequest ImportInfoPopover ImportInfoDetails BookShareSelection LayoutToggle BookReorderDropDelegate
 BookReorderScrollDropDelegate BookShareActivityView SelectionShareButton SelectionOperationButton EditableBookRow
 BookGridCell BookItemMenu FinishedStatusPill BookListRatingView SelectionCheckmark LibrarySearchRequest
 BookTextSearchResultRow BookSearchDraftField StarRatingControl BookReviewPage NotesLoadRequest
 TXTBookNotesDestination BookNoteGroupRow ReviewOutsideTapBridge ReviewEditor StatisticsMoreView
 StatisticsBooksView FinishedBooksView DailyReadingDurationListView StatisticsDayRows DailyMonthStatsView
 StatisticsMetric StatisticsDayView DayStat ReadingCalendarFill ReadingCalendarDayButtonStyle DayCellView DayCell
 StatCard StatisticsBookRow AboutPrivacyView InterfaceLanguageView TrashRow EmptyTrashView
 ReaderScrollItemPosition ReaderSearchPresentation PreparedTXTReader ReaderPullDownGestureBridge ReaderBottomBar
 ReaderTopControls ReaderScrollRestoreHint ReaderScrollPagePositionPreferenceKey ReaderAutoScrollBridge
 ReaderScrollTextList ReaderPagedSurfaceView ReaderPageCurlModifier ReaderCatalogContentHeightKey
 ReaderCatalogPanel PageCurlPageView CatalogRow ReaderPageSelectionOverlayView HREFNormalizer CSSSelectorGenerator
 ElementEntry MinizipEntryMetadata CSSDeclaration SMILGuidedNavigationDocumentParsing
Enum(6): MainTab ReorderScrollDirection RecordsSection ReaderControlPanel ReaderSettingsSubpanel LocatorOrProgression
```
（注：`DailyMonthStatsView` 出现两次是两条同名记录：146 组里的非泛型版本与 §2.1 的泛型版本 `0x1009dac20`；权威表按地址区分。）

#### B. 判别符形态普查（`P[0-9A-F]{1,4}_[0-9A-F]+`）

```
P33_ 串共 90 处：len32 5 / len33 8 / len34 40 / len35 37（同一判别符在多个 ObjC 名里重复出现 => 去重 32hex 103 个）
PAAE_ 2 处（属于 mangled 语法 "PA…" 的协议关联类型扩展记法，不是私有判别符）
无其它长度/前缀的私有判别符 ⇒ 私有判别符只有 33_ 一种，89 个未命中不是「换了判别符」
```

## 三、更正

（待写）

## 四、未证实

（待写）

## 五、本轮新脚本清单（前缀 `r398c_`）

（待写）
