# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证20

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（上界 `0x100977344`，漏所有 `ret`=`0xd65f03c0`，已用 `r308_raw.py` 回补）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。
承接：`TXT-阅读宿主结构-补证19.md` §四 未证实 1/3/4/5。本轮脚本前缀 `r395b_`，全部放 `/tmp/txtr/`。

> 状态：**第 395 轮 B 支 · 完成**（4 条点名：条目1 闭合 / 条目2 闭合 / 条目3 强推断（倾向死元数据，未证实）/ 条目4 闭合（判断成立，附 3 条修正））
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证20.md`
> 范围：4 条点名条目（1 146 Anonymous vs 628 Module 的编译器规则；2 例外 `0x1009d7cb8`；3 Hashable 一致性 `0x100981850` 是否运行期从未取用；4 4 取用器 `ldr+cbz+stlr` 缓存模型 vs CAS）

## 一、结论汇总

| # | 点名条目（补证19 §四） | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | 146 Anonymous vs 628 Module 的编译器规则（§四-3） | **闭合** | 规则 = **Swift 前端「文件作用域 private/fileprivate 且非 `@usableFromInline` 的顶层类型」用它包一层匿名父上下文**，源码点 `/tmp/irgen_dl/GenDecl.cpp:903-908`（`IRGenModule::getAddrOfParentContextDescriptor`）＋判据 `/tmp/_gh_Decl.cpp:4500-4503`（`Decl::isOutermostPrivateOrFilePrivateScope() = hasPrivateOrFilePrivateFormalAccess(this) && !isInPrivateOrLocalContext(this)`）。镜像侧三条互证：(a) 146 个案子的子类型名里 **57 个**命中镜像内 `_Tt*P33_<32hex>` 私有判别符名字集合，而 **629 个直连 Module 的类型名 0 个命中**；(b) 同区还有 **77 个** flags=0x42 Anonymous 的 Parent 是**外层类型描述符**（子类型全是编译器合成的 `private enum CodingKeys`、`PublicationCache`、`OpenLocks` 等嵌套私有类型），与「Parent = 紧邻外层上下文描述符」逐字吻合；(c) 146/146 的 `kindSpecificFlags = 0` ⇒ `hasMangledName()=false`（`GenMeta.cpp:836-848` 的 `Opts.EnableAnonymousContextMangledNames` 关闭）⇒ 实体恰 8 B |
| 2 | 例外 `0x1009d7cb8`（§四-4） | **闭合** | **不存在例外**。`0x1009d7cb8` 的 raw = `42 00 00 00 a8 f5 ff ff`（flags 0x42、Parent rel −2648 → `0x1009d7264` txt_reader Module）。它的真实子类型是 **`0x1009d7e34`（Struct，flags 0x00010051，`ReadOnlyPDFView`，Parent 字段回指 0x1009d7cb8，delta=+0x17c）**，而 +8 处的 `0x1009d7cc0` 是 `EPUBTextAnnotation`（Parent 直连 Module）。所谓「145/146 后继回指」只是 IRGen 发射顺序的巧合，**匿名节点与其子类型描述符不相邻是常态**（本题 146 个案子里 145 个相邻、1 个相隔 0x17c） |
| 3 | Hashable 一致性 `0x100981850` 是否运行期从未取用（§四-1） | **强推断（倾向死元数据），未证实** | 量化：该记录 **4 路引用扫全部为 0**（rel32 逐字节扫只剩 `__swift5_proto` 槽 `0x100ac3784` 一处；`adrp+add`/`adrp+ldr` 0 处；`r171_fixups.pkl` rebase/bind 0 处）；`r368_stubmap(1863)`+`r358_binds(9546 槽)` 合并 **3239 个唯一导入符号**里 `swift_conformsToProtocol*` **0**、`swift_getExistentialTypeMetadata` **0**、`_swift_instantiate*` **0**、`getProtocol`/`protocolDescriptor` **0**；5 条 `BlockType` 一致性记录中 4 条各有 1 个取用器（`0x100981818/0x100981890/0x100982118/0x100982140`），只有 `0x100981850` 零取用器。残余不确定：镜像有 **353 处 `bl _swift_dynamicCast`**（`0x100976dcc`），libswiftCore 内部在「投向 `any Hashable` 存在类型」时会走 `swift_conformsToProtocol` 扫 `__swift5_proto` |
| 4 | 4 取用器 `ldr+cbz+stlr` 缓存模型 vs CAS（§四-5） | **闭合（判断成立）** | 4 个取用器是同一模板（`adrp x8`→`ldr x0,[x8,#slot]`→`cbz x0,slow`→`ret`；slow：`stp x29,x30`→`mov x29,sp`→`adrp/add x0`=一致性记录→`adrp/add x1`=`0x100b26d78`→`bl 0x100976f64`（`_swift_getWitnessTable` dyld stub）→`adrp/add x8`→**`stlr x0,[x8]`**→`ldp`→`ret`），`x2` 全程未设。**镜像侧无任何原子 RMW（无 ldaxr/stlxr/casal），只有 1 条 release 存 `stlr`**，与 IRGen 的缓存访问器模板 `MetadataRequest.cpp:2320-2500`（`emitCacheAccessFunction`，裸 load + `setAtomic(Release)` 存）逐条一致；互斥由 OS 的 `Metadata.cpp:6413-6445 getNondependentWitnessTable()` 的 `compare_exchange_strong(orig, table, release, consume)` 完成 ⇒ **「并发等价性在 OS 侧、镜像侧无原子操作」成立**；补充：竞态下两线程可能都进慢路径，但 runtime 的 CAS 把返回值归一为同一指针，两次 `stlr` 写同值，幂等且无撕裂 |

## 一附、方法

- 只读 `/tmp/txtr/full.asm`、二进制原字节、`/tmp/txtr/r176_fstarts.json`、`r171_fixups.pkl`、`r368_stubmap.json`、`r358_binds.json`、`r183_secs.json`；源码只读 `/tmp/irgen_dl/`（`GenDecl.cpp`、`GenMeta.cpp`、`GenProto.cpp`、`MetadataRequest.cpp`）、`/tmp/rt_dl/`（`Metadata.cpp`）、`/tmp/_gh_Metadata.h`、`/tmp/_gh_Decl.cpp`（本轮新取，`curl -sL --max-time 20`）。不改 `进度.md`、不碰 `/tmp/vr-tools`。
- 地址换算 `fileoff = vaddr - 0x100000000`（Python 算）。反汇编 `python3 /tmp/txtr/r326_dump.py <start> <end>`（`full.asm` 无 `ret`，缺的 `ret` 用原字节核 `c0 03 5f d6`）。
- 类型描述符结构按 `/tmp/_gh_Metadata.h:4119-4150`（`Flags`+`Parent`+`Name`+`AccessFunctionPtr`+`Fields`，随后按 kind 接 `MetadataNegativeSizeInWords/…` 或 `NumFields/FieldOffsetVectorOffset` 或 `NumPayloadCasesAndPayloadSizeOffset/NumEmptyCases`）：本镜像**非泛型类型描述符恰 0x1C B**，紧随其后就是下一条记录（无尾随对象）；**该版本 ABI 的 `TargetTypeGenericContextDescriptorHeader`（`_gh_Metadata.h:3849-3869`）不含 mangled name**，所以类型描述符里查不到 mangled 名——本轮改用「`P33_` 私有判别符 ObjC 名」与「父描述符 kind」两条外部判据。
- 扫描区：`__TEXT.__constg_swiftt` = `0x1009d70d4..0x1009ea3e0`（类型/上下文描述符都在这）。

## 二、逐条证据

### 2.1 条目 1：146 Anonymous vs 628 Module 的编译器规则（**闭合**）

**结论先行**：Anonymous 不是「Swift 模块就有、Clang 模块没有」的模块级现象，而是**类型级别的 access 判定**：`private`/`fileprivate` 且位于「最外层作用域」（不在私有/局部上下文里）且不是 `@usableFromInline` 的类型，父上下文指针被换成匿名节点。判据与发射点都在源码里可逐行对上，镜像侧用「私有判别符名字集合」统计互证（57/146 命中 vs 0/629 命中）。

#### A. 规则原文（`/tmp/irgen_dl/GenDecl.cpp:903-908`，`IRGenModule::getAddrOfParentContextDescriptor`）

```cpp
    // Wrap up private types in an anonymous context for the containing file
    // unit so that the runtime knows they have unstable identity.
    if (!fromAnonymousContext && Type->isOutermostPrivateOrFilePrivateScope()
        && !Type->isUsableFromInline())
      return {getAddrOfAnonymousContextDescriptor(Type),
              ConstantReference::Direct};
```

- 触发点：`TypeContextDescriptorBuilderBase` 发类型描述符时，`addParent()`（`GenMeta.cpp:556-563`）调 `asImpl().getParent()` → 落到上面这段，把 `Parent` 换成匿名节点地址。
- 判据定义（本轮新取 `/tmp/_gh_Decl.cpp:4500-4503`，上游 `lib/AST/Decl.cpp`）：

```cpp
bool Decl::isOutermostPrivateOrFilePrivateScope() const {
  return hasPrivateOrFilePrivateFormalAccess(this) &&
         !isInPrivateOrLocalContext(this);
}
```

⇒ 「类型自己是 private/fileprivate，且不处在一个已经私有的外层（类型/局部）上下文里」。

#### B. 匿名节点为什么恰是 8 B、flags=0x42、Parent=Module（`GenMeta.cpp:789-872`，`AnonymousContextDescriptorBuilder`）

| 构造步 | 源码 | 结果 |
|---|---|---|
| `getContextKind()` | `GenMeta.cpp:828-830` `return ContextDescriptorKind::Anonymous;` | kind = 2 |
| `isUniqueDescriptor()` | `GenMeta.cpp:833-835` `return true;` | flags bit6 `0x40` |
| `getKindSpecificFlags()` | `GenMeta.cpp:836-841` `flags.setHasMangledName(IGM.IRGen.Opts.EnableAnonymousContextMangledNames)` | 本镜像 146/146 的 `kindSpecificFlags=0` ⇒ `hasMangledName()=false`（前端选项关闭） |
| `layout()` | `GenMeta.cpp:809-812` `super::layout(); addGenericSignature(); addMangledName();` | `addGenericSignature()` 无泛型签名直接 return（`GenMeta.cpp:564-566`）；`addMangledName()` 在选项关闭时 return（`GenMeta.cpp:844-846`）⇒ **无尾随对象，实体 8 B** |
| `getParent()` | `GenMeta.cpp:820-823` `IGM.getAddrOfParentContextDescriptor(getInnermostDeclContext(), /*fromAnonymousContext=*/true)` | 传 `true` 后不再递归进本段私有规则（无嵌套套娃） |

`getAddrOfParentContextDescriptor(from, fromAnonymousContext=true)` 对文件作用域类型会走到 `getAddrOfContextDescriptorForParent` 的 `FileUnit → parent = parent->getParentModule()` 分支（`GenDecl.cpp:850-856`）→ `getAddrOfModuleContextDescriptor(module)` ⇒ **Anonymous.Parent = Module 描述符**（这就是 146/146 的 Parent 都是 Module 的原因）。

#### C. 镜像实测（`r395b_anon_rule.py` / `r395b_samples.py`）

1. 严格命中（`__constg_swiftt` 内 flags==0x42 且 Parent 解出 `kind 0 Module`+`Flags=0`+`Parent=0`+`Name` 指向合法标识符）：**146 处**；每处恰有 **1** 个类型描述符的 `Parent` 指回它（146/146，子类型总数 146）：
   - 子类型 kind：**Struct 90 / Class 50 / Enum 6**；
   - 模块分布：`txt_reader` 121 / `ReadiumShared` 13 / `ReadiumStreamer` 4 / `SwiftSoup` 2 / `ReadiumZIPFoundation` 2 / `ZIPFoundation` 1 / `ReadiumFuzi` 1 / `CryptoSwift` 1 / `CryptoSwiftResources` 1（合计 146）；`__C`（Clang）0 —— 与补证19 一致。
2. **私有判据统计互证**（本轮的判定性证据）：镜像里带私有判别符的 ObjC 名形如 `_TtCV10txt_readerP33_33470547BB55D77A6BC4CCCD5EDD896315ReadOnlyPDFVi`（vaddr 0x1009aab0f 附近，`P33_` = old-mangling 的 private discriminator）。全镜像 `33_<32hex>` 共 605 处，抽出**去重类型名 77 个**。对照：

| 组 | n | 名字命中私有判别符集合 |
|---|---|---|
| Parent=Anonymous（146 组） | 146 | **57**（38.9%） |
| Parent=Module（直连） | 629 | **0**（0.0%） |

   命中样本（146 组内）：`PublicationXML`、`EbookCatalogAnchorTracker`、`EbookEndDragObserver`、`EPUBContinuousScrollView`、`LocalPublicationView`、`ContinuousEPUBView`、`ReadOnlyPDFView`、`BookPreviewChunkCache`、`EPUBSelectionObserver`、`EPUBFirstResultGate`、`EPUBSearchCandidateState`、`SystemSwipeBackEnabler` …
   未命中的 89 个是纯 Swift 内部类型（不出现在任何 `_Tt*P33_*` ObjC 名里，无法由此判据证伪，但**反向 0/629 已足以排除「随机分布」**）。
3. **嵌套私有类型的第二组观测（把规则钉死）**：同区还有 **77 个** flags=0x42 Anonymous，其 Parent 是**外层类型描述符**（kind 16 有 38、kind 17 有 23、kind 18 有 16），子类型全是编译器合成或嵌套的私有类型。原文样例：
   - `anon 0x1009d7ce8`（`42 00 00 00 c4 fe ff ff`）Parent → `0x1009d7bb0`（Struct flags 0x51，`EPUBTextAnchor`）→ Module；其子类型 `0x1009d7cf0`（Enum flags 0x52，`CodingKeys`）。
   - `anon 0x1009d71dc` → Parent `0x1009d7410`（`EbookLoader`）→ 子类型 `PublicationCache`；`0x1009d7220` → `OpenLocks`；`0x1009d74d8` → `EbookLocation`/`CodingKeys`；`0x1009d7760` → `EPUBPrintCompatibility`/`Document`；`0x1009d7a54` → `EbookWebRuntime`/`WarmupObserver`。
   ⇒ 与 `GenDecl.cpp:903` 「`getAddrOfAnonymousContextDescriptor(Type)`」+ `getParent()`（`fromAnonymousContext=true`）推出的「匿名节点的父 = 该类型的紧邻外层上下文描述符」**逐条吻合**：文件作用域 → Module（146 个），嵌套在类型里 → 外层类型描述符（77 个）。合成 `CodingKeys` 在 Swift 里就是 `private enum`，正是「有 private 形参访问权、但不在私有/局部上下文里（外层 struct 是 internal）」的情形。
4. 全量 flags==0x42 Anonymous 统计（用于对齐旧报告）：146（Parent=Module）+ 77（Parent=类型）+ 2（Parent=另一个 Anonymous）+ 1（Parent 越界）= 226。
5. 另外 6 个「疑似 Anonymous」记录不进 146 组：flags `0x000000c2`（isUnique+**isGeneric**，Parent 分别是 txt_reader / ReadiumStreamer，+8 处是 **Extension** 描述符 `0x10001`）2 个 —— 与 `AnonymousContextDescriptorBuilder.layout()` 的 `addGenericSignature()` 分支相符（匿名上下文可带泛型签名）；flags `0x00000002`（**isUnique=0**）4 个 —— 与 `isUniqueDescriptor(){return true;}` 矛盾，且其中 1 个 +8 是 `0xfffffd14` 垃圾，判为 4 字节对齐扫描的**假阳性**。

#### D. 抽样 30 条（`r395b_samples.py` 原表，最后一列 = 名字是否在 `P33_` 私有判别符集合）

```
idx anon         child_type   kind   flags       name                       module         P33?
 1  0x1009d7270  0x1009d7278  Class  0x00000050  PublicationXML             txt_reader     YES
 2  0x1009d787c  0x1009d7884  Class  0x80010050  EbookCatalogAnchorTracker  txt_reader     YES
 3  0x1009d78cc  0x1009d78d4  Class  0x80000050  EbookEndDragObserver       txt_reader     YES
 4  0x1009d7910  0x1009d7918  Class  0x80000050  EbookControlsTap           txt_reader     YES
 5  0x1009d7954  0x1009d795c  Class  0x00000050  EPUBContinuousScrollView   txt_reader     YES
 6  0x1009d7b44  0x1009d7b4c  Class  0x80000050  EPUBTextSelectionProxy     txt_reader     YES
 7  0x1009d7be8  0x1009d7bf0  Struct 0x00010051  LocalPublicationView       txt_reader     YES
 8  0x1009d7c50  0x1009d7c58  Struct 0x00010051  ContinuousEPUBView         txt_reader     YES
 9  0x1009d7cb8  0x1009d7e34  Struct 0x00010051  ReadOnlyPDFView            txt_reader     YES
10  0x1009d7db8  0x1009d7dc0  Struct 0x00010051  EPUBNoteEditor             txt_reader     -
11  0x1009d7e10  0x1009d7e18  Struct 0x00000051  EbookSettingsPanel         txt_reader     -
12  0x1009d8068  0x1009d8070  Class  0x00000050  EPUBPagingTapObserver      txt_reader     YES
13  0x1009d809c  0x1009d80a4  Class  0x00000050  EPUBPagingDragObserver     txt_reader     YES
14  0x1009d80d0  0x1009d80d8  Class  0x00000050  EPUBBookmarkPanGesture     txt_reader     YES
15  0x1009d81d0  0x1009d81d8  Class  0x80000050  EPUBSelectionObserver      txt_reader     YES
16  0x1009d83d4  0x1009d83dc  Class  0x80000050  EPUBFirstResultGate        txt_reader     YES
17  0x1009d8418  0x1009d8420  Class  0x80000050  EPUBSearchCandidateState   txt_reader     YES
18  0x1009d8670  0x1009d8678  Class  0x80000050  LibraryTXTSearchMailbox    txt_reader     YES
19  0x1009d889c  0x1009d88a4  Class  0x81800050  BookPreviewChunkCache      txt_reader     YES
20  0x1009d8920  0x1009d8928  Enum   0x00000052  MainTab                    txt_reader     -
21  0x1009d8960  0x1009d8968  Struct 0x00010051  ClosingBookTransition      txt_reader     -
22  0x1009d8990  0x1009d8998  Struct 0x00010051  PendingDuplicateBatch      txt_reader     -
23  0x1009d8a04  0x1009d8a0c  Struct 0x00010051  ImportedBookResult         txt_reader     -
24  0x1009d8a34  0x1009d8a3c  Struct 0x00010051  BookPreviewSheet           txt_reader     -
25  0x1009d8a64  0x1009d8a6c  Struct 0x00010051  BookClosingTransitionOverlay txt_reader   -
26  0x1009d8a94  0x1009d8a9c  Struct 0x00000051  ImportProgressOverlay      txt_reader     -
27  0x1009d8ab8  0x1009d8ac0  Struct 0x00000051  CompactMainTabBar          txt_reader     -
28  0x1009d8adc  0x1009d8ae4  Struct 0x00010051  PendingDuplicateImport     txt_reader     -
29  0x1009d8c90  0x1009d8c98  Struct 0x00000051  SystemSwipeBackEnabler     txt_reader     YES
30  0x1009d8cb4  0x1009d8cbc  Struct 0x00000051  AdaptivePageWidth          txt_reader     -
```

前 30 条命中 18（60%），146 条命中 57（39%）—— 第 1-9 条是同一文件（含最多 private class）因此命中率高。

**字节目视（第 1 条）**：
```
0x1009d7264: 00 00 00 00 00 00 00 00 66 20 fa ff   <- txt_reader Module：Flags=0, Parent=0, Name rel=+0xfffa2066
0x1009d7270: 42 00 00 00 f0 ff ff ff               <- Anonymous：Flags=0x42(kind2+isUnique), Parent rel=-16 -> 0x1009d7264
0x1009d7278: 50 00 00 00 f4 ff ff ff 5d 20 fa ff 3c f0 64 ff 88 aa 0c 00
              ^ Class(isUnique)   ^ Parent rel=-12 -> 0x1009d7270(Anonymous)  ^Name  ^AccessFn  ^Fields
```

### 2.2 条目 2：例外 `0x1009d7cb8`（**闭合，例外本身不存在**）

**结论先行**：`0x1009d7cb8` 是一个**完全合规**的 Anonymous 节点；补证19 观察到的「唯一例外」是**相邻性假设不成立**造成的：它的子类型 `ReadOnlyPDFView` 的描述符在 `0x1009d7e34`（+0x17c），不在 +8。

#### A. raw 与字段
```
0x1009d7cb8: 42 00 00 00 a8 f5 ff ff
             Flags = 0x42  (kind=2 Anonymous, isUnique=1, isGeneric=0, hasInvertibleProtocols=0, kindSpecificFlags=0)
             Parent field @+4 = 0xa8f5ffff? 实为 rel32 = -2648 (0xfffff5a8) -> 0x1009d7cb8+4-2648 = 0x1009d7264
0x1009d7264: 00 00 00 00 00 00 00 00 66 20 fa ff  = txt_reader Module 描述符（kind 0, Parent 0, Name->合法串）
```
⇒ 与其余 145 个 Anonymous **完全同形**（8 B、flags 0x42、Parent=Module）。

#### B. 谁是它的子类型
```
扫描 __constg_swiftt 中所有 (Flags&0x1f) in {16,17,18} 且 Parent 字段 == 0x1009d7cb8 的记录：
  唯一命中 0x1009d7e34  kind=Struct flags=0x00010051 isUnique=1 isGeneric=0 name='ReadOnlyPDFView' delta=+380
0x1009d7e34: 51 00 01 00 80 fe ff ff 95 33 fa ff a8 e8 6d ff d0 ae 0c 00
             ^ Flags 0x00010051(Struct,isUnique)  ^ Parent rel32=-384(0xfffffe80) -> 0x1009d7e34+4-384 = 0x1009d7cb8 (回指本 Anonymous)
```
且 `ReadOnlyPDFView` 出现在私有判别符 ObjC 名里：`_TtCV10txt_readerP33_33470547BB55D77A6BC4CCCD5EDD896315ReadOnlyPDFVi`（vaddr ≈ 0x1009aab0f）⇒ 它确实是 private 顶层 struct，符合 §2.1 规则。

#### C. +8 处到底是什么
```
0x1009d7cc0: 51 00 01 00 a0 f5 ff ff f8 39 fa ff 78 58 6c ff 58 b2 0c 00
             Struct flags=0x00010051, Parent rel32=-2656 -> 0x1009d7cc0+4-2656 = 0x1009d7264 (Module，直连)
             name = 'EPUBTextAnnotation'（非私有顶层类型，按规则不该有 Anonymous，它也确实没有）
```
`0x1009d7cc0..0x1009d7e34` 之间依次是：`EPUBTextAnnotation`(0x1009d7cc0)、`anon 0x1009d7ce8`+`CodingKeys`(0x1009d7cf0)、`EPUBNoteRequest`(0x1009d7d0c)、`anon 0x1009d7d34`+`CodingKeys`(0x1009d7d3c)、`EbookCatalogEntry`(0x1009d7d58)、`EbookReaderView`(0x1009d7d74)、`PreparedEbook`(0x1009d7d9c)、`anon 0x1009d7db8`+`EPUBNoteEditor`(0x1009d7dc0)、`EPUBMarksLibraryView`(0x1009d7de8)、`anon 0x1009d7e10`+`EbookSettingsPanel`(0x1009d7e18)、`ReadOnlyPDFView`(0x1009d7e34)。
⇒ IRGen 是「类型描述符要发 Parent 时先把 Anonymous 发出去」，两者之间会插入其他描述符（MP 顺序），**相邻只是 145/146 的巧合**。补证19 的 §2.3 D「145/146 后继回指」应改为「146/146 子类型回指；145 个与子类型相邻」。

### 2.3 条目 3：Hashable 一致性 `0x100981850` 是否运行期从未取用（**强推断，未证实**）

#### A. 记录本身（重读 raw，确认归属）

```
0x100981850: a9 5d 1a 00 | a8 78 05 00 | 00 00 00 00 | 00 00 03 00 | 04 00 00 00 | 9d 5d 1a 00 1d 2f 09 00 | ...
             +0  Protocol   rel32 = 0x001a5da9（奇数 => bit0=1 间接，目标 0x100b275f8 为 __DATA 里的 bind 槽 -> libswiftCore 的 Hashable）
             +4  TypeRef    rel32 = 0x000578a8 -> 0x100981854 + 0x578a8 = 0x1009d90fc = BlockType（Struct/Enum? 见下）描述符
             +8  TypeDescriptor = 0（rel32 0）
             +12 ConformanceFlags = 0x00030000  (HasResilientWitnesses=1, HasGenericWitnessTable=1, 其余 0)
             +16 NumWitnesses = 4
             +20 起 4 × TargetResilientWitness{Requirement rel32, Impl rel32}
0x1009d90fc: 52 00 00 00 64 e1 ff ff cd 85 fa ff ...  Enum flags=0x52, Parent rel=-7836 -> 0x1009d7264(Module), name='BlockType'
```
归属确认：TypeRef 就是 `BlockType`（`0x1009d90fc`），与补证19 结论一致。

#### B. 引用面（四路扫描，`r389c_ref850.py` 本轮复跑）

| 路 | 方法 | 结果 |
|---|---|---|
| R1 | 全镜像 4 B 窗 rel32（步长 4） | **1 处**：`0x100ac3784`，`__TEXT.__swift5_proto` 内的记录槽（原文 `cc e0 eb ff`，rel=-1318708 → 0x100981850） |
| R1' | 逐字节步长 1（12 MB 全窗） | 额外 1 处 `0x1005b0fbf`（`__TEXT.__text` 内的指令字节，非指针域）——假阳性 |
| R2 | `full.asm` 的 `adrp+add` / `adrp+ldr` 合成地址 == 0x100981850 | **0 处**（注意：该地址在代码里只能以 `adrp x? 0x100981000` + `add x? #0x850` 出现，直接 `rg 0x100981850` 恒为 0，本轮用脚本合成后判定） |
| R3 | `r171_fixups.pkl` rebase/bind 目标 == 0x100981850 | **0 处** |

同批对照 5 条 `BlockType` 一致性记录：4 条各有 1 个取用器（`x0` 分别载入 `0x100981818` / `0x100981890` / `0x100982118` / `0x100982140`，见 §2.4 指令序），**只有 `0x100981850` 零取用器** ⇒ 不是结构问题，是使用面缺失（补证19 §2.4 B 的结论复验成立）。

#### C. 导入符号面（本轮核心新证据）

把 `r368_stubmap.json`（1863 条 stub）与 `r358_binds.json`（9546 个 bind 槽）的名字合并去重：**3239 个唯一导入符号名**。按关键词统计（能「遍历 conformance / 扫 `__swift5_proto`」的入口）：

| 关键词 | 命中数 | 符号 |
|---|---|---|
| `conformsToProtocol` | **0** | —（`swift_conformsToProtocol` / `...MaybeInstantiateSuperclasses` 都不在导入表里） |
| `getExistential` | **0** | —（无 `swift_getExistentialTypeMetadata`，即无「构造存在类型元数据」路径） |
| `_swift_instantiate` | **0** | — |
| `getProtocol` / `protocolDescriptor` | **0** | — |
| `getWitnessTable` | 1 | `_swift_getWitnessTable`（stub `0x100976f64`，**1829 处 `bl`**） |
| `getAssociatedType` | 1 | `_swift_getAssociatedTypeWitness`（`0x100976e38`，110 处 `bl`） |
| `getOpaqueType` | 2 | `_swift_getOpaqueTypeConformance2`（546 处 `bl`）/ `_swift_getOpaqueTypeMetadata2` |
| `dynamicCast` | 5 | `_swift_dynamicCast`（`0x100976dcc`，**353 处 `bl`**）、`_swift_dynamicCastClass`（462）、`_swift_dynamicCastObjCClass`（49）、`_swift_dynamicCastClassUnconditional`（6）、`_swift_dynamicCastObjCClassUnconditional`（3） |
| `getTypeByMangledName` | 4 | 各 1 处 `bl`（各 1 个调用点） |

#### D. 结论与边界

- **能直接吃这条一致性记录的入口，本镜像一个都没导入**：`swift_getWitnessTable` 只能被「调用点自己给出记录地址」触发（4 个取用器各给 4 条记录之一），而指向 `0x100981850` 的代码地址 **0 处**（R1/R2/R3）。
- 唯一能间接触达的路径是 **libswiftCore 内部**：`_swift_dynamicCast`（353 处）/ `_swift_dynamicCastClass`（462 处）在目标为存在类型（例如 `any Hashable`）时会调用 `swift_conformsToProtocol` 扫 `__swift5_proto`（1872 个槽：7488 B / 4）。本镜像的 `__swift5_proto` 里指向 `0x100981850` 的槽只有 `0x100ac3784` 一个（R1 已证），所以要触达必须是「353 个 dynamicCast 里恰好有一个把 BlockType 值投到 `any Hashable`（或 `AnyHashable` 包装）」。静态侧看不到 cast 的目标类型（目标元数据是运行时参数，多数是 `adrp+add` 提供的类型元数据），本轮**不逐点反查 353 处**。
- ⇒ 量化后的判断：**倾向「该一致性在本镜像运行期从未被取用（死元数据，仅为 `__swift5_proto` 完整性而存在）」**，4 路引用扫 0 / 3239 导入符号 0 个遍历入口 / 无 `swift_conformsToProtocol` 导入，但**未证实**（残余路径见上）。

判据（下一轮可做）：在 `0x100981850` 或 `swift_conformsToProtocol` 下断点/watchpoint；或把 353 个 `bl _swift_dynamicCast` 的 `x2`/目标元数据参数全部反查一遍（找 `Hashable` 的 protocol descriptor 是否被当目标传入）。

### 2.4 条目 4：4 取用器 `ldr+cbz+stlr` 缓存模型 vs CAS（**闭合，判断成立**）

#### A. 4 个取用器完整函数体（原字节 + 反汇编；`full.asm` 漏 `ret`，已用原字节核实 `c0 03 5f d6`）

**1) `0x1001d6d48`**（原字节 `e8 4c 00 b0 00 31 46 f9 40 00 00 b4 c0 03 5f d6 fd 7b bf a9 fd 03 00 91 40 3d 00 f0 00 60 20 91 81 4a 00 90 21 e0 35 91 7d 80 1e 94 e8 4c 00 b0 08 81 31 91 00 fd 9f c8 fd 7b c1 a8 c0 03 5f d6`）
```
1001d6d48: adrp x8, 0x100b73000
1001d6d4c: ldr  x0, [x8, #0xc60]     ; 缓存槽 0x100b73c60 读
1001d6d50: cbz  x0, 0x1001d6d58      ; 非 0 直接返回（命中）
1001d6d54: ret                       ; c0 03 5f d6（full.asm 里缺失，原字节补）
1001d6d58: stp  x29, x30, [sp, #-0x10]!
1001d6d5c: mov  x29, sp
1001d6d60: adrp x0, 0x100981000
1001d6d64: add  x0, x0, #0x818       ; x0 = 0x100981818 = 一致性记录
1001d6d68: adrp x1, 0x100b26000
1001d6d6c: add  x1, x1, #0xd78       ; x1 = 0x100b26d78 = 类型元数据（BlockType）
1001d6d70: bl   0x100976f64           ; _swift_getWitnessTable(record, type) —— x2 未设
1001d6d74: adrp x8, 0x100b73000
1001d6d78: add  x8, x8, #0xc60
1001d6d7c: stlr x0, [x8]              ; release 存回缓存槽
1001d6d80: ldp  x29, x30, [sp], #0x10
1001d6d84: ret
```
**2) `0x1001d33a0`**（`08 4d 00 90 00 4d 45 f9 40 00 00 b4 c0 03 5f d6 fd 7b bf a9 fd 03 00 91 60 3d 00 d0 00 40 22 91 81 4a 00 f0 21 e0 35 91 e7 8e 1e 94 08 4d 00 90 08 61 2a 91 00 fd 9f c8 fd 7b c1 a8 c0 03 5f d6`）—— 同模板：槽 `0x100b73a98`，`x0 = 0x100981890`，`x1 = 0x100b26d78`，`bl 0x100976f64 @0x1001d33c8`，`stlr @0x1001d33d4`，`ret @0x1001d33ac / 0x1001d33dc`。
**3) `0x1001d2ec4`**（`08 4d 00 b0 00 35 45 f9 40 00 00 b4 c0 03 5f d6 fd 7b bf a9 fd 03 00 91 80 3d 00 90 00 60 04 91 a1 4a 00 90 21 e0 35 91 1e 90 1e 94 08 4d 00 b0 08 a1 29 91 00 fd 9f c8 fd 7b c1 a8 c0 03 5f d6`）—— 槽 `0x100b73a68`，`x0 = 0x100982118`，`x1 = 0x100b26d78`，`bl @0x1001d2eec`，`stlr @0x1001d2ef8`。
**4) `0x1001d2e84`**（`08 4d 00 b0 00 2d 45 f9 40 00 00 b4 c0 03 5f d6 fd 7b bf a9 fd 03 00 91 80 3d 00 90 00 00 05 91 a1 4a 00 90 21 e0 35 91 2e 90 1e 94 08 4d 00 b0 08 61 29 91 00 fd 9f c8 fd 7b c1 a8 c0 03 5f d6`）—— 槽 `0x100b73a58`，`x0 = 0x100982140`，`x1 = 0x100b26d78`，`bl @0x1001d2eac`，`stlr @0x1001d2eb8`。

