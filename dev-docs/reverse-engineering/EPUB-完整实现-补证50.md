# EPUB 完整实现 · 补证50（第 423 轮 a 支）

目标：静页阅读（txt-reader 1.2.10，arm64）纯静态反汇编取证 —— **只做点名的 4 条**：
1. 14 个 `bl 0x100401edc` 宿主逐个读体：是否全转发、key args（x0/x1 等）怎么用、有无实际逻辑；
2. `0x10040fc44` 内 3 处 `swift_getOpaqueTypeMetadata2` + 3 处 `swift_getOpaqueTypeConformance2` 逐站点解 descriptor 与 index；
3. `0x10040fc44` 与 `0x10041017c` 两条记录的同族关系（是否同一泛型类型的两个实例）；
4. `0x1009dbdbc` 那个 opaque type descriptor 的 Parent 字段（它属于哪个函数/类型）。

素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；`/tmp/txtr/full.asm`、`r176_fstarts.json`、`r358_binds.json`、`r368_stubmap.json`、`adrp_index.txt`、`cstring_addr.txt`；源码副本 `/tmp/irgen_dl/GenMeta.cpp`、`/tmp/irgen_dl/GenReflection.cpp`、`/tmp/rt_dl/Metadata.cpp`、`/tmp/rt_dl/MetadataLookup.cpp`、`/tmp/r380/swift_Metadata.h`、`/tmp/r380/swift_MetadataValues.h`、`/tmp/r380/vwtlist.txt`、`/tmp/txtr/r393a_mangling.rst`。本轮新脚本前缀 **`r423a_`**，全部在 `/tmp/txtr/`。

---

## 一、结论速览

| # | 点名条目 | 结论 | 关键依据 |
|---|---|---|---|
| 1 | 14 个 `bl 0x100401edc` 宿主 | **14/14 都不是「全转发」**：全部消费 Ma 返回的 metadata。其中 **4 个是薄转发 thunk**（0x10040a3d0 / 0x10040a4f8 / 0x10040a6f4 / 0x10040a9b8：闭包上下文解包 + 重建 self/key args 后尾调），其余 **10 个含实际逻辑或值见证 glue**（SwiftUI 视图构造、`State` 写回、`Optional` 销毁、`InitializeWithCopy` 拷贝、字符串占位视图…）。⇒ 补证48「14 个站点全转发」**作废** | §二 2.1；每站点后 5 条指令的 Ma 结果用法（`ldrsw [meta,#0x34/0x38/0x40/0x44]` 或 `ldur [meta,#-8]`→VWT）；`0x100401edc` = `ReaderCatalogList` 泛型 `Ma`（`adrp x2,0x1009db000; add x2,#0x9e4; b _swift_getGenericMetadata`） |
| 2 | `0x10040fc44` 内 3+3 站点 | 三对：**① `onChange` 的 `some View`**（descriptor = GOT `0x100b1bea8` = `_$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lFQOMQ`，metadata2 `x3=0` / conformance2 `w2=1`，**4 个 key args**）；**② 同一个 `onChange` descriptor 的第二次实例化**（同 descriptor，另一组 4 个 key args，结果作 `ScrollViewReader` 的 content）；**③ `accessibilityElement(children:)` 的 `some View`**（GOT `0x100b1bc68` = `_$s7SwiftUI4ViewPAAE20accessibilityElement8childrenQrAA26AccessibilityChildBehaviorV_tFQOMQ`，`x3=0` / `w2=1`，**2 个 key args**） | §二 2.2：每站点前 12 条指令原文（adrp/ldr 取 GOT + `mov w0,#0xff` + `mov x2,x23/x22` + `mov x3,#0`/`mov w2,#1`） |
| 3 | `0x10040fc44` vs `0x10041017c` | **同类不同主**：两者都是 `\xff\x09` 记录（`AccessorFunctionReference`）指向的 `get_witness_table` thunk，且都恰好是某 opaque descriptor 的 `undArg1`（witness-table ref）；但它们**属于三个不同声明**（`ReaderCatalogList` / `ReaderBookmarkList` / 模块级泛型函数），**不是同一泛型类型的两个实例**。体量也不对称：0x10040fc44 = 0x538 B / 334 条（16× `swift_getWitnessTable`、3+3 opaque 站点）；0x10041017c = **0x34 B / 13 条**（单次缓存式 `swift_getWitnessTable`，**完全不读入参寄存器**） | §二 2.3：三对 (descriptor, undArg1 字段, `\x09` 记录, thunk) 地址链 + 全镜像 4 字节相对引用反查（各 1 个 slot） |
| 4 | `0x1009dbdbc` 的 Parent | **0x1009dbdbc 不是 descriptor 起点**（flags = `0x0009cca8`，kind 低 5 位 = 8 ≠ 4）。它是**邻家 descriptor `0x1009dbda4`** 的 requirement 名字段（rel32 → `0x100a78a64` = mangled `"x"`）。点名要的「那个 opaque descriptor」实为 **`0x1009dbdcc`**（补证49 里的 `0x1009dbdcc`），其 **Parent = `0x1009db970` → `ReaderBookmarkList`**（类型描述符）；`flags=0x000200c4`、nParams=2 / nReq=2 / nKeyArgs=4 / ksf=2，`undArg1` 字段在 `0x1009dbdfc` → `0x100a7f708` → `\x09`→ **`0x10040f934`** | §二 2.4：字节 `c4 00 02 00 a0 fb ff ff 02 00 02 00 04 00 00 00` + `rel32` 算术 + `desc_name(0x1009db970)=\"ReaderBookmarkList\"` |

> 一句话：**14 个 `bl 0x100401edc` 站点一个都不是「转发」，全部是 `ReaderCatalogList<Item,Content>` 的泛型字段偏移 / 值见证 glue 与 body 逻辑；`0x10040fc44` 的 6 个 opaque 站点全部解出（descriptor 是 SwiftUI 的 `onChange` ×2 + `accessibilityElement`，index 0/1 分工与 IRGen 的两段布局自洽）；`0x10041017c` 是同一编码族的另一个 witness-table thunk，但主是模块级 `some View`，与 `0x10040fc44` 非同一泛型类型；`0x1009dbdcc`（补证49 记作 dbdbc）的 parent 是 `ReaderBookmarkList`。**

---

## 二、证据链

### 2.1 条目 1：14 个 `bl 0x100401edc` 宿主逐个体分析

#### 2.1.1 站点与宿主边界（`r176_fstarts.json` 二分，`r423a_hosts.py`）

`rg -c 'bl\s+0x100401edc' full.asm` = **14**；站点 → 宿主（fstart）、下一 fstart、size：

| # | 站点 | 宿主 fstart | next fstart | size | 指令数 | `bl` 数 | 站点在宿主内偏移 |
|---|---|---|---|---|---|---|---|
| 1 | 0x1003ad60c | **0x1003ad5b0** | 0x1003ae900 | 0x1350 | 1236 | 152 | +0x5c |
| 2 | 0x1003aeaa8 | **0x1003ae900** | 0x1003aee78 | 0x578 | 350 | 49 | +0x1a8 |
| 3 | 0x1003aef20 | **0x1003aee78** | 0x1003af96c | 0xaf4 | 701 | 66 | +0xa8 |
| 4 | 0x1003afd44 | **0x1003afcf8** | 0x1003affc0 | 0x2c8 | 178 | 14 | +0x4c |
| 5 | 0x1003b0124 | **0x1003affc0** | 0x1003b0224 | 0x264 | 153 | 9 | +0x164 |
| 6 | 0x1003b0264 | **0x1003b0234** | 0x1003b02e8 | 0xb4 | 45 | 4 | +0x30 |
| 7 | 0x1003b030c | **0x1003b02e8** | 0x1003b0360 | 0x78 | 30 | 3 | +0x24 |
| 8 | 0x1003b0424 | **0x1003b0360** | 0x1003b0500 | 0x1a0 | 104 | 6 | +0xc4 |
| 9 | 0x10040a404 | **0x10040a3d0** | 0x10040a448 | 0x78 | 30 | 1 | +0x34 |
| 10 | 0x10040a534 | **0x10040a4f8** | 0x10040a580 | 0x88 | 34 | 1 | +0x3c |
| 11 | 0x10040a5b4 | **0x10040a580** | 0x10040a6f4 | 0x174 | 93 | 11 | +0x34 |
| 12 | 0x10040a728 | **0x10040a6f4** | 0x10040a790 | 0x9c | 39 | 2 | +0x34 |
| 13 | 0x10040a8b0 | **0x10040a87c** | 0x10040a9ac | 0x130 | 76 | 10 | +0x34 |
| 14 | 0x10040a9f8 | **0x10040a9b8** | 0x10040aa48 | 0x90 | 36 | 1 | +0x40 |

（与补证49 §一-4 表一致；本轮补上「指令数 / bl 数 / 站点内偏移」。14 个宿主互不相同，无重叠。）

#### 2.1.2 `0x100401edc` 本体复核（Ma 语义的前提）

