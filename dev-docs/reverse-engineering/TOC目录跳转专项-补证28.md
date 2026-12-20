# TOC 目录跳转专项 · 补证28（第 418 轮 b 支）

> 承接 `TOC目录跳转专项-补证27.md` §四 未证实：**U-27-B / U-27-D / U-27-E / U-27-F ＋ U-27-C 一行判定**（只做这五条）。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；全量反汇编 `/tmp/txtr/full.asm`；函数边界只用 `/tmp/txtr/r176_fstarts.json`；符号 `r368_stubmap.json` / `r358_binds.json` / `r171_fixups.pkl` / `r313_mdacc.json`。
> 纪律：共享目录只用 `file_write` / `file_edit`；扫描全程 `rg`；禁用工具（r261_dump / r197_dump2 / r214_fast / r251_typeref / r238_fields）未用。

## 一、点名条目结论

| # | 点名项 | 结论 | 闭合度 |
| --- | --- | --- | --- |
| 1 | **U-27-B** `0x100038dcc sturb w9,[x29,#-0x38]` 的基址归属 | **落在「无主的栈空隙」，不属于任何命名对象**。函数 `0x100038d30`（0x180 帧，`x29 = sp+0x170`）里：`x29-0x38 = sp+0x138`；同一函数内被写过的对象只有三块 —— `sp+0x00..0x60`（`State.wrappedValue.getter` 的 sret = `EbookReadingState`，0x60 B）、`sp+0x60..0xc8`（`State<EbookReadingState>` 副本 0x68 B）、`sp+0xd0..0x130`（`EbookReadingState` 副本 0x60 B，6 条 `stp q` 搬运），以及 `0x100038dd0` 起在 `sp+0x60` 造的 `EbookLocation`（占 `sp+0x60..sp+0xa1`，size 0x41）。`sp+0x138` 既不在 `EbookLocation`（差 0x78 B 之外）也不在 `EbookReadingState` 副本（其末尾是 `sp+0x130`）里 —— 它落在 `sp+0x130..sp+0x140` 这段 **0x10 B 无人写读的空隙**（紧挨 `sp+0x140` 的 d9/d8 溢出区）之 **+8** 处；全函数对该地址**写 1 次、读 0 次、取址 0 次** ⇒ 死写。与 `0x100038dc8 strb w9,[sp]` 是同一形状（同常量 1、同函数、都在空白 scratch 槽） | **闭合（归属问题已定；「为何生成」仍为推断）** |
| 2 | **U-27-D** `0x1002d6314 ldrsw x8,[x25,#0x34]` 的 x25 归属 | **不是 `SavedTextRow`，是 `TextAnnotation`**。`0x1002d61bc bl 0x1001bca64` 返回 `x25 = TextAnnotation` 的 md（`0x1001bca64` 是 `TextAnnotation.Ma` thunk：`adrp x1,0x100b735c0; adrp x2,0x1009d8e54(=TextAnnotation 描述符); b 0x10002aad8`）。于是该函数前半段的 FOV 槽全是 `TextAnnotation`：`[#0x18]`→#2 `startOffset`、`[#0x20]`→#4 `selectedText`、`[#0x2c]`→#7 `note`、`[#0x30]`→#8 `chapterTitle`、`[#0x34]`→#9 **`createdAt`**。同一函数后半段（`0x1002d6598 ldp x21,x1,[x29,#-0x80]`，`x21` = `0x1002d629c bl 0x1002f33b4` 的 `SavedTextRow` md）的 `[x21,#0x34]`/`[#0x38]` 才是 `SavedTextRow` 的 #9 `openIdentifier` / #10 `deleteIdentifier`。⇒ 「同一立即数在两种类型里指向不同字段」，补证27 §2.3(e) 的该处串号读**必须按 md 归属区分** | **闭合** |
| 3 | **U-27-E** `SavedTextRow` 行由哪个 SwiftUI 容器/ForEach 消费 | **主链闭合到 `SavedTextRow : SwiftUI.View`**。① **`SavedTextRow` 自身就是 View**：一致性描述符 `0x1009890b8`（`Protocol` 槽 `0x100b2c588` bind `_$s7SwiftUI4ViewMp`；`TypeRef` 直指 desc `0x1009da85c` = SavedTextRow；Flags 0x30000，6 条 resilient witness）第 5 条 `_$s7SwiftUI4ViewP4body4BodyQzvgTq` 的 impl = **`0x1002e1300`**（4 B thunk：`b 0x1002dfdc8`）⇒ **`body` 实现 = `0x1002dfdc8`**，而 `0x1002dfdc8` 在 `0x1002dfe28 bl 0x1002dffbc`（行体：`Button` + `accessibilityIdentifier` 消费点）⇒ 补证27 定位的 `0x1002dffbc` 就是 **SavedTextRow.body 的内层视图体**（外层再套 `.padding(EdgeInsets(vertical,.all,12))`、`.frame(width:1,alignment:.center)` 之类，`0x1002dfe38 bl EdgeInsetsV4_all`、`0x1002dfeb4 bl _FrameLayoutV5width6height9alignment`）。② **行由 `BookMarksLibraryView`（desc `0x1009da728`，Ma `0x1002f11fc`，6 字段 book/bookmarks/annotations/settings/onSelectOffset/onDeleteBookmark）的 body 函数 `0x1002d43c0` 消费**：该函数含空态串 `0x1009b2e30 "No highlights yet"` / `0x1009b2e50 "No bookmarks yet"`，并把「数组 + content 闭包」写进视图值 `[x19+0x530]`（数据）/`[x19+0x538]`（函数指针 **`0x1002f3398`**）/`[x19+0x540]`（闭包上下文盒），`0x1002d48a8 bl 0x1002f3870` 置位标志；`0x1002f3398` 是 partial-apply thunk：`x1 = BookMarksLibraryView.Ma(0x1002f11fc)`、`x2 = 0x1002d5418`（**注解行构造器**）、`b 0x10017ea28`（partial-apply 助手）。③ 同型第二处：fn `0x1002d5eb4` 在 `0x1002d5f7c` 引用 thunk `0x1002f385c`（`x2 = 0x1002d618c`，**书签/注解行构造器**）。④ 最外层：`BookMarksLibraryView` 由 fn `0x1003658c8` 在 **`0x100365a38 bl NavigationStackV4rootACyAA0C4PathVq_Gq_yXE_tc`**（`NavigationStack(root:)`）里实例化（`0x1003659fc bl 0x1002f11fc`），另一处 fn `0x100365ce4`（`0x100365fec`）。⇒ **「行 → View.body → BookMarksLibraryView.body（双空态 + 行列表）→ NavigationStack」整链闭合**；**唯一未定的颗粒度**：`[x19+0x530..]` 那个视图值 ≥0xd8 B 且该函数内**没有** `bl 0x100974258/0x100974264`（`ForEach` 两个 ctor）调用 ⇒ 行列表的容器究竟是 `ForEach` 还是 `List/Section` 的自建内联初始化，静态未定（见 §四 U-28-A） | **主链闭合；容器名收窄到「非 ForEach ctor 调用，内联构造」** |
| 4 | **U-27-F** `BookFormat` 的 conformance 列表 + rawValue getter | **7 条一致性，`RawRepresentable` 与 `CaseIterable` 都在内**：`__swift5_proto`（0x100ac33d8 + 0x1d40）里 TypeRef 命中 `BookFormat`(0x1009d9118) 的 7 条记录，`Protocol` 槽的 bind 符号给出协议名 —— **`_$ss23CustomStringConvertibleMp`（CustomStringConvertible）/ `_$ss12CaseIterableMp`（CaseIterable）/ `_$sSEMp`（Encodable）/ `_$sSeMp`（Decodable）/ `_$sSYMp`（RawRepresentable）/ `_$sSHMp`（Hashable）/ `_$sSQMp`（Equatable）**。**第二证据（rawValue getter）闭合**：RawRepresentable 一致性（cd `0x100981778`）的 trailing resilient witness 3 条，`w2` 的需求槽 `0x100b2c5b8` bind `_$sSY8rawValue03RawB0QzvgTq`（`rawValue` getter）→ impl **`0x1001a76f0`**；该函数是 `ldrb w9,[x20]`（取 1 B 判别器）后 14 条 `cmp/csel` 的小串选择器，产出 **`"TXT"/"PDF"/"EPUB"/"MD"/"MOBI"/"AZW"/"AZW3"`**（tags 0..6）。旁证：① `init?(rawValue:)` = `0x1001a76c4`（w1）→ `0x1001d13dc`：对 7 元素 `StaticString` 表 `0x100b6bb68` 调 `_findStringSwitchCase`，`cmp x20,#7; csel x0,x20,#7,lo`（7 = 非法）；② 表内容逐条解码 = `0x1009a896f "TXT"`、`0x1009a8973 "PDF"`、`0x1009a8977 "EPUB"`、`0x1009a897c "MD"`、`0x1009a897f "MOBI"`、`0x1009a8984 "AZW"`、`0x1009a8988 "AZW3"`；③ `allCases`（CaseIterable w2 impl `0x1001a7838`）→ `_swift_initStaticObject` 对象 `0x100b6bc38`：count=7、capacityAndFlags=0xe、元素字节 `00 01 02 03 04 05 06` | **闭合** |
| 5 | **U-27-C** `SavedTextRow` 静态 FOV | **一行判定：不做，留 lldb**。desc `0x1009da85c` flags=`0x00010051`，`mi=(flags>>16)&3=1` ⇒ FieldOffsetVector 由运行期完成函数填（resilient），静态 md `0x100b79cb0` 里那三个非零数 `0x0/0x10/0x20` 是占位；静态无从取 11 个字段偏移，维持「lldb 域」判定，本轮按纪律不投入 | — |

