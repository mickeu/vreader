# EPUB 完整实现 · 补证51（第 425 轮 a 支）

目标：静页阅读（txt-reader 1.2.10，arm64）纯静态反汇编取证 —— **只做点名的 5 条**（另挂起 3 个 ldb 域条目，见 §四）。

1. `w0 = 0xff`（`MetadataRequest`）的位域语义：用 runtime 源码逐位核对 0xff 每个 bit，判定它是否「请求完整 metadata」；
2. `0x100029b60` 的 x2（instantiationArgs）遗留值：读体，判定「确实不需要（非条件一致性）」还是「调用点约定跳过的垃圾值」；
3. 全镜像扫 `swift_getOpaqueTypeConformance2`（stub `0x100976ed4`）全部站点，统计 w2（index）取值分布，判定是否存在 w2=0 的站点；
4. `0x10040fc44` 的 334 条指令全部映射到 Ma 级类型链（补证50 §2.2.4 的 11 行 → 完整表：每个 `bl` 的 callee 名 + 对应字段/层）；
5. `0x10040f844`（`0x10040f7cc` 族里被调用的那个「取实参」函数）的语义：读体判定。

素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；`/tmp/txtr/full.asm`、`r176_fstarts.json`、`r358_binds.json`、`r368_stubmap.json`、`r407c_asm.idx`、`r423a_asm.py`、`r408a_fn.py`、`r414b_opaque.py`、`r393a_mangling.rst`；源码 `/tmp/r380/swift_MetadataValues.h`、`/tmp/r380/swift_Metadata.h`、`/tmp/irgen_dl/MetadataRequest.h`、`/tmp/irgen_dl/GenProto.cpp`、`/tmp/rt_dl/MetadataLookup.cpp`、`/tmp/rt_dl/Metadata.cpp`。
本轮新脚本前缀 **`r425a_`**，全部在 `/tmp/txtr/`。

---

## 一、结论速览

