# EPUB 完整实现 · 补证 19 —— PageCurlReaderView 的 SwiftUI View.body / 视图构造点定位（第 159 轮）

> 进程：draft 先落盘，随后逐节追加。工具：/tmp/txtr/ 下 python 脚本扫 full.asm 与 Mach-O 字节（禁用 r2 批量）。

## 0. 地基（前轮已证，直接引用）
- 补证17（198.7KB）：`__swift5_capture` 全解无闭包捕获 PageCurlReaderView；`0x10042a474` = UIViewRepresentable 见证表 makeCoordinator 项，同表 `0x10042a38c/0x10042a3d4/0x10042a424`。
- 补证18（25.0KB）：`__text` 写 `+0x3a8/+0x3b0` 的 178 条全是值见证拷贝（0x10042c248 / 0x10042c700 / 0x10042cfdc），`+0x3b8` 6 处 memcpy 均为复制；metadata 访问器 `0x10042d62c` 0 引用。结论：静态偏移无 (invoke,context) 构造点。
- 类型元数据 descriptor `0x1009dc408`（PageCurlReaderView），协议见证表 `0x10098f854`→`0x1009dc408`。

## 1. 待办
（1）PageCurlReaderView 类型元数据 / 字段 offset 表 / metadata accessor xref 全量追调用者。
（2）判断哪个调用者是 View.body / representable 构造点；沿 scan_dyn.py 泛型候选验证。

## 2. 分析记录（第 159b 轮）

### 2.1 类型描述符重解（确认补证18 前提）
- 地址 `0x1009dc408`，字节原文 `51000000 58aeffff c033fbff 1812a5ff 5ce00c00 1a000000`。
- 按 Swift TypeContextDescriptor 布局解析（`<IIiiii`，字段地址自身为相对基）：
  - +0x00 flags = `0x00000051` → kind = 0x11（Struct）。
  - +0x04 parent 相对 = `0xffffae58` → `0x1009d7264`（父上下文）。
  - +0x08 name 相对 = `0xfffb33c0` → `0x10098f7d0`，读 UTF-8 得 `PageCurlReaderView`。
  - +0x0c **AccessFunction 相对 = `0xffa51218`**（偶数，低位 0 = 直接相对指针）→ `0x1009dc414 + 0xffa51218 = 0x10042d62c`。
  - +0x10 fields 相对 = `0x000ce05c` → `0x100aaa474`（FieldDescriptor，`__swift5_fieldmd` 区，0x100aa1cb4..0x100ab4e04 内）。
  - +0x14 = `0x0000001a`（非零，指向描述符尾部额外区；说明该 struct 描述符带 trailing objects / metadata bounds，不影响 accessor 指针位于 +0x0c 的结论）。
- 该 descriptor 在 `__swift5_types`（0x100ac5118，size 0x1158，1110 项）中的第 395 项（数组下标从 0 起），条目地址 `0x100ac5744`（相对指针指向 0x1009dc408）。
- 对照同段相邻 descriptor（验证布局解析无误）：
  - `0x1009dc36c` flags=0x80000050 PageCurlPageController（类/Objective-C 桥接类型）accessor `0x10042bcb8`。
  - `0x1009dc3a8` flags=0x80000050 PageCurlContentUIView accessor `0x10042c05c`。
  - `0x1009dc3ec` flags=0x51 CurlInput accessor `0x10042c114`（指令 `adrp x0,0x100b31000; add x0,x0,#0xbc8; mov x1,#0; ret`）。
  - `0x1009dc408` flags=0x51 PageCurlReaderView accessor `0x10042d62c`。
  - `0x1009dc424` flags=0x10051 PanOrigin accessor `0x10042a318`（较大函数，非静态缓存型）。
  - `0x1009dc44c` flags=0x51 ReaderCurlTempo accessor `0x10042d7b8`。
  - `0x1009dc468` flags=0x10051 txt_readerApp accessor `0x100439e2c`。
  可见 flags=0x51 的 struct 用「静态元数据缓存地址」型 accessor，flags=0x10051 用完整构造型 accessor，两类分明。

### 2.2 metadata accessor 本体（成立）
- 地址 `0x10042d62c`，所属函数 `func.10042d62c`（funmap 起点 0x10042d62c，下界至 0x10042d63c）。
- 指令原文（full.asm 行 1090962-1090965）：
  - `10042d62c: adrp x0, 0x100b31000`
  - `10042d630: add x0, x0, #0xc48`
  - `10042d634: mov x1, #0x0`
  - `10042d638: ret`
- 含义：x0 = `0x100b31c48`（`__DATA_CONST`：0x100b18000..0x100b4c000 内），x1 = 0；即 accessor 直接返回类型元数据/元数据缓存槽 `0x100b31c48`，与 Swift ABI 中 MetadataResponse=(metadata, state) 的双字返回吻合。
- 与补证18 的「0x10042d62c 0 引用」一致：本轮独立复扫同样 0 引用（见 2.3）。

### 2.3 metadata accessor 的 __text 直接调用者扫描：0 处
- 扫描脚本 `/tmp/txtr/r159b_scan.py`：
  - 读 full.asm 全量 2,477,266 条指令（正则 `^([0-9a-f]+):\s+(\S+)\s*(.*)$`）。
  - 模式 A：`adrp xR, 0x10042d000` 后 12 条内匹配 `add/sub xD, xR, #0x62c` → 结果等于 0x10042d62c。命中 0。
  - 模式 B：`bl/b` 立即数直接指向 0x10042d62c。命中 0。
  - 模式 C：指令原文中出现字面量 `10042d62c`（排除先 adrp 页再 add 的写法后应无）。命中 0（全文件仅 accessor 自身那行的 `adrp` 所在行经 rg 命中 1 次，非调用）。
