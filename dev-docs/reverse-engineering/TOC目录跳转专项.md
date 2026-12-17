# TOC 目录跳转专项（第 131 轮）

目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳，已 strip 符号）。
全量反汇编：`/tmp/txtr/full.asm`（仅含 `__TEXT,__text` 与 `__TEXT,__stubs` 两节）。
本轮新增工具：`/tmp/txtr/tocxref.py`（adrp+add 解析）、`/tmp/txtr/adrldr.py`（adrp+ldr(selref) 解析）、`/tmp/txtr/tocdis.py`（函数体+bl 解析）、`/tmp/txtr/fnptr.py`（代码指针扫描）、`/tmp/txtr/fmd.py`（`__swift5_fieldmd` 字段描述符解析）。

> 约定：下文所有 "literal 地址" 均指 `__TEXT,__cstring` 中字符串首字节地址。Swift 字符串字面量的 ABI 形态是：把 `charaddr - 0x20` 再或上 `0x8000000000000000` 作为 `_StringObject._object`，`count` 放另一字（`0x12 | 0x1000<<48` 表示 18 字节）。故 `adrp/add` 落点 = 字符串首字节地址，本报告已逐条按此换算。

---

## 已闭合（带证据）

### 0. 目录相关的 Swift 类型全表（本轮新增，来自 `__swift5_fieldmd` 解析）

数据来源：`/tmp/txtr/meta_all.json`（desc/fielddesc 地址）+ `/tmp/txtr/fmd.py` 现场解析（`FieldDescriptor = { int32 MangledTypeName; int32 Superclass; uint16 Kind; uint16 FieldRecordSize; uint32 NumFields; FieldRecord[] }`，`FieldRecord = { uint32 flags; int32 mangledTypeName; int32 fieldName; }`，`FieldRecordSize=12`）。

| 类型 | type descriptor | field descriptor | 字段声明顺序（字段名 : mangled 类型） |
|---|---|---|---|
| `EbookNavigationItem` | `0x1009d763c` | `0x100aa2164` | `title:SS`、`path:SS`、`fragment:SSSg`、`depth:Si` |
| `EbookCatalogEntry` | `0x1009d7d58` | `0x100aa2f74` | `id:Si`、`title:SS`、`section:Si`、`depth:Si`、`fragment:SSSg`、`pdfPoint:?`（符号引用，见 5.4 未证实） |
| `EbookCatalogAnchorTracker` | `0x1009d7884` | `0x100aa2640` | `revision`（1 字段） |
| `ReaderCatalogPanel` | `0x1009dbd48` | `0x100aa9d24` | `blocks:Say…`（Array<…>，元素类型为符号引用未解开）、`currentBlockIndex:Si`、`settings:?`、`maximumListHeight:?`、`onSelect:y…c` |
| `ReaderCatalogList` | `0x1009db9e4` | `0x100aa94ec` | `items:Say…`、`currentID:2ID…`、`settings:?`、`maximumListHeight:?`、`row:q_xc`、`_contentHeight:?` |
| `ReaderCatalogItemRow` | `0x1009db9c8` | `0x100aa947c` | `number:Si`、`title:SS`、`subtitle:SS`、`isCurrent:Sb`、`settings:?`、`depth:Si`、`showsNumber:Sb`、`onSelect:yyc` |
| `CatalogRow` | `0x1009dc078` | `0x100aa9f28` | `block:?`、`isCurrent:Sb`、`settings:?`、`onSelect:yyc` |
| `ReaderCatalogContentHeightKey` | `0x1009dbd24` | `0x100aa9d14` | 无字段（PreferenceKey） |
| `Heading` | `0x1009d9bb4` | `0x100aa6818` | `title:SS`、`offset:Si`、`line:Si`、`kind:?`、`number:SiSg`（Int?）、`compact:Sb` |
| `ReaderChapterProgress` | `0x1009db9ac` | `0x100aa937c` | `pageProgress:Sd`、`chapterTitle:SS`、`settings`、`previewEnabled:Sb`、`canGoPreviousChapter:Sb`、`canGoNextChapter:Sb`、`canGoPrevious:Sb`、`canGoNext:Sb`、`previousChapterTitle:SS`、`nextChapterTitle:SS`、`identifierPrefix:SS`、`rightToLeft:Sb`、`onPreviousChapter:yyc`、`onNextChapter:yyc`、`onPreviousPage:yyc`、`onNextPage:yyc`、`onProgressScrub:ySdc`、`onOpenDetail:y…cSg`、`_sliderProgress`、`_isScrubbingProgress` |

解释：
- `yyc` = `() -> ()`（Swift 函数类型，mangled 中 `y` 为空元组）。`onSelect` 是**无参**闭包。
- `SSSg` = `String?`；`SiSg` = `Int?`；`Sb` = `Bool`；`Sd` = `Double`；`Sa…G` = `Array<…>`。
- 三套目录数据契约因此分属三个家族：
  1. **文本（TXT）侧**：`ReaderCatalogPanel{blocks,currentBlockIndex,settings,maximumListHeight,onSelect}` → 行 `CatalogRow{block,isCurrent,settings,onSelect}`；
  2. **Ebook（EPUB/PDF）侧**：`EbookCatalogEntry{id,title,section,depth,fragment,pdfPoint}` 经 `ReaderCatalogList{items,currentID,settings,maximumListHeight,row,_contentHeight}` → 行 `ReaderCatalogItemRow{number,title,subtitle,isCurrent,settings,depth,showsNumber,onSelect}`；
  3. **Markdown 侧**：`EbookNavigationItem{title,path,fragment,depth}`（上一轮已闭合的 renderer→JSONDecoder 产物，未变）。
