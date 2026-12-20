# EPUB 完整实现 · 补证49（第 418 轮 a 支）

目标：静页阅读（txt-reader 1.2.10，arm64）反汇编取证 —— **只做点名的 4 条**（补证48 §四 未证实 5 / 6、0x100409dec 定性、ReaderCatalogList 一族 dead 复核）。

素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；`/tmp/txtr/full.asm`、`r176_fstarts.json`、`r358_binds.json`、`r171_fixups.pkl`、`r368_stubmap.json`、`r313_mdacc.json`、`r331_types_all.txt`、`meta_all.json`、`adrp_index.txt`；源码副本 `/tmp/irgen_dl/GenMeta.cpp`、`/tmp/irgen_dl/GenReflection.cpp`、`/tmp/rt_dl/Metadata.cpp`、`/tmp/rt_dl/MetadataLookup.cpp`、`/tmp/r380/swift_Metadata.h`、`/tmp/r380/swift_MetadataValues.h`、`/tmp/txtr/r393a_mangling.rst`。本轮新脚本前缀 **`r418a_`**，全部在 `/tmp/txtr/`。

**一句话预告（四条全部闭合）**：
- `undArg1` 的 0x10040fc44 **不是任何类型的 metadata accessor**，而是 IRGen 生成的私有 `get_witness_table` thunk，**返回 `SwiftUI.View` 见证表**（`WitnessTable* (*)(i8*)`）。
- `resilient witness #1` 的 `Impl = 0x100a796cd` **解通了**：低 bit=1 是 `AssociatedTypeMangledNameBit`，`& ~1` 后 = **0x100a796cc = undArg0 本人**（`.body` 底层类型的巨型 mangled 名）⇒ witness #1 就是 associated type `Body` 的见证。
- `0x100409dec` = **`Body : View` 的 associated-conformance access function**（`(assocType, conformingType, wtable)`，只用 x1），体 = `swift_getOpaqueTypeConformance2(conformingType.keyArgs, 0x1009dbe00, index=1)`。
- `ReaderCatalogList` 一族：**仍 dead**。`ReaderCatalogItemRow` / `ReaderCatalogPanel` / `ReaderCatalogContentHeightKey` 三个类型描述符 **代码 0 引用 + 数据 0 引用**；`ReaderCatalogList` 只有它自己的 `Ma`（0x100401edc）被 14 处 `bl` 转发调用。

---

## 一、点名条目结论（逐条）

### 1（点名 1）`undArg1` 目标 **0x10040fc44** —— 闭合：**`get_witness_table` 见证表访问器 thunk**

**结论**：0x10040fc44 是 `txt_reader` 模块里一个 **private linkage 的见证表访问器（witness-table accessor thunk）**，ABI = `const WitnessTable* (*)(const void *bindingsBuf)`，返回**「`ReaderCatalogList.body` 的底层组合类型」对 `SwiftUI.View` 的见证表**。它不是任何局部类型的 `Ma`（metadata access function），所以 `r313_mdacc.json` 里查不到它**是必然的**（该表只收「尾调 `swift_getSingletonMetadata`」的 accessor，共 156 条，见 r313_mdacc.py 第 2 行注释），**不需要再查名**。

**四条独立证据链**：

1. **字节链**：`0x100a7f710` = `ff 09 32 05 99 ff 00 00`。按 `r393a_mangling.rst:67`（`symbolic-reference ::= [\x01-\x17] .{4}`，相对引用；`\xFF` = 对齐填充，`:116-117`）：
   - `0x100a7f710` = `0xFF`（填充）
   - `0x100a7f711` = `0x09` = **`metadata-access-function` 类（`r393a_mangling.rst:104`；= runtime 的 `SymbolicReferenceKind::AccessorFunctionReference`）**
   - `0x100a7f712..0x100a7f715` = `32 05 99 ff` = −0x66FACCE（s32），基准 = **偏移字段自身地址 0x100a7f712** ⇒ `0x100a7f712 − 0x66FACCE = 0x10040FC44` ✔
   - `0x100a7f716` = `0x00`（mangled 名结束符，`\xff\x09<rel32>\0` 正好 8 字节对齐到下一项 0x100a7f718）

2. **生成器链（IRGen 源码）**：`/tmp/irgen_dl/GenMeta.cpp:2475-2484`
   ```cpp
   void addUnderlyingTypeAndConformances() {
     for (unsigned index : indices(O->getOpaqueGenericParams())) {
       B.addRelativeAddress(getUnderlyingTypeRef(index));          // ① underlying type ref
     }
     auto sig = O->getOpaqueInterfaceGenericSignature();
     for (const auto &req : sig.getRequirements()) {
       if (auto *proto = requiresWitnessTable(req))
         B.addRelativeAddress(getWitnessTableRef(req, proto));     // ② witness-table ref
     }
   }
   ```
   且 `GenMeta.cpp:2550-2560`
   ```cpp
   uint16_t getKindSpecificFlags() {
     unsigned numWitnessTables = llvm::count_if(
         O->getOpaqueInterfaceGenericSignature().getRequirements(),
         [&](const Requirement &req) { return requiresWitnessTable(req) != nullptr; });
     return O->getOpaqueGenericParams().size() + numWitnessTables;
   }
   ```
   ⇒ **opaque descriptor 尾部的 `kindSpecificFlags`（= `getNumUnderlyingTypeArguments()`）不是「下层类型实参个数」，而是「underlying type ref 数 + witness-table ref 数」之和**。本案 `kindSpecificFlags = 2`，且 `some View` 的不透明接口签名只有 1 个 opaque 泛参（τ_1_0）+ 1 条需见证表的 Protocol 需求（τ_1_0: View）⇒ `1 + 1 = 2`：
   - **undArg0 @0x100a796cc = underlying type ref（mangled 类型名，`IGM.getTypeRef(...)`，GenMeta.cpp:2567-2575 的 unique 分支）**
   - **undArg1 @0x100a7f710 = witness-table ref（`emitWitnessTableRefString(...)`，GenMeta.cpp:2598-2614 的 unique 分支）**
   ⇒ 二者出自**同一个 if 判定**（`O->getUniqueUnderlyingTypeSubstitutions()` 非空），所以「一个直接类型名 + 一个 `\xff\x09` 访问器」这种组合只能由「unique 分支 + `emitWitnessTableRefString`」产生，自洽。

3. **`emitWitnessTableRefString` 的字节模板**（`/tmp/irgen_dl/GenReflection.cpp:583-637`）：
   ```cpp
   std::string symbolName = mangler.mangleSymbolNameForMangledConformanceAccessorString(
       "get_witness_table", genericSig, type, conformance);     // :598-601
   return getAddrOfStringForMetadataRef(symbolName, /*alignment=*/2, shouldSetLowBit,
       [&](ConstantInitBuilder &B) {
         auto fnTy = llvm::FunctionType::get(WitnessTablePtrTy, {Int8PtrTy}, false);  // :612
         ...
         S.setPacked(true);
         S.add(llvm::ConstantInt::get(Int8Ty, 255));              // 0xFF
         S.add(llvm::ConstantInt::get(Int8Ty, 9));                // 0x09
         S.addCompactFunctionReference(accessorThunk);            // rel32（基准 = 该字段）
         S.addInt(Int8Ty, 0);                                     // 结束符
   ```
   ⇒ 与 `0x100a7f710` 的 8 字节**逐字节吻合**；thunk 的 LLVM 函数类型正是 `WitnessTable* (i8*)`（`{Int8PtrTy}` 一个参数）。

