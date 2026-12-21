# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证23

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（iOS arm64，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（漏终 `ret 0xd65f03c0`）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。承接：`TXT-阅读宿主结构-补证22.md` §四 未证实 1–7。

> 状态：**第 428 轮 A 支 · 完成**（条目 1 闭合并推翻旧结论 / 条目 2 判定「无读者」+ 新发现内嵌运行时副本 / 条目 3 闭合（628 复现）/ 条目 4 复核通过）
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证23.md`
> 本轮脚本前缀 `r428a_`，全部放 `/tmp/txtr/`。
> 范围：4 条点名条目（1 `LibraryTXTFilter`/`ReaderBackgroundCropGeometry` 换口径重扫入边；2 `AnonymousContextDescriptorFlags::hasMangledName` 的读者；3 628 vs 629 的 1 条；4 89 个 private 类型属性复核）。另 3 项（`_$sypN+8` 语义 / dynamicCast→AnyHashable 分支 / isUnique 运行期命中）各一行挂起于 §四。

## 一、结论汇总

| # | 点名条目（承接补证22 §四） | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | **未证实-4**：`LibraryTXTFilter`(0x1009d8848) / `ReaderBackgroundCropGeometry`(0x1009d9518) 的描述符「全镜像零入边」 | **闭合（旧结论被推翻）** | **不是零入边**。字节级 4 相位穷举：每个描述符恰 **1 条** 4B rel32 入边，都是 `__swift5_typeref` 里 **非 4B 对齐**（偏移为奇数）的 `01 <rel32>` 符号引用 token（`0x100a0cac9` / `0x100a1a59d`）。该 token 所在 blob（`0x100a0cac8` / `0x100a1a59c`）被两块结构点名：① 类型自己的 `FieldDescriptor.MangledTypeName`（FD+0x00，**自指**）；② `__swift5_capture` 捕获描述符 1 + 2 处。`__swift5_types2` / `__swift5_optyperef` **本镜像不存在**；8B 绝对/rebase、fixups rev、proto TypeRef、VWT、assocty、builtin 全 0 |
| 2 | **未证实-5**：`AnonymousContextDescriptorFlags::hasMangledName` 的读者 | **闭合（判定「镜像内 0 读者」）+ 口径更正 + 新发现** | ① 口径更正：`kindSpecificFlags` 在 **`desc+0x00` 字的高 16 位**（= 字节 `desc+0x02`），**不是 `desc+0x10/0x14`**（那两处是 `Fields` / `NumFields`）。② 六形态全镜像普查（A `tst #0x10000` 8 条 / B `tbnz #0x10` 3 条 / C `lsr #16` 73 条 / D `ubfx #16` 51 条 / E `ldrh [x,#2]` 3 条 / F `ldrb [x,#2]` 109 条；`and #0xffff0000` 0 条）逐条判否 ⇒ **0 条作用在上下文描述符上**。③ **新发现**：镜像 `__text` 尾部（0x10096d000..0x100971bf4）自带一份 Swift 运行时副本：`0x1009709d4` = `swift::equalContexts`（`Metadata.cpp:2660-2707` 逐条对上，**读 `isUnique` bit6**）、`0x100970b18` = `ParsedTypeIdentity::parse`（`MetadataLookup.cpp:513+`，**读 `desc+0x02` 并 `tbnz #0x2` = `TypeContextDescriptorFlags::HasImportInfo`**）。镜像内**唯一**的 kindSpecificFlags 读者测的是 **bit1**，不是 Anonymous 的 **bit0** ⇒ `hasMangledName` 读者仍为 0 |
| 3 | **未证实-6**：628（补证19）vs 629（补证20/21）差 1 条 | **闭合（原样复现）** | 差额 = 假阳性 **`0x1009e0a20`**（`flags=0xfffbafd0` kind=16），其「父 Module」`0x1009e0a26` 的 `Flags = 0x00040000`（kind=0 但高位非零，Name 解出 mangled 残片 `ScTss5NeverORs_rlE5valuexvg`）。补证19 的 `module_of` 要求父 **`Flags==0`**（严格）⇒ 628；补证20 起改成只要求 `kind==0`（宽松）⇒ 629。628 的 12 项按模块分布与补证19 §2.3 D **逐项吻合**。最终口径建议：权威 **620**、真实描述符 **626**、严格扫描 628（+2 垃圾）、宽松扫描 629（+3 垃圾） |
| 4 | **未证实-7**：89 个 private 类型属性（强推断） | **复核通过（仍为强推断，但边界钉死）** | 89 = 146（Parent=Anonymous→Module）− 57（自身名字紧跟 `P33_[0-9A-F]{32}` 判别符）；kind = Struct 83 + Enum 6（57 命中 = Class 50 + Struct 7）。抽取口径：判别符**后面**的 `<LEN><名字>`（判别符插在上下文与实体之间）；本轮反例检查：① 取「判别符之前 token」的简化版会得 0/146（口径敏感性）；② `occ≥2` 的 6 个名字全是子串撞字（`LeftTriangle`/`CompactMainTabBar`/…），非 mangled 名；③ 粗暴 `33_` 搜索在 146 组里命中 8 个全是 mangling 替换索引 `A33_`/`A133_`，假阳性；④ `EbookWebRuntime`(`P33_3347…8963` 在其嵌套 `WarmupObserver` 前) / `ReadiumEPUBSearch`(`P33_6A05…B78F`) 证明「无 P33 命中 ≠ 不 private」⇒ P33 测试是**充分非必要**。89 个有符号化 mangled 名（typeref 引用）但**无判别符** ⇒ 第二观测面仍为 0 |

**挂起（lldb / 外部域，各一行，详见 §四）**：`_$sypN + 8` 的 libswiftCore 侧语义 —— 未证实（需 libswiftCore.dylib `_$sypN` 前 32 B）；libswiftCore 的 `swift_dynamicCast → AnyHashable` 分支是否调 `swift_conformsToProtocol` —— 未证实（本地无 `DynamicCast.cpp`）；`isUnique` 运行期是否真命中 —— 未证实（但本轮已把读者定位到**镜像内** `0x1009709fc / 0x100970a04`）。

## 二、逐条证据

### 2.1 条目 1：`LibraryTXTFilter` / `ReaderBackgroundCropGeometry` 描述符的全口径入边重扫 —— **结论：不是零入边。每个描述符恰 1 条 4B rel32 入边（在 `__swift5_typeref`，位于**奇数**字节偏移），另有 3 处 `__swift5_capture` 捕获描述符间接引用同一 typeref blob**

**结论先行**：补证22 §四-4「全镜像零入边（rel32 0 / rebase 0 / 8B 指针 0 / 无 mangled 名）」**被本轮推翻一半**：

