# PDF 与 Markdown 补证 19：`0x10002d448` 的 56 字节捕获块字段解码 + `EbookPreviewView` 实例创建链（第 185 轮）

> 轮次：185。素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，基址 0x100000000，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信来源）、`/tmp/txtr/fieldmd.txt`、`/tmp/txtr/r171_fixups.pkl` + `r175_macho.py`。
> 上游：`PDF与Markdown-补证18.md`（重点：2.2 `_ContiguousArrayStorage<BookNoteGroup>`、2.4 `0x10002d448` 的身份、4.x EbookPreviewView 引用全景、6 节「未证实 A/B」）。
> 本轮两件主攻：(1) `0x10002d448` 的 56 字节捕获块逐字段含义（走 `__swift5_fieldmd` FieldRecord 解字段名/类型/偏移）；(2) `EbookPreviewView` 实例创建链（0x10005c9b4 → 0x1000601f4 → 0x1000b7a60 及兄弟）。

（流式落盘：先写骨架，逐节补结论。）

## 0. 结论速览

1. **【更正 · 关键】FieldDescriptor 的实测布局不是「头 0x18 + 记录 12 B = [名][类型][flags]」，而是「记录数组自 fd+0x10 起、每条 12 B：`fd+0x10+12i+4` = 类型 rel、`fd+0x10+12i+8` = 字段名 rel、`fd+0x10+12i` = 0/2 小整数（FieldRecordFlags 位，即 flags 在前、类型/名在后；详见 §2.2 的边界证明）」**。依据：EbookReaderView 的 FieldDescriptor `0x100aa3018`（NumFields=70）按此布局解出 70/70 个可读标识符字段名（`book`、`_settings`、`onProgressChange`、`onOpened`、…、`_themeRevision`），类型字全部落在 `__TEXT,__swift5_typeref` 的符号化记录上（`yyc`、`ySbc`、`[02]…`）。同一布局在 PageCurlReaderView（`0x100aaa474`）上复现：记录 0 的名字字在 `0x100aaa48c`，rel 指向 `0x100a99107` = 原文 `pageMode`（与 `EPUB-完整实现-补证20.md` §2.7 记的「第 1 条名字落在 0x100a99107」**同一地址**，即该轮实际读到的是每条的**第 2 个字**，把 flags 当成了类型）。这一条同时解释了补证 20 §2.8 的 5 处「类型串与跨度矛盾」——那是**错位一格的假矛盾**（详见 §2.5）。
2. **`0x10002d448` 的 `ldrsw x8,[x0,#0xcc]`（x0=EbookReaderView 元数据）对应字段向量下标 47**：（`(0xcc − 0x10)/4 = 0xbc/4 = 47`）⇒ **EbookReaderView 第 47 号字段 = `_searchReturnWindow`**（`@State var searchReturnWindow` 的存储属性，类型 = `State<X>`，`X` 为 56 B 结构体）。70 个字段名已全解（§2.3）。
3. **元数据侧证实「偏移向量静态为 0」**：EbookReaderView 的类型上下文描述符 = `0x1009d7d74`（name `0x10097ba50` = "EbookReaderView"，accessor `0x1000a1a40`，Fields rel `0x000cb294` → `0x100aa3018`，NumFields `0x46`=70，FieldOffsetVectorOffset `2`）；其元数据模板在 `0x100b6e810`（kind `0x200` = Struct，+0x08 rebase → 描述符），**+0x10 起 70 个 u32 全为 0**。⇒ 该结构体的字段字节偏移不是静态常量，而是运行时由 `swift_getSingletonMetadata`（stubmap 实证：`0x100976eec = swift_getSingletonMetadata`，被共享访问器 thunk `0x10002aad8` 尾调）完成布局后写入。**所以「第 47 号字段的字节偏移」不能从静态镜像直接读出，必须按 70 个字段类型逐个算布局**（§2.6 给出实测原值；注：只算出了 `ReaderSearchReturnWindow` 的偏移表，EbookReaderView 70 字段偏移表因第 2 条原因未算）。
4. **56 字节捕获块 = 一个 `State<ReaderSearchReturnWindow?>` 值**，逐字含义：`+0x00 distance: Double`（8 B）｜`+0x08 lastPosition: Position?`（0x20 = 32 B，含 tag）｜`+0x28 scrollPositions: [String: Double]`（8 B，**Swift Dictionary = bridge 对象** ⇒ 对应 `swift_bridgeObjectRetain`）｜`+0x30` 第 7 字 = **类引用**（被 `swift_retain` 无条件持有；两种解释见 §2.8，列入未证实）。`ReaderSearchReturnWindow` 自身 3 字段 48 B（VWT 实测 size 0x30 / stride 0x30 / flags 0x30007）。
5. **`EbookPreviewView` 是值类型（Kind 17 Struct），不存在 `swift_allocObject`/`__allocating_init` 式实例创建**：其「创建」= 把访问器 `0x1000b7a60` 当 **x2** 传给两个**本镜像私有值拷贝 thunk** `0x100029670`（走 `vwt[0x10]`）/ `0x10002962c`（走 `vwt[0x20]`），7 处 `adrp+add` 引用全是这两个调用的 x2 实参（§3.2 三处逐指令实证）。`0x10005c9b4`/`0x10005e498`/`0x1000601f4` 里的 `swift_allocObject`（`0x10005d134`/`0x10005d574`/`0x10005e688`/`0x100060298`）分配的是**闭包上下文**（x0 = `0x100b22220`/`0x100b22248`/`0x100b220b8`，size 由 VWT flags 高位算出），不是视图实例。

## 1. 方法（可复算）

