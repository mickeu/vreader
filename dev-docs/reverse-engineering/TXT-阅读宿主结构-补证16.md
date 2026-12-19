# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证16

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（上界 `0x100977344`，**漏所有 `ret` 行** = `0xd65f03c0`，需回补）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。
承接：`TXT-阅读宿主结构-补证15.md` §四「未证实」1/2/3/4。本轮脚本前缀 `r382c_`，全部放 `/tmp/txtr/`。

> 状态：**第 382 轮 C 支 · 进行中**
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证16.md`
> 范围：4 条点名条目（1 `pageTextRange` Optional tag 方向；2 `BlockType` 5 条 rel32 记录定性 + RawRepresentable 一致性 TypeRef 编码；3 9 个泛型类 vtable 头真位；4 空槽按新分母重算）

## 一、结论汇总

| # | 点名条目 | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | `TextReaderPageView.pageTextRange` Optional tag 方向 | **闭合** | `+0x100` 是 `Optional<NSRange>` 的 extra tag 字节：**tag==0 ⇒ `.some(payload)`，tag==1 ⇒ `.none`**，**不反转**。读支路 `0x10039fd34 tbz w8,#0x1`、写侧 VWT `0x1003b3b94 mov w8,#1; strb w8,[x0,#0x128]`（`Optional<TextReaderPageView>` 的 storeEnumTagSinglePayload）、IRGen 源码 `GenEnum.cpp:3059-3072 + 2318-2340` 三证一致（§2.1） |
| 2 | `BlockType` 5 条 `__const` rel32 定性 + RawRepresentable TypeRef 编码 | **闭合** | 5 条 rel32 是 **5 个协议一致性描述符的 `TypeRef` 字段**（记录头 `0x100981818 / 0x100981850 / 0x100981890 / 0x100982118 / 0x100982140`，在 `__TEXT.__const`）= `BlockType : RawRepresentable / Hashable / Equatable / Encodable / Decodable`；`__swift5_proto` **已收录**（槽 `0x100ac3780/784/788/834/838`）。rel32 基准 = 字段自身地址；TypeRef 是**相对直指针**，ReferenceKind 在 Flags bit3..5（本 5 条 =0 = DirectTypeDescriptor）（§2.2） |
| 3 | 9（实为 **12**）个泛型类 vtable 头真位 | **闭合** | 按 `TargetClassDescriptor` 的 trailing 顺序逐类游走：**泛型类 12 个**（补证15 的 9 个漏了 `Cache`/`LRUCache`/`Container` 3 个，它们旧口径下被 `size>400` 过滤器丢掉）。头位置 = `desc+0x40`（NumParams≤1 无 requirements）或 `desc+0x4c`/`desc+0x58`（带 requirements）。**修口径后总槽数 = 2350（333 类）**，替代 `≈1905` 估值；`delta<0` 越界类 = **0**（§2.3） |
| 4 | 空槽按新分母重算 | **闭合** | 新分母 **2350**：空槽（rel32==0）**973（41.40%）**、Impl 落 `__text` **1268（53.96%）**、落 `__TEXT.__const` 的 AFP **109（4.64%）**、其它 **0**；flags 直方图 `0x10`940 / `0x01`349 / `0x12`339 / `0x13`285 / `0x14`285 / `0x50`138 / `0x00`8 / `0x41`6；空槽 Impl=slot+4=字段自身地址的抽样 3 例已复核（§2.4） |

## 一附、方法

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

### 2.3 条目 3：12 个泛型类 vtable 头真位（**闭合**）+ 修口径后总槽数 **2350**

#### A. 头位置选择器（源码级）

`swift_Metadata.h:4381-4407` 的 `TargetClassDescriptor` 尾随对象顺序：
`TargetTypeGenericContextDescriptorHeader`（仅 isGeneric）→ `TargetResilientSuperclass`（ks bit13）→ `TargetForeignMetadataInitialization`（MetadataInitialization==2，4 B）→ `TargetSingletonMetadataInitialization`（MetadataInitialization==1，12 B）→ **`TargetVTableDescriptorHeader`（8 B）+ `TargetMethodDescriptor[]`（8 B/条）** → `TargetOverrideTableHeader`（ks bit14）+ `MethodOverrideDescriptor[]`（12 B/条）→ `ObjCResilientClassStubInfo` → …