1. **4B rel32 入边 = 1 条/描述符，不是 0**。两条都落在 `__TEXT,__swift5_typeref`，且 **出现位置不在 4 字节对齐处**（`0x100a0cac9` / `0x100a1a59d`，低两位 = 01），所以任何「按 4B 对齐步进」的旧扫描都会漏掉。判据：本轮按 **字节级 4 相位**穷举（`r428a_inbound.py`，见 §五），命中数分别为 1 / 1。
2. 这条 rel32 的**前 1 字节是 `0x01`** ⇒ 它是 **symbolic mangled name 流里的 `01 <rel32>` token**（`SymbolicReferenceKind::Direct` on Context，`MetadataLookup.cpp` 的 `Demangle::makeSymbolicMangledNameStringRef` 语境；与 `杂项-补证18.md` U2 的 raw kind 表 `0x01=(Context,Direct)` 一致），**不是** conformance TypeRef、**不是** VWT 指针、**不是** fieldmd type_rel、**不是** reflstr。
3. 该 typeref blob 本体是**类型自己的 FieldDescriptor 的 `MangledTypeName`（FD+0x00）**，即「自指」：`LibraryTXTFilter` 的 FD（`0x100aa4534`）第 0 个字 `rel=-621164 → 0x100a0cac8`，blob = `01 7f bd fc ff`（5 B，`0x100a0cac9 + (-0x34281) = 0x1009d8848`）。⇒ **IRGen 发射 FieldDescriptor 时顺带产生了指向本描述符的符号化 mangled 名**（Swift 6.2 的 `TargetFieldDescriptor` 头两个字段 `MangledTypeName` / `Superclass`，`Records_ok.h:185-188`）。
4. **另有 3 处 `__swift5_capture` 的 CaptureTypeRecord 引用同一 blob**：`LibraryTXTFilter` 1 处（`0x100abf8d0`）、`ReaderBackgroundCropGeometry` 2 处（`0x100abf5b0` / `0x100abf624`）⇒ 这两个类型**被闭包捕获**（闭包上下文布局记录在 `__swift5_capture`）。
5. 其余口径全部确认 0：8B 绝对指针 0（含 chained-fixup rebase 形态 0）、`r171_fixups` rev 槽 0、`__swift5_proto` 一致性 TypeRef 0、`__swift5_types` 0（补证21 已核）、`__swift5_assocty`/`__swift5_builtin`/`__swift5_mpenum` 0（穷举扫描已覆盖）。
6. 两个点名口径在本镜像**根本不存在**：`__swift5_types2` = **ABSENT**、`__swift5_optyperef` = **ABSENT**（Mach-O 43 节逐个列出，仅 `__swift5_types`/`__swift5_protos`/`__swift5_proto`/`__swift5_typeref`）。⇒ 这两条口径的空集是**结构性空**，不是"扫不到"。

#### A. 口径覆盖表（`r428a_inbound.py` + `r428a_typeref.py`）

| 口径 | 节地址 / 在场性 | 命中数（LibraryTXTFilter / RBCG） | 依据 |
|---|---|---|---|
| 4B rel32（基准 = 字段自身地址，字节级 4 相位穷举） | 全镜像 13,414,976 B | **1 / 1**：`0x100a0cac9`（`__swift5_typeref`）、`0x100a1a59d`（`__swift5_typeref`） | 详见 B |
| 8B 绝对指针 | 全镜像 | 0 / 0 | `scan_r8`（8B 对齐 + 4B 偏移两相位） |
| 8B chained-fixup rebase 形态（lo32 + 字段地址 == T） | `__DATA_CONST.__const` / `__DATA` | 0 / 0 | 同 `scan8` 的 lo32+hi 分支（对照实例：`0x100b1e410` = `CGSize` 的 rebase 槽，确实能被这个判据抓到） |
| `r171_fixups.pkl` rev 表（目标 = 描述符） | 16,744 条 rev | 0 / 0 | `rev` dict 反查 |
| `__swift5_types2` | **ABSENT** | n/a | 节表无此节 |
| `__swift5_optyperef` | **ABSENT** | n/a | 节表无此节 |
| `__swift5_fieldmd` 的 type_rel | `0x100aa1cb4` + `0x13150` | 见 C（FD 头字段 `MangledTypeName` 指向 typeref，不算直连描述符） | `r428a_typeref.py decode_fd` |
| `__swift5_reflstr` | `0x100a92830` + `0xf482` | 0（纯字符池，无指针；名字串只作字段名 `bits`/`tail`/`source`/`viewport`/`zoom`/`offset` 的落点） | 穷举扫描在该节 0 命中 |
| `__swift5_capture` | `0x100abca00` + `0x69d8` | **1 / 2**（见 D） | 同上 + 捕获记录解码 |
| VWT 表（`__DATA_CONST.__const` 里 8B 函数指针组） | `0x100b1e460` + `0x2bf08` | 0 / 0（两个类型**根本没有元数据对象 / VWT**：`md[0]=0x200/0x201` 且 `md[8]→desc` 的记录 0 条） | 8B 扫描 0 命中 |
| conformance 描述符的 TypeRef（`__swift5_proto`） | `0x100ac33d8` + `0x1d40`（104 条） | 0 / 0 | 穷举 4B rel32 0 命中 |
| 代码 `adrp+add` 取址 | `__text` | 0 / 0 | 补证22 §2.4 C 已核（本轮不重复） |

#### B. 命中的 5 字节 token 逐字节（`r428a_inbound.py --detail`）

```
LibraryTXTFilter
  0x100a0cac8: 01 7f bd fc ff 00   ← blob：01 = SymbolicReferenceKind::Direct(Context)
  0x100a0cac9: 7f bd fc ff         ← rel32 = -0x34281；0x100a0cac9 + (-0x34281) = 0x1009d8848 ✓
ReaderBackgroundCropGeometry
  0x100a1a59c: 01 7b ef fb ff 00
  0x100a1a59d: 7b ef fb ff         ← rel32 = -0x41085；0x100a1a59d + (-0x41085) = 0x1009d9518 ✓
```
判据（为何是 symref 不是别的）：`01` 前缀 + 4B 相对量、目标恰是描述符首地址、**且其基准是 rel32 字段自身地址**（补证22 §2.4 C 用 `__swift5_types` 1110 条真值校准过同一规则：rel32 自身地址基准 3895 命中 / 记录首地址基准 0 命中）。

#### C. 谁指向这个 blob（决定「谁请求了描述符」）

`scan_rel(<blob>)` 穷举结果：

```
LibraryTXTFilter blob 0x100a0cac8 : 2 处
  0x100aa4534  [__swift5_fieldmd]  → FD 的 MangledTypeName（+0x00）
  0x100abf8d0  [__swift5_capture]  → CaptureTypeRecord.MangledTypeName
RBCG blob 0x100a1a59c : 3 处
  0x100aa60ec  [__swift5_fieldmd]  → FD 的 MangledTypeName（+0x00）
  0x100abf5b0  [__swift5_capture]  → CaptureTypeRecord（捕获项 #1）
  0x100abf624  [__swift5_capture]  → CaptureTypeRecord（捕获项 #1）
```

FieldDescriptor 解码（`Records_ok.h:185-193` 的完整布局 **含本轮补上的头两个字段**）：

```
LibraryTXTFilter   desc=0x1009d8848  desc+0x10 → 0x100aa4534
  FD[+0x00] MangledTypeName rel=-621164 → 0x100a0cac8  (blob 01→本描述符)
  FD[+0x04] Superclass     rel=0        (null)
  FD[+0x08] Kind=0 (Struct)  FD[+0x0a] FieldRecordSize=12  FD[+0x0c] NumFields=2
  field[0] @0x100aa4544 flags=0x2  typeref@0x100a0cace = 'S''a''y' + sym02  + 'G'  name='bits'
  field[1] @0x100aa4550 flags=0x2  typeref@0x100a0cad8 = 'S''a''y' + sym02  + 'G'  name='tail'
ReaderBackgroundCropGeometry  desc=0x1009d9518  desc+0x10 → 0x100aa60ec
  FD[+0x00] MangledTypeName rel=-572240 → 0x100a1a59c (blob 01→本描述符)
  FD[+0x04] Superclass = 0
  FD[+0x08] Kind=0 Struct  FieldRecordSize=12  NumFields=4
  field[0] name='source'   typeref@0x100a5ce0c = sym02 → 槽 0x100b1e410 → 0x1009d7398 = CGSize
  field[1] name='viewport' 同一 typeref（= CGSize）
  field[2] name='zoom'     typeref@0x100a5cfe4 = sym02 → 槽 0x100b1dcf0
  field[3] name='offset'   同 source（= CGSize）
```
（`Say 02 <rel> G` = mangling `S`+`a`+`y`…`G`，即 `Array<X>` 记法；两字段类型均为数组。`source`/`viewport`/`offset` 三字段共用同一条 typeref 且解出 `CGSize`（`0x1009d7398` flags=0x00020011 kind=17 name='CGSize'），`zoom` 走另一槽 `0x100b1dcf0`（8B `22 0a 00 00 00 00 10 80` 的间接形态，未展开）。）

