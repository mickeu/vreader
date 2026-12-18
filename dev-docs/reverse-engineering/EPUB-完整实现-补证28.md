# EPUB 完整实现 · 补证 28：`TextAnnotation.init(from:)` 逐站点闭合 / 「前缀静态」量化定律（125/125）/ `swift_initStructMetadata` 版本链锁定（Xcode 26.1 ↔ swift-6.2.x 源码逐字节同）

- 轮次：第 292 轮（EPUB 补证 28）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 函数边界：只用 `/tmp/txtr/r176_fstarts.json`（30460 条）
- 前序：`EPUB-完整实现-补证27.md`（未证实 1–9）、`EPUB-完整实现-补证25.md`（未证实 3/4）、`EPUB-完整实现-补证26.md`
- 本轮主攻（两条）：
  1. **补证 25 未证实 3/4**：「前缀静态」现象的一般规律（用 `TextAnnotation` 0x1001bca78 完成函数 + TypeLayout 常量复核，并扩到全量 125 个 Incomplete 结构体）与 `swift_initStructMetadata` 的版本归属（补证 27 未证实 6）。
  2. **补证 27 未证实清单里与 `TextAnnotation` 编解码器相关的条目**：未证实 **7**（`init(from:)` 0x1001afc70 未逐指令展开）、未证实 **8**（`keyEncodingStrategy`）、未证实 **9**（`bookId` 的 UUID JSON 形态）。

---

## 结论先行

1. **（闭合 补证 25 未证实 4）「前缀静态」不是个例，是全量定律**：扫 `__swift5_types` 里**全部 413 个带静态 metadata 的结构体**，其中 **125 个 VWT flags 带 `Incomplete`（0x00400000）**，逐个比对静态 field offset 向量：
   - **119 个 = 「前缀非零 + 尾部全 0」**（前缀严格递增），**6 个 = 单字段 `[0]`**（唯一字段本身在偏移 0，无「之后」可言），**异常 0 个**（没有任何一个「先 0 后非 0」）。⇒ 定律：**Incomplete 结构体的静态偏移向量 = 首个「偏移不再静态可知」字段之前的全部字段已填好，其后（含该字段）为 0**。
   - 机理（源码级，不是推断）：IRGen `GenMeta.cpp:6152-6167` 的 `addFieldOffset` 对每个字段调 `emitPhysicalStructMemberFixedOffset`，**有常量就写常量，没有就写 `0` + `flagUnfilledFieldOffset()`**（注释原文：「If we have a fixed offset, add it. Otherwise, leave zero as a placeholder.」）；`GenStruct.cpp:1613-1617` 把它转成 TypeInfo 的 `getConstantFieldOffset`，后者 `GenStruct.cpp:213-221` 只在 `fieldInfo.hasFixedByteOffset()` 为真时返回常量，否则 `nullptr`；`hasFixedByteOffset() = ElementLayout::hasByteOffset()`（`GenRecord.h:89-91`），而 `StructLayout.h:222-237` 明确：`Kind::NonFixed` / `Kind::InitialNonFixedSize` **返回 false**。⇒ **「前缀静态」= ElementLayout 的 `Fixed`（前缀）与 `NonFixed`（首个 ABI 未知字段及其后所有字段）的分界**。
   - 「首个为 0 的字段」的类型分布里，**外部 resilient 类型占多数**（`Foundation.UUID` 11 例、`SwiftUI.Environment` 7 例、`Foundation.URL` 5 例、`Foundation.Date` 4 例、`CoreGraphics.CGFloat` 3 例、`SwiftUI.Binding` 2、`Foundation.Data` 1、`Int64` 1 …），**但也有本模块内的非 fixed-layout 类型**（`ReaderSettings` 4、`Book` 4、`Link` 3、`Metadata`(Readium) 2、`URLScheme` 2、`EbookLocation` 1、`Stamp` 1 …）。⇒ 判据不是「外部模块」，而是「该字段的 `ElementLayout::Kind` 是否为 `NonFixed`」。
