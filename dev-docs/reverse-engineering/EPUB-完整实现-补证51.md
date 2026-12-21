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
| 4 | `0x10040fc44` 334 条 → Ma 级完整表 | 334 条 = **53 个 `bl`** + 281 条非 `bl`；本报告给**逐条 334 行标注表**（§六 附录 A）+ **17 层类型链**（§2.4.3）（从内到外：`Text` → `_EnvironmentKeyWritingModifier<Int?>` → `_PaddingLayout` → `_FlexFrameLayout` → `_OffsetEffect` → `_AllowsHitTestingModifier` / `HStack<TupleView<(Text, Spacer)>>` → `_BackgroundModifier<GeometryReader<…>>` → `ScrollView<…>` → `_FrameLayout` → `_PreferenceActionModifier<ReaderCatalogContentHeightKey>` → `LazyVStack` → `ScrollViewReader<some#2>` → `_ConditionalContent` → `TupleView` → `VStack` → `_PaddingLayout` / `_InsettableBackgroundShapeModifier<Color, RoundedRectangle>` → `some#3(accessibilityElement)` → `ModifiedContent<…, AccessibilityAttachmentModifier>`）。5 条 `0x10002610c` 缓存式 metadata 记录全部解名（含先前「未定名」的两条：`0x10098aba0` = `HStack<TupleView<(Text, Spacer)>>`、`0x10097f7e0` = `_InsettableBackgroundShapeModifier<Color, RoundedRectangle>`） | §2.4：`r425a_fc44_ann.txt`（334 行，`r408a_fn.py` 注解）+ `r425a_map.py` 逐条标注 + `r414b_opaque.show_sym` 解 5 条 mangled 记录 |
| 5 | `0x10040f844` 语义 | **它是「缓存式 `swift_getWitnessTable` 访问器」链条的中间一节**：返回 `ModifiedContent<T2, _OffsetEffect> : View` 的见证表（`T2` = 记录 `0x10098e920` 指向的 symbolic mangled 名），二次实参 = 递归子访问器 `0x10040f8bc` 返回的 `ModifiedContent<T3, _FlexFrameLayout> : View`，末实参固定 = GOT `0x100b1ad00` `_OffsetEffect: ViewModifier` 的 `WP`；结果 `stlr` 进缓存槽 `0x100b7e8b0`。**它不是「取实参的纯函数」，而是带缓存、带递归子链的 witness 求值器**；它的返回值在 `0x10040f7cc` 里被当作 `args[0]`（`some: View` 见证）再叠 `_AllowsHitTestingModifier` | §2.5：`r408a_fn.py` 读 `0x10040f844..0x10040f934`（含 `0x10040f8bc`）+ `0x10028a6f0` + `0x1000b79c8`（下一节链） |

> 一句话：**`w0=0xff` 是「阻塞式 Abstract 请求」（不是「请求完整」）；`0x100029b60` 的 x2 残留是 IRGen 对非条件一致性发的 `undef`（runtime 不读）+ 寄存器约定共同造成，无正确性风险；全镜像 635 个 conformance2 站点 w2 全是 1，没有 w2=0；`0x10040fc44` 334 条逐条落到 17 层类型链与 53 个 callee；`0x10040f844` 是 `ModifiedContent<…, _OffsetEffect>:View` 的缓存式 witness 访问器（链内第 4 层），不是纯取实参函数。**

---

## 二、证据链

> 阅读顺序说明：本轮小节按迭代追加落盘，文件里 §2.5 出现在 §2.4 之前；**编号与内容的对应关系不变**（§2.4 = 条目 4 的 334 条映射，§2.5 = 条目 5 的 `0x10040f844`）。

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


### 2.3 条目 3：全镜像 `swift_getOpaqueTypeConformance2` 站点与 w2 分布

#### 2.3.1 扫描口径（`r425a_conf2.py`）

- 目标 stub：`0x100976ed4`。`r368_stubmap.json` 唯一一条 `['_swift_getOpaqueTypeConformance2', '0x100b1daf0']`；`r358_binds.json` 里 `0x100b1daf0` 也只有这一条 bind（`['_swift_getOpaqueTypeConformance2', 0]`）。**没有第二个同符号 stub，也没有别名 stub。**
- 站点的两种形态：**`bl 0x100976ed4`（546 处）+ 尾调 `b 0x100976ed4`（89 处）= 635 处**。`b` 形态是「get_witness_table 访问器 thunk」的尾调（`\xff\x09` 记录指向的那类，见补证49/50 §2.3）。
- 间接调用检查：`adrp_index.txt` 里对 `0x100b1daf0` 的 `adrp` 引用 **0 命中**，`full.asm` 里 `0x100b1daf0` 无 `adrp+ldr` 配对（rg 命中的 `daf0` 全是别的地址碰巧包含该子串）⇒ **不存在绕过 stub 的 `blr` 站点**。
- w2 读取：对每个站点回溯前 7 条指令，取**最后一次写 w2/x2** 的指令，按 `mov w2,#imm` / 载入 / 其它 分类。

#### 2.3.2 结果：635/635 `mov w2, #0x1`，w2=0 站点 0 个

```
total sites: 635  (bl=546, b=89)
kind totals: {'immN': 635}
  immN   imm=0x1    count=635  e.g. 0x1000260b0, 0x100031f78, 0x1000322d0, 0x100032658
非 immN 站点窗口: （空）
```
- 分类只有一档：`kind=immN, imm=0x1`，**635 处全部**；`imm0`（w2=0）**0 处**；`load`（从内存载 w2）0 处；`reg`（从别的寄存器搬）0 处；`none`（不写 w2，继承）0 处。
- 站点分布在 **345 个互异函数**里（`r176_fstarts.json` 二分），平均 ~1.8 站点/函数。
- 抽样原文（每例：紧邻的 `mov w2,#0x1` 与站点）：

```
—— 典型 `bl` 站点（0x10040fc44 内 S1）——
10040ff34  sub x0, x29, #0x80          ; x0 = args（4 word 实参表）
10040ff38  mov x1, x23                 ; x1 = opaque descriptor（onChange）
10040ff3c  mov w2, #0x1                ; w2 = index 1
10040ff40  bl  0x100976ed4             ; _swift_getOpaqueTypeConformance2(args, desc, 1)

—— 尾调 `b` 站点（0x1000aac38，get_witness_table 访问器）——
1000aac2c  adrp x1, 0x1009d7000
1000aac30  add  x1, x1, #0xe84         ; x1 = args / descriptor（本函数是 \\xff\\x09 thunk）
1000aac34  mov  w2, #0x1
1000aac38  b    0x100976ed4

—— 另一处 `bl` 站点（0x1000260b0）——
1000260a8  mov  x0, sp                 ; args 在栈上
1000260ac  mov  w2, #0x1
1000260b0  bl   0x100976ed4

—— 另一处尾调（0x1000c0290）——
1000c0284  adrp x1, 0x1009d7000
1000c0288  add  x1, x1, #0xf4c
1000c028c  mov  w2, #0x1
1000c0290  b    0x100976ed4
```
（4 例覆盖 `bl` / `b` 两形态、参数在栈上/寄存器两种取法，w2 均为 `#0x1`。）

#### 2.3.3 互补统计：`swift_getOpaqueTypeMetadata2`（stub `0x100976ee0`）的 index（x3）分布

同法扫 `bl/b 0x100976ee0`：**23 个站点（11 个互异宿主），x3 全部 `#0x0`**（`x3 #0x0 = 23`；例：0x100026038、0x1002d1388、0x1002d1404、0x10040ff00、0x10040ff98、0x1004100ec）。

⇒ **两函数的 index 分工在全镜像范围内 100% 稳定**：

| 函数 | 站点数 | index 实参 | 取值分布 |
|---|---|---|---|
| `swift_getOpaqueTypeMetadata2` | 23 | `x3`（第 4 参） | 全 0 |
| `swift_getOpaqueTypeConformance2` | 635 | `w2`（第 3 参） | 全 1 |

#### 2.3.4 结论（条目 3）

1. **全镜像 635 个 `swift_getOpaqueTypeConformance2` 站点，`w2` 一律 `#0x1`；`w2=0` 站点 0 个。**
2. 补证49 §四-6 的遗留（「待扫全镜像是否有 w2=0」）**闭合**：无。
3. 与 ABI 读法一致：`swift_getOpaqueTypeConformance2(args, descriptor, index)` 内部走 `swift_getOpaqueTypeMetadataImpl(..., index)` → `descriptor->getUnderlyingTypeArgument(index)`（`/tmp/rt_dl/MetadataLookup.cpp:3071-3097`），descriptor 尾部两段布局（补证49 §2.2：段 0 = 每个泛参的 underlying-type mangled 名，段 1 = 每条「需见证表」requirement 的 witness-table ref）⇒ metadata2 取段 0（index 0），conformance2 取段 1（index 1）。全镜像的 0/1 分布**逐位印证**这个两段布局。
4. 同一结论的旁证：`swift_getOpaqueTypeConformanceImpl` 里 `swift_getOpaqueTypeMetadataImpl(MetadataRequest(MetadataState::Complete), arguments, descriptor, index)`（`/tmp/rt_dl/MetadataLookup.cpp:3114-3121`）；即 conformance 路径恒请求 Complete 状态（与 §2.1 的「0xff=Abstract」在 metadata2 处无关）。


### 2.5 条目 5：`0x10040f844` 的语义

#### 2.5.1 本体 30 条原文（`full.asm`，vaddr 0x10040f844..0x10040f8b8，`r408a_fn.py` 注解）

```
10040f844:  adrp x8, 0x100b7e000
10040f848:  ldr  x0, [x8, #0x8b0]          ; 0x100b7e8b0 = 本函数的 witness 缓存槽
10040f84c:  cbz  x0, 0x10040f854
10040f850:  ret                            ; 缓存命中 → 直接返回
10040f854:  sub  sp, sp, #0x30
10040f858:  stp  x20, x19, [sp, #0x10]
10040f85c:  stp  x29, x30, [sp, #0x20]
10040f860:  add  x29, sp, #0x20
10040f864:  adrp x0, 0x100b7e000
10040f868:  add  x0, x0, #0x8b8           ; x0 = 0x100b7e8b8 = metadata 缓存槽
10040f86c:  adrp x1, 0x10098e000
10040f870:  add  x1, x1, #0x920           ; x1 = 0x10098e920 = mangled 名记录
10040f874:  bl   0x10002610c              ; x0 = metadata T2 = 缓存式 swift_getTypeByMangledNameInContextInMetadataState2(0xff, rec 0x10098e920)
10040f878:  mov  x19, x0                  ; x19 = T2 metadata
10040f87c:  bl   0x10040f8bc              ; x0 = 子访问器：ModifiedContent<T3, _FlexFrameLayout>:View 见证
10040f880:  adrp x8, 0x100b1a000
10040f884:  ldr  x8, [x8, #0xd00]         ; x8 = *(0x100b1ad00) = _$s7SwiftUI13_OffsetEffectVAA12ViewModifierAAWP
10040f888:  stp  x0, x8, [sp]             ; args = [子见证, _OffsetEffect: ViewModifier WP]
10040f88c:  adrp x0, 0x100b1a000
10040f890:  ldr  x0, [x0, #0xee0]         ; x0 = *(0x100b1aee0) = _$s7SwiftUI15ModifiedContentVyxq_GAA4ViewA2aERzAA0E8ModifierR_rlMc
10040f894:  mov  x2, sp                   ; x2 = args 缓冲
10040f898:  mov  x1, x19                  ; x1 = T2 metadata
10040f89c:  bl   0x100976f64              ; _swift_getWitnessTable(ModifiedContent:View Mc, T2, args)
10040f8a0:  adrp x8, 0x100b7e000
10040f8a4:  add  x8, x8, #0x8b0
10040f8a8:  stlr x0, [x8]                 ; 写回缓存槽 0x100b7e8b0
10040f8ac:  ldp  x29, x30, [sp, #0x20]
10040f8b0:  ldp  x20, x19, [sp, #0x10]
10040f8b4:  add  sp, sp, #0x30
10040f8b8:  ret
```
**判决：`0x10040f844` 是「缓存式 `swift_getWitnessTable` 访问器」（懒求值 + `stlr` 回填），返回值 = `ModifiedContent<T2, _OffsetEffect> : View` 的 witnesses 表；它不是「纯取实参」。** 其第二个实参来自**递归子访问器 `0x10040f8bc`**（同型），末实参是固定 GOT 常量 `_OffsetEffect: ViewModifier` 的 WP。

#### 2.5.2 递归子链（`0x10040f8bc` → `0x10028a6f0` → `0x1000b79c8`）——一条 5 节链

每一节都同型：`metadata = 0x10002610c(槽, 记录)` → `W_子 = 递归子访问器（或最内层 0x100029b60）` → `args=[W_子, 固定WP]` → `swift_getWitnessTable(ModifiedContent:View Mc, metadata, args)` → `stlr` 缓存。逐节原文要点：

