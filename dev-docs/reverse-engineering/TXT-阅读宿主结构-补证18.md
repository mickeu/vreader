# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证18

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（上界 `0x100977344`，**漏所有 `ret`** = `0xd65f03c0`，已用 `r308_raw.py` 回补）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。
承接：`TXT-阅读宿主结构-补证17.md` §四「未证实」1/2/3/4/6。本轮脚本前缀 `r389c_`，全部放 `/tmp/txtr/`。

> 状态：**第 389 轮 C 支 · 完成**
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证18.md`
> 范围：4 条点名条目（1 Hashable witness#0 `0x100a14784` 语义；2 `TargetGenericWitnessTable.PrivateData` 五目标；3 `swift_getWitnessTable` x1 = `0x100b26d78` 定性；4 Hashable 一致性 `0x100981850` 运行时路径 + 8B 全零+rel32 零块）—— **4 条全部闭合**

## 一、结论汇总

| # | 点名条目（补证17 §四） | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | Hashable `witness#0` 的 `0x100a14784` 语义（§四-1） | **闭合** | 不是 mangled 名，是 `__swift5_typeref` 的 **`0x07` 关联一致性访问函数记录**（`[ff][07][rel32][00 00]`）。witness Impl = `0x100a14785`（奇），低 bit = 运行时 `ProtocolRequirementFlags::AssociatedTypeMangledNameBit`（`Metadata.cpp:7153-7167`：清位 → `*base == 0xFF` 则 `++` → 取 5 B 符号流）；`07` + rel32(−8655850，base `0x100a14786`) → **`0x1001d339c`**（r176 函数起点）= `b 0x1001d33a0` = **BlockType: Equatable 见证表缓存取用器**（`swift_getWitnessTable(0x100981890, 0x100b26d78)`）。witness#0 的要求 = `_$sSHSQTb`（`mangling.rst:278` `type protocol 'Tb'` = base conformance descriptor ⇒ `Self: Equatable`）。对照 RawRepresentable witness#0：清位 `0x1009ea5de` 首字节 `53`(`S`)≠`0xFF`，流为 `"SS"` = mangled 类型名 ⇒ **判据 = 首字节 `0xFF` + 5 B 流是否 `07`/`08` 开头** |
| 2 | `TargetGenericWitnessTable.PrivateData` 五目标真义（§四-2） | **闭合** | 5 目标全在 **`__DATA.__bss`**（`0x100bae9e0..0x100bd8b08`，`S_ZEROFILL`，fileoff=0）。补证17 看到的 ASCII 是 `fileoff = vaddr−0x100000000` 对 zerofill 节区不成立的**误读**——那 5 段字节其实是 `__LINKEDIT` / **`LC_DYLD_CHAINED_FIXUPS`**（file `0xbb0000..0xbd5f18`）里的 dyld 导入符号名池。字段 `+8` 是 `RelativeDirectPointer<PrivateDataType>`，`PrivateDataType = void*[NumGenericMetadataPrivateDataWords]`，`GenProto.cpp:2411-2446` 发的正是 `constant=false / InternalLinkage / getNullValue` 的零初始化全局 ⇒ **可写、加载时清零的实例化缓存**；`ABIMetadata.h:2703-2705` 注释「Out-of-line so that the rest of this structure can be constant」。`Metadata.cpp:6411-6446` 用它作 `std::atomic<WitnessTable*>*` 单槽缓存（`getNondependentWitnessTable`），且 `6483` 的进入条件（非泛型 + `PrivateData != nullptr`）在本镜像成立 |
| 3 | `swift_getWitnessTable` 的 x1 = `0x100b26d78` 定性（§四-3） | **闭合** | x1 = **枚举 `txt_reader.BlockType` 的静态类型元数据**：`md[-8]@0x100b26d70` → VWT `0x100b26cf8`（Size 1 / Stride 1 / Flags `0x00200000` / ExtraInhabitants `0xfe`）、`md[0] = 0x201` = **`MetadataKind::Enum`**、`md[+8]@0x100b26d80` → `0x1009d90fc`（`TargetEnumDescriptor`，kind 18，name `BlockType`，2 空 case）。**`0x201` 不是 `ConformanceFlags`**。x1 由 **`adrp x1,0x100b26000; add x1,x1,#0xd78`**（取地址，非 `ldr`）构造，全镜像 **4 处**，恰是补证17 §2.4 A 的 4 个取用器；5 条一致性记录的 `TypeRef` **全部** → `0x1009d90fc`（同一类型 BlockType）。原型 `Metadata.cpp:6447-6449`：`swift_getWitnessTable(conformance, type, instantiationArgs)` ⇒ x0 描述符 / x1 类型元数据 / x2 未设（非泛型 + PrivateData 非空 ⇒ 走 `getNondependentWitnessTable`） |
| 4 | Hashable 一致性 `0x100981850` 运行时路径（§四-4）+ `delta=12/20` 零块（§四-6） | **闭合（4a）+ 闭合（4b）** | **4a**：三路扫描（全镜像 rel32 / `full.asm` adrp+add / `r171_fixups.pkl`）= **零代码引用、零 fixup**；唯一合法相对引用是 `__swift5_proto` 槽 **`0x100ac3784`**（rel −1318708）；另 1 处 `0x1005b0fbf` 是 `__text` 指令未对齐切片假命中。⇒ 入口只能走「扫 `__swift5_proto`」（推断，见 §四）。**4b**：12 个 `delta=12/20` 类的「8 B 全零 + rel32」**不是空槽**，是 **12 B `TargetModuleContextDescriptor`**（`Flags=0` kind 0 Module / `Parent=0` / `Name` rel32 → 模块名串：`__C`×7、`txt_reader`、`ZIPFoundation`、`ReadiumZIPFoundation`、`ReadiumStreamer`、`CryptoSwiftResources`）；`delta=20` 的 5 个类再加 8 B `TargetAnonymousContextDescriptor`（`42 00 00 00 f0 ff ff ff`，kind 2，Parent rel=−16 → 该 Module）。12 个 = 补证17 §2.2 E「全零 12」桶，一一对应 |

## 一附、方法

- 只读 `/tmp/txtr/full.asm`、二进制原字节、`/tmp/txtr/r176_fstarts.json`、`r171_fixups.pkl`、`r358_binds.json`、`r368_stubmap.json`、`r379b_sections.txt`、`r183_secs.json`；不改 `进度.md`、不碰 `/tmp/vr-tools`。
- 地址换算 `fileoff = vaddr - 0x100000000`（Python 算）。反汇编 `python3 /tmp/txtr/r326_dump.py <start> <end>`。

## 二、逐条证据

### 2.1 条目 1：Hashable 一致性 `witness#0` 的 `0x100a14784` 语义（**闭合**）

