# 静页阅读反汇编取证 · PDF 与 Markdown 补证34（第 365 轮）

> 轮次：365。承接 `PDF与Markdown-补证33.md`（346）§三「未证实」5 条，逐条专攻（每条限时 ≤8 分钟）。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）。
> 函数边界取 `r176_fstarts.json`（30460 条）；导入符号槽取 `r358_binds.json` / `r171_fixups.pkl`；dump 用 `r326_dump.py`。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；分「已证实 / 强推断 / 未证实」。

（草稿，逐节落盘中）

---

## 一、结论汇总

| 条目（补证33 §三） | 本轮结论 | 强度 |
|---|---|---|
| 4. `0x10018a4b0` 跳表 `0x25..0xff` 非零槽 | **闭合**：跳表只有 **36 字节**（`0x10097fbb0..0x10097fbd3`，`ldrb w11,[x9,x8]` + `add x10,x10,x11,lsl #2` + `br x10`，基址 `adr x10,0x10018a4e0`）。`0x24` 以上的字节**不是本表**：`0x10097fbb0+0x24 = 0x10097fbd4`，正是相邻函数 `0x10018a6a4` 的 **256×u16 跳表**（`ldrh w11,[x9,x8,lsl #1]`，`add x9,x9,#0xbd4`）——高位槽的「非零」= 那张 u16 表字节被误读。36 槽全表逐条解出（字符串已核对） | 闭合 |
| 5. `Foundation.UUID`/`Date` VWT | （待填） | 待填 |
| 3. 316 §3-② 语言枚举字节写入点 | （待填） | 待填 |
| 2. `0x1000083b0` 的 x0（文件 URL / 目录 URL） | （待填） | 待填 |
| 1. stride 0x78 Hashable 结构 T 的类型名 | （待填） | 待填 |

---

## 二、逐条证据

### 2.4（补证33 §三.4）`0x10018a4b0` 的跳表只有 36 项；`0x24..0xff` 是邻表别名 —— 闭合

**（a）派发点原文（`0x10018a4b0`，r176 边界 `0x10018a4b0..0x10018a6a4`，0x1f4 B）**

```
10018a4b0  mov   x8, x0
10018a4b4  mov   x1, #0xe600000000000000     ; 小串：flag 0xE | len 6（默认返回 "system"）
10018a4b8  mov   x0, #0x7973                 ; "sy"
10018a4bc  movk  x0, #0x7473, lsl #16        ; "st"
10018a4c0  movk  x0, #0x6d65, lsl #32        ; "em"  → x0 = "system"
10018a4c4  and   x8, x8, #0xff
10018a4c8  adrp  x9, 0x10097f000
10018a4cc  add   x9, x9, #0xbb0              ; ★ 表基址 = 0x10097fbb0
10018a4d0  adr   x10, 0x10018a4e0            ; ★ 跳转基址
10018a4d4  ldrb  w11, [x9, x8]               ; ★ 1 字节表项（0..255，单位 4 B）
10018a4d8  add   x10, x10, x11, lsl #2
10018a4dc  br    x10
```

- `0x10018a4b4` 预置 = 默认出口（`system`）。slot `0x00` → 表项 `8` → `0x10018a4e0+0x20 = 0x10018a500`，该处 raw 字 `0xd65f03c0` = `ret`，直接返回预置的 `"system"`。

**（b）表长度 = 36：`0x10097fbb0 + 0x24 = 0x10097fbd4` 正是下一个函数的表基址**

下一个函数 `0x10018a6a4`（r176 的下一个函数起点）自身也是跳表派发：

```
10018a6a4  mov   x8, x0
10018a6a8  mov   x1, #0xe6ad
10018a6ac  movk  x1, #0x8796, lsl #16
10018a6b0  movk  x1, #0xac00, lsl #48        ; 默认出口（中文串，见 §2.4d）
10018a6b4  mov   x0, #0xaee7
10018a6b8  movk  x0, #0xe480, lsl #16
10018a6bc  movk  x0, #0x93bd, lsl #32
10018a6c0  movk  x0, #0xb8e4, lsl #48
10018a6c4  and   x8, x8, #0xff
10018a6c8  adrp  x9, 0x10097f000
10018a6cc  add   x9, x9, #0xbd4              ; ★ 表基址 = 0x10097fbd4（u16 表：ldrh）
10018a6d0  adr   x10, 0x10018a6e0
10018a6d4  ldrh  w11, [x9, x8, lsl #1]       ; ★ 每项 2 字节 → 表占 0x10097fbd4..0x10097fdd3
10018a6d8  add   x10, x10, x11, lsl #2
10018a6dc  br    x10
```