**节 A：`0x10040f8bc`（vaddr 0x10040f8bc..0x10040f930，30 条）**
```
10040f8bc  adrp x8,0x100b7e000 ; ldr x0,[x8,#0x8c0]   ; 缓存槽 0x100b7e8c0
10040f8c4  cbz x0, 0x10040f8cc ; ret
10040f8dc  adrp x0,0x100b7e000 ; add x0,x0,#0x8c8     ; metadata 缓存槽 0x100b7e8c8
10040f8e4  adrp x1,0x10098e000 ; add x1,x1,#0x928     ; 记录 0x10098e928
10040f8ec  bl  0x10002610c                            ; T3 metadata
10040f8f4  bl  0x10028a6f0                            ; 子：ModifiedContent<T4, _PaddingLayout>:View 见证
10040f8fc  ldr x8,[x8,#0x20]  ;; GOT 0x100b1b020 _$s7SwiftUI16_FlexFrameLayoutVAA12ViewModifierAAWP
10040f900  stp x0,x8,[sp]                             ; args=[子见证, _FlexFrameLayout: ViewModifier WP]
10040f908  ldr x0,[x0,#0xee0] ;; GOT 0x100b1aee0 ModifiedContent:View Mc
10040f90c  mov x2,sp ; mov x1,x19 ; bl 0x100976f64     ; → ModifiedContent<T3, _FlexFrameLayout>:View
10040f920  stlr x0,[0x100b7e8c0]
```

**节 B：`0x10028a6f0`（0x10028a6f0..0x10028a760，28 条）**
```
10028a6f0  adrp x8,0x100b7e000 ; ldr x0,[x8,#0x8d0]   ; 缓存槽 0x100b7e8d0
10028a710  adrp x0,0x100b77000 ; add x0,x0,#0xb10     ; metadata 槽 0x100b77b10
10028a718  adrp x1,0x100986000 ; add x1,x1,#0xe50     ; 记录 0x100986e50
10028a720  bl  0x10002610c                            ; T4 metadata
10028a728  bl  0x1000b79c8                            ; 子：ModifiedContent<Text, _EnvironmentKeyWritingModifier<Int?>>:View 见证
10028a730  ldr x8,[x8,#0xe48]  ;; GOT 0x100b1ae48 _$s7SwiftUI14_PaddingLayoutVAA12ViewModifierAAWP
10028a734  stp x0,x8,[sp]                             ; args=[子见证, _PaddingLayout: ViewModifier WP]
10028a73c  ldr x0,[x0,#0xee0] ;; ModifiedContent:View Mc
10028a740  mov x2,sp ; mov x1,x19 ; bl 0x100976f64     ; → ModifiedContent<T4, _PaddingLayout>:View
10028a754  stlr x0,[0x100b7e8d0]
```

**节 C：`0x1000b79c8`（0x1000b79c8..0x1000b7a5c，30 条）**——链的最内层，改用 `0x100029b60` 助手
```
1000b79c8  adrp x8,0x100b6f000 ; ldr x0,[x8,#0x900]   ; 缓存槽 0x100b6f900
1000b79e8  adrp x0,0x100b77000 ; add x0,x0,#0xb20     ; metadata 槽 0x100b77b20
1000b79f0  adrp x1,0x10097f000 ; add x1,x1,#0xb20     ; 记录 0x10097fb20
1000b79f8  bl  0x10002610c                            ; x19 = metadata(ModifiedContent<Text, _EnvironmentKeyWritingModifier<Int?>>)
1000b7a00  adrp x0,0x100b6f000 ; add x0,x0,#0x910     ; 槽 0x100b6f910
1000b7a08  adrp x1,0x100b77000 ; add x1,x1,#0xae0     ; metadata 槽 0x100b77ae0
1000b7a10  adrp x2,0x10097c000 ; add x2,x2,#0x8d0     ; 记录 0x10097c8d0
1000b7a18  adrp x3,0x100b1b000 ; ldr x3,[x3,#0x7d8]   ; _$s7SwiftUI30_EnvironmentKeyWritingModifierVyxGAA04ViewF0AAMc
1000b7a20  bl  0x100029b60                            ; 子见证 = _EnvironmentKeyWritingModifier<Int?>: View 见证（经 §2.2 的助手）
1000b7a28  ldr x8,[x8,#0xa60]  ;; GOT 0x100b1ba60 _$s7SwiftUI4TextVAA4ViewAAWP   ; Text: View 见证
1000b7a2c  stp x8,x0,[sp]                             ; args=[Text:View WP, _EnvKW<Int?>:View 见证]
1000b7a34  ldr x0,[x0,#0xee0] ;; ModifiedContent:View Mc
1000b7a40  bl  0x100976f64                            ; → ModifiedContent<Text, _EnvironmentKeyWritingModifier<Int?>>:View
1000b7a4c  stlr x0,[0x100b6f900]
```

#### 2.5.3 五条 mangled 记录逐条解码（`r414b_opaque.show_sym`；`\x02` = 间接符号引用 → GOT 槽 → `r358_binds.json` 的 `…Mn` 名义类型描述符）

| 记录地址 | 长度 | token 序列（`\x02`=符号引用，其余 ascii） | 还原类型 | 谁用 |
|---|---|---|---|---|
| `0x10097c8d0` | 11 | `\x02`_EnvironmentKeyWritingModifier `y Si Sg G` | `_EnvironmentKeyWritingModifier<Int?>`（`Si` = Swift.Int，`Sg` = Optional 后缀） | 节 C 的 `0x100029b60` x2 |
| `0x10097fb20` | 23 | `\x02`ModifiedContent `y` `\x02`Text `\x02`EnvKW `ySiSgG G` | `ModifiedContent<Text, _EnvironmentKeyWritingModifier<Int?>>` | 节 C 的 `0x10002610c` |
| `0x100986e50` | 32 | `\x02`MC `y AA y` `\x02`Text `\x02`EnvKW `ySiSgG G` `\x02`PaddingLayout `G` | `ModifiedContent<ModifiedContent<Text, _EnvironmentKeyWritingModifier<Int?>>, _PaddingLayout>`（`AA` = substitution #0 = 首个 nominal `ModifiedContent`，见 `r393a_mangling.rst:1242-1243`） | 节 B 的 `0x10002610c` |
| `0x10098e928` | 41 | `\x02`MC `y AA y AA y` `\x02`Text `\x02`EnvKW `ySiSgG G` `\x02`PaddingLayout `G` `\x02`FlexFrameLayout `G` | `ModifiedContent<…, _FlexFrameLayout>`（在上一行外再叠一层） | 节 A 的 `0x10002610c` |
| `0x10098e920` | 50 | `\x02`MC `y AA y AA y AA y` `\x02`Text … `G` `\x02`OffsetEffect `G` | `ModifiedContent<…, _OffsetEffect>`（再叠一层） | **本条目主角 `0x10040f844` 的 `0x10002610c`** |
| `0x10098e918` | 59 | `\x02`MC `y AA y AA y AA y AA y` `\x02`Text … `G` `\x02`AllowsHitTestingModifier `G` | `ModifiedContent<…, _AllowsHitTestingModifier>`（最外一层） | `0x10040f7cc` 的 `0x10002610c`（本函数调用者） |

（每条记录的 `lo32` = 相对偏移、`hi32` = 串长：`0x10098e920` → `lo=986458(0xf0d5a)`、`hi=50` → `0x10098e920+0xf0d5a = 0x100a7f67a`；`0x10098e918` → `0x100a79932`（59）——后者正是 descriptor `0x1009dbda4` 的 `undArg0`（补证50 §2.4.3 注），因此**该模块级 `some View` 的底层类型就是这 5 层 `ModifiedContent` 栈**。）

#### 2.5.4 `0x10040f844` 的调用者与返回值用途（`0x10040f7c8`/`0x10040f7cc`）

```
10040f7c8:  b    0x10040f7cc                      ; 4 字节跳板（descriptor 0x1009dbda4 的 undArg1 → 记录 0x100a7f6fa → 本地址）
10040f7cc:  adrp x8,0x100b7e000 ; ldr x0,[x8,#0x8a0]   ; 缓存槽 0x100b7e8a0
10040f7d4:  cbz  x0, 0x10040f7dc ; ret
10040f7ec:  adrp x0,0x100b7e000 ; add x0,x0,#0x8a8     ; metadata 槽 0x100b7e8a8
10040f7f4:  adrp x1,0x10098e000 ; add x1,x1,#0x918     ; 记录 0x10098e918（5 层栈）
10040f7fc:  bl   0x10002610c                           ; x0 = T1 metadata
10040f800:  mov  x19, x0
10040f804:  bl   0x10040f844                           ; ← 条目 5 主角：ModifiedContent<…, _OffsetEffect>:View 见证
10040f808:  adrp x8,0x100b1b000
10040f80c:  ldr  x8, [x8, #0x6a8]  ;; GOT 0x100b1b6a8 _$s7SwiftUI25_AllowsHitTestingModifierVAA04ViewF0AAWP
10040f810:  stp  x0, x8, [sp]                          ; args=[0x10040f844 的返回, _AllowsHitTestingModifier WP]
10040f814:  adrp x0,0x100b1a000
10040f818:  ldr  x0, [x0, #0xee0]  ;; ModifiedContent:View Mc
10040f81c:  mov  x2, sp
10040f820:  mov  x1, x19
10040f824:  bl   0x100976f64                           ; → ModifiedContent<T1, _AllowsHitTestingModifier>:View（= 该 opaque 的 View 见证）
10040f830:  stlr x0, [0x100b7e8a0]
```
⇒ **`0x10040f844` 的返回值正是 `0x10040f7cc` 的 `args[0]`（`some: View` 见证）**，与补证50 §2.4.3 的「注」里那句「`0x10040f844`（它返回的那个实参）的语义未读体」对上：它是**上一层 `ModifiedContent` 的 View 见证**，整条链给出的是 `.allowsHitTesting(…)` 包住 `.offset(…)` 包住 `.frame(…)` 包住 `.padding(…)` 包住 `.foregroundColor/…( _EnvironmentKeyWritingModifier<Int?> )` 包住 `Text` 的类型见证。

#### 2.5.5 结论（条目 5）

1. `0x10040f844` = **缓存式 witness-table 访问器**（不是纯取值函数）：`if (*0x100b7e8b0) return *0x100b7e8b0;` 否则算 `swift_getWitnessTable(ModifiedContent:View Mc, T2, [子见证, _OffsetEffect:ViewModifier WP])` 并 `stlr` 回填。
2. 它返回的「那个实参」= **`ModifiedContent<ModifiedContent<ModifiedContent<ModifiedContent<Text, _EnvironmentKeyWritingModifier<Int?>>, _PaddingLayout>, _FlexFrameLayout>, _OffsetEffect> : View` 的 witness 表**，被 `0x10040f7cc` 当 `args[0]` 用。
3. 它属于一条 **5 节同型链**：`0x10040f844` → `0x10040f8bc` → `0x10028a6f0` → `0x1000b79c8` →（`0x100029b60` 助手，见 §2.2）。这条链的 6 条 `0x10002610c` 记录 + 5 个 modifier 常量（`_OffsetEffect` / `_FlexFrameLayout` / `_PaddingLayout` / `_EnvironmentKeyWritingModifier` / `_AllowsHitTestingModifier`）全部解出。
4. 这条链与 descriptor `0x1009dbda4` 的 `undArg0`（0x100a79932，59 B 的 5 层 `ModifiedContent` 名）**完全同型** ⇒ 模块级 `some View` 的 underlying type 就是这个 5 层栈（补证50 §2.3.2 对 `0x10041017c` 的「287 字节巨型名」是另一个 opaque 的描述，两者不冲突）。


### 2.4 条目 4：`0x10040fc44` 全部 334 条 → Ma 级类型链完整表

#### 2.4.1 规模与分解

- 区间：`0x10040fc44..0x10041017c`（`r176_fstarts.json`：本 fstart 到下一 fstart），size **0x538**，**334 条**，`ret` 1 条（`100410178`），`bl` **53 条**，其余 281 条为 adrp/ldr/mov/stp/movk 等取址/组参/搬值。
- 53 个 `bl` 的分布（`r425a_map.py` 归名，与补证50 §2.3.2 的直方图一致）：`_swift_getWitnessTable` ×16、`ModifiedContent Ma` ×7、`0x10002610c`（缓存式 metadata）×5、`0x100029b60`（缓存式 witness）×3、opaque metadata2 ×3 / conformance2 ×3、`SaMa` ×2、`SqMa` ×1、`IDView/ForEach/LazyVStack/ScrollView/ScrollViewReader/_ConditionalContent/TupleView/VStack/AccessibilityAttachmentModifier` Ma 各 1、`swift_getTupleTypeMetadata2` ×1、`swift_getAssociatedTypeWitness` ×1、`swift_getAssociatedConformanceWitness` ×1、`0x100026200` ×1。
- **入参（key args）4 word 的定名**（与补证47 §2.1 的「key-args 顺序 = `[Item 元数据, Content 元数据, Item:Identifiable 见证表, Content:View 见证表]`」完全一致）：
```
10040fc64  ldp x19, x20, [x0]            ; x19 = args[0] = Item metadata；x20 = args[1] = Content metadata
10040fc68  ldp x23, x26, [x0, #0x10]     ; x23 = args[2] = Item: Identifiable 见证；x26 = args[3] = Content: View 见证
```
  佐证：`x19` 被送进 `_$sSaMa`（`Array` 的元素 md）、`x23` 被送进 `swift_getAssociatedTypeWitness` 的 witnessTable 形参、`x20` 被当作 `IDView` Ma 的 Content md、`x26` 被当作 `IDView` Ma 的第 3 实参（Content 的一致性见证）。

#### 2.4.2 53 个 `bl` 全表（callee 名 + 实参 + 所属层）

