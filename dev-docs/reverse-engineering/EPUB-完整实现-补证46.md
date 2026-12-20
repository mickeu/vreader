# EPUB 完整实现 · 补证46（第 400 轮 A 支）

目标：静页阅读（txt-reader 1.2.10，arm64）反汇编取证，只做点名的 5 条（1 主攻 `ReaderCatalogList` metadata 是否真存在；2 主攻 `EbookBookmark` / `ArchivedReadingBook` 逐槽仿真；3 次攻 stub 符号名核对；4 次攻 AnyHashable stdlib 尺寸独立复核；5 一行判定 SwiftUI.Color 的 completer 路径）。

素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，vmaddr 基 0x100000000，vaddr→fileoff = vaddr-0x100000000）、`/tmp/txtr/full.asm`、`r176_fstarts.json`（函数边界唯一可信源）、`r368_stubmap.json`、`r358_binds.json`、`r171_fixups.pkl`、`r395c_types.py` / `r395c_url.py` / `r387c_fov.py`（作库 import）。本轮新脚本前缀 `r400a_`（见 §五）。

**一句话**：5 条全部有结论 —— ① `ReaderCatalogList` 的「静态 metadata 找不到」**不是数据缺口而是结构性**：它是**泛型 struct**（flags `0xd1`，accessor 尾调 `swift_getGenericMetadata`），metadata 由 `GenericValueMetadataPattern 0x10098d4a0` 的 CompletionFn `0x100400cb8` 在运行期调 `swift_initStructMetadata` 现算，本轮**已取到该调用点的 6 个 fieldTypes 指针 + FOV 基址 md+0x30 + 4 个 FOV 下标锚点**（size/stride 随 `Item.ID` 变，给出两档）；② `EbookBookmark` = **size/stride 0x70 / 0x70，FOV `[0x00,0x10,0x58,0x68]`**（4 字段名 + 类型全解），`ArchivedReadingBook` = **0x80/0x80，FOV `[0x00,0x10,0x20,0x30,0x40,0x44,0x48,0x58,0x60,0x70,0x78]`**（与补证21 主选一致，11 字段名补齐）；③ `0x100976e50/0x100977048/0x100976d18` = **`_swift_getEnumCaseMultiPayload` / `_swift_retain`（不是 release！）/ `_swift_bridgeObjectRetain`**；④ AnyHashable 的 stdlib 侧定义**本地源码副本里没有** ⇒ 未证实（只给「需什么」）；⑤ **一行判定**：`0x1001bbd70` 根本不是 SwiftUI.Color 的访问器而是 `Optional<Date>` 访问器 ⇒ Item 5 的前提不成立，Color 在 completer 里走的是「singleton-aggregate 剥层 → `&$sBoWV+0x40`」不是 `md[-8]+0x40`，与 3 个 mi=0 静态样本的 8 B **无冲突**（并借此把 Book 的 stride 复算成 **0x148**，与 r366 主选候选吻合）。

---

## 一、结论汇总表

| # | 点名条目 | 结论（闭合度） | 关键判据 | 节 |
|---|---|---|---|---|
| 1 | `ReaderCatalogList`（desc `0x1009db9e4`，mi=0，6 字段）metadata / VWT / FOV 是否存在 | **闭合（否定「缺失」）+ 布局给到「前缀静态 + 1 项运行期」**：静态 md **不存在且不应存在**——该类型是**泛型 struct**（flags `0xd1` = `0x51 | 0x80`；accessor `0x100401edc` 尾调 `_swift_getGenericMetadata`）。metadata 由 pattern `0x10098d4a0` 的 CompletionFn `0x100400cb8` 在 `swift_initStructMetadata` 里现算（6 个 fieldTypes + offsets@md+0x30）。运行期 size/stride = **0x108/0x108（`Item.ID` 为 9B Optional 时）或 0x110/0x110（`Item.ID`=UUID 时）**；FOV 两档见 §2.1.4 | desc flags/accessor 机器码；pattern 16B；CompletionFn `0x100400d4c-0x100400d60`；4 个 FOV 下标锚点 | §2.1 |
| 2 | `EbookBookmark`（`0x1009d7830`，mi=1，4 字段）/ `ArchivedReadingBook`（`0x1009d9258`，mi=1，11 字段）逐槽仿真 | **`EbookBookmark` 闭合到「前缀全静态」**：size=**0x70(112)** / stride=**0x70** / align 8，FOV `[0x00,0x10,0x58,0x68]`（`id:UUID` `location:EbookLocation` `label:String` `createdAt:Date`）；**`ArchivedReadingBook` 复核闭合**：size=**0x80(128)** / stride=**0x80**，FOV `[0x00,0x10,0x20,0x30,0x40,0x44,0x48,0x58,0x60,0x70,0x78]`（与补证21 主选逐项一致；本轮补齐 11 个字段名） | 两个 completer 压栈槽 + 24B TypeLayout 直读 + FieldRecord 解码 | §2.2 |
| 3 | stub 符号名核对（`0x100976e50` / `0x100977048` / `0x100976d18` 等） | **闭合**：`0x100976e50`=`_swift_getEnumCaseMultiPayload`、`0x100977048`=`_swift_retain`、`0x100976d18`=`_swift_bridgeObjectRetain`、`0x10097709c`=`_swift_storeEnumTagMultiPayload`、`0x100976fb8`=`_swift_initStructMetadata`、`0x1009724e8`=`_$s10Foundation3URLVMa`（另附 11 枚同族） | `r368_stubmap.json` 地址→符号 + 该地址 GOT 槽的 `r358_binds.json` bind 双证 | §2.3 |
| 4 | AnyHashable stdlib 侧尺寸 40B 独立复核 | **未证实（材料缺）**：本地副本 `/tmp/rt_dl`、`/tmp/swift_src`、`/tmp/irgen_dl`、`/tmp/r380` 内**无** `AnyHashable` 的 stdlib 定义（`rt_dl/t.json` 只是 `stdlib/public/runtime` 的 GitHub 目录清单，不含 AnyHashable.swift）。镜像侧只确认 GOT `0x100b1d078` → bind `_$ss11AnyHashableVMn` | §2.4 | §2.4 |
| 5 | SwiftUI.Color 为何 completer 走 `md[-8]+0x40` 而 3 个 mi=0 struct 按 8B 静态内联 | **一行判定：前提错 ⇒ 无此矛盾**。`0x1001bbd70` = `Optional<Date>` 元数据访问器（`bl _$s10Foundation4DateVMa` 后 `bl _$sSqMa`），补证45 §2.1.2 把它当 Color Ma 是**回退到补证20 之前的旧误标**；Book 的 `accent: Color`（slot18）实际取的是 GOT `0x100b1c548`=`_$sBoWV`+0x40（`Builtin.NativeObject` 8/8），走的是 `MetadataRequest.cpp:3721` 的 singleton-aggregate 剥层分支（`GenType.cpp:2839-2881`）。**零实参、与 3 样本一致**，无需 SwiftUI swiftinterface | 机器码 + `r358_binds.json` + irgen 源码 file:line | §2.5 |

---

## 二、逐条证据

### 2.1 条目 1：`ReaderCatalogList`（desc `0x1009db9e4`）—— 泛型 struct，静态 metadata 结构性地不存在

#### 2.1.1 desc 头与 flags：flags `0xd1` ⇒ 泛型

`r400a_struct.py rec 0x1009db9e4`（原文）：

