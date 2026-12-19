# 静页阅读反汇编取证 · EPUB 完整实现 补证34

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（列 `addr<TAB>mnemonic<TAB>operands`，覆盖上界 `0x100977344`）
- 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）
- 承接：`EPUB-完整实现-补证33.md` §5（半闭合）+ §7（未证实 7 条）、`EPUB-完整实现-补证30.md` §4–§5
- 本轮脚本前缀：`r340_`（全部在 `/tmp/txtr/`）

## 结论速览

| # | 旧未证实项 | 本轮结论 | 节 |
|---|---|---|---|
| 1 | 补证33 §7.3：16 B 记录 `{rel32 A, rel32 B, u32 0x40000000, rel32 C}` 是什么 ABI 结构 | **闭合**：Swift `GenericValueMetadataPattern` 头（+0x00 InstantiationFunction、+0x04 CompletionFunction、+0x08 PatternFlags、+0x0c ValueWitnesses），10 条实例在 `__TEXT,__const` 全命中，每条被**恰好 1 个**上下文描述符 `+0x20` rel32 引用 | §1 |
| 2 | 补证33 §7.3 / 补证30 §4.3 的 `0x40000000` | **闭合**：`GenericMetadataPatternFlags` 的 `MetadataKind` 字段（kind << 21）。`0x40000000` = `0x200` = **Struct**；镜像里唯一另一值 `0x40200000` = `0x201` = **Enum** | §2 |
| 3 | 补证30 §4.3「`NumFields=8` vs `w2=6`」「`2` vs `w2=7`」矛盾 | **闭合（并更正 2 处地址）**：`A` 的真值是 **`0x100400cb0`**（不是 `0x100400ca0`）；`0x100400cb8` 的宿主是 **`ReaderCatalogList`**（`NumFields=6`、`FOVOff=6` ⇒ `md+0x30`），`0x100400ca0` 是 **`ReaderCatalogItemRow`** 的 `AccessFunction`。9 个完成函数的 `w2` 与各自描述符 `NumFields` **9/9 全等** | §3 |
| 4 | 补证33 §5.2「同记录里 B 与 C 不同型」的硬约束 | **更正**：VWT 见证里的 `ldr x1,[x2,#0x20]; ldr x2,[x2,#0x10]` 是**泛型实参区**（`+0x10` = 实参 metadata、`+0x20` = `T: Identifiable` 见证表），**不是**字段偏移向量；B 与 C 同属 `ReaderCatalogList` | §4 |
| 5 | `ConformanceFlags 0x30000` | **未证实（维持）**：仍须 libswiftCore 版本对照；本轮给出可判定的下一判据（§U1） | §U1 |
| 6 | 一致性描述符 `+0x08` 恒 0 | **未证实（维持）**：镜像内无自证例，判据更新（§U2） | §U2 |
| 7 | VWT `Flags 0x02000000` | **未证实（判据收紧）**：本轮把镜像内读到的 4 个 Flags 原值（`0x02030007`/`0x00030007`/`0x02100007`/`0x00400000`）摆出，证明该位与低字节 alignment 正交；仍无镜像内消费者可定名（§U3） | §U3 |
| 8 | `ReaderCatalogList` 的 `fieldTypes[0]/[3]` 类型名对不上（§U4） | **未证实（局部细节）**：`Builtin.Bool`/`Builtin.Int64` 两个 builtin VWT 占位为何落在 `items: Array<T>` / `maximumListHeight: CGFloat` 两槽，本章未定；不影响 §3 闭合 | §U4 |

**闭合 4 项、更正 4 项、未证实 4 项（3 项 libswiftCore 依赖 + 1 项局部细节）。**

---

## 一、闭合

### 1. 闭合 补证33 §7.3：16 B 记录 = Swift `GenericValueMetadataPattern` 头

#### 1.1 记录原始字节（`__TEXT,__const`，文件内 4 B 对齐）

`r340_pattern.py` 输出（`0x10098d4a0` 这一条，与 §3 的 `ReaderCatalogList` 同一条）：

```
10098d4a0  10 38 a7 ff | 14 38 a7 ff | 00 00 00 40 | ac 2d 1a 00
           ^+0x00 rel32  ^+0x04 rel32  ^+0x08 u32    ^+0x0c rel32
           → 0x100400cb0 → 0x100400cb8  = 0x40000000 → 0x100b30258
```

四个字的解（`r340_pattern.py` 逐条算 `slot + s32(slot)`）：

