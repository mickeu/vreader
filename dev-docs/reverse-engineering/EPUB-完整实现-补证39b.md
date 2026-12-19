# 静页阅读反汇编取证 · EPUB 完整实现 补证39b（第 379 轮 A 支，窄化重派）

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（覆盖上界 0x100977344）；函数边界只用 `/tmp/txtr/r176_fstarts.json`
- 承接：`EPUB-完整实现-补证39.md` §一、§2.1、§四 U1（§2.2 / §2.3 上轮标「待补」）
- 本轮点名（上限 3 条，只做这 3 条）：
  1. 补证39 §2.2 **U1-a1 抽样**：`flags&0x00200000 && xi==0x7ffffffe` 的 66 条 24B TypeLayout 记录抽 4–5 条 + `xi==0x7ffffffd` 抽 1 条，回查引用者的字段是否 `Optional<T>`
  2. 补证39 §2.3 **U3-a1**：`Array<τ_0_0>` 在 `ReaderCatalogList` completer 里走 `_$sBbWV+0x40` 代理的源码依据
  3. 补证39 §四 **U1**：`0x100400d84` 尾块基址与 +0xC2/+0xC8/+0xD0/+0xD8/+0xE8 的 8 字节对齐矛盾
- 轮次：第 379 轮 A 支 / 开工 2026-12-20 04:05 / 结稿 2026-12-20 04:5x（见 §五）

---

## 一、结论汇总

| # | 点名条目 | 结论 | 节 |
|---|---|---|---|
| 1 | **U1-a1 抽样**（HasEnumWitnesses + xi=Max−1 ⇒ 字段是枚举/Optional？） | **反例成立 ⇒ 该推断不成立（判否）**，但「**绝大多数**是 Optional」这一弱化的经验规律在 **10 次引用命中里 10/10 成立**（7 条抽样记录 + 3 条跨引用链复验）。<br>① 抽样 7 条（xi=Max−1 五条：`0x10097afa8`/`0x10097b018`/`0x10097aef0`/`0x10098f738`/`0x100994f00`；xi=Max−2 两条：`0x1009a0ab8`/`0x1009a0ae8`）+ 反例 1 条（`0x10098bea0`）：**7/7 的引用字段声明类型都是 `Optional<…>`**（含嵌套可选 `String??` / `NSNumber??`）；再拿 3 条记录在**另一条引用链**（`ContinuousEPUBView` completer `0x10008c6f4`）复验，仍是 3/3 `Optional`（见 §2.1.6）。<br>② **反例（闭合）**：`0x10098bea0`（flags `0x00210007`、xi `0x7ffffffe`）被 `ReaderCatalogList` completer `0x100400cb8` 的 `fieldTypes[5]` 引用，对应字段是 `_contentHeight: State<CGFloat>` —— **struct 不是枚举**。<br>③ **机制（源码闭合）**：`0x00200000` 这一位来自 `GenValueWitness.cpp:880-881` 的 `if (concreteType.getEnumOrBoundGenericEnum()) flags = flags.withEnumWitnesses(true);`，而记录本身走 `PrivateFixedLayouts` **按 `{size, xi, align, pod, bt}` 去重复用**（`GenValueWitness.cpp:1573/1625-1628`）——**位是「首个造这条记录的类型」的枚举性，不是「每个引用者字段」的枚举性**。`State<CGFloat>`(struct) 与 `Optional<() -> ()>`(enum) 同为 {16, Max−1, 8, nonPOD, NotBitwiseTakable}，共用一条。<br>⇒ **规则更正**：`xi=Max−1 + HasEnumWitnesses` 只能说明「**这条 24B 记录最初由某个单载荷/单空 case 枚举生成**」；判**字段**是不是枚举必须看 FieldRecord 的类型串（末尾 `Sg`）或引用者数组下标。 | §2.1 |
| 2 | **U3-a1**（`Array<τ_0_0>` → `_$sBbWV+0x40`） | **闭合（源码级，无待验证）**。<br>① 镜像侧：`ReaderCatalogList` completer `0x100400cb8` 的 `fieldTypes[0]` = `adrp 0x100b1c000; ldr x8,[x8,#0x528]`（r358_binds：`0x100b1c528 = _$sBbWV`）+ `add x8,x8,#0x40` → 存 `[sp]`，字段 0 正是 `items: Array<τ_0_0>`（类型串 `SayxG`）。<br>② 源码侧：`MetadataRequest.cpp:3716-3727` 的 `visitType` 级联第二条 = `getSingletonAggregateFieldType`（`GenType.cpp:2839-2875`）——**struct 恰有 1 个存储属性且非 resilient、无 clang 节点、无 `@_alignment`/`@_rawLayout` 时，字段类型布局 ≡ 该 struct 的布局**，递归上溯：`Array<Element>`（@frozen，单存储属性 `_buffer: _ArrayBuffer<Element>`）→ `_ArrayBuffer<Element>`（@frozen，单存储属性 `_buffer: Builtin.BridgeObject`）→ `Builtin.BridgeObject` 命中 `IsWellKnownBuiltinOrStructralType`（`IRGenModule.cpp:1446-1449`：`T == Context.TheBridgeObjectType`）→ `emitFromValueWitnessTable` → `&VWT+0x40` = `_$sBbWV+0x40`。<br>③ **与泛型参数无关**：递归在「取出唯一字段类型」这一步就把 `Array<τ_0_0>` 化归成 `Builtin.BridgeObject`，所以**没有任何依赖元数据的成分**，completer 可以把它当**常量**发。同镜像同构案例：`ReadiumShared.Metadata`（desc `0x1009dd760`，33 字段）completer `0x1004de8c4` 的 `fieldTypes[8]` 也是 `[GOT 0x100b1c528]+0x40`，对应字段 8 = `languages: [String]`（具体元素类型 `String`，同样走 BbWV 代理）⇒ **该代理不是「依赖元素」专属，而是 `Array` 的通用路径**。 | §2.2 |
| 3 | **U1 尾块对齐矛盾** | **闭合（是旧报告把 post-index 写法的 `#0xf` / `#0x17` 当成了普通偏移，算错 +8）。**<br>真值（相对**尾块基址**，尾块基址 = `align8(field1 地址 + sizeof(Optional<ID>) + 7)`，本身 8 对齐）：<br>`+0x00` settings(ReaderSettings, 0xC2) / **`+0xC8`** maximumListHeight(CGFloat, 8) / **`+0xD0`** row(thick 闭包, 16) / **`+0xE0`** _contentHeight(State<CGFloat>, 16)；尾块总长 **0xF0**，整个值总长 **0x100**。<br>三个块边界全部 8 对齐，**不存在矛盾**。旧报告的 +0xD0/+0xD8/+0xE8 各偏大 8 字节。 | §2.3 |

