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

`swift_initStructMetadata` 是 `SingletonMetadataInitialization` 的 completion 函数入口（`Metadata.cpp` 的 `swift_initStructMetadata` 5 参签名，补证 25 §未证实 3 已核）。本轮从「谁在调它」侧给出统计：**全二进制 126 个调用点，全部 5 参**（`r292_ism_ctx.txt`），且都位于各类型的 completion 函数里；与 §1.2 得到的「可分类的 125 个 Incomplete 结构体」数量只差 1 —— 这个差值**未定位**（§7 未证实 2），也可能来自 §7 未证实 1 的 55 个「VWT 槽是 bind」的类型中的一个（那批里确有 Incomplete 者，只是本轮读不到其静态 flags）。`TextAnnotation` 的调用点在 `0x1001bcb14`（§1.5）。

---

## 3. 闭合 补证 27 未证实 7：`TextAnnotation.init(from:)`（`0x1001afc70`，长 `0x6c4`）

### 3.1 函数骨架（`r292_initfrom.txt` + `r292_initfrom3.txt`，整段另有 `r292_initfrom_full.txt` 432 行；⚠️ 见 §6 更正 1：`r260_dump.py` 的公共前缀截断坑）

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

## 4. 闭合 补证 27 未证实 8：`JSONEncoder.keyEncodingStrategy` **从未被设置**（导入符号层面证明）

### 4.1 本二进制导入的 Foundation JSON 符号全集（`syms.txt`，`nm` 全量 11 条）

```
$ rg 'JSONEncoder|JSONDecoder' syms.txt
*UND* _$s10Foundation11JSONDecoderC6decode_4fromxxm_AA4DataVtKSeRzlFTj
*UND* _$s10Foundation11JSONDecoderCACycfc
*UND* _$s10Foundation11JSONDecoderCMa
*UND* _$s10Foundation11JSONEncoderC16OutputFormattingV10sortedKeysAEvgZ
*UND* _$s10Foundation11JSONEncoderC16OutputFormattingVMa
*UND* _$s10Foundation11JSONEncoderC16OutputFormattingVMn
*UND* _$s10Foundation11JSONEncoderC16OutputFormattingVs10SetAlgebraAAMc
*UND* _$s10Foundation11JSONEncoderC16outputFormattingAC06OutputD0VvsTj
*UND* _$s10Foundation11JSONEncoderC6encodeyAA4DataVxKSERzlFTj
*UND* _$s10Foundation11JSONEncoderCACycfc
*UND* _$s10Foundation11JSONEncoderCMa
```

| 符号 | 含义 | 是否出现 |
|---|---|---|
| `…JSONEncoderCACycfc` / `…CMa` | `JSONEncoder.init()` / metadata accessor | 出现（22 个实例） |
| `…JSONEncoderC6encodeyAA4DataVxKSERzlFTj` | `encode<T: Encodable>(_:)` | 出现（22 个站点） |
| `…JSONEncoderC16outputFormatting…vsTj` / `…OutputFormattingV10sortedKeysAEvgZ` | `outputFormatting = ` / `.sortedKeys` | 出现（2 组） |
| `…JSONDecoderC6decode_4from…` / `CACycfc` / `CMa` | 解码路径 | 出现（39 / 39 / 36） |
| **`…JSONEncoderC19keyEncodingStrategy…`**（setter `…Ovs`） | **键编码策略** | **0 次** |
| **`…JSONDecoderC19keyDecodingStrategy…`**（setter） | **键解码策略** | **0 次** |

⇒ 任何被静态链接进本镜像的代码要设置键策略，都必须导入对应的 setter（Swift 无 ObjC KVC 旁路：`JSONEncoder`/`JSONDecoder` 是 Swift struct/class，非 `@objc`，不能 `setValue(_:forKey:)`）——**未导入 = 从未调用** ⇒ 所有 22 个 `JSONEncoder` 实例都是默认 **`.useDefaultKeys`**（Foundation 文档语义），`JSONDecoder` 同理默认 `.useDefaultKeys`。

### 4.2 反证：四个关键字符串在 13,414,976 B 二进制内 **0 命中**

```
$ for s in keyEncodingStrategy keyDecodingStrategy convertToSnakeCase useDefaultKeys; do rg -a -c "$s" Payload/txt-reader.app/txt-reader; done
keyEncodingStrategy    0
keyDecodingStrategy    0
convertToSnakeCase     0
useDefaultKeys         0
$ rg -a -c JSONEncoder …  → 2 ；  JSONDecoder … → 2      （只出现在导入符号名里）
```

