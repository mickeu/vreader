# EPUB 完整实现 · 补证 21：`__swift5_typeref` 符号化记录解码 + `PageCurlReaderView` 闭包字段类型回填

- 轮次：第 228 轮（补证 21）
- 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）
- 依据文件：`/tmp/txtr/full.asm`（addr<TAB>mnemonic<TAB>operands，**漏所有 ret 行**）、`/tmp/txtr/r176_fstarts.json`（LC_FUNCTION_STARTS，30460 条，唯一可信函数边界）、`/tmp/txtr/cstring_addr.txt`、`/tmp/txtr/fieldmd.txt`、`/tmp/txtr/stubmap.json`
- 前序：`EPUB-完整实现-补证20.md` §3（未证实项）/§4（下一步建议）第 1 条
- 脚本前缀：`r228_`（全部放 `/tmp/txtr/`）

> 本文件在开工 10 分钟内已落盘草稿，随后按节增量补写（每解出一个地址即追加）。

## 结论先行（5 条）

1. **`__swift5_typeref` 的「符号化记录」不是新编码，而是 Swift mangled name 里内嵌的「符号引用」**：kind 字节 `0x01` = `Context + Direct`（直接指向名义类型描述符）、`0x02` = `Context + Indirect`（指向一格数据槽，槽里放描述符指针）、`0xFF` = 对齐填充、`0x09` = 访问器函数引用。rel32 的**基准是那 4 字节自身的地址**（`Demangler.cpp:1003-1060` + `:1114-1122` 原文与本节 §1）。用该规则顺序解析整个 section（0x1009ea3e0..0x100a92830）得 11511 条记录，**指针精确落在 section 末尾**（强校验）。
2. **`0x02` 型语义定案**：`0x100a8af12`（`02 2d d3 08 00` + 后缀 `Sg`）→ 槽 `0x100b58240`（chained-fixup rebase → `0x1009db6b8`）= `txt_reader.ReaderPageRenderData` 描述符 ⇒ 该记录 = **`Optional<txt_reader.ReaderPageRenderData>`**。（`0x01` 与 `0x02` 殊途同归到同一描述符，可互相对照。）
3. **`PageCurlReaderView` 的 `FieldRecord` 真实布局是 `[Flags (+0)][MangledTypeName (+4)][FieldName (+8)]`，记录数组自 `FieldDescriptor + 0x10` 起**。补证 20 §2.7/§2.8 用的 `[Name][Flags][Type] @ +0x18` 口径整体错位 4 字节，导致「末条排列相反」（§3.2）与 5 条「类型串与跨度冲突」（§2.8）两个假问题。**两条边界铁证**：26×12 的记录数组终点 `0x100aaa5bc` 恰是下一个 FieldDescriptor（`txt_reader.txt_readerApp`）的起点；枚举 `ReaderTextSelectionAction` 的 6 条记录同样在 `+0x10` 处对齐。
4. **26 个字段类型全部回填，26/26 跨度自洽**（§2.3 表）：`pageMode: ReaderPageMode`、`currentPage: ReaderPageRenderData`、`previousPage/nextPage: Optional<ReaderPageRenderData>`、`settings: ReaderSettings`、`textColor/backgroundColor: UIColor`、`annotations: Array<TextAnnotation>`、`onSelectionAction: (ReaderTextSelectionAction, ReaderTextSelection)->()`、**`onSelectionStateChange (+0x2f0): (Bool)->()`**、`suppressUpdateAnimation: Bool`、`automaticTurnRequest: Int`、`visualPullOffset: CGFloat`、`bookmarkGestureEnabled: Bool`、`onPreviousPage/onNextPage: ()->()`、`onPullDownOffset: (CGFloat)->()`、`onPullDownBookmark: ()->()`、**`onToggleControls (+0x360): ()->()`**、`isAtEnd/isPageReady/isSceneActive: Bool`、`onForegroundRecoveryFailure: ()->()`、`onManualInteraction: ()->()`、`onMissingAdjacentPage: (Int)->()`、`onCommitPreparedPage: Optional<(ReaderPageRenderData, Int)->()>`。
5. **Flag 字 0/2 定案**：`FieldRecordFlags`，`0x2 = IsVar`；#0–#18 是 `let`，#19–#25（isAtEnd…onCommitPreparedPage）是 `var`。补证 20 §3.1/§3.3 就此闭合，残余项见 §3。

## 0. 本轮任务范围

补证 20 §4 第 1 条（单一主攻，两件事）：

1. 解码 `__swift5_typeref` 符号化记录（形状 `[kind 0x01/0x02][4B 相对指针][后缀串]`）：先用 3 个已知答案标定（`0x1009ead3a → ySbc` = `(Bool)->()`；`0x1009ea59c → Si`；`0x100a8af12 → #1 currentPage` 168 B 结构体），把 `0x02` 型语义定下来。
2. 用定下的编码回填 `PageCurlReaderView` FieldRecord 的闭包字段类型（`#0/#6/#7/#11/#15/#24/#25` 与 `+0x2f0 onSelectionStateChange` / `+0x360 onToggleControls`），逐条给地址 + 字节 + 解释。