**参数传递**：`x0` = 一致性记录（`adrp+add` 直出）、`x1` = `0x100b26d78`（BlockType 元数据）、**`x2` 全程未设**（`emitWitnessTableAccessorCall` 的第 3 参 `conditionalTables` 在该模板里被省了 —— `GenProto.cpp:1290-1300`；本记录 `NumConditionalRequirements=0`（flags 0x00030000），callee 不走条件一致性路径，故无影响）。
**被调**：`bl 0x100976f64` 处原字节 `30 0d 00 f0 10 aa 45 f9 00 02 1f d6` = `adrp x16,0x100b1d000; ldr x16,[x16,#0xb50]; br x16` = dyld stub → `r368_stubmap` 记 `0x100976f64 → _swift_getWitnessTable`，bind 槽 `0x100b1db50`。
**缓存槽**：`r389c_mem.py sec` = 4 个槽全在 **`__DATA.__data`**（sect_base `0x100b6a890`，size 0x43d9d；in_sec_off 0x93d0 / 0x9208 / 0x91d8 / 0x91c8），文件内容 8 B 全 `00`。

#### B. 与源码对照：这是 IRGen 的「懒惰见证表访问器」模板

- 生成点：`/tmp/irgen_dl/GenProto.cpp:1311-1336` `getWitnessTableLazyAccessFunction()` → `emitCacheAccessFunction(IGM, accessor, cacheVariable, IGM.WitnessTablePtrTy, CacheStrategy::Lazy, [&]{ … emitWitnessTableAccessorCall(…) })`。
- 访问器体：`/tmp/irgen_dl/MetadataRequest.cpp:2320-2500` `emitCacheAccessFunction()`：
  - `MetadataRequest.cpp:2401` `auto load = IGF.Builder.CreateLoad(cache);` —— **裸 load**；上面 `2385-2399` 的注释原文：*"any attempt to read from the metadata will be address-dependent on the loaded metadata pointer, which is sufficient to provide adequate memory ordering guarantees … Therefore, we can perform a completely naked load here. FIXME: Technically should be 'consume'…"* ⇒ 对应镜像里的 `ldr`（**不是** `ldar`/`ldapr`）。
  - `MetadataRequest.cpp:2404-2409` `CreateICmpEQ(load, null)` + `CreateCondBr` ⇒ 对应 `cbz`。
  - `MetadataRequest.cpp:2455-2462` `IGF.Builder.CreateStore(directResult, cache)->setAtomic(llvm::AtomicOrdering::Release);` —— 注释：*"This needs to be a store-release because it needs to propagate memory visibility to the other threads that can access the cache"* ⇒ 对应 `stlr`。
  - `MetadataRequest.cpp:2464-2472` phi 合并 ⇒ 对应 `cbz` 的两条路径都 `ret`。
