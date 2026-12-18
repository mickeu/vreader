# TXT 阅读宿主结构 · 补证 9（第 285 轮）：`0x10024d85c` 的宿主结构（ContentView 成员链 / 38 字段 / 惰性 FOV）+ 补证 8 Instantiator 未证实项 4 条收口

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13414976 字节，vaddr = `0x100000000 + fileoff`）。
函数边界唯一来源：`/tmp/txtr/r176_fstarts.json`（30460 条，`r285_afp.py` 用它校验 772+926 条 async 记录全部命中起点）。
本轮脚本前缀 `r285_`，全部放 `/tmp/txtr/`。

> 状态：**已完稿**（第 285 轮）

## 结论先行

1. **`0x10024d85c` 不是「某个类型的方法」——它没有 self**。唯一控制流入口是 `0x10013c68c  b 0x10024d85c`（尾跳，写在 `0x10013c5f8` 里），其前一条 `0x10013c67c  mov x0, x20` 给出的唯一实参是**截断后的 `[Book]`**（`x20` 来自 `0x10013c60c  ldr x20,[x22,#0xe0]` 或 `0x10013c648  mov x20,x0`），**x1..x7 全程不置位**。`r222_lib.callers(0x10024d85c)` = **0 条 `bl`**；`r273_relref.py` 只有 2 条数据 rel32（`0x100985400` 的 `AsyncFunctionPointer` 记录、`0x100ac7c90` 的 `__swift_as_entry` 条目）。⇒ 结论：**`0x10024d85c` 只能是 `static` 成员或文件内私有/嵌套 async 函数（推断，无符号不可判）**，不是 ContentView 的实例方法（§二）。

2. **宿主类型 = `txt_reader.ContentView`（上下文描述符 `0x1009d89c0`，`NumFields = 38`，`FieldOffsetVectorOffset = 2`）**：调用链上的一切都在 ContentView 的成员里 —— `0x10013b6c0`（size `0x928`）在 `0x10013b6e8  bl 0x100164fb0`（ContentView 元数据访问器，全镜像 173 个调用点之一，本轮独立复核，与补证34「ContentView 重排书架方法」一致）；`0x10013c5f8` 是**同一条 async 函数链的 resume partial**（同链 `0x10013c08c / c138 / c1c4 / c3c0 / c408 / c478 / c504 / c574 / c5ac / c5f8 / c690`，全部按 `r176_fstarts.json` 边界）。ContentView 元数据 `0x100b71e38`：`md[0] = 0x200`（Struct）、`md[8] = 0xce00000009d89c0`（chained fixup → 描述符）、`md[-8] → VWT 0x100b71d98`，而 **VWT 的 size/stride 都是 0（flags `0x400000`）、FOV（`md+0x10`，38×u32）全 0 ⇒ 布局是惰性的，运行期由 `swift_getSingletonMetadata`（经 `0x100164fb0`）填**（§二 2.4/2.5）。

3. **闭合 补证 8 未证实 2（A 簇 `x1` 槽地址之谜）：它不是「槽」，是类型元数据对象本身 —— 补证 8 的判词要更正**。8 个 `x1` 地址（`0x100b354c8 / 5708 / 5798 / 5838 / 58e8 / 5a00 / 5a88 / 5b08`）逐字读：`word0 = 0x200`（`MetadataKind::Struct`）、`word1 = chained fixup →` 各自上下文的描述符（`0x1009dd1e0 WaysOfReading` / `0x1009dd250 Navigation` / `0x1009dd26c RichContent` / `0x1009dd288 AdditionalInformation` / `0x1009dd2a4 Hazards` / `0x1009dd2dc Conformance` / `0x1009dd2f8 Legal` / `0x1009dd314 AccessibilitySummary`）、`md[-8] →` 合法 VWT（例：`WaysOfReading` size 25 / stride 32 / flags `0x7fffffff02030007`，FOV `[0,1,2,3,8,24]`）。统计面：**全镜像 1829 处 `bl 0x100976f64`（`swift_getWitnessTable`）里 x1 来自 `adrp+add` 常量的 554 处，554/554 都是「元数据对象地址」（225 个 Struct `0x200` + 329 个 Enum `0x201`）**，A 簇只是这 31% 里的普通一员（§三 3.1）。

4. **闭合 补证 8 未证实 5（`PrivateData` 用途）：它是**每个 `HasGenericWitnessTable` 一致性专属的 0x80 字节零填 BSS 槽**（`__DATA.__bss`）。全量重算 1872 条一致性：`hgen = 1330` 条，**1330/1330 的 `PrivateData` 落点都在 `__DATA.__bss`（ZEROFILL）**，1330 个地址互不重复、最小 `0x100bae9e0`（= BSS 起点）、最大 `0x100bd8920`，**1329 个间隔里 1290 个正好 `0x80`**（其余 `0x90/0xa0/0xb0/0xc0/0xf0/0x120/0x150`）。且这 1330 个地址：`r156_chain.json` 里 **0 条 rebase 指针**指向它们、`adrp_index.txt` 里 **0 条 `adrp+add`** 计算出它们 ⇒ **本镜像除 `GenericWitnessTable` 的 rel32 字段本身外没有任何静态消费者**，只能由运行期实例化路径读写；而 16 条 Instantiator 的函数体**没有一条读入参 x2**（A 簇完全不碰 x2，B 簇用 `adrp+add x2,…` 直接覆盖）⇒ `PrivateData` 在这 16 张表上**是惰性字段**（§三 3.2）。

5. **闭合 补证 8 未证实 3（`_$sSQMp` 是哪个协议）：`SQ = Swift.Equatable`**。证据在本镜像内：`r156_chain.json` 的 bind 集合里 `SQ` 族 3 条 —— `_$sSQ2eeoiySbx_xtFZTj` / `_$sSQ2eeoiySbx_xtFZTq`（`== (Self, Self) -> Bool` 的 witness/direct dispatch thunk，`Z`=static、`2eeoiy`=equality operator）与 `_$sSQMp`（协议描述符）。同法可给整族定性：`SH`=Hashable（`_rawHashValue`/`hash(into:)`）、`SL`=Comparable（`_$sSL1goiySbx_xtFZTj` `<`）、`SY`=RawRepresentable（`rawValue`）、`ST`=Sequence（`makeIterator`）、`SZ`=FixedWidthInteger（`_maskingAdd`）、`Sj`=Numeric、`Sz`=BinaryInteger、`Sx`=Strideable、`Sk/Sl`=Collection、`ScI/ScA/Sci`=AsyncIteratorProtocol/Actor/AsyncSequence ⇒ **A 簇槽 0 填的是 `Equatable` 表、槽 1 填 `Identifiable` 表**（即 `AccessibilityDisplayField : Equatable, Identifiable`）（§三 3.3）。