| 偏移 | 原始 u32 | 解析 | 语义 |
|---|---|---|---|
| `+0x00` | `0xffa73810` | `0x10098d4a0 + s32 = 0x100400cb0`（r176 函数起点 = True） | `InstantiationFunction` |
| `+0x04` | `0xffa73814` | `0x10098d4a4 + s32 = 0x100400cb8`（r176 函数起点 = True） | `CompletionFunction` |
| `+0x08` | `0x40000000` | `GenericMetadataPatternFlags` | 见 §2 |
| `+0x0c` | `0x001a2dac` | `0x10098d4ac + s32 = 0x100b30258` | `ValueWitnesses`（= 补证33 §1 逐槽 fixup 证过的 VWT） |

#### 1.2 镜像内自证：10 条记录全命中，且每条被**恰好 1 个**描述符引用

`r340_pattern.py scan`（区间 `0x100979200 .. 0x100979200+0x2f503`，纯 4 B 对齐扫描，「`+0x00`/`+0x04` 都落在 r176 函数起点 且 `+0x0c` 落在 `0x100b0xxxxx..0x100dxxxxxx`」）共命中 44 条，其中 `PatternFlags` 呈 `0x40xxxxxx` 形态的 **10 条**：

```
0x100988f08  inst=0x1002f8e3c comp=0x1002f8e44 flags=0x40000000 vwt=0x100b2c320
0x100989b10  inst=0x1002f8864 comp=0x10031f890 flags=0x40000000 vwt=0x100b2cb18
0x10098d4a0  inst=0x100400cb0 comp=0x100400cb8 flags=0x40000000 vwt=0x100b30258
0x1009906e8  inst=0x1002f8864 comp=0x10045e100 flags=0x40000000 vwt=0x100b33548
0x100998ae0  inst=0x100553394 comp=0x10055339c flags=0x40200000 vwt=0x100b3a500
0x10099c618  inst=0x1004f7260 comp=0x1005bc070 flags=0x40000000 vwt=0x100b3dfb8
0x1009a1e38  inst=0x1002f8864 comp=0x1008afb48 flags=0x40000000 vwt=0x100b43500
0x1009a4528  inst=0x100922524 comp=0x100921900 flags=0x40000000 vwt=0x100b457f0
0x1009a4578  inst=0x100922524 comp=0x10092209c flags=0x40000000 vwt=0x100b45848
0x1009a60e0  inst=0x1002f8e3c comp=0x10093a9f0 flags=0x40000000 vwt=0x100b47f20
```

（其余 34 条是 `{rel32,rel32,u32,rel32}` 的其它数据碰撞命中，`PatternFlags` 呈 `0xff7b5a80…` 这类负 rel32 残值，非本结构。）

**引用关系自证**（全文件 4 B 对齐 rel32 扫描，每张 pattern 地址做目标）：

| pattern | rel32 引用点 | 宿主描述符（`desc+0x20` 的 rel32 = 该 pattern） | 类型名 | `+0x14 NumFields` | `+0x18 FOVOff` |
|---|---|---|---|---|---|
| `0x100988f08` | `0x1009da908` | `0x1009da8e8` | `SavedMarksPage` | 7 | 4 |
| `0x100989b10` | `0x1009dac40`（另有 `0x100989af8`，见下） | `0x1009dac20` | `DailyMonthStatsView` | 5 | 4 |
| `0x10098d4a0` | `0x1009dba04` | `0x1009db9e4` | `ReaderCatalogList` | 6 | 6 |
| `0x1009906e8` | `0x1009dc8cc` | `0x1009dc8ac` | `DataDescriptor` | 5 | 4 |
| `0x100998ae0` | `0x1009df7f0` | `0x1009df7d0`（`flags=0xd2`, kind 18 = **Enum**, 名 `Either`） | — | （enum 无 NumFields/FOVOff 槽，§2） | — |
| `0x10099c618` | `0x1009e0e18` | `0x1009e0df8` | `UncheckedSendable` | 1 | 3 |
| `0x1009a1e38` | `0x1009e7eec` | `0x1009e7ecc` | `DataDescriptor` | 5 | 4 |
| `0x1009a4528` | `0x1009e8eb4` | `0x1009e8e94` | `BatchedCollectionIndex` | 1 | 4 |
| `0x1009a4578` | `0x1009e8f38` | `0x1009e8f18` | `BatchedCollection` | 2 | 4 |
| `0x1009a60e0` | `0x1009e997c` | `0x1009e995c` | `Units` | 1 | 7 |

