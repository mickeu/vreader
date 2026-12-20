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
| 0 | `GOT 0x100b1c528`=`_$sBbWV` `+0x40` | VWT@0x100b1c528 | **8** | 8 | 0x20007 类 | `items: [Item]`（`SayxG`，数组=8 B BridgeObject）✔ |
| 1 | `md[-8]+0x40`（`Optional<Item.ID>`，`_$sSqMa`） | 运行期 | **运行期（9 或 17）** | 8 | — | `currentID: Item.ID?` ✔ |
| 2 | 24B@`0x10098d488` | 0x10098d488 | **194(0xc2)** | 8 | flags 0x2030007 (stride 200) | `settings: ReaderSettings` ✔（任务书 21 字段 194 B 完全吻合） |
| 3 | `GOT 0x100b1c538`=`_$sBi64_WV` `+0x40` | VWT@0x100b1c538 | **8** | 8 | — | `maximumListHeight: CGFloat` ✔ |
| 4 | `GOT 0x100b1d968`=`_$syycWV` `+0x40` | VWT@0x100b1d968 | **16** | 8 | `yyc` = `() -> ()` | `row: (Item) -> Content`（厚闭包；判据 `MetadataRequest.cpp:3759-3764`：Representation::Thick ⇒ 「all function types look like () -> ()」）✔ |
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
