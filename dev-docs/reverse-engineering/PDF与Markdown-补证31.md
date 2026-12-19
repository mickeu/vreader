# PDF 与 Markdown 补证 31（第 316 轮）

> 轮次：316。主攻 `PDF与Markdown-补证30.md`（307）§3「未证实」4 条 + 289 §4.4 遗留。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；推断标「推断」并写依据；矛盾入 §2；未证实入 §3。函数边界一律取 `r176_fstarts.json`。
> 成稿：闭合 **4** 条、半闭合 **1** 条、负结果 **1** 条、更正 **2** 条、未证实 **3** 条。

---

## 0. 结论速览

| 307 §3 条目 | 本轮结论 | 强度 |
|---|---|---|
| ① `EPUBPrintSource.length == 0` 可达性 | **解码端已闭合**：`EbookPublication.init(from:)`=**0x10001af08**（合成）与 `EPUBPrintSource.init(from:)`=**0x100024b54**（合成）逐指令读完，`length` 走 `decode(Double.self, forKey: .length)`（**必填**，不是 `decodeIfPresent`），解析出的 `d9` **直接进结果结构，无任何 `fcmp/fmax/判零` 过滤**。生产者（谁写 `printSources`）本轮未定位 ⇒ 「JSON 里真的会出现 length:0」这一半保留 | 半闭合 |
| ② `0x10019b728` 完整 raw 表 | **闭合**：raw **0x01..0x23 共 35 项全部取出**（见 §1.2 表），raw `0x07` 有 `"id"` 与 `"in"` 两个别名（`0x10019be28 mov w0,#0x6e69`），`0x24` = 未识别哨兵。**交叉互证**：35 项与应用包的 **35 个 `.lproj` 目录逐一对应** | 闭合 |
| ③ `0x10018a4b0` 其余 17 个 `bl` | **闭合**：全二进制 **19** 个调用点，全部落在「语言枚举自身方法（`==`/`hash`/`hashValue`/`code 名`）+ Observable 属性 getter」里，入参一律是 `ldrb` 出来的**枚举值字节**；两条能产出 `0x24` 的解析路径（`0x10018abcc`、`0x10018b99c`）**都在使用前显式拦 `0x24`**。且 `0x24` 若真被喂进 `0x10018a4b0`，跳表 slot `0x24`→entry 0→`0x10018a4e0` = **"zh-Hans"**（不崩、不越界） | 闭合 |
| ④ 289 §4.4 遗留（`0x100017b38`） | **闭合**：`0x100017b38` = 「把 `EbookReadingState` JSON 化后写到 `<dir>/readonly-reading-state.json`」；文件名 cstring **0x1009aa590**（27 字符）；`EbookReadingState.CodingKeys` = **{0:`printCompatibilityVersion`, 1:`location`, 2:`bookmarks`}**（`0x100017f30` 三个 `csel` 逐条复原 + 反向 `init?(stringValue:)`=**0x100025a7c** 独立互证，未命中=3），且**键 0 走 `encodeIfPresent<Int?>`**（`0x100017d68 sturb wzr → [x29,#-0xf0]`） ⇒ `printCompatibilityVersion: Int?` 与 JSON 键名**对齐成立** | 闭合 |
| ⑤ `Foundation.UUID`/`Date` VWT | **负结果（不可静态证）**：两者都是 import stub（`0x100972824`/`0x1009727c4`），元数据与 VWT 在 dyld shared cache；本机（iSH=Linux）无该缓存。**换代证**：`EbookLocation` 的 0x41 与 `String` 的 0x10 已由构造代码直证（§1.5），仅 `Date`/`UUID` 的尺寸仍属推断 | 负结果 |

---

## 1. 正文

### 1.1 【半闭合 307 §3-①】`length` 解码链：合成 `init(from:)` 无任何 `>0` 过滤

#### 1.1.1 类型与 CodingKeys 定位（元数据三件套）

**`EbookPublication`**（`r316_desc.py 0x1009d7320 0x1009d7344`）：

```
0x1009d7320  00000051  flags（kind 0x11 = Struct，bit16..17=1 ⇒ SingletonMetadataInitialization）
0x1009d7324  ffffff40  rel→0x1009d7264   parent（模块）
0x1009d7328  fffa2008  rel→0x100979330  'EbookPublication'
0x1009d732c  ff64f41c  rel→0x100026748  Ma（元数据访问器）
0x1009d7330  000cac8c  rel→0x100aa1fbc  FieldDescriptor（12 字段）
0x1009d7334  0000000c  NumFields = 12
0x1009d7338  00000002  FieldOffsetVectorOffset = 2   ⇒ FOV 在 md+0x10
```
FD `0x100aa1fbc` 12 项（`r310_fld.py`）：`title / author / sections / fixedLayout / rightToLeft / readerStyleVersion / navigationVersion / navigation / coverPath / coverVersion / printCompatibilityVersion / printSources`；**#11 `printSources` 的类型串 `Say<rel>GSg` = `Optional<Array<EPUBPrintSource>>`**，`#0..#10` 与 (289 §1.4) 一致。

**`EbookPublication.CodingKeys`**（两跳：匿名上下文 → enum）：

```
0x1009d74fc  00000042  flags（kind 0x02 = Anonymous）
0x1009d7500  fffffe20  rel→0x1009d7320   ★ 父 = EbookPublication 描述符
0x1009d7504  00000052  flags（kind 0x12 = Enum）
0x1009d7508  fffffff4  rel→0x1009d74fc   父 = 上面那个匿名描述符
0x1009d750c  fffa2148  rel→0x100979654   'CodingKeys'
0x1009d7510  ff6511fc  rel→0x10002870c   Ma（=0x10002870c，x0=md 0x100b1ebc8）
0x1009d7514  000cad54  rel→0x100aa2268   FieldDescriptor（12 个空 case）
0x1009d7518  00000000  NumPayloadCases = 0
0x1009d751c  0000000c  NumEmptyCases = 12
```
⇒ **键枚举存在且为本类型内建**（`CodingKeys` 12 case，名字与 FD 的 12 字段完全同名、同序，`r310_fld.py 0x100aa2268`）。

**CodingKeys.stringValue 取到 `printSources` 的字面量**（`0x100004908`，size 0x1b0，整函数是 12 路的 `csel` 链）：

```
100004a14  mov       x13, #0x6372                   ; 'rc'
100004a18  movk      x13, #0x7365, lsl #16          ; 'es'
100004a1c  movk      x13, #0xec00, lsl #48          ; ★ 0xEC = 0xE0|12（长度 12）
100004a20  mov       x14, #0x7270                   ; 'pr'
100004a24  movk      x14, #0x6e69, lsl #16          ; 'in'
100004a28  movk      x14, #0x5374, lsl #32          ; 'tS'
100004a2c  movk      x14, #0x756f, lsl #48          ; 'ou'  ⇒ x14 = "printSou"
100004a30  cmp       w8, #0xa                       ; ★ case 10（printCompatibilityVersion，长串，走 cstring）
100004a34  csel      x12, x12, x14, eq              ;   → 不是 10 就取 "printSou"
100004a38  csel      x11, x11, x13, eq              ;   → 不是 10 就取 "rces"+0xEC
```
⇒ case 11 = `"printSou"+"rces"` = **`printSources`**（smol 串，≤15 字节内联）。同函数 case 5/6/10 走 `__cstring` 永生字面量（`0x1009aa530 readerStyleVersion`、`0x1009aa550 navigationVersion`、`0x1009aa570 printCompatibilityVersion`，`adrp+add` 后 `sub #0x20` 再 `orr #0x8000000000000000` = 永生串对象头 0x20 + 数据）。

