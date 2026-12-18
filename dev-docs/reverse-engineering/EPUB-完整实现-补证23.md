# EPUB 完整实现 · 补证 23：`ReaderPageMode` rawValue 类型 / VWT Flags 逐位 / `ReaderPageRenderData` 偏移向量后 6 项 / `__swift5_proto` 记录布局标定

- 轮次：第 243 轮（EPUB 补证 23）
- 时间：2026-12-18 17:51（起始）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）
- 函数边界来源：`/tmp/txtr/r176_fstarts.json`（LC_FUNCTION_STARTS，30460 条）
- 依据文件：`/tmp/txtr/full.asm`、`/tmp/txtr/r171_fixups.pkl`、`/tmp/txtr/cstring_addr.txt`、`/tmp/txtr/adrp_index.txt`、`/tmp/txtr/stubmap.json`
- 脚本前缀 `r243_`（`/tmp/txtr/r243_*.py`）
- 前序：`EPUB-完整实现-补证22.md`（§4 未证实 1、3、4、5 为本章主攻）
- 完成时间：2026-12-18 18:25（UTC+8），耗时约 34 分钟

## 结论先行

1. **`ReaderPageMode` 的 rawValue 类型 = `Swift.String`**（闭合补证 22 §4.1）。三路独立证据：① RawRepresentable 一致性的 `RawValue` 关联类型 witness = `0x1009ea5df`（奇 → 低 bit 0x01 = mangled name 位）→ `0x1009ea5de` 原文 `53 53 00` = **`SS` = Swift.String**；② `rawValue` getter（witness `0x1001dc850` → `0x1001b42a4`）用 `ldrb` 取 tag、`csel` 选两组 64 位立即数、`stp x9,x10,[x8]` 返回 **16 B**（= String 而非 Int/Int32/8 B 值）；③ `init?(rawValue:)`（`0x1001b4278`）调 `0x1001cc8e0` → `bl _$ss21_findStringSwitchCase5cases6stringSiSays06StaticB0VG_SStF`（字符串 switch 查表）。
2. **5 个 case 的 rawValue 原文全部落地**（小字符串立即数解码 + `__cstring` 交叉印证）：`simulation`=**仿真翻页**、`cover`=**覆盖翻页**、`translation`=**平移翻页**、`scroll`=**上下滚动**、`none`=**无效果**（tag 0..4，字节原文见 §结论 2）。
3. **VWT `+0x50` Flags 逐位落定**（闭合 22 §4.3）：`ReaderPageMode`/`BlockType` 的 `0x00200000` = **`HasEnumWitnesses`**（唯一置位）；`ReaderPageRenderData`/`ReaderSettings` 的 `0x02030007` = align 8 + `IsNonPOD` + `IsNonInline` + **`IsAddressableForDependencies`**（该位补证 22 未提）。`extraInhabitants`：ReaderPageMode 251 = 256−5、BlockType **254 = 256−2**（⇒ BlockType 2 个 case）、两个结构体 = `0x7fffffff`（== `MaxNumExtraInhabitants` 常量）。
4. **`ReaderPageRenderData` 偏移向量 12/12 读完**，后 6 项 = `0x58 pageSize` / `0x68 canvasSize` / `0x78 pageInsets` / `0x98 containsBlockStart` / `0x99 beginsWithParagraphContinuation` / `0xa0 preparedPageRanges`，与 168 B size 严丝合缝（闭合 22 §4.4）。
5. **`__swift5_proto` 记录布局标定成功**（闭合 22 §4.5）：`Protocol(相对间接, bit0=间接位) / TypeRef(相对直) / WitnessTablePattern / Flags` + 尾部 `ResilientWitnessesHeader(u32 N)+N×8 B` 与 `GenericWitnessTable(12 B)`；1872/1872 条全解，并给出 `ReaderPageMode` 的 5 条一致性（Identifiable / CaseIterable / RawRepresentable / Hashable / Equatable）。
6. **`ReaderSettings` 精确尺寸更正**：**size = 194 (`0xc2`)、stride = 200 (`0xc8`)**（补证 21 的「200 B」是 stride）。
7. **附加：`txt_reader.txt_readerApp` = SwiftUI `App` 的 `@main` 类型**（闭合 228 未证实 6）：字段 `_scenePhase: SwiftUI.Environment<SwiftUI.ScenePhase>`、`_appearance: SwiftUI.AppStorage<Swift.String>`；`__swift5_entry` → `0x100439ddc` → `bl SwiftUI.App.main()`。

## 素材与方法

- 主二进制只读切片：`python3 -c "open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read()"`（13414976 B），vaddr→fileoff = `vaddr - 0x100000000`。
- 段/节表：`/tmp/txtr/r235_secs.txt`（本轮核对：`__TEXT,__swift5_proto` = `0x100ac33d8` + `0x1d40`；`__TEXT,__const` = `0x100979200` + `0x2f503`；`__TEXT,__constg_swiftt` = `0x1009d70d4` + `0x1330c`；`__TEXT,__swift5_typeref` = `0x1009ea3e0` + `0xa8450`；`__TEXT,__cstring` = `0x1009a8710` + `0x2e9c4`）。
- Swift ABI 原文（本地）：`/tmp/txtr/r228_Metadata.h`（`TargetProtocolConformanceDescriptor`，第 2886–3030 行）、`/tmp/txtr/r235_MetadataValues.h`（`ConformanceFlags` 第 814–980 行、`TargetValueWitnessFlags` 第 222–372 行、`TypeReferenceKind` 第 552 行）、`/tmp/txtr/r235_ValueWitnessTable.h`、`/tmp/txtr/r235_ValueWitness.def`。
- 工具链：`/tmp/txtr/r197_dump2.py`（adrp/add 折叠 + GOT→bind + bl 标签反汇编）、`/tmp/txtr/r228_typeref.py`（typeref 解码 + `fixup()` 走 `/tmp/txtr/r171_fixups.pkl` 的 chained-fixup 表：`('rebase',tgt)` / `('bind',idx,name)`）。
- 新脚本：`/tmp/txtr/r243_proto.py`（本轮 `__swift5_proto` 解码器；子命令 `stat`/`type <tdesc>`/`at <conf>`/`all`）。

