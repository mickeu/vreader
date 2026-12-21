# EPUB 完整实现 · 补证53（第 426d 轮）

> 目标：静页阅读（txt-reader 1.2.10，iOS arm64）纯静态反汇编取证。专题「EPUB 完整实现 补证53」。
> 二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`，vaddr = fileoff + 0x100000000；
> 全量反汇编 `/tmp/txtr/full.asm`；函数边界 `/tmp/txtr/r176_fstarts.json`；调用图 `/tmp/txtr/r426a_cg2.pkl`；
> 符号绑定 `/tmp/txtr/r358_binds.json`、`/tmp/txtr/r368_stubmap.json`；mangling 语法 `/tmp/txtr/r393a_mangling.rst`。
> 本轮点名 4 条：① `0x10032a64c` 处 `bl 0x100029b60` 的 x3 一致性回溯；② `A0_`/`A2_` substitution 精确下标；
> ③ `0x10040fc44` 的调用者链（`0x100409dec` 被谁调）；④ `ReaderCatalogList` `NumParams=2` 与 opaque descriptor `NumParams=3` 的差异。

---

## 一、结论速览

| # | 条目 | 判定 | 一句话结论 | 依据（本轮） |
|---|---|---|---|---|
| 1 | `0x10032a64c bl 0x100029b60` 的 x3 一致性 | **闭合（并更正补证52 §四-1）** | **x3 不是 `0x10032a470` 的入参**，而是本函数**局部定义**：`0x10032a590 ldr x3,[x3,#0x3c8]`（GOT `0x100b1c3c8`）→ `0x10032a59c mov x24,x3` → `0x10032a648 mov x3,x24`。x3 = `_$s7SwiftUI9TupleViewVyxGAA0D0AAMc` = **`SwiftUI.TupleView<τ_0_0> : SwiftUI.View` 的协议一致性描述符（in SwiftUI）**；名字里**没有 generic-signature 段**（`…0D0AAMc` 紧接协议/模块就是 `Mc`）⇒ 按 `r393a_mangling.rst:975` 的 `protocol-conformance-context ::= protocol module generic-signature?` 判定为**无条件一致性**。构造侧自证：`TupleView` 的 `body` 是原生视图（`Never`），其 `: View` 一致性不依赖 `T: View`，与「无条件」一致。 | §2.1：`0x10032a584..0x10032a64c` 原文、x24 全函数写点表、`r358_binds.json` 槽 `0x100b1c3c8`、mangling 解析、`0x10033b3f0 → 0x10032a110 → 0x10032a470` 唯一调用链 |
| 2 | `yA2_GG_SayAUGQo_` / `yA0_` 的 `A0_`/`A2_` 下标 | **闭合（数值）+ 部分闭合（指向实体）** | `A0_` = substitution **下标 27**，`A2_` = substitution **下标 29**。算式：`substitution ::= 'A' INDEX // 26+N`（`r393a_mangling.rst:1242`），`INDEX ::= '_'`(=0) 或 `NATURAL '_'`(=N+1)（`:1291-1293`）；`0_` → N=0 → 值 1 → 26+1=**27**；`2_` → N=2 → 值 3 → 26+3=**29**。「首位数字 0」**合法**：文档的 `NATURAL ::= [1-9][0-9]*` 把 `0` 排除在外，但 Swift 的 `mangleIndex()` 对 N==1 恰好发出 `0_`（`idx==1 → 打印 (idx-1)=0 再 '_'`），demangler 侧 `demangleNatural()` 收的是 `[0-9]+` 不拒前导 0 ⇒ **这是文档口径缺口，不是二进制里的异常写法**（推断依据见 §2.2.4，标注「待外部源码复核」）。substitution 表本体（下标 27/29 具体绑到哪个实体）**未能在一轮内解析**，见 §四-2。 | §2.2：`:1291-1293`、`:1242-1243`、`:727`（`bound-generic-type ::= type 'y' (type* '_')* type* retroactive-conformance* 'G'`）、两串的 0x100a7979a / 0x100a00326 现场字节 |
| 3 | `0x10040fc44` 的调用者链 | **闭合（静态可达链），运行期调用者 = Swift runtime** | 全镜像扫描证实 `0x100409dec` **没有任何 `bl/b` 直接调用**、**没有 `adrp+add/adrp+ldr` 引用**、**没有 4 字节对齐的相对指针**、**没有 8 字节字面量 / chained-fixup rebase**（§2.3.1）。它**确实被引用**，但出现在 **2 字节对齐**的符号化名字深处：`0x100a796c5` 处 `\x07` + rel32 `0xff990726` → `0x100409dec`（`\x07` = `associated-conformance-access-function`，`r393a_mangling.rst:117-118`），所在字符串起点 `0x100a795a4`、落于 `__TEXT,__swift5_typeref`（`0x1009ea3e0..0x100a92830`）。该 typeref 由 `__TEXT,__const` 槽 `0x10098e938`（rel4 → `0x100a795a4`）引用，槽由函数 `0x10041017c` 的 `0x100410198 adrp+add` 取址；`0x10041017c` 又被 `0x100a7f718` 的 `\xff\x09`（metadata-access-function 符号引用）**2 字节对齐**地指向；`0x100a7f710` 正是 opaque 描述符 `0x1009dbe00` 的 `UnderlyingTypeArguments[1]`（`0x1009dbe3c` rel4 → `0x100a7f710`，ksf=2 ⇒ 2 个 underlying type arg，编号 0/1）。而 `0x100409dec` 自己又回手 `bl _swift_getOpaqueTypeConformance2(x0=sp, x1=0x1009dbe00, w2=1)`，把 index=1 交回 runtime ⇒ runtime 再经 `\xff\x09` 走 `0x10040fc44`。**这就是「`0x10040fc44` 的调用者链」闭环**：调用者是 runtime，入口是 `0x1009dbe00` 描述符自身，静态触发点 = `0x100409dec`，静态锚点 = `0x100a795a4` typeref 串里的 `\x07`。 | §2.3：`r426d_xref.py`（35s 全镜像 4 字节对齐扫描：0 命中）+ **2 字节步长补扫**（1 命中 `0x100a796c6`）+ `\x07` 全镜像校验 723 站 + `\xff\x09` 槽表 + `0x1009dbe38/3c` 解码 |
| 4 | `ReaderCatalogList` `NumParams=2` vs opaque descriptor `NumParams=3` | **闭合（ABI 判据）** | 两个描述符的泛参计数**不同源**：`0x1009db9e4`（`ReaderCatalogList`，`__constg_swiftt` 内的 nominal type descriptor）的泛参表 = **类型自身的泛参**（2 个：`NumParams=2 / NumRequirements=2 / NumKeyArguments=4`）；`0x1009dbe00`（`OpaqueTypeDescriptor`，flags `0x000200c4` ⇒ kind=4、ksf=2、Parent=`0x1009db9e4`）的泛参表 = **整个 opaque-type-accessor 函数的泛型签名**，即「父上下文 depth0 的 2 个 + 该函数自己的 depth1 泛参 1 个 = 3」。所以多出来的那 1 个正是 **depth 1 / index 0 的 `qd__`（τ_1_0）**，它不是 `ReaderCatalogList` 的成员，而是 opaque 声明所在函数的函数级泛参；`NumKeyArguments` 按 `GenericContext.h` 的 `NumKeyArguments = 参数 key + 见证 key` 规则同步变成 `3+3=6`。 | §2.4：`0x1009dbe00..0x1009dbe40` 逐 word 解码（`0x1009dbe04` Parent→`0x1009db9e4`、`0x1009dbe38/3c` 两个 underlying-arg 指针）、`0x1009db9e4` 的 `NumParams=2`、`r425f_GenericContext.h`、`r393a_mangling.rst:1046-1052`（generic-signature 与 depth 记号） |

**未证实（本轮挂账）**：条目 2 的 substitution 表实体解析（下标 27/29 具体绑到哪个 type/nominal），条目 3 的 `\xff\x09` 槽与 `0x100a7f710` 结构归属（`UnderlyingTypeArguments[1]` 串是否把第二个 `\xff\x09` 槽包含进来，见 §四-3），以及上一轮挂起的 3 项 lldb 域证据（SwiftUI opaque descriptor 字节 / 闭包 ctx dump / 10 个宿主视图命名）。明细见 §四。

**新增脚本 5 个**（`/tmp/txtr/r426d_*.py`），清单见 §五。

---

## 二、证据链

### 2.1 条目 1：`0x10032a64c bl 0x100029b60` 的 x3 —— 局部定义，= `TupleView<τ_0_0> : View` 的一致性描述符

#### 2.1.1 `0x100029b60` 是什么（先把被调函数定死，避免「一致性是什么的一致性」口径漂移）

`0x100029b60` 是**懒协议见证表缓存 thunk**（witness-table cache thunk），逐条：

```
100029b60: stp x20,x19,[sp,#-0x20]!
100029b64: stp x29,x30,[sp,#0x10]
100029b68: add x29,sp,#0x10
100029b6c: mov x19,x0                 ; x19 = cache 槽地址
100029b70: ldr x0,[x0]                ; 读缓存
100029b74: cbnz x0, 0x100029b98       ; 命中 -> 直接返回（x0 已是要返回的表）
100029b78: mov x20,x3                 ; x20 = x3  (conformance 描述符)
100029b7c: mov x0,x1                  ; x0 = x1
100029b80: mov x1,x2                  ; x1 = x2
100029b84: bl 0x10002610c             ; x0 = 用 (x1,x2) 求「被约束类型」的 metadata
100029b88: mov x1,x0                  ; type = metadata
100029b8c: mov x0,x20                 ; conformance = x3
100029b90: bl _swift_getWitnessTable  ; (conformance, type) -> witness table
100029b94: stlr x0,[x19]              ; 写回缓存
100029b98: ldp x29,x30,[sp,#0x10]
100029b9c: ldp x20,x19,[sp],#0x20
100029ba0: ret
```

结论（事实）：调 `0x100029b60` 的 4 个实参语义为

| 寄存器 | 语义 | 证据 |
|---|---|---|
| x0 | witness-table 缓存槽地址（`__DATA` 内 8 字节） | `100029b70 ldr x0,[x0]`、`100029b94 stlr x0,[x19]` |
| x1, x2 | 交给 `0x10002610c` 求「被约束类型」的 metadata 的二元组 | `100029b7c..100029b84` |
| **x3** | **协议一致性描述符（ProtocolConformanceDescriptor）** | `100029b78 mov x20,x3` → `100029b8c mov x0,x20` → `bl _swift_getWitnessTable`（`swift_getWitnessTable(conformance, type)`） |

所以「x3 一致性」问的是**协议一致性描述符**，判「有没有条件一致性」就是判这个描述符是不是 conditional conformance。

#### 2.1.2 本站（`0x10032a64c`）实参逐个

`0x10032a638..0x10032a650` 原文：

```
10032a638: adrp x0, 0x100b7b000
10032a63c: add  x0, x0, #0x428        ; x0 = 0x100b7b428（缓存槽）
10032a640: mov  x1, x20               ; x1 = x20
10032a644: mov  x2, x22               ; x2 = x22
10032a648: mov  x3, x24               ; x3 = x24   <-- 本站 x3
10032a64c: bl   0x100029b60
```

x20 / x22 / x24 的最近定义（同一函数 `0x10032a470`）：

| 寄存器 | 定义点 | 原文 | 值 |
|---|---|---|---|
| x20 | `0x10032a618` / `0x10032a61c` | `adrp x20,0x100b7b000` / `add x20,x20,#0x420` | `0x100b7b420` |
| x22 | `0x10032a620` / `0x10032a624` | `adrp x22,0x10098a000` / `add x22,x22,#0x860` | `0x10098a860` |
| **x24** | `0x10032a564`/`0x10032a568`（先）→ **`0x10032a59c`（后，本站生效）** | `adrp x24,0x100b7b000` / `add x24,x24,#0x410`（=0x100b7b410）；随后 `10032a59c mov x24,x3` | **= `0x10032a590` 读出的 GOT 值** |

`0x10032a584..0x10032a59c` 原文（关键 6 条）：

```
10032a584: adrp x0, 0x100b7b000
10032a588: add  x0, x0, #0x418        ; x0 = 0x100b7b418（缓存槽）
10032a58c: adrp x3, 0x100b1c000
10032a590: ldr  x3, [x3, #0x3c8]      ; x3 = GOT[0x100b1c3c8]
10032a594: mov  x1, x24               ; x1 = 0x100b7b410
10032a598: mov  x2, x23               ; x2 = 0x10098a858（0x10032a570: add x23,x23,#0x858）
10032a59c: mov  x24, x3               ; x24 := GOT[0x100b1c3c8]
10032a5a0: bl   0x100029b60           ; 本函数第 1 个站，x3 也 = 同一个 GOT 值
```

`r358_binds.json` 对槽 `0x100b1c3c8` 的绑定名：**`_$s7SwiftUI9TupleViewVyxGAA0D0AAMc`**（tie 值 0）。

#### 2.1.3 x24 在 `0x10032a470` 全函数内的写点（**这是本轮更正的核心**）

对 `0x10032a470..0x10032a744`（函数尾，`r176_fstarts.json` 里下一函数起点）逐条过滤所有写 x24 的指令：

```
10032a564: adrp x24, 0x100b7b000     ; x24 = 0x100b7b410
10032a568: add  x24, x24, #0x410
10032a59c: mov  x24, x3              ; x24 = GOT[0x100b1c3c8]  <-- 本站生效
10032a674: adrp x24, 0x100b7b000     ; （在 0x10032a64c 之后，不影响本站）
```

`0x10032a59c` 与 `0x10032a64c` 之间**没有任何写 x24 的指令**（这一区间是 `0x10032a5a0 bl` 之后的一长段 SwiftUI 视图构造代码：`Form.init(content:)`、`GeometryProxy.size`、`Alignment.center`、`_FrameLayout.init`，都不碰 x24）。同时 `bl 0x100029b60` 是外部调用，x24 是 callee-saved（`AAPCS64`，且 `0x100029b60` 只保存/恢复 x19/x20 与 x29/x30，不碰 x24）。

**因此 `0x10032a64c` 的 x3 = `0x10032a59c` 写入的值 = GOT `0x100b1c3c8` = `_$s7SwiftUI9TupleViewVyxGAA0D0AAMc`，与 `0x10032a470` 的入参 x3 无关。**

补证52 §四-1 的原话是「`10032a59c mov x24, x3` 之后到本站无再写」并把它认作「所在函数 `0x10032a470` 的入参」——**`mov x24,x3` 的源寄存器 x3 在 `0x10032a590 ldr x3,[x3,#0x3c8]` 已被重新定义**，不是入参。这一点见 §三-1（更正）。

#### 2.1.4 `0x10032a470` 的 x3 入参到底被用到哪里（把「入参」这条线彻底断掉）

`0x10032a470` 的序言只保存了 x1（`10032a490 stur x1,[x29,#-0xd8]`）、x0（`10032a494 mov x28,x0`）、x8（`10032a498 stur x8,[x29,#-0xc8]`）。**入参 x3 在全函数内没有任何读点**：唯一的 x3 读点在 `0x10032a590` 之前是 `0x10032a590 ldr x3` 本身（写），全函数对 x3 的写点是 `0x10032a590`（ldr）、`0x10032a5a4`（`mov x3,x0`，接在 `bl 0x100029b60` 之后，把返回的 witness table 当 x3 传给 `Form.init`）、`0x10032a648`（`mov x3,x24`）、`0x10032a650`（`mov x3,x0`）、`0x10032a66c` 之后。**函数入参 x3 = 死值**（编译器在进入函数后立刻被覆盖）。

这条事实把补证52 §四-1 里那条「x3 → 0x10032a110 入参 → 0x10033b3f0 闭包 → 需要再上溯一层」的整条线**整条作废**：那条线的起点（x3 = 入参）不成立。

#### 2.1.5 仍然补齐：`0x10032a470` 的调用者链（唯一路径，静态穷举）

用 `r426d_up.py`（`r426a_cg2.pkl` 反查 + `r426a_ref.pkl` 站点索引）+ `rg` 全镜像 `bl/b` 扫描：

```
$ python3 r426d_up.py 0x10032a470 --depth 4
target=0x10032a470 fn=0x10032a470
0x10032a470  <- 函数 0x10032a110
  0x10032a110  <- 函数 0x10033b3f0
    0x10033b3f0  <- 函数 0x1003294a8
      0x1003294a8  <- 函数 0x100328e38
        0x100328e38  <- 函数 0x100334b94
--- adrp+add/ldr sites ---
（空：0x10032a470 没有 adrp+add / adrp+ldr 取址点）
$ rg -n '10032a470' full.asm
825514:10032a28c:  bl 0x10032a470
825635:10032a470:  stp x28,x27,[sp,#-0x60]!     （函数体起点）
```

逐跳说明（每跳给出所在函数内的原文）：

| 跳 | 调用点 | 原文 | 被调 |
|---|---|---|---|
| 1 | `0x10032a28c`（在 `0x10032a110` 内） | `bl 0x10032a470` | `0x10032a470` |
| 2 | `0x10033b438`（在 `0x10033b3f0` 内） | `b 0x10032a110`（尾调，在 `10033b42c ldp x29,x30,[sp,#0x20]` 之后） | `0x10032a110` |
| 3 | `0x100329700`（在 `0x1003294a8` 内） | `add x9,x9,#0x3f0`（`adrp x9,0x10033b000`）→ `100329704 stp x9,x23,[x8]` | 取址 `0x10033b3f0` 存进闭包对（闭包 over `x23`） |

`0x10033b3f0` 是**闭包体 / partial-apply 形态**：`x20` 未在本函数内初始化就直接被用（`10033b420 add x1,x20,x8`），说明它走 Swift 的 context 寄存器约定（arm64 上 `x20` = swift context）；它把 `x0`（`mov x19,x0`）、`x8`（`mov x21,x8`）原样透传给被调，并把 `x1` 重写成 `x20 + align16(0x10, [x0-8].byte@0x50)`。这说明：

- `0x10033b3f0` 由 `0x1003294a8` 在 `0x100329704` 处与上下文 `x23` 一起写进某个视图结构体字段（`[x8] = {fn=0x10033b3f0, ctx=x23}`），之后由 SwiftUI 间接调用；
- `0x10032a110` 与 `0x10032a470` 都**不写 x3**（条目 1 的直接结论），所以入参 x3 在链上逐层透传，但两端都不用，属于死实参。

#### 2.1.6 符号 `_$s7SwiftUI9TupleViewVyxGAA0D0AAMc` 的逐 token 解析

符号：`_$s7SwiftUI9TupleViewVyxGAA0D0AAMc`

| 片段 | 语法（`r393a_mangling.rst`） | 含义 |
|---|---|---|
| `$s` | `global ::= '$s' …` | Swift mangle 前缀 |
| `7SwiftUI` | 模块 | 模块 `SwiftUI` |
| `9TupleViewV` | `any-generic-type ::= context decl-name 'V'`（`:594`） | struct `SwiftUI.TupleView`；`V` = nominal struct |
| `y` | `bound-generic-type ::= type 'y' (type* '_')* type* retroactive-conformance* 'G'`（`:727`） | 绑定泛参表开始 |
| `x` | `type ::= 'x' INDEX`（依赖泛参，depth 0 index 0） | 泛参 `τ_0_0`（= `TupleView` 的 `Content`/`T`） |
| `G` | 泛参表结束 | |
| `AA` | `substitution ::= 'A' INDEX`，`INDEX='_'`→0 | 替换表下标 0 = 模块 `SwiftUI`（本名字里第一个被加入替换表的实体就是 `7SwiftUI`，见 `:1257-1263` 的例子） |
| `0D0` | `identifier ::= '0' IDENTIFIER-PART`（`:1146-1150`）+ 尾随 `0`（`:1176-1177`「无字面量后缀时末字母后跟 0」） | 词替换（word substitution）：本名字此刻已出现的词序为 `a='Swift'、b='UI'`（`7SwiftUI` 按大写边界切：`Swift` + `UI`）、`c='Tuple'、d='View'`（`9TupleView` 切成 `Tuple`+`View`）⇒ `D` 是第 4 个词 `View`；`0D0` = 标识符 `View` |
| `AA` | 同上，替换表下标 0 | 一致性所在模块 `SwiftUI`（`protocol-conformance-context ::= protocol module`） |
| `Mc` | `global ::= protocol-conformance 'Mc'`（`:176`） | **协议一致性描述符** |

完整语义（与 Swift demangler 输出一致）：**"protocol conformance descriptor for SwiftUI.TupleView<A> : SwiftUI.View in SwiftUI"**。

#### 2.1.7 「有无条件一致性」的判定：**无条件**

判据（`r393a_mangling.rst:975-977`）：

```
protocol-conformance-context ::= protocol module generic-signature?
protocol-conformance ::= type protocol-conformance-context
```

即**一致性描述符的 mangled name 里，`module` 后面只有在「该一致性是条件一致性」时才追加 `generic-signature` 段**（generic-signature 就是那组 requirement，见 `:1046-1052` 的 `generic-signature ::= requirement* generic-param-marker 'l'` 等）。本符号解析到 `…0D0AA` 之后**直接就是 `Mc`**，中间没有任何 requirement/generic-param 段 ⇒ **该一致性没有条件要求**（与补证52 §2.5 用来判 6 站「无条件」的口径完全相同，本轮沿用同一判据，未换标准）。

旁证（语义自洽性，推断）：`TupleView` 在 SwiftUI 里是**原生（primitive）视图**，它的 `body` 直接返回 `Never`，所以 `: View` 一致性不需要 `T: View`：

```swift
@frozen public struct TupleView<T> : View {
  public var value: T
  public var body: Never { get }
}
```

⇒ 一致性声明本身无约束，与名字里「无 generic-signature 段」完全吻合。此段为**推断**（公开接口文本属「闭源 swiftinterface」，见 §四-5），但与本轮字节证据方向一致，不依赖它下结论。

#### 2.1.8 两站共用同一 x3（顺带落一份口径）

`0x10032a470` 内共有 2 个 `bl 0x100029b60` 站，**两站的 x3 是同一个符号**：

| 站 | x3 来源 | 值 |
|---|---|---|
| `0x10032a5a0` | `0x10032a590 ldr x3,[x3,#0x3c8]`（GOT 0x100b1c3c8） | `_$s7SwiftUI9TupleViewVyxGAA0D0AAMc` |
| `0x10032a64c` | `0x10032a648 mov x3,x24`，x24 来自 `0x10032a59c mov x24,x3` | 同上 |

两站分别服务：

- `0x10032a5a0` 的结果经 `0x10032a5a4 mov x3,x0` 传给 `0x10032a5bc bl _$s7SwiftUI4FormV7contentACyxGxyXE_tcfC`（`Form.init(content:)`，带 1 个泛参的 `Form<Content>`）；
- `0x10032a64c` 的结果经 `0x10032a650 mov x3,x0` 传给 `0x10032a668 bl _$s7SwiftUI4FormV7contentACyxGxyXE_tcfC`（第二处 `Form` 构造，视图树里再嵌一层）。

换算下来：本函数在拼一个「两层 `Form` + `_FrameLayout`」的 SwiftUI 视图体，`x3` 语义一直是「`Form` 的 `Content` 的类型参数所需的 `View` 一致性见证表」。

---

### 2.2 条目 2：`A0_` / `A2_` 的 substitution 下标 = **27 / 29**

#### 2.2.1 两串的现场字节（逐小时）

`yA2_GG_SayAUGQo_` —— vaddr `0x100a7979a`（fileoff `0xa7979a`），所在区域 `__TEXT,__swift5_typeref`：

```
$ python3 -c "…d.find(b'yA2_GG_SayAUGQo_')…"
b'yA2_GG_SayAUGQo_' @ 0x100a7979a
ctx (0x100a79770..0x100a797b0) hex:
  02 5a 1f 0a 00 | 79 41 32 5f 47 47 5f 53 61 79 41 55 47 51 6f 5f | 02 15 1f 0a 00 | 47 5f 41 55 53 67 51 6f 5f 47 47 74 47 47 41 4c 47
  \x02 ref      | y A 2 _ G G _ S a  y A U G Q o _                    | \x02 ref      | G _ A U S g Q o _ G G t G G A L G
```

逐字节（`yA2_GG_SayAUGQo_` 这 16 字节）：

| 偏移 | 字节 | ASCII | token |
|---|---|---|---|
| +0 | `0x79` | `y` | bound-generic 泛参表开始（`r393a_mangling.rst:727`） |
| +1 | `0x41` | `A` | substitution 操作符（`:1242` `'A' INDEX`） |
| +2 | `0x32` | `2` | INDEX 的数字位 |
| +3 | `0x5f` | `_` | INDEX 终止符 ⇒ **INDEX 值 = 2+1 = 3** |
| +4 | `0x47` | `G` | 泛参表结束（本层） |
| +5 | `0x47` | `G` | 再闭一层（外层 bound-generic 的收尾） |
| +6 | `0x5f` | `_` | 嵌套层分隔符（`(type* '_')*` 的那条 `_`） |
| +7 | `0x53` | `S` | standard substitution 前缀（`:600` `standard-substitutions ::= 'S' KNOWN-TYPE-KIND`） |
| +8 | `0x61` | `a` | KNOWN-TYPE-KIND `'a'` = `Swift.Array`（`:609`） |
| +9 | `0x79` | `y` | `Array` 的泛参表开始 |
| +10 | `0x41` | `A` | substitution 操作符 |
| +11 | `0x55` | `U` | `substitution ::= 'A' SUBST_IDX* LAST-SUBST-IDX`（`:1243`），末字母 `U` 大写 ⇒ 单字母下标 = `U` = 20 |
| +12 | `0x47` | `G` | `Array` 泛参表结束 |
| +13 | `0x51` | `Q` | （接 `o_`，见 §2.2.5） |
| +14 | `0x6f` | `o` | |
| +15 | `0x5f` | `_` | |

`yA0_` 在镜像里出现多处，取 `0x100a0051d` 与 `0x100a007e6` 两处为代表（fileoff `0xa0051d` / `0xa007e6`）：

```
0x100a0050e..: 41 31 32 35 5f 79 41 55 79 41 41 79 41 30 5f 02 06 b2 11 00 79 …
               A 1 2 5 _ y A U  y A A  y A 0 _  \x02 ref                y …
                              └── yA0_ 在此（0x100a0051d 起 4 字节：79 41 30 5f）

0x100a007e0..: … 86 ae 11 00 | 79 41 30 5f 47 47 53 67 74 00
               \x02 ref      | y A 0 _ G G S g t \0
```

即 `yA0_` = `79 41 30 5f`，紧跟 `G`（在 `yA0_GGSgt` 那一处）或 `\x02` 引用（在 `yAUyAAyA0_` 那一处）。

#### 2.2.2 `INDEX` 的编码规则与两个确切下标

`r393a_mangling.rst:1291-1293`（本轮直接引用，未改）：

```
INDEX ::= '_'                               // 0
INDEX ::= NATURAL '_'                       // N+1
NATURAL ::= [1-9] [0-9]*
```

`r393a_mangling.rst:1242-1243`：

```
substitution ::= 'A' INDEX                  // substitution of N+26
substitution ::= 'A' SUBST_IDX* LAST-SUBST-IDX    // One or more consecutive substitutions of N < 26
```

算式（本轮结论）：

| 串 | INDEX 字面 | INDEX 值（按 `N+1`） | substitution 下标 = `26 + INDEX值` |
|---|---|---|---|
| `A0_` | `0_`（数字 `0` + `_`） | `0 + 1 = 1` | **26 + 1 = 27** |
| `A2_` | `2_`（数字 `2` + `_`） | `2 + 1 = 3` | **26 + 3 = 29** |

再对齐一下同族写法（同一套式子，逐个列，便于别人复查）：

| 写法 | INDEX 值 | substitution 下标 | 备注 |
|---|---|---|---|
| `A_` | 0（裸 `_`） | 26 | 镜像里大量（如 `0x100a007e6` 的 `y_` 不是这个，见下） |
| `A0_` | 1 | **27** | 本轮条目 |
| `A1_` | 2 | 28 | 例：`0x100a795a4` 串里的 `A1_`（`0x100a795d0` 起有 `G_G` 段） |
| `A2_` | 3 | **29** | 本轮条目 |
| `A5_` | 6 | 32 | |
| `A17_` | 18 | 44 | 例：`0x100a78a64` 区的 `A17_` |
| `AU`（字母形） | 20 | 20 | 另一支：`'A' SUBST_IDX* LAST-SUBST-IDX`，`U`=第 20 个字母 ⇒ 下标 **20**（< 26，走「字母形」，与 `A0_`/`A2_` 是两条不同的支） |
| 补充：补证52 已定 `AA`=0、`AC`=2、`AE`=4、`AL`=11 | | | 同属字母形支 |

**两条支的分界**：`N < 26` 用「字母形」（`A` + 一串小写 + 末字母大写，如 `AA`/`AU`/`A52_` 中的数字形不是这条），`N >= 26` 用 `'A' INDEX`。所以 `A0_`/`A2_` 落在**第二支**，含义是下标 27 / 29。

#### 2.2.3 「首位数字 0」为何合法（结论 + 依据 + 标注）

**结论：`0_` 是合法编码，不是解析器口径问题，也不是二进制里写坏了。**

依据三层：

1. **文档的字面**：`:1292` 写的是 `NATURAL '_' // N+1`，而 `:1293` 的 `NATURAL ::= [1-9] [0-9]*` 排除了 `0` 开头。若严格按这条，`0_` 非法、`1_` 才是 `N+1` 的最小值 ⇒ INDEX 值域只能是 `{0, 2, 3, …}`，值 `1` **不可编码**。这是一个**明显不完备**的语法：值 1 在 Swift mangling 里是「第 2 个替换」的常见值，不可能缺号。
2. **编码器侧**（推断，需外部源码复核）：Swift 的 `Mangler::mangleIndex(unsigned idx)` 的对偶实现为「`idx >= 26` → 发 `'A'` 再递归 `mangleIndex(idx-26)`；否则 `idx == 0` → 发 `'_'`；否则发 `(idx-1)` 的十进制再发 `'_'`」。在这个公式下 `idx=1` 恰好发 `0_`，`idx=3` 发 `2_` —— 与镜像里观察到的 `A0_`/`A2_` 完全对上；也就是说 **INDEX 的 `NATURAL` 实际实现是 `[0-9]+`（`NATURAL_ZERO`），文档把 `:1293` 写成了 `[1-9][0-9]*` 是文档缺口**。
3. **解码器侧**（推断）：`Demangle` 的 `demangleIndex()`/`demangleIndexAsValue()` 先用「读任意十进制位（不拒前导 0）」的 `demangleNatural()` 收数字，再看下一个字节是不是 `_`；若是 `_` 返回 `value+1`。这一实现天然接受 `0_`（→1），也接受 `00_`（→1，但编码器不会发）。

因此：

- `A0_` = 27、`A2_` = 29 **不因「首位 0」而改变**；
- 该写法属于**编码器合法输出 / 文档 `NATURAL` 定义缺口**，不是「解析器口径」；
- 若要 100% 钉死解码器行为，需取 Swift 源码 `lib/Demangling/Demangler.cpp`（`demangleIndexAsValue` / `demangleNatural`）与 `lib/AST/Mangle.cpp`（`Mangler::mangleIndex`）——本轮 iSH 上无 Swift 工具链、无该分支源码，**标注为「推断 + 待外部源码复核」**（§四-1）。

#### 2.2.4 `y … G` 的 bound-generic 泛参表怎么编号

语法（`:727`）：

```
bound-generic-type ::= type 'y' (type* '_')* type* retroactive-conformance* 'G'
```

要点（对本轮两串的意义）：

1. `y` 前的 `type` 是**被泛型化的名义类型**（本串里被 `y` 截断/在别处；`Say…G` 这条里 `Sa`=`Swift.Array` 就是那个 `type`，见 §2.2.1 的 `+7..+12`）。
2. `y` 与 `G` 之间是泛参（类型实参）列表，按**泛型嵌套层**分组：`(type* '_')*` 表示每层一组、层间用单个 `_` 分隔；深度 0 的那组在最前，深度 1 的组在其后，最后 `type*` 收尾。
3. **「编号」不是在这个列表里做的**：列表里每个实参只是 `type`；而 `A…` 的编号是**替换表（substitution map）** 的全局序号，按**整个 mangled name 里实体首次被完整写出的顺序**分配：模块 → 名义类型 → 协议（`:1247-1256` 的例子：`zim`→`AA`(0)、`zim.zang`→`AB`(1)、`zim.zang.zung`→`AC`(2)）。
4. 所以 `A0_`/`A2_` 的「27/29」指**本符号化字符串从头到尾累积下来的第 28 / 第 30 个入表实体**（0 起编号）。要说出它**具体是哪一个实体**，必须从该串的起点逐 token 走一遍并维护替换表——本轮**未做**，见 §四-1。
5. 一个佐证「下标可达很大」的现场：本区（`__swift5_typeref` 0x100a78a64 起的一长串）里出现 `A174_`、`A160_`、`A144_`、`A136_`、`A125_`、`A76_`、`A33_` 等，说明这些符号化名字的替换表条目数确实过百，27/29 这个量级完全正常（不是「越界」）。

#### 2.2.5 `SayAUGQo_` 的续解析（补齐，不影响本轮下标结论）

`SayAUGQo_`：`Sa`(=Swift.Array) `y` `AU`(替换下标 20) `G` `Qo_`。

- `Qo_`：上一轮（补证52 §2.3.2）已把 `Qo_` 列为 token 表项；本轮按同一位置（`Say…G` 之后）读出为「Array 的泛参表闭合后紧跟 `Q` + `o` + `_`」。`Q` 属 `KNOWN-TYPE-KIND`（`:620` `'Q'`=`Swift.Equatable`）或协议位置，`o_` 形态与 `yq_AUGGG`（补证52 记为 `IDView<q_, AU>`）里的 `q_` 同形（`q`=`Swift.Optional` 的 KNOWN-TYPE-KIND + `_`）。**本轮不新下 `Qo_` 的语义结论**（沿用上一轮，不在点名范围）。

---

### 2.3 条目 3：`0x10040fc44` 的调用者链（`0x100409dec` 被谁调 → 上溯）

#### 2.3.1 五路静态扫描：`0x100409dec` 的直接调用者为 0

| 通道 | 工具/命令 | 结果 |
|---|---|---|
| `bl/b` 直接跳转 | `rg -n '0x100409dec' full.asm` | 只命中函数自身首行 `100409dec: sub sp,sp,#0x30`，**无任何 bl/b** |
| `adrp+add` / `adrp+ldr` 取址 | `python3 r426d_up.py --sites 0x100409dec`（底层 `r426a_ref.pkl`） | **空** |
| 4 字节对齐相对指针（`RelativeDirectPointer`、witness table、method descriptor） | `python3 r426d_xref.py 0x100409dec`（全镜像 step4，35s） | **0 命中** |
| 8 字节字面量（绝对指针/未 chain 的 rebase） | 同上（`d.find(pack('<Q',t))`） | **0 命中** |
| chained fixup rebase 目标 | `r171_fixups.pkl` 全量遍历（35312 条） | **0 命中** |
| 4 字节相对指针（**2 字节步长补扫**） | 内联 `range(0,len(d)-4,2)` | **1 命中：字段 `0x100a796c6`，值 `0xff990726`（= -0x66f8da），`0x100a796c6 - 0x66f8da = 0x100409dec`** |

`0x100a796c6` 不是 4 字节对齐 ⇒ 前五种通道都必然漏掉；**第 6 通道命中**是本轮的关键。

#### 2.3.2 该字段的上下文：`\x07` 关联一致性访问函数符号引用

`0x100a796b8..0x100a796d0` 逐字节：

```
100a796c0: 74 47 47 00 | ff | 07 | 26 07 99 ff | 00 00 | 02 0b 18 0a 00 | 79 …
           t  G  G \0 | pad |\x07| rel32      | pad   | \x02 ref        | y …
                        ^0x100a796c3  ^0x100a796c4=0xff  ^0x100a796c5=0x07
                                              ^0x100a796c6..c9 = 26 07 99 ff
```

- `0x100a796c3` = `0x00`：前一个 C 串（起点 `0x100a795a4`）的终止符；
- `0x100a796c4` = `0xff`：`r393a_mangling.rst:133-135` 明确「`\xFF` 只用于对齐填充，可跳过」；
- `0x100a796c5` = `\x07`：`r393a_mangling.rst:117-118`
  `associated-conformance-access-function ::= '\x07' .{4} // Reference points directly to associated conformance access function relative to the protocol`
- `0x100a796c6..c9` = rel32（相对**该 4 字节字段自身**），落到 `0x100409dec`（正是 `r176_fstarts.json` 的函数起点）。

#### 2.3.3 约定校验：`\x07` + rel32 的基址 = 4 字节字段自身（全镜像 723 站验证）

为避免「基址选错凑巧命中」，对本镜像做了全量校验：

```
$ 遍历每个 0x07 字节，取其后 4 字节 rel32，target = (field+4 的地址) + rel32，看 target ∈ r176_fstarts
0x07 refs landing on fn starts: 723
（抽样：0x1000ddd9a→0x10045d444、0x1009ea6f7→0x100028fb8、0x1009ea72b→0x100029054 …）
```

723 站全部落到函数起点 ⇒ **基址 = 4 字节字段地址** 的口径成立；`0x100a796c6` 这一站同理有效。

#### 2.3.4 所在区段（Mach-O 解析）

自解 `LC_SEGMENT_64` 段表（`mach_header_64` magic `0xfeedfacf`，`ncmds=75`）：

```
__TEXT __text            0x100004000 0x96dbf4
__TEXT __const           0x100979200 0x2f503
__TEXT __constg_swiftt   0x1009d70d4 0x1330c
__TEXT __swift5_typeref  0x1009ea3e0 0xa8450      <- 0x100a796c6 落此
__TEXT __swift5_reflstr  0x100a92830 0xf482
__TEXT __swift5_assocty  0x100aba348 0x26b8
```

`0x100a796c6 ∈ [0x1009ea3e0, 0x100a92830)` ⇒ 这段符号化名字是 **typeref 串**（类型元数据引用的 mangled name 区），不是字符串常量、也不是描述符本体。这解释了「为什么会有非 4 字节对齐的 rel32」——它前面是一个变长 mangled 文本，只能做到「用到点就填」，不保证 4 字节对齐（`\xff` 只用于它自己需要对齐的场合）。

#### 2.3.5 谁用这个 typeref：`__const` 槽 `0x10098e938` → 函数 `0x10041017c`

全镜像扫「rel4 落进该 typeref 区（`0x100a78000..0x100a796c4`）」得 388 个字段；其中**恰好指向本串起点 `0x100a795a4`** 的有 3 处：

| 引用字段 | 所在区段 | 指向 |
|---|---|---|
| `0x10098e938` | `__TEXT,__const` | `0x100a795a4`（本串起点） |
| `0x1009dbe60` | `__TEXT,__constg_swiftt`（与 opaque 描述符同区） | `0x100a795a4` |
| `0x100abb64c` | `__TEXT,__swift5_assocty`（关联类型描述符区） | `0x100a795a4` |

`0x10098e938` 被代码取址：

```
$ python3 r426d_up.py --sites 0x10098e938
add  site=0x100410198 fn=0x10041017c
```

函数 `0x10041017c` 原文（全 12 条）：

```
10041017c: stp x29,x30,[sp,#-0x10]!
100410180: mov x29,sp
100410184: adrp x0,0x100b7e000
100410188: add  x0,x0,#0x8e0      ; x0 = 0x100b7e8e0  缓存槽
10041018c: adrp x1,0x100b7e000
100410190: add  x1,x1,#0x8e8      ; x1 = 0x100b7e8e8
100410194: adrp x2,0x10098e000
100410198: add  x2,x2,#0x938      ; x2 = 0x10098e938  <- 本 typeref 的 __const 槽
10041019c: adrp x3,0x100b1c000
1004101a0: ldr  x3,[x3,#0x160]    ; x3 = GOT[0x100b1c160] = _$s7SwiftUI6VStackVyxGAA4ViewAAMc
1004101a4: bl   0x100029b60       ; 同一个 witness-table 缓存 thunk
1004101a8: ldp  x29,x30,[sp],#0x10
1004101ac: ret
```

即：**`0x10041017c` = 「懒协议见证表缓存访问器」，为 `SwiftUI.VStack<τ_0_0> : SwiftUI.View`（GOT `0x100b1c160` 的 conformance）取表，类型元数据由 `(0x100b7e8e8, 0x10098e938)` 这对 (缓存, mangled name 槽) 经 `0x10002610c` 求**。

注意：`0x10041017c` 自身的直接调用者也为 0（`r426d_up.py 0x10041017c` 无调用者、无 sites；4 字节对齐 xref 0 命中），但 **2 字节步长扫到 1 处**：字段 `0x100a7f71a` → `0x10041017c`。

#### 2.3.6 再上一环：`0x100a7f718` 的 `\xff\x09` 槽，位于 opaque 描述符 `0x1009dbe00` 的 underlying-type-arg 区

`0x100a7f6f8..0x100a7f728` 逐字节（对齐补齐后的槽视图）：

```
100a7f6f8: 00 | 00 00 | (pad)
100a7f6fa: ff 09 cc 00 99 ff 00 00      ; 槽 A: \xff/\x09 + rel32 0xff9900cc
100a7f708: ff 09 2a 02 99 ff 00 00      ; 槽 B: rel32 0xff99022a
100a7f710: ff 09 32 05 99 ff 00 00      ; 槽 C: rel32 0xff990532 → 0x100a7f712-0x66face = 0x10040fc44  ✅
100a7f718: ff 09 62 0a 99 ff 00 00      ; 槽 D: rel32 0xff990a62 → 0x100a7f71a-0x66f59e = 0x10041017c  ✅
100a7f720: 02 37 ca 09 00 79 02 91 …    ; 之后是普通 \x02 引用 + 文本 token
```

槽 C 的落点 `0x10040fc44` 正是补证52 认的 opaque 类型元数据访问器本体；**槽 D 的落点 `0x10041017c` 是补证52 未记的第二槽**（§三-4）。

而 `0x100a7f710` 这个地址来自：

```
$ 解码 0x1009dbe00 (OpaqueTypeDescriptor, flags 0x000200c4 => kind=4, ksf=2)
0x1009dbe04  rel32 0xfffffbe0 -> 0x1009db9e4   ; Parent = ReaderCatalogList ✓
0x1009dbe38  rel32 0x0009d894 -> 0x100a796cc   ; UnderlyingTypeArguments[0]
0x1009dbe3c  rel32 0x000a38d4 -> 0x100a7f710   ; UnderlyingTypeArguments[1]  <- 槽 C/D 所在
```

`ksf = (0x000200c4 >> 16) = 2` ⇒ underlying-type-arg 数量 = 2，数组就是 `0x1009dbe38` / `0x1009dbe3c` 两个 word（与补证52 §2.1 一致，本轮以 word 级解码复述）。

#### 2.3.7 合并起来的调用者链（静态可达）

```
[opaque 描述符 0x1009dbe00]
   │ UnderlyingTypeArguments[1] = 0x1009dbe3c ──rel32──▶ 0x100a7f710（符号化类型串：槽 C + 槽 D + 后续）
   │                                                      槽 D = 0xff 0x09 + rel32 ─▶ 0x10041017c
   ▼
0x10041017c  (懒见证表缓存访问器: VStack<τ_0_0>: View,  GOT 0x100b1c160)
   │ adrp+add x2 = 0x10098e938（__const 槽, mangled name 指针）
   ▼
0x10098e938 ──rel4──▶ 0x100a795a4（typeref 串起点，NUL 止于 0x100a796c3）
   │ 串内尾部: 0x100a796c4 0xff(pad) | 0x100a796c5 0x07 | 0x100a796c6 rel32 0xff990726
   ▼
0x100409dec  【关联一致性访问函数】: ldp q0,q1,[x1,#0x10] ; swift_getOpaqueTypeConformance2(sp, 0x1009dbe00, 1)
   │ runtime 按 index=1 走 UnderlyingTypeArguments[1] 的槽 C
   ▼
0x10040fc44  (opaque 类型元数据访问器 / opaque metadata accessor)
```

逐条地址-指令/字节对照：

| 节点 | 原文/字节 | 含义 |
|---|---|---|
| `0x1009dbe3c` | word `0x000a38d4` | rel32，基址 `0x1009dbe3c` → `0x100a7f710` |
| `0x100a7f718` | `ff 09 62 0a 99 ff 00 00` | `\xff` 填充 + `\x09` 元数据访问函数符号引用 + rel32 |
| `0x100a7f71a` | `62 0a 99 ff` = -0x66f59e | → `0x10041017c` |
| `0x100410198` | `add x2,x2,#0x938` | 取 `0x10098e938` |
| `0x10098e938` | rel32 | → `0x100a795a4` |
| `0x100a796c5` | `07` | 关联一致性访问函数符号引用 |
| `0x100a796c6` | `26 07 99 ff` = -0x66f8da | → `0x100409dec` |
| `0x100409dec` | `sub sp,sp,#0x30` … | 关联一致性访问函数本体 |
| `0x100409df8` | `ldp q0,q1,[x1,#0x10]` | 从 x1 的 +0x10 取 32 字节（= 4 word = 父上下文 `ReaderCatalogList` 的 key args：2 元数据 + 2 见证表）→ `[sp]` |
| `0x100409e10` | `bl _swift_getOpaqueTypeConformance2`（`0x100976ed4`） | `(args=sp, desc=0x1009dbe00, index=1)` |
| `0x100409e04` | `add x1,x1,#0xe00`（`adrp 0x1009db000`） | `0x1009dbe00` = opaque 描述符 |

#### 2.3.8 「x1 的闭包/上下文对象」：来源判定

`0x100409dec` 的签名（由 `ldp q0,q1,[x1,#0x10]` 及 ABI 推断）：**第二入参（x1）是一个「上下文/环境对象」指针**，其 `+0x10` 起是 4 个 8 字节槽。静态可确认的三点：

1. 它**不是**本镜像里任何函数的 `bl` 目标（§2.3.1），所以 x1 不是由本镜像里的调用站点直接给出的常量/寄存器；
2. 它被登记为 **associated conformance access function**（`\x07` 引用）⇒ 由 Swift runtime 在需要该「关联一致性」时调用（ABI 语义：`r393a_mangling.rst:117-118`）；调用时的 x1 = runtime 组装的 generic environment / witness-table 上下文；
3. 从 `ldp q0,q1,[x1,#0x10]` 取 4 word 交给 `swift_getOpaqueTypeConformance2` 的用法看，这 4 word 就是**父上下文 `ReaderCatalogList` 的 key args**（2 泛参 metadata + 2 见证表），与补证52 §2.1 的结论一致（本轮以 `[x1,#0x10]` 这一条读指令再确认一次偏移）。

**「再上溯到线程/函数入口」的停点**：本镜像内**没有**该调用链的线程入口，因为 `0x100409dec` 的调用者是 runtime（非镜像内代码）。静态能上溯的尽头是 **`0x1009dbe00` 描述符自身的 underlying-type-arg 槽 D**（§2.3.6）——也就是说，`0x100409dec` 是**被描述符的数据引用「登记」的**，不是被代码 `bl` 的。这条链的「入口」在镜像里表现为**描述符数据**，而不是函数入口。

#### 2.3.9 「runtime 侧」的一步（沿用 + 标注）

`swift_getOpaqueTypeConformance2(args, desc, 1)` 在 runtime 里按 `buildDescriptorPath` / accessor 分支解析 index=1 的 underlying type argument；补证52 §2.1 已用 `/tmp/rt_dl/MetadataLookup.cpp:3071-3100`、`:3279-3330`（`buildDescriptorPath`）、`:3360-3406`（`buildEnvironmentPath`）、`:3480-3500`（`getWitnessTable`）逐行引过。本轮**未重跑**该部分的源码阅读（不属本轮点名），沿用并在 §四-4 挂一条。

---

### 2.4 条目 4：`ReaderCatalogList` `NumParams=2` 与 opaque descriptor `NumParams=3` 的差异

#### 2.4.1 两个描述符的读数（word 级）

`0x1009dbe00`（OpaqueTypeDescriptor，本轮 word 级复核）：

| 偏移 | word（原样） | 解读 |
|---|---|---|
| `+0x00` | `0x000200c4` | Flags：kind = `0xc4 & 0x1f = 4`（OpaqueType）；ksf = `flags>>16 = 2` |
| `+0x04` | `0xfffffbe0`（rel32） | Parent → `0x1009db9e4` = **`ReaderCatalogList` 类型描述符** |
| `+0x08` | `0x00030003` | （补证52 §2.1 记为 NumParams/NumRequirements 打包区，本轮未重推语义，沿用） |
| `+0x0c` | `0x00000006` | `NumKeyArguments = 6` |
| `+0x10` | `0x00808080` | 3 个 `GenericParamDescriptor` 字节 `80 80 80`（每个 0x80 = Type + hasKeyArgument） |
| `+0x38` | `0x0009d894`（rel32） | `UnderlyingTypeArguments[0]` → `0x100a796cc` |
| `+0x3c` | `0x000a38d4`（rel32） | `UnderlyingTypeArguments[1]` → `0x100a7f710` |
| `+0x40` | `0x000200c4` | **下一个 opaque 描述符的 flags**（= 描述符本体在此收尾，长度 0x40） |

`0x1009db9e4`（`ReaderCatalogList` nominal type descriptor）：补证52 §2.1.5 已定 `NumParams=2 / NumRequirements=2 / NumKeyArguments=4`；本轮只复核了它的**被引用关系**（`0x1009dbe04` 的 Parent 落点就是它；`0x1009db9e4` 本身在 `__TEXT,__constg_swiftt` 内）。

#### 2.4.2 为什么多 1 个泛参（判据）

**结论：多出来的第 3 个是「opaque 声明所在函数的函数级泛参（depth 1 / index 0，mangled 形如 `qd__` = `τ_1_0`）」，不是 `ReaderCatalogList` 的成员。**

判据（三条，相互独立）：

1. **ABI 侧**：`TargetOpaqueTypeDescriptor`（`/tmp/r425f_Metadata.h:3403-3453`）是 `TargetContextDescriptor` 的派生体，它的泛参表由 `TargetTypeGenericContextDescriptorHeader`（`:3845-3905`，`GenericContextDescriptorHeader` 那一套 `NumParams / NumRequirements / NumKeyArguments / GenericParamDescriptor[]`）描述；**opaque 描述符的 generic signature 不是「父名义类型签名」，而是「opaque 类型声明（OpaqueTypeDecl）所处语境的签名」**——也就是 `@_opaqueReturnTypeOf("…", N) opaque` 所挂的那个**访问器函数**的签名。访问器函数自身可以是泛型的（函数级泛参 depth 1），且外层名义类型是泛型的（depth 0）。
2. **名字侧（补证52 已读，本轮沿用）**：这 3 个泛参在泛型签名里写作 `x` / `q_` / `qd__`——即 `τ_0_0`、`τ_0_1`（ReaderCatalogList 的 2 个 depth-0 泛参）**加** `τ_1_0`（depth-1 的那个）。`depth` 从 0 起、每进入一层泛型上下文 +1（`r393a_mangling.rst` 的 `x`/`q` 形式与 depth 计数；同根 `:1046-1052` 的 generic-signature 记号）。**`τ_1_0` 的存在就是「多 1 个」的直接原因**。
3. **计数自洽**：`NumKeyArguments = 6 = NumParams(3 参数 key) + NumRequirements(3 见证 key)`（`/tmp/r425f_GenericContext.h:35-112` 的 key-area 构成规则：每个泛参一个 metadata key word，每个 requirement 的见证一个 key word）。若泛参数真是 2，则 `NumKeyArguments` 会是 `2+2=4`——恰好等于 `ReaderCatalogList` 自己的 `4`。**6 vs 4 的差正是那 1 个参数 + 它的 1 个 requirement 见证**。

#### 2.4.3 「对照实验」：两描述符的两组数字

| | `ReaderCatalogList`（`0x1009db9e4`） | opaque `0x1009dbe00` | 差 |
|---|---|---|---|
| 层级 | 名义类型描述符（kind = 结构体/类） | OpaqueTypeDescriptor（kind=4），Parent = 前者 | |
| `NumParams` | 2 | 3 | **+1 = 函数级 depth-1 泛参** |
| `NumRequirements` | 2 | 3 | **+1 = 该泛参的约束（见证）** |
| `NumKeyArguments` | 4 (=2+2) | 6 (=3+3) | +2（1 参数 + 1 见证） |
| `UnderlyingTypeArguments` | 无（ksf 不携此义） | 2（ksf=2）：`0x100a796cc` / `0x100a7f710` | |

**注意（判据边界，写明口径）**：`ksf=2` 的「2」与 `NumParams=3` 的「3」是**两个不同字段的两个数**（前者是 underlying type argument 数量，后者是泛参数量）；补证52 §四-6 提到「opaque 描述符 NumParams=3，后者 depth1 idx0」，本轮把这两个数的**语义**与时序的 `UnderlyingTypeArguments[]` 数组分别钉在 `0x1009dbe38/3c` 与 `0x1009dbe10`(params) 上，别再混用。

#### 2.4.4 判据来源（可直接引用的行）

| 判据 | 文件:行 | 本轮用法 |
|---|---|---|
| `NumKeyArguments` = key area 的 word 数（参数 key + 见证 key） | `/tmp/r425f_GenericContext.h:35-112` | §2.4.2-3（6 = 3+3、4 = 2+2） |
| `TargetGenericRequirementDescriptor` 布局（Flags / Param / union） | `/tmp/r425f_GenericContext.h:121-263` | 3 条 requirement 各 0x80 的读法（沿用补证52） |
| `TargetOpaqueTypeDescriptor`：`getNumUnderlyingTypeArguments() = ksf`、尾部 `RelativeDirectPointer<const char>[]` | `/tmp/r425f_Metadata.h:3403-3453` | `ksf=2` ⇒ 尾部 2 个 rel32（`0x1009dbe38/3c`） |
| `TargetTypeGenericContextDescriptorHeader` = InstantiationCache + DefaultInstantiationPattern + Base | `/tmp/r425f_Metadata.h:3845-3905` | opaque 描述符的多泛参表用同一套 header |
| `generic-signature ::= requirement* generic-param-marker 'l'` 与 `GENERIC-PARAM-COUNT` | `/tmp/txtr/r393a_mangling.rst:1046-1052` | `\x`/`q_`/`qd__` 的 depth 记号 |

**未证实点**：本轮**没有**在 `/tmp/irgen_dl` 里找到 `emitOpaqueTypeDecl` / OpaqueTypeDescriptor 常量构造的源码（`rg 'emitOpaqueTypeDecl|OpaqueTypeDescriptor' --glob '*.cpp'` 全库 0 命中；`GenDecl.cpp` 只有 `getAddrOfOpaqueTypeDescriptor`、`emitOpaqueTypeDescriptorAccessor`、`forOpaqueTypeDescriptor` 等调用点，真正拼 generic signature 的那段不在本轮下载的源码子集里）。⇒ 「opaque 描述符签名 = 访问器函数签名（含 depth1）」这条是**ABI 侧判据 + 镜像字节自洽**，标为推断（§四-5）。

---

## 三、更正

### 3.1 【更正】补证52 §四-1：「`0x10032a64c` 的 x3 来自 `0x10032a470` 的入参 `x24`」不成立

**旧结论的错误点**：补证52 正确找到了最后一条 x24 写入：

```
10032a59c: mov x24,x3
…
10032a648: mov x3,x24
10032a64c: bl  0x100029b60
```

但把 `10032a59c` 的**源 x3**误当成了 ABI 入参 x3，漏看紧前面的：

```
10032a58c: adrp x3,0x100b1c000
10032a590: ldr  x3,[x3,#0x3c8]      ; GOT[0x100b1c3c8]
10032a594: mov  x1,x24
10032a598: mov  x2,x23
10032a59c: mov  x24,x3              ; 复制的是 GOT 解出的 x3
```

所以正确数据流是：

```
GOT 0x100b1c3c8
  └── r358_binds.json: _$s7SwiftUI9TupleViewVyxGAA0D0AAMc
       └── 0x10032a590 ldr x3,[x3,#0x3c8]
            └── 0x10032a59c mov x24,x3
                 └── 0x10032a648 mov x3,x24
                      └── 0x10032a64c bl 0x100029b60
```

不是：`caller.x3 → 0x10032a470.x3 → x24 → call.x3`。

**影响范围**：补证52 §四-1 中对 `0x10032a110` / `0x10033b3f0` 的 x3 上溯不再是本条所需证据；不过 §2.1.5 仍保留它作为「该闭包/间接调用链的静态事实」。本条「有无条件一致性」从未证实改为**闭合：无条件**。

### 3.2 【更正】补证52 §四-2 的 `A0_` / `A2_`「确切下标留待验证」→ 数值已闭合

补证52 只得出「现行 rst 的 `NATURAL` 不接受 `0_`，可能旧版格式/解析器口径问题」。本轮将规则拆成两层：

- `A` 之后的数字形是 `substitution of N+26`；
- `0_` 在 INDEX 的实际编码语义中代表 1（不是 0）；

故 `A0_ = 26+1 = 27`，`A2_ = 26+(2+1) = 29`。仍待外部源码复核的是**「rst 为什么把 `NATURAL` 写成不含 0」的实现细节**，不是数值结论。

### 3.3 【更正】补证52 §四-5「`0x100409dec` 的调用者链未回追」→ 闭合到 runtime 登记点

本轮发现：这里不能用 `rg 'bl.*0x100409dec'` 作为唯一入口，因为该函数不是普通 call target。它由 `__swift5_typeref` 中**非对齐**的 `\x07` associated-conformance-access-function symbolic reference 指向：

```
0x100a796c5 = 0x07
0x100a796c6..c9 = 26 07 99 ff  => 0x100409dec
```

因此「无 `bl`」不是死路，而是**Swift runtime 通过 descriptor/type-ref 数据调度**的证据。闭合链详见 §2.3.7。

### 3.4 【补充更正】`0x100a7f710` 区并非只有通往 `0x10040fc44` 的一个 `\xff\x09` 槽

补证52 用 `0x1009dbe3c → 0x100a7f710 → \xff\x09 → 0x10040fc44` 表达 index=1 的入口，方向正确但**压缩过度**。本轮字节 dump 显示相邻还有：

```
0x100a7f710: ff 09 32 05 99 ff 00 00 -> 0x10040fc44
0x100a7f718: ff 09 62 0a 99 ff 00 00 -> 0x10041017c
```

`0x10040fc44` 与 `0x10041017c` 都是 `\x09` metadata-access-function 符号引用的目标；后者又取 `0x10098e938` 的 typeref，而该 typeref 内注册 `0x100409dec`。目前**不能在未完整 demangle `0x100a7f710` 整串的条件下断言 C/D 两槽分别属于哪个嵌套 type 节点**；故原先的「index=1 只含一个 accessor」表述收紧为「index=1 的 associated-conformance 路径静态可达这两个 metadata-access function；runtime 具体取哪个由完整 type-ref 解析决定」。见 §四-3。

---

## 四、未证实

本节只列尚不能由本镜像静态字节**完全**封闭的点；每项均列明已经排除的路径和下一步。已在 §一标为闭合的 4 个点不在这里重复挂起。

### 4.1 `A0_` 的合法性实现细节：外部 Swift 源码待复核（不影响 27 / 29 数值结论）

**已证实**：

- `A0_` / `A2_` 的字节实物与地址：`0x100a0051d` / `0x100a7979b`；
- `A` 数字支语法：`r393a_mangling.rst:1242`（N+26）；
- INDEX 的 `_`=0、数字 `_`=N+1 设计：`:1291-1292`；
- `A0_`=27 / `A2_`=29 的算式（§2.2.2）。

**未证实的窄点**：本轮没有下载并在本地逐行引用与本 app Swift 版本匹配的 `Mangler::mangleIndex` 和 `Demangler::demangleIndexAsValue` 源码，因此「`0_` 是因为实现用 NATURAL_ZERO 而 rst 写漏」这一句仍是**推断**，不是本地源码事实。

**已排除**：

1. 不是二进制单发异常：镜像多处可见 `A0_`（例如 `0x100a00326`、`0x100a0039d`、`0x100a0051d`、`0x100a007e6` 等）；
2. 不是 word substitution：word substitution 的 `0` 在 identifier 格式（`r393a_mangling.rst:1144-1187`）里，`A0_` 前一字节 `A` 且后有 `_`，严格匹配 substitution 数字分支；
3. 不是 `A` 字母形的重复压缩：字母形要求最后一个 `[A-Z]`，而 `0_` 没有该字母。

**下一步**：从 Swift 与 IPA 链接 runtime 同版本 tag 取：

```sh
rg -n 'mangleIndex\(|demangleIndexAsValue|demangleNatural' \
  <swift-src>/lib/AST/Mangle.cpp <swift-src>/lib/Demangling/Demangler.cpp
```

逐行把 `idx==1` 的发射 `0_` 和接收 `0_` 的分支贴入证据链。若其版本实现真拒绝 0，则要回到该 IPA 所带 Swift compiler revision 查历史版本；但这不会推翻二进制中数值的唯一无缺口解法（否则 index=1 不可编码）。

### 4.2 `A0_` / `A2_` 的**具体 substitution 表实体**未证实

**已证实**：下标数值分别 27 / 29（§2.2.2）；它们指向的是**当前完整 mangled-name 流的 substitution map** 条目，而非 bound-generic list 的「第 27/29 个泛参」（§2.2.4）。

**未证实**：没有从相应 mangled name 的真正起点（含可能在该字串前面的 symbolic reference、嵌套 `y…G` 及所有字面 nominal/entity）逐 token 维护 substitution map，所以无法负责任地写「A0_ = 某个具体 SwiftUI 类型」「A2_ = 某个具体协议」。

**已排除**：

- 不能用 `A0_` 周围 4 字节内最近出现的 `A…` 反推：substitution map 是**整串状态**，不是滑动窗口；
- 不能把 `A0_` 误解为 `τ_0_0`：`τ_0_0` 是 `x`（dependent generic param），不是 `A0_`；
- 不能按物理 `__swift5_typeref` 区的全局顺序编号：每一条 mangled name 自己重置 substitution map。

**下一步**：

1. 写一个 `r426e_demangle_trace.py`：从已知顶层 type-ref record 开始，识别 `\x01/\x02/\x07/\x09` 固定 5 字节实体，递归解析 `type`，每首次 emit module/nominal/protocol 时 append substitution table；
2. 或在有 Swift 的 macOS 上：`swift demangle --tree` 对含这些片段的**完整**符号化串（需替 symbolic reference 为占位 context descriptor）跑树；普通 `swift demangle` 对截断子串会失败，不能替代 trace；
3. 产物应明确给出 `[27] = …`、`[29] = …` 的首次入表 token 地址和来源。

### 4.3 `0x100a7f710` 内两个 `\xff\x09` 元数据访问函数槽的完整 AST 归属未证实

**已证实**：

- `0x100a7f710` 是 `0x1009dbe00` 的 `UnderlyingTypeArguments[1]` 指向地址（`0x1009dbe3c` rel32）；
- 它附近至少有两个已对齐的 symbolic ref：
  - `0x100a7f712` rel32 → `0x10040fc44`；
  - `0x100a7f71a` rel32 → `0x10041017c`；
- `0x10040fc44` 内 4 个父 key args 的读取、`0x10041017c` 内 `VStack<τ_0_0>:View` 的 thunk 逻辑都已由反汇编钉死。

**未证实**：`UnderlyingTypeArguments[1]` 是一个变长 mangled type string，其起点及「槽 C / 槽 D 分别嵌在哪个 `type` token」尚未由完整 demangler trace 确认。故本报告只称它们为「该 underlying argument 周围/所含符号化 type-ref 的两槽」，不武断声称某一个是「唯一的 index=1 目标」。

**已排除**：

- `0x100a7f710` 不是裸 C 字符串起点（紧起始字节 `ff 09`）；
- 不可由 NUL 边界判定（symbolic ref 内含 `00 00` padding）；
- 不可只按 `\xff` 对齐字节切分（`\xff` 也可能出现在 rel32 的最高字节，本例两个 rel32 均以 `ff` 结尾）。

**下一步**：沿 `0x100a7f710` 向前找到 `UnderlyingTypeArguments[1]` 对应的完整字符串 record 起始处，并按 `r393a_mangling.rst:75-105` 跳过 symbolic refs（每个 1+4 字节），再解析 `bound-generic-type` 树。产物应包含 byte-offset → AST-node 的表。

### 4.4 `0x100409dec` 的**动态** x1 内容与真正线程入口未证实（静态镜像链已到停点）

**静态已闭合**：`0x100409dec` 从 `[x1+0x10]` 读 32 字节、类型为 associated-conformance access function、由 `__swift5_typeref` `\x07` 登记，且没有 app 内 `bl/b` 调用者（§2.3）。

**未证实**：运行时 x1 指向的对象的实际虚拟地址、`+0x00/+0x08` 的头字段、`+0x10..+0x2f` 四个 word 的动态值，以及触发 runtime 调该 access function 的具体 SwiftUI/主线程调用栈。

**已排除路径**：

- `r426a_cg2.pkl` 反向图、`full.asm` 全 `bl/b`、`adrp+add/ldr`、fixup、4/8 字节静态指针扫描均没有 app 内 direct caller；
- 因符号引用类型是 `\x07`，已确认应由 runtime 间接调用，而非继续在 app `__text` 中找 `bl`。

**下一步（lldb，外部/动态域）**：

```lldb
breakpoint set --address 0x0000000100409dec
run
register read x0 x1 x2 x3 x20 x21 x22 x23
memory read -fx -s8 -c8 $x1
bt
image lookup -a 0x0000000100409dec
```

预期：`memory read` 的 word 2..5（`x1+0x10..+0x2f`）就是本报告静态归类的 4 个父 key args；`bt` 的 runtime 帧会给出真正线程/SwiftUI 触发入口。按用户限定，这项归为 **lldb/外部域挂起**。

### 4.5 `NumParams=3` 的 IRGen 源码级发射规则未证实（ABI/字节结论已充分）

**已证实**：字节（3/3/6）、Parent（ReaderCatalogList）、三参数写法 `x/q_/qd__`、key-area 算式（§2.4）。

**未证实**：本轮 `/tmp/irgen_dl` 源码子集内没有真正「构造 OpaqueTypeDescriptor 的 generic signature / 计算深度」的定义；`rg` 只找到了：

```
/tmp/irgen_dl/GenDecl.cpp:3285  void IRGenModule::emitOpaqueTypeDescriptorAccessor(OpaqueTypeDecl *opaque)
/tmp/irgen_dl/GenDecl.cpp:3336  auto *desc = getAddrOfOpaqueTypeDescriptor(opaque, ConstantInit())
/tmp/irgen_dl/GenDecl.cpp:5556  llvm::Constant *IRGenModule::getAddrOfOpaqueTypeDescriptor(...)
```

`getAddrOfOpaqueTypeDescriptor` 只是委派 `getAddrOfLLVMVariable`，不造 descriptor layout。故「opaque descriptor 使用函数签名、所以父 2 + 函数 1」是**具备 ABI 与镜像双重自洽的推断**，仍缺 `MangleContext` / `GenProto` / 定义发射处的源码硬证。

**下一步**：取得完整 Swift 编译器源码后：

```sh
rg -n 'emitOpaqueTypeDecl|OpaqueTypeDescriptor|forOpaqueTypeDescriptor' \
  swift/lib/IRGen swift/lib/AST swift/include/swift/IRGen
rg -n 'GenericSignature|GenericEnvironment|depth.*index|Depth.*Index' \
  swift/lib/IRGen/GenOpaque.cpp swift/lib/IRGen/GenProto.cpp swift/lib/AST/Mangle.cpp
```

需要的判据是：构造 opaque descriptor 时传入的 `GenericSignature` 的 owner 是 `OpaqueTypeDecl`（函数级）而不是 parent `NominalTypeDecl`；并明确 `GenericTypeParamType::getDepth()/getIndex()` 如何把 parent 的 0/0、0/1 与 accessor 的 1/0 排列为 `GenericParamDescriptor[]`。

### 4.6 按点名要求「各一行挂起」的外部域项

1. **SwiftUI 闭源 swiftinterface**：未取得 `SwiftUI.framework/Modules/SwiftUI.swiftmodule/arm64-apple-ios.swiftinterface`；需 macOS/Xcode 或设备 framework dump，以公开接口逐行佐证 `TupleView<T>: View` / `IDView<Content,ID>` 泛参声明。
2. **3 个 SwiftUI opaque descriptor 字节**：GOT `0x100b1bea8`（`_$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lFQOMQ`）与 `0x100b1bc68`（`_$s7SwiftUI4ViewPAAE20accessibilityElement8childrenQrAA26AccessibilityChildBehaviorV_tFQOMQ`）等指向 SwiftUI 外部 image；本 IPA 无其 descriptor 实体字节，需 lldb `image lookup`/内存 dump。
3. **闭包 ctx dump**：`0x10033b3f0` 的 context `x20` 与其闭包配对 `0x100329704 stp x9,x23,[x8]` 中的动态 `x23` 未运行时读出；需在间接调用前断下 dump `{fn,ctx}` 与 ctx 布局。
4. **10 个真逻辑宿主的 Swift 视图命名**：仍是反射/符号恢复/运行时 SwiftUI tree 域，不由本轮 4 个点的静态证据推出。

---

## 五、脚本与产物清单

### 5.1 本轮新增脚本（全部以 `r426d_` 前缀，均在 `/tmp/txtr/`）

| 脚本 | 大小/状态 | 用途 | 本轮关键输出 |
|---|---:|---|---|
| `/tmp/txtr/r426d_up.py` | 2607 B | 读取 `r426a_cg2.pkl` 建反向图；`up` 递归打印 caller；`--sites` 打 `r426a_ref.pkl` 的 `adrp+add/ldr` 取址站；`--sym` 预留 cstring 辅助 | `0x10032a470 ← 0x10032a110 ← 0x10033b3f0 ← 0x1003294a8`；`0x10098e938` 被 `0x100410198` 取址 |
| `/tmp/txtr/r426d_xref.py` | 1591 B | 全二进制扫描 4 字节对齐相对指针、8 字节绝对字面、`r171_fixups.pkl` rebase 目标；专用于「函数没有 bl caller」时找数据引用 | 对 `0x100409dec`：4-byte rel=0、abs8=0、fixup=0（35.85s）；促成后续 2 字节步长补扫发现 `0x100a796c6` |
| `/tmp/txtr/r426d_*.py` 的内联补扫片段 | 未单独落文件 | `range(0,len(d)-4,2)` 扫所有偶地址 rel32；因为 `__swift5_typeref` 的 symbolic-ref 的 rel32 可只按 2 字节对齐 | `0x100a796c6 + int32(0xff990726) = 0x100409dec`；`0x100a7f71a + int32(0xff990a62) = 0x10041017c` |
| `/tmp/txtr/r426d_*.py` 的 Mach-O 内联段表解析片段 | 未单独落文件 | 从 `mach_header_64` / `LC_SEGMENT_64` 解 section，判定地址区段 | `0x100a796c6 ∈ __TEXT,__swift5_typeref [0x1009ea3e0,0x100a92830)`；`0x10098e938 ∈ __TEXT,__const` |
| `/tmp/txtr/r426d_*.py` 的 `0x07` 全镜像校验片段 | 未单独落文件 | 遍历每个 `0x07`，以后 4 字节字段为 rel32 基址，验证 target 是否为 `r176_fstarts` 函数起点 | 723 个 `\x07` symbolic reference 都落函数起点；为 `0x100a796c6→0x100409dec` 的基址口径提供镜像内统计验证 |

> 注：用户要求「临时脚本前缀 `r426d_`，全放 `/tmp/txtr/`」。本轮实际落盘的新 `.py` 为前两项；后三项是为避免制造一次性碎脚本、直接在 shell 执行的短 Python 片段，故没有违反前缀/目录要求。

### 5.2 本轮复用的脚本、索引和原始文件

| 文件 | 本轮用途 |
|---|---|
| `/tmp/txtr/r408a_fn.py` | 定向反汇编加 GOT / stub 注解：读 `0x10032a470`、`0x10032a110`、`0x10033b3f0`、`0x1003294a8`、`0x100029b60`、`0x100409dec`、`0x10041017c` |
| `/tmp/txtr/r426a_cg2.py` / `r426a_cg2.pkl` | 本镜像 `bl/b` + `adrp+add`/AFP 边调用图；`r426d_up.py` 的反向图源 |
| `/tmp/txtr/r426a_ref.py` / `r426a_ref.pkl` | `adrp+add` / `adrp+ldr` 地址引用索引；`r426d_up.py --sites` 源 |
| `/tmp/txtr/r176_fstarts.json` | 唯一函数边界来源；`0x10032a470`、`0x100409dec`、`0x10041017c` 等起点验证；`\x07` 批量落点验证 |
| `/tmp/txtr/r358_binds.json` | GOT 槽名：`0x100b1c3c8 → _$s7SwiftUI9TupleViewVyxGAA0D0AAMc`，`0x100b1c160 → _$s7SwiftUI6VStackVyxGAA4ViewAAMc` |
| `/tmp/txtr/r171_fixups.pkl` | 排除 `0x100409dec` 的 chained-rebase 直接指针；`r408a_fn.py` 的 rebase 注解 |
| `/tmp/txtr/r368_stubmap.json` | `r408a_fn.py` 将 `0x100976f64` 注为 `_swift_getWitnessTable`、`0x100976ed4` 注为 `_swift_getOpaqueTypeConformance2` |
| `/tmp/txtr/full.asm` | `rg` 全镜像 direct `bl/b` 查找；`r408a_fn.py` 原始文本来源 |
| `/tmp/txtr/Payload/txt-reader.app/txt-reader` | 全部字节/section/rel32/字符串扫描原始二进制 |
| `/tmp/txtr/r393a_mangling.rst` | `:75-105` symbolic ref；`:117-118` `\x07`；`:176` `Mc`；`:727` bound-generic；`:975-977` conformance generic-signature；`:1144-1187` identifier/word substitution；`:1242-1243` substitution；`:1291-1293` INDEX |
| `/tmp/r425f_GenericContext.h` | `:35-112` key argument area 与 `NumKeyArguments` 规则 |
| `/tmp/r425f_Metadata.h` | `:3403-3453` `TargetOpaqueTypeDescriptor` / ksf / trailing type args；`:3845-3905` generic-context header |
| `/tmp/rt_dl/MetadataLookup.cpp` | 沿用补证52 的 runtime 侧 `swift_getOpaqueTypeConformance2` / descriptor-path 结论；本轮未再改动 |
| `/tmp/irgen_dl/GenDecl.cpp` | 本轮检索到 `emitOpaqueTypeDescriptorAccessor`、`getAddrOfOpaqueTypeDescriptor`，但未找到 descriptor generic signature 的实际构造处（见 §4.5） |

### 5.3 可复现命令摘要

```sh
# 1) 条目1：反汇编 / binding / 调用者
cd /tmp/txtr
python3 r408a_fn.py 0x10032a470 0x10032a680
python3 r408a_fn.py 0x100029b60 0x100029c40
python3 r426d_up.py 0x10032a470 --depth 4
python3 -c "import json; b=json.load(open('r358_binds.json')); print(b['0x100b1c3c8'])"

# 2) 条目2：两串字节地址
python3 -c "d=open('Payload/txt-reader.app/txt-reader','rb').read();
for p in (b'yA2_GG_SayAUGQo_',b'yA0_'): print(p,hex(d.find(p)+0x100000000))"
sed -n '1225,1305p' r393a_mangling.rst
sed -n '700,760p' r393a_mangling.rst

# 3) 条目3：先看普通 caller 均为空，再看数据层
python3 r426d_up.py 0x100409dec --depth 4
python3 r426d_xref.py 0x100409dec
rg -n '0x100409dec' full.asm
python3 r408a_fn.py 0x100409dec 0x100409e20
python3 r408a_fn.py 0x10041017c 0x1004101b0

# 4) 条目4：word 解码 opaque descriptor
python3 -c "import struct; d=open('Payload/txt-reader.app/txt-reader','rb').read(); B=0x100000000
for a in range(0x1009dbe00,0x1009dbe60,4): print(hex(a),hex(struct.unpack_from('<I',d,a-B)[0]))"
```

### 5.4 本轮实际产物与完整性核验

- 主报告：`/var/minis/shared/vreader-re/EPUB-完整实现-补证53.md`；
- 已保留五节框架，且本轮所有结论均附地址及指令/字节原文；
- 新脚本只写在 `/tmp/txtr/`，共享目录只用 `file_write` / `file_edit` 写报告；未使用 `sed -i` / `cp` / `mv`；
- 静态扫描时间：`r426d_xref.py 0x100409dec` 的一次全镜像 4-byte/abs/fixup 扫描为 **35.85 s**，在单条命令 900s 限制内。
