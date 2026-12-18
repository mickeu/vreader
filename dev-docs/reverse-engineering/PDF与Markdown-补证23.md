# PDF 与 Markdown 补证 23：`_pdfLocationProvider` 调用点 与 `AppLanguage` FieldDescriptor 解码（第 215 轮）

> 轮次：215（任务书「补证 23」）。承接 `PDF与Markdown-补证22b.md` §6 的两条下一步。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，基址 `0x100000000`，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信）、`/tmp/txtr/r213_idx.pkl`（adrp+add 折叠索引）、`r197_lib.py` / `r197_dump2.py`、`r172_symref.py`。
> 本轮新脚本：`/tmp/txtr/r215_lib.py`（按 vaddr 读字节 / 解描述符 / 解 FieldDescriptor）、`/tmp/txtr/r215_enum.py`（AppLanguage.rawValue 跳表逐 case 解码）。
> 上游：`PDF与Markdown-补证22b.md` §3（#48 类型 `SwiftUI.State<Optional<() -> EbookLocation?>>`）、§4.2/§4.4、§6 第 1、4 条；`PDF与Markdown-补证22.md` #48 行（偏移 0x718、宽 24）。

## 0. 结论速览

1. **【定案】`txt_reader.AppLanguage` = 36 个无载荷 case 的 `enum AppLanguage: String`**（描述符 `0x1009d8c1c`，FieldDescriptor `0x100aa4ab8`，`numFields = 0x24 = 36`，记录 `kind = 2` = Enum）。
   - 36 个 case 名逐条读出（§1.2）；**每个 case 的 rawValue 由 `0x10018a4b0`（`AppLanguage.rawValue` getter）的 256 项字节跳表 `0x10097fbb0` 逐 case 解出**（§1.3），全部 36 条 = 与 case 名语义一致的 BCP-47 语言码（`system`→`"system"`、`simplifiedChinese`→`"zh-Hans"`、`brazilianPortuguese`→`"pt-BR"`、`norwegianBokmal`→`"nb"` …）。
   - 小串编码证据：`mov x1,#-0x1a00000000000000` = `0xE600000000000000` → Swift 小串 `countAndFlags` 高字节 `0xE0|len`；`mov x0,#0x7973 + movk 0x7473,lsl#16 + movk 0x6d65,lsl#32` = `"system"`（6 B）。⇒ **`rawValue` 是 `String`，小串内联，无堆分配**。
   - case 数 = `0x24`（FD）与描述符 `+0x18` 的 `0x24` 一致（同型枚举 `ReaderBackgroundStyle` 12 case ↔ `+0x18 = 0xc`），**且描述符 `+0x14 = 0`** ⇒ 无 payload 字段。
2. `_pdfLocationProvider` 调用点：见 §2（本节在追加中）。

## 1. 主攻二：`AppLanguage` 的 FieldDescriptor 与 rawValue（先做，闭合 补证22b §4.2 / §4.4）

### 1.1 描述符 `0x1009d8c1c` 逐字

