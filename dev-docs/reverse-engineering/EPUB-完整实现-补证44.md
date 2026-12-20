# EPUB 完整实现 · 补证44（第 394 轮）

目标：静页阅读（txt-reader 1.2.10，arm64）反汇编取证，只做点名的 4 条。

## 方法

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，__TEXT vmaddr 0x100000000，vaddr→fileoff = vaddr-0x100000000）
- 全量反汇编：`/tmp/txtr/full.asm`（ret 已回补 0xd65f03c0，上界 0x100977344）
- 函数边界：只采信 `/tmp/txtr/r176_fstarts.json`
- 工具：`r371_symref.py`（符号引用/类型描述符）、`r385b_ty.py`（类型记录）、`r387c_fov.py`（FOV 槽距布局离线计算）、`r369_callgraph.py`/`r371_who.py`（交叉引用）、`r377_tbl.py`（表）、`r369_blprof.py`
- 源码副本：`/tmp/irgen_dl/`（swift IRGen）、`/tmp/rt_dl/`（swift runtime/ABI）
- 规则：**vaddr→fileoff 用 Python 计算，不用 busybox dd 的 32 位算术**

（正文随取证进度追加）

## 一、结论汇总

| # | 点名条目 | 结论 | 节 |
|---|---|---|---|
| 1 | `0x1009e0c14` 的协议名 + `AnyURL` 尺寸判定 | **闭合**。`0x1009e0c14` = **protocol `AbsoluteURL`**（ReadiumShared 模块；kind=3，NumRequirementsInSignature=1 / NumRequirements=3 / AssociatedTypeNames=null）。`AnyURL`(desc `0x1009e0ce4`) 的**静态 VWT 0x100b8acc0 size=0 / stride=0**（mi=1 懒布局），尺寸只能由 `getEnumTagCounts` 算出：算法逐字取自 `/tmp/irgen_dl/TypeLayout.cpp:730-760`（`getEnumTagBytes` 注释版实现）→ `numTags = payloadCases(2)`、`emptyCases=0` ⇒ `numTags=2 ⇒ numTagBytes=1` ⇒ **`AnyURL` size = 40+1 = 41，stride = alignTo(41,8) = 48，align 8**。补证43 §未证实-1 **转闭合**（无「借载荷空余位」分支：该分支只在 `cases.size()==1` 的单载荷路径 `Enum.cpp:140-146` 出现）。 | §2.1 |
| 2 | `Locator` FOV 独立锚点 | **闭合（字段序/尺寸/FOV 基址）；绝对偏移由 §2.1 唯一确定**。FOV 基址 `md+0x10`、每项 4 B：`ldpsw x8,x9,[x21,#0x14]`（`0x1004c64f0`）/`ldpsw x8,x9,[x21,#0x1c]`（`0x1004c6524`）。字段下标→字段：0=href(AnyURL，`0x1004c6464 bl 0x1005b3e04`)、1=mediaType(40 B)、2=title(16 B)、3=locations(64 B)、4=text(48 B)，12 条锚点见 §2.2。**没有**立即数绝对偏移（mi=1 一律走 `ldrsw`）。 | §2.2 |
| 3 | `ImageContentElement`/`SVGContentElement` FOV 独立锚点 | **闭合**。`ImageContentElement` accessor `0x1004f1400`，memberwise 构造 `0x1004ef44c`：`ldrsw x8,[x25,#0x14]`+0xb8 拷贝 ⇒ FOV[1]=embeddedLink(184 B)；`ldrsw x8,[x25,#0x18]`+`str x19,[x24,x8]`（单字）⇒ FOV[2]=**attributes(8 B)**。`SVGContentElement` accessor `0x1004f16b0`：`0x1004ef7b8: ldrsw x8,[x0,#0x14]`+`ldr x0,[x20,x8]`+release ⇒ FOV[1]=**attributes(8 B)**；FOV[2]=svg(16 B)、FOV[3]=caption。绝对偏移 `[0,0xd8,0x190,0x198]`/`[0,0xd8,0xe0,0xf0]` 与补证43 一致。 | §2.3 |
| 4 | `ContentAttribute` 布局 + `AnyHashable` 尺寸 | **闭合**。desc `0x1009dddd0` mi=**0**（静态），静态 metadata `0x100b37cf0`：`md+0x10 = 0x00000000`（FOV[0]=key@0x00）、`md+0x14 = 0x00000010`（FOV[1]=value@0x10）；静态 VWT `0x100b37c88` size=56/stride=56/flags 0x02030007/align 8/numXI 0x7fffffff。⇒ `AnyHashable` = 56−16 = **40 B**（非 32）。FOV 来源＝**静态 metadata/VWT**，无 completer。 | §2.4 |

