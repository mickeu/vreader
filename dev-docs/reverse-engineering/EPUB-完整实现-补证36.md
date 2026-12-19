# 静页阅读反汇编取证 · EPUB 完整实现 补证36

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff；`LC_BUILD_VERSION minos=17.0.0 sdk=26.1.0`）
- 全量反汇编：`/tmp/txtr/full.asm`（覆盖上界 `0x100977344`）；函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条）
- 承接：`EPUB-完整实现-补证35.md` §三（未证实 1 条：U4 残余＝泛型 struct 元数据 `fieldTypes[i]` 的 **builtin 占位选择规则**）+ §U4.3 旁证待验证（`0x10098bea0` 的 `IsNonBitwiseTakable` 置位但 `IsNonInline` 未置「不自洽」）
- 本轮点名：① 占位选择规则 ② 旁证 `0x10098bea0`
- 本轮新增：**Swift 6.2.1-RELEASE IRGen 源码副本**（从 GitHub 取回，与 `swift_MetadataValues.h` 同代，落 `/tmp/irgen_dl/`）；脚本 `r366_wvstat.py`
- 轮次：第 363 轮（EPUB 补证36） / 耗时：约 45 分钟

---

## 一、结论汇总

| # | 前轮未证实项 | 本轮结论 | 节 |
|---|---|---|---|
| 1 | U4 残余：泛型 struct 元数据模式里某个字段类型「为什么落 builtin 占位而不是具体类型」 | **闭合（源码级）**：占位**不是选择**，是 `irgen::emitTypeLayoutRef` 的**四段级联**（`MetadataRequest.cpp:3954` → `EmitTypeLayoutRef::visitType`，`:3711-3734`），叠加 3 条「把类型改写成等价类」的前置规则。判定顺序：① `IsWellKnownBuiltinOrStructralType`（`IRGenModule.cpp:1446`）→ 直接 `&运行时VWT+0x40`；② 单字段聚合解链 `getSingletonAggregateFieldType`（`GenType.cpp:2839`）→ 改写为唯一存储属性的类型后**递归**；③ `FixedTypeInfo` → `emitFixedTypeLayout`（`GenValueWitness.cpp:1586`）：命中「公共布局复用表」则复用 `Builtin.Int{size*8}` / `()` 的 VWT，否则发射 24 B 私有 `TypeLayout` 记录到 `__TEXT,__const`；④ 其余（archetype/动态布局）→ `emitFromTypeMetadata`（`md[-8]` 取 VWT `+0x40`）；另加函数类型的专档 `visitSILFunctionType`（Thick → 恒 `() -> ()`）。**6 个 `fieldTypes` 全部一一对上**（§2.1） | §2 |
| 2 | 旁证 `0x10098bea0`：`IsNonBitwiseTakable` 置位而 `IsNonInline` 未置 | **闭合并更正**：真值 **flags = `0x00210007`**（前轮写的 `0x02100007` 是数字誊写错，差一位）。位拆：`alignMask 7`→align 8、`IsNonPOD`、`HasEnumWitnesses`；**`IsNonBitwiseTakable(0x00100000)` 未置**、`IsNonInline(0x00020000)` 未置、`IsAddressableForDependencies` 未置。按 `getValueWitnessFlags`（`GenValueWitness.cpp:833-886`）compute：`isInline = (packing==OffsetZero)`、`isBitwiseTakable=1`、`isBitwiseBorrowable=1`、`POD=false`、enum⇒`HasEnumWitnesses` —— **完全正常组合，无矛盾**；16 B ≤ 24 B（`TargetValueBuffer` 3 words）⇒ inline 成立。该地址是 `emitFixedTypeLayout` 发射的 **24 B 私有 `TypeLayout` 记录**（不是 VWT 尾；它前后是一串同类记录，§2.4） | §2.4 |

**闭合 2 项、更正 4 项、未证实 2 小项（xi=`0x7fffffff-1` 的产生式；字段 2/5 的确切类型名）。**

---

## 二、逐条证据

### 2.1 结论 1：`fieldTypes` 六元表的每一项由哪条规则产生

被取证函数：`0x100400cb8`（`ReaderCatalogList` 泛型 struct 元数据的**运行时布局补全函数**，`r355_rcb8` 全 51 条，见补证35 §U4.1）。它等价于上游 `IRGenFunction::emitInitializeFieldOffsetVector`（`GenMeta.cpp:3137-3140`，源码原文）：

```cpp
void IRGenFunction::
emitInitializeFieldOffsetVector(SILType T, llvm::Value *metadata,
                                bool isVWTMutable,
                                MetadataDependencyCollector *collector) {
  ...
  forEachField(IGM, target, [&](Field field) {
    ...
    SILType propTy = field.getType(IGM, T);
    llvm::Value *fieldLayout = emitTypeLayoutRef(*this, propTy, collector);   // ← 3347 / 上游 3172
    Address fieldLayoutAddr =
      Builder.CreateConstArrayGEP(fields, index, IGM.getPointerSize());
    Builder.CreateStore(fieldLayout, fieldLayoutAddr);
    ++index;
  });
  ...
  Builder.CreateCall(IGM.getInitStructMetadataFunctionPointer(),
                     {metadata, IGM.getSize(Size(uintptr_t(flags))),
                      numFieldsV, fields.getAddress(), fieldVector});   // ← 二进制 0x100400d60 bl 0x100976fb8
```

