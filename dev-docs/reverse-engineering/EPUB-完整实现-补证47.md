# EPUB 完整实现 · 补证47（第 404 轮 B 支）

目标：静页阅读（txt-reader 1.2.10，arm64）反汇编取证，**只做点名的 4 条**（来自补证46 §四 未证实 1/4/5 + §2.1）：

1（主攻 · 未证实-1）`ReaderCatalogList`（desc `0x1009db9e4`，泛型 struct，flags `0xd1`）的 `Item` / `Content` **实际泛型实参** + FOV 数值 —— 逐站点解 14 个 `bl 0x100401edc` 前的 4 word key-args 数组；
2（次攻 · 未证实-5）`0xd1` 的 `0x80` 位**权威名字**（本地源码副本 `ContextDescriptorFlags` 定义）；
3（次攻 · 未证实-4）`row` 类型 mangled `q_xc` 的完整 demangle 复核；
4（一行判定）§四-2（Date/UUID/Optional<Date> 外部 ABI）、§四-3（AnyHashable=40B 本地无源码）= 外部 ABI / 本地无 stdlib 源码，不深挖。

素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，vmaddr 基 `0x100000000`，vaddr→fileoff = vaddr−0x100000000）、`/tmp/txtr/full.asm`、`r176_fstarts.json`（函数边界唯一可信源）、`r368_stubmap.json`、`r358_binds.json`、`r171_fixups.pkl`、`cstring_addr.txt` / `fieldmd.txt` / `js_strings.txt` / `adrp_index.txt` / `r156_chain.json` / `r393a_mangling.rst`；本地源码 `/tmp/irgen_dl`、`/tmp/rt_dl`、`/tmp/r380`（+ `/tmp/swift_src`）。本轮新脚本前缀 **`r404b_`**，全部落 `/tmp/txtr/`。

**一句话**：① **14 个 `bl 0x100401edc` 站点全部是「转发」——没有一个站点用具体类型构造 key-args**：8 个从入参寄存器转发（`x1..x6`）、6 个从泛型上下文 `x20+0x10..0x28` 读取转发；并且「构造点」在本二进制里**根本不存在**（访问器 14 引用已穷举、InstantiationCache `0x100b7dbb8` 无代码引用、无专用 mangled 名串、`ReaderCatalogList: View` 是**泛型一致性**、自然调用者 `ReaderCatalogPanel` / `ReaderCatalogItemRow` 的访问器 **0 调用**）⇒ 该类型在本 binary 内**未被具体实例化**。于是改从**约束面**夹逼：本镜像 `Identifiable` 一致性**只有 3 个**（`ReaderScrollTextItem` `id: String`、`ReaderPageRenderData` `id: String`、`ReaderSearchPresentation` `id: UUID`）⇒ `Item` 只能落在这 3 个里 ⇒ **FOV 只剩 2 档**（`Optional<String>`=16 B 已由静态 FOV 实证 ⇒ `0x108` 档；`Optional<UUID>`=17 B（外部 ABI）⇒ `0x110` 档），两档数值见 §2.1.6；② `0x80` 位**权威名 = `isGeneric`**（`/tmp/r380/swift_MetadataValues.h:1872-1874`，`/tmp/swift_src/MetadataValues.h` md5 同）；③ `q_xc` = **`(Item) -> Content`**（rst `:704` `function-signature 'c'` + `:743` **result 在前、params 在后** + `:797/:798` + `:1087-1091` + `:1291`）⇒ 补证46 的强推断**升为闭合**；④ 一行判定。

---

## 一、结论汇总表

| # | 点名条目 | 结论（闭合度） | 关键判据 | 节 |
|---|---|---|---|---|
| 1 | `ReaderCatalogList` 的 `Item`/`Content` 实际泛型实参 + FOV 数值 | **半闭合（结构侧闭合，取值侧只剩 2 档）**：<br>· **ABI 定序闭合**：key-args 4 word 顺序 = `[Item 元数据, Content 元数据, Item:Identifiable 见证表, Content:View 见证表]`（completer `0x100400cd8/0x100400cfc` 实证：`ldr x1,[x0,#0x20]`=Item 见证、`ldr x2,[x0,#0x10]`=Item 元数据）；<br>· **14/14 站点闭合**（全转发，无一站点构造具体 metadata）；<br>· **「无具体实例化」闭合**（穷举 14 引用 + 缓存无代码引用 + 无专用 mangled 串 + 泛型一致性 `flags=0x30000` + Panel/ItemRow 访问器 0 调用）；<br>· **`Item` 候选闭合**：本镜像 `Identifiable` 一致性仅 3 个 —— `ReaderScrollTextItem`(id:String)、`ReaderPageRenderData`(id:String)、`ReaderSearchPresentation`(id:UUID)；<br>· **FOV 收到 2 档**：档 A（Item.ID=String，实测 `Optional<String>`=**16 B**）→ FOV `[0x00,0x08,0x18,0xe0,0xe8,0xf8]` size/stride **0x108**；档 B（Item.ID=UUID，`Optional<UUID>`=17 B 外部 ABI）→ FOV `[0x00,0x08,0x20,0xe8,0xf0,0x100]` size/stride **0x110** | `Metadata.cpp:810/823` `_swift_getGenericMetadata(request, arguments, description)`；14 站点反汇编；`__swift5_proto` 枚举 1872 项；`Certification` FOV 实证 | §2.1 |
| 2 | `0xd1` 的 `0x80` 位权威名字 | **闭合**：`0x80` = **`isGeneric`** —— `ContextDescriptorFlags::isGeneric()` = `(Value & 0x80u) != 0`，`withGeneric()` 写 `0x80u`。**file:line `/tmp/r380/swift_MetadataValues.h:1872-1874`（定义）/`:1898-1901`（构造）**；同文件 `/tmp/swift_src/MetadataValues.h` 与之 md5 完全相同（`108cbf30d7b27726824a1ab3e632ade2`，各 3061 行） | 源码原文 | §2.2 |
| 3 | `q_xc` 完整 demangle | **闭合（文档级）**：`(Item) -> Content` —— `q_` = `'q' GENERIC-PARAM-INDEX`，`INDEX '_'`=0 ⇒ depth 0、idx 0+1=**1**=（第 2 参）**Content**；`x` = 泛参 depth 0 idx **0** = **Item**；`function-signature ::= result-type params-type …`（**结果在前**）⇒ 结果=`q_`=Content、参数=`x`=Item、`c`=函数类型(escaping)。本机无 `swift-demangle`（`/usr/local/bin/swift` 仅 SwiftPM，无 `demangle` 子命令）⇒ 无实机 demangle | `r393a_mangling.rst:704 / :743 / :797 / :798 / :1087-1091 / :1291` | §2.3 |
| 4 | §四-2（Date/UUID/Optional<Date> 外部 ABI）、§四-3（AnyHashable=40 B 本地无源码） | **一行判定**：外部 ABI / 本地无 stdlib 源码，不深挖。（本轮仅新增一条与之相关的**本地实证**：`Optional<String>`=16 B，反证 `Optional<T>` **不是一律 +1**，见 §2.1.6 与 §三-3） | — | §2.4 |

---

## 二、逐条证据

### 2.1 条目 1（主攻）：14 个 `bl 0x100401edc` 站点的 key-args 装载

#### 2.1.0 先把 ABI 定死：`swift_getGenericMetadata` 的参数形状