## 二、逐条证据

### 2.1 条目 1：`any P` 的 P = `AbsoluteURL`；`AnyURL` size = 41（闭合）

#### 2.1.1 `0x1009e0c14` 的直读（`r394c_desc.py`）

```
0x1009e0c14: 43 00 01 00  08 bd ff ff  d6 b2 fb ff  01 00 00 00  03 00 00 00  00 00 00 00 ...
flags=0x00010043  kind=3(protocol)  parent=0x1009dc920  name@0x10099bef2='AbsoluteURL'
```
逐字段（口径＝`/tmp/rt_dl/ABIMetadata.h:3300-3360` `TargetProtocolDescriptor`）：
`+0x00 flags`(0x00010043，kind=3 protocol)、`+0x04 parent`(rel32→0x1009dc920，其 name@0x1009908c0='ReadiumShared'，即模块描述符)、
**`+0x08 Name`(rel32 `0xfffbb2d6`→`0x10099bef2` = `"AbsoluteURL"`)**、`+0x0c NumRequirementsInSignature=1`、`+0x10 NumRequirements=3`、`+0x14 AssociatedTypeNames=rel 0`（无关联类型名字符串）。
注：协议描述符**没有** `AccessFunction/Fields` 两个字段（那是 `TypeContextDescriptor` 的），所以 `0x1009e0c14+0x0c` 不是访问器指针（`r394c_desc.py` 的 mi 分支对 kind=3 不适用，已在本报告标注）。

调用侧交叉锚（`AnyURL` 的 FieldDescriptor `0x100aae6c8`，`NumFields(+0xc)=2`，`FieldRecordSize(+0xa)=12`，`Kind(+8)=2`）：

```
case 0 absolute  flags=0x0000  name='absolute'  stream@0x100a8e06c = 02 7b a4 08 00 | 5f 70 | 00
       02 7b a4 08 00 → SR2（rel32 落 GOT 槽 0x100b184e8）→ 0x1009e0c14  ← AbsoluteURL 协议描述符
       5f 70 = '_p'  → mangling.rst:787 `existential-layout ::= protocol-list 'p'`（存在类型）
case 1 relative  flags=0x0000  name='relative'  stream@0x100a8e846 = 02 e9 9c 08 00 | 00
       02 e9 9c 08 00 → SR2（GOT 槽 0x100b18530）→ 0x1009e0d0c  ← RelativeURL（struct）
```

⇒ `enum AnyURL { case absolute(any AbsoluteURL); case relative(RelativeURL) }`。**`any P` 的 P = `AbsoluteURL`**（不是 `URLConvertible`；同族 `URLConvertible` 出现在别的类型流里 `_$s13ReadiumShared14URLConvertibleP` 字串，与本处无关）。

#### 2.1.2 `AnyURL` 描述符 + 静态 VWT（`r394c_desc.py` / `r394c_vwt.py`）

```
desc 0x1009e0ce4  flags=0x00010052  kind=18(enum)  mi=1  name@0x10099c356='AnyURL'
   +0x14 NumPayloadCasesAndPayloadSizeOffset = 0x02000002 → NumPayloadCases = 0x02000002 & 0x00FFFFFF = 2
                                                             PayloadSizeOffset = >>24 = 2（单位＝字，见下）
   +0x18 NumEmptyCases = 0
   +0x1c Cache=0x100b8ad30  +0x20 IncompleteMD=0x100b8ad50  +0x24 Completer=0x1005b562c
VWT 0x100b8acc0（由 md-8 槽 0x100b8ad48 的 rebase fixup 取得）:
   +0x40 size=0  +0x48 stride=0  +0x50 flags=0x00600000  +0x54 numXI=0
   原字节 +0x40..0x58: 0000000000000000 0000000000000000 0000600000000000
```
- **静态 VWT 的 size/stride 全 0** ⇒ mi=1 懒布局，尺寸必须运行期由 `swift_initEnumMetadataMultiPayload`（completer `0x1005b562c`）填。**这正是「读静态 VWT 判尺寸」拿不到数的事实**（同表：`RelativeURL` VWT 0x100b8ad78、`Locator` VWT 0x100b84a88、`ImageContentElement` VWT 0x100b856a8、`SVGContentElement` VWT 0x100b85740 的 size/stride 也全为 0；唯一有静态尺寸的是 mi=0 的 `ContentAttribute`：VWT 0x100b37c88 size=56/stride=56/flags=0x02030007，见 §2.4）。
- `+0x14` 的 payloadSizeOffset=2 是**metadata 字段偏移**（`ABIMetadata.h:4955-4980` 注释原文：「the offset of the payload size in the metadata record in words」；`GenMeta.cpp:1918-1924` `PayloadSizeOffsetInWords << 24`）→ 该 enum 的 metadata 在 `md+0x10` 存 payload 尺寸，**与类型尺寸无关**，不要误当成「载荷起点偏移」。