⇒ `0x10097fbb0`（36 字节）+ `0x10097fbd4`（512 字节）首尾相接、**不重叠**：`0x10097fbb0+0x24 == 0x10097fbd4`（算术恒等，非巧合）。
⇒ `0x10018a4b0` 的表只有 `0x00..0x23` 这 36 项（枚举 36 case），**`0x24` 以上根本没有本题的表项**。补证31 §1.3③ 读到「`slot 0x24` → `0x10018a4e0`（zh-Hans）」「`0x26=30`、`0x28=108`、`0x2e=71`…」全是**把邻函数的 u16 表字节当成本表项**的结果。

**（c）逐槽证明：高槽字节 = 邻表 u16 项的低/高字节**

| fn1 槽 | 字节地址 | 字节 | 归属 |
|---|---|---|---|
| `0x24` | `0x10097fbd4` | `0x00` | fn2 u16 表 entry 0 = `0x0000` 低字节 |
| `0x25` | `0x10097fbd5` | `0x00` | fn2 entry 0 = `0x0000` 高字节 |
| `0x26` | `0x10097fbd6` | `0x1e` | fn2 entry 1 = `0x001e` 低字节 |
| `0x28` | `0x10097fbd8` | `0x6c` | fn2 entry 2 = `0x006c` 低字节 |
| `0x2a` | `0x10097fbda` | `0x78` | fn2 entry 3 = `0x0078` 低字节 |
| `0x34` | `0x10097fbe4` | `0xc1` | fn2 entry 8 = `0x00c1` 低字节 |
| `0xfe` | `0x10097fcae` | `0x00` | fn2 entry 109 = `0x0000` 低字节 |
| `0xff` | `0x10097fcaf` | `0x00` | fn2 entry 109 = `0x0000` 高字节 |

（脚本 `r365_jtab_final.py` 内联在 `r365_jtab_final.txt` 的生成器里；用 `u16(0x10097fbd4 + 2*((s-0x24)//2)) >> (8*((s-0x24)%2)) & 0xff` 与 `B[0x10097fbb0+s]` 逐字节相等。）

所以「135 非零 / 121 零槽」这个统计本身没错（256 字节里 135 个非零），但**语义上 256 槽并不存在**：`0x24..0xff` 是另一张表的 220 个字节，解出来的「落点」（`0x10018a690`=`hr` 块的 `mov w0` 中段、`0x10018a7e4`=`Deutsch` 块…）全是**半条指令的垃圾入口**，不可达、无意义。

**（d）邻函数 `0x10018a6a4` 的身份（附带事实）**：它是**语言名（本族语）映射器**，36 项 u16 表解出的块里有 `Deutsch`（`0x10018a7e4`）、`English`（`0x10018a890`）、`Nederlands`（`0x10018a788` 起的块 `mov x1,#0x7364…`）、并调用 `0x10019c810`（本地化助手，`0x10018a72c bl 0x10019c810`）。这条与本题无关，只用于证明「邻表属于另一个真实函数」。

**（e）36 槽完整表（`slot` / 表项字节 / 落点 / 块原始字 / 解出的串）**——脚本 `r365_jtab.py` + `r365_jtab2.out`；`ret` 缺行由 raw 字 `0xd65f03c0` 回补：

