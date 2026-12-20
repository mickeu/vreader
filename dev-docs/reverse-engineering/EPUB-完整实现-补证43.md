# 静页阅读反汇编取证 · EPUB 完整实现 补证43（第 393 轮 A 支）

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（上界 0x100977344）；函数边界只用 `/tmp/txtr/r176_fstarts.json`
- 承接：`EPUB-完整实现-补证42.md` §四 未证实 1 + §三 更正 + §五 脚本；`补证41.md` §四-1；`任务书-下一会话续跑.md`「关键 ABI / 解码规则」「379 起新增/更正规则」
- 本轮点名（4 条，只做这 4 条）：
  1. `Array<ContentAttribute>` 复用 `_$sBbWV+0x40` 的 IRGen 源码分支（补证42 §四-1）
  2. `ImageContentElement` / `SVGContentElement` 的 `attributes` FOV 偏移复核 + `ContentAttribute` size/字段
  3. `Locator`（desc `0x1009dd650`）字段表 + 访问器 `0x1004bdc00` 的 MetadataRequest 语义
  4. 补证42 新增口径「mangled 元组 label 在类型之后」的回归验证（`Role.quote` label 字节）+ 3 个 SingletonMetadataInitialization completer 归属复核

---

## 方法

- 每条结论给「地址 + 指令/字节原文 + 中文解释」，分入「闭合 / 强推断 / 未证实」。
- 规则沿用任务书：FOV_byte = md+0x10+8×NumKeyArguments；小串最高字节 = (判别<<4)|长度；symref 0x01/0x02；常量串指针 = 字符起点−0x20；TypeLayout 24 B。
- 新脚本前缀 `r393a_`，产物 `/tmp/txtr/r393a_*`。不碰 `/tmp/vr-tools`，不改 `进度.md`。

---

## 一、结论汇总

| # | 点名条目 | 结论 | 节 |
|---|---|---|---|
| 1 | `Array<ContentAttribute>` 复用 `_$sBbWV+0x40` 的 IRGen 分支 | **闭合**。`MetadataRequest.cpp:3956-3959` → `EmitTypeLayoutRef::visitType`（`MetadataRequest.cpp:3706-3729`）四段级联：①`IsWellKnownBuiltinOrStructralType(t)`（`IRGenModule.cpp:1446-1449`）②`getSingletonAggregateFieldType`（`GenType.cpp:2839-2878`）递归剥单字段 ③`emitFixedTypeLayout` ④`emitFromTypeMetadata`。`Array<ContentAttribute>` 走 ② 逐层剥到 `Builtin.BridgeObject`，再在递归里命中 ① 的 `T == Context.TheBridgeObjectType`（`IRGenModule.cpp:1448`）→ `emitFromValueWitnessTable`（`:3675-3678`）→ `getAddrOfValueWitnessTable`（`GenDecl.cpp:5725-5729`）→ `_$sBbWV` + `ValueWitness::First_TypeLayoutWitness`（index 8 = `Size` ⇒ `+0x40`，`MetadataRequest.cpp:3666-3673`）。**不是** Literal 记录：第 ③ 段从未到达。 | §2.1 |
| 2 | 两宿主 `attributes` 字段 FOV 复核 + `ContentAttribute` | **闭合（描述符/槽位）；FOV 数值 = 强推断（离线仿真）**。`ImageContentElement`(0x1009ddcd8) / `SVGContentElement`(0x1009ddd00) 字段与补证42 的 fieldTypes 槽 **4/4 逐一吻合**；静态 FOV 全 0（`md+0x10`=0，mi=1 懒布局）⇒ FOV 由 `swift_initStructMetadata` 运行期回填，本轮按 `Enum.cpp:400-430` + `Metadata.cpp performBasicLayout` 离线算出：Image `[0x00,0xd8,0x190,0x198]` size 0x1a8；SVG `[0x00,0xd8,0xe0,0xf0]` size 0x100；`Locator` `[0x00,0x30,0x58,0x68,0xa8]` size 0xd8。`ContentAttribute`(desc **0x1009dddd0**，非 0x1009dd64a) = 2 字段 `key: String` / `value: AnyHashable`，size=stride=56、align 8、静态 VWT `0x100b37ce8`。 | §2.2 |
| 3 | `Locator` 字段表 + `0x1004bdc00` 的 MetadataRequest 语义 | **闭合**。`Locator`(0x1009dd650) = `href: AnyURL` / `mediaType: MediaType` / `title: String?` / `locations: Locations` / `text: Text`（5 字段，FOVOff 2）。`0x1004bdc00` = `swift_getSingletonMetadata` 型访问器，缓存槽 **`0x100b84ae0`**（与描述符 `+0x1c` 的 Cache 指针逐字相同）；`w0=0x13f` = `MetadataRequest`(MetadataValues.h:2572-2610)：`State_bit=0/State_width=8`（:2578-2579）取 `0x3f`=`MetadataState::LayoutComplete`（:2543），`NonBlocking_bit=8`（:2587）取 `0x100`；`cmp x1,#0x3f; b.hi` 判 `MetadataResponse::State > LayoutComplete`（`Abstract=0xFF`，:2556）失败。 | §2.3 |
| 4 | mangled 元组 label 位置回归 + 3 个 Singleton completer 归属 | **闭合**。`Role.quote` 的载荷流 `0x100a8c746` 原字节 = `02 11 cd 08 00 | 53 67 | 31 32 "referenceUrl" 5f | 53 53 53 67 | 30 41 35 "Title" | 74` ⇒ **类型在前、`<len>label_` 在后**（`Sg12referenceUrl_` = `referenceUrl: URL?`）。`mangling.rst`（6.2.1 tag 本轮重下 `/tmp/txtr/r393a_mangling.rst`）只有 `type ::= type-list 't'  // tuple`（:847），**无 `tuple-element` 文法**，故该口径只能是实测口径。3 个 completer 归属 **全部无误**：`0x100089b3c`→`LocalPublicationView`(0x1009d7bf0)、`0x10008c6f4`→`ContinuousEPUBView`(0x1009d7c58)、`0x1000ecb18`→`PagedEPUBView`(0x1009d8290)（描述符扫全命中且唯一）。 | §2.4 |