**结论先行**：`0x100a14784` **不是** mangled 类型名，是 Swift `__swift5_typeref` 段里的一条 **`0x07` 关联一致性访问函数记录**（布局 `[0xFF 前缀][0x07][rel32][00 00]`）。Hashable 一致性（`0x100981850`）的 `witness#0` 是 **base protocol 要求（`Self: Equatable`）**，其 `Impl` rel32 落在奇数地址 `0x100a14785`——低 bit 不是「清位标记」而是运行时**明确的标志位** `AssociatedTypeMangledNameBit`，运行时清位→读 `0xFF` →跳过→读 5 字节 `07 <rel32>` →解引用调用函数 **`0x1001d339c`**（`b 0x1001d33a0`）= **BlockType 的 Equatable 见证表缓存取用器**。补证17 的「`0xff` 非法流起点、未证实」到此**闭合**，且与 `RawRepresentable witness#0`（`0x1009ea5de` = `SS`）的差别有了解释。

#### A. witness 列表（`r389c_wit0.py`，原文）

`0x100981850`（Hashable，`NumWitnesses = 4` @`0x100981860`）：

| # | 槽 | Requirement rel → 目标（bit0=1 间接） | 槽 bind 名 | Impl rel | Impl 目标 | 目标值 bit0 |
|---|---|---|---|---|---|---|
| 0 | `0x100981864` | 1727901 → `0x100b27601` → 槽 `0x100b27600` | **`_$sSHSQTb`** | 601885 | **`0x100a14785`** | **1** |
| 1 | `0x10098186c` | 同上（`0x100b27609`） | `_$sSH9hashValueSivgTq` | −8205664 | `0x1001ae310` | 0 |
| 2 | `0x100981874` | 同上（`0x100b27611`） | `_$sSH4hash4intoys6HasherVz_tFTq` | −8205540 | `0x1001ae394` | 0 |
| 3 | `0x10098187c` | 同上（`0x100b27619`） | `_$sSH13_rawHashValue4seedS2i_tFTq` | −8205452 | `0x1001ae3f4` | 0 |

要求 0 的符号 `_$sSHSQTb` 按 `mangling.rst:278` **`global ::= type protocol 'Tb'  // base conformance descriptor`** 解：`SH`=Swift.Hashable 的 `Self`、`SQ`=Swift.Equatable、`Tb`=base conformance descriptor ⇒ 该槽就是 Hashable 的 **base protocol（`Self: Equatable`）要求**。这与 `GenProto.cpp:2378-2387`（witness 值发射在 2400-2405：`Function` ⇒ `addCompactFunctionReference`，否则 `addRelativeAddress`） 的发射分支 `entry.getKind() == SILWitnessTable::BaseProtocol ⇒ LinkEntity::forBaseConformanceDescriptor(requirement)` 一致。

#### B. 运行时怎么消费这个奇数指针（`Metadata.cpp` 原文，逐行对得上）

`Metadata.cpp:7153-7190`（`swift_getAssociatedConformanceWitnessSlowImpl`）：

```cpp
  const char *mangledNameBase =
    (const char *)(uintptr_t(witness) & ~ProtocolRequirementFlags::AssociatedTypeMangledNameBit);
  // Extract the mangled name itself.
  if (*mangledNameBase == '\xFF')
    ++mangledNameBase;
  StringRef mangledName = Demangle::makeSymbolicMangledNameStringRef(mangledNameBase);
  if (mangledName.size() == 5 && (mangledName[0] == '\x07' || mangledName[0] == '\x08')) {
    int32_t offset; memcpy(&offset, mangledName.data() + 1, 4);
    void *ptr = TargetCompactFunctionPointer<InProcess, void>::resolve(mangledName.data() + 1, offset);
    ...
    auto assocWitnessTable = witnessFn(assocType, conformingType, wtable);
```

逐字节套到本镜像（`r389c_wit0.py` B 段）：

| 运行时步骤 | 本镜像实测 | 结论 |
|---|---|---|
| `witness` | `0x100981868 + 601885 = 0x100a14785`（**奇**） | bit0 = `AssociatedTypeMangledNameBit` |
| `& ~bit` → `mangledNameBase` | `0x100a14784`，首字节 `ff` | 命中 `if (*mangledNameBase == '\xFF') ++mangledNameBase` |
| `++` 后 | `0x100a14785`：`07 16 ec 7b ff 00 00` | 5 字节 `07`+rel32 |
| `mangledName.size() == 5 && [0]==0x07` | 满足（`07`+4 B rel32） | 走 `resolve` 分支 |
| `offset` @`0x100a14786` | `0xff7bec16` = **−8655850** | base = `mangledName.data()+1` = `0x100a14786` |
| `ptr = base + offset` | **`0x1001d339c`** | ∈ `r176_fstarts.json`（函数起点） |

⇒ **`0xFF` 不是「非法 mangled 流起点」，而是运行时明确要求跳过的 1 字节前缀**；`07` 是 `Demangle` 的 rawKind（`20260824` 轮已与开源 demangler 注释「direct to associated conformance access function」比对过，见 `TXT-阅读宿主结构-补证6.md`）。

#### C. 目标函数 `0x1001d339c` = BlockType 的 Equatable 见证表取用器（`r326_dump.py`，原文）

```
1001d339c:  b     0x1001d33a0
1001d33a0:  adrp  x8, 0x100b73000
1001d33a4:  ldr   x0, [x8, #0xa98]        ; 缓存槽 0x100b73a98
1001d33a8:  cbz   x0, 0x1001d33b0         ; 未命中 → 慢路径
1001d33b0:  stp   x29, x30, [sp, #-0x10]!
1001d33b4:  mov   x29, sp
1001d33b8:  adrp  x0, 0x100981000
1001d33bc:  add   x0, x0, #0x890          ; x0 = 0x100981890 = BlockType: Equatable 一致性描述符
1001d33c0:  adrp  x1, 0x100b26000
1001d33c4:  add   x1, x1, #0xd78          ; x1 = 0x100b26d78 = BlockType 类型元数据（见 §2.3）
1001d33c8:  bl    0x100976f64             ; _swift_getWitnessTable
1001d33cc:  adrp  x8, 0x100b73000
1001d33d0:  add   x8, x8, #0xa98
1001d33d4:  stlr  x0, [x8]                ; 回写缓存
1001d33d8:  ldp   x29, x30, [sp], #0x10
```

（注：`1001d33c0` 的反汇编原文是 `adrp x1, 0x100b26000`。）该函数正是补证17 §2.4 A 表里的 **Equatable 取用器 `0x1001d33a0`**（当时记「调用者 0」）。⇒ 现在它的调用者找到了：**不是 `bl` 直呼，而是经 typeref `0x07` 记录被运行时间接调用**（`witnessFn(...)`）。这解释了补证17「Equatable 取用器调用者 0」。

#### D. 与 `RawRepresentable witness#0`（`0x1009ea5de`）的判据对照