| # | 点名条目 | 结论 | 关键依据 |
|---|---|---|---|
| 1 | `w0=0xff` 的 `MetadataRequest` 位域 | **`0xff` 不是「请求完整 metadata」，恰恰相反**：`MetadataRequest` 是 `FlagSet<size_t>`，`bits[7:0]` = `MetadataState`（`State_bit=0, State_width=8`）、`bit8` = `NonBlocking`（`NonBlocking_bit=8`）。`0xff = 0b_1111_1111` ⇒ state = `0xFF = MetadataState::Abstract`（**最弱**状态：「基本身份已确立、VWT 不保证」），bit8=0 ⇒ **blocking**（`isBlocking()==true`）。「请求完整 metadata」对应的是 `0x00`（`Complete`）。⇒ 补证50 §2.2「`mov w0,#0xff` = MetadataRequest（请求完整 metadata）」的措辞**必须作废**；正确读法是「**阻塞式 Abstract 请求**」，即 IRGen 对「同镜像内 Ma/opaque 访问器」的常规最低要求 | §2.1：`/tmp/r380/swift_MetadataValues.h:2499-2615`（`MetadataState` 枚举 `Complete=0x00 / NonTransitiveComplete=0x01 / LayoutComplete=0x3F / Abstract=0xFF` + `class MetadataRequest` 的 `State_bit/State_width/NonBlocking_bit`）；0xff 在镜像里 349 处，全部是 `Ma`（`MetadataResponse Ma(MetadataRequest)`）与 `swift_getOpaqueTypeMetadata2`（`MetadataResponse(request, args, desc, index)`）的首参 |
| 2 | `0x100029b60` 的 x2 遗留值 | **两者同时成立，但根因是第一条：非条件一致性 ⇒ IRGen 给第三实参发 `undef`（即不写 x2），runtime 从不读它**。`0x100029b60` 体 17 条：`x0`=缓存槽、`x1`=metadata 缓存槽、`x2`=mangled 记录、`x3`=conformance descriptor；体里 `x2` **一次都没写**（只在 `bl 0x10002610c` 时被 `mov x1,x2` 读过一次），到 `bl 0x100976f64 _swift_getWitnessTable` 时 `x2` 已是 `0x10002610c` 尾调 `swift_getTypeByMangledNameInContextInMetadataState2` 的返回残留（不可预测）。runtime `swift::swift_getWitnessTable(conformance, type, instantiationArgs)` 只在**条件一致性**路径读 `instantiationArgs`（`instantiateWitnessTable` 里 `for (conditionalRequirement : conformance->getConditionalRequirements()) if (Flags.hasKeyArgument()) instantiationArgs[currentInstantiationArg]`）；IRGen 侧 `emitConditionalConformancesBuffer` 在「无 conditional requirements」时直接 `return llvm::UndefValue::get(...)` ⇒ 该实参本就是 `undef`，寄存器里放什么都合法 | §2.2：`0x100029b60` 体（`100029b6c..100029ba0`，17 条）+ `/tmp/irgen_dl/GenProto.cpp:1226-1305`（`emitConditionalConformancesBuffer` 空表 → `UndefValue`）+ `/tmp/rt_dl/Metadata.cpp:6447-6491`（`swift_getWitnessTable`）+ `:6298-6395`（`instantiateWitnessTable` 消费 `instantiationArgs` 的唯一位置）；1127 个调用点的 x3 均为**无条件**一致性（`...V...AAMc` 形，无 `Rz/_rl` 约束段） |
| 3 | 全镜像 `swift_getOpaqueTypeConformance2` 站点 | **635 个站点（`bl 0x100976ed4` 546 + 尾调 `b 0x100976ed4` 89），`w2` 全部是 `mov w2, #0x1`（635/635），`w2=0` 的站点 0 个**。▶ 补证49 §四-6 的遗留问题**闭合**：全镜像不存在 index=0 的 conformance2 站点，与「index 0 = 底层类型名（给 metadata2 用）／index 1 = 见证表引用（给 conformance2 用）」两段布局完全一致。GOT 槽 `0x100b1daf0` 从未被代码直接 `adrp+ldr` 引用（`adrp_index.txt` 0 命中），故不存在绕过 stub 的间接站点 | §2.3：`r425a_conf2.py` 全量扫描（635 站点，回溯 7 条指令，`kind=immN, imm=0x1` 635/635）；`r358_binds.json` 里 `0x100b1daf0` 仅 1 条 bind `_swift_getOpaqueTypeConformance2` |
| 4 | `0x10040fc44` 334 条 → Ma 级完整表 | 334 条 = **53 个 `bl`** + 281 条非 `bl`；本报告给**逐条 334 行标注表**（§2.4.3），并归纳出 **12 层类型链**（从内到外：`Text` → `_EnvironmentKeyWritingModifier<Int?>` → `_PaddingLayout` → `_FlexFrameLayout` → `_OffsetEffect` → `_AllowsHitTestingModifier` / `HStack<TupleView<(Text, Spacer)>>` → `_BackgroundModifier<GeometryReader<…>>` → `ScrollView<…>` → `_FrameLayout` → `_PreferenceActionModifier<ReaderCatalogContentHeightKey>` → `LazyVStack` → `ScrollViewReader<some#2>` → `_ConditionalContent` → `TupleView` → `VStack` → `_PaddingLayout` / `_InsettableBackgroundShapeModifier<Color, RoundedRectangle>` → `some#3(accessibilityElement)` → `ModifiedContent<…, AccessibilityAttachmentModifier>`）。5 条 `0x10002610c` 缓存式 metadata 记录全部解名（含先前「未定名」的两条：`0x10098aba0` = `HStack<TupleView<(Text, Spacer)>>`、`0x10097f7e0` = `_InsettableBackgroundShapeModifier<Color, RoundedRectangle>`） | §2.4：`r425a_fc44_ann.txt`（334 行，`r408a_fn.py` 注解）+ `r425a_map.py` 逐条标注 + `r414b_opaque.show_sym` 解 5 条 mangled 记录 |
| 5 | `0x10040f844` 语义 | **它是「缓存式 `swift_getWitnessTable` 访问器」链条的中间一节**：返回 `ModifiedContent<T2, _OffsetEffect> : View` 的见证表（`T2` = 记录 `0x10098e920` 指向的 symbolic mangled 名），二次实参 = 递归子访问器 `0x10040f8bc` 返回的 `ModifiedContent<T3, _FlexFrameLayout> : View`，末实参固定 = GOT `0x100b1ad00` `_OffsetEffect: ViewModifier` 的 `WP`；结果 `stlr` 进缓存槽 `0x100b7e8b0`。**它不是「取实参的纯函数」，而是带缓存、带递归子链的 witness 求值器**；它的返回值在 `0x10040f7cc` 里被当作 `args[0]`（`some: View` 见证）再叠 `_AllowsHitTestingModifier` | §2.5：`r408a_fn.py` 读 `0x10040f844..0x10040f934`（含 `0x10040f8bc`）+ `0x10028a6f0` + `0x1000b79c8`（下一节链） |

