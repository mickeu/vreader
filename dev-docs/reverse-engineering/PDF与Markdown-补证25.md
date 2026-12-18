# PDF 与 Markdown 补证 25（第 246 轮）

> 轮次：246。时间：2026-12-18 18:23–18:5x（LCL）。
> 承接：`PDF与Markdown-补证24b.md`（第 227 轮）§5「未证实 / 待验证」13 条。本轮从 13 条里挑 3 组可证者闭合：**§5.1/§5.2（`Book` 字段语义）**、**§5.5/§5.13（`[String: Bundle]` 类型串）**、**§5.3/§5.12（`0x100034a64` 四个闭包目标语义）**。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff，13 414 976 B）、`/tmp/txtr/full.asm`（addr<TAB>mnemonic<TAB>operands，**漏所有 `ret`**）、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信，30460 条）、`/tmp/txtr/stubmap.json`、`/tmp/txtr/adrp_index.txt`。
> 本轮脚本：`/tmp/txtr/r246_jd.py`（`{int32 relOff; uint32 len}` 名称描述符解码 + `0x01/0x02` 符号引用解析到 `__got` bind 名）、`/tmp/txtr/r246_bookscan.py`（扫 `bl 0x1001bf3b0` 之后的 `ldrsw …, #slot` 并统计字段槽与消费宽度）。复用：`r238_fields.py`（字段表）、`r214_fast.py`+`r197_dump2.py`（区间注解 dump）、`r172_symref.py`（`slot_decode`）。
> 区间 dump 落盘：`/tmp/txtr/r246_35248.txt`（0x100035248，529 条指令）、`/tmp/txtr/r246_35ed4.txt`（0x100035ed4，439 条指令）。

## 0. 结论速览

1. **`Book` 字段语义闭合**：`Book` 类型上下文描述符 `0x1009d8f2c`（flags `0x10051` → kind 17 = Struct，名串 `"Book"`）的 FieldDescriptor `0x100aa4f58` 有 **27 字段**（recordSize 12），本轮把 27 个字段的**类型**全部解出（§1.1.1 表）。
   - **Swift 结构体元数据的 FieldOffsets 向量基址 = metadata + 0x10**（每条 `uint32`）。实证：全镜像 **695 处** `bl 0x1001bf3b0`（Book 元数据访问器）里有 **348 处**在随后 1–4 条指令内出现 `ldrsw <r>,[xM,#slot]`，命中 **16 个不同槽位**（0x14…0x78），每个槽位的「消费指令宽度」与「第 (slot-0x10)/4 个声明字段的类型」**逐条吻合**（§1.1.2 表）：`0x20/0x24` 用 `ldr d0`（Double）、`0x3c` 用 `ldrb`（Bool）、`0x5c` 用 `ldrb`+`cmp w8,#0x2`（1 字节枚举）、`0x14/0x1c` 用 `ldp`（16 B String）、`0x44` 读 `[x8,#0x8]` 的 tag 字节（Optional）、最高槽 `0x78` = 0x10+4×26 正好等于「27 字段的最后一个字段」。
   - ⇒ **`0x10004eacc ldrsw x8,[x0,#0x14]` 读的是 `FieldOffsets[1]` = `Book.title`**（第 2 个声明字段），随后 `0x10004ead4 ldp x9,x0,[x8]` 取 16 B `Swift.String` 交给 `Text.init<S: StringProtocol>`（`0x10004eaec bl 0x100973bb0`）。即 **Button#1 的文字 = `book.title`**。
   - 顺带闭合（新事实，非前轮遗留）：**`Book.format` 是枚举 `BookFormat`（描述符 `0x1009d9118`，flags `0x52` → kind 18 = Enum），rawValue 次序 0=TXT、1=PDF、2=EPUB、3=MD、4=MOBI、5=AZW、其它=AZW3**（由 `0x100035248` 的 switch 分支内联小串直接读出，§1.1.4）。
2. **`[String: Bundle]` 类型串闭合**：`0x10097fdf8` 是**符号引用型 mangled-name 描述符** `{int32 relOff; uint32 len}`（不是「字典元数据 holder」）：`relOff=0x93cac, len=21` → 串在 `0x100a13aa4` = `02 13 99 10 00` + `"ySSSo8NSBundleCG"`；其中 `02` + rel32 `0x00109913` 的落点是 `__got` 槽 `0x100b1d3b8`，**绑定名 `_$ss18_DictionaryStorageCMn`**（Swift 标准库 `_DictionaryStorage` 的 nominal type descriptor）；后随 `y … G` 为泛型参数表 = `[SS, So8NSBundleC]` = `[Swift.String, NSBundle]`。
   ⇒ 该元数据 = **`_DictionaryStorage<String, NSBundle>`**，即 **`[String: NSBundle]`（Swift 字典）**，与 24b §3.2 的「`0x10018bd98` 建 `xx.lproj` 语言包表」结论一致（§1.2）。
3. **四个闭包目标语义闭合**（§1.3）：按 `EbookReaderView` 描述符 `0x1009d7d74`（70 字段）把闭包里 `ldrsw …,[x0,#slot]` 的槽位逐一译成字段名，再读出写入值：
   - `0x10004dcc4`（0x194 B）= **切换 `_controlsVisible`（字段 50），并当它为 false 时把 `_showSettings`(28)/`_showDisplay`(29)/`_showContents`(22)/`_showBookmarks`(21) 四个 `State<Bool>` 置零**；
   - `0x100035e34`（0xa0 B）= **把 `_pageCount`（字段 23，`State<Int>`）写成闭包第 2 个实参**，随后调 `0x100035ed4`（0x6e0 B，读 `Book.format`、`_pageCount`、`_readerReady`、`_state`、`_openingPageHasChanged`、`_saveTask`+`Task.cancel()`）；
   - `0x100035a90`（0x3a4 B）= **自动播放收尾**：`_autoRunning`(64) 为真则 `_autoCanResume`(65)=false；再以 `_isVisible`(34)/`_readerReady`(25)/`!_controlsVisible`(50)/`!Book.isFinished`/`!_markedFinished`(35) 为条件，写 `_markedFinished`=true、`blr` 调 **`onFinish`（Book→EbookReaderView 字段 5 的闭包）**、`withAnimation(.spring…)` 建 `Task` 写回 `_finishAnimationTask`(37)；
   - `0x100035248`（0x848 B）= **`Book.format == EPUB` 判定的主题/设置应用闭包**（头部 `0x1000353e4…0x1000354a4` 直接给出 format 枚举→小串映射并与 `"EPUB"` 比较），后段批量读写 `_hasRenderedEPUBPage`(26)/`_scenePhase`(10)/`_settings`(1)/`_displayedNightMode`(52)/`_epubSnapshot`(54)/`_foregroundCanvas`(55)/`_foregroundPaintTask`(56)/`_previousThemeSettings`(68)/`_themeRevealTask`(67)/`_themeRevision`(69)/`_finishAnimationTask`(37)。
4. **更正 3 条**（§2）：`0x97fdf8` 的「holder」定性（改为名称描述符）；24b §5.3 说 `0x100035e34` 里能读到 `swift_getKeyPath`——**本轮 0xa0 B 全量 dump 未见该导入**，实际是「`0x1000260c8` 取 `State<Int>` 元数据 + `State.wrappedValue.setter`」；24b §5.12 的「四个闭包目标均未读业务语义」现已消解（并补上 `0x1000260c8` 的正式定名：类型元数据缓存 thunk，调 `swift_getTypeByMangledNameInContext2`）。
5. **附带半闭合 24b §5.11**（§1.4）：`0x10002f860`（0x150 B）=「`_displayedNightMode`（`State<Bool?>`）`== .some(true)` 才继续」的 Bool 取用器；函数体内**无 `swift_once`**，故 24b 记的两个静态值只可能在调用方 `0x10003c148` 里。同时给出新类型事实：`EbookReaderView._settings: Binding<ReaderSettings>`。
6. 仍未证实者 7 条（§3），其中 5 条是「函数只读了一部分」的诚实缺口，2 条是运行时数据依赖；24b §5 的 §5.4/§5.6/§5.7/§5.8/§5.9/§5.10 六项本轮未动（§3 末表已对账）。

---

## 1. 闭合项

### 1.1 闭合 24b §5.1 / §5.2：`Book` 的字段语义（`0x10004e654` 读的是 `book.title`）

#### 1.1.1 `Book` 描述符 / FieldDescriptor / 27 字段类型全表

**地址 1**：`0x1001bf3b0`（0x14 B，即 24b 所说的「`Book` 元数据访问器」）——它就是 Book 类型的 metadata accessor thunk：

