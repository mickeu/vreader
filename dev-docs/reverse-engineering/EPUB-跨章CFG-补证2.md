# 静页阅读（txt-reader 1.2.10）EPUB 跨章 CFG 补证 2（第 107 轮）

> 取证对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，Mach-O image base=`0x100000000`）；所有地址均为 vaddr，文件偏移=`vaddr-0x100000000`。本轮复读《EPUB-跨章CFG》《EPUB-完整实现-补证11/12》《EPUB-翻页状态机》，再对 `full.asm`、`blrefs.txt`、field metadata 与关键函数作反汇编复核。**结论先行：本轮确认了两条真实“初始化时将 closure pair 清零”的链（`EPUBPagingController` 与 `EPUBPageController`），确认 pager 的 SwiftUI representable 创建/协调器闭包安装链；但没有取得 `ReaderChapterProgress.onPreviousChapter/onNextChapter` 的物理槽、非零 store 或 invoke，也没有获得 `page==0/count-1 → spine±1 → href/URL → 新章节` 的连续 CFG。因此不得将现有零初始化或 pager closure 误写为章节回调或跨章实现。**

## 一、`ReaderChapterProgress` 闭包：字段接口已证；store/invoke 仍未证实

### 1. 类型字段与闭包签名边界

**事实。** `ReaderChapterProgress` 的 Swift type descriptor=`0x1009db9ac`，其 type entry=`0x100ac56a0`，field descriptor=`0x100aa937c`。`meta_all.json` 的 field 顺序为：

```text
pageProgress, chapterTitle, settings, previewEnabled,
canGoPreviousChapter, canGoNextChapter, canGoPrevious, canGoNext,
previousChapterTitle, nextChapterTitle, identifierPrefix, rightToLeft,
onPreviousChapter, onNextChapter, onPreviousPage, onNextPage,
onProgressScrub, onOpenDetail, _sliderProgress, _isScrubbingProgress
```

**地址/原始字节依据。** type table 项 `0x100ac56a0` 的 32-bit relative pointer 原文为 `0xfff1630c`，即 `0x100ac56a0 + signext(0xfff1630c) = 0x1009db9ac`。field descriptor 起始原文：

```asm
0x100aa937c  1ef7fcff  ; relative type ref
0x100aa9380  00000000
0x100aa9384  00000c00  ; field record size=12
0x100aa9388  14000000  ; field count=20
```

**中文解释。** 这是 20 个声明字段的 value-type metadata；第 12/13 项确实名为 `onPreviousChapter/onNextChapter`。但 field descriptor 给出的是声明记录，并不含实例 byte offset，亦未编码 closure 的 Swift 函数类型。因此**闭包签名 `(?)->Void` 未证实**；仅能确认它们是两个具名回调字段。

### 2. 未找到可归属到该模型的 closure-pair store 或 invoke

**事实（审计结果）。** 对完整反汇编中 `0x1009db9ac`、`0x100aa937c`、其相邻 reflection/typeref 数据及可定位 EPUB 代码作扫描，没有取得以下任一种证据：

1. 运行时 field-offset vector 的 `index 12/13 → offset` 实值；
2. 对已确认属 `ReaderChapterProgress` 实例的 `stp <invoke>,<context>,[base+offset]` 非零写入；
3. 从该已确认 offset 取 `[invoke,context]` 后的 `blr invoke`；
4. 同一调用链中的 section/spine、href、URL 或 page/count 参数流。

**为什么不能由槽序硬算。** 本镜像中同类 class 初始化均从全局 runtime offset slot 取实际偏移，而非以 field index 乘固定大小。例如 `EPUBPageController` 初始化辅助 `0x1000f522c`：

```asm
0x1000f523c  add  x29, sp, #0x30
0x1000f5240  adrp x8, 0x100b70000
0x1000f5244  ldr  x8, [x8,#0x410]    ; runtime offset
0x1000f5248  add  x8, x20, x8
0x1000f524c  str  xzr, [x8]
...
0x1000f53e0  ldr  x8, [x8,#0xbe8]    ; runtime offset
0x1000f53e4  add  x8, x20, x8
0x1000f53e8  stp  xzr,xzr,[x8]       ; closure-pair 样式的零初始化
```

`ReaderChapterProgress` 是 value type，而上例是 `EPUBPageController`；上例**不是**其字段映射，只证明同一二进制的 Swift 元数据/动态偏移机制确实阻断“按 descriptor 序号算物理槽”的做法。