`/tmp/rt_dl/Metadata.cpp:810-830`（原文）：

```cpp
SWIFT_CC(swift)
static MetadataResponse
_swift_getGenericMetadata(MetadataRequest request, const void *const *arguments,
                          const TypeContextDescriptor *description) {
  auto &cache = getCache(*description);
  assert(description->getFullGenericContextHeader().Base.NumKeyArguments ==
         cache.SigLayout.sizeInWords());
  auto key = MetadataCacheKey(cache.SigLayout, arguments);
  auto result = cache.getOrInsert(key, request, description, arguments);
  return result.second;
}

MetadataResponse
swift::swift_getGenericMetadata(MetadataRequest request,
                                const void *const *arguments,
                                const TypeContextDescriptor *description) { ... }
```

- `x0` = `request`（`MetadataRequest` = 单 `size_t` 的 FlagSet，`/tmp/r380/swift_MetadataValues.h:2572`；`State_bit=0/State_width=8`、`NonBlocking_bit=8` ⇒ 站点处 `mov x0,#0x0` = **非阻塞 + State=0**，即「拿元数据，不管状态」）。
- `x1` = `arguments` = **指向 key-args 数组的指针**（`NumKeyArguments` 个 word；本例 `NumKeyArguments=4`）。
- `x2` = `description`（本类型 desc）。

因此 accessor 是纯 thunk（补证46 §2.1.2 已录）：

```
100401edc: adrp x2, 0x1009db000
100401ee0: add  x2, x2, #0x9e4        ; x2 = desc 0x1009db9e4
100401ee4: b    0x100976e80           ; = swift_getGenericMetadata
```
⇒ **调用点只需准备 `x0=0`、`x1=数组指针`**，`x2` 由 thunk 自填。这与 14 个站点「`mov x0,#0x0` + `add/sub x1, …` + `bl`」的形态完全一致。

#### 2.1.1 key-args 4 word 的**语义顺序**：`[Item md, Content md, Item:Identifiable WT, Content:View WT]`

CompletionFn `0x100400cb8`（补证46 §2.1.4 已录，本轮复审机器码原文）：

```
100400cdc: ldr  x1, [x0, #0x20]        ; x1 = keyargs[2]
100400ce0: ldr  x2, [x0, #0x10]        ; x2 = keyargs[0]
100400ce4: … x3 = [0x100b1d158] = _$ss12IdentifiableTL
100400ce8: … x4 = [0x100b1c4d8] = _$s2IDs12IdentifiablePTl
100400cf8: mov  w0, #0xff              ; request = 0xff（State=Complete）
100400cfc: bl   0x100976e38            ; _swift_getAssociatedTypeWitness(request,witness,conformingType,protocol,assocType)
```

`_swift_getAssociatedTypeWitness` 的 ABI（`Metadata.cpp` 同名导出函数 / 补证46 判据）= `(x0=request, x1=witness table, x2=conforming type, x3=protocol, x4=associated type desc)`。因此：

- **`keyargs[0]` = `Item` 的元数据**（`x2`）
- **`keyargs[2]` = `Item: Identifiable` 的**见证表**（`x1`）
- 由 desc 的泛型头（补证46 §2.1.4 逐字节解出）`NumParams=2, NumRequirements=2, NumKeyArguments=4` + `req0 param="x"(0x100a78a64) : Identifiable`、`req1 param="q_"(0x100a4458e) : View`：

```
keyargs[0] = Item.md
keyargs[1] = Content.md
keyargs[2] = Item 的 Identifiable 见证表
keyargs[3] = Content 的 View 见证表
```

（**布局规则**：`TargetGenericContextDescriptorHeader` 的 key args = 先按**参数序**放「有 key 位的参数」，再按**需求序**放「带 `0x80`=hasKeyArgument 标记的需求」的见证/类型；`/tmp/r380/swift_MetadataValues.h:2318-2390`（`GenericRequirementFlags` `0x80`=hasKeyArgument）与补证46 §2.1.4 的 `48/3c` 两条需求 flags 均为 `0x80` 对得上。4 = 2 + 2。）

**这一条把「key-args 每个 word 是什么」定死**，随后每个站点的 4 个 word 都能按位置读成 `Item md / Content md / Item WT / Content WT`。

#### 2.1.2 14 站点逐个读：**全部是转发**（无一站点构造具体 metadata）

判据工具：`r404b_sites.py 100401edc 46 3`（流式扫 full.asm，取每站点前 46 条 + 后 3 条）→ `/tmp/txtr/r404b_sites.txt`（689 行，14 站点）；站点所在函数用 `r404b_where.py`（只信 `r176_fstarts.json`）。

| # | 站点 | 所在函数（fstart） | 4 word 数组位置 | 4 个 word 的来源（逐条指到指令） | 判定 |
|---|---|---|---|---|---|
| 1 | `0x1003ad60c` | `0x1003ad5b0` | `x19+0x420`（`add x1,x19,#0x420`） | `str x1,[x19,#0x420]` / `str x2,[+#0x428]` / `str x3,[+#0x430]` / `str x4,[+#0x438]`（`0x1003ad5ec-0x1003ad600`） | **入参寄存器 x1..x4 转发** |
| 2 | `0x1003aeaa8` | `0x1003ae900` | `[x29,#-0x80]` | `stp x3,x4,[x29,#-0xc0]`、`stur x2,[x29,#-0xc8]`（prologue 0x1003ae920-924）；`ldp x9,x10,[x29,#-0xc8]`、`ldur x8,[x29,#-0xb8]`、`ldur x22,[x8,#-0x100]`（0x1003aea90-0x1003aea74，`x22 = [x29-0x108] = 入参 x1`）；`stp x22,x9,[x29,#-0x80]` + `stp x10,x8,[x29,#-0x70]` | **入参 x1..x4 转发** |
| 3 | `0x1003aef20` | `0x1003aee78` | `[x29,#-0x90]` | prologue `mov x20,x5; mov x21,x4; mov x22,x3; mov x23,x2`（0x1003aeea0-0x1003aeeac）；`stp x23,x22,[x29,#-0x90]`、`stp x21,x20,[x29,#-0x80]`（0x1003aef00/0x1003aef0c） | **入参 x2..x5 转发** |
| 4 | `0x1003afd44` | `0x1003afcf8` | `[x29,#-0x80]` | `stp x1,x2,[x29,#-0x80]`（0x1003afd24）、`stp x3,x4,[x29,#-0x70]`（0x1003afd30） | **入参 x1..x4 转发** |
| 5 | `0x1003b0124` | `0x1003affc0` | `[x29,#-0x70]` | prologue `mov x26,x5; mov x23,x4; mov x19,x3; mov x20,x2`（0x1003affe0-0x1003b0010）；`mov x25,x21` 且 `mov x21,x19`（0x1003b0050/0x1003b00a4）⇒ `x25=入参 x3`；`stp x20,x25,[x29,#-0x70]`、`stp x23,x26,[x29,#-0x60]`（0x1003b0110/0x1003b0114） | **入参 x2..x5 转发** |
| 6 | `0x1003b0264` | `0x1003b0234` | `sp+0x10` | `stp x2,x3,[sp,#0x10]`、`stp x4,x5,[sp,#0x20]`（0x1003b0254/0x1003b0258）+ `add x1,sp,#0x10` | **入参 x2..x5 转发** |
| 7 | `0x1003b030c` | `0x1003b02e8` | `sp+0x10` | `stp x3,x4,[sp,#0x10]`、`stp x5,x6,[sp,#0x20]`（0x1003b02fc/0x1003b0300） | **入参 x3..x6 转发** |
| 8 | `0x1003b0424` | `0x1003b0360` | `[x29,#-0x70]` | prologue `mov x27,x5; mov x21,x4; mov x28,x3; mov x22,x2`（0x1003b0380-0x1003b038c）；`stp x22,x28,[x29,#-0x70]`、`stp x21,x27,[x29,#-0x60]`（0x1003b0414/0x1003b0418） | **入参 x2..x5 转发** |
| 9 | `0x10040a404` | `0x10040a3d0` | `sp` | `ldp x21,x22,[x20,#0x10]`、`ldp x23,x24,[x20,#0x20]`、`stp x21,x22,[sp]`、`stp x23,x24,[sp,#0x10]`（0x10040a3ec-0x10040a3f8） | **泛型上下文 `x20+0x10..0x28` 读取** |
| 10 | `0x10040a534` | `0x10040a4f8` | `sp` | `ldp x22,x23,[x20,#0x10]`、`ldp x24,x25,[x20,#0x20]`、`stp` 到 `[sp]/[sp,#0x10]`（0x10040a51c-0x10040a528） | 同上 |
| 11 | `0x10040a5b4` | `0x10040a580` | `sp+0x40` | `ldp q0,q1,[x20,#0x10]`、`stp q1,q0,[sp]`、`stp q0,q1,[sp,#0x40]`（0x10040a5a0-0x10040a5a8；注意 q0/q1 对调后再对调，等价于 4 word 原序） | 同上 |
| 12 | `0x10040a728` | `0x10040a6f4` | `sp` | `ldp x19,x21,[x20,#0x10]`、`ldp x22,x23,[x20,#0x20]`、`stp` 到 `[sp]/[sp,#0x10]`（0x10040a710-0x10040a71c） | 同上 |
| 13 | `0x10040a8b0` | `0x10040a87c` | `sp+0x20` | `ldp q0,q1,[x20,#0x10]`、`stp q1,q0,[sp]`、`stp q0,q1,[sp,#0x20]`（0x10040a89c-0x10040a8a4） | 同上 |
| 14 | `0x10040a9f8` | `0x10040a9b8` | `sp+0x10` | `ldp x22,x23,[x20,#0x10]`、`ldp x24,x25,[x20,#0x20]`、`stp x1,x22,[sp,#0x8]`、`stp x23,x24,[sp,#0x18]`、`str x25,[sp,#0x28]`（0x10040a9dc-0x10040a9f0）⇒ 数组 = `[x22,x23,x24,x25]` | 同上 |