位定义（`r235_MetadataValues.h:2114-2258`）：`IsGeneric = flags & 0x80`；`kindSpecific = flags >> 16`；`MetadataInitialization = ks & 3`（0=无 / 1=Singleton / 2=Foreign）；`Class_HasResilientSuperclass = ks bit13`；`Class_HasOverrideTable = ks bit14`；**`Class_HasVTable = ks bit15` = `flags & 0x80000000`**（与补证15 口径一致）。

泛型头 `TargetTypeGenericContextDescriptorHeader`（`swift_Metadata.h:3849-3864` + `GenMeta.cpp:1728-1754 / 593-617`）：
`rel32 InstantiationCache(4)` + `rel32 DefaultInstantiationPattern(4)` + `{u16 NumParams, u16 NumRequirements, u16 NumKeyArguments, u16 Flags}(8)` + `GenericParamDescriptor[NumParams]`（1 B/个，补到 4 字节对齐）+ `GenericRequirementDescriptor[NumRequirements]`（12 B/个）。
⇒ 泛型头长度 = `16 + align4(NumParams) + 12*NumRequirements`；本镜像 12 个泛型类 `GenericContextDescriptorFlags = 0`（无 type pack / value），无需再往下加。

#### B. 12 个泛型类逐类结果（`r382c_vt2.py`；`hdr- desc` 即头相对描述符的字节偏移）

| # | 描述符 | 类名 | flags | ks | NumParams / NumReq | **hdr** | hdr−desc | **VTableOffset** | **VTableSize** | 尾部 | delta |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | `0x1009ded4c` | `AsyncMemoizer` | `0x818000d0` | `0x8180` | 1 / 0 | **`0x1009ded8c`** | `+0x40` | 14 | **5** | — | 0 |
| 2 | `0x1009dedbc` | `Atomic` | `0x800000d0` | `0x8000` | 1 / 0 | **`0x1009dedfc`** | `+0x40` | 13 | **1** | — | 0 |
| 3 | `0x1009dee0c` | `Cache` | `0x800000d0` | `0x8000` | 2 / 2 | **`0x1009dee64`** | `+0x58` | 13 | **1** | — | +32 |
| 4 | `0x1009e0e28` | `Weak` | `0x800000d0` | `0x8000` | 1 / 1 | **`0x1009e0e74`** | `+0x4c` | 12 | **5** | — | 0 |
| 5 | `0x1009e0ea4` | `_Strong` | `0xc00000d0` | `0xc000` | 1 / 1 | **`0x1009e0ef0`** | `+0x4c` | 19 | **3** | OverrideTable(4 条) | 0 |
| 6 | `0x1009e290c` | `LRUNode` | `0x800000d0` | `0x8000` | 1 / 0 | **`0x1009e294c`** | `+0x40` | 15 | **1** | — | 0 |
| 7 | `0x1009e295c` | `Storage` | `0x800000d0` | `0x8000` | 1 / 0 | **`0x1009e299c`** | `+0x40` | 15 | **1** | — | 0 |
| 8 | `0x1009e4850` | `LRUCache` | `0x800000d0` | `0x8000` | 2 / 1 | **`0x1009e489c`** | `+0x4c` | 18 | **1** | — | +32 |
| 9 | `0x1009e48cc` | `Container` | `0x800000d0` | `0x8000` | 2 / 1 | **`0x1009e4918`** | `+0x4c` | 17 | **1** | — | 0 |
| 10 | `0x1009e4964` | `Weak` | `0x800000d0` | `0x8000` | 1 / 1 | **`0x1009e49b0`** | `+0x4c` | 12 | **1** | — | 0 |
| 11 | `0x1009e4f6c` | `OrderedSet` | `0x800000d0` | `0x8000` | 1 / 1 | **`0x1009e4fb8`** | `+0x4c` | 14 | **24** | — | 0 |
| 12 | `0x1009e7fd4` | `SharedMutableValue` | `0x818000d0` | `0x8180` | 1 / 0 | **`0x1009e8014`** | `+0x40` | 13 | **6** | — | +20 |

