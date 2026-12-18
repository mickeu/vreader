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
2. **【定案 · 闭合 补证22b §6 第 1 条】`_pdfLocationProvider`（#48）在全镜像只有 2 个代码访问点**：写点 `0x1000351a4`、读点 `0x10004f6c8`。二者都靠**类型 holder `0x10097c690`**（`{rel32=0x6ec20 → 0x1009eb2b0, len=0x12}`，缓存槽 `0x100b6f610`）拿元数据，再用**偏移向量槽 `ldrsw x8,[EbookReaderView 元数据, #0xd0]`**（index 48 → 0x718）定位字段 —— 立即数 `#0x718` 在代码里根本不出现。
   - 写点 `0x1000351a4`：`bl 0x1000a1a40` → `ldrsw x8,[x0,#0xd0]` → 拷 24 B State → `swift_allocObject(0x20 B)` 装 (fn, ctx) → 新闭包 `{0x1000b73ac, 盒}` → `bl 0x1009740f0`（State.wrappedValue.setter）。即 `self._pdfLocationProvider = { 传入的 ()->EbookLocation? 厚闭包 }`。
   - 读点 `0x10004f6c8`：`ldrsw x8,[x21,#0xd0]` → `bl 0x1000260c8` 取元数据 → `bl 0x1009740e4`（getter）→ `ldr x22,[sp]` → **`cbz x22`（Optional 判空）** → `ldr x20,[sp,#8]`（上下文）+ `add x8,sp,#0xd0`（sret 72 B）→ **`blr x22` 调闭包** → `bl 0x10009ce30` 释放闭包 → **`cmp x8,#1`（0x10004f7ac，比较返回结构 +0x28 那个字）** 判 `EbookLocation?` 的 tag → 归一后写回 #15 `_state`。
   - 触发路径：`0x10004f6c8` 由 metadata-dependent 跳板 `0x1000b2f6c` 包装，在 `0x10004e654`（工具条/菜单子视图，含 `Button(action:label:)` ×3、`Menu`）的 `0x10004ec9c` 作为 **`Button` 的 action**；写点由 `0x1000b66fc` 包装，在 `0x100034a64`（带 GeometryProxy/Binding/Color 的子视图）的 `0x100034ed4` 注入。详见 §2。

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

（记录区 `0x100aa4ac8 .. 0x100aa4c78`（36 × 12 = 0x1b0 B），末条 #35 rec = `0x100aa4c6c`，其 name 字段 = `0x100a94bdf`；`0x100aa4c78` 起是相邻的其它数据。）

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

（这批调用集中在 `AppLanguageStore` 及其扩展（`0x10018b264` = `selection` setter，补证22b §4.2；`0x10018baf4` = 该类元数据访问器）与另外两处应用层函数 `0x100337548` / `0x100337c74`；两者的语义**未**在本轮展开，见 §3 未证实 6。）

## 2. 主攻一：`_pdfLocationProvider` 的写点、读点与语义（闭合 补证22b §6 第 1 条）

### 2.0 怎么唯一锁定这个 State 槽：类型元数据「钥匙」`0x10097c690`

`r213_idx` 里查不到 0x1009eb2b0（#48 的类型记录）的代码引用 —— 因为 Swift 对泛型实例化元数据用的是**「相对指针 holder」**（`{rel32, u32 len}`，即任务书里的「惰性元数据 holder」）：

```
10097c690: 20 ec 06 00   ; rel32 = +0x6ec20 → 0x10097c690 + 0x6ec20 = 0x1009eb2b0 ✓（补证22b §3.2 那条 18 B 类型记录）
10097c694: 12 00 00 00   ; len = 0x12 = 18 B（与那条记录的实际长度逐 B 吻合）
```
该 holder 就是 `0x1000260c8`（懒元数据 typeref→metadata，x0=缓存槽 / x1=holder）的 x1 实参，x0 = 缓存槽 **`0x100b6f610`**。

`r213_idx` 全镜像查询：

