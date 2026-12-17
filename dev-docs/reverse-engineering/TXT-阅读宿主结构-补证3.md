# TXT 阅读宿主结构 · 补证 3（第 190 轮）：TextReaderPageView 的构造者（sret / VWT 数据流）

## 结论先行

1. **本轮新闭合两处「宿主侧身份」证据**，都与 TextReaderPageView 的构造者直接相关：
   - 该类型的 **VWT（value witness table）整表解码成功**，物理基址 `0x100b2dd90`，8 个函数槽 + size/stride/flags 全部落到具体 vaddr（§二）。其中 `vwt[0x10] = initializeWithCopy = 0x1003b361c`、`vwt[0x18] = assignWithCopy = 0x1003b3760`、`vwt[0x20] = initializeWithTake = 0x1003b396c`（`mov w2,#0x128 ; b memcpy`）、`vwt[0x28] = assignWithTake = 0x1003b3974`。
   - 该类型的 **`SwiftUI.View` 一致性**（与已知的 `UIViewRepresentable` 一致性并列的第二条）本轮解出：一致性描述符 `0x10098c2b8`，6 条要求-见证全部解名（§三）。其中 `_makeView`/`_makeViewList`/`body` 三个槽是本地垫片，`body` 垫片尾调 `SwiftUI.UIViewRepresentable.body`（返回 `Never`，编译成 `brk #1`）。
2. **构造者仍然没有静态命中，且本轮把「否证」做成了穷尽式**：六条互相独立的路径（MA 调用/物化、VWT 地址物化与直接调用、全二进制 `#0xd2` 立即数写、字段簇签名扫描、非立即数 `add #0xd2` 寻址、4-byte rel32 全二进制反查一致性引用）**全部零命中或全部核为假阳性**（§五，含扫描范围、命中数与逐条抽检结论）。
3. **新增可证伪的强约束（本轮核心结论）**：`TextReaderPageView` 的 10 个字段偏移里 `+0xd2`（`blockType`，唯一奇数偏移、1 字节宽）在全二进制 `__text` 中**只有约 20 处写**（`strb` 18 处 + `stur x8` / `stur q0` 各 1 类），其中 **3 处**是本类型 VWT 拷贝（`0x1003b36d0 / 0x1003b38d4 / 0x1003b3a68`），其余逐条核为布局无关的别结构体（§五.3 表）。⇒ **本镜像内不存在以「逐字段存储」方式构造 TextReaderPageView 的函数。**
4. 因此本轮判定：**构造者不在本镜像的静态可达代码里**（结论三要素见 §六）；能给出的最贴近边界的三个「消费者」级证据是：`updateUIView` 以 `memcpy(sp+8, x20, 0x128)` 复制 `self`（`0x1003a1794..0x1003a17a0`）、`makeUIView` 读 `[x20,#0x110]`、`0x10039fc98` 读 `[x27,#0xd2]`。
5. 更正一处前轮口径：`TextReaderPageView` 的**类型 metadata 首地址是 `0x100b2ddf8`**（`0x100b2de00` 只是它的 `+0x08` 描述符槽）；其 VWT 指针落在 metadata **前 8 字节** `0x100b2ddf0`（§一）。

---

## 一、锚点校正：metadata = `0x100b2ddf8`，VWT 指针在其「-8」槽

| 地址 | 字节/指令原文 | 中文解释 |
|---|---|---|
| `0x1003b3bb4` | `adrp x0,0x100b2d000` / `add x0,x0,#0xdf8` / `mov x1,#0` / `ret` | `TextReaderPageView` 的 metadata accessor：`x0 = 0x100b2ddf8`（metadata）、`x1 = 0`（非泛型，无 cache 指针）。 |
| `0x1009db760` | `54 84 9d ff`（rel32 = `-0x627bac`）→ `0x1003b3bb4` | 类型上下文描述符 `0x1009db754` 的 `+0x0c`「MetadataAccess」字段，是 accessor 的唯一静态引用。 |
| `0x100b2ddf8` | u64 = `0x0000000000000200` | metadata 首字 = kind `0x200`（Struct）。 |
| `0x100b2de00` | chained fixup rebase → `0x1009db754` | metadata `+0x08` = 类型上下文描述符槽（**前轮把这一槽当成 metadata 地址，本轮更正**）。 |
| `0x100b2dde0` | `07 00 03 02` | VWT 的 `flags` 字 = `0x02030007`（含「isNonPOD / hasReservedCapacity」等位），位置在 `0x100b2dd90+0x50`。 |
| `0x100b2ddf0` | chained fixup rebase → `0x100b2dd90` | metadata **前一槽**的指针 = 本类型 VWT 地址（`0x100b2ddf8 - 8`）。这是本镜像 value metadata 的实测布局：`[metadata-8] = VWT`，`[+0] = kind`，`[+8] = descriptor`，`[+0x10] = field-offset vector`。 |
| `0x100b2de08 + 4i`（i=0..9） | `0x0, 0x10, 0xd2, 0xd8, 0xe8, 0xf0, 0x108, 0x110, 0x118, 0x120` | 10 项 field-offset vector（描述符 `+0x18 = 0x2` 表示「以 8 字节为单位偏移 2 词」= metadata+0x10）。与前轮字段表一致，布局静态固化。 |

