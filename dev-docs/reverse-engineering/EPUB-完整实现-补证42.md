# 静页阅读反汇编取证 · EPUB 完整实现 补证42（第 389 轮 A 支）

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（上界 0x100977344）；函数边界只用 `/tmp/txtr/r176_fstarts.json`
- 承接：`EPUB-完整实现-补证41.md` §四 未证实 1 / 2 / 3 / 5
- 本轮点名（4 条，只做这 4 条）：
  1. `0x1004f4c30` 的两个宿主 struct 定名（补证41 §四-1）
  2. `Role`(0x1009ddd50) 与 `ReadiumWebPubParserError`(0x1009e8ad4) 的载荷类型串（补证41 §四-3）
  3. `protocolRequiresWitnessTable` 源码（补证41 §四-2）
  4. runtime 符号参数序（补证41 §四-5）+ `EPUBCanvasSnapshot` size

---

## 方法

- 每条结论给「地址 + 指令/字节原文 + 中文解释」，分入「闭合 / 强推断 / 未证实」。
- 规则沿用任务书：FOV_byte = md+0x10+8×NumKeyArguments；小串最高字节 = (判别<<4)|长度；symref 0x01/0x02；常量串指针 = 字符起点−0x20；TypeLayout 24 B。
- 本轮新写的 FieldDescriptor 解码器 `r389a_ty2.py` 已按补证41 §三-8 改口径：**字段名按 NUL 结尾 C 串读**（不再用 r385b_ty.py 的 smol 串规则）。
- 新脚本前缀 `r389a_`，产物 `/tmp/txtr/r389a_*`。不碰 `/tmp/vr-tools`，不改 `进度.md`。

---

## 一、结论汇总

| # | 点名条目 | 结论 | 节 |
|---|---|---|---|
| 1 | `0x1004f4c30` 的两个宿主 struct 定名 | **闭合**。两个宿主 = **`ImageContentElement`**（desc `0x1009ddcd8`，补全函数 **`0x1004f3fec`**）与 **`SVGContentElement`**（desc `0x1009ddd00`，补全函数 **`0x1004f4c18`**）。补证41 用来反查的 `0x1004f4000` / `0x1004f4c2c` **不是函数起点**，只是这两个函数末尾的 `b 0x1004f4c30`（共用尾跳 helper），所以 r386b_rec3 扫 completer 槽 0 命中。`GOT 0x100b1c528` = `_$sBbWV`（Builtin.BridgeObject 的 VWT），`+0x40` 是其 `size` 槽 ⇒ 该字段布局 = 单字引用型。4 条 24 B 记录全部定名：`0x100995ec8`=`Link`(184 B)、`0x100995f48`=**`String`**、`0x100995f18`=**`Optional<String>`**、`0x1009a3af0`=**`Optional<any Error>`**、`0x1009a3b08`=**`String`**。 | §2.1 |
| 2 | `Role` / `ReadiumWebPubParserError` 载荷类型串 | **闭合**。`Role` = `heading(level: Int)` / `quote((referenceUrl: URL?, title: String?))` / `body` / `footnote`；`ReadiumWebPubParserError` = `parseFailure((url: URL, any Error?))` / `missingFile((path: String))`。`_swift_getTupleTypeLayout2` 第 2 元素：`Role` 侧 = `0x100995f18` = `Optional<String>`（配 elt0 = `Optional<URL>` 访问器 `0x1004f6608`）；`ReadiumWebPubParserError` 侧 = `0x1009a3af0` = `Optional<any Error>`（配 elt0 = `URL` 访问器 `0x1009724e8`）。 | §2.2 |
| 3 | `protocolRequiresWitnessTable` 源码 | **闭合**。`include/swift/SIL/TypeLowering.h:996-1002`（`isMarkerProtocol()` 先 false，否则转发自由的 `swift::protocolRequiresWitnessTable`）+ `include/swift/ABI/ProtocolDispatchStrategy.h:41-49`（`ObjC → false`，`Swift → true`）+ `lib/SIL/IR/TypeLowering.cpp:4370-4377`（`P->isObjC() ? ObjC : Swift`）。⇒ 判定条件 = 「kind 0 且协议不是 @objc、不是 marker」。本镜像 15/15 kind0 全 `key=1`，R0 口径不变。 | §2.3 |
| 4 | runtime 符号参数序 + `EPUBCanvasSnapshot` size | **闭合**。`swift_getTupleTypeLayout2(TypeLayout*, const TypeLayout*, const TypeLayout*)`（`include/swift/Runtime/Metadata.h:648-650`，返回值 = 第 2 元素偏移）、`swift_initStructMetadata(StructMetadata*, StructLayoutFlags, size_t, const TypeLayout *const *, uint32_t*)`（同文件 `:670-675`）、`swift_initEnumMetadataMultiPayload(EnumMetadata*, EnumLayoutFlags, unsigned, const TypeLayout *const *)`（`stdlib/public/runtime/Enum.cpp:383-387`）。逐符号寄存器用法与本镜像调用点完全对齐。`EPUBCanvasSnapshot`（desc `0x1009d82b8`）：静态 VWT `0x100b22578`，**size = stride = 0x28 = 40**，flags `0x02030007`，xi `0x7fffffff`，align 8 = `image: UIImage`(8) + `frame: CGRect`(32)。 | §2.4 |