## 二、逐条证据

### 2.1 U-27-B：`0x100038dcc` 的写入槽（脚本：`r313_slots.py 0x100038c00 0x100038e10` → `r418b_slots_38dcc.txt`）

函数边界（`r176_fstarts`）：`0x100038d30` 是独立函数起点（上一条 `0x100038d28` 是前一函数的 `add sp,sp,#0x170` 收尾），下一函数起点需 ≥ `0x100038e10`。函数体（`r418b_slots_38dcc.txt` 第 75–129 行）：

```
100038d30  sub sp, sp, #0x180
100038d34  stp d9, d8, [sp, #0x140]      ; 溢出区 sp+0x140..0x150
100038d38  stp x28, x27, [sp, #0x150]
100038d3c  stp x20, x19, [sp, #0x160]
100038d40  stp x29, x30, [sp, #0x170]
100038d44  add x29, sp, #0x170           ; ★ x29 = sp+0x170  => x29-0x38 = sp+0x138
100038d48  mov x19, x0                   ; x19 = self（EbookReaderView 值指针）
100038d4c  fmov d8, d0                   ; d8 = 入参 Double（fraction）
100038d50  mov x0, #0x0
100038d54  bl 0x1000a1a40                ; EbookReaderView.Ma -> md
100038d58  ldrsw x8, [x0, #0x4c]         ; EbookReaderView#15 _state（槽 +0x4c）
100038d5c  add x8, x19, x8
100038d60..d7c  ldp/stp q...             ; 把 State<EbookReadingState>（0x68 B）整体搬到 sp+0x60
100038d80..d90  adrp 0x100b6eca0 / 0x10097bed0 ; bl 0x1000260c8  ; State<EbookReadingState> 元数据记录
100038d94  mov x8, sp
100038d98  add x20, sp, #0x60            ; self = 栈上的 State 副本
100038d9c  bl 0x1009740e4                ; State.wrappedValue.getter（sret = sp）
100038da0..db4  ldp q0,q1,[sp,..] -> stp q0,q1,[x29,#-0xa0 / -0x80 / -0x60]
                                         ; 把 sp+0x00..0x60 的 EbookReadingState 复制到 x29-0xa0
100038db8  sub x0, x29, #0xa0
100038dbc  bl 0x10002aa54                ; 释放/结束上一步副本（补证27 §2.4 已注）
100038dc0  ldur x8, [x29, #-0x90]        ; = 副本 + 0x10 = EbookReadingState.location 首 8 B（section）
100038dc4  mov w9, #0x1                  ; 常量 1（nil tag）
100038dc8  strb w9, [sp]                 ; ★ 写 sp+0x00 = 1（写 1 读 0）
100038dcc  sturb w9, [x29, #-0x38]       ; ★ 写 sp+0x138 = 1（本条目）
100038dd0  str  x8, [sp, #0x60]          ; EbookLocation.section（base = sp+0x60）
100038dd4  str  d8, [sp, #0x68]          ; .fraction
100038dd8  str  xzr, [sp, #0x70]         ; .chapterFraction payload
100038ddc  strb w9, [sp, #0x78]          ; .chapterFraction tag = 1
100038de0  movi.16b v0, #0x0
100038de4  stp  q0, q0, [sp, #0x80]      ; .fragment / .pdfPoint payload = 0
100038de8  strb w9, [sp, #0xa0]          ; .pdfPoint tag = 1  => EbookLocation 末字节 = sp+0xa1
100038dec  add  x0, sp, #0x60
100038df4  bl   0x100035ed4              ; goto(EbookLocation)（补证26/27 已闭合为 0x6e0 字节的落点函数）
```