---

## 二、新闭合：VWT 整表（`0x100b2dd90`，8 fixup 槽全解）

用 `r171_fixups.pkl` 的 chained-fixup 解码 `0x100b2dd90..0x100b2de08`：

| 槽 | 地址 | fixup 目标 | Swift VWT 语义 |
|---|---|---|---|
| `vwt[0x00]` | `0x100b2dd90` | `0x10002b868` | `initializeBufferWithCopyOfBuffer`（本镜像共享实现）。 |
| `vwt[0x08]` | `0x100b2dd98` | `0x1003b35bc` | `destroy`（释放 `+0x8/+0x20/+0x68/+0x98/+0xc0/+0xe0` 六个类引用、`+0x108/+0x110` 两个 UIColor（`objc_release_x8`）、`+0x118` 数组）。 |
| `vwt[0x10]` | `0x100b2dda0` | **`0x1003b361c`** | **`initializeWithCopy`**：整 0x128 逐字段复制并 retain；`0x1003b36cc ldrb w8,[x1,#0xd2]` / `0x1003b36d0 strb w8,[x19,#0xd2]`。 |
| `vwt[0x18]` | `0x100b2dda8` | **`0x1003b3760`** | **`assignWithCopy`**：先 retain 新值再 release 旧值。 |
| `vwt[0x20]` | `0x100b2ddb0` | **`0x1003b396c`** | **`initializeWithTake`**：`mov w2,#0x128` / `b 0x1009768d4`（= `memcpy`，位拷贝移动语义，非平凡类型也合法）。 |
| `vwt[0x28]` | `0x100b2ddb8` | **`0x1003b3974`** | **`assignWithTake`**：位拷贝 + release 目标旧引用。 |
| `vwt[0x30]` | `0x100b2ddc0` | `0x1003b3ae0` | `getEnumTagSinglePayload`（`0x1003b3b0c ldrb w8,[x0,#0x128]` 读 Optional 额外居民字节）。 |
| `vwt[0x38]` | `0x100b2ddc8` | `0x1003b3b28` | `storeEnumTagSinglePayload`（`0x1003b3b98 strb w8,[x0,#0x128]` 写 tag）。 |
| `size` / `stride` | `0x100b2ddd0` / `0x100b2ddd8` | `0x128` / `0x128` | 实例 size/stride = 296（与前轮一致）。 |
| `flags` | `0x100b2dde0` | `0x02030007` | VWT 标志字。 |

**旁证**：`0x1003b35ac`（`adrp x0,0x100b2d000; add x0,x0,#0xd50; mov x1,#0; ret`）与 `0x1003b3bc4/0x1003b3bd4/0x1003b3be4` 是同族访问器（`0x100b2dd50 / 0x100b2de98 / 0x100b2df38`），说明 `0x1003b35xx..0x1003b3c00` 整块就是该 Swift 文件的值见证表 + 访问器区。

---

## 三、新闭合：`TextReaderPageView : SwiftUI.View` 一致性（第二条一致性）

### 3.1 一致性描述符 `0x10098c2b8`

| 地址 | 4 字节原文 | 解释 |
|---|---|---|
| `0x10098c2b8` | `0x001a5741` | bit0=1（间接）→ 槽 `0x100b319f8`；fixup 绑定名 `_$s7SwiftUI4ViewMp` = `SwiftUI.View` 协议描述符。 |
| `0x10098c2bc` | `0x0004f498` | → `0x1009db754` = `TextReaderPageView` 类型上下文描述符（与补证2 记录的「rel32 命中」一致）。 |
| `0x10098c2c4` | `0x00000000` | 保留。 |
| `0x10098c2c8` | `0x00030000` | 一致性标志字。 |
| `0x10098c2cc`… | `0x00000006`（`+0x10` 处） | 条目数 **6**；首个要求槽从 `desc+0x14 = 0x10098c2d0` 起（与 UIViewRepresentable 那条的 `+0x14` 规则一致）。 |