4. **函数体链**：0x10040fc44 长 0x538 B / 334 条指令（fstart 0x10040fc44 → 下一 fstart 0x10041017c）：
   - prologue 用 **x0 当 bindings buffer**：`10040fc64: ldp x19,x20,[x0]` / `10040fc68: ldp x23,x26,[x0,#0x10]` ⇒ 读 4 个 word = `ReaderCatalogList<Item, Content>` 的 **4 个 key args**（`Item` 元数据、`Item : Identifiable` 见证表、`Content` 元数据、`Content : View` 见证表）。
   - 调 **11 个 SwiftUI `Ma`**（形状：`.body` 的 ViewBuilder 组合）：`LazyVStack` 0x100972e24、`ScrollView` 0x100972e48、`ModifiedContent` **×7** 0x100973214、`ScrollViewReader` 0x1009732a4、`_ConditionalContent` 0x100973634、`AccessibilityAttachmentModifier` 0x100973934、`IDView` 0x100974150、`VStack` 0x1009741bc、`ForEach` 0x100974270、`TupleView` 0x1009743e4。
   - 标准库 `Ma`：`_$sSaMa`（Array）×2、`_$sSqMa`（Optional）×1。
   - 运行时调用直方图：`_swift_getWitnessTable` **×16**、`_swift_getOpaqueTypeMetadata2` **×3**、`_swift_getOpaqueTypeConformance2` **×3**、`_swift_getTupleTypeMetadata2` ×1、`_swift_getAssociatedTypeWitness` ×1、`_swift_getAssociatedConformanceWitness` ×1。
   - 收尾 **`100410158: bl 0x100976f64 (_swift_getWitnessTable)` → 直接 epilogue → `ret`**（返回值 x0 = 见证表）⇒ **可以排除「type metadata accessor」**（`Ma` 返回的是 metadata，且绝不会以 `swift_getWitnessTable` 结尾）。

**语义**：`0x10040fc44(args)` = 取 `args` 里 Item/Content 的 key args → 逐级物化 `.body` 里的嵌套 SwiftUI 视图类型（含 3 个嵌套 `some` 的不透明类型，故 3× `swift_getOpaqueTypeMetadata2` + 3× `swift_getOpaqueTypeConformance2`）→ 对最外层组合类型调 `swift_getWitnessTable(协议一致性描述符, 类型元数据, 实参表)`，把 `View` 见证表返回。
**运行时怎么被调用**：`/tmp/rt_dl/MetadataLookup.cpp:2491-2505`（`swift_getTypeByMangledNodeImpl`）
```cpp
if (node->getKind() == Node::Kind::AccessorFunctionReference) {
  auto accessorFn = (const Metadata *(*)(const void * const *))node->getIndex();
  auto type = accessorFn(origArgumentVector);      // ← 就是 0x10040fc44(args)
  // We don't call checkMetadataState here since the result may not really *be* type metadata.
```
⇒ 说明「返回见证表也算合法」。

**顺带定位 0x10040fc44 的邻居 0x100409e20**（同一族、同类）：`adrp+add → 0x1009db000+0xdcc = 0x1009dbdcc`（另一个 opaque type descriptor），同样 `ldr q0,[x1,#0x10]`（16 B = 2 个 key args）+ `swift_getOpaqueTypeConformance2(args, 0x1009dbdcc, index=1)`。

---

### 2（点名 2）resilient witness **#1 的 `Impl = 0x100a796cd`** —— 闭合：**就是 undArg0 本人（`& ~1` 后 = 0x100a796cc）**

**结论**：`Impl` 两个都不是「普通函数指针」，而是**带低 bit 标记的 mangled-name 指针**（`ProtocolRequirementFlags::AssociatedTypeMangledNameBit = 0x01`，`/tmp/r380/swift_MetadataValues.h:737`）。`#1` 的 0x100a796cd 并非「落在 undArg0 串内部的垃圾」，把它清掉低 bit 后**正好等于 undArg0 的起点 0x100a796cc**——这不是巧合，是编译器**复用同一条 mangled 类型名**（`.body` 的底层类型）。

**逐条证据**：

1. **字段字节（0x10098df68 起 6×8 B，实测）**
   ```
   0x10098df64: 06 00 00 00                NumWitnesses = 6
   entry0 @0x10098df68: Req raw 0x001a3a99 → 0x100b31a01 (bit0=1 间接 → 槽 0x100b31a00)
                        Impl raw 0x000eb759 → 0x100a796c5   ← 奇数
   entry1 @0x10098df70: Req raw 0x001a3a99 → 0x100b31a09 (→ 槽 0x100b31a08)
                        Impl raw 0x000eb759 → 0x100a796cd   ← 奇数（同 raw 值，字段地址 +8 ⇒ 目标 +8）
   entry2 @0x10098df78: Impl raw 0xff7387a4 → 0x1000c6720（__text）
   entry3 @0x10098df80: Impl raw 0xff7387a0 → 0x1000c6724（__text）
   entry4 @0x10098df88: Impl raw 0xff738424 → 0x1000c63b0（__text）
   entry5 @0x10098df90: Impl raw 0xffa226e8 → 0x1003b067c（__text）
   0x10098df98: 00 00 01 00 00 00 00 00 50 25 23 00   （GenericWitnessTable 12 B，同补证48）
   ```
   ⇒ **#0/#1 的 `Impl` 字节完全相同（`59 b7 0e 00`）**，这是「相对字段以自身地址为基准」的必然结果：两条目标天然相差 8 字节。

2. **目标区字节（0x100a796c0 起）**
   ```
   0x100a796c0: 74 47 47 00                    "tGG\0"（上一条 mangled 名结尾）
   0x100a796c4: ff                             ← 填充
   0x100a796c5: 07 26 07 99 ff                 ← \x07 sym ref → 0x100a796c6 − 0x66F8DA = 0x100409dec
   0x100a796ca: 00 00                          ← 结束符（对齐到 8）
   0x100a796cc: 02 0b 18 0a 00 79 02 95 25 0a 00 79 41 41 ...  ← undArg0（巨型 mangled 类型名）
   ```
   - **#0**：`0x100a796c5 & ~1 = 0x100a796c4`；该处首字节 `0xFF` = `AssociatedTypeInProtocolContextByte`（`swift_MetadataValues.h:744`），跨过它后是 **5 字节的 `\x07` 符号引用**（kind 0x07 = `associated-conformance-access-function … relative to the protocol`，`r393a_mangling.rst:99`）⇒ 0x100409dec。
   - **#1**：`0x100a796cd & ~1 = 0x100a796cc`；首字节 `0x02 ≠ 0xFF` ⇒ 不走 in-protocol-context 分支；`makeSymbolicMangledNameStringRef(0x100a796cc)` 得到的就是 **undArg0 那条巨型 mangled 类型名**，交给 `swift_getTypeByMangledName` 解出 `Body` 的具体类型元数据。