**未证实共 1 条**（§四）：IRGen 为什么对 `Array<ContentAttribute>` 字段复用 `_$sBbWV`（Builtin.BridgeObject）的 VWT 作布局来源（现象已逐字取证，动机未在源码定位）。

---

## 二、逐条证据

### 2.1 条目 1：`0x1004f4c30` 的两个宿主 struct（闭合）

#### 2.1.1 更正前提：`0x1004f4000` / `0x1004f4c2c` 不是函数起点

`r176_fstarts.json` 在该区间的函数起点（十进制转十六进制后筛选）：

```
0x1004f3cd4 0x1004f3fd4 0x1004f3fe0 0x1004f3fec   ← 有 0x1004f3fec，没有 0x1004f4000
0x1004f4004 0x1004f4230 ... 0x1004f4c18 0x1004f4c30   ← 有 0x1004f4c18，没有 0x1004f4c2c
```

`r386b_fn.py` 抽函数全文（逐字）：

```
== fn 0x1004f3fec..0x1004f4004  (6 instrs)
1004f3fec: adrp x8, 0x100b1c000
1004f3ff0: ldr  x8, [x8, #0x528]        ; x8 = GOT 0x100b1c528 的内容 = &_$sBbWV
1004f3ff4: adrp x3, 0x100995000
1004f3ff8: add  x3, x3, #0xec8          ; x3 = 0x100995ec8
1004f3ffc: add  x4, x8, #0x40           ; x4 = &_$sBbWV.size（TypeLayout*）
1004f4000: b    0x1004f4c30             ; 尾跳共用 helper

== fn 0x1004f4c18..0x1004f4c30  (6 instrs)
1004f4c18: adrp x8, 0x100b1c000
1004f4c1c: ldr  x8, [x8, #0x528]
1004f4c20: adrp x4, 0x100995000
1004f4c24: add  x4, x4, #0xf48          ; x4 = 0x100995f48
1004f4c28: add  x3, x8, #0x40           ; x3 = &_$sBbWV.size
1004f4c2c: b    0x1004f4c30
```

⇒ 两个「thunk」就是两个补全函数的全部函数体（save-reg 都没有，直接准备 x3/x4 后尾跳）。补证41 之所以在 `__swift5_types` 的 completer 槽里 0 命中，是因为它拿的是 `b` 指令地址而不是函数起点。

按 `r176_fstarts.json` 起点重新做 completer 槽反查（复用 `r386b_rec3.py` 的描述符枚举口径：非泛型 `mi==1` 取 `desc+0x24`/class `+0x34`，泛型取 `DefaultInstantiationPattern+4`）：

```
completer 0x1004f3fec -> desc 0x1009ddcd8 ImageContentElement  flags=0x10051 (desc+0x24)
completer 0x1004f4c18 -> desc 0x1009ddd00 SVGContentElement    flags=0x10051 (desc+0x24)
```

#### 2.1.2 两个宿主的 FieldDescriptor（`r389a_ty2.py --fields`，字段名按 C 串）

```
desc 0x1009ddcd8 ImageContentElement flags=0x10051 kind=struct  FD=0x100aac390 recsize=0xc NumFields=4
  0 flags=0x0002 locator       stream@0x100a8c3a4  <SR1 0x1009dd650 (struct,Locator)>
  1 flags=0x0002 embeddedLink  stream@0x100a8c298  <SR1 0x1009dd5dc (struct,Link)>
  2 flags=0x0002 attributes    stream@0x100a8c76a  Sa y<SR1 0x1009dddd0 (struct,ContentAttribute)>G   = Array<ContentAttribute>
  3 flags=0x0002 caption       stream@0x100a8bb72  SS Sg                                            = String?

desc 0x1009ddd00 SVGContentElement flags=0x10051 kind=struct  FD=0x100aac3d0 recsize=0xc NumFields=4
  0 flags=0x0002 locator       stream@0x100a8c3a4  <SR1 0x1009dd650 (struct,Locator)>
  1 flags=0x0002 attributes    stream@0x100a8c76a  Sa y<SR1 0x1009dddd0 (struct,ContentAttribute)>G   = Array<ContentAttribute>
  2 flags=0x0002 svg           stream@0x100a8e1b4  SS                                               = String
  3 flags=0x0002 caption       stream@0x100a8bb72  SS Sg                                            = String?
```

（`Sa` = `Swift.Array`（`r321_mangling.rst:649-650`：`standard-substitutions ::= 'S' KNOWN-TYPE-KIND`、`KNOWN-TYPE-KIND ::= 'a' // Swift.Array`；同表 `:652` `'b'` = `Swift.Bool`），`y … G` = bound-generic-args 包裹；`SS` = `Swift.String`；`Sg` = `Optional` 后缀、`Sq` = `Swift.Optional` 名义类型；标签在类型之后为**实测口径**（mangling.rst 未给 tuple-element 文法，本轮用 6 条已知字段/载荷交叉校准：`Sg12referenceUrl_`↔`referenceUrl: URL?`、`SS4path_`↔`path: String`、`Si5level_`↔`level: Int`）。）

#### 2.1.3 布局槽与字段一一对上

helper `0x1004f4c30`（`r386b_fn.py`，33 条指令）：

