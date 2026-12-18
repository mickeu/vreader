# EPUB 完整实现 · 补证 26：`ReaderBackgroundStyle` 枚举 case 表（12 case）+ `TextAnnotation.CodingKeys` 存在且键名 = 属性名 / `ReaderSettings` 无 `CodingKeys`

- 轮次：第 271 轮（EPUB 补证 26）
- 时间：2026-12-19 00:43 起（UTC+8），中途两次外部中断（App 重启 / 网络 -1005），已续跑
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）
- 函数边界来源：`/tmp/txtr/r176_fstarts.json`（LC_FUNCTION_STARTS，30460 条；唯一可用）
- 依据：二进制原始字节（本轮全部结论均为**直接读字节**，未依赖反汇编）；辅助用 `r255_layout.py`（类型表 join）、`r271_enum.py`、`r271_ck.py`（本轮新写）
- 主攻：补证 24 未证实 5（`ReaderBackgroundStyle` 枚举 case 表）、补证 24 未证实 6（`TextAnnotation` / `ReaderSettings` 的 `CodingKeys`）
- 前序：`EPUB-完整实现-补证24.md`（未证实 5/6）、`EPUB-完整实现-补证25.md`（下一步建议 1/2 正是本轮两题）

## 结论先行

1. **补证 24 未证实 5 已闭合**：`ReaderBackgroundStyle` 是 **12 个无载荷 case** 的 Swift 枚举，枚举描述符 `0x1009d93c4`、FieldDescriptor `0x100aa5edc`，12 条 FieldRecord 名字按顺序为
   **`solid` / `paper` / `linen` / `parchment` / `bookPaper` / `kraftPaper` / `cottonPaper` / `mist` / `sand` / `wood` / `silk` / `image`**
   （见 §1.4 逐条地址 + 字节原文）。静态 metadata `0x100b278b0`（`md[0]=0x201` = Enum metadata kind）、VWT `0x100b27830`：`size=1 stride=1 flags=0x00200000 extraInhabitantCount=0xf4=244` ⇒ `256−244 = 12`，与 12 条 case **算术自洽**（§1.5）。
2. **补证 24 未证实 6 闭合（两半，结论相反）**：
   - **`TextAnnotation` 有 `CodingKeys`**：合成 `CodingKeys` 枚举描述符 `0x1009d8fe4`、FieldDescriptor `0x100aa5658`，11 个 case 名 `id / bookId / startOffset / length / selectedText / type / color / note / chapterTitle / createdAt / updatedAt` 与 `TextAnnotation`（描述符 `0x1009d8e54`，FD `0x100aa5270`）的 11 个字段名**逐项同序完全相同**（11/11，§2.2）⇒ JSON 键名与属性名一致（camelCase），没有改名。
   - **`ReaderSettings` 没有 `CodingKeys`**：全 `__swift5_types`（1110 个类型描述符，其中 227 个枚举）扫描后，**没有任何 `CodingKeys` 枚举（也没有任何其它枚举）持有那 21 个字段名**；与 21 个字段名交集最大的是无关 UI 枚举 `ReaderSettingsSubpanel`（`0x1009dbd00`，4/21）⇒ `ReaderSettings` 的 21 个字段**不在任何 `CodingKeys` 里**（§2.3）。
3. **附带事实**：本二进制里 `CodingKeys` 枚举共 **30 个**，但名字串只有 **8 个实例**（`0x100979654 / 0x10097b6f0 / 0x10097d820 / 0x10097e8a0 / 0x100981630 / 0x1009845f0 / 0x10098b478 / 0x10099a498`，均在 `__TEXT,__const`），即编译器把同名字符串做了共享（8 个串被 30 个描述符共用，§2.4）。**字段名/case 名本身在 `__swift5_reflstr`**（`0x100a92830..0x100aa1cb2`），与那 8 处 `CodingKeys` 字串所在的 `__TEXT,__const`（`0x100979200..0x1009c8703`）是两个区。
4. **ABI 口径修正**：本二进制的 `ContextDescriptorKind` 用 **`Type_First = 16`**（`r262_MetadataValues.h:1995-2026`：Class=16 / Struct=17 / Enum=18），所以描述符首字 `0x51` = **Struct**、`0x52` = **Enum**（§3 更正 2）。旧脚本按「Struct=2 / Enum=3」写的 KIND 表会把它们全标成错名，本轮已改。