### 3.2 6 条要求-见证全表（`0x10098c2cc`..`0x10098c2fc`）

| # | 要求槽地址 | 要求槽绑定名（`r171_fixups.pkl`） | 语义 | 见证字段 | 见证目标 |
|---|---|---|---|---|---|
| 1 | `0x10098c2cc`→`0x100b31a00` | `_$s7SwiftUI4ViewP4BodyAC_AaBTn` | 关联类型 `Body : View` 一致性 | `0x10098c2d0` | `0x100a5d07b`（`__TEXT,__swift5_typeref`，与补证2「未证实 A」记录的 `0x100a5d09b` 相邻、同族） |
| 2 | `0x10098c2d4`→`0x100b31a08` | `_$s4Body7SwiftUI4ViewPTl` | 关联类型描述符 `Body` | `0x10098c2d8` | `0x1009eadcb`（同上，typeref 区） |
| 3 | `0x10098c2dc`→`0x100b31a10` | `_$s7SwiftUI4ViewP05_makeC04view6inputsAA01_C7OutputsVAA11_GraphValueVyxG_AA01_C6InputsVtFZTq` | 要求 `_makeView(view:inputs:)` | `0x10098c2e0` | **`0x1003a187c`**（本地垫片） |
| 4 | `0x10098c2e4`→`0x100b31a18` | `_$s7SwiftUI4ViewP05_makeC4List4view6inputsAA01_cE7OutputsVAA11_GraphValueVyxG_AA01_cE6InputsVtFZTq` | 要求 `_makeViewList(view:inputs:)` | `0x10098c2e8` | **`0x1003a18cc`**（本地垫片） |
| 5 | `0x10098c2ec`→`0x100b31a20` | `_$s7SwiftUI4ViewP14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZTq` | 要求 `_viewListCount(inputs:)` | `0x10098c2f0` | **`0x1000c63b0`**（本地实现，`__text`） |
| 6 | `0x10098c2f4`→`0x100b31a28` | `_$s7SwiftUI4ViewP4body4BodyQzvgTq` | 要求 `body` | `0x10098c2f8` | **`0x1003a191c`**（本地垫片，`brk #1`） |

### 3.3 两条一致性的「见证表懒加载访问器」（本轮首次定位）

| 访问器 | 指令原文（慢路径） | 解释 |
|---|---|---|
| `0x1003d6ec4` | `adrp x0,0x10098c000; add x0,x0,#0x308`（= `0x10098c308`，UIViewRepresentable 一致性）／ `adrp x1,0x100b2d000; add x1,x1,#0xdf8`（= `0x100b2ddf8` metadata）／ `bl 0x100976f64`（`swift_getWitnessTable`）／ `stlr x0,[0x100b7c990]` | `TextReaderPageView : UIViewRepresentable` 见证表访问器，缓存槽 `0x100b7c990`。 |
| `0x1003b3e6c`（入口垫片 `0x1003b3e68: b 0x1003b3e6c`） | 同模板，`x0 = 0x10098c2b8`（View 一致性）、`x1 = 0x100b2ddf8`、`bl 0x100976f64`、缓存 `0x100b7c918` | `TextReaderPageView : View` 见证表访问器，缓存槽 `0x100b7c918`。 |

`0x1003d6ec4` 的 3 个调用点（`rg '\b0x1003d6ec4\b' full.asm` 共 3 行，全部紧邻 `makeCoordinator 0x1003a17c8`）：

| 函数入口 | 指令原文 | 解释（stubmap 实证符号） |
|---|---|---|
| `0x1003a187c` | `0x1003a18a0 bl 0x1003d6ec4; mov x3,x0; mov x8,x23; …; b 0x100973604` | `_makeView` 见证垫片 → `$s7SwiftUI19UIViewRepresentablePAAE9_makeView4view6inputs…`（协议扩展默认实现）。 |
| `0x1003a18cc` | `0x1003a18f0 bl 0x1003d6ec4; …; b 0x1009735b0` | `_makeViewList` 见证垫片 → `$s7SwiftUI19UIViewRepresentablePAAE13_makeViewList…`。 |
| `0x1003a191c` | `0x1003a192c bl 0x1003d6ec4; mov x1,x0; mov x0,x19; bl 0x1009735f8; brk #0x1` | `body` 见证垫片 → `$s7SwiftUI19UIViewRepresentablePAAE4bodys5NeverOvg`（返回 `Never`，故尾部是不可达 `brk #1`）。 |