- ⇒ 指令序 **逐条对得上**，镜像里那条 `stlr` 不是 CAS，是「发布」存。

#### C. OS 侧才是 CAS（`/tmp/rt_dl/Metadata.cpp:6413-6445`，`getNondependentWitnessTable`）

```cpp
  auto tablePtr = reinterpret_cast<std::atomic<WitnessTable*> *>(
                     conformance->getGenericWitnessTable()->PrivateData.get());
  auto existingTable = tablePtr->load(SWIFT_MEMORY_ORDER_CONSUME);      // 6421
  if (existingTable) return existingTable;                             // 6422-6424
  … allocator.Allocate(tableSize…) + instantiateWitnessTable(…) …      // 6427-6433
  WitnessTable *orig = nullptr;
  if (!tablePtr->compare_exchange_strong(orig, table, std::memory_order_release,
                                         SWIFT_MEMORY_ORDER_CONSUME)) { // 6437-6439
    allocator.Deallocate(buffer); return orig;                         // 6441-6443
  }
  return table;
```
入口条件在 `swift_getWitnessTable`（同文件 6447+）：`if (typeDescription && !typeDescription->isGeneric() && genericTable->PrivateData != nullptr) return getNondependentWitnessTable(...)`。BlockType 的 `Flags=0x52`（bit7 IsGeneric=0）、`ConformanceFlags=0x00030000`（`HasGenericWitnessTable=1`）⇒ 走这条。