| 目标 | 引用点 | 所在函数 | 用途 |
|---|---|---|---|
| `0x10097c690`（holder） | `0x10003521c` | 0x1000351a4 | 写点（State.wrappedValue.setter 前的 metadata） |
| `0x10097c690` | `0x10004f758` | 0x10004f6c8 | 读点（State.wrappedValue.getter 前的 metadata） |
| `0x100b6f610`（缓存槽） | `0x100035214` / `0x10004f750` | 同上两函数 | 同上 |

⇒ **`State<Optional<() -> EbookLocation?>>` 这个实例化在整个镜像里只有 2 个代码访问点**（写 1、读 1）；`_pdfLocationProvider` 没有第三个访问点。

两处都用「元数据访问器 + 偏移向量槽」定位字段（不是立即数偏移，所以在 full.asm 里搜 `#0x718` 是搜不到的）：
```
bl   0x1000a1a40          ; x0 = EbookReaderView 元数据（描述符 0x1009d7d74）
ldrsw x8, [x0, #0xd0]     ; 偏移向量槽 index = (0xd0-0x10)/4 = 48 → 字段 #48 = _pdfLocationProvider，值 = 0x718
add  x8, x19, x8          ; &self._pdfLocationProvider
```
（这解释了为什么 `#0x718` 的 193 处命中里没有一处与 `bl 0x1009740e4` 相邻 —— 上一轮建议的「扫立即数 0x718」路线不成立，必须扫偏移向量槽 `#0xd0`。）

### 2.1 写点：`0x1000351a4`（0xa4 B，`0x1000351a4..0x100035248`）= `_pdfLocationProvider` 的赋值

```
1000351b8  mov  x19, x2            ; x19 = self（EbookReaderView*，第三个实参）
1000351bc  mov  x20, x1            ; x20 = 入参 1（闭包上下文）
1000351c0  mov  x21, x0            ; x21 = 入参 0（闭包代码指针）
1000351c4  mov  x0, #0x0
1000351c8  bl   0x1000a1a40        ; EbookReaderView 元数据
1000351cc  ldrsw x8, [x0, #0xd0]   ; 字段 #48 偏移 = 0x718
1000351d0  add  x8, x19, x8        ; &self._pdfLocationProvider
1000351d4  ldr  x9, [x8, #0x10]
1000351d8  ldr  q0, [x8]           ; 拷 24 B State（_value 16B + _location 8B）到 sp+0x10
1000351dc  str  q0, [sp, #0x10]
1000351e0  str  x9, [sp, #0x20]
1000351e4  adrp x0, 0x100b21000
1000351e8  add  x0, x0, #0x900     ; 0x100b21900 = 0x20 B 闭包上下文盒的类型元数据
1000351ec  mov  w1, #0x20          ; 分配 0x20 B
1000351f0  mov  w2, #0x7
1000351f4  bl   0x100976ca0        ; swift_allocObject
1000351f8  stp  x21, x20, [x0, #0x10]   ; 盒+0x10 = fn，盒+0x18 = ctx
1000351fc  adrp x8, 0x1000b7000
100035200  add  x8, x8, #0x3ac     ; x8 = 0x1000b73ac = 新闭包的代码指针
100035204  stp  x8, x0, [sp]       ; sp[0..16] = 新闭包值 {0x1000b73ac, 盒}
100035208  mov  x0, x20
10003520c  bl   0x100977048        ; swift_retain(ctx)
100035210..100035220  bl 0x1000260c8  ; (x0=0x100b6f610, x1=0x10097c690) → State<Optional<()->EbookLocation?>> 元数据
100035224  mov  x1, x0
100035228  mov  x0, sp             ; x0 = 新值（16 B 闭包）
10003522c  add  x20, sp, #0x10     ; x20 = State 副本（swiftself）
100035230  bl   0x1009740f0        ; SwiftUI.State.wrappedValue.setter
```
语义：**`self._pdfLocationProvider = { 进参 (fn, ctx) }`**，即把调用方给的「厚闭包」再包一层再存进 State。
- 实参形态：`x0`/`x1` = 一个 `@escaping () -> EbookLocation?` 的（代码指针, 上下文），`x2` = `EbookReaderView` 自指（不是 swiftself，走的是普通 x2）。
- 中转体 `0x1000b73ac`（0x1c B）：
```
1000b73c0  ldp  x9, x20, [x20, #0x10]   ; x9 = 盒+0x10(fn)，x20 = 盒+0x18(ctx) → swiftself
1000b73c4  add  x8, sp, #0x8            ; x8 = sret 缓冲（EbookLocation? 72 B）
1000b73c8  blr  x9                      ; 调用真 provider
```
⇒ 存进去的闭包是**再抽象跳板**；真 provider 在 0x1000b73ac 这一层才被调。

