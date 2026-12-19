# 静页阅读反汇编取证 · EPUB 完整实现 补证38

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`；函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条）；Stub 名表：`r368_stubmap.json`（1863）；GOT bind：`r358_binds.json`（9546）
- 承接：`EPUB-完整实现-补证37.md` §四（U1-a / U2-a / U3-a / U4）+ §六（残线 1 / 4）
- 本轮点名：① U3-a（重走 `0x100400cb8` 的 6 个 fieldTypes 槽 → 记录 → 字段）② U1-a（抽记录回查引用者）③ U2 延伸（全 `__swift5_fieldmd` symref 表）④ U4（`TargetTypeContextDescriptor` 偏移）
- 轮次：第 375 轮（EPUB 补证38） / 开始 2026-12-20 02:30 / 耗时：（见文末）
- 新增源码核对：`/tmp/rt_dl/ABIMetadata.h`（6.2.1 `TargetTypeContextDescriptor` = flags/parent/Name/**AccessFunctionPtr**/**Fields**）

---

## 一、结论汇总

| # | 点名条目 | 结论 | 节 |
|---|---|---|---|
| 1 | U3-a `0x100400cb8` 的 6 个 fieldTypes 槽 | **闭合（槽→记录→字段全表已给出）**。`0x100400cb8` 不是"类元数据初始化"而是 **`ReaderCatalogList` 这个 *泛型 struct* 的 `MetadataCompleter`（元数据补全函数）**：证据链 = 描述符 `0x1009db9e4`（flags 0xD1=Struct，Name→`ReaderCatalogList`，NumFields=6，`+0x14`=6、`+0x18`=6＝FieldOffsetVectorOffset(字)，与函数里 `add x4, x19, #0x30`（=6×8 B）严格对齐）→ `+0x1c` GenericContextDescriptorHeader → `+0x20` = `0x10098d4a0` = **GenericValueMetadataPattern**（`+0x00` InstantiationFunction rel32→`0x100400cb0`；`+0x04` **CompletionFunction rel32→`0x100400cb8`**；`+0x08` PatternFlags=`0x40000000`；`+0x0c` ValueWitnesses rel32→`0x100b30258`）。补证36 把 6 槽与 FieldRecord 0..5 一一对齐的**方向是对的**（`forEachField` 即声明序，`GenMeta.cpp:3163-3177`），本轮给出每条槽的**装载指令 / 值来源 / 目标记录**三元组。<br>**冲突处理**：`0x10098bea0` 确实被 `[sp,#0x28]`（第 6 槽 = FieldRecord 5 `_contentHeight`）装载，但它的 `flags=0x00210007` 含 `HasEnumWitnesses=0x00200000`（`swift_MetadataValues.h:236`），**与 `SwiftUI.State<CGFloat>`（结构体）冲突依旧**；本轮把可排除项钉死：`0x10098bea0` 是**本镜像内 5 个 struct 元数据补全函数共享的同一个字段类型 TypeLayout**（引用者 `0x10039f378`/`0x1003e2f24`/`0x100400cb8`/`0x100405940`/`0x10040786c`），因此它属于"**在本模块内被多处复用的字段类型**"，不是 `ReaderCatalogList` 专有。详见 §2.1 / §四 U3-a | §2.1 |
| 2 | U1-a | 见 §2.2 | §2.2 |
| 3 | U2 延伸 | 见 §2.3 | §2.3 |
| 4 | U4 `TargetTypeContextDescriptor` 偏移 | **闭合（源码级）**：6.2.1 的 `TargetTypeContextDescriptor` 在 `Name` 与 `Fields` 之间**多了一个 `AccessFunctionPtr`（`TargetCompactFunctionPointer`，4 B）**，故真实布局是 `+0x00 flags / +0x04 parent / +0x08 Name / +0x0c AccessFunctionPtr / +0x10 Fields`（`ABIMetadata.h:4007-4025`）。补证37 §U4 说的「+12 `Fields` 落到 `__text`」其实是 **+0x0c 的 `AccessFunctionPtr`**（`0x1009d8e38+0x0c` → `0x1001bc218`；`0x1009db9e4+0x0c` → `0x100401edc`，两枚都是 fstart），而 `Fields` 在 **+0x10**（→ `0x100aa5304` / `0x100aa94ec`，都是 FieldDescriptor）。见 §2.4 | §2.4 |

---

## 二、逐条证据

### 2.1 U3-a：`0x100400cb8` 的 6 个 fieldTypes 槽 → 记录 → 字段

#### 2.1.1 函数身份：`IRGenFunction::emitInitializeFieldOffsetVector` 的 struct 分支

`r326_dump.py 0x100400cb8 0x100400e00`（81 行，落 `/tmp/txtr/r375_cb8.asm`）核心片段：