```
=== desc 0x1009db9e4 name=ReaderCatalogList flags=0x000000d1 kind=17 mi=0 NumFields=6 FOVOff=6
    raw[0:0x20]: d1 00 00 00 7c b8 ff ff 84 1a fb ff ec 64 a2 ff f8 da 0c 00 06 00 00 00 06 00 00 00 b8 21 1a 00
    FieldDescriptor @0x100aa94ec
    recordSize=12 numFields=6
    [ 0] flags=0x0000 name=items        (@0x100a985f8)  typeref@0x100a445e4  stream=SayxG
    [ 1] flags=0x0000 name=currentID    (@0x100a985fe)  typeref@0x100a78aac  stream=2ID<SR2 _$ss12IdentifiableMp>QzSg
    [ 2] flags=0x0000 name=settings     (@0x100a976ba)  typeref@0x100a5d040  stream=<SR2 0x1009d8e38 ReaderSettings>
    [ 3] flags=0x0000 name=maximumListHeight (@0x100a98460) typeref@0x100a5cfe4 stream=<SR2 _$s12CoreGraphics7CGFloatVMn>
    [ 4] flags=0x0000 name=row          (@0x100a98608)  typeref@0x100a445ea  stream=q_xc
    [ 5] flags=0x0002 name=_contentHeight (@0x100a9860c) typeref@0x100a5d470  stream=<SR2 _$s7SwiftUI5StateVMn>y<SR2 _$s12CoreGraphics7CGFloatVMn>G
```

- `flags=0xd1`：`0xd1 & 0x1F = 0x11 = 17`（struct，`ContextDescriptorKind`）；`(flags>>16)&3 = 0`（mi=0）；**`0xd1 = 0x51 | 0x80`**。全镜像只有 **3 个** desc 带 `0x80` 位且（见下）accessor 尾调 `swift_getGenericMetadata`：`0x1009da884 SavedMarksList`、`0x1009db9e4 ReaderCatalogList`、`0x1009e995c Units` ⇒ **`0x80` = 「是泛型（有 generic context）」判据**（R400-1，强推断：3/3 对应、其余 1107 条 0 例）。
- `FOVOff = 6`（+0x18）不是常见的 2 ⇒ FOV 向量基址 = `md + 8×6 = md+0x30`（与 359 规则「泛型 FOV 基址 = md + 0x10 + 8×参数量」同形，此处参数量 = 4 words）。

#### 2.1.2 ① accessor 的 `bl` 站点 + `ldrsw [x0,#imm]`：4 个 FOV 下标实测被读

accessor = `desc+0xc` 相对 → `0x100401edc`：

```
100401edc: adrp x2, 0x1009db000
100401ee0: add  x2, x2, #0x9e4        ; x2 = desc 0x1009db9e4
100401ee4: b    0x100976e80           ; = _swift_getGenericMetadata（stubmap + GOT 0x100b1dab8）
```

（对照：mi=0 非泛型 struct 的 accessor 是 `adrp x0, md; add x0,x0,#off; mov x1,#0; ret`，如 `0x100401ee8` = `ReaderPanelHeightPreferenceKey`（desc `0x1009dba2c`，紧邻本类型之后，flags `0x51`）。**同一个 desc 区的两条 accessor 形态直接给出「非泛型 mi=0」vs「泛型 mi=0」的判别法**。）

`r400a_anchor.py 0x100401edc 6` → full.asm 里 **14 处** `bl 0x100401edc`，其中紧随 `ldrsw x8,[x0,#imm]` 且 `(imm-0x30)%4==0` 的站点：

| # | 站点 | 紧随指令原文 | FOV 下标 | 读法/宽度 |
|---|---|---|---|---|
| 1 | `0x1003aeaa8` | `1003aeaac: ldrsw x8,[x0,#0x38]` → `add x8,x23,x8` → `1003aeab4: ldrb w8,[x8,#0x4b]` | **FOV[2]** | 单字节读 `+0x4b` = `ReaderSettings.nightMode`（任务书：ReaderSettings `+0x4b nightMode: Bool`）⇒ **field2 = settings** ✔ |
| 2 | `0x1003b0124` | `1003b0128: ldrsw x8,[x0,#0x40]` → `add x8,x9,x8` → `1003b0134: ldp x9,x20,[x8]` | **FOV[4]** | `ldp` = 16 B 拷贝 ⇒ field4 = `row`（厚闭包 16 B）✔ |
| 3 | `0x1003b0264` | `1003b0268: ldrsw x8,[x0,#0x44]` → `add x8,x19,x8` → `ldr d9,[x8]` + `1003b0274: ldr x21,[x8,#0x8]` | **FOV[5]** | 8+8 = 16 B ⇒ field5 = `_contentHeight: State<CGFloat>` ✔ |
| 4 | `0x1003b030c` | `1003b0310: ldrsw x8,[x0,#0x44]` → `ldr d0,[x8]` + `ldr x8,[x8,#0x8]` | **FOV[5]** | 同上（第二宿主）✔ |
| 5 | `0x1003b0424` | `1003b0428: ldrsw x8,[x0,#0x34]` → `add x1,x10,x8` | **FOV[1]** | 只做地址算术（把 field1 当参数/投影传），不给宽度 ⇒ `currentID: Item.ID?`（运行期宽度）✔ |

其余 9 处站点不读 FOV 槽：`0x1003ad60c / 0x1003aef20 / 0x1003afd44 / 0x10040a404 / 0x10040a534 / 0x10040a5b4 / 0x10040a728 / 0x10040a8b0 / 0x10040a9f8` —— 它们 `ldur x8,[x0,#-0x8]` 后取 **VWT+0x50 flags / +0x40 size**（`ldrb w8,[x8,#0x50]; add x9,x8,#0x30; bic x8,x9,x8` = align 技巧）与 `ldr x8,[x8,#0x40]`（size），即用**整类型**的 size/stride 做栈分配/拷贝。**这类站点恰好证明「泛型实例化后的 size 是运行期量」**。

#### 2.1.3 ② 指向 desc 的引用面（8B / 4B rel32 / fixup）

- **8B 原始指针（非 fixup）**：0 处（`D.find(pack('<Q',0x1009db9e4))` 无命中）。
- **fixup rebase 槽**：1 处 `0x100b18198`（`r171_fixups.pkl`：`('rebase', 0x1009db9e4)`）——它落在一张 **desc 指针表**里（邻位 `0x100b18190→0x1009d84f0`、`0x100b181a0→0x1009da400`、`0x100b181a8→0x1009d82b8`…），**不是 metadata 的 Description 字段**（该表位 `md = slot-8` 的 `u32(md)&0xFFFF = 0x84f0 ≠ 0x200`）⇒ `static_vwt()` 空是**正确**的：**这个类型没有静态 md**。
- **4B rel32（基准=该 rel32 自身，含非 4 对齐槽）**：全镜像 **7 处**（numpy 4 字节步进 × 4 偏移量扫描）：
  - `0x100ac56a8`：`__TEXT,__swift5_types` 第 356 项（`0x100ac5118+4×356`）⇒ 该 desc 已登记进类型表 ✔
  - `0x100a7fc75`、`0x100a78aa7`、`0x100a79f4b`：`__swift5_typeref` 区（符号引用记录，形如 `01 <rel32>`）
  - `0x10098df58`：`__cstring/__swift5_fieldmd` 邻域（`01 <rel32>` 形态）
  - `0x1009db9dc`、`0x1009dbe04`：邻近描述符的 typeref 记录（`08 00 00 00 | 02 00 00 00` 形态）
- 结论：**不存在「漏扫」的静态 md**；也**不存在**指向自己的 metadata 指针（因为泛型 metadata 每次实例化现场分配，见下）。

#### 2.1.4 ③ 运行期构造：`GenericValueMetadataPattern 0x10098d4a0` → CompletionFn `0x100400cb8`