**帧内对象一张表（列出所有被写过的区间）**

| 区间 | 大小 | 是什么 | 依据 |
| --- | --- | --- | --- |
| `sp+0x000..0x060` | 0x60 | `State.wrappedValue.getter` 的 sret（= `EbookReadingState`） | `0x100038d94 mov x8,sp; bl 0x1009740e4`；随后 `ldp q,[sp,…]` 三对即 0x60 B |
| `sp+0x060..0x0c8` | 0x68 | `State<EbookReadingState>` 副本（`State<T>` = alignUp(sizeof T,8)+8） | `0x100038d60..d7c`（含 `ldr x9,[x8,#0x60]; str x9,[sp,#0xc0]` 尾 8 B） |
| `sp+0x0d0..0x130` | 0x60 | 上表 sret 的**深拷贝**（`EbookReadingState` 值本体） | `0x100038da0..db4` 三组 `ldp q / stp q` → `x29-0xa0`（= sp+0xd0） |
| `sp+0x130..0x140` | 0x10 | **未被任何对象覆盖的空隙**（紧邻 `sp+0x140` 的 d9/d8 溢出区） | 本函数全部访存指令清单里只出现 `[x29,#-0x38]`（= sp+0x138）这一条 1 字节写 |
| `sp+0x060..0x0a1` | 0x41 | `EbookLocation`（`section@0 fraction@8 chapterFraction@0x10(payload)+0x18(tag) fragment@0x20? pdfPoint@0x30+0x40(tag)`），size 0x41 与 VWT `0x100b1e790` 吻合 | `0x100038dd0..de8`；末字节 `sp+0xa0` tag |

**结论推导**：`x29-0x38 = sp+0x138`。它距 `EbookLocation` 基址（sp+0x60）**0xd8**，距 `EbookReadingState` 副本基址（sp+0xd0）**0x68**（而该类型 size=stride=0x60，补证21 已闭合），距上一块结束（sp+0x130）**+8**。⇒ 既不是 `loc + stride(0x48)`，也不是 `State` 副本的尾部，**是空隙里的独立槽位（推断：一个 9 B `Optional<8B 载荷>` 临时槽，tag 字节在 +8 = sp+0x138；参考镜像内 TypeLayout 记录 `0x100980b30 = {9, 0x10}` 的 `Optional<Int>` 形态，补证21 W-20-4 已实测）**。该槽在本函数内**写 1 / 读 0 / 取址 0**（全函数无 `ldurb … [x29,#-0x38]`、无 `sub x?, x29, #0x38`的取址），与 `0x100038dc8 strb w9,[sp]` 一起构成一对「同常量 1、两个 scratch 槽」的残余写 —— 与补证27 §2.4 对 `0x1000542e4` 的「死写」判定同形（但两处槽位算术不同，不可互抄）。

**顺带（本条的附加收获）**：`0x100038d30` 的语义因此可读清 —— `func gotoFraction(_ fraction: Double)`：取 `_state.wrappedValue.location.section` 作新 `section`、传参 `d8` 作 `fraction`、`chapterFraction/fragment/pdfPoint` 全 `nil`，然后 `bl 0x100035ed4`（`EbookLocation` 落点 + 重排保存 Task）。这也解释了 `sturb` 的同常量 `w9=1`：源码里所有 `nil` 的 `Optional` tag 都是 1。

### 2.2 U-27-D：`0x1002d6314` 的 `x25` 是 `TextAnnotation` md（脚本：`r408a_fn.py 0x1002d618c 0x1002d6340` → `r418b_d_2d618c.txt`；尾段 → `r418b_d_2d618c_tail.txt`）

函数边界：`0x1002d618c..0x1002d66dc`（size 0x550）。

**(a) 前缀定 x25**

```
1002d61ac  mov  x21, x1
1002d61b0  mov  x28, x0
1002d61b4  stur x8, [x29, #-0x60]        ; sret 保存（本函数返回 SavedTextRow）
1002d61b8  mov  x0, #0x0
1002d61bc  bl   0x1001bca64              ; ★ TextAnnotation.Ma
1002d61c0  mov  x25, x0                  ; ★ x25 = TextAnnotation md
1002d61c4  ldur x8, [x0, #-0x8]          ; md-8 = VWT
1002d61cc  ldr  x13, [x8, #0x40]         ; VWT+0x40 = size
1002d61d4..620c  ___chkstk_darwin 两次    ; alloca（说明 TextAnnotation 体积 > 4096? 否：下面 ma 的 size 取用方式同其它 fns）
1002d6224  bl   0x1002f11fc              ; BookMarksLibraryView.Ma -> x26
1002d6264  bl   0x1009727c4              ; Foundation.Date.Ma -> x19
1002d629c  bl   0x1002f33b4              ; SavedTextRow.Ma -> 存 x29-0x80
1002d62d0  ldrsw x8, [x25, #0x18]        ; TextAnnotation#2 startOffset
1002d62d4  ldr   x0, [x28, x8]
1002d62d8  ldrsw x8, [x25, #0x30]        ; TextAnnotation#8 chapterTitle (String)
1002d62dc  add   x8, x28, x8
1002d62e0  ldp   x1, x2, [x8]
1002d62e8  bl    0x1002d5934             ; 子构造器（0x1002d5418 的后继函数；未展开）
1002d62f4  ldrsw x8, [x25, #0x20]        ; TextAnnotation#4 selectedText
1002d6304  ldrsw x8, [x25, #0x2c]        ; TextAnnotation#7 note
1002d6314  ldrsw x8, [x25, #0x34]        ; ★ 本条目：TextAnnotation#9 createdAt
1002d6318  stp   x27, x24, [x29, #-0x78] ; x27 = Date dst, x24 = Date md
1002d631c  ldr   x9, [x24, #0x10]        ; Date md+0x10 的初始化函数
1002d6320  add   x1, x20, x8
1002d6324  mov   x0, x27
1002d6328  stur  x19, [x29, #-0x68]
1002d632c  mov   x2, x19
1002d6330  blr   x9                      ; Date 初始化（从 TextAnnotation.createdAt 拷到 dst）
```

`0x1001bca64`（0x14 B thunk，被 `r176_fstarts` 视为独立函数）：

```
1001bca64  adrp x1, 0x100b73000 ; add x1,x1,#0x5c0   ; 元数据缓存槽 0x100b735c0
1001bca6c  adrp x2, 0x1009d8000 ; add x2,x2,#0xe54   ; 描述符 0x1009d8e54
1001bca74  b    0x10002aad8                          ; 元数据访问器（与 TextAnnotation accessFn 一致）
```