（12 类合计 **50 槽**；旧口径下这 12 类的 `desc+0x38` 读到的是 `0x80`=128 的垃圾 size，9 个被计进 2975、3 个被 `size>400` 过滤掉。）

**校验（强）**：

- 12 类里 **9 类 `delta == 0`**（`hdr+8+8*size` 恰好等于下一个类型描述符地址）；`Cache`/`LRUCache` 的 **delta=32**、`SharedMutableValue` **delta=20** 是 vtable 之后还有别的东西（未建模的尾随对象），**不为负** ⇒ 无越界。
- `Atomic`（`0x1009dedbc`）实测 `hdr=0x1009dedfc`：`0x1009dedfc = 13`（VTableOffset）、`0x1009dee00 = 1`（VTableSize）、槽 `0x1009dee04 = {flags=…, rel32}`；与补证15 §2.4 C 的「形似 `{0xd, 1}` 的对在 `desc+0x40`」**完全吻合**（旧口径把 `desc+0x38` 当表头，读到的 `0x80` 其实是泛型头里的 `NumKeyArguments=1`/`Flags=0` 附近字段）。
- `LRUNode`（`0x1009e290c`）同理 `hdr=0x1009e294c={15,1}`（补证15 推测 `{0xf,1}`，一致）。
- 泛型头的自洽性：`Atomic` 的描述符 `+0x2c=0x001a8ae0`（InstantiationCache 相对量）、`+0x30=0x0015a574`（Pattern）、`+0x34` 起 `{NumParams=1, NumRequirements=0, NumKeyArguments=1, Flags=0}` = u32 `0x00000001` / `0x00010000`…按 u16 读即 `1 / 0 / 1 / 0`，与「1 个泛型参数 T，0 条 requirement」吻合。

#### C. 修口径后总槽数（替代 ≈1905 估值）

`r382c_vt2.py`（`__swift5_types` 全 1110 条 → 402 个 Class 描述符 → **333 个 HasVTable**）：

| 指标 | 旧（补证14/15） | **新（本轮）** |
|---|---|---|
| HasVTable 类数 | 263 | **333**（402 个 Class 描述符中 69 个无 vtable） |
| Σ VTableSize | 2975 | **2350** |
| 最大单类 size | —（有垃圾 128/1663332） | **170**（无 >200 的类） |
| delta==0 / >0 / <0 | 136 / 117 / 10 | **236 / 97 / 0** |
| 越界类 | 9（泛型） | **0** |

**对账**：

| 分组 | 旧口径 | 新口径 |
|---|---|---|
| 旧 263 个「保留」类（`u32(hdr+4) ≤ 400`） | 2975 槽 | **1870** 槽（其中 9 个泛型类由 9×128=1152 降为 47） |
| 旧被 `size>400` 丢掉的 70 类 | 未计 | **480** 槽（flags：`0x80010050`×51、`0x81810050`×14、`0x800000d0`×3、`0xc0010050`×2） |
| 合计 | 2975（虚高） | **2350** |

⇒ 补证15 §一-7 的「≈1905」估值**偏离 445 槽**，根因有两层：① 泛型类 size 修正（−1105）；② 旧脚本 `if size > 400: return None` 把 **70 个**「非泛型但带 SingletonMetadataInitialization（`ks&3==1`）/ResilientSuperclass」的类整类丢掉（+480）。

### 2.4 条目 4：空槽按新分母重算（**闭合**）

#### A. 槽级统计（新分母 2350，`r382c_vt2.py`）

| 指标 | 旧（补证14，分母 2975） | **新（分母 2350）** |
|---|---|---|
| 空槽 `rel32 == 0` | 813（27.3%） | **973（41.40%）** |
| Impl 落 `__TEXT.__text` | 未单列 | **1268（53.96%）** |
| 落 `__TEXT.__const`（AFP） | 未单列 | **109（4.64%）** |
| 落 `__constg_swiftt` | 664（怪槽） | **973 = 恰等于空槽数**（自洽） |
| 其它 | 未单列 | **0** |

