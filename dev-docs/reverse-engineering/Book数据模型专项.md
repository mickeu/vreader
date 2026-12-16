# 静页阅读（txt-reader 1.2.10）Book / StoredBookModel 数据模型专项（第95轮）

> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64）。所有 VA 均为 Mach-O 虚拟地址，`fileoff=VA-0x100000000`。结论严格区分“已证实”与“未证实”；字段反射记录的“槽”是 **field descriptor record 序号/地址**，不是稳定对象 ivar 偏移（Swift class 的真实偏移由 metadata 动态给出）。

## 一、Book：27 项业务字段、顺序、类型证据与阅读属性

### 1.1 类型身份和字段表

**已证实：`Book` 的 nominal type descriptor 在 `0x1009d8f2c`，字段描述表在 `0x100aa4f58`。** `meta_all.json` 解出的名称为 `Book`，其 field descriptor header 原始字节为：

```text
0x100aa4f58  90 84 fb ff 00 00 00 00 00 00 0c 00 1b 00 00 00
                                      ^ recordSize=0x0c  ^ fieldCount=0x1b=27
```

每条 field record 为 12 字节；名称相对指针的基址是 record 的 `+8` 字段本身，类型 mangling 相对指针基址是 record 起点。以下表中“类型证据地址”是该 field record 解得的 type-reference VA；反射字符串编码没有全部可逆为可读 Swift 名称，因而仅在有独立指令数据流支持时写具体类型。

|序号/record VA|字段|类型结论|依据（原文/地址）|
|---:|---|---|---|
|0 `0x100aa4f68`|`id`|**未证实具体类型**|type ref=`0x1009eaae0`；本轮没有将其与 `Foundation.UUID` 的 key path 逐项闭合。|
|1 `0x100aa4f74`|`title`|未证实；字符串语义仅由名称可见|type ref=`0x1009ea5da`；不能把字段名当作二进制类型证明。|
|2 `0x100aa4f80`|`author`|未证实；字符串语义仅由名称可见|同上 `0x1009ea5da`。|
|3 `0x100aa4f8c`|`intro`|未证实；字符串语义仅由名称可见|同上 `0x1009ea5da`。|
|4 `0x100aa4f98`|`progress`|**Double**|type ref=`0x1009ea5f6`；更强的数据流：`0x1001bb184 ldr d8,[x25,x8]` 取 journal Double，`0x1001bb194..19c` 物化 key path，`0x1001bb1c4..1c8` 将对象+`d8` 作为 mutation 输入。|
|5 `0x100aa4fa4`|`fileSizeMB`|未证实具体数值类型|type ref=`0x1009ea5f6`；与 progress 相同 ref 只允许说明二者同一静态类型引用，不能单凭字段名把它报告为 Double。|
|6 `0x100aa4fb0`|`importedAt`|**Date（强证据来自构造路径）**|type ref=`0x100a5cdf4`；StoredBook 构造 `0x1001a93d0..` 调 `Foundation.Date.metadata`，随后借 SwiftData Backing setter 填充模型字段。字段级一一 key-path 名未完全恢复，故仅作为构造结构的支持证据。|
|7 `0x100aa4fbc`|`lastReadAt`|**Date**|type ref=`0x100a5cdf4`；回放在 `0x1001bb2a4..2d0` 经 Date value witness 拷贝，`0x1001bb2d8..338` 以第三 key path 写模型，随后 `0x1001bb368 bl SwiftData.ModelContext.save()`。|
|8 `0x100aa4fc8`|`openCount`|未证实具体整数类型|type ref=`0x1009ea598`。|
|9 `0x100aa4fd4`|`totalMinutes`|未证实具体整数类型|type ref=`0x1009ea598`。|
|10 `0x100aa4fe0`|`longestSession`|未证实具体整数类型|type ref=`0x1009ea598`。|
|11 `0x100aa4fec`|`isFinished`|**Bool（字段名之外有 type-ref 独立分组）**|type ref=`0x100a5cd58`；该 ref 与数值组、Date 组不同。未取得该 ref 的可读 mangled 解码，故 Bool 仍应以运行时 metadata 复核。|
|12 `0x100aa4ff8`|`finishedAt`|未证实；高概率为可选日期但本轮不作事实|type ref=`0x100a5d31c`。|
|13 `0x100aa5004`|`totalReadingSeconds`|未证实具体数值类型|type ref=`0x100a5cf28`。|
|14 `0x100aa5010`|`legacyReadingSeconds`|未证实具体数值类型|同上 `0x100a5cf28`。|
|15 `0x100aa501c`|`rating`|未证实具体数值类型|type ref=`0x1009ea598`。|
|16 `0x100aa5028`|`review`|未证实；字符串语义仅由名称可见|type ref=`0x1009ea5da`。|
|17 `0x100aa5034`|`accentHex`|未证实；名称显示色值文本意图，不构成类型证据|type ref=`0x100a141f6`。|
|18 `0x100aa5040`|`accent`|未证实|type ref=`0x100a78b68`。|
|19 `0x100aa504c`|`format`|`BookFormat` 或等价枚举：**未完全证实**|type ref=`0x1009ead4e`；另有独立 enum descriptor `BookFormat`=`0x1009d9118`、fields=`txt,pdf,epub,markdown,mobi,azw,azw3`，但未取到这一 field record 到该 descriptor 的直接指针闭合。|
|20 `0x100aa5058`|`contentPath`|未证实；路径文本语义仅由名称可见|type ref=`0x100a5ce58`。|
|21 `0x100aa5064`|`originalContentPath`|未证实；路径文本语义仅由名称可见|同上 `0x100a5ce58`。|
|22 `0x100aa5070`|`contentVersion`|未证实具体整数类型|type ref=`0x1009ea598`。|
|23 `0x100aa507c`|`fileSignature`|未证实|type ref=`0x100a5ce58`。|
|24 `0x100aa5088`|`textEncodingRawValue`|未证实具体整数/枚举类型|type ref=`0x100a112ea`。|
|25 `0x100aa5094`|`readingOffset`|**`UInt64?`**|type ref=`0x100a5d2b4`；回放 `0x1001bb214..228` 读取 8-byte value 与 tag byte，`0x1001bb230..290` 用第二 key path 提交；journal encoder `0x1001b9bdc..1b9c04` 明确调 `encodeIfPresent...UInt64`。|
|26 `0x100aa50a0`|`deletedAt`|未证实；可选日期仅为名称/类型分组推想，禁止当事实|type ref=`0x100a5d31c`。|