---

## 二、逐条证据

### 2.1 补证39 §2.2 U1-a1 抽样（结论：推断不成立，反例闭合；10/10 引用命中仍是 Optional）

#### 2.1.1 抽样池的重建（66 条与 r371 直方图吻合）

- `r371_scan_out.txt` 第 44 行起给出 `xi=0x7ffffffe : 101 条；其中 HasEnumWitnesses(bit21)=1 的 66 条`，四个 flags 族 `0x00210007×36 / 0x02210007×13 / 0x00230007×11 / 0x02230007×6`（36+13+11+6 = **66**）。
- 本轮 `r379a_rescan.py`（复用 `r371_typelayout_scan.py` 的判据：`stride == roundUp(size, align)`、`align=(flags&0xFF)+1` 为 2 的幂、`flags` 只落在 `0x03FB00FF`）重扫出 **341 条**记录，其中 `flags&0x200000 && xi=Max−1` = **66 条**（与 r371 完全一致，交叉校验通过）。
- `r371_scan_out.txt` 只列了 xi=Max−1 / Max 的清单，**没有列 `xi=0x7ffffffd` 的清单**（只有直方图 4 行），本轮用 `r379a_rescan.py 7ffffffd` 补出：**12 条**，其中 HasEnumWitnesses=1 的 **11 条**（`0x02230007×4 + 0x00210007×4 + 0x02210007×3`，与 r371 直方图一致）。

#### 2.1.2 抽样表（每条：记录地址 / flags / xi / 引用函数 / 数组下标 / 所属类型 / 字段名与类型串 / 结论）

| # | 记录地址 | flags | xi | size/stride | 引用函数（fn） | fieldTypes 下标 | 所属类型（desc） | 字段名 | 声明类型串（r375_fd.py 解码） | 结论 |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | `0x10097afa8` | `0x00210007` | `0x7ffffffe` | 0x10/0x10 | `0x1000874c0` | 0 | `EPUBSelectableWebView`（`0x1009d7b0c`，class，7 字段） | `onAnnotationsRendered` | `yycSg` = Optional〈函数指针〉 | **Optional ✓** |
| 2 | `0x10097b018` | `0x00230007` | `0x7ffffffe` | 0x30/0x30 | `0x1000874c0` | 2 **和** 3（同一条记录被两个字段复用） | 同上 | `selectionContext` / `selectedAnchor` | `<?0x1009d7bcc>Sg` / `<?0x1009d7bb0>Sg`（前者=40~48B 的结构） | **Optional ✓** |
| 3 | `0x10097aef0` | `0x00210007` | `0x7ffffffe` | 0x8/0x8 | `0x1000874c0` | 4 | 同上 | `annotationObserver` | `So8NSObject_pSg` = Optional〈NSObject 协议存在体〉 | **Optional ✓** |
| 4 | `0x10098f738` | `0x02230007` | `0x7ffffffe` | 0x19/0x20 (25B/32) | `0x10042a148` | 21 | `PageCurlReaderView.Coordinator`（`0x1009dc324`，class，46 字段） | `pendingColdTurn` | `SS6origin_Si9directionSb7isSwipetSg` = `(origin: String, direction: Int, isSwipe: Bool)?` | **Optional ✓**（载荷是 25B 元组，故 stride=0x20） |
| 5 | `0x100994f00` | `0x02230007` | `0x7ffffffe` | 0x70/0x70 (112B) | `0x1004de8c4` | 5 | `ReadiumShared.Metadata`（`0x1009dd760`，struct，33 字段） | `accessibility` | `<DESC:Accessibility@0x1009dd0e4>Sg` | **Optional ✓** |
| 6 | `0x1009a0ab8` | `0x02210007` | **`0x7ffffffd`** | 0x10/0x10 | `0x10086cff0` | 0 **和** 1 | `ReadiumFuzi.XMLElement`（`0x1009e7548`，class，5 字段） | `$__lazy_storage_$_namespace` / `$__lazy_storage_$_tag` | `SSSgSg` = `String??` | **Optional〈Optional〉✓** |
| 7 | `0x1009a0ae8` | `0x00210007` | **`0x7ffffffd`** | 0x8/0x8 | `0x10086cff0` | 3 | 同上 | `$__lazy_storage_$_numberValue` | `So8NSNumberCSgSg` = `NSNumber??` | **Optional〈Optional〉✓** |
| 8（**反例**） | `0x10098bea0` | `0x00210007` | `0x7ffffffe` | 0x10/0x10 | `0x100400cb8` | 5 | `ReaderCatalogList`（`0x1009db9e4`，struct 泛型，6 字段） | `_contentHeight` | `<SYM:_$s7SwiftUI5StateVMn>y<SYM:_$s12CoreGraphics7CGFloatVMn>G` = **`State<CGFloat>`（struct）** | **不是枚举 ✗** |

- 表内「下标」= 该 completer 传给 `swift_updateClassMetadata2` / `swift_initStructMetadata` 的 `fieldTypes[]` 数组下标，由 `r379a_arr.py`（轻量符号执行，见 §五）算出；字段名/类型串由 `r375_fd.py` 读 FieldDescriptor 得出。

#### 2.1.3 逐条的指令依据（地址 + 原文 + 解释）

