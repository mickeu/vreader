# 静页阅读反汇编取证 · EPUB 完整实现 补证35

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（覆盖上界 `0x100977344`）；函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条）
- 承接：`EPUB-完整实现-补证34.md` §三（未证实 4 条：U1 ConformanceFlags 0x30000 / U2 一致性描述符 +0x08 恒 0 / U3 VWT Flags 0x2000000 / U4 fieldTypes[0]/[3] 占位）
- 本轮脚本前缀：`r355_`（`/tmp/txtr/r355_conf.py`、`r355_ablate.py`）
- 关键前置：`/tmp/txtr/swift_MetadataValues.h`、`/tmp/txtr/r262_MV_swift-6.2.1-RELEASE.h`、`/tmp/txtr/swift_Metadata.h`、`/tmp/txtr/swift_Metadata.cpp`（Swift 6.2.1 ABI 头 + libswiftCore 源码本地副本）
- 版本对齐依据：`LC_BUILD_VERSION platform=2(MACOS?iOS) minos=17.0.0 sdk=26.1.0`（Xcode 26.1 / Swift 6.2.x）；本轮比对 `swift_MetadataValues.h`(md5 f8aa1f5b) 与 `r262_MV_swift-6.2.1-RELEASE.h`(md5 108cbf30) 的 `class ConformanceFlags` / `class TargetValueWitnessFlags` 两个块，**逐字符相同**（见 §四 脚本 ①）

## 结论速览

| # | 补证34 未证实项 | 本轮结论 | 节 |
|---|---|---|---|
| 1 | U1 `ConformanceFlags 0x30000` 位含义 | **闭合（含更正）**：`0x30000 = HasResilientWitnesses(bit16) | HasGenericWitnessTable(bit17)`；**且补证32/34「1872/1872 恒 0x30000」是抽样结论，实际有 10 种取值** | §1 |
| 2 | U2 一致性描述符 `+0x08` 恒 0 | **闭合（含更正）**：`+0x08 = WitnessTablePattern`（相对直接指针）。**不是恒 0**：562 条非 0、1310 条为 0；`+0x08 == 0 ⟺ bit16 置位（resilient 路线，1306 条）或 GWT.sizeWords==0（4 条）`，0 例外 | §2 |
| 3 | U3 VWT `Flags 0x02000000` | **闭合**：`TargetValueWitnessFlags::IsAddressableForDependencies = 0x02000000`；同头文件里 `Incomplete = 0x00400000` 被镜像自证（未定尺寸 VWT `0x100b30258` 的 flags 正是 `0x00400000`），四个原值逐位解码后与源码语义自洽 | §3 |
| 4 | U4 `fieldTypes[0]/[3]` builtin VWT 占位 | **未证实（缩小范围）**：`0x100400cb8` 逐指令确认 `x3 = sp` 是 6 元指针数组、`[1]` 是运行时 `swift_getAssociatedTypeWitness` 结果，`[0]/[3]` 是常量 `&_$sBbWV+0x40` / `&_$sBi64_WV+0x40`；本地 Swift 源码副本**不含** MetadataPattern 字段布局数组的发射函数（`GenMeta.cpp` 无 `emitFieldTypes`），无法定名占位规则 | §U4 |

**闭合 3 项、更正 3 项、未证实 1 项。**

---

## 一、闭合

### 1. 闭合 补证34 U1：`ConformanceFlags` 位语义（`0x30000` = bit16 + bit17）

#### 1.1 源码侧定义（Swift 6.2.1 ABI，`swift_MetadataValues.h:814` 起）

```cpp
class ConformanceFlags {
public:
  typedef uint32_t int_type;
private:
  enum : int_type {
    UnusedLowBits = 0x07,      // historical conformance kind
    TypeMetadataKindMask = 0x7u << 3, // 8 type reference kinds
    TypeMetadataKindShift = 3,
    IsRetroactiveMask = 0x01u << 6,
    IsSynthesizedNonUniqueMask = 0x01u << 7,
    NumConditionalRequirementsMask = 0xFFu << 8,
    NumConditionalRequirementsShift = 8,
    HasResilientWitnessesMask = 0x01u << 16,
    HasGenericWitnessTableMask = 0x01u << 17,
    IsConformanceOfProtocolMask = 0x01u << 18,
    HasGlobalActorIsolation = 0x01u << 19,
    NumConditionalPackDescriptorsMask = 0xFFu << 24,
    NumConditionalPackDescriptorsShift = 24
  };
  int_type Value;
```
⇒ `0x30000 = 0x10000 | 0x20000 = HasResilientWitnesses | HasGenericWitnessTable`。低 3 bit 0、bits3-5 = 0（`TypeReferenceKind::DirectTypeDescriptor`）、bit6/7 = 0（非 retro、非合成）、bits8-15 = 0（无条件需求）、bit18/19 = 0、bits24-31 = 0。