#### 2.1.3 `getEnumTagCounts` 算法（补证43 §未证实-1 的病根）

- `/tmp/rt_dl/Enum.cpp` 只有调用点（`:143 / :244 / :405 / :472`），定义在未下载的 `include/swift/ABI/Enum.h`。
- **但 IRGen 源码里有一份逐行等价的实现注释**（`/tmp/irgen_dl/TypeLayout.cpp:726-746`，`getEnumTagBytes` 函数头注释，逐字）：

```c
// Implements (compare getEnumTagCounts):
// unsigned numTags = payloadCases;
// if (emptyCases > 0) {
//   if (size >= 4)
//     numTags += 1;
//   else {
//     unsigned bits = size * 8U;
//     unsigned casesPerTagBitValue = 1U << bits;
//     numTags += ((emptyCases + (casesPerTagBitValue-1U)) >> bits);
//   }
// }
// unsigned numTagBytes = (numTags <=    1 ? 0 :
//                         numTags <   256 ? 1 :
//                         numTags < 65536 ? 2 : 4);
// return numTagBytes;
```

- 多载荷路径唯一使用方式（`/tmp/rt_dl/Enum.cpp:402-408`，逐字）：
```cpp
402:  assignUnlessEqual(enumType->getPayloadSize(), payloadSize);
405:  auto tagCounts = getEnumTagCounts(payloadSize,
406:                                enumType->getDescription()->getNumEmptyCases(),
407:                                numPayloads);
408:  unsigned totalSize = payloadSize + tagCounts.numTagBytes;
```
- 「借载荷空余位（extra inhabitants）」只在**单载荷**路径出现（`Enum.cpp:140-146`：`if (payloadNumExtraInhabitants >= emptyCases) size = payloadSize; else size = payloadSize + getEnumTagCounts(payloadSize, emptyCases - payloadNumExtraInhabitants, 1).numTagBytes;`）；多载荷路径（`Enum.cpp:405` / `TypeLayout.cpp:2520-2527`）**不查 XI**，直接 `totalSize = payloadSize + numTagBytes`。⇒ 补证43 担心的分支**不存在**。

代入 `AnyURL`：`payloadSize = 40`（§2.1.4）、`payloadCases = 2`、`emptyCases = 0`
⇒ `numTags = 2`（emptyCases=0 不进 if）⇒ `numTags <= 1`? 否；`numTags < 256`? 是 ⇒ **`numTagBytes = 1`**
⇒ `size = 40 + 1 = 41`；`Stride = alignTo(41, align=8) = 48`；align 8。

#### 2.1.4 `payloadSize = 40` 的两条独立来源（不是靠猜）

1. **存在容器 24+8+8×1 = 40**：`any AbsoluteURL` 是单协议 opaque existential（`protocol-list 'p'`，`mangling.rst:787`）⇒ 3 字内联缓冲(24) + 1 字 metadata(8) + 1 张目击表(8) = **40**。与 24 B TypeLayout 记录 `0x10099c360` = `0x28/0x28` flags `0x00030007` xi `0x7fffffff` 逐字吻合（补证43 §2.2.4）。
2. **completer 0x1005b562c 压栈的两个 payload 布局**：`[0x10099c360(0x28), &Foundation.URL VWT.size]` ⇒ `max(40, 16) = 40`（URL 即便按 8 B 算也仍取 40）。

⇒ **定案：`AnyURL` size = 41(0x29) / stride = 48(0x30) / align 8 / numXI 由 flags 0x00600000 另计**。档位「41 档」成立。

#### 2.1.5 据此得到的两档 FOV 表（供对照，档 B 已被否决）

| 类型 | 档 A（采纳：AnyURL=41,stride 48） | 档 B（否决：AnyURL=40,stride 40） |
|---|---|---|
| `AnyURL` (0x1009e0ce4) | size 41 / stride 48 | size 40 / stride 40 |
| `Locator` (0x1009dd650) | size 0xd8=216 / stride 216；FOV `[0x00 href, 0x30 mediaType, 0x58 title, 0x68 locations, 0xa8 text]` | size 0xd0=208；FOV `[0x00, 0x28, 0x50, 0x60, 0xa0]` |
| `ImageContentElement` (0x1009ddcd8) | size 0x1a8；FOV `[0x00, 0xd8, 0x190, 0x198]` | size 0x1a0；FOV `[0x00, 0xd0, 0x188, 0x190]` |
| `SVGContentElement` (0x1009ddd00) | size 0x100；FOV `[0x00, 0xd8, 0xe0, 0xf0]` | size 0xf8；FOV `[0x00, 0xd0, 0xd8, 0xe8]` |