**意义**：`TextReaderPageView` 作为 `View` 的 6 条要求里，`body` 是 `Never`（协议扩展默认实现），`_makeView/_makeViewList` 是协议扩展默认实现 → **它不是被某个 SwiftUI 容器的 `body` 里的 SwiftUI 语法构造的间接对象，而就是「值本身」**；这也解释了补证 2「业务代码里没有 `bl makeUIView`」的现象。

---

## 四、本轮顺带核实：`updateUIView` 用 `memcpy(…,0x128)` 复制 `self`

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x1003a1778` | `sub sp,sp,#0x160` … `mov x19,x1`（context）／ `mov x21,x0`（view） | `updateUIView(_:context:)` 入口；`self` 按 swiftself 约定在 `x20`。 |
| `0x1003a1794` | `add x0,sp,#0x8; mov x1,x20; mov w2,#0x128; bl 0x1009768d4`（= `memcpy`） | 以 **size 常量 0x128** 把 `self` 整块复制到栈上 `sp+8`——**不经过 metadata accessor、不经过 VWT**。 |
| `0x1003a17a4` | `add x20,sp,#0x8; mov x0,x21; mov x1,x19; bl 0x10039fc98` | 把复制后的 `&self`（`x2 = sp+8`… 实际以 `x20` 传递）交给既有已闭的更新实体 `0x10039fc98`；该实体内部 `0x10039fff8 ldrb w22,[x27,#0xd2]` 读 `blockType`。 |

⇒ 本镜像里对 TextReaderPageView 的「值拷贝」有两套写法：**size 常量 memcpy（0x128）** 与 **VWT 间接调用**；`updateUIView` 用的是前者。

---

## 五、构造者扫描：六条独立路径，全部否证（扫描范围 + 命中数）

### 5.1 路径 1：metadata accessor 的调用 / 地址物化（0 命中）

| 扫描 | 范围 | 命中 |
|---|---|---|
| `adrp_index.txt` 第 5 列（adrp+add 目标）== `1003b3bb4` | 索引全量 5,004,209 行（含全二进制所有 adrp+add 对） | **0** |
| `rg '\b0x1003b3bb4\b' full.asm` | `full.asm` 全 2,477,276 行 | **1**，且仅 `0x1003b3bb4` 自身那条题头指令（`adrp x0,0x100b2d000`），不是引用 |
| `adrp_index.txt` 目标 == `100b2ddf8`（metadata 本体） | 同上 | **3**：`0x1003b3bb8`（accessor 自身）、`0x1003b3e90`（View 见证表访问器）、`0x1003d6ee8`（UIViewRepresentable 见证表访问器） |

⇒ **没有任何 `bl 0x1003b3bb4`；没有任何代码把 accessor 或 metadata 当地址常量取用（除两个 `swift_getWitnessTable` 懒加载器）。**

### 5.2 路径 2：VWT 地址物化 + VWT 函数直接调用（0 命中）

| 扫描 | 范围 | 命中 |
|---|---|---|
| `adrp_index.txt` 目标 == `100b2dd90`（VWT 基址） | 全索引 | **0** |
| `rg '\b0x1003b361c\b' / 0x1003b3760 / 0x1003b3974 / 0x1003b35bc / 0x1003b396c / 0x1003b3ae0 / 0x1003b3b28 / 0x10002b868` `full.asm` | 全文本（文本里有 `bl`/`b`/注释） | **全部 0 命中** |

⇒ 编译器**没有**对任何调用点做「已知类型的 VWT 去虚化」：没有任何地方直接 `bl` 到本类型的 `initializeWithCopy` / `assignWithCopy` / `initializeWithTake` / `assignWithTake`；也没有 `bl 0x100029670|0x10002962c`（值拷贝 thunk，需 `x2 = metadata accessor`）以本类型为实参的调用（该路径要求 accessor 被物化，见 5.1 已否证）。

### 5.3 路径 3：`+0xd2`（`blockType` 唯一奇数偏移、1 字节）立即数访问穷尽（64 条）

`rg ', #0xd2\]' full.asm` = **64 行**（全二进制所有以立即数 `0xd2` 为偏移的访存）。其中**写**的一侧共 18 处，逐条判定：

