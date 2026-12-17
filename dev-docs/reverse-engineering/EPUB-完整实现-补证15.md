# EPUB 完整实现补证 15（第 142 轮）

对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，image base `0x100000000`，vaddr = 0x100000000 + fileoff）。全文地址均为 vaddr。行号/原文取自 `/tmp/txtr/full.asm` 与 `r2 -e bin.cache=true`。本轮的关键进展是**按符号把动态字段槽对齐**：二进制中每个 `field.class.<模块>.<类>.var.<属性>` 就是一个 8 字节全局偏移槽，代码先 `adrp` 取页、`ldr xN,[xN,#低12位]` 取「字节偏移」，再加到对象基址。它把此前只能称为「动态槽」的地址直接绑定到了属性名。

## 一、动态槽对齐结果（本轮基础事实）

### 1. 槽位符号表（关键三组）

依据：`r2 -q -c 'f'` 的 52819 条 flag（落盘 `/tmp/txtr/flags.txt`）与文件字节。

```text
0x100b7f730  field.class.txt_reader.PageCurlReaderView.Coordinator.var.parent          = 0x00000008
0x100b7f738  field.class.txt_reader.PageCurlReaderView.Coordinator.var.pageController  = 0x00000000000003c0
0x100b7f740  field.class.txt_reader.PageCurlReaderView.Coordinator.var.displayedPageID = 0x00000000000003c8
0x100b7f748  field.class.txt_reader.PageCurlReaderView.Coordinator.var.displayedSortKey= 0x00000000000003d8
0x100b7f750  ...styleCacheKey = 0x3e0 ; 0x100b7f758 isInteracting=0x3f0 ; 0x100b7f760 isTapLocked=0x3f1 ...
0x100b70408  field.class.txt_reader.EPUBPageController.var.section          = 0x8
0x100b70410  field.class.txt_reader.EPUBPageController.var.requestedPage    = 0x10
0x100b70418  field.class.txt_reader.EPUBPageController.var.initialLocation  = 0x20
0x100b70430  field.class.txt_reader.EPUBPageController.var.viewport         = 0
0x100b70438  field.class.txt_reader.EPUBPageController.var.safeArea         = 0
0x100bd8bd8  field.class.txt_reader.EPUBPageController.var.hasTextSelection = 0 (Bool 字节槽)
0x100bd8be8  field.class.txt_reader.EPUBPageController.var.onSelection      = 0（运行时）
0x100bd8cf8  ... ReaderProgressWriter 单例指针（被 str 写过，见第三节）
```

中文解释：这些槽就是「元数据 field-offset 变量」本身。文件里**已经写死**的槽值（如 displayedPageID=0x3c8、displayedSortKey=0x3d8、Coordinator.pageController=0x3c0、EPUBPageController.section=8/requestedPage=0x10/initialLocation=0x20）可直接作为字节偏移使用；文件值为 0 的槽（viewport、safeArea、onSelection 等）只能在运行时取值，见第四节。

`0x100b7f740` 在文件中的原始 8 字节为 `c8 03 00 00 00 00 00 00`（fileoff `0xb7f740`），即 0x3c8；`0x100b7f738` 为 `c0 03 ...`。这不是推测，是直接读盘。

---

## 二、`displayedPageID` 的写入点、来源与回滚（已对齐到 Coordinator.var.displayedPageID=+0x3c8）

### 1. 全部引用（逐条分类）

对全局 `0x100b7f740` 的全量引用共 21 处（grep `#0x740]` 再过滤 `adrp 0x100b7f000`），带内存操作的有 21 个块。只有 **2 处是写**，其余全是读/比较/释放：

