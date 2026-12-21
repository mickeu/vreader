# EPUB 完整实现 · 补证56（第 427e 轮）

> 目标：静页阅读（txt-reader 1.2.10，iOS arm64）纯静态反汇编取证。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`（`vaddr = fileoff + 0x100000000`）。本轮窄化到 **`__swift5_typeref` 里 `0x100a796cc..0x100a797da` 这条 270 B record 的 substitution 全表 0..N**，并把 `A0_`(#27) / `A2_`(#29) 的实体从编号推进到具体 Swift 实体；另附 kind=`02` 的 resolver node identity / 去重行为（`/tmp/rt_dl/MetadataLookup.cpp`）。
> 证据纪律：symbolic reference 固定按 `kind(1)+rel32(4)` 解析，不以 rel32 内的 `00` 截断；每一条结论都带「地址 / 原始字节或指令 / 源码行」；未证实者显式标注。

---

## 一、结论速览

| # | 点名条目 | 结论 | 闭合度 |
|---|---|---|---|
| 1 | 该 270 B record 的 substitution 全表 0..N | **闭合。全表共 59 槽（#0..#58）**：26 槽来自 kind=01/02 的 symbolic-ref（29 条 ref 中 `…FQOMQ` 那 3 条是 opaque type descriptor，按 `Demangler.cpp:1066-1069` **不占槽**）、27 槽来自 `G`（`Demangler.cpp:2266`）、3 槽来自 `Qo_`（`:2870`）、1 槽 `Sg`（`:1324`）、1 槽 `Qz`（`:2911`）、1 槽 identifier `ID`（`:1438`）。18 处回引（`AA`/`AC`/`AE`/`AL`/`AU`/`A0_`/`A2_`）逐条落在表内且语义自证（§2.4、§2.5）。 | 闭合 |
| 2 | `A0_`(#27) / `A2_`(#29) 的实体 | **闭合。** `A0_` → **#27 = `SwiftUI.Color`**（槽位字节 `0x100a79779`，`02` → GOT `0x100b1bf70` → `_$s7SwiftUI5ColorVMn`）；`A2_` → **#29 = `ReaderCatalogContentHeightKey`**（槽位字节 `0x100a79784`，kind=`01` 直指 context descriptor `0x1009dbd24`，flags `0x00000051` → kind=17 = Struct，名字 rel32 指向 `"ReaderCatalogContentHeightKey"`）。独立佐证：`A0_` 的使用位是「`_InsettableBackgroundShapeModifier<Content, Shape>` 的第 1 个泛型实参」，该位必须是 `ShapeStyle`（`Color` 是，`LazyVStack<…>` 不是）；`A2_` 的使用位是「`_PreferenceActionModifier<K>`」，该位必须是 `PreferenceKey`（`ReaderCatalogContentHeightKey` 在同一 record 的 `_PreferenceWritingModifier<…>`（#30）处被独立证实是 PreferenceKey）。 | 闭合 |
| 3 | 同一 kind=`02` target 的 resolver node identity / 去重 | **闭合（源码级）。** `MetadataLookup.cpp:153-172` 按 `ContextDescriptorKind` 分流：Protocol→`ProtocolSymbolicReference`（`:157`）、OpaqueType→`OpaqueTypeDescriptorSymbolicReference`（`:162`）、`isa<TypeContextDescriptor>`→`TypeSymbolicReference` + 套一层 `Type`（`:168`/`:216-219`）；`:215` 每次调用 `Dem.createNode(...)` **新建 node**，无缓存、无 dedup ⇒ 同一 target 两次引用得到**两个不同 Node 对象、相同 Index(ptr)**。demangler 端 `Demangler.cpp:1069` 的 `addSubstitution(resolved)` 往 `Substitutions`（vector，`:775`/`:793` 的 RAII free/init）**push_back**，不查重、索引按入表顺序自增。本 record 里唯一重复的 target（`0x100b1bea8` = `View.onChange…`，在 `0x100a79724` 与 `0x100a7972d` 各出现一次）**恰好是 opaque 描述符**，走 `:1066-1069` 的例外分支 **一次也不入表** ⇒ 两次出现都不占槽、也无法用回引。 | 闭合 |
| — | `0x100409dec` 动态 `x1` 与线程入口 | lldb 域，一行挂起（§2.8）。 | 挂起 |

**本轮最重的更正（推翻补证55 的建模前提）**：补证55 §2.2.1 写「本 record 的 `01`/`02` **被解析成 type/context 后会入 substitution 表**」，并据此认为「29 个符号引用 = 29 槽」。本轮证明 `…FQOMQ` 那 3 条引用是 **opaque type descriptor**，按 `Demangler.cpp:1062-1069` 是 `addSubstitution` 的显式例外，**一条都不占槽**。两种模型的产物对比见 §2.3：61/62 槽模型给出的类型里 `IDView<τ_0_1, Array<τ_0_0>>`、`_PreferenceActionModifier<GeometryReader>`、`_InsettableBackgroundShapeModifier<LazyVStack<…>, RoundedRectangle>` 三处都与 SwiftUI 泛型约束冲突；59 槽模型给出 `IDView<τ_0_1, τ_0_0.ID>`、`_PreferenceActionModifier<ReaderCatalogContentHeightKey>`、`_InsettableBackgroundShapeModifier<Color, RoundedRectangle>`，三处全中。

---

## 二、证据链

### 2.1 判定规则：权威源码行（本轮取回的 Swift 编译器与 runtime 源码）

| 环节 | 文件 / 行 | 原文（逐字） | 对本 record 的作用 |
|---|---|---|---|
| 符号引用读取 | `Demangler.cpp:1003-1010` | `NodePointer Demangler::demangleSymbolicReference(unsigned char rawKind) { if (Pos + 4 > Text.size()) return nullptr; const void *at = Text.data() + Pos; int32_t value; memcpy(&value, at, 4); Pos += 4;` | rel32 基址 = **字段自身**（kind 之后第 1 字节）；本 record 29 条 ref 的 rel32 已逐条复算（§2.4 的「入槽字节」列即 kind 字节） |
| kind 映射 | `Demangler.cpp:1020-1040` | `case 0x01: kind = Context; direct = Direct;` / `case 0x02: kind = Context; direct = Indirect;` | 本 record 的 28 条 `02` 与 1 条 `01` 都是 Context |
| resolver 调用 | `Demangler.cpp:1052-1058` | `NodePointer resolved = nullptr; if (SymbolicReferenceResolver) resolved = SymbolicReferenceResolver(kind, direct, value, at); if (!resolved) return nullptr;` | 无 resolver（纯文本 demangle）会直接失败，必须带 runtime resolver |
| **入表例外** | `Demangler.cpp:1062-1069` | `// Types register as substitutions even when symbolically referenced.` / `// OOPS: Except for opaque type references!` / `if ((kind == Context || kind == ObjectiveCProtocol) && resolved->getKind() != OpaqueTypeDescriptorSymbolicReference && resolved->getKind() != OpaqueReturnTypeOf) addSubstitution(resolved);` | **本轮核心判据**：`TypeSymbolicReference`/`ProtocolSymbolicReference` 入表（1 槽）；`OpaqueTypeDescriptorSymbolicReference` **不入表** |
| `0xFF` padding | `Demangler.cpp:1115-1119` | `case 0xFF: // A 0xFF byte is used as alignment padding for symbolic references … goto recur;` | 本 record 内无独立 `0xFF` |
| 回引入口 | `Demangler.cpp:1123` | `case 'A': return demangleMultiSubstitutions();` | `'A'` 是算子字，槽号在它之后 |
| 槽号规则 | `Demangler.cpp:1253-1292` | `int RepeatCount = -1;` … `if (isUpperLetter(c)) return pushMultiSubstitutions(RepeatCount, c - 'A');` … `if (c == '_') { unsigned Idx = RepeatCount + 27; if (Idx >= Substitutions.size()) return nullptr; return Substitutions[Idx]; }` | `AA`=`#0`、`AC`=`#2`、`AE`=`#4`、`AL`=`#11`、`AU`=`#20`（单字母）；`A0_`=`0+27`=`#27`、`A2_`=`2+27`=`#29`（大下标） |
| `Sg` 入表 | `Demangler.cpp:1319-1325` | `case 'g': { NodePointer OptionalTy = createType(createWithChildren(BoundGenericEnum, createSwiftType(Enum, "Optional"), createWithChild(TypeList, popNode(Type)))); addSubstitution(OptionalTy); return OptionalTy; }` | `Sg` 是唯一会占槽的 standard substitution（`Sa` 不占） |
| identifier 入表 | `Demangler.cpp:1437-1438` | `NodePointer Ident = createNode(Node::Kind::Identifier, Identifier); addSubstitution(Ident);` | `0x100a79753: 32 49 44` = `2ID` 占 1 槽（#18） |
| 名义类型入表 | `Demangler.cpp:1660-1665` | `NodePointer NTy = createType(createWithChildren(kind, Ctx, Name)); addSubstitution(NTy);` | 本 record 无 `V/C/O/P` 字母名义类型（全部名义走 symbolic-ref），此行不触发 |
| bound generic 入表 | `Demangler.cpp:2261-2266` | `if (!BoundNode) return nullptr; addChild(BoundNode, RetroactiveConformances); NodePointer NTy = createType(BoundNode); addSubstitution(NTy);` | 每个 `G` 恰占 1 槽、且在 `G` **字节处**入表（27 个） |
| opaque type 入表 | `Demangler.cpp:2869-2871` | `auto opaqueTy = createType(opaque); addSubstitution(opaqueTy); return opaqueTy;` | 每个 `Qo_` 占 1 槽（3 个） |
| 关联类型入表 | `Demangler.cpp:2908-2912` | `case 'z': { NodePointer T = demangleAssociatedTypeSimple(getDependentGenericParamType(0, 0)); addSubstitution(T); return T; }` | `Qz` 占 1 槽（#20 = `τ_0_0.ID`） |
| 槽表容器 | `Demangler.cpp:775 / 784 / 793 / 805` | `Substitutions.free();` / `NodeStack(Dem.NodeStack), Substitutions(Dem.Substitutions)` / `Dem.Substitutions.init(Dem, 16);` / `Dem.Substitutions = Substitutions;` | `Substitutions` 是 vector 语义（RAII 里 free/init/copy），**索引寻址、不查重** |
| 验收条件 | `Demangler.cpp:881-897` | `NodePointer Result = popNode(); if (popNode()) return nullptr;` | 整条 record 解析完栈上必须恰剩 1 个节点（本轮模拟正是以此自检） |

### 2.2 runtime resolver 的分类（决定每条 ref 是否占槽）

`/tmp/rt_dl/MetadataLookup.cpp`（Swift runtime 侧 `MetadataLookup`）：

| 行 | 原文 | 结论 |
|---|---|---|
| `86-99` | `static uintptr_t resolveSymbolicReferenceOffset(kind, isIndirect, offset, base) { … default: ptr = detail::applyRelativeOffset(base, offset); … }` | `02` 的第一步：`ptr = (base = rel32 字段自身) + offset` → 指向 GOT 槽 |
| `103-109` | `if (isIndirect == Directness::Indirect) { case Context: ContextDescriptor *contextPtr = *(const TargetSignedContextPointer<InProcess> *)ptr; return (uintptr_t)contextPtr; }` | **`02` = Indirect：把 GOT 槽内容再解引用一次**，得到 context descriptor 地址。本 record 的 `02` 因此是「GOT 槽 → 描述符指针」两级 |
| `118-120` | `else { return ptr; }` | `01` = Direct：rel32 目标就是描述符地址（本 record 的 `01 9f 25 f6 ff` → `0x1009dbd24`） |
| `150-172` | `switch (descriptor->getKind()) { case Protocol: nodeKind = ProtocolSymbolicReference; isType = false; case OpaqueType: nodeKind = OpaqueTypeDescriptorSymbolicReference; isType = false; default: if (isa<TypeContextDescriptor>(descriptor)) { nodeKind = TypeSymbolicReference; isType = true; } …` | 三分类；不是 Type/Protocol/Opaque 的 context（Module/Extension/Anonymous…）直接 `return nullptr`（`:170-172`），整个 demangle 失败 |
| `215-219` | `auto node = Dem.createNode(nodeKind, ptr); if (isType) { auto typeNode = Dem.createNode(Node::Kind::Type); typeNode->addChild(node, Dem); node = typeNode; }` | **只有 Type 类**被套 `Type` 壳（这样后面 `popNode(Node::Kind::Type)` 才取得到）；Protocol/Opaque 保持裸节点。**每次 createNode 都是新对象** |

⇒ 本 record 29 条 ref 的归类（全部可由 bind 名后缀判定）：

| bind 名后缀 | 条数 | 节点 kind | 占槽？ | 本 record 内出现于 |
|---|---|---|---|---|
| `VMn`（struct nominal type descriptor） | 24 | `Type(TypeSymbolicReference)` | 是 | 绝大多数 ref |
| `Mp`（protocol descriptor） | 1 | `ProtocolSymbolicReference` | 是 | `0x100a79756` → `_$ss12IdentifiableMp` |
| `01` 直指（本 app 本地 struct descriptor） | 1 | `Type(TypeSymbolicReference)` | 是 | `0x100a79784` → `0x1009dbd24` = `ReaderCatalogContentHeightKey` |
| `…FQOMQ`（opaque type descriptor） | 3 | `OpaqueTypeDescriptorSymbolicReference` | **否**（`:1066-1069`） | `0x100a796d2`、`0x100a79724`、`0x100a7972d` |

3 条 opaque 的 target：`0x100b1bc68` = `_$s7SwiftUI4ViewPAAE20accessibilityElement8childrenQrAA26AccessibilityChildBehaviorV_tFQOMQ`（1 处）、`0x100b1bea8` = `_$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lFQOMQ`（2 处，**同一 GOT 槽**）。它们的语法归宿也被模拟证实：3 条恰好分别成为 3 个 `Qo_`（`0x100a797a7` / `0x100a797b5` / `0x100a797d1`）的 `Name` 子节点——`demangleArchetype` case `'o'` 的 `auto Name = popNode();`（`Demangler.cpp:2854-2856`）取的是**任意**节点，所以裸 `OpaqueTypeDescriptorSymbolicReference` 合法，不需要 `Type` 壳。这是「它们不是 Type」这一判定的结构性自证。

### 2.3 两个候选模型的判别（判别实验，`r427e_knock.py` 输出见 `/tmp/txtr/r427e_knock.out`）

| 项 | **M61**（补证55 模型：29 条 ref 全占槽） | **M59**（本轮：3 条 opaque 不占槽） |
|---|---|---|
| 槽数 | 62 | **59** |
| `parseAndPushNodes` 后栈 | 1（也过验收） | 1（也过验收） |
| `#29`（`A2_` 命中） | `SwiftUI.GeometryReader`（裸 nominal） | **`ReaderCatalogContentHeightKey`（本地 struct descriptor）** |
| `#27`（`A0_` 命中） | `SwiftUI.LazyVStack<ForEach<…>>` | **`SwiftUI.Color`** |
| `#20`（`AU` 命中） | `Swift.Array<τ_0_0>` | **`τ_0_0.ID`** |
| `#22`（`IDView<…>`） | `IDView<τ_0_1, Swift.Array<τ_0_0>>` | **`IDView<τ_0_1, τ_0_0.ID>`** |
| `#30`（`_PreferenceWritingModifier<…>`） | `_PreferenceWritingModifier<ReaderCatalogContentHeightKey>` | 同（不受影响） |
| 与 SwiftUI 泛型约束的一致性 | 三处冲突（见下） | 全中 |

**M61 的三处语义冲突（决定性判据，逐条）**

1. `A2_` 位：`0x100a79795` ref `_$s7SwiftUI25_PreferenceActionModifierVMn` → `0x100a7979a: 79`(y) → `0x100a7979b: 41 32 5f`(`A2_`) → `0x100a7979e: 47`(G)。M61 下 `A2_`=#29=`GeometryReader`，得 `_PreferenceActionModifier<GeometryReader>`；SwiftUI 的该 modifier 形参是 `K: PreferenceKey`（本 record 的 `#30` 直接给出同族证据：`_PreferenceWritingModifier<ReaderCatalogContentHeightKey>` 用的是同一个 `ReaderCatalogContentHeightKey`），`GeometryReader` 不是 PreferenceKey → 冲突。M59 给 `_PreferenceActionModifier<ReaderCatalogContentHeightKey>` → 通顺。
2. `A0_` 位：`0x100a797c0` ref `_$s7SwiftUI34_InsettableBackgroundShapeModifierVMn` → `0x100a797c5: 79`(y) → `0x100a797c6: 41 30 5f`(`A0_`) → `0x100a797c9` ref `_$s7SwiftUI16RoundedRectangleVMn` → `0x100a797ce: 47`(G) → `0x100a797cf: 47`(G)。该 modifier 是 `_InsettableBackgroundShapeModifier<Content, Shape: Shape>`（两个泛型参数），第 1 个必须是 `ShapeStyle`。M61 给 `LazyVStack<ForEach<…>>`（View，不是 ShapeStyle）→ 冲突；M59 给 `Color`（标准 ShapeStyle，即 `.background(Color…, in: RoundedRectangle())`）→ 通顺。
3. `AU` 位：`A U` 三处（`0x100a79765`、`0x100a797a4`、`0x100a797b1`）都在 `ForEach`/`id:` 与 `Optional` 语境；M61 给 `Array<τ_0_0>`，会得到 `IDView<τ_0_1, Array<τ_0_0>>`（IDView 的第 2 参数是 ID 类型，须为 `Hashable`）；M59 给 `τ_0_0.ID`（`Identifiable.ID`，`Demangler.cpp:2911` 的 `Qz` 槽）→ `ForEach<Array<τ_0_0>, τ_0_0.ID, IDView<τ_0_1, τ_0_0.ID>>` 与 `Swift.Optional<τ_0_0.ID>`（#45）全部自洽。

**敲除实验（`r427e_knock.py` 段 A / A2）**：把 29 条 ref 逐个改成「不占槽」，在 M61 下前 16 条（`0x100a796cc`..`0x100a79748`）任一条被去掉都会在 `0x100a79767` 的 `G` 崩掉（`demangleBoundGenerics: need y or _`）；在 M59 下只有 `#0` 那条被去掉会崩（`subst 0 out of range (size=0) @0x100a796d8`）。敲除只能证明「槽数不能少于结构所需」，**不能**单独定编号——定编号靠的是 §2.3 的三处语义判据 + §2.5 的 18 处回引字面量，这两者合起来唯一定解 M59。

### 2.4 全表（59 槽，#0..#58）

生成脚本 `/tmp/txtr/r427e_table2.py`（输出 `/tmp/txtr/r427e_table2.out`）。列义：**键类型**（该槽 hold 的 Node 种类）/ **内容**（短名，`OPAQUE(...)` = opaque type descriptor，`τ_0_0`/`τ_0_1` = `DependentGenericParamType`）/ **回引**（使用它的回引字面量）/ **入槽字节**（触发 `addSubstitution` 的那个 token 的地址）/ **依据**（`Demangler.cpp` 行号）。

| # | 键类型 | 内容（短名） | 回引 | 入槽字节 | 依据 |
|---:|---|---|---|---|---|
| 0 | ref:nominal | SwiftUI.ModifiedContent | AA,AA,AA,AA,AA,AA,AA,AA,AA | `0x100a796cc` | Demangler.cpp:1062-1069 |
| 1 | ref:nominal | SwiftUI.VStack | - | `0x100a796de` | Demangler.cpp:1062-1069 |
| 2 | ref:nominal | SwiftUI.TupleView | AC | `0x100a796e4` | Demangler.cpp:1062-1069 |
| 3 | ref:nominal | SwiftUI.HStack | - | `0x100a796ea` | Demangler.cpp:1062-1069 |
| 4 | ref:nominal | SwiftUI.Text | AE,AE | `0x100a796f3` | Demangler.cpp:1062-1069 |
| 5 | ref:nominal | SwiftUI.Spacer | - | `0x100a796f9` | Demangler.cpp:1062-1069 |
| 6 | bound-generic | SwiftUI.TupleView<(SwiftUI.Text, SwiftUI.Spacer, SwiftUI.Text)> | - | `0x100a79701` | Demangler.cpp:2261-2266 |
| 7 | bound-generic | SwiftUI.HStack<SwiftUI.TupleView<(SwiftUI.Text, SwiftUI.Spacer, SwiftUI.Text)>> | - | `0x100a79702` | Demangler.cpp:2261-2266 |
| 8 | ref:nominal | SwiftUI._ConditionalContent | - | `0x100a79704` | Demangler.cpp:1062-1069 |
| 9 | ref:nominal | SwiftUI._FlexFrameLayout | - | `0x100a79712` | Demangler.cpp:1062-1069 |
| 10 | bound-generic | SwiftUI.ModifiedContent<SwiftUI.Text, SwiftUI._FlexFrameLayout> | - | `0x100a79717` | Demangler.cpp:2261-2266 |
| 11 | ref:nominal | SwiftUI._PaddingLayout | AL | `0x100a79718` | Demangler.cpp:1062-1069 |
| 12 | bound-generic | SwiftUI.ModifiedContent<SwiftUI.ModifiedContent<SwiftUI.Text, SwiftUI._FlexFrameLayout>, SwiftUI._PaddingLayout> | - | `0x100a7971d` | Demangler.cpp:2261-2266 |
| 13 | ref:nominal | SwiftUI.ScrollViewReader | - | `0x100a7971e` | Demangler.cpp:1062-1069 |
| 14 | ref:nominal | SwiftUI.ScrollView | - | `0x100a79739` | Demangler.cpp:1062-1069 |
| 15 | ref:nominal | SwiftUI.LazyVStack | - | `0x100a79742` | Demangler.cpp:1062-1069 |
| 16 | ref:nominal | SwiftUI.ForEach | - | `0x100a79748` | Demangler.cpp:1062-1069 |
| 17 | bound-generic | Swift.Array<τ_0_0> | - | `0x100a79752` | Demangler.cpp:2261-2266 |
| 18 | identifier | ID | - | `0x100a79753` | Demangler.cpp:1437-1438 |
| 19 | ref:protocol | Swift.Identifiable（protocol） | - | `0x100a79756` | Demangler.cpp:1062-1069 |
| 20 | assoc-type | τ_0_0.ID | AU,AU,AU | `0x100a7975b` | Demangler.cpp:2909-2911 |
| 21 | ref:nominal | SwiftUI.IDView | - | `0x100a7975d` | Demangler.cpp:1062-1069 |
| 22 | bound-generic | SwiftUI.IDView<τ_0_1, τ_0_0.ID> | - | `0x100a79767` | Demangler.cpp:2261-2266 |
| 23 | bound-generic | SwiftUI.ForEach<Swift.Array<τ_0_0>, τ_0_0.ID, SwiftUI.IDView<τ_0_1, τ_0_0.ID>> | - | `0x100a79768` | Demangler.cpp:2261-2266 |
| 24 | bound-generic | SwiftUI.LazyVStack<SwiftUI.ForEach<Swift.Array<τ_0_0>, τ_0_0.ID, SwiftUI.IDView<τ_0_1, τ_0_0.ID>>> | - | `0x100a79769` | Demangler.cpp:2261-2266 |
| 25 | ref:nominal | SwiftUI._BackgroundModifier | - | `0x100a7976a` | Demangler.cpp:1062-1069 |
| 26 | ref:nominal | SwiftUI.GeometryReader | - | `0x100a79770` | Demangler.cpp:1062-1069 |
| 27 | ref:nominal | **SwiftUI.Color**（= `A0_` 的实体） | A0_ | `0x100a79779` | Demangler.cpp:1062-1069 |
| 28 | ref:nominal | SwiftUI._PreferenceWritingModifier | - | `0x100a7977e` | Demangler.cpp:1062-1069 |
| 29 | ref:nominal | **ReaderCatalogContentHeightKey**（app 本地 struct，= `A2_` 的实体） | A2_ | `0x100a79784` | Demangler.cpp:1062-1069 |
| 30 | bound-generic | SwiftUI._PreferenceWritingModifier<ReaderCatalogContentHeightKey> | - | `0x100a79789` | Demangler.cpp:2261-2266 |
| 31 | bound-generic | SwiftUI.ModifiedContent<SwiftUI.Color, SwiftUI._PreferenceWritingModifier<ReaderCatalogContentHeightKey>> | - | `0x100a7978a` | Demangler.cpp:2261-2266 |
| 32 | bound-generic | SwiftUI.GeometryReader<SwiftUI.ModifiedContent<SwiftUI.Color, SwiftUI._PreferenceWritingModifier<ReaderCatalogContentHeightKey>>> | - | `0x100a7978b` | Demangler.cpp:2261-2266 |
| 33 | bound-generic | SwiftUI._BackgroundModifier<SwiftUI.GeometryReader<SwiftUI.ModifiedContent<SwiftUI.Color, SwiftUI._PreferenceWritingModifier<ReaderCatalogContentHeightKey>>>> | - | `0x100a7978c` | Demangler.cpp:2261-2266 |
| 34 | bound-generic | SwiftUI.ModifiedContent<SwiftUI.LazyVStack<SwiftUI.ForEach<Swift.Array<τ_0_0>, τ_0_0.ID, SwiftUI.IDView<τ_0_1, τ_0_0.ID>>>, SwiftUI._BackgroundModifier<SwiftUI.GeometryReader<SwiftUI.ModifiedContent<SwiftUI.Color, SwiftUI._PreferenceWritingModifier<ReaderCatalogContentHeightKey>>>>> | - | `0x100a7978d` | Demangler.cpp:2261-2266 |
| 35 | bound-generic | SwiftUI.ScrollView<SwiftUI.ModifiedContent<SwiftUI.LazyVStack<SwiftUI.ForEach<Swift.Array<τ_0_0>, τ_0_0.ID, SwiftUI.IDView<τ_0_1, τ_0_0.ID>>>, SwiftUI._BackgroundModifier<SwiftUI.GeometryReader<SwiftUI.ModifiedContent<SwiftUI.Color, SwiftUI._PreferenceWritingModifier<ReaderCatalogContentHeightKey>>>>>> | - | `0x100a7978e` | Demangler.cpp:2261-2266 |
| 36 | ref:nominal | SwiftUI._FrameLayout | - | `0x100a7978f` | Demangler.cpp:1062-1069 |
| 37 | bound-generic | SwiftUI.ModifiedContent<SwiftUI.ScrollView<…（#35）…>, SwiftUI._FrameLayout> | - | `0x100a79794` | Demangler.cpp:2261-2266 |
| 38 | ref:nominal | SwiftUI._PreferenceActionModifier | - | `0x100a79795` | Demangler.cpp:1062-1069 |
| 39 | bound-generic | SwiftUI._PreferenceActionModifier<ReaderCatalogContentHeightKey> | - | `0x100a7979e` | Demangler.cpp:2261-2266 |
| 40 | bound-generic | SwiftUI.ModifiedContent<SwiftUI.ModifiedContent<SwiftUI.ScrollView<…#35 的实参…>, SwiftUI._FrameLayout>, SwiftUI._PreferenceActionModifier<ReaderCatalogContentHeightKey>> | - | `0x100a7979f` | Demangler.cpp:2261-2266 |
| 41 | bound-generic | Swift.Array<τ_0_0.ID> | - | `0x100a797a6` | Demangler.cpp:2261-2266 |
| 42 | opaque-type | some OPAQUE(View.onChange(of:initial:_:)) | - | `0x100a797a7` | Demangler.cpp:2869-2870 |
| 43 | ref:nominal | SwiftUI._AppearanceActionModifier | - | `0x100a797aa` | Demangler.cpp:1062-1069 |
| 44 | bound-generic | SwiftUI.ModifiedContent<some OPAQUE(View.onChange(of:initial:_:)), SwiftUI._AppearanceActionModifier> | - | `0x100a797af` | Demangler.cpp:2261-2266 |
| 45 | bound-generic | Swift.Optional<τ_0_0.ID> | - | `0x100a797b3` | Demangler.cpp:1319-1324 |
| 46 | opaque-type | some OPAQUE(View.onChange(of:initial:_:)) | - | `0x100a797b5` | Demangler.cpp:2869-2870 |
| 47 | bound-generic | SwiftUI.ScrollViewReader<some OPAQUE(View.onChange(of:initial:_:))> | - | `0x100a797b8` | Demangler.cpp:2261-2266 |
| 48 | bound-generic | SwiftUI._ConditionalContent<SwiftUI.ModifiedContent<SwiftUI.ModifiedContent<SwiftUI.Text, SwiftUI._FlexFrameLayout>, SwiftUI._PaddingLayout>, SwiftUI.ScrollViewReader<some OPAQUE(View.onChange(of:initial:_:))>> | - | `0x100a797b9` | Demangler.cpp:2261-2266 |
| 49 | bound-generic | SwiftUI.TupleView<(SwiftUI.HStack<SwiftUI.TupleView<(SwiftUI.Text, SwiftUI.Spacer, SwiftUI.Text)>>, SwiftUI._ConditionalContent<…（#48）…>)> | - | `0x100a797bb` | Demangler.cpp:2261-2266 |
| 50 | bound-generic | SwiftUI.VStack<SwiftUI.TupleView<(…#, 见 #49)>> | - | `0x100a797bc` | Demangler.cpp:2261-2266 |
| 51 | bound-generic | SwiftUI.ModifiedContent<SwiftUI.VStack<…（#49）…>, SwiftUI._PaddingLayout> | - | `0x100a797bf` | Demangler.cpp:2261-2266 |
| 52 | ref:nominal | SwiftUI._InsettableBackgroundShapeModifier | - | `0x100a797c0` | Demangler.cpp:1062-1069 |
| 53 | ref:nominal | SwiftUI.RoundedRectangle | - | `0x100a797c9` | Demangler.cpp:1062-1069 |
| 54 | bound-generic | SwiftUI._InsettableBackgroundShapeModifier<SwiftUI.Color, SwiftUI.RoundedRectangle> | - | `0x100a797ce` | Demangler.cpp:2261-2266 |
| 55 | bound-generic | SwiftUI.ModifiedContent<SwiftUI.ModifiedContent<SwiftUI.VStack<…（#49）…>, SwiftUI._PaddingLayout>, SwiftUI._InsettableBackgroundShapeModifier<SwiftUI.Color, SwiftUI.RoundedRectangle>> | - | `0x100a797cf` | Demangler.cpp:2261-2266 |
| 56 | opaque-type | some OPAQUE(View.accessibilityElement(children:)) | - | `0x100a797d1` | Demangler.cpp:2869-2870 |
| 57 | ref:nominal | SwiftUI.AccessibilityAttachmentModifier | - | `0x100a797d4` | Demangler.cpp:1062-1069 |
| 58 | bound-generic | SwiftUI.ModifiedContent<some OPAQUE(View.accessibilityElement(children:)), SwiftUI.AccessibilityAttachmentModifier> | - | `0x100a797d9` | Demangler.cpp:2261-2266 |

> 说明：#37/#40/#49/#50/#51/#55 的实参展开很长，表里用 `…（#nn）…` 指向已在上方完整给出的同一个槽内容（同一 Node 引用）；完整无非缩写版本见 `/tmp/txtr/r427e_table2.out`（`r427e_table2.py` 原文输出，逐字可复算）。
> 槽数配平：26（占槽的 ref；另 3 条 opaque ref 不占槽）+ 27（`G`）+ 3（`Qo_`）+ 1（`Sg`）+ 1（`Qz`）+ 1（identifier）= **59**；token 总数 **121**（`ref 02`×28、`ref 01`×1、`y`×30、`G`×27、回引×18、`_`×5、`Qo_`×3、`t`×2、`Sa`×2、`Qz`×1、`q_`×1、`x`×1、`Sg`×1、identifier×1；28+1+30+27+18+5+3+2+2+1+1+1+1+1 = 121）。

**整条 record 的解析结果（`demangleType` 验收：栈上恰 1 个节点）**

```text
SwiftUI.ModifiedContent<
  some OPAQUE(View.accessibilityElement(children:)),
  SwiftUI.AccessibilityAttachmentModifier>
```

（若把 3 条 opaque 引用当 Type 处理即 M61，最终串在字面上相同，但内部树与所有回引落点全变；见 §2.3。）

### 2.5 18 处回引的逐条落点与语义校验

回引字面量与槽号的算式（`Mangler.cpp:252-266` 的 `mangleSubstitution` + `BasicMangler.h:84-92` 的 `Index`）：

- `Idx < 26` → 写 `'A' + ('A'+Idx)` 两字节：`#0→AA`、`#2→AC`、`#4→AE`、`#11→AL`、`#20→AU`；
- `Idx >= 26` → 写 `'A'` 后接 `Index(Idx−26)`，`Index(n)` = 「`n−1` 的十进制 + `_`」（`BasicMangler.h:88-91`：`if (n.N != 0) out << (n.N - 1); return (out << '_');`，n=0 时只写 `_`）：`#27 → 'A'+Index(1) = "A0_"`、`#29 → 'A'+Index(3) = "A2_"`。

⇒ **字节里观测到的 7 种回引字形（`AA` `AC` `AE` `AL` `AU` `A0_` `A2_`）与 §2.4 表算出的槽号 0/2/4/11/20/27/29 是同一套算术，且 18 处全部可解**。这是「槽号表正确」最硬的一条独立检验：只要某处槽数多算或少算 1，后面所有 `AC/AE/AL/AU/A0_/A2_` 的落点都会整体平移，从而与 SwiftUI 泛型槽位（见下「语义位」列）冲突。

| 序 | 地址 | 字节 | 回引 | 槽 | 槽内实体 | 语法位置（前后 token；`[ ]` = symbolic ref） |
|---:|---|---|---|---|---|---|
| 1 | `0x100a796d8` | `41 41` | `AA` | #0 | SwiftUI.ModifiedContent | `y [FQOMQ] y **AA** y AA y [VStack]` = 外层 `ModifiedContent` 的第 1 个实参（View 侧） |
| 2 | `0x100a796db` | `41 41` | `AA` | #0 | SwiftUI.ModifiedContent | 同上，第 2 个实参（Modifier 侧） |
| 3 | `0x100a796f0` | `41 43` | `AC` | #2 | SwiftUI.TupleView | `y [HStack] y **AC** y [Text] _ [Spacer] AE t G` = `HStack<TupleView<…>>` 的实参 |
| 4 | `0x100a796fe` | `41 45` | `AE` | #4 | SwiftUI.Text | `[Text] _ [Spacer] **AE** t G G _` = tuple 的第 3 项（与第 1 项同型 `Text`） |
| 5 | `0x100a7970a` | `41 41` | `AA` | #0 | SwiftUI.ModifiedContent | `_ [Cond] y **AA** y AA y AE` = `_ConditionalContent` 的第 1 个实参 |
| 6 | `0x100a7970d` | `41 41` | `AA` | #0 | SwiftUI.ModifiedContent | 同上，第 2 个实参 |
| 7 | `0x100a79710` | `41 45` | `AE` | #4 | SwiftUI.Text | `y AA y **AE** [FlexFrame] G` = `ModifiedContent<Text, _FlexFrameLayout>` 的 Content |
| 8 | `0x100a7972a` | `41 41` | `AA` | #0 | SwiftUI.ModifiedContent | `y [FQOMQ] y **AA** y [FQOMQ] y AA y …`（三处同族的 `ModifiedContent` 名） |
| 9 | `0x100a79733` | `41 41` | `AA` | #0 | SwiftUI.ModifiedContent | 同上 |
| 10 | `0x100a79736` | `41 41` | `AA` | #0 | SwiftUI.ModifiedContent | `y AA y **AA** y [ScrollView] y AA` |
| 11 | `0x100a7973f` | `41 41` | `AA` | #0 | SwiftUI.ModifiedContent | `y [ScrollView] y **AA** y [LazyVStack] y [ForEach]` = `ModifiedContent<LazyVStack<…>, _BackgroundModifier<…>>` 的名 |
| 12 | `0x100a79765` | `41 55` | `AU` | #20 | `τ_0_0.ID` | `[IDView] y q_ **AU** G G G` = `IDView<τ_0_1, τ_0_0.ID>` 的第 2 个实参（ID 类型） |
| 13 | `0x100a79776` | `41 41` | `AA` | #0 | SwiftUI.ModifiedContent | `y [GeomReader] y **AA** y [Color] [PrefWrite] y …` |
| 14 | `0x100a7979b` | `41 32 5f` | `A2_` | #29 | ReaderCatalogContentHeightKey | `G [PrefAction] y **A2_** G G _ Sa` = `_PreferenceActionModifier<K>` 的实参 |
| 15 | `0x100a797a4` | `41 55` | `AU` | #20 | `τ_0_0.ID` | `_ Sa y **AU** G Qo_` = `Swift.Array<τ_0_0.ID>` |
| 16 | `0x100a797b1` | `41 55` | `AU` | #20 | `τ_0_0.ID` | `_ **AU** Sg Qo_` = `Swift.Optional<τ_0_0.ID>` |
| 17 | `0x100a797bd` | `41 4c` | `AL` | #11 | SwiftUI._PaddingLayout | `t G G **AL** G [InsetBgShape]` = `ModifiedContent<VStack<…>, _PaddingLayout>` 的 Modifier 位（`.padding()`） |
| 18 | `0x100a797c6` | `41 30 5f` | `A0_` | #27 | SwiftUI.Color | `G [InsetBgShape] y **A0_** [RRect] G G _` = `_InsettableBackgroundShapeModifier<Content, Shape>` 的 Content 位 |

**语义位一栏的含义**：回引出现在「必须有某种泛型槽位」的位置（`ModifiedContent<Content, Modifier>` 的两个位、`_ConditionalContent<A, B>`、`HStack<Content>`、`IDView<Content, ID>`、`_PreferenceActionModifier<K>`、`_InsettableBackgroundShapeModifier<Content, Shape>`），槽内实体只要不是该位应有的角色就会与 API 约束冲突。18 处无一冲突，且第 12/14/15/16/17/18 处（`ID`/`PreferenceKey`/`ShapeStyle`/`ViewModifier`）是**强约束位**，几乎把槽号钉死。

### 2.6 `A0_`(#27) 与 `A2_`(#29) 的实体最终判定与独立佐证

#### 2.6.1 `A0_` → `#27` → **`SwiftUI.Color`**

| 证据 | 地址 / 原文 | 说明 |
|---|---|---|
| 槽位入表字节 | `0x100a79779: 02 f6 27 0a 00` | kind=`02`(Indirect Context)；rel32 字段 `f6 27 0a 00` = `0x000a27f6` = 665590；基址 = 字段自身 `0x100a7977a` → 目标 `0x100b1bf70` |
| 目标实体 | `r358_binds['0x100b1bf70']` = `_$s7SwiftUI5ColorVMn` | Mn = nominal type descriptor → `MetadataLookup.cpp:167-170` 判为 `isa<TypeContextDescriptor>` → `Type(TypeSymbolicReference(ptr))` → `Demangler.cpp:1069` 入表 |
| 槽号为 27 | 该 token 是第 27 次 `addSubstitution`：#0..#26 共 27 槽 = 17 条占槽 ref（#0-5/#8/#9/#11/#13-16/#19/#21/#25/#26）+ 8 个 `G`（#6/#7/#10/#12/#17/#22/#23/#24）+ 1 条 identifier（#18）+ 1 个 `Qz`（#20），故本条 `0x100a79779` 恰好落在 #27 | §2.4 表逐行可复算 |
| 回引字面量吻合 | `0x100a797c6: 41 30 5f` = `A` `0` `_` | `Idx=27 ≥ 26` → `'A' + Index(27−26=1)` = `A` + 「`0`」+ `_` = `A0_`（`BasicMangler.h:88-91`）；解码侧 `Demangler.cpp:1280` 得 `0+27=27`。**字节与算式互为验证** |
| 语义佐证（第 18 行） | `0x100a797c0` ref `_$s7SwiftUI34_InsettableBackgroundShapeModifierVMn` → `0x100a797c5: 79`(y) → `0x100a797c6: A0_` → `0x100a797c9` ref `_$s7SwiftUI16RoundedRectangleVMn` → `0x100a797ce/7cf: 47 47`(G G) | 得 `_InsettableBackgroundShapeModifier<Color, RoundedRectangle>`。该 internal 类型两形参为 `Content: View` 与 `Shape: Shape`；第 2 参已是 `RoundedRectangle`，第 1 参此处在 SwiftUI 的实际用法是 `ShapeStyle`（`.background(_ style:, in shape:)`），`Color` 正是标准 `ShapeStyle` 实现 |
| 反证 | M61 候选 `LazyVStack<ForEach<…>>`（槽 #27 的另一候选，见 §2.3） | 该实体是 `View` 而非 `ShapeStyle`，不可能出现在此位；且它会令同 record 内 #54（`_InsettableBackgroundShapeModifier<…>` 的另一次特化）语义变成「把整个 LazyVStack 塞进 ShapeStyle 位」 |
| 同表前缀交叉验证 | `#27` 的邻居 `#26 = SwiftUI.GeometryReader`（`0x100a79770` → GOT `0x100b1ad68`）、`#28 = SwiftUI._PreferenceWritingModifier`（`0x100a7977e` → GOT `0x100b1b728`） | 两邻居在最终类型里各自落在 `GeometryReader<…>`、`_PreferenceWritingModifier<ReaderCatalogContentHeightKey>` 的名义位，说明「ref 按字节顺序一槽一条」在本段没有额外错位 |

#### 2.6.2 `A2_` → `#29` → **`ReaderCatalogContentHeightKey`（app 本地 struct，context descriptor `0x1009dbd24`）**

| 证据 | 地址 / 原文 | 说明 |
|---|---|---|
| 槽位入表字节 | `0x100a79784: 01 9f 25 f6 ff` | kind=**`01`**(Direct Context)；rel32 字段 `9f 25 f6 ff` = `0xfff6259f` = −645729；基址 = 字段自身 `0x100a79785` → 目标 `0x100a79785 − 645729 = 0x1009dbd24` |
| 目标 descriptor 字节 | `0x1009dbd24: 51 00 00 00  f4 ff ff ff  94 2b fb ff  90 1a a3 ff  e0 df 0c 00 …` | `Flags`(u32) = `0x00000051` → `kind = Flags & 0x1f = 17` = `ContextDescriptorKind::Struct`（TypeContextDescriptor）→ resolver 走 `MetadataLookup.cpp:167-170` 的 `TypeSymbolicReference` 分支（`isType=true`）→ 套 `Type` 壳 → `Demangler.cpp:1069` **入表**（因此若它不入表，`A2_` 落到 #28 `_PreferenceWritingModifier` 上会立刻语义崩） |
| 名字 / 父 context | `+0x4` rel32 = `−12` → `0x1009dbd1c`（父 context）；`+0x8` rel32 = `−316524` → `0x10098e8c0` = `"ReaderCatalogContentHeightKey\0"` | 与补证55 §2.1.2 的「local direct context descriptor = ReaderCatalogContentHeightKey」一致，本轮给出 `kind=17(struct)` + `Flags=0x51` 的原始字节 |
| 槽号为 29 | 该 token 是第 29 次 `addSubstitution`（#27=`Color`、#28=`_PreferenceWritingModifier` 之后） | — |
| 回引字面量吻合 | `0x100a7979b: 41 32 5f` = `A` `2` `_` | `Idx=29 ≥ 26` → `'A' + Index(29−26=3)` = `A` + 「`2`」+ `_` = `A2_`；解码 `Demangler.cpp:1280`：`2+27=29` |
| 语义佐证（第 14 行） | `0x100a79795` ref `_$s7SwiftUI25_PreferenceActionModifierVMn` → `0x100a7979a: 79`(y) → `0x100a7979b: A2_` → `0x100a7979e: 47`(G) | 得 `_PreferenceActionModifier<ReaderCatalogContentHeightKey>`。该 modifier 形参须为 `PreferenceKey` |
| 同表前缀交叉验证（**独立佐证**） | 同 record 的 `0x100a7977e` ref `_$s7SwiftUI26_PreferenceWritingModifierVMn` → `0x100a79783: 79`(y) → `0x100a79784` 正是这条 `01` ref（`ReaderCatalogContentHeightKey`）→ `0x100a79789: 47`(G) → 得槽 #30 `_PreferenceWritingModifier<ReaderCatalogContentHeightKey>` | 同一实体在**同一个 substitution 表**里被 `_PreferenceWritingModifier<…>` 用作 `PreferenceKey`（`.preference(key:value:)` 的实现类型），这是同表前缀的交叉验证：`ReaderCatalogContentHeightKey` 确实是 PreferenceKey |
| 再一条旁证 | `#30` 之后 `0x100a7978a..8e` 连续 5 个 `G` 把 `Color → GeometryReader → _BackgroundModifier → LazyVStack/ForEach → ScrollView` 逐层卷起 | 说明 `ReaderCatalogContentHeightKey` 只能出现在「PreferenceKey 位」；若 `#29` 是别的实体，这条 5 连 `G` 的层级会整体错位 |
| 反证 | M61 候选 `SwiftUI.GeometryReader`（§2.3） | GeometryReader 是 View，不是 PreferenceKey；且它必须带实参（`GeometryReader<Content>`），裸名义更不合法 |

**两项实体判定的结论**：`#27 = SwiftUI.Color`、`#29 = <app 模块>.ReaderCatalogContentHeightKey`。二者都同时被「字节→槽号→回引字面量」三重算式和 SwiftUI 泛型约束钉住，不再是补证55 的「只能给编号」。

### 2.7 点名条目 3：同一 kind=`02` target 在 resolver 返回 node 层面的 identity / 去重

**本 record 里的实例**：`0x100a79724: 02 83 27 0a 00`（rel32 = `0xa2783`，基址 `0x100a79725` → `0x100b1bea8`）与 `0x100a7972d: 02 7a 27 0a 00`（rel32 = `0xa277a`，基址 `0x100a7972e` → `0x100b1bea8`）——**同一 GOT target、rel32 值不同（差 9 = 两次 token 的距离）**，两个 bind 值都是 `_$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lFQOMQ`（三次同类：`0x100a796d2` → `0x100b1bc68` = `…accessibilityElement…FQOMQ`）。

| 层 | 行为 | 源码依据 |
|---|---|---|
| 1. 指针解析 | `02` = Indirect：`ptr = base+offset`（= GOT 槽）；再 `*(const TargetSignedContextPointer<InProcess>*)ptr` 取出 descriptor 指针。**同一 GOT 槽两次解引用必得同一 descriptor 地址**（静态上等价） | `MetadataLookup.cpp:86-99`、`:103-109` |
| 2. node 身份 | 每次调用 `ResolveAsSymbolicReference::operator()` 都 `Dem.createNode(nodeKind, ptr)`，**新分配一个 Node**；同一 target 两次引用 = 两个不同 `Node*`，但 `Node::getIndex()`（=ptr）相同 | `MetadataLookup.cpp:215-219`（`:215` createNode；`:216-220` Type 壳） |
| 3. 分类 | descriptor kind=OpaqueType → `OpaqueTypeDescriptorSymbolicReference`，`isType=false`（不套 Type 壳） | `MetadataLookup.cpp:161-164` |
| 4. 入表 | `demangleSymbolicReference` 末尾：`if ((kind==Context || …) && resolved->getKind() != OpaqueTypeDescriptorSymbolicReference && != OpaqueReturnTypeOf) addSubstitution(resolved);` ⇒ **opaque 引用一次也不入表**，同一个 target 出现两次也**不占任何槽、不能产生回引** | `Demangler.cpp:1062-1069` |
| 5. 若换成非 opaque target（本 record 外） | `addSubstitution` = 往 `Substitutions` **vector** `push_back`，无查重；同一实体（甚至同一 `Node*`）被两次引用会占**两个**槽——「同 target 合并」在 demangler 端**不存在** | `Demangler.cpp:775`（`Substitutions.free()`）、`:793`（`init(Dem, 16)`）、`:784`/`:805`（RAII 拷贝/回写）、`:1283`（`Substitutions[Idx]` 下标读） |
| 6. mangler 端对照（解释为何写两次 `02`） | 名义/协议符号引用：写完后 `addTypeSubstitution(...)` / `addSubstitution(protocol)` **占槽**，第二次出现本可回引；**opaque 引用：只写 symbolic reference，不 addSubstitution** ⇒ 编译器无槽可回引，只能**逐次重写** `02` | `ASTMangler.cpp:3160-3164`（nominal）、`:2867-2875`（protocol，`:2874 addSubstitution(protocol)`）、**`:1363-1380`（`appendOpaqueDeclName`，无 addSubstitution）** |
| 7. 反证（若误以为入表） | M61 会给这两处各分一槽（#15/#16，见 §2.3 的 62 槽清单），于是所有后续槽号 +2，`A2_`(29) 落到 `GeometryReader`、`A0_`(27) 落到 `LazyVStack<…>`，语义全崩 | §2.3、§2.4 |

**去重结论（一句话）**：resolver **不缓存 node**（每次新建对象、payload 相同）；demangler 端的「表」是**按序 push_back 的 vector**，机制上**不做任何 identity 去重**；本 record 里唯一重复 target 恰好是 opaque descriptor，走 `Demangler.cpp:1066-1069` 例外**根本不入表**——所以我们在字节上看不到它被回引，这是**正确输出**，而不是「没有回引」的缺陷。mangler 端同一结论（`ASTMangler.cpp:1363-1380` 无 `addSubstitution`）。

### 2.8 `0x100409dec` 的动态 `x1` / 线程入口（一行挂起）

补证55 §2.3 已闭合其静态链（`0x100a796c5: 07 26 07 99 ff` 的 rel32 → `0x100409dec`；函数内 `ldp q0,q1,[x1,#0x10]` + `bl _swift_getOpaqueTypeConformance2(desc=0x1009dbe00, index=1)`；app 内无 direct `bl` caller）。**动态 `x1` 数值与线程入口仍属 lldb 域**，本轮不重复展开，维持挂起（见 U-57-4）。

---

## 三、更正（对补证55 的 5 条）

| # | 补证55 原表述（位置） | 本轮证据与改判 |
|---|---|---|
| **更-1** | §2.2.1 / 四 U-55-1：「本 record 的 `01`/`02` 被解析成 type/context 后会入 substitution 表（`Demangler.cpp:1062-1070`）」，据此把 29 条 ref 当 29 个槽、总槽数按 61/62 算 | **改判：`01`/`02` 是否入表取决于 resolver 返回的 Node 种类。** 本 record 的 3 条 `…FQOMQ`（opaque type descriptor）走 `Demangler.cpp:1066-1069` 的**例外分支**，不占槽；只有 26 条占槽。全表因此是 **59 槽**（#0..#58），不是 62。改判依据：`Demangler.cpp:1062-1069` 原文 + `MetadataLookup.cpp:161-164` + `ASTMangler.cpp:1363-1380`（mangler 端同样不占槽）+ §2.3 的三处语义冲突判定 + §2.5 的 18 处回引字形与槽号的全等 |
| **更-2** | §2.2.2 / 四 U-55-1：「`A0_`=#27、`A2_`=#29 的**实体未证实**，需 resolver-aware 宿主/lldb」 | **改判：已闭合。** `#27 = SwiftUI.Color`、`#29 = ReaderCatalogContentHeightKey`（app 本地 struct，descriptor `0x1009dbd24`，`Flags=0x00000051`→kind=17）。依据：§2.6 的字节算式 + 语义位约束 + 同表 `_PreferenceWritingModifier<ReaderCatalogContentHeightKey>` 交叉验证。补证55 的「必须跑 resolver-aware 宿主」并非必需：resolver 的分类规则在 `MetadataLookup.cpp` 里是确定性的，且本 record 的 29 个 target 全部能从 `r358_binds.json` 定到具体符号 |
| **更-3** | §2.1.2 表：把 `0x100a796d2`、`0x100a79724`、`0x100a7972d` 三条标为「accessibilityElement 扩展上下文 / View.onChange(of:initial:_:) context（extension context）」 | **改判：它们是 opaque type descriptor（`…FQOMQ`），不是 extension context，也不是 nominal type。** 在 demangle 树里它们**只**作为 3 个 `Qo_` 的 `Name` 子节点出现（`Demangler.cpp:2854-2856` 的 `popNode()` 取任意节点），对应 Swift 语义 `some View`（`View.accessibilityElement(children:)` / `View.onChange(of:initial:_:)` 的不透明返回类型）。若当成普通 context/nominal，`popType()` 与 `addSubstitution` 都会做出错误结论 |
| **更-4** | §2.1.2 表把 `0x100a79784` 的 `01` 目标写成「local direct context descriptor `ReaderCatalogContentHeightKey`」（无 kind 字节） | **补全**：`0x1009dbd24: 51 00 00 00` → `Flags=0x00000051`，`kind = 0x51 & 0x1f = 17` = `Struct`（TypeContextDescriptor），这才是 `MetadataLookup.cpp:167` 判为 `TypeSymbolicReference` 并**占槽**的依据；若它是 Anonymous/Extension 类 context，`MetadataLookup.cpp:170-172` 会让整条 record demangle 失败 |
| **更-5** | §2.1.2 表「`02`…（`0x100a79724`）`View.onChange(of:initial:_:)` context → `0x100b1bea8`」「`0x100a7972d` 同上（同一 context 第二次直接符号引用）」并据此在 U-55-3 讨论「同目标是否去重」 | **改判：该对不构成去重问题**——两次都不入表（§2.7）。「同一 target 两次 `02`」本身正是 opaque 引用不可回引的**必然结果**（`ASTMangler.cpp:1363-1380` 不 addSubstitution），不是 demangler 不去重 |

---

## 四、未证实

| 编号 | 未证实项 | 已排除路径 | 下一步 |
|---|---|---|---|
| **U-57-1** | 运行时是否**真的**按 59 槽模型解析本 record（静态证据已三重闭合，但缺实测） | 已排除「纯文本 demangle」（`Demangler.cpp:1055-1058` 无 resolver → nullptr）；已排除 M61（§2.3 三处语义冲突）。 | lldb 在 `swift_getTypeByMangledNameInContext2` 命中 `0x100a796cc` 那次调用上断下，用 `swift_demangle` 或打印 demangle 树，确认节点数 59、`#29` = `ReaderCatalogContentHeightKey` |
| **U-57-2** | 三条 `…FQOMQ` 目标的 **descriptor kind 字段**（是否真为 `ContextDescriptorKind::OpaqueType`）未静态读到：它们是 `02`（经 GOT 间接），GOT 内容由 dyld 在运行时填，文件内只有 bind 名 | 已排除「按符号名等同于 nominal」：名尾 `QOMQ` + 三条恰被三个 `Qo_` 的 `popNode()` 取走 + 只有 opaque 例外模型能让 18 处回引全部自洽；已排除「它们是 Type」（那样 `popType` 会把 `Qo_` 的 boundGenerics 全部拆错） | lldb 读 GOT（`0x100b1bc68`/`0x100b1bea8`）解引用后的 descriptor 首 4 字节，`Flags & 0x1f` 应为 4（OpaqueType） |
| **U-57-3** | `NodePrinter.cpp` 对 `OpaqueTypeDescriptorSymbolicReference` 作为 `OpaqueType.Name` 的打印形式（本文用 `some OPAQUE(...)` 是自写渲染，不是 Swift 官方输出串） | — | 取 `NodePrinter.cpp` 的 `Kind::OpaqueTypeDescriptorSymbolicReference` / `OpaqueType` 分支核对 |
| **U-57-4** | `0x100409dec` 的动态 `x1` 值、四 word 拷贝内容、最早线程/Swift task 入口 | 已排除 app 内 direct `bl`/`b`、ADRP 取址 caller（补证55 §2.3.3 三条扫描均为 0） | 按补证55 §2.3.4 的 lldb 脚本停点；属 lldb 域，本轮一行挂起 |
| **U-57-5** | 同 target 两次 `02`（`0x100a79724` / `0x100a7972d`）在**编译器内部**为何是两个不同的 `OpaqueTypeDecl`/指针（mangler 端 `appendOpaqueDeclName` 无键查重，故同一指针也允许多写；无法从本二进制区分「不同指针」还是「同指针重复写」） | 已排除「demangler 去重失败」；已排除「编译器回引」 | 在 Swift 编译器侧用 `-Xfrontend -debug-erasure`/mangle-tree dump 观察该 body 表达式；属编译器域，影响面仅「两个同 target 的 `02` 是否可合并」 |

---

## 五、脚本与产物清单

### 5.1 本轮新增脚本（`/tmp/txtr/`，前缀 `r427e_`）

| 路径 | 实际用途 |
|---|---|
| `/tmp/txtr/r427e_sim.py` | **主力**：本 record 的结构感知 tokenizer + Swift Demangler 语义模拟（实现 `y`/`_`/`t`/`G`/`Sa`/`Sg`/`Qz`/`Qo_`/`q_`/`x`/identifier/`A…` 回引/`01`/`02` 各分支；每个 `addSubstitution` 点带 `Demangler.cpp` 行号记账；末尾校验栈上恰 1 节点）。环境变量 `OPAQUE_MODE=auto` 让 `…FQOMQ` 走 opaque 例外、`SKIP_REFS=0x…,0x…` 用于敲除实验 |
| `/tmp/txtr/r427e_table2.py` | 由 `r427e_sim.py` 产出**短名版 59 槽全表**（键类型/内容/回引/入槽字节/依据）+ 最终类型 + 回引清单 |
| `/tmp/txtr/r427e_table2.out` | 上脚本的实际输出（逐字可复算的完整表，含未被 §2.4 缩写的长实参） |
| `/tmp/txtr/r427e_table.py` | 全表第一版（未缩写，带 GOT/bind 原文、`r358_binds.json` 原始符号名） |
| `/tmp/txtr/r427e_knock.py` | 判别实验：A/A2 敲除（29 条 ref 逐个取消槽位）+ B1/B2 两模型产物对比 |
| `/tmp/txtr/r427e_knock.out` | 上脚本实际输出（本报告 §2.3 引用的 M61 vs M59 与敲除结果） |
| `/tmp/txtr/r427e_tok.py` | 早期的 `r427e_sim.py` 草图（已被 `r427e_sim.py` 取代，保留备查） |

### 5.2 复现命令

```sh
cd /tmp/txtr
OPAQUE_MODE=auto python3 r427e_sim.py 0x100a796cc 0x100a797da   # 语义模拟 + 入槽事件
python3 r427e_table2.py | head -70                                # 59 槽全表（短名）
python3 r427e_knock.py                                            # M61 vs M59 + 敲除
# 原始字节复核（不经任何脚本）
python3 -c "import struct;D=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read();B=0x100000000;a=0x100a79784;print(D[a-B:a-B+5].hex(' '),a+1+struct.unpack_from('<i',D,a+1-B)[0])"
python3 -c "D=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read();B=0x100000000;a=0x1009dbd24;print(D[a-B:a-B+16].hex(' '),'kind=%d'%(struct.unpack_from('<I',D,a-B)[0]&0x1f))"
```

### 5.3 复用材料（只读）

`/tmp/r425d_sw/Demangler.cpp`（`Demangler.cpp:775/793/881-897/1003/1052-1069/1115-1123/1253-1292/1319-1325/1437-1438/1660-1665/2249-2266/2837-2872/2908-2912`）、`ASTMangler.cpp:1363-1380/2867-2875/3160-3164`、`BasicMangler.h:84-92`、`Mangler.cpp:252-266`、`/tmp/rt_dl/MetadataLookup.cpp:86-122/150-172/215-220`；数据源 `r358_binds.json`、`r171_fixups.pkl`、`r176_fstarts.json`、`r427c_typeref.py`、`r426b_rd.py`、`r408a_fn.py`、`r424c_ann.py`、`r424e_mangle.py`、`r393a_mangling.rst`；前置报告 `EPUB-完整实现-补证55.md`、`返回书架动画-补证56.md §二`（替换表建模方法）。

### 5.4 共享目录写盘纪律

本报告仅以 Minis `file_write` / `file_edit` 创建与追加；未使用 `sed -i`、`cp`、`mv`。
