# EPUB 完整实现 · 补证 25：`TextAnnotation` 11 字段偏移静态闭合（完成函数 `0x1001bca78` + 11 项 TypeLayout 数组 + `swift_initStructMetadata` 6.2 算法 + 两次二进制内校验）

- 轮次：第 262 轮（EPUB 补证 25）
- 时间：2026-12-18（起始）/ 2026-12-18 深夜（成稿，UTC+8；中途网络错误 TLS-1200 中断一次，已续跑）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）
- 函数边界来源：`/tmp/txtr/r176_fstarts.json`（LC_FUNCTION_STARTS，30460 条）
- 依据：`/tmp/txtr/full.asm`、`/tmp/txtr/stubmap.json`、`/tmp/txtr/r171_fixups.pkl`（经 `r172_symref.slot_decode`）、外部规范原文（本轮抓取）
- 前序：`EPUB-完整实现-补证24.md`（未证实节 6 条；本轮主攻第 1 条）
- 脚本前缀 `r262_`（`/tmp/txtr/r262_*.py`）

## 结论先行

1. **`TextAnnotation` 的 11 个字段偏移已静态闭合**（闭合补证 24 未证实 1）：完成函数 **`0x1001bca78`**（`r176_fstarts` 第 5585 项，下一个起点 `0x1001bcb38`，函数长 `0xc0`）在 `0x1001bcb14 bl 0x100976fb8`（`stubmap.json`: `swift_initStructMetadata`）之前，把 **11 个 `TypeLayout*`** 逐个写入 `sp+0x8 … sp+0x58`，入参 `x0 = 静态 metadata 0x100b735e0`、`w1 = 0x100`、`w2 = 0xb (11)`、`x3 = sp+0x8`（fieldTypes 数组）、`x4 = metadata+0x10`（fieldOffsets 向量）。
2. **11 项数组逐槽与补证 24 的 11 个字段**（`id/bookId: UUID`、`startOffset/length: Int`、`selectedText: String`、`type: AnnotationType`、`color: AnnotationColor`、`note/chapterTitle: Optional<String>`、`createdAt/updatedAt: Date`）**顺序一一对应**（见 §1.4 表；每条都给出「谁被写进哪个 sp 槽」的那条指令地址）。
3. **7/11 项的 TypeLayout 数值来自本二进制的字节原文**：`0x100980aa8`（size 16/stride 16/flags `0x00010007`/align 8/extra `0x7fffffff` = **String**）、`0x100980ac0`（size 1/align 1/flags `0x00200000` HasEnumWitnesses/extra **254** = **AnnotationType**，256−2）、`0x100980ad8`（size 1/extra **252** = **AnnotationColor**，256−4）、`0x100980af0`（size 16/align 8/flags `0x02210007`/extra `0x7ffffffe` = **Optional\<String\>**，恰为 String 的 extra−1）；`Int` 走 GOT `0x100b1c538` = bind **`_$sBi64_WV`**（`add x8,x8,#0x40` ⇒ `TypeLayout = VWT+0x40`）。**后两项 extra 的「−1」关系是 String↔Optional\<String\> 的算术自证**（Optional 用掉一个 extra inhabitant）。
4. **UUID / Date 的尺寸不是静态常量**（它们来自 Foundation，本模块只调 `…VMa` 访问器），本轮给出**二进制内旁证**：`0x10016a060 bl $s10Foundation4DateV3nowACvgZ` → `0x10016a078 stur x0,[x8,#-0x100]`（Date 值只占 **1 个寄存器 = 8 B**）；`0x1001b8e34 bl $s10Foundation4UUIDV4uuids5UInt8V_A15Ftvg` → `0x1001b8f00 lsr x7,x0,#56` 与 `0x1001b8f04 lsr x8,x1,#56`（UUID 内容占 **2 个寄存器 = 16 B**），并在 `0x1001b8f4c bl $s10Foundation4UUIDV4uuidACs5UInt8V_A15Ft_tcfC` 用这 16 B 重建 UUID。
5. **算法口径**：`w1 = 0x100` = `StructLayoutFlags::IsVWTMutable`，`AlgorithmMask = 0xff` 取到 `0x00` = **`Swift5Algorithm`**（`r262_MV_swift-6.2-RELEASE.h:1639-1649`）；`swift_initStructMetadata` 5 参签名（`structType, layoutFlags, numFields, fieldTypes, fieldOffsets`）见 `r262_Metadata_swift-6.2-RELEASE.cpp:2924-2936`，布局循环 = `performBasicLayout`（同文件 `:2321-2369`）：`size = roundUp(size, elt.flags.getAlignmentMask()); fieldOffsets[i] = size; size += elt.size; alignMask = max(...)`，初值 `{size 0, stride 0, align 1, POD}`（同文件 `:2300-2302`）。
6. **仿真在二进制内做了两次校验，全部严丝合缝**（`r262_sim.py`）：(a) `ReaderSettings` 21 字段 → 复现静态偏移 `[0,8,24,32,40,48,56,64,72,73,74,75,80,96,100,104,144,184,188,192,193]`、size 194/stride 200；**21/21 MATCH**；(b) `ReaderBackgroundDesign` 4 字段 → 复现 `[0,8,16,24]`、size 40；**4/4 MATCH**。
7. **仿真结果（`TextAnnotation`）**：`id 0x00 / bookId 0x10 / startOffset 0x20 / length 0x28 / selectedText 0x30 / type 0x40 / color 0x41 / note 0x48 / chapterTitle 0x58 / createdAt 0x68 / updatedAt 0x70`，**size = 0x78 = 120、stride = 0x78、align 8**（`0x70+8 = 0x78` 恰好闭合，无需尾部填充）。结论与补证 24 的「推断」一致，本轮把它升级为**有指令/字节/算法三重依据的静态结论**，且**对 UUID 的 align 不敏感**（alignMask 0 或 7 结果完全相同，见 §1.11）。