| 项 | RawRepresentable witness#0 | Hashable witness#0 |
|---|---|---|
| Impl 槽 | `0x100981830` | `0x100981868` |
| rel | 429487 → `0x1009ea5df`（奇） | 601885 → `0x100a14785`（奇） |
| 清 bit0 | `0x1009ea5de` | `0x100a14784` |
| 首字节 | `53`（`'S'`）≠ `0xFF` | **`ff`** ⇒ 运行时 `++` |
| 流内容 | `53 53 00` = `"SS"` = Swift.String（**mangled 类型名**） | `07 16 ec 7b ff` = **5 字节 `0x07`+rel32** |
| 要求种类 | 关联类型（`RawValue`，AssociatedType） | base protocol（`Self: Equatable`） |
| 运行时分支 | `makeSymbolicMangledNameStringRef` → `swift_getTypeByMangledName`（解析类型 `String`） | `size()==5 && [0]==0x07` → 解 rel32 调函数 `0x1001d339c` |

⇒ **判据 = 「首字节是否 `0xFF`」＋「5 字节流是否 `07`/`08` 开头」**。两条 witness 的低 bit 含义**相同**（`AssociatedTypeMangledNameBit`，即「此处是 mangled 名/符号化记录，要再解析」），只是解析分叉不同。

#### E. 「26 B 循环」的来历（补证17 的边界疑问消解）

`__swift5_typeref` 该段是**记录流**，不是定长记录：`[ff][07][rel32][00 00]`（8 B 单元：1 B `0xFF` 前缀 + 5 B 符号引用 + 2 B 对齐填 0）与 mangled 名记录（`Say` + `01` + rel32 + `G` + `\0` = 10 B，ASCII 明文与符号引用交替）混排。本轮实读 `0x100a14770..0x100a147d0` 顺序解析：

```
0x100a14784: [ff pad][07 kind][rel32=-8655850] -> 0x1001d339c  (r176 函数起点)
0x100a1478c: mangled 名 "Say" + 01 ref(-243376) -> 0x1009d90e0 = AnnotationType + "G" + 00   (10 B)
0x100a14796: [ff 07][rel32=-8655800] -> 0x1001d33e0
0x100a1479e: [ff 07][rel32=-8655756] -> 0x1001d3414
0x100a147a6: mangled 名 "Say" + 01 ref(-243430) -> 0x1009d90c4 = AnnotationColor + "G" + 00  (10 B)
0x100a147b0: [ff 07][rel32=-8655706] -> 0x1001d3458
0x100a147b8: [ff 07][rel32=-8655662] -> 0x1001d348c
0x100a147c0: mangled 名 "Say" + 01 ref(-243540) -> 0x1009d9070 = ShelfLayout + "G" + 00      (10 B)
0x100a147ca: [ff 07][rel32=-8655612] -> 0x1001d34d0
```

⇒ 补证17 记的「26 B 循环」= **两个 8 B `0x07` 单元 + 一个 10 B mangled 名记录**（8+8+10），只是这段恰好成对出现（`[AnnotationType]`、`[AnnotationColor]`、`[ShelfLayout]` 这些数组类型各有 2 个 0x07 记录）；`0x100a14784` 正是其中第一个 `0x07` 单元的起点，**当然落在记录内**——它本来就是被 witness 直接引用的记录。三条 0x07 解引出的 `0x1001d339c / 0x1001d33e0 / 0x1001d3414` 全是 `r176_fstarts.json` 函数起点，与 §2.1 B 的判据 100% 吻合。

### 2.2 条目 2：`TargetGenericWitnessTable.PrivateData` 五目标真义（**闭合**）

**结论先行**：5 个目标地址 `0x100bb5fa0 / 0x100bb6020 / 0x100bb60a0 / 0x100bb7620 / 0x100bb76a0` **全部落在 `__DATA.__bss`**（`0x100bae9e0 .. 0x100bd8b08`，`r183_secs.json` 里 `fileoff=0 / flags=0x1` = `S_ZEROFILL`）。补证17 §四-2 读到的「ASCII 符号名文本」是**换算错误**：`__bss` 在文件里**没有内容**，按 `fileoff = vaddr - 0x100000000` 直读会静默落到 `__LINKEDIT` 里去，那 5 段 ASCII 其实是 **`LC_DYLD_CHAINED_FIXUPS`（file `0xbb0000..0xbd5f18`）里的 dyld 导入符号名字符串**。字段语义 ⇒ **零初始化、可写、internal linkage 的 `void*[N]` 全局**，与 `GenProto.cpp:2440-2444` 逐行吻合。

#### A. 字段偏移标定（复核补证17 §2.3 B，并给源码定义）

结构 `TargetGenericWitnessTable`（`r255_ABI_Metadata.h` = `/tmp/rt_dl/ABIMetadata.h:2680-2718`，本轮实读）：

| 偏移 | 字段 | 声明原文 |
|---|---|---|
| +0 | `uint16_t WitnessTableSizeInWords` | — |
| +2 | `uint16_t WitnessTablePrivateSizeInWordsAndRequiresInstantiation` | `getWitnessTablePrivateSizeInWords() = value >> 1`；`requiresInstantiation() = value & 0x01`（注释：**「This bit doesn't really mean anything. Currently, the compiler always sets it when emitting a generic witness table.」**） |
| +4 | `TargetCompactFunctionPointer<..., /*nullable*/ true> Instantiator`（`void(*)(TargetWitnessTable*, const TargetMetadata*, const void *const *instantiationArgs)`） | — |
| **+8** | **`RelativeDirectPointer<PrivateDataType> PrivateData`** ← **PrivateData 就是这个 rel32** | 注释原文：**「Private data for the instantiator. Out-of-line so that the rest of this structure can be constant. Might be null when building with -disable-preallocated-instantiation-caches.」** |

⇒ **12 B 布局 = 2+2+4+4**，`PrivateData` 在 **+8**（rel32，基准 = 字段自身地址）。补证17 的判读**正确**，本轮补上注释层语义。

#### B. 5 条记录逐字节（`r389c_priv.py`）

```
RawRepresentable rec=0x100981818 GWT@0x100981844  00 00 01 00 00 00 00 00 54 47 23 00 | sizeWords=0 priv=0 reqInst=1 instRel=0 privRel=2312020 -> 0x100bb5fa0
Hashable         rec=0x100981850 GWT@0x100981884  00 00 01 00 00 00 00 00 94 47 23 00 | sizeWords=0 priv=0 reqInst=1 instRel=0 privRel=2312084 -> 0x100bb6020
Equatable        rec=0x100981890 GWT@0x1009818ac  00 00 01 00 00 00 00 00 ec 47 23 00 | sizeWords=0 priv=0 reqInst=1 instRel=0 privRel=2312172 -> 0x100bb60a0
Encodable        rec=0x100982118 GWT@0x100982134  00 00 01 00 00 00 00 00 e4 54 23 00 | sizeWords=0 priv=0 reqInst=1 instRel=0 privRel=2315492 -> 0x100bb7620
Decodable        rec=0x100982140 GWT@0x10098215c  00 00 01 00 00 00 00 00 3c 55 23 00 | sizeWords=0 priv=0 reqInst=1 instRel=0 privRel=2315580 -> 0x100bb76a0
```