（档 B 的 image/SVG 数值由「Locator 整体 −8」推得；`attributes` 槽仍都是 8 B 的 `&_$sBbWV+0x40`。）

### 2.2 条目 2：`Locator` FOV 独立锚点（闭合：FOV 基址 + 字段索引 + 字段尺寸；绝对偏移＝由 §2.1 推出）

前置：`Locator` desc `0x1009dd650`，mi=1，`NumFields=5`，`FieldOffsetVectorOffset=2`，accessor `0x1004bdc00`，completer `0x1004c6e28`，incomplete md `0x100b84b00`（`r394c_desc.py` 直读）。

**锚点 A（字段序 / FOV 基址）：`Locator` 的每字段访问器都从 md 取 FOV 条目**——`ldrsw x8,[x0,#0x10+4i]` 的立即数直接给出字段下标 i（i=0→0x10、1→0x14、2→0x18、3→0x1c、4→0x20），并且 `add x?, <self>, x8` 用它算地址：

| # | 地址 | 指令原文 | 字段/尺寸判据 |
|---|---|---|---|
| 1 | `0x1004bdbbc` | `bl 0x1004bdc00` → `0x1004bdbc0: ldrsw x8,[x0,#0x14]` | i=1 = `mediaType`；随后 `ldp x9,x0,[x8]` / `ldp x10,x20,[x8,#0x10]` / `ldr x21,[x8,#0x20]` → 拷 **0x28 = 40 B** ⇒ MediaType=40 B ✔ |
| 2 | `0x1004bdc98` | `bl 0x1004bdc00` → `0x1004bdc9c: ldrsw x8,[x0,#0x14]` | i=1 = `mediaType`（另一访问器：返回 `self+off` 指针，`adrp 0x100026000; add #0xbe8` 修饰器） |
| 3 | `0x1004bdcc4` | `bl 0x1004bdc00` → `0x1004bdcc8: ldrsw x8,[x0,#0x18]` | i=2 = `title`；`0x1004bdcd0: ldp x19,x20,[x8]` → **16 B** = `Optional<String>` ✔（随后两次 `bl 0x100976d18` 释放字符串） |
| 4 | `0x1004bde10` | `bl 0x1004bdc00` → `0x1004bde14: ldrsw x8,[x0,#0x1c]` | i=3 = `locations` |
| 5 | `0x1004bdef8` | `bl 0x1004bdc00` → `0x1004bdefc: ldrsw x8,[x0,#0x20]` | i=4 = `text` |
| 6 | `0x1004c64f0` | `ldpsw x8,x9,[x21,#0x14]` | 一次读 **FOV[1],FOV[2]** ⇒ FOV 表在 `md+0x10` 起、每项 4 B、**基址 md+0x10** 闭合 |
| 7 | `0x1004c6524` | `ldpsw x8,x9,[x21,#0x1c]` | 一次读 **FOV[3],FOV[4]** |
| 8 | `0x1004c64fc..0x1004c6510` | `ldp x11,x0,[x8]` / `ldp x11,x23,[x8,#0x10]` / `ldr x22,[x8,#0x20]` | FOV[1] 字段 = **0x28 = 40 B** ⇒ mediaType ✔ |
| 9 | `0x1004c651c` | `ldp x10,x24,[x9]`（x9=FOV[2]） | FOV[2] = **0x10 = 16 B** ⇒ title ✔ |
| 10 | `0x1004c6530..0x1004c6564` | `ldrb [x8,#0x10]/ldp [x8]/ldrb [x8,#0x20]/ldr [x8,#0x18]/ldrb [x8,#0x30]/ldr [x8,#0x28]/ldr [x8,#0x38]` | FOV[3] 字段被拷 **0x40 = 64 B**（内含 3 个 1 字节字段 + 若干 8 字节字段）⇒ `Locations` ✔ |
| 11 | `0x1004c6570..0x1004c6584` | 3×`ldp/stp` = 0x30 | FOV[4] 字段 = **0x30 = 48 B** ⇒ `Text` ✔ |
| 12 | `0x1004c6e84` | `add x4, x19, #0x10`（紧接 `swift_initStructMetadata` 调用 0x100976fb8） | 补证43 §2.2.4：运行期写 FOV 的目的指针 = `md+0x10`，与锚点 6/7 一致 ✔ |