- `Heading` 是 TXT 章节识别产物（title/offset/line/kind/number/compact），与目录面板的 `blocks` 不是同一类型名，二者关系本轮未证实（见 5.2）。
- `ReaderCatalogContentHeightKey` + `ReaderCatalogList._contentHeight` 说明列表是**自绘 ScrollView + 高度 PreferenceKey**，不是 `List`/`UITableView`。

### 1. 目录行 UI 已闭合到「SwiftUI Button 的 action = 结构体 +0x108 的 onSelect 闭包」

**函数 `0x1003b9808`..`0x1003b9c20`（大小 0x418，262 条指令）= 目录行视图 body。**

| 地址 | 指令/字节 | 解释 |
|---|---|---|
| `0x1003b996c` | `ldp x22, x19, [x23, #0x108]` | 从视图值（x23=self）`+0x108` 取出一个 16 字节闭包对：`x22`=函数指针、`x19`=上下文。该偏移与 `ReaderCatalogItemRow` 最后一字段 `onSelect:() -> ()` 一致（前 7 字段为 number/title/subtitle/isCurrent/settings/depth/showsNumber）。 |
| `0x1003b9974` | `mov x0, x19; bl 0x100977048` | `swift_retain`（保留闭包上下文）。 |
| `0x1003b99b8` | `bl 0x10097412c` → `_$s7SwiftUI6ButtonV6action5labelACyxGyyc_xyXEtcfC` | `Button.init(action:label:)`。实参现场：`x0=x22`(action fn)、`x1=x19`(action ctx)、`x2=0x10040bcd0`(label 闭包)、`x3=&x29-0x90`(label ctx)、`x4=x27`、`x5=0x10040bcd8()` 返回值、`x8=x20`(Label 元数据)。**行点击回调即 +0x108 的 onSelect**。 |
| `0x1003b99c0` | `bl 0x100973274` → `PlainButtonStyle()` | 行样式 `.buttonStyle(.plain)`，无系统高亮。 |
| `0x1003b9a24` | `bl 0x100973bf8` → `View.buttonStyle(_:)` | 应用按钮样式。 |
| `0x1003b9a6c..0x1003b9a70` | `adrp x8,0x1009c0000; add x8,x8,#0x380; sub x8,x8,#0x20` | 字面量 `"ReaderCatalogRow."`（cstring `0x1009c0380`，17 字节，`x9=0x11|0xd000<<48` 印证 count=17）。 |
| `0x1003b9a88` | `ldr x8, [x23]` | 读行值 `+0x0` 字段（`number:Int`）。 |
| `0x1003b9a9c..0x1003b9ab0` | `ldr x0,[x0,#0xc78]; ldr x1,[x1,#0xcc8]; bl CustomStringConvertible.description` + `bl String.append(_:)` | 把 number 的 `description` 拼到标识符后：**accessibilityIdentifier = `"ReaderCatalogRow." + String(describing: number)`**。 |
| `0x1003b9af8` | `bl 0x100973dc0` → `View.accessibilityIdentifier(_:)` | 落定标识符。 |
| `0x1003b9b18` | `ldrb w8, [x23, #0x28]; tbz w8,#0x0, 0x1003b9b34` | 读 `+0x28` 的 `isCurrent:Bool`（与字段分布 number@0/…/isCurrent@0x28 吻合）。 |
| `0x1003b9b28` | `bl 0x100973538` → `AccessibilityTraits.isSelected` | `isCurrent==true` 分支取 `.isSelected` trait；随后 `0x1003b9bd0 bl 0x1009731f0`=`accessibilityAddTraits(_:)`。 |

**结论（事实）**：目录行的"点击 → 业务跳转"在本 app 里是**字段级闭合**：`ReaderCatalogItemRow.onSelect`（`+0x108`，`() -> ()`）被 `Button.init(action::)` 直接接收。跳转的业务实参不经过 `onSelect`（它是无参闭包），而是被闭包**捕获**在上下文里（`0x1003b99a0` 处 `x3 = x29-0x90` 是 label 闭包上下文；action 上下文是父视图在构造行时写入的 `x19`）。

**父级构造点未闭合**：本轮没有把 `ReaderCatalogItemRow(...)` 的 memberwise 构造点与某个具体 body 绑死（见 5.1）。

### 2. 目录面板 body（含空态）已闭合到 `ScrollView + ScrollViewReader + LazyVStack + ForEach`

**函数 `0x1003ad5b0`..`0x1003ae900`（大小 0x1350，1236 条指令）= 目录面板 content body。**

