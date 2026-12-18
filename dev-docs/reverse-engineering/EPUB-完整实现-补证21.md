# EPUB 完整实现 · 补证 21：`__swift5_typeref` 符号化记录解码 + `PageCurlReaderView` 闭包字段类型回填

- 轮次：第 228 轮（补证 21）
- 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）
- 依据文件：`/tmp/txtr/full.asm`（addr<TAB>mnemonic<TAB>operands，**漏所有 ret 行**）、`/tmp/txtr/r176_fstarts.json`（LC_FUNCTION_STARTS，30460 条，唯一可信函数边界）、`/tmp/txtr/cstring_addr.txt`、`/tmp/txtr/fieldmd.txt`、`/tmp/txtr/stubmap.json`
- 前序：`EPUB-完整实现-补证20.md` §3（未证实项）/§4（下一步建议）第 1 条
- 脚本前缀：`r228_`（全部放 `/tmp/txtr/`）

> 本文件在开工 10 分钟内已落盘草稿，随后按节增量补写（每解出一个地址即追加）。

## 0. 本轮任务范围

补证 20 §4 第 1 条（单一主攻，两件事）：

1. 解码 `__swift5_typeref` 符号化记录（形状 `[kind 0x01/0x02][4B 相对指针][后缀串]`）：先用 3 个已知答案标定（`0x1009ead3a → ySbc` = `(Bool)->()`；`0x1009ea59c → Si`；`0x100a8af12 → #1 currentPage` 168 B 结构体），把 `0x02` 型语义定下来。
2. 用定下的编码回填 `PageCurlReaderView` FieldRecord 的闭包字段类型（`#0/#6/#7/#11/#15/#24/#25` 与 `+0x2f0 onSelectionStateChange` / `+0x360 onToggleControls`），逐条给地址 + 字节 + 解释。

（以下各节在解出后逐节写入。）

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

### 2.1 FieldRecord 布局（本轮实测定论）
`FieldDescriptor @ 0x100aaa474`（描述符 `0x1009dc408 + 0x10` 的相对指针得来，见补证 20 §2.7(a)）：`Kind=0(Struct)`、`FieldRecordSize=12`、`NumFields=26`，记录数组从 **`0x100aaa48c`** 起、26×12 B 止于 `0x100aaa5c4`（与 `+0x18 + 26*12` 精确重合）。

逐条 dump（`/tmp/txtr/r228_typeref.py fields 0x100aaa474`）后的**布局是**：

```
record[i] @ 0x100aaa48c + 12*i  (:   i = 0..24)
  +0x0 (4B)  FieldName        相对指针（基准=自身，即 record 首址）
  +0x4 (4B)  FieldRecordFlags 小整数（0 或 2）
  +0x8 (4B)  MangledTypeName  相对指针（基准=自身）
record[25] @ 0x100aaa5b8
  +0x0 FieldName  /  +0x4 MangledTypeName  /  +0x8 Flags=0   ←  与前 25 条相反
```
- `+0x4 = Flags`：取值只有 0（#0–#17 共 18 条）与 2（#18–#24 共 7 条）；Swift 的 `FieldRecordFlags` 里 `0x2 = IsVar`（`let`/`var`）⇒ 后 7 条字段（onToggleControls/isAtEnd/isPageReady/isSceneActive/onForegroundRecoveryFailure/onManualInteraction/onMissingAdjacentPage）是 `var`，前 18 条是 `let`。**补证 20 §3.3 的「+4 字取值 0/2 语义未证实」在本轮定案**（依据：值集合只有 {0,2}、且 2 只出现在尾段、与 `IsVar=1<<1` 相符；仍有 1 处需说明的是末条 flags=0，见 §2.3）。
- 相关性验证：同一布局在二进制里被大量描述符沿用（本轮扫 449 个带字段的描述符 / 1847 条字段记录，`r228_fieldmd_stats`），`Flags∈{0..7}` 且「+8 指向 typeref」的记录 1403 条；「+4 指向 typeref、+8=小整数」的 404 条全部出现在**每个描述符的末条记录**，与本处 `#25` 同型 ⇒ 这不是本类型的偶发，是编译器对**末条记录**的稳定排布差异（现象已定，成因见 §3.2）。

### 2.2 逐字段回填表（类型串 + 地址 + 字节）
> 说明：本轮先按「`+8` 为该字段类型」直读，得到一组与跨度假性冲突的结果；进一步核验发现 **类型字整体「后错一条」**——即 `record[i]` 的 `+8` 字解出的类型对应的是**字段 i+1**（证据见 §2.3）。下表「解码」列为 `+8` 字的解码原文，「归属」列给出按跨度/语义核对后的归属判定。

（逐条地址与字节见下节表格，正在补写。）

## 3. 未证实（残余）

## 4. 下一步建议