## 闭合项

### 结论 1：`__swift5_proto` 记录布局已用本二进制标定（闭合补证 22 §4.5）

**记录头 16 B（`TargetProtocolConformanceDescriptor`）**，以 `ReaderPageMode : Swift.RawRepresentable` 这条一致性为例（记录地址 `0x100980c48`，`__swift5_proto` 槽 `0x100ac36f8` 处 4 B 相对指针 → `0x100ac36f8 + (-0x142ab0) = 0x100980c48`）：

| 偏移 | 字节原文（`0x100980c48` 起 16 B） | 字段 | 解码 | 落点/值 |
|---|---|---|---|---|
| +0x00 | `91 69 1a 00` | `Protocol` | rel = `0x1a6991`，**bit0=1 → 间接**（`TargetRelativeContextPointer` 的间接位） | 槽 = `0x100980c48 + 0x1a6990 = 0x100b275d8` → bind `_$sSYMp` = **`Swift.RawRepresentable` 协议描述符** |
| +0x04 | `08 83 05 00` | `TypeRef` | rel = `0x58308`（**kind 不在这个字里**，在 Flags 位 3..5） | `0x100980c4c + 0x58308 = 0x1009d8f54` = **`txt_reader.ReaderPageMode` 枚举描述符** |
| +0x08 | `00 00 00 00` | `WitnessTablePattern` | rel = 0 → **空指针**（相对直指针 0 表示 null） | 该一致性的 witness table 由运行时按 resilient witnesses 组装，静态不带整表 |
| +0x0c | `00 00 03 00` | `ConformanceFlags` = `0x00030000` | `HasResilientWitnesses(1<<16)` + `HasGenericWitnessTable(1<<17)`，`kind=(flags>>3)&7 = 0`（DirectTypeDescriptor，与 +0x04 直指描述符一致） | 见下「尾随对象」 |

**尾随对象（Flags 位 16/17 打开时）**，`0x100980c50` 起 40 B 原文：
```
100980c50  00 00 00 00  00 00 03 00  03 00 00 00  85 69 1a 00    ← 头 16B 末 4B=flags；+0x10 = u32 NumWitnesses = 3
100980c60  7f 99 06 00  85 69 1a 00  10 36 83 ff  85 69 1a 00
100980c70  e0 bb 85 ff  00 00 01 00
```
按 `TargetResilientWitnessesHeader{uint32_t NumWitnesses}` + N × `TargetResilientWitness{Requirement:4B 相对间接指针, Witness:4B 相对直指针}`（8 B/条）逐条解：

| # | 记录地址 | Requirement（字节→解码） | Witness（字节→解码） |
|---|---|---|---|
| 0 | 0x100980c5c | `85 69 1a 00` rel=`0x1a6985`(bit0=1) → 槽 `0x100b275e0` bind `_$s8RawValueSYTl` = **协议关联类型描述符 `RawValue`** | `7f 99 06 00` rel=`0x6997f` → **`0x1009ea5df`**（**奇数 → 低 bit 0x01 = AssociatedTypeMangledNameBit**）→ mangled name 字符串在 **`0x1009ea5de`**：`53 53 00` = **`"SS"`** = **`Swift.String`** |
| 1 | 0x100980c64 | `85 69 1a 00` → 槽 `0x100b275e8` bind `_$sSY8rawValuexSg03RawB0Qz_tcfCTq` = **`init?(rawValue:)`** 要求描述符 | `10 36 83 ff` rel=−8170576 → **`0x1001b4278`**（witness 函数） |
| 2 | 0x100980c6c | `85 69 1a 00` → 槽 `0x100b275f0` bind `_$sSY8rawValue03RawB0QzvgTq` = **`rawValue` getter** 要求描述符 | `e0 bb 85 ff` rel=−8012832 → **`0x1001dc850`**（thunk） |

**布局结论（标定结果）**：本轮确认「+0x00 Protocol（相对**间接**指针，bit0 为间接位）／+0x04 TypeRef（相对直指针）／+0x08 WitnessTablePattern／+0x0c Flags（u32）」；补证 22 §4.5 之所以失败，是把它按 `{Protocol, TypeRef, WitnessTablePattern, Flags}` 的 **绝对**偏移去解却**没有处理 Protocol 的 bit0 间接位**（解出的 `0x100b1f549` 之类奇数地址），且在 `__swift5_proto` 槽上把 1872 条 4 B 「相对」指针当成别的东西看。修正后 1872/1872 条全部可解（`r243_proto.py stat`）：

| flags 低 24 位 | kind | 条数 | 说明 |
|---|---|---|---|
| `0x030000` | 0 | 1153 | 有 resilient witnesses（stdlib 协议要求列表可演进）+ generic witness table |
| `0x000000` | 0 | 499 | 无尾随对象的普通一致性（WitnessTablePattern 非空） |
| `0x0300c0` | 0 | 122 | 同上 + `IsRetroactive(1<<6)` + `IsSynthesizedNonUnique(1<<7)`（C 类型包装） |
| `0x000008` / `0x030008` | 1 | 34 / 28 | TypeReferenceKind = IndirectTypeDescriptor |
| `0x020000` | 0 | 20 | 仅 `IsConformanceOfProtocol(1<<18)`（比较/相等 synthesized 一致性，如 `Foo: Equatable` 派生） |
| `0x000010` | 2 | 5 | DirectObjCClassName |
| 其余 13 条 | 1/0 | — | `0x000208`(4) / `0x020108`(4) / `0x030148`(2) / `0x030080`(1) |

**依据指令/字节**：`0x100980c48` 起 16 B 原文（上表）；`r243_proto.py` 的 `relctx()` 对 bit0=1 的槽走 `r171_fixups.pkl` 的 bind 结果（`_$sSYMp` 等，见 `/tmp/txtr/r171_fixups.pkl` 的 `0x100b275d8` 槽）。