## 1. 闭合 补证 24 未证实 5：`txt_reader.ReaderBackgroundStyle` 12 case 表

### 1.1 定位链（三步，全部可复核）

1. **被谁引用**：`ReaderBackgroundDesign`（描述符 `0x1009d93a8`，flags `0x51` = Struct）的 `#0` 字段 `style`，`r255_layout.py 0x1009d93a8` 输出 `[ 0] style off=0x0 flags=0x2 «ReaderBackgroundStyle»`（`flags=0x2` = 变长/间接 typeref 记录，指向同模块类型描述符）。
2. **描述符在哪**：扫 `__TEXT,__swift5_types`（`0x100ac5118`，长 `0x1158` B，1110 条 4 字节相对指针），找 `Name` 指向 `ReaderBackgroundStyle` 的那条 ⇒ 槽位 `0x100ac5408`（第 188 条）→ **描述符 `0x1009d93c4`**。
3. **metadata/VWT**：描述符被引用为 metadata 的 `Description`（`md+8`）⇒ 静态 metadata `0x100b278b0`、VWT `0x100b27830`（由 `r171_fixups.pkl` 的 rebase 目标反查，与补证 24 §5.3 的 `ReaderBackgroundDesign` 家族一致）。

### 1.2 描述符 `0x1009d93c4` 字节原文（`r271_enum.py 0x1009d93c4`）

```
0x1009d93c4: 52 00 00 00 | 9c de ff ff | 54 9e fa ff | 9c a6 81 ff | 08 cb 0c 00 | 00 00 00 00 | 0c 00 00 00
```

| 偏移 | 字节原文 | 值 | 中文解释 |
|---|---|---|---|
| +0x00 | `52 00 00 00` | `0x52` | `Kind = 0x12 = 18 = Enum`（`Type_First(16)+2`），`IsUnique = 0x40` 置位，`IsGeneric = 0` ⇒ **非泛型枚举** |
| +0x04 | `9c de ff ff` | `-8548` | `Parent` 相对指针：`0x1009d93c8 − 8548 = 0x1009d7264`；该处 flags `0x00000000` = **Module**，其 `Name` 解析为 `'txt_reader'`（`0x1009792d2`）⇒ 说明这是**顶层类型**（父上下文 = 模块） |
| +0x08 | `54 9e fa ff` | `-352684` | `Name` → `0x100983220` = `"ReaderBackgroundStyle"`（在 `__TEXT,__const`） |
| +0x0c | `9c a6 81 ff` | `-8280420` | `AccessFunctionPtr`（metadata 访问器，本类型静态 metadata 已存在，不调用也无妨） |
| +0x10 | `08 cb 0c 00` | `+838408` | `Fields` → **FieldDescriptor `0x100aa5edc`** |
| +0x14 | `00 00 00 00` | `0` | `NumFields = 0`（无载荷成员 ⇒ 所有 case 都不带关联值） |
| +0x18 | `0c 00 00 00` | `12` | **= case 数 12**（与 §1.4 的 12 条 FieldRecord 相等；这组「枚举 +0x18 == FD.NumFields」在本二进制 227 个枚举中有 167 个成立，其余是 Clang 导入枚举等，见 §3 更正 3） |

**描述符长度 = 28 字节**：紧跟其后的 `0x1009d93e0` 是另一个合法描述符（flags `0x51`=Struct、`Parent` 同为 `0x1009d7264`），名字 `ReaderBackgroundSurface`（`__swift5_types` 第 189 条）。⇒ 本二进制的枚举描述符**只有 28 字节**，未出现 ABI 头 `r262_Metadata62.h:4959-4962` 的 `NumPayloadCasesAndPayloadSizeOffset` / `NumEmptyCases` 两个尾部字段（见 §未证实 3）。