`r412c_desc.py 0x1009d8e54` 输出：`flags=0x00010051 kind=17(Struct) fullname=txt_reader.TextAnnotation  accessFn=0x1001bca64  FD=0x100aa5270`，11 字段：

```
[0] id  [1] bookId  [2] startOffset  [3] length  [4] selectedText  [5] type
[6] color  [7] note  [8] chapterTitle  [9] createdAt  [10] updatedAt
```

FOV 槽规则（`md+0x10+4i`）：`0x18→i=2 startOffset`、`0x20→i=4 selectedText`、`0x2c→i=7 note`、`0x30→i=8 chapterTitle`、`0x34→i=9 createdAt` —— 与上面逐条指令一一对应，**闭合**。

**(b) 同函数后半段才是 SavedTextRow 的 #9/#10**

```
1002d6598  ldp   x21, x1, [x29, #-0x80]  ; ★ x21 = SavedTextRow md（来自 0x1002d629c bl 0x1002f33b4）
1002d659c  ldrsw x8, [x21, #0x1c]        ; SavedTextRow#3 createdAt
1002d65ac  blr   x9                      ; VWT+0x20 initializeWithCopy（Date 拷入 #3）
1002d65b0  ldrsw x8, [x21, #0x20]        ; #4 primaryColor
1002d65bc  ldrsw x8, [x21, #0x24]        ; #5 secondaryColor
1002d65c4  ldrsw x8, [x21, #0x28]        ; #6 dividerColor
1002d65d0  ldrsw x8, [x21, #0x2c]        ; #7 onOpen   = {0x1002f3bd8, x23}
1002d65e4  ldrsw x8, [x21, #0x30]        ; #8 onDelete = {x25, x24}（两个闭包盒）
1002d65f0  ldrsw x8, [x21, #0x34]        ; #9 openIdentifier
1002d65f8  mov  x9, #-0x2000000000000000 ; 0xE000000000000000 = 小串「空串」编码
1002d65fc  stp  xzr, x9, [x8]
1002d6600  ldrsw x8, [x21, #0x38]        ; #10 deleteIdentifier
1002d6608  stp  xzr, x9, [x8]            ; 同样写空串
1002d661c  bl   0x10002962c              ; initializeWithCopy（Ma=x2=0x1002f33b4）→ sret
1002d6628  bl   0x1000c20e0              ; 后续回调（x0=x20, x1=x19）
```

⇒ 本函数 = **「TextAnnotation → SavedTextRow 行」的构造器**（title/excerpt 来自 selectedText/note/chapterTitle 等，`createdAt` 来自注解，`openIdentifier`/`deleteIdentifier` 写空串，`onOpen`/`onDelete` 两个闭包盒）。

**同立即数两义对照表（本轮最重要的一张防坑表）**

| FOV 槽 | 经 `x25`（TextAnnotation md） | 经 `x21`（SavedTextRow md） |
| --- | --- | --- |
| `0x18` | #2 `startOffset` | #2 `note`（String?） |
| `0x1c` | #3 `length` | #3 `createdAt` |
| `0x20` | #4 `selectedText` | #4 `primaryColor` |
| `0x24` | #5 `type` | #5 `secondaryColor` |
| `0x2c` | #7 `note` | #7 `onOpen` |
| `0x30` | #8 `chapterTitle` | #8 `onDelete` |
| `0x34` | #9 `createdAt` | #9 `openIdentifier` |
| `0x38` | #10 `updatedAt` | #10 `deleteIdentifier` |

### 2.3 U-27-E：容器/调用链（脚本：`r418b_e_refs.py` / `r418b_e_refs2.py` / `r418b_e_conf.py` / `r418b_e_rel.py` / `r418b_e_ptrs.py` / `r418b_e_hd.py`）

**(a) `SavedTextRow : SwiftUI.View`（本轮关键新事实）**

`__swift5_proto` 里有一条一致性记录的 `TypeRef` 命中 `0x1009da85c`（`SavedTextRow` desc）：

```
conf desc cd = 0x1009890b8（在 __TEXT,__const 0x100979200..0x1009c0703 内）
  +0x00 Protocol   rel=… -> 槽 0x100b2c588  bind idx2763 _$s7SwiftUI4ViewMp      ← SwiftUI.View
  +0x04 TypeRef    rel=+0x517a0 -> 0x1009da85c   (= SavedTextRow desc, flags 0x10051)
  +0x08 WTP        rel=0         (模式内联在本记录后)
  +0x0c Flags      0x00030000    (HasResilientWitnesses | HasGenericWitnessTable)
  +0x10 NumWitnesses = 6
  w0 @0x1009890cc  req 0x100b2c590 bind _$s7SwiftUI4ViewP4BodyAC_AaBTn           | impl 0x100a448b3
  w1 @0x1009890d4  req 0x100b2c598 bind _$s4Body7SwiftUI4ViewPTl               | impl 0x100a448bb
  w2 @0x1009890dc  req 0x100b2c5a0 bind _$s7SwiftUI4ViewP05_makeC04view6inputsAA01_C7OutputsVAA11_GraphValueVyxG_AA01_C6InputsVtFZTq   | impl 0x1000c6720
  w3 @0x1009890e4  req 0x100b2c5a8 bind _$s7SwiftUI4ViewP05_makeC4List4…       | impl 0x1000c6724
  w4 @0x1009890ec  req 0x100b2c5b0 bind _$s7SwiftUI4ViewP14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZTq | impl 0x1000c63b0
  w5 @0x1009890f4  req 0x100b2c5b8 bind _$s7SwiftUI4ViewP4body4BodyQzvgTq       | impl 0x1002e1300  ★★ body
```

`0x1002e1300` 是一个 4 B thunk：`1002e1300: b 0x1002dfdc8`。所以 **`SavedTextRow.body` 就是 `0x1002dfdc8`**。它长这样（`r418b_e_dfd.txt`）：

```
1002dfdc8  sub sp, sp, #0x1d0 ; … ; mov x22,x20 (self) ; mov x19,x8 (sret)
1002dfdf8  bl 0x1009734a8  ($s7SwiftUI17VerticalAlignmentV6centerACvgZ)
1002dfdfc  mov x8, #0x4024000000000000 (=10.0) ; stp x0,x8,[x19] ; strb wzr,[x19,#0x10]
1002dfe0c  adrp x0,0x100b79e70 ; add x1,0x1009892b0 ; bl 0x1000260c8  ; .padding 之类泛型 md
1002dfe1c  ldrsw x8,[x0,#0x2c] ; add x8,x19,x8
1002dfe24  mov x0,x20
1002dfe28  bl 0x1002dffbc        ; ★ 行体（Button + accessibilityIdentifier）
1002dfe2c  bl 0x1009739f4  (Edge.Set.vertical)
1002dfe34  fmov d0,#12.0 ; bl 0x100972db8 (EdgeInsets.init(_all:))    ; .padding(.vertical, 12)
1002dfe78  bl 0x100974354  (Alignment.bottom)
1002dfe88  bl 0x1002f33b4  (SavedTextRow.Ma) ; ldrsw x8,[x0,#0x28] ; ldr x22,[x22,x8]
1002dfe94  bl 0x100974360  (Alignment.center)
1002dfea8  w1=1 ; x0=0.0 … bl 0x100972fec (_FrameLayout.init(width:height:alignment:))
```

