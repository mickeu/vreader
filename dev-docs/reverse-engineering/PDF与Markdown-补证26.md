# PDF 与 Markdown 补证 26（第 266 轮）

> 轮次：266。承接 `PDF与Markdown-补证25.md`（第 246 轮）§3「未证实 / 待验证」。
> 本轮单一主攻：**闭合 25 轮 §3.4 —— `0x100035ed4`（0x6e0 B）的完整语义**（25 轮只做了标记扫描，标为「页数落地 + 保存调度 = 推断」）。时间用尽前未开第二件（25 轮 §3.1 `0x100035248` 中段分支仍未动，§3 已对账）。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`（`addr<TAB>mnemonic<TAB>operands`，**漏所有 `ret`**）、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信，30460 条）、`/tmp/txtr/stubmap.json`。
> 本轮脚本：`/tmp/txtr/r266_*`（清单见 §4.1）；区间 dump 用 `r260_dump.py`（流式，`rg -N '^前缀'` 后按地址过滤），反汇编器读 full.asm。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；推断标注；矛盾写进 §2；未证实单列 §3。

## 0. 结论速览

1. **`0x100035ed4` 语义闭合**（§1.1）：它是「**把一份 `EbookLocation` 落到 `EbookReaderView` 的阅读状态，并重排保存 Task**」的纯同步闭包体。
   - **签名**（两个调用点实测反推）：`x0 = &EbookLocation`（调用者在栈上现构造）、`x20 = SwiftSelf`（`EbookReaderView*`），返回 void。调用点：`0x100035ebc`（`0x100035e34` 内，本函数主构造器）、`0x100038df4`、`0x1000b74d0`（闭包派发跳板）。
   - **前置守卫**（`0x100035f78…0x100035fa4`）：`location.section >= 0 && location.section < 总页数(book) && location.fraction.isFinite`，否则直接返回（`0x100036590` = 函数尾）。
   - **PDF 分支**（`book.format == .pdf`，`0x100035fa8…0x100036100`）：进 `_searchReturnWindow`（字段 47，`State<ReaderSearchReturnWindow?>`）的 `_modify` 协程（`0x10002d448` / `0x10002d510`）；若其 `scrollPositions` 指针非 0，用 `0x1001a5010(0, location.section, max(_pageCount.wrappedValue, 1))` 累积「页码距离」（单位 = 页），`|distance| >= 6.0` 时调 `0x100043bfc(self)` 把 `_searchReturnLocation`、`_searchReturnWindow` 置 nil。
   - **`_readerReady` 分支**（`0x100036104…0x10003620c`）：`if self._state.wrappedValue.location != location { self._openingPageHasChanged.wrappedValue = true }`（`0x10001b9c4` = `EbookLocation` 的合成 `==`）。
   - **无条件主体**（`0x100036210…0x100036430`）：先把 `self._state.wrappedValue = <旧 state，仅 location 换成入参>`（`0x1000ad2d4` = `EbookLocation.assignWithTake`），再取一次 `_state` 把 `location.fraction` **夹到 `[0,1]`** 写回（第二次 setter）。
   - **保存任务**（`0x100036434…0x10003658c`）：`if let t = _saveTask.wrappedValue { t.cancel() }`（`_$sScT6cancelyyF`），再建新 `Task`（闭包体 `0x1000c8334`）写回 `_saveTask`。
2. **新解出 4 个 struct 类型 + 字段表**（§1.2）：`EbookReadingState`（3 字段）、`EbookLocation`（5 字段，0x41 B）、`ReaderSearchReturnWindow`（3 字段，0x30 B）、`Position`（3 字段，0x18 B）；并**实证 `SwiftUI.State<T>` 尺寸 = `sizeof(T) + 8`**（4 个样本：`State<Bool>`=16、`State<Int>`=16、`State<EbookReadingState>`=0x68=0x60+8、`State<ReaderSearchReturnWindow?>`=0x38=0x30+8）。
3. **新事实（附带）**：`EbookReaderView` 字段 0 = `book: Book`，**且其字段偏移 = 0** —— 依据：`0x100035ed4` 用**同一个基址寄存器 x24** 同时做「`Book` 字段偏移（如 `0x5c`=format）的基址」与「`EbookReaderView` 字段偏移（如 `0x6c`=_pageCount）的基址」（§1.1.2），两者只能重合于「book 位于视图结构体偏移 0」。
4. **`0x10002fe8c` 定名**（§1.3）：`EbookReaderView` 的**总页数 getter**：`book.format == .pdf ? _pageCount.wrappedValue : <由 _publication 推出的 Int>`；正是它给 `0x100035ed4` 的守卫提供上界。
5. **更正 3 条、补充 1 条**（§2）：（a）25 轮把 `0x100035e34` 传给 `0x100035ed4` 的入参描述成「4 个布尔标志打包的 0x50 B 入参结构」——实际是**一个 0x41 B 的 `EbookLocation` 值**（3 处 `strb #1` 是 `chapterFraction`/`fragment`/`pdfPoint` 的 Optional tag）；（b）25 轮说 `0x100035ed4` 里读 `_pageCount` 是"页数落地"——实际是**读它当距离判定的上界**，被写的是 `_state.location`(15) / `_openingPageHasChanged`(51) / `_saveTask`(27)；（c）25 轮 §1.1.2 里「x25 = Book 值指针」在 `0x100035ed4` 这一侧的对应物是「视图指针直接当 Book 指针用」（引出「book 在偏移 0」推断）。
6. 仍未证实 6 条（§3），25 轮遗留的 §3.1/§3.2/§3.3/§3.5/§3.6 与 24b §5.4/5.6–5.10 本轮全部未动（§3 末表对账）。

---

## 1. 闭合项

### 1.1 `0x100035ed4` 全量语义（0x6e0 B，439 条指令）

函数边界：`0x100035ed4 .. 0x1000365b4`（`r176_fstarts.json` 第 1541 号区间，size 0x6e0）。全量 dump 落在 `/tmp/txtr/r266_35ed4.txt`（439 行，`r260_dump.py 0x100035ed4 0x1000365b4`）。

#### 1.1.1 函数骨架（分段地址表）

| 段 | 地址区间 | 作用 |
|---|---|---|
| 序言 | `0x100035ed4…0x100035f74` | 保存 8 个 callee-saved + 两次 `___chkstk_darwin` 动态栈分配 |
| 守卫 | `0x100035f78…0x100035fa4` | `location.section` 范围 + `location.fraction` 有限性 |
| 协议串比较 | `0x100035fa8…0x100036074` | `book.format == .pdf`（format→小串 switch + `stringCompareWithSmolCheck`） |
| PDF 分支 | `0x100036078…0x100036100` | `_searchReturnWindow` `_modify` 协程 + 距离判定 + `0x100043bfc` |
| `_readerReady` 判定 | `0x100036104…0x10003614c` | 取 `_readerReady.wrappedValue`，非 true 直接跳 `0x100036210` |
| 相等性分支 | `0x100036150…0x10003620c` | `_state.location != location` → `_openingPageHasChanged = true` |
| 回写 location | `0x100036210…0x1000362fc` | `_state.wrappedValue = <旧 state + 新 location>`（第 1 次 setter） |
| 夹 fraction | `0x100036300…0x100036430` | `_state.wrappedValue.location.fraction = clamp(fraction, 0, 1)`（第 2 次 setter） |
| 保存任务 | `0x100036434…0x10003658c` | 取消旧 `_saveTask` + 新建 Task 写回 |
| 尾声 | `0x100036590…0x1000365b0` | 恢复栈 + callee-saved（`full.asm` 无 `ret`，实际 `ret` 在 0x1000365b0/fileoff 侧） |

#### 1.1.2 序言与栈帧（含 `___chkstk_darwin` 的两块动态栈）

```
100035ed4  stp   d9, d8, [sp, #-0x70]!
100035ed8..100035eec  stp x28,x27 / x26,x25 / x24,x23 / x22,x21 / x20,x19 / x29,x30   ; 保存 8 个 + x29
100035ef0  add   x29, sp, #0x60
100035ef4  sub   sp, sp, #0x3d0                       ; 固定栈帧 0x3d0
100035ef8  mov   x19, sp                              ; x19 = 帧基（后续所有 [x19,#imm] 都相对它）
100035efc  mov   x24, x20                             ; ★ x20 入参 = SwiftSelf → x24（= EbookReaderView*）
100035f00  mov   x26, x0                              ; ★ x0 入参 = &EbookLocation → x26
100035f04  mov   x0, #0x0
100035f08  bl    0x1000a1a40                          ; EbookReaderView 元数据访问器（补证25 §1.3）
100035f0c  mov   x25, x0                              ; ★ x25 = EbookReaderView 元数据（只用来读字段偏移）
100035f10  ldur  x21, [x0, #-0x8]                     ; VWT
100035f14  ldr   x22, [x21, #0x40]                    ; x22 = sizeof(EbookReaderView)（VWT+0x40 Size）
100035f18..100035f38  chkstk + x23 = sp - align16(x22) ; 动态栈 #1：一份 EbookReaderView 大小的临时区
100035f3c  adrp  x0,0x100b6e000 ; add x0,x0,#0x2f0    ; 缓存 0x100b6e2f0
100035f44  adrp  x1,0x10097b000 ; add x1,x1,#0x470    ; 描述符 0x10097b470 = "ScPSg" = _$sScPSg = TaskPriority?
100035f4c  bl    0x1000260c8                          ; → x0 = Optional<TaskPriority> 元数据
100035f50  ldur  x8, [x0, #-0x8] ; ldr x9,[x8,#0x40]
100035f58..100035f74  再 chkstk → x28 = sp - align16(x9)  ; 动态栈 #2：Optional<TaskPriority> 大小的临时区
100035f78  ldr   x27, [x26]                           ; x27 = location.section（Int，8 B）
100035f7c  tbnz  x27, #0x3f, 0x100036590              ; 符号位为 1（负数）→ 直接返回
100035f80  mov   x20, x24                             ; SwiftSelf = EbookReaderView*（给下一条调用）
100035f84  bl    0x10002fe8c                           ; = 总页数 getter（§1.3），x20 为 self
100035f88  cmp   x27, x0
100035f8c  b.ge  0x100036590                          ; section >= 总页数 → 返回
100035f90  ldr   d8, [x26, #0x8]                       ; d8 = location.fraction（Double）
100035f94  fmov  x8, d8
100035f98  and   x8, x8, #0x7fffffffffffffff           ; |bits|（抹符号位）
100035f9c  mov   x9, #0x7fefffffffffffff               ; DBL_MAX
100035fa0  cmp   x8, x9
100035fa4  b.gt  0x100036590                          ; NaN/Inf → 返回（ucomisd 语义：NaN 时 x8 > DBL_MAX 位模式）
100035fa8  mov   x0, #0x0
100035fac  bl    0x1001bf3b0                           ; Book 元数据访问器
100035fb0  ldrsw x8, [x0, #0x5c]                       ; Book FieldOffsets[19] = Book.format
100035fb4  ldrb  w8, [x24, x8]                         ; ★ 基址 = x24 = EbookReaderView* ⇒ book 在视图偏移 0
```