中文解释（以 `RawRepresentable` 为例）：`00 00` = `WitnessTableSizeInWords = 0`；`01 00` = `PrivateSizeInWordsAndRequiresInstantiation = 0x0001` ⇒ `priv = 0`、`reqInst = 1`；`00 00 00 00` = `Instantiator` rel=0（**null**，`/*nullable*/ true`）；`54 47 23 00` = `PrivateData` rel = `0x00234754` = 2312020，基准 = 0x10098184c ⇒ **`0x100bb5fa0`**。

#### C. 五目标节区归属（决定性）

```
0x100bb5fa0  __DATA.__bss  sect_base=0x100bae9e0 size=0x2a128 fileoff=0x0 flags=0x1  in_sec_off=0x75c0
0x100bb6020  __DATA.__bss  ... in_sec_off=0x7640  间距=0x80
0x100bb60a0  __DATA.__bss  ... in_sec_off=0x76c0  间距=0x80
0x100bb7620  __DATA.__bss  ... in_sec_off=0x8c40  间距=0x1580
0x100bb76a0  __DATA.__bss  ... in_sec_off=0x8cc0  间距=0x80
```

- `flags = 0x1` 的低 8 位 = **`S_ZEROFILL`**（`r183_secs.json` 第 6 列），`fileoff = 0` ⇒ 该节区**不占文件字节**，dyld 加载时按 `vmsize` 分配并**清零**。全镜像 `S_ZEROFILL` 节区只有 2 个：`__DATA.__bss`（`0x100bae9e0..0x100bd8b08`，size `0x2a128`）与 `__DATA.__common`（`0x100bd8b08..0x100bdb588`，size `0x2a80`）。
- 5 个目标的 `in_sec_off` = `0x75c0 / 0x7640 / 0x76c0 / 0x8c40 / 0x8cc0`，全部 32 B 对齐（末三位 `0x20/0x60/0xa0/0xc0` 组合 ⇒ 均 ≡ 0 mod 0x20）；相邻间距 `0x80`（第 4 个跨了 `0x1580`，是 `__bss` 里别的全局夹在中间）。

#### D. 「ASCII 文本」的来源（换算错误定位）

`fileoff = vaddr - 0x100000000` 只有落在**有文件内容的节区**里才成立。这 5 个 fileoff 恰好落进 `__LINKEDIT`（Mach-O 段表：`file 0xbb0000..0xccb240`），且落在 **`LC_DYLD_CHAINED_FIXUPS`**（`off 0xbb0000 size 0x25f18`）区间内：

```
0x100bb5fa0 -> fileoff 0xbb5fa0 -> SEG __LINKEDIT / LC_DYLD_CHAINED_FIXUPS
        63 66 43 00 5f 24 73 31 30 46 6f 75 6e 64 61 74 69 6f 6e 32 34 46 6c 6f  |cfC._$s10Foundation24Flo|
0x100bb6020 -> 32 34 46 6c 6f 61 74 69 6e 67 50 6f 69 6e 74 46 6f 72 6d 61 74 53 74 79  |24FloatingPointFormatSty|
0x100bb60a0 -> 6c 75 65 43 6f 64 69 6e 67 41 6e 64 4f 62 73 65 72 76 69 6e 67 50 41 41  |lueCodingAndObservingPAA|
0x100bb7620 -> 76 61 6c 53 69 6e 63 65 79 53 64 41 43 46 00 5f 24 73 31 30 46 6f 75 6e  |valSinceySdACF._$s10Foun|
0x100bb76a0 -> 61 74 69 6f 6e 34 44 61 74 65 56 31 67 6f 69 79 53 62 41 43 5f 41 43 74  |ation4DateV1goiySbAC_ACt|
```

把 5 段拼起来就是一条连续串：`…cfC\0_$s10Foundation24FloatingPointFormatStyleV7PercentV9precision… lueCodingAndObservingPA… valSince… ySdACF\0_$s10Foundation4DateV1go…iySbAC_ACt…` ⇒ 这是 **dyld 绑定符号名池（imports 字符串）**，逐个是**被导入的外部 Swift 符号**（`Foundation.FloatingPointFormatStyle.Percent.precision`、`Date` 等），与 Swift 一致性描述符毫无关系。**它们不是任何记录的 field**，也不是 GWT 的 Rel32 目标以外的结构。

#### E. 与源码的逐条吻合（判据）

| 源码判据 | 本轮实测 | 是否吻合 |
|---|---|---|
| `GenProto.cpp:2432-2444`：`new llvm::GlobalVariable(Module, privateDataTy, /*constant*/false, InternalLinkage, getNullValue(privateDataTy), symbolName)`，`privateDataTy = ArrayType::get(Int8PtrTy, NumGenericMetadataPrivateDataWords)` | 5 目标全在 `__DATA.__bss`（可写、零初始化）——`constant=false` 的零初始化全局必然落 `.bss`；`LC_SYMTAB` 3263 条 nlist 里 `n_value` 落在 `__bss` 区间（`0x100bae9e0..0x100bd8b08`）的符号 **0 条**（internal 符号已 strip）⇒ 无符号名可二次核对，亦无反例 | **吻合** |
| `NoPreallocatedInstantiationCaches` 关闭时 `addInt32(0)`（null）；打开时 `addRelativeAddress(privateData)` | 5 条 `privRel` 全为**非 0**（指向 `__bss`）⇒ 本镜像 **`NoPreallocatedInstantiationCaches = false`**，预分配缓存已发射 | **吻合** |
| `ABIMetadata.h:2703-2705`「Out-of-line so that the rest of this structure can be constant」 | 12 B 块本身在 `__TEXT.__const`（只读），PrivateData 外置到 `__bss` | **吻合** |
| `ABIMetadata.h:3484-3491`：`TargetGenericMetadataInstantiationCache { TargetPointer<Runtime,void> PrivateData[NumGenericMetadataPrivateDataWords]; }`，注释「must be guaranteed to be zero-initialized before it is first accessed」 | `__bss` 零填充满足 | **吻合** |
| `witnessTablePrivateSizeInWords = value >> 1` | 5 条全 `0`；**与 PrivateData 非空不矛盾**（`witnessTablePrivateSize` 描述的是**模板表**的额外私有字数，不是这个 cache 数组；`GenProto.cpp` 发不发这个全局只看 `NoPreallocatedInstantiationCaches`，不看 `witnessTablePrivateSize`） | **吻合** |

#### F. 佐证：`NumGenericMetadataPrivateDataWords` 造成的「0x80 间距」（强推断）