6. **闭合 补证 8 未证实 4（B 簇 #10 模板 word1 的静态数据指针）：它是 `FileURL : URLConvertible` 的 2 字 witness table**。`0x100b3db00 → 0x10099bfc0`；`0x10099bfc0` 是一条一致性描述符（`TypeRef → 0x1009e0c6c = FileURL`，`Protocol` 字段 = `0x100b3db59`（bit0=1 间接）→ 槽 `0x100b3db58` → `0x1009e0d50 = URLConvertible`，`flags = 0`），且其 `WitnessTablePattern` 字段（`desc+8+wtp`）算出来**正好回到 `0x100b3db00`（自指）**；`0x100b3db08` 是另一枚 fixup → `0x1005b0e5c`（`__text`，witness 函数）。⇒ 该表 = `[0x10099bfc0 描述符, 0x1005b0e5c witness]` 共 2 字 = `1 + NumRequirements(=1)`；`URLProtocol` 表槽 0 的静态值就是它（`URLProtocol` 继承 `URLConvertible`）（§三 3.4）。

7. **闭合 补证 8 未证实 6（`NumRequirements = 0`）：那是字段错位读**。协议描述符实况（`0x1009dd330 AccessibilityDisplayField` / `0x1009e0c14 AbsoluteURL` / `0x1009e0d70 URLProtocol` / `0x1009e0d50 URLConvertible`）：`+12 = 2 / 1 / 2 / 0`、`+16 = 6 / 3 / 4 / 1`、`+20 = 0 / 0 / 0 / 0`。**`+20` 是 `AssociatedTypeNames`（rel32 → cstring）**：全镜像 104 条干净协议描述符里只有 2 条 `+20 != 0` —— `0x1009e8ed0 BatchedCollectionType → 0x1009a4556 "Base"`、`0x1009e9410 CounterModeWorker → 0x1009a5132 "Counter"`，都正好是关联类型名串。⇒ 32 字节头实为 `flags@0 / parent@4 / name@8 / NumReqInSignature@12 / NumRequirements@16 / AssociatedTypeNames@20`；**表宽 = 1 + `NumRequirements`(+16)**，16/16 + URLConvertible 2 字表全部对账（§三 3.5）。

8. **`__swift_as_entry` / `__swift_as_ret` 两个节的结构本轮被钉死**：`__swift_as_entry`（`0x100ac7a90`，size `0xc10`）= **772 条纯 rel32**、`__swift_as_ret`（`0x100ac86a0`，size `0xe78`）= **926 条纯 rel32**；按 4 字节步长逐条解，**772/772 与 926/926 全部命中 `r176_fstarts.json` 的函数起点**（`r285_afp.py`）。`0x10024d85c` 的条目在 `0x100ac7c90`，紧邻的下一条 `0x100ac7c94` 恰好指向它的 `async let` 子函数 `0x10024dfc4`（§二 2.2）。

## 一、素材与方法

| 项 | 内容 |
|---|---|
| 主二进制 | `/tmp/txtr/Payload/txt-reader.app/txt-reader`（13414976 B，arm64） |
| 函数边界 | `/tmp/txtr/r176_fstarts.json`（唯一可信；本轮 `r276_fn.py` / `r285_afp.py` 都只查它） |
| 节表 | `/tmp/txtr/sections.json`（43 节；`__TEXT.__swift_as_entry` `0x100ac7a90`+`0xc10`、`__TEXT.__swift_as_ret` `0x100ac86a0`+`0xe78`、`__DATA_CONST.__const` `0x100b1e460`+`0x2bf08`、`__DATA.__data` `0x100b6a890`+`0x43d9d`、`__DATA.__bss` `0x100bae9e0` vsize `0x2a128`、`__DATA.__common` `0x100bd8b08` vsize `0x2a80`） |
| chained fixup 名表 | `/tmp/txtr/r156_chain.json`（35312 条槽 → `['bind', ord, sym]` / `['rebase', target, None]`） |
| adrp+add 索引 | `/tmp/txtr/adrp_index.txt`（132022 条：`add 指令地址 / page / imm / 助记符 / 目标地址`） |
| 一致性全量 | `/tmp/txtr/r269_inst.json`（16 条 `Instantiator != 0`）、`/tmp/txtr/r269_rows.json`（1872 条重解，补证8 修正版） |
| 反汇编 | 只走 `r260_dump.py`（区间 ≤0x1000）与二进制直读；**未用** `r197_dump2.py`/`r261_dump.py`/`r214_fast.py`/`r2` 批量命令，未线性扫 101MB 全量反汇编（`rg -F $'\tbl\t0x100976f64' full.asm` 单模式提速，输出 1829 行 + `-B 10` 上下文 21711 行） |
| 未依赖 | 无需 dyld shared cache（凡需运行期的点均已标未证实） |

本轮新增脚本（全部 `/tmp/txtr/`）：

| 脚本 | 作用 |
|---|---|
| `r285_sec.py` | 地址 → 节名（校验 `0x100985400`∈`__const`、`0x100ac7c90`∈`__swift_as_entry`） |
| `r285_afp.py` | 解 `__swift_as_entry` / `__swift_as_ret` 全量 rel32 并校验命中函数起点 |
| `r285_priv.py` | 16 条 `GenericWitnessTable` 12 B 逐字节 + `PrivateData` 落点节归属 |
| `r285_gen.py` | **全量 1330 条** `hgen` 一致性的 `PrivateData` 落点分类（→ `r285_gen.json`） |
| `r285_wtx.py` | 1829 处 `swift_getWitnessTable` 调用点的 **x1 来源分类**（→ `r285_wtx.json`） |
| `r285_x1kind.py` / `r285_a_cluster.py` | 把 554 处 `adrp+add` 型 x1 还原成「元数据对象」，并逐条读 8 个 A 簇地址的 `word0/word1/md[-8]` |
| `r285_cap.py` | `__swift5_capture`（`__n`）扫描探针（本轮确认该节非「名字表」，闭包无源码名，见未证实 3） |