```
100401edc  adrp x2, 0x1009db000
100401ee0  add  x2, x2, #0x9e4          ; x2 = 0x1009db9e4 = ReaderCatalogList 类型描述符
100401ee4  b    __swift_getGenericMetadata (stub 0x100976e80, GOT 0x100b1dab8)
```
⇒ `0x100401edc(x0=parentMetadata, x1=&keyArgs)` → 返回 `ReaderCatalogList<Item,Content>` 的 **type metadata**。调用方一律 `mov x0,#0; add/adrp x1,<栈上 key args>; bl 0x100401edc`（x0=0 = 顶层泛型，无父上下文）。14 处站点都是这一形状（见 §2.1.3 每行「站点前」列）。

#### 2.1.3 判据：Ma 返回的 metadata 在 14 个宿主里怎么被消费

只有两种消费模式，**没有一处把 x0 原样丢弃/原样传出**：

**模式 A（字段偏移向量读，6 个宿主：0x1003ae900 / 0x1003affc0 / 0x1003b0234 / 0x1003b02e8 / 0x1003b0360 / + 0x1003ad5b0 的混合）**
```
bl 0x100401edc
ldrsw x8, [x0, #0xNN]      ; 直接读 metadata 尾部「字段偏移向量」第 i 项（i = (0xNN-0x30)/4）
add   xN, <self>, x8       ; 字段地址 = self + 偏移
```
- 依据：`ReaderCatalogList` 有 4 个 key args（Item 元数据 / Item:Identifiable 见证 / Content 元数据 / Content:View 见证）= 0x20 字节；`TargetValueMetadata` 头 0x10（Kind + Description）⇒ 字段偏移向量起点 = **0x30**。
- 该起点不是硬编码而是**运行时算的**：`ldur x8,[meta,#-8]`（= `TargetTypeMetadataHeaderBase::ValueWitnesses`，`/tmp/r380/swift_Metadata.h:154`）→ `ldrb w8,[x8,#0x50]`（VWT 的 `Flags` 低字节 = `AlignmentMask`，`swift_MetadataValues.h:168`）→ `add x9,x8,#0x30; bic x8,x9,x8` = `align_up(0x30, mask)`。实测 VWT 布局：`+0x40 = Size`、`+0x48 = Stride`、`+0x50 = Flags`（用 `r380/vwtlist.txt` 三个已知项对读二进制：`0x100b1e540` `w0x40=0x10` size=16 ✔ `w0x50=0x2000007` flags ✔；`0x100b1e640` `w0x40=0x90` size=144 ✔）。
- 读到的字段下标：`+0x34`→field 1、`+0x38`→field 2、`+0x40`→field 4、`+0x44`→field 5 ⇒ 与 `ReaderCatalogList` **6 个字段**（补证48：fielddesc `0x100aa94ec`）吻合。

**模式 B（VWT 度量 + 类型构造，9 个宿主：0x1003ad5b0 / 0x1003aee78 / 0x1003afcf8 / 0x10040a580 / 0x10040a87c + 4 个薄 thunk）**
```
bl 0x100401edc
ldur x8, [x0, #-8]          ; VWT
ldr  x23, [x8, #0x40]       ; Size → 动态栈分配（add x8,x23,#0xf; and x8,x8,#~0xf; mov x9,sp; sub sp…）
```
即用 `ReaderCatalogList<Item,Content>` 的 `Size` 做 `alloca`（把该类型的值放到栈上）。`blr x16` @ `[0x100b190f28]` 是栈探针（与 `__chkstk` 同型）。

#### 2.1.4 逐宿主结论（每行：地址 / size / 站点 / key args 怎么用 / 判决）

1. **0x1003ad5b0**（0x1350，1236 条，152 `bl`，站点 0x1003ad60c，偏移 +0x5c）
   站点后：`str x0,[x19,#0x28]`（metadata 存进上下文 x19+0x28）、`ldur x8,[x0,#-8]`→`str x8,[x19,#0x18]`（VWT 也存）、`ldr x23,[x8,#0x40]`（Size）→ 动态栈分配。
   152 个 `bl` 里：`_swift_getWitnessTable` ×38、`ModifiedContent Ma` ×12、opaque metadata2 ×6 / conformance2 ×6、`IDView/ForEach/LazyVStack/ScrollView/TupleView/VStack/ScrollViewReader Ma` 各 1–3、`SaMa` ×4、`SqMa` ×3、`swift_once` ×2、`swift_allocObject` ×1。
   字符串常量：`0x1009c00b0 = "暂时没有识别到目录。"`、`0x1009c00d0 = "No table of contents found yet."`。
   ⇒ **判决：真逻辑（body 主体）**，不是转发。Ma 的 metadata 被存进上下文并在后面反复用来算字段偏移/尺寸。

2. **0x1003ae900**（0x578，350 条，49 `bl`，站点 0x1003aeaa8，+0x1a8）
   站点后：`ldrsw x8,[x0,#0x38]`（field 2 偏移）→ `add x8,x23,x8` → `ldrb w8,[x8,#0x4b]` → `cmp w8,#0x1; b.ne`（**按 field 2 处的字节做分支**）。
   其余：`Text.init`、`Font.system(size:weight:design:)`、`Font.Weight.semibold/medium`、`Text.font/foregroundStyle`、`Array.count`、`swift_bridgeObjectRelease` ×7。
   ⇒ **判决：真逻辑**（按字段值走 UI 分支，构造 Text）。

3. **0x1003aee78**（0xaf4，701 条，66 `bl`，站点 0x1003aef20，+0xa8）
   站点后：`str x0,[x19,#0x130]`、`ldur x8,[x0,#-8]`、`ldr x9,[x8,#0x40]`、`stp x8,x9,[x19,#0x110]`（VWT+Size 存上下文）→ alloca。
   实质调用：`View.onChange(_:initial:_:)` ×2、`View.onPreferenceChange`、`View.onAppear(perform:)`、`View.frame(width:height:alignment:)`、`ScrollViewProxy Ma`、`ScrollView(_,showsIndicators:content:)`、`getKeyPath`、`swift_checkMetadataState` ×2、opaque 2+2 站点、`getWitnessTable` ×12。
   ⇒ **判决：真逻辑**（带 preference/onAppear/geometry 的容器视图）。

4. **0x1003afcf8**（0x2c8，178 条，14 `bl`，站点 0x1003afd44，+0x4c）
   站点后：`stur x0,[x29,#-0xa8]`、`ldur x28,[x0,#-8]`、`ldr x19,[x28,#0x40]`（Size）→ 多次 alloca（`x19` 后续又作 `add x1,x22,x19` 的尺寸用）。
   实质调用：`Array<ID> Ma (0x100974fd8)`、`swift_getAssociatedTypeWitness/ConformanceWitness`（`Identifiable.ID`）、`IDView Ma`、`ForEach Ma`、`swift_getWitnessTable` ×3、`swift_allocObject`、两个闭包 `blr`（`ldr x8,[x28,#0x10]` / `[x26,#0x20]`）。
   ⇒ **判决：真逻辑**（IDView+ForEach 泛型容器构造）。

5. **0x1003affc0**（0x264，153 条，9 `bl`，站点 0x1003b0124，+0x164）
   站点后：`ldrsw x8,[x0,#0x40]`（field 4 偏移）→ `ldur x9,[x29,#-0xa8]`（=入参 x1）→ `add x8,x9,x8` → `ldp x9,x20,[x8]`（取 16 字节两个指针）→ `mov x0,x23` → `blr x9`（把第一个指针当函数指针调用，x20 当新 self）。
   其余：`swift_getAssociatedTypeWitness`、`IDView Ma`、`swift_getWitnessTable` ×2、alloca 若干、`0x100975920`、`0x100973e38`、`0x1000c67e4`。
   ⇒ **判决：真逻辑**（从 field 4 取回调并分派）。

6. **0x1003b0234**（0xb4，45 条，4 `bl`，站点 0x1003b0264，+0x30）
   站点后：`ldrsw x8,[x0,#0x44]`（field 5 偏移）→ `add x8,x19,x8` → `ldr d9,[x8]; ldr x21,[x8,#8]`（16 字节 State）。
   之后：`0x1000260c8`（缓存式 `swift_getTypeByMangledNameInContext2`，缓存槽 GOT `0x100b7d020`、mangled ref `0x10097f320`）→ `bl 0x1009740e4`（`_$s7SwiftUI5StateV12wrappedValuexvg`，getter）→ `fabd d0,d0,d8; fmov d1,#0.5; fcmp; b.le` → 仅当 `|old−new| > 0.5` 才 `bl 0x1009740f0`（`State.wrappedValue.setter`）。
   ⇒ **判决：真逻辑（带 0.5 阈值的 State 写回）**。入参：`x0`=新值指针（`ldr d8,[x0]`）、`x1`=字段基准指针、`x2..x5`=4 个 key args。