```
100400cdc:  ldr   x1, [x0, #0x20]        ; 关联类型 conforming 侧
100400ce0:  ldr   x2, [x0, #0x10]
100400ce4:  adrp  x3, 0x100b1d000 ; ldr x3,[x3,#0x158]  ; = _$ss12IdentifiableTL      (Identifiable 协议描述符)
100400cec:  adrp  x4, 0x100b1c000 ; ldr x4,[x4,#0x4d8]  ; = _$s2IDs12IdentifiablePTl  (协议要求 ID)
100400cf4:  mov   w0, #0xff
100400cf8:  bl    0x100976e38           ; = _swift_getAssociatedTypeWitness
100400cfc:  mov   x1, x0
100400d00:  mov   w0, #0x13f
100400d04:  bl    0x10097556c           ; = _$sSqMa  (Optional<T> 元数据访问器)
100400d08:  cmp   x1, #0x3f
100400d0c:  b.hi  0x100400d70           ; 状态 > 63（非 Complete）→ 走 null 返回
100400d10:  ldur  x8, [x0, #-0x8]       ; x8 = metadata[-1] = VWT
100400d14:  add   x8, x8, #0x40         ; &VWT->TypeLayout   （VWT+0x40 = 24 B TypeLayout）
...
100400d4c:  mov   x3, sp                ; arg3 = fieldTypes 数组
100400d50:  add   x4, x19, #0x30        ; arg4 = fieldOffsets 落点（元数据+0x30）
100400d54:  mov   x0, x19               ; arg0 = metadata
100400d58:  mov   x1, #0x0              ; arg1 = StructLayoutFlags = 0 (Swift5Algorithm)
100400d5c:  mov   w2, #0x6              ; arg2 = numFields = 6
100400d60:  bl    0x100976fb8           ; = _swift_initStructMetadata
```
（`r368_stubmap.json`：`0x100976e38→_swift_getAssociatedTypeWitness`、`0x10097556c→_$sSqMa`、`0x100976fb8→_swift_initStructMetadata`）

与 IRGen 源码逐句对齐：`/tmp/irgen_dl/GenMeta.cpp:3140-3260`
```cpp
void IRGenFunction::emitInitializeFieldOffsetVector(SILType T, llvm::Value *metadata,
                                                    bool isVWTMutable, MetadataDependencyCollector *collector) {
  ... fieldVector = emitAddressOfFieldOffsetVector(*this, metadata, target).getAddress();
  unsigned numFields = countExportableFields(IGM, target);
  Address fields = createAlloca(llvm::ArrayType::get(IGM.Int8PtrPtrTy, numFields), ...);
  forEachField(IGM, target, [&](Field field) {
      SILType propTy = field.getType(IGM, T);
      llvm::Value *fieldLayout = emitTypeLayoutRef(*this, propTy, collector);   // ← 槽值来源
      Builder.CreateStore(fieldLayout, fieldArray[index]); ++index; });
  // struct 分支：
  Builder.CreateCall(IGM.getInitStructMetadataFunctionPointer(),
                     {metadata, flags, numFieldsV, fields.getAddress(), fieldVector});
```
⇒ **6 这个常数是 `countExportableFields` 折叠出来的**，不是硬编码猜测；槽序 = `forEachField` 序 = 字段声明序。

#### 2.1.2 函数归属：`ReaderCatalogList` 的 MetadataCompleter（三处互证）

`0x1009db9e4` 字节（`hexdump`）：
```
+0x00 d1 00 00 00   flags=0x000000d1 → kind=0x11=Struct（ABI ContextDescriptorKind）
+0x04 7c b8 ff ff   parent rel32 → 0x1009d7264
+0x08 84 1a fb ff   Name     rel32 → 0x10098d470 = "ReaderCatalogList"
+0x0c ec 64 a2 ff   AccessFunctionPtr rel32 → 0x100401edc（fstart）
+0x10 f8 da 0c 00   Fields   rel32 → 0x100aa94ec（FieldDescriptor, NumFields=6）
+0x14 06 00 00 00   NumFields = 6
+0x18 06 00 00 00   FieldOffsetVectorOffset = 6（字）→ 元数据 +0x30
+0x1c b8 21 1a 00   GenericTypeContextDescriptorHeader.InstantiationCache rel32
+0x20 9c 1a fb ff   DefaultInstantiationPattern rel32 → 0x10098d4a0   ← GenericValueMetadataPattern
+0x24 02 00 02 00   GenericContextDescriptorHeader: NumParams=2, NumRequirements=2
+0x28 04 00 00 00   NumKeyArguments=4
+0x2c 80 80 00 00   flags=0x8080
```
`0x10098d4a0`（GenericValueMetadataPattern，`/tmp/irgen_dl/GenMeta.cpp:3824-3857` `layoutHeader()` 顺序 = `InstantiationFunction` rel32 → `CompletionFunction` rel32 → `PatternFlags` u32 → `ValueWitnesses` rel32）：
```
0x10098d4a0: 10 38 a7 ff   InstantiationFunction rel32 → 0x100400cb0
0x10098d4a4: 14 38 a7 ff   CompletionFunction    rel32 → 0x100400cb8   ★ 本函数
0x10098d4a8: 00 00 00 40   PatternFlags = 0x40000000
0x10098d4ac: ac 2d 1a 00   ValueWitnesses rel32 → 0x100b30258
0x10098d4b0: "ReaderPanelHeight"   （下一个对象的名字串，非本结构）
```
（`r310_findptr.py 0x10098d4a0` → 唯一 rel32 引用点 `0x1009dba04` = 描述符 +0x20；`r310_findptr.py 0x100400cb8` → 唯一引用点 `0x10098d4a4`；`rg -a 100400cb8 full.asm` 只命中函数定义行 ⇒ 无 `bl/b` 直接调用者，纯靠 pattern 里的相对函数指针被运行时回调）