### 1.3 FieldDescriptor `0x100aa5edc`

```
0x100aa5edc: ae ed f6 ff | 00 00 00 00 | 02 00 | 0c 00 | 0c 00 00 00
```

| 偏移 | 字节 | 值 | 解释 |
|---|---|---|---|
| +0x00 | `ae ed f6 ff` | `-594514` | `MangledTypeName` → `0x100a14c8a`（压缩 mangled 名，二进制形，未解） |
| +0x04 | `00 00 00 00` | 0 | `Superclass`（枚举无超类） |
| +0x08 | `02 00` | `2` | `Kind = 2`（`FieldDescriptor` 的 kind 值；枚举 case 表=2） |
| +0x0a | `0c 00` | `12` | `RecordSize = 12` 字节/条 |
| +0x0c | `0c 00 00 00` | `12` | `NumFields = 12` ⇒ **12 个 case** |

### 1.4 12 条 case 记录（`0x100aa5eec` 起，步长 12）

每条 12 字节 = `flags u32 | TypeRel s32 | NameRel s32`。**12 条的 `flags=0x0` 且 `trel=0`（无类型）⇒ 全部是「无关联值的简单 case」**。

| # | 记录地址 | 字节原文 | `NameRel` | 名字串地址 | **case 名** |
|---|---|---|---|---|---|
| 0 | `0x100aa5eec` | `00 00 00 00 00 00 00 00 c2 f7 fe ff` | `-67646` | `0x100a956b6` | **`solid`** |
| 1 | `0x100aa5ef8` | `00 00 00 00 00 00 00 00 bc f7 fe ff` | `-67652` | `0x100a956bc` | **`paper`** |
| 2 | `0x100aa5f04` | `00 00 00 00 00 00 00 00 b6 f7 fe ff` | `-67658` | `0x100a956c2` | **`linen`** |
| 3 | `0x100aa5f10` | `00 00 00 00 00 00 00 00 b0 f7 fe ff` | `-67664` | `0x100a956c8` | **`parchment`** |
| 4 | `0x100aa5f1c` | `00 00 00 00 00 00 00 00 ae f7 fe ff` | `-67666` | `0x100a956d2` | **`bookPaper`** |
| 5 | `0x100aa5f28` | `00 00 00 00 00 00 00 00 ac f7 fe ff` | `-67668` | `0x100a956dc` | **`kraftPaper`** |
| 6 | `0x100aa5f34` | `00 00 00 00 00 00 00 00 ab f7 fe ff` | `-67669` | `0x100a956e7` | **`cottonPaper`** |
| 7 | `0x100aa5f40` | `00 00 00 00 00 00 00 00 ab f7 fe ff` | `-67669` | `0x100a956f3` | **`mist`** |
| 8 | `0x100aa5f4c` | `00 00 00 00 00 00 00 00 a4 f7 fe ff` | `-67676` | `0x100a956f8` | **`sand`** |
| 9 | `0x100aa5f58` | `00 00 00 00 00 00 00 00 9d f7 fe ff` | `-67683` | `0x100a956fd` | **`wood`** |
| 10 | `0x100aa5f64` | `00 00 00 00 00 00 00 00 96 f7 fe ff` | `-67690` | `0x100a95702` | **`silk`** |
| 11 | `0x100aa5f70` | `00 00 00 00 00 00 00 00 8f f7 fe ff` | `-67697` | `0x100a95707` | **`image`** |

**语义读法**（推断，依据是名字与同族类型）：前 11 个（`solid`…`silk`）是纯色/纸纹理底色，最后一个 `image` 对应自定义照片——与 `ReaderBackgroundDesign.#3 imageID: Optional<String>` 及 `#2 photoStrength: Double`（补证 24 §5.3）配套；`__TEXT,__const` 里另有 `"Warm Brown Paper"`（`0x1009ba404`）、`"Day background: %@"`（`0x1009ba424`）等显示串，疑为这些 case 的展示名（未证实 4）。