#### D. `__swift5_capture` 里的 3 处捕获（`CaptureDescriptor` = 12B 头 + 4B×n `CaptureTypeRecord`，`Records_ok.h:490-620`）

```
0x100abf8c4  CaptureDescriptor {NumCaptureTypes=1, NumMetadataSources=0, NumBindings=0}
  0x100abf8d0  CaptureTypeRecord.MangledTypeName rel=-0xb2e08 → 0x100a0cac8 (LibraryTXTFilter) ★
0x100abf5a0  CaptureDescriptor {NumCaptureTypes=2, 0, 0}
  0x100abf5ac  CaptureTypeRecord[0] → (其它类型)
  0x100abf5b0  CaptureTypeRecord[1] → 0x100a1a59c (ReaderBackgroundCropGeometry) ★
0x100abf614  CaptureDescriptor {NumCaptureTypes=2, 0, 0}
  0x100abf620  CaptureTypeRecord[0] → (其它类型)
  0x100abf624  CaptureTypeRecord[1] → 0x100a1a59c (ReaderBackgroundCropGeometry) ★
```
* 3 个 CaptureDescriptor 头与 6 个记录地址的 **rel32 / 8B 指针反查都是 0**（`scan_rel` / `scan8`）⇒ 捕获描述符自身不被任何数据或代码点名（只能靠 `__swift5_capture` 节枚举被读到）。
* 唯一一处 `scan_rel(0x100abf624) = 0x100aaf626` 是**假阳性**：`0x100aaf626` 是某条 FieldRecord 的 `FieldName` rel32 的高 2 字节 + 下一条记录 `Flags` 的 0（`s32 = 0xfffe = 65534`，落在 `0x100aaf624` 的 `fname` 字段中间），不是指针。

#### E. 判定（条目 1 闭合）

* **「全镜像零入边」不成立**：每个描述符有 **1 条** 4B rel32 入边（`__swift5_typeref` 的 `01 <rel32>` 符号化 mangled 名）；指向同一 typeref blob 的据点共 **2 / 3** 处（FD 自指 1 + 捕获项 1 / 2）。
* **谁请求的**：① **IRGen 自己**（发射 FieldDescriptor 时写入 `MangledTypeName`，指向本类型描述符的符号化 mangled 名）；② **闭包捕获布局**（`__swift5_capture` 里 3 条捕获项）。镜像里**没有**任何"外部代码/元数据对象/VWT/conformance"点名这两个描述符 —— 与补证22 的「`hasLazyMetadata` 分支、元数据从未 define」完全一致，本轮只是把「零入边」修正为「入边只来自 FD 自指 + 闭包捕获两块反射数据」。
* **对 `hasLazyMetadata` 推断的影响**：无。两条仍然是「descriptor + FD 有、metadata 无、`__swift5_types` 未登记」。
* **报告头结论「无 mangled 名」需要更正**：它们**有**符号化 mangled 名（在 `__swift5_typeref`：`0x100a0cac8` / `0x100a1a59c`），只是**没有 ASCII mangled 名**（`__const`/`__cstring` 里搜不到 `33_` 判别符形态的名字）。这两件事在补证21/22 里被混为一谈。


### 2.2 条目 2：`AnonymousContextDescriptorFlags`（`hasMangledName`）的读者 —— **判定：镜像内 0 个读者。附带更正两处口径，并新发现镜像自带 `equalContexts` / `ParsedTypeIdentity::parse` 副本（后者是镜像内唯一的 kindSpecificFlags 读者，读的是 bit1 不是 bit0）**

**结论先行**：

1. **`hasMangledName` 的镜像侧读者 = 0**。判据：`hasMangledName()` 等价于「`Flags` 字 bit16 == 1」/「`desc+0x02` 字节 bit0 == 1」；镜像 2,477,266 条指令里对这两种位测试的**全部候选 15 条**逐条看过，没有一条作用在上下文描述符上（清单见 C）。
2. **口径更正**：`kindSpecificFlags` **不在 `desc+0x10` / `desc+0x14`**，而是 **`desc+0x00` 那个 32 位 `Flags` 字的高 16 位**（`MetadataValues.h:1889-1891`：`return (Value >> 16u) & 0xFFFFu;`），即**字节地址 `desc+0x02` / `desc+0x03`**；`desc+0x10` 是 `Fields` rel32、`desc+0x14` 是 `NumFields`（Struct/Enum）/`NumImmediateMembers`（Class）。所以「找读 desc+0x10/0x14 的站点」这个口径本身指错了位置，本轮按**真实位位置**重扫。
3. **新发现（影响补证22 §四-3 的边界）**：镜像 `__text` 尾部（`0x10096d000..0x100971bf4`，139 个函数）是**一份内嵌的 Swift 运行时副本**（引用 `__swift5_proto`/`__swift5_types` 节名、`swift_getObjCClassMetadata`、`_TtCs12_SwiftObject`、`objc_addLoadImageFunc`、`getsectiondata`/`dlsym` 等）。其中有：
   - **`0x1009709d4`（324 B）= `swift::equalContexts`**（`Metadata.cpp:2660-2707`）逐条对上（见 D）⇒ 补证22 §四-3「`isUnique` 的读者只在 libswiftCore、命中未证实」应改为「**读者在镜像内就有一份**：`0x1009709fc tbnz w19,#0x6` / `0x100970a04 tbnz w8,#0x6`」。
   - **`0x100970b18`（168 B）= `ParsedTypeIdentity::parse`**（`MetadataLookup.cpp:513-…`），它读 **`desc+0x02` 字节并 `tbnz #0x2`**（`0x100970b4c / 0x100970b50`）——这是**镜像内唯一一处读 kindSpecificFlags 的指令**，但测的是 **bit1 = `TypeContextDescriptorFlags::HasImportInfo`**（`MetadataValues.h:1948 HasImportInfo = 2`；`MetadataLookup.cpp:523 if (!type->getTypeContextDescriptorFlags().hasImportInfo())`），**不是** Anonymous 的 bit0 `HasMangledName`。
4. 本地源码侧（`/tmp/rt_dl`、`/tmp/r380`、`/tmp/swift_src`）`hasMangledName` 的使用者仍然只有 3 个内联成员（`getMangledName` / `getMangledContextName` / `numTrailingObjects`，`ABIMetadata.h:3264-3289`），三者都**没有调用者** ⇒ 本地也拿不到「读者」这一面。两侧合并 ⇒ **读者未证实（判为「镜像内无读者 + 本地源码无调用者」双面空）**，但**不是「位永不读」**：libswiftCore 里若有读者，它只会在 OS dylib 内。

#### A. 位位置（权威）

```
MetadataValues.h:1872-1875  bool isGeneric()  const { return (Value & 0x80u) != 0; }
MetadataValues.h:1877-1880  bool isUnique()   const { return (Value & 0x40u) != 0; }
MetadataValues.h:1882-1886  bool hasInvertibleProtocols() const { return (Value & 0x20u) != 0; }
MetadataValues.h:1888-1891  constexpr uint16_t getKindSpecificFlags() const { return (Value >> 16u) & 0xFFFFu; }
MetadataValues.h:2139-2152  class AnonymousContextDescriptorFlags : public FlagSet<uint16_t> { enum { HasMangledName = 0 }; };
ABIMetadata.h:3253-3261     getAnonymousContextDescriptorFlags() = AnonymousContextDescriptorFlags(this->Flags.getKindSpecificFlags())
                            hasMangledName() = getAnonymousContextDescriptorFlags().hasMangledName()
```
⇒ `hasMangledName()` 的真值 = `(u32[desc] >> 16) & 1` = **`u8[desc+2] & 1`**。镜像里 223 个 0x42 的 `u32[desc]=0x42` ⇒ `u8[desc+2]=0` ⇒ 位为 0（补证22 §2.4 D 已量）。**若要「读到非零」，镜像里根本不存在这种描述符**——所以即使 OS 侧有读者，这 223 个的 `hasMangledName()` 恒 false。