## 二、`0x10024d85c` 的宿主结构（主线 1）

### 2.1 引用面：1 条控制流边 + 2 条数据 rel32

| 命令 | 结果 |
|---|---|
| `python3 r276_fn.py 10024d85c` | `0x10024d85c .. 0x10024d8e4  size 0x88  off +0x0`（与补证37 一致） |
| `python3 r273_relref.py 10024d85c` | **2 条 rel32**：字段 `0x100985400`（`__TEXT.__const`，off `+0xc200`）与字段 `0x100ac7c90`（`__TEXT.__swift_as_entry`，off `+0x200`）；两条都在 `fn=0x100971be0` 之外（该 fn 只是 `r273` 的 owner 启发式，无意义） |
| `r222_lib.callers(0x10024d85c)`（`rg -F $'\tbl\t0x10024d85c' full.asm`） | **0 条 `bl`** |
| `r260_dump.py 10013c5f8 10013c690`（38 条） | 唯一入口 `0x10013c68c  b 0x10024d85c`（`b`，非 `bl`；PC 基准 = 该条自身地址） |

- `0x100985400` 的 8 字节记录 = `AsyncFunctionPointer`：`+0 rel32 → 0x10024d85c`；`+4 u32 = 0x70`（`ExpectedContextSize` = 该 async 函数上下文帧 0x70 字节）。
- 紧邻的下一条 `0x100985408`：`rel32 → 0x10024dfc4`，`+4 = 0xa0`（补证37 的子 async `UIImage?` 函数，帧 0xa0）——**本条把「两条记录相邻」这一点从「运行时读到 0x70/0xa0」升级为「节内地址精确相邻」**。

### 2.2 `__swift_as_entry` / `__swift_as_ret` = 纯 rel32 数组（772 + 926）

```
$ python3 r285_afp.py 100240000 100250000
__swift_as_entry rec=0x100ac7c90 rel=0xff785bcc -> fn=0x10024d85c
__swift_as_ret   rec=0x100ac8970 rel=0xff784ea0 -> fn=0x10024d810
__swift_as_ret   rec=0x100ac8980 rel=0xff785188 -> fn=0x10024db08
__swift_as_ret   rec=0x100ac8988 rel=0xff78599c -> fn=0x10024e324
```
- 校验（`r285_afp.py` 的 step-4 版）：`__swift_as_entry` 按 4 字节步长共 772 个值，**772 个都命中 `r176_fstarts.json`**；`__swift_as_ret` 926 个值，**926 个全命中**。
- ⇒ 这两节不是 `{rel32 fn, u32 size}` 的 8 字节记录数组（第二字若按 u32 读会得到 `0xff786330` 这种「天文帧大小」，显然是另一条 rel32），而是**纯 `RelativeDirectPointer<AsyncFunction>` 平铺数组**（入口表 / 返回续体表）。
- ⇒ `0x10024d85c` 与 `0x10024dfc4` 是 `__swift_as_entry` 里**相邻两个条目**（`0x100ac7c90`、`0x100ac7c94`）——与「父 async 与其 `async let` 子任务同一批发射」一致（补证37 §3 已定子任务语义）。

### 2.3 唯一调用点 `0x10013c5f8` 的尾部（本轮直读，`r285_c5f8.txt`）

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x10013c5f8` | `orr x29, x29, #0x1000000000000000` | async 续体帧打标 |
| `0x10013c60c` | `ldr x20, [x22, #0xe0]` | 取本函数上下文里「归一化槽」`ctx+0xe0` = `[Book]`（补证37 已证两路各一条 `str`/`ldr` 归一） |
| `0x10013c610..0x10013c618` | `ldr x8,[x20,#0x10]` / `cmp x8,#0x18` / `b.ls 0x10013c650` | `count <= 24`（0x18）→ 直接用（数组 ≤ 24 本 → 不截断） |
| `0x10013c61c..0x10013c644` | `bl 0x1001bf3b0`（`Book` 元数据）→ `ldur x8,[x0,#-8]` → `ldrb w8,[x8,#0x50]`（VWT alignMask）→ `add x9,x8,#0x20` / `bic` → `bl 0x1000ee0fc` | `prefix(24)`：元素区首址 = `alignUp(0x20, align(Book))`、`w3 = 0x31` |
| `0x10013c648` / `0x10013c650..654` | `mov x20, x0` / 否则 `mov x0,x20; bl swift_bridgeObjectRetain` | 两条路都把「截断后数组」放进 `x20` |
| `0x10013c658..0x10013c678` | `str x20,[x22,#0xe8]` / `ldr w0,[0x100985404]`(=0x70) / `bl swift_task_alloc` / `stp x22, 0x10013c690, [x0]` / `mov x22,x0` | 分配子任务帧（0x70），写入 resume=`0x10013c690` |
| **`0x10013c67c`** | **`mov x0, x20`** | **唯一实参 = `[Book]`** |
| `0x10013c680..0x10013c688` | `ldp x29,x30` / `and x29,…` / `add sp,sp,#0x20` | 尾调用前恢复 |
| **`0x10013c68c`** | **`b 0x10024d85c`** | **唯一控制流入口**（尾跳，帧由被调方自建） |

- **寄存器证据（宿主判定的关键）**：`x0` 在 `0x10013c67c` 被显式赋成数组；**x1..x7 在本函数内自 `0x10013c5f8` 起就被当作 scratch/未初始化，从未写入实参**（`0x10013c5f8..0x10013c67c` 的写寄存器指令只有 `x20/x8/x9/x1?`：`0x10013c634 add x1, x20, x8` 是给 `0x1000ee0fc` 的实参，随后 `0x10013c644 bl` 已消费并破坏它）⇒ 被调的正式参数表只有 **1 个参数 = `[Book]`**，**没有 `self`**。
- 对照：ContentView 的实例方法一律要 `self`（`0x10013b6c0` 自身就是靠 `bl 0x100164fb0` 拿元数据+`x0 = self` 走下来的）。⇒ **`0x10024d85c` 不是 ContentView 实例方法**。

### 2.4 宿主类型 `ContentView`（描述符 `0x1009d89c0`）的实读