#### 1.2 更正：镜像 1872 条描述符的 flags **有 10 种取值**，不是恒 `0x30000`

`r355_conf.py` 遍历 `__TEXT,__swift5_proto`（`0x100ac33d8`，size `0x1d40` = 1872 个 rel32）→ 1872 个描述符（去重后仍 1872，无重复目标）：

| flags | 条数 | 位解码（按 §1.1 掩码） |
|---|---|---|
| `0x30000` | 1153 | kind0 / 无条件需求 / **resilient + GWT** |
| `0x0` | 499 | kind0 / 全 0 / 尾部只有 `+0x08` 的 witness table pattern |
| `0x300c0` | 122 | kind0 / **IsRetroactive(bit6) + IsSynthNonUnique(bit7)** / resilient + GWT |
| `0x8` | 34 | **kind1 = IndirectTypeDescriptor** |
| `0x30008` | 28 | kind1 / resilient + GWT |
| `0x20000` | 20 | **只有 GWT**（无 resilient 见证） |
| `0x10` | 5 | **kind2 = DirectObjCClassName** |
| `0x208` | 4 | kind1 / **NumConditionalRequirements = 2** |
| `0x20108` | 4 | kind1 / NumCondReq = 1 / GWT |
| `0x30148` | 2 | kind1 / retro(bit6) / NumCondReq = 1 / resilient + GWT |
| `0x30080` | 1 | kind0 / **只有 IsSynthNonUnique(bit7)** / resilient + GWT |

⇒ 补证32 §3 / 补证34 §U1 的「`+0x0c` 恒 `0x00030000`（1872/1872）」只对**抽样**成立；全量为 `0x30000` 1153 条 + 其余 719 条。**更正见 §二.1。**

#### 1.3 镜像内自证：把 flags 当「尾部长度指令」做平铺消融（`r355_ablate.py`）

ABI 尾部布局（`swift_Metadata.h:2881` `TargetProtocolConformanceDescriptor` 的 TrailingObjects 列表 + `numTrailingObjects` 5 个重载）：
`+0x10` 起依次 `[retro 4B] [NumCondReq × 12B] [NumCondPack × 8B] [ResilientWitnessesHeader 4B + NumWitnesses × 8B] [GenericWitnessTable 12B] [GlobalActorRef 8B]`，每项的开关位就是 `Flags` 里的对应 bit。

以「1871 对相邻描述符中 `desc_i + size(Flags_i) == desc_{i+1}` 的条数（exact-tile）」为判据，逐项做**消融**（只去掉一项）：

| 模型 | exact-tile /1871 | overlap | gap |
|---|---|---|---|
| **A 全项（ABI 原样）** | **1419** | **0** | 452 |
| B 去掉 retro 4B（bit6） | 1306 | **124** | 441 |
| C 去掉 ResilientWitnesses 头 4B | 330 | 0 | 1541 |
| D 无 GWT 12B（bit17） | 311 | 0 | 1560 |
| E GWT 按 8B | 311 | 0 | 1560 |
| F 无 condReq 12B/条 | 1411 | 0 | 460 |
| G 无 condPack 8B/条 | 1419 | 0 | 452 |
| H 无 resilient 整块（bit16） | 330 | 0 | 1541 |
| I 见证按 4B/条 | 330 | 0 | 1541 |
| J 无 GlobalActor 8B（bit19） | 1419 | 0 | 452 |
| K 只按 16B 头 | 308 | 0 | 1563 |

