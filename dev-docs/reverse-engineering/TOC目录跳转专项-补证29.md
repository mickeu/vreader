# TOC 目录跳转专项 · 补证29（第 421 轮 c 支）

> 承接 `TOC目录跳转专项-补证28.md` §四 未证实：**U-28-A 容器名 / U-28-C 五个置-清标志小函数 / U-28-E 两个函数语义 ＋ U-28-D 一行判定**（只做点名条目）。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；全量反汇编 `/tmp/txtr/full.asm`；函数边界只用 `/tmp/txtr/r176_fstarts.json`；符号 `r368_stubmap.json` / `r358_binds.json` / `r171_fixups.pkl`。
> 纪律：共享目录只用 `file_write` / `file_edit`；扫描全程 `rg`；禁用工具（r261_dump / r197_dump2 / r214_fast / r251_typeref / r238_fields）未用。

## 一、点名条目结论

| # | 点名项 | 结论 | 闭合度 |
| --- | --- | --- | --- |
| 1 | **U-28-A** 行列表容器名 | **闭合：行列表容器 = 工程自建的泛型视图 `txt_reader.SavedMarksList<Item, Row>`，不是 SwiftUI 的 `ForEach`/`List`/`Section` 直接消费。** ① 类型：desc `0x1009da884`（flags `0x000000d1`：kind=17 Struct + 泛型），FieldDescriptor `0x100aa7a0c`，**2 个字段** `items`（mangled 串 `0x100a445e4` = `SayxG` = `Array<τ_0_0>` = `[Item]`）与 `row`（`0x100a445ea` = `q_xc`，尾字节 `c` = function type，r321_mangling.rst L748 `type ::= function-signature 'c'`）。② 一致性：`r421c_conf.py` 扫 `__swift5_proto` 命中 1 条 —— `ent=0x100ac3b30 cd=0x100989158 协议槽 bind _$s7SwiftUI4ViewMp（SwiftUI.View） flags=0x30000 nw=6`，w5 `_$s7SwiftUI4ViewP4body4BodyQzvgTq` impl = **`0x1002d3944`**。③ `0x1002d3944` 是 6 指令 tail thunk：`ldp x9,x1,[x20]; ldr x2,[x20,#0x10]; ldp x3,x4,[x0,#0x10]; ldp x5,x6,[x0,#0x20]; mov x0,x9; b 0x1002d30fc` ⇒ **`SavedMarksList.body` 实体 = `0x1002d30fc`**。④ `0x1002d30fc` 的 md/符号证据把它钉死成 `ScrollView(.vertical) { LazyVStack { ForEach(items){…} }.padding(…) }`（§2.1）。⇒ 「行 → View.body（0x1002dfdc8）→ SavedMarksList.body（0x1002d30fc：ForEach+LazyVStack+ScrollView）→ BookMarksLibraryView.body（0x1002d43c0→`_ConditionalContent`/`Group`）→ NavigationStack」整链闭合 | **闭合** |
| 2 | **U-28-C** `0x1002f3384 / 0x1002f3390 / 0x1002f33ac / 0x1002f3870 / 0x1002f387c` 五个小函数 | **闭合（体 + 全部 8 个调用点 + 语义）。** 五条体逐字（§2.2）：`0x1002f3384` = `mov w8,#1; strb w8,[x0,#0xd3]; ret`（**置** +0xd3）；`0x1002f33ac` = `strb wzr,[x0,#0xd3]; ret`（**清** +0xd3）；`0x1002f3870` = `mov w8,#1; strb w8,[x0,#0xd2]; ret`（**置** +0xd2）；`0x1002f387c` = `strb wzr,[x0,#0xd2]; ret`（**清** +0xd2）；`0x1002f3390` = `strb wzr,[x0,#0xd4]; ret`（**清** +0xd4，全镜像无置位点）。**被操作的对象 = 一个 0xd5 字节视图值**（尾布局：`+0xd0` UInt16、`+0xd2/+0xd3/+0xd4` 三个 Bool；证据 §2.2(c)）。语义：**+0xd2 = 「非空/有数据」**（非空分支写完 `{数组, content 闭包 fn, 闭包 ctx}` 三字到 +0/+8/+0x10 后置 1；空态分支清 0）；**+0xd3 = 「走的是 0x1002d5eb4 构造的那一支」**（置 1 于 0x1002d4594，清 0 于 0x1002d4d40）；**+0xd4 只被清 0 两次**（0x1002d46d8 / 0x1002d4e84，推断 = 「空态标志」默认 0）。反查读者：全镜像同型读**仅 1 条** `0x1002f8d98 ldrb w8,[x0,#0xd2]`（fn `0x1002f8d6c`），另有同型写 `0x1002f8e10 / 0x1002f8e18`（fn `0x1002f8db4`）；两函数是「索引/负索引」协议实现（`tbnz w1,#0x1f`）并以 +0xd2 作已物化缓存位 —— **但有 +0xd2 的产品代码在 SwiftUI 侧，本镜像只此一处** | **闭合（体/调用点/语义）；类型名见 U-29-A** |
| 3 | **U-28-E** `0x1002d5934` 与 `0x1000c20e0` | ① **`0x1002d5934`（0x580 B，被 `0x1002d62e8` 调）= 「行标题解析器」`func title(offset: Int, chapterTitle: String) -> String`**：调用点传 `x0 = TextAnnotation#2 startOffset`、`x1/x2 = TextAnnotation#8 chapterTitle`（String 两字）；返回 String 经 `0x1002d6584 stp x10,x8,[x22]` 直接落到 **`SavedTextRow` 偏移 0 = 字段 #0**（字符串）⇒ 它是行标题的生产者；体内 md 命中 **`txt_reader.TextBlock`**（desc `0x1009d8ecc`，`0x1002d59e0 bl 0x1000260c8`）与 **`State<[TextBlock]>`**（`0x1002d5a80`），遍历 State 的 `[TextBlock]` 数组（`ldr x25,[x20,#0x10]` = count），用 `_$ss27_stringCompareWithSmolCheck…`（`0x1002d5d8c`）比较小串常量 **`"chapter"`**（`0x68637061746572`）与 **`"autoBlock"`**（`0x7561…6b`），经 VWT 槽（`ldr x19,[x23,#0x38]` / `ldr x8,[x23,#0x30]` → `blr`）做值拷贝。② **`0x1000c20e0`（0x10 B，被 `0x1002d6628` 调）= 守卫式 retain 助手**：`cbz x0, 0x1000c20ec; mov x0,x1; b _swift_retain; ret` ⇒ **`if (x0 != 0) swift_retain(x1)`**（x0 = 判别/持有者，x1 = 要 retain 的对象或闭包上下文）；调用点 `x0 = x20, x1 = x19` = 行构造器把「非空才 retain」的一步收尾 | **闭合（语义级）；"chapter"/"autoBlock" 两常量的逐分支走法留 U-29-C** |
| 4 | **U-28-D** `SavedTextRow` 运行期 FOV | **一行判定：不做，留 lldb**（desc `0x1009da85c` flags `0x00010051`，mi=1 ⇒ FOV 由运行期完成函数填，静态 md `0x100b79cb0` 只是占位；与补证27 U-27-C / 补证28 U-27-C 口径一致，本轮不投入） | — |

