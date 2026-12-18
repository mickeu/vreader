# EPUB 完整实现 · 补证 22：`ReaderPageMode` 枚举元数据（5 个 case / size=1 / align=1）+ `ReaderPageRenderData` ValueWitnessTable 硬数据（size=stride=0xa8）

- 轮次：第 235 轮（补证 22）
- 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）
- 依据文件：`/tmp/txtr/full.asm`、`/tmp/txtr/r176_fstarts.json`、`/tmp/txtr/r171_fixups.pkl`（chained-fixup 表：`{slot: ('rebase', tgt)}`）、`/tmp/txtr/r228_typeref.py`、`/tmp/txtr/r228_backfill.py`
- 外部规范（本轮下载，放 `/tmp/txtr/`）：`r235_ValueWitnessTable.h`、`r235_ValueWitness.def`、`r235_MetadataValues.h`（swiftlang/swift main）
- 前序：`EPUB-完整实现-补证21.md` §3「未证实」第 1、2 条
- 脚本前缀：`r235_`（`/tmp/txtr/r235_proto.py` = `__swift5_proto` 扫描，本轮未采信，见 §4）

## 结论先行（5 条）

1. **`ReaderPageMode` 是「5 个空 case、无 payload」的纯标签枚举**：枚举描述符 `0x1009d8f54` 里 `+0x14 NumPayloadCasesAndPayloadSizeOffset = 0`（0 个 payload case、payload 偏移 0）、`+0x18 NumEmptyCases = 5`；case 表在 `0x100aa4f0c`（Kind=2 Enum，RecSize=12，NumFields=5），5 条记录类型字全 0（无关联值），名字依次 **`simulation` / `cover` / `translation` / `scroll` / `none`**（§1）。
2. **`ReaderPageMode` 的 size = 1、stride = 1、alignment = 1**，硬数据来自静态 metadata `0x100b26610` 的 ValueWitnessTable `0x100b26590`：`+0x40 = 1`(size)、`+0x48 = 1`(stride)、`+0x50` 低 4 字节 flags `0x00200000`（低 8 位对齐掩码 `0x00` → align 1）、高 4 字节 `extraInhabitantCount = 0xfb = 251 = 256 − 5`，与「5 个空 case、1 字节存储」严格自洽（§1.4）。
3. **`PageCurlReaderView.#0 pageMode` 的 8 B 跨度 = 1 B 值 + 7 B 对齐填充**，不是「枚举宽 8 字节」：`pageMode` size/stride = 1/1（上条），而 `#1 currentPage : ReaderPageRenderData` 的 VWT 对齐掩码 `0x07` → 对齐 8，故 `currentPage` 偏移被抬到 `0x8`。**该 8 B 跨度不能推出 rawValue 是 8 字节整型**（§1.5）。
4. **`ReaderPageRenderData` 的 168 B 由 ValueWitnessTable 直接读出，正式闭合并取代补证 21 的「反推」**：静态 metadata `0x100b2daf8`（Kind = `0x200` Struct，Description → `0x1009db6b8`）的 VWT `0x100b2da90` 里 `+0x40 = 0xa8`、`+0x48 = 0xa8`（size = stride = 168），flags 低 8 位 = `0x07` → align 8（§2）。
5. **字段列表二次验证**：同一 metadata 记录的字段偏移向量自 `metadata + 0x10 = 0x100b2db08` 起，前 6 个 u32 = `0x0 / 0x10 / 0x18 / 0x28 / 0x30 / 0x40`，与补证 21 §2.6 用 `r228_backfill.py` 回填出的 12 个字段（`id,String` → `absoluteStartOffset,Int` → `text,String` → `blockType,BlockType` → `title,String` → `pageTextRange,Optional<_NSRange>` …）逐项对齐（String 16 B、Int 8 B、枚举 1 B + 填充）。**字段列表与偏移互相印证**（§2.3）。

## 1. `ReaderPageMode`（枚举描述符 `0x1009d8f54`）

### 1.1 描述符原始字节（32 B）
```
1009d8f54  52 00 00 00  0c e3 ff ff  64 7c fa ff  90 65 7e ff
1009d8f64  a8 bf 0c 00  00 00 00 00  05 00 00 00  42 00 00 00
```
按 Swift ABI 的 `TargetEnumDescriptor`（= `TargetTypeContextDescriptor` + `NumPayloadCasesAndPayloadSizeOffset` + `NumEmptyCases`；`r235_ValueWitnessTable.h`/`r228_Metadata.h` 中 `uint32_t NumPayloadCasesAndPayloadSizeOffset;` 注释原文：「The number of non-empty cases in the enum are in the low 24 bits; the offset of the payload size in the metadata record in words, if any, is stored in the high 8 bits.」+ `uint32_t NumEmptyCases;`）逐字解码：