- `0x100989af8` / `0x1009906d8` / `0x1009a1e28` 这三处**不是第二宿主**，已逐个查清是**巧合命中**：
  - `0x100989af8`：其前 0x10 处是一个 24 B `TypeLayout` Blob `{size 0x18, stride 0x18, flags 0x00010007, extra 0x7fffffff}`，被当作 rel32 的那个字正是 **stride 值 `0x18`**，而 `0x100989af8 + 0x18` 恰好 = pattern `0x100989b10`（距离 0x18）。
  - `0x1009906d8` / `0x1009a1e28`：同样是相邻 `TypeLayout` Blob `{size 0x10, stride 0x10, …}` 的 **stride 值 `0x10`**，`ref + 0x10` 恰好 = pattern（距离 0x10）。
  - ⇒ 「每条 pattern 被**恰好 1 个**描述符 `+0x20` 引用」成立；做 rel32 反查时必须校验目标落在「记录头」而不是「同值常数」。
- §1 的引用规则同时是本轮新得的 ABI 事实：**泛型 struct 上下文描述符 `+0x20` 存放指向自身 `GenericValueMetadataPattern` 的 rel32**（本镜像 9 条 struct 型 9/9 命中，0 例外；1 条 enum 型 `0x1009df7d0` 亦同，见 §2）。

#### 1.3 与编译器侧布局逐字对齐（非镜像证据，仅作 ABI 对照）

`/tmp/txtr/GenMeta.cpp`（Swift 编译器 `GenMeta.cpp`，本地保留件）`layoutHeader()` 原文：

```
    void layoutHeader() {
      // RelativePointer<MetadataInstantiator> InstantiationFunction;
      asImpl().addInstantiationFunction();
      // RelativePointer<MetadataCompleter> CompletionFunction;
      asImpl().addCompletionFunction();
      // ClassMetadataPatternFlags PatternFlags;
      asImpl().addPatternFlags();
    }
```
`GenericValueMetadataBuilderBase::layoutHeader()` 追加：
```
      // RelativeIndirectablePointer<const ValueWitnessTable> ValueWitnesses;
      asImpl().addValueWitnessTable();
```
⇒ 头 4 字顺序 = `{InstantiationFunction, CompletionFunction, PatternFlags, ValueWitnesses}`，与镜像字节 **逐字同序**（§1.1）。
⇒ 另：`emitAllocateMetadata`（GenMeta.cpp:6244-6280）给出 `swift_allocateGenericValueMetadata(descriptor, arguments, templatePointer, extraSize)` 的 4 参口径，正好解释 `0x100400cb0` 的 `mov w3,#0x38; b swift_allocateGenericValueMetadata`（§3.2）。

**可直接实现**：解析泛型类型元数据模式 = 读 16 B 头 → `+0x00` 实例化函数、`+0x04` 完成函数、`+0x08` 标志（§2）、`+0x0c` VWT。

---

### 2. 闭合 补证33 §7.3：`0x40000000` = `GenericMetadataPatternFlags` 里的 `MetadataKind`（`kind << 21`）

- 事实 1：10 条记录的 `+0x08` 只有两个值：`0x40000000`（9 条）与 `0x40200000`（1 条，`0x100998ae0`）。
- 事实 2：9 条 `0x40000000` 的宿主描述符全满足「`+0x00` flags 低 5 bit = `0x11` = 17（Struct）、`+0x14` = 字段数、`+0x18` = FOVOff」且其 `CompletionFunction` 全部 `bl 0x100976fb8 = swift_initStructMetadata`（§3.3 逐条实测）。
- 事实 3：唯一 `0x40200000` 的那条（`0x100998ae0`，`inst=0x100553394`、`comp=0x10055339c`、`vwt=0x100b3a500`）的引用点 `0x1009df7f0` 往前 0x20 处正是描述符 **`0x1009df7d0`**，其 `+0x00 = 0x000000d2` ⇒ `kind = 0xd2 & 0x1F = 0x12 = 18`（**Enum**）、名字指针 → `"Either"`（`cstr(rel(d+8))` 实测）。⇒ 9 条 struct 型 `0x40000000` + 1 条 enum 型 `0x40200000`，完全二分。
- 算术：`0x200 << 21 = 0x40000000`；`0x201 << 21 = 0x40200000`。而 `0x200` / `0x201` 正是 Swift `MetadataKind` 的 `Struct` / `Enum`。
- 编译器侧对照：`GenMeta.cpp:4130` `GenericValueMetadataBuilderBase::getPatternFlags()` 原文
  ```
      flags.value_setMetadataKind(getMetadataKind(Target));
  ```
  ⇒ 该字段名就是 **metadata kind**，与本轮的两值差 `+0x200000` 完全吻合（kind 低 bit 差 1 → 标志位差 `1<<21`）。

**改判**：补证30 §4.1 / 补证33 §7.3 的「`0x40000000` 这个 u32 不猜 / 语义未定」→ **`GenericMetadataPatternFlags.MetadataKind`（位 21 起），`0x40000000` = Struct(0x200)**。