> 一句话：**`w0=0xff` 是「阻塞式 Abstract 请求」（不是「请求完整」）；`0x100029b60` 的 x2 残留是 IRGen 对非条件一致性发的 `undef`（runtime 不读）+ 寄存器约定共同造成，无正确性风险；全镜像 635 个 conformance2 站点 w2 全是 1，没有 w2=0；`0x10040fc44` 334 条逐条落到 12 层类型链与 53 个 callee；`0x10040f844` 是 `ModifiedContent<…, _OffsetEffect>:View` 的缓存式 witness 访问器（链内第 4 层），不是纯取实参函数。**

---

## 二、证据链

### 2.1 条目 1：`w0 = 0xff` 的 `MetadataRequest` 位域语义

#### 2.1.1 runtime 源码原文（位域定义）

`/tmp/r380/swift_MetadataValues.h:2499-2513`（`enum class MetadataState`，8 bit，反向序）：
```
  // Specific values have been chosen so that a MetadataRequest of 0 represents
  // a blocking complete request, which is the most likely request from
  // ordinary code.  The total size of a state is kept to 8 bits so that a
  // full request, even with additional flags, can be materialized as a single
  // immediate on common ISAs, and so that the state can be extracted with a
  // byte truncation.
  Complete = 0x00,              // 完全完成
  NonTransitiveComplete = 0x01, // 除传递性外完成
  LayoutComplete = 0x3F,        // 布局/VWT 完成
  Abstract = 0xFF,              // 只有身份（kind + 描述符 + 泛参），VWT 不保证
```
`/tmp/r380/swift_MetadataValues.h:2572-2615`（`class MetadataRequest : public FlagSet<size_t>`）：
```
  enum : IntType {
    State_bit = 0,
    State_width = 8,
    // A blocking request will not return until the runtime is able to produce
    // metadata with the given kind.  A non-blocking request will return
    // "immediately", producing an abstract metadata and a flag saying that
    // the operation failed.
    // An abstract request will never be non-zero.
    NonBlocking_bit = 8,
  };
  MetadataRequest(MetadataState state, bool isNonBlocking = false) { setState(state); setIsNonBlocking(isNonBlocking); }
  explicit MetadataRequest(IntType bits) : super(bits) {}
  FLAGSET_DEFINE_FIELD_ACCESSORS(State_bit, State_width, MetadataState, getState, setState)
  FLAGSET_DEFINE_FLAG_ACCESSORS(NonBlocking_bit, isNonBlocking, setIsNonBlocking)
  bool isBlocking() const { return !isNonBlocking(); }
  bool isSatisfiedBy(MetadataState state) const { return isAtLeast(state, getState()); }
```
`isAtLeast(lhs, rhs)` = `size_t(lhs) <= size_t(rhs)`（同文件 2562-2567，`MetadataStateIsReverseOrdered`）⇒ 数值越小的 state 越「完成」。