（`rg -a` 扫整个 Mach-O，含 `__LINKEDIT` 的符号字符串表；若引用过 setter 或枚举成员名，符号名必然命中文档化的 mangled 片段，这里全 0。）

### 4.3 真正被配置的只有 `outputFormatting = [.sortedKeys]`（2 个站点，逐指令）

| 站点 | 指令 | 解释 |
|---|---|---|
| `0x100084a48` | `bl 0x100971df8`（`…OutputFormattingV10sortedKeysAEvgZ`） | 取静态成员 `.sortedKeys` |
| `0x100084ae0` | `bl 0x100971e10`（`…C16outputFormattingAC06OutputD0VvsTj`） | `encoder.outputFormatting = [.sortedKeys]`（前面 `0x100084ad8..0x100084adc mov x0,x21` 传 encoder） |
| `0x100084b38` | `bl 0x100971e1c` | `encoder.encode(_:)` |
| `0x1000f90a4` / `0x1000f9140` / `0x1000f91a0` | 同上三连 | 第二处（函数 `0x1000f8148`，长 `0x1890`） |

所属函数（`r176_fstarts.json` 二分）：`0x100084a48` → `0x100084548`（长 `0xb50`）；`0x1000f90a4` → `0x1000f8148`（长 `0x1890`）。
⇒ 本二进制对 `JSONEncoder` 的唯一配置是 **`.sortedKeys`**（决定键的输出顺序，不改键名）。

### 4.4 结论（闭合 补证 27 未证实 8）

- `TextAnnotation`（以及本 App 的其它 `Codable` 类型）的 JSON 键名 = **`CodingKeys.stringValue` = 属性名**（补证 26 §2.2 的 11/11 对照成立），**不存在 `convertToSnakeCase` 之类的改名**（既没有 setter 符号，也没有 `useDefaultKeys`/`convertToSnakeCase` 字符串）。
- 补证 26 §2.2 / 补证 27 §4.3 的「键名 = 属性名」由「推断」升级为「**静态事实**」（证据：导入符号集 + 全文件字符串 0 命中）。

---

## 5. 收窄 补证 27 未证实 9：`bookId` 的 JSON 形态完全交给 Foundation 的 `UUID: Encodable`

### 5.1 encode 侧：11 个站点逐条（本轮重 dump `r292_encode.txt`，与补证 27 §4.3 一致，另补出类型实参）

`x25` = `TextAnnotation` metadata（`0x1001afa00 bl 0x1001bca64` 取得，**同时是 FOV 的来源**），`x19` = `KeyedEncodingContainer`，`x24` = `self`。

| tag | 站点 | 调用符号（原文） | FOV / 取值 | 类型实参（x3=metadata, x4=witness/conformance） |
|---|---|---|---|---|
| 0 | `0x1001af9f0` | `$ss22KeyedEncodingContainerV6encode_6forKeyyqd___xtKSERd__lF` | `mov x0,x24`（偏移 0） | x3=`$s10Foundation4UUIDVMa`(0x1001af9b0/0x1001af9b4)，x4=`$s10Foundation4UUIDVSEAAMc` @`0x100b19740`（`0x1001af9c8 ldr x2,[x2,#0x740]`） |
| 1 | `0x1001afa30` | 同上 | `0x1001afa08 ldrsw x8,[x25,#0x14]`（FOV[1]=0x10） | **同一对 x3/x4（UUID + Encodable 一致性）被原样复用** |
| 2 | `0x1001afa5c` | `…encode_6forKeyySi_xtKF` | FOV[2] `[x25,#0x18]`，`ldr x0,[x24,x8]` | Int |
| 3 | `0x1001afa88` | 同（Int） | FOV[3] `[x25,#0x1c]` | Int |
| 4 | `0x1001afab8` | `…encode_6forKeyySS_xtKF` | FOV[4] `[x25,#0x20]`，`ldp x0,x1,[x8]` | String（两寄存器） |
| 5 | `0x1001afafc` | `…encode_6forKeyyqd___xtKSE…` | FOV[5] `[x25,#0x24]`，`ldrb w8,[x24,x8]`→`sturb [x29,#-0x46]` | x4=`0x1001d2d44`（`AnnotationType` accessor），x3=`0x100b260ce8`（其 Encodable 一致性） |
| 6 | `0x1001afb40` | 同 | FOV[6] `[x25,#0x28]` | x4=`0x1001d2d84`（`AnnotationColor` accessor），x3=`0x100b260c58` |
| 7 | `0x1001afb70` | **`$ss22KeyedEncodingContainerV15encodeIfPresent_6forKeyySSSg_xtKF`** | FOV[7] `[x25,#0x2c]`，`ldp x0,x1,[x8]`（16 B Optional<String>） | String? |
| 8 | `0x1001afba0` | **同上** | FOV[8] `[x25,#0x30]` | String? |
| 9 | `0x1001afc00` | `…encode_6forKeyyqd___xtKSE…` | FOV[9] `[x25,#0x34]`（`ldrsw x20,[x25,#0x34]` @`0x1001afbac`） | x3=`$s10Foundation4DateVMa`（`0x1001afbc0/0x1001afbc4`），x4=`$s10Foundation4DateVSEAAMc` @`0x100b196c8` |
| 10 | `0x1001afc34` | 同 | FOV[10] `[x25,#0x38]` | 同 Date |