**Book 字段原始顺序已闭合。** 上表即 `0x100aa4f58+0x10` 起、stride `0x0c` 的 27 条 record 顺序，而不是从 UI 字符串或源代码猜出的排序。

### 1.2 `progress` 与 `readingOffset`：两个不同坐标系

**已证实：二者的值 ABI 和持久化 key path 不同。**

* `progress`：`0x1001bb184 ldr d8,[x25,x8]` 从回放记录取浮点，`0x1001bb194..19c` 取 key path `0x100981250`，`0x1001bb1c4..1fc` 传入 `d8` 给 observation/SwiftData mutation 桥 `0x100972b3c`。
* `readingOffset`：`0x1001bb214..228` 取 8-byte payload 加 tag byte，`0x1001bb230..238` 取另一个 key path `0x100981570`，`0x1001bb260..290` 传入 optional 值给同一 mutation 桥；编码端 `0x1001b9bdc..1b9c04` 是 `UInt64?` 专用 `encodeIfPresent`。
* 第三项为 `lastReadAt`：`0x1001bb2d8..338`；三项结束后 `0x1001bb368 bl SwiftData.ModelContext.save()`。

**已证实：progress 的上游上报有 0..1 规整、百分等级量化和差值阈值。** 既有直接调用链为 `0x10017f4c4/0x1001801ec → 0x10013ecb0 → 0x1001a696c`；在这条上游的已取证代码中，progress 被规整至 `0..1`，按百分等级量化，且仅 `abs(Δ)>0.001` 进入提交（见 `进度写入-补证7.md` 的指令级记录）。因此 `progress` 是归一化阅读位置/比例的强证据，不是字符偏移。