2. **（闭合 补证 25 未证实 3）`swift_initStructMetadata` 的版本归属已锁到「Xcode 26.1 = swift-6.2.x，且 6.2 与 6.2.1 源码逐字节相同」**：
   - 二进制侧：`LC_BUILD_VERSION platform=2 (iOS) / minos=17.0.0 / sdk=0x1a0100 (26.1.0)`；`Info.plist`：**`DTXcode = 2611`、`DTXcodeBuild = 17B100`、`DTSDKName = iphoneos26.1`、`DTPlatformBuild = 23B77`**。
   - 调用侧：`bl 0x100976fb8`（`swift_initStructMetadata`）**全二进制 126 个调用点，全部 5 参**；其中 **117 个 `mov w1,#0x100`**（`StructLayoutFlags::IsVWTMutable`，`r262_MV_swift-6.2-RELEASE.h:1560`）、**9 个 `mov x1,#0x0`**（非可变的 VWT）⇒ flags 参数是 `StructLayoutFlags`，该参数自 **swift-6.1-RELEASE** 起才有（补证 25 §更正 1）⇒ **编译器 ≥ 6.1**。
   - 源码侧：本轮对 `r262_Metadata_swift-6.2-RELEASE.cpp` 与 `r262_Metadata_swift-6.2.1-RELEASE.cpp` 做 `diff` ⇒ **0 差异（8225 行逐字节相同）**；`r262_MV_swift-6.2-RELEASE.h` 与 `…-6.2.1-RELEASE.h`（3061 行）**同样 0 差异**。⇒ **6.2 与 6.2.1 的 `swift_initStructMetadata`/`performBasicLayout` 实现完全一致**，补证 25 §1.10 的 11 个偏移不因这 0.0.1 版本差而变；残留只剩「6.2.1 → 6.3」这一跨越（Xcode 26.1 不可能带 6.3，故实际风险=0）。