```
1009d8c1c: 52 00 00 00   ; +0x00 flags = 0x52 → kind = 0x52 & 0x1f = 0x12 (18) = Enum
1009d8c20: 44 e6 ff ff   ; +0x04 parent rel = -0x19bc      → 0x1009d7264 = 模块 txt_reader
1009d8c24: 3c 70 fa ff   ; +0x08 name rel   = -0x58fc4     → 0x10097fc60 = "AppLanguage"
1009d8c28: c8 30 7b ff   ; +0x0c accessFunction rel = -0x84f38 → 0x10018bcf0（该枚举的元数据访问器）
1009d8c2c: 8c be 0c 00   ; +0x10 fields rel = +0xcbe8c     → 0x100aa4ab8 = FieldDescriptor
1009d8c30: 00 00 00 00   ; +0x14 NumFields = 0（无 payload 字段 ⇒ 无 case 带关联值）
1009d8c34: 24 00 00 00   ; +0x18 = 0x24 = 36（与 FD.numFields 相同；同型枚举 ReaderBackgroundStyle 0x1009d93c4 此处 = 0xc = 12）
```
对照样本（同模块，用来把 `+0x14 / +0x18` 的语义钉死）：
```
1009d737c (struct EbookLocation): 51 00 00 00 | ... | a4 ab 0c 00 | 05 00 00 00 | 02 00 00 00   → kind 0x11 Struct，NumFields 5，FOVO 2
1009d93c4 (enum ReaderBackgroundStyle): 52 00 00 00 | ... | 08 cb 0c 00 | 00 00 00 00 | 0c 00 00 00 → kind 0x12 Enum，NumFields 0，+0x18 = 12 = case 数
```
⇒ 结构体：`+0x14 = 字段数`、`+0x18 = FieldOffsetVectorOffset(=2)`；枚举：`+0x14 = 0`（无 payload 字段）、`+0x18 = case 数`（编译器把 case 数写在该槽；本枚举 36、ReaderBackgroundStyle 12，两处自洽）。

### 1.2 FieldDescriptor `0x100aa4ab8` 头 + 36 条记录

```
100aa4ab8: d6 59 f6 ff   ; mangled rel → 0x100a0a48e（该枚举的类型 mangled 名记录，二进制，见 §1.5）
100aa4abc: 00 00 00 00   ; super rel = 0（无父类/无 superclass）
100aa4ac0: 02 00         ; kind = 2 = Enum（同 EbookSearchTarget 结构体 FD kind = 0）
100aa4ac2: 0c 00         ; recSize = 12
100aa4ac4: 24 00 00 00   ; numFields = 0x24 = 36
```
记录自 `0x100aa4ac8` 起，每条 12 B：`[+0]flags(u32) [+4]type rel(4) [+8]name rel(4)`。**36 条记录全部 `flags = 0`、`type rel = 0`（rel32 为 0 ⇒ `type@ = rec+4` 自身，即「无类型记录」，正是「case 无关联值」的编码）**；case 序号 = 记录序号（= tag，0..35，与 §1.3 跳表索引一一对应，见 1.3 校验）。

| tag | case 名（name rel 解出） | name 串地址 |
|---|---|---|
| 0 | `system` | 0x100a94a97 |
| 1 | `simplifiedChinese` | 0x100a94aa0 |
| 2 | `english` | 0x100a94ab2 |
| 3 | `traditionalChinese` | 0x100a94ac0 |
| 4 | `spanish` | 0x100a94ad3 |
| 5 | `brazilianPortuguese` | 0x100a94ae0 |
| 6 | `hindi` | 0x100a94af4 |
| 7 | `indonesian` | 0x100a94afa |
| 8 | `japanese` | 0x100a94b05 |
| 9 | `korean` | 0x100a94b0e |
| 10 | `french` | 0x100a94b15 |
| 11 | `german` | 0x100a94b1c |
| 12 | `russian` | 0x100a94b23 |
| 13 | `vietnamese` | 0x100a94b2b |
| 14 | `thai` | 0x100a94b36 |
| 15 | `italian` | 0x100a94b3b |
| 16 | `dutch` | 0x100a94b43 |
| 17 | `swedish` | 0x100a94b49 |
| 18 | `danish` | 0x100a94b51 |
| 19 | `norwegianBokmal` | 0x100a94b58 |
| 20 | `finnish` | 0x100a94b68 |
| 21 | `polish` | 0x100a94b70 |
| 22 | `arabic` | 0x100a94b77 |
| 23 | `hebrew` | 0x100a94b7e |
| 24 | `czech` | 0x100a94b85 |
| 25 | `greek` | 0x100a94b8b |
| 26 | `hungarian` | 0x100a94b91 |
| 27 | `romanian` | 0x100a94b9b |
| 28 | `slovak` | 0x100a94ba4 |
| 29 | `croatian` | 0x100a94bab |
| 30 | `slovenian` | 0x100a94bb4 |
| 31 | `turkish` | 0x100a94bbe |
| 32 | `malay` | 0x100a94bc6 |
| 33 | `ukrainian` | 0x100a94bcc |
| 34 | `estonian` | 0x100a94bd6 |
| 35 | `latvian` | 0x100a94bdf |