⇒ **11/11 站点、tag 0…10 与 FOV index 0…10 完全对齐**（与 §3.2 的 decode 侧同一规律），并额外确认：
- `bookId`（FOV[1]）与 `id`（FOV[0]）**同用 `$s10Foundation4UUIDVSEAAMc`** ⇒ `bookId` 是 `UUID`（不是 `String`），补证 27 §未证实 9 的类型判断在本轮得到 encode 侧的独立复核；
- `SEAAMc` = **S**wift **E**ncodable 一致性；decode 侧的 `SeAAMc`（`0x1001afe38` / `$s10Foundation4UUIDVSeAAMc` @`0x100b19758`）= **S**wift **D**ecodable 一致性（`SE` / `Se` 仅大小写之差，mangled 区分）。

### 5.2 为什么仍「未证实」的那一半

`$s10Foundation4UUIDVSEAAMc` 是 `*UND*`（`syms.txt`）⇒ 该一致性的实现体在 **Foundation dylib**（本机在 dyld shared cache 内，无法从该镜像读取）。故「`UUID` 在 JSON 里长什么样」（大小写、是否带连字符、是否走 `uuidString`）**不在本镜像的字节里**，不能声称已证实。能证实的只是：**本二进制在这两个站点上没有任何自研的 UUID↔String 转换**（除了把 16 B 值交给通用 `encode<qd__>(_:forKey:)` 之外没有额外指令）。

---

## 6. 更正

| # | 原表述（位置） | 更正（附证据） |
|---|---|---|
| 1 | 工具说明：「`python3 /tmp/txtr/r260_dump.py <lo> <hi>` 首选」 | **该脚本在 lo/hi 的公共十六进制前缀 < 5 位时会静默截断**：`stream()` 取 `pref = s[:max(k,5)]` 后 `rg '^pref'`，凡地址前 5 位与 `lo` 不同者全部漏掉。实例：`r260_dump.py 0x1001afc70 0x1001b0334` 只回了 `≤0x1001afffc` 的指令（`pref='1001a'`），**0x1001b0000 之后的 205 条指令被吃掉了**；补 dump 后才是完整 `0x6c4` 的函数体。⇒ 本轮新增 `r292_dump2.py`（按地址过滤，不依赖前缀）。**跨 0x1000 边界或跨 0x10000 边界的 dump 必须核对行数 ≠ 函数字节数/4 时重新分段。** |
| 2 | 补证 27 §4.3 表 #2：「前置 `0x1001afa00 bl 0x1001bca64` = TextAnnotation 的 metadata accessor」被当作「#2 的类型实参来源」 | 精确化：`0x1001afa00` 的 `0x1001bca64` 取的是 **`TextAnnotation` 自身 metadata（x25）**，只用于读 FOV[1]（`0x1001afa08 ldrsw x8,[x25,#0x14]`）；**真正的字段类型实参是 x3 = `$s10Foundation4UUIDVMa`（`0x1001af9b0`）与 x4 = `$s10Foundation4UUIDVSEAAMc`（`0x1001af9d0`）**，由 #1 站点（`id`）算好后**复用寄存器**（`0x1001afa20 mov x3,x26` / `0x1001afa24 mov x4,x27`）。结论（bookId 是 UUID）不变，来源改写。 |
| 3 | 补证 25 §闭合 2：Incomplete 结构体「前缀静态」只举 5 例，未给比例 | 本轮全量：`__swift5_types` 共 481 个 struct 描述符 → 468 个有静态 metadata 槽 → **413 个可读 VWT（125 Incomplete）**；其余 55 个的 VWT 槽是 dyld **bind**（如 `_$sBbWV+0x729`、`_$sytWV+0x9b0`），读不到静态 VWT flags（见 §未证实 1）。125 中 **119 prefix + 6 单字段 `[0]`，异常 0**。 |
| 4 | 补证 25 §未证实 3 / 补证 27 §未证实 6：「`swift_initStructMetadata` 可能是 6.3 且算法有改动」 | **6.2 与 6.2.1 的 `Metadata.cpp`（8225 行）与 `MetadataValues.h`（3061 行）`diff` 为空**；工具链 `DTXcode=2611 / 17B100 / iphoneos26.1`（Xcode 26.1）⇒ 不存在「6.3 且算法被改」的可疑面。 |