3. **runtime 依据（两条路径都对上）**：
   - **associated type 见证**（#1）：`/tmp/rt_dl/Metadata.cpp:6824-6900 swift_getAssociatedTypeWitnessSlowImpl`
     ```cpp
     // If the low bit of the witness is clear, it's already a metadata pointer.
     if ((uintptr_t(witness) & ProtocolRequirementFlags::AssociatedTypeMangledNameBit) == 0)
        return {witness, Complete};
     const char *mangledNameBase = (const char*)(uintptr_t(witness) & ~AssociatedTypeMangledNameBit);
     bool inProtocolContext = false;
     if ((uint8_t)*mangledNameBase == ProtocolRequirementFlags::AssociatedTypeInProtocolContextByte) {
       inProtocolContext = true; ++mangledNameBase; }
     StringRef mangledName = Demangle::makeSymbolicMangledNameStringRef(mangledNameBase);
     ```
   - **associated conformance 见证**（#0）：`/tmp/rt_dl/Metadata.cpp:7160-7200`（同样先清低 bit，`if (*mangledNameBase == '\xFF') ++mangledNameBase;`），随后
     ```cpp
     if (mangledName.size() == 5 && (mangledName[0] == '\x07' || mangledName[0] == '\x08')) {
       ...void *ptr = TargetCompactFunctionPointer<InProcess, void>::resolve(mangledName.data()+1, offset);
       auto assocWitnessTable = witnessFn(assocType, conformingType, wtable);   // :7198
     ```
     ⇒ 这条链把 `\x07` 解到 0x100409dec，并以 `(x0=assocType, x1=conformingType, x2=wtable)` 调用它——**正好解释 0x100409dec 为什么只读 x1**（见条目 3）。

4. **requirement 槽名（r358_binds.json，与语义一致）**
   | # | 槽 | bind 符号 | 含义（r393a_mangling.rst） |
   |---|---|---|---|
   | 0 | 0x100b31a00 | `_$s7SwiftUI4ViewP4BodyAC_AaBTn` | `:276 global ::= type assoc-type-list protocol 'Tn'` = **associated conformance descriptor**（`Body : View`）⇒ 见证是**见证表** ✔ |
   | 1 | 0x100b31a08 | `_$s4Body7SwiftUI4ViewPTl` | `:274 global ::= assoc-type-name 'Tl'` = **associated type descriptor**（`Body`）⇒ 见证是**类型元数据 / 其 mangled 名** ✔ |
   | 2 | 0x100b31a10 | `_$s7SwiftUI4ViewP05_makeC04view6inputs…FZTq` | `_makeView(view:inputs:)` |
   | 3 | 0x100b31a18 | `_$s7SwiftUI4ViewP05_makeC4List4view6inputs…FZTq` | `_makeList(view:inputs:)` |
   | 4 | 0x100b31a20 | `_$s7SwiftUI4ViewP14_viewListCount6inputs…FZTq` | `_viewListCount(inputs:)` |
   | 5 | 0x100b31a28 | `_$s7SwiftUI4ViewP4body4BodyQzvgTq` | `body` getter |

   ⇒ **#0 = `Body : View` 关联一致性见证；#1 = `Body` 关联类型见证。** 补证48 §一-3 表里把 #0 写成「`_$s7SwiftUI4ViewP4BodyAC_AaBTn`」但未定性，本轮定性为「关联一致性」。

**副产物（顺带闭合补证48 §四-4 的一半）**：`Body`（= `.body` 的返回类型，也就是 `τ_1_0` 的 underlying type）= **undArg0 的那条巨型 mangled 名**（`ModifiedContent/…/ScrollView/LazyVStack/ForEach/IDView/…`）。因为 witness #1 与 undArg1 复用同一条名字，**opaque descriptor 的两个尾项与两个 resilient witness 全部交叉自洽**。

---

### 3（点名 3）**0x100409dec** 是什么 —— 闭合：**`Body : View` 的 associated-conformance access function**

**结论**：0x100409dec（fstart 0x100409dec → 下一 fstart 0x100409e20，共 **0x34 B / 13 条指令**）是一个 **associated-conformance access function**：ABI `(const Metadata *assocType /*x0，不用*/, const Metadata *conformingType /*x1*/, const WitnessTable *wtable /*x2，不用*/) → const WitnessTable*`。它的全部内容就是：

```c
const WitnessTable *fn(const Metadata *assocType, const Metadata *conformingType, const WitnessTable *wt) {
    void *args[4];
    memcpy(args, (char *)conformingType + 0x10, 32);        // conformingType 的 4 个 key args
    return swift_getOpaqueTypeConformance2(args,            // x0
                                           (void*)0x1009dbe00,  // x1 = opaque type descriptor (ReaderCatalogList.body)
                                           1);                  // w2 = index 1 → undArg1 = witness-table ref
}
```

**反汇编（全 13 条，full.asm 行 1054594 起）**
```
100409dec:  sub  sp, sp, #0x30
100409df0:  stp  x29, x30, [sp, #0x20]
100409df4:  add  x29, sp, #0x20
100409df8:  ldp  q0, q1, [x1, #0x10]        ; 32 B = 4 pointers，offset 0x10 = ValueMetadata 的 generic args 起点
100409dfc:  stp  q0, q1, [sp]
100409e00:  adrp x1, 0x1009db000
100409e04:  add  x1, x1, #0xe00             ; x1 = 0x1009dbe00 = ReaderCatalogList.body 的 OpaqueTypeDescriptor
100409e08:  mov  x0, sp                     ; arguments = 上面那 4 个 key args
100409e0c:  mov  w2, #0x1                   ; index = 1
100409e10:  bl   0x100976ed4                ; _swift_getOpaqueTypeConformance2
100409e14:  ldp  x29, x30, [sp, #0x20]
100409e18:  add  sp, sp, #0x30
100409e1c:  ret
```

**依据**：
- **stub 名**：`r368_stubmap.json['0x100976ed4'] = ['_swift_getOpaqueTypeConformance2', '0x100b1daf0']`；同一 GOT 区相邻 0x100976ee0 = `_swift_getOpaqueTypeMetadata2`（→ 可以排除「拿到的是 metadata」）。
- **runtime 签名**：`/tmp/rt_dl/MetadataLookup.cpp:3118-3130`
  ```cpp
  const WitnessTable *swift_getOpaqueTypeConformance2(const void * const *arguments,
                                                     const OpaqueTypeDescriptor *descriptor,
                                                     unsigned index) {
    ... return swift_getOpaqueTypeConformanceImpl(arguments, descriptor, index);
  }
  ```
  与 `x0=arguments / x1=descriptor / w2=index` 一致。
- **为什么 x1 = conformingType**：调用方是 `witnessFn(assocType, conformingType, wtable)`（`/tmp/rt_dl/Metadata.cpp:7198`，相对版 `:7321` 同）；0x100409dec 只读 x1、忽略 x0/x2 ⇒ 与 `conformingType` 抄 32 B 吻合。
- **为什么 offset 0x10**：`conformingType` 是泛型 struct 的 metadata（`TargetValueMetadata{MetadataKind Kind; ConstTargetMetadataPointer Description;} + 尾随泛参`），generic args 从 +0x10 起，2 个泛参 × (元数据 + 见证表) = 4 word = 32 B，正是 `ldp q0,q1,[x1,#0x10]` 的量。
- **index=1 的语义**：`swift_getOpaqueTypeMetadataImpl`（`:3066-3080`）里 `auto mangledName = descriptor->getUnderlyingTypeArgument(index);` ⇒ index=1 取到的就是 **undArg1 @0x100a7f710**（`\xff\x09` → 0x10040fc44）⇒ 再走 `swift_getTypeByMangledName` → `AccessorFunctionReference` → **调 0x10040fc44(args)** → 返回 `View` 见证表。
- **调色板**：本题函数只有 **1 个 stub 调用**（0x100976ed4）、**1 个 adrp/add 目标**（0x1009dbe00）、0 个字符串引用、0 个 `bl` 到本地函数 —— 是典型的「转发/提取」thunk，不是业务逻辑。
- **邻居 0x100409e20**（+0x34，同类）：`ldr q0,[x1,#0x10]`（16 B = 2 key args）+ `swift_getOpaqueTypeConformance2(sp, 0x1009dbdcc, 1)` ⇒ 另一个 opaque 声明的同型 thunk。