**(A) `EPUBSelectableWebView`（desc `0x1009d7b0c`，kind 16，NumFields@+0x24=7，FieldOffsetVectorOffset@+0x28=10）**

完成函数 `0x1000874c0`（`r176_fstarts.json` 中的函数起点，长度 0xc8；尾部 `10087534: bl 0x1009771e0` = `_swift_updateClassMetadata2`，`w2=7` 字段数，`x4 = x19+0x50` = `md + 8×10` 字段偏移向量）：

```
100874d4: adrp x8, 0x10097a000 ; 100874d8: add x8, x8, #0xfa8   ; x8 = 0x10097afa8
100874dc: str  x8, [sp, #0x8]                                   ; fieldTypes[0] = 0x10097afa8   ← 抽样#1
10087508: ldur x8, [x0, #-0x8] ; 1008750c: add x8, x8, #0x40    ; URL? 的 VWT+0x40（ann otationRoot）
10087510: adrp x9, 0x10097b000 ; 10087514: add x9, x9, #0x18    ; x9 = 0x10097b018
10087518: adrp x10, 0x10097a000 ; 1008751c: add x10, x10, #0xef0 ; x10 = 0x10097aef0
10087520: stp x8, x9, [sp, #0x10]                               ; fieldTypes[1]=MD, [2]=0x10097b018 ← 抽样#2
10087524: stp x9, x10, [sp, #0x20]                              ; fieldTypes[3]=0x10097b018, [4]=0x10097aef0 ← #2/#3
10087528: adrp x8, 0x10097b000 ; 1008752c: add x8, x8, #0x30    ; fieldTypes[5] = 0x10097b030（Data?）
10087534: bl   0x100972824                                      ; _$s10Foundation4UUIDVMa → fieldTypes[6] = UUID VWT+0x40
```

字段表（`0x100aa2a70`，7 条，NumFields=7）：

```
rec0 'onAnnotationsRendered'  = yycSg                      ← 对应 0x10097afa8（16B）✓ Optional
rec1 'annotationRoot'         = <_$s10Foundation3URLVMn>Sg  ← 走 VWT+0x40（URL?，16B）
rec2 'selectionContext'       = <?0x1009d7bcc>Sg           ← 对应 0x10097b018（48B）✓ Optional
rec3 'selectedAnchor'         = <?0x1009d7bb0>Sg           ← 同一个 0x10097b018 ✓ Optional
rec4 'annotationObserver'     = So8NSObject_pSg            ← 对应 0x10097aef0（8B）✓ Optional
rec6 'annotationRenderRevision' = <_$s10Foundation4UUIDVMn> ← 走 VWT+0x40（UUID，16B）
```

**(B) `PageCurlReaderView.Coordinator`（desc `0x1009dc324`，kind 16，NumFields@+0x24=46）**

完成函数 `0x10042a148`（`10042a2e8: bl 0x1009771e0` = `_swift_updateClassMetadata2`，`w2=0x2e`=46，`x3=sp`、`x4=x19+0x50`）：

```
10042a204..10042a20c: adrp/add → 0x10098f738 ; str 到 [sp, #0xa8]
10042a2a8: ...                                          ; fieldTypes[21] = 0x10098f738 ← 抽样#4
```
`0xa8 / 8 = 21` → 字段 21 = `pendingColdTurn`，类型串 `SS6origin_Si9directionSb7isSwipetSg`（尾部 `Sg` = `Swift.Optional`，载荷是 (String, Int, Bool) 元组 = 16+8+1 = 25 字节 → 记录 `size=0x19` 完全吻合）。

**(C) `ReadiumShared.Metadata`（desc `0x1009dd760`，kind 17，NumFields@+0x14=33，FOVOff=2→非泛型）**

完成函数 `0x1004de8c4`（`1004de9c8: bl 0x100976fb8` = `_swift_initStructMetadata`，`w2=0x21`=33，`x3=sp+8`、`x4=x19+0x10`）：

```
1004de900..1004de904: adrp/add → 0x100994f00 ; stp x?, [sp,#0x30]
```
`(0x30 − 0x08)/8 = 5` → 字段 5 = `accessibility`，类型串 `<_DESC:Accessibility@0x1009dd0e4>Sg`（尾部 `Sg`）✓；记录 size 0x70 = 112 字节 = `Optional<Accessibility>` 的尺寸。

**(D) `ReadiumFuzi.XMLElement`（desc `0x1009e7548`，kind 16，NumFields@+0x24=5）**

完成函数 `0x10086cff0`（`10086d064: bl 0x1009771e0`，`w2=5`，`x4=x19+0x140`(FOVOff=40 → 0x140)）：

```
10086d018: adrp/add → 0x1009a0ae8  → [sp, #0x20] ; (0x20-0x08)/8 = 3 → fieldTypes[3] ← 抽样#7
（同函数 fieldTypes[0]/[1] = 0x1009a0ab8 → 抽样#6）
```
字段 0/1 = `$__lazy_storage_$_namespace` / `_tag`，类型 `SSSgSg` = **`String??`**；字段 3 = `$__lazy_storage_$_numberValue`，类型 `So8NSNumberCSgSg` = **`NSNumber??`**。
⇒ **`xi = Max−2` 不是「非枚举」信号，而是「Optional 里再套一层 Optional」**（每套一层 `Optional` 吃一个 extra inhabitant：`payloadXIs(Optional<T>) = Max` 时 `xi(Optional<Optional<T>>) = Max − 1`，再套一层 `Max − 2`；本轮实测 0x7ffffffe = 一层、0x7ffffffd = 两层，**两层都仍是 Optional**）。此处与补证37 的「单 payload 枚举 fixedXICount = payloadXIs − numEmptyCases」(TypeLayout.cpp:2635-2646) 一致。

#### 2.1.4 反例（闭合）：`0x10098bea0` 被 struct 字段 `State<CGFloat>` 引用

`r379a_who.py 0x10098bea0` 的引用点（adrp+add 折叠）5 处，其中一处是 `ReaderCatalogList` 的完成函数 `0x100400cb8`；该函数 `r379a_arr.py` 还原出的 `fieldTypes[]`（`x3 = sp`，6 项）为：