**`WitnessTablePattern` 的 0 值当成「无静态表」的统计佐证**（本轮全量 1872 条）：`resil=1 → wt_rel==0` 1306 条（无一例外，含 1153 条 `0x030000`、122 条 `0x0300c0` 等）；`resil=0,gent=0 → wt_rel≠0` 542 条；`resil=0,gent=1` 24 条（20 条有静态表、4 条无）。即「有 resilient witnesses 的一致性**一律**不带静态 witness 表」，`+0x08` 的相对偏移写 0 是「空」，需要在运行时由 `GenericWitnessTable` + resilient witnesses 组装。口径提醒：`r228_Metadata.h:2921` 的字段声明处**没有**写 `/*nullable*/` 标注（与 `TargetGenericWitnessTable` 的 `/*nullable*/ true` 不同），故「0 = null」是**由上述统计 + 语义**定的，不是头文件明写。

### 结论 2：`ReaderPageMode` 的 rawValue 类型 = **`Swift.String`**（闭合补证 22 §4.1 前半）

- 依据 1（关联类型 witness）：`0x1009ea5de` 处 mangled name 记录原文 `53 53 00` = **`SS`**；`S` = `Swift`、`SS` = `Swift.String`。它来自 `RawRepresentable.RawValue`（`_$s8RawValueSYTl`）那条 resilient witness，低 bit 置位表示「指向 mangled name 而非 metadata」（`r235_MetadataValues.h:800` `AssociatedTypeMangledNameBit = 0x01`）。
- 依据 2（`rawValue` getter 的代码）：`rawValue` witness = `0x1001dc850`（4 B `b 0x1001b42a4`），`0x1001b42a4` 长 0xac、42 条指令，读 tag 后按 3/2/0/1 比较，用 `csel` 选出 **2 个 64 位字**（`stp x9, x10, [x8]` @ `0x1001b4348`）⇒ 返回 **16 B 值**，正是一个 Swift `String`（不是 Int/Int32/8 B 值）。
- 依据 3（`init?(rawValue:)` 的代码）：`0x1001b4278` 里 `ldp x8, x1, [x0]` 取入参 String 的两个字，`bl 0x1001cc8e0`；`0x1001cc8e0` 调 `bl 0x100975c20 ; IMPORT $ss21_findStringSwitchCase5cases6stringSiSays06StaticB0VG_SStF`（**`_findStringSwitchCase(cases:string:)`**）⇒ 只有 `String` 原始类型才会生成字符串 switch 查表。`0x1001cc92c cmp x20,#0x5; csel x0, x20, x8(#5), lo` ⇒ 命中返回 0..4，未命中返回 5（即 Optional 的 nil 位型）。
- 依据 4（字符串字面量池，5 条紧邻）：`0x1009a8833` `e4 bb bf e7 9c 9f e7 bf bb e9 a1 b5` = **仿真翻页**；`0x1009a8840` = **覆盖翻页**；`0x1009a884d` = **平移翻页**；`0x1009a885a` = **上下滚动**；`0x1009a8867` = **无效果**（各以 `00` 结束，长度 12/12/12/12/9 B）；正是 getter 里 5 组立即数（小字符串）的字节内容。

**5 个 case 的 rawValue 逐项（由 `0x1001b42a4` 的 `csel` 选择链还原，tag 取自枚举 case 表顺序 `simulation/cover/translation/scroll/none`，见补证 22 §1.2）**：

| tag | case 名 | getter 返回的 16 B（word0 / word1） | 解码的字符串（字节原文） |
|---|---|---|---|
| 0 | simulation | `0xbfe79f9ce7bfbbe4` / `0xac000000b5a1e9bb` | **仿真翻页** `e4 bb bf e7 9c 9f e7 bf bb e9 a1 b5`（12 B） |
| 1 | cover | `0xbfe7969be786a6e8` / `0xac000000b5a1e9bb` | **覆盖翻页** `e8 a6 86 e7 9b 96 e7 bf bb e9 a1 b5`（12 B） |
| 2 | translation | `0xbfe7bba7e7b3b9e5` / `0xac000000b5a1e9bb` | **平移翻页** `e5 b9 b3 e7 a7 bb e7 bf bb e9 a1 b5`（12 B） |
| 3 | scroll | `0xbbe68bb8e48ab8e4` / `0xac000000a88ae59a` | **上下滚动** `e4 b8 8a e4 b8 8b e6 bb 9a e5 8a a8`（12 B） |
| 4 | none | `0x9ee68895e6a097e6` / `0xa90000000000009c` | **无效果** `e6 97 a0 e6 95 88 e6 9e 9c`（9 B） |

编码说明（事实 + 推断标注）：这 16 B 是 Swift 的**内联小字符串**：word0 = 字节 0..7，word1 = 字节 8..14，**word1 最高字节的算式为 `0xA0 | length`**（实测 `0xAC` 对 12 B、`0xA9` 对 9 B）。历史上 Swift 的 small-string 判别半字节为 `0xE`（`0b1110`），本二进制用 `0xA`（`0b1010`）——**事实**：判别字节实测为 0xA0|len；**推断**：这是编译器/标准库版本差异（Swift 6 系）导致，未在本机核到对应 stdlib 版本的源码行。字节内容与 `__cstring` 里的字面量逐字节相等，与判别半字节无关，不影响「rawValue = String」的结论。

### 结论 3：`Identifiable.ID == Swift.String`，`id` 与 `rawValue` 共用同一实现（附带收获）

`0x100980bd0`（`Identifiable` 一致性，协议槽 `0x100b275??` bind `_$ss12IdentifiableMp`）的第 3 条 resilient witness：`Requirement = _$ss12IdentifiableP2id2IDQzvgTq`（`id` 要求），`Witness` rel=−8012712 → **`0x1001dc850`**，与 `rawValue` 的 witness **同址**（结论 2 的依据 2）。因为 `0x1001b42a4` 返回 16 B 的 String，所以 `Identifiable.ID` = `Swift.String`，即该枚举显式写了 `var id: String { rawValue }`（**推断**：同址 + 16 B 返回型只能对应 String；未见源码）。这解释了「`id` 与 `rawValue` 用一个函数」。