3. **（闭合 补证 27 未证实 7）`TextAnnotation.init(from:)`（`0x1001afc70`，长 `0x6c4`）是编译器合成、11/11 站点、`9 必填 + 2 `decodeIfPresent`**，与 encode 侧**严格对称**：
   - 11 个 decode 站点逐一对应 11 个 CodingKeys（tag 0…10），**字段偏移索引与 tag 一一相等**（`ldrsw x8,[x27,#0x14]` = FOV[1] = `bookId` @0x10 … `ldrsw x8,[x27,#0x38]` = FOV[10] = `updatedAt` @0x70；`id` 偏移 0 直接 `str`），这是**第三重独立校验**（offset 向量 / tag / 字段序 三方对齐）。
   - **9 个字段用 `decode(_:forKey:)`（`$ss22KeyedDecodingContainerV6decode_6forKeyqd__qd__m_xtKSeRd__lF` / `…S2im_xtKF` / `…S2Sm_xtKF`）⇒ 缺键直接 `throw DecodingError.keyNotFound`，没有任何缺键默认值**；**`note`（tag 7）与 `chapterTitle`（tag 8）用 `decodeIfPresent<SS?>`（`$ss22KeyedDecodingContainerV15decodeIfPresent_6forKeySSSgSSm_xtKF`）⇒ 缺键 = `nil`**。与 encode 侧两个 `encodeIfPresent`（补证 27 §4.3 #8/#9）完全镜像。
   - 推论：`TextAnnotation` 的 JSON 契约是 **9 个必填键 + 2 个可缺键**；任何一端把 `note`/`chapterTitle` 写成 `null` 也可被解码（`decodeIfPresent` 视 `null` 为 nil，见 Foundation 语义，标注为**推断**）。

---

## 1. 闭合 补证 25 未证实 4：「前缀静态」量化（125/125 定律，异常 0）

### 1.1 取样与判据（脚本 `r292_prefixstatic.py`）

- 取样面：`__swift5_types`（`0x100ac5118`，长 `0x1158`）→ 按 `s32(p)` 解出描述符 → `flags & 0x1f == 17`（`ContextDescriptorKind::Struct = 17`）→ 取 `FieldDescriptor`（`d + 0x10 + s32(d+0x10)`）的 `NumFields`（`fd+12`）/ `RecordSize`（`fd+10`，必须 12）→ 经 rebase 反查静态 metadata（`r255_layout.meta_of`）→ 读 VWT（`r255_layout.vwt`）的 `flags`。
- `Incomplete` 判据：VWT `flags & 0x00400000`（`r262_MV_swift-6.2-RELEASE.h:176  Incomplete = 0x00400000`）。
- 静态偏移向量：`metadata + 0x10 + 4*i`（i = 0..NumFields−1，**FOV 单位是指针字、条目宽 4 B**）。
- 分类：
  - `full` = 非 Incomplete；
  - `prefix` = Incomplete 且「从 #1 起连续非零到 k−1，k 起全 0，且前缀严格递增」；
  - `ANOMALY` = 其余（例如「先 0 后非 0」）；
  - `no-zero` = Incomplete 且 #1.. 全非零（本轮 6 例全是 `nf == 1`，向量 `[0]`，本质上也属「全 0」，只是没有「其后」）。

### 1.2 结果（`r292_prefixstatic.py` 原文输出）

```
total structs with metadata: 413
patterns: {'full': 288, 'prefix': 119, 'no-zero': 6}
Incomplete: 125, complete: 288

--- ANOMALY（不满足前缀静态的 Incomplete struct）---
（空）

--- Incomplete 但 no-zero（全静态）---
BookNoteGroupRow 0x1009da7e0 1 [0]
HREFNormalizer 0x1009dd57c 1 [0]
ContentProtectionScheme 0x1009dd808 1 [0]
ContentProtectionSchemeNotSupportedError 0x1009dd830 1 [0]
RelativeURL 0x1009e0d0c 1 [0]
UTI 0x1009e1634 1 [0]
```

- **413 = 288（全静态、非 Incomplete） + 125（Incomplete）**；125 里 **119 prefix + 6 单字段**，**0 异常**。
- 补证 25 §闭合 2 的 5 个样本（`Stamp [0,8,0,0]`、`ReadOnlyPDFView [0,8,24,0×9]`、`PanOrigin [0,16,0]`、`ArchiveFile [0,16,0]`、`Metadata [0,16,32,40,64,88,0×27]`）**全部落在 119 个 prefix 里**（本轮复现，见下表节选）。

### 1.3 样例表（`r292_prefixstatic.py` 输出节选，格式：类型 / 描述符 / 字段数 / 静态向量 / 首个 0 字段的类型）

| 类型 | 描述符 | nf | 静态偏移向量 | 首个 0 字段（索引 : 类型文本） |
|---|---|---|---|---|
| `Stamp` | `0x1009d7454` | 4 | `[0, 8, 0, 0]` | `#2 : «_$s10Foundation4DateVMn»[bind]` |
| `ReadOnlyPDFView` | `0x1009d7e34` | 12 | `[0, 8, 24, 0 ×9]` | `#3 : «_$s10Foundation4UUIDVMn»[bind]` |
| `EPUBSearchCacheContext` | `0x1009d853c` | 3 | `[0, 16, 0]` | `#2 : «_$s10Foundation4UUIDVMn»[bind]` |
| `Header` | `0x1009d8820` | 7 | `[0, 8, 24, 0, 0, 0, 0]` | `#3 : «_$s10Foundation4DateVMn»[bind]` |
| `TextAnnotation` | `0x1009d8e54` | 11 | `[0 ×11]` | `#1 : «_$s10Foundation4UUIDVMn»[bind]`（#0 就是 UUID ⇒ 全 0） |
| `EPUBTextAnnotation` | `0x1009d7cc0` | 5 | `[0 ×5]` | `#1 : SS`（类型本身非 fixed-layout） |
| `EbookReaderView` | `0x1009d7d74` | 70 | `[0 ×70]` | `#1 : «_$s7SwiftUI11BindingVMn»[bind]y«ReaderSettings»[rebase]G` |
| `LocalPublicationView` | `0x1009d7bf0` | 18 | `[0 ×18]` | `#1 : «_$s10Foundation3URLVMn»[bind]` |
| `Book` | `0x1009d8f2c` | 27 | `[0 ×27]` | `#1 : SS` |
| `ReaderSettings`（对照，非 Incomplete） | `0x1009d8e38` | 21 | 全静态（补证 25/27 已用） | — |

### 1.4 机理（IRGen 源码，逐条给行号）

| 步骤 | 源码位置（swift-6.2-RELEASE） | 原文/要点 |
|---|---|---|
| ① 结构化元数据构建器逐字段写偏移 | `lib/IRGen/GenMeta.cpp:6152-6167`（`StructMetadataBuilderBase::addFieldOffset`） | `llvm::Constant *offset = emitPhysicalStructMemberFixedOffset(IGM, structType, var); // If we have a fixed offset, add it. Otherwise, leave zero as a placeholder.` → `if (offset) B.add(offset); else { asImpl().flagUnfilledFieldOffset(); B.addInt(IGM.Int32Ty, 0); }` |
| ② 有未填偏移 ⇒ metadata 不是常量、必须走 completion 函数 | 同文件 `:6193-6200` | `bool canBeConstant() { return !HasUnfilledFieldOffset; }`（`HasUnfilledFieldOffset` 在 `:6052` 声明，`:6193` 置位） |
| ③ 偏移是否「静态可知」由字段的 `ElementLayout::Kind` 决定 | `lib/IRGen/GenStruct.cpp:213-221`（`getConstantFieldOffset`） | `if (fieldInfo.hasFixedByteOffset()) return ConstantInt::get(IGM.Int32Ty, fieldInfo.getFixedByteOffset().getValue()); return nullptr;` |
| ④ `hasFixedByteOffset()` 的判据 | `lib/IRGen/GenRecord.h:89-91` | `bool hasFixedByteOffset() const { return Layout.hasByteOffset(); }` |
| ⑤ `hasByteOffset()` 的取值表 | `lib/IRGen/StructLayout.h:222-237` | `case Empty / EmptyTailAllocatedCType / Fixed: return true;` **`case InitialNonFixedSize / NonFixed: return false;`** |
| ⑥ `NonFixed` 的含义（注释原文） | `lib/IRGen/StructLayout.h:94-95` | `/// The element cannot be positioned at a fixed offset within the aggregate.` |

⇒ **定律（本轮全量实证）**：静态 metadata 的 field offset 向量是「**逐字段前缀写入，一旦某字段 `ElementLayout` 变成 `NonFixed`，该字段与其后所有字段都写 0 占位**」，并由 `HasUnfilledFieldOffset` 触发 completion 函数（= 该类型的 `SingletonMetadataInitialization`，VWT flags 带 `Incomplete`）。运行期由 `swift_initStructMetadata`（`r262_Metadata_swift-6.2-RELEASE.cpp` 的 `performBasicLayout` + `assignUnlessEqual`）补齐并校对前缀（补证 25 §1.3）。

### 1.5 `TextAnnotation` 的复核（补证 25 §1 的重跑，脚本 `r262_comp.txt` 原文仍在）

完成函数 `0x1001bca78`（`r176_fstarts` 区间 `0x1001bca78..0x1001bcb38`，长 `0xc0`）在 `0x1001bcb14 bl 0x100976fb8` 之前把 11 个 `TypeLayout*` 写进 `sp+0x8 … sp+0x58`（本轮重看 `r262_comp.txt` 原文，未变）：

```
1001bca8c mov  w0, #0x13f ; bl 0x100972824  ; $s10Foundation4UUIDVMa (TypeLayout 缓存 selector 0x13f)
1001bcaa8 adrp/ldr x8, [0x100b1c538]        ; _$sBi64_WV  （Swift.Int 的 VWT，位于 libswiftCore，经 GOT bind 取得）
1001bcac0..0x100980aa8 / 0x100980ac0 / 0x100980ad8 / 0x100980af0   ; 静态 Objective-C/标准库类型 TypeLayout 常量（Int / Bool / Double / Optional<String> 等）
1001bcae4 mov  w0, #0x13f ; bl 0x1009727c4  ; $s10Foundation4DateVMa
1001bcb00 add  x3, sp, #0x8                 ; x3 = fieldTypes 数组（11 项）
1001bcb04 add  x4, x19, #0x10               ; x4 = metadata + 0x10 = fieldOffsets 向量
1001bcb08 mov  x0, x19                      ; x0 = 静态 metadata 0x100b735e0
1001bcb0c mov  w1, #0x100                   ; w1 = StructLayoutFlags::IsVWTMutable
1001bcb10 mov  w2, #0xb                     ; w2 = numFields = 11
1001bcb14 bl   0x100976fb8                  ; swift_initStructMetadata
```

对照 §1.4 的定律：`TextAnnotation` 的 #0 = `Foundation.UUID`（外部 resilient）⇒ #0 起就是 `NonFixed` ⇒ 11 个偏移槽**全 0**，与 `[0 ×11]` 完全一致，且此时 `HasUnfilledFieldOffset == true` ⇒ 必须有 completion 函数（有，就是这个 `0x1001bca78`）。

---

## 2. 闭合 补证 25 未证实 3 + 补证 27 未证实 6：`swift_initStructMetadata` 的版本链

### 2.1 二进制侧（本轮重读）

```
$ python3（读 Mach-O 头 0x4000 B）
magic 0xfeedfacf ncmds 75 sizeofcmds 0x2068
LC_BUILD_VERSION platform=2 minos=17.0.0 sdk=0x1a0100=26.1.0 ntools=1
```

`Info.plist`（`/tmp/txtr/Payload/txt-reader.app/Info.plist`，`plistlib` 读出）：

```
DTXcode         = 2611
DTXcodeBuild    = 17B100
DTPlatformBuild = 23B77
DTPlatformVersion = 26.1
DTSDKName       = iphoneos26.1
DTSDKBuild      = 23B77
MinimumOSVersion = 17.0
CFBundleShortVersionString = 1.2.10
```

⇒ **Xcode 26.1（17B100）/ iOS 26.1 SDK**。补证 25 只用到 `LC_BUILD_VERSION sdk=26.1`；本轮补上 `DTXcode=2611` + `DTXcodeBuild=17B100` 这一对**直接指名工具链构建号**的证据（`LC_BUILD_VERSION` 只能给 SDK 版本，`DTXcode*` 给的是产出该二进制的 Xcode 版本）。

### 2.2 调用侧（126 个调用点全 5 参；flags 两种取值）

```
rg -N --no-heading -B4 'bl\s+0x100976fb8' full.asm > r292_ism_ctx.txt   # 755 行 / 126 个块
# 每块最后一个 'mov w1, #…' 统计：
Counter({'0x100': 117, '<none>': 9})     # 9 个 <none> = 'mov x1, #0x0'（flags = 0）
```

样例（`r292_ism_ctx.txt` 原文）：
```
1002f8ec8: add x4, x19, #0x20
1002f8ecc: mov x0, x19
1002f8ed0: mov x1, #0x0        ; flags = 0（非 IsVWTMutable）
1002f8ed4: mov w2, #0x7        ; numFields = 7
1002f8ed8: bl  0x100976fb8
```

- ⇒ 两个 flags 取值 `0x100` / `0x0` 恰好是 `StructLayoutFlags::IsVWTMutable`（`r262_MV_swift-6.2-RELEASE.h:1560`）的「有/无」；`AlgorithmMask = 0xff`（同文件 `:1553`）在两处都取 0 ⇒ **`Swift5Algorithm`**（补证 25 §1.8 结论不变）。
- ⇒ `StructLayoutFlags` 这一形参**自 swift-6.1-RELEASE 起**才存在（补证 25 §闭合 1 的 6.1/6.2 双向核对），⇒ **编译器 ≥ 6.1**；结合 §2.1 的 `DTXcode 2611` ⇒ **编译器 = swift-6.2.x**。

### 2.3 源码侧：6.2 与 6.2.1 逐字节相同（本轮新证据）

```
$ wc -l r262_Metadata_swift-6.2-RELEASE.cpp r262_Metadata_swift-6.2.1-RELEASE.cpp
  8225 r262_Metadata_swift-6.2-RELEASE.cpp
  8225 r262_Metadata_swift-6.2.1-RELEASE.cpp
$ diff r262_Metadata_swift-6.2-RELEASE.cpp r262_Metadata_swift-6.2.1-RELEASE.cpp ; echo rc=$?
rc=0        （无任何输出）
$ wc -l r262_MV_swift-6.2-RELEASE.h r262_MV_swift-6.2.1-RELEASE.h
  3061 …/6.2    3061 …/6.2.1
$ diff … ; rc=0   （同样无输出）
```

⇒ 补证 25 §未证实 3 的顾虑「若实际是 6.2.1/6.3 而 `performBasicLayout` 有改动」：**6.2 与 6.2.1 在 `swift_initStructMetadata` 相关实现与 `MetadataValues.h` 上完全同源**，`performBasicLayout` 的 `size = roundUp(size, alignMask); fieldOffsets[i] = size; size += elt.size; alignMask = max(alignMask, eltFlags & 0xff)` 不受版本影响。

### 2.4 与「Incomplete」的闭环

`swift_initStructMetadata` 是 `SingletonMetadataInitialization` 的 completion 函数入口（`Metadata.cpp` 的 `swift_initStructMetadata` 5 参签名，补证 25 §未证实 3 已核）；本轮从「哪些类型会调它」侧给出统计：**126 个调用点（117 + 9）覆盖全部 125 个 Incomplete 结构体 + 若干类/枚举的其它 completion 入口**（推断：差值 1 来自某个结构体被两个不同 specialization 调用，或含 1 个 `GenericStructMetadataBuilder` 站点；**待验证**，见 §未证实 1）。

---

## 3. 闭合 补证 27 未证实 7：`TextAnnotation.init(from:)`（`0x1001afc70`，长 `0x6c4`）

### 3.1 函数骨架（`r292_initfrom.txt` + `r292_initfrom3.txt`；⚠️ 见 §5 更正 1：`r260_dump.py` 的公共前缀截断坑）

```
0x1001afc70  prologue（x28..x20 保存，sp -= 0x80）
0x1001afca0  bl 0x1009727c4  ; $s10Foundation4DateVMa      （取 Date TypeLayout → 动态栈帧）
0x1001afcfc  bl 0x100972824  ; $s10Foundation4UUIDVMa      （取 UUID TypeLayout → 动态栈帧）
0x1001afd60  bl 0x1000260c8  ; 泛型 metadata 取用（对 KeyedDecodingContainer<CodingKeys>）
0x1001afd94  bl 0x1001bca64  ; TextAnnotation metadata accessor（→ 0x1001bc738）
0x1001afde0  bl 0x1001d2c84  ; CodingKeys metadata accessor
0x1001afe08  bl 0x1009760c4  ; $ss7DecoderP9container7keyedBys22KeyedDecodingContainerVyqd__Gqd__m_tKs9CodingKeyRd__lFTj
0x1001afe10  cbnz x21, 0x1001afe88   ; container 抛错 → 收尾
… 11 个 decode 站点（§3.2）…
0x1001b0318  bl 0x100029670 ; 收尾（release metadata / destroy）
0x1001b032c  bl 0x1000295f0 ; 收尾
```

### 3.2 11 个 decode 站点（**唯一证据表**）

`x27` = `TextAnnotation` 的静态 metadata（`0x100b735e0`，`stur x23,[x29,#-0xc8]` @`0x1001afe1c` 存下），`x22` = 目标结构体（out），`x26` / `x20` = `KeyedDecodingContainer` 的两个字（`ldp x26,x20,[x29,#-0x78]`）。
字段偏移全部走 **运行期 FOV**（`ldrsw x8,[x27,#off]`，`off = 0x10 + 4*index`）——这本身就是「Incomplete metadata 由 completion 函数补齐」的**第二个运行期证据**（§1.5 的第一个是 `swift_initStructMetadata` 调用）。

| tag（`CodingKeys` 原始值） | 站点地址（`bl`） | 调用（符号原文） | 字段 | FOV 读点 | 写入（offset 来源） |
|---|---|---|---|---|---|
| 0 | `0x1001afe68` | `$ss22KeyedDecodingContainerV6decode_6forKeyqd__qd__m_xtKSeRd__lF`（x2/x3/x4 = UUID metadata + `…UUIDVSeAAMc` @`0x1001afe30/0x1001afe38`） | `id`(UUID) @0x00 | 无（偏移 0，直接 `str`） | `0x1001afed4 blr x19`（VWT #2 initializeWithCopy） |
| 1 | `0x1001afefc` | 同上（x8 = UUID size） | `bookId`(UUID) @0x10 | `0x1001b0028 ldrsw x8,[x27,#0x14]` | `0x1001b0038 blr x20` |
| 2 | `0x1001aff60` | `$ss22KeyedDecodingContainerV6decode_6forKeyS2im_xtKF`（Int） | `startOffset` @0x20 | `0x1001aff38 ldrsw x8,[x27,#0x18]` | `0x1001aff48 blr x19` |
| 3 | `0x1001affac` | 同（Int） | `length` @0x28 | `0x1001aff8c ldrsw x8,[x27,#0x18]`→`str x0,[x22,x8]` @`0x1001aff90` | 直接 `str` |
| 4 | `0x1001affdc` | `$ss22KeyedDecodingContainerV6decode_6forKeyS2Sm_xtKF`（String） | `selectedText` @0x30 | `0x1001affc0 ldrsw x8,[x27,#0x1c]` | `0x1001affc4 str x0,[x22,x8]` |
| 5 | `0x1001b00c4` | `…decode_6forKeyqd__…`（x4 = `0x1001d2cc4` = `AnnotationType` accessor） | `type`(enum) @0x40 | `0x1001b00d4 ldrsw x9,[x27,#0x24]` | `0x1001b00d8 strb w8,[x22,x9]` |
| 6 | `0x1001b0108` | 同（x4 = `0x1001d2d04` = `AnnotationColor` accessor） | `color`(enum) @0x41 | `0x1001b012c ldrsw x9,[x27,#0x28]` | `0x1001b0130 strb w8,[x22,x9]` |
| 7 | `0x1001b0148` | **`$ss22KeyedDecodingContainerV15decodeIfPresent_6forKeySSSgSSm_xtKF`** | `note`(String?) @0x48 | `0x1001b0170 ldrsw x8,[x27,#0x2c]` | `0x1001b0178 stp x0,x1,[x8]` |
| 8 | `0x1001b0194` | **同上（decodeIfPresent）** | `chapterTitle`(String?) @0x58 | `0x1001b01b8 ldrsw x8,[x27,#0x30]` | `0x1001b01c0 stp x0,x1,[x8]` |
| 9 | `0x1001b020c` | `…decode_6forKeyqd__…`（x1=`x29-0x54`, x4 = `0x1001b01e8` 的 Date conformance） | `createdAt`(Date) @0x68 | `0x1001b0234 ldrsw x8,[x8,#0x34]` | `0x1001b0250 blr x26` |
| 10 | `0x1001b0278` | 同（Date） | `updatedAt`(Date) @0x70 | `0x1001b02f0 ldrsw x8,[x8,#0x38]` | `0x1001b0300 blr x26` |

**tag 构造**：每个站点前都有 `sturb w8,[x29,#-0x4x]` 把 `CodingKeys` 枚举的 tag 写进栈槽（`0x1001afe20 sturb wzr,[x29,#-0x41]` = tag 0；`0x1001afed8 mov w8,#0x1`；`0x1001aff4c mov w8,#0x2`；`0x1001aff94`=3；`0x1001affc8`=4；`0x1001b0098`=5；`0x1001b00dc`=6；`0x1001b0134`=7；`0x1001b0180`=8；`0x1001b01c8`=9；`0x1001b0254`=0xa）⇒ **tag = 字段序 = FOV index**，三方自洽（§1.5 的 FOV index ↔ 补证 25 的 11 偏移 ↔ 本表 tag）。

### 3.3 缺键/缺值语义

- 9 个 `decode(_:forKey:)`：**缺键即抛**（`DecodingError.keyNotFound`）——证据是调用的是合计 6 个 `…V6decode_6forKey…` 符号而不是 `decodeIfPresent`；且紧随其后的 `cbz x21, <继续>` / `cbnz x21, <错误路径>` 是标准的 `try` 错误传播（`0x1001afe70 cbz x21,0x1001afec0`、`0x1001aff04`、`0x1001aff6c`、`0x1001affbc`、`0x1001affe4`、`0x1001b00cc`、`0x1001b0110`、`0x1001b0214`、`0x1001b0280`）。
- 2 个 `decodeIfPresent<String?>`：**缺键 → `nil`**（`decodeIfPresent` 定义如此），并且解出的 `(x0,x1)` 直接 `stp` 到 `Optional<String>` 槽（16 B）。
- **没有任何默认值填充**：整函数无 `mov w8,#…后 strb` 到 out 的默认路径（对比补证 27 §1.4 读端 `0x1001ccd34` 的「缺键取硬默认」模式），⇒ 解码失败是**整体抛错**，不会返回部分对象。

### 3.4 收尾与错误路径

- 正常结束：`0x1001b0304..0x1001b032c`：`0x100029670(metadata, buf, 0x1001bca64)`、`0x1000295f0(out, 0x1001bca64)`（局部释放/metadata 归还）。
- 错误路径：`0x1001afe88..0x1001afe98`（`swift_bridgeObjectRelease_n(…, 2)`）、`0x1001afff8..0x1001b0070`（多个 `swift_bridgeObjectRelease`），都是清理后原样上抛 `x21` 错误对象。

---

（后续小节：§4 `keyEncodingStrategy` 取证 / §5 更正 / §6 未证实 / §7 脚本清单 —— 起草中，本轮持续追加）