## 7. 未证实

1. **55 个 struct 描述符无法静态分类**（覆盖度缺口）：`0x1009d9000 ReaderSettingsProfiles`、`0x1009d8654 OfflineHTTPClient`、`0x1009d8c98 SystemSwipeBackEnabler`、`0x1009d7488 URLResourceKey`、`0x1009da144 FinishedStatusPill` 等；它们的 metadata 记录（Kind `0x200`、Description 指向对应描述符）**VWT 槽是 dyld bind 到外部 VWT 符号**（`md-8` 处如 `('bind', 1833, '_$sBbWV')`、`('bind', 2480, '_$sytWV')`），因此读不到 `size/stride/flags` ⇒ 无法判断是否 Incomplete、也无法核 静态偏移向量。**待验证**：这些可能是「VWT 由外部 dylib 提供」的特殊类型（或 `meta_of` 启发式的假阳性槽），需用 `__swift5_types` 的 「relocated metadata」或 `__swift5_type_metadata` 段另路解析。
2. **126 个 `swift_initStructMetadata` 调用点 vs 125 个 Incomplete 结构体的 1 个差值未定位**（推测：某个结构体被两个 specialization 各调一次，或其中有 1 个属泛型化结构体）。
3. **补证 27 未证实 2–5 本轮未推进**：`0x1001ce9bc`（byFormat/v1 双键读取入口）、`0x1001ccb88`（数值夹取上下界公式）、`0x100029a38`（`0x1001cd6c8` 处是 assert 还是占位）、`usesTXTSpacing`（`ReaderSettings + 0x28`）的运行期默认值。**未证实 1（`0x1001f27c8` 语义）已收敛到「NSFileManager 目录清理、不写 UserDefaults」**（§9），残留「传入字典的用途」与「被枚举目录的 `NSSearchPathDirectory` 实参」两点。
4. **`bookId` 的 UUID → JSON 字符串形态**（补证 27 未证实 9 的残留）：一致性实现体是 `*UND*`（Foundation），本镜像只能证「零自研转换」（§5.2）。若需钉死，必须看 Foundation 的 `UUID.encode(to:)`（swift-corelibs-foundation 源码里是 `uuidString` 大写形式，属文档/源码级证据，不是本二进制）。
5. **`TextAnnotation` 到底由 22 个 `JSONEncoder` 实例中的哪一个编码未定**：22 个 `encode` 站点里只有 2 个额外设了 `.sortedKeys`（`0x100084548`、`0x1000f8148`），一个在 `0x1001b5118`（长 `0x6cc`，其 `0x1001b53c4 bl 0x100971e1c`）；从 `0x1001b5118` 的指令看向一个带 `x0 = 0x100b73c48`（某类型的 metadata）+ `0x1001d60b70`（某 `Encodable` witness）的泛化封装，**尚未确认它编码的是不是 `TextAnnotation`**（需解开 `0x1001d60b70` 与 `0x1001d6xx` 这批"见证表/函数"归属）。
6. **`keyEncodingStrategy` 的结论依赖「符号未导入」这一静态事实**：Swift 里没有 ObjC 旁路（`JSONEncoder` 非 `@objc`），但如果有人通过 `Mirror`/`unsafeBitCast` 改实例内存也不是不可能——本报告在「正常 Swift 代码」范围内结论成立（**推断**：无任何符号引用即无任何合法调用点）。