#### B. 六种指令形态的全镜像普查（`r428a_ksf.py`，输出 `r428a_ksf.out`）

| 形态 | 正则 | 命中数 | 是否作用于描述符 |
|---|---|---|---|
| A `tst wX, #0x10000` | bit16 直测 | **8** | 否（8/8） |
| B `tbnz wX, #0x10` | bit16 直测 | **3** | 否（3/3） |
| C `lsr wD, wS, #16` | 取高 16 位 | 73 | 否（带 kind 判定 / 源来自 ldr 的 3 条见 C 表） |
| D `ubfx wD, wS, #16, #N` | 取高位段 | 51 | 否（同上 1 条） |
| E `ldrh wD, [xN, #2]` | 读 desc+0x02 半字 | **3** | 否（3/3） |
| F `ldrb wD, [xN, #2]` | 读 desc+0x02 字节 | 109 | 否（其中 2 条紧跟 bit0 测试，均非描述符） |
| （补充）`and wD, wS, #0xffff0000` | 取高 16 位 | **0** | — |
| （补充）`and wD, wS, #0x1f`（kind 掩码，用于找"读描述符字"的站点） | 3 条（2 行属同一函数） | `0x100970a08` / `0x100970a0c` 两行 = `equalContexts` 副本（读 `desc+0x00` 字 & 0x1f）；第 3 行 `0x100457ff0` = 时间/日期分解（紧接 `bl 0x100977240 = _timegm`），与描述符无关。⇒ 镜像内唯一「按 kind 掩码读描述符字」的代码就是 `equalContexts` 副本 | |

#### C. 全部 bit16 / desc+2 候选逐条判否（12 个地址）

```
A 组（源字来自 ldr，随后 csel）——**全部是同一类"错误码拼装"代码**，与描述符无关：
  0x100445c58  ldr w10,[x19,#0x2c] → tst w10,#0x10000 → csel w20,w10,w9,eq
                （上下文：mov w9,#0x1a4(=420) / mov w10,#0x1ed(=493) / cmp w8,#1 / csel）
  0x100447834  ldr w10,[x19,#0x28] → tst w10,#0x10000 → csel   （同上 0x1a4/0x1ed）
  0x10044974c  ldr w10,[x19,#0x44] → tst w10,#0x10000 → csel   （同上）
  0x10044e5f0  ldr w10,[x19,#0x44] → tst w10,#0x10000 → csel   （同上）
  0x10087ecdc  tst w20,#0x10000 → csel w8,w20,w8,eq → orr w8,w0,w8 → lsl w19,w8,#16
  0x100883e04  tst w20,#0x10000 → csel w21,w20,w8,eq
  0x100888388  tst w20,#0x10000 → csel w8,w20,w8,eq → orr w8,w0,w8 → lsl w19,w8,#16
  0x100953e14  tst w1,#0x10000 → csel w20,w1,wzr,eq   （w1 是入参；前文 ldr x23,[x0,#0x10]; cmp x23,#0x100 → csel）
B 组（tbnz）——**8 位步进 switch**（0x0/0x8/0x10/0x18/0x20/0x28/0x30/0x38），即哈希位分发：
  0x10047ecd8  tbnz w22,#0x10 → 0x10047eda0     （前：tbnz w22,#0x0 / #0x8；后：#0x18/x22#0x20…）
  0x10047f744  tbnz w21,#0x10 → 0x10047f818
  0x10047f764  tbnz w20,#0x10 → 0x10047fab4
E 组（ldrh [x,#2]）——**16 位成对搬运 / varint 长度码**：
  0x10045b998  ldrh w8,[x20] ; strh w8,[sp,#0x46] ; ldrh w26,[x20,#0x2] ; strh w26,[sp,#0x44]   （拷贝 [x20] 起的 2 个半字）
  0x1008ad038  同上（同一份代码的另一个实例）
  0x10091ea10  fn 0x10091e9b8：cmp w8,#2 → b.ne … ; ldrh w8,[x0,#0x2] ; cbnz w8 → …
                （前文用 0xffff/0xff0000 阈值算字节宽度；随后 0x10091ea74 起 sub/lsr w9,w10,#16/strh —— 变长整数编码，函数回写 [x0]）
F 组（ldrb [x,#2] 后测 bit0）2 条：
  0x10047e974  ldrb w9,[x20,#0x2] → orr w8,w9,w8 → and w0,w8,#0x1  （前一条 ldrb w8,[x20,#0x3]：字符串/标志字节打包）
  0x10048023c  ldrb w1,[x8,#0x2] → tst w3,#0x1 → csel             （w3 另有来源）
C/D 组（lsr / ubfx #16）中**带 kind 判定或源来自 ldr** 的 4 条：
  0x10043ed04  fn 0x10043ec64：ldrh w11,[x0,#0x1e] / ldrh w12,[x0,#0x1c] / add w11,w11,w12 / lsr w12,w11,#16
               → tbnz w12,#0x0 → 0x10043f5f8   （两个相邻半字相加的进位/高位，UTF-16 或 u32 装配）
  0x10043ed14  同函数：ldrh w12,[x0,#0x20] / add w11,w12,w11,uxth / lsr w12,w11,#16 → tbnz w12,#0x0
  0x1008742b4  fn 0x10087402c：与上同形态（ldrh [x8,#0x1c]/[#0x1e] 相加取高位）
  0x100553ecc  fn 0x100553e04：lsr w8,w20,#16 → strb w8,[x22,#0x2]   （写回，打包）
```
另：`tst w8, #0x1000000`（bit24，4 条 `0x100970e90/…110/…1ec/…23c`）属于 `0x100970e50` 一带的运行时 flag 判定（`[x0,#0x20]` 的 bit24），与描述符 `Flags`（+0x00）无关。

#### D. 镜像内唯一「读 kindSpecificFlags」的指令对（新发现，`0x100970b18`）