`emitTypeLayoutRef` 的**定义**（本轮在 `lib/IRGen/MetadataRequest.cpp:3954` 找到，前轮在 `GenMeta.cpp/GenType.cpp` 里当然找不到它——它不在那两个文件）：

```cpp
llvm::Value *irgen::emitTypeLayoutRef(IRGenFunction &IGF, SILType type,
                                      MetadataDependencyCollector *collector) {
  auto request = DynamicMetadataRequest::getNonBlocking(MetadataState::LayoutComplete, collector);
  return EmitTypeLayoutRef(IGF).visit(type.getASTType(), request);
}
```

`EmitTypeLayoutRef` 的类注释（`MetadataRequest.cpp:3645-3656` 原文）：

```
  /// - If the type is a well-known builtin or structural type, we can use the
  ///   runtime's value witness table.
  /// - If the type is a singleton aggregate, ...
  /// - If the type is fixed layout, we can emit our own copy of the layout
  ///   struct.
  /// - If the type is dynamic-layout, we have to instantiate its metadata
  ///   and project out its metadata.
```

`visitType` 的判定级联（`MetadataRequest.cpp:3711-3734` 原文）：

```cpp
    llvm::Value *visitType(CanType t, DynamicMetadataRequest request) {
      auto silTy = IGF.IGM.getLoweredType(t);
      auto &ti = IGF.getTypeInfo(silTy);
      if (IGF.IGM.IsWellKnownBuiltinOrStructralType(t))
        return emitFromValueWitnessTable(t);                       // ① → &VWT+0x40

      if (SILType singletonFieldTy = getSingletonAggregateFieldType(IGF.IGM,
                                             silTy, ResilienceExpansion::Maximal))
        return visit(singletonFieldTy.getASTType(), request);      // ② 解链后递归

      if (auto fixed = dyn_cast<FixedTypeInfo>(&ti))
        return IGF.IGM.emitFixedTypeLayout(t, *fixed);             // ③ 公共表或 __const 24B 记录

      return emitFromTypeMetadata(t, request);                     // ④ 运行时 md[-8]+0x40
    }
```

其中 `emitFromValueWitnessTablePointer`（`:3672-3678`）：

```cpp
    llvm::Value *emitFromValueWitnessTablePointer(llvm::Value *vwtable) {
      llvm::Value *indexConstant = llvm::ConstantInt::get(IGF.IGM.Int32Ty,
                               (unsigned)ValueWitness::First_TypeLayoutWitness);
      return IGF.Builder.CreateInBoundsGEP(IGF.IGM.Int8PtrTy, vwtable, indexConstant);
    }
```

`ValueWitness::First_TypeLayoutWitness = Size`（`r235_ValueWitness.def:192-193` `BEGIN_VALUE_WITNESS_RANGE(TypeLayoutWitness, Size)`），Size 在 VWT 里是第 9 个指针（index 8）⇒ **+0x40**（与任务书 VWT 偏移表一致）。`TypeLayout` 的字段序列由 `RequiredTypeLayoutWitness`（`r235_ValueWitness.def:195-242`）钉死：

```
BEGIN_VALUE_WITNESS_RANGE(TypeLayoutWitness, Size)      // +0x00  SIZE_TYPE size
BEGIN_VALUE_WITNESS_RANGE(RequiredTypeLayoutWitness, Size)
DATA_VALUE_WITNESS(size, Size, SIZE_TYPE)               // 8 B
DATA_VALUE_WITNESS(stride, Stride, SIZE_TYPE)           // 8 B  (stride)
DATA_VALUE_WITNESS(flags, Flags, UINT_TYPE)             // 4 B  (u32)
DATA_VALUE_WITNESS(extraInhabitantCount, ExtraInhabitantCount, UINT_TYPE)  // 4 B (u32)
END_VALUE_WITNESS_RANGE(RequiredTypeLayoutWitness, ExtraInhabitantCount)
END_VALUE_WITNESS_RANGE(TypeLayoutWitness, ExtraInhabitantCount)
```
⇒ **24 B 记录 `{u64 size, u64 stride, u32 flags, u32 extraInhabitants}`**。

**规则 ①：`IsWellKnownBuiltinOrStructralType`（`IRGenModule.cpp:1446-1472` 原文，函数名里的 Structral 是上游拼写）**

```cpp
bool IRGenModule::IsWellKnownBuiltinOrStructralType(CanType T) const {
  if (T == Context.TheEmptyTupleType || T == Context.TheNativeObjectType ||
      T == Context.TheBridgeObjectType || T == Context.TheRawPointerType ||
      T == Context.getAnyObjectType())
    return true;

  if (auto IntTy = dyn_cast_or_null<BuiltinIntegerType>(T)) {
    auto Width = IntTy->getWidth();
    if (Width.isPointerWidth()) return true;
    if (!Width.isFixedWidth()) return false;
    switch (Width.getFixedWidth()) {
    case 8: case 16: case 32: case 64: case 128: case 256: return true;
    default: break;
    }
  }
  return false;
}
```
⇒ 「白名单」= `()`、`Builtin.NativeObject`、`Builtin.BridgeObject`、`Builtin.RawPointer`、`AnyObject`、以及 `Builtin.Int8/16/32/64/128/256` 与指针宽整数。命中即 `&该 VWT + 0x40`。