## 8. 本轮脚本与关键命令

```sh
cd /tmp/txtr
# ① 前缀静态全量量化（§1）
python3 r292_prefixstatic.py            # 413 struct（288 full / 125 Incomplete）→ 119 prefix + 6 单字段，ANOMALY 0
# ② swift_initStructMetadata 调用点 + flags（§2.2）
rg -N --no-heading -B4 'bl\s+0x100976fb8' full.asm > r292_ism_ctx.txt   # 126 块；w1=0x100 ×117，x1=0x0 ×9
# ③ Mach-O / Info.plist 版本取证（§2.1）
python3 -c "…struct.unpack_from('<IIIIIIII',d,0)…"   # LC_BUILD_VERSION platform=2 minos=17.0.0 sdk=26.1.0
python3 -c "import plistlib;plistlib.load(open('/tmp/txtr/Payload/txt-reader.app/Info.plist','rb'))"   # DTXcode 2611 / 17B100
# ④ swift-6.2 vs 6.2.1 源码一致性（§2.3）
diff r262_Metadata_swift-6.2-RELEASE.cpp r262_Metadata_swift-6.2.1-RELEASE.cpp   # rc=0（8225 行全同）
diff r262_MV_swift-6.2-RELEASE.h      r262_MV_swift-6.2.1-RELEASE.h            # rc=0（3061 行全同）
# ⑤ TextAnnotation.init(from:) 逐指令（§3，注意 r260_dump 截断坑）
python3 r260_dump.py 0x1001afc70 0x1001b0000 /tmp/txtr/r292_initfrom.txt
python3 r292_dump2.py 0x1001b0000 0x1001b0334 > /tmp/txtr/r292_initfrom3.txt
# ⑥ encode(to:) 复核（§5.1）
python3 r260_dump.py 0x1001af900 0x1001afc70 /tmp/txtr/r292_encode.txt
# ⑦ JSONEncoder 导入符号 + 全文件字符串反证（§4）
rg 'JSONEncoder|JSONDecoder' syms.txt
for s in keyEncodingStrategy keyDecodingStrategy convertToSnakeCase useDefaultKeys; do rg -a -c "$s" Payload/txt-reader.app/txt-reader; done
rg -N --no-heading 'bl\s+0x100971df8|bl\s+0x100971e10|bl\s+0x100971e1c' full.asm
```

**本轮新增脚本（`/tmp/txtr/`）**
- `r292_prefixstatic.py`：`__swift5_types` 全量 struct 静态偏移向量模式分类（full/prefix/ANOMALY/no-zero）+ 首个 0 字段类型分布。
- `r292_dump2.py`：按地址区间直接过滤 `full.asm` 的 dump（修 `r260_dump.py` 前缀截断坑）。
- 行内一次性：`r292_ism_ctx.txt` 统计、Mach-O/Info.plist 解析、`r292_initfrom3.txt`、`r292_encode.txt` 复核、stub→call 站点统计（`stubmap.json`）。

**本轮 dump 文件（`/tmp/txtr/`）**：`r292_initfrom.txt`（`0x1001afc70..0x1001b0000`）、`r292_initfrom3.txt`（`0x1001b0000..0x1001b0334`）、`r292_initfrom_full.txt`（整段 432 行，`r292_dump2.py` 产物）、`r292_encode.txt`（`0x1001af900..0x1001afc70`）、`r292_f27c8.txt`（`0x1001f27c8..0x1001f2f40`，§9）、`r292_ism_ctx.txt`（126 个 `swift_initStructMetadata` 调用点上下文）、`r292_enc_sites.txt`（22 个 `JSONEncoder.encode` 站点）。
**本轮抓取的 swift 源码（`/tmp/txtr/`）**：`r292_GenStruct.cpp`（swift-6.2-RELEASE `lib/IRGen/GenStruct.cpp`，1767 行）、`r292_StructLayout.h`（`lib/IRGen/StructLayout.h`，492 行）。

---

## 9. 附带收敛（补证 27 未证实 1 的一半）：写端尾段 `0x1001f27c8` 是**文件系统清理函数**，不写 `UserDefaults`