## 二、逐条证据

### 2.1 U-28-A：容器 = `txt_reader.SavedMarksList<Item, Row>`（脚本：`r421c_typeref2.py` / `r421c_mds2.py` / `r421c_mds.py` / `r421c_conf.py` / `r408a_fn.py`）

**(a) 类型与字段（静态）**

```
desc 0x1009da884  flags=0x000000d1 kind=17(Struct) generic=True  fullname=txt_reader.SavedMarksList
  FieldDescriptor 0x100aa7a0c: Kind=0(Struct)  FieldRecordSize=0x0c  NumFields=2
  [0] rec 0x100aa7a1c  name='items'  MangledTypeName -> 0x100a445e4  bytes 53 61 79 78 47 = "SayxG"
  [1] rec 0x100aa7a28  name='row'    MangledTypeName -> 0x100a445ea  bytes 71 5f 78 63       = "q_xc"
```
- `SayxG` = `Sa`(Swift.Array) + `y`(泛型实参开始) + `x`(泛型参数 0) + `G`(结束) ⇒ `[Item]`。
- `q_xc` 末字节 `c`：`r321_mangling.rst` L748 `type ::= function-signature 'c'  // function type (escaping)`，L796 `function-signature ::= result-type params-type` ⇒ **`row` 是函数类型**（`(Item) -> Row` 的闭包，16 B 两字）。
- **没有任何 `ForEach`/`List`/`Section` 类型出现在 SavedMarksList 的字段里** ⇒ 它是手写的「数据 + 行构造函数」容器（课程里常称 mini-ForEach）。

**(b) 一致性 + body 指针**

```
$ python3 r421c_conf.py 0x1009da884 0x1009da85c
==== desc 0x1009da884
#0  ent=0x100ac3b30 cd=0x100989158  proto=bind _$s7SwiftUI4ViewMp  flags=0x30000 nw=6
==== desc 0x1009da85c
#0  ent=0x100ac3b28 cd=0x1009890b8  proto=bind _$s7SwiftUI4ViewMp  flags=0x30000 nw=6   （补证28 已定：SavedTextRow:View）
```
`r418b_e_conf.py 0x100989158` 给出 SavedMarksList 的 6 条 resilient witness，其中
`w5 req 0x100b2c5b9 bin d _$s7SwiftUI4ViewP4body4BodyQzvgTq | impl 0x1002d3944`。

**(c) body thunk → body 实体**

```
1002d3944:  ldp x9, x1, [x20]          ; x9 = items 数组(第一字), x1 = row.fn
1002d3948:  ldr x2, [x20, #0x10]       ; x2 = row.ctx（闭包上下文）
1002d394c:  ldp x3, x4, [x0, #0x10]    ; x3/x4 = 类型元数据（Item/Row）
1002d3950:  ldp x5, x6, [x0, #0x20]
1002d3954:  mov x0, x9
1002d3958:  b 0x1002d30fc              ; ★ body 实体
```
（字段序与 (a) 完全对上：`items@+0`、`row.fn@+8`、`row.ctx@+0x10`，即 `SavedMarksList` 的 3 个字。）

**(d) body 实体 `0x1002d30fc`（`r408a_fn.py 0x1002d30fc 0x1002d3340` → `r421c_sml_body2.txt`）逐条：**