7. **0x1003b02e8**（0x78，30 条，3 `bl`，站点 0x1003b030c，+0x24）
   站点后：`ldrsw x8,[x0,#0x44]` → `add x8,x19,x8` → `ldr d0,[x8]; ldr x8,[x8,#8]`；`str xzr,[sp,#8]`（新值 = 0）→ `0x1000260c8`（缓存槽 GOT `0x1007d020`… 实为 `0x100b7d020`、mangled ref `0x10097f320`）→ `bl 0x1009740f0`（`State.wrappedValue.setter`）。
   ⇒ **判决：真逻辑（小：把 field 5 的 State 置 0）**。入参：`x0/x1` **不使用**（x0 直接被 `mov x0,#0` 覆盖）、`x2`=值指针（存 x19）、`x3..x6`=4 个 key args（`stp x3,x4,[sp,#0x10]; stp x5,x6,[sp,#0x20]`）。

8. **0x1003b0360**（0x1a0，104 条，6 `bl`，站点 0x1003b0424，+0xc4）
   站点后：`ldrsw x8,[x0,#0x34]`（field 1）→ `ldr x9,[x20,#0x10]`（= `Optional<T>` VWT 的 `InitializeWithCopy`）→ `ldur x10,[x29,#-0x78]`（=入参 x0）→ `add x1,x10,x8` → `mov x0,x26`（栈缓冲）→ `blr x9`（拷贝 field 1）。
   其余：`swift_getAssociatedTypeWitness(0xff,…)`、`SqMa`（Optional）、两次动态 alloca、`swift_getAssociatedConformanceWitness`、`wb`（VWT `+0x08` Destroy/`+0x30` GetEnumTagSinglePayload 分派）。
   ⇒ **判决：真逻辑（泛型字段的 Optional 值拷贝/生命周期 glue）**。

9. **0x10040a3d0**（0x78，30 条，1 `bl`，站点 0x10040a404，+0x34）
   站点前：`ldp x21,x22,[x20,#0x10]; ldp x23,x24,[x20,#0x20]`（**从 x20=闭包上下文取 4 个 key args**）→ `stp …[sp]` → `mov x1,sp; mov x0,#0`。
   站点后：`ldur x8,[x0,#-8]; ldrb w8,[x8,#0x50]; add x9,x8,#0x30; bic x8,x9,x8`（= align_up(0x30)）→ `add x1,x20,x8` → `mov x0,x19`（原 x0）→ `mov x2..x5 = x21..x24` → `b 0x1003b0234`。
   ⇒ **判决：薄转发 thunk（但非「纯转发」）**：转发前做了 3 件事——① 从上下文还原 4 个 key args；② 调 Ma 重建 metadata；③ 用 VWT 对齐掩码算出上下文内「捕获值 self」的地址 `ctx+align_up(0x30)`。

10. **0x10040a4f8**（0x88，34 条，1 `bl`，站点 0x10040a534，+0x3c）
    站点前：`mov x19,x1; mov x21,x0`（**x0/x1 = 两个真实入参**）、`ldp x22,x23,[x20,#0x10]; ldp x24,x25,[x20,#0x20]`。
    站点后：VWT 对齐掩码 → `add x2,x20,x8`（self 地址进 **x2**）→ `mov x0,x21; mov x1,x19; mov x3..x6 = x22..x25` → `b 0x1003b02e8`。
    ⇒ **判决：薄转发 thunk**（对齐 0x1003b02e8 的入参布局：x0/x1 透传、x2=self、x3..x6=key args）。

11. **0x10040a580**（0x174，93 条，11 `bl`，站点 0x10040a5b4，+0x34）
    站点后：`mov x19,x0`、`ldur x8,[x0,#-8]; ldrb w26,[x8,#0x50]; add x9,x26,#0x30; bic x27,x9,x26`、`ldr x8,[x8,#0x40]`（Size）。
    之后：`0x10097325c`、`ldr [x25] → swift_release`、`swift_getAssociatedTypeWitness(0xff, x…, GOT 0x100b1d158 `_$ss12IdentifiableTL`, GOT 0x100b1c4d8 `_$s2IDs12IdentifiablePTl`)`、`Virtual` VWT 分派（`[x21,#0x30]` = `GetEnumTagSinglePayload`，`cbnz` 分支；`[x21,#0x8]` = `Destroy`）、`ldrsw [x19,#0x34/0x38/0x40/0x44]`（field 1/2/4/5）、`swift_release` ×2 → `ret`。
    ⇒ **判决：真逻辑（泛型值的销毁/投影 glue，含 Optional 标签判定 + associated type 解析）**。

12. **0x10040a6f4**（0x9c，39 条，2 `bl`，站点 0x10040a728，+0x34）
    站点前：`ldp x19,x21,[x20,#0x10]; ldp x22,x23,[x20,#0x20]`（上下文 key args）。
    站点后：VWT 对齐掩码（`x24`）+ `ldr x25,[x8,#0x40]`（Size）→ `mov x0,#0; bl 0x10097325c` → 再取一次 VWT 掩码并 `add x9,x24,x25 … bic` → `add x0,x20,x24`（self）、`add x1,x20,x8` → `mov x2,x19…x5,x23` → `b 0x1003b0360`。
    ⇒ **判决：薄转发 thunk**（给 0x1003b0360 同时传两个基于上下文的地址：`ctx+align_up(0x30)` 与由 Size 参与算出的另一处）。

13. **0x10040a87c**（0x130，76 条，10 `bl`，站点 0x10040a8b0，+0x34）
    站点前：`ldp q0,q1,[x20,#0x10]`（**16 字节 = 4 个 key args 一次读**）。
    站点后：VWT 对齐掩码 → `add x25,x20,x23`（self）；`ldr x0,[x25]; bl swift_release`（`0x100976d00`）；`swift_getAssociatedTypeWitness(0xff,…)`；`[x27,#0x30]` 标签判定 + `[x27,#0x8]` Destroy；`ldrsw [x19,#0x34/0x38/0x40/0x44]`；`swift_release` ×2 → `ret`。
    ⇒ **判决：真逻辑**（与 #11 同族：泛型字段销毁 + Optional 判定）。

14. **0x10040a9b8**（0x90，36 条，1 `bl`，站点 0x10040a9f8，+0x40）
    站点前：`mov x19,x0; mov x21,x8`（**x8 = 第 8 个入参，间接尾调目标传进来的**）、`ldp x22,x23,[x20,#0x10]; ldp x24,x25,[x20,#0x20]`、`stp x1,x22,[sp,#8]; stp x23,x24,[sp,#0x18]; str x25,[sp,#0x28]`。
    站点后：VWT 对齐掩码 → `add x1,x20,x8`（self）→ `mov x8,x21`（x8 = 原 x8）→ `mov x0,x19`、`mov x2..x5 = x22..x25`、`ldr x6,[sp,#8]`（= 原 x1）→ **`br x6`**。
    ⇒ **判决：薄转发 thunk**（间接尾调 `x6`，并把 x8 一并传出）。

**汇总结论**：**14/14 不是全转发**；「薄转发 thunk」4 个（#9 #10 #12 #14，每个都仍要消费 Ma 的 metadata 来算 `align_up(0x30)`，并且要重建 key args）；「真逻辑 / 值见证 glue」10 个（#1–#8、#11、#13）。补证48 的「14 个站点全转发」必须作废。

#### 2.1.5 补充符证：这批宿主全是泛型类型的「运行时字段偏移」代码

- 6 处 `ldrsw x8,[meta,#0x34/0x38/0x40/0x44]` 的**下标各不相同**（field 1/2/4/5），与「同一个 `ReaderCatalogList` 的 6 个字段被不同函数访问」自洽，不可能由「转发」产生。
- 0x10040a* 一族**共用闭包上下文布局**：`ctx+0x10..0x28` = 4 个 key args，`ctx+align_up(0x30, VWT.mask)` = 被捕获的 `self` 值。证据 = ① 0x10040a580/0x10040a87c 的 `ldp q0,q1,[x20,#0x10]`（16 B 一次读 4 字）；② 0x10040a3d0 的 `bic` 对齐式；③ 同区邻居 `0x10040a368` 用同样的 `ldur x8,[x8,#-8]; ldrb [x8,#0x50]; add x9,x8,#0x138; bic` 模式（那里 0x138 是另一种上下文的偏移）。
- 引用面复核：对 10 个 0x10040a*/0x1003b* 宿主做**全镜像 4 字节相对引用扫描 → 0 命中**，`full.asm` 里对它们的分支只有 7 处直连 `b`/`bl`（`0x1003af560 bl 0x10040a448`、`0x10040a3b4 b 0x10040a87c`、`0x10040a3c0 b 0x10040a9b8`、`0x10040a444 b 0x1003b0234`、`0x10040a57c b 0x1003b02e8`、`0x10040a78c b 0x1003b0360`、`0x10040a9b4 b 0x10040a9b8`）⇒ 它们是**同区互调的 thunk 链**（0x10040a3d0 → 0x1003b0234、0x10040a4f8 → 0x1003b02e8、0x10040a6f4 → 0x1003b0360、0x10040a9b8 → `br x6`），不是被 witness table 收录的方法。

---

### 2.2 条目 2：`0x10040fc44` 内 3 处 `swift_getOpaqueTypeMetadata2` + 3 处 `swift_getOpaqueTypeConformance2` 逐站点解出 descriptor / index