## 素材与方法

- 主二进制只读切片（13414976 B），vaddr → fileoff = `vaddr − 0x100000000`。
- 反汇编：`r260_dump.py`（流式 `rg` 扫 `full.asm` + `r197_dump2._annot` 折叠 adrp/add/ldr-GOT 与 bl 目标），本轮 dump 落盘 `r262_comp.txt` / `r262_uuiduse.txt`。
- GOT/绑定符号：`r172_symref.slot_decode(va)`（chained fixup：bit63=1 ⇒ bind，低 24 位 = imports 序号）+ `stubmap.json`（1860 条 stub → 符号名）。
- 类型表：`r228_typeref` / `r255_layout.fldtype` / `r255_layout.meta_of` / `r255_layout.vwt`（`vwt(md)` 读 `md-8` → VWT，再读 `+0x40/+0x48/+0x50/+0x54`）。
- 外部规范原文（本轮抓取，落 `/tmp/txtr/`）：
  - `r262_Metadata_swift-6.2-RELEASE.cpp`（swiftlang/swift tag `swift-6.2-RELEASE`，`stdlib/public/runtime/Metadata.cpp`）
  - `r262_MV_swift-6.2-RELEASE.h`（同 tag，`include/swift/ABI/MetadataValues.h`）
  - `r262_Metadata.h` / `r262_Metadata62.h`（同 tag，`include/swift/ABI/Metadata.h`）
  - 版本依据：`LC_BUILD_VERSION` = platform 2（iOS）/ minos 11.0.0 / **sdk 0x1a0100 = 26.1**（`r262_*` 脚本读 load command）；且 5 参 `swift_initStructMetadata`（含 `StructLayoutFlags`）自 **swift-6.1-RELEASE** 起就存在（本轮另抓 `swift-6.1-RELEASE` 的 `Metadata.cpp:3059-3063` 核对签名一致），故 6.2 源码与该二进制的运行时 ABI 对得上。

## 闭合项

### 闭合 1（补证 24 未证实 1）：`TextAnnotation` 11 个字段偏移不再「只能靠推断」

#### 1.1 补完入口：描述符 → 完成函数

`txt_reader.TextAnnotation` 描述符 `0x1009d8e54` 的 `kindSpecificFlags = 1`（`SingletonMetadataInitialization`），其尾部 `+0x24` 的相对指针 `rel = 0xff7e3c00` → **`0x1001bca78`**（补证 24 §5.2 已定位；本轮确认 `0x1001bca78` 是 `r176_fstarts.json` 第 5585 项，下一个函数起点 `0x1001bcb38`，长度 `0xc0 = 192 B`）。静态 metadata `0x100b735e0` 的 VWT `0x100b73568` 为 `size=0/stride=0/flags=0x00400000(Incomplete)` ⇒ 偏移向量 11 项静态全 0，必须靠该完成函数在运行时算。

#### 1.2 完成函数 `0x1001bca78` 全量反汇编（49 条，`r262_comp.txt`）