| 写入点 | 指令原文 | 所属函数（r176） | 判定 |
|---|---|---|---|
| `0x1003b36d0` | `strb w8,[x19,#0xd2]` | `0x1003b361c` | **本类型 VWT `initializeWithCopy`**（合法拷贝，非构造） |
| `0x1003b38d4` | `strb w8,[x19,#0xd2]` | `0x1003b3760` | **本类型 VWT `assignWithCopy`** |
| `0x1003b3a68` | `strb w8,[x19,#0xd2]` | `0x1003b3974` | **本类型 VWT `assignWithTake`** |
| `0x1000bbbb8` / `0x1000bbd90` | `strb w8,[x19,#0xd2]` | `0x1000bba34` / `0x1000bbc98` | 假阳性：该族 `0x1000bbc90 mov w2,#0x130` ⇒ 值是 **0x130 字节**的别类型（另有 `+0xd3/+0xd4` 字节字段）。 |
| `0x1001f3f6c` / `0x1001f40e8` | `strb w8,[x19,#0xd2]` | `0x1001f3de8` / `0x1001f3ff0` | 同上族（0x130 结构），假阳性。 |
| `0x100056160` | `strb w28,[x21,#0xd2]` | `0x100055e64` | 假阳性：该函数 sret 写入延伸到 `+0x1a8`（`0x1000561c4 stp x0,x1,[x21,#0x1a8]`），且 `0x100055ea8 bl 0x1000a1a40` = `EbookReaderView` 访问器 ⇒ 是 `EbookReaderView`/大视图模型结构，不是本类型。 |
| `0x100056820` | `strb w27,[x21,#0xd2]` | `0x100056214` | 同上（`EbookReaderView` 同族兄弟函数）。 |
| `0x1000657fc`, `0x100072708`, `0x100080a80`, `0x10011546c`, `0x10081e278`, `0x10082721c`, `0x1008272d8`, `0x1002f3874`, `0x1002f387c`, `0x1002f8e10`, `0x1002f8e18` | `strb w?,[x?, #0xd2]` | 各自函数 | 假阳性：所属结构的其它字段偏移与本类型 10 字段表无交集（例：`0x100080a60` 的 x22 偏移集合含 `0x358..0x438`；`0x100115334` 含 `0x210..0x280`）。 |
| `0x100040e0c` | `stur x8,[x22,#0xd2]` | `0x10003fde0` | 假阳性：8 字节非对齐存（`stur`），本类型 `+0xd2` 只有 1 字节宽。 |
| `0x100254c3c` / `0x1003a84f0` | `stur q0,[x19,#0xd2]` | `0x100254444` / `0x1003a7fec` | 假阳性：16 字节向量存，且该两函数偏移集合含 `0x2a8/0x340/0x470` 等，非本类型。 |
| `0x10021d9a0` 内 `sturb w8,[x29,#-0xd2]`、`0x10043e45c` 内 `sturh w8,[x29,#-0xd2]` | — | — | 假阳性：负偏移栈槽，与正偏移 `+0xd2` 无关。 |

⇒ **全二进制 `__text` 中不存在把 `blockType`（`+0xd2`）当「字段写」写入的构造点；唯一的 3 处写都是本类型的 VWT 拷贝函数。**

### 5.4 路径 4：字段簇签名扫描（基址寄存器 + 排除栈别名）

脚本 `/tmp/txtr/r190_scan5.py`（阈值 5、含 `0xd2/0x100`）→ **189 命中**；收紧版 `/tmp/txtr/r190_scan6.py`（要求同一基址寄存器写 ≥6 个核心偏移 `{0xd8,0xe8,0xf0,0x100,0x108,0x110,0x118,0x120}` 且含 `{0xd0,0xd2,0xd4}` 之一，并剔除由 `sp/x29` 派生的别名寄存器）→ **47 命中**。

逐类抽检结论（**全部假阳性**）：