| 地址 | 性质 | 说明 |
|---|---|---|
| `0x100422d24` | **写** `str q0,[x19,x9]` | 构造期初始化（函数 `0x1004229a0`） |
| `0x10042646c` | **写** `stp x8,x0,[x9]` | 提交期唯一写入（函数 `0x100425ee4`） |
| `0x10041d644/0x10041e5f0/0x10041eb24/0x10041eeec/0x10041f90c/0x10041fbc8/0x10042032c/0x1004203c0/0x100420e94/0x100421130/0x100422d20?...` | 读 | `ldp x0,x1,[obj+0x3c8]` 后做 `cmp/ccmp` 字符串相等判断或 `swift_bridgeObjectRelease` |
| `0x100429f00` | 读 + 释放 | Coordinator 析构链：`ldr x0,[x8,#8]; bl 0x100976d00`（释放 String 第二字） |

（`0x100422d20` 是写 1 的取偏移指令，不是读字段；上表把它列入写 1 的一部分。）

### 2. 写 1 = 初始化，不是提交：`0x1004229a0`

原文（节选，`r2 pd` @0x100422c90 起）：

```asm
0x100422ce8  ldr  x8, [x8, #0x730]      ; var.parent 偏移 = 8
0x100422cf0  add  x0, x19, x8           ; x19 = 新建的 Coordinator
0x100422cf4  mov  x1, x20               ; 入参 x20 = 源快照
0x100422cf8  mov  w2, #0x3b8
0x100422cfc  bl   memcpy                ; [x19+8, x19+0x3c0) ← 0x3b8 字节
...
0x100422d10  ldur q0, [x20, #8]         ; 源快照 +8 起 16 字节（String）
0x100422d18  ldr  x8, [x20, #0x18]      ; 源快照 +0x18 的 8 字节（sortKey）
0x100422d1c  adrp x9, 0x100b7f000
0x100422d20  ldr  x9, [x9, #0x740]      ; 0x3c8
0x100422d24  str  q0, [x19, x9]         ; Coordinator.displayedPageID ← x20+8
0x100422d28  adrp x9, 0x100b7f000
0x100422d2c  ldr  x9, [x9, #0x748]      ; 0x3d8
0x100422d30  str  x8, [x19, x9]         ; Coordinator.displayedSortKey ← x20+0x18
```

`0x1004229c4` 先对 x19 做 `swift_getObjectType`、`0x1004229dc` 做 `swift_unknownObjectWeakInit`、随后把大量字段清 0/置默认、调 `UUID` 构造；所以 `0x1004229a0` 是 Coordinator 的**构造/初始化函数**，写 1 的语义只是「把入参快照 x20 的 +8/+0x18 灌进新对象的 displayedPageID/displayedSortKey」。唯一调用点是 `0x10042a4bc`（函数 `0x10042a474`：先 `memcpy(sp+0x3b8,…)`→`objc_allocWithZone`→`bl 0x10042d80c`→`bl 0x1004229a0`），符合「分配后初始化」的形态。它不是运行中的翻页提交。

### 3. 写 2 = 运行期唯一提交：`0x100425ee4` 内 `0x100426458–0x10042648c`

函数 `0x100425ee4` 的栈帧把三个寄存器入参保存到 `x29-offset`：
`0x100425f0c stur x2,[x29,-0xb8]`、`0x100425f10 stur x1,[x29,-0xc8]`、`0x100426030 stur x23,[x29,-0xe8]`（x23=x0）。在写点之前：

```asm
0x100426398  ldur x28, [x29, #-0xc8]   ; x28 = 入参 1 的指针
...
0x100426450  bl   objc_msgSend         ; 对 x23(=入参0，pageViewController) 发 sel [0x100b64000+0xbe8]
0x100426454  bl   objc_release_x21
0x100426458  ldp  x8, x0, [x28]        ; 新值 16 字节 String = [x28..+0x10)
0x10042645c  adrp x9, 0x100b7f000
0x100426460  ldr  x9, [x9, #0x740]     ; 0x3c8
0x100426464  add  x9, x19, x9          ; x19 = Coordinator
0x100426468  ldr  x20, [x9, #8]        ; 先把旧 String 第二字保存到 x20
0x10042646c  stp  x8, x0, [x9]         ; displayedPageID = 新值（写）
0x100426470  bl   swift_bridgeObjectRetain ; retain 新串（x0=x0 新串第二字）
0x100426474  mov  x0, x20
0x100426478  bl   swift_bridgeObjectRelease ; release 旧的
0x10042647c  ldr  x8, [x28, #0x10]
0x100426480  adrp x9, 0x100b7f000
0x100426484  ldr  x9, [x9, #0x748]     ; 0x3d8
0x100426488  str  x8, [x19, x9]        ; displayedSortKey = [x28+0x10]
```