```
100400ccc: adrp x8, 0x100b1c000 ; 100400cd0: ldr x8,[x8,#0x528]  ; GOT 0x100b1c528 = _$sBbWV
100400cd4: add  x8, x8, #0x40   ; _$sBbWV + 0x40
100400cd8: str  x8, [sp]        ; fieldTypes[0] = BbWV+0x40        ← 字段 0 items: Array<τ_0_0>
100400d20: stp  x8, x9, [sp,#0x8]   ; [1]=SqMa 得到的 Optional<ID> VWT+0x40, [2]=0x10098d488 (ReaderSettings)
100400d3c: stp  x8, x9, [sp,#0x18]  ; [3]=_$sBi64_WV+0x40 (CGFloat), [4]=_$syycWV+0x40 (() -> ())
100400d40: adrp x8, 0x10098b000 ; 100400d44: add x8, x8, #0xea0  ; x8 = 0x10098bea0
100400d48: str  x8, [sp, #0x28]                                  ; fieldTypes[5] = 0x10098bea0 ★
100400d4c: mov  x3, sp ; 100400d50: add x4, x19, #0x30 ; 100400d5c: mov w2, #0x6 ; bl _swift_initStructMetadata
```

字段 5（`0x100aa9538`，`r375_fd.py 0x100aa94ec`）：

```
rec5 @0x100aa9538 flags=0x0002 '_contentHeight' type@0x100a5d470 = <SYM:_$s7SwiftUI5StateVMn>y<SYM:_$s12CoreGraphics7CGFloatVMn>G
```
= **`SwiftUI.State<CGFloat>`（struct）**，既不是枚举也不是 Optional ⇒ **「flags 有 HasEnumWitnesses 且 xi=Max−1 ⇒ 字段是枚举」被直接否证**。

#### 2.1.5 机制（源码闭合）：位描述的是「记录的首个创建者」

```cpp
// /tmp/irgen_dl/GenValueWitness.cpp:880-881  (getValueWitnessFlags)
  if (concreteType.getEnumOrBoundGenericEnum())
    flags = flags.withEnumWitnesses(true);
```
`flags` 的其余位同理来自 `fixedTI`（size/align/pod/bt/inline）：`withAlignment(...)/withPOD(...)/withInlineStorage(...)/withBitwiseTakable(...)/withAddressableForDependencies(...)`（同文件 859-878）。

而 24B 记录本体在 `emitFixedTypeLayout` 里**按 key 去重**（同一文件）：

```cpp
// GenValueWitness.cpp:1623-1628
  FixedLayoutKey key{size, numExtraInhabitants, align, pod, unsigned(bt)};
  auto found = PrivateFixedLayouts.find(key);
  if (found != PrivateFixedLayouts.end())
    return found->second;
...
// GenValueWitness.cpp:1668
  PrivateFixedLayouts.insert({key, layout});
```
与 `getValueWitnessFlags(IGM, TI, concreteType, packing)` 的 `concreteType`（**首个**造这条记录的类型）一一对应 ⇒ **同一条记录可以被完全不同种类（enum / struct）的类型复用，`HasEnumWitnesses` 只忠实描述首个创建者**。
`0x10098bea0` 的 key = {16, 0x7ffffffe, 8, pod=0, bt=IsNotBitwiseTakable}：`Optional<() -> ()>`（单 payload 枚举）先占了坑，`State<CGFloat>`（struct，size 16 / xi Max−1 / align 8 / non-POD / 不按位可搬）后到复用同一条 —— 与补证37（375 裁定）一致，本轮从**引用点直接反查**再次确认。

#### 2.1.6 追加复验：同一批记录在另一条引用链（`ContinuousEPUBView`，18 字段 struct）上仍是 Optional

`r379a_who.py` 显示 `0x10097aef0` / `0x10097b018` / `0x10097afa8` 各被 3 个以上函数引用；其中 `0x10008c6f4`（`ContinuousEPUBView`，desc `0x1009d7c58`，kind 17，NumFields@+0x14=18，FOVOff=2）的 `fieldTypes[]`（`r379a_arr.py`，基址 = sp，18 槽 sp+0x00..0x88）为：

```
sp+0x78 → 0x10097aef0  →  idx 15
sp+0x80 → 0x10097b018  →  idx 16
sp+0x88 → 0x10097afa8  →  idx 17
（sp+0x38..0x70 共 8 槽 = [GOT 0x100b1d968]+0x40 = _$syycWV+0x40，对应 7 个 `yyc` 闭包字段与 onChapterAnchor）
```

对应字段（`r375_fd.py 0x100aa2db4`）：

```
rec15 'canvasReference'      = <DESC:EPUBCanvasReference@0x1009d7f9c>Sg   ← 0x10097aef0  ✓ Optional
rec16 'selectionContext'     = <?0x1009d7bcc>Sg                            ← 0x10097b018  ✓ Optional
rec17 'onSearchReturnScroll' = ySDySSSdG_SdtcSg                            ← 0x10097afa8  ✓ Optional（thick 闭包可选）
```

⇒ 3/3 仍为 Optional；配合 §2.1.4 的反例，结论稳定：**「记录带 HasEnumWitnesses」是记录属性，「字段是 Optional」要看字段类型串；两者高度相关但不等价（同一个可选-记录被 `State<T>` 这类 struct 共用时就会脱钩）。**



#### 2.1.7 抽样小结

- **判否**：`HasEnumWitnesses + xi=Max−1` **不能**推出「字段是枚举」。本轮 10 次引用命中里 10 次是 `Optional`（7 条抽样记录 + 3 条跨链复验），唯一反例来自**记录被 struct 字段复用**（`State<CGFloat>`）。
- **经验层**：66 条里 xi=Max−1 的记录绝大多数确实是「某处一个 Optional 字段的布局」（本轮 7/7 命中）；但**同一记录可以被 struct 字段（如 `State<T>`）复用**，所以任何形如「看到该 flags/xi 就判字段是 Optional」的脚本化推断都必须先查 FieldRecord 类型串（末尾 `Sg`）或引用者下标。
- **xi 语义补充**：`xi=Max−2`（0x7ffffffd）不是「非枚举」，而是 **Optional 嵌套两层**（`String??` / `NSNumber??`）。

