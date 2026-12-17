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
- 指令原文（完整 15 条）：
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