#### D. 结论（判断成立，附 3 条补正）

1. **「镜像侧无原子操作」成立**：4 个取用器函数体各 0x40 B 内只有 1 条 `stlr`（release 存）与 1 条 `ldr`（裸载），**没有 `ldaxr/stlxr`（LDXR/STXR 独占对），没有 `casal/cas`**；真正的原子 RMW（`compare_exchange_strong`）在 libswiftCore 的 `getNondependentWitnessTable`，本镜像只有它的 dyld stub（`0x100976f64`）。⇒「并发等价性在 OS 侧」成立。
2. **镜像侧缓存是二级缓存**（在 runtime 的 `PrivateData` 缓存之前）：IRGen 先查自己的 `__DATA.__data` 槽，未命中才调 `swift_getWitnessTable`，后者再查 `GWT.PrivateData`（`__bss`，见补证19 §2.2）。
3. **竞态后果是良性的**（比补证19 §四-5 的表述更精确）：两个线程都未命中时**都会**进入慢路径、**都会**调一次 `swift_getWitnessTable`，但 runtime 的 CAS 保证两者拿到**同一个规范化指针**（输家 `return orig`），随后两次 `stlr` 写的是**同一个值** ⇒ 无撕裂（8 B 对齐单拷贝原子）、无指针分叉，代价只是重复一次调用与一次可丢弃的分配。
4. **读端裸 `ldr` 的正确性依据**写在 IRGen 注释里（`MetadataRequest.cpp:2385-2399`）：依赖「取到指针后按地址依赖使用」在 ARM 上的 ordering 规则；这是编译器对本镜像 **1829 处 `bl 0x100976f64`** 全部访问器的统一做法，不是本镜像的特例。