**未证实。** `onPreviousChapter/onNextChapter` 的赋值者、调用者、实际参数数目/类型、是否由 EPUB reader 构造处设置，均未证实。

### 3. 可观测到的 pager closure store 不能冒充章际 closure

**事实。** `0x1000c9918` 是 `EPUBPagingController` 的创建路径。其 allocate/init 代码为：

```asm
0x1000c9958  bl   0x1000dad34          ; class factory
0x1000c995c  bl   objc_allocWithZone
0x1000c9960  mov  x1, x0
0x1000c9964  mov  x0, x20
0x1000c996c  bl   0x1000d7c2c          ; pager initializer
```

之后，`0x1000c9af4..0x1000c9b0c` 是一条真实的 closure pair 替换：

```asm
0x1000c9af4  adrp x8, 0x100b70000
0x1000c9af8  ldr  x8, [x8,#0x368]      ; EPUBPagingController runtime offset
0x1000c9afc  add  x8, x21, x8
0x1000c9b00  ldp  x26,x27,[x8]         ; old function/context
0x1000c9b04  adrp x9, 0x1000f6000
0x1000c9b08  add  x9, x9,#0x6c0        ; new invoke thunk
0x1000c9b0c  stp  x9,x0,[x8]           ; new pair
```

其后以 `x26/x27` 调 `0x10009ce30` 销毁旧 pair。该 slot 已由同一类的 `-[EPUBPagingController tappedCanvas:]` 消费：

```asm
0x1000d9a18  adrp x8, 0x100b70000
0x1000d9a1c  ldr  x8,[x8,#0x368]
0x1000d9a20  add  x8,x0,x8
0x1000d9a24  ldr  x19,[x8]
...
0x1000d9a6c  blr  x19
```

**中文解释。** 这闭合了一个 `EPUBPagingController` 动态 callback 的“store→invoke”物理模式。依据该类 descriptor，候选字段中含 `onCanvasTap`；但因为 `0x100b70368` 未取得 runtime field-offset vector 映射，连它也不能严格命名为 `onCanvasTap`。它更不属于 `ReaderChapterProgress`，因此**不能**作为前/后章 callback 的证据。

## 二、OPF spine item→URL：Readium 解析与 URL API 均在；应用侧拼接/相邻项读取未证实

### 1. OPF 阅读顺序、spine itemref、manifest item 的静态能力

**事实。** 二进制 C-string 原文：

```text
0x1009d4dc0  /opf:package/opf:readingOrder|/opf:package/opf:spine
0x1009d5770  /opf:package/opf:spine/opf:itemref
0x1009d57a0  /opf:package/opf:manifest/opf:item
0x1009d57d0  Manifest item MUST have an id, item ignored.
0x1009d5800  .../Sources/Streamer/Parser/EPUB/OPFParser.swift
0x1009d5b72  readingOrder
```

另有 href 校验/归一化有关原文：

```text
0x1009c38c0  `href` is required
0x1009c38e0  `href` is not a valid percent-encoded URL
0x1009c3ba0  .../Publication/HREFNormalizer.swift
0x1009c45f1  baseHREF
0x1009c4fd2  currentHREF
0x1009c7290  cachedHREF
```

**中文解释。** Readium 静态依赖层具备 OPF spine/reading order、manifest item 和 href 校验的实现资源。这是解析能力的直接证据，不是 app 章节导航已调用这些路径的 CFG。

### 2. Foundation URL 拼接导入存在，但调用点不能与 EPUB spine 绑定

**事实。** 导入表中 Foundation URL 方法的 stub vaddr 为：

```text
0x1009723d4  $s10Foundation3URLV19appendPathComponentyySSF
0x1009723ec  $s10Foundation3URLV22appendingPathComponent_11isDirectoryACSS_SbtF
0x1009723f8  $s10Foundation3URLV22appendingPathComponentyACSSF
```

**事实。** 这些 stub 在样本中有多处 `bl` caller，故“程序使用 Foundation URL 路径拼接 API”成立；但其 caller 大量分散，且没有得到包含 `EPUBPageController.section/resources`、Readium item/href 或 OPF parser 产物的同函数数据流。

**未证实。** 以下链条没有静态闭合：

```text
当前 section/spine index
→ 相邻 itemref/readingOrder item
→ manifest item.href
→ URL.appendingPathComponent / URL
→ EPUBPageController.resources 或 WKWebView load/evaluate
```

因此相邻 spine item 的数组物理字段、`href` 到 URL 的具体拼接函数、以及其是否在应用层使用，均为**未证实**。