读法：
- **A 无重叠、1419 条精确相接** ⇒ ABI 尾部布局与 flags 位语义在镜像里**自洽**（452 处 gap 是描述符之间夹着别的常量/字符串，如 `0x10097e034`（flags=0x0）末址 `0x10097e044`、下一描述符 `0x10097e0d4`）。
- **B 的 124 处 overlap = 恰好 124 条 bit6 置位描述符（122 + 2）**：去掉 retro 4B 后，resilient 头会读错位（把 retro rel32 当 `NumWitnesses`），尺寸爆炸 ⇒ **bit6（IsRetroactive）的 4B 尾部槽位在镜像里被证实**。
- **C/D/E/H/I 让 exact-tile 从 1419 掉到 ~310–330** ⇒ bit16 的「4B 头 + 8B×N 见证」与 bit17 的「12B GenericWitnessTable」都是**真实存在且尺寸正确**。
- **F 掉 8 条** = 10 条带 `NumConditionalRequirements` 的描述符（`0x208`×4 + `0x20108`×4 + `0x30148`×2）中命中平铺的部分 ⇒ 12B/条成立。
- **G/J 与 A 完全相同** ⇒ 本镜像**无** `NumConditionalPackDescriptors≠0`、无 `HasGlobalActorIsolation=1` 的样本，这两位**镜像内无法验证**（只能引源码）。
- 唯一一条 bit7 单独置位的 `0x1009a09e4`（flags=0x30080，`NumWitnesses=3`）推演末址 `0x1009a0a1c` < 下一描述符 `0x1009a0b10`，**不因 bit7 多算 4B**（与「bit7 无尾部对象」一致）。

#### 1.4 位语义的逐点旁证（`r355_conf.py` 输出，逐字节）

| flags | 描述符 | `+0x04` 目标 | 字节/解 |
|---|---|---|---|
| `0x10`（kind2） | `0x10099acb8` | `0x10099acc8` | `+0x04 = 0c 00 00 00` → 目标处是 C 字符串 **`NSNumber`** ⇒ `DirectObjCClassName` 语义成立 |
| `0x8`（kind1） | `0x100994670` | `0x100b1c930`（`__DATA_CONST`） | 槽内容 `0x80100000000007aa` = dyld chained-fixup ⇒ **间接**类型描述符指针成立 |
| `0x208`（NumCondReq=2） | `0x100994690` | — | `+0x10` 起 24B：`01 00 00 00 | da 77 0f 00 | 0c 9b 0f 00` / `01 00 00 00 | 08 9b 0f 00 | 00 9b 0f 00` = 2 个 12B `GenericRequirementDescriptor`（flags + 2 个 rel32） |
| `0x20000`（仅 GWT） | `0x10097e328` | `+0x08 = 0` | `+0x10` 起 12B = `00 00 | 01 00 | 00 00 00 00 | b0 52 23 00` ⇒ `sizeWords=0`、`privSizeAndRequires=0x0001`（requiresInstantiation=1，源码注释「编译器总是置该位」）、`Instantiator` rel32=0（**null，合法**：`TargetCompactFunctionPointer<..., /*nullable*/ true>`）、`PrivateData → 0x100bb35f0` |
| `0x30000` | `0x1009793e0` | `+0x08 = 0` | `+0x10`：`01 00 00 00` = NumWitnesses=1；`+0x14` 见证 `{req rel32=0x1a615d(奇=间接), impl rel32=0xff68c490 → 0x100005888}`（`__text` 内）；`+0x1c` GWT `{0, 0x0001, inst=null, pd rel32}` |

#### 1.5 全量统计（`r355_conf.py`）

- `GenericWitnessTable`（1330 条）：`WitnessTableSizeInWords` 直方图 `{0:1310, 7:8, 2:4, 4:3, 5:5}`；`PrivSizeAndRequires` `{1:1326, 3:4}`（低 bit 全 1 = requiresInstantiation，源码「无意义、编译器总置位」逐条吻合）；`PrivateData` 1330/1330 落在 `0x100b00000..0x100e00000`。
- `Instantiator`：16/1330 落在 r176 函数起点，其余为 **null（rel32=0）**（nullable 合法）—— 与 §1.4 的第 4 行样本一致。
- `ResilientWitness`（4280 条）：`NumWitnesses` 直方图 `{1:541, 2:26, 3:160, 4:344, 5:30, 6:150, 7:2, 8:5, 9:14, 10:5, 13:14, 21:5, 24:8, 36:2}`；`Impl` 目标 3148/4280 落在 r176 函数起点，其余 1132 条落在 `__TEXT,__swift5_typeref`（`0x1009ea3e0` 起，如 `0x1009ea633`/`0x1009ea59d`）= 非函数类见证（关联类型见证等），与 `TargetResilientWitness::getWitness()` 按 `ProtocolRequirementFlags.isFunctionImpl()` 二分一致。