- 复核（`/tmp/txtr/r159b_scan2.py` 独立函数）：对 0x10042d62c 同样 hits=0。
- 结论（事实）：`PageCurlReaderView` 的 metadata accessor 在 `__text` 中**没有任何直接 bl/b 或 adrp+add 取址调用**。

### 2.4 元数据地址 0x100b31c48 的 __text 取用点（accessor 之外的「等价 inlined」点）
- 扫描脚本 `/tmp/txtr/r159b_scan2.py` 对 0x100b31c48 的 adrp+add 配对，命中 5 处（含 accessor 自身 1 处）：
  1. `0x10042d62c` + `0x10042d630`（x0, add #0xc48） → 就是 accessor 本体。
  2. `0x10042d7ec` + `0x10042d7f0`（x1, add #0xc48） → 位于 `0x10042d7cc` 的惰性见证表缓存 getter 里。
  3. `0x10042d820` + `0x10042d824`（x2, add #0xc48） → 位于 `0x10042d80c` 辅助函数。
  4. `0x100434b84` + `0x100434b88`（x1, add #0xc48） → 位于 `0x100434b74` 辅助函数。
  5. `0x10043745c` + `0x100437460`（x1, add #0xc48） → 位于 `0x10043743c` 的另一个惰性缓存 getter。
- 另外对相邻类型的 accessor 做同法扫描（对照）：CurlInput accessor 0x10042c114 → 0 引用；ReaderCurlTempo accessor 0x10042d7b8 → 0 引用；其元数据地址 0x100b31bc8 也只有 accessor 自身 1 处取用。说明该模块 **flags=0x51 的静态元数据缓存型 struct 的 accessor 普遍无直接调用者**，编译器把元数据地址直接内联进使用点了（本类型仅通过下面 4 个运行库桥接函数间接使用）。

### 2.5 待续
- 逐条展开 2.4 的 4 个函数（边界、指令、callee、入参形态）。
- 展开它们各自被谁 bl 调用（0x10041e06c / 0x10041e448 / 0x10042178c / 0x100422d3c / 0x10042a4b4 等待核对），并标注形态是否 SwiftUI ViewBuilder / representable 构造点。
- 未证实项集中列 6 节。


---

## 3. 第 2.5 节续完（第 166 轮）

> 素材：/tmp/txtr/full.asm（2,477,266 条指令）+ /tmp/txtr/r163_funcstarts.json（__unwind_info 19841 个函数起点）+ r160_secs.json（段表）。
> 脚本：/tmp/txtr/r166_dump.py（按地址区间抽指令）、/tmp/txtr/r163_refs 同族新脚本 /tmp/txtr/r166_refs.py（单趟全量扫 asm + 全文件 8 字节指针扫描）。均只用 python，未用 r2。

### 3.0 先确认这 4 个地址都是独立函数起点（__unwind_info 边界表）
| 地址 | 函数起点=自身 | 终点(下一函数起点) | 长度 |
|---|---|---|---|
| 0x10042d7cc | 是 | 0x10042d80c | 0x40 = 64 B |
| 0x10042d80c | 是 | 0x10042d840 | 0x34 = 52 B |
| 0x100434b74 | 是 | 0x100434ba0 | 0x2c = 44 B |
| 0x10043743c | 是 | 0x10043747c | 0x40 = 64 B |

### 3.1 0x10042d7cc —— 惰性见证表缓存 getter（conformance 0x10098f800）
- 地址 `0x10042d7cc..0x10042d808`，行 1090962 区段。
- 指令原文（完整 16 条）：
  - `10042d7cc: adrp x8, 0x100b7f000` / `10042d7d0: ldr x0, [x8, #0xa30]` / `10042d7d4: cbz x0, 0x10042d7dc` / `10042d7d8: ret`
  - `10042d7dc: stp x29, x30, [sp, #-0x10]!` / `10042d7e0: mov x29, sp`
  - `10042d7e4: adrp x0, 0x10098f000` / `10042d7e8: add x0, x0, #0x800` → x0 = 0x10098f800
  - `10042d7ec: adrp x1, 0x100b31000` / `10042d7f0: add x1, x1, #0xc48` → x1 = 0x100b31c48
  - `10042d7f4: bl 0x100976f64`（stubmap.json: `swift_getWitnessTable`）
  - `10042d7f8: adrp x8, 0x100b7f000` / `10042d7fc: add x8, x8, #0xa30` / `10042d800: stlr x0, [x8]` / `10042d804: ldp x29, x30, [sp], #0x10` / `10042d808: ret`