**自洽校验**：`Impl = (slot+4) + rel32`；当 `rel32==0` 时 `Impl = slot+4` = 该 rel32 字段自身地址，而所有 vtable 槽都住在 `__TEXT.__constg_swiftt` ⇒「落 `__constg_swiftt` 的槽数 973」**精确等于**「空槽数 973」⇒ 旧的「664 条怪槽」= 空槽（口径修正后不再异常）。1268 + 109 + 973 = 2350 ✔。

#### B. flags 直方图（`MethodDescriptorFlags`，全 32 位只有 8 种取值）

| flags | 槽数 | 旧（补证14 记忆值） | 语义（`MethodDescriptorFlags`：Kind=bit0..2，IsInstance=0x10，IsDynamic=0x20，IsAsync=0x40） |
|---|---|---|---|
| `0x10` | **940** | 172 | Kind=0(Method) + IsInstance |
| `0x01` | **349** | 148 | Kind=1(Init) |
| `0x12` | **339** | — | Kind=2(Getter) + IsInstance |
| `0x13` | **285** | — | Kind=3(Setter) + IsInstance |
| `0x14` | **285** | — | Kind=4(ModifyCoroutine) + IsInstance |
| `0x50` | **138** | — | Kind=0 + IsInstance + **IsAsync** |
| `0x00` | **8** | — | Kind=0，静态 |
| `0x41` | **6** | — | Kind=1 + **IsAsync** |

空槽与非空槽的 flags 分布几乎同构（空槽：`0x13`195 / `0x14`190 / `0x10`187 / `0x12`185 / `0x01`180 / `0x50`31 / `0x41`4 / `0x00`1；非空：`0x10`753 / `0x01`169 / `0x12`154 / `0x50`107 / `0x14`95 / `0x13`90 / `0x00`7 / `0x41`2）⇒ 「空槽」不是某类方法的特例，而是**普遍存在的占位**（占各类方法约 40%）。

**IsAsync（flags & 0x40）槽 = 144**（138 + 6），其中 **109 条**的 Impl 落 `__TEXT.__const`（AFP 记录 `{rel32→ramp, u32 ctx}`，例如槽 `0x1009de0…` 指向 `0x100984418`：字节 `e8b78aff 60010000` = rel −8177432 → ramp、ctx=0x160），另 35 条的 Impl 直接落 `__text`（同步 thunk）。⇒ 与补证15「IsAsync 0x40 指 `__const` AFP」口径一致，本轮补上精确计数（109/144 = 75.7%）。

#### C. 空槽抽样 3 例（确认 `Impl = slot+4` 语义）

| # | 所属类 | 槽地址 | 8 字节原文 | flags | rel32 | **Impl** |
|---|---|---|---|---|---|---|
| 1 | `PublicationCache`（`0x1009d71e4`）slot#0 | `0x1009d7218` | `01000000 00000000` | `0x01`（Init） | **0** | `0x1009d721c` = slot+4 |
| 2 | `OpenLocks`（`0x1009d7228`）slot#0 | `0x1009d725c` | `01000000 00000000` | `0x01`（Init） | **0** | `0x1009d7260` = slot+4 |
| 3 | `EbookCatalogAnchorTracker`（`0x1009d7884`）slot#0 | `0x1009d78c4` | `01000000 00000000` | `0x01`（Init） | **0** | `0x1009d78c8` = slot+4 |

中文解释：三例的 8 B 原文都是「`flags = 0x00000001`（Kind=1 = Init，静态）+ `rel32 = 0`」。按 `Impl = (slot+4) + rel32` 的求值公式，`rel32==0` ⇒ **Impl 恒等于该 rel32 字段自身地址（slot+4）**，即「未指向任何函数」的占位值（相对指针的 0 在 Swift ABI 里惯例表示 null，而本槽的 Impl 槽位是 `/*nullable*/ false` 的 `TargetCompactFunctionPointer`，故运行时若真去取址会得到字段自身地址）。**事实**：三例字节与公式。**推断（标注）**：这类空槽表示「该方法无独立实现/由运行时或超类补齐」，**未证实**（需 lldb 或 `Metadata.cpp initClassVTable` 源码核对）。

## 三、更正（前轮口径修正）