**pattern 定位**（`r400a_struct.py` / 手算，判据来自 `TargetTypeGenericContextDescriptorHeader`：`/tmp/swift_src`…`/tmp/r380/swift_Metadata.h:3740-3755`）：泛型 type desc 之后紧跟 `[rel InstantiationCache][rel DefaultInstantiationPattern][GenericContextDescriptorHeader]`（`GenMeta.cpp:1573-1590`）：

```
desc+0x1c: 0x001a21b8  → 0x100b7dbb8      ; GenericMetadataInstantiationCache
desc+0x20: 0xfffb1a9c  → 0x10098d4a0      ; GenericValueMetadataPattern（16B）
  0x10098d4a0: 0xffa73810 | 0xffa73814 | 0x40000000 | 0x001a2dac
    +0 InstantiationFn = 0x100400cb0 :  mov w3,#0x38 ; b 0x100976cb8 = _swift_allocateGenericValueMetadata
    +4 CompletionFn    = 0x100400cb8
    +8 PatternFlags    = 0x40000000（Struct 类 metadata kind，任务书 341 规则）
    +0xc ValueWitnesses = 0x100b30258
        VWT@0x100b30258: size=0 stride=0 flags=0x400000(Incomplete) align=1  ← 占位（懒布局）
desc+0x24: 02 00 | 02 00 | 04 00 | 00 00   ; NumParams=2, NumRequirements=2, NumKeyArguments=4, Flags=0
desc+0x2c: 80 80                           ; 2×GenericParamDescriptor（1B 各一，key 位在）
desc+0x30: req0 Flags=0x80(Protocol+key) Param rel -> 0x100a78a64 ("x")    union -> 0x100b319b0 -> bind _$ss12IdentifiableMp
desc+0x3c: req1 Flags=0x80(Protocol+key) Param rel -> 0x100a4458e ("q_")   union -> 0x100b319f8 -> bind _$s7SwiftUI4ViewMp
desc+0x48: 下一描述符 ReaderPanelHeightPreferenceKey（flags 0x51）起
```

按 `r267_GenericContext.h:36-118`（`NumParams u16 / NumRequirements u16 / NumKeyArguments u16 / Flags`）＋`GenMeta.cpp:446/594`（params 1B 各一后 pad 到 4 字节对齐）逐字节对上：**`ReaderCatalogList<Item: Identifiable, Content: View>`**（req0 `x` → `Swift.Identifiable`；req1 `q_` → `SwiftUI.View`；字段 4 的 mangled `q_xc` 按 `r393a_mangling.rst:848-875` 读作「`c` = 函数类型、返回 `q_`=第 2 参、参数 `x`=第 1 参」⇒ **`row: (Item) -> Content`**，强推断）。

**CompletionFn `0x100400cb8` 机器码（原文，只摘关键行）**：

```
100400cd8: str   x8, [sp]              ; sp+0x00 = [0x100b1c528]+0x40 = _$sBbWV+0x40  (BridgeObject 8/8)
100400cdc: ldr   x1, [x0, #0x20]       ; 通用上下文实参
100400ce0: ldr   x2, [x0, #0x10]
100400ce4-0x100400cf8:
    x3 = [0x100b1d158] = _$ss12IdentifiableTL ; x4 = [0x100b1c4d8] = _$s2IDs12IdentifiablePTl
    w0 = 0xff ; bl 0x100976e38 = _swift_getAssociatedTypeWitness
100400cfc: mov  x1, x0
100400d00: mov  w0, #0x13f
100400d04: bl   0x10097556c            ; = _$sSqMa（Optional 的泛型元数据访问器）→ Optional<Item.ID> md
100400d08: cmp  x1, #0x3f ; b.hi fail
100400d10: ldur x8, [x0, #-0x8]        ; ← 取 Optional<Item.ID> 的 VWT
100400d14: add  x8, x8, #0x40          ; md[-8]+0x40（这正是「resilient/泛型宽度」分支）
100400d1c: x9 = 0x10098d488            ; 24B TypeLayout（ReaderSettings）
100400d20: stp  x8, x9, [sp, #0x8]     ; sp+0x08 = Optional<Item.ID> TypeLayout* ; sp+0x10 = 0x10098d488
100400d28: ldr  x8, [0x100b1c538]      ; _$sBi64_WV → +0x40
100400d38: ldr  x9, [0x100b1d968]      ; _$syycWV  → +0x40
100400d3c: stp  x8, x9, [sp, #0x18]    ; sp+0x18, sp+0x20
100400d44: add  x8, x8, #0xea0  (= 0x10098bea0)  ; 24B TypeLayout（State<CGFloat>）
100400d48: str  x8, [sp, #0x28]
100400d4c: mov  x3, sp                 ; fieldTypes[]
100400d50: add  x4, x19, #0x30         ; offsets 目的 = md + 0x30   ← 与 FOVOff=6 一致
100400d5c: mov  w2, #0x6              ; numFields = 6
100400d60: bl   0x100976fb8            ; _swift_initStructMetadata(md, w1=0x0, 6, types, md+0x30)
```

6 个 fieldTypes 槽（**逐槽 B 位/数值**）：

| i | 槽值来源 | 24B / VWT 地址 | size | align | flags | 判读（对上 FieldRecord） |
|---|---|---|---|---|---|---|
| 0 | `GOT 0x100b1c528`=`_$sBbWV` `+0x40` | GOT 槽 `0x100b1c528` | **8** | 8 | `_$sBbWV`=Builtin.BridgeObject 8/8（任务书 399 规则） | `items: [Item]`（`SayxG`，数组=8 B BridgeObject）✔ |
| 1 | `md[-8]+0x40`（`Optional<Item.ID>`，`_$sSqMa`） | 运行期 | **运行期（9 或 17）** | 8 | — | `currentID: Item.ID?` ✔ |
| 2 | 24B@`0x10098d488` | 0x10098d488 | **194(0xc2)** | 8 | flags 0x2030007 (stride 200) | `settings: ReaderSettings` ✔（任务书 21 字段 194 B 完全吻合） |
| 3 | `GOT 0x100b1c538`=`_$sBi64_WV` `+0x40` | GOT 槽 `0x100b1c538` | **8** | 8 | Builtin.Int64 8/8 | `maximumListHeight: CGFloat` ✔ |
| 4 | `GOT 0x100b1d968`=`_$syycWV` `+0x40` | GOT 槽 `0x100b1d968` | **16** | 8 | `yyc` = `() -> ()` | `row: (Item) -> Content`（厚闭包；判据 `MetadataRequest.cpp:3759-3764`：Representation::Thick ⇒ 「all function types look like () -> ()」）✔ |
| 5 | 24B@`0x10098bea0` | 0x10098bea0 | **16** | 8 | flags 0x210007 | `_contentHeight: State<CGFloat>`（`State<T>` = alignUp(sizeof T,8)+8 = 16）✔ |

**复算（`r400a_layout.py`，performBasicLayout，判据 `StructMetadataVisitor.h:48-70`）**：

```
# 档 A：Item.ID = Int（Optional<Int> 9/8；或任何 9..16 B 的 ID）
ReaderCatalogList  items 8/8 @0x00 | currentID 9/8 | settings 194/8 | maxH 8/8 | row 16/8 | _contentHeight 16/8
  → FOV [0x00, 0x08, 0x18, 0xe0, 0xe8, 0xf8]   size 0x108(264)  stride 0x108
# 档 B：Item.ID = UUID（Optional<UUID> 17/8，⇒ 例 Book.id）
  → FOV [0x00, 0x08, 0x20, 0xe8, 0xf0, 0x100]  size 0x110(272)  stride 0x110
# 若 Item.ID 宽度 ≤ 8（如 UInt32）→ FOV[2]=0x10 → [0x00,0x08,0x10,0xd8,0xe0,0xf0] size 0x100
```

