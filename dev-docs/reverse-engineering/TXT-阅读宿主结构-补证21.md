# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证21

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（上界 `0x100977344`，漏 `ret`=`0xd65f03c0`，已用 `r308_raw.py` 回补）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。
承接：`TXT-阅读宿主结构-补证20.md` §四 未证实 1/3/4/5/6。本轮脚本前缀 `r398c_`，全部放 `/tmp/txtr/`。

> 状态：**第 398 轮 C 支 · 完成**（条目1 闭合 / 条目2 闭合（判据边界钉死，private 仍属强推断）/ 条目3 闭合（排除 352/353）/ 条目4 计数闭合、`isUnique` 运行时消费未证实）
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证21.md`
> 范围：4 条点名条目（1 6 条非 0x42 的 kind=2 记录；2 未命中 P33 集合的 89 个类型；3 353 处 `_swift_dynamicCast` 是否投向 Hashable；4 146/629/628 计数复核 + Anonymous `isUnique` 运行时消费）

## 一、结论汇总

| # | 点名条目（补证20 §四） | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | 6 条非 0x42 的 kind=2 记录（§四-3） | **闭合** | **2 个 0xC2 是真 Anonymous（isGeneric，带 0x18 B 泛型签名，子类型在 +0x20）**：`0x1009dac00`→`DailyMonthStatsView<T: View>`（Struct flags 0xd1）、`0x1009e85f0`→`ObfuscationAlgorithm`（Protocol flags 0x10043）；**4 个 0x02 全是假阳性**（`0x1009dc91c`/`0x1009e1674`/`0x1009e7c7c`/`0x1009e8c58`）= 前一条 0x1C 类型描述符的**第 7 字**（Struct 的 `FieldOffsetVectorOffset=2` / Enum 的 `NumEmptyCases=2`），恰好紧跟一个 Module 描述符 ⇒ `Parent rel32=0` 落到 `+4` 即 Module 起点 |
| 2 | 未命中 P33 集合的 89 个类型（§四-4） | **闭合（判据边界已钉死）** | 89 = **83 Struct + 6 Enum**，全镜像内各自**名字只出现 1 次**（就是描述符 Name 的 cstring），**无任何 mangled/ObjC 名** ⇒ 可观测不到判别符；镜像内私有判别符**只有 `P33_<32hex>` 一种形态**（103 个不同 hex）⇒ 「不同判别符」不成立；判别符测试在 Class 上 100% 分辨（Anon 组 **50/50 命中** vs 直连 Module 组 **247/247 不命中**）⇒ 89 个的 private 判定只能靠规则（强推断），不是扫描漏 |
| 3 | 353 处 `_swift_dynamicCast` 是否投向 Hashable（§四-1） | **闭合（排除 352/353）** | ABI 是 5 参，目标类型在 **x3**（不是 x2）；353 站全量符号模拟：89 站 bind 元数据（String 46 / Bool 19 / _MergeError 7 / Double 7 / Int 4 / Data 2 / UInt 2 / UInt64 1 / **AnyHashable 1**）、61 站指向 6 个静态元数据（TXTEditError 49 / ArchiveError 5+3 / ZIP64ExtendedInformation 1+1 / EndOfRange 2）、203 站动态。**0 站以 Hashable 协议/存在型/`__SwiftValue` 为目标**；唯一 Hashable 系目标 = `AnyHashable`，**1 站** `0x1004c29d4`（x3=`[0x100b1d080]`=`_$ss11AnyHashableVN`，w4=7，字典桥接语境）⇒ 「倾向死元数据」再加强，残余只剩这 1 站 |
| 4 | 146/629/628 计数复核 + `isUnique` 运行时消费（§四-5/6） | **计数闭合 / 运行时消费未证实** | 权威分母 `__swift5_types` **1110** 条：直连 Module **620**、Parent=Anonymous **225**（=146+77+2，与补证20 三分严格对账）、其它 265；扫描 629 = 620 + **6 条未登记的良构描述符**（EbookWebRuntime/ReadiumEPUBSearch/LibraryTXTFilter/ReaderBackgroundCropGeometry/AppUpdateService/DER）+ **3 条垃圾假阳性**（清单见 §2.4 B）；628 与 629 差的那 1 条只能在上表 9 条内。Anonymous 引用面：223 个 0x42 记录**各被引用恰 1 次**（221 处在类型描述符 Parent 字段 + 2 处在另一个 Anonymous 的 Parent 字段），fixups 0、代码 adrp+add 0 ⇒ **镜像内零代码直接取用 Anonymous**，`isUnique` 的消费者只能在 libswiftCore（未证实） |

## 一附、方法

- 只读 `/tmp/txtr/full.asm`、二进制原字节、`/tmp/txtr/r176_fstarts.json`、`r171_fixups.pkl`、`r368_stubmap.json`、`r358_binds.json`；源码只读 `/tmp/irgen_dl/`、`/tmp/rt_dl/`。不改 `进度.md`、不碰 `/tmp/vr-tools`。
- 地址换算 `fileoff = vaddr - 0x100000000`（Python 算）。反汇编 `python3 /tmp/txtr/r326_dump.py <start> <end>`。
- 扫描区：`__TEXT.__constg_swiftt`；非泛型类型描述符恰 0x1C B；该版本 ABI 的类型描述符不含 mangled 名。
- 本轮新增权威分母：`__TEXT.__swift5_types`（`0x100ac5118`，4440 B = 1110 条 rel32，指向类型描述符）与 `__swift5_protos`（`0x100ac9520`，416 B = 104 条）；`swift_dynamicCast` 取**5 参 ABI**（`/tmp/irgen_dl/GenCast.cpp:81-101`，目标类型在 x3）。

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

### 2.3 条目 3：353 处 `_swift_dynamicCast` 的目标类型反查（**闭合：无 Hashable 目标；唯一 Hashable 系目标 = 1 处 AnyHashable**）

**结论先行**：
1. **先纠一个参数位**：本镜像的 `swift_dynamicCast` 是 **5 参** ABI，`x0=dest, x1=src, x2=srcMetadata, x3=targetMetadata, x4=flags`（源码 `/tmp/irgen_dl/GenCast.cpp:81-101` `emitCheckedCast` 的 `args[]` 顺序）。**要反查的是 x3，不是 x2**（x2 是源类型元数据）。
2. 353 个站点全量做前向符号模拟（`r398c_cast.py`，`full.asm` 2,477,266 条指令行 + `r176_fstarts` 函数起点限界）：**可静态定死的 150 处**里
   - **89 处** x3 = `ldr` 自 bind 槽 → 目标类型元数据符号（下表）
   - **61 处** x3 = `__DATA_CONST.__const` 里的**静态元数据对象**（6 个，见下）
   - **203 处** x3 动态（193 处 `mov x3, xN`（多为紧邻 `bl` 后的 `x0`：元数据访问器/运行期查询）、4 处 `ldur x3,[x29,#-..]`、2 处 `ldr x3,[sp,..]`、2 处 `ldr x3,[xReg,#..]`、1 处 `stur`、1 处 `add x3, x8, #0x8`）
3. **353 站里 0 处以 `Hashable` 协议（`_$sSHMp`）/ `any Hashable` 存在型 / `__SwiftValue` 为目标**；**唯一 Hashable 系目标是 `AnyHashable`**：**1 处**，站点 `0x1004c29d4`（x3 = `[0x100b1d080]`，`r358_binds` 记 `_$ss11AnyHashableVN`）。

#### A. x3 解析结果全表（`r398c_cast.json`）

| x3 来源类别 | 站数 |
|---|---|
| `ldr` 自 bind 槽（类型元数据符号） | 89 |
| 常量地址 → `__DATA_CONST.__const` 静态元数据对象 | 61 |
| 动态（寄存器/栈/参数） | 203 |

**89 处 bind 符号分布**（`r358_binds` 名字）：

| 符号 | 类型 | 站数 |
|---|---|---|
| `_$sSSN` | String | 46 |
| `_$sSbN` | Bool | 19 |
| `_$ss11_MergeErrorON` | Swift._MergeError | 7 |
| `_$sSdN` | Double | 7 |
| `_$sSiN` | Int | 4 |
| `_$s10Foundation4DataVN` | Foundation.Data | 2 |
| `_$sSuN` | UInt | 2 |
| `_$ss6UInt64VN` | UInt64 | 1 |
| **`_$ss11AnyHashableVN`** | **AnyHashable** | **1** |

**61 处常量目标 = 6 个静态元数据对象**（判据：`[md+0]=0x200/0x201` 类型元数据 kind 字，`[md+8]` 指向类型描述符）：

| 元数据地址 | kind 字 | 描述符 | 类型 | 站数 |
|---|---|---|---|---|
| `0x100b28930` | 0x201(Enum) | `0x1009d9ad8` | `TXTEditError` | 49 |
| `0x100b32ce8` | 0x201(Enum) | `0x1009dc714` | `ArchiveError`（ReadiumZIPFoundation） | 5 |
| `0x100b33388` | 0x200(Struct) | `0x1009dc858` | `ZIP64ExtendedInformation` | 1 |
| `0x100b42620` | 0x200(Struct) | `0x1009e7a84` | `EndOfRange` | 2 |
| `0x100b42a48` | 0x201(Enum) | `0x1009e7c2c` | `ArchiveError`（ZIPFoundation） | 3 |
| `0x100b431c0` | 0x200(Struct) | `0x1009e7e40` | `ZIP64ExtendedInformation` | 1 |

#### B. 唯一 Hashable 系目标：`AnyHashable` 站点 `0x1004c29d4`

```
1004c29bc: add  x0, sp, #0x10          ; dest
1004c29c0: sub  x1, x29, #0x78         ; src
1004c29c4: mov  x2, x26                ; srcMetadata（动态）
1004c29c8: adrp x3, 0x100b1d000
1004c29cc: ldr  x3, [x3, #0x80]        ; x3 = [0x100b1d080] = r358_binds: _$ss11AnyHashableVN
1004c29d0: mov  w4, #0x7               ; flags = 7 = Unconditional|DestroyOnFailure|TakeOnSuccess
1004c29d4: bl   0x100976dcc            ; _swift_dynamicCast
```
- 上下文（`0x1004c2974..0x1004c29b8`）是「字典同址异址判定 + SipHash」形态（`rbit/clz`、`ldp x9,x10,[x19,#0x30]`、两次 `bl 0x100976d18` 引用计数），即 stdlib 字典把 key 视作 AnyHashable 的一次转换。
- 该 slot（`0x100b1d080`）在代码里被 `ldr` 取用共 **11 处**（`adrp 0x100b1d000` + `ldr [x?, #0x80]`：`0x10001c4d4 / 0x10001c618 / 0x100029578 / 0x10019ce94 / 0x1004c29cc / 0x1004f0a60 / 0x1004f0b20 / 0x1004f0ce8 / 0x10057e6cc / 0x10058252c …`），其中 **只有 1 处**作为 `swift_dynamicCast` 的 x3。
- 相关 stdlib 导入（`r358_binds`）：`_$ss21_convertToAnyHashableys0cD0VxSHRzlF`（`0x100b1d3f0`，stub `0x100975c14`）、`_$ss11AnyHashableVSHsWP`（`0x100b1d088`，AnyHashable: Hashable 见证表）、`_$sSHMp`（Hashable 协议描述符，4 处：`0x100b1f540 / 0x100b22440 / 0x100b23bd8 / 0x100b24360 / 0x100b25aa0` 等，均为 generic requirement 的 conformance 引用）。

#### C. 判读与边界

- **「353 处中有站点以 Hashable 为目标」不成立**：无一处 x3 指向 `_$sSHMp`（协议元数据/nullable 存在型）；**也没有任何 `__SwiftValue` 目标**（`__SwiftValue` 不在 3,239 个导入符号里）。
- 唯一能触发 libswiftCore 走 Hashable 一致性查找的是 `0x1004c29d4` 的 **AnyHashable 目标**：运行期在把 `值 + 源元数据(x26)` 转成 AnyHashable 时要拿到源类型的 `Hashable` 见证，这条路径在 libswiftCore 内部可能用 `swift_conformsToProtocol`（上游 `DynamicCast.cpp` 不在本轮副本里，标未证实）。但**它要与 `0x100981850`（`BlockType: Hashable`）有关，必须运行期恰好把 `BlockType` 值送进这个字典键转换**；静态侧看不到任何 `BlockType` 作为字典键的证据（`BlockType` 只出现在 EPUB/页码语境）。
- **强化「倾向死元数据」**：353 站里 0 站以 `Hashable` 为目标 + 主表 89 站全是 String/Bool/Int/Double/UInt/UInt64/Data/_MergeError + 61 站是 TXTEditError/ArchiveError/ZIP64* 错误值 → 目标类型清单与 `BlockType` 无关；原先「353 处 dynamicCast 是残余路径」的担心，**在目标类型维度上被排除 352/353**，只剩 1 个 AnyHashable 站点作为理论残余。
- 另 4 个 `swift_getTypeByMangledNameInContext*` stub（`0x100976f34/f40/f4c/f58`）各**恰 1 个** `bl` 站点（`0x10043cc98 / 0x1000260f8 / 0x100472f24 / 0x10002613c`），形态都是「懒元数据访问器包装」（`ldr x0,[x0]; cbnz` 缓存判空 → `ldr x9,[x1]; asr x8,x9,#32; add x0,x1,w9,sxtw` 取 mangled 名指针+长度 → `bl`），**调用点里没有 `SH`/`SHAASQ` 之类字面量**（mangled 名由调用方以 (ptr,len) 传入，不在这些函数体内）。

### 2.4 条目 4：146/629/628 计数复核 + Anonymous `isUnique` 的运行时消费（**计数闭合；运行时消费未证实**）

#### A. 权威分母：`__swift5_types` 1110 条（`r398c_types.py`）

```
__swift5_types = 0x100ac5118..0x100ac7260（4440 B = 1110 条 rel32），全部解成合法类型描述符（异常 0）
kind 分布: Struct 481 / Class 402 / Enum 227
flags 低 8 位分布: 0x51 424 / 0x50 382 / 0x52 219 / 0x11 44 / 0xd1 13 / 0xd0 12 / 0x10 8 / 0x12 7 / 0xd2 1
isGeneric(bit7) = 26 ; isUnique(bit6) = 1051
Parent 归类: Module 620 / Anonymous 225 / 其它(嵌套类型/扩展) 265
直连 Module 的 620 条 kind: Struct 280 / Class 247 / Enum 93
直连 Module 的 11 个模块: ReadiumShared 195 / txt_reader 168 / SwiftSoup 75 / __C 59 / CryptoSwift 56 /
   ReadiumStreamer 41 / ReadiumFuzi 8 / ReadiumZIPFoundation 6 / Zip 5 / ZIPFoundation 4 / ReadiumInternal 3
__swift5_protos = 104 条（全 kind 3 Protocol）
```

#### B. 629 vs 628 vs 620 的差集（`r398c_cnt.py`）

```
扫描(4B 步进 + kind∈{16,17,18} + Parent 解出严格 Module) = 629
其中不在权威表(__swift5_types)的 = 9（下面逐条）；权威表里「扫描不到」的直连 Module 类型 = 0
```

**9 条差集（629 = 620 + 9）**：

| # | vaddr | flags | kind | name | 性质 |
|---|---|---|---|---|---|
| 1 | `0x1009d7c9c` | 0x00000052 | Enum | `EbookWebRuntime` | **良构描述符但未登记**（w5=0,w6=0 无 case 枚举；FD=`0x100aa2d04` 合法） |
| 2 | `0x1009d8630` | 0x00000052 | Enum | `ReadiumEPUBSearch` | 同上（FD=`0x100aa4154`） |
| 3 | `0x1009d8848` | 0x00000051 | Struct | `LibraryTXTFilter` | 同上（NumFields=2,FOVOff=2,FD=`0x100aa4534`） |
| 4 | `0x1009d9518` | 0x00000051 | Struct | `ReaderBackgroundCropGeometry` | 同上（NumFields=4,FOVOff=2,FD=`0x100aa60ec`） |
| 5 | `0x1009db1dc` | 0x00000052 | Enum | `AppUpdateService` | 同上（FD=`0x100aa7fd4`） |
| 6 | `0x1009e9d6c` | 0x00000051 | Struct | `DER` | 同上（NumFields=0,FOVOff=2,FD=`0x100ab44c0`） |
| 7 | `0x1009d7478` | 0xff650890 | — | None | **假阳性**（高位污染的 flags、name 解不出、Fields 落 typeref 区） |
| 8 | `0x1009e0a20` | 0xfffbafd0 | — | None | 假阳性（Parent 目标 `module_at` 命中垃圾串 `ScTss5NeverORs_rlE5valuexvg`） |
| 9 | `0x1009e73f8` | 0xffe83950 | — | None | 假阳性（AccessFn 落 `__const`、Fields 落 typeref 区） |

⇒ **结论**：
- **权威的「直连 Module 类型」= 620 条（在 `__swift5_types` 里）**；把 6 条未登记的良构描述符也算上 = **626 条真实描述符**；扫描口径的 629 = 626 + 3 条垃圾。
- **628（补证19）与 629（补证20）差的 1 条只能是上表 9 条之一**（旧脚本已不在本轮可复现范围，无法确定是哪一条；最可能是 3 条垃圾之一，因为它们不满足任何「name 可解」的过滤）。**对任一结论（0/629 命中 P33 等）无影响**：620 与 626 两组里 P33 命中都是 0（且 247 个 Class 全不命中）。
- 补证20 的 146（Anonymous 组）在权威表里对应 **225 条 Parent=Anonymous**：146（Anonymous 的 Parent=Module）+ 77（Anonymous 的 Parent=外层类型描述符）+ 2（Anonymous 的 Parent 是 0xC2 泛型 Anonymous，见 §2.1）＝225。**因此 「146/77/2」三分与权威表严格对账，1 条不差**。

#### C. Anonymous 的引用面（`isUnique` 的消费者在本镜像里是否存在）

```
flags==0x42 且 Parent∈{Module,16/17/18 描述符} 的 Anonymous 记录: 223
  Parent 类型: Module 146 / Class 38 / Struct 23 / Enum 16   (= 146 + 77)
全镜像 4B 对齐 rel32 扫: 223 个目标各被引用恰好 1 次（总 223 处）
  其中 221 处引用点 = 某条类型描述符的 Parent 字段（desc+4）
  另 2 处 = 另一个 Anonymous 的 Parent 字段（0x1009db19c、0x1009e4e88 的 flags=0x42）
r171_fixups rev: 以 Anonymous 为目标的槽 = 0
代码 adrp+add 直接取到 Anonymous 地址（full.asm 合成）= 0 处
```

⇒ **镜像内没有任何代码直接持有 Anonymous 描述符地址**（0 处固定引用、0 个 fixup 槽），它只作为类型描述符 `Parent` 链上的一节存在（223 个各 1 处入边）。**`ContextDescriptorFlags::isUnique`（bit6）与 `AnonymousContextDescriptorFlags` 的读取/判定，本镜像内无消费点可找** —— 这是前端/IRGen 的发射位（`GenMeta.cpp:833-835 isUniqueDescriptor(){return true;}`）＋ libswiftCore（`MetadataLookup` / `swift_getTypeByMangledName*`）的运行期语义；镜像里只导入了 4 个 `swift_getTypeByMangledNameInContext*`（各 1 个调用点，见 §2.3 C）和 0 个 `swift_conformsToProtocol`。⇒ **未证实（消费方不在镜像内）**，只能闭合「镜像内零引用面」这一半。

## 三、更正

| 编号 | 旧口径（出处） | **本轮更正** | 依据 |
|---|---|---|---|
| **更正 1** | 补证20 §四-3「6 个非 0x42 的 kind=2：`0xC2` 与 `addGenericSignature()` 相符（未逐条落名）；`0x02` 判为假阳性但**未逐条排除**」 | **闭合到条**：2 个 `0xC2`（`0x1009dac00` / `0x1009e85f0`）是**真 Anonymous+isGeneric**，各带 0x18 B 泛型签名，子类型在 **+0x20**：`DailyMonthStatsView`（Struct flags 0xd1，约束 `T: SwiftUI.View`）与 `ObfuscationAlgorithm`（Protocol flags 0x10043，在 `__swift5_protos` 内）；4 个 `0x02` 全是**前一条 0x1C 描述符的第 7 字**（Struct 的 `FieldOffsetVectorOffset=2` / Enum 的 `NumEmptyCases=2`），并给出逐条前驱描述符与后继 Module 的地址 | §2.1 A-D |
| **更正 2** | 补证20 §一附 / §2.1 C「**629** 个直连 Module 类型；差 1 个未定位来源；对 0/629 无影响」 | **权威分母给到 `__swift5_types`**：登记在册的直连 Module 类型 **620**（+6 条未登记的良构描述符 = 626 条真实描述符，+3 条垃圾 = 扫描 629）。9 条差集逐条列名（§2.4 B 表）。「0/629」应改述为「**0/620（登记）/ 0/626（含未登记）/ 0/247 个 Class**」 | §2.4 A-B |
| **更正 3** | 补证20 §2.3 C「残余不确定：镜像有 353 处 `bl _swift_dynamicCast`，libswiftCore 内部在投向 `any Hashable` 会走 `swift_conformsToProtocol`」 | **参数位纠正 + 目标类型已全量反查**：本镜像 `swift_dynamicCast` 是 5 参（`x0 dest / x1 src / **x2 srcMetadata** / **x3 targetMetadata** / x4 flags），补证20 记的「x2 参数」不是目标类型。353 站 x3 分布见 §2.3：**0 站 Hashable、0 站 `__SwiftValue`**，唯一 Hashable 系目标 `AnyHashable` 仅 **1 站**（`0x1004c29d4`）⇒ 残余路径从「353 站」缩到「**1 站**」 | §2.3 A-C |
| **更正 4** | 补证20 §2.1 C「146 组：57 命中 P33 / 629 组：0 命中（38.9% vs 0%）」 | **分层后才是决定性数字**：Class **50/50 命中**（Anon 组）vs **0/247 命中**（Module 组）；Struct 仅 7/90 命中；Enum 0/6。⇒ P33 判别符只能从 **ObjC 名表**观测（随 Class 出现），89 个未命中就是「无任何 mangled/ObjC 名（名字全镜像只出现 1 次）」的 83 Struct + 6 Enum，**不是换了判别符**（全镜像只有 `P33_` 一种形态） | §2.2 |
| **更正 5** | 补证20 §2.1 C「144/146… 的 226 全量 0x42：146+77+2+1」 | 与权威表对账成立且在**类型侧**闭合：Parent=Anonymous 的类型 225 = 146（Parent=Module）+ 77（Parent=外层类型）+ 2（Parent=0xC2 匿名）；Anonymous 记录侧 0x42 共 223（146+77），另 2 个 0x42 父为 Anon、1 个父越界仍按补证20 保留 | §2.1 A、§2.4 A |
| **更正 6** | 补证20 §2.3 D / §四-1 对「353 处 dynamicCast 是残余路径」只作定性描述 | 「353 站的 x2/x3 目标元数据反查」本轮补做并给出**可复算的目标类型清单**（89 bind + 61 常量 + 203 动态）；同时给出 4 个 `swift_getTypeByMangledNameInContext*` stub 的**唯一 1 个调用点**地址与形态（懒元数据访问器包装，体内无 `SH`/`SHAASQ` 字面量） | §2.3 A-C |

## 四、未证实

1. **`isUnique` 的运行时消费**：镜像内 223 个 `0x42` Anonymous 记录**零代码引用**（4B rel32 各 1 处全在 Parent 字段、2 处在另一个 Anonymous 的 Parent 字段；fixups 0；`adrp+add` 0）。位语义（bit6）与 `AnonymousContextDescriptorFlags` 的读者只能在 libswiftCore（`MetadataLookup` / `swift_getTypeByMangledName*`）；本轮只能闭合「镜像内零引用面」，**消费点未证实**。
2. **`0x1004c29d4` 的 `AnyHashable` 转换在运行期是否会碰到 `BlockType`**：静态只能定死目标为 `_$ss11AnyHashableVN`、flags=7、位于字典哈希/键桥接语境（`rbit/clz`）；运行期若确实有 `BlockType` 值流经此处，libswiftCore 才可能为 `BlockType` 查 `Hashable` 一致性（进而可能扫 `__swift5_proto` 的 `0x100ac3784 → 0x100981850`）。判据：在 `0x1004c29d4` 下断点 + 看 x26 源元数据是否为 `BlockType`；或对 `0x100981850` 下 watchpoint。
3. **6 条良构但未登记 `__swift5_types` 的描述符**（`EbookWebRuntime` / `ReadiumEPUBSearch` / `LibraryTXTFilter` / `ReaderBackgroundCropGeometry` / `AppUpdateService` / `DER`）的 IRGen 未登记条件未挖（是「仅内部引用不注册」还是「懒注册」需读 `GenMeta.cpp` 的 `addTypeDescriptor` 触发器）。
4. **628 vs 629 的那 1 条**：本轮已把 629 的 9 条非表项全部列出（6 良构 + 3 垃圾），旧脚本不可复现 ⇒ 无法指认补证19 当时排掉的是哪一条；对结论无影响。
5. **libswiftCore 的 `DynamicCast.swift_dynamicCast → AnyHashable` 分支是否调用 `swift_conformsToProtocol`**：本轮 `/tmp/rt_dl` 只有 `Metadata.cpp`/`MetadataLookup.cpp`（无 `DynamicCast.cpp`），只能按上游语义推断。
6. **89 个类型的 `private/fileprivate` 属性**仍只能由 §2.1 的规则推出（强推断），本镜像内无第二个 access-level 观测面。

## 五、本轮新脚本清单（前缀 `r398c_`，均放 `/tmp/txtr/`）

| 文件 | 说明 | 关键产物 |
|---|---|---|
| `/tmp/txtr/r398c_anon6.py` | **条目 1**：`__constg_swiftt` 内在 `(flags&0x1f)==2` 且 `Parent` 解出严格 Module 的位置中筛出 6 条非 0x42 | 6 条地址 + 分类（0xC2 真 Anonymous / 0x02 前驱描述符尾字） |
| `/tmp/txtr/r398c_types.py` | **条目 2/4 权威分母**：`__swift5_types` 1110 条全解 + 与扫描集合做差集 + `__swift5_protos` 104 条 | 620 / 225 / 265 三分；`T - 扫描合集`=265；kind 与 flags 分布 |
| `/tmp/txtr/r398c_p33miss.py` | **条目 2**：146 组内 57 命中 / 89 未命中；对 89 个逐个搜全镜像字形出处并分类是否带判别符 | 89 全 = 「仅描述符名出现 1 次」；分层统计 Class 50/50 命中 vs 0/247 |
| `/tmp/txtr/r398c_cast.py` | **条目 3**：353 处 `bl 0x100976dcc` 的 x3 前向符号模拟（`full.asm` 2,477,266 行、`r176_fstarts` 限界、`r171_fixups`/`r358_binds`/`r368_stubmap` 查名） | `/tmp/txtr/r398c_cast.json`（353 条逐站 x3/x4/det）；89 bind + 61 常量 + 203 动态；AnyHashable 1 站 |
| `/tmp/txtr/r398c_cnt.py` | **条目 4**：689 类型计数差集 + 223 Anonymous 的引用面（rel32 全扫 / fixups rev / 代码 `adrp+add` 合成） | 9 条差集清单；223 记录各 1 处引用（221+2）；fixups 0、代码 0 |

复现命令：

```bash
cd /tmp/txtr
python3 r398c_anon6.py                 # 条目1：6 条非 0x42 记录
python3 r398c_types.py                 # 条目2/4：__swift5_types 1110 条 → 620/225/265
python3 r398c_p33miss.py               # 条目2：57 命中 / 89 未命中 + 判别符出处
python3 r398c_cast.py                  # 条目3：353 站 x3 反查（约 4 分钟，产出 r398c_cast.json）
python3 r398c_cnt.py                   # 条目4：计数差集 + Anonymous 引用面
```

（报告完 · 第 398 轮 C 支 · 补证21）