| 地址 | 指令 | 解释 |
| --- | --- | --- |
| `1002d3140` | `bl 0x100974fd8` | `_$sSaMa`（`Array` 元数据访问器，x0=0xff, x1=Item md） |
| `1002d314c` / `1002d3154` | `GOT 0x100b1d158 _$ss12IdentifiableTL` / `GOT 0x100b1c4d8 _$s2IDs12IdentifiablePTl` | 取协议 `Identifiable` |
| `1002d3168` | `bl 0x100976e38` `_swift_getAssociatedTypeWitness` | 取 **`Item.ID`**（Identifiable 关联类型） |
| `1002d317c` | `bl 0x100976f64` x0=`GOT 0x100b1cb68 _$sSayxGSksMc` | `[Item]` 的 `Sequence`（`Sks`）一致性 |
| `1002d319c` | `bl 0x100976e2c` `_swift_getAssociatedConformanceWitness` x4=`GOT 0x100b1d140 _$ss12IdentifiableP2IDAB_SHTn` | `ID: Hashable` |
| **`1002d31b4`** | **`bl 0x100974270` = `_$s7SwiftUI7ForEachVMa`** | **`ForEach<[Item], Item.ID, Content>` 元数据** |
| `1002d31d0` | `bl 0x100976f64` x0=`GOT 0x100b1c230 _$s7SwiftUI7ForEachVyxq_q0_GAA4ViewA2aER0_rlMc` | `ForEach: View` 一致性 |
| **`1002d31e0`** | **`bl 0x100972e24` = `_$s7SwiftUI10LazyVStackVMa`** | **`LazyVStack<Content>` 元数据** |
| `1002d31f8` | `bl 0x100973214` x2=`GOT 0x100b1ae58 _$s7SwiftUI14_PaddingLayoutVN` | `ModifiedContent<LazyVStack<…>, _PaddingLayout>`（`.padding(…)`） |
| `1002d322c` / `1002d320c` | `_swift_getWitnessTable`（`LazyVStack: View` / `ModifiedContent: View`） | 一致性 |
| **`1002d3240`** | **`bl 0x100972e48` = `_$s7SwiftUI10ScrollViewVMa`** | **`ScrollView<Content>` 元数据** |
| `1002d32a8` | `bl 0x100973994` = `_$s7SwiftUI4AxisO3SetV8verticalAEvgZ` | `Axis.Set.vertical` |
| `1002d32c4` | `bl 0x10034c728`（x1=`0x1002fa288` 函数、x2=`x29-0xe0` 上下文、x8=`x21` sret） | ScrollView 视图体的局部构造（工程内联/轮廓化函数） |
| `1002d32ec` / `1002d3310` | `bl 0x1000c67e4`（x0/x1/x2 = 值、md、VWT） | 值拷贝（initializeWithCopy） |
| `1002d32fc` / `1002d331c` | `blr x20`（`ldr x20,[x25,#0x8]`，x25 = VWT） | VWT 槽调用 |

**⇒ `SavedMarksList.body` 的视图表达式 = `ScrollView(.vertical) { LazyVStack { ForEach(items) { row($0) } }.padding(...) }`**（层级：ScrollView → ModifiedContent<LazyVStack, _PaddingLayout>；LazyVStack 的唯一内容 = ForEach；ForEach 的 Data = `[Item]`、ID = `Item.ID`（Identifiable）、Content = `row` 闭包产出）。
⇒ **U-28-A 定案**：补证28 在 `0x1002d43c0` 里找不到 `0x100974258/0x100974264`（ForEach 两个 ctor）的原因，是 **ForEach 不在 `BookMarksLibraryView.body` 里，而在 `SavedMarksList.body`（0x1002d30fc）里**；那一层用的是 `ForEach.Ma`（`0x100974270`）+ 内联字段写入，**不需要 ctor stub**。补证28 的「尺寸 ≥0xd8 B，远超 ForEach」这条负证据同时被 §2.2(c) 更正（那 0xd5 B 值不是 ForEach，是另一个带尾巴 3 个 Bool 的视图值）。

**(e) `0x1002d43c0`（BookMarksLibraryView.body）里两条 md 解析的精确类型名（`r421c_mds.py`＋`r421c_typeref2.py`）**

| bl 0x1000260c8 @ | x1 typeref 字段 | 解出的**完整类型**（mangled 串逐字节解） |
| --- | --- | --- |
| `0x1002d4454` | `0x10097bf40` | `State<txt_reader.ReaderMarkTab>`（sym02 → slot `0x100b1c068` bind `_$s7SwiftUI5StateVMn`；实参 desc `0x1009da650` = `ReaderMarkTab`，枚举 3 case：`bookmarks / highlights / notes`） |
| `0x1002d4624` | `0x100988da8` | `_ConditionalContent<SavedMarksEmptyState, SavedMarksList<Bookmark, SavedTextRow>>`（`0x100a444fe`） |
| `0x1002d4634` | `0x100988da0` | `Group<…>`（`0x100a444d8`，3 个泛型实参，其一为上面的 `_ConditionalContent`） |
| `0x1002d4760` | `0x100988d98` | `_ConditionalContent<…>`（`0x100a4449e`） |
| `0x1002d493c` / `0x1002d4ca4` | `0x100988db0`（记录 `{rel=0xbb86c, len=17}` → 串 `0x100a4451c`） | **`SavedMarksList<Bookmark, SavedTextRow>`**（串字节 `01 67 63 f9 ff 79 02 95 3e 0d 00 01 34 63 f9 ff 47`：sym01→`SavedMarksList` desc、`79`=`y`、sym02 → slot `0x100b183b8` rebase `0x1009d91a8` = **`Bookmark`**、sym01 → `0x1009da85c` = `SavedTextRow`、`47`=`G`） |
| `0x1002d4dc8` | `0x100988da8`（→ 串 `0x100a444fe`, 29 B） | 同上 `_ConditionalContent<SavedMarksEmptyState, SavedMarksList<Bookmark, SavedTextRow>>` |
| `0x1002d4de0` | `0x100988da0`（→ 串 `0x100a444d8`, 36 B） | `Group<…>`（首实参为 `_ConditionalContent<SavedMarksEmptyState, SavedMarksList<Bookmark, SavedTextRow>>`） |
| `0x1002d4f08` | `0x100988d98`（→ 串 `0x100a4449e`, 56 B） | `Group<…>` / `_ConditionalContent<…>` 组合串（与 `0x100a444d8` 同前缀，尾部多 `AE GGGG`） |
| `0x1002d60e0`（∈ fn `0x1002d5eb4`） | `0x100988dc0`（→ 串 `0x100a4454c`, 17 B） | **`SavedMarksList<TextAnnotation, SavedTextRow>`**（sym02 → slot `0x100b180e0` rebase `0x1009d8e54` = **`TextAnnotation`**、sym01 → `SavedTextRow`） |