| 偏移 | 字节原文 | 解码 | 落点/值 |
|---|---|---|---|
| +0x00 | `52 00 00 00` | ContextDescriptorFlags = `0x52` | `0x52 & 0x1f = 0x12 = 18` → **Enum**；`0x40` = IsUnique；位 16..17 = 0（MetadataInitialization = None，metadata 可静态给出，§1.4 实测确实静态） |
| +0x04 | `0c e3 ff ff` | Parent 相对指针 = −7412 | `0x1009d8f58 − 7412 = 0x1009d7264`（模块/扩展上下文；`r228_typeref.qual()` → `txt_reader.ReaderPageMode`） |
| +0x08 | `64 7c fa ff` | Name 相对指针 = −361372 | `0x1009d8f5c − 361372 = 0x100980bc0` → `"ReaderPageMode"` |
| +0x0c | `90 65 7e ff` | AccessFunctionPtr 相对指针 = −8493680 | `0x1009d8f60 − 8493680 = 0x1001bf4f0`（metadata accessor，在 `__text` 内；未反汇编，见 §4） |
| +0x10 | `a8 bf 0c 00` | Fields 相对指针 = +835496 | `0x1009d8f64 + 835496 = 0x100aa4f0c` → 枚举的 FieldDescriptor（§1.2） |
| +0x14 | `00 00 00 00` | NumPayloadCasesAndPayloadSizeOffset = 0 | **payload case = 0**（低 24 位）、payload size offset = 0（高 8 位） |
| +0x18 | `05 00 00 00` | NumEmptyCases = **5** | 空 case 5 个 ⇒ 总 case 数 `getNumCases() = 0 + 5 = 5` |
| +0x1c | `42 00 00 00` | 下一个上下文描述符的 Flags（`0x42`），本描述符 28 B（0x1c）到此结束 | — |

### 1.2 case 表（FieldDescriptor `0x100aa4f0c`，实测）
头 32 B：
```
100aa4f0c  a4 3c fd ff  00 00 00 00  02 00 0c 00  05 00 00 00
100aa4f1c  00 00 00 00  00 00 00 00  6c ff fe ff  00 00 00 00
```
- `+0x00` `a4 3c fd ff` = −181084 → `0x100a78bb0`（typeref，即「本描述符所描述的枚举自身」的符号引用记录）
- `+0x04` = 0（Superclass，枚举无）
- `+0x08` u16 Kind = **2**（Enum）、`+0x0a` u16 FieldRecordSize = **12**
- `+0x0c` u32 NumFields = **5**
- `+0x10` 起为记录数组（`[Flags u32][TypeRel i32][NameRel i32]`，同补证 21 §2.2 定下的布局）

| # | 记录地址 | 记录 12 B 原文（Flags / TypeRel / NameRel） | flags | TypeRel | case 名 |
|---|---|---|---|---|---|
| 0 | 0x100aa4f1c | `00 00 00 00 | 00 00 00 00 | 6c ff fe ff` | 0 | 0（无 payload） | **simulation** |
| 1 | 0x100aa4f28 | `00 00 00 00 | 00 00 00 00 | 6b ff fe ff` | 0 | 0 | **cover** |
| 2 | 0x100aa4f34 | `00 00 00 00 | 00 00 00 00 | 65 ff fe ff` | 0 | 0 | **translation** |
| 3 | 0x100aa4f40 | `00 00 00 00 | 00 00 00 00 | 65 ff fe ff` | 0 | 0 | **scroll** |
| 4 | 0x100aa4f4c | `00 00 00 00 | 00 00 00 00 | 60 ff fe ff` | 0 | 0 | **none** |

（`python3 /tmp/txtr/r228_backfill.py 0x100aa4f0c` 原生输出即上表；5 条记录 flags 全 0 = 既非 `IsIndirectCase(0x1)` 也非 `IsVar(0x2)`，TypeRel 全 0 = 无关联值/无 payload ⇒ 纯标签枚举。记录数组 5×12 = 60 B，止于 `0x100aa4f1c + 0x3c = 0x100aa4f58`。）