```
1001bca78 sub     sp, sp, #0x80
1001bca7c stp     x20, x19, [sp, #0x60]
1001bca80 stp     x29, x30, [sp, #0x70]
1001bca84 add     x29, sp, #0x70
1001bca88 mov     x19, x0                                  ; x19 = 静态 metadata (0x100b735e0)
1001bca8c mov     w0, #0x13f
1001bca90 bl      0x100972824                               ; IMPORT $s10Foundation4UUIDVMa  (Foundation.UUID 元数据访问器)
1001bca94 cmp     x1, #0x3f                                 ; 返回状态 > 0x3f ⇒ 未完成/需阻塞
1001bca98 b.hi    0x1001bcb24
1001bca9c ldur    x8, [x0, #-0x8]                           ; VWT = metadata[-8]
1001bcaa0 add     x8, x8, #0x40                             ; TypeLayout = VWT + 0x40
1001bcaa4 stp     x8, x8, [sp, #0x8]                        ; 槽0 = UUID，槽1 = UUID   <- 两次写同一寄存器
1001bcaa8 adrp    x8, 0x100b1c000
1001bcaac ldr     x8, [x8, #0x538]                          ; [0x100b1c538] = bind _$sBi64_WV (Builtin.Int64 的 VWT)
1001bcab0 add     x8, x8, #0x40                             ; TypeLayout(Int) = VWT(Int)+0x40
1001bcab4 adrp    x9, 0x100980000
1001bcab8 add     x9, x9, #0xaa8                            ; x9 = 0x100980aa8 (TypeLayout String)
1001bcabc stp     x8, x8, [sp, #0x18]                       ; 槽2 = Int，槽3 = Int
1001bcac0 adrp    x8, 0x100980000
1001bcac4 add     x8, x8, #0xac0                            ; x8 = 0x100980ac0 (TypeLayout AnnotationType)
1001bcac8 adrp    x10, 0x100980000
1001bcacc add     x10, x10, #0xad8                          ; x10 = 0x100980ad8 (TypeLayout AnnotationColor)
1001bcad0 stp     x9, x8, [sp, #0x28]                       ; 槽4 = String，槽5 = AnnotationType
1001bcad4 adrp    x8, 0x100980000
1001bcad8 add     x8, x8, #0xaf0                            ; x8 = 0x100980af0 (TypeLayout Optional<String>)
1001bcadc stp     x10, x8, [sp, #0x38]                      ; 槽6 = AnnotationColor，槽7 = Optional<String>
1001bcae0 str     x8, [sp, #0x48]                           ; 槽8 = Optional<String>
1001bcae4 mov     w0, #0x13f
1001bcae8 bl      0x1009727c4                               ; IMPORT $s10Foundation4DateVMa  (Foundation.Date 元数据访问器)
1001bcaec cmp     x1, #0x3f
1001bcaf0 b.hi    0x1001bcb24
1001bcaf4 ldur    x8, [x0, #-0x8]                           ; VWT(Date)
1001bcaf8 add     x8, x8, #0x40                             ; TypeLayout(Date)
1001bcafc stp     x8, x8, [sp, #0x50]                       ; 槽9 = Date，槽10 = Date
1001bcb00 add     x3, sp, #0x8                              ; x3 = fieldTypes 数组基址
1001bcb04 add     x4, x19, #0x10                            ; x4 = metadata + 0x10 = fieldOffsets 向量
1001bcb08 mov     x0, x19                                   ; x0 = self (StructMetadata)
1001bcb0c mov     w1, #0x100                                ; w1 = StructLayoutFlags = 0x100 (IsVWTMutable)
1001bcb10 mov     w2, #0xb                                  ; w2 = numFields = 11
1001bcb14 bl      0x100976fb8                               ; IMPORT swift_initStructMetadata
1001bcb18 mov     x0, #0x0
1001bcb1c mov     x1, #0x0
1001bcb20 b       0x1001bcb28
1001bcb24 mov     w1, #0x3f                                 ; 失败分支：返回 state=0x3f
1001bcb28 ldp     x29, x30, [sp, #0x70]
1001bcb2c ldp     x20, x19, [sp, #0x60]
1001bcb30 add     sp, sp, #0x80
```

中文解释（三条要点）：

- `0x1001bca9c/0x1001bcaa0`（以及 `0x1001bcaf4/0x1001bcaf8`）**就是 IRGen 取 `TypeLayout` 的标准手法**：`TypeLayout` 是 `ValueWitnessTable` 里 `size` 起的那个前缀，故 `TypeLayout = *(md-8) + 0x40`。本二进制里 `+0x40 = size / +0x48 = stride / +0x50 = flags / +0x54 = extraInhabitantCount`（§1.5 的 24 B 字节原文与 §1.6 的 VWT 读法都能对上）。
- `0x1001bca94 / 0x1001bcaec` 的 `cmp x1,#0x3f; b.hi` = metadata 访问器返回 `(metadata, state)` 的「完成度」检查：`state <= 0x3f` 才可用（失败分支 `0x1001bcb24` 返回 `state = 0x3f`）。
- `0x1001bcb0c mov w1,#0x100` 是**新版 ABI 的第 2 个参数 `StructLayoutFlags`**（不是 numFields），`w2 = 0xb = 11` 才是 numFields —— 这解释了补证 24 里「w1=0x100, w2=11」的疑点。

#### 1.3 五个实参（ABI 对表）

| 寄存器 | 值 | 含义（依据） |
|---|---|---|
| x0 | `x19 = 0x100b735e0` | `StructMetadata*`（静态 metadata 记录） |
| w1 | `0x100` | `StructLayoutFlags::IsVWTMutable`（`r262_MV_swift-6.2-RELEASE.h:1648`），`AlgorithmMask=0xff` ⇒ 算法 = `Swift5Algorithm`（`:1641-1644`） |
| w2 | `0xb = 11` | `size_t numFields`（= 描述符 `+0x14 NumFields = 0x0b`，补证 24 §5.2） |
| x3 | `sp+0x8` | `const TypeLayout *const *fieldTypes`（§1.4 的 11 项数组） |
| x4 | `metadata+0x10` | `uint32_t *fieldOffsets`（描述符 `+0x18 FieldOffsetVectorOffset = 2` ⇒ `+0x10` 起） |

签名原文（`r262_Metadata_swift-6.2-RELEASE.cpp:2924-2936`）：

```cpp
void swift::swift_initStructMetadata(StructMetadata *structType,
                                     StructLayoutFlags layoutFlags,
                                     size_t numFields,
                                     const TypeLayout *const *fieldTypes,
                                     uint32_t *fieldOffsets) {
  auto layout = getInitialLayoutForValueType();
  performBasicLayout(
      layout, fieldTypes, numFields,
      [&](size_t i, const TypeLayout *fieldType) { return fieldType; },
      [&](size_t i, const TypeLayout *fieldType, uint32_t offset) {
        assignUnlessEqual(fieldOffsets[i], offset);
      });
```