中文解释：
- 新 `displayedPageID` 的**值来源是函数入参 1 指向的结构的前 16 字节**（`[x28]`=String），`displayedSortKey` 来自 `[x28+0x10]`；`x28` 就是 `0x100425f10` 保存的 x1，不是栈上临时拼的。
- 写入顺序是：先保存旧串第二字到 x20，`stp` 覆写 16 字节，再 retain 新串、release 旧串；**没有把旧 String 的完整两字保存到任何持久位置**（第二个字只在 x20，第一个字随 `stp` 丢失且未读）。
- 该写入**没有独立条件分支**：从 `0x100426454` 到 `0x10042646c` 是线性落空；函数前面有提前退出分支（`0x100426010 ldrb w8,[x19,*(0x100b7f850)]; tbnz → 0x100426504`、`0x100426024` 起的若干 `cbz/b.ne`），但一旦走到 `0x100426458` 就必然执行写入。

### 4. 回滚结论

- 全地址空间对 `0x100b7f740` 的**写只有 2 处**（构造写 + 提交写），不存在第三处「把旧值写回」的 store；也不存在用 `memcpy/stp` 从保存区恢复 `+0x3c8` 的路径（构造函数的 `memcpy` 目标是 `[x19+8, x19+0x3c0)`，不含 0x3c8）。
- 提交点 `0x10042646c` 之前之后都没有「失败回滚」分支；调用者（`0x100429a4c` 内 `0x100429c3c`、`0x100438400` 内 `0x100438bd4`/`0x100438c3c`，共 3 处 direct call）传入的 x1 结构指针即新值本身。
- 因此：**displayedPageID 无回滚写回路径；它只有「构造初始化」与「运行期提交」两次赋值**。提交后若后续流程失败，旧值并不恢复到 Coordinator 字段里（旧串已在 `0x100426478` 被 release）。此点为静态否定结论，依据为 21 处引用的全量分类与文件字节。

---

## 三、`onCommitPreparedPage` 的真实调用点：已闭合到 `0x1004264b8`

### 1. 修正补证 14 的悬空 closure：`0x1000f5c98` 是 `onSelection`，不是 `onCommitPreparedPage`

`0x1000f5c98` 的三个动态槽现在全部有名字（`r2 pd` @0x1000f5c98）：

```asm
0x1000f5d04  ldr x8, [x8, #0x5a8]     ; adrp 0x100b70000 → 0x100b705a8 = ...EPUBSelectionObserver.var.owner（weak）
0x1000f5d08  add x0, x20, x8
0x1000f5d0c  bl  swift_unknownObjectWeakLoadStrong
0x1000f5d10  cbz x0, 0x1000f5d78
0x1000f5d14  adrp x8, 0x100b70000
0x1000f5d18  ldr x8, [x8, #0x490]     ; 0x100b70490 = EPUBPageController.var.stopped
0x1000f5d1c  ldrb w8, [x0, x8]
0x1000f5d20  cmp w8, #1
0x1000f5d24  b.eq 0x1000f5d74         ; stopped==1 → release 后返回
0x1000f5d28  adrp x8, 0x100bd8000
0x1000f5d2c  ldr x8, [x8, #0xbd8]     ; 0x100bd8bd8 = EPUBPageController.var.hasTextSelection
0x1000f5d30  strb w19, [x0, x8]       ; hasTextSelection ← 入参低字节
0x1000f5d38  ldr x8, [x8, #0xbe8]     ; 0x100bd8be8 = EPUBPageController.var.onSelection
0x1000f5d3c  add x8, x0, x8
0x1000f5d40  ldr x21, [x8]            ; closure invoke
0x1000f5d44  cbz x21, 0x1000f5d74
0x1000f5d48  ldr x20, [x8, #8]        ; closure context
0x1000f5d54  bl  swift_retain
0x1000f5d58  mov x0, x19
0x1000f5d5c  blr x21                  ; onSelection(Bool)
```

