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
| 4 | 66 条全量映射统计 | **完成**。66 条记录 → 109 次函数引用（108 次 completer）→ **106 条字段型引用：Optional 98（92.5 %）、非 Optional 8（7.5 %）**；记录级 63/66（95.5 %）命中 Optional、6 条被 struct 字段复用（`State<…>`/元组）、2 条无 completer 引用。规律**只能作统计用**（92.5 % 经验相关），不能当判据。 | §2.4 |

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

---

### 2.4 条目 4：66 条 `flags&0x00200000 && xi==0x7ffffffe` 记录的全量映射扫描

#### 2.4.1 流水线（`r384b_map66.py`，产物 `r384b_map66_out.txt` / `r384b_fns.json`）

1. `r379a_rescan.scan()` 重扫 → 取 `flags&0x200000 && xi==0x7ffffffe` 的 **66** 条（与 r371 直方图一致）。
2. who：全 `__TEXT` 4 字节对齐 rel32 反扫 + `r156_chain.json` rebase 反查 + `r370_adrpx.json` 折叠（adrp+add/ldr）→ 引用代码点 → `r176_fstarts.json` 归属函数。
3. 描述符 → 完成函数表：遍历 `__swift5_types` 的 1110 条站点（232 个 kind 0x10/0x11/0x12 描述符），
   - 泛型：`pattern = desc + base + 4 + s32(...)`；`completion = pattern + 4 + s32(pattern + 4)`（base：class 0x2c，struct/enum 0x1c）；
   - 非泛型且 `MetadataInitialization(flags>>16 & 3) == 1`：`completion = desc + base + 8 + s32(...)`（校验：`0x1009dd760` → `0x1004de8c4`，与补证39b 一致）。
   → 得 232 个 completer。
4. `full.asm` 单遍（缓存 `r384b_fns.json`），对 86 个被引用函数做轻量符号执行：还原 `[sp,#imm]` 槽值、`w2`（numFields）、**`x3` 基址**（如 `100087550: add x3, sp, #0x8` → base = sp+0x8）、`x4 = x19 + 8×FOVOff`。
5. 字段下标 `idx = (sp_off − base) / 8`；字段类型串按 mangled name 逐字节读（0x01/0x02 符号引用跳 5 字节记 `<ref>`，0x00 止）→ `endswith('Sg')` 判 Optional。

#### 2.4.2 汇总

- 66 条记录 → **109** 次函数引用，其中 **108** 次落在 completer（1 次非 completer）；得到 **106** 条「字段型引用」。
- **Optional：98 / 106 = 92.5 %**；非 Optional：**8 / 106 = 7.5 %**。
- 记录级：63 / 66（95.5 %）至少命中 1 条 Optional 字段；6 条记录同时被非 Optional 字段复用；2 条记录**无任何 completer 引用**（0x100995f18、0x1009a3af0，未落）。
- 纯 Optional 记录（无任何非 Optional 命中且有命中）：64 − 6 = **58 / 66 = 87.9 %**（按 64 条有命中的记录算 58/64 = 90.6 %）。

#### 2.4.3 非 Optional 反例清单（8 条，全部来自 struct 字段复用）

| 记录 | 字段 | 类型串 | 解释 |
|---|---|---|---|
| `0x10097afa8` | `_tab` | `<ref>y<ref>G` | SwiftUI `State<…>` 这类 bound-generic struct（尾字节 `G`，非 `Sg`） |
| `0x10097afa8` | `_ready` | `<ref>ySbG` | `State<Bool>` 型 struct |
| `0x10097b018` | `_epubSnapshot` | `<ref>y<ref>SgG` | 泛型 struct（其实参为 `…Sg`），字段本身不是 Optional |
| `0x100986fb0` | `_queryIsEmpty` | `<ref>ySbG` | `State<Bool>` 型 struct |
| `0x100988810` | `_isExpanded` | `<ref>ySbG` | `State<Bool>` 型 struct |
| `0x10098bea0` | `_autoScrollLastItemVisible` | `<ref>ySbG` | `State<Bool>` 型 struct |
| `0x10098bea0` | `_contentHeight` | `<ref>y<ref>G` | `State<CGFloat>`（补证39b 反例，复现） |
| `0x10099a368` | `malformedRequest` | `SSSg3url_t` | 元组 `(url: String?)`（外层不是 Optional） |