**站点 1–8 = `bl 0x100401edc` 的调用者自己是「非特化泛型实现」**（Swift 会把泛型类型的 key args 作为**额外尾部寄存器参数**传进未特化实现），**站点 9–14 = 从 `x20`（Swift 的 `swiftself`）指向的泛型上下文/闭包上下文里读 `+0x10..+0x28` 四个 word**。逐站点**没有任何一处**出现 `bl <某类型 Ma>` 或 GOT 元数据装载来「造」这 4 个 word ⇒ **14/14 全部是「转发器」**。

**顺带把「闭包上下文」钉住（站点 9–14 的 `x20` 是什么）**：`ReaderCatalogList.body` 实现 `0x1003acbb0` 在 `0x1003ad25c` 取闭包函数指针（`adrp x3,0x10040a000; add x3,x3,#0x3a4` = `0x10040a3a4`，即站点 9 所属的**闭包 thunk**），`0x1003ad268: add x4, x19, #0xc0` 作为**闭包上下文**，然后 `bl 0x1009741b0`（`stubmap`: `$s7SwiftUI6VStackV9alignment7spacing7contentACyxGAA19HorizontalAlignmentV_12CoreGraphics7CGFloatVSgxyXEtcfC` = `VStack.init(alignment:spacing:content:)`）。而 `0x1003ad250: stp q0,q1,[x19,#0xd0]` 正是把 4 个 key-args word **写进 `ctx+0x10`（= x19+0xc0+0x10）**，且其来源是 `ldr d0,[x19,#0x68]` + `ldr x8,[x19,#0x60]`（`0x1003ad240-0x1003ad244`）+ `ldr q1,[x19,#0xb0]`（`0x1003ad24c`）——这些槽是 `0x1003acc9c/0x1003accb0/0x1003accb8` 存进去的、来自 body 自身的入参 key args。⇒ **`x20+0x10..0x28` = 4 个 key-args word，与 ABI 顺序一致**（闭环）。

#### 2.1.3 「构造点不存在」的四重闭合（为什么 Item/Content 取不到具体类型）

把 `0x100401edc` 的**全部**引用面穷举 + 所有可能「绕过 thunk」的路径逐一否定：

| 可能路径 | 扫描结果 | 命令/判据 |
|---|---|---|
| ① `bl 0x100401edc` | **14 处**（上表，全转发） | `rg -c '0x100401edc' full.asm` = 14，且 14 全是 `bl`（`rg … \| rg -v 'bl\t'` 为空） |
| ② 其它形式引用 accessor（`b`、adrp+add 取址、8B 指针） | **0** | `rg -n '0x100401edc'` 去 `bl` 后为空；`adrp_index.txt` 无该值；`r404b_refs.py` 8B 指针 0 |
| ③ 直接调 `swift_getGenericMetadata`（0x100976e80） | **4 处**：`0x1002f8980`（b，另一泛型类型的 accessor）、`0x1002fb290`（bl，3-word 转发 thunk `0x1002fb274`）、`0x100401ee4`（本类型 thunk）、`0x10093a8b4`（b，第三个泛型 accessor） | `rg -n '0x100976e80' full.asm` = 4 |
| ④ 走 InstantiationCache（编译器内联 fast-path 会读 `desc+0x1c` 指向的 `0x100b7dbb8`） | 该地址的引用只有 `desc+0x1c` 自身（`0x1009dba00`）与 `0x100b7dbb8` 自身（数据自指），**无任何代码引用** | `r404b_refs.py 0x100b7dbb8`；`adrp_index.txt` 无命中 |
| ⑤ 用 mangled 名运行期取元数据（`swift_getTypeByMangledName*`） | 全镜像 `17ReaderCatalogList` 命中 **1 处**，只到 `0x10098d470`（desc 自己的 mangled name，补证46 §2.1.1）；**无专用（bound-generic）mangled 名串** | `D.find(b'ReaderCatalogList')` = 1 命中 `0x10098d470` |
| ⑥ 静态专用化 metadata 记录 | 全镜像 **0 处** 8B 指针指向 desc；4B rel32 共 **7 处**（已核对全是 typeref/一致性/`__swift5_types`，见 2.1.5） | `r404b_refs.py 0x1009db9e4` |
| ⑦ 自然调用方是否真的在用 | **`ReaderCatalogPanel`（0x1009dbd48）访问器 `0x10040e504`：0 调用**；**`ReaderCatalogItemRow`（0x1009db9c8）访问器 `0x100400ca0`：0 调用**；对照 `ReaderBookmarkList` 访问器 `0x1003ffe08` 5 调用、`ReaderSearchPresentation` 访问器 `0x1003d7460` 39 调用 + 4 处 adrp 取址 | `r404b_usecount.py`（见输出） |
| ⑧ 一致性是不是泛型的 | `ReaderCatalogList: View` 一致性 = `0x10098df54`（`__swift5_proto` 第 557 项，`proto→0x100b319f9`=`_$s7SwiftUI4ViewMp`），`flags=0x30000`（`hasGenericWitnessTable` 位在）⇒ **泛型一致性**，见证表运行期由 `swift_getGenericWitnessTable` 现例化 | `r404b_proto.py` 第 369 行 |