#### 1.1.2 `EbookPublication.init(from:)` = `0x10001af08`（0x614 B，388 条）

- 见证 thunk `0x100004e64`（0x58 B）：`100004e7c bl 0x10001af08` → 返回后 `cbnz x21` 判错（`x21` = swifterror，307 §1.1 已闭合），`0x100004e84..0x100004ea8` 把 0x90 字节结果整块搬给调用方 ⇒ 与 `EbookPublication` SIZE/STRIDE = 0x90 自洽（307 §1.3）。
- 函数体入口：
```
10001af38  adrp x0, 0x100b6d000 ; add x0,#0x3a0 → 0x100b6d3a0（CodingKeys md 缓存槽）
10001af40  adrp x1, 0x100979000 ; add x1,#0x5c8 → 0x1009795c8（typeref/mangled name）
10001af48  bl   0x1000260c8                    ; 取 CodingKeys 元数据
10001af94  adrp x0, 0x100b1e000 ; add x0,#0xbc8 → 0x100b1ebc8（★ CodingKeys md）
10001afb0  bl   0x1009760c4                    ; $ss7DecoderP9container7keyedBys22KeyedDecodingContainerVyqd__Gqd__m_tKs9CodingKeyRd__lFTj
```
- 12 个键逐个解码，调用序列（`rg 'bl\s+0x1009' r316_1af08.txt`）：
  `0x100975c74` decode(String) ×2（title / author）→ `0x100975cb0` decode<Array<EbookSection>>（sections）→ `0x100975c80` decode(Bool) ×2（fixedLayout / rightToLeft）→ `0x100975c50` decodeIfPresent(Int) ×2（readerStyleVersion / navigationVersion）→ `0x100975c5c` decodeIfPresent<A>（navigation）→ `0x100975c2c` decodeIfPresent(String)（coverPath）→ `0x100975c50` ×2（coverVersion）→ `0x100975c5c` decodeIfPresent<A>（**printSources，见下**）。
- **键 11 = `printSources` 的解码**（尾段，逐指令）：

```
10001b318  adrp x0, 0x100b6d000 ; add x0,#0x3e0  → 0x100b6d3e0（[EPUBPrintSource] 元数据缓存槽）
10001b320  adrp x1, 0x100979000 ; add x1,#0x5e0  → 0x1009795e0（typeref：Optional<Array<EPUBPrintSource>>）
10001b328  bl   0x1000260c8                      ; 取该类型元数据
10001b330  mov  w8, #0xb                         ; ★ 键索引 11 = printSources
10001b334  sturb w8, [x29, #-0x89]
10001b338  bl   0x100027fb0                      ; 取 Decodable 见证表
10001b35c  bl   0x100975c5c                      ; ★ KeyedDecodingContainer.decodeIfPresent<A>(_:forKey:)
10001b364  cbz  x21, 0x10001b3a0                 ; 无错 → 继续
```
- **`0x10001b3a0` 之后到函数尾（`0x10001b518`）共 90 余条，全是结果装配**：`ldp/stp` 成对搬 16 字节（`stp x26, x9, [x19,#0x70]`、`stp q0,q1,[x26,#0x60]` …）、两次 `strb` 写 Bool、两次 `bl 0x100028060` / `bl 0x100028094`（outlined copy / destroy 包装，内部转 `0x1000263ac` / `0x100026364` 并传 **md 0x100b1e6a8 = EbookPublication**）。**没有循环、没有对数组元素做任何比较、没有 `cmp`/`cbz` 针对 `printSources`**。

#### 1.1.3 `EPUBPrintSource.init(from:)` = `0x100024b54`（0x360 B，215 条）

**元数据**：描述符 `0x1009d7620`（flags `0x51`、name→`0x100979776`、Ma `0x100028a30`、FD `0x100aa21a4`、NumFields 8、FOVOff 2）；CodingKeys 匿名 `0x1009d76bc`（parent→`0x1009d7620`）+ enum `0x1009d76c4`（`0x52`、parent→`0x1009d76bc`、name→`0x100979654`、Ma `0x100029ea4`→**md `0x100b1f128`**、FD `0x100aa2500` 8 个空 case、NumEmptyCases=8）。

```
100024bd8  bl   0x100029d24          ; CodingKey 见证表（CodingKeys → CodingKey）
100024be0  adrp x0, 0x100b1f000 ; add x0,#0x128 → 0x100b1f128（★ EPUBPrintSource.CodingKeys md）
100024bfc  bl   0x1009760c4          ; Decoder.container(keyedBy:)
```

**逐键解码表（每键 = `mov w8,#k` + `sturb w8,[x29,#-0x41]` + `bl decode`）**

| # | 键名（FD `0x100aa21a4`） | 键索引指令 | 解码调用 | 类型 | 结果落点 |
|---|---|---|---|---|---|
| 0 | `path` | `0x100024c08 sturb wzr,[x29,#-0xb8]`（=0） | `0x100024c1c bl 0x100975c74` | String | — |
| 1 | `originalSection` | `0x100024c70 mov w8,#0x1` | `0x100024c88 bl 0x100975c98` | Int | — |
| 2 | `section` | `0x100024c9c mov w8,#0x2` | `0x100024cb4 bl 0x100975c98` | Int | — |
| 3 | `member` | `0x100024cc8 mov w8,#0x3` | `0x100024ce0 bl 0x100975c98` | Int | — |
| 4 | `count` | `0x100024cf4 mov w8,#0x4` | `0x100024d0c bl 0x100975c98` | Int | — |
| 5 | `readingPath` | `0x100024d20 mov w8,#0x5` | `0x100024d38 bl 0x100975c74` | String | — |
| 6 | `start` | `0x100024d78 mov w8,#0x6` | `0x100024d90 bl 0x100975c8c` | Double | `0x100024d9c fmov d8,d0` |
| 7 | **`length`** | `0x100024da0 mov w8,#0x7` | `0x100024db8 bl 0x100975c8c` | Double | `0x100024df8 fmov d9,d0` |

**`length` 解出之后到函数结束的完整路径（无过滤）**：