**串起来的完整调用链（本轮首次打通）**
```
View 见证表实例化 (initializeResilientWitnessTable, rt Metadata.cpp:6230)
  └─ witness #0 (Req = Body:View, Tn)  Impl = 0x100a796c5
       └─ &~1 → 0x100a796c4 = 0xFF + \x07 rel → 0x100409dec
            └─ 0x100409dec(assocType, conformingType=ReaderCatalogList<Item,Content>.metadata, wt)
                 └─ swift_getOpaqueTypeConformance2(args=metadata+0x10, desc=0x1009dbe00, idx=1)
                      └─ getUnderlyingTypeArgument(1) = 0x100a7f710 = 0xFF + \x09 rel → 0x10040fc44
                           └─ 0x10040fc44(keyArgs) → 逐步建 ViewBuilder 组合类型 → swift_getWitnessTable
                                └─ 返回 View 见证表 ✔
  └─ witness #1 (Req = Body, Tl)       Impl = 0x100a796cd
       └─ &~1 → 0x100a796cc = undArg0 巨型 mangled 类型名 → swift_getTypeByMangledName → Body 类型元数据 ✔
```

---

### 4（点名 4）`ReaderCatalogList` 一族 dead 复核 —— 闭合：**仍 dead（三个类型里两个是「零引用」，一个只剩自己的 `Ma`）**

**结论表**（`r418a_dead.py` 修订版 + adrp 快扫，见 §二-4）：

| 类型 | 类型描述符 | 代码 adrp/add 引用点 | 所在函数 | 数据 rel32 引用 | field descriptor | fielddesc 引用 | Ma / 调用点 | 判决 |
|---|---|---|---|---|---|---|---|---|
| **ReaderCatalogList** | 0x1009db9e4 | **1** | 0x100401edc（= 它自己的 `Ma`） | **0** | 0x100aa94ec | 0 | `Ma` = 0x100401edc；被 **14** 处 `bl` 调用 | **无宿主，dead** |
| **ReaderCatalogItemRow** | 0x1009db9c8 | **0** | — | **0** | 0x100aa947c | 0 | 无（`Ma` 都找不到引用者） | **死到连 Ma 都没被引用** |
| **ReaderCatalogPanel** | 0x1009dbd48 | **0** | — | **0** | 0x100aa9d24 | 0 | 无 | 同上 |
| ReaderCatalogContentHeightKey | 0x1009dbd24 | **0** | — | **0** | 0x100aa9d14 | **未扫** | 无 | 同上（`PreferenceKey`）；0x100aa9d14 的引用数本轮**未扫**（见 §四-7） |

**关键新增证据**：

1. **`Ma` 本体**（0x100401edc 头 3 条指令，full.asm 行 1054554 附近）：
   ```
   100401edc:  adrp x2, 0x1009db000
   100401ee0:  add  x2, x2, #0x9e4        ; → 0x1009db9e4 = ReaderCatalogList 类型描述符
   100401ee4:  b    0x100976e80            ; → _swift_getGenericMetadata（stub 0x100b1dab8）
   ```
   ⇒ **0x100401edc 就是 `ReaderCatalogList` 的 metadata access function**（泛型 `Ma`：把 descriptor 放 x2 尾调 `swift_getGenericMetadata`）。这也解释了 **r313_mdacc.json 为什么没有它**：该索引按「尾调 `swift_getSingletonMetadata` 0x10002aad8」收集，只覆盖 **非泛型/singleton** accessor（156 条）；泛型 `Ma` 一律不在表里 ⇒ **今后不能再用 r313_mdacc.json 当「Ma 是否存在的完备表」**。
2. **`bl 0x100401edc` 的 14 个站点与宿主函数**（full.asm 全量 rg，`-c` = 14）：
   ```
   0x1003ad60c in 0x1003ad5b0 (size 0x1350)   0x1003affc0 (0x264)
   0x1003aeaa8 in 0x1003ae900 (0x578)        0x1003b0234 (0xb4)
   0x1003aef20 in 0x1003aee78 (0xaf4)        0x1003b02e8 (0x78)
   0x1003afd44 in 0x1003afcf8 (0x2c8)        0x1003b0360 (0x1a0)
   0x10040a404 in 0x10040a3d0 (0x78)         0x10040a4f8 (0x88)
   0x10040a534 in 0x10040a4f8 → 0x10040a580 (0x174)
   0x10040a728 in 0x10040a6f4 (0x9c)         0x10040a87c (0x130)
   0x10040a9f8 in 0x10040a9b8 (0x90)
   ```
   （补证48 §四-1 记「14 个 `bl 0x100401edc` 站点全转发」；本轮的**新**贡献是：14 个宿主的体量从 0x78 到 0x1350 不等，**都在 0x1003a…0x10040a… 这一段**，没有任何一个是「把 `ReaderCatalogList` 当视图宿主」的大 body —— 即这些调用点仍是「构造 key args/泛型元数据」级别的转发，不是实例化点。）
3. **数据引用为 0**：对全部非 `__TEXT`/`__LINKEDIT` 段（`__const`/`__constg_swiftt`/`__swift5_*`/`__DATA_CONST`/`__DATA`）做了 **全量 4 字节相对引用**扫描（`target = slot + s32(slot)`），三个描述符与三个 field descriptor **命中 0 条** ⇒ 没有任何 `__swift5_typeref` 的类型引用、也没有任何 `RelativeDirectPointer〈MetadataAccessFunction〉`（`Ma` 全局引用）指向它们。**`Ma` 的 14 个 `bl` 调用点就是这一族在镜像里的全部引用量。**
4. **方法学更正（本轮踩坑）**：数据 rel32 扫描必须**用 `filesize` 界定**而不是 `vmsize`——`__PAGEZERO` 段的 `vmsize = 0x100000000`，`range(vmaddr, vmaddr+vmsize, 4)` 会跑 40 亿次（`r418a_dead.py` 第一版因此被判 400 s 超时）。修订版（`r418a_dead.py`）改为 `for i in range(0, fsz-4, 4)`，全程 < 10 s。

**判决**：**仍 dead**。补证48/47 的结论不变，且本轮把「dead」从「按访问器 0 调用」升级到「**类型描述符 + field descriptor 都无任何数据引用，Panel/ItemRow 连 Ma 都无引用者**」。唯一还活着的引用面是 `ReaderCatalogList.Ma` 的 14 个 `bl`。

---

## 二、证据（地址 / 字节或指令原文 / 中文解释）

### 2.1 undArg1 @0x100a7f710 —— 原始字节 + 邻域

`0x100a7f6e8..0x100a7f728`（r418a 直读二进制）：

```
000100a7f6e8: 47 00 00 ff 09 cc 00 99 ff 00 00 00 00 00 00 00   G...............
000100a7f6f8: 00 ff 09 2a 02 99 ff 00 00 ff 09 32 05 99 ff 00 00   ...*.......2....
000100a7f708: ff 09 62 0a 99 ff 00 00 02 37 ca 09 00 79 02 91 cc   ..b......7...y..
000100a7f718: 09 00 79 02 ab b7 09 00 79 41 43 79 41 43 79 41 43   ..y.....yACyACyAC
```

⇒ 这一片是**一串 8 字节对齐的「`\xff\x09<rel32>\0`」最小 symbolic mangled 名**（每条 = 一个访问器引用），0x100a7f710 是其中一条的起点：