结论：补证 14 记录为「未和 index 对齐的 closure」的这段，实际是 **EPUBPageController.onSelection**（`var.onSelection` 槽 `0x100bd8be8`）的调用路径，入口带 `stopped` 守卫并同步写 `hasTextSelection`。它不是 PageCurlReaderView 的 `onCommitPreparedPage`。此前把它候选成 onCommitPreparedPage 的说法应予否定。

### 2. `onCommitPreparedPage` 的调用点：`0x1004264b8 blr x21`

`PageCurlReaderView` 是结构体（`meta_all.json`：`desc=0x1009dc408`、`fielddesc=0x100aaa474`、`nfields=26`），字段顺序 0…25，**index 25 = `onCommitPreparedPage`，是最后一个字段**。前 25 个字段依次为 pageMode,currentPage,previousPage,nextPage,settings,textColor,backgroundColor,annotations,onSelectionAction,onSelectionStateChange,suppressUpdateAnimation,automaticTurnRequest,visualPullOffset,bookmarkGestureEnabled,onPreviousPage,onNextPage,onPullDownOffset,onPullDownBookmark,onToggleControls,isAtEnd,isPageReady,isSceneActive,onForegroundRecoveryFailure,onManualInteraction,onMissingAdjacentPage。

Coordinator 构造函数把整份 PageCurlReaderView 值拷进自己 +8 起的区域，大小 `0x3b8`（`0x100422cf8 mov w2,#0x3b8; bl memcpy`，目标 `[x19+8, x19+0x3c0)`）。因此末尾字段 onCommitPreparedPage（16 字节 closure pair）落在块内偏移 `0x3a8`（invoke）与 `0x3b0`（context），即 Coordinator 绝对偏移 `+0x3b0` / `+0x3b8`。写 2 提交 block 的尾部正是：

```asm
0x100426494  ldr x8, [x22, #0x730]    ; adrp 0x100b7f000；x22 在该函数中为页基址 0x100b7f000
                                       ; 实际原文：adrp x22,0x100b7f000（0x1004262f8）后 ldr x8,[x22,#0x730] = 8
0x100426498  add x8, x19, x8           ; x8 = Coordinator + 8
0x10042649c  ldr x21, [x8, #0x3a8]     ; Coordinator+0x3b0 = 拷贝块 +0x3a8 = onCommitPreparedPage.invoke
0x1004264a0  cbz x21, 0x1004264cc       ; 可选 closure，nil 跳过
0x1004264a4  ldr x20, [x8, #0x3b0]     ; Coordinator+0x3b8 = 拷贝块 +0x3b0 = closure.context
0x1004264a8  mov x0, x20
0x1004264ac  bl  swift_retain
0x1004264b0  mov x0, x28               ; 新页身份结构指针（同写 2 的 x28）
0x1004264b4  mov x1, x27               ; 第二参数（x27 = 调用 args 保存值，见 0x100426304 ldur x27,[x29,-0xe8]）
0x1004264b8  blr x21                   ; onCommitPreparedPage(x28, x27)
0x1004264bc  mov x0, x21
0x1004264c0  mov x1, x20
0x1004264c4  bl  0x10009ce30           ; closure 结束：销毁/释放 context
```