| 地址 | 指令/字节 | 解释 |
|---|---|---|
| `0x1003ad778` | `bl 0x100974fd8` → `SaMa`（Array 元数据访问器） | 取 `Array<?>` 元数据。 |
| `0x1003ad78c` | `bl 0x100976f64` → `swift_getWitnessTable` | 取 Sequence witness。 |
| `0x1003ad79c` | `bl 0x1009752fc` → `_$sSlsE7isEmptySbvg` | **`items.isEmpty`**。 |
| `0x1003ad7a4` | `tbz w0, #0x0, 0x1003ad8f4` | 空 → 落 `0x1003ad7a8`（空态）；非空 → `0x1003ad8f4`（列表）。 |
| `0x1003ad7ac..0x1003ad7c8` | `add x8,·,#0xb0`（cstring `0x1009c00b0` = **「暂时没有识别到目录。」**）/ `add x9,·,#0xd0`（cstring `0x1009c00d0` = **「No table of contents found yet.」**），`x0=0x1e|0x1000<<48`（count 30，中文 10 字×3 字节）、`x2=0x1f|0xd000<<48`（count 31，英文 31 字节） | 两条字面量长度与 UTF-8 字节数精确吻合，判定为同一 Text 的中/英双语字面量对。 |
| `0x1003ad7e4` | `bl 0x10019c810` | 本地字符串/本地化包装 helper（非 stub，见 5.3）。 |
| `0x1003ad804` | `bl 0x100973bb0` → `SwiftUI.Text.init(_:String)` | 构造空态文案。 |
| `0x1003ad840` | `fmov d0, #12.00000000`；`0x1003ad850 bl 0x100973a9c` → `Font.system(size:weight:design:)` | 空态字号 12pt。 |
| `0x1003ad884` | `bl 0x100973b8c` → `Text.font(_:)` | 应用字体。 |
| `0x1003adac0` | `bl 0x100972e48` → `SwiftUI.ScrollView` 元数据 | 非空分支是 ScrollView。 |
| `0x1003adcd4` | `bl 0x100973298` → `_$s7SwiftUI16ScrollViewReaderV7contentACyxGxAA0cD5ProxyVc_tcfC` | **`ScrollViewReader { content: }`**。 |
| `0x1003ada2c` | `bl 0x100972e24` → `SwiftUI.LazyVStack` 元数据 | 列表容器为 LazyVStack。 |
| `0x1003ad9f0` / `0x1003ad9bc` | `bl 0x100974270` → `SwiftUI.ForEach` 元数据 / `bl 0x100974150` → `SwiftUI.IDView` 元数据 | `ForEach(items, id:)` 生成行；`IDView` 用于 ScrollViewReader 的 `scrollTo(id)` 定位。 |
| `0x1003adc28..0x1003adc50` | `bl 0x100976ed4`（`swift_getOpaqueTypeConformance2`）等 | 泛型不透明类型一致性装配。 |

**解释（事实）**：面板内容 = `ScrollViewReader { ScrollView { LazyVStack { ForEach(...) { row } } } }`，空数组时退化为 `Text("暂时没有识别到目录。")`（12pt）。`ScrollViewReader` 的存在说明该面板支持按 id 滚到当前章节行（`currentID`/`currentBlockIndex`），但"自动滚到当前行"的调用点本轮未闭合。

### 3. 「目录」两个入口按钮的标识符已闭合到调用点

| 地址 | 证据 | 解释 |
|---|---|---|
| `0x1003d0d60..0x1003d0d80` | `mov x0,#0x9be7; movk #0xe5ae, lsl16; movk #0x95bd, lsl32` | 小字符串 "目录"（UTF-8 `e7 9b ae e5 bd 95`）。 |
| `0x1003d0da8..0x1003d0dc0` | `mov x9,#0x696c`("li"); `movk #0x7473`("st"); `movk #0x622e`(".b"); `movk #0x6c75`("ul"); `mov x10,#0x656c`("le"); `movk #0x74`("t") | 小字符串 "list.bullet"（SF Symbol 名）。 |
| `0x1003d0ddc` / `0x1003d0de0` | `adrp x8,0x1009c0000; add x8,x8,#0xf0; sub x20,x8,#0x20`；`x0=0x12|0x1000<<48`（count 18） | 字面量 cstring `0x1009c00f0` = `"ReaderAutoContents"`。 |
| `0x1003d0e18` | `bl 0x100973dc0` → `View.accessibilityIdentifier(_:)` | **`"目录" 按钮 = Label("目录", systemImage:"list.bullet").accessibilityIdentifier("ReaderAutoContents")`**，函数范围 `0x1003d0a94`..`0x1003d18fc`(0xe68)。 |
| `0x1003cf064` | `mov x0, x20; bl 0x1003d0a94` | 该按钮的构造调用点（宿主 toolbar body 未定名）。 |
| `0x10003fce0` | `adrp x8,0x1009b2000; add x8,x8,#0xb60; sub x20,x8,#0x20`；`x0=0x12|0x1000<<48`（count 18） | 字面量 cstring `0x1009b2b60` = `"EbookContentsPanel"`。 |
| `0x10003fd24` | `bl 0x100973dc0` → `View.accessibilityIdentifier(_:)` | **Ebook 侧目录面板**的 accessibilityIdentifier = `"EbookContentsPanel"`，所在函数 `0x10003f3c0`..`0x10003fde0`(0xa20)；同函数 `0x10003fcb0` 有 `View.accessibilityElement(children:)`。 |

对照 `0x1009b2b40` 的邻近字面量（`"EbookBookmarksPanel"`）可确认本 app 的 ebook 面板命名族：`EbookBookmarksPanel` / `EbookContentsPanel` / `EbookBottomActions` / `EbookSettingsToggle` / `EbookSettingsDone` / `EbookReadingProgress` / `EbookRestoringPosition`（均在 cstring `0x1009b2aXX..0x1009b2eXX`）。

### 4. Web 侧「fragment 跳转」JS 与参数字典键闭合（EPUB/MD 共用族）