**未证实：`readingOffset` 的单位。** `UInt64?` 只证明其是可空的 64-bit 无符号位置；尚无 TXT 字符索引、UTF-8 字节偏移、UTF-16 offset、PDF page/point、EPUB CFI 的生产者数据流与其闭合。不得实现为任一种具体编码单位。

### 1.3 结构性伪代码（可实现边界）

```c
// 仅表达已闭合的回放 mutation；model owner 经 Swift 泛型擦除，业务字段名由
// Book / StoredBookModel descriptor 与三条 key-path 的数据流对齐。
if (journal.bookID == targetID) {
    model.progress = journal.progress;              // Double
    model.readingOffset = journal.offset;           // UInt64?
    model.lastReadAt = journal.lastReadAt;          // Date
    try modelContext.save();
}
```

依据：UUID 比较 `0x1001bb040..04c`；三组 setter `0x1001bb184..1fc`、`0x1001bb214..290`、`0x1001bb2a4..338`；save `0x1001bb368`。此伪代码**不**主张 offset 单位，也不把 journal 内其它键写入 Book。

## 二、StoredBookModel：28 项 backing 字段，与 Book 的对应关系

### 2.1 descriptor 与完整字段表

**已证实：`StoredBookModel` descriptor=`0x1009d8d1c`，field descriptor=`0x100aa4d1c`，fieldCount=28。** header 原始字节：

```text
0x100aa4d1c  bc f7 f6 ff 00 00 00 00 01 00 0c 00 1c 00 00 00
                                      ^ recordSize=0x0c  ^ 28
```

record 顺序如下（每项均由 `0x100aa4d1c+0x10+i*0x0c` 解析得到）：

|序号/record VA|字段|与 Book 的关系|
|---:|---|---|
|0 `0x100aa4d2c`|`_id`|对应 `Book.id`|
|1 `0x100aa4d38`|`_title`|对应 `title`|
|2 `0x100aa4d44`|`_author`|对应 `author`|
|3 `0x100aa4d50`|`_intro`|对应 `intro`|
|4 `0x100aa4d5c`|`_progress`|对应 `progress`|
|5 `0x100aa4d68`|`_fileSizeMB`|对应 `fileSizeMB`|
|6 `0x100aa4d74`|`_importedAt`|对应 `importedAt`|
|7 `0x100aa4d80`|`_lastReadAt`|对应 `lastReadAt`|
|8 `0x100aa4d8c`|`_openCount`|对应 `openCount`|
|9 `0x100aa4d98`|`_totalMinutes`|对应 `totalMinutes`|
|10 `0x100aa4da4`|`_longestSession`|对应 `longestSession`|
|11 `0x100aa4db0`|`_isFinished`|对应 `isFinished`|
|12 `0x100aa4dbc`|`_finishedAt`|对应 `finishedAt`|
|13 `0x100aa4dc8`|`_totalReadingSeconds`|对应 `totalReadingSeconds`|
|14 `0x100aa4dd4`|`_legacyReadingSeconds`|对应 `legacyReadingSeconds`|
|15 `0x100aa4de0`|`_rating`|对应 `rating`|
|16 `0x100aa4dec`|`_review`|对应 `review`|
|17 `0x100aa4df8`|`_accentHex`|对应 `accentHex`|
|18 `0x100aa4e04`|`_format`|对应 `format`|
|19 `0x100aa4e10`|`_contentPath`|对应 `contentPath`|
|20 `0x100aa4e1c`|`_originalContentPath`|对应 `originalContentPath`|
|21 `0x100aa4e28`|`_contentVersion`|对应 `contentVersion`|
|22 `0x100aa4e34`|`_fileSignature`|对应 `fileSignature`|
|23 `0x100aa4e40`|`_textEncodingRawValue`|对应 `textEncodingRawValue`|
|24 `0x100aa4e4c`|`_readingOffset`|对应 `readingOffset`|
|25 `0x100aa4e58`|`_deletedAt`|对应 `deletedAt`|
|26 `0x100aa4e64`|`_$backingData`|Book 没有同名业务字段|
|27 `0x100aa4e70`|`_$observationRegistrar`|Book 没有同名业务字段|