| 项 | 地址 / 值 | 依据 |
|---|---|---|
| 类型上下文描述符 | `0x1009d89c0`；`flags = 0x10051`（kind=17 Struct）、`NumFields(+0x14) = 38`、`FieldOffsetVectorOffset(+0x18) = 2` | `r264_fields.py 1009d89c0` |
| 字段描述符 | `0x100aa4704`（`mangling` rel = −621206，`recordSize = 12`，`num = 38`） | 同上 |
| 元数据对象 | **`0x100b71e38`**（`__DATA.__data`）：`md[0] = 0x200`（Struct）、`md[8] = 0xce00000009d89c0` → chained fixup → `0x1009d89c0` | 本轮全节扫描（`__DATA_CONST.__const` 0 命中、`__DATA.__data` 唯一 1 命中） |
| VWT | `md[-8] = 0x20000000b71d98` → `0x100b71d98`；`VWT[+0x40] size = 0`、`[+0x48] stride = 0`、`[+0x50] flags = 0x400000` | `r234b_vwt2.py` 口径逐字读 |
| **FOV** | `md + 2*8 = md+0x10 = 0x100b71e48` 起 38×u32 **全 0** | 逐字读 |
| 字段名（38） | 见 §2.5 表 | fieldmd 直读 |
| 元数据访问器 | **`0x100164fb0`**（ContentView 的 `Ma`），全镜像 **173** 个 `bl` 调用点；其中 `0x10013b6e8` 在 `0x10013b6c0` 内、`0x10013b5a8` 在 `0x10013b4ec` 内、`0x10013c73c` 在 `0x10013c6e0` 内 | `r222_lib.callers(0x100164fb0)` |

- **FOV 单位更正（工具注记）**：`r264_fields.py` 打印的 `vec@md+%#x' % (fov*4)` 是**按 4 字节字**算的；Swift ABI 的 `FieldOffsetVectorOffset` 对元数据是**按指针字（8 字节）**——本轮用 A 簇 8 个类型反证：`WaysOfReading` `fov=2` 时字段偏移恰在 `md+0x10`（`[0,1,2,3,8,24]`），若按 `md+0x8` 读会读到描述符指针（乱码）。⇒ 正确算式 `md + fov*8`。
- **惰性布局**：`size = stride = 0` + `flags = 0x400000` + FOV 全 0 ⇒ 该 struct 的布局**不在静态元数据里**，由 `swift_getSingletonMetadata`（`0x10002aad8` 一类 stub）在 `0x100164fb0` 首次调用时补齐。与补证33 U-M 对 ShelfView（`0x1009db8fc`，向量 476 B 全 0、缓存槽 `0x100b7cb28 = 0`）的观察**同型**，说明这是本镜像大 struct 的普遍形态，不是 ContentView 特例。

### 2.5 ContentView 38 字段全表（fieldmd `0x100aa4704` 直读；索引 = metadata 里的字段序号）

| # | 名 | # | 名 | # | 名 |
|---|---|---|---|---|---|
| 0 | `_modelContext` | 13 | `_manualShelfOrder` | 26 | `_bookOperationError` |
| 1 | `_scenePhase` | 14 | `_searchText` | 27 | `_retryLibraryPersistence` |
| 2 | `_libraryPersistence` | 15 | `_searchScope` | 28 | `_pendingReadingSessions` |
| 3 | `_libraryLoadTask` | 16 | `_previewEnabled` | 29 | `_updatingCompletion` |
| 4 | `_libraryLoaded` | 17 | `_previewMode` | 30 | `_importProgress` |
| 5 | `_shelfSortTask` | 18 | `_selectedBook` | 31 | `_pendingDuplicate` |
| 6 | `_shelfSortRevision` | 19 | `_readingBookID` | 32 | `_readerProfiles` |
| 7 | `_sortedShelfBooks` | 20 | `_pendingEPUBTarget` | 33 | `_settingsFormat` |
| 8 | `_books` | 21 | `_readerTransitionSourceFrame` | 34 | `_selectedTab` |
| 9 | `_isEditingRatingReview` | 22 | `_closingBookTransition` | 35 | `_openedTabs` |
| 10 | `_layout` | 23 | `_closingBookTransitionProgress` | 36 | `_shelfNavigationID` |
| 11 | `_sort` | 24 | `_isImporting` | 37 | `_isShelfSelectionMode` |
| 12 | `_sortAscending` | 25 | `_importError` | | |

- **本链（补证25/34/37 + 本轮）触碰的 ContentView 字段**：#4 `_libraryLoaded`（守卫）、#5 `_shelfSortTask`（`Task` 句柄）、#6 `_shelfSortRevision`（`UUID`）、#7 `_sortedShelfBooks`（`[Book]` 写点）、#8 `_books`（源）、#18 `_selectedBook`、#19 `_readingBookID`、#22 `_closingBookTransition`、#23 `_closingBookTransitionProgress`。
- **勿混**：补证22 的 `index13 = onClosingFrame` / `index19 = searchReaderDestination` 属于 **ShelfView**（描述符 `0x1009db8fc`，30 字段），不是 ContentView 的同名索引 —— 两个类型的字段序号完全不同（ContentView 的 #13 是 `_manualShelfOrder`）。

### 2.6 成员关系结论（三层）

```
ContentView（struct，desc 0x1009d89c0，38 字段，md 0x100b71e38，Ma 0x100164fb0）
 └─ 方法「重排书架」0x10013b6c0 (size 0x928，0x10013b6e8 bl 0x100164fb0 ⇒ 确属 ContentView)
     └─ 该 async 函数链的 resume partial：0x10013c08c / c138 / c1c4 / c3c0 / c408 / c478 / c504 / c574 / c5ac
        / **0x10013c5f8** / c690   （全部在 r176_fstarts.json 有独立起点，长度 0x48..0x1fc）
          └─ 0x10013c5f8 尾部 0x10013c68c  b 0x10024d85c   ← 唯一入口，唯一实参 [Book]
               └─ 0x10024d85c（async 函数，size 0x88，帧 0x70，void 返回）
                    └─ 0x10024dfc4（async let 子函数，帧 0xa0，返回 UIImage?）— __swift_as_entry 紧邻条目
```
- **是 ContentView 的成员吗？** 事实层：`0x10024d85c` **无 self** ⇒ 不是实例方法；它没有出现在任何 witness table（`r156_chain.json` rebase 反查 0 命中）也没有 `bl` 调用者 ⇒ 不是协议要求实现。因此它只能落在两类之一：**(a) `ContentView` 的 `static`（或 `private static`）成员；(b) 文件内私有/嵌套（local）async 函数**。本轮**不能**在 stripped 二进制里把这两者分开（无符号、无闭包上下文名，见未证实 3）——**列为推断，依据：唯一调用点在 ContentView 成员体内、实参只有 `[Book]`**。
- **为什么这仍算「宿主结构」**：它的调用面、上下文、状态机全部挂在 **ContentView（38 字段 / FOV 向量 / `_shelfSort*` 一族属性）** 上；它自己不持有任何 `ContentView` 引用（上下文 `ctx+0x10` 存 `[Book]`，`ctx+0x28`/`0x40` 是 URL/Book 临时缓冲，见补证37），所以它对 ContentView 的耦合是**纯参数传递**（把 ContentView 的 `_sortedShelfBooks` 传进来）。