- 中文解释：缓存槽在 `0x100b7fa30`（`__DATA,__data`，段 0x100b6a890.. 内偏移 0x151a0，可写，故用 stlr 单拷贝原子发布）。命中即 `ret x0`；未命中则调 `swift_getWitnessTable(desc=0x10098f800, metadata=0x100b31c48)`，把结果写回缓存槽后返回。x1 传的是元数据缓存槽地址（与 2.2 的 metadata accessor 返回的 0x100b31c48 完全一致，即 PageCurlReaderView 的类型元数据槽），符合 Swift 值类型惰性见证表访问器 ABI。
- 入参形态：**无入参**（x0 返回 witness table 指针）；`swiftself` 未用。
- 该 desc 0x10098f800 的符合同段格式解析（本轮新解）：+0x00 `0x001a2ab9` → 协议描述符（带低位标记，掩码后 0x100b322b8）；+0x04 `0x0004cc04` → 类型引用 `0x1009dc408`（=PageCurlReaderView，与补证19 §2.1 一致）；+0x08 `0x00000000`；+0x0c `0x00030000`；+0x10 起为见证表本体：u32 表长 `0x6` + 6 个 8 字节条目（每条 = 4 字节名相对指针（低位=1）+ 4 字节实现相对指针）。
  - 6 条实现：`0x100a8afa9`、`0x1009eadcb`（均在 `__swift5_typeref`，为关联类型/名称记录，非代码）、`0x10042a4d8`、`0x10042a528`、`0x10005bce0`、`0x10042a578`。
  - 条文原文（见证表 0x10098f810 起，u32 计数 + 6×8B）：`10098f810: 06000000` `10098f814: ad2a1a00` `10098f818: 91b70f00` `10098f81c: ad2a1a00` `10098f820: abb50500` `10098f824: ad2a1a00` `10098f828: b0aca9ff` `10098f82c: ad2a1a00` `10098f830: f8aca9ff` `10098f834: ad2a1a00` `10098f838: a8c46cff` `10098f83c: ad2a1a00` `10098f840: 38ada9ff`（每条第一字＝低位带 1 的名字相对指针，指向 0x100b322c0/…c8/…d0/…d8/…e0/…e8；第二字＝实现相对指针，相对该字自身地址）。

### 3.2 参照系：两条一致性（conformance）与见证表内容（本轮新解，3.3–3.8 均引用）
| conformance desc | +0x00 协议域 | +0x04 类型域 | +0x08 | +0x0c flags | 见证表 | 表长 |
|---|---|---|---|---|---|---|
| 0x10098f800 | 0x001a2ab9 → 0x100b322b8(带位) | 0x0004cc04 → 0x1009dc408（PageCurlReaderView） | 0 | 0x00030000 | 0x10098f810 | 0x6 |
| 0x10098f850 | 0x001a2aa1 → 0x100b322f0(带位) | 0x0004cbb4 → 0x1009dc408（PageCurlReaderView） | 0 | 0x00030000 | 0x10098f860 | 0xa |

（类型域解析法：`(desc+4) + (raw & ~3)`；0x10098f854+0x4cc04 = 0x1009dc408，与补证 19 §2.1、补证 17「协议见证表 0x10098f854→0x1009dc408」完全吻合。两条 conformance 的 +0x0c 都是 0x30000，+0x08 都是 0。）

**A. conformance 0x10098f800（6 项）——PageCurlReaderView : SwiftUI.View**
- 4 个代码实现函数全部是「转发到 SwiftUI 侧协议扩展默认实现」的 thunk，尾调目标（stubmap.json 反修饰符号原文）：
  - `0x10042a4d8` → `0x10097391c  $s7SwiftUI29UIViewControllerRepresentablePAAE9_makeView4view6inputsAA01_G7OutputsVAA11_GraphValueVyxG_AA01_G6InputsVtFZ`（UIViewControllerRepresentable 扩展的 `_makeView(view:inputs:)` 默认实现）
  - `0x10042a528`（与 0x10042a4d8 同属一段，见 3.7 说明）→ `0x1009738ec  $s7SwiftUI29UIViewControllerRepresentablePAAE13_makeViewList4view6inputsAA01_gH7OutputsVAA11_GraphValueVyxG_AA01_gH6InputsVtFZ`（`_makeViewList` 默认实现）
  - `0x10005bce0`（0x18 B，6 条指令：`bl 0x100973c7c` + `ret` 等）→ `$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ`（View 的 `_viewListCount(inputs:)` 默认实现）
  - `0x10042a578` → `0x100973910  $s7SwiftUI29UIViewControllerRepresentablePAAE4bodys5NeverOvg`（UIViewControllerRepresentable 扩展的 `body` getter 默认实现）
- 推断：该表 = **View 一致性**（`Body` 等 2 个类型见证 0x100a8afa9 / 0x1009eadcb 在 `__swift5_typeref`，非代码；4 个方法见证全是 View 要求）。故 **本类型是 UIViewControllerRepresentable（不是 UIViewRepresentable）**，其 View 要求靠 UIVCR 扩展默认实现兜底。

**B. conformance 0x10098f850（10 项）——PageCurlReaderView : SwiftUI.UIViewControllerRepresentable**
- 见证表 0x10098f860：`10098f860: 0a000000`（=10）后接 10×8B。3 条类型见证（0x100a8afb1、0x100a8ae5d、0x100a8ae87，均在 `__swift5_typeref`；其中 0x100a8ae87 的元数据串可见 ASCII `So20UIPageViewControllerCSgXw`，即伴随类型引用 **UIPageViewController**），7 条代码见证由地址相对 0x10098f864 逐项算出：
  - `0x10042a38c`（0x48 B）→ 同 3.3 手法：memcpy(self,0x3b8)→`bl 0x10041c4a4`；0x10041c4a4 的选择器：`initWithTransitionStyle:navigationOrientation:options:`、`setDelegate:`、`setDataSource:`、`setViewControllers:direction:animated:completion:`、`setDoubleSided:`、`loadViewIfNeeded` ⇒ **makeUIViewController(context:)**
  - `0x10042a3d4`（0x50 B）→ memcpy(self,0x3b8)→`bl 0x10041df34`；0x10041df34 的选择器：`view`、`transform`、`animateWithDuration:delay:usingSpringWithDamping:initialSpringVelocity:options:animations:completion:`、`setTransform:`、`viewIfLoaded`、`window`、`windowScene`、`activationState`、`setSemanticContentAttribute:`、`setOverrideUserInterfaceStyle:`、`performWithoutAnimation:`、`setClipsToBounds:`，且开头就取 `UIViewControllerRepresentableContext.coordinator`（`bl 0x10097394c`）⇒ **updateUIViewController(_:context:)**
  - `0x10042a424`（0x50 B）→ `ldr x20,[x1]` → `bl 0x100420810` → `objc_msgSend(self->字段, setDelegate:, NULL)` → `objc_msgSend(self->字段, setDataSource:, NULL)`（selref 0x100b64608→setDelegate:、0x100b64be0→setDataSource:）⇒ **拆解/置空类要求**（是否 `dismantleUIViewController` 待验证）
  - `0x10042a474`（0x64 B）→ `bl 0x10042a134` → `bl objc_allocWithZone` → `bl 0x1004229a0` ⇒ **makeCoordinator()**（0x1004229a0 = Coordinator 的 init：`swift_getObjectType`、`swift_unknownObjectWeakInit`、`NSNotificationCenter defaultCenter addObserver:selector:name:object:` 注册 `applicationWillResignActive` / `applicationDidBecomeActive`）
  - `0x10019df60`、`0x1000d725c`、`0x1000d7260`：其余 3 个代码见证（本类型/其它模块函数，本轮未展开）