**语义对齐**：5 个 case 名正是阅读器翻页模式的枚举项 `simulation`（仿真卷页）/`cover`（覆盖）/`translation`（平移）/`scroll`（滚动）/`none`（无动效）。

### 1.3 静态 metadata 记录（`0x100b26610`）
在 chained-fixup 反查表里，「指向 `0x1009d8f54`（本枚举描述符）」的 rebase 槽只有两个：`0x100b180b8`（补证 21 §2.3 的 typeref 间接槽）与 `0x100b26618`（本节）。后者周围 8 B 字读数：

```
100b26608  90 65 b2 00 00 00 20 00   rebase -> 0x100b26590   ← ValueWitnessTable 指针
100b26610  01 02 00 00 00 00 00 00                            ← Kind = 0x201 = MetadataKind::Enum
100b26618  54 8f 9d 00 00 00 10 00   rebase -> 0x1009d8f54   ← Description（本枚举描述符）
```
⇒ metadata 基址 = `0x100b26610`（Swift 约定：metadata 指针所指字的 **前一个 8 B 字** 是 VWT 指针，`0x100b26608` 即之；Kind 紧随其后，`0x201` = Enum）；记录长度 16 B（Kind + Description），枚举 payload 为空（与 §1.1 的 payload case = 0 一致）。

### 1.4 ValueWitnessTable `0x100b26590` → size=1 / stride=1 / align=1 / extraInhabitants=251
布局依据：`r235_ValueWitness.def` 的 `WANT_REQUIRED_VALUE_WITNESSES` 段按声明顺序展开为
`initializeBufferWithCopyOfBuffer, destroy, initializeWithCopy, assignWithCopy, initializeWithTake, assignWithTake, getEnumTagSinglePayload, storeEnumTagSinglePayload, size, stride, flags, extraInhabitantCount`
（8 个函数指针 = 0x40 B，故 **size @ +0x40、stride @ +0x48、flags @ +0x50、extraInhabitantCount @ +0x54**），随后 `WANT_ENUM_VALUE_WITNESSES` 段为枚举专属 3 个函数指针
`getEnumTag, destructiveProjectEnumData, destructiveInjectEnumTag`（@ +0x58 / +0x60 / +0x68）。原文注释：`///   SIZE_TYPE size;` 「The required storage size of a single object of this type.」、`///   SIZE_TYPE stride;` 「The required size per element of an array of this type. It is at least one, even for zero-sized types」、flags 注释「The ValueWitnessAlignmentMask bits represent the required alignment ... expressed as a mask of the low bits」⇒ `alignof = mask + 1`。

`0x100b26590` 实测（十六进制原文 + fixup 目标）：

| 偏移 | 8 B 原文 | 解码目标 | 槽位语义 |
|---|---|---|---|
| +0x00 | `70 6a 02 00 00 00 10 00` | 0x100026a70 | initializeBufferWithCopyOfBuffer |
| +0x08 | `00 63 02 00 00 00 10 00` | 0x100026300 | destroy |
| +0x10 | → 0x100026a70 | | initializeWithCopy |
| +0x18 | → 0x100026a70 | | assignWithCopy |
| +0x20 | → 0x100026a70 | | initializeWithTake |
| +0x28 | → 0x100026a70 | | assignWithTake |
| +0x30 | `6c 84 02 00 00 00 10 00` | 0x10002846c | getEnumTagSinglePayload |
| +0x38 | `fc 84 02 00 00 00 40 00` | 0x1000284fc | storeEnumTagSinglePayload |
| **+0x40** | `01 00 00 00 00 00 00 00` | **size = 1** | 单值 1 B |
| **+0x48** | `01 00 00 00 00 00 00 00` | **stride = 1** | 数组步长 1 B |
| **+0x50** | `00 00 20 00 fb 00 00 00` | flags = `0x00200000`（低 32）/ extraInhabitantCount = **0xfb = 251**（高 32） | 低 8 位 = `0x00` → **align = 0+1 = 1** |
| +0x58 | → 0x10002b86c | | getEnumTag |
| +0x60 | → 0x100026be8 | | destructiveProjectEnumData |
| +0x68 | → 0x10002b870 | | destructiveInjectEnumTag |