5 个目标相邻间距 `0x80`（第 1–3 个与第 4–5 个各成一组）⇒ **强推断**每个 cache 数组占 `0x80` B = **16 个指针字**，即 `NumGenericMetadataPrivateDataWords = 16`。**推断依据**：3 组独立相邻均差 `0x80` 且全 0x20 对齐；常量定义不在本机源码副本里（`rg NumGenericMetadataPrivateDataWords /tmp/irgen_dl /tmp/rt_dl` 只命中引用处，未命中定义）⇒ 常量数值本身**未证实**（需 Swift 源码 `include/swift/ABI/MetadataValues.h` 或 `lib/IRGen/GenProto.cpp` 上游头）。

**⇒ 条目 2 闭合**：`PrivateData` = `RelativeDirectPointer<void*[N]>` 指向 `__DATA.__bss` 里零初始化的 `TargetGenericMetadataInstantiationCache`（internal linkage、可写、加载时清零），用作**泛型 witness 表实例化缓存**；补证17 的「ASCII 符号名文本」是 `__bss` 无文件字节导致的 `__LINKEDIT`（`LC_DYLD_CHAINED_FIXUPS`）误读。更正见 §三-1。

### 2.3 条目 3：`swift_getWitnessTable` 的 x1 = `0x100b26d78` 定性（**闭合**）

**结论先行**：`0x100b26d78` 是**枚举 `txt_reader.BlockType` 的静态类型元数据**（`TargetEnumMetadata`）：`md[0] = 0x201` 是 **`MetadataKind::Enum`**（不是 `ConformanceFlags`、不是记录头），`md[-8]` = 其 ValueWitnessTable `0x100b26cf8`，`md[+8]` = 其 `TargetEnumDescriptor` `0x1009d90fc`（`name="BlockType"`）。4 个取用器全部用 **`adrp x1, 0x100b26000; add x1, x1, #0xd78`**（取地址，**不是 `ldr`**），即把静态元数据地址当第二实参。配合源码原型 `swift_getWitnessTable(const ProtocolConformanceDescriptor *conformance, const Metadata *type, const void * const *instantiationArgs)`（`Metadata.cpp:6447-6449`）⇒ **x0 = 一致性描述符、x1 = 遵从类型的类型元数据**，与运行时语义完全对齐。

#### A. 逐槽原文（`r389c_x1.py`，含 chained-fixup 解算）

```
0x100b26d68  0x0000000000000000  (literal)
0x100b26d70  0x0020000000b26cf8  rebase -> 0x100b26cf8   ; md[-8] = ValueWitnessTable
0x100b26d78  0x0000000000000201  (literal)               ; md[0]  = MetadataKind::Enum
0x100b26d80  0x00100000009d90fc  rebase -> 0x1009d90fc   ; md[+8] = TargetEnumDescriptor
0x100b26d88  0x0010000000026a70  rebase -> 0x100026a70   ; 下一张 VWT 的第 0 槽（相邻记录）
```

- `0x201`：`MetadataKind` 值，本镜像/工具链约定 `0x200 = Struct`、`0x201 = Enum`（`0x202 = Optional`，与 320–340 轮口径一致，`md[0]` 低 16 位即 kind）。
- `md[-8]` 解出的 VWT `0x100b26cf8` 逐槽（`r389c_x1.py` B 段）：`+0x00 → 0x100026a70`（initializeBufferWithCopyOfBuffer）、`+0x08 → 0x100026300`（destroy）、`+0x10/+0x20 → 0x100026a70`、`+0x30 → 0x1001dc95c`（getEnumTagSinglePayload）、`+0x38 → 0x1001dc83c`（storeEnumTagSinglePayload）、**`+0x40 Size = 1`、`+0x48 Stride = 1`**、`+0x50 Flags = 0x00200000` / `ExtraInhabitants = 0xfe`（254）。⇒ 与 `BlockType` 是 **1 字节、2 空 case、无载荷** 的枚举吻合：`Size=Stride=1`、`extraInhabitants=254`（= 256−2）自洽。
- `md[+8]` 解出的描述符 `0x1009d90fc`：`flags=0x52`（kind 18 = Enum）、`name@0x1009816d1 = "BlockType"`、`NumPayloadCasesAndPayloadSizeOffset = 0`、`NumEmptyCases = 2` ⇒ **2 case 无载荷枚举**（与 VWT 的 254 空余量一致）。

#### B. 5 条一致性记录的 `TypeRef` 都指向它（`r386a_proto2.py` + `r389c_x1.py` C 段）

| 一致性记录 | Protocol | `TypeRef` rel32 → 目标 | 类型 |
|---|---|---|---|
| `0x100981818` | `_$sSYMp` Swift.RawRepresentable | 358624 → **`0x1009d90fc`** | BlockType |
| `0x100981850` | `_$sSHMp` Swift.Hashable | 358568 → **`0x1009d90fc`** | BlockType |
| `0x100981890` | `_$sSQMp` Swift.Equatable | 358504 → **`0x1009d90fc`** | BlockType |
| `0x100982118` | `_$sSEMp` Swift.Encodable | 356320 → **`0x1009d90fc`** | BlockType |
| `0x100982140` | `_$sSeMp` Swift.Decodable | 356280 → **`0x1009d90fc`** | BlockType |

⇒ 5 条实为**同一个类型 `BlockType` 的 5 条一致性**（`RawRepresentable` + `Hashable` + `Equatable` + `Encodable` + `Decodable`，即 `enum BlockType: String, Codable, Hashable` 形态）。这也解释了为什么 4 个取用器的 x1 完全相同。

#### C. 4 处 x1 构造点（全量扫 `full.asm` 的 `adrp 0x100b26000` + `add x?,?, #0xd78`）

```
@1001d2ea8  adrp x1, 0x100b26000 / add x1, x1, #0xd78   （fn 0x1001d2e84 Decodable 取用器内）
@1001d2ee8  adrp x1, 0x100b26000 / add x1, x1, #0xd78   （fn 0x1001d2ec4 Encodable 取用器内）
@1001d33c4  adrp x1, 0x100b26000 / add x1, x1, #0xd78   （fn 0x1001d33a0 Equatable 取用器内）
@1001d6d6c  adrp x1, 0x100b26000 / add x1, x1, #0xd78   （fn 0x1001d6d48 RawRepresentable 取用器内）
```

命中 **4 处**，与补证17 §2.4 A 的 4 个取用器一一对应（`0x1001d2e84 / 0x1001d2ec4 / 0x1001d33a0 / 0x1001d6d48`）。全部是 `adrp+add` 组合（**取元数据对象地址**），不是 `ldr`（若是 GOT 槽 / witness 表会走 `ldr`）。调用点上 x2 没有被赋值（`bl` 前无 `x2` 赋值），因为 `swift_getWitnessTable` 对这三条（`BlockType` 非泛型、`PrivateData != nullptr`）走 `getNondependentWitnessTable(conformance, type)` 分支，`instantiationArgs` 用不到（`Metadata.cpp:6481-6484`：`if (typeDescription && !typeDescription->isGeneric() && genericTable->PrivateData != nullptr) return getNondependentWitnessTable(conformance, type);`）。