- **读 asm**：`r185_lib.asm_range(lo,hi)`，用 `r185_asm.idx`（每 128 行一个索引项）二分定位文件偏移后顺序读，避免 101 MB 全量载入。`full.asm` 行格式实测为 `ADDR:` + 若干空格 + `\t` + `MNEMONIC` + `\t` + `OPERANDS`（**地址后带冒号且空格与 TAB 混排**，直接 `split('\t')` 会拿到空地址，须 `strip().rstrip(':')`）。
- **读二进制**：`r185_lib.u8/u16/u32/s32/u64/rd/cstr`；链式 fixup 用 `r171_fixups.pkl['fix']`（35312 条，值形如 `('rebase', vaddr)` / `('bind', ordinal, 符号名)`）；stub 符号名用 `stubmap.json`（1860 条）。
- **fieldmd 解码规则（本轮定型，可直接实现）**：
  ```
  FieldDescriptor @fd:
    +0x00  int32  MangledTypeName (相对本字段地址)  -> fd+0x00+rel
    +0x04  int32  Superclass      (相对本字段地址)
    +0x08  u16    Kind (0=Struct) / u16 FieldRecordSize (=12)
    +0x0c  u32    NumFields
    +0x10 + 12*i + 0  u32    FieldRecordFlags（实测仅见 0 / 2）
    +0x10 + 12*i + 4  int32  字段类型的 mangled 名（相对本字段地址）
    +0x10 + 12*i + 8  int32  字段名（相对本字段地址；直接相对，落点可为奇数地址）
  ```
- **符号化 mangled 记录**（`__TEXT,__swift5_typeref`）：`[0x01|0x02][int32 rel][后缀 ASCII…]`，`target = 记录内该 rel 字段自身地址 + rel`。`0x02` 落点通常是 `__DATA_CONST` 元数据槽（槽上 chained fixup：`bind` → 外部 dylib 的 `…Mn` nominal 描述符符号，如 `_$s7SwiftUI5StateVMn`；`rebase` → 本镜像内的 nominal 描述符，如 `0x1009d908c`）；`0x01` 直接落本镜像描述符（如 `0x1009d90a8`）。后缀是标准 mangled 文本：`y`=泛型实参开始、`G`=结束、`Sg`=Optional、`Sb`=Bool、`Si`=Int、`Sd`=Double、`SS`=String、`SD`=Dictionary、`yyc`=`() -> ()`、`c`=函数尾。
- **fieldmd 边界校验法**：`fd + 0x10 + 12*NumFields` 处必须正好是下一个对象（下一个 FieldDescriptor 或对齐数据），三个描述符逐一验证（§2.2）。

## 2. `0x10002d448` 的 56 字节捕获块：逐字段解码

### 2.1 取证链总览

```
0x10002d484  mov  x0,#0
0x10002d488  bl   0x1000a1a40        ; EbookReaderView 元数据访问器
0x10002d48c  ldrsw x8,[x0,#0xcc]     ; 字段偏移向量[47]   ← 本轮主角
0x10002d490  add  x8,x20,x8          ; x20 = EbookReaderView 值捕获区基址
0x10002d494  ldp  x9,x10,[x8]        ; 拷 7 个字 = 56 B（+0x00…+0x37）
…
0x10002d4ac  ldr  x0,[x8,#0x30]      ; 第 7 字
0x10002d4c4  bl   0x100977048        ; swift_retain(第 7 字)
0x10002d4c8  mov  x0,x20             ; x20 已在 0x10002d4a4 载入 = 第 6 字 [x8,#0x28]
0x10002d4cc  bl   0x100976d18        ; swift_bridgeObjectRetain(第 6 字)
```

### 2.2 【更正】FieldDescriptor 记录布局的实测判定

| 字段描述符 | NumFields | `fd+0x10+12N` | 该处原文（hex） | 说明 |
|---|---|---|---|---|
| EbookReaderView `0x100aa3018` | 70 | **0x100aa3370** | `ac 3f f6 ff 00 00 00 00 00 00 0c 00 04 00 00 00` | 新 FieldDescriptor 头：mangled rel `0xfff63fac`、super 0、kind 0 / recsize `0x0c`、NumFields=4 |
| ReaderSearchReturnWindow `0x100aa5538` | 3 | **0x100aa556c** | `be f1 f6 ff 00 00 00 00 02 00 0c 00 02 00 00 00` | 新 FieldDescriptor 头：mangled rel `0xfff6f1be`、super 0、kind 2 / recsize `0x0c`、NumFields=2 |
| PageCurlReaderView `0x100aaa474` | 26 | **0x100aaa5bc** | `be 0a fe ff 00 00 00 00 00 00 0c 00 02 00 00 00` | 新 FieldDescriptor 头：mangled rel `0xfffe0abe`、super 0、kind 0 / recsize `0x0c`、NumFields=2 |

⇒ 三个描述符都是「恰好 N 条 12 B 记录 + 紧跟下一描述符」，**没有末条例外**。上游看到的「末条例外（类型在 +4、flags 在 +8=0）」正是按「记录从 `fd+0x18` 起」对齐的产物：那样每条的「flags 位」落在 `fd+0x18+12i+4`（= 下一条的 type 字），末条再偏就撞上下一描述符的首字（指针值，如 EbookReaderView 末条读到 `0xfff63fac`、PageCurlReaderView 末条读到 `0xfffe0abe`、ReaderSearchReturnWindow 末条读到 `0xfff6f1be` —— 三个都恰好是紧随其后的描述符的 mangled 名 rel，**这就是错位的铁证**）。**记录真实起点 = `fd+0x10`**；name 物理地址恒为 `fd+0x18+12i`（与上游记的地址一致），type 恒为 `fd+0x14+12i`，flags 恒为 `fd+0x10+12i`。