调用面（谁把 provider 送进来）：
- `0x1000b66fc`（0xc B）= `adrp x2,0x100035000; add x2,x2,#0x1a4; b 0x1000ac5a0` → 即「把 0x1000351a4 当函数指针用」的 metadata-dependent 跳板；
- `0x1000b66fc` 被 **`0x100034a64`**（0x740 B）在 `0x100034ed4` 处取址，紧接 `stp x11, x9, [x8]`（x11 = 0x1000b66fc，x9 = 该 sub-view 捕获的上下文）写进一个正在构造的子视图结构体的**动态字段槽**（`ldrsw x8,[x10,#0x24]`，字段 index 5）。
- `0x100034a64` 的 bl 面：`GeometryProxy.size`(0x100973094)、`State.wrappedValue.getter`×3、`Binding.wrappedValue.getter`、`UIColor(SwiftUI.Color)`、`Color.black`、`Color.opacity`、`accessibilityIdentifier`、`accessibilityHidden` 等 ⇒ 它是 EbookReaderView.body 体系里的一个**子视图构建函数**（带几何/配色/Binding 的容器/工具条），在渲染时把「取 PDF 位置」的 provider 注入宿主 `@State`。

### 2.2 读点：`0x10004f6c8`（0x49c B，`0x10004f6c8..0x10004fb64`）= 调 `pdfLocationProvider?()` 并消费返回值