### 1.5 静态 metadata / VWT（自洽校验）

```
md 0x100b278b0: 01 02 00 00 00 00 00 00 | c4 93 9d 00 00 00 10 00 | ...
md[-8] = 0x20000000b27830  → rebase 目标 VWT 0x100b27830
```

- `md[0] = 0x00000201` ⇒ **Enum metadata kind**（与 §1.2 的 `Kind=18` 相符）。
- VWT `0x100b27830+0x40` = `01 00 00 00 00 00 00 00` → **size = 1**；
  `+0x48` = `01 …` → **stride = 1**；
  `+0x50` = `00 00 20 00` → **flags = 0x00200000（HasEnumWitnesses）**；
  `+0x54` = `f4 00 00 00` → **extraInhabitantCount = 244**。
- **算术自洽**：1 字节盘面 ⇒ 256 个值；`256 − 244 = 12` = 有效 case 数 = §1.4 的 12 条。**且 size=1 无载荷 ⇒ 与「12 个无关联值 case」完全一致**。

## 2. 闭合 补证 24 未证实 6：`TextAnnotation.CodingKeys` 存在 / `ReaderSettings` 无 `CodingKeys`

### 2.1 方法与全量底数

- 扫 `__TEXT,__swift5_types`（`0x100ac5118`，1110 条）全部类型描述符，取 `Name` == `'CodingKeys'` 的：**30 个**，全是 `flags=0x52`（Enum，非泛型），名字串指针只有 **8 个不同值**（§2.4）。
- 再用每个 `CodingKeys` 的 FieldDescriptor 取 case 名列表，与 `TextAnnotation`（11 字段）/ `ReaderSettings`（21 字段）的字段名列表做**集合/序列比对**。
- 另外把全部 227 个枚举描述符（`Kind=18`）的 case 名列表与 `ReaderSettings` 的 21 个字段名求交集，防止「被改名或嵌套在别处的 CodingKeys」。

### 2.2 `TextAnnotation.CodingKeys`：存在，11 个键名 = 11 个属性名（逐项同序）

**描述符 `0x1009d8fe4` 字节原文（28 字节）**

```
0x1009d8fe4: 52 00 00 00 | f4 ff ff ff | 44 86 fa ff | 94 a0 7f ff | 64 c6 0c 00 | 00 00 00 00 | 0b 00 00 00
next desc @0x1009d9000: 51 00 00 00 60 e2 ff ff   (Struct, parent 同模块)
```

| 偏移 | 字节 | 值 | 解释 |
|---|---|---|---|
| +0x00 | `52 00 00 00` | `0x52` | **Enum（18）、IsUnique、非泛型** |
| +0x04 | `f4 ff ff ff` | `-12` | `Parent` 相对指针 → `0x1009d8fdc`（见下方注） |
| +0x08 | `44 86 fa ff` | `-359100` | `Name` → **`0x100981630` = `"CodingKeys"`** |
| +0x10 | `64 c6 0c 00` | `+838244` | `Fields` → **FD `0x100aa5658`** |
| +0x14 | `00 00 00 00` | 0 | `NumFields = 0`（无关联值 `CodingKeys`，符合 `enum CodingKeys: String, CodingKey` 的标准形态） |
| +0x18 | `0b 00 00 00` | **11** | case 数 = 11 = `TextAnnotation` 字段数 |

**FD `0x100aa5658`：`Kind=2 / RecordSize=12 / NumFields=11`**，11 条 case 名（`r271_ck.py` 输出）：
`['id', 'bookId', 'startOffset', 'length', 'selectedText', 'type', 'color', 'note', 'chapterTitle', 'createdAt', 'updatedAt']`