⇒ `0x1002dffbc` 的调用者是 **`SavedTextRow` 自己的 `View.body`**（经 View 一致性 w5 的 body witness 与 4 B thunk），而不是某个外部容器；补证27 §2.3(d) 的「消费方 = 行体构造器」在类型层上被补全为 **「SavedTextRow: View 的 body 内层视图」**。全镜像里 `0x1002e1300` 的唯一引用就是 0x1009890f8 这条 resilient witness（`r418b_e_rel.py`：相对指针扫描唯一命中）。

**(b) 行列表：`BookMarksLibraryView` 的 body**

`BookMarksLibraryView`：desc `0x1009da728`，Ma `0x1002f11fc`，6 字段 `book / bookmarks / annotations / settings / onSelectOffset / onDeleteBookmark(flags 0x2)`。其 body 是 `0x1002d43c0`（…`0xχε2d502c`，size)/(size 0xc6c)），扫描（`r explan408a_scan`）给出 cstrings `0x1009fac2d484 "No highlights yet"`（0x1009 autobiographical9b2e30）/ `0x1009b2e50 "No bookmarks yet"` laboratories + 大量یره `bl 0xdisk ŠA7SwiftUI19_ConditionalContentVA2A4ViewRzAaDR_rlE7storageACyxq_GAC7StorageOyxq__G_tcfC`（0x100973628），即 阿拉丁「空态 vs 有数据」的 `_Conditionalک ConditionalContent` 二选 একেবারে」。

在这一函数里，行列表的构造（`1002d4840..1002d48a8`）：

```
1002d4844  adrp x20, 0x1002f1000 ; add x20,x20,#0x1fc     ; x20 = 0x1002f11fc = BookMarksLibraryView.Ma
1002d485c  ldrb w8,[x27,#0x50] ; … ; bl 0x100976ca0 _swift_allocObject  ; 分配闭包上下文盒（md 0x100b2c098）
1002d488c  bl   0x10002962c                              ; 把 BookMarksLibraryView 值拷进盒（Ma=x2=x20）
1002d4890  adrp x8, 0x1002f3000 ; add x8,x8,#0x398       ; ★ x8 = 0x1002f3398（partial-apply thunk）
1002d4898  str  x26, [x19, #0x530]                       ; ① 数据（数组）
1002d489c  str  x8,  [x19, #0x538]                       ; ② content 函数指针
1002d48a0  str  x21, [x19, #0x540]                       ; ③ 闭包上下文盒
1002d48a4  add  x0, x19, #0x530 ; bl 0x1002f3870          ; 置标志（strb w8,[x0,#0xd2] = 1）
```

两个 partial-apply thunk（各 0x14 B）：

```
1002f3398  adrp x1,0x1002f1000 ; add x1,x1,#0x1fc   ; x1 = BookMarksLibraryView.Ma
1002f33a0  adrp x2,0x1002d5000 ; add x2,x2,#0x418   ; x2 = 0x1002d5418  ← 「注解行」构造器
1002f33a8  b    0x10017ea28                          ; partial-apply 助手（0x10017ea28: 先 blr x1 取 md，再 allocObject + 存 x2）

1002f385c  add x1 = 0x1002f11fc (Ma) ; add x2 = 0x1002d618c（「高亮/笔记行」构造器）; b 0x10017ea28
1002f386c  b    0x10017ea28                          ; ← 被 fn 0x1002d5eb4 在 0x1002d5f7c 引用
```

⇒ **`SavedTextRow` 的两支构造器各自挂在 `BookMarksLibraryView` 的两个区段**（一支 `annotations`、一支 `bookmarks`），由 `0x1002d43c0`（body）以「数组 + content 闭包」的形式组装进视图值。

**(c) 最外层容器 = `NavigationStack`**

`BookMarksLibraryView.Ma(0x1002f11fc)` 的调用点（`rg 'bl\s+0x1002f11fc' full.asm`，共 18 条）中，位于 0x1002xxxx 之外的只有两处：
`0x1003659fc` ∈ fn `0x1003658c8`（0x41c B）与 `0x100365fec` ∈ fn `0x100365ce4`（0x4a0 B）。前者：

```
1003659fc  bl 0x1002f11fc    ; BookMarksLibraryView.Ma
100365a38  bl 0x10097322c    ; _$s7SwiftUI15NavigationStackV4rootACyAA0C4PathVq_Gq_yXE_tc  ← NavigationStack(root:)
100365aac  bl 0x1009741d4    ; Binding.wrappedValue.getter
100365aec  bl 0x10009c7b8
```

⇒ **`NavigationStack { BookMarksLibraryView(...) }`**。词干的「容器」层面结论：**SwiftUI 侧最外层是 NavigationStack，行列表在 BookMarksLibraryView.body 里以「数组 + content 闭包」值组装，行本身是 `SavedTextRow: View`（body = 0x1002dfdc8 → 0x1002dffbc）**。

**(d) 没能拿到的一粒**：`[x19+0x530..]` 那个视图值若为 `ForEach` 则必有 `bl 0x100974258` 或 `bl 0x100974264`，但 0x1002d43c0 的 62 条 bl 里**没有**（全镜像 ForEach 两个 ctor 共 43 个调用点，均不在此函数）；该值从 0x530 一直用到 0xcf 偏移（`ldur w8,[x27,#0xcf]`），说明其尺寸 ≥ 0xd8 B，远超 `ForEach`。⇒ 这只是「SwiftUI 通用视图值（含数组 + 闭包）」，**容器名 = 未证实**（见 §四 U-28-A）。

### 2.4 U-27-F：`BookFormat` 一致性列表 + rawValue getter（脚本：`r418b_f_bookformat.py` → `r418b_f_bookformat.out`；`r418b_e_conf.py`；`r418b_e_hd.py`）

**(a) `__swift5_proto` 扫描（`__swift5_proto` @ `0x100ac33d8`，size `0x1d40`，共 0x750=1872 个 rel32 槽）**