### 2.3 EbookReaderView 的 70 个字段（fieldmd 全解）

`fd = 0x100aa3018`。类型列写「`State<…>`（`[02]→地址`）」者为符号化记录，`[02]→0x100b1c068` = GOT 槽 bind #1681 `_$s7SwiftUI5StateVMn`（即 `SwiftUI.State`）；带后缀原文的按后缀语法判定。

| # | 字段名 | 类型（mangled 原文 / 解出） | flags |
|---|---|---|---|
| 0 | `book` | `[02]→0x100a5d3e8` | 0 |
| 1 | `_settings` | `[02]→0x100a5d3f4` | 2 |
| 2 | `onProgressChange` | `ySd_…`（含 Double 的闭包） | 0 |
| 3 | `onOpened` | `yyc` = `() -> ()` | 0 |
| 4 | `onReadingSessionEnd` | `[02]→0x1009eb208` | 0 |
| 5 | `onFinish` | `yyc` | 0 |
| 6 | `onUnfinish` | `yycSg` | 0 |
| 7 | `initialSearchTarget` | `[02]→0x1009eabee` + `Sg` | 2 |
| 8 | `onRequestClose` | `yycSg` | 0 |
| 9 | `_dismiss` | `[02]→0x100a5d37c` | 0 |
| 10 | `_scenePhase` | `State<…>`（`[02]→0x1009eb1e8`） | 0 |
| 11 | `_publication` | `State<…>`（`[02]→0x1009eb210`） | 0 |
| 12 | `_catalog` | `State<…>`（`[02]→0x1009eb220` + `ySay…GG`） | 0 |
| 13 | `_selectedCatalogID` | `[02]→0x100a5d524` + `ySiSgG` = `State<Int?>` | 0 |
| 14 | `_source` | `State<…>`（`[02]→0x1009eb1a8`） | 0 |
| 15 | `_state` | `State<…>`（`[02]→0x1009eb232`） | 0 |
| 16 | `_navigationID` | `[02]→0x100a5d358` | 2 |
| 17 | `_pageTurnRequest` | `[02]→0x1009eb1b8` + `y[01]…SgG` | 2 |
| 18 | `_errorMessage` | `[02]→0x100a5d4ac` + `ySSSgG` = `State<String?>` | 2 |
| 19 | `_showMarks` | `[02]→0x1009eb240` + `ySbG` = `State<Bool>` | 2 |
| 20 | `_marksTab` | `State<…>`（`[02]→0x1009eb24a`） | 2 |
| 21 | `_showBookmarks` | `State<Bool>` | 0 |
| 22 | `_showContents` | `State<Bool>` | 2 |
| 23 | `_pageCount` | `State<Int>`（`ySiG`） | 2 |
| 24 | `_pdfDocument` | `[02]→0x1009eb262` + `ySo11PDFDocumentCSgG` = `State<PDFDocument?>` | 2 |
| 25 | `_readerReady` | `State<Bool>` | 2 |
| 26 | `_hasRenderedEPUBPage` | `State<Bool>` | 2 |
| 27 | `_saveTask` | `[02]→0x100a5d3c8` + `yScTyyt…`（`State<Task…?>` 级） | 2 |
| 28 | `_showSettings` | `State<Bool>` | 2 |
| 29 | `_showDisplay` | `State<Bool>` | 2 |
| 30 | `_sessionAccumulator` | `State<…>`（`[02]→0x100a5d550`） | 2 |
| 31 | `_readingActivityClock` | `State<…>`（`[02]→0x1009eb27c`） | 2 |
| 32 | `_sessionStartProgress` | `State<Double>`（`ySdG`） | 2 |
| 33 | `_previousIdleTimer` | `State<Bool?>`（`ySbSgG`） | 2 |
| 34 | `_isVisible` | `State<Bool>` | 2 |
| 35 | `_markedFinished` | `State<Bool>` | 2 |
| 36 | `_finishAnimationVisible` | `State<Bool>` | 2 |
| 37 | `_finishAnimationTask` | `State<Task…?>` | 2 |
| 38 | `_settingsPanelHeight` | `State<…>`（双参 `y…y…G`） | 2 |
| 39 | `_readerHeight` | 同 38 | 2 |
| 40 | `_readerWidth` | 同 38 | 2 |
| 41 | `_showSearch` | `State<Bool>` | 2 |
| 42 | `_selectionSearchQuery` | `State<String>`（`ySSG`） | 2 |
| 43 | `_pendingEPUBNote` | `State<…?>` | 2 |
| 44 | `_searchTarget` | `State<…>` | 2 |
| 45 | `_searchOrigin` | `State<…>` | 2 |
| 46 | `_searchReturnLocation` | `State<…>` | 2 |
| **47** | **`_searchReturnWindow`** | **`SwiftUI.State<ReaderSearchReturnWindow?>`**（§2.4） | **2** |
| 48 | `_pdfLocationProvider` | `State<…>`（含 `ycSg` 嵌套泛型） | 2 |
| 49 | `_bottomControlsHeight` | `State<…>` | 2 |
| 50 | `_controlsVisible` | `State<Bool>` | 2 |
| 51 | `_openingPageHasChanged` | `State<Bool>` | 2 |
| 52 | `_displayedNightMode` | `State<Bool?>` | 2 |
| 53 | `_epubCanvas` | `State<…>` | 2 |
| 54 | `_epubSnapshot` | `State<…>` | 2 |
| 55 | `_foregroundCanvas` | `State<…>` | 2 |
| 56 | `_foregroundPaintTask` | `State<Task…?>` | 2 |
| 57 | `_continuousWebSession` | `State<…>`（`[02]→0x100a5d358`） | 2 |
| 58 | `_searchCanvasSnapshot` | `State<…>` | 2 |
| 59 | `_searchRevealTask` | `State<Task…?>` | 2 |
| 60 | `_searchPresentationActive` | `State<Bool>` | 2 |
| 61 | `_marksPresentationActive` | `State<Bool>` | 2 |
| 62 | `_autoInterval` | `State<Int>` | 2 |
| 63 | `_autoScrollSpeed` | `State<Double>`（`[02]→0x100a5d3b4` + `ySdG`） | 2 |
| 64 | `_autoRunning` | `State<Bool>` | 2 |
| 65 | `_autoCanResume` | `State<Bool>` | 2 |
| 66 | `_autoTask` | `State<Task…?>` | 2 |
| 67 | `_themeRevealTask` | `State<Task…?>` | 2 |
| 68 | `_previousThemeSettings` | `State<…>` | 2 |
| 69 | `_themeRevision` | `State<…>`（`[02]→0x100a5d358`） | 2 |