#### 2.2.1 站点清单（`r423a_asm.get(0x10040fc44, 0x10041017c)` 全 334 条，筛 `bl` 目标 ∈ {0x100976ee0, 0x100976ed4}）

`r368_stubmap.json`：`0x100976ee0 = ['_swift_getOpaqueTypeMetadata2','0x100b1daf8']`、`0x100976ed4 = ['_swift_getOpaqueTypeConformance2','0x100b1daf0']`。

| 站点 | 指令 | 目标 | descriptor 取自 | descriptor 的 bind 符号 | index |
|---|---|---|---|---|---|
| **S1-meta** | `0x10040ff00` | `_swift_getOpaqueTypeMetadata2` | `x2 = x23 = [0x100b1b000+0xea8] = *0x100b1bea8` | `_$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lFQOMQ` | **x3 = 0**（`0x10040fefc mov x3,#0x0`） |
| **S1-conf** | `0x10040ff40` | `_swift_getOpaqueTypeConformance2` | `x1 = x23`（同上） | 同上 | **w2 = 1**（`0x10040ff3c mov w2,#0x1`） |
| **S2-meta** | `0x10040ff98` | `_swift_getOpaqueTypeMetadata2` | `x2 = x23`（**同一个 GOT 值，未重载**） | 同上 | **x3 = 0**（`0x10040ff94 mov x3,#0x0`） |
| **S2-conf** | `0x10040ffb4` | `_swift_getOpaqueTypeConformance2` | `x1 = x23` | 同上 | **w2 = 1**（`0x10040ffb0 mov w2,#0x1`） |
| **S3-meta** | `0x1004100ec` | `_swift_getOpaqueTypeMetadata2` | `x2 = x22 = [0x100b1b000+0xc68] = *0x100b1bc68` | `_$s7SwiftUI4ViewPAAE20accessibilityElement8childrenQrAA26AccessibilityChildBehaviorV_tFQOMQ` | **x3 = 0**（`0x1004100e8 mov x3,#0x0`） |
| **S3-conf** | `0x100410128` | `_swift_getOpaqueTypeConformance2` | `x1 = x22`（同上） | 同上 | **w2 = 1**（`0x100410124 mov w2,#0x1`） |

（`0x100b1bea8` / `0x100b1bc68` 是 `__DATA` GOT 槽：`r358_binds.json` 里两条都是 bind（外部符号，descriptor 本体在 SwiftUI framework），静态读不到字节，只能按符号名定性。）

#### 2.2.2 三对站点的原文（每对：指令原文 / 中文解释）

**S1（`onChange` #1）**——0x10040feec..0x10040ff44：
```
10040fee0  stp x24, x25, [x29, #-0x80]     ; 实参表 args[0..1]
10040fee4  stp x20, x0,  [x29, #-0x70]     ; args[2..3]（x0 = 0x10040fedc 的 swift_getWitnessTable 结果）
10040fee8  adrp x23, 0x100b1b000
10040feec  ldr  x23, [x23, #0xea8]         ; x23 = *(0x100b1bea8) = onChange 的 opaque descriptor
10040fef0  sub  x1, x29, #0x80             ; x1 = args（4 word）
10040fef4  mov  w0, #0xff                  ; w0 = MetadataRequest（0xff）
10040fef8  mov  x2, x23                    ; x2 = descriptor
10040fefc  mov  x3, #0x0                   ; x3 = index 0
10040ff00  bl   0x100976ee0                ; _swift_getOpaqueTypeMetadata2(0xff, args, desc, 0)
10040ff04  mov  x1, x0                     ; → 作为 ModifiedContent 的 Content 实参
10040ff08  adrp x2, 0x100b1c000 ; ldr x2, [x2, #0x6c8]   ; x2 = *(0x100b1b6c8) = _AppearanceActionModifierVN
10040ff14  bl   0x100973214                ; _ $s7SwiftUI15ModifiedContentVMa
...
10040ff2c  stp x24, x25, [x29, #-0x80]    ; 同一组 args 再来一遍（给 conformance2 用）
10040ff30  stp x20, x27, [x29, #-0x70]
10040ff34  sub x0, x29, #0x80              ; x0 = args
10040ff38  mov x1, x23                     ; x1 = descriptor
10040ff3c  mov w2, #0x1                    ; w2 = index 1
10040ff40  bl  0x100976ed4                 ; _swift_getOpaqueTypeConformance2(args, desc, 1)
10040ff44  adrp x8, 0x100b1b000 ; ldr x8, [x8, #0x6b8]   ; x8 = _AppearanceActionModifier: View 的 WP
10040ff4c  stp x0, x8, [sp, #0x40]         ; 一致性见证 + 修饰符见证 → 实参表
10040ff54  mov x0, x19                     ; x19 = ModifiedContent: View 的 Mc（0x10040fde0 起载入）
10040ff58  mov x1, x26                     ; x26 = 上面的 ModifiedContent metadata
10040ff5c  bl  0x100976f64                 ; _swift_getWitnessTable → ModifiedContent<some, _AppearanceActionModifier>: View
```
中文：S1 拿「`some View`(onChange)」的 **metadata（index 0 = underlying type 的 mangled 名）** 与 **View 一致性见证（index 1 = witness-table ref）**，把结果包成 `ModifiedContent<onChange 的 some View, _AppearanceActionModifier>`（正是 SwiftUI `onChange` 的实现形状）并求出其 View 见证表。

**S2（`onChange` #2）**——0x10040ff80..0x10040ffc8：
```
10040ff80  stp x26, x22, [x29, #-0x80]    ; args[0..1]
10040ff84  stp x20, x0,  [x29, #-0x70]    ; args[2..3]
10040ff88  sub x1, x29, #0x80
10040ff8c  mov w0, #0xff
10040ff90  mov x2, x23                    ; x23 仍是 onChange descriptor（未重载 → 同一个 some）
10040ff94  mov x3, #0x0
10040ff98  bl  0x100976ee0               ; metadata2(0xff, args, onChange desc, 0) → x25
10040ffa0  stp x26, x22, [x29, #-0x80]
10040ffa4  stp x20, x24, [x29, #-0x70]
10040ffa8  sub x0, x29, #0x80
10040ffac  mov x1, x23
10040ffb0  mov w2, #0x1
10040ffb4  bl  0x100976ed4               ; conformance2(args, onChange desc, 1) → x0
10040ffb8  mov x2, x0                     ; 一致性见证进 x2
10040ffbc  mov w0, #0xff
10040ffc0  mov x1, x25                    ; opaque metadata 进 x1
10040ffc4  bl  0x1009732a4               ; _ $s7SwiftUI16ScrollViewReaderVMa → ScrollViewReader<some>
```
中文：S2 用**同一个** `onChange` opaque descriptor、另一组 4 个 key args（`[x26, x22, x20, x24]`，与 S1 的 `[x24, x25, x20, x27]` 不同寄存器/不同值）走第二次实例化；结果作 `ScrollViewReader` 的 `content` 实参。

**S3（`accessibilityElement(children:)`）**——0x1004100d0..0x10041012c + 尾段：
```
1004100d0  stp x20, x0, [x29, #-0x80]    ; args = 2 word（x20 = ModifiedContent metadata, x0 = 其 View 见证）
1004100d4  adrp x22, 0x100b1b000
1004100d8  ldr  x22, [x22, #0xc68]       ; x22 = *(0x100b1bc68) = accessibilityElement 的 opaque descriptor
1004100dc  sub  x1, x29, #0x80
1004100e0  mov  w0, #0xff
1004100e4  mov  x2, x22
1004100e8  mov  x3, #0x0
1004100ec  bl   0x100976ee0              ; metadata2(0xff, args, desc, 0) → x23
1004100f4  mov  w0, #0xff
1004100f8  bl   0x100973934              ; _ $s7SwiftUI31AccessibilityAttachmentModifierVMa → x0
1004100fc  mov  x2, x0                   ; 修饰符元数据
100410104  ldr  x24, [x24, #0x7f8]       ; x24 = *(0x100b1b7f8) = AccessibilityAttachmentModifier 的 Ma 函数指针
100410108  mov  w0, #0xff
10041010c  mov  x1, x23
100410110  bl   0x100973214              ; ModifiedContent<some(accessibilityElement), AccessibilityAttachmentModifier> Ma
100410118  stp  x20, x21, [x29, #-0x80]  ; args = 2 word
10041011c  sub  x0, x29, #0x80
100410120  mov  x1, x22
100410124  mov  w2, #0x1
100410128  bl   0x100976ed4              ; conformance2(args, desc, 1) → x20
100410130  adrp x0, 0x100b6c000 ; add x0, x0, #0xf30   ; x0 = 缓存槽 0x100b6cf30
100410138  adrp x2, 0x100b1b000 ; ldr x2, [x2, #0x7f0] ; x2 = *(0x100b1b7f0) = AccessibilityAttachmentModifier: ViewModifier 的 Mc
100410140  mov  x1, x24
100410144  bl   0x100026200              ; 缓存式 swift_getWitnessTable（desc=x2, Ma=x24）
100410148  stp  x20, x0, [sp, #0x8]      ; [S3 的一致性见证, AAM 的 ViewModifier 见证]
10041014c  add  x2, sp, #0x8
100410150  mov  x0, x19                  ; x19 = ModifiedContent: View 的 Mc
100410154  mov  x1, x23                  ; x23 = 上面那个 ModifiedContent metadata
100410158  bl   0x100976f64              ; _swift_getWitnessTable → 返回值（x0）= 整个 body 类型的 View 见证表
100410178  ret
```