（完工状态：两件事均已闭合，残余见 §3。中间过程的错误口径已在 §2.2 明确标注并更正。）

## 1. 编码定案：`__swift5_typeref` 记录 =「可内嵌符号引用的 mangled name 字节流」

### 1.1 规范来源（外部权威，非推测）
从 swift 主仓取到的 demangler 源码（本轮下载到本机：`/tmp/txtr/r228_demangler.cpp` = `lib/Demangling/Demangler.cpp`，`/tmp/txtr/r228_demangler.h` = `include/swift/Demangling/Demangler.h`）：

- `Demangler.cpp:1003 demangleSymbolicReference(unsigned char rawKind)`：紧接 kind 字节后的 **4 字节小端 int32 是「相对偏移」**，`const void *at = Text.data() + Pos;`（`Pos` 就是这 4 字节的地址），并调用 `SymbolicReferenceResolver(kind, direct, value, at)` 解析。
- `Demangler.cpp:1016-1040` 的 `switch (rawKind)`：

| kind 字节 | 语义（源码原文） |
|---|---|
| `0x01` | `SymbolicReferenceKind::Context` + `Directness::Direct` |
| `0x02` | `SymbolicReferenceKind::Context` + `Directness::Indirect` |
| `0x07` / `0x08` | `AssocConformanceAccessFn` Direct / Indirect |
| `0x09` | `AccessorFunctionReference` + `Direct` |
| `0x0a` / `0x0b` | `Unique` / `NonUniqueExtendedExistentialTypeShape` + Direct |
| `0x0c` | `ObjectiveCProtocol` + Direct |
| `0x03`–`0x08` | 注释写明 `reserved but unused`（conformance 一族） |

- `Demangler.cpp:1114-1122`：
```
  switch (unsigned char c = nextChar()) {
    case 0xFF:
      // A 0xFF byte is used as alignment padding for symbolic references
      // when the platform toolchain has alignment restrictions for the
      // relocations that form the reference value. It can be skipped.
      goto recur;
    case 1: case 2: case 3: case 4: case 5: case 6: case 7: case 8:
    case 9: case 0xA: case 0xB: case 0xC:
      return demangleSymbolicReference((unsigned char)c);
```
⇒ **`0xFF` 是填充字节（跳过），其后的 `0x07`/`0x09` 才是真正的 kind**。这解掉了「`ff 07 xx xx xx xx`」这种 6 字节记录的疑问。

### 1.2 由规范推出的解码规则（本轮实装于 `/tmp/txtr/r228_typeref.py`）
一条 typeref 记录 = 一段 **以 `0x00` 结尾的 mangled name 字节流**，流中可内嵌符号引用：

| 遇到 | 消费 | 语义 |
|---|---|---|
| `0x00` | 1 B | 记录结束 |
| `0xFF` | 1 B | 对齐填充，跳过 |
| `0x01` + rel32 | 5 B | **Direct Context**：`desc = (rel32字段地址) + rel32`，即 Swift 名义类型描述符（context descriptor） |
| `0x02` + rel32 | 5 B | **Indirect Context**：`slot = (rel32字段地址) + rel32`；`slot` 处存放指向描述符的指针（本二进制为 chained fixup rebase），`desc = *slot` |
| 其它 `0x03..0x0c` | 5 B | 一致性/访问函数/不透明类型/ObjC 协议引用（本轮字段用不到） |
| 其它字节 | 1 B | mangled name 字符（ASCII） |

**关键：rel32 的基准是「那 4 字节自身的地址」**（不是记录首地址、也不是 kind 字节地址）——这与 `at = Text.data() + Pos`（`Pos` 指向 rel32 首字节）完全一致。

### 1.3 全节流自校验（强证据）
用上述规则对 `__TEXT,__swift5_typeref`（0x1009ea3e0，size 0xa8450 → 止于 0x100a92830）做顺序解析：

- 共解析出 **11511 条记录**；
- 解析指针 **精确落在 section 末尾 0x100a92830**（一条不差、无残余字节）⇒ 规则正确；
- 记录首字节分布（`r228_typeref.py` 实算）：`0x00`（连续 NUL 造成的空记录）4303、`0x02` 4220、`0x01` 1219、`0xFF` 814、`'S'`636、`'$'`166、`'y'`93、`'x'`15。
- `0xFF` 类记录 814 条：长度分布以 6 为主（796 条），形如 `ff <07|09> <rel32> 00`；按「`0xFF`=填充 + `0x07`/`0x09` 为 kind + rel32 基准=rel32 自身地址」解，**800/800 命中 `__text`（0x100004000..0x100971bf4）** ⇒ 印证 `0x07/0x09` 都是「指向函数的访问器引用」（第二轮字节 0x07: 716 条、0x09: 98 条）。
- `0x01` 类 1219 条：目标落在 Swift 上下文描述符区，按 `flags & 0x1f` 统计出 **Struct(17) 520 条、Class(16) 450 条、Enum(18) 223 条**（其余为协议/扩展/匿名上下文）⇒ 「`0x01` = 直接指向名义类型描述符」被大批量样本印证。

### 1.4 三个已知答案标定（补证 20 §4 第 1 条要求的标定）

