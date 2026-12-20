# 静页阅读反汇编取证 · EPUB 完整实现 补证40（第 384 轮 B 支）

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（上界 0x100977344）；函数边界只用 `/tmp/txtr/r176_fstarts.json`
- 承接：`EPUB-完整实现-补证39b.md` §四 未证实 1 / 2 / 4 / 5
- 本轮点名（4 条，只做这 4 条）：
  1. `yyc` 的精确 mangling 与 `_$syycWV` 的 VWT 槽
  2. 载荷 `<?0x1009d7bcc>` / `<?0x1009d7bb0>` 描述符名与字段列表
  3. `ReaderCatalogList` FOVOff=6 vs NumParams=2
  4. 66 条 `flags&0x00200000 && xi==0x7ffffffe` 记录的全量映射统计

---

## 方法

- 每条结论给「地址 + 指令/字节原文 + 中文解释」，分入「闭合 / 强推断 / 未证实」。
- mangling 语法查 `/tmp/txtr/r321_mangling.rst`（行号 = 该文件行）；IRGen 源码 `/tmp/irgen_dl/`；runtime 源码 `/tmp/rt_dl/`。
- 新脚本前缀 `r384b_`，产物 `/tmp/txtr/r384b_*`。不碰 `/tmp/vr-tools`，不改 `进度.md`。

---

## 一、结论汇总

| # | 点名条目 | 结论 | 节 |
|---|---|---|---|
| 1 | `yyc` mangling / `_$syycWV` VWT 槽 | **闭合**。`yyc` = `() -> ()`（escaping/thick 函数类型：result-type `y` + params-type `y` + `c`）；`_$syycWV` = `mangleTypeSymbol(yyc, "WV")`；`+0x40` = `ValueWitness::First_TypeLayoutWitness` = **size 槽**（16 B）。 | §2.1 |
| 2 | `<?0x1009d7bcc>` / `<?0x1009d7bb0>` | **闭合**。`0x1009d7bcc` = struct **`EPUBSelectionContext`**（3 字段）；`0x1009d7bb0` = struct **`EPUBTextAnchor`**（5 字段）；嵌套符号引用 `0x1009d7d0c` = struct `EPUBNoteRequest`。三者都是非泛型、非 resilient 本地 struct（FOVOff=2、MetadataInitialization=0）。 | §2.2 |
| 3 | `ReaderCatalogList` FOVOff=6 vs NumParams=2 | **闭合，无矛盾（旧公式缺项）**。FOVOff 单位是字（8 B），真值 = `2 + NumParams + R0`（R0 = 协议一致性要求条数）= 2 + 2 + 2 = 6 ⇒ `md+0x30`，与 completer 的 `add x4, x19, #0x30`、runtime 的 `asWords + offset` 三方一致。校准式：`FOV_byte = md + 0x10 + 8×NumParams + 8×R0`。 | §2.3 |
| 4 | 66 条全量映射统计 | 见 §2.4 与 §四。 | §2.4 |

---

## 二、逐条证据

### 2.1 条目 1：`yyc` 的精确 mangling 与 `_$syycWV` 的 VWT 槽（闭合）

结论：`yyc` 是 **type** mangling 本体（`() -> ()`）；`_$syycWV` 是同一 type 加 `WV` 后缀的全局符号（Value Witness Table）；`+0x40` 是该 VWT 的 **size** 槽。

(a) mangling 语法，`/tmp/txtr/r321_mangling.rst`：

```
:213   global ::= type 'WV'                   // value witness table
:748   type ::= function-signature 'c'        // function type (escaping)
:749   type ::= function-signature 'X' FUNCTION-KIND   // special function type
:773   FUNCTION-KIND ::= 'f'                  // @thin function type
:795   function-signature ::= result-type params-type async? sendable? throws? ...
:797   result-type ::= type
:798   result-type ::= empty-list             // shortcut for ()
:801   params-type ::= empty-list             // shortcut for no parameters
:886   empty-list ::= 'y'
```