**规则 ②：单字段聚合解链（`GenType.cpp:2839-2895` 原文节选）**

```cpp
SILType irgen::getSingletonAggregateFieldType(IRGenModule &IGM, SILType t, ResilienceExpansion expansion) {
  if (auto tuple = t.getAs<TupleType>())
    if (tuple->getNumElements() == 1) return t.getTupleElementType(0);
  if (auto structDecl = t.getStructOrBoundGenericStruct()) {
    if (IGM.isResilient(structDecl, expansion)) return SILType();
    if (structDecl->hasUnreferenceableStorage() || structDecl->hasClangNode()) return SILType();
    if (structDecl->getAttrs().hasAttribute<AlignmentAttr>()
        || structDecl->getAttrs().hasAttribute<RawLayoutAttr>()) return SILType();
    auto allFields = structDecl->getStoredProperties();
    if (allFields.size() == 1) { ... return fieldTy; }
    return SILType();
  }
  if (auto enumDecl = t.getEnumOrBoundGenericEnum()) { /* 单 case 带关联值 → 返回负载类型 */ }
  return SILType();
}
```
⇒ 任何「只有一个存储属性的 struct」（或只有一个带值 case 的 enum）**被换成它的那个属性的类型**，然后回到 `visit` 重新走级联。

**规则 ③：`emitFixedTypeLayout` 的「公共布局复用表」（`GenValueWitness.cpp:1586-1640` 原文节选）**

```cpp
llvm::Constant *IRGenModule::emitFixedTypeLayout(CanType t, const FixedTypeInfo &ti) {
  unsigned size = ti.getFixedSize().getValue();
  unsigned align = ti.getFixedAlignment().getValue();
  bool pod = ti.isTriviallyDestroyable(ResilienceExpansion::Maximal);
  IsBitwiseTakable_t bt = ti.getBitwiseTakable(ResilienceExpansion::Maximal);
  unsigned numExtraInhabitants = ti.getFixedExtraInhabitantCount(*this);

  // Try to use common type layouts exported by the runtime.
  llvm::Constant *commonValueWitnessTable = nullptr;
  if (pod && bt == IsBitwiseTakableAndBorrowable && numExtraInhabitants == 0) {
    if (size == 0)
      commonValueWitnessTable = getAddrOfValueWitnessTable(Context.TheEmptyTupleType);
    if (   (size ==  1 && align ==  1) || (size ==  2 && align ==  2)
        || (size ==  4 && align ==  4) || (size ==  8 && align ==  8)
        || (size == 16 && align == 16) || (size == 32 && align == 32))
      commonValueWitnessTable =
        getAddrOfValueWitnessTable(BuiltinIntegerType::get(size * 8, Context)->getCanonicalType());
  }
  if (commonValueWitnessTable) {
    auto index = llvm::ConstantInt::get(Int32Ty, (unsigned)ValueWitness::First_TypeLayoutWitness);
    return llvm::ConstantExpr::getGetElementPtr(Int8PtrTy, commonValueWitnessTable, index);
  }

  // Otherwise, see if a layout has been emitted with these characteristics already.
  FixedLayoutKey key{size, numExtraInhabitants, align, pod, unsigned(bt)};
  auto found = PrivateFixedLayouts.find(key);
  if (found != PrivateFixedLayouts.end()) return found->second;

  ConstantInitBuilder builder(*this);
  auto witnesses = builder.beginStruct();
  FixedPacking packing = ti.getFixedPacking(*this);
  for (auto witness = ValueWitness::First_TypeLayoutWitness;
       witness <= ValueWitness::Last_RequiredTypeLayoutWitness; ++witness)
    addValueWitness(*this, witnesses, witness, packing, t, silTy, ti);
  ...   // 之后按 {size, xi, align, pod, bt} 命名并落 __TEXT,__const
}
```

⇒ **「布局等价 builtin 占位」不是拍脑袋选类型，而是这张表**：
- `POD && BT-and-borrowable && xi==0`：
  - `size==0` → `()` 的 VWT；
  - `(size,align) ∈ {(1,1),(2,2),(4,4),(8,8),(16,16),(32,32)}` → **`Builtin.Int{size*8}`** 的 VWT，取 `+0x40`。
- 否则（含一切非 POD / 非 BT / xi≠0）→ **发射 24 B 私有 `TypeLayout` 记录**（按 key 去重）。

**规则 ④/函数类型：`visitSILFunctionType`（`MetadataRequest.cpp:3752-3767` 原文）**

```cpp
      case SILFunctionType::Representation::Thin:
      ...
      case SILFunctionType::Representation::Closure:
      case SILFunctionType::Representation::KeyPathAccessorGetter:
      ... {
        // A thin function looks like a plain pointer.
        return emitFromValueWitnessTable(C.TheRawPointerType);
      }
      case SILFunctionType::Representation::Thick: {
        // All function types look like () -> ().
        CanFunctionType::ExtInfo info;
        return emitFromValueWitnessTable(
            CanFunctionType::get({}, C.TheEmptyTupleType, info));
      }
      case SILFunctionType::Representation::Block:
        // All block types look like AnyObject.
        return emitFromValueWitnessTable(C.getAnyObjectType());
```