```
1009709d4  swift::equalContexts 初判（与 Metadata.cpp:2660-2707 逐行一致）：
  1009709d4  cmp x0, x1 / b.eq → return 1
  1009709e0/9e4  cbz x0/x1 → return 0
  1009709f8  ldr  w19, [x0]           ; a->Flags
  1009709fc  tbnz w19, #0x6, fail     ; ★ isUnique (0x40) → false   （Metadata.cpp:2671）
  100970a00  ldr  w8, [x1]  / 100970a04 tbnz w8,#0x6 → fail         ; ★ b->isUnique
  100970a08  and  w20, w19, #0x1f     ; a->getKind()   （Metadata.cpp:2674）
  100970a0c  and  w8,  w8,  #0x1f
  100970a1c..100970a34  a->Parent（+0x4）rel-indirectable 解引用（and x10,x9,#0xfffffffffffffffe ; tbz w9,#0）
  100970a80  bl   0x1009709d4         ; 递归比 Parent
  100970a88  sub  w8, w20, #1 / cmp w8,#2 / b.hs 0x100970aac
                ⇒ kind ∈ {1 Extension, 2 Anonymous} 落 100970a94 return 0  （Metadata.cpp:2689-2692）
  100970aac  cbnz w20 → 100970ad0 ; kind==0(Module) → 100970ab0: strcmp(NameA,NameB)==0
                                     （bl 0x100976c64 = _strcmp）          （Metadata.cpp:2682-2687）
  100970ad0  and  w8, w19, #0xff / tbz w8, #0x4 → fail  ; kind ≥ 16 (Type_First) 才继续
  100970ad8/100970aec  bl 0x100970b18 ×2 → 得 (ptr,len) 两对；比长度 → bl 0x1009768c8 (_memcmp)
                                     ⇒ TypeContextIdentity 比较（Metadata.cpp:2696-2701）

100970b18  ParsedTypeIdentity::parse（MetadataLookup.cpp:513+）：
  100970b34  ldrsw x9, [x8, #0x8]!  ; x8=desc+8；x9 = Name rel32
  100970b38  adds x19, x9, x8       ; Name 指针
  100970b44  bl   0x100976c70        ; _strlen(Name)（100970b40 mov x0,x19）
  100970b4c  ldrb w8, [x20, #0x2]   ; ★★ desc+0x02 字节 = kindSpecificFlags 低 8 位
  100970b50  tbnz w8, #0x2, 0x100970b64   ; ★★ 测 bit1 == HasImportInfo（MetadataValues.h:1948）
  100970b54/100970bcc  未置位 → 直接返回（FullIdentity = UserFacingName）
  100970b64  Name 之后的字符串按 '\0' 切分，逐段看首字节 0x4e('N') / 0x52('R') / 0x53('S') 分类
             （= TypeImportComponent 的 ABIName/SymbolNamespace/RelatedEntityName；MetadataLookup.cpp:545-580）
```
* **它测 bit1（HasImportInfo），不测 bit0（HasMangledName）**。所以「镜像内读 kindSpecificFlags」= 1 处，但**不是** `AnonymousContextDescriptorFlags` 的读者。
* 附带校正：`AnonymousContextDescriptorFlags` 是 `FlagSet<uint16_t>`，`HasMangledName = 0`（bit0）；`TypeContextDescriptorFlags::MetadataInitialization` 占 bit0-1（`MetadataValues.h:1937-1938`）。**两个结构共用同一段位域，但含义完全不同**（前者 kind=2 Anonymous，后者 kind≥16 Type）——这就是为什么「读 desc+0x02 的 bit 判定」要在 kind 分支之后再解释。
* 这份内嵌副本的**可达性**：`0x1009709d4` 的唯一外部调用点是 `0x1009702c0 bl 0x1009709d4`（在 `0x100970008` 这个 744 B 的元数据查找函数内，函数体含 `ldaxr/add/stxr` 原子计数、`0x100bd89f0` 一带的 bss 缓存、`bl 0x10097057c` 反修饰调用）；`0x100970008`、`0x10097057c`、`0x10097082c` **在镜像里都没有 rel32/8B 指针引用**（`rel32 [] / 8B []`）⇒ 这一份内嵌运行时是**按节/静态表挂钩**（`__swift5_proto` / `objc_addLoadImageFunc` 那一套）而不是被 app 代码直接调用。运行期是否真的走到 `equalContexts` ⇒ 仍**未证实**（与补证22 §四-3 同结论，但现在**判据前移到镜像内**）。


### 2.3 条目 3：`628`（补证19）vs `629`（补证20/21）差 1 条 —— **闭合：复现成功。差额就是假阳性 `0x1009e0a20`，其父「Module」描述符 `Flags=0x00040000`；补证19 的严格口径要求父 `Flags==0`，补证20 起只要求 `kind==0`**

**结论先行**：两个数字都能**原样复现**，唯一差别是「父描述符 `Flags` 是否必须全零」这一条：

| 口径 | 判据（在 4B 步进扫 `__constg_swiftt` + `(flags&0x1f)∈{16,17,18}` 之上） | 结果 |
|---|---|---|
| **补证19（严格 `module_of`）** | 父 `(u32&0x1f)==0` **且 `u32==0`（Flags 全零）** 且 `Parent rel==0` 且 Name 合法标识符 | **628** |
| **补证20/21 起（宽松 `module_at`）** | 父 `(u32&0x1f)==0`（**不限 Flags 高位**） 且 `Parent rel==0` 且 Name 合法标识符 | **629** |

`r428a_cnt628.py` 输出（原文）：

```
__swift5_types 条目: 1110
权威 直连 Module: 620
宽松口径扫描（kind∈{16,17,18} + Parent kind==0 & rel==0 & 标识符名）: 629
严格口径扫描（再加 Flags==0，= 补证19 口径）                      : 628
差集（宽松 − 严格）: 1 条
   0x1009e0a20 flags=0xfffbafd0 kind=16  父=0x1009e0a26 父Flags=0x40000 父名='ScTss5NeverORs_rlE5valuexvg'
严格口径的按模块分布:
   ReadiumShared 195 / txt_reader 173 / SwiftSoup 75 / __C 60 / CryptoSwift 57 / ReadiumStreamer 41 /
   ReadiumFuzi 8 / ReadiumZIPFoundation 6 / Zip 5 / ZIPFoundation 4 / ReadiumInternal 3 / UIKit 1   合计 628
宽松口径的按模块分布: 同上，另加 'ScTss5NeverORs_rlE5valuexvg' 1                                            合计 629
620 里父 Flags != 0 的条目数: 0
严格口径不在权威表: 8   宽松: 9
```

**决定性判据（逐字节）**：

```
0x1009e0a1c..（假阳性描述符 0x1009e0a20 之前 4 字节起）
0x1009e0a20: flags = 0xfffbafd0  → kind = 0x10 = Class（高位污染：0xfffb）
0x1009e0a24: Parent rel = 0x00000000+?  解算 → 0x1009e0a26
0x1009e0a26: 00 00 04 00 00 00 00 00 00 00 1f 00 …   ← 父描述符 Flags = 0x00040000（kind=0 但高位非零！）
             0x1009e0a2e 起的 Name rel 解出串 'ScTss5NeverORs_rlE5valuexvg'（该串是 mangled 名残片，不是模块名）
```
* 宽松口径下它被误当成「Module 'ScTss5NeverORs_rlE5valuexvg'」的一个 Class 子类型；严格口径（`u32==0`）把它挡掉了 ⇒ **628 = 629 − 1 就是它**。
* 交叉验证：628 的按模块分布与 `TXT-阅读宿主结构-补证19.md` §2.3 D 的 12 项（`ReadiumShared 195 / txt_reader 173 / SwiftSoup 75 / __C 60 / CryptoSwift 57 / ReadiumStreamer 41 / ReadiumFuzi 8 / ReadiumZIPFoundation 6 / Zip 5 / ZIPFoundation 4 / ReadiumInternal 3 / UIKit 1`）**逐项完全一致**（12/12）；620 的父 Flags 全为 0（`620 里父 Flags != 0 的条目数: 0`）⇒ 两个口径在权威表上不分叉，差异只发生在假阳性上。

**最终数字（建议后续统一采用）**：

| 口径 | 数 | 组成 |
|---|---|---|
| 权威登记（`__swift5_types` 内 Parent→Module） | **620** | 1110 条里的 Subset |
| 真实描述符（620 + 6 条良构未登记） | **626** | 含 `LibraryTXTFilter`/`ReaderBackgroundCropGeometry`/`EbookWebRuntime`/`ReadiumEPUBSearch`/`AppUpdateService`/`DER` |
| 严格扫描（补证19） | **628** | 626 + 2 假阳性（`0x1009d7478` 父=UIKit、`0x1009e73f8` 父=__C） |
| 宽松扫描（补证20/21） | **629** | 628 + 1 假阳性（`0x1009e0a20`，父 Flags=0x40000） |

⇒ 之前「628 vs 629 不可定位」现在**闭合**：差额来源、判据、逐字节证据、分布对账全都给出。对结论（0 命中 P33 判别符）无影响，因为 3 条假阳性都在 626 之外。

* 口径建议：以后写「直连 Module 的类型数」用 **626**（或权威 620），并在脚注里说明扫描口径 628/629 各含 2/3 条假阳性。

### 2.4 条目 4：89 个 private 类型属性 —— **复核结论：89 这个数可复现（146 − 57），判定依据 = 「自身名字紧跟 `P33_<32hex>` 判别符」；该依据只是 private 的充分非必要观测面，反例检查 2 组全部通过（无假阳性），但有 1 组确定的反例说明它漏（`EbookWebRuntime` 型）**

**结论先行**：