前段（0x10004f6c8..0x10004f7f0）逐条：
```
10004f6e0  mov  x19, x0             ; x19 = self（EbookReaderView*，第一个实参）
10004f6e8  bl   0x1000a1a40         ; EbookReaderView 元数据 → x21
10004f6f0  ldrsw x8, [x0, #0xb8]    ; 字段 #42 = _selectionSearchQuery，偏移 0x...
10004f6f4  add  x8, x19, x8
10004f6f8..10004f704  ldr q0,[x8] / ldr x8,[x8,#0x10] → str 到 sp+0xd0（拷 24 B State）
10004f708  mov  x8, #-0x2000000000000000   ; 0xE000000000000000 = Swift 小串「长度 0」→ 空串 ""
10004f70c  stp  xzr, x8, [sp, #0x140]      ; 新值 = ""（16 B）
10004f710..10004f720  bl 0x1000260c8       ; (0x100b6ecf0, 0x10097bf50) = 该 State 的元数据
10004f724  mov  x1, x0 ; add x0, sp, #0x140 ; add x20, sp, #0xd0
10004f730  bl   0x1009740f0         ; _selectionSearchQuery = ""（清空搜索框）
10004f734  ldrsw x8, [x21, #0xd0]   ; ★ 字段 #48 偏移槽 → 0x718（_pdfLocationProvider）
10004f738  add  x8, x19, x8
10004f73c  ldr  x9, [x8, #0x10]
10004f740  ldr  q0, [x8]
10004f744  str  q0, [sp, #0x80]     ; 拷 24 B State 到 sp+0x80
10004f748  str  x9, [sp, #0x90]
10004f74c  adrp x0, 0x100b6f000
10004f750  add  x0, x0, #0x610      ; 缓存槽 0x100b6f610
10004f754  adrp x1, 0x10097c000
10004f758  add  x1, x1, #0x690      ; holder 0x10097c690 → 0x1009eb2b0（State<Optional<()->EbookLocation?>>）
10004f75c  bl   0x1000260c8         ; 取元数据 → x0
10004f760  mov  x8, sp              ; x8  = sret 缓冲（Optional 闭包 16 B）
10004f764  add  x20, sp, #0x80      ; x20 = &State 副本（swiftself）
10004f768  bl   0x1009740e4         ; ★ SwiftUI.State.wrappedValue.getter
10004f76c  ldr  x22, [sp]           ; x22 = 闭包代码指针（Optional 第 1 字）
10004f770  cbz  x22, 0x10004f7dc    ; ★ Optional 判空：fn==0 ⇒ .none（跳过调用）
10004f774  ldr  x20, [sp, #0x8]     ; x20 = 闭包上下文
10004f778  add  x8, sp, #0xd0       ; x8 = sret 缓冲（EbookLocation? 72 B）
10004f77c  blr  x22                 ; ★★ 调闭包：provider() → EbookLocation?
10004f780  mov  x0, x22
10004f784  mov  x1, x20
10004f788  bl   0x10009ce30         ; 闭包析构：cbz x0 → 否则 swift_release(x1)（= 释放盒）
10004f78c  ldp  q0, q1, [sp, #0xd0] ; 返回值 +0x00..+0x20
10004f790  stp  q0, q1, [sp, #0x140]
10004f794  ldp  x9, x8, [sp, #0xf0] ; x9 = +0x20（fragment 低位），x8 = +0x28（fragment 高位/countAndFlags）
10004f798  str  x9, [sp, #0x160]
10004f79c  ldr  q0, [sp, #0x100]    ; +0x30（pdfPoint）
10004f7a0  str  q0, [sp, #0x30]
10004f7a4  ldrb w9, [sp, #0x110]    ; +0x40（pdfPoint 的 Optional tag 字节）
10004f7a8  strb w9, [sp, #0x40]
10004f7ac  cmp  x8, #0x1            ; ★★ 对返回 EbookLocation? 判 tag：比较 +0x28 那个 8 B 字与 1
10004f7b0  b.ne 0x10004f88c         ; tag != 1 ⇒ .some 支路；tag == 1 ⇒ 落到 0x10004f7b4
```
支路归一（两条支路最后都走 0x10004f7f4）：
- `0x10004f7b4..0x10004f7d8`（tag==1，即 .none）：把返回数据拷进 `x29-0xd0` 的栈槽，并**强制写入 `[x29-0xa8] = 1`**（也就是把 +0x28 归一为 1）；pop `q0`(+0x30 段) 与 `ldrb`(+0x40)。
- `0x10004f7dc..0x10004f7f0`（`cbz x22` 无闭包）：`movi.16b v0,#0` → `stp q0,q0,[x29,#-0xd0]`；`mov w8,#1` → `stp xzr, x8, [x29,#-0xb0]`（= +0x20 零、**+0x28 = 1**）；`stp xzr,xzr,[x29,#-0xa0]`；`sturb wzr,[x29,#-0x90]`。
  ⇒ **无闭包路径与 tag==1 路径构造完全同形的值** ⇒ **`+0x28 == 1` 就是「无位置 / .none」的编码**（推断依据即此对照；见 §3 未证实 1）。
- `0x10004f88c..0x10004f8a4`（tag != 1，.some）：把 32 B + +0x20 字 + +0x30 段 + +0x40 字节**原样**拷进另一组栈槽（不覆盖 +0x28）⇒ 保留 payload。