（记录区 `0x100aa4ac8 .. +36*12 = 0x100aa4a78+…`，末条 #35 rec = `0x100aa4c6c`，其 name 字段 = `0x100a94bdf`；再往后 `0x100aa4c78` 起是下一条描述符的字段数据。）

### 1.3 `0x10018a4b0` = `AppLanguage.rawValue` getter：跳表 + 小串

函数边界（`r176_fstarts.json`）：`0x10018a4b0 .. 0x10018a6a4`（0x1f4 B；本函数内 35 处 `ret` 全为 `c0 03 5f d6`）。**注意：`full.asm` 丢掉了所有 `ret` 行**（本轮实测该函数 35 个 `ret` 在 full.asm 里无行），读稀疏跳表块时要把 `c0 03 5f d6` 补回来。

入口 6 条指令（默认值预置 = case 0 的返回值）：
```
10018a4b0  mov  x8, x0                 ; x0 = 枚举值（1 B tag 在低字节）
10018a4b4  mov  x1, #-0x1a00000000000000  ; 0xE600000000000000 → 小串 countAndFlags：高字节 0xE6 = 0xE0|6 ⟹ 长 6
10018a4b8  mov  x0, #0x7973            ; 小端两字节 's''y'
10018a4bc  movk x0, #0x7473, lsl #16   ; 't''s'
10018a4c0  movk x0, #0x6d65, lsl #32   ; 'e''m'   ⟹ x0 = "system\0\0"
10018a4c4  and  x8, x8, #0xff          ; 取 tag
10018a4c8  adrp x9, 0x10097f000
10018a4cc  add  x9, x9, #0xbb0         ; x9 = 0x10097fbb0 ← 256 项字节跳表
10018a4d0  adr  x10, 0x10018a4e0       ; 跳表基址（表项单位 = 4 B）
10018a4d4  ldrb w11, [x9, x8]          ; w11 = 表[tag]
10018a4d8  add  x10, x10, x11, lsl #2  ; 目标 = 0x10018a4e0 + 4*表项
10018a4dc  br   x10                    ; 间接跳转（switch）
```
每个分支块 = 「`mov x1,#0xE0|len<<56`」+「`mov/movk x0` 拼最多 8 字节」+ `ret`；`0x10018a500` 处直接是 `ret`（走入口预置的 `"system"`）。`String` 返回值走 `x0`（bits）+ `x1`（countAndFlags）。

**256 项表 `0x10097fbb0` 前 36 字节（有效区）与解码结果**（`r215_enum.py` 逐 case 复算）：