### 结论 4：`ReaderPageRenderData` 字段偏移向量 12/12 全部读出，后 6 项逐项归位（闭合补证 22 §4.4）

`metadata`（`0x100b2daf8`）`+0x10 = 0x100b2db08` 起的字段偏移向量原文（`0x100b2db08` 起 0x30 B）：
```
00 00 00 00  10 00 00 00  18 00 00 00  28 00 00 00  30 00 00 00  40 00 00 00
58 00 00 00  68 00 00 00  78 00 00 00  98 00 00 00  99 00 00 00  a0 00 00 00
```
⇒ 12 项 = `0x00, 0x10, 0x18, 0x28, 0x30, 0x40, 0x58, 0x68, 0x78, 0x98, 0x99, 0xa0`（**后 6 项 = 0x58 / 0x68 / 0x78 / 0x98 / 0x99 / 0xa0**）。向量紧跟的 `0x100b2db38` 起是下一条记录的 chained-fixup 指针（`68 b8 02 00 00 00 10 00` → 0x10002b868，`e0 2e 3b 00 00 00 10 00` → 0x1003b2ee0），**说明向量到此为止（12 × 4 B）**，不是第 13 项。

按补证 21 §2.6 已回填的字段类型把后 6 项逐项归位（跨度 = 下一偏移 − 本偏移，末字段以 VWT `size = 0xa8` 收尾）：

| # | 字段 | 类型（补证 21 §2.6） | 偏移 | 下一偏移 / 终点 | 跨度 | 类型尺寸核对 |
|---|---|---|---|---|---|---|
| 6 | pageSize | `__C.CGSize` | **0x58** | 0x68 | 16 B | CGSize = 2×CGFloat(8) = 16 ✅ |
| 7 | canvasSize | `__C.CGSize` | **0x68** | 0x78 | 16 B | 同上 ✅ |
| 8 | pageInsets | `SwiftUI.EdgeInsets` | **0x78** | 0x98 | 32 B | EdgeInsets = 4×CGFloat(8) = 32 ✅ |
| 9 | containsBlockStart | `Swift.Bool` | **0x98** | 0x99 | 1 B | Bool = 1 B（真 1 字节，绝无填充）✅ |
| 10 | beginsWithParagraphContinuation | `Swift.Bool` | **0x99** | 0xa0 | 7 B 槽（1 B 值 + 6 B 填充到 8 对齐） | 下一字段 `Optional<Array<PageRange>>` 为指针级（align 8）故抬到 0xa0 ✅ |
| 11 | preparedPageRanges | `Optional<Array<txt_reader.PageRange>>` | **0xa0** | 0xa8（size 终点） | 8 B | Array 是 8 B 单指针；Optional 靠指针 extra inhabitants 不进位 ✅ |

前 6 项（已见补证 22 §2.3）：`0x00 id:String / 0x10 absoluteStartOffset:Int / 0x18 text:String / 0x28 blockType:BlockType / 0x30 title:String / 0x40 pageTextRange:Optional<_NSRange>`；其中 `0x40→0x58 = 24 B` 与 `_NSRange`(16 B)+Optional 标签(1 B)+对齐(7 B) 自洽。**12/12 偏移 + 168 B size 完全闭合**：`0xa0 + 8 = 0xa8`。

### 结论 5：VWT `+0x50` Flags 逐位对照 Swift ABI（闭合补证 22 §4.3）

**位定义原文**（`/tmp/txtr/r235_MetadataValues.h:222-244`，`class TargetValueWitnessFlags`）：
```cpp
    AlignmentMask =                0x000000FF,
    IsNonPOD =                     0x00010000,
    IsNonInline =                  0x00020000,
    HasSpareBits =                 0x00080000,
    IsNonBitwiseTakable =          0x00100000,
    HasEnumWitnesses =             0x00200000,
    Incomplete =                   0x00400000,
    IsNonCopyable =                0x00800000,
    IsNonBitwiseBorrowable =       0x01000000,
    IsAddressableForDependencies = 0x02000000,
  static constexpr const uint32_t MaxNumExtraInhabitants = 0x7FFFFFFF;
```
取值函数原文（同文件）：`getAlignment() = getAlignmentMask() + 1`、`isInlineStorage() = !(Data & IsNonInline)`、`isPOD() = !(Data & IsNonPOD)`、`isBitwiseTakable() = !(Data & IsNonBitwiseTakable)`、`isCopyable() = !(Data & IsNonCopyable)`、`isAddressableForDependencies() = Data & IsAddressableForDependencies`、`hasEnumWitnesses() = Data & HasEnumWitnesses`、`isIncomplete() = Data & Incomplete`。
VWT 槽位顺序原文（`/tmp/txtr/r235_ValueWitness.def`）：`… size(SIZE) @+0x40、stride(SIZE) @+0x48、flags(UINT) @+0x50、extraInhabitantCount(UINT) @+0x54`；`HasEnumWitnesses` 注释原文：「The HasEnumWitnesses bit is set if the type is an enum type.」，`ExtraInhabitantsMask` 注释：「the number of "extra inhabitants" of the bit representation of the value that do not form valid values of the type」。

**本轮实测 4 个类型的 VWT 读数**（`r243_vwt.py`：由描述符反查 chained-fixup `rebase` 槽 → 静态 metadata → 取 `metadata-8` 的 VWT 指针）：