后续消费（0x10004f7f4 起）：
```
10004f7f4  ldrsw x8, [x21, #0x4c]   ; 字段 #15 = _state（一个大 State：拷 0x68 B：+0x0/+0x20/+0x40/+0x60）
10004f7fc..10004f818  拷 0x68 B 到 sp+0xd0..
10004f81c..10004f82c  bl 0x1000260c8 ; (0x100b6eca0, 0x10097bed0) → State<...> 元数据
10004f83c  bl   0x1009740e4         ; _state.wrappedValue.getter → 副本在 sp+0x140
10004f848  bl   0x100028350         ; 0x48 B 结构逐字段赋值（ldr q0/str q0 … + swift_bridgeObjectRetain([x0+0x28])）
10004f850  bl   0x10002aa54         ; 释放旧值：swift_bridgeObjectRelease([x0+0x38]) + ([x0+0x58])
10004f868  bl   0x100029a38         ; VWT destroy（x1=0x100b6e368, x2=0x10097d420）
10004f8ac  ldrsw x9, [x21, #0xc4]   ; 字段 #45（拷 0x50 B：+0x0/+0x10/+0x20/+0x30/+0x40）
10004f924  bl   0x100029c5c         ; VWT initWithCopy（0x100b6ecc0 / 0x10097bf10）
10004f930..10004f940  bl 0x1000260c8 + bl 0x1009740f0  ; 写另一个 State
10004f968  bl   0x100029a38         ; destroy 临时
10004f970  bl   0x1001bf3b0         ; 取某枚举类型元数据（+0x5c 偏移槽）
10004f978  ldrb w8, [x19, x8]       ; 读 self 的该 1 B 枚举
10004f97c..10004f9c0  cmp w8,#0..5 分支 → 拼 3~4 B 小串：
      tag0="TXT"(0x10004f9d4: 0x5854+0x54) / tag1="PDF"(0x10004f9b0: 0x4450+0x46) /
      tag3="MD"(0x10004f994: 0x444d) / tag4="MOBI"(0x10004f9f4: 0x4f4d+0x4942) /
      tag5="AZW"(0x10004f9c8: 0x5a41+0x57) / >5 或其它="AZW3"(0x10004fa04: 0x5a41+0x3357)；
      tag2 → 0x10004f9e4 直接 swift_bridgeObjectRelease 后跳到 0x10004fa34（跳过后续两段）
10004fa20  bl   0x100975ea8         ; _stringCompareWithSmolCheck（x2 = 0x5045+0x4255 = "EPUB"，x3 = 0xE4 长 4）
10004fa30  tbz  w22, #0x0, 0x10004fb08   ; 若 == "EPUB" 则跳过后面两段
10004fa34..10004fb48  写 #53 _epubCanvas / #58 _searchCanvasSnapshot / #60 / #41 等 State
```
⇒ 读点函数整体是「**用户触发（按钮）→ 取 PDF 当前位置 → 落到宿主阅读器状态**」的一段逻辑：先清空搜索框（#42），再调 provider 拿 `EbookLocation?`，把结果归一后写进 #15 `_state`（经 0x100028350 逐字段赋值）与 #45，并读一个 1 B 枚举（"PDF"/"MD"/"TXT"/"EPUB" 小串比较）来决定后续分支。

调用面（谁调 0x10004f6c8）：
- `0x1000b2f6c`（0x14 B）= `adrp x0,0x1000a1000; add x0,x0,#0xa40; adrp x1,0x10004f000; add x1,x1,#0x6c8; b 0x1000c0bfc`（x0 = EbookReaderView 元数据访问器，x1 = 0x10004f6c8）；
  `0x1000c0bfc`：`str x1,[sp,#8]` → `blr x8(=MA)` 取元数据 → `ldur x8,[x0,#-8]`（描述符）→ `ldrb w8,[x8,#0x50]` → `(x8+0x10) & ~x8` → `add x0, x20, x8` → `br x1`（即「按元数据算动态偏移后尾调 0x10004f6c8」）。
- `0x1000b2f6c` 在 **`0x10004e654`**（0xe50 B）的 `0x10004ec9c` 被取址，与 `x2 = 0x10004fb64`（闭包析构器）一起作为 `Button(action:label:)` 的 `action` 实参：
```
10004ec98..10004eca4  adrp/add x0 = 0x1000b2f6c ； x2 = 0x10004fb64
10004ecac  mov  x1, x20           ; 上下文（刚 swift_allocObject 的盒）
10004ecc4  bl   0x10097412c       ; IMPORT $s7SwiftUI6ButtonV6action5labelACyxGyyc_xyXEtcfC
```
- `0x10004e654` 的 bl 面：`Button(action:label:)` ×3、`accessibilityLabel`、`_FlexFrameLayout`、`Text(_:)`/`Font.system(size:weight:design:)`、`Menu(content:label:)`、`swift_getKeyPath`、`State.wrappedValue.getter` ×2 ⇒ 它是 EbookReaderView 的**工具条/菜单子视图构建函数**。