## 三、补证 8 Instantiator 未证实项收口（主线 2）

### 3.1 未证实 2 闭合 + 更正：A 簇的 `x1` 是**类型元数据对象**，不是「装着上下文描述符的槽」

`r285_a_cluster.py` 逐字读 8 个 `x1`：

| # | `x1` 地址 | `word0` | `word1`（chained fixup → 描述符） | 类型名 | NumFields | VWT (size / stride / flags) | FOV |
|---|---|---|---|---|---|---|---|
| 1 | `0x100b354c8` | `0x200` | `0x00400000009dd1e0` → `0x1009dd1e0` | `WaysOfReading` | 6 | 25 / 32 / `0x7fffffff02030007` | `[0,1,2,3,8,24]` |
| 2 | `0x100b35708` | `0x200` | `0x00400000009dd250` → `0x1009dd250` | `Navigation` | 5 | 24 / 24 / `0x7fffffff02010007` | `[0,1,2,3,8]` |
| 3 | `0x100b35798` | `0x200` | → `0x1009dd26c` | `RichContent` | 10 | 32 / 32 / `0x7fffffff02030007` | `[0..8,16]` |
| 4 | `0x100b35838` | `0x200` | → `0x1009dd288` | `AdditionalInformation` | 14 | 32 / 32 / `0x7fffffff02030007` | `[0..12,16]` |
| 5 | `0x100b358e8` | `0x200` | → `0x1009dd2a4` | `Hazards` | 4 | 24 / 24 / `0x7fffffff02010007` | `[0,1,2,8]` |
| 6 | `0x100b35a00` | `0x200` | → `0x1009dd2dc` | `Conformance` | 3 | 25 / 32 / `0x7fffffff02030007` | `[0,8,24]` |
| 7 | `0x100b35a88` | `0x200` | → `0x1009dd2f8` | `Legal` | 2 | 24 / 24 / `0x7fffffff02010007` | `[0,8]` |
| 8 | `0x100b35b08` | `0x200` | → `0x1009dd314` | `AccessibilitySummary` | 2 | 32 / 32 / `0x7fffffff02030007` | `[0,16]` |

- 三者合起来的判据：`word0 = 0x200`（`MetadataKind::Struct`）+ `word1` 是 fixup 指向**类型上下文描述符**（`__constg_swiftt` 区 `0x1009d70d4..0x1009ea3e0`）+ `md[-8]` 是 fixup 指向合法 VWT（`__DATA_CONST.__const`，`VWT[+0x40/+0x48/+0x50]` 三字自洽，低字节 flags `0x07` = 8 字节对齐）⇒ **这就是类型元数据对象（`TargetStructMetadata`），`x1` 传的是它本身**。
- **补证 8 的误读点**：它把 `0x100b354c8` 当成「槽」，并读到 `0x1009dd1e0`（其实是**槽的第二个字**，且带 fixup 位），于是写「是上下文描述符、不是元数据」。本轮按 8 字节步长读出 `word0 = 0x200` 即证伪。
- **统计面（不是孤例）**：`rg -N -B 10 $'\tbl\t0x100976f64' full.asm` → 1829 处 `swift_getWitnessTable`；`r285_wtx.py` 把每个调用点的 `x1` 最近写入指令归类：**`mov` 型 1154、`adrp+add` 型 554、`ldr` 型 59、窗口外 4**。554 处 `adrp+add` 型（= 把常量地址直接当 `x1`）经 `r285_a_cluster.py` 复核：**554/554 全部是元数据对象**（`word0 = 0x200` 225 处 = Struct、`0x201` 329 处 = Enum；`word1` 无一例外都 fixup 到 `__constg_swiftt` 的描述符；样本：`ImportInfoPopover` 0x200、`EbookError` 0x201、`CodingKeys` 0x201、`EbookSection` 0x200、`EbookNavigationItem` 0x200、`EPUBPrintSource` 0x200）。
- ⇒ 「A 簇传上下文描述符」的疑点**不存在**：`swift_getWitnessTable(desc, typeMetadata)` 的 `x1` 标准就是「类型元数据」，本镜像 554 处同形。**闭合 补证8 未证实 2。**

### 3.2 未证实 5 闭合：`PrivateData` = 每个 `hgen` 一致性专属的 **0x80 B 零填 `__DATA.__bss` 槽**

`r285_gen.py` 重解 1872 条一致性（沿用补证8 修正后的 GREQ=12 字节口径）：

```
total records 1872   hgen 1330   instantiator!=0 : 16
PrivateData target sections:   41.__DATA.__bss   ZEROFILL   1330      ← 1330/1330，无一例外
priv field (size, privAndReq) 分布: (0,1)×1310, (7,1)×8, (5,1)×5, (2,3)×4, (4,1)×3
BSS 槽统计: n=1330  unique=1330  min=0x100bae9e0  max=0x100bd8920  间隔直方图: 0x80×1290, 0x90×16, 0xa0×9, 0xb0×6, 0xc0×4, 0x120×2, 0xf0×1, 0x150×1
```