| # | 站点 | callee | 关键实参 / 结果 | 层（对应哪个类型） |
|---|---|---|---|---|
| 1 | 0x10040fc7c | `0x10002610c`（缓存式 metadata） | 槽 0x100b7dee0、记录 **0x10098aba0** → 存 `[sp]` | **L0a** `M_A = HStack<TupleView<(Text, Spacer)>>`（tuple 第 1 元素，左栏） |
| 2 | 0x10040fc94 | `0x10002610c` | 槽 0x100b7dee8、记录 **0x10098e0a0** → x21 | **L0a** `M_B = ModifiedContent<ModifiedContent<Text, _FlexFrameLayout>, _PaddingLayout>`（`_ConditionalContent` 的第 1 支，占位文本） |
| 3 | 0x10040fca4 | `_$sSaMa` | x1 = x19（Item md）→ x24 | **L0a** `Array<Item>` md |
| 4 | 0x10040fccc | `_swift_getAssociatedTypeWitness` | w0=0xff, x1=x23(Item:Identif WT), x2=x19(Item md), x3=GOT 0x100b1d158 `_$ss12IdentifiableTL`, x4=GOT 0x100b1c4d8 `_$s2IDs12IdentifiablePTl` → x22 | **L0b** `Item.ID` 关联类型 witness |
| 5 | 0x10040fcec | `_swift_getAssociatedConformanceWitness` | x0=x23, x1=x19, x2=x22(ID), x3=x25, x4=GOT 0x100b1d140 `_$ss12IdentifiableP2IDAB_SHTn` → x0/x23 | **L0b** `Item.ID: Hashable` 见证 |
| 6 | 0x10040fd04 | `_$s7SwiftUI6IDViewVMa` | args=[x20 Content md, x22 Item.ID, x26 Content:View WT, x0 ID:Hashable WT] → x19 | **L1** `IDView<Content, Item.ID>` md |
| 7 | 0x10040fd18 | `_swift_getWitnessTable` | x0=GOT 0x100b1cb68 `_$sSayxGSksMc`（Array: RandomAccessCollection）, x1=x24 | **L1w** `Array<Item>: RandomAccessCollection` 见证 |
| 8 | 0x10040fd30 | `_$s7SwiftUI7ForEachVMa` | args=[x24 Array<Item>, x22 Item.ID, x19 IDView md, x0 RAC WT, x23 ID:Hashable WT] → x24 | **L2** `ForEach<Array<Item>, Item.ID, IDView<Content, Item.ID>>` md |
| 9 | 0x10040fd44 | `_swift_getWitnessTable` | x0=GOT 0x100b1c0d0 `_$s7SwiftUI6IDViewVyxq_GAA4ViewAAMc`, x1=x19 → 存 `[sp,#0x88]` | **L2w** `IDView: View` 见证（ForEach:View 条件一致性的实参） |
| 10 | 0x10040fd5c | `_swift_getWitnessTable` | x0=GOT 0x100b1c230 `_$s7SwiftUI7ForEachVyxq_q0_GAA4ViewA2aER0_rlMc`（条件）, x1=x24, x2=sp+0x88 | **L2w** `ForEach<...>: View` 见证 |
| 11 | 0x10040fd6c | `_$s7SwiftUI10LazyVStackVMa` | x1=x24(ForEach md), x2=WT → x19 | **L3** `LazyVStack<ForEach<...>>` md |
| 12 | 0x10040fd8c | `0x10002610c` | 槽 0x100b7dfb0、记录 **0x10098e110** → x0 | **L4** `_BackgroundModifier<GeometryReader<ModifiedContent<Color, _PreferenceWritingModifier<ReaderCatalogContentHeightKey>>>>` md |
| 13 | 0x10040fd9c | `_$s7SwiftUI15ModifiedContentVMa` | x1=x19(LazyVStack md), x2=#12 结果 → x26 | **L4** `ModifiedContent<LazyVStack<...>, _BackgroundModifier<...>>` md |
| 14 | 0x10040fdb0 | `_swift_getWitnessTable` | x0=GOT 0x100b1a998 `_$s7SwiftUI10LazyVStackVyxGAA4ViewAAMc`, x1=x19 → x19 | **L4** `LazyVStack: View` 见证 |
| 15 | 0x10040fdd0 | `0x100029b60` | slot 0x100b7dfb8, x1=0x100b7dfb0, x2=0x10098e110, x3=GOT 0x100b1b390 `_$s7SwiftUI19_BackgroundModifierVyxGAA04ViewD0AAMc` → x0 | **L4** `_BackgroundModifier<...>: View` 见证（缓存式助手，§2.2） |
| 16 | 0x10040fdec | `_swift_getWitnessTable` | x0=GOT 0x100b1aee0 `ModifiedContent:View` Mc（条件）, x1=x26, x2=sp+0x78=[#14, #15] | **L4** `ModifiedContent<LazyVStack<...>, _BackgroundModifier<...>>: View` 见证 |
| 17 | 0x10040fdfc | `_$s7SwiftUI10ScrollViewVMa` | x1=x26(md), x2=#16 结果 → x26 | **L5** `ScrollView<ModifiedContent<LazyVStack<...>, _BackgroundModifier<...>>>` md |
| 18 | 0x10040fe14 | `_$s7SwiftUI15ModifiedContentVMa` | x1=x26(ScrollView md), x2=GOT 0x100b1abe0 `_$s7SwiftUI12_FrameLayoutVN` → x27 | **L6** `ModifiedContent<ScrollView<...>, _FrameLayout>` md |
| 19 | 0x10040fe34 | `0x10002610c` | 槽 0x100b7dfc0、记录 **0x10098e118** → x0 | **L6** `_PreferenceActionModifier<ReaderCatalogContentHeightKey>` md |
| 20 | 0x10040fe44 | `_$s7SwiftUI15ModifiedContentVMa` | x1=x27, x2=#19 结果 → x24 | **L6** `ModifiedContent<ModifiedContent<ScrollView<...>, _FrameLayout>, _PreferenceActionModifier<ReaderCatalogContentHeightKey>>` md |
| 21 | 0x10040fe54 | `_$sSaMa` | x1=x22（Item.ID）→ x25 | **L6** `Array<Item.ID>` md |
| 22 | 0x10040fe68 | `_swift_getWitnessTable` | x0=GOT 0x100b1a9f0 `_$s7SwiftUI10ScrollViewVyxGAA0D0AAMc`, x1=x26 | **L6w** `ScrollView: View` 见证 |
| 23 | 0x10040fe84 | `_swift_getWitnessTable` | x0=GOT 0x100b1aee0（条件）, x1=x27, x2=sp+0x68=[#22, GOT 0x100b1abd0 `_$s7SwiftUI12_FrameLayoutVAA12ViewModifierAAWP`] → x26 | **L6w** `ModifiedContent<ScrollView<...>, _FrameLayout>: View` 见证 |
| 24 | 0x10040fea4 | `0x100029b60` | slot 0x100b7dfc8, x1=0x100b7dfc0, x2=0x10098e118, x3=GOT 0x100b1b6f8 `_$s7SwiftUI25_PreferenceActionModifierVyxGAA04ViewE0AAMc` → x0 | **L6w** `_PreferenceActionModifier<...>: View` 见证 |
| 25 | 0x10040feb8 | `_swift_getWitnessTable` | x0=GOT 0x100b1aee0（条件）, x1=x24, x2=sp+0x58=[#23, #24] → x20 | **L6w** `ModifiedContent<..., _PreferenceActionModifier<...>>: View` 见证 |
| 26 | 0x10040fed8 | `_swift_getWitnessTable` | x0=GOT 0x100b1cb50 `_$sSayxGSQsSQRzlMc`（Array:Equatable 条件）, x1=x25, x2=sp+0x50=[`ldr x28,[x23,#8]`] → x27 | **L6e** `Array<Item.ID>: Equatable` 见证（`x28` = `Item.ID: Hashable` 见证表第 1 requirement 槽 = 基协议 `Equatable` 的见证表，`WitnessTableFirstRequirementOffset=1`） |
| 27 | 0x10040ff00 | `_swift_getOpaqueTypeMetadata2` | w0=0xff, x1=args=[x24,x25,x20,x27], x2=x23=GOT 0x100b1bea8 `_$s7SwiftUI4ViewPAAE8onChange2of7initial_…FQOMQ`, x3=0 → x0 | **S1** `some#1`（`View.onChange(of:initial:_:)` 的 opaque）md |
| 28 | 0x10040ff14 | `_$s7SwiftUI15ModifiedContentVMa` | x1=`some#1` md, x2=GOT 0x100b1b6c8 `_$s7SwiftUI25_AppearanceActionModifierVN` → x26 | **S1** `ModifiedContent<some#1, _AppearanceActionModifier>` md |
| 29 | 0x10040ff24 | `_$sSqMa` | x1=x22（Item.ID）→ x22 | **S1e** `Optional<Item.ID>` md |
| 30 | 0x10040ff40 | `_swift_getOpaqueTypeConformance2` | x0=args=[x24,x25,x20,x27], x1=x23, **w2=1** → x0 | **S1** `some#1: View` 见证 |
| 31 | 0x10040ff5c | `_swift_getWitnessTable` | x0=GOT 0x100b1aee0（条件）, x1=x26, x2=sp+0x40=[#30, GOT 0x100b1b6b8 `_$s7SwiftUI25_AppearanceActionModifierVAA04ViewE0AAWP`] → x20 | **S1** `ModifiedContent<some#1, _AppearanceActionModifier>: View` 见证 |
| 32 | 0x10040ff78 | `_swift_getWitnessTable` | x0=GOT 0x100b1d938 `_$sxSgSQsSQRzlMc`（Optional:Equatable 条件）, x1=x22, x2=sp+0x38=[x28] → x24 | **S1e** `Optional<Item.ID>: Equatable` 见证 |
| 33 | 0x10040ff98 | `_swift_getOpaqueTypeMetadata2` | x1=args=[x26,x22,x20,x24], x2=x23, x3=0 → x25 | **S2** `some#2`（同一 `onChange` descriptor 的第 2 次实例化）md |
| 34 | 0x10040ffb4 | `_swift_getOpaqueTypeConformance2` | x0=args（同上 4 word）, x1=x23, **w2=1** → x0 | **S2** `some#2: View` 见证 |
| 35 | 0x10040ffc4 | `_$s7SwiftUI16ScrollViewReaderVMa` | x1=x25(`some#2` md), x2=#34 结果 → x0 | **S2** `ScrollViewReader<some#2>` md |
| 36 | 0x10040ffd4 | `_$s7SwiftUI19_ConditionalContentVMa` | x1=x21(`M_B` md), x2=ScrollViewReader md → x0 | **S2c** `_ConditionalContent<M_B, ScrollViewReader<some#2>>` md |
| 37 | 0x10040ffec | `_swift_getTupleTypeMetadata2` | w0=0xff, x1=`[sp]`(`M_A` md), x2=_ConditionalContent md, x3=0, x4=0 → x0 | **S2c** tuple md `(M_A, _ConditionalContent<…>)` |
| 38 | 0x10040fff8 | `_$s7SwiftUI9TupleViewVMa` | x1=tuple md → x20 | **S2c** `TupleView<(M_A, _ConditionalContent<…>)>` md |
| 39 | 0x10041000c | `_swift_getWitnessTable` | x0=GOT 0x100b1c3c8 `_$s7SwiftUI9TupleViewVyxGAA0D0AAMc`, x1=x20 | **S2t** `TupleView: View` 见证 |
| 40 | 0x10041001c | `_$s7SwiftUI6VStackVMa` | x1=x20, x2=#39 → x21 | **S2t** `VStack<TupleView<…>>` md |
| 41 | 0x100410034 | `_$s7SwiftUI15ModifiedContentVMa` | x1=x21(VStack md), x2=GOT 0x100b1ae58 `_$s7SwiftUI14_PaddingLayoutVN` → x22 | **V1** `ModifiedContent<VStack<…>, _PaddingLayout>` md |
| 42 | 0x100410054 | `0x10002610c` | 槽 0x100b76740、记录 **0x10097f7e0** → x0 | **V1** `_InsettableBackgroundShapeModifier<Color, RoundedRectangle>` md（补证50 记为「未定名」，本轮定名） |
| 43 | 0x100410064 | `_$s7SwiftUI15ModifiedContentVMa` | x1=x22, x2=#42 → x20 | **V1** `ModifiedContent<ModifiedContent<VStack<…>, _PaddingLayout>, _InsettableBackgroundShapeModifier<Color, RoundedRectangle>>` md |
| 44 | 0x100410078 | `_swift_getWitnessTable` | x0=GOT 0x100b1c160 `_$s7SwiftUI6VStackVyxGAA4ViewAAMc`, x1=x21 | **V1** `VStack: View` 见证 |
| 45 | 0x100410094 | `_swift_getWitnessTable` | x0=GOT 0x100b1aee0（条件）, x1=x22, x2=sp+0x28=[#44, GOT 0x100b1ae48 `_$s7SwiftUI14_PaddingLayoutVAA12ViewModifierAAWP`] → x21 | **V1** `ModifiedContent<VStack<…>, _PaddingLayout>: View` 见证 |
| 46 | 0x1004100b4 | `0x100029b60` | slot 0x100b74e00, x1=0x100b76740（metadata 槽）, x2=0x10097f7e0（记录）, x3=GOT 0x100b1b838 `_$s7SwiftUI34_InsettableBackgroundShapeModifierVyxq_GAA04ViewF0AAMc` → x0 | **V2** `_InsettableBackgroundShapeModifier<Color, RoundedRectangle>: View` 见证 |
| 47 | 0x1004100c8 | `_swift_getWitnessTable` | x0=GOT 0x100b1aee0（条件）, x1=x20, x2=sp+0x18=[#45, #46] → x21 | **V2** `ModifiedContent<…, _InsettableBackgroundShapeModifier<…>>: View` 见证 |
| 48 | 0x1004100ec | `_swift_getOpaqueTypeMetadata2` | x1=args=[x20 md, x21 WT]（2 word）, x2=x22=GOT 0x100b1bc68 `_$s7SwiftUI4ViewPAAE20accessibilityElement8childrenQrAA26AccessibilityChildBehaviorV_tFQOMQ`, x3=0 → x23 | **S3** `some#3`（`View.accessibilityElement(children:)` 的 opaque）md |
| 49 | 0x1004100f8 | `_$s7SwiftUI31AccessibilityAttachmentModifierVMa` | w0=0xff（无额外 args，非泛型）→ x0 | **S3** `AccessibilityAttachmentModifier` md |
| 50 | 0x100410110 | `_$s7SwiftUI15ModifiedContentVMa` | x1=`some#3` md, x2=AAM md → x23 | **S3** `ModifiedContent<some#3, AccessibilityAttachmentModifier>` md |
| 51 | 0x100410128 | `_swift_getOpaqueTypeConformance2` | x0=args=[x20,x21], x1=x22, **w2=1** → x20 | **S3** `some#3: View` 见证 |
| 52 | 0x100410144 | `0x100026200` | slot 0x100b6cf30, x1=GOT 0x100b1b7f8 `_$s7SwiftUI31AccessibilityAttachmentModifierVMa`（Ma 函数指针）, x2=GOT 0x100b1b7f0 `_$s7SwiftUI31AccessibilityAttachmentModifierVAA04ViewE0AAMc` → x0 | **S3** `AccessibilityAttachmentModifier: View` 见证（缓存式助手 2） |
| 53 | 0x100410158 | `_swift_getWitnessTable` | x0=GOT 0x100b1aee0（条件）, x1=x23, x2=sp+0x8=[#51, #52] → **x0 = 返回值** | **S3** `ModifiedContent<some#3, AccessibilityAttachmentModifier>: View` 见证表 = 本函数返回的 `get_witness_table` |

#### 2.4.3 层链汇总（由 2.4.2 的数据流串出，17 层）

```
最终见证 = ModifiedContent< some#3 , AccessibilityAttachmentModifier > : View              【层 17】
some#3 = View.accessibilityElement(children:) 的 opaque（underlying，见 2.4.4）           【层 16】
  ModifiedContent< ModifiedContent< VStack< TupleView< ( M_A , _ConditionalContent< M_B ,
      ScrollViewReader< some#2 > > ) > > , _PaddingLayout > ,
      _InsettableBackgroundShapeModifier<Color, RoundedRectangle> >                        【层 15】
  VStack< TupleView<( M_A , _ConditionalContent< M_B, ScrollViewReader<some#2> > )> >      【层 14】
  M_A = HStack<TupleView<(Text, Spacer)>>                                                  【层 13】
  M_B = ModifiedContent<ModifiedContent<Text, _FlexFrameLayout>, _PaddingLayout>           【层 13'】
  _ConditionalContent< M_B , ScrollViewReader<some#2> >                                    【层 12】
  some#2 = View.onChange(of:initial:_:) 的第 2 次实例化（key args = [MC<some#1,AAM> md,
      Optional<Item.ID> md, 其 View 见证, Optional<Item.ID>:Equatable 见证]）               【层 11】
  ScrollViewReader<some#2>                                                                 【层 10】
  ModifiedContent< some#1 , _AppearanceActionModifier >   （some#2 的 underlying 里含）    【层 9】
  some#1 = View.onChange(of:initial:_:) 的第 1 次实例化（key args = [MC<…,_PreferenceAction
      Modifier<…>> md, Array<Item.ID> md, 其 View 见证, Array<Item.ID>:Equatable 见证]）     【层 8】
  ModifiedContent< ModifiedContent< ScrollView< ModifiedContent< LazyVStack<
      ForEach< Array<Item>, Item.ID, IDView<Content, Item.ID> > > ,
      _BackgroundModifier<GeometryReader<ModifiedContent<Color,
      _PreferenceWritingModifier<ReaderCatalogContentHeightKey>>>> > > , _FrameLayout > ,
      _PreferenceActionModifier<ReaderCatalogContentHeightKey> >                           【层 7】
  ScrollView< … >                                                                          【层 6】
  LazyVStack< ForEach< Array<Item>, Item.ID, IDView<Content, Item.ID> > >                  【层 4】
  ForEach< Array<Item>, Item.ID, IDView<Content, Item.ID> >                                【层 3】
  IDView< Content, Item.ID >                                                                【层 2】
  Array<Item> / Array<Item.ID> / Optional<Item.ID> / Item.ID / Item / Content（键参数层）   【层 1】
```
（层号排序按「数据流上先建后用的次序」倒排；层 5 = `_BackgroundModifier<…>`、层 5' = `_PreferenceActionModifier<…>` 等辅助层已在 2.4.2 表逐条给出，不在此省略。）

#### 2.4.4 五条 `0x10002610c` 记录的解（含补证50 未定名的两条）

| 站点 | 记录 | len | 解码 token（`r414b_opaque.show_sym`） | 判定 |
|---|---|---|---|---|
| 0x10040fc7c | 0x10098aba0 → 0x100a557f8 | 28 | `\x02`HStack `y` `\x02`TupleView `y` `\x02`Text `_` `\x02`Spacer `ACtGG` | **`HStack<TupleView<(Text, Spacer)>>`** |
| 0x10040fc94 | 0x10098e0a0 → 0x100a79984 | 26 | `\x02`ModifiedContent `y AA y` `\x02`Text `\x02`FlexFrameLayout `G` `\x02`PaddingLayout `G` | `ModifiedContent<ModifiedContent<Text, _FlexFrameLayout>, _PaddingLayout>` |
| 0x10040fd8c | 0x10098e110 → 0x100a79f14 | 38 | `\x02`_BackgroundModifier `y` `\x02`GeometryReader `y` `\x02`ModifiedContent `y` `\x02`Color `\x02`_PreferenceWritingModifier `y` `\x01`(ReaderCatalogContentHeightKey) `GGGG` | `_BackgroundModifier<GeometryReader<ModifiedContent<Color, _PreferenceWritingModifier<ReaderCatalogContentHeightKey>>>>` |
| 0x10040fe34 | 0x10098e118 → 0x100a79f3c | 12 | `\x02`_PreferenceActionModifier `y` `\x01`(ReaderCatalogContentHeightKey) `G` | `_PreferenceActionModifier<ReaderCatalogContentHeightKey>` |
| 0x100410054 | 0x10097f7e0 → 0x100a0c148 | 17 | `\x02`_InsettableBackgroundShapeModifier `y` `\x02`Color `\x02`RoundedRectangle `G` | **`_InsettableBackgroundShapeModifier<Color, RoundedRectangle>`**（补证50「未定名」→ 闭合） |

注：`\x01` = 直接符号引用（→ 本地 descriptor `0x1009dbd24`，`desc_name` = `ReaderCatalogContentHeightKey`）；`AA` = 替换下标 0（首个 nominal `ModifiedContent`，`r393a_mangling.rst:1242-1243`）；`ACt` 未逐 token 解（`r393a_mangling.rst:795 type ::= type-list 't'` 的元组编码方向，不影响类型判定，见 §四）。


---

## 三、更正

1. **【补证50 §二 2.2 / §四-4「`mov w0, #0xff` = `MetadataRequest`（请求完整 metadata）」→ 作废】**。按 `/tmp/r380/swift_MetadataValues.h:2572-2615` 逐位核对：`0xff` = `state 0xFF = MetadataState::Abstract`（**最弱**，只要求身份）+ `bit8 = 0`（`isBlocking()==true`）。「请求完整 metadata」是 `0x00`（`MetadataState::Complete`）。正确表述：「**阻塞式 Abstract 请求**」。补证50 §2.2 的 6 站点表（index 0/1、descriptor、4/4/2 word 实参）**结论不变**，仅 w0 的语义描述要改。
2. **【补证50 §四-2「`0x10040fc44` 的 334 条未逐条映射」→ 闭合】**：本轮给出 53 个 `bl` 全表（§2.4.2）+ 334 条逐条表（§六 附录 A）+ 17 层类型链（§2.4.3）。
3. **【补证50 §四-4「w0=0xff 位域语义未核」→ 闭合】**：§2.1。
4. **【补证50 §四-3「`0x100029b60` 的 x2 遗留值」→ 闭合】**：§2.2。判决：不是「随手垃圾值」，是 IRGen 对非 normal conformance 发的 `undef`（`GenProto.cpp:1229-1235`），且实际传入的 1127 个 conformance 全为无条件一致性（runtime 不读）。
5. **【补证49 §四-6「全镜像是否有 `swift_getOpaqueTypeConformance2` 的 w2=0 站点」→ 闭合】**：635 站点全 `w2=1`，0 个 w2=0（§2.3）。同时补出 `swift_getOpaqueTypeMetadata2` 的 23 站点全 `x3=0`。
6. **【补证50 §四-6「`0x10040f844` 语义未读体」→ 闭合】**：§2.5。它是**缓存式 witness 访问器**（`ModifiedContent<…, _OffsetEffect>:View`），不是「纯取实参」。
7. **【补证50 §2.2.4 表两处「未定名」→ 定名】**：`0x10098aba0` = `HStack<TupleView<(Text, Spacer)>>`（0x10040fd8c 之外的 0x10040fc7c 记录）；`0x10097f7e0` = `_InsettableBackgroundShapeModifier<Color, RoundedRectangle>`（0x100410054 记录）。⇒ 补证50 第 4 行「`0x10040fd9c` 的 x2 来自 `0x10002610c` 缓存式 metadata（槽 0x100b7dfb0 / 记录 0x10098e110），未定名」也一并定名（见 §2.4.4）。
8. **【补证50 §一 一句话里的「`0x10040fc44`：… 5 条 `0x10002610c`」计数复核 = 正确】**；本轮把 5 条记录全部解名。
9. **【口径补充（非更正）】**：补证47 §2.1 已确立的 key-args 顺序（`[Item 元数据, Content 元数据, Item:Identifiable 见证表, Content:View 见证表]`）在本函数 `ldp x19,x20,[x0] / ldp x23,x26,[x0,#0x10]` 上再次被印证，本轮不更改。

---

## 四、未证实 / 待验证

1. **SwiftUI 侧 3 个 opaque descriptor 的字节**（GOT `0x100b1bea8` / `0x100b1bc68` 绑定的 `…FQOMQ` 符号）：在 SwiftUI framework 里，静态只能读 GOT 绑定名，读不到 `NumParams/NumRequirements/NumKeyArguments`。本轮仍以「调用点实参个数（4/4/2 word）+ `GenMeta.cpp:2549-2561` 的 `ksf = nParams + nWitnessTables`」为替代论据。**下一步**：lldb 在 `0x10040ff00` 断下 `p/x *(unsigned long*)$x2`、`x/8gx $x2`，或 `image lookup -s <符号>`。
2. **`IDView` 的泛型约束到底是 `Content: View` 还是 `Content: Identifiable`**：本函数里 `IDView Ma` 第 3 实参 = key args 第 4 词 `x26`（我们判为 `Content: View` 见证），第 4 实参 = `swift_getAssociatedConformanceWitness` 返回的 `Item.ID: Hashable` 见证。若 IDView 的声明是 `Content: Identifiable`，则第 3 实参名色不符。**推断依据**：`ReaderCatalogList` 的声明是 `Content: View`（补证46 §2.1 的 desc 泛型签名），且 `x26` 只在这一处被用。**待验证**：在 SwiftUI swiftinterface / lldb 里查 `IDView` 的 generic signature。
3. **descriptor `0x1009dbe00` 的 `nP=3 / nR=3 / nK=6` 与本函数只读 4 word 的差异**：补证50 的 `parse_opaque` 读出 3 param、3 requirement、6 key args；本函数入口只读 4 word。可能的解释：另外 2 word 本函数不用（未读），或 descriptor 的 generic param 数组解析口径需要复核。**未证实**；下一步：把 `0x1009dbe00` 的 GenericParamDescriptor 数组（`80 80 80 00`）与 3 条 requirement 的 `param` 字段（`x` / `q_` / `qd__`）逐条对到 `GenMeta.cpp:2448-2561` 的写入顺序。
4. **`\x01`/`\x02` 符号引用串里 `ACt` / `AEt` / `yA2_` 等 substitution 段的逐 token 语义**：本轮只确认了 `AA` = 替换下标 0、`\x02` = 间接符号引用（GOT → `…Mn`）、`\x01` = 直接符号引用（本地 descriptor）。`ACtGG`、`AEtGG_` 这类「替换 + 元组」段未逐字解（`r393a_mangling.rst:795/1242` 给了方向）。**不影响任何类型判定**（类型名由 `\x02` 的 bind 名序列唯一确定）。
5. **`0x10040fec0` 处 `ldr x28, [x23, #8]` 的精确含义**：本轮判为「从 `Item.ID: Hashable` 见证表取第 1 requirement 槽（`WitnessTableFirstRequirementOffset = 1`）= 基协议 `Equatable` 的见证表」，依据是 `Metadata.cpp:6230-6265`（`BaseProtocol` kind 的 witness 槽放见证表指针）与下一步用它作 `Array<Item.ID>: Equatable` 的 instantiation arg。**未 lldb 验证**。
6. **挂起（ldb 域，只列一行）**：① SwiftUI descriptor 字节（见本条 1）；② 闭包上下文内存 dump（补证47 已用 `ctx+0x10..0x28 = 4 个 key args` 的静态证据，缺运行期 dump）；③ 补证50 §四-8「10 个真逻辑宿主的 Swift 视图命名」仍只到形态级。
7. **`0x100029b60` 的 1127 个调用点里是否还有「本地 conformance descriptor（`adrp+add` 到 0x10098xxxx）」带条件要求**：本轮只对 71 个 bind 符号做过正则过滤（0 命中条件一致性）；本地那 36 个站点（`unknown` 14 + `mov` 21 + `got_nobind` 1）**没有逐个读 conformance descriptor 的 flags / conditional requirements**。**未证实**；下一步：对 0x100989158 / 0x10098cfa4 / 0x100989dac 等地址按 `TargetProtocolConformanceDescriptor` 解 `Flags` 与 trailing conditional requirements。
8. **`0x10040fc44` 内 `swift_getWitnessTable` 的 16 个站点里 `x2` 缺失的那 1 处（0x10040fd18、0x10040fed8 有 x2、0x10040fd44 无 x2 等）是否全为无条件一致性**：本轮把 §2.2 的判据外推到本函数（`IDView:View`、`ScrollView:View`、`VStack:View`、`LazyVStack:View`、`TupleView:View`、`ScrollView:View` 等符号均为无 `Rz/_rl` 形），**未逐个用 runtime 校验**。

---

## 五、脚本与产物清单

| 脚本 / 产物 | 用途 | 本轮产出 |
|---|---|---|
| `/tmp/txtr/r425a_conf2.py` | 条目 3：全 `full.asm` 扫 `bl 0x100976ed4` / `b 0x100976ed4` 站点；对每站点回溯 7 条指令取**最后一次写 w2** 的指令并分类（`imm0/immN/load/reg/other/none`）；`--list` 逐站点打印 | §2.3：635 站点（bl 546 + b 89）、`immN=0x1` 635/635、w2=0 站点 0 |
| `/tmp/txtr/r425a_x2.py` | 条目 2：列 `bl 0x100029b60` 全部调用点（1127），回溯 x3 定义（`adrp+ldr GOT` → `r358_binds.json`；`mov x3,xN` 回溯；`adrp+add` 本地地址）；按有无条件一致性标记分类 | §2.2.5：1091 个 GOT-bind 站点（71 个互异 `…Mc`，0 个含 `Rz/_rl`） |
| `/tmp/txtr/r425a_w0ff.py` | 条目 1：全镜像扫 `mov w0, #0xff` / `#255` 站点，向后 1..8 条找第一条 `bl/b` 并归名（349 站点） | §2.1.3 的 349 处分类表（注：该脚本的 ops 匹配有尾随空白 bug，本轮数字由同法内联脚本给出，脚本已保留待修） |
| `/tmp/txtr/r425a_map.py` | 条目 4：读 `r425a_fc44_ann.txt`（`r408a_fn.py` 注解输出），把 334 条逐条打上「层标签 + 角色/被调者」（`CALLEE_SHORT` 表把 22 个 `bl` 目标映射成 Ma/运行时名；`BLOCKS` 表把区间切成 22 个层块） | §六 附录 A 的 334 行表；§2.4.1 的 53 bl 统计 |
| `/tmp/txtr/r425a_fc44_ann.txt` | `r408a_fn.py 0x10040fc44 0x10041017c` 的输出（334 行，含 GOT 绑名注解） | 条目 4 的输入；§2.4.2 / §2.4.3 的原文底稿 |
| `/tmp/txtr/r425a_map.md` | `r425a_map.py` 的 markdown 输出（27,504 B） | §六 附录 A 的源 |
| 内联（未单独落盘，命令已写在正文，可复现） | ① `swift_getOpaqueTypeMetadata2`（`0x100976ee0`）站点 x3 统计（23 站点全 0）；② 1829 个直接 `bl 0x100976f64` 站点的 x2 有无统计（759 no_x2 / 1070 x2_set）；③ `0x10002610c`、`0x100026200`、`0x1000b79c8`、`0x10028a6f0`、`0x10040f8bc`、`0x10040f844`、`0x10040f7c8/7cc` 的读体；④ 5+6 条 mangled 记录的 `r414b_opaque.show_sym` 解码；⑤ `0x1009dbe00` 的 `parse_opaque` 复核（nP=3/nR=3/nK=6） | §2.1.3、§2.2.5、§2.4.4、§2.5 |

**复用未改**：`r423a_asm.py`（`get/idx_of/line_at` + `r407c_asm.idx`）、`r408a_fn.py`（GOT/bind 注解）、`r414b_opaque.py`（`show_sym` / `parse_opaque`）、`r368_stubmap.json`、`r358_binds.json`、`r176_fstarts.json`、`/tmp/r380/swift_MetadataValues.h`、`/tmp/r380/swift_Metadata.h`、`/tmp/irgen_dl/GenProto.cpp`、`/tmp/irgen_dl/MetadataRequest.h`、`/tmp/rt_dl/MetadataLookup.cpp`、`/tmp/rt_dl/Metadata.cpp`、`/tmp/txtr/r393a_mangling.rst`。

**本轮读过的关键源码行**：`/tmp/r380/swift_MetadataValues.h:2499-2513`（`MetadataState`：`Complete=0x00 / NonTransitiveComplete=0x01 / LayoutComplete=0x3F / Abstract=0xFF`）、`:2555-2567`（`isAtLeast`：反向序比较）、`:2572-2615`（`class MetadataRequest`：`State_bit=0 / State_width=8 / NonBlocking_bit=8` + `isBlocking()/isSatisfiedBy`）；`/tmp/irgen_dl/MetadataRequest.h:75-118`（`DynamicMetadataRequest`；`isStaticallyAlwaysSatisfied() = isBlocking() || Abstract`）；`/tmp/irgen_dl/GenProto.cpp:1226-1256`（`emitConditionalConformancesBuffer` 的两种 `UndefValue` 返回）与 `:1290-1300`（`CreateCall(getGetWitnessTableFunctionPointer(), {conformanceDescriptor, *srcMetadataCache, conditionalTables})`）；`/tmp/rt_dl/Metadata.cpp:6447-6491`（`swift_getWitnessTable`）、`:6298-6395`（`instantiateWitnessTable` 读 `instantiationArgs` 的唯一位置）、`:6085-6112`（`doesNotRequireInstantiation`）；`/tmp/rt_dl/MetadataLookup.cpp:3071-3100`（`swift_getOpaqueTypeMetadataImpl` = `swift_getTypeByMangledName(request.getState(), …)`）、`:3114-3131`（`swift_getOpaqueTypeConformanceImpl` 恒用 `MetadataRequest(MetadataState::Complete)`）、`:2651-2775`（`swift_getTypeByMangledNameInContext*` 四变体；`InMetadataState2` 的第 1 参是裸 `size_t metadataState`）；`/tmp/txtr/r393a_mangling.rst:67/116-117/727/771-772/795/1242-1243`。


---

## 六、附录 A：`0x10040fc44` 334 条指令逐条映射表（`r425a_map.py` 生成）

层标签：`P0` 序言 / `L0a` 键参数+两条缓存 metadata+Array<Item> Ma / `L0b` Item.ID 关联类型 / `L1` IDView Ma / `L1w` Array<Item>:RAC 见证 / `L2` ForEach Ma / `L2w` 两份见证 / `L3` LazyVStack Ma / `L4` ModifiedContent<LazyVStack,…,_BackgroundModifier<…>> / `L5` ScrollView Ma / `L6` ModifiedContent<…,_FrameLayout>+ModifiedContent<…,_PreferenceActionModifier<…>> Ma / `L6w` 4 份见证 / `L6e` Array<Item.ID>:Equatable 见证 / `S1` some#1(onChange)+ModifiedContent<some#1,_AppearanceActionModifier> / `S1e` Optional<Item.ID>+Equatable 见证 / `S2` some#2(onChange#2)+ScrollViewReader Ma / `S2c` _ConditionalContent+Tuple+TupleView Ma / `S2t` TupleView:View+VStack Ma / `V1` ModifiedContent<…,_PaddingLayout>+ModifiedContent<…,_InsettableBackgroundShapeModifier<…>> Ma / `V2` _InsettableBackgroundShapeModifier:View+MC:View 见证 / `S3` some#3(accessibilityElement)+AAM Ma+ModifiedContent<some#3,AAM>+最终见证 / `E` 尾声。

| # | 地址 | 指令 | 层 | 角色 / 被调者 |
|---|---|---|---|---|
| 1 | 10040fc44 | `sub sp, sp, #0x120` | P0 | 开栈帧 0x120 |
| 2 | 10040fc48 | `stp x28, x27, [sp, #0xc0]` | P0 | 保存被调者寄存器 |
| 3 | 10040fc4c | `stp x26, x25, [sp, #0xd0]` | P0 | 保存被调者寄存器 |
| 4 | 10040fc50 | `stp x24, x23, [sp, #0xe0]` | P0 | 保存被调者寄存器 |
| 5 | 10040fc54 | `stp x22, x21, [sp, #0xf0]` | P0 | 保存被调者寄存器 |
| 6 | 10040fc58 | `stp x20, x19, [sp, #0x100]` | P0 | 保存被调者寄存器 |
| 7 | 10040fc5c | `stp x29, x30, [sp, #0x110]` | P0 | 保存 x29/x30 |
| 8 | 10040fc60 | `add x29, sp, #0x110` | P0 | 建帧指针（args 数组基址 = x29-0x80） |
| 9 | 10040fc64 | `ldp x19, x20, [x0]` | P0 | 读 key args[0..1] = Item 元数据 / Content 元数据 |
| 10 | 10040fc68 | `ldp x23, x26, [x0, #0x10]` | P0 | 读 key args[2..3] = Item:Identifiable 见证 / Content:View 见证 |
| 11 | 10040fc6c | `adrp x0, 0x100b7d000` | L0a | 取页基址（0x100b7xxxx 缓存槽） |
| 12 | 10040fc70 | `add x0, x0, #0xee0` | L0a | x0 = 0x100b7dee0（M_A metadata 缓存槽） |
| 13 | 10040fc74 | `adrp x1, 0x10098a000` | L0a | 取页基址（0x10098xxxx 记录） |
| 14 | 10040fc78 | `add x1, x1, #0xba0` | L0a | x1 = 0x10098aba0（记录 `HStack<TupleView<(Text,Spacer)>>`） |
| 15 | 10040fc7c | `bl 0x10002610c` | L0a | **M: 缓存式 metadata** → `M_A` md（存 `[sp]`） |
| 16 | 10040fc80 | `str x0, [sp]` | L0a | 存 M_A md（后面 tuple 第 1 元素） |
| 17 | 10040fc84 | `adrp x0, 0x100b7d000` | L0a | 取页基址 |
| 18 | 10040fc88 | `add x0, x0, #0xee8` | L0a | x0 = 0x100b7dee8（M_B metadata 缓存槽） |
| 19 | 10040fc8c | `adrp x1, 0x10098e000` | L0a | 取页基址 |
| 20 | 10040fc90 | `add x1, x1, #0xa0` | L0a | x1 = 0x10098e0a0（记录 `ModifiedContent<ModifiedContent<Text,_FlexFrameLayout>,_PaddingLayout>`） |
| 21 | 10040fc94 | `bl 0x10002610c` | L0a | **M: 缓存式 metadata** → `M_B` md |
| 22 | 10040fc98 | `mov x21, x0` | L0a | x21 = M_B md |
| 23 | 10040fc9c | `mov w0, #0xff` | L0a | w0 = MetadataRequest 0xff（state=Abstract, blocking） |
| 24 | 10040fca0 | `mov x1, x19` | L0a | x1 = Item md |
| 25 | 10040fca4 | `bl 0x100974fd8` | L0a | **Ma: `_$sSaMa`（Array）** → x24 = `Array<Item>` md |
| 26 | 10040fca8 | `mov x24, x0` | L0a | x24 = Array<Item> md |
| 27 | 10040fcac | `adrp x25, 0x100b1d000` | L0b | 取页基址 |
| 28 | 10040fcb0 | `ldr x25, [x25, #0x158]` | L0b | 载入 GOT 0x100b1d158 = `_$ss12IdentifiableTL`（protocol 侧 requirement/desc） |
| 29 | 10040fcb4 | `adrp x4, 0x100b1c000` | L0b | 取页基址 |
| 30 | 10040fcb8 | `ldr x4, [x4, #0x4d8]` | L0b | 载入 GOT 0x100b1c4d8 = `_$s2IDs12IdentifiablePTl` |
| 31 | 10040fcbc | `mov w0, #0xff` | L0b | w0 = MetadataRequest 0xff |
| 32 | 10040fcc0 | `mov x1, x23` | L0b | x1 = Item:Identifiable 见证 |
| 33 | 10040fcc4 | `mov x2, x19` | L0b | x2 = Item md |
| 34 | 10040fcc8 | `mov x3, x25` | L0b | x3 = `_$ss12IdentifiableTL` |
| 35 | 10040fccc | `bl 0x100976e38` | L0b | **AT: `_swift_getAssociatedTypeWitness`** → x22 = `Item.ID` |
| 36 | 10040fcd0 | `mov x22, x0` | L0b | x22 = Item.ID 的 associated type witness |
| 37 | 10040fcd4 | `adrp x4, 0x100b1d000` | L0b | 取页基址 |
| 38 | 10040fcd8 | `ldr x4, [x4, #0x140]` | L0b | 载入 GOT 0x100b1d140 = `_$ss12IdentifiableP2IDAB_SHTn`（`ID: Hashable` 需求描述符） |
| 39 | 10040fcdc | `mov x0, x23` | L0b | x0 = Item:Identifiable 见证 |
| 40 | 10040fce0 | `mov x1, x19` | L0b | x1 = Item md |
| 41 | 10040fce4 | `mov x2, x22` | L0b | x2 = Item.ID |
| 42 | 10040fce8 | `mov x3, x25` | L0b | x3 = protocol 侧描述 |
| 43 | 10040fcec | `bl 0x100976e2c` | L0b | **AT: `_swift_getAssociatedConformanceWitness`** → `Item.ID: Hashable` 见证 |
| 44 | 10040fcf0 | `mov x23, x0` | L0b | x23 = `Item.ID: Hashable` 见证（覆盖旧 x23） |
| 45 | 10040fcf4 | `stp x20, x22, [x29, #-0x80]` | L1 | args[0]=Content md、args[1]=Item.ID |
| 46 | 10040fcf8 | `stp x26, x0, [x29, #-0x70]` | L1 | args[2]=Content:View 见证、args[3]=ID:Hashable 见证 |
| 47 | 10040fcfc | `sub x1, x29, #0x80` | L1 | x1 = args 指针 |
| 48 | 10040fd00 | `mov w0, #0xff` | L1 | w0 = MetadataRequest 0xff |
| 49 | 10040fd04 | `bl 0x100974150` | L1 | **Ma: `_$s7SwiftUI6IDViewVMa`** → x19 = `IDView<Content, Item.ID>` md |
| 50 | 10040fd08 | `mov x19, x0` | L1 | x19 = IDView md |
| 51 | 10040fd0c | `adrp x0, 0x100b1c000` | L1w | 取页基址 |
| 52 | 10040fd10 | `ldr x0, [x0, #0xb68]` | L1w | 载入 GOT 0x100b1cb68 = `_$sSayxGSksMc`（Array: RandomAccessCollection） |
| 53 | 10040fd14 | `mov x1, x24` | L1w | x1 = Array<Item> md |
| 54 | 10040fd18 | `bl 0x100976f64` | L1w | **W: `_swift_getWitnessTable`** → `Array<Item>: RandomAccessCollection` 见证（x2 未设 = undef，见 §2.2） |
| 55 | 10040fd1c | `stp x24, x22, [x29, #-0x80]` | L2 | ForEach args[0]=Array<Item> md、args[1]=Item.ID |
| 56 | 10040fd20 | `stp x19, x0, [x29, #-0x70]` | L2 | args[2]=IDView md、args[3]=Array:RAC 见证 |
| 57 | 10040fd24 | `stur x23, [x29, #-0x60]` | L2 | args[4]=`Item.ID: Hashable` 见证 |
| 58 | 10040fd28 | `sub x1, x29, #0x80` | L2 | x1 = args 指针 |
| 59 | 10040fd2c | `mov w0, #0xff` | L2 | w0 = MetadataRequest 0xff |
| 60 | 10040fd30 | `bl 0x100974270` | L2 | **Ma: `_$s7SwiftUI7ForEachVMa`** → x24 = `ForEach<Array<Item>, Item.ID, IDView<Content, Item.ID>>` md |
| 61 | 10040fd34 | `mov x24, x0` | L2 | x24 = ForEach md |
| 62 | 10040fd38 | `adrp x0, 0x100b1c000` | L2w | 取页基址 |
| 63 | 10040fd3c | `ldr x0, [x0, #0xd0]` | L2w | 载入 GOT 0x100b1c0d0 = `_$s7SwiftUI6IDViewVyxq_GAA4ViewAAMc` |
| 64 | 10040fd40 | `mov x1, x19` | L2w | x1 = IDView md |
| 65 | 10040fd44 | `bl 0x100976f64` | L2w | **W** → `IDView: View` 见证 |
| 66 | 10040fd48 | `str x0, [sp, #0x88]` | L2w | 存作 ForEach:View 条件一致性的 args[0] |
| 67 | 10040fd4c | `adrp x0, 0x100b1c000` | L2w | 取页基址 |
| 68 | 10040fd50 | `ldr x0, [x0, #0x230]` | L2w | 载入 GOT 0x100b1c230 = `_$s7SwiftUI7ForEachVyxq_q0_GAA4ViewA2aER0_rlMc`（条件一致性：Content: View） |
| 69 | 10040fd54 | `add x2, sp, #0x88` | L2w | x2 = args=[IDView:View 见证] |
| 70 | 10040fd58 | `mov x1, x24` | L2w | x1 = ForEach md |
| 71 | 10040fd5c | `bl 0x100976f64` | L2w | **W** → `ForEach<…>: View` 见证 |
| 72 | 10040fd60 | `mov x2, x0` | L3 | x2 = ForEach:View 见证 |
| 73 | 10040fd64 | `mov w0, #0xff` | L3 | w0 = MetadataRequest 0xff |
| 74 | 10040fd68 | `mov x1, x24` | L3 | x1 = ForEach md |
| 75 | 10040fd6c | `bl 0x100972e24` | L3 | **Ma: `_$s7SwiftUI10LazyVStackVMa`** → x19 = `LazyVStack<ForEach<…>>` md |
| 76 | 10040fd70 | `mov x19, x0` | L3 | x19 = LazyVStack md |
| 77 | 10040fd74 | `adrp x24, 0x100b7d000` | L4 | 取页基址 |
| 78 | 10040fd78 | `add x24, x24, #0xfb0` | L4 | x24 = 0x100b7dfb0（_BackgroundModifier metadata 缓存槽） |
| 79 | 10040fd7c | `adrp x25, 0x10098e000` | L4 | 取页基址 |
| 80 | 10040fd80 | `add x25, x25, #0x110` | L4 | x25 = 0x10098e110（记录 `_BackgroundModifier<GeometryReader<…>>`） |
| 81 | 10040fd84 | `mov x0, x24` | L4 | x0 = metadata 槽 |
| 82 | 10040fd88 | `mov x1, x25` | L4 | x1 = 记录 |
| 83 | 10040fd8c | `bl 0x10002610c` | L4 | **M: 缓存式 metadata** → `_BackgroundModifier<GeometryReader<ModifiedContent<Color,_PreferenceWritingModifier<ReaderCatalogContentHeightKey>>>>` md |
| 84 | 10040fd90 | `mov x2, x0` | L4 | x2 = _BackgroundModifier md（作 ModifiedContent Ma 的 x2） |
| 85 | 10040fd94 | `mov w0, #0xff` | L4 | w0 = MetadataRequest 0xff |
| 86 | 10040fd98 | `mov x1, x19` | L4 | x1 = LazyVStack md |
| 87 | 10040fd9c | `bl 0x100973214` | L4 | **Ma: `ModifiedContent`** → x26 = `ModifiedContent<LazyVStack<…>, _BackgroundModifier<…>>` md |
| 88 | 10040fda0 | `mov x26, x0` | L4 | x26 = ModifiedContent md |
| 89 | 10040fda4 | `adrp x0, 0x100b1a000` | L4 | 取页基址 |
| 90 | 10040fda8 | `ldr x0, [x0, #0x998]` | L4 | 载入 GOT 0x100b1a998 = `_$s7SwiftUI10LazyVStackVyxGAA4ViewAAMc` |
| 91 | 10040fdac | `mov x1, x19` | L4 | x1 = LazyVStack md |
| 92 | 10040fdb0 | `bl 0x100976f64` | L4 | **W** → `LazyVStack: View` 见证（x2 未设 = undef） |
| 93 | 10040fdb4 | `mov x19, x0` | L4 | x19 = LazyVStack:View 见证 |
| 94 | 10040fdb8 | `adrp x0, 0x100b7d000` | L4 | 取页基址 |
| 95 | 10040fdbc | `add x0, x0, #0xfb8` | L4 | x0 = 0x100b7dfb8（_BackgroundModifier witness 缓存槽） |
| 96 | 10040fdc0 | `adrp x3, 0x100b1b000` | L4 | 取页基址 |
| 97 | 10040fdc4 | `ldr x3, [x3, #0x390]` | L4 | 载入 GOT 0x100b1b390 = `_$s7SwiftUI19_BackgroundModifierVyxGAA04ViewD0AAMc` |
| 98 | 10040fdc8 | `mov x1, x24` | L4 | x1 = 0x100b7dfb0（metadata 槽） |
| 99 | 10040fdcc | `mov x2, x25` | L4 | x2 = 0x10098e110（记录） |
| 100 | 10040fdd0 | `bl 0x100029b60` | L4 | **W: 缓存式见证助手 0x100029b60** → `_BackgroundModifier<…>: View` 见证 |
| 101 | 10040fdd4 | `stp x19, x0, [sp, #0x78]` | L4 | args = [LazyVStack:View 见证, _BackgroundModifier:View 见证] |
| 102 | 10040fdd8 | `adrp x19, 0x100b1a000` | L5 | 取页基址 |
| 103 | 10040fddc | `ldr x19, [x19, #0xee0]` | L5 | 载入 GOT 0x100b1aee0 = `_$s7SwiftUI15ModifiedContentVyxq_GAA4ViewA2aERzAA0E8ModifierR_rlMc`（条件一致性） |
| 104 | 10040fde0 | `add x2, sp, #0x78` | L5 | x2 = args 指针 |
| 105 | 10040fde4 | `mov x0, x19` | L5 | x0 = ModifiedContent:View Mc |
| 106 | 10040fde8 | `mov x1, x26` | L5 | x1 = ModifiedContent md |
| 107 | 10040fdec | `bl 0x100976f64` | L5 | **W** → `ModifiedContent<LazyVStack<…>, _BackgroundModifier<…>>: View` 见证 |
| 108 | 10040fdf0 | `mov x2, x0` | L5 | x2 = 该见证（作 ScrollView Ma 的 View 见证） |
| 109 | 10040fdf4 | `mov w0, #0xff` | L5 | w0 = MetadataRequest 0xff |
| 110 | 10040fdf8 | `mov x1, x26` | L5 | x1 = Content md（ModifiedContent md） |
| 111 | 10040fdfc | `bl 0x100972e48` | L5 | **Ma: `ScrollView`** → x26 = `ScrollView<ModifiedContent<LazyVStack<…>, _BackgroundModifier<…>>>` md |
| 112 | 10040fe00 | `mov x26, x0` | L5 | x26 = ScrollView md |
| 113 | 10040fe04 | `adrp x2, 0x100b1a000` | L6 | 取页基址 |
| 114 | 10040fe08 | `ldr x2, [x2, #0xbe0]` | L6 | 载入 GOT 0x100b1abe0 = `_$s7SwiftUI12_FrameLayoutVN`（modifier metadata） |
| 115 | 10040fe0c | `mov w0, #0xff` | L6 | w0 = MetadataRequest 0xff |
| 116 | 10040fe10 | `mov x1, x26` | L6 | x1 = ScrollView md |
| 117 | 10040fe14 | `bl 0x100973214` | L6 | **Ma: `ModifiedContent`** → x27 = `ModifiedContent<ScrollView<…>, _FrameLayout>` md |
| 118 | 10040fe18 | `mov x27, x0` | L6 | x27 = 该 md |
| 119 | 10040fe1c | `adrp x28, 0x100b7d000` | L6 | 取页基址 |
| 120 | 10040fe20 | `add x28, x28, #0xfc0` | L6 | x28 = 0x100b7dfc0（_PreferenceActionModifier metadata 槽） |
| 121 | 10040fe24 | `adrp x20, 0x10098e000` | L6 | 取页基址 |
| 122 | 10040fe28 | `add x20, x20, #0x118` | L6 | x20 = 0x10098e118（记录 `_PreferenceActionModifier<ReaderCatalogContentHeightKey>`） |
| 123 | 10040fe2c | `mov x0, x28` | L6 | x0 = metadata 槽 |
| 124 | 10040fe30 | `mov x1, x20` | L6 | x1 = 记录 |
| 125 | 10040fe34 | `bl 0x10002610c` | L6 | **M: 缓存式 metadata** → `_PreferenceActionModifier<ReaderCatalogContentHeightKey>` md |
| 126 | 10040fe38 | `mov x2, x0` | L6 | x2 = 该 modifier md |
| 127 | 10040fe3c | `mov w0, #0xff` | L6 | w0 = MetadataRequest 0xff |
| 128 | 10040fe40 | `mov x1, x27` | L6 | x1 = 上一层 md |
| 129 | 10040fe44 | `bl 0x100973214` | L6 | **Ma: `ModifiedContent`** → x24 = `ModifiedContent<ModifiedContent<ScrollView<…>,_FrameLayout>, _PreferenceActionModifier<…>>` md |
| 130 | 10040fe48 | `mov x24, x0` | L6 | x24 = 该 md |
| 131 | 10040fe4c | `mov w0, #0xff` | L6w | w0 = MetadataRequest 0xff |
| 132 | 10040fe50 | `mov x1, x22` | L6w | x1 = Item.ID（关联类型 witness） |
| 133 | 10040fe54 | `bl 0x100974fd8` | L6w | **Ma: `_$sSaMa`** → x25 = `Array<Item.ID>` md |
| 134 | 10040fe58 | `mov x25, x0` | L6w | x25 = Array<Item.ID> md |
| 135 | 10040fe5c | `adrp x0, 0x100b1a000` | L6w | 取页基址 |
| 136 | 10040fe60 | `ldr x0, [x0, #0x9f0]` | L6w | 载入 GOT 0x100b1a9f0 = `_$s7SwiftUI10ScrollViewVyxGAA0D0AAMc` |
| 137 | 10040fe64 | `mov x1, x26` | L6w | x1 = ScrollView md |
| 138 | 10040fe68 | `bl 0x100976f64` | L6w | **W** → `ScrollView: View` 见证 |
| 139 | 10040fe6c | `adrp x8, 0x100b1a000` | L6w | 取页基址 |
| 140 | 10040fe70 | `ldr x8, [x8, #0xbd0]` | L6w | 载入 GOT 0x100b1abd0 = `_$s7SwiftUI12_FrameLayoutVAA12ViewModifierAAWP` |
| 141 | 10040fe74 | `stp x0, x8, [sp, #0x68]` | L6w | args = [ScrollView:View, _FrameLayout:ViewModifier WP] |
| 142 | 10040fe78 | `add x2, sp, #0x68` | L6w | x2 = args 指针 |
| 143 | 10040fe7c | `mov x0, x19` | L6w | x0 = ModifiedContent:View Mc |
| 144 | 10040fe80 | `mov x1, x27` | L6w | x1 = ModifiedContent<ScrollView<…>,_FrameLayout> md |
| 145 | 10040fe84 | `bl 0x100976f64` | L6w | **W** → `ModifiedContent<ScrollView<…>, _FrameLayout>: View` 见证 |
| 146 | 10040fe88 | `mov x26, x0` | L6w | x26 = 该见证 |
| 147 | 10040fe8c | `adrp x0, 0x100b7d000` | L6w | 取页基址 |
| 148 | 10040fe90 | `add x0, x0, #0xfc8` | L6w | x0 = 0x100b7dfc8（witness 缓存槽） |
| 149 | 10040fe94 | `adrp x3, 0x100b1b000` | L6w | 取页基址 |
| 150 | 10040fe98 | `ldr x3, [x3, #0x6f8]` | L6w | 载入 GOT 0x100b1b6f8 = `_$s7SwiftUI25_PreferenceActionModifierVyxGAA04ViewE0AAMc` |
| 151 | 10040fe9c | `mov x1, x28` | L6w | x1 = 0x100b7dfc0 |
| 152 | 10040fea0 | `mov x2, x20` | L6w | x2 = 0x10098e118 |
| 153 | 10040fea4 | `bl 0x100029b60` | L6w | **W: 缓存式见证助手** → `_PreferenceActionModifier<…>: View` 见证 |
| 154 | 10040fea8 | `stp x26, x0, [sp, #0x58]` | L6w | args = [内层 View 见证, _PreferenceActionModifier:View 见证] |
| 155 | 10040feac | `add x2, sp, #0x58` | L6w | x2 = args 指针 |
| 156 | 10040feb0 | `mov x0, x19` | L6w | x0 = ModifiedContent:View Mc |
| 157 | 10040feb4 | `mov x1, x24` | L6w | x1 = 外层 md |
| 158 | 10040feb8 | `bl 0x100976f64` | L6w | **W** → `ModifiedContent<…, _PreferenceActionModifier<…>>: View` 见证（x20） |
| 159 | 10040febc | `mov x20, x0` | L6w | x20 = 该见证 |
| 160 | 10040fec0 | `ldr x28, [x23, #0x8]` | L6e | 取 `Item.ID: Hashable` 见证表第 1 requirement 槽 = `Item.ID: Equatable` 见证（`WitnessTableFirstRequirementOffset=1`，基协议槽） |
| 161 | 10040fec4 | `str x28, [sp, #0x50]` | L6e | args = [Item.ID: Equatable 见证] |
| 162 | 10040fec8 | `adrp x0, 0x100b1c000` | L6e | 取页基址 |
| 163 | 10040fecc | `ldr x0, [x0, #0xb50]` | L6e | 载入 GOT 0x100b1cb50 = `_$sSayxGSQsSQRzlMc`（Array: Equatable 条件一致性） |
| 164 | 10040fed0 | `add x2, sp, #0x50` | L6e | x2 = args 指针 |
| 165 | 10040fed4 | `mov x1, x25` | L6e | x1 = Array<Item.ID> md |
| 166 | 10040fed8 | `bl 0x100976f64` | L6e | **W** → `Array<Item.ID>: Equatable` 见证（x27） |
| 167 | 10040fedc | `mov x27, x0` | L6e | x27 = 该见证 |
| 168 | 10040fee0 | `stp x24, x25, [x29, #-0x80]` | S1 | S1 args[0]=x24（MC<…,_PreferenceActionModifier<…>> md）、args[1]=x25（Array<Item.ID> md） |
| 169 | 10040fee4 | `stp x20, x0, [x29, #-0x70]` | S1 | args[2]=x20（其 View 见证）、args[3]=x0=x27（Array<Item.ID>:Equatable 见证） |
| 170 | 10040fee8 | `adrp x23, 0x100b1b000` | S1 | 取页基址 |
| 171 | 10040feec | `ldr x23, [x23, #0xea8]` | S1 | 载入 GOT 0x100b1bea8 = `_$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lFQOMQ`（opaque descriptor） |
| 172 | 10040fef0 | `sub x1, x29, #0x80` | S1 | x1 = args 指针 |
| 173 | 10040fef4 | `mov w0, #0xff` | S1 | w0 = MetadataRequest 0xff |
| 174 | 10040fef8 | `mov x2, x23` | S1 | x2 = descriptor |
| 175 | 10040fefc | `mov x3, #0x0` | S1 | x3 = index 0 |
| 176 | 10040ff00 | `bl 0x100976ee0` | S1 | **OP: `_swift_getOpaqueTypeMetadata2`** → some#1 md |
| 177 | 10040ff04 | `mov x1, x0` | S1 | x1 = some#1 md |
| 178 | 10040ff08 | `adrp x2, 0x100b1b000` | S1 | 取页基址 |
| 179 | 10040ff0c | `ldr x2, [x2, #0x6c8]` | S1 | 载入 GOT 0x100b1b6c8 = `_$s7SwiftUI25_AppearanceActionModifierVN` |
| 180 | 10040ff10 | `mov w0, #0xff` | S1 | w0 = MetadataRequest 0xff |
| 181 | 10040ff14 | `bl 0x100973214` | S1 | **Ma: `ModifiedContent`** → x26 = `ModifiedContent<some#1, _AppearanceActionModifier>` md |
| 182 | 10040ff18 | `mov x26, x0` | S1 | x26 = 该 md |
| 183 | 10040ff1c | `mov w0, #0xff` | S1 | w0 = MetadataRequest 0xff |
| 184 | 10040ff20 | `mov x1, x22` | S1 | x1 = Item.ID |
| 185 | 10040ff24 | `bl 0x10097556c` | S1 | **Ma: `_$sSqMa`（Optional）** → x22 = `Optional<Item.ID>` md |
| 186 | 10040ff28 | `mov x22, x0` | S1 | x22 = Optional<Item.ID> md |
| 187 | 10040ff2c | `stp x24, x25, [x29, #-0x80]` | S1 | conformance2 的 args 重写一遍（同上 4 word，x27 用新值） |
| 188 | 10040ff30 | `stp x20, x27, [x29, #-0x70]` | S1 | args[3] = Array<Item.ID>:Equatable 见证 |
| 189 | 10040ff34 | `sub x0, x29, #0x80` | S1 | x0 = args 指针 |
| 190 | 10040ff38 | `mov x1, x23` | S1 | x1 = descriptor |
| 191 | 10040ff3c | `mov w2, #0x1` | S1 | w2 = index 1 |
| 192 | 10040ff40 | `bl 0x100976ed4` | S1 | **OP: `_swift_getOpaqueTypeConformance2`** → some#1: View 见证 |
| 193 | 10040ff44 | `adrp x8, 0x100b1b000` | S1 | 取页基址 |
| 194 | 10040ff48 | `ldr x8, [x8, #0x6b8]` | S1 | 载入 GOT 0x100b1b6b8 = `_$s7SwiftUI25_AppearanceActionModifierVAA04ViewE0AAWP` |
| 195 | 10040ff4c | `stp x0, x8, [sp, #0x40]` | S1 | args = [some#1:View 见证, _AppearanceActionModifier:ViewModifier WP] |
| 196 | 10040ff50 | `add x2, sp, #0x40` | S1 | x2 = args 指针 |
| 197 | 10040ff54 | `mov x0, x19` | S1 | x0 = ModifiedContent:View Mc |
| 198 | 10040ff58 | `mov x1, x26` | S1 | x1 = ModifiedContent<some#1,_AppearanceActionModifier> md |
| 199 | 10040ff5c | `bl 0x100976f64` | S1 | **W** → `ModifiedContent<some#1, _AppearanceActionModifier>: View` 见证 |
| 200 | 10040ff60 | `mov x20, x0` | S1 | x20 = 该见证 |
| 201 | 10040ff64 | `str x28, [sp, #0x38]` | S1e | args = [Item.ID: Equatable 见证]（复用 x28） |
| 202 | 10040ff68 | `adrp x0, 0x100b1d000` | S1e | 取页基址 |
| 203 | 10040ff6c | `ldr x0, [x0, #0x938]` | S1e | 载入 GOT 0x100b1d938 = `_$sxSgSQsSQRzlMc`（Optional: Equatable 条件一致性） |
| 204 | 10040ff70 | `add x2, sp, #0x38` | S1e | x2 = args 指针（[Item.ID: Equatable 见证]） |
| 205 | 10040ff74 | `mov x1, x22` | S1e | x1 = Optional<Item.ID> md |
| 206 | 10040ff78 | `bl 0x100976f64` | S1e | **W** → `Optional<Item.ID>: Equatable` 见证（x24） |
| 207 | 10040ff7c | `mov x24, x0` | S1e | x24 = 该见证 |
| 208 | 10040ff80 | `stp x26, x22, [x29, #-0x80]` | S2 | S2 args[0]=x26（ModifiedContent<some#1,_AppearanceActionModifier> md）、args[1]=x22（Optional<Item.ID> md） |
| 209 | 10040ff84 | `stp x20, x0, [x29, #-0x70]` | S2 | args[2]=x20（其 View 见证）、args[3]=x0=x24（Optional<Item.ID>:Equatable 见证） |
| 210 | 10040ff88 | `sub x1, x29, #0x80` | S2 | x1 = args 指针 |
| 211 | 10040ff8c | `mov w0, #0xff` | S2 | w0 = MetadataRequest 0xff |
| 212 | 10040ff90 | `mov x2, x23` | S2 | x2 = 同一个 onChange descriptor（未重载） |
| 213 | 10040ff94 | `mov x3, #0x0` | S2 | x3 = index 0 |
| 214 | 10040ff98 | `bl 0x100976ee0` | S2 | **OP: `_swift_getOpaqueTypeMetadata2`** → some#2 md（x25） |
| 215 | 10040ff9c | `mov x25, x0` | S2 | x25 = some#2 md |
| 216 | 10040ffa0 | `stp x26, x22, [x29, #-0x80]` | S2 | conformance2 args 重写（同 4 word，x24 替 x27 位置） |
| 217 | 10040ffa4 | `stp x20, x24, [x29, #-0x70]` | S2 | args[3] = Optional<Item.ID>:Equatable 见证 |
| 218 | 10040ffa8 | `sub x0, x29, #0x80` | S2 | x0 = args 指针 |
| 219 | 10040ffac | `mov x1, x23` | S2 | x1 = descriptor |
| 220 | 10040ffb0 | `mov w2, #0x1` | S2 | w2 = index 1 |
| 221 | 10040ffb4 | `bl 0x100976ed4` | S2 | **OP: `_swift_getOpaqueTypeConformance2`** → some#2: View 见证 |
| 222 | 10040ffb8 | `mov x2, x0` | S2 | x2 = some#2:View 见证（ScrollViewReader Ma 的 x2） |
| 223 | 10040ffbc | `mov w0, #0xff` | S2 | w0 = MetadataRequest 0xff |
| 224 | 10040ffc0 | `mov x1, x25` | S2 | x1 = some#2 md |
| 225 | 10040ffc4 | `bl 0x1009732a4` | S2 | **Ma: `ScrollViewReader`** → `ScrollViewReader<some#2>` md |
| 226 | 10040ffc8 | `mov x2, x0` | S2c | x2 = ScrollViewReader md |
| 227 | 10040ffcc | `mov w0, #0xff` | S2c | w0 = MetadataRequest 0xff |
| 228 | 10040ffd0 | `mov x1, x21` | S2c | x1 = M_B md（`_ConditionalContent` 第 1 支） |
| 229 | 10040ffd4 | `bl 0x100973634` | S2c | **Ma: `_ConditionalContent`** → `_ConditionalContent<M_B, ScrollViewReader<some#2>>` md |
| 230 | 10040ffd8 | `mov x2, x0` | S2c | x2 = _ConditionalContent md（tuple 第 2 元素） |
| 231 | 10040ffdc | `mov w0, #0xff` | S2c | w0 = MetadataRequest 0xff |
| 232 | 10040ffe0 | `ldr x1, [sp]` | S2c | x1 = M_A md（tuple 第 1 元素，取自 `[sp]`） |
| 233 | 10040ffe4 | `mov x3, #0x0` | S2c | x3 = 0（tuple labels = null） |
| 234 | 10040ffe8 | `mov x4, #0x0` | S2c | x4 = 0 |
| 235 | 10040ffec | `bl 0x100976f1c` | S2c | **TUP: `_swift_getTupleTypeMetadata2`** → `(M_A, _ConditionalContent<…>)` md |
| 236 | 10040fff0 | `mov x1, x0` | S2c | x1 = tuple md |
| 237 | 10040fff4 | `mov w0, #0xff` | S2c | w0 = MetadataRequest 0xff |
| 238 | 10040fff8 | `bl 0x1009743e4` | S2c | **Ma: `TupleView`** → `TupleView<(M_A, _ConditionalContent<…>)>` md（x20） |
| 239 | 10040fffc | `mov x20, x0` | S2t | x20 = TupleView md |
| 240 | 100410000 | `adrp x0, 0x100b1c000` | S2t | 取页基址 |
| 241 | 100410004 | `ldr x0, [x0, #0x3c8]` | S2t | 载入 GOT 0x100b1c3c8 = `_$s7SwiftUI9TupleViewVyxGAA0D0AAMc` |
| 242 | 100410008 | `mov x1, x20` | S2t | x1 = TupleView md |
| 243 | 10041000c | `bl 0x100976f64` | S2t | **W** → `TupleView: View` 见证（x2 未设 = undef） |
| 244 | 100410010 | `mov x2, x0` | S2t | x2 = 该见证 |
| 245 | 100410014 | `mov w0, #0xff` | S2t | w0 = MetadataRequest 0xff |
| 246 | 100410018 | `mov x1, x20` | S2t | x1 = TupleView md |
| 247 | 10041001c | `bl 0x1009741bc` | S2t | **Ma: `VStack`** → `VStack<TupleView<…>>` md（x21） |
| 248 | 100410020 | `mov x21, x0` | S2t | x21 = VStack md |
| 249 | 100410024 | `adrp x2, 0x100b1a000` | V1 | 取页基址 |
| 250 | 100410028 | `ldr x2, [x2, #0xe58]` | V1 | 载入 GOT 0x100b1ae58 = `_$s7SwiftUI14_PaddingLayoutVN` |
| 251 | 10041002c | `mov w0, #0xff` | V1 | w0 = MetadataRequest 0xff |
| 252 | 100410030 | `mov x1, x21` | V1 | x1 = VStack md |
| 253 | 100410034 | `bl 0x100973214` | V1 | **Ma: `ModifiedContent`** → `ModifiedContent<VStack<…>, _PaddingLayout>` md（x22） |
| 254 | 100410038 | `mov x22, x0` | V1 | x22 = 该 md |
| 255 | 10041003c | `adrp x23, 0x100b76000` | V1 | 取页基址 |
| 256 | 100410040 | `add x23, x23, #0x740` | V1 | x23 = 0x100b76740（_InsettableBackgroundShapeModifier metadata 槽） |
| 257 | 100410044 | `adrp x24, 0x10097f000` | V1 | 取页基址 |
| 258 | 100410048 | `add x24, x24, #0x7e0` | V1 | x24 = 0x10097f7e0（记录 `_InsettableBackgroundShapeModifier<Color,RoundedRectangle>`） |
| 259 | 10041004c | `mov x0, x23` | V1 | x0 = metadata 槽 |
| 260 | 100410050 | `mov x1, x24` | V1 | x1 = 记录 |
| 261 | 100410054 | `bl 0x10002610c` | V1 | **M: 缓存式 metadata** → `_InsettableBackgroundShapeModifier<Color, RoundedRectangle>` md |
| 262 | 100410058 | `mov x2, x0` | V1 | x2 = 该 modifier md |
| 263 | 10041005c | `mov w0, #0xff` | V1 | w0 = MetadataRequest 0xff |
| 264 | 100410060 | `mov x1, x22` | V1 | x1 = ModifiedContent<VStack<…>,_PaddingLayout> md |
| 265 | 100410064 | `bl 0x100973214` | V1 | **Ma: `ModifiedContent`** → `ModifiedContent<…, _InsettableBackgroundShapeModifier<…>>` md（x20） |
| 266 | 100410068 | `mov x20, x0` | V1 | x20 = 该 md |
| 267 | 10041006c | `adrp x0, 0x100b1c000` | V1 | 取页基址 |
| 268 | 100410070 | `ldr x0, [x0, #0x160]` | V1 | 载入 GOT 0x100b1c160 = `_$s7SwiftUI6VStackVyxGAA4ViewAAMc` |
| 269 | 100410074 | `mov x1, x21` | V1 | x1 = VStack md |
| 270 | 100410078 | `bl 0x100976f64` | V1 | **W** → `VStack: View` 见证（x2 未设 = undef） |
| 271 | 10041007c | `adrp x8, 0x100b1a000` | V1 | 取页基址 |
| 272 | 100410080 | `ldr x8, [x8, #0xe48]` | V1 | 载入 GOT 0x100b1ae48 = `_$s7SwiftUI14_PaddingLayoutVAA12ViewModifierAAWP` |
| 273 | 100410084 | `stp x0, x8, [sp, #0x28]` | V1 | args = [VStack:View 见证, _PaddingLayout:ViewModifier WP] |
| 274 | 100410088 | `add x2, sp, #0x28` | V1 | x2 = args 指针 |
| 275 | 10041008c | `mov x0, x19` | V1 | x0 = ModifiedContent:View Mc |
| 276 | 100410090 | `mov x1, x22` | V1 | x1 = ModifiedContent<VStack<…>,_PaddingLayout> md |
| 277 | 100410094 | `bl 0x100976f64` | V1 | **W** → `ModifiedContent<VStack<…>, _PaddingLayout>: View` 见证（x21） |
| 278 | 100410098 | `mov x21, x0` | V1 | x21 = 该见证 |
| 279 | 10041009c | `adrp x0, 0x100b74000` | V2 | 取页基址 |
| 280 | 1004100a0 | `add x0, x0, #0xe00` | V2 | x0 = 0x100b74e00（_InsettableBackgroundShapeModifier witness 缓存槽） |
| 281 | 1004100a4 | `adrp x3, 0x100b1b000` | V2 | 取页基址 |
| 282 | 1004100a8 | `ldr x3, [x3, #0x838]` | V2 | 载入 GOT 0x100b1b838 = `_$s7SwiftUI34_InsettableBackgroundShapeModifierVyxq_GAA04ViewF0AAMc` |
| 283 | 1004100ac | `mov x1, x23` | V2 | x1 = 0x100b76740（metadata 槽） |
| 284 | 1004100b0 | `mov x2, x24` | V2 | x2 = 0x10097f7e0（记录） |
| 285 | 1004100b4 | `bl 0x100029b60` | V2 | **W: 缓存式见证助手** → `_InsettableBackgroundShapeModifier<Color,RoundedRectangle>: View` 见证 |
| 286 | 1004100b8 | `stp x21, x0, [sp, #0x18]` | V2 | args = [内层 View 见证, ISB:View 见证] |
| 287 | 1004100bc | `add x2, sp, #0x18` | V2 | x2 = args 指针 |
| 288 | 1004100c0 | `mov x0, x19` | V2 | x0 = ModifiedContent:View Mc |
| 289 | 1004100c4 | `mov x1, x20` | V2 | x1 = 外层 md |
| 290 | 1004100c8 | `bl 0x100976f64` | V2 | **W** → `ModifiedContent<…, _InsettableBackgroundShapeModifier<…>>: View` 见证（x21） |
| 291 | 1004100cc | `mov x21, x0` | V2 | x21 = 该见证 |
| 292 | 1004100d0 | `stp x20, x0, [x29, #-0x80]` | S3 | S3 args = [x20（md）, x21（同上值 = View 见证）]（2 word） |
| 293 | 1004100d4 | `adrp x22, 0x100b1b000` | S3 | 取页基址 |
| 294 | 1004100d8 | `ldr x22, [x22, #0xc68]` | S3 | 载入 GOT 0x100b1bc68 = `_$s7SwiftUI4ViewPAAE20accessibilityElement8childrenQrAA26AccessibilityChildBehaviorV_tFQOMQ` |
| 295 | 1004100dc | `sub x1, x29, #0x80` | S3 | x1 = args 指针 |
| 296 | 1004100e0 | `mov w0, #0xff` | S3 | w0 = MetadataRequest 0xff |
| 297 | 1004100e4 | `mov x2, x22` | S3 | x2 = descriptor |
| 298 | 1004100e8 | `mov x3, #0x0` | S3 | x3 = index 0 |
| 299 | 1004100ec | `bl 0x100976ee0` | S3 | **OP: `_swift_getOpaqueTypeMetadata2`** → some#3 md（x23） |
| 300 | 1004100f0 | `mov x23, x0` | S3 | x23 = some#3 md |
| 301 | 1004100f4 | `mov w0, #0xff` | S3 | w0 = MetadataRequest 0xff |
| 302 | 1004100f8 | `bl 0x100973934` | S3 | **Ma: `AccessibilityAttachmentModifier`** → AAM md（非泛型，仅 w0） |
| 303 | 1004100fc | `mov x2, x0` | S3 | x2 = AAM md |
| 304 | 100410100 | `adrp x24, 0x100b1b000` | S3 | 取页基址 |
| 305 | 100410104 | `ldr x24, [x24, #0x7f8]` | S3 | 载入 GOT 0x100b1b7f8 = `_$s7SwiftUI31AccessibilityAttachmentModifierVMa`（Ma 函数指针，供 0x100026200 的 x1） |
| 306 | 100410108 | `mov w0, #0xff` | S3 | w0 = MetadataRequest 0xff |
| 307 | 10041010c | `mov x1, x23` | S3 | x1 = some#3 md |
| 308 | 100410110 | `bl 0x100973214` | S3 | **Ma: `ModifiedContent`** → `ModifiedContent<some#3, AccessibilityAttachmentModifier>` md（x23） |
| 309 | 100410114 | `mov x23, x0` | S3 | x23 = 该 md |
| 310 | 100410118 | `stp x20, x21, [x29, #-0x80]` | S3 | conformance2 args = [x20 md（同上）, x21 View 见证] |
| 311 | 10041011c | `sub x0, x29, #0x80` | S3 | x0 = args 指针 |
| 312 | 100410120 | `mov x1, x22` | S3 | x1 = descriptor |
| 313 | 100410124 | `mov w2, #0x1` | S3 | w2 = index 1 |
| 314 | 100410128 | `bl 0x100976ed4` | S3 | **OP: `_swift_getOpaqueTypeConformance2`** → some#3: View 见证（x20） |
| 315 | 10041012c | `mov x20, x0` | S3 | x20 = some#3:View 见证 |
| 316 | 100410130 | `adrp x0, 0x100b6c000` | S3 | 取页基址 |
| 317 | 100410134 | `add x0, x0, #0xf30` | S3 | x0 = 0x100b6cf30（AAM:View witness 缓存槽） |
| 318 | 100410138 | `adrp x2, 0x100b1b000` | S3 | 取页基址 |
| 319 | 10041013c | `ldr x2, [x2, #0x7f0]` | S3 | 载入 GOT 0x100b1b7f0 = `_$s7SwiftUI31AccessibilityAttachmentModifierVAA04ViewE0AAMc` |
| 320 | 100410140 | `mov x1, x24` | S3 | x1 = AAM Ma 函数指针 |
| 321 | 100410144 | `bl 0x100026200` | S3 | **W: 缓存式见证助手 0x100026200** → `AccessibilityAttachmentModifier: View` 见证 |
| 322 | 100410148 | `stp x20, x0, [sp, #0x8]` | S3 | 最终 args = [some#3:View 见证, AAM:View 见证] |
| 323 | 10041014c | `add x2, sp, #0x8` | S3 | x2 = args 指针 |
| 324 | 100410150 | `mov x0, x19` | S3 | x0 = ModifiedContent:View Mc |
| 325 | 100410154 | `mov x1, x23` | S3 | x1 = ModifiedContent<some#3, AAM> md |
| 326 | 100410158 | `bl 0x100976f64` | S3 | **W: `_swift_getWitnessTable`** → **返回值 = `ModifiedContent<some#3, AccessibilityAttachmentModifier>: View` 见证表** |
| 327 | 10041015c | `ldp x29, x30, [sp, #0x110]` | E | 恢复 x29/x30 |
| 328 | 100410160 | `ldp x20, x19, [sp, #0x100]` | E | 恢复 x20/x19 |
| 329 | 100410164 | `ldp x22, x21, [sp, #0xf0]` | E | 恢复 x22/x21 |
| 330 | 100410168 | `ldp x24, x23, [sp, #0xe0]` | E | 恢复 x24/x23 |
| 331 | 10041016c | `ldp x26, x25, [sp, #0xd0]` | E | 恢复 x26/x25 |
| 332 | 100410170 | `ldp x28, x27, [sp, #0xc0]` | E | 恢复 x28/x27 |
| 333 | 100410174 | `add sp, sp, #0x120` | E | 撤栈帧 |
| 334 | 100410178 | `ret` | E | 返回（x0 = 最终 View 见证表） |

（全表 334 行，与 `r176_fstarts.json` 的区间 `0x10040fc44..0x10041017c` 一一对齐：行 1 = `sub sp,sp,#0x120`，行 334 = `ret`。）