1. **89 可复现**：重跑 `r398c_p33miss.py` 原文（本轮直接执行）：
   ```
   total types: 1110
   P33 判别符名集合: 77 名（去重）
   Parent=Anonymous(且该 Anonymous 的 Parent=Module) 的类型: 146
     命中 P33 名集合: 57 ; 未命中: 89
   ```
   与补证21 §2.2 完全一致。按 kind 分层（补证21 数据 + 本轮复核 146 的 kind 分布 `{17:Struct 90, 16:Class 50, 18:Enum 6}`）：57 命中 = **Class 50 + Struct 7**；89 未命中 = **Struct 83 + Enum 6**（50/50 Class 全命中，Enum 0/6 全未命中）。
2. **判别符抽取口径（关键，容易被写错）**：`priv_names` 的抽法是「全镜像找 `33_([0-9A-F]{32})`，然后读判别符**后面**的 `<十进制长度><名字>` 段」——因为私有判别符在 mangled 名里**插在上下文与实体名之间**：实测样例 `0x100aac28` 起为 `…xt_reader15EbookWebRuntime P33_33470547BB55D77A6BC4CCCD5EDD8963 14WarmupObserver`（`14` 是长度前缀，实体 = `WarmupObserver`）。
   * **本轮反例检查 0（口径敏感性）**：我另写了一个"拿 `P33_` **之前**的 token 当名字"的简化版（`r428a_89.txt` 第一段），结果「命中 0 / 未命中 146」——**错的**。所以 57/89 这个切分依赖「取判别符**之后**的 LEN 前缀名」这一条；任何"取前一个 token"的实现都会得出 146/0 的假结论。（本轮把它当反例留档，提醒后续不要重犯。）
3. **强推断规则本体**（补证20 §2.1 闭合的 IRGen 规则，本轮复核未发现反例）：`getAddrOfParentContextDescriptor`（`/tmp/irgen_dl/GenDecl.cpp:895-910`）：`if (!fromAnonymousContext && Type->isOutermostPrivateOrFilePrivateScope() && !Type->isUsableFromInline()) return {getAddrOfAnonymousContextDescriptor(Type), Direct}`；判据 `Decl::isOutermostPrivateOrFilePrivateScope()`（`/tmp/_gh_Decl.cpp:4500-4503`）。**镜像里不可直接读 access level**（描述符没有 access 字段），所以 89 个的 private 属性只能由「Parent 是 Anonymous 且 Anonymous 的 Parent 是 Module」反推 ⇒ **强推断，不是实测**。
4. **89 的第二观测面 = 仍然 0**（本轮新增核查，见 C）。

#### A. 89 的构成（`r398c_p33miss.py`，逐条名 + desc 已列于该脚本输出；此处只摘头尾与 kind 统计）

```
命中 57 = Class 50 + Struct 7        未命中 89 = Struct 83 + Enum 6
未命中样例：EPUBNoteEditor 0x1009d7dc0 / EbookSettingsPanel 0x1009d7e18 / MainTab 0x1009d8928(Enum) /
           ClosingBookTransition 0x1009d8968 / PendingDuplicateBatch 0x1009d8998 /
           ImportedBookResult 0x1009d8a0c / BookPreviewSheet 0x1009d8a3c / …
           ReorderScrollDirection 0x1009da1b0(Enum) …
未命中 89 个的线索分类统计: [('仅描述符名', 89)]  （即全镜像只有 Name 那一条 cstring，无 mangled/ObjC 名）
```
判据链：`occ == 1`（名字全镜像只出现 1 次 = 描述符 Name 的 cstring）⇒ 该类型没有任何 mangled / ObjC 名 ⇒ `P33_<hex>` 判别符没有落点 ⇒ 判别符测试**不可观测**（不是"漏扫"）。

#### B. 反例检查 1：名字撞字的 6 个（`occ >= 2` 的例外）—— 全部是子串撞字，不是 mangled 名

| 名字 | occ | 出现位置（实测） | 是否 mangled/ObjC 名 |
|---|---|---|---|
| `Triangle` | 13 | `0x1009ca329` 等 12 处 = Unicode 数据表里的 `LeftTriangle`/`LeftTriangleBar`/`NotLeftTriangle`/`NotLeftTriangleEqual`；1 处 `0x1009857a8`（描述符 Name） | **否** |
| `MainTab` | 2 | `0x10097ec78`（描述符 Name 串区）、`0x10097f637` = `CompactMainTabBar` 的子串 | 否 |
| `ReviewEditor` | 2 | `0x100988e58`（Name）、`0x1009bd2a0` = 界面文案 `...ReviewEditorBack` | 否 |
| `DayCell` | 2 | `0x10098a2fe/…30a` = `ReadingCalendarDayButtonStyle.DayCellView.DayCell.StatCard`（相邻类型名字符串） | 否 |
| `CatalogRow` | 2 | `0x10098f398`（Name）、`0x1009c0386` = `ReaderCatalogRow` 的子串 | 否 |
| `HREFNormalizer` | 2 | `0x100994206`（Name）、`0x1009c3c09` = 源文件路径 `…/Publication/HREFNormalizer.swift` | 否 |

⇒ 「occ==1」这条粗糙判据有 6 个例外，但逐条看过**没有一条**是 mangled/ObjC 名 ⇒ **89 的"无观测面"结论不受影响**（补证21 §2.2 第 5 条结论复核通过）。

#### C. 反例检查 2：粗暴 `33_` 子串搜索的 8 个假阳性（说明判据必须是 `P33_<32hex>` 精确形态）

本轮对 146 组做「符号化 mangled 名（`__swift5_typeref` 里 `01 <rel32>` 命中该描述符）±40 B 内是否出现 ASCII `33_`」，得 **8 个类型命中**：`EbookSettingsPanel(0x1009ec108)`、`Triangle(0x100a1d6a5)`、`EditableBookRow(0x100a2101c)`、`ShelfReturnPositionAnchor(0x100a20fd6)`、`StatisticsMoreView(0x100a49120)`、`StatisticsBooksView(0x100a49110)`、`StatisticsMetric(0x100a468d0)`、`ReaderScrollPagePositionPreferenceKey(0x100a74830)`。**逐条看字节全是 mangling 的替换索引记号 `A<n>_`，不是私有判别符**：

```
0x1009ec108 附近 ASCII：… y A136_ y A A y … A21_G A21_G A141_G A148_G G_Qo_ A33_G A154_G A129_G …
0x100a1d6a5 附近 ASCII：… yAAyAAyAByACyAAyAA y A33_ A Q G A40_G … （"33_" 前面是 'A'，即 stdlib 替换索引 A33_）
0x100a49120 附近 ASCII：… G A33_ tGG_A18_Qo_A21_G tGG …
0x100a74830 附近 ASCII：… A133_ Qo_ … A133_ GG_A77_ …（A133_ 里含子串 "33_"）
```
⇒ 真判别符形态只有 `P33_[0-9A-F]{32}`（镜像 90 处串命中，与补证21 §2.2 一致），**8/8 为假阳性**，89 个仍然拿不到任何判别符证据。

#### D. 反例检查 3（规则的反方向 / 假阴性方向）：`EbookWebRuntime`、`ReadiumEPUBSearch` 证明「没有 `P33_` 命中」不等于「不 private」

```
0x100aac28: …xt_reader15EbookWebRuntime P33_33470547BB55D77A6BC4CCCD5EDD8963 14WarmupObserver
0x1009b8913: _TtCO10txt_reader17ReadiumEPUBSearch P33_6A0582242AD85D1C280A7D75F7B8B78F 17LiteralCandidates
```
* 判别符 `P33_33470547BB55D77A6BC4CCCD5EDD8963` 属于 `EbookWebRuntime` 这个**上下文**（插在其名字之后、嵌套实体 `WarmupObserver` 之前）⇒ 该外层类型确为 private/fileprivate 作用域；而 `EbookWebRuntime` 自己的名字**并不出现在** `priv_names`（77 名集合）里（它在 6 条未登记描述符里，本来也不在 146 组）。
* 同理 `ReadiumEPUBSearch` 的 `P33_6A05…F` 在其嵌套 `LiteralCandidates` 之前。
* ⇒ **结论边界**：「名字紧跟 `P33_<hex>`」是 private 的**充分**观测，**不是必要**；89 个的 private 判定必须依赖 IRGen 规则（强推断）。这两个例子同时给「判别符属于外层上下文」提供了直接字节证据（与本轮条目 1 的"非 ASCII mangled 名 / 符号化 mangled 名"呼应）。