```
1001bf3b0  adrp x1, 0x100b73000
1001bf3b4  add  x1, x1, #0x880        ; x1 = 0x100b73880  = Book 元数据缓存槽
1001bf3b8  adrp x2, 0x1009d8000
1001bf3bc  add  x2, x2, #0xf2c        ; x2 = 0x1009d8f2c  = Book 上下文描述符
1001bf3c0  b    0x10002aad8           ; 公共访问器
```
`0x10002aad8`（0x30 B）：
```
10002aad8  mov  x8, x0
10002aadc  ldr  x0, [x1]              ; 取缓存
10002aae0  cbz  x0, 0x10002aaec
10002aae4  mov  x1, #0x0
10002aaec  stp  x29, x30, [sp, #-0x10]!
10002aaf0  mov  x29, sp
10002aaf4  mov  x0, x8
10002aaf8  mov  x1, x2
10002aafc  bl   0x100976eec           ; IMPORT swift_getSingletonMetadata
10002ab00  ldp  x29, x30, [sp], #0x10
```
⇒ 首次调用 `swift_getSingletonMetadata(genericArgs=null, 0x1009d8f2c)` 并把结果写回 `0x100b73880`。**这解释了为什么静态镜像里找不到 `Book` 元数据实例**（24b §5.1 的 0 命中）：元数据是运行期由 `swift_getSingletonMetadata` 按描述符建的，字段偏移向量也在那时由运行时按字段类型算出来（非韧性结构体的布局算法），镜像里没有它的落地副本。

**描述符**（`r238_fields.py 0x1009d8f2c`）：

```
descriptor 0x1009d8f2c flags=0x10051 kind=17 name='Book' accessFn=0x1001bf3b0 fields=0x100aa4f58
  FieldDescriptor: kind=0 recordSize=12 numFields=27 mangledTypeRef=0x100a5d3e8 (__TEXT,__swift5_typeref)
```
（`flags=0x10051`：低 5 位 `0x11`=17 → Struct；`0x10000` 位 = 有 canonical metadata；kind 17 = 结构体，与 Swift ABI `ContextDescriptorKind::Struct` 一致。）

**27 字段 + 类型解码**（类型列用 `r246_jd.py` 的 `ren()`：`0x02`+rel32 解析到 `__got` 的 chained-fixup bind 名；纯 ASCII 段即 mangled 名片段）：

| # | 字段名 | flags | typeRef vaddr | 类型原文 / 符号引用落点 | 释义 |
|---:|---|---|---|---|---|
| 0 | `id` | 0x2 | 0x1009eaae4 | `<sym 0x100b19738 bind _$s10Foundation4UUIDVMn>` | `Foundation.UUID` |
| 1 | `title` | 0x2 | 0x1009ea5de | `"SS"` | `Swift.String` |
| 2 | `author` | 0x2 | 0x1009ea5de | `"SS"` | `String` |
| 3 | `intro` | 0x2 | 0x1009ea5de | `"SS"` | `String` |
| 4 | `progress` | 0x2 | 0x1009ea5fa | `"Sd"` | `Double` |
| 5 | `fileSizeMB` | 0x2 | 0x1009ea5fa | `"Sd"` | `Double` |
| 6 | `importedAt` | 0x2 | 0x100a5cdf8 | `<sym 0x100b196c0 bind _$s10Foundation4DateVMn>` | `Foundation.Date` |
| 7 | `lastReadAt` | 0x2 | 0x100a5cdf8 | 同上 | `Date` |
| 8 | `openCount` | 0x2 | 0x1009ea59c | `"Si"` | `Int` |
| 9 | `totalMinutes` | 0x2 | 0x1009ea59c | `"Si"` | `Int` |
| 10 | `longestSession` | 0x2 | 0x1009ea59c | `"Si"` | `Int` |
| 11 | `isFinished` | 0x2 | 0x100a5cd5c | `"Sb"` | `Bool` |
| 12 | `finishedAt` | 0x2 | 0x100a5d320 | `<sym Date> "Sg"` | `Date?` |
| 13 | `totalReadingSeconds` | 0x2 | 0x100a5cf2c | `"SiSg"` | `Int?` |
| 14 | `legacyReadingSeconds` | 0x2 | 0x100a5cf2c | `"SiSg"` | `Int?` |
| 15 | `rating` | 0x2 | 0x1009ea59c | `"Si"` | `Int` |
| 16 | `review` | 0x2 | 0x1009ea5de | `"SS"` | `String` |
| 17 | `accentHex` | 0x2 | 0x100a141fa | `<sym 0x100b1d7f0 bind _$ss6UInt32VMn>` | `UInt32` |
| 18 | `accent` | 0x2 | 0x100a78b6c | `<sym 0x100b1bf70 bind _$s7SwiftUI5ColorVMn>` | `SwiftUI.Color` |
| 19 | `format` | 0x2 | 0x1009ead52 | `<dir 0x1009d9118> ` = 描述符 `BookFormat`（flags 0x52 → Enum） | `BookFormat`（1 B 枚举） |
| 20 | `contentPath` | 0x2 | 0x100a5ce5c | `"SSSg"` | `String?` |
| 21 | `originalContentPath` | 0x2 | 0x100a5ce5c | `"SSSg"` | `String?` |
| 22 | `contentVersion` | 0x2 | 0x1009ea59c | `"Si"` | `Int` |
| 23 | `fileSignature` | 0x2 | 0x100a5ce5c | `"SSSg"` | `String?` |
| 24 | `textEncodingRawValue` | 0x2 | 0x100a112ee | `"SuSg"` | `UInt?` |
| 25 | `readingOffset` | 0x2 | 0x100a5d2b8 | `<sym 0x100b1d828 bind _$ss6UInt64VMn> "Sg"` | `UInt64?` |
| 26 | `deletedAt` | **0xfff6f432**（异常，见注） | 0x100a5d320 | `<sym Date> "Sg"` | `Date?` |

字段记录原文（`0x100aa4f58+0x14` 起、步长 12 B、形如 `{rel32 type; rel32 name; u32 flags}`）；末条（#26）实测字节：

```
0x100aa50a4  7c 82 fb ff  6b ff fe ff  32 f4 f6 ff     ; type/name 相对偏移均自解成功（type→0x100a5d320, name→"deletedAt"），flags=0xfff6f432
0x100aa50b0  00 00 00 00  00 00 0c 00  00 00 00 00     ; 其后即下一段数据（非字段记录）
```
**注（事实，不作因果）**：#26 的 flags 字不是 `0x2`，而是 `0xfff6f432`；若当作「相对指针」自 `rec+8` 解则落到 `0x1001394de`（__text 内），不构成合法 flags。字段顺序（27 = `0x10 + 4×26`）在与 §1.1.2 的槽位扫描对齐时**完全自洽**（`0x78` = 最后一个字段槽且消费方式与 `Date?` 相符），所以「27 字段」这个计数与字段名/类型表可信；只有该条 flags 字的语义**待验证**（列入 §3）。

#### 1.1.2 实证：FieldOffsets 基址 = metadata + 0x10（`r246_bookscan.py`）

**地址 2**：全镜像 `rg -c 'bl\s+0x1001bf3b0\b' /tmp/txtr/full.asm` = **695**。对这 695 处取「随后 1–4 条指令内第一条 `ldrsw <r>,[xM,#imm]`」，348 处命中，**16 个不同槽位**：

