# TOC 目录跳转专项 · 补证25（第 408 轮 A 支）

> 承接 `TOC目录跳转专项-补证24.md` §二.2 U-23-A / §四 未证实三条。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344，漏 `ret` 0xd65f03c0）；函数边界**只用** `/tmp/txtr/r176_fstarts.json`（30460 条）；符号用 `r368_stubmap.json` / `r358_binds.json` / `r171_fixups.pkl`。
> 本轮只做点名 3 条：① U-23-A 余下缺口「`onBookmark` 闭包本体」（静态定位 `EPUBMarksLibraryView` 的 memberwise 构造点/注入点 → 追闭包本体 → 判定是否与 TOC 共用 goto）；② `EPUBMarksLibraryView` 13 字段表复核 + 同批回调注入点模式对照；③ U-23-B 一行判定。
> 不涉 EPUB/TXT 分页 / 卷曲 / 设置应用链 / 进度写入 / 返回书架 / PDF / 阅读位置恢复 / 签名 / 安装 / 设备操作（未联网）。

## 一、结论汇总表

| # | 点名项 | 结论 | 闭合度 |
| --- | --- | --- | --- |
| 1 | **U-23-A 余下缺口：「`onBookmark` 闭包本体」+「书签跳转与 TOC 是否共用 goto」** | **闭合（两段全通）**。① `EPUBMarksLibraryView` 的 **memberwise 构造点** = `0x1000490c4`（= `fullScreenCover(isPresented:$showMarks, …)` 的 **content 闭包**，0x870 B）**内联展开**；三个回调闭包在此**同批装配并直接落槽**：`0x10004988c stp x11,x9,[x8]`（`ldrsw x8,[x22,#0x20]`=FOV[4] → **字段 #4 `onBookmark`**）= `{invoke 0x1000ad434, ctx=box@0x100b20a28}`；`0x1000498a4`（FOV[5]）= `{0x1000ad448, box@0x100b20a50}`；`0x1000498b8`（FOV[6]）= `{0x1000adeec, box@0x100b20a78}`。② **`onBookmark` 闭包本体** = `0x100049934..0x100049a6c`（0x138 B）：`_showMarks`(FOV 19) ← false → 取 `EbookBookmark.location`(FOV 1) → 造 `EbookSearchTarget? = nil` → **`0x100049a3c bl 0x100043d44`**（统一跳转例程，入参 `(&EbookLocation, &nil, w2=0)`）→ `0x100049a50 bl 0x10003b9b8`（关 5 个面板）。③ **TOC 条目点击**：`EbookContentsPanel` body `0x10003f3c0` → 行闭包 `0x1000b1e9c` → `0x1000539b0` 在 `0x100054118 stp x8,x20,[x22,#0x108]` 写入 `ReaderCatalogItemRow.onSelect={0x1000b2928, ctx}` → **`0x100054218`**：写 `_selectedCatalogID`(FOV 13)=`entry.id`、由 `entry.section/fragment/pdfPoint` 组 `EbookLocation` → **`0x100054338 bl 0x100043d44`** → `0x10005434c bl 0x10003b9b8`。⇒ **判定 =「共用」**：两条链在**同一台 `0x100043d44`**（+ 同一收尾 `0x10003b9b8`）汇合，差别只在 TOC 多写一个 `_selectedCatalogID`、且 TOC 的 `fraction=0 / chapterFraction=nil`，书签用它落盘的完整 `EbookLocation` | **闭合** |
| 2 | **`EPUBMarksLibraryView` 13 字段表复核（desc 名 / 字段名 / 类型）+ 同批回调注入点对照** | **闭合（13/13 复核一致，字段无错）**：desc `0x1009d7de8` "EPUBMarksLibraryView"（struct，kind 0x51，NumFields=13，FOVOff=2，FD `0x100aa33e4`，RecSize 12，md `0x100b6fa50`）；13 字段名/类型逐条列于 §2.6（#0 book / #1 root / #2 publication / #3 settings / #4 onBookmark / #5 onDeleteBookmark / #6 onAnnotation / #7 _dismiss / #8 _tab / #9 _bookmarks / #10 _annotations / #11 _pendingNote / #12 _error）。**注入点模式对照**：同一 host body `0x1000490c4` 内三枚闭包**全部用「动态 FOV 槽 (`ldrsw [md+0x10+4i]`) + `stp {fn,ctx}`」** 落槽（#4/#5/#6），`_dismiss`(#7) 用 `swift_getKeyPath + storeEnumTagMultiPayload`，5 个 `@State`(#8..#12) 用 `State.init(wrappedValue:)`；对照 TOC 行回调（`ReaderCatalogItemRow.onSelect`）= **另一台 host `0x1000539b0`** 里用**常量偏移 `[x22,#0x108]`**（该结构非泛型、布局固定）写 `{0x1000b2928, ctx}`，**不在** `0x1000490c4` 内；两台 host 的闭包 ctx 都是「EbookReaderView 值拷贝盒」（`swift_allocObject` + `EbookReaderView.Ma` 作 VWT 参数） | **闭合** |
| 3 | **U-23-B** `Environment<DismissAction>.Content` / `<ScenePhase>.Content` 的 size/stride | **一行判定：静态不可得属 lldb 域，不深挖**——`EPUBMarksLibraryView._dismiss`(#7) 同样只能读到「动态 FOV 槽 + 8 B/9 B 实参」级别的间接证据（§2.7 末），`Environment<DismissAction>.Content` 的 `…Mn`/VWT 仍是 import 符号（补证22/23 已定），断 `0x1000aa8c4`/`0x1000aa900` 读 `$x8` 的 TypeLayout 即可 | **未证实（lldb 域）** |

## 二、逐条证据

### 2.1 定位 `EPUBMarksLibraryView` 的 memberwise 构造点：`0x1000490c4`（闭合）

**(a) 入口锚点：`EPUBMarksLibraryView.Ma` 的 32 个 `bl` 调用点里唯一的「宿主域」站点**

`r369_callgraph.py callers 0x1000ab698`（`0x1000ab698` = `EPUBMarksLibraryView.Ma`，补证24 §2.2a）：

```
callers of 0x1000ab698: 32
   0x1000491e0  in fn 0x1000490c4      ← 唯一落在 EbookReaderView 域（0x10004xxxx）
   0x10008c988  in fn 0x10008c94c      ┐
   0x10008ce78  in fn 0x10008cab8      │
   …（28 站点）…                        ├ 书签 UI 域 0x10008c9xx..0x100091xxx（EPUBMarksLibraryView 自身 body/子视图）
   0x1000912cc  in fn 0x100090fb4      ┘
   0x1000c03ec  in fn 0x1000c03c8      ┐
   …（10 站点）…                        ├ 0x1000c0xxx 闭包/partial-apply thunk 区（0x1000c13a0 等）
   0x1000c1a8c  in fn 0x1000c1a64      ┘
```

`0x1000490c4` 的身份（承 设置应用链专项-补证27 §三.3 line245/247）：`0x100045968` 修饰符链里 `fullScreenCover(isPresented:$showMarks, onDismiss:0x100048f18, content: thunk 0x1000ad3b0 → 0x1000490c4)`，即 **`EPUBMarksLibraryView` 封面的 content 闭包**。`r402a_fb.py`：`0x1000490c4..0x100049934`（size 0x870，540 条指令）。

**(b) 函数内读 `EPUBMarksLibraryView` 元数据（x22 = md，逐字段取 FOV 槽）**

```
100049158: mov x0, #0x0
10004915c: bl   0x1000a1a40        ; EbookReaderView.Ma（self = 闭包捕获的 EbookReaderView 拷贝）
1000491dc: mov x0, #0x0
1000491e0: bl   0x1000ab698        ; EPUBMarksLibraryView.Ma   ← 本站点
1000491e4: ldur x8, [x0, #-0x8]    ; VWT
1000491e8: stp  x0, x8, [x19, #0x70]
…
100049448: ldr  x22, [x19, #0x70]  ; x22 = EPUBMarksLibraryView md（之后全程 [x22,#off] 取字段偏移）
10004944c: ldrsw x8, [x22, #0x14]  ; FOV[1]  = root: URL        （+0x14 → idx (0x14-0x10)/4 = 1）
…
100049698: ldrsw x20, [x22, #0x2c] ; FOV[7]  = _dismiss
1000496d0: ldrsw x8,  [x22, #0x38] ; FOV[10] = _annotations
100049744: ldrsw x20, [x22, #0x3c] ; FOV[11] = _pendingNote
1000497b8: ldrsw x8,  [x22, #0x40] ; FOV[12] = _error
100049804: ldrsw x8,  [x22, #0x18] ; FOV[2]  = publication
100049834: ldrsw x8,  [x22, #0x1c] ; FOV[3]  = settings
100049878: ldrsw x8,  [x22, #0x20] ; FOV[4]  = onBookmark        ★
100049890: ldrsw x8,  [x22, #0x24] ; FOV[5]  = onDeleteBookmark  ★
1000498a8: ldrsw x8,  [x22, #0x28] ; FOV[6]  = onAnnotation      ★
1000498bc: ldrsw x8,  [x22, #0x30] ; FOV[8]  = _tab
1000498d0: ldrsw x8,  [x22, #0x34] ; FOV[9]  = _bookmarks
```

⇒ **memberwise init 被内联在此函数内**（没有独立的 `EPUBMarksLibraryView.init(...)` 被调：全镜像无对 0x1000ab698 以外该类型域的新构造站点；32 个 Ma 调用点全部归位如上）。字段下标 1..12 全部从 `md` 的 FOV 槽动态读出，落在 13 字段表内（§2.6）——这就是「运行期偏移」而非静态偏移的原因：`md`（`0x100b6fa50`）在文件里 13 个 FOV 槽**全 0**（§2.6）。

**(c) 三枚闭包盒（`swift_allocObject`）+ 三枚回调落槽（★ 主证）**

闭包捕获体 = **EbookReaderView 值拷贝**：每枚盒用 `swift_allocObject(元数据 0x100b20a28 / 0x100b20a50 / 0x100b20a78, size=align+sizeof(EbookReaderView))`，先 `bl 0x100029670`（= 泛型 `initializeWithCopy`：`ldr x8,[md-8]; ldr x8,[x8,#0x10]; blr x8`）拷到临时，再 `bl 0x10002962c`（= `initializeWithTake`：`ldr x8,[md-8]; ldr x8,[x8,#0x20]`）落进盒内；两次调用的 `x2` 都是 `0x1000a1a40`（`EbookReaderView.Ma`）。

```
1000495c4: adrp x0, 0x100b20000 ; add x0, x0, #0xa28   ; 闭包盒 #1 堆元数据
1000495d8: bl   0x100976ca0                             ; _swift_allocObject → box1
1000495dc: str  x0, [x19, #0x38]                        ; 记 box1
1000495e0: add  x1, x0, x20                             ; x1 = box + alignUp(0x10, align)
1000495e4: mov  x0, x23                                 ; x0 = 临时拷贝（EbookReaderView 值）
1000495e8: mov  x2, x26                                 ; x2 = 0x1000a1a40 = EbookReaderView.Ma
1000495ec: bl   0x10002962c                             ; initializeWithTake(box+off, tmp, md)
…（同型：0x100049614 盒 #2（0x100b20a50）、0x100049658 盒 #3（0x100b20a78，捕获区 +0xa0 起））…

100049878: ldrsw x8, [x22, #0x20]      ; FOV[4] = onBookmark
10004987c: add  x8, x21, x8            ; &self.onBookmark
100049880: adrp x9, 0x1000ad000
100049884: add  x11, x9, #0x434        ; x11 = 0x1000ad434（闭包 invoke）
100049888: ldr  x9, [x19, #0x38]       ; x9 = box1（闭包 ctx）
10004988c: stp  x11, x9, [x8]          ; onBookmark = {0x1000ad434, box1}   ★
100049890: ldrsw x8, [x22, #0x24]      ; FOV[5] = onDeleteBookmark
100049894: add  x8, x21, x8
100049898: adrp x9, 0x1000ad000
10004989c: add  x11, x9, #0x448        ; 0x1000ad448
1000498a0: ldr  x9, [x19, #0x30]       ; box2
1000498a4: stp  x11, x9, [x8]          ; onDeleteBookmark = {0x1000ad448, box2}
1000498a8: ldrsw x8, [x22, #0x28]      ; FOV[6] = onAnnotation
1000498ac: add  x8, x21, x8
1000498b0: adrp x9, 0x1000ad000
1000498b4: add  x9, x9, #0xeec         ; 0x1000adeec
1000498b8: stp  x9, x24, [x8]          ; onAnnotation = {0x1000adeec, box3}
```

**(d) 其余 10 个字段的写入（同函数，按 med 槽）**

| 字段 | FOV 槽 | 写入点（指令） | 写入方式 | 证据 |
| --- | --- | --- | --- | --- |
| #4 `onBookmark` | `md+0x20` | `0x10004988c stp x11,x9,[x8]` | `{0x1000ad434, box1}` | §2.1c |
| #5 `onDeleteBookmark` | `md+0x24` | `0x1000498a4 stp x11,x9,[x8]` | `{0x1000ad448, box2}` | §2.1c |
| #6 `onAnnotation` | `md+0x28` | `0x1000498b8 stp x9,x24,[x8]` | `{0x1000adeec, box3}` | §2.1c |
| #7 `_dismiss` | `md+0x2c` | `0x100049698 ldrsw x20,[x22,#0x2c]` → `0x1000496a4 bl 0x100976e98`（`swift_getKeyPath`，键 `0x10097b918`）→ `0x1000496a8 str x0,[x21,x20]` → `0x1000496bc bl 0x1000260c8`（`0x100b77270` / `0x1009834f0`）→ `0x1000496cc bl 0x10097709c`（`storeEnumTagMultiPayload`，w2=0） | `@Environment(\.dismiss)` 的 keypath 构造（`Environment<DismissAction>` 初始态 = keypath 枚举 case 0） | `r408a_f_490c4.txt` 374-390 |
| #8 `_tab` | `md+0x30` | `0x1000498bc ldrsw x8,[x22,#0x30]` → `0x1000498c4 ldr w9,[x19,#0x1c]` → `0x1000498c8 strb w9,[x8]`; `0x1000498cc str xzr,[x8,#0x8]` | `State<ReaderMarkTab>(wrappedValue: 原 `_tab` 的 raw 首字节)`：`w9` 来源 `0x100049528 ldrb w8,[x19,#0x268]` ← `0x100049524 State.wrappedValue.getter`（读 self._tab）→ `0x10004952c str w8,[x19,#0x1c]` | 同上 460-520 |
| #9 `_bookmarks` | `md+0x34` | `0x1000498d0` → `0x1000498d8 ldr x9,[x19,#0x20]` → `0x1000498dc stp x9,xzr,[x8]` | 用 self.`_bookmarks`.wrappedValue（`0x1000494d8 bl State.wrappedValue.getter` + `0x1000494e4 swift_bridgeObjectRetain` → `[x19,#0x20]`）重新 `State.init(wrappedValue:)`（`0x1000494f0` 前的 `0x1000494ec bl 0x10002aa54`） | 同上 256-290 |
| #10 `_annotations` | `md+0x38` | `0x1000496d0 ldrsw x8,[x22,#0x38]` → `0x1000496e0 ldr x8,[x19,#0x970]→__swiftEmptyArrayStorage` → `0x100049714 bl 0x100028060` → `0x100049738 bl 0x1009740d8`（`State.init(wrappedValue:)`）→ `0x100049740 stp x8,x9,[x20]` | `State<[EPUBTextAnnotation]>(wrappedValue: [])`（空数组字面量 `__swiftEmptyArrayStorage`） | 同上 380-420 |
| #11 `_pendingNote` | `md+0x3c` | `0x100049744` → `0x10004974c bl 0x1000a08e8`（Ma）→ VWT`+0x38`=`storeEnumTagSinglePayload`：`0x100049760..6c` (`x0=buf,w1=1,w2=1`) → `0x1000497a4 bl 0x1009740d8` | `State<EPUBNoteRequest?>(wrappedValue: nil)` | 同上 440-470 |
| #12 `_error` | `md+0x40` | `0x1000497b8` → `0x1000497c0 stp xzr,xzr,[x19,#0x90]` → `0x1000497e4 bl 0x1009740d8` → `0x1000497fc str q0,[x20]` / `0x100049800 str x8,[x20,#0x10]` | `State<String?>(wrappedValue: nil)`（零值缓冲） | 同上 470-500 |
| #2 `publication` | `md+0x18` | `0x100049804` → 32 B `stp` 块拷贝（`[x29,#-0xd0]`→`[x8,#0x20]` 等，共 0x98 B：`0x10004980c..0x100049830`） | `publication: EbookPublication` 值拷贝（self 域 0xd0 起） | 同上 460-480 |
| #3 `settings` | `md+0x1c` | `0x100049834` → `0x10004983c..0x100049874`（0xa0 + 0x20 = 0xc0 B 拷贝，末 `strh w9,[x8,#0xc0]`） | `settings: ReaderSettings` 值拷贝（0xc2 B = 194，与任务书 275「ReaderSettings = 194 B」完全吻合） | 同上 480-500 |

> `#0 book` / `#1 root` 未见经 `[x22,#0x10]`/`[x22,#0x14]` 的独立槽读（`0x10004944c` 读 FOV[1]=root 用于 URL 运算）；两字段（Book 312 B / URL 24 B）是**整块 `stp/ldp` 拷贝**（未走 ldrsw 下标），与内联 init 的直接字段拷贝一致。

**(e) 宿主闭包被谁创生（闭合「注入点」的上一层）**

- `0x1000490c4` 无 `bl` 调用者：`r369_callgraph callers` = 0；它由 **thunk `0x1000ad3b0`**（`adrp x1,0x100049000; add x1,x1,#0xc4`）作为 `fullScreenCover(content:)` 的 content 闭包传入（设置应用链专项-补证27 line 245/193）。⇒ **`EPUBMarksLibraryView` 唯一构造点 = 这一次 fullScreenCover 展示**（`_showMarks` 置真时），`onBookmark/onDeleteBookmark/onAnnotation` 三枚回调由 **EbookReaderView 本人注入**，不是别的宿主。

### 2.2 `onBookmark` 闭包 invoke 链与本体（闭合）

**链**：`EPUBMarksLibraryView` 行「打开书签」按钮闭包 `0x10008edf0`（补证24 §2.2b：`DismissAction.callAsFunction()` + `ldrsw x8,[x24,#0x20]` → `ldp x9,x20,[x8]` → `blr x9`，即「读字段 #4 的厚闭包对并调用」，x20=ctx）**→** invoke `0x1000ad434`（0x14 B）**→** 重抽象/桥接 thunk `0x1000ae1f8`（0x4c B）**→** 本体 `0x100049934..0x100049a6c`（0x138 B）。

**(a) invoke `0x1000ad434`（0x14 B，`r408a_f_ad434.txt`）**

```
1000ad434: adrp x1, 0x1000a1000
1000ad438: add  x1, x1, #0xa40        ; x1 = 0x1000a1a40 = EbookReaderView.Ma
1000ad43c: adrp x2, 0x100049000
1000ad440: add  x2, x2, #0x934        ; x2 = 0x100049934   ← 本体
1000ad444: b    0x1000ae1f8           ; 重抽象 thunk
```

**(b) `0x1000ae1f8`（重抽象 thunk；x0 = 第 1 实参指针，x20 = 闭包上下文）**

```
1000ae208: str  x2, [sp, #0x8]        ; 存本体地址 0x100049934
1000ae20c: mov  x19, x0               ; x19 = bookmark 值指针（EbookBookmark 由 SwiftUI 以指针传给 (T)->() 闭包）
1000ae210: mov  x0, #0x0
1000ae214: blr  x1                    ; x1 = EbookReaderView.Ma → 返回 md
1000ae218: ldur x8, [x0, #-0x8]       ; VWT
1000ae21c: ldrb w8, [x8, #0x50]       ; VWT.Flags 低 8 位 = align（本型 = 8）
1000ae220: add  x9, x8, #0x10
1000ae224: bic  x8, x9, x8            ; alignUp(0x10, align)
1000ae228: add  x1, x20, x8           ; x1 = 闭包盒 ctx + alignUp(0x10,8) = 捕获值区（EbookReaderView 拷贝）
1000ae22c: mov  x0, x19               ; x0 = bookmark
1000ae230: ldr  x2, [sp, #0x8]
1000ae240: br   x2                    ; → 0x100049934（x20 保持 = ctx，作 swiftself 寄存器）
```

> 注：`0x1000ae228 add x1, x20, x8` 的「x20 入参」= Swift 闭包上下文寄存器约定；同一约定在 `0x10008edf0` 有独立互证（补证24：`ldp x9, x20, [x8]` 之后 `blr x9`，ctx 进 **x20**）。

**(c) 本体 `0x100049934..0x100049a6c`（全段 0x138 B，`r408a_f_49934.txt`）**

```
100049934: stp  x24, x23, [sp, #-0x40]!
100049938: stp  x22, x21, [sp, #0x10]
10004993c: stp  x20, x19, [sp, #0x20]
100049940: stp  x29, x30, [sp, #0x30]
100049944: add  x29, sp, #0x30
100049948: sub  sp, sp, #0x60
10004994c: mov  x19, x1                ; x19 = &捕获的 EbookReaderView 拷贝（闭包盒内）
100049950: mov  x24, x0                ; x24 = EbookBookmark 值指针
100049954: adrp x21, 0x100b6e000 ; add x21, x21, #0xf0   ; x21 = 0x100b6e0f0（类型缓存槽）
10004995c: adrp x22, 0x10097f000 ; add x22, x22, #0x530  ; x22 = 0x10097f530（typeref 串，= Optional<EbookSearchTarget>）
100049964: mov  x0, x21 ; mov x1, x22
10004996c: bl   0x1000260c8            ; swift_getTypeByMangledNameInContext2 包装 → x0 = Optional<EbookSearchTarget> md
100049970: ldur x8, [x0, #-0x8]        ; VWT
100049974: ldr  x9, [x8, #0x40]        ; VWT+0x40 = Size
100049978: add  x8, x9, #0xf ; and x8, x8, #~0xf
100049980: adrp x16, ... ; ldr x16, [x16, #0xf28] ; blr x16   ; __chkstk_darwin → 动态栈缓冲
10004998c: mov  x9, sp ; sub x23, x9, x8 ; mov sp, x23        ; x23 = 该缓冲（23 B 级）
100049998: mov  x0, #0x0
10004999c: bl   0x1000a1a40            ; EbookReaderView.Ma → md
1000499a0: ldrsw x8, [x0, #0x5c]       ; FOV[19] = _showMarks
1000499a4: add  x8, x19, x8            ; &捕获拷贝._showMarks
1000499a8: ldrb w9, [x8]               ; State 首字节（Bool 值）
1000499ac: ldr  x8, [x8, #0x8]         ; State._location（引用）
1000499b0: sturb w9, [x29, #-0x80]
1000499b4: stur x8, [x29, #-0x78]      ; 本地复制 State<Bool>（9/16 B 有效）
1000499b8: sturb wzr, [x29, #-0x81]    ; 新值 = false
1000499bc: adrp x0, 0x100b71000 ; add x0, x0, #0xf0     ; 0x100b710f0（State<Bool> 缓存槽）
1000499c4: adrp x1, 0x10097b000 ; add x1, x1, #0xe70     ; 0x10097be70（typeref）
1000499cc: bl   0x1000260c8            ; x0 = State<Bool> md
1000499d0: mov  x1, x0
1000499d4: sub  x0, x29, #0x81         ; x0 = &false（newValue）
1000499d8: sub  x20, x29, #0x80        ; x20 = &本地 State<Bool>（swiftself）
1000499dc: bl   0x1009740f0            ; State.wrappedValue.setter ⇒ _showMarks = false   ★（关掉书签面板）
1000499e0: mov  x0, #0x0
1000499e4: bl   0x10002aac4            ; EbookBookmark.Ma → md
1000499e8: ldrsw x8, [x0, #0x14]       ; FOV[1] = location（EbookBookmark 字段 #1）
1000499ec: add  x8, x24, x8            ; &bookmark.location
1000499f0: ldp  q0, q1, [x8, #0x20]
1000499f4: stp  q0, q1, [x29, #-0x60]
1000499f8: ldrb w9, [x8, #0x40]
1000499fc: sturb w9, [x29, #-0x40]
100049a00: ldp  q1, q0, [x8]
100049a04: stp  q1, q0, [x29, #-0x80]  ; 本地 EbookLocation 拷贝（0x41 B）
100049a08: bl   0x10010ee48            ; EbookSearchTarget.Ma（补证24 §2.1c 表中 12 B __TEXT Ma thunk）
100049a10: mov  x3, x0                 ; md
100049a14: ldur x8, [x0, #-0x8]        ; VWT
100049a18: ldr  x8, [x8, #0x38]        ; VWT+0x38 = storeEnumTagSinglePayload
100049a1c: mov  x0, x23 ; mov w1, #0x1 ; mov w2, #0x1
100049a28: blr  x8                     ; nil（Optional<EbookSearchTarget>.none）
100049a2c: sub  x0, x29, #0x80         ; x0 = &EbookLocation（拷贝）
100049a30: mov  x1, x23                ; x1 = &Optional<EbookSearchTarget>(nil)
100049a34: mov  w2, #0x0               ; w2 = 0
100049a38: mov  x20, x19               ; x20 = swiftself = 捕获的 EbookReaderView 拷贝
100049a3c: bl   0x100043d44            ; ★★ 统一跳转例程 goto(location, searchTarget=nil, 0)
100049a40: mov  x0, x23
100049a44: mov  x1, x21                ; 0x100b6e0f0
100049a48: mov  x2, x22                ; 0x10097f530
100049a4c: bl   0x100029a38            ; value witness destroy（释放 Optional 缓冲）
100049a50: bl   0x10003b9b8            ; ★ 关 5 个面板（_controlsVisible/_showSettings/_showDisplay/_showContents/_showBookmarks ← false）
100049a54: sub  sp, x29, #0x30
…（恢复寄存器 + ret）…
```

**本体语义（可直接实现）**

```swift
// 0x100049934  ——  EPUBMarksLibraryView.onBookmark 的注入实现（EbookReaderView 侧）
{ (bookmark: EbookBookmark) in
    self._showMarks = false                 // 0x1000499dc  State<Bool>.wrappedValue.setter
    self.goto(location: bookmark.location,  // 0x100049a3c  bl 0x100043d44
              searchTarget: nil,            //   x1 = &none（0x10010ee48 = EbookSearchTarget.Ma）
              flags: 0)                     //   w2 = 0 → 也会走 0x100043bfc 复位搜索返回态
    self.closeAllPanels()                   // 0x100049a50  bl 0x10003b9b8
}
```

**旁证**：`0x100049934` 体内**无**任何 `callAsyncJavaScript`/`WKWebView`/`URL`/`EPUBPageController`/`0x100079f68` 调用（`r408a_scan` 的 bl 清单 9 条全列于上）；真正的「跳转」= `0x100043d44`（§2.5）。

### 2.3 同批另外两枚回调闭包（`onDeleteBookmark` / `onAnnotation`）

| 字段 | invoke | 转接 | 本体 | 首条动作 | 备注 |
| --- | --- | --- | --- | --- | --- |
| #4 `onBookmark` | `0x1000ad434` | `0x1000ae1f8`（重抽象） | `0x100049934`（0x138） | `_showMarks=false` → `goto(bookmark.location, nil, 0)` → `closeAllPanels` | §2.2 |
| #5 `onDeleteBookmark` | `0x1000ad448` | 直接 `b 0x1000ad454`（0x14 B「重抽象」：`EbookReaderView.Ma` → `x1 = x20+alignUp(0x10,8)`，x2=`0x1000c66a4`） | `0x100054598..0x1000549a0`（0x408 B） | **不跳转**：`bl 0x10002aac4`（EbookBookmark.Ma）后走删除/落盘逻辑；尾随 `x2=0x1000c66a4`（`bl 0x1000b0134` = 比较器） | 删除线，不属 goto（本轮不展开，见 §四） |
| #6 `onAnnotation` | `0x1000adeec` | `0x1000c6188`（重抽象，x1=`0x1000a1a40`、x2=`0x100049dd8`） | `0x100049dd8..0x10004a158`（0x380 B） | 同型：`_showMarks=false` → 读 `EPUBTextAnnotation` 的锚点/位置 → `0x10004a11c bl 0x100043d44` → `0x100049eb8 bl 0x10003b9b8` | **同一 goto 例程**（同族第三枚，注入点相同） |

⇒ 三枚回调**同一注入点**（`0x1000490c4` 的 `stp` 三连，§2.1c）；其中 **2 枚（书签 / 批注）在动作后都走 `0x100043d44` + `0x10003b9b8`**（`onAnnotation` 由 `r408a_scan` 实测：`0x10004a11c bl 0x100043d44`、`0x100049eb8 bl 0x10003b9b8`）。

### 2.4 TOC 条目点击链（「TOC goto」的具体呼出者）—— `0x100054218`

**(a) 目录面板：`0x10003f3c0` = `EbookContentsPanel` body（0xa20 B）**

`r408a_scan.py 0x10003f3c0` 的字符串引用只有 1 条：`0x10003fce0 @0x1009b2b60 'EbookContentsPanel'`（`accessibilityIdentifier`，bl `0x100973dc0`）；函数调 `EbookReaderView.Ma`(0x10003f44c)，读 FOV[12]（`0x100053…` 见下：`0x10003f628 ldrsw [#0x40]` = `_catalog`）、`0x10003f668 bl 0x100030e08`（= 当前选中目录 id，补证4 §A.2 已定）、`0x10003f764 bl 0x100976ca0`（`swift_allocObject` 造行闭包盒）、`0x10003fbc8` 物化行闭包 fn **`0x1000b1e9c`**。⇒ 这就是 `EbookReaderView` 的「目录（EPUB TOC）面板」。

**(b) 行闭包：`0x1000b1e9c`（重抽象 thunk，0x60 B）→ 行构造器 `0x1000539b0`**

```
1000b1e9c: stp x22,x21,[sp,#-0x30]! … 
1000b1eb8: bl  0x1000a1a40              ; EbookReaderView.Ma → VWT
1000b1ebc: ldur x8,[x0,#-0x8] ; ldrb w9,[x8,#0x50]   ; align
1000b1ec8: bic x9,…                     ; x9 = alignUp(0x10, align)
1000b1ecc: ldr x8,[x8,#0x40]            ; sizeof(EbookReaderView)
1000b1ed0..1ed8: x8 = align8(x9 + size) ; 捕获 item 在盒内的偏移
1000b1edc: add x1, x20, x9              ; x1 = &self 拷贝
1000b1ee0: add x2, x20, x8              ; x2 = &EbookCatalogEntry 拷贝
1000b1ee8: mov x0, x19                  ; x0 = 第 1 实参
1000b1ef8: b   0x1000539b0              ; 行构造器
```

`0x1000539b0..0x100054218`（0x868 B，`r408a_f_539b0.txt`）：`bl 0x1000a1a40`(EbookReaderView.Ma)、读 FOV[19]/FOV[23]、`bl 0x10019cc70`（3×，字符串/小串处理）、`bl 0x100030e08`（当前目录 id）、`bl 0x100029670 / 0x10002962c`（拷贝 self）、`0x10005400c bl 0x100976ca0`（`swift_allocObject`，元数据 `0x100b20fa0`，size = 盒偏移 + 0x49）。

**(c) 行闭包的出口（★ 与书签汇合的两条边：写入与调用）**

```
100053fa4: bl   0x100030e08             ; 当前选中目录 id（Int?）
100053fa8: cmp  x26, x0                 ; x26 = entry.id
100053fac: cset w8, eq ; bic w8, w8, w1 ; isCurrent = (entry.id == currentID && 有值)
100053fb4: str  w8, [x19, #0x18]        ; → ReaderCatalogItemRow.isCurrent
…
10005400c: bl   0x100976ca0             ; 行闭包盒（0x100b20fa0）
100054010: mov  x20, x0                 ; x20 = 盒
100054014: add  x1, x0, x28             ; 盒内 self 拷贝
100054018: mov  x0, x26 ; mov x2, x24 ; bl 0x10002962c  ; initializeWithTake(EbookReaderView)
100054024: add  x8, x20, x23            ; 盒内 entry 槽
100054028: ldp  q0,q1,[x27,#0x20] ; stp q0,q1,[x8,#0x20]
100054030: ldur q0,[x27,#0x39] ; stur q0,[x8,#0x39]
100054038: ldp  q1,q0,[x27] ; stp q1,q0,[x8]            ; ★ 拷 0x49 B = EbookCatalogEntry（size 0x49）
…
100054108: mov  w8, #0x1 ; strb w8, [x22, #0x100]       ; showsNumber = true
100054110: adrp x8, 0x1000b2000
100054114: add  x8, x8, #0x928          ; x8 = 0x1000b2928（onSelect 闭包 invoke）
100054118: stp  x8, x20, [x22, #0x108]  ; ★ ReaderCatalogItemRow.onSelect(+0x108) = {0x1000b2928, 盒}
10005411c: add  x1, x19, #0x58 ; mov x0, x21 ; bl 0x10009a5cc
100054128: add  x0, x19, #0x1f0 ; add x1, x19, #0x58 ; bl 0x1000b2968   ; 行值转发/收敛
```

`onSelect` 落槽偏移 **`+0x108`** 与 `TOC目录跳转专项.md` §1（`0x1003b996c ldp x22,x19,[x23,#0x108]`；`0x1003b99b8 bl 0x10097412c` `Button.init(action:label:)`）完全吻合 ⇒ **UI 上的行点击 = 调 `0x1000b2928`（x20 = 盒）**。

**(d) `onSelect` invoke `0x1000b2928`（重抽象 thunk，0x40 B）→ 本体 `0x100054218`**

```
1000b2928: stp x29,x30,[sp,#-0x10]! ; mov x29, sp
1000b2930: mov x0, #0x0 ; bl 0x1000a1a40   ; EbookReaderView.Ma → VWT
1000b293c: ldrb w9, [x8, #0x50]           ; align
1000b2944: bic x9, x10, x9                ; x9 = alignUp(0x10, align)
1000b2948: ldr x8, [x8, #0x40]            ; sizeof(EbookReaderView)
1000b294c: add x8, x8, x9 ; add x8, x8, #7 ; and x8, x8, #~7
1000b2958: add x0, x20, x9                ; x0 = &self（EbookReaderView 拷贝）  → 0x100054218 的 x19
1000b295c: add x1, x20, x8                ; x1 = &EbookCatalogEntry 拷贝        → 0x100054218 的 x24
1000b2964: b   0x100054218
```

**(e) 本体 `0x100054218..0x100054368`（0x150 B，`r408a_f_54218.txt`）**

```
100054230: mov  x24, x1                  ; x24 = &EbookCatalogEntry（盒内拷贝）
100054234: mov  x19, x0                  ; x19 = &EbookReaderView 拷贝（self）
100054250: bl   0x1000260c8              ; Optional<EbookSearchTarget> md（同 §2.2：0x100b6e0f0/0x10097f530）
…
10005427c: ldr  x20, [x24]               ; x20 = entry.id（字段 #0，Int）
100054284: bl   0x1000a1a40              ; EbookReaderView.Ma
100054288: ldrsw x8, [x0, #0x44]         ; FOV[13] = _selectedCatalogID（+0x44 → (0x44-0x10)/4 = 13）
10005428c: add  x8, x19, x8              ; &self._selectedCatalogID
100054290: ldr  x9, [x8] ; ldrb w10,[x8,#0x8] ; ldr x8,[x8,#0x10]   ; 拷 State<Int> 到本地
1000542a8: stur x20, [x29, #-0x90]       ; 新值 = entry.id
1000542ac: sturb wzr, [x29, #-0x88]
1000542b0: adrp x0, 0x100b6f000 ; add x0, x0, #0x440    ; State<Int> 缓存槽
1000542b8: adrp x1, 0x10097c000 ; add x1, x1, #0x4b8    ; typeref
1000542c0: bl   0x1000260c8
1000542d0: bl   0x1009740f0              ; ★ State.wrappedValue.setter ⇒ _selectedCatalogID = entry.id
--- 组 EbookLocation（栈 [-0x80..-0x3f]）---
1000542d4: ldr  x8, [x24, #0x18]         ; entry.section（EbookCatalogEntry #2 @0x18）
1000542d8: ldrb w9, [x24, #0x48]         ; entry.pdfPoint 的 Optional tag（@0x48）
1000542dc: mov  w10, #0x1
1000542e0: sturb w10, [x29, #-0x90]      ; 第二实参缓冲（Optional<EbookSearchTarget>）tag 字节 = 1
1000542e4: sturb w9, [x29, #-0x38]       ; 另一 Optional tag（栈槽复用，见 §四 U-25-E）
1000542e8: stp  xzr, xzr, [x29, #-0x78]  ; loc.fraction = 0.0 ; loc.chapterFraction payload = 0
1000542ec: stur x8, [x29, #-0x80]        ; loc.section = entry.section
1000542f0: sturb w10, [x29, #-0x68]      ; loc.chapterFraction tag = 1（nil）
1000542f4: ldur q0, [x24, #0x28]         ; entry.fragment（String? @0x28，16 B）
1000542f8: ldur q1, [x24, #0x38]         ; entry.pdfPoint.x/.y（@0x38，16 B）
1000542fc: stp  q0, q1, [x29, #-0x60]    ; loc.fragment / loc.pdfPoint（+0x20 / +0x30）
100054300: sturb w9, [x29, #-0x40]       ; loc.pdfPoint tag = entry.pdfPoint tag
100054308: bl   0x10010ee48              ; EbookSearchTarget.Ma
100054318: …ldr x8,[x8,#0x38] ; w1=1 ; w2=1 ; blr x8   ; nil（Optional<EbookSearchTarget>.none）
100054328: sub  x0, x29, #0x80           ; x0 = &EbookLocation
10005432c: mov  x1, x23                  ; x1 = &Optional<EbookSearchTarget>(nil)
100054330: mov  w2, #0x0                 ; w2 = 0
100054334: mov  x20, x19                 ; swiftself = &EbookReaderView 拷贝
100054338: bl   0x100043d44              ; ★★ 与 onBookmark 同一个 goto(location, nil, 0)
100054348: bl   0x100029a38              ; destroy 临时
10005434c: bl   0x10003b9b8              ; ★ 与 onBookmark 同一个 closeAllPanels()
```

**结论（TOC 条目点击 = 什么）**：
```swift
// 0x100054218  —— ReaderCatalogItemRow.onSelect 的注入实现（EbookReaderView 侧）
{ (entry: EbookCatalogEntry) in
    self._selectedCatalogID = entry.id                    // 0x1000542d0  State<Int>.wrappedValue.setter
    let loc = EbookLocation(section: entry.section,       // @+0x00  ← entry.section(@0x18)
                            fraction: 0,                  // @+0x08
                            chapterFraction: nil,         // @+0x10 (tag=1)
                            fragment: entry.fragment,     // @+0x20  ← entry.fragment(@0x28)
                            pdfPoint: entry.pdfPoint)     // @+0x30 (tag ← entry@0x48)
    self.goto(location: loc, searchTarget: nil, flags: 0) // 0x100054338 bl 0x100043d44
    self.closeAllPanels()                                 // 0x10005434c bl 0x10003b9b8
}
```
（`entry.depth`(字段 #3)、`entry.title`(字段 #1) 不参与 goto：本函数未读 `[x24,#0x20]`/`[x24,#0x8]`。）

### 2.5 共用出口：`0x100043d44`（goto）与 `0x10003b9b8`（closeAllPanels）

**(a) `0x100043d44..0x1000440e8`（0x3a4 B，`EbookReaderView` 的「设置阅读状态=跳转」例程）**

`r408a_scan.py 0x100043d44` 的 FOV 读/写（全为 `EbookReaderView` 的槽）：

| FOV | 字段 | 指令 | 语义 |
| --- | --- | --- | --- |
| idx 15 | `_state` | `0x100043f44 ldrsw x8,[…,#0x4c]`；`0x100043fdc..0x100044030`（`State.wrappedValue.getter` → `0x100043fe8 bl 0x1000ad2d4` → `State.wrappedValue.setter`） | 把「新 location」写进 `_state`（`EbookReadingState`）⇒ 阅读位置改变 |
| idx 16 | `_navigationID` | `0x100044068 bl $s10Foundation4UUIDVACycfC`（`UUID.init()`）→ `0x1000440ac bl 0x1009740f0` | 换导航 ID |
| idx 25 | `_readerReady` | `0x100043ec4` | 复位 false |
| idx 44 | `_searchTarget` | `0x100043f00 bl 0x1009740f0` | ← x1 入参（Optional<EbookSearchTarget>） |
| idx 56 | `_foregroundPaintTask` | `0x100043e40`；`0x100043e9c bl $sScT6cancelyyF`（`Task.cancel`）→ `0x100043ebc bl 0x1009740f0` | 取消并清空前景绘制任务 |
| （w2&1==0 支） | `0x100043e30 bl 0x100043bfc` | 复位 `_searchReturnLocation`(46)/`_searchReturnWindow`(47)（补证17 §1.2；本函数未直接 ldrsw 这两槽） |
| 尾 | `0x1000440c4 bl 0x100049a6c` | 保存/提交（补证17：唯一出口，→ `0x100017b38` Data.write） |

**入口参数（两站同形）**：`x0 = &EbookLocation`、`x1 = &Optional<EbookSearchTarget>`、`w2 = 0`、`x20(swiftself) = &EbookReaderView 拷贝`。前导还有范围门：`0x100043e0c ldr x22,[x25]`（location.section）→ `0x100043e10 tbnz x22,#0x3f, 0x1000440c8` → `0x100043e18 bl 0x10002fe8c` → `0x100043e1c cmp x22,x0 ; b.ge 0x1000440c8`（section 越界即早退）。

**(b) `0x10003b9b8..0x10003bae4`（0x12c B，`closeAllPanels()`）**

`r408a_f_3b9b8.txt`：连续 5 次读 `EbookReaderView.Ma` 的 FOV 槽 → 各拷 `State<Bool>` → `mov w0=0` 调 `0x1009740f0 State.wrappedValue.setter`：

```
10003b9d8..: FOV 0xd8 → idx 50 _controlsVisible   ← false
10003ba20:   FOV 0x80 → idx 28 _showSettings       ← false
10003ba4c:   FOV 0x84 → idx 29 _showDisplay        ← false
10003ba78:   FOV 0x68 → idx 22 _showContents       ← false   ★ 目录面板也在这里关
10003baa4:   FOV 0x64 → idx 21 _showBookmarks      ← false
```
（5 个槽号与 设置应用链专项-补证30 §§1.2/30 的 70 字段表**逐个吻合**：50 `_controlsVisible` / 28 `_showSettings` / 29 `_showDisplay` / 22 `_showContents` / 21 `_showBookmarks` —— 独立复核通过。）

**(c) 「共用」的判据（三边独立）**

1. **同一个 goto**：TOC 条目 `0x100054338 bl 0x100043d44`；书签 `0x100049a3c bl 0x100043d44`（同一个 fstart `0x100043d44`，同一台 0x3a4 B 例程）。
2. **同形实参**：两站都在栈上造同型 `EbookLocation`（0x41 B，写点布局 = section@+0、fraction@+8、chapterFraction@+0x10/tag+0x18、fragment@+0x20、pdfPoint@+0x30/tag+0x40）+ 同 `EbookSearchTarget.Ma (0x10010ee48)` 造出的 `nil` 第二参 + `w2=0` + `x20=&EbookReaderView`。
3. **同一收尾**：TOC `0x10005434c` / 书签 `0x100049a50` 都是 `bl 0x10003b9b8`。
4. **排除「各自独立」**：若独立，书签应另有一套 goto；全镜像 `0x100043d44` 的 11 个 `bl` 站点（`r369_callgraph callers 0x100043d44`）= `0x100036cf8 / 0x100043bb4 / 0x100048d00 / 0x100049a3c（书签）/ 0x10004a11c（批注）/ 0x100051760（上一章下一章 stepCatalog）/ 0x100051a10 / 0x100051e0c / 0x100054338（TOC 条目）/ 0x100054568（打开已存书签，fn 0x1000544ac）/ 0x100058228`——**书签、批注、TOC 条目、TOC 上下章、已存书签打开全在同一台**。

**差异（不是分叉，只是前置）**：
- TOC 条目：先 `_selectedCatalogID = entry.id`（0x1000542d0）；location 的 `fraction=0 / chapterFraction=nil`（目录条目本身没有小数位）。
- 书签：不碰 `_selectedCatalogID`；location = 书签里存的完整 `EbookLocation`（`fraction`/`chapterFraction` 保留）。⇒ `fraction/chapterFraction` 的分辨在**各自的 location 构造**，合并后都进 `_state`（`0x100043d44`），**不是两条 goto**。

### 2.6 `EPUBMarksLibraryView` 13 字段表复核（闭合，13/13）

**(a) 描述符与描述符字节**

`r377_tbl.py 1009d7de8`（本轮重跑，与补证23 §3.1f 一致）：

```
# desc 0x1009d7de8 "EPUBMarksLibraryView" kind=17 NumFields(desc)=13 FOVOff=2 | FD@0x100aa33e4 RecSize=12 NumFields=13
```

原字节（`/tmp/txtr` 直读）：

```
desc 0x1009d7de8: 51 00 01 00  78 f4 ff ff  20 4b fa ff  a4 38 6d ff  ec b5 0c 00  0d 00 00 00  02 00 00 00  2c 7c 19 00
                  flags=0x00010051(kind 0x51=Struct) parent=-0x… name rel  fields rel …  NumFields=13  FOVOff=2  FOV 相对…
FD   0x100aa33e4: 44 3f f6 ff  00 00 00 00  00 00 0c 00  0d 00 00 00  00 00 00 00  f0 9f fb ff
```

- `0x1009d7de8` 的父描述符 rel32 `0xfffff478` → 回溯到本模块（txt_reader）某扩展/匿名上下文；`NumFields(desc)=13`、`FOVOff=2`。
- **md = `0x100b6fa50`**（`0x1000ab698` 的 Ma 是 `adrp x1,0x100b6f000; add x1,#0xa30` ⇒ **缓存槽 `0x100b6fa30`**、desc `0x1009d7de8`，`b 0x10002aad8`；`0x100b6fa30` 槽在文件里 0、运行期填 md）。md 布局实测：`md[0] @0x100b6fa50 = 0x0000000000000200`（**Struct metadata kind**）、`md+8 @0x100b6fa58` = rebase→`0x1009d7de8`（描述符指针）、`md-8 @0x100b6fa48` = rebase→`0x100b6f9d8`（**VWT**，即 host `ldur x8,[x0,#-8]` 取到的）。**FOV 区 md+0x10..md+0x44（0x100b6fa60..0x100b6fa94）文件里全 0** ⇒ 运行期由 metadata completer（`swift_initStructMetadata`）填 13 槽；这正是 host/子视图全程用 `ldrsw xN,[md+0x10+4i]` 动态取偏移的原因。（`md+0x48 @0x100b6fa98` 起是 2 个 rebase 指针 → `0x1000bbf0c`/`0x1000bc1e0`，两者都是 `r176_fstarts` 里的函数起点，**在 FOV 区之外**，不参与字段偏移。）

**(b) 13 字段表（逐条）**

| # | 字段名 | 属性 | 类型（mangled 走串） | 说明/用途（本轮实测） |
| --- | --- | --- | --- | --- |
| 0 | `book` | 普通 | `Book`(struct, sym02, desc 0x1009d8f2c, 27 字段) | 仅供内容页（`0x1000490c4` 内整块拷贝，未见 FOV 槽读） |
| 1 | `root` | 普通 | `Foundation.URL`(sym02 `…3URLVMn`) | 源文件 URL；`0x10004944c ldrsw [#0x14]` → `.deletingLastPathComponent()`/`.appendingPathComponent(…)`（0x100049440/0x10004947c） |
| 2 | `publication` | 普通 | `EbookPublication`(struct, **sym01 直接引用**) | `0x100049804 ldrsw [#0x18]` → 0x98 B 块拷贝 |
| 3 | `settings` | 普通 | `ReaderSettings`(struct) | `0x100049834 ldrsw [#0x1c]` → 0xc0 B + `strh` = **0xc2 B = 194**（与任务书 275 的 ReaderSettings 宽度一致） |
| 4 | **`onBookmark`** | 普通 | `(EbookBookmark) -> ()`（`y<sym02:EbookBookmark>c`） | **`0x10004988c` ← `{0x1000ad434, box1}`；`0x10008edf0` 的 `ldrsw [#0x20]` 读它**；本体 0x100049934（§2.2） |
| 5 | **`onDeleteBookmark`** | 普通 | `(EbookBookmark) -> ()` | `0x1000498a4` ← `{0x1000ad448, box2}`；本体 0x100054598（§2.3） |
| 6 | **`onAnnotation`** | 普通 | `(EPUBTextAnnotation) -> ()`（sym01） | `0x1000498b8` ← `{0x1000adeec, box3}`；本体 0x100049dd8（§2.3） |
| 7 | `_dismiss` | `@Environment` | `Environment<DismissAction>` | `0x100049698 ldrsw [#0x2c]`；`0x10008ee54 ldrsw [#0x2c]`（补证24）两处同槽 ⇒ 字段对齐无误；构造走 `swift_getKeyPath(0x10097b918)+storeEnumTagMultiPayload(…,0)` |
| 8 | `_tab` | `@State` | `State<ReaderMarkTab>`（enum，desc 0x1009da650） | `0x1000498bc ldrsw [#0x30]` ← 由 self.`_tab`.wrappedValue 首字节 State.init |
| 9 | `_bookmarks` | `@State` | `State<[EbookBookmark]>` | `0x1000498d0 ldrsw [#0x34]` ← `State.init(wrappedValue: self._bookmarks.wrappedValue)`（桥接串保留） |
| 10 | `_annotations` | `@State` | `State<[EPUBTextAnnotation]>` | `0x1000496d0 ldrsw [#0x38]` ← `State(wrappedValue: [])`（`__swiftEmptyArrayStorage`） |
| 11 | `_pendingNote` | `@State` | `State<EPUBNoteRequest?>` | `0x100049744 ldrsw [#0x3c]` ← `State(wrappedValue: nil)`（Ma `0x1000a08e8` + `storeEnumTagSinglePayload(buf,1,1)`） |
| 12 | `_error` | `@State` | `State<String?>` | `0x1000497b8 ldrsw [#0x40]` ← `State(wrappedValue: nil)` |

**属性包装器统计**：普通 7（#0..#6）/ `@Environment` 1（#7）/ `@State` 5（#8..#12）= 13 ✓。
**FOV 槽公式自检**：`(off-0x10)/4`：#4→0x20 ✓、#5→0x24 ✓、#6→0x28 ✓、#7→0x2c ✓、#8→0x30 ✓、#9→0x34 ✓、#10→0x38 ✓、#11→0x3c ✓、#12→0x40 ✓；另有 `0x10008edf0`（补证24）与 `0x10008eeac` 处的 `[md,#0x20]`/`[md,#0x2c]` 与之一致。

**(c) 与补证23/24 的比对**：无差异（13 个名字、类型、属性、下标全一致）；本轮**新增**每个字段的**写点（建造方）**与**类型宽度佐证**（#1 URL 24 B、#3 ReaderSettings 0xc2、#2 0x98 块）。

### 2.7 同批回调注入点模式对照 + U-23-B

**(a) 注入点模式对照（谁在哪个 host body 写闭包）**

| 回调 | 宿主函数（host body） | 写入点 | 写入形态 | 闭包 ctx（捕获） | invoke → 本体 |
| --- | --- | --- | --- | --- | --- |
| `EPUBMarksLibraryView.onBookmark`(#4) | **`0x1000490c4`**（fullScreenCover($showMarks).content 闭包） | `0x10004988c stp x11,x9,[x8]`（`x8=x21+ldrsw[md,#0x20]`） | 动态 FOV 槽 + `stp {fn,ctx}` | `box1`（元数据 0x100b20a28）= **EbookReaderView 值拷贝** | `0x1000ad434` → `0x1000ae1f8` → `0x100049934` |
| `EPUBMarksLibraryView.onDeleteBookmark`(#5) | 同上 `0x1000490c4` | `0x1000498a4`（`[md,#0x24]`） | 同上 | `box2`（0x100b20a50） | `0x1000ad448` → `0x1000ad454` → `0x100054598` |
| `EPUBMarksLibraryView.onAnnotation`(#6) | 同上 `0x1000490c4` | `0x1000498b8`（`[md,#0x28]`） | 同上 | `box3`（0x100b20a78，捕获区 +0xa0） | `0x1000adeec` → `0x1000c6188` → `0x100049dd8` |
| `ReaderCatalogItemRow.onSelect`(+0x108) | **`0x1000539b0`**（`EbookContentsPanel` 的行构造器，由 `0x10003f3c0` 的 row 闭包 `0x1000b1e9c` 进入） | `0x100054118 stp x8,x20,[x22,#0x108]`（**常量偏移**） | 常量偏移 + `stp {fn,ctx}` | `box`（元数据 0x100b20fa0）= **EbookReaderView 值拷贝 + EbookCatalogEntry(0x49 B) 拷贝** | `0x1000b2928` → `0x100054218` |
| （旁证）上一章/下一章 `stepCatalog` | `0x10003fde0`（`ReaderChapterProgress` 构造） | `0x100040e6c / 0x100040e7c stp`（+0x118/+0x128） | 闭包对落槽 | `{0x1000b2d68(-1), 0x1000b2d78(+1)}` 两枚跳板 | 两跳板 → `0x100051554` |

**模式结论**：
1. **不是都在同一 host body**：`EPUBMarksLibraryView` 的 3 枚回调全在 `0x1000490c4`（同一 body、连续 3 条 `stp`、相隔 0x18/0x14 B）；TOC 行的 `onSelect` 在**另一台** `0x1000539b0`；`prev/next` 又在 `0x10003fde0`。
2. **写法是同一套编译器生成式**：闭包 = 16 B 厚函数 `{invoke, ctx}`；ctx = `swift_allocObject` 盒（盒首 0x10 B 头，捕获值区从 `alignUp(0x10, align)` 起）+ `initializeWithTake(…, EbookReaderView.Ma)` 拷贝 self；回调字段读侧一律 `ldp x9,x20,[&slot]`（ctx 进 **x20**）+ `blr x9`。
3. **槽定位方式不同**：`EPUBMarksLibraryView` 是**泛型/含 resilient 字段的 View**，其成员偏移只能走 md 动态 FOV（`ldrsw [md+0x10+4i]`）；`ReaderCatalogItemRow` 布局固定 → 编译期常量 `+0x108`。
4. **对照上一轮补证24 §2.2(e) 的「未定位到 memberwise 构造点」**：本轮定位到 = `0x1000490c4`（§2.1），因此 U-23-A 的静态路径**完整闭合**。

**(b) U-23-B（一行判定）**

`Environment<DismissAction>.Content` / `Environment<ScenePhase>.Content` 的 size/stride 仍属 **lldb 域**（`…Mn` 与 VWT 是 import 符号；本轮 #7 `_dismiss` 只得到「`ldrsw [md,#0x2c]` 动态槽 + `Environment` 构造键 0x10097b918 + 读 `ldp x9,x20` 级」旁证，得不出 9/16/24 的静态判别），**不深挖**。

## 三、更正

| # | 旧说法（来源） | 本轮实测 | 依据 |
| --- | --- | --- | --- |
| C-25-1 | 补证24 §四 **U-24-A**：「`EPUBMarksLibraryView` 的 memberwise 构造点**未定位**」「`onBookmark` 闭包体内涵静态上不可见」 | **定位到**：构造点 = `0x1000490c4`（`fullScreenCover(isPresented:$showMarks).content` 闭包）**内联 memberwise init**；`onBookmark` = `{fn 0x1000ad434, ctx box1}` 在 `0x10004988c stp x11,x9,[x8]`（FOV[4]）落槽；本体 = **`0x100049934`** | §2.1、§2.2 |
| C-25-2 | 补证24 §2.2(e) 判定「**不可静态判（倾向各自独立）**」 | **更正为「共用」**：书签 `0x100049a3c bl 0x100043d44` 与 TOC 条目 `0x100054338 bl 0x100043d44` 是**同一个函数**；且两站前后同形（`EbookLocation*`、`Optional<EbookSearchTarget>*=nil`、`w2=0`、`x20=EbookReaderView*`），并在**同一尾调 `0x10003b9b8`（closeAllPanels）**收尾 | §2.4e、§2.5 |
| C-25-3 | 补证24 §2.2(e)：「TOC 侧已闭合跳转出口 = `ReaderCatalogItemRow.onSelect`（`+0x108`）→『点击→业务跳转』被闭包捕获（**未闭合到具体函数**）」 | **补上**：`onSelect` 的 invoke = **`0x1000b2928`**、ctx 盒元数据 `0x100b20fa0`；写入点 = `0x100054118 stp x8,x20,[x22,#0x108]`（host `0x1000539b0`）；本体 = **`0x100054218`**（写 `_selectedCatalogID` + 组 `EbookLocation` + `bl 0x100043d44` + `bl 0x10003b9b8`） | §2.4 |
| C-25-4 | 补证24 §2.2(b)「`0x10008edf0` 的 `onBookmark(bookmark)` 之后即『未证实』；`0x10008eeac` 域『对应 onDeleteBookmark 一线』（仅推断）」 | 两条都**解析到具体 invoke/本体**：#4 `0x1000ad434`→`0x100049934`；#5 `0x1000ad448`→`0x1000ad454`→`0x100054598`；#6 `0x1000adeec`→`0x1000c6188`→`0x100049dd8`（三者都由 `0x1000490c4` 同一批 `stp` 注入） | §2.1c、§2.3 |
| C-25-5 | （本轮自纠）用 `r176_fstarts.json` 时若把地址常量 `0x1000aa40` 当 vaddr 会出错：`adrp x1,0x1000a1000 + #0xa40 = 0x1000a1a40`（`EbookReaderView.Ma`），**不是** `0x1000aa40`（`0x1000a1000` 是 9 位十六进制页址） | 本报告所有 `adrp+add` 均按「页址 + imm」重算（`0x1000a1000+0xa40=0x1000a1a40`、`0x1000ad000+0x434=0x1000ad434`、`0x1000b2000+0x928=0x1000b2928`） | §2.1c/§2.4d |
| C-25-6 | 补证23/24 认为「`EbookLocation` 的 `fraction`(Double) 在 TOC 侧没有对应字段，若共用同一个 goto 必有一个函数同时消费 `fraction` 与 `fragment/section`」 | **该论据作废**：共用的是**同一条构造后位置**（`0x100043d44` 只吃已组好的 `EbookLocation`）；差异在**各自构造**：TOC 的 `fraction=0 / chapterFraction=nil`（0x1000542e8/0x1000542f0），书签用它落盘的 `bookmark.location`。因此「同时消费」不必发生在 goto 内 | §2.4e、§2.5c |

## 四、未证实

| 编号 | 项 | 现状 | 下一步（可执行） |
| --- | --- | --- | --- |
| **U-25-A** | `EbookCatalogEntry` 的精确字段偏移（本轮由 `0x100054218` 的读法**反推**：`id@0`、`title@8`、`section@0x18`、`depth@0x20`、`fragment@0x28`、`pdfPoint@0x38`/tag`@0x48`，总 0x49 B，与 fd 0x100aa2f74 的 6 字段名序一致） | **强推断**（未用布局引擎独立验证；`r387c_fov.py` 未对该 desc 输出） | 用 `r387c_fov.py 0x1009d7d58` 或 `r389a_ty2.py --fields 0x1009d7d58` 出一张静态 FOV 表比对；顺带给 `pdfPoint: CGPoint?`（16 B + tag）补证（旧 U-1 项「`pdfPoint` 是否 CGPoint」） |
| **U-25-B** | `0x100043d44` 内 `0x1000ad2d4`（`0x100043fe8 bl …`）的精确原型（本轮只有「入参含 &新 location → 写 `_state`」的路径证据） | 未证实 | 读 `0x1000ad2d4` 全段 + FOV 槽，确认是 `EbookReadingState` 的 init/setter |
| **U-25-C** | `onDeleteBookmark` 本体 `0x100054598`（0x408 B）内部（删除、落盘？）与本轮无关，未展开；其 x2=`0x1000c66a4`（`bl 0x1000b0134; and w0,#1`）语义未证实（§2.3 里不应当作「比较器」定论） | 未证实 | 断 `0x100054568`/读 `0x100054598` 的 bl 列表 |
| **U-25-D** | `0x1000539b0` 读到的 `EbookReaderView` FOV[19] / FOV[23]（= `_showMarks` / `_pageCount`）在本函数里的用途（`_showMarks` 出现在 TOC 行构造器里偏怪，可能是另一类型同槽或用于行样式） | 未证实（仅槽号读出） | 看 `0x100053ab8`/`0x100053bd0` 前后的用途（本报告未逐条展开 `0x1000539b0`） |
| **U-25-E** | `0x100054218` 中 `0x1000542e4 sturb w9,[x29,#-0x38]` 这个 `-0x38` 字节写（值 = entry.pdfPoint tag）的消费方 | 未证实（栈槽复用，疑似另一个 Optional 的 tag） | 用 `r313_slots.py 0x100054218` 逐槽追踪 |
| **U-23-B** | `Environment<DismissAction>.Content` / `<ScenePhase>.Content` 的 size/stride | 未证实（lldb 域，一行判定，不深挖） | lldb 断 `0x1000aa8c4`/`0x1000aa900` 读 `$x8` |
| **U-24-B** | `epub.bookmark.open.` / `.delete.` 两条串的消费方（埋点/accessibility id） | 仍未证实（不属本轮点名，未推进） | 见补证24 §四 U-24-B |

## 五、本轮新脚本与产物（前缀 `r408a_`，全部在 `/tmp/txtr/`）

| 文件 | 作用 | 用法 |
| --- | --- | --- |
| `r408a_fn.py` | 从 `full.asm` 抽 `[lo,hi)` 并逐行注解：`bl/b 目标`→`r368_stubmap` 符号；`adrp+ldr`→GOT 槽 `r358_binds`/`r171_fixups`；`adrp+add`→数据槽名/`__cstring` 串。单遍（本机 ~0.7–1 s，文件缓存热） | `python3 r408a_fn.py 0x1000490c4 0x100049934 > out.txt` |
| `r408a_scan.py` | 对一个/多个**整函数**（按 `r176_fstarts.json` 定界）一遍输出：全部 `bl`（带 stub 名）、`adrp+add` 指向的 ASCII 串、所有 `ldrsw xN,[xM,#off]`（`off≥0x10` 且 4 对齐 ⇒ 疑似 FOV 槽，折叠成 idx） | `python3 r408a_scan.py 0x1000490c4 0x100043d44 …` |
| `r408a_f_490c4.txt` | `0x1000490c4..0x100049934` 注解全段 540 行（memberwise init 内联；含三枚 `stp` 落槽） | — |
| `r408a_s_490c4.txt` | `r408a_scan` 对 `0x1000490c4` 的摘要（bl 45 / FOV 槽 11 / 串） | — |
| `r408a_d_491xx.txt` | `r326_dump.py 0x100049180 0x100049280`（`0x1000491e0 bl 0x1000ab698` 现场） | — |
| `r408a_f_ad434.txt` | `0x1000ad3e0..0x1000ad500`：含 `0x1000ad434`（onBookmark invoke）+ `0x1000ad448`（onDeleteBookmark）+ `0x1000ad454`（其重抽象）+ `0x1000ad4a4`（另一函数） | — |
| `r408a_f_49934.txt` | `0x100049934..0x100049a6c`（**onBookmark 本体**全段 0x138 B） | — |
| `r408a_f_ae1f8.txt` | `0x1000ae1f8..0x1000ae244`（重抽象 thunk） | — |
| `r408a_f_3b9b8.txt` | `0x10003b9b8..0x10003bae4`（closeAllPanels：5 个 State<Bool> ← false） | — |
| `r408a_f_54218.txt` | `0x100054218..0x100054368`（**TOC 条目 onSelect 本体**） | — |
| `r408a_f_544ac.txt` | `0x1000544ac..0x100054598`（打开已存书签的另一枚 goto 闭包，旁证） | — |
| `r408a_f_539b0.txt` | `0x1000539b0..0x100054218`（**ReaderCatalogItemRow 行构造器**，含 `0x100054118 stp …[x22,#0x108]`） | — |
| `r408a_c1.txt` / `r408a_c2.txt` | `0x100043d44` 11 个调用者中 9 个的 `r408a_scan` 画像（`0x1000365b4`/`0x100043ab0`/`0x100048ab0`/`0x100049934`/`0x100049dd8`/`0x100051554`/`0x1000517b0`/`0x100051ae8`/`0x100054218`/`0x1000544ac`/`0x100057f08`） | — |

**复用但未改动的工具**：`r326_dump.py`（唯一 dump）、`r176_fstarts.json`（边界唯一来源）、`r369_callgraph.py`（`callers`）、`r371_who.py`、`r377_tbl.py`（13 字段表）、`r387c_fov.py`、`r388c_adrptgt.py`（物化点）、`r389a_ty2.py`、`r396c_rel.py`、`r156_chain.json`、`r171_fixups.pkl`、`r368_stubmap.json`、`r358_binds.json`。禁用工具（`r197_dump2`/`r261_dump`/`r214_fast`/`r251_typeref`）未用；全程 `rg`；未用 `sed -i`；未联网。

## 六、收束：U-23-A 的闭合判据链（一页速览）

```
【书签侧】
EPUBMarksLibraryView 构造（唯一）: 0x1000490c4  （= fullScreenCover($showMarks).content 闭包）
   ├─ 0x1000491e0 bl 0x1000ab698 (EPUBMarksLibraryView.Ma：槽 0x100b6fa30 / desc 0x1009d7de8) → md=0x100b6fa50
   ├─ 0x1000495d8/614/658 swift_allocObject ×3（元数据 0x100b20a28/a50/a78）
   ├─ 0x100049870-blk: FOV[4] onBookmark       ← stp {0x1000ad434, box1}   @0x10004988c
   ├─ 0x100049890-blk: FOV[5] onDeleteBookmark ← stp {0x1000ad448, box2}   @0x1000498a4
   └─ 0x1000498a8-blk: FOV[6] onAnnotation     ← stp {0x1000adeec, box3}   @0x1000498b8
点击书签行: 0x10008edf0 → dismiss() ; ldrsw [md,#0x20] ; ldp x9,x20,[&self.onBookmark] ; blr x9
        → 0x1000ad434 (adrp EbookReaderView.Ma; add x2,#0x934) → 0x1000ae1f8 (reabstraction) → 0x100049934
0x100049934: _showMarks←false (0x1000499dc) ; EbookBookmark.location (0x1000499e4) ;
             Optional<EbookSearchTarget>=nil (0x100049a28) ; bl 0x100043d44 @0x100049a3c ; bl 0x10003b9b8 @0x100049a50

【TOC 侧】
EbookContentsPanel body 0x10003f3c0（"EbookContentsPanel" @0x1009b2b60）
   → row 闭包 0x1000b1e9c（0x10003fbc8 物化）→ 行构造器 0x1000539b0
   → 0x100054118 stp {0x1000b2928, box(0x100b20fa0)} → [x22,#0x108] (ReaderCatalogItemRow.onSelect)
行点击(Button 0x1003b996c/0x1003b99b8): onSelect → 0x1000b2928 → 0x100054218
0x100054218: _selectedCatalogID←entry.id (0x1000542d0) ;
             EbookLocation{section=entry.section, fraction=0, chapterFraction=nil,
                           fragment=entry.fragment, pdfPoint=entry.pdfPoint} ;
             Optional<EbookSearchTarget>=nil ; bl 0x100043d44 @0x100054338 ; bl 0x10003b9b8 @0x10005434c

【汇合】同一台 0x100043d44（0x3a4 B）= goto(location, searchTarget, flags)：
        _state(15)←新 location ; _navigationID(16)←UUID() ; _readerReady(25)←false ;
        _searchTarget(44)←入参 ; _foregroundPaintTask(56)←cancel+nil ;
        flags&1==0 时 0x100043bfc 复位 _searchReturnLocation(46)/_searchReturnWindow(47) ;
        尾 0x100049a6c（提交/保存）
        + 0x10003b9b8 = closeAllPanels()：_controlsVisible(50)/_showSettings(28)/_showDisplay(29)/_showContents(22)/_showBookmarks(21)←false
```

**一句话**：`onBookmark` 闭包本体（`0x100049934`）与 TOC 条目点击（`0x1000b2928` → `0x100054218`）都落进**同一台 `0x100043d44` goto**，书签与 TOC **共用 goto（闭合）**；两者只差「TOC 额外写 `_selectedCatalogID` / TOC 的 location 小数位为 0」。