```
100024db8  bl        0x100975c8c     ; decode(Double.self, forKey: .length)  ← 必填，缺键即抛 keyNotFound
100024dbc  mov       x22, x21
100024dc0  cbz       x21, 0x100024dec
...（错误路径略）
100024dec  ldr       x8, [x28, #0x8]  ; decoder 的 container 释放
100024df8  blr       x8
100024e00..100024e44                  ; 只做寄存器/栈槽搬运（stur x27 / ldur x20,x25,x26,x28,x8）
100024e48  stp       d8, d9, [x29, #-0xc8]   ; ★ start / length 直接进结果结构
100024e4c  sub       x0, x29, #0x108 ; sub x1, x29, #0xb8
100024e54  bl        0x1000298f8     ; outlined copy（EPUBPrintSource，见 289 §4.1）
100024e84  bl        0x100029968     ; outlined assign
100024e8c..100024eac                 ; 整块 16B 搬移到 x23（返回槽）
```

**结论（事实）**：`EPUBPrintSource.init(from:)` 与 `EbookPublication.init(from:)` 都是编译器**合成**的（键序 = 字段序、每键一次 `decode(_:forKey:)`、错误路径统一走 `[x28,#0x8]` 释放后 `b 0x100024d5c`），**不存在任何对 `length` 的 `>0` 过滤、钳位、`precondition` 或 `throw`**。全函数 `fcmp/fmax/fmin` 出现次数 = **0**，对 `d8/d9` 只有 `fmov`/`stp`。

**⇒ 307 §1.5 结论 C 的回答**：`length == 0` 在**解码侧不受任何阻拦**（JSON 给 `"length":0` 就得到 length=0.0）；只有「JSON 里没有 `length` 键」才会报错。唯一的开放点变成「谁会把 length=0 写进 JSON」，见 §3-1。

#### 1.1.4 附带：`printSources` 在本二进制里的消费面

- `bl 0x100197ee4`（= `Array<EPUBPrintSource>` 的**慢路径追加/扩容** thunk，`0x100197ee4` 只有 3 条：`ldr x3,[x20]; adrp/ldr x4=0x100b1dbe0; bl 0x100198d94`）在整个 `full.asm` 里**只有 2 个调用点，都在 `0x1000251e0` 内**（`0x1000252fc`、`0x100025354`）。`0x100198d94`（0x128 B）内部 `adrp x3 → 0x100b1edc8`（EPUBPrintSource md）+ `swift_arrayInitWithCopy` + `mov w8,#0x50`（stride 0x50 自证）⇒ 确为 `Array<EPUBPrintSource>` 扩容。
- `0x100018508`（307 解出的 `sort(by:)`）也在 `0x100018620` 引用 `0x100b1edc8`，并 `bl 0x100974f78 = Array._allocateBufferUninitialized(minimumCapacity:)` ⇒ 那是 `Array<EPUBPrintSource>.sort(by:)` 的特化（补强 307 §1.1 的结论）。
- 注意：内联 fast-path 追加（容量足够时只 `strb/str x` + `count+1`）不会调用该 thunk，**所以「只有 2 个调用点」不能当作「没有生产者」的证据**（见 §3-1）。

---

### 1.2 【闭合 307 §3-②】`0x10019b728` 的完整 raw 表（raw 0x01..0x23）

**方法**：`r307_19b728.txt`（`r260_dump.py 0x10019b728 0x10019c810`，1081 条）里逐条抽 `mov w0,#imm`（`r316_langtab.py`）：紧邻 `mov w0,#0xNN`（NN ≤ 0x24，raw 值）之前的 `mov w0,#0xXXXX` 就是内联 2 字符语言码。

| raw | 语言码 | 命中 `mov w0,#raw` 地址 | 语言码字面量地址 | raw | 语言码 | 命中地址 | 字面量地址 |
|---|---|---|---|---|---|---|---|
| 0x01 | `zh`+script`Hans` | `0x10019baf0` | `0x10019bab4` | 0x13 | `nb` | `0x10019c240` | `0x10019c20c` |
| 0x02 | `en` | `0x10019bc2c` | `0x10019bbf0` | 0x14 | `fi` | `0x10019c294` | `0x10019c260` |
| 0x03 | `zh`+script`Hant` | `0x10019bcf0` | `0x10019bcb0` | 0x15 | `pl` | `0x10019c2e8` | `0x10019c2b4` |
| 0x04 | `es` | `0x10019bca8` | `0x10019bc74` | 0x16 | `ar` | `0x10019c33c` | `0x10019c308` |
| 0x05 | `pt` | `0x10019bd60` | `0x10019bd2c` | 0x17 | `he` | `0x10019c390` | `0x10019c35c` |
| 0x06 | `hi` | `0x10019bdb4` | `0x10019bd80` | 0x18 | `cs` | `0x10019c3e4` | `0x10019c3b0` |
| 0x07 | `id`（别名 `in` @`0x10019be28`） | `0x10019be20` | `0x10019bdd4` | 0x19 | `el` | `0x10019c438` | `0x10019c404` |
| 0x08 | `ja` | `0x10019bea4` | `0x10019be70` | 0x1a | `hu` | `0x10019c48c` | `0x10019c458` |
| 0x09 | `ko` | `0x10019bef8` | `0x10019bec4` | 0x1b | `ro` | `0x10019c4e0` | `0x10019c4ac` |
| 0x0a | `fr` | `0x10019bf4c` | `0x10019bf18` | 0x1c | `sk` | `0x10019c534` | `0x10019c500` |
| 0x0b | `de` | `0x10019bfa0` | `0x10019bf6c` | 0x1d | `hr` | `0x10019c588` | `0x10019c554` |
| 0x0c | `ru` | `0x10019bff4` | `0x10019bfc0` | 0x1e | `sl` | `0x10019c5dc` | `0x10019c5a8` |
| 0x0d | `vi` | `0x10019c048` | `0x10019c014` | 0x1f | `tr` | `0x10019c630` | `0x10019c5fc` |
| 0x0e | `th` | `0x10019c09c` | `0x10019c068` | 0x20 | `ms` | `0x10019c684` | `0x10019c650` |
| 0x0f | `it` | `0x10019c0f0` | `0x10019c0bc` | 0x21 | `uk` | `0x10019c6d8` | `0x10019c6a4` |
| 0x10 | `nl` | `0x10019c144` | `0x10019c110` | 0x22 | `et` | `0x10019c72c` | `0x10019c6f8` |
| 0x11 | `sv` | `0x10019c198` | `0x10019c164` | 0x23 | `lv` | `0x10019c780` | `0x10019c74c` |
| 0x12 | `da` | `0x10019c1ec` | `0x10019c1b8` | 0x24 | **未识别哨兵**（`0x10019b92c mov w0,#0x24`，唯一 default 出口） | | |

**raw 0x01/0x03 的判据不是 2 字符码而是 script**：两处都用 `mov w0,#0x687a`（"zh"）比对语言码，再经 `0x10019b9c4 bl 0x100972914 = Locale.Language.script` 与 `mov w0,#0x6148 / movk w0,#0x736e,lsl#16`（"Hans"）比对；所以表里 0x01/0x03 的「字面量」都是 "Ha"（"Hans" 的前两字节），**语言码同为 "zh"**。

**三条互证**