| 标定样本 | 字节原文 | 解码结果 | 与已知答案 |
|---|---|---|---|
| `0x1009ead3a` | `79 53 62 63 00` = ASCII `ySbc\0` | 纯 ASCII 记录，无符号引用 → `ySbc` | ✅ 与 `(Bool) -> ()` 一致（字段 #8 onSelectionAction） |
| `0x1009ea59c` | `53 69 00` = ASCII `Si\0` | 纯 ASCII → `Si` | ✅ 与 `Swift.Int` 一致（字段 #10） |
| `0x100a8af12` | `02 2d d3 08 00 53 67 00` | kind `0x02`(Indirect Context)，rel32 在 0x100a8af13 处 = `0x0008d32d` → slot = `0x100a8af13 + 0x8d32d = 0x100b58240`；slot 内 chained-fixup rebase → `0x1009db6b8` = 描述符 `txt_reader.ReaderPageRenderData`（flags 低 5 位 = 17 → Struct）；其后缀串 `Sg\0` | ✅ 结构体类型，解码为 **`Optional<txt_reader.ReaderPageRenderData>`**（`Sg` = `Swift.Optional`，前置符号引用即泛型实参） |

⇒ **`0x02` 型语义定案**：指向 `__DATA` 里的一个「描述符指针槽」，即 `Optional<…>` / 跨模块引用时编译器为了可重定位或符号可见性改走间接路径（`0x01` 直接跳描述符、`0x02` 经一格数据指针再跳描述符，二者最终都归到同一个描述符 `0x1009db6b8`）。同一描述符在这批记录里 `0x01`(0x100a5d008)/`0x02`(0x100a8af12) 两种写法并存，正好互为对照。

`0x100a8ae8c` 亦复核：`01 7b 15 f5 ff 00` → kind `0x01`，rel32 在 0x100a8ae8d = `0xfff5157b`（-715397）→ `0x100a8ae8d - 715397 = 0x1009dc408` = `PageCurlReaderView` 描述符本体（与补证 20 §2.7(a) 的 NominalType 落点一致）。

## 2. PageCurlReaderView 的 26 条 FieldRecord 类型回填

### 2.1 FieldDescriptor 头部与记录数组边界（实测）
`FieldDescriptor @ 0x100aaa474`（由描述符 `0x1009dc408 + 0x10` 的相对指针得来，见补证 20 §2.7(a)）原始 24 字节：

```
100aaa474  18 0a fe ff  00 00 00 00  00 00 0c 00  1a 00 00 00
100aaa484  00 00 00 00  28 e7 fc ff  7b ec fe ff  00 00 00 00
```
- `+0x00` `18 0a fe ff` = `0xfffe0a18` → `0x100a8ae8c` = typeref `«txt_reader.PageCurlReaderView»`（本描述符描述的类型）。
- `+0x04` = 0（Superclass）。
- `+0x08` u16 = 0（Kind = Struct）、`+0x0a` u16 = **12**（FieldRecordSize）。
- `+0x0c` u32 = **26**（NumFields）。
- `+0x10` 起为记录数组；26 × 12 = 0x138，数组止于 `0x100aaa484 + 0x138 = 0x100aaa5bc`，那里正是**下一个 FieldDescriptor（`txt_reader.txt_readerApp`）的起点**（见 §2.2 边界铁证）。
- 逐条字节/类型见 §2.3 表；原始 dump 命令：`python3 /tmp/txtr/r228_backfill.py 0x100aaa474`。

### 2.2 FieldRecord 真实布局（本轮定论，**更正补证 20 §2.7/§2.8 的解析口径**）

实测布局是 **`[Flags (+0)][MangledTypeName (+4)][FieldName (+8)]`**，记录数组从 `FieldDescriptor + 0x10` 开始（不是 +0x18）：

```
FieldDescriptor @ 0x100aaa474
  +0x00  MangledTypeName   rel=-128488 -> 0x100a8ae8c  = «txt_reader.PageCurlReaderView»   （本描述符所描述的类型）
  +0x04  Superclass        = 0
  +0x08  u16 Kind = 0 (Struct)   +0x0a u16 FieldRecordSize = 12
  +0x0c  u32 NumFields = 26
  +0x10  ── 记录数组起点 0x100aaa484 ──  rec[i] = 0x100aaa484 + 12*i
        rec[i]+0  u32 FieldRecordFlags        （0 = let，2 = var）
        rec[i]+4  i32 MangledTypeName 相对指针（基准 = 该 4 字节自身地址）
        rec[i]+8  i32 FieldName       相对指针
```