| 类型 | metadata | VWT | `+0x40` size | `+0x48` stride | `+0x50` flags | `+0x54` extraInh |
|---|---|---|---|---|---|---|
| `txt_reader.ReaderPageMode`（enum，Kind `0x201`） | 0x100b26610 | **0x100b26590** | 1 | 1 | **0x00200000** | 251 (`0xfb`) |
| `txt_reader.BlockType`（enum，Kind `0x201`） | 0x100b26d78 | 0x100b26cf8 | 1 | 1 | **0x00200000** | 254 (`0xfe`) |
| `txt_reader.ReaderPageRenderData`（struct，Kind `0x200`） | 0x100b2daf8 | **0x100b2da90** | 168 (`0xa8`) | 168 (`0xa8`) | **0x02030007** | `0x7fffffff` |
| `txt_reader.ReaderSettings`（struct，Kind `0x200`） | 0x100b26478 | 0x100b26410 | **194 (`0xc2`)** | **200 (`0xc8`)** | **0x02030007** | `0x7fffffff` |

原始字节（`+0x40..+0x58`，各 24 B）：
```
ReaderPageMode VWT 0x100b26590 : 01 00 00 00 00 00 00 00 | 01 00 00 00 00 00 00 00 | 00 00 20 00 | fb 00 00 00
BlockType      VWT 0x100b26cf8 : 01 00 00 00 00 00 00 00 | 01 00 00 00 00 00 00 00 | 00 00 20 00 | fe 00 00 00
RPRD           VWT 0x100b2da90 : a8 00 00 00 00 00 00 00 | a8 00 00 00 00 00 00 00 | 07 00 03 02 | ff ff ff 7f
ReaderSettings VWT 0x100b26410 : c2 00 00 00 00 00 00 00 | c8 00 00 00 00 00 00 00 | 07 00 03 02 | ff ff ff 7f
```

**逐位判读 `0x00200000`（ReaderPageMode / BlockType）**：
- `0x000000FF` 对齐掩码 = `0x00` ⇒ `getAlignment() = 0 + 1 = 1`（1 字节对齐）。
- `IsNonPOD(0x00010000)=0` ⇒ `isPOD()=true`：值可 memcpy、销毁是空操作 —— 与「1 B 纯标签枚举、无引用字段」一致。
- `IsNonInline(0x00020000)=0` ⇒ `isInlineStorage()=true`：可放寄存器/固定缓冲。
- `HasSpareBits(0x00080000)=0`、`IsNonBitwiseTakable(0x00100000)=0` ⇒ bitwise takable。
- **`HasEnumWitnesses(0x00200000)=1`** ⇒ **该 VWT 是枚举 VWT**，`+0x58/+0x60/+0x68` 三个枚举专属 witness（getEnumTag / destructiveProjectEnumData / destructiveInjectEnumTag）存在 —— 与补证 22 §1.4 实测的三个非空指针**互为佐证**、也与 Kind `0x201` 一致。
- `Incomplete(0x00400000)=0`（metadata 已完整）、`IsNonCopyable(0x00800000)=0`（Copyable）、`IsNonBitwiseBorrowable(0x01000000)=0`（bitwise borrowable）、`IsAddressableForDependencies(0x02000000)=0`。
- `extraInhabitantCount`：ReaderPageMode = **251 = 256 − 5**（5 个 case 占 5 个字节值，剩 251 个非法位型）；BlockType = **254 = 256 − 2**（⇒ `txt_reader.BlockType` 有 2 个 case，可作旁证）。两者都与 `Kind=0x201`、numPayloadCases=0 自洽。

**逐位判读 `0x02030007`（ReaderPageRenderData / ReaderSettings）**：
- 对齐掩码 `0x07` ⇒ `getAlignment() = 8`（与字段偏移全为 8 的倍数一致）。
- `IsNonPOD=1` ⇒ 非 POD（含 `String`/`Array` 等需 retain/release 的字段，销毁非空操作）。
- `IsNonInline=1` ⇒ `isInlineStorage()=false`：不能放固定大小缓冲，需间接传递（168 B / 194 B 大结构体，符合 `ValueWitness.def` 注释「the type cannot be represented in a fixed-size buffer」）。
- `HasSpareBits=0`、`IsNonBitwiseTakable=0`（可 bitwise 取用）、`HasEnumWitnesses=0`（结构体，VWT 到 `+0x58` 结束，实测 `+0x58` 为 0 / 下一对象）、`Incomplete=0`、`IsNonCopyable=0`、`IsNonBitwiseBorrowable=0`。
- **`IsAddressableForDependencies=1`**（`0x02000000`）：补证 22 §2.2 未点出这一位；按头文件原文，置位表示该类型值在「产生可能与自身内联存储绑定的依赖生命周期值」时按地址传递。
- `extraInhabitantCount = 0x7fffffff` **恰等于 `MaxNumExtraInhabitants` 常量**（`r235_MetadataValues.h:244`）；但本地头文件只给出常量定义与「bit patterns that do not form valid values」这一句，**没有**对「等于该上限时代表什么」的注释 ⇒ 该值的语义列入 §未证实（补证 22 提出此问，本轮仅把它钉到常量名，未钉到语义）。

**方法学交叉印证**：同一解码器对 4 个类型给出的 `size/stride/align` 与字段偏移向量/枚举 case 数全部自洽（1/1/1 与 168/168/8 与 194/200/8），且 `ReaderPageMode` 与 `BlockType` 两个枚举的 flags 位型完全相同、extraInhabitants 差额正好等于 case 数差 ⇒ 位解释不是巧合。

### 结论 6：`__swift5_proto` 尾部对象的第三类 —— `GenericWitnessTable`（Flags bit17）也已落地