| 抽检函数 | 判定依据 |
|---|---|
| `0x1003b3760`（本类型 `assignWithCopy`） | 47 命中中唯一的本类型函数（也是唯一同时含 `0xd0/0xd2` 两个字节偏移者）。 |
| `0x100408644` | 首 20 条指令即 `ldr x8,[x1]; str x8,[x0]` + `ldrb w9,[x20,#0x18]; strb w9,[x19,#0x18]` ⇒ 字段表为 `+0x10/+0x18`，是**别类型**的 `assignWithCopy`（偏移 0xd0.. 只是尾部巧合）。 |
| `0x10001f17c` | `mov x19, sp`（基址是栈）+ `bl 0x1000260c8`（`swift_allocObject`）+ `mov sp, x24` 动态 alloca ⇒ 栈帧偏移噪声（补证2 §3.3 的 29 候选同源噪声）。 |
| `0x100055e64` / `0x100056214` | 见 §5.3；是 `EbookReaderView` 同族，非本类型。 |
| `0x10057a66c` / `0x10022fc00` / `0x1002bab34` / `0x100307e10` / `0x10036ae5c` / `0x10052abf4` / `0x1005889ec` / `0x1005bf274` | 这些函数的基址寄存器 `x22` 无定义来源记录（`src=?`），且与 `0x100408644` 同族（同 9 偏移签名）⇒ 别类型的拷贝族。 |

⇒ 以「字段写」为基础的构造者扫描**没有产出任何可信命中**。

### 5.5 路径 5（收尾追加）：非立即数寻址的 `+0xd2` —— 3 处，全部假阳性

`blockType` 若用基址+偏移计算再存，会出现在 `add x?, x?, #0xd2`：`rg 'add\s+x\d+, x\d+, #0xd2\b' full.asm` = **3 行**，全核：

| 地址 | 指令 | 所属函数（r176） | 判定 |
|---|---|---|---|
| `0x100115490` | `add x0, x22, #0xd2` | `0x100115334` | 假阳性：同函数 `x22` 写偏移集合为 `{0xd2,0x210,0x220,0x238,0x240,0x248,0x250,0x280}`，与本类型 10 字段表无交集。 |
| `0x10029dc24` | `add x9, x19, #0xd2` | `0x10029c970` | 假阳性：函数头 `mov x19, sp`（**x19 就是栈**，frame `sub sp,sp,#0x340`），全部偏移是栈槽；该函数还含 `bl 0x1000260c8`（`swift_allocObject` 族）与动态 alloca（`mov sp, x8`），是 SwiftUI 闭包/构建器大函数。 |
| `0x10039710c` | `add x8, x22, #0xd2` | `0x1003970a4` | 假阳性：同函数 `x22` 还读 `+0x2a8/+0x2d8/+0x2e0/+0x2e8/+0x2f0`（`0x1003970cc ldr x20,[x22,#0x2a8]`），对象体量远超 0x128，且 `+0xd2` 只做 `tbz w8,#0x0` 位判定 ⇒ 是**类实例**（引用类型）的位标志，非本类型。 |

另核对：`mov w2,#0x128` 全二进制 4 处 = `0x1003a179c`（`updateUIView` 的 self 拷贝，§四）、`0x1003b396c`（本类型 `initializeWithTake`）、`0x1006ab90c`（函数 `0x1006ab788`）、`0x1006abc40`（函数 `0x1006ab964`）——后两处是别的 0x128 结构，与本类型无字段交集（本轮抽检未再深入）。

### 5.6 路径 6（收尾追加）：4-byte rel32 全二进制反查 —— 两条一致性「零业务引用」

脚本：对全二进制按 4 字节对齐逐字读 `s32`，判 `紧邻地址 + (v & ~1) == 目标` 与 `+ v == 目标`。结果：

| 目标 | 命中数 | 全部命中地址 |
|---|---|---|
| `0x1003a187c`（`_makeView` 见证） | **1** | `0x10098c2e0`（就是 View 一致性表第 3 条见证槽本身） |
| `0x1003a18cc`（`_makeViewList` 见证） | **1** | `0x10098c2e8`（第 4 条见证槽） |
| `0x1003a191c`（`body` 见证） | **1** | `0x10098c2f8`（第 6 条见证槽） |
| `0x10098c2b8`（`: View` 一致性描述符） | **1** | `0x100ac3bf8`（`__swift5_proto` 记录项） |
| `0x10098c308`（`: UIViewRepresentable` 一致性描述符） | **1** | `0x100ac3bfc`（`__swift5_proto` 记录项） |
| `0x1000c63b0`（`_viewListCount` 见证） | **104** | 遍布 `__TEXT.__const`（`0x10097b21c`、`0x10097b2f4`…）：该地址不是本类型专属实现，而是**共享尾跳垫片** `0x1000c63b0: b 0x10005bce0`，被 104 个一致性表共用同一槽值（通用 `_viewListCount` 实现）。 |