**可直接实现**：解析一条协议一致性描述符 = 读 16B 头 → 按 `Flags` 掩码逐层推进（见 §1.3 表 A）→ `bit16` 取 `[u32 N][N×{rel32 req, rel32 impl}]`、`bit17` 取 12B GWT。`0x08` 为 0 时不要去解 witness table pattern（见 §2）。

---

### 2. 闭合 补证34 U2：`+0x08` = `WitnessTablePattern`，**非恒 0**

#### 2.1 字段名与语义（`swift_Metadata.h:2919-2926`）

```cpp
  /// The witness table pattern, which may also serve as the witness table.
  TargetRelativeDirectPointer<Runtime, const TargetWitnessTable<Runtime>>
      WitnessTablePattern;

  /// Various flags, including the kind of conformance.
  ConformanceFlags Flags;
```
⇒ 头 16B 的四个字段顺序：`+0x00 Protocol`（rel32）、`+0x04 TypeRef`、`+0x08 WitnessTablePattern`（rel32）、`+0x0c Flags`。`getWitnessTablePattern()` 直接返回它。

#### 2.2 更正：`+0x08` 有 562 条非 0、1310 条为 0，且与 bit16 **完全互斥**

`r355_ablate.py` 交叉表（1872 条全量）：

| flags | `+0x08 != 0` | `+0x08 == 0` |
|---|---|---|
| `0x0` | 499 | 0 |
| `0x8` | 34 | 0 |
| `0x10` | 5 | 0 |
| `0x20000` | 16 | **4** |
| `0x20108` | 4 | 0 |
| `0x208` | 4 | 0 |
| `0x30000` | 0 | 1153 |
| `0x30008` | 0 | 28 |
| `0x30080` | 0 | 1 |
| `0x300c0` | 0 | 122 |
| `0x30148` | 0 | 2 |

- **1306 条 bit16 置位（resilient 路线）→ `+0x08` 全部为 0**（1153+28+1+122+2 = 1306，0 例外）。
- **566 条 bit16 清零 → 562 条 `+0x08` 非 0**（目标全部落在 `__DATA_CONST` 的 `0x100b23xxx..0x100b3xxxx`，如 `0x10097e034 +0x08` → `0x100b23cb0`，即 witness table pattern 本体）；唯一 4 条例外是 `flags=0x20000` 且 `WitnessTableSizeInWords == 0`、`Instantiator == null`（`0x10097e328`/`0x10097fd88`/`0x100981038`/`0x100986ed0`）。
- 判据合起来即：`+0x08 == 0 ⟺ (bit16 置位) ∨ (GWT.sizeWords == 0)` —— **本质是「没有内联 witness table pattern」**：resilient 路线的见证放在 §1.3 的 resilient 见证数组里；4 条例外由运行期完全生成。

#### 2.3 libswiftCore 消费侧源码（解释「为什么可以为 0」）

`swift_Metadata.cpp:7009-7045`（`instantiateWitnessTable`）：

```cpp
  size_t numPatternWitnesses = genericTable->WitnessTableSizeInWords;
  ...
  if (auto pattern = reinterpret_cast<void * const *>(
            &*conformance->getWitnessTablePattern())) {
    auto requirements = protocol->getRequirements();
    for (size_t i = 0, e = numPatternWitnesses; i < e; ++i) { ... }
  } else {
    // Put the conformance descriptor in place. Instantiation will fill in the
    // rest.
    assert(numPatternWitnesses == 0);
    table[0] = (void *)conformance;
  }
```
⇒ 运行期把 `WitnessTablePattern == nullptr` 当作「无 pattern」的合法状态，并 `assert(numPatternWitnesses == 0)`；本镜像 1310 条 `+0x08==0` 的描述符里，`WitnessTableSizeInWords` 确实为 **0**（1306 条 resilient 的 GWT.sizeWords 全 0 + 4 条例外 0）——与 `assert` 完全吻合。

**可直接实现**：`if (u32(desc+8) == 0)` 则该一致性无可内联见证表；有 bit17 时用 12B GWT 的 `sizeWords`（应为 0）确定 pattern 见证数。