- 结论：补证 17 把 0x10042a38c/3d4/424/474 记作「UIViewRepresentable 见证表项」，**本轮更正为 UIViewControllerRepresentable**（依据：0x10042a3d4 的实现体直接取 `UIViewControllerRepresentableContext.coordinator`；0x10041c4a4/0x10042135c 使用 `UIPageViewController` 的 `initWithTransitionStyle:navigationOrientation:options:` 与 `setViewControllers:direction:animated:completion:`；类型见证含 `UIPageViewController`）。

### 3.3 0x10042d80c —— outlined initializeWithCopy 包装（PageCurlReaderView，0x3b8 字节）
- 边界：`0x10042d80c..0x10042d840`（0x34 = 52 B，13 条指令，函数起点=自身）。
- 指令原文（含行号，full.asm）：
  - `10042d80c: stp x20, x19, [sp, #-0x20]!`
  - `10042d810: stp x29, x30, [sp, #0x10]` / `10042d814: add x29, sp, #0x10`
  - `10042d818: mov x19, x1`（x19 ← 原 x1）
  - `10042d81c: mov x1, x0`（x1 ← 原 x0）
  - `10042d820: adrp x2, 0x100b31000` / `10042d824: add x2, x2, #0xc48`（x2 ← 0x100b31c48）
  - `10042d828: mov x0, x19`（x0 ← 原 x1）
  - `10042d82c: bl 0x10042c248`
  - `10042d830: mov x0, x19` / `10042d834: ldp x29, x30, [sp, #0x10]` / `10042d838: ldp x20, x19, [sp], #0x20` / `10042d83c: ret`
- 解释：x0 = 源指针（指向一个 PageCurlReaderView 值），x1 = 目标指针；内部改写成 `0x10042c248(dst=orig_x1, src=orig_x0, metadata=0x100b31c48)` 并返回 dst（x0=x19）。即 **`(src*, dst*) -> dst*` 的「拷贝构造」包装**（参数顺序相比值见证表换了位：值见证是 (dst, src, metadata)）。
- callee `0x10042c248`：`0x10042c248..0x10042c700`，0x4b8 = 1208 B，是 **值见证 initializeWithCopy**：逐字段搬运（`10042c270: ldrb w8,[x1]` → `10042c274: strb w8,[x0]`、`ldp/stp`、`ldur q0/stur q0`、`ldp q0,q1/stp q0,q1` 按 1/2/4/8/16 字节混合拷贝），对引用计数字段调用 `10042c2d4: bl 0x100976d18`（stubmap: `swift_bridgeObjectRetain`）。`x2`（metadata）在该函数体内未参与寻址（编译期已知本模块类型）。
- 入参形态：两个指针（x0=src，x1=dst），无 swiftself，返回 x0=dst（可作为表达式结果，调用点均忽略）。
- 判定：被拷贝对象 0x3b8=952 字节，与 3.5 处的 memcpy 长度一致；metadata 0x100b31c48 即 3.1/2.2 的 PageCurlReaderView 元数据槽 ⇒ 该 helper 是 **PageCurlReaderView 的 outlined copy**（Swift 为「大结构体自传」在调用点外提的拷贝助手）。

### 3.4 0x100434b74 —— outlined destroy 包装（同一类型）
- 边界：`0x100434b74..0x100434ba0`（0x2c = 44 B，11 条指令）。
- 指令原文：
  - `100434b74: stp x20, x19, [sp, #-0x20]!`
  - `100434b78: stp x29, x30, [sp, #0x10]` / `100434b7c: add x29, sp, #0x10`
  - `100434b80: mov x19, x0`
  - `100434b84: adrp x1, 0x100b31000` / `100434b88: add x1, x1, #0xc48`（x1 = 0x100b31c48）
  - `100434b8c: bl 0x10042c124`
  - `100434b90: mov x0, x19` / `100434b94: ldp x29, x30, [sp, #0x10]` / `100434b98: ldp x20, x19, [sp], #0x20` / `100434b9c: ret`
- 解释：x0 = 待销毁值指针，调 `0x10042c124(x0=值指针, x1=metadata 0x100b31c48)`，返回原指针。即 **`(value*) -> value*` 的 destroy（释放引用计数字段，不释放内存）**。
- callee `0x10042c124`：`0x10042c124..0x10042c248`，0x124 = 292 B，是 **值见证 destroy**：`ldr x0,[x0,#0x10]; bl 0x100976d00；#0x28；#0x40；#0xa8；#0xb8(cbz 判空)；#0xd0；#0xe8；#0x150；#0x160(cbz)；#0x178；#0x190；#0x1f8；#0x210；#0x258；#0x288；#0x2b0 …`，每个字段都 `bl 0x100976d00`（stubmap: `swift_bridgeObjectRelease`）。字段偏移与 0x10042c248 的拷贝偏移一一对应。
- 入参形态：单指针；无返回值语义（返回原指针仅为便于串联）。