**闭合度**：desc/字段/泛型签名/pattern/completer 6 槽/4 个 FOV 下标锚点 **全静态可得**；**size/stride 与 FOV[2..5] 的绝对数值取决于实例化时 `Item.ID`（即泛型实参）** ⇒ 只能给分档（这满足点名条目要的「明确结论 + 判据」：*不可静态得单值，可静态得「随 ID 变」的闭式*）。实参是谁：`bl 0x100401edc` 的 14 处站点在调之前都 `sub x1, x29, #imm` 把 **4 word key 区**（`x22/x9/x10/x8` 4 个 metadata/witness 指针）放在栈上再 `mov x0,#0`，**需数据流追踪**（§四-3）。

**顺带（FieldRecord 核对）**：6 条 FieldRecord 全部按 12 B `{flags u32, type_rel, name_rel}` 解出（见 §2.1.1）；名字是裸 C 串（`items` @0x100a985f8、`currentID` @0x100a985fe、`settings` @0x100a976ba、`maximumListHeight` @0x100a98460、`row` @0x100a98608、`_contentHeight` @0x100a9860c）；**flags 只有 field5 带 `0x2`（IsVar 包装器）** ⇒ `_contentHeight` 是 `@State`（`_` 前缀 + `IsVar`），其余是 `let`/`var` 普通存储。与 SwiftUI View 惯例一致。

---

### 2.2 条目 2：`EbookBookmark` / `ArchivedReadingBook` 逐槽仿真（mi=1）

#### 2.2.1 静态 metadata：两个都是「懒占位」（size 0 / flags 0x400000 / FOV 全 0）

`r400a_struct.py md 0x1009d7830 0x1009d9258`：

```
=== desc 0x1009d7830 EbookBookmark mi=1 NumFields=4   rebase->desc: ['0x100b18090'(desc 表), '0x100b6d900'(md+8)]
    静态 md=0x100b6d8f8   VWT=0x100b6d880   size=0 stride=0 flags=0x00400000 align=1
    md raw[0:0x40]: 00 02 00 00 00 00 00 00 | 30 78 9d 00 01 00 00 00 | 00×0x30
    VWT raw[0:0x58]: 8 个 witness(rel) + size=0 stride=0 flags=0x400000 xi=0
    FOV@0x100b6d908 = ['0x0','0x0','0x0','0x0']
=== desc 0x1009d9258 ArchivedReadingBook mi=1 NumFields=11   rebase->desc: ['0x100b181d0', '0x100b740e0']
    静态 md=0x100b740d8   VWT=0x100b74060   size=0 stride=0 flags=0x00400000 align=1
    FOV@0x100b740e8 = 11×0x0
```

- `md+0x00 = 0x00000200`（低 16 位 = 0x200 Struct 类型元数据 kind）；`md+0x08` = **desc 指针**（`30 78 9d 00 01 00 00 00` = 0x1009d7830 / `58 92 9d 00 01 00 00 00` = 0x1009d9258）⇒ 这就是 `inv_rebase(desc)` 第二处站点（`slot = md+8`），`static_vwt()` 的 `md = slot-8` 判据成立。
- `md+0x10` 起 = FOV 向量（FOVOff=2 words 非泛型 ⇒ `md+0x10`），**全 0** = 懒布局占位（任务书 359 规则「resilient 类型静态 FOV 本就为 0」）。
- 故 size/stride/FOV 只能由 completer 仿真给（下面 2 个 completer 的机器码原文是证据）。

#### 2.2.2 `EbookBookmark`（desc `0x1009d7830`，completer `0x10002b3f8`，4 字段）

FieldRecord（`r400a_struct.py rec`）：

```
[ 0] flags=0x0002 name=id         typeref@0x1009eaae4  stream=<SR2 _$s10Foundation4UUIDVMn>            → Foundation.UUID
[ 1] flags=0x0002 name=location   typeref@0x1009ea5f4  stream=<SR1 0x1009d737c ?>                     → EbookLocation（本镜像 struct，desc 0x1009d737c）
[ 2] flags=0x0002 name=label      typeref@0x1009ea5de  stream=SS                                       → String
[ 3] flags=0x0002 name=createdAt  typeref@0x100a5cdf8  stream=<SR2 _$s10Foundation4DateVMn>            → Foundation.Date
```

completer 机器码（原文，`0x10002b3f8..0x10002b478`）：

```
10002b408: mov  x19, x0
10002b40c: mov  w0, #0x13f
10002b410: bl   0x100972824              ; _$s10Foundation4UUIDVMa（stubmap, GOT 0x100b19730）
10002b414: cmp  x1, #0x3f ; b.hi 0x10002b47c（失败返回 state=0x3f）
10002b41c: ldur x8, [x0, #-0x8]          ; UUID md[-8] = UUID VWT
10002b420-24: x9 = 0x10097aa58           ; 24B TypeLayout（EbookLocation）
10002b428: add  x8, x8, #0x40            ; VWT+0x40 = Size 字段地址（=一个 24B TypeLayout）
10002b42c: stp  x8, x9, [sp]             ; sp+0x00 = UUID 类型布局 ; sp+0x08 = 0x10097aa58
10002b434: x8 = 0x10097aa70              ; 24B TypeLayout（String）
10002b438: str  x8, [sp, #0x10]          ; sp+0x10 = 0x10097aa70
10002b43c: mov  w0, #0x13f
10002b440: bl   0x1009727c4              ; _$s10Foundation4DateVMa（GOT 0x100b196b8）
10002b44c: ldur x8, [x0, #-0x8]
10002b450: add  x8, x8, #0x40
10002b454: str  x8, [sp, #0x18]          ; sp+0x18 = Date md[-8]+0x40  ← 运行期取值
10002b458: mov  x3, sp                   ; fieldTypes = sp
10002b45c: add  x4, x19, #0x10           ; offsets 目的 = md+0x10
10002b464: mov  w1, #0x100               ; IsVWTMutable
10002b468: mov  w2, #0x4
10002b46c: bl   0x100976fb8              ; _swift_initStructMetadata
```

逐槽（`r395c_url.py slots 0x1009d7830` + 24B 直读）：

| i | 字段 | 槽 / 24B 记录 | size | align | 判据 |
|---|---|---|---|---|---|
| 0 | `id: UUID` | `vwt40(md _$s10Foundation4UUIDVMa)`（`bl 0x100972824`→`ldur x8,[x0,#-8]`→`add x8,#0x40`） | 16（外部 ABI） | 8 | 运行期 VWT |
| 1 | `location: EbookLocation` | **24B@`0x10097aa58`** `{size 65, stride 72, flags 0x2030007, xi 0x7ffffffe}` | **65** | 8 | 与补证45「`EbookLocation` size 65 / stride 72 / align 8」一致 ✔ |
| 2 | `label: String` | **24B@`0x10097aa70`** `{size 16, stride 16, flags 0x10007, xi 0x7fffffff}` | 16 | 8 | String 标准记录 |
| 3 | `createdAt: Date` | `vwt40(md _$s10Foundation4DateVMa)`（`bl 0x1009727c4`） | 8（外部 ABI，未证实） | 8 | 运行期 VWT |

**布局结果**（`r400a_layout.py`，align 8）：

```
EbookBookmark  = 16/8, 65/8, 16/8, 8/8
  FOV  = [0x00, 0x10, 0x58, 0x68]
  size = 0x70 (112)   stride = 0x70 (112)   align = 8
# 前缀（0..2 项）完全不受外部 ABI 影响：0x00 (UUID=16 假设下) / 0x10 / 0x58 由 0x10+65=0x51→roundUp 8 = 0x58 定
# FOV[3]=0x68 = 0x58+16 静态定；**size/stride 依赖 sizeof(Date)=8** ⇒ 若 Date=16 则 size 0x78/stride 0x78（未证实档）
```