⇒ **结论（闭合）**：`ReaderCatalogList<Item, Content>` 在本 binary 的 `__text` 里**没有任何具体实例化点**；它的 14 处访问器调用全部是「泛型实现内部转发」。它的**自然宿主** `ReaderCatalogPanel` / `ReaderCatalogItemRow` 的元数据访问器**零调用**（连同 `ReaderChapterProgress` `0x10040071c`、`ReaderScrollTextList` `0x100408b80`、`SavedMarksList` `0x1002f8978` 也都是 0 调用）⇒ 这一族 `ReaderCatalog*` 属于**本版本未被接线（dead）的代码**。因此 `Item`/`Content` 的**具体类型在二进制里不存在**（不是「没找到」而是「没有」）。

#### 2.1.4 `Item` 的候选集合（从约束面夹逼）：本镜像只有 3 个 `Identifiable` 一致性

既然代码侧取不到，就从**协议约束**侧夹逼。`Identifiable` 协议描述 = `0x100b319b0`（`_$ss12IdentifiableMp`；desc 里需求 Type 字段写作 `0x100b319b1`，即 **RelativeIndirectablePointer 的 bit0=1** 形态）。

工具：`r404b_conform.py 0x100b319b0`（全镜像 4B rel32 扫，含 bit0 置 1）+ `r404b_proto.py`（`__swift5_proto` `0x100ac33d8` 共 **1872** 项逐项解 `Protocol/TypeRef/Flags`）。

- `__swift5_proto` 中 `proto=0x100b319b1` 的条目**恰好 3 条**：

```
513 0x100ac3bdc conf=0x10098c160 proto=0x100b319b1 type=0x1009db814 "ReaderScrollTextItem"   wtp=0x10098c168 flags=0x30000
528 0x100ac3c18 conf=0x10098c520 proto=0x100b319b1 type=0x1009db6b8 "ReaderPageRenderData"    wtp=0x10098c528 flags=0x30000
529 0x100ac3c1c conf=0x10098c820 proto=0x100b319b1 type=0x1009db8d4 "ReaderSearchPresentation" wtp=0x10098c828 flags=0x30000
```

- `r404b_conform.py` 的 8 个 rel32→`Identifiable` 命中中，另 5 个（`0x1009db9a8 / 0x1009dba1c / 0x1009dbde8 / 0x1009dbe1c / 0x100a79f70`）是**泛型需求记录**的 Type 字段（属于泛型签名，不是一致性），已逐一排除。

三者的 `id` 字段（`r400a_struct.py rec`，裸 C 串名）：

```
desc 0x1009db814 ReaderScrollTextItem   flags=0x51 mi=0 6 fields
  [0] id (@0x100a97384) typeref@0x1009ea5de stream=SS                    ← String
  [1] blockIndex   Si   | [2] startOffset Si | [3] endOffset Si
  [4] blockType    <SR1 0x1009d90fc ?> | [5] suppressFirstLineIndent Sb

desc 0x1009db6b8 ReaderPageRenderData  flags=0x51 mi=0 12 fields
  [0] id (@0x100a97384) typeref@0x1009ea5de stream=SS                    ← String
  [2] text SS | [4] title SS | [5] pageTextRange <_NSRange>Sg | [6]/[7] CGSize
  [9]/[10] Bool | [11] [PageRange]?

desc 0x1009db8d4 ReaderSearchPresentation flags=0x10051 mi=1 2 fields
  [0] id (@0x100a97384) typeref@0x1009eaae4 stream=<SR2 _$s10Foundation4UUIDVMn>   ← UUID
  [1] query (@0x100a97743) SS
```

⇒ **`Item` ∈ { `ReaderScrollTextItem`（id: String）、`ReaderPageRenderData`（id: String）、`ReaderSearchPresentation`（id: UUID） }**（外部类型如 `Foundation.UUID` 等若要作 `Item` 还须自带 `Identifiable` 一致性；本 binary 内没有第 4 个）。

**⚠️ 注意**（避免误配）：`ReaderCatalogPanel`（5 字段：`blocks: [TextBlock]`、`currentBlockIndex: Int`、`settings: ReaderSettings`、`maximumListHeight: CGFloat`、`onSelect: (TextBlock) -> ()`）字段形状与 `ReaderCatalogList` 高度对位，但 **`TextBlock` 不在 `Identifiable` 一致性清单里**（`r404b_proto.txt` 里 `TextBlock` 只有 4 条一致性：`0x100b27621 / 0x100b27631 / 0x100b27641 / 0x100b27599`，都不是 Identifiable），所以 **`Item ≠ TextBlock`**；若该族真被接线，Panel 需要先做 `TextBlock → Item` 的映射（例如按 `blockIndex/startOffset/endOffset` 造 `ReaderScrollTextItem`，或按 `index` 造 `ReaderSearchPresentation`）。这一映射属**未证实**（§四-1）。

#### 2.1.5 `Optional<String>` = **16 B**（本地静态实证）⇒ FOV 收到 2 档

`Optional<T>` 的宽度决定 `FOV[2]`（`settings` 的偏移），所以必须实测。**不能沿用 `r387c_fov.py` 里 `opt_extra=1` 的「一律 +1」假设**。用 mi=0 静态 struct 的 FOV 直读反证：

工具：`r404b_optstr.py`（枚举 `__swift5_types` `0x100ac5118` × 1110 条 desc，筛 `kind=17 mi=0` 且字段类型流恰为 `SSSg` 的 56 条命中）+ `r404b_optstr2.py`（读 `static_vwt(desc)` 拿 `md`，`FOV[i]=u32(md+8*FOVOff+4*i)`）。

```
=== desc 0x1009dd11c Certification flags=0x51 nf=3 fovoff=2
    md=0x100b348a0 size=0x30 stride=0x30 vwtflags=0x2030007
    FOV = [0x0, 0x10, 0x20]
      [ 0]    0x0 certifiedBy   0x2    SSSg      ← String?
      [ 1]   0x10 credential    0x2    SSSg      ← String?
      [ 2]   0x20 report        0x2    SSSg      ← String?

=== desc 0x1009dd694 Text flags=0x51 nf=3 fovoff=2
    md=0x100b36ea8 size=0x30 stride=0x30
    FOV = [0x0, 0x10, 0x20]
      [ 0] 0x0 after SSSg | [ 1] 0x10 before SSSg | [ 2] 0x20 highlight SSSg

=== desc 0x1009debc0 Subject flags=0x51 nf=5 fovoff=2
    md=0x100b38df8 size=0x50 stride=0x50
    FOV = [0x0, 0x18, 0x28, 0x38, 0x48]
      [ 0] 0x0 localizedName <LocalizedString>(=24 B) | [1] 0x18 sortAs SSSg
      [2] 0x28 scheme SSSg | [3] 0x38 code SSSg | [4] 0x48 links [Link](8 B)
```