四个脚本的**参数字典键**都在本函数内以小字符串形式内联构造（`swift_initStackObject` + `Dictionary` 字面量 + `swift_bridgeObjectRetain`），可以和 `callAsyncJavaScript(_:arguments:in:completionHandler:)` 站点一一对应：

| 脚本地址 | 脚本原文（节选） | 引用点 | 发送函数 | 参数字典键 |
|---|---|---|---|---|
| `0x1009ab9b0` | ` })();\nif (targetFragment !== null) {\n    const target = document.getElementById(targetFragment) \|\| document.getElementsByName(targetFragment)[0];\n    if (target) scrollTo(0, target.getBoundingClientRect().top + scrollY);\n}\nawait (async () => { ` （245 字节，是拼接脚本的一段） | `0x100081470` | `0x100080a60`（async 入口 thunk，`__TEXT.__swift_as_entry` 表项 `0x100ac7b0c`），body 含 `0x100080e98`；`callAsyncJavaScript` 在 `0x10008191c` | `"targetFragment"`：`0x10008142c mov x19,#0x6761`("ag") + `movk #0x656d`("me") + `movk #0x746e`("nt") + `movk #0xee00,lsl48`（count 14），配 `0x10008143c mov x26,#0x6174`("ta") + `movk #0x6772`("rg") + `movk #0x7465`("et") + `movk #0x7246`("Fr") → 合成 "targetFragment"。另有 `"css"`（`0x1000814f4 mov w8,#0x7363; movk #0x73,lsl16`）与 `"restoreFraction"`（`0x10008151c..0x100081540`：`"re"+"st"+"or"+"Fe"` + `"ra"+"tc"+"oi"+"n"`） |
| `0x1009af850` | ` const target = document.getElementById(fragment) \|\| document.getElementsByName(fragment)[0];\nreturn target ? Math.max(0, target.getBoundingClientRect().top + scrollY) : 0;` | `0x100068874` | 函数 `0x1000681c4`..`0x100068da8`；`callAsyncJavaScript` 在 `0x100068798` | `"fragment"`：`0x1000688ac mov x8,#0x7266`("fr")、`movk #0x6761`("ag")、`movk #0x656d`("me")、`movk #0x746e`("nt")；count 字 `0x1000688c4 mov x10,#-0x1800000000000000`（=0xE8…，count 8） |
| `0x1009accc0` | ` let anchor = null, nearest = -Infinity;\nfor (const id of ids) {\n    const element = document.getElementById(id) \|\| document.getElements…` | `0x10005be20` | 函数 `0x10005bd4c`..`0x10005c00c`；`callAsyncJavaScript` 在 `0x10005bfbc` | `"ids"`：`0x10005be58 mov w8,#0x6469`("id")、`movk w8,#0x73,lsl16`("s")；count 字 `0x10005be6c mov x8,#-0x1d00000000000000`（=0xE3…，count 3）。同函数还用了 `WeakBox`/`swift_weakInit`（`0x10005bf08`）与 `UUID`（`0x10005bddc`） |
| `0x1009af220`（上一轮已引） | `if (restoreFraction !== null) { scrollTo(0, Math.max(document.documentElement.scrollHeight - innerHeight, 0) * restoreFraction); } …` | — | 与 `0x100080a60` 同一函数族（该函数同时构造 `"restoreFraction"` 键） | `"restoreFraction"` |

**结论（事实）**：
- 二进制里存在**明确的 `targetFragment` → JS 内 `document.getElementById(targetFragment) / getElementsByName(targetFragment)` → `scrollTo(0, 元素 top + scrollY)`** 的跳转路径，参数以 `callAsyncJavaScript(arguments:)` 的 `"targetFragment"` 键传入（`0x10008142c..0x100081484` 内联建键 → `0x1000814e0` `swift_initStackObject` 字典 → `0x10008191c` 发送）。
- 这恰好是 `EbookNavigationItem.fragment`（`String?`）与 `EbookCatalogEntry.fragment`（`String?`）的字段类型；但**没有静态 def-use 把某个 `fragment` 字段直送该键**（见 5.1）。
- 三个发送函数的接收者都是 `WKWebView`（`_$sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2inAF17completionHandlerySS_SDySSypGSo11WKFrameInfoCSgSo14WKContentWorldCys6ResultOyyps5Error_pGcSgtF`），不是 `WKWebView.evaluateJavaScript`。**本轮未在任何 TOC 路径上发现 `evaluateJavaScript(_:)` 字样**（见 5.5）。

### 5. PDF 跳转 API 的**唯一**出口

从 `__DATA.__objc_selrefs` 的 relocate 结果读出选择器串（r2 `-e bin.relocs.apply=true` + 同一 Python 读串）：

| selref 槽 | 选择器原文 |
|---|---|
| `0x100b64a40` | `pageAtIndex:` |
| `0x100b64b40` | `goToPage:` |
| `0x100b64b50` | `goToDestination:` |
| `0x100b64b30` | `currentSelection` |

`adrp+ldr` 全量扫描（`/tmp/txtr/adrldr.py`）得到的**全部**使用点：

| 使用点 | 所属函数 | 选择器 |
|---|---|---|
| `0x10007a028` | `0x100079f68`..`0x10007a2a0` (+0xc0) | `pageAtIndex:` |
| `0x10007a0b4` | 同函数 (+0x14c) | `goToPage:` |
| `0x10007a254` | 同函数 (+0x2ec) | `goToDestination:` |
| `0x10007a9a4` | `0x10007a2a0`..`0x10007ac58` (+0x704) | `currentSelection` |
| `0x100078abc` | `0x10007876c`..`0x100078b78` (+0x350) | `currentSelection` |
| `0x1000987c0` | `0x10009859c`..`0x100099710` (+0x224) | `pageAtIndex:` |
| `0x100118600` | `0x100118428`..`0x100118bd8` (+0x1d8) | `pageAtIndex:` |