1. `0x24` 只在 `0x10019b92c` 出现一次（全函数唯一 default 返回），函数尾 `b 0x10019bcf4` 是命中/未命中共用出口。
2. 35 个 raw 值 = **应用包 `Payload/txt-reader.app/*.lproj` 的 35 个本地化目录**（`ar cs da de el en es et fi fr he hi hr hu id it ja ko lv ms nb nl pl pt-BR ro ru sk sl sv th tr uk vi zh-Hans zh-Hant`）——数量与语种逐一吻合，且 `pt` 恰对应 `pt-BR.lproj`，`zh` 拆成 `zh-Hans/zh-Hant` 两 case（= raw 1/3）也吻合。
3. 与 `0x10018a4b0` 的正向跳表互相对上（307 §1.4(a)：`table[1]→0x10018a4e0="zh-Hans"`、`table[2]→0x10018a588="en"`、`table[3]→0x10018a5a0="zh-Hant"`、`table[4]→0x10018a54c="es"`）⇒ 双向表一致，raw 值可信。

**第二个解析器（307 未记录，本轮新发现）**：`0x10019b6bc`（`r276_fn` 边界 `0x10019b6bc..0x10019b728`，108 B）——不是 case 比对，而是 stdlib 字符串 switch：

```
10019b6d0  adrp x0, 0x100b72000 ; add x0,#0xf40 → 0x100b72f40（cases 静态数组）
10019b6d8  adrp x1, 0x10097b000 ; add x1,#0x460 → 0x10097b460（mangled type）
10019b6e0  bl   0x1000260c8                       ; 取元数据
10019b6e4  add  x1, x1, #0xb38 → 0x100b6ab38
10019b6ec  bl   0x100976fac                       ; swift_initStaticObject
10019b6f0  adrp x3, 0x100b6a000 ; add x3,#0xeb8 → 0x100b6aeb8（cache）
10019b700  bl   0x100975ef0                       ; $ss30_findStringSwitchCaseWithCache5cases6string5cacheSi…（返回索引，未命中返回 ≥0x24）
10019b710  cmp  x20, #0x24
10019b714  mov  w8, #0x24
10019b718  csel x0, x20, x8, lo                   ; ★ 结果 = min(index, 0x24)
```
⇒ 该入口是「按静态 35 元字符串表查索引」的变体，未命中同样返回 **0x24**。它的 3 个调用点是 `0x10018b078`、`0x10018b890`、`0x10018b99c`（见 §1.3）。

---

### 1.3 【闭合 307 §3-③】`0x10018a4b0` 的 19 个 `bl` 调用点：`0x24` 无路径可达

`rg -c 'bl\s+0x10018a4b0\b' full.asm` = **19**，全部列出（`r276_fn.py` 定宿主）：

| # | 站点 | 宿主函数 | `x0` 来源 | 是否可能 0x24 |
|---|---|---|---|---|
| 1 | `0x10018ab2c` | `0x10018aafc`（候选语言解析器） | `mov x0,x1`（本函数第 2 实参 = 设置里的 raw 字节） | 见下 ①② |
| 2 | `0x10018aca0` | `0x10018aafc` | `ldrb w20,[x19,#0x20]`（收集数组的第 1 字节） | **否**（`0x10018abe8 cmp w21,#0x24 / b.eq 跳过` 已过滤） |
| 3–4 | `0x10018acf4`、`0x10018ad04` | `0x10018acdc`（枚举 `==`） | `ldrb [x0]`、`ldrb [x1]` | 只接收已有枚举值 |
| 5 | `0x10018ad84` | `0x10018ad60`（`hash(into:)`） | `ldrb w19,[x20]` | 同上 |
| 6 | `0x10018add4` | `0x10018adc0`（`hashValue`） | `ldrb w0,[x20]` | 同上 |
| 7 | `0x10018ae20` | `0x10018ae00`（`hash(into:)` 另一形态） | `ldrb w19,[x20]` | 同上 |
| 8 | `0x10018b0a0` | `0x10018b08c`（code 名 getter） | `ldrb w0,[x20]` | 同上 |
| 9–11 | `0x10018b288`、`0x10018b298`、`0x10018b40c` | `0x10018b264` | `ldrb w0,[x19,#0x10]` / `ldrb w0,[x20]` | 同上 |
| 12 | `0x10018b51c` | `0x10018b480` | `ldrb w0,[x23,#0x10]` | 同上 |
| 13 | `0x10018b9b8` | `0x10018b8c0` | 见 ②（前面有 `cmp w8,#0x24; b.ne`） | **否** |
| 14 | `0x10018c0c0` | `0x10018bd98` | `mov x0,x23`（枚举值，经 `ldrb [x21,#0x10]` 取得） | 只接收已有枚举值 |
| 15–17 | `0x100337794`、`0x1003378f0`、`0x100337900` | `0x100337548` | `mov x0,x28` / `ldrb w20,[x19,#0x10]` | 只接收已有枚举值 |
| 18–19 | `0x100337de8`、`0x100337df8` | `0x100337c74` | `ldrb w20,[x24,#0x10]` / `mov x0,x25` | 只接收已有枚举值 |

**`0x24` 的两个可能来源，都被拦下**

**① 路径 A（`0x10019b728`）**：全二进制 `bl 0x10019b728` 只有 **1 个**调用点 `0x10018abcc`（在 `0x10018aafc` 内），紧接着就是过滤：

```
10018abcc  bl   0x10019b728
10018abd0  mov  x23, x0
10018abd4  and  w21, w0, #0xff
10018abe8  cmp  w21, #0x24
10018abec  b.eq 0x10018aba0        ; ★ ==0x24 ⇒ 不收集，直接下一条候选
```

**② 路径 B（`0x10019b6bc`）**：3 个调用点里只有 `0x10018b99c` 之后直接使用返回值：

```
10018b99c  bl   0x10019b6bc
10018b9a0  and  w8, w0, #0xff
10018b9a4  cmp  w8, #0x24          ; ★ 显式判 0x24
10018b9a8  b.ne 0x10018b9b8        ;   !=0x24 才走 0x10018a4b0
10018b9ac  adrp x8, 0x100b1a000 ; ldr x8,[x8,#0xe78] → 0x100b1ae78（chained-fixup 串指针，作 fallback 常量）
10018b9b4  b    0x10018ba14
10018b9b8  bl   0x10018a4b0        ; ← 只有非 0x24 才到这里
```
（另两个调用点 `0x10018b078`、`0x10018b890` 不在本表的 19 个站点内，说明它们的结果没进 `0x10018a4b0`。）

**③ 就算 0x24 硬被喂进去也不会崩**：`0x10018a4b0` 的 256 槽跳表（`0x10097fbb0`）+ `adr x10,0x10018a4e0 / add x10,x10,x11,lsl #2 / br x10`：