**更正 2 条**（§三，含 1 条元数据指正：该「3 completer 归属表」不在补证42 §三，而出自补证38/进度）。**未证实 2 条**（§四）。

---

## 二、逐条证据

### 2.1 条目 1：`Array<ContentAttribute>` 为什么取 `&_$sBbWV + 0x40`（闭合）

#### 2.1.1 入口：`emitTypeLayoutRef`（`/tmp/irgen_dl/MetadataRequest.cpp:3954-3960`，逐字）

```cpp
llvm::Value *irgen::emitTypeLayoutRef(IRGenFunction &IGF, SILType type,
                                      MetadataDependencyCollector *collector) {
  auto request =
    DynamicMetadataRequest::getNonBlocking(MetadataState::LayoutComplete,
                                           collector);
  assert(request.canResponseStatusBeIgnored());
  return EmitTypeLayoutRef(IGF).visit(type.getASTType(), request);
}
```

⇒ 请求常量 = `NonBlocking | LayoutComplete` = **`0x13f`** —— 与镜像补全函数里 `mov w0, #0x13f; bl 0x1004bdc00` 逐位一致（§2.3）。

#### 2.1.2 四段级联（`MetadataRequest.cpp:3706-3729`，逐字 + 行号）

```cpp
3706: llvm::Value *visitType(CanType t, DynamicMetadataRequest request) {
3707:   auto silTy = IGF.IGM.getLoweredType(t);
3708:   auto &ti = IGF.getTypeInfo(silTy);
3710-3715:  // If the type is in the same source file, or has a common value
              // witness table exported from the runtime, we can project from the
              // value witness table instead of emitting a new record.
3716:   if (IGF.IGM.IsWellKnownBuiltinOrStructralType(t))
3717:     return emitFromValueWitnessTable(t);                       // ← 第 ① 档
3719-3720:  // If the type is a singleton aggregate, the field's layout is equivalent
              // to the aggregate's.
3721:   if (SILType singletonFieldTy = getSingletonAggregateFieldType(IGF.IGM,
3722:                                          silTy, ResilienceExpansion::Maximal))
3723:     return visit(singletonFieldTy.getASTType(), request);      // ← 第 ② 档（递归）
3725:   // If the type is fixed-layout, emit a copy of its layout.
3726:   if (auto fixed = dyn_cast<FixedTypeInfo>(&ti))
3727:     return IGF.IGM.emitFixedTypeLayout(t, *fixed);             // ← 第 ③ 档（Literal 24B 记录）
3729:   return emitFromTypeMetadata(t, request);                     // ← 第 ④ 档（运行期 md）
```

`EmitTypeLayoutRef` 类体内**没有** `visitStructType/visitNominalType` 覆写（本轮 `grep -n 'visitType\|visitStructType\|visitNominalType'`：该区间只有 `:3706 visitType`、`:3848 visitTupleType`、`:3731+ visitAnyFunctionType/visitSILFunctionType`），⇒ 任何 struct/enum 名义类型都进 `visitType` 这条级联。

#### 2.1.3 第 ② 档的剥层条件（`GenType.cpp:2839-2878`，逐字）