| 判据 | 结果 |
|---|---|
| 落点节归属 | **1330/1330 全在 `__DATA.__bss`（`ZEROFILL`，`vaddr 0x100bae9e0`，`vsize 0x2a128`）** |
| 是否复用 | 1330 个地址**互不重复**，最小者 = BSS 起点 `0x100bae9e0`，跨度 `0x29f40`（占 BSS `0x2a128` 的 **99.5%**） |
| 步长 | 1329 个相邻间隔里 **1290 个恰好 `0x80`**；其余 39 个是 `0x90..0x150`（更大对齐/插槽），无一小于 `0x80` |
| 静态引用 | `r156_chain.json` 里 **0 条 rebase 指针**指向这 1330 个地址；`adrp_index.txt` 里 **0 条 `adrp+add`** 算到它们（`r285` 两路反查全 0） |
| 表内私有区 | `WitnessTablePrivateSizeInWordsAndRequiresInstantiation >> 1` = **0 字**（16 条 `pr = 1`；全局 1330 条里 1310 条也是 `(0,1)`，另 20 条 `(2,3)/(4,1)/(5,1)/(7,1)` 亦为 0 字） |
| Instantiator 是否读它 | **不读**：B 簇 8 条在 `bl 0x100026200` 前用 `adrp+add x2,…` 直接覆盖 x2；A 簇 8 条（5 条指令 + 共享体）从未触碰 x2 |

- 结论（事实 + 推断分开）：
  - **事实**：`PrivateData` 是一个 `rel32`，落点是**每个 `hgen` 一致性一条 0x80 B 的零填 BSS 区**；本镜像没有任何代码或数据引用这些区（除字段自身）；`PrivateData` 的私有区字数为 0；16 条 Instantiator 都不读 x2。
  - **推断（依据：0x80 步长 + BSS 起点对齐 + 无消费者）**：这是编译器为「需要运行期实例化的 witness table」预留的**运行期私有区**（供运行期 `swift_getWitnessTable` 的实例化路径写入；私有数据只在运行期可读），本镜像里因 `PrivateSizeInWords = 0` 而未使用。
  - **未证实**：0x80 B 的运行期用途（需 dyld shared cache 看 `swift::instantiateWitnessTable`）；见未证实 2。

### 3.3 未证实 3 闭合：`_$sSQMp` = `Swift.Equatable`

`r156_chain.json` 的 bind 名里，以 `Mp`（协议描述符）结尾的共 **64 条**；标准库缩写族按前缀归并后可自查：

| 缩写 | 本镜像里的同族符号（样本） | 定性 |
|---|---|---|
| `SQ` | `_$sSQ2eeoiySbx_xtFZTj`、`_$sSQ2eeoiySbx_xtFZTq`、**`_$sSQMp`** | **`Swift.Equatable`**（`== (Self, Self) -> Bool`；`2eeoiy` = 相等运算符、`Z` = static、`Tj/Tq` = dispatch thunk） |
| `SH` | `_$sSH13_rawHashValue4seedS2i_tFTj`、`_$sSH4hash4intoys6HasherVz_tFTj`、`_$sSHMp` | `Swift.Hashable` |
| `SL` | `_$sSL1goiySbx_xtFZTj`（`>`）、`_$sSL1loiySbx_xtFZTj`（`<`）、`_$sSLMp` | `Swift.Comparable` |
| `SY` | `_$sSY8rawValue03RawB0QzvgTj`、`_$sSYMp` | `Swift.RawRepresentable` |
| `ST` | `_$sST12makeIterator0B0QzyFTj`、`_$sSTMp` | `Swift.Sequence` |
| `SZ`/`Sz` | `_$sSZ11_maskingAddyxx_xtFZTq` / `_$sSz10isMultiple2ofSbx_tFTq` | `FixedWidthInteger` / `BinaryInteger` |
| `Sj`/`Sx` | `_$sSj1moiyxx_xtFZTj` / `_$sSx8advanced2byx6StrideQz_tFTq` | `Numeric` / `Strideable` |
| `Sk`/`Sl` | `_$sSk5index_8offsetBy07limitedC05IndexQzSgAE_SiAEtFTq` / `_$sSl10startIndex0B0QzvgTj` | `Collection` 族 |
| `ScA`/`ScI`/`Sci` | `_$sScAMp` / `_$sScIMp` / `_$sSciMp` | `Actor` / `AsyncIteratorProtocol` / `AsyncSequence` |
| `SE`/`Se` | `_$sSEMp` / `_$sSeMp` | `Encodable` / `Decodable` |

⇒ **`_$sSQMp` = `Swift.Equatable` 协议描述符**（不是 `Comparable`：`Comparable` 在本镜像另有一族 `_$sSL…`，且 `SL1loiy` 是 `<`）。
- A 簇的语义由此可写死：**`X : AccessibilityDisplayField`（X 为 `AccessibilityMetadataDisplayGuide` 的 8 个嵌套类型）的 witness 槽 0 ← `X : Equatable` 的表、槽 1 ← `X : Identifiable` 的表**；即 `AccessibilityDisplayField : Equatable, Identifiable`，且见证表宽度 7 = 1 + 6（`NumRequirements`）里有 2 个是这两个继承协议的表指针、另 4 个是静态代码指针（补证8 §七 模板逐字）。
- 附带定性：`0x100b3db48 = bind _$sSQMp`、`0x100b3db50 = bind _$sSQ2eeoiySbx_xtFZTq` —— **GOT 里 `Equatable` 的两种引用方式（协议描述符 + `==` 的 direct thunk）相邻**，这是「`SQ` = Equatable」的第二重内证。

### 3.4 未证实 4 闭合：B 簇 #10 模板的 `word1` = `FileURL : URLConvertible` 的 **2 字** witness table

| 项 | 实读 |
|---|---|
| 模板 word1 的值 | `0x0020000000b3db00` → chained fixup `rebase → 0x100b3db00` |
| `0x100b3db00` 的内容 | `0xc0bf9900 00001000` → fixup `rebase → 0x10099bfc0` |
| `0x100b3db08` 的内容 | `0x5c0e5b00 00001000` → fixup `rebase → 0x1005b0e5c`（`__text` 代码） |
| `0x10099bfc0` 的身份 | 一致性描述符：`TypeRef` 字段 `0x10099bfc4 + 281768 = 0x1009e0c6c = FileURL`；`Protocol` 字段 `0x10099bfc0 + 1711001 = 0x100b3db59`（**bit0 = 1 ⇒ 间接**）→ 槽 `0x100b3db58` → `0x1009e0d50 = URLConvertible`；`flags = 0`（无 `hgen/hres/hga`） |
| `WitnessTablePattern` | `0x10099bfc0 + 8 + 1710904 = 0x100b3db00` —— **自指回同一 8 字节槽** |

