# TOC 目录跳转专项 · 补证23（第 394 轮 A）

> 承接 `TOC目录跳转专项-补证22.md` §五 未证实 4 条 U-22-A..D。
> 二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`；全量反汇编 `/tmp/txtr/full.asm`（r308_raw.py 回补 0xd65f03c0，地址列冒号后带空格，上界 0x100977344）；函数边界只用 `/tmp/txtr/r176_fstarts.json`（30460 个 fstart）。
> 本轮点名 4 条，逐条取证，不涉其它领域。

## 一、方法

- 引用反查：`r371_who.py <addr>`（rebase 槽 + `r370_adrpx.json` 折叠代码点 → 归到 `r176` 函数）、`r383c_relref.py <target>`（全镜像 `addr + s32(word) == target` 的 rel32 槽枚举）。
- 调用图上溯：`r369_callgraph.py callers <fn>`。
- 区间反汇编：`r326_dump.py <lo> <hi>`（按 4KB 页前缀精确过滤）。
- 布局/字段：`r387c_fov.py desc|trace`、`r377_tbl.py`、`r377_fields.py`。
- 符号表：`r368_stubmap.json`（stub 桩 1863 条）、`r358_binds.json`（GOT 绑名 9546 条）。
- ABI 规则：FOV_byte = md+0x10+8×NumKeyArguments（非泛型 md+0x10）；`State<T>` = alignUp(sizeof T, 8)+8；`EbookBookmark` desc `0x1009d7830`（4 字段 id UUID@0x0 / location@0x10(65) / label@0x58(16) / createdAt@0x68，size=0x70）；`EbookReaderView` desc `0x1009d7d74`（70 字段，size 0xAB0）；`swift_beginAccess` stub `0x100976cf4`，flags 在 **w2**（`ExclusivityFlags` Read=0x0 / Modify=0x1 / ActionMask=0x1 / Tracking=0x20）。
- stdlib 源码副本：`/tmp/swift_src/Exclusivity.h`、`/tmp/swift_src/MetadataValues.h`、`/tmp/swift_src/x_Exclusivity.cpp`。

## 二、结论汇总

| # | 点名项 | 结论 | 判定 |
| --- | --- | --- | --- |
| 1 | **U-22-D** `EbookBookmark` 真实访问点 | desc `0x1009d7830` 全镜像仅 3 处引用：GOT 槽 `0x100b18090`（描述符指针）、`__DATA.__data` 槽 `0x100b6d900`（不完整元数据记录的 Description 字段）、代码点 `0x10002aacc/adrp+add`（= `EbookBookmark` 的 **type metadata accessor** `0x10002aac4`）。该 accessor 共 **23 个 bl 调用点**，全部落在书签域：① 合成 `Codable`（`encode(to:)` `0x1000172b4` / `init(from:)` `0x100017580`）；② SwiftUI `@State<[EbookBookmark]>` 的读写（`State.wrappedValue` getter `0x1009740e4` / setter `0x1009740f0`）；③ 数组增删（`swift_arrayInitWithTake*`/`_allocateBufferUninitialized`）；④ 埋点事件串 `epub.bookmark.open.` `0x1009b2e70` / `epub.bookmark.delete.` `0x1009b2e90`（函数 `0x10008e658`）；⑤ JSON 落盘加载（`JSONDecoder.decode` @`0x10009213c`、异步版 `0x10009859c`）。**持有者是书签 UI 列表 `EPUBMarksLibraryView`（desc `0x1009d7de8`，13 字段，字段 #9 `_bookmarks: State<[EbookBookmark]>`，另有 `onBookmark: (EbookBookmark)->()` #4 / `onDeleteBookmark` #5）**；`EbookReaderView` 70 字段里**没有** `[EbookBookmark]`，只有 `_showBookmarks: State<Bool>`。**TOC 侧不碰 `EbookBookmark`**（23 个调用点无一属 TOC/catalog 路径） | **闭合** |
| 2 | **U-22-C** `w2=0x5` 单站点语义 | **该站点不存在**。全镜像 `bl 0x100976cf4`（`_swift_beginAccess`）共 **8567** 站，向上回溯最后一次写 `w2/x2` 的定值桶：`0x0`(Read) **4152** / `0x1`(Modify) **2937** / `0x21`(Modify\|Tracking) **1379** / `0x20`(Read\|Tracking) **94** / 寄存器传入 **3** / 窗口内无写 **2**；**0 个 `0x5`**。补证21 统计里的那个 `#0x5` 源于 `0x10081e568 mov w2, #0x5`，但它与其后 6 条处的 `bl 0x100976cf4`（`0x10081e580`）之间隔着 `b 0x10081eaf0`（跳到 `0x10082f574` 的调用），且该站点的 flags 寄存器被 `0x10081e578 mov x2, #0x0` 重新置 0 ⇒ **该站点 flags=0=Read**。stdlib 侧 `ExclusivityFlags` 只有 `Read=0x0 / Modify=0x1 / ActionMask=0x1 / Tracking=0x20` 三个定义位，`0x2/0x4/0x8/0x10` 未定义 ⇒ `0x5` 本身不可能是合法 flags | **闭合**（并更正补证21/22 的 w2 桶） |
| 3 | **U-22-B** `State._modify` | 导入表/桩表 `_$s7SwiftUI5StateV*` **仅 6 条**（`wrappedValue` init `0x1009740d8` / getter `0x1009740e4` / setter `0x1009740f0` / `projectedValue` `0x1009740fc` / `Ma` `0x100974108` / `Mn`），**无 `xvM`**；909 个 setter 调用点落 384 函数，与 `swift_task_switch` 交集 10 个全是完整 async 函数（`0x1003970a4` 头 `orr x29,x29,#0x1000000000000000` + `sub sp,#0xb0`），**无 ramp + `coroFrameAlloc` 的协程访问器**；384 函数里含 `swift_beginAccess` 的 11 个、共 12 站，指针全是类实例 ivar（`+0x18/+0x20/+0x28/+0x80`）或全局槽 `0x100b75278`，**没有一站落在 `State._value`（偏移 0）**；其中 4 站紧随 `bl 0x1009740e4`（getter 取出的类引用）。语义等价形态 = getter→变异→setter 两段式（`0x100036d50` 建书签、`0x100054598` 删书签） | **闭合（负）** |
| 4 | **U-22-A** `Environment<DismissAction>/<ScenePhase>` 的 size | 字段定位确认：`EbookReaderView` 70 字段表里 `#9 _dismiss` / `#10 _scenePhase`（0-based 全表序；两个 @Environment 内部序号 #0/#1）。completer `0x1000aa800` 的压栈槽 #9 `[sp,#0x48]` / #10 `[sp,#0x50]` 都是 **`TypeLayout*` 指针**，来自运行时：`0x1000aa8b0 bl 0x100077fe4`（缓存式泛型元数据 helper，`w0=0x13f`）传 `x2=GOT(0x100b1ac50,_$s7SwiftUI13DismissActionVMa)` / `x3=GOT(0x100b1aa98,_$s7SwiftUI11EnvironmentV7ContentOMa)`，返回后 `ldur x8,[x0,#-0x8]`(=VWT) + `add x8,x8,#0x40`(=VWT+0x40 的 **地址** = TypeLayout 记录)。两个 `Mn` 描述符与 VWT 都在 SwiftUI dylib 内，镜像内**没有任何字节**可读；补证22 已证 108 锚点对该值无分辨力 ⇒ **静态不能得 size** | **未证实**（判据见 §3.4c：lldb 断 `0x1000aa8c4` 直接读 `$x8` 的 TypeLayout） |

