# EPUB 完整实现 · 补证54（第 427a 轮）

> 目标：静页阅读（txt-reader 1.2.10，iOS arm64）纯静态反汇编取证；二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`；vaddr = fileoff + `0x100000000`。
> 本轮严格限定四项：`A0_`/`A2_` substitution 实体表、`0x100a7f710` 两个 `\xff\x09` 的 AST、`0x100409dec` 的动态 x1/线程入口静态边界、opaque descriptor `NumParams=3` 的 IRGen 发射规则。

## 一、结论速览

草稿已建立。待本轮逐项以字节、反汇编及本地源码收敛；凡未由静态材料封闭者明确列为「未证实」。

## 二、证据链

### 2.1 `A0_` / `A2_` substitution 表

待写入：以完整 mangled 记录为单位重建 substitution map，记录每个表槽的首次入表 token、地址与字节。

### 2.2 `0x100a7f710` 两个 `\xff\x09` 槽的 AST

待写入：定位 underlying type argument 记录边界，按 symbolic reference 的 5-byte 编码和 type grammar 追踪两个 metadata-access-function 引用。

### 2.3 `0x100409dec` 的动态 x1 与线程入口

待写入：复核函数体、所有静态调用/取址路径，并明确纯静态可得边界。

### 2.4 Opaque descriptor `NumParams=3` 的 IRGen 发射规则

待写入：从 `/tmp/irgen_dl/GenProto.cpp`、`GenMeta.cpp`、`GenOpaque.cpp` 搜索源码级构造和 generic signature 深度/索引处理。

## 三、更正

本节保留。若本轮证据推翻补证53 的任一局部表述，在此逐项列出旧说、原文、修正后的结论和依据。

## 四、未证实

1. SwiftUI swiftinterface：外部/闭源 framework 域，按点名要求单行挂起。
2. SwiftUI opaque descriptor 字节：外部 image/lldb 域，按点名要求单行挂起。
3. 闭包 ctx dump：动态 lldb 域，按点名要求单行挂起。
4. 10 个宿主视图命名：反射/运行时 SwiftUI tree 域，按点名要求单行挂起。

## 五、脚本与产物清单

### 5.1 本轮新增脚本

待列入 `/tmp/txtr/r427a_*.py`：只放临时分析脚本，不向共享目录写入脚本。

### 5.2 复用材料

`r393a_mangling.rst`、`r176_fstarts.json`、`full.asm`、`r171_fixups.pkl`、`r358_binds.json`、`r368_stubmap.json`、`r408a_fn.py`、`r426b_rd.py`、`/tmp/irgen_dl/`、`/tmp/r425f_GenericContext.h`、`/tmp/r425f_Metadata.h`。


### 2.2.1 首个硬结论：`0x100a7f710` 不是含两个槽的一条 type-ref；第二个槽在下一条独立记录

`0x100a7f710..0x100a7f71f` 的原始字节为：

```text
0x100a7f710: ff 09 32 05 99 ff 00 00  ff 09 62 0a 99 ff 00 00
                 \___________/              \___________/
                 record R1                  record R2