### 2.1.1 六个 `fieldTypes` 逐项归属（对应补证35 §U4.1 的 6 条指令）

| i | `fieldTypes[i]` 值（补证35 §U4.1） | 走哪条规则 | 依据 |
|---|---|---|---|
| 0 | `_$sBbWV + 0x40`（GOT `0x100b1c528`，`0x100400ccc-0x100400cd8`） | ② 解链 3 级 → ① 命中原生白名单 | `Array<ID>`（FieldRecord 0 `SayxG`）→ `_ArrayBuffer<ID>`（唯一存储属性 `_storage: _ArrayBridgeStorage`，`r321_ArrayBuffer.swift:29`）→ `_BridgeStorage<…>`（唯一存储属性 `rawValue: Builtin.BridgeObject`，`r301_BridgeStorage.swift:37`）→ `Builtin.BridgeObject` = `Context.TheBridgeObjectType` ⇒ `&_$sBbWV + 0x40`。链上每级都满足「单一存储属性 + 非同模块 resilient + 无 Alignment/RawLayout 属性」（`_BridgeStorage` 是 `@frozen @usableFromInline internal`） |
| 1 | 运行时 `md[-8] + 0x40`（`0x100400d10 ldur x8, [x0, #-0x8]` + `add #0x40`，`0x100400d18`） | ④ `emitFromTypeMetadata` | 字段 1 类型是泛型参数 `ID`（FieldRecord 1 `\x02ID`）→ Archetype，非白名单、非单字段聚合、`TypeInfo` 非 `FixedTypeInfo` ⇒ 走运行时 VWT |
| 2 | `0x10098d488` = `{size 0xc2, stride 0xc8, flags 0x02030007, xi 0x7fffffff}` | ③ 私有 `TypeLayout` 记录 | `ReaderSettings`（非 POD、非 inline、AFD ⇒ 不命中公共表）→ 发射 24 B 记录；与 `ReaderSettings` VWT 尾逐字节相同（补证34 §U3 已记）|
| 3 | `_$sBi64_WV + 0x40`（GOT `0x100b1c538`，`0x100400d24-0x100400d2c`） | ③ **公共布局复用表** | 字段 `maximumListHeight`（`CGFloat`/任意 8/8 固定 POD 类型）⇒ `pod && BT-and-borrowable && xi==0 && size==8 && align==8` ⇒ 复用 `Builtin.Integer(64)` 的 VWT。**注意：这并不表示该字段的字面类型是 `Builtin.Int64`**（更正补证34/35 的说法），而是「布局等价复用」 |
| 4 | `_$syycWV + 0x40`（GOT `0x100b1d968`，`0x100400d30-0x100400d38`） | 函数类型专档（Thick） | `visitSILFunctionType` Thick 分支「All function types look like `() -> ()`」⇒ `_$syycWV`（`yyc` = `() -> ()`）|
| 5 | `0x10098bea0` = `{size 0x10, stride 0x10, flags 0x00210007, xi 0x7ffffffe}` | ③ 私有 `TypeLayout` 记录 | 16 B 非 POD **enum**（`HasEnumWitnesses` 置位）⇒ 不命中公共表 ⇒ 发射 24 B 记录（§2.4）|

⇒ 前轮悬置的「为什么字段 0 和字段 3 落 builtin」被源码闭合：**字段 0 是单字段聚合解链的终点（`Builtin.BridgeObject` 是唯一运行时导出且与 `Array` 同布局的 VWT）；字段 3 是 `emitFixedTypeLayout` 的公共布局复用表按 (size, align, POD, bitwise-takable-and-borrowable, xi) 五元组机械匹配到 `Builtin.Int64`**。不存在「设计者挑一个 builtin」的自由度。

### 2.2 消费侧一致性（运行时只读 4 个量）

`swift_Metadata.cpp:3529-3535`（本地副本，签名逐字）：

```cpp
void swift::swift_initStructMetadata(StructMetadata *structType,
                                     StructLayoutFlags layoutFlags,
                                     size_t numFields,
                                     const TypeLayout *const *fieldTypes,
                                     uint32_t *fieldOffsets) {
```
并且 `swift_initStructMetadata` 内 `performBasicLayout(layout, fieldTypes, numFields, …)` + `fieldTypes[i]->getNumExtraInhabitants()`（`:3574-3583`）——**只读 `{size, stride, flags, extraInhabitants}` 四个量**，正与 §2.1 的 24 B 记录同构。⇒ 用「布局等价的 builtin VWT+0x40」当 `fieldTypes[i]` 是完全合法的（运行期只按 4 元组判 `performBasicLayout`）。二进制侧：`0x100400d60 bl 0x100976fb8`（`swift_initStructMetadata` call），`x1=0`（StructLayoutFlags::Swift5Algorithm）、`w2=6`、`x3=sp`（6 元指针数组）、`x4=md+0x30`（fieldOffsets）——5 参数形态与 `emitInitializeFieldOffsetVector` 一致（**不是** `…WithLayoutString` 变体，那个多 `fieldTags` 参数）。