### 3. 当前章内 Web 链接 JS 不构成 spine 路径

**事实。** `0x1009b1050` 的原始 JS 为：

```js
const link = document.elementFromPoint(x * innerWidth, y * innerHeight)?.closest('a[href]');
return link?.href ?? null;
```

**中文解释。** 该脚本只返回用户命中 HTML 锚点的 `href`，没有 spine index、itemref 遍历、相邻数组下标、`appendingPathComponent` 或新章节 controller 创建。不能以它代替 OPF spine→URL 证据。

## 三、`EPUBPageController`/pager 创建者与页号复位：初始化真实，切章新建者和复位值未证实

### 1. `EPUBPageController` 解码初始化链已闭合，但不是跨章创建调用边

**事实。** ObjC 解码入口和初始化边：

```asm
0x1000dae08  stp x20,x19,[sp,#-0x20]!
0x1000dae14  mov x20,x0
0x1000dae18  bl  objc_retain_x2
0x1000dae1c  bl  0x1000f522c
0x1000dae20  ldp x29,x30,[sp,#0x10]
0x1000dae28  ret
```

`0x1000f522c` 对多组 runtime-offset 字段默认化；其中明确可见 Optional URL 默认构造/写入：

```asm
0x1000f52cc  adrp x8,0x100b70000
0x1000f52d0  ldr  x21,[x8,#0x488]
0x1000f52d4  mov  x0,#0
0x1000f52d8  bl   Foundation.URL...VMa
0x1000f52e8  add  x0,x20,x21
0x1000f52ec  mov  w1,#1
0x1000f52f0  mov  w2,#1
0x1000f52f4  blr  x8
```

并对多个两字 closure slot 置零，例如：

```asm
0x1000f53d0  ldr x8,[x8,#0xbe0]
0x1000f53d4  add x8,x20,x8
0x1000f53d8  stp xzr,xzr,[x8]
...
0x1000f5428  stp xzr,xzr,[x8]           ; 最后一项 slot
```

**中文解释。** 已证实：controller 的解码构造会运行该默认化辅助函数。**未证实：**其中哪个 runtime offset 对应 `section/requestedPage/page/count`；故不可把任一 `str xzr` 报告为 `requestedPage=0` 或 `page=0`。

### 2. `EPUBPagingController` 创建者：SwiftUI representable 创建路径已定位

**事实。** 上述 `0x1000c9918` 在建立 `EPUBPagingController` 后取得 SwiftUI representable coordinator：

```asm
0x1000c99c4  add x8,sp,#8
0x1000c99c8  mov x20,x19
0x1000c99cc  bl  SwiftUI.UIViewControllerRepresentableContext.coordinator.Coordinator...vg
0x1000c99d0  ldr x20,[sp,#8]
...
0x1000c99dc  add x0,x20,x8
0x1000c99e0  mov x1,x21
0x1000c99e4  bl  swift_unknownObjectWeakAssign
```

该函数唯一可见直接上层 tail caller 为：

```asm
0x1000d71a0  b 0x1000c9918
```

**中文解释。** 可严格确认这是 `UIViewControllerRepresentable` 生命周期中的 pager 创建及 coordinator 绑定，不是由已识别 section±1 输入触发的切章创建路径。

### 3. pager 初始化确实创建 `UIPageViewController` 容器，仍不能证明其返回/创建相邻章 controller

**事实。** `0x1000d7c2c` 初始化中最终到达：

```asm
0x1000d7f74  adrp x8, reloc.WKUserScript ; classref slot（经 bind 为 UIPageViewController）
0x1000d7f78  ldr  x0,[x8,#0x100]
0x1000d7f7c  bl   objc_allocWithZone
0x1000d7f80  adrp x8,0x100b64000
0x1000d7f84  ldr  x1,[x8,#0xd08]        ; init selector
0x1000d7f88  mov  x2,x23
0x1000d7f8c  mov  x3,#0
0x1000d7f90  mov  x4,x21
0x1000d7f94  bl   objc_msgSend
0x1000d7f98  mov  x22,x0
0x1000d7fa4  ldr  x8,[x21,#0x350]
0x1000d7fa8  str  x22,[x20,x8]
```

**中文解释。** pager 实际 alloc/init 了 UIKit `UIPageViewController` 并保存在一个 `EPUBPagingController` runtime-offset 字段。它只确认 EPUB pager 容器存在；没有在此函数观察到 `EPUBPageController` alloc/init、section/spine 读取、href/URL 传递，故不能宣称其在切章时创建新 `EPUBPageController`。