```cpp
2839: SILType irgen::getSingletonAggregateFieldType(IRGenModule &IGM, SILType t,
2840:                                               ResilienceExpansion expansion) {
2841:   if (auto tuple = t.getAs<TupleType>())
2842:     if (tuple->getNumElements() == 1)
2843:       return t.getTupleElementType(0);
2845:   if (auto structDecl = t.getStructOrBoundGenericStruct()) {
2848-2849:    if (IGM.isResilient(structDecl, expansion)) return SILType();
2852-2853:    if (structDecl->hasUnreferenceableStorage() || structDecl->hasClangNode()) return SILType();
2856-2857:    if (AA || RawLayout) return SILType();    // AlignmentAttr / RawLayoutAttr
2860:    auto allFields = structDecl->getStoredProperties();
2862:    if (allFields.size() == 1) {
2863:      auto fieldTy = t.getFieldType(allFields[0], ...);
2871:      if (!IGM.isTypeABIAccessible(fieldTy)) return SILType();
2872:      if (fieldTy.isMoveOnly() != t.isMoveOnly()) return SILType();
2874:      return fieldTy;                           // ← 剥一层
2876:    }
2878:  }
```

判定条件闭式（对 `Array<τ>`）：非 tuple；是 struct；`!isResilient`（Array/@frozen 在 stdlib 编译期即为非 resilient）；无 unreferenceable storage / ClangNode / Alignment / RawLayout 属性；`getStoredProperties().size() == 1`。命中后 **递归 `visit`** 该唯一字段类型。

剥层链（stdlib 字段名由 0x100995f18 的 mangled 串旁证：`Array<ContentAttribute>` 的 type 串是 `Sa y<SR1 0x1009dddd0>G`，见补证42 §2.1.2）：

```
Array<ContentAttribute>                 → 唯一存储属性 _buffer : _ArrayBuffer<ContentAttribute>   （② 递归）
_ArrayBuffer<ContentAttribute>          → 唯一存储属性 _storage : _BridgeStorage<__ContiguousArrayStorageBase>  （② 递归）
_BridgeStorage<__ContiguousArray…>      → 唯一存储属性 rawValue : Builtin.BridgeObject             （② 递归）
Builtin.BridgeObject                    → ① IsWellKnownBuiltinOrStructralType == true → emitFromValueWitnessTable
```

（每个中间层都必须是「单存储属性、非 resilient、无自定义布局属性」——本镜像的复现证据是：**最终产物只有 `&_$sBbWV+0x40` 一条**，若任一层断裂，第 ③ 档就会在 `__const` 生成 24 B `TypeLayout` 记录或调 `emitFromTypeMetadata`，而 `0x1004f3fec` / `0x1004f4c18` 里既没有 24 B 记录地址、也没有 metadata 访问器调用。）

#### 2.1.4 第 ① 档的名单命中（`IRGenModule.cpp:1446-1450`，逐字）

```cpp
1446: bool IRGenModule::IsWellKnownBuiltinOrStructralType(CanType T) const {
1447:   if (T == Context.TheEmptyTupleType || T == Context.TheNativeObjectType ||
1448:       T == Context.TheBridgeObjectType || T == Context.TheRawPointerType ||
1449:       T == Context.getAnyObjectType())
1450:     return true;
```

⇒ **`Builtin.BridgeObject` 在名单第 3 位**（`:1448`）。这也解释了为什么 `Array<τ>` 的布局被当成 8 B 单字引用型：`Builtin.BridgeObject` 的 KnownMetadata VWT = `_$sBbWV`（`/tmp/rt_dl/KnownMetadata.cpp:119` `using Bb = BridgeObjectBox;`），`size/stride = 8`。

#### 2.1.5 从 `emitFromValueWitnessTable` 到 `+0x40`（`MetadataRequest.cpp:3666-3678`，逐字）

```cpp
3666: llvm::Value *emitFromValueWitnessTablePointer(llvm::Value *vwtable) {
3667:   llvm::Value *indexConstant = llvm::ConstantInt::get(IGF.IGM.Int32Ty,
3668:                            (unsigned)ValueWitness::First_TypeLayoutWitness);
3669:   return IGF.Builder.CreateInBoundsGEP(IGF.IGM.Int8PtrTy, vwtable, indexConstant);
3670: }
3675: llvm::Value *emitFromValueWitnessTable(CanType t) {
3676:   auto *vwtable = IGF.IGM.getAddrOfValueWitnessTable(t);
3677:   return emitFromValueWitnessTablePointer(vwtable);
3678: }
```

`ValueWitness::First_TypeLayoutWitness` = **`Size`（index 8，补证41 §2.1.2 已逐字取 `include/swift/IRGen/ValueWitness.h:66-72`）** ⇒ GEP 8 字节步长 × 8 = **`+0x40`**。
`getAddrOfValueWitnessTable` 的实体在 `/tmp/irgen_dl/GenDecl.cpp:5725-5729`：`LinkEntity::forValueWitnessTable(concreteType)` → `getAddrOfLLVMVariable` ⇒ 对 `Builtin.BridgeObject` 链接到 runtime/stdlib 提供的符号 **`_$sBbWV`**（不是本地生成的 24 B 常量）。
镜像侧逐字（`0x1004f3fec` / `0x1004f4c18`，补证42 §2.1.1 已抄录）：