**边界铁证（两条，互不依赖）**：
1. 记录数组 26×12 = 312 = 0x138，`0x100aaa484 + 0x138 = 0x100aaa5bc`；而 **`0x100aaa5bc` 正好是下一个 FieldDescriptor 的起点**：`+0x0 = 0xfffe0abe → 0x100a8b07a = «txt_reader.txt_readerApp»`（struct）、`+0x4 = 0`（superclass）、`+0x8 = 00 00 0c 00`（Kind=0、RecSize=12）、`+0xc = 2`（NumFields=2）、其后 2 条记录自 `0x100aaa5cc` 起。若按「+0x18 起、[Name][Flags][Type]」解析，末条记录会占 `0x100aaa5b8..0x100aaa5c4`，**压到下一个描述符头上**（那 4 个字节 `00 00 0c 00` 会被错当成"末条的类型指针 = 0"）。
2. 枚举 `ReaderTextSelectionAction` 的 FieldDescriptor（`0x100aa8908`，Kind=2 Enum、NumFields=6，无 payload 故 6 条类型字全 0）同样自 `+0x10 = 0x100aa8918` 起、布局 `[Flags=0][Type=0][Name]` 也成立：`0x100aa8918=0 / 0x100aa891c=0 / 0x100aa8920=0xfffeec98`（`copy`），下一条 `0x100aa8928=0 / 0x100aa892c=0 / 0x100aa8930=0xfffeec91`（`search`）… 与 12 B 步长严格对齐。

**为什么补证 20 会得出「末条排列相反」**：上一轮用 `+0x18` 起、`[+0 Name][+4 Flags][+8 Type]` 解析，等价于把真实记录**整体后移了 4 字节**（真实 +0x18 是 rec1 的 FieldName 之后的 Flags 字…），于是「每条记录的类型字其实落在下一条字段上」——即**字段 i 的类型被读成了字段 i+1 的类型**，并且末条记录的 `+8` 落到下一个描述符的头部（读成 0），`+4` 落到"下一条记录的 Flags"。补证 20 §3.2「末条排列与前 25 条相反」的现象**由此完全解释，不是编译器例外**；§3.3 的「+4 字 0/2 语义」也随之定案为 `FieldRecordFlags`（`0x2 = IsVar`；后 7 条字段是 `var`，前 19 条是 `let`）。

> 本轮自身也走过这条弯路：先用 `[+0 Name][+4 Flags][+8 Type]` 直读，得到「类型整体后错一条」的假象；正是靠上述边界铁证（数组终点 = 下一描述符起点）推翻并改判为 `[Flags][Type][Name] @ +0x10`。

### 2.3 26 字段最终回填表（每条：记录地址 / 记录 12 字节原文 / 类型记录地址 / 类型字节原文 / 结论）

跨度假定：`跨度 = 下一字段偏移 − 本字段偏移`（末字段以 0x3b8 收尾；字段偏移向量取自元数据 `0x100b31c48 + 0x10`，见补证 20 §2.7(b)）。**26/26 跨度与解出的类型自洽**。