### 3.5 0x10043743c —— 惰性见证表缓存 getter（conformance 0x10098f850）
- 边界：`0x10043743c..0x10043747c`（0x40 = 64 B）。
- 指令原文（16 条）：
  - `10043743c: adrp x8, 0x100b7f000` / `100437440: ldr x0, [x8, #0xac8]` / `100437444: cbz x0, 0x10043744c` / `100437448: ret`
  - `10043744c: stp x29, x30, [sp, #-0x10]!` / `100437450: mov x29, sp`
  - `100437454: adrp x0, 0x10098f000` / `100437458: add x0, x0, #0x850` → x0 = 0x10098f850
  - `10043745c: adrp x1, 0x100b31000` / `100437460: add x1, x1, #0xc48` → x1 = 0x100b31c48
  - `100437464: bl 0x100976f64`（`swift_getWitnessTable`）
  - `100437468: adrp x8, 0x100b7f000` / `10043746c: add x8, x8, #0xac8` / `100437470: stlr x0, [x8]` / `100437474: ldp x29, x30, [sp], #0x10` / `100437478: ret`
- 解释：缓存槽 `0x100b7fac8`（`__DATA,__data`，文件偏移 0xb6a890+0x15238）。命中返回缓存；未命中取 conformance 0x10098f850（即 UIVCR 那条）调 `swift_getWitnessTable(desc, PageCurlReaderView 元数据槽)`，`stlr` 单拷贝发布写回。
- 入参形态：无入参，x0 返回 witness table 指针。

### 3.6 四个函数的全量引用扫描结果（脚本 /tmp/txtr/r166_refs.py + /tmp/txtr/r166_rel32.py）
扫描口径：① full.asm 全量 2,477,266 条指令里 `bl/b` 立即数等于目标（DIRECT）；② adrp+add/sub 配对算出目标（取址）；③ 任意行原文出现 `0x<target>` 字面；④ 全文件所有有文件偏移的段按 4 字节步进扫 rel32（`addr+i32==target`）；⑤ 全文件扫 8 字节绝对指针。

| 目标 | DIRECT bl | 取址(adrp+add) | rel32 数据引用 | abs8 指针 | 合计引用 |
|---|---|---|---|---|---|
| 0x10042d7cc（View 一致性惰性 getter） | 0 | 0 | 0 | 0 | **仅 1 条 `b`（下方）** |
| 0x10042d80c（outlined copy） | 5 | 0 | 0 | 0 | 5 |
| 0x100434b74（outlined destroy） | 4 | 0 | 0 | 0 | 4 |
| 0x10043743c（UIVCR 一致性惰性 getter） | 3 | 0 | 0 | 0 | 3 |
| （对照）0x10042d62c PageCurlReaderView metadata accessor | 0 | 0 | 0 | 0 | 0 |
| （对照）0x10042d7b8 ReaderCurlTempo metadata accessor | 0 | 0 | 0 | 0 | 0 |
- 0x10042d7cc 的唯一「引用」不是外来的：`10042d7c8: b 0x10042d7cc`（full.asm 行 1090961 附近），位于 **0x10042d7b8 函数的尾部**（__unwind_info 把 0x10042d7b8..0x10042d7cc 记成 0x14 B 一段：`10042d7b8 adrp x0,0x100b31000` / `10042d7bc add x0,x0,#0xd28` / `10042d7c0 mov x1,#0` / `10042d7c4 ret` / `10042d7c8 b 0x10042d7cc`）。即 0x10042d7b8 有两条出口：正常返回 `x0=0x100b31d28,x1=0`；另一条无条件跳到 0x10042d7cc。0x10042d7c8 自身也是 0 引用（无 bl、无 rel32、无 abs8）。**待验证**：这更像编译器把两条「元数据/见证表访问器」并进同一 unwind 区间，0x10042d7c8 是 1 指令的转发桩。
- 结论（事实）：0x10042d7cc 在 `__text` 与全部数据段里 **没有任何调用者与取址者**（=本镜像内为死代码/纯 ABI 残留）；0x10043743c 只有 3 个调用者，全部落在 0x10042a4d8 段内（见 3.7）。