```
1004f4c44: mov  x20, x4                  ; x20 = x4（第 2 个可变布局入参）
1004f4c48: mov  x21, x3                  ; x21 = x3（第 1 个可变布局入参）
1004f4c4c: mov  x19, x0                  ; x19 = metadata
1004f4c50: mov  w0, #0x13f               ; MetadataRequest = 0x13f = state 0x3f(LayoutComplete)|NonBlocking(0x100)
1004f4c54: bl   0x1004bdc00              ; → Locator 的 metadata（见 2.1.4）
1004f4c58: cmp  x1, #0x3f                ; MetadataResponse::State > LayoutComplete → 失败
1004f4c5c: b.hi 0x1004f4c9c
1004f4c60: ldur x8, [x0, #-0x8]          ; Locator 的 VWT
1004f4c64: add  x8, x8, #0x40            ; &LocatorVWT.size = Locator 的 TypeLayout
1004f4c68: stp  x8, x21, [sp]            ; fieldTypes[0]=Locator, fieldTypes[1]=x3
1004f4c6c: adrp x8, 0x100995000
1004f4c70: add  x8, x8, #0xf18           ; 0x100995f18
1004f4c74: stp  x20, x8, [sp, #0x10]     ; fieldTypes[2]=x4, fieldTypes[3]=0x100995f18
1004f4c78: mov  x3, sp                   ; x3 = fieldTypes
1004f4c7c: add  x4, x19, #0x10           ; x4 = md+0x10（非泛型 FOVOff=2 字）
1004f4c80: mov  x0, x19
1004f4c84: mov  w1, #0x100               ; StructLayoutFlags = 0x100
1004f4c88: mov  w2, #0x4                 ; numFields = 4
1004f4c8c: bl   0x100976fb8              ; _swift_initStructMetadata(md, 0x100, 4, fieldTypes, md+0x10)
```

| 宿主 | fieldTypes[0] | [1] | [2] | [3] |
|---|---|---|---|---|
| `ImageContentElement`（0x1004f3fec：x3=0x100995ec8，x4=&BbWV.size） | `Locator` | `0x100995ec8` = **`Link`** | `&_$sBbWV.size` = **`Array<ContentAttribute>`** | `0x100995f18` = **`String?`** |
| `SVGContentElement`（0x1004f4c18：x3=&BbWV.size，x4=0x100995f48） | `Locator` | `&_$sBbWV.size` = **`Array<ContentAttribute>`** | `0x100995f48` = **`String`** | `0x100995f18` = **`String?`** |

字段名/类型与布局指针**逐槽吻合**（4/4 × 2），且两个宿主都复用同一条 `0x100995f18`（都为 `caption: String?`），这就是它与 `0x100995f48` 在常量区相邻的原因。

#### 2.1.4 三条 24 B 记录 + 一条 VWT 槽的定量复核

```
0x100995ec8  size=0xb8 stride=0xb8 flags=0x02030007 xi=0x7fffffff   （非 POD|非内联|可依赖寻址|align 8）
0x100995f18  size=0x10 stride=0x10 flags=0x02210007 xi=0x7ffffffe   （非 POD|有 enum 见证|可依赖寻址|align 8）
0x100995f48  size=0x10 stride=0x10 flags=0x00010007 xi=0x7fffffff   （非 POD|align 8）
0x1009a3af0  size=0x8  stride=0x8  flags=0x00210007 xi=0x7ffffffe
0x1009a3b08  size=0x10 stride=0x10 flags=0x00010007 xi=0x7fffffff
```

- `r387c_fov.py desc 0x1009dd5dc` → `Link (184, 184, 8, 静态 VWT@0x100b368d8)` ⇒ **0x100995ec8 的 size 0xb8=184 正是 `Link`**，与 image 宿主的 `embeddedLink: Link` 对应（闭合）。
- `0x100995f48` 与 `0x1009a3b08` 内容完全相同（`String` 布局：16 B 非 POD、xi = 上界），分别落在 `SVGContentElement.svg: String` 与 `ReadiumWebPubParserError.missingFile.path: String`（§2.2）。
- `xi` 口径：`/tmp/rt_dl/Enum.cpp:415` / `:482` 的 `std::min(numExtraInhabitants, unsigned(ValueWitnessFlags::MaxNumExtraInhabitants))`（`MaxNumExtraInhabitants = 0x7FFFFFFF`，`r386b_MetadataValues.h:183`）⇒ `0x7fffffff` = 上界（无额外栖息位/占满 tag 字节）；`0x7ffffffe` = 上界−1（单载荷 Optional 借用 Wrapped 的空余位，扣掉 nil 一格）——这两条与「`0x100995f18` / `0x1009a3af0` 都是 Optional」自洽（后者为强推断，依据 = §2.2 的 mangled 串）。

`GOT 0x100b1c528` 的绑定（`r358_binds.json`）：`_$sBbWV` = `$s` + `Bb` + `WV`；
`/tmp/rt_dl/KnownMetadata.cpp:119` `using Bb = BridgeObjectBox;`（同区 :114 `Bo = SwiftRetainableBox`、:117 `Bp = RawPointerBox`、:126 `Bj = RawPointerBox`）⇒ 这是 **Builtin.BridgeObject** 的值见证表，`+0x40` = 其 `size` 槽（8 B）。它在本镜像被 20 余个 GOT 槽共享（`0x100b1c528`、`0x100b26868`、`0x100b29c40`、`0x100b2d448`、`0x100b36478`…），是 IRGen「用 KnownMetadata 的 VWT 顶替已知形状字段布局」的既有写法，不是外部分析弄错。

#### 2.1.5 元数据访问器 `0x1004bdc00` = `Locator`（不是未知类型）