**结论（事实）**：整个 `__text` 里 `goToPage:` / `goToDestination:` 各只有一次调用，都在同一函数 `0x100079f68` 内（与上一轮"PDF 恢复载体 → pageAtIndex: / goToPage: / initWithPage:atPoint: / goToDestination:"完全一致）。因此 **PDF 目录跳转若存在，只能复用 `0x100079f68` 这一个跳转函数**，不存在第二条独立的 "TOC → PDF" 通道。`0x100079f68` 没有直接 `bl` 调用者（全量 `rg '(bl|b) 0x100079f68'` 无命中），与上一轮"由 `0x1000c1dfc` 取函数地址经 thunk `br x2` 间接尾调用"一致。

### 6. 否定范围（本轮可下的否定结论）

| 否定项 | 依据 |
|---|---|
| TOC 行不是 `UITableView`/`UITableViewCell` | 行 UI 是 `SwiftUI.Button`（`0x1003b99b8`）+ `PlainButtonStyle`；面板容器是 `ScrollView`+`LazyVStack`+`ForEach`（`0x1003adcd4/0x1003ada2c/0x1003ad9f0`），并有 `ReaderCatalogContentHeightKey` PreferenceKey 自量高度。 |
| 不存在 `evaluateJavaScript(_:)` 形式的 TOC 跳转 | 三个 Web 跳转站点全部走 `callAsyncJavaScript(_:arguments:in:completionHandler:)`（`0x10008191c`、`0x100068798`、`0x10005bfbc`，均由 stubmap 解析确认）。 |
| `goToPage:` / `goToDestination:` 无第二条调用路径 | 见第 5 节全量 selref 使用点表（各 1 次）。 |
| `EbookContentsPanel` 标识符只出现 1 次、`ReaderAutoContents` 只出现 1 次 | `tocxref.py` 对 cstring `0x1009b2b60`/`0x1009c00f0` 全量扫描，各 1 命中（`0x10003fce0` / `0x1003d0de0`）。 |
| `"No table of contents found yet."`/「暂时没有识别到目录。」只在空态分支被用 | 两个字面量各只有 1 个 `adrp+add` 落点（`0x1003ad7ac` / `0x1003ad7b8`），都在 `items.isEmpty` 的 true 分支内。 |

---

## 未证实

1. **`onSelect` 闭包的捕获实参未闭合到具体字段**。事实：`ReaderCatalogItemRow.onSelect` 在 `+0x108`，被 `Button.init(action:)` 接收（`0x1003b996c/0x1003b99b8`）；`onSelect` 是 `() -> ()` 无参闭包，因此目录条目（或 `id`/`fragment`/`section`/`pdfPoint`）必须是**父视图构造行时捕获**。本轮没有定位到 `ReaderCatalogItemRow(...)` 的 memberwise 构造点（父 body），故「点哪一行就跳到该行」的实参绑定未证实，只能推断（推断依据：字段类型与闭合的 JS 参数键同名 `fragment`）。
2. **`ReaderCatalogPanel.blocks` 的元素类型与 `Heading`/`TextBlock` 的关系未证实**。`blocks` 的 mangled 类型是 `Say` + 符号引用（`0x100a5d2ec: 53 61 79 02 f0 b0 0b 00 47`），符号引用索引表（`0x100b183e0`）是绝对地址表（首项 `0x1009d8ecc`），未能解到具体类型名；同样 `CatalogRow.block`（`0x100a6d338: 02 a7 b0 0a`）也是符号引用。上一轮已闭合 `Heading`（title/offset/line/kind/number/compact）与 `TextBlock`（type 3/7/8/9）的存在，但「`ReaderCatalogPanel.blocks` 就是 `[Heading]` 或 `[TextBlock]`」本轮**未证实**。
3. **本地 helper `0x10019c810` 的语义未证实**。它在空态分支被调用（`0x1003ad7e4`），入参是两个「count+char 指针」对（中文 30 / 英文 31），返回后再 `Text.init(_:)`。它是 `__text` 内的本地函数（非 stub），本轮未反编译，无法确认它是否为「选当前语言/本地化查找」。
4. **`EbookCatalogEntry.pdfPoint` 的 mangled 类型未解开**（字段描述符记录 `0x100aa2fc4` 指向 `0x100a5cfc0`：`02 57 14 0c 00 53 67`），只能确认是 `?` + `Sg`(Optional)，无法确认是 `CGPoint?`。因此「PDF outline → pdfPoint → `goToDestination:`」的字段级对接**未证实**。
5. **`EbookCatalogEntry`/`EbookNavigationItem` 到 Web `targetFragment` 键的数据流未证实**。仅证明两者的 `fragment` 字段是 `String?`，且 JS 侧存在 `"targetFragment"` 键与对应脚本；没有寄存器/闭包捕获/字典写入边的静态证据。
6. **EPUB 的 `section`（spine index）用来做什么未证实**。`EbookCatalogEntry.section:Int` 存在，但本轮没有找到「`section` → spine href / `EPUBPageController.requestedPage`」的消费点。上一轮已闭合 `EPUBPageController` 的 `requestedPage` 字段存在但来源未证。
7. **`ReaderCatalogList` 的 `currentID`：`2ID…` 解出是「某种 `ID` 泛型/存在类型」但具体类型未定**（`0x100a78aac: 32 49 44 02 88 46 …`，同 4 的符号引用问题）。因此「当前行高亮用哪个键」未证实。
8. **`0x10009859c` / `0x100118428` 两处 `pageAtIndex:` 的用途未定**（只证它们调 `pageAtIndex:`，本轮未展开）。
9. **`0x100080a60` 那个 async 函数的业务入口未闭合**：`0x100080a60` 是 `__TEXT.__swift_as_entry` 表项（槽 `0x100ac7b0c`）指向的入口 thunk，`0x100081960` 是 `__TEXT.__swift_as_ret` 表项（槽 `0x100ac875c`）指向的返回延续；全量 `adrp+add`（`tocxref.py`）、`adrp+ldr`（`adrldr.py`）、`__swift_as_entry/__swift_as_ret` 与**全文件所有节的 4 字节相对指针扫描**均未找到任何代码对该入口的引用（数据侧只命中 `__TEXT.__const 0x10097b4c8` 与 `__TEXT.__eh_frame 0x100ae4748/0x100ae4800`），故调用者（谁在 TOC 点击后发起）**未证实**。
10. **`ReaderCatalogItemRow` 的 `settings`/`subtitle`/`showsNumber` 在行 UI 中的使用点未逐一核对**（只核对了 number/isCurrent/onSelect 三处）。