### 3.7 四个函数的调用者逐个定位（含候选 bl 点核对）
#### （a）0x10042d80c 的 5 个调用者
| bl 点(地址) | 所在函数（起点..终点, 长度） | 该函数是什么 | 判定依据 |
|---|---|---|---|
| 0x10041e06c | 0x10041df34..0x10041e720 (0x7ec) | **updateUIViewController(_:context:) 实现体** | witness 0x10042a3d4 `bl 0x10041df34`(0x10042a40c)；函数开头 `10041df58: mov x22, x20`（swiftself 入参）/`10041df5c: mov x19, x1`（context）/`10041df60: mov x24, x0`（被更新的 UIViewController）；体内 `bl 0x10097394c`（`UIViewControllerRepresentableContext.coordinator` getter）13 次；选择器 `setSemanticContentAttribute:`/`setOverrideUserInterfaceStyle:`/`performWithoutAnimation:`/`setClipsToBounds:` |
| 0x10041e448 | 同上 | 同上 | 同上 |
| 0x10042178c | 0x10042135c..0x1004219dc (0x680) | **UIPageViewController 构造/装配函数**（按参构造并配置 page controller） | 选择器：`initWithInteger:`、`initWithTransitionStyle:navigationOrientation:options:`、`view`、`setSemanticContentAttribute:`、`setOverrideUserInterfaceStyle:`、`setDoubleSided:`、`bounds`、`setFrame:`、`setDelegate:`、`layoutIfNeeded`；开头 `100421388: mov x21, x20`（swiftself）、`100421390: mov x22, x0`；入参 (x0, x1) 双参 + swiftself。调用者：0x10041d458（在 0x10041d3f4 内，w1=0）与 0x10041ed50（在 0x10041e794 内，w1=1，前一条 `10041ed44: strb wzr, [x21, x20]`） |
| 0x100422d3c | 0x1004229a0..0x100422e50 (0x4b0) | **Coordinator 类 init**（唯一调用者 0x10042a4bc 在 makeCoordinator 见证体内） | 开头 `1004229bc: mov x19, x20`（swiftself=新对象）/`1004229c0: mov x20, x0`（x0=PageCurlReaderView* 值）；`bl swift_getObjectType`、`bl swift_unknownObjectWeakInit`、`bl objc_allocWithZone`；选择器 `defaultCenter`、`addObserver:selector:name:object:`、`applicationWillResignActive`、`applicationDidBecomeActive` |
| 0x10042a4b4 | 0x10042a474..0x10042a4d8 (0x64) | **makeCoordinator() 见证实现**（UIVCR 见证表 10 项中的第 7 项 #6，条目头 0x10098f894） | 见 3.2B：`bl 0x10042a134` → `bl objc_allocWithZone`(0x10097691c) → `bl 0x1004229a0`；结果 `str x0, [x19]`（x19=x8 间接返回槽） |

- 5 个候选点全部核完：**0x10041e06c / 0x10041e448 / 0x10042178c / 0x100422d3c / 0x10042a4b4 全部就是 0x10042d80c 的 bl 点**（无遗漏、无其它）。
- 0x10041e06c 现场（原文 + 解释）：
  - `10041e034: bl 0x10097394c`（取 context.coordinator）；`10041e038: ldr x20, [sp, #0x5c8]`（x20=coordinator）
  - `10041e03c: adrp x8, 0x100b7f000` / `10041e040: ldr x25, [x8, #0x730]` → x25=iv ar 偏移全局 `*(0x100b7ff30)`（类型元数据侧的 field offset 变量）
  - `10041e044..10041e050: memcpy(sp+0x5f8, coordinator+x25, 0x3b8)`（把 coordinator 里内嵌的 PageCurlReaderView 旧值搬到栈）
  - `10041e054..10041e060: memcpy(coordinator+x25, x22, 0x3b8)`（把新值 x22=self 写进 coordinator）
  - `10041e064: add x1, sp, #0x58` / `10041e068: mov x0, x22` / `10041e06c: bl 0x10042d80c`（再拷一份 self 到 sp+0x58）
  - `10041e070: add x0, sp, #0x5f8` / `10041e074: bl 0x100434b74`（销毁旧值副本）
  - 解释：这就是 Swift「给 stored property（0x3b8 B 结构体字段）赋值」展开出的 load 旧值→存新值→销毁旧值，加上一份留给后续计算（`10041e088: CGAffineTransformMakeTranslation` 用 sp+0x58）的 self 副本。**与 SwiftUI 视图构造无关**，是 updateUIViewController 里对 coordinator 状态的同步。
- 0x10041e448 现场：`10041e440: add x1, sp, #0x58` / `10041e444: mov x0, x22` / `10041e448: bl 0x10042d80c` → 之后 `10041e45c..10041e46c` 用 selref `0x100b64b20`=`performWithoutAnimation:` 发 `objc_msgSend(x20, performWithoutAnimation:block)`（block 由 `10041e42c: bl _Block_copy` 备好）。解释：同一函数里第二处 self 拷贝（供动画关闭块调用）。
- 0x10042178c 现场：`100421774: add x0, x19, #0x4b8` / `100421778: mov x1, x24` / `100421780: bl memcpy`（0x3b8，把 x24 拷入对象 +0x4b8）/ `100421784: add x0, x19, #0x4b8` / `100421788: add x1, x19, #0xb0` / `10042178c: bl 0x10042d80c`（再拷到对象 +0xb0）/ 后面 `1004217d0: add x0, x19, #0x4b8` / `1004217d4: bl 0x100434b74`（销毁 +0x4b8 的临时）。解释：x19 为被构造对象（UIPageViewController 派生/或包装对象），对象内嵌两份 0x3b8 B 的 PageCurlReaderView 副本（+0xb0、+0x4b8）。
- 0x100422d3c 现场：`100422d34: add x1, sp, #0x18` / `100422d38: mov x0, x20` / `100422d3c: bl 0x10042d80c`（把 view 值拷到栈 sp+0x18）/ `100422d48: bl 0x10002992c` → `100422e24: mov x0, x20` / `100422e28: bl 0x100434b74`（收尾销毁）。解释：Coordinator init 里的「借出/归还」拷贝，仅栈上临时。
- 0x10042a4b4 现场：`10042a490..10042a498: memcpy(sp+0x3b8, x20(swiftself), 0x3b8)` → `10042a49c: mov x0,#0` / `10042a4a0: bl 0x10042a134`（某类元数据/类对象辅助） / `10042a4a4: bl 0x10097691c`(`objc_allocWithZone`) / `10042a4a8: mov x20, x0`（swiftself=新对象） / `10042a4ac: add x0, sp, #0x3b8` / `10042a4b0: mov x1, sp` / `10042a4b4: bl 0x10042d80c`（self 再拷一份到 sp） / `10042a4b8: add x0, sp, #0x3b8` / `10042a4bc: bl 0x1004229a0`（Coordinator init，x0=栈上 self 副本） / `10042a4c0: str x0, [x19]` / `ret`。解释：makeCoordinator 见证把 952 B 的 `self` 两次拷到栈（一次 memcpy 借出给 init，一次 outlined copy 作所有权副本），再 new Coordinator。**这是 representable 见证层的实参搬运点，不是 View.body。**