## 三、逐条证据

### 3.1 U-22-D：`EbookBookmark` 真实访问点（闭合）

**(a) desc `0x1009d7830` 的三处引用（`r371_who.py 0x1009d7830`）**

```
== 0x1009d7830
  数据槽(rebase→本地址): 2 0x100b18090,0x100b6d900
    code 0x10002aacc add 直接   fn 0x10002aac4
```

| 引用点 | 所在段 | 语义 |
| --- | --- | --- |
| `0x100b18090` | `__DATA_CONST,__got`（段基 `0x100b17c00`，size `0x6460`） | GOT 槽 = 描述符符号 `…EbookBookmarkVMn` 的 rebase 目标（字段记录里的 `<sym02:EbookBookmark(struct)>` 就经它） |
| `0x100b6d900` | `__DATA,__data`（段基 `0x100b6a010`，size `0x43d9d`） | 不完整元数据记录的 **Description** 字段（`md+8`） |
| `0x10002aacc` | `__TEXT,__text` | `adrp x2,0x1009d7000` + `0x10002aad0 add x2,x2,#0x830` = 把 desc 当参数传给 accessor |

**(b) `0x10002aac4` = `EbookBookmark` 的 type metadata accessor（Ma）**

```
10002aac4: adrp x1, 0x100b6d000
10002aac8: add  x1, x1, #0x8d8      ; x1 = 0x100b6d8d8  ← metadata cache 字
10002aacc: adrp x2, 0x1009d7000
10002aad0: add  x2, x2, #0x830      ; x2 = 0x1009d7830  ← desc
10002aad4: b    0x10002aad8
10002aad8: mov  x8, x0
10002aadc: ldr  x0, [x1]            ; cache 命中直接返回
10002aae0: cbz  x0, 0x10002aaec
10002aae4: mov  x1, #0x0
10002aae8: (ret 0xd65f03c0 — full.asm 漏，见 r308_raw.py)
10002aaec: stp  x29, x30, [sp, #-0x10]!
10002aaf0: mov  x29, sp
10002aaf4: mov  x0, x8              ; x0 = 原 x0（AOT 泛型参数占位=0）
10002aaf8: mov  x1, x2              ; x1 = desc
10002aafc: bl   0x100976eec          ; GOT `_swift_getSingletonMetadata(cache, desc)`
10002ab00: ldp  x29, x30, [sp], #0x10
10002ab04: (ret)
```
- `0x100976eec` 由 `r368_stubmap.json` 绑定为 `_swift_getSingletonMetadata`（GOT 槽 `0x100b1db00`）。
- 该 Ma 是"延迟槽 + 一次性元数据"模式；与 desc `flags=0x10051`（kind 17 Struct、`(flags>>16)&3 = 1` ⇒ mi=1 有 completer）自洽。

**(c) 静态元数据记录：`md = 0x100b6d8f8`（`md` = kind 字地址）**

| 槽 | 文件字节 | 值 | 语义 |
| --- | --- | --- | --- |
| `0x100b6d880`…`0x100b6d8d8` | — | — | VWT 占位（0x58 B，Incomplete） |
| `0x100b6d8d8` | `00…00` | 0 | Ma 的 metadata **cache** 字（`add x1,#0x8d8` 那个） |
| `0x100b6d8f0`（= md−8） | `80d8b600 00002000` | `0x100b6d880` | **VWT 指针**（md[−8]→VWT，与任务书规则一致） |
| `0x100b6d8f8`（= md） | `00020000 00000000` | `0x200` | **Kind = Struct** |
| `0x100b6d900`（= md+8） | `30789d00 00009001` | `0x1009d7830` | **Description** |
| `0x100b6d908`（= md+0x10） | 4×0 | 0 | 动态 FOV 向量（`FOV_byte = md+0x10+8×NumKeyArguments`，非泛型 = md+0x10），mi=1 ⇒ 文件内全 0，运行期由 completer `0x10002b3f8` 填（补证22 §3.1） |

**(d) 23 个 Ma 调用点全部属书签域（`r369_callgraph.py callers 0x10002aac4`）**