（`assignUnlessEqual` 说明静态镜像里已有的偏移会被保留、为 0 的项被补齐 —— 与 §闭合 2 的「静态前缀偏移向量」现象互补。）

#### 1.4 11 项 `TypeLayout*` 数组逐槽（写它的指令 + 槽位 + 类型）

| 槽 | sp 偏移 | 写入指令 | 内容 | 字段（补证 24 §5.2 的 FieldRecord 名） |
|---|---|---|---|---|
| 0 | `sp+0x08` | `0x1001bcaa4 stp x8,x8,[sp,#0x8]` | UUID（低字） | `id` |
| 1 | `sp+0x10` | 同上（stp 的第二字） | UUID | `bookId` |
| 2 | `sp+0x18` | `0x1001bcabc stp x8,x8,[sp,#0x18]` | Int | `startOffset` |
| 3 | `sp+0x20` | 同上（stp 的第二字） | Int | `length` |
| 4 | `sp+0x28` | `0x1001bcad0 stp x9,x8,[sp,#0x28]` | `0x100980aa8` = String | `selectedText` |
| 5 | `sp+0x30` | 同上（x8 = `0x100980ac0`） | AnnotationType | `type` |
| 6 | `sp+0x38` | `0x1001bcadc stp x10,x8,[sp,#0x38]` | `0x100980ad8` = AnnotationColor | `color` |
| 7 | `sp+0x40` | 同上（x8 = `0x100980af0`） | Optional\<String\> | `note` |
| 8 | `sp+0x48` | `0x1001bcae0 str x8,[sp,#0x48]` | `0x100980af0` = Optional\<String\> | `chapterTitle` |
| 9 | `sp+0x50` | `0x1001bcafc stp x8,x8,[sp,#0x50]` | Date | `createdAt` |
| 10 | `sp+0x58` | 同上（stp 的第二字） | Date | `updatedAt` |

**11/11 顺序与字段表完全一致**（`stp` 的「同一对寄存器/同一寄存器写两次」正好对应连续两个同类型字段：UUID×2、Int×2、Optional\<String\>×2、Date×2）。

#### 1.5 四个 `TypeLayout` 常量字节原文（24 B = `size u64 | stride u64 | flags u32 | extraInhabitantCount u32`）

| 地址 | 字节原文（hex） | size | stride | flags | alignMask→align | extra | 定性 |
|---|---|---|---|---|---|---|---|
| `0x100980aa8` | `1000000000000000 1000000000000000 07000100 ffffff7f` | 16 | 16 | `0x00010007` | 7 → **8** | `0x7fffffff` | **Swift.String**（IsNonPOD `0x10000` + 对齐 7 + 内联） |
| `0x100980ac0` | `0100000000000000 0100000000000000 00002000 fe000000` | 1 | 1 | `0x00200000` | 0 → 1 | `0xfe` = **254** | **AnnotationType**（`HasEnumWitnesses` `0x200000`；256−254 = **2 个有效 case**） |
| `0x100980ad8` | `0100000000000000 0100000000000000 00002000 fc000000` | 1 | 1 | `0x00200000` | 0 → 1 | `0xfc` = **252** | **AnnotationColor**（256−252 = **4 个有效 case**） |
| `0x100980af0` | `1000000000000000 1000000000000000 07002102 feffff7f` | 16 | 16 | `0x02210007` | 7 → **8** | `0x7ffffffe` | **Optional\<String\>**（IsNonPOD + HasEnumWitnesses + IsAddressableForDependencies `0x02000000`） |

定性依据（三条独立线索）：

- `flags` 位义取自 `r262_MV_swift-6.2-RELEASE.h:161-182`：`AlignmentMask 0x000000FF / IsNonPOD 0x00010000 / IsNonInline 0x00020000 / HasSpareBits 0x00080000 / IsNonBitwiseTakable 0x00100000 / HasEnumWitnesses 0x00200000 / Incomplete 0x00400000 / IsNonCopyable 0x00800000 / IsNonBitwiseBorrowable 0x01000000 / IsAddressableForDependencies 0x02000000`。
- **case 数自证**：`extraInhabitantCount = 256 − 有效值个数` 对单字节、无 witness 的枚举成立；254 ⇒ 2 case（AnnotationType 补证 24 §5.2 记 2 case：highlight/note）、252 ⇒ 4 case（AnnotationColor 记 4 case：yellow/green/blue/pink），且补证 24 已从两枚举的 VWT（`0x100b26c68` / `0x100b26bd8`）读出同样的 size 1 / flags `0x00200000` / extra 254 与 252 —— 常量与 VWT 两侧一致。
- **String ↔ Optional\<String\> 的算术自证**：`0x7fffffff` vs `0x7ffffffe` 恰好差 1（`Optional` 把 payload 的一个 extra inhabitant 用作 `nil` 判别）；且 `0x100980af0` 带 `HasEnumWitnesses`（Optional 是枚举）而 `0x100980aa8` 不带（String 是结构体）。这条关系把「谁是谁」钉死。