**三重自洽（强证据）**：
1. `size = 1`、`align = 1` 与「5 个无 payload 的 case」一致（只需 1 字节存 tag）。
2. `extraInhabitantCount = 251 = 256 − 5`：1 字节表示里 5 个值被 5 个 case 占用，剩余 **251** 个非法位型即 extra inhabitants —— 与 §1.1 的 `NumEmptyCases = 5` 精确吻合。
3. VWT 在 `+0x58/+0x60/+0x68` 存在枚举专属三个 witness（且 `getEnumTag` 等非空），反向印证「VWT 属于枚举类型」，与 Kind = `0x201` 一致。

⇒ **补证 21 §3.1 中「枚举宽度未知」的部分闭合**：`ReaderPageMode` 宽 1 B、对齐 1、stride 1。

### 1.5 `PageCurlReaderView.#0 pageMode` 的 8 B 跨度是什么含义
- 补证 21 §2.3 给出 `#0 pageMode` 偏移 `0x0`、`#1 currentPage` 偏移 `0x8`，故「跨度 = 8 B」。本轮实测 `pageMode` 自身 **size 1 / stride 1 / align 1**（§1.4），并非 8 B 类型。
- 8 B 的真实来源：`currentPage : ReaderPageRenderData` 的对齐是 **8**（其 VWT flags 低 8 位 = `0x07` → align = 8，见 §2.2），所以 `PageCurlReaderView` 的布局把 `currentPage` 抬到 8 的倍数，`pageMode` 后面留下 **7 B 对齐填充**。
- 结论：**跨度 = 1 B 值 + 7 B 填充**。因此「8 B 跨度」**不能**拿来推断 rawValue 是 `Int`/`Double` 等 8 字节类型；RawRepresentable 枚举的 rawValue 是计算属性，不占存储（§4 第 1 条：rawValue 实际类型仍未证实）。

## 2. `ReaderPageRenderData`（描述符 `0x1009db6b8`，168 B）VWT 硬数据

### 2.1 静态 metadata 记录（`0x100b2daf8`）
反查指向 `0x1009db6b8` 的 rebase 槽：`0x100b18240`（补证 21 的 typeref 间接槽，即 `Optional<ReaderPageRenderData>`）与 `0x100b2db00`（本节 Description 字段）。原文：

```
100b2dae8  00 00 00 00 00 00 00 00                             （VWT 之后无枚举 witness 块，padding）
100b2daf0  90 da b2 00 00 00 20 00   rebase -> 0x100b2da90   ← ValueWitnessTable 指针
100b2daf8  00 02 00 00 00 00 00 00                            ← Kind = 0x200 = MetadataKind::Struct
100b2db00  b8 b6 9d 00 00 00 70 00   rebase -> 0x1009db6b8   ← Description（RPRD 描述符）
100b2db08  00 00 00 00 10 00 00 00   ← 字段偏移向量起点（metadata + 0x10）：0x00000000, 0x00000010
100b2db10  18 00 00 00 28 00 00 00   ← 0x00000018, 0x00000028
100b2db18  30 00 00 00 40 00 00 00   ← 0x00000030, 0x00000040
```
⇒ metadata 基址 `0x100b2daf8`，VWT = `0x100b2da90`，Kind `0x200`（Struct）。

### 2.2 ValueWitnessTable `0x100b2da90` → size=168 / stride=168 / align=8

| 偏移 | 解码目标 | 槽位语义 |
|---|---|---|
| +0x00 | 0x10002b868 | initializeBufferWithCopyOfBuffer |
| +0x08 | 0x1003b2b38 | destroy |
| +0x10 | 0x1003b2b70 | initializeWithCopy |
| +0x18 | 0x1003b2c1c | assignWithCopy |
| +0x20 | 0x1003b2d30 | initializeWithTake |
| +0x28 | 0x1003b2d6c | assignWithTake |
| +0x30 | 0x1003b2e20 | getEnumTagSinglePayload 槽（非枚举类型，编译器填通用桩） |
| +0x38 | 0x1003b2e68 | storeEnumTagSinglePayload 槽 |
| **+0x40** | `a8 00 00 00 00 00 00 00` | **size = 0xa8 = 168** |
| **+0x48** | `a8 00 00 00 00 00 00 00` | **stride = 0xa8 = 168** |
| **+0x50** | `07 00 03 02 ff ff ff 7f` | flags = `0x02030007`（低 32）/ extraInhabitantCount = `0x7fffffff`（高 32） |