**与 `TextAnnotation` 字段表（描述符 `0x1009d8e54`，FD `0x100aa5270`，11 字段）比对**：
`['id', 'bookId', 'startOffset', 'length', 'selectedText', 'type', 'color', 'note', 'chapterTitle', 'createdAt', 'updatedAt']` —— **11/11 完全相同且同序**（`r271_ck.py` 打出 `<<== EXACT MATCH TextAnnotation`）。
`__swift5_types` 相邻性（同一段生成的旁证）：idx 146 = `TextAnnotation`（`0x1009d8e54`），idx 157 = 该 `CodingKeys`（`0x1009d8fe4`）。附近 idx 154/155/156 是另三个类型的 `CodingKeys`（名字交集 4/3/3，均非 11/11）。

**结论**：`TextAnnotation` 有一个**编译器合成的 `CodingKeys` 枚举**（Swift 只有在类型获得**派生 `Codable`/`Encodable`/`Decodable` 一致性**时才会合成它），且 **11 个键名逐项等于属性名**（camelCase，无 `book_id` 这类改名）。⇒ 在默认 `JSONEncoder/JSONDecoder` 的 `keyEncodingStrategy = .useDefaultKeys` 下，磁盘/传输键名就是这 11 个字符串（编码器用的策略本身待验证，见 §未证实 2）。

> 注（Parent 指针）：该 `CodingKeys` 的 `Parent` 相对指针为 `-12`，指向 `desc−8`（`0x1009d8fdc`），而 `0x1009d8fdc` 是紧邻前一个枚举 `0x1009d8fc0` 的 `+0x1c`，不是有效的父类型描述符；本二进制里 30 个 `CodingKeys` 有 21 个是这种 `-12` 形态，另外 9 个能正常解析出父类型（如 `Envelope` / `Header` / `Position` / `TXTEditJournal` / `Block` / `ReaderScrollIndexSnapshot` / `Response`）。**所以本轮不靠 Parent 归父**，而是靠「11/11 名字逐项相同 + types 段相邻」定父（父指针为何是 `-12` 未证实 5）。

### 2.3 `ReaderSettings`：无 `CodingKeys`（21 个字段不在任何 CodingKeys 里）

`ReaderSettings` 描述符 `0x1009d8e38`（`__swift5_types` idx 145，flags `0x51` = Struct），FD `0x100aa5304`，21 个字段：
`['fontSize', 'fontFamily', 'lineSpacing', 'paragraphSpacing', 'usesTXTSpacing', 'characterSpacing', 'firstLineIndentCharacters', 'pageSidePadding', 'keepScreenOn', 'showReadingStatusBar', 'showReadingProgress', 'nightMode', 'pageMode', 'backgroundHex', 'nightBackgroundHex', 'dayBackgroundDesign', 'nightBackgroundDesign', 'dayTextHex', 'nightTextHex', 'dayTextMatchesBackground', 'nightTextMatchesBackground']`

全量比对结果（`r271_ck.py` + §2.1 的枚举交集扫描）：

| 检查 | 结果 |
|---|---|
| 30 个 `CodingKeys` 里有没有 21 case 的 | **没有**（各 CodingKeys 的 case 数：1,2,2,3,3,3,4,4,4,5,5,5,5,5,6,7,7,8,8,9,9,10,11,11,12 …，最大 12） |
| 30 个 `CodingKeys` 与这 21 个名字的最大交集 | 0（逐条打出 `overlap` 均为 0，除通用名 `id/title` 类） |
| 227 个枚举（任意名字）与这 21 个名字的最大交集 | **4**，来自无关 UI 枚举 `ReaderSettingsSubpanel`（`0x1009dbd00`，`['fontFamily','lineSpacing','paragraphSpacing','pageMode']`，4/4） |
| 全库唯一持有这 21 个名字的类型 | 就是 `ReaderSettings` 自己（kind 17 Struct，`inter=21`） |

**结论**：`ReaderSettings` **没有**任何 `CodingKeys` 枚举（合成的或手写的、同名的或改名的）**都没有** ⇒ 它的 21 个字段**不在 `CodingKeys` 里**，不走「派生 Codable + CodingKeys」的键名映射。（它的持久化走什么路径 —— `UserDefaults` 字典 / 手写编解码 / 不入库 —— 本轮**未证实 1**。）