**含义（本轮最硬的一条否证）**：两条一致性描述符在整份镜像里各自**只有 `__swift5_proto` 一处引用**，没有任何 opaque type 描述符、type metadata record、witness table 或 `__swift5_types` 之外的记录指向它们 ⇒ **没有任何 SwiftUI `body` 把 `TextReaderPageView` 当 `some View` 返回，也没有任何泛型上下文把它当 `View`/`UIViewRepresentable` 使用**。这与 §五.1~5.5「零构造写点」互相独立、方向一致。

（上文 §三.2 表中第 5 条见证 `0x1000c63b0` 的「本地实现」措辞见「更正」节修正。）

---

## 六、结论三要素（构造者判定）

| 要素 | 内容 |
|---|---|
| 地址 | 构造者：**本镜像内不存在静态地址**。最接近的三处「值流」地址：`0x1003a1794..0x1003a17a0`（self 整块 memcpy 0x128）、`0x1003b361c / 0x1003b3760 / 0x1003b396c / 0x1003b3974`（VWT 四个拷贝入口）、`0x1003b3ae0 / 0x1003b3b28`（Optional tag 存取）。 |
| 指令/字节原文 | `0x1003a179c: mov w2,#0x128` / `0x1003a17a0: bl 0x1009768d4 <memcpy>`；`0x1003b36cc: ldrb w8,[x1,#0xd2]` / `0x1003b36d0: strb w8,[x19,#0xd2]`；`0x1003b396c: mov w2,#0x128` / `0x1003b3970: b 0x1009768d4`；`0x1003b3b98: strb w8,[x0,#0x128]`。 |
| 中文解释 | `TextReaderPageView` 是**静态布局的非泛型 struct（size 0x128、VWT 0x100b2dd90、metadata 0x100b2ddf8）**。本镜像的 `__text` 里既没有 `bl` 访问器的调用点，也没有任何函数按字段写 `+0xd2`（`blockType`）的构造序列，VWT 四个拷贝入口也没有任何直接调用者，VWT 与 accessor 地址也从未被物化。⇒ **构造点不在这份二进制的静态代码里**：实际运行时该值只能由「已构造的值」经 `memcpy(…,0x128)`（如 `updateUIView` 的 self 拷贝）或运行时 `swift_getWitnessTable` 之后的框架侧通用搬运产生，其**最初生产者无法在本镜像内定位**。 |

---

## 更正

- 更正前轮「`TextReaderPageView` metadata = `0x100b2de00`」：正确是**首地址 `0x100b2ddf8`**，`0x100b2de00` 是 `+0x08` 的描述符槽（§一 字节实证）；VWT 指针在 `0x100b2ddf0`（metadata-8）。
- 更正前轮「VWT size 在 `0x100b2ddd0/0x100b2ddd8`」的口径：那是 VWT 的 `+0x40`（size）与 `+0x48`（stride）槽，VWT **基址为 `0x100b2dd90`**（§二 全表）。
- 前轮把 `0x10098c308` 认作「唯一」的 TextReaderPageView 一致性描述符：本轮补出**第二条** `0x10098c2b8` = `: SwiftUI.View`（§三）。
- 更正本轮 §三.2 表中第 5 条见证 `0x1000c63b0` 的措辞：它不是「TextReaderPageView 专属本地实现」，而是**共享尾跳垫片**（`0x1000c63b0: b 0x10005bce0`，4-byte rel32 反查命中 104 处，被大量一致性表共用同一槽值，§5.6）。该槽本身对判定本类型无区分力。

---

## 未证实

A. **`TextReaderPageView : View` 的两个关联类型见证 `0x100a5d07b` / `0x1009eadcb`**（`__swift5_typeref`）：本轮只确认它们与补证2「未证实 A」的 `0x100a5d09b` 同族且被 View 一致性表引用；其内部（`Body` 具体绑到 `Never` 还是别的类型）未展开反汇编。**未证实**。
B. **`_viewListCount` 见证 `0x1000c63b0` 的落地实现**：本轮已确认它是共享垫片 `b 0x10005bce0`（§5.6，104 处引用），但 `0x10005bce0` 本体未反汇编，其返回值语义（是否恒为 1）未证实。**未证实**。
C. **构造者是否属于「另一个 Mach-O 映像」或「运行期反射」**：本轮只扫了 `txt-reader` 主二进制（`/tmp/txtr/Payload/txt-reader.app/txt-reader`）。若 app bundle 内还有 framework/extension 携带 `txt_reader` 模块的其它目标文件，需另扫。**未证实**。
D. **14 处 `__swift5_typeref` 引用（补证2 §未证实 B 的 13 处 + 本轮 §三 的 2 处）与构造点的关系**：它们只是类型身份引用，未找到其上游记录（typeref 记录头）的引用者。**未证实**。
E. **`TextReaderPageView` 是否在本版本里被实际使用**（推测，非事实）：结合「零构造写点 + 零 MA 调用 + 零 VWT 调用 + `body` 为 `Never`」与补证 1 的纠错（TXT 真实宿主是 `ReaderFormattedTextView`/`ReaderSelectableTextView`），**存在「该类型在本版本为不参与实际渲染的残留/未启用代码」的可能**。推断依据是静态不可达，不是动态证据。**未证实／待动态验证**。