- 体量：`0x1001f27c8..0x1001f2f40`（长 `0x778`），本轮整段 dump `r292_f27c8.txt`（477 行）。
- **它引用的全部 ObjC selector（4 个，穷举）**：经 `ldr x1,[…]` → `rebase->0x100ab…` 读出字符串原文：

```
0x100ab633e  defaultManager                                        （×3）
0x100ab57b0  URLsForDirectory:inDomains:
0x100ab60c5  contentsOfDirectoryAtURL:includingPropertiesForKeys:options:error:
0x100ab81bd  removeItemAtURL:error:
```

  ⇒ 是 `FileManager` 枚举目录 + 删除条目的套路；**没有 `setObject:forKey:` / `objectForKey:` / `NSUserDefaults` 的任何 selector**（4 个之外再无别的 `objc_msgSend` selector 载荷）⇒ **不可能写 `reader.settings.v1`**。

- **它用到的 Swift 符号**（`r292_f27c8.txt` 全部 `bl`）：
  - `$s10Foundation3URLVMa` / `…URLV22appendingPathComponent_11isDirectoryACSS_SbtF`（`0x1001f2aa4`）/ `…URLV19_bridgeToObjectiveCSo5NSURLCyF`（`0x1001f2abc`、`0x1001f2de4`）/ `…URLV17lastPathComponentSSvg`（`0x1001f2bac`、`0x1001f2d00`）；
  - `$s10Foundation4DateVACycfC`（`0x1001f2910`、`0x1001f2998`）+ `…DateV17timeIntervalSinceySdACF`（`0x1001f2960`）⇒ **按时间差过滤**；
  - `$sSS9hasSuffixySbSSF`（`0x1001f2bcc`）+ `$sSS5index_8offsetBy07limitedC0…`（`0x1001f2c18`）+ `$sSSySsSnySS5IndexVGcig` + `$sSS14_fromSubstringySSSshFZ`（`0x1001f2c60`）⇒ **按后缀裁掉扩展名**；
  - `$s10Foundation4UUIDV10uuidStringACSgSSh_tcfC`（`0x1001f2c84`）⇒ 把某字符串按 `UUID(uuidString:)` 解析（失败为 nil）；
  - `$ss6HasherV5_seedABSi_tcfC` / `$sSS4hash4intoys6HasherVz_tF` / `$ss6HasherV9_finalizeSiyF` / `$ss27_stringCompareWithSmolCheck__9expecting…`（`0x1001f2d24..0x1001f2d90`）⇒ **String 的哈希查找**（Set/Dictionary 命中判定）；
  - `$sSa10FoundationE36_unconditionallyBridgeFromObjectiveCySayxGSo7NSArrayCSgFZ`（`0x1001f2a40`、`0x1001f2b1c`）⇒ 把 `NSArray` 结果桥成 Swift 数组（目录条目）；
  - 错误路径：`$s10Foundation22_convertNSErrorToErrorys0E0_pSo0C0CSgF` + `swift_willThrow`（`0x1001f2e30/0x1001f2e40`、`0x1001f2ec4/0x1001f2ed4`）。
- **推断（依据：以上符号组合 + 调用点传入的 `[String:String]`）**：这是「**枚举目录 → 取文件名 → 去扩展名 → `UUID(uuidString:)` 解析 → 用哈希集合（很可能就是传入的字典的 keys）判定 → `timeIntervalSince` 判过期 → `removeItemAtURL:error:` 删除**」的**清理/GC** 例程；补证 27 §1.7 尾段「`defaults === .standard` 时把首个格式的 ReaderSettings 派生成 `[String:String]` 再交给它」因此更可能是「**顺手清掉不属于当前集合的残留文件**」，而不是「旧档镜像」。
- **仍未证实**：传入字典的确切用途（保留名单 vs 名字映射）、被枚举的具体目录常量（`URLsForDirectory:inDomains:` 的 `NSSearchPathDirectory` 实参在 `0x1001f29d4..0x1001f2a24` 的 `objc_msgSend` 之前构造，本轮未逐指令展开）。

---

**本轮闭合 / 未证实计数**：闭合 **5** 条（补证 25 未证实 3、4；补证 27 未证实 6、7、8），另把补证 27 未证实 1 收敛到「非 UserDefaults 写入、是文件清理」（未完全闭合，记入未证实）。未证实 **6** 条（补证 27 未证实 1（已收敛一半）、2、3、4、5、9（收窄））+ 本轮新增 **3** 条（§7 第 1、2、5 条）= **9 条**。