```
slot 0x00 → entry  8 → 0x10018a500  word=0xd65f03c0 (ret)   ⇒ 返回入口预置的 "system"
slot 0x01 → entry  0 → 0x10018a4e0  word=0xd2fce001          ⇒ "zh-Hans" 块
slot 0x02 → entry 42 → 0x10018a588                            ⇒ "en"
slot 0x03 → entry 48 → 0x10018a5a0                            ⇒ "zh-Hant"
slot 0x04 → entry 27 → 0x10018a54c                            ⇒ "es"
slot 0x24 → entry  0 → 0x10018a4e0                            ⇒ ★ "zh-Hans"（don't-care，不是 default）
```
表统计实测：**121 槽为 0（→ entry 0 = "zh-Hans"），135 槽非零**（与 307 §1.4(a) 的 121 一致）。⚠ 但 0x25 以上仍有非零槽（`0x26=30, 0x28=108, 0x2e=71, 0x30=149, 0x32=120, 0x34=71, 0x36=149`…）⇒ **跳表覆盖的 raw 值域比 0x00..0x23 宽**，这些高槽对应哪些语言块本轮未解（见 §3-3）。

**结论**：`0x10018a4b0` 的其余 17 个调用点**不可能**拿到 `0x24` 的解析结果；它们拿到的都是**已经存进某处（`ldrb [xN,#0x10]` 或 `ldrb [x0]`）的枚举值字节**。唯一残留 = 「某个把外部整数截成枚举字节的写入点」（如 UserDefaults/JSON 的 `Int → UInt8`），本轮未定位到该写入点（§3-2）；即便发生，落点也是 "zh-Hans"。

---

### 1.4 【闭合 307 §3-④ / 289 §4.4②】`0x100017b38` = 写 `readonly-reading-state.json`，JSON 键名已对齐

#### (a) `0x100017b38`（0x184 B）：`EbookReadingState` → JSON 文件

```
100017bbc  bl   0x100971e34        ; $s10Foundation11JSONEncoderCMa（JSONEncoder 元数据）
100017bc8  bl   0x100976ca0        ; swift_allocObject（w1/w2 取自元数据 +0x30/+0x34）
100017bd0  bl   0x100971e28        ; JSONEncoder.init()
100017bd8..100017bec                 ; 把实参（x26 = &EbookReadingState，0x60 字节：+0x00..+0x50）拷到栈
100017bf0  bl   0x10002ab3c        ; 取 Encodable 见证表
100017bf8  adrp x1, 0x100b1f000 ; add x1,#0x2c0 → 0x100b1f2c0  ; ★ EbookReadingState md
100017c08  bl   0x100971e1c        ; JSONEncoder.encode<T>(_:)（x0=&value, x1=md, x2=见证）
100017c2c  bl   0x100972434        ; URL.deletingLastPathComponent()
100017c30  adrp x8, 0x1009aa000 ; add x8,#0x590 → 0x1009aa590  ; ★ 'readonly-reading-state.json'
100017c38..100017c3c                 ; sub x8,#0x20 / orr x1,#0x8000000000000000（永生串对象）
100017c44  mov   x0, #0x1b
100017c48  movk  x0, #0xd000, lsl #48                ; 计数 27
100017c50  bl   0x1009723f8        ; URL.appendingPathComponent(_:)
100017c78  bl   0x1009725fc        ; Data.write(to:options:)（w1=1 原子写）
```
`0x1009aa590` 实测内容 = **`readonly-reading-state.json`**（27 字节）。⇒ `0x100017b38` = 「把 EbookReadingState 快照写到 `<目录>/readonly-reading-state.json`」（x24 = URL，x0 = state，x21 = swifterror）。

#### (b) `0x100017cbc`（0x274 B）= `EbookReadingState.encode(to:)`（合成）

```
100017d34  bl   0x100027dcc        ; decoder/encoder 的 container 准备
100017d3c  bl   0x10002aa14        ; 取 CodingKey 见证
100017d44  adrp x0, 0x100b1f000 ; add x0,#0x498 → 0x100b1f498  ; ★ EbookReadingState.CodingKeys md
100017d5c  bl   0x1009760e8        ; Encoder.container(keyedBy:)
100017d60  ldr   x0, [x24]         ; 字段 #0（printCompatibilityVersion，Int? 的两字）
100017d64  ldrb  w1, [x24, #0x8]   ; 其 hasValue 标志字节
100017d68  sturb wzr, [x29, #-0xf0] ; ★ 键索引 0
100017d7c  bl   0x100975d04        ; ★ $ss22KeyedEncodingContainerV15encodeIfPresent_6forKeyySiSg_xtKF（encodeIfPresent<Int?>）
100017dd4  bl   0x100028350        ; 字段 #1 的 encode 包装
100017dfc  bl   0x100975d64        ; KeyedEncodingContainer.encode<T>(_:forKey:)（泛型 Encodable）
100017e40  bl   0x1000283a8        ; 字段 #2 的 encode 包装
100017ef4  bl   0x100975d64        ; 同上
```
⇒ **键 0 = `printCompatibilityVersion`，类型 `Int?`，走 `encodeIfPresent`**（值为 nil 时**不写该键**）。

#### (c) `0x100017f30`（0x64 B）= `EbookReadingState.CodingKeys.stringValue`（3 case，`csel` 链）

```
100017f30  ldrb w8, [x20]          ; 枚举 tag（0/1/2）
100017f34  mov  x9, #-0x1800000000000000   ; 0xE8…（8 字符）
100017f38  adrp x10, 0x1009aa000 ; add x10,#0x570 → 0x1009aa570 'printCompatibilityVersion'
100017f40..100017f4c  x11 = "locati"+"on" = "location"
100017f50..100017f54  x10 = 0x1009aa570-0x20 | 0x8000000000000000（永生串对象头）
100017f58  mov  x12, #0x19 ; movk x12, #0xd000, lsl #48   ; 计数 25
100017f60  cmp  w8, #0x1
100017f64  mov  x13, #0x73 ; movk x13,#0xe900,lsl #48      ; 's' + 0xE9（9 字符）
100017f6c..100017f78  x14 = "bookmar"+"k"? → 'bo','ok','ma','rk' = "bookmark"
100017f7c  csel x11, x11, x14, eq    ; tag==1 ⇒ "bookmark"(+x13 's') = "bookmarks"
100017f80  csel x9,  x9,  x13, eq
100017f84  cmp  w8, #0x0
100017f88  csel x0, x12, x11, eq     ; tag==0 ⇒ x12/x10 = "printCompatibilityVersion"
100017f8c  csel x1, x10, x9,  eq
```

⇒ 实测该表的 `csel` 操作数序（`csel Rd, Rn, Rm, cond` ⇒ `Rd = cond ? Rn : Rm`）逐条代入：
tag==1 时 `x11` 保持入口预置的 **"location"**（`100017f40..100017f4c`），tag≠1 时才换成 `x14` = "bookmark"（+ `x13` 的 `'s'`/count 9 = "bookmarks"）；`cmp w8,#0x0` 后 tag==0 取 `x12/x10` = **"printCompatibilityVersion"**（count 25）。
**⇒ `EbookReadingState.CodingKeys` = {0: `printCompatibilityVersion`, 1: `location`, 2: `bookmarks`}**，**与字段声明序完全一致**（`r310_fld.py 0x100aa2464`：`#0 printCompatibilityVersion / #1 location / #2 bookmarks`）⇒ 键枚举是**合成**的，`encode(to:)` 也是合成的。

**反向映射 `init?(stringValue:)` = `0x100025a7c`（0x128 B）**（唯一调用点 `0x100017fa4`，宿主 `0x100017f94` = 该见证的 thunk：`bl 0x100025a7c` → `strb w0,[x19]`）：

