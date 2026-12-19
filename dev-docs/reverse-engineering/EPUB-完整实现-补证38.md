# 静页阅读反汇编取证 · EPUB 完整实现 补证38

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`；函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条）；Stub 名表：`r368_stubmap.json`（1863）；GOT bind：`r358_binds.json`（9546）；修表：`r171_fixups.pkl`
- 承接：`EPUB-完整实现-补证37.md` §四（U1-a / U2-a / U3-a / U4）+ §六（残线 1 / 4）
- 本轮点名：① U3-a（重走 `0x100400cb8` 的 6 个 fieldTypes 槽 → 记录 → 字段）② U1-a（抽记录回查引用者）③ U2 延伸（全 `__swift5_fieldmd` symref 表）④ U4（`TargetTypeContextDescriptor` 偏移）
- 轮次：第 375 轮（EPUB 补证38） / 开工 2026-12-20 02:30 / 耗时约 60 分钟（含 +15 分钟延期）
- 本轮新增源码核对：`/tmp/rt_dl/ABIMetadata.h`（6.2.1 `TargetTypeContextDescriptor` = `Name` + **`AccessFunctionPtr`** + `Fields`）、`/tmp/irgen_dl/GenMeta.cpp`（`emitInitializeFieldOffsetVector` / `GenericValueMetadataPattern::layoutHeader`）、`/tmp/irgen_dl/GenValueWitness.cpp`（`getAddrOfKnownValueWitnessTable` / `emitFixedTypeLayout` / `PrivateFixedLayouts`）、`/tmp/irgen_dl/MetadataRequest.cpp`（`EmitTypeLayoutRef` 访问器）、`/tmp/txtr/swift_MetadataValues.h`（`ValueWitnessFlags` 位值 / `ContextDescriptorKind`）

---

## 一、结论汇总

| # | 点名条目 | 结论 | 节 |
|---|---|---|---|
| 1 | **U3-a**（最高优先，冲突重核）：`0x100400cb8` 的 6 个 fieldTypes 槽 | **闭合（槽→记录→字段全表给出，冲突已裁定）**。<br>① **函数身份**：`0x100400cb8` = `ReaderCatalogList`（**泛型 struct**）的 **MetadataCompleter（元数据补全函数）**，不是类/普通 struct 的初始化器。证据：描述符 `0x1009db9e4`（flags `0xD1`→Struct、Name→`ReaderCatalogList`、`Fields`→`0x100aa94ec`(6 条)）的 `+0x20` 指向 `0x10098d4a0` = `GenericValueMetadataPattern`，其中 `+0x04 CompletionFunction` rel32 → `0x100400cb8`。<br>② **函数体**：`swift_initStructMetadata(metadata, flags=0, numFields=6, fieldTypes=sp, fieldOffsets=metadata+0x30)`，`0x30 = 6 字` 与描述符 `+0x18 FieldOffsetVectorOffset=6` 严格对齐；6 槽按 `forEachField`（= 声明序）装载。<br>③ **冲突裁定**：`0x10098bea0` **确实属于 rec5 `_contentHeight`（`SwiftUI.State<CGFloat>`）**，但它**不是** `State<CGFloat>` 专属记录 —— 它是 IRGen `PrivateFixedLayouts` 按 `FixedLayoutKey{size=16, xi=0x7ffffffe, align=8, pod=false, bt=NotBitwiseTakable}` **去重共享**的那一条。`flags & 0x00200000 (HasEnumWitnesses)` 由**首个占用该 key 的类型（一个枚举：`Optional<() -> ()>`）**盖章（`GenValueWitness.cpp:882`），`State<CGFloat>` 只是**借用同 key 的记录**（`GenValueWitness.cpp:1625-1629`）。补证36 把记录的 flags 当作「该字段类型是枚举」是**推断越界**，记录归属本身没错。 | §2.1 |
| 2 | **U1-a**（抽样回查） | **机制级闭合 + 1 个完整实例**：`0x10098bea0` 的 5 个引用者全部定位（`ReaderCatalogList` / `ReaderView` / `ReaderBottomBar` / `ReaderTopControls` / `ReaderPageSelectionOverlayUIView`），其中 `ReaderTopControls` 的 `onUnfinish: yycSg`（= `Optional<() -> ()>`）**无任何 `State<…>` 字段**却能引用同一记录 ⇒ 反证「xl=0x7ffffffe 的枚举记录 = `Optional<T>`，T 的 xi 饱和到 Max」。并给出 `xi = Max-2` 的算式来源（`Optional<Optional<类引用>>` 两级各 −1）。66 条枚举记录的逐条抽样**未做完**（§四）。 | §2.2 |
| 3 | **U2 延伸**（低成本） | **完成**：全镜像 **685 个类型描述符**（含 Class/Struct/Enum/OpaqueType）→ 解出 **1520 条带符号引用的字段类型**（381 个类型）；完整表 `/tmp/txtr/r375_allmd_out.txt`（2146 行）。最高频 6 个符号：`SwiftUI.State`(248)、`Foundation.UUID`(88)、`Swift.UInt8`(75)、`CoreGraphics.CGFloat`(63)、`Swift.UInt32`(63)、`SwiftUI.Binding`(59)。**新增发现**：`__swift5_fieldmd` 里 symref 有两种：`0x02`（经 `__got`+fixup，本模块外符号）与 **`0x01`（直接 rel32 指向本镜像内另一枚类型描述符）**，本轮已把两者都解出（`<SYM:…>` / `<DESC:…>`）。 | §2.3 |
| 4 | **U4**（`TargetTypeContextDescriptor` 偏移） | **闭合（源码级）**：6.2.1 里 `Fields` 在 **+0x10**，`+0x0c` 是 **`AccessFunctionPtr`**（`TargetCompactFunctionPointer<MetadataResponse(...)>`，`ABIMetadata.h:4007-4024`）。补证37 的「+12 落到 `__text`」正是这个元数据访问函数（两枚都命中 fstart）。另附带纠正：补证37 把 `0x10098bea0`/`0x10098d488` 的「24 B TypeLayout」描述是对的，但 `0x10098d4a0` 那一段不是 TypeLayout，而是 `GenericValueMetadataPattern`。 | §2.4 |

---

## 二、逐条证据

### 2.1 U3-a：`0x100400cb8` 的 6 个 fieldTypes 槽 → 记录 → 字段

#### 2.1.1 函数体：`IRGenFunction::emitInitializeFieldOffsetVector` 的 struct 分支

`python3 r326_dump.py 0x100400cb8 0x100400e00`（81 行，落 `/tmp/txtr/r375_cb8.asm`；`r176_fstarts.json` 确认 `0x100400cb8` 是函数起点，且 `rg -a '100400cb8' full.asm` 只命中定义行 ⇒ **全镜像无 `bl/b` 调用者，纯靠 pattern 里的相对函数指针被运行时回调**）。核心片段：

```
100400ccc: adrp x8,0x100b1c000 ; ldr x8,[x8,#0x528]   ; = GOT[0x100b1c528] → bind _$sBbWV        (r358_binds.json)
100400cd4: add  x8,x8,#0x40                             ; &VWT->TypeLayout
100400cd8: str  x8,[sp]                                 ; slot0
100400cdc: ldr  x1,[x0,#0x20]                           ; 待补全元数据 +0x20  → conformingType
100400ce0: ldr  x2,[x0,#0x10]                           ; 待补全元数据 +0x10
100400ce4: adrp x3,0x100b1d000 ; ldr x3,[x3,#0x158]     ; = GOT → _$ss12IdentifiableTL       (Identifiable 协议描述符)
100400cec: adrp x4,0x100b1c000 ; ldr x4,[x4,#0x4d8]     ; = GOT → _$s2IDs12IdentifiablePTl   (协议要求 ID)
100400cf4: mov  w0,#0xff                                ; MetadataRequest
100400cf8: bl   0x100976e38  ; stubmap → _swift_getAssociatedTypeWitness
100400cfc: mov  x1,x0                                   ; x1 = 关联类型 witness table
100400d00: mov  w0,#0x13f                               ; MetadataRequest
100400d04: bl   0x10097556c  ; stubmap → _$sSqMa        (Optional<T> 元数据访问器)
100400d08: cmp  x1,#0x3f ; b.hi 0x100400d70              ; 状态非 Complete → 返回 (0,63)
100400d10: ldur x8,[x0,#-0x8]                           ; x8 = metadata[-1] = VWT（元数据指针前一字的惯例）
100400d14: add  x8,x8,#0x40                             ; &VWT->TypeLayout = VWT+0x40
100400d18: adrp x9,0x10098d000 ; add x9,x9,#0x488       ; x9 = 0x10098d488（私有 24 B 记录）
100400d20: stp  x8,x9,[sp,#0x8]                         ; slot1, slot2
100400d24: adrp x8,0x100b1c000 ; ldr x8,[x8,#0x538]     ; GOT → _$sBi64_WV
100400d2c: add  x8,x8,#0x40
100400d30: adrp x9,0x100b1d000 ; ldr x9,[x9,#0x968]     ; GOT → _$syycWV
100400d38: add  x9,x9,#0x40
100400d3c: stp  x8,x9,[sp,#0x18]                        ; slot3, slot4
100400d40: adrp x8,0x10098b000 ; add x8,x8,#0xea0       ; x8 = 0x10098bea0
100400d48: str  x8,[sp,#0x28]                           ; slot5
100400d4c: mov  x3,sp                                   ; arg3 fieldTypes[]
100400d50: add  x4,x19,#0x30                            ; arg4 fieldOffsets = metadata+0x30
100400d54: mov  x0,x19                                  ; arg0 metadata
100400d58: mov  x1,#0x0                                 ; arg1 StructLayoutFlags = 0 (Swift5Algorithm)
100400d5c: mov  w2,#0x6                                 ; arg2 numFields = 6
100400d60: bl   0x100976fb8  ; stubmap → _swift_initStructMetadata
```

与 IRGen 源码逐句对齐（`/tmp/irgen_dl/GenMeta.cpp:3137-3258`）：

```cpp
void IRGenFunction::emitInitializeFieldOffsetVector(SILType T, llvm::Value *metadata,
                                                    bool isVWTMutable, MetadataDependencyCollector *collector) {
  ... fieldVector = emitAddressOfFieldOffsetVector(*this, metadata, target).getAddress();
  unsigned numFields = countExportableFields(IGM, target);            // → 汇编里折叠成 w2 = 6
  Address fields = createAlloca(llvm::ArrayType::get(IGM.Int8PtrPtrTy, numFields), ...);
  forEachField(IGM, target, [&](Field field) {                        // 槽序 == 字段声明序
      SILType propTy = field.getType(IGM, T);
      llvm::Value *fieldLayout = emitTypeLayoutRef(*this, propTy, collector);   // ← 每个槽值的来源
      Builder.CreateStore(fieldLayout, fieldLayoutAddr); ++index; });
  // struct 分支：
  Builder.CreateCall(IGM.getInitStructMetadataFunctionPointer(),
                     {metadata, flags, numFieldsV, fields.getAddress(), fieldVector});
```

⇒ 6 = `countExportableFields(ReaderCatalogList)` 常量折叠；`x1 = 0` 说明 `isVWTMutable = false`。

#### 2.1.2 归属链：`0x1009db9e4`(ReaderCatalogList) → `0x10098d4a0`(pattern) → `0x100400cb8`(completer)

`0x1009db9e4` 逐字（`hexdump`）：

| off | 字节 | 解释 |
|---|---|---|
| +0x00 | `d1 00 00 00` | flags `0x000000d1`：kind = `0xd1 & 0x1F = 0x11 = 17` = **Struct**（`swift_MetadataValues.h:1995-2019`：`Type_First=16, Class=16, Struct=17, Enum=18`） |
| +0x04 | `7c b8 ff ff` | Parent rel32 → `0x1009d7264` |
| +0x08 | `84 1a fb ff` | Name rel32 → `0x10098d470` = **`"ReaderCatalogList"`** |
| +0x0c | `ec 64 a2 ff` | **AccessFunctionPtr** rel32 → `0x100401edc`（fstart；该函数 = `adrp x2,0x1009db000; add x2,x2,#0x9e4; b 0x100976e80`，`0x100976e80` stubmap = `_swift_getGenericMetadata`） |
| +0x10 | `f8 da 0c 00` | **Fields** rel32 → `0x100aa94ec`（FieldDescriptor，NumFields=6） |
| +0x14 | `06 00 00 00` | `NumFields = 6` |
| +0x18 | `06 00 00 00` | `FieldOffsetVectorOffset = 6`（**字**）→ 元数据 +0x30 ✓ 与 `add x4,x19,#0x30` 吻合 |
| +0x1c | `b8 21 1a 00` | `GenericTypeGenericContextDescriptorHeader.InstantiationCache` rel32 → `0x100b7dbb8` |
| +0x20 | `9c 1a fb ff` | `DefaultInstantiationPattern` rel32 → **`0x10098d4a0`** |
| +0x24 | `02 00 02 00` | `GenericContextDescriptorHeader`: NumParams=2, NumRequirements=2 |
| +0x28 | `04 00 00 00` | NumKeyArguments=4 |
| +0x2c | `80 80 00 00` | flags=0x8080 |

`0x10098d4a0` = `GenericValueMetadataPattern`（字段顺序来自 `/tmp/irgen_dl/GenMeta.cpp:3824-3857` 的 `layoutHeader()`：`InstantiationFunction` → `CompletionFunction` → `PatternFlags` → `ValueWitnesses`）：

```
0x10098d4a0: 10 38 a7 ff   InstantiationFunction rel32 → 0x100400cb0   (MetadataInstantiator)
0x10098d4a4: 14 38 a7 ff   CompletionFunction    rel32 → 0x100400cb8   ★ 本轮函数
0x10098d4a8: 00 00 00 40   PatternFlags = 0x40000000
0x10098d4ac: ac 2d 1a 00   ValueWitnesses rel32 → 0x100b30258
0x10098d4b0: "ReaderPanelHeight"   ← 紧随其后的另一对象的名字串（非本结构成员）
```

反查（`r310_findptr.py` 全文件 rel32/abs64 扫描）：指向 `0x10098d4a0` 的 rel32 唯一落在 `0x1009dba04`（= 描述符 +0x20）；指向 `0x100400cb8` 的 rel32 唯一落在 `0x10098d4a4`（= pattern +0x04）。两向唯一 ⇒ 归属闭合。

（另：`0x1009db9e4` 的 kind 是 Struct，`+0x18 = 6` 与 `x4 = metadata+0x30` 同为 6 字，是「槽序=声明序、数组确实喂给这 6 个字段」的硬对齐；非泛型 struct 的同名字段 `FieldOffsetVectorOffset = 2`，见 §2.1.5 的 `ReaderTopControls`（`add x4,x19,#0x10`）—— 说明该字段随元数据头长度变化，读法正确。）

#### 2.1.3 **6 槽 → 记录 → 字段 全表**（`ReaderCatalogList`，`FieldDescriptor 0x100aa94ec`，NumFields=6）

字段类型名用 `r375_fd.py` 解码（symref 0x01/0x02 内联解链，见 §2.3）：

| 槽 | 装载指令 | 槽值（运行期） | 值来源 | 类型 / 布局 | 对应 FieldRecord |
|---|---|---|---|---|---|
| 0 | `100400cd8: str x8,[sp]` | `*(0x100b1c528)+0x40` | `r358_binds.json['0x100b1c528'] = _$sBbWV` | 既非 `State` 也非数组本身，而是 **`getAddrOfKnownValueWitnessTable` 的「单引用可桥接指针」代理**（`GenValueWitness.cpp:1497-1544`：`isSingleRetainablePointer && refCount==Bridge → C.TheBridgeObjectType`，输出 `_$sBbWV + 0x40`） | rec0 **`items`**，type 缓冲 `0x100a445e4` = `SayxG` = **`Array<τ_0_0>`** |
| 1 | `100400d20: stp x8,x9,[sp,#0x8]`(x8) | `*(SqMa(...))[-8]+0x40` | `swift_getAssociatedTypeWitness(request,…Identifiable…ID)` → `_$sSqMa` | 运行期算出的 **`Optional<Identifiable.ID>`**（`SqMa` = Optional 的元数据访问器；`x1<=0x3f` 才算成功） | rec1 **`currentID`**，type 缓冲 `0x100a78aac` = `2ID<SYM:_$ss12IdentifiableMp>QzSg` |
| 2 | 同上(x9) | `0x10098d488` | `adrp x9,0x10098d000; add x9,x9,#0x488` | 24 B 私有 TypeLayout：`size=0xC2(194)`, `stride=0xC8(200)`, `flags=0x02030007`(align 8, IsNonPOD, IsNonInline), `xi=0x7fffffff` | rec2 **`settings`**，`<DESC:ReaderSettings>`（`0x1009d8e38`） |
| 3 | `100400d3c: stp x8,x9,[sp,#0x18]`(x8) | `*(0x100b1c538)+0x40` | `r358_binds['0x100b1c538'] = _$sBi64_WV` | 代理：`isTriviallyDestroyable && xi==0 && size=8&&align=8 → BuiltinIntegerType(64)`（`GenValueWitness.cpp:1489-1512`） | rec3 **`maximumListHeight`**，`<SYM:_$s12CoreGraphics7CGFloatVMn>`（8 B POD、xi=0 ⇒ 复用 Int64 代理） |
| 4 | 同上(x9) | `*(0x100b1d968)+0x40` | `r358_binds['0x100b1d968'] = _$syycWV` | **thick 函数类型**：`EmitTypeLayoutRef::visitSILFunctionType` 的 `Representation::Thick` 分支「All function types look like `() -> ()`」→ 直接用 `() -> ()` 的 VWT+0x40（`MetadataRequest.cpp:3772-3781`） | rec4 **`row`**，type 缓冲 `0x100a445ea` = `q_xc`（后缀 `c` = `type ::= function-signature 'c'` 的「函数类型(escaping)」，`r321_mangling.rst:748`）⇒ `row` 是 thick 闭包字段 |
| 5 | `100400d48: str x8,[sp,#0x28]` | `0x10098bea0` | `adrp x8,0x10098b000; add x8,x8,#0xea0` | 24 B 私有 TypeLayout：`size=0x10`, `stride=0x10`, `flags=0x00210007`(align 8, IsNonPOD, **HasEnumWitnesses**), `xi=0x7ffffffe` | rec5 **`_contentHeight`**，type 缓冲 `0x100a5d470` = `<SYM:_$s7SwiftUI5StateVMn>y<SYM:_$s12CoreGraphics7CGFloatVMn>G` = **`SwiftUI.State<CoreGraphics.CGFloat>`** |

#### 2.1.4 冲突裁定：`0x10098bea0` 是谁的？

**(A) 谁在用这条记录（`r371_who.py 0x10098bea0` 给出 5 个代码点；`r375_g.py` 把每个引用者回溯到它的类型描述符）**

| 引用者函数 | 类型（`r375_g.py`） | 该结构里与记录 key 相同的字段 | 依据 |
|---|---|---|---|
| `0x100400cb8` | `ReaderCatalogList`（泛型 struct，6 字段） | rec5 `_contentHeight: State<CGFloat>` | §2.1.2/2.1.3 |
| `0x100405940` | `ReaderBottomBar`（desc `0x1009dbad4`，41 字段） | rec40 `_measuredPanelHeight: State<CGFloat>`；另有 rec24 `onOpenDetail: yycSg` | `r375_fd.py 0x100aa9654` |
| `0x1003e2f24` | `ReaderView`（desc `0x1009db8fc`，119 字段） | rec17/19/24 等 `yycSg`（`Optional<() -> ()>`） | `r375_fd.py 0x100aa8c60` |
| `0x10040786c` | `ReaderTopControls`（desc `0x1009dbb04`，10 字段） | **只有** rec9 `onUnfinish: yycSg`；**无任何 `State<…>` 字段** | `r375_fd.py 0x100aa9850` |
| `0x10039f378` | `ReaderPageSelectionOverlayUIView`（**Class**，desc `0x1009db4cc` flags `0x00010050` kind=16，18 字段） | rec14 `onPullDownBookmark: yycSg` | `r375_fd.py 0x100aa8348` |

`ReaderTopControls` 的 10 个槽（`r326_dump.py 0x10040786c 0x100407900`）可逐槽核对：`slot0 = [Book 元数据][-8]+0x40`、`slot1 = _$sBi64_WV+0x40`（`width: CGFloat`）、`slot2 = 0x10098c760`（`_settings: Binding<ReaderSettings>`）、`slot3 = 0x10098d590`（`_isBookmarked: Binding<Bool>`）、`slot4..8 = _$syycWV+0x40`（5 个 `yyc` 闭包）、**`slot9 = 0x10098bea0`（`onUnfinish: yycSg`）**，`add x4,x19,#0x10` + `w2=10` 与 `FieldOffsetVectorOffset=2`、`NumFields=10` 一致。

⇒ **同一条 24 B 记录既被 `Optional<() -> ()>` 类字段用，也被 `State<CGFloat>` ／ 泛型枚举字段用** ⇒ 它不可能「属于某一个类型」。

**(B) 为什么会共享：`PrivateFixedLayouts` 去重键**

```cpp
// /tmp/irgen_dl/GenValueWitness.cpp:1586-1629  (IRGenModule::emitFixedTypeLayout)
  unsigned size = ti.getFixedSize().getValue();          // 16
  unsigned align = ti.getFixedAlignment().getValue();     // 8
  bool pod = ti.isTriviallyDestroyable(ResilienceExpansion::Maximal);   // false
  IsBitwiseTakable_t bt = ti.getBitwiseTakable(ResilienceExpansion::Maximal);  // IsNotBitwiseTakable
  unsigned numExtraInhabitants = ti.getFixedExtraInhabitantCount(*this);        // 0x7ffffffe
  ... // 先试「公共表」代理（pod && bitwise-takable-and-borrowable && xi==0）
  FixedLayoutKey key{size, numExtraInhabitants, align, pod, unsigned(bt)};
  auto found = PrivateFixedLayouts.find(key);
  if (found != PrivateFixedLayouts.end()) return found->second;   // ← 复用，不再生成
  // 否则首次生成：addValueWitness(...) 逐项写 size/stride/flags/xi
```
```cpp
// /tmp/irgen_dl/GenValueWitness.cpp:879-883 (getValueWitnessFlags)
  if (concreteType.getEnumOrBoundGenericEnum())
    flags = flags.withEnumWitnesses(true);
```
```cpp
// /tmp/txtr/swift_MetadataValues.h:229-236
  AlignmentMask = 0x000000FF, IsNonPOD = 0x00010000, IsNonInline = 0x00020000,
  HasSpareBits = 0x00080000, HasEnumWitnesses = 0x00200000
```

⇒ 记录 `0x10098bea0` 的 `flags` 是**第一个占用 key `{16, 0x7ffffffe, 8, pod=false, NotBitwiseTakable}` 的类型**（一个枚举，`getEnumOrBoundGenericEnum()!=nullptr`）留下的。`SwiftUI.State<CGFloat>`（struct）key 完全相同（16 B / align 8 / 非 POD / 非 bitwise-takable / xi=`0x7ffffffe`）⇒ 直接复用，**struct 也能拿到带 `HasEnumWitnesses` 位的记录**。

**(C) `xi = 0x7ffffffe` 对两个类型都对得上**

- `Optional<() -> ()>`：enum、1 个空 case + 1 个 payload case；payload 是 thick 函数（16 B，含 context 指针，低位 spare bit 饱和）⇒ `payloadXIs − numEmptyCases = 0x7fffffff − 1 = 0x7ffffffe`（产生式见补证37 §2.1.1 `TypeLayout.cpp:2628-2646`）。size 16 亦合（8 B fn + 8 B context）。
- `SwiftUI.State<CGFloat>`：`{ _value: CGFloat(8 B, xi=0), _location: Optional<AnyLocation<CGFloat>>(8 B, 类引用 Optional, xi=0x7fffffff−1) }`，struct 取字段 xi 最大值（`TypeLayout.cpp:1684-1697` / `GenRecord.h:670-676`）⇒ `xi = 0x7ffffffe` ✓，size 16 / align 8 / 非 POD ✓。**注意**：若 `_location` 是纯类引用而非 `Optional`，xi 会是 `0x7fffffff`；记录实值 `0x7ffffffe` 反证第二字段是 `Optional<AnyLocation<…>>`（与 SwiftUI 6.x `State` 源码形态一致）。

**(D) 结论**：`0x10098bea0` 既是 `Optional<() -> ()>` 的记录、也是 `SwiftUI.State<CGFloat>` 的记录，**所有者是无类型的 key**；它出现在 `ReaderCatalogList` 的第 6 槽 = `_contentHeight` 的布局，**补证36 的配对没错**；错的只是「flags 有 HasEnumWitnesses ⇒ 该字段类型是枚举 ⇒ 与 State 冲突」这一步推断（记录 flags 来自首个占位类型）。

---

### 2.2 U1-a：`xi=0x7ffffffe` 的枚举记录 —— 引用者回查

1. **`0x10098bea0`**（flags `0x00210007`, size 16, xi `0x7ffffffe`）：5 个引用者见 §2.1.4(A)。其中 `ReaderTopControls`（10 字段：book/width/_settings/_isBookmarked/onDismiss/onSearch/onToggleBookmark/onFinish/onToggleNightMode/onUnfinish）与 `ReaderPageSelectionOverlayUIView`（18 字段）**都没有 `State<…>` 字段**，只能由 `yycSg`（`Optional<() -> ()>`）解释。⇒ 「xi=`Max−1` 的枚举记录 = `Optional<T>`，且 T 的 xi 已饱和到 `Max`」成立（T = thick 函数/类引用这类带 spare bit 的 8 B 引用）。
2. **`xi = 0x7ffffffd`（= Max−2）**：按同一算式需 `payloadXIs − numEmptyCases = Max−2`，即 `Optional<Optional<类引用>>`（内层 `Max−1`，外层再减 1）或「payload xi = Max 且 `numEmptyCases = 2` 的单 payload 枚举」。补证37 §2.1.4 已统计 12 条全为枚举。**本轮未逐条回查引用者**（§四 U1-a2）。
3. 66 条 `HasEnumWitnesses=1 & xi=0x7ffffffe` 的逐条抽样（要求 3–5 条）**未全部完成**，只完成上述 1 条完整链路（元数据补全函数 → 槽 → FieldRecord → 字段名 → 类型名）。其余标记未证实，见 §四。

---

### 2.3 U2 延伸：全镜像「带符号引用字段类型」表

脚本：`/tmp/txtr/r375_allmd.py [out]`（全文件 4 字节步进枚举 `TargetTypeContextDescriptor`：`flags&0x1F ∈ {4 OpaqueType, 16 Class, 17 Struct, 18 Enum}` + `+0x08 Name` 可打印 + `+0x10 Fields` → `FieldDescriptor`（`mangledTypeName` rel32 有效、`FieldRecordSize==12`、`NumFields<=400`、每条 `FieldRecord` 的 name 可读）；再对每条的 `type` 缓冲做 symref 解码）。

**总量**：685 个类型描述符；**1520 条字段记录的类型缓冲含 symref**（涉及 381 个类型）；完整表 `/tmp/txtr/r375_allmd_out.txt`（2146 行：1520 行表格 + 685 行描述符索引）。

**symref 两种形态（本轮新区分）**

| kind 字节 | 目标 | 解 | 例 |
|---|---|---|---|
| `0x02` + rel32 | `__got` 槽（`r171_fixups` bind/rebase） | `<SYM:_$s…>`（跨模块符号） / `<DESC:本镜像描述符>` | `0x100a5d040` → `<? 0x100b180c8>` → `DESC:ReaderSettings` |
| `0x01` + rel32 | 本镜像 `__TEXT` 内的类型描述符（无 fixup） | `<DESC:…>` | `PreparedEbook.publication` 缓冲 `0x1009ea5c0` = `01 5f cd fe ff` → `0x1009d7320`（flags 0x51 kind 17） |

**热门前 20 个被引用类型（按字段出现次数）**

| 次数 | 类型 | 次数 | 类型 |
|---|---|---|---|
| 248 | `SwiftUI.State` | 34 | `Foundation.Date` |
| 88 | `Foundation.UUID` | 33 | `Foundation.Data` |
| 75 | `Swift.UInt8` | 32 | `Swift.Int32` |
| 63 | `CoreGraphics.CGFloat` | 23 | `SwiftUI.Environment` |
| 63 | `Swift.UInt32` | 23 | `Swift.Error`（协议 `Mp`） |
| 59 | `SwiftUI.Binding` | 22 | `Format`（本模块枚举） |
| 57 | `Book`（本模块） | 18 | `CGPoint` |
| 56 | `Swift.UInt16` | 18 | `Swift.Never` |
| 51 | `Swift.UInt64` | 18 | `TextAnnotation`（本模块） |
| 42 | `ReaderSettings`（本模块） | 18 | `_xmlNode`（libxml2） |

**节选（按类型分组，完整 1520 行见 `/tmp/txtr/r375_allmd_out.txt`）**

| 所属类型 | rec# | 字段名 | flags | 类型（symref 已解） |
|---|---|---|---|---|
| `PreparedEbook` | 0 | `publication` | 0x0000 | `<DESC:EbookPublication>` |
| `PreparedEbook` | 1 | `state` | 0x0000 | `<DESC:EbookReadingState>` |
| `PreparedEbook` | 3 | `catalog` | 0x0000 | `Say<DESC:…>G`（`Array<…>`） |
| `EPUBMarksLibraryView` | 0 | `book` | 0x0000 | `<DESC:Book>` |
| `EPUBMarksLibraryView` | 3 | `settings` | 0x0000 | `<DESC:ReaderSettings>` |
| `EPUBMarksLibraryView` | 4 | `onBookmark` | 0x0000 | `y<DESC:EbookBookmark>c`（`(EbookBookmark) -> ()`） |
| `EPUBMarksLibraryView` | 8 | `_tab` | 0x0002 | `<SYM:_$s7SwiftUI5StateVMn>y<DESC:ReaderMarkTab>G` |
| `EPUBMarksLibraryView` | 9 | `_bookmarks` | 0x0002 | `State<Array<EbookBookmark>>` |
| `EPUBNoteEditor` | 1 | `_dismiss` | 0x0002 | `SwiftUI.Environment<SwiftUI.DismissAction>` |
| `EPUBNoteEditor` | 2 | `_text` | 0x0002 | `SwiftUI.State<String>` |
| `EbookSettingsPanel` | 0 | `_settings` | 0x0002 | `SwiftUI.Binding<ReaderSettings>` |
| `EbookSettingsPanel` | 4 | `autoInterval` | 0x0002 | `SwiftUI.Binding<Int>` |
| `PagedEPUBView` | 3 | `settings` | 0x0000 | `<DESC:ReaderSettings>` |
| `PagedEPUBView` | 6 | `searchTarget` | 0x0000 | `<DESC:EbookSearchTarget>Sg`（`EbookSearchTarget?`） |
| `PagedEPUBView` | 14 | `canvasReference` | 0x0002 | `<DESC:EPUBCanvasReference>Sg` |
| `PagedEPUBView` | 19 | `onSearchReturnPage` | 0x0002 | `y<DESC:Position>cSg`（`((Position) -> ())?`） |
| `ReaderPageSelectionOverlayUIView` | 11 | `onTapLocation` | 0x0002 | `y<DESC:CGPoint>cSg` |
| `ReaderPageSelectionOverlayUIView` | 13 | `onPullDownOffset` | 0x0002 | `y<SYM:_$s12CoreGraphics7CGFloatVMn>cSg` |
| `ReaderPageSelectionOverlayUIView` | 14 | `onPullDownBookmark` | 0x0002 | `yycSg`（`(() -> ())?`） |
| `ReaderCatalogList` | 2 | `settings` | 0x0000 | `<DESC:ReaderSettings>` |
| `ReaderCatalogList` | 5 | `_contentHeight` | 0x0002 | `SwiftUI.State<CoreGraphics.CGFloat>` |

**`FieldRecordFlags` 观察（供下轮 U2-a 用）**：本表里的 `flags` 几乎只有 `0x0000` 与 `0x0002` 两种；`0x0002` 高频落在 `_xxx` 名字（属性包装器存储：`_settings`/`_contentHeight`/`_tab`/`_query`…）**以及** 形如 `onXxx: (…) -> ()`/`…?` 的回调字段上，两种语义并存 ⇒ 0x2 不是「包装器」标志；本轮**未能**拿到 `Records.h` 里的 `FieldRecordFlags` 定义（`include/swift/Reflection/Records.h` 在 `swift-6.2.1-RELEASE` 上返回 404，GitHub API 列目录被限流）⇒ 仍列未证实（§四）。

---

### 2.4 U4：`TargetTypeContextDescriptor` 偏移（源码级闭合）

`/tmp/rt_dl/ABIMetadata.h:4007-4024`（swift-6.2.1-RELEASE）：

```cpp
class TargetTypeContextDescriptor : public TargetContextDescriptor<Runtime> {
public:
  /// The name of the type.
  TargetRelativeDirectPointer<Runtime, const char, /*nullable*/ false> Name;      // +0x08
  /// A pointer to the metadata access function for this type.
  TargetCompactFunctionPointer<Runtime, MetadataResponse(...), /*Nullable*/ true> AccessFunctionPtr;  // +0x0c
  /// A pointer to the field descriptor for the type, if any.
  TargetRelativeDirectPointer<Runtime, const reflection::TargetFieldDescriptor<Runtime>, true> Fields;  // +0x10
```
（基类 `TargetContextDescriptor` = `{ ContextDescriptorFlags Flags(u32) @0x00; RelativeDirectPointer<ContextDescriptor> Parent @0x04 }`）

两枚实测（`r375` 直接算 rel32）：

| 描述符 | +0x0c（AccessFunctionPtr） | +0x10（Fields） |
|---|---|---|
| `0x1009d8e38`（`ReaderSettings`，flags 0x51） | `+0x0c + (-0x81cc2c)` = **`0x1001bc218`**（fstart） | → **`0x100aa5304`**（FieldDescriptor） |
| `0x1009db9e4`（`ReaderCatalogList`，flags 0xD1） | → **`0x100401edc`**（fstart） | → **`0x100aa94ec`**（FieldDescriptor, 6 条） |

⇒ 补证37 §U4「+12 `Fields` 落到 `__text`，与 ABI 不符」的解是：**那里不是 `Fields`，是 `AccessFunctionPtr`**（元数据访问函数）。`ReaderSettings` 的 `+0x0c` 目标 `0x1001bc218` 头两条指令为 `adrp x0,0x100b26000; add x0,x0,#0x478`（取静态元数据缓存/`Ma` 访问器形态），`ReaderCatalogList` 的 `+0x0c` 是 `adrp x2,desc; b _swift_getGenericMetadata`（泛型版）。

附带：`0x10098d4a0` 是 `GenericValueMetadataPattern`（§2.1.2），**不是** 24 B TypeLayout；补证37 对 `0x10098bea0`/`0x10098d488` 的「24 B TypeLayout」判断正确。

---

## 三、更正前轮

| # | 原表述（位置） | 本轮新证据 | 改判 |
|---|---|---|---|
| 1 | 补证37 §U4 / §六-5：「`Fields` 在 +12，两枚描述符 +12 落到 `__text`，与 ABI 不符，可能不是普通 `TargetTypeContextDescriptor`」 | `ABIMetadata.h:4007-4024`：`Name`(+8) → **`AccessFunctionPtr`(+0x0c)** → `Fields`(+0x10) | **更正**：6.2.1 的 `Fields` 在 **+0x10**；+0x0c = `AccessFunctionPtr`（元数据访问函数）。两枚描述符都是**普通**类型描述符，无「变体」问题。U4 关闭（§四删项） |
| 2 | 补证36 §2.4「`0x10098bea0`（flags 0x00210007） = 16 B 非 POD enum = `_contentHeight` 的静态布局」 | §2.1.4：该记录是 `PrivateFixedLayouts` 按 `{16, 0x7ffffffe, 8, pod=false, NotBitwiseTakable}` 去重的共享布局；`HasEnumWitnesses` 由**首个占位类型**（`Optional<() -> ()>`）盖章；`State<CGFloat>` 的 xi 恰也是 `0x7ffffffe`（因 `_location: Optional<AnyLocation<…>>`） | **更正**：记录**确实被** `_contentHeight`(`State<CGFloat>`) 使用；但「flags ⇒ 该字段是枚举」不成立。冲突解除 |
| 3 | 补证36 §2.4（隐含）「`0x100400cb8` 是 `ReaderCatalogList` 的元数据布局/初始化函数」 | §2.1.1/2.1.2：函数是 `IRGenFunction::emitInitializeFieldOffsetVector`（struct 分支），归属为 `ReaderCatalogList`（**泛型 struct**）的 `GenericValueMetadataPattern.CompletionFunction` | **精细化**：是「元数据补全函数 MetadataCompleter」，不是 `Ma` 访问器，也不是类元数据初始化；`metadata` 参数即 `x19`，`fieldOffsets` 在 `metadata+0x30` |
| 4 | 补证37 §2.2.2（B）「字段 5 `_contentHeight` 的存储类型 = `SwiftUI.State<CoreGraphics.CGFloat>`」 | 本轮 §2.1.3 独立复现该解码（`r375_fd.py`），且槽 5 的 TypeLayout 记录（16 B / xi `0x7ffffffe`）与该类型尺寸/xi 完全自洽 | **维持**（无需更正） |

---

## 四、未证实

| # | 条目 | 现状与判据 |
|---|---|---|
| U3-a1 | `ReaderCatalogList` 槽 0 的**真实字段类型**「`items: Array<τ_0_0>`」为何拿到 `_$sBbWV` 代理（§2.1.3 槽 0） | 机制已由 `GenValueWitness.cpp:1497-1544` 给出（`isSingleRetainablePointer(…, &refCounting)` 且 `refCounting == ReferenceCounting::Bridge → TheBridgeObjectType`）。但「`Array<依赖元素>` 的递归引用计数属性为何判成 `Bridge` 而不是 `Unknown`（→`AnyObject`）」尚未在 SIL `TypeLowering::getRecursiveProperties` 源码里核对（该文件不在 `/tmp/irgen_dl`，属 SIL 目录）。**待验证（中风险）** |
| U3-a2 | `row: q_xc` 的完整 mangling 解读 | 后缀 `c` = 函数类型(escaping)（`r321_mangling.rst:748`），槽 4 = thick 函数代理（`yycWV`）⇒ 必是 thick 函数。前缀 `q` 在 `r321_mangling.rst:679` 是 `KNOWN-TYPE-KIND 'q' = Swift.Optional`，但 `Optional` 应走枚举路径而非 thick-函数代理（自相矛盾）；`_x` 段（`_` + `x`=τ_0_0）在 `function-signature ::= result-type params-type` 语法里也对不上。**未解**，标「待验证」；不影响「row 是闭包字段」这一结论 |
| U1-a1 | 66 条 `HasEnumWitnesses=1 & xi=0x7ffffffe` 的 3–5 条抽样 | 只完成 1 条完整链（`0x10098bea0`）。剩余 65 条未逐条回查（时间） |
| U1-a2 | 12 条 `xi=0x7ffffffd` 的 `numEmptyCases=2` 抽样 | **未做**。算式已给（§2.2-2），需抽 1 条回查引用者确认 payload 形态是 `Optional<Optional<…>>` 还是「xi=Max + 2 空 case」 |
| U2-a | `FieldRecordFlags = 0x0002` 的位义 | 仍缺定义源：`include/swift/Reflection/Records.h` 在 `swift-6.2.1-RELEASE` 返回 404；GitHub API 列目录被限流（本轮 2 次失败）。实测 `0x2` 同时出现在属性包装器存储 `_xxx` 与回调 `onXxx: (…) -> ()`/`…?` 上，**不是**「包装器」标志。标待验证 |
| U2-b | 表内 1 条 symref 仍解不出（`<`?`>` 1 条）+ `EPUBAutoScrollBridge.canvas` 目标 `0x1009d7f9c` 是 Class 描述符 | 685 个描述符 / 1520 条里只剩 1 条 `?`；Class 描述符（kind 16）的 `Fields` 在 +0x10 同样成立（`0x1009db4cc` 已验证），但 Class 的 `NumFields` 在 **+0x24**（Struct 在 +0x14），本轮脚本的 `numFields` 打印对 Class 取错了偏移，属脚本瑕疵（不影响 symref 表） |

---

## 五、本轮新脚本清单（`/tmp/txtr`）

| 文件 | 说明 |
|---|---|
| `/tmp/txtr/r375_g.py` | **「函数 → 泛型模式/描述符」反查器**：建全文件 rel32 反查表；给一个函数地址，找指向它的 rel32 → 视作 `pattern+4`（或 `SingletonMetadataInitialization+8`）→ 再找指向 pattern 的 rel32 → 以 `site-off`（0x10/0x14/0x18/0x1c/0x20/0x24）试出类型描述符，打印 `flags/kind/Name/NumFields/FieldOffsetVectorOffset/Fields`。本轮用它把 `0x100400cb8` 钉到 `ReaderCatalogList`，把 4 个兄弟函数钉到 `ReaderView/ReaderBottomBar/ReaderTopControls/ReaderPageSelectionOverlayUIView` |
| `/tmp/txtr/r375_fd.py` | **FieldDescriptor 完整解码器（含 symref 0x01/0x02）**：`python3 r375_fd.py <fd_va…>`；打印 `mangledTypeName@ / Kind / FieldRecordSize / NumFields` + 每条 `(flags, name, type@, 类型名)`；`0x02` 经 `r171_fixups` 解成 `<SYM:…>`/`<DESC:…>`，`0x01` 直接解成 `<DESC:…>` |
| `/tmp/txtr/r375_allmd.py` | **全镜像 `FieldDescriptor` 扫描 + symref 字段表**：685 个类型（kind 4/16/17/18）→ 1520 条带 symref 的字段记录；`python3 r375_allmd.py /tmp/txtr/r375_allmd_out.txt`（输出 2146 行：表格 + 描述符索引） |
| `/tmp/txtr/r375_cb8.asm` | `r326_dump.py 0x100400cb8 0x100400e00` 全 81 行 dump（含 `0x100400d84` 起的下一个函数，见 §六-4） |

### 复现命令

```bash
cd /tmp/txtr
python3 r326_dump.py 0x100400cb8 0x100400e00 > r375_cb8.asm      # 81 行
python3 r375_g.py 0x100400cb8 0x1003e2f24 0x100405940 0x10040786c 0x10039f378 0x100414bf8
python3 r375_fd.py 0x100aa94ec 0x100aa9850 0x100aa9654 0x100aa9f28 0x100aa8348
python3 r371_who.py 0x10098bea0 0x10098d488                     # 共享记录引用者
python3 r310_findptr.py 0x10098d4a0 0x100400cb8 0x10098d488
python3 r375_allmd.py /tmp/txtr/r375_allmd_out.txt              # 685 desc / 1520 symref rows
rg -a -n '100400cb8' full.asm                                   # 只有定义行（无 bl 调用者）
```

源码核对点：

```bash
sed -n '3137,3260p' /tmp/irgen_dl/GenMeta.cpp     # emitInitializeFieldOffsetVector
sed -n '3824,3860p' /tmp/irgen_dl/GenMeta.cpp     # GenericValueMetadataPattern::layoutHeader 字段顺序
sed -n '1586,1630p' /tmp/irgen_dl/GenValueWitness.cpp  # emitFixedTypeLayout + FixedLayoutKey 去重
sed -n '879,884p'   /tmp/irgen_dl/GenValueWitness.cpp  # withEnumWitnesses(true) 仅对 Enum
sed -n '1470,1545p' /tmp/irgen_dl/GenValueWitness.cpp  # getAddrOfKnownValueWitnessTable（代理表）
sed -n '3745,3790p' /tmp/irgen_dl/MetadataRequest.cpp  # EmitTypeLayoutRef（thick 函数 → ()->() VWT）
sed -n '4007,4026p' /tmp/rt_dl/ABIMetadata.h           # TargetTypeContextDescriptor: Name/AccessFunctionPtr/Fields
sed -n '229,240p'   /tmp/txtr/swift_MetadataValues.h   # ValueWitnessFlags 位值
sed -n '1995,2025p' /tmp/txtr/swift_MetadataValues.h   # ContextDescriptorKind: Class=16 Struct=17 Enum=18
```

---

## 六、下轮可接残线

1. **U1-a1**（低成本、可一次做完）：从 `/tmp/txtr/r371_scan_out.txt` 取 66 条 `flags&0x00200000 && xi==0x7ffffffe` 记录的地址，抽 5 条跑 `r371_who.py` + `r375_g.py`/`r375_fd.py`，确认「引用者字段类型 = `Optional<T>`」这一形式；顺带抽 1 条 `xi==0x7ffffffd`（12 条）看是 `Optional<Optional<…>>` 还是 `numEmptyCases=2`。
2. **U3-a1**（中）：取 SIL 侧 `lib/SILOptimizer/…/TypeLowering.cpp`（`TypeLowering::getRecursiveProperties` / `ReferenceCounting` 归约），解释 `Array<τ_0_0>` 为何落到 `ReferenceCounting::Bridge` 代理（或纠正为「`items` 不是 `Array`，`SayxG` 是期望值而槽 0 的 Bb 代理来自别处」）。判据：找一个同镜像里带 `Array<依赖元素>` 字段的其它 completer，看它槽值是不是也是 `_$sBbWV`。
3. **`q_xc` 的 mangling**：读全 `r321_mangling.rst` 的 `function-signature` 与 `KNOWN-TYPE-KIND` 使用处（约 745-830 行），或直接用 swift-demangle 验证；当前「thick 函数」结论已由槽值独立支撑。
4. **`0x100400d84` 起的下一个函数**（`r375_cb8.asm` 尾部，未单列）：它与本函数紧邻，形如「按 VWT flags/xi 计算字段偏移（`ldp w9,w10,[x25,#0x50]` = 读 VWT+0x50 flags、+0x54 xi）」—— 像 `emitAddressOfFieldOffsetVector`/resilient 偏移计算，可单独起一轮核对（其对 `[x25,#0x40]`=size、`[x25,#0x48]`=stride、`[x25,#0x50]`=flags、`[x25,#0x54]`=xi 的读取顺序是 VWT 偏移的第三方交叉验证）。
5. **`FieldRecordFlags`**：换镜像/分支找 `include/swift/Reflection/Records.h`（6.0 时代路径），或从 libswiftCore 侧的 `swift_reflectionMirror_*` 反推；用于关闭 U2-a。
6. **Class 描述符偏移修正**：`r375_allmd.py` 的 `numFields` 对 Class（kind 16）应读 `+0x24`（本轮已实证 `0x1009db4cc+0x24 = 0x12 = 18`）、`FieldOffsetVectorOffset` 对 Struct 读 `+0x18`；脚本下轮顺手修。