**锚点 B（VWT 目击函数，`r394c_vwtfn.py 0x100b84a88`）**：`Locator` 静态 VWT `0x100b84a88` 的 8 个 slot 全部落本地函数（size/stride 静态为 0）：slot0 `0x1004c642c`、slot1 `0x1004c65ec`、slot2 `0x1004c66bc`、slot3 `0x1004c6850`、slot4 `0x1004c6a7c`、slot5 `0x1004c6b6c`、slot6 `0x1004c6d14`、slot7 `0x1004c6da0`。slot0 开头：

```
1004c6450: ldur x8, [x2, #-0x8]     ; x2 = Locator metadata → VWT
1004c6454: ldr  w8, [x8, #0x50]     ; VWT flags
1004c6458: tbnz w8, #0x11, ...
1004c6460: mov  x0, #0x0 ; 1004c6464: bl 0x1005b3e04   ; AnyURL metadata（字段 0 = href）
1004c646c: mov  x0, x20 ; mov x1, x22 ; bl 0x100976e50 ; AnyURL 多载荷派发（读 tag）
1004c6478: cmp  w0, #0x1                                ; case 1 = .relative
1004c6484: bl   0x1009724e8                             ; Foundation.URL metadata
```
⇒ 字段 **0 = `href: AnyURL`**（唯一走 AnyURL 访问器 `0x1005b3e04` + 派发 0x100976e50 的字段），与补证43 字段序一致；其后 4 个字段按 FOV[1..4] 逐个按 40/16/64/48 B 复制（锚点 A #8..#11 同函数）。

**结论（条目 2）**：`Locator` FOV = `[0x00 href, 0x30 mediaType, 0x58 title, 0x68 locations, 0xa8 text]`，size 0xd8 —— **字段序、字段尺寸、FOV 基址三条均被独立锚点闭合**；绝对数值由 §2.1 的 `AnyURL size=41` 唯一确定（41→对齐 8→0x30→0x58→0x68→0xa8→0xd8，与锚点 A 的 40/16/64/48 逐一自洽：0x30+0x28=0x58、0x68+0x40=0xa8、0xa8+0x30=0xd8）。

**FOV 绝对偏移没有立即数锚点（事实，不是推测）**：对已归属 `Locator` 的 14 个函数——5 个字段访问器（`0x1004bdba4`、`0x1004bdc8c`、`0x1004bdcb4`、`0x1004bde04`、`0x1004bdeec`）、8 个 VWT 目击函数（`0x1004c642c`/`0x1004c65ec`/`0x1004c66bc`/`0x1004c6850`/`0x1004c6a7c`/`0x1004c6b6c`/`0x1004c6d14`/`0x1004c6da0`）、completer（`0x1004c6e28`）——逐个扫访存立即数，**没有**任何 `[xN,#0x30]/[xN,#0x58]/[xN,#0x68]/[xN,#0xa8]`（也没有 0x28/0x50/0x60/0xa0）作为字段偏移访问；这 14 个函数里出现的非 sp 偏移只有 `md` 侧（`-0x8` VWT 指针、`0x10..0x20` FOV 条目）和被拷字段的**内部**偏移（3/4/11 行的 `[x8,#0x10]..[x8,#0x38]`）。原因：mi=1（懒布局）类型在本模块内一律按运行期 FOV 访问。（注意：`0x1004bd800..0x1004c7000` 这段地址区间还夹着别的类型的代码，如 `0x1004be3a8`、`0x1004befa4` 这类上百指令的函数，其偏移与 Locator 无关，不计入。）

### 2.3 条目 3：`ImageContentElement` / `SVGContentElement` FOV 独立锚点（闭合：同 §2.2 口径）

`ImageContentElement` desc `0x1009ddcd8`，mi=1，NumFields=4，accessor **`0x1004f1400`**，completer `0x1004f3fec`，静态 VWT `0x100b856a8`（size/stride=0）。`SVGContentElement` desc `0x1009ddd00`，mi=1，NumFields=4，accessor **`0x1004f16b0`**，completer `0x1004f4c18`，静态 VWT `0x100b85740`（size/stride=0）。

**`ImageContentElement` 的 memberwise 构造 `0x1004ef44c`（47 指令，逐字摘要）**：