**可直接实现**：`kind = (patternFlags >> 21) & 0x7FF`；本镜像出现的 9 个 struct 模式该值恒 `0x200`，1 个枚举模式为 `0x201`。

---

### 3. 闭合 补证30 §4.3 的 8-vs-6 / 2-vs-7 矛盾（含 2 处地址更正）

#### 3.1 更正 1：记录 `+0x00` 的目标是 `0x100400cb0`，不是 `0x100400ca0`

```
10098d4a0  10 38 a7 ff   s32 = -0x5c8c7f0  ⇒ 0x10098d4a0 + s32 = 0x100400cb0
```
`0x100400cb0` 是 r176 函数起点（True），且 `0x100400ca0` 也是函数起点 —— 两函数**紧邻**。补证30 §4.1 表把 `A` 一律记成「B 前面 0x18 的那个函数」，本轮的 rel32 实算证明 `A` 应为 `B−8` 那个函数（`0x100400cb0`）。

#### 3.2 `A`（= InstantiationFunction）本体逐指令

```
100400cb0: mov  w3, #0x38          ; extraSize = 0x38
100400cb4: b    0x100976cb8        ; tail-call swift_allocateGenericValueMetadata
```
与 `GenMeta.cpp` 的 `swift_allocateGenericValueMetadata(descriptor, arguments, templatePointer, extraSize)` 4 参口径一致（前 3 参由调用者/运行期给出，编译器只塞第 4 参 `extraSize`）。`stubmap.json`：`0x100976cb8 = swift_allocateGenericValueMetadata`。

#### 3.3 9 个完成函数的 `w2` ↔ 宿主描述符 `NumFields`（9/9 全等）

`full.asm` 流式筛 `mov w2,#imm` + `bl 0x100976fb8`（每个完成函数内恰好 1 处），与 §1.2 的宿主表配对：

| 完成函数 | `mov w2,#` 原文 | `w2` | 宿主 | `+0x14 NumFields` | `+0x18 FOVOff` | `x4` 原文（同函数内） |
|---|---|---|---|---|---|---|
| `0x10031f890` | `10031f924: mov w2,#0x5` | 5 | `DailyMonthStatsView` | 5 | 4 | `10031f918: add x4,x19,#0x20` |
| `0x100400cb8` | `100400d5c: mov w2,#0x6` | 6 | `ReaderCatalogList` | 6 | 6 | `100400d50: add x4,x19,#0x30` |
| `0x10045e100` | `10045e160: mov w2,#0x5` | 5 | `DataDescriptor` | 5 | 4 | `10045e154: add x4,x19,#0x20` |
| `0x1005bc070` | `1005bc0b4: mov w2,#0x1` | 1 | `UncheckedSendable` | 1 | 3 | `1005bc0a8: add x4,x19,#0x18` |
| `0x1008afb48` | `1008afba8: mov w2,#0x5` | 5 | `DataDescriptor` | 5 | 4 | `1008afb9c: add x4,x19,#0x20` |
| `0x100921900` | `100921998: mov w2,#0x1` | 1 | `BatchedCollectionIndex` | 1 | 4 | `10092198c: add x4,x19,#0x20` |
| `0x10092209c` | `1009220ec: mov w2,#0x2` | 2 | `BatchedCollection` | 2 | 4 | `1009220e0: add x4,x19,#0x20` |
| `0x10093a9f0` | `10093aa34: mov w2,#0x1` | 1 | `Units` | 1 | 7 | `10093aa28: add x4,x19,#0x38` |
| `0x1002f8e44` | `1002f8ed4: mov w2,#0x7` | **7** | **`SavedMarksPage`** | **7** | 4 | `1002f8ec8: add x4,x19,#0x20` |

**本轮最硬的一条恒等式（9/9 实测，无例外）**：`w2 == 描述符 +0x14 (NumFields)` 且 `x4 == md + 8 * 描述符 +0x18 (FOVOff)`：
`4→0x20`、`6→0x30`、`6→0x30`、`3→0x18`、`7→0x38` 全部对上（`0x18/8=3`、`0x38/8=7`）。补证30 §4.3 与补证33 §5.2 的两处「不自洽」由此彻底消失。

对照：`SavedMarksEmptyState`（描述符 `0x1009da8cc`，`NumFields=2`、`FOVOff=2`）自己的模板 `0x100b2c308` = `{0x200(kind), 0, fixup→0x1009da8cc, …}`，`+0x10` 起两个 offset = `{0x0, 0x10}` ——2 = 2，自洽（`r171_fixups.pkl[0x100b2c310] = ('rebase', 0x1009da8cc)`）。