逐字拼：返回 `()` = `y`，参数 `()` = `y`，escaping 函数类型 = `c` ⇒ **`yyc`** = `() -> ()`。
注意 :748 的 `c` 是 escaping（thick）函数类型；`@convention(thin)` 必须写 `X` + FUNCTION-KIND `'f'`（:749 / :773），不是 `c`。

(b) 编译器侧拼名，`/tmp/irgen_dl/IRGenMangler.h:129-131`：

```cpp
std::string mangleValueWitnessTable(Type type) {
  const char * const witnessTableOp = "WV";
  ...
  return mangleTypeSymbol(type, witnessTableOp);   // "$s" + mangleType + "WV"
}
```

⇒ `$s` + `yyc` + `WV` = `_$syycWV`，与 :213 的 `type 'WV'` 规则一致。

(c) 镜像侧：`_$syycWV` 是 libswiftCore 绑定（本镜像不自建）

- `/tmp/txtr/syms.txt:2621`：`0000000000000000         *UND* _$syycWV`
- `/tmp/txtr/dyldinfo.txt:2865`：`__DATA_CONST __got 0x100B1D968 ... libswiftCore  _$syycWV`（补证39b 各处 `ldr x8,[x8,#0x968]` 取的就是这个 GOT 槽）

(d) runtime 侧，`/tmp/rt_dl/KnownMetadata.cpp:259-262`：

```cpp
/// The basic value-witness table for escaping function types.
const ValueWitnessTable
  swift::VALUE_WITNESS_SYM(FUNCTION_MANGLING) =
    ValueWitnessTableForBox<ThickFunctionBox>::table;
```

同文件 214-227：`struct ThickFunctionBox : AggregateBox<FunctionPointerBox, SwiftRetainableBox>` ⇒ 2 字 = 16 B，且 `numExtraInhabitants = FunctionPointerBox::numExtraInhabitants`（非 0）。与补证39b 实测 `yyc` 记录 `size=0x10 stride=0x10 flags=0x00230007 xi=0x7ffffffe` 吻合。
（`FUNCTION_MANGLING` 宏的字面值在 `swift/ABI/MetadataValues.h`，本机未下载 ⇒「该宏 == `yyc`」标**强推断**：语法唯一 + 259 行注释 escaping + 16 B 形状三方对齐。）

(e) `+0x40` 是 size 槽，`/tmp/irgen_dl/MetadataRequest.cpp:3665-3671`：

```cpp
llvm::Value *emitFromValueWitnessTablePointer(llvm::Value *vwtable) {
  llvm::Value *indexConstant = llvm::ConstantInt::get(IGF.IGM.Int32Ty,
                           (unsigned)ValueWitness::First_TypeLayoutWitness);
  return IGF.Builder.CreateInBoundsGEP(IGF.IGM.Int8PtrTy, vwtable, indexConstant);
}
llvm::Value *emitFromValueWitnessTable(CanType t) {
  auto *vwtable = IGF.IGM.getAddrOfValueWitnessTable(t);
  return emitFromValueWitnessTablePointer(vwtable);
}
```

同口径：`GenValueWitness.cpp:1615-1620`（公共 VWT 快路径同用 `First_TypeLayoutWitness`）、`:1635-1637`（从 `First_TypeLayoutWitness` 到 `Last_RequiredTypeLayoutWitness` 逐槽发）。

镜像实测（`/tmp/txtr/r379a_400d84.asm`，VWT#0）：

```
100400dcc: ldp w9, w10, [x25, #0x50]   ; w9 = flags(u32)、w10 = extraInhabitantCount(u32)
100400dd0: and x8, x9, #0xff           ; alignMask = flags & 0xFF
100400ddc: ldr x12, [x25, #0x40]       ; size  <- First_TypeLayoutWitness
```

⇒ `+0x40` = size，`+0x48` = stride，`+0x50` = flags，`+0x54` = extraInhabitantCount。
故 `_$syycWV+0x40` 作字段类型布局代理时读到的是 `sizeof(() -> ()) = 16`，补证39b 的读法正确。

---