中文解释：这就是 `onCommitPreparedPage` 的 invoke。它紧跟在 `displayedPageID/displayedSortKey` 提交（写 2）之后、且在 `strb wzr,[x19,isInteracting]`/`strb wzr,[x19,isTapLocked]` 清零之后触发；实参 `x0 = x28`（就是本次提交的新页身份结构：+0 String pageID、+0x10 sortKey），`x1 = x27`（该函数的某个随页参数）。`onCommitPreparedPage` 的闭包对（invoke/context）来源为构造时 `memcpy` 拷入的 PageCurlReaderView 值，即 SwiftUI 视图创建时传入的尾随闭包；具体闭包体（invoke 指向的函数地址）来自 `PageCurlReaderView` 的构造点，属于 SwiftUI 视图树构建代码，静态未定位到唯一地址。

### 3. onCommitPreparedPage → Writer 的链：仍差闭包体一步

现已闭合：`PageCurl 提交函数 0x100425ee4 → 0x1004264b8 blr x21 = onCommitPreparedPage`；并且 `0x1004264b8` 之后的本函数无任何 Writer 调用。闭包体是否调用 Writer，取决于 PageCurlReaderView 构造点传入的闭包实现；该闭包实现地址未静态绑定（SwiftUI View 构造散布且无符号），所以「onCommitPreparedPage 的闭包体 → ReaderProgressWriter 写入入口」仍为**未证实**。

已查的 Writer 侧入口及调用者（direct `bl` 全量）：