---

## 证据索引

| 主题 | 地址 | 内容/指令 | 结论 |
|---|---|---|---|
| 目录类型学 | `0x100aa2164` | fieldmd: title/path/fragment/depth | `EbookNavigationItem`（MD） |
| 目录类型学 | `0x100aa2f74` | fieldmd: id/title/section/depth/fragment/pdfPoint | `EbookCatalogEntry`（EPUB/PDF） |
| 目录类型学 | `0x100aa947c` | fieldmd: number/title/subtitle/isCurrent/settings/depth/showsNumber/onSelect | `ReaderCatalogItemRow` |
| 目录类型学 | `0x100aa9d24` | fieldmd: blocks/currentBlockIndex/settings/maximumListHeight/onSelect | `ReaderCatalogPanel`（TXT） |
| 目录类型学 | `0x100aa94ec` | fieldmd: items/currentID/settings/maximumListHeight/row/_contentHeight | `ReaderCatalogList` |
| 目录类型学 | `0x100aa9f28` | fieldmd: block/isCurrent/settings/onSelect | `CatalogRow`（TXT 行） |
| 目录类型学 | `0x100aa6818` | fieldmd: title/offset/line/kind/number/compact | `Heading` |
| 目录类型学 | `0x100aa937c` | fieldmd: 20 字段，含 onPreviousChapter/onNextChapter/onPreviousPage/onNextPage/onProgressScrub/onOpenDetail | `ReaderChapterProgress`（导航条，非目录面板） |
| 行视图 | `0x1003b9808` | `stp x28,x27,[sp,#-0x60]!` 起 | 目录行 body 函数头 |
| 行视图 | `0x1003b996c` | `ldp x22,x19,[x23,#0x108]` | action 闭包来自 `+0x108` |
| 行视图 | `0x1003b99b8` | `bl _$s7SwiftUI6ButtonV6action5label…` | Button(action:label:) |
| 行视图 | `0x1003b99c0` / `0x1003b9a24` | `PlainButtonStyle()` / `buttonStyle` | 无系统样式 |
| 行视图 | `0x1003b9a6c` → `0x1009c0380` | `"ReaderCatalogRow."` | 标识符前缀 |
| 行视图 | `0x1003b9a88` | `ldr x8,[x23]` | 读 `+0x0`=number |
| 行视图 | `0x1003b9af8` | `accessibilityIdentifier` | `ReaderCatalogRow.<number>` |
| 行视图 | `0x1003b9b18` | `ldrb w8,[x23,#0x28]; tbz` | `isCurrent`@0x28 |
| 行视图 | `0x1003b9b28` | `AccessibilityTraits.isSelected` + `accessibilityAddTraits`（`0x1003b9bd0`） | 当前行加选中 trait |
| 面板 body | `0x1003ad79c` | `bl _$sSlsE7isEmptySbvg` | `items.isEmpty` |
| 面板 body | `0x1003ad7a4` | `tbz w0,#0x0,0x1003ad8f4` | 空态/列表分流 |
| 面板 body | `0x1003ad7ac` / `0x1003ad7b8` | cstring `0x1009c00b0` / `0x1009c00d0` | 「暂时没有识别到目录。」/「No table of contents found yet.」 |
| 面板 body | `0x1003ad804` | `Text.init(_:)` | 空态 Text |
| 面板 body | `0x1003ad840/0x1003ad850` | `fmov d0,#12.0` / `Font.system(size:weight:design:)` | 12pt |
| 面板 body | `0x1003adac0` | `SwiftUI.ScrollView` 元数据 | ScrollView |
| 面板 body | `0x1003adcd4` | `ScrollViewReader.init(content:)` | ScrollViewReader |
| 面板 body | `0x1003ada2c` | `LazyVStack` 元数据 | 懒加载栈 |
| 面板 body | `0x1003ad9f0` / `0x1003ad9bc` | `ForEach` / `IDView` 元数据 | 行枚举 + id 定位 |
| 入口按钮（TXT） | `0x1003d0d60..0x1003d0d80` | 内联 "目录" | Label 文本 |
| 入口按钮（TXT） | `0x1003d0da8..0x1003d0dc0` | 内联 "list.bullet" | systemImage |
| 入口按钮（TXT） | `0x1003d0de0` → `0x1009c00f0` | `"ReaderAutoContents"`；`0x1003d0e18 accessibilityIdentifier` | 标识符 |
| 入口按钮（TXT） | `0x1003cf064` | `bl 0x1003d0a94` | 调用点 |
| 面板标识（Ebook） | `0x10003fce0` → `0x1009b2b60` | `"EbookContentsPanel"`；`0x10003fd24 accessibilityIdentifier` | 标识符 |
| Web 跳转 JS | `0x1009ab9b0` | `if (targetFragment !== null) { …scrollTo(0, target.getBoundingClientRect().top + scrollY) }` | fragment → 列定位 |
| Web 跳转 JS | `0x10008142c..0x100081448` | 内联 "targetFragment"；`0x100081470` 引用脚本；`0x10008191c callAsyncJavaScript` | 参数键闭合 |
| Web 跳转 JS | `0x1000814f4` / `0x10008151c..0x100081540` | "css" / "restoreFraction" | 同字典其它键 |
| Web 度量 JS | `0x1009af850` | `getElementById(fragment)… ? Math.max(0, top+scrollY) : 0` | 返回绝对 Y |
| Web 度量 JS | `0x1000688ac..0x1000688c4` | 内联 "fragment"(count 8)；`0x100068874` 引用脚本；`0x100068798 callAsyncJavaScript` | 参数键闭合 |
| Web ids 脚本 | `0x1009accc0` | `for (const id of ids) { const element = document.getElementById(id)…` | 多 id 扫描 |
| Web ids 脚本 | `0x10005be58..0x10005be70` | 内联 "ids"(count 3)；`0x10005be20` 引用脚本；`0x10005bfbc callAsyncJavaScript` | 参数键闭合 |
| PDF | `0x100b64a40` / `0x100b64b40` / `0x100b64b50` / `0x100b64b30` | `pageAtIndex:` / `goToPage:` / `goToDestination:` / `currentSelection` | 选择器原文 |
| PDF | `0x10007a028` / `0x10007a0b4` / `0x10007a254` | 上述三个选择器的使用点，均在函数 `0x100079f68` | 唯一跳转出口 |
| PDF | 全量 `rg '(bl|b) 0x100079f68'` | 无命中 | 无直接调用者（thunk 间接） |
| stub 解析 | `stubmap.json` | `0x10097412c`→`Button.init(action:label:)`、`0x100973dc0`→`View.accessibilityIdentifier`、`0x100976ed4`→`swift_getOpaqueTypeConformance2`、`0x10097553c`→`WKWebView.callAsyncJavaScript(_:arguments:in:completionHandler:)`、`0x100976ca0`→`swift_allocObject` 等 | stubs 节解析依据（key = ldr 地址 = stub 入口+4） |
| async 表 | `0x100ac7b0c`（`__TEXT.__swift_as_entry`）→ `0x100080a60`；`0x100ac875c`（`__swift_as_ret`）→ `0x100081960` | 入口/返回延续 thunk | 该 async 函数无代码调用者 |