| # | 字段名 | 记录地址 | 记录 12 B（Flags / TypeRel / NameRel 原文） | 记录 flags | 类型记录地址 | 类型记录字节原文 | 解码结论 | 位移 / 跨度 |
|---|---|---|---|---|---|---|---|---|
| 0 | pageMode | 0x100aaa484 | `00 00 00 00 | 28 e7 fc ff | 7b ec fe ff` | 0 (let) | 0x100a78bb0 | `02 07 f5 09 00 00` | `txt_reader.ReaderPageMode`（枚举，kind 0x02 间接 → 槽 `0x100b180b8` rebase → `0x1009d8f54`，flags 低 5 位 = 18） | 0x0 / 8 B |
| 1 | currentPage | 0x100aaa490 | `00 00 00 00 | 74 2b fb ff | 78 ec fe ff` | 0 | 0x100a5d008 | `01 af e6 f7 ff 00` | `txt_reader.ReaderPageRenderData`（**非 Optional**；`0x01` 直接 → `0x1009db6b8`，kind 17 Struct） | 0x8 / 168 B |
| 2 | previousPage | 0x100aaa49c | `00 00 00 00 | 72 0a fe ff | 78 ec fe ff` | 0 | 0x100a8af12 | `02 2d d3 08 00 53 67 00` | `Optional<txt_reader.ReaderPageRenderData>`（`0x02` 间接 → 槽 `0x100b18240` rebase → `0x1009db6b8`；后缀 `Sg`） | 0xb0 / 168 B |
| 3 | nextPage | 0x100aaa4a8 | `00 00 00 00 | 66 0a fe ff | 79 ec fe ff` | 0 | 0x100a8af12 | 同 #2（同一记录地址，编译器去重） | `Optional<txt_reader.ReaderPageRenderData>` | 0x158 / 168 B |
| 4 | settings | 0x100aaa4b4 | `00 00 00 00 | 88 2b fb ff | 76 ec fe ff` | 0 | 0x100a5d040 | `02 87 b0 0b 00 00` | `txt_reader.ReaderSettings`（`0x02` 间接 → 槽 `0x100b180c8` rebase → `0x1009d8e38`，kind 17） | 0x200 / 200 B |
| 5 | textColor | 0x100aaa4c0 | `00 00 00 00 | c6 08 f4 ff | 73 ec fe ff` | 0 | 0x1009ead8a | `53 6f 37 55 49 43 6f 6c 6f 72 43 00` = `So7UIColorC` | `UIColor`（ObjC 类） | 0x2c8 / 8 B |
| 6 | backgroundColor | 0x100aaa4cc | `00 00 00 00 | ba 08 f4 ff | 71 ec fe ff` | 0 | 0x1009ead8a | 同 #5 | `UIColor` | 0x2d0 / 8 B |
| 7 | annotations | 0x100aaa4d8 | `00 00 00 00 | be 27 f7 ff | 75 ec fe ff` | 0 | 0x100a1cc9a | `53 61 79 02 42 b4 0f 00 47 00` = `Say«TextAnnotation»G` | `Array<txt_reader.TextAnnotation>`（`Sa`=Array、`y`=EmptyList/无标签参数、`G`=泛型实参结束；符号引用 `0x02` → 槽 `0x100b180e0` rebase → `0x1009d8e54`） | 0x2d8 / 8 B |
| 8 | onSelectionAction | 0x100aaa4e4 | `00 00 00 00 | b2 e6 fc ff | 84 ec fe ff` | 0 | 0x100a78b9a | `79 01 54 2b f6 ff 5f 01 ea 2c f6 ff 74 63 00` = `y«A»_«B»tc` | `(txt_reader.ReaderTextSelectionAction, txt_reader.ReaderTextSelection) -> ()`：`y`=函数、`0x01` 直接 → `0x1009db6f0`(枚举)、`_`=FirstElementMarker（元组元素分隔）、`0x01` 直接 → `0x1009db88c`(struct)、`t`=元组、`c`=返回 Void | 0x2e0 / 16 B |
| 9 | onSelectionStateChange | 0x100aaa4f0 | `00 00 00 00 | 46 08 f4 ff | 98 ec fe ff` | 0 | 0x1009ead3a | `79 53 62 63 00` = `ySbc` | `(Bool) -> ()`（`Sb`=Swift.Bool；标定样本 A） | 0x2f0 / 16 B |
| 10 | suppressUpdateAnimation | 0x100aaa4fc | `00 00 00 00 | 5c 28 fb ff | ac ec fe ff` | 0 | 0x100a5cd5c | `53 62 00` = `Sb` | `Bool`（1 B + 7 B 填充） | 0x300 / 8 B |
| 11 | automaticTurnRequest | 0x100aaa508 | `00 00 00 00 | 90 00 f4 ff | c0 ec fe ff` | 0 | 0x1009ea59c | `53 69 00` = `Si` | `Int`（标定样本 B） | 0x308 / 8 B |
| 12 | visualPullOffset | 0x100aaa514 | `00 00 00 00 | cc 2a fb ff | d4 ec fe ff` | 0 | 0x100a5cfe4 | `02 0b 0d 0c 00 00` | `0x02` 间接 Context → 槽 `0x100b1dcf0`；**该槽无 rebase 记录，目标未证实**（见 §3.1）。8 B 跨度 → 浮点标量级（推断 `CGFloat`/`Double`，与 #16 同一槽） | 0x310 / 8 B |
| 13 | bookmarkGestureEnabled | 0x100aaa520 | `00 00 00 00 | 38 28 fb ff | e8 ec fe ff` | 0 | 0x100a5cd5c | `Sb` | `Bool` | 0x318 / 8 B |
| 14 | onPreviousPage | 0x100aaa52c | `00 00 00 00 | 0c 2f fb ff | f3 ec fe ff` | 0 | 0x100a5d43c | `79 79 63 00` = `yyc` | `() -> ()`（`y`+`y`(EmptyList)+`c`） | 0x320 / 16 B |
| 15 | onNextPage | 0x100aaa538 | `00 00 00 00 | 00 2f fb ff | f6 ec fe ff` | 0 | 0x100a5d43c | `yyc` | `() -> ()` | 0x330 / 16 B |
| 16 | onPullDownOffset | 0x100aaa544 | `00 00 00 00 | a4 e5 fc ff | 04 ed fe ff` | 0 | 0x100a78aec | `79 02 02 52 0a 00 63 00` = `y«0x100b1dcf0»c` | `(X) -> ()`，X 与 #12 同一槽 `0x100b1dcf0`；**X 符号名未证实**（推断 `CGFloat`） | 0x340 / 16 B |
| 17 | onPullDownBookmark | 0x100aaa550 | `00 00 00 00 | e8 2e fb ff | 18 ed fe ff` | 0 | 0x100a5d43c | `yyc` | `() -> ()` | 0x350 / 16 B |
| 18 | onToggleControls | 0x100aaa55c | `00 00 00 00 | dc 2e fb ff | 2c ed fe ff` | 0 | 0x100a5d43c | `yyc` | `() -> ()` | 0x360 / 16 B |
| 19 | isAtEnd | 0x100aaa568 | `02 00 00 00 | f0 27 fb ff | 31 ed fe ff` | 2 (var) | 0x100a5cd5c | `Sb` | `Bool`（1 B） | 0x370 / 1 B |
| 20 | isPageReady | 0x100aaa574 | `02 00 00 00 | e4 27 fb ff | 2d ed fe ff` | 2 (var) | 0x100a5cd5c | `Sb` | `Bool`（1 B） | 0x371 / 1 B |
| 21 | isSceneActive | 0x100aaa580 | `02 00 00 00 | d8 27 fb ff | 2d ed fe ff` | 2 (var) | 0x100a5cd5c | `Sb` | `Bool`（1 B，后 5 B 对齐填充到 0x378） | 0x372 / 6 B |
| 22 | onForegroundRecoveryFailure | 0x100aaa58c | `02 00 00 00 | ac 2e fb ff | 3c ed fe ff` | 2 (var) | 0x100a5d43c | `yyc` | `() -> ()` | 0x378 / 16 B |
| 23 | onManualInteraction | 0x100aaa598 | `02 00 00 00 | a0 2e fb ff | 50 ed fe ff` | 2 (var) | 0x100a5d43c | `yyc` | `() -> ()` | 0x388 / 16 B |
| 24 | onMissingAdjacentPage | 0x100aaa5a4 | `02 00 00 00 | 4c e5 fc ff | 64 ed fe ff` | 2 (var) | 0x100a78af4 | `79 53 69 63 00` = `ySic` | `(Int) -> ()` | 0x398 / 16 B |
| 25 | onCommitPreparedPage | 0x100aaa5b0 | `02 00 00 00 | e6 09 fe ff | 78 ed fe ff` | 2 (var) | 0x100a8af9a | `79 02 a4 d2 08 00 5f 53 69 74 63 53 67 00` = `y«RPRD»_SitcSg` | **`Optional<(txt_reader.ReaderPageRenderData, Int) -> ()>`**：按 `Demangler.cpp` 的 pop 顺序反推——`y`=EmptyList(push)、`0x02` 符号引用（槽 `0x100b18240` → `0x1009db6b8` = ReaderPageRenderData）push、`_`=FirstElementMarker、`Si`(Int) push、`t`=`popTuple()` 得 `(ReaderPageRenderData, Int)`、`c`=`popFunctionType()` 先弹 params（栈顶 = 元组）再弹 result（栈底 EmptyList = `()`）⇒ `(ReaderPageRenderData, Int) -> ()`、末尾 `Sg` 再套一层 `Swift.Optional`。跨度 16 B（Optional 未加宽：闭包/上下文指针提供 extra inhabitants） | 0x3a8 / 16 B |