#### D. 参数语义对照（源码原文）

| 寄存器 | `Metadata.cpp:6447-6449` 形参 | 本镜像实参 | 说明 |
|---|---|---|---|
| x0 | `const ProtocolConformanceDescriptor *conformance` | `0x100981818 / 0x100981890 / 0x100982118 / 0x100982140` | 一致性描述符（`adrp+add`，∈ `__TEXT.__const`） |
| x1 | `const Metadata *type` | **`0x100b26d78`** | 遵从类型 `BlockType` 的静态类型元数据（`__DATA_CONST.__const`） |
| x2 | `const void * const *instantiationArgs` | 未设（无关） | 非泛型 + `PrivateData != nullptr` ⇒ 不进 `getCache` 分支 |

**否证「x1 = 条件要求的 instantiation args / 占位」**（补证17 §四-3 的候选）：`instantiationArgs` 是第 3 参；x1 的位置、取值形态（`0x201` kind 字 + `md[-8]` VWT + `md[+8]` 描述符）、4 处构造一致，只能是类型元数据。

### 2.4 条目 4：Hashable 一致性 `0x100981850` 的引用面（**闭合**）+ `delta=12/20` 零块定性（**闭合**）

**结论先行**：
1. `0x100981850` **确实零代码引用**（rel32 / adrp+add / fixups 三路全 0），唯一的合法相对引用是 `__swift5_proto` 槽 **`0x100ac3784`**（rel = −1318708）；另 1 处「rel32 命中」是 `__text` 指令字节的**非对齐假命中**。
2. 12 个 `delta=12/20` 类的「8 B 全零 + rel32」**不是空槽**（也不是 rel32==0 的零值占位）：它是 **12 B 的 `TargetModuleContextDescriptor`**——`Flags=0`（kind 0 = **Module**）、`Parent=0`（模块无父）、`Name` = rel32 → **模块名字符串**（`__C` / `txt_reader` / `ZIPFoundation` / `ReadiumZIPFoundation` / `ReadiumStreamer` / `CryptoSwiftResources`）。`delta=20` 的 5 个类再加 8 B 的 `TargetAnonymousContextDescriptor`（`Flags=0x42` kind 2、`Parent` rel=−16 → 该 Module）。**12 个 = 补证17 §2.2 E 直方图里的「全零 12」桶，一一对应**。

#### A. `0x100981850` 引用面三路扫描（`r389c_ref850.py`）

```
R1 全镜像 4 B 窗 rel32（步长 1 + 步长 4）
   0x100ac3784  [mod4=0]  __TEXT.__swift5_proto   raw=cc e0 eb ff  →  rel=-1318708 -> 0x100981850
   0x1005b0fbf  [mod4=any] __TEXT.__text          raw=91 08 3d 00   ← 假命中：0x1005b0fbf 落在
       1005b0fbc: mov x9, sp        (e9 03 00 91)
       1005b0c0: add x8, x8, #0xf   (08 3d 00 91)   ← 91 08 3d 00 是这两条指令的未对齐切片
R2 full.asm：adrp+add / adrp+ldr 指向 0x100981850 = 0 处
R3 r171_fixups.pkl：rebase / bind 目标 == 0x100981850 = 0 处
R4 __swift5_proto 段内（0x100ac33d8..0x100ac5118）命中 1 处 = 0x100ac3784（与本轮点名槽一致）
```

⇒ 与补证17 §2.4 一致且更强：**没有任何指令把 `0x100981850` 作为立即数/相对地址取用，也没有 GOT bind 指向它**；它只被 `__swift5_proto` 的**记录表**收录——记录类型 `TargetProtocolConformanceRecord = RelativeDirectPointer<TargetProtocolConformanceDescriptor<Runtime>, /*Nullable=*/false>`（`ABIMetadata.h:3059-3063`，恰好 4 B），段名源见 `GenDecl.cpp:4513-4517`（`__TEXT, __swift5_proto` / `swift5_protocol_conformances`）。运行时若要用它，只能走「扫 `__swift5_proto`」的路径（`swift_conformsToProtocol*` 系；本机副本可见 `MetadataLookup.cpp:2346` 的 `swift_conformsToProtocolCommon`、`MetadataLookup.cpp:1042` 的 `_searchConformancesByMangledTypeName`），**仍是推断**（见 §四）。

#### B. 零块逐类解码（`r389c_zero.py` W5 段，12/12 命中）

| 类 | desc | delta | 零块起点 | Flags(kind) | Parent | Name rel → 目标串 | 追加对象 |
|---|---|---|---|---|---|---|---|
| `BundleFinder#1` | `0x1009dc510` | 12 | `0x1009dc54c` | 0 (Module) | 0 | −313897 → `0x10098fb2b` = **`__C`** | — |
| `BundleFinder#2` | `0x1009dc934` | 12 | `0x1009dc970` | 0 | 0 | −311453 → `0x1009908db` = **`__C`** | — |
| `BundleFinder#3` | `0x1009e79ac` | 12 | `0x1009e79e8` | 0 | 0 | −289406 → `0x1009a0f72` = **`__C`** | — |
| `BundleFinder#4` | `0x1009e8060` | 12 | `0x1009e809c` | 0 | 0 | −286607 → `0x1009a2115` = **`__C`** | — |
| `Attribute` | `0x1009e1684` | 12 | `0x1009e1868` | 0 | 0 | −279380 → `0x10099d51c` = **`__C`** | — |
| `XmlTreeBuilder` | `0x1009e7024` | 12 | `0x1009e7100` | 0 | 0 | −289928 → `0x1009a0480` = **`__C`** | — |
| `HTMLDocument` | `0x1009e7388` | 12 | `0x1009e73fc` | 0 | 0 | −289391 → `0x1009a0995` = **`__C`** | — |
| `OpenLocks` | `0x1009d7228` | 20 | `0x1009d7264` | 0 | 0 | −384922 → `0x1009792d2` = **`txt_reader`** | `0x1009d7270` Anonymous |
| `ResourceBundleClass` | `0x1009dc4c0` | 20 | `0x1009dc4fc` | 0 | 0 | −313844 → `0x10098fb10` = **`ZIPFoundation`** | `0x1009dc508` Anonymous |
| `RegexConstants` | `0x1009e795c` | 20 | `0x1009e7998` | 0 | 0 | −289360 → `0x1009a0f50` = **`ReadiumZIPFoundation`** | `0x1009e79a4` Anonymous |
| `SharedMutableValue` | `0x1009e7fd4` | 20 | `0x1009e804c` | 0 | 0 | −286556 → `0x1009a20f8` = **`ReadiumStreamer`** | `0x1009e8058` Anonymous |
| `XChaCha20Worker` | `0x1009ea33c` | 20 | `0x1009ea390` | 0 | 0 | −269512 → `0x1009a86d0` = **`CryptoSwiftResources`** | `0x1009ea39c` Anonymous |