#### 2.1.2 逐位核对 `0xff`

| bit | 值 | 字段 | 含义 |
|---|---|---|---|
| 0 | 1 | `State`（bit0..7）| state 低位 = 1 |
| 1 | 1 | `State` | 同上 |
| 2 | 1 | `State` | 同上 |
| 3 | 1 | `State` | 同上 |
| 4 | 1 | `State` | 同上 |
| 5 | 1 | `State` | 同上 |
| 6 | 1 | `State` | 同上 |
| 7 | 1 | `State` | `state = 0xFF = MetadataState::Abstract` |
| 8 | 0 | `NonBlocking` | `isNonBlocking()==false` ⇒ **blocking**（`isBlocking()==true`） |
| 9..63 | 0 | — | `MetadataRequest` 未定义更高位；`getState()` 取 `bits & 0xff`（`State_width=8`） |

⇒ **`0xff` = `MetadataRequest(MetadataState::Abstract, /*isNonBlocking*/false)` = 「阻塞地要一份 Abstract 状态的 metadata」**，是**最低**要求（只要求类型身份可用，不要求 VWT/布局/完成）。它与「请求完整 metadata」（`MetadataRequest(MetadataState::Complete)` = **`0x00`**）正好是两端。

#### 2.1.3 「0xff 在镜像里出现在哪些调用点」——349 处的分类（`r425a_w0ff.py` 同法内联扫描）

方法：顺序扫 `full.asm`，命中 `mov w0, #0xff`（行原文形如 `10040fef4:\t\tmov\tw0, #0xff               ; =255`），再过 1..8 条找第一个 `bl/b` 并查 `r368_stubmap.json` 归名。「覆盖 8 条内无 `bl`」的 1 处为 0x10040f804……（见下注）。总计 **349 处**，头部统计：

| 被调函数（w0=0xff 的接收者） | 站点数 | 例 |
|---|---|---|
| `_$s7SwiftUI15ModifiedContentVMa` | 45 | 0x100018118、0x1000181f4、0x10001826c、0x10040ff10、0x10040fe3c、0x10040fe58… |
| `_swift_getAssociatedTypeWitness` | 28 | 0x1002d3158、0x1002d33e0、0x1003accd0、0x1003ad968 |
| `_$s7SwiftUI16PlainButtonStyleVMa` | 23 | 0x10011de48、0x100188960、0x1001f499c |
| `_$sSaMa`（`Array`） | 20 | 0x1002d3138、0x1003acc94、0x1003ace78、0x10040fca0、0x10040fe50 |
| `_$sSqMa`（`Optional`） | 14 | 0x100018128、0x1000ecc84、0x10040ff20 |
| `_$s7SwiftUI7ForEachVMa` | 14 | 0x1002d31b0、0x1003acd54、0x10040fd30 |
| `_swift_getOpaqueTypeMetadata2` | **14** | 0x1002fb970、0x1003261e0、**0x10040fef4**、**0x10040ff8c**、**0x1004100e0**、0x1003acf30… |
| `_$s7SwiftUI10LazyVStackVMa` | 11 | 0x1002d31d8、0x10040fd64 |
| `_$s7SwiftUI9TupleViewVMa` / `ScrollView` / `IDView` Ma | 各 8 | 0x10040fff4 / 0x10040fdf4 / 0x10040fd00 |
| `_$s7SwiftUI6VStackVMa` | 5 | 0x1002fb834、0x10040fad4、**0x100410014** |
| `_swift_getTypeByMangledNameInContextInMetadataState2` | 1 | **0x100026130**（缓存式 metadata 助手内部） |
| `_swift_getWitnessTable` | 1 | 0x10002621c（`0x100026200` 缓存式 witness 助手内部，见 §2.2.4） |