**闭合度**：FOV[0..3] 的**数值**只在 `sizeof(UUID)=16` + `align(UUID)=8`（外部 ABI，补证45 §2.2.3 未证实）假设下成立；**结构关系（十六进制差 `0x10→0x58` 步 0x48 = 65 round up、`0x58→0x68` =16）是本镜像 24B 记录静态给的**。`size = 0x68 + sizeof(Date)`，Date 宽度**不可静态证**（补证45 §2.2.2）。

#### 2.2.3 `ArchivedReadingBook`（desc `0x1009d9258`，completer `0x1001db1c4`，11 字段）

FieldRecord（11 条，名字补全；前 6 位 flags=0x0，全部不是 `IsVar`）：

```
[ 0] id            UUID        <SR2 _$s10Foundation4UUIDVMn>
[ 1] title         String      SS
[ 2] author        String      SS
[ 3] format        String      SS
[ 4] accentHex     UInt32      <SR2 _$ss6UInt32VMn>
[ 5] isFinished    Bool        Sb
[ 6] finishedAt    Date?       <SR2 _$s10Foundation4DateVMn>Sg
[ 7] rating        Int         Si
[ 8] openCount     Int?        SiSg
[ 9] legacySeconds Int         Si
[10] sessions      [ReadingSessionRecord]   Say<SR2 0x1009d8e7c ReadingSessionRecord>G
```

completer 机器码（原文，`0x1001db1c4..0x1001db28c`，只摘槽构造）：

```
1001db1d8: mov w0, #0x13f
1001db1dc: bl  0x100972824            ; _$s10Foundation4UUIDVMa
1001db1e8: ldur x8, [x0, #-0x8] ; 1001db1ec: x9 = 0x100980aa8
1001db1f4: add  x8, x8, #0x40         ; UUID VWT+0x40
1001db1f8: stp  x8, x9, [sp, #0x8]     ; sp+0x08=%0 ; sp+0x10=%1(0x100980aa8)
1001db1fc: ldr  x8, [0x100b1c530]     ; _$sBi32_WV → +0x40
1001db204: stp  x9, x9, [sp, #0x18]   ; sp+0x18=%2 ; sp+0x20=%3（同一 String 记录）
1001db210: x9 = 0x100980ac0           ; Bool 24B
1001db214: stp  x8, x9, [sp, #0x28]   ; sp+0x28=%4(Bi32) ; sp+0x30=%5(Bool)
1001db218: mov w0, #0x13f
1001db21c: bl  0x1001bbd70            ; **Optional<Date> 元数据访问器**（见 §2.5/§三-1）
1001db228: ldur x8, [x0, #-0x8] ; 1001db22c: x9 = [0x100b1c538]=_$sBi64_WV
1001db234: add  x8, x8, #0x40 ; 1001db238: add x9, x9, #0x40
1001db23c: stp  x8, x9, [sp, #0x38]   ; sp+0x38=%6(Optional<Date> VWT+0x40) ; sp+0x40=%7(Int)
1001db244: x8 = 0x100980b30           ; Optional<Int> 24B
1001db248: stp  x8, x9, [sp, #0x48]   ; sp+0x48=%8(0x100980b30) ; sp+0x50=%9(Int)
1001db250: ldr  x8, [0x100b1c528]     ; _$sBbWV（BridgeObject）
1001db254: add  x8, x8, #0x40
1001db258: str  x8, [sp, #0x58]       ; sp+0x58=%10（[ReadingSessionRecord]）
1001db25c: add  x3, sp, #0x8          ; fieldTypes 基址 = sp+0x08（注意留了 8B 空洞给 caller）
1001db260: add  x4, x19, #0x10        ; offsets → md+0x10
1001db268: mov  w1, #0x100
1001db26c: mov  w2, #0xb              ; 11 字段
1001db270: bl   0x100976fb8           ; _swift_initStructMetadata
```

逐槽（每个槽对应的 24B 记录地址与数值；`0x100980aa8/0x100980ac0/0x100980b30` 三条与 `Book`（§2.5）复用同一常量）：

| i | 字段 | 槽 / 24B / VWT | size | align | 24B 数值 |
|---|---|---|---|---|---|
| 0 | `id: UUID` | `vwt40(md UUID)` | 16* | 8 | 运行期 |
| 1 | `title: String` | **0x100980aa8** | 16 | 8 | `size16 stride16 flags 0x10007 xi 0x7fffffff` |
| 2 | `author: String` | 0x100980aa8 | 16 | 8 | 同上 |
| 3 | `format: String` | 0x100980aa8 | 16 | 8 | 同上 |
| 4 | `accentHex: UInt32` | `vwt40(GOT 0x100b1c530 = _$sBi32_WV)` | 4 | 4 | 运行期 VWT |
| 5 | `isFinished: Bool` | **0x100980ac0** | 1 | 1 | `size1 stride1 flags 0x200000 xi 0xfe` |
| 6 | `finishedAt: Date?` | `vwt40(md Optional<Date>)`（`bl 0x1001bbd70`） | 运行期（9 主选） | 8（强推断） | 运行期 |
| 7 | `rating: Int` | `vwt40(GOT 0x100b1c538 = _$sBi64_WV)` | 8 | 8 | 运行期 VWT |
| 8 | `openCount: Int?` | **0x100980b30** | **9** | 8 | `size9 stride16 flags 0x200007 xi 0x0`（= 任务书「Optional<整型类>=9/16」） |
| 9 | `legacySeconds: Int` | `vwt40(0x100b1c538)` | 8 | 8 | 运行期 VWT |
| 10 | `sessions: [ReadingSessionRecord]` | `vwt40(GOT 0x100b1c528 = _$sBbWV)` | 8 | 8 | 运行期 VWT |

**布局结果**（两档；判据同补证21 §二.1.1）：

```
主选（Optional<Date> = 9/8，Date=8 单字）:
  FOV  = [0x00, 0x10, 0x20, 0x30, 0x40, 0x44, 0x48, 0x58, 0x60, 0x70, 0x78]
  size = 0x80 (128)   stride = 0x80 (128)   align = 8
次选（Optional<Date> = 8/8）:
  FOV  = [0x00, 0x10, 0x20, 0x30, 0x40, 0x44, 0x48, 0x50, 0x58, 0x68, 0x70]
  size = 0x78 (120)   stride = 0x78
```

- **前缀（0..5 项）完全静态**：`0x00`（UUID 16 假设）、`0x10`、`0x20`、`0x30`（3×String 16）、`0x40`（UInt32 4）、`0x44`（Bool 1）——每一步差都由 24B 记录的 size 直接给出。
- **`0x48`（FOV[6]）本身只依赖 align(Optional<Date>)=8**（`0x44+1=0x45` roundUp 8 = `0x48`）；**其后 4 项全部是运行期值**（差 = sizeof(Optional<Date>)=9 ⇒ `0x48+9=0x51`→`0x58`）。
- 与补证21 §二.1.1 主选表**逐项一致**（本轮补的是 11 个**字段名**与 24B 槽地址清单、以及 completer 的 `w2=0xb` 与 `x4=md+0x10` 原文）。

*（\* UUID 16 是外部 ABI 未证实档，见 §四；本表凡写「16*」处均同此）*

---

### 2.3 条目 3：stub 符号名核对（补证44 §四-3 点名的 `0x1004c6474` 等站点）