### 2.3 全镜像统计（「builtin 占位」实例规模，`r366_wvstat.py`）

对 `full.asm` 中所有 `add xN, xN, #0x40` 回推前驱 `adrp+ldr` 指向的 GOT 槽，查 `r358_binds.json` + `r171_fixups.pkl` 的 bind 名：

| 符号 | 站点数 | 所在函数数 | 语义 |
|---|---|---|---|
| `_$sBi64_WV` | 48 | 48 | 8/8 POD 公共布局复用 |
| `_$sBbWV` | 41 | 41 | `Builtin.BridgeObject`（Array/Slice/String 等解链终点）|
| `_$syycWV` | 39 | 39 | `() -> ()`（厚函数类型）|
| `_$sBoWV` | 24 | 24 | `Builtin.NativeObject` |
| `_$sBOWV` | 18 | 18 | `Builtin.UnknownObject`（`r321_mangling.rst:738`：`'BO' // Builtin.UnknownObject (no longer a distinct type, but still used for AnyObject)`；来自 `visitAnyClassType` 的 ObjC/Block/Unknown refcounting 分支 → `Context.getAnyObjectType()`）|
| `_$sBi32_WV` | 7 | 7 | 4/4 POD 复用 |
| `_$sBpWV` | 2 | 2 | `Builtin.RawPointer`（Thin 函数类型的落点）|
| `_$sBi8_WV` / `_$sytWV` | 1 / 1 | 1 / 1 | 1/1 POD 复用 / `()`（size 0）|
| 其他（`__swiftEmptyArrayStorage` 等）| 3 | — | 非 VWT，`add #0x40` 是别的字段运算 |

**合计 181 处 `&well-known VWT + 0x40` 布局引用、181 个不同函数**（48+41+39+24+18+7+2+1+1；另有 3 处 `add #0x40` 落到非 VWT 绑定，已剔除）（每函数 1 处，即每个「泛型/弹性 struct 的运行时布局补全函数」里各字段各一处）。同期 `bl 0x100976fb8`（`swift_initStructMetadata`）= **126 处**（含非泛型 fixed 路径的 completion 函数）。

### 2.4 结论 2：`0x10098bea0` 的字节原文、位拆与「不自洽」的真相

**字节原文（`r326_dump`/直读）**：
```
10098bea0  10 00 00 00 00 00 00 00   size            = 0x10
10098bea8  10 00 00 00 00 00 00 00   stride          = 0x10
10098beb0  07 00 21 00               flags           = 0x00210007
10098beb4  fe ff ff 7f               extraInhabitants= 0x7ffffffe
```
（前轮 `0x02100007` 是誊写错：`07 00 21 00` 小端 = `0x00210007`。）

**位拆（掩码取自 `swift_MetadataValues.h:222-249` `TargetValueWitnessFlags`）**：

| 位 | 掩码 | 值 | 名 | 含义（同头文件注释）|
|---|---|---|---|---|
| 0-7 | `0x000000FF` | 7 | `AlignmentMask` | align = mask+1 = **8** |
| 16 | `0x00010000` | 1 | `IsNonPOD` | `isPOD() = !(Data & IsNonPOD)` = **false**（非平凡可销毁）|
| 17 | `0x00020000` | 0 | `IsNonInline` | `isInlineStorage() = !(Data & IsNonInline)` = **true（内联）** |
| 19 | `0x00080000` | 0 | `HasSpareBits` | 无 spare bits 标记 |
| 20 | `0x00100000` | **0** | `IsNonBitwiseTakable` | `isBitwiseTakable() = !(Data & …)` = **true**（可按位 take）|
| 21 | `0x00200000` | 1 | `HasEnumWitnesses` | 是 enum |
| 22 | `0x00400000` | 0 | `Incomplete` | 布局完整 |
| 23 | `0x00800000` | 0 | `IsNonCopyable` | copyable |
| 24 | `0x01000000` | 0 | `IsNonBitwiseBorrowable` | 可借用（=1 才置位）|
| 25 | `0x02000000` | 0 | `IsAddressableForDependencies` | 否 |

**为什么这是正常组合**——编译器侧算 flags 的原文（`GenValueWitness.cpp:833-886` `getValueWitnessFlags`）：