- 三个连续 `String?` 的 FOV 步长 **`0x10` = 16 B**（`Certification` / `Text(0x1009dd694)`），`size=0x30` = 3×16 ⇒ **`sizeof(Optional<String>) = 16`**（`String` 有 spare bit patterns/extra inhabitants，Optional 用掉一个额外值域 ⇒ **不增宽**）。
- `Subject` 也可交叉验：24 B 前置 + 3×16 + 8 = 0x50 ✔。
- 对照（反面样本）：`FinishedBooksView`（desc `0x1009dab9c`，FOV 见 `r404b_optuuid.py`）`FOV=[0x00,0x08,0x18]`，`size=0x28` ⇒ `Optional<(UUID)->()>` = **0x10 = 16 B**（厚函数类型有额外值域，同样不增宽）。
- 而 `Optional<Date>`（无额外值域）按补证45/46 的 9 B 档（`Book` stride 0x148 自洽），`Optional<UUID>` 按外部 ABI = **17 B**（`Foundation.UUID` = `uuid_t` = 16×UInt8，无 spare 位）⇒ 这是**未证实（外部 ABI）**，与条目 4 的一行判定对齐。

**据此按 `performBasicLayout` 重算 `ReaderCatalogList` 六槽（fieldTypes 取自补证46 §2.1.4 的 6 槽表：`8/8`、`w/8`、`194/8`（`ReaderSettings`）、`8/8`、`16/8`、`16/8`）**：

```
通用：size=0; for i: size=alignUp(size,align_i); FOV[i]=size; size+=size_i ; stride=alignUp(size,maxalign)

档 A（Item.ID 物理 16 B 且 Optional 不增宽，即 Item = ReaderScrollTextItem / ReaderPageRenderData，ID=String）
  items      8/8   @0x00  → end 0x08
  currentID  16/8  @0x08  → end 0x18
  settings   194/8 @0x18  → end 0xda
  maxListH   8/8   @0xe0  → end 0xe8
  row        16/8  @0xe8  → end 0xf8
  _contH     16/8  @0xf8  → end 0x108
  ⇒ FOV = [0x00, 0x08, 0x18, 0xe0, 0xe8, 0xf8]   size = stride = 0x108 (264)

档 B（Item.ID = UUID，Optional<UUID> = 17 B）
  items      8/8   @0x00 → 0x08
  currentID  17/8  @0x08 → 0x19
  settings   194/8 @0x20 → 0xe2
  maxListH   8/8   @0xe8 → 0xf0
  row        16/8  @0xf0 → 0x100
  _contH     16/8  @0x100 → 0x110
  ⇒ FOV = [0x00, 0x08, 0x20, 0xe8, 0xf0, 0x100] size = stride = 0x110 (272)
```

- **档 A 与补证46 的「档 A（0x108）」数值完全一致**（补证46 假设 `Item.ID=Int` ⇒ `Optional<Int>=9` ⇒ `alignUp(8+9,8)=0x18` 与 `alignUp(8+16,8)=0x18` **同值**；本轮的贡献是把该档**换成了真实候选**（String-ID 的两个类型）并把 `Optional<String>=16` **实测钉死**）。
- **档 C（补证46 的 0x100 档）作废**：它要求 `sizeof(Optional<Item.ID>) ≤ 8`，即 `Item.ID` 无 spare 位且 ≤7 B（如 `UInt32`/`Int32`）——3 个候选里没有这种类型（String=16、UUID=16），且 `Int` 型 ID 也不在 `Identifiable` 清单里（见 §三-4）。
- **哪个档**：取决于 `Item` 取 3 个候选中的哪一个；`Item = ReaderSearchPresentation` ⇒ 档 B，否则档 A。判据缺口：需运行期（或运行期日志/`AnyView` 反射）；静态不可分（§四-1）。

#### 2.1.6 附：7 处 rel32→desc 的归类（复核补证46 §2.1.3）

`r404b_refs.py 0x1009db9e4`（4B rel32 基准=自身，含 bit0 置 1 的 indirectable 变体）：

```
4B rel32 hits (7): 0x10098df58  0x1009db9dc  0x1009dbe04  0x100a78aa7  0x100a79f4b  0x100a7fc75  0x100ac56a8
```

- `0x100ac56a8`：`__swift5_types` 第 356 项（`0x100ac5118+4×356`）⇒ 已登记类型表 ✔
- `0x10098df58`：**`ReaderCatalogList: View` 一致性的 `TypeRef` 字段**（conf=0x10098df54，`r404b_proto.py` 第 369 行）✔ **本轮新解**
- `0x1009dbe04`：**`ReaderCatalogList.body` 的不透明返回类型（opaque type）描述符的 `Parent` 字段** —— 见下
- `0x1009db9dc`：desc 自己的 mangled name 记录区（`0x1009db9e4-8`，`08 00 00 00 | 02 00 00 00`）
- `0x100a78aa7 / 0x100a79f4b / 0x100a7fc75`：`__swift5_typeref` 里的相对引用记录（`01 <rel32>` 形态）

**新发现（补证46 未解）**：`0x1009dbe04` 处是一条 `OpaqueTypeDescriptor`（`flags=0x000200c4`，`kind=4=OpaqueType`，`isGeneric=0x80`、`isUnique=0x40`；`Parent` rel32 = `-0x420` → `0x1009db9e4`），紧跟其后 `0x1009dbe08` 是它的 `GenericContextDescriptorHeader`（`NumParams=3, NumRequirements=3, NumKeyArguments=6`，3 个 param 全带 key 位 `0x80`；3 条需求的 Param 字段分别 → `0x100a78a64`("x")、`0x100a4458e`("q_")、`0x1009ea3e0`，前两条 Type → `0x100b319b1`=`Identifiable`、`0x100b319f9`=`View`）⇒ **`ReaderCatalogList.body` 的 `some View` 不透明返回类型**（= parent 的第 3 个「不透明参数」）。这条只影响 body 的返回类型，**不影响 `ReaderCatalogList` 自身的 6 槽 layout**，但可作为「该类型确实写过 `body`、conform View」的旁证。

> desc 头复核（`r404b_descs.py sections` 段表：`__swift5_types 0x100ac5118 size 0x1158` = **1110** 项）：`0x1009db9e4` 的四个 rel32 —— `parent=0x1009d7264`、`name=0x10098d470`("…17ReaderCatalogList…")、`accessfn=0x100401edc`、`fieldmd=0x100aa94ec`、`generic=0x1009db9fe`，与补证46 完全一致。

---

### 2.2 条目 2（次攻）：`0xd1` 的 `0x80` 位权威名字 = **`isGeneric`**

`/tmp/r380/swift_MetadataValues.h:1843` 起（原文，行号为该文件真实行号）：

```cpp
1841  /// Common flags stored in the first 32-bit word of any context descriptor.
1843  struct ContextDescriptorFlags {
1844  private:
1845    uint32_t Value;
1846
1847    explicit constexpr ContextDescriptorFlags(uint32_t Value)
1848      : Value(Value) {}
1849  public:
1850    constexpr ContextDescriptorFlags() : Value(0) {}
1851    constexpr ContextDescriptorFlags(ContextDescriptorKind kind,
1852                                     bool isGeneric,
1853                                     bool isUnique,
1854                                     bool hasInvertibleProtocols,
1855                                     uint16_t kindSpecificFlags)
...
1868    /// The kind of context this descriptor describes.
1869    constexpr ContextDescriptorKind getKind() const {
1870      return ContextDescriptorKind(Value & 0x1Fu);
1871    }
1872
1873    /// Whether the context being described is generic.
1874    constexpr bool isGeneric() const {
1875      return (Value & 0x80u) != 0;
1876    }
1877
1878    /// Whether this is a unique record describing the referenced context.
1879    constexpr bool isUnique() const {
1880      return (Value & 0x40u) != 0;
1881    }
```