| # | bl 站点 | 所在函数 | 判读依据（桩调用 / 数据引用） | 角色 |
| --- | --- | --- | --- | --- |
| 1 | `0x1000173b4` | `0x1000172b4` | `KeyedEncodingContainer.encode(_:forKey:)` ×3、`UUIDV`/`DateV` Ma、`encode(String)` | 合成 `EbookBookmark.encode(to:)` |
| 2 | `0x100017668` | `0x100017580` | `KeyedDecodingContainer.decode` ×3、`UUID()`,`Date()`、`bridgeObjectRelease` | 合成 `EbookBookmark.init(from:)` |
| 3 | `0x1000310ec` | `0x1000310bc` | `State.wrappedValue.getter` ×2、`bridgeObjectRetain/Release` | 读 `[EbookBookmark]` |
| 4 | `0x100036d7c` | `0x100036d50` | `State.getter`×2 + `UUID()` @`0x100036f64` + `Date()` @`0x100036f70` + `description`/`String.append`×3 + `State.setter`×2 | **新建书签**（id 新 UUID、createdAt=now、label 由 description 拼）并写回 `@State` |
| 5 | `0x1000499e4` | `0x100049934` | `State.wrappedValue.setter` | 写回 `@State` |
| 6 | `0x10005437c` | `0x100054368` | `bridgeObjectRetain` | 值拷贝辅助（destroy/initWithCopy） |
| 7 | `0x100054438` | `0x1000543a8` | `Date.FormatStyle.DateStyle.abbreviated` + `TimeStyle.omitted` + `Date.formatted(date:time:)` | 书签行的时间标签（**只显示日期**） |
| 8 | `0x100054514` | `0x1000544ac` | 无桩调用 | 小访问器 |
| 9 | `0x1000545cc` | `0x100054598` | `State.getter` + `UUIDV.==` @`0x100054788` + `isUniquelyReferenced` + `State.setter` | **按 UUID 查/删书签** |
| 10 | `0x10005bbec` | `0x10005bbc0` | `State.wrappedValue.getter` | 读列表（计数/是否为空） |
| 11 | `0x10008e694` | `0x10008e658` | 见 (e) | **书签打开/删除埋点** |
| 12 | `0x10008eed8` | `0x10008eeac` | `State.getter` + `UUIDV.==` + `State.setter` | 按 UUID 定位并改 `@State` |
| 13 | `0x100092088` | `0x10009200c` | `UUIDV.ACycfC`（构造 UUID） | 制造空/新书签 |
| 14 | `0x100092170` | `0x10009213c` | `URL.deletingLastPathComponent` → `appendingPathComponent("readonly-reading-state.json")`（27B，`0x1009aa590`）→ `Data(contentsOf:)` → `JSONDecoder.decode` → `State.setter` | **同步从磁盘反序列化** |
| 15 | `0x100093460` | `0x100093440` | `isUniquelyReferenced` | 数组 COW 检查 |
| 16 | `0x100093994`/`0x1000939e0` | `0x100093940` | `_minimumMergeRunLength`、`_allocateBufferUninitialized` | 数组扩容/排序 |
| 17 | `0x100093eec` | `0x100093eb4` | `arrayInitWithTakeFrontToBack`×2、`BackToFront` | 数组搬移 |
| 18 | `0x100094768` | `0x100094730` | `arrayInitWithTakeFrontToBack` | 数组插入 |
| 19 | `0x100094d60` | `0x100094bd8` | `isUniquelyReferenced`×2 | 原地修改前检查 |
| 20 | `0x10009510c` | `0x1000950d4` | `arrayInitWithTake*`×10 | 数组批量搬移（append/removeSubrange） |
| 21 | `0x100098c50` | `0x10009859c` | `checkCancellation`、`_CocoaArrayWrapper`、`JSONDecoder.decode`、`URL.deletingLastPathComponent` | **异步加载同一条落盘路径** |
| 22 | `0x1000c0fc0` | `0x1000c0f74` | 大量 `bridgeObjectRelease`/`release` | `EbookBookmark` 析构（值破坏循环） |

（23 个 `bl 站点`落在 **22 个函数**里——`0x100093940` 有 2 个站点 `0x100093994`/`0x1000939e0`，故上表 22 行。）

**(e) 埋点函数 `0x10008e658`：书签 open/delete 事件（`0x1009b2e70` / `0x1009b2e90`）**

```
10008eb84: adrp x8, 0x1009b2000
10008eb88: add  x8, x8, #0xe70      ; 0x1009b2e70
10008eb8c: sub  x8, x8, #0x20       ; → Swift 常量字符串对象 0x1009b2e50，文本在 +0x20
10008eb90: orr  x8, x8, #0x8000000000000000
10008eb94: mov  x21, #0x13
10008eb98: movk x21, #0xd000, lsl #48   ; 小字符串长度 19 = len("epub.bookmark.open.")
...
10008ec30: adrp x8, 0x1009b2000
10008ec34: add  x8, x8, #0xe90      ; 0x1009b2e90 = "epub.bookmark.delete."
10008ec40: add  x9, x21, #0x2       ; 长度 19+2 = 21 = len("epub.bookmark.delete.")
```
- 两条事件名都再用 `CustomStringConvertible.description`（`0x100975ddc` @`0x10008ebe4`/`0x10008ec60`）拼接 `UUID` 的 `description` ⇒ 事件签名 `epub.bookmark.open.<uuid>` / `epub.bookmark.delete.<uuid>`。
- 函数首部 `0x10008e690 mov x0,#0; bl 0x10002aac4` 取 Ma，`ldur x8,[x0,#-8]`（= VWT）+ `ldr x13,[x8,#0x40]`（= VWT+0x40 = **size = 0x70**）+ `bl __chkstk_darwin`（GOT `0x100b19f28`）⇒ 泛型/不透明值缓冲动态栈分配，与补证22 的 `size(EbookBookmark)=0x70` 互证。
- 该函数**无直接 `bl` 调用者**（`r369 callgraph callers 0x10008e658` = 0）⇒ 它是经闭包/函数指针（`0x1000c0f60` / `0x1000c138c` 两枚 code 指针在 `0x10008ed28`/`0x10008ed44` 被塞进捕获盒）被调用的。