#### 2.2.3 为什么 index 0 给 metadata2、index 1 给 conformance2（与 IRGen 两段布局自洽）

- `/tmp/rt_dl/MetadataLookup.cpp:3090-3097`：`swift_getOpaqueTypeMetadata2(MetadataRequest request /*w0*/, const void *const *arguments /*x1*/, const OpaqueTypeDescriptor *descriptor /*x2*/, unsigned index /*w3*/)`；内部 `swift_getOpaqueTypeMetadataImpl(request, arguments, descriptor, index)` 取 `descriptor->getUnderlyingTypeArgument(index)`（`/tmp/rt_dl/MetadataLookup.cpp:3066-3080`）。
- `/tmp/rt_dl/MetadataLookup.cpp:3118-3130`：`swift_getOpaqueTypeConformance2(const void *const *arguments, const OpaqueTypeDescriptor *descriptor, unsigned index)`。
- descriptor 尾部的两段布局（补证49 §2.2 已用 `GenMeta.cpp:2475-2484` 证明）：**段 1 = 每个 opaque 泛参一条 underlying-type mangled name；段 2 = 每条「需要见证表」的 requirement 一条 witness-table ref**。⇒ `index 0` = 段 1 第 0 条（类型名），`index 1` = 段 2 第 0 条（见证表引用 `\xff\x09`）。⇒ **本函数 3 个 metadata2 用 0、3 个 conformance2 用 1，与 `some View`（1 个泛参 + 1 条 `: View` 需求）的布局逐位吻合**；这与补证49 对 `0x1009dbe00`（`undArg0` = 巨型类型名、`undArg1` = `\xff\x09`→0x10040fc44）的读法一致。
- 参数个数自校验：S1/S2 的 args 是 **4 个 word**（`stp` ×2），S3 是 **2 个 word**。`View.onChange(of:initial:_:)` 的 opaque 依赖 `<Self: View, V: Equatable>`（2 参 + 2 见证 = 4 个 key args ✔）；`View.accessibilityElement(children:)` 只依赖 `<Self: View>`（1 参 + 1 见证 = 2 个 key args ✔）。与 `/tmp/irgen_dl/GenMeta.cpp:2549-2561`（`kindSpecificFlags = nParams + nWitnessTables`）的计数口径一致。

#### 2.2.4 「对应哪个 some / 嵌套」——按 `0x10040fc44` 的构造顺序（可复核的 Ma 序列）

| 顺序 | 位置 | 被构造的类型（Ma） | 与 3 对站点的关系 |
|---|---|---|---|
| 1 | 0x10040fd04 | `IDView` Ma（x1=Content 元数据, …） | — |
| 2 | 0x10040fd30 | `ForEach` Ma | — |
| 3 | 0x10040fd6c | `LazyVStack` Ma | — |
| 4 | 0x10040fd9c / 0x10040fe14 | `ModifiedContent` ×2（0x10040fe14 的 x2 = GOT `0x100b1abe0` = `_$s7SwiftUI12_FrameLayoutVN`；0x10040fd9c 的 x2 来自 `0x10002610c` 缓存式 metadata（槽 0x100b7dfb0 / 记录 0x10098e110），未定名） | — |
| 5 | 0x10040fdfc | `ScrollView` Ma | — |
| 6 | **S1** 0x10040ff00 / 0x10040ff40 → 0x10040ff14 | `ModifiedContent<**some#1**(onChange), _AppearanceActionModifier>` | **some#1 = `onChange` 的 `some View`**（作 ModifiedContent 的 Content） |
| 7 | 0x10040ff98 / 0x10040ffb4 → 0x10040ffc4 | `ScrollViewReader<**some#2**(onChange)>` | **some#2 = 同一个 `onChange` 声明的第二次实例化**（作 ScrollViewReader 的 content） |
| 8 | 0x10040ffd4 / 0x10040ffec / 0x10040fff8 | `_ConditionalContent` / `swift_getTupleTypeMetadata2` / `TupleView` | — |
| 9 | 0x10041001c / 0x100410034 / 0x100410064 | `VStack` Ma（x2 = `swift_getWitnessTable` 结果，`VStack:View Mc` = GOT `0x100b1c160`）+ `ModifiedContent` ×2（0x100410034 的 x2 = GOT `0x100b1ae58` = `_$s7SwiftUI14_PaddingLayoutVN`；0x100410064 的 x2 来自 `0x10002610c` 缓存式 metadata（0x100b76740 / 0x10097f7e0），未定名；附近 0x1004100b4 的缓存式 witness 用 `_$s7SwiftUI34_InsettableBackgroundShapeModifierVyxq_GAA04ViewF0AAMc` @0x100b1b838） | — |
| 10 | **S3** 0x1004100ec / 0x100410128 → 0x100410110 | `ModifiedContent<**some#3**(accessibilityElement), AccessibilityAttachmentModifier>` | **some#3 = `accessibilityElement(children:)` 的 `some View`**（作最外层 Content） |
| 11 | 0x100410158 | `swift_getWitnessTable(ModifiedContent:View Mc, type=第 10 步, args=[S3 见证, AAM 见证])` | **返回值 = 整个 `.body` 类型的 `View` 见证表** |

⇒ 三个 `some` 的嵌套层次：`some#3`（最外，accessibilityElement）→ 其 underlying type 里含 `VStack<TupleView<… , some#2（ScrollViewReader 的 content）…>>` → `some#2` 的 underlying type 里含 `ModifiedContent<some#1, _AppearanceActionModifier>`。
（「underlying 里含」这一层的依据：站点的**结果被作为 Ma 实参**，见 §2.2.2 每对的 `bl 0x100973214 / 0x1009732a4` 行；不是靠猜。）

---

### 2.3 条目 3：`0x10040fc44` 与 `0x10041017c` 的同族关系

#### 2.3.1 「三条记录」的真身（`r423a_scan.py` 全镜像 4 字节相对引用反查，按 filesize 界定）

`__swift5_typeref` 段 0x100a7f6f8..0x100a7f720 是一串 **8 字节对齐的 `\xff\x09<rel32>\0`** 最小 symbolic mangled 名（补证49 §2.1 已给出模板），本轮三条相邻记录：

| 记录起点 | 字节 | rel32 字段 | 目标 | 该记录被谁引用（**唯一** slot） | 该 slot 所在的 opaque descriptor | descriptor 的 parent |
|---|---|---|---|---|---|---|
| **0x100a7f708** | `ff 09 2a 02 99 ff 00 00` | 0x100a7f70a，−0x66FDD6 | **0x10040f934** | 0x1009dbdfc | `0x1009dbdcc`（nP=2/nR=2/nK=4） | **0x1009db970 = ReaderBookmarkList** |
| **0x100a7f710** | `ff 09 32 05 99 ff 00 00` | 0x100a7f712，−0x66FACCE | **0x10040fc44** | 0x1009dbe3c | `0x1009dbe00`（nP=3/nR=3/nK=6） | **0x1009db9e4 = ReaderCatalogList** |
| **0x100a7f718** | `ff 09 62 0a 99 ff 00 00` | 0x100a7f71a，−0x66F59E | **0x10041017c** | 0x1009dbe64 | `0x1009dbe40`（nP=1/nR=1/nK=2） | **0x1009d7264 = txt_reader（模块）** |

- 三个 slot（0x1009dbdfc / 0x1009dbe3c / 0x1009dbe64）都是各自 descriptor 的 **`undArg1`**（`underlyingTypeArg[1]`），即「witness-table ref」槽（补证49 §2.2：`emitWitnessTableRefString`）。
- 三条记录的 `rel32` 目标 = 升序的 `0x10040f934 < 0x10040fc44 < 0x10041017c`，与 descriptors 的升序地址一一对应 ⇒ 编译器按「目标 thunk 地址」排序把三条记录连续排布（同一个 `__swift5_typeref` 输出缓冲）。
- 反查 `0x10040fc44` / `0x10041017c` / `0x10040f934` 自身的 4 字节相对引用：**0 命中** ⇒ 它们只由 `\x09` 记录间接寻址（private linkage，无符号表项）——与补证49 一致。

#### 2.3.2 结论：同类不同主（**不是**同一泛型类型的两个实例）