#### （b）0x100434b74 的 4 个调用者
| bl 点 | 所在函数 | 角色 |
|---|---|---|
| 0x10041e074 | 0x10041df34（updateUIViewController 实现体） | 销毁 coordinator 内嵌属性的旧值副本（见上） |
| 0x1004217d4 | 0x10042135c（UIPageViewController 装配函数） | 销毁 +0x4b8 的临时副本 |
| 0x100422e28 | 0x1004229a0（Coordinator init） | 销毁栈上 view 临时 |
| 0x100429ee8 | 0x100429eac..0x10042a12c (0x280) | **ObjC 类的 `.cxx_destruct` IMP** |
- 0x100429eac 的证据链（本轮新证）：`__objc_methlist`（0x1009773d0 起）中相对方法表项位于 `0x100978234`：`name` 相对字段 → 0x100b658c8（`__objc_selrefs`），其 chained-fixup 原始值 `0x10000000ab549b` 解码为 `0x100ab549b`，读 __objc_methname 得字符串 **`.cxx_destruct`**；`types` → `0x1009b300e` = `v16@0:8`；`imp` → `0x100429eac`。现场：`100429ecc: adrp x8,0x100b7f000`/`100429ed0: ldr x8,[x8,#0x730]`（=`*(0x100b7ff30)`）/`100429ed4..100429ee0: memcpy(sp+8, x19+x8, 0x3b8)` / `100429ee8: bl 0x100434b74`（销毁该栈副本）→ 随后 `100429ef4..100429ef8: add x0,x19,x8'; bl swift_unknownObjectWeakDestroy`；体内另有 11 次 `swift_bridgeObjectRelease`（bl 0x100976d00）。解释：该类有一个 952 B 的 PageCurlReaderView 存储属性（以及弱引用），`.cxx_destruct` 负责把其引用计数字段放掉。
- 结论：0x100434b74 的 4 个调用者都在「销毁一个 PageCurlReaderView 值副本」的清理点（属性赋值旧值、栈临时、类析构），**没有任何一个在视图构造/ViewBuilder 里**。

#### （c）0x10043743c 的 3 个调用者（全在 0x10042a4d8 段）
| bl 点 | 所在标签 | 尾调目标 | 说明 |
|---|---|---|---|
| 0x10042a4fc | 0x10042a4d8（`__unwind_info` 记作 0xa0 B 一段，下一函数 0x10042a578） | `b 0x10097391c`（UIVCR `_makeView` 扩展默认实现） | 取 UIVCR 见证表 → `mov x3, x0`（见证表当 x3 传）→ 恢复寄存器后尾调 |
| 0x10042a54c | 0x10042a528（**不是** unwind 起点，落在 0x10042a4d8..0x10042a578 区间内） | `b 0x1009738ec`（UIVCR `_makeViewList` 默认实现） | 与上者同构 |
| 0x10042a588 | 0x10042a578（0x24 B） | `bl 0x100973910`（UIVCR `body.getter` 默认实现）+ `10042a598: brk #0x1`（尾后陷阱） | `mov x19,x0; bl 0x10043743c; mov x1,x0; mov x0,x19; bl 0x100973910` |
- 解释：这 3 段是 **View 一致性（0x10098f800）见证表里的「默认实现转发 thunk」**：SwiftUI 的扩展默认实现是带 `Self: UIViewControllerRepresentable` 约束的泛型函数，调用时必须把 `Self` 的 UIVCR 见证表作为隐式实参传进去，所以这里先调惰性 getter 0x10043743c 取表（`x3` 或 `x1`），再跳进扩展实现。
- 0x10042a528 为何在 unwind 表里不是函数起点：它的 `bl 0x10043743c` 及寄存器恢复与 0x10042a4d8 同构但独立成段（有自己的 `stp x24,x23…` 开场与 `ldp` 收尾），推断为「同源 thunk 被编译器合并相邻布局、unwind 只登记首个入口」**（待验证）**；见证表里它确被当作独立实现指针引用：表项 #3（条目头 0x10098f82c，impl 字段在 0x10098f830，字值 `0xffa9acf8`）→ 0x10098f830 + (-0x565308) = 0x10042a528（#2 的 0x10098f828 字值 `0xffa9acb0` 对应 0x10042a4d8，两者相邻）。

### 3.8 判定：这些调用者是不是 SwiftUI ViewBuilder / representable 构造点？
- **不是 View.body / ViewBuilder**：`rg 'ViewBuilder' full.asm` **0 命中**（全量 101 MB 反汇编里没有任何 SwiftUI ViewBuilder 相关调用/符号）；四个函数的调用链上也没有 `__swift5_capture` 闭包上下文、没有 `partial apply` 转发器、没有 `buildBlock`/`TupleView` 类符号。所有被调函数都可用 stubmap 命名，全部是 UIKit / Foundation / Swift 运行时（objc_msgSend、swift_retain/release、swift_bridgeObjectRetain/Release、memcpy、swift_getWitnessTable）或本模块的 UIKit 层实现。
- **是 UIViewControllerRepresentable 见证层的代表点**：4 个函数是 Swift 为 952 B 的 `PageCurlReaderView` 生成的 outlined copy / destroy 及两条惰性见证 getter。它们只出现在
  1. `updateUIViewController(_:context:)` 实现体（0x10041df34，由见证 0x10042a3d4 进入）；
  2. `makeCoordinator()` 见证（0x10042a474）与其 Coordinator init（0x1004229a0）；
  3. UIPageViewController 装配函数（0x10042135c，被 0x10041d3f4 / 0x10041e794 调用）；
  4. 承载类的 `.cxx_destruct`（0x100429eac）；
  5. View 一致性见证的默认实现转发 thunk（0x10042a4d8/528/578）。