| tag | case | 目标地址 | 表项（= 字节值） | countAndFlags 高字节 | rawValue |
|---|---|---|---|---|---|
| 0 | `system` | 0x10018a500 | 8 | 0xe6 | `system` |
| 1 | `simplifiedChinese` | 0x10018a4e0 | 0 | 0xe7 | `zh-Hans` |
| 2 | `english` | 0x10018a588 | 42 | 0xe2 | `en` |
| 3 | `traditionalChinese` | 0x10018a5a0 | 48 | 0xe7 | `zh-Hant` |
| 4 | `spanish` | 0x10018a54c | 27 | 0xe2 | `es` |
| 5 | `brazilianPortuguese` | 0x10018a5e8 | 66 | 0xe5 | `pt-BR` |
| 6 | `hindi` | 0x10018a614 | 77 | 0xe2 | `hi` |
| 7 | `indonesian` | 0x10018a5b8 | 54 | 0xe2 | `id` |
| 8 | `japanese` | 0x10018a638 | 86 | 0xe2 | `ja` |
| 9 | `korean` | 0x10018a564 | 33 | 0xe2 | `ko` |
| 10 | `french` | 0x10018a62c | 83 | 0xe2 | `fr` |
| 11 | `german` | 0x10018a540 | 24 | 0xe2 | `de` |
| 12 | `russian` | 0x10018a558 | 30 | 0xe2 | `ru` |
| 13 | `vietnamese` | 0x10018a608 | 74 | 0xe2 | `vi` |
| 14 | `thai` | 0x10018a528 | 18 | 0xe2 | `th` |
| 15 | `italian` | 0x10018a594 | 45 | 0xe2 | `it` |
| 16 | `dutch` | 0x10018a51c | 15 | 0xe2 | `nl` |
| 17 | `swedish` | 0x10018a5d0 | 60 | 0xe2 | `sv` |
| 18 | `danish` | 0x10018a620 | 80 | 0xe2 | `da` |
| 19 | `norwegianBokmal` | 0x10018a668 | 98 | 0xe2 | `nb` |
| 20 | `finnish` | 0x10018a5dc | 63 | 0xe2 | `fi` |
| 21 | `polish` | 0x10018a5fc | 71 | 0xe2 | `pl` |
| 22 | `arabic` | 0x10018a65c | 95 | 0xe2 | `ar` |
| 23 | `hebrew` | 0x10018a674 | 101 | 0xe2 | `he` |
| 24 | `czech` | 0x10018a57c | 39 | 0xe2 | `cs` |
| 25 | `greek` | 0x10018a570 | 36 | 0xe2 | `el` |
| 26 | `hungarian` | 0x10018a698 | 110 | 0xe2 | `hu` |
| 27 | `romanian` | 0x10018a504 | 9 | 0xe2 | `ro` |
| 28 | `slovak` | 0x10018a680 | 104 | 0xe2 | `sk` |
| 29 | `croatian` | 0x10018a68c | 107 | 0xe2 | `hr` |
| 30 | `slovenian` | 0x10018a644 | 89 | 0xe2 | `sl` |
| 31 | `turkish` | 0x10018a5c4 | 57 | 0xe2 | `tr` |
| 32 | `malay` | 0x10018a650 | 92 | 0xe2 | `ms` |
| 33 | `ukrainian` | 0x10018a534 | 21 | 0xe2 | `uk` |
| 34 | `estonian` | 0x10018a510 | 12 | 0xe2 | `et` |
| 35 | `latvian` | 0x10018a4f8 | 6 | 0xe2 | `lv` |

表体原文（前 40 字节，`0x10097fbb0`）：
```
08 00 2a 30 1b 42 4d 36 56 21 53 18 1e 4a 12 2d 0f 3c 50 62 3f 47 5f 65 27 24 6e 09 68 6b 59 39 5c 15 0c 06 00 00 1e 00 6c …
```
（表长 256 B 是编译器为免去边界判断而展开的全宽表；**只有 0..35 被初始化**，`0x10097fbc4`（偏移 36）之后的字节已是相邻数据——偏移 108 起可见 ASCII `41 70 70 4c 61 6e 67 75 61 67 65 53 74 6f 72 65` = `"AppLanguageStore"`，说明越界 tag 不可达/未定义。）

**36/36 语义自洽校验**：`system→"system"`、`simplifiedChinese→"zh-Hans"`、`traditionalChinese→"zh-Hant"`、`brazilianPortuguese→"pt-BR"`、`norwegianBokmal→"nb"`、其余单语言 case → ISO 639-1 两字母码，与 case 名逐条吻合（无一条错配，见上表）。⇒ 这不是猜测，是「case 名 + 跳表索引 + 串字节」三方一致。

### 1.4 Swift 级定义（可直接实现）