（行号取 `rg -n` 结果：`isGeneric` 定义行 = **1872**（`constexpr bool isGeneric() const {`），位测试行 = **1874**（`return (Value & 0x80u) != 0;`），注释行 1871。`withGeneric` 写位 = **1898-1901**：`return ContextDescriptorFlags((Value & 0xFFFFFF7Fu) | (isGeneric ? 0x80u : 0));`。）

| 位 | 掩码 | 名字（权威） | file:line |
|---|---|---|---|
| 0..4 | `0x1F` | `getKind()`（`ContextDescriptorKind`，17=Struct） | `swift_MetadataValues.h:1869-1871` |
| **7** | **`0x80`** | **`isGeneric`** | **`swift_MetadataValues.h:1872-1875`（+ 构造 `:1898-1901`）** |
| 6 | `0x40` | `isUnique` | `:1878-1881`（+ `withUnique :1903-1906`） |
| 5 | `0x20` | `hasInvertibleProtocols` | `:1883-1886` |
| 16..31 | `0xFFFF0000` | `getKindSpecificFlags()` | `:1888-1891` |

- 对 `0xd1`：`0xd1 & 0x80 = 0x80` ⇒ **`isGeneric()` = true**；`0xd1 & 0x40 = 0x40` ⇒ `isUnique()` = true；`0xd1 & 0x20 = 0` ⇒ `hasInvertibleProtocols()` = false；`0xd1 & 0x1F = 0x11 = 17` = Struct；`kindSpecificFlags = 0`。
- 副本一致性：`/tmp/swift_src/MetadataValues.h` 与 `/tmp/r380/swift_MetadataValues.h` **md5 相同** `108cbf30d7b27726824a1ab3e632ade2`、各 3061 行 ⇒ 两处副本同一份。
- ⇒ 补证46 §四-5 / §2.1.1 的「`0x80` = 泛型判据（R400-1，强推断）」**升为闭合（权威位名 `isGeneric`，非 `IsGeneric` / 非 `HasGenericContext`）**；同时补证46 的「3 个带 `0x80` 的 desc ↔ 3 个 accessor 尾调 `swift_getGenericMetadata`」统计仍成立（现在只是把「判据名」补上）。

---

### 2.3 条目 3（次攻）：`q_xc` 的完整 demangle = `(Item) -> Content`（闭合，文档级）

`row` 字段（field 4，`typeref@0x100a445ea`）的类型流 = `q_xc`（补证46 §2.1.1）。逐段对 `r393a_mangling.rst`：

| 片段 | 产生式（rst 行号） | 读法 |
|---|---|---|
| `q` | `:798  type ::= 'q' GENERIC-PARAM-INDEX   // dependent generic parameter` | 依赖泛型参数（带 `q` 前缀形式） |
| `_` | `:1087  GENERIC-PARAM-INDEX ::= 'z'  // depth = 0, idx = 0`；`:1088  GENERIC-PARAM-INDEX ::= INDEX  // depth = 0, idx = N+1`；`:1291  INDEX ::= '_'  // 0` | `_` = INDEX 0 ⇒ **depth 0, idx = 0+1 = 1** ⇒ **第 2 个泛型参数 = `Content`** |
| `x` | `:797  type ::= 'x'  // generic param, depth=0, idx=0` | **depth 0, idx = 0** ⇒ **第 1 个泛型参数 = `Item`** |
| `c` | `:704  type ::= function-signature 'c'  // function type (escaping)` | 函数类型（escaping；无 `@callee_*` 等属性前缀） |

顺序的关键在 `:743`：

```
743  function-signature ::= result-type params-type async? sendable? throws? differentiable? function-isolation? sending-result? // results and parameters
745  result-type ::= type
746  result-type ::= empty-list                     // shortcut for ()
```

⇒ **`function-signature` 是「结果在前、参数在后」**（注释原文 `// results and parameters`）。所以 `q_xc`：

```
result-type   = q_  → Content
params-type   = x   → Item
'c'           → escaping 函数类型
⇒ (Item) -> Content   ✔ 与声明 row: (Item) -> Content 完全一致
```

对照样本（同一读法）：`ySSKc` = `(String) throws -> ()`（`y` = `:863 CALLEE-CONVENTION @callee_unowned`、`SS`=String、`K`=`:758 throws`、`c`），与 `ReaderSettings.onSelect` 等已闭合字段一致。

**本机 demangler 状态**：`which swift swift-demangle` → 只有 `/usr/local/bin/swift`（SwiftPM + swiftc），**无 `swift-demangle`**，`swift demangle 'q_xc'` 报 `unknown subcommand`（原文：`swift: unknown subcommand or not a .swift file: demangle`）；`llvm-nm / llvm-cxxfilt / c++filt` 均不认 Swift mangling。⇒ **未做实机 demangle**，但产生式逐字对上，判为**闭合（文档级）**，不再维持补证46 的「强推断」档次。

---

### 2.4 条目 4（一行判定）

**§四-2（`Foundation.UUID`=16、`Foundation.Date`=8、`Optional<Date>`=9 的外部 ABI）与 §四-3（`AnyHashable`=40 B 的 stdlib 侧直读）：外部 ABI / 本地无 stdlib 源码，不深挖。** 本轮仅新增本地实证一条：`Optional<String>`=16 B（§2.1.5），它反证「`Optional<T>` 一律 +1」的宽口径假设，但不改 `Optional<Date>`=9 与 `Optional<UUID>`=17 两个外部 ABI 档的定性。

---

## 三、更正

1. **补证46 §2.1.3「`0x1009dbe04` 是邻近描述符的 typeref 记录」→ 更正为：那是 `ReaderCatalogList.body` 不透明返回类型的 `OpaqueTypeDescriptor.Parent` 字段**（`flags=0x000200c4`，`kind=4=OpaqueType`，后跟 `NumParams=3/Reqs=3/KeyArgs=6` 的泛型头）。同时**新增**一条补证46 未列的归类：`0x10098df58` = `ReaderCatalogList: View` 一致性的 `TypeRef` 字段（conf `0x10098df54`）。

2. **补证46 §2.1.4 的行 1（`currentID: Item.ID?` 的判读）**: 原表写 `md[-8]+0x40（Optional<Item.ID>，_$sSqMa）`、size「运行期（9 或 17）」。本轮更正：`Optional<Item.ID>` 的 size **不是**「9 或 17」两选一，而是由**具体 ID 类型的 extra-inhabitant 能力**决定；本镜像 3 个 `Identifiable` 候选实测/推定给出 **16（String）与 17（UUID）**：

   | 候选 `Item` | `id` 类型 | `sizeof(Optional<Item.ID>)` | 依据 |
   |---|---|---|---|
   | `ReaderScrollTextItem` | `String` | **16** | 静态 FOV 实证（§2.1.5 `Certification`/`Text`） |
   | `ReaderPageRenderData` | `String` | **16** | 同上 |
   | `ReaderSearchPresentation` | `UUID` | **17** | 外部 ABI（UUID=16 B 无 spare 位） |

   ⇒ 补证46 §2.1.4 里写的「9 或 17」中的 **9 档对本类型已无对应候选**（需要 `Item.ID` 为 `Int` 之类才行，而清单里没有）。