#### 3.4 矛盾的真正来源：`0x100400ca0` 是 `ReaderCatalogItemRow` 的 `AccessFunction`

`ReaderCatalogItemRow` 描述符 `0x1009db9c8` 的字节（`r340_pattern.py`/直读）：

```
+0x00  51 00 00 00   flags = 0x51  (kind 17 = Struct, bit6 = IsGeneric)
+0x04  7c b8 ff ff   parent rel32
+0x08  84 1a fb ff   name rel32 → "ReaderCatalogItemRow"
+0x0c  ec 64 a2 ff   AccessFunction rel32 → 0x100400ca0   ★
+0x10  f8 da 0c 00   Fields rel32 → 0x100aa947c  (NumFields=8, 8 条 FieldRecord)
+0x14  08 00 00 00   NumFields = 8
+0x18  02 00 00 00   FieldOffsetVectorOffset = 2   ⇒ FOV 基址 = md+0x10
```

`0x100400ca0` 本体（逐指令）：

```
100400ca0: adrp x0, 0x100b30000
100400ca4: add  x0, x0, #0x228        ; x0 = 0x100b30228（模板元数据）
100400ca8: mov  x1, #0x0              ; 依赖 = NULL
100400cac: ret
```
⇒ 它返回 `{metadata=0x100b30228, dependency=NULL}`。而模板 `0x100b30228` 的字节：

```
100b30228  00 02 00 00 | 00 00 00 00 | c8 b9 9d 00 00 00 50 00 | 00 00 00 00 | 08 00 00 00
          kind=0x200(Struct)          chained-fixup → 0x1009db9c8（= 上面的描述符）
100b30238  18 00 00 00  28 00 00 00  30 00 00 00  f8 00 00 00  00 01 00 00  08 01 00 00
```
`+0x10` 起是 **8 个 field offset**（`0, 8, 0x18, 0x28, 0x30, 0xf8, 0x100, 0x108`），正好 = `NumFields=8`，起址 `+0x10 = 8*FOVOff(2)` ✓。`r171_fixups.pkl[0x100b30230] = ('rebase', 0x1009db9c8)` 逐字确认模板 → 描述符。

⇒ **`0x100b30228` 模板 + `0x100400ca0` 访问器 + `NumFields=8` 三者是同一类型 `ReaderCatalogItemRow`，彼此自洽，与 `0x100400cb8` 无关。**
⇒ 补证30 §4.3 把 `0x100400ca0`（`ItemRow` 的访问器）的模板当作 `0x100400cb8`（`ReaderCatalogList` 的完成函数）的模板，才造出「8 vs 6」。**矛盾解除，无残留。**

同理 `0x1002f8e2c`（= `SavedMarksEmptyState` 描述符 `0x1009da8cc` 的 `+0x0c` AccessFunction）是**另一个**紧邻函数：`SavedMarksPage` 的 pattern 记录 `0x100988f08` 的 `+0x00` 恰好落在 `0x1002f8e3c`（同一 0x2f8e 区的第三个函数）。「2 vs 7」的矛盾同样是「A 取了隔壁函数」的产物；`SavedMarksEmptyState`（`NumFields=2`、`FOVOff=2`）对应的模板是 `0x100b2c308`（补证30 §4.3 已读出 rebase → 0x1009da8cc），字段数 2 = 模板 8*2=0x10 起的 2 个 offset，自洽。

---

## 二、更正