```cpp
    bool isInline = packing == FixedPacking::OffsetZero;
    bool isBitwiseTakable = fixedTI->isBitwiseTakable(ResilienceExpansion::Maximal);
    bool isBitwiseBorrowable = fixedTI->isBitwiseBorrowable(ResilienceExpansion::Maximal);
    assert(isBitwiseTakable || !isInline);                       // ← 关键不变量
    bool isAddressableForDependencies = ...isAddressableForDependencies();
    flags = flags.withAlignment(fixedTI->getFixedAlignment().getValue())
                .withPOD(fixedTI->isTriviallyDestroyable(ResilienceExpansion::Maximal))
                .withCopyable(fixedTI->isCopyable(ResilienceExpansion::Maximal))
                .withInlineStorage(isInline)
                .withBitwiseTakable(isBitwiseTakable)
                .withBitwiseBorrowable(!isBitwiseTakable || isBitwiseBorrowable)
                .withAddressableForDependencies(isAddressableForDependencies);
  ...
  if (concreteType.getEnumOrBoundGenericEnum())
    flags = flags.withEnumWitnesses(true);
```
- 不变量 `assert(isBitwiseTakable || !isInline)` 说明：**编译器认为「非 bitwise-takable ⇒ 必非内联」**；反过来 **bitwise-takable 且 size/align 适配缓冲 ⇒ 内联是允许的**（`r235_ValueWitnessTable.h:153` `isValueInline(isBT,size,align) = isBT && size <= sizeof(TargetValueBuffer) && align <= alignof(TargetValueBuffer)`，`NumWords_ValueBuffer = 3`（`swift_MetadataValues.h:46`）⇒ 24 B 阀值；此处 16 ≤ 24、align 8 ≤ 8 ⇒ inline=true）。
- 前轮的「不自洽」完全由 `0x02100007` 这个错值制造：错值把 bit25（AFD）与 bit20（NonBT）置位、把 bit16（NonPOD）清掉，才会推出「NonBT 却 inline」。**真值 `0x00210007` 下无矛盾**：`{16 B, 16 B stride, 非 POD、可位拷可借用、内联、align 8、1 个 enum 见证位}` = 一个 **16 字节非 POD 枚举**的标准 flag（例如两个强引用负载的 multi-payload enum 或 `Optional<非POD 16B>` 一类）。
- 另：`0x10098bea0` **不是 VWT 尾**，是 `emitFixedTypeLayout` 落的 24 B `TypeLayout` 记录（§2.1 规则 ③）。判据：它前面 0x40 字节内没有 8 个函数指针（同区是字符串 `"ReaderPageSelectionOverlayUIView"`，`0x10098be00-0x10098be1f`），而**紧邻的同构 24 B 记录一串**：

| 地址 | size | stride | flags | xi | 解 |
|---|---|---|---|---|---|
| `0x10098be28` | `0x20` | `0x20` | `0x00020007` | `0` | 32 B inline 非 POD 结构 |
| `0x10098be40` | `0x1` | `0x1` | `0x00200000` | `0xfb`(251) | 1 字节 enum，256-5 个 extra |
| `0x10098be58` | `0x10` | `0x10` | `0x02000007` | `0` | 16 B + AFD |
| `0x10098be70` | `0x8` | `0x8` | `0x00210007` | `0x7ffffffe` | 8 B 非 POD enum |
| `0x10098be88` | `0x1` | `0x1` | `0x00000000` | `0xfe`(254) | 1 字节 POD enum（2 case）|
| **`0x10098bea0`** | `0x10` | `0x10` | **`0x00210007`** | `0x7ffffffe` | **16 B 非 POD enum（`_contentHeight` 的静态布局）** |
| `0x10098beb8` | `0x1` | `0x1` | `0x00200000` | `0xfd`(253) | 1 字节 enum（3 case）|
| `0x10098d488` | `0xc2` | `0xc8` | `0x02030007` | `0x7fffffff` | `ReaderSettings` 记录（`fieldTypes[2]`）|
| `0x10098d4e8` | `0x20` | `0x20` | `0x02030007` | `0x7fffffff` | 另一枚 32 B 私有记录 |
| `0x10098d500` | `0x11` | `0x18` | `0x00010007` | `0x7ffffffe` | 17 B 非 POD |

（xi 直方：0/251/253/254 = 由 spare bits 精确算出的 enum 剩余项；`0x7fffffff` 与 `0x7ffffffe` 两种「饱和值」并存——后者见 §四 U1。）

---

## 三、更正前轮

| # | 原表述（位置） | 新证据 | 改判 |
|---|---|---|---|
| 1 | 补证35 §U4.3 / 补证34 §3.2「`0x10098bea0` flags = `0x02100007`，其中 `IsNonBitwiseTakable` 置位而 `IsNonInline` 未置，不自洽」 | 直读字节 `0x10098beb0: 07 00 21 00` = **`0x00210007`**；`getValueWitnessFlags`（`GenValueWitness.cpp:833-886`）算出该组合唯一对应「16 B 非 POD 可位拷内联 enum」 | 数字誊写错；**矛盾不存在**，该记录自洽（§2.4）。`0x10098bea0` 确是编译器占位记录，但**占位的合法性来自 `emitFixedTypeLayout`**，不需要「怀疑它坏了」 |
| 2 | 补证35 §U4.3「本地 Swift 源码副本缺 `emitFieldTypes`（全本地 `.cpp/.h` 零命中）⇒ 定名须取 `TypeMetadataBuilder::emitFieldTypes`」 | 真实函数是 **`irgen::emitTypeLayoutRef`**（`lib/IRGen/MetadataRequest.cpp:3954`）+ `EmitTypeLayoutRef`（同文件 `:3658`）+ `IRGenModule::emitFixedTypeLayout`（`lib/IRGen/GenValueWitness.cpp:1586`）+ `getSingletonAggregateFieldType`（`lib/IRGen/GenType.cpp:2839`）；调用点在 `GenMeta.cpp:3172`（`emitInitializeFieldOffsetVector`，上游行号；本地副本为 3347）| 缺的不是 `GenMeta.cpp` 而是 `MetadataRequest.cpp` / `GenValueWitness.cpp` / `IRGenModule.cpp`。现已取回，标题与判据更正。**无需降级为外部依赖** |
| 3 | 补证34 §U4.2 / 补证35 §U4.2「`fieldTypes[3] = &VWT(_$sBi64_WV)` ⇒ 该字段类型是 `Builtin.Int64`」 | `emitFixedTypeLayout` 的公共布局复用表（§2.1 规则③）：任意 `POD && BT-and-borrowable && xi==0 && (size,align)==(8,8)` 的固定类型都复用 `Builtin.Integer(64)` VWT | 更正为「`maximumListHeight` 是 8/8 POD 类型（`CGFloat` 一类），**并非**字面 `Builtin.Int64`」。这正是「布局等价 builtin 占位」的机制说明 |
| 4 | 补证35 §U4.2「`fieldTypes[0] = &VWT(_$sBbWV)` 对 `items: Array<ID>`——按「布局等价」解释（推断）」 | `getSingletonAggregateFieldType` 解链链：`Array<ID>` → `_ArrayBuffer<ID>`（`r321_ArrayBuffer.swift:29` 唯一存储属性 `_storage`）→ `_BridgeStorage`（`r301_BridgeStorage.swift:37` 唯一存储属性 `rawValue: Builtin.BridgeObject`）→ 白名单 `TheBridgeObjectType` | 从「推断」升为「已证实（源码 + mangling 双向）」；不是「布局等价碰巧”，而是**解链终点** |