| 编号 | 旧口径（出处） | 本轮更正 | 依据 |
|---|---|---|---|
| **更正 1** | 补证15 §四-1「tag==0 走夹紧路，与 Swift 常规相反，方向待验证」 | **不反转**：`tag==0 ⇒ .some(payload)`、`tag==1 ⇒ .none`；三证（读支路 `0x10039fd34 tbz`、写侧 `0x1003b3b94 mov w8,#1 / strb w8,[x0,#0x128]`、IRGen `GenEnum.cpp:3059-3072`+`2318-2340`） | §2.1 B/C/D |
| **更正 2** | 补证15 §四-2「5 条 `__const` rel32 疑为『相对方法/见证记录区』；`__swift5_proto` 未命中 ⇒ 未定性」 | 5 条 = **5 个协议一致性描述符的 TypeRef 字段**（`BlockType : RawRepresentable/Hashable/Equatable/Encodable/Decodable`）；`__swift5_proto` **有** 5 个槽指向这些记录头（`0x100ac3780/784/788/834/838`）；未命中的原因是 proto 指向「记录」而非「类型描述符」 | §2.2 B/D |
| **更正 3** | 补证15 §四-2「rel32 基准 = 字段自身地址（+4 难判）」 | **rel32 基准 = 字段自身地址（不加 4）**：`0x10098181c + 0x578e0 = 0x1009d90fc`；`__swift5_proto` 槽同理（`0x100ac3780 + (−0x141f68) = 0x100981818`）。`TypeRef=相对直指针`、kind 在 Flags bit3..5 | §2.2 E |
| **更正 4** | 补证15 §一-7 / §2.4 D「越界类 = 9（全泛型）；修口径后槽总数 ≈ 1905」 | **越界类 = 0**；**泛型类 12 个**（补 3 个：`Cache 0x1009dee0c`、`LRUCache 0x1009e4850`、`Container 0x1009e48cc`）；**总槽数 = 2350 / 333 类**（旧 263 类是 `size>400` 过滤器的产物，被丢掉的 70 类共 480 槽） | §2.3 B/C |
| **更正 5** | 补证14 §一-7「空槽 813/2975 = 27.3%」 | 新分母 **2350**：空槽 **973（41.40%）**、`__text` 1268（53.96%）、AFP 109（4.64%）；旧 flags 直方图（0x10=172、0x01=148 …）作废，新直方图见 §2.4 B | §2.4 A/B |
| **更正 6** | 补证15 §2.4 C 例 1/2「泛型类的 vtable 头『比 0x38 再靠后 8 B（desc+0x40 附近）』待确认」 | **确认**：`Atomic` `hdr=0x1009dedfc`（desc+0x40）、`LRUNode` `hdr=0x1009e294c`（desc+0x40）；一般公式由 12 类实测给出（desc+0x40 / +0x4c / +0x58） | §2.3 B |

## 四、未证实

1. **`pageTextRange` 的业务赋值点**（哪条 `strb` 把 tag 写成 0/1）：全镜像 49 条 `strb/stur → [#0x100]`（排除 `sp`）已逐条核对，`TextReaderPageView` 的 `+0x100` 只见于 3 个 VWT 拷贝函数（`0x1003b361c/0x1003b3760/0x1003b3974`，原样搬运 tag），**没有**写字面常量的单点。方向本身已闭合（§2.1），缺的只是「谁在什么时候构造 `.some/.none`」。判据：对 VWT 槽 `0x100b2dd90+0x10/+0x18/+0x28` 的运行时调用点做 lldb 断点。
2. **空槽（rel32==0，973 条）的运行时语义**：`Impl=slot+4` 是公式事实；「表示无独立实现、由运行时/超类补齐」是**推断**（§2.4 C）。判定需要 `swift::initClassVTable`（`Metadata.cpp`）或 lldb 单步。
3. **`Cache`（+32 B）/ `LRUCache`（+32 B）/ `SharedMutableValue`（+20 B）与 97 个 `delta>0` 类的尾随对象**：本轮 walker 未建模 `GenericPackShapeDescriptor`、`InvertibleProtocolSet`、`TargetMethodDefaultOverrideDescriptor`、`TargetClassInstancePrefixDescriptor` 等可选尾部；这些类的 delta 为正说明 vtable 已完整、只是后面还有东西。逐类定性未做。
4. **泛型头之外的 `GenericRequirementDescriptor` 内容**：12 个泛型类的 `NumRequirements` 已读（0/1/2），但每条 12 B 的 `Param/Type/Flags` 未逐条解码（不影响 vtable 定位）。
5. **`Hashable` 一致性第 0 条 witness 的 mangled name**：`0x100a14784` 处字节为 `ff 07 16 ec 7b ff 00 00 53 61 79 01 50 49…`，按 C 字符串读不出（疑为带前缀的 mangled name 区），**待验证**；不影响 5 条一致性的定性。
6. **`TargetGenericWitnessTable` 尾随块**：5 条记录后 12 B 的 `WitnessTableSizeInWords` 读得 `0x0100`（256 words），与「3~4 个要求的小协议」直觉不符（疑为 `u16` 序或字段位置需再标定），**待验证**（不影响记录定性）。
7. **`BlockType` 一致性中 4 条 `flags=0x00030000` 的 `HasGenericWitnessTable` + `WitnessTablePattern=0`** 与补证23 的统计口径一致（resilient 一致性一律无静态表）；本轮未逐条跑 `swift_getWitnessTable` 的调用点去验证运行时落表。