原始字节 3 例（点名要求）：

```
BundleFinder#1（delta=12，7 个同族之一）
  0x1009dc54c: 00 00 00 00 00 00 00 00 d7 35 fb ff   ← Flags=0 / Parent=0 / Name rel=-313897
  0x1009dc558: 11 00 02 00 f0 ff ff ff cf 35 fb ff   ← 下一描述符 __sFILE：flags=0x20011 kind=17(Struct)
                                                        Parent rel=-16 → 0x1009dc54c（= 上面的 Module）
OpenLocks（delta=20）
  0x1009d7264: 00 00 00 00 00 00 00 00 66 20 fa ff   ← Module "txt_reader"（12 B）
  0x1009d7270: 42 00 00 00 f0 ff ff ff               ← Anonymous：Flags=0x42 kind=2，Parent rel=-16 → 0x1009d7264
  0x1009d7278: 50 00 00 00 f4 ff ff ff ...           ← PublicationXML（class，Parent rel=-12 → 0x1009d7270 匿名）
XmlTreeBuilder（delta=12，与补证17 点名地址一致）
  0x1009e7100: 00 00 00 00 00 00 00 00 78 93 fb ff   ← Module "__C"（Name rel=-289928 → 0x1009a0480）
  0x1009e710c: 11 00 06 00 d0 ff ff ff ...           ← FileAttributeKey（struct，Parent → 0x1009e7100）
```

判据（**闭合**）：
- 3 个 u32 组成 `{Flags, Parent, Name rel}` = 12 B，**正是 `TargetContextDescriptor` 的 Module 形态**（`ContextDescriptorKind::Module = 0`，Module 无父、有 Name）；`Name` 解出的 12/12 都是**模块名字符串**（`__C` 是 Clang 导入模块）⇒ 结构定死。
- **不是空槽**：空槽（补证16 §2.4 C）是 vtable 里的 8 B `{Flags=0, Impl rel32=0}`，其 rel32 **必为 0**；这里第 3 个 u32（rel32）**全部非 0**（−269512 … −384922），且解出的目标全是模块名串。
- **不是「保留槽 / 0 值 rel」**（补证17 §四-6 的候选 (a)）——否证。
- `delta=20` 的 5 类多出的 8 B 全是**逐字节同值** `42 00 00 00 f0 ff ff ff`（kind 2 Anonymous，Parent=−16 指回 Module）；`delta=12` 的 7 类没有它。
- 与 §2.2 的关系：这 12 个正好 = 补证17 §2.2 E 「首 u32 kind 直方图：全零 **12**」全桶 ⇒ **补证17 §2.2 C 的强推断升级为事实**：残余正 delta 就是「紧随其后的未登记 context descriptor」，其中最整齐的一块是 **Module 上下文描述符**（+ 可选 Anonymous）。

#### C. 与 12 个数的自洽校验

补证17 §2.2 E：`delta=12` **8** 个（7 个 `00×8+rel32` + 1 个 `41 00 00 00` Extension = `StreamReader`）、`delta=20` **5** 个。本轮 12 个「全零 kind」= 7 + 5 = 12 ✔；`StreamReader`（kind 1 = Extension）不在这 12 个里 ✔。⇒ 分母、桶、名单三方一致。

## 三、更正（旧报告修正）

| 编号 | 旧口径（出处） | **本轮更正** | 依据 |
|---|---|---|---|
| **更正 1** | 补证17 §四-1 / §2.3 C「`0x100a14784` 处的 8 B 块（`ff 07 16 ec 7b ff 00 00`）首字节 `0xff` 不是合法 mangled 流起点，读不出任何名字，语义未证实；候选 (a) 奇数位不是 clean bit (b) 专用解码器」 | **是 `__swift5_typeref` 的 `0x07` 关联一致性访问函数记录**：`[0xFF 前缀][0x07][rel32][00 00]`；`0xFF` 恰恰是运行时 `if (*mangledNameBase == '\xFF') ++mangledNameBase;` 要求跳过的 1 B 前缀；奇数低 bit = `ProtocolRequirementFlags::AssociatedTypeMangledNameBit`（**不是「清位标记」而是正式标志位**）。`rel32` @`0x100a14786` = −8655850 → `0x1001d339c`（r176 函数起点）= `b 0x1001d33a0`（BlockType: Equatable 见证表取用器，内含 `swift_getWitnessTable(0x100981890, 0x100b26d78)`） | §2.1 A/B/C；`Metadata.cpp:7153-7190`；`r389c_wit0.py` |
| **更正 2** | 补证17 §2.4 A 表「Equatable 取用器 `0x1001d33a0` 调用者 **0**」 | **有调用者，但不在静态 `bl` 图里**：它被 `0x07` typeref 记录（`0x100a14784`）以相对引用指向，由运行时 `swift_getAssociatedConformanceWitnessSlowImpl` 的 `witnessFn(...)` 间接调用；`0x1001d339c` 的 `b 0x1001d33a0` 就是这条跳板 | §2.1 C |
| **更正 3** | 补证17 §四-2 / §2.3 B「`PrivateData` 五个解算目标的内容都是 ASCII 符号名文本，与 `GenProto.cpp` 期望的零初始化 `void*[N]` 全局不符 ⇒ 语义未证实」 | **读错了地方**：`0x100bb5fa0/…/0x100bb76a0` 在 **`__DATA.__bss`（S_ZEROFILL，fileoff=0）**，按 `fileoff = vaddr − 0x100000000` 直读会落到 `__LINKEDIT` 的 `LC_DYLD_CHAINED_FIXUPS`（导入符号名池）；那串 ASCII 是 dyld 的 `_$s10Foundation24FloatingPointFormatStyle…` 等**被导入符号名**，与 GWT 无关。真值 = 零初始化可写全局（`constant=false`、`InternalLinkage`、`getNullValue`）⇒ **与源码逐行吻合，未证实项撤销** | §2.2 C/D/E；`r389c_priv.py` |
| **更正 4** | 补证17 §四-3 / §2.4 D「x1 = `0x100b26d78`（u64=`0x201`）未定性，候选：条件要求的 instantiation args / 第三参数占位」 | **x1 = `BlockType` 静态类型元数据**：`md[0]=0x201`= `MetadataKind::Enum`；`md[-8]`= VWT `0x100b26cf8`（Size/Stride=1、Flags `0x00200000`、extra `0xfe`）；`md[+8]`= `0x1009d90fc` = `BlockType` `TargetEnumDescriptor`；4 处 `adrp+add` 构造点全对上。`instantiationArgs` 是**第三参 x2**（本路径未设） | §2.3 A/C/D；`r389c_x1.py` |
| **更正 5** | 补证17 §四-6「12 个 `delta=12/20` 类中『8 B 全零 + rel32』疑为保留槽或 `rel32==0` 的空槽（与补证16 §2.4 C 同构）」 | **都是 12 B 的 `TargetModuleContextDescriptor`**（`Flags=0` kind 0 Module / `Parent=0` / `Name` rel32 → 模块名串），**rel32 全部非 0**；`delta=20` 再跟 8 B Anonymous（`0x42` kind 2，Parent=−16）。否证「空槽 / 保留槽」 | §2.4 B |
| **更正 6** | 补证17 §2.2 E 直方图「首 u32 kind = 全零 **12**」（当时未命名，只知低 5 位 kind=0） | 该桶 12 个**逐个定名**为 Module 上下文描述符，并解出模块名（`__C`×7 等）；与 `delta=12`(8)/`delta=20`(5) 桶自洽 | §2.4 B/C |