`0x100980c74`（RawRepresentable 一致性 resilient witnesses 之后）12 B 原文：
```
100980c74  00 00 01 00 | 00 00 00 00 | 54 41 23 00
```
按 `r228_Metadata.h:2720-2760` 的 `TargetGenericWitnessTable{ uint16 WitnessTableSizeInWords; uint16 WitnessTablePrivateSizeInWordsAndRequiresInstantiation; Instantiator(compact fn ptr, 4 B); PrivateData(rel ptr, 4 B) }` 解码：
- `WitnessTableSizeInWords = 0x0000`（模板 0 词，witness 表全由 resilient witnesses 组装）；
- `WitnessTablePrivateSizeInWordsAndRequiresInstantiation = 0x0001` ⇒ `getWitnessTablePrivateSizeInWords() = 1>>1 = 0`、`requiresInstantiation() = 1`（该函数注释原文：「Currently, the compiler always sets it when emitting a generic witness table」）；
- `Instantiator` rel = 0 ⇒ 空（`/*nullable*/ true`）；
- `PrivateData` rel = `0x00234154` ⇒ `0x100980c7c + 0x234154 = 0x100bb4dd0`（落在 `__DATA,__bss` `0x100bae9e0..0x100bd8b08`，零填充私有区）。
- 紧随其后的 `0x100980c80` 是下一条一致性记录（Hashable，`79 69 1a 00 …`），说明该尾部对象**长 12 B**、到这里截断 ⇒ 记录边界与位定义完全对齐。

### 结论 7（附加，228 未证实 6 的闭合）：`txt_reader.txt_readerApp` 是 SwiftUI `App` 的 `@main` 类型

- 描述符 `0x1009dc468`：`flags = 0x00010051`（低 5 位 = 17 → Struct）、`Parent → 0x1009d7264`（`txt_reader` 模块）、`Name → "txt_readerApp"`、`Fields` rel=`0xce144` → **FieldDescriptor `0x100aaa5bc`**（`Kind=0, RecSize=12, NumFields=2`）。
- 两条字段记录（`r228_backfill.py 0x100aaa5bc`）：
  | # | 记录地址 | 12 B 原文 | flags | 字段名 | 类型记录 | 解出类型 |
  |---|---|---|---|---|---|---|
  | 0 | 0x100aaa5cc | `02 00 00 00 18 0c f4 ff 9d ed fe ff` | 2(var/`@Environment`) | `_scenePhase` | 0x1009eb1e8 | `«SwiftUI.Environment»y«SwiftUI.ScenePhase»G`；两槽 0x100b1aaa8 / 0x100b1a9c8 = bind `_$s7SwiftUI11EnvironmentVMn` / `_$s7SwiftUI10ScenePhaseOMn` ⇒ **`SwiftUI.Environment<SwiftUI.ScenePhase>`** |
  | 1 | 0x100aaa5d8 | `02 00 00 00 8a f2 f7 ff 9d ed fe ff` | 2 | `_appearance` | 0x100a29866 | 槽 0x100b1a8f0 = bind `_$s7SwiftUI10AppStorageVMn`，后缀 `ySSG` ⇒ **`SwiftUI.AppStorage<Swift.String>`** |
  ⇒ 它就是一个带 `@Environment(\.scenePhase)` 与 `@AppStorage(...) var appearance: String` 的 SwiftUI `App` 结构体（字段名带下划线 = 属性包装器的存储）。
- 静态 metadata `0x100b7fbb0`（`Kind=0x200` Struct，`Description` → 0x1009dc468），VWT `0x100b7fb38`：`size=0 stride=0 flags=0x00400000`（**Incomplete=1**，`extraInhabitants=0`）—— 按 `r235_MetadataValues.h` 的 `isIncomplete()` 注释「its external layout (size, etc.) is meaningless pending completion of the metadata layout」。**事实**：该类型在静态 metadata 里没有布局值；**推断**：SwiftUI `App` 类型从不按值布局使用（只做 `main()` 的元数据参数），故被标 Incomplete。
- **入口证据**：`__TEXT,__swift5_entry`（`0x100ac9518`，8 B）原文 `c4 08 97 ff | 01 00 00 00` → 第 1 字 rel=−6879036 ⇒ **`0x100439ddc`**（在 `r176_fstarts.json` 中，是函数起点），第 2 字 = 1（不是指针）。`0x100439ddc`（19 条指令）：
```
100439dfc  adrp x0, 0x100b7f000 ; add x0, x0, #0xb30   → x0 = 0x100b7fb30（txt_readerApp metadata pattern 区）
100439e04  adrp x2, 0x10098f000 ; add x2, x2, #0x994    → x2 = 0x10098f994（mangled name 记录）
100439e0c  bl   0x100026200                             ; swift_getTypeByMangledNameInContext 型调用
100439e18  bl   0x100973964  ; IMPORT $s7SwiftUI3AppPAAE4mainyyFZ   ← SwiftUI.App.main()
```
⇒ `txt_readerApp` 的 `main` 通过 `SwiftUI.App.main()` 启动，**用途 = App 入口**，构造点就是 `__swift5_entry` 指向的 `0x100439ddc`。

## 更正

| 位置 | 原表述 | 本轮更正（附证据） |
|---|---|---|
| 补证 22 §4.5 / §4.1（`__swift5_proto` 记录布局未定） | 「记录内部字段顺序/尾部对象与假设不符，协议名解析失败」 | **布局已定**：`+0x00 Protocol`(相对**间接**指针，bit0 为间接位) / `+0x04 TypeRef`(相对直指针) / `+0x08 WitnessTablePattern`(可为 0) / `+0x0c Flags(u32)`；尾部 = `HasResilientWitnesses` → `u32 NumWitnesses` + N×8 B `{Requirement, Witness}`、`HasGenericWitnessTable` → 12 B `GenericWitnessTable`。失败根因 = 未处理 Protocol 的 **bit0 间接位**（`0x100980c48 + 0x1a6991` 得奇数 `0x100b275d9`，故 `ctx_info` 解析失败）。修正后 1872/1872 条全解（本报告 §结论 1）。 |
| 补证 22 §2.2 / §1.4「flags = 0x00200000 / 0x02030007」的定性 | 只用了「低 8 位对齐掩码」；`0x02030007` 的 `0x00010000`/`0x00020000` 标注为「**推断** IsNonPOD/IsNonInline」 | 已按 `r235_MetadataValues.h:222-372` **逐位落定**（不再是推断）：`0x00200000 = HasEnumWitnesses`；`0x02030007 = alignMask 0x07 + IsNonPOD + IsNonInline + IsAddressableForDependencies(0x02000000)` ← 这一位补证 22 未提及，属新增位（本报告 §结论 5）。 |
| 补证 21 §3.5「`ReaderSettings`（21 字段，**200 B**）」 | 200 B | **精确值：size = 194 (`0xc2`)、stride = 200 (`0xc8`)**（VWT `0x100b26410`，`+0x40 = c2 00…`、`+0x48 = c8 00…`）。200 是 stride（对齐 8 后的步长），不是 size。 |
| 补证 21 §3.6（`txt_readerApp` 用途未查） | 「推测是 App 入口，未验证」 | 已闭合：SwiftUI `App` + `__swift5_entry → 0x100439ddc → SwiftUI.App.main()`（本报告 §结论 7）。 |
| 补证 22 §2.3 的「`pageMode` 8 B 跨度」口径 | （补证 22 自身已限定为 1 B + 7 B 填充，有效） | 本轮补充反证：`rawValue` **是 `Swift.String`**（16 B），既不是 `Int` 也不是 `UInt8`，所以原跨度更不能当 rawValue 宽度用（本报告 §结论 2）。 |