### 2.2 补证39 §2.3 U3-a1：`Array<τ_0_0>` 走 `_$sBbWV+0x40` 的源码依据（闭合）

结论：**不是「SIL 判为非依赖」，而是 `emitTypeLayoutRef` 的单存储属性归约把 `Array<Element>` 逐层塌成 `Builtin.BridgeObject`，再按「well-known builtin」直接发 `&VWT+0x40`；与元素是否为泛型参数无关。** 下面按「镜像 → 源码级联 → 归约规则 → 同构对照」四段给证据。

#### 2.2.1 镜像侧证据（completer `0x100400cb8` 的 fieldTypes[0]）

`ReaderCatalogList`（desc `0x1009db9e4`，`r375_fd.py 0x100aa94ec`）字段 0：

```
rec0 @0x100aa94fc flags=0x0000 'items' type@0x100a445e4 = SayxG      ; = Array<τ_0_0>（x = 泛型参数 0）
```

完成函数 `0x100400cb8`（`r326_dump.py 0x100400cb8 0x100400d84`，落 `/tmp/txtr/r379a_400cb8.asm`，51 行）：

```
100400ccc: adrp x8, 0x100b1c000
100400cd0: ldr  x8, [x8, #0x528]     ; GOT 0x100b1c528，r358_binds.json → ['_$sBbWV', 0]
100400cd4: add  x8, x8, #0x40        ; -> _$sBbWV + 0x40   (ValueWitness::First_TypeLayoutWitness 偏移)
100400cd8: str  x8, [sp]              ; fieldTypes[0]  ★ 就是字段 0 items: Array<τ_0_0>
100400d4c: mov  x3, sp                ; fieldTypes 数组基址 = sp
100400d5c: mov  w2, #0x6              ; 6 个字段
100400d60: bl   0x100976fb8           ; _swift_initStructMetadata
```

`0x100b1c528 = _$sBbWV = Builtin.BridgeObject` 的 VWT（补证37/371 已由 `BuiltinTypes.def:55`、`KnownMetadata.cpp:119-120`、`mangling.rst:721` 三处独立确认）。

#### 2.2.2 源码侧：`emitTypeLayoutRef` 的级联

`/tmp/irgen_dl/MetadataRequest.cpp:3954-3961` → `EmitTypeLayoutRef::visit(CanType, request)`，其中 `visitType`（同文件 3705-3727）三条分支：

```cpp
// MetadataRequest.cpp:3716-3727
      if (IGF.IGM.IsWellKnownBuiltinOrStructralType(t))
        return emitFromValueWitnessTable(t);
      if (SILType singletonFieldTy = getSingletonAggregateFieldType(IGF.IGM,
                                             silTy, ResilienceExpansion::Maximal))
        return visit(singletonFieldTy.getASTType(), request);
      if (auto fixed = dyn_cast<FixedTypeInfo>(&ti))
        return IGF.IGM.emitFixedTypeLayout(t, *fixed);
```

`emitFromValueWitnessTable`（同文件 3675-3678）就是「`&VWT + First_TypeLayoutWitness`」= `+0x40`（`emitFromValueWitnessTablePointer` 的 GEP index 常量 = `ValueWitness::First_TypeLayoutWitness`，同文件 3666-3671）——与镜像里 `add x8, x8, #0x40` 完全对上。

`IsWellKnownBuiltinOrStructralType`（`/tmp/irgen_dl/IRGenModule.cpp:1446-1449`）白名单第一行即：
```cpp
  if (T == Context.TheEmptyTupleType || T == Context.TheNativeObjectType ||
      T == Context.TheBridgeObjectType || T == Context.TheRawPointerType ||
      T == Context.getAnyObjectType())
    return true;
```
⇒ `Builtin.BridgeObject` 命中第一分支，直接发 `_$sBbWV+0x40`。

#### 2.2.3 归约规则：为什么 `Array<τ_0_0>` 会化归到 `Builtin.BridgeObject`（`getSingletonAggregateFieldType`）

`/tmp/irgen_dl/GenType.cpp:2839-2875`：

```cpp
SILType irgen::getSingletonAggregateFieldType(IRGenModule &IGM, SILType t,
                                              ResilienceExpansion expansion) {
  if (auto tuple = t.getAs<TupleType>())
    if (tuple->getNumElements() == 1) return t.getTupleElementType(0);
  if (auto structDecl = t.getStructOrBoundGenericStruct()) {
    if (IGM.isResilient(structDecl, expansion)) return SILType();          // 2848 非冻结/弹性则放弃
    if (structDecl->hasUnreferenceableStorage() || structDecl->hasClangNode()) return SILType();  // 2853
    if (structDecl->getAttrs().hasAttribute<AlignmentAttr>()
        || structDecl->getAttrs().hasAttribute<RawLayoutAttr>()) return SILType();               // 2858
    auto allFields = structDecl->getStoredProperties();
    if (allFields.size() == 1) {
      auto fieldTy = t.getFieldType(allFields[0], ...);
      if (!IGM.isTypeABIAccessible(fieldTy)) return SILType();
      if (fieldTy.isMoveOnly() != t.isMoveOnly()) return SILType();
      return fieldTy;                                                     // 2871 单存储属性 ⇒ 布局传递
    }
    return SILType();
  }
  ...
  if (auto enumDecl = t.getEnumOrBoundGenericEnum()) { ... 单 case 带载荷 ⇒ 载荷类型 ... }   // 2882-2899
```