（**注（防串号）**：`0x100988db0` 与 `0x100988dc0` 两个 typeref 记录**只差 0x10 字节**，但实参不同 —— `db0` 解出 `SavedMarksList<Bookmark, SavedTextRow>`（Bookmarks 支，`0x1002d43c0` 用），`dc0` 解出 `SavedMarksList<TextAnnotation, SavedTextRow>`（高亮/笔记支，`0x1002d5eb4` 用）。取用时必须按 x1 字段地址区分；slot `0x100b183b8`(Bookmark) 与 `0x100b180e0`(TextAnnotation) 也不要互抄。）

**(f) 相关类型的登记（本轮新增，均可直接引用）**

| 类型 | desc | flags | 字段（FieldDescriptor） | View 一致性 cd |
| --- | --- | --- | --- | --- |
| `txt_reader.SavedMarksList<Item, Row>` | `0x1009da884` | `0xd1`（泛型 Struct） | `items: [Item]`、`row: (Item)->Row` | `0x100989158` |
| `txt_reader.SavedMarksEmptyState` | `0x1009da8cc` | `0x51`（非泛型 Struct） | `text: String`、`settings: ?`（md `0x100a5d040`） | `0x100989108` |
| `txt_reader.SavedMarksPage<…>` | `0x1009da8e8` | `0xd1`（泛型 Struct） | `title`/`settings`/`_selection`/`backIdentifier`/`onBack`/`content`/`_dismiss`（7 个；`onBack` 串 `yycSg` = `(() -> ())?`、`content` 串 `xyc` = 函数） | `0x100988f18` |
| `txt_reader.Bookmark` | `0x1009d91a8` | `0x00010051` | 见 `r412c_desc` 输出（`id/bookId/…`） | — |
| `txt_reader.TextBlock` | `0x1009d8ecc` | `0x00010051` | — | — |
| `txt_reader.ReaderMarkTab` | `0x1009da650` | `0x52`（Enum） | `bookmarks` / `highlights` / `notes` | — |

### 2.2 U-28-C：五个小函数（脚本：`r408a_fn.py 0x1002f3360 0x1002f33d0`、`r408a_fn.py 0x1002f3840 0x1002f38a0`、`r421c_fn_2d43c0.txt`、`r421c_fn_2d5eb4.txt`）

**(a) 体（逐字节）**

```
1002f3384:  mov  w8, #0x1
1002f3388:  strb w8, [x0, #0xd3]      ; 置位 +0xd3
1002f338c:  ret

1002f3390:  strb wzr, [x0, #0xd4]     ; 清 +0xd4
1002f3394:  ret

1002f33ac:  strb wzr, [x0, #0xd3]     ; 清 +0xd3
1002f33b0:  ret

1002f3870:  mov  w8, #0x1
1002f3874:  strb w8, [x0, #0xd2]      ; 置位 +0xd2
1002f3878:  ret

1002f387c:  strb wzr, [x0, #0xd2]     ; 清 +0xd2
1002f3880:  ret
```
（`0x1002f3398` 是 `partial-apply thunk`（`x1=0x1002f11fc Ma, x2=0x1002d5418`），`0x1002f385c` 同型（`x2=0x1002d618c`）—— 补证28 已注；本轮的五个 setter 与它们**紧邻排放**，是同一批「视图值标志位」setter，不是一行内联，故 r176 把它们各算一个函数。）

**(b) 全部调用点（`rg 'bl 0x1002f3384|…' full.asm` → 8 条）**

| 调用点 | 函数 | x0 指向 | 语义 |
| --- | --- | --- | --- |
| `0x1002d4594` → `0x1002f3384` | `0x1002d43c0` | `add x0,x19,#0x1c0` | 置 +0xd3 |
| `0x1002d46d8` → `0x1002f3390` | `0x1002d43c0` | `add x0,x19,#0x450` | 清 +0xd4 |
| `0x1002d4d40` → `0x1002f33ac` | `0x1002d43c0` | `add x0,x19,#0x1c0` | 清 +0xd3 |
| `0x1002d4e84` → `0x1002f3390` | `0x1002d43c0` | `add x0,x19,#0x450` | 清 +0xd4 |
| `0x1002d48a8` → `0x1002f3870` | `0x1002d43c0` | `add x0,x19,#0x530` | 置 +0xd2 |
| `0x1002d4c08` → `0x1002f387c` | `0x1002d43c0` | `add x0,x19,#0x530` | 清 +0xd2 |
| `0x1002d5f8c` → `0x1002f3870` | `0x1002d5eb4` | `add x0,x19,#0x1b0` | 置 +0xd2 |
| `0x1002d6068` → `0x1002f387c` | `0x1002d5eb4` | `add x0,x19,#0x1b0` | 清 +0xd2 |