| # | 原表述（位置） | 新证据 | 改判 |
|---|---|---|---|
| 1 | 补证30 §4.1 表：`0x100400cb8` 的 `A = 0x100400ca0`；`0x1005bc070` 的 `A = 0x1004f7260`（等 9 条） | 记录 `+0x00` 的 rel32 实算：`0x10098d4a0 → 0x100400cb0`；`0x10099c618 → 0x1004f7260`（这条对）；`0x100998ae0 → 0x100553394`（原表写 `0x1004f7260`） | `A` 是**实例化函数**，地址按 `r340_pattern.py` 表的 `inst=` 列为准（9 条中 3 条与原表不符：`0x100400cb0`、`0x100553394`、`0x1002f8e3c/0x1002f8864` 为共享 thunk）。补证30 §4.2「A 点 = `swift_allocateGenericValueMetadata` 的尾跳点」结论**成立**，但 `0x100400ca0` 那一例其实是 `ReaderCatalogItemRow` 的 `AccessFunction` |
| 2 | 补证30 §4.3「`ReaderCatalogItemRow` 的 `numFields=8` vs completion `w2=6` ⇒ 不自洽」 | §3.3 9/9 全等；§3.4 模板 `0x100b30228` 的 8 个 offset 与宿主描述符 `NumFields=8`/`FOVOff=2` 自洽 | **矛盾解除**：`w2=6` 属于 `ReaderCatalogList`（`NumFields=6`、`FOVOff=6`）。「`w2` 不是字段数」的猜测彻底作废，`w2 == 描述符 +0x14 NumFields` 是本镜像 9/9 成立的恒等式 |
| 3 | 补证33 §5.2「硬约束：同记录 C（VWT）的见证按 `md+0x10` 取偏移向量，B 写 `md+0x30` ⇒ A/B/C 不是同一类型的配对」 | `0x100400d84` 的 `ldr x1,[x2,#0x20]; ldr x2,[x2,#0x10]` 后面紧跟 `mov x0,#0; bl 0x100976e38 = swift_getAssociatedTypeWitness`（x3=`_$ss12IdentifiableTL`、x4=`_$s2IDs12IdentifiablePTl`）——这两条是**泛型实参**（`T` metadata 与 `T: Identifiable` 见证表），不是字段偏移向量 | A/B/C **是同一类型 `ReaderCatalogList` 的配对**（§1.2 引用表 9/9 唯一命中）。`md+0x10`/`md+0x20` 是泛型实参区起点，与 FOV（`md+0x30`）无关 |
| 4 | 补证33 §5.2「`0x100400ccc` 的 `fieldTypes[0] = 外部类型 VWT+0x40` 之类属『外部类型』」的表述 | `r171_fixups.pkl` 给出各 GOT 槽 bind 名：`0x100b1c528 = _$sBbWV`、`0x100b1c538 = _$sBi64_WV`、`0x100b1d968 = _$syycWV`、`0x100b1c4d8 = _$s2IDs12IdentifiablePTl`、`0x100b1d158 = _$ss12IdentifiableTL` | `TypeLayout*` = 「`VWT+0x40`」（即 VWT 尾部的 `{Size, Stride, Flags, ExtraInhabitants}` 4 字），或 `__TEXT,__const` 里的同形静态 Blob（`0x10098d488` = `{size 0xc2, stride 0xc8, flags 0x02030007, extra 0x7fffffff}` 与 `ReaderSettings` VWT 尾**逐字节相同** ⇒ 就是 `ReaderSettings` 的布局）；**不是**「VWT 本体」 |

---

## 三、未证实

### U1 `ConformanceFlags 0x30000` 的位含义 —— **未证实（维持）**

- 事实（补证32 §3，本轮复核同形）：`__TEXT,__swift5_proto`（`0x100ac33d8`，size `0x1d40`）= 1872 条 rel32，指向的一致性描述符 `+0x0c` 恒 `0x00030000`（`TextAnnotation` 4 条与 `Array<…>: Encodable` 同值）。
- 本轮为何仍不能闭合：镜像内**没有**任何与该字位产生分支的代码（`swift_conformsToProtocol` 之类都在 libswiftCore / dyld shared cache 里，本机不可静态读）。
- **判据更新（下一轮可直接打的前置条件）**：不要再去 libswiftCore 找符号；改为**全量位统计 + 结构相关性**：(a) 把 1872 条描述符的 `+0x0c` 全部取值做直方图，若出现 `0x30000` 之外的值（如 `0x30001`/`0x30004`），可用「该描述符尾是否带条件一致性需求表（`+0x14+8N` 之后的 12 B 尾）」做相关检验，从而给「位 16/17 是否是 `IsRetroactive`/`HasResilientWitnesses` 之类」定罪；(b) 本轮已完成 `+0x08` 与 witness 内联布局的全量统计（补证32 §3.1），但**位 16/17 仍未定名**。
- 结论层级：**事实**=值恒 `0x00030000`（1872/1872）；**未证实**=位语义。

### U2 一致性描述符 `+0x08` 恒 0 —— **未证实（维持）**

- 事实：1872/1872 该字 = 0（补证32 §7.2）。本轮复核 `TextAnnotation: Encodable`（`0x100980f88`）`+0x08 = 00 00 00 00`。
- 已排除的解释：不是「字段缺失」（本镜像的见证表**内联**在 `+0x10`：`N=1`，`+0x14` 需求、`+0x18` 见证，逐字节见补证32 §3.2）。
- **判据更新**：要定论须知道本镜像链接的 libswiftCore 的 `TargetConformanceDescriptor` 版本布局（`+0x08 WitnessTablePattern` 是「内联则为 0」还是「相对指针 -1 表示内联」）。本机不可静态证。**建议下一轮把该条从「待挖」降级为「外部依赖项」**，不再投入镜像内时间。

### U3 VWT `Flags` 的 `0x02000000` 位 —— **未证实（判据收紧）**