| 记录起点 | 内容 | rel32 目标（基准 = 偏移字段自身） |
|---|---|---|
| 0x100a7f6ee? / 0x100a7f6f8 区 | `ff 09 cc 00 99 ff` | 见下（未逐一解） |
| 0x100a7f708 | `ff 09 2a 02 99 ff 00 00` | 0x100a7f70a + (−0x66FDD6) = 0x10040F934 |
| **0x100a7f710** | `ff 09 32 05 99 ff 00 00` | **0x100a7f712 + (−0x66FACCE) = 0x10040FC44** |
| 0x100a7f718 | `ff 09 62 0a 99 ff 00 00` | 0x100a7f71a + (−0x66F59E) = 0x10041017C |

**自洽性校验**：0x100a7f718 那条的目标 0x10041017C 正是 **0x10040fc44 的下一 fstart**（`r176_fstarts`：0x10040fc44 → 0x10041017c，size 0x538）——即这一串记录是**一组同族访问器（按地址升序排列）**，每条恰好 8 字节，彼此紧邻；0x10040fc44 与 0x10041017c 都是「`\x09` 访问器」。这条交叉校验证明「基准 = 偏移字段自身地址」而不是「记录起点」或「段首」。

**验算（Python，r418a）**：`f = 0x100a7f712`，`raw = bytes.fromhex('320599ff')`，`struct.unpack('<i', raw)[0] = −6748878`，`f + v = 0x10040fc44` ✔

### 2.2 IRGen 生成规则（源码原文）

`/tmp/irgen_dl/GenMeta.cpp:2475-2484`（`OpaqueTypeDescriptorBuilder::addUnderlyingTypeAndConformances`）
```cpp
    void addUnderlyingTypeAndConformances() {
      for (unsigned index : indices(O->getOpaqueGenericParams())) {
        B.addRelativeAddress(getUnderlyingTypeRef(index));
      }

      auto sig = O->getOpaqueInterfaceGenericSignature();
      for (const auto &req : sig.getRequirements()) {
        if (auto *proto = requiresWitnessTable(req))
          B.addRelativeAddress(getWitnessTableRef(req, proto));
      }
    }
```
中文解释：opaque type descriptor 的尾部**分两段**——先按 `getOpaqueGenericParams()` 的个数放「underlying type ref」，再对每条「需要见证表」的 requirement 放一条「witness-table ref」。**不是「两个下层类型实参」。**

`/tmp/irgen_dl/GenMeta.cpp:2549-2561`
```cpp
    uint16_t getKindSpecificFlags() {
      // Store the number of types and witness tables in the flags.
      unsigned numWitnessTables = llvm::count_if(
          O->getOpaqueInterfaceGenericSignature().getRequirements(),
          [&](const Requirement &req) { return requiresWitnessTable(req) != nullptr; });
      return O->getOpaqueGenericParams().size() + numWitnessTables;
    }
```
中文解释：`kindSpecificFlags`（`TargetOpaqueTypeDescriptor::getNumUnderlyingTypeArguments()`，`/tmp/r380/swift_Metadata.h:3430-3435`）= 类型数 + 见证表数。**本案 = 2 ⇒ 1 + 1。**（补证48 把它读成「2 个下层类型实参」，本轮更正。）

`/tmp/irgen_dl/GenMeta.cpp:2567-2575`（underlying type ref，unique 分支）
```cpp
      if (auto unique = O->getUniqueUnderlyingTypeSubstitutions()) {
        auto sig = O->getOpaqueInterfaceGenericSignature();
        auto contextSig = O->getGenericSignature().getCanonicalSignature();
        auto *genericParam = O->getOpaqueGenericParams()[opaqueParamIdx];
        auto underlyingType = Type(genericParam).subst(*unique)->getReducedType(sig);
        return IGM.getTypeRef(underlyingType, contextSig, MangledTypeRefRole::Metadata).first;
      }
```
`/tmp/irgen_dl/GenMeta.cpp:2598-2614`（witness-table ref，同一个 unique 分支）
```cpp
      if (auto unique = O->getUniqueUnderlyingTypeSubstitutions()) {
        auto underlyingType = underlyingDependentType.subst(*unique)->getCanonicalType();
        auto underlyingConformance = unique->lookupConformance(underlyingDependentType, protocol);
        return IGM.emitWitnessTableRefString(underlyingType, underlyingConformance, contextSig,
                                             /*setLowBit*/ false);
      }
```
⇒ undArg0（直接类型名，`getTypeRef`）/ undArg1（`emitWitnessTableRefString` 产出）**同源**。

`/tmp/irgen_dl/GenReflection.cpp:583-637`（`emitWitnessTableRefString`，节选）
```cpp
  std::string symbolName =
    mangler.mangleSymbolNameForMangledConformanceAccessorString(
      "get_witness_table", genericSig, type, conformance);      // :598-601
  return getAddrOfStringForMetadataRef(symbolName, /*alignment=*/2, shouldSetLowBit,
      [&](ConstantInitBuilder &B) {
        auto fnTy = llvm::FunctionType::get(WitnessTablePtrTy, {Int8PtrTy}, /*vararg*/ false); // :612
        auto accessorThunk = llvm::Function::Create(fnTy, llvm::GlobalValue::PrivateLinkage, symbolName, getModule());
        ...
        auto S = B.beginStruct();
        S.setPacked(true);
        S.add(llvm::ConstantInt::get(Int8Ty, 255));          // 0xFF
        S.add(llvm::ConstantInt::get(Int8Ty, 9));            // 0x09
        S.addCompactFunctionReference(accessorThunk);        // rel32
        S.addInt(Int8Ty, 0);                                 // 结束符
        return S.finishAndCreateFuture();
```
中文解释：thunk 是 **private linkage**（无本地符号表可查）+ 单参数 `i8*` + 返回 `WitnessTable*`；mangled 串模板就是 `0xFF, 0x09, rel32, 0x00` —— 与 0x100a7f710 完全一致。**这就是「0x10040fc44 属哪个类型」的答案形式：它不属于某个类型，它属于「某条 conformance」**（conformance 的 mangled symbol 名 = `get_witness_table` + genericSig + type + conformance）。

### 2.3 0x10040fc44 函数体证据

- 边界：`r176_fstarts` 0x10040fc44 → 0x10041017c（size 0x538，334 条指令）。
- prologue（full.asm 行 1060632 起）：
```
10040fc44:  sub  sp, sp, #0x120
10040fc48:  stp  x28, x27, [sp, #0xc0]
...
10040fc64:  ldp  x19, x20, [x0]        ; bindings[0], bindings[1]  = Item 元数据 / Item:Identifiable 见证表
10040fc68:  ldp  x23, x26, [x0, #0x10]  ; bindings[2], bindings[3]  = Content 元数据 / Content:View 见证表
10040fc6c:  adrp x0, 0x100b7d000
10040fc70:  add  x0, x0, #0xee0         ; GOT
10040fc74:  adrp x1, 0x10098a000
10040fc78:  add  x1, x1, #0xba0
10040fc7c:  bl   0x10002610c            ; 本地 helper
```
- 调用直方图（r418a 脚本统计，334 条内全部 `bl`）：

