# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证22

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（上界 `0x100977344`，漏 `ret`）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。承接：`TXT-阅读宿主结构-补证21.md` §四 未证实 1–6。本轮脚本前缀 `r399c_`，全部放 `/tmp/txtr/`。

> 状态：**第 399 轮 C 支 · 完成**（条目1 闭合 / 条目2 闭合到分支（4 闭合 + 2 请求点未证实）/ 条目3 未证实（本地无源码）/ 条目4 推进：消费者已定位 file:line）
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证22.md`
> 范围：4 条点名条目（1 `0x1004c29d4` 的 x26 回溯；2 6 条未登记 `__swift5_types` 描述符的 IRGen 条件；3 libswiftCore dynamicCast→AnyHashable 是否调 `swift_conformsToProtocol`；4 `isUnique` 消费面 / 89 private / 628vs629）

## 一、结论汇总

| # | 点名条目（承接 `TXT-阅读宿主结构-补证21.md` §四） | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | **未证实-2**：`0x1004c29d4` 的 AnyHashable 转换站，运行期会不会碰到 `BlockType` | **闭合** | `x26`（= `srcMetadata`）是函数内**一次性装载的常量 GOT bind `_$sSSN`**（槽 `0x100b1c938` = `Swift.String` 类型元数据），循环内无再赋值 ⇒ **源类型集合 = 单点 `{String}`**，`BlockType` **不会**流经此站。站点属 `0x1004c283c`（`Dictionary<String,String> → Dictionary<AnyHashable,Any>` 的 stdlib Foundation 桥接专用化，唯一调用者 `0x10057e6b0`，URLSession 配置函数）；同函数内另有 `String → Any` 一站 `0x1004c29fc`。**补证21 §2.3 的 353 站口径覆盖本站（2/2）** |
| 2 | **未证实-3**：6 条良构但未登记 `__swift5_types` 的描述符 | **闭合到分支（4 条闭合 / 2 条「被谁请求」未证实）** | `__swift5_types` 登记 ⟺ 元数据（或 metadata pattern）**被 define**：`GenDecl.cpp:5254`（`defineTypeMetadata`）/`:5448`（`getAddrOfTypeMetadataPattern` 的 `if (init)`）→ `addRuntimeResolvableType`（`GenDecl.cpp:977`）。6 条全部命中 `hasLazyMetadata`（`GenDecl.cpp:1525-1570`，private/fileprivate 或 internal+WMO 的 struct/enum）的「**只发 descriptor、不发 metadata**」分支；3 个 caseless enum（`EbookWebRuntime`/`ReadiumEPUBSearch`/`AppUpdateService`）+ `DER`（0 字段命名空间 struct）的 descriptor 入边 = 私有嵌套类型的 Anonymous Parent；`LibraryTXTFilter`(2 字段) / `ReaderBackgroundCropGeometry`(4 字段) **全镜像零入边** |
| 3 | **未证实-5**：libswiftCore 的 `swift_dynamicCast → AnyHashable` 是否调 `swift_conformsToProtocol` | **未证实（本地无源码）** | `/tmp/rt_dl`、`/tmp/swift_src`、`/tmp/r380`、`/tmp/irgen_dl` 均无 `DynamicCast.cpp/h`；镜像 **0 导入** `swift_conformsToProtocol`（9546 条 bind 全扫）；本地唯一 `swift_conformsToProtocolCommon` 出现在 `MetadataLookup.cpp:2346`（demangler 的关联类型解析，非 dynamicCast）。⇒ 需要 `stdlib/public/runtime/DynamicCast.cpp` 或抽出的 `libswiftCore.dylib` |
| 4 | **未证实-1/6**：`isUnique` 的运行时消费 / 89 个 private 类型 / 628 vs 629 | **推进（消费者已定位 file:line，命中未证实）** | `isUnique` 读者只有 2 处：`Metadata.cpp:2671`（`swift::equalContexts`）与 `:2729`（`swift_compareTypeContextDescriptors`，镜像未导入）；前者被 `MetadataLookup.cpp:636` 调用 ← `:834` `_searchTypeMetadataRecordsInSections` ← 4 个 `swift_getTypeByMangledNameInContext*` wrapper（合计 **14097** 个调用点）。89 个 private 类型 = **强推断规则、无第二观测面**；628 vs 629 = **旧脚本不可复现** |

## 二、逐条证据

### 2.1 条目 1（未证实-2）：`0x1004c29d4` 的 `x26` 回溯 —— **闭合：源元数据是常量 `_$sSSN`（Swift.String），BlockType 不可能流经此站**

**结论先行**：`0x1004c29d4` 处 `x2`（= `swift_dynamicCast` 的 `srcMetadata`，5 参 ABI 见 `GenCast.cpp:92-97`）**不是函数入参、不是循环变量、不是动态访问器返回值**，而是函数内一次性从 GOT 槽装载的常量：

```
1004c28e4: adrp x26, 0x100b1c000
1004c28e8: ldr  x26, [x26, #0x938]        ; r358_binds[0x100b1c938] = '_$sSSN'  (= Swift.String 类型元数据)
```

* 装载点在 **循环之前**（`0x1004c28e4` 在 `b 0x1004c2964` 之前，循环体是 `0x1004c2964..0x1004c2acc`），循环内 `x26` **无任何再赋值**（全函数 179 条指令里写 `x26` 的只有 3 条：`0x1004c2844 stp x26,x25,[sp,#0xe0]` 保存入参、`0x1004c28e4/28e8` 装载、`0x1004c2af4 ldp` 恢复）。
* 该槽的符号来源：`r156_chain.json["0x100b1c938"] = ["bind", 1963, "_$sSSN"]`，`r358_binds.json["0x100b1c938"] = ["_$sSSN", 0]`（**bind，不是 rebase**，即指向 libswiftCore 里 `type metadata for Swift.String` 的地址，运行期不可改）。
* 全镜像只有 **1 个** GOT 槽绑定 `_$sSSN`（就是 `0x100b1c938`）；`0x100b1cxxx` 页上 `ldr x?, [x?, #0x938]` + 邻近 `adrp 0x100b1c000` 的代码读点共 **1497 处**（`r399c_938.txt`，粗筛口径含少量同页误配，量级即可；String 元数据遍地都是，属正常）——即这不是特殊标记，就是普通 String 元数据槽。

**⇒ 源类型集合 = 单元素 `{Swift.String}`（`_$sSSN`）。「运行期会碰到 `BlockType`」= 不会。**

**函数定界与身份**（`r176_fstarts.json`）：

| 项 | 值 |
|---|---|
| 站点 `0x1004c29d4` 所属函数 | **`0x1004c283c` .. `0x1004c2b0c`**（0x2d0 B，179 条指令，`r399c_fn_4c283c.txt`） |
| 调用者 | **唯一 1 处**：`0x10057e6b0 bl 0x1004c283c`（`rg "0x1004c283c" full.asm` 全镜像只 1 行） |
| 调用者所在函数 | `0x10057e630` .. `0x10057e7ec`（0x1bc B，110 条指令） |
| 函数签名（推断，依据见下） | `(Dictionary<String,String>) -> Dictionary<AnyHashable, Any>`（stdlib Foundation overlay 的字典桥接专用化） |
| 函数内 `swift_dynamicCast` 站数 | **2 站**：`0x1004c29d4`（String → AnyHashable）与 `0x1004c29fc`（String → Any） |

调用链（每一跳都有符号）：

```
0x10057e630  网络配置函数（URLSession 配置：selref 字符串实测见下表）
  ├─ objc_opt_self(NSURLSessionConfiguration) 0x10057e674
  ├─ msgSend csel(w23&1) ← 0x100ab66ba "ephemeralSessionConfiguration" / 0x100ab634d "defaultSessionConfiguration"
  ├─ 0x10057e6b0  bl 0x1004c283c        ; ← 本函数：Dictionary<String,String> → Dictionary<AnyHashable,Any>
  ├─ 0x10057e6bc  bl 0x100976d00         ; _swift_bridgeObjectRelease(源字典)
  ├─ 0x10057e6e0  bl 0x100974708         ; _$sSD10FoundationE19_bridgeToObjectiveCSo12NSDictionaryCyF
  │                   x1=[0x100b1d080]=_$ss11AnyHashableVN   (Key 元数据)
  │                   x2=[0x100b1d950]+8=_$sypN+8            (Value 元数据 = Any)
  │                   x3=[0x100b1d088]=_$ss11AnyHashableVSHsWP (Key: Hashable 见证表)
  └─ msgSend "setHTTPAdditionalHeaders:" 0x100ab8a49 / "setRequestCachePolicy:" 0x100ab8d2c
             / "setTimeoutIntervalForRequest:" 0x100ab8f08 / "setTimeoutIntervalForResource:" 0x100ab8f26
```

**`0x1004c283c` 的函数体判读**（逐指令）：

```
1004c2860: ldr x20, [x0, #0x10]        ; 源 _DictionaryStorage._count；0 ⇒ 走 0x1004c2894
1004c2894: ldr x21, [0x100b1d978]      ; = __swiftEmptyDictionarySingleton（空字典单例）
1004c2868-2888: 非空 ⇒ lazy metadata 0x10043cc68(0x100b84b28, 0x100994bf0) + _DictionaryStorage.allocate(capacity:)
1004c28a0: ldr x8, [x24,#0x40]!        ; _DictionaryStorage.bitmap @+0x40
1004c28a4: ldrb w9, [x19,#0x20]        ; bucketCount 的 2 的幂指数 @+0x20
1004c28f0: rbit x8, x11 / clz x8,x8    ; ← 补证21 说的 "rbit/clz 语境" = 位图找第一个置位桶
1004c2924-2944: keys 数组 stride 0x28 (40B) ← AnyHashable；values 数组 stride 0x20 (32B) ← Any
1004c29a4: ldp x10, x0, [x9]           ; 源 key（16B = String）
1004c29a8: ldp x22, x20, [x8]          ; 源 value（16B = String）
1004c29b0/29b8: _swift_bridgeObjectRetain ×2
1004c29bc-29d4: swift_dynamicCast(dest=sp+0x10, src=&key, x2=x26=String, x3=AnyHashable, w4=7)  ★本站
1004c29d8-29fc: swift_dynamicCast(dest=sp+0x38, src=&value, x2=x26=String, x3=[0x100b1d950]+8=Any, w4=7)
1004c2a48-2a50: AnyHashable._rawHashValue(seed:)[x21+0x28]  ; 目标字典哈希种子
1004c2a54..: 目标字典位图查空桶 → 写入 key(40B)/value(32B)，count++
1004c2ad0-2ae4: release(x21?) → 返回 x0=x21（Dictionary<AnyHashable,Any>）
```

* 目标字典 `keys` stride **0x28 = 40 B**（`1004c2928: mov w10,#0x28` + `madd x9,x8,x10,x9`，基址 `[x21,#0x30]`）＝ `AnyHashable` 宽 40 B（与补证21 §2.3 `ContentAttribute.value: AnyHashable=40B` 一致）；`values` stride **0x20 = 32 B**（`add x1, x9, x8, lsl #5`，基址 `[x21,#0x38]`）＝ `Any` 存在型 32 B。**目标类型 = `Dictionary<AnyHashable, Any>` 双证**（stride + 调用者把 `x1/x2/x3` 填成 AnyHashable 元数据/Any 元数据/Hashable 见证表再 `_bridgeToObjectiveC`）。
* 值转换那站 `0x1004c29fc` 的 `x3 = [0x100b1d950] + 8`：`r358_binds["0x100b1d950"] = "_$sypN"`（`type metadata for Any`），`r358_binds["0x100b1d958"] = "_$sytN"`（`type metadata for ()`）。同一表达式在调用者 `0x10057e6c4/6d8` 里被用作 `_bridgeToObjectiveC` 的 **Value 泛型实参元数据**（`x2`），⇒ 本镜像的 "Any 元数据" 惯例就是 `[_$sypN] + 8`（`+8` 的 libswiftCore 侧语义见 §四-1）。
* lazy metadata 结构（顺带钉一条解码规则）：`0x10043cc68` 是**懒元数据缓存 getter**：
  ```
  10043cc78: ldr x0, [x0]        ; 缓存槽（x0=0x100b84b28）
  10043cc80: ldr x9, [x1]        ; x1=记录（0x100994bf0）
  10043cc84: asr x8, x9, #32     ; 高 32 = 名字长度
  10043cc88: add x0, x1, w9, sxtw; 低 32 = 名字相对记录自身的 rel32
  10043cc98: bl 0x100976f34      ; = _swift_getTypeByMangledNameInContext(name, len, 0, 0)
  ```
  `0x100994bf0` 记录实测 `{rel32=0xf77d2, len=14}` → 目标 `0x100a8c3c2`，但该处是 `02 f5 0f 09 00 79 …` 形态的 **symbolic typeref 流**（不是 ASCII mangled 名）⇒ 这条 `swift_getTypeByMangledNameInContext` 调用吃的是**符号化 mangled 记录**，不是 C 串（**本轮新增规则**，见 §三 更正 3）。

**对补证21 §2.3 统计口径的复核**（`r398c_cast.json`，353 条）：

```
0x1004c29d4 {'x3': ['load', 0x100b1d080],  'x4': ['imm',7], 'det': ['bind','_$ss11AnyHashableVN']}
0x1004c29fc {'x3': ['load_off', 0x100b1d950, 8], 'x4': ['imm',7], 'det': None}
```
* 两站**都在 353 站之内**（全函数 2 站、json 里 2 条、计数 353），**口径覆盖无漏**。
* 但第二站被归到「203 动态」，实际是**常量 Any**（`load_off` 形态全 353 站里**仅此 1 条**，`Counter(x3[0]) = {'?':161,'load':89,'const':61,'load_dyn':41,'load_off':1}`）⇒ §2.3 的「203 动态」应改述为「**202 动态 + 1 常量 Any**」；对本轮结论无影响（Any 不是 Hashable 系协议目标）。

**判定**：`0x1004c29d4` 的源类型可**静态限定为单点集合 `{String}`**。此站是 stdlib Foundation overlay 把 `Dictionary<String,String>` 桥成 `NSDictionary` 过程中的键转换（同函数内键、值各转 1 次）；`String: Hashable` 是静态一致性，libswiftCore 在这条路上取 `String` 的 Hashable 见证**不需要**做运行期一致性扫描，更不会扫到 `BlockType`。⇒ **「运行期是否会碰到 BlockType」= 不会（闭合）**。

### 2.2 条目 2（未证实-3）：6 条未登记描述符的 IRGen 条件 —— **闭合：命中「只发 descriptor、不发 metadata」的懒元数据分支（`hasLazyMetadata`=true）；4 条有明确父上下文入边，2 条零入边（请求点已不在镜像内）**

**结论先行**：`__swift5_types` 的登记**只发生在「元数据（或 metadata pattern）真正被 define」时**，与描述符是否良构无关。这 6 条全部落在 Swift 6.2 IRGen 的「**懒元数据**」分支：`hasLazyMetadata(type)==true` ⇒ 只在**有代码请求 descriptor** 时发 descriptor（连带发 FieldDescriptor），**从不请求 metadata** ⇒ `defineTypeMetadata` 从未执行 ⇒ `addRuntimeResolvableType` 从未被调用 ⇒ 不进 `__swift5_types`。

#### A. Swift 6.2 IRGen 侧：`addTypeDescriptor` 的现代名字是 `addRuntimeResolvableType`

（`/tmp/irgen_dl`，swift-6.2.1；老版 Swift 5.x 的 `addTypeDescriptor`/`shouldEmitTypeMetadata` 在这份源码里已不存在，`rg addTypeDescriptor|shouldEmitTypeMetadata` 0 命中）

| 项 | file:line | 原文/要点 |
|---|---|---|
| 登记函数本体 | `GenDecl.cpp:977-999` | `void IRGenModule::addRuntimeResolvableType(GenericTypeDecl *type)`：`RuntimeResolvableTypes.push_back(type)`（`IRGenModule.h:1369`）；非 copyable 的 nominal 走 `RuntimeResolvableTypes2`（`GenDecl.cpp:980-988`，对应 `__swift5_types2`） |
| 调用点 1 | `GenDecl.cpp:5254`（在 `IRGenModule::defineTypeMetadata`，起 `GenDecl.cpp:5185`） | `if (auto nominal = concreteType->getAnyNominal()) { if (!isObjCImpl) addRuntimeResolvableType(nominal); }`，注释「Keep type metadata around for all types (except @_objcImplementation…)」 |
| 调用点 2 | `GenDecl.cpp:5448`（在 `IRGenModule::getAddrOfTypeMetadataPattern`，起 `GenDecl.cpp:5433`） | `if (init) { … addRuntimeResolvableType(D); }` —— **只有 pattern 真的被定义**（`init` 非空）才登记 |
| 调用点 3 | `GenStruct.cpp:1658`（在 `maybeEmitOpaqueTypeDecl`） | opaque type，与本 6 条无关 |
| 发射 `__swift5_types` | `GenDecl.cpp:4586-4713`（`emitTypeMetadataRecords`；section 名 `GenDecl.cpp:4599-4600`） | 只遍历 `RuntimeResolvableTypes` / `RuntimeResolvableTypes2`（`GenDecl.cpp:4645/4652/4712-4713`） |

**⇒ 登记 ⟺ 该类型元数据（或 metadata pattern）被 define。** 不存在「描述符发了就自动登记」的路径。

#### B. 「什么时候不发元数据」：`hasLazyMetadata` + 两条懒队列

| 项 | file:line | 原文/要点 |
|---|---|---|
| `hasLazyMetadata(TypeDecl*)` | `GenDecl.cpp:1525-1570` | `canBeLazy` 判据（`GenDecl.cpp:1534-1557`）：非 Clang 模块；`dc->getParentModule()==SIL.getSwiftModule()`；`!Opts.shouldOptimize()` ⇒ false（-Onone 保留给调试器）；`Opts.UseJIT` ⇒ false；`isa<ClassDecl>\|\|isa<ProtocolDecl>` ⇒ **false（类/协议永不懒）**；access：`Open/Public/Package` ⇒ false、`Internal` ⇒ `SIL.isWholeModule()`、**`FilePrivate`/`Private` ⇒ true** |
| 用点分派 | `GenDecl.cpp:1601-1655` `IRGenerator::noteUseOfTypeGlobals` | 需要 metadata ⇒ 入 `LazyTypeMetadata`（`:1645`）；**只需要 descriptor** ⇒ 入 `LazyTypeContextDescriptors`（`:1651`）——后者只发描述符，**不登记** |
| 懒 metadata 出口 | `GenDecl.cpp:1380-1385` → `emitLazyTypeMetadata` | 最终调 `defineTypeMetadata` ⇒ 才会 `addRuntimeResolvableType` |
| Struct eager 闸门 | `GenStruct.cpp:1638-1646` `emitStructDecl` | `if (!IRGen.hasLazyMetadata(st) && !Embedded) { emitStructMetadata(*this, st); emitFieldDescriptor(st); }` |
| Enum eager 闸门 | `GenEnum.cpp:7484-7491` `emitEnumDecl` | 同型：`if (!IRGen.hasLazyMetadata(theEnum) && !Embedded) { emitEnumMetadata(...); emitFieldDescriptor(theEnum); }` |
| FD 随 descriptor 发 | `GenMeta.cpp:1854-1865`（Struct）/ `:1941-1958`（Enum）`addReflectionFieldDescriptor()` | `if (ReflectionMetadata != Runtime) { B.addInt32(0); return; } IGM.IRGen.noteUseOfFieldDescriptor(getType()); B.addRelativeAddress(IGM.getAddrOfReflectionFieldDescriptor(...));` ⇒ **只要描述符被发，FD 必被请求**（`GenDecl.cpp:1657-1675 noteUseOfFieldDescriptor` → `LazyFieldDescriptors` → `GenReflection.cpp:1800 emitFieldDescriptor`） |

#### C. 6 条实测字节（`r399c_six.py` / `r399c_six2.py` / `r399c_six3.py`）

`ContextDescriptorKind`（`/tmp/swift_src/MetadataValues.h:1809-1836`）：`Type_First=16`，`Class=16`、`Struct=17`、`Enum=18`；`ContextDescriptorFlags::getKind() = Value & 0x1F`、`isUnique = (Value & 0x40)`、`isGeneric = (Value & 0x80)`（`:1867-1887`）。⇒ `0x51`=Struct、`0x52`=Enum、`isUnique=1,isGeneric=0`，**与普通非泛型类型描述符完全一致**（flags 上看不出异常）。

| # | desc | flags/kind | 名字 | parent | 字段（真值） | FD | 名字字串全镜像出现 | 镜像内入边 |
|---|---|---|---|---|---|---|---|---|
| 1 | `0x1009d7c9c` | 0x52 Enum | `EbookWebRuntime` | `0x1009d7264` Module | `+0x14`=0（NumPayloadCasesAndPayloadSizeOffset）、`+0x18`=0（NumEmptyCases）⇒ **0 case 的 caseless enum** | Enum, NumFields=0 | 2：`__const` 名串 + `…reader15EbookWebRuntimeP33_33470547BB55D77A6BC4CCCD5EDD896314WarmupObserver`（含私有判别符） | **1**：`0x1009d7a58` = 一个 Anonymous(0x42) 的 Parent 字段，指向它；该 Anonymous 的下一字是 `0x1009d7a5c` flags 0x50 Class `WarmupObserver` |
| 2 | `0x1009d8630` | 0x52 Enum | `ReadiumEPUBSearch` | Module | 0 / 0 ⇒ caseless enum | Enum, 0 | 3：名串、`…reader17ReadiumEPUBSearchP33_6A0582242AD85D1C280A7D75F7B8B78F17LiteralCandidates`、源文件名 `…_reader/ReadiumEPUBSearch.swift` | **2**：`0x1009d85f0`（Anonymous 的 Parent）、`0x1009d8650`（Anonymous 的 Parent，该 Anonymous 的 child = `0x1009d8654` 0x51 Struct `OfflineHTTPClient`） |
| 3 | `0x1009d8848` | 0x51 Struct | `LibraryTXTFilter` | Module | `+0x14`=2（NumFields）、`+0x18`=2（FOVOff）；字段 `bits`(flags 2) / `tail`(flags 2) | Struct, 2 | 2：`LibraryTXTFilterCache`（子串，非独立符号）+ 名串 | **0**（全镜像 4B rel32 全扫 0 命中） |
| 4 | `0x1009d9518` | 0x51 Struct | `ReaderBackgroundCropGeometry` | Module | NumFields=4、FOVOff=2；字段 `source`/`viewport`/`zoom`/`offset`（flags 0） | Struct, 4 | 1：只名串 | **0** |
| 5 | `0x1009db1dc` | 0x52 Enum | `AppUpdateService` | Module | 0 / 0 ⇒ caseless enum | Enum, 0 | 1：只名串 | **1**：`0x1009db198` = Anonymous(0x42) 的 Parent；child = `0x1009db1a4` 0x51 Struct `Response` |
| 6 | `0x1009e9d6c` | 0x51 Struct | `DER` | `0x1009e8c5c` Module(`CryptoSwift`) | NumFields=0、FOVOff=2 | Struct, 0 | 8：`DERCodable`/`DERDecodable`/`DEREncodable`/`DER`（`__const`，协议名串）、`$s11CryptoSwift10DERCodableP…`（typeref）… | **1**：`0x1009e9d54` = 前置描述符 `0x1009e9d50`（0x52 Enum `Error`）的 **Parent** 字段 ⇒ `DER.Error` |

**6 条共同点（逐条实测）**：

```
不在 __swift5_types 的 1110 条目标集合里          : 6/6（r399c_six2）
r156_chain rebase 槽指向它们                      : 0/6
r171_fixups / 原始 8B 指针                        : 0/6
conformance（__swift5_proto）或别的 4B rel32 入边  : 0（除上表 4 条 Parent 入边）
FD 的入边                                          : 每条恰 1 —— 就是自己描述符的 Fields 字段（desc+0x10）
AccessFunction 字段（desc+0x0C rel32）             : 6/6 == 0（无泛型元数据访问函数）
元数据对象（md[0]=0x200/0x201 且 md[8]→desc）      : 0 个
```
⇒ **镜像内这 6 个类型没有任何元数据对象、没有访问器、没有一致性表**——与「`LazyTypeMetadata` 从未入队」完全一致；而它们的 FD 存在且入边只有描述符自身，正好对上 §B 的 `addReflectionFieldDescriptor()`（描述符一发，FD 必发）。

#### D. 判定（分支 + 候选规则）

1. **4 条（#1 #2 #5 三个 caseless enum + #6 `DER`）命中「描述符因父上下文被请求」分支（闭合）**：它们的描述符是作为**私有嵌套类型的父上下文**被点名的 —— `GenDecl.cpp:898-908`（`getAddrOfParentContextDescriptor`）：`if (!fromAnonymousContext && Type->isOutermostPrivateOrFilePrivateScope() && !Type->isUsableFromInline()) return {getAddrOfAnonymousContextDescriptor(Type), Direct}`，Anonymous 的 Parent 字段就得回指外层类型描述符（实测 4 条入边全是 Anonymous 的 Parent 字段）。而 caseless enum（无实例）与 `DER`（0 字段命名空间）从不被要求取值 ⇒ **metadata 从未被请求**。附带证据：#1/#2 的私有判别符 `P33_33470547BB55D77A6BC4CCCD5EDD8963` / `P33_6A0582242AD85D1C280A7D75F7B8B78F` 出现在各自嵌套类型的 mangled/ObjC 名里 ⇒ 外层类型确为 private/fileprivate 作用域，`hasLazyMetadata` 判据（`FilePrivate`/`Private`⇒true）成立。
2. **2 条 Struct（#3 `LibraryTXTFilter`、#4 `ReaderBackgroundCropGeometry`）命中「描述符被发但镜像内零入边」分支**：按 §B，能解释它们「在 `__constg_swiftt` 里有良构 0x51 描述符 + FD、却不在 `__swift5_types`」的唯一规则就是 **`hasLazyMetadata==true`（private/fileprivate，或 internal+WMO）且 metadata 从未被 define**；**编译期是谁请求了它们的描述符，镜像内已无痕迹**（0 入边 / 0 mangled 名 / 0 访问器）⇒ 这 2 条的「请求来源」记为**未证实**（只判到分支）。
3. **候选规则收敛到 2 条**（覆盖 6/6）：
   - **规则 A**：`hasLazyMetadata(type)==true`（GenDecl.cpp:1525-1570）+ 只走 `LazyTypeContextDescriptors`（GenDecl.cpp:1651）⇒ descriptor 有、metadata 无 ⇒ 不登记（#1/#2/#5/#6 = 有 Anonymous 父上下文入边时命中）。
   - **规则 B**：同规则 A，但连 descriptor 入边都已被优化掉（#3/#4）——镜像内只能观测到「描述符 + FD 残留」，**「谁请求的」不可判**。**推论**：按 `hasLazyMetadata` 的 access 分支（`GenDecl.cpp:1546-1556`），这两条的 access 必是 `FilePrivate`/`Private`（或 `Internal` 且 `SIL.isWholeModule()`）——**不可能是 `Open`/`Public`/`Package`**（那三种会 return false ⇒ 元数据必被 emitted ⇒ 必登记）。
   - 排除项：**不是** `ReflectionMetadata==None`（`GenReflection.cpp:1801-1802` 会在 None 时直接 return，那样 FD 也不会存在，与实测 FD 存在矛盾）；**不是** `@_objcImplementation`（`GenDecl.cpp:5253-5254` 的 `isObjCImpl` 排除只影响登记，6 条里没有 class）；**不是** Embedded 模式（`GenStruct.cpp:1641`/`GenEnum.cpp:7486` 的 `Feature::Embedded` 分支会让 descriptor 也不发）。

### 2.3 条目 3（未证实-5）：libswiftCore 的 `swift_dynamicCast → AnyHashable` 分支是否调用 `swift_conformsToProtocol` —— **本地无源码 ⇒ 未证实（已把能查的三面查尽）**

**结论先行**：`/tmp/rt_dl`、`/tmp/swift_src`、`/tmp/r380`、`/tmp/irgen_dl` **都没有 `DynamicCast.cpp` / `DynamicCast.h` / `DynamicCastFlags.h`**（`rg --files /tmp -g '*DynamicCast*'` 0 命中；`/tmp/rt_dl` 只有 `Metadata.cpp / MetadataLookup.cpp / Enum.cpp / HeapObject.cpp / KnownMetadata.cpp / ABIMetadata.h / Records*.h / BuiltinTypes.def`）。**本地无源码 ⇒ 未证实**。以下三面静态事实已核尽，可直接复用：

#### A. 镜像导入面：`swift_conformsToProtocol` 0 导入（不是「0 调用点」——是根本没导入）

```
r358_binds.json 全 9546 条，名字含 'conform'/'Conform' 的只有 5 条：
  0x100b1da80 _swift_getAssociatedConformanceWitness        ← 关联类型一致性见证（泛型 require）
  0x100b1daf0 _swift_getOpaqueTypeConformance2              ← opaque type conformance
  0x100b1df10 _$s22UniformTypeIdentifiers6UTTypeV04mimeB012conformingToACSgSS_ACtcfC   ← UTType 构造器（无关）
  0x100b1df20 _$s22UniformTypeIdentifiers6UTTypeV10importedAs12conformingToACSS_ACSgtcfC
  0x100b1df28 _$s22UniformTypeIdentifiers6UTTypeV17filenameExtension12conformingToACSgSS_ACtcfC
与一致性/元数据相关的 _swift_* 导入（全量筛 Type/Metadata/Protocol/Witness）：
  _swift_getWitnessTable / _swift_getAssociatedConformanceWitness / _swift_getAssociatedTypeWitness
  / _swift_getOpaqueTypeConformance2 / _swift_getTypeByMangledNameInContext{,2,InMetadataState,InMetadataState2}
  / _swift_getGenericMetadata / _swift_allocateGeneric{Class,Value}Metadata / _swift_checkMetadataState
  / _swift_init{Struct,Class,Enum}Metadata* / _swift_updateClassMetadata2 / _swift_getSingletonMetadata
  / _swift_getForeignTypeMetadata / _swift_getObjCClassFromMetadata / _swift_getObjectType
  / _swift_getMetatypeMetadata / _swift_getTupleTypeMetadata{,2,3} / _swift_isClassType / _swift_willThrowTypedImpl
⇒ **`_swift_conformsToProtocol` 不在导入表里**（一致性查询只能发生在 libswiftCore 内部）
```
（旁证：本轮条目 1 已把唯一 AnyHashable 站的 `x2` 定死为 `_$sSSN`；镜像导入里凡是「编译期已知 Hashable」的转换都走泛型 `_$ss21_convertToAnyHashableys0cD0VxSHRzlF`（`0x100b1d3f0`，补证21 已记），这条是静态门控，不需要运行期查一致性。）

#### B. 本地唯一能看到的运行时一致性面：`MetadataLookup.cpp:2346`

```
MetadataLookup.cpp:2346   auto witnessTable = swift_conformsToProtocolCommon(baseMetadata, swiftProtocol);
```
上下文是 `createDependentMemberType(..., BuiltProtocolDecl protocol)`（`MetadataLookup.cpp:2334-2360`，demangler 处理关联类型 `DependentMemberType` 时调用），**不是** DynamicCast。⇒ 本地源码里 `swift_conformsToProtocol*` 的出现仅此一处、且与 dynamicCast 无关；`Metadata.cpp / MetadataLookup.cpp` 里 `AnyHashable` / `dynamicCast` 关键字 **0 命中**。

#### C. 上游语义（**推断**，非本地可证）

- 事实（本地可证）：`swift_dynamicCast` 5 参 ABI、目标在 x3（`/tmp/irgen_dl/GenCast.cpp:69-101`，`args[] = {dest, src, srcMetadata, targetMetadata, flags}`，`:92-97`）；`flags` 位定义 `/tmp/swift_src/MetadataValues.h:318-331`：`Unconditional=0x1, TakeOnSuccess=0x2, DestroyOnFailure=0x4, ProhibitIsolatedConformances=0x8` ⇒ **w4=7 = Unconditional|TakeOnSuccess|DestroyOnFailure**（与补证21 一致）。
- 推断：`AnyHashable` 是 **struct**（不是存在型），普通 struct→struct 的动态转换只有「源类型 == 目标类型」才成功；而 Swift 语义要求「任意 Hashable 值 `as? AnyHashable` 成功」⇒ 该语义只能由 libswiftCore 的 `stdlib/public/runtime/DynamicCast.cpp` 里一条 **AnyHashable 专项分支**实现，该分支要判定源类型是否 Hashable ⇒ 要么查源类型的 Hashable 一致性（`swift_conformsToProtocol` 或 `swift::_conformsToProtocol` 家族），要么读 `Metadata` 上的 conformance 表。**这一步是上游源码语义推断，本地不可证**（依据：本轮与补证21 均确认 0 处 Hashable 协议目标、唯一 AnyHashable 站源为 String；且镜像不导入 `swift_conformsToProtocol`，说明这条判定在 libswiftCore 内）。
- **需要什么才能闭合**（二选一）：
  1. `swift-6.2.1` 源码 `stdlib/public/runtime/DynamicCast.cpp`（+ `DynamicCast.h`、`include/swift/Runtime/DynamicCastFlags.h`）——有 `rg AnyHashable DynamicCast.cpp` 即可定论；
  2. 从 iOS 17 dyld shared cache 抽出的 `libswiftCore.dylib`，反汇编 `swift_dynamicCast`（`__TEXT`，符号在导出表），看是否有 `bl swift_conformsToProtocol` / `bl swift::_conformsToProtocol` 的边。

### 2.4 条目 4（未证实-1/6）：`isUnique` 与 `AnonymousContextDescriptorFlags` 的消费面 —— **推进：消费者已在本地 libswiftCore 源码里定位到 file:line（`equalContexts`），且镜像可经 4 个 `swift_getTypeByMangledNameInContext*` 间接到达**

**结论先行**：补证21 的「`isUnique` 消费点未证实」本轮**推进为「消费者已定位、可达路径已给出，但具体某次调用是否命中未证实」**：

#### A. `isUnique` 的读者只有 2 处（本地 libswiftCore 源码，`/tmp/rt_dl`）

| 位置 | 原文 | 语义 |
|---|---|---|
| `ABIMetadata.h:3086` | `bool isUnique() const { return Flags.isUnique(); }` | 位判定本体；`MetadataValues.h:1877-1880`：`return (Value & 0x40u) != 0;` |
| **`Metadata.cpp:2671`** | 在 `bool swift::equalContexts(const ContextDescriptor *a, const ContextDescriptor *b)`（起 `Metadata.cpp:2660`）：`if (a->isUnique() || b->isUnique()) return false;`（注释 `// If either descriptor is known to be unique, we're done.`） | **任一描述符 unique ⇒ 直接判「不等」** |
| **`Metadata.cpp:2729`** | 在 `bool swift::swift_compareTypeContextDescriptors(const TypeContextDescriptor *a, const TypeContextDescriptor *b)`（起 `Metadata.cpp:2710`）：同一条 `if (a->isUnique() \|\| b->isUnique()) return false;` | 导出给外部（镜像**未导入**） |
| 附带 | `Metadata.cpp:2697-2699`：`case Extension: case Anonymous: return false;`（注释 `These context kinds are always unique.`） | Anonymous 在 `equalContexts` 里不靠 bit6 也判不等 |

#### B. `equalContexts` 的 3 个调用点全在 `MetadataLookup.cpp`（镜像可达）

```
MetadataLookup.cpp:626-640  swift::_contextDescriptorMatchesMangling(context, node)
     632: if (node->getKind() == TypeSymbolicReference || ProtocolSymbolicReference) {
     636:   if (equalContexts(context, reinterpret_cast<const ContextDescriptor*>(node->getIndex()))) return true;
     然后 while (context) { … context = context->Parent; }   ← 逐级走 Parent 链
MetadataLookup.cpp:680       Extension 分支里 equalContexts(extendedFromNode, extendedFromDemangled)
MetadataLookup.cpp:878       _searchForContextDescriptor 的 LibPrespecialized 校验路（SWIFT_DEBUG_VALIDATE_LIB_PRESPECIALIZED_DESCRIPTOR_LOOKUP 才走）
```
* 4 个 wrapper 的调用点合计 **14097** 处（3514+9275+31+1277）；补证21「每个 stub 唯一 1 个调用点」= wrapper 那 1 点，成立。
* `_contextDescriptorMatchesMangling` 的调用者是 `MetadataLookup.cpp:834` 的 `_searchTypeMetadataRecordsInSections` —— **线性扫描 `__swift5_types` 里每条 record 的类型描述符**，这正是 `swift_getTypeByMangledNameInContext*` 在运行期做的事。
* `Anonymous` 在 `_contextDescriptorMatchesMangling` 的 switch 里落 `default:` → `dyn_cast<TypeContextDescriptor>` 失败 → `return false`（`MetadataLookup.cpp:727-781`）；⇒ 一个 Anonymous 描述符只可能经 **符号引用那条 `equalContexts` 快路**被摸到（也就是唯一会读 `isUnique` 的地方）。

#### C. 镜像侧的 4 个入口（补证21「每 stub 唯一 1 调用点」复核 = 成立；本轮补出 4 个 wrapper 的完整形态）

| wrapper 函数 | 调用 stub | 导入符号 | 形态（实测反汇编） | wrapper 的调用点数 |
|---|---|---|---|---|
| `0x10043cc68`（0x44 B） | `0x100976f34` | `_swift_getTypeByMangledNameInContext` | `ldr x0,[x0]`（缓存槽）/ `ldr x9,[x1]`；`asr x8,x9,#32`=len；`add x0,x1,w9,sxtw`=name；`x2=0(裸 context)`,`x3=0(裸 genericArgs)`；`bl`；`str x0,[x19]` | **3514** 处 `bl 0x10043cc68` |
| `0x1000260c8`（0x44 B） | `0x100976f40` | `_swift_getTypeByMangledNameInContext2` | 同上（x2=x3=0） | **9275** 处 `bl 0x1000260c8` |
| `0x100472ef4`（0x44 B） | `0x100976f4c` | `…InContextInMetadataState` | `mov w0,#0xff`（MetadataState=0xff）`x1=name(记录+rel) x2=len x3=0 x4=0` | **31** 处 `bl 0x100472ef4` |
| `0x10002610c`（0x44 B） | `0x100976f58` | `…InContextInMetadataState2` | 同上（w0=0xff） | **1277** 处 `bl 0x10002610c` |

* 4 个 wrapper 的**记录格式**（本轮新增解码规则）：`x1` 指向 `__TEXT,__const` 里 8 字节记录 `{ int32 rel32; uint32 len }`，**name 指针 = 记录地址 + rel32（基准 = 记录首地址，不是 rel32 字段本身！）**，`len` 在**高 32 位**（`asr x8,x9,#32`）。实例：`0x100994bf0` → `{rel=0xf77d2, len=14}` → `0x100a8c3c2`。
* **name 不是 ASCII mangled 名，而是"符号化 mangled 名"（symbolic mangled name）**：`0x100a8c3c2` 起 14 B = `02 f5 0f 09 00 79 02 af 0c 09 00 79 70 47 00`，即 mangling 流里嵌 `02 <rel32>` 符号引用（`MetadataLookup.cpp:76-140` `DemanglerForRuntimeTypeResolution::demangleTypeRef` + `ResolveAsSymbolicReference::operator()` 解析 → 生成 `TypeSymbolicReference` 节点；`Records_ok.h:100/237/245…` 的 `Demangle::makeSymbolicMangledNameStringRef` 正是这套包装）。⇒ 这也解释了补证21 §2.3 C「wrapper 体内无 `SH`/`SHAASQ` 字面量」：名字是符号化的，不是可见 ASCII。
* 记录格式多例验证（本轮，`0x100994bf0` 起连续 9 条有效）：`0x100994bf0`→`0x100a8c3c2`(len14)、`0x100994c00`→`0x100a8ba66`(len11)、`0x100994c08`→`0x100a8c3d2`(len7)、`0x100994c10`→`0x100a8c3da`(len7)、`0x100994c18`→`0x100a8c3e2`(len16)、`0x100994c20`→`0x100a8b9be`(len9)、`0x100994ce0`→`0x100a8c418`(len14)、`0x100994ce8`→`0x100a8c428`(len14)、`0x100994cf0`→`0x100a8c438`(len7)，目标字节全是 `02 <rel32> …` 的符号化 mangled 名（或 `Say…` 前缀），**9/9 合规**。
* 全镜像 4B rel32 基准校验（本轮新增，`r399c_six.py` 外附）：用 `__swift5_types` 的 1110 个目标做真值，`__swift5_typeref` 区里 `01 <rel32>` 记录 **以 rel32 字段自身地址为基准命中 3895 次，以记录首地址为基准命中 0 次** ⇒ **symref 基准 = rel32 字段自身地址**（与任务书一致），而 §C 的懒元数据记录 `{rel32,len}` 的基准是**记录首地址**（两者不同，别混）。

#### D. `AnonymousContextDescriptorFlags`（`kindSpecificFlags`）与镜像实测

```
ABIMetadata.h:3253-3259  AnonymousContextDescriptorFlags getAnonymousContextDescriptorFlags() const
                            { return AnonymousContextDescriptorFlags(this->Flags.getKindSpecificFlags()); }
ABIMetadata.h:3259-3261  bool hasMangledName() const { return getAnonymousContextDescriptorFlags().hasMangledName(); }
ABIMetadata.h:3264-3272  getMangledName()      / :3275-3281 getMangledContextName()  / :3287-3289 numTrailingObjects
                       ← 本地源码里 hasMangledName 的**全部**使用者（getMangledName / getMangledContextName / numTrailingObjects）
本地源码里没有这些的调用者（rg 全 /tmp/rt_dl：只有定义与这 3 个内联成员）⇒ 消费方在 Reflection/MetadataLookup 之外的未下载文件里
镜像实测：0x42 的 Anonymous 记录 kindSpecificFlags = flags >> 16 = 0x42 >> 16 = 0
        ⇒ hasMangledName() == false、trailing MangledContextName 计数 0（223 个 0x42 全同形）
```
⇒ **镜像内这些 Anonymous 描述符没有 trailing mangled context name**：走不到 `getMangledName()`；但 `isUnique`（bit6 = 1，0x42 & 0x40 ≠ 0）在 `equalContexts` 的快路里仍会被读。

#### E. 判定

* `isUnique` bit6 的读者：**闭合到 `Metadata.cpp:2671` / `:2729`（本地源码）**；镜像侧直接引用面仍是 **0**（补证21 §2.4 C：223 个 0x42 各 1 处入边全在 Parent 字段、fixups 0、`adrp+add` 0；本轮再补：rebase 0、原始 8B 指针 0）。
* 运行期是否真的走到：**未证实**（取决于某次 mangled-name lookup 的 node tree 是否有 `TypeSymbolicReference` 节点、且 `context` 链走到某个 0x42 Anonymous）。**可达性已证**：镜像 4 个 wrapper（3514 个 `0x10043cc68` 调用点等）→ `swift_getTypeByMangledNameInContext*` → `_searchTypeMetadataRecordsInSections`（`MetadataLookup.cpp:834`）→ `_contextDescriptorMatchesMangling`（`:636`）→ `equalContexts`（`Metadata.cpp:2671`）。
* 89 个 private 类型属性（未证实-6）：**强推断规则，无第二观测面**（名字全镜像只出现 1 次 = 描述符 Name 串，无 mangled/ObjC 名；`P33_` 判别符只能随 Class 的 ObjC 名出现 —— 补证21 §2.2 已量化，本轮无新增观测面）。
* 未证实-4（628 vs 629 差 1 条）：**旧脚本不可复现**，本轮不再追（补证21 §2.4 B 已把 629 的 9 条差集逐条列名，对结论无影响）。

## 三、更正

| 编号 | 旧口径（出处） | **本轮更正 / 推进** | 依据 |
|---|---|---|---|
| **更正 1** | 补证21 §2.3「353 站 x3 分布：89 bind + 61 常量 + **203 动态**」 | 353 站的 json 形态计数实为 `{'?':161, 'load':89, 'const':61, 'load_dyn':41, 'load_off':1}`；**`load_off` 那 1 条就是本站的第二站 `0x1004c29fc`**，x3 = `[0x100b1d950]+8` = `_$sypN+8` = **常量 `Any` 元数据**（`r358_binds[0x100b1d950]='_$sypN'`）⇒「203 动态」应改述为「**202 动态 + 1 常量 Any**」。同时确认：**353 站口径覆盖 `0x1004c29d4` 与 `0x1004c29fc` 两站**（`r398c_cast.json` 里逐条可查），无漏计 | §2.1 尾 |
| **更正 2** | 补证21 §四-2「判据：在 `0x1004c29d4` 下断点 + 看 x26 源元数据是否为 `BlockType`」 | **不必下断点**：x26 静态可定 = `_$sSSN`（GOT bind，槽 `0x100b1c938`，全镜像唯一绑定 `_$sSSN` 的槽），函数内唯一写点 `0x1004c28e4/28e8`，循环体（`0x1004c2964..0x1004c2acc`）内无再赋值 ⇒ 源类型集合 = `{String}`，本站与 `BlockType` 无关 ⇒ **未证实-2 闭合，判「不会」** | §2.1 |
| **更正 3** | 补证21 §2.3 C「4 个 `swift_getTypeByMangledNameInContext*` stub 的**唯一 1 个调用点**（懒元数据访问器包装，体内无 `SH`/`SHAASQ` 字面量）」 | 精确化 + 补解码规则：4 个 stub 的唯一调用点各是 1 个 **0x44 B wrapper**（`0x10043cc68`→`0x100976f34`；`0x1000260c8`→`0x100976f40`；`0x100472ef4`→`0x100976f4c`；`0x10002610c`→`0x100976f58`），4 个 wrapper 合计被 **14097** 处 `bl` 调用（3514 / 9275 / 31 / 1277）。记录格式 = `{int32 rel32; uint32 len}`，**name 指针 = 记录首地址 + rel32（基准是记录首地址，不是 rel32 字段自身）**，len 在高 32 位（`asr x8,x9,#32`）。name **不是 ASCII**，是**符号化 mangled 名**（内嵌 `02 <rel32>` 符号引用，如 `0x100a8c3c2`: `02 f50f0900 79 02 af0c0900 79 70 47 00`）⇒ 与「体内无字面量」现象自洽 | §2.4 C |
| **更正 4** | 补证21 §2.4/§四-1「`swift_getTypeByMangledNameInContext*` 之外无其它匿名描述符访问 API；`isUnique` 消费点只能在 libswiftCore（未证实）」 | 一半确认一半推进：导入表里**确实没有** `swift_compareTypeContextDescriptors`、也没有任何含 `ContextDescriptor` 的符号（9546 bind 全扫）⇒ 镜像侧入口仍只有那 4 个；但**消费者已定位**：`Metadata.cpp:2671`（`equalContexts`）+ `:2729`，且可达路径完整给出（`MetadataLookup.cpp:834 → :636 → Metadata.cpp:2671`） | §2.4 A/B |
| **更正 5** | 补证21 §四-3「6 条良构未登记描述符的 IRGen 未登记条件未挖」 | **闭合**：登记函数在 Swift 6.2 里叫 `addRuntimeResolvableType`（`GenDecl.cpp:977`，老名 `addTypeDescriptor` 已不存在），只有 3 个调用点且全是「元数据/pattern 被 define」（`GenDecl.cpp:5254` / `:5448` / `GenStruct.cpp:1658`）⇒「未登记」= 「元数据从未 emitted」= `hasLazyMetadata` 分支；6 条逐条对上 | §2.2 A-D |
| **更正 6** | 补证21 §2.2「6 条里 `EbookWebRuntime`(Enum) / `ReadiumEPUBSearch`(Enum) / `AppUpdateService`(Enum) / `LibraryTXTFilter`(Struct) / `ReaderBackgroundCropGeometry`(Struct) / `DER`(Struct)」只给了 kind/name | 补全字节语义：3 个 Enum 的 `NumPayloadCasesAndPayloadSizeOffset=0` 且 `NumEmptyCases=0` ⇒ **0 case 的 caseless enum（命名空间）**；`DER` `NumFields=0`、Parent = Module `CryptoSwift`（`0x1009e8c5c`），且被 `Error` enum（`0x1009e9d50`）的 Parent 字段指向 ⇒ 是 `DER.Error` 的外层；`LibraryTXTFilter` 字段 `bits`/`tail`、`ReaderBackgroundCropGeometry` 字段 `source`/`viewport`/`zoom`/`offset`；6 条 `AccessFunction` 字段全 0、无元数据对象、无 conformance | §2.2 C |

## 四、未证实

1. **`_$sypN + 8` 的 libswiftCore 侧语义**：镜像侧「`Any` 的元数据指针 = `[_$sypN]+8`」已双证（本站 `0x1004c29fc` 的 x3；调用者 `0x10057e6c4/6d8` 给 `_bridgeToObjectiveC` 的 Value 元数据实参），但 `_$sypN` 符号在 libswiftCore 里的对象布局（为何要 +8）本地无源可查。**判据**：libswiftCore.dylib 的 `_$sypN` 数据符号前 32 B。
2. **libswiftCore 的 `swift_dynamicCast → AnyHashable` 分支是否调 `swift_conformsToProtocol`**：本地无 `DynamicCast.cpp`（见 §2.3）。**需要**：swift-6.2.1 `stdlib/public/runtime/DynamicCast.cpp`，或 libswiftCore.dylib 里 `swift_dynamicCast` 的 `bl` 目标表。
3. **`isUnique` 是否真的在某次运行期 lookup 被读到**：可达性已证（§2.4 B/E），命中未证。**判据**：`Metadata.cpp:2671` 下断点 + 看 `a` 是否为某个 0x42 Anonymous（`0x1009d7a54` 一类）。
4. **`LibraryTXTFilter` / `ReaderBackgroundCropGeometry` 的描述符是被谁请求的**：全镜像零入边（rel32 0 / rebase 0 / 8B 指针 0 / 无 mangled 名），只能判到「`hasLazyMetadata` 分支」这一层；请求点已在优化期消失。
5. **`AnonymousContextDescriptorFlags`（`hasMangledName`）的读者**：本地源码里只有定义与 3 个内联成员（`ABIMetadata.h:3253-3289`），无调用者；镜像侧 223 个 0x42 的 `kindSpecificFlags=0` ⇒ `hasMangledName()==false`，即便被读也是 0。
6. **628 vs 629 的那 1 条**：旧脚本不可复现（同补证21 §四-4）。
7. **89 个 private 类型属性**：强推断规则，无第二观测面（同补证21 §四-6）。

## 五、本轮新脚本清单（前缀 `r399c_`，均放 `/tmp/txtr/`）

| 文件 | 说明 | 关键产物 |
|---|---|---|
| `/tmp/txtr/r399c_slot.py` | GOT 槽 / 地址 → 符号（`r358_binds` + `r156_chain` + `r368_stubmap` + `r171_fixups` 四表合查） | 查 `0x100b1c938`→`_$sSSN`、`0x100b1d950`→`_$sypN`、`0x100b1d080`→`AnyHashable` |
| `/tmp/txtr/r399c_fn_4c283c.txt` | `r326_dump.py 0x1004c283c 0x1004c2b0c` 落盘（179 指令，条目 1 逐指令底稿） | 站点 `0x1004c29d4` 与其上下文 |
| `/tmp/txtr/r399c_938.txt` | `rg -n -B6 '#0x938\]' full.asm` 落盘（12258 行）→ 筛 `adrp 0x100b1c000` + `ldr #0x938` | `_$sSSN` 槽代码读点 **1497** 处 |
| `/tmp/txtr/r399c_six.py` | 6 条未登记描述符全字段解码（flags/kind/parent/name/accessFn/FD/FOV）+ 全镜像 4B rel32 入边 + fixups | 6 条的完整字节表；入边 1/2/0/0/1/1 |
| `/tmp/txtr/r399c_six2.py` | `__swift5_types` 1110 条缺席复核 + rebase 槽 + 原始 8B 指针 + 入边引用点上下文解码 | 「6/6 不在表 + 0 rebase + 0 指针」；4 条 Parent→Anonymous 入边实名 |
| `/tmp/txtr/r399c_six3.py` | FD 解码（`Records_ok.h:178-193` 布局：`+0x08 u16 Kind/+0x0a u16 FieldRecordSize/+0x0c u32 NumFields/+0x10 FieldRecord[12B]`）+ 名字字串出现位 | `bits`/`tail`、`source`/`viewport`/`zoom`/`offset`、caseless enum 0 case |

复现命令（全部 < 60s）：

```bash
cd /tmp/txtr
python3 r326_dump.py 0x1004c283c 0x1004c2b0c > r399c_fn_4c283c.txt   # 条目1
python3 r399c_slot.py 0x100b1c938 0x100b1d950 0x100b1d080             # 条目1 槽→符号
rg -n -B6 '#0x938\]' full.asm > r399c_938.txt                        # 条目1 读点普查
python3 r399c_six.py ; python3 r399c_six2.py ; python3 r399c_six3.py  # 条目2
rg -n "bl\s+0x10043cc68" full.asm | wc -l                            # 条目4 wrapper 调用点计数
```

（报告完 · 第 399 轮 C 支 · 补证22）