**已证实：前 26 个字段是逐项同序的下划线镜像，额外两个是持久化/观察基础设施字段。** 证据不止名称：`StoredBookModel` 类 metadata accessor 在 `0x1001ad890`，它把 descriptor `0x1009d8d1c` 交给通用 metadata 例程；构造路径中：

```asm
0x1001a9530  bl SwiftData.PersistentModel...createBackingData...
0x1001a957c..9584  SwiftData.Backing...setValue(forKey:to:)
0x1001ad7d4..7d8   add x8,x19,[metadata+0x180]; bl ObservationRegistrar.init
```

中文解释：类实例被 SwiftData backing data 与 Observation registrar 初始化，故 `_` 字段不是一个单纯手写 DTO 的命名风格，而是实际参与 SwiftData/Observation 的 storage 形态。

**边界：`@Model macro` 源级注解未作为可读源文本存留。** 因为 `StoredBookModel` 的 PersistentModel/Backing/Observation 指令链已经直接存在，能报告“SwiftData 持久模型实现”；但“源代码恰写作 `@Model class StoredBookModel`”是编译前源级形式，二进制不能逐字证明。此表中“macro 生成”仅可作为**推断**：依据是 `$backingData`/`$observationRegistrar` 命名加上述 SwiftData API；不得提升为事实。

## 三、SwiftData、schema 与持久化 CRUD

### 3.1 SwiftData 接入和 Book schema 的已闭合事实

**已证实：二进制导入并实际调用 SwiftData ModelContext。** 导入桩地址由 `rabin2 -i`：

```text
0x100974588  SwiftData.ModelContext.save()
0x100974594  SwiftData.ModelContext.fetch(_:)
0x1009745a0  SwiftData.ModelContext.delete(_:)
0x1009745ac  SwiftData.ModelContext.insert(_:)
0x1009745c4  SwiftData.ModelContext.container.getter
0x10097460c  SwiftData.FetchDescriptor.init(predicate:sortBy:)
0x100974084  SwiftUI.Scene.modelContainer(for:inMemory:isAutosaveEnabled:isUndoEnabled:onSetup:)
```

**已证实：App Scene 使用 `modelContainer` SwiftUI 修饰符。** `0x100439698` 直接 `bl SwiftUI.Scene...modelContainer(for:inMemory:isAutosaveEnabled:isUndoEnabled:onSetup:)`。该调用实参中 `w2=0, w3=1, w4=0`（`0x100439684..690`），但在未取得 ABI 对应每个 Boolean 的严格寄存器/默认参数语义前，不把它翻译为“内存/自动保存/撤销”的具体开关结论。

**已证实：Book/StoredBookModel 是至少一个 SwiftData schema 实体，不存在已取证的 Book 跨模型 relationship 字段。**

* `Book` 的 27 条 field records 与 `StoredBookModel` 26 条业务 backing records 已逐一列出；没有名为 relation、children、bookmarks 等的 Book field record。
* `Bookmark` 是单独 nominal type：descriptor `0x1009d91a8`，fields=`id,bookId,offset,title,previewText,chapterTitle,createdAt,updatedAt`；`BookTextSearchResult` 也有 `bookId`；这些仅证明独立结构含 `bookId`，**未证实** SwiftData relationship（没有 relationship metadata / getter-setter 链）。
* 其它可见模型/业务类型还包括 `EbookBookmark`、`ArchivedReadingBook` 等（`meta_all.json`），但没有完成全 app 的 `PersistentModel` conformance table 复原。因此“schema 只有 Book 一个实体”未证实。

### 3.2 查询、创建/导入、删除

**已证实：存在 `FetchDescriptor + Predicate + fetchLimit=1 + ModelContext.fetch` 的 Book 持久化查询路径。**

```asm
0x1001b4f20  bl Foundation.Predicate...init
0x1001b4f88  bl SwiftData.FetchDescriptor.init(predicate:sortBy:)
0x1001b4f8c..9c  mov w0,#1; mov w1,#0; bl FetchDescriptor.fetchLimit.setter
0x1001b4fb4  bl SwiftData.ModelContext.fetch
```