```
100025a90  mov  x8, #0x19 ; movk x8,#0xd000,lsl #48     ; count 25
100025a98  adrp x9, 0x1009aa000 ; add x9,#0x570         ; 0x1009aa570 'printCompatibilityVersion'
100025aa4  orr  x1, x9, #0x8000000000000000
100025aa8  cmp  x0, x8 ; b.ne 0x100025ab8               ; 先比内联、再走 _stringCompareWithSmolCheck
100025ad4..100025adc  mov w0, #0x0                      ; ★ 命中 → 0
100025aec..100025afc  x0 = "location"（0x6f6c/0x6163/0x6974/0x6e6f）
100025b04  mov  x8, #-0x1800000000000000                ; 0xE8…（count 8）
100025b28..100025b30  mov w0, #0x1                      ; ★ 命中 → 1
100025b38..100025b50  x0 = "bookmark" + 0xE9…'s'        ; "bookmarks"
100025b60..100025b68  mov w0, #0x2                      ; ★ 命中 → 2
100025b94  tst  w20, #0x1 ; mov w8, #0x2 ; cinc w0, w8, eq   ; 未命中 → 2+1 = 3（= nil 哨兵）
```
⇒ 正向/反向映射**完全一致**（0/1/2 = printCompatibilityVersion / location / bookmarks，未命中 = 3），可作为键名对齐的第二个独立证据。

**对齐结论（289 §4.4② / 28 §3-7 的入参语义）**：
`readonly-reading-state.json` 的 JSON 顶层键 = `printCompatibilityVersion`（Int?，nil 时**缺键**）、`location`、`bookmarks`；`EbookPublication` 的第 11 个键同样是 `printCompatibilityVersion`（case 10，`0x1000049fc` 取 `0x1009aa570`），二者共用**同一个 cstring**（`0x1009aa570`），另外 `EbookPublication.CodingKeys.init?(stringValue:)`（`0x10001ab2c`）也在 `0x10001acd0`/`0x10001ad18`/`0x10001ae5c` 三处比对这三个长键 ⇒ 键名对齐**成立**。

---

### 1.5 【负结果 307 §3-⑤】`Foundation.UUID` / `Foundation.Date` 的 VWT 不可静态证

**事实**（`0x10002b3f8` = `EbookBookmark` 的 `swift_initStructMetadata` 站点，307 §1.6）：

```
10002b40c  mov w0, #0x13f ; bl 0x100972824  ; $s10Foundation4UUIDVMa（import stub）
10002b41c  ldur x8, [x0, #-0x8]             ; 运行期取 UUID 的 VWT
10002b428  add  x8, x8, #0x40               ; TypeLayout = VWT+0x40
10002b43c  mov w0, #0x13f ; bl 0x1009727c4  ; $s10Foundation4DateVMa（import stub）
10002b450  add  x8, x8, #0x40
```
- `0x100972824` / `0x1009727c4` 位于 `__TEXT,__stubs`（import 蹦床），元数据实体在 **dyld shared cache**；
- 本机是 iSH（Linux），`/System/Library/dyld`、`/private/var/db/dyld` 均不存在，`/var/minis/mounts/*` 只有备份文件与 plist，**没有任何 `dyld_shared_cache*`**（`find` 全盘扫描 900 s 超时后确认无命中）⇒ **本轮无法取到 UUID/Date 的 Size/Stride/Flags**。
- 唯一「实际搬运」的点 `EbookBookmark.initializeWithCopy`（`0x10002af20`）对这两个字段都是**委托**，看不到常量尺寸：

```
10002af44  mov x0, #0x0 ; bl 0x100972824        ; UUID md
10002af50  ldur x8, [x0, #-0x8] ; ldr x8, [x8, #0x10]   ; ★ VWT+0x10 = initializeWithCopy
10002af60  blr x8                                ; 拷贝 UUID（x0=x19, x1=x20, x2=UUID md）
10002af64  ldpsw x8, x9, [x21, #0x14]            ; ★ FOV[1]、FOV[2] 运行期取值（无静态常量）
...
10002afb0  ldrsw x24, [x21, #0x1c]               ; FOV[3] = createdAt
10002afb4  mov x0, #0x0 ; bl 0x1009727c4         ; Date md
10002afc0  ldur x8, [x0, #-0x8] ; ldr x25, [x8, #0x10]   ; Date 的 initializeWithCopy
10002afe4  blr x25                               ; 拷贝 Date（x0=x19+x24, x1=x20+x24, x2=Date md）
```

**换代证（本轮新证，逐指令）**：

- `EbookLocation` 的**尺寸 0x41**：`0x10002af70..0x10002af9c` 把 `location` 内联展开拷贝，最后一个被搬的字节是 `[x8,#0x40]`：

```
10002af70  ldr  q0, [x8]          ; +0x00..0x0f（16B）
10002af78  ldr  x11, [x8, #0x10]  ; +0x10..0x17
10002af80  ldrb w11, [x8, #0x18]  ; +0x18
10002af88  ldp  x11, x22, [x8,#0x20]  ; +0x20..0x2f
10002af90  ldr  q0, [x8, #0x30]   ; +0x30..0x3f
10002af98  ldrb w8, [x8, #0x40]   ; ★ +0x40 是最后 1 字节 ⇒ size = 0x41
```
  与 307 §1.6 记的 TypeLayout 常量 `0x10097aa58 = {size 0x41, stride 0x48, flags 0x02030007, extra 0x7ffffffe}` **逐字吻合**。
- `String`（`label`）的 **0x10**：`0x10002afa8 ldp x10,x23,[x9]` / `0x10002afac stp x10,x23,[x8]` 成对搬 16 字节（= String 两字），并与 TypeLayout `0x10097aa70 = {0x10,0x10,0x00010007,0x7fffffff}` 一致。

**裁定**：`EbookBookmark` 的 FOV `[0x00, 0x10, 0x58, 0x68]` / size=stride=0x70 **仍属推断**（依据：Swift `performBasicLayout` + `UUID` 为 16 字节 `uuid_t` 值类型、`Date` 为单个 `Double`）。其中 **offset 1 = 0x10 与 offset 2 = 0x58 只依赖 `UUID ≥ 9 且 ≤16 字节`**（`align_up(sizeof(UUID),8) = 0x10`）；**offset 3 = 0x68 与总尺寸 0x70 依赖 `Date` = 8 字节**（`align_up(0x58+0x10, 8) = 0x68`）。要闭合需 dyld shared cache 里的 `Foundation.UUID`/`Foundation.Date` metadata（或设备侧读一次 `VWT+0x40/0x48`）。

---

## 2. 更正

1. **更正 307 §1.4(b) 对 `0x10019b728` 覆盖面的描述**（原文：「本轮读到 raw 1..0x12 一带，未逐条解完 0x10e8 字节的全部 case」）。
   实测：该函数的 String→raw 映射共 **35** 个 case（命中出口 `0x10019baf0` … `0x10019c780`，出口地址间隔不等距：raw 1/3 的 zh 分支多一次 `Locale.Language.script` 比对所以间隔更大），已在 §1.2 全部列出；除 307 已记的 1..0x12 外，0x13..0x23 = `nb fi pl ar he cs el hu ro sk hr sl tr ms uk et lv`。