每条槽 `ent` 的 `s32(ent)` 得到 `cd`（一致性描述符）。筛 `TypeRef`（`cd+4`，`RelativeIndirectablePointer`）解析结果 == `0x1009d9118`（BookFormat desc）后共 **7 条**，它们的 `Protocol` 字段（`cd+0`）都是 `RelativeIndirectablePointer` 且低位=1（间接），指向 `__DATA_CONST __const` 里一个被 chained-fixup **bind** 的槽；`r171_fixups.pkl` 给出该槽的 bind 符号名 ⇒ 协议名直接可读：

| # | `__swift5_proto` 槽 | 一致性描述符 `cd` | Protocol 槽 | bind 符号 | 协议 |
| --- | --- | --- | --- | --- | --- |
| 0 | `0x100ac3764` | `0x100981164` | `0x100b276b0` | `_$ss23CustomStringConvertibleMp` | `Swift.CustomStringConvertible` |
| 1 | `0x100ac3768` | `0x1009816f0` | `0x100b275b8` | `_$ss12CaseIterableMp` | **`Swift.CaseIterable`** |
| 2 | `0x100ac376c` | `0x100981728` | `0x100b27630` | `_$sSEMp` | `Swift.Encodable` |
| 3 | `0x100ac3770` | `0x100981750` | `0x100b27640` | `_$sSeMp` | `Swift.Decodable` |
| 4 | `0x100ac3774` | `0x100981778` | `0x100b275d8` | `_$sSYMp` | **`Swift.RawRepresentable`** |
| 5 | `0x100ac3778` | `0x1009817b0` | `0x100b275f8` | `_$sSHMp` | `Swift.Hashable` |
| 6 | `0x100ac377c` | `0x1009817f0` | `0x100b27620` | `_$sSQMp` | `Swift.Equatable` |

（与 `/tmp/txtr/r414b_proto2.txt` 第 227–233 行一致，本轮用自有脚本 `r418b_f_bookformat.py` 独立复算。）

**(b) rawValue getter = RawRepresentable 一致性的 resilient witness w2**

`cd = 0x100981778`（RawRepresentable）：`Flags=0x00030000`（`HasResilientWitnesses | HasGenericWitnessTable`），`cd+0x10` 处 `NumWitnesses = 3`，紧跟 3 条 8 B 的 `TargetResilientWitness{Requirement rel32, Impl rel32}`（ABIMetadata.h L2617-2631 / L2786-2789）：

| w | 需求槽（bind 符号） | 语义 | Impl |
| --- | --- | --- | --- |
| w0 | `0x100b275e0` `_$s8RawValueSYTl` | 关联类型 `RawValue` | `0x1009ea5df`（typeref 内类型名） |
| w1 | `0x100b275e8` `_$sSY8rawValuexSg03RawB0Qz_tcfCTq` | `init?(rawValue:)` | `0x1001a76c4` |
| w2 | `0x100b275f0` `_$sSY8rawValue03RawB0QzvgTq` | **`rawValue` getter** | **`0x1001a76f0`** |

**(c) `0x1001a76f0`（rawValue getter）反汇编要点**（`r408a_fn.py 0x1001a75e0 0x1001a77a0`）

```
1001a76f0  ldrb w9, [x20]            ; self 的 1 B 判别器（SwiftUI.Witness 约定：x20 = self）
1001a76f4  mov  x10, #0xE000000000000000   (小串 flags)
1001a76f8  mov  w11, #0x5854 ; movk w11,#0x54,lsl#16   ; "TXT"
1001a7700  cmp  w9, #0x5             ; ==5 -> "AZW"，否则（>5 即 6）"AZW3"
1001a7708  mov  w13, #0x5a41 ; movk w13,#0x57,lsl#16   ; "AZW"
1001a7714  mov  w15, #0x5a41 ; movk w15,#0x3357,lsl#16 ; "AZW3"
1001a771c  csel x13, x13, x15, eq
1001a7724  cmp  w9, #0x3                       ; ==3 -> "MD"；否则 tag 4 -> "MOBI"
1001a772c  mov  w15, #0x444d                   ; "MD"
1001a7734  mov  w17, #0x4f4d ; movk w17,#0x4942,lsl#16 ; "MOBI"
1001a7744  cmp  w9, #0x4 ; csel … , gt
1001a7750  cmp  w9, #0x1                       ; ==1 -> "PDF"；否则 tag 2 -> "EPUB"
1001a7758  mov  w15, #0x4450 ; movk w15,#0x46,lsl#16   ; "PDF"
1001a7760  mov  w17, #0x5045 ; movk w17,#0x4255,lsl#16 ; "EPUB"
1001a7770  cmp  w9, #0x0 ; csel x11, x11, x15, eq      ; tag 0 -> "TXT"
1001a777c  cmp  w9, #0x2 ; csel x9, x13, x11, gt
1001a788  stp  x9, x10, [x8]                     ; 写 2 个 word（Swift String 小串编码）
1001a778c  ret
```

⇒ **`BookFormat.rawValue` 是 `String`**，值域与判别器（= 声明序）严格对应：**0 `"TXT"` / 1 `"PDF"` / 2 `"EPUB"` / 3 `"MD"` / 4 `"MOBI"` / 5 `"AZW"` / 6 `"AZW3"`**。
旁证 1（`init?(rawValue:)`）：`0x1001a76c4`（w1）做 `ldp x8,x1,[x0]`（String 两 word）→ `bl 0x1001d13dc` → `strb w0,[x19]`（sret 1 B 判别器）。`0x1001d13dc` = 「对 7 元素 `StaticString` 表 `0x100b6bb68` 调 `_$ss21_findStringSwitchCase5cases6stringSiSays06StaticB0VG_SStF`，再 `cmp x20,#7; mov w8,#7; csel x0,x20,x8,lo`」→ 索引即判别器，7 = 非法（`nil`）。
旁证 2（表原件）：`0x100b6bb68` 是 `_ContiguousArrayStorage<StaticString>`（`count=7` @+0x10，`capacityAndFlags=0xe` @+0x18，元素 24 B 起于 +0x20 = `0x100b6bb88`），7 条指针+长度解码为：`0x1009a896f len3 "TXT"`、`0x1009a8973 len3 "PDF"`、`0x1009a8977 len4 "EPUB"`、`0x1009a897c len2 "MD"`、`0x1009a897f len4 "MOBI"`、`0x1009a8984 len3 "AZW"`、`0x1009a8988 len4 "AZW3"`（原串区 `0x1009a896f..0x1009a898c` 连续存放 `TXT\0PDF\0EPUB\0MD\0MOBI\0AZW\0AZW3\0`）。
旁证 3（`hashValue` 同表）：Hashable w1（`hashValue`）impl `0x1001a75f4`、w2（`hash(into:)`）impl `0x1001a7600` 用的是同一套 `cmp w8,#5/#3/#4/#1/#0` + `"TXT"/"PDF"/"EPUB"/"MD"/"MOBI"/"AZW"/"AZW3"` 小串选择器（把 rawValue 的 String 喂给 `_$sSS4hash4intoys6HasherVz_tF`），并与 `w3 _rawHashValue` 走 `ldrb w1,[x20]` —— 三者互相印证「判别器 ↔ raw 串」的序。
旁证 4（`CaseIterable.allCases`）：CaseIterable（`cd=0x1009816f0`）w2 `_$ss12CaseIterableP<|place_holder_mm_span_0442|>…` impl `0x1001a7838`（`allCases`）调用 `0x1000260c8`（record `0x100982490`）+ `_swift_initStaticObject` 对象 `0x100b6bc38 POS`，`count=7`、`capacityAndFlags=0xe`，元素字节 `00 01 02 03 04 05 06` ⇒ `allCases = [.txt,.pdf,.epub,.markdown,.mobi,.azw,.azw3]`，与判别器序完全一致。
旁证 5：`_$sSQMp`（Equatable）w0 impl `0x1001a75e8` = `ldrb w1,[x1]; ldrb w0,[x0]; b 0x1001a37d0`（按判别器比）；Hashable w0 `_$sSHSQTb` impl `0x100a1477d`、w1 `0x1001a75f4`、w2 `0x1001a7600`、w3 `0x1001a76bc`（`ldrb w1,[x20]; b 0x10018ae5c`）。⇒ `Equatable`/`Hashable` 的合成都按判别器，而 `hashValue` 走 rawValue 串。