## 三、更正（旧报告修正）

| 编号 | 旧口径（出处） | **本轮更正** | 依据 |
|---|---|---|---|
| **更正 1** | 补证19 §2.3 D / §四-3「**为什么 146 个类型走 Anonymous 而 628 个直连 Module** 未证实（是否与 local/private/fileprivate 有关）」 | **闭合**：规则 =「Swift 类型自身 `private`/`fileprivate` 形参访问权，且不处于私有/局部上下文，且非 `@usableFromInline`」→ 父上下文换成 Anonymous。源码点 `GenDecl.cpp:903-908` + `Decl.cpp:4500-4503`。统计互证：146 组里 57 名的 `P33_` 私有判别符命中 vs 629 组 0 名命中；另有 77 个 Anonymous 的父是外层类型（子类型全是合成 `CodingKeys` 等嵌套私有类型），与「父 = 紧邻外层上下文描述符」逐条吻合 | §2.1 A-D |
| **更正 2** | 补证19 §2.3 D「145/146 后继回指，**唯一例外** `0x1009d7cb8` → 回指 Module」；§四-4「`0x1009d7cb8` 的唯一例外原因未查」 | **没有例外**：`0x1009d7cb8` 的子类型是 `0x1009d7e34`（`ReadOnlyPDFView`，Parent 回指 `0x1009d7cb8`，delta=+0x17c）；+8 处的 `0x1009d7cc0` 是 `EPUBTextAnnotation`（Parent 直连 Module）。正确表述：**146/146 有唯一子类型回指；145 个与子类型相邻，1 个相隔 0x17c** | §2.2 A-C |
| **更正 3** | 补证19 §四-5「取用器 `ldr+cbz+stlr` 与 `Metadata.cpp` 的 consume/release **语义上不完全等价**（两个线程可能都 `bl` 一次、**后写者覆盖**）」 | **等价性成立**：runtime 的 `compare_exchange_strong` 输家 `return orig`（`Metadata.cpp:6437-6443`）⇒ 两边 `stlr` 写的是**同一指针**，覆盖幂等、无撕裂；镜像侧裸 `ldr` 的依据写在 IRGen 注释里（`MetadataRequest.cpp:2385-2399`，地址依赖 ordering）。镜像侧确实无任何原子 RMW（无 ldaxr/stlxr/cas）这一点复验成立 | §2.4 B-D |
| **更正 4** | 补证19 §四-1「`r368_stubmap.json`（1863 条）里没有 `swift_conformsToProtocol*`、`swift_instantiate*` 之类 bind 槽」 | 范围扩到 **`r368_stubmap`(1863) + `r358_binds`(9546 槽) = 3239 个唯一导入符号**：`conformsToProtocol` 0、`getExistential` 0、`_swift_instantiate` 0、`getProtocol`/`protocolDescriptor` 0 仍成立；**但补上了补证19 未提的残余路径**：`_swift_dynamicCast` **353 处 `bl`**（stub `0x100976dcc`）＋ `_swift_dynamicCastClass` 462 处，libswiftCore 内部可借它们调 `swift_conformsToProtocol` 扫 `__swift5_proto` ⇒ 「死元数据」只能是**强推断**，不能闭合 | §2.3 C-D |
| **更正 5** | 补证19 §五 脚本清单：「`r392b_anon.py` → 输出 146 处 Anonymous 分布」 | **该脚本现状复跑不复现 146**：它扫的是 `__TEXT.__const`（`0x100979200..0x1009a8703`）不是 `__constg_swiftt`，且 `module_of()` 对越界 `cstr` 返回字符串 `'<oob>'`（非 None）而被计为命中 ⇒ 输出 **37 条噪声**（样本：`0x10097a318 flags=0x00070522 … Module "<oob>"`）。可复现 146 的是本轮 `r395b_samples.py` / `r395b_anon_rule.py`（扫 `__constg_swiftt`，严格过滤 `kind 0 + Parent=0 + Name 合法标识符`） | §2.1 C，§五 |
| **更正 6** | 补证19 §2.3 D「628 个直连 Module」 | 本轮同口径扫得 **629** 个（`__constg_swiftt` 内 type 且 Parent 解出合法 Module），差 1 个未定位来源；**对分类结论（0/629 命中私有判别符）无影响**。另补：本轮 146 组的子类型 kind 分布 = Struct 90 / Class 50 / Enum 6 | §2.1 C |
| **更正 7** | 隐含口径「类型描述符里应该有 mangled name（`TargetTypeGenericContextDescriptorHeader`）」 | **本版本 ABI 的 `TargetTypeGenericContextDescriptorHeader` 不含 mangled name**（`/tmp/_gh_Metadata.h:3849-3869`：只有 `InstantiationCache` + `DefaultInstantiationPattern` + `Base`），且非泛型类型描述符**不发射泛型头**（`GenMeta.cpp:564-566` `addGenericSignature()` 早退）⇒ 本镜像非泛型类型描述符恰 **0x1C B**、首尾相接（`0x1009d90fc` `BlockType` → `0x1009d9118` `BookFormat` → `0x1009d7134`… 逐条 0x1C 步进）。用「在类型描述符里找 `$s` mangled 名」的做法在本镜像**恒失败** | §一附、§2.1 C |