**(c) 被操作对象 = 0xd5 B 视图值（尾部 +0xd0 UInt16 + 三 Bool）—— 三条独立证据**

1. 尾部写：`0x1002d4be4 ldrh w9,[x8,#0xc0]` → `0x1002d4be8 strh w9,[x19,#0x360]`；`0x1002d4bec ldrh w8,[x8,#0xc0]` → **`0x1002d4bf0 strh w8,[x19,#0x600]`**（`0x600 = 0x530 + 0xd0`）。
2. 尾 4/8 字节搬运：`0x1002d48c8 ldur w8,[x27,#0xcf]` / `0x1002d48d0 stur w8,[x28,#0xcf]`（`x27 = x19+0x530`、`x28 = x19+0x450`，偏移差 `0xe0`）；同型 `0x1002d4504/450c`、`0x1002d455c/4564`、`0x1002d4a20/4a28`、`0x1002d4c24/4c2c`、`0x1002d4d08/4d10`、`0x1002d5fa4/5fac`、`0x1002d6080/6088`、`0x1002d613c/6140`；另有 8 字节变体 `0x1002d46f4 ldur x8,[x8,#0xcd] / 0x1002d46fc stur x8,[x26,#0xcd]`（`0xcd..0xd5`）。⇒ **末字节 = 0xd4，尺寸 0xd5（stride 0xd8）**。
3. 同布局的协议实现：`0x1002f8db4` 里 `0x1002f8dfc stur q0,[x0,#0x8] … 0x1002f8e00 strh wzr,[x0,#0xd0]` / `0x1002f8e10 strb w8,[x0,#0xd2]` / `0x1002f8e18 strb wzr,[x0,#0xd2]` —— 与上面的尾布局逐字节一致。

**(d) 三条标志的读写语义（由分支上下文读出）**

- **+0xd2 = 「有数据 / 物化完成」**。`0x1002d4890..0x1002d48a8`（`r421c_2d4800.txt`）：
  ```
  1002d4890: adrp x8,0x1002f3000 ; add x8,x8,#0x398   ; x8 = 0x1002f3398（partial-apply thunk：x1=BookMarksLibraryView.Ma, x2=0x1002d5418 行构造器）
  1002d4898: str  x26, [x19, #0x530]    ; ① 数组（0x100164da4 的返回值，0x1002d4840 ldr x26,[x19,#0x2a0]）
  1002d489c: str  x8,  [x19, #0x538]    ; ② content 闭包 fn
  1002d48a0: str  x21, [x19, #0x540]    ; ③ 闭包 ctx（0x100976ca0 _swift_allocObject 的盒子）
  1002d48a4: add  x0, x19, #0x530
  1002d48a8: bl   0x1002f3870           ; ★ 置 +0xd2 = 1
  ```
  同一函数的另一支 `0x1002d4c00-0x1002d4c08` 先 `str x1,[x19,#0x538]`、`add x0,x19,#0x530`，然后 **清 +0xd2 = 0**（空态支）。`0x1002d5eb4` 内同型：非空支 `0x1002d5f88-0x1002d5f8c` 置 1，另一支 `0x1002d6064-0x1002d6068` 清 0。
  ⇒ **+0xd2 就是「这个容器值拿到了数据」的位**（置 = 非空，清 = 空态）。
- **+0xd3**：`0x1002d4590-0x1002d4594` 置 1 的位置，恰好紧跟「把 `0x1002d5eb4` 的返回值（0xd5 B）拷进 `x19+0x1c0`」之后；`0x1002d4d3c-0x1002d4d40` 清 0 的位置，紧跟「把 `_ConditionalContent.init` 结果拷进 `x19+0x1c0`」之后 ⇒ **标记这一份副本来自哪一条构造路径**（推断，依据是两处相邻写入的语义）。
- **+0xd4**：只出现两次清 0（`0x1002d46d8`：`_ConditionalContent.init` 结果拷入 `x19+0x450` 之后；`0x1002d4e84`：同型第二处），**全镜像无置位点** ⇒ 默认恒 0 / 「空态标志」语义（推断）。

**(e) 反查「谁读 +0xd2/+0xd3/+0xd4」**

全镜像 `ldrb/ldur [x?, #0xd2|#0xd3|#0xd4]` 共 43 个函数（噪声：不同结构体的同名偏移）。**与本 0xd5 B 尾布局（`+0xd0` UInt16、`+0xd2/d3/d4` Bool）同型**的只命中一处：