#### 2.1.3 6 槽 → 记录 → 字段 全表

| 槽 | 装载指令 | 值（运行时） | 值来源 | 静态记录/符号 | 对齐 FieldRecord |
|---|---|---|---|---|---|
| 0 | `100400cd8: str x8,[sp]` | `*(0x100b1c528)+0x40` | `$sBbWV`（`r358_binds.json`）| **Builtin.BridgeObject** 的 `&VWT->TypeLayout` | rec0 `items`（type=`SayxG` = `Array<τ_0_0>`）|
| 1 | `100400d20: stp x8,x9,[sp,#0x8]` 的 x8 | `*(SqMa(...))[-8]+0x40` | `swift_getAssociatedTypeWitness` + `_$sSqMa` | **`Optional<Identifiable.ID>`**（运行期算） | rec1 `currentID`（type 缓冲 = `"2ID"`+symref+…）|
| 2 | 同上 x9 | `0x10098d488` | `adrp x9,0x10098d000; add x9,x9,#0x488` | 24 B 私有 TypeLayout：`size=0xC2(194)`, `stride=0xC8(200)`, `flags=0x02030007`, `xi=0x7fffffff` | rec2 `settings`（symref→`ReaderSettings`）|
| 3 | `100400d3c: stp x8,x9,[sp,#0x18]` 的 x8 | `*(0x100b1c538)+0x40` | `_$sBi64_WV` | **Builtin.Int64** | rec3 `maximumListHeight`（symref→`CoreGraphics.CGFloat`）|
| 4 | 同上 x9 | `*(0x100b1d968)+0x40` | `_$syycWV` | **`()`**（或该 VWT 对应类型，见 §四 U3-c）| rec4 `row`（type=`"q_xc"`）|
| 5 | `100400d48: str x8,[sp,#0x28]` | `0x10098bea0` | `adrp x8,0x10098b000; add x8,x8,#0xea0` | 24 B 私有 TypeLayout：`size=0x10`, `stride=0x10`, `flags=0x00210007`（HasEnumWitnesses）, `xi=0x7ffffffe` | rec5 `_contentHeight`（`SwiftUI.State<CoreGraphics.CGFloat>`）|

`0x10098bea0` 的 5 个代码引用者（`r371_who.py 0x10098bea0`，都走 `adrp+add` 折叠）：
`0x10039f400`(fn `0x10039f378`) / `0x1003e2fb8`(fn `0x1003e2f24`) / `0x100400d40`(fn `0x100400cb8`) / `0x1004059e4`(fn `0x100405940`) / `0x1004078d0`(fn `0x10040786c`) ⇒ **5 个 struct 元数据补全函数共享该记录**；对照 `0x10098d488` 只有 2 个引用者（`0x100400d18` 本函数 + `0x100414c2c`）。

（其余小节随推进追加）

---

## 三、更正前轮

| # | 原表述 | 本轮证据 | 改判 |
|---|---|---|---|
| 1 | 补证37 §U4：「`TypeContextDescriptor` 的 `Fields` 在 +12，两枚描述符 +12 落到 `__text`，与 ABI 不符」 | `ABIMetadata.h:4007-4025`：`Name`(+8) → **`AccessFunctionPtr`(4 B, +0x0c)** → `Fields`(+0x10) | 布局理解更正为 5 词固定头；`Fields` 实际在 **+0x10**，+0x0c 是 `AccessFunctionPtr`（元数据访问函数，`TargetCompactFunctionPointer`）|
| 2 | 补证36 §2.4「`0x10098bea0` = `_contentHeight` 的静态布局」 | 槽 5 确由 `0x100400d40-0x100400d48` 装入 `[sp,#0x28]`，且函数已证实是 `ReaderCatalogList` 的 MetadataCompleter（§2.1.2），槽序 = 声明序 | **配对关系维持**（不是错位）；冲突点收敛为「`State<CGFloat>` 的 TypeLayout 为何带 `HasEnumWitnesses`」，列入 §四 U3-a |

---

## 四、未证实

（随推进追加）

---

## 五、本轮新脚本清单（`/tmp/txtr`）

（随推进追加）

---

## 六、下轮可接残线

（随推进追加）