```
1004f3fec: adrp x8, 0x100b1c000 ; 1004f3ff0: ldr x8,[x8,#0x528]   ; GOT 0x100b1c528 → _$sBbWV
1004f3ffc: add x4, x8, #0x40                                       ; emitFromValueWitnessTablePointer(+0x40)
```

**结论（闭式）**：`Array<ContentAttribute>` 字段的 TypeLayout 指针 = `&_$sBbWV + 0x40`，因为
`visitType(Array<ContentAttribute>)` → ② `getSingletonAggregateFieldType` 三次递归剥单字段 → `visitType(Builtin.BridgeObject)` → ① 名单命中 → `emitFromValueWitnessTable(Builtin.BridgeObject)` → `&_$sBbWV` + `8×sizeof(void*)`。**与「Literal 记录 / 别的 VWT」无关**：第 ③ 档 `emitFixedTypeLayout`（会写 24 B 常量记录）在 BridgeObject 这一层就已被 ① 短路。补证42 §四-1 转**闭合**。

### 2.2 条目 2：两宿主 `attributes` 槽复核 + FOV 表 + `ContentAttribute`（闭合 / FOV 强推断）

#### 2.2.1 三个描述符头（本轮直读，逐字）

```
desc 0x1009ddcd8 ImageContentElement  flags=0x10051 kind=17(struct) mi=1  FOVOff=2  FD=0x1009ddcf0
     +0x1c cache→0x100b85700  +0x20 incomplete→0x100b85720  +0x24 complete→0x1004f3fec
desc 0x1009ddd00 SVGContentElement    flags=0x10051 kind=17(struct) mi=1  FOVOff=2  FD=0x1009ddd18
     +0x1c cache→0x100b85798  +0x20 incomplete→0x100b857b8  +0x24 complete→0x1004f4c18
desc 0x1009dddd0 ContentAttribute     flags=0x00051 kind=17(struct) mi=0  FOVOff=2  FD=0x1009ddde6
     （mi=0 ⇒ 静态 metadata，无 completer）
```

静态 metadata 字（`0x100b85720` / `0x100b857b8`）：`[md]=0x200`（Struct kind）、`[md+8]=0x00300000009ddcd8`（描述符）、**`[md+0x10]=[md+0x18]=0`** ⇒ 静态 FOV 全 0，字段偏移只在 `swift_initStructMetadata` 运行期写入（mi=1 的既有口径）。

#### 2.2.2 槽位与字段 4/4 复核（补证42 §2.1.3 的结论**无误**）

| 宿主 | fieldTypes 槽（completer 压栈值） | 字段表（FieldDescriptor，`r389a_ty2.py --fields`） | 吻合 |
|---|---|---|---|
| `ImageContentElement` | `[0]=&LocatorVWT.size`；`[1]=0x100995ec8`；`[2]=&_$sBbWV+0x40`；`[3]=0x100995f18` | `0 locator: Locator`；`1 embeddedLink: Link`；`2 attributes: Array<ContentAttribute>`；`3 caption: String?` | 4/4 ✔ |
| `SVGContentElement` | `[0]=&LocatorVWT.size`；`[1]=&_$sBbWV+0x40`；`[2]=0x100995f48`；`[3]=0x100995f18` | `0 locator: Locator`；`1 attributes: Array<ContentAttribute>`；`2 svg: String`；`3 caption: String?` | 4/4 ✔ |

24 B 记录直读（本轮复核，逐字）：`0x100995ec8` size/stride `0xb8`、flags `0x02030007`、xi `0x7fffffff`（= `Link`，184 B）；`0x100995f18` `0x10/0x10`、`0x02210007`、`0x7ffffffe`（`Optional<String>`）；`0x100995f48` `0x10/0x10`、`0x00010007`、`0x7fffffff`（`String`）。

⇒ **`attributes` 的布局来源 = `&_$sBbWV+0x40`（8 B 单字引用型）**，与 §2.1 的 IRGen 分支一致（`Array<ContentAttribute>` 在 IRGen 眼里就是一层层的单字段包装，最内层 `Builtin.BridgeObject`）。

#### 2.2.3 `ContentAttribute`（desc **0x1009dddd0**）

```
desc 0x1009dddd0 ContentAttribute flags=0x51 kind=struct FD=0x100aac4e0 recsize=0xc NumFields=2
  0 flags=0x0000 key    name@0x100a9ac0b stream@0x100a8e1b4  SS                       → key: String
  1 flags=0x0000 value  name@0x100a9ac0f stream@0x100a8c8d2  <SR2 0x100b1d078 _$ss11AnyHashableVMn>  → value: AnyHashable
静态 VWT 0x100b37ce8: size=0x38(56) stride=0x38 flags 0x00030007 align 8
```