### 2.4 8 个 `CodingKeys` 字符串 vs 30 个描述符（字串共享）

原始字节全量搜 `CodingKeys`：**只有 8 处**，全部在 `__TEXT,__const`（`0x100979200..0x1009c8703`）：
`0x100979654 / 0x10097b6f0 / 0x10097d820 / 0x10097e8a0 / 0x100981630 / 0x1009845f0 / 0x10098b478 / 0x10099a498`
而 `CodingKeys` 描述符有 30 个，30 个 `Name` 指针恰好只取这 8 个值（`r271_ck.py` 输出 `distinct nameptrs=8`）⇒ **编译器对同名类型名串做了去重共享**；`TextAnnotation.CodingKeys`（`0x1009d8fe4`）用的是 `0x100981630`。
（对照：`CodingKey`（少一个 s）另有 36 处，其中 `0x100bcc31f / 0x100bcd91e / 0x100bce645 …` 落在 `__DATA`/`__objc` 区，属 Swift 标准库协议名引用，与本题无关。）

## 3. 更正

| # | 原表述（位置） | 本轮更正（附证据） |
|---|---|---|
| 1 | 补证 24 §未证实 5「`ReaderBackgroundStyle` 枚举 case 表本轮未展开」；补证 25 §下一步 1 | **已闭合**：12 case，见 §1.4。描述符 `0x1009d93c4`（不是 `0x1009d93a8`，后者是 Struct `ReaderBackgroundDesign`） |
| 2 | 旧脚本 `r271_enum.py` 初版的 KIND 表写成 `Class=1 / Struct=2 / Enum=3 / Optional=4`（早期 Swift 的记忆写法） | **错**。本二进制用 `ContextDescriptorKind::Type_First = 16`（`r262_MetadataValues.h:1995-2026`：Class=16, Struct=17, Enum=18）。⇒ 首字 `0x51`=Struct、`0x52`=Enum。已按此重判；`ReaderBackgroundDesign`/`TextAnnotation`/`ReaderSettings` 都是 `0x51`（Struct），`ReaderBackgroundStyle`/`CodingKeys` 都是 `0x52`（Enum） |
| 3 | `r255_layout.py` 对枚举打印的「offsets」（如 `ReaderBackgroundStyle` 的 `[178280, 1048576, 1818052, …]`） | **那不是字段偏移向量**：枚举的 `+0x18` 在本二进制里装的是 case 数（`ReaderBackgroundStyle`=12、`CodingKeys`=11、`TextEditAction`=2，均与各自 FD 的 `NumFields` 相等；227 个枚举里 167 个成立，例外多为 Clang 导入枚举或带关联值的枚举）。枚举元数据后面跟的是别的东西（`md+0x10` 起是若干函数指针 rebase，如 `0x10002b868`），**不要当偏移用**。补证 24 §5.3 引用 `ReaderBackgroundDesign` 的偏移 `[0,8,16,24]` 是 Struct，不受影响 |
| 4 | 补证 24 §5.3 记 `ReaderBackgroundStyle` 描述符 = `0x1009d93a8` 的 `#0 style` 字段类型 | 字段类型本身没错（`«ReaderBackgroundStyle»`），但**描述符地址**是 `0x1009d93c4`；`0x1009d93a8` 是 `ReaderBackgroundDesign` |

## 4. 未证实