**中文解释**：
- 两个入参的真实身份只有从调用点才看得出（见 §1.1.3）：`x0 = &EbookLocation`、`x20 = SwiftSelf`。函数体里**`x26` 只当"入参结构体指针"用**（读 `[x26]`、`[x26+8]`，并在 `0x100036264`、`0x1000362b4` 当源地址），**`x24` 贯穿全程当 `EbookReaderView*`**。
- 守卫三条：`section` 非负、`section < 总页数`、`fraction` 有限。三条任一不满足就 `b 0x100036590`（尾部，等价 `ret`）。
- **`0x100035fb4` 是本轮最硬的一条新事实**：`ldrb w8, [x24, x8]` 用 **Book 的 `format` 字段偏移**去索引 **`EbookReaderView*`**。同一个函数后半段（`0x10003607c`、`0x100036108`、`0x100036154/0x100036214`、`0x1000361e4`、`0x100036438`）又用同一个 `x24` 加上 **`EbookReaderView` 的字段偏移**（`0x6c`/`0x74`/`0x4c`/`0xdc`/`0x7c`，见 §1.1.6 表）。两套偏移同时套在同一个指针上，只有一种自洽解：**`EbookReaderView` 的第 0 个字段就是 `book: Book`，且它位于偏移 0**（Swift 结构体按声明序布局，第 0 字段偏移 0），于是 `&self.book == self`。

#### 1.1.3 入参的构造点：`0x100035e34`（0xa0 B，25 轮 §1.3.2 已读过前段）+ 另两个调用点

`0x100035e34` 全量（`/tmp/txtr/r266_35e34.txt`，39 条）：

```
100035e34  sub   sp, sp, #0x90
100035e48  mov   x19, x2                 ; x19 = 闭包上下文（EbookReaderView*）
100035e4c  mov   x20, x1                 ; x20 = 实参 2（Int，新页数）
100035e50  mov   x21, x0                 ; x21 = 实参 1（Int，section）
100035e54  mov   x0, #0x0
100035e58  bl    0x1000a1a40
100035e5c  ldrsw x8, [x0, #0x6c]         ; _pageCount 槽
100035e60  ldr   q0, [x19, x8]
100035e64  str   q0, [sp, #0x10]         ; State<Int> 副本
100035e68  str   x20, [sp, #0x8]         ; 新值
100035e6c..100035e7c  State<Int> 元数据（缓存 0x100b6eca8 / 描述符 0x1009895a0）
100035e88  add   x20, sp, #0x10
100035e8c  bl    0x1009740f0             ; _pageCount = 实参 2
100035e90  mov   w8, #0x1
100035e94  strb  w8, [sp, #0x8]          ; （下文 sp+0x60 起才是 location；sp+0x8 是别处局部）
100035e98  sturb w8, [x29, #-0x28]       ; x29-0x28 = sp+0x58（location 之后另一个局部）
100035e9c  stp   xzr, xzr, [sp, #0x18]   ; location+0x08 = 0.0（fraction）、location+0x10 = 0
100035ea0  str   x21, [sp, #0x10]        ; location+0x00 = section（实参 1）
100035ea4  strb  w8, [sp, #0x28]         ; location+0x18 = 1  → chapterFraction = nil
100035ea8  movi.16b v0, #0x0
100035eac  stp   q0, q0, [sp, #0x30]     ; location+0x20..+0x3f = 0 → fragment 字符串 (0,0) = nil
100035eb0  strb  w8, [sp, #0x50]         ; location+0x40 = 1  → pdfPoint = nil
100035eb4  add   x0, sp, #0x10           ; ★ x0 = &location（0x41 B，见 §1.2.2）
100035eb8  mov   x20, x19                ; ★ SwiftSelf = EbookReaderView*
100035ebc  bl    0x100035ed4
```