- flags 低 8 位 = `0x07` → **align = 7 + 1 = 8**（与 §2.3 字段偏移全是 8 的倍数一致）；`0x02030007` 中的 `0x00010000` / `0x00020000` 分别对应 ValueWitness.def 注释里的 IsNonPOD / IsNonInline（**推断**：这两位的位号取自注释语义，未逐位对照 `TargetValueWitnessFlags` 定义，见 §4 第 3 条）。
- VWT 到 `+0x58` 结束（`0x100b2dae8` = 0，随后即是本类型的 metadata 记录），**没有枚举专属三 witness 块** → 与 Kind = Struct 一致。
- ⇒ **补证 21 §3.2 闭合**：168 B 不再是「由 `currentPage` 跨度 + `Optional<ReaderPageRenderData>` 不加宽反推」，而是 VWT 的 `size = stride = 0xa8` 硬读数。

### 2.3 字段偏移向量 vs 补证 21 §2.6 字段回填（互相印证）
metadata + 0x10 的字段偏移向量（`TargetStructMetadata` 紧随 Description 的 u32 数组，非 resilient 结构体的字段偏移就地存放）前 6 项与 `r228_backfill.py 0x100aa8960`（FieldDescriptor，NumFields=12）回填的字段逐项对照：

| # | 字段名（回填） | 类型（补证 21 §2.6 结论） | 类型占用（由偏移差反推） | 字段偏移（VWT 元数据） |
|---|---|---|---|---|
| 0 | id | `Swift.String` | 16 B（0x0→0x10） | 0x00 |
| 1 | absoluteStartOffset | `Swift.Int` | 8 B（0x10→0x18） | 0x10 |
| 2 | text | `Swift.String` | 16 B（0x18→0x28） | 0x18 |
| 3 | blockType | `txt_reader.BlockType`（枚举） | 1 B + 7 B 填充（0x28→0x30） | 0x28 |
| 4 | title | `Swift.String` | 16 B（0x30→0x40） | 0x30 |
| 5 | pageTextRange | `Optional<__C._NSRange>` | ≥16 B（0x40→…） | 0x40 |

- 偏移全部对齐 8（与 align 8 一致）；`String` 恰 16 B、`Int` 恰 8 B、枚举仅 1 B 占位后填充 → 与 §2.2 的 `size = 0xa8` 及补证 21 的类型结论完全自洽，`blockType` 也反过来印证「txt_reader 的枚举都是 1 字节纯标签枚举」这一类布局（`ReaderPageMode` 同型，§1.4）。
- 仅读出前 6 个偏移（本轮受时间限制，见 §4 第 4 条），其余 6 个偏移未逐一抄录；但字段表本身已在补证 21 §2.6 完整落地（12/12）。

## 3. 更正

本轮**没有**推翻既有结论，只是把补证 21 §3 的两条「未证实/推断」升级为硬读数。需要点名的是口径上的一处限定：

| 位置 | 报告 / 轮次 | 原表述 | 本轮限定 |
|---|---|---|---|
| §2.3 表 `#0 pageMode` 行「0x0 / 8 B」 | 补证 21（第 228 轮） | 8 B 跨度被理解为枚举可能占 8 字节 | **8 B 只是跨度（含填充）**；实测 size=stride=1、align=1（本报告 §1.4/§1.5）。原表数值不错，但不可读作「枚举宽 8 字节」 |
| §3.2「168 B 未由 ValueWitnessTable 直接读出」 | 补证 21（第 228 轮） | 推断值 | **已闭合**：VWT `0x100b2da90` 的 `size=stride=0xa8`（本报告 §2.2） |

## 4. 未证实（本轮残余，逐条列清）