#### 1.6 `Int` 的 TypeLayout（外部 VWT，本二进制内只有 GOT 绑定）

```
1001bcaa8 adrp x8, 0x100b1c000
1001bcaac ldr  x8, [x8, #0x538]      ; slot_decode(0x100b1c538) = ('bind','_$sBi64_WV')
1001bcab0 add  x8, x8, #0x40         ; TypeLayout(Int) = Builtin.Int64 的 VWT + 0x40
```

`_$sBi64_WV` = `Builtin.Int64` 的 value witness table（mangling 后缀 `WV`），落在 libswiftCore（本二进制只有 bind，没有数值可读）。**二进制内可核的等价证据**：`ReaderSettings` 的静态偏移向量（`0x100b26488` 起）里 `fontSize`(Double)@0 → `fontFamily`(String)@8 → `lineSpacing`@24，以及 `ReaderPageRenderData` 等结构；`Int` 的 8 B / align 8 与 Double 同宽，且 `TextAnnotation` 的 `startOffset/length` 落在与 `Book`/`EbookLocation.section` 同一族（`Si` typeref）字段上。**保守写法**：`Int` 的 8/8 在 §1.9 的 `ReaderSettings` 校验里只作为「8 字节、8 对齐」出现，若假设错则该校验会失败（它没失败）。

#### 1.7 `UUID` / `Date`：不是静态常量，但有二进制内旁证（外部 ABI 定值）

两者都属于 Foundation（跨模块、非 `@frozen`），本模块只通过 `…VMa` 访问器在运行时取 `TypeLayout`（`0x1001bca90`、`0x1001bcae8`）。**补证 24 之所以结论只能写「推断」，正是因为这两个尺寸不在镜像里**。本轮补上二进制内旁证：

**Date = 8 B（单寄存器可装载）**
```
10016a060 bl      0x100972794      ; IMPORT $s10Foundation4DateV3nowACvgZ  (Date.now)
10016a064 ldrsw   x8, [x22, #0x2c]
10016a068 add     x8, x25, x8
10016a06c bl      0x100972794      ; Date.now 第二次
10016a070 bl      0x100973ff4      ; SwiftUI.Color.clear
10016a074 sub     x8, x29, #0xa0
10016a078 stur    x0, [x8, #-0x100]  ; Date.now 的返回值整体只写 1 个 8 B 字
10016a07c mov     x0, #0x0
10016a080 bl      0x1009727c4       ; $s10Foundation4DateVMa
10016a084 mov     x19, x0
10016a088 ldur    x8, [x0, #-0x8]   ; VWT
10016a08c ldr     x20, [x8, #0x38]  ; VWT+0x38 = storeEnumTagSinglePayload
```
⇒ `Date.now` 的结果用 `stur x0` 一次 8 B 写完，随后又取 Date 的 VWT+0x38（`storeEnumTagSinglePayload`，把 Date 装进 `Date?`）—— **Date 是 1 个字（8 B）、Double 载荷**。

**UUID = 16 B（两寄存器）**
```
1001b8e34 bl      0x10097280c      ; IMPORT $s10Foundation4UUIDV4uuids5UInt8V_A15Ftvg (UUID.uuid -> (UInt8 ×16))
...
1001b8f00 lsr     x7, x0, #56      ; 高半（x0）第 8 个字节
1001b8f04 lsr     x8, x1, #56      ; 低半（x1）第 8 个字节
1001b8f08 lsr     x10, x1, #48
...
1001b8f24 strb    w8, [sp, #0x7]   ; 逐字节铺到 sp[0..7]
1001b8f40 strb    w1, [sp]
1001b8f4c bl      0x100972800      ; $s10Foundation4UUIDV4uuidACs5UInt8V_A15Ft_tcfC (UUID(uuid:))
```
⇒ UUID 的内容按 **(x0, x1) 两个 64 位字**返回/搬运（16 字节），随后用 `UUID(uuid:)` 重建。

**敏感性**：`alignMask(UUID)` 取 0（align 1）或 7（align 8）对 §1.10 的 11 个偏移**完全无影响**（`r262_sim.py` 末段实跑两种假设，输出逐字相同）—— 因为两个 UUID 字段都在 8 字节对齐位置上、其后紧跟 8 对齐的 Int。`Date` 同理（`0x68`、`0x70` 均为 8 的倍数，且结构最终对齐由 String/Optional 的 `alignMask=7` 主导）。**所以 §1.10 的偏移表只依赖「UUID 16 B、Date 8 B」，不依赖它们的具体对齐值。**

#### 1.8 运行时算法原文（swift-6.2，`r262_Metadata_swift-6.2-RELEASE.cpp:2321-2369`）