- **关键点 1：这个归约是「取唯一存储属性的类型」的纯语法动作，不做任何依赖分析。** `Array<Element>` 的 `Element = τ_0_0`（依赖泛型参数）在这里被**原样**传给下一层 `visit()`，但因为 `Array` 自己只有 1 个存储属性 `_buffer: _ArrayBuffer<Element>`，下一层又只有 1 个 `_buffer: Builtin.BridgeObject`，于是**在到达 `Element` 之前就已经落到 `BridgeObject`**。依赖参数在链上从未被「展开」，所以结果不是依赖型布局——**这就是「payload 含依赖元素却用常量 `BbWV+0x40` 代理」的原因**。
- **关键点 2：`ReferenceCounting`/`getRecursiveProperties` 在本路径上不参与判据。** 这两个概念出现在别处：`GenValueWitness.cpp:859-866` 的 `getValueWitnessFlags` 用 `IGF.getTypeInfo(concreteType, TypeExpansionContext::minimal()).getRecursiveProperties().isAddressableForDependencies()` 只用来**置 `IsAddressableForDependencies(0x02000000)` 这一位**；`Outlining.cpp:509/581` 与 `GenStruct.cpp:1713` 用 `isTypeExpansionSensitive()/isInfinite()`；`IRGenSIL.cpp:3929` 用 `hasPrimaryArchetype()`。**`emitTypeLayoutRef` 的级联里没有任何 `getRecursiveProperties()` 门控** —— 所以「SIL 层判为非依赖」这个说法要更正为：**IRGen 根本没做依赖判定，是类型形状（单存储属性 × 2 层）把 `Array<T>` 塌缩成 `Builtin.BridgeObject` 了**。
- **关键点 3：镜像里没有 `Array` 专属分支。** `rg -n 'ArrayBuffer|isArrayType|_ArrayBuffer' /tmp/irgen_dl/*.cpp /tmp/irgen_dl/*.h` → **0 命中**；`IsWellKnownBuiltinOrStructralType` 白名单里也没有 `Array`。⇒ `Array<Element>` 能拿到 `BbWV+0x40` 的**唯一**通路就是上面的单存储属性归约。

#### 2.2.4 全镜像同构案例（对照）

`ReadiumShared.Metadata`（desc `0x1009dd760`，struct，33 字段，FOVOff=2 非泛型）：completer `0x1004de8c4` 的 `fieldTypes[8]`（`sp+0x48`；`(0x48-0x08)/8 = 8`）在 `r379a_arr.py` 里解析为 `('got', 0x100b1c528, '?+0x40')` = **`_$sBbWV+0x40`**，对应字段 8：

```
rec8 @0x100aabf24 'languages' type@0x100a8b9ec = SaySSG      ; = Array<String>
```
元素类型是**具体**的 `String`，同样走 `BbWV+0x40` ⇒ **该代理不是「依赖元素」专属，而是 `Array`（以及所有单存储属性、最终塌到 BridgeObject 的容器）的通用路径**；`τ_0_0` 与 `String` 无差别。这从镜像内部反证了 2.2.3 的结论。

**未在本机源码核对的环节（如实标注）**：`Array<Element>` / `_ArrayBuffer<Element>` 的「@frozen + 唯一存储属性 `_buffer`」声明来自 Swift 标准库源码（`stdlib/public/core/Array.swift`、`ArrayBuffer.swift`），`/tmp/rt_dl/` 与 `/tmp/irgen_dl/` 里**没有** stdlib core 文件（只有 runtime/ 与 IRGen/）。但「镜像中 `Array<τ_0_0>` 与 `Array<String>` 都拿到 `BbWV+0x40`」+「IRGen 无 Array 专门分支」这两条已足以闭合行为层；stdlib 声明层面标为「外部知识，未在本机源码复核」。

### 2.3 补证39 §四 U1：尾块对齐矛盾（闭合，旧读数错 +8）

见证函数 = VWT#0 `InitializeBufferWithCopyOfBuffer`，`r176_fstarts.json` 第 11895 条 `0x100400d84`，下一 fstart `0x100401054`（长 0x2d0）；本轮 `r326_dump.py 0x100400d84 0x100401054` → 179 行，落 `/tmp/txtr/r379a_400d84.asm`。

#### 2.3.1 尾块基址（`x8`/`x9`）

```
100400d9c: mov  x21, x1                    ; x21 = src
100400da0: mov  x19, x0                    ; x19 = dst
100400dd0: and  x8, x9, #0xff              ; x8  = alignMask(ID)
100400dd4: add  x11, x8, #0x8
100400dd8: bic  x11, x11, x8               ; x11 = max(8, align(ID))
100400ddc: ldr  x12, [x25, #0x40]          ; x12 = size(ID)
100400de0: cmp  w10, #0x0                  ; xi(ID) == 0 ?
100400de4: cinc x22, x12, eq               ; x22 = sizeof(Optional<ID>) = size(ID) + (xi==0)
100400de8: add  x24, x22, #0x7             ; x24 = size + 7
...
100400e44: mvn  x9, x8                     ; 慢路径：x9 = ~alignMask
100400e48: add  x10, x19, x8
100400e4c: add  x8, x21, x8
100400e50: add  x10, x10, #0x8
100400e54: and  x21, x10, x9               ; x21 = alignUp(dst + 8, align(ID)) = field1 的 dst 地址
100400e58: add  x8, x8, #0x8
100400e5c: and  x23, x8, x9                ; x23 = alignUp(src + 8, align(ID)) = field1 的 src 地址
...
100400ebc: add  x8, x24, x21              ; x8 = x21 + (x22 + 7)
100400ec0: and  x8, x8, #-8                ; ★ 尾块基址 = align8(field1 地址 + sizeof(Optional<ID>) + 7)
100400ec4: add  x9, x24, x23
100400ec8: and  x9, x9, #-8                ; 源侧同式
```
⇒ **尾块基址本身是 8 的倍数**（`and #-8` 兜底），不存在「基址不对齐」的问题。

#### 2.3.2 逐块边界（真值）