## 四、未证实

1. **Hashable 一致性 `0x100981850` 是否真死**（承 §2.3 D）：静态 4 路引用扫 0 + 3239 导入符号无 conformance 遍历入口，但存在 **353 处 `bl _swift_dynamicCast`**（+462 处 `_swift_dynamicCastClass`）这条 libswiftCore 内部路径。判据：对 353 个调用点的目标元数据参数做反查（看是否有 `any Hashable`/`AnyHashable`），或动态在 `swift_conformsToProtocol` 下断点看是否被以 `0x100981850` 为实参调用。
2. **libswiftCore 里的 `swift_getWitnessTable` / `getNondependentWitnessTable` 是否与本地副本 `Metadata.cpp:6413-6490` 一致**：镜像里只有 dyld stub（`0x100976f64` → bind 槽 `0x100b1db50`），CAS 指令在 OS 的 shared cache，静态取不到；§2.4 C 的对照只能建立在「上游源码 == 运行时版本」的假设上。
3. **6 个非 0x42 的 kind=2 记录**（2 个 `0xC2` isUnique+isGeneric、4 个 `0x02` isUnique=0）：`0xC2` 与 `AnonymousContextDescriptorBuilder.layout()` 的 `addGenericSignature()` 分支相符（Parent 为 txt_reader / ReadiumStreamer，+8 是 Extension 描述符）；`0x02` 四个与 `isUniqueDescriptor(){return true;}` 冲突，判为扫描假阳性但**未逐条排除**（其中一个 +8 解出 `0xfffffd14` 明显是垃圾）。
4. **146 组里未命中 `P33_` 集合的 89 个类型是否全是 private**：判据只能正向命中（57/146 命中，0/629 不命中）；要逐类型确认需重编/源码，本镜像内没有第二个 access-level 观测点（`AccessFunctionPtr` 有值与否不区分 access）。
5. **629 vs 628 的差值 1**：未定位（可能是补证19 当时用了不同的 Name 过滤或区间上界）。
6. **Anonymous 的 `isUnique=1` 在运行期是否真的被用于「类型身份唯一性检查」**：本轮只闭合「flags 0x42 的语义」，未找运行时消费方（`swift_getTypeByMangledName` 一类的查表路径）。