### 2.5 U-27-C：一行判定

`SavedTextRow` desc `0x1009da85c`，`flags = 0x00010051` ⇒ `kind = 0x11 (Struct)`、`mi = (flags>>16)&3 = 1`（resilient / completion-filled FOV）。静态 md `0x100b79cb0` 只露 `0x0 / 0x10 / 0x20` 三个占位，11 个字段的偏移静态不可得。**判定：lldb 域，不投入**（沿用补证27 U-27-C 口径，本轮零成本复述，不新增证据）。补证27 §2.3 的「槽下标 = md+0x10+4i」这条**槽索引公式**与 mi 无关，仍成立且在 U-27-D७中 again 被反证（TextAnnotation 与 SavedTextRow 两组 md 同时出现在 0x1002d618c 里）。
</｜DSML｜ parameter白金>

## 三、更正

| # | 旧说法（来源） | 本轮实测 | 依据 |
| --- | --- | --- | --- |
| C-28-1 | 补证27 §2.3(e) 表第 4 行：「`0x1002d618c` … 另有一处 `0x1002d6314 ldrsw x8,[x25,#0x34]` 的槽读（**基址 x25 的 md 归属待核**）」，并列在同表「生产者 4 = SavedTextRow 生产者」名下 | **更正**：该 `#0x34` 读的基址是 **`TextAnnotation` md**（`0x1002d61bc bl 0x1001bca64` = TextAnnotation.Ma），读到的是 `TextAnnotation#9 createdAt`；本函数里 **SavedTextRow 的 FOV 读只出现在 0x1002d659c..0x1002d6608 段**（`x21` = `0x1002d629c bl 0x1002f33b4`）。⇒ 该函数实为「TextAnnotation → SavedTextRow 行」的转换器（`onOpen`/`onDelete` 闭包 + 两个空串 accessibility 标识） | §2.2 |
| C-28-2 | 补证26 §四 U-26-C / 补证27 §四 U-27-A 的候选解释之一：「写入偏移 = 外层单载荷枚举 tag 或对象 stride 边界」 | **进一步收窄**：`0x100038dcc` 的落点 `sp+0x138` 既不是 `EbookLocation` 的 stride（0x48）也不是 `State<EbookReadingState>`（0x68）的 stride，而是**帧内 0x10 B 空隙 + 8**（前一块 `EbookReadingState` 副本末尾 `sp+0x130` 之后）；两处 `sturb` 的共同点应改述为「**1 B 常量 1 写进 scratch 槽，payload 写被优化掉**」，不要再说「同值写两处/stride 偏移」 | §2.1 |
| C-28-3 | 补证27 §2.3(d) 的说法「消费方 = `0x1002dffbc`（SavedTextRow 行体构造器）」 | **补全（不改结论）**：`0x1002dffbc` 的调用者 `0x1002dfdc8` 是 **`SavedTextRow: SwiftUI.View` 的 `body` 实现**（一致性描述符 `0x1009890b8` 的 w5 `body` witness impl = `0x1002e1300` = `b 0x1002dfdc8`） | §2.3(a) |
| C-28-4 | 本报告 §2.3(b) 首段（`BookMarksLibraryView` 那段）**排版乱码**（「size)/(size 0xc6c)」「0x1009fac2d484」等为噪声） | **以本行更正文本为准**：`BookMarksLibraryView`（desc `0x1009da728`，Ma `0x1002f11fc`）的 `body` = fn `0x1002d43c0`（`0x1002d43c0..0x1002d502c`，size 0xc6c）；`r408a_scan` 给出两条 cstring `0x1009b2e30 "No highlights yet"` / `0x1009b2e50 "No bookmarks yet"`，并大量 `bl 0x100973628`（`SwiftUI._ConditionalContent.init(storage:)`）⇒ 空态 vs 有数据二选一 | §2.3(b) |
| C-28-5 | （工具口径）`rg -n '<pat>' *.txt *.json` 在大目录里会把 `r229_hits50.json` 等超大 JSON 拉进来刷屏 | 本轮改为**定点文件名**或脚本内扫；后续建议用 `rg -g '*.md'` 或指定文件名 | 本轮操作记录 |

## 四、未证实