**（表说明）** 表内 `|` 仅用于分隔 12 字节里的三个字，原文照抄自二进制（`r228_backfill.py` 输出）。类型记录地址 = 记录 `+4` 字按「基准 = 自身地址」算出的落点。

### 2.4 本轮补证 20 的「未证实/冲突」逐条状态

| 补证 20 结论 | 本轮判定 | 依据 |
|---|---|---|
| §3.1 闭包字段签名未证实（#0/#6/#7/#11/#15/#24/#25、currentPage 等） | **已闭合（除 §3.1/§3.2 残余）** | §1 编码定案 + §2.3 逐条解码；26/26 跨度自洽 |
| §2.8 判「误配」5 条：#4 settings(`So7UIColorC`)、#9/#18(`Sb`)、#13/#21(`yyc`) | **全部更正（作废）** | 是按 `+0x18/[Name][Flags][Type]` 错位解析的产物。正确结果：settings=`ReaderSettings`、onSelectionStateChange=`(Bool)->()`、onToggleControls=`()->()`、bookmarkGestureEnabled=`Bool`、isSceneActive=`Bool` |
| §2.8 「跨度 8 B 但 `Sb`」的 #12 visualPullOffset | **更正**：其类型记录是 `0x100a5cfe4`（`0x02` 间接槽 `0x100b1dcf0`），不是 `Sb` | 同上 |
| §2.7(c) 末条记录排列与前 25 条相反 | **更正**：不存在例外，是 4 字节错位的解析假象 | §2.2 边界铁证 |
| §3.3 `+4` 字 0/2 语义 | **定案**：`FieldRecordFlags`，`0x2=IsVar`（#19–#25 为 var） | 真实布局里该字在 `+0` |
| §1.5/#8/#10 等「类型串按索引直读不可靠」 | **更正**：按正确布局直读完全可靠（26/26 自洽） | §2.3 |

### 2.5 `#12` / `#16` 共用的间接槽已解出：`CoreGraphics.CGFloat`
`0x100b1dcf0`（`#12 visualPullOffset` 与 `#16 onPullDownOffset` 共用的 `0x02` 间接槽）8 字节原文 `22 0a 00 00 00 00 10 80`，**不是 chained-fixup rebase，而是 bind（外部符号绑定）**：`r172_symref.slot_decode(0x100b1dcf0) = ('bind', '_$s12CoreGraphics7CGFloatVMn')`（`Mn` = 名义类型元数据符号）。⇒
- `#12 visualPullOffset : CoreGraphics.CGFloat`
- `#16 onPullDownOffset : (CoreGraphics.CGFloat) -> ()`
与跨度（各 8 B / 16 B）完全自洽，且这两个字段共用一个槽本身也说明它们是同一类型（偏移量 / 偏移量回调）。

### 2.6 解码器横向复核（同一套编码在别的结构上同样自洽）
用 `r228_backfill.py` 以同一布局回填 `txt_reader.ReaderPageRenderData`（FieldDescriptor `0x100aa8960`，NumFields=12），结果 12/12 语义自洽、且其 `0x02` 间接槽全部可解：