⇒ 判定规律只能到**统计层**：**「xi=Max−1 且带 HasEnumWitnesses 的那条 24B 记录，绝大多数（92.5 % 字段引用 / 95.5 % 记录）对应 Optional 字段布局；反例一律是「同一记录被 SwiftUI.State<…> 这类 struct 字段复用」或元组」**。它**永远不能**单独推出某个字段是 Optional（反例闭合），也不能反过来用 xi 区分枚举/struct（补证39b 已判否）。

#### 2.4.4 66 条逐条表

| # | 记录地址 | size | flags | 引用函数数 | completer 数 | 字段引用数 | Optional | 非 Optional | 判定 |
|---|---|---|---|---|---|---|---|---|---|
| 1 | `0x10097aef0` | 0x8 | 0x00210007 | 5 | 5 | 5 | 5 | 0 | 全 Optional |
| 2 | `0x10097afa8` | 0x10 | 0x00210007 | 8 | 8 | 8 | 6 | 2 | 混合（含非 Optional） |
| 3 | `0x10097b018` | 0x30 | 0x00230007 | 3 | 3 | 3 | 2 | 1 | 混合（含非 Optional） |
| 4 | `0x10097cef0` | 0x8 | 0x00210007 | 5 | 5 | 5 | 5 | 0 | 全 Optional |
| 5 | `0x10097cf88` | 0x11 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 6 | `0x10097d018` | 0x10 | 0x00210007 | 3 | 3 | 3 | 3 | 0 | 全 Optional |
| 7 | `0x10097d160` | 0x30 | 0x00230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 8 | `0x10097d608` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 9 | `0x10097e208` | 0x58 | 0x00230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 10 | `0x10097e238` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 11 | `0x10097ecd0` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 12 | `0x100980af0` | 0x10 | 0x02210007 | 4 | 4 | 4 | 4 | 0 | 全 Optional |
| 13 | `0x1009842f0` | 0x38 | 0x02230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 14 | `0x100984308` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 15 | `0x1009858f0` | 0x10 | 0x00210007 | 4 | 4 | 4 | 4 | 0 | 全 Optional |
| 16 | `0x100986fb0` | 0x10 | 0x00210007 | 2 | 2 | 2 | 1 | 1 | 混合（含非 Optional） |
| 17 | `0x100988810` | 0x10 | 0x00210007 | 5 | 5 | 5 | 4 | 1 | 混合（含非 Optional） |
| 18 | `0x1009894e8` | 0x10 | 0x00210007 | 3 | 3 | 3 | 3 | 0 | 全 Optional |
| 19 | `0x10098be70` | 0x8 | 0x00210007 | 2 | 2 | 2 | 2 | 0 | 全 Optional |
| 20 | `0x10098bea0` | 0x10 | 0x00210007 | 5 | 5 | 5 | 3 | 2 | 混合（含非 Optional） |
| 21 | `0x10098c790` | 0x28 | 0x02230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 22 | `0x10098f680` | 0x10 | 0x00210007 | 2 | 2 | 2 | 2 | 0 | 全 Optional |
| 23 | `0x10098f698` | 0x8 | 0x00210007 | 2 | 2 | 2 | 2 | 0 | 全 Optional |
| 24 | `0x10098f738` | 0x19 | 0x02230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 25 | `0x10098f768` | 0xa8 | 0x02230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 26 | `0x100990160` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 27 | `0x100992178` | 0x10 | 0x02210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 28 | `0x100994178` | 0x10 | 0x02210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 29 | `0x100994b78` | 0x10 | 0x02210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 30 | `0x100994ed0` | 0x10 | 0x02210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 31 | `0x100994f00` | 0x70 | 0x02230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 32 | `0x100995220` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 33 | `0x100995330` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 34 | `0x100995f18` | 0x10 | 0x02210007 | 2 | 1 | 0 | 0 | 0 | 无字段引用（未落） |
| 35 | `0x1009961d8` | 0x8 | 0x00210007 | 2 | 2 | 2 | 2 | 0 | 全 Optional |
| 36 | `0x100996208` | 0x10 | 0x02210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 37 | `0x100996530` | 0x28 | 0x00230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 38 | `0x1009966a8` | 0x18 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 39 | `0x100996f98` | 0x10 | 0x02210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 40 | `0x1009978e8` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 41 | `0x100997fb8` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 42 | `0x1009983c0` | 0x28 | 0x00230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 43 | `0x100998460` | 0x28 | 0x00230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 44 | `0x10099a218` | 0x28 | 0x02230007 | 2 | 2 | 2 | 2 | 0 | 全 Optional |
| 45 | `0x10099a258` | 0x10 | 0x02210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 46 | `0x10099a2e0` | 0x28 | 0x00230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 47 | `0x10099a368` | 0x10 | 0x02210007 | 1 | 1 | 1 | 0 | 1 | 全非 Optional |
| 48 | `0x10099a380` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 49 | `0x10099bb50` | 0x28 | 0x00230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 50 | `0x10099c030` | 0x10 | 0x02210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 51 | `0x10099c190` | 0x10 | 0x02210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 52 | `0x10099c678` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 53 | `0x10099c9d8` | 0x28 | 0x00230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 54 | `0x10099cf18` | 0x28 | 0x00230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 55 | `0x10099e1c0` | 0x8 | 0x00210007 | 2 | 2 | 2 | 2 | 0 | 全 Optional |
| 56 | `0x10099f698` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 57 | `0x1009a0868` | 0x10 | 0x02210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 58 | `0x1009a0970` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 59 | `0x1009a0ad0` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 60 | `0x1009a16a8` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 61 | `0x1009a2418` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 62 | `0x1009a28f8` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 63 | `0x1009a2d58` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 64 | `0x1009a30e8` | 0x28 | 0x00230007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 65 | `0x1009a36b0` | 0x8 | 0x00210007 | 1 | 1 | 1 | 1 | 0 | 全 Optional |
| 66 | `0x1009a3af0` | 0x8 | 0x00210007 | 1 | 1 | 0 | 0 | 0 | 无字段引用（未落） |