| 块 | 字段 | 槽值来源 | 相对尾块基址偏移 | 指令原文 | 核对 |
|---|---|---|---|---|---|
| 1 | `settings: ReaderSettings`（0xC2=194 B） | completer `fieldTypes[2] = 0x10098d488`（size 0xC2 / stride 0xC8） | **+0x00** | `100400ecc: ldr x10,[x9]` / `100400ed0: str x10,[x8]` … 一直到 `100400fbc: ldrb w10,[x9,#0xc1]` / `100400fc0: strb w10,[x8,#0xc1]` | 最大静态偏移 = **0xc1**，即 0..0xC1 共 194 B ✓ 与私有记录 size=0xC2 吻合 |
| 2 | `maximumListHeight: CGFloat`（8 B） | completer `fieldTypes[3] = _$sBi64_WV+0x40` | **+0xC8** | `100400fc4: add x8,x8,#0xc9` ; `100400fc8: and x8,x8,#0xfffffffffffffff8` → base+0xC8（0xC2 向上取 8 对齐） ; `100400fd4: ldr x10,[x9],#0xf` ; `100400fd8: str x10,[x8],#0xf` | 0xC8 = stride(ReaderSettings) ✓ |
| 3 | `row`（thick 闭包 16 B） | completer `fieldTypes[4] = _$syycWV+0x40` | **+0xD0** | `100400fd8` 的 post-index `#0xf` 把 x8/x9 推到 base+0xC8+0xF = **base+0xD7**；`100400fdc: and x8,x8,#0xfffffffffffffff8` / `100400fe0: and x9,x9,#…f8` → **base+0xD0**；`100400fe4: ldp x10,x23,[x9]` / `100400fe8: stp x10,x23,[x8]` 16 B | 0xD0 = align8(0xC8+8) ✓ |
| 4 | `_contentHeight: State<CGFloat>`（16 B） | completer `fieldTypes[5] = 0x10098bea0`（size 0x10 / stride 0x10） | **+0xE0** | `100400fec: add x8,x8,#0x17` ; `100400ff0: and x8,x8,#[…]f8` → **base+0xE0**（0xD0 + 0x17 = 0xE7 → &-8 = 0xE0）; `100400ffc: ldr x10,[x9]` / `100401000: str x10,[x8]` ; `100401004: ldr x24,[x9,#0x8]` / `100401008: str x24,[x8,#0x8]` | 0xE0 = align8(0xD0+0x10) ✓；块尾 = +0xF0 |
| — | 尾块总长 | — | **0xF0** | 见 2.3.3 的总量算式 | ✓ |

#### 2.3.3 总量算式与静态偏移自洽性（旁证）

```
100400de8: add x24, x22, #0x7
100400dec: add x10, x24, x11               ; x10 = (size+7) + max(8,align)
100400df0: and x10, x10, #-8               ; = 尾块相对于 dst 的偏移（记为 T）
100400df4: add x10, x10, #0xc9             ; T + 0xC2 + 7
100400df8: and x10, x10, #-8               ; → 块 2 末尾 = 块 3 起点
100400dfc: add x10, x10, #0xf              ; + 8 + 7
100400e00: and x10, x10, #-8               ; → 块 4 起点
100400e04: add x10, x10, #0x17             ; + 16 + 7
100400e08: and x10, x10, #-8               ; → 块 4 末尾
100400e0c: add x10, x10, #0x10             ; + 16  → 总值大小
```
代入 `align(ID)=8`（x8=7 → x11=8）与 `sizeof(Optional<ID>)=8`（x22=8, x24=15）：
`align8(15+8)=0x10` → `+0xc9=0xd9 &-8 = 0xd8` → `+0xf=0xe7 &-8 = 0xe0` → `+0x17=0xf7 &-8 = 0xf0` → `+0x10 = 0x100`。
⇒ 相对 **dst**：field0 `+0x00`(8B)、field1 `+0x08`、尾块 `T=+0x10`；块 2 `0x10+0xC8=0xD8`、块 3 `0x10+0xD0=0xE0`、块 4 `0x10+0xE0=0xF0`，总值 `0x100` ✓ **与 2.3.2 的「相对尾块基址」偏移完全一致**。
（补证39 之所以得出 +0xD0/+0xD8/+0xE8，是把 `add x8,x8,#0xc9` 之后又各自多算了一次「已进 8 字节」，并且把 `#0xf`/`#0x17` 的 post-index 语义当成了「偏移量恰好等于块长」。）

#### 2.3.4 与 completer / 私有记录的三方交叉

- `100400fbc: ldrb w10,[x9,#0xc1]` ⇄ 私有记录 `0x10098d488` 的 `size=0xC2`（补证39 §2.1.5 已读）→ 块 1 = ReaderSettings 194 B ✓
- 块 2 由 `_$sBi64_WV+0x40`（GOT `0x100b1c538` → `['_$sBi64_WV', 0]`）= Int64/CGFloat 8 B ✓
- 块 4 由 `0x10098bea0`（size 0x10）→ 16 B ✓，且 `100401004: ldr x24,[x9,#0x8]` 取的是 `State._location`（类引用），对应 `100401030: mov x0,x24 ; 100401034: bl 0x100977048 = _swift_retain` ✓
- 引用计数（`_swift_bridgeObjectRetain` `0x100976d18` ×4：x0=tail[0x10] / x20=tail[0x58] / x21=tail[0x88] / x22=tail[0xb0]；`_swift_retain` `0x100977048` ×2：x23=tail[0xD8] / x24=tail[0xF0]）全部落在 ReaderSettings 的 String/UUID 槽与块 3、块 4 上，**没有一处落在块边界的空隙**，进一步证明 2.3.2 的偏移表正确。

---

## 三、更正（对旧报告结论的修正）