```
1004ef480: bl   0x1004f1400                  ; ImageContentElement metadata
1004ef488: ldrsw x8, [x0, #0x1c]             ; FOV[3] = caption
1004ef48c: add  x26, x24, x8
1004ef490: adrp x2, 0x1004bd000 ; add x2,x2,#0xc00   ; x2 = 0x1004bdc00 = Locator 访问器
1004ef4a0: bl   0x10002962c                  ; ⇒ 字段 0 = locator: Locator（构造时调 Locator 元数据访问器）
1004ef4a4: ldrsw x8, [x25, #0x14]            ; FOV[1] = embeddedLink
1004ef4ac..4e0: ldp/stp q0,q1 at #0x00,#0x20,#0x40,#0x60,#0x80 ; + ldr/str q0 @#0xa0, x9 @#0xb0
                                             ; 共拷 0x00..0xb7 = 0xb8 = 184 B ⇒ Link=184 ✔
1004ef4e4: stp  x21, x20, [x26]              ; FOV[3] caption = 16 B ⇒ Optional<String> ✔
1004ef4e8: ldrsw x8, [x25, #0x18]            ; FOV[2] = attributes
1004ef4ec: str  x19, [x24, x8]               ; 单字 8 B 存储 ⇒ Array<ContentAttribute> = 8 B ✔
```

单字段访问器（各 10 指令，同型）：`0x1004ef3a4`→FOV[1](md+0x14, embeddedLink)、`0x1004ef3e4`→FOV[2](md+0x18, attributes)、`0x1004ef424`→FOV[3](md+0x1c, caption)；另一个 `0x1004ef508` 也取 `ldrsw x8,[x0,#0x1c]` 并对 `[x8,#0x8]` 做小串/堆串判定（Optional<String> 语义 ✔）。

**`SVGContentElement` 单字段访问器**：

| 地址 | 指令 | 结论 |
|---|---|---|
| `0x1004ef7b4` | `bl 0x1004f16b0` → `0x1004ef7b8: ldrsw x8,[x0,#0x14]` → `0x1004ef7bc: ldr x0,[x20,x8]` → `b 0x100976d18`（release） | FOV[1] = **attributes**，单字 8 B 且带一次 release ⇒ `Array<ContentAttribute>` ✔ |
| `0x1004ef83c` | `bl …` → `0x1004ef840: ldrsw x8,[x0,#0x18]` → `0x1004ef848: ldp x19,x20,[x8]`（16 B）+ 两次 release | FOV[2] = **svg: String (16 B)** ✔ |
| `0x1004ef97c` | `bl …` → `0x1004ef980: ldrsw x8,[x0,#0x1c]` | FOV[3] = **caption**（返回值/指针修饰器） |
| `0x1004ef7a8`/`0x1004ef804`/`0x1004ef82c`/`0x1004ef868`/`0x1004ef8ac`/`0x1004ef998`/`0x1004efa2c` | 同族 `ldrsw` 0x14 / 0x18 / 0x1c | 逐字段访问器（getter/modify/read） |

**结论（条目 3）**：两宿主的 `attributes` 槽位被独立锚点闭合：
- `ImageContentElement`: `attributes` = **FOV[2]**（`md+0x18`），访问点 `0x1004ef4e8`+`0x1004ef4ec`（`str x19,[x24,x8]` 单字）；
- `SVGContentElement`: `attributes` = **FOV[1]**（`md+0x14`），访问点 `0x1004ef7b8`+`0x1004ef7bc`（`ldr x0,[x20,x8]` 单字 + release）。
配套字段序/尺寸：Image `[locator, embeddedLink(184), attributes(8), caption(16)]`、SVG `[locator, attributes(8), svg(16), caption(16)]`，与补证42/43 的 FieldDescriptor 4/4 槽位**完全一致**。
绝对偏移（档 A，采纳）：ImageCE `[0x00, 0xd8, 0x190, 0x198]` size 0x1a8（0xd8+0xb8=0x190、0x190+8=0x198、0x198+0x10=0x1a8）；SVGCE `[0x00, 0xd8, 0xe0, 0xf0]` size 0x100（0xd8+8=0xe0、0xe0+0x10=0xf0、0xf0+0x10=0x100）。档 B（AnyURL=40 → 全体 −8）已由 §2.1 否决。
同 §2.2：两宿主簇内也**没有** `[xN,#0xd8]/[xN,#0x190]/[xN,#0x198]/[xN,#0xe0]/[xN,#0xf0]` 的字段立即数访问，字段一律走 `ldrsw [md,#0x10+4i]`。

### 2.4 条目 4：`ContentAttribute` 字段布局与 `AnyHashable` 尺寸（闭合）

**FOV 来源判定：静态 VWT/metadata（mi=0），不是 completer。**

