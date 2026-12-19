# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证15

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（覆盖上界 `0x100977344`，**漏所有 `ret` 行**，需回补 `0xd65f03c0`）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`（30460 条）。
承接：`TXT-阅读宿主结构-补证14.md` §四「未证实」1/2/3/4/5 + §六「下轮可接残线」1/2/3/4。本轮脚本前缀 `r379b_`，全部放 `/tmp/txtr/`。

> 状态：**第 379 轮 B 支 · 草稿（进行中）**
> 范围：4 条点名条目（1 `AttributedSignature` 构造点；2 `BlockType` String rawValue 面；3 `0x100223398` 本地化键名 + `0x10021b5dc` 缓存键段序；4 vtable 越界槽统计校准）

## 一、结论汇总

（进行中，见文末追加）

## 二、逐条证据

### 2.1 条目 1：`AttributedSignature` 的构造点（**已证 / 闭合**）

结论先行：**构造点不在 `0x10039fc98` 的 `[x29-0xf8]` 那份上，而在同一函数内 `sp+0x2b8` 这份**。`0x10039fc98` 里存在**两份** `AttributedSignature`：
- **`sp+0x2b8`（构造点 A）**：`0x1003a0064..0x1003a00b4` 共 21 条指令**逐字段**写满 0x78 B；
- **`[x29-0xf8]`（构造点 B）**：`0x1003a0228..0x1003a0254` 从 `sp+0x330` 整块拷入（0x78 B 三段搬运），随后 `0x1003a0294..0x1003a029c` 作为 `==` 的左值。`sp+0x330` 又由 `bl 0x100029c5c`（泛型 assign 包装，见下）在 `0x1003a0158`、`0x1003a0284` 两处写入。

**A. 逐字段写入点（`r379b_d39fc98.asm`，fn `0x10039fc98` size 0xa40，655 行；`x27 = x20 = swiftself = TextReaderPageView` 结构体，`x23 = uiView`，`x25 = context`）**

调用约定定位：`0x10039fcc0 mov x27, x20` / `0x10039fcc4 mov x25, x1` / `0x10039fcc8 mov x23, x0`；随后 `0x10039fcdc bl 0x100976964(_objc_msgSend)` 以 `x0 = x23`、`x2 = x19 = [x20,#0x110]`（= `backgroundColor`）发消息 ⇒ `x20/x27` 是 UI 侧 `self`（`TextReaderPageView`，desc `0x1009db754`），`x0` 是 `uiView`，`x1` 是 `context`。

| 字段（`AttributedSignature`） | 偏移 | **写入指令（地址 + 原文）** | 数据来源（地址 + 原文） |
|---|---|---|---|
| `text: String` | `+0x00/+0x08` | `0x1003a0064 ldr x8,[sp,#0x40]` → **`0x1003a0068 str x8,[sp,#0x2b8]`**；`0x1003a006c ldp x9,x28,[sp,#0x8]` → **`0x1003a0070 str x28,[sp,#0x2c0]`** | `0x10039fd5c ldp x21,x26,[x27]`（`TextReaderPageView.text`，FOV[0]=0x00）→ `0x10039fd74 str x21,[sp,#0x40]`；x26 经 `0x10039fedc stp x8,x26,[sp,#0x8]` 落 `[sp+0x10]` |
| `title: String` | `+0x10/+0x18` | `0x1003a007c str x10,[sp,#0x2c8]`；`0x1003a0080 str x8,[sp,#0x2d0]` | `0x10039fe34 ldp x8,x28,[x27,#0xd8]`（`TextReaderPageView.title`，FOV[3]=0xd8）→ `0x10039fe38 str x8,[sp,#0x20]`、`0x10039fee0 str x28,[sp,#0x28]` |
| `fontSize: CGFloat` | `+0x20` | **`0x1003a0084 str d10,[sp,#0x2d8]`** | `0x10039fe3c ldr d10,[x27,#0x10]` = `settings`（view+0x10）+0x00 = `ReaderSettings.fontSize`（FOV[0]=0） |
| `fontFamily: String` | `+0x28/+0x30` | **`0x1003a008c str x9,[sp,#0x2e0]`**；**`0x1003a0090 str x8,[sp,#0x2e8]`**（`0x1003a0088 mov x8,#-0x5a00000000000000` = `0xA600000000000000`） | `[sp+0x8]`（`0x10039fedc stp x8,x26,[sp,#0x8]`）的 x8 = 三选一的小字符串常量，见 §2.1 B |
| `lineSpacing: CGFloat` | `+0x38` | `0x1003a0094 str d11,[sp,#0x2f0]` | `0x10039fe44 ldr d11,[x27,#0x28]` = settings+0x18 = `ReaderSettings.lineSpacing`（FOV[2]=24） |
| `characterSpacing: CGFloat` | `+0x40` | `0x1003a0098 str d9,[sp,#0x2f8]` | `0x10039fe4c ldr d9,[x27,#0x40]` = settings+0x30 = `ReaderSettings.characterSpacing`（FOV[5]=48） |
| `blockType: BlockType` | `+0x48` | **`0x1003a009c strb w22,[sp,#0x300]`**（1 字节） | `0x10039fff8 ldrb w22,[x27,#0xd2]` = `TextReaderPageView.blockType`（FOV[2]=0xd2，紧接 `settings` 0xc2 B 之后）；**注意** `0x10039fe48 ldrb w22,[x27,#0x38]` 那份是 `settings.usesTXTSpacing`（view+0x10+0x28=0x38），只用于行距分支 `0x10039fee4 tbz w22,#0x0`，后被覆写 |
| `visibleRangeLocation: Int` | `+0x50` | `0x1003a00a0 str x24,[sp,#0x308]` | `0x10039fd4c mov x24,#0x0`（快路：整段）或 `0x10039fd70 csel x24,x0,x20,lt` = `min(text.utf16.count, max(view.pageTextRange.location, 0))`（`0x10039fd58 bic x20,x8,x8,asr#63` 取绝对值下限 0；x0 来自 `0x10039fd68 bl 0x100974d44` = `_$sSS9UTF16ViewV5countSivg`） |
| `visibleRangeLength: Int` | `+0x58` | `0x1003a00a8 str x9,[sp,#0x310]` | `[sp+0x50]`：快路 `0x10039fd48 str x0,[sp,#0x50]`（全长）；夹紧路 `0x10039fd9c str x8,[sp,#0x50]` = `min(textCount − loc, max(view.pageTextRange.length, 0))` |
| `layoutWidth: Int` | `+0x60` | `0x1003a00ac str x8,[sp,#0x318]` | `[sp+0x48]` ← `0x10039fe2c fcvtzs x8,d9` + `0x10039fe30 str x8,[sp,#0x48]`，其中 `0x10039fda0 frinta d9,d8`、`0x10039fd24 ldr d0,[x20,#0xe8]`（= `TextReaderPageView.layoutWidth`，FOV[4]=0xe8）+ `0x10039fd2c fcsel d8,d9,d0,ls` ⇒ **`Int(max(view.layoutWidth, 1.0).rounded())`** |
| `annotationSignature: String` | `+0x68/+0x70` | `0x1003a00b0 str x19,[sp,#0x320]`；`0x1003a00b4 str x20,[sp,#0x328]` | `0x1003a0050 bl 0x100974894` = `_$sSKsSS7ElementRtzrlE6joined9separatorSSS2S_tF`（`Sequence<String>.joined(separator:)`），分隔符 = `0x1003a0044 mov w0,#0x2c`（`,`）+ `0x1003a0048 mov x1,#-0x1f00000000000000`（= `0xE100000000000000`，小字符串 count=1）；被拼数组由循环 `0x10039ff8c..0x10039ffc4` 产出（`0x10039ff94 bl 0x1003a06d8` + `0x10039ffb8 stp x24,x25,[x8,#0x20]`，源 = `0x10039ff30 ldr x23,[x27,#0x118]` = `annotations`） |

**合计**：11 个字段、`0x00/0x10/0x20/0x28/0x38/0x40/0x48/0x50/0x58/0x60/0x68` 十一个偏移，末字段 +0x68 的 16 B 正好收在 `0x2b8+0x78 = 0x330`（与紧随其后的 `sp+0x330` 临时区**无缝相接**，这也解释了为何 `sp+0x330` 能直接承接另一份 0x78 B）。

**B. `fontFamily` 的三选一常量（小字符串直译）**

`0x10039fe40 ldp x19,x20,[x27,#0x18]`（= `settings.fontFamily`，settings+0x08）→ `0x10039fe98 bl 0x100975c20` = `_$ss21_findStringSwitchCase5cases6stringSiSays06StaticB0VG_SStF`（`_findStringSwitchCase(cases:string:)`，String switch）→ 返回序号在 x19：

| `x19` | 指令（地址 + 原文） | 立即数拼出的 6 字节（小端） | 译文 |
|---|---|---|---|
| 默认 | `0x10039feac mov x8,#0xb3e7`；`0x10039feb0 movk x8,#0xe7bb,lsl #16`；`0x10039feb4 movk x8,#0x9fbb,lsl #32` | `e7 b3 bb e7 bb 9f` | **系统** |
| `1` | `0x10039feb8 mov x9,#0xaee5`；`0x10039febc movk x9,#0xe48b,lsl #16`；`0x10039fec0 movk x9,#0x93bd,lsl #32`；`0x10039fec4 csel x8,x9,x8,eq` | `e5 ae 8b e4 bd 93` | **宋体** |
| `2` | `0x10039fecc mov x9,#0xa5e6`；`0x10039fed0 movk x9,#0xe4b7,lsl #16`；`0x10039fed4 movk x9,#0x93bd,lsl #32`；`0x10039fed8 csel x8,x9,x8,eq` | `e6 a5 b7 e4 bd 93` | **楷体** |

写回结构体时第二字是立即数 `0xA600000000000000`（`0x1003a0088`），高字节 `0xA6 = 0xA0|6` ⇒ 6 字节小字符串判别位，与三个常量都是「2 个汉字 = 6 UTF-8 字节」完全一致（与 377 轮「上下滚动 = `0xac...`」同规则）。⇒ **`AttributedSignature.fontFamily` 存的不是 `ReaderSettings.fontFamily` 原文，而是归一化后的展示名「系统/宋体/楷体」**。

**C. 类型校验：写进去的确实是 `AttributedSignature`（三方独立证据）**

1. `0x1003d6e64`（size 0x34）= 按值 assign 包装：`0x1003d6e78 adrp x2,0x100b2d000` + `0x1003d6e7c add x2,x2,#0xd50` 传 `x2 = 0x100b2dd50`，`0x1003d6e84 bl 0x1003b331c`。`0x1003d6e98`（size 0x2c）= destroy 包装，`0x1003d6eb0 bl 0x1003b32e4`。`0x1003a0258/0x1003a0260` 与 `0x1003a02a4/0x1003a02a8` 分别以 `x0 = sp+0x2b8` 调它们。
2. `0x1003b32e4`（内联 destroy）只释放 4 个 String 的 `_object` 字：`0x1003b32f4 ldr x0,[x0,#0x8]`、`0x1003b32fc ldr x0,[x19,#0x18]`、`0x1003b3304 ldr x0,[x19,#0x30]`、`0x1003b330c ldr x0,[x19,#0x70]` → 恰好是 `text`(+0x08)、`title`(+0x18)、`fontFamily`(+0x30)、`annotationSignature`(+0x70) 四个 String 的尾字；`0x1003b331c` 的拷贝序列 `[x1]`、`[x1,#0x10]`、`[x1,#0x20](q)`、`[x1,#0x30]`、`[x1,#0x38](q)`、`[x1,#0x48](byte)` 与字段偏移一一对齐（`+0x48` 按 **1 字节** 搬 = `blockType`）。
3. **字段偏移向量（FOV）直读**，位于同一元数据记录 `0x100b2dd50` 区：`0x100b2dd28`/`0x100b2dd30` 都是 `0x00000078`（= size 0x78）；`0x100b2dd58` 是 chain-fixup 槽，rebase 后 = **`0x1009db730`**（`AttributedSignature` 描述符）；`0x100b2dd60..0x100b2dd88` 的 11 个 u32 = **`[0x00,0x10,0x20,0x28,0x38,0x40,0x48,0x50,0x58,0x60,0x68]`**，与 §2.1 A 表逐条吻合（`r371_who.py 0x1009db730` 全镜像只有 `0x100b2dd58` 这一个数据引用槽）。

**D. 附带收获（同一函数里 `TextReaderPageView` 的 FOV）**：`0x100b2de00` 是 fixup → `0x1009db754`，`0x100b2ddd0`/`0x100b2ddd8` = **`0x128`**（size），`0x100b2de08..0x100b2de2c` 的 10 个 u32 = **`[0x00,0x10,0xd2,0xd8,0xe8,0xf0,0x108,0x110,0x118,0x120]`** = `text / settings / blockType / title / layoutWidth / pageTextRange / textColor / backgroundColor / annotations / absoluteStartOffset` 的**精确偏移**（补证14 §2.4 C 的 `+0x108…+0x120` 由此得到硬证据；`0xd2` 与 `ldrb w22,[x27,#0xd2]` 吻合）。
`0x10039fd30 ldrb w8,[x20,#0x100]` + `0x10039fd34 tbz w8,#0x0` 读的字节落在 `pageTextRange`（`0xf0`）与 `textColor`（`0x108`）之间：`r376_scanfmd.py dump 0x1009db754` 给的字段类型是 `<DESC@1009d72e0:_NSRange>Sg`（`Sg` = `Swift.Optional`）⇒ **`pageTextRange: NSRange?`，占用 0xf0..0x107（16 B 载荷 + `0x100` 处的 1 字节 tag，stride 24）**（推断，判据：偏移差 0x108−0xf0=0x18=24）。分支方向（tag=0 走夹紧路）与「`.none` 用整段」相反，记为待验证（§四-1）。

### 2.2 条目 2：`BlockType`（desc `0x1009d90fc`）的 String rawValue 面（**部分闭合**）

**A. `0x1009d90fc` 的全部引用（三条通道交叉统计）**

| 通道 | 工具/命令 | 命中 | 结论 |
|---|---|---|---|
| 代码 `adrp+add`/`adrp+ldr` | `r370_adrpx.json` 全键扫 `==0x1009d90fc`；`rg '1009d90fc' full.asm` | **0 / 0** | **没有任何指令直接取 BlockType 描述符地址**（无 `swift_getTypeByMangledNameInContext` 以外的手工取址） |
| 数据 rebase 槽 | `r371_who.py 0x1009d90fc` | 1 条：`0x100b26d80` | 该槽在 `__DATA_CONST.__const`，是静态元数据记录的「描述符」字段；`0x100b26d78`（8 B 前）被 **7 处代码**加载：`0x1001aea6c`、`0x1001aeecc`、`0x1001d2ea4`、`0x1001d2ee4`、`0x1001d32fc`、`0x1001d33c0`、`0x1001d6d68`（`r370_adrpx.json` 折叠站点） |
| 4B rel32 相对引用 | 自写全镜像扫描（base = rel32 字段自身地址） | 6 条：`0x100ac53b4`、`0x10098181c`、`0x100981854`、`0x100981894`、`0x10098211c`、`0x100982144` | `0x100ac53b4` 在 `__TEXT.__swift5_types`（`0x100ac5118..0x100ac6270`）= BlockType 的类型表入口；另 5 条在 `__TEXT.__const`，形态 `{name/type rel32 …, rel32→BlockType, 0, 0x00030000, n}`，是**相对方法/见证记录区**（见 §2.2 C） |

（节区表本轮实测落盘：`r379b_sections.txt`，由 Mach-O `LC_SEGMENT_64` 直读；`__TEXT.__const 0x100979200..0x1009a8703`、`__cstring 0x1009a8710..0x1009d70d4`、`__constg_swiftt 0x1009d70d4..0x1009ea3e0`、`__swift5_types 0x100ac5118..0x100ac6270`、`__swift5_proto 0x100ac33d8..0x100ac5118`。）

**B. rawValue 字符串常量：cstring 与「内联小字符串」两条路都在**

- `cstring_addr.txt`：`0x1009a898d "chapter"`、`0x1009a8995 "autoBlock"`（两者相邻，8 B 差 = `"chapter\0"`）。
- 数据槽：`0x100b6bc88` rebase → `0x1009a898d`，`0x100b6bca0` rebase → `0x1009a8995`；所在表起于 `0x100b6bc68`（`__DATA.__data`），表内容：
  `[0x100b6bc78]=2`、`[0x100b6bc80]=4`、`[0x100b6bc88]=ptr chapter`、`[0x100b6bc90]=7`、`[0x100b6bc98]=2`、`[0x100b6bca0]=ptr autoBlock`、`[0x100b6bca8]=9` ⇒ 两组 `{ptr, len}` = **`"chapter"`(7)** 与 **`"autoBlock"`(9)**。
- **绝大多数代码不走 cstring，而是把 rawValue 物化成 8+8 B 小字符串立即数**（典型 `mov x8,#0x6863` + 3×`movk` + `csel`）。本轮自写扫描器 `r379b_btx.py`（按 4 条 `mov/movk` 完整字面量模式匹配）统计：
  - `chapter` 物化点 **23 处**（分布在 22 个函数；逐条地址见 `r379b_btx.py chapter` 输出）；
  - `autoBlock` 物化点 **17 处**（分布在 15 个函数）；
  - 两者同时出现的函数 **14 个**：`0x10018a1b8`、`0x1001ae268`、`0x1001ae310`、`0x1001ae394`、`0x1001ae3f4`、`0x1001ae480`、`0x1001ae56c`、`0x1001c98e8`、`0x100219a30`、`0x10023ed0c`、`0x1002d5934`、`0x100377354`、`0x1003a28f4`、`0x1003d226c`(`==`)、`0x1003d2438`、`0x1003d2670`（另外 `0x1001ae268` 只含 autoBlock 的 hash 变体 + chapter 在 0x1001ae284 → 实为同族，合计 17 个函数）。

**C. `init?(rawValue:)` 存在，但「0 调用者」——所以业务上没有 rawValue→case 的反查路径**

| 地址 | 指令原文 / 事实 | 解释 |
|---|---|---|
| `0x1001ae474` | `0x1001ae474 adrp x3,0x100b6b000`；`0x1001ae478 add x3,x3,#0xc68`；`0x1001ae47c b 0x1001b3c70` | **3 指令 thunk**（fn 边界 0x1001ae474，size 0xc）：把「cases 对象」`0x100b6bc68` 放进 x3 尾调通用助手 ⇒ 形态与 `init?(rawValue:)` 完全一致 |
| `0x1001b3c70`（size 0x78） | `r369_blprof.py 0x1001b3c70`：`_swift_getTypeByMangledNameInContext2`、`_swift_initStaticObject @0x1001b3ca4`、**`_findStringSwitchCase(cases:string:) @0x1001b3cb0`**、`_swift_bridgeObjectRelease` | 助手本体：`swift_initStaticObject(0x100b6bc68)` → `_findStringSwitchCase(cases:string:)` → 返回 case 序号（`-1` 表示无匹配 ⇒ `nil`） |
| `0x100981838` | `ff82cc3c`（rel32，base = 自身）→ `0x1001ae474` | 相对方法记录里**唯一**指向该 thunk 的槽（**数据侧引用 1 条**） |
| 调用者统计 | `r369_callgraph.py callers 0x1001ae474` = **0** | **全镜像没有 `bl 0x1001ae474`** ⇒ `init?(rawValue:)` 虽被生成，但**从未被调用**（无 `"chapter"`/`"autoBlock"` 文本 → case 的反查路径） |

**D. `_stringCompareWithSmolCheck` 链确实存在（在 `==` 里，按 rawValue 比）**

`0x1003d226c`（`AttributedSignature ==`）中 `blockType` 那一对字段（`+0x48`）的比较序列：

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x1003d2320` | `ldrb w8,[x20,#0x48]` | 取 lhs 的 tag（0/1） |
| `0x1003d2324` | `cmp w8,#0x0` | tag==0 ? |
| `0x1003d2328..0x1003d2334` | `mov x8,#0x6863`；`movk x8,#0x7061,lsl #16`；`movk x8,#0x6574,lsl #32`；`movk x8,#0x72,lsl #48` | 拼出 `"chapter"` 8 字节 |
| `0x1003d2338..0x1003d2344` | `mov x9,#0x7561`；`movk x9,#0x6f74,lsl #16`；`movk x9,#0x6c42,lsl #32`；`movk x9,#0x636f,lsl #48` | 拼出 `"autoBlock"` 8 字节 |
| `0x1003d2348` | `csel x0,x9,x8,ne` | lhs rawValue 首字（ne⇒autoBlock） |
| `0x1003d234c` | `mov x10,#-0x1900000000000000` | `0xE700000000000000` = 小字符串 count 7（"chapter"） |
| `0x1003d2350/54` | `mov x11,#0x6b`；`movk x11,#0xe900,lsl #48` | `0xE90000000000006B` = 'k' + count 9（"autoBlock"） |
| `0x1003d2358` | `csel x22,x11,x10,ne` | lhs rawValue 次字 |
| `0x1003d235c..0x1003d2368` | `ldrb w12,[x19,#0x48]`；`cmp w12,#0x0`；`csel x2,x9,x8,ne`；`csel x21,x11,x10,ne` | 同样方式取 rhs |
| `0x1003d236c..0x1003d2378` | `cmp x0,x2`；`b.ne 0x1003d2390`；`cmp x22,x21`；`b.ne 0x1003d2390` | 快路（两个小字符串逐字比较） |
| **`0x1003d239c`** | `bl 0x100975ea8`（`_$ss27_stringCompareWithSmolCheck__9expectingSbs11_StringGutsV_ADs01_G16ComparisonResultOtF`） | **慢路：按 String 语义比较 rawValue** |
| `0x1003d23a4/0x1003d23b0` | `bl 0x100976d00`（`swift_bridgeObjectRelease`） | 释放两个临时 String |

**E. 同族的其它 BlockType 面（`r369_blprof.py` 定性）**

| 函数 | size | 关键调用 | 判定 |
|---|---|---|---|
| `0x1001ae310` | 0x84 | `Hasher._seed`、`String.hash(into:)`、`Hasher._finalize` | **`BlockType.hash(into:)`**（先取 rawValue 小字符串再 hash） |
| `0x1001ae394` | 0x60 | 只 `String.hash(into:)` + `release` | 上者的尾段/另一 hash 变体 |
| `0x1001ae3f4` | 0x80 | `Hasher._seed` / `String.hash(into:)` / `_finalize` + 4 条字面量拼装 | 另一 hash 入口（带字符串插值） |
| `0x1001ae480` | 0x44 | （无 bl，纯 csel + `stp`） | 纯「tag → 小字符串」取值器 |
| `0x1001ae56c` | 0x1e4 | `localizedStringForKey:value:table:`（`0x10019c810`）@`0x1001ae64c`、`CustomStringConvertible.description` @`0x1001ae6c4`、`String(format:locale:arguments:)` 包装 `0x10019cc70`、`_stringCompareWithSmolCheck` ×2 | **「枚举 case → 本地化展示名」助手**；**17 个调用者**，其中含 `0x100223758 in fn 0x100223398`（补证14 的「正文检索」） |
| `0x1003d2438` | 0x238 | `_stringCompareWithSmolCheck` ×4、`EdgeInsets.==`、`UUID.==` | 另一类型的 `==`（含 BlockType 字段的兄弟结构） |
| `0x1003d2670` | 0x138 | `_stringCompareWithSmolCheck` ×2 | 同上 |

**小结（条目 2）**：**rawValue 面「部分闭合」**——
- rawValue 的**取值方向**（case → String）**已证**：内联小字符串（`chapter`/`autoBlock`）+ cstring 常量 `0x1009a898d/0x1009a8995`；`rawValue` getter 未单独成函数（被 `==`/`hash(into:)` 内联），指向它的引用 0 条。
- 反向 `init?(rawValue:)` **存在但 0 调用**（`0x1001ae474` + `0x1001b3c70` + cases 对象 `0x100b6bc68`）。
- 没有独立的「rawValue 表」（`__swift5_reflstr` 里没有 case 名字符串的原始表；case 名只出现在 cstring x2 与内联立即数里）。
- **未证**：5 条 `__TEXT.__const` rel32 记录（`0x10098181c/854/894`、`0x10098211c/144`）逐条定性；`__swift5_proto` 中未找到指向 `0x1009d90fc` 的 rel32（一致性记录的 TypeRef 编码未定，§四-2）。

### 2.3 条目 3：`0x100223398` 的本地化键名（**闭合：无 `search.` 前缀，键就是中文字面量「正文」**）+ `0x10021b5dc` 缓存键段序（**闭合**）

**A. `0x100223398` 的两条本地化路径**

`r369_blprof.py 0x100223398`（size 0x568）里与本地化有关的 bl 只有两处：`0x100223748 bl 0x10019c810`（`localizedStringForKey:value:table:` 包装）与 `0x100223758 bl 0x1001ae56c`。读这两处的实参：

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x1002236f4..0x100223708` | `mov x0,#0x0`；`bl 0x1001bdce0`；`ldur x8,[x0,#-0x8]`；`ldr x8,[x8,#0x30]`；`mov w1,#0x1`；`blr x8` | 调某协议见证方法（vtable 槽 +0x30），w1=1（可能是 `isEqual` 类判断） |
| `0x10022370c/0x100223710` | `cmp w0,#0x1`；`b.ne 0x100223758` | 返回 1 走本地化常量路；否则走枚举展示名路 |
| **`0x100223724`** | `mov x0,#0xade6`；`movk x0,#0xe6a3,lsl #16`；`movk x0,#0x8796,lsl #32` | x0 = 0x008796e6a3ade6 → 小端 6 字节 `e6 ad a3 e6 96 87` = **「正文」** |
| `0x100223730` | `mov x1,#-0x5a00000000000000` | = `0xA600000000000000`：小字符串 count = 6（与「正文」6 字节吻合） |
| `0x100223734/0x100223738` | `mov w2,#0x6554`；`movk w2,#0x7478,lsl #16` | 0x74786554 → 4 字节 `54 65 78 74` = **"Text"** |
| `0x10022373c` | `mov x3,#-0x1c00000000000000` | = `0xE400000000000000`：count = 4 |
| `0x100223740/0x100223744` | `mov x4,#0x0`；`mov x5,#0x0` | table = nil |
| **`0x100223748`** | `bl 0x10019c810` | `localizedStringForKey:value:table:`(key=**"正文"**, value=**"Text"**, table=nil) |
| `0x100223758` | `bl 0x1001ae56c` | 另一条路：枚举展示名助手（见下） |

⇒ **`0x100223398` 用的本地化 key 是中文字面量「正文」，fallback value 是 "Text"，不是 `search.xxx` 形态的键**。补证14 §四-4「若出现 `search.` 前缀即可升为已证实」——**判据结果为否**。

**B. `0x1001ae56c`（size 0x1e4，17 个调用者，其中 `0x100223758` 在 `0x100223398` 内）** = 「字符串 → 本地化文案」助手

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x1001ae5c8..0x1001ae5dc` | （BlockType 小字符串 `autoBlock` 物化，见 §2.2）`bl 0x100975ea8` | 与 `"autoBlock"` 比较（`_stringCompareWithSmolCheck`） |
| `0x1001ae5ec` | `tbz w21,#0x0, 0x1001ae654` | 不等 → 另一分支 |
| `0x1001ae5f0..0x1001ae5f8` | `mov x2,#0xade6`；`movk x2,#0xe6a3,lsl #16`；`movk x2,#0x8796,lsl #32` | 常量 = **「正文」** |
| `0x1001ae5fc..0x1001ae610` | `ldrsw x8,[x19,#0x18]`；`add x8,x20,x8`；`ldp x21,x22,[x8]`；`cmp x21,x2`；`mov x8,#-0x5a00000000000000`；`ccmp x22,x8,#0x0,eq` | 取实参 String（元数据偏移 +0x18）并与「正文」逐字比较 |
| `0x1001ae628` | `bl 0x100975ea8` | 慢路 String 比较 |
| `0x1001ae638..0x1001ae64c` | `mov w2,#0x6554`；`movk w2,#0x7478,lsl #16`；`mov x3,#-0x1c00000000000000`；`mov x4,#0x0`；`mov x5,#0x0`；`bl 0x10019c810` | 等于「正文」⇒ `localizedStringForKey:value:table:`(key=该串, value="Text", table=nil) |
| `0x1001ae66c` 起 | 另一分支（走 `String(format:locale:arguments:)` 包装 `0x10019cc70` / `CustomStringConvertible.description`） | 非「正文」时的格式化展示 |

⇒ 结论：本地化键体系里 **只有中文字面量键**（「正文」→"Text"；见下 C 的「无法读取本地图书正文，请重新导入该文件。」），**没有任何 `search.` 前缀键**。

**C. 顺带取到的其它本地化键（`0x10021b5dc` 内的 `0x10021b978 bl 0x10019c810`）**

| 地址 | 实参 | 字符串（实测字节） |
|---|---|---|
| `0x10021b960/0x10021b964` + `0x10021b944..0x10021b948` | `mov x0,#0x3c; movk x0,#0x1000,lsl#48`（count 60）；`adrp 0x1009bb000 + 0x9e0 - 0x20` → 指针 `0x1009bb9c0` | 正文在 `0x1009bb9e0`（+0x20）：**「无法读取本地图书正文，请重新导入该文件。」**（60 B） |
| `0x10021b968/0x10021b96c` + `0x10021b950..0x10021b954` | `mov x2,#0x37; movk x2,#0xd000,lsl#48`；`adrp 0x1009bb000 + 0x990 - 0x20` | `0x1009bb990`：**"%@ files are not supported in this version. Please import a TXT file."**（69 B） |
| `0x10021ba94..0x10021bab8` | `0x10019cc70` = `String(format:locale:arguments:)` 包装，格式串 `0x1009bb950`（57 B） | **「当前版本不支持 %@ 格式，请导入 TXT 文件。」** |

**D. `0x10021b5dc` 的缓存键（`r379b_d21b5dc_a.asm`；fn size 0x728）**

函数入口先把「格式枚举」映射成短串（`0x10021b600 mov w22,#0x4450 / movk w22,#0x46,lsl #16` → `50 44 46` = **"PDF"**），判别字节 `w26 = ldrb [x24 + [x25+0x5c]]`（元数据偏移 0x5c 处字段），switch 表：
- `w26==1` → **"PDF"**（`0x10021b730 csel x0,x22,x10,eq`，x22="PDF"，x10=`0x10021b724 mov w10,#0x5045 / movk #0x4255,lsl16` → `45 50 55 42` = "EPUB"）
- `w26==2` → **"EPUB"**；`w26==3` → **"MD"**（`0x10021b740?` 见 `0x10021b6ec mov w11,#0x444d` = `4D 44`）；`w26==4` → **"MOBI"**（`0x10021b6f4/6f8 mov w13,#0x4f4d / movk #0x4942,lsl16` = `4D 4F 42 49`）；`w26==5` → **"AZW"**（`0x10021b6c8/6cc mov w9,#0x5a41 / movk #0x57,lsl16` = `41 5A 57`）；其余 → **"AZW3"**（`0x10021b6d4/6d8 mov w11,#0x5a41 / movk #0x3357,lsl16` = `41 5A 57 33`）。
- 随后 `0x10021b734..0x10021b748`：`mov w2,#0x5854; movk w2,#0x54,lsl #16`（`54 58 54` = **"TXT"**，count 3 = `0xE300000000000000`）+ `bl 0x100975ea8` ⇒ **「是否 TXT」判定**，`0x10021b758 tbnz w20,#0x0,0x10021b7e8` 分流。

**TXT 支路的缓存键（`0x10021b7f8..0x10021b8c8` 逐条）**：

| 步 | 地址 + 指令原文 | 追加内容 |
|---|---|---|
| 0 | `0x10021b808 bl 0x1009727dc`（`_$s10Foundation4UUIDV10uuidStringSSvg` 见 `stubmap.json`）；`0x10021b80c stp x0,x1,[x29,#-0x60]` | 键缓冲 = **`UUID.uuidString`** |
| 1 | `0x10021b814 mov w0,#0x2d`；`0x10021b818 mov x1,#-0x1f00000000000000`；`0x10021b81c bl 0x100974c60`（`_$sSS6appendyySSF` = `String.append(_:String)`） | 追加 **`"-"`** |
| 2 | `0x10021b820 ldrsw x8,[x25,#0x68]`；`0x10021b824 ldr x8,[x24,x8]`；`0x10021b82c..838` GOT 取 `[0x100b1cc78]`/`[0x100b1ccc8]`（`r171_fixups.pkl` bind = `_$sSiN` / `_$sSis23CustomStringConvertiblesWP`）；`0x10021b840 bl 0x100975ddc`；`0x10021b84c bl 0x100974c60` | 追加 **`Optional<Int>` 的 `CustomStringConvertible.description`**（元数据偏移 0x68 字段） |
| 3 | `0x10021b858 mov w0,#0x2d` + `0x10021b860 bl 0x100974c60` | 追加 **`"-"`** |
| 4 | `0x10021b864 mov x0,x27`；`0x10021b868 mov x1,x26`；`0x10021b86c bl 0x100974c60` | 追加 **元数据偏移 0x60 的 String**（`0x10021b7ec/0x10021b7f4 ldrsw x8,[x25,#0x60]; add x8,x24,x8; ldp x27,x26,[x8]`） |
| 5 | `0x10021b870 mov w0,#0x2d` + `0x10021b878 bl 0x100974c60` | 追加 **`"-"`** |
| 6 | `0x10021b87c ldrsw x8,[x25,#0x70]`；`0x10021b884 ldr x9,[x8]`；`0x10021b888 ldrb w19,[x8,#0x8]`；`0x10021b88c cmp w19,#0x0`；`0x10021b894 csel x8,xzr,x9,ne`；GOT `[0x100b1ced8]`/`[0x100b1cf08]`（bind = `_$sSuN` / `_$sSus23CustomStringConvertiblesWP`）；`0x10021b8b0 bl 0x100975ddc`；`0x10021b8bc bl 0x100974c60` | 追加 **`Optional<UInt>` 的 description**（元数据偏移 0x70 字段；8 B 载荷 + `+0x8` 1 字节标志，标志非 0 时实参取 0） |

⇒ **段序（钉死）= `UUID.uuidString` + `"-"` + `desc(Int?@meta+0x68)` + `"-"` + `String@meta+0x60` + `"-"` + `desc(UInt?@meta+0x70)`**，共 4 段、3 个 `"-"` 分隔符（`0x2d` 出现在 `0x10021b814`、`0x10021b858`、`0x10021b870` 三处）。
⇒ **更正补证14 §四-3 的段序**：第一段是 **`uuidString`**（不是格式名）；第 2/4 段是 **`Optional<Int>`/`Optional<UInt>` 的 description**（不是裸 `Int.description`/`UInt.description`）；第 3 段是**元数据偏移 0x60 的 String 字段**。格式名（PDF/EPUB/TXT/…）只用于 **「是不是 TXT」** 的分流（`0x10021b748`），**不进 TXT 支路的缓存键**。
⇒ 非 TXT 支路（`0x10021b75c` 起）走的是另一条构造：读 `meta+0x1c` 的 String（空则 `swift_allocObject(72,7)` @`0x10021b7a0/0x10021b7a4` 建对象、按格式枚举存格式名 `0x10021ba90 stp x22,x19,[x21,#0x20]`），最后 `0x10021bab8 bl 0x10019cc70` 出格式化文案 —— 该支路返回的是**本地化提示串**（「当前版本不支持 %@ 格式，请导入 TXT 文件。」），不是缓存键（强推断，判据：该支路无 `String.append`/`NSCache` 调用）。

## 三、更正前轮

（进行中）

## 四、未证实

（进行中）

## 五、本轮新脚本清单

（进行中）