#### E. 本轮新核查：89 有没有 symbolic mangled 名可当第二观测面？——有引用但无判别符

对 146 组逐个做字节级 4B rel32 穷举（`r428a_89.txt`），**146/146 都有入边**，来源三类：
1. `__swift5_types` 表槽（`0x100ac5118..0x100ac6270`）——本来就是登记项；
2. `__swift5_typeref` 里 `01 <rel32>` 符号引用（非 4B 对齐，例如 `EPUBNoteEditor` 有 20+ 处）——即**符号化 mangled 名**；
3. 少量 `.0` 类相对引用（如 `0x10097cadc`、`0x1009d83cc`、`0x1009ecd20` 等，属元数据访问器/typeref 包装的参数记录，本轮不展开）。

⇒ 89 个**有符号化 mangled 名**（与条目 1 对 `LibraryTXTFilter` 的发现同源），但由 C 的逐条核查，**这些符号化名里没有 `P33_<32hex>` 判别符** ⇒ 第二观测面仍为 0，89 的 private 判定维持「强推断」。

**判定**：条目 4 = **复核通过（数可复现、判据边界钉死、3 组反例检查各自给出结论）**；89 个的 `private/fileprivate` 属性仍标注为**强推断（无实测）**，但不是「未证实」——判据、量化边界、反例都已列清，后续若拿到带 access-level 的 SIL/源码即可一次性实证。


## 三、更正

| 编号 | 旧口径（出处） | **本轮更正 / 推进** | 依据 |
|---|---|---|---|
| **更正 1** | 补证22 §四-4 / §2.2「`LibraryTXTFilter` / `ReaderBackgroundCropGeometry`：全镜像零入边（rel32 0 / rebase 0 / 8B 指针 0 / 无 mangled 名）」 | **推翻。两个描述符各有 1 条 4B rel32 入边**，都是 `__swift5_typeref` 里的 `01 <rel32>` 符号引用（`0x100a0cac9` → 0x1009d8848；`0x100a1a59d` → 0x1009d9518），**位于奇数偏移**（4B 对齐扫描必然漏）。另各有 1 / 2 处 `__swift5_capture` 捕获描述符引用同一 typeref blob | §2.1 A-B |
| **更正 2** | 补证21 §2.2 / 补证22 §2.2「6 条未登记描述符**无任何 mangled 名**」 | 精确化：**没有 ASCII mangled 名，但有符号化 mangled 名**（`__swift5_typeref` 的 `01 <rel32>` blob，`LibraryTXTFilter` 0x100a0cac8 / RBCG 0x100a1a59c，由 FD 的 `MangledTypeName` 直接点名）。两件事在旧报告里被混同 | §2.1 C |
| **更正 3** | 补证22 §2.2 B「`Records_ok.h:178-193` 布局：`+0x08 u16 Kind / +0x0a u16 FieldRecordSize / +0x0c u32 NumFields / +0x10 FieldRecord[12B]`」 | 补齐头两字段（漏了它们才导致"FD 起点"看起来错位）：`+0x00 MangledTypeName rel32`（→ 本类型的符号化 mangled 名）、`+0x04 Superclass rel32`（本镜像 2 条都是 0）。头 = **0x10 B**，字段记录区从 `+0x10` 开始（`Records_ok.h:185-188`） | §2.1 C |
| **更正 4** | 补证22 §四-5 / §2.4 D「`AnonymousContextDescriptorFlags`（`hasMangledName`）的读者：镜像侧 223 个 0x42 的 kindSpecificFlags=0，即便被读也是 0」+ 本轮任务书口径「读 `desc+0x10/0x14`（kindSpecificFlags 位）」 | ① **位位置更正**：`kindSpecificFlags` = `u32[desc+0x00] >> 16`（字节 `desc+0x02/+0x03`，`MetadataValues.h:1888-1891`）；`desc+0x10` = `Fields` rel32、`desc+0x14` = `NumFields`（Struct/Enum）或 `NumImmediateMembers`（Class）⇒ 「找读 desc+0x10/0x14 的站点」指错位置，本轮按真实位位置重扫。② **判定**：镜像内 `hasMangledName`（bit16 / `desc+0x02` bit0）**0 读者**；镜像内唯一读 kindSpecificFlags 的指令在 `0x100970b4c/0x100970b50`（`ParsedTypeIdentity::parse`），测 **bit1 = `TypeContextDescriptorFlags::HasImportInfo`**（`MetadataValues.h:1948`） | §2.2 A/B/C/D |
| **更正 5** | 补证22 §四-3 / §2.4 E「`isUnique` 的读者只有 libswiftCore 的 `Metadata.cpp:2671`；镜像侧无消费点，运行期命中未证实」 | **镜像内也有读者**：`__text` 尾部自带一份 `swift::equalContexts`（`0x1009709d4`，324 B；`0x1009709fc tbnz w19,#0x6` / `0x100970a04 tbnz w8,#0x6` 读 `isUnique`，`0x100970a08/0c and #0x1f` 读 kind，`0x100970a80` 递归 Parent，`0x100970a88-90` 把 kind 1/2 判 false，`0x100970ab0` strcmp 模块名，`0x100970ad0 tbz #0x4` 判 kind≥16），由 `0x100970008`（744 B 元数据查找函数，唯一外部调用点 `0x1009702c0`）调用。**可达性判据仍在镜像内**，「运行期是否真命中」仍未证实 | §2.2 D |
| **更正 6** | 补证21 §四-4 / 补证22 §四-6「628 vs 629 的 1 条：旧脚本不可复现，无法指认」 | **闭合**：差额 = `0x1009e0a20`（其父 `0x1009e0a26` 的 `Flags=0x00040000`，被补证19 的「父 `Flags==0`」挡掉、被补证20 起的「只查 kind」放过）。628 的 12 项按模块分布与补证19 §2.3 D 逐项吻合（12/12）。建议后续统一用 **620（权威）/626（真实描述符）** 作为分母 | §2.3 |
| **更正 7** | 补证21 §2.2 第 5 条「89 个未命中的 `occ` 全 = 1」 | 精确化：6 个 `occ≥2`（`Triangle` 13、`MainTab`/`ReviewEditor`/`DayCell`/`CatalogRow`/`HREFNormalizer` 各 2），本轮逐条定位出处，**全是子串撞字**（`LeftTriangle` Unicode 表、`CompactMainTabBar`、`ReviewEditorBack`、`DayCellView`、`ReaderCatalogRow`、`HREFNormalizer.swift` 源路径），**没有一个是该类型的 mangled/ObjC 名** ⇒ 结论不变 | §2.4 B |
| **更正 8** | 杂项-补证18 U2 / 补证22 §2.4 C「4B rel32 基准 = rel32 字段自身地址」 | 口径补强：`01/02 <rel32>` 这类符号引用的载荷字段**可以落在任意字节偏移**（本轮两例都是奇数地址），所以「4B rel32 全扫」必须做**字节级 4 相位**穷举（4 个相位各取 4B 对齐切片）；漏掉相位 1/3 就会得出「零入边」的假结论（补证22 就是这么得出 0 的） | §2.1 A-B |

## 四、未证实

**挂起（lldb / 外部域）三项，各一行**：