## 五、本轮新脚本清单（均放 `/tmp/txtr/`）

| 文件 | 说明 | 关键产物 |
|---|---|---|
| `r382c_tag.py` | 全镜像扫 `strb/stur → [#0x100]` 站点，并按函数聚合 `0xf0/0xf8/0x100` 三件套 | 53 站点（49 非 sp）；候选 3 个（VWT 拷贝） |
| `r382c_tag2.py` | 每个 `[#0x100]` 站点回溯「源寄存器前因」，判定是否常量（`wzr`/`mov #1`/`ldrb`） | 常量 1 站点 5 个（均非本结构，除 `0x1003b3b98`） |
| `r382c_fieldov.py` | 含 `[#0x100]` 写点的函数按 `TextReaderPageView` 13 个字段偏移重叠度打分 | 最高分 `0x1003b3760`(12/13) = assignWithCopy |
| `r382c_triple.py` | 同基址 24 指令窗口内 `[#0xf0]+[#0xf8]+[#0x100]` 同现的「24 B Optional 赋值」候选 | 3 处，全部是拷贝函数 |
| `r382c_ctx.py` | 打印某地址前后 n 行 full.asm（上下文取证） | §2.1/§2.3 多处指令原文 |
| `r382c_hex.py` | 8/4 字节原始数据 dump + `r171_fixups.pkl` 解 fixup（rebase/bind） | VWT `0x100b2dd90` 全槽、5 条一致性记录原始字节 |
| `r382c_rel32.py` | 全镜像 4 B rel32 扫描（**注意：本轮实测本镜像的相对指针基准 = 字段自身地址，不是 +4**；脚本里用的 +4 版本对两个描述符命中 0，已据此修正结论口径） | 反例即证据（§2.2 E） |
| `r382c_proto.py` | `TargetProtocolConformanceDescriptor` 解码器（`at <rec>` / `find` / `list`），含 resilient witness 与 mangled-name/关联类型位 | 5 条 BlockType 一致性的协议名/witness 全解 |
| `r382c_vt2.py` | **Class 描述符 trailing-object 全量游走器**（Generic→Resilient→Foreign/Singleton→VTable→Override→…），输出每类 `hdr/VTableOffset/VTableSize/delta`、槽级统计 | 333 类 / 2350 槽 / delta 0:236 正:97 负:0；泛型 12 类头位；空槽 973 |

```bash
cd /tmp/txtr
python3 r382c_tag.py                                   # [x,#0x100] 写点全扫
python3 r382c_tag2.py                                  # 写点前因（常量/拷贝）
python3 r382c_fieldov.py                               # 字段重叠度打分
python3 r382c_hex.py 0x100b2dd80 0x100b2de40 8         # VWT 0x100b2dd90 全槽
python3 r382c_proto.py at 0x100981818 0x100981850 0x100981890 0x100982118 0x100982140
python3 r326_dump.py 0x1003b3b28 0x1003b3c60           # storeEnumTagSinglePayload（tag=1/0）
python3 r382c_vt2.py | sed -n '/泛型类/,$p'            # 12 泛型类头位 + 槽统计
```