字段名 70/70 全部是原文可读标识符（无一条靠猜）；逐条原始地址/rel 值见 `/tmp/txtr/r185_fields.txt`。

### 2.4 第 47 号字段 = `_searchReturnWindow`，类型解码全过程

- 记录 47 物理地址：`0x100aa3018 + 0x10 + 12*47 = 0x100aa325c`；三字原文 `flags`、`0xfffba200`（type rel）、`0xffff02fc`（name rel）。
- name：`0x100aa3264 + (int32)0xffff02fc = 0x100aa3264 − 0xfd04 = 0x100a93560` → 原文 `_searchReturnWindow`。
- type：`0x100aa3260 + (int32)0xfffba200 = 0x100a5d460`，原文字节：
  ```
  0x100a5d460: 02 07 ec 0b 00 | 79 | 02 11 af 0b 00 | 53 67 | 47
  ```
  | 片段 | 复算 | 结果 |
  |---|---|---|
  | `02 07 ec 0b 00` | `0x100a5d461 + 0x000bec07 = 0x100b1c068`；fixup = **bind #1681 `_$s7SwiftUI5StateVMn`** | 名义类型 = `SwiftUI.State` |
  | `79` | `'y'` | 泛型实参表开始 |
  | `02 11 af 0b 00` | `0x100a5d467 + 0x000baf11 = 0x100b18378`；fixup = **rebase → 0x1009d908c**（flags `0x51` Kind 17 Struct、name rel 0xfffa85fc → `0x100981690` = 原文 `ReaderSearchReturnWindow`） | 实参 = `ReaderSearchReturnWindow` |
  | `53 67` | `'Sg'` | 套 `Optional` |
  | `47` | `'G'` | 泛型实参表结束 |

⇒ **第 47 号字段类型 = `SwiftUI.State<ReaderSearchReturnWindow?>`**。

### 2.5 【更正】补证 20 §2.8 的「5 处类型串与跨度矛盾」是错位一格的假矛盾

补证 20 的读法（记录从 `fd+0x18` 起、`[+0]名 [+4]类型 [+8]flags`）在物理上读到的是：`[+0]`=本条 name（读对了）、`[+4]`=本条 flags（被当成「类型」）、`[+8]`=**下一条**的 type 字（被当成 flags）。所以「误配」的 5 条（#4 settings 跨 200 B 却解出 `So7UIColorC`、#9/#18 解出 `Sb`、#13/#21 解出 `yyc`）实为**下一条**字段的类型。按本轮布局重读，记录 0 的 name 仍在 `0x100aaa48c` → `0x100a99107` = `pageMode`（与补证 20 记的落点一致），type 在 `0x100aaa488+rel`。⇒ 补证 20 §2.8 的「误配/未证实」表**应作废重解**（本轮只复核了记录边界与 name 落点，未重算 26 条类型）。

### 2.6 `ReaderSearchReturnWindow` 的字段与偏移（56 字节块的内部结构）

- 描述符 `0x1009d908c`：flags `0x00000051`（Struct），name `0x100981690` = `ReaderSearchReturnWindow`，Fields rel `0x000cc49c` → FieldDescriptor **`0x100aa5538`**，NumFields **3**，FieldOffsetVectorOffset 2。
- 元数据 **`0x100b26b30`**（kind `0x200`；`+0x08` rebase → `0x1009d908c`），**字段偏移向量有实值**（与 EbookReaderView 相反）：
  ```
  0x100b26b40: 00000000 08000000   |  0x100b26b48: 28000000 00000000
  ⇒ offset[0]=0x00  offset[1]=0x08  offset[2]=0x28
  ```
- VWT：`metadata-8`（`0x100b26b28`）rebase → **`0x100b26ac8`**；8 个函数指针之后：
  ```
  vwt+0x40 = 0x30     ; size  = 48
  vwt+0x48 = 0x30     ; stride= 48
  vwt+0x50 = 0x30007  ; flags
  ```
- FieldDescriptor 三条记录（`fd+0x10 = 0x100aa5548`，步长 12）：