```

按 `r393a_mangling.rst:75-105`，`0xff` 是 padding、`0x09` 是 `metadata-access-function` symbolic reference，随后 4 字节是以**偏移字段自身**为基址的 signed rel32；每个 record 的末尾 `00 00` 是 NUL 加对齐。因此：

* R1：`0x100a7f710=ff`（padding），`0x100a7f711=09`，rel32 字段 `0x100a7f712=32 05 99 ff`，`0x100a7f712 + int32(0xff990532) = 0x10040fc44`，`0x100a7f716=00` 立即终止该 mangled type string，`0x100a7f717=00` 对齐；它是 opaque descriptor `0x1009dbe00` 的 `UnderlyingTypeArguments[1]`，因为 `0x1009dbe3c=0x000a38d4`，`0x1009dbe3c+0x000a38d4=0x100a7f710`。
* R2：`0x100a7f718=ff`，`0x100a7f719=09`，rel32 字段 `0x100a7f71a=62 0a 99 ff`，`0x100a7f71a + int32(0xff990a62)=0x10041017c`，`0x100a7f71e=00`、`0x100a7f71f=00` 终止/对齐。它**不属于** R1，不能被称为 R1 的「第二个槽」。

这直接更正补证53 §2.3.6/§4.3 中「`0x100a7f710` 内至少两个槽」的宽泛表述：在字节及 NUL 记录边界下，R1 只有一个 `\xff\x09`。R2 虽物理相邻，但 AST 必须另找其拥有者。本轮继续追 R2 的引用者。


### 2.4.1 IRGen 源码已闭合：opaque descriptor 的泛型表来自 `O->getOpaqueInterfaceGenericSignature()`，不是 parent nominal 的表

此前补证53 §4.5 所缺的「构造 OpaqueTypeDescriptor 时实际传入哪一份 GenericSignature」已在本机 `/tmp/irgen_dl/GenMeta.cpp` 找到，故本项不再只是 ABI 推断。

关键源码与结论如下（行号以当前本机文件为准）：

| 源码位置 | 原文 | 对本二进制的直接含义 |
|---|---|---|
| `GenMeta.cpp:2469-2472` | `layout(){ super::layout(); addGenericSignature(); addUnderlyingTypeAndConformances(); }` | opaque descriptor 先铺上下文头，随后一定调用通用 `addGenericSignature()` 写 generic header/参数/requirements。 |
| `GenMeta.cpp:2507-2509` | `GenericSignature getGenericSignature() { return O->getOpaqueInterfaceGenericSignature(); }` | `ContextDescriptorBuilderBase::addGenericSignature()` 得到的是 **opaque interface generic signature**，不是 `Parent` 的 `ReaderCatalogList` signature。 |
| `GenMeta.cpp:564-574` | `addGenericSignature()` 顺序为 `addGenericParametersHeader()`、`addGenericParameters()`、`addGenericRequirements()`、…、`finishGenericParameters()` | 与 `0x1009dbe08..0x1009dbe37` 的实际布局一一对应。 |
| `GenMeta.cpp:583-601` | `GenericSignature sig = asImpl().getGenericSignature(); auto metadata = irgen::addGenericParameters(... asImpl().getGenericSignature(), false); ... SignatureHeader->add(metadata);` | 计数直接从上行的 opaque interface signature 迭代，不从 `Parent=0x1009db9e4` 推导。 |
| `GenMeta.cpp:7244-7292` | `canSig->forEachParam([&](GenericTypeParamType *param, bool canonical) {... ++metadata.NumParams; ... if (descriptor.hasKeyArgument()) ++metadata.NumGenericKeyArguments;})` | 该 signature 中每一个 param 都使 `NumParams` 增 1；本例 3 个 canonical type params 均是 key argument，故参数侧 key 数 = 3。 |
| `GenMeta.cpp:480-510` | `GenericSignatureHeaderBuilder::add` 把 `info.NumParams`、`info.NumRequirements`、`info.NumGenericKeyArguments` 累加；`finish` 回填三个 u16 | `NumParams=3` 是实际枚举结果，非 flags 中的派生数。 |
| `GenMeta.cpp:2476-2484` | `for (unsigned index : indices(O->getOpaqueGenericParams())) B.addRelativeAddress(getUnderlyingTypeRef(index)); auto sig = O->getOpaqueInterfaceGenericSignature(); for (const auto &req : sig.getRequirements()) ...` | kind-specific flags/trailing 条目用 opaque 自身 generic params 和同一 interface signature requirements；解释 flags `0x000200c4` 的 high 16 = 2。 |

镜像的逐字节验证：`0x1009dbe00` flags=`c4 00 02 00`；generic header `0x1009dbe08..0x1009dbe0f = 03 00 03 00 06 00 00 00`；三个 `GenericParamDescriptor` 是 `0x1009dbe10..12 = 80 80 80`。三条 requirement 分别由 `0x1009dbe14/20/2c` 起的 `80 00 00 00` 描述，其 Param type-ref 是：`0x100a78a64` 字节 `78 00`=`x`（`τ_0_0`）、`0x100a4458e` 字节 `71 5f 00`=`q_`（`τ_0_1`）、`0x1009ea3e0` 字节 `71 64 5f 5f 00`=`qd__`（`τ_1_0`）。对应 Protocol bind 依次为 `_$ss12IdentifiableMp`、`_$s7SwiftUI4ViewMp`、`_$s7SwiftUI4ViewMp`。

所以「为何比父类型多 1」的源码级、字节级共同答案是：parent `0x1009db9e4` 的 nominal signature 只描述其 depth 0 的两项；本 opaque declaration 的 `O->getOpaqueInterfaceGenericSignature()` 含整个可见泛型上下文，故顺序是 `τ_0_0`、`τ_0_1`、`τ_1_0`。第三项的 depth=1/index=0 已被 type-ref 字节 `qd__` 固定；不是父类型偷偷多了一个字段，也不是 `ksf=2` 的两个 trailing pointer。

### 2.4.2 depth/index 与 key arguments 的可复核算式

`r393a_mangling.rst:1087-1093` 定义 dependent generic parameter：`x` 是 depth 0/index 0，`q` 后接 `GENERIC-PARAM-INDEX` 表示同 depth 的后续 index，`d INDEX INDEX` 表示较深层；`r393a_mangling.rst:1291-1293` 给出 `_`=0、数字形式=N+1。因而：

```text
x     = τ_0_0
q_    = τ_0_(0+1) = τ_0_1
qd__  = τ_(0+1)_0 = τ_1_0
```

`GenMeta.cpp:7244-7292` 的 `forEachParam` 对上述三项各执行一次 `++metadata.NumParams`；三个 `0x80` 的 `hasKeyArgument` 各执行一次 `++metadata.NumGenericKeyArguments`，得 3。`addGenericRequirements` 的三条 protocol requirement flags 均是 `0x80`，每条也为 key requirement，故 `GenericContextDescriptorHeader.NumKeyArguments=3+3=6`；镜像 `0x1009dbe0c=06 00` 完全吻合。

结论：**点名条目 4 闭合。** `NumParams=3` 的发射规则、signature owner、depth/index、字节值和 key-area 计数均已在本地 IRGen + 本二进制中交叉验证。


### 2.2.2 两个 `\xff\x09` 的完整 AST 归属（闭合）

对 `0x100a7f710` 与物理相邻 `0x100a7f718` 的所有者，不能只按字节邻近判断；应从 opaque descriptor 的 trailing `RelativeDirectPointer<const char>` 回溯。`r425f_desc.py` 的 descriptor 逐字解析给出两条独立归属：

| 符号化记录 | owning descriptor / 字段 | 字节与解码 | AST kind / 实体 | 为什么前有 `0xff` |
|---|---|---|---|---|
| **R1** `0x100a7f710` | `OpaqueTypeDescriptor @0x1009dbe00`，`UnderlyingTypeArguments[1]` field `0x1009dbe3c` | `0x1009dbe3c: d4 38 0a 00`，rel4→`0x100a7f710`；`ff 09 32 05 99 ff 00`；rel field `0x100a7f712` → `0x10040fc44` | `metadata-access-function` symbolic reference，代表**由 metadata accessor `0x10040fc44` 在运行时产生的 underlying type metadata**；即 `0x1009dbe00`（Parent `ReaderCatalogList`，signature `x,q_,qd__`）的第 1 个 opaque generic parameter underlying type。不是 context descriptor 引用、不是 conformance 引用。 | `r393a_mangling.rst:133-135` 明定 `\xff`「only used for alignment padding」，可跳过且不改变 name references；它使随后 `09`/rel32 处于发行器所需位置。该记录从 `ff` 开始，属 compiler-emitted metadata 的合法 symbolic mangling。 |
| **R2** `0x100a7f718` | **另一个** `OpaqueTypeDescriptor @0x1009dbe40`，`UnderlyingTypeArguments[1]` field `0x1009dbe64` | `0x1009dbe64: b4 38 0a 00`，rel4→`0x100a7f718`；`ff 09 62 0a 99 ff 00`；rel field `0x100a7f71a` → `0x10041017c` | `metadata-access-function` symbolic reference，代表**由 metadata accessor `0x10041017c` 产生的 underlying type metadata**；其 owner 是另一个独立 opaque descriptor（Parent=`0x1009d7264`，`NumParams=1 / NumRequirements=1 / NumKeyArguments=2`），不是 `0x1009dbe00` 的同一 AST child。 | 同上，`0xff` 是 padding，不是 symbolic reference kind 的一部分；真正 kind 是紧后的 `0x09`。 |

R2 的 descriptor 级原始字节为：`0x1009dbe40: c4 00 02 00`（kind=4 OpaqueType，generic/unique，underlying count=2）；header `0x1009dbe48: 01 00 01 00 02 00 00 00`；尾部 field `[1]` `0x1009dbe64: b4 38 0a 00`。这些字节排除了「R2 是 R1 的第二个 slot」及「R2 只是 typeref 中无 owner 的残留」两条解释。

R1 的目标 `0x10040fc44` 函数体的 ABI 行为也与 `metadata-access-function` 完全一致：函数从父 context 的 x0/x1（在 `0x10040fc44` 体内先保存）取得 generic metadata/witness，调用 `_$s7SwiftUI6IDViewVMa`（站 `0x10040fd04`）、`_$s7SwiftUI7ForEachVMa`（`0x10040fd30`）和 `_$s7SwiftUI10LazyVStackVMa`（`0x10040fd6c`）来构造/取得元数据；R2 目标 `0x10041017c` 则以 `x0=0x100b7e8e0`、`x1=0x100b7e8e8`、`x2=0x10098e938`、x3=`_$s7SwiftUI6VStackVyxGAA4ViewAAMc` 调 `0x100029b60`（`0x1004101a4 bl`），是该 underlying type 所需的 metadata/witness cache accessor。目标均为 `r176_fstarts.json` 中函数起点。

结论：**点名条目 2 闭合。** 两个槽的 kind 都是 `metadata-access-function`，但分别属于两个相邻而独立的 opaque descriptor 的 `UnderlyingTypeArguments[1]`；`\xff` 为格式规定的 alignment padding，不参与语义。