中文解释：该函数先查询持久模型，limit 明确设为 Optional.some(1)，随后取 fetch 返回；它不是单纯对内存数组过滤。Predicate 比较的字段 key path 在 stripped 泛型中没有可读名称，所以“按 id / path / signature 查询”均未证实。

**已证实：找不到既有结果时，代码分配 `StoredBookModel`、运行其 SwiftData backing 初始化，并插入 ModelContext。** 两个插入点：

```asm
# 创建路径 A
0x1001b5894  bl 0x1001ad890                ; StoredBookModel metadata
0x1001b58ac  bl swift_allocObject
0x1001b58bc  bl 0x1001a93d0                ; 初始化 backing 与字段
0x1001b58e8  bl SwiftData.ModelContext.insert

# 创建路径 B
0x1001b6034  bl 0x1001ad890
0x1001b6044  bl swift_allocObject
0x1001b6054  bl 0x1001a93d0
0x1001b6084  bl SwiftData.ModelContext.insert
```

在路径 A，前置 `0x1001b5858 bl 0x1001b4da4` 为 fetch；`0x1001b5868 cbz x0,0x1001b587c` 仅在没有取到模型时落入构造/insert 块。故“查询后缺失则创建并插入”闭合。

**已证实：存在遍历后调用 `ModelContext.delete` 的持久删除路径。**

```asm
0x1001b6194  bl 0x1001b4da4               ; 对当前条目查询
0x1001b61bc  cbz x24,0x1001b6130          ; 无结果跳过
0x1001b61f8  bl SwiftData.ModelContext.delete
0x1001b621c  bl SwiftData.ModelContext.hasChanges
0x1001b6220  tbz w0,#0,0x1001b6268        ; 无更改则不提交
0x1001b6224..234  间接调用保存 closure
```

中文解释：当前二进制确有删除持久模型、检测 dirty、再经保存闭包提交的流程。delete 的调用参数来自查询结果 `x24`，不是文件路径直接传入。

**未证实：上述创建/删除入口的 UI 操作名称。** 因函数符号被 strip，虽然它们具有“查询→创建/insert”和“查询→delete”的模型生命周期，但没有一条直接 UI-to-function 边能把前者命名为“导入按钮”、后者命名为“书架删除按钮”。不要把两者等同于某个页面的唯一行为。

### 3.3 进度回放与持久化提交

**已证实：journal 回放成功匹配 UUID 后，三项模型 mutation 后直接 `ModelContext.save()`。**

```asm
0x1001bb040..04c  Foundation.UUID.== ; 不匹配跳过
0x1001bb1fc       bl 0x100972b3c     ; progress Double mutation
0x1001bb290       bl 0x100972b3c     ; readingOffset UInt64? mutation
0x1001bb338       bl 0x100972b3c     ; lastReadAt Date mutation
0x1001bb368       bl SwiftData.ModelContext.save()
```

提交 journal 的对称链也已闭合：`ReaderView` 状态闭包 `0x10013ecb0 → 0x1001a696c → 0x1001b5118 → 0x1001b5788 Dispatch.async → JSONEncoder/Data.write`。Writer queue 在 `0x1001ba41c..4ec` 创建，label 原文为 `reader.progress-persistence`，QoS=`userInitiated`。

## 四、其它属性的可证实边界、Book 生命周期结论与待验证项

### 4.1 title / author / format / 路径 / 时间 / cover

**已证实的字段存在与字面业务边界：**

* 元数据字段：`title, author, intro, fileSizeMB, importedAt, lastReadAt` 分别为 `0x100aa4f74/80/8c/a4/b0/bc` records。
* 阅读统计与完成状态：`openCount,totalMinutes,longestSession,isFinished,finishedAt,totalReadingSeconds,legacyReadingSeconds` 是连续 records `0x100aa4fc8..0x100aa5010`。
* 书评外观：`rating,review,accentHex,accent` 是 `0x100aa501c..5040`。
* 文件身份/格式：`format,contentPath,originalContentPath,contentVersion,fileSignature,textEncodingRawValue` 是 `0x100aa504c..5088`。
* 可恢复进度/软删除候选：`readingOffset,deletedAt` 是 `0x100aa5094/0a0`。