```
1002f8d6c:  cbz  w1, 0x1002f8d8c
1002f8d70:  tbnz w1, #0x1f, 0x1002f8d98
1002f8d74:  ldr  x8, [x0, #0x8]
1002f8d78:  mov  w9, #-0x1
1002f8d7c:  cmp  x8, x9
1002f8d80:  csel x8, x8, x9, lo
1002f8d84:  add  w0, w8, #0x1
1002f8d88:  ret
1002f8d98:  ldrb w8, [x0, #0xd2]      ; ★ 唯一读者
1002f8d9c:  cbz  w8, 0x1002f8d74
1002f8da0:  ldr  w8, [x0]
1002f8da4:  mov  w9, #0x7fffffff
1002f8da8:  add  w8, w8, w9
1002f8dac:  add  w0, w8, #0x1
1002f8db0:  ret
```
配套 `0x1002f8db4`（同型写）：`tbnz w1,#0x1f → 清 [x0+0x8..0xd0] 全零、strh wzr,[x0,#0xd0]、str x8,[x0]`，`w2<0` 时 `strb w8(=1),[x0,#0xd2]`，否则 `strb wzr,[x0,#0xd2]`。
⇒ 这两个函数是**负索引归一化 / index 计算**（`w1/w2` 带符号，`tbnz … #0x1f` = 负数分支；`0x1002f8db4` 先把 0xd0+ 的尾部清干净），**+0xd2 在那里是「已归一化（缓存有效）」位**，与 §(d) 的「非空位」是同一字节在两种使用场景下的读写。
⇒ 「谁在读本 §(c) 那个 0xd5 B 视图值的 +0xd2/+0xd3/+0xd4」：**本镜像内无读者**（这些位随值交给 SwiftUI 的 `_ConditionalContent`/`Group` 消费侧，代码在 SwiftUI 框架内）。
**注意（不要把巧合当结论）**：`0x1002f8d6c` / `0x1002f8db4` 的尾布局与 §(c) 完全同型（`strh …,[x0,#0xd0]` + `+0xd2` Bool），但**「是不是同一个类型」本轮未证实**：两者在 `r171_fixups.rev` 的落点是 witness-table 槽 `0x100b2c2d0` / `0x100b2c2d8`，该表所属 conformance 未定（邻域 `0x100b2c238` 的 desc 指针指向 `0x1009da810` = `txt_reader.ReviewOutsideTapBridge`（字段 `isEnabled`/`onTapOutside`），`0x100b2c310` 指向 `0x1009da8cc` = `SavedMarksEmptyState`，都是泛型 witness-table pattern 记录，与本表的归属关系尚未解出）⇒ 归入 U-29-A。

### 2.3 U-28-E：`0x1002d5934` 与 `0x1000c20e0`

**(a) `0x1002d5934`（0x580 B，fn 边界 `0x1002d5934..0x1002d5eb4`，`r421c_fn_2d5934.txt`）**

调用点（`0x1002d618c` 函数内，补证28 §2.2 已定 x25 = `TextAnnotation` md）：

```
1002d62d0:  ldrsw x8, [x25, #0x18]     ; TextAnnotation#2 startOffset（FOV 槽）
1002d62d4:  ldr   x0, [x28, x8]        ; x0 = 起始偏移（Int）
1002d62d8:  ldrsw x8, [x25, #0x30]     ; TextAnnotation#8 chapterTitle（String）
1002d62dc:  add   x8, x28, x8
1002d62e0:  ldp   x1, x2, [x8]         ; x1/x2 = chapterTitle 两字
1002d62e8:  bl    0x1002d5934           ; ★ 本条目
1002d62f0:  stp   x1, x0, [x29, #-0x98] ; 返回 String 暂存
…
1002d6580:  ldp   x8, x10, [x29, #-0x98]
1002d6584:  stp   x10, x8, [x22]        ; ★ 落到 SavedTextRow 偏移 0（字段 #0）
```

体内要点（`r421c_fn_2d5934.txt` + `r421c_mds.py`）：

| 地址 | 指令 | 解释 |
| --- | --- | --- |
| `1002d5960` | `bl 0x1001bdce0`（x0=0） | 取某类型 md（`x23 = [x0-8]` = 其 VWT，`ldr x8,[x23,#0x40]` = size） |
| `1002d59e0` | `bl 0x1000260c8`（x1=`0x100984ad0`） | md = **`txt_reader.TextBlock`**（desc `0x1009d8ecc`） |
| `1002d5a58` | `bl 0x1002f11fc` | `BookMarksLibraryView.Ma` → `ldrsw x8,[x0,#0x34]`（FOV 槽 `0x34` = 字段索引 9）→ `ldp x9,x8,[x8]` |
| `1002d5a80` | `bl 0x1000260c8`（x1=`0x100988d78`） | md = **`State<[TextBlock]>`**（typeref 串 `0x100a4105c`） |
| `1002d5a90` / `1002d5bb8` | `bl 0x1009740e4` = `_$s7SwiftUI5StateV12wrappedValuexvg` | 读两次 `wrappedValue`（数组） |
| `1002d5a98` / `1002d5bc0` | `ldr x25,[x20,#0x10]` | 数组 count（`[x20]` = data，`+8` 容量/…，`+0x10` = count） |
| `1002d5ae4` | `ldr x8,[x23,#0x48]; madd x0,x8,x26,x21` | `元素地址 = 基址 + stride*索引`（`stride = [VWT+0x48]`） |
| `1002d5af4` / `1002d5c04` | `bl 0x100029670`（x0=元素、x1=目标、x2=元数据） | 值拷贝（initializeWithCopy 型助手） |
| `1002d5b50` / `1002d5b78` / `1002d5ba0` | `blr x19`（`ldr x19,[x23,#0x38]`） | VWT 槽调用（destroy 型） |
| `1002d5c64` / `1002d5c7c` / `1002d5cd0` | `blr x22` / `blr x8`（`ldr x22,[x23,#0x38]`、`ldr x8,[x23,#0x30]`） | VWT 槽调用 |
| **`1002d5d8c`** | `bl 0x100975ea8` = `_$ss27_stringCompareWithSmolCheck__9expectingSbs11_StringGutsV_ADs01_G16ComparisonResultOtF` | 与**小串常量**比较：`x0/x1 = 0x68637061746572 / 0xe700000000000000` = **`"chapter"`**（7 字节，count<<1=0xe）；`x2/x3 = 0x7561·0x6f74·0x6c42·0x636f·0x6b` = **`"autoBlock"`**（9 字节） |
| `1002d5da4` | `bl 0x1001ae56c` | 返回 String 构造/转换助手 |
| `1002d5df8` | `bl 0x10019c810` | 另一处 String 构造（带 5 个参数，补证28 里 `0x1002d44c0` 也是它） |
| `1002d5e1c-1002d5e40` | `mov x0,x19; mov x1,x20; … ret` | 返回 **String**（x0/x1 两字） |