3. **「`Optional<T>` = size(T)+1」的宽口径假设收紧（影响 `r387c_fov.py` 的 `PARAMS['opt_extra']=1`）**：`String`、厚函数类型 `() -> ()` 都有 extra inhabitants ⇒ `Optional<String>`=**16**、`Optional<() -> ()>`=**16**（本轮两处静态 FOV 实证）；只有**无** extra inhabitants 的 payload（`Int`、`Date`、`UUID`、`CGSize`、元组…）才是 `+1`。`r387c_fov.py:422-423` 的 `base[0] + PARAMS.get('opt_extra',1)` 对 `SSSg` 一类会**高估 1 B** ⇒ 凡旧报告里用 `string?` 参与 layout 的结论若出现「差 1 字节」，应按本条复核。**未推翻**旧结论中依赖 `Date?`=9（`Book` stride `0x148` 与 r366 独立读数吻合）。

4. **补证46 §2.1.4 的「档 C：`Item.ID` 宽度 ≤ 8（如 UInt32）→ size 0x100」作废**：`Item` 只能是 3 个 `Identifiable` 类型之一，三者 ID 都是 16 B 宽（String/UUID）⇒ **只剩 0x108 / 0x110 两档**。同时「档 A」的数值（`[0x00,0x08,0x18,0xe0,0xe8,0xf8]`、0x108）**保留不变**，但**档名改为「Item ∈ {ReaderScrollTextItem, ReaderPageRenderData}」**（而非「Item.ID=Int」）。

5. **补证46 §四-1「14 个站点前都有 4 word key 区（`x22/x9/x10/x8`）」→ 更正其性质**：14 站点**无一**在该处构造具体 metadata，而是**转发**；`x22/x9/x10/x8` 只是**中转寄存器**（站点 2 的 `x22` 来自 `[x29-0x108]` = 入参 x1；`x9/x10/x8` 来自 `[x29-0xc8..-0xb8]` = 入参 x2/x3/x4）。因此「逐站点追踪即可钉死 Item.ID」这条工作假设**不成立**，闭合该格的正确路径是「约束面（Identifiable 一致性清单）+ 关键类型宽度实测」，即 §2.1.4/§2.1.5。

6. **补证46 §四-5（`0x80` 位名）**：由「未证实」**升级为闭合**，权威名 `ContextDescriptorFlags::isGeneric()`（`/tmp/r380/swift_MetadataValues.h:1872-1875`），并顺带给出同组位名（`0x40`=isUnique、`0x20`=hasInvertibleProtocols、低 5 位=kind、高 16 位=kindSpecificFlags）。

7. **补证46 §四-4（`q_xc` demangle 只到强推断）**：**升级为闭合（文档级）**，关键补充是 rst `:743` 的**「result-type 在前、params-type 在后」**（原文注释 `// results and parameters`）——这一条正是把 `q_xc` 与 `xq_c`（即 `(Content) -> Item`）区分开的唯一判据；补证46 未引 `:743`，故当时只能标强推断。

8. **新增一条「死代码」事实（供后续会话省时间）**：`ReaderCatalogList` 一族的自然宿主 `ReaderCatalogPanel`（accessor `0x10040e504`）、`ReaderCatalogItemRow`（`0x100400ca0`）、以及 `ReaderChapterProgress`（`0x10040071c`）、`ReaderScrollTextList`（`0x100408b80`）、`SavedMarksList`（`0x1002f8978`）的元数据访问器**全镜像 0 调用**（`r404b_usecount.py`）；活着的对照：`ReaderBookmarkList` 5 次、`ReaderSearchPresentation` 39 次 + 4 处 adrp 取址。⇒ 后续会话若遇到「找不到某 ReaderCatalog* 的调用者/布局数值」，**不是漏扫，是该族未接线**。

---

## 四、未证实 / 待验证

1. **`Item` 究竟取三候选中的哪一个（⇒ FOV 取 0x108 还是 0x110 档）**：静态不可分。本轮已穷举所有静态路径（§2.1.3 八条）并确认无具体实例化点、`ReaderCatalogPanel`/`ReaderCatalogItemRow` 访问器 0 调用。**判据缺口**：需要运行期证据 —— ① 该族被接线后的 `swift_getGenericMetadata` 实参（lldb 断点 `0x100401edc` 读 `x1` 指向的 4 word，`word0`/`word1` = Item/Content 元数据），或 ② 从 App 里读到 `ReaderCatalogPanel` 的 `body` 是否为 `ReaderCatalogList<ReaderScrollTextItem,…>`，或 ③ 更高版本 App 的二进制（若该族已接线，就会新增第 15+ 个 `bl 0x100401edc` 站点或一个真宿主）。
   - **倾向（推断，非结论）**：`ReaderSearchPresentation` 在 39 处被引用、且 `id: UUID` 与 `ReaderCatalogList.currentID: Item.ID?` 的「当前选中项 ID」语义合拍，但它是「搜索呈现」而非「目录」，所以**不投票**；详见下条。
2. **`ReaderCatalogPanel` → `ReaderCatalogList` 的字段映射（若接线）**：Panel 的 `blocks: [TextBlock]` / `currentBlockIndex: Int` / `onSelect: (TextBlock) -> ()` 与 List 的 `items` / `currentID` / `row` 一一对位，但 **`TextBlock` 不 conform `Identifiable`**（`r404b_proto.txt` 里 TextBlock 仅 4 条一致性：`0x100b27621/0x100b27631/0x100b27641/0x100b27599`），所以中间必有一次 `TextBlock → Item` 的映射（例如 `ReaderScrollTextItem(blockIndex: b.index, startOffset: b.startOffset, endOffset: b.endOffset, blockType: b.type, suppressFirstLineIndent: …)`，或 `ReaderSearchPresentation(id: b.id, query: b.title)`）。**哪一条属未证实**（屋 No 代码，只有形状）。
3. **`Optional<UUID>` = 17 B 的本地直读**：本轮按外部 ABI 定（`Foundation.UUID` = `uuid_t` = 16×UInt8 无 spare 位 ⇒ 17 B）。本地无 `libswiftCore`/`Foundation` dylib 可读其 VWT；`__swift5_types` 里含 `UUID?` 字段的 9 个类型（`Book.finishedAt/deletedAt`、`ShelfView.closingBookID`、`OPDSAvailability.since/until`、`Metadata.modified/published`、`ArchiveFile.modifiedTime`、`ArchivedReadingBook.finishedAt`）**全为 mi=1**（懒元数据，无静态 FOV 可读）⇒ 无第三路实证。**判据缺口**：`Foundation.UUID` 的 VWT（`+0x40 size / +0x48 stride / +0x50 flags`）或 `MemoryLayout<UUID?>.size`。
4. **`Content` 的具体 View 类型**：即便 `Item` 定了，`Content` 仍由 `row` 闭包决定（`ReaderCatalogItemRow` 是形状最对的一个，8 字段：`number/title/subtitle/isCurrent/settings/depth/showsNumber/onSelect`），但同样因无实例化点而**未证实**。
5. **`.body` 不透明类型的 $3^{\text{rd}}$ 泛型参数名**：`0x1009dbe30` 处的第 3 条泛型需求 Param 字段 → `0x1009ea3e0`（在 `__swift5_typeref` 段头 `0x1009ea3e0` 处，**恰是段起点**，读名未成功）。若后续需要 body 返回类型的完整签名，需再解一次该 opaque desc 的 req2（本轮未做，不影响 6 槽 layout）。
6. **`__swift5_proto` 维度的一次性事实（顺带，未深挖）**：条目 1872 项中 `conf` 解出 1682 条（余 190 条解不出 = `flags`/TypeRef 形态不同或非一致性记录），本轮只筛了 `proto=0x100b319b1`（3 条）与 `0x100b319f9`（View）。**未逐条验证**这 1682 条的完整性，故「本镜像只有 3 个 Identifiable 一致性」的强度依赖两条扫描的组合（`r404b_conform.py` 全镜像 rel32 扫 + `r404b_proto.py` 段内枚举）**都只给出这 3 条**，双路一致 ⇒ 判为闭合。
7. **`r404b_refs.py` 的 4B 扫描边界**：只扫 8B 精确指针 + 4B rel32（含 bit0），**不含** 2-byte rel / 段内相对偏移（如 `GenericWitnessTable` 里以表首为基准的字段）。若后续要找见证表 pattern 的条目（`0x10098df5c` 开始的 `TargetGenericWitnessTable`），需另写真 2/4 B 解码器（本轮未做）。