自洽校验：`String` 16 B @0x00 + `AnyHashable` 40 B @0x10 = **56** = size ✔（FOV `[0x00, 0x10]`）。**注意**：补证43 任务里猜的 `0x1009dd64a` 不是描述符（描述符区 0x1009dd6xx 起为 4 字节对齐的 0x51/0x52 首字），正解是 `0x1009dddd0`（补证42 §2.1.2 的 `attributes` 类型流里本就写着 `<SR1 0x1009dddd0 (struct,ContentAttribute)>`）。

#### 2.2.4 `Locator` 的 size 来源（`MediaType=40` / `Locations=64` / `Text=48` / `AnyURL=41`）

`Locator` 自己的 completer（`0x1004c6e28`，36 指令，本轮 `r386b_fn.py` 全文）：

```
1004c6e3c: mov w0, #0x13f ; bl 0x1005b3e04      ; AnyURL 的 metadata 访问器（desc 0x1009e0ce4，见 §2.3.3）
1004c6e4c: ldur x8,[x0,#-0x8] ; add x8, x8, #0x40   ; fieldTypes[0] = AnyURL 的 TypeLayout
1004c6e50..6e6c: x9=0x100994b60  x10=0x100994b78  x11=0x100994b90  x8'=0x100994ba8
1004c6e6c: stp x8, x9, [sp, #0x8]     ; [0]=AnyURL, [1]=0x100994b60
1004c6e70: stp x10, x11, [sp, #0x18]  ; [2]=0x100994b78, [3]=0x100994b90
1004c6e7c: str x8, [sp, #0x28]        ; [4]=0x100994ba8
1004c6e84: add x4, x19, #0x10 ; mov w1,#0x100 ; mov w2,#0x5 ; bl 0x100976fb8   ; swift_initStructMetadata(md,0x100,5,…)
```

四条 24 B 记录（本轮直读）：`0x100994b60` = `0x28/0x28` flags `0x02030007` xi `0x7fffffff`（`mediaType: MediaType`，40 B）；`0x100994b78` = `0x10/0x10` flags `0x02210007` xi `0x7ffffffe`（`title: String?`）；`0x100994b90` = `0x40/0x40` flags `0x00030007` xi `0x7fffffff`（`locations: Locations`，64 B）；`0x100994ba8` = `0x30/0x30` flags `0x02030007` xi `0x7ffffffe`（`text: Text`，48 B）。

`AnyURL`（enum desc 0x1009e0ce4，2 case）：`absolute(any P…)` / `relative(RelativeURL)`；completer `0x1005b562c`：`payloadLayouts = [0x10099c360, &URLVWT.size]`（`0x1009724e8` = `_$s10Foundation3URLVMa`）。`0x10099c360` 直读 = `0x28/0x28` flags `0x00030007` xi `0x7fffffff`（存在容器 40 B；其描述符 `0x1009e0c14` kind 3 = Protocol，跳过 `Kind` 判据）；`Foundation.URL` = 16 B。⇒ 多载荷 enum 布局（`/tmp/rt_dl/Enum.cpp:400-430`）：`payloadSize = max(40,16) = 40`，`tagCounts = getEnumTagCounts(40, 0, 2)` ⇒ `numTagBytes = 1`（2 个载荷 case 需 1 位/1 字节档）⇒ **`size = 40 + 1 = 41`，stride = alignTo(41,8) = 48，align 8**。`RelativeURL`（desc 0x1009e0d0c）= 单字段 `url: URL`（16 B）。

#### 2.2.5 FOV / size 表（离线仿真 `performBasicLayout`：`size=0; for i: size=alignUp(size,align_i); FOV[i]=size; size+=size_i; stride=alignUp(size,alignMax+1)`）

| 类型 | size | stride | align | FOV（字节） |
|---|---|---|---|---|
| `ContentAttribute` (0x1009dddd0) | **0x38 = 56**（实测 VWT） | 56 | 8 | `[0x00 key, 0x10 value]`（实测算术 16+40=56 吻合） |
| `Locator` (0x1009dd650) | **0xd8 = 216** | 216 | 8 | `[0x00 href, 0x30 mediaType, 0x58 title, 0x68 locations, 0xa8 text]` |
| `ImageContentElement` (0x1009ddcd8) | **0x1a8 = 424** | 424 | 8 | `[0x00 locator, 0xd8 embeddedLink(Link,184), 0x190 attributes, 0x198 caption]` |
| `SVGContentElement` (0x1009ddd00) | **0x100 = 256** | 256 | 8 | `[0x00 locator, 0xd8 attributes, 0xe0 svg(String,16), 0xf0 caption]` |

（对齐细节：`href` 41 B → 下一字段 `mediaType` 对齐 8 = 0x30；`embeddedLink` 0xd8+0xb8 = 0x190 恰为 `attributes` 起点；`caption` 0x198+0x10 = 0x1a8 即 size。）