1. **更正补证39 §2.1.6 尾块偏移表**：旧写「尾块第 2 块 +0xD0 / 第 3 块 +0xD8 / 第 4 块 +0xE8」→ **真值 +0xC8 / +0xD0 / +0xE0**（相对尾块基址）。错因：把 `100400fd4/fd8` 的 post-index `#0xf` 与 `100400fec` 的 `#0x17` 当成直接偏移，且对 `add x8,x8,#0xc9` 之后的取整多做了一次 +8。同时补上：尾块基址 = `align8(field1 dst + sizeof(Optional<ID>) + 7)`（`100400ebc/100400ec0`），**基址本身 8 对齐**，旧报告怀疑的「基址对不齐」不成立。
2. **更正补证39 §2.2（以及补证37/375 的表述）「flags 有 HasEnumWitnesses ⇒ 字段是枚举」**：由 `GenValueWitness.cpp:880-881` + `PrivateFixedLayouts` 按 `{size, xi, align, pod, bt}` 去重（同文件 1623-1628/1668）定性为——该位只描述**记录的首个创建者**。镜像反例：`0x10098bea0` ↔ `ReaderCatalogList._contentHeight: State<CGFloat>`（struct）。补证39 §一 第 3 条里「仅 getEnumOrBoundGenericEnum 置位」是对的，但**不能反推字段**。
3. **新增规则（xi 语义）**：`xi = 0x7ffffffd (Max−2)` 不是「非枚举/其它」，而是 **Optional 嵌两层**（`String??`、`NSNumber??`，见 §2.1.2 抽样 6/7）；判据仍是「引用者字段类型串尾 `Sg` 的个数」。
4. **更正补证39 §2.3 的「SIL 层判为非依赖」说法**：`emitTypeLayoutRef` 的级联（`MetadataRequest.cpp:3716-3727`）**没有** `getRecursiveProperties()` 门控；`getRecursiveProperties()` 只用于 `IsAddressableForDependencies` 位（`GenValueWitness.cpp:859-866`）。`Array<T> → BbWV+0x40` 的真正原因是 `getSingletonAggregateFieldType`（`GenType.cpp:2839-2871`）逐层剥单存储属性，与元素是否依赖无关。

## 四、未证实 / 待验证

1. **`yycSg`（`EPUBSelectableWebView.onAnnotationsRendered`）的 `yyc` 精确含义**：本轮只按 mangling 经验读作「空参数/空返回的函数类型 + Optional」，未在 `r321_mangling.rst` 里逐字核对 `y`/`yc` 组合；尺寸（16 B）与 `Optional` 交互已闭合，**不影响「是 Optional」这个结论**。
2. **`<?0x1009d7bcc>` / `<?0x1009d7bb0>`（`selectionContext` / `selectedAnchor` 的载荷类型）未解名**：`r375_fd.py` 解到描述符地址但没给出类型名（这两个地址不是 `__swift5_types` 里的描述符，可能是 bound-generic 的匿名上下文）。只用于「是 Optional」判定，载荷名待下轮。
3. **Swift 标准库 `Array`/`_ArrayBuffer` 的「@frozen + 唯一存储属性」声明**：`/tmp/rt_dl/` 和 `/tmp/irgen_dl/` 未含 `stdlib/public/core`，未在本机源码逐字复核（行为层已由 2.2.4 的两个镜像案例闭合）。
4. **`ReaderCatalogList` 的 FOVOff=6 与 NumParams=2 的关系**：completer 传 `x4 = md+0x30`（= md + 8×6）而 desc `+0x24` 的 `Base.NumParams = 2`，按 359 规则「FOV 基址 = md+0x10+8×参数量」只能得到 md+0x20。**本轮不展开**（不在点名范围），记为旁证瑕疵，建议下轮用 `swift_initStructMetadata` 的实参 + 泛型签名（+0x24..）复核。
5. **66 条记录的全量统计**：本轮抽了 5+2 条（另加 1 条反例 + 3 条跨链复验 = 10 次引用命中），没有把 66 条全部映射到字段。若要做「xi=Max−1 ⇒ Optional」的全量准确率，需要把 `r379a_arr.py` 的符号执行推广到全部引用函数（约 60+ 个）。

## 五、脚本清单（前缀 `r379a_`）与产物

| 脚本 / 产物 | 作用 |
|---|---|
| `/tmp/txtr/r379a_samp.py` | 从 `r371_scan_out.txt` 解析 24B TypeLayout 记录并按 `(flags&0x200000, xi)` 列清单（`list`）；`who <hex>` 反查（已被 who.py 取代） |
| `/tmp/txtr/r379a_rescan.py` | 复用 `r371_typelayout_scan.py` 的判据重扫 341 条记录，补出 `xi=0x7ffffffd` 的 12 条清单（r371 只给了直方图） |
| `/tmp/txtr/r379a_rescan_out.txt` | 上者输出（total 341 / 66 / xi=Max−2 12 条） |
| `/tmp/txtr/r379a_who.py` | 批量反查：rel32 全扫一次 + `r156_chain` rebase 槽 + `r370_adrpx` 折叠 → 代码点 + 所属 r176 函数 |
| `/tmp/txtr/r379a_who_out.txt` | 上者对 8 个抽样记录的输出 |
| `/tmp/txtr/r379a_pat.py` | GenericValueMetadataPattern 归属反解（本轮用来确认这些 completer 不在 26 个泛型描述符链上，而属 SingletonMetadataInitialization） |
| `/tmp/txtr/r379a_cls.py` | 遍历 `__swift5_types` 1110 条描述符，列泛型描述符的 desc/kind/name/NumFields/pattern，并与给定 completer 比对 |
| `/tmp/txtr/r379a_arr.py` | 轻量符号执行器：还原 completer 里 `fieldTypes[]` 的逐槽取值（adrp/add/ldr GOT/`ldur [x0,#-8]+0x40`/stp/str/post-index），输出 `[sp,#imm]` 槽表 |
| `/tmp/txtr/r379a_400cb8.asm` | `ReaderCatalogList` completer `0x100400cb8..0x100400d84`（51 行） |
| `/tmp/txtr/r379a_400d84.asm` | VWT#0 `0x100400d84..0x100401054`（179 行） |

- 结稿时间：2026-12-20 04:5x（`date` 于最后一次 shell 调用时输出 04:31，随后的落盘在 04:35–04:58）。
- 本轮未改 `进度.md`，未触碰 `/tmp/vr-tools`。