---

## 复现脚本（本轮新增，均在 `/tmp/txtr/`）

- `r190_scan1.py`：按 r176 函数边界统计「同一基址寄存器命中 `{0x0,0xd2,0xd8,0xe8,0xf0,0x100,0x108,0x110,0x118,0x120,0x128}` ≥3」的存储簇（1176 命中，噪声池）。跑时 ~2m51s。
- `r190_scan2.py 0xd2`：列出所有以立即数 `#0xd2` 写入的函数 + 其 `bl` 列表（18 函数）。跑时 ~3m14s。
- `r190_scan4.py <fnstart…>`：打印指定函数内「各基址寄存器被写过的全部立即数」全表。
- `r190_scan5.py` / `r190_scan6.py`：字段簇签名扫描（阈值 5 → 189 命中；阈值 6 + 排栈别名 → 47 命中，逐条核实为假阳性）。
- `r190_fn.py <fnstart> [regex]`：按 r176 边界打印单函数反汇编（可过滤）。
- 复用：`r182_lib.py`（section/u32/u64/relname）、`r171_fixups.pkl`（chained-fixup 解码，本轮用它解出 VWT 8 槽与 View 一致性的 6 个要求槽绑定名）、`stubmap.json`（1860 条 `__stubs` 符号，本轮解出 `0x100976f64=swift_getWitnessTable`、`0x1009768d4=memcpy`、`0x100973604/_makeView`、`0x1009735b0/_makeViewList`、`0x1009735f8/body`）。

---

## 下一步建议（按性价比排序）

1. **「witness table 回溯宿主 View」这条路本轮已走完并是否证结果**（§5.6）：三条见证槽 `0x1003a187c/0x1003a18cc/0x1003a191c` 与两条一致性描述符 `0x10098c2b8/0x10098c308` 各只有 **1** 处 4-byte rel32 引用（就是描述符自身的见证槽 / `__swift5_proto` 记录项），本 ABI 下要求-见证对直接内嵌在一致性描述符里，没有独立 witness table 可回溯。⇒ 不要再在这条路上投入，除非先换镜像（第 3 条）。
2. **加固否证（成本低）**：对类型描述符 `0x1009db754` 的 19 处 rel32 引用中仍未定性的 `0x1009db734`、`0x1009db774` 以及 `__swift5_types` 项 `0x100ac5660` 的上游做引用计数；若 `0x100ac5660` 只有段头索引、无任何业务记录引用，则与 §5.6 + §五.1~5.5 一起构成「本类型已登记在类型表但无任何业务使用」的完整证据链（对应未证实 E）。
3. **扫 app bundle 内其它 Mach-O**：`ls -R /tmp/txtr/Payload/txt-reader.app`（含 `Frameworks/`、`PlugIns/`、`Watch/`）；若存在同模块的 framework/extension 或 App Clip，构造点可能在那边。本轮只扫主二进制。
4. **动态验证（若真机/模拟器可达，唯一能直接指认的办法）**：在 `0x1003a16d4 makeUIView` 下断点打印 `x20` 的 0x128 字节（确认它确实是 TextReaderPageView 值），再对 `x20` 起 watchpoint / 用 lldb `watchpoint set expression` 反查写入者；同时用 `swift_getWitnessTable` 访问器 `0x1003d6ec4` 是否被调用，直接判定未证实 E（本版本是否根本不走该类型）。
5. **若要继续静态挖**：反汇编 `0x10005bce0`（`_viewListCount` 共享垫片的落地实现，`0x1000c63b0: b 0x10005bce0`）与 `0x1000c63b4`（补证2 的 `_modifyBridgedViewInputs` 见证）；这两处是本类型在 UIViewRepresentable/View 一致性里除协议扩展默认实现外唯一的非平凡入口。