```cpp
static void performBasicLayout(TypeLayout &layout, ElementType *elements,
                               size_t numElements, GetLayoutFn &&getLayout,
                               SetOffsetFn &&setOffset) {
  size_t size = layout.size;
  size_t alignMask = layout.flags.getAlignmentMask();
  ...
  for (unsigned i = 0; i != numElements; ++i) {
    const TypeLayout *eltLayout = getLayout(i, elt);
    size = roundUpToAlignMask(size, eltLayout->flags.getAlignmentMask());
    setOffset(i, elt, size);                     //  -> fieldOffsets[i]
    size += eltLayout->size;
    alignMask = std::max(alignMask, eltLayout->flags.getAlignmentMask());
    ...
  }
  bool isInline = ValueWitnessTable::isValueInline(isBitwiseTakable, size, alignMask + 1);
  layout.size = size;
  layout.flags = ValueWitnessFlags().withAlignmentMask(alignMask)...;
  layout.extraInhabitantCount = 0;
  layout.stride = std::max(size_t(1), roundUpToAlignMask(size, alignMask));
}
```
初值（同文件 `:2300-2302`）：`getInitialLayoutForValueType() = {0, 0, ValueWitnessFlags().withAlignment(1).withPOD(true), 0}` ⇒ `size=0, alignMask=0`。`roundUpToAlignMask(x, m) = (x + m) & ~m`。

#### 1.9 算法在本二进制内的两次校验（`r262_sim.py`）

| 校验对象 | 字段 TypeLayout 输入（size / alignMask） | 仿真输出 | 二进制静态偏移向量 | 结果 |
|---|---|---|---|---|
| `ReaderSettings`（metadata `0x100b26478`，VWT size 194 / stride 200） | D 8/7, String 16/7, D 8/7, D 8/7, B 1/0, D 8/7, D 8/7, D 8/7, B 1/0, B 1/0, B 1/0, B 1/0, String 16/7, UInt32 4/3, UInt32 4/3, RBD 40/7, RBD 40/7, UInt32 4/3, UInt32 4/3, B 1/0, B 1/0 | `[0,8,24,32,40,48,56,64,72,73,74,75,80,96,100,104,144,184,188,192,193]`，size 194 / stride 200 | 同左（补证 24 §5.1） | **21/21 MATCH** |
| `ReaderBackgroundDesign`（metadata `0x100b27810`，VWT size 40 / stride 40） | 枚举 1/0, D 8/7, D 8/7, Optional\<String\> 16/7 | `[0,8,16,24]`，size 40 | 同左（补证 24 §5.3） | **4/4 MATCH** |

这两次校验覆盖了「1 字节枚举带 7 字节填充」「String 16/8」「Optional\<String\> 16/8」「4 字节字段」「40 字节嵌套结构」全部形态，且 **ReaderSettings 21 字段全中** —— 认为 `performBasicLayout` 复刻口径可信。

#### 1.10 仿真结果：`TextAnnotation` 11 个偏移（`r262_sim_out.txt`）

| # | 字段 | 类型 | size | alignMask | **偏移** | 累计后 size |
|---|---|---|---|---|---|---|
| 0 | `id` | Foundation.UUID | 16 | 7 | **0x00** | 16 |
| 1 | `bookId` | Foundation.UUID | 16 | 7 | **0x10** | 32 |
| 2 | `startOffset` | Swift.Int | 8 | 7 | **0x20** | 40 |
| 3 | `length` | Swift.Int | 8 | 7 | **0x28** | 48 |
| 4 | `selectedText` | Swift.String | 16 | 7 | **0x30** | 64 |
| 5 | `type` | AnnotationType（2 case 枚举） | 1 | 0 | **0x40** | 65 |
| 6 | `color` | AnnotationColor（4 case 枚举） | 1 | 0 | **0x41** | 66 |
| 7 | `note` | Optional\<String\> | 16 | 7 | **0x48** | 88 |
| 8 | `chapterTitle` | Optional\<String\> | 16 | 7 | **0x58** | 104 |
| 9 | `createdAt` | Foundation.Date | 8 | 7 | **0x68** | 112 |
| 10 | `updatedAt` | Foundation.Date | 8 | 7 | **0x70** | 120 |

**size = 120 (0x78) / stride = 120 (0x78) / alignMask = 7 (align 8)**。核对点：`#1 0x10`（UUID 16 B）、`#4 0x30`（Int×2 后 8 对齐）、`#5 0x40`（String 后紧接 1 字节枚举）、`#6 0x41`（1 字节）、`#7 0x48`（`0x41+1 = 0x42` → 向上取 8 对齐 = `0x48`，**这 6 字节填充是表里唯一一次对齐填充**）、`#10 0x70 + 8 = 0x78` 恰好收尾（无尾部填充）。

**与补证 24「推断」的比对**：补证 24 §未证实 1 猜的正是 `0,0x10,0x20,0x28,0x30,0x40,0x41,0x48,0x58,0x68,0x70` / size 120 —— **本轮仿真逐项相同**，且现在每条都有来源（§1.4 的写数组指令 + §1.5 的常量字节 + §1.2 的 11 计数 + §1.8 的算法 + §1.9 的两次校验）。

#### 1.11 敏感性验算

- UUID `alignMask` 取 0 或 7：11 项偏移与 size 全同（`r262_sim.py` 末段两组输出逐字相同）。
- Date 若按 align 8（Foundation 的 Double 载荷结构）：`0x68`、`0x70` 均为 8 的倍数，无需填充；若 align 4 亦同。
- 若 `Optional<String>` 的 size 误取 9（把 Optional 当「8+1」而非「16 内联」）：会在 `#8` 处错位 —— 但 `0x100980af0` 的 `size=16` 字节原文直接否定这种可能，`ReaderBackgroundDesign.#3` 的静态偏移 `0x18` + 总 size 40 也从另一侧佐证。