```
1004bdc00: mov  x8, x0
1004bdc04: adrp x9, 0x100b84000
1004bdc08: ldr  x0, [x9, #0xae0]     ; 缓存槽 0x100b84ae0（singleton metadata cache）
1004bdc0c: cbz  x0, 0x1004bdc18
1004bdc10: mov  x1, #0x0             ; state = Complete(0)
1004bdc14: ret
1004bdc18: stp  x29, x30, [sp, #-0x10]!
1004bdc20: adrp x1, 0x1009dd000
1004bdc24: add  x1, x1, #0x650       ; x1 = 0x1009dd650 = Locator 的 TypeContextDescriptor
1004bdc28: mov  x0, x8               ; x0 = 传入的 MetadataRequest
1004bdc2c: bl   0x100976eec          ; = _swift_getSingletonMetadata（r368_stubmap.json，GOT 0x100b1db00）
```

- `0x1009dd650`：`flags=0x10051`、kind 17 struct、名 `Locator`、NumFields=5；字段 `href: AnyURL`(0x1009e0ce4)、`mediaType: MediaType`(0x1009dfb84)、`title: String?`、`locations: Locations`(0x1009dd678)、`text: Text`(0x1009dd694)（`r389a_ty2.py --fields 0x1009dd650`）。
- `w0=0x13f` 是 **MetadataRequest 位域**（`r386b_MetadataValues.h:2572-2600`：`State_bit=0, State_width=8, NonBlocking_bit=8`）⇒ `0x3f` = `MetadataState::LayoutComplete`（`:2545`），`0x100` = NonBlocking 位；返回的 `x1` 是 `MetadataResponse::State`，`cmp x1,#0x3f` 即「比 LayoutComplete 更差（`Abstract=0xFF`，`:2556`）就失败」。补证41 把 `w0=0x13f` 说成「取某个嵌套类型元数据」的编号——口径更正为请求位域（结论类型不变）。
- `0x1004bdc00` 的调用点在 `full.asm` 里有数百处（`1004bdc4c`、`1004bdc98`、`10046da90`、`100121edc`…）⇒ 它是 `Locator` 的共享访问器，单看调用点无法定宿主；宿主靠 completer 槽定（§2.1.1）。

---

### 2.2 条目 2：`Role` 与 `ReadiumWebPubParserError` 的载荷类型串（闭合）

#### 2.2.1 两个 enum 的 FieldDescriptor 全表（`r389a_ty2.py --fields`）

```
desc 0x1009ddd50 Role flags=0x10052 kind=enum FD=0x100aac450 recsize=0xc NumFields=4
  0 flags=0x0000 heading      name@0x100a9abea stream@0x100a8c8b4  Si 5level_ t            → (level: Int)
  1 flags=0x0000 quote        name@0x100a9abf2 stream@0x100a8c746  <SR2 URL>Sg 12referenceUrl_ SS Sg 0A5Title t
                                                                     → (referenceUrl: URL?, title: String?)
  2 flags=0x0000 body         name@0x100a9abf8 stream@0             无载荷
  3 flags=0x0000 footnote     name@0x100a9abfd stream@0             无载荷

desc 0x1009e8ad4 ReadiumWebPubParserError flags=0x10052 kind=enum FD=0x100ab317c recsize=0xc NumFields=2
  0 flags=0x0000 parseFailure name@0x100aa0490 stream@0x100a917c4  <SR2 URL> 3url_ <SR2 ErrorMp>_p Sg t
                                                                     → (url: URL, any Error?)
  1 flags=0x0000 missingFile  name@0x100aa049d stream@0x100a910be  SS 4path_ t             → (path: String)
```

（原始字节复核：`0x100a8c8b4` = `53 69 35 6c 65 76 65 6c 5f 74 00` = `Si5level_t`；`0x100a8c746` = `02 11 cd 08 00 | 53 67 | 31 32 "referenceUrl" 5f | 53 53 53 67 | 30 41 35 54 69 74 6c 65 | 74`；`0x100a917c4` = `02 93 7c 08 00 | 33 75 72 6c 5f | 02 b1 be 08 00 | 5f 70 | 53 67 | 74`；`0x100a910be` = `53 53 | 34 70 61 74 68 5f | 74`。）

口径说明（本轮校准）：**标签写在类型之后**（`<类型> <长度>label_`），所以 `Sg12referenceUrl_` = `referenceUrl: URL?`、`SS4path_` = `path: String`；`02 <rel32>` 是 SR2（GOT 槽）：
- `WR 0x100b19458` → `_$s10Foundation3URLVMn` = `Foundation.URL` 名义类型描述符；
- `0x100b1d680` → `_$ss5ErrorMp` = `Swift.Error` 协议描述符，后缀 `_p` = 存在类型（`any Error`）；
- `0A5Title` = 经替换表编码的标签 `title`。

#### 2.2.2 `Role` 的补全函数：`_swift_getTupleTypeLayout2` 第 2 元素 = `0x100995f18`