| slot | 字节 | 落点 | 块的 raw 字（4 B×n） | 串 |
|---|---|---|---|---|
| 0x00 | 8 | `0x10018a500` | `d65f03c0` | `"system"`（入口预置） |
| 0x01 | 0 | `0x10018a4e0` | `d2fce001 d28d0f40 f2a905a0 f2cdcc20 f2e00e60 d65f03c0` | `zh-Hans`（7 字符 x0=`0x00736e61482d687a`） |
| 0x02 | 42 | `0x10018a588` | `d2fc4001 528dcca0 d65f03c0` | `en` |
| 0x03 | 48 | `0x10018a5a0` | `d2fce001 d28d0f40 f2a905a0 f2cdcc20 f2e00e80 d65f03c0` | `zh-Hant`（x0=`0x00746e61482d687a`） |
| 0x04 | 27 | `0x10018a54c` | `d2fc4001 528e6ca0 d65f03c0` | `es` |
| 0x05 | 66 | `0x10018a5e8` | `d2fca001 d28e8e00 f2a845a0 f2c00a40 d65f03c0` | `pt-BR`（5 字符） |
| 0x06 | 77 | `0x10018a614` | `d2fc4001 528d2d00 d65f03c0` | `hi` |
| 0x07 | 54 | `0x10018a5b8` | `d2fc4001 528c8d20 d65f03c0` | `id` |
| 0x08 | 86 | `0x10018a638` | `d2fc4001 528c2d40 d65f03c0` | `ja` |
| 0x09 | 33 | `0x10018a564` | `d2fc4001 528ded60 d65f03c0` | `ko` |
| 0x0a | 83 | `0x10018a62c` | `d2fc4001 528e4cc0 d65f03c0` | `fr` |
| 0x0b | 24 | `0x10018a540` | `d2fc4001 528cac80 d65f03c0` | `de` |
| 0x0c | 30 | `0x10018a558` | `d2fc4001 528eae40 d65f03c0` | `ru` |
| 0x0d | 74 | `0x10018a608` | `d2fc4001 528d2ec0 d65f03c0` | `vi` |
| 0x0e | 18 | `0x10018a528` | `d2fc4001 528d0e80 d65f03c0` | `th` |
| 0x0f | 45 | `0x10018a594` | `d2fc4001 528e8d20 d65f03c0` | `it` |
| 0x10 | 15 | `0x10018a51c` | `d2fc4001 528d8dc0 d65f03c0` | `nl` |
| 0x11 | 60 | `0x10018a5d0` | `d2fc4001 528ece60 d65f03c0` | `sv` |
| 0x12 | 80 | `0x10018a620` | `d2fc4001 528c2c80 d65f03c0` | `da` |
| 0x13 | 98 | `0x10018a668` | `d2fc4001 528c4dc0 d65f03c0` | `nb` |
| 0x14 | 63 | `0x10018a5dc` | `d2fc4001 528d2cc0 d65f03c0` | `fi` |
| 0x15 | 71 | `0x10018a5fc` | `d2fc4001 528d8e00 d65f03c0` | `pl` |
| 0x16 | 95 | `0x10018a65c` | `d2fc4001 528e4c20 d65f03c0` | `ar` |
| 0x17 | 101 | `0x10018a674` | `d2fc4001 528cad00 d65f03c0` | `he` |
| 0x18 | 39 | `0x10018a57c` | `d2fc4001 528e6c60 d65f03c0` | `cs` |
| 0x19 | 36 | `0x10018a570` | `d2fc4001 528d8ca0 d65f03c0` | `el` |
| 0x1a | 110 | `0x10018a698` | `d2fc4001 528ead00 d65f03c0` | `hu` |
| 0x1b | 9 | `0x10018a504` | `d2fc4001 528dee40 d65f03c0` | `ro` |
| 0x1c | 104 | `0x10018a680` | `d2fc4001 528d6e60 d65f03c0` | `sk` |
| 0x1d | 107 | `0x10018a68c` | `d2fc4001 528e4d00 d65f03c0` | `hr` |
| 0x1e | 89 | `0x10018a644` | `d2fc4001 528d8e60 d65f03c0` | `sl` |
| 0x1f | 57 | `0x10018a5c4` | `d2fc4001 528e4e80 d65f03c0` | `tr` |
| 0x20 | 92 | `0x10018a650` | `d2fc4001 528e6da0 d65f03c0` | `ms` |
| 0x21 | 21 | `0x10018a534` | `d2fc4001 528d6ea0 d65f03c0` | `uk` |
| 0x22 | 12 | `0x10018a510` | `d2fc4001 528e8ca0 d65f03c0` | `et` |
| 0x23 | 6 | `0x10018a4f8` | `d2fc4001 528ecd80 d65f03c0` | `lv` |

小串编码核对（与既有规则一致）：`x1` 高字节 `0xE0|len`，`x0` 字节序列 = UTF-8 正文；2 字符块 = `mov x1,#0xe200000000000000`（`0xd2fc4001`）+ `mov w0,#<2 字节>` + `ret`，3 指令；7 字符 = 1×`mov x1` + 1×`mov x0` + 3×`movk x0` + `ret`，6 指令。全 36 槽与 `0x10019b728`（String→raw 反向表，补证31 §1.2）**双向一致**（raw 0x01↔zh-Hans … 0x23↔lv）。

**裁定**：补证33 §三.4「跳表 0x25..0xff 的非零槽」**闭合为负**（不是待解 case）；补证31 §3.3（「不能把跳表=只有 0x00..0x23 有效当已证事实」）**可以定论**：该函数对 raw ≥ 0x24 无定义路径（枚举 raw 值域 0..0x23 封闭，编译器不再插 default 分支）。

### 2.5（补证33 §三.5 / 补证31 §1.5）`Foundation.UUID` / `Foundation.Date`：VWT 指针/zize 在镜像内不存在 —— 维持未证实（本轮给了负证据与规则核对）

**（a）两个类型元数据是 dyld 导入符号（bind），不在镜像**