### 闭合 2（附带收获，非选题）：`SingletonMetadataInitialization` 结构体的「静态前缀偏移向量」现象

本轮扫 `__swift5_types`（`0x100ac5118 + 0x1158`）里含 Foundation.UUID / Foundation.Date 字段的类型（`r262_scan.py`）时发现：VWT flags 带 `0x00400000 (Incomplete)` 的结构体，其静态偏移向量**并非全 0**，而是「**首个布局未知字段之前的字段偏移已被静态填好，其后为 0**」：

| 类型 | 描述符 | 字段数 | 静态偏移向量（原文） | 未知起点 |
|---|---|---|---|---|
| `txt_reader.Stamp` | `0x1009d7454` | 4 | `[0, 8, 0, 0]` | `#2 = Foundation.Date` |
| `txt_reader.ReadOnlyPDFView` | `0x1009d7e34` | 12 | `[0, 8, 24, 0 × 9]` | `#3 = Foundation.UUID` |
| `txt_reader.PanOrigin` | `0x1009dc424` | 3 | `[0, 16, 0]` | `#2 = Foundation.UUID` |
| `ArchiveFile` | `0x1009e717c` | 3 | `[0, 16, 0]` | `#2 = Foundation.Date?` |
| `Metadata`（Readium） | `0x1009dd760` | 33 | `[0, 16, 32, 40, 64, 88, 0 × 27]` | `#6/#7 = Foundation.Date?` |

⇒ 补证 24 §5.2 说「Incomplete ⇒ 偏移向量静态全 0」**只对 `TextAnnotation`（#0 就是 UUID）成立**，一般规律是「前缀静态、从首个外部 resilient 字段起为 0」；运行时由 `swift_initStructMetadata` 的 `assignUnlessEqual` 补齐（§1.3）。**这条也解释了为什么补证 24 的结论没被影响**：`TextAnnotation` 的 #0 就是 UUID，故全 0。

## 补证 24 未证实 6 条逐条状态

| # | 补证 24 未证实项 | 本轮状态 |
|---|---|---|
| 1 | `TextAnnotation` 11 字段偏移不可静态读出 | **已闭合**（§1.1–§1.11）：11/11 偏移 + size/stride，指令/字节/算法/校验四重证据。残留：UUID(16 B)/Date(8 B) 的数值属 Foundation ABI，本二进制只有间接旁证（§1.7），见 §未证实 1 |
| 2 | `0x07` 552/614、`0x09` 77/99 目标无法命名 | **未动**（本轮单选主攻第 1 条） |
| 3 | 11511 vs 11519 记录数差 | **未动** |
| 4 | `0x07`/`0x09` 记录在 typeref 里的语法位置 | **未动** |
| 5 | `ReaderBackgroundStyle` 枚举 case 表 | **未动**（但 §1.9 校验 2 间接用到 `ReaderBackgroundDesign.#0 style` 为 1 字节枚举这一事实） |
| 6 | `ReaderSettings` 21 字段是否都在 `Codable` CodingKeys 里 | **未动** |

## 更正

| 位置 | 原表述 | 本轮更正（附证据） |
|---|---|---|
| 补证 24 §5.2 / 未证实 1：「`swift_initStructMetadata(w1=0x100, w2=11, x3=字段 TypeLayout 数组, x4=metadata+0x10)`」 | 只写「w1=0x100」未定性 | **w1 = `StructLayoutFlags`**（`IsVWTMutable = 0x100`、算法位 `0x00 = Swift5Algorithm`），**不是字段数也不是 size**；numFields = w2 = 11。依据：`r262_MV_swift-6.2-RELEASE.h:1639-1649` + `r262_Metadata_swift-6.2-RELEASE.cpp:2924-2926`（5 参签名）。 |
| 补证 24 §5.2「静态 metadata 的偏移向量为 0（Incomplete）……该类型的字段偏移向量在静态镜像里是未完成的」 | 把「全 0」当作 Incomplete 的通例 | **更正为个例**：Incomplete 结构体的静态向量是「**前缀静态填好 + 自首个外部 resilient 字段起为 0**」（§闭合 2 五例：`[0,8,0,0]`、`[0,8,24,0…]`、`[0,16,0]`、`[0,16,32,40,64,88,0…]`）。`TextAnnotation` 因 #0 = UUID 才是全 0。 |
| 补证 24「`TextAnnotation` 11 字段偏移属推断，未验证」 | 「推断」 | **升级为静态结论**（§1.10），并保留「UUID/Date 尺寸来自 Foundation ABI」这一残留（§未证实 1）。数值内容与旧推断完全一致，**不是数值更正，是证据等级更正**。 |
| 26 轮前某处「`flags 0x00200000`/`0x00010007` 等只作『枚举/非 POD』口语描述」 | 口语 | 本轮给出 bit 级定名：`0x00010007 = IsNonPOD`，`0x00200000 = HasEnumWitnesses`，`0x02000000 = IsAddressableForDependencies`，低 8 位 = `AlignmentMask`（`r262_MV_swift-6.2-RELEASE.h:161-182`）。`0x02210007 = 对齐7 + IsNonPOD + HasEnumWitnesses + IsAddressableForDependencies`（Optional\<String\> 三旗全带）。 |