### 2.3 「何时设置 / 何时调用 / 返回值怎么用」一句话链

1. **设置**：子视图构建函数 `0x100034a64` 在渲染期把「取 PDF 位置」的 provider（厚闭包 fn+ctx）交给 `0x1000351a4`，后者包一层再抽象跳板 `0x1000b73ac` 后经 `State.wrappedValue.setter`（`0x1009740f0`）写入 `self._pdfLocationProvider`（字段 #48，偏移 0x718，24 B）。
2. **调用**：`0x10004e654` 的某个 `Button` 的 **action**（`0x10004f6c8`）被点击时：
   `State.wrappedValue.getter`（`0x1009740e4`）→ 取出 Optional 闭包 → `cbz x22` 判空 → `blr x22` 调 provider（sret 缓冲 72 B）→ `0x10009ce30` 释放闭包盒。
3. **返回值**：`EbookLocation?`（72 B；`.none` 编码为 +0x28 那个 8 B 字 == 1）。两分支归一后写进 #15 `_state`（`0x100028350` 逐字段赋值 + retain/release，再经 `State.wrappedValue.setter`），顺带清空 #42 `_selectionSearchQuery`、写 #45、按 1 B 枚举（PDF/MD/TXT/EPUB）分支。

### 2.4 对 补证22b #48 类型结论的独立证据（第 4 条）

- `cbz x22`（0x10004f770）判的是 Optional 的第 1 个字 = 闭包代码指针 ⇒ `Optional<函数类型>`；
- `blr x22` 时 **x20 = 上下文**（0x10004f774 `ldr x20,[sp,#0x8]`），**x8 = sret 缓冲**（0x10004f778 `add x8,sp,#0xd0`）⇒ 无参、返回大值（sret）的函数类型 `() -> T`；
- sret 缓冲 72 B，正好 = `size(EbookLocation)`（`0x1009d737c`，字段偏移向量实测 `[0, 8, 0x10, 0x20, 0x30]`、size 0x48 = 72：`section:Int@0 / fraction:Double@8 / chapterFraction:Double?@0x10 / fragment:String?@0x20 / pdfPoint:CGPoint?@0x30`）；
- 调用后对 +0x28 做 `cmp …, #1` 的 Optional tag 判定。
⇒ 「`_pdfLocationProvider: (() -> EbookLocation?)?`」四条独立证据齐（类型记录 0x1009eb2b0 句法 + 24 B 宽度 + 析构 0x1000acec0 + 本调用点）。

## 3. 未证实 / 待验证