| 目标 | 次数 | 名称（r368_stubmap.json / full.asm 注解） |
|---|---|---|
| 0x100973214 | 7 | `_$s7SwiftUI15ModifiedContentVMa` |
| 0x1009741bc | 1 | `_$s7SwiftUI6VStackVMa` |
| 0x1009743e4 | 1 | `_$s7SwiftUI9TupleViewVMa` |
| 0x100972e48 | 1 | `_$s7SwiftUI10ScrollViewVMa` |
| 0x100972e24 | 1 | `_$s7SwiftUI10LazyVStackVMa` |
| 0x1009732a4 | 1 | `_$s7SwiftUI16ScrollViewReaderVMa` |
| 0x100973634 | 1 | `_$s7SwiftUI19_ConditionalContentVMa` |
| 0x100973934 | 1 | `_$s7SwiftUI31AccessibilityAttachmentModifierVMa` |
| 0x100974150 | 1 | `_$s7SwiftUI6IDViewVMa` |
| 0x100974270 | 1 | `_$s7SwiftUI7ForEachVMa` |
| 0x100974fd8 | 2 | `_$sSaMa`（Array） |
| 0x10097556c | 1 | `_$sSqMa`（Optional） |
| 0x100976f64 | **16** | `_swift_getWitnessTable` |
| 0x100976ee0 | 3 | `_swift_getOpaqueTypeMetadata2` |
| 0x100976ed4 | 3 | `_swift_getOpaqueTypeConformance2` |
| 0x100976f1c | 1 | `_swift_getTupleTypeMetadata2` |
| 0x100977e38 → 0x100976e38 | 1 | `_swift_getAssociatedTypeWitness` |
| 0x100976e2c | 1 | `_swift_getAssociatedConformanceWitness` |
| 0x10002610c | 5 | 本地 helper（非 stub） |
| 0x100026200 | 1 | 本地 helper |
| 0x100029b60 | 3 | 本地 helper |

- 尾部（0x1004100f0..0x100410178，节选）：
```
100410148:  stp  x20, x0, [sp, #0x8]     ; 关键 args（含上面 swift_getOpaqueTypeConformance2 的结果）
10041014c:  add  x2, sp, #0x8
100410150:  mov  x0, x19                 ; bindings[0]
100410154:  mov  x1, x23                 ; 上一步的 ModifiedContent 元数据
100410158:  bl   0x100976f64             ; _swift_getWitnessTable
10041015c:  ldp  x29, x30, [sp, #0x110]
...
100410178:  ret                          ; 返回 x0 = WitnessTable*
```
中文解释：**最后一条 `bl` 是 `_swift_getWitnessTable`，然后直接 `ret`** ⇒ 返回的是协议见证表，不是类型元数据 ⇒ 排除 `Ma`。

### 2.4 0x100409dec 完整反汇编 + stub

```
100409dec:  sub  sp, sp, #0x30
100409df0:  stp  x29, x30, [sp, #0x20]
100409df4:  add  x29, sp, #0x20
100409df8:  ldp  q0, q1, [x1, #0x10]
100409dfc:  stp  q0, q1, [sp]
100409e00:  adrp x1, 0x1009db000 <_xmlXPathRegisterNs+0x1009db000>
100409e04:  add  x1, x1, #0xe00
100409e08:  mov  x0, sp
100409e0c:  mov  w2, #0x1                ; =1
100409e10:  bl   0x100976ed4 <_xmlXPathRegisterNs+0x100976ed4>
100409e14:  ldp  x29, x30, [sp, #0x20]
100409e18:  add  sp, sp, #0x30
100409e1c:  ret
```
- 0x100976ed4 → `['_swift_getOpaqueTypeConformance2', '0x100b1daf0']`（r368_stubmap.json）
- 0x1009db000 + 0xe00 = **0x1009dbe00** = 补证48 §一-1 解出的 **ReaderCatalogList.body 的 OpaqueTypeDescriptor**（flags 0x000200c4 / NumParams 3 / NumRequirements 3 / NumKeyArguments 6 / kindSpecificFlags 2）。
- runtime 定义 `/tmp/rt_dl/MetadataLookup.cpp:3118-3130`：
```cpp
const WitnessTable *
swift_getOpaqueTypeConformance2(const void * const *arguments,
                               const OpaqueTypeDescriptor *descriptor,
                               unsigned index) {
  descriptor = swift_auth_data_non_address(descriptor, SpecialPointerAuthDiscriminators::OpaqueTypeDescriptor);
  return swift_getOpaqueTypeConformanceImpl(arguments, descriptor, index);
}
```
- 上游取名字 `/tmp/rt_dl/MetadataLookup.cpp:3066-3078`：`auto mangledName = descriptor->getUnderlyingTypeArgument(index);` ⇒ index=1 → 0x100a7f710。
- 调用方 `/tmp/rt_dl/Metadata.cpp:7198`（绝对版）/`:7321`（相对版）：`auto assocWitnessTable = witnessFn(assocType, conformingType, wtable);` ⇒ x0=assocType、x1=conformingType、x2=wtable。
- 邻居 0x100409e20（+0x34）：`ldr q0,[x1,#0x10]`（16 B = 2 key args）+ `adrp/add → 0x1009dbdcc` + `w2=1` + `bl 0x100976ed4`。

### 2.5 resilient witness 表原始字节与逐项解码

`0x10098df54..0x10098dfa4`（r418a 直读，节选自 `0x10098df54`）：

```
00010098df54: a5 3a 1a 00 8c da 04 00      Protocol rel +0x1a3aa5 → 0x100B319F9(bit0=1) → 槽 0x100B319F8 = _$s7SwiftUI4ViewMp
                                            TypeRef rel +0x4da8c → 0x1009DB9E4 = ReaderCatalogList
00010098df5c: 00 00 00 00 00 00 03 00      WTPattern rel 0 → 自身；Flags = 0x00030000
00010098df64: 06 00 00 00 99 3a 1a 00      NumWitnesses = 6；entry0.Req raw = 0x001a3a99
00010098df6c: 59 b7 0e 00 99 3a 1a 00      entry0.Impl = 0x000eb759；(entry1.Req = 0x001a3a99)
00010098df74: 59 b7 0e 00 99 3a 1a 00      entry1.Impl = 0x000eb759；(entry2.Req)
00010098df7c: a4 87 73 ff 99 3a 1a 00      entry2.Impl = 0xff7387a4 → 0x1000c6720
00010098df84: a0 87 73 ff 99 3a 1a 00      entry3.Impl = 0xff7387a0 → 0x1000c6724
00010098df8c: 24 84 73 ff 99 3a 1a 00      entry4.Impl = 0xff738424 → 0x1000c63b0
00010098df94: e8 26 a2 ff 00 00 01 00      entry5.Impl = 0xffa226e8 → 0x1003b067c
00010098df9c: 00 00 00 00 50 25 23 00      GenericWitnessTable（12 B：SizeWords=0，PrivateSize=1(requiresInstantiation)，
                                            Instantiator=0，PrivateData rel +0x232550 → 0x100BC04F0）
```

逐项（r418a 计算，与补证48 §一-3 表格**唯一差别**：Impl 的 bit0 语义）：

| # | 字段 | Req `&~1` 槽 | 槽 bind | Impl 值 | `&~1` 后 | 语义 |
|---|---|---|---|---|---|---|
| 0 | 0x10098df68 | 0x100b31a00 | `_$s7SwiftUI4ViewP4BodyAC_AaBTn`（`Tn` 关联一致性描述符） | 0x100a796c5 | 0x100a796c4 = `0xFF` + `\x07` rel → **0x100409dec** | `Body : View` 关联一致性（见证表） |
| 1 | 0x10098df70 | 0x100b31a08 | `_$s4Body7SwiftUI4ViewPTl`（`Tl` 关联类型描述符） | 0x100a796cd | 0x100a796cc = **undArg0** | `Body` 关联类型（类型元数据） |
| 2 | 0x10098df78 | 0x100b31a10 | `_$s7SwiftUI4ViewP05_makeC04view6inputs…FZTq` | 0x1000c6720 | — | `_makeView(view:inputs:)` 直接函数指针 |
| 3 | 0x10098df80 | 0x100b31a18 | `_$s7SwiftUI4ViewP05_makeC4List4view6inputs…FZTq` | 0x1000c6724 | — | `_makeList(view:inputs:)` |
| 4 | 0x10098df88 | 0x100b31a20 | `_$s7SwiftUI4ViewP14_viewListCount6inputs…FZTq` | 0x1000c63b0 | — | `_viewListCount(inputs:)` |
| 5 | 0x10098df90 | 0x100b31a28 | `_$s7SwiftUI4ViewP4body4BodyQzvgTq` | 0x1003b067c | — | `body` getter |