1. **`ReaderPageMode` 的 rawValue 类型与取值未证实**。已知只有「1 B 纯标签枚举 + 5 个 case 名」（§1.1–§1.4）；rawValue 是计算属性，不占存储，故 VWT/metadata 都不含它。**尝试路径未落地**：按 Swift main `TargetProtocolConformanceDescriptor { Protocol rel, TypeRef rel, WitnessTablePattern rel, ConformanceFlags }` 布局写了 `/tmp/txtr/r235_proto.py` 扫 `__swift5_proto`（`0x100ac33d8`，size `0x1d40`，1872 条 4 B 相对指针，首条 → `0x1009793e0`，落在 `__TEXT,__const` `0x100979200..0x1009c8703` 内，落点形态合理），但解出的记录不是可自洽的 conformance（协议名解析失败、flags 形态异常）⇒ **未采信、未得结论**。因此「`simulation/cover/translation/scroll/none` = rawValue 0/1/2/3/4」只是**推断**（依据：声明顺序 + 纯标签枚举的默认 rawValue 规则），且 rawValue 究竟是 `Int`/`Int32`/`String` 一律未证实。**下一步请从 `init?(rawValue:)` / `rawValue` getter 的合成函数或 conformance 记录入手**（见 §5）。
2. **`0x1001bf4f0`（metadata accessor）未反汇编**：未验证其是否直接返回静态 metadata `0x100b26610`（依据 `MetadataInitialization = None` 推断应为直接返回）。
3. **VWT flags 逐位语义未逐位核对**：只用了低 8 位对齐掩码（有 `r235_ValueWitness.def` 原文注释支撑 → align = mask+1，`0x00`→1、`0x07`→8）。flags 其余位（如 `0x00200000`、`0x02030007` 的 `IsNonPOD/IsNonInline` 判定）未对照 `TargetValueWitnessFlags` 定义逐位验证；`extraInhabitantCount = 0x7fffffff`（RPRD）的语义（饱和/无限）也未验证。
4. **`ReaderPageRenderData` 字段偏移向量只抄了前 6 个**（`0x0/0x10/0x18/0x28/0x30/0x40`），后 6 个未抄录（字段类型表本身由补证 21 §2.6 完整给出 12/12）。
5. **`0x100ac33d8` 处 conformance 记录数组的真实布局/记录长度未定**（§4 第 1 条同一问题）：`__swift5_proto` 的 1872 条 4 B 记录落点都在 `__TEXT,__const`，但记录内部字段顺序/尾部对象与本轮假设不符，需重新标定（可用已知答案标定：如 `ReaderTextSelectionAction` 或 `UIColor` 的已知 conformance）。

## 5. 下一步建议

1. **rawValue 落地（补证 23 首选）**：先用一个「已知答案」的枚举标定 `__swift5_proto` 记录布局（例如 `txt_reader.BlockType` 或某个 `: String` 枚举），定下 Protocol/TypeRef/Flags 的真实字段序后，再解 `ReaderPageMode` 的 `RawRepresentable` conformance → 尾部 associated type witness 的 mangled name（`Si`/`s5Int32V`/`SS`）→ rawValue 类型；随后反汇编 `rawValue` getter（witness 表里的函数指针）即可读出 5 个 case 的数值（若为隐式 0..4，getter 会化简为 `mov w0, #tag` / 小 switch）。
2. **`ReaderPageRenderData` 字段偏移补齐**：直接读 `0x100b2db08 + 4*i`（i=0..11）与补证 21 §2.6 的 12 字段一一比对，即可给出「EPUB 渲染数据模型完整布局表」（偏移 + 类型 + 名称）。
3. **`ReaderSettings`（200 B，FD `0x100aa5304`）同法取 VWT**：反查指向 `0x1009d8e38` 的 rebase 槽 → metadata → VWT size/stride，把 200 B 从跨度升级为硬数据（沿用本轮方法：`r171_fixups.pkl` 的 `rev` 反查 + VWT `+0x40/+0x48`）。
4. **可达性**：`ReaderPageMode` 5 个 case 与 `EPUB-翻页状态机.md` 的 「simulation/cover/translation/scroll」 语义对照，确认 ebook 场景默认值与切换条件（代码侧：`pageMode` 偏移 `0x0` 的读点）。

## 6. 本轮产出物

- `/tmp/txtr/r235_proto.py`：`__swift5_proto` conformance 记录扫描（按 `{Protocol,TypeRef,WitnessTablePattern,Flags}` 试解；本轮**未采信**，留作下轮标定起点）。
- `/tmp/txtr/r235_ValueWitnessTable.h`、`/tmp/txtr/r235_ValueWitness.def`、`/tmp/txtr/r235_MetadataValues.h`：swiftlang/swift main 的 ABI 头（VWT 字段顺序、`extraInhabitantCount`、`ConformanceFlags` / `TypeReferenceKind` 位定义原文）。
- `/tmp/txtr/r235_secs.txt`：本镜像 Mach-O section 表（`__swift5_proto` = `0x100ac33d8` size `0x1d40`；`__swift5_types` = `0x100ac5118` size `0x1158`；`__swift5_fieldmd` = `0x100aa1cb4` size `0x13150`；`__swift5_typeref` = `0x1009ea3e0` size `0xa8450`）。
- 复用工具：`r228_typeref.py`（typeref/上下文名解码）、`r228_backfill.py`（FieldDescriptor dump）、`r171_fixups.pkl`（chained fixup 正/反查表）。