## 五、本轮新脚本清单（前缀 `r395b_`，均放 `/tmp/txtr/`）

| 文件 | 说明 | 关键产物 |
|---|---|---|
| `/tmp/txtr/r395b_anon_rule.py` | **条目 1**：在 `__TEXT.__constg_swiftt` 里按 strict 过滤（kind 0 + Parent=0 + Name 合法）扫 Anonymous 与类型描述符，分 A（Parent=Anonymous）/B（Parent=Module）两组，按 kind/isUnique/isGeneric/模块对比；并从全镜像 `33_<32hex>` 私有判别符名抽出 77 个类型名做命中率对照 | A=146（57 命中）/ B=629（0 命中）；A 的 flags 分布 `{0x42:146, 0x02:4, 0xC2:2}`；Anon 父为 Anon 的 11 处（含假阳性） |
| `/tmp/txtr/r395b_samples.py` | **条目 1 抽样表**：146 组抽 30 条，列 `anon 地址 / 子类型 desc / kind / flags / name / module / P33?`；顺带验证「每个 Anonymous 恰有 1 个子类型：146/146，子类型总数 146」 | 报告 §2.1 D 的 30 行表；模块分布 `txt_reader 121 / ReadiumShared 13 / ReadiumStreamer 4 / SwiftSoup 2 / ReadiumZIPFoundation 2 / ZIPFoundation 1 / ReadiumFuzi 1 / CryptoSwift 1 / CryptoSwiftResources 1` |
| `/tmp/txtr/r395b_exc.py` | **条目 2**：`0x1009d7cb8` 周边 8 B 对齐逐字解码、找 Parent==该 Anonymous 的类型描述符（得 `0x1009d7e34 ReadOnlyPDFView`，delta +380）、列 +8..子类型之间的全部描述符、列出同区 flags≠0x42 的 Anonymous，并跟踪嵌套 Anonymous 链（`0x1009d7ce8 → 0x1009d7bb0 EPUBTextAnchor → Module`，子 `0x1009d7cf0 CodingKeys`） | 例外消解；77 个「Parent=类型描述符」的私有嵌套 Anonymous |