| 维度 | `0x10040fc44` | `0x10041017c` |
|---|---|---|
| 记录编码 | `\xff\x09`（`AccessorFunctionReference`） | 同 |
| 在家族中的角色 | 某个 opaque descriptor 的 `undArg1`（witness-table ref） | 同；**同一片 8 字节记录数组的下一项** |
| 所属 opaque descriptor | `0x1009dbe00`（flags 0x000200c4, nP=3, nR=3, nK=6, ksf=2） | `0x1009dbe40`（flags 0x000200c4, nP=1, nR=1, nK=2, ksf=2） |
| parent（归属声明） | `0x1009db9e4` = **`ReaderCatalogList`**（泛型 struct） | `0x1009d7264` = **`txt_reader` 模块**（文件级泛型函数的 `some View`） |
| 函数体 size / 指令数 | 0x538 B / 334 条，`ret` 1 条 | **0x34 B / 13 条**，`ret` 1 条 |
| 是否读入参 | `ldp x19,x20,[x0]; ldp x23,x26,[x0,#0x10]`（4 个 key args） | **完全不读任何入参寄存器**（无 x0..x7 读） |
| 体量来源 | 334 条 / **53 个 `bl`**：`_swift_getWitnessTable` ×16、`ModifiedContent Ma` ×7、opaque metadata2 ×3 / conformance2 ×3、`SaMa` ×2、`SqMa` ×1、`IDView / ForEach / LazyVStack / ScrollView / ScrollViewReader / _ConditionalContent / TupleView / VStack / AccessibilityAttachmentModifier` Ma 各 1、`swift_getTupleTypeMetadata2` ×1、`swift_getAssociatedTypeWitness/ConformanceWitness` 各 1、本地 `0x10002610c` ×5 / `0x100029b60` ×3 / `0x100026200` ×1（`r423a_hosts.py` 直方图） | 单次 `bl 0x100029b60`（缓存式 `swift_getWitnessTable` 助手） |
| 首指令 | `10040fc44: sub sp,sp,#0x120` … `100410178: ret` | 见下 |

`0x10041017c` 全文（13 条，full.asm 紧接 0x100410178 之后）：
```
10041017c  stp x29, x30, [sp, #-0x10]!
100410180  mov x29, sp
100410184  adrp x0, 0x100b7e000 ; add x0, x0, #0x8e0    ; x0 = 0x100b7e8e0（witness 缓存槽）
10041018c  adrp x1, 0x100b7e000 ; add x1, x1, #0x8e8    ; x1 = 0x100b7e8e8（metadata 缓存槽）
100410194  adrp x2, 0x10098e000 ; add x2, x2, #0x938    ; x2 = 0x10098e938（mangled name 记录）
10041019c  adrp x3, 0x100b1c000 ; ldr x3, [x3, #0x160]  ; x3 = *(0x100b1c160) = _ $s7SwiftUI6VStackVyxGAA4ViewAAMc
1004101a4  bl   0x100029b60                             ; 缓存式 swift_getWitnessTable 助手
1004101a8  ldp  x29, x30, [sp], #0x10
1004101ac  ret
```
- `0x10098e938` 记录解码（`r423a` 直读）：`low32 = 961644`（= 0xEAC6C）⇒ 串地址 `0x10098e938 + 0xEAC6C = 0x100a795a4`，`hi32 = 287`（长度）——**0x100a795a4 正是 descriptor `0x1009dbe40` 的 `undArg0`**（同一串）。
- `0x100a795a4` 的 symbolic 解码（`r414b_opaque.show_sym`）：`VStack` → `TupleView` → `ModifiedContent` → `View.onChange … FQOMQ`（`0x100b1bea8`）→ `ReaderNativeProgressSlider`（`0x1009db6d4`）→ `_FrameLayout` / `_PaddingLayout` / `_AppearanceActionModifier` / `_EnvironmentKeyWritingModifier` / `LayoutDirection` / `HStack` / `Button` / `Image` / `_ContentShapeModifier` / `Rectangle` / `_EnvironmentKeyTransformModifier` / `AccessibilityAttachmentModifier` / `Text` / …（287 字节巨型类型名）。
- 助手 `0x100029b60`（36 条）语义：`if (*x0) return *x0;` 否则 `metadata = 0x10002610c(x1 /*缓存槽*/, x2 /*mangled 记录*/)`；`w = swift_getWitnessTable(x3 /*Mc*/, metadata)`；`stlr w,[x0]` 缓存并返回。`0x10002610c` 又调 `swift_getTypeByMangledNameInContextInMetadataState2(0xff, name, len, 0, 0)`。
- **因此**：`0x10041017c` 的底层类型是**同一个 287 字节封闭 mangled 名**（不含 `\x01` 实参替换 ⇒ 无需 key args），能直接 `swift_getTypeByMangledName…` 求出 metadata，再取 `VStack<…>: View` 条件一致性（Mc = `_$s7SwiftUI6VStackVyxGAA4ViewAAMc`）。
- 对比 `0x10040fc44`：它的底层类型名（`0x100a796cc`，补证49 已解）里含 `\x01` 类符号引用（依赖 `ReaderCatalogList<Item,Content>` 的 3 个泛参），所以**必须**读 4 个 key args 逐层调用 Ma 才能把类型实例化出来 ⇒ 体量巨大。**这正是两者体量悬殊的成因，而不是「同族同主」**。

⇒ **判决**：`0x10040fc44` 与 `0x10041017c` **是同一编码族（`\xff\x09` = `get_witness_table` 访问器 thunk，且同为某 opaque descriptor 的 `undArg1`）、同一 8 字节记录数组的相邻项，但不是同一泛型类型的两个实例**：主人分别是 `ReaderCatalogList`（泛型 struct 的成员 `.body`）与 `txt_reader` 模块级（1 泛参）泛型函数的 `some View`。三条记录（含 `0x10040f934` ← `ReaderBookmarkList`）是把「同区三个 `some View` 的 witness ref」按 thunk 地址排序连续摆放的结果。

---

### 2.4 条目 4：`0x1009dbdbc` 与「那个 opaque type descriptor」的 Parent 字段

#### 2.4.1 先纠地址：`0x1009dbdbc` 不是 descriptor 起点

`0x1009dbdbc` 处 4 字节 = `a8 cc 09 00`（s32 = **642216**，= 0x9CCA8）。若把它当 ContextDescriptor 的 `Flags`，`flags & 0x1f = 0x0009cca8 & 0x1f = 8 ≠ 4`（`ContextDescriptorKind::OpaqueType = 4`）⇒ **不可能是 opaque type descriptor 起点**；`r414b_opaque.parse_opaque(0x1009dbdbc)` 返回 None（kind 检查不过）。

它的真正身份：`rel32` 目标 = `0x1009dbdbc + 642216 = 0x100a78a64`，该处字节 `78 00 00 00 …` = C 串 `"x"`。
它位于 **descriptor `0x1009dbda4`** 的 requirement 记录里（`r414b_opaque` 输出）：
```
OpaqueTypeDescriptor @0x1009dbda4 flags=0x000200c4 kind=4 ksf=2 nP=1 nR=1 nK=2 parent=0x1009d7264('txt_reader')
  req@0x1009dbdb8 flags=0x00000080 (kind=0 Protocol, hasKeyArgument=1) 名字字段 @0x1009dbdbc -> 0x100a78a64 = "x"
```
⇒ **`0x1009dbdbc` 是「`0x1009dbda4` 那条 requirement 的泛参名 `x`」的相对指针字段**。

> 注：补证49 §四-5 记的是 **`0x1009dbdcc`**（0x100409e20 调用的那个 descriptor）。本轮点名的 `0x1009dbdbc` 与 `0x1009dbdcc` 差 0x10 字节，是同一个 0x20 字节块里的两个 c4 描述符。下面把 `0x1009dbdcc` 的 Parent 完整解出（这是条目 4 真正要的答案）。

#### 2.4.2 `0x1009dbdcc` 的 Parent = `0x1009db970` = **`ReaderBookmarkList`**

原始字节（`r423a_scan.py` / 直读）：
```
0x1009dbdcc: c4 00 02 00      ; Flags = 0x000200c4 → kind=4(OpaqueType), IsGeneric(0x80), IsUnique(0x40), ksf(>>16)=2
0x1009dbdd0: a0 fb ff ff      ; Parent = RelativeDirectPointer，原始 s32 = -1120 (0xFFFFFBA0)
0x1009dbdd4: 02 00 02 00      ; NumParams=2, NumRequirements=2
0x1009dbdd8: 04 00 00 00      ; NumKeyArguments=4
0x1009dbddc: 80 80 00 00      ; 2 个 GenericParamDescriptor（各 0x80 = 有 key argument），对齐到 4
0x1009dbde0: 80 00 00 00 4c cc 09 00   ; req0: flags=0x80(Protocol+key)，名字 -> 0x100a78a64 "x"
0x1009dbde8: 00 00 00 00 00 00 00 00   ; （req0 的 union/后继，见 r414b_opaque 输出 'x'(0x100a78a64) / 'qd__'(0x1009ea3e0)）
0x1009dbdf8: e4 97 0a 00      ; underlyingTypeArg[0] 字段 @0x1009dbdf8 → 0x100a797e4
0x1009dbdfc: 08 7f 0a 00      ; underlyingTypeArg[1] 字段 @0x1009dbdfc → 0x100a7f708
```
算 Parent（基准 = 字段自身地址 0x1009dbdd0）：
```
0x1009dbdd0 + (-1120) = 0x1009dbdd0 - 0x460 = 0x1009db970        ✔
```
`0x1009db970` 的真身（`r423a` 直读 + `desc_name`）：
```
0x1009db970: d1 00 00 00      ; Flags = 0x000000d1 → kind = 0xd1 & 0x1f = 17 = Struct（类型描述符）
0x1009db974: …(Parent)        ; → 0x1009d7264（txt_reader 模块描述符）
0x1009db978: 48 1c fb ff      ; Name 相对字段，raw = -320888 → 0x1009db978 - 0x4e5f8 … = 0x10098d400 = "ReaderBookmarkList"
```
（`0x1009db978 + (-320888) = 0x10098d400`，字节 `52 65 61 64 65 72 42 6f 6f 6b 6d 61 72 6b 4c 69 73 74 00` = `"ReaderBookmarkList\0"`。）