**(f) 谁持有书签列表：`EPUBMarksLibraryView`（desc `0x1009d7de8`）**

`r377_tbl.py 1009d7de8`（13 字段，flags `0x10051`，FD `0x100aa33e4`）：

```
 4 onBookmark        <sym02:EbookBookmark(struct)>c     (EbookBookmark) -> ()
 5 onDeleteBookmark  <sym02:EbookBookmark(struct)>c
 7 _dismiss          @Environment  Environment<DismissAction>
 9 _bookmarks        @State        State<[EbookBookmark]>
```
- 字段名串定位：`"bookmarks"`(带下划线 `_bookmarks`) = `0x100a937f3`（`__swift5_reflstr`）→ `r383c_relref.py 0x100a937f3` 得 FieldRecord 名字槽 `0x100aa3468` → 记录起点 `0x100aa3460` → FieldDescriptor `0x100aa33e4`（`NumFields=13`）→ 其父 desc `0x1009d7de8` = `EPUBMarksLibraryView`（一次性内联脚本反解，见 §六末行）。
- `EbookReaderView`（desc `0x1009d7d74`，70 字段）里 `rg -i bookmark` 只命中 `_marksTab`(#20) / `_showBookmarks`(#21) / `_marksPresentationActive`(#61)，**无 `[EbookBookmark]`**。
- 对照 TXT 路径：`ReaderView`(desc `0x1009db8fc`, 119 字段) 的 `_bookmarks`/`_isBookmarked`、`ReaderBottomBar`(desc `0x1009dbad4`, 41 字段) 的 `onSelectBookmark`/`onDeleteBookmark` 都在**另一套 TXT 书签模型**里（不引用 `EbookBookmark` 的 Ma）。

⇒ **结论**：`EbookBookmark` 的读写方 = **EPUB 书签 UI 列表**（`EPUBMarksLibraryView` 的 `@State _bookmarks`，回调 `onBookmark`/`onDeleteBookmark`）+ 其 JSON 持久化 + 两条埋点。**TOC 目录跳转不创建、不读写 `EbookBookmark`**（23 个 Ma 调用点无一落在 TOC/catalog 路径；TOC 侧类型是 `EbookCatalogEntry` desc `0x1009d7d58`、`EbookNavigationItem` desc `0x1009d763c`、`EbookSection` desc `0x1009d7658`，与 `EbookBookmark` 无共享字段）。
书签与 TOC 的唯一潜在交集 = `EbookBookmark.location: EbookLocation`（FOV 0x10，补证22 §3.1c）的 `section/fraction` 语义，**本轮未证实**其是否与 TOC 跳转共用同一 goto 实现（见 §五 U-23-A）。

### 3.2 U-22-C：`w2=0x5` 单站点（闭合：站点不存在，已定出误归因来源）

**(a) 全镜像 `swift_beginAccess` 站点 flags 普查（`r394a_baccess.py`）**

对 `full.asm` 里每一条 `bl 0x100976cf4`（`_swift_beginAccess`，stub 由 `r368_stubmap.json` 给）向上回溯最多 12 条指令，取**最后一次写 `w2/x2`** 的立即数：

```
total sites 8567
  w2=0x0    4152      ; Read（无 Tracking）
  w2=0x1    2937      ; Modify
  w2=0x21   1379      ; Modify|Tracking
  w2=0x20   94        ; Read|Tracking
  w2=reg    3         ; w2 来自寄存器（mov x2, xR）
  w2=none   2         ; 12 条窗口内无 w2 写（来自入参）
```

**没有任何 `0x5` 站点。** 三个 `reg` 站点：`0x10067180c`(fn `0x100671490`, `mov x2,x23`)、`0x1006cd18c`(fn `0x1006cb880`, `mov x2,x26`)、`0x1006cdb28`(fn `0x1006cd670`, `mov x2,x27`)；两个 `none` 站点：`0x100206ac8`(fn `0x100206958`)、`0x1006ccc38`(fn `0x1006cb880`)。

**(b) 那个 `mov w2, #0x5` 的真实归属**

全镜像共 719 条 `mov w2, #0x5`，其中**唯一一条**在 8 行内出现 `bl 0x100976cf4` 的是 `0x10081e568`：

```
10081e560: mov  x0, x22
10081e564: mov  x1, x23
10081e568: mov  w2, #0x5            ; ← 被误当成 beginAccess 的 flags
10081e56c: b    0x10081eaf0         ; 无条件跳走（→ 0x10081eaf0: mov x21,x27; bl 0x10082f574）
10081e570: add  x0, x23, #0x30      ; ← 另一个基本块（本块才是 beginAccess 站）
10081e574: sub  x1, x29, #0x70
10081e578: mov  x2, #0x0            ; flags = 0 = Read
10081e57c: mov  x3, #0x0
10081e580: bl   0x100976cf4         ; _swift_beginAccess
```
- `0x10081e568` 与其后的 `bl 0x100976cf4` **不在同一基本块**：中间有 `b 0x10081eaf0`，`w2=5` 传给的是 `0x10082f574`（第三参数）。
- `0x10081e580` 这一站的 flags 被 `0x10081e578 mov x2, #0x0` 重写 ⇒ **flags=0 = Read**。
- 两处同属 fn `0x10081d6ac`（`r176_fstarts.json`，区间 `0x10081d6ac..0x1008261f4`）。同函数内另有标准站点 `0x10081eb14 mov w2,#0x1` + `0x10081eb1c bl 0x100976cf4`（Modify）。

**(c) `0x5` 在 stdlib 位义上也不合法**

`/tmp/swift_src/MetadataValues.h:1521-1533`（swift-6.2.1-RELEASE，`include/swift/ABI/MetadataValues.h`）：

```cpp
enum class ExclusivityFlags : uintptr_t {
  Read             = 0x0,
  Modify           = 0x1,
  // ActionMask can grow without breaking the ABI ...
  ActionMask       = 0x1,
  // The runtime should track this access to check against subsequent accesses.
  Tracking         = 0x20
};
```
⇒ 只有三个已定义位：`0x1`(Modify/ActionMask) 与 `0x20`(Tracking)。`0x2 / 0x4 / 0x8 / 0x10` **未定义**；消费端只做 `flags & ActionMask`（`getAccessAction`）与 `flags & 0x20`（`isTracking`）。`/tmp/swift_src/x_Exclusivity.cpp:169/177/187`（`auto action = getAccessAction(flags);`、`if (!isTracking(flags)) return;`）印证运行时对其它位零解释。

⇒ **结论**：`w2=0x5` 是补证21 统计口径的**误归因**（把 `0x10081e568 mov w2,#0x5` 计给了 6 行后的 beginAccess 站）。该站真实 flags = `0x0`（Read）。全镜像 flags 全集 = {0x0, 0x1, 0x20, 0x21}（+3 处寄存器传入 + 2 处入参传入）。

### 3.3 U-22-B：`State._modify`（负证据闭合 + 语义等价形态已定位）

**(a) 导入表：`SwiftUI.State` 仅 6 个符号，无 `xvM`（复核补证22 + 补全）**

`r358_binds.json`（GOT 绑名 9546 条）与 `r368_stubmap.json`（1863 条）里 `_$s7SwiftUI5StateV*` 全量：

| GOT 槽 | 符号 | stub | bl 站点数 |
| --- | --- | --- | --- |
| `0x100b1c040` | `_$s7SwiftUI5StateV12wrappedValueACyxGx_tcfC` (init(wrappedValue:)) | `0x1009740d8` | 333 |
| `0x100b1c048` | `_$s7SwiftUI5StateV12wrappedValuexvg` (getter) | `0x1009740e4` | 1632 |
| `0x100b1c050` | `_$s7SwiftUI5StateV12wrappedValuexvs` (setter) | `0x1009740f0` | 909 |
| `0x100b1c058` | `_$s7SwiftUI5StateV14projectedValueAA7BindingVyxGvg` | `0x1009740fc` | 57 |
| `0x100b1c060` | `_$s7SwiftUI5StateVMa` | `0x100974108` | **1**（站点 `0x1000aab3c`，落在 `EbookReaderView` completer `0x1000aa800` 内） |
| `0x100b1c068` | `_$s7SwiftUI5StateVMn` | —（描述符符号，无桩） | — |

**`_$s7SwiftUI5StateV12wrappedValuexvM`（_modify 协程访问器）不存在**；`State` 的 `_modify` 也没有其它导出符号。

**(b) `State.Ma` 唯一调用点 `0x1000aab3c` = `EbookReaderView` completer 区**

`r394a_state.py` 的 BL 边扫描得 `State.Ma` 只有 1 个调用点；`0x1000aab3c` 落在补证22 记的 `EbookReaderView` completer `0x1000aa800` 内（同区 `0x1000aab04` 是补证22 §3.3 的 `StateTyperef` 锚点）。⇒ 唯一需要 `State<T>` 元数据的地方是该 completer（元数据懒初始化），**不是** modify 访问器。

**(c) 无内联 modify 协程：`swift_task_switch` 交叉为 0（收紧口径后）**

- 909 个 `State.wrappedValue.setter` 调用点落在 **384 个函数**里。
- 全镜像 `swift_task_switch`（`0x100977114`）出现在 **1510** 处代码行，覆盖 1510 个函数（`b`→tail 也算）。
- 交集（既调 setter 又含 `swift_task_switch`）= **10 个函数**，逐个看函数体尺寸即可判定它们**不是**协程访问器 ramp：

```
0x1003970a4 size 0x964   0x100163444 0x320   0x100162b68 0x3b8   0x1002dad68 0xd4
0x10005f1cc 0x3b8        0x1002b8ecc 0xd0    0x1001538d0 0x6e8   0x100046510 0x558
0x100302194 0x2e8        0x10035c9f8 0x4fc
```
`0x1003970a4` 头 8 条指令（`orr x29,x29,#0x1000000000000000` = swiftasync 帧标记；随后 `sub sp,sp,#0xb0` + 6 组 `stp`）⇒ 它们是**完整 async 函数体**，不是「`stp`+`b swift_task_switch`」的 ramp（对照任务书：ramp 形态如 `0x1002b8ff4`）。而协程访问器（`_modify`）必然以 ramp + `swift_task_switch` 的形式出现（任务书 272 条：帧槽 4 字 + GOT `swift_coroFrameAlloc` `0x100b1da18`）。**这 10 个里一个也不是 ramp ⇒ 无内联 `State._modify`。**

**(d) 「`swift_beginAccess` Modify 后写 State」模式：不存在于 State 本体，存在于 State 里取出的类 ivar**

384 个 setter 调用函数里同时含 `bl 0x100976cf4` 的只有 **11** 个；逐个列其 beginAccess 的指针操作数与 flags：

| fn | 站点 | 指针操作数 | flags | 前 3 条关键指令 |
| --- | --- | --- | --- | --- |
| `0x10014bb34` | `0x10014c874` | `x20`（类实例） | `0x21` | `mov x0, x20` |
| `0x100150fbc` | `0x100152020` | `x27+0x28` | `0x1` | `add x0,x27,#0x28` |
| `0x100150fbc` | `0x1001520f0` | 全局 `0x100b75278` | `0x21` | `adrp x20,0x100b75000; add x20,x20,#0x278` |
| `0x100150fbc` | `0x100152290` | `x27+0x20` | `0x21` | `add x0,x27,#0x20` |
| `0x10015269c` | `0x1001529c4` | `x20` | `0x21` | `mov x0,x20` |
| `0x10029b7b4` | `0x10029bcc0` | `x24+0x80` | `0x0` | `add x0,x24,#0x80` |
| `0x1003609e8` | `0x100360da4` | `x20+0x18` | `0x1` | `add x0,x20,#0x18; ldr x25,[x20,#0x18]; str x24,[x20,#0x18]` |
| `0x100368054` | `0x100368258` | `x20+0x18` | `0x0` | 紧随 `bl 0x1009740e4`(getter) |
| `0x10037fca4` | `0x10037fd28` | `x20+0x18` | `0x1` | 紧随 `bl 0x1009740e4` |
| `0x10038889c` | `0x100388bec` | `x21+0x18` | `0x20` | 紧随 `bl 0x1009740e4` |
| `0x1003970a4` | `0x1003975c0` | `x20+0x18` | `0x0` | 紧随 `bl 0x1009740e4`，`ldr x20,[x22,#0x268]` |
| `0x100397ae0` | `0x100397dcc` | `x20+0x18` | `0x1` | `add x0,x20,#0x18` |

四次 `bl 0x1009740e4 → add x0,xR,#0x18 → bl swift_beginAccess` 的序列说明：**先 `State.wrappedValue.getter` 取出一个类引用，再对该类实例的 `+0x18` 做独占性检查后写**（`0x100360da8: ldr x25,[x20,#0x18]; str x24,[x20,#0x18]` 是「读旧值-写新值」的 off-by-old 模式）。`State<T>` 本体布局是 `{_value@0, _location@alignUp(sizeof T,8)}`（任务书 266 条），`State._value` 在偏移 **0**；上表**没有任何一站的指针是 `xR+0`**⇒ 这些 `beginAccess` 都不是 `State._value` 的独占访问。

**(e) 结论**

1. `State._modify` 作为**独立符号**不存在于本镜像导入表（GOT/stubmap 6 条全列，无 `xvM`）——**闭合（负）**。
2. 作为**内联协程**也不存在：setter 调用函数与 `swift_task_switch` 的交集 10 个全为完整 async 函数，无 ramp+`coroFrameAlloc` 形态——**闭合（负）**。
3. 作为**「beginAccess(Modify) 夹写 state」**模式也不存在：11 个交叉函数的 12 个站点，指针全是类实例 ivar（`+0x18/+0x20/+0x28/+0x80`）或全局槽，无 `+0`——**闭合（负）**。
4. 语义等价形态 = **getter → 值/数组变体 → setter** 两段式，实例：书签新建 `0x100036d50`（`0x100036e20/0x100036e94 State.getter` → `0x100036f64 UUID()` → `0x1000370b4/0x1000371d0 State.setter`）、书签删除 `0x100054598`（`0x1000546dc getter` → `0x100054788 UUID.==` → `0x100054918 setter`）。任务书 272 条的「协程访问器」结论针对的是**其它属性**的 `_modify`（GOT 确有 3 个 `vM` 桩），不适用于 `State`。

### 3.4 U-22-A：`Environment<DismissAction>` / `Environment<ScenePhase>` 的 size（未证实，但把「布局来源」与静态判据彻底钉死）

**(a) 字段定位（更正点名称的一处口径）**

`r377_tbl.py 1009d7d74`（`EbookReaderView`，70 字段，FD `0x100aa3018`）：

```
  9 f=2 _dismiss     @Environment  <sym02:_$s7SwiftUI11EnvironmentVMn>y<sym02:_$s7SwiftUI13DismissActionVMn>G
 10 f=2 _scenePhase  @Environment  <sym02:_$s7SwiftUI11EnvironmentVMn>y<sym02:_$s7SwiftUI10ScenePhaseOMn>G
```
⇒ 全字段表**下标 #9 / #10**（0-based）；「#0/#1」只是这两个 `@Environment` 内部的相对序号。

**(b) completer `0x1000aa800`（区间 `0x1000aa800..0x1000aab04`）的两个压栈槽来源**

`r387c_fov.py trace` 的槽表：

```
 9 ('vwt40', ('md', ('MaOver', None, '_$s7SwiftUI11EnvironmentV7ContentOMa', ('got', 4306611280=0x100b1ac50, '_$s7SwiftUI13DismissActionVMa'))))
10 ('vwt40', ('md', ('MaOver', None, '_$s7SwiftUI11EnvironmentV7ContentOMa', ('got', 4306610624=0x100b1a9c0, '_$s7SwiftUI10ScenePhaseOMa'))))
```

对应指令（`r326_dump.py 0x1000aa860 0x1000aa910`）：

```
; —— 槽 #9 _dismiss ——
1000aa894: adrp x1, 0x100b70000
1000aa898: add  x1, x1, #0xf90     ; x1 = 0x100b70f90  ← 泛型元数据 cache 槽
1000aa89c: adrp x2, 0x100b1a000
1000aa8a0: ldr  x2, [x2, #0xc50]   ; x2 = GOT 0x100b1ac50 = _$s7SwiftUI13DismissActionVMa
1000aa8a4: adrp x3, 0x100b1a000
1000aa8a8: ldr  x3, [x3, #0xa98]   ; x3 = GOT 0x100b1aa98 = _$s7SwiftUI11EnvironmentV7ContentOMa
1000aa8ac: mov  w0, #0x13f         ; w0 = 319
1000aa8b0: bl   0x100077fe4        ; 缓存式泛型元数据 helper（x1=cache 槽, x2=泛型的实参 Ma, x3=被泛型化的 Ma）
1000aa8b4: cmp  x1, #0x3f
1000aa8b8: b.hi 0x1000aaae8        ; 元数据不可用（> 0x3f）→ 走慢路径
1000aa8bc: ldur x8, [x0, #-0x8]    ; x8 = metadata[-8] = VWT
1000aa8c0: add  x8, x8, #0x40      ; x8 = VWT+0x40 = 该类型 TypeLayout 记录的 **地址**（不是 size 值）
1000aa8c4: str  x8, [sp, #0x48]    ; 槽 #9 ← TypeLayout*

; —— 槽 #10 _scenePhase ——
1000aa8c8: adrp x1, 0x100b6e000
1000aa8cc: add  x1, x1, #0x7d0     ; x1 = 0x100b6e7d0  ← 另一个泛型元数据 cache 槽
1000aa8d0: adrp x2, 0x100b1a000
1000aa8d4: ldr  x2, [x2, #0x9c0]   ; x2 = GOT 0x100b1a9c0 = _$s7SwiftUI10ScenePhaseOMa
1000aa8d8: adrp x3, 0x100b1a000
1000aa8dc: ldr  x3, [x3, #0xa98]   ; x3 = GOT 0x100b1aa98 = _$s7SwiftUI11EnvironmentV7ContentOMa
1000aa8e0: mov  w0, #0x13f
1000aa8e4: bl   0x100077fe4
1000aa8e8: cmp  x1, #0x3f
1000aa8ec: b.hi 0x1000aaae8
1000aa8f0: ldur x8, [x0, #-0x8]    ; VWT
1000aa8f4: add  x8, x8, #0x40      ; TypeLayout*
1000aa8f8: adrp x9, 0x10097b000
1000aa8fc: add  x9, x9, #0xa78     ; x9 = 0x10097ba78（同槽第二字，类型名/typeref 记录）
1000aa900: stp  x8, x9, [sp, #0x50]; 槽 #10 ← {TypeLayout*, 0x10097ba78}
```

**要点**：
1. 两个槽里放的是 **TypeLayout 记录指针**（`VWT+0x40` 的地址，记录 = `{size u64, stride u64, flags u32, xi u32}`，见任务书 262 条），不是 size 数值。
2. 该指针来自 **运行时**：`_$s7SwiftUI11EnvironmentV7ContentOMa`（GOT `0x100b1aa98`）按实参 `DismissAction`（`0x100b1ac50`）/ `ScenePhase`（`0x100b1a9c0`）实例化后的 metadata 的 `md[-8]`（VWT）。
3. 这两个泛型实例的 **nominal 描述符**（`_$s7SwiftUI11EnvironmentV7ContentOMn` @GOT `0x100b1aaa0`、`_$s7SwiftUI13DismissActionVMn` @`0x100b1ac58`、`_$s7SwiftUI10ScenePhaseOMn` @`0x100b1a9c8`）**全部是 import 符号**（`r358_binds.json` 实测），`TargetTypeContextDescriptor` 与 VWT 都在 SwiftUI dylib 里 ⇒ **本镜像内没有任何可读的 size/stride 字节**。

**(c) 静态能否得 size：不能（未证实），并给出钉在二进制上的判据**

- 静态路径已穷尽：① 无静态 TypeLayout 记录（上面的指针是运行时算出来的）；② 无静态 VWT（dylib 内）；③ 108 个 FOV 锚点已被补证22 §3.3 证明对 `env ∈ {8,9,16,17,24}` **完全无分辨力**（按 FOV 索引取值、只做单侧 `ext ≤ size_i` 比较）。
- 因此 `Environment<Value>.Content` 的 9 B 假设仍是**未验证参数**，`EbookReaderView` 的 size（0xAB0 / 0xAB8 / 0xAC0）随之悬空。

**判据（二选一，都能一次定死）**

1. **设备侧 lldb（不需要 Swift 表达式，直接钉在二进制上）**：断在 `0x1000aa8c4`（槽 #9 写入点）与 `0x1000aa900`（#10）。
   ```
   (lldb) br set -a 0x1000aa8c4
   (lldb) c
   (lldb) register read x8            ; = VWT+0x40 = TypeLayout*
   (lldb) memory read -fx -s8 -c4 $x8 ; {size, stride, flags, xi}
   ```
   `size` 就是 `Environment<DismissAction>.Content` 的真实尺寸（同样方法对 `0x1000aa8f4` 取 `ScenePhase` 的）。拿到后只需改 `r387c_fov.py` 的 `PARAMS['env_dismiss'] / ['env_scene']` 重跑，看模拟 size 是否变成真值。
2. **Xcode 侧**：`MemoryLayout<Environment<DismissAction>>.size/.stride`、`MemoryLayout<Environment<ScenePhase>>.size`（或读 `SwiftUI.swiftinterface` 里 `@frozen public enum Environment<Value>.Content { case key(KeyPath<EnvironmentValues, Value>); case value(Value) }` 与 `@frozen public struct DismissAction` 的存储属性）。

## 四、更正（对旧报告的修正）

| # | 旧报告/旧说法 | 本轮实测 | 依据 |
| --- | --- | --- | --- |
| C-1 | 补证21 §五 w2 桶：`#0x5 1`（并据此讨论「`0x5` 语义不明」） | **不存在 w2=0x5 的 beginAccess 站**。那个 `mov w2,#0x5` 在 `0x10081e568`，与 `0x10081e580 bl 0x100976cf4` 之间隔着 `b 0x10081eaf0`（去调 `0x10082f574`），且 `0x10081e578 mov x2,#0x0` 已把 flags 置 0 | `r394a_baccess.py` 全量 8567 站 + `r326_dump.py 0x10081e540 0x10081e5a0`（§3.2b） |
| C-2 | 补证22 §五 U-22-C：「`0x5` 属 Modify+未定义位，疑为运行期变量算出」 | 该站 **flags = 0x0（Read）**；`0x5` 从来不是 flags | 同上 |
| C-3 | 补证22 §3.4c 的 w2 桶（`-B3` 窗口）：`0x1=2937 / 0x21=1375 / 0x20=94`，并称「其余站点 w2 由更远处 mov/参数传入，未计入」 | 完整桶（12 条回溯）：**0x0(Read)=4152 / 0x1=2937 / 0x21=1379 / 0x20=94 / reg=3 / none=2**；`-B3` 窗口把最大桶 `Read=0x0`（通常写成 `mov x2,#0x0` 而非 `mov w2,#…`）整体漏掉了，`0x21` 也差 4 个 | `r394a_baccess.py`（§3.2a） |
| C-4 | 补证22 §五 U-22-D 的下一步建议：「以 metadata accessor（由 completer `0x10002b3f8` 交叉引用回溯）为锚」 | **completer `0x10002b3f8` 在镜像内零引用**（`r371_who.py 0x10002b3f8` → 数据槽 0）；正确锚点是 desc `0x1009d7830` → `0x10002aac4`（Ma）→ 23 个 bl 调用点 | §3.1a/b + `r371_who.py` |
| C-5 | 点名称「字段 #0 `_dismiss`、#1 `_scenePhase`」 | 在 `EbookReaderView` 的 70 字段表里它们是 **#9 `_dismiss` / #10 `_scenePhase`**（0-based 全表序）；点名称里的「#0 / #1」只是这两个 `@Environment` 字段之间的相对序号 | `r377_tbl.py 1009d7d74`（§3.4a） |
| C-6 | 任务书「`SwiftUI.State<T>` 方法：init / getter / setter / projectedValue」 | 补全为 6 条（含 `Ma` `0x100974108`、`Mn` `0x100b1c068`）；并把 4 个桩的 bl 站点数补齐（333 / 1632 / 909 / 57） | §3.3a |

## 五、未证实 / 待验证

| 编号 | 项 | 现状 | 下一步（可执行） |
| --- | --- | --- | --- |
| **U-23-A** | 书签跳转（`onBookmark` / `0x10008e658` 的 open 分支）是否与 **TOC 目录跳转**共用同一 goto 实现 | **未证实**。已闭合的部分：`EbookBookmark` 23 个 Ma 调用点无一落在 TOC/catalog 路径；TOC 侧类型 `EbookCatalogEntry`(desc `0x1009d7d58`)、`EbookNavigationItem`(`0x1009d763c`)、`EbookSection`(`0x1009d7658`) 与 `EbookBookmark` 无共享字段。未做：`EbookLocation.section/fraction` → 章节定位的消费点 | 以 `EbookLocation` 静态元数据 `md=0x100b1e7f8`（VWT `0x100b1e790`，FOV 向量 `0x100b1e808`）的 FOV 常量为特征，扫 `ldr x?,[x?,#0x10]` + `ldr d?,[x?,#0x18]` 的成对读点，归到函数后与 TOC 的 `EbookCatalogEntry` 消费点求交 |
| **U-23-B** | `Environment<DismissAction>.Content` / `Environment<ScenePhase>.Content` 的真实 size/stride | **未证实**（静态不可得，已证）；本轮把布局来源钉到 `0x1000aa8b0` / `0x1000aa8e4` 两个 `bl 0x100077fe4` + `VWT+0x40` | lldb 断 `0x1000aa8c4`（#9）/ `0x1000aa900`（#10），`register read x8` + `memory read -fx -s8 -c4 $x8` 直接读 TypeLayout 的 {size,stride,flags,xi}；或 Xcode `MemoryLayout<Environment<DismissAction>>.size` |
| **U-23-C** | `0x100077fe4`（本轮称「缓存式泛型元数据 helper」）的确切原型 | **未证实**（只读了头 12 条：`ldr x0,[x1]; cbz → mov w0,#0xff; blr x2`） | 反汇编 `0x100077fe4..0x1000780xx` 全段，定型 `(ctx,u32 key,cache*,Ma_Arg,Ma_Outer) -> (metadata, tag)`；与任务书 377 条 `0x100026200`（witness table 版）对照 |

## 六、脚本清单（本轮新增，前缀 `r394a_`）

| 脚本 | 作用 | 用法 |
| --- | --- | --- |
| `/tmp/txtr/r394a_fns.py` | 函数画像：折叠数据引用（打出可打印串/描述符地址）+ 区间内 `bl` 桩名，用于快速归类（本轮用来给 23 个 Ma 调用者定性） | `python3 r394a_fns.py 0x1000172b4 0x100017580 …` |
| `/tmp/txtr/r394a_baccess.py` | 全镜像 `bl 0x100976cf4` 站点 flags（w2）桶统计 + 异常桶站点清单（12 条指令回溯取最后一次 w2 写） | `python3 r394a_baccess.py`（约 40 s） |
| `/tmp/txtr/r394a_state.py` | `SwiftUI.State` 导入符号全量（binds+stubmap）、5 个桩的 bl 站点数、setter 调用函数与 `swift_task_switch`/`swift_beginAccess` 的交叉 | `python3 r394a_state.py`（约 60 s） |
| （一次性内联脚本，见 §3.1f / §3.3d） | ① `r383c_relref.py` 结果 → FieldRecord 名字槽 → FieldDescriptor → 父 desc 的三角形反解；② 11 个交叉函数的 beginAccess 指针操作数/flag 列表 | 已并入上文表格，无需复跑 |

复用的既有工具：`r371_who.py`、`r383c_relref.py`、`r369_callgraph.py callers`、`r326_dump.py`、`r377_tbl.py`、`r387c_fov.py trace`、`r358_binds.json`、`r368_stubmap.json`、`r176_fstarts.json`、`full.asm`。未使用禁用工具（r261 / r197_dump2 / r214_fast / r251_typeref）。