## 未证实（逐条，均给原因；禁止猜测，故只写可核部分）

1. **小字符串判别半字节为 `0xA`（非历史上的 `0xE`）**：实测 `ReaderPageMode.rawValue` getter 的 5 组立即数，word1 最高字节 = `0xAC`(12 B) / `0xA9`(9 B) = `0xA0 | length`，字节内容与 `__cstring` 的 5 条字面量逐字节相同。**未证实点**：为什么是 `0xA0` 而不是 Swift 旧版 small-string 的 `0xE0`（推断为工具链/stdlib 版本差异，本机无对应 stdlib 源码可核）。**不影响**「rawValue 类型 = String」的结论（该结论由 `SS` mangled name + `_findStringSwitchCase` + 16 B 返回值三路独立证据支持）。
2. **`extraInhabitantCount = 0x7fffffff` 的语义**：只钉到常量名 `MaxNumExtraInhabitants`（`r235_MetadataValues.h:244`）。本地头文件没有「等于该上限代表什么」（推测为「spare bits 多到不可计数」）的任何注释或判定代码，故列为未证实。`ReaderPageMode=251`、`BlockType=254` 这两个「256 − case 数」的精确值不受影响。
3. **`0xFF + 0x07`（716 处）/ `0xFF + 0x09`（135 处）记录指向的函数「名字」**：本轮全量扫描 `__TEXT,__swift5_typeref` 得 0x07 型 716 处（614 个唯一目标，**716/716 都在 `__text` 且都是 `r176_fstarts.json` 的函数起点**）、0x09 型 135 处（**99/135 落在函数起点**，其余 36 处疑为字符串/数据内的同字节序列误命中）。二进制已 strip，目标函数无符号名，**无法给出函数名**（只能给地址，如 0x07 首批 `0x1009ea632→0x100027d88`、`0x1009ea6ee→0x100028f8c`…；0x09 首批 `0x1009ea3ec→0x100018070`、`0x1009ea3f4→0x1000181a8`…）。另：补证 21 §3.4 记 0x09 为 98 处，与本轮 135 处（99 命中函数起点）**不一致**，原因未查（本轮扫描不依赖记录边界，可能多计误命中），列为待核。
4. **228 未证实 3（`$s` 开头 166 条 / `x` 开头 15 条 typeref 记录的全量分类）**：本轮未做（时间用在主攻 4 项 + 附加项）。
5. **`txt_readerApp` 的 VWT 为何是 `Incomplete`（size=stride=0）**：实测如此，原因（是否因 `@main` App 类型不做值布局、抑或 metadata 需运行时完成）未在本二进制里找到判定点。
6. **`Identifiable` 一致性是否源码显式声明**：由「`id` 与 `rawValue` witness 同址 `0x1001dc850`，且该函数返回 16 B String」推出 `ID == Swift.String`（**推断**）；`id` 的关联类型 witness 是 `0x100a145af` → 0x100a145ae 处 `ff 07 a4 4a 61 ff 00 00`（符号引用 0x07，目标 `0x100029054`）这样一个「access function 引用」，不是可直接读出名字的 mangled 串，故「源码里写的是 `var id: String { rawValue }`」这一层未证实（只能证到 ABI 层等价）。

## 下一步建议

1. **`rawValue` 的消费者（业务侧）**：搜 `0x1001dc850` / `0x1001b42a4` 的调用点（`r197_dump2` + `bl` 反查）与 `ReaderPageMode` metadata `0x100b26610` 的引用，把「仿真翻页/覆盖翻页/平移翻页/上下滚动/无效果」这 5 个中文串接到设置界面/翻页状态机的选择逻辑上；这 5 个串也可直接 `rg` 到 `__cstring` 做交叉引用（`0x1009a8833` 等）。
2. **`ReaderSettings` 的 21 字段布局**：用 `r243_vwt.py 0x1009d8e38` 已得 `size=194 / stride=200 / align=8` 与偏移向量前 16 项（`0,8,24,32,40,48,56,64,72,73,74,75,80,96,100,104` — 注意 72/73/74/75 连续 4 个单字节字段，疑似 4 个 Bool/枚举），后 5 项需补读；与补证 21 §3.5 的 21 字段表对齐即可形成「设置模型完整布局」。
3. **`__swift5_proto` 的横向利用**：本轮的 `r243_proto.py all` 已能给出全量 1872 条 (type, protocol) 对，可直接落成「EPUB 相关类型的一致性清单」（例如 `ReaderPageMode` 的 5 条：`Identifiable / CaseIterable / RawRepresentable / Hashable / Equatable`），再逐条取 resilient witness 落地方法地址（如 `allCases` = `0x1001b4350`）。
4. **`BlockType`**：`extraInhabitants = 254` ⇒ 2 个 case；其 `RawRepresentable` 一致性（若有）可用同样流程拿到 raw 类型/取值（本轮未展开）。
5. **`Hv`/`0x09` 记录的函数命名**：可尝试用 `__swift5_typeref` 的记录边界（从 `__swift5_fieldmd` 的 type 引用出发）重建，或对目标函数做「返回 metadata」形态识别（`ret` 前 `adrp/add` 到 metadata），从而给 `0x09` 类记录起名。