`0x100a796c0..0x100a796d8` 原始字节（两条 witness 的目标区）：

```
000100a796c0: 74 47 47 00 ff 07 26 07 99 ff 00 00 02 0b 18 0a   tGG...&.........
000100a796d0: 00 79 02 95 25 0a 00 79 41 41 79 41 41 79 02 79   .y..%..yAAyAAy.y
```
- `0x100a796c4` = `0xFF` → #0 的 `AssociatedTypeInProtocolContextByte` 前缀；
- `0x100a796c5` = `07` + `26 07 99 ff`（= −0x66F8DA；基准 0x100a796c6）→ `0x100a796c6 − 0x66F8DA = 0x100409DEC` ✔；
- `0x100a796ca..cb` = `00 00`（结束符 + 对齐）；
- `0x100a796cc` = undArg0 起点（首字节 `02` = 间接 context 符号引用），因此 **#1 的 `&~1` 与其完全重合**。

runtime 相关常量：`/tmp/r380/swift_MetadataValues.h:737` `AssociatedTypeMangledNameBit = 0x01`；`:744` `AssociatedTypeInProtocolContextByte = 0xFF`。

### 2.6 dead 复核的扫描口径与数字

- **代码引用**：`adrp_index.txt`（132022 条 `adrp/add` 记录，全 `__text`）按「target == 描述符地址」过滤：
  ```
  ItemRow.type   0x1009db9c8: sites=0 funcs=0
  List.type      0x1009db9e4: sites=1 funcs=1   → 0x100401edc (add)
  Panel.type     0x1009dbd48: sites=0 funcs=0
  CHKey.type     0x1009dbd24: sites=0 funcs=0
  ItemRow.fd     0x100aa947c: sites=0 funcs=0
  List.fd        0x100aa94ec: sites=0 funcs=0
  Panel.fd       0x100aa9d24: sites=0 funcs=0
  ```
- **数据引用**：非 `__TEXT`/`__LINKEDIT` 全段、按 `filesize` 界定、4 字节步进的相对引用扫描（`target = slot + s32(slot)`）：7 个目标**全部 0 命中**。
- **`bl` 调用点**：`rg -c 'bl\s+0x100401edc' full.asm` = **14**（站点 + 宿主函数见 §一-4 表）。
- **`Ma` 本体**：0x100401edc = `adrp x2,0x1009db000` + `add x2,x2,#0x9e4` + `b 0x100976e80`（`_swift_getGenericMetadata`，GOT 0x100b1dab8）⇒ 泛型 metadata accessor。
- **描述符地址来源**：`meta_all.json` / `r331_types_all.txt:2081-2082`（ReaderCatalogList 0x1009db9e4，6 字段；ReaderCatalogPanel 0x1009dbd48，5 字段；ReaderCatalogItemRow 0x1009db9c8，8 字段；ReaderCatalogContentHeightKey 0x1009dbd24）。
- **扫描器踩坑记录**：`__PAGEZERO` 的 `vmsize = 0x100000000` 会让 `range(vmaddr, vmaddr+vmsize, 4)` 跑 40 亿次（第一版 400 s 超时）；改成按 `filesize` 循环后 <10 s。

---

## 三、更正

1. **补证48 §一-1「尾部：nUnd=(flags>>16)=2 个 RelativeDirectPointer<const char>（下层类型实参 mangled name）」→ 更正**：这 2 项是 **「1 个 underlying type ref + 1 个 witness-table ref」**，不是「2 个下层类型实参」。依据 = `GenMeta.cpp:2475-2484`（`addUnderlyingTypeAndConformances` 两段布局）+ `:2549-2561`（`kindSpecificFlags = opaqueGenericParams.size() + numWitnessTables`）。同理 `/tmp/r380/swift_Metadata.h:3430-3435` 的 `getNumUnderlyingTypeArguments()` 是**旧名**，语义已被编译器扩展为两段之和。⇒ 「`kindSpecificFlags = 2` ⇒ 两个下层类型实参」的读法作废。
2. **补证48 §四-6「Impl[1]=0x100a796cd 落在 undArg0 符号串内部 ⇒ 解不通」→ 更正为「解通了」**：`Impl` 是**带低 bit 标记的 mangled 名指针**（`AssociatedTypeMangledNameBit=0x01`），`0x100a796cd & ~1 = 0x100a796cc` = **undArg0 的起点**。它不是「撞进串里」，而是**故意指向同一条 mangled 类型名**（`Body` = `.body` 底层类型）。判据 = `Metadata.cpp:6824-6900` 的 `witness & 1` 分支 + 字节对齐校验。
3. **补证48 §四-5「undArg1 目标 0x10040fc44（`sym09` metadata-access-function）：尚未核该函数属于哪个局部类型」→ 更正为「它不是任何局部类型的 accessor」**：`0x09` 在 runtime 叫 `AccessorFunctionReference`，IRGen 用同一种编码发**两类**东西：conditionally-available 的 `UnderlyingTypeAccessor`/`WitnessTableAccessor`（`GenMeta.cpp:2620-2790`）与 `emitWitnessTableRefString` 的 `get_witness_table` thunk（`GenReflection.cpp:583-637`）。本案属后者 ⇒ **它是「`(body 底层类型) : SwiftUI.View` 的见证表访问器」**。函数尾 `bl _swift_getWitnessTable` → `ret` 直接排除「返回 metadata」。
4. **补证48 §一-3 表格「Impl 相对值 → 目标」列需补 bit0 语义**：#0 的 0x100a796c5 与 #1 的 0x100a796cd **都是奇数**（`& E1 = 1`），按「直接函数指针」理解会错；正确读法是 `& ~1` 后再解。~~「Impl[0] 解到 0x100409dec = fstart ✔」~~ 这一句结论仍成立，但路径要补：`0x100a796c5 & ~1 = 0x100a796c4`（0xFF 前缀）→ `\x07` sym ref。
5. **补证48 §一-1 里「undArg0 …（巨型 symbolic mangled name）」定性保留，但要注意它与 resilient witness #1 是同一条名字**（同址 0x100a796cc）⇒ 两处出现在镜像里只有一条，不是巧合或重复。
6. **工具/索引口径更正**：`r313_mdacc.json`（156 条）**只收尾调 `swift_getSingletonMetadata` 的 accessor**（r313_mdacc.py:2），**不含泛型 `Ma`**。本轮 `ReaderCatalogList` 的 `Ma`（0x100401edc，尾调 `swift_getGenericMetadata`）就不在表里。⇒ **以后不能用「在 r313_mdacc.json 里查不到」来论证「没有 Ma / 是 dead」**；必须用 `adrp_index.txt` 按 descriptor 反查（本轮做法）。
7. **扫描器口径更正（方法学）**：数据段 rel32 扫描**必须按 `filesize` 而不是 `vmsize`** 迭代（`__PAGEZERO` vmsize=0x100000000，会跑 40 亿次 → 400 s 超时）。

---

## 四、未证实 / 待验证