## 四、未证实

1. **`BlockType: Hashable` 一致性的运行时进入点（从代码到 `0x100981850` 的那一步）**：本轮把引用面钉死为「零代码引用，只有 `__swift5_proto` 槽 `0x100ac3784`」（§2.4 A）。推断（**未证实**）：实际走 `swift_conformsToProtocol` / `ConformanceLookupTable` 的 `__swift5_proto` 扫描，或由某处泛型要求（`T: Hashable`）在实例化时按一致性描述符求解后传入 `swift_getWitnessTable`。判据：lldb 断 `0x100981850` 被读、或 `swift_conformsToProtocol(type, protocol)` 返回非空；静态侧可再查 `swift_conformsToProtocol` 在本镜像的调用点。
2. **`NumGenericMetadataPrivateDataWords` 的数值**：由 3 组 PrivateData 目标**间距恒 `0x80`**（`0x100bb5fa0/20/a0`、`0x100bb7620/a0`）强推断为 **16 字（128 B）**；但 `rg NumGenericMetadataPrivateDataWords` 在本机源码副本只命中引用、未命中定义（定义在 Swift 上游 `ABI/MetadataValues.h` 或 `IRGen` 头）。⇒ 数值本身**未证实**（旁证：`Metadata.cpp:6069` 的 `static_assert(sizeof(LazyGenericWitnessTableCache) <= sizeof(GenericWitnessTable::PrivateDataType))` 要求该数组 ≥ 缓存结构尺寸）。
3. **`PrivateData` 在本镜像真的被当 `std::atomic<WitnessTable*>` 缓存用**：由 `Metadata.cpp:6481-6484`（`!typeDescription->isGeneric() && genericTable->PrivateData != nullptr` ⇒ `getNondependentWitnessTable`，其 `assert(conformance->getGenericWitnessTable()->PrivateData != nullptr)`）与 `BlockType` 描述符 `flags=0x52`（bit7 `IsGeneric`=0）推出 ⇒ **源码强推断**；`PrivateData` 的内存是 `__bss`，文件里看不到初值，**无动态证据**。
4. **`delta=20` 里多出的 8 B Anonymous（`42 00 00 00 f0 ff ff ff`）为何只出现在 5 个类后**：结构（kind 2 Anonymous，Parent=−16 指回 Module）已定；「为什么 `OpenLocks` 等 5 个类是 Module→Anonymous→类，而 7 个类是 Module→（C 类型 Struct）／Module→类」的编译器规则**未证实**（推断与 Swift 侧对 Clang 模块/文件私有上下文的匿名包装有关）。
5. **`0x1001d339c`/`0x1001d33a0` 被 `witnessFn(assocType, conformingType, wtable)` 调用时的实参**：源码调用为三参，而被调函数只用 0 个实参（直接返回缓存表）⇒ 不冲突；但 `swift_ptrauth` 关闭与否、返回值缓存槽 `0x100b73a98` 的写入时机（首调）属**运行时行为**，静态只能确认初值为 0（`__DATA`）与 `stlr` 回写。

## 五、本轮新脚本清单（均放 `/tmp/txtr/`，前缀 `r389c_`）

| 文件 | 说明 | 关键产物 |
|---|---|---|
| `r389c_mem.py` | 公共只读工具：vaddr→节区（`r183_secs.json` 43 节）、hex dump、**fileoff→节区**（暴露 `__bss` zerofill 误读）、`r171_fixups.pkl` 查询 | `sec/hex/foff/fix` 4 子命令 |
| `r389c_ptrs.py` | 8 B 槽渲染器（原值 + chained-fixup rebase/bind 注释） | 用于认出 `0x100b26d78` 前后的 metadata/VWT 交替结构 |
| `r389c_priv.py` | 条目 2：GWT 12 B 复核 + 5 个 PrivateData 目标节区归属 + 误读源（Mach-O 段表 / `LC_DYLD_CHAINED_FIXUPS`）定位 | 5/5 落 `__DATA.__bss`；fileoff→`__LINKEDIT` |
| `r389c_wit0.py` | 条目 1：Hashable witness 列表、Impl 逐级解码（清 bit→跳 `0xFF`→`07`+rel32）、周边 typeref 记录顺序解析、目标函数反汇编、RawRepresentable 对照 | `0x100a14785`→`0x1001d339c`；26 B = 8+8+10 |
| `r389c_x1.py` | 条目 3：`0x100b26d78` 作为 `TargetEnumMetadata` 全字段解码 + VWT 逐槽 + 5 条一致性 TypeRef + 全量 `adrp+add` 构造点 | `0x201`=Enum kind；4 处构造点 |
| `r389c_ref850.py` | 条目 4a：`0x100981850` 的 rel32（步长 4/1）/ adrp+add / fixups / `__swift5_proto` 四路扫描 | 仅 `0x100ac3784`；假命中 `0x1005b0fbf` |
| `r389c_zero.py` | 条目 4b：12 个 `delta=12/20` 类的 walk（hdr/VTableOffset/VTableSize/end/delta）+ 尾随区逐 u32 dump + Module/Anonymous 解码 + 下一描述符 parent 回指校验 | 12/12 Module；5 个 Anonymous |

```bash
cd /tmp/txtr
python3 r389c_priv.py                  # 条目2：PrivateData 五目标
python3 r389c_wit0.py                  # 条目1：Hashable witness#0
python3 r389c_x1.py                    # 条目3：x1 = 0x100b26d78
python3 r389c_ref850.py                # 条目4a：0x100981850 引用面
python3 r389c_zero.py                  # 条目4b：delta=12/20 零块
python3 r389c_ptrs.py 0x100b26d40 0x100b26d90   # 辅助：0x201 上下文
```

（报告完 · 第 389 轮 C 支 · 补证18）