- **关键**：`swift_getOpaqueTypeMetadata2` 的 14 个站点里，本函数 `0x10040fc44` 占了 3 个（`0x10040fef4`、`0x10040ff8c`、`0x1004100e0`，与补证50 §2.2 表一致）；其余 11 处在别的函数里。⇒ `w0=0xff` 是**同一惯例**（IRGen 生成的 MetadataRequest 常量），不是本函数特有写法。
- `0x100026130` 出现在 `0x10002610c` 内部：`mov w0, #0xff` 后 `bl 0x100976f58 _swift_getTypeByMangledNameInContextInMetadataState2`。**注意该函数的 w0 参数不是 `MetadataRequest`，而是裸 `MetadataState`**（`/tmp/rt_dl/MetadataLookup.cpp:2713-2725`：`swift_getTypeByMangledNameInContextInMetadataStateImpl(size_t metadataState, ...)`，内部 `swift_getTypeByMangledName((MetadataState)metadataState, ...)`），所以那里的 `0xff` 直接就是 `MetadataState::Abstract`。两者数值一致、语义同源（都是「只要有身份」）。
- 另 2 处小的：`0x10002621c`（`0x100026200` 内 `mov w0,#0xff; blr x1`）：`x1` 是 metadata access function 指针（`Ma(MetadataRequest)`）⇒ 同一惯例。

#### 2.1.4 结论（条目 1）

1. `0xff` 的位域解：`state = 0xFF = Abstract`（bit0..7 全 1）+ `NonBlocking = 0`（bit8 = 0）⇒ **阻塞式 Abstract 请求**。
2. **不是**「请求完整 metadata」；`Complete` 请求的编码是 `0x00`。
3. 语义解释：`Abstract` = 「只要求 metadata 的身份已确立（kind、类型描述符、泛参已定位），不要求 VWT/布局完成」。因此 IRGen 在 **同一镜像内** 调用 Ma / opaque 访问器时用 0xff（阻塞、只要身份），因为这已经够用于「字段名/泛参替换/再做一次类型解析」；如果之后需要布局（如 `Size`），它另取 VWT（`ldur x8,[meta,#-8]`）。
4. **对后续轮次的口径影响**：任何报告里写「`mov w0,#0xff` = 请求完整 metadata / demangle 请求」都必须改成「阻塞式 Abstract 请求」。补证50 §2.2 的 3 站点描述、「§2.2.3 的参数个数自校验」结论**本身不受影响**（metadata2 的 x3=0 / conformance2 的 w2=1 与 w0 无关），只需改措辞。
5. **附带确认**：`swift_getOpaqueTypeConformance2` 内部强制用 `MetadataRequest(MetadataState::Complete)`（`/tmp/rt_dl/MetadataLookup.cpp:3114-3121`：`auto response = swift_getOpaqueTypeMetadataImpl(MetadataRequest(MetadataState::Complete), arguments, descriptor, index);`）⇒ conformance2 路径**不看** w0（它没有 w0 参数，w0 = args 指针）；它的请求恒为 Complete。与 §2.3 的「w2=1」统计互不冲突。


### 2.2 条目 2：`0x100029b60` 的 x2（instantiationArgs）遗留值

#### 2.2.1 本体 17 条原文（`full.asm`，vaddr 0x100029b60..0x100029ba0）