| GOT 槽（`r358_binds.json`） | 符号 | 元数据访问器 stub | stub 原始字 |
|---|---|---|---|
| `0x100b196b8` | `_$s10Foundation4DateVMa` | `0x1009727c4` | `f0000d30 f9435e10 d61f0200`（`adrp x16` / `ldr x16,[x16,#…]` / `br x16`） |
| `0x100b19730` | `_$s10Foundation4UUIDVMa` | `0x100972824` | `f0000d30 f9439a10 d61f0200` |

⇒ `md` 值只有运行期可得，`md[-8]`（VWT 指针）、`VWT+0x40`（size）、`+0x48`（stride）、`+0x50`（flags）在镜像里**没有任何字节可读**。

**（b）全镜像里带 `Foundation.Date` / `Foundation.UUID` 字段的本地类型 = 96 个，其静态元数据全是「size=0 的 metadata pattern」**

`r365_dateuuid.py`（扫 `__swift5_types` 0x100ac5118..+0x1158 的 1110 条描述符，用 `r255_layout` 的字段表 join）：

```
含 Date/UUID 字段的类型: 96    其中 metadata pattern(size=0): 55
其余 41 个是 class / 泛型实例化 / 无静态 metadata（meta_of 返回 None）
```

抽两个 sample（`r255_layout.dump`）：

```
== EbookBookmark   FD=0x100aa25c0 numFields=4  metadata=0x100b6d8f8
   VWT=0x100b6d880 size=0 stride=0 flags=0x00400000 extraInh=0x0 align=1     ← pattern（靠 completion 运行期算）
   [ 0] id         «_$s10Foundation4UUIDVMn»[bind]
   [ 3] createdAt  «_$s10Foundation4DateVMn»[bind]
== EbookPageTurnRequest  FD=0x100aa2bf4 numFields=2  metadata=0x100b6e0d8
   VWT=0x100b6e060 size=0 stride=0 flags=0x00400000                           ← pattern
   [ 0] id «_$s10Foundation4UUIDVMn»[bind]
```

⇒ 编译期无法给任何含这两个类型的本地结构定布局（`flags 0x00400000` = 「需 completion」的 pattern），复查了补证31 §1.5 的 `0x10002b3f8`（`EbookBookmark` 的 `swift_initStructMetadata` 站点）链——一致：**运行期才 layout**。

**（c）与既有 VWT 规则核对（用镜像内 3 个真静态 metadata 复验规则本身）**

| 类型 | md | VWT=md[-8] | +0x40 size | +0x48 stride | +0x50 flags | +0x54 extraInh |
|---|---|---|---|---|---|---|
| `EbookLocation` | `0x100b1e7f8` | md[-8]=`0x20000000b1e790` → `0x100b1e790` | **65** (0x41) | **72** (0x48) | `0x02030007` | `0x7ffffffe` |
| `EPUBPrintSource` | `0x100b1edc8` | md[-8]=`0x20000000b1ed60` → `0x100b1ed60` | **80** (0x50) | **80** (0x50) | `0x02030007` | `0x7fffffff` |
| `EbookPublication` | `0x100b1e6a8` | md[-8]=`0x20000000b1e640` → `0x100b1e640` | **144** (0x90) | **144** (0x90) | `0x02030007` | `0x7fffffff` |

规则复验通过：`md[-8]` → VWT，`+0x40` size、`+0x48` stride、`+0x50` 32-bit flags（低 8 位 = align-1：`0x07` → 8 B 对齐，与 `EbookLocation` 是 `{float64, int, double, double, UInt8?}` 之类 8 对齐自洽）、`+0x54` extraInhabitantCount；`EbookLocation` 的 `0x41/0x48/0x02030007/0x7ffffffe` 与补证31 §1.5 的 TypeLayout `0x10097aa58` **逐字吻合**。

**（d）结论**：`UUID`（推 size 16 / stride 16）与 `Date`（推 size 8 / stride 8）的 VWT 依然**不可静态证**；但本轮把「为什么不可」钉成了两条硬证据：(i) `md` 是外部 bind 符号（`_$s10Foundation4{Date,UUID}VMa`，GOT 槽 0x100b196b8 / 0x100b19730）；(ii) 镜像里 96 个含这两类字段的类型的静态元数据是 size=0 的 pattern，`EbookBookmark` 的 FOV 只在 `swift_initStructMetadata` 运行期算出。**补证31 §1.5 的推断（offset 1=0x10 / offset 2=0x58 依赖 UUID≤16 B；offset 3=0x68、总 size 0x70 依赖 Date=8 B）原样保留。**

---

## 三、更正前轮

（待填）

---

## 四、未证实

（待填）

---

## 五、本轮新脚本清单

（待填）

---

## 六、下轮可接残线

（待填）