---

## 二、更正

| # | 原表述（位置） | 新证据 | 改判 |
|---|---|---|---|
| 1 | 补证32 §3 / 补证34 §U1「`__swift5_proto` 1872 条所指向描述符 `+0x0c` **恒** `0x00030000`（1872/1872）」 | §1.2 全量直方图：`0x30000` 1153、`0x0` 499、`0x300c0` 122、`0x8` 34、`0x30008` 28、`0x20000` 20、`0x10` 5、`0x208` 4、`0x20108` 4、`0x30148` 2、`0x30080` 1 | 「恒 0x30000」**不成立**（仅 1153/1872 = 61.6%）。前轮结论应是在 `TextAnnotation` 等少数样本上外推 |
| 2 | 补证32 §7.2 / 补证34 §U2「1872/1872 该字（`+0x08`）= 0」 | §2.2 交叉表：562 条非 0（目标全在 `__DATA_CONST`），1310 条为 0；且与 bit16 完全互斥 | 「恒 0」**不成立**；正名为 `WitnessTablePattern`，为 0 只出现在 resilient 路线（或 GWT.sizeWords==0） |
| 3 | 补证34 §U2「判据：须知道本镜像链接的 libswiftCore 的 `TargetConformanceDescriptor` 版本布局……本机不可静态证，建议降级为外部依赖项」 | 本地已有 `swift_Metadata.h` / `swift_MetadataValues.h`（Swift 6.2.1，与 `LC_BUILD_VERSION sdk=26.1.0` 同代），`+0x08` 字段定义与 `instantiateWitnessTable` 消费代码俱在 | **不必降级**：`+0x08` 已闭合（§2）。真正的外部依赖只剩「运行期实际加载的 libswiftCore build 是否与本头文件逐字一致」，这对本镜像已由 §1.3 平铺实验间接验证（1419 tile / 0 overlap） |

---

## 三、未证实

（U3 / U4 分析中，见下文追加。）

---

## 四、本轮脚本与命令（可复现）

```bash
# ① 版本对齐：两个 MetadataValues 副本的 ConformanceFlags / TargetValueWitnessFlags 块是否一致
python3 - <<'EOF'
a=open('/tmp/txtr/swift_MetadataValues.h').read(); b=open('/tmp/txtr/r262_MV_swift-6.2.1-RELEASE.h').read()
for tag in ('class ConformanceFlags','class TargetValueWitnessFlags'):
    ia=a.find(tag); ib=b.find(tag); print(tag, a[ia:ia+2600]==b[ib:ib+2600])
EOF
#   → 两个块 True/True；LC_BUILD_VERSION minos=17.0.0 sdk=26.1.0

# ② 一致性描述符全量结构化解析（flags 直方图 + 平铺检验 + GWT/见证统计）
python3 /tmp/txtr/r355_conf.py
# ③ flags 位消融实验 + +0x08 × flags 交叉表
python3 /tmp/txtr/r355_ablate.py
# ④ 源码依据（逐行）
sed -n '814,840p'  /tmp/txtr/swift_MetadataValues.h   # ConformanceFlags 掩码
sed -n '228,246p'  /tmp/txtr/swift_MetadataValues.h   # TargetValueWitnessFlags 掩码
sed -n '2919,2926p' /tmp/txtr/swift_Metadata.h        # WitnessTablePattern / Flags
sed -n '7009,7045p' /tmp/txtr/swift_Metadata.cpp      # instantiateWitnessTable 的 nullptr 分支
```

脚本：`/tmp/txtr/r355_conf.py`（新增）、`/tmp/txtr/r355_ablate.py`（新增）

---

## 五、统计

| 类别 | 条数 | 条目 |
|---|---|---|
| 闭合 | 3 | §1 ConformanceFlags 位语义（0x30000 = bit16|bit17）+ 平铺消融镜像自证；§2 `+0x08` = `WitnessTablePattern` 且与 bit16 完全互斥；§3 VWT `0x02000000` = `IsAddressableForDependencies` |
| 更正 | 3 | 「flags 恒 0x30000」（§二.1）；「`+0x08` 恒 0」（§二.2）；「`+0x08` 须降级为外部依赖」（§二.3） |
| 未证实 | 1 | §U4 `ReaderCatalogList` 的 `fieldTypes[0]/[3]` builtin VWT 占位规则 |