| # | 名字 | 偏移 | 跨度 | 类型原文 | 类型 |
|---|---|---|---|---|---|
| 0 | `distance` | 0x00 | 8 B | `Sd` | `Swift.Double` |
| 1 | `lastPosition` | 0x08 | 0x20 = 32 B | `[01]→0x1009d90a8` + `Sg` | `Position?`（`Position` = 描述符 `0x1009d90a8`，3 字段，Fields rel `0x000cc44c` → fd `0x100aa5504`） |
| 2 | `scrollPositions` | 0x28 | 8 B | `SDySSSdG` | `[String: Double]`（`Swift.Dictionary<Swift.String, Swift.Double>`） |

⇒ `0x28 + 8 = 0x30` 与 VWT size 精确吻合。

### 2.7 56 字节捕获块的逐字含义（结论表）

`State<Value>` 为 `@frozen`，其存储体与 `Value` 同尺寸 ⇒ 56 B = `Optional<ReaderSearchReturnWindow>`（48 B payload + 1 B tag，对齐到 56）。

| 块内偏移 | 跨度 | 归属 | 类型 | 语义 | 捕获/销毁代码里的处理 |
|---|---|---|---|---|---|
| `+0x00` | 8 B | `distance` | `Double` | 上次搜索命中到窗口的距离 | 原样拷（纯标量） |
| `+0x08` | 24 B（…`+0x1f`） | `lastPosition` payload | `Position`（3 字段结构体） | 返回时的阅读位置 | 原样拷 |
| `+0x20` | 8 B（有效 1 B） | `lastPosition` 的 Optional tag（+7 B 填充） | `UInt8` 级 | `.some/.none` | 原样拷 |
| `+0x28` | 8 B | `scrollPositions` | `[String: Double]`（**bridge 对象**） | 该窗口各处滚动偏移 | **`swift_bridgeObjectRetain`**（0x10002d4cc）/ `swift_bridgeObjectRelease`（0x10002d580） |
| `+0x30` | 8 B | 第 7 字 = **类引用** | 8 B 指针 | 见 §2.8 | **`swift_retain`**（0x10002d4c4）/ `swift_release`（0x10002d588） |

配套销毁闭包 `0x10002d510` 的对称证据（证明第 7 字确为类引用而非 tag）：
```
10002d548  ldp x21,x24,[x19,#0x100]   ; x21 = 块 +0x30 的副本；x24 = [0x108] = _ContiguousArrayStorage<BookNoteGroup> 元数据
10002d54c  ldp x9,x22,[x19,#0xf0]     ; x9 = 块 +0x20；x22 = 块 +0x28（scrollPositions）
10002d57c  mov x0,x22 ; bl 0x100976d00  ; swift_bridgeObjectRelease(scrollPositions)
10002d584  mov x0,x21 ; bl 0x100977030  ; swift_release(第 7 字)
10002d58c  ldr x0,[x19,#0x98] ; bl 0x100976d00 ; bridgeObjectRelease（+0xd0 副本的第 2 处引用）
10002d5c8  b 0x1009767b4               ; free
```

### 2.8 第 7 字（块 `+0x30`）的定性：未证实，两种解释并列

- 事实：`+0x30` 被 **`swift_retain`** 无条件持有、被 **`swift_release`** 释放（`0x100977048`/`0x100977030`，stubmap 已证实）；`+0x28` 被 bridge retain/release。⇒ `+0x30` 必须是真类引用（或含类引用的 8 B 槽）。
- **解释 A**（贴合类型字）：类型 = `State<ReaderSearchReturnWindow?>` ⇒ 块 = 48 B payload + 1 B tag；`+0x30` = tag。**与 `swift_retain` 矛盾**（除非该 SDK 的 `State<Value>` 除 `_value` 外还有第 2 个成员——即 B）。
- **解释 B**（贴合 retain 模式）：`SwiftUI.State<Value>` 在本 SDK 是 **两个存储属性** `_value: Value` + `_location: <class>?`（8 B 类引用）。若类型为 `State<ReaderSearchReturnWindow>`（48 B）→ 总 56 B，`+0x30` = `_location` ⇒ `swift_retain` ✓、`+0x28` Dictionary bridge retain ✓、VWT size 0x30 ✓。**唯一不吻合点**：类型记录里 `Sg` 明确存在（§2.4），按 B 应为 48+8=56 且无 `Sg`，若带 `Sg` 则 56+8=64 ≠ 56。
- ⇒ 本轮**未定案**（时间不足），列入 §4 未证实第 1 条。定案法见 §5.1。

## 3. `EbookPreviewView` 的实例创建链

### 3.1 类型身份（复用并补充补证 18 §4.1）

- 访问器 `0x1000b7a60`：`adrp x1`+`#0xba8`（缓存槽 `0x100b6fba8`）+ `adrp x2`+`#0xe5c`（描述符 `0x1009d7e5c`）+ `b 0x10002aad8`（共享访问器 thunk → 尾调 `swift_getSingletonMetadata`）。
- 描述符 `0x1009d7e5c`：flags `0x00010051`（**Kind 17 = Struct**）⇒ **`EbookPreviewView` 是值类型**，本二进制**不会**出现「`swift_allocObject(EbookPreviewView)` / `__allocating_init`」；其「创建」= 在父视图的值里就地初始化/拷贝。
- 本轮补充：`0x1009d7e5c` 也出现在 `__DATA_CONST` 类型描述符表（`0x100b18158` 槽 rebase → `0x1009d7e5c`；同一张表 `0x100b18100` 起依次为各类型描述符，`0x100b18100` 那条正是 EbookReaderView 的 `0x1009d7d74`）。

### 3.2 7 处 `adrp+add 0x1000b7a60` 的真实用途：把访问器当 x2 传给两个值拷贝 thunk

两个 thunk 均**不在 stubmap 里**（本镜像私有，本轮新解）：