⇒ **`0x100035e34 的语义 = 「把 `_pageCount` 写成实参 2，然后交一份 `EbookLocation(section: 实参 1, fraction: 0, chapterFraction: nil, fragment: nil, pdfPoint: nil)` 给 `0x100035ed4`」**。

另两个调用点（`rg -n 'bl\s+0x100035ed4' /tmp/txtr/full.asm` 共 3 处）：

```
# 0x100038df4（在同一函数内构造 location，字段值来自 _state.location.section + d8）
100038dc0  ldur  x8, [x29, #-0x90]       ; 刚从 _state 值里取出的 location.section
100038dd0  str   x8, [sp, #0x60]         ; location.section
100038dd4  str   d8, [sp, #0x68]         ; location.fraction = d8
100038dd8  str   xzr, [sp, #0x70]        ; chapterFraction payload
100038ddc  strb  w9, [sp, #0x78]         ; chapterFraction tag = 1 (nil)
100038de4  stp   q0, q0, [sp, #0x80]     ; fragment=(0,0) / pdfPoint.x
100038de8  strb  w9, [sp, #0xa0]         ; pdfPoint tag = 1 (nil)
100038dec  add   x0, sp, #0x60
100038df0  mov   x20, x19
100038df4  bl    0x100035ed4

# 0x1000b74d0（只捕获 self 的闭包派发跳板，与 25 轮 §2 更正 3 的 0x1000ae360 同型）
1000b74b4  bl    0x1000a1a40
1000b74c8  add   x20, x20, x8            ; SwiftSelf = 上下文 + sizeof(EbookReaderView)
1000b74cc  mov   x0, x19                 ; x0 = 闭包的第一实参（此处即 &location）
1000b74d0  bl    0x100035ed4
```

**中文解释**：三个调用点里，`x0` 都是「一份 0x41 B 的 `EbookLocation` 的地址」，`x20` 都是 `EbookReaderView*`；没有例外。⇒ §1.1.1 的签名成立。

#### 1.1.4 PDF 分支（`book.format == .pdf` 才进）

**格式串比较**（`0x100035fb8…0x100036074`，与 25 轮 §1.1.4 的 `0x100035248` 头部同一套代码生成模式）：

```
100035fb8  cmp   w8, #0x2         ; format.rawValue <= 2 ?
100035fc4  b.le  0x100035fe4
100035fc8  cmp   w8, #0x4 ; b.gt 0x100035ffc
100035fd0  cmp   w8, #0x3 ; b.ne 0x100036034
100035fd8  mov   x20, #-0x1e00000000000000   ; 0xE2… 小串（len 2）
100035fdc  mov   w0, #0x444d                 ; "MD"
…
100035ff0  mov   x0, #-0x1d00000000000000    ; case 1 = PDF：编译器常量折叠成「直接相等」
100035ff4  bl    0x100976d00                 ; swift_bridgeObjectRelease（对小串是空操作）
100035ff8  b     0x100036078                 ; ★ 直接进 PDF 分支
…
100036050  mov   x1, x20   ; 期望串计数
100036054  mov   w2, #0x4450 ; movk w2,#0x46,lsl#16      ; "PDF"
10003605c  mov   x3, #-0x1d00000000000000               ; len 3
100036064  bl    0x100975ea8                 ; $ss27_stringCompareWithSmolCheck…
100036068  mov   x28, x0
10003606c  mov   x0, x20
100036070  bl    0x100976d00                 ; swift_bridgeObjectRelease
100036074  tbz   w28, #0x0, 0x100036104      ; 不等（非 PDF）→ 跳过 0x100036078…0x100036100
```
⇒ 0x100036078 起的整段只在 `book.format == .pdf` 时执行；`case 1` 被折叠成无条件进入（因为比较的期望串就是 "PDF" 本身）。

**PDF 分支主体**（`0x100036078…0x100036100`）：

```
100036078  ldrsw x8, [x25, #0x6c]        ; EbookReaderView FieldOffsets[23] = _pageCount
10003607c  ldr   q0, [x24, x8]           ; 16 B State<Int> 副本
100036080  str   q0, [x19, #0x310]
100036084..100036094  State<Int> 元数据（缓存 0x100b6eca8 / 描述符 0x1009895a0 = "ySiG"）
1000360a0  bl    0x1009740e4             ; State<Int>.wrappedValue.getter → sp+0x2a0 = 当前 _pageCount
1000360a4  ldr   x21, [x19, #0x2a0]       ; x21 = 当前页数
1000360a8  add   x0, x19, #0x310          ; （该 0x10 B 槽随后被复用为异步上下文槽）
1000360ac  mov   x20, x24                 ; SwiftSelf
1000360b0  bl    0x10002d448              ; ★ _searchReturnWindow.wrappedValue 的 _modify 协程入口
1000360b4  mov   x28, x0                   ; x28 = resume 函数 = 0x10002d510
1000360b8  ldr   x8, [x1, #0x28]           ; x1 = 被 yield 出的值（frame+0x70）→ +0x28 = scrollPositions
1000360bc  cbz   x8, 0x1000360f8           ; == 0（window==nil 或 scrollPositions==nil）→ 只收尾不判定
1000360c0  mov   x20, x1                  ; ★ SwiftSelf = 被 yield 出的 ReaderSearchReturnWindow?
1000360c4  cmp   x21, #0x1
1000360c8  csinc x2, x21, xzr, gt          ; x2 = max(_pageCount, 1)
1000360cc  mov   x0, #0x0                  ; 实参 a0 = 0（常量）
1000360d0  mov   x1, x27                   ; 实参 a1 = location.section
1000360d4  bl    0x1001a5010               ; ★ 累积页码距离，返回 true = 「还在 6 页内」
1000360d8  mov   x20, x0
1000360dc  add   x0, x19, #0x310
1000360e0  mov   w1, #0x0
1000360e4  blr   x28                       ; resume（写回 _searchReturnWindow）
1000360e8  tbnz  w20, #0x0, 0x100036104     ; true → 跳过清理
1000360ec  mov   x20, x24
1000360f0  bl    0x100043bfc               ; ★ 清空 _searchReturnLocation / _searchReturnWindow
1000360f4  b     0x100036104
1000360f8  add   x0, x19, #0x310
1000360fc  mov   w1, #0x0
100036100  blr   x28                       ; （nil 路径）resume
```

**协程对 `0x10002d448` / `0x10002d510` 的判定**（`/tmp/txtr/r266_2d448.txt`、`r266_2d510.txt`）：

```
10002d448  … stp x22,x21 / x20,x19 / x29,x30 …
10002d458  mov   x21, x0                  ; x21 = 调用者给的上下文槽（&asyncContext）
10002d45c  mov   w0, #0x110                ; 帧大小 0x110
10002d460..10002d478  swift_coroFrameAlloc(0x110, 0x3b36) 或 malloc
10002d47c  mov   x19, x0
10002d480  str   x0, [x21]                 ; 帧指针写回调用者的上下文槽
10002d484  mov   x0, #0x0
10002d488  bl    0x1000a1a40               ; EbookReaderView 元数据
10002d48c  ldrsw x8, [x0, #0xcc]           ; ★ FieldOffsets[47] = _searchReturnWindow
10002d490  add   x8, x20, x8               ; x20 由调用者传入（SwiftSelf）
10002d494..10002d4c0  把 0x38 B 的 State<> 包装拷到 frame+0xd0 与 frame+0x00
10002d4c4  bl    0x100977048               ; swift_retain([x8+0x30])——包装尾部的 location 对象
10002d4c8  mov   x0, x20
10002d4cc  bl    0x100976d18               ; swift_bridgeObjectRetain([x8+0x28])——scrollPositions
10002d4d0..10002d4e4  State<ReaderSearchReturnWindow?> 元数据 → [frame+0x108]
10002d4e8  add   x8, x19, #0x70            ; 结果缓冲 = frame+0x70
10002d4ec  mov   x20, x19                  ; SwiftSelf = frame+0x00（State 包装副本）
10002d4f0  bl    0x1009740e4               ; State.wrappedValue.getter
10002d4f4..10002d4fc  x0 = 0x10002d510（resume）, x1 = frame+0x70（被 yield 的值）
```
```
10002d510  … 
10002d524  ldr   x19, [x0]                 ; 帧
10002d52c  ldp   q0,q1,[x19, #0xd0] ; str q0,[x20,#0x38]!   ; 重建 State 包装（x20 = frame+0x38）
10002d538  ldr   q0,[x8, #0x70]!            ; 取被 yield 出的值
10002d540  str   q0, [x23, #0xa0]!          ; 搬到 frame+0xa0
10002d544..10002d564  拷 +0x90/+0xf0/+0x100 及包装尾部（+0xc0）进 frame
10002d568  tbz   w1, #0x0, 0x10002d598      ; w1 = 0（本调用点恒定）→ 走 0x10002d598
10002d598  mov   x0, x23                    ; newValue = frame+0xa0
10002d59c  mov   x1, x24                    ; metadata（[frame+0x108]）
10002d5a0  bl    0x1009740f0                ; State.wrappedValue.setter
10002d5a4/10002d5ac  swift_bridgeObjectRelease / swift_release
10002d5b4  mov   x0, x19 ; … b 0x1009767b4 ; free(frame)
```
**中文解释**：这是一对标准的 **`_modify` 协程**（get→yield→set）：入口先 `State.wrappedValue.getter` 把 `ReaderSearchReturnWindow?` 值 yield 出来，收尾时无条件 `State.wrappedValue.setter` 写回、再 `free` 帧。⇒ 0x100035ed4 在 PDF 分支里「**以独占方式拿到 `_searchReturnWindow` 的当前值**」，在拿着它期间做一次距离结算，最后写回。

**距离结算 `0x1001a5010`（0xc0 B）**（`/tmp/txtr/r266_1a5010.txt`）：

```
1001a5010  mov   w8, #0x1
1001a5014  cmp   x2, #0x1 ; b.lt  → 0x1001a50b8   ; count < 1 → 返回 true
1001a501c  tbnz  x1, #0x3f → 0x1001a50b8          ; a1 < 0 → true
1001a5020  cmp   x1, x2 ; b.ge → 0x1001a50b8      ; a1 >= count → true
1001a5028  ldrb  w8, [x20, #0x20]                 ; lastPosition 的 tag（1 = nil）
1001a502c  cmp   w8, #0x1 ; b.ne 0x1001a503c
1001a5034  ldr   d0, [x20]                        ; 有 lastPosition 时：d0 = distance（原样）
1001a5038  b     0x1001a509c
1001a503c  ldp   x9, x8, [x20, #0x8]              ; x9 = lastPosition.section, x8 = lastPosition.page
1001a5040  cmp   x9, x0 ; b.ne 0x1001a5054        ; 同一 section？
1001a5048  subs  x8, x1, x8                       ;   是：x8 = a1 - lastPosition.page
1001a504c  b.vc  0x1001a506c                      ;   → 加法路径
1001a5054  b.ge  0x1001a507c                      ; 不同 section 且 lastSection >= 新 section → 减法路径
1001a5058  ldr   x9, [x20, #0x18]                 ; lastPosition.count
1001a505c  subs  x8, x9, x8                       ; x8 = lastCount - lastPage
1001a5064  adds  x8, x8, x1                       ; x8 = lastCount - lastPage + a1
1001a506c  scvtf d0, x8 ; ldr d1,[x20] ; fadd d0,d1,d0 ; distance += delta
1001a507c  adds  x8, x8, x2                       ; x8 = lastPage + count
1001a5084  subs  x8, x8, x1                       ; x8 = lastPage + count - a1
1001a508c  scvtf d0, x8 ; ldr d1,[x20] ; fsub d0,d1,d0 ; distance -= delta
1001a5098  str   d0, [x20]                        ; 写回 distance
1001a509c  stp   x0, x1, [x20, #0x8]              ; lastPosition = (section: x0, page: a1)
1001a50a0  str   x2, [x20, #0x18]                 ; lastPosition.count = count
1001a50a4  strb  wzr, [x20, #0x20]                ; tag = 0（.some）
1001a50a8  fabs  d0, d0 ; fmov d1, #6.0 ; fcmp
1001a50b4  cset  w8, mi                           ; 返回 |distance| < 6.0
1001a50b8  mov   x0, x8
```
**中文解释（伪代码）**：
```swift
// self = ReaderSearchReturnWindow（x20 = 被 yield 出的值，就地修改）
mutating func accumulateDistance(a0: Int, page: Int, count: Int) -> Bool {   // 返回「仍在阈值内」
    guard count >= 1, page >= 0, page < count else { return true }
    let d: Double
    if lastPosition == nil {
        d = distance                                            // 首次：沿用原 distance
    } else if lastPosition.section == a0 {
        d = distance + Double(page - lastPosition.page)         // 同段：按页差
    } else if lastPosition.section >= a0 {
        d = distance - Double(lastPosition.page + count - page) // 往回/重定位：减
    } else {
        d = distance + Double(lastPosition.count - lastPosition.page + page)  // 往前：加
    }
    distance = d
    lastPosition = Position(section: a0, page: page, count: count)
    return abs(distance) < 6.0
}
```
（分支顺序按 `0x1001a5040…0x1001a5094` 逐条对；`x0 = 0` 是本调用点的常量实参，函数本身接受变量。）

**清理 `0x100043bfc`（0x148 B）**（`/tmp/txtr/r266_43bfc.txt`）：

```
100043c1c  bl    0x1000a1a40
100043c24  ldrsw x8, [x0, #0xc8]              ; ★ FieldOffsets[46] = _searchReturnLocation
100043c28..100043c70  把 [x20+槽] 的 State<> 拷到 sp+0xa0；同时在 sp「造空值」
100043c5c  movi.16b v0, #0x0 ; stp q0,q0,[sp]
100043c64  mov   w8, #0x1
100043c68  stp   xzr, x8, [sp, #0x20]         ; ★ 新值 = Optional 的 tag=1（nil）
100043c70  strb  wzr, [sp, #0x40]
100043c94  bl    0x100029c5c                  ; State<> 的 initializeWithCopy
100043ca0  bl    0x1000260c8
100043cb0  bl    0x1009740f0                  ; State.wrappedValue.setter → _searchReturnLocation = nil
100043cdc  ldrsw x8, [x21, #0xcc]             ; ★ FieldOffsets[47] = _searchReturnWindow
100043cf0..100043d04  取 [x20+槽] 处的 State 包装副本，构造 nil 新值
100043d18  bl    0x1000260c8 ; 100043d28 bl 0x1009740f0   ; → _searchReturnWindow = nil
```
⇒ **`0x100043bfc(self)` = 把 `_searchReturnLocation`（字段 46）与 `_searchReturnWindow`（字段 47）都置 nil**。

**PDF 分支的语义（伪代码）**：
```swift
if book.format == .pdf {
    let pages = max(self._pageCount.wrappedValue, 1)
    self._searchReturnWindow.modify { window in          // 0x10002d448 / 0x10002d510
        guard var w = window, w.scrollPositions != nil else { return }   // [x1+0x28] != 0
        let stillClose = w.accumulateDistance(a0: 0, page: location.section, count: pages)
        window = w
        if !stillClose { clearSearchReturn() }           // 0x100043bfc
    }
}
```
**语义解读（推断，依据上面的数据流）**：PDF 没有 EPUB 那种「章节 + 段内 text offset」结构，只能用「页序号」当定位。`_searchReturnWindow` 记录的是「从搜索结果跳回」的锚点（`lastPosition` = 逻辑位置三元组 `(section, page, count)`），`distance` 是「离开锚点的累计页距」。**当读者在 PDF 里滚动/跳页累计离家超过 6 页时，就把「搜索跳回」的锚点清掉**（返回按钮不再跳回）。这是"离得够远就忘掉"的常见交互策略。**推断依据**：字段名（`_searchReturnLocation`/`_searchReturnWindow`）、`Position(section,page,count)` 三元组、阈值 6.0、以及清理函数只写这两个字段。**未证实**：阈值 6.0 是否也以别的单位（如屏幕/英寸）解释——变量是页计数的差值，按代码只看整数差。

**旁证**：同一个 `_modify` 协程 `0x10002d448` 与同一个 `0x100043bfc` 还出现在另一个函数的相邻区间（`0x100038c0c bl 0x10002d448`、`0x100038c28 bl 0x1001a50d0`（0x1001a5010 的兄弟函数）、`0x100038c44 bl 0x100043bfc`），且该函数末尾就是 `0x100038df4 bl 0x100035ed4`（§1.1.3）。⇒ 「距离阈值 → 清锚点」这套逻辑在至少两处被复用（另一处未读，列入 §3）。

#### 1.1.5 `_readerReady` 分支：`_state.location != location` → `_openingPageHasChanged = true`

```
100036104  ldrsw x8, [x25, #0x74]        ; FieldOffsets[25] = _readerReady
100036108  add   x8, x24, x8
10003610c  ldrb  w9, [x8]                ; State<Bool> 16 B 打包（byte + 指针）
100036110  ldr   x8, [x8, #0x8]
100036114  strb  w9, [x19, #0x310]
100036118  str   x8, [x19, #0x318]
10003611c..10003612c  State<Bool> 元数据（缓存 0x100b710f0 / 描述符 0x10097be70 = "ySbG"）
100036130  mov   x27, x0                  ; x27 = State<Bool> 元数据
100036134  add   x28, x19, #0x2a0         ; 结果缓冲
100036138  add   x8, x19, #0x2a0
10003613c  add   x20, x19, #0x310         ; self = State 副本
100036140  bl    0x1009740e4              ; State<Bool>.wrappedValue.getter
100036144  ldrb  w8, [x19, #0x2a0]
100036148  cmp   w8, #0x1
10003614c  b.ne  0x100036210              ; _readerReady != true → 直接跳到回写段
--- 以下是 _readerReady == true 才走 ---
100036150  ldrsw x8, [x25, #0x4c]        ; FieldOffsets[15] = _state
100036154  add   x8, x24, x8
100036158..100036174  拷 0x68 B 的 State<EbookReadingState> 包装到 sp+0x310
100036178..100036188  State 元数据（缓存 0x100b6eca0 / 描述符 0x10097bed0）
10003618c  add   x8, x19, #0x2a0
100036190  add   x20, x19, #0x310
100036194  bl    0x1009740e4              ; State<EbookReadingState>.wrappedValue.getter
                                          ; → sp+0x2a0 = EbookReadingState（0x60 B）
100036198..1000361ac  把结果 +0x10..+0x50（0x41 B = EbookLocation）拷到 x29-0xb0
1000361b0  add   x0, x28, #0x10           ; src = &state.location（sp+0x2b0）
1000361b4  add   x1, x19, #0x310          ; dst
1000361b8  bl    0x100028350              ; ★ EbookLocation.initializeWithCopy（含 +0x28 的 retain）
1000361bc  add   x0, x19, #0x2a0
1000361c0  bl    0x10002aa54              ; ★ EbookReadingState.destroy（release +0x38 与 +0x58）
1000361c4  sub   x0, x29, #0xb0
1000361c8  mov   x1, x26                  ; 入参 &location
1000361cc  bl    0x10001b9c4              ; ★ EbookLocation.==（合成 Equatable）
1000361d0  mov   x20, x0
1000361d4  add   x0, x28, #0x10
1000361d8  bl    0x1000283a8              ; EbookLocation.destroy（release +0x28）
1000361dc  tbnz  w20, #0x0, 0x100036210   ; 相等 → 跳过下面三条
1000361e0  ldrsw x8, [x25, #0xdc]         ; FieldOffsets[51] = _openingPageHasChanged
1000361e4  add   x8, x24, x8
1000361e8  ldrb  w9, [x8] ; ldr x8, [x8, #0x8]
1000361f0  strb  w9, [x19, #0x310] ; str x8, [x19, #0x318]
1000361f8  mov   w8, #0x1
1000361fc  strb  w8, [x19, #0x230]        ; 新值 = true
100036200  add   x0, x19, #0x230
100036204  add   x20, x19, #0x310
100036208  mov   x1, x27                  ; State<Bool> 元数据
10003620c  bl    0x1009740f0              ; _openingPageHasChanged = true
100036210  ←（readerReady 为假 或 比较相等 都汇合到这里）
```

**`0x10001b9c4` = `EbookLocation` 的合成 `==`**（0xfc B，`/tmp/txtr` 里已逐条读过，摘录）：

```
10001b9c4  ldr x8,[x0] ; ldr x9,[x1] ; cmp ; b.ne → 0x10001ba90 (false)   ; section 比
10001b9d4  ldr d0,[x0,#0x8] ; ldr d1,[x1,#0x8] ; fcmp ; b.ne → false        ; fraction 比
10001b9e4  ldrb w9,[x0,#0x18] ; ldrb w8,[x1,#0x18]                         ; chapterFraction.tag
10001b9ec  tbz  w9,#0x0,0x10001b9f8 ; cbnz w8,0x10001ba0c ; b false        ; 一方 nil 另一方非 nil → false
10001b9f8  ldr d0,[x1,#0x10] ; ldr d1,[x0,#0x10] ; fcmp ; csinc ; tbnz     ; 双方 .some 才比 Double
10001ba0c  ldr x8,[x0,#0x28] ; ldr x3,[x1,#0x28] ; cbz x8,0x10001ba74      ; fragment.object（0 = nil）
10001ba34..10001ba54  $ss27_stringCompareWithSmolCheck…                    ; fragment 内容比
10001ba78  ldrb w9,[x0,#0x40] ; ldrb w8,[x1,#0x40]                         ; pdfPoint.tag
10001ba84  tbz w8,#0x0 → false ; b 0x10001bab8 (true)                      ; 双方 nil → 直接相等
10001ba98  ldr d0,[x0,#0x30] ; ldr d1,[x1,#0x30] ; fcmp ; b.ne → false      ; pdfPoint.x
10001baa8  ldr d0,[x0,#0x38] ; ldr d1,[x1,#0x38] ; fcmp ; b.ne → false      ; pdfPoint.y
10001bab8  mov w0, #0x1                                                    ; true
```
⇒ **`EbookLocation` 的字段偏移/语义由这段 `==` 独立确认**：`+0x00` Int、`+0x08` Double、`+0x10` Double（Optional payload）、`+0x18` Bool（Optional tag，0=.some）、`+0x20/+0x28` String?（`+0x28 == 0` 即 nil）、`+0x30/+0x38` Double×2（CGPoint 型 payload）、`+0x40` Bool（Optional tag）✓ 与 §1.2.2 的字段表逐项吻合。

#### 1.1.6 无条件主体：把 `location` 写回 `_state`（两次 setter）

**第一段（换 location）**：

```
100036210  ldrsw x8, [x25, #0x4c]         ; _state
100036214  add   x28, x24, x8              ; x28 = &self._state
100036218..100036258  把 0x68 B 的 State<EbookReadingState> 包装拷两份：
                      copy#1 → sp+0x2a0（0x00..0x67），copy#2 → sp+0x230
10003625c  add   x1, x19, #0x310
100036260  mov   x0, x26
100036264  bl    0x100028350               ; EbookLocation.initializeWithCopy(dst=0x310, src=&location)
100036268..100036274  x21 = 0x100b6eca0（缓存）, x23 = 0x10097bed0（State<EbookReadingState>）
100036278  add   x0, x19, #0x2a0
10003627c  add   x1, x19, #0x310
100036280  mov   x2, x21 ; mov x3, x23
100036288  bl    0x100029c5c               ; 通用 initializeWithCopy：
                                          ;   x8=[md-8]; x8=[x8,#0x10]; blr x8
                                          ;   （dst=0x310 ← 0x2a0，覆盖掉刚才的 location 临时）
10003628c..100036298  bl 0x1000260c8 → x27 = State<EbookReadingState> 元数据
10003629c  add   x21, x19, #0xf0           ; 结果缓冲
1000362a4  add   x20, x19, #0x230          ; self = copy#2
1000362a8  bl    0x1009740e4               ; getter → sp+0xf0 = 当前 state（0x60 B）
1000362ac  add   x1, x21, #0x10
1000362b0  mov   x0, x26
1000362b4  bl    0x1000ad2d4               ; ★ EbookLocation.assignWithTake(dst=&state.location, src=&location)
                                          ;   （x0=src, x1=dst；内部 x8=[0x100b1e7f8-8]; [x8,#0x28]; blr）
1000362b8..1000362cc  把修改后的 state（0xf0..0x14f）拷到 sp+0x80
1000362d0..1000362ec  把 copy#1（0x2a0..0x307）拷到 sp+0x1c0（给 setter 当 self）
1000362f0  add   x0, x19, #0x80            ; newValue
1000362f4  add   x20, x19, #0x1c0
1000362f8  mov   x1, x27                   ; State<EbookReadingState> 元数据
1000362fc  bl    0x1009740f0               ; ★ 第 1 次 setter：_state = <旧 state，location 换成入参>
```

**第二段（夹 fraction 后第二次 setter）**：

```
100036300..10003631c  把 wrapper 副本（0x1c0 → 0x310）
100036320  add   x0, x19, #0x310 ; … ; bl 0x100029a38   ; destroy 0x310 处的 wrapper 副本
100036338  fcmp  d8, #0.0                  ; d8 = location.fraction
10003633c  fmov  d0, xzr
100036340  fcsel d0, d0, d8, ls            ; d0 = (fraction <= 0 或 NaN) ? 0.0 : fraction
100036348  fmov  d3, #1.0
10003634c  fcmp  d0, d3
100036350  fcsel d8, d3, d0, gt            ; d8 = (d0 > 1.0) ? 1.0 : d0   ⇒ clamp(fraction, 0, 1)
100036344..100036390  重新拷一份 State 包装到 0xf0 / 0x1c0 / 0x110..0x150
100036394..1000363a4  0x100029c5c：initializeWithCopy(dst=0x230 ← src=0x1c0)
1000363a8  add   x8, x19, #0x160            ; 结果缓冲
1000363ac  add   x20, x19, #0xf0           ; self
1000363b0  mov   x0, x27
1000363b4  bl    0x1009740e4               ; getter → sp+0x160 = 刚写回的 state
1000363b8  str   d8, [x19, #0x178]         ; ★ state.location.fraction = clamp（0x160+0x10+0x8 = 0x178）
1000363bc..1000363f0  把修改后的 state 拷到 sp+0x20
1000363f4  add   x0, x19, #0x20
1000363f8  add   x20, x19, #0x80
1000363fc  mov   x1, x27
100036400  bl    0x1009740f0               ; ★ 第 2 次 setter：_state.location.fraction = clamp
100036404..100036420  拷 wrapper（0xc0 → 0x270 / 0xe0 → 0x290 / 0x80 → 0x230 / 0xa0 → 0x250）
100036424  add   x0, x19, #0x230
100036428  mov   x1, x26 ; mov x2, x23
100036430  bl    0x100029a38               ; destroy wrapper 副本
```
**中文解释**：为什么不一次写完？第一段把 `location` 原样写入（`assignWithTake`），第二段再 `getter → 改 fraction → setter`。这是 SIL 对这种「`state.location = location; state.location.fraction = clamp(...)`」两语句的直接翻译（每个 `State` 写都会走一次 `_modify`），编译器没有做合并。**语义上等效于**：
```swift
self._state.wrappedValue.location = location
self._state.wrappedValue.location.fraction = min(max(location.fraction, 0), 1)
```
（`fraction` 已在守卫里保证 finite，`fcsel ... ls` 的 `ls` 对 NaN 也返回 0，此处 NaN 已被守卫挡掉，故就是 `min(max(f,0),1)`。）

#### 1.1.7 保存任务：取消旧 `_saveTask` + 新建 Task 写回

```
100036434  ldrsw x8, [x25, #0x7c]         ; FieldOffsets[27] = _saveTask
100036438  add   x8, x24, x8
10003643c  ldp   x9, x28, [x8]             ; 16 B State<Task<(), Never>?> 副本
100036440  str   x9, [x19]                 ; 留一份在 sp+0
100036444  stp   x9, x28, [x19, #0xf0]
100036448..100036458  State 元数据（缓存 0x100b6ec50 / 描述符 0x10097be80 = "yScTyyt … GSgG"）
10003645c  mov   x25, x0                   ; x25 = State<Task<(),Never>?> 元数据（x25 此时被复用）
100036460  add   x8, x19, #0x80
100036464  add   x20, x19, #0xf0
100036468  bl    0x1009740e4               ; getter → sp+0x80 = 当前 Task?
10003646c  ldr   x20, [x19, #0x80]
100036470  cbz   x20, 0x1000364a0          ; nil → 跳过
100036474..100036490  参数：x1 = _$sytN+8, x2 = _$ss5NeverON, x3 = _$ss5NeverOs5ErrorsWP
100036494  bl    0x1009750bc               ; _$sScT6cancelyyF = Task.cancel()
100036498  mov   x0, x20
10003649c  bl    0x100977030               ; swift_release
1000364a0  mov   x0, #0x0
1000364a4  bl    0x10097508c               ; ★ stubmap 未收录的 stub（0x10097508c）：取 Optional<TaskPriority> 的
                                           ;   值/元数据（后续按 VWT+0x38 设 tag）
1000364a8  mov   x3, x0
1000364ac  ldur  x8, [x0, #-0x8] ; ldr x8, [x8, #0x38]      ; VWT+0x38 = storeEnumTagSinglePayload
1000364b4  ldr   x27, [x19, #0x10]         ; x27 = 动态栈 #2（Optional<TaskPriority> 缓冲）
1000364b8  mov   x0, x27 ; mov w1, #0x1 ; mov w2, #0x1
1000364c4  blr   x8                        ; storeEnumTagSinglePayload(buf, tag=1, count=1) → 记成 nil
1000364c8..1000364e0  0x100029670(self, dst=动态栈#1, x2=0x1000a1a40)  ; EbookReaderView.initializeWithCopy
1000364e4  mov   x0, #0x0 ; bl 0x10097505c  ; _$sScMMa（MainActor 元数据访问器）
1000364ec  ldr   x24, [0x100b1dfd8]        ; _$sScMMa 符号地址
1000364f8  bl    0x100975050               ; _$sScM6sharedScMvgZ = MainActor.shared
100036500..100036514  0x100026200(x0=0x100b70e00, x1=MainActor 元数据, x2=0x100b1dfe0 _$sScMScAsMc)
10003651c..100036528  取 VWT flags 算 box 大小（(flags+0x20)&~flags 口径）
10003652c..10003653c  swift_allocObject(box 元数据 0x100b2108b0, size, align)
100036544  stp   x20, x24, [x0, #0x10]     ; 存 MainActor.shared 一对
100036548..100036554  0x10002962c(src=动态栈#1, dst=box+0x20, accessor) ; EbookReaderView 拷进 box
100036558  adrp x3, 0x10097c000 ; add x3,x3,#0x810   ; 闭包/函数描述符 0x10097c810
100036560..100036570  bl 0x1000c8334(x0=0, x1=0, x2=优先级缓冲, x3=0x10097c810, x4=box)  ; Task 体
100036574..10003658c  重建 State 副本 + str x0,[x19,#0x80] + setter → _saveTask = 新 Task
```
**`0x1000c8334`（0x29c B，Task 闭包体）读到的形态**（`/tmp/txtr/r266_c8334.txt` + `r266_c8334b.txt`）：

```
1000c8354  mov   x19, x4                  ; box（含 self 副本）
1000c8358  mov   x23, x3 ; mov x22, x2 ; mov x21, x1 ; mov x25, x0
1000c8368..1000c83bc  取 Optional<TaskPriority> 元数据（缓存 0x100b6e2f0 / 描述符 0x10097b470）
                      → 动态栈缓冲 + initializeWithCopy(src = x22)
1000c83c0  mov   x0, #0x0 ; bl 0x10097508c      ; （同一 unlisted stub）
1000c83cc  ldur  x27, [x0, #-0x8]
1000c83d0  ldr   x8, [x27, #0x30] ; mov x0,x20 ; mov w1,#0x1 ; mov x2,x24
1000c83e0  blr   x8                          ; VWT+0x30 = getEnumTagSinglePayload（判 nil）
1000c83e8  mov   x0, x19 ; bl 0x100977048     ; swift_retain(box)
1000c83f0  cmp   w26, #0x1 ; b.ne 0x1000c8418
1000c8408  bl    0x100029a38                  ; （tag==1 分支）destroy 缓冲
1000c8418  bl    0x100975080                  ; _$sScP8rawValues5UInt8Vvg = TaskPriority.rawValue
1000c8410/1000c8430  w24 = 0x1c00 | rawValue  ; Task 创建标志（默认优先级 0x1c 类别 + rawValue）
1000c8438  ldp   x27, x26, [x19, #0x10]       ; MainActor.shared 一对
1000c8440..1000c8470  swift_unknownObjectRetain / swift_getObjectType / _$sScA15unownedExecutorScevgTj
1000c8474  cbz   x21, 0x1000c84d4
1000c8480  bl    0x100974b34                  ; ★ $$sSS11utf8CStrings15ContiguousArrayVys4Int8VGvg
                                              ;   = String.utf8CString（把一个 String 变成 C 字符串）
1000c849c  bl    0x100976ca0                  ; swift_allocObject
1000c84fc  bl    0x100976ca0                  ; swift_allocObject（再一个 box，stp x23,x19,[x0,#0x10]）
1000c8550  bl    0x1009770cc                  ; swift_task_create(flags=x24, …, x3=0x10097d378)
1000c85ac  bl    0x10097d370 侧 的 swift_task_create（另一条路径，x3=0x10097d370）
1000c855c/1000c8584  swift_release / swift_bridgeObjectRelease
```
⇒ **`0x1000c8334` 本身只是「`Task { … }` 的机制层」**：解包 `TaskPriority?`（`getEnumTagSinglePayload`／`storeEnumTagSinglePayload`）、取 `MainActor.shared` 的 unownedExecutor、把捕获的 `self` 拷进 box，最后用 `swift_task_create` 起**真正的子任务**（闭包描述符 `0x10097d370` / `0x10097d378`），并把它当返回值交回。真正落盘的代码在 `0x10097d370/0x10097d378` 指向的异步函数里——本轮**未读**（§3）。

#### 1.1.8 `0x100035ed4` 的 C 风格伪代码（可直接实现）

```c
// 0x100035ed4(EbookLocation *loc /*x0*/, EbookReaderView *self /*x20*/)
void apply_location(EbookLocation *loc, EbookReaderView *self) {
    int64_t section = loc->section;                 // [x26]
    double  fraction = loc->fraction;               // [x26+8]
    if (section < 0) return;
    if (section >= total_pages(self)) return;       // 0x10002fe8c(self)（PDF: _pageCount；其它: 由 _publication 取）
    if (!isfinite(fraction)) return;                // |bits| > DBL_MAX → return

    if (self->book.format == BOOK_FORMAT_PDF) {     // rawValue == 1，由 "PDF" 串比较二次确认
        int64_t pages = self->_pageCount.wrappedValue;
        // _searchReturnWindow 的 _modify 协程（get → 我们改 → set）
        ReaderSearchReturnWindow *w = modify_begin(&self->_searchReturnWindow);   // 0x10002d448
        bool skip = true;
        if (w != NULL && w->scrollPositions != NULL) {                            // [x1+0x28] != 0
            skip = accumulate_distance(w, /*a0*/0, /*page*/section,
                                     /*count*/max(pages, 1));                  // 0x1001a5010
        }
        modify_end(&self->_searchReturnWindow, w);                                 // 0x10002d510
        if (!skip) clear_search_return(self);   // 0x100043bfc: _searchReturnLocation=nil; _searchReturnWindow=nil
    }

    if (self->_readerReady.wrappedValue == true) {
        EbookReadingState st = self->_state.wrappedValue;
        if (EbookLocation_eq(&st.location, loc) == false) {           // 0x10001b9c4
            self->_openingPageHasChanged.wrappedValue = true;         // slot 0xdc
        }
    }

    // 两段式写回（与 SIL 形状一致）
    EbookReadingState st2 = self->_state.wrappedValue;
    assign_with_take(&st2.location, loc);      // 0x1000ad2d4（消耗 loc 的值语义）
    self->_state.wrappedValue = st2;           // setter #1
    EbookReadingState st3 = self->_state.wrappedValue;
    st3.location.fraction = clamp01(fraction); // min(max(f,0),1)
    self->_state.wrappedValue = st3;           // setter #2

    if (let t = self->_saveTask.wrappedValue) {  // slot 0x7c
        Task_cancel(t);                          // _$sScT6cancelyyF
        swift_release(t);
    }
    Task *nt = Task_create(priority: nil, body: 0x10097c810 /*→0x1000c8334*/);   // 0x1000c8334
    self->_saveTask.wrappedValue = nt;
}
// 返回 void；不抛错、不等待（同步函数，Task 只是排程）。
```

**语义一句话**：**「（1）校验 location →（2）PDF 专属的搜索锚点失效判定 →（3）若面板已就绪且位置变了就标记"翻页变了" →（4）把 location 落进 `_state`（fraction 夹到 0..1）→（5）取消上一个保存 Task，起一个新的保存 Task」**。

#### 1.1.9 本轮用到的 EbookReaderView 槽位 → 字段（全部用 §1.2 的字段表回读）

| 槽位（metadata+偏移） | 序号 `(slot-0x10)/4` | 字段名 | 类型 | 本函数里的用法 | 证据地址 |
|---|---|---|---|---|---|
| `0x3c` | 11 | `_publication` | `State<EbookPublication?>` | 只在 `0x10002fe8c` 里 | `0x10002ffb8` |
| `0x4c` | 15 | `_state` | `State<EbookReadingState>` | getter×2 + setter×2 | `0x100036150/0x100036214/0x1000362fc/0x100036400` |
| `0x6c` | 23 | `_pageCount` | `State<Int>` | PDF 分支 getter | `0x100036078` |
| `0x74` | 25 | `_readerReady` | `State<Bool>` | getter | `0x100036104` |
| `0x7c` | 27 | `_saveTask` | `State<Task<(),Never>?>` | getter + setter | `0x100036434/0x10003658c` |
| `0xc8` | 46 | `_searchReturnLocation` | `State<…?>` | 只在 `0x100043bfc` 里 setter | `0x100043c24` |
| `0xcc` | 47 | `_searchReturnWindow` | `State<ReaderSearchReturnWindow?>` | `_modify` 协程 | `0x10002d48c` / `0x100043cdc` |
| `0xdc` | 51 | `_openingPageHasChanged` | `State<Bool>` | setter | `0x1000361e0` |
| （Book `0x5c`） | 19 | `Book.format` | `BookFormat` | `== .pdf` | `0x100035fb0` |

（8 个视图槽 + 1 个 Book 槽，全部与 `r264_fields.py 0x1009d7d74` / `0x1009d8f2c` 的字段表**序号一一对上**，无一处例外 ⇒ 25 轮 §1.1.2 的「槽位 = 0x10 + 4×index」规则第 9 次独立验证。）

---

### 1.2 新解出的 4 个 struct 类型（字段表 + 布局 + 证据）

#### 1.2.1 `EbookReadingState`（描述符 `0x1009d7728`，flags `0x51` = Struct，3 字段）

`r264_fields.py 0x1009d7728`（`fd+16` 起 12 B/条）：

| # | 字段名 | 类型原文 | 类型 | 偏移（本轮实证） |
|---:|---|---|---|---|
| 0 | `printCompatibilityVersion` | `SiSg` | `Int?` | `+0x00`（payload 8 B + tag） |
| 1 | `location` | `01` + rel32 → `0x1009d737c` | `EbookLocation` | **`+0x10`**（`0x100038dc0 ldur x8,[x29,#-0x90]` = base+0x10 → `section`） |
| 2 | `bookmarks` | `Say` + symref | `Array<…>` | `+0x58`（`0x10002aa6c ldr x0,[x19,#0x58]` → `swift_bridgeObjectRelease`） |

- **尺寸 = 0x60**：`0x100038da0..0x100038db4` 三组 32 B 拷贝正好 0x60；与 `0x10002aa54` 的 destroy（release `+0x38` 与 `+0x58`）一致（`+0x38` = `location.fragment` 的 object）。
- 它的 `State<>` 包装 = **0x68 B** = 0x60 + 8（§1.2.4 的 State 尺寸律）。

#### 1.2.2 `EbookLocation`（描述符 `0x1009d737c`，flags `0x51`，5 字段，**0x41 B**）

`r264_fields.py 0x1009d737c`：

| # | 字段名 | 类型原文 | 类型 | 偏移（由 `0x10001b9c4` 的 `==` 逐条实证） |
|---:|---|---|---|---|
| 0 | `section` | `Si` | `Int` | `+0x00`（`ldr x8,[x0]`） |
| 1 | `fraction` | `Sd` | `Double` | `+0x08`（`ldr d0,[x0,#0x8]`） |
| 2 | `chapterFraction` | `SdSg` | `Double?` | `+0x10` payload / `+0x18` tag（`ldrb w9,[x0,#0x18]`；0 = .some） |
| 3 | `fragment` | `SSSg` | `String?` | `+0x20` count / `+0x28` object（`+0x28 == 0` → nil） |
| 4 | `pdfPoint` | `02 … Sg` | `CGPoint?`（推断：两个 Double + tag） | `+0x30` x / `+0x38` y / `+0x40` tag |

- **尺寸 0x41（65 B）**：`0x100028350` 的 initializeWithCopy 逐字节覆盖 `+0x00..+0x40` 且只 retain `+0x28`；`0x1000283a8` 的 destroy 只 release `+0x28`；`0x1000ad2d4` 的 assignWithTake 走 VWT `+0x28`。
- `pdfPoint` 的类型在字段记录里是 `02 57 14 0c 00 53 67` → `02`(symref) + "Sg"（Optional）；symref 落点未解（§3）。

#### 1.2.3 `ReaderSearchReturnWindow`（描述符 `0x1009d908c`，flags `0x51`，3 字段，**0x30 B**）与 `Position`（`0x1009d90a8`，3 字段，0x18 B）

| 类型 | # | 字段名 | 类型原文 | 类型 | 偏移 |
|---|---:|---|---|---|---|
| `ReaderSearchReturnWindow` | 0 | `distance` | `Sd` | `Double` | `+0x00` |
| | 1 | `lastPosition` | `01 … Sg` → `Position?` | `Position?` | `+0x08`（section `+0x08`、page `+0x10`、count `+0x18`、tag `+0x20`） |
| | 2 | `scrollPositions` | `SDySSSdG` | `[String: Double]`（Dictionary） | `+0x28` |
| `Position`（`0x1009d90a8`） | 0 | `section` | `Si` | `Int` | `+0x00` |
| | 1 | `page` | `Si` | `Int` | `+0x08` |
| | 2 | `count` | `Si` | `Int` | `+0x10` |

- 与 `0x1001a5010` 的 mem 访问逐条对上：`[x20]=distance`、`[x20+8]=section`、`[x20+0x10]=page`、`[x20+0x18]=count`、`[x20+0x20]=tag`。
- `State<ReaderSearchReturnWindow?>` 包装 = **0x38 B**（`0x10002d494..0x10002d4c0` 拷 7 个 8 B 字）。`Optional` 不额外占字节 ⇒ 用的是 `Dictionary` 指针的高位 spare bits 作 extra inhabitants（**推断**，依据 0x30→0x38 = +8 的差值）。

#### 1.2.4 新规律：`SwiftUI.State<T>` 尺寸 = `sizeof(T) + 8`（4 样本）

| 字段 | 类型 | `sizeof(T)` | `State<T>` 实测 | 证据 |
|---|---|---|---|---|
| — | `Bool` | 1 | 16（`ldrb` + `ldr x8,[x8,#8]`） | `0x10003610c..0x100036118` |
| `_pageCount` | `Int` | 8 | 16（`ldr q0`） | `0x10003607c` |
| `_state` | `EbookReadingState` | 0x60 | 0x68 | `0x100036158..0x100036174` |
| `_searchReturnWindow` | `ReaderSearchReturnWindow?` | 0x30 | 0x38 | `0x10002d494..0x10002d4c0` |

⇒ `State<T>` = 「内联 T + 8 字节 location 指针」。（**顺带**：这解释了 25 轮 §1.4 里 `Binding<ReaderSettings>` = 0x10+sizeof 与 `State` 的 +8 口径不同——`Binding` 是 0x10 头，`State` 是 0x8 尾。）

---

### 1.3 附带定名：`0x10002fe8c`（0x2d8 B）= `EbookReaderView` 的总页数 getter

```
10002fea4  mov   x0, #0x0
10002fea8  bl    0x1001bf3b0               ; Book 元数据
10002feac  ldrsw x8, [x0, #0x5c]           ; Book.format
10002feb0  ldrb  w8, [x20, x8]             ; x20 = SwiftSelf（= EbookReaderView*，兼作 &book）
10002feb4..10002ff68  format→小串 switch + 与 "PDF" 比较（与 §1.1.4 同一模式）
10002ff68  tbz   w21, #0x0, 0x10002ffa8    ; 是 PDF → 走 0x10002ff6c
10002ff6c  ldrsw x8, [x0, #0x6c]           ; _pageCount
10002ff78  ldr   q0, [x20, x8]
10002ff9c  bl    0x1009740e4               ; State<Int>.wrappedValue.getter
10002ffa0  ldur  x0, [x29, #-0xc0]         ; → 返回 _pageCount
10002ffa4  b     0x10003014c               ; 统一出口
--- 非 PDF ---
10002ffb8  ldrsw x8, [x0, #0x3c]           ; _publication
10002ffc0..10002fff0  拷 0x98 B 的 State<EbookPublication?> 包装
100030000  bl    0x1000260c8               ; 元数据（缓存 0x100b6ec98 / 描述符 0x10097bec8 = State<EbookPublication?>）
10003000c  bl    0x1009740e4               ; getter
100030080  bl    0x100029538               ; （0x18 B）判 Optional 是否 nil（cmp w0,#1）
1000300dc  mov   x0, #0x0                  ; nil → 返回 0
10003013c  ldr   x20, [x19, #0x10]         ; 非 nil → 从对象 +0x10 取一个 Int 返回
100030144  bl    0x100976d00               ; swift_bridgeObjectRelease
100030148  mov   x0, x20
```
**中文解释**：PDF 走 `_pageCount`（`State<Int>`），其它格式走 `_publication`（`State<EbookPublication?>`）派生（**未证实**：取的是哪个字段/哪种派生，`ldr x20,[x19,#0x10]` 指向的对象类型本轮未追）。

**这解释了 25 轮 §3.4 里"为何 `0x100035ed4` 会读 `_pageCount`"**：它是 PDF 分支的上界来源；而函数入口的守卫用的是「大统一的总页数」`0x10002fe8c(self)`（对 PDF 而言等于 `_pageCount`，对其它格式是 publication 派生），**这样同一份 `EbookLocation` 落盘逻辑能兼容所有格式**。

---

## 2. 更正

1. **更正 25 轮 §1.3.2 对 `0x100035e34` 入参的描述**（原文：「之后构造 0x50 B 入参结构：+0x00 = true…+0x08/+0x10 = 0…+0x28 = true…+0x50 = true，把 arg1 与 4 个布尔标志打包传给 `0x100035ed4`」）。
   **更正为**：那 0x41 B 是**一个 `EbookLocation` 值**，3 处 `strb #1` 不是"布尔标志"而是 **Optional 的 tag = 1（.none）**：
   - `0x100035ea0 str x21,[sp,#0x10]` → `location.section = 实参1`
   - `0x100035e9c stp xzr,xzr,[sp,#0x18]` → `fraction = 0.0`（+0x08）、`chapterFraction` payload = 0（+0x10）
   - `0x100035ea4 strb w8,[sp,#0x28]` → `chapterFraction` tag = 1 → **nil**
   - `0x100035eac stp q0,q0,[sp,#0x30]` → `fragment = (0,0)`（**object == 0 ⇒ nil**，见 §1.1.5 的 `cbz x8` 判据）、`pdfPoint` payload = 0
   - `0x100035eb0 strb w8,[sp,#0x50]` → `pdfPoint` tag = 1 → **nil**
   - `0x100035eb4 add x0, sp, #0x10` → 传的是**指针**（`&location`），不是值；长度 = 0x41 B（不是 0x50）。
   **依据**：`0x100035ed4` 里 `[x26]`/`[x26+8]` 的取值方式、`0x100036264/0x1000362b4` 把 x26 当源地址交给 EbookLocation 的 copy/assignWithTake、以及 `0x10001b9c4` 的逐字段偏移。

2. **更正 25 轮 §1.3.2 的语义定性**（原文：「属于『页数/阅读状态落地与保存调度』链（推断）」）。
   **更正为事实**：不是"页数落地"——`_pageCount` 在 `0x100035ed4` 里**只被读一次，用途是距离判定的上界**（`0x1000360c4..0x1000360d4` 的 `max(_pageCount,1)` → `0x1001a5010` 的 `count` 实参）；真正被写的是 **`_state.location`**（`State<EbookReadingState>`，字段 15）与 `_openingPageHasChanged`（字段 51）与 `_saveTask`（字段 27）。而"写 `_pageCount`"发生在上一层的 `0x100035e34`（`0x100035e8c bl 0x1009740f0`）。

3. **补正 25 轮 §1.1.2 表格里的「坐标」（不影响结论）**：25 轮说 `0x10004eacc ldrsw x8,[x0,#0x14]` 随后的 `add x8,x25,x8` 里「x25 = Book 值指针」。本轮在 `0x100035ed4` 里见到的是**视图指针直接当 Book 指针用**（§1.1.2 的 `0x100035fb4`），据此提出「`EbookReaderView.book` 在偏移 0、`&self.book == self`」。若成立，则 25 轮那处的 `x25` 也可能就是 `EbookReaderView*` 而不是独立的 `Book*`（**待验证**，见 §3.2）。

4. **新增（不是更正）**：`0x10002aa54`（destroy，release `+0x38`/`+0x58`）与 `0x100028350`（copy，retain `+0x28`）与 `0x1000283a8`（destroy，release `+0x28`）三者的**类型归属**：分别 = `EbookReadingState.destroy`、`EbookLocation.initializeWithCopy`、`EbookLocation.destroy`（依据见 §1.1.5）。25 轮曾把 `0x100028350` 之类统称为"helper"。

---

## 3. 未证实 / 待验证

**本轮新增（6 条）**

1. **`0x100026200`（0x40 B）的语义**：在 `0x100036514` 被调用，实参 `x0 = 0x100b70e00`（一个静态槽）、`x1 = _$sScMMa`（MainActor 元数据）、`x2 = _$sScMScAsMc`（`MainActor: Actor` 的协议 conformance 符号）。函数体未读；按符号推断是「取 `MainActor.shared` 的 unownedExecutor / 打包 actor 引用」。**未证实**。
2. **`EbookReaderView.book` 偏移 = 0 的直接证据仍缺一层**：本轮证据是「同一函数里同一个基址寄存器同时吃 `Book` 字段偏移与 `EbookReaderView` 字段偏移」（`0x100035fb4` 与 `0x10003607c`）。逻辑上只能如此解释，但镜像里**没有 `EbookReaderView` 的 FieldOffsets 向量副本**（运行期由 `swift_getSingletonMetadata` 生成，同 25 轮 §3.2 的 `Book` 情形），所以"字段 0 偏移 = 0"是**强推断**而非直读。若要硬证：需要在设备上读 `0x100b6e7b8` 指向的元数据。
3. **`0x1000c8334` 真正落盘的那一层未读**：`Task` 体里最后用 `swift_task_create` 起了子任务，闭包描述符 `0x10097d370` / `0x10097d378` 指向的异步函数未读（那里才是"写磁盘/写 SwiftData"的地方）。同时 `0x1000c8334` 里的 `$$sSS11utf8CStrings15ContiguousArrayVys4Int8VGvg`（`String.utf8CString`）说明它把一个 String 转 C 字符串（疑似文件路径），但**哪个 String** 未追。
4. **`0x10002fe8c` 非 PDF 分支的表达式未定**：`0x10003013c ldr x20,[x19,#0x10]` 从一个堆对象取 Int 返回；`x19` 来自 `EbookPublication` 内部（`0x100030064 ldr x19,[sp,#0x20]`）。是 `publication.sections.count` 还是 `sections` 里某个 `pageCount` 之和，**未证实**（`0x100029538` 这个 0x18 B 的 Optional-nil 判据也未读体）。
5. **`0x1001a50d0`（0x1001a5010 的相邻函数）与 `0x100038c00` 那个函数的完整语义**：本轮只发现它调用同一个 `_modify` 协程 `0x10002d448` 与 `0x100043bfc`（§1.1.4 旁证），未读体。另：`0x1001a5010` 还有两个调用点 `0x1000372bc` / `0x10038bfe0`，`0x1001a50d0` 还有 `0x1003804c0`，均未读。
6. **编译器级微观测（可能无害，但静态无法定论）**：`0x1000361c0 bl 0x10002aa54`（release `sp+0x2a0+0x38` = `sp+0x2d8`）与 `0x1000361d8 bl 0x1000283a8`（release `sp+0x2b0+0x28` = `sp+0x2d8`）**命中同一槽**。`0x1000361b8 bl 0x100028350` 已对 `sp+0x2d8` 做了一次 `swift_bridgeObjectRetain`，所以账面 refcount 是 2、两次 release 后剩 0，而 `sp+0x310` 那份拷贝此后仍会被读（`0x10001b9c4` 在两次 destroy 之后才跑，用的是 `x29-0xb0` 的第三份拷贝）。**标注**：可能是编译器对「先 destroy 外层聚合、再 destroy 内层字段」的一种已知形状（内层引用仍被第三份拷贝持有，因此不算多释放？——但第三份拷贝正是 `0x100028350` retain 出来的那一份，retain 的是 `sp+0x2d8` 同一个对象）；**待验证**，需动态跑或读 SIL 级别证据。不影响 §1.1 的语义结论。

**25 轮遗留、本轮未动（对账表）**

| 25 轮 §3 编号 | 事项 | 本轮状态 |
|---|---|---|
| §3.1 | `0x100035248` 中段分支（非 EPUB 路径） | **未动** |
| §3.2 | `Book` 27 字段运行期真实字节偏移 | **未动**（本轮只新增「EbookReaderView.book 在偏移 0」这一条相关推断，见上 §3.2） |
| §3.3 | `0x10004e654` 的 `x0` / `x25` 归属 | **未动**（本轮 §2 更正 3 给了一条新线索） |
| §3.4 | `0x100035ed4` 语义 | **本轮闭合**（§1.1） |
| §3.5 | `0x10097fe00…0x10097fe30` 六个兄弟描述符引用点 | **未动** |
| §3.6 | `Book` 字段 #26 `deletedAt` flags = `0xfff6f432` | **未动** |
| §3.7 | `0x10002f860` 返回值位语义 / `0x10009c7b8` | **未动** |
| 24b §5.4 | `0x1000312f8` 里 `0x1000b6510` 枚举 payload | **未动** |
| 24b §5.6 | `0x10018aafc` 的 Swift 源级参数形态 | **未动** |
| 24b §5.7 | `0x10019cc70`（0x20c B）归属 | **未动** |
| 24b §5.8 | `0x10018b264` 相等分支是否冗余 | **未动** |
| 24b §5.9 | Button#2 英文串 count 差 1 | **未动** |
| 24b §5.10 | Button#3 action `0x100036d50`、`0x1000b2f9c`/`0x1000510f0`、Button#1 的 4 个清理函数、`0x10043a530` | **未动** |
| 24b §5.11 | `0x10002f860` 与两个 `swift_once` | **未动**（25 轮已部分闭合） |

**本轮新定名/新类型汇总（供后续引用）**

| 地址 / 描述符 | 尺寸 | 定名 | 依据 |
|---|---|---|---|
| `0x100035ed4` | 0x6e0 | `apply_location(loc, self)`：校验 → PDF 锚点判定 → 相等判定 → 两段写回 `_state` → 重排 `_saveTask` | §1.1.8 |
| `0x100035e34` | 0xa0 | 闭包：`_pageCount = arg2`，再 `apply_location(EbookLocation(section: arg1, fraction: 0, 其余 nil), self)` | §1.1.3 |
| `0x10002fe8c` | 0x2d8 | 总页数 getter（PDF→`_pageCount`，其它→`_publication` 派生） | §1.3 |
| `0x10001b9c4` | 0xfc | `EbookLocation.==`（合成 Equatable） | §1.1.5 |
| `0x100028350` | 0x58 | `EbookLocation.initializeWithCopy` | §1.1.5 |
| `0x1000283a8` | 0x28 | `EbookLocation.destroy` | §1.1.5 |
| `0x1000ad2d4` | 0x3c | `EbookLocation.assignWithTake`（经静态 VWT `0x100b1e7f8`，witness `+0x28`） | §1.1.6 |
| `0x10002aa54` | 0x30 | `EbookReadingState.destroy`（release `+0x38`/`+0x58`） | §1.1.5 |
| `0x10002d448` / `0x10002d510` | 0xc8 / 0xbc | `_searchReturnWindow.wrappedValue` 的 `_modify` 协程（get→yield→set） | §1.1.4 |
| `0x1001a5010` | 0xc0 | `ReaderSearchReturnWindow.accumulateDistance(a0,page,count) -> Bool`（`|distance| < 6.0`） | §1.1.4 |
| `0x100043bfc` | 0x148 | 清 `_searchReturnLocation`(46) 与 `_searchReturnWindow`(47) 为 nil | §1.1.4 |
| `0x100029c5c` / `0x100029a38` | 0x48 / 0x40 | 通用 `initializeWithCopy(dst,src,cache,desc)` / `destroy(obj,cache,desc)` | §1.1.6 |
| `0x100029670` / `0x10002962c` | 0x44 / 0x44 | 通用 `initializeWithCopy(dst, src, metadataAccessor)`（`blr x2` 取元数据） | §1.1.7 |
| `0x1000c8334` | 0x29c | `Task { }` 机制体：解 `TaskPriority?` + 取 MainActor executor + 把 self 装 box + `swift_task_create(0x10097d370/0x10097d378)` | §1.1.7 |
| `0x10097508c` | stub | **stubmap.json 未收录**的 stub（在 `0x100975080` 与 `0x100975098` 之间）：取 `Optional<TaskPriority>` 的元数据/值；调用后按 VWT `+0x38`（storeEnumTagSinglePayload）/`+0x30`（getEnumTagSinglePayload）操作 | §1.1.7 |
| `0x1009d7728` | — | `EbookReadingState`（3 字段，0x60 B） | §1.2.1 |
| `0x1009d737c` | — | `EbookLocation`（5 字段，0x41 B） | §1.2.2 |
| `0x1009d908c` | — | `ReaderSearchReturnWindow`（3 字段，0x30 B） | §1.2.3 |
| `0x1009d90a8` | — | `Position`（3 字段，0x18 B） | §1.2.3 |
| `0x1009d7320` | — | `EbookPublication`（12 字段：title/author/sections/fixedLayout/rightToLeft/readerStyleVersion/navigationVersion/navigation/coverPath/coverVersion/printCompatibilityVersion/printSources） | §1.3（只取名，未用） |

---

## 4. 附：脚本与复算清单

### 4.1 本轮脚本与落盘（`/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| `r266_35ed4.txt` | `0x100035ed4..0x1000365b4` 全量 dump（439 条，`r260_dump.py`）★主证据 |
| `r266_35e34.txt` | `0x100035e34..0x100035ed4`（39 条） |
| `r266_2fe8c.txt` / `r266_2fe8c2.txt` / `r266_2fe8c3.txt` | `0x10002fe8c` 分段 dump |
| `r266_2d448.txt` | `0x10002d448..0x10002d510`（协程入口，49 条） |
| `r266_2d510.txt` | `0x10002d510..0x10002d5cc`（协程 resume，47 条） |
| `r266_1a5010.txt` | `0x1001a5010..0x1001a50d0`（47 条） |
| `r266_43bfc.txt` | `0x100043bfc..0x100043d44`（81 条） |
| `r266_c8334.txt` / `r266_c8334b.txt` | `0x1000c8334` Task 体分段（共 166 条） |

（本轮无自定义 python 脚本，全部用现成工具 `r260_dump.py` + `r264_fields.py` + `r246_jd.py` + 内联 python 读描述符。）

### 4.2 复算命令

```
cd /tmp/txtr
python3 r260_dump.py 0x100035ed4 0x1000365b4     # 主证据：0x100035ed4 全量（439 条）
python3 r260_dump.py 0x100035e34 0x100035ed4     # 入参构造
python3 r260_dump.py 0x10002d448 0x10002d510     # _modify 入口
python3 r260_dump.py 0x10002d510 0x10002d5cc     # _modify resume/setter
python3 r260_dump.py 0x1001a5010 0x1001a50d0     # 距离累积
python3 r260_dump.py 0x100043bfc 0x100043d44     # 清锚点
python3 r260_dump.py 0x10001b9c4 0x10001bac0     # EbookLocation.==
python3 r260_dump.py 0x100028350 0x1000283a8     # EbookLocation.initializeWithCopy
python3 r260_dump.py 0x1000283a8 0x1000283d0     # EbookLocation.destroy
python3 r260_dump.py 0x10002aa54 0x10002aa84     # EbookReadingState.destroy
python3 r260_dump.py 0x1000ad2d4 0x1000ad310     # EbookLocation.assignWithTake
python3 r260_dump.py 0x100029c5c 0x100029ca4     # 通用 initializeWithCopy(cache,desc)
python3 r260_dump.py 0x100029a38 0x100029a78     # 通用 destroy(cache,desc)
python3 r260_dump.py 0x10002fe8c 0x100031164     # 总页数 getter

python3 r264_fields.py 0x1009d7728   # EbookReadingState：3 字段
python3 r264_fields.py 0x1009d737c   # EbookLocation：5 字段
python3 r264_fields.py 0x1009d908c   # ReaderSearchReturnWindow：3 字段
python3 r264_fields.py 0x1009d90a8   # Position：3 字段
python3 r264_fields.py 0x1009d7320   # EbookPublication：12 字段
python3 r264_fields.py 0x1009d7d74   # EbookReaderView：70 字段（slot→字段名）

python3 r246_jd.py 0x10097bed0 0x10097bf18 0x10097bf10 0x10097bec8 0x10097be80 0x10097be70 0x1009895a0 0x10097b470

rg -n 'bl\s+0x100035ed4' /tmp/txtr/full.asm     # 3 处：0x100035ebc / 0x100038df4 / 0x1000b74d0
rg -n 'bl\s+0x100035e34' /tmp/txtr/full.asm     # 0 处（闭包，地址只在数据里，未被 bl 直接调）
rg -n 'bl\s+0x1001a5010' /tmp/txtr/full.asm     # 3 处：0x1000360d4（本函数）/ 0x1000372bc / 0x10038bfe0
rg -n 'bl\s+0x1001a50d0' /tmp/txtr/full.asm     # 2 处：0x100038c28 / 0x1003804c0
rg -c 'bl\s+0x1000283a8' /tmp/txtr/full.asm     # 62
rg -c 'bl\s+0x10002aa54' /tmp/txtr/full.asm     # 54
```
（`0x1000372bc`、`0x10038bfe0` 是 `0x1001a5010` 的另两个调用点，`0x1003804c0` 是 `0x1001a50d0` 的另一个调用点 —— 本轮未读，列入 §3.5。）

### 4.3 关键字节证据（可复现）

```
# 0x10097508c 是 stubmap.json 漏收的 stub（12 字节）
0x100975050: 50 0d 00 90 10 ea 47 f9 00 02 1f d6   ; $sScM6sharedScMvgZ
0x10097505c: 50 0d 00 90 10 ee 47 f9 00 02 1f d6   ; $sScMMa
0x100975080: 50 0d 00 90 10 fe 47 f9 00 02 1f d6   ; $sScP8rawValues5UInt8Vvg
0x10097508c: 50 0d 00 b0 10 02 40 f9 00 02 1f d6   ; ← 未命名（adrp x16 / ldr x16,[x16,#?] / br x16）
0x100975098: 50 0d 00 b0 10 0a 40 f9 00 02 1f d6   ; $sScT2eeoiySbScTyxq_G_ABtFZ

# EbookReadingState / EbookLocation / ReaderSearchReturnWindow / Position 的描述符名与 kind
0x1009d7728 flags=0x51 kind=17 name='EbookReadingState' numFields=3  FOV=2
0x1009d737c flags=0x51 kind=17 name='EbookLocation'     numFields=5  FOV=2
0x1009d908c flags=0x51 kind=17 name='ReaderSearchReturnWindow' numFields=3 FOV=2
0x1009d90a8 flags=0x51 kind=17 name='Position'          numFields=3  FOV=2
0x1009d7320 flags=0x51 kind=17 name='EbookPublication'  numFields=12 FOV=2
```

### 4.4 收尾

- 成稿字节数：见文件大小（`wc -c /var/minis/shared/vreader-re/PDF与Markdown-补证26.md`）。
- 本轮闭合条数：**1 条主项**（25 轮 §3.4，`0x100035ed4` 完整语义）+ **3 条附带**（§1.2 的 4 个类型/布局、§1.2.4 的 State 尺寸律、§1.3 的 `0x10002fe8c` 定名）；更正 3 条 + 补充 1 条；未证实 6 条（本轮新增）+ 13 条（25 轮遗留未动，见 §3 对账表）。

（全文完。本轮所有结论均可由 §4.2 的命令在 `/tmp/txtr` 复算。）