| Writer 侧函数 | 读取单例 `0x100bd8cf8` 的位置 | 直接调用者 |
|---|---|---|
| `0x1001a6aa8`（函数 `0x1001a696c`） | 0x1001a6aa8 | 仅 `0x10013ecb0`（函数 `0x10013e794`，含 SwiftUI State.wrappedValue 取值 0x10013ec2c/0x10013ec64） |
| `0x1001a6790`（函数 `0x1001a66d4`） | 0x1001a6790 | `0x10013ef94`、`0x10013f91c`、`0x10013ff6c`、`0x100155cdc`、`0x10015934c`、`0x10015bcd0`、`0x1001a6aec` |
| `0x1001a5f14`（函数 `0x1001a5d4c`） | 0x1001a5f14 | `0x100147940`、`0x10014c5c0`、`0x100151c18` |
| `0x100151f60`（函数 `0x100150fbc`） | 0x100151f60 | `0x100175eec`（函数 `0x100175e94`） |
| `0x1001b6570`（函数 `0x1001b6518`） | 0x1001b6570 | 无 direct `bl 0x1001b6518`（疑似 vtable/闭包间接） |
| `0x1001b99fc` | **str x20,[x8,#0xcf8]** 单例初始化写 | 函数 `0x1001b98b0`，无 direct caller |

中文解释：这 6 处即全二进制对 Writer 单例的全部读写；调用者地址全部集中在 `0x10013e–0x10017` 与 `0x1001a` 段（阅读器公共层/Writer 自身），**没有任何一个落在 EPUB 模块段 `0x1000c0000–0x10010ffff` 或 PageCurl 段 `0x10041xxxx–0x10043xxxx`**。因此闭包体若调 Writer，必须再经过公共层函数，但这条边尚未定位。

---

## 四、EPUB → Writer 抵达（与 TXT/PDF 合流点比对）

对 EPUB 两段代码范围（`0x1000b0000–0x10010ffff`、`0x100400000–0x100460000`）内所有 `bl 0x1001a*`/`bl 0x1001b*` 做了穷举扫描（正则 `^addr: bl 0x1001[ab][0-9a-f]{3}`），目标只有 13 个：

```text
0x1001a017 (5 处)  0x1001a029 (2)  0x1001a218 (2)  0x1001a3a9 (3)  0x1001a423 (6)
0x1001a442 (2)  0x1001a544 (4)  0x1001ad89 (1)  0x1001af39 (1)  0x1001bca6 (2)
0x1001bd17 (1)  0x1001bdce (6+) 0x1001bf3b (many)
```

这 13 个目标都不是 Writer 写入入口：Writer 的四个高阶层入口是 `0x1001a5d4c`、`0x1001a66d4`、`0x1001a696c`、`0x100150fbc`（均不在表中），Writer 工作入口 `0x1001b5118` 的唯一调用者是 `0x1001a696c` 函数内的 `0x1001a6ac8`。EPUB 两段内也**没有**任何 `adrp 0x100bd8000 + ldr #0xcf8`（单例）引用（`0x100bd8cf8` 的 6 处引用地址为 0x100151f60、0x1001a5f14、0x1001a6790、0x1001a6aa8、0x1001b6570、0x1001b99fc，无一在 EPUB 段）。

结论（事实）：**EPUB 页控制器（EPUBPageController，0x1000c–0x1000f）与 PageCurl Coordinator（0x10041–0x10043）都没有对 ReaderProgressWriter 的直接调用，也不直接读单例；EPUB 页变更/离开时的进度写入若存在，只能走阅读器公共层（`0x10013e–0x10017`/ContentView 区域）的间接路径，本轮未定位该间接调用边。**

已查范围（否定证明的边界）：
- 全量 `adrp/ldr` 对 `0x100bd8cf8` 的引用（6 条，见上表）；
- 全量 `bl` 进 `0x1001a5d4c / 0x1001a66d4 / 0x1001a696c / 0x100150fbc / 0x1001b5118 / 0x1001b57e4 / 0x1001b5b60 / 0x1001b5990` 的调用者（共 3+7+1+1+1+2+1+3 条，地址见第三节与下表）；
- EPUB/PageCurl 两段的所有 `bl` 目标（13 个，均非 Writer）；
- 未扫：Swift 闭包 `blr` 间接调用、SwiftUI View body 的 `partial apply` thunk、vtable/witness table 的间接槽。

---

## 五、`0x100b70430 / 0x100b70438` 的初始化点复核（padding 两全局）

### 1. 命名与静态值

`flags.txt`：

```text
0x100b70430 1 field.class.txt_reader.EPUBPageController.var.viewport
0x100b70438 1 field.class.txt_reader.EPUBPageController.var.safeArea
```

文件原始字节（fileoff 0xb70430 / 0xb70438）：16 进制全 0。对比同一片连续的 field-offset 槽区：

```text
0x100b70408 = 0x8   (section)
0x100b70410 = 0x10  (requestedPage)
0x100b70418 = 0x20  (initialLocation)
0x100b70420..0x100b704d0 全 0（search, configuration, viewport, safeArea, resources, webView, task,
   timeout, appearanceTask, appearanceKey, appearancePending, snapshotPending, activeNavigation,
   source, stopped, frontPreview, isOnScreen, renderGeneration, spinner, chapterTitleLabel,
   preservingVisiblePage, needsFreshPage, curlPresentationActive）
0x100b704d8   = class.txt_reader.EPUBPageController 元数据对象（首字为 isa，重定位到 NSObject）
```

同理 `PageCurlReaderView.Coordinator` 槽区（0x100b7f730 起）：前 18 个槽写有真实偏移（8、0x3c0、0x3c8、0x3d8、0x3e0、0x3f0、0x3f1、0x3f2、0x3f8、0x400、0x408、0x410、0x418、0x428、0x430、0x438、0x43c），其余（queuedReplayID、preparedFronts、preparedBacks、…、___lazy_storage___*）为 0。说明这张表里「文件已写死」的部分是编译器已知偏移，「0」部分是运行期才填的槽。

### 2. 全量引用 = 只有 9 条 load，无 store

对两个地址做了 adrp 页（0x100b70000）+ 立即数偏移（0x430 / 0x438）的全量扫描（脚本：`/tmp/txtr/refglob.py`，按页基址寄存器追踪 adrp/add/mov，再匹配 ldr/str/stp/ldp 的立即数）：

```text
0x100b70430 (viewport)  共 6 条，全为 ldr：
  0x1000d0538  ldr x8,  [x8, #0x430]
  0x1000d8534  ldr x8,  [x8, #0x430]
  0x1000daf18  ldr x8,  [x8, #0x430]
  0x1000e10f8  ldr x8,  [x8, #0x430]
  0x1000e2934  ldr x8,  [x8, #0x430]
  0x1000e57a4  ldr x10, [x10,#0x430]   ; 五元组读取点（补证14已录）

0x100b70438 (safeArea)  共 3 条，全为 ldr：
  0x1000d0548  ldr x8, [x8, #0x438]
  0x1000db5e8  ldr x8, [x8, #0x438]
  0x1000e5848  ldr x8, [x8, #0x438]
```

反向（store）检查：
- 所有 `str/strb/strh/stur/stp` 中带 `#0x430]` 或 `#0x438]` 且页基址为 0x100b70000 的：0 条；
- 所有 `add x?, x?, #0x430/0x438` 生成指针后紧跟 `str` 的：0 条；
- 所有 `stp q?, q?, [x?, #...]` 覆盖到这两字节的：0 条；
- `0x1000d0534–0x1000d0560` 那一组（补证 padding-2 已录）是「加载槽值当偏移，再 `stp d8,d9,[x27+offset]` / `ldur q0,q1` 写对象字段」，写的是 **EPUBPageController 实例的 viewport/safeArea 字段**，不是这两个全局槽本身：`0x1000d0538 ldr x8,[x8,#0x430]` 之后 `0x1000d053c add x8,x27,x8; 0x1000d0540 stp d8,d9,[x8]`。

### 3. 结论（本轮闭合）

1. `0x100b70430` / `0x100b70438` 不是普通业务全局变量，而是 Swift 编译器为 `EPUBPageController` 生成的两个 **field-offset（字段字节偏移）槽**，对应属性 `viewport`、`safeArea`；它们位于 `__DATA.__data` 中连续的 field-offset 槽区（0x100b70408–0x100b704d8）。
2. 文件里两者值均为 0，而同一槽区前 3 项已有静态值（0x8/0x10/0x20）；且全二进制对这两槽只有 9 条 **load**、没有任何 **store**。因此**不存在应用代码的初始化写点**；其运行期取值由 Swift 运行时在类元数据实例化/完成阶段（`swift_updateClassMetadata2` 一类元数据注册流程，位于 libswiftCore，非本二进制代码）写入。本二进制内可静态定位的只有读取方（上列 9 处）。
3. 这与补证 14 的「静态无 STORE」一致，本轮把它从「来源不明」升级为「符号名已定（viewport/safeArea 的 field-offset 槽）、性质已定（运行期元数据填充）、应用代码写点否证（9 load / 0 store）」。**具体负责填充的运行时函数地址不在本镜像内，未静态证实**。

---

## 六、更正与影响

- 补证 14 第 2 节把 `0x1000f5c98` 的 closure 候选为 `onCommitPreparedPage`：本轮以槽名否证——它读的是 `0x100bd8be8 = EPUBPageController.var.onSelection`，判的是 `0x100b70490 = stopped`，写的是 `0x100bd8bd8 = hasTextSelection`。
- 补证 14 第 1 节「未找到 vector[2] 对齐的 String pair store」的原因：本镜像的类字段访问并非用 `metadata+0x10+4*index` 现场算偏移，而是直接读 `field.class...var.X` 全局槽（值就是字节偏移）。换用符号对齐后，`displayedPageID` 的写点已全部找到（2 处：构造 0x100422d24、提交 0x10042646c）。

---

## 本轮闭合

1. **槽位对齐**：`0x100b7f740 = PageCurlReaderView.Coordinator.var.displayedPageID`（文件值 0x3c8）；`0x100b7f748 = displayedSortKey`（0x3d8）；`0x100b70430 = EPUBPageController.var.viewport`；`0x100b70438 = .safeArea`；`0x100bd8be8 = .onSelection`；`0x100bd8bd8 = .hasTextSelection`；`0x100b70490 = .stopped`；`0x100b7f730/738/750…` 同理。证据：flags.txt 符号 + 文件原始字节。
2. **displayedPageID 写入点**：仅 2 处 store：`0x100422d24 str q0,[x19,x9]`（初始化，值来自入参快照 x20+8）与 `0x10042646c stp x8,x0,[x9]`（运行期提交，值来自入参 1 指针 x28 的前 16 字节，sortKey 取 [x28+0x10]）；其余 19 处引用均为读/比较/释放。
3. **无回滚**：不存在第三处写回旧值的 store；提交点的旧串第二字只进 x20 后被 release，旧串第一字未保存；构造函数 memcpy 范围 `[+8,+0x3c0)` 不含 0x3c8。静态否定。
4. **onCommitPreparedPage 的 invoke 定位**：`0x1004264b8 blr x21`，closure pair 位于 Coordinator +0x3b0/+0x3b8 = 嵌入的 PageCurlReaderView 值（0x3b8 字节）的最后 16 字节 = index 25 的 `onCommitPreparedPage`；实参 x0=x28（新页身份结构）、x1=x27；触发紧跟在 displayedPageID/displayedSortKey 提交之后。
5. **0x1000f5c98 的性质更正**：EPUBPageController.onSelection 调用路径（stopped 守卫、写 hasTextSelection、读 onSelection 闭包并 blr），不是 onCommitPreparedPage。
6. **padding 两全局**：确认是 viewport/safeArea 的 field-offset 槽，全二进制 9 条 load（0x430: 6 条；0x438: 3 条）、0 条 store；文件值 0；应用代码无初始化写点，运行期由 Swift 元数据机制填充。

## 本轮未证实及已查范围

1. **onCommitPreparedPage 的闭包体 → ReaderProgressWriter**：未证实。已定位 invoke（0x1004264b8）与 Writer 侧全部入口及其调用者，但闭包实体（PageCurlReaderView 构造点传入的函数指针）未静态定位。已查：全量 `bl` 到 `0x1001a696c/0x1001a66d4/0x1001a5d4c/0x100150fbc/0x1001b5118/0x1001b57e4/0x1001b5b60/0x1001b5990` 的调用者；未查：`blr`/vtable/witness table 间接调用与 SwiftUI 闭包 thunk。
2. **EPUB → Writer 的间接边**：未证实。已查：EPUB/PageCurl 两段（0x1000b0000–0x10010ffff、0x100400000–0x100460000）内所有 `bl 0x1001a*/0x1001b*` 目标（13 个，均非 Writer，清单见第四节）；全量对单例 `0x100bd8cf8` 的 6 条引用（无一位于 EPUB/PageCurl 段）。未查：公共层（0x10013e–0x10017）内部从 View 生命周期到 Writer 的 SwiftUI 间接回调。
3. **0x100b70430/0x100b70438 的运行期填充函数**：未证实具体地址（libswiftCore 内部，不在本镜像）。已查：全镜像中两槽的 adrp+立即数访问（9 load、0 store，addresses 见第五节）；0x1000d0534–0x1000d0560 的写是写实例字段而非槽本身；未查：镜像外 dyld/libswiftCore 代码。
4. **PageCurlReaderView 的构造点**：未定位唯一地址（SwiftUI 视图 init/store 的 `str` 到块偏移 0x3a8/0x3b0 无法从 147 条 `#0x3a8]` 通用访问中区分）。已知事实仅为 struct 大小/字段顺序与拷贝语义（memcpy 0x3b8 @0x100422cfc）。