⇒ 语义：`0x100b3db00` 是**`FileURL : URLConvertible` 的 witness table 首址**，表体两字 `[0x10099bfc0（一致性描述符）, 0x1005b0e5c（witness 函数）]`，宽度 2 = `1 + NumRequirements(URLConvertible)=1`。
⇒ `FileURL : URLProtocol`（`0x10099bf7c`，5 字表：word0 描述符、**word1 = 本槽（槽 0）**、word2 = 全 0 待 Instantiator 写、word3/word4 = 静态代码）的槽 0 = **`URLConvertible` 的继承表** ⇒ `URLProtocol : URLConvertible`（继承关系被表槽位直证）。
⇒ 补证 8 猜测的「例如 `Sendable` 的 marker 表」**被否证**：它不是 marker 表（表里有一个真 witness 函数 `0x1005b0e5c`），协议是 Readium 的 `URLConvertible`。

### 3.5 未证实 6 闭合 + 更正：协议描述符字段错位 —— `+12/+16/+20` 三元组

| 协议描述符 | 名字 | `+0 flags` | `+12` | `+16` | `+20` | `WitnessTableSizeInWords`（实测） |
|---|---|---|---|---|---|---|
| `0x1009dd330` | `AccessibilityDisplayField` | `0x10043` | 2 | **6** | 0 | 7 = 1 + 6 ✓ |
| `0x1009e0c14` | `AbsoluteURL` | `0x10043` | 1 | **3** | 0 | 4 = 1 + 3 ✓ |
| `0x1009e0d70` | `URLProtocol` | `0x10043` | 2 | **4** | 0 | 5 = 1 + 4 ✓ |
| `0x1009e0d50` | `URLConvertible` | `0x10043` | 0 | **1** | 0 | 2（静态表，§3.4 逐字） = 1 + 1 ✓ |

- `+20` = **`AssociatedTypeNames`（rel32 → cstring，0 表示无）**：本轮扫 `__constg_swiftt` 得 **104 条干净协议描述符**（`flags & 0x1f == 3` 且 name 字段能解成 ASCII），其中 **只有 2 条 `+20 != 0`**：
  - `0x1009e8ed0 BatchedCollectionType`：`+20 = −280974` → `0x1009a4556` = 字符串 **`"Base"`**（它的关联类型名）
  - `0x1009e9410 CounterModeWorker`：`+20 = −279282` → `0x1009a5132` = 字符串 **`"Counter"`**
- ⇒ 32 字节头真实布局：`flags@0 / parent(rel)@4 / name(rel)@8 / NumRequirementsInSignature@12 / NumRequirements@16 / AssociatedTypeNames(rel)@20`。
- ⇒ **补证 8 的表宽公式数值正确、字段名错位**：它读的 `+16` 叫 `NumRequirementsInSignature`，实为 **`NumRequirements`**；它读的 `+20`（=0）叫 `NumRequirements`，实为 **`AssociatedTypeNames`**。修正后的公式：**`WitnessTableSizeInWords = 1 + NumRequirements(+16)`**（16 条 Instantiator 表 + `URLConvertible` 静态表 = 17/17 全部对账）。
- **`+12` 的语义本轮不下结论**：它在本镜像 4 条样本里恰好等于「直接继承协议数」（`AccessibilityDisplayField` = Equatable + Identifiable = 2；`URLProtocol` = 2；`AbsoluteURL` = URLProtocol = 1；`URLConvertible` = 0），而 ABI 里该位置的字段名是 `NumRequirementsInSignature`（「需求签名里的泛型要求数」）。两种解释在样本上数值重合 ⇒ 列入未证实 1。

## 四、更正（对既有报告/工具）

| 编号 | 旧口径（出处） | 本轮更正 | 依据 |
|---|---|---|---|
| **更正 1** | 补证8 §4.3/§九 未证实 2：「A 簇 `swift_getWitnessTable` 的第二实参是一个 chained-fixup 槽的地址（`0x100b354c8` 里存的是 `0x1009dd1e0` 上下文描述符，不是元数据）… 为何传描述符槽地址未定」 | **`0x100b354c8` 本身是 `WaysOfReading` 的 `TargetStructMetadata` 对象**：`word0 = 0x200`、`word1`（= 它读的那「值」）是 `Description` 字段（fixup → 上下文描述符）、`md[-8]` → VWT。⇒ 传的就是「类型元数据」，符合 `swift_getWitnessTable(desc, typeMetadata)` 标准 ABI；本镜像 554/554 同形 | §3.1 表 + `r285_a_cluster.py` 输出 |
| **更正 2** | 补证8 §2.1/§六 表头：「`NumRequirementsInSignature`（协议描述符 `+16`）」「`NumRequirements`（`+20`）」 | 正确偏移：**`+12` = NumRequirementsInSignature，`+16` = NumRequirements，`+20` = AssociatedTypeNames**（`+20` 非 0 时解出的是关联类型名字符串） | §3.5 两条带串样本 |
| **更正 3** | 补证8 §六：「`WitnessTableSizeInWords = 1 + NumRequirementsInSignature`」 | 数值不变、字段改名：**`= 1 + NumRequirements(+16)`**；`URLConvertible` 静态 2 字表也满足 | §3.4/§3.5 |
| **更正 4** | 补证8 §九 未证实 4 推断：「`0x100b3db00` → `0x10099bf00`，推断是静态就能定的继承协议 witness table（例如 `Sendable` 的 marker 表）」 | 协议是 **`URLConvertible`**（不是 marker），表是 **2 字**（含真 witness 函数 `0x1005b0e5c`），且 `0x100b3db00` 指向的是 `0x10099bfc0`（一致性描述符本身），不是 `0x10099bf00`（那里是 cstring `"LScheme"` 一类字符串） | §3.4 |
| **更正 5** | 工具 `r264_fields.py` 打印「`FieldOffsetVectorOffset=%d (vec@md+%#x)`」按 `fov*4` 定位 | ABI 单位是**指针字**：`md + fov*8`（struct 例：`fov=2` → `md+0x10`，本轮用 A 簇 8 个类型的 FOV 反证） | §2.4/§3.1 |
| **更正 6** | 任务书/AFP 口径隐含「`__swift_as_entry` 是 `{rel32, u32 frameSize}` 记录数组」（由 `0x100985400` 的 `__const` 记录类推） | 两个节都是**纯 rel32 平铺数组**（772 / 926 条，全命中函数起点）；带 `frameSize` 的 8 字节 `AsyncFunctionPointer` 记录在 `__TEXT.__const`（如 `0x100985400`/`0x100985408`） | §2.2 |