2. **补充/更正 307 对「语言解析只有 `0x10019b728` 一个入口」的隐含假设**：还有第二个解析器 **`0x10019b6bc`**（108 B，`_findStringSwitchCaseWithCache` + `min(index,0x24)`，3 个调用点 `0x10018b078`/`0x10018b890`/`0x10018b99c`），未命中同样返回 `0x24`。307 §1.4(c) 把 `0x10018aafc` 的结果直接送进 `0x10019b6bc` 的那条链（`0x10018b980 bl 0x10018aafc` → `0x10018b99c bl 0x10019b6bc`）正是「代码串 → 索引」的反向解析，属 **307 未记录的第二跳**。
3. **补正 307 §1.4(a)「121 个零槽 = 未使用槽」的表述**：122? 准确数是 **121 零槽 / 135 非零槽**，且 **0x25 以上仍有非零槽**（`0x26=30、0x28=108、0x2e=71、0x30=149…`）。所以不能把「跳表 = 只有 0x00..0x23 有效」当作已证事实；本轮只逐槽核过 `0x00..0x24`（结果见 §1.3 ③），高位槽待解。
4. **本轮自纠（重要，后续轮次复用）**：`csel Rd, Rn, Rm, cond` 是 **`Rd = cond ? Rn : Rm`**（不是「cond ? Rm : Rn」）。我第一遍把 `0x100017f30` 的 `100017f7c csel x11, x11, x14, eq` 读成了「tag==1 ⇒ x14("bookmark")」，据此在草稿里写成「1=bookmarks、2=location」。**正确读法**：tag==1 ⇒ `x11` 保持入口预置的 "location"；tag≠1 才换成 x14/"bookmarks"。经 `0x100025a7c`（`init?(stringValue:)`，命中 0/1/2、未命中 3）独立互证后，**真值 = {0:`printCompatibilityVersion`, 1:`location`, 2:`bookmarks`}**（= 字段声明序）。报告中 §0 ④ 与 §1.4(c) 已按真值改正。

---

## 3. 未证实 / 待验证

1. **`printSources` 的生产者（谁能写出 `length == 0`）**：解码端已证无过滤（§1.1），但本轮未定位到构造 `EPUBPrintSource` 的业务代码（`Array<EPUBPrintSource>` 的慢路径追加 thunk `0x100197ee4` 只有 2 个调用点且都在 `0x1000251e0` 内；内联 fast-path 追加不调它 ⇒ 不能据此断定无人生产）。下一步：按 `0x100025a7c`（引 `printCompatibilityVersion` cstring `0x100025a9c`）与 `readonly-reading-state.json` 的读取方（`JSONDecoder.decode`）回溯 `EbookReadingState.bookmarks/location` 的构造；或直接找 8 字段 stride 0x50 的成员初始化点（`stp/strb` 连写模式）。
2. **把外部整数截成语言枚举字节的写入点**：`0x10018a4b0` 的入参在 17 个站点都来自 `ldrb [xN,#0x10]`（@Observable 对象的语言字段）或 `ldrb [x0]`。该字段的 setter/初始化点本轮未查（若来自 UserDefaults/JSON 的 `Int → UInt8` 截断，理论上可以塞进 0x24；落点 = "zh-Hans"，无崩溃）。
3. **`0x10018a4b0` 跳表 0x25..0xff 的非零槽**：135 个非零槽里只有 36 个能对上 0x00..0x23 的 case；其余（如 `0x26=30`、`0x28=108`、`0x30=149`）指向哪些 case 块、是否对应「枚举里存在但 `0x10019b728` 不产出的 raw 值」（例如未来语言），未解码。
4. **`Foundation.UUID` / `Foundation.Date` 的 Size/Stride**（承 §1.5）：需 dyld shared cache，本环境不可得 ⇒ 只能保留推断。

---

## 4. 脚本与复算（前缀 `r316_`）

### 4.1 本轮落盘（`/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| `r316_relref.py` | ★ 新：**任意字节对齐**的 rel32 引用扫描（Swift RelativeDirectPointer 以自身地址为基，4 字节对齐扫描会漏掉 typeref 里的 `01 <rel32>`）；带段归属打印 |
| `r316_sect.py` | ★ 新：列 Mach-O 段表 + 给定 vaddr 的段归属（本轮用来确认 `0x100979570` 在 `__TEXT,__const`、`0x1009ea5c1` 在 `__swift5_typeref`） |
| `r316_desc.py` | ★ 新：元数据区「word + rel 目标 + 可打印串」逐字转储（描述符/CodingKeys 定位主力） |
| `r316_langtab.py` | ★ 新：从 `r307_19b728.txt` 抽 `String→raw` 全表（§1.2 表） |
| `r316_1af08.txt` | `0x10001af08..0x10001b51c`（388 条）= `EbookPublication.init(from:)` 全量 |
| `r316_24b54.txt` | `0x100024b54..0x100024eb4`（215 条）= `EPUBPrintSource.init(from:)` 全量 |
| `r316_langfam.txt` | `0x10018a4b0..0x10018c300`（839 条）= 语言枚举家族全量（查 `#0x24`/`#0x23` 只有 1 处命中） |
| `r316_xref_pub.txt` | `r306_xref.py full.asm 0x100b1edc8 0x100b1ed60` 的输出（EPUBPrintSource md 的 6 个 adrp+add 站点） |

### 4.2 复算命令