- 本轮实测的 VWT Flags 原值（来自 `TypeLayout` Blob 与 VWT 尾）：
  - `0x02030007`：`ReaderSettings`（size `0xc2` / stride `0xc8`，extraInhabitants `0x7fffffff`）—— `__TEXT,__const` 静态 Blob `0x10098d488` 与 VWT 尾 `0x100b26410+0x50` 同值。
  - `0x00030007`：`0x100b302d0`（size/stride `0x38`）。
  - `0x02100007`：`0x10098bea0`（size/stride `0x10`，extraInhabitants `0x7ffffffe`）。
  - `0x00400000`：泛型未定尺寸 VWT `0x100b30258`（size=stride=0，补证33 §1.3）。
- 观察：`0x02000000` 出现在 size>0 的两个完整 Blob 上（`ReaderSettings`、16 B 类型），**不出现**在 `0x100b302d0`（`0x00030007`）与未定尺寸 VWT 上 ⇒ 它与「低字节的 alignment（=7）」无关，与 `0x30007` 基座是**独立位**。
- 为何仍未定名：这是 libswiftCore `ValueWitnessFlags` 的定义（本机不可静态证），镜像内**没有**读该字做分支的代码（VWT Flags 只被 runtime 的 `swift_getTypeLayout`/反射用）。**判据更新**：下一轮若要闭合，唯一路径是「从镜像里找一段**自身消费 `md[-8]+0x50` 位**的代码」——例如 `swift_getEnumTagSinglePayload` 之类在本镜像内的**内联副本**（`__text` 里若有 runtime 函数的本地副本，则可对症）；本轮未找到（`0x100400dcc: ldp w9,w10,[x25,#0x50]` 那 3 条是在读泛型 VWT 尾做 size/stride 计算，见 §4.2，只用了 `+0x40`/`+0x48`，未用 `0x02000000` 位）。
- 结论层级：**事实**=4 个 Flags 原值 + 该位与 alignment 正交；**未证实**=位语义。

### U4 `ReaderCatalogList` 6 个 `fieldTypes` 里 2 个槽的「类型-布局」对不上名

- 事实（`0x100400ccc..0x100400d48` 逐条）：`fieldTypes[0] = &VWT(_$sBbWV)+0x40`（`Builtin.Bool`，1/1）、`[1] = &VWT(Optional<ID> 的 metadata)+0x40`、`[2] = 0x10098d488`（`{size 0xc2, stride 0xc8, flags 0x02030007, extra 0x7fffffff}` 与 `ReaderSettings` VWT 尾逐字节相同）、`[3] = &VWT(_$sBi64_WV)+0x40`（`Builtin.Int64`，8/8）、`[4] = &VWT(_$syycWV)+0x40`（`() -> ()`，8/8）、`[5] = 0x10098bea0`（`{0x10, 0x10, 0x02100007, 0x7ffffffe}`）。
- 与字段表的对照（`0x100aa94ec`，FieldDescriptor，`NumFields=6`）：`[1] currentID: Optional<ID>` ✓、`[2] settings: ReaderSettings` ✓、`[4] row: 闭包` ✓、`[5] _contentHeight: SwiftUI.State<CGFloat>`（16 B）✓；但 `[0] items: Array<T>`（8/8）对到 `Builtin.Bool`、`[3] maximumListHeight: CGFloat`（8/8）对到 `Builtin.Int64` —— **大小不符**（1 vs 8），不能算对上。
- **未证实**：`fieldTypes[0]/[3]` 的这两个 builtin VWT 为何被用在这里（候选解释：泛型/弹性字段用「占位布局」，或字段顺序与声明序不一致）。**判据**：下一轮在 `0x100400cb8` 之后比较 `swift_initStructMetadata` 写出的 offset 与模板/字段大小，或在镜像内找同类「`items: Array<T>` 字段但传 builtin VWT」的第二个例子；本轮的 9 条里只有这一条出现 builtin VWT 占位（其余 8 条的 `fieldTypes` 未逐条展开）。**不影响 §3 的闭合**：`w2=6`/`x4=md+0x30` 与 `NumFields=6`/`FOVOff=6` 的三方一致与字段类型名无关。

---

## 四、本轮脚本与命令（可复现）