| # | 字段 | 类型记录 / 槽 | 结果 |
|---|---|---|---|
| 0 | id | `SS` = Swift.String | `String` |
| 1 | absoluteStartOffset | `Si` | `Int` |
| 2 | text | `SS` | `String` |
| 3 | blockType | 0x100a14584 `0x01`→`0x1009d90fc` | `txt_reader.BlockType` |
| 4 | title | `SS` | `String` |
| 5 | pageTextRange | 槽 `0x100b1e430` rebase → `0x1009d72e0`，后缀 `Sg` | `Optional<__C._NSRange>` |
| 6 | pageSize | 槽 `0x100b1e410` → `0x1009d7398` | `__C.CGSize` |
| 7 | canvasSize | 同 6 | `__C.CGSize` |
| 8 | pageInsets | 槽 `0x100b1a928` = **bind** `_$s7SwiftUI10EdgeInsetsVMn` | `SwiftUI.EdgeInsets` |
| 9 | containsBlockStart | `Sb` | `Bool` |
| 10 | beginsWithParagraphContinuation | `Sb` | `Bool` |
| 11 | preparedPageRanges | 槽 `0x100b183c0` → `0x1009d8ea4`，`Say…GSg` | `Optional<Array<txt_reader.PageRange>>` |

**顺带解出 4 个以 bind（外部符号）出现的间接槽**（这是 §1 编码之外的第二种槽形态：`slots` 里不是 rebase 而是 bind，`r172_symref.slot_decode` 可直接命名）：

| 槽地址 | 8 字节原文 | bind 符号 | 含义 |
|---|---|---|---|
| `0x100b1dcf0` | `22 0a 00 00 00 00 10 80` | `_$s12CoreGraphics7CGFloatVMn` | `CoreGraphics.CGFloat`（#12/#16 共用） |
| `0x100b1a928` | `a9 03 00 00 00 00 10 80` | `_$s7SwiftUI10EdgeInsetsVMn` | `SwiftUI.EdgeInsets` |
| `0x100b19738` | `6b 01 00 00 00 00 10 80` | `_$s10Foundation4UUIDVMn` | `Foundation.UUID` |
| `0x100b196c0` | `5c 01 00 00 00 00 10 80` | `_$s10Foundation4DateVMn` | `Foundation.Date` |
| `0x100b1d7f0` | `82 09 00 00 00 00 10 80` | `_$ss6UInt32VMn` | `UInt32` |

（`…VMn` 后缀 = 该名义类型的 type metadata 符号；`0x02` 间接 Context 的槽既可以是 rebase（本镜像内的描述符）也可以是 bind（跨镜像的外部类型），二者在 `__DATA` 里形态一致，只是 fixup 类型不同。）

### 2.7 `#25` 与 `#8` 的函数类型语法（demangler 源码依据）
- `Demangler.cpp:1182` `case 'c': return popFunctionType(Node::Kind::FunctionType);`
- `Demangler.cpp:1200` `case 't': return popTuple();`、`:1205` `case 'y': return createNode(Node::Kind::EmptyList);`、`:1208` `case '_': return createNode(Node::Kind::FirstElementMarker);`
- `Demangler.cpp:1820-1828` `popFunctionType` 的注释「these need to be popped in the reverse of the order they're mangled」：先 `popFunctionParams(ArgumentTuple)` 再 `popFunctionParams(ReturnType)` ⇒ **mangled 顺序是「result 在前、params 在后」**（栈顶 = params）。
⇒ `ySbc` = result `y`(EmptyList) + params `Sb` ⇒ `(Bool) -> ()`；`yyc` ⇒ `() -> ()`；`ySic` ⇒ `(Int) -> ()`；`y«A»_«B»tc` ⇒ `(A, B) -> ()`；`y«RPRD»_SitcSg` ⇒ `Optional<(RPRD, Int) -> ()>`。

## 3. 未证实（残余，逐条列清，均不影响 §2 的结论）

1. **`#0 pageMode` 的枚举宽度/case 表**：`ReaderPageMode`（枚举描述符 `0x1009d8f54`，flags 低 5 位 = 18 = Enum）只确定到「枚举类型」，占 8 B 跨度只说明「1 B 存储 + 7 B 对齐填充」这一类布局，**未**枚举其 case 与 rawValue 宽度。
2. **`ReaderPageRenderData` 的 168 B 未由 ValueWitnessTable 直接读出**：本轮由 `currentPage` 跨度（0x8→0xb0）+ `Optional<ReaderPageRenderData>` 同为 168 B 反推（其字段里含 `Optional<Array<...>>`/`Optional<_NSRange>`，可提供 extra inhabitants，故 Optional 不加宽——这是**推断**，未取 VWT 的 size/stride 复核）。
3. **`__swift5_typeref` 里未展开的两类记录**：`$s` 开头 166 条（带标准前缀的绝对 mangled name，抽样如 `$s7SwiftUI19UIViewRepresentableP`）与 `x` 开头 15 条（`x` = `createType(getDependentGenericParamType(0,0))`，即泛型参数 `τ_0_0`），只做了抽样识别，未全量分类。
4. **`0xFF` 填充 + `0x07`（716 条）/`0x09`（98 条）记录的具体函数名**未逐一落地（只验证 800/800 目标落在 `__text` 区间；`0x09` = accessor function reference、`0x07` = associated conformance access function，语义取自 demangler 源码，未逐条 demangle）。
5. **`ReaderSettings`（21 字段，200 B）等其它结构的完整回填未做**（只抽样确认自洽，见 §4 第 2 条）。
6. **`0x1009dc468`（`txt_reader.txt_readerApp`，kind 17，flags 0x10051）为何被写进 `0x100aaa5b4`/`0x100aaa5bc` 这类位置**：本轮实际证据表明 `0xfffe0abe` 是**下一个 FieldDescriptor（txt_readerApp）的 MangledTypeName**，不是 PageCurlReaderView 的字段；这一点已闭合，但 **`txt_readerApp` 这个类型的用途/构造点**未查（推测是 App 入口或顶层 namespace 型结构，**推断依据**：名字带 `App` 且只有 2 个字段；未验证）。