判据：`r368_stubmap.json[addr] = [符号名, GOT 槽]`，再用 `r358_binds.json[GOT]` 复核（两处一致才算闭合）。

| stub 地址 | `r368_stubmap.json` | GOT 槽 | `r358_binds.json` | 结论 |
|---|---|---|---|---|
| `0x100976e50` | `_swift_getEnumCaseMultiPayload` | `0x100b1da98` | `_swift_getEnumCaseMultiPayload` | **闭合**（正是补证44「AnyURL 多载荷派发」猜测；非猜测） |
| `0x100977048` | **`_swift_retain`** | `0x100b1dbf0` | `_swift_retain` | **闭合，并更正**补证44/45 括注「swift_release」⇒ 这是 **retain**（同函数另一站点 `0x100977030` = `_swift_release`，二者别混） |
| `0x100976d18` | `_swift_bridgeObjectRetain` | `0x100b1da00` | `_swift_bridgeObjectRetain` | **闭合**（补证44 §2.2 用来判 `Optional<String>` 的 16 B 依据成立：它是 **retain** 侧；同族 release=`0x100976d00 _swift_bridgeObjectRelease`） |
| `0x10097709c` | `_swift_storeEnumTagMultiPayload` | `0x100b1dc28` | `_swift_storeEnumTagMultiPayload` | 闭合（同函数 `0x1004c64ec`，与 `0x100976e50` 成对 ⇒ 多载荷 enum 拷贝形状成立） |
| `0x100976fb8` | `_swift_initStructMetadata` | `0x100b1db88` | 同 | 闭合（补证44 §2.2 锚点 12 用；§2.2.2/2.2.3 同） |
| `0x1009724e8` | `_$s10Foundation3URLVMa` | `0x100b19450` | 同 | 闭合（补证44 §2.2 锚点 5 用） |
| `0x100972824` | `_$s10Foundation4UUIDVMa` | `0x100b19730` | 同 | 闭合（本轮 §2.2 槽 0） |
| `0x1009727c4` | `_$s10Foundation4DateVMa` | `0x100b196b8` | 同 | 闭合（本轮 §2.2 槽 3） |
| `0x10097556c` | `_$sSqMa` | `0x100b1ce38` | 同 | 闭合（**Optional 的泛型 metadata accessor**；`0x1001bbd70` 内部调它，见 §2.5） |
| `0x100976e38` | `_swift_getAssociatedTypeWitness` | `0x100b1da88` | 同 | 闭合（§2.1.4 CompletionFn；`x3=[0x100b1d158]=_$ss12IdentifiableTL`） |
| `0x100976e80` | `_swift_getGenericMetadata` | `0x100b1dab8` | 同 | 闭合（**`ReaderCatalogList` accessor 的尾调目标**，§2.1.2） |
| `0x100976eec` | `_swift_getSingletonMetadata` | `0x100b1db00` | 同 | 闭合（`0x1005b3e04` = AnyURL accessor 直用：`add x1,x1,#0xce4; bl 0x100976eec`） |
| `0x100976cb8` | `_swift_allocateGenericValueMetadata` | `0x100b1d9c0` | 同 | 闭合（pattern 的 `InstantiationFn 0x100400cb0: mov w3,#0x38; b 0x100976cb8`，§2.1.4） |
| `0x100976d00` | `_swift_bridgeObjectRelease` | `0x100b1d9f0` | 同 | 闭合 |
| `0x100977030` | `_swift_release` | `0x100b1dbe0` | 同 | 闭合 |

（**无「stubmap 缺失」条目**：上面 15 枚全部在 `r368_stubmap.json` 有名字，且 `r358_binds.json` 的 GOT 槽 bind 完全一致 ⇒ 无需走「GOT 槽 bind 反推」的兜底。）

`0x1004c6474` 现场复核（`full.asm`，`r387c_fov.get_asm`）：

```
1004c646c: mov  x0, x20
1004c6470: mov  x1, x22
1004c6474: bl   0x100976e50            ; _swift_getEnumCaseMultiPayload ✔
1004c6478: cmp  w0, #0x1 ; b.ne 0x1004c64bc
1004c6484: bl   0x1009724e8            ; _$s10Foundation3URLVMa ✔
1004c6490: add  x8, x8, #0x10          ; URL VWT+0x10 = initializeWithCopy
1004c64b4: bl   0x100977048            ; _swift_retain  ← 补证44 括注的「swift_release」应改 retain
1004c64ec: bl   0x10097709c            ; _swift_storeEnumTagMultiPayload ✔（与 0x100976e50 成对）
1004c64f0: ldpsw x8, x9, [x21, #0x14]  ; AnyURL md+0x14/0x18 = FOV[1]/FOV[2]（FOV 基 md+0x10）
1004c6524: ldpsw x8, x9, [x21, #0x1c]  ; FOV[3]/FOV[4]
1004c6454: ldr  w8, [x8, #0x50] ; tbnz w8,#0x11   ; VWT+0x50 flags bit17 = IsNonInline(0x20000)
```

⇒ 补证44 §2.2 的「AnyURL 多载荷派发 / URL 载荷拷贝」定性**升级为闭合**（stub 名字实证）。

---

### 2.4 条目 4：`AnyHashable` 的 stdlib 侧尺寸（40 B）独立复核 —— 未证实（材料缺）

本轮按点名要求，只在本地源码副本里找 `AnyHashable` 的 `_storage`/buffer 定义：

```
$ rg -n 'struct AnyHashable|AnyHashable \{|_storage' /tmp/rt_dl /tmp/swift_src /tmp/r380 /tmp/irgen_dl
（无命中；唯一命中是 /tmp/rt_dl/t.json —— 它是 stdlib/public/runtime 的 GitHub 目录 JSON 清单，
  只有文件名，无源码正文：{"name": "AnyHashableSupport.cpp", "path": "stdlib/public/runtime/..."}）
```

- 本地副本现状：`/tmp/rt_dl` = 运行时 C++ 侧（`Metadata.cpp` / `ABIMetadata.h` / `Records.h` / `swift_Metadata.cpp` 等）；`/tmp/swift_src` = 6 个头/1 个 swift（`Exclusivity.swift`）；`/tmp/irgen_dl` = IRGen；`/tmp/r380` = ABI 头（`swift_Metadata.h`、`GenMeta/GenClass/Decl/Type`）。**四者都不含 `stdlib/public/core/AnyHashable.swift`** ⇒ 无 `file:line` 可给。
- 二进制侧确认（本条点名要求的第二半，**闭合**）：GOT 槽 `0x100b1d078` → `r358_binds.json` = `['_$ss11AnyHashableVMn', 0]`（`_$ss11AnyHashableVMn` = `Swift.AnyHashable` 的 metadata 符号 bind；同族 `0x100b1d060 _rawHashValue` / `0x100b1d068 2eeoi` / `0x100b1d070 hash4int` / `0x100b1d080 _$ss11AnyHashableVN`（nominal type descriptor 符号）全部在 binds 里）。
- 本镜像能给的**间接**证据仍只有补证44 §四-2 的夹逼：`ContentAttribute`（desc `0x1009dddd0`）静态 md/VWT size 56、静态 FOV `[0x00,0x10]`、`key: String`@0x00 =16 B ⇒ 余 40 B = `value: AnyHashable`。
- **需要什么才能闭合**：① `swift/stdlib/public/core/AnyHashable.swift`（看 `struct AnyHashable` 的 `_storage` 字段类型与 `_Storage` 布局）；或 ② libswiftCore.dylib 的 `_$ss11AnyHashableVMn` 静态 metadata（读 VWT `+0x40/+0x48` size/stride）；或 ③ 手边设备的 `lldb image lookup -n '$s11AnyHashableVMn'` + `memory read`。本地三条都缺 ⇒ **未证实**（不改补证44「40 B」结论，因它是夹逼得来的，本轮不推翻也不加固）。