**已证实：format enum 有 7 个编译期 case。** `BookFormat` descriptor `0x1009d9118` 的 field descriptor 列出 `txt,pdf,epub,markdown,mobi,azw,azw3`；StoredBook 初始化 `0x1001a9d20..dbc` 比较 format tag 并 materialize `TXT`、`EPUB`、`MOBI`、`MD`、`AZW`、`AZW3` 字符串（例如 `0x1001a9d80..8c` 为 TXT，`0x1001a9d90..9c` 为 EPUB，`0x1001a9da0..ac` 为 MOBI）。这证明 format 有上述 case 的实际格式字符串消费；仍未在指令层将 `Book.format` record 的 type ref 与 enum descriptor直接绑定，故“Book.format 就是此 enum”保留为待验证。

**未证实：Book 有封面二进制/cover URL 字段。** Book 的 27 字段表没有 `cover`、`coverURL`、`coverPath` 或 blob 字段。`BookCoverView` 是另一个 SwiftUI view，descriptor `0x1009d9d2c`、fields 包含 `book,_epubCover,_loadedCoverIdentity`；这只能证明 UI 有 EPUB cover 加载状态，不能反推 Book 数据模型本身保存 cover。

**未证实：`contentPath` 与 `originalContentPath` 的 URL/path 类型、沙盒位置、是否 bookmark；`fileSignature` 的算法；`contentVersion` 的递增规则；`deletedAt` 是否实现软删除。** 反射字段名称和 type ref 地址不足以回答这些语义问题。

### 4.2 生命周期归纳（仅已闭合边）

```text
持久化查询：Predicate → FetchDescriptor(limit=1) → ModelContext.fetch
                                       │
                           命中        │未命中
                             │          ▼
                             │  alloc StoredBookModel
                             │  → SwiftData backing/Observation 初始化
                             │  → ModelContext.insert
                             └────► hasChanges → 保存 closure（若有修改）

阅读进度：ReaderView closure → journal JSON async write
          journal decode → UUID match → progress / readingOffset / lastReadAt
          → ModelContext.save

删除：遍历项 → fetch → 有结果则 ModelContext.delete
      → hasChanges → 保存 closure
```

上述图每条箭头的地址见第三节；“持久化查询”与“创建/删除”在同一 `LibraryBookPersistence` / `StoredBookModel` 代码簇中，且 `LibraryBookPersistence` descriptor=`0x1009d8d6c`、fields=`commit,known,models`（fielddesc=`0x100aa4e7c`）。**未证实** `known/models` 的准确容器类型或与书架 UI 的一一对应。

### 4.3 待验证项与下一步建议

1. **字段类型闭合：** 在 `swift_getKeyPath`/metadata runtime hook 中打印 Book 27 个 type ref（重点 `id`、时间、整数、Bool、路径、format）；不要从 field 名猜 String/Date/Int。
2. **schema 全量：** hook `Scene.modelContainer` 的 model type array，或抓 `PersistentModel.schemaMetadata`，列出容器内所有实体；当前只能确证至少包含此 SwiftData 模型实现，不能宣称只有 Book。
3. **关系与软删除：** 对 `Bookmark.bookId`、`Book.deletedAt` 的所有 key-path setter/read xref 追踪；没有 Relationship metadata 前，禁止实现 ORM relationship 或过滤规则。
4. **导入/删除 UI：** 在 `0x1001b58e8/0x1001b6084/0x1001b61f8` 断点记录 LR/SwiftUI action；可把“模型创建/删除”钉回实际按钮或批处理入口。
5. **offset 单位：** 在 TXT、EPUB、PDF 各翻页/定位处跟踪写入 journal 的 Optional `UInt64` 生产值，对照文本编码、页面与 CFI；当前只可安全保存原样 `UInt64?`。
6. **cover：** 追踪 `BookCoverView._epubCover` 的 producer 和文件读操作；Book metadata 中无 cover 字段，不应在兼容模型中臆造持久字段。