- 因此：**PageCurlReaderView 的「视图构造」不在这些点**——`body` 由 SwiftUI 的 `UIViewControllerRepresentable` 扩展默认实现提供（0x100973910），本类型没有手写 ViewBuilder body；本类型的「representable 构造点」= `makeUIViewController`（0x10041c4a4，经见证 0x10042a38c 进入）+ `makeCoordinator`（0x10042a474→0x1004229a0）。补证 19 §2.5 待续项到此闭环。
- 顺带：`0x10042d7cc`（View 一致性 getter）全文件 0 引用，说明 SwiftUI 侧取 View 见证表不是通过这个 getter（可能直接用 conformance descriptor 或静态指针），该函数在本镜像内是死代码（待验证：是否由 dylib 外部绑定使用）。

### 3.9 本轮新增/更正的既有结论
1. 更正（补证 17）：「0x10042a474 = UIViewRepresentable 见证表 makeCoordinator 项，同表 0x10042a38c/0x10042a3d4/0x10042a424」→ 实为 **UIViewControllerRepresentable** 一致性（0x10098f850）的 4 个方法见证（makeUIViewController / updateUIViewController / 拆解类 / makeCoordinator）；UIViewRepresentable 在本类型上不存在。
2. 新增：本类型两条一致性（0x10098f800 = View，0x10098f850 = UIVCR）；两条惰性 getter 的缓存槽（0x100b7fa30 / 0x100b7fac8）与 0 引用/3 引用差异。
3. 新增：0x10042d80c / 0x100434b74 的类型断言（操作对象 = 952 B 的 PageCurlReaderView，元数据槽 0x100b31c48；callee 0x10042c248 = initializeWithCopy、0x10042c124 = destroy，依 `swift_bridgeObjectRetain/Release` 判据）。
4. 新增：0x100429eac = 某 ObjC 类的 `.cxx_destruct` IMP（相对方法表解码），该类含 952 B 的 PageCurlReaderView 存储属性。

## 4. 未证实（本轮）
1. 协议名（`View` / `UIViewControllerRepresentable`）是**反推**：依据被尾调的 SwiftUI 扩展方法的 demangle 符号与所用 UIKit API；未能直接读出协议名字符串（两条 conformance 的 Protocol 相对指针目标 0x100b322b8 / 0x100b322f0 不是标准 ProtocolDescriptor 形态，解码未明）。
2. 0x10042a424 对应 UIVCR 的哪一条要求（现象：对 self 内字段发 `setDelegate:nil` + `setDataSource:nil`，先 `bl 0x100420810`；疑为拆解/dismantle 类，未定名）。
3. 0x10042135c 的上游身份未定：其两个调用点为 0x10041d458（在 0x10041d3f4 内；0x10041d3f4 由 `100437430: ldp x0,x1,[x20,#0x10]; b 0x10041d3f4` 这种 trampoline 间接进入，体内 `swift_beginAccess` + `swift_unknownObjectWeakLoadStrong` 各两次，疑为弱引用/闭包辅助）与 0x10041ed50（在 0x10041e794 内，该函数动态栈分配 + `childViewControllers`/`setDisableActions:`/`setOpaque:`/`body`/`commit` 选择器）。
4. 0x10042d7c8（1 指令 `b 0x10042d7cc`，被 unwind 并入 0x10042d7b8 段）的用途未证实；它自身也 0 引用。
5. 0x10042a528 未出现在 `__unwind_info` 函数起点表（0x10042a4d8..0x10042a578 合为一段），原因未证实（推断为相邻 thunk 合并布局）。
6. 见证表每项第一字（低位=1 的名字相对指针，指向 0x100b322c0 等 8 字节步进记录）的语义未解（推测为 relative method descriptor / 要求的名称记录）。
7. 0x10041d3f4 与 0x10041e794 是否属同一类型（是否同属承载类方法）未证实。
8. 0x10042a474 中「两次拷贝 self 到栈」（memcpy 到 sp+0x3b8 + outlined copy 到 sp）里，outlined copy 那份副本在后续指令中未被读取，其所有权目的未证实（推测为所有权交接占位）。

## 5. 脚本与复现
- /tmp/txtr/r166_dump.py：按地址区间从 full.asm 抽指令（`python3 r166_dump.py 10042d7cc 10042d80c`）。
- /tmp/txtr/r166_refs.py：单趟扫 full.asm（bl/b 目标、adrp+add 取址、字面量）+ 全文件 8 字节指针扫描。
- /tmp/txtr/r166_rel32.py：全段 4 字节相对指针 + 8 字节指针扫描（`python3 r166_rel32.py 10042d7cc 10042d80c ...`）。
- /tmp/txtr/r166_funcsum.py：给函数起点，输出区间内 bl/b 及 stubmap 名、ret/brk（`python3 r166_funcsum.py 10041df34`）。
- /tmp/txtr/r166_sel.py：列出函数区间内用到的 objc 选择器（__objc_selrefs chained-fixup 解码 → __objc_methname）。
- 数据：/tmp/txtr/stubmap.json（stub→符号名 1860 条）、/tmp/txtr/r163_funcstarts.json（19841 个函数起点）、/tmp/txtr/r160_secs.json（43 段）。