⇒ **语义定案**：`0x1002d5934(offset: Int, chapterTitle: String) -> String` —— 用 `BookMarksLibraryView` 里那个 `State<[TextBlock]>`（书籍正文分块表）按 offset 找块，对比常量 `"chapter"` / `"autoBlock"`（两种块/标记来源），产出一段 title 字符串，**最终成为 `SavedTextRow` 的第 0 个字段（标题）**。这与「TOC 目录跳转」链的关系：行标题由此函数从 TextBlock 表实时解析，而不是直接照抄 `TextAnnotation.chapterTitle`。

**(b) `0x1000c20e0`（0x10 B，fn 边界 `0x1000c20e0..0x1000c20f0`）**

```
1000c20e0:  cbz  x0, 0x1000c20ec      ; x0 == 0 → 直接返回
1000c20e4:  mov  x0, x1
1000c20e8:  b    0x100977048          ; = _swift_retain（尾调用）
1000c20ec:  ret
```
⇒ **`if (x0 != 0) swift_retain(x1);`**（守卫式 retain 助手；`x0` = 判空对象/标志槽，`x1` = 被 retain 的闭包上下文或对象指针）。
调用点：`0x1002d6628 bl 0x1000c20e0`（`0x1002d618c` 行构造器收尾；`0x1002d6620 mov x0,x20`，`x1 = x19`）—— 即「若有值则 retain 一次」，是 Swift SIL 里 `optional`/`if let` 收尾的 retain 调用，**不是业务语义函数**。
（同类形状的全镜像引用：`rg 'bl\s+0x1000c20e0' full.asm` — 本轮只核对点名这一处，不扩散统计。）

## 三、更正

| # | 旧说法（来源） | 本轮实测 | 依据 |
| --- | --- | --- | --- |
| C-29-1 | 补证28 §2.3(d) / U-28-A：「`[x19+0x530]` 起步的视图值 ≥0xd8 B（用到偏移 0xcf），远超 ForEach」 | **更正**：那不是「大视图值」，而是 **0xd5 B** 的值；`0xcf` 只是尾部 4 字节/8 字节拷贝（`ldur w8,[x?,#0xcf]`、`ldur x8,[x?,#0xcd]`）。尾布局 = `+0xd0` UInt16 + `+0xd2/+0xd3/+0xd4` 三个 Bool（`0x1002d4bf0 strh w8,[x19,#0x600]` = `0x530+0xd0`；`0x1002f8e00 strh wzr,[x0,#0xd0]` 同型） | §2.2(c) |
| C-29-2 | 补证28 U-28-A：「容器名 = 未证实」 | **闭合**：容器 = 自建泛型视图 `txt_reader.SavedMarksList<Item, Row>`（desc `0x1009da884`，body `0x1002d3944`→`0x1002d30fc`，体内 = `ScrollView(.vertical){ LazyVStack{ ForEach(items){row($0)} }.padding() }`）。补证28 的「`0x1002d43c0` 里没有 ForEach ctor bl」负证据**失效原因**已在 §2.1(d) 说明（ForEach 不在那一层） | §2.1 |
| C-29-3 | 补证28 §2.3(b) 把 `0x1002d43c0` 的两处 md 解析笼统记为「`_ConditionalContent` / `Group`」 | **补全**：`0x100988db0` 与 `0x100988d98/da8/da0` 是**四组不同的具体特化**（见 §2.1(e) 表）：`SavedMarksList<Bookmark, SavedTextRow>`、`SavedMarksList<TextAnnotation, SavedTextRow>`、`_ConditionalContent<SavedMarksEmptyState, SavedMarksList<Bookmark, SavedTextRow>>`、`Group<…>` | §2.1(e) |
| C-29-4 | 补证27/28 「`0x1002d5934`（被 0x1002d62e8 调）未展开」 | **已展开**：见 §2.3(a)（行标题解析器，返回 String → `SavedTextRow` 字段 #0） | §2.3(a) |

## 四、未证实