1. **`ReaderSettings` 21 字段的持久化路径**：本轮只证「没有 `CodingKeys`」（§2.3），未证它到底怎么存（`UserDefaults` 字典 / 手写 `encode(to:)` / 不入盘）。下一步：找引用 `ReaderSettings` metadata 的构造函数与 `UserDefaults` 调用点（可扫 `adrp_index.txt` 里指向 `0x100b26478` 的 adrp+add）。
2. **`TextAnnotation` 的编码器键策略**：`CodingKeys` 键名 = 属性名，但若 `JSONEncoder.keyEncodingStrategy = .convertToSnakeCase`（或自定义），落盘键名会被再变换。本轮未查 encoder 配置，所以「JSON 键就是 `id/bookId/…`」只在默认策略下成立。
3. **枚举描述符 28 字节 vs ABI 头**：`r262_Metadata62.h:4959-4962` 的 `NumPayloadCasesAndPayloadSizeOffset` / `NumEmptyCases` 在本二进制的枚举描述符里**看不到**（28 字节即接下一个描述符）；27 个「+0x18 ≠ FD.NumFields」的枚举（含 Clang 导入）也没解释。未验证是 SDK/编译器版本差异还是我读的字段语义有误。
4. **`__TEXT,__const` 里的带尾点字串 `"ReaderBackgroundStyle."`（`0x1009ba400`）**：与 `"ReaderBackgroundStyles"`（`0x1009ba360`）、`"ReaderBackgroundColors"`（`0x1009ba378`）、`"ReaderTextColor."`（`0x1009ba3e8`）、`"ReaderTextColor.matchBackground"`（`0x1009ba3c8`）、`"Warm Brown Paper"`（`0x1009ba404`）、`"Day background: %@"`（`0x1009ba424`）相邻；疑为「样式展示名/主题 key」的拼接前缀，但未查 xref。
5. **`CodingKeys` 的 `Parent` 指针为 `-12`（指向 `desc−8`）的原因**：30 个里 21 个如此，9 个可正常解析父类型；未查是编译器对「派生嵌套类型」的编码特例还是 indirectable 位语义。
6. 补证 24 未证实 2/3/4（`0x07`/`0x09` 目标命名、11511 vs 11519 记录数差、语法位置）与补证 25 未证实 1–4（UUID/Date 外部 ABI、Int 来自 `_Bi64_WV`、`swift_initStructMetadata` 算法版本、前缀静态现象）**本轮均未推进**。

## 5. 脚本与复核命令

```sh
cd /tmp/txtr
python3 r255_layout.py name=ReaderBackgroundStyle        # 定位枚举描述符 + 12 条 case 名
python3 r271_enum.py 0x1009d93c4 md=0x100b278b0          # 枚举描述符/FD/12 条原始字节 + metadata/VWT
python3 r271_ck.py                                       # 30 个 CodingKeys 全表 + 与 TextAnnotation/ReaderSettings 比对
python3 r271_enum.py 0x1009d9348                         # 另一 CodingKeys（Book 的）示例
```

- `r271_enum.py`：给定类型描述符，打印 `flags→Kind/Parent/Name/Access/Fields/NumFields/+0x18`、FieldDescriptor 头、每条 FieldRecord 的 12 字节原文与名字串地址；`md=<addr>` 模式打印 metadata kind 与 VWT `size/stride/flags/extraInhabitants`。
- `r271_ck.py`：找 `ReaderSettings`/`TextAnnotation` 描述符，列出全部 `CodingKeys` 枚举的 case 名并与两者逐项比对（打印 `EXACT MATCH` 与交集数）。

## 6. 下一步建议

1. `ReaderSettings` 持久化路径（§未证实 1）：扫 `0x100b26478`（ReaderSettings 静态 metadata）的 adrp 引用 → 找到读写它的函数 → 看是 `UserDefaults` 还是 `JSONEncoder`。
2. `TextAnnotation` 是谁在编解码（§未证实 2）：从 `TextAnnotation.CodingKeys` 的 `Name` 串 `0x100981630` 或 CaseIterable/rawValue 表反查其 `init(from:)`/`encode(to:)` 调用点，确认 encoder 策略。
3. `ReaderBackgroundStyle` 的 `rawValue`（若是 `String`）：查 `0x100b278b0`（metadata）的引用点，定位 `rawValue` 表/`init(rawValue:)`，确认 case ↔ 字符串（是否为 `"solid"` 等，还是自定义 `"warmBrown"`）——本轮只读到 case **名**，未读 rawValue。

成稿字节数见收尾报告；闭合 2 条（补证 24 未证实 5、6），新增未证实 6 条。