```
== fn 0x1004f6580 (Role 的 completer，desc 0x1009ddd50 的 +0x24)
1004f6594: adrp x8, 0x100b1c000
1004f6598: ldr  x8, [x8, #0x538]        ; GOT 0x100b1c538 → r358_binds.json: _$sBi64_WV（Int64 的 VWT）
1004f659c: add  x8, x8, #0x40           ; payloadLayouts[0] = &Int64VWT.size = Int64 的 TypeLayout
1004f65a0: str  x8, [sp, #0x20]
1004f65a4: mov  w0, #0x13f
1004f65a8: bl   0x1004f6608              ; 内联访问器（下方 = Optional<URL>）
1004f65ac: cmp  x1, #0x3f
1004f65b4: ldur x8, [x0, #-0x8]          ; 该类型的 VWT
1004f65b8: adrp x2, 0x100995000
1004f65bc: add  x2, x2, #0xf18           ; x2 = 0x100995f18  ← elt1
1004f65c4: mov  x0, sp                   ; dst = tuple layout
1004f65c8: add  x1, x8, #0x40            ; elt0 = &VWT.size
1004f65cc: bl   0x100976ef8              ; _swift_getTupleTypeLayout2(dst, elt0, elt1)
1004f65d0: str  x20, [sp, #0x28]         ; payloadLayouts[1] = &tupleLayout
1004f65d4: add  x3, sp, #0x20
1004f65d8: mov  x0, x19
1004f65dc: mov  w1, #0x100
1004f65e0: mov  w2, #0x2                 ; numPayloads = 2
1004f65e4: bl   0x100976f7c              ; _swift_initEnumMetadataMultiPayload(md, 0x100, 2, payloadLayouts)
```

`0x1004f6608` 是 **`Optional<Foundation.URL>` 的访问器**（逐字）：

```
1004f6618: adrp x8, 0x100b85000
1004f661c: ldr  x0, [x8, #0x8f0]         ; 缓存槽
1004f662c: mov  w0, #0xff                ; MetadataRequest = Abstract(0xFF)（0x13f 失败后的回退路径）
1004f6630: bl   0x1009724e8              ; 桩 → _$s10Foundation3URLVMa（URL 的 metadata accessor）
1004f6634: mov  x1, x0                   ; x1 = URL metadata
1004f6638: mov  x0, x19                  ; x0 = 请求
1004f663c: bl   0x10097556c              ; stubmap: _$sSqMa = Swift.Optional 的 metadata accessor
```

⇒ 载荷 0 = `Int64`（对应 `heading(level: Int)`），载荷 1 = 2 元组 `(elt0, elt1)`，其中 elt0 = `Optional<URL>`、elt1 = `0x100995f18`。
与 FieldDescriptor 对照：只有 `quote` 是 2 元组，且第 1 元素正是 `referenceUrl: URL?` ⇒ **第 2 元素 = `title: String?`** ⇒ **`0x100995f18` = `Optional<String>` 的 TypeLayout**（size 0x10 = 16 B，flags `0x02210007`，xi `0x7ffffffe`）。补证40 任务书里「flags `0x02210007` = `Optional<String>`」的旧校准值本轮由 mangled 串独立证实。

#### 2.2.3 `ReadiumWebPubParserError` 的补全函数：第 2 元素 = `0x1009a3af0`

```
== fn 0x10090ed70 (ReadiumWebPubParserError 的 completer，desc 0x1009e8ad4 的 +0x24)
10090ed84: mov  w0, #0x13f
10090ed88: bl   0x1009724e8              ; 桩 → _$s10Foundation3URLVMa（Foundation.URL）
10090ed8c: cmp  x1, #0x3f
10090ed94: ldur x8, [x0, #-0x8]          ; URL 的 VWT
10090ed98: adrp x2, 0x1009a3000
10090ed9c: add  x2, x2, #0xaf0           ; x2 = 0x1009a3af0  ← elt1
10090eda4: mov  x0, sp
10090eda8: add  x1, x8, #0x40            ; elt0 = &URLVWT.size
10090edac: bl   0x100976ef8              ; _swift_getTupleTypeLayout2
10090edb0: adrp x8, 0x1009a3000
10090edb4: add  x8, x8, #0xb08           ; 0x1009a3b08
10090edb8: stp  x20, x8, [sp, #0x20]     ; payloadLayouts = [&tupleLayout, 0x1009a3b08]
10090edc0: mov  x0, x19
10090edc4: mov  w1, #0x100
10090edc8: mov  w2, #0x2
10090edcc: bl   0x100976f7c              ; _swift_initEnumMetadataMultiPayload
```

- 载荷 0 的 2 元组 = `(URL, 0x1009a3af0)`；FieldDescriptor 里唯一 2 元组是 `parseFailure((url: URL, any Error?))` ⇒ **`0x1009a3af0` = `Optional<any Error>` 的 TypeLayout**（8 B、`0x00210007`、xi `0x7ffffffe`）。
  - 8 字节自洽性（强推断，依据 ABI）：Swift 的 `any Error` 走 `SwiftError` 单字 ABI（Error 存在容器是单个可保留指针，NSError 与其桥接），故 `Error?` 仍是 1 个字；`0x7ffffffe` 与「Optional 借用空余位」同族（§2.1.4）。
- 载荷 1 = `0x1009a3b08`（16 B、`0x00010007`、xi `0x7fffffff`）；FieldDescriptor 里另一 case 是 `missingFile((path: String))` ⇒ **`0x1009a3b08` = `String` 的 TypeLayout**（与 §2.1.3 里 `SVGContentElement.svg: String` 用到的 `0x100995f48` 内容完全一致，互为交叉验证）。

#### 2.2.4 本条目汇总表