### 4. 页号复位和章界判定：静态证据不足，结论保持未证实

**事实。** `EPUBPageController` field descriptor=`0x100aa3938`，声明字段包含：

```text
section, requestedPage, ... resources, webView, ... renderGeneration, ...
page, count, ready, preservingVisiblePage, needsFreshPage, ...
```

**事实（当前章内边界计算）。** 原始 JS `0x1009b6500`：

```js
const count = Math.max(1, Math.ceil((contentRight - 1) / pageWidth));
```

原始 JS `0x1009b48d0`：

```js
scrollTo(page * (window.jingyeEPUBPageWidth || innerWidth), 0); return true;
```

**中文解释。** 本样本能证明章节内有 `count` 计算和 page-width 横向定位；却没有把这些 JS 值回传并和 `EPUBPageController` 的实际物理 page/count slots 对齐。

**未证实。** 没有一段已闭合 CFG 同时满足：

```text
已命名的 page==0 或 page==count-1
→ section/spine -1/+1
→ 相邻 href/resource
→ 新/复用 EPUBPageController
→ 已命名 requestedPage/page 写 0 或 count-1
```

故下一章是否复位为 `0`、上一章是否置 `count-1`、是否改为 locator 恢复、是否新建 controller 或复用 controller，全部未证实。

## 四、闭合图、边界判定审计与后续取证

### 1. 本轮可画实线的 CFG

```text
SwiftUI UIViewControllerRepresentable 路径
  0x1000d71a0 ──tail b──> 0x1000c9918
  0x1000c9958 alloc / 0x1000c996c init ──> 0x1000d7c2c
  0x1000d7f74..0x1000d7fa8 ──> UIPageViewController alloc/init/store
  0x1000c9af4..0x1000c9b0c ──> EPUBPagingController 某 closure pair 安装
  0x1000d9a18..0x1000d9a6c ──> 同 slot load + blr（动态 callback）

EPUBPageController NSCoder 路径
  0x1000dae08 ──bl──> 0x1000f522c
  0x1000f522c ──> runtime-offset 字段默认化 / URL optional 初始化 /
                   多个 closure pair 清零
```

### 2. 页首/页尽→跨章的 CFG 判定

**未证实。** 对 `EPUBPagingController` 与 `EPUBPageController` 可定位文本区（约 `0x1000d8034..0x1000e9120`）、分页 task（`0x1000e5020` 附近）及 pager closure 进行条件分支审计，虽存在大量 `cmp/cbz/tbz`，但没有得到可经 offset mapping 命名为 `page` 与 `count` 的取值比较，也没有在其后出现 section/spine±1、Readium href/URL 与 controller 装载的连续寄存器数据流。因而没有可报告的“chapter-begin/end 判定函数”。

**禁止补全。** `count=max(1,ceil(...))` 仅是当前 HTML chapter 的页数；`scrollTo(page*width,0)` 仅是当前 document 内定位。二者均不能推出章末会切到下一个 spine item。

### 3. 仍未闭合的关键边

```text
ReaderChapterProgress.onPreviousChapter/onNextChapter
    ├─ 物理 slot / store / invoke / 参数：未证实
    └─ EPUB 阅读器构造者：未证实

Readium spine/itemref → manifest href → URL/resource：未证实
page==0 / page==count-1 → section±1：未证实
section/resource → 新建或复用 EPUBPageController：未证实
跨章后 requestedPage/page 复位或 locator 恢复：未证实
```

### 4. 下一步建议（获得闭合的最小证据）

1. 运行时完成 `ReaderChapterProgress` 的 metadata 后 dump layout；对 index 12/13 的 closure pair 设置 write watchpoint，记录非零 `invoke/context`、`x0..x3` 与 backtrace。只有取得其 store/invoke 才能确定签名和设置者。
2. dump `EPUBPageController` 的 field-offset vector，至少对齐 `section/requestedPage/page/count/resources/webView`；对这些地址设 watchpoint，复现页首/页尽操作并记录旧/新值。
3. hook Readium reading-order/spine item href getter、Foundation `URL.appendingPathComponent`、`WKWebView load*`/`evaluateJavaScript:`；要求同一调用栈同时出现相邻 index 与 controller resource 写入。
4. 在 `0x1000c9918`、`0x1000d7c2c`、`0x1000dae08` 和章际 closure invoke 同时断下，区分“initial representable 建 pager”与“跨章时新建/复用页面控制器”。