| 编号 | 项 | 现状 | 下一步（可执行） |
| --- | --- | --- | --- |
| U-28-A | 行列表的**容器名**（`ForEach` / `List` / `Section` / 自建视图） | 未证实。硬负证据：fn `0x1002d43c0` 的 62 条 `bl` 里没有 `0x100974258`/`0x100974264`（ForEach 两个 ctor；全镜像共 43 个调用点）；`[x19+0x530]` 起步的视图值 ≥0xd8 B（用到偏移 0xcf），远超 `ForEach` 值尺寸；只有「数组 + content fn + ctx」三字写入 0x530/0x538/0x540 这一形状 | ① 读 `0x1002d4898` 前后的 `bl 0x1000260c8`（x0/x1 一对）解出该视图值的泛型 md 记录 → 得类型名（如 `SwiftUI.ForEach`/`List`/`_VariadicView`）；② 或在 fn `0x1002d43c0` 的调用者（同样只由 md 记录间接引用）上游找 `0x1002f33b4` 之后的 ViewBuilder 汇总函数 |
| U-28-B | `0x100038dcc` / `0x1000542e4` 两处 `sturb` 的**来源级原因**（为何编译器留下这两条 1 B 写） | 未证实（仍为推断：`Optional<8B 载荷>` 临时槽的 nil-tag 残余）。本轮已排除「EbookLocation stride」「State stride」两种基址解释 | 同补证27 U-27-A 的最小复现实验（构造 `struct EbookLocation{…;var pdfPoint:CGPoint?}` + `func goto(_ l:EbookLocation)`，同版本工具链比对 1 B 字节写）；或用 lldb 在 `0x100038dcc` 后监视 `sp+0x138` 是否被读 |
| U-28-C | `0x1002d43c0` 里 `0x1002f3384/0x1002f3390/0x1002f33ac/0x1002f3870/0x1002f387c` 这五个「置/清 `[x0+0xd2/0xd3/0xd4]` 1 字节」的小函数语义 | 未证实（只知是同一视图值上 3 个 Bool 标志的 setter/clear） | 解 `0x1002d4898` 视图值类型后对照 SwiftUI 该类型的私有标志位；或用 `r313_slots.py` 反向找谁读 `+0xd2/+0xd3/+0xd4` |
| U-28-D | `SavedTextRow` 运行期 FOV 全表（U-27-C 的 lldb 项） | 未证实（resilient，mi=1） | lldb 打印 md `0x100b79cb0` 的 `[md+0x10..md+0x3c]` 11 个 u32 |
| U-28-E | `0x1002d5934`（被 `0x1002d62e8` 调用）的具体语义；`0x1000c20e0`（行构造器收尾回调） | 未展开（本轮只追到点名条目） | `r408a_fn.py 0x1002d5934 0x1002d5eb4` |
| 旧项 | U-23-B（`Environment<DismissAction>.Content` 等 size/stride）、U-26-B（EbookReaderView 运行期 FOV） | 未证实（lldb 域），本轮未触碰 | 见补证26/27 §四 |
| ~~U-27-B~~ | `0x100038dcc` 基址 | **本轮闭合**（§2.1） | — |
| ~~U-27-D~~ | `0x1002d6314` 的 x25 归属 | **本轮闭合**（§2.2） | — |
| ~~U-27-E~~ | 行由哪个容器消费 | **主链闭合**（§2.3），仅余 U-28-A 容器名 | — |
| ~~U-27-F~~ | `BookFormat` conformance + rawValue getter | **本轮闭合**（§2.4） | — |
| ~~U-27-C~~ | 一行判定：留 lldb | 本轮一行判定完成，转 U-28-D | — |

## 五、本轮新脚本与产物（前缀 `r418b_`，全部在 `/tmp/txtr/`）

| 文件 | 用途 | 用法 |
| --- | --- | --- |
| `r418b_slots_38dcc.txt` | **U-27-B**：`r313_slots.py 0x100038c00 0x100038e10` 的槽注解输出（含 `100038dcc sturb w9,[x29,#-0x38]` 与全函数访存清单） | `python3 r313_slots.py 0x100038c00 0x100038e10 > r418b_slots_38dcc.txt` |
| `r418b_f_bookformat.py` / `.out` | **U-27-F**：解析 Mach-O load commands 取 `__swift5_proto` 等段边界；扫 `__swift5_proto` 找 TypeRef == `0x1009d9118` 的 7 条一致性记录（打 cd / Protocol / WTP / Flags） | `python3 r418b_f_bookformat.py > r418b_f_bookformat.out` |
| `r418b_e_conf.py` | **U-27-E**：一致性描述符解码器（协议槽 bind 符号 + TypeRef + trailing `ResilientWitness[N]` 逐条 req/impl）；`0x1009890b8` 用它解出 `SavedTextRow: SwiftUI.View` 的 6 条 witness | `python3 r418b_e_conf.py 0x1009890b8` |
| `r418b_e_refs.py` | 扫 `full.asm` 找 adrp+add 命中 6 个目标函数地址（结果：只有 0x1002f33a4→0x1002d5418、0x1002f3868→0x1002d618c） | `python3 r418b_e_refs.py` |
| `r418b_e_refs2.py` | 通用版 adrp+add/sub 引用扫描（参数给地址）；本轮用于 `0x1002f3398 / 0x1002f385c / 0x10017ea28`（→ 0x1002d4894 / 0x1002d5f7c）与 `0x1002d43c0`（0 命中） | `python3 r418b_e_refs2.py 0x1002f3398 0x1002f385c` |
| `r418b_e_rel.py` | 32 位相对指针（`RelativeDirectPointer`）扫描：全文件找 `s32@F` 解析到目标地址的槽（结果唯一命中 `0x1009890f8 → 0x1002e1300`） | `python3 r418b_e_rel.py 0x1002e1300 0x1002dfdc8 …` |
| `r418b_e_ptrs.py` | 扫 8 字节 word 的**低 32 位**落在给定文本区间者（抓 chained-fixup 指针字；用于确认 0x1002d43c0/0x1002dfdc8/0x1002e1300 无数据指针） | `python3 r418b_e_ptrs.py 0x2d6000 0x2e2000` |
| `r418b_e_hd.py` | 十六进制 dump 小工具（vaddr 口径） | `python3 r418b_e_hd.py 0x1009890c0 0x60` |
| `r418b_d_2d618c.txt` / `r418b_d_2d618c_tail.txt` | **U-27-D**：`r408a_fn.py 0x1002d618c 0x1002d6340` / `0x1002d6340 0x1002d66dc` 的注解反汇编（前者含 `bl 0x1001bca64` → x25 = TextAnnotation md 的定案；后者含 `0x1002d6598 ldp x21` 之后 SavedTextRow 的 #3..#10 写） | 见左 |
| `r418b_e_dfd.py.out` / `r418b_e_dfd.txt` | **U-27-E**：`r408a_scan 0x1002dfdc8` 与 `r408a_fn 0x1002dfdc8 0x1002dffbc`（body 实现：`bl 0x1002dffbc` + EdgeInsets/FrameLayout/.padding） | 见左 |

**只读复用未改动的工具/索引**：`r313_slots.py`、`r408a_fn.py`、`r408a_scan.py`、`r412c_desc.py`、`r410c_rd.py`、`r414b_proto2.txt`、`r171_fixups.pkl`、`r176_fstarts.json`、`r368_stubmap.json`、`r358_binds.json`、`r313_mdacc.json` —— 本轮全部只读，未改一行。
（本轮脚本清单结束）
