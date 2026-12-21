# EPUB 完整实现 · 补证52（第 425f 轮）

目标：静页阅读（txt-reader 1.2.10，iOS arm64）纯静态反汇编取证。本轮只做点名 6 条（第 6 条为可选）。
素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`、`r176_fstarts.json`、`r358_binds.json`、`r368_stubmap.json`、`r423a_asm.py`、`r414b_opaque.py`、`r425a_x2.py`、`r393a_mangling.rst`（Swift mangling 参考，本地副本）。
本轮新脚本前缀 **`r425f_`**，全部在 `/tmp/txtr/`。另从网络下载了 3 个 Swift 官方头文件作为 ABI 判据（见 §五）。

---

## 一、结论速览

| # | 点名条目 | 结论 | 关键依据 |
|---|---|---|---|
| 1 | `0x1009dbe00` 的 `nP=3/nR=3/nK=6` 与「只读 4 word」的差异 | **补证51 的 `parse_opaque` 口径正确，没有误读，也没有"另藏 2 word"**：`0x1009dbe00` 是一个 `OpaqueTypeDescriptor`（flags=0x000200c4，kind=4，ksf=2），头里 `NumParams=3 / NumRequirements=3 / NumKeyArguments=6 / GenericContextDescriptorFlags=0`，3 个 `GenericParamDescriptor` 全 `0x80`（Type + hasKeyArgument），3 个 `GenericRequirementDescriptor` 全 flags=`0x00000080`（Protocol + hasKeyArgument），**6 = 3 参数 key + 3 见证 key**，与 ABI 定义「NumKeyArguments = key area 的 word 数」逐位吻合。描述符长度 0x40 字节正好在 `0x1009dbe40` 收尾（那里是下一个 OpaqueTypeDescriptor 的 flags `c4 00 02 00`），**不存在第 4/5 个字段**。差异的真正原因在**调用约定**：调用点 `0x100409dec` 只搬 4 word、被调的 opaque 访问器 `0x10040fc44` 也只读 4 word（`ldp x19,x20,[x0]` + `ldp x23,x26,[x0,#0x10]`），这 4 word 是**父上下文 `ReaderCatalogList` 的 key args**（2 元数据 + 2 见证表），不是描述符的 6-word 布局；而 index=1 的 underlying-type-argument 指向的是 `\xff\x09` 元数据访问函数符号引用（→ `0x10040fc44`），runtime 走「accessor function」分支直接把 `arguments` 原样转交，**不按描述符布局索引任何槽位**，故 6 vs 4 不构成越界读 | §2.1：`r425f_desc.py` 逐字节表；`0x100409dec..0x100409e1c`；`0x10040fc64/0x10040fc68` + `0x10040fca4/0x10040fccc` 的下游用途；`/tmp/rt_dl/MetadataLookup.cpp:3071-3100`、`:3279-3330`（`buildDescriptorPath`）、`:3378-3450`（`getMetadata`）、`:3480-3500`（`getWitnessTable`） |
| 2 | `IDView` 的泛型约束是 `Content: View` 还是 `Content: Identifiable` | **`IDView` 的声明是 `<Content: View, ID: Hashable>`**（两者都不是「Content: Identifiable」）。镜像里的判据：`0x10040fd04 bl _$s7SwiftUI6IDViewVMa` 的实参数组 = `[Content 元数据, ID 元数据, Content:View 见证表, ID:Hashable 见证表]`；第 4 个实参来自 `0x10040fcec bl _swift_getAssociatedConformanceWitness(x0=Item.ID, x1=Item, x2=ID 元数据, x3=Hashable/Identifiable 关联) `，即 `Identifiable.ID: Hashable` 的**关联一致性见证**（`protocol Identifiable { associatedtype ID: Hashable }`），与 `Item: Identifiable` 配对。⇒ 补证51 §四-2 提出的「第 3 实参名色不符」担忧**不成立**：第 3 实参就是 `Content: View` 见证表（`x26`，来自 `ldp x23,x26,[x0,#0x10]` 的 [x0+0x18]） | §2.2：`0x10040fcc0..0x10040fd08` 15 条原文 + GOT 绑定名；`r358_binds.json` |
| 3 | `ACt` / `AEt` / `yA2_` 等 substitution 段的逐 token 语义 | 给出 `r393a_mangling.rst` 的原始产生式 + **`t` = tuple / `y`…`G` = bound-generic-type 泛参表 / `A`…= substitution 回引 / `q_`、`qd__` = 依赖泛参（depth 0 idx 1、depth 1 idx 0）/ `Qz` = 第 0 个关联类型 / `Qo_` = 第 0 个 opaque 类型**；并以 descriptor `0x1009dbe00` 的 underlying-type-arg#0（`0x100a796cc`）为一例给出整串 token 表（`ACtGG`、`AEtGG_`、`yA2_GG_SayAUGQo_`、`yA0_..._Qo_`、`yq_AUGGG`、`ySayxG2ID` 等 12 段）。**`A0_` / `A2_` 的数字型 substitution 下标（≥26 区间）的确切数值留下 1 条待验证**（`INDEX ::= '_' / NATURAL '_'`，本机 Swift 版本的 `0_` 编码非法，判为同义位域的版本差异） | §2.3：`r393a_mangling.rst:596-612 / 728-731 / 1087-1090 / 1236-1296 / 75-105`；`r425f_desc.py --sym` 的 58 段分解 |
| 4 | `0x100029b60` 的本地 conformance descriptor 站点 | **全部无条件一致性**。重扫 1127 个调用点：**1091** 个是 GOT-bind 的 `…Mc` 符号；剩下 **22** 个（=补证51 记的 36 站经更宽回落窗口重解后收缩）逐个落到：**15 个本地 descriptor（`adrp+add` 直取）**，`ConformanceFlags` **全部 = `0x00030000`** ⇒ `NumConditionalRequirements = (flags>>8)&0xFF = 0`、`isRetroactive=0`、`isSynthesizedNonUnique=0` ⇒ **全部无条件一致性**；**6 个** `mov x3,xN` 回溯到 GOT 的 SwiftUI `…Mc` 符号（`TupleView:View`、`_EndedGesture:Gesture`、`_BackgroundModifier:ViewModifier`、`NavigationLink:View`），符号名按 `protocol-conformance-context ::= protocol module generic-signature?` 无 generic-signature 段 ⇒ 无条件；**1 个**（`0x10032a64c`，x3 = 所在函数 `0x10032a470` 的入参）**未证实**（需回溯到调用者） | §2.4：`r425f_x2local.py`、`r425f_x2local.out` |
| 5 | `0x10040fc44` 内 16 站 `swift_getWitnessTable` 缺 x2 的站点 | **16 站里有 6 站缺「新鲜的 x2」**（判据收紧为「最近一次 `bl` 之后到本站之间没有任何写 x2」）：`0x10040fd18`、`0x10040fd44`、`0x10040fdb0`、`0x10040fe68`、`0x10041000c`、`0x100410078`；其余 10 站都有显式 `add x2, sp, #imm` 或 `mov x2, xN`。这 6 站的 x0 分别是 GOT 绑定的 `_$sSayxGSksMc`（`Array<τ_0_0>: RandomAccessCollection`）、`_$s7SwiftUI6IDViewVyxq_GAA4ViewAAMc`、`_$s7SwiftUI10LazyVStackVyxGAA4ViewAAMc`、`_$s7SwiftUI10ScrollViewVyxGAA0D0AAMc`、`_$s7SwiftUI9TupleViewVyxGAA0D0AAMc`、`_$s7SwiftUI6VStackVyxGAA4ViewAAMc`，**符号名里都没有 generic-signature 段（无 `_rl` / `Rz` 形），全部是无条件一致性** ⇒ `instantiationArgs` 本就该是 `undef`，与补证51 §2.2 结论一致。补证51 §四-8 记的「1 处缺 x2」是窗口过窄（14 条内看到一个服务于前一次 `bl` 的 `mov x2,x22`）造成的漏计，**本轮更正为 6 处** | §2.5：`r425f_wt16.py`（宽窗口）+ 收紧判据的内联重扫（只看上一个 `bl/b/blr/ret` 之后的写点） |
| 6 | `0x10040fec0 ldr x28,[x23,#8]` 的静态佐证 | **已静态坐实**：`x23` 在 `0x10040fcf0 mov x23,x0` 之后一直到 `0x10040fec0` 未被重写（本轮逐条核过 x23 全部写点在 `0x10040fc68/0x10040fcf0/0x10040fee8`），所以它等于 `0x10040fcec bl _swift_getAssociatedConformanceWitness` 的返回 = **`Item.ID: Hashable` 见证表**；`[x23,#8]` = 见证表第 1 个 requirement 槽（offset 0 放 conformance descriptor，`WitnessTableFirstRequirementOffset=1` 字），`Hashable: Equatable` ⇒ 该槽 = **`Item.ID: Equatable` 见证表**；随后它被当作唯一 instantiation arg 传给 `0x10040fed8 bl swift_getWitnessTable(conformance = GOT 0x100b1cb50 `_$sSayxGSQsSQRzlMc` = `Array<τ_0_0>: Equatable where τ_0_0: Equatable`, type = x25 = `Array<Item.ID>` 元数据)` —— 条件一致性 `Array<Element>: Equatable where Element: Equatable` 正好只吃 1 个 `Equatable` 见证，名色完全对上 | §2.6：`r425a_fc44_ann.txt` 第 153/160-168 行；`r425f_wt16.out` site `0x10040fed8` |
| — | （挂起 lldb 域，只一行） | ① SwiftUI 3 个 opaque descriptor 的 NumParams/NumRequirements 字节；② 闭包上下文内存 dump；③ 10 个真逻辑宿主的 Swift 视图命名 —— 均为 lldb 域，本轮无静态新增 | 见 §四-4 |

> 一句话：**描述符 `0x1009dbe00` 的 3/3/6 读数完全正确（6 = 3 元数据 key + 3 见证 key，描述符长度自洽到 `0x1009dbe40`）；「只读 4 word」不是漏读，而是 index=1 走 `\xff\x09` accessor 分支、runtime 原样转交父上下文的 4 个 key args；`IDView` 是 `<Content: View, ID: Hashable>`（不是 `Content: Identifiable`）；substitution 段按 mangling 语法全解（1 条数字下标数值待验证）；`0x100029b60` 的 22 个非 GOT-bind 站点 21 个判无条件、1 个待回溯；`0x10040fc44` 里 16 站中有 **6 站**缺新鲜 x2（全部无条件一致性）；`ldr x28,[x23,#8]` 静态坐实 = 取 `Hashable` 见证表里的 `Equatable` 基协议见证。**

---

## 二、证据链

### 2.1 条目 1：`0x1009dbe00` 逐字节复核（`r425f_desc.py`）

#### 2.1.1 结构与 ABI 依据

`OpaqueTypeDescriptor` 的布局按 `/tmp/r425f_Metadata.h:3403-3453`（Swift 官方 ABI 头，本轮下载）：

```
class TargetOpaqueTypeDescriptor final
    : public TargetContextDescriptor<Runtime>,
      TrailingGenericContextObjects<TargetOpaqueTypeDescriptor<Runtime>,
                                    TargetGenericContextDescriptorHeader,   // ← 注意：不是 Type 版
                                    RelativeDirectPointer<const char>,
                                    InvertibleProtocolSet> {
  unsigned getNumUnderlyingTypeArguments() const {
    return this->Flags.getKindSpecificFlags();          // flags bits16..31
  }
  const RelativeDirectPointer<const char> &getUnderlyingTypeArgumentMangledName(unsigned i) const;  // 尾部数组
```

即：`Flags(4) | Parent(4) | GenericContextDescriptorHeader(8：NumParams u16, NumRequirements u16, NumKeyArguments u16, Flags u16) | GenericParamDescriptor[NumParams]（每项 1 字节，按 4 字节对齐） | GenericRequirementDescriptor[NumRequirements]（每项 12 字节） | RelativeDirectPointer<const char>[ksf]`。

而 `NumKeyArguments` 的语义在 `/tmp/r425f_GenericContext.h:59-84` 有明文：

> The size of the "key" area of the argument layout, in words. Key arguments include shape classes, generic parameters and conformance requirements which are part of the identity of the context.
> The key area of the argument layout consists of: … a sequence of metadata or metadata pack pointers, in the same order as the parameter descriptors which satisfy hasKeyArgument(); … a sequence of witness table or witness table pack pointers, in the same order as the requirement descriptors which satisfy hasKeyArgument().

⇒ **`NumKeyArguments` 是「派生量」**：= (#hasKeyArgument 的 param) + (#hasKeyArgument 的 requirement)（+ pack length / value 段）。它 **不是**「调用者必须传几个实参」的独立信息。

位域（`/tmp/r380/swift_MetadataValues.h:2214-2260`、`:2318-2387`）：

| 结构 | 位 | 含义 |
|---|---|---|
| `GenericParamDescriptor` | `Value & 0x3F` | `GenericParamKind`（0 = Type） |
| | `0x80` | `hasKeyArgument()` |
| `GenericRequirementFlags` | `Value & 0x1F` | `GenericRequirementKind`（0 = Protocol） |
| | `0x20` | `isPackRequirement()` |
| | `0x80` | `hasKeyArgument()` |
| | `0x100` | `isValueRequirement()` |

#### 2.1.2 逐字节表（`r425f_desc.py 1009dbe00` 输出原文）

```
== OpaqueTypeDescriptor @0x1009dbe00
+0x00 Flags      = 0x000200c4  kind=4(bits0..4) isGeneric=True isUnique=True ksf(bits16..31)=2(=nUnderlyingTypeArgs)
       raw: c4 00 02 00
+0x04 Parent     = 0xfffffbe0 -> 0x1009db9e4  raw: e0 fb ff ff
+0x08 NumParams(GenericContextDescriptorHeader) = 3   raw: 03 00
+0x0a NumRequirements = 3   raw: 03 00
+0x0c NumKeyArguments = 6   raw: 06 00
+0x0e GenericContextDescriptorFlags = 0x0000  raw: 00 00
--- GenericParamDescriptor[3] @0x1009dbe10 (每项 1 byte，数组按 4 字节对齐)
    [0] @0x1009dbe10 byte=0x80 kind=0(Type=0) hasKeyArgument=True
    [1] @0x1009dbe11 byte=0x80 kind=0(Type=0) hasKeyArgument=True
    [2] @0x1009dbe12 byte=0x80 kind=0(Type=0) hasKeyArgument=True
    padding 1 byte(s) @0x1009dbe13 = 00
--- GenericRequirementDescriptor[3] @0x1009dbe14 (每项 12 字节)
    [0] @0x1009dbe14 flags=0x00000080 raw=80 00 00 00 kind=0(Protocol) hasKeyArgument=True isPack=False isValue=False
        Param rel@0x1009dbe18 val=0x9cc4c -> 0x100a78a64 'x'
        Protocol rel@0x1009dbe1c val=0x155b95 -> 0x100b319b1 indirect=True slot=0x100b319b0 bind=['_$ss12IdentifiableMp', 0]
    [1] @0x1009dbe20 flags=0x00000080 raw=80 00 00 00 kind=0(Protocol) hasKeyArgument=True isPack=False isValue=False
        Param rel@0x1009dbe24 val=0x6876a -> 0x100a4458e 'q_'
        Protocol rel@0x1009dbe28 val=0x155bd1 -> 0x100b319f9 indirect=True slot=0x100b319f8 bind=['_$s7SwiftUI4ViewMp', 0]
    [2] @0x1009dbe2c flags=0x00000080 raw=80 00 00 00 kind=0(Protocol) hasKeyArgument=True isPack=False isValue=False
        Param rel@0x1009dbe30 val=0xe5b0 -> 0x1009ea3e0 'qd__'
        Protocol rel@0x1009dbe34 val=0x155bc5 -> 0x100b319f9 indirect=True slot=0x100b319f8 bind=['_$s7SwiftUI4ViewMp', 0]
--- 汇总：参数带 key 的个数=3，requirement 带 key 的个数=3，两者之和=6，头里的 NumKeyArguments=6 -> MATCH
--- 尾部 RelativeDirectPointer<const char> × 2 @0x1009dbe38
    [0] @0x1009dbe38 val=0x9d894 -> 0x100a796cc
    [1] @0x1009dbe3c val=0xa38d4 -> 0x100a7f710
--- 描述符结束地址 = 0x1009dbe40，下一 4 字节 = c4 00 02 00 (下一个 descriptor 的 flags)
```

判定要点（全部为字节事实）：

1. `Flags = 0x000200c4`：`0xc4 & 0x1F = 4` = `ContextDescriptorKind::OpaqueType` ✓；bit7 `0x80` = isGeneric（`isGeneric()` 为真，与后随 header 一致）；bit6 `0x40` = isUnique；`ksf = flags>>16 = 2` = **2 个 underlying type argument**，与尾部 2 个相对指针、与描述符总长 0x40 字节**完全自洽**。
2. 3 个 `GenericParamDescriptor` 字节 = `80 80 80`，第 4 字节 `00` 是对齐填充（ABI 规定数组按 4 字节对齐）——**没有第 4 个参数**。
3. 3 个 requirement 的 flags 都是 `0x00000080`：`kind=0(Protocol)`、`hasKeyArgument=true`、`isPack=false`、`isValue=false`。三个 Param 分别是 `x`（depth0 idx0）、`q_`（depth0 idx1）、`qd__`（depth1 idx0，按 `/tmp/txtr/r393a_mangling.rst:1087-1093` + `:1291-1293`：`'q' GENERIC-PARAM-INDEX`，`INDEX ::= '_'`=0 → `q_`=idx 1；`'d' INDEX INDEX` = depth M+1,idx N → `qd__`=depth 1,idx 0）。三个 Protocol 都是 **indirectable 相对指针**（值最低位 = 1），槽位分别绑定 `_$ss12IdentifiableMp`（`Identifiable`）与 `_$s7SwiftUI4ViewMp`（`View`）。
4. `3 + 3 = 6 = NumKeyArguments` ⇒ 头里的 6 **不是**多出来的字段，而是释义量，逐位吻合。
5. 描述符在 `0x1009dbe40` 收尾，该处 `c4 00 02 00` 正好是下一个 OpaqueTypeDescriptor 的 `Flags`（同形 `0x000200c4`），下一描述符的 header 也是自洽的（`NumParams=1 NumRequirements=1 NumKeyArguments=2`）。⇒ **`0x1009dbe00` 后面没有隐藏的第 3/第 4 个 pointer，也没有多余 2 word。**

**结论（对补证51 §四-3 的直接回答）**：`parse_opaque` 的 nP=3/nR=3/nK=6 **口径无误**；「另有 2 word 未读」这个提法不成立——那 2 word **不是描述符的字段**，而是 key-area 的「第 3 个元数据 + 第 3/第 2 个见证」在**调用者实参数组里的位置**（见下）。

#### 2.1.3 谁是「只读 4 word 的本函数」

`adrp_index.txt` 里对 `0x1009dbe00` 的代码引用**只有 1 处**：`100409e04 add x1, x1, #0xe00`（`adrp x1, 0x1009db000`）。所在函数（`full.asm` 原文 + `r408a_fn.py` 注解）：

```
100409dec:  sub  sp, sp, #0x30
100409df0:  stp  x29, x30, [sp, #0x20]
100409df4:  add  x29, sp, #0x20
100409df8:  ldp  q0, q1, [x1, #0x10]        ; 搬 32 字节 = 4 word（[x1+0x10 .. x1+0x30)）
100409dfc:  stp  q0, q1, [sp]               ; → 栈上 args[0..3]
100409e00:  adrp x1, 0x1009db000
100409e04:  add  x1, x1, #0xe00             ; x1 = 0x1009dbe00（本描述符）
100409e08:  mov  x0, sp                     ; arguments = &args[0]
100409e0c:  mov  w2, #0x1                   ; index = 1
100409e10:  bl   0x100976ed4                ; _swift_getOpaqueTypeConformance2(arguments, descriptor, index)
100409e14:  ldp  x29, x30, [sp, #0x20]
100409e18:  add  sp, sp, #0x30
100409e1c:  ret
```

`swift_getOpaqueTypeConformance2` 的 ABI 见 `/tmp/rt_dl/MetadataLookup.cpp:3114-3131`：`swift_getOpaqueTypeConformanceImpl(const void *const *arguments, const OpaqueTypeDescriptor *descriptor, unsigned index)`，内部用 `MetadataRequest(MetadataState::Complete)` 调 `swift_getOpaqueTypeMetadataImpl`。也就是：**x0=arguments 指针、x1=descriptor、w2=index**，与本函数一模一样。

#### 2.1.4 index=1 指向什么：`\xff\x09` 元数据访问函数符号引用

`r414b_opaque.show_sym` 解出的两个 underlying type argument：

- `[0] 0x100a796cc`（长串，58 段）= `ModifiedContent<…>` 整个 body 类型（补证51 §2.4 的 17 层链）。
- `[1] 0x100a7f710` = **`\xff` + `\x09` + 4 字节相对偏移 → `0x10040fc44`**（`r414b_opaque.sym_at` 输出：`<pad> <sym09 0x10040fc44>`）。

`\x09` 的语义见 `/tmp/txtr/r393a_mangling.rst:102-105`：

```
metadata-access-function ::= '\x09' .{4}  // Reference points directly to metadata access function that can be invoked to produce referenced object
```

⇒ **index=1 不是「一个类型」，而是一个访问器函数指针**（`0x10040fc44`，就是补证51 §2.4 逐条映射的 334 条那个函数）。runtime 在 `swift_getTypeByMangledName` 里遇到该符号引用时，直接调用访问器并把 `arguments` 原样传下去 —— 这一步**不做任何按描述符 key-area 布局的索引**（没有 `getMetadata` / `getWitnessTable` 调用，因为还要解析的只有一个函数地址）。

#### 2.1.5 那 4 个 word 到底是什么：父上下文 `ReaderCatalogList` 的 key args

`0x10040fc44` 入口：

```
10040fc64:  ldp  x19, x20, [x0]        ; x19 = args[0], x20 = args[1]
10040fc68:  ldp  x23, x26, [x0, #0x10] ; x23 = args[2], x26 = args[3]
```

下游用途（`r425a_fc44_ann.txt` 原文）：

| args 槽 | 寄存器 | 用处（原文摘要） | 语义判定 |
|---|---|---|---|
| args[0] | x19 | `10040fca0 mov x1, x19; 10040fca4 bl _$sSaMa` → `Array<x19>` 元数据 | **Item 元数据** |
| args[1] | x20 | `10040fcf4 stp x20, x22, [x29,#-0x80]`（作 `IDView Ma` 的第 1 个 key arg） | **Content 元数据** |
| args[2] | x23 | `10040fcc0 mov x1, x23; 10040fccc bl _swift_getAssociatedTypeWitness(w0=0xff, x1=记表, x2=x19=Item 元数据, x3=Identifiable)` | **Item: Identifiable 见证表** |
| args[3] | x26 | `10040fcf8 stp x26, x0, [x29,#-0x70]`（`IDView Ma` 第 3 个 key arg）→ 之后一路当 `Content: View` 见证传 | **Content: View 见证表** |

顺序 `[Item 元数据, Content 元数据, Item:Identifiable 见证表, Content:View 见证表]` 与补证47 §2.1 已确立的 key-args 顺序一致；也就是 **`ReaderCatalogList` 自己的描述符的 key-area**：

`ReaderCatalogList`（`0x1009db9e4`）：`Flags=0xd1`（kind 17 = Struct）、`Name → "ReaderCatalogList"`、`AccessFunctionPtr(0x0c) → 0x100401edc`、`Fields(0x10) → 0x100aa94ec`（FieldDescriptor：`recordSize=12, numFields=6`，逐字节验证有效），随后 `TargetTypeGenericContextDescriptorHeader`（`/tmp/r425f_Metadata.h:3740-3760`：`InstantiationCache(4) + DefaultInstantiationPattern(4) + Base(8)`），`Base` 落在 `0x1009dba08`：**`NumParams=2, NumRequirements=2, NumKeyArguments=4, Flags=0`**，params `80 80`（2 个 Type+key），reqs 在 `0x1009dba14` / `0x1009dba20`（flags `0x80`；Param `x`、`q_`；Protocol 槽位 `0x100b319b0`=Identifiable、`0x100b319f8`=View），描述符止于 `0x1009dba2c`（下一个 Struct 描述符 flags `0x51`）。

⇒ **调用点搬的 4 word 正好是 `ReaderCatalogList` 的 4 个 key args**（2+2），也正好是 `0x10040fc44` 读的 4 个。

#### 2.1.6 runtime 侧的索引公式（为什么 6 vs 4 不出事）

`/tmp/rt_dl/MetadataLookup.cpp`：

- `:3076` `SubstGenericParametersFromMetadata substitutions(descriptor, arguments);`
- `:3279-3330` `buildDescriptorPath(context)`：自 parent 递归累加，`parentCount = parent->getNumGenericParams()`、`localCount = context->getNumGenericParams()`、`localGenericParams = allGenericParams.slice(parentCount, localCount - parentCount)`。对 `0x1009dbe00`：parent `ReaderCatalogList`(2 params) 贡献 2，opaque 自身 3-2=1 ⇒ `numKeyGenericParameters = 3`。
- `:3413-3450` `getMetadata(depth,index)`：`flatIndex = pathElement.numKeyGenericParamsInParent + numShapeClasses (+ 逐个 hasKeyArgument)`，读 `genericArgs[flatIndex]`。
- `:3480-3500` `getWitnessTable(type,index)`：`return genericArgs[index + numKeyGenericParameters + numShapeClasses];`

也就是说：如果 index=1 的串里有依赖泛参/依赖一致性的类型结构，runtime 会去读 `args[3..5]` 的见证槽 —— 那才是「6 vs 4」会出事的地方。但实测 index=1 的串**只有 `\xff\x09`（函数指针）**，解析器走 accessor 分支，一次 `getWitnessTable` 都不会发；index=0 的串（长类型串）由 `swift_getOpaqueTypeMetadata2` 路径处理，其调用点（补证51 §2.1.3 统计的 14 个站点里本描述符 0 个，`0x100409dec` 只调 conformance2）——**本描述符在本镜像里被引用的唯一代码点是 `0x100409dec`，且只走 index=1**。

#### 2.1.7 判定（条目 1）

1. `parse_opaque` 的 `nP=3 / nR=3 / nK=6` **逐字节正确**，无口径错误。
2. 「另有 2 word 未读」的提法**不成立**：那 2 word 不是描述符字段；描述符自身在 `0x1009dbe40` 处干净收尾（下一个描述符的 flags 恰在该处）。
3. 真实情况是**三层口径不同**：
   - **描述符层**：`NumKeyArguments=6`（3 元数据 + 3 见证）——描述的是「若按描述符布局排布实参，key area 有 6 word」。这是 *defensive* 的声明量，理论上界。
   - **调用层**：`0x100409dec` 只搬 4 word，等于**父上下文** `ReaderCatalogList` 的 key area（2 元数据 + 2 见证）。
   - **被调层**：`0x10040fc44` 只读 4 word，解读正是父上下文的 4 个 key args（§2.1.5 表）。
4. 之所以合法：`index=1` 的 underlying-type-argument 是 `\xff\x09`（访问器函数符号引用），运行时只做「取函数地址 + 原样转发 arguments」，**不使用 `SubstGenericParametersFromMetadata` 的 `getMetadata/getWitnessTable` 索引公式**（那套公式只在解析真正的 mangled 类型串时才跑）。
5. 补证51 §四-3 的两种猜测里：**「descriptor 的 generic param 数组解析口径需要复核」→ 排除（§2.1.2 全字段核过）；「另外 2 word 本函数不用（未读）」→ 方向对但措辞要改：不是「未读」，而是「调用层根本不提供、被调层也不请求」**。


---

### 2.2 条目 2：`IDView` 的泛型约束 = `<Content: View, ID: Hashable>`

#### 2.2.1 关键调用点原文（`r425a_fc44_ann.txt`，vaddr 0x10040fca4..0x10040fd30）

```
10040fca4:  bl  0x100974fd8                     ;; _$sSaMa              ; x24 = Array<Item>.self（x1 = x19 = Item 元数据）
10040fca8:  mov x24, x0
10040fcac:  adrp x25, 0x100b1d000
10040fcb0:  ldr x25, [x25, #0x158]              ;; GOT 0x100b1d158 _$ss12IdentifiableTL   ; Identifiable 的 protocol descriptor
10040fcb4:  adrp x4, 0x100b1c000
10040fcb8:  ldr x4, [x4, #0x4d8]                ;; GOT 0x100b1c4d8 _$s2IDs12IdentifiablePTl  ; Identifiable 的关联类型描述符 "ID"
10040fcbc:  mov w0, #0xff
10040fcc0:  mov x1, x23                         ; x1 = Item: Identifiable 见证表
10040fcc4:  mov x2, x19                         ; x2 = Item 元数据
10040fcc8:  mov x3, x25                         ; x3 = Identifiable protocol
10040fccc:  bl  _swift_getAssociatedTypeWitness ; → x22 = Item.ID 元数据
10040fcd0:  mov x22, x0
10040fcd4:  adrp x4, 0x100b1d000
10040fcd8:  ldr x4, [x4, #0x140]                ;; GOT 0x100b1d140 _$ss12IdentifiableP2IDAB_SHTn ; 关联一致性描述符 "Identifiable.ID : Hashable"
10040fcdc:  mov x0, x23
10040fce0:  mov x1, x19
10040fce4:  mov x2, x22
10040fce8:  mov x3, x25
10040fcec:  bl  _swift_getAssociatedConformanceWitness ; → x23 = Item.ID: Hashable 见证表
10040fcf0:  mov x23, x0
10040fcf4:  stp x20, x22, [x29, #-0x80]         ; keyArgs[0] = Content 元数据, keyArgs[1] = ID(=Item.ID) 元数据
10040fcf8:  stp x26, x0,  [x29, #-0x70]         ; keyArgs[2] = Content: View 见证表, keyArgs[3] = ID: Hashable 见证表
10040fcfc:  sub x1, x29, #0x80
10040fd00:  mov w0, #0xff
10040fd04:  bl  0x100974150                     ;; _$s7SwiftUI6IDViewVMa ; IDView<Content, ID>.self
10040fd08:  mov x19, x0
```

#### 2.2.2 判据链

1. **`IDView Ma` 的实参形态**：`$s7SwiftUI6IDViewVMa` 是泛型类型的 metadata access function，ABI 是 `(MetadataRequest w0, const void *const *args x1)`，`args` 必须是该类型**自身泛型签名**的 key area：先是各 key 参数的元数据，再是各 key 要求的见证表（`/tmp/r425f_GenericContext.h:59-84` 的 key area 定义）。调用点写进去的 4 个 word 是
   `[Content 元数据, Item.ID 元数据, Content: View 见证表, Item.ID: Hashable 见证表]`
   ⇒ IDView 的泛型签名 = **2 个参数（Content、ID）+ 2 个要求（Content: View、ID: Hashable）**。
2. **「ID」这一路是 `Identifiable` 的关联类型**：`0x10040fccc bl _swift_getAssociatedTypeWitness` 的 `x1` 是 args[2]（`Item: Identifiable` 见证表）、`x3` 是 `_$ss12IdentifiableTL`（Identifiable 的 protocol descriptor）、`x4` 是 `_$s2IDs12IdentifiablePTl`（Identifiable 的关联类型描述符 `ID`）⇒ 返回 `Item.ID` 元数据。也就是说 IDView 的第 2 个泛参由 `Item.ID` 实例化，而 `Item` 来自 `ReaderCatalogList<Item: Identifiable, Content: View>`。
3. **第 4 个 key arg 是 `Hashable` 见证表，不是 `Identifiable`**：`0x10040fcec` 的 `x4` 是 GOT `0x100b1d140` 绑定的 `_$ss12IdentifiableP2IDAB_SHTn`（符号自带 `2IDAB` = 「Identifiable 的 ID : Hashable」关联一致性描述符）。若 IDView 声明是 `Content: Identifiable`，第 3 个 key arg 就该是 `Content` 的 Identifiable 见证表；但本函数里**从未**为 `Content` 求过 Identifiable 见证（`Content` 相关的只有 `Content: View`）。
4. **反证**：若 IDView 的约束是 `Content: Identifiable`，则镜像里会出现「为 Content 求 Identifiable 见证」的 `swift_getWitnessTable(…IdentifiableMc, Content 元数据)`；本函数 16 站 `swift_getWitnessTable` 的 x0 逐个列在 §2.5，**没有一处是 `…Identifiable…Mc`**（只有 `_$sSayxGSksMc`、`IDView…AAMc`、`ForEach…R0_rlMc`、`LazyVStack…AAMc`、`ScrollView…AAMc`、`Array: Equatable`、`Optional: Equatable`、`TupleView…AAMc`、`VStack…AAMc`）。
5. **IDView: View 一致性符号**：GOT `0x100b1c0d0` → `_$s7SwiftUI6IDViewVyxq_GAA4ViewAAMc`（在 `0x10040fd44` 被用作 `swift_getWitnessTable` 的 x0）。按 `r393a_mangling.rst:975` 的 `protocol-conformance-context ::= protocol module generic-signature?`，该符号**没有** generic-signature 段 ⇒ `IDView<τ_0_0, τ_0_1>: View` 是**无条件一致性**；类型段 `IDView` + `y x q_ G` 也正好是「2 个泛参」。

#### 2.2.3 判定（条目 2）

- **`IDView` 的声明是 `struct IDView<Content, ID> : View where Content : View, ID : Hashable`**。
- 补证51 §四-2 的疑问（「若 IDView 的声明是 `Content: Identifiable`，则第 3 实参名色不符」）**不成立**：第 3 实参就是 `Content: View` 见证表（`x26` = args[3]），第 4 实参是 `Item.ID: Hashable`（`0x10040fcec` 的返回）。
- 与 SwiftUI 公开接口的形态一致（`IDView` 官方签名即 `Content : View, ID : Hashable`）；本轮**没有**取到 SwiftUI 的 swiftinterface 文本（见 §四-3），上述判定完全建立在镜像内的调用点实参形态与绑定符号之上。

---

### 2.3 条目 3：`ACt` / `AEt` / `yA2_` 等 substitution 段的逐 token 语义

#### 2.3.1 语法依据（`/tmp/txtr/r393a_mangling.rst` 原文行号）

| 行 | 产生式 | 释义 |
|---|---|---|
| 596-612 | `any-generic-type ::= substitution` / `standard-substitutions ::= 'S' KNOWN-TYPE-KIND` | 泛型类型可以是替换或 `S<kind>` 标准替换（`Sa`=Array、`SS`=String…） |
| 728-731 | `bound-generic-type ::= type 'y' (type* '_')* type* retroactive-conformance* 'G'` / `bound-generic-type ::= substitution` | **`y` 开泛参表、`G` 关泛参表**；每层嵌套一对 `y`/`G`；`_` 是类型表分隔符 |
| 796-800 | `type ::= type-list 't'` / `type ::= 'x'` / `type ::= 'q' GENERIC-PARAM-INDEX` | **`t` = tuple**；`x` = depth0 idx0 泛参；`q<GPI>` = 依赖泛参 |
| 829-830 | `type ::= assoc-type-name 'Qz'`（shortcut for `Qyz`） | **`Qz` = 第 0 个关联类型** |
| 798-799 | `type ::= opaque-type-decl-name bound-generic-args 'Qo' INDEX` | **`Qo_` = 该声明上下文里的第 0 个 opaque 类型**（`INDEX '_'` = 0） |
| 1087-1093 | `GENERIC-PARAM-INDEX ::= 'z'`（depth0 idx0）/ `INDEX`（depth0 idx N+1）/ `'d' INDEX INDEX`（depth M+1, idx N）/ `'s'` | `q_` = depth0 idx1；`qd__` = depth1 idx0 |
| 1236-1249 | `substitution ::= 'A' INDEX`（N+26 区）/ `'A' SUBST_IDX* LAST-SUBST-IDX`（N<26 区，`a..z`=0..25，末位大写 `A..Z`=0..25） | `AA`=subst 0、`AC`=2、`AE`=4、`AL`=11、`AU`=20；`AaeB` ≡ 连续三个替换 `[0,4,1]` |
| 1291-1293 | `INDEX ::= '_'`（0）/ `NATURAL '_'`（N+1）；`NATURAL ::= [1-9][0-9]*` | `_` = 数字 0 |
| 75-105 | `symbolic-reference ::= [\x01-\x17] .{4}`；`\x01` 直接 context descriptor、`\x02` 间接（GOT 槽）、`\x09` metadata-access-function | 本串里全部 `\x02 … \x01 … \x09` 的含义 |

#### 2.3.2 一例全解：`0x1009dbe00` 的 underlying-type-arg#0（`0x100a796cc`，长 0x10e 字节）

原始 token 流（`r425f_desc.py --sym` / `r414b_opaque.sym_at`；`<02:0x…>` 表示 `\x02` 间接符号引用，槽位地址已解）：

```
<02:0x100b1aed8>y<02:0x100b1bc68>yAAyAAy<02:0x100b1c158>y<02:0x100b1c3b8>y<02:0x100b1c0b0>yACy<02:0x100b1ba68>_<02:0x100b1c120>AEtGG_<02:0x100b1b3b8>yAAyAAyAE<02:0x100b1b028>G<02:0x100b1ae50>G<02:0x100b1afb0>y<02:0x100b1bea8>yAAy<02:0x100b1bea8>yAAyAAy<02:0x100b1a9e0>yAAy<02:0x100b1a990>y<02:0x100b1c228>ySayxG2ID<02:0x100b1d138>Qz<02:0x100b1c0c8>yq_AUGGG<02:0x100b1b388>y<02:0x100b1ad68>yAAy<02:0x100b1bf70><02:0x100b1b728>y<01:0x1009dbd24>GGGGGG<02:0x100b1abd8>G<02:0x100b1b6f0>yA2_GG_SayAUGQo_<02:0x100b1b6c0>G_AUSgQo_GGtGGALG<02:0x100b1b830>yA0_<02:0x100b1af98>GG_Qo_<02:0x100b1b800>G
```

逐 token 表（节选 12 段，覆盖点名的那几种）：

| # | token（原文） | 语法归约 | 语义 | 归属类型层 |
|---|---|---|---|---|
| 1 | `\x02`→GOT `0x100b1aed8` | `symbolic-reference` 间接 → `_$s7SwiftUI15ModifiedContentVMn` | nominal 类型 `ModifiedContent` 的 descriptor | 最外层 `ModifiedContent<…>` |
| 2 | `y` | `bound-generic-type ::= type 'y' … 'G'` | 开 `ModifiedContent` 的泛参表 | — |
| 3 | `\x02`→`…accessibilityElement8children…FQOMQ` | 间接 → opaque type descriptor 符号 | 第 1 个泛参 = `View.accessibilityElement(children:)` 的 opaque 返回类型（`some View`） | `ModifiedContent` 第 1 参 |
| 4 | `yAAyAAy` | `y` + `AA` + `y` + `AA` + `y` | 连续 3 次「开泛参表 + 替换 0」：`AA` = **substitution index 0**（首个被 mangle 的 nominal 实体 = `ModifiedContent`） | 嵌套泛参的开头 |
| 5 | `AC` | `'A' LAST-SUBST-IDX`（C=2） | **substitution index 2** | — |
| 6 | `ACt` / `AEt` | `substitution` + `'t'` | **`t` = tuple**；`AEt` = 用 substitution 4 那个「类型表」构成的元组（本串里 `Text _ Spacer AEt` → `(Text, Spacer)` 形；`_` 是类型表分隔符） | `HStack<TupleView<…>>` 内层 |
| 7 | `GG` / `GGGGGG` | 关泛参表 | 每个 `G` 闭合一个 `y` | — |
| 8 | `_` | `INDEX ::= '_'` = 0 ／ `type* '_' …` 类型表分隔符 | 视上下文：数字 0 或列表分隔 | — |
| 9 | `SayxG` | `S`+`a`(KNOWN-TYPE-KIND `Array`) + `y` + `x` + `G` | **`Array<τ_0_0>`**（`x` = depth0 idx0 泛参 = `Item`） | `ForEach` 的 `Data` 参 |
| 10 | `2ID` | `identifier ::= NATURAL IDENTIFIER-STRING`（`2` + `"ID"`） | 标识符 `ID`（配合后面的 `Qz` 作 assoc-type-name） | `ForEach` 的 `ID` 参 |
| 11 | `Qz` | `assoc-type-name 'Qz'` | **第 0 个关联类型**（这里 = `Identifiable.ID`，与 §2.2 的 `Item.ID` 一致） | — |
| 12 | `yq_AUGGG` | `y` + `q_` + `AU` + `G G G` | **`IDView<q_, AU>`**：`q_` = `'q'`+`INDEX '_'`(0) → depth0 idx**1** 的依赖泛参；`AU` = substitution **20**（= `Item.ID`）；3 个 `G` 闭合三层 | `ForEach` 的 `Content` 参 = `IDView<Content, Item.ID>` |
| 13 | `Qo_` | `opaque-type-decl-name bound-generic-args 'Qo' INDEX`，`INDEX='_'`=0 | 第 0 个 opaque 类型（`some View` 的 `Qo_` 引用形） | `_PreferenceWritingModifier` 内层 |
| 14 | `yA2_GG_` | `y` + `A2_` + `G G` + `_` | **`A2_` = `'A' INDEX`** 形式：走 `substitution ::= 'A' INDEX`（N+26 区），**下标 ≥ 26**；后缀两个 `G` 关泛参、`_` 分隔 | `_PreferenceActionModifier` 的泛参 |
| 15 | `yA0_` | 同上 | `A0_` 也是 N+26 区 substitution（下标 ≥ 26） | `_InsettableBackgroundShapeModifier` 的泛参 |
| 16 | `\x01`→`0x1009dbd24` | `\x01` 直接 context descriptor | 本地 `ReaderCatalogContentHeightKey`（补证51 §2.4.4 已定名） | `_PreferenceWritingModifier<ReaderCatalogContentHeightKey>` |
| 17 | `\xff` | pad | 对齐填充，无语义（`r393a_mangling.rst:112-115`） | — |

#### 2.3.3 判定（条目 3）

- 补证51 §四-4 悬着的 `ACt` / `AEt` **已解**：`AE` / `AC` 是 substitution 下标 4 / 2，紧跟的 `t` 是 `type ::= type-list 't'`（tuple），所以它们是「用替换表里的类型表构造元组」，不是「A + 类型」。
- 新增解出的两类：`Qo_`（第 0 个 opaque 类型引用，`INDEX '_'`=0）、`Qz`（第 0 个关联类型）、`yq_AUGGG`（`IDView<q_, AU>` = `IDView<Content, Item.ID>`，直接印证 §2.2）、`SayxG`（`Array<Item>`）。
- **1 条留下待验证**：`A0_` / `A2_` 这两个「字母 + 数字 + 下划线」形 substitution 的**确切下标数值**。按现行文档 `INDEX ::= NATURAL '_'`（NATURAL 首位 `[1-9]`）⇒ `0_` 非法，说明本镜像所用 Swift 版本的 `INDEX` 允许 `[0-9]+` 或该形是「`'A'` + 十进制 + `'_'`」的旧编码。两种读法下语义都只是「回引替换表第 ≥26 项」，**不影响任何类型判定**（类型名由 `\x02`/`\x01` 的绑定名序列唯一确定）。列入 §四。

---

### 2.4 条目 4：`0x100029b60` 的本地 conformance descriptor 站点逐个核对（`r425f_x2local.py`）

#### 2.4.1 口径修正：36 站 → 22 站

补证51 §四-7 用 `r425a_x2.py` 得「unknown 14 + mov 21 + got_nobind 1 = 36」；该脚本的 `x3_of()` 只认 `ldr x3,[…]` 与 `mov x3,…` 两种定义，**不认 `adrp+add`（本地地址）**，也不回溯 `mov x3,xN` 的源寄存器。本轮 `r425f_x2local.py`：

- 窗口放宽到 `bl` 前 16 条；
- `resolve(reg)` 额外识别 `adrp xR, page` + `add x3, xR, #imm`（⇒ 本地 descriptor 地址）；
- `mov x3, xN` 时对 `xN` 再跑一遍 `resolve`；
- 识别 GOT（`adrp`+`ldr`）→ `r358_binds.json` 名字。

结果：

```
# 非 got-bind 站点总数 = 22 （x3 来源：local adrp+add / mov 回溯 / GOT 无 bind）
# 全部站点数 = 1127
...
# 汇总: 无条件=15  有条件=0  不可判=7
```

即：36 站里有 **14 站在更宽的回落窗口下被解成 GOT-bind 的 `…Mc` 符号**（它们本来就是 `mov x3,xN` 型，`xN` 来自 `adrp+ldr` GOT），真正还需要逐个看描述的只有 **22 站**。

#### 2.4.2 15 个本地 descriptor 逐站结果：全部无条件一致性

`ConformanceFlags` 位域按 `/tmp/r380/swift_MetadataValues.h:749-773`：`NumConditionalRequirementsMask = 0xFF << 8`（shift 8）、`IsRetroactiveMask = 0x40`、`IsSynthesizedNonUniqueMask = 0x80`、`HasResilientWitnessesMask = 0x10000`、`HasGenericWitnessTableMask = 0x20000`、`TypeMetadataKindMask = 0x7<<3`。读 `desc+12` 的 u32：

| site（`bl 0x100029b60`） | x3 → 描述符地址 | flags | NumConditionalRequirements | isRetroactive | 判 |
|---|---|---|---|---|---|
| 0x10008dfe0 | 0x100989158 | `0x00030000` | **0** | false | 无条件 |
| 0x10008e380 | 0x100989158 | `0x00030000` | 0 | false | 无条件 |
| 0x1000b003c | 0x10098dfa4 | `0x00030000` | 0 | false | 无条件 |
| 0x1000b0ce8 | 0x10098df54 | `0x00030000` | 0 | false | 无条件 |
| 0x1000c0dec | 0x100989158 | `0x00030000` | 0 | false | 无条件 |
| 0x1000c0e9c | 0x100989158 | `0x00030000` | 0 | false | 无条件 |
| 0x1002d4964 | 0x100989158 | `0x00030000` | 0 | false | 无条件 |
| 0x1002d4ccc | 0x100989158 | `0x00030000` | 0 | false | 无条件 |
| 0x1002d6108 | 0x100989158 | `0x00030000` | 0 | false | 无条件 |
| 0x1002f3244 | 0x100989158 | `0x00030000` | 0 | false | 无条件 |
| 0x1002f334c | 0x100989158 | `0x00030000` | 0 | false | 无条件 |
| 0x1002f9d4c | 0x100988f18 | `0x00030000` | 0 | false | 无条件 |
| 0x1003002cc | 0x100989dac | `0x00030000` | 0 | false | 无条件 |
| 0x100300638 | 0x100989dac | `0x00030000` | 0 | false | 无条件 |
| 0x1004157e8 | 0x10098df54 | `0x00030000` | 0 | false | 无条件 |

补充事实：

- 每个本地 descriptor 的 `Protocol` 相对指针分别解到 `0x100b2c589` / `0x100b319f9` / `0x100b2cf99` 三个符号槽（全部是 indirectable，最低位 1），说明这批本地一致性都是「app 内类型 : 某个外部协议」形。
- `flags = 0x00030000` 的位解：`TypeMetadataKind = (0x30000>>3)&7 = 0`（DirectTypeDescriptor）、`NumConditionalRequirements = 0`、`HasResilientWitnesses=1`、`HasGenericWitnessTable=1` —— 也就是「有泛型 witness table 缓存（因此需要用 `swift_getWitnessTable` 去实例化），但**没有任何 conditional requirement**」。
- ⇒ 对 `0x100029b60` 这一族「缓存式 witness 访问器」（把 `x3` 交给 `swift_getWitnessTable`），**本地 15 站的 `instantiationArgs`(x2) 真的是 `undef`**，与补证51 §2.2 的结论一致。

#### 2.4.3 6 个 `mov x3,xN` → GOT 符号（符号名判无条件）

| site | x3 回溯 | GOT 槽 | 绑定符号 | 判 |
|---|---|---|---|---|
| 0x10018767c | `x27` ← `ldr x27,[x27,#0x3c8]` | 0x100b1c3c8 | `_$s7SwiftUI9TupleViewVyxGAA0D0AAMc` | `TupleView<τ_0_0>: View`，符号无 generic-signature 段 ⇒ 无条件 |
| 0x1001f9c68 | `x19` ← `ldr x19,[x19,#0xcf0]` | 0x100b1acf0 | `_$s7SwiftUI13_EndedGestureVyxGAA0D0AAMc` | `_EndedGesture<τ_0_0>: Gesture`，无条件 |
| 0x1002e4868 | `x26` ← `ldr x26,[x26,#0xcf0]` | 0x100b1acf0 | 同上 | 无条件 |
| 0x1002fba1c | `x20` ← `ldr x20,[x20,#0x390]` | 0x100b1b390 | `_$s7SwiftUI19_BackgroundModifierVyxGAA04ViewD0AAMc` | `_BackgroundModifier<τ_0_0>: ViewModifier`，无条件 |
| 0x10032d910 | `x19` ← `ldr x19,[x19,#0xde0]` | 0x100b1ade0 | `_$s7SwiftUI14NavigationLinkVyxq_GAA4ViewAAMc` | `NavigationLink<τ_0_0,τ_0_1>: View`，无条件 |
| 0x1003f771c | `x19` ← `ldr x19,[x19,#0xcf0]` | 0x100b1acf0 | `_$s7SwiftUI13_EndedGestureVyxGAA0D0AAMc` | 无条件 |

判据（`r393a_mangling.rst:975`）：`protocol-conformance-context ::= protocol module generic-signature?` —— **条件一致性**的 mangled 名会在 module 之后多出一段 generic-signature（典型可见 `_rl` / `Rz` 形，例如本函数里就出现的 `_$s7SwiftUI7ForEachVyxq_q0_GAA4ViewA2aER0_rlMc` = 带约束的 `ForEach: View`）。上表 6 个符号的 `…AAMc` / `…A0D0AAMc` 段前**没有**任何 requirement/generic-signature 片段 ⇒ 无条件。

#### 2.4.4 剩 1 站：`0x10032a64c` —— 未证实

- 回溯（`r176_fstarts.json` 给函数起点 `0x10032a470`）：`x24` 的最后一次写点是 `10032a59c mov x24, x3`，即 **x3 就是本函数的入参**；同函数更早的 `10032a564 adrp x24,0x100b7b000 / 10032a568 add x24,x24,#0x410` 与它无关（被 `mov` 覆盖），且 `0x100b7b410` 在文件里是全 0（运行期由 bind/rebase 填），`r358_binds.json` 里该槽无记录。
- 该站在 `0x10032a64c bl 0x100029b60`，x3 = 入参 ⇒ 需要回溯 `0x10032a470` 的调用者才能定值。**时间不足，未做**，列入 §四-1。

#### 2.4.5 判定（条目 4）

- `0x100029b60` 的 1127 个调用点中，**本地 conformance descriptor 站点 15 个，`NumConditionalRequirements` 全为 0 ⇒ 全部无条件一致性**；GOT 符号 6 个（可判）也全部无条件；**1 个未证实**（`0x10032a64c`）。
- 没有任何证据显示存在「带 conditional requirements 的一致性」被喂给这个缓存式助手 ⇒ 补证51 §2.2 的 `x2 = undef` 结论在本地站点上**用 descriptor 字节直接证实**。

---

### 2.5 条目 5：`0x10040fc44` 内 16 站 `swift_getWitnessTable` 的 x2 逐个核对（`r425f_wt16.py`）

```
# 0x10040fc44 体内 bl _swift_getWitnessTable 站点数 = 16
```

| site | x0（conformance descriptor） | 最近一次 `bl` 之后是否写 x2 | 判 |
|---|---|---|---|
| **0x10040fd18** | GOT 0x100b1cb68 `_$sSayxGSksMc`（`Array<τ_0_0>: RandomAccessCollection`） | **NONE**（14 条窗口里看到的 `10040fce4 mov x2,x22` 服务于 `10040fcec` 的那次 `bl`，之后还有 `10040fd04 bl IDView Ma` 破坏 x2） | **无条件一致性 ⇒ undef 合法** |
| **0x10040fd44** | **GOT 0x100b1c0d0 `_$s7SwiftUI6IDViewVyxq_GAA4ViewAAMc`** | **NONE** | **无条件一致性 ⇒ undef 合法** |
| 0x10040fd5c | GOT 0x100b1c230 `_$s7SwiftUI7ForEachVyxq_q0_GAA4ViewA2aER0_rlMc` | `10040fd54 add x2, sp, #0x88` | 有 x2（ForEach 的条件一致性，`_rlMc`，[0x88] = 上一层结果） |
| **0x10040fdb0** | GOT 0x100b1a998 `_$s7SwiftUI10LazyVStackVyxGAA4ViewAAMc` | **NONE**（`10040fd90 mov x2,x0` 在 `10040fd9c bl _$s7SwiftUI7ForEachVMa` 之前，被该 `bl` 之后的调用链破坏） | **无条件一致性 ⇒ undef 合法** |
| 0x10040fdec | `mov x0, x19`（`x19` ← GOT 0x100b1aee0 `_$s7SwiftUI15ModifiedContentVyxq_GAA4ViewA2aERzAA0E8ModifierR_rlMc`） | `10040fde0 add x2, sp, #0x78` | 有 x2（条件一致性） |
| **0x10040fe68** | GOT 0x100b1a9f0 `_$s7SwiftUI10ScrollViewVyxGAA0D0AAMc` | **NONE** | **无条件一致性 ⇒ undef 合法** |
| 0x10040fe84 | `mov x0, x19`（同上 ModifiedContent 条件一致性） | `10040fe78 add x2, sp, #0x68` | 有 x2 |
| 0x10040feb8 | `mov x0, x19`（同上） | `10040feac add x2, sp, #0x58` | 有 x2 |
| 0x10040fed8 | GOT 0x100b1cb50 `_$sSayxGSQsSQRzlMc`（`Array<τ_0_0>: Equatable where τ_0_0: Equatable`） | `10040fed0 add x2, sp, #0x50` | 有 x2（[0x50] = `ldr x28,[x23,#8]`，见 §2.6；条件一致性） |
| 0x10040ff5c | `mov x0, x19` | `10040ff50 add x2, sp, #0x40` | 有 x2 |
| 0x10040ff78 | GOT 0x100b1d938 `_$sxSgSQsSQRzlMc`（`Optional<τ_0_0>: Equatable where τ_0_0: Equatable`） | `10040ff70 add x2, sp, #0x38` | 有 x2（条件一致性） |
| **0x10041000c** | GOT 0x100b1c3c8 `_$s7SwiftUI9TupleViewVyxGAA0D0AAMc` | **NONE** | **无条件一致性 ⇒ undef 合法** |
| **0x100410078** | GOT 0x100b1c160 `_$s7SwiftUI6VStackVyxGAA4ViewAAMc` | **NONE** | **无条件一致性 ⇒ undef 合法** |
| 0x100410094 | `mov x0, x19` | `100410088 add x2, sp, #0x28` | 有 x2 |
| 0x1004100c8 | `mov x0, x19` | `1004100bc add x2, sp, #0x18` | 有 x2 |
| 0x100410158 | `mov x0, x19` | `10041014c add x2, sp, #0x8` | 有 x2 |

收紧判据的重扫输出（只看「上一个 `bl` / `b` / `blr` / `ret` 之后到本站」的写点，内联脚本）：

```
sites 16
0x10040fd18  x2_after_last_call=NONE
0x10040fd44  x2_after_last_call=NONE
0x10040fd5c  x2_after_last_call=0x10040fd54 add x2, sp, #0x88
0x10040fdb0  x2_after_last_call=NONE
0x10040fdec  x2_after_last_call=0x10040fde0 add x2, sp, #0x78
0x10040fe68  x2_after_last_call=NONE
0x10040fe84  x2_after_last_call=0x10040fe78 add x2, sp, #0x68
0x10040feb8  x2_after_last_call=0x10040feac add x2, sp, #0x58
0x10040fed8  x2_after_last_call=0x10040fed0 add x2, sp, #0x50
0x10040ff5c  x2_after_last_call=0x10040ff50 add x2, sp, #0x40
0x10040ff78  x2_after_last_call=0x10040ff70 add x2, sp, #0x38
0x10041000c  x2_after_last_call=NONE
0x100410078  x2_after_last_call=NONE
0x100410094  x2_after_last_call=0x100410088 add x2, sp, #0x28
0x1004100c8  x2_after_last_call=0x1004100bc add x2, sp, #0x18
0x100410158  x2_after_last_call=0x10041014c add x2, sp, #0x8
```

**缺 x2 的 6 站**（`0x10040fd18 / 0x10040fd44 / 0x10040fdb0 / 0x10040fe68 / 0x10041000c / 0x100410078`）：6 个 conformance 符号 `_$sSayxGSksMc`、`_$s7SwiftUI6IDViewVyxq_GAA4ViewAAMc`、`_$s7SwiftUI10LazyVStackVyxGAA4ViewAAMc`、`_$s7SwiftUI10ScrollViewVyxGAA0D0AAMc`、`_$s7SwiftUI9TupleViewVyxGAA0D0AAMc`、`_$s7SwiftUI6VStackVyxGAA4ViewAAMc` 按 `protocol-conformance-context ::= protocol module generic-signature?` **都没有 generic-signature 段**（对比同函数的 `…ForEach…R0_rlMc`、`…ModifiedContent…ViewModifierR_rlMc`、`…SayxGSQsSQRzlMc`、`…xSgSQsSQRzlMc` 四个明显带约束段的符号）⇒ **6 站全部无条件一致性**。

其中 `0x10040fd44` 的原文（代表性一例）：

```
10040fd2c:  mov  w0, #0xff
10040fd30:  bl   0x100974270                     ;; _$s7SwiftUI7ForEachVMa
10040fd34:  mov  x24, x0
10040fd38:  adrp x0, 0x100b1c000
10040fd3c:  ldr  x0, [x0, #0xd0]                 ;; GOT 0x100b1c0d0  _$s7SwiftUI6IDViewVyxq_GAA4ViewAAMc
10040fd40:  mov  x1, x19                         ;; x19 = IDView<Content, Item.ID> 元数据（10040fd08）
10040fd44:  bl   0x100976f64                     ;; _swift_getWitnessTable(conformance, type, x2=未写)
```

判定：`_$s7SwiftUI6IDViewVyxq_GAA4ViewAAMc` 按 `protocol-conformance-context ::= protocol module generic-signature?` 无 generic-signature 段 ⇒ **无条件一致性**。runtime 侧 `/tmp/rt_dl/Metadata.cpp:6447-6491`：`doesNotRequireInstantiation()` 成立时直接返回 witness table pattern，**根本不看 `instantiationArgs`**；IRGen 侧 `/tmp/irgen_dl/GenProto.cpp:1226-1256` 对无 conditional requirements 的一致性发 `llvm::UndefValue`。⇒ **缺 x2 合法，且该站是「无条件一致性」的直接实证**。

与补证51 §四-8 的差别：那一条把「x2 缺失的 1 处」只在 `0x10040fd44` 与 `0x10040fd18` 之间摇摆、并把其余都当成有 x2。本轮逐站复核（收紧判据）后**更正为 6 处缺 x2**：`0x10040fd18`、`0x10040fd44`、`0x10040fdb0`、`0x10040fe68`、`0x10041000c`、`0x100410078`；其余 10 站里 10 站都是 `add x2, sp, #imm`（栈上 instantiation-args 数组），另有 `mov x2, xN` 形（如 `0x10040fd90 mov x2,x0` / `0x10040fe38 mov x2,x0` / `10040ffd8` / `100410058` 这些**服务前一次 `bl`** 的写点不计入本站）。6 站全是无条件一致性，结论与补证51 §2.2 的「非条件一致性 ⇒ IRGen 发 `undef`」一致；但**计数从 1 改成 6**，这是本轮对补证51 的一处更正（见 §三-2）。

判据来源补充：条件一致性的符号形态在本函数内可以直接对照——
- 条件（有 generic-signature 段）：`_$s7SwiftUI7ForEachVyxq_q0_GAA4ViewA2aER0_rlMc`、`_$s7SwiftUI15ModifiedContentVyxq_GAA4ViewA2aERzAA0E8ModifierR_rlMc`、`_$sSayxGSQsSQRzlMc`、`_$sxSgSQsSQRzlMc` —— 这 4 个站点**全部**显式给了 x2；
- 无条件（无 generic-signature 段）：其余 12 个符号 —— 其中 6 站给了 x2（保守冗余，合法），6 站没给（靠 `undef`）。

附加：本函数里还有 2 站走 `bl 0x100029b60`（缓存式助手）：`0x10040fea4 mov x2, x20` / `0x1004100b4 mov x2, x24`，两处 x2 都是显式的 mangled-name 记录（`{u32 offset; u32 len}`），与补证51 §2.2 的入参约定一致。

---

### 2.6 条目 6（可选）：`0x10040fec0 ldr x28,[x23,#8]` 的静态佐证

原文（`r425a_fc44_ann.txt`）：

```
10040fcec:  bl   _swift_getAssociatedConformanceWitness   ; → x0 = Item.ID: Hashable 见证表
10040fcf0:  mov  x23, x0                                  ; x23 = Item.ID: Hashable WT
...（x23 在 0x10040fcf0 之后直到 0x10040fec0 无任何写点；x23 的全部写点：0x10040fc68 ldp / 0x10040fcf0 mov / 0x10040fee8 adrp(后于本指令)）
10040fe54:  bl   0x100974fd8                              ;; _$sSaMa ; x1 = x22(Item.ID 元数据) → x0 = Array<Item.ID> 元数据
10040fe58:  mov  x25, x0                                  ; x25 = Array<Item.ID> 元数据
10040fec0:  ldr  x28, [x23, #0x8]                         ; ← 本条
10040fec4:  str  x28, [sp, #0x50]
10040fec8:  adrp x0, 0x100b1c000
10040fecc:  ldr  x0, [x0, #0xb50]                         ;; GOT 0x100b1cb50 _$sSayxGSQsSQRzlMc
10040fed0:  add  x2, sp, #0x50                            ; instantiationArgs = &args[0] = [x28]
10040fed4:  mov  x1, x25                                  ; type = Array<Item.ID> 元数据
10040fed8:  bl   0x100976f64                              ; _swift_getWitnessTable
```

论证：

1. `x23` = `0x10040fcec` 的返回 = `swift_getAssociatedConformanceWitness(x0=Item:Identifiable WT, x1=Item 元数据, x2=Item.ID 元数据, x3=Identifiable protocol, x4=_$ss12IdentifiableP2IDAB_SHTn)` ⇒ **`Item.ID: Hashable` 见证表**（`Identifiable` 的 `ID` 关联类型要求 `Hashable`，符号名 `…P2IDAB_SH…` 即 `Identifiable.ID : Hashable` 的关联一致性描述符）。
2. Swift 见证表布局：**word 0 = 该一致性的 conformance descriptor 指针**，之后按 requirement 顺序放见证；`WitnessTableFirstRequirementOffset = 1`（即 `[wt+8]` 是第 1 个 requirement 槽）。
3. `protocol Hashable : Equatable` ⇒ `Item.ID: Hashable` 见证表的**第 1 槽**就是 **`Item.ID: Equatable` 见证表**。
4. `0x10040fed8` 要实例化的是 `_$sSayxGSQsSQRzlMc`：`Array<τ_0_0>: Equatable where τ_0_0: Equatable`（mangled 名里的 `SQRz` 段即「Element: Equatable」的条件要求）⇒ 其 instantiation args **恰好 1 个** = `Element: Equatable` 见证表。
5. 名色完全对上 ⇒ `ldr x28,[x23,#8]` = **从 `Hashable` 见证表里取 `Equatable` 基协议见证表**，作为 `Array<Item.ID>: Equatable` 的条件实参。补证51 §四-5 的推断（当时无静态闭环）**本轮闭合**。
6. 同一函数后面 `0x10040ff68/0x10040ff70` 用同一个 `x28`（`str x28,[sp,#0x38]`）去实例化 `_$sxSgSQsSQRzlMc`（`Optional<τ_0_0>: Equatable where τ_0_0: Equatable`）⇒ 二次印证 x28 是 `Equatable` 见证表。

> 附注：`Optional: Equatable` / `Array: Equatable` 这两个确属**条件一致性**，它们的 `instantiationArgs` 都显式给了（`add x2, sp, #…`），与第 5 条「缺 x2 的站是无条件一致性」（§2.5）互为对照 —— 同一函数内两种形态并存，判据自洽。


---

## 三、更正

1. **【补证51 §四-3「`0x1009dbe00` 的 `nP=3/nR=3/nK=6` 与本函数只读 4 word 的差异，可能第 1 条：descriptor 的 generic param 数组解析口径需要复核」→ 排除】**。本轮逐字节复核（§2.1.2）：`Flags=0x000200c4`（kind=4 OpaqueType，ksf=2）、`NumParams=3`、`NumRequirements=3`、`NumKeyArguments=6`、`GenericContextDescriptorFlags=0`、params `80 80 80`(+1 字节 0 填充)、3 条 requirement 全 flags `0x00000080`，`3+3=6` 与 ABI 的派生定义一致；描述符在 `0x1009dbe40` 干净收尾（下一个 opaque descriptor 的 flags 恰在该处，且其 header 也自洽）。**`parse_opaque` 口径正确，不需要修。**
2. **【补证51 §四-8「`0x10040fc44` 内 16 站 `swift_getWitnessTable` 里 x2 缺失的那 1 处（0x10040fd44）…」→ 计数更正为 6 处】**。收紧判据（只看「上一个 `bl/b/blr/ret` 之后」的写点）后，缺 x2 的站是 **`0x10040fd18`、`0x10040fd44`、`0x10040fdb0`、`0x10040fe68`、`0x10041000c`、`0x100410078`** 共 6 处（补证51 的 14 条窗口把服务于前一次 `bl` 的 `mov x2,x22`/`mov x2,x0` 误计成了本站的实参）。6 站的 conformance 符号均无 generic-signature 段 ⇒ **全部无条件一致性**，结论方向不变，**计数更正**。
3. **【补证51 §四-7「本地 36 站（unknown 14 + mov 21 + got_nobind 1）」→ 口径与计数更正为 22 站】**。`r425a_x2.py` 的 `x3_of()` 不认 `adrp+add`（本地地址）与 `mov x3,xN` 的源寄存器。用 `r425f_x2local.py` 重解：**22 站**（15 个本地 descriptor + 6 个 GOT-bind 符号 + 1 个待回溯），**15 个本地 descriptor 的 `ConformanceFlags` 全为 `0x00030000`、`NumConditionalRequirements=0`**。
4. **【补证51 §四-2「`IDView` 的泛型约束到底是 `Content: View` 还是 `Content: Identifiable`…推断依据不足」→ 闭合】**：`IDView` = `<Content: View, ID: Hashable>`（§2.2）。`0x10040fcec` 的 x4 = `_$ss12IdentifiableP2IDAB_SHTn`（`Identifiable.ID : Hashable` 关联一致性描述符）⇒ 第 4 个 key arg 是 `Hashable` 见证，不是 `Identifiable`。
5. **【补证51 §四-4「`ACt` / `AEt` / `yA2_` 等 substitution 段的逐 token 语义未解」→ 基本闭合】**：`ACt` / `AEt` = 「substitution 下标 2 / 4 + `'t'`(tuple)」；新增 `Qo_`、`Qz`、`yq_AUGGG`（`IDView<q_, AU>`）、`SayxG`（`Array<Item>`）等 12 段逐 token 表（§2.3.2）。**`A0_` / `A2_` 的确切下标数值**留 1 条待验证（§四-2）。
6. **【补证51 §四-5「`0x10040fec0 ldr x28,[x23,#8]` 未 lldb 验证」→ 静态闭合】**：`x23` 自 `0x10040fcf0` 起未被重写，等于 `Item.ID: Hashable` 见证表；`[x23,#8]` = 第 1 个 requirement 槽；`Hashable: Equatable` ⇒ 该槽是 `Item.ID: Equatable` 见证表；下游 `swift_getWitnessTable(_$sSayxGSQsSQRzlMc, Array<Item.ID>, [x28])` 名色完全对上（§2.6）。
7. **【补证51 §四-6 挂起三项（SwiftUI descriptor 字节 / 闭包 ctx dump / 10 个宿主视图命名）→ 维持挂起】**，均为 lldb 域，本轮无静态进展。
8. **【口径补充，非更正】**：补证51 §2.1 说「`0xff` 在镜像里 349 处」等统计不受本轮影响；本轮新增的 `0x100409dec`、`0x10040fc44` 内 `mov w0, #0xff`（`0x10040fc9c`、`0x10040fcbc`、`0x10040fd00`、`0x10040fd2c`、`0x10040fef4`、`0x10040ff8c`、`0x100410014`、`0x1004100e0` 等）都在补证51 的统计口径内。

---

## 四、未证实 / 待验证

1. **`0x10032a64c` 处 `bl 0x100029b60` 的 x3 一致性是否有条件**：x3 = 所在函数 `0x10032a470` 的**入参**（`10032a59c mov x24, x3` 之后到本站无再写）。**已排除路径**：① 16 条窗口回溯；② 函数内全回溯（`x24` 最后写点 = `10032a59c`）；③ GOT-bind（`0x100b7b410` 文件内全 0、`r358_binds.json` 无该槽）；④ 本地 descriptor 读（x3 不是本地地址）；⑤ 调用者 `0x10032a28c bl 0x10032a470` 所在函数 `0x10032a110` **全函数无任何写 x3 的指令**，且它自身是由 `0x10033b438 b 0x10032a110`（尾调，在 `0x10033b42c ldp x29,x30` 之后）进入 ⇒ x3 还要再上溯一层（`0x10033b4xx` 所在函数）。**下一步**：从 `0x10033b438` 所属函数再回溯 x3 的定义（预计 2–3 跳内能落到 `adrp+add` 本地地址或 GOT bind），本轮时间不够。
   附：`0x10032a470` 自身内部 `10032a61c..10032a64c` 之间除 `mov x24,x3` 外无 x24 写点，故本站 x3 的最终值完全由该入参决定（不是本函数内部算出来的）。
2. **`A0_` / `A2_` 两个 substitution 的**确切下标数值**（`yA2_GG_SayAUGQo_`、`yA0_`）：按 `/tmp/txtr/r393a_mangling.rst:1291-1293`，`INDEX ::= '_'`(0) 或 `NATURAL '_'`(N+1)，`NATURAL ::= [1-9][0-9]*` ⇒ **`0_` / `2_` 这种「首位 0」的写法在现行文档里非法**，说明本镜像 Swift 版本的 `INDEX` 允许 `[0-9]+`，或 `'A' INDEX` 的分支在旧版本用的是十进制字面量。**已排除路径**：① 文档逐条比对；② 用 `AaeB ≡ A_A4_A0_` 的等价展开验证了字母形（`AA`=0、`AC`=2、`AE`=4、`AL`=11、`AU`=20）在本文档体系内自洽。**下一步**：取本机 Swift 编译器版本对应的 `include/swift/Demangling/Mangling.rst`（比 main 分支旧若干版本）或直接看 `Demangler.cpp` 的 `demangleSubstitution` 实现，确认 `'A'` 后跟数字时的 `INDEX` 编码。**不影响任何类型判定**。
3. **SwiftUI 的 swiftinterface 文本**（用于给 §2.2 的 `IDView` 判定加一条「公开接口」侧证）：本轮尝试 `raw.githubusercontent.com` 取 SwiftUI 的 `.swiftinterface` 未成功（SwiftUI 是闭源 framework，仓库里没有它的 interface 文本；GitHub code search API 无 token 返回 401）。**已排除路径**：① GitHub raw 猜路径；② API 搜索。**下一步**：在有 macOS/Xcode 的环境里看 `SwiftUI.framework/Modules/SwiftUI.swiftmodule/arm64-apple-ios.swiftinterface` 的 `struct IDView`；或用 lldb `image lookup -t SwiftUI.IDView` 读 generic signature。**本条不影响本轮判定**（判定已由镜像内实参形态 + 绑定符号支撑）。
4. **挂起（ldb 域，三项一行）**：① SwiftUI 的 3 个 opaque descriptor（GOT `0x100b1bea8` / `0x100b1bc68` 绑定的 `…FQOMQ` 符号）的 `NumParams/NumRequirements/NumKeyArguments` 字节；② 闭包上下文内存 dump（ctx+0x10..0x30 的 4 个 key args 的真值）；③ 补证50 §四-8 的「10 个真逻辑宿主的 Swift 视图命名」。
5. **`0x10040fc44` 的调用者链**：本轮只用到「`0x100409dec` 把它作为 index=1 的 underlying type argument」这一条关系（`0x1009dbe3c → 0x100a7f710 → \xff\x09 → 0x10040fc44`）。`0x100409dec` 自身又是被谁调的（它读 `[x1+0x10]`，即某个闭包/上下文对象 +0x10），本轮**未回追**。**下一步**：`rg 'bl.*0x100409dec'`，看传入的 x1 是什么结构，从而确认 4 个 key args 的真实来源对象。
6. **`ReaderCatalogList` 的 `NumParams=2` 与 opaque descriptor 的 `NumParams=3`（`x`/`q_`/`qd__`，后者 depth1 idx0）**：本轮只确证两处读数的字节事实与自洽性（§2.1.2 / §2.1.5），**没有**解释「为什么 opaque descriptor 的签名比父类型多 1 个参数（且该参数是 depth 1 idx 0 的 `qd__`）」。**推断（未证实）**：`body` 这一层在 Swift 的 generic signature 模型里带一个函数级泛参，或者 `buildDescriptorPath` 的 `slice(parentCount, localCount-parentCount)` 语义与「depth0 优先」的参数数组序存在版本差异。**下一步**：读 `/tmp/irgen_dl/GenOpaque.cpp`（opaque type descriptor 的 generic signature 发射）与 `IRGenModule::getOrCreateOpaqueTypeDescriptor`。

---

## 五、脚本与产物清单

| 脚本 / 产物 | 用途 | 本轮产出 |
|---|---|---|
| `/tmp/txtr/r425f_desc.py` | 条目 1：`0x1009dbe00`（`OpaqueTypeDescriptor`）逐字节复核（Flags/ksf/Parent/GenericContextDescriptorHeader/`GenericParamDescriptor[]`/`GenericRequirementDescriptor[]`/尾部 underlying-type-arg 数组），带 `--sym` 时调 `r414b_opaque.show_sym` 解两个 underlying 串 | §2.1.2 的表；§2.1.4 的 `\xff\x09→0x10040fc44`；§2.3.2 的 58 段 token 流 |
| `/tmp/txtr/r425f_x2local.py` | 条目 4：扫 `0x100029b60` 全部 1127 调用点，`resolve()` 认 `adrp+add`（本地）/`adrp+ldr`（GOT→`r358_binds`）/`mov x3,xN`（递归解 `xN`）；对本地地址读 `ConformanceFlags`（`desc+12`）并解 `NumConditionalRequirements=(flags>>8)&0xFF`、`isRetroactive`、`isSynthesizedNonUnique`、`HasResilientWitnesses`、`HasGenericWitnessTable`，必要时解尾部 conditional requirements | §2.4：22 站（15 本地全 UNCOND + 6 GOT + 1 待回溯）；`r425f_x2local.out` |
| `/tmp/txtr/r425f_x2local.out` | 上者的落盘输出（含逐站 flags 行） | §2.4.2 / §2.4.3 的表 |
| `/tmp/txtr/r425f_x2_list.txt` | `r425a_x2.py --list` 的输出（1127 行：`site<TAB>kind<TAB>符号/说明`），作为条目 4 的输入底稿 | §2.4.1 的 1091/22 拆分 |
| `/tmp/txtr/r425f_wt16.py` | 条目 5：`0x10040fc44..0x10041017c` 内 `bl 0x100976f64` 的 16 站，解 x0（GOT→bind 名 / `mov x0,xN`）与 x2 是否在 14 条窗口内被写，并打印每站前 6 条原文 | §2.5 的表（宽窗口版本） |
| `/tmp/txtr/r425f_wt16.out` | 上者的落盘输出 | §2.5 引用的原文片段 |
| 内联（命令见正文，可复现） | ① **收紧判据**重扫 16 站（只看上一个 `bl/b/blr/ret` 之后的写点）→ 6 站 NONE；② `0x100409dec` 所在函数的读体（`ldp q0,q1,[x1,#0x10]` + `swift_getOpaqueTypeConformance2`）；③ `ReaderCatalogList` 描述符 `0x1009db9e4` 的 `AccessFunctionPtr`/`Fields`/`TargetTypeGenericContextDescriptorHeader.Base` 定位（用 FieldDescriptor 的 `recordSize=12,numFields=6` 反证 `Fields=0x100aa94ec`）；④ 7 个 `mov x3,xN` 站点的函数内全回溯 + GOT 槽解名；⑤ `x23`/`x25`/`x26` 在 `0x10040fc44` 内的全部写点核对 | §2.1.5、§2.1.6、§2.4.3、§2.5、§2.6 |

**复用未改**：`r423a_asm.py`（`get/idx_of` + `r407c_asm.idx`）、`r414b_opaque.py`（`sym_at` / `show_sym` / `parse_opaque` / `rel_ptr` / `desc_name`）、`r408a_fn.py`（GOT/bind 注解）、`r425a_x2.py`（`--list`）、`r358_binds.json`、`r368_stubmap.json`、`r176_fstarts.json`、`r425a_fc44_ann.txt`（补证51 的 334 条注解，本轮直接引用其行）。

**本轮从网络下载的 ABI 判据（新增，放在 /tmp 而非 /tmp/txtr）**：

| 文件 | 来源 URL | 关键行 | 用途 |
|---|---|---|---|
| `/tmp/r425f_GenericContext.h` | `https://raw.githubusercontent.com/swiftlang/swift/main/include/swift/ABI/GenericContext.h` | `:35-112`（`NumKeyArguments` 语义与 key area 构成）、`:121-263`（`TargetGenericRequirementDescriptor` 布局：Flags/Param/union）、`:490-540`（`TrailingGenericContextObjects` 尾部对象序） | §2.1.1 的 key-area 派生规则；requirement 的 12 字节结构；描述符字段序 |
| `/tmp/r425f_Metadata.h` | `.../include/swift/ABI/Metadata.h` | `:3403-3453`（`TargetOpaqueTypeDescriptor`：`getNumUnderlyingTypeArguments()=ksf`、尾部 `RelativeDirectPointer<const char>[]`）、`:3845-3905`（`TargetTypeGenericContextDescriptorHeader` = InstantiationCache + DefaultInstantiationPattern + Base） | §2.1.1 的描述符布局；§2.1.5 的 `Base` 定位（`0x1009dba08`） |
| `/tmp/r425f_rtMetadata.h`、`/tmp/r425f_rtMetadata.h` 同批的 `r425f_ContextDescriptor.h`/`r425f_TypeContextDescriptor.h`（后两者 404，未用） | — | — | 佐证 `SubstGenericParametersFromMetadata` 不在 runtime `Metadata.h` 里（它在 `MetadataLookup.cpp`/私有头） |

**本轮读过的关键源码/文档行**：`/tmp/rt_dl/MetadataLookup.cpp:3071-3100`（`swift_getOpaqueTypeMetadataImpl`）、`:3114-3131`（`swift_getOpaqueTypeConformanceImpl` 恒用 `MetadataRequest(Complete)`）、`:3279-3330`（`buildDescriptorPath`）、`:3360-3406`（`buildEnvironmentPath`）、`:3413-3450`（`getMetadata` 的 flatIndex 公式）、`:3480-3500`（`getWitnessTable` = `genericArgs[index + numKeyGenericParameters + numShapeClasses]`）；`/tmp/r380/swift_MetadataValues.h:749-773`（`ConformanceFlags`）、`:2214-2260`（`GenericParamDescriptor`）、`:2318-2387`（`GenericRequirementFlags`）；`/tmp/r425f_GenericContext.h:35-112 / 121-263 / 1291-1293`（见上）；`/tmp/r425f_Metadata.h:3403-3453 / 3845-3905`；`/tmp/txtr/r393a_mangling.rst:75-105`（symbolic reference 种类：`\x09` = metadata-access-function）、`:596-660`（`bound-generic-type` / `KNOWN-TYPE-KIND`：`'a'`=Array、`'k'`=RandomAccessCollection）、`:796-800`（`'t'`=tuple、`'x'`、`'q'`）、`:975`（`protocol-conformance-context ::= protocol module generic-signature?`）、`:1087-1093`、`:1236-1296`。

**本轮产出的判定表（供后续轮次直接引用）**：

- `0x1009dbe00` 字段表（§2.1.2）；
- `ReaderCatalogList`（`0x1009db9e4`）字段表（§2.1.5）与它 `NumParams=2/NumRequirements=2/NumKeyArguments=4`；
- `0x10040fc44` 的 4 个 key arg 语义表（§2.1.5）与 16 站 `swift_getWitnessTable` 的 x0/x2 表（§2.5）；
- mangling token 表（§2.3.2，12 段）。