### 2.2 条目 2：`<?0x1009d7bcc>` / `<?0x1009d7bb0>` 描述符名与字段列表（闭合）

两个地址都是 `__swift5_types` 里的**类型上下文描述符**，不是匿名 bound-generic 上下文。

| 地址 | 类型名 | kind | flags | NumFields | FOVOff | FieldDescriptor |
|---|---|---|---|---|---|---|
| `0x1009d7bcc` | **`EPUBSelectionContext`** | 17 Struct | `0x00000051` | 3 | 2 | `0x100aa2b74` |
| `0x1009d7bb0` | **`EPUBTextAnchor`** | 17 Struct | `0x00000051` | 5 | 2 | `0x100aa2ba8` |
| `0x1009d7d0c`（嵌套引用） | **`EPUBNoteRequest`** | 17 Struct | `0x00010051` | 4 | 2 | `0x100aa2e9c` |

原始字节（u32 直读）：

```
0x1009d7bcc: 00000051 fffff774 fffa34f4 ff6ad878 000cc8ac 00000003 00000002
0x1009d7bb0: 00000051 fffff790 fffa352c ff6ad884 000ccb18 00000005 00000002
```

字段次序：flags / parent rel32 / name rel32 / accessor rel32 / fields rel32 / NumFields@+0x14 / FOVOff@+0x18。
`flags=0x51`：低 5 位 0x11 = Struct；bit7 `0x80`（IsGeneric）= 0 ⇒ **非泛型**；bit16..（MetadataInitialization）= 0 ⇒ 无 SingletonMetadataInitialization 尾随对象 ⇒ **非 resilient**。FOVOff=2 与「零泛型参数、零要求槽」自洽（见 §2.3.5）。

**`EPUBSelectionContext` 字段（`r375_fd.py 0x100aa2b74`）**

```
rec0 @0x100aa2b84 flags=0x0000 'onSearch'     type@0x1009ead2c = ySSc                 ; (String) -> ()
rec1 @0x100aa2b90 flags=0x0000 'onNote'       type@0x1009ead32 = y<?0x1009d7d0c>c     ; (EPUBNoteRequest) -> ()
rec2 @0x100aa2b9c flags=0x0002 'onSelection'  type@0x1009ead3a = ySbc                 ; (Bool) -> ()
```

尺寸校验：3 个 thick 闭包 = 3 x 16 = **0x30**，正好等于 `0x10097b018` 记录的 `size=0x30 / stride=0x30`（补证39b 抽样#2）。

**`EPUBTextAnchor` 字段（`r375_fd.py 0x100aa2ba8`）**

```
rec0 'startPath'    = SaySiG   ; [Int]
rec1 'startOffset'  = Si       ; Int
rec2 'endPath'      = SaySiG   ; [Int]
rec3 'endOffset'    = Si       ; Int
rec4 'text'         = SS       ; String
```

尺寸：8 + 8 + 8 + 8 + 16 = **0x30**，与 `0x10097b018` 同一条记录；`Optional<EPUBTextAnchor>` 用 String / Array 的 spare bits 保持 0x30（xi = Max-1）。

=> 补证39b 抽样#2 的 `selectionContext = <?0x1009d7bcc>Sg` / `selectedAnchor = <?0x1009d7bb0>Sg` 可以写全为
**`selectionContext: Optional<EPUBSelectionContext>`**、**`selectedAnchor: Optional<EPUBTextAnchor>`**（两者共用同一条 24B 类型记录）。

**为什么类型串写成 `<?0x...>`**：mangled type name 缓冲对同模块描述符用内联符号引用（首字节 0x01 + rel32，`r321_mangling.rst:76-113`），r375_fd.py 渲染成 `<?0x...>` 并指回描述符本体。

---

### 2.3 条目 3：`ReaderCatalogList` 的 FOVOff=6 vs NumParams=2（闭合）

#### 2.3.1 completer 的实参（`r379a_400cb8.asm`，fn `0x100400cb8`）