```
100029b60:  stp  x20, x19, [sp, #-0x20]!
100029b64:  stp  x29, x30, [sp, #0x10]
100029b68:  add  x29, sp, #0x10
100029b6c:  mov  x19, x0                 ; x19 = 缓存槽地址（*槽 = 已算出的 witness 表）
100029b70:  ldr  x0, [x0]                ; x0 = *槽
100029b74:  cbnz x0, 0x100029b98         ; 命中缓存 → 直接返回
100029b78:  mov  x20, x3                 ; x20 = conformance descriptor（外部传入）
100029b7c:  mov  x0, x1                  ; x0 = metadata 缓存槽地址
100029b80:  mov  x1, x2                  ; x1 = mangled 名记录（lo32=偏移 / hi32=长度）
100029b84:  bl   0x10002610c             ; metadata = 缓存式 swift_getTypeByMangledNameInContextInMetadataState2(0xff, name, len, 0, 0)
100029b88:  mov  x1, x0                  ; x1 = metadata
100029b8c:  mov  x0, x20                 ; x0 = conformance descriptor
100029b90:  bl   0x100976f64             ; swift_getWitnessTable(x0=conformance, x1=metadata, x2=从未写)
100029b94:  stlr x0, [x19]               ; 写缓存（release）
100029b98:  ldp  x29, x30, [sp, #0x10]
100029b9c:  ldp  x20, x19, [sp], #0x20
100029ba0:  ret
```

**入参约定（由体反推，`x0/x1/x2/x3` 四个全用上）**：`x0` = witness 缓存槽（`__DATA` 里 8 字节）、`x1` = metadata 缓存槽、`x2` = mangled 名记录（`{u32 offset; u32 len}`，`0x10002610c` 的 x1）、`x3` = conformance descriptor。返回值 x0 = witness 表指针。体里**没有一条写 x2 的指令**（唯一涉及 x2 的是 `mov x1, x2`，把 x2 读进 x1 给 `0x10002610c`）。

#### 2.2.2 到 `bl 0x100976f64` 时 x2 是什么？

- 从 `100029b78` 到 `100029b90`：`mov x20,x3 / mov x0,x1 / mov x1,x2 / bl 0x10002610c / mov x1,x0 / mov x0,x20 / bl` —— **x2 从未被写**。
- `bl 0x10002610c` 是 AAPCS 调用（caller-saved `x0..x18` 可被被调者破坏）。`0x10002610c` 体内（`10002610c..10002614c`，16 条）最后一步是 `bl 0x100976f58 _swift_getTypeByMangledNameInContextInMetadataState2`（`10002613c`），返回后只做 `str x0,[x19]`（`100026140`）与 ldp/ret，没有再写 x2 ⇒ **`0x100029b60` 的 `bl 0x100976f64` 处 x2 = runtime 函数 `swift_getTypeByMangledNameInContextInMetadataState2` 返回后残留在 x2 的任意值**（静态不可预测；软件层面等价于 `undef`）。
- 同一族另一个助手 `0x100026200`（缓存式「metadata 访问器 + witness」）：`10002621c mov w0,#0xff; 100026220 blr x1; 100026224 mov x1,x0; 100026228 mov x0,x20; 10002622c bl 0x100976f64` —— 同样不写 x2（x2 残留 = `blr x1` 返回后的值）。**这不是 `0x100029b60` 独有，而是该代码生成模式的通例。**

#### 2.2.3 runtime 侧：`swift_getWitnessTable` 何时才会读 `instantiationArgs`