## 未证实

1. **`UUID` = 16 B、`Date` = 8 B 的数值本身不在本二进制镜像内**（两者是 Foundation 的跨模块 resilient 类型，模块只调 `$s10Foundation4UUIDVMa` / `$s10Foundation4DateVMa` 取 `TypeLayout`；`_$sBi64_WV` 同为外部 bind）。本轮给的是**寄存器级旁证**（§1.7：`Date.now` → `stur x0` 单字；`UUID.uuid` → (x0,x1) 两字 + 逐字节回写），**没有**可直接读出的静态字节（本机无法读 dyld shared cache）。若要彻底钉死，需要 Foundation 的 `.swiftinterface`/swift-corelibs-foundation 源码或真机内存 dump。
2. `Int` 的 8 B / align 8 来自 GOT bind `_$sBi64_WV`（VWT 在 libswiftCore），本二进制内无该 VWT 的字节原文；只由 `ReaderSettings` 等静态向量间接支持。
3. `swift_initStructMetadata` 的**运行时实现是 swift-6.2-RELEASE 源码**（本轮抓取），不是从本机 dyld shared cache 反汇编来的；版本对应依据是 `LC_BUILD_VERSION sdk 26.1` + 5 参签名自 6.1 起存在。若该 App 实际链接的是 6.3 且 `performBasicLayout` 有改动，§1.10 需重算（`r262_*` 已把算法与输入写成脚本，重算 1 分钟）。
4. §闭合 2 的「前缀静态」现象只核了 5 例，尚未逐条对照 IRGen 源码（未证实是 IRGen `emitStructMetadata` 的哪条分支）。
5. 补证 24 未证实 2/3/4/5/6 **本轮均未推进**（单主攻选题）。

## 下一步建议

1. **补证 24 未证实 5**：`ReaderBackgroundStyle` 枚举 case 表（描述符 `0x1009d93a8` 的 `#0 style` 字段类型），沿用 `r255_layout.py` + 枚举描述符（Kind=18）流程即可；顺带把 `ReaderBackgroundDesign` 的 4 字段整体与 §1.9 校验 2 对齐。
2. **补证 24 未证实 6**：在 `__swift5_reflstr` / 描述符里找 `TextAnnotation.CodingKeys` / `ReaderSettings.CodingKeys` 枚举（若存在会是一个 Kind=18 的同名嵌套描述符），确认 JSON 键名与字段名是否一致。
3. **补证 24 未证实 2/3/4**：`0x07` 目标的「常量 → 上下文描述符 → 要求列表」批处理（补证 24 §下一步 5 已给思路）；`11511 vs 11519` 的 diff 只需把两轮解析器的线性游标轨迹逐条比对（`r255_typeref_seq.linear()` 已在）。
4. **`TextAnnotation` 运行期复核**：真机上可在 `swift_initStructMetadata` 返回后断在 `0x1001bcb18`（`mov x0,#0`）读 `0x100b735e0+0x10` 起的 11 个 u32，应得 §1.10 的 11 个数；这是唯一能把 §未证实 1 转成事实的手段。

## 附：脚本与关键 dump

**本轮新脚本（`/tmp/txtr/`）**
- `r262_sim.py`：复刻 `performBasicLayout`，做 `ReaderSettings` 21 字段 / `ReaderBackgroundDesign` 4 字段两次校验 + `TextAnnotation` 11 字段仿真 + UUID align 敏感性；输出 `r262_sim_out.txt`。
- `r262_scan.py`：扫 `__swift5_types` 全 1110 条描述符，筛出含 Foundation.UUID / Foundation.Date 字段的类型，打印 metadata / VWT / 静态偏移向量（§闭合 2 的表来自它）。

**关键 dump**
- `r262_comp.txt`：`0x1001bca78..0x1001bcb38`（49 条指令，§1.2 原文）。
- `r262_uuiduse.txt`：`0x1001b8df0..0x1001b8e80`（UUID.uuid 调用点上下文）。
- 外部原文：`r262_Metadata_swift-6.2-RELEASE.cpp`（310467 B）、`r262_MV_swift-6.2-RELEASE.h`、`r262_Metadata.h`、`r262_Metadata62.h`。

**关键字节一则**（11 项数组的「成品」在静态镜像里是不可见的，但 4 个常量可见）：
```
0x100980aa8: 10 00 00 00 00 00 00 00 | 10 00 00 00 00 00 00 00 | 07 00 01 00 | ff ff ff 7f
0x100980ac0: 01 00 00 00 00 00 00 00 | 01 00 00 00 00 00 00 00 | 00 00 20 00 | fe 00 00 00
0x100980ad8: 01 00 00 00 00 00 00 00 | 01 00 00 00 00 00 00 00 | 00 00 20 00 | fc 00 00 00
0x100980af0: 10 00 00 00 00 00 00 00 | 10 00 00 00 00 00 00 00 | 07 00 21 02 | fe ff ff 7f
```
（每行 = `size u64 | stride u64 | flags u32 | extraInhabitantCount u32`）