---

## 三、更正（对旧报告 / 旧脚本的修正）

1. **更正 `r377_dec.py` 的 MANGLE 表**：它把 `yyc` 标成 `@convention(thin) () -> ()`，**错**。`r321_mangling.rst:748` 的 `c` 是 escaping（thick）函数类型；thin 要写 `X` + FUNCTION-KIND `f`（:749/:773）。`yyc` = `@escaping () -> ()`，16 B，带 extra inhabitants（`rt_dl/KnownMetadata.cpp:259-262`）。
2. **更正补证39b §四 未证实 2**：`<?0x1009d7bcc>` / `<?0x1009d7bb0>` 不是「不是描述符的 bound-generic 匿名上下文」，而是 `__swift5_types` 里的正式类型上下文描述符：`EPUBSelectionContext` / `EPUBTextAnchor`（`flags=0x51`，非泛型、非 resilient）。
3. **更正 359 起沿用的「泛型 struct FOV 基址 = md+0x10+8P」**：该式只在 **R0 = 0（无协议一致性要求）** 时成立。正确式：`FOV_byte = md + 0x10 + 8×NumParams + 8×R0`（R0 = GenericRequirementDescriptor 的 kind==0 条数）。`ReaderCatalogList`（P=2, R0=2）实为 `md+0x30`（FOVOff=6），而非 `md+0x20`。
4. **补充 359 规则的措辞**：`FieldOffsetVectorOffset` 的**单位是字（8 B）**，且 runtime 读法是 `asWords + offset`（ABIMetadata.h:1369-1377）；completer 传的第 5 参是 `uint32_t *fieldOffsets`（Metadata.cpp:2924-2928），槽距 **4 B**。两处一致。
5. **更正补证39b §四 未证实 1**：`yyc` 已在 mangling 语法层面闭合（不再是「按经验读作空参空返回」）；`_$syycWV+0x40` 明确是 **size** 槽（`First_TypeLayoutWitness`）。

---

## 四、未证实 / 待验证