**未证实 1（§四）**：`getEnumTagCounts` 的函数体本轮未逐字取到（`Enum.cpp` 内只有调用点，定义在未下载的 `include/swift/ABI/Enum.h`）。若 `numTagBytes` 对 2 载荷另有「借用载荷空余位」分支，`AnyURL` 可能取 40 B 而非 41，`Locator` 的 FOV 会整体前移 8 B（`[0x00,0x28,0x50,0x60,0xa0]`、size 0xd0）——**但 `ContentAttribute` 56 B 与两宿主 4/4 槽位不受影响**。

### 2.3 条目 3：`Locator` 字段表 + 访问器 `0x1004bdc00` 的 MetadataRequest 语义（闭合）

#### 2.3.1 `Locator` 字段表（`r389a_ty2.py --fields 0x1009dd650`，逐字）

```
desc 0x1009dd650 Locator flags=0x10051 kind=struct FD=0x100aabd08 recsize=0xc NumFields=5 FOVOff=2
  0 flags=0x0002 href       name@0x100a9a810 stream@0x100a8c25c  <SR2 0x100b18898 REBASE→0x1009e0ce4 (enum,AnyURL)>
  1 flags=0x0002 mediaType  name@0x100a9a815 stream@0x100a8c3aa  <SR2 0x100b18930 REBASE→0x1009dfb84 (struct,MediaType)>
  2 flags=0x0002 title      name@0x100a9a81f stream@0x100a8bb72  SSSg      → String?（Optional<String>，0x100994b78 同值）
  3 flags=0x0002 locations  name@0x100a9a825 stream@0x100a8c182  <SR2 0x100b188d0 REBASE→0x1009dd678 (struct,Locations)>
  4 flags=0x0002 text       name@0x100a9a82f stream@0x100a8c3b0  <SR1 0x1009dd694 0x1009dd694 (struct,Text)>
```

`flags=0x0002` = `FieldRecordFlags::IsVar`（任务书 378 口径：`include/swift/RemoteInspection/Records.h:32-39`）⇒ 5 个全是 `var` 存储属性（struct 的常规字段）。描述符 `+0x1c` Cache 指针 = **`0x100b84ae0`**（本轮直读，见 §2.3.2 交叉验证）。

#### 2.3.2 访问器 `0x1004bdc00`（逐字 + 语义）

```
1004bdc00: mov  x8, x0
1004bdc04: adrp x9, 0x100b84000
1004bdc08: ldr  x0, [x9, #0xae0]        ; 缓存槽 0x100b84ae0 == Locator 描述符 +0x1c 的 Cache 指针（逐字对上）
1004bdc0c: cbz  x0, 0x1004bdc18
1004bdc10: mov  x1, #0x0                ; 命中：x1 = MetadataResponse::State = Complete(0)
1004bdc14: ret
1004bdc18: stp  x29, x30, [sp, #-0x10]!
1004bdc20: adrp x1, 0x1009dd000
1004bdc24: add  x1, x1, #0x650          ; x1 = 0x1009dd650 = Locator 的 TypeContextDescriptor
1004bdc28: mov  x0, x8                  ; x0 = 传入的 MetadataRequest
1004bdc2c: bl   0x100976eec             ; _swift_getSingletonMetadata（r368_stubmap.json）
```

⇒ `0x1004bdc00` = **`Locator` 的 metadata accessor**（`swift_getSingletonMetadata(request, desc)` 的双返回 `(x0=metadata, x1=MetadataResponse::State)` 约定）。补证42 §2.1.5 的定名本轮**逐字复核无误**（新增证据：Cache 槽 `0x100b84ae0` 与描述符 `+0x1c` 相同）。

#### 2.3.3 `w0 = 0x13f` 的位域语义（`/tmp/txtr/r386b_MetadataValues.h`，逐字行号）

```
2492: enum class MetadataState : size_t {
2543:   LayoutComplete = 0x3F,
2556:   Abstract = 0xFF,          // 「比 LayoutComplete 更差」的终态
2572: class MetadataRequest : public FlagSet<size_t> {
2578:     State_bit = 0,
2579:     State_width = 8,
2587:     NonBlocking_bit = 8,
2599:   FLAGSET_DEFINE_FIELD_ACCESSORS(State_bit, State_width, State, …)
2605:   FLAGSET_DEFINE_FLAG_ACCESSORS(NonBlocking_bit, NonBlocking, …)
```

`0x13f` = `0b1_0011_1111` → `State = 0x3F = LayoutComplete`、`NonBlocking = 1`。来源同 `MetadataRequest.cpp:3956-3958` 的 `DynamicMetadataRequest::getNonBlocking(MetadataState::LayoutComplete, collector)` —— 即 IRGen 在 `emitTypeLayoutRef` 里喂给访问器的**同一个常量**（补证42 §三-3 的口径本轮由「位域值吻合」升级为「源码同一常量 + 位域行号」）。