---

## 可直接实现的部分

> 以下按「证据强度排序」，可直接照着实现；标注「未证实」的部分禁止当作事实写入实现。

### A. 目录 UI（直接可写）

```swift
// 行（对应当前二进制 0x1003b9808 的 body）
struct CatalogRowView: View {            // 真实线上名按 EbookNavigationItem 家族命名未证实，此名仅为实现占位
    let number: Int                      // +0x0  (Int)
    let isCurrent: Bool                  // +0x28 (Bool)
    let onSelect: () -> Void             // +0x108（() -> ()，16 字节闭包对）

    var body: some View {
        Button(action: onSelect) {       // 0x1003b99b8 Button.init(action:label:)
            /* 行内容: number/title/subtitle/depth/showsNumber 由父级排版 */
        }
        .buttonStyle(.plain)             // 0x1003b99c0 + 0x1003b9a24
        .accessibilityIdentifier("ReaderCatalogRow.\(String(describing: number))") // 0x1003b9a6c + 0x1003b9af8
        // isCurrent == true 时：
        .accessibilityAddTraits(.isSelected)  // 0x1003b9b28 + 0x1003b9bd0
    }
}

// 面板（对应 0x1003ad5b0 的 body）
struct CatalogPanelView: View {
    let items: [Item]                       // ReaderCatalogPanel.blocks / ReaderCatalogList.items
    let currentIndexOrID: ...               // currentBlockIndex:Int / currentID
    let onSelect: (Item) -> Void            // 见未证实 1：实际是无参闭包，父级捕获条目

    var body: some View {
        if items.isEmpty {                   // 0x1003ad79c Array.isEmpty
            Text("暂时没有识别到目录。")       // 0x1009c00b0；英文 0x1009c00d0 "No table of contents found yet."
                .font(.system(size: 12))     // 0x1003ad840/0x1003ad850
        } else {
            ScrollViewReader { proxy in      // 0x1003adcd4 ScrollViewReader.init(content:)
                ScrollView {                 // 0x1003adac0
                    LazyVStack {             // 0x1003ada2c
                        ForEach(items, id: \.id) { item in   // 0x1003ad9f0 ForEach + 0x1003ad9bc IDView
                            CatalogRowView(number: item.number, isCurrent: ..., onSelect: { onSelect(item) })
                        }
                    }
                }
            }
        }
    }
}
```