1. **`_$sypN + 8` 的 libswiftCore 侧语义**：未证实。判据：从 iOS 17 dyld shared cache 抽 `libswiftCore.dylib`，看 `_$sypN` 数据符号前 32 B（是否带 `0x8` 的 offset/to 字段，即一个 "relative pointer 到 `type metadata for Any`" 的符号别名）。已排除路径：镜像内 8B 槽 `0x100b1d950` bind `_$sypN`，槽本身不含信息（绑定由 dyld 填）；`/tmp/rt_dl`、`/tmp/swift_src`、`/tmp/r380` 无 `Any` 的别名数据定义（只有 `BuiltinTypes.def` 的符号名声明）。
2. **libswiftCore 的 `swift_dynamicCast → AnyHashable` 分支是否调 `swift_conformsToProtocol`**：未证实。已排除：本地 `/tmp/rt_dl`、`/tmp/swift_src`、`/tmp/r380`、`/tmp/irgen_dl` 都没有 `DynamicCast.cpp`；镜像 `r358_binds` 9546 条里 `_swift_conformsToProtocol` **0 导入**；本地唯一 `swift_conformsToProtocolCommon` 在 `MetadataLookup.cpp:2346`（demangler 的关联类型解析，非 dynamicCast）。下一步：取 `swift-6.2.1 stdlib/public/runtime/DynamicCast.cpp`，或反汇编 `libswiftCore` 的 `swift_dynamicCast`。
3. **`isUnique` 是否在某次运行期 lookup 真被读到**：未证实（本轮把读者前移到镜像内 `0x1009709fc` + 调用者 `0x1009702c0 ← 0x100970008`，但 `0x100970008` 自身在镜像里**没有任何 rel32/8B 引用**，只能靠节枚举/挂钩进入）。判据：`equalContexts`（`0x1009709d4`）下断点 + 看 `a`/`b` 是否为 0x42 Anonymous（如 `0x1009d7a54`、`0x1009d8678` 一类）。

**本轮新增未证实（各有已排除路径 + 下一步）**：

4. **`__swift5_capture` 那 3 条捕获描述符属于哪些闭包**：未证实。已排除：3 个 `CaptureDescriptor` 头（`0x100abf8c4` / `0x100abf5a0` / `0x100abf614`）与 6 个 `CaptureTypeRecord` 地址的 4B rel32 / 8B 绝对 / rebase 反查**全 0**（`r428a_typeref.py`），唯一"命中"（`0x100aaf626`）已判定为假阳性（读的是某 FieldRecord `FieldName` 字段内部）。下一步：在 `__swift5_capture` 里按 16 B 网格把 3 条记录归属到相邻的 closure context 记录，再对齐到 `__text` 里使用该上下文布局的闭包函数（需先确定 capture 表的索引约定）。
5. **`ReaderBackgroundCropGeometry.zoom` 的字段类型**：未证实。typeref `0x100a5cfe4` = `02 <rel32>`（sym02，间接）→ 槽 `0x100b1dcf0`，槽值 `22 0a 00 00 00 00 10 80` 的 chained-fixup 形态解出的目标落在 `__text` 一侧（不是 `__constg_swiftt` 描述符），本轮未展开。已排除：该字段与 `source/viewport/offset`（同一条 typeref → `0x1009d7398 = CGSize`）**不是同一类型**。下一步：按 dyld chained-fixup 位域（bind vs rebase 判别位）解 `0x100b1dcf0`。
6. **内嵌 Swift 运行时副本（`__text` 尾部 139 个函数）的来源**：未证实。已知：含 `equalContexts`、`ParsedTypeIdentity::parse`、一个 744 B 的元数据查找函数（带 bss 原子缓存）、`getsectiondata`/`dlsym`/`objc_addLoadImageFunc`、字符串 `__swift5_proto`、`swift_getObjCClassMetadata`、`_TtCs12_SwiftObject`、`_Z19voucher_needs_adoptP9voucher_s`、`__tsan_acquire/release`、`swift_task_escalate`。已排除：不是 libswiftCore.dylib 的导入（这些代码在 `__text` 内、有本镜像 `__TEXT` 地址）。下一步：查 `__DATA,__swift_hooks` / `__swift51_hooks` / `__swift56_hooks` / `__s_async_hook` 四节的槽是否指向这片函数（本轮只看了节存在性）。
7. **`0x1009d7478` / `0x1009e73f8` 两条假阳性的父描述符是什么结构**：未证实（父字节分别是 `00 00 00 00 | 00 00 00 00 | rel→'UIKit'` 与 `…rel→'__C'`，都是「零 flags + parent 0 + 名字」的巧合结构）。对结论无影响，列为下次顺手核对项。

## 五、本轮新脚本清单（前缀 `r428a_`，均放 `/tmp/txtr/`）

| 文件 | 说明 | 关键产物 |
|---|---|---|
| `/tmp/txtr/r428a_inbound.py` | **条目 1**：两描述符的**全口径入边重扫**。① 字节级 4 相位 `s32(off)+vaddr(off)==T` 穷举（numpy）；② 8B 绝对 + chained-fixup rebase 形态（lo32+hi32≠0）；③ `r171_fixups.pkl` `rev` 反查；④ Mach-O 43 节在场性清单 | `4B rel32 = 1/1`（`0x100a0cac9` / `0x100a1a59d`，`__swift5_typeref`）；8B 0/0；fixups rev 0/0；`__swift5_types2` / `__swift5_optyperef` **ABSENT** |
| `/tmp/txtr/r428a_typeref.py`（输出 `r428a_typeref.out`） | **条目 1**：`FieldDescriptor` 全字段解码（含 +0x00 `MangledTypeName` / +0x04 `Superclass`）、symbolic mangled name token 化（`01`/`02 <rel32>` 解到描述符或槽）、`__swift5_capture` `CaptureDescriptor` + `CaptureTypeRecord` 定位 | FD 头字段指向本描述符（自指）；`bits`/`tail`、`source`/`viewport`/`zoom`/`offset` 字段名与类型；capture 3 处归属（`0x100abf8c4`/`0x100abf5a0`/`0x100abf614`） |
| `/tmp/txtr/r428a_ksf.py`（输出 `r428a_ksf.out`） | **条目 2**：`full.asm` 2,477,266 条指令全扫，六种 kindSpecificFlags 读取形态（A `tst #0x10000`、B `tbnz #0x10`、C `lsr #16`、D `ubfx #16,#n`、E `ldrh [x,#2]`、F `ldrb [x,#2]`），每条候选打 `r176_fstarts` 函数边界 + 前后文 + 源寄存器定义 + 是否有 kind 判定 | 候选计数 `{D:51, C:73, F:109, A:8, E:3, B:3}`；A/B/E 共 14 条逐条判否（附上下文原文） |
| `/tmp/txtr/r428a_cnt628.py` | **条目 3**：628/629 双口径复现（严格 `module_of` 加 `Flags==0` / 宽松 `module_at`），差集元凶位、按模块分布、620 父 Flags 校验 | 629 / 628 同屏输出；差 1 = `0x1009e0a20`（父 Flags=0x40000）；628 分布 12 项 = 补证19 §2.3 D |
| `/tmp/txtr/r428a_89.txt` | **条目 4**：146 组的 4B rel32 入边穷举（字节级 4 相位）+ kind 分布；同时留档「简化 owner 抽名」的失败结果（0/146）作为口径反例 | 146 个类型全部有入边（`__swift5_types` 槽 + `__swift5_typeref` symref）；kind `{17:90, 16:50, 18:6}` |

复现命令（全部 < 60s，除 `r428a_ksf.py` 约 40-60s）：

```bash
cd /tmp/txtr
python3 r428a_inbound.py --detail                         # 条目1 入边（24s）
python3 r428a_typeref.py > r428a_typeref.out              # 条目1 FD/capture 解码
python3 r428a_ksf.py > r428a_ksf.out                      # 条目2 bit16 全扫
python3 r428a_cnt628.py                                   # 条目3 628 vs 629
python3 r398c_p33miss.py                                  # 条目4 复核 57/89（复用旧脚本）
rg -n '\ttst\tw\d+,\s*#0x10000$|\ttbnz\tw\d+,\s*#0x10,' full.asm   # 条目2 交叉核对
```

（报告终 · 第 428 轮 A 支 · 补证23）