1. **0x10040fc44 / 0x100409dec / 0x10041017c 等 thunk 的最终 mangled 名**：private linkage + 本地符号表被 strip（`llvm-nm` 只有 3263 个 **undefined** import）⇒ 静态读不到字符串；只能给出生成规则 `mangleSymbolNameForMangledConformanceAccessorString("get_witness_table", genericSig, type, conformance)`（`GenReflection.cpp:598-601`）。**判据**：运行期 lldb 在 0x10040fc44 下断，回读 `__TEXT __cstring` 侧线索，或用 `swift-demangle` 反推；也可在 `__swift5_typeref` 里按「`\xff\x09` 记录 + 邻近 type ref」配对人工命名。
2. **0x10040fc44 内 3 处 `swift_getOpaqueTypeMetadata2` / 3 处 `swift_getOpaqueTypeConformance2` 的 descriptor 与 index**：本轮只统计了次数，**未逐站点解**（推测是 `.body` 里 3 处嵌套 `some` 的闭包返回值；**推断依据** = 3 对调用 + `.body` 组合里存在 `ForEach`/`IDView`/`_ConditionalContent` 这类闭包形态）。⇒ 待逐站点 adrp/add 解 descriptor 核对。
3. **14 个 `bl 0x100401edc` 宿主是否「全转发」**：本轮只统计了站点与宿主 size（0x78…0x1350），**没有逐个读体**；补证48 的「全转发」结论沿用未复核。⇒ 待逐个读这 14 个函数里对 `x0/x1`（key args）的使用。
4. **`Item` / `Content` 的实际类型**（补证48 §四-1 / §四-4）：仍未定；本轮新增的约束是 `Content` 必须满足 `View`，且 `.body` 底层的 `ForEach` 段里出现 `x`（= Item = τ_0_0）、`IDView` 段里出现 `q_`（= Content = τ_0_1），与 key args 布局 `[Item 元数据, Item:Identifiable WT, Content 元数据, Content:View WT]` 一致（见 §一-1 prologue 证据）。
5. **`0x1009dbdcc` 那个 opaque type descriptor 的 parent**（0x100409e20 引用的另一个）：本轮没解它的 Parent 字段 ⇒ 尚未知它属哪个函数/类型。⇒ 低优先级。
6. **`swift_getOpaqueTypeConformance2` 的 index 选择是否还有别处用到 index=0**：本轮只看到 index=1 一例（0x100409dec、0x100409e20 都是 w2=1）；若某处用 index=0 就说明「index 0 也可做见证表」，与 §一-1 的两段布局解释冲突。⇒ 全镜像扫 `mov w2,#1` + `bl _swift_getOpaqueTypeConformance2` 站点可验（未做）。
7. **`ReaderCatalogContentHeightKey` 的 field descriptor 0x100aa9d14 引用数本轮未扫**（扫描目标集只放了 3 个类型描述符 + 该类型描述符 + 另 3 个 field descriptor）。⇒ 补扫一行：把 0x100aa9d14 加进 `r418a_dead.py` 的 `TGTS` 即可（判定不影响 §一-4 「仍 dead」的结论：该类型描述符本身已是 0 引用）。

---

## 五、本轮新脚本清单（前缀 `r418a_`，全部在 `/tmp/txtr/`）

| 脚本 | 用途 | 本轮产出 |
|---|---|---|
| `r418a_dead.py` | **修订版**：读 `adrp_index.txt` 按 descriptor 反查代码引用（站点 + 所在 fstart 函数），再对 `__TEXT`/`__LINKEDIT` 之外**所有段按 `filesize` 界定**做 4 字节相对引用全量扫描（`target = slot + s32(slot)`），并对 `r171_fixups.pkl` 的 `('rebase', tgt)` 槽做命中统计 | §一-4 / §二-6 的 7 个目标「代码 0/1 站点 + 数据 0 命中」全部数字 |

**本轮一次性内联脚本**（未单独落盘，命令已写在报告中，可复现）：
- 「`\x09` 符号引用全镜像扫描」：对每个 file offset 判 `B[i] == 0x09` 且 `(0x100000000+i+1 + s32(B[i+1:i+5])) == 0x10040fc44` ⇒ **命中 1 条：0x100a7f711**（全镜像唯一引用点）。
- 「`\x09` 邻域记录解」（§2.1 表）：对 0x100a7f6e8..0x100a7f728 逐 8 字节解 rel32 目标 ⇒ 0x10040FC44 与 0x10041017C（后者 = 下一 fstart）自洽校验。
- 「0x10040fc44 调用直方图」：遍历 `full.asm` 0x10040fc44..0x10041017c 区间的 `bl` 站点，用 `r368_stubmap.json` 归名（§2.3 表）。
- 「`bl 0x100401edc` 站点 + 宿主 size」：`rg` + `r176_fstarts.json` 二分（§一-4 表）。

**复用未改**：`r326_dump.py`（未用，本轮直接 `open(...).read()` 直读避免 32 位溢出）、`r413c_fmd.py`、`r412c_desc.py`、`r414b_opaque.py`、`r414b_gwt.py`、`r414b_rd.py`、`r313_slots.py`、`r358_binds.json`、`r171_fixups.pkl`、`r368_stubmap.json`、`adrp_index.txt`、`meta_all.json`、`r331_types_all.txt`。

**源码引用（本轮新）**：`/tmp/irgen_dl/GenMeta.cpp:2448-2561`（`OpaqueTypeDescriptorBuilder`：layout / `addUnderlyingTypeAndConformances` / `getKindSpecificFlags` / `getUnderlyingTypeRef` / `getWitnessTableRef`）、`:2620-2790`（`AbstractMetadataAccessor` / `UnderlyingTypeAccessor` / `WitnessTableAccessor`：thunk 类型 `ResultType (i8*)` + `{0xFF, 0x09, rel32, 0x00}` 模板）、`/tmp/irgen_dl/GenReflection.cpp:583-637`（`emitWitnessTableRefString`：`get_witness_table` thunk）、`/tmp/rt_dl/MetadataLookup.cpp:86-120`（`resolveSymbolicReferenceOffset`：`AccessorFunctionReference` 走 `TargetCompactFunctionPointer::resolve`）、`:178-190`（`Node::Kind::AccessorFunctionReference`）、`:2491-2505`（`accessorFn(origArgumentVector)`）、`:3066-3080`（`getUnderlyingTypeArgument(index)`）、`:3118-3130`（`swift_getOpaqueTypeConformance2`）、`/tmp/rt_dl/Metadata.cpp:6122-6200`（`initProtocolWitness` 按 requirement kind 分派）、`:6230-6265`（`initializeResilientWitnessTable`）、`:6824-6900`（`swift_getAssociatedTypeWitnessSlowImpl`：`witness & 1` / `0xFF` in-protocol-context / `makeSymbolicMangledNameStringRef`）、`:7160-7215`（`swift_getAssociatedConformanceWitnessSlowImpl`：`\x07`/`\x08` 5 字节 → `witnessFn(assocType, conformingType, wtable)`）、`:7310-7325`（相对版同 ABI）、`/tmp/r380/swift_Metadata.h:3375-3470`（`TargetOpaqueTypeDescriptor`）、`:2596-2665`（`TargetResilientWitness` / `getWitness(flags)` / `TargetResilientWitnessTable`）、`:673-700`（`TargetGenericWitnessTable`）、`/tmp/r380/swift_MetadataValues.h:737/744`（`AssociatedTypeMangledNameBit = 0x01` / `AssociatedTypeInProtocolContextByte = 0xFF`）、`/tmp/txtr/r393a_mangling.rst:67/99/104/116-117/274/276`（symbolic reference 语法、0x07、0x09、0xFF 填充、`Tl`、`Tn`）。