---

### 2.5 条目 5（一行判定）：`SwiftUI.Color` 的 completer 路径

**判定一行：不存在「Color 走 `md[-8]+0x40`」这一事实 —— 那条 `bl 0x1001bbd70` 是 `Optional<Date>` 的元数据访问器（补证20 §二.4.1 / 补证21 §二.1.0 早已解名，补证45 §2.1.2 又退回了旧误标）；Color 在 completer 里走的是 singleton-aggregate 剥层 → `&_$sBoWV+0x40`（8 B/align 8），与 3 个 mi=0 静态样本的 8 B 完全一致 ⇒ 无需 SwiftUI swiftinterface，静态可证。**

依据（三条）：

1. **`0x1001bbd70` 的真实身份**（指令原文）：

```
1001bbd70: stp x20,x19,[sp,#-0x20]!
1001bbd78: add x29, sp, #0x10
1001bbd7c: mov x19, x0                           ; x19 = request（调用方传 0x13f）
1001bbd80: adrp x8, 0x100b70000
1001bbd84: ldr x0, [x8, #0x950]                  ; 缓存槽 0x100b70950（__DATA，初始 0）
1001bbd88: cbz x0, 0x1001bbd94                   ; 命中就直接返回
1001bbd94: mov w0, #0xff
1001bbd98: bl  0x1009727c4                       ; _$s10Foundation4DateVMa  → x0 = Date md
1001bbd9c: mov x1, x0                            ; x1 = Date md
1001bbda0: mov x0, x19                           ; x0 = request
1001bbda4: bl  0x10097556c                       ; _$sSqMa（Optional 的泛型 metadata accessor）
1001bbda8: cbnz x1, 0x1001bbdb8
1001bbdac: adrp x8, 0x100b70000
1001bbdb0: add x8, x8, #0x950
1001bbdb4: stlr x0, [x8]                         ; 发布 Optional<Date> md 到缓存
1001bbdb8: ldp x29,x30,[sp,#0x10] ; ldp x20,x19,[sp],#0x20
```

⇒ `0x1001bbd70(request) = Optional<Date>.md`。而 `r387c_fov.py:54` 的 `KNOWN_EXT_MA = {0x1001bbd70: '_$s7SwiftUI5ColorVMa'}` 是 **386 轮留下的误标**（补证21 已指出，本轮复核同结论）。

2. **Book 的 `accent: Color`（field18）真正用的槽**（completer `0x1001bf3c4`，`r400a_struct.py slots 0x1009d8f2c`）：

```
1001bf470: adrp x11,0x100b1c000
1001bf474: ldr  x11,[x11,#0x548]     ; = _$sBoWV（Builtin.NativeObject 的 VWT）
1001bf47c: stp  x20, x11, [sp,#0x88] ; slot18（accent）← [0x100b1c548]+0x40
```
   `r358_binds.json['0x100b1c548'] = ['_$sBoWV', 0]` ⇒ **slot18 = `&_$sBoWV + 0x40` = 8/8**（不是 md[-8]+0x40）。
   同 completer 的 slot12（`finishedAt: Date?`）与 slot26（`deletedAt: Date?`）用 `bl 0x1001bbd70` ⇒ 与字段类型 `Sg` 完全对上（这才是旧报告误认 Color 的两处）。

3. **为何 Color → `&BoWV`（irgen 源码 file:line）**：
   - `/tmp/irgen_dl/MetadataRequest.cpp:3721-3723`：`if (SILType singletonFieldTy = getSingletonAggregateFieldType(IGF.IGM, silTy, ResilienceExpansion::Maximal)) return visit(singletonFieldTy.getASTType(), request);`
   - `/tmp/irgen_dl/GenType.cpp:2839-2876`：`getSingletonAggregateFieldType` ——「单个存储属性的 struct（非 resilient、非 Clang、无 Alignment/RawLayout attr）」⇒ 返回其唯一字段类型。SwiftUI.Color 是 `@frozen struct`（单存储属性 = 一个引用/`_value` 类引用）⇒ 剥层后 = `Builtin.NativeObject` ⇒ `emitFromValueWitnessTable` 给 `&_$sBoWV+0x40`。
   - 参照物：`visitSILFunctionType`（`MetadataRequest.cpp:3759-3764`）「Representation::Thick ⇒ all function types look like `() -> ()`」⇒ 这就是 §2.1.4 slot4（泛型闭包）取 `_$syycWV+0x40` 的同一套分支。

⇒ **条目 5 的「矛盾」消失**：3 个 mi=0 静态样本（`AdaptivePageWidth` / `ReaderScrollRestoreHint` / `ReaderBlockText`，补证45 §2.2.1）给 Color=8/align8；completer 侧同样给 8/8（`&BoWV+0x40`）。两边一致，**无需「跨模块 @frozen 类型 TypeLayout 引用分支」的额外解释**。

**顺手复核（Book 27 字段 layout，用 Date=8 / Optional<Date>=9 / Color=8）**：

```
Book(0x1009d8f2c) size = 0x141(321)  stride = 0x148(328)  align = 8
FOV = [0x00,0x10,0x20,0x30,0x40,0x48,0x50,0x58,0x60,0x68,0x70,0x78,
       0x80,0x90,0xa0,0xb0,0xb8,0xc8,0xd0,0xd8,0xe0,0xf0,0x100,0x108,0x118,0x128,0x138]
```

`stride 0x148` **与补证45 记录（r366：`ReaderBottomBar` 递归解 Book 的 stdout「stride(Book) 候选 0x148（主）」）吻合** ⇒ 反向印证「Date=8 / Optional<Date>=9 / Color=8」这一档自洽。

---

## 三、更正

1. **补证45 §2.1.2 / §2.2.1 末注（`0x1001bf448: bl 0x1001bbd70 ＝ SwiftUI.Color Ma`）错，撤回**：`0x1001bbd70` 是 `Optional<Date>` 的元数据访问器（内部 `bl _$s10Foundation4DateVMa` → `bl _$sSqMa`，缓存槽 `0x100b70950`），补证20 §二.4.1、补证21 §二.1.0 已定名，本轮复审为**同一结论**。连带：补证45 §四-1 提的「为何 Color 走 `md[-8]+0x40`」是**伪问题**，撤回该未证实项（见 §2.5）。
2. **`r387c_fov.py:54` 的 `KNOWN_EXT_MA = {0x1001bbd70: '_$s7SwiftUI5ColorVMa'}` 仍是错的**（补证21 已用 `r394b_fov.py` 打过补丁，但原文件未改）——凡直接 import `r387c_fov` 而未打 `MONKEY` 补丁的脚本（含本轮 `r400a_struct.py` 走的 `F.emulate/resolve_slot` 路径）凡输出里出现「`slot … -> SwiftUI.Color`」的行，**都应按 `Optional<Date>` 读**。本轮 r400a 输出已在正文手工纠正（Book slot12/slot26、ArchivedReadingBook slot6）。
3. **补证44 §四-3 的括注更正**：`0x100977048` = **`_swift_retain`**（不是 `swift_release`）；`0x100976d18` = `_swift_bridgeObjectRetain`；`0x100976e50` = `_swift_getEnumCaseMultiPayload`（原猜测命中）。⇒ 补证44 §2.2/§2.3 的字段序结论不变，且「AnyURL 多载荷派发」由猜测升为闭合。
4. **补证45 §四-2 的定性更正（`ReaderCatalogList` 未找到静态 md）**：不是「metadata 落在 fixup 表未覆盖的段 / 模板化去重」这类数据缺口，而是**该类型根本没有静态 metadata**——泛型类型（flags `0xd1`，`+0x80` 位）的 md 由 `GenericValueMetadataPattern 0x10098d4a0` + `swift_getGenericMetadata` 运行期按泛型实例化现场生成；静态只有 pattern 与一个 `Incomplete` 占位 VWT（`0x100b30258`）。
5. **更正「`md+0x10+4i` 是 FOV 唯一公式」的适用范围**（与本轮条目 1 相关）：`ReaderCatalogList` 的 `FOVOff(+0x18)=6` ⇒ FOV 基 = **md+0x30**（row `0x100400d50: add x4,x19,#0x30` 实证）；索引式 = `md + 8×FOVOff + 4×i`。旧式只对 `FOVOff=2` 的非泛型 struct 成立（与 359/399 规则一致，此轮补第二个实测样本）。
6. **补证21 §二.1.1 的「主选 0x80 / 次选 0x78」结论复核不改**：本轮独立用 `r400a_struct.py slots` + `r400a_layout.py` 复算，逐项吻合（主选 `0x80/0x80`，FOV `[0x00,0x10,0x20,0x30,0x40,0x44,0x48,0x58,0x60,0x70,0x78]`）。

