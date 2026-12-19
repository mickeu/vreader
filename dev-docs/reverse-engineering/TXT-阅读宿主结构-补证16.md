# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证16

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（上界 `0x100977344`，**漏所有 `ret` 行** = `0xd65f03c0`，需回补）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。
承接：`TXT-阅读宿主结构-补证15.md` §四「未证实」1/2/3/4。本轮脚本前缀 `r382c_`，全部放 `/tmp/txtr/`。

> 状态：**第 382 轮 C 支 · 进行中**
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证16.md`
> 范围：4 条点名条目（1 `pageTextRange` Optional tag 方向；2 `BlockType` 5 条 rel32 记录定性 + RawRepresentable 一致性 TypeRef 编码；3 9 个泛型类 vtable 头真位；4 空槽按新分母重算）

## 一、方法

- 只读 `/tmp/txtr/full.asm`、二进制原字节、`/tmp/txtr/r176_fstarts.json`、`/tmp/txtr/r379b_sections.txt`；不改 `进度.md`、不碰 `/tmp/vr-tools`。
- 地址换算：`fileoff = vaddr - 0x100000000`（Python 算，避免 32 位截断）。
- 反汇编：`python3 /tmp/txtr/r326_dump.py <start> <end>`。
- vtable 头定位：按 `/tmp/txtr/swift_Metadata.h:4410-4429` 的 trailing-object 顺序（Generic → ResilientSuperclass → ForeignMetadataInitialization → SingletonMetadataInitialization → VTableDescriptorHeader + MethodDescriptor[]）。
- 结构体字段：`r376_scanfmd.py dump <desc>` + `r371_who.py` / `r370_adrpx.json` 交叉。

## 二、逐条证据

### 2.1 条目 1：`TextReaderPageView.pageTextRange` 的 Optional tag 方向（**闭合：不反转**）

**结论先行**：`+0x100` 是 `Optional<NSRange>` 的 **extra tag byte**，语义为 **tag==0 ⇒ `.some(payload)`，tag==1 ⇒ `.none`**，与 Swift 标准一致，**没有反转**。三条独立证据（读支路 / VWT 的 `storeEnumTagSinglePayload` / IRGen 源码规则）互相印证。

#### A. 宿主结构体身份（先钉死类型）

| 项 | 值 | 依据 |
|---|---|---|
| 描述符 | `0x1009db754` | `r376_scanfmd.py dump 0x1009db754`：`flags=00000051 kind=17`（Struct）`name='TextReaderPageView'`，10 个字段 |
| 字段 5 | `pageTextRange` 类型 = `<_NSRange>Sg` | 同上；`Sg` = `Swift.Optional` |
| 字段偏移向量 | `[0x00,0x10,0xd2,0xd8,0xe8,0xf0,0x108,0x110,0x118,0x120]` | `0x100b2de08..0x100b2de2c`（`r382c_hex.py`） |
| 尺寸/步长 | `size=0x128`、`stride=0x128` | `0x100b2ddd0` / `0x100b2ddd8` = `0000000000000128` |
| **VWT** | **`0x100b2dd90`** | `0x100b2dd90` 起 8 个函数槽 + size/stride/flags，见下表 |

`0x100b2dd90`（VWT，`r382c_hex.py 0x100b2dd80 0x100b2de40`）：

| 槽 | 地址 | 值（fixup 解后） | 语义 |
|---|---|---|---|
| +0x00 | `0x100b2dd90` | `0x1002b868` | destroy |
| +0x08 | `0x100b2dd98` | `0x1003b35bc` | initializeBufferWithCopyOfBuffer |
| +0x10 | `0x100b2dda0` | `0x1003b361c` | initializeWithCopy |
| +0x18 | `0x100b2dda8` | `0x1003b3760` | assignWithCopy |
| +0x20 | `0x100b2ddb0` | `0x1003b396c` | initializeWithTake |
| +0x28 | `0x100b2ddb8` | `0x1003b3974` | assignWithTake |
| +0x30 | `0x100b2ddc0` | `0x1003b3ae0` | **getEnumTagSinglePayload** |
| +0x38 | `0x100b2ddc8` | `0x1003b3b28` | **storeEnumTagSinglePayload** |
| +0x40 | `0x100b2ddd0` | `0x128` | size |
| +0x48 | `0x100b2ddd8` | `0x128` | stride |
| +0x50 | `0x100b2dde0` | `0x7fffffff02030007` | flags |

⇒ 该 VWT 在 +0x30/+0x38 两槽非空，正是「`TextReaderPageView` 被当作某个 single-payload enum（即 `Optional<TextReaderPageView>`）的载荷」时 IRGen 额外发射的 enum-tag 访问器；它的 tag 字节落在 **payload 末尾 `+0x128`**（`0x1003b3ae0` 的 `ldrb w8,[x0,#0x128]`），与 `pageTextRange` 的 tag 在 `0xf0+0x10=0x100` 同构（16 B payload + 1 B tag，stride 24）。

#### B. 读支路：`tag&1 == 0` 走「读载荷 + 夹紧」，`== 1` 走「整段文本」

函数 `0x10039fc98`（updateUIView 家族），`x27 = x20 = swiftself`（结构体指针）：

```
10039fd30:  ldrb  w8, [x20, #0x100]        ; 取 Optional<NSRange> 的 tag 字节
10039fd34:  tbz   w8, #0x0, 0x10039fd54    ; bit0==0 -> 0x10039fd54（载荷支路）
10039fd38:  ldp   x0, x26, [x27]           ; bit0==1 支路：x0/x26 = text (String)
10039fd44:  bl    0x100974d44              ; _String.UTF16View.count
10039fd48:  str   x0, [sp, #0x50]          ; length = 全文长
10039fd4c:  mov   x24, #0x0                ; location = 0
10039fd50:  b     0x10039fda0
10039fd54:  ldp   x8, x19, [x27, #0xf0]    ; 载荷支路：x8 = pageTextRange.location, x19 = .length
10039fd58:  bic   x20, x8, x8, asr #63     ; max(location, 0)
10039fd6c:  cmp   x0, x20
10039fd70:  csel  x24, x0, x20, lt         ; location = min(textLen, max(loc,0))
10039fd8c:  bic   x9, x19, x19, asr #63    ; max(length, 0)
10039fd94:  cmp   x8, x9
10039fd98:  csel  x8, x8, x9, lt
10039fd9c:  str   x8, [sp, #0x50]          ; length = min(textLen-loc, max(len,0))
```

中文解释：`tbz` 为真（**tag 的最低位为 0**）时跳到 `0x10039fd54`，从 `[x27,#0xf0]` **读出 16 B 载荷** 并夹紧到 `[0, utf16.count]`；反之（bit0=1）走 `0x10039fd38`，**不读载荷**、直接用整段文本（location=0、length=全文）。「不读载荷」只能对应 `.none` ⇒ **tag==1 是 `.none`、tag==0 是 `.some`**。

#### C. 写侧硬证：`Optional<T>` 的 `storeEnumTagSinglePayload` 里 `mov w8,#0x1; strb w8,[x0,#0x128]` 紧跟 `strb wzr,[x0,#0x128]`

`0x1003b3b28`（VWT +0x38，`r326_dump.py 0x1003b3b28 0x1003b3c60`）：

```
1003b3b28:  tbnz  w1, #0x1f, 0x1003b3b38   ; w1 = whichCase；bit31 置位 = 「空 case」
1003b3b2c:  tbnz  w2, #0x1f, 0x1003b3ba0
1003b3b30:  cbnz  w1, 0x1003b3ba8           ; 载荷 case 且有 case 序号 -> 另支
1003b3b38:  movi.16b v0, #0x0               ; 清零整个 0x128 B 载荷区（16 条 stur q0）
...
1003b3b8c:  str   x8, [x0]
1003b3b90:  tbz   w2, #0x1f, 0x1003b3b34
1003b3b94:  mov   w8, #0x1                  ; ← 常量 1
1003b3b98:  strb  w8, [x0, #0x128]          ; ← 写 tag = 1（空 case = .none）
1003b3ba0:  strb  wzr, [x0, #0x128]         ; ← 写 tag = 0（载荷 case = .some）
```

中文解释：`whichCase` 带 `NoPayload` 标志（bit31）时走清零 + `mov w8,#1` + `strb w8,[x0,#0x128]` ⇒ **空 case 的 tag = 1**；不带该标志（载荷 case）落到 `strb wzr` ⇒ **载荷 case 的 tag = 0**。同一套模板的解析版见下一节 IRGen 源码。这正是「`pageTextRange = nil` ⇒ 向 `+0x100` 写 1」的编译器行为。

#### D. 源码级规则（`/tmp/irgen_dl/GenEnum.cpp`）

| 行 | 原文 | 中文解释 |
|---|---|---|
| `3052-3057` | `getZeroExtraTagConstant()` → `getExtraTagBitConstant(0)` | 取「extra tag 位」的全零常量 |
| `3059-3072` | `/// Initialize the extra tag bits, if any, to zero to indicate a payload.` `emitInitializeExtraTagBitsForPayload(...)` → `CreateStore(zeroTag, projectExtraTagBits(...))` | **载荷 case 的 extra tag 位写 0**（注释明写 "to indicate a payload"） |
| `2318-2340` | `swi->addCase(getExtraTagBitConstant(0), zeroDest)`；`for (i=1; i<NumExtraTagValues; ++i) swi->addCase(getExtraTagBitConstant(i), bb)` | 分发时 **tag 0 → 载荷 case**，tag 1..N−1 → 无载荷 case |

⇒ `Optional<NSRange>`（16 B 载荷 + 1 B extra tag）的 tag 编码：**0 = `.some`，1 = `.none`**。补证15 §四-1 的「与 Swift 常规相反」疑虑**不成立**。

#### E. 赋值点扫描（未找到「写常量」的单点，但已排除其它写法）

`r382c_tag.py` / `r382c_tag2.py` / `r382c_fieldov.py`（全镜像）：

| 统计 | 数 |
|---|---|
| `strb/stur → [xR, #0x100]` 站点（排除 `sp`） | **49**（含 `sp` 共 53） |
| 其中「该函数同时写 `0xf0/0xf8/0x100` 三件套」的候选函数 | 3（`0x1003b361c` / `0x1003b3760` / `0x1003b3974`）——**全部是 VWT 拷贝函数** |
| 这 3 个函数的 tag 写法 | `ldrb w8,[x1,#0x100]`/`[x20,#0x100]` → `strb w8,[x19,#0x100]`（**原样搬运** tag，无常量） |
| 三个 copy 函数的直接 `bl` 调用者 | `r369_callgraph.py callers` = **0 / 0 / 0**（只经 VWT 指针调用） |
| `strb wzr, [xR,#0x100]` 站点 | 6（`0x10001afc4`/`0x1000b8050`/`0x1000f2a4c`/`0x100149c30`/`0x100149c58`/`0x1002b8f54`/`0x1003b97cc`），逐个核对**都不是** `TextReaderPageView` 的 24 B `Optional<NSRange>`（字段签名不符：如 `0x1000f2928` 写到 `+0x130`，`0x1000b7fe4` 是 Dictionary/Array 缓冲初始化模板，`0x1003b9678` 写到 `+0x108` 另一布局） |
| `mov w8,#0x1; strb w8,[xR,#0x100]` 站点 | 5（`0x100048c74`/`0x10005410c`/`0x1001e8df8`/`0x1005ae644`/`0x1003b3b98`）；前 4 个经 `r326_dump.py` 核对均非本结构；第 5 个（`0x1003b3b98`）是 `Optional<TextReaderPageView>` 的 `storeEnumTagSinglePayload`（上节 C） |

⇒ 结论：业务代码里**没有**对 `+0x100` 写字面常量的单点（`pageTextRange` 的值来自布局计算或整块拷贝），因此方向判定改用「读支路 + VWT 写侧 + IRGen 规则」三证；三条一致。

### 2.2 条目 2：`BlockType` 的 5 条 `__TEXT.__const` rel32 记录 = **5 个协议一致性描述符**（**闭合**）

**结论先行**：这 5 条 rel32 不是「相对方法记录」，而是 **5 条 `TargetProtocolConformanceDescriptor` 的 `TypeRef` 字段**，全部落在 `__TEXT.__const`（`0x100981818 / 0x100981850 / 0x100981890 / 0x100982118 / 0x100982140`），分别对应 `BlockType : RawRepresentable / Hashable / Equatable / Encodable / Decodable`；它们**已登记在 `__swift5_proto`**（5 个 4 B 相对槽）。**rel32 的基准 = 字段自身地址（不加 4）**。

#### A. 记录头（16 B）布局标定（与 `EPUB-完整实现-补证23.md` §结论1 同源，本轮对本 5 条复核通过）

`+0x00 Protocol`（相对**间接**指针，bit0=1 时取 GOT 槽）、`+0x04 TypeRef`（相对**直**指针，kind 在 Flags bit3..5）、`+0x08 WitnessTablePattern`（相对直，0=null）、`+0x0c ConformanceFlags(u32)`；`flags.bit16=HasResilientWitnesses` ⇒ `+0x10 NumWitnesses(u32)` 后跟 N × 8 B `{Requirement(相对间接), Witness(相对直；奇数=关联类型 mangled name)}`。

#### B. 5 条逐条解码（`r382c_proto.py at <rec>`）

| # | 记录 | Proto（字节 → 解码） | TypeRef（字节 → 解码） | WTP | Flags | NumWit |
|---|---|---|---|---|---|---|
| 1 | **`0x100981818`** | `c15d1a00` rel=`0x1a5dc1`(bit0=1)→槽 `0x100b275d8` bind `_$sSYMp` = **Swift.RawRepresentable** | `e0780500` rel=`0x578e0`→ **`0x1009d90fc`**（`__constg_swiftt`，kind=0） | `0` | `0x00030000` | **3** |
| 2 | **`0x100981850`** | `a95d1a00` → 槽 `0x100b275f8` bind `_$sSHMp` = **Swift.Hashable** | `a8780500` rel=`0x578a8`→ `0x1009d90fc` | `0` | `0x00030000` | **4** |
| 3 | **`0x100981890`** | `915d1a00` → 槽 `0x100b27620` bind `_$sSQMp` = **Swift.Equatable** | `68780500` rel=`0x57868`→ `0x1009d90fc` | `0` | `0x00030000` | **1** |
| 4 | **`0x100982118`** | `19551a00` → 槽 `0x100b27630` bind `_$sSEMp` = **Swift.Encodable** | `e06f0500` rel=`0x56fe0`→ `0x1009d90fc` | `0` | `0x00030000` | **1** |
| 5 | **`0x100982140`** | `01551a00` → 槽 `0x100b27640` bind `_$sSeMp` = **Swift.Decodable** | `b86f0500` rel=`0x56fb8`→ `0x1009d90fc` | `0` | `0x00030000` | **1** |

原始字节（`r382c_hex.py`，每条 16 B 头 + 计数 + witness）：

```
0x100981818: 0c472300 c15d1a00 e0780500 00000000 00030000 | 03000000
              b55d1a00 af8d0600 | b55d1a00 3ccc82ff | b55d1a00 40cc82ff | 00010000 00000000 54472300
0x100981850: 54472300 a95d1a00 a8780500 00000000 00030000 | 04000000
              9d5d1a00 1d2f0900 | 9d5d1a00 a0ca82ff | 9d5d1a00 1ccb82ff | 9d5d1a00 74cb82ff | 00010000 00000000 94472300
0x100981890: 94472300 915d1a00 68780500 00000000 00030000 | 01000000
              855d1a00 c0c982ff | 00010000 00000000 ec472300
0x100982118: 8c542300 19551a00 e06f0500 00000000 00030000 | 01000000
              0d551a00 f0c382ff | 00010000 00000000 8c542300
0x100982140: e4542300 01551a00 b86f0500 00000000 00030000 | 01000000
              f5541a00 6cc382ff | 00010000 00000000 e4542300
```

（注意：`0x100981814` 的 `0x0023470c`、`0x100981844` 的 `00010000` 等是**相邻记录之间的尾部对象**，不是记录头；记录头起点由 Protocol 字段的 bit0 语义反推并已由 5 条全部自洽验证。每记录尾部 12 B = `TargetGenericWitnessTable`：`u16 WitnessTableSizeInWords=0x0100`、`u16 private/or-requires-instantiation=0x0000`、`Instantiator rel=0`(null)、`PrivateData rel`。）

#### C. `RawRepresentable` 一致性的 witness（把补证15 §2.2 C 的 thunk 坐实）

| # | Requirement（GOT 槽 bind 名） | Witness（字节 → 目标） |
|---|---|---|
| 0 | `_$s8RawValueSYTl`（关联类型 `RawValue` 要求） | `af8d0600` 奇数 → mangled name @ **`0x1009ea5de`** = 字节 `53 53 00` = `"SS"` = **Swift.String** |
| 1 | `_$sSY8rawValuexSg03RawB0Qz_tcfCTq`（`init?(rawValue:)`） | `3ccc82ff` → **`0x1001ae474`**（补证15 §2.2 C 的那个 3 指令 thunk → `0x1001b3c70` `_findStringSwitchCase`） |
| 2 | `_$sSY8rawValue03RawB0QzvgTq`（`rawValue` getter） | `40cc82ff` → **`0x1001ae480`** |

其余 4 条的 witness（`r382c_proto.py` 输出）：

| 一致性 | witness 目标 |
|---|---|
| Hashable | 关联类型 mangled @`0x100a14784`（`Tb` 要求）；`hashValue` → `0x1001ae310`；`hash(into:)` → `0x1001ae394`；`_rawHashValue(seed:)` → `0x1001ae3f4` |
| Equatable | `==` → `0x1001ae268` |
| Encodable | `encode(to:)` → `0x1001ae520` |
| Decodable | `init(from:)` → `0x1001ae4c4` |

⇒ `BlockType` 的完整协议面 = `RawRepresentable(rawValue: String) + Hashable + Equatable + Encodable + Decodable`（5 条一致性的 `flags` 全是 `0x00030000` = 有 resilient witnesses + generic witness table ⇒ 运行时组表，故 `+0x08 WitnessTablePattern = 0`）。

#### D. `__swift5_proto` 槽位反查（**已登记**，不是「未收录」）

全扫 `__swift5_proto`（`0x100ac33d8..0x100ac5118`，1872 个 4 B 相对槽，基准=槽自身地址）：

| 槽 | 字节 | rel | 目标 |
|---|---|---|---|
| `0x100ac3780` | `98e0ebff` | −0x141f68 | **`0x100981818`**（RawRepresentable） |
| `0x100ac3784` | `cce0ebff` | — | **`0x100981850`**（Hashable） |
| `0x100ac3788` | `08e1ebff` | — | **`0x100981890`**（Equatable） |
| `0x100ac3834` | `e4e8ebff` | — | **`0x100982118`**（Encodable） |
| `0x100ac3838` | `08e9ebff` | — | **`0x100982140`**（Decodable） |

⇒ 补证15 §四-2 里「4B rel32 扫描未在 `__swift5_proto` 命中 `0x1009d90fc`」的原因：**`__swift5_proto` 存的是指向「一致性描述符（记录头）」的指针，不是指向类型描述符**；类型描述符只出现在记录的 `TypeRef(+0x04)` 字段里，而记录本体在 `__TEXT.__const`。

#### E. `TypeRef` 的编码规则（回答「RawRepresentable 一致性记录的 TypeRef 编码」）

- 字段 `+0x04`，**4 B 相对直指针**（`TargetRelativeDirectPointerIntPair<TypeContextDescriptor, TypeReferenceKind>`），**基准 = 字段自身地址**：「目标 = 字段地址 + s32 值」。
- **kind 不在这个字段里**，而在 `ConformanceFlags`(u32 @+0x0c) **bit 3..5**；本 5 条 `0x00030000` ⇒ `kind = (0x00030000>>3)&7 = 0` = `DirectTypeDescriptor`（与「+0x04 直接指向 `0x1009d90fc`」自洽）。
- 5 条实测值：`0x000578e0 / 0x000578a8 / 0x00057868 / 0x00056fe0 / 0x00056fb8`，分别加字段地址（`0x10098181c/854/894/0x10098211c/144`）**全部落在 `0x1009d90fc`** —— 与补证15 的 5 条命中地址逐一吻合（那 5 个地址正是各记录的 TypeRef 字段）。
- 与之对照：`+0x00 Protocol` 是 `TargetRelativeContextPointer`（**间接位 bit0**），本 5 条 bit0=1，故走到 GOT 槽（`0x100b275d8/f8/620/630/640`）再由 fixup 表解出协议符号名。

（正文后续各节随结论完成后继续 `file_edit` 追加。）