---

## 四、未证实

| # | 条目 | 现状与判据 |
|---|---|---|
| U1 | `ExtraInhabitants = 0x7ffffffe` 的产生式（比 `MaxNumExtraInhabitants = 0x7fffffff` 少 1），在 3 枚记录（`0x10098be70`/`0x10098bea0`/`0x10098d500`）出现 | 本地源码副本里所有 `…getFixedExtraInhabitantCount` 产生式（`GenType.cpp:256-267` `getSpareBitExtraInhabitantCount`、`GenEnum.cpp:5854-5866`、`ExtraInhabitants.cpp:49-60` `PointerInfo::getExtraInhabitantCount`）都只会返回「精确值」或 `Min(raw, MaxNumExtraInhabitants)`，**没有 `-1`**。候选解释（未证）：运行时 `KnownMetadata.cpp/getHeapObjectExtraInhabitantCount`（不在本地副本）对「堆对象类/含 ObjC 引用」返回 `Max-1`，以示「饱和但非无限」；或 6.2.1 的 `ExtraInhabitants.cpp` 之外另有 `Nullable` 路径。**待取 `lib/Runtime/KnownMetadata.cpp`** |
| U2 | 字段 2 `settings` 与字段 5 `_contentHeight` 的**确切类型名**（FieldRecord 的 mangledTypeName 是分段符号引用 `\x02\x87\xb0\x0b` / `\x02\xf7\xeb\x0b`，前轮未解） | 现由布局反推：`settings` = `{0xc2/0xc8, 0x02030007, 0x7fffffff}` 与 `ReaderSettings` VWT 尾逐字节同（补证34 已比对），`_contentHeight` = 16 B 非 POD enum（`0x00210007` + `xi 0x7ffffffe`）。**符号引用表未解**（`\x02` 前缀 = mangled-name symbolic reference，需 `__TEXT,__swift5_…` 的 symbolic ref 表或 `swift-demangle` 侧解）——不影响本轮两个闭合结论 |

---

## 五、本轮新脚本 / 新素材清单

| 文件 | 说明 |
|---|---|
| `/tmp/txtr/r366_wvstat.py` | **本轮唯一新脚本**。`rg -B4 'add\s+x\d+, x\d+, #0x40' full.asm` → 回推 `adrp+ldr` 得 GOT 地址 → 查 `r358_binds.json`/`r171_fixups.pkl` 的 bind 名 → 按符号聚合站点数、GOT 槽数、所属函数数（用 `r176_fstarts.json`）。产出 §2.3 表 |
| `/tmp/irgen_dl/`（163 文件，swift-6.2.1-RELEASE `lib/IRGen` 全量）| 本轮从 `raw.githubusercontent.com/swiftlang/swift/swift-6.2.1-RELEASE/lib/IRGen/…` 取回。关键文件：`MetadataRequest.cpp`（`emitTypeLayoutRef` 3954、`EmitTypeLayoutRef` 3658、`visitType` 3711、`visitSILFunctionType` 3752、`visitAnyClassType` 3790、`visitTupleType` 3830）、`IRGenModule.cpp`（`IsWellKnownBuiltinOrStructralType` 1446）、`GenValueWitness.cpp`（`emitFixedTypeLayout` 1586、`getValueWitnessFlags` 833、`getExtraInhabitantCount` 887、`addValueWitness` 1010+）、`GenType.cpp`（`getSingletonAggregateFieldType` 2839、`getSpareBitExtraInhabitantCount` 256）、`GenMeta.cpp`（`emitInitializeFieldOffsetVector` 3137、`emitInitializeFieldOffsetVectorWithLayoutString` 3413+）、`TypeLayout.cpp`（4318 行，`TypeLayoutEntry` 各类）、`GenEnum.cpp`（`getFixedExtraInhabitantCount` 5854） |
| `/tmp/txtr/r366_GenType.cpp` / `r366_GenMeta_upstream.cpp` / `r366_TypeLayout.cpp` / `r366_TypeLayout.h` / `r366_GenType.h` / `r366_GenRecord.h` / `r366_MetadataLayout.h` / `r366_GenStruct.h` / `r366_GenClass.h` / `r366_irgen_list.json` | 同批取回的副本（6.2.1-RELEASE），前轮 `r255_lib_IRGen_GenType.cpp` 只有 3720 行、`GenMeta.cpp` 本地 7871 行版 = 上游同名文件 |