本轮新取的源码/资料（`curl -sL --max-time 20`，GitHub 不稳但本轮一次成功）：
- `/tmp/_gh_Decl.cpp`（523525 B，上游 `lib/AST/Decl.cpp`）——`Decl::isOutermostPrivateOrFilePrivateScope()` 在 **:4500-4503**；`isInPrivateOrLocalContext` 在 **:4483-4498**（注释 :4481-4482「Returns true if one of the ancestor DeclContexts of this ValueDecl is either marked private or fileprivate or is a local context.」）。
- 已有副本复用：`/tmp/irgen_dl/GenDecl.cpp:903-908`、`GenMeta.cpp:556-563 / 564-566 / 789-872`、`GenProto.cpp:1274-1300 / 1311-1336`、`MetadataRequest.cpp:2320-2500`；`/tmp/rt_dl/Metadata.cpp:6395-6500`；`/tmp/_gh_Metadata.h:4119-4150 / 3849-3869`。

复现命令（不在 `/tmp/vr-tools`，不改 `进度.md`）：

```bash
cd /tmp/txtr
python3 r395b_samples.py                  # 条目1：146 组 + 30 条抽样表 + P33 命中统计
python3 r395b_anon_rule.py                # 条目1：A/B 两组对比（146 vs 629，57 vs 0）
python3 r395b_exc.py                      # 条目2：0x1009d7cb8 消解 + 嵌套 Anonymous 链
python3 r389c_ref850.py                   # 条目3：0x100981850 四路引用扫（本轮复跑：仅 __swift5_proto 槽）
python3 r326_dump.py 0x1001d6d48 0x1001d6d8c   # 条目4：取用器完整指令序（ret 用原字节补）
python3 r389c_mem.py sec 0x100b73c60 0x100b73a98 0x100b73a68 0x100b73a58   # 4 缓存槽 = __DATA.__data
rg -c 'bl\s+0x100976f64' full.asm         # 1829 处 _swift_getWitnessTable 调用点
```

（报告完 · 第 395 轮 B 支 · 补证20）