```
0x100029670:  x0=dst, x1=src, x2=typeMetadataAccessor
 10002967c  mov x19,x1 ; mov x20,x0
 100029684  mov x0,#0 ; blr x2          ; 取元数据 → x0
 10002968c  mov x2,x0 ; ldur x8,[x0,#-0x8]   ; vwt
 100029694  ldr x8,[x8,#0x10]           ; vwt[0x10] = initializeBufferWithCopy 家族
 100029698  mov x0,x19 ; mov x1,x20 ; blr x8
 1000296a4  mov x0,x19 ; ret            ; 返回 dst
0x10002962c:  同型，走 vwt[0x20]（assignWithCopy / initializeWithCopy 家族）
```
⇒ 模板「`adrp+add 0x1000b7a60` → `mov x2,x21/x23/x27` → `bl 0x100029670 / 0x10002962c`」= **按 EbookPreviewView 的元数据对它做一次值拷贝/赋值**。

三处实证（地址 / 指令 / 寄存器）：
```
【0x10005c9b4 内】                        【0x10005e498 内】
10005d0f8 adrp x21,0x1000b7000            10005e658 adrp x27,0x1000b7000
10005d0fc add  x21,x21,#0xa60 ; accessor  10005e65c add  x27,x27,#0xa60
10005d100 ldr  x0,[x19,#0x140] ; dst      10005e650 mov  x0,x27   ; dst
10005d104 ldr  x23,[x19,#0xd0] ; src      10005e654 mov  x1,x28   ; src
10005d108 mov  x1,x23                     10005e660 mov  x2,x27   ; accessor（x2）
10005d10c mov  x2,x21                     10005e664 bl   0x100029670
10005d110 bl   0x100029670

【0x1000601f4 内】
100060260 bl   0x10005c9b4          ; ← 唯一文本链（补证18 §4.5）
100060264 adrp x23,0x1000b7000
100060268 add  x23,x23,#0xa60       ; = accessor 0x1000b7a60
10006026c mov  x0,x20
100060270 mov  x1,x22
100060274 mov  x2,x23               ; 访问器当 x2
100060278 bl   0x100029670          ; 值拷贝
```
其它 4 处 `adrp+add`（`0x10005d53c`、`0x10005dcd8`、`0x1000c2894`、`0x1000c2e40`）同模板（补证 18 §4.3 已列表，本轮未逐条重放；其中 `0x1000c2890`/`0x1000c2e3c` 是 0x14 B 转发垫片）。

### 3.3 `0x10005c9b4 / 0x10005e498 / 0x1000601f4` 里的 `swift_allocObject` 不是 EbookPreviewView

| 分配点 | 所在函数 | x0（元数据） | size/align 计算 | 判定 |
|---|---|---|---|---|
| `0x10005d134` | 0x10005c9b4 | `0x100b22220` | `ldrb w8,[x8,#0x50]`（VWT flags）→ `add x9,x8,#0x18; bic x22,x9,x8`（size/align 打包位）→ `add x1,x22,x28` → `orr x2,x8,#7` | **闭包上下文** |
| `0x10005d574` | 0x10005c9b4 | 同类 | 同型 | 闭包上下文 |
| `0x10005e688` | 0x10005e498 | `0x100b22248` | 同型（`ldrb w8,[x8,#0x50]; add x9,x8,#0x10; bic x26,x9,x8`） | 闭包上下文 |
| `0x100060298` | 0x1000601f4 | `0x100b220b8` | 同型 | 闭包上下文 |

随后都有 `stp x8,x20,[x22]`（写闭包 fn+ctx）与 `swift_storeEnumTagMultiPayload`（如 `0x10005d168`），是 SwiftUI 闭包 / 可选载荷的典型形态。

### 3.4 结论：完整链

```
0x1000601f4 (0x144 B)
 ├─ 0x100060250 bl 0x1000260c8   ; 惰性取类型元数据（x1 = holder 0x10097cc58）
 ├─ 0x100060260 bl 0x10005c9b4   ; ← 唯一 bl 链
 ├─ 0x100060278 bl 0x100029670   ; EbookPreviewView 值拷贝（x2 = 0x1000b7a60）
 └─ 0x100060298 bl 0x100976ca0   ; swift_allocObject → 闭包上下文

0x10005c9b4 (0x1ae4 B)
 ├─ 0x10005cce0 bl 0x1000b7a60   ; 取 EbookPreviewView 元数据
 ├─ 0x10005d110 bl 0x100029670   ; EbookPreviewView 值拷贝
 ├─ 0x10005d134 bl 0x100976ca0   ; 闭包上下文分配
 ├─ 0x10005d16c bl 0x10097709c   ; swift_storeEnumTagMultiPayload
 └─ 另有 State.wrappedValue.getter 0x10005cf94 / 0x10005d074 / 0x10005d474 / 0x10005d4e0
```
⇒ 补证 18「未证实 B」的判决：**不存在 `swift_allocObject(EbookPreviewView)` 或 `__allocating_init`**（类型是 struct，由 VWT 语义决定）；所谓「EbookPreviewView 实例创建」= `0x100029670`/`0x10002962c` 这两个「按访问器取元数据 → 走 `vwt[0x10]`/`vwt[0x20]`」的值拷贝 thunk，7 处 `adrp+add` 引用就是它们的 x2 实参。

## 4. 本轮未证实