| 编号 | 项 | 现状 | 下一步（可执行） |
| --- | --- | --- | --- |
| **U-29-A** | 那个 **0xd5 B 值（尾 `+0xd0` UInt16 + `+0xd2/d3/d4` Bool）的类型名** | 未定性。硬负证据：`r421c_boolscan.py` 扫 `__swift5_types/__swift5_types2` 全表，**0 个类型**的非弹性 FOV 同时含 `0xd2/0xd3/0xd4` ⇒ 不是工程内非泛型 struct；另：`0x1002d43c0` 的 md 解析里也没出现与它对应的类型名（只有 `SavedMarksList`/`_ConditionalContent`/`Group`/`State<ReaderMarkTab>`）。**已排除的线索**：`0x1002f8d6c`/`0x1002f8db4` 的 witness 槽 = `0x100b2c2d0`/`0x100b2c2d8`（`r171_fixups.rev`），该表邻域 `0x100b2c238→desc 0x1009da810 = txt_reader.ReviewOutsideTapBridge`、`0x100b2c310→desc 0x1009da8cc = SavedMarksEmptyState`（均为 generic witness-table pattern 记录），但本表所属 conformance 未解出 | ① 以 `0x100b2c2a0`（表首，被 `0x100b2c300` 自指）为基址扫 `__swift5_proto` 找 `(cd+8)+s32(cd+8)` 落在 `0x100b2c2ax` 附近的一致性描述符 → 取其 `TypeRef` 得类型名；② 或用 lldb 在 `0x1002d48a8` 打断，`p *(uintptr_t*)(x0-8)` 看 x0 的 md 类型名 |
| **U-29-B** | `+0xd3` / `+0xd4` 的确切业务语义（§2.2(d) 的两条为推断） | 未证实（本章只给出「置/清发生在哪条构造路径之后」的事实） | 同上，先定 U-29-A 的类型，再对照该类型在 SwiftUI 的消费侧；或在 lldb 监视 `x19+0x1c0+0xd3` / `+0xd4` 被谁读 |
| **U-29-C** | `0x1002d5934` 内 `"chapter"` / `"autoBlock"` 两常量的**逐分支走法**（哪条分支产 title、哪条产 identifier） | 未走完（只到「比较点 + 后续 String 构造调用」） | `r408a_fn.py 0x1002d5d20 0x1002d5e20` 精读，标出 `tbz w19,#0x0` 后两条分支的目标寄存器与 `SavedTextRow` 字段 |
| **U-29-D-U28D** | `SavedTextRow` 运行期 FOV 11 槽全表（= 旧 **U-28-D**） | 未证实（resilient `mi=1`），延续 lldb 域 | lldb 打印 md `0x100b79cb0` 的 `[md+0x10..md+0x3c]` |
| 旧项 | U-28-B（两处 `sturb` 的来源级原因）、U-23-B（`Environment<DismissAction>.Content` size/stride）、U-26-B（EbookReaderView 运行期 FOV） | 本轮未触碰，原样挂起 | 见补证26/27/28 §四 |

## 五、本轮新脚本与产物（前缀 `r421c_`，全部在 `/tmp/txtr/`）

| 文件 | 用途 | 用法 |
| --- | --- | --- |
| `r421c_typeref2.py` | **U-28-A**：解 `bl 0x1000260c8`（= `swift_getTypeByMangledNameInContext2`，见 `0x1000260c8` stub 体：`ldr x9,[x1]; asr x8,x9,#32; add x0,x1,w9,sxtw`）的 x1 字段；`r171_fixups.pkl` 查 sym02 槽的 bind/rebase → 打类型名+flags | `python3 r421c_typeref2.py 0x100988db0 0x100988d98` |
| `r421c_mds2.py` | 解「{i32 rel, u32 len}」= mangled 串地址+长度 的轻量版 | `python3 r421c_mds2.py 0x100988db0` |
| `r421c_mds.py` | 扫 `r408a_fn.py` 的注解 dump，模拟 x0/x1 寄存器取值，逐条打印 `bl 0x1000260c8` 的 (x0 缓存槽, x1 typeref) + 解出的类型名 | `python3 r421c_mds.py r421c_fn_2d43c0.txt` |
| `r421c_conf.py` | 扫 `__swift5_proto` 找 TypeRef 命中给定 desc 的协议一致性（打 cd / Protocol 槽 bind 符号 / flags / nw） —— 本轮用来定 `SavedMarksList: SwiftUI.View`、`SavedMarksEmptyState: View`、`SavedMarksPage: View` | `python3 r421c_conf.py 0x1009da884` |
| `r421c_boolscan.py` | **U-28-C 反查**：扫 `__swift5_types(+2)` 全部描述符，找非弹性 FOV 同时含 `0xd2/0xd3/0xd4` 的工程类型（结果：0 命中，作为硬负证据） | `python3 r421c_boolscan.py` |
| `r421c_fn_2d43c0.txt` | `r408a_fn.py 0x1002d43c0 0x1002d502c` 全量注解 dump（795 行；含 8 个 setter 调用中 6 个、`_ConditionalContent.init`、md 解析点） | 见左 |
| `r421c_fn_2d5eb4.txt` | `r408a_fn.py 0x1002d5eb4 0x1002d618c`（182 行；另 2 个 setter 调用 + `_ConditionalContent.init`） | 见左 |
| `r421c_fn_2d5934.txt` | `r408a_fn.py 0x1002d5934 0x1002d5eb4`（352 行；**U-28-E**） | 见左 |
| `r421c_sml_body.txt` | `r408a_fn.py 0x1002d3944 0x1002d3c20`（183 行；`SavedMarksList.body` thunk 段） | 见左 |
| `r421c_sml_body2.txt` | `r408a_fn.py 0x1002d30fc 0x1002d3340`（145 行；`SavedMarksList.body` 实体：ForEach/LazyVStack/ScrollView） | 见左 |
| `r421c_2d4800.txt` | `r408a_fn.py 0x1002d4800 0x1002d4930`（76 行；非空路径写 {数组, 闭包, ctx} 三字 + 置 +0xd2） | 见左 |

**只读复用未改动的工具/索引**：`r176_fstarts.json`、`r368_stubmap.json`、`r171_fixups.pkl`、`r412c_desc.py`、`r412c_typeref.py`、`r408a_fn.py`、`r418b_e_conf.py`、`r321_mangling.rst`。

（本轮脚本清单结束）