## 4. 下一步建议

1. **横向回填**：用本轮定下的 `[Flags][Type][Name] @ +0x10` 口径，把 `ReaderSettings`（`0x100aa5304`，21 字段）、`TextAnnotation`（`0x100aa5270`，11 字段）、`ReaderTextSelection`、`ReaderPageRenderData`（已做）一并跑完——一条命令 `python3 /tmp/txtr/r228_backfill.py <FD>`，可直接产出「EPUB 渲染/设置数据模型字段类型表」。
2. **`ReaderPageRenderData` + `ReaderSettings` 的 metadata 落地**：在 `__DATA_CONST` 里找指向 `0x1009db6b8`/`0x1009d8e38` 的 rebase 槽 → 取 metadata → 读 ValueWitnessTable 的 size/stride，把「168 B / 200 B」从反推升级为硬数据（§3.2）。
3. **`txt_readerApp` 用途**（§3.6）：`0x1009dc468` 的 2 条字段记录（`0x100aaa5cc` 起）已知，可顺手回填并查其 metadata accessor 调用点。
4. **可达性**（延续补证 20 §4 第 4 条）：本类型侧证据链闭合，下一步转 `EPUB-翻页状态机.md` / 跨章 CFG 回答「ebook 的 pageCurl 模式是否走这条链」。

## 5. 本轮产出物

- `/tmp/txtr/r228_typeref.py`：`__swift5_typeref` 解码器（`0x01`/`0x02`/`0xFF` 语义 + 上下文描述符名字回读 + `qual()` 限定名）。子命令 `cal`（标定样本）/ `fields <FD>`（字段表）。
- `/tmp/txtr/r228_backfill.py`：按 `[Flags][Type][Name] @ +0x10` 布局 dump 任意 FieldDescriptor（含记录 12 字节 / 类型记录 12 字节原文 / 槽解析）。
- 外部依据（本轮下载）：`/tmp/txtr/r228_demangler.cpp`（swift `lib/Demangling/Demangler.cpp`）、`/tmp/txtr/r228_demangler.h`（`include/swift/Demangling/Demangler.h`）、`/tmp/txtr/r228_Metadata.h`（`include/swift/ABI/Metadata.h`）。

## 6. 更正（对被更正报告/轮次的指名）

| 被更正处 | 报告 / 轮次 | 原结论 | 本轮更正 | 依据 |
|---|---|---|---|---|
| §2.7(c) 末条 FieldRecord「类型放 +4、flags 放 +8，与前 25 条相反」 | 补证 20（第 227 轮） | 存在编译器例外 | **不存在例外**；真实布局 `[Flags][Type][Name] @ +0x10`，原解析整体错位 4 字节 | 本报告 §2.2 边界铁证 1/2 |
| §3.2（未证实项 2）同上 | 补证 20（第 227 轮） | 未解释 | 已解释（同上一行） | 同上 |
| §2.8 「按索引直读类型串不可靠」、判「误配」5 条（#4 settings=UIColor、#9/#18=Sb、#13/#21=yyc）、#12 取 `Sb` | 补证 20（第 227 轮） | 5 条冲突 + 1 条未证实 | **全部作废**：正确类型见本报告 §2.3（settings=ReaderSettings、onSelectionStateChange=(Bool)->()、onToggleControls=()->()、bookmarkGestureEnabled=Bool、isSceneActive=Bool、visualPullOffset=CGFloat） | 本报告 §2.3 + §2.5 |
| §3.3（未证实项 3）`+4` 字 0/2 语义 | 补证 20（第 227 轮） | 未证实 | `FieldRecordFlags`，`0x2=IsVar`；且该字在真实布局里位于 `+0` | 本报告 §2.2 |
| §3.1（未证实项 1）闭包字段符号签名未证实 | 补证 20（第 227 轮） | 未证实 | 已闭合（26/26），残余仅 §3.1–§3.2 的宽度/细节 | 本报告 §1、§2.3、§2.7 |
| §2.7(b) 元数据 26 个字段位移（0x0,0x8,0xb0,…,0x3a8） | 补证 20（第 227 轮） | 已列出 | **维持有效**（本轮用它与 26 条类型逐一核对跨度，全部成立） | 本报告 §2.3 |