`cmp x1, #0x3f; b.hi`（`0x1004f4c58`、`0x1004c6e44`、`0x1004f65ac`…）：`x1` = `MetadataResponse::State`。`> 0x3f` 即「连 LayoutComplete 都没达到」（`Abstract = 0xFF` 等）⇒ 走失败分支 `mov w1, #0x3f`（返回「未完成」）并放弃本次补全；`<= 0x3f` 才继续 `ldur x8,[x0,#-8]` 取 VWT。

### 2.4 条目 4：label 位置回归 + 3 个 completer 归属（闭合）

#### 2.4.1 原字节（本轮 `D[addr]` 直读，逐字节）

```
Role.quote     0x100a8c746: 02 11 cd 08 00 | 53 67 | 31 32 72 65 66 65 72 65 6e 63 65 55 72 6c 5f | 53 53 53 67 | 30 41 35 54 69 74 6c 65 | 74
                即  <SR2 +0x8cd11 → Foundation.URL>  Sg   "12referenceUrl"  _             SS Sg        0A 5Title       t
Role.heading   0x100a8c8b4: 53 69 35 6c 65 76 65 6c 5f 74 00          = Si 5level_ t
missingFile    0x100a910be: 53 53 34 70 61 74 68 5f 74 00             = SS 4path_ t
parseFailure   0x100a917c4: 02 93 7c 08 00 33 75 72 6c 5f 02 b1 be 08 00 5f 70 53 67 74
                             = <SR2→URL> 3url_ <SR2→Error>_p Sg t
```

读法（逐字节可验）：`53 67` = `Sg`（Optional 后缀，作用在其**前面**的 `02 11 cd 08 00` SR2 = `Foundation.URL` 上）；随后 `31 32` = 长度 12 + `referenceUrl` + `5f`(`_`) = **标签**；再 `53 53 53 67` = `SS`+`Sg` = `Optional<String>`（第 2 个元素）；随后 `30 41 35 54 69 74 6c 65`（`0A` + `5Title`，替换表编码的 `title` 标签）；末 `74` = `t`（tuple 终结符）。
⇒ **标签一律写在元素类型之后**（`<type> <len><label> _`），顺序 = `[类型][标签] [类型][标签] t` ⇒ `quote((referenceUrl: URL?, title: String?))`。补证42 §三-8 的口径**回归通过**（4 条样本：`referenceUrl` / `title` / `level` / `path` 全部类型在前、标签在后）。

#### 2.4.2 `mangling.rst` 侧（本轮重下 `/tmp/txtr/r393a_mangling.rst`，76,340 B，swift-6.2.1-RELEASE）

```
grep -n 'tuple-element|tuple-type|tuple-element-name' r393a_mangling.rst  →  0 命中
grep -n -i 'tuple' r321_mangling.rst  →  800: params-type ::= type 'z'? 'h'?
                                         847: type ::= type-list 't'   // tuple
```

⇒ 官方文法把 tuple 写成 `type ::= type-list 't'`，**未给 `tuple-element ::= tuple-element-name? type` 这一层**（该写法在 6.2.1 tag 的文档里不存在）。因此「label 在类型之后」只能在**实测口径**层面成立（本轮 4 条原字节 + 补证42 的 6 条交叉校准）。凡后续解 enum payload / 元组，一律按 `[type][len label_]` 解析。

#### 2.4.3 三个 SingletonMetadataInitialization completer 的归属复核（全部无误）

本轮按「扫 `0x1009d0000..0x1009f0000` 描述符区、`flags&0x1f∈{16..20}` 且 `mi==1`、取 `desc+0x24` rel32」重扫，命中（唯一，各 1 条）：

```
0x100089b3c → desc 0x1009d7bf0  LocalPublicationView  flags 0x10051
0x10008c6f4 → desc 0x1009d7c58  ContinuousEPUBView    flags 0x10051
0x1000ecb18 → desc 0x1009d8290  PagedEPUBView         flags 0x10051
（顺带命中本轮：0x1004f3fec→ImageContentElement、0x1004f4c18→SVGContentElement、0x1004c6e28→Locator）
```

与 `进度写入-补证38.md:53` / `进度.md`（390b 行）/ `补证34` 的归属**逐条一致**。

---

## 三、更正