| 记录 | size/stride | flags | xi | 判定 | 判据 |
|---|---|---|---|---|---|
| `0x100995f18` | 0x10 / 0x10 | `0x02210007` | `0x7ffffffe` | **`Optional<String>`** | Role.quote 2 元组第 2 元素（mangled `Sg…SSSg`）+ 两个 ContentElement 的 `caption: String?` |
| `0x1009a3af0` | 0x8 / 0x8 | `0x00210007` | `0x7ffffffe` | **`Optional<any Error>`** | ReadiumWebPubParserError.parseFailure 2 元组第 2 元素（mangled `_pSg`） |
| `0x1009a3b08` | 0x10 / 0x10 | `0x00010007` | `0x7fffffff` | **`String`** | missingFile 载荷（mangled `SS`） |
| `0x100995f48` | 0x10 / 0x10 | `0x00010007` | `0x7fffffff` | **`String`** | SVGContentElement.svg（mangled `SS`），与上条同值互证 |
| `0x100995ec8` | 0xb8 / 0xb8 | `0x02030007` | `0x7fffffff` | **`Link`** | ImageContentElement.embeddedLink + `r387c_fov.py desc 0x1009dd5dc` = (184,184,8) |

---

### 2.3 条目 3：`protocolRequiresWitnessTable` 源码（闭合）

三家文件（均在 `swift-6.2.1-RELEASE` tag 逐字下载，`curl --max-time 20` OK）：

**(a) `include/swift/SIL/TypeLowering.h:996-1002`**（本轮下载存 `/tmp/txtr/r389a_SIL_TypeLowering.h`）：

```cpp
  /// True if a protocol uses witness tables for dynamic dispatch.
  static bool protocolRequiresWitnessTable(ProtocolDecl *P) {
    if (P->isMarkerProtocol())
      return false;

    return swift::protocolRequiresWitnessTable(getProtocolDispatchStrategy(P));
  }
```

**(b) `include/swift/ABI/ProtocolDispatchStrategy.h:30-49`**（本轮下载存 `/tmp/txtr/r389a_ProtocolDispatchStrategy.h`）：

```cpp
enum class ProtocolDispatchStrategy: uint8_t {
  ObjC = 0,     // Uses ObjC method dispatch（必须为 0，与 ObjC protocol_t 兼容）
  Swift = 1,    // Uses Swift protocol witness table dispatch
};

/// Does a protocol using the given strategy require a witness table?
inline bool protocolRequiresWitnessTable(ProtocolDispatchStrategy strategy) {
  switch (strategy) {
  case ProtocolDispatchStrategy::ObjC:   return false;
  case ProtocolDispatchStrategy::Swift:  return true;
  }
  swift_unreachable("Unhandled ProtocolDispatchStrategy in switch.");
}
```

**(c) `lib/SIL/IR/TypeLowering.cpp:4370-4377`**（本轮下载存 `/tmp/txtr/r389a_TypeLowering.cpp`）：

```cpp
ProtocolDispatchStrategy
TypeConverter::getProtocolDispatchStrategy(ProtocolDecl *P) {
  // ObjC protocols use ObjC method dispatch, and Swift protocols
  // use witness tables.
  if (P->isObjC())
    return ProtocolDispatchStrategy::ObjC;

  return ProtocolDispatchStrategy::Swift;
}
```

**(d) 与 ABI 头的一致性**：`include/swift/ABI/MetadataValues.h:597-600`（`/tmp/txtr/r386b_MetadataValues.h`）里 `TargetProtocolDescriptorFlags::needsWitnessTable()` 正是 `swift::protocolRequiresWitnessTable(getDispatchStrategy())` —— 与编译器端同一个自由函数。

**判定条件（源码闭式）**：

```
protocolRequiresWitnessTable(P) ==
     !P->isMarkerProtocol() && !P->isObjC() && getProtocolDispatchStrategy(P)==Swift
⇔  非 marker、非 @objc 的 Swift 协议
```

**对补证41 条目 2（R0 口径）的收口**：`GenProto.cpp:307-312` 只在 `RequirementKind::Conformance` 且上式成立时 push `GenericRequirement::forWitnessTable`；因此「kind 0 必产生槽」的唯一例外是 `@objc` 协议或 marker 协议的一致性要求。本镜像 13 个泛型 struct 的 15 条 kind 0 描述符 **全部 `key=1`**（`raw=0x00000080`，见补证41 §2.2(c)(d)），即**本二进制里不存在 @objc/marker 协议一致性要求**，`NumKeyArguments = NumParams + #kind0` 实测 13/13 无例外。补证41 §四-2 由「本镜像实测」升级为「源码条件已定名 + 实测无条件反例」。

---

### 2.4 条目 4：runtime 符号参数序 + `EPUBCanvasSnapshot` size（闭合）

#### 2.4.1 三个符号的原型（逐字）