## 五、未证实

1. **协议描述符 `+12` 字段的语义**（`NumRequirementsInSignature` 还是「直接继承协议数」）：4 条样本数值重合，无法分辨；需要 dyld shared cache 里 Swift 运行期/反射对 `TargetProtocolDescriptor` 的解读，或找一条「有 `where` 子句但继承数不同」的协议反例（本镜像 104 条干净协议里 `+12` 最大 3，样本不足）。
2. **BSS 里 0x80 字节槽的运行期用途**：`PrivateSizeInWords = 0` 却预留 0x80 B，且无静态消费者；运行期读写者不可见（需 dyld shared cache 看 `swift::instantiateWitnessTable` / `TargetGenericWitnessTable` 的实装）。
3. **`0x10024d85c` 的源码名 / 归属三选一**：`ContentView.static` 成员 / ContentView 文件内嵌套（local）函数 / 同文件自由函数，三者在本镜像里都无符号可判。已确认「非实例方法」「唯一调用点在 ContentView 成员内」「无闭包捕获上下文名」（`__swift5_capture`=`__n` 节按补证17/19 的解析只记捕获类型、不含名字，`r285_cap.py` 复核该节并非名字表）。
4. **ContentView 元数据 `size=0/stride=0/flags=0x400000`、FOV 全 0 的机理**：是否 `@_alwaysEmitIntoClient`/resilient 布局所致（补证33 对 ShelfView 同现象），以及 `0x100164fb0` 在 `swift_getSingletonMetadata` 之后的实际 size/stride 值（要运行期）。
5. **从要求描述符推导 witness 槽号的运行期算法**（补证 8 未证实 1 保留，需 dyld shared cache，本机不可得 ⇒ 标**不可证**）。
6. **`_ViewListCountInputs` 布局、`0x10005bce0` 返回 nil/Int**（补证 6/7/8 未证实 5/6/7 维持；本轮未动，需 SwiftUI 实现体/dyld shared cache ⇒ 标**不可证**）。
7. **B 簇 `x0` 的 8 个 `__DATA` 缓存槽（`0x100b8aa98` 等）运行期写入者**：只会被 `0x100026200` 的 `stlr x0,[x19]` 写（补证8 §五已定），但谁在这些表被实例化时调用它不可见（同 1/2 属运行期）。

## 附录：核心命令与脚本清单

```bash
cd /tmp/txtr
python3 r276_fn.py 10024d85c 10024d8e4 10013c5f8 10013c6e0 10024d5f4
python3 r273_relref.py 10024d85c                 # → 0x100985400 / 0x100ac7c90
python3 r285_sec.py 100985400 100ac7c90          # → __TEXT.__const / __TEXT.__swift_as_entry
python3 r285_afp.py                              # 8 字节粗分组得 849 组；按 4 字节步长校验得 772(entry)+926(ret) 全命中函数起点
python3 r285_afp.py 100240000 100250000          # 本族 4 条
python3 r260_dump.py 10013c5f8 10013c690 r285_c5f8.txt      # 38 条：prefix(24) → b 0x10024d85c
python3 r264_fields.py 1009d89c0                 # ContentView 38 字段名
python3 r285_priv.py                             # 16 条 GenericWitnessTable 12B + PrivateData
python3 r285_gen.py                              # 1330 条 PrivateData → __DATA.__bss（→ r285_gen.json）
rg -N -B 10 $'\tbl\t0x100976f64' full.asm > r285_wtctx.txt   # 1829 处 swift_getWitnessTable 上下文
python3 r285_wtx.py                              # x1 来源分类（→ r285_wtx.json）
python3 r285_a_cluster.py                        # 554 处 adrp+add 型 x1 = 元数据对象 + 8 个 A 簇逐字
python3 - <<'PY'  # ContentView 元数据定位（__DATA.__data 唯一命中 0x100b71e38）
# 见报告 §2.4：扫 __DATA.__data 找 fix(u64(a+8))==0x1009d89c0
PY
```

| 脚本 / 产物 | 字节 | 说明 |
|---|---|---|
| `r285_sec.py` | 400 | 地址→节名 |
| `r285_afp.py` | 1147 | `__swift_as_entry`/`__swift_as_ret` 全量解码 + 命中校验 |
| `r285_priv.py` | 1392 | 16 条 `GenericWitnessTable` 逐字节 dump |
| `r285_gen.py` | 2112 | 1330 条 `hgen` `PrivateData` 全量分类 |
| `r285_wtctx.txt` | 935617 | 1829 处 `swift_getWitnessTable` 的 `-B 10` 上下文 |
| `r285_wtx.py` | — | x1 来源分类（mov 1154 / adrp+add 554 / ldr 59 / 窗口外 4） |
| `r285_wtx.json` | 144399 | 上述分类明细 |
| `r285_x1kind.py` | — | `adrp+add` 型 x1 → 目标对象类型（首版，后被 `r285_a_cluster.py` 取代） |
| `r285_a_cluster.py` | 2433 | 554 处 x1 = 元数据对象 + 8 个 A 簇 `word0/word1/md[-8]/VWT` |
| `r285_gen.json` | 203602 | 1330 条 `hgen` 明细（desc/flags/sz/pr/inst/priv_abs） |
| `r285_c5f8.txt` | 2722 | `0x10013c5f8` 38 条反汇编（唯一调用点） |
| `r285_cap.py` | 1034 | `__swift5_capture` 探针（确认非名字表） |

## 收尾统计

- 闭合条目：**5**（① 补证8 未证实 2：A 簇 `x1` = 类型元数据对象，含 554/554 统计；② 未证实 5：`PrivateData` = 1330×0x80 B 零填 BSS 槽，0 静态引用；③ 未证实 3：`_$sSQMp` = `Swift.Equatable`；④ 未证实 4：`0x100b3db00` = `FileURL : URLConvertible` 的 2 字表；⑤ 未证实 6：`+12/+16/+20` 字段错位，表宽 = `1 + NumRequirements`）。另加**主线 1** 的宿主结构闭合：`0x10024d85c` 非实例方法（无 self）+ 宿主类型 ContentView（38 字段 / 惰性 FOV / `Ma 0x100164fb0`）+ 调用面 1 条 `b` / 0 条 `bl`。
- 更正条目：**6**（§四）。
- 未证实条目：**7**（其中 2 条明确标「需 dyld shared cache ⇒ 不可证」）。