### 复现命令

```bash
# ① 取回 IRGen 源码（与本地 swift_MetadataValues.h 同代：LC_BUILD_VERSION sdk=26.1.0）
curl -sS "https://api.github.com/repos/swiftlang/swift/contents/lib/IRGen?ref=swift-6.2.1-RELEASE" -o /tmp/txtr/r366_irgen_list.json
#   → 163 个 .cpp/.h，逐文件 curl 到 /tmp/irgen_dl/

# ② 四条规则的源码位置
rg -n 'emitTypeLayoutRef' /tmp/irgen_dl/MetadataRequest.cpp          # 3954（定义）+ 3658 class
sed -n '3711,3734p' /tmp/irgen_dl/MetadataRequest.cpp                 # visitType 级联
sed -n '3752,3767p' /tmp/irgen_dl/MetadataRequest.cpp                 # 函数类型专档
sed -n '1446,1472p' /tmp/irgen_dl/IRGenModule.cpp                     # 白名单
sed -n '2839,2895p' /tmp/irgen_dl/GenType.cpp                         # 单字段聚合解链
sed -n '1586,1640p' /tmp/irgen_dl/GenValueWitness.cpp                 # emitFixedTypeLayout 公共表
sed -n '833,886p'   /tmp/irgen_dl/GenValueWitness.cpp                 # getValueWitnessFlags
sed -n '185,242p'   /tmp/txtr/r235_ValueWitness.def                   # TypeLayout 4 字字段序列
sed -n '220,249p'   /tmp/txtr/swift_MetadataValues.h                  # TargetValueWitnessFlags 掩码
sed -n '3529,3535p' /tmp/txtr/swift_Metadata.cpp                      # 消费侧签名（const TypeLayout*）

# ③ 0x10098bea0 直读 + 相邻 24 B 记录扫描
python3 - <<'EOF'
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
def rec(a):
    o=a-BASE; sz,st=struct.unpack_from('<QQ',B,o); fl,xi=struct.unpack_from('<II',B,o+16)
    return 'size=0x%x stride=0x%x flags=0x%08x xi=0x%08x'%(sz,st,fl,xi)
for a in (0x10098be28,0x10098be40,0x10098be58,0x10098be70,0x10098be88,0x10098bea0,0x10098beb8,0x10098d488,0x10098d4e8,0x10098d500):
    print(hex(a), rec(a))
EOF

# ④ 全镜像 builtin 占位统计
python3 /tmp/txtr/r366_wvstat.py
# ⑤ 规模旁证
rg -c 'bl\s+0x100976fb8' /tmp/txtr/full.asm        # 126 = swift_initStructMetadata 调用点
rg -c 'add\s+x\d+, x\d+, #0x40' /tmp/txtr/full.asm # 3066（含大量无关指针运算，须按 ④ 过滤）
```

---

## 六、下轮可接残线

1. **U1 `xi = 0x7ffffffe`**：取 `lib/Runtime/KnownMetadata.cpp`（或 6.2.1 的 `swift_getHeapObjectExtraInhabitantCount`）核对 `MaxNumExtraInhabitants - 1` 的产生式；同时统计全镜像 `__TEXT,__const` 里 24 B `TypeLayout` 记录的 `(flags, xi)` 直方图（可写 `r367_typelayout_scan.py`：以 `stride % align == 0 && flags 高 8 位为 0 && size<=0x1000` 为筛，扫 `0x100980000-0x1009c0000`）——能反向验证「公共表命中」与「私有记录」的比例。
2. **U2 FieldRecord 符号引用**：解 `\x02\x87\xb0\x0b`（`settings`）与 `\x02\xf7\xeb\x0b`（`_contentHeight`）——`\x02` = symbolic reference（mangled name 的 `<symbolic-reference>` 操作码），查 `r321_mangling.rst` 的 `symbolic-reference ::=` 语法 + 镜像里 swift5 的 symbolic-ref 表（或直接 `swift-demangle` 跑这两种字节串），可把两字段类型名钉死。
3. **126 个 `swift_initStructMetadata` 调用点的字段类型分布**：把 §2.3 的 181 个站点按函数归属，与 126 个调用点求交，可得「多少个字段槽用 builtin 复用、多少个用私有 24 B 记录、多少个走运行时」的三分统计（`r366_wvstat.py` 已存 `site_fn`，扩两行即可）。
4. （若继续本轮链）`emitFixedTypeLayout` 的 `PrivateFixedLayouts` 去重键 `{size, xi, align, pod, bt}` 与二进制里私有记录的复用情况对照：同一 key 是否只出现一条（验证去重）。