`/tmp/rt_dl/Metadata.cpp:6447-6491`（原文要点）：
```
swift::swift_getWitnessTable(const ProtocolConformanceDescriptor *conformance,
                             const Metadata *type, const void * const *instantiationArgs) {
  auto genericTable = conformance->getGenericWitnessTable();
  if (!genericTable || doesNotRequireInstantiation(conformance, genericTable)) {
    return uniqueForeignWitnessTableRef(conformance->getWitnessTablePattern());   // ← 完全不看 instantiationArgs
  }
  auto typeDescription = conformance->getTypeDescriptor();
  if (typeDescription && !typeDescription->isGeneric() && genericTable->PrivateData != nullptr)
    return getNondependentWitnessTable(conformance, type);                        // ← 不看
  auto &cache = getCache(genericTable);
  auto result = cache.getOrInsert(type, conformance, instantiationArgs);          // ← 唯一传给 cache 的地方
  return uniqueForeignWitnessTableRef(result.second);
}
```
`instantiationArgs` 真正被**解引用**只在一处：`instantiateWitnessTable`（`:6298-6395`）：
```
  for (const auto &conditionalRequirement : conformance->getConditionalRequirements()) {
    if (!conditionalRequirement.Flags.hasKeyArgument()) continue;
    auto *instantiationArg = instantiationArgs[currentInstantiationArg];   // ← 这里
    …
    table[-1 - (int)currentInstantiationArg] = const_cast<void *>(instantiationArg);
    ++currentInstantiationArg;
  }
  …
  if (!genericTable->Instantiator.isNull())
    genericTable->Instantiator(castTable, Type, instantiationArgs);        // ← 以及这里（instantiator 可能读）
```
⇒ **判据：`conformance` 的 `getConditionalRequirements()` 里有没有 `hasKeyArgument()` 的条目**。若没有（=「非条件一致性」，即该 conformance 没有任何「带 key argument」的 conditional requirement），循环 0 次，`instantiationArgs` 永不被解引用。

#### 2.2.4 IRGen 侧：为什么编译器敢不写 x2

`/tmp/irgen_dl/GenProto.cpp:1226-1256` `emitConditionalConformancesBuffer`：
```
static llvm::Value *
emitConditionalConformancesBuffer(IRGenFunction &IGF,
                                  const ProtocolConformance *substConformance) {
  auto rootConformance =
    dyn_cast<NormalProtocolConformance>(substConformance->getRootConformance());

  // Not a normal conformance means no conditional requirements means no need
  // for a buffer.
  if (!rootConformance)
    return llvm::UndefValue::get(IGF.IGM.WitnessTablePtrPtrTy);
  …
  SILWitnessTable::enumerateWitnessTableConditionalConformances(
      rootConformance, [&](unsigned, CanType type, ProtocolDecl *proto) { tables.push_back(…); });
  // No conditional requirements means no need for a buffer.
  if (tables.empty())
    return llvm::UndefValue::get(IGF.IGM.WitnessTablePtrPtrTy);
  auto buffer = IGF.createAlloca(llvm::ArrayType::get(IGF.IGM.WitnessTablePtrTy, tables.size()), …);
  …
}
```
`/tmp/irgen_dl/GenProto.cpp:1290-1300`：`auto conditionalTables = emitConditionalConformancesBuffer(IGF, conformance);` → `CreateCall(getGetWitnessTableFunctionPointer(), {conformanceDescriptor, *srcMetadataCache, conditionalTables})`。

⇒ **第三种实参在如下两种情形都是 `llvm::UndefValue`：① conformance 不是 `NormalProtocolConformance`（抽象/泛型上下文里的 conformance，即 `0x100029b60` 这种「conformance 由参数传入」的助手）；② 是 normal 但没有任何 conditional requirement。** `undef` 在 LLVM → AArch64 后端就是「不发任何写寄存器的指令」，于是 x2 留成上一条调用的残留值 —— **正是我们在 `0x100029b90` 看到的现象**。

#### 2.2.5 调用点佐证（1127 处，x3 全是无条件一致性）

`r425a_x2.py`：全镜像 `bl 0x100029b60` 共 **1127 处**。回溯每处 x3 的定义（`adrp`+`ldr [xR,#imm]`→`r358_binds.json` 归名；`mov x3, xN` 再回溯；`adrp+add` 直接给镜像内地址）：