| 槽位 | 槽位序号 `(slot-0x10)/4` | 命中数 | 代表消费指令（地址 / 指令） | 与声明字段类型是否吻合 |
|---|---|---|---|---|
| 0x14 | 1 | 253 | `0x10004eacc` `add x8,x25,x8` → `ldp x9,x0,[x8]` | `title: String`（16 B）✓ |
| 0x1c | 3 | 1 | `0x100162628` `add x8,x22,x8` → `ldp x9,x23,[x8]` | `intro: String` ✓ |
| 0x20 | 4 | 2 | `0x1001b8178` `ldr d0,[x23,x8]` | `progress: Double` ✓ |
| 0x24 | 5 | 1 | `0x1001b81ac` `ldr d0,[x23,x8]` | `fileSizeMB: Double` ✓ |
| 0x28 | 6 | 1 | `0x1001b8158` `b …` → `cmp w8,#0x3` | `importedAt: Date`（8 B 比较）✓ |
| 0x2c | 7 | 2 | `0x1001b81d8` `bl 0x1009727c4`（`Foundation.Date.Ma`） | `lastReadAt: Date` ✓ |
| 0x3c | 11 | 7 | `0x100035c40` `ldrb w8,[x19,x8]` → `tbnz w8,#0x0` | `isFinished: Bool`（1 B）✓ |
| 0x40 | 12 | 3 | `0x1001ab080` 拷贝 16 B 到栈 | `finishedAt: Date?` ✓ |
| 0x44 | 13 | 1 | `0x1001a6d74` `add x8,x19,x8` → `ldrb w9,[x8,#0x8]` | `totalReadingSeconds: Int?`（tag 在 +8）✓ |
| 0x48 | 14 | 2 | `0x10030cd3c` `ldr x9,[x8]` | `legacyReadingSeconds: Int?` ✓ |
| 0x4c | 15 | 3 | `0x1001b8260` `ldr x8,[x23,x9]` | `rating: Int` ✓ |
| 0x5c | 19 | 54 | `0x10002e9d8` `ldrb w8,[x25,x8]`（下一处 `cmp w8,#0x2`） | `format: BookFormat`（1 B 枚举）✓ |
| 0x60 | 20 | 4 | `0x1001a6828` `ldr x8,[x8,#0x8]` | `contentPath: String?`（对象在 +8）✓ |
| 0x68 | 22 | 6 | `0x1000f24e0` `ldr x8,[x21,x8]` | `contentVersion: Int` ✓ |
| 0x70 | 24 | 1 | `0x10012f674` 拷贝 | `textEncodingRawValue: UInt?` ✓ |
| 0x78 | 26 | 7 | `0x100141020` `add x0,x27,x8` | `deletedAt: Date?` ✓ |

**为什么这就证明了基址 = 0x10**（三条独立约束）：
1. 若基址取 0x0c 或 0x08，槽 0x3c 会落到字段 12（`finishedAt: Date?`，16 B）或 13（`Int?`），但实读是 `ldrb`（1 B）——不可能；槽 0x5c 会落到 20（`String?`）或 21，但实读是 1 B 且做 `cmp w8,#0x2`——不可能。
2. 基址 0x10 时，最大槽 `0x78 = 0x10 + 4×26`，正好是「27 字段」的最后一格；再大一位就溢出。
3. 槽 0x44 的消费是「先 `add`，再读 `[x8,#0x8]` 的 tag 字节」——正是 `Optional<Int>` 的 tag 偏移，与字段 13 `totalReadingSeconds: Int?` 吻合（`Optional<Int>` = 8 B payload + 1 B tag，tag 位于 +8）。

⇒ **`ldrsw x8,[x0,#0x14]` 里的 `#0x14` 不是数据偏移，而是「FieldOffsets 数组的第 2 个 uint32 元素」**。它取出的值（= `title` 的字节偏移，按布局推算应为 `0x10`）在运行时由 `swift_getSingletonMetadata` 写入。

#### 1.1.3 `0x10004e654` 的取值序列（原样）

```
10004eac4  mov   x0, #0x0            ; 泛型实参 = null
10004eac8  bl    0x1001bf3b0         ; Book 元数据访问器 → x0 = Book 元数据
10004eacc  ldrsw x8, [x0, #0x14]     ; x8 = FieldOffsets[1] = Book.title 的字节偏移
10004ead0  add   x8, x25, x8         ; x25 = Book 值指针；x8 = &book.title
10004ead4  ldp   x9, x0, [x8]        ; 取 16 B Swift.String（_countAndFlagsBits / _object）
10004ead8  stp   x9, x0, [x19, #0x1f8]
10004eadc  bl    0x100976d18         ; IMPORT swift_bridgeObjectRetain
10004eae0  add   x0, x19, #0x1f8     ; String 实参
10004eae4  mov   x1, x27
10004eae8  mov   x2, x22
10004eaec  bl    0x100973bb0         ; IMPORT $s7SwiftUI4TextVyACxcSyRzlufC  Text.init<S: StringProtocol>
```
**中文解释**：`0x10004e654` 组装的那个 Button 用 `Text(book.title, …)`（带 `swift_bridgeObjectRetain` 说明是拷贝后长期持有，符合把 String 存进视图缓冲的行为）。`x25` 是 Book 值指针（前几段代码里由 x8/x25 传入），`x19` 是输出视图缓冲。**这也解释了 24b §5.2 的疑问：x0 走的是「Book 元数据 + 字段偏移向量」的取值路径，`x25`/`x8` 才是那一份 Book 值的地址**——`0x10004e654` 的首实参（x0）在入口就被转存，函数体内对 `Book` 字段的访问全部经 `x25`（值指针）+ 运行时字段偏移。⇒ 24b §5.2 的「x0 是 `Book` 值本体还是 `Book*`」在**「按 Book 字段偏移访问」这一点上确认无误**；至于实参是内联拷贝还是指针，取决于 x25 的来源（该函数入口寄存器转存链），本轮未逐条追（见 §3 未证实 3）。

#### 1.1.4 顺带：`BookFormat` 的 rawValue 次序（由 `0x100035248` 头部读出）

`0x1000353e0..0x1000354a4`（`0x100035248` 的前 40 多条指令）是「`Book.format` → 显示串」的内联 switch（小串常量以 `_countAndFlagsBits = 0xE0|len` 高位形式出现，字符串字节在小端低 4 字里）：