---

## 五、本轮新脚本清单（前缀 `r404b_`，全部在 `/tmp/txtr/`）

| 脚本 | 作用 | 本轮产出 |
|---|---|---|
| `r404b_sites.py` | `<target_hex> [pre] [post]`：流式扫 full.asm 抓所有 `bl <target>` 站点 + 前 pre 条 / 后 post 条指令（不 readlines，避免 OOM） | §2.1.2 全 14 站点前后文 → `/tmp/txtr/r404b_sites.txt`（689 行） |
| `r404b_where.py` | 地址 → 所在函数（只用 `r176_fstarts.json`，bisect） | 14 站点 → 14 个 fstart（§2.1.2 表第 3 列） |
| `r404b_fn.py` | `<start_hex> [max]`：按 fstart 边界打印函数体（供逐条读 prologue / 栈槽） | §2.1.2 站点 1–14 的 prologue 证据；`ReaderCatalogList.body` `0x1003acbb0` → `/tmp/txtr/r404b_body.txt` |
| `r404b_bls.py` | `<lo> <hi>`：列区间内所有 `bl` 目标 + `stubmap.json` 名 | 认出 `0x1009741b0` = `VStack.init(alignment:spacing:content:)`、`0x100976f64`=`swift_getWitnessTable`、`0x100974fd8`=`$sSaMa` 等 |
| `r404b_refs.py` | `<target>`：全镜像扫 8B 精确指针 + 4B rel32（基准=自身，含 bit0 置 1 的 **indirectable** 变体） | §2.1.3/§2.1.6：desc 0x1009db9e4 的 7 处 rel32；pattern 0x10098d4a0 的 2 处；cache 0x100b7dbb8 无代码引用 |
| `r404b_conform.py` | `<protocol_hex>`：扫所有 `Protocol` 字段指向该协议描述的 conformance descriptor，解 `TypeRef` → 类型名 | §2.1.4：`Identifiable`(0x100b319b0) 仅 3 条一致性 + 5 条泛型需求（已排除） |
| `r404b_proto.py` | `__swift5_proto`(0x100ac33d8, 0x1d40) 1872 项逐项解 `Protocol/TypeRef/WitnessTablePattern/Flags` | §2.1.3-⑧（`ReaderCatalogList: View` = 第 557 项、`flags=0x30000`）、§2.1.4（Identifiable = 513/528/529）、`TextBlock` 4 条一致性 → `/tmp/txtr/r404b_proto.txt` |
| `r404b_usecount.py` | `<desc…>`：统计每个 desc 的 metadata accessor 被 `bl/b` 引用数 + `adrp_index.txt` 取址数 | §2.1.3-⑦ / §三-8（Panel/ItemRow/ChapterProgress/ScrollTextList/SavedMarksList = 0） |
| `r404b_descs.py` | `sections \| descs`：最小 Mach-O 段表解析 + `__swift5_types` 枚举 | `__swift5_types 0x100ac5118 size 0x1158` = **1110** 项；全段表（供核对 `__swift5_proto/__swift5_typeref` 边界） |
| `r404b_optstr.py` | 枚举全部 desc（kind=17 mi=0 非泛型）筛 `SSSg`(Optional<String>) 字段 | 56 条命中（`Certification` / `Text` / `Subject` / `ComicInfo` …） |
| `r404b_optstr2.py` | `<desc…>`：打印 mi=0 静态 FOV + 逐字段类型流（`static_vwt` 走 `r387c_fov`） | §2.1.5：`Optional<String>`=**16 B** 实证（三条样本） |
| `r404b_optuuid.py` | 扫 mi=0/mi=1 里含 `UUID`/`Date` `Sg` 字段的 desc，打 FOV（能读则读） | §4-3：9 个含 `UUID?/Date?` 的类型**全 mi=1**（无静态 FOV）⇒ 只能靠外部 ABI；另给 `FinishedBooksView` 反例（`Optional<厚函数>`=16） |

**复用未改**：`r387c_fov.py`（`u32/s32/q/u16/cstr/dname/static_vwt/fields_of/inv_rebase`；注意其 `PARAMS['opt_extra']=1` 的 `Optional` 宽口径已被 §三-3 收紧）、`r395c_types.py`（`decode_stream` / `slot_target`）、`r400a_struct.py`（`rec`）、`r326_dump.py`、`r171_fixups.pkl`、`r358_binds.json`、`r368_stubmap.json`、`r176_fstarts.json`、`/tmp/txtr/full.asm`、`/tmp/txtr/adrp_index.txt`。

**源码引用（本轮新）**：`/tmp/rt_dl/Metadata.cpp:810-830`（`_swift_getGenericMetadata(request, arguments, description)` + `assert(NumKeyArguments == SigLayout.sizeInWords())`）；`/tmp/r380/swift_MetadataValues.h:1843-1920`（`ContextDescriptorFlags`：`:1872-1875 isGeneric() ← 0x80`、`:1878-1881 isUnique 0x40`、`:1883-1886 hasInvertibleProtocols 0x20`、`:1888-1891 getKindSpecificFlags`、`:1898-1901 withGeneric`）；`:2572-2618`（`MetadataRequest` FlagSet）；`:2822-2880`（`TargetProtocolConformanceDescriptor`：`Protocol` / `TypeRef` / `WitnessTablePattern` / `Flags`）；`/tmp/irgen_dl/GenericArguments.h:45-70`（`GenericArguments` = 喂给 `swift_getGenericMetadata()` 的实参数组）；`/tmp/txtr/r393a_mangling.rst:704 / :743-746 / :797-798 / :863 / :1087-1091 / :1291-1292`。

**纪律**：未改 `进度.md`，未触碰 `/tmp/vr-tools`，未联网；未做 TXT 分页/卷曲/设置应用链/进度写入/返回书架/TOC/PDF/阅读位置恢复/杂项/签名/安装/设备操作等无关领域；点名 4 条全部有结论（1 结构侧闭合 + FOV 收到 2 档、2 闭合、3 闭合（文档级）、4 一行判定）。