---

## 四、未证实 / 待验证

1. **`Item` / `Content` 的实际泛型实参**（`ReaderCatalogList`）：本轮只解到泛型签名（`Item: Identifiable`、`Content: View`）与 6 槽类型（`[Item]`、`Optional<Item.ID>`、`ReaderSettings`、`CGFloat`、`(Item)->Content`、`State<CGFloat>`），**没有**跟踪 14 个 `bl 0x100401edc` 站点前的 4 word key-args 数组（`x22/x9/x10/x8`）来钉死 `Item.ID` 宽度 ⇒ FOV[2..5] 只能给分档（`0x108/0x110/0x100`）。判据缺口：需要逐站点数据流（`x22` 来源很可能是上层视图里 `items` 的 `Array<Item>` 元数据）。**建议下一轮做**。
2. **`Foundation.UUID`=16、`Foundation.Date`=8、`Optional<Date>`=9 的外部 ABI 假设**（沿用补证45 §2.2.2/2.2.3 未证实档）：本轮 `EbookBookmark` size 0x70、`ArchivedReadingBook` 主选 0x80、`Book` stride 0x148 都**依赖**这一档（但 `Book` stride 0x148 与 r366 的独立读数吻合，是正向旁证，仍非直读）。需 libswiftCore/Foundation 的 VWT 或 swiftinterface 才能闭合。
3. **`AnyHashable` = 40 B 的 stdlib 侧直读**（§2.4）：四条本地路径都缺 `AnyHashable.swift` / libswiftCore ⇒ 未证实。需 `stdlib/public/core/AnyHashable.swift`（`_storage`/`_Storage` 定义）或 libswiftCore `_$ss11AnyHashableVMn` 的 VWT。
4. **`ReaderCatalogList` 的 `row` 类型 mangled `q_xc` 的完整 demangle**：按 `r393a_mangling.rst:638`（`'q'`=Swift.Optional 作 KNOWN-TYPE-KIND）与 `:848-875`（FUNC-ATTRIBUTES + `c` 收尾）＋已知 `ySSKc=(String) throws -> ()` 形态，判为 `(x) -> q_` = `(Item) -> Content`（**强推断**）；`q_` 的 `GENERIC-PARAM-INDEX` 编码（`_` 对应 index 1）未在本机 demangler 上验证。宽度 16 B 有 VWT（`_$syycWV`）硬证据，不受影响。
5. **`0xd1` 的 `0x80` 位命名**：本轮以「3 个带 `0x80` 位的 desc ↔ 3 个 accessor 尾调 `swift_getGenericMetadata`」的 3/3 对应 + 其余 1107 条 0 例给出判据（R400-1），但未在 `swift_Metadata.h` 里逐位对上名字（本地副本的 `ContextDescriptorFlags` 定义未含该位名）。若要权威 bit 名需 `include/swift/ABI/ContextDescriptor.h` 原文。

---

## 五、本轮新脚本清单（前缀 `r400a_`，全部在 `/tmp/txtr/`）

| 脚本 | 作用 | 本轮产出 |
|---|---|---|
| `/tmp/txtr/r400a_struct.py` | 四模式：`rec <desc…>`（desc 头 + FieldDescriptor + 12B FieldRecord 逐条解 flags/type_rel/name_rel，名按裸 C 串/ bind-rebase 双路）；`md <desc…>`（静态 md/VWT/FOV，mi=0 直读、mi=1 打占位 VWT）；`slots <desc…>`（mi=1 completer 压栈槽 + 每槽 24B 记录数值）；`refs <desc…>`（8B 指针 / fixup 槽 / 4B rel32） | §2.1.1 6 字段 FieldRecord；§2.2 两个 completer 槽表；§2.2.1 懒占位 md 原文 |
| `/tmp/txtr/r400a_anchor.py` | `<accessor_hex> [fovoff] [pre] [post]`：流式扫 full.asm 取 `bl accessor` 站点 + 前 `pre` / 后 `post` 条指令，自动标注 `ldrsw/ldr/ldp [x0,#imm]` 是否落进 FOV 槽（`(imm-8*fovoff)%4==0` → `FOV[i]`） | §2.1.2：14 站点、4 个不同 FOV 下标（1/2/4/5） |
| `/tmp/txtr/r400a_layout.py` | `performBasicLayout` 复算：`<name>=sz/al,sz/al,…` 打印 FOV / size / stride | §2.1.4 三档；§2.2.2 `0x70`；§2.2.3 两档；§2.5 Book `stride 0x148` |

**复用未改**：`r387c_fov.py`（`u32/s32/q/u16/cstr/dname/static_vwt/completer_of/fields_of/emulate/resolve_slot/get_asm/slot_target/inv_rebase`，注意 §三-2 的 `KNOWN_EXT_MA` 误标）、`r395c_types.py`（`fields_of` / `decode_stream` / `slot_target`）、`r395c_url.py`（`tl` 24B 直读，`slots` 语义在 `r400a_struct.py` 内联重写以便带字段名）、`r171_fixups.pkl`、`r358_binds.json`、`r368_stubmap.json`、`r176_fstarts.json`、`/tmp/txtr/full.asm`。

**源码引用（本轮新）**：`/tmp/txtr/r267_GenericContext.h:36-118`（`TargetGenericContextDescriptorHeader` = NumParams/NumRequirements/NumKeyArguments/Flags 各 u16）；`/tmp/r380/swift_Metadata.h:3740-3755`（`TargetTypeGenericContextDescriptorHeader` = InstantiationCache / DefaultInstantiationPattern / Base）；`/tmp/r380/swift_MetadataValues.h:2318-2390`（`GenericRequirementFlags`：`0x80`=hasKeyArgument、低 5 位 kind）；`/tmp/irgen_dl/GenMeta.cpp:1573-1590`（desc 尾随对象发射次序）、`:446/594`（param 1B 后 pad 4）；`/tmp/irgen_dl/MetadataRequest.cpp:3721-3723 / 3759-3764`；`/tmp/irgen_dl/GenType.cpp:2839-2876`；`/tmp/txtr/r393a_mangling.rst:638 / 848-875`。

**纪律**：未改 `进度.md`，未触碰 `/tmp/vr-tools`，未联网下载 App；点名 5 条全部有结论（1 闭合到「泛型运行期现算 + 分档 size」、2 两条 layout 闭合、3 闭合、4 未证实（材料缺，含所需清单）、5 一行判定推翻前提）。