⇒ **结论**：`0x1009dbdcc` 这个 opaque type descriptor 的 **Parent = `0x1009db970` = `struct ReaderBookmarkList`**（`txt_reader` 模块里的类型），即它描述的是 **`ReaderBookmarkList.body` 的 `some View`**（泛参 2 个 / 2 条 requirement / 4 个 key args）。它与 `0x100409e20`（`swift_getOpaqueTypeConformance2(args, 0x1009dbdcc, 1)`）对上：`0x100409e20` 是 `ReaderBookmarkList.body` 那个 `some View` 的 associated-conformance access function，`index=1` 取到 `undArg1` 字段 `0x1009dbdfc` → `0x100a7f708` → `\x09` → `0x10040f934`（`get_witness_table` thunk）。
`undArg0`（字段 `0x1009dbdf8`）→ `0x100a797e4`：symbolic 解码（`r414b_opaque`）显示为 `ModifiedContent<`…`accessibilityElement(…)` opaque、`VStack`、`TupleView`、`HStack`、`Text`、`Spacer`、`_ConditionalContent`、`_FlexFrameLayout`、`_PaddingLayout`、`ScrollView`、`LazyVStack`、`ForEach`、`Identifiable`、`Button`、`_EnvironmentKeyWritingModifier`、`_ContentShapeModifier`、`Rectangle`、`PlainButtonStyle`、`AccessibilityAttachmentModifier`、`Image`、`Font`、`_ForegroundStyleModifier`、`Color`、`_FrameLayout`、`_InsettableBackgroundShapeModifier`、`RoundedRectangle` … 的巨型名字（287B 级）。

#### 2.4.3 同块三个 descriptor 的 Parent 对照（本轮一并解出，供条目 3 用）

| descriptor | Flags | ksf | nP/nR/nK | Parent（rel32 目标） | Parent 的名字（`desc_name`） | undArg1 slot → 记录 → thunk |
|---|---|---|---|---|---|---|
| `0x1009dbda4` | 0x000200c4 | 2 | 1/1/2 | 0x1009d7264 | `txt_reader`（模块） | 0x1009dbdc8 → **0x100a7f6fa** → **0x10040f7c8** |
| `0x1009dbdcc` | 0x000200c4 | 2 | 2/2/4 | **0x1009db970** | **`ReaderBookmarkList`** | 0x1009dbdfc → 0x100a7f708 → **0x10040f934** |
| `0x1009dbe00` | 0x000200c4 | 2 | 3/3/6 | 0x1009db9e4 | `ReaderCatalogList` | 0x1009dbe3c → 0x100a7f710 → **0x10040fc44** |
| `0x1009dbe40` | 0x000200c4 | 2 | 1/1/2 | 0x1009d7264 | `txt_reader`（模块） | 0x1009dbe64 → 0x100a7f718 → **0x10041017c** |

注（本轮补）：`0x1009dbda4` 的 undArg1 也是 `\xff\x09` 记录 —— 记录起点 **`0x100a7f6fa`**（字节 `ff 09 cc 00 99 ff 00 00`，rel32 字段 0x100a7f6fc = −6750004 = −0x66FF34）→ 目标 **`0x10040f7c8`**。该函数只有 4 字节（`10040f7c8: b 0x10040f7cc`），跳到 `0x10040f7cc`（size 0x78）：
```
10040f7cc  adrp x8,0x100b7e000 ; ldr x0,[x8,#0x8a0]   ; 缓存槽
10040f7d0..10040f7d8  cbz x0,→lazy ; ret            ; 命中即返回
10040f7ec  add x0, 0x100b7e8a8 ; add x1, 0x10098e918 ; 另一缓存槽 + mangled 记录
10040f7fc  bl 0x10002610c                            ; 缓存式 metadata
10040f804  bl 0x10040f844                            ; 再取一个见证（辅助）
10040f80c  ldr x8, [0x100b1b6a8]                     ; 第 2 个实参
10040f810  stp x0, x8, [sp]                          ; 实参表
10040f818  ldr x0, [0x100b1aee0]                     ; ModifiedContent: View 的 Mc
10040f820  mov x1, x19 ; mov x2, sp
10040f824  bl 0x100976f64                            ; _swift_getWitnessTable
10040f82c  stlr x0, [0x100b7e8a0]                    ; 写缓存
```
⇒ 与 `0x10041017c` 同型（缓存式 witness-table accessor），只是多了 `0x10040f844` 的一个实参。**本条仅作对照，不影响 §2.3 判决**。

---

## 三、更正

1. **【补证48「14 个 `bl 0x100401edc` 站点全转发」→ 作废】**：本轮 14 个宿主逐个读体（§2.1.4），**没有一个**是「原样转发/只转调」。14/14 都消费 Ma 返回的 metadata：6 个读「字段偏移向量」`ldrsw x8,[meta,#0x34/0x38/0x40/0x44]`（field 1/2/4/5），9 个读 VWT（`ldur x8,[meta,#-8]` → `Size@+0x40` / `Flags@+0x50`）。其中只有 4 个（0x10040a3d0 / 0x10040a4f8 / 0x10040a6f4 / 0x10040a9b8）是「薄转发 thunk」，但也要在转发前重建 key args 与 `ctx+align_up(0x30)` 的 self 地址。
2. **【补证49 §四-2（`0x10040fc44` 内 3+3 站点未逐站点解）→ 闭合】**：§2.2 给出 6 个站点、`descriptor`（GOT 0x100b1bea8 = `onChange … FQOMQ`、GOT 0x100b1bc68 = `accessibilityElement … FQOMQ`）、`index`（metadata2 `x3=0`；conformance2 `w2=1`）、实参表长度（4 / 4 / 2 个 word）与每个结果的下游 Ma。
3. **【补证49 §四-3（14 宿主是否全转发）→ 闭合】**：同 §2.1。
4. **【补证49 §四-5（`0x1009dbdcc` 的 parent 未解）→ 闭合】**：parent = `0x1009db970` = `ReaderBookmarkList`（`desc_name` 实测 = "ReaderBookmarkList"）。
5. **【点名书里的地址笔误】**：任务书写 `0x1009dbdbc`，补证49 写 `0x1009dbdcc`。二者都在同一 0x20 字节块里：`0x1009dbdbc` 是 descriptor `0x1009dbda4` 的 requirement 名字字段（→ `"x"` @0x100a78a64），**不是 descriptor 起点**；真正的 opaque descriptor 是 `0x1009dbdcc`（§2.4.1/§2.4.2）。
6. **【补证49 §一-1 的「0x10040fc44：16× `swift_getWitnessTable`、3+3 opaque」复核 = 正确】**；本轮补出：它调用的 **Ma 清单**（`ModifiedContent` ×7、`IDView`/`ForEach`/`LazyVStack`/`ScrollView`/`ScrollViewReader`/`_ConditionalContent`/`TupleView`/`VStack`/`AccessibilityAttachmentModifier` 各 1、`SaMa` ×2、`SqMa` ×1；53 个 `bl` 全表见 §2.3.2）与 GOT 上的一致性描述符（`ModifiedContent:View Mc` @0x100b1aee0、`Array:Equatable Mc` @0x100b1cb50、`VStack:View Mc` @0x100b1c160 等）。
7. **【补证49 §一-2 表格的范围扩展】**：同族还有第三个 witness-thunk 记录 `0x100a7f708 → 0x10040f934`（undArg1 of `0x1009dbdcc` = `ReaderBookmarkList.body`），补证49 只提到 `0x100a7f710`（0x10040fc44）与 `0x100a7f718`（0x10041017c）。
8. **【方法学】**：`full.asm` 的「区间 bl 直方图」不足以判「是否转发」；必须看 **站点后 5–8 条指令对返回寄存器（x0）的消费形态**（`ldrsw [x0,#imm]` / `ldur [x0,#-8]` / `str x0,[ctx,#off]` 三型）。本轮 `r423a_hosts.py` 把这三型一并打印，可直接复用。

---

## 四、未证实 / 待验证