```
cd /tmp/txtr
# ① 类型/CodingKeys 定位（描述符 → 匿名父 → CodingKeys）
python3 r316_relref.py 0x1009d7320            # 5 个 rel32 引用（含 __swift5_types+0x18）
python3 r316_desc.py 0x1009d74c0 0x1009d7560  # EbookPublication.CodingKeys（0x1009d7504）
python3 r316_desc.py 0x1009d7680 0x1009d7728  # EPUBPrintSource.CodingKeys（0x1009d76c4）
python3 r310_fld.py 0x100aa1fbc 0x100aa21a4 0x100aa2268 0x100aa2500 0x100aa25c0 0x100aa2464
python3 r304_ann.py 0x100004908 0x100004ab8   # CodingKeys.stringValue（case11 = printSources）
python3 r304_ann.py 0x100004ab8 0x100004ddc   # EbookPublication.encode(to:)
# ② 两个合成 init(from:)
python3 r304_ann.py 0x10001af08 0x10001b51c > r316_1af08.txt
python3 r304_ann.py 0x100024b54 0x100024eb4 > r316_24b54.txt
rg -n 'bl\s+0x1009' r316_1af08.txt
sed -n '143,215p' r316_24b54.txt              # length 解码 + 无过滤
# ③ 语言表
python3 r316_langtab.py                        # 35 项 raw→码
rg -n 'mov\s+w0, #0x6e69\s*$' r307_19b728.txt  # "in" 别名 @0x10019be28
python3 r304_ann.py 0x10019b6bc 0x10019b728    # ★ 第二个解析器（_findStringSwitchCaseWithCache + min(.,0x24)）
python3 - <<'EOF'
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
t=[B[0x10097fbb0-BASE+i] for i in range(256)]
print('zeros',t.count(0),'nz',256-t.count(0))
print('slot0x24',t[0x24],'slot0x00',t[0],'slot0x01..4',t[1:5])
print('high nz', [(hex(i),t[i]) for i in range(0x25,0x40) if t[i]])
EOF
# ④ 调用面
rg -c 'bl\s+0x10018a4b0\b' full.asm    # 19
rg -c 'bl\s+0x10019b728\b' full.asm    # 1
rg -c 'bl\s+0x10019b6bc\b' full.asm    # 3
rg -n 'bl\s+0x10018aafc\b' full.asm    # 8 处
python3 r304_ann.py 0x10018b8c0 0x10018b9a0  # 0x10018b9a4 cmp w8,#0x24 过滤
python3 r304_ann.py 0x10018acdc 0x10018ae60  # == / hash / hashValue
# ⑤ JSON 快照
python3 r304_ann.py 0x100017b38 0x100017cbc  # 写 readonly-reading-state.json
python3 r304_ann.py 0x100017cbc 0x100017f30  # EbookReadingState.encode(to:)
python3 r304_ann.py 0x100017f30 0x100017f94  # CodingKeys.stringValue（3 case）
python3 r304_ann.py 0x100025a7c 0x100025ba4  # ★ CodingKeys.init?(stringValue:)（0/1/2、未命中 3）
python3 r304_ann.py 0x100017f94 0x100017fb8  # init?(stringValue:) 见证 thunk（bl 0x100025a7c → strb w0,[x19]）
python3 r316_relref.py 0x100017f30           # → __TEXT,__const+0x19f0（CodingKey 见证表 stringValue 槽）
python3 - <<'EOF'
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
def c(a):
    o=a-BASE; e=B.find(b'\0',o,o+60); return B[o:e].decode()
print(repr(c(0x1009aa590)), repr(c(0x1009aa570)), repr(c(0x1009aa530)))
EOF
# ⑥ EbookBookmark 布局
python3 r304_ann.py 0x10002af20 0x10002b010  # initializeWithCopy：EbookLocation 内联 0x41、String 0x10、UUID/Date 走 VWT
python3 - <<'EOF'
import struct
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
u64=lambda v: struct.unpack_from('<Q',B,v-BASE)[0]
print('md-8',hex(u64(0x100b6d8f8-8)))
v=0x100b6d880
for i in range(0,0x40,8): print(hex(i),hex(u64(v+i)))
print('Size/Stride',hex(u64(v+0x40)),hex(u64(v+0x48)),'flags',hex(u64(v+0x50)))
EOF
```

### 4.3 坑位提醒（本轮新增）

- ⚠ **Swift 相对指针的 rel32 可能落在任意字节偏移**：`__swift5_proto` 的 typeref 是 `01 <rel32>` 形态，`rel32` 位于 +1 字节处 ⇒ 只扫 4 字节对齐位置会漏。`r316_relref.py` 已改成 4 种对齐全扫（本轮靠它才找到 `0x1009ea5c1`）。
- ⚠ **`full.asm` 里查地址必须区分「adrp+add 折叠」**：像 `0x100b1f128`、`0x1009aa570` 这类地址在 `full.asm` 里从来不以完整地址出现，`rg '100b1f128' full.asm` 会**零命中**（本轮先踩了这个坑），要么用 `r306_xref.py`，要么 `rg 'add\s+x\d+, x\d+, #0x128'` 再人工核对前一条 `adrp` 的页。
- ⚠ **enum 描述符的 +0x14 / +0x18 与 struct 不同**：struct 是 `NumFields / FOVOffset`，enum 是 `NumPayloadCases（有载荷 case 数）/ NumEmptyCases（空 case 数）`。EbookPublication.CodingKeys 的 `+0x14=0、+0x18=0xc` 不是「0 字段」，12 个 case 在 `+0x18`。
- ⚠ **嵌套类型的父描述符是 Anonymous(0x42) 一跳**：`CodingKeys` 的 parent 指向一个 8 字节匿名描述符（`0x42` + parent→外层类型），不是直接指向外层类型；只按「parent 必须等于外层描述符」会判成「找不到宿主」。
- ⚠ **全盘 `find /` 会超时**（本轮 900 s 全用在找 dyld cache）：只在 `/System/Library/dyld`、`/private/var/db/dyld`、`/var/minis/mounts/*` 三个已知位置用 `ls` 探查即可。
- ⚠ **`csel Rd, Rn, Rm, cond` 的操作数序 = `Rd = cond ? Rn : Rm`**（本轮 §2-4 自纠）：读 Swift 的 branchless `stringValue`/`rawValue` 取字串链时全靠 `csel`，搞反会得到「键序错乱」的假结论。**校验法**：同一枚举必有一份 `init?(stringValue:)`（`bl` 到一个 `cmp` 串再 `mov w0,#k` 的函数）可做独立互证（本轮 0x100025a7c 就是这样抓出错误）。
- ⚠ **enum 的 `init?(stringValue:)` 未命中哨兵不是 0xFF 而是「case 数」**：本轮 `0x100025b94 tst w20,#1 / mov w8,#0x2 / cinc w0, w8, eq` ⇒ 3 个 case 时未命中 = **3**。同理 `0x100004e08 mov w9,#0xc / strb w9,[x8]`（**推断**，依据：该 thunk 紧跟 `0x100004de4`（init?(stringValue:)）之后、且常量 0xc = EbookPublication.CodingKeys 的 case 数）= 「12 个 case 的 CodingKeys 的 `init?(intValue:)` 恒 nil」。

---

## 5. 收尾

- 本轮**闭合 4**（307 §3-②③④ + 289 §4.4）、**半闭合 1**（307 §3-①，只剩生产者）、**负结果 1**（307 §3-⑤）、**更正 3**（§2）、**未证实 4**（§3）。
- 307 的「未证实」4 条全部有结论：②③④ 闭合，① 解码侧闭合（生产侧待查），⑤ 明确判为不可静态证（环境限制，非分析能力问题）。
- 下一轮建议（按性价比）：
  1. **`0x100025a7c`**（引 `printCompatibilityVersion` cstring `0x100025a9c`）：很可能是 `printSources` 的**生产者/校验者**，从这里能直接闭合 §3-1（length=0 到底会不会被写出来）。
  2. **`0x10018a4b0` 跳表高位槽解码**（`0x25..0xff`，135 个非零槽）与 `@Observable` 语言字段的写入点（§3-2/§3-3）。
  3. **dyld shared cache**（若能拿到 `Foundation.UUID`/`Foundation.Date` 的 VWT）⇒ 一次钉死 `EbookBookmark` size/align（§3-4）。
  4. 28 §3 其余遗留：`0x1001a50d0` / `0x100038be0`、26 §3.5。

（全文完。所有结论可由 §4.2 的命令在 `/tmp/txtr` 复算。）