## 附：脚本与关键 dump

**新脚本**
- `/tmp/txtr/r243_proto.py`：`__swift5_proto` 解码器（1872 条 4 B 相对指针 → 一致性记录）。核心函数：`entries()`、`relctx(va)`（处理相对指针 bit0 间接位并走 `r171_fixups.pkl` 解析 rebase/bind）、`decode(conf)`（Protocol/TypeRef/WitnessTablePattern/Flags）、`fl_dec(fl)`（ConformanceFlags 位）、`dump_trailing(d)`（ResilientWitnessesHeader + N×8 B witnesses、条件要求、GenericWitnessTable 起点）。子命令：`stat`（flags 分布）、`type <tdesc>`（按类型查一致性，**本轮用它一次命中 ReaderPageMode 的 5 条**）、`at <conf>`、`all`。
- `/tmp/txtr/r243_vwt.py`：由类型描述符反查静态 metadata（chained-fixup rebase 反查 `Description` 字段槽 → `metadata = slot-8`，校验 Kind ∈ {0x200,0x201,0x202}），读 VWT `+0x40/+0x48/+0x50/+0x54` 并按 `TargetValueWitnessFlags` 逐位解码。用法：`python3 r243_vwt.py 0x1009d8f54 0x1009db6b8 0x1009d90fc 0x1009d8e38`。

**ReaderPageMode 的 5 条一致性（`python3 r243_proto.py type 0x1009d8f54` 原生输出，摘首行）**
```
slot=0x100ac36f0 conf=0x100980bd0 flags=0x00030000 proto=indirect (_$ss12IdentifiableMp) tref=0x1009d8f54
slot=0x100ac36f4 conf=0x100980c10 flags=0x00030000 proto=indirect (_$ss12CaseIterableMp) tref=0x1009d8f54
slot=0x100ac36f8 conf=0x100980c48 flags=0x00030000 proto=indirect (_$sSYMp)        tref=0x1009d8f54
slot=0x100ac36fc conf=0x100980c80 flags=0x00030000 proto=indirect (_$sSHMp)        tref=0x1009d8f54
slot=0x100ac3700 conf=0x100980cc0 flags=0x00030000 proto=indirect (_$sSQMp)        tref=0x1009d8f54
```

**关键 dump 1 —— RawRepresentable 一致性记录（0x100980c48）**
```
100980c48  91 69 1a 00 08 83 05 00 00 00 00 00 00 00 03 00
100980c58  03 00 00 00 85 69 1a 00 7f 99 06 00 85 69 1a 00
100980c68  10 36 83 ff 85 69 1a 00 e0 bb 85 ff 00 00 01 00
100980c78  00 00 00 00 54 41 23 00
```

**关键 dump 2 —— rawValue getter（0x1001b42a4，节选）**
```
1001b42b0 ldrb w10, [x20]            ; w10 = 枚举 tag
1001b42d4 cmp  w10, #0x3
...        mov/movk 组出 5 组 16 B 小字符串
1001b42fc..1001b4344  csel 选择链（tag==3 / ==2 / ==0 / >1）
1001b4348 stp  x9, x10, [x8]         ; 16 B String 结果写入 x8 指向的返回槽
```

**关键 dump 3 —— init?(rawValue:)（0x1001b4278）+ 字符串 switch（0x1001cc8e0）**
```
1001b4278 stp x20,x19,[sp,#-0x20]! ; 1001b4288 ldp x8,x1,[x0] ; 1001b4290 bl 0x1001cc8e0 ; 1001b4294 strb w0,[x19]
1001cc91c bl  0x100975c20  ; IMPORT $ss21_findStringSwitchCase5cases6stringSiSays06StaticB0VG_SStF
1001cc92c cmp x20,#0x5 ; 1001cc934 csel x0, x20, x8, lo    ; 0..4 命中 / 5 = 未命中(nil)
```

**关键 dump 4 —— 5 条字面量（`__cstring`）**
```
1009a8833  仿真翻页  e4 bb bf e7 9c 9f e7 bf bb e9 a1 b5 00
1009a8840  覆盖翻页  e8 a6 86 e7 9b 96 e7 bf bb e9 a1 b5 00
1009a884d  平移翻页  e5 b9 b3 e7 a7 bb e7 bf bb e9 a1 b5 00
1009a885a  上下滚动  e4 b8 8a e4 b8 8b e6 bb 9a e5 8a a8 00
1009a8867  无效果    e6 97 a0 e6 95 88 e6 9e 9c 00
```

**关键 dump 5 —— RPRD 字段偏移向量（0x100b2db08，48 B = 12×u32）**
```
0, 16, 24, 40, 48, 64, 88, 104, 120, 152, 153, 160     (0x00,0x10,0x18,0x28,0x30,0x40,0x58,0x68,0x78,0x98,0x99,0xa0)
```
> 提醒（坑）：枚举的静态 metadata（Kind `0x201`）**没有**字段偏移向量，`metadata+0x10` 处是「下一个对象的 VWT 指针（chained fixup）」，勿当成字段偏移读（`r243_vwt.py` 对 `0x1009d8f54`/`0x1009d90fc` 打印出的那串 158320/1048576 即为该误读示例，已确认是 `0x100026a70` 等 fixup 指针）。

- 本轮交互式命令留档：`python3 /tmp/txtr/r243_proto.py stat|type|at`、`python3 /tmp/txtr/r243_vwt.py <desc>…`、`python3 /tmp/txtr/r197_dump2.py 0x1001b42a4 0x1001b4278`、`python3 /tmp/txtr/r197_dump2.py 0x1001cc8e0`、`python3 /tmp/txtr/r197_dump2.py 0x100439ddc`。