```
1000353e0  bl    0x1001bf3b0           ; Book 元数据
1000353e4  ldrsw x8, [x0, #0x5c]       ; FieldOffsets[19] = Book.format
1000353e8  ldrb  w8, [x21, x8]         ; w8 = format.rawValue（1 字节）
1000353ec  cmp   w8, #0x2
1000353f0  stp   x28, x20, [x19, #0x50]
1000353f4  b.le  0x100035424
1000353f8  cmp   w8, #0x4
1000353fc  b.gt  0x100035440
100035400  cmp   w8, #0x3              ; case 3 / 4
100035404  mov   x8, #-0x1e00000000000000   ; 0xE2… 小串长度 2
100035408  mov   w9, #0x444d                ; 0x444d → "MD"
10003540c  mov   x10, #-0x1c00000000000000  ; 0xE4… 小串长度 4
100035410  mov   w11, #0x4f4d ; movk w11, #0x4942, lsl #16   ; → "MOBI"
100035418  csel  x20, x8, x10, eq
10003541c  csel  x0, x9, x11, eq
…
100035424  cbz   w8, 0x100035458       ; case 0 → "TXT"（0x5854 / 0x54 → "TXT"）
100035428  cmp   w8, #0x1
10003542c  b.ne  0x100035468           ; case 2 → 走「释放后直落相等分支」
100035430  mov   x20, #-0x1d00000000000000  ; 长度 3
100035434  mov   w0, #0x4450 ; movk w0, #0x46, lsl #16      ; → "PDF"
…
100035440  cmp   w8, #0x5 ; … mov w0,#0x5a41 ; movk w0,#0x57,lsl #16 → "AZW"
100035474  … mov w0,#0x5a41 ; movk w0,#0x3357,lsl #16       ; → "AZW3"（默认支）
100035480  mov   x1, x20
100035484  mov   w2, #0x5045 ; movk w2, #0x4255, lsl #16   ; 期望串 "EPUB"
100035494  bl    0x100975ea8           ; $ss27_stringCompareWithSmolCheck__9expectingSbs…
1000354a4  tbz   w28, #0x0, 0x1000354ec ; 不等 → 跳过 0x1000354a8（EPUB 分支）
```
小串解码：`0x444d`→`4d 44`="MD"；`0x4942_4f4d`→`4d 4f 42 49`="MOBI"；`0x5854`→"TX" + `movk #0x54`→"TXT"；`0x4450`→"PD" + `movk #0x46`→"PDF"；`0x5a41`→"AZ"+`movk #0x57`→"AZW"；`0x3357_5a41`→"AZW3"；`0x4255_5045`→"EPUB"（期望串）。
⇒ **`BookFormat`：`0 = .txt(→"TXT")`、`1 = .pdf(→"PDF")`、`2 = .epub(→"EPUB")`、`3 = .md(→"MD")`、`4 = .mobi(→"MOBI")`、`5 = .azw(→"AZW")`、其它 = .azw3(→"AZW3")`**（case 2 被编译器常量折叠成「直接等于 `"EPUB"`」，只留一条 `swift_bridgeObjectRelease` 后跳向相等分支 `0x1000354a8`）。这条结论只依赖「1 字节 rawValue 的 switch + 5 个内联小串字面量」，属**字节直读**，但**枚举 case 的符号名**（`.txt`/`.pdf`…）是推断命名（无符号表），标注为**推断**。

---

### 1.2 闭合 24b §5.5 / §5.13：`[String: Bundle]` 的类型串 = `_DictionaryStorage<String, NSBundle>`

#### 1.2.1 `0x1000260c8` 的正式定名（类型元数据缓存 thunk）

24b 只把它当「某个通用 helper」，本轮把它读全（0x44 B）：

```
1000260c8  stp   x20, x19, [sp, #-0x20]!
1000260cc  stp   x29, x30, [sp, #0x10]
1000260d0  add   x29, sp, #0x10
1000260d4  mov   x19, x0                ; x19 = 缓存槽指针
1000260d8  ldr   x0, [x0]               ; 已缓存？
1000260dc  cbnz  x0, 0x100026100
1000260e0  ldr   x9, [x1]               ; x1 = 名称描述符{int32 relOff; uint32 len}
1000260e4  asr   x8, x9, #32            ; x8 = 高 32 位 = len
1000260e8  add   x0, x1, w9, sxtw       ; x0 = 描述符 + 低 32 位(relOff) = 名字指针
1000260ec  mov   x1, x8
1000260f0  mov   x2, #0x0               ; context = null
1000260f4  mov   x3, #0x0               ; genericArgs = null
1000260f8  bl    0x100976f40            ; IMPORT swift_getTypeByMangledNameInContext2
1000260fc  str   x0, [x19]              ; 写缓存
100026100  ldp   x29, x30, [sp, #0x10]
100026104  ldp   x20, x19, [sp], #0x20
```
**中文解释**：`metaOf(cacheSlot, nameDesc)` = 「按 mangled name 取类型元数据并缓存」。全镜像 **9275 处** `bl 0x1000260c8`（`rg -c`），所以它是个通用模板，不是某类型的专有 holder。名字描述符的格式由这段指令**直接实证**：`{int32 relOff; uint32 len}`，名字指针 = `desc + relOff`（**不是** 24b 说的「holder」）。

#### 1.2.2 `0x10018bd98` 三处引用的是同一个名称描述符 `0x10097fdf8`

```
10018c1c4  adrp x0, 0x100b72000
10018c1c8  add  x0, x0, #0xb58          ; x0 = 0x100b72b58  缓存槽
10018c1cc  adrp x1, 0x10097f000
10018c1d0  add  x1, x1, #0xdf8          ; x1 = 0x10097fdf8  名称描述符
10018c1d4  bl   0x1000260c8             ; → x0 = _DictionaryStorage<String,NSBundle> 元数据
10018c1d8  mov  x20, x0                 ; 留给 allocate 用
10018c1dc  mov  x0, x19
10018c1e0  bl   0x100975bd8             ; IMPORT $ss18_DictionaryStorageC8allocate8capacityAByxq_GSi_tFZ
...
10018c220  str  x8, [x9, #0xa70]        ; 0x100b72a70 = 全局 [String: NSBundle] 表
```
另两处同址引用：`0x10018ce14/0x10018ce18/0x10018ce1c`（配合 `_$ss18_DictionaryStorageC4copy8original…` = 拷贝字典）、`0x10018fe84/0x10018fe88/0x10018fe8c`（配合 `_$ss18_DictionaryStorageC6resize8original8capacity4move…` = 扩容）。三处 x0 缓存槽**不同**，但 x1 描述符是同一个 `0x10097fdf8`。

#### 1.2.3 描述符字节与符号引用落点

```
0x10097fdf8  ac 3c 09 00  15 00 00 00    → relOff=0x93cac, len=21
   名字 = 0x10097fdf8 + 0x93cac = 0x100a13aa4，取 21 字节：
   02 13 99 10 00 79 53 53 53 6f 38 4e 53 42 75 6e 64 6c 65 43 47
   |  +-----+    +---------------------------------------------+
   |  rel32      'y' "SS" "So8NSBundleC" 'G' = 泛型实参表 y[String, NSBundle]G
   +-- 0x02 = 上下文符号引用(Context/Indirect)
   rel32 = 0x00109913，自该字段自身地址 0x100a13aa5 起算
   落点 = 0x100a13aa5 + 0x00109913 = 0x100b1d3b8  → __got 槽
   slot_decode(0x100b1d3b8) = ('bind', '_$ss18_DictionaryStorageCMn')
```
（`r246_jd.py 0x10097fdf8` 输出：
`desc 0x10097fdf8 rel=0x93cac len=21 -> 0x100a13aa4  02 13 99 10 00 79 53 53 53 6f 38 4e 53 42 75 6e 64 6c 65 43 47  | <sym 0x100b1d3b8 bind _$ss18_DictionaryStorageCMn> "ySSSo8NSBundleCG"`）

**中文解释**：
- `_$ss18_DictionaryStorageCMn` 后缀 `Mn` = **nominal type descriptor**（Swift 符号规则），`s18_DictionaryStorageC` = `Swift.(_DictionaryStorage class)`，即 Swift 标准库字典的后端存储类（`Dictionary` 的 storage class）。`__got` 槽是 chained fixup 的 bind 型（`0x80100000000008fb`），指向 stdlib 导出的该符号。
- 后随 `y … G` 是 Swift mangling 的泛型实参表；两元素 `SS` = `Swift.String`（与 §1.1.1 字段 `title` 的类型串 `"SS"` 完全同形）、`So8NSBundleC` = `So`（ObjC 类）+ `8NSBundle` + `C` = **`NSBundle`**。
- ⇒ 该元数据 = **`_DictionaryStorage<Swift.String, NSBundle>`**，即 `Swift.Dictionary<String, NSBundle>` 的存储类型。**类型串至此闭合：`[String: NSBundle]`（= `[String: Bundle]`，`Bundle` 是 `NSBundle` 的 Swift 别名）**，与 24b §3.2 的语义结论一致。

#### 1.2.4 同表的其它 6 个描述符（附带解码，供后续引用）

同一 0x10097fdf8 之后的兄弟描述符（步长 8 B）本轮一并解出（`r246_jd.py`）：

| 描述符 | len | 原文 | 解码 |
|---|---|---|---|
| 0x10097fe00 | 23 | `<sym 0x100b1d548 bind _$ss23_ContiguousArrayStorageCMn> "ySS_So8NSBundleCtG"` | `_ContiguousArrayStorage<(String, NSBundle)>`（`SS_So8NSBundleCt` 是元组 `(String, NSBundle)`，尾 `t` 收尾）——推断：字典/目录表的「(区域码, 语言包)」数组 |
| 0x10097fe08 | 16 | `"SS_So8NSBundleCt"`（**纯字面**，无符号引用） | `(String, NSBundle)` 元组类型 |
| 0x10097fe18 | 12 | `<sym _ContiguousArrayStorage> "y" <dir 0x1009d8c1c bind _$s10Foundation10POSIXErrorVMa> "G"` | `_ContiguousArrayStorage<Foundation.POSIXError>` |
| 0x10097fe20 / 0x10097fe28 / 0x10097fe30 | 7 | `<sym …> "Sg"`（分别 bind `_$s10Foundation6LocaleV6RegionVMn` 等） | `Optional<…>`（`Sg` = Optional 后缀） |

（这 6 条**只做解码记录**，未追引用点，不属于本轮主攻；列入 §3 未证实 5。）

---

### 1.3 闭合 24b §5.3 / §5.12：`0x100034a64` 的四个闭包目标语义

**共同前提（本轮新解）**：`EbookReaderView` 上下文描述符 = `0x1009d7d74`（`0x1000a1a40` = 它的元数据访问器 thunk：`adrp x1,0x100b6e000; add x1,x1,#0x7b8`（缓存 `0x100b6e7b8`）；`add x2,x2,#0xd74` → `0x1009d7d74`；`b 0x10002aad8`）。`r238_fields.py 0x1009d7d74` 给出 **70 个字段**，其中 `_` 前缀者全是 `@State` 包装（`_controlsVisible`、`_pageCount`、`_autoRunning`…）。**所以闭包里 `ldrsw x8,[<视图元数据>,#slot]` 的槽位可以直接译回字段名**，这与 §1.1.2 用同一套「槽位 = 0x10 + 4×index」规则。

三个闭包的入口形态也能对上：闭包只捕获 `self`（视图值），上下文指针由**尾位实参**传入并按 `EbookReaderView` 字段偏移直接取字段（`0x100035248` 里 `mov x21, x20`（x20 = SwiftSelf）、`0x100035e34` / `0x10004dcc4` 里视图指针在 x2 / x0）。`0x1000b6708/0x1000b671c`（→`0x1000ae360`，调元数据访问器后 `blr x19` 尾跳，把上下文放 x20）与 `0x1000b6730`（→`0x1000ac5a0`，算完视图大小后 `br x3`，上下文放 x2）就是这三种「只捕获 self」的派发跳板；`0x1000c6690`（0x14 B）= `bl 0x1000aefb0`，后者 `ldr x0,[x20,#0x10]; bl 0x10004dcc4`（从上下文槽 +0x10 取 Book/视图指针传 x0）。

#### 1.3.1 `0x10004dcc4`（0x194 B）＝ 切换 `_controlsVisible`，隐藏时关闭四个面板

槽位 → 字段（`0x1000a1a40` 取到的元数据里 `ldrsw`）：
- `0xd8` → index `(0xd8-0x10)/4 = 50` → **`_controlsVisible`**
- `0x80` → 28 → **`_showSettings`**；`0x84` → 29 → **`_showDisplay`**；`0x68` → 22 → **`_showContents`**；`0x64` → 21 → **`_showBookmarks`**

关键指令：
```
10004dcec  bl    0x1000a1a40          ; EbookReaderView 元数据
10004dcf4  ldrsw x8, [x0, #0xd8]      ; FieldOffsets[50] (_controlsVisible)
10004dcf8  add   x8, x22, x8
10004dcfc  ldrb  w26, [x8]            ; 取 State<Bool> 的 16 B（第 1 字节 + 第 8 字节指针）
10004dd00  ldr   x25, [x8, #0x8]
10004dd14  adrp  x0, 0x100b71000 ; add x0,x0,#0xf0    ; 缓存 0x100b710f0
10004dd1c  adrp  x1, 0x10097b000 ; add x1,x1,#0xe70   ; 描述符 0x10097be70 = State<Bool>
10004dd24  bl    0x1000260c8          ; → x24 = SwiftUI.State<Swift.Bool> 元数据
10004dd34  bl    0x1009740e4          ; State.wrappedValue.getter  → 当前值
10004dd44  mov   w9, #0x1
10004dd48  bic   w8, w9, w8           ; w8 = 1 & ~cur  = !cur
10004dd5c  bl    0x1009740f0          ; State.wrappedValue.setter  → 写回 !cur
10004dd7c  bl    0x1009740e4          ; 再次 getter
10004dd84  tbnz  w8, #0x0, 0x10004de38 ; 若为 true（现在可见）→ 直接返回
10004dd88  ldrsw x8, [x23, #0x80]     ; _showSettings   → 置 false（strb wzr）
10004ddb4  ldrsw x8, [x23, #0x84]     ; _showDisplay    → 置 false
10004dde0  ldrsw x8, [x23, #0x68]     ; _showContents   → 置 false
10004de0c  ldrsw x8, [x23, #0x64]     ; _showBookmarks  → 置 false
（每次都是 strb wzr,[sp] 做新值、add x20,sp,#0x10 做 self、mov x1,x24 传 State<Bool> 元数据、bl 0x1009740f0）
```
**中文解释（伪代码）**：
```swift
// 闭包；self = EbookReaderView 值（x0）
self._controlsVisible.wrappedValue.toggle()
if !self._controlsVisible.wrappedValue {          // 刚被隐藏
    self._showSettings.wrappedValue  = false
    self._showDisplay.wrappedValue   = false
    self._showContents.wrappedValue  = false
    self._showBookmarks.wrappedValue = false
}
```
**语义**：工具条开关取反；**当它变成 false（隐藏控件）时顺手把「设置/显示/目录/书签」四个面板全部关掉**。这与「PDF 阅读界面点空白隐藏工具条并收起所有浮层」的交互一致（推断：交互来源取自字段命名，未在 SwiftUI 侧验证手势调用方）。

#### 1.3.2 `0x100035e34`（0xa0 B）＝ 写 `_pageCount`，随后交给 `0x100035ed4`

```
100035e54  mov   x0, #0x0
100035e58  bl    0x1000a1a40          ; EbookReaderView 元数据 → x0
100035e5c  ldrsw x8, [x0, #0x6c]      ; FieldOffsets[23] = _pageCount
100035e60  ldr   q0, [x19, x8]        ; x19 = 闭包上下文（x2）→ 拷 16 B State<Int>
100035e64  str   q0, [sp, #0x10]
100035e68  str   x20, [sp, #0x8]      ; x20 = 第 2 实参（x1）放到新值槽
100035e6c  adrp  x0, 0x100b6e000 ; add x0,x0,#0xca8   ; 缓存 0x100b6eca8
100035e74  adrp  x1, 0x100989000 ; add x1,x1,#0x5a0   ; 描述符 0x1009895a0 = State<Int>
100035e7c  bl    0x1000260c8          ; → SwiftUI.State<Swift.Int> 元数据
100035e80  mov   x1, x0               ; 元数据
100035e84  add   x0, sp, #0x8         ; 新值指针
100035e88  add   x20, sp, #0x10       ; self（State 副本）
100035e8c  bl    0x1009740f0          ; State.wrappedValue.setter → _pageCount = arg2
100035e90  mov   w8, #0x1             ; 之后构造 0x50 B 入参结构：
100035e94  strb  w8, [sp, #0x8]       ;   +0x00 = true
100035e9c  stp   xzr, xzr, [sp, #0x18] ;  +0x08/+0x10 = 0
100035ea0  str   x21, [sp, #0x10]     ;   +0x10 = 第 1 实参（x0）
100035ea4  strb  w8, [sp, #0x28]      ;   +0x28 = true
100035eac  stp   q0, q0, [sp, #0x30]  ;   +0x30..+0x40 = 0
100035eb0  strb  w8, [sp, #0x50]      ;   +0x50 = true
100035eb4  add   x0, sp, #0x10
100035eb8  mov   x20, x19
100035ebc  bl    0x100035ed4          ; 0x6e0 B
```
描述符 `0x1009895a0` 的 mangled 串：`<sym 0x100b1c068 bind _$s7SwiftUI5StateVMn> "ySiG"` → **`SwiftUI.State<Swift.Int>`**。
**中文解释**：`self._pageCount = arg2`（整型页数），然后把 `arg1` 与 4 个布尔标志打包传给 `0x100035ed4`（0x6e0 B）。`0x100035ed4` 本轮只做标记扫描（§3 未证实 4），内部读写面：`Book.format`（Book 槽 0x5c，且与某串做 `stringCompareWithSmolCheck`）、EbookReaderView 槽 `0x6c`（`_pageCount` getter）、`0x74`（`_readerReady` getter）、`0x4c`（`_state` getter）、`0xdc`（`_openingPageHasChanged` setter）、`0x7c`（`_saveTask` getter → `_$sScT6cancelyyF` = `Task.cancel()`），末尾 `MainActor.shared` + `swift_allocObject` 建 Task 并写一个 State 槽。⇒ **属于「页数/阅读状态落地与保存调度」链**（推断，依据上述字段集合）。

#### 1.3.3 `0x100035a90`（0x3a4 B）＝ 自动播放到末尾的收尾（写 `_markedFinished` + 调 `onFinish` + 动画 Task）

```
100035ab8  bl    0x1000a1a40           ; EbookReaderView 元数据
100035aec  …  描述符 0x10097b470 = "ScPSg"  → Optional<_Concurrency.TaskPriority> 栈临时量
              （证据：__stubs 里 `_$sScP13userInitiatedScPvgZ` / `_$sScP8rawValues5UInt8Vvg` /
               `_$s7SwiftUI4ViewPAAE4task8priority_QrScP_yyYaYbctF` ⇒ `ScP` = TaskPriority；`Sg` = Optional 后缀）
100035b28  ldrsw x8, [x22, #0x110]     ; FieldOffsets[64] = _autoRunning
100035b40  …  描述符 0x10097be70 = State<Bool>（缓存 0x100b710f0）
100035b60  bl    0x1009740e4           ; _autoRunning.wrappedValue.getter
100035b68  cmp   w8, #0x1
100035b6c  b.ne  0x100035bac           ; 若非 true → 跳到 0x100035bac
100035b74  bl    0x10002f768           ; （0xf8 B，未读，§3）
100035b78  ldrsw x8, [x22, #0x114]     ; FieldOffsets[65] = _autoCanResume
100035b90  sturb wzr, [x29, #-0x70]    ; 新值 false
100035ba0  bl    0x1009740f0           ; _autoCanResume = false
100035ba8  bl    0x10003b9b8           ; （0x12c B）
100035bac  ldrsw x8, [x22, #0x98]      ; 34 = _isVisible        getter → 需 == true
100035be0  ldrsw x8, [x22, #0x74]      ; 25 = _readerReady      getter → 需 == true
100035c10  ldrsw x8, [x22, #0xd8]      ; 50 = _controlsVisible  getter → 需 == false（tbnz 跳过）
100035c40  bl    0x1001bf3b0           ; Book 元数据
100035c44  ldrsw x8, [x0, #0x3c]       ; Book FieldOffsets[11] = isFinished → 需 == false
100035c4c  tbnz  w8, #0x0, 0x100035e14 ; 已读完 → 直接返回
100035c50  ldrsw x8, [x22, #0x9c]      ; 35 = _markedFinished   getter → 需 == false
100035c84  mov   w8, #0x1 ; sturb w8, [x29, #-0x70]
100035c94  bl    0x1009740f0           ; _markedFinished = true
100035c98  ldrsw x8, [x22, #0x24]      ; 5 = onFinish（闭包字段）
100035ca0  ldp   x9, x20, [x8]         ; 取 {fn, context}
100035ca4  blr   x9                    ; onFinish()  ← 直接调用
100035cac  bl    0x100049a6c           ; （0x36c B；24b §5.10 列为「未定性清理函数」之一）
100035cb0  …  ldr d0/d1 自 0x10097adb8 / 0x10097adc0 ; fmov d2, xzr
100035cc4  bl    0x100974390           ; SwiftUI.Animation.spring(response:dampingFraction:blendDuration:)
100035cf0  …  ldr x8,[0x100b1d958] = _$sytN ; x1 = 0x1000ae46c（闭包块）
100035d08  bl    0x10097310c           ; SwiftUI.withAnimation(_:_:)
100035d50  bl    0x100029670           ; 闭包上下文包装
100035d58 / 0x10097505c / 0x100975050  ; ScM.Ma / MainActor.shared
100035da8  bl    0x100976ca0           ; swift_allocObject（Task 上下文）
100035ddc  bl    0x1000c8334           ; （0x29c B，Task 体）
100035de0  ldrsw x8, [x22, #0xa4]      ; 37 = _finishAnimationTask
100035df0 / 0x1000260c8 + 0x1009740f0  ; State.wrappedValue.setter（描述符 0x10097be80）
```
描述符 `0x10097be80` 解码：`<sym 0x100b1c068 bind State Mn> "yScTyyt" <sym 0x100b1d6f8 bind _$ss5NeverOMn> "GSgG"` → `SwiftUI.State<Task<(), Never>?>`（`Sg` = Optional 后缀；`ScTyyt` = `_Concurrency.Task`，**推断**为 `Task<Void, Never>?`）。
**中文解释（伪代码）**：
```swift
if self._autoRunning.wrappedValue {          // 自动滚动在跑
    f0x10002f768()                            // 未读（§3）
    self._autoCanResume.wrappedValue = false  // 不再允许续播
    f0x10003b9b8()
}
if self._isVisible.wrappedValue,
   self._readerReady.wrappedValue,
   !self._controlsVisible.wrappedValue,       // 控件已隐藏（干净画面）
   !book.isFinished,                          // Book.isFinished == false
   !self._markedFinished.wrappedValue {       // 还没标记过读完
    self._markedFinished.wrappedValue = true
    self.onFinish?()                          // EbookReaderView 字段 5
    f0x100049a6c()
    withAnimation(.spring(response:…, dampingFraction:…, blendDuration: 0)) { … }
    self._finishAnimationTask.wrappedValue = Task { f0x1000c8334() }
}
```
**语义**：**自动滚动滚到书尾时的「标记读完」收尾**——`_markedFinished` 置真、回调宿主 `onFinish`、跑一段 spring 动画、把动画 Task 存到 `_finishAnimationTask`（下次可 cancel）。
额外收获：该函数**独立验证了 §1.1.2 的 Book 槽位规则**——`ldrsw x8,[x0,#0x3c]` 后 `ldrb`+`tbnz` = `Book.isFinished`（第 11 字段 Bool），与 §1.1.1 表、§1.1.2 槽位表完全一致。

#### 1.3.4 `0x100035248`（0x848 B）＝「`Book.format == EPUB`」判定的主题/设置应用闭包

头部已引在 §1.1.4（format→小串 switch + 与 `"EPUB"` 比较 + `tbz` 分流）。其后读写面（`r246_35248.txt` 全量 529 条）按地址排序：

| 视图槽 | 字段序号 / 名 | 用法 | 证据地址 |
|---|---|---|---|
| `0xa4` | 37 `_finishAnimationTask` | State.wrappedValue.setter（描述符 `0x10097be80`） | `0x100035de0` / `0x100035e10` |
| `0x78` | 26 `_hasRenderedEPUBPage` | 写入 `true`（`strb w8,#1 → [x19,#0x3a0]`） | `0x1000354a8` |
| `0x38` | 10 `_scenePhase` | `ScenePhase.Ma` + `ScenePhase.==` 比较 | `0x10003538c` / `0x100035524` |
| `0xf0` | 56 `_foregroundPaintTask` | getter → `swift_release` | `0x10003554c` / `0x100035574` |
| `0xec` | 55 `_foregroundCanvas` | setter | `0x100035588` / `0x1000355cc` |
| `0x120` | 68 `_previousThemeSettings` | getter | `0x1000355d0` / `0x10003562c` |
| `0xe8` | 54 `_epubSnapshot` | setter | `0x1000356c0` / `0x100035704` |
| `0x14` | 1 `_settings` | `Binding.wrappedValue.getter`（`0x1009741d4`） | `0x100035708` / `0x10003576c` |
| `0xe0` | 52 `_displayedNightMode` | setter | `0x1000357d4` / `0x100035810` |
| `0x74` | 25 `_readerReady` | setter | `0x100035814` / `0x100035854` |
| `0x11c` | 67 `_themeRevealTask` | getter → `_$sScT6cancelyyF`（`Task.cancel()`） | `0x100035898` / `0x1000358f8` |
| `0x124` | 69 `_themeRevision` | getter | `0x100035904` / `0x100035928` |
| `Book 0x5c` | `Book.format` | `ldrb` + 与 `"EPUB"` 比较 | `0x1000353e4` |

其它可读依赖：`Foundation.Date.Ma`（`0x100035274`）、`Foundation.UUID.Ma`（`0x100035330`）、`SwiftUI.ScenePhase.Ma`（`0x10003538c`）、`$s10Foundation4DateVACycfC`（`Date()`，`0x100035860`）、`0x10043a55c`（0x208 B）、`0x1000aef40`（0x18 B）、`0x10009c7b8`（0x34 B）、`0x100048ff0`（0xd4 B）、`0x100029a38`（0x40 B）、`0x1000c8334`（0x29c B，Task 体）、`0x10002962c`（0x44 B，Task 初始化）、`swift_allocObject`（`0x1000359f4`）。

**中文解释 / 语义（分级）**：
- **事实**：以 `book.format == EPUB` 为第一分叉（`0x1000353e4..0x1000354a4`），EPUB 分支写 `_hasRenderedEPUBPage = true`；非 EPUB 分支跳 `0x1000354ec`。
- **事实**：同时读 `_settings`（Binding）、`_displayedNightMode`、`_epubSnapshot`、`_foregroundCanvas`/`_foregroundPaintTask`、`_previousThemeSettings`、`_themeRevealTask`/`_themeRevision`，对两个 Task 槽做 `cancel()`、对新 Task 做 `allocObject`。
- ⇒ **推断**：这是「主题（夜间模式/背景/字号）变更时把新设置应用到 EPUB 画布」的闭包：先存当前画布快照到 `_epubSnapshot`，取消上一次重绘/过渡任务，按新 `_displayedNightMode` 重绘前景画布并起一次 `Task` 做过渡（`_themeRevision` 作版本号）。**未读**的是 `0x1000354ec` 之后每个分支的具体数值来源（§3 未证实 1）。

---
### 1.4 附带（部分闭合 24b §5.11）：`0x10002f860`（0x150 B）= 读 `_displayedNightMode == true` 的 Bool 取用器

```
10002f880  bl    0x1000a1a40          ; EbookReaderView 元数据
10002f888  ldrsw x8, [x0, #0xe0]      ; FieldOffsets[52] = _displayedNightMode
10002f890  ldrb  w9, [x8] ; ldr x8, [x8, #0x8]   ; 取 16 B State 值
10002f8a0  adrp x0,0x100b6e000 ; add x0,x0,#0xcb0    ; 缓存 0x100b6ecb0
10002f8a8  adrp x1,0x10097b000 ; add x1,x1,#0xee0    ; 描述符 0x10097bee0 = State<Bool?>
10002f8b0  bl    0x1000260c8
10002f8bc  bl    0x1009740e4          ; State.wrappedValue.getter
10002f8c4  cmp   w8, #0x2
10002f8c8  b.ne  0x10002f994          ; != .some(true) → 直接返回
10002f8d0  ldrsw x8, [x21, #0x14]     ; FieldOffsets[1] = _settings
10002f8d8..0x10002f914  按 0x20/0x40/0x60/0x80/0xa0/0xc0 + 一个 u16 拷贝 _settings 到栈（共约 0xD2 B）
10002f918  adrp x0,0x100b6e000 ; add x0,x0,#0x6f0    ; 缓存 0x100b6e6f0
10002f920  adrp x1,0x10097b000 ; add x1,x1,#0x9e0    ; 描述符 0x10097b9e0 = Binding<ReaderSettings>
10002f928  bl    0x1000260c8
10002f934  bl    0x1009741d4          ; Binding.wrappedValue.getter（读 ReaderSettings 全量到栈）
10002f98c  bl    0x10009c7b8          ; 0x34 B：经 x1 = 0x100b26478 的见证表做一次调用
10002f990  ldurb w8, [x29, #-0xb5]
10002f994  and   w0, w8, #0x1         ; 返回 Bool
```
描述符解码（`r246_jd.py`）：
- `0x10097bee0` → `<sym 0x100b1c068 bind _$s7SwiftUI5StateVMn> "ySbSgG"` = **`SwiftUI.State<Swift.Bool?>`**
- `0x10097b9e0` → `<sym 0x100b1c1d0 bind _$s7SwiftUI7BindingVMn> "y" <sym 0x100b180c8 rebase 0x1009d8e38> "G"`，而 `0x1009d8e38` 的描述符 = **`ReaderSettings`**（flags `0x51` → Struct）⇒ **`Binding<ReaderSettings>`**
**中文解释**：
- `cmp w8,#0x2` 对 `Bool?` 就是「`== .some(true)`」——`Optional<Bool>` 用 extra-inhabitants 打包进 1 字节：`0 = nil`、`1 = false`、`2 = true`。
- **新事实**：`EbookReaderView._settings` 的类型 = **`Binding<ReaderSettings>`**（字段 1；由「拷贝源 = `FieldOffsets[1]`」+「随后对这份副本调 `Binding.wrappedValue.getter`」两点合成，属强推断），其中 `ReaderSettings` 描述符 = `0x1009d8e38`（flags `0x51` → Struct），按拷贝字节数推算 `ReaderSettings ≈ 0xC2 B`、`Binding<ReaderSettings> ≈ 0xD2 B`；`_displayedNightMode` = **`State<Bool?>`**（字段 52，三态：未设定/关/开）。
- **事实**：`0x10002f860` 的 **0x150 B 全量读完，函数体内没有任何 `swift_once`**。⇒ 24b §5.11 记的「两个 `swift_once` 静态值（`0x100bd8cb8` / `0x100bd8c58`，初始化 `0x10019eba4` / `0x10019e288`）」**不在本函数体内**，只能在调用方 `0x10003c148`（`0x10003c400 bl 0x10002f860` 之后的分支）里。
- **未证实**：返回的 `w8 & 1` 是哪一位、`0x10009c7b8` 见证表调用干了什么，本轮未读全（列入 §3）。24b「两种外观 ShapeStyle」的猜测**在本函数内找不到直接证据**（既无 `swift_once`，也无 Color/ShapeStyle 元数据引用）。

---

## 2. 更正

1. **更正 24b §5.5 / §5.13 对 `0x10097fdf8` 的定性**（「字典类型元数据 holder」）。它**不是 holder**，而是 `0x1000260c8` 吃的**名称描述符** `{int32 relOff; uint32 len}`；缓存槽另有其人：`0x100b72b58`（`0x10018c1c4/c8`）。依据：`0x1000260c8` 的 `ldr x9,[x1]; asr x8,x9,#32; add x0,x1,w9,sxtw` 直接证明 x1 是「{rel32,len} + 名字在 desc+relOff」；`0x10097fdf8+0x93cac = 0x100a13aa4` 处的 21 字节 = `02 …` + `"ySSSo8NSBundleCG"`，语义与 `len` 精确吻合（5 + 16 = 21）。结论本身（`[String: Bundle]`）不变，且本轮升级为带 mangled 名的硬证据（`_DictionaryStorage<String, NSBundle>`）。
2. **更正 24b §5.3 的一句**：「`0x100035e34` 可读到 `swift_getKeyPath` + …」——**该函数里没有 `swift_getKeyPath`**。依据：`0x100035e34`（0xa0 B）全量 4 条 `bl` = `0x1000a1a40`（EbookReaderView 元数据）、`0x1000260c8`（类型元数据缓存 thunk，此处取 `State<Int>`）、`0x1009740f0`（`$s7SwiftUI5StateV12wrappedValuexvs` = State.wrappedValue setter）、`0x100035ed4`；另外 `rg -c 'getKeyPath' /tmp/txtr/full.asm` **0 命中**，`stubmap.json` 里 11 个 KeyPath 相关导入中只有 `swift_getAtKeyPath`（`0x100976e44`），**没有 `swift_getKeyPath` 这个导入**。取 State 元数据的真实路径是 `0x1000260c8` + 名称描述符 `0x1009895a0`（=`State<Int>`）。
3. **补正 24b §2.3 / §5.12 的「四个闭包目标均未读业务语义」**：本轮已给出四个目标的业务语义（§1.3.1–1.3.4），并顺带给出**两条前轮没有的定位事实**：
   - `0x1000b6708` / `0x1000b671c` 的落点不是直接尾跳，而是 `0x1000ae360`（0x40 B）——它「调元数据访问器 → 取 value witness 里的大小（`ldrb w8,[x8,#0x50]` 那套 `(size+0x10)&~mask` 计算）→ 把 `x20` 当 SwiftSelf 上下文 → `blr x19`」，即「只捕获 self 的闭包派发」；
   - `0x1000b6730` 落 `0x1000ac5a0`（0x5c B）= 同类的「上下文放 x2」派发（`br x3`），`0x100035e34` 正是从 x2 取视图值的。
4. **补充 24b §2.3 的第 2 个槽**：`0x1000aef58 → 0x1000c6690`（0x14 B）→ `bl 0x1000aefb0`（0x18 B）→ `ldr x0,[x20,#0x10]; bl 0x10004dcc4`。即最外层跳板只做「从上下文 +0x10 取 self 传给 `0x10004dcc4`」（`0x10004dcc4` 的视图指针在 x0，不在 x20）。

---

## 3. 未证实 / 待验证

**本轮新增缺口（4 条）**

1. **`0x100035248` 的中段分支语义**（`0x1000354ec` 之后）：本轮只读了「format switch + 与 `"EPUB"` 比较 + 12 个状态槽读写面 + 调用面」（529 条指令里已定位全部 `ldrsw`/`bl`）。为何 `0x100035418/0x10003541c` 要用 `csel` 在 `"MD"`/`"MOBI"` 之间选、以及 `0x1000354ec` 之后「非 EPUB 路径」到底做什么，未逐条读，未定论。
2. **`Book` 27 字段的运行期真实字节偏移**：本轮只证「槽位序号 → 字段名」和「声明类型与消费宽度一致」（§1.1.2）；这些偏移值本身是 `swift_getSingletonMetadata` 在运行期写进 `0x100b73880` 指向的元数据的（镜像里没有落地副本）。要拿精确布局（例如 `title` 是否恰好在 `0x10`）必须在设备上读该元数据。
3. **`0x10004e654` 的 `x0` 与 `x25` 哪个才是 `Book` 值本体**：24b §5.2 的疑问在「取值路径 = Book 字段偏移」这一层已闭合（§1.1.3），但 `x0 → x25` 的入口转存链（是该函数把 x0 直接搬到 x25，还是 x25 来自另一次解引用）本轮未逐条追，故「实参是内联 Book 拷贝还是 Book 指针」仍标待验证。
4. **`0x100035ed4`（0x6e0 B）语义未读全**：只做了标记扫描（`r246_35ed4.txt`，439 条；读写面 = `Book.format` 比较、`_pageCount`/`_readerReady`/`_state`/`_saveTask`/`_openingPageHasChanged`，加 `MainActor.shared`+Task）。⇒ 「页数落地 + 保存调度」是**推断**，未逐分支确认。

**本轮顺带产生的待验证（2 条）**

5. **`0x10097fe00…0x10097fe30` 六个兄弟名称描述符的引用点未追**（§1.2.4 只做解码）。目前只是「解码记录」，语义（尤其 `_ContiguousArrayStorage<(String, NSBundle)>` 那两条）属推断。
6. **`Book` 字段 #26 `deletedAt` 的 flags 字 = `0xfff6f432` 异常**（§1.1.1 注）：若按「相对指针」解会落到 `0x1001394de`（__text 内），不构成合法 FieldRecordFlags。字段名/类型/计数都自洽，只有这一格 flags 的语义未解（不能排除该位置被别的数据覆盖/共用）。
7. **`0x10002f860` 的返回值语义**（§1.4）：只证「读 `_displayedNightMode: State<Bool?>`，`cmp w8,#0x2`（=`.some(true)`）才走构造分支，最后 `and w0,w8,#0x1` 返回 Bool」；`0x10009c7b8` 那次「经 `0x100b26478` 见证表的调用」干了什么、返回值是哪一位，未读全。另外 `ReaderSettings`（`0x1009d8e38`）的字段表本轮未 dump（只取了名字/kind/尺寸估算）。

**前轮遗留、本轮未动（照抄 24b §5 编号，便于对账）**

| 24b §5 编号 | 事项 | 本轮状态 |
|---|---|---|
| §5.4 | `0x1000312f8` 里 `0x1000b6510` 枚举 payload 的枚举类型与分支条件 | 未动 |
| §5.6 | `0x10018aafc` 的 Swift 源级参数形态 | 未动 |
| §5.7 | `0x10019cc70`（0x20c B）归属与语义 | 未动 |
| §5.8 | `0x10018b264` 相等分支是否真冗余 | 未动 |
| §5.9 | Button#2 英文串 count 比可见字符多 1 | 未动 |
| §5.10 | Button#3 action `0x100036d50`、`0x1000b2f9c`/`0x1000510f0`、Button#1 的 4 个清理函数、`0x10043a530` | 只新增一处佐证：`0x100049a6c`（0x36c B）在 `0x100035a90` 里紧跟 `onFinish()` 被调用，仍未读体 |
| §5.11 | `0x10002f860`（0x150 B）与其两个 `swift_once` 静态值 | **部分闭合**：函数体已读全（§1.4），两个 `swift_once` 不在函数体内，只能在调用方；返回值的位语义仍未定 |

另：`0x10002f768`（0xf8 B，在 `0x100035a90` 里被 `_autoRunning==true` 分支调用）、`0x10003b9b8`（0x12c B）、`0x1000c8334`（0x29c B，Task 体）、`0x10043a55c`（0x208 B）本轮**只给地址与调用位点，未定性**。

---

## 4. 附：脚本与关键 dump

### 4.1 本轮脚本（/tmp/txtr/）

- `/tmp/txtr/r246_jd.py`：`desc(va)` 解 `{int32 relOff; uint32 len}` 名称描述符；`ren(ptr)` 把名字里的 `0x01`/`0x02` 符号引用解成 `__got` bind 名（经 `r172_symref.slot_decode`）。
  复算：
  ```
  python3 /tmp/txtr/r246_jd.py 0x10097fdf8 0x10097be70 0x1009895a0 0x10097b470 0x10097be80
  desc 0x10097fdf8 … | <sym 0x100b1d3b8 bind _$ss18_DictionaryStorageCMn> "ySSSo8NSBundleCG"
  desc 0x10097be70 … | <sym 0x100b1c068 bind _$s7SwiftUI5StateVMn> "ySbG"
  desc 0x1009895a0 … | <sym 0x100b1c068 bind _$s7SwiftUI5StateVMn> "ySiG"
  desc 0x10097b470 … | "ScPSg"
  desc 0x10097be80 … | <sym 0x100b1c068 bind _$s7SwiftUI5StateVMn> "yScTyyt" <sym 0x100b1d6f8 bind _$ss5NeverOMn> "GSgG"
  ```
- `/tmp/txtr/r246_bookscan.py`：扫 `bl 0x1001bf3b0` 后的 `ldrsw …, #slot`。输出：`bl sites = 348  distinct slots = 16`（16 槽全表见 §1.1.2）。
- `/tmp/txtr/r246_35248.txt`（529 条）、`/tmp/txtr/r246_35ed4.txt`（439 条）：`0x100035248` / `0x100035ed4` 的区间注解 dump（`r214_fast.py` + `r197_dump2.py`）。
- 复用：`r238_fields.py 0x1009d8f2c`（Book 27 字段）、`r238_fields.py 0x1009d7d74`（EbookReaderView 70 字段）。

### 4.2 复算命令清单

```
rg -c 'bl\s+0x1001bf3b0\b' /tmp/txtr/full.asm          # 695  （Book 元数据访问器调用点）
rg -c 'bl\s+0x1000260c8\b' /tmp/txtr/full.asm          # 9275 （类型元数据缓存 thunk）
rg -n  '97fdf8' /tmp/txtr/adrp_index.txt               # 3 处：0x10018c1d0 / 0x10018ce18 / 0x10018fe88
python3 /tmp/txtr/r238_fields.py 0x1009d8f2c           # Book：27 字段
python3 /tmp/txtr/r238_fields.py 0x1009d7d74           # EbookReaderView：70 字段
python3 /tmp/txtr/r214_fast.py 0x10004ea90 0x10004eb10 # 0x10004e654 读 book.title 的取值序列
python3 /tmp/txtr/r214_fast.py 0x1000260c8 0x10002610c # 元数据 thunk 本体
python3 /tmp/txtr/r214_fast.py 0x10002aad8 0x10002ab08 # swift_getSingletonMetadata 访问器
python3 /tmp/txtr/r214_fast.py 0x1001bf3b0 0x1001bf3c4 # Book 元数据访问器 thunk
python3 /tmp/txtr/r246_jd.py 0x10097bee0 0x10097b9e0  # State<Bool?> 与 Binding<ReaderSettings>
python3 /tmp/txtr/r214_fast.py 0x10002f860 0x10002f9b0 # §1.4 的 0x150 B 函数全量
```

### 4.3 关键字节证据（可复现）

```
# 名称描述符 0x10097fdf8 → _DictionaryStorage<String, NSBundle>
0x10097fdf8: ac 3c 09 00 15 00 00 00
0x100a13aa4: 02 13 99 10 00 79 53 53 53 6f 38 4e 53 42 75 6e 64 6c 65 43 47
             ^02 ^rel32=0x109913(->0x100b1d3b8, bind _$ss18_DictionaryStorageCMn)  ^"ySSSo8NSBundleCG"

# Book FieldDescriptor（27 条记录，步长 12，起始 0x100aa4f6c）
0x100aa4f58: 54 4f 0a 00 ...   (FieldDescriptor 头: kind=0, recordSize=12, numFields=27)

# Book.format 的类型描述符（0x1009ead52 的 0x01 直接符号引用落点）
0x1009d9118: flags=0x52 (kind=18 Enum)  name="BookFormat"
```

### 4.4 本轮定名表（新增/更新）

| 地址 | 尺寸 | 定名 | 依据 |
|---|---|---|---|
| `0x1000260c8` | 0x44 | 类型元数据缓存 thunk（`swift_getTypeByMangledNameInContext2` + 缓存槽） | §1.2.1 |
| `0x10002aad8` | 0x30 | 元数据访问器模板（`swift_getSingletonMetadata`） | §1.1.1 |
| `0x1009d9118` | — | `BookFormat` 枚举上下文描述符（rawValue 0..5 + 默认 AZW3） | §1.1.4 |
| `0x1009d7d74` | — | `EbookReaderView` 上下文描述符（70 字段） | §1.3 |
| `0x1000ae360` | 0x40 | 「只捕获 self」闭包派发（上下文 → x20/SwiftSelf，尾跳 `blr x19`） | §2 更正 3 |
| `0x1000ac5a0` | 0x5c | 「只捕获 self」闭包派发（上下文 → x2，尾跳 `br x3`） | §2 更正 3 |
| `0x1000aefb0` | 0x18 | 跳板：`ldr x0,[x20,#0x10]; bl 0x10004dcc4` | §2 更正 4 |
| `0x10004dcc4` | 0x194 | 切换 `_controlsVisible`，隐藏时清零 `_showSettings/_showDisplay/_showContents/_showBookmarks` | §1.3.1 |
| `0x100035e34` | 0xa0 | 写 `_pageCount`（`State<Int>`），再调 `0x100035ed4` | §1.3.2 |
| `0x100035a90` | 0x3a4 | 自动播放结束收尾：`_markedFinished=true` + `onFinish()` + spring 动画 Task | §1.3.3 |
| `0x100035248` | 0x848 | `Book.format == EPUB` 判定的主题/设置应用闭包 | §1.3.4 |
| `0x10002f860` | 0x150 | Bool 取用器：`_displayedNightMode == .some(true)`（`State<Bool?>`）时取 `_settings`（`Binding<ReaderSettings>`）的 wrappedValue | §1.4 |
| `0x1009d8e38` | — | `ReaderSettings` 上下文描述符（Struct，约 0xC2 B） | §1.4 |

（全文完。本轮所有结论均可由 §4.2 列表中的命令在 `/tmp/txtr` 复算。）