| 符号 | 头文件:行 | 原型（逐字） | 镜像调用点寄存器用法 | 对齐 |
|---|---|---|---|---|
| `swift_getTupleTypeLayout2` | `include/swift/Runtime/Metadata.h:648-650`（`/tmp/txtr/r386b_Runtime_Metadata.h:649`）| `size_t swift_getTupleTypeLayout2(TypeLayout *tupleLayout, const TypeLayout *elt0, const TypeLayout *elt1);` 返回值 = **第 2 元素偏移**（第 1 元素恒 0） | `x0 = sp`(dst), `x1 = &VWVT.size`(elt0), `x2 = 常量记录`(elt1)，`bl 0x100976ef8`；返回 x0 未使用（`1004f65cc` / `10090edac`） | ✔ 3 个参数 x0/x1/x2 一一对应 |
| `swift_initStructMetadata` | `include/swift/Runtime/Metadata.h:670-675`（`r386b_Runtime_Metadata.h:671`）| `void swift_initStructMetadata(StructMetadata *self, StructLayoutFlags flags, size_t numFields, const TypeLayout * const *fieldTypes, uint32_t *fieldOffsets);` | `x0 = md`, `w1 = 0x100`, `w2 = 4`, `x3 = sp`(fieldTypes 数组), `x4 = md+0x10`(FOV)，`bl 0x100976fb8`（`1004f4c8c`） | ✔ 5 个参数一一对应；`md+0x10` = `getGenericArgumentOffset()` 2 字（非泛型 FOVOff=2） |
| `swift_initEnumMetadataMultiPayload` | `stdlib/public/runtime/Enum.cpp:383-387`（`/tmp/rt_dl/Enum.cpp:384`）| `void swift::swift_initEnumMetadataMultiPayload(EnumMetadata *enumType, EnumLayoutFlags layoutFlags, unsigned numPayloads, const TypeLayout * const *payloadLayouts);` | `x0 = md`, `w1 = 0x100`, `w2 = 2`, `x3 = sp+0x20`(payloadLayouts 数组)，`bl 0x100976f7c`（`1004f65e4` / `10090edcc`） | ✔ 4 个参数一一对应 |

函数体内进一步印证（`/tmp/rt_dl/Enum.cpp:388-397`）：`for (i < numPayloads) { payloadLayouts[i]->size; flags.getAlignmentMask(); ... }` ⇒ 第 4 参数确实是「TypeLayout* 数组」，第 2 参数是 flags 位域（镜像 `w1=0x100` = `IsVWTMutable`）。

#### 2.4.2 `EPUBCanvasSnapshot` 的 size / stride / flags / xi

- 描述符 `0x1009d82b8`：`r387c_fov.py desc 0x1009d82b8` → `EPUBCanvasSnapshot (40, 40, 8, '静态 VWT@0x100b225d8')`（size 40、stride 40、align 8）。
- VWT 本体 `0x100b22578`（`r387c_fov.py` 报的 `0x100b225d8` 是静态 metadata 里指向它的槽），逐字读：

```
0x100b22578 +0x40 = 0x0000000000000028   → size   = 40
0x100b22578 +0x48 = 0x0000000000000028   → stride = 40
0x100b22578 +0x50 = 0x7fffffff02030007   → flags  = 0x02030007（IsNonPOD|IsNonInline|IsAddressableForDependencies|align 8）, xi = 0x7fffffff
```

⇒ **`EPUBCanvasSnapshot`: size = stride = 0x28 = 40 B，align 8**，与字段表 `{ image: UIImage(8 B), frame: CGRect(32 B) }` = 40 精确相等（补证41 §2.4(c)「大小 0x28 量级、本轮未取 VWT」在此闭合）。

---

## 三、更正（对旧报告 / 旧脚本的修正）

1. **补证41 §四-1 转闭合，且更正反查地址**：两个宿主 = `ImageContentElement`（desc `0x1009ddcd8`）/ `SVGContentElement`（desc `0x1009ddd00`），它们的**补全函数起点是 `0x1004f3fec` / `0x1004f4c18`**；`0x1004f4000` / `0x1004f4c2c` 只是函数结尾的 `b 0x1004f4c30`（尾跳）。补证41「两个 `b` 尾跳 thunk 的共用 helper」「两个 thunk 自身也未出现在 completer 槽」的表述应改为「两个 completer 的尾跳共用 helper；completer 在册（desc+0x24），是因为查的是尾跳地址才 0 命中」。
2. **更正补证41 §2.3(c) 对 `GOT 0x100b1c528` 的描述**：它绑定的是 **`_$sBbWV`**（`Builtin.BridgeObject` 的值见证表，`rt_dl/KnownMetadata.cpp:119`），不是「某个类型元数据指针」；`add x,#0x40` 取的是该 VWT 的 `size` 槽，直接用其当 8 B 单字引用字段（这里是 `Array<ContentAttribute>`）的 TypeLayout。
3. **更正补证41 §2.3(a) 中 `w0=0x13f` 的口径**：`0x13f` 不是类型编号，而是 `MetadataRequest` 位域（state `0x3f` = `LayoutComplete` + `NonBlocking=0x100`），`0x1004bdc00` 是 **`Locator`**（desc `0x1009dd650`）的 `swift_getSingletonMetadata` 型访问器。`cmp x1,#0x3f` 是 `MetadataResponse::State > LayoutComplete` 的失败分支。
4. **补证41 §四-3 转闭合**：`0x100995f18` = `Optional<String>`；`0x1009a3af0` = `Optional<any Error>`；`0x1009a3b08` = `0x100995f48` = `String`；`0x100995ec8` = `Link`（184 B）。补证41 的「与 Optional 同族」升级为具名类型。
5. **补证41 §四-2 转闭合**：`protocolRequiresWitnessTable` 本体在 `include/swift/SIL/TypeLowering.h:996-1002`（**不在** `SIL/TypeLowering.cpp`；`lib/SIL/Utils/` 下无该文件，6.2.1 的实现文件是 `lib/SIL/IR/TypeLowering.cpp`，`getProtocolDispatchStrategy` 在 `:4371`）。
6. **补证41 §四-5 转闭合**：三个 runtime 符号的原型已逐字核对（§2.4.1），参数序与镜像一致；`swift_initEnumMetadataMultiPayload` 的原型/实现在 `stdlib/public/runtime/Enum.cpp:383-387`（声明不在 `include/swift/Runtime/Metadata.h`）。
7. **更正补证41 §2.4(c)**：`EPUBCanvasSnapshot` 的 VWT 已取到（`0x100b22578`）：size=stride=40、flags `0x02030007`、xi `0x7fffffff`、align 8。
8. **更正标签位置口径**（影响后续所有 enum payload 读法）：mangled 元组里 **label 在类型之后**（`SS4path_` = `path: String`，`Sg12referenceUrl_` = `referenceUrl: URL?`）；补证41 的 `3url_`/`12referenceUrl_` 位置描述同样是「类型在前、标签在后」，结论一致，本轮把它定为口径写进脚本注释。