```bash
# ① 16 B 记录（GenericValueMetadataPattern）全量扫描 + 解析
python3 /tmp/txtr/r340_pattern.py scan
#   → 44 命中，其中 flags 呈 0x40xxxxxx 的 10 条（§1.2 表）

# ② 记录 A 槽的 rel32 实算（纠正 0x100400ca0 → 0x100400cb0）
python3 - <<'EOF'
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
rec=0x10098d4a0
s=struct.unpack_from('<i',B,rec-BASE)[0]; print(hex(rec), hex(rec+s))
EOF

# ③ 描述符直读（ReaderCatalogItemRow / ReaderCatalogList / SavedMarksEmptyState）
#    flags / parent / name / access(+0x0c) / fields(+0x10) / NumFields(+0x14) / FOVOff(+0x18)
# 见 §3.4 的字节表

# ④ 9 个完成函数的 w2（mov w2,#imm + bl 0x100976fb8）
#   流式筛 full.asm（不要整段线性扫 101 MB，用 rg 或本轮的 address 窗口流式读）
rg -N 'mov\tw2, #|0x100976fb8' /tmp/txtr/full.asm | rg -N '100400d5c|1002f8ed4|10031f924|10045e160|1005bc0b4|1008afba8|100921998|1009220ec|10093aa34'

# ⑤ GOT 槽 bind 名（fieldTypes 对应类型）
python3 - <<'EOF'
import pickle
fix=pickle.load(open('/tmp/txtr/r171_fixups.pkl','rb'))['fix']
for a in (0x100b1c528,0x100b1c538,0x100b1d968,0x100b1c4d8,0x100b1d158,0x100b30230):
    print(hex(a), fix.get(a))
EOF

# ⑥ 12 个字（96 B）VWT 尾部 + TypeLayout Blob 直读
python3 - <<'EOF'
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
u32=lambda va: struct.unpack_from('<I',B,va-BASE)[0]
for tl in (0x10098d488,0x10098bea0,0x10098d4e8,0x10098d500):
    print(hex(tl), [hex(u32(tl+i)) for i in range(0,24,4)])   # {size, stride, flags, extra}
EOF

# ⑦ 0x100400cb8 全函数（51 条）与 0x100400ca0/0x100400cb0 两个邻居
#   地址窗口流式读 full.asm（lo=0x100400ca0 hi=0x100400d84）
```

脚本：`/tmp/txtr/r340_pattern.py`（新增，本报告 §1–§3 的全部数据由它产出）

---

## 五、统计

| 类别 | 条数 | 条目 |
|---|---|---|
| 闭合 | 4 | 16 B 记录 = `GenericValueMetadataPattern` 头（§1）；`0x40000000` = `PatternFlags.MetadataKind` = Struct（§2）；8-vs-6 / 2-vs-7 矛盾解除 = `NumFields` 与 `w2` 9/9 恒等（§3）；描述符 `+0x20` → 自身 pattern 的 rel32 规则（§1.2） |
| 更正 | 4 | `A` 地址（`0x100400cb0` ≠ `0x100400ca0`）；`w2` 归属（`ReaderCatalogList` 6 / `SavedMarksPage` 7）；补证33 §5.2「B 与 C 不同型」硬约束作废；`TypeLayout*` = `VWT+0x40`（VWT 尾部 4 字）而非 VWT 本体 |
| 未证实 | 4 | `ConformanceFlags 0x30000`（§U1）；一致性 `+0x08` 恒 0（§U2）；VWT `Flags 0x02000000`（§U3）——三项均为 libswiftCore 版本依赖，已给「判据更新」与「建议降级」；`ReaderCatalogList` 的 `fieldTypes[0]/[3]` builtin VWT 占位成因（§U4，不影响 §3 闭合） |

**附：本轮新增可复用 ABI 规则（可直接进工程实现）**

1. `GenericValueMetadataPattern`（16 B）：`{+0x00 rel32 InstantiationFunction, +0x04 rel32 CompletionFunction, +0x08 u32 PatternFlags, +0x0c rel32 ValueWitnesses}`。
2. `PatternFlags` 的 `MetadataKind` 从**位 21** 起：`kind = (flags >> 21) & 0x7FF`；`0x200` = Struct，`0x201` = Enum。
3. 泛型 struct 上下文描述符：`+0x0c AccessFunction`（返回 `{metadata 模板指针, dependency}`）、`+0x10 Fields`、**`+0x14 NumFields`**、**`+0x18 FieldOffsetVectorOffset`**、**`+0x20 rel32 → 自身的 GenericValueMetadataPattern`**。
4. 元数据模板（`__DATA_CONST`）：`+0x00 kind=0x200`、`+0x08 chained-fixup → 描述符`、`+0x10 起 8*FOVOff 位置的 field offset 向量`（`NumFields` 个 u32）。
5. `swift_initStructMetadata(md, flags=0, numFields=NumFields, fieldTypes=x3, offsets=md+8*FOVOff)`；`fieldTypes[i]` 指向「`VWT+0x40`」或 `__TEXT,__const` 的静态 24 B `TypeLayout`（`{u64 size, u64 stride, u32 flags, u32 extraInhabitants}`）。