```swift
public enum AppLanguage: String, CaseIterable, Codable {   // 具名：见 §3 未证实 2
    case system = "system"
    case simplifiedChinese = "zh-Hans"
    case english = "en"
    case traditionalChinese = "zh-Hant"
    case spanish = "es"
    case brazilianPortuguese = "pt-BR"
    case hindi = "hi"
    case indonesian = "id"
    case japanese = "ja"
    case korean = "ko"
    case french = "fr"
    case german = "de"
    case russian = "ru"
    case vietnamese = "vi"
    case thai = "th"
    case italian = "it"
    case dutch = "nl"
    case swedish = "sv"
    case danish = "da"
    case norwegianBokmal = "nb"
    case finnish = "fi"
    case polish = "pl"
    case arabic = "ar"
    case hebrew = "he"
    case czech = "cs"
    case greek = "el"
    case hungarian = "hu"
    case romanian = "ro"
    case slovak = "sk"
    case croatian = "hr"
    case slovenian = "sl"
    case turkish = "tr"
    case malay = "ms"
    case ukrainian = "uk"
    case estonian = "et"
    case latvian = "lv"
}
```
约束（字节实证）：
- **1 B 存储、无 payload**：tag 低字节直读（`and x8,x8,#0xff`，0x10018a4c4）；描述符 `+0x14 = 0` ⇒ 无关联值。
- **tag 顺序 = case 声明顺序 = FD 记录顺序 = 跳表索引**（三方 0..35 对齐，§1.2/§1.3）。
- `rawValue` 为 `String` 且全部 ≤ 7 B ⇒ **小串内联**（`x1` 高字节 `0xE0|len`，`x0` 直接拼字节），运行时零堆分配。
- tag 0 = `system`（默认「跟随系统」），其 rawValue 特例为字面量 `"system"`（入口预置值直接返回，跳表指向 `ret`）。

### 1.5 `0x10018a4b0` 的调用面（19 处 bl，13 个函数）

（`full.asm` 全文 `bl 0x10018a4b0` 计数 = 19；用 `r176_fstarts.json` 归并到 13 个函数）

| 调用点 | 所在函数 | 函数内偏移 |
|---|---|---|
| 0x10018ab2c | 0x10018aafc | +0x30 |
| 0x10018aca0 | 0x10018aafc | +0x1a4 |
| 0x10018acf4 | 0x10018acdc | +0x18 |
| 0x10018ad04 | 0x10018acdc | +0x28 |
| 0x10018ad84 | 0x10018ad60 | +0x24 |
| 0x10018add4 | 0x10018adc0 | +0x14 |
| 0x10018ae20 | 0x10018ae00 | +0x20 |
| 0x10018b0a0 | 0x10018b08c | +0x14 |
| 0x10018b288 | 0x10018b264 | +0x24 |
| 0x10018b298 | 0x10018b264 | +0x34 |
| 0x10018b40c | 0x10018b264 | +0x1a8 |
| 0x10018b51c | 0x10018b480 | +0x9c |
| 0x10018b9b8 | 0x10018b8c0 | +0xf8 |
| 0x10018c0c0 | 0x10018bd98 | +0x328 |
| 0x100337794 | 0x100337548 | +0x24c |
| 0x1003378f0 | 0x100337548 | +0x3a8 |
| 0x100337900 | 0x100337548 | +0x3b8 |
| 0x100337de8 | 0x100337c74 | +0x174 |
| 0x100337df8 | 0x100337c74 | +0x184 |

（下游语义待 §2 之后补：其中 `0x10018b264` = `AppLanguageStore.selection` setter（补证22b §4.2），`0x10018baf4` 同类的元数据访问器，可见这批调用集中在 `AppLanguageStore` 及其扩展；`0x100337548` / `0x100337c74` 属另一处应用层使用。）

## 2. 主攻一：`_pdfLocationProvider` 调用点（追加中）

## 3. 未证实 / 待验证

## 4. 更正（相对旧报告）