1. **`FUNCTION_MANGLING` 宏字面值**：`rt_dl/KnownMetadata.cpp:259-262` 用宏 `FUNCTION_MANGLING` 定义 escaping 函数类型 VWT；宏定义所在头文件（`swift/ABI/MetadataValues.h`）本机未下载 ⇒「宏 == `yyc`」为**强推断**（语法 + 注释 + 16 B 形状三方对齐）。
2. **`ValueWitness` 枚举本体**：`swift/ABI/ValueWitnessTable.h` 未下载 ⇒「索引 8 = Size」由镜像实测（`+0x40` 被当 size、`+0x50` 被拆 flags/xi）反推，未在枚举源码逐字复核。
3. **R0 只计 kind 0 的源码依据**：13/13 拟合成立（含 Units 的 kind 1 不占槽），但 `GenericTypeRequirements` 是否在构造时过滤该类要求在源码里未见（`StructMetadataVisitor.h:108` 的 `addPointer()` 无 kind 判别）⇒ 标**强推断**。
4. **「泛型参数数组」在 struct metadata 内的精确位置（+0x10 还是要求槽之后）**：总数（P 字 + R0 字）已闭合，但顺序来自 `ABIMetadata.h:1366-1367` 的注释 + `StructMetadataVisitor.h:52-77` 的调用序；`addGenericArgument` 的 IRGen 实现不在本机下载，**顺序未逐行证实**（不影响 FOVOff 数值）。
5. **2 条记录（`0x100995f18`、`0x1009a3af0`）无 completer 引用**：只被非 completer 代码引用（VWT#0 / 类型布局引用等），本轮未定位其字段型来源（缺 2/66）。
6. **`_epubSnapshot` 的 `<ref>y<ref>SgG` 完整解名**：只得到「外层是某种 bound-generic struct（尾 `G`）」；内层 `Sg` 的宿主类型未读（不影响统计口径：外层不是 Optional）。

---

## 五、脚本清单（前缀 `r384b_`）与产物

| 脚本 / 产物 | 作用 |
|---|---|
| `/tmp/txtr/r384b_fov.py` | 扫 `__swift5_types` 全部 481 个 struct 描述符，提 `NumFields / FOVOff / 泛型头（NumParams/NumRequirements/NumKeyArguments/Flags）+ 各要求 kind`，拟合 FOVOff 公式（本轮产出 13 泛型 + 468 非泛型对照表） |
| `/tmp/txtr/r384b_map66.py` | 主流水线：66 条记录 → who（rel32 全扫 + rebase 反查 + adrpx 折叠）→ 232 completer 表 → `full.asm` 单遍轻量符号执行（槽值 + `w2` + `x3` 基址）→ 字段下标 → 类型串 → Optional 判定 |
| `/tmp/txtr/r384b_fns.json` | 上者缓存：86 个被引用函数的 asm 行（避免每次重读 102 MB `full.asm`，单次运行约 2 分钟） |
| `/tmp/txtr/r384b_map66_out.txt` | 上者详细输出（66 条记录 → 引用点 → fn → completer/desc → 槽 → 字段名 + 类型串 + opt 位），30,615 B |
| `/tmp/txtr/r384b_map66_stdout.txt` | 上者 stdout（`cache built 86 / recs=66 fns=86 completers=232`） |
| `/tmp/txtr/r384b_stats.txt` | 统计（records 66 / fn refs 109 / completer 108 / field hits 106 / opt 98 / non-opt 8 / 记录级 63 有 Optional / 6 有非 Optional / 2 无命中） |
| `/tmp/txtr/r384b_table.md` | §2.4.4 的 66 行 markdown 表（已并入本报告） |

- 复用（未改）：`r379a_rescan.py`（`scan()` 导入）、`r379a_400cb8.asm`、`r379a_400d84.asm`、`r375_fd.py`（字段解码）、`r377_dec.py`（描述符字段）、`r370_adrpx.json`、`r156_chain.json`、`r176_fstarts.json`、`r368_stubmap.json`、`r171_fixups.pkl`。
- 本轮未改 `进度.md`，未触碰 `/tmp/vr-tools`。
- 结稿：2026-12-20（第 384 轮 B 支）。