1. **`cmp x8,#1`（0x10004f7ac）的确切语义**：本报告断为「`Optional<EbookLocation>` 的 tag 槽在返回结构 +0x28（= `fragment: String?` 的高 8 B 字），值 1 = .none、非 1 = .some」。依据是「`cbz x22` 无闭包支路（0x10004f7dc）构造出的值与 tag==1 支路同形且同样写 1」（§2.2）。**未**从 Swift 运行时侧（`swift_getEnumTagSinglePayload` / 该类型 VWT 的 tag 函数）二次验证；也未解释为什么富余位落在 +0x28 而不是 `chapterFraction` 的 tag 字节（+0x18）。
2. **`0x10004e654` / `0x100034a64` 的 Swift 源级名字**：镜像 LC_SYMTAB 已 strip，两函数只能按 bl 面定性为「工具条/菜单子视图」与「带几何/配色的子视图构建器」，具体源函数名未知。
3. **`0x1000c0bfc` / `0x1000ac5a0` 这两个「metadata-dependent function pointer」跳板**的准确语义未逐条证明（本轮只给出指令链：`blr MA → ldur [meta-8] → ldrb [desc+0x50] → (x+0x10)&~x → add x20,x → br x3`）；`0x1000b2f6c`/`0x1000b66fc` 的 x0/x1/x2 约定据此推断。
4. **holder 的 `len = 0x12` 的消费方式**：本轮只核到「值与 0x1009eb2b0 记录长度一致」，未读 `0x1000260c8` 内部如何用该 len（传给 `swift_getTypeByMangledNameInContext` 的 len 参数？）。
5. **`AppLanguage` 的协议一致性**：本轮只证 `enum AppLanguage: String`（36 case / 1 B / rawValue 表）；未在本轮核查 `CaseIterable` / `Codable` / `Equatable` 的一致性记录（0x1009d8c1c 之后的协议表），§1.4 的 `CaseIterable, Codable` 属**未证实**（仅按 `0x10018a4b0` 调用面与常见用法推断，需另查 `__swift5_proto`）。
6. **`0x10018a4b0` 调用面里 `0x100337548` / `0x100337c74`（5 处 bl）** 的上层语义未读（属应用层使用，如系统语言映射 / 设置页）。
7. **跳表 `0x10097fbb0` 只有 0..35 被初始化**：36..255 落进相邻数据（偏移 108 起就是 ASCII `"AppLanguageStore"`），越界 tag 行为未定义；本报告只按 0..35 解释。

## 4. 更正（相对旧报告）

1. **更正 补证22b §4.2**：「`0x10018b264` 里 `bl 0x10018a4b0` 形态高度指向 `AppLanguage.rawValue: String`，未逐 case 展开」→ 本轮已逐 case 展开：`0x10018a4b0` = `AppLanguage.rawValue` getter，36 case 全解（§1.3）。
2. **更正 补证22b §4.4**：「`AppLanguage` 的 case 数与名字待核（1 B 宽）」→ 36 个 case 名全列（§1.2），描述符 `+0x14 = 0`（无 payload）、`+0x18 = 0x24 = 36`。
3. **更正 补证22b §6 第 4 条里「偏移 0x718 → 槽槽或 `ldrsw …, #0x718` 相关」的找法**：访问点用的是**元数据偏移向量槽 `#0xd0`**（index 48），不是立即数 `#0x718`；且代码引用的是**类型 holder 0x10097c690 / 缓存槽 0x100b6f610**，不是 0x1009eb2b0 本身（r213_idx 对该地址 0 命中）。
4. **补充 补证22b §3.2**：`0x1009eb2b0` 这条 18 B 记录除被 FieldDescriptor 记录（0x100aa326c）引用外，还被 **`0x10097c690`** 的 holder（`{rel32=0x6ec20, len=0x12}`）引用 —— 后者才是代码侧取元数据的入口（§2.0）。
5. **补充 补证22b §4.5**（`EbookLocation` 尺寸沿用 72 B）：本轮从元数据 `0x100b1e7f8` 实读偏移向量 `[0, 8, 0x10, 0x20, 0x30]`，与 72 B 自洽；5 字段类型串实测：`Si`/`Sd`/`SdSg`/`SSSg`/`<CGPoint>Sg`。

## 5. 本轮脚本与复算

- `/tmp/txtr/r215_lib.py`：`rd/u32/s32/u16/u64/cstr/rel/desc/fd/fields`（vaddr → fileoff = vaddr-0x100000000）。
- `/tmp/txtr/r215_enum.py`：从 0x100aa4ab8 读 36 个 case 名 + 从 0x10097fbb0 读跳表 + 逐块解小串（`mov x1,#0xE0|len<<56` + `mov/movk x0`）；`full.asm` 缺的 `ret`（`c0 03 5f d6`）在本脚本里补回。
- `/tmp/txtr/r215_scan.py` / `r215_scan2.py` / `r215_scan3.py` / `r215_scan4.py`：`full.asm` 单趟扫描（bl 0x1009740e4 = 1632 处；函数并集法 9 个候选；`bl 0x1000a1a40` + 紧随 `ldrsw …, #0xd0` 唯一命中 0x1000351cc → 由此锁定全镜像唯一读写两点）。