1. **56 B 块 `+0x30` 字的定性**（§2.8 解释 A / B 二选一未定案）。已证事实仅：该字被 `swift_retain`/`swift_release`，`+0x28` 被 bridge retain/release。
2. **70 个字段的字节偏移与 EbookReaderView 总尺寸**：元数据模板 `0x100b6e810` 的偏移向量全 0（运行时由 `swift_getSingletonMetadata` 补），本轮未算静态偏移表；要算需逐字段解析 size/align，而 `State<T>` 的尺寸本身又卡在第 1 条。
3. **`Position` 的 3 个字段名/类型/偏移**（fd `0x100aa5504`）未解；只由 `lastPosition` 跨度 32 B 反推其 `Optional` 占 0x20。
4. **第 48 号字段 `_pdfLocationProvider` 的完整 mangled 解**（`0x1009eb2b0`，含 `ycSg` 嵌套泛型）未解完。
5. **补证 20 §2.8 的 26 条 PageCurlReaderView 类型需按新布局重解**（本轮只复核记录边界与 name 落点）。
6. **`swift_coroFrameAlloc(0x110, 0x3b36)` 第二实参 `0x3b36`** 仍未解（本轮未涉及）。
7. **`0x100060250` 的 `x1 = holder 0x10097cc58`（缓存槽 `0x100b6fd58`）解出的类型名**未算。

## 5. 下一步建议

1. 定 §2.8：在 `full.asm` 找 `[meta+0xcc]`（`ldrsw/ldr …, [x?,#0xcc]`）全部使用点，看对 `+0x30` 字是 `ldr`+`swift_retain`（B）还是从不触碰（A）；再找 `State<Bool>` 字段（如第 19 号 `_showMarks`，偏移槽 `[meta+0x5c]`）的捕获/拷贝代码，量拷贝宽度即可判 A/B。
2. 算 70 字段偏移表：写递归「类型 size/align 解析器」（`Sd/Si`=8、`Sb`=1、`SS`=16、`SD`=8、`yyc`=16、`Sg`=payload+1 字节后对齐、`State<T>`=size(T)、本镜像 struct 读其 VWT 的 size/stride），逐字段累加，并与代码里 `ldrsw` 的立即数 `0x10+4i` 互证。
3. 补 `Position` 与第 48 号字段类型。
4. 「谁 new 出 EbookPreviewView」的正确问法：谁对哪块内存做了 `0x100029670` 值拷贝——把 7 处 `adrp+add` 的调用点各自回溯上层（2 处 0x14 B 转发垫片需再上一层的函数指针表才能回溯）。

## 6. 脚本

- `/tmp/txtr/r185_lib.py`：`asm_range(lo,hi)`（二分索引 `r185_asm.idx`，避免 101 MB 全量载入）、`u8/u16/u32/s32/u64/rd/cstr`、`dis()`。
- `/tmp/txtr/r185_fields.txt`：EbookReaderView 70 条 FieldRecord 原文（地址 / type rel / name rel / flags / 字段名 / 类型原文）。

## 7. 追加（时间延长后补做的取证，含一处重大更正）

### 7.1 【更正】补证 18 §2.2 的 `_ContiguousArrayStorage<BookNoteGroup>` 是**算错地址**的产物，正确类型 = `SwiftUI.State<ReaderSearchReturnWindow?>`

- 补证 18 §2.2 原文：`0x10002d4d8 adrp x1,0x10097b000 ; add x1,x1,#0xf18 → holder 0x10097ff18`。
  **复算**：`0x10097b000 + 0xf18 = 0x10097bf18`（不是 `0x10097ff18`）。补证 18 后续所有解码都建立在 `0x10097ff18` 这 8 个字节上，因此那条「`_ContiguousArrayStorage<BookNoteGroup>`」的类型名结论**不成立**。
- 用**正确 holder `0x10097bf18`** 重解（本轮实测）：
  ```
  0x10097bf18: 48 15 0e 00 0e 00 00 00   ⇒ rel = 0x0e1548 = 922952，len = 14
  名字地址 = 0x10097bf18 + 922952 = 0x100a5d460
  0x100a5d460: 02 07 ec 0b 00 | 79 | 02 11 af 0b 00 | 53 67 | 47
               └ bind#1681 SwiftUI.State ┘    └ rebase→0x1009d908c ReaderSearchReturnWindow ┘ Sg G
  ```
  ⇒ **`SwiftUI.State<ReaderSearchReturnWindow?>`**。
- 这正好与 §2.4 解出的**第 47 号字段 `_searchReturnWindow` 的类型字是同一个地址 `0x100a5d460`**（两条独立路径——字段描述符的类型指针 与 惰性元数据 holder——落到同一条符号化记录）⇒ 类型判定**双证成立**：`_searchReturnWindow: SwiftUI.State<ReaderSearchReturnWindow?>`。
- 语义也随之对上：`0x10002d448` 在 `obj+0x108` 存的就是这个 `State<R?>` 的元数据，而配套销毁闭包 `0x10002d510` 在 `0x10002d578` 调 `$s7SwiftUI5StateV12wrappedValuexvs`（`State.wrappedValue.setter`）时正是把 `x1 = x24 = [obj+0x108]` 当**元数据**传入（`newValue` = `x23`，`self` = `x20`）⇒ 完全自洽。补证 18 说的「`_ContiguousArrayStorage<BookNoteGroup>` 元数据被存进 +0x108」应作废。

### 7.2 新增：`searchReturnWindow` 的写入方（`0x100043bfc`）与「48 B newValue」