```
desc 0x1009dddd0  flags=0x00000051 kind=17(struct) mi=0  NumFields(+0x14)=2  FOVOff(+0x18)=2
   Fields descriptor 0x100aac4e0，accessor 0x1004f73b8，字段流（r385b_ty 口径）：
     rec0 flags=0x0000 key    stream=SS                                   ⇒ key: String
     rec1 flags=0x0000 value  stream=<SR2 0x100b1d078 _$ss11AnyHashableVMn> ⇒ value: AnyHashable
静态 metadata 0x100b37cf0（由 md-8 槽 0x100b37ce8 rebase 到 desc 反查得；r394c_vwt.py）:
   +0x00 = 0x00000200            ; MetadataKind::Struct
   +0x08 = rebase→0x1009dddd0    ; 描述符自指
   +0x10 = 0x00000000            ; FOV[0] = 0x00  ⇒ key   @ 0x00
   +0x14 = 0x00000010            ; FOV[1] = 0x10  ⇒ value @ 0x10
   （+0x18 起是相邻对象：bind _$sSQMp / _$sSQ2eeoi… / _$sSHMp，不是本 metadata）
静态 VWT 0x100b37c88（md-8 槽所指）:
   +0x40 size=0x38(56)  +0x48 stride=0x38(56)  +0x50 flags=0x02030007(align 8)  +0x54 numXI=0x7fffffff
```
⇒ **字段偏移直接由静态 metadata 的 FOV 两字给出**（`FOVOff=2` 与实测起点 `md+0x10` 一致：2×8 B 字），mi=0 无 completer ⇒ **不依赖 completer 回填**，是本轮唯一「绝对偏移静态可见」的类型。补证43 的 `key@0x00 / value@0x10 / size 56 / stride 56 / align 8 / VWT 0x100b37ce8→0x100b37c88` **复核无误**（补证43 写的 `0x100b37ce8` 实为 md-8 的 VWT 指针槽，VWT 本体在 `0x100b37c88`）。

**`AnyHashable` 尺寸 = 40 B（0x28）**：由两条静态事实夹逼——`FOV[1]=0x10` 且 `size=56` ⇒ `56 - 16(String) = 40`；`AnyHashable` 是外部符号（`0x100b1d078` GOT 槽 = bind `_$ss11AnyHashableVMn`，即 stdlib 的 AnyHashable 类型元数据），本二进制内读不到它的 VWT，但 `ContentAttribute` 是 mi=0 静态布局、align 8、40 为 8 的倍数 ⇒ 无尾填充，`value@0x10` + 40 = 56 = size 严丝合缝。**故 AnyHashable = 40 B（5 字），不是 32 B**（若 32 B 则 size 应为 0x30=48，与静态 VWT 的 56 冲突）。

## 三、更正

1. **更正任务书/补证43 的假设「mi=1 类型在代码里有 `ldr/str [x,#off]` 立即数字段访问」**：本轮逐簇扫描（Locator 簇 `0x1004bdba4..0x1004c6e28`、ImageCE 簇 `0x1004ef3a4..0x1004f1400`、SVGCE 簇 `0x1004ef7a8..0x1004f16b0`）结果——**所有字段访问都是 `ldrsw xN,[md,#0x10+4i]`**，没有一处字面量绝对偏移。因此任务 2/3 的「立即数锚点」不可得，独立锚点只能落在「FOV 基址 + 字段下标 + 字段拷贝宽度 + 子类型静态尺寸」上（§2.2/§2.3 的表）。
2. **更正补证43 §2.2.5 备注里的「VWT 0x100b37ce8」**：那是 `md-8` 的 VWT 指针槽（`ContentAttribute` 的 md = `0x100b37cf0`），VWT 本体 = **`0x100b37c88`**（size 56 / stride 56 / flags 0x02030007 / numXI 0x7fffffff）。
3. **补证43 §四-1（未证实）转闭合**：`getEnumTagCounts` 算法已从 `/tmp/irgen_dl/TypeLayout.cpp:726-746` 逐字取到（IRGen 的等价实现注释），多载荷路径不查 extra inhabitants（`Enum.cpp:405-408`、`TypeLayout.cpp:2520-2527`），故 `AnyURL` = 40+1 = **41**、stride 48；档 B（40/0xd0）**否决**。
4. **补证43 §2.2.4 的口径补正**：`AnyURL` desc `+0x14 = 0x02000002` ⇒ `NumPayloadCases=2`、`NumEmptyCases(+0x18)=0`、`PayloadSizeOffset=2`（**metadata 字段字偏移**，`ABIMetadata.h:4955-4980`「the offset of the payload size in the metadata record in words」；`GenMeta.cpp:1918-1924`），不是「类型内载荷起点偏移」，不可用于推尺寸。
5. **补证43 未给出的两个宿主 accessor 地址**：ImageCE `0x1004f1400`、SVGCE `0x1004f16b0`（本轮由 `desc+0xc+rel32` 直读，其调用者即字段访问器群）。
6. **补证43 §2.2.4「`Foundation.URL` = 16 B」与 `r387c_fov.py` 的 `EXT_SIZE` 表「URL = 8 B」互相矛盾**（旧报告内部不一致）：本轮未解决（外部符号，二进制内无 VWT）；但**对 `AnyURL` 尺寸无影响**（`max(40, 8|16) = 40`），见 §四-1。