1. **「3 个 SingletonMetadataInitialization completer 在补证42 更正表」这一指认本身需更正出处**：补证42 §三（8 条）里**没有**这张表；该归属最早出自 `进度写入-补证38.md:53` 与 `进度.md` 390b 摘要（`0x10008c6f4/0x100089b3c/0x1000ecb18` ↔ `ContinuousEPUBView/LocalPublicationView/PagedEPUBView`）。本轮已独立重扫复核，**归属无误**（§2.4.3）。
2. **`ContentAttribute` 的描述符 = `0x1009dddd0`**（不是任务文本里猜的 `0x1009dd64a`；后者不是描述符起点）。`0x1009dd64a` 附近的 `0x1009dd650` 是 `Locator`（Locator 描述符 8 B 头 + 名称 rel32 就压在 `0x1009dd64a..0x1009dd650` 区间）。
3. **补证42 §四-1 转闭合**：见 §2.1（源码 5 处逐字 + 四段级联判据闭式）。
4. **补证42 §三-8 的 label 口径**：由「mangling.rst 未给 tuple-element 文法 + 实测校准」补上一层更准确的表述——**6.2.1 tag 的 Mangling.rst 根本没有 `tuple-element` 产生式**（只有 `type ::= type-list 't'`，`r321_mangling.rst:847` / `r393a_mangling.rst` 同），故该口径的**唯一**依据是原字节（§2.4.1）。
5. **补证42 §2.1.4 的 `xi` 表**：本轮补入 `0x100994b60`(0x28) / `0x100994b78`(0x10, 0x02210007, xi 0x7ffffffe) / `0x100994b90`(0x40) / `0x100994ba8`(0x30, 0x02030007, xi 0x7ffffffe) / `0x10099c360`(0x28, flags 0x00030007) 五条；其中 `0x100994b78` 与 `0x100995f18` 同值（都是 `Optional<String>`），构成第二条同值互证。
6. **补证42 §2.1.5 的 `0x1004bdc00`**：定名不变（`Locator`），新增 Cache 槽 `0x100b84ae0` == 描述符 `+0x1c` 的逐字一致证据。

---

## 四、未证实 / 待验证

1. **`getEnumTagCounts` 函数体未逐字取到**（`/tmp/rt_dl/Enum.cpp` 只有调用点 `:143 / :244 / :405 / :472`，定义在未下载的 `include/swift/ABI/Enum.h`）。本报告按「2 载荷 case ⇒ `numTagBytes=1`」推得 `AnyURL` size=41；若该函数对多载荷另有「借载荷空余位」分支，则 `AnyURL` 可能为 40 B，`Locator` FOV 整体前移 8 B（`[0x00,0x28,0x50,0x60,0xa0]`，size 0xd0），image/SVG 两宿主的 FOV 亦随之各前移 8 B。**不影响**：`ContentAttribute` 56 B、两宿主 4/4 槽位、`attributes = &_$sBbWV+0x40`。
2. **`AnyURL.absolute` 的载荷存在类型（desc `0x1009e0c14`，kind 3 Protocol）的名字未解**：只取到 TypeLayout 记录 `0x10099c360` size 0x28；协议名可从 `0x1009e0c14` 的名称 rel32 再读（本轮未做，属可选）。
3. `0x1004f6580`（`Role` completer）里的 `0x1004f6608` 内联访问器返回的 `Optional<URL>` 与 `0x100995f18` 的关系维持补证42 结论（本轮未重跑，无冲突）。

---

## 五、脚本清单（前缀 `r393a_`）与产物

| 脚本 / 产物 | 作用 |
|---|---|
| `/tmp/txtr/r393a_mangling.rst` | 本轮重下 `docs/ABI/Mangling.rst`（swift-6.2.1-RELEASE，76,340 B）：确认无 `tuple-element` 产生式，仅 `type ::= type-list 't'` |
| 一次性内联脚本（未落盘，命令见会话） | (1) 5 个描述符头直读（flags/kind/mi/FOVOff/`+0x1c` `+0x20` `+0x24` rel32 → cache/incomplete/completer）；(2) 24 B TypeLayout 记录直读（`0x100994b60/b78/b90/ba8`、`0x100995ec8/f18/f48`、`0x1009a3af0/b08`、`0x10099c360`）；(3) 静态 metadata 三字直读（`0x100b85720` / `0x100b857b8` / `0x100b84b00`）证明 FOV 静态全 0；(4) `Role.quote/heading`、`missingFile`、`parseFailure` 四条 mangled 流原字节 dump；(5) 描述符区 0x1009d0000..0x1009f0000 扫 `+0x24` 得 6 个 completer 归属 |

- 复用（未改）：`r176_fstarts.json`、`r358_binds.json`、`r368_stubmap.json`、`r389a_ty2.py`（`--fields`）、`r386b_fn.py`（抽函数）、`r387c_fov.py`（desc 模式取静态 VWT/size）、`r386b_MetadataValues.h`（MetadataRequest/MetadataState 行号）；源码 `/tmp/irgen_dl/`（`MetadataRequest.cpp`、`GenType.cpp`、`IRGenModule.cpp`、`GenDecl.cpp`、`GenType.h`）、`/tmp/rt_dl/Enum.cpp`。
- 本轮未改 `进度.md`，未触碰 `/tmp/vr-tools`。
- 结稿：第 393 轮 A 支（补证43）。点名 4 条**全部闭合**（条目 2 的 FOV 数值为离线仿真、单列未证实边界 1 条）；未证实 2 条（+可选 1）。