函数 `0x100043bfc`（0x148 B，函数内 `0x100043c1c bl 0x1000a1a40` = 取 EbookReaderView 元数据）原文：
```
100043cdc  ldrsw x8,[x21,#0xcc]        ; 字段 47 偏移
100043ce0  add   x8,x19,x8             ; self + off
100043ce4  ldr   x9,[x8,#0x30]
100043ce8  ldp   q0,q1,[x8]            ; +0x00..+0x1f
100043cec  stp   q0,q1,[sp,#0x50]      ; → 栈上 self 副本（State<R?> 值）
100043cf0  ldr   q0,[x8,#0x20]         ; +0x20..+0x2f
100043cf4  str   q0,[sp,#0x70]
100043cf8  str   x9,[sp,#0x80]         ; +0x30（第 7 字）→ sp+0x80
                                        ; ⇒ 合计 0x50..0x87 = 56 字节整块拷贝
100043cfc  movi.16b v0,#0
100043d00  stp   q0,q0,[sp,#0x10]
100043d04  str   q0,[sp]               ; 清零 0x00..0x2f = 48 字节（newValue 缓冲）
100043d08  adrp  x0,0x100b7d000 ; add x0,#0x130   ; 缓存槽 0x100b7d130
100043d10  adrp  x1,0x10097b000 ; add x1,#0xf18   ; holder 0x10097bf18（=§7.1 的 State<R?>）
100043d18  bl    0x1000260c8                       ; x0 = State<R?> 元数据
100043d1c  mov   x1,x0
100043d20  mov   x0,sp                             ; newValue
100043d24  add   x20,sp,#0x50                      ; self（swiftself 约定 x20）
100043d28  bl    0x1009740f0  ; $s7SwiftUI5StateV12wrappedValuexvs
```
⇒ 这里在把 `State<R?>.wrappedValue` 置成**一个 48 字节的新值**（栈上清零 0x00..0x2f），即 `searchReturnWindow = ReaderSearchReturnWindow()`（48 B = `R` 本身；`R` 的 VWT size 实测 0x30 = 48，§2.6）。**注意**：若 `Value` 真的是 `R?`（56 B），编译器应清零 56 B；实测只清零 48 B ⇒ 与 §2.8 的矛盾同源（见 7.3）。

### 7.3 §2.8 的进一步证据与仍然未定的点

新增三条「第 7 字 = 无条件类引用」的硬证据（都由编译器在**同一类型**上生成，全部无 tag 判断）：

| 地址 | 函数角色 | 指令原文 | 结论 |
|---|---|---|---|
| `0x1000ac6b0` 内 `0x1000acea0..b4` | EbookReaderView 析构（同函数 `0x1000ac6d4 bl 0x1000a1a40` 取元数据） | `ldr x0,[x20,#0x28]; bl swift_bridgeObjectRelease` / `ldr x0,[x20,#0x30]; bl swift_release` | `+0x28` 无条件 bridge 释放、`+0x30` **无条件**类引用释放（对照：第 52 号字段 `_displayedNightMode: State<Bool?>` 的析构在 `0x1000acec0..c8` 有 `cbz` 守卫） |
| `0x1000a70e4..0x1000a7134` | EbookReaderView 值拷贝/赋值 | 拷 `d0(+0x00)`、`q0(+0x08)`、`q1(+0x11)`（覆盖到 `+0x20`）、`+0x28` bridge retain、`+0x30` → `swift_retain`；并 release 目标旧值 `+0x30` | 与析构一致：`+0x30` 是类引用；有效字节只到 `+0x20`（`Position?` 的 tag）与 `+0x28`、`+0x30` ⇒ 块内 `+0x21..+0x27` 是填充 |
| `0x1000a3c2c..0x1000a3c40` | 另一处同型析构（函数 `0x1000a3484`，未见 accessor 调用，疑为内联/别的类型副本） | `ldr x0,[x23,#0x28]; bl swift_bridgeObjectRelease` / `ldr x0,[x23,#0x30]; bl swift_release` | 同型 |

⇒ 事实仍是「56 B 值 = `R`(48 B) + 8 B 无条件类引用 @+0x30」，而类型字是 `State<R?>`。**本轮仍未定案**，只剩两种读法（与前 §2.8 相同，但边界更清楚）：
- **A**：字段就是 `State<R?>`，`State<Value>` = `{_value: Value}`（56 B）⇒ `+0x30` 是 `Optional` 的 tag；但编译器在析构/拷贝里把它当类引用无条件 retain/release —— 与 A 直接冲突（除非 tag 位所在字另有含义）。
- **B**：字段是 `State<R>`，`State<Value>` = `{_value: Value(48), _location: 类(8)}`（56 B）⇒ 析构/拷贝/宽度全部吻合，唯一不解是类型字里的 `Sg`（以及 §7.2 只清零 48 B 这一点其实**支持 B**：newValue 就是 48 B 的 `R`）。
- 倾向性：`B` 能解释 4 条数据（56 B 宽度、`+0x30` 无条件 release、`+0x28` bridge、`+0x30` retain-on-copy 与 §7.2 的 48 B newValue），`A` 只能解释宽度。因此**推断（非证实）**：`SwiftUI.State<Value>` 在此 SDK 是「`_value` + 一个非可选类字段 `_location`(8 B)」的两成员结构，第 47 号字段的真实类型为 `State<ReaderSearchReturnWindow>`；`0x100a5d460` 记录末尾的 `Sg` 归属**未证实**（可能是同一记录被后续记录复用/相邻记录粘连，需再核 `__swift5_typeref` 记录切分规则）。
- 未证实处已在 §4 第 1 条登记；判定法见 §5.1（再加一条：找 `State<Bool>` 字段的析构，看是否有 8 B 的 `_location` 被 release —— 若有，B 立即成立）。

## 2. `0x10002d448` 的 56 字节捕获块：字段解码

（待填）

## 3. `EbookPreviewView` 实例创建链

（待填）

## 4. 未证实

（待填）