---

## 四、未证实 / 待验证

1. **为什么 `Array<ContentAttribute>` 的字段布局复用 `_$sBbWV`（Builtin.BridgeObject）的 VWT**：现象层已逐字取证（`ImageContentElement` / `SVGContentElement` 两个 completer 都取 `&_$sBbWV.size`，且该 GOT 槽在本镜像被 20+ 处共享，与 `_$sBOWV`/`_$sBoWV`/`_$sBi64_WV` 同族）；但 IRGen 里「已知形状单字引用字段 → 借 KnownMetadata VWT 当 TypeLayout」的具体分支未在 `lib/IRGen/*` 源码逐字定位。不影响本轮宿主定名（字段的 **mangled 类型串**与 4 槽位一一吻合）。
2. **`Optional<any Error>` = 8 B 的 ABI 依据**：本轮以「mangled `_pSg` + 2 元组位置」闭合了 `0x1009a3af0` 的类型名，但「`any Error` 是单字 SwiftError」这点未从本轮下载的头文件逐字引用（属既有 Swift ABI 常识，标为强推断）。
3. **`xi = 0x7fffffff` 与 `0x7ffffffe` 的语义**：`0x7fffffff` 有源码依据（`Enum.cpp:415/482` 的 `min(…, MaxNumExtraInhabitants)`）；「`0x7ffffffe` = 借用 Wrapped 空余位扣掉 nil 一格」为强推断（依据：两个占用它的记录都已被 mangled 串证明是 Optional）。
4. 其余补证41 §四 各条（1/2/3/5）本轮全部转闭合；补证41 §四-4 早已闭合，无遗留。

---

## 五、脚本清单（前缀 `r389a_`）与产物

| 脚本 / 产物 | 作用 |
|---|---|
| `/tmp/txtr/r389a_ty2.py` | FieldDescriptor 解码器 v2：字段名按 **NUL 结尾 C 串**（修正补证41 §三-8 的 smol 串误读）；`--fields <desc>` 打整表、`--stream <addr>` 解单条、`--scan <tok>` 全描述符筛、`--fd` 看 FD 头；SR1/SR2 统一解析（binds + fixups + 本地描述符识别） |
| `/tmp/txtr/r389a_SIL_TypeLowering.h` | 下载 `include/swift/SIL/TypeLowering.h`（swift-6.2.1-RELEASE）→ `protocolRequiresWitnessTable` 本体在 `:996-1002` |
| `/tmp/txtr/r389a_TypeLowering.cpp` | 下载 `lib/SIL/IR/TypeLowering.cpp`（224 KB）→ `getProtocolDispatchStrategy` `:4370-4377` |
| `/tmp/txtr/r389a_ProtocolDispatchStrategy.h` | 下载 `include/swift/ABI/ProtocolDispatchStrategy.h` → `ObjC=0 / Swift=1` 与 `protocolRequiresWitnessTable(strategy)` `:41-49` |
| `/tmp/txtr/r389a_tagtest.h` | tag 可用性校验（与 `r386b_MetadataValues.h` 逐字节相同，证明 `swift-6.2.1-RELEASE` tag 有效） |
| 一次性内联脚本（未落盘，命令已记录在会话） | (1) `r176_fstarts.json` 区间函数起点筛（证明 0x1004f3fec / 0x1004f4c18 是起点）；(2) completer 槽反查（区间版，命中 ImageContentElement / SVGContentElement）；(3) `__swift5_types` 全描述符 4 字段扫（`Sb`+`SSSg` 无命中，反证宿主不在「4 字段含 Bool」候选里 → 促成本轮改走 completer 起点路线）；(4) `_$s*WV` GOT 槽清单（证明 `_$sBbWV` 被 20+ 处共享）；(5) `0x100b22578` VWT 24 B 直读 |

- 复用（未改）：`r176_fstarts.json`、`r358_binds.json`、`r368_stubmap.json`、`r171_fixups.pkl`、`r385b_ty.py`（仅参照）、`r386b_fn.py`（抽函数）、`r386b_rec3.py`（描述符枚举口径）、`r387c_fov.py`（`desc` 模式取静态 VWT/size）、`r386b_Runtime_Metadata.h`、`r386b_MetadataValues.h`、`r386b_ManglingMacros.h`；源码 `/tmp/irgen_dl`、`/tmp/rt_dl`（未改）。
- 本轮未改 `进度.md`，未触碰 `/tmp/vr-tools`。
- 结稿：第 389 轮 A 支（补证42）。点名 4 条**全部闭合**；未证实 1 条（BbWV 复用动机）+ 2 条强推断标注。