```
100400d4c: mov  x3, sp            ; 第 4 参 = fieldTypes[]（6 项，sp+0x00..0x28）
100400d50: add  x4, x19, #0x30    ; 第 5 参 = md + 0x30  <- fieldOffsets 指针
100400d54: mov  x0, x19           ; 第 1 参 = md
100400d58: mov  x1, #0x0          ; 第 2 参 = layoutFlags = 0
100400d5c: mov  w2, #0x6           ; 第 3 参 = numFields = 6
100400d60: bl   0x100976fb8        ; _swift_initStructMetadata
```

`r368_stubmap.json`：`0x100976fb8 -> ['_swift_initStructMetadata', '0x100b1db88']`。

#### 2.3.2 runtime 签名：第 5 参是 fieldOffsets 指针（不是首字段偏移）

`/tmp/rt_dl/Metadata.cpp:2924-2936`：

```cpp
void swift::swift_initStructMetadata(StructMetadata *structType,
                                     StructLayoutFlags layoutFlags,
                                     size_t numFields,
                                     const TypeLayout *const *fieldTypes,
                                     uint32_t *fieldOffsets) {
  auto layout = getInitialLayoutForValueType();
  performBasicLayout(
      layout, fieldTypes, numFields,
      [&](size_t i, const TypeLayout *fieldType) { return fieldType; },
      [&](size_t i, const TypeLayout *fieldType, uint32_t offset) {
        assignUnlessEqual(fieldOffsets[i], offset);
      });
```

=> x4 就是 `&fieldOffsets[0]`，逐项写 `uint32_t` => **槽距 4 B**。

#### 2.3.3 `FieldOffsetVectorOffset` 单位是字，读法也是 `asWords + offset`

`/tmp/rt_dl/ABIMetadata.h:1369-1377`：

```cpp
  const uint32_t *getFieldOffsets() const {
    auto offset = getDescription()->FieldOffsetVectorOffset;
    if (offset == 0) return nullptr;
    auto asWords = reinterpret_cast<const void * const*>(this);
    return reinterpret_cast<const uint32_t *>(asWords + offset);
  }
```

asWords + offset = md + 8*offset  =>  FOVOff=6 即 md+0x30，与 completer 的 x4 = x19+0x30 互证：无矛盾。

#### 2.3.4 描述符字节（`0x1009db9e4`，`r384b_fov.py` 同口径直读）

```
u32[0..13] = 000000d1 ffffb87c fffb1a84 ffa264ec 000cdaf8 00000006 00000006
             001a21b8 fffb1a9c 00020002 00000004 00008080 00000080 0009d04c
flags = 0xd1  ->  kind 0x11 (Struct) + 0x40 + 0x80 (IsGeneric)
+0x08 rel32 -> "ReaderCatalogList"
+0x10 rel32 -> Fields = 0x100aa94ec
+0x14 u32   = 6  (NumFields)
+0x18 u32   = 6  (FieldOffsetVectorOffset，单位=字)
[IsGeneric] +0x1c 起 TargetTypeGenericContextDescriptorHeader:
  +0x1c rel32 InstantiationCache          = 0x001a21b8
  +0x20 rel32 DefaultInstantiationPattern = 0xfffb1a9c   （r379a_cls.py：其 CompletionFunction = 0x100400cb8）
  +0x24 u16   NumParams       = 2
  +0x26 u16   NumRequirements = 2
  +0x28 u16   NumKeyArguments = 4
  +0x2a u16   Flags           = 0
  +0x2c GenericParamDescriptor[2] (1B each, 补 4 对齐) = 80 00 00 00
  +0x30 GenericRequirementDescriptor[2] (12B each)，两条 kind = flags&0xF = 0 (Protocol conformance)
```

#### 2.3.5 为什么是 6：头部 2 字 + 泛型参数数组 P 字 + 协议要求槽 R0 字

源码（`/tmp/irgen_dl/`）：