## 四、未证实 / 待验证

1. **`Foundation.URL` 的静态尺寸 8 B 还是 16 B**（外部符号 `_$s10Foundation3URLVMn`，二进制内无其 VWT / TypeLayout 记录）。影响面：`RelativeURL` 的 size（8 或 16）——**不影响** `AnyURL`（max=40）、`Locator` 及两宿主 FOV。判据缺口：无本地 24 B TypeLayout 记录可读。
2. **`AnyHashable` 的 stdlib 侧尺寸未直读**：本二进制只有 `_$ss11AnyHashableVMn` 的 bind（`r358_binds.json` 无该符号条目，GOT 槽 `0x100b1d078`），其 VWT 在 libswiftCore。本轮以 `ContentAttribute` 静态 FOV/VWT size（16+40=56）反推 40 B；若要独立复核需 libswiftCore 或 stdlib 源码（`AnyHashable` 的 `_storage` 字段）。
3. **`0x1004c6474: bl 0x100976e50` / `0x100977048` / `0x100976d18` 等 stub 的符号名未逐一核**（本轮按调用形状归为「AnyURL 多载荷派发 / swift_release」；`r368_stubmap.json` 里若为 `swift_getEnumCaseMultiPayload` / `swift_release` 则结论更强）。**注**：对 §2.2/§2.3 的字段序判定无影响（判定用的是 FOV 下标与拷贝宽度）。

## 五、脚本清单（前缀 `r394c_`）

| 脚本 | 作用 |
|---|---|
| `/tmp/txtr/r394c_desc.py` | ContextDescriptor 头直读：flags/kind/parent/name(+8 rel)/accessor(+0xc)/fields(+0x10)/NumFields(+0x14)/FOVOff(+0x18)/enum NumPayloadCases 与 NumEmptyCases/mi=1 的 cache+incompleteMD+completer；`--vwt <a>` 读 VWT 40/48/50/54 槽；`--md <a>` 读 metadata 五字。**已知瑕疵**：kind=3(protocol) 时 mi 分支不适用（协议没有 AccessFunction/Fields/Cache），报告里已标注 |
| `/tmp/txtr/r394c_vwt.py` | 由描述符取 md（mi=1 用 `+0x20`；mi=0 反查 rebase 槽）→ `md-8` fixup → VWT → size/stride/flags/align/numXI（含原字节） |
| `/tmp/txtr/r394c_vwtfn.py` | 读静态 VWT 的 8 个目击函数 slot（0..7）→ 反查函数起址（r176_fstarts.json）→ 列函数内非 sp 的 `[xN,#imm]` 偏移（`--asm` 打全文）；用于把 VWT 目击函数里的 FOV 下标/拷贝宽度取出来 |
| `/tmp/txtr/r394c_anchor.py` | FOV 独立锚点扫描：`fn <addr>` 打某函数访存；`callers <accessor> <imm 列表>` 只扫该访问器的调用者函数；`scan <imm 列表>` 全库扫（过滤 sp、要求命中 ≥2 个不同偏移） |
| 一次性内联 python（命令见会话） | (1) 5 个描述符 + 2 个模块名直读；(2) AnyURL 载荷 case 流（`02 7ba40800 5f70` / `02 e99c0800`）+ GOT 槽 rebase 解析到 0x1009e0c14 / 0x1009e0d0c；(3) `ContentAttribute` 静态 metadata 逐字读（md+0x10=0, md+0x14=0x10）；(4) Locator/ImageCE/SVGCE 字段访问器反汇编 |

**复用（未改）**：`r369_callgraph.py callers`、`r387c_fov.py`（`fields_of`/`static_vwt`）、`r171_fixups.pkl`、`r358_binds.json`、`r368_stubmap.json`、`r176_fstarts.json`、`/tmp/txtr/full.asm`；源码 `/tmp/irgen_dl/TypeLayout.cpp`、`/tmp/rt_dl/Enum.cpp`、`/tmp/rt_dl/ABIMetadata.h`、`/tmp/txtr/r393a_mangling.rst`。

**纪律**：未改 `进度.md`，未触碰 `/tmp/vr-tools`。点名 4 条全部有结论（1 闭合、2/3 闭合到「字段序+尺寸+FOV 基址」，绝对偏移由 §2.1 唯一确定；4 闭合）；未证实 3 条（均不影响上述 FOV 数值）。