| x3 来源类别 | 站点数 | 说明 |
|---|---|---|
| `adrp+ldr GOT` → bind 符号（可归名） | **1091** | 71 个互异符号，**全部无条件形**（`…V…AAMc` / `…V…Mc`，无 `Rz`/`Rl`/`_rl` 约束段）；命中最多：`_$s7SwiftUI6ButtonVyxGAA4ViewAAMc` ×145、`_$sSayxGSTsMc` ×73、`_$s7SwiftUI9TupleViewVyxGAA0D0AAMc` ×64、`_$s7SwiftUI6VStackVyxGAA4ViewAAMc` ×64、`_$s7SwiftUI6HStackVyxGAA4ViewAAMc` ×51、`_$s7SwiftUI30_EnvironmentKeyWritingModifierVyxGAA04ViewF0AAMc` ×50、`_$s7SwiftUI19_BackgroundModifierVyxGAA04ViewD0AAMc` ×47 … |
| `adrp+add` → 镜像内 conformance descriptor（`0x10098xxxx`） | 36（`unknown` 14 + `got_nobind` 1 + `mov` 21 里多数） | 例：`10008dfd0 adrp x3,0x100989000; add x3,x3,#0x158` → 0x100989158；`1000b0034 … #0xfa4` → 0x10098cfa4；`1003002bc … #0xdac` → 0x100989dac。本地（私有）conformance，同样是 `…AAMc` 族的普通一致性（否则会走带 buffer 的路径，见 §2.2.6） |
| 无法归名 | 0 | — |

**对「是否存在条件一致性被传给该助手」的直接检查**：把 71 个互异 bind 符号逐个用条件一致性标记正则 `Rz|Rl|R_r|_rl|ERz|LRz` 过滤 ⇒ **0 命中**（`conditional-looking: 0`）。作为对照，本函数 `0x10040fc44` 自己用的**条件**一致性是 `_$s7SwiftUI15ModifiedContentVyxq_GAA4ViewA2aERzAA0E8ModifierR_rlMc`（GOT `0x100b1aee0`，含 `Rz` + `_rl`）与 `_$sSayxGSQsSQRzlMc`（GOT `0x100b1cb50`）—— 它们走的是**直接 `bl 0x100976f64` + 显式 `x2 = sp` 实参缓冲**（`0x10040ff40` 之前 `stp x0,x8,[sp,#0x40]; add x2,sp,#0x40` 形态），**不经过 0x100029b60**。

补充统计（同族佐证）：全镜像直接 `bl 0x100976f64`（`swift_getWitnessTable`）共 **1829 处**，其中 **759 处在前 8 条指令内完全没有写 x2**（`undef` 路径），**1070 处显式写 x2**（条件一致性用缓冲，如 `add x2, sp, #0x40`）。这与 IRGen 的 `UndefValue` 判据一一对应：`undef` = 无条件/非 normal conformance；写 x2 = 有 conditional requirement。

#### 2.2.6 结论（条目 2）

**判决：「确实不需要（非条件一致性）」+「调用点约定跳过（IRGen 发 `undef`）」是同一条事实的两面；不能判成「随手留的垃圾值/寄存器约定」。** 具体：

1. **事实层**：`0x100029b60` 体不写 x2；`bl 0x100976f64` 处 x2 = `0x10002610c` 尾调返回后的残留（不可预测）。
2. **编译器层**：该助手把 conformance 当参数收（`x3`），在 IRGen 看来它不是 `NormalProtocolConformance` ⇒ `emitConditionalConformancesBuffer` 直接返回 `llvm::UndefValue` ⇒ LLVM 不生成写 x2 的指令。「undef」是**正式的编译器语义**（不是 bug、不是随手漏写）。
3. **runtime 层**：`swift_getWitnessTable` 只在 `instantiateWitnessTable` 的 conditional requirement 循环里解引用 `instantiationArgs`；而本镜像 1127 个调用点实际传的 conformance **全部是无条件一致性**（71 个互异符号，0 个带 `Rz/_rl`）⇒ 循环 0 次，残留值永远不被读。
4. **可复现判据**：若哪天出现「把含 `_rl`/`Rz` 的 Mc 传给 0x100029b60 或不设 x2 的 `bl 0x100976f64`」的站点，那就是真 bug 候选（需要显式 `x2` 缓冲）。本轮全镜像扫描：**没有**。