1. **SwiftUI 侧 3 个 opaque descriptor 的字节（`0x100b1bea8` / `0x100b1bc68` 所 bind 的符号）**：位于 SwiftUI framework，二进制里只有 GOT 绑定 ⇒ `NumParams/NumRequirements/NumKeyArguments/ksf` 无法直读。本轮的替代论据是**调用点实参个数**（4 / 4 / 2 个 word，`stp` 对数）与 `GenMeta.cpp:2549-2561` 的 `ksf = nParams + nWitnessTables` 口径。⇒ 待验证路径：lldb 在 `0x10040ff00` 断下后 `x/8gx $x2`（descriptor 首 8 字节含 Flags/Parent）与 `x/1h $x2+8`（nParams），或 `image lookup -s '$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lFQOMQ'` 直取符号地址读字节。
2. **`0x10040fc44` 的 334 条未逐条映射到 SwiftUI 的完整类型链**：本轮只做到「Ma 级」映射（§2.2.4 的 11 行）。「some#2 的 underlying 里含 some#1」「some#3 的 underlying 里含 some#2」是按「前一个站点的 metadata 作为后一个 Ma 的实参」推的（证据 = 0x10040fe38/0x10040fef0/0x100410038 等的 `mov x1, x0` 链），**没有解 SwiftUI 侧 descriptor 的 undArg0 字节**（在 framework 里）。⇒ 待 lldb 断 0x100410158 取返回值，或在 device 上 `swift_demangle` 该类型名。
3. **`0x100029b60` 的 x2 遗留值**：`0x100029b60` 在 `bl swift_getWitnessTable`（0x100029b90）前只设了 x0(desc)、x1(metadata)，**未设 x2（instantiationArgs）**。静态看不到 x2 是「确实不需要（非条件一致性）」还是「调用点约定为跳过的垃圾值」。⇒ 待解 `0x100b1c160` 绑定的 `_$s7SwiftUI6VStackVyxGAA4ViewAAMc` 是否带 instantiation args（可在 lldb 里 `image lookup -v` 看 conformance descriptor 的 Flags）。
4. **`w0 = 0xff`（`MetadataRequest`）的位域语义**：本轮只按「`0xff` = 请求完整 metadata（demangle/complete）」的 ABI 惯例描述，**没有**用 `/tmp/rt_dl/ABIMetadata.h` 的 `MetadataRequest` 定义逐位核对（该文件存在但本轮未读）。
5. **闭包上下文布局（`ctx+0x10..0x28` = key args、`ctx+align_up(0x30, mask)` = 被捕值）**：由指令形态 + 对齐式支持（§2.1.5），未经运行时内存 dump 验证。⇒ 待 lldb 在 `0x10040a404` 断下 `x/8gx $x20`、`p/x $x1`。
6. ~~`0x1009dbda4` 的 undArg1 = `0x100a7f6fa` 指向的 thunk 未读体~~ **→ 本轮已顺带闭合**（§2.4.3 注：记录 @0x100a7f6fa → 0x10040f7c8 → `b 0x10040f7cc`，0x78 B 的缓存式 witness-table accessor）。仍待验证的只有：`0x10040f844`（它返回的那个实参）的语义未读体。`0x10098e918` 那条 mangled 记录本轮已解：`low32 = 962586` → 串 `0x10098e918 + 0xEB01A = 0x100a79932`、`len = 59` —— 正是 `0x1009dbda4` 的 `undArg0`（与 `0x10041017c` 用 `0x10098e938 → 0x100a795a4`（= `0x1009dbe40` 的 undArg0）完全同型）。
7. **补证49 §四-6 的遗留扫描（全镜像查 `swift_getOpaqueTypeConformance2` 是否有 `w2=0` 的站点）**：本轮只覆盖 `0x10040fc44` 内 3 处（全 `w2=1`），全镜像未扫。⇒ 待 `rg 'mov\s+w2, #0x0' + 前 2 条内 bl 0x100976ed4` 的站点扫描（低优先级；不影响 §2.2 的「index 0/1 两段」结论，因为 §2.2.3 的 `getUnderlyingTypeArgument(index)` 语义已由 runtime 源码坐实）。
8. **14 宿主里「真逻辑」10 个的具体 SwiftUI 视图命名**：只到「形态」级（占位 Text、State 写回、Optional 销毁、InitializeWithCopy…），**未定出所属 Swift 类型名**（这些函数是 private linkage，无符号表；引用面只有区内直连 `b`/`bl`）。⇒ 低优先级。

---

## 五、脚本与产物清单

| 脚本 | 用途 | 本轮产出 |
|---|---|---|
| `/tmp/txtr/r423a_asm.py` | `full.asm` 区间直读（复用 `r407c_asm.idx` 的 `(addr,off)` 索引，`get(lo,hi)` / `line_at` / `fstart(addr)` 二分 `r176_fstarts.json` / `target_of(text)` 取 `bl/b/b.cond` 目标） | §2.1 / §2.2 / §2.3 的指令原文 |
| `/tmp/txtr/r423a_hosts.py` | 14 个 `bl 0x100401edc` 宿主逐个体分析：size/指令数/`bl` 目标归名（`r368_stubmap.json` + `r358_binds.json`）/`b` 尾调/`adrp+add` 目标解析（含 cstring 判读）；`--full <hexhost>` 打印整体 | §2.1.1 表、§2.1.4 逐宿主结论、§2.2.4 Ma 序列 |
| `/tmp/txtr/r423a_scan.py` | 枚举 `__constg_swiftt`（0x1009d70d4..+0x1330c）内全部 OpaqueTypeDescriptor（flags kind=4 & IsGeneric，校验 nParams/nReq/nKeyArgs 与 GenericParamDescriptor 合法值），打印 `addr/flags/ksf/nP/nR/nK/parent(name)/und[]`；再对目标做**全镜像 4 字节相对引用反查**（基准 = slot 自身，按 filesize 界定） | §2.3.1 三条记录 + 唯一 slot + owner；§2.4.3 四行对照表 |
| 内联（未单独落盘，命令已写在正文可复现） | ① 「`0x10040fc44` 内 GOT 引用全解」（`adrp` + `ldr [xR,#imm]` 配对 → 解 GOT → `r358_binds.json` 归名，共 26 个槽）；② 「6 个 opaque 站点前 12 条指令窗口」；③ 「三宿主（0x1003ad5b0 / 0x1003ae900 / 0x1003aee78）`bl` 直方图」；④ 「10 个 0x10040a*/0x1003b* 的 4 字节相对引用反查 + `rg` 直连分支」；⑤ 「VWT 布局实测」（`0x100b1e540`/`0x100b1e640` 的 `+0x40/+0x48/+0x50` 对 `vwtlist.txt` 的 size/flags）；⑥ 「Parent 算术与 `desc_name` 复核」（`0x1009dbdcc → 0x1009db970`） | §2.1.2 / §2.1.5 / §2.2.2 / §2.4.2 |

**复用未改**：`r414b_opaque.py`（`parse_opaque` / `show_sym` 用于 0x1009dbe00 / 0x1009dbda4 / 0x1009dbe40 的 undArg 解码与 requirement 打印）、`r368_stubmap.json`、`r358_binds.json`、`r176_fstarts.json`、`/tmp/r380/vwtlist.txt`、`/tmp/r380/swift_Metadata.h`、`/tmp/r380/swift_MetadataValues.h`、`/tmp/rt_dl/MetadataLookup.cpp`、`/tmp/rt_dl/Metadata.cpp`、`/tmp/irgen_dl/GenMeta.cpp`、`/tmp/txtr/r393a_mangling.rst`。

**本轮读过的关键源码行**：`/tmp/rt_dl/MetadataLookup.cpp:3066-3097`（`swift_getOpaqueTypeMetadataImpl` → `getUnderlyingTypeArgument(index)`；`swift_getOpaqueTypeMetadata2(request, arguments, descriptor, index)`）、`:3118-3130`（`swift_getOpaqueTypeConformance2`）、`/tmp/r380/swift_Metadata.h:150-175`（`TargetTypeMetadataLayoutPrefix` / `TargetTypeMetadataHeaderBase::ValueWitnesses` = metadata 的 `-1` 槽）、`:3404-3473`（`TargetOpaqueTypeDescriptor`：`getNumUnderlyingTypeArguments() = Flags.getKindSpecificFlags()`、`getUnderlyingTypeArgumentMangledName(i)`、`getUnderlyingTypeArgument(i)`）、`/tmp/r380/swift_MetadataValues.h:161-215`（`TargetValueWitnessFlags::AlignmentMask = 0x000000FF`）、`/tmp/irgen_dl/GenMeta.cpp:2475-2484 / 2549-2561`（两段尾部 + `ksf = nParams + nWitnessTables`）。

**本轮结论对后续轮次的口径影响**：
- `0x100401edc` 的 14 个 `bl` 站点**不能**再被称为「转发」；引用面结论（补证49 §一-4 的「`ReaderCatalogList` 一族仍 dead 的唯二引用面 = Ma 的 14 个 bl」）**仍然成立**——本轮只改写了这 14 处的性质（消费 metadata，非转发）。
- `swift_getOpaqueTypeMetadata2` 的 **index 0 = underlying type 名、`swift_getOpaqueTypeConformance2` 的 index 1 = witness ref** 这一对照，可作为后续判 opaque 站点的固定读法（本轮 3 组 6 站点 100% 命中）。