```
IRGenModule.h:920-924
  /// Return the offset, relative to the address point, of the start of the
  /// type-specific members of a struct metadata.
  Size getOffsetOfStructTypeSpecificMetadataMembers() { return getPointerSize() * 2; }   // 0x10

StructMetadataVisitor.h:52-77   StructMetadataVisitor::layout()
  addLayoutStringPointer();                                  // md-0x10
  super::layout();                                           // VWT (md-0x08) + noteAddressPoint + MetadataFlags (Kind, md+0x00)
  asImpl().addNominalTypeDescriptor();                        // Description, md+0x08
  asImpl().noteStartOfTypeSpecificMembers();                  // md+0x10
  asImpl().addGenericFields(Target);                          // 泛型要求槽
  asImpl().noteStartOfFieldOffsets();
  for (VarDecl *prop : Target->getStoredProperties()) asImpl().addFieldOffset(prop);

NominalMetadataVisitor.h:52-59   addGenericFields()
  noteStartOfGenericRequirements(); GenericTypeRequirements requirements(IGM, typeDecl);
  for (auto reqt : requirements.getRequirements()) addGenericRequirement(reqt, ...);

StructMetadataVisitor.h:108
  void addGenericRequirement(GenericRequirement requirement) { addPointer(); }   // 每条要求 1 字
```

`/tmp/rt_dl/ABIMetadata.h:1366-1367`：`The first trailing field of struct metadata is always the generic argument array.`

=> 布局：`+0x00 Kind` / `+0x08 Description` / `+0x10` 起 = 泛型参数数组（每参 1 字）+ 协议要求槽（每条 1 字）/ 然后是字段偏移向量（`uint32_t` × NumFields）。
`ReaderCatalogList`：0x10 + 2*8（2 个参数）+ 2*8（2 条协议要求）= **0x30** => FOVOff = 0x30/8 = **6**。

全镜像拟合（`r384b_fov.py`，`__swift5_types` 481 个 struct 描述符：13 泛型 + 468 非泛型）：

| 类别 | 样本数 | 观测 |
|---|---|---|
| 非泛型 struct | 468 | FOVOff 恒 = 2（468/468） |
| 泛型 struct, NumParams=1, NumReq=0 | ContentAttributeKey / UncheckedSendable | FOVOff=3 = 2+1+0 |
| 泛型 struct, NumParams=1, NumReq=1（kind 0） | SavedMarksPage / DailyMonthStatsView / ReaderBookmarkList / DataDescriptor x2 / OrderedSetGenerator / BatchedCollectionIndex / BatchedCollection | FOVOff=4 = 2+1+1 |
| 泛型 struct, NumParams=2, NumReq=2（kind 0 x2） | SavedMarksList / ReaderCatalogList | FOVOff=6 = 2+2+2 |
| 泛型 struct, NumParams=2, NumReq=4（3 x kind 0 + 1 x kind 1） | Units | FOVOff=7 = 2+2+3 |

**校准公式（闭合）**：

```
FOV_byte(值类型 struct/enum) = md + 8 * (2 + NumParams + R0)
                             = md + 0x10 + 8*NumParams + 8*R0
    R0 = GenericRequirementDescriptor 中 kind(flags&0xF)==0（协议一致性）的条数
槽距 = 4 B（uint32_t *fieldOffsets，Metadata.cpp:2937 assignUnlessEqual(fieldOffsets[i], offset)）
```

- 359 规则「FOV 基址 = md+0x10+8*P」只在 R0=0 时成立（本镜像 13 个泛型 struct 里只有 2 个满足）；对 `ReaderCatalogList`（P=2, R0=2）真值是 `md+0x30`，不是 `md+0x20`。**公式不缺 header、缺的是协议要求槽那一项**。
- class 不受影响：FOV 基址仍 = md + 8*FOVOff（descriptor +0x28 给出，resilient superclass 分支见 ABIMetadata.h:4492-4499 getFieldOffsetVectorOffset）。
- 强推断项：`R0` 只统计 kind 0（协议一致性）这一事实由 13/13 拟合得出；kind 1 那一条（Units）不占槽的**源码**依据在 `StructMetadataVisitor.h:108` 的 `addPointer()` 无 kind 判别，可能在 `GenericTypeRequirements` 构造时已把该类要求过滤（该实现不在本机下载）—— 标**强推断**。