数据契约（字段顺序即 `__swift5_fieldmd` 声明顺序，可直接建结构）：

```swift
struct EbookCatalogEntry {          // fielddesc 0x100aa2f74
    var id: Int                     // Si
    var title: String               // SS
    var section: Int                // Si   （EPUB: spine 序号候选；PDF: 页序号候选 —— 用途未证实）
    var depth: Int                  // Si
    var fragment: String?           // SSSg（Web 侧锚点；与 JS 键 targetFragment/fragment 同名）
    var pdfPoint: CGPoint?          // 未证实（mangled 为符号引用，只证 Optional）
}
struct ReaderCatalogItemRowModel {  // fielddesc 0x100aa947c（UI 行输入）
    var number: Int; var title: String; var subtitle: String
    var isCurrent: Bool; var settings: ReaderSettings
    var depth: Int; var showsNumber: Bool
    var onSelect: () -> Void        // yyc
}
struct EbookNavigationItem: Decodable {   // 0x100aa2164（MD TOC，上一轮已闭）
    var title: String; var path: String; var fragment: String?; var depth: Int
}
```

### B. Web（EPUB/MD）fragment 跳转（脚本与键已闭合）

```swift
// 发送形态：0x10008191c / 0x100068798 / 0x10005bfbc
// _ = try await webView.callAsyncJavaScript(script, arguments: ["targetFragment": fragment], in: nil, in: .page)
// 1) 跳转：脚本 0x1009ab9b0（原文见第 4 节，二进制中是拼接脚本的一段）
//    if (targetFragment !== null) {
//        const target = document.getElementById(targetFragment) || document.getElementsByName(targetFragment)[0];
//        if (target) scrollTo(0, target.getBoundingClientRect().top + scrollY);
//    }
// 2) 量测：脚本 0x1009af850，arguments: ["fragment": fragment]
//    const target = document.getElementById(fragment) || document.getElementsByName(fragment)[0];
//    return target ? Math.max(0, target.getBoundingClientRect().top + scrollY) : 0;
// 3) 批量存在性：脚本 0x1009accc0，arguments: ["ids": ids]
```

注意实现约束（有证据支撑）：本 app 的 Web 通道是 **`callAsyncJavaScript(_:arguments:in:completionHandler:)`**，不是 `evaluateJavaScript`。

### C. 目录入口按钮

```swift
Label("目录", systemImage: "list.bullet")     // 0x1003d0d60 / 0x1003d0da8
    .accessibilityIdentifier("ReaderAutoContents")   // 0x1003d0de0 + 0x1003d0e18
// Ebook 侧面板：
    .accessibilityIdentifier("EbookContentsPanel")   // 0x10003fce0 + 0x10003fd24
```

### D. PDF 目录跳转（只能复用唯一出口）

```swift
// 唯一可用通道：函数 0x100079f68 内部
//   page  = pdfDocument.pageAtIndex(section 候选)      // 0x10007a028 selref 0x100b64a40
//   if bit0 { pdfView.goToPage(page) }                 // 0x10007a0b4 selref 0x100b64b40
//   else    { dest = PDFDestination(page:at:pdfPoint); pdfView.goToDestination(dest) } // 0x10007a254 selref 0x100b64b50
// 没有任何第二条 app 侧 goToPage:/goToDestination: 调用点（全量 selref 使用表见第 5 节）。
```

### E. 禁止写入实现的推测

- 不要把「`EbookCatalogEntry.section` → `EPUBPageController.requestedPage`」写成既有实现（未证实 6）。
- 不要把「点目录行 → `evaluateJavaScript`」写成既有实现（否定范围，仅 `callAsyncJavaScript`）。
- 不要把 `ReaderCatalogPanel.blocks` 断言为 `[Heading]` 或 `[TextBlock]`（未证实 2）。
- 不要为 PDF 另建 TOC 跳转函数（唯一出口 `0x100079f68`，且无直接调用者）。
- 不要把 `0x10019c810` 当作本地化 API 直接命名。

### F. 下一轮建议（按性价比）

1. 用 `0x1003b9808` 的入参元数据（caller 侧 `x8` 传的自定义视图元数据）回溯**父 body**：搜 `adrp+add`/`adrp+ldr` 指向 `ReaderCatalogItemRow` 的 type metadata 槽，即可定位 `ReaderCatalogList/ReaderCatalogPanel.body`，进而拿到 `onSelect` 闭包的捕获布局（本轮未做，因 metadata 槽 0x100ac5xxx 页无 `adrp` 命中，需走 `swift_getTypeByMangledNameInContext` 路径）。
2. 解 `__TEXT.__swift5_fieldmd` 的**符号引用**（kind 0x02）以拿到 `blocks`/`block`/`currentID`/`pdfPoint` 的真实类型名（需要按 Swift 5.9 symbolic-reference 格式解析 `0x100b183e0` 这类绝对地址表）。
3. 真机 hook `WKWebView.callAsyncJavaScript`，记录 `arguments` 字典与脚本文本，验证「点目录行 → `targetFragment`」的运行时边；同时 hook `PDFView goToDestination:` 看是否只有 `0x100079f68` 触发。

---

（本轮全部结论均给出地址与指令；未给出地址的句子均为「未证实」条目内的推断描述。）
